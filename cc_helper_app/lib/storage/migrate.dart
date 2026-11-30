// ============================================================================
// storage/migrate.dart —— 信封迁移（schemaVersion 1→2→3→4→5）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-1「迁移/恢复口径」
//       + §2.2（`storage.js` → `storage/` **语义对照重写**）。
// 【映射来源】cc_helper_app/tool/l1_golden/source/utils/storage.js 的 `migrate(db)`
//
// 【迁移口径】
//   · `schemaVersion` **低于当前值（5）** → 跑迁移链后入库；
//   · **无法迁移 / 坏结构** → 进 maintenance gate 的 `recoveryRequired`
//     （**不伪装空库**，AUX-AC-10）；
//   · 恢复 = 信封整体替换 + **影子键重建**（沿用既有恢复语义）。
//
// 【迁移链（照搬，逐段）】
//   v1 → v2：旧档位编码裸 `"T"` → `"T{threshold}"`；旧 `ack` → `ackAt`（**时间戳**）、
//           删 `ack`；补 `demo`；**半组整组清空**；补 `shelfUnit` / `openUnit` 默认 `"m"`。
//   v2 → v3：新增顶层 `weights` 数组 + `weightSettings` **归一化**（脏值收敛）。
//   v3 → v4：新增顶层 `ledgerEntries` 数组。
//   v4 → v5：**删掉「默认工具」那个键**（D-187）。
//   最后：缺 `deviceId` → 新生成。
//
// ⚠️ **迁移只在内存里做**（随下一次正常保存惰性落盘；写失败 → 存储原 JSON 不变）。
// ⚠️ **幂等**：v5 库再进这里时各段 `v < n` 均不成立 → 什么都不做。
// ============================================================================

import '../core_logic/core/core.dart';
import '../core_logic/weight/weight.dart';
import 'device_id.dart';

/// 迁移结果。
class MigrationResult {
  /// 构造迁移结果。
  const MigrationResult({
    required this.ok,
    required this.schemaVersion,
    this.reason,
    this.needsRecovery = false,
    this.db,
  });

  /// 是否迁移成功。
  final bool ok;

  /// 迁移后的版本号。
  final int schemaVersion;

  /// 失败原因。
  final String? reason;

  /// 是否需要进 `recoveryRequired`（坏结构 / 无法迁移）。
  final bool needsRecovery;

  /// 迁移后的库对象（**拷贝**；失败时为 null）。
  final Map<String, dynamic>? db;
}

/// 迁移器（维护 gate 语义照搬：`admit/close/setPhase/open`、
/// `ready/recoveryRequired/outcomeUnknown`）。
abstract class EnvelopeMigrator {
  /// 当前 schema 版本（= 5）。
  int get currentSchemaVersion;

  /// 把一份信封迁到当前版本。
  ///
  /// 版本号变化 → 跑迁移链；坏结构 → 返回 `needsRecovery = true`。
  Future<MigrationResult> migrate(Map<String, Object?> raw);
}

/// 迁移链的**具体实现**（照搬 `storage.js` 的 `migrate(db)`）。
class EnvelopeMigratorImpl implements EnvelopeMigrator {
  /// 构造迁移器。
  ///
  /// [deviceIdFactory] 生成新设备标识的工厂（默认走**随机 + 去重**的共享实现；
  /// **只用于测试注入**）。
  EnvelopeMigratorImpl({String Function()? deviceIdFactory})
    : _deviceIdFactory = deviceIdFactory ?? _defaultDeviceId;

  final String Function() _deviceIdFactory;

  /// 默认设备标识生成（`d-` + 8 位**随机**十六进制）。
  ///
  /// ⚠️ **批 2 收尾统一口径**：此前这里是**时钟派生**（同一毫秒两次生成会撞号、
  ///   两台设备同毫秒冷启动会撞号），与 `StorageService` 的随机派生**不一致**。
  ///   → 改为与 `storage/device_id.dart` **同一份实现**（随机 + 进程内去重），
  ///   保证「每次生成都是新标识」。
  static String _defaultDeviceId() => newDeviceId();

  @override
  int get currentSchemaVersion => 5;

  @override
  Future<MigrationResult> migrate(Map<String, Object?> raw) async {
    // ⚠️ **合法 JSON ≠ 合法数据库**：结构错（`items` 不是数组）同样是「数据损坏」，
    //   必须走同一条兜底路径（留副本 + 提示），**不能静默清空用户真实数据**（§6.5 / DoD 20）。
    if (!raw.containsKey('items') || raw['items'] is! List) {
      return const MigrationResult(
        ok: false,
        schemaVersion: 0,
        reason: 'invalidStructure',
        needsRecovery: true,
      );
    }
    final db = <String, dynamic>{};
    raw.forEach((Object? k, Object? v) {
      db[k.toString()] = v;
    });
    _migrateInPlace(db);
    return MigrationResult(
      ok: true,
      schemaVersion: currentSchemaVersion,
      db: db,
    );
  }

  /// **就地**跑迁移链（照搬 `storage.js` 的 `migrate(db)`）。
  void _migrateInPlace(Map<String, dynamic> db) {
    final rawVersion = db['schemaVersion'];
    final v = rawVersion == null
        ? 1
        : (rawVersion is num
              ? rawVersion.toInt()
              : (coreJsNumber(rawVersion).toInt()));

    if (v < 2) {
      final thRaw = db['threshold'];
      final th = coreJsNumber(thRaw);
      final threshold = th == 0 || !th.isFinite ? 7 : th.toInt();
      final items = db['items'];
      if (items is List) {
        for (final rawItem in items) {
          if (rawItem is! Map) continue;
          final it = rawItem;
          final alerted = it['alerted'];
          if (alerted is String && alerted.isNotEmpty) {
            it['alerted'] = alerted
                .split('|')
                .map((String tok) => tok == 'T' ? 'T$threshold' : tok)
                .join('|');
          }
          if (!it.containsKey('ackAt')) {
            if (coreTruthy(it['ack'])) {
              it['ackAt'] = coreNow().millisecondsSinceEpoch;
            }
            it.remove('ack');
          }
          if (it['demo'] is! bool) it['demo'] = false;
          // 半组必须**整组清空**（§7.1 组约束）
          if (!coreGroupComplete(it['prod'], it['shelfVal'])) {
            it['prod'] = '';
            it['shelfVal'] = '';
          }
          if (!coreGroupComplete(it['openDate'], it['openVal'])) {
            it['openDate'] = '';
            it['openVal'] = '';
          }
          if (!coreTruthy(it['shelfUnit'])) it['shelfUnit'] = 'm';
          if (!coreTruthy(it['openUnit'])) it['openUnit'] = 'm';
        }
      }
      db['schemaVersion'] = 2;
    }

    if (v < 3) {
      db['weights'] = db['weights'] is List ? db['weights'] : <dynamic>[];
      db['weightSettings'] = weightNormSettings(db['weightSettings']);
      db['schemaVersion'] = 3;
    }

    if (v < 4) {
      db['ledgerEntries'] = db['ledgerEntries'] is List
          ? db['ledgerEntries']
          : <dynamic>[];
      db['schemaVersion'] = 4;
    }

    // ⚠️ **只删这一个键**：其余键原样透传（不重排、不改值）。
    if (v < 5) {
      db.remove('defaultTool');
      db['schemaVersion'] = 5;
    }

    if (!coreTruthy(db['deviceId'])) {
      db['deviceId'] = _deviceIdFactory();
    }
  }
}
