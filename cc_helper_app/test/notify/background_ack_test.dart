// ============================================================================
// test/notify/background_ack_test.dart —— 动作按钮「知道了」→ 写 ackAt
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/proactive.md §1.2（动作按钮「知道了」= 先别提醒）
//       + §1.1（「先别提醒」写 ackAt，物品**仍留在台账与统计**）
//       + 2026-11-23 批 6 派发简报 §三·5（后台回调写 ackAt，**不打开应用**）
//
// 【覆盖】
//   · 后台 isolate 写 ackAt → **落库**（ackAt 非空）；
//   · **台账保留**（物品还在，只是不再计入待处理提醒）；
//   · 物品已删 / 不存在 → **不写**（不凭空造记录）。
// ============================================================================

import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/notify/background_scan.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/memory_raw_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// 造一份内存存储会话（装载 → 空库）。
Future<StorageService> _service() async {
  final store = MemoryRawStore();
  final queue = SerialWriteQueue();
  final service = StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
  await service.load();
  return service;
}

/// 造一份**可编排写失败**的存储会话（返回会话 + 存储替身）。
Future<(StorageService, FakeRawStore)> _serviceWithStore() async {
  final store = FakeRawStore();
  final queue = SerialWriteQueue();
  final service = StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
  await service.load();
  return (service, store);
}

/// 造一条物品。
Map<String, dynamic> _item(String id, String name) {
  final today = coreToday();
  return <String, dynamic>{
    'id': id,
    'name': name,
    'cat': 'c_food',
    'prod': '',
    'shelfVal': '',
    'shelfUnit': 'd',
    'openDate': '',
    'openVal': '',
    'openUnit': 'd',
    'directExpiry': coreToIso(today.add(const Duration(days: 2))),
  };
}

/// 取物品的 `ackAt`。
Object? _ackAtOf(String id) {
  final items = getDB()!['items'] as List<dynamic>;
  for (final raw in items) {
    final item = raw as Map<String, dynamic>;
    if (item['id'] == id) return item['ackAt'];
  }
  return null;
}

void main() {
  test('动作「知道了」→ 写 ackAt 并落盘（**台账保留**）', () async {
    final service = await _service();
    final db = getDB()!;
    db['items'] = <dynamic>[_item('E1', '牛奶')];

    final ok = await writeAckToService(service, 'E1');
    expect(ok, isTrue, reason: '写入并落盘成功');
    expect(_ackAtOf('E1'), isNotNull, reason: 'ackAt 已写（该物品不再计入待处理提醒）');

    // 台账保留：物品**仍在**库里。
    final items = getDB()!['items'] as List<dynamic>;
    expect(items.length, 1, reason: '「先别提醒」不是删除（物品留在台账与统计）');
  });

  test('ackAt 写的是**本地日零点**（与 L1 口径一致）', () async {
    final service = await _service();
    (getDB()!)['items'] = <dynamic>[_item('E1', '牛奶')];
    await writeAckToService(service, 'E1');

    final stamp = _ackAtOf('E1');
    expect(stamp, isA<int>());
    final today = coreToday();
    expect(stamp, today.millisecondsSinceEpoch, reason: '写本地日零点毫秒');
  });

  test('**缺陷修复回归 D-B6-04**：ack 写失败 → 补偿撤位（下一扫描 fresh 路径如实补报）', () async {
    final (service, store) = await _serviceWithStore();
    final items = <dynamic>[];
    final item = <String, dynamic>{
      'id': 'E1',
      'name': '牛奶',
      'cat': 'c_food',
      'prod': '',
      'shelfVal': '',
      'shelfUnit': 'd',
      'openDate': '',
      'openVal': '',
      'openUnit': 'd',
      'directExpiry': coreToIso(coreToday().add(const Duration(days: 2))),
      'alerted': '3', // 档位已置位（扫描时置的）
    };
    items.add(item);
    (getDB()!)['items'] = items;

    // 主键写失败（模拟 IO 失败）→ ack 写不进去。
    store.failWriteKeys.add(StorageKeys.main);
    final ok = await writeAckToService(service, 'E1');
    expect(ok, isFalse, reason: '写盘失败 → 如实失败');

    // 瞬态失败恢复 → 补偿生效。
    store.failWriteKeys.remove(StorageKeys.main);
    await compensateAckFailure(service, 'E1');

    expect(
      item.containsKey('ackAt'),
      isFalse,
      reason: '内存里的 ackAt 撤掉（不算「已处理」）',
    );
    expect(
      item.containsKey('alerted'),
      isFalse,
      reason: '**档位去重位撤销** → 下一前台扫描走 fresh 路径如实补报（提醒不静默消失）',
    );
  });

  test('物品不存在 → **不写**（不凭空造记录）', () async {
    final service = await _service();
    (getDB()!)['items'] = <dynamic>[_item('E1', '牛奶')];

    final ok = await writeAckToService(service, '不存在');
    expect(ok, isFalse);
    expect(_ackAtOf('E1'), isNull, reason: '别的物品不受影响');
  });
}
