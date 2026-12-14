// ============================================================================
// test/storage/storage_export_clear_queue_test.dart —— D-B4-01 **导出/清空串行化**
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/2026-11-23-storage-reload-ruling.md §1.3
//       （并发纪律：复用既有 SerialWriteQueue，不引入第二把锁）+ §2.2 B/C
//       （`exportBackup→_loadNow` / `clearAll` 是现存可达的绕队列换库路径）
//       + R3 补记（D-B4-01：数据组导出/清空入口已随批 3 上线 → 隐患现存）。
//
// 【缺陷（D-B4-01 · P2）】
//   ① `exportBackup()` 直调 `_loadNow()` → **不走队列** → `setDB` 换库 +
//      重置 `readState` → 与在途写交错 → 导出内容与刚落盘的内容对不上；
//   ② `clearAll()` 走 MaintenanceGate 不走队列 → 同一时刻 `setDB(cleared)`
//      换库 → 在途写把**已删的主键又写回来** → 冷启动数据"复活"。
//
// 【修法（零新原语）】
//   两者的临界段都排进**既有同一条 `SerialWriteQueue`**（`service.queue`）：
//   发起顺序 = 完成顺序 → 与 `commit` / `save` / `reloadFromDisk` 互斥。
//
// 【覆盖】
//   D1 慢写在途 → exportBackup：导出排在在途写落盘之后（**无交错撕裂**）；
//   D2 慢写在途 → clearAll：先完整落盘 → 再删键换库（**主键不复活**）；
//   D3 export 与 clearAll 并发**互斥**（顺序 / gate 挡住 / 真并发三种）；
//   D4 行为不变量：导出 12 键逐键 · todo 读失败整体失败 · 清空后
//      readState='empty' · 附属键删失败时已删槽位还原（journal 回滚）。
//   D5 **P1-C（PA-2B 步骤 3）**：导出带 `scheduledTasks` 键且内容 = store
//      现值（不含 `nextRunAt`、不含会话草稿）；定时任务读 IO 错误 / 损坏 /
//      版本不认识 → **整体导出失败**（`scheduledTasksReadFailed`，不冒充空数组）。
//
// 【夹具】沿用 `test/support/fake_raw_store.dart` 的 `FakeRawStore`；
//   需要慢写时**派生**一个（不改共享夹具 → 不影响其他席位；手法同批 4 T2）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/scheduled_task/scheduled_task.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/scheduled_task_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// 主信封（**字段照搬 C-1**）。
Map<String, dynamic> _envelope({
  List<Map<String, dynamic>> weights = const <Map<String, dynamic>>[],
  List<Map<String, dynamic>> items = const <Map<String, dynamic>>[],
  int threshold = 7,
}) {
  return <String, dynamic>{
    'schemaVersion': 5,
    'threshold': threshold,
    'notify': true,
    'dnd': false,
    'analytics': true,
    'continuousMode': true,
    'categories': <dynamic>[],
    'items': items,
    'weights': weights,
    'ledgerEntries': <dynamic>[],
    'weightSettings': <String, dynamic>{'unit': 'kg'},
    'deviceId': 'd-test0001',
    'lastCategory': null,
    'lastShelfByCat': <String, dynamic>{},
  };
}

/// 一条体重记录（L1 信封字段）。
Map<String, dynamic> _weight(String id, String date, int grams) =>
    <String, dynamic>{
      'id': id,
      'weightG': grams,
      'unit': 'kg',
      'date': date,
      'note': '',
      'source': 'manual',
      'edited': false,
      'createdAt': 0,
    };

/// 一条物品记录（只带清空/导出要用的字段）。
Map<String, dynamic> _item(String id, String name) => <String, dynamic>{
  'id': id,
  'name': name,
  'categoryId': 'c1',
  'createdAt': 0,
  'expiresAt': 0,
  'status': 'fresh',
};

/// 慢盘（**写延迟可运行时调**；用于制造"在途写"窗口）。
///
/// ⚠️ **派生自共享夹具**（不改 `test/support/fake_raw_store.dart` → 不影响其他席位）。
class _SlowStore extends FakeRawStore {
  /// 写延迟（可运行时改：先快后慢，才能制造"在途"窗口）。
  Duration writeDelay = Duration.zero;

  /// 有序操作流水（`read:<key>` / `write-start:<key>` / `write-end:<key>` /
  /// `remove:<key>`）。
  final List<String> opLog = <String>[];

  @override
  Future<RawRead> read(String key) async {
    opLog.add('read:$key');
    return super.read(key);
  }

  @override
  Future<bool> write(String key, Object value) async {
    opLog.add('write-start:$key');
    if (writeDelay > Duration.zero) {
      await Future<void>.delayed(writeDelay);
    }
    final ok = await super.write(key, value);
    opLog.add('write-end:$key');
    return ok;
  }

  @override
  Future<bool> remove(String key) async {
    opLog.add('remove:$key');
    return super.remove(key);
  }
}

/// 构造一个**内存后端**的存储服务（主信封与待办信封共用一条写队列）。
Future<StorageService> _newService(RawStore store) async {
  final queue = SerialWriteQueue();
  final service = StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
  await service.load();
  return service;
}

/// 等流水里出现某个标记（**不靠固定时长** → 不 flaky）。
Future<void> _waitFor(_SlowStore store, String marker) async {
  for (var i = 0; i < 400; i++) {
    if (store.opLog.contains(marker)) return;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  fail('等不到流水标记：$marker（实际流水：${store.opLog}）');
}

/// 发起一次**在途写**（已进队列临界区、正卡在慢写上）。
///
/// ⚠️ 返回的 Future **不要 await 到结束**（调用方要并发触发导出/清空）。
Future<bool> _startInFlightWrite(StorageService service, _SlowStore store) {
  store.writeDelay = const Duration(milliseconds: 80);
  final future = service.commit(() async {
    final db = getDB()!;
    // ⚠️ 改一个**导出 12 键里带着**的字段（`threshold`）→ 断言导出内容时
    //   能看出「读到的是写完之后的内容」。
    db['threshold'] = 15;
    // 临界区内 submit → 直接执行（队列纪律 ⑤ → 不死锁）。
    return service.save(db, quiet: true);
  });
  return future;
}

void main() {
  setUp(() {
    // ⚠️ `core.getDB()` 是**模块级状态** → 每个用例重置（与既有夹具同纪律）。
    setDB(null);
  });

  group('D1 慢写在途 → exportBackup（无交错撕裂）', () {
    test('导出排在在途写落盘之后（读到的是写完之后的内容）', () async {
      final store = _SlowStore();
      store.seed(
        StorageKeys2.main,
        jsonEncode(
          _envelope(
            weights: <Map<String, dynamic>>[_weight('w1', '2026-08-08', 65000)],
            items: <Map<String, dynamic>>[_item('i1', '牛奶')],
          ),
        ),
      );
      final service = await _newService(store);
      expect(service.readState, 'ok');

      final inflight = _startInFlightWrite(service, store);
      await _waitFor(store, 'write-start:${StorageKeys2.main}');

      final mark = store.opLog.length;
      final backup = await service.exportBackup();
      expect(await inflight, isTrue, reason: '在途写本身成功落盘');

      expect(backup.ok, isTrue, reason: '导出成功');
      final after = store.opLog.sublist(mark);
      final writeEnd = after.indexOf('write-end:${StorageKeys2.main}');
      final exportRead = after.indexOf('read:${StorageKeys2.main}');
      expect(writeEnd, greaterThanOrEqualTo(0), reason: '在途写确实落盘了');
      expect(
        exportRead,
        greaterThan(writeEnd),
        reason: '导出的读盘**排在在途写落盘之后**（同一队列 → 无交错撕裂）',
      );

      // ⚠️ **内容口径**：导出必须是**写完之后**的库（不是撕裂的中间态）。
      final payload = jsonDecode(backup.json!) as Map<String, dynamic>;
      expect(payload['threshold'], 15, reason: '导出读到的是在途写落盘后的内容');
      expect((payload['weights']! as List<dynamic>).length, 1);
      expect((payload['items']! as List<dynamic>).length, 1);
    });

    test('导出排进的是**既有写队列**（与 commit 互斥，不新建队列）', () async {
      final store = _SlowStore();
      store.seed(StorageKeys2.main, jsonEncode(_envelope()));
      final service = await _newService(store);

      // 队列里先压一个慢任务 → 导出必须排在它后面（发起顺序 = 完成顺序）。
      final blocker = service.queue.submit<void>(() async {
        store.opLog.add('block-start');
        await Future<void>.delayed(const Duration(milliseconds: 60));
        store.opLog.add('block-end');
      });
      final mark = store.opLog.length;
      final backup = await service.exportBackup();
      await blocker;

      final after = store.opLog.sublist(mark);
      final blockEnd = after.indexOf('block-end');
      final exportRead = after.indexOf('read:${StorageKeys2.main}');
      expect(blockEnd, greaterThanOrEqualTo(0));
      expect(
        exportRead,
        greaterThan(blockEnd),
        reason: '导出排在既有队列里的在途任务之后（**零新原语**）',
      );
      expect(backup.ok, isTrue);
    });
  });

  group('D2 慢写在途 → clearAll（先落盘后换库）', () {
    test('在途写先完整落盘 → 再删键换库（主键不复活）', () async {
      final store = _SlowStore();
      store.seed(
        StorageKeys2.main,
        jsonEncode(
          _envelope(
            weights: <Map<String, dynamic>>[_weight('w1', '2026-08-08', 65000)],
            items: <Map<String, dynamic>>[_item('i1', '牛奶')],
          ),
        ),
      );
      final service = await _newService(store);
      expect(service.readState, 'ok');

      final inflight = _startInFlightWrite(service, store);
      await _waitFor(store, 'write-start:${StorageKeys2.main}');

      final mark = store.opLog.length;
      final cleared = await service.clearAll();
      expect(await inflight, isTrue, reason: '在途写本身成功落盘');

      expect(cleared.ok, isTrue, reason: '清空完成');
      expect(cleared.status, 'cleared');
      expect(cleared.mainDeleted, isTrue);

      final after = store.opLog.sublist(mark);
      final writeEnd = after.indexOf('write-end:${StorageKeys2.main}');
      final removeMain = after.indexOf('remove:${StorageKeys2.main}');
      expect(writeEnd, greaterThanOrEqualTo(0), reason: '在途写确实落盘了');
      expect(
        removeMain,
        greaterThan(writeEnd),
        reason: '删主键排在在途写落盘之后（**先落盘 / 后换库**）',
      );

      // ⚠️ **关键**：清空后主键**不能被在途写复活**（磁盘上没有主键）。
      expect(
        store.has(StorageKeys2.main),
        isFalse,
        reason: '主键已删且未被在途写写回来（无"复活"）',
      );
      expect(service.readState, 'empty', reason: '清空后 readState=empty');
      expect(
        (getDB()!['items']! as List<dynamic>).length,
        0,
        reason: '内存库已换库（items 归零）',
      );
      expect(service.gate.isOpen, isTrue, reason: '清空完成 → gate 重新开放');
    });
  });

  group('D3 export 与 clearAll 并发互斥', () {
    test('先导出后清空：导出拿到清空前的内容，清空后 readState=empty', () async {
      final store = _SlowStore();
      store.seed(
        StorageKeys2.main,
        jsonEncode(_envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')])),
      );
      final service = await _newService(store);

      final backup = await service.exportBackup();
      expect(backup.ok, isTrue);
      final payload = jsonDecode(backup.json!) as Map<String, dynamic>;
      expect(
        (payload['items']! as List<dynamic>).length,
        1,
        reason: '导出内容是清空前��（完整）',
      );

      final cleared = await service.clearAll();
      expect(cleared.ok, isTrue);
      expect(service.readState, 'empty');
    });

    test('清空先发起（gate 关）→ 并发导出被挡（busy，不读盘不换库）', () async {
      final store = _SlowStore();
      store.seed(StorageKeys2.main, jsonEncode(_envelope()));
      final service = await _newService(store);

      // ⚠️ `clearAll()` 一进入就 `gate.close(preparing)` → 新写 / 导出被挡。
      final clearFuture = service.clearAll();
      final mark = store.opLog.length;
      final backup = await service.exportBackup();
      final cleared = await clearFuture;

      expect(backup.ok, isFalse, reason: '清空期间导出被挡（互斥）');
      expect(backup.reason, 'busy');
      expect(backup.json, isNull, reason: '被挡的导出**不产出内容**');
      expect(cleared.ok, isTrue, reason: '清空本身完成');

      final after = store.opLog.sublist(mark);
      // ⚠️ **口径**：清空自己的快照会读一次主键 → 允许**恰好 1 次**；
      //   被挡的导出**一次都不许读**（不能插进清空的临界段）。
      final mainReads = after
          .where((String e) => e == 'read:${StorageKeys2.main}')
          .length;
      expect(mainReads, 1, reason: '被挡的导出**没有读盘**（只有清空自己的快照读了一次）');
      expect(service.readState, 'empty');
    });

    test('真并发（在途慢写 + 同时发起导出与清空）：导出被 gate 挡、清空完成、无交错', () async {
      final store = _SlowStore();
      store.seed(
        StorageKeys2.main,
        jsonEncode(_envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')])),
      );
      final service = await _newService(store);

      // ⚠️ **在途慢写**（把队列占住 → 导出与清空都得排在它后面）。
      final inflight = _startInFlightWrite(service, store);
      await _waitFor(store, 'write-start:${StorageKeys2.main}');

      final mark = store.opLog.length;
      final exportFuture = service.exportBackup();
      final clearFuture = service.clearAll();
      final backup = await exportFuture;
      final cleared = await clearFuture;
      expect(await inflight, isTrue, reason: '在途写本身成功落盘');

      // ① **导出被维护闸门挡住**（**确定性**）：清空的 `gate.close(preparing)`
      //    是**同步**发生的 → 导出出队时 gate 已关 → 不得产出内容。
      expect(backup.ok, isFalse, reason: '导出被清空的维护闸门挡住（不产出内容）');
      expect(backup.reason, 'busy');
      expect(backup.json, isNull, reason: '被挡的导出**不产出内容**');

      // ② **导出一次盘都没读**（它连临界体都没进）→ 没插进清空的临界段。
      final after = store.opLog.sublist(mark);
      final mainReads = after
          .where((String e) => e == 'read:${StorageKeys2.main}')
          .length;
      expect(
        mainReads,
        1,
        reason:
            '只有清空自己的快照读了一次主键；导出**一次都没读**'
            '（若导出插进临界段或绕队列，这里会 >1）',
      );

      // ③ **在途写先落盘 → 再删键换库**（主键不复活）。
      final writeEnd = after.indexOf('write-end:${StorageKeys2.main}');
      final removeMain = after.indexOf('remove:${StorageKeys2.main}');
      expect(writeEnd, greaterThanOrEqualTo(0), reason: '在途写确实落盘了');
      expect(
        removeMain,
        greaterThan(writeEnd),
        reason: '删主键排在在途写落盘之后（先落盘 / 后换库）',
      );
      expect(
        store.has(StorageKeys2.main),
        isFalse,
        reason: '主键已删且未被在途写写回来（无"复活"）',
      );

      // ④ **清空完成**（终态）。
      expect(cleared.ok, isTrue, reason: '清空完成');
      expect(cleared.status, 'cleared');
      expect(service.readState, 'empty', reason: '终态：清空后的空库');
    });

    test('定序（export 先入队 → 跑完后再发起 clear）：导出拿到清空前完整内容', () async {
      final store = _SlowStore();
      store.seed(
        StorageKeys2.main,
        jsonEncode(_envelope(items: <Map<String, dynamic>>[_item('i1', '牛奶')])),
      );
      final service = await _newService(store);

      // ⚠️ **导出先入队**（不 await）。
      final exportFuture = service.exportBackup();
      // ⚠️ **等导出的临界体真正跑完**（微任务排干 → 不用固定时长猜）。
      await Future<void>.delayed(Duration.zero);
      // 这时导出已完成、gate 仍开着 → 再发起清空（定序：导出 → 清空）。
      final clearFuture = service.clearAll();
      final backup = await exportFuture;
      final cleared = await clearFuture;

      expect(backup.ok, isTrue, reason: '导出成功（未被维护闸门挡）');
      final payload = jsonDecode(backup.json!) as Map<String, dynamic>;
      expect(
        payload.keys.length,
        22,
        reason: '导出 = 22 键（含个人记忆、日程、睡眠、对话历史、偏好 / 周摘要与预算订阅、定时任务）（21 键 + scheduledTasks；完整，不撕裂）',
      );
      expect(
        (payload['items']! as List<dynamic>).length,
        1,
        reason: '导出拿到的是**清空前**的完整内容',
      );

      // ⚠️ **定序断言**：导出的读盘**全部先于**清空的第一个删除。
      final after = store.opLog;
      final exportRead = after.indexOf('read:${StorageKeys2.main}');
      final firstRemove = after.indexOf('remove:${StorageKeys2.main}');
      expect(exportRead, greaterThanOrEqualTo(0), reason: '导出确实读过盘');
      expect(
        firstRemove,
        greaterThan(exportRead),
        reason: '导出的读盘**全部先于**清空的第一个删除（定序：导出 → 清空）',
      );

      expect(cleared.ok, isTrue, reason: '清空完成');
      expect(service.readState, 'empty');
    });
  });

  group('D4 行为不变量（断言随 P1-2 升 19 键、P1-4 升 20 键、P1-3 升 21 键、P1-C（PA-2B）升 22 键（含个人记忆、日程、睡眠、对话历史、偏好 / 周摘要与预算订阅、定时任务））', () {
    test('导出 = 22 键（含个人记忆、日程、睡眠、对话历史、偏好 / 周摘要与预算订阅、定时任务）（逐键核对；21 键 + scheduledTasks）', () async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys2.main,
        jsonEncode(
          _envelope(
            weights: <Map<String, dynamic>>[_weight('w1', '2026-08-08', 65000)],
            items: <Map<String, dynamic>>[_item('i1', '牛奶')],
          ),
        ),
      );
      final service = await _newService(store);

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
        },
        reason: '导出 = L1 的 11 键 + todo + notes + habits + schedule + sleep + personalMemory + chat + preferences + weeklySummaries + ledgerBudget + scheduledTasks = **22 键**（P1-1 + P1-2 + P1-4 + P1-3 + P1-C 逐键核对）',
      );
      expect(payload['todo'], isA<Map<String, dynamic>>());
      // ⚠️ 批 9：新域键恒在（本用例盘上没有 notes/habits → 合法空信封，不是缺键）。
      expect(payload['notes'], isA<Map<String, dynamic>>());
      expect(
        (payload['notes']! as Map<String, dynamic>)['notes']! as List<dynamic>,
        isEmpty,
      );
      expect(payload['habits'], isA<Map<String, dynamic>>());
      // ⚠️ P1-4：sleep 键恒在（盘上没有睡眠记录 → 合法空信封，不是缺键）。
      expect(payload['sleep'], isA<Map<String, dynamic>>());
      expect(
        (payload['sleep']! as Map<String, dynamic>)['records']! as List<dynamic>,
        isEmpty,
      );
    });

    test('todo 读失败 → 整体导出失败（不拿空数据冒充完整备份）', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys2.main, jsonEncode(_envelope()));
      store.seed(StorageKeys2.todo, '{ 这不是合法 JSON');
      final service = await _newService(store);

      final backup = await service.exportBackup();
      expect(backup.ok, isFalse);
      expect(backup.reason, 'todoReadFailed');
      expect(backup.todoState, 'corrupted');
      expect(backup.json, isNull, reason: '失败不产出内容');
    });

    test('清空后 readState=empty + 内存库换库 + 主键已删', () async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys2.main,
        jsonEncode(
          _envelope(
            weights: <Map<String, dynamic>>[_weight('w1', '2026-08-08', 65000)],
            items: <Map<String, dynamic>>[_item('i1', '牛奶')],
          ),
        ),
      );
      final service = await _newService(store);

      final cleared = await service.clearAll();
      expect(cleared.ok, isTrue);
      expect(cleared.status, 'cleared');
      expect(cleared.mainDeleted, isTrue);
      expect(service.readState, 'empty');
      expect(service.canWrite, isTrue, reason: '空库可写');
      expect(store.has(StorageKeys2.main), isFalse);
      expect(store.has(StorageKeys2.todo), isFalse);
      // ⚠️ **D-B8-02 · AD-014**：偏好影子**被重写回来**（只含偏好、**临时态归零**）
      //   → 冷启动才不会把用户偏好回落成默认（阈值 30→7、deviceId 重生）。
      expect(
        store.has(StorageKeys2.prefs),
        isTrue,
        reason: '偏好影子重写回来（AD-014：清数据 ≠ 恢复出厂）',
      );
      final shadow = jsonDecode(
        store.disk[StorageKeys2.prefs]! as String,
      ) as Map<String, dynamic>;
      expect(shadow['everAdded'], 0, reason: '**临时态**（曾录入件数）清零');
      expect(shadow['favHintOff'], isFalse, reason: '**临时态**（引导条）清零');
      expect(shadow.containsKey('items'), isFalse, reason: '影子里**不含数据**');
      expect((getDB()!['items']! as List<dynamic>).length, 0);
      expect((getDB()!['weights']! as List<dynamic>).length, 0);
    });

    test('附属键删失败 → 已删的附属槽位还原（**journal 回滚**）+ gate 重新开放', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys2.main, jsonEncode(_envelope()));
      store.seed(
        StorageKeys2.prefs,
        jsonEncode(<String, dynamic>{'deviceId': 'd-test0001'}),
      );
      store.seed('shelf-life-manager-v1_aikey', 'sk-secret');
      // ⚠️ **待办键必须在盘上**（批 7 · D-221 与 JS 对齐）：JS 的 `removeRawState`
      //   回报的是**三态**（absent / present / ioError）——「键本来就不在」=
      //   absent = **删成功了**；只有「键还在」才是删除失败。
      //   → 故障注入必须打在**盘上真实存在的键**上，才测得到删除失败分支。
      store.seed(
        StorageKeys2.todo,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'tasks': <dynamic>[],
          'updatedAt': 0,
        }),
      );
      final service = await _newService(store);

      // ⚠️ **删附属键（todo）失败** → 主键 / prefs / aiKey 已删 →
      //   必须把**已删的附属槽位还原**（批 7 · D-221：按 **journal** 回滚，
      //   不再是内存快照回滚）。
      store.failRemoveKeys.add(StorageKeys2.todo);
      final cleared = await service.clearAll();

      expect(cleared.ok, isFalse);
      expect(cleared.status, 'failed');
      expect(cleared.reason, 'deleteFailed');
      expect(cleared.failures, <String>[
        StorageKeys2.todo,
      ], reason: 'failures 记的是**键名**');
      expect(
        store.has(StorageKeys2.prefs),
        isTrue,
        reason: '已删的 prefs 槽位被**还原**（journal 回滚）',
      );
      expect(
        store.has('shelf-life-manager-v1_aikey'),
        isTrue,
        reason: '已删的 aiKey 槽位被**还原**（journal 回滚）',
      );
      // ⚠️ **批 7 · D-221 与 JS 对齐**：回滚**成功**（槽位逐个读回核对通过）
      //   → 数据是完整的 → gate **重新开放**（JS `finishRestored` → `runtime.open()`）。
      //   ⚠️ 旧断言是 `recoveryRequired`（批 3~5 的**内存快照**回滚口径）——
      //   那会让用户**再也写不进东西**（没有手动恢复入口）→ 按 JS 协议改正。
      //   `recoveryRequired` 现在只在**回滚本身失败**时出现（另有用例覆盖）。
      expect(
        service.gate.isOpen,
        isTrue,
        reason: '回滚成功 → gate 重新开放（JS `finishRestored` 同款）',
      );
      expect(service.canWrite, isTrue);
      expect(
        store.has(StorageKeys2.clearUndo),
        isFalse,
        reason: '回滚完成后 journal 必须被删掉（否则下次启动又来一次还原）',
      );
    });

    test('主键删失败 → 什么都不删（磁盘原样）+ gate 重新开放', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys2.main, jsonEncode(_envelope()));
      store.seed(
        StorageKeys2.prefs,
        jsonEncode(<String, dynamic>{'deviceId': 'd-test0001'}),
      );
      final service = await _newService(store);

      // ⚠️ **删主键失败** → 附属键都还在（不得先删附属再删主键）。
      store.failRemoveKeys.add(StorageKeys2.main);
      final cleared = await service.clearAll();

      expect(cleared.ok, isFalse);
      expect(cleared.status, 'failed');
      expect(cleared.reason, 'deleteFailed');
      expect(cleared.failures, <String>[
        StorageKeys2.main,
      ], reason: 'failures 记的是**键名**');
      expect(store.has(StorageKeys2.main), isTrue, reason: '主键没删掉');
      expect(store.has(StorageKeys2.prefs), isTrue, reason: '附属键没动');
      expect(service.gate.isOpen, isTrue, reason: '失败 → gate 重新开放');
    });

    test('清空期间 gate 关着 → 新写被入口拒绝（挡住新写入口）', () async {
      final store = _SlowStore();
      store.seed(StorageKeys2.main, jsonEncode(_envelope()));
      final service = await _newService(store);

      final clearFuture = service.clearAll();
      // ⚠️ gate 已关（preparing）→ `canWrite` 恒假 → 写口在**入口**被拒。
      expect(service.canWrite, isFalse);
      final rejected = await service.save(
        getDB() ?? coreDefaults(),
        quiet: true,
      );
      expect(rejected, isFalse, reason: '清空期间写口被拒（不排队、不落盘）');

      final cleared = await clearFuture;
      expect(cleared.ok, isTrue);
      expect(service.gate.isOpen, isTrue);
    });
  });

  group('D5 · P1-C（PA-2B 步骤 3）定时任务进备份（仅导出侧）', () {
    test('导出 payload 的 scheduledTasks = store 现值（nextRunAt 不落盘；草稿不进备份）', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys2.main, jsonEncode(_envelope()));
      final service = await _newService(store);

      // 走真实写路径（mutate 落盘）→ 导出读到的必须是同一份信封。
      final task = ScheduledTaskRecord.newTask(
        id: 'st1700000000000n0',
        title: '提醒我交物业费',
        trigger: const ScheduledTaskTrigger(
          repeat: scheduledTaskRepeatWeekly,
          time: '09:00',
          weekday: 1,
        ),
        action: const <String, dynamic>{
          'title': '交物业费',
          'body': '今天是最后一天',
        },
        nowMs: 1700000000000,
      );
      final written = await service.scheduledTaskStore.mutate(
        (List<ScheduledTaskRecord> tasks) => <ScheduledTaskRecord>[
          ...tasks,
          task,
        ],
      );
      expect(written['ok'], isTrue, reason: '定时任务落盘成功（才谈得上导出）');
      // 未确认的会话草稿：进程内内存 → 不进备份（设计 §3.3 :582）。
      service.scheduledTaskStore.setDraft(
        'scheduledTaskDraft',
        <String, dynamic>{'title': '草稿里的任务（未确认）'},
      );

      final backup = await service.exportBackup();
      expect(backup.ok, isTrue, reason: backup.reason);
      final payload = jsonDecode(backup.json!) as Map<String, dynamic>;
      expect(
        payload.containsKey('scheduledTasks'),
        isTrue,
        reason: '22 键里必须有定时任务键（驼峰）',
      );
      final onDiskJson = store.disk[ScheduledTaskStore.key]! as String;
      final onDisk = jsonDecode(onDiskJson) as Map<String, dynamic>;
      expect(
        payload['scheduledTasks'],
        onDisk,
        reason: '导出键 = 盘上 store 现值（逐字段一致：{version, tasks, updatedAt}）',
      );
      final scheduledTasksPayload =
          payload['scheduledTasks']! as Map<String, dynamic>;
      final exportedTasks = scheduledTasksPayload['tasks']! as List<dynamic>;
      expect(exportedTasks, hasLength(1));
      final first = exportedTasks.single as Map<String, dynamic>;
      expect(first['id'], 'st1700000000000n0');
      expect(
        first.containsKey('nextRunAt'),
        isFalse,
        reason: '下次执行时间是读侧投影，不落盘、不进备份',
      );
      expect(
        backup.json!.contains('草稿里的任务'),
        isFalse,
        reason: '未确认草稿不进备份',
      );
      expect(backup.scheduledTasksState, 'ok');
    });

    test('盘上没有定时任务键 → 合法空信封（不是缺键，也不是失败）', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys2.main, jsonEncode(_envelope()));
      final service = await _newService(store);

      final backup = await service.exportBackup();
      expect(backup.ok, isTrue, reason: backup.reason);
      final payload = jsonDecode(backup.json!) as Map<String, dynamic>;
      expect(payload['scheduledTasks'], <String, dynamic>{
        'version': 1,
        'tasks': <dynamic>[],
        'updatedAt': 0,
      }, reason: '合法空态：键恒在、信封为空，不是缺键');
      expect(backup.scheduledTasksState, 'empty');
    });

    test('scheduledTasks 读 IO 错误 → 整体导出失败（不冒充空数组）', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys2.main, jsonEncode(_envelope()));
      final service = await _newService(store);
      store.failReadKeys.add(ScheduledTaskStore.key);

      final backup = await service.exportBackup();
      expect(backup.ok, isFalse);
      expect(backup.reason, 'scheduledTasksReadFailed');
      expect(backup.scheduledTasksState, 'ioError');
      expect(
        backup.json,
        isNull,
        reason: '失败不产出内容（不以空数组冒充完整备份）',
      );
    });

    test('scheduledTasks 损坏 / 版本不认识 → 整体导出失败', () async {
      // ① 坏 JSON（一条任务解不出来也算整份损坏）。
      final corruptedStore = FakeRawStore();
      corruptedStore.seed(StorageKeys2.main, jsonEncode(_envelope()));
      corruptedStore.seed(ScheduledTaskStore.key, '{ 这不是合法定时任务信封');
      final corruptedService = await _newService(corruptedStore);
      final corrupted = await corruptedService.exportBackup();
      expect(corrupted.ok, isFalse);
      expect(corrupted.reason, 'scheduledTasksReadFailed');
      expect(corrupted.scheduledTasksState, 'corrupted');
      expect(corrupted.json, isNull);

      // ② 版本不认识（信封版本 ≠ 1）→ 同样整体失败，不按空数组导出。
      final badVersionStore = FakeRawStore();
      badVersionStore.seed(StorageKeys2.main, jsonEncode(_envelope()));
      badVersionStore.seed(
        ScheduledTaskStore.key,
        jsonEncode(<String, dynamic>{
          'version': 99,
          'tasks': <dynamic>[],
          'updatedAt': 0,
        }),
      );
      final badVersionService = await _newService(badVersionStore);
      final badVersion = await badVersionService.exportBackup();
      expect(badVersion.ok, isFalse);
      expect(badVersion.reason, 'scheduledTasksReadFailed');
      expect(badVersion.scheduledTasksState, 'badVersion');
      expect(badVersion.json, isNull);
    });
  });
}
