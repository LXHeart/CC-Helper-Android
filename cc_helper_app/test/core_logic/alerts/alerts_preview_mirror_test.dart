// ============================================================================
// test/core_logic/alerts/alerts_preview_mirror_test.dart —— 批 10 S10-3 · C05-1
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-28-batch10/FINDINGS-DIGEST.md S10-3
//       + INPUT-review-report.md C05-1（alerts 预览趟直改真库：落盘失败后
//         提醒与终局归档被永久吞掉）。
//
// 【镜像测试（钉住的行为）】
//   M1 预览趟**不污染真库**：扫描（落盘失败）前后 `getDB()` 快照逐字节一致
//      —— `alerted` 去重位、`handledAt` 归档位都不许在预览阶段落进真库；
//   M2 预览结果照常产出（落盘失败也有 fresh 提醒 → 上层按 ok=false 不投递、
//      下一扫描窗口自然重来，承诺不失效）；
//   M3 落盘趟（队列内对真库重跑）**仍生效**：事务成功后真库置位/归档照旧
//      （不因预览改深拷贝而丢置位）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/core_logic/alerts/alerts.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:flutter_test/flutter_test.dart';

/// 落盘**必失败**的存储替身（事务体不执行 → 真库不被队列趟触碰）。
///
/// ⚠️ 真适配器失败时会快照回滚；此处连事务体都不跑——保证断言里看到的
///   「真库未变」只可能由**预览趟不写真库**兑现（隔离被测行为）。
class _FailingStorage implements AlertStorage {
  @override
  bool get canWrite => true;

  @override
  Future<bool> commitInternal(Future<bool> Function() apply) async => false;
}

/// 照常执行事务体的存储替身（与 `FakeAlertStorage` 同形；本地自备免跨包耦合）。
class _ApplyingStorage implements AlertStorage {
  /// 事务次数。
  int commits = 0;

  @override
  bool get canWrite => true;

  @override
  Future<bool> commitInternal(Future<bool> Function() apply) async {
    commits += 1;
    return apply();
  }
}

/// 一份可触发提醒的真库（阈值 7 / 提醒开；物品已过期 1 天 → 档位 `E` 已到达）。
CoreDb _seededDb({bool acked = false}) {
  return <String, dynamic>{
    'schemaVersion': 5,
    'threshold': 7,
    'notify': true,
    'dnd': false,
    'analytics': true,
    'continuousMode': true,
    'categories': <dynamic>[],
    'items': <dynamic>[
      <String, dynamic>{
        'id': 'i1',
        'name': '牛奶',
        'cat': 'c_food',
        // 时钟钉在 2026-11-22 → 到期 2026-11-21 = 已过期 1 天（days = -1）。
        'directExpiry': '2026-11-21',
        if (acked) 'ackAt': '2026-11-20T09:00:00.000',
      },
    ],
    'weights': <dynamic>[],
    'ledgerEntries': <dynamic>[],
    'weightSettings': <String, dynamic>{'unit': 'kg'},
    'deviceId': 'd-test0001',
    'lastCategory': null,
    'lastShelfByCat': <String, dynamic>{},
  };
}

/// 真库快照（**逐字节**比对用）。
String _snapshot() => jsonEncode(getDB());

/// 读物品条目的指定字段（真库内）。
Object? _itemField(String key) =>
    ((getDB()!['items']! as List<dynamic>).first as Map<String, dynamic>)[key];

void main() {
  var prevNow = coreNow;
  setUp(() {
    // ⚠️ **钉时钟**（手法同 alerts 金样本）：档位/过期随真实日历滚动会假红。
    prevNow = coreNow;
    coreNow = () => DateTime(2026, 11, 22, 12, 0);
  });
  tearDown(() {
    setDB(null);
    coreNow = prevNow;
  });

  group('C05-1 · 预览趟不污染真库（镜像测试）', () {
    test('M1/M2 普通提醒：落盘失败 → 真库 alerted 不变 + 预览照常产出 fresh 提醒', () async {
      setDB(_seededDb());
      final before = _snapshot();
      expect(_itemField('alerted'), isNull, reason: '前置：去重位未置');

      final result = await alertsScanAlerts(_FailingStorage());

      expect(result.ok, isFalse, reason: '落盘失败 → ok=false（上层不投递）');
      expect(result.alerts, hasLength(1), reason: '**预览照常产出**（下一扫描窗口自然重来的前提）');
      expect(
        _snapshot(),
        before,
        reason:
            '**镜像不变量**：扫描前后真库快照逐字节一致'
            '（alerted 不许在预览阶段写进真库——否则落盘失败后'
            '回滚恢复的仍是已置位状态，提醒永不补发）',
      );
      expect(_itemField('alerted'), isNull, reason: '去重位确实没被预览置位');
    });

    test('M1 终局提示：落盘失败 → 真库 handledAt 不变（归档不提前落库）', () async {
      setDB(_seededDb(acked: true)); // 先别提醒过 + 已过期 → 终局趟唯一目标
      final before = _snapshot();
      expect(_itemField('handledAt'), isNull);

      final result = await alertsScanFinals(_FailingStorage());

      expect(result.ok, isFalse);
      expect(result.finals, hasLength(1), reason: '预览判定出终局提示');
      expect(
        _snapshot(),
        before,
        reason:
            '**镜像不变量**：handledAt 不许在预览阶段写进真库'
            '（否则落盘失败后终局归档被永久吞掉）',
      );
      expect(_itemField('handledAt'), isNull);
    });

    test('M3 落盘趟仍生效：事务成功 → 真库置位/归档照旧（不丢置位）', () async {
      // ⚠️ 种子必须带 `ackAt`：`alertsPassFinals` 只对「先别提醒过」的物品
      //   归档（alerts.dart:109 `if (!coreTruthy(it['ackAt'])) continue`）——
      //   不带 ack 的库终局趟必然空转，第二段断言无从成立。
      //   同一份 ack 种子仍能验证普通提醒趟：静音物品**照常置位**
      //   （alerts.dart:84-90：silenced 只抑制投递，不抑制 `alerted`）。
      setDB(_seededDb(acked: true));
      final storage = _ApplyingStorage();

      final r1 = await alertsScanAlerts(storage);

      expect(r1.ok, isTrue);
      expect(storage.commits, 1, reason: '落盘趟在队列内跑过一次');
      expect(
        coreHasBit(_itemField('alerted'), 'E'),
        isTrue,
        reason: '**置位只发生在成功的事务里**（预览改深拷贝不等于丢置位）',
      );

      final r2 = await alertsScanFinals(storage);
      expect(r2.ok, isTrue);
      expect(_itemField('handledAt'), isNotNull, reason: '终局归档照常落库');
    });

    test('幂等：真库已置位后再扫描 → 不重复产出（去重位在真库生效）', () async {
      setDB(_seededDb());
      final storage = _ApplyingStorage();
      await alertsScanAlerts(storage);
      final afterFirst = _snapshot();

      final second = await alertsScanAlerts(storage);

      expect(second.alerts, isEmpty, reason: '已置位 → 不重复提醒');
      expect(_snapshot(), afterFirst, reason: '重复扫描不再改库');
    });
  });
}
