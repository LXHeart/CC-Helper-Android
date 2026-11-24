// ============================================================================
// test/storage/clear_journal_test.dart —— 批 7 · D-221 **持久 undo journal**
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-24-batch7/DISPATCH-data.md §二.B
//       + miniprogram/utils/storage.js 的 `clearAll()`（:753-832）、
//         `decodeJournal`（:587-601）、`restoreJournal`（:692+）、`CLEAR_SLOTS`（:561）
//       + requirements/overview.md OV-2（失败不假报成功）
//
// 【覆盖（D-221 协议逐条）】
//   J1  正常清空：journal 写后被删（**删 journal = 提交**）+ 5 槽都清掉；
//   J2  journal 写失败（写不进）→ `journalWriteFailed` + 磁盘原样；
//   J3  journal 读回不一致 → pending `recoveryRequired/journalVerifyFailed`；
//   J4  删槽失败 → **按 journal 回滚**（数据还原 + journal 被删）；
//   J5  删 journal 时 IO_ERROR → pending `outcomeUnknown/commitUnconfirmed`；
//   J6  **启动恢复**（recoverNow）：上次清空中途断电 → 冷启动自动还原；
//   J7  journal 非法 → pending `recoveryRequired/journalInvalid`；
//   J8  快照无法序列化往返 → `snapshotUnsupported`；
//   J9  **入口 prior 存在 → 恢复优先于一切用户操作**（本次清空被消费掉）；
//   J10 journal 键**不属** CLEAR_SLOTS；**chat 键不入 clearAll**；
//   J11 12 键不变量（导出键集 = 冻结清单 · 不含密钥 · todo 读失败 = 整体失败）。
//
// 【夹具】沿用 `test/support/fake_raw_store.dart` 的 `FakeRawStore`；
//   需要「写进去的内容与读回来的不一致」「删 journal 时回读 IO_ERROR」时
//   **派生**一个（不改共享夹具 → 不影响其他席位；手法同批 4/5）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/maintenance_gate.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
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
String _journalJson(Map<String, Object?> present, {String operationId = 'clear-test-1'}) {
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
      return super.write(key, '{"version":1,"kind":"clearAllUndo",'
          '"operationId":"tampered","createdAt":1,"entries":[]}');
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

void main() {
  setUp(() {
    // ⚠️ `core.getDB()` 是**模块级状态** → 每个用例重置。
    setDB(null);
  });

  group('J1 正常清空（删 journal = 提交）', () {
    test('5 槽全清 + journal 键不留在盘上 + 状态 cleared', () async {
      final store = FakeRawStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope(
        items: <Map<String, dynamic>>[_item('i1', '牛奶')],
      )));
      store.seed('shelf-life-manager-v1_prefs', jsonEncode(<String, dynamic>{'deviceId': 'd-test0001'}));
      store.seed('shelf-life-manager-v1_aikey', 'sk-secret');
      store.seed('shelf-life-manager-v1_todo', jsonEncode(<String, dynamic>{
        'version': 1,
        'tasks': <dynamic>[],
        'updatedAt': 0,
      }));
      store.seed('shelf-life-manager-v1_corrupted', '{ 坏副本');
      final service = _newService(store);
      await service.load();

      final cleared = await service.clearAll();
      expect(cleared.ok, isTrue);
      expect(cleared.status, 'cleared');
      expect(cleared.mainDeleted, isTrue);
      expect(store.disk.keys, isEmpty,
          reason: '5 个槽位都删了，**journal 键也删了**（删 journal = 提交）');
      expect(service.readState, 'empty');
      expect(service.gate.isOpen, isTrue);
    });
  });

  group('J2 journal 写失败（写不进）', () {
    test('→ failed/journalWriteFailed + 磁盘原样保留 + gate 开放', () async {
      final store = FakeRawStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope(
        items: <Map<String, dynamic>>[_item('i1', '牛奶')],
      )));
      final service = _newService(store);
      await service.load();

      store.failWriteKeys.add('shelf-life-manager-v1_clear_undo');
      final cleared = await service.clearAll();

      expect(cleared.ok, isFalse);
      expect(cleared.status, 'failed');
      expect(cleared.reason, 'journalWriteFailed');
      expect(cleared.failures, <String>['journal']);
      expect(store.has('shelf-life-manager-v1'), isTrue,
          reason: 'journal 没落盘 → **什么都不删**（磁盘原样）');
      expect(store.has('shelf-life-manager-v1_clear_undo'), isFalse);
      expect(service.gate.isOpen, isTrue, reason: '失败 → gate 重新开放');
    });
  });

  group('J3 journal 读回不一致', () {
    test('→ pending recoveryRequired/journalVerifyFailed（不猜、不继续删）', () async {
      final store = _TamperJournalStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope(
        items: <Map<String, dynamic>>[_item('i1', '牛奶')],
      )));
      final service = _newService(store);
      await service.load();

      final cleared = await service.clearAll();
      expect(cleared.ok, isFalse);
      expect(cleared.status, 'recoveryRequired');
      expect(cleared.reason, 'journalVerifyFailed');
      expect(cleared.recoveryRequired, isTrue);
      expect(service.gate.phase, MaintenancePhase.recoveryRequired,
          reason: '待恢复 → 不可写');
      expect(service.canWrite, isFalse);
    });
  });

  group('J4 删槽失败 → 按 journal 回滚', () {
    test('已删的槽位被还原 + journal 被删 + status failed/deleteFailed', () async {
      final store = FakeRawStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope(
        items: <Map<String, dynamic>>[_item('i1', '牛奶')],
      )));
      store.seed('shelf-life-manager-v1_prefs', jsonEncode(<String, dynamic>{'deviceId': 'd-test0001'}));
      store.seed('shelf-life-manager-v1_aikey', 'sk-secret');
      store.seed('shelf-life-manager-v1_todo', jsonEncode(<String, dynamic>{
        'version': 1,
        'tasks': <dynamic>[],
        'updatedAt': 0,
      }));
      final service = _newService(store);
      await service.load();

      store.failRemoveKeys.add('shelf-life-manager-v1_todo');
      final cleared = await service.clearAll();

      expect(cleared.ok, isFalse);
      expect(cleared.status, 'failed');
      expect(cleared.reason, 'deleteFailed');
      expect(cleared.failures, <String>['shelf-life-manager-v1_todo']);
      expect(store.has('shelf-life-manager-v1'), isTrue,
          reason: '**按 journal 回滚**：主键被还原');
      expect(store.has('shelf-life-manager-v1_prefs'), isTrue);
      expect(store.has('shelf-life-manager-v1_aikey'), isTrue);
      expect(store.has('shelf-life-manager-v1_clear_undo'), isFalse,
          reason: '回滚完成后 journal 必须删掉');
      expect(service.gate.isOpen, isTrue);
    });
  });

  group('J5 删 journal 时 IO_ERROR', () {
    test('→ pending outcomeUnknown/commitUnconfirmed（不谎报清空成功）', () async {
      final store = _JournalRemoveIoErrorStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope(
        items: <Map<String, dynamic>>[_item('i1', '牛奶')],
      )));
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
      expect(store.disk.keys.toList()..sort(), <String>['shelf-life-manager-v1_clear_undo'],
          reason: '槽位都删掉了、journal 还在（删不掉）→ **与 Node 基线逐字一致**');
    });
  });

  group('J6 启动恢复（recoverNow）', () {
    test('上次清空中途断电 → 冷启动自动按 journal 还原（不弹确认）', () async {
      final store = FakeRawStore();
      // 断电时的盘面：journal 在、主键**已被删**、其余键还在。
      store.seed('shelf-life-manager-v1_prefs', jsonEncode(<String, dynamic>{'deviceId': 'd-test0001'}));
      store.seed('shelf-life-manager-v1_aikey', 'sk-secret');
      store.seed('shelf-life-manager-v1_clear_undo', _journalJson(<String, Object?>{
        'shelf-life-manager-v1': jsonEncode(_envelope(
          items: <Map<String, dynamic>>[_item('i1', '牛奶')],
        )),
        'shelf-life-manager-v1_prefs': jsonEncode(<String, dynamic>{'deviceId': 'd-test0001'}),
        'shelf-life-manager-v1_aikey': 'sk-secret',
      }));

      final service = _newService(store);
      final state = await service.load();

      expect(state.state, 'ok', reason: '还原后重读盘 → 正常可写');
      expect(store.has('shelf-life-manager-v1'), isTrue,
          reason: '**按 journal 还原**：主键回来了');
      expect(store.has('shelf-life-manager-v1_clear_undo'), isFalse,
          reason: 'journal 被消费掉了');
      expect((getDB()!['items']! as List<dynamic>).length, 1,
          reason: '还原的是**断电前**的数据');
      expect(service.lastRecovery, isNotNull, reason: '恢复结果如实上报');
      expect(service.lastRecovery!.ok, isFalse,
          reason: '恢复是**消费** journal，不重复报「清空成功」');
    });

    test('journal 非法 → pending recoveryRequired/journalInvalid（不按半份快照还原）',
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
      expect(store.has('shelf-life-manager-v1_clear_undo'), isTrue,
          reason: '非法 journal **不删**（留给人工/下次排查）');
    });
  });

  group('J7 入口 prior 存在 → 恢复优先于一切用户操作', () {
    test('clearAll 先还原旧 journal（本次清空被消费掉，数据不被清）', () async {
      final store = FakeRawStore();
      store.seed('shelf-life-manager-v1_prefs', jsonEncode(<String, dynamic>{'deviceId': 'd-test0001'}));
      store.seed('shelf-life-manager-v1_clear_undo', _journalJson(<String, Object?>{
        'shelf-life-manager-v1': jsonEncode(_envelope(
          items: <Map<String, dynamic>>[_item('i1', '牛奶')],
        )),
      }));

      final service = _newService(store);
      // ⚠️ **不装载**：`load()` 会先做**启动恢复**把 journal 消费掉 →
      //   这里要测的是「用户点清空时才发现有 prior journal」的路径。
      final cleared = await service.clearAll();
      expect(cleared.ok, isFalse);
      expect(cleared.status, 'failed');
      expect(cleared.reason, 'restored');
      expect(store.has('shelf-life-manager-v1'), isTrue);
      expect((getDB()!['items']! as List<dynamic>).length, 1,
          reason: '**恢复优先**：旧数据被还原，本次清空没有执行');
      expect(store.has('shelf-life-manager-v1_clear_undo'), isFalse,
          reason: 'journal 被消费掉（不重复弹确认）');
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
      expect(store.has('shelf-life-manager-v1'), isTrue,
          reason: '快照不合格 → **什么都不删**');
      expect(store.has('shelf-life-manager-v1_clear_undo'), isFalse);
    });
  });

  group('J9 journal 键与 chat 键的归属', () {
    test('journal 键不属 CLEAR_SLOTS；chat 键不入 clearAll', () async {
      final store = FakeRawStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope()));
      store.seed('shelf-life-manager-v1_chat', jsonEncode(<String, dynamic>{
        'version': 1,
        'entries': <dynamic>[],
        'updatedAt': 0,
      }));
      final service = _newService(store);
      await service.load();

      expect(clearSlots.length, 5);
      expect(
        clearSlots.map((ClearSlot s) => s.slot).toList(),
        <String>['main', 'prefs', 'aiKey', 'todo', 'corrupted'],
        reason: '槽位表 = JS `CLEAR_SLOTS` 同款（5 槽 · 同序）',
      );
      expect(
        clearSlots.any((ClearSlot s) => s.key == 'shelf-life-manager-v1_clear_undo'),
        isFalse,
        reason: '**journal 键不属被清槽位**（它是 undo 记录）',
      );
      expect(
        clearSlots.any((ClearSlot s) => s.key == 'shelf-life-manager-v1_chat'),
        isFalse,
        reason: '**chat 键不入 clearAll**（清空对话是独立动作）',
      );

      final cleared = await service.clearAll();
      expect(cleared.ok, isTrue);
      expect(store.has('shelf-life-manager-v1_chat'), isTrue,
          reason: '清空全部**不动对话历史**');
    });
  });

  group('J10 12 键不变量（导出信封）', () {
    test('导出键集 = 冻结清单（12 键 · 不含密钥 · 不含对话）', () async {
      final store = FakeRawStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope(
        items: <Map<String, dynamic>>[_item('i1', '牛奶')],
      )));
      store.seed('shelf-life-manager-v1_aikey', 'sk-secret');
      final service = _newService(store);
      await service.load();

      final backup = await service.exportBackup();
      expect(backup.ok, isTrue);
      final payload = jsonDecode(backup.json!) as Map<String, dynamic>;
      expect(
        payload.keys.toSet(),
        <String>{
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
        },
        reason: '导出 = **12 键**（冻结清单逐键核对）',
      );
      expect(backup.json!.contains('sk-secret'), isFalse,
          reason: '**不含密钥**（OV-7）');
      expect(payload.containsKey('chat'), isFalse,
          reason: '**不含对话**（独立键）');
    });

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
      expect(cleared.failures, <String>['main'],
          reason: '快照读失败记的是**槽位名**（删除失败才记键名）');
    });

    test('入口读 journal 失败（IO_ERROR）→ recoveryRequired/journalReadFailed', () async {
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
    });

    test('回滚写不回（槽位还原失败）→ recoveryRequired/restoreFailed', () async {
      final store = FakeRawStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope()));
      store.seed('shelf-life-manager-v1_todo', jsonEncode(<String, dynamic>{
        'version': 1,
        'tasks': <dynamic>[],
        'updatedAt': 0,
      }));
      final service = _newService(store);
      await service.load();

      // 删 todo 失败 → 触发回滚；**回滚时主键写不回** → 还原失败。
      store.failRemoveKeys.add('shelf-life-manager-v1_todo');
      store.failWriteKeys.add('shelf-life-manager-v1');
      final cleared = await service.clearAll();
      expect(cleared.ok, isFalse);
      expect(cleared.status, 'recoveryRequired');
      expect(cleared.reason, 'restoreFailed');
      expect(cleared.failures, <String>['main'],
          reason: '还原失败记的是**槽位名**');
    });

    test('journal 写**报失败但读回看着对** → 按 journal 回滚（failed/journalWriteFailed）',
        () async {
      final store = _FalseWriteJournalStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope(
        items: <Map<String, dynamic>>[_item('i1', '牛奶')],
      )));
      final service = _newService(store);
      await service.load();

      final cleared = await service.clearAll();
      expect(cleared.ok, isFalse);
      expect(cleared.status, 'failed');
      expect(cleared.reason, 'journalWriteFailed');
      expect(store.has('shelf-life-manager-v1'), isTrue,
          reason: '写失败 → **按 journal 回滚**（数据还原，不是清空）');
      expect(store.has('shelf-life-manager-v1_clear_undo'), isFalse);
    });

    test('提交未确认（journal 消失且某槽位还在）→ outcomeUnknown/clearUnconfirmed',
        () async {
      final store = _JournalBranchStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope(
        items: <Map<String, dynamic>>[_item('i1', '牛奶')],
      )));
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
      expect(second.failures, <String>['main'],
          reason: '指认**哪个槽位**还没清掉');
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
  });

  group('J13 · F3 旧键名密钥文件的一次性迁移', () {
    test('旧名在、新名不在 → **改名迁移**（保住用户已配的密钥）', () async {
      final store = FakeRawStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope()));
      store.seed('shelf-life-manager-v1_ai_key', 'sk-legacy-user-key');
      final service = _newService(store);

      await service.load();

      expect(store.has('shelf-life-manager-v1_aikey'), isTrue, reason: '**迁移到新名**');
      expect(store.disk['shelf-life-manager-v1_aikey'], 'sk-legacy-user-key',
          reason: '**用户已配的密钥保住了**（不是删掉）');
      expect(store.has('shelf-life-manager-v1_ai_key'), isFalse,
          reason: '迁移后**旧名不再存在**（明文不残留）');
    });

    test('新旧都在 → **保留新名**、删掉旧名残留', () async {
      final store = FakeRawStore();
      store.seed('shelf-life-manager-v1', jsonEncode(_envelope()));
      store.seed('shelf-life-manager-v1_aikey', 'sk-current-key');
      store.seed('shelf-life-manager-v1_ai_key', 'sk-legacy-user-key');
      final service = _newService(store);

      await service.load();

      expect(store.disk['shelf-life-manager-v1_aikey'], 'sk-current-key',
          reason: '新名才是当前真相 → **不覆盖**');
      expect(store.has('shelf-life-manager-v1_ai_key'), isFalse, reason: '旧名残留被清掉');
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

      expect(store.disk['shelf-life-manager-v1_ai_key'], 'sk-legacy-user-key',
          reason: '**旧名原样保留**（宁可多留一份，也不丢密钥）');
      expect(store.has('shelf-life-manager-v1_aikey'), isFalse);
    });
  });
}
