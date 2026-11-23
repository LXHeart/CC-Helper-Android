// ============================================================================
// storage/storage_service.dart —— 存储编排层（`storage.js` 的语义对照重写）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.2（`storage.js`（926 行） +
//       `storage-runtime.js`（100 行）→ `storage/` **语义对照重写**，非逐行翻译）
//       + §3 C-1「六模块存储信封 Dart schema」+ §2.4「RawStore 抽象 + 三态 +
//       sameRaw + maintenance gate 语义原样」。
//
// 【映射来源】miniprogram/utils/storage.js
// 【护栏】tools/node_golden/fixtures/storage.json ⇄ test/l1_golden/
//
// 【重写说明（JS Promise 队列 → Dart async）】
//   · JS 的 `wx.setStorage`（异步）+ `wx.setStorageSync`（同步）→ Dart 的
//     `RawStore.write`（异步）+ 同键再写（影子键）。**顺序语义保留**：
//     主键成功 → 才写影子键（这是「可保证的事实」，不是「意图」）。
//   · JS 的 `writeChain`（Promise 链）→ Dart 的 `SerialWriteQueue`（串行队列）。
//   · JS 的 `runtime`（maintenance gate）→ Dart 的 `MaintenanceGate`。
//
// 【核心纪律（照搬，勿改）】
//   ① **零同步布尔回滚** —— 一切写盘都走 async，成功/失败分支分别处理；
//   ② **回滚是快照式** —— 取**操作前**的值，不靠自减；
//   ③ **读盘四态**（待办）/ **五态**（主库）：空 ≠ 损坏 ≠ 版本不认识 ≠ IO 错误；
//   ④ **坏结构也是「数据损坏」** —— 留副本 + 提示，**不静默清空用户真实数据**；
//   ⑤ **清空全部必须连 `_corrupted` 副本一起删**（隐私承诺）；
//   ⑥ **备份 = 12 键**（L1 的 11 键 + `todo`）；**todo 读失败 → 整体导出失败**
//      （不得以空数组冒充完整备份）。
// ============================================================================

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core_logic/core/core.dart';
import '../core_logic/todo/todo.dart';
import '../core_logic/weight/weight.dart';
import 'device_id.dart';
import 'maintenance_gate.dart';
import 'migrate.dart';
import 'queue.dart';
import 'raw_store.dart';

/// 存储追踪开关（**编译期常量**；`--dart-define=kStorageTrace=true` 才开）。
///
/// ⚠️ **默认全静**：不开时所有探针**一行都不输出**（release 也不噪声）。
/// ⚠️ **只在复跑取证时开**（D-B3-04 归因；架构裁定 §2.3）。
const bool kStorageTraceEnabled = bool.fromEnvironment('kStorageTrace');

/// 门控追踪输出（**一行一条**；经 `adb logcat -s flutter` 采集）。
///
/// ⚠️ **用 [debugPrint] 不用 `print`**（裁定 §2.3：`print` 在 release AOT 里不受控）。
void storageTrace(String tag, String message) {
  if (!kStorageTraceEnabled) return;
  debugPrint('[storage-trace][$tag] $message');
}

/// 信封里某个集合的长度（**读不出来 → -1**；探针用）。
int _traceLen(Object? raw) => raw is List ? raw.length : -1;

/// 存储键常量（与小程序一致，不新造）。
class StorageKeys2 {
  const StorageKeys2._();

  /// 主键。
  static const String main = 'shelf-life-manager-v1';

  /// 偏好影子键（主键整份损坏时用它把用户的关键选择救回来）。
  static const String prefs = 'shelf-life-manager-v1_prefs';

  /// 损坏副本（检测到主键损坏时留一份供事后诊断）。
  static const String corrupted = 'shelf-life-manager-v1_corrupted';

  /// 清空 undo journal。
  static const String clearUndo = 'shelf-life-manager-v1_clear_undo';

  /// 待办独立键。
  static const String todo = 'shelf-life-manager-v1_todo';
}

/// 提醒阈值的合法闭集（只有这四个值合法）。
const List<int> storageThresholdSet = <int>[3, 7, 15, 30];

/// 主库读盘状态。
class StorageReadState {
  /// 构造读盘结果。
  const StorageReadState({
    required this.state,
    required this.writable,
    required this.corrupted,
    required this.deviceIdFresh,
    this.db,
    this.raw,
    this.moduleErrors = const <String, String>{},
    this.loadError = false,
  });

  /// 读盘状态：`ok` / `empty` / `corrupted` / `badVersion` / `ioError`。
  final String state;

  /// 是否允许写入。
  final bool writable;

  /// 是否走了损坏分支。
  final bool corrupted;

  /// 本次加载**新生成**了设备标识（调用方必须立刻落盘，否则下次冷启动会再生成）。
  final bool deviceIdFresh;

  /// 库对象（损坏且不可写时为 null）。
  final Map<String, dynamic>? db;

  /// 原始内容（损坏时带出来，供留副本用）。
  final Object? raw;

  /// 模块级错误（`weights` / `ledgerEntries` 结构非法时记一笔）。
  final Map<String, String> moduleErrors;

  /// 是否读失败（界面据此显示「读取失败」而不是空态）。
  final bool loadError;
}

/// 清空结果（结构化；**不谎报清空完成**）。
class StorageClearResult {
  /// 构造清空结果。
  const StorageClearResult({
    required this.ok,
    required this.mainDeleted,
    required this.status,
    required this.reason,
    this.failures = const <String>[],
    this.recoveryRequired = false,
    this.reportCount,
  });

  /// 是否清空成功。
  final bool ok;

  /// 主键是否已删（= 清空是否完成）。
  final bool mainDeleted;

  /// 状态：`cleared` / `failed` / `busy` / `recoveryRequired` / `outcomeUnknown`。
  final String status;

  /// 原因码。
  final String reason;

  /// 失败项（键名 / slot 名）。
  final List<String> failures;

  /// 是否需要进恢复态。
  final bool recoveryRequired;

  /// 清空前的物品数（用于如实上报「清掉了 N 件」）。
  final int? reportCount;
}

/// 备份结果（12 键信封）。
class StorageBackupResult {
  /// 构造备份结果。
  const StorageBackupResult({required this.ok, this.json, this.reason, this.todoState});

  /// 是否成功。
  final bool ok;

  /// 12 键 JSON 文本。
  final String? json;

  /// 失败原因（`todoReadFailed` / `mainReadFailed` / `exportFailed`）。
  final String? reason;

  /// 待办读盘状态（排查用）。
  final String? todoState;
}

/// 待办读盘状态（四态 · F-07 异常表）。
class TodoReadResult {
  /// 构造读盘结果。
  const TodoReadResult({
    required this.state,
    required this.tasks,
    this.envelope,
  });

  /// 状态：`empty` / `ok` / `corrupted` / `badVersion` / `ioError`。
  final String state;

  /// 条目（只在 `ok` 时有内容）。
  final List<TodoTask> tasks;

  /// 存储信封的可用副本（`empty` / `ok` 时有；读不出来 → null）。
  final Map<String, dynamic>? envelope;
}

/// 待办存储层（独立键；照搬 `todo-store.js` 的语义）。
class TodoStore {
  /// 构造待办存储层。
  TodoStore({required this.rawStore, WriteQueue? queue})
      : queue = queue ?? SerialWriteQueue();

  /// 底层原始存储。
  final RawStore rawStore;

  /// 待办独立键。
  static const String todoKey = StorageKeys2.todo;

  /// 信封结构版本。
  static const int todoVersion = todoSchemaVersion;

  /// 「读不出来」判定（**页面层只能用这一个**）。
  ///
  /// ⚠️ `empty`（本机没有待办 = 正常态）**不算**错误 → 否则新用户看到「读取失败」。
  /// ⚠️ **不认识的状态一律算「读不出来」**（**不猜**）——宁可显示错误态，也不显示空态。
  static bool isReadError(String state) => !(state == 'ok' || state == 'empty');

  /// 空信封（**合法空态**，不是错误态）。
  static Map<String, dynamic> emptyEnvelope() => <String, dynamic>{
        'version': todoVersion,
        'tasks': <dynamic>[],
        'updatedAt': 0,
      };

  /// 串行写队列（与主库共用一条链 → 写入串行化）。
  final WriteQueue queue;

  /// 会话草稿表（**进程内内存**；不落盘 → 备份里不会带出用户没确认过的待办）。
  final Map<String, Object?> drafts = <String, Object?>{};

  /// 读盘 + 状态（四态：`empty` / `ok` / `corrupted` / `badVersion` / `ioError`）。
  Future<TodoReadResult> loadState() async {
    final raw = await rawStore.read(todoKey);
    if (raw.state == RawReadState.absent) {
      return TodoReadResult(
        state: 'empty',
        tasks: const <TodoTask>[],
        envelope: emptyEnvelope(),
      );
    }
    if (raw.state == RawReadState.ioError) {
      return const TodoReadResult(state: 'ioError', tasks: <TodoTask>[]);
    }
    Object? parsed;
    var broken = false;
    try {
      final value = raw.value;
      parsed = value is String ? jsonDecode(value) : value;
    } catch (_) {
      broken = true; // ⚠️ **JSON 解析失败 = 数据坏了**（不是「没有待办」）
    }
    List<dynamic>? list;
    if (!broken) {
      if (parsed is List) {
        list = parsed; // 旧格式：裸数组（无版本号）→ 照旧认
      } else if (parsed is Map && parsed['tasks'] is List) {
        list = parsed['tasks'] as List<dynamic>;
      } else {
        broken = true; // ⚠️ **合法 JSON ≠ 合法待办数据**（结构不对 = 坏了）
      }
    }
    if (broken) {
      return const TodoReadResult(state: 'corrupted', tasks: <TodoTask>[]);
    }
    // ⚠️ **版本不认识**（形状可能变了 → **不猜、不静默当空**）。
    if (parsed is Map && parsed['version'] != null) {
      final version = parsed['version'];
      final numVersion = version is num
          ? version
          : num.tryParse(version.toString()) ?? double.nan;
      if (numVersion.isNaN || numVersion.toInt() != todoVersion) {
        return const TodoReadResult(state: 'badVersion', tasks: <TodoTask>[]);
      }
    }
    // ⚠️ **归一化必须走 L1 的 `normTasks`**（唯一一份）。
    final normalized = todoNormTasks(list);
    // ⚠️ **静默丢条目 = 损坏**（不许把「丢了一条」说成「正常」）。
    if (normalized.length != list!.length) {
      return const TodoReadResult(state: 'corrupted', tasks: <TodoTask>[]);
    }
    // ⚠️ 信封的 `updatedAt` = **存储原值**（裸数组的旧格式没有信封 → 记 0）。
    final updatedAt = (parsed is Map && parsed['updatedAt'] is num)
        ? (parsed['updatedAt']! as num).toInt()
        : 0;
    return TodoReadResult(
      state: 'ok',
      tasks: normalized,
      envelope: <String, dynamic>{
        'version': todoVersion,
        'tasks': normalized,
        'updatedAt': updatedAt,
      },
    );
  }

  /// 读盘（**宽容版**：坏数据也返回数组；状态仍由 [loadState] 给）。
  Future<List<TodoTask>> load() async {
    final r = await loadState();
    return r.state == 'ok' ? r.tasks : <TodoTask>[];
  }

  /// 未完成条数（角标计数用）。
  Future<int> countPending() async {
    final tasks = await load();
    var n = 0;
    for (final t in tasks) {
      if (t['done'] != true) n++;
    }
    return n;
  }

  /// **读 → 改 → 写**（写路径唯一入口）。
  ///
  /// ⚠️ **读不出来时一律不写**（否则「删一条」会把它余下的全覆盖掉）。
  /// ⚠️ **空库 → 必须能写**（新用户一条待办都存不进去 = P0）。
  ///
  /// 返回 `{ok, reason, tasks}`；`reason` ∈ {`""`, `readFailed`, `notFound`,
  /// `saveFailed`, `busy`}（与原 JS 同一套取值）。
  Future<Map<String, dynamic>> mutate(
    List<TodoTask>? Function(List<TodoTask> tasks) fn,
  ) async {
    return queue.submit<Map<String, dynamic>>(() async {
      final r = await loadState();
      if (isReadError(r.state)) {
        return <String, dynamic>{
          'ok': false,
          'reason': 'readFailed',
          'tasks': <TodoTask>[],
        };
      }
      final before = List<TodoTask>.from(r.tasks);
      List<TodoTask>? next;
      try {
        next = fn(before);
      } catch (_) {
        return <String, dynamic>{
          'ok': false,
          'reason': 'saveFailed',
          'tasks': <TodoTask>[],
        };
      }
      if (next == null) {
        return <String, dynamic>{
          'ok': false,
          'reason': 'notFound',
          'tasks': <TodoTask>[],
        };
      }
      final ok = await write(next);
      return <String, dynamic>{
        'ok': ok,
        'reason': ok ? '' : 'saveFailed',
        'tasks': ok ? next : <TodoTask>[],
      };
    });
  }

  /// 写回（独立键 + 带版本号）。
  Future<bool> write(List<TodoTask> tasks) async {
    final envelope = <String, dynamic>{
      'version': todoVersion,
      'tasks': tasks,
      'updatedAt': coreNow().millisecondsSinceEpoch,
    };
    return rawStore.write(todoKey, jsonEncode(envelope));
  }

  /// 清空（**只删待办那一个键**；其他工具的数据与识别密钥不受影响）。
  Future<bool> clear() async {
    final ok = await queue.submit<bool>(() => rawStore.remove(todoKey));
    if (ok) clearDrafts();
    return ok;
  }

  /// 取一份会话草稿（**没有就是 null**）。
  Object? getDraft(String key) => drafts[key];

  /// 存一份会话草稿（同 key 覆盖）。
  void setDraft(String key, Object? draft) {
    drafts[key] = draft;
  }

  /// 删掉一份会话草稿（**只删这一格**）。
  void deleteDraft(String key) {
    drafts.remove(key);
  }

  /// 清空整张会话草稿表（**不依赖页面栈** → 栈外残留的草稿也一并作废）。
  void clearDrafts() {
    drafts.clear();
  }
}

/// 存储编排层（照搬 `storage.js` 的可观察语义）。
class StorageService {
  /// 构造存储层。
  StorageService({
    required this.rawStore,
    required this.todoStore,
    EnvelopeMigrator? migrator,
    MaintenanceGate? gate,
    WriteQueue? queue,
  })  : migrator = migrator ?? EnvelopeMigratorImpl(),
        gate = gate ?? MaintenanceGate(),
        queue = queue ?? SerialWriteQueue();

  /// 底层原始存储。
  final RawStore rawStore;

  /// 待办存储层。
  final TodoStore todoStore;

  /// 迁移器。
  final EnvelopeMigrator migrator;

  /// 维护闸门。
  final MaintenanceGate gate;

  /// 写队列。
  final WriteQueue queue;

  String _readState = 'initializing';
  Map<String, String> _moduleErrors = <String, String>{};

  /// 「曾成功录入的件数」（**只增不减**；模块级状态，不在库对象里）。
  int everAdded = 0;

  /// 「添加到我的小程序」引导条的关闭位（模块级状态）。
  bool favHintOff = false;

  /// 当前读盘状态。
  String get readState => _readState;

  /// 模块级错误。
  Map<String, String> get moduleErrors => Map<String, String>.from(_moduleErrors);

  /// 是否允许写入（读资格正常 + 无模块级错误 + gate 开放）。
  bool get canWrite =>
      gate.isOpen &&
      (_readState == 'ok' || _readState == 'empty') &&
      _moduleErrors.isEmpty;

  /// 读失败的结果（**不伪装空库**）。
  StorageReadState _readFailure(String state) {
    _readState = state;
    return StorageReadState(
      state: state,
      writable: false,
      corrupted: state == 'corrupted',
      deviceIdFresh: false,
      db: getDB() ?? coreDefaults(),
      loadError: true,
      moduleErrors: _moduleErrors,
    );
  }

  /// 读盘（主键 + 影子键）。
  ///
  /// [recoverCorrupted] 为真时走**受保护恢复**（留损坏副本 → 重置落盘 → 沿用影子键
  /// 里的既有 deviceId 与隐私偏好）。
  Future<StorageReadState> load({bool recoverCorrupted = false}) async {
    final res = await _loadNow();
    if (res.state == 'corrupted' && recoverCorrupted) {
      return _recoverCorrupted(res);
    }
    return res;
  }

  /// 读盘的内部实现（**不走队列**；只在**队列临界区内**调用）。
  ///
  /// ⚠️ **D-B4-01（批 5）**：本方法会 **`setDB` 换库 + 重置 `readState`** →
  ///   **绝不能在队列外直调** → 调用方必须把它排进**既有写队列**
  ///   （`exportBackup` / `reloadFromDisk` 都这么做）→ 与在途写互斥。
  Future<StorageReadState> _loadNow() async {
    _readState = 'initializing';
    _moduleErrors = <String, String>{};
    final main = await rawStore.read(StorageKeys2.main);
    final prefsRead = await rawStore.read(StorageKeys2.prefs);
    if (main.state == RawReadState.ioError || prefsRead.state == RawReadState.ioError) {
      return _readFailure('ioError');
    }

    var prefs = <String, dynamic>{};
    if (prefsRead.state == RawReadState.present) {
      try {
        final raw = prefsRead.value;
        final decoded = raw is String ? jsonDecode(raw) : raw;
        if (decoded is Map) prefs = Map<String, dynamic>.from(decoded);
      } catch (_) {
        prefs = <String, dynamic>{};
      }
    }

    Object? parsed;
    Object? raw;
    var corrupted = false;
    if (main.state == RawReadState.present) {
      raw = main.value;
      try {
        parsed = raw is String ? jsonDecode(raw) : raw;
      } catch (_) {
        corrupted = true;
      }
      if (parsed is! Map) corrupted = true;
    }

    // 版本不认识 → **不猜**（形状可能变了）。
    if (!corrupted && parsed is Map && parsed.containsKey('schemaVersion')) {
      final v = parsed['schemaVersion'];
      final n = v is num ? v.toInt() : coreJsNumber(v).toInt();
      if (n < 1 || n > migrator.currentSchemaVersion) {
        return _readFailure('badVersion');
      }
    }

    // ⚠️ **合法 JSON ≠ 合法数据库**：结构错同样是「数据损坏」。
    if (!corrupted && main.state == RawReadState.present) {
      final structurallyBad = !(parsed is Map &&
          !identical(parsed, <dynamic>[]) &&
          parsed['items'] is List &&
          (parsed['categories'] == null || parsed['categories'] is List));
      if (structurallyBad) corrupted = true;
    }

    if (!corrupted && parsed is Map && parsed['items'] is List) {
      for (final key in <String>['weights', 'ledgerEntries']) {
        final v = parsed[key];
        if (v != null && v is! List) _moduleErrors[key] = 'invalidCollection';
      }
      // 「曾录入件数」**只在主键有效时恢复**。
      everAdded = (prefs['everAdded'] is num) ? (prefs['everAdded'] as num).toInt() : 0;
      favHintOff = prefs['favHintOff'] == true;
      final hadDeviceId = coreTruthy(parsed['deviceId']);
      final db = <String, dynamic>{
        'schemaVersion':
            parsed.containsKey('schemaVersion') ? parsed['schemaVersion'] : 5,
        'threshold': _validThreshold(parsed['threshold']),
        'notify': parsed.containsKey('notify') ? parsed['notify'] : true,
        'dnd': parsed['dnd'] == true,
        'analytics': parsed.containsKey('analytics') ? parsed['analytics'] : true,
        'continuousMode':
            parsed.containsKey('continuousMode') ? parsed['continuousMode'] : true,
        'categories': (parsed['categories'] is List && (parsed['categories'] as List).isNotEmpty)
            ? parsed['categories']
            : coreDefaultCategories
                .map((Map<String, dynamic> c) => Map<String, dynamic>.from(c))
                .toList(),
        'items': parsed['items'],
        'weights': parsed['weights'] is List ? parsed['weights'] : <dynamic>[],
        'ledgerEntries':
            parsed['ledgerEntries'] is List ? parsed['ledgerEntries'] : <dynamic>[],
        'weightSettings': weightNormSettings(parsed['weightSettings']),
        'deviceId': coreTruthy(parsed['deviceId']) ? parsed['deviceId'] : _newDeviceId(),
        'lastCategory': parsed.containsKey('lastCategory') ? parsed['lastCategory'] : null,
        'lastShelfByCat': parsed['lastShelfByCat'] is Map ? parsed['lastShelfByCat'] : <String, dynamic>{},
      };
      final migrated = await migrator.migrate(db);
      if (!migrated.ok) {
        return _readFailure('ioError');
      }
      final finalDb = migrated.db!;
      _readState = 'ok';
      storageTrace('P1', 'setDB@loadNow-ok id=${identityHashCode(finalDb)} weights=${_traceLen(finalDb['weights'])} ledgerEntries=${_traceLen(finalDb['ledgerEntries'])} items=${_traceLen(finalDb['items'])}');
      setDB(finalDb);
      return StorageReadState(
        state: _readState,
        writable: canWrite,
        corrupted: false,
        deviceIdFresh: !hadDeviceId,
        db: finalDb,
        moduleErrors: _moduleErrors,
      );
    }

    // ⚠️ **恢复用户的关键选择**（主键坏了 ≠ 用户的选择作废）。
    if (!corrupted) {
      everAdded = 0;
      favHintOff = prefs['favHintOff'] == true;
    }
    final freshFromPrefs = !coreTruthy(prefs['deviceId']);
    final fresh = <String, dynamic>{
      'schemaVersion': 5,
      'threshold': _validThreshold(prefs['threshold']),
      'notify': prefs.containsKey('notify') ? prefs['notify'] : true,
      'dnd': prefs['dnd'] == true,
      'analytics': prefs.containsKey('analytics') ? prefs['analytics'] : true,
      'continuousMode':
          prefs.containsKey('continuousMode') ? prefs['continuousMode'] : true,
      'lastCategory': null,
      'lastShelfByCat': <String, dynamic>{},
      'deviceId': coreTruthy(prefs['deviceId']) ? prefs['deviceId'] : _newDeviceId(),
      'categories': coreDefaultCategories
          .map((Map<String, dynamic> c) => Map<String, dynamic>.from(c))
          .toList(),
      'items': <dynamic>[],
      'weights': <dynamic>[],
      'weightSettings': weightNormSettings(null),
      'ledgerEntries': <dynamic>[],
    };
    final migrated = await migrator.migrate(fresh);
    final finalFresh = migrated.ok ? migrated.db! : fresh;
    _readState = corrupted ? 'corrupted' : 'empty';
    if (!corrupted) {
      storageTrace('P1', 'setDB@loadNow-empty id=${identityHashCode(finalFresh)} weights=${_traceLen(finalFresh['weights'])} ledgerEntries=${_traceLen(finalFresh['ledgerEntries'])} items=${_traceLen(finalFresh['items'])}');
      setDB(finalFresh);
    }
    return StorageReadState(
      state: _readState,
      writable: canWrite,
      corrupted: corrupted,
      deviceIdFresh: !corrupted && freshFromPrefs,
      db: corrupted ? (getDB() ?? finalFresh) : finalFresh,
      raw: raw,
      moduleErrors: _moduleErrors,
      loadError: corrupted,
    );
  }

  /// 受保护恢复（留损坏副本 → 重置落盘 → 沿用影子键里的 deviceId 与隐私偏好）。
  Future<StorageReadState> _recoverCorrupted(StorageReadState res) async {
    final copied = await _copyCorruptedNow(res.raw);
    if (!copied) return res;
    final recoveryDb = res.db ?? coreDefaults();
    final written = await rawStore.write(StorageKeys2.main, jsonEncode(recoveryDb));
    if (!written) return res;
    storageTrace('P1', 'setDB@recoverCorrupted id=${identityHashCode(recoveryDb)} weights=${_traceLen(recoveryDb['weights'])} ledgerEntries=${_traceLen(recoveryDb['ledgerEntries'])} items=${_traceLen(recoveryDb['items'])}');
    setDB(recoveryDb);
    everAdded = 0;
    _readState = 'ok';
    await _writePrefs();
    return StorageReadState(
      state: _readState,
      writable: true,
      corrupted: true,
      deviceIdFresh: false,
      db: recoveryDb,
      moduleErrors: const <String, String>{},
    );
  }

  /// 损坏副本（**必须排进统一写队列**；清空时不得让副本落在「已清空」之后）。
  Future<bool> writeCorruptedCopy(Object? raw) async {
    if (_readState != 'corrupted') return false;
    final main = await rawStore.read(StorageKeys2.main);
    if (main.state != RawReadState.present) return false;
    if (!_sameRawValue(main.value, raw)) return false;
    return _copyCorruptedNow(raw);
  }

  /// 写损坏副本并回读校验。
  Future<bool> _copyCorruptedNow(Object? raw) async {
    final ok = await rawStore.write(StorageKeys2.corrupted, raw is String ? raw : jsonEncode(raw));
    if (!ok) return false;
    final copy = await rawStore.read(StorageKeys2.corrupted);
    return copy.state == RawReadState.present && _sameRawValue(copy.value, raw);
  }

  /// 落盘（主键 → 影子键）。
  ///
  /// ⚠️ **「已受理」不等于「已落盘」** —— 成功提示只能在成功分支给。
  /// ⚠️ **出队时以当前 `getDB()` 为真相源序列化**（排队期间调用方持有的旧引用可能已回滚）。
  Future<bool> save(
    Map<String, dynamic> db, {
    bool quiet = false,
    bool keepCorrupted = false,
    bool grantAnalytics = false,
  }) async {
    if (!canWrite) {
      // ⚠️ **照搬 JS**：`canWrite()` 为假 → 非静默写要弹失败提示（静默写不弹）。
      if (!quiet) showToast(failToastText);
      return false;
    }
    return queue.submit(() async {
      if (!canWrite) return false;
      final dbNow = getDB() ?? db;
      final payload = <String, dynamic>{
        ...dbNow,
        if (grantAnalytics) 'analytics': true,
      };
      final ok = await rawStore.write(StorageKeys2.main, jsonEncode(payload));
      if (!ok) {
        // ⚠️ quiet 失败**不弹 toast**，但**必须留痕**（原实现是 console.warn）。
        lastWarn = '保存失败: storageWriteFailed';
        // ⚠️ **非静默写失败 → 弹失败提示**（照搬 JS `save()` 的 fail 分支）。
        if (!quiet) showToast(failToastText);
        return false;
      }
      if (grantAnalytics) dbNow['analytics'] = true;
      // ── 主键落盘成功 → 影子键写入（顺序可保证）──
      await _writePrefs();
      // ── 主键成功 → 按约定清理损坏副本（恢复路径豁免）──
      if (!keepCorrupted && !quiet) {
        await _cleanupCorruptedQuiet();
      }
      return true;
    });
  }

  /// 清理损坏副本（**失败不撤销已成功的主保存**；下次成功保存重试）。
  Future<bool> _cleanupCorruptedQuiet() async {
    final ok = await rawStore.remove(StorageKeys2.corrupted);
    return ok;
  }

  /// 写影子键（**只在主键成功之后调用**）。
  Future<void> _writePrefs() async {
    final db = getDB() ?? <String, dynamic>{};
    await rawStore.write(StorageKeys2.prefs, jsonEncode(<String, dynamic>{
      'analytics': db['analytics'] != false,
      'continuousMode': db['continuousMode'] != false,
      'notify': db['notify'] != false,
      'dnd': db['dnd'] == true,
      'threshold': db['threshold'],
      'everAdded': everAdded,
      'favHintOff': favHintOff,
      'deviceId': db['deviceId'],
    }));
  }

  /// 用户可见的写操作统一入口（**落盘失败就回滚，且绝不谎报成功**）。
  ///
  /// ⚠️ **回滚必须是快照式**；⚠️ **模块级计数单独快照**（不在库对象里）。
  Future<bool> commit(
    Object? Function() apply, {
    String? okMessage,
  }) async {
    if (!canWrite) {
      showToast(failToastText);
      return false;
    }
    return queue.submit(() async {
      if (!canWrite) {
        showToast(failToastText);
        return false;
      }
      final snapshot = jsonEncode(getDB() ?? <String, dynamic>{});
      final everBefore = everAdded;
      final favBefore = favHintOff;
      Object? result;
      try {
        result = apply();
        // ⚠️ **兑现值被拒也要回滚**（照搬 JS：Promise 拒绝分支 → 快照回滚 + 失败提示）。
        if (result is Future) result = await result;
      } catch (_) {
        _rollback(snapshot, everBefore, favBefore);
        showToast(failToastText);
        return false;
      }
      // ⚠️ **apply 的兑现值决定成败**（照搬 JS：apply 返回 save() 的 Promise，
      //   其兑现值为假 → 视为失败 → 快照式回滚）。
      if (result != true) {
        // ⚠️ **兑现值为假 → 只回滚，不弹失败提示**（照搬 JS）：
        //   失败提示由 `save()` 自己按 quiet 决定（静默写不弹）→ 这里再弹 = 重复提示。
        _rollback(snapshot, everBefore, favBefore);
        return false;
      }
      if (okMessage != null && okMessage.isNotEmpty) {
        showToast(okMessage);
      }
      return true;
    });
  }

  /// 最近一次成功提示（测试可观测；生产由界面消费）。
  String? lastToast;

  /// 最近一次失败提示（测试可观测）。
  String? lastFailToast;

  /// 最近一次失败留痕（quiet 路径；**不弹 toast 但必须有痕**）。
  String? lastWarn;

  /// 唯一的失败提示文案（照搬 JS `i18n.t("toast.saveFailed")`）。
  static const String failToastText = '保存失败，请重试';

  /// 已发出的提示（**按发出顺序**；`wx.showToast` 的可观察替身）。
  ///
  /// ⚠️ **为什么要有这条通道**：`lastToast` / `lastFailToast` 两个字段表达不了
  ///   「一次都没弹」与「弹了一次」的区别（值都是 null）→ 金样本要断言
  ///   **提示条数**与**第一条是不是成功提示**，必须有一份**有序**的提示流水。
  final List<String> toasts = <String>[];

  /// 弹一条提示（**唯一出口** → 计数与顺序可比）。
  void showToast(String message) {
    toasts.add(message);
    if (message == failToastText) {
      lastFailToast = message;
    } else {
      lastToast = message;
    }
  }

  /// 回滚（**快照式**，不是自减）。
  ///
  /// ⚠️ **只回滚，不弹提示**：提示由调用方决定（照搬 JS：兑现值为假 → 静默回滚；
  ///   抛异常 / 承诺被拒 → 回滚 + 失败提示）。
  void _rollback(String snapshot, int everBefore, bool favBefore) {
    final restored = jsonDecode(snapshot) as Map<String, dynamic>;
    storageTrace('P1', 'setDB@rollback id=${identityHashCode(restored)} weights=${_traceLen(restored['weights'])} ledgerEntries=${_traceLen(restored['ledgerEntries'])} items=${_traceLen(restored['items'])}');
    setDB(restored);
    everAdded = everBefore;
    favHintOff = favBefore;
  }

  /// 清空全部（含密钥与临时态；undo journal 机制照搬）。
  ///
  /// ⚠️ **D-B4-01（批 5 · R3 串行化）**：清空会 **`setDB` 换库 + 重置
  ///   `readState`** → 原来**绕过写队列** → 与在途写交错 → 撕裂
  ///   （在途写把已删的主键又写回来 → 冷启动数据"复活"）。
  ///   现在**整个清空体排进既有同一条写队列**（`service.queue`）：
  ///   快照 → 删主键 → 删附属 → 换库 全在**一个队列任务**里完成 →
  ///   与 `commit` / `save` / `reloadFromDisk` / `exportBackup` **互斥**
  ///   （发起顺序 = 完成顺序）。**零新原语**（裁定 X5：不新建锁 / 不新建队列）。
  /// ⚠️ **gate 时序与语义原样保留**：`close(preparing)` 在**入队前**
  ///   （挡住新写入口：`canWrite` 恒假 → 新写被入口拒绝）；
  ///   队列排空（**在途写先完整落盘 / 回滚**）后才删键 + 换库。
  /// ⚠️ **失败语义不变**：删附属失败 → 已删槽位还原 + `recoveryRequired`；
  ///   快照读失败 / 删主键失败 → `gate.open()` + 如实报失败。
  Future<StorageClearResult> clearAll() async {
    if (!gate.isOpen) {
      return StorageClearResult(
        ok: false,
        mainDeleted: false,
        status: 'busy',
        reason: gate.reason,
      );
    }
    // ⚠️ **gate.close 在入队前**（挡住新写入口）。
    await gate.close(MaintenancePhase.preparing);
    // ⚠️ **临界段排进既有写队列**（发起顺序 = 完成顺序 → 在途写先落盘）。
    return queue.submit<StorageClearResult>(_clearAllInQueue);
  }

  /// 清空全部的**队列临界体**（D-B4-01）。
  ///
  /// ⚠️ **必须整段在同一个队列任务里**：快照 → 删主键 → 删附属 → 换库，
  ///   中间**不能让在途写插进来**（否则主键删完又被写回来 → 数据"复活"）。
  /// ⚠️ **临界体内不再排新任务**（队列纪律 ⑤）：本段只做原始 IO 与
  ///   `setDB`（都不排队）→ **不死锁**。
  Future<StorageClearResult> _clearAllInQueue() async {
    // 快照各槽位（**只删主键成功后才删附属**）。
    final slots = <String>['main', 'prefs', 'aiKey', 'todo', 'corrupted'];
    final keys = <String>[
      StorageKeys2.main,
      StorageKeys2.prefs,
      'shelf-life-manager-v1_aikey',
      StorageKeys2.todo,
      StorageKeys2.corrupted,
    ];
    final entries = <Map<String, dynamic>>[];
    for (var i = 0; i < slots.length; i++) {
      final read = await rawStore.read(keys[i]);
      if (read.state == RawReadState.ioError) {
        gate.open();
        return StorageClearResult(
          ok: false,
          mainDeleted: false,
          status: 'failed',
          reason: 'snapshotReadFailed',
          failures: <String>[slots[i]],
        );
      }
      entries.add(read.state == RawReadState.present
          ? <String, dynamic>{'slot': slots[i], 'present': true, 'value': read.value}
          : <String, dynamic>{'slot': slots[i], 'present': false});
    }

    // ⚠️ **先删主键**（主键删失败 → 附属键都还在，不得先删附属再删主键）。
    final mainRemoved = await rawStore.remove(keys[0]);
    if (!mainRemoved) {
      gate.open();
      return StorageClearResult(
        ok: false,
        mainDeleted: false,
        status: 'failed',
        reason: 'deleteFailed',
        // ⚠️ **删除失败记的是键名**（照搬 JS 的 `restoreJournal(..., [target.key])`）；
        //   快照读失败才记**槽位名**（JS：`[target.slot]`）。
        failures: <String>[keys[0]],
      );
    }
    final failures = <String>[];
    final removedSlots = <int>[];
    for (var i = 1; i < slots.length; i++) {
      final removed = await rawStore.remove(keys[i]);
      if (!removed) {
        // ⚠️ **首个失败即停止**（不得继续删后面的附属键），
        //   并把**已删的槽位还原**（照搬 `restoreJournal` 的回滚）。
        // ⚠️ **failures 记的是键名**（照搬 JS 的 `restoreJournal(..., [target.key])`）。
        failures.add(keys[i]);
        for (final idx in removedSlots.reversed) {
          final entry = entries[idx];
          if (entry['present'] == true) {
            await rawStore.write(keys[idx], entry['value'] as Object);
          }
        }
        gate.setPhase(MaintenancePhase.recoveryRequired);
        return StorageClearResult(
          ok: false,
          mainDeleted: false,
          status: 'failed',
          reason: 'deleteFailed',
          failures: failures,
        );
      }
      removedSlots.add(i);
    }

    // 重置库（**items 归零，默认分类保留** → 清空后应用仍可用）。
    final db = getDB() ?? coreDefaults();
    final cleared = <String, dynamic>{
      'schemaVersion': 5,
      'threshold': db['threshold'] ?? 7,
      'notify': db['notify'] ?? true,
      'dnd': db['dnd'] ?? false,
      'analytics': db['analytics'] ?? true,
      'continuousMode': db['continuousMode'] ?? true,
      'lastCategory': null,
      'lastShelfByCat': <String, dynamic>{},
      'deviceId': db['deviceId'] ?? _newDeviceId(),
      'categories': coreDefaultCategories
          .map((Map<String, dynamic> c) => Map<String, dynamic>.from(c))
          .toList(),
      'items': <dynamic>[],
      'weights': <dynamic>[],
      'weightSettings': weightNormSettings(null),
      'ledgerEntries': <dynamic>[],
    };
    storageTrace('P1', 'setDB@clearAll id=${identityHashCode(cleared)} weights=${_traceLen(cleared['weights'])} ledgerEntries=${_traceLen(cleared['ledgerEntries'])} items=${_traceLen(cleared['items'])}');
    setDB(cleared);
    everAdded = 0;
    favHintOff = false;
    _readState = 'empty';
    _moduleErrors = <String, String>{};
    gate.open();
    return const StorageClearResult(
      ok: true,
      mainDeleted: true,
      status: 'cleared',
      reason: '',
    );
  }

  /// 导出 12 键备份（**todo 读失败 → 整体导出失败**）。
  ///
  /// ⚠️ **D-B4-01（批 5 · R3 串行化）**：`_loadNow` 会 **`setDB` 换库 +
  ///   重置 `readState`** → 原来**直调 `_loadNow`（绕过写队列）** → 与在途写
  ///   交错 → 撕裂（导出的内容与刚落盘的内容对不上）。
  ///   现在**整个导出体排进既有同一条写队列**（`service.queue`）：
  ///   重读盘 + 换库 + 取快照都在**一个临界区**内完成 → 与 `commit` /
  ///   `save` / `reloadFromDisk` / `clearAll` **互斥**（发起顺序 = 完成顺序）。
  ///   **零新原语**（裁定 X5：不新建锁 / 不新建队列）。
  /// ⚠️ **失败语义不变**：重读仍坏 → 保留旧内存态并如实报失败
  ///   （`mainReadFailed`）；待办读失败 → 整体导出失败（`todoReadFailed`）。
  Future<StorageBackupResult> exportBackup([int? now]) async {
    if (!gate.isOpen) {
      return StorageBackupResult(ok: false, reason: gate.reason);
    }
    // ⚠️ **临界体内不再排新任务**（队列纪律 ⑤）：本段只调 `_loadNow` 与
    //   `todoStore.loadState()`（**都不排队**）→ **不死锁**。
    return queue.submit<StorageBackupResult>(() async {
      if (!gate.isOpen) return StorageBackupResult(ok: false, reason: gate.reason);
      await _loadNow();
      if (!gate.isOpen) return StorageBackupResult(ok: false, reason: gate.reason);
      if (!canWrite) {
        return const StorageBackupResult(ok: false, reason: 'mainReadFailed');
      }
      final todoRes = await todoStore.loadState();
      if (todoRes.state == 'corrupted' ||
          todoRes.state == 'badVersion' ||
          todoRes.state == 'ioError') {
        return StorageBackupResult(
          ok: false,
          reason: 'todoReadFailed',
          todoState: todoRes.state,
        );
      }
      final payload = jsonDecode(coreExportPayload()) as Map<String, dynamic>;
      if (now != null) payload['exportedAt'] = DateTime.fromMillisecondsSinceEpoch(now).toUtc().toIso8601String();
      payload['todo'] = todoExportTasksPayload(todoRes.tasks, <String, dynamic>{
        'updatedAt': (todoRes.envelope?['updatedAt'] ?? 0),
      });
      return StorageBackupResult(
        ok: true,
        json: jsonEncode(payload),
        reason: '',
        todoState: todoRes.state,
      );
    });
  }

  /// 阈值合法性（**只有四个值合法**）。
  int _validThreshold(Object? raw) {
    if (raw is num && storageThresholdSet.contains(raw.toInt())) return raw.toInt();
    return 7;
  }

  /// 新设备标识（`d-` + 8 位**随机**十六进制；**每次生成都是新标识**）。
  ///
  /// ⚠️ **照搬 `storage.js` 的 `newDeviceId()`（随机 8 位十六进制）**：
  ///   **不能**用时钟派生 —— 同一毫秒内两次生成会撞成同一个标识，
  ///   且两台设备同一毫秒冷启动会撞标识（JS 侧旧缺陷探针
  ///   「两次空存储加载生成不同 deviceId」依赖的就是这条语义）。
  /// ⚠️ **撞号就重发**：JS 侧纯随机 → 两次生成撞号概率 2^-32；这里把
  ///   「每次生成都是新标识」做成**确定保证** → 金样本不引入随机抖动。
  /// ⚠️ **唯一实现在 `storage/device_id.dart`**（与 `migrate.dart` 共用一份，
  ///   避免「时钟派生 / 随机派生」两套口径）。
  String _newDeviceId() => newDeviceId();
}

/// 两个原始值是否等价（照搬 `sameRaw` 语义）。
bool _sameRawValue(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key)) return false;
      if (!_sameRawValue(a[key], b[key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_sameRawValue(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}
