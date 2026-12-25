// ============================================================================
// test/l1_golden/storage_journal_baseline_test.dart —— D-221 journal 协议
//                        **与 Node 基线逐值对齐**
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-24-batch7/DISPATCH-data.md §五.2
//       （journal 协议新增向量须与 Node 基线对齐）
//       + cc_helper_app/tool/l1_golden/source/utils/storage.js 的 `clearAll()`（:753-832）·
//         `decodeJournal`（:587-601）· `restoreJournal`（:692+）· `CLEAR_SLOTS`（:561）
//
// 【期望值的来源（**不是**从 Dart 实现反推出来的）】
//   本文件的期望值 = **小程序权威实现 `storage.js` 实跑**的结果。
//   复现方式（探针跑在仓库外，**不落仓库**）：
//     · 用与 `cc_helper_app/tool/l1_golden/cases/storage_cases.mjs` **同款**的 `wx` 桩
//       （`getStorage` 缺键走 fail → 枚举证明缺席；`setStorage` 异步；
//        `removeStorage` 删除；`getStorageInfo` 给键枚举）；
//     · 每次用例**清 require 缓存**后重新 require `cc_helper_app/tool/l1_golden/source/utils/storage.js`
//       （storage.js 有模块级状态）→ 与 Node 金样本生成器同纪律；
//     · 逐个分支跑 `storage.clearAll()` → 打印 `{ok, mainDeleted, status, reason,
//       failures, recoveryRequired, remainingKeys}`；
//   七个分支的实跑输出**逐字抄进**下面各用例的期望值。
//
// 【与共享 fixture 的关系（**如实登记**）】
//   ⚠️ `cc_helper_app/tool/l1_golden/fixtures/storage.json` 是金样本生成器的共享文件
//     （单写者纪律）→ 本席**没有**改它。
//     → 共享侧待办：把 S1~S6 六条向量补进该 fixture（**主理人 / tools 负责人**）。
//     → 本文件 = Dart 侧的**等价护栏**（现在就能跑、现在就能红）。
//
// 【Android 特有分支（如实登记）】
//   · **启动恢复（recoverNow）**：JS 侧只有显式的 `recoverPendingClear()`；
//     Dart 侧按派发简报 §二.B「恢复时机：StorageService 初始化（或首次维护操作
//     gate 前）」→ **在 `load()` 时自动消费 journal**。
//     ⇒ 差异只在**触发时机**（Dart 更早），**终态语义与 JS 一致**
//       （journal 被消费 + 数据被还原）；对应向量 = S6/S7。
//   · **成功清空后的 `prefs` 影子键（D-B8-02 · AD-014）**：Android 的「清空全部」
//     **保留用户偏好**（清数据 ≠ 恢复出厂）→ 成功后**把保留的偏好重写回影子**
//     （否则冷启动偏好回落默认）；JS 侧 `finishCleared` 把偏好**重置为默认值**
//     且**不重写影子** → **剩余键集合有意不同**（`_shape` 只在这条路径上豁免
//     `prefs` 键；失败 / 回滚路径仍与 Node 基线逐值对照）。
//   · 其余分支（写失败 / 读回不一致 / 删槽失败 / 删 journal 失败 / prior 优先）
//     **与 JS 逐字一致**（含 `reason` 与 `failures` 的取值）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

const String _lsKey = 'shelf-life-manager-v1';
const String _prefsKey = 'shelf-life-manager-v1_prefs';
const String _corruptedKey = 'shelf-life-manager-v1_corrupted';
const String _todoKey = 'shelf-life-manager-v1_todo';
const String _aiKey = 'shelf-life-manager-v1_aikey';
const String _undoKey = 'shelf-life-manager-v1_clear_undo';

/// 与 Node 探针**同款**的种子盘（字段逐字一致）。
FakeRawStore _seedDisk({bool withExtras = false}) {
  final store = FakeRawStore();
  store.seed(
    _lsKey,
    jsonEncode(<String, dynamic>{
      'schemaVersion': 5,
      'threshold': 15,
      'notify': true,
      'dnd': false,
      'analytics': false,
      'continuousMode': true,
      'categories': <dynamic>[
        <String, dynamic>{
          'id': 'c_cos',
          'name': '化妆品',
          'def': true,
          'order': 1,
        },
      ],
      'items': <dynamic>[
        <String, dynamic>{
          'id': 'i1',
          'name': '牛奶',
          'cat': 'c_food',
          'prod': '2026-11-01',
        },
      ],
      'weights': <dynamic>[],
      'weightSettings': <String, dynamic>{
        'unit': 'kg',
        'heightCm': null,
        'targetWeightG': null,
        'targetDate': '',
      },
      'ledgerEntries': <dynamic>[],
      'deviceId': 'd-nodebase01',
      'lastCategory': null,
      'lastShelfByCat': <String, dynamic>{},
    }),
  );
  store.seed(
    _prefsKey,
    jsonEncode(<String, dynamic>{'deviceId': 'd-nodebase01'}),
  );
  if (withExtras) {
    store.seed(_corruptedKey, '{ 坏副本');
    store.seed(_aiKey, 'sk-secret');
    store.seed(
      _todoKey,
      jsonEncode(<String, dynamic>{
        'version': 1,
        'tasks': <dynamic>[],
        'updatedAt': 0,
      }),
    );
  }
  return store;
}

/// 一份**合法的 journal**（与 Node 探针同款）。
String _journalJson(String mainValue) {
  return jsonEncode(<String, dynamic>{
    'version': 1,
    'kind': 'clearAllUndo',
    'operationId': 'clear-node-probe',
    'createdAt': 1700000000000,
    'entries': <Map<String, dynamic>>[
      <String, dynamic>{'slot': 'main', 'present': true, 'value': mainValue},
      <String, dynamic>{
        'slot': 'prefs',
        'present': true,
        'value': jsonEncode(<String, dynamic>{'deviceId': 'd-nodebase01'}),
      },
      <String, dynamic>{'slot': 'aiKey', 'present': false},
      <String, dynamic>{'slot': 'todo', 'present': false},
      <String, dynamic>{'slot': 'corrupted', 'present': false},
    ],
  });
}

/// 存储服务（主信封与待办信封共用一条写队列）。
Future<StorageService> _newService(FakeRawStore store) async {
  final queue = SerialWriteQueue();
  final service = StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
  await service.load();
  return service;
}

/// 清空结果的**可比形状**（与 Node 探针的输出字段一一对应）。
///
/// ⚠️ **AD-014 豁免（只在「清空成功」这一条路径上）**：Android 的「清空全部」
///   **保留用户偏好**（清数据 ≠ 恢复出厂）→ 清空成功后**偏好影子键会被重写回来**
///   （D-B8-02：不重写 → 冷启动走 `fresh` 分支 → 偏好回落默认）；
///   JS 侧 `finishCleared` 把偏好**重置为默认值**且**不重写影子**
///   → 两者在「成功清空后的剩余键」上**有意不同**。
/// ⚠️ **只豁免成功清空**：失败 / 回滚路径上 `prefs` 槽由 journal **原样还原**
///   → 仍与 Node 基线**逐值对照**（不削弱覆盖面）。
Map<String, dynamic> _shape(StorageClearResult r, FakeRawStore store) {
  final remaining = store.disk.keys.toList()..sort();
  if (r.ok && r.status == 'cleared') {
    remaining.remove(_prefsKey);
  }
  return <String, dynamic>{
    'ok': r.ok,
    'mainDeleted': r.mainDeleted,
    'status': r.status,
    'reason': r.reason,
    'failures': r.failures,
    'recoveryRequired': r.recoveryRequired,
    'remainingKeys': remaining,
  };
}

void main() {
  setUp(() {
    setDB(null);
  });

  group('D-221 journal 协议（期望值 = Node 基线实跑输出）', () {
    test('S1 正常清空 → cleared；**数据键**都不剩（保留偏好影子和密钥 · v10）', () async {
      final store = _seedDisk(withExtras: true);
      final service = await _newService(store);

      final r = await service.clearAll();
      expect(_shape(r, store), <String, dynamic>{
        'ok': true,
        'mainDeleted': true,
        'status': 'cleared',
        'reason': '',
        'failures': <String>[],
        'recoveryRequired': false,
        'remainingKeys': <String>[_aiKey],
      });

      // ⚠️ **AD-014 的 Dart 侧补强**（Node 基线**覆盖不到**这一面）：
      //   成功清空后 Android **保留偏好影子**（只含偏好、**不含数据**）→
      //   冷启动才不会把用户偏好回落成默认（D-B8-02）。
      expect(store.has(_lsKey), isFalse, reason: '主键真的删了');
      expect(store.disk[_aiKey], 'sk-secret', reason: 'v10 清空保留密钥');
      expect(store.has(_todoKey), isFalse, reason: '待办槽删了');
      expect(store.has(_corruptedKey), isFalse, reason: '损坏副本槽删了');
      expect(store.has(_undoKey), isFalse, reason: 'journal 键删了');
      expect(store.has(_prefsKey), isTrue, reason: '偏好影子被**重写回来**（AD-014）');
      final shadow =
          jsonDecode(store.disk[_prefsKey]! as String) as Map<String, dynamic>;
      expect(shadow['threshold'], 15, reason: '影子保留阈值');
      expect(shadow['deviceId'], 'd-nodebase01', reason: '影子保留 deviceId');
      expect(shadow.containsKey('items'), isFalse, reason: '影子里**不含数据**');
    });

    test('S2 删主键失败 → failed/deleteFailed；数据原样', () async {
      final store = _seedDisk();
      final service = await _newService(store);
      store.failRemoveKeys.add(_lsKey);

      final r = await service.clearAll();
      expect(_shape(r, store), <String, dynamic>{
        'ok': false,
        'mainDeleted': false,
        'status': 'failed',
        'reason': 'deleteFailed',
        'failures': <String>[_lsKey],
        'recoveryRequired': false,
        'remainingKeys': <String>[_lsKey, _prefsKey],
      });
    });

    test('S3 删附属键失败 → failed/deleteFailed；**按 journal 回滚**', () async {
      final store = _seedDisk();
      store.seed(_aiKey, 'sk-secret');
      store.seed(
        _todoKey,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'tasks': <dynamic>[],
          'updatedAt': 0,
        }),
      );
      final service = await _newService(store);
      store.failRemoveKeys.add(_todoKey);

      final r = await service.clearAll();
      expect(_shape(r, store), <String, dynamic>{
        'ok': false,
        'mainDeleted': false,
        'status': 'failed',
        'reason': 'deleteFailed',
        'failures': <String>[_todoKey],
        'recoveryRequired': false,
        'remainingKeys': <String>[_lsKey, _aiKey, _prefsKey, _todoKey]..sort(),
      });
    });

    test('S4 journal 写失败 → failed/journalWriteFailed；什么都没删', () async {
      final store = _seedDisk();
      final service = await _newService(store);
      store.failWriteKeys.add(_undoKey);

      final r = await service.clearAll();
      expect(_shape(r, store), <String, dynamic>{
        'ok': false,
        'mainDeleted': false,
        'status': 'failed',
        'reason': 'journalWriteFailed',
        'failures': <String>['journal'],
        'recoveryRequired': false,
        'remainingKeys': <String>[_lsKey, _prefsKey],
      });
    });

    test(
      'S5 删 journal 失败 → recoveryRequired/journalCleanupFailed（回滚后仍删不掉）',
      () async {
        final store = _seedDisk();
        store.seed(_aiKey, 'sk-secret');
        final service = await _newService(store);
        store.failRemoveKeys.add(_undoKey);

        final r = await service.clearAll();
        expect(_shape(r, store), <String, dynamic>{
          'ok': false,
          'mainDeleted': false,
          'status': 'recoveryRequired',
          'reason': 'journalCleanupFailed',
          'failures': <String>['journal'],
          'recoveryRequired': true,
          'remainingKeys': <String>[_lsKey, _aiKey, _undoKey, _prefsKey]
            ..sort(),
        });
      },
    );

    test('S6 入口 prior journal 存在 → **恢复优先**（本次清空被消费掉）', () async {
      final store = _seedDisk();
      final mainValue = store.disk[_lsKey];
      await store.remove(_lsKey);
      store.seed(_undoKey, _journalJson(mainValue as String));
      // ⚠️ **不装载**：`load()` 会先做启动恢复把 journal 消费掉 →
      //   这里要测的是「用户点清空时才发现有 prior journal」的路径（与 JS 同款）。
      final queue = SerialWriteQueue();
      final fresh = StorageService(
        rawStore: store,
        todoStore: TodoStore(rawStore: store, queue: queue),
        queue: queue,
      );

      final r = await fresh.clearAll();
      expect(_shape(r, store), <String, dynamic>{
        'ok': false,
        'mainDeleted': false,
        'status': 'failed',
        'reason': 'restored',
        'failures': <String>[],
        'recoveryRequired': false,
        'remainingKeys': <String>[_lsKey, _prefsKey],
      });
    });

    test('S7 冷启动恢复 → journal 被消费 + 数据被还原（Android 特有触发时机）', () async {
      final store = _seedDisk();
      final mainValue = store.disk[_lsKey];
      await store.remove(_lsKey);
      store.seed(_undoKey, _journalJson(mainValue as String));
      final queue = SerialWriteQueue();
      final service = StorageService(
        rawStore: store,
        todoStore: TodoStore(rawStore: store, queue: queue),
        queue: queue,
      );

      final state = await service.load();
      expect(state.state, 'ok', reason: '还原后重读盘 → 正常');
      expect(store.has(_lsKey), isTrue, reason: '数据被还原');
      expect(store.has(_undoKey), isFalse, reason: 'journal 被消费');
      expect((getDB()!['items']! as List<dynamic>).length, 1);
    });
  });
}
