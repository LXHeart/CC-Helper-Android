// ============================================================================
// test/storage/data_clear_module_test.dart —— 批 7 · C `clearModule` **下沉 storage 层**
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-24-batch7/DISPATCH-data.md §二.C
//       + requirements/aux-ui.md §7 AUX-AC-14（模块级只清自己域 · 设置页无
//         「清空对话历史」入口）+ development-plan.md §3 C-8
//         （`DataClear.clearModule(ModuleKey)`；模块级清空**不写** clearAll 的 journal）
//
// 【覆盖】
//   M1 逐模块隔离：物品 / 体重 / 账目 / 已完成待办 —— **只清自己那一个域**；
//      密钥、对话键、其余模块、待办未完成项**全部不受影响**；
//   M2 模块级清空**不写** clearAll 的 journal（JS 无模块级 journal）；
//   M3 失败 → **原样保留** + 如实报错（不假报成功）；
//   M4 **取消 = 什么都不做**（强确认在前；清空前不动任何数据）；
//   M5 设置层调的是 **storage 层**（`DataOps.clearModule` → storage 事务）；
//   M6 **PA-2A 步骤 4（P1-A）**：每日规划草稿键的清空归属 —— 模块级清空（全部
//      9 个 `ModuleKey`）**不碰**草稿键；只有**清空全部**删它；草稿不进导出备份。
//
// 【夹具】沿用 `test/support/fake_raw_store.dart` 的 `FakeRawStore`。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/date_utils.dart' show todayIso;
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/data_ops.dart';
import 'package:cc_helper_app/settings/key_store.dart';
import 'package:cc_helper_app/storage/backup.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

const String _mainKey = 'shelf-life-manager-v1';
const String _prefsKey = 'shelf-life-manager-v1_prefs';
const String _todoKey = 'shelf-life-manager-v1_todo';
const String _chatKey = 'shelf-life-manager-v1_chat';
const String _clearUndoKey = 'shelf-life-manager-v1_clear_undo';
const String _aiKey = 'shelf-life-manager-v1_aikey';
const String _dailyPlanKey = 'shelf-life-manager-v1_daily_plan';

/// 只进草稿、不该出现在别处的标题（导出用例拿它当探针；待办夹具里的标题不重复）。
const String _draftProbeTitle = '草稿探针标题不进备份';

/// 一份合法的草稿信封落盘文本（**测试自建**，不经 `DailyPlanDraft.toMap`）。
///
/// ⚠️ dateKey 必须是**今天**：`StorageService.load()` 会顺手清掉非今日草稿
///   （PA-2A 评审 C7），写死日期会让用例在次日变成「启动时就被清掉」。
String _draftEnvelope() => jsonEncode(<String, dynamic>{
  'version': 2,
  'dateKey': todayIso(),
  'updatedAt': 1700000000000,
  'recommended': <dynamic>[
    <String, dynamic>{'id': 'draft-probe-1', 'title': _draftProbeTitle},
  ],
  'selected': null,
  'eveningCompleted': null,
  'eveningDueToday': null,
});

/// 主信封（**四模块都有数据**）。
Map<String, dynamic> _envelope() {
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
        'categoryId': 'c1',
        'createdAt': 0,
        'expiresAt': 0,
        'status': 'fresh',
      },
    ],
    'weights': <dynamic>[
      <String, dynamic>{
        'id': 'w1',
        'weightG': 65000,
        'unit': 'kg',
        'date': '2026-08-08',
        'note': '',
        'source': 'manual',
        'edited': false,
        'createdAt': 0,
      },
    ],
    'ledgerEntries': <dynamic>[
      <String, dynamic>{
        'id': 'l1',
        'amountFen': 3500,
        'type': 'expense',
        'categoryId': 'food',
        'date': '2026-08-08',
        'note': '午餐',
        'source': 'manual',
        'edited': false,
        'createdAt': 0,
      },
    ],
    'weightSettings': <String, dynamic>{'unit': 'kg'},
    'deviceId': 'd-test0001',
    'lastCategory': null,
    'lastShelfByCat': <String, dynamic>{},
  };
}

/// 待办信封（**一条已完成 + 一条未完成**）。
String _todoEnvelope() {
  return jsonEncode(<String, dynamic>{
    'version': 1,
    'updatedAt': 1700000000000,
    'tasks': <dynamic>[
      <String, dynamic>{
        'id': 't1',
        'title': '交周报',
        'dueISO': '2026-11-25',
        'repeat': '',
        'note': '',
        'source': 'manual',
        'done': true,
        'doneAt': 1700000000000,
        'createdAt': '2026-11-22T00:00:00.000Z',
      },
      <String, dynamic>{
        'id': 't2',
        'title': '买米',
        'dueISO': '',
        'repeat': '',
        'note': '',
        'source': 'manual',
        'done': false,
        'doneAt': null,
        'createdAt': '2026-11-22T00:00:00.000Z',
      },
    ],
  });
}

/// 造一份**四模块都有数据**的盘面。
FakeRawStore _seededStore() {
  final store = FakeRawStore();
  store.seed(_mainKey, jsonEncode(_envelope()));
  store.seed(
    _prefsKey,
    jsonEncode(<String, dynamic>{'deviceId': 'd-test0001'}),
  );
  store.seed(_todoKey, _todoEnvelope());
  store.seed(
    _chatKey,
    jsonEncode(<String, dynamic>{
      'version': 1,
      'entries': <dynamic>[],
      'updatedAt': 0,
    }),
  );
  store.seed(_aiKey, 'sk-secret');
  return store;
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

/// 设置层动作通道（**走 storage 层**）。
DataOps _ops(FakeRawStore store, StorageService service) {
  return DataOps(
    session: StorageSession(service),
    keyStore: FileKeyStore(
      rawStore: store,
      secureStore: FakeSecureSecretStore(),
    ),
  );
}

void main() {
  setUp(() {
    setDB(null);
  });

  group('M1 逐模块隔离（只清自己那一个域）', () {
    test('清空物品 → 只空 items；账目 / 体重 / 待办 / 对话 / 密钥都不动', () async {
      final store = _seededStore();
      final service = await _newService(store);

      final outcome = await _ops(store, service).clearModule(ModuleKey.items);
      expect(outcome.ok, isTrue);
      expect(outcome.removed, 1, reason: '如实报条数');

      final db = getDB()!;
      expect((db['items']! as List<dynamic>).length, 0, reason: '物品清空');
      expect((db['ledgerEntries']! as List<dynamic>).length, 1, reason: '账目不动');
      expect((db['weights']! as List<dynamic>).length, 1, reason: '体重不动');
      expect(store.has(_todoKey), isTrue, reason: '待办键不动');
      expect(store.has(_chatKey), isTrue, reason: '对话键不动');
      expect(store.has(_aiKey), isTrue, reason: '**密钥不动**');
      expect(store.has(_prefsKey), isTrue, reason: '偏好影子键不动');
    });

    test('清空体重 → 只空 weights；物品 / 账目 / 待办 / 密钥都不动', () async {
      final store = _seededStore();
      final service = await _newService(store);

      final outcome = await _ops(store, service).clearModule(ModuleKey.weights);
      expect(outcome.ok, isTrue);

      final db = getDB()!;
      expect((db['weights']! as List<dynamic>).length, 0);
      expect((db['items']! as List<dynamic>).length, 1);
      expect((db['ledgerEntries']! as List<dynamic>).length, 1);
      expect(store.has(_aiKey), isTrue);
      expect(store.has(_chatKey), isTrue);
    });

    test('清空账目 → 只空 ledgerEntries；物品 / 体重 / 待办 / 密钥都不动', () async {
      final store = _seededStore();
      final service = await _newService(store);

      final outcome = await _ops(store, service).clearModule(ModuleKey.ledger);
      expect(outcome.ok, isTrue);

      final db = getDB()!;
      expect((db['ledgerEntries']! as List<dynamic>).length, 0);
      expect((db['items']! as List<dynamic>).length, 1);
      expect((db['weights']! as List<dynamic>).length, 1);
      expect(store.has(_aiKey), isTrue);
    });

    test('清除已完成待办 → 只清 done 的；未完成的保留；主信封不动', () async {
      final store = _seededStore();
      final service = await _newService(store);

      final outcome = await _ops(
        store,
        service,
      ).clearModule(ModuleKey.completedTodos);
      expect(outcome.ok, isTrue);
      expect(outcome.removed, 1, reason: '如实报条数（清掉 1 条已完成的）');

      final tasks =
          (jsonDecode(store.disk[_todoKey]! as String)
                  as Map<String, dynamic>)['tasks']!
              as List<dynamic>;
      expect(tasks.length, 1, reason: '只剩未完成的那条');
      expect((tasks.first as Map<String, dynamic>)['id'], 't2');
      final db = getDB()!;
      expect((db['items']! as List<dynamic>).length, 1, reason: '主信封不动');
      expect((db['ledgerEntries']! as List<dynamic>).length, 1);
      expect(store.has(_aiKey), isTrue);
    });
  });

  group('M2 模块级清空不写 clearAll 的 journal', () {
    test('四个模块清完 → 盘上从来没有 journal 键', () async {
      final store = _seededStore();
      final service = await _newService(store);
      final ops = _ops(store, service);

      await ops.clearModule(ModuleKey.items);
      await ops.clearModule(ModuleKey.weights);
      await ops.clearModule(ModuleKey.ledger);
      await ops.clearModule(ModuleKey.completedTodos);

      expect(
        store.has(_clearUndoKey),
        isFalse,
        reason: '**模块级清空不写 journal**（JS 无模块级 journal；作用域 = 单键）',
      );
    });
  });

  group('M3 失败 → 原样保留 + 如实报错', () {
    test('落盘失败 → 清空没成，数据原样（不假报成功）', () async {
      final store = _seededStore();
      final service = await _newService(store);

      // ⚠️ 主键写不进去 → `save` 失败 → 快照回滚 → 数据原样。
      store.failWriteKeys.add(_mainKey);
      final outcome = await _ops(store, service).clearModule(ModuleKey.items);

      expect(outcome.ok, isFalse, reason: '失败不假报成功');
      expect(outcome.reason, isNotNull);
      final db = getDB()!;
      expect(
        (db['items']! as List<dynamic>).length,
        1,
        reason: '**原样保留**（快照回滚）',
      );
    });

    test('待办读不出来 → 不清（不得拿空数组冒充「已清空」）', () async {
      final store = _seededStore();
      store.seed(_todoKey, '{ 这不是合法 JSON');
      final service = await _newService(store);

      final outcome = await _ops(
        store,
        service,
      ).clearModule(ModuleKey.completedTodos);
      expect(outcome.ok, isFalse);
      expect(outcome.reason, contains('读不出来'));
    });
  });

  group('M4 C-8 `DataClear` 契约适配器', () {
    test('`StorageDataClear.clearModule` 与设置层走**同一处**实现', () async {
      final store = _seededStore();
      final service = await _newService(store);

      final clearer = StorageDataClear(service: service);
      final result = await clearer.clearModule(ModuleKey.items);
      expect(result.ok, isTrue);
      expect((getDB()!['items']! as List<dynamic>).length, 0);
      expect((getDB()!['ledgerEntries']! as List<dynamic>).length, 1);
    });

    test('`ModuleKey` 是**唯一**的清空域枚举（没有第二套 `ClearScope`）', () async {
      // ⚠️ 编译期断言：一旦有人再加回 `ClearScope`，这里会立刻红。
      // ⚠️ **批 9（AD-019/AD-020 · 工程设计 §2.6）**：四值 → **六值**
      //   （+ `notes` / `habits`；习惯清空含全部打卡）。
      //   ⚠️ **P1-1**：六值 → **七值**（+ `schedule`）；**P1-4**：七值 → **八值**（+ `sleep`；睡眠清空整键）。
      //   ⚠️ **P1-3**：八值 → **九值**（+ `ledgerBudget`；独立键整键清空，
      //   账目记录本身不动）。名称顺序即契约。
      //   ⚠️ **P1-A（PA-2A）**：仍九值 —— 每日规划草稿**不新增**模块级清空
      //   入口（只随「清空全部」删除，见 M6）。
      expect(ModuleKey.values.length, 9);
      expect(ModuleKey.values.map((ModuleKey m) => m.name).toList(), <String>[
        'ledger',
        'completedTodos',
        'items',
        'weights',
        'notes',
        'habits',
        'schedule',
        'sleep',
        'ledgerBudget',
      ]);
    });
  });

  group('M6 · PA-2A 步骤 4（P1-A）：每日规划草稿键的清空归属', () {
    test('逐模块清空（全部 9 个 ModuleKey）→ 草稿键原样不动', () async {
      final store = _seededStore();
      store.seed(_dailyPlanKey, _draftEnvelope());
      final service = await _newService(store);
      final ops = _ops(store, service);

      for (final module in ModuleKey.values) {
        final outcome = await ops.clearModule(module);
        expect(outcome.ok, isTrue, reason: '${module.name} 清空成功');
      }

      expect(
        store.disk[_dailyPlanKey],
        _draftEnvelope(),
        reason: '**草稿只随「清空全部」删除**；模块级清空不碰它（没有模块入口）',
      );
      expect(
        store.has(_clearUndoKey),
        isFalse,
        reason: '模块级清空仍不写 clearAll 的 journal',
      );
    });

    test('清空全部（设置层入口）→ 草稿键被删', () async {
      final store = _seededStore();
      store.seed(_dailyPlanKey, _draftEnvelope());
      final service = await _newService(store);

      final outcome = await _ops(store, service).clearAll();

      expect(outcome.ok, isTrue);
      expect(
        store.has(_dailyPlanKey),
        isFalse,
        reason: '草稿含当日计划事实 → 清空全部时整键删除（2026-12-11 拍板）',
      );
    });

    test('盘上有草稿 → 设置层导出仍为 21 键且不含 dailyPlan', () async {
      final store = _seededStore();
      store.seed(_dailyPlanKey, _draftEnvelope());
      final service = await _newService(store);

      final export = await _ops(store, service).exportBackup();

      expect(export.ok, isTrue);
      final payload = jsonDecode(export.json!) as Map<String, dynamic>;
      expect(payload.keys.length, 21);
      expect(payload.containsKey('dailyPlan'), isFalse);
      expect(export.json!.contains(_draftProbeTitle), isFalse);
    });
  });
}
