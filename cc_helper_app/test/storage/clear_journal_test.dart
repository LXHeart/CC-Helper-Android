// ============================================================================
// test/storage/clear_journal_test.dart —— 批 7 · D-221 **持久 undo journal**
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-24-batch7/DISPATCH-data.md §二.B
//       + cc_helper_app/tool/l1_golden/source/utils/storage.js 的 `clearAll()`（:753-832）、
//         `decodeJournal`（:587-601）、`restoreJournal`（:692+）、`CLEAR_SLOTS`（:561）
//       + requirements/overview.md OV-2（失败不假报成功）
//
// 【覆盖（D-221 协议逐条）】
//   J1  正常清空后删除 journal，核对夹具中预置的七个槽。
//   J2  journal 写失败（写不进）→ `journalWriteFailed` + 磁盘原样；
//   J3  journal 读回不一致 → pending `recoveryRequired/journalVerifyFailed`；
//   J4  删槽失败 → **按 journal 回滚**（数据还原 + journal 被删）；
//   J5  删 journal 时 IO_ERROR → pending `outcomeUnknown/commitUnconfirmed`；
//   J6  启动恢复（recoverNow）处理清空中断，非法 journal 返回 `recoveryRequired/journalInvalid`。
//   J7  入口 prior 存在时优先恢复，本次清空被消费掉。
//   J8  快照无法序列化往返 → `snapshotUnsupported`。
//   J9  journal 键和 chat 键均不入清空全部的 15 槽。
//   J10 导出 24 键不变量（逐键核对冻结清单，不含密钥，todo 读失败则整体失败）。
//   J11 快照与 journal 读取失败等分支。
//   J12 **清空全部保留用户偏好**（AD-014 · Android 有意语义）——含 D-B8-02 的
//      **跨重启面**三条：① 影子**存在**→删→重写→冷启动重载逐值保留（临时态取
//      **非零前置** → 归零可证伪）；② 影子**缺失**→删(no-op)→重写（新建）；
//      ③ 影子**写失败**→清空仍成功 + 留痕（**残余限制**：重载会回落默认，
//      **不在该用例断言为成功**）；批 9 收口补「影子首写失败→同队列内重试」；
//      批 10 S10-3（C06-2）补**体重单位/身高/目标跨清空保留**（非默认前置
//      → 「保留」可证伪；体重**记录**照清；含**跨重启面**——影子键携带
//      `weightSettings`，清空后未再写盘即冷启动也保留，AD-014 收口）。
//   J13 旧键名密钥文件的一次性迁移（F3）。
//   J14 **PA-2A 步骤 4（P1-A）**：每日规划草稿槽 —— 14 槽 / journal v8；在途
//      v7 journal 仍按自身 13 条 entries 还原。当前 v9 保留 dailyPlan 的原位置，
//      草稿整键进快照。草稿槽删失败按 journal 回滚，读不出来不删。清空成功
//      后草稿键被删。
//   J15 **PA-2B 步骤 4（P1-C）**：定时任务槽 —— 15 槽 / journal v9；在途 v8
//      journal 仍按自身 14 条 entries 还原；新清空写 v9（末条 = scheduledTasks、
//      任务信封整键进快照）；任务槽删失败按 journal 回滚、读不出来不删；清空
//      成功后任务键被删；模块级 `ScheduledTaskStore.clear()` 只删任务键（待办 /
//      日程 / 主信封含的提醒位原样）。
//
// 【夹具】沿用 `test/support/fake_raw_store.dart` 的 `FakeRawStore`；
//   需要「写进去的内容与读回来的不一致」「删 journal 时回读 IO_ERROR」时
//   **派生**一个（不改共享夹具 → 不影响其他席位；手法同批 4/5）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/maintenance_gate.dart';
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/scheduled_task_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// 主信封（**字段照搬 C-1**）。
Map<String, dynamic> _envelope({
  List<Map<String, dynamic>> items = const <Map<String, dynamic>>[],
}) {
  return <String, dynamic>{
    'schemaVersion': 5,
    'threshold': 7,
    'notify': true,
    'dnd': false,
    'analytics': true,
    'continuousMode': true,
    'categories': <dynamic>[],
    'items': items,
    'weights': <dynamic>[],
    'ledgerEntries': <dynamic>[],
    'weightSettings': <String, dynamic>{'unit': 'kg'},
    'deviceId': 'd-test0001',
    'lastCategory': null,
    'lastShelfByCat': <String, dynamic>{},
  };
}

/// 一条物品记录。
Map<String, dynamic> _item(String id, String name) => <String, dynamic>{
  'id': id,
  'name': name,
  'categoryId': 'c1',
  'createdAt': 0,
  'expiresAt': 0,
  'status': 'fresh',
};

/// 槽位表（**与 `clearSlots` 同序**；测试自建一份 → 免得两边一起漂）。
const List<List<String>> _slotTable = <List<String>>[
  <String>['main', 'shelf-life-manager-v1'],
  <String>['prefs', 'shelf-life-manager-v1_prefs'],
  <String>['aiKey', 'shelf-life-manager-v1_aikey'],
  <String>['todo', 'shelf-life-manager-v1_todo'],
  <String>['corrupted', 'shelf-life-manager-v1_corrupted'],
];

/// 造一份合法 journal 的 `entries`（[present] 里的键 = present=true）。
List<Map<String, dynamic>> _entries(Map<String, Object?> present) {
  return <Map<String, dynamic>>[
    for (final slot in _slotTable)
      present.containsKey(slot[1])
          ? <String, dynamic>{
              'slot': slot[0],
              'present': true,
              'value': present[slot[1]],
            }
          : <String, dynamic>{'slot': slot[0], 'present': false},
  ];
}

/// 造一份合法 journal（**模拟上次清空中途断电**留下的东西）。
String _journalJson(
  Map<String, Object?> present, {
  String operationId = 'clear-test-1',
}) {
  return jsonEncode(<String, dynamic>{
    'version': 1,
    'kind': 'clearAllUndo',
    'operationId': operationId,
    'createdAt': 1700000000000,
    'entries': _entries(present),
  });
}

/// 构造一个**内存后端**的存储服务（**不装载**；装载会触发启动恢复）。
StorageService _newService(RawStore store) {
  final queue = SerialWriteQueue();
  return StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
}

/// journal 写进去的内容与读回来的**不一致**（模拟写盘损坏 / 被别的进程改写）。
class _TamperJournalStore extends FakeRawStore {
  @override
  Future<bool> write(String key, Object value) async {
    if (key == 'shelf-life-manager-v1_clear_undo') {
      return super.write(
        key,
        '{"version":1,"kind":"clearAllUndo",'
        '"operationId":"tampered","createdAt":1,"entries":[]}',
      );
    }
    return super.write(key, value);
  }
}

/// 删 journal 时**回读读不出来**（JS `removeRawState` 的 fail 分支 → IO_ERROR）。
///
/// ⚠️ **文件仍在**（JS 侧 remove 失败 → 文件没删 → 回读又失败 → IO_ERROR）。
class _JournalRemoveIoErrorStore extends FakeRawStore {
  @override
  Future<RawReadState> removeState(String key) async {
    if (key == 'shelf-life-manager-v1_clear_undo') {
      // ⚠️ **不删文件**（模拟「删不掉」）→ 回读又读不出来 → IO_ERROR。
      return RawReadState.ioError;
    }
    return super.removeState(key);
  }
}

/// journal 写入**报失败但内容确实落盘**（读回看着对）。
class _FalseWriteJournalStore extends FakeRawStore {
  @override
  Future<bool> write(String key, Object value) async {
    if (key == 'shelf-life-manager-v1_clear_undo') {
      await super.write(key, value);
      return false; // ⚠️ **写进去了、但报失败**
    }
    return super.write(key, value);
  }
}

/// 偏好影子键**第一次写报失败**、之后照常（D-B8-02 重试收口用例）。
///
/// ⚠️ **只编排 `prefs` 这一个键**（journal / 主键 / 待办照常）——
///   「第一次失败 → 重试成功」的瞬时故障形态。
class _RetryThenOkPrefsStore extends FakeRawStore {
  bool _prefsFirstWriteDone = false;

  @override
  Future<bool> write(String key, Object value) async {
    if (key == 'shelf-life-manager-v1_prefs' && !_prefsFirstWriteDone) {
      _prefsFirstWriteDone = true;
      return false; // ⚠️ 第一次：报失败（内容**不落盘**）
    }
    return super.write(key, value);
  }
}

/// 可编排 journal 读 / 删行为的 store（批 7 · F11 分支用例）。
class _JournalBranchStore extends FakeRawStore {
  /// 删 journal 时回读 IO_ERROR（且**不删文件**）。
  bool journalRemoveIoError = false;

  /// 开启后：journal 键**第一次读 present、之后 absent**（journal 在两次读之间消失）。
  bool journalVanishes = false;

  int _journalReads = 0;

  @override
  Future<RawRead> read(String key) async {
    if (key == 'shelf-life-manager-v1_clear_undo' && journalVanishes) {
      _journalReads += 1;
      if (_journalReads > 1) return const RawRead(RawReadState.absent);
    }
    return super.read(key);
  }

  @override
  Future<RawReadState> removeState(String key) async {
    if (key == 'shelf-life-manager-v1_clear_undo' && journalRemoveIoError) {
      return RawReadState.ioError;
    }
    return super.removeState(key);
  }
}

// ── PA-2A 步骤 4（J14）：每日规划草稿槽 + journal v7 → v8 ──────────────────

const String _dailyPlanKey = 'shelf-life-manager-v1_daily_plan';

/// 草稿所属的设备本地日（J14 把 `coreNow` 固定在这一天）。
const String _draftDate = '2026-12-13';

/// J14 的固定时钟：2026-12-13 09:00（设备本地时间）。
DateTime _draftNow() => DateTime(2026, 12, 13, 9);

/// v7 十三槽的「槽位名 → 存储键」（**写死**在测试里：升级前在途 journal 的
/// 真实形状 —— 不引用 `kClearJournalV7SlotNames` / `clearSlots`，免得两边
/// 一起漂时用例照样绿）。
const List<List<String>> _v7SlotTable = <List<String>>[
  <String>['main', 'shelf-life-manager-v1'],
  <String>['prefs', 'shelf-life-manager-v1_prefs'],
  <String>['aiKey', 'shelf-life-manager-v1_aikey'],
  <String>['todo', 'shelf-life-manager-v1_todo'],
  <String>['corrupted', 'shelf-life-manager-v1_corrupted'],
  <String>['notes', 'shelf-life-manager-v1_notes'],
  <String>['habits', 'shelf-life-manager-v1_habits'],
  <String>['sleep', 'shelf-life-manager-v1_sleep'],
  <String>['personalMemory', 'shelf-life-manager-v1_personal_memory'],
  <String>['schedule', 'shelf-life-manager-v1_schedule'],
  <String>['preferences', 'shelf-life-manager-v1_preferences'],
  <String>['weeklySummaries', 'shelf-life-manager-v1_weekly_summaries'],
  <String>['ledgerBudget', 'shelf-life-manager-v1_ledger_budget'],
];

/// v8 十四槽的「槽位名 → 存储键」（**写死**在测试里：PA-2B 升级前在途 journal
/// 的真实形状 —— 不引用 `kClearJournalV8SlotNames` / `clearSlots`，免得两边
/// 一起漂时用例照样绿）。
const List<List<String>> _v8SlotTable = <List<String>>[
  <String>['main', 'shelf-life-manager-v1'],
  <String>['prefs', 'shelf-life-manager-v1_prefs'],
  <String>['aiKey', 'shelf-life-manager-v1_aikey'],
  <String>['todo', 'shelf-life-manager-v1_todo'],
  <String>['corrupted', 'shelf-life-manager-v1_corrupted'],
  <String>['notes', 'shelf-life-manager-v1_notes'],
  <String>['habits', 'shelf-life-manager-v1_habits'],
  <String>['sleep', 'shelf-life-manager-v1_sleep'],
  <String>['personalMemory', 'shelf-life-manager-v1_personal_memory'],
  <String>['schedule', 'shelf-life-manager-v1_schedule'],
  <String>['preferences', 'shelf-life-manager-v1_preferences'],
  <String>['weeklySummaries', 'shelf-life-manager-v1_weekly_summaries'],
  <String>['ledgerBudget', 'shelf-life-manager-v1_ledger_budget'],
  <String>['dailyPlan', 'shelf-life-manager-v1_daily_plan'],
];

/// 当前槽位表 → 「槽位名, 键」对（造当前版本 journal 用；**跟随** `clearSlots`）。
List<List<String>> _currentSlotTable() => <List<String>>[
  for (final slot in clearSlots) <String>[slot.slot, slot.key],
];

/// 按 [slotTable]（顺序即 journal 的 entries 顺序）造一份合法 journal；
/// [present] 里的键 = present=true（模拟「清空做到一半断电」留下的东西）。
String _journalOf(
  List<List<String>> slotTable, {
  required int version,
  Map<String, Object?> present = const <String, Object?>{},
}) {
  return jsonEncode(<String, dynamic>{
    'version': version,
    'kind': 'clearAllUndo',
    'operationId': 'clear-test-v$version',
    'createdAt': 1700000000000,
    'entries': <Map<String, dynamic>>[
      for (final slot in slotTable)
        present.containsKey(slot[1])
            ? <String, dynamic>{
                'slot': slot[0],
                'present': true,
                'value': present[slot[1]],
              }
            : <String, dynamic>{'slot': slot[0], 'present': false},
    ],
  });
}

/// 一份合法的草稿信封落盘文本（**测试自建**，不经 `DailyPlanDraft.toMap`）。
///
/// ⚠️ `version` 必须跟当前 `kDailyPlanVersion`（2）：J14 里有多条用例在恢复 /
///   清空后回读草稿，测试不该依赖读侧对 v1 的懒迁移（M3 兼容路径），
///   所以照当前格式写。
String _draftJson(String dateKey) => jsonEncode(<String, dynamic>{
  'version': 2,
  'dateKey': dateKey,
  'updatedAt': 1700000000000,
  'recommended': <dynamic>[
    <String, dynamic>{'id': 't1', 'title': '交周报'},
  ],
  'selected': null,
  'dismissed': <String>[],
  'eveningCompleted': null,
  'eveningDueToday': null,
});

/// 截获 journal 的落盘内容（回滚前 journal 已写进去 → 看它写的到底是哪个版本）。
class _CaptureJournalStore extends FakeRawStore {
  /// 最近一次写进 journal 键的内容。
  String? journalWritten;

  @override
  Future<bool> write(String key, Object value) async {
    if (key == 'shelf-life-manager-v1_clear_undo') {
      journalWritten = value as String;
    }
    return super.write(key, value);
  }
}

// ── PA-2B 步骤 4（J15）的夹具：定时任务独立键 ──────────────────────────────

/// 定时任务独立键（**写死在测试里** → 键名漂移这里会红）。
const String _scheduledTasksKey = 'shelf-life-manager-v1_scheduled_tasks';

/// 一份合法的定时任务信封落盘文本（**测试自建**，不经 `ScheduledTaskStore`
/// 写路径；形状与存储同构：`{version: 1, tasks: [...], updatedAt}`）。
String _taskEnvelopeJson() => jsonEncode(<String, dynamic>{
  'version': 1,
  'tasks': <dynamic>[
    <String, dynamic>{
      'id': 'st1700000000000n1',
      'title': '交物业费',
      'trigger': <String, dynamic>{
        'repeat': 'weekly',
        'time': '09:00',
        'weekday': 1,
      },
      'actionKind': 'remind',
      'action': <String, dynamic>{'title': '交物业费', 'body': '今晚 9 点交物业费'},
      'status': 'active',
      'createdAt': 1700000000000,
      'updatedAt': 1700000000000,
      'lastRunAt': null,
      'lastResult': null,
      'lastError': null,
      'missedCount': 0,
    },
  ],
  'updatedAt': 1700000000000,
});

void main() {
  setUp(() {
    // ⚠️ `core.getDB()` 是**模块级状态** → 每个用例重置。
    setDB(null);
  });

  test('v9 在途 journal 按旧槽恢复，保留旧协议之外的对话', () async {
    final store = FakeRawStore();
    const chatKey = StorageKeys.chat;
    store.seed(chatKey, 'conversation');
    store.seed(
      'shelf-life-manager-v1_clear_undo',
      _journalOf(
        [
          ..._v8SlotTable,
          ['scheduledTasks', _scheduledTasksKey],
        ],
        version: 9,
        present: {
          'shelf-life-manager-v1': jsonEncode(_envelope()),
          _scheduledTasksKey: _taskEnvelopeJson(),
        },
      ),
    );
    final service = _newService(store);
    await service.load();
    expect(service.lastRecovery?.reason, 'restored');
    expect(store.disk[chatKey], 'conversation');
    expect(store.disk[_scheduledTasksKey], _taskEnvelopeJson());
    expect(store.has('shelf-life-manager-v1_clear_undo'), isFalse);
  });

  group('J1 正常清空（删 journal = 提交）', () {
    test('7 槽全清（含批 9 notes/habits）+ journal 键不留在盘上 + 状态 cleared', () async {
      final store = FakeRawStore();
      store.seed(
        'shelf-life-manager-v1',
        jsonEncode(_envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')])),
      );
      store.seed(
        'shelf-life-manager-v1_prefs',
        jsonEncode(<String, dynamic>{'deviceId': 'd-test0001'}),
      );
      store.seed('shelf-life-manager-v1_aikey', 'sk-secret');
      store.seed(
        'shelf-life-manager-v1_todo',
        jsonEncode(<String, dynamic>{
          'version': 1,
          'tasks': <dynamic>[],
          'updatedAt': 0,
        }),
      );
      store.seed('shelf-life-manager-v1_corrupted', '{ 坏副本');
      // ⚠️ **批 9 新增两槽**：笔记 / 习惯也要真的被清掉（非空断言）。
      store.seed(
        'shelf-life-manager-v1_notes',
        jsonEncode(<String, dynamic>{
          'version': 1,
          'notes': <dynamic>[
            <String, dynamic>{
              'id': 'n1',
              'title': null,
              'body': '充电器',
              'createdAt': 0,
              'updatedAt': 0,
              'source': 'manual',
            },
          ],
          'updatedAt': 0,
        }),
      );
      store.seed(
        'shelf-life-manager-v1_habits',
        jsonEncode(<String, dynamic>{
          'version': 1,
          'habits': <dynamic>[
            <String, dynamic>{
              'id': 'h1',
              'name': '跑步',
              'createdAtLocalDay': '2026-11-01',
            },
          ],
          'checkins': <dynamic>[],
          'updatedAt': 0,
        }),
      );
      final service = _newService(store);
      await service.load();

      final cleared = await service.clearAll();
      expect(cleared.ok, isTrue);
      expect(cleared.status, 'cleared');
      expect(cleared.mainDeleted, isTrue);
      expect(store.has('shelf-life-manager-v1'), isFalse, reason: '主槽位删了');
      expect(
        store.has('shelf-life-manager-v1_aikey'),
        isTrue,
        reason: '清空数据保留密钥',
      );
      expect(
        store.has('shelf-life-manager-v1_todo'),
        isFalse,
        reason: '待办槽位删了',
      );
      expect(
        store.has('shelf-life-manager-v1_corrupted'),
        isFalse,
        reason: '损坏副本槽位删了',
      );
      expect(
        store.has('shelf-life-manager-v1_notes'),
        isFalse,
        reason: '**笔记槽位删了（批 9）**',
      );
      expect(
        store.has('shelf-life-manager-v1_habits'),
        isFalse,
        reason: '**习惯槽位删了（批 9）**',
      );
      expect(
        store.has('shelf-life-manager-v1_clear_undo'),
        isFalse,
        reason: '**journal 键也删了**（删 journal = 提交）',
      );
      // ⚠️ **D-B8-02 · AD-014**：唯一留在盘上的是**偏好影子**（只含偏好、**不含数据**）
      //   → 冷启动才不会被回落成默认偏好（阈值 30→7、deviceId 重生）。
      expect(store.disk.keys.toSet(), <String>{
        'shelf-life-manager-v1_prefs',
        StorageKeys2.aiKey,
      }, reason: '仅保留偏好影子和密钥');
      final shadow = jsonDecode(
        store.disk['shelf-life-manager-v1_prefs']! as String,
      ) as Map<String, dynamic>;
      expect(shadow.containsKey('items'), isFalse, reason: '影子里**不含数据**');
      expect(
        shadow['deviceId'],
        'd-test0001',
        reason: '影子里保留 deviceId（AD-014）',
      );
      expect(service.readState, 'empty');
      expect(service.gate.isOpen, isTrue);
    });
  });

  group('J2 journal 写失败（写不进）', () {
    test('→ failed/journalWriteFailed + 磁盘原样保留 + gate 开放', () async {
      final store = FakeRawStore();
      store.seed(
        'shelf-life-manager-v1',
        jsonEncode(_envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')])),
      );
      final service = _newService(store);
      await service.load();

      store.failWriteKeys.add('shelf-life-manager-v1_clear_undo');
      final cleared = await service.clearAll();

      expect(cleared.ok, isFalse);
      expect(cleared.status, 'failed');
      expect(cleared.reason, 'journalWriteFailed');
      expect(cleared.failures, <String>['journal']);
      expect(
        store.has('shelf-life-manager-v1'),
        isTrue,
        reason: 'journal 没落盘 → **什么都不删**（磁盘原样）',
      );
      expect(store.has('shelf-life-manager-v1_clear_undo'), isFalse);
      expect(service.gate.isOpen, isTrue, reason: '失败 → gate 重新开放');
    });
  });

  group('J3 journal 读回不一致', () {
    test('→ pending recoveryRequired/journalVerifyFailed（不猜、不继续删）', () async {
      final store = _TamperJournalStore();
      store.seed(
        'shelf-life-manager-v1',
        jsonEncode(_envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')])),
      );
      final service = _newService(store);
      await service.load();

      final cleared = await service.clearAll();
      expect(cleared.ok, isFalse);
      expect(cleared.status, 'recoveryRequired');
      expect(cleared.reason, 'journalVerifyFailed');
      expect(cleared.recoveryRequired, isTrue);
      expect(
        service.gate.phase,
        MaintenancePhase.recoveryRequired,
        reason: '待恢复 → 不可写',
      );
      expect(service.canWrite, isFalse);
    });
  });

  group('J4 删槽失败 → 按 journal 回滚', () {
    test('已删的槽位被还原 + journal 被删 + status failed/deleteFailed', () async {
      final store = FakeRawStore();
      store.seed(
        'shelf-life-manager-v1',
        jsonEncode(_envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')])),
      );
      store.seed(
        'shelf-life-manager-v1_prefs',
        jsonEncode(<String, dynamic>{'deviceId': 'd-test0001'}),
      );
      store.seed('shelf-life-manager-v1_aikey', 'sk-secret');
      store.seed(
        'shelf-life-manager-v1_todo',
        jsonEncode(<String, dynamic>{
          'version': 1,
          'tasks': <dynamic>[],
          'updatedAt': 0,
        }),
      );
      final service = _newService(store);
      await service.load();

      store.failRemoveKeys.add('shelf-life-manager-v1_todo');
      final cleared = await service.clearAll();

      expect(cleared.ok, isFalse);
      expect(cleared.status, 'failed');
      expect(cleared.reason, 'deleteFailed');
      expect(cleared.failures, <String>['shelf-life-manager-v1_todo']);
      expect(
        store.has('shelf-life-manager-v1'),
        isTrue,
        reason: '**按 journal 回滚**：主键被还原',
      );
      expect(store.has('shelf-life-manager-v1_prefs'), isTrue);
      expect(store.has('shelf-life-manager-v1_aikey'), isTrue);
      expect(
        store.has('shelf-life-manager-v1_clear_undo'),
        isFalse,
        reason: '回滚完成后 journal 必须删掉',
      );
      expect(service.gate.isOpen, isTrue);
    });
  });

  group('J5 删 journal 时 IO_ERROR', () {
    test('→ pending outcomeUnknown/commitUnconfirmed（不谎报清空成功）', () async {
      final store = _JournalRemoveIoErrorStore();
      store.seed(
        'shelf-life-manager-v1',
        jsonEncode(_envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')])),
      );
      final service = _newService(store);
      await service.load();

      final cleared = await service.clearAll();
      expect(cleared.ok, isFalse);
      expect(cleared.status, 'outcomeUnknown');
      expect(cleared.reason, 'commitUnconfirmed');
      expect(cleared.recoveryRequired, isTrue);
      expect(service.gate.phase, MaintenancePhase.outcomeUnknown);
      // ⚠️ **期望值 = Node 基线实跑输出**（小程序权威实现同款分支：
      //   删 journal 失败 **且回读也读不出来** → IO_ERROR → outcomeUnknown；
      //   实跑输出 remainingKeys = 仅剩 journal 本身）。
      expect(store.disk.keys.toList()..sort(), <String>[
        'shelf-life-manager-v1_clear_undo',
      ], reason: '槽位都删掉了、journal 还在（删不掉）→ **与 Node 基线逐字一致**');
    });
  });

  group('J6 启动恢复（recoverNow）', () {
    test('上次清空中途断电 → 冷启动自动按 journal 还原（不弹确认）', () async {
      final store = FakeRawStore();
      // 断电时的盘面：journal 在、主键**已被删**、其余键还在。
      store.seed(
        'shelf-life-manager-v1_prefs',
        jsonEncode(<String, dynamic>{'deviceId': 'd-test0001'}),
      );
      store.seed('shelf-life-manager-v1_aikey', 'sk-secret');
      store.seed(
        'shelf-life-manager-v1_clear_undo',
        _journalJson(<String, Object?>{
          'shelf-life-manager-v1': jsonEncode(
            _envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')]),
          ),
          'shelf-life-manager-v1_prefs': jsonEncode(<String, dynamic>{
            'deviceId': 'd-test0001',
          }),
          'shelf-life-manager-v1_aikey': 'sk-secret',
        }),
      );

      final service = _newService(store);
      final state = await service.load();

      expect(state.state, 'ok', reason: '还原后重读盘 → 正常可写');
      expect(
        store.has('shelf-life-manager-v1'),
        isTrue,
        reason: '**按 journal 还原**：主键回来了',
      );
      expect(
        store.has('shelf-life-manager-v1_clear_undo'),
        isFalse,
        reason: 'journal 被消费掉了',
      );
      expect(
        (getDB()!['items']! as List<dynamic>).length,
        1,
        reason: '还原的是**断电前**的数据',
      );
      expect(service.lastRecovery, isNotNull, reason: '恢复结果如实上报');
      expect(
        service.lastRecovery!.ok,
        isFalse,
        reason: '恢复是**消费** journal，不重复报「清空成功」',
      );
    });

    test(
      'journal 非法 → pending recoveryRequired/journalInvalid（不按半份快照还原）',
      () async {
        final store = FakeRawStore();
        store.seed('shelf-life-manager-v1', jsonEncode(_envelope()));
        store.seed('shelf-life-manager-v1_clear_undo', '{ 这不是合法 journal');

        final service = _newService(store);
        final state = await service.load();

        expect(state.state, 'ioError', reason: '如实进入读不出来态（不假装空库）');
        expect(service.lastRecovery!.status, 'recoveryRequired');
        expect(service.lastRecovery!.reason, 'journalInvalid');
        expect(service.gate.phase, MaintenancePhase.recoveryRequired);
        expect(
          store.has('shelf-life-manager-v1_clear_undo'),
          isTrue,
          reason: '非法 journal **不删**（留给人工/下次排查）',
        );
      },
    );
  });

  group('J7 入口 prior 存在 → 恢复优先于一切用户操作', () {
    test('clearAll 先还原旧 journal（本次清空被消费掉，数据不被清）', () async {
      final store = FakeRawStore();
      store.seed(
        'shelf-life-manager-v1_prefs',
        jsonEncode(<String, dynamic>{'deviceId': 'd-test0001'}),
      );
      store.seed(
        'shelf-life-manager-v1_clear_undo',
        _journalJson(<String, Object?>{
          'shelf-life-manager-v1': jsonEncode(
            _envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')]),
          ),
        }),
      );

      final service = _newService(store);
      // ⚠️ **不装载**：`load()` 会先做**启动恢复**把 journal 消费掉 →
      //   这里要测的是「用户点清空时才发现有 prior journal」的路径。
      final cleared = await service.clearAll();
      expect(cleared.ok, isFalse);
      expect(cleared.status, 'failed');
      expect(cleared.reason, 'restored');
      expect(store.has('shelf-life-manager-v1'), isTrue);
      expect(
        (getDB()!['items']! as List<dynamic>).length,
        1,
        reason: '**恢复优先**：旧数据被还原，本次清空没有执行',
      );
      expect(
        store.has('shelf-life-manager-v1_clear_undo'),
        isFalse,
        reason: 'journal 被消费掉（不重复弹确认）',
      );
    });
  });

  group('J8 快照无法序列化往返', () {
    test('→ failed/snapshotUnsupported（不删任何东西）', () async {
      final store = FakeRawStore();
      // ⚠️ 主键的值**不可 JSON 序列化** → journal 往返校验必然失败。
      store.seed('shelf-life-manager-v1', Object());
      final service = _newService(store);
      await service.load();

      final cleared = await service.clearAll();
      expect(cleared.ok, isFalse);
      expect(cleared.status, 'failed');
      expect(cleared.reason, 'snapshotUnsupported');
      expect(
        store.has('shelf-life-manager-v1'),
        isTrue,
        reason: '快照不合格 → **什么都不删**',
      );
      expect(store.has('shelf-life-manager-v1_clear_undo'), isFalse);
    });
  });

  group('J9 journal 键与 chat 键的归属', () {
    test('journal 键不属 CLEAR_SLOTS；chat 键纳入 clearAll', () async {
      final store = FakeRawStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope()));
      store.seed(
        'shelf-life-manager-v1_chat',
        jsonEncode(<String, dynamic>{
          'version': 1,
          'entries': <dynamic>[],
          'updatedAt': 0,
        }),
      );
      final service = _newService(store);
      await service.load();

      // ⚠️ **PA-2B 步骤 4（P1-C）**：14 槽 → **15 槽**（尾部追加 `scheduledTasks`）。
      expect(clearSlots.length, 16);
      expect(
        clearSlots.map((ClearSlot s) => s.slot).toList(),
        <String>[
          'main',
          'prefs',
          'todo',
          'corrupted',
          'notes',
          'habits',
          'sleep',
          'personalMemory',
          'schedule',
          'preferences',
          'weeklySummaries',
          'ledgerBudget',
          'dailyPlan',
          'scheduledTasks',
          'chat',
          'chatArchives',
        ],
        reason:
            '槽位表 = JS `CLEAR_SLOTS` 5 槽 + 批 9 两槽 + P1-4 睡眠一槽'
            '（habits 后）+ 个人记忆 + P1-1 一槽 + P1-2 两槽 + P1-3 一槽'
            ' + PA-2A 每日规划草稿一槽 + PA-2B 定时任务一槽（同序，新槽在尾）',
      );
      expect(
        clearSlots.any(
          (ClearSlot s) => s.key == 'shelf-life-manager-v1_clear_undo',
        ),
        isFalse,
        reason: '**journal 键不属被清槽位**（它是 undo 记录）',
      );
      expect(
        clearSlots.any((ClearSlot s) => s.key == 'shelf-life-manager-v1_chat'),
        isTrue,
        reason: '对话纳入清空范围',
      );

      final cleared = await service.clearAll();
      expect(cleared.ok, isTrue);
      expect(
        store.has('shelf-life-manager-v1_chat'),
        isFalse,
        reason: '清空全部删除对话历史',
      );
    });
  });

  group('J10 导出信封 24 键不变量（PA-3A 新增联动记录与归档话题）', () {
    test(
      '导出键集 = 冻结清单（24 键（含个人记忆、日程、睡眠、对话历史、偏好 / 周摘要、预算订阅、定时任务、联动记录与归档话题） · 不含密钥）',
      () async {
        final store = FakeRawStore();
        store.seed(
          'shelf-life-manager-v1',
          jsonEncode(
            _envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')]),
          ),
        );
        store.seed('shelf-life-manager-v1_aikey', 'sk-secret');
        // 预置笔记和习惯数据，验证这两个键不以空数组冒充。
        // ⚠️ **P0-5**：预置对话数据 → `chat` 键携带真实历史（不是空信封冒充）。
        store.seed(
          'shelf-life-manager-v1_notes',
          jsonEncode(<String, dynamic>{
            'version': 1,
            'notes': <dynamic>[
              <String, dynamic>{
                'id': 'n1',
                'title': null,
                'body': '充电器在抽屉',
                'createdAt': 0,
                'updatedAt': 0,
                'source': 'manual',
              },
            ],
            'updatedAt': 0,
          }),
        );
        store.seed(
          'shelf-life-manager-v1_habits',
          jsonEncode(<String, dynamic>{
            'version': 1,
            'habits': <dynamic>[
              <String, dynamic>{
                'id': 'h1',
                'name': '跑步',
                'createdAtLocalDay': '2026-11-01',
              },
            ],
            'checkins': <dynamic>[
              <String, dynamic>{
                'habitId': 'h1',
                'dateKey': '2026-11-20',
                'updatedAt': 0,
              },
            ],
            'updatedAt': 0,
          }),
        );
        store.seed(
          'shelf-life-manager-v1_chat',
          jsonEncode(<String, dynamic>{
            'version': 1,
            'entries': <dynamic>[
              <String, dynamic>{
                'id': 'c1',
                'role': 'user',
                'text': '牛奶什么时候过期？',
                'createdAt': 1000,
              },
              <String, dynamic>{
                'id': 'c2',
                'role': 'agent',
                'text': '牛奶明天过期。',
                'createdAt': 2000,
                'memoryDerived': true,
              },
            ],
            'updatedAt': 2000,
          }),
        );
        // 预置日程，验证日程键不以空数组冒充。
        store.seed(
          'shelf-life-manager-v1_schedule',
          jsonEncode(<String, dynamic>{
            'version': 1,
            'events': <dynamic>[
              <String, dynamic>{
                'id': 's1',
                'title': '开会',
                'startDate': '2026-11-27',
                'startTime': '15:00',
                'endDate': null,
                'endTime': null,
                'location': '三楼会议室',
                'note': '',
                'repeat': 'none',
                'reminder': <String, dynamic>{'mode': 'atDeadline'},
                'linkedTodoId': null,
                'linkedExpiryId': null,
                'createdAt': 0,
                'updatedAt': 0,
                'source': 'manual',
                'lastRemindedAtMs': null,
              },
            ],
            'updatedAt': 0,
          }),
        );
        final service = _newService(store);
        await service.load();

        final backup = await service.exportBackup();
        expect(backup.ok, isTrue);
        final payload = jsonDecode(backup.json!) as Map<String, dynamic>;
        expect(payload.keys.toSet(), <String>{
          'schemaVersion',
          'exportedAt',
          'threshold',
          'notify',
          'dnd',
          'analytics',
          'categories',
          'items',
          'weights',
          'weightSettings',
          'ledgerEntries',
          'todo',
          'notes',
          'habits',
          'schedule',
          'sleep',
          'personalMemory',
          'chat',
          'preferences',
          'weeklySummaries',
          'ledgerBudget',
          'scheduledTasks',
          'crossDomainLinks',
          'chat.archives',
        }, reason: '导出 24 键（原 22 键 + crossDomainLinks + chat.archives，逐键核对）');
        expect(
          backup.json!.contains('sk-secret'),
          isFalse,
          reason: '**不含密钥**（OV-7）',
        );
        // ⚠️ **P0-5**：对话历史随备份导出（真实内容，不是空信封冒充）。
        final chatPayload = payload['chat']! as Map<String, dynamic>;
        expect(chatPayload['version'], 1);
        final chatEntries = chatPayload['entries']! as List<dynamic>;
        expect(chatEntries, hasLength(2));
        expect(
          (chatEntries[1] as Map<String, dynamic>)['memoryDerived'],
          isTrue,
          reason: '记忆派生标记随备份走（恢复后记忆与历史可对上）',
        );
        // ⚠️ 新域键携带真实数据（不是空数组冒充，AUX-AC-23）。
        expect(
          (payload['notes']! as Map<String, dynamic>)['notes']!
              as List<dynamic>,
          hasLength(1),
        );
        final habitsPayload = payload['habits']! as Map<String, dynamic>;
        expect(habitsPayload['habits']! as List<dynamic>, hasLength(1));
        expect(habitsPayload['checkins']! as List<dynamic>, hasLength(1));
        final schedulePayload = payload['schedule']! as Map<String, dynamic>;
        expect(schedulePayload['events']! as List<dynamic>, hasLength(1));
      },
    );

    test('todo 读失败 → 整体导出失败（不拿空数据冒充完整备份）', () async {
      final store = FakeRawStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope()));
      store.seed('shelf-life-manager-v1_todo', '{ 这不是合法 JSON');
      final service = _newService(store);
      await service.load();

      final backup = await service.exportBackup();
      expect(backup.ok, isFalse);
      expect(backup.reason, 'todoReadFailed');
      expect(backup.json, isNull);
    });

    test('批 9 · **笔记读失败 → 整体导出失败**（不以空数组冒充，AUX-AC-23）', () async {
      final store = FakeRawStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope()));
      store.seed('shelf-life-manager-v1_notes', '{ 笔记坏了');
      final service = _newService(store);
      await service.load();

      final backup = await service.exportBackup();
      expect(backup.ok, isFalse);
      expect(backup.reason, 'notesReadFailed');
      expect(backup.notesState, 'corrupted');
      expect(backup.json, isNull);
    });

    test('批 9 · **习惯读失败 → 整体导出失败**（不以空数组冒充，AUX-AC-23）', () async {
      final store = FakeRawStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope()));
      store.seed(
        'shelf-life-manager-v1_notes',
        jsonEncode(<String, dynamic>{
          'version': 1,
          'notes': <dynamic>[],
          'updatedAt': 0,
        }),
      );
      store.seed(
        'shelf-life-manager-v1_habits',
        jsonEncode(<String, dynamic>{
          'version': 1,
          // ⚠️ 结构非法（habits 不是数组）→ corrupted。
          'habits': '不是数组',
          'checkins': <dynamic>[],
          'updatedAt': 0,
        }),
      );
      final service = _newService(store);
      await service.load();

      final backup = await service.exportBackup();
      expect(backup.ok, isFalse);
      expect(backup.reason, 'habitsReadFailed');
      expect(backup.habitsState, 'corrupted');
      expect(backup.json, isNull);
    });

    test('PA-2A · 盘上有当日草稿 → 导出键集仍 = 24 键冻结清单（不含 dailyPlan）', () async {
      // 草稿的 dateKey 必须是「今天」：`StorageService.load()` 会顺手清掉非
      // 今日草稿（评审 C7）；不固定时钟的话这条用例次日就变成「盘上没草稿」。
      coreNow = _draftNow;
      addTearDown(() => coreNow = DateTime.now);
      final store = FakeRawStore();
      store.seed(
        'shelf-life-manager-v1',
        jsonEncode(_envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')])),
      );
      store.seed(_dailyPlanKey, _draftJson(_draftDate));
      final service = _newService(store);
      await service.load();

      final backup = await service.exportBackup();
      expect(backup.ok, isTrue);
      final payload = jsonDecode(backup.json!) as Map<String, dynamic>;
      expect(payload.keys.length, 24, reason: '备份键数不因草稿键存在而变化');
      expect(payload.keys.toSet(), <String>{
        'schemaVersion',
        'exportedAt',
        'threshold',
        'notify',
        'dnd',
        'analytics',
        'categories',
        'items',
        'weights',
        'weightSettings',
        'ledgerEntries',
        'todo',
        'notes',
        'habits',
        'schedule',
        'sleep',
        'personalMemory',
        'chat',
        'preferences',
        'weeklySummaries',
        'ledgerBudget',
        'scheduledTasks',
        'crossDomainLinks',
        'chat.archives',
      }, reason: '每日规划草稿**不进导出备份**（A7：仅当日有效、可随时重算）');
      expect(payload.containsKey('dailyPlan'), isFalse);
      expect(backup.json!.contains('交周报'), isFalse, reason: '草稿内容也不进备份');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  // 批 7 · F11 · journal 各失败分支的**直接用例**
  // （三审回传：这些分支原先只被间接覆盖 → 现在逐条钉住）
  // ═══════════════════════════════════════════════════════════════════════

  group('J11 · F11 剩余分支', () {
    test('快照读失败 → failed/snapshotReadFailed（失败项记**槽位名**）', () async {
      final store = FakeRawStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope()));
      final service = _newService(store);
      await service.load();

      // ⚠️ 主键读不出来 → 快照读失败（**不许猜**「没有数据」）。
      store.failReadKeys.add('shelf-life-manager-v1');
      final cleared = await service.clearAll();
      expect(cleared.ok, isFalse);
      expect(cleared.status, 'failed');
      expect(cleared.reason, 'snapshotReadFailed');
      expect(cleared.failures, <String>[
        'main',
      ], reason: '快照读失败记的是**槽位名**（删除失败才记键名）');
    });

    test(
      '入口读 journal 失败（IO_ERROR）→ recoveryRequired/journalReadFailed',
      () async {
        final store = FakeRawStore();
        store.seed('shelf-life-manager-v1', jsonEncode(_envelope()));
        final service = _newService(store);
        await service.load();

        store.failReadKeys.add('shelf-life-manager-v1_clear_undo');
        final cleared = await service.clearAll();
        expect(cleared.ok, isFalse);
        expect(cleared.status, 'recoveryRequired');
        expect(cleared.reason, 'journalReadFailed');
        expect(cleared.failures, <String>['journal']);
        expect(service.gate.phase, MaintenancePhase.recoveryRequired);
      },
    );

    test('回滚写不回（槽位还原失败）→ recoveryRequired/restoreFailed', () async {
      final store = FakeRawStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope()));
      store.seed(
        'shelf-life-manager-v1_todo',
        jsonEncode(<String, dynamic>{
          'version': 1,
          'tasks': <dynamic>[],
          'updatedAt': 0,
        }),
      );
      final service = _newService(store);
      await service.load();

      // 删 todo 失败 → 触发回滚；**回滚时主键写不回** → 还原失败。
      store.failRemoveKeys.add('shelf-life-manager-v1_todo');
      store.failWriteKeys.add('shelf-life-manager-v1');
      final cleared = await service.clearAll();
      expect(cleared.ok, isFalse);
      expect(cleared.status, 'recoveryRequired');
      expect(cleared.reason, 'restoreFailed');
      expect(cleared.failures, <String>['main'], reason: '还原失败记的是**槽位名**');
    });

    test(
      'journal 写**报失败但读回看着对** → 按 journal 回滚（failed/journalWriteFailed）',
      () async {
        final store = _FalseWriteJournalStore();
        store.seed(
          'shelf-life-manager-v1',
          jsonEncode(
            _envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')]),
          ),
        );
        final service = _newService(store);
        await service.load();

        final cleared = await service.clearAll();
        expect(cleared.ok, isFalse);
        expect(cleared.status, 'failed');
        expect(cleared.reason, 'journalWriteFailed');
        expect(
          store.has('shelf-life-manager-v1'),
          isTrue,
          reason: '写失败 → **按 journal 回滚**（数据还原，不是清空）',
        );
        expect(store.has('shelf-life-manager-v1_clear_undo'), isFalse);
      },
    );

    test('提交未确认（journal 消失且某槽位还在）→ outcomeUnknown/clearUnconfirmed', () async {
      final store = _JournalBranchStore();
      store.seed(
        'shelf-life-manager-v1',
        jsonEncode(_envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')])),
      );
      final service = _newService(store);
      await service.load();

      // ① 先制造「提交结果不可确认」→ `_unresolved = commit`。
      store.journalRemoveIoError = true;
      final first = await service.clearAll();
      expect(first.status, 'outcomeUnknown');
      expect(first.reason, 'commitUnconfirmed');

      // ② journal 在两次读之间消失 + 某槽位又出现了 → 提交**无法确认**。
      //    ⚠️ 上一步把 gate 关进了 `outcomeUnknown` → `clearAll` 入口会被挡成
      //    `busy`（与 JS 同款：JS 也要靠 `recoverPendingClear` 这类**显式恢复口**
      //    才能重试）。本测试用 `gate.open()` **模拟「恢复口被触发」**，
      //    让 `_unresolved == 'commit'` 的未决状态进入下一次判定。
      service.gate.open();
      store.journalRemoveIoError = false;
      store.journalVanishes = true;
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope()));
      final second = await service.clearAll();
      expect(second.ok, isFalse);
      expect(second.status, 'outcomeUnknown');
      expect(second.reason, 'clearUnconfirmed');
      expect(second.failures, <String>['main'], reason: '指认**哪个槽位**还没清掉');
    });
  });

  group('J12 · F4 清空全部**保留用户偏好**（AD-014 · Android 有意语义）', () {
    test('阈值 / 提醒开关 / 免打扰 / 匿名统计 全部保留（清数据 ≠ 恢复出厂）', () async {
      final store = FakeRawStore();
      final db = _envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')]);
      db['threshold'] = 30;
      db['notify'] = false;
      db['dnd'] = true;
      db['analytics'] = false;
      store.seed('shelf-life-manager-v1', jsonEncode(db));
      final service = _newService(store);
      await service.load();
      expect(getDB()!['threshold'], 30);

      final cleared = await service.clearAll();
      expect(cleared.ok, isTrue);
      final after = getDB()!;
      expect(after['threshold'], 30, reason: '**保留阈值**（AD-014）');
      expect(after['notify'], false, reason: '**保留到期提醒开关**（AD-014）');
      expect(after['dnd'], true, reason: '**保留免打扰**（AD-014）');
      expect(after['analytics'], false, reason: '**保留匿名统计**（AD-014）');
      expect((after['items']! as List<dynamic>).length, 0, reason: '**数据**照清');
      expect((after['ledgerEntries']! as List<dynamic>).length, 0);
      expect((after['weights']! as List<dynamic>).length, 0);
      expect(service.everAdded, 0, reason: '**临时态**（曾录入件数）照清');
      expect(service.favHintOff, isFalse, reason: '**临时态**（引导条）照清');
    });

    test('D-B8-02 · 清空后**冷启动重载**仍保留偏好（落盘面 · 非默认阈值 + deviceId 不变）', () async {
      // ⚠️ **为什么必须另起一个 service 重载**：J12 既有断言只看**内存**值
      //   （清空后内存里阈值确实还是 30）→ **假绿**；D-B8-02 的真缺陷在
      //   **落盘 → 重载**这一跨重启面：5 槽表里含 `prefs` 影子 → 清空把它删了，
      //   而 `_finishCleared` 没重写 → 冷启动 `_loadNow` 走 `fresh` 分支 →
      //   偏好回落默认（阈值 30→7、deviceId 重生）→ 违反 AD-014。
      // ⚠️ **前置必须是「影子存在」**（真实设备清空前 `_prefs.json` 就在盘上）：
      //   本用例预置**非默认**影子 → 覆盖「**存在 → 删 → 重写**」这条真实路径
      //   （只覆盖「缺失 → 删(no-op) → 重写」会漏掉「删了没重写」的真缺陷形态）。
      // ⚠️ **临时态取非零前置**（`everAdded=7` / `favHintOff=true`）→
      //   「临时态归零」才是**可证伪**断言（否则 0→0 / false→false 恒真）。
      final store = FakeRawStore();
      final db = _envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')]);
      db['threshold'] = 30;
      db['notify'] = false;
      db['dnd'] = true;
      db['analytics'] = false;
      db['continuousMode'] = false;
      db['deviceId'] = 'd-b8-seed';
      // ⚠️ 体重 / 账目各放 1 条 → 「数据照清」是**非空断言**（不是空断言）。
      db['weights'] = <dynamic>[
        <String, dynamic>{
          'id': 'w1',
          'weightG': 65000,
          'unit': 'kg',
          'date': '2026-08-08',
        },
      ];
      db['ledgerEntries'] = <dynamic>[
        <String, dynamic>{
          'id': 'l1',
          'amountFen': 3500,
          'type': 'expense',
          'date': '2026-08-08',
        },
      ];
      store.seed('shelf-life-manager-v1', jsonEncode(db));
      // 偏好影子（**非默认** · 与主信封同值）：真实设备上清空前它就在盘上。
      store.seed(
        'shelf-life-manager-v1_prefs',
        jsonEncode(<String, dynamic>{
          'analytics': false,
          'continuousMode': false,
          'notify': false,
          'dnd': true,
          'threshold': 30,
          'everAdded': 7,
          'favHintOff': true,
          'deviceId': 'd-b8-seed',
        }),
      );
      // 密钥槽也预置 → 清空后**必须不存在**（清空全部 = 密钥真的没了）。
      store.seed('shelf-life-manager-v1_aikey', 'sk-user-key');

      final service = _newService(store);
      await service.load();
      expect(getDB()!['threshold'], 30, reason: '前置：阈值已是**非默认** 30');
      expect(service.everAdded, 7, reason: '前置：**临时态非零**（曾录入 7 件）→ 「归零」才可证伪');
      expect(
        service.favHintOff,
        isTrue,
        reason: '前置：**临时态非零**（引导条已关）→ 「归零」才可证伪',
      );

      final writesBefore = store.writeLog.length;
      final cleared = await service.clearAll();
      expect(cleared.ok, isTrue, reason: '清空本身成功（数据清掉）');
      expect(cleared.status, 'cleared');
      expect(cleared.mainDeleted, isTrue);

      // ⚠️ **「删 → 重写」两步都要看得见**（否则「没重写」也能蒙混过关）。
      expect(
        store.removeLog,
        contains('shelf-life-manager-v1_prefs'),
        reason: '影子键在清空时被**删**（5 槽协议）',
      );
      expect(
        store.writeLog.sublist(writesBefore),
        contains('shelf-life-manager-v1_prefs'),
        reason: '清空后**重写**影子键（AD-014 · 同一写队列临界体内）',
      );

      // 临时态归零（**可证伪**：前置 7 / true）。
      expect(service.everAdded, 0, reason: '**临时态**（曾录入件数）照清（前置 7 → 0）');
      expect(
        service.favHintOff,
        isFalse,
        reason: '**临时态**（引导条）照清（前置 true → false）',
      );

      // 影子内容 = **按 AD-014 保留的偏好** + **已清零的临时态**（**不含数据**）。
      final shadow = jsonDecode(
        store.disk['shelf-life-manager-v1_prefs']! as String,
      ) as Map<String, dynamic>;
      expect(shadow['threshold'], 30, reason: '影子保留阈值');
      expect(shadow['notify'], false, reason: '影子保留到期提醒开关');
      expect(shadow['dnd'], true, reason: '影子保留免打扰');
      expect(shadow['analytics'], false, reason: '影子保留匿名统计');
      expect(shadow['continuousMode'], false, reason: '影子保留连续模式');
      expect(shadow['deviceId'], 'd-b8-seed', reason: '影子保留 deviceId');
      expect(shadow['everAdded'], 0, reason: '影子里的**临时态**归零');
      expect(shadow['favHintOff'], isFalse, reason: '影子里的**临时态**归零');
      expect(shadow.containsKey('items'), isFalse, reason: '影子里**不含数据**');

      // ⚠️ **新建 service 对同一 FakeRawStore 装载** = 冷启动（进程重启）语义。
      final reloaded = _newService(store);
      await reloaded.load();
      final after = getDB()!;

      expect(after['threshold'], 30, reason: '**跨重启保留阈值**（AD-014）');
      expect(after['notify'], false, reason: '**跨重启保留到期提醒开关**（AD-014）');
      expect(after['dnd'], true, reason: '**跨重启保留免打扰**（AD-014）');
      expect(after['analytics'], false, reason: '**跨重启保留匿名统计**（AD-014）');
      expect(after['continuousMode'], false, reason: '**跨重启保留连续模式**（AD-014）');
      expect(
        after['deviceId'],
        'd-b8-seed',
        reason: '**跨重启 deviceId 不变**（不被重生）',
      );

      expect((after['items']! as List<dynamic>).length, 0, reason: '**物品**照清');
      expect(
        (after['ledgerEntries']! as List<dynamic>).length,
        0,
        reason: '**账目**照清（前置 1 条 → 非空断言）',
      );
      expect(
        (after['weights']! as List<dynamic>).length,
        0,
        reason: '**体重**照清（前置 1 条 → 非空断言）',
      );
      expect(reloaded.everAdded, 0, reason: '**临时态**（曾录入件数）照清');
      expect(reloaded.favHintOff, isFalse, reason: '**临时态**（引导条）照清');

      // 密钥槽：清空后**不存在**（AD-014 只保留偏好，不保留密钥）。
      expect(
        store.has('shelf-life-manager-v1_aikey'),
        isTrue,
        reason: '清空数据保留密钥',
      );
      expect(store.has('shelf-life-manager-v1'), isFalse, reason: '主键清空后不存在');
    });

    test('D-B8-02 · 盘上**没有**偏好影子时清空 → 冷启动重载仍保留偏好（重写即新建）', () async {
      // ⚠️ **与上一条互补**：上一条覆盖「影子**存在** → 删 → 重写」；
      //   本条覆盖「影子**缺失** → 删(no-op) → 重写（新建）」——
      //   「从未保存过偏好」的新设备就是这个形态（不能只测一条路径）。
      final store = FakeRawStore();
      final db = _envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')]);
      db['threshold'] = 30;
      db['notify'] = false;
      db['dnd'] = true;
      db['analytics'] = false;
      db['continuousMode'] = false;
      db['deviceId'] = 'd-b8-seed';
      store.seed('shelf-life-manager-v1', jsonEncode(db));
      // 密钥槽也预置 → 清空后**必须不存在**（清空全部 = 密钥真的没了）。
      store.seed('shelf-life-manager-v1_aikey', 'sk-user-key');

      final service = _newService(store);
      await service.load();
      expect(getDB()!['threshold'], 30, reason: '前置：阈值已是**非默认** 30');
      expect(
        store.has('shelf-life-manager-v1_prefs'),
        isFalse,
        reason: '前置：盘上**没有**偏好影子',
      );

      final cleared = await service.clearAll();
      expect(cleared.ok, isTrue, reason: '清空本身成功（数据清掉）');

      // ⚠️ **新建 service 对同一 FakeRawStore 装载** = 冷启动（进程重启）语义。
      final reloaded = _newService(store);
      await reloaded.load();
      final after = getDB()!;

      expect(after['threshold'], 30, reason: '**跨重启保留阈值**（AD-014）');
      expect(after['notify'], false, reason: '**跨重启保留到期提醒开关**（AD-014）');
      expect(after['dnd'], true, reason: '**跨重启保留免打扰**（AD-014）');
      expect(after['analytics'], false, reason: '**跨重启保留匿名统计**（AD-014）');
      expect(after['continuousMode'], false, reason: '**跨重启保留连续模式**（AD-014）');
      expect(
        after['deviceId'],
        'd-b8-seed',
        reason: '**跨重启 deviceId 不变**（不被重生）',
      );

      expect((after['items']! as List<dynamic>).length, 0, reason: '**数据**照清');
      expect((after['ledgerEntries']! as List<dynamic>).length, 0);
      expect((after['weights']! as List<dynamic>).length, 0);
      expect(reloaded.everAdded, 0, reason: '**临时态**（曾录入件数）照清');
      expect(reloaded.favHintOff, isFalse, reason: '**临时态**（引导条）照清');

      // 密钥槽：清空后**不存在**（AD-014 只保留偏好，不保留密钥）。
      expect(
        store.has('shelf-life-manager-v1_aikey'),
        isTrue,
        reason: '清空数据保留密钥',
      );
      expect(store.has('shelf-life-manager-v1'), isFalse, reason: '主键清空后不存在');
    });

    test('D-B8-02 · 偏好影子**写失败** → 清空**仍成功** + **留痕**（残余限制：重载会回落默认）', () async {
      // ⚠️ **为什么必须有这条**：清空成功后**重写影子**可能失败（磁盘满 / 权限 /
      //   进程被杀）。该分支**此前零覆盖**（测试有效性席 M4 变异「谎报清空失败」
      //   全绿存活 → 缺口）。
      // ⚠️ **本用例断言的是「不谎报 + 留痕」**：清空语义照旧 + 失败**留痕**。
      // ⚠️ **写失败时重载会回落默认**（阈值 30→7、deviceId 重生）——
      //   这是**已登记的残余限制**（DELIVERY §七），**不在本用例断言为成功**；
      //   本用例**不把该限制写成通过**（AC「重载后不得丢偏好」在**写失败**这一
      //   分支**不满足** → 已作为**遗留风险**登记，待主理人/裁决裁定）。
      final store = FakeRawStore();
      final db = _envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')]);
      db['threshold'] = 30;
      db['notify'] = false;
      db['dnd'] = true;
      db['analytics'] = false;
      db['continuousMode'] = false;
      db['deviceId'] = 'd-b8-seed';
      store.seed('shelf-life-manager-v1', jsonEncode(db));
      store.seed(
        'shelf-life-manager-v1_prefs',
        jsonEncode(<String, dynamic>{
          'analytics': false,
          'continuousMode': false,
          'notify': false,
          'dnd': true,
          'threshold': 30,
          'everAdded': 7,
          'favHintOff': true,
          'deviceId': 'd-b8-seed',
        }),
      );
      store.seed('shelf-life-manager-v1_aikey', 'sk-user-key');

      final service = _newService(store);
      await service.load();
      expect(getDB()!['threshold'], 30, reason: '前置：阈值已是**非默认** 30');

      // ⚠️ 注入失败：**只有偏好影子键写不进去**（journal / 主键 / 待办照常）。
      store.failWriteKeys.add('shelf-life-manager-v1_prefs');

      final cleared = await service.clearAll();
      expect(cleared.ok, isTrue, reason: '**不谎报清空失败**（数据确实清掉了）');
      expect(cleared.status, 'cleared');
      expect(cleared.mainDeleted, isTrue);
      expect(
        service.lastWarn,
        contains('storageWriteFailed'),
        reason: '**留痕**（失败不吞、不静默）',
      );
      expect(
        store.has('shelf-life-manager-v1_prefs'),
        isFalse,
        reason: '影子**确实没写成**（失败分支被真实触发，不是空跑）',
      );

      // 数据键：照清（清空语义不受影子写失败影响）。
      expect(store.has('shelf-life-manager-v1'), isFalse, reason: '主键清空后不存在');
      expect(
        store.has('shelf-life-manager-v1_aikey'),
        isTrue,
        reason: '清空数据保留密钥',
      );
      expect(
        store.has('shelf-life-manager-v1_todo'),
        isFalse,
        reason: '待办槽清空后不存在',
      );
      expect(
        store.has('shelf-life-manager-v1_corrupted'),
        isFalse,
        reason: '损坏副本槽清空后不存在',
      );
      expect(
        store.has('shelf-life-manager-v1_clear_undo'),
        isFalse,
        reason: 'journal 键删了（删 journal = 提交）',
      );

      // 内存侧：偏好照旧（AD-014 的内存语义不受影子写失败影响）。
      expect(getDB()!['threshold'], 30, reason: '内存侧偏好照旧（AD-014）');
      expect(service.everAdded, 0, reason: '**临时态**照清');
      expect(service.favHintOff, isFalse, reason: '**临时态**照清');

      // ⚠️ **残余限制（不在此断言为成功）**：影子没落盘 → 盘上**没有**偏好影子 →
      //   **重载会回落默认**（阈值 30→7、deviceId 重生）。
      //   → 本用例**只验证重载不崩**（读盘正常），
      //   ⚠️ **不把「回落默认」写成通过**（该 AC 子句在写失败分支不满足 → 遗留风险）。
      final reloaded = _newService(store);
      final state = await reloaded.load();
      expect(
        state.state,
        'empty',
        reason: '重载**不崩**（读盘正常；偏好回落默认属**已登记残余限制**，非本用例的成功断言）',
      );
    });

    test('D-B8-02 · 批 9 收口：影子**第一次写失败 → 同一临界体内重试成功** → 冷启动仍保留偏好', () async {
      // ⚠️ **为什么必须有这条**：批 8 的实现只写一次（失败即留痕 → 残余限制 P3
      //   「重载回落默认」）；批 9 S1 收口加**同队列内重试一次**——
      //   「第一次失败、重试成功」这条路径此前零覆盖。
      // ⚠️ 编排：`failWriteKeys` 在第一次影子写后被**摘除**（模拟瞬时压力恢复）
      //   → 第一次 write 返回 false，第二次 write 真正落盘。
      final store = _RetryThenOkPrefsStore();
      final db = _envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')]);
      db['threshold'] = 30;
      db['notify'] = false;
      db['dnd'] = true;
      db['analytics'] = false;
      db['continuousMode'] = false;
      db['deviceId'] = 'd-b8-retry';
      store.seed('shelf-life-manager-v1', jsonEncode(db));
      store.seed(
        'shelf-life-manager-v1_prefs',
        jsonEncode(<String, dynamic>{
          'analytics': false,
          'continuousMode': false,
          'notify': false,
          'dnd': true,
          'threshold': 30,
          'everAdded': 7,
          'favHintOff': true,
          'deviceId': 'd-b8-retry',
        }),
      );
      store.seed('shelf-life-manager-v1_aikey', 'sk-user-key');

      final service = _newService(store);
      await service.load();
      expect(getDB()!['threshold'], 30, reason: '前置：阈值已是**非默认** 30');

      final cleared = await service.clearAll();
      expect(cleared.ok, isTrue, reason: '清空成功（数据清掉；影子重试成功不改变清空语义）');
      expect(cleared.status, 'cleared');
      expect(
        service.prefsWriteAttempts,
        2,
        reason: '**影子重写恰好尝试了两次**（第一次失败 → 同一队列临界体内重试）',
      );
      expect(
        store.has('shelf-life-manager-v1_prefs'),
        isTrue,
        reason: '**重试成功**：影子键落盘（不再触发 lastWarn 留痕）',
      );
      expect(service.lastWarn, isNull, reason: '重试成功 → **无失败留痕**（与两次都失败相区分）');

      // 影子内容 = 按 AD-014 保留的偏好（跨重启面）。
      final shadow = jsonDecode(
        store.disk['shelf-life-manager-v1_prefs']! as String,
      ) as Map<String, dynamic>;
      expect(shadow['threshold'], 30);
      expect(shadow['notify'], false);
      expect(shadow['deviceId'], 'd-b8-retry');

      // ⚠️ **新建 service 对同一 FakeRawStore 装载** = 冷启动（进程重启）语义。
      final reloaded = _newService(store);
      await reloaded.load();
      final after = getDB()!;
      expect(after['threshold'], 30, reason: '**跨重启保留阈值**（AD-014）');
      expect(after['notify'], false, reason: '**跨重启保留到期提醒开关**（AD-014）');
      expect(after['dnd'], true, reason: '**跨重启保留免打扰**（AD-014）');
      expect(
        after['deviceId'],
        'd-b8-retry',
        reason: '**跨重启 deviceId 不变**（不被重生）',
      );
      expect(
        store.has('shelf-life-manager-v1_aikey'),
        isTrue,
        reason: '清空数据保留密钥',
      );
    });

    test('批 10 S10-3 · C06-2 · 体重单位/身高/目标**跨清空保留**（AD-014：偏好不是数据）', () async {
      // ⚠️ **为什么必须有这条**：_finishCleared 旧口径把 weightSettings 一律
      //   `weightNormSettings(null)`（对照 :1274 fresh 分支）——显示单位、身高、
      //   目标体重、目标日期被静默重置为默认（单位回落公斤）。AD-014 的裁定
      //   「偏好是用户配置而非业务数据，静默重置等于替用户改了设置」对这四个
      //   字段同样成立。⚠️ 前置取**非默认**配置（斤 + 170 + 目标 65kg）→
      //   「保留」才是可证伪断言（默认 kg/空 → 保留与重置不可区分）。
      final store = FakeRawStore();
      final db = _envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')]);
      db['weightSettings'] = <String, dynamic>{
        'unit': 'jin',
        'heightCm': 170,
        'targetWeightG': 65000,
        'targetDate': '2026-12-31',
        'onboarded': true,
      };
      // ⚠️ 体重**记录**放 1 条 → 「数据照清」是非空断言（保留的是偏好不是数据）。
      db['weights'] = <dynamic>[
        <String, dynamic>{
          'id': 'w1',
          'weightG': 65000,
          'unit': 'jin',
          'date': '2026-08-08',
        },
      ];
      store.seed('shelf-life-manager-v1', jsonEncode(db));

      final service = _newService(store);
      await service.load();
      final before = getDB()!['weightSettings'] as Map<String, dynamic>;
      expect(before['unit'], 'jin', reason: '前置：装载后显示单位已是**斤**');
      expect(before['targetWeightG'], 65000, reason: '前置：目标体重已配置');

      final cleared = await service.clearAll();
      expect(cleared.ok, isTrue);

      final after = getDB()!;
      final settings = after['weightSettings'] as Map<String, dynamic>;
      expect(settings['unit'], 'jin', reason: '**保留显示单位**（不再回落公斤）');
      expect(settings['heightCm'], 170, reason: '**保留身高**');
      expect(settings['targetWeightG'], 65000, reason: '**保留目标体重**');
      expect(settings['targetDate'], '2026-12-31', reason: '**保留目标日期**');
      expect(settings['onboarded'], isTrue, reason: '**保留引导态**（同为用户配置）');
      expect(
        (after['weights']! as List<dynamic>).length,
        0,
        reason: '体重**记录**照清（保留的是「偏好」，不是「数据」）',
      );
      expect((after['items']! as List<dynamic>).length, 0, reason: '物品照清');

      // ⚠️ **跨重启面（AD-014 收口）**：影子键现**携带 weightSettings** →
      //   「清空 → 未再写盘即冷启动」也不回落默认（主键已删，只能靠影子救回）。
      //   手法同 D-B8-02：先断言**重写的影子**逐值带着保留的偏好，
      //   再对同一 FakeRawStore 新建 service 装载 = 冷启动语义。
      final shadowAfter = jsonDecode(
        store.disk['shelf-life-manager-v1_prefs']! as String,
      ) as Map<String, dynamic>;
      final shadowSettings =
          shadowAfter['weightSettings'] as Map<String, dynamic>;
      expect(
        shadowSettings['unit'],
        'jin',
        reason: '清空重写的影子**携带保留的显示单位**（_writePrefs）',
      );
      expect(shadowSettings['targetWeightG'], 65000, reason: '影子携带保留的目标体重');
      expect(
        shadowAfter.containsKey('items'),
        isFalse,
        reason: '影子仍**不含数据**（weightSettings 是偏好，weights 才是数据）',
      );

      final reloaded = _newService(store);
      await reloaded.load();
      final acrossRestart = getDB()!;
      final restartSettings =
          acrossRestart['weightSettings'] as Map<String, dynamic>;
      expect(restartSettings['unit'], 'jin', reason: '**跨重启保留显示单位**');
      expect(restartSettings['heightCm'], 170, reason: '**跨重启保留身高**');
      expect(restartSettings['targetWeightG'], 65000, reason: '**跨重启保留目标体重**');
      expect(
        restartSettings['targetDate'],
        '2026-12-31',
        reason: '**跨重启保留目标日期**',
      );
      expect(restartSettings['onboarded'], isTrue, reason: '**跨重启保留引导态**');
      expect(
        (acrossRestart['weights']! as List<dynamic>).length,
        0,
        reason: '体重**记录**跨重启仍照清（偏好≠数据，重启不放大数据回来）',
      );
    });
  });

  group('J13 · F3 旧键名密钥文件的一次性迁移', () {
    test('旧名在、新名不在 → **改名迁移**（保住用户已配的密钥）', () async {
      final store = FakeRawStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope()));
      store.seed('shelf-life-manager-v1_ai_key', 'sk-legacy-user-key');
      final service = _newService(store);

      await service.load();

      expect(
        store.has('shelf-life-manager-v1_aikey'),
        isTrue,
        reason: '**迁移到新名**',
      );
      expect(
        store.disk['shelf-life-manager-v1_aikey'],
        'sk-legacy-user-key',
        reason: '**用户已配的密钥保住了**（不是删掉）',
      );
      expect(
        store.has('shelf-life-manager-v1_ai_key'),
        isFalse,
        reason: '迁移后**旧名不再存在**（明文不残留）',
      );
    });

    test('新旧都在 → **保留新名**、删掉旧名残留', () async {
      final store = FakeRawStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope()));
      store.seed('shelf-life-manager-v1_aikey', 'sk-current-key');
      store.seed('shelf-life-manager-v1_ai_key', 'sk-legacy-user-key');
      final service = _newService(store);

      await service.load();

      expect(
        store.disk['shelf-life-manager-v1_aikey'],
        'sk-current-key',
        reason: '新名才是当前真相 → **不覆盖**',
      );
      expect(
        store.has('shelf-life-manager-v1_ai_key'),
        isFalse,
        reason: '旧名残留被清掉',
      );
    });

    test('只有新名 → **不动**（迁移是幂等的 no-op）', () async {
      final store = FakeRawStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope()));
      store.seed('shelf-life-manager-v1_aikey', 'sk-current-key');
      final service = _newService(store);

      await service.load();

      expect(store.disk['shelf-life-manager-v1_aikey'], 'sk-current-key');
      expect(store.has('shelf-life-manager-v1_ai_key'), isFalse);
    });

    test('迁移写新名失败 → **旧名原样保留**（绝不丢用户密钥）', () async {
      final store = FakeRawStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope()));
      store.seed('shelf-life-manager-v1_ai_key', 'sk-legacy-user-key');
      final service = _newService(store);
      // ⚠️ **先注入写失败再装载**（迁移就在装载里跑 → 写新名失败）。
      store.failWriteKeys.add('shelf-life-manager-v1_aikey');
      await service.load();

      expect(
        store.disk['shelf-life-manager-v1_ai_key'],
        'sk-legacy-user-key',
        reason: '**旧名原样保留**（宁可多留一份，也不丢密钥）',
      );
      expect(store.has('shelf-life-manager-v1_aikey'), isFalse);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  // PA-2A 步骤 4（P1-A）· 每日规划草稿槽：清空槽 13 → 14、journal v7 → v8
  // （2026-12-11 开工确认拍板「新增清空槽」：草稿含当日计划事实 → 清空全部时
  //   整键删除；它**不进导出备份**，见 J10 的 PA-2A 用例）
  // ═══════════════════════════════════════════════════════════════════════

  group('J14 · PA-2A 步骤 4：每日规划草稿槽 + journal v7 → v8', () {
    setUp(() {
      coreNow = _draftNow;
    });

    tearDown(() {
      coreNow = DateTime.now;
    });

    test('口径：PA-2A 的 14 槽与 v8 冻结表原样（当前 15 槽 / v9 见 J15）', () {
      expect(kClearJournalV8SlotNames, <String>[
        for (final pair in _v8SlotTable) pair[0],
      ], reason: 'v8 槽位名表 = PA-2A 时的 14 槽（按旧序）');
      expect(
        clearSlots.take(13).map((ClearSlot s) => s.slot).toList(),
        <String>[
          for (final pair in _v8SlotTable)
            if (pair[0] != 'aiKey') pair[0],
        ],
        reason: 'v10 移除密钥，保留其余顺序（PA-2B 的新槽追加在尾部）',
      );
      expect(clearSlots.take(13).map((ClearSlot s) => s.key).toList(), <String>[
        for (final pair in _v8SlotTable)
          if (pair[0] != 'aiKey') pair[1],
      ]);
      expect(clearSlots[12].slot, 'dailyPlan');
      expect(clearSlots[12].key, _dailyPlanKey);
      expect(
        clearSlots.take(12).map((ClearSlot s) => s.slot).toList(),
        <String>[
          for (final pair in _v7SlotTable)
            if (pair[0] != 'aiKey') pair[0],
        ],
      );
      expect(kClearJournalV7SlotNames, <String>[
        for (final pair in _v7SlotTable) pair[0],
      ], reason: 'v7 槽位名表 = 升级前的 13 槽（按旧序）');
      expect(kClearJournalVersion, greaterThan(8), reason: 'PA-2B 已递进到 v9');
    });

    test('decode：在途 v7 journal（13 条）与 v8 journal（14 条）都合法', () {
      final decodedV7 = StorageService.decodeClearJournal(
        _journalOf(
          _v7SlotTable,
          version: 7,
          present: <String, Object?>{
            'shelf-life-manager-v1': jsonEncode(_envelope()),
          },
        ),
      );
      expect(decodedV7, isNotNull, reason: '在途 v7 journal 仍按 v7 槽位名表解码');
      final entriesV7 = decodedV7!['entries']! as List<dynamic>;
      expect(entriesV7, hasLength(13));

      final draft = _draftJson(_draftDate);
      final decodedV8 = StorageService.decodeClearJournal(
        _journalOf(
          _v8SlotTable,
          version: 8,
          present: <String, Object?>{_dailyPlanKey: draft},
        ),
      );
      expect(decodedV8, isNotNull, reason: '在途 v8 journal 仍按 v8 槽位名表解码');
      expect(decodedV8!['version'], 8);
      final entriesV8 = decodedV8['entries']! as List<dynamic>;
      expect(entriesV8, hasLength(14));
      final last = entriesV8.last as Map<String, dynamic>;
      expect(last['slot'], 'dailyPlan');
      expect(last['present'], isTrue);
      expect(last['value'], draft);
    });

    test('decode：版本与槽位数不配对 → null（不猜）', () {
      expect(
        StorageService.decodeClearJournal(
          _journalOf(_currentSlotTable(), version: 7),
        ),
        isNull,
        reason: 'v7 配当前 15 条 entries → 不合格',
      );
      expect(
        StorageService.decodeClearJournal(_journalOf(_v7SlotTable, version: 8)),
        isNull,
        reason: 'v8 配 13 条 entries → 不合格',
      );
    });

    test('decode：不认识的版本（99）→ null', () {
      expect(
        StorageService.decodeClearJournal(
          _journalOf(_currentSlotTable(), version: 99),
        ),
        isNull,
        reason: '不认识的版本不许按当前槽位表猜',
      );
    });

    test('在途 v7 journal 冷启动恢复：按自身 13 条 entries 还原；不碰草稿键', () async {
      final store = FakeRawStore();
      // ⚠️ 盘面 = **升级前**的清空做到一半断电：journal（v7）在、主键已删、
      //   偏好影子还在；草稿键不在 v7 journal 的 entries 里。
      final draft = _draftJson(_draftDate);
      store.seed(
        'shelf-life-manager-v1_prefs',
        jsonEncode(<String, dynamic>{'deviceId': 'd-test0001'}),
      );
      store.seed(_dailyPlanKey, draft);
      store.seed(
        'shelf-life-manager-v1_clear_undo',
        _journalOf(
          _v7SlotTable,
          version: 7,
          present: <String, Object?>{
            'shelf-life-manager-v1': jsonEncode(
              _envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')]),
            ),
            'shelf-life-manager-v1_prefs': jsonEncode(<String, dynamic>{
              'deviceId': 'd-test0001',
            }),
          },
        ),
      );

      final service = _newService(store);
      final state = await service.load();

      expect(state.state, 'ok');
      expect(
        store.has('shelf-life-manager-v1'),
        isTrue,
        reason: '**按 journal 自身的 entries 还原**：主键回来了',
      );
      expect((getDB()!['items']! as List<dynamic>).length, 1);
      expect(
        store.has('shelf-life-manager-v1_clear_undo'),
        isFalse,
        reason: 'journal 被消费掉了',
      );
      expect(
        service.lastRecovery!.ok,
        isFalse,
        reason: '恢复是**消费** journal，不重复报「清空成功」',
      );
      expect(service.lastRecovery!.reason, 'restored');
      expect(
        store.disk[_dailyPlanKey],
        draft,
        reason: '恢复只动 journal 自己列出的槽 → 不按当前槽位表误删草稿',
      );
      expect(service.gate.isOpen, isTrue);
    });

    test('在途 v7 journal + 用户点清空 → 先按 v7 还原，本次清空不执行、草稿键不动', () async {
      final store = FakeRawStore();
      final draft = _draftJson(_draftDate);
      store.seed(_dailyPlanKey, draft);
      store.seed(
        'shelf-life-manager-v1_clear_undo',
        _journalOf(
          _v7SlotTable,
          version: 7,
          present: <String, Object?>{
            'shelf-life-manager-v1': jsonEncode(
              _envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')]),
            ),
          },
        ),
      );
      // ⚠️ **不装载**：`load()` 会先做启动恢复把 journal 消费掉（同 J7）。
      final service = _newService(store);

      final cleared = await service.clearAll();

      expect(cleared.ok, isFalse);
      expect(cleared.status, 'failed');
      expect(cleared.reason, 'restored');
      expect(store.has('shelf-life-manager-v1'), isTrue);
      expect(store.has('shelf-life-manager-v1_clear_undo'), isFalse);
      expect(store.disk[_dailyPlanKey], draft);
      expect(store.removeLog, <String>[
        'shelf-life-manager-v1_clear_undo',
      ], reason: '本次清空没有执行 → 只消费掉 journal，没有任何数据槽被删');
    });

    test('在途 v8 journal 冷启动恢复：草稿键按 journal 自身 entries 还原，之后仍是当日草稿', () async {
      final store = FakeRawStore();
      final draft = _draftJson(_draftDate);
      // ⚠️ 盘面 = v8 的清空删完所有槽、**删 journal 前**断电。
      store.seed(
        'shelf-life-manager-v1_clear_undo',
        _journalOf(
          _v8SlotTable,
          version: 8,
          present: <String, Object?>{
            'shelf-life-manager-v1': jsonEncode(
              _envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')]),
            ),
            _dailyPlanKey: draft,
          },
        ),
      );

      final service = _newService(store);
      final state = await service.load();

      expect(state.state, 'ok');
      expect(store.disk[_dailyPlanKey], draft, reason: '草稿键被还原');
      expect(store.has('shelf-life-manager-v1'), isTrue);
      expect(store.has('shelf-life-manager-v1_clear_undo'), isFalse);
      expect(service.lastRecovery!.reason, 'restored');
      final read = await service.dailyPlanStore.load();
      expect(read.state, 'ok', reason: '还原回来的仍是当日草稿');
      expect(read.draft!.dateKey, _draftDate);
      final written = await service.dailyPlanStore.mutate(
        (current) => current.copyWith(eveningCompleted: 1),
      );
      expect(written.written, isTrue, reason: '恢复后闸门开放 → 草稿可继续写');
    });

    test('新清空写 journal（= 当前版本）：草稿槽仍在原位、草稿整键进快照、回滚可原样还原', () async {
      final store = _CaptureJournalStore();
      store.seed(
        'shelf-life-manager-v1',
        jsonEncode(_envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')])),
      );
      final service = _newService(store);
      await service.load();
      final draft = _draftJson(_draftDate);
      store.seed(_dailyPlanKey, draft);
      // ⚠️ 让草稿槽删不掉 → 走回滚（此刻 journal 已落盘 → 可截获）。
      store.failRemoveKeys.add(_dailyPlanKey);

      final cleared = await service.clearAll();

      expect(cleared.ok, isFalse);
      expect(cleared.status, 'failed');
      expect(cleared.reason, 'deleteFailed');
      expect(cleared.failures, <String>[_dailyPlanKey]);
      final captured = store.journalWritten;
      expect(captured, isNotNull, reason: '清空协议**先写 journal 再删槽**');
      final journal = jsonDecode(captured!) as Map<String, dynamic>;
      expect(journal['version'], kClearJournalVersion);
      expect(journal['kind'], 'clearAllUndo');
      final entries = journal['entries']! as List<dynamic>;
      expect(entries, hasLength(clearSlots.length));
      expect(
        entries
            .map((dynamic e) => (e as Map<String, dynamic>)['slot'])
            .toList(),
        clearSlots.map((ClearSlot s) => s.slot).toList(),
      );
      final dailyPlanEntry = entries[12] as Map<String, dynamic>;
      expect(dailyPlanEntry['slot'], 'dailyPlan', reason: '移除密钥后草稿槽位前移');
      expect(dailyPlanEntry['present'], isTrue);
      expect(dailyPlanEntry['value'], draft, reason: '草稿**整键**进快照 → 回滚可原样还原');
      expect(
        StorageService.decodeClearJournal(captured),
        isNotNull,
        reason: '自己写的 journal 自己能解（往返校验）',
      );
      // 回滚：主键还原、草稿键原样、journal 被删。
      expect(store.has('shelf-life-manager-v1'), isTrue);
      expect(store.disk[_dailyPlanKey], draft);
      expect(store.has('shelf-life-manager-v1_clear_undo'), isFalse);
      expect(service.gate.isOpen, isTrue);
    });

    test('前面的槽删失败 → 回滚时草稿键原样（journal 被删、闸门重新开放）', () async {
      final store = FakeRawStore();
      store.seed(
        'shelf-life-manager-v1',
        jsonEncode(_envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')])),
      );
      store.seed(
        'shelf-life-manager-v1_todo',
        jsonEncode(<String, dynamic>{
          'version': 1,
          'tasks': <dynamic>[],
          'updatedAt': 0,
        }),
      );
      final draft = _draftJson(_draftDate);
      store.seed(_dailyPlanKey, draft);
      final service = _newService(store);
      await service.load();
      store.failRemoveKeys.add('shelf-life-manager-v1_todo');

      final cleared = await service.clearAll();

      expect(cleared.ok, isFalse);
      expect(cleared.reason, 'deleteFailed');
      expect(cleared.failures, <String>['shelf-life-manager-v1_todo']);
      expect(store.disk[_dailyPlanKey], draft, reason: '草稿键还没轮到删 → 回滚后原样');
      expect(store.has('shelf-life-manager-v1'), isTrue, reason: '已删的主键被还原');
      expect(store.has('shelf-life-manager-v1_clear_undo'), isFalse);
      expect(service.gate.isOpen, isTrue);
    });

    test('草稿键读不出来 → 快照失败：什么都不删（failures 记**槽位名**）', () async {
      final store = FakeRawStore();
      store.seed(
        'shelf-life-manager-v1',
        jsonEncode(_envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')])),
      );
      final service = _newService(store);
      await service.load();
      final draft = _draftJson(_draftDate);
      store.seed(_dailyPlanKey, draft);
      // ⚠️ 草稿键读不出来（IO 错误）→ 快照阶段就失败（**不许猜**「没有草稿」）。
      store.failReadKeys.add(_dailyPlanKey);

      final cleared = await service.clearAll();

      expect(cleared.ok, isFalse);
      expect(cleared.status, 'failed');
      expect(cleared.reason, 'snapshotReadFailed');
      expect(cleared.failures, <String>['dailyPlan']);
      expect(store.disk[_dailyPlanKey], draft);
      expect(store.has('shelf-life-manager-v1'), isTrue);
      expect(store.has('shelf-life-manager-v1_clear_undo'), isFalse);
      expect(store.removeLog, isEmpty, reason: '快照失败发生在任何删除之前');
      expect(service.gate.isOpen, isTrue);
    });

    test('清空全部成功 → 草稿键被删；再读为 empty', () async {
      final store = FakeRawStore();
      store.seed(
        'shelf-life-manager-v1',
        jsonEncode(_envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')])),
      );
      final draft = _draftJson(_draftDate);
      store.seed(_dailyPlanKey, draft);
      final service = _newService(store);
      await service.load();
      // 前置：盘上这份确实是**当日**草稿（读得到）。
      expect((await service.dailyPlanStore.load()).state, 'ok');

      final cleared = await service.clearAll();

      expect(cleared.ok, isTrue);
      expect(cleared.status, 'cleared');
      expect(store.has(_dailyPlanKey), isFalse, reason: '**清空全部后草稿键被删**');
      expect(store.has('shelf-life-manager-v1_clear_undo'), isFalse);
      expect(store.removeLog, contains(_dailyPlanKey), reason: '是清空协议的槽位删除');
      final read = await service.dailyPlanStore.load();
      expect(read.state, 'empty');
      expect(read.draft, isNull);
    });
  });

  // ── PA-2B 步骤 4（J15）：定时任务槽 + journal v8 → v9 ──────────────────────

  group('J15 · PA-2B 步骤 4：定时任务槽 + journal v8 → v9', () {
    test('口径：16 槽、journal v10、任务和对话均在清空范围', () {
      expect(clearSlots.length, 16);
      expect(kClearJournalVersion, 10);
      expect(clearSlots[13].slot, 'scheduledTasks');
      expect(clearSlots[13].key, _scheduledTasksKey);
      expect(
        clearSlots.take(13).map((ClearSlot s) => s.slot).toList(),
        <String>[
          for (final pair in _v8SlotTable)
            if (pair[0] != 'aiKey') pair[0],
        ],
        reason: 'v10 移除密钥，保留其余顺序（新槽追加在尾部）',
      );
      expect(clearSlots.take(13).map((ClearSlot s) => s.key).toList(), <String>[
        for (final pair in _v8SlotTable)
          if (pair[0] != 'aiKey') pair[1],
      ]);
      expect(kClearJournalV8SlotNames, <String>[
        for (final pair in _v8SlotTable) pair[0],
      ], reason: 'v8 槽位名表 = 升级前的 14 槽（按旧序）');
      expect(
        clearSlots.where((ClearSlot s) => s.key == _scheduledTasksKey).length,
        1,
        reason: '**任务槽只指向任务键本身**（不重复指向待办 / 日程 / 提醒历史）',
      );
      expect(
        clearSlots.where((ClearSlot s) => s.slot == 'scheduledTasks').length,
        1,
      );
    });

    test('decode：在途 v8 journal（14 条）与 v9 journal（15 条）都合法', () {
      final decodedV8 = StorageService.decodeClearJournal(
        _journalOf(
          _v8SlotTable,
          version: 8,
          present: <String, Object?>{
            'shelf-life-manager-v1': jsonEncode(_envelope()),
          },
        ),
      );
      expect(decodedV8, isNotNull, reason: '在途 v8 journal 仍按 v8 槽位名表解码');
      final entriesV8 = decodedV8!['entries']! as List<dynamic>;
      expect(entriesV8, hasLength(14));

      final tasks = _taskEnvelopeJson();
      final decodedV9 = StorageService.decodeClearJournal(
        _journalOf(
          [
            ..._v8SlotTable,
            ['scheduledTasks', _scheduledTasksKey],
          ],
          version: 9,
          present: <String, Object?>{_scheduledTasksKey: tasks},
        ),
      );
      expect(decodedV9, isNotNull);
      expect(decodedV9!['version'], 9);
      final entriesV9 = decodedV9['entries']! as List<dynamic>;
      expect(entriesV9, hasLength(15));
      final last = entriesV9.last as Map<String, dynamic>;
      expect(last['slot'], 'scheduledTasks');
      expect(last['present'], isTrue);
      expect(last['value'], tasks);
    });

    test('decode：版本与槽位数不配对 → null（不猜）', () {
      expect(
        StorageService.decodeClearJournal(_journalOf(_v8SlotTable, version: 9)),
        isNull,
        reason: 'v9 配 14 条 entries（缺任务槽）→ 不合格',
      );
      expect(
        StorageService.decodeClearJournal(
          _journalOf(_currentSlotTable(), version: 8),
        ),
        isNull,
        reason: 'v8 配 15 条 entries → 不合格',
      );
    });

    test('在途 v8 journal 冷启动恢复：按自身 14 条 entries 还原；不碰任务键', () async {
      final store = FakeRawStore();
      final tasks = _taskEnvelopeJson();
      // ⚠️ 盘面 = **升级前**的清空做到一半断电：journal（v8）在、主键已删、
      //   偏好影子还在；任务键不在 v8 journal 的 entries 里。
      store.seed(
        'shelf-life-manager-v1_prefs',
        jsonEncode(<String, dynamic>{'deviceId': 'd-test0001'}),
      );
      store.seed(_scheduledTasksKey, tasks);
      store.seed(
        'shelf-life-manager-v1_clear_undo',
        _journalOf(
          _v8SlotTable,
          version: 8,
          present: <String, Object?>{
            'shelf-life-manager-v1': jsonEncode(
              _envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')]),
            ),
            'shelf-life-manager-v1_prefs': jsonEncode(<String, dynamic>{
              'deviceId': 'd-test0001',
            }),
          },
        ),
      );

      final service = _newService(store);
      final state = await service.load();

      expect(state.state, 'ok');
      expect(
        store.has('shelf-life-manager-v1'),
        isTrue,
        reason: '**按 journal 自身的 entries 还原**：主键回来了',
      );
      expect((getDB()!['items']! as List<dynamic>).length, 1);
      expect(
        store.has('shelf-life-manager-v1_clear_undo'),
        isFalse,
        reason: 'journal 被消费掉了',
      );
      expect(service.lastRecovery!.reason, 'restored');
      expect(
        store.disk[_scheduledTasksKey],
        tasks,
        reason: '恢复只动 journal 自己列出的槽 → 不按当前槽位表误删任务键',
      );
      expect(service.gate.isOpen, isTrue);
    });

    test('在途 v8 journal + 用户点清空 → 先按 v8 还原，本次清空不执行、任务键不动', () async {
      final store = FakeRawStore();
      final tasks = _taskEnvelopeJson();
      store.seed(_scheduledTasksKey, tasks);
      store.seed(
        'shelf-life-manager-v1_clear_undo',
        _journalOf(
          _v8SlotTable,
          version: 8,
          present: <String, Object?>{
            'shelf-life-manager-v1': jsonEncode(
              _envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')]),
            ),
          },
        ),
      );
      // ⚠️ **不装载**：`load()` 会先做启动恢复把 journal 消费掉（同 J7）。
      final service = _newService(store);

      final cleared = await service.clearAll();

      expect(cleared.ok, isFalse);
      expect(cleared.status, 'failed');
      expect(cleared.reason, 'restored');
      expect(store.has('shelf-life-manager-v1'), isTrue);
      expect(store.has('shelf-life-manager-v1_clear_undo'), isFalse);
      expect(store.disk[_scheduledTasksKey], tasks);
      expect(store.removeLog, <String>[
        'shelf-life-manager-v1_clear_undo',
      ], reason: '本次清空没有执行 → 只消费掉 journal，没有数据槽被删');
    });

    test('新清空写 journal v10：16 条固定记录，包含 scheduledTasks 且任务信封整键进快照', () async {
      final store = _CaptureJournalStore();
      store.seed(
        'shelf-life-manager-v1',
        jsonEncode(_envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')])),
      );
      final service = _newService(store);
      await service.load();
      final tasks = _taskEnvelopeJson();
      store.seed(_scheduledTasksKey, tasks);
      // ⚠️ 让**最后一个槽**删不掉 → 走回滚（此刻 journal 已落盘 → 可截获）。
      store.failRemoveKeys.add(_scheduledTasksKey);

      final cleared = await service.clearAll();

      expect(cleared.ok, isFalse);
      expect(cleared.status, 'failed');
      expect(cleared.reason, 'deleteFailed');
      expect(cleared.failures, <String>[_scheduledTasksKey]);
      final captured = store.journalWritten;
      expect(captured, isNotNull, reason: '清空协议**先写 journal 再删槽**');
      final journal = jsonDecode(captured!) as Map<String, dynamic>;
      expect(journal['version'], 10);
      expect(journal['version'], kClearJournalVersion);
      expect(journal['kind'], 'clearAllUndo');
      final entries = journal['entries']! as List<dynamic>;
      expect(entries, hasLength(16));
      expect(
        entries
            .map((dynamic e) => (e as Map<String, dynamic>)['slot'])
            .toList(),
        clearSlots.map((ClearSlot s) => s.slot).toList(),
      );
      final last = entries[13] as Map<String, dynamic>;
      expect(last['slot'], 'scheduledTasks');
      expect(last['present'], isTrue);
      expect(last['value'], tasks, reason: '任务信封**整键**进快照 → 回滚可原样还原');
      expect(
        StorageService.decodeClearJournal(captured),
        isNotNull,
        reason: '自己写的 journal 自己能解（往返校验）',
      );
      // 回滚：主键还原、任务键原样、journal 被删。
      expect(store.has('shelf-life-manager-v1'), isTrue);
      expect(store.disk[_scheduledTasksKey], tasks);
      expect(store.has('shelf-life-manager-v1_clear_undo'), isFalse);
      expect(service.gate.isOpen, isTrue);
    });

    test('任务键读不出来 → 快照失败：什么都不删（failures 记**槽位名**）', () async {
      final store = FakeRawStore();
      store.seed(
        'shelf-life-manager-v1',
        jsonEncode(_envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')])),
      );
      final service = _newService(store);
      await service.load();
      final tasks = _taskEnvelopeJson();
      store.seed(_scheduledTasksKey, tasks);
      // ⚠️ 任务键读不出来（IO 错误）→ 快照阶段就失败（**不许猜**「没有任务」）。
      store.failReadKeys.add(_scheduledTasksKey);

      final cleared = await service.clearAll();

      expect(cleared.ok, isFalse);
      expect(cleared.status, 'failed');
      expect(cleared.reason, 'snapshotReadFailed');
      expect(cleared.failures, <String>['scheduledTasks']);
      expect(store.disk[_scheduledTasksKey], tasks);
      expect(store.has('shelf-life-manager-v1'), isTrue);
      expect(store.has('shelf-life-manager-v1_clear_undo'), isFalse);
      expect(store.removeLog, isEmpty, reason: '快照失败发生在任何删除之前');
      expect(service.gate.isOpen, isTrue);
    });

    test('清空全部成功 → 任务键被删（末槽），待办 / 日程由各自槽删除、提醒位随主键', () async {
      final store = FakeRawStore();
      store.seed(
        'shelf-life-manager-v1',
        jsonEncode(
          _envelope(
            items: <Map<String, dynamic>>[
              <String, dynamic>{..._item('i1', '牛奶'), 'alerted': 1},
            ],
          ),
        ),
      );
      store.seed(
        'shelf-life-manager-v1_todo',
        jsonEncode(<String, dynamic>{
          'version': 1,
          'tasks': <dynamic>[],
          'updatedAt': 0,
        }),
      );
      store.seed(
        'shelf-life-manager-v1_schedule',
        jsonEncode(<String, dynamic>{
          'version': 1,
          'events': <dynamic>[],
          'updatedAt': 0,
        }),
      );
      final tasks = _taskEnvelopeJson();
      store.seed(_scheduledTasksKey, tasks);
      final service = _newService(store);
      await service.load();
      // ScheduledTaskStore 只有五态读 `loadState()`（`load()` 是 DailyPlanStore 的方法名，
      // 这里不能照抄它那一组的写法）。
      expect((await service.scheduledTaskStore.loadState()).state, 'ok');

      final cleared = await service.clearAll();

      expect(cleared.ok, isTrue);
      expect(cleared.status, 'cleared');
      expect(
        store.has(_scheduledTasksKey),
        isFalse,
        reason: '**清空全部后任务键被删**（末槽 = 清空协议的槽位删除）',
      );
      // 待办 / 日程是**它们各自的槽**在删（不是任务槽波及）：删除顺序 = 槽位表顺序。
      final todoIndex = store.removeLog.indexOf('shelf-life-manager-v1_todo');
      final scheduleIndex = store.removeLog.indexOf(
        'shelf-life-manager-v1_schedule',
      );
      final taskIndex = store.removeLog.indexOf(_scheduledTasksKey);
      expect(todoIndex, greaterThanOrEqualTo(0));
      expect(scheduleIndex, greaterThan(todoIndex));
      expect(
        taskIndex,
        greaterThan(scheduleIndex),
        reason: '新槽在**尾部**（排在所有旧槽之后）',
      );
      expect(
        store.removeLog.indexOf('shelf-life-manager-v1_clear_undo'),
        greaterThan(taskIndex),
        reason: '槽全删完才「删 journal = 提交」',
      );
      // 任务表本身读回空态（不是「读失败」）。
      final read = await service.scheduledTaskStore.loadState();
      expect(read.state, 'empty');
      expect(read.tasks, isEmpty);
    });

    test('模块级 ScheduledTaskStore.clear() 只删任务键：待办 / 日程 / 主信封原样', () async {
      final store = FakeRawStore();
      final mainRaw = jsonEncode(
        _envelope(
          items: <Map<String, dynamic>>[
            <String, dynamic>{..._item('i1', '牛奶'), 'alerted': 1},
          ],
        ),
      );
      final todoRaw = jsonEncode(<String, dynamic>{
        'version': 1,
        'tasks': <dynamic>[
          <String, dynamic>{'id': 't1', 'title': '交周报'},
        ],
        'updatedAt': 0,
      });
      final scheduleRaw = jsonEncode(<String, dynamic>{
        'version': 1,
        'events': <dynamic>[],
        'updatedAt': 0,
      });
      final tasks = _taskEnvelopeJson();
      store.seed('shelf-life-manager-v1', mainRaw);
      store.seed('shelf-life-manager-v1_todo', todoRaw);
      store.seed('shelf-life-manager-v1_schedule', scheduleRaw);
      store.seed(_scheduledTasksKey, tasks);
      final taskStore = ScheduledTaskStore(
        rawStore: store,
        queue: SerialWriteQueue(),
      );

      final ok = await taskStore.clear();

      expect(ok, isTrue);
      expect(store.has(_scheduledTasksKey), isFalse);
      expect(
        store.disk['shelf-life-manager-v1'],
        mainRaw,
        reason: '主信封（含物品的**提醒位** `alerted`）原样 —— 只清任务本身',
      );
      expect(store.disk['shelf-life-manager-v1_todo'], todoRaw, reason: '待办原样');
      expect(
        store.disk['shelf-life-manager-v1_schedule'],
        scheduleRaw,
        reason: '日程原样',
      );
      expect(store.removeLog, <String>[
        _scheduledTasksKey,
      ], reason: '只删任务键，别的键一个不碰');
      expect(
        store.readLog,
        contains('shelf-life-manager-v1_clear_undo'),
        reason: '在途 journal 判定是**只读**（读到就不删，见 ScheduledTaskStore.clear）',
      );
      expect((await taskStore.loadState()).state, 'empty');
    });
  });
}
