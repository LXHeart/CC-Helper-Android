// ============================================================================
// test/data_center/data_center_refresh_test.dart —— 数据中心**读侧刷新**（D-B7-02）
// ----------------------------------------------------------------------------
// 依据：docs/testing/defects/D-B7-02-datacenter-stale-counts.md
//       （数据中心进程内清空后计数陈旧；冷重启后归零如实 → 纯 UI 刷新缺陷）
//       + requirements/aux-ui.md §7 AUX-AC-06 / AUX-AC-10 / AUX-AC-14
//
// 【覆盖 · 共 16 条】
//   R1  **容器级**：先读计数（建立缓存）→ 清空账目 → 再读 = 账目 0 / 其余三域原值；
//   R2  **容器级**：清空全部 → 四域全零（不重启应用）；
//   R4  **分域刷新**：清账目 → **只有账目域重算**（其余三域不重读）；
//   R6  **失败路径**：清空写失败 → 数值**保持原值** + **重算次数不变**（不误刷）；
//   R6b **取消路径**：强确认弹窗取消 → 数值保持原值（取消 = 什么都没做）；
//   R7  **页面级 ×2**：数据中心页读一次 → 退出 → 清空 → 再进入 → 显示 0/空态；
//   R8  **同类陈旧路径**：对话新增一条业务数据 → 数据中心计数反映新值；
//   R9  **AUX-AC-10 不回退 ×2**：坏档仍显示「读取失败」（不因刷新机制变假空态）；
//   R5  **普通写入回归**：新增一条账目 → 计数/列表增加（不只对清空生效）；
//   R10 **分域刷新**：清空**物品** → 物品域计数/列表归零（含**列表陈旧性**）
//        + 账目/待办/体重三域**重算次数 = 0**；
//   R11 **分域刷新**：清除**已完成待办** → 待办域刷新（已完成清空、进行中保留）
//        + 其余三域**重算次数 = 0**；
//   R12 **分域刷新**：清空**体重** → 体重域计数/列表刷新 + **显示单位提供者**
//        **值级**读到新单位（kg→jin，不靠监听器计数 → **不是假绿**）
//        + 其余三域**重算次数 = 0**；
//   R13 **AUX-AC-10 模块级分支**：体重集合结构损坏 → 体重域 failed、其余三域正常；
//   R14 **items 结构损坏**：**整档判损坏** → 顶层「数据中心读取失败」（非单域坏）。
//
// ⚠️ **没有 R3**（早期组名沿用，**从来不是独立用例**）——R1 用例内部已含
//   「其余三域原值」的模块隔离断言；见 DELIVERY-data-b8.md §十.4（P3-3 更正）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/data_center_page.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/data_center_widgets.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/settings/data_ops.dart';
import 'package:cc_helper_app/settings/key_store.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/storage/backup.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

/// 构造一个**内存后端**的存储会话（不碰真实文件）。
Future<StorageSession> _buildSession(FakeRawStore store) async {
  final queue = SerialWriteQueue();
  final service = StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
  final session = StorageSession(service);
  await session.load();
  return session;
}

/// 造一条账目（L1 信封字段）。
Map<String, dynamic> _ledgerEntry(int index, String dateKey) =>
    <String, dynamic>{
      'id': 'led_$index',
      'type': 'out',
      'amountFen': 1000 + index,
      'categoryId': 'food',
      'date': dateKey,
      'note': '第$index笔',
      'source': 'manual',
      'edited': false,
      'createdAt': index,
    };

/// 造一件物品（L1 信封字段）。
Map<String, dynamic> _expiryItem(int index) => <String, dynamic>{
  'id': 'it_$index',
  'name': '牛奶$index',
  'cat': 'dairy',
  'prod': '2026-11-01',
  'shelfVal': 30,
  'shelfUnit': 'd',
  'openDate': '',
  'openVal': '',
  'openUnit': 'm',
  'directExpiry': '',
  'note': '',
  'demo': false,
  'createdAt': 0,
};

/// 造一条体重记录（L1 信封字段）。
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

/// 主信封（**字段照搬 C-1**）。
Map<String, dynamic> _mainEnvelope({
  List<Map<String, dynamic>> ledger = const <Map<String, dynamic>>[],
  List<Map<String, dynamic>> items = const <Map<String, dynamic>>[],
  List<Map<String, dynamic>> weights = const <Map<String, dynamic>>[],
}) => <String, dynamic>{
  'schemaVersion': 5,
  'threshold': 7,
  'notify': true,
  'dnd': false,
  'analytics': true,
  'continuousMode': true,
  'categories': <dynamic>[],
  'items': items,
  'weights': weights,
  'ledgerEntries': ledger,
  'weightSettings': <String, dynamic>{'unit': 'kg'},
  'deviceId': 'd-test0001',
  'lastCategory': null,
  'lastShelfByCat': <String, dynamic>{},
};

/// 一份**四模块都有数据**的盘面（账目 3 / 物品 2 / 体重 1 / 待办 2）。
///
/// [doneTodos] = 额外塞几条**已完成**待办（默认 0 → 既有用例的计数不受影响）。
FakeRawStore _seededStore({int doneTodos = 0}) {
  final store = FakeRawStore();
  final today = coreToday();
  final dateKey =
      '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(4, '0')}-01';
  store.seed(
    StorageKeys.main,
    jsonEncode(
      _mainEnvelope(
        ledger: <Map<String, dynamic>>[
          for (var i = 1; i <= 3; i++) _ledgerEntry(i, dateKey),
        ],
        items: <Map<String, dynamic>>[_expiryItem(1), _expiryItem(2)],
        weights: <Map<String, dynamic>>[_weight('w1', '2026-08-08', 65000)],
      ),
    ),
  );
  store.seed(
    StorageKeys.todo,
    jsonEncode(<String, dynamic>{
      'version': 1,
      'tasks': <dynamic>[
        <String, dynamic>{
          'id': 't1',
          'title': '买菜',
          'dueISO': dateKey,
          'done': false,
          'createdAt': 0,
        },
        <String, dynamic>{
          'id': 't2',
          'title': '倒垃圾',
          'dueISO': dateKey,
          'done': false,
          'createdAt': 0,
        },
        // ⚠️ **已完成**待办（`done: true` → 模块级清空只清这些）。
        for (var i = 1; i <= doneTodos; i++)
          <String, dynamic>{
            'id': 'td$i',
            'title': '已完成$i',
            'dueISO': dateKey,
            'done': true,
            'doneAt': 1,
            'createdAt': 0,
          },
      ],
      'updatedAt': 0,
    }),
  );
  return store;
}

/// 等异步读取落定（**provider 的 future 不会自动排新帧** → 手动泵几帧）。
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    // ⚠️ `core.getDB()` 是**模块级状态** → 每个用例重置（与既有夹具同纪律）。
    setDB(null);
  });

  group('R1/R2 容器级 · 清空后计数即时归零（D-B7-02）', () {
    test('R1 · 先读计数（建缓存）→ 清空账目 → 再读 = 账目 0 / 其余三域原值', () async {
      final store = _seededStore();
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);

      // ① **先读**（建立缓存 —— 这正是陈旧的必要前提）。
      final before = await container.read(dataCenterCountsProvider.future);
      expect(before.value!.ledger.count, 3);
      expect(before.value!.expiry.count, 2);
      expect(before.value!.todo.count, 2);
      expect(before.value!.weight.count, 1);

      // ② 模块级清空账目（**只清自己那一个域**；AUX-AC-14）。
      final ops = DataOps(
        session: session,
        keyStore: FileKeyStore(
          rawStore: store,
          secureStore: FakeSecureSecretStore(),
        ),
      );
      final outcome = await ops.clearModule(ModuleKey.ledger);
      expect(outcome.ok, isTrue);

      // ③ **不重启应用**再读 → 账目归零，其余三域原值。
      final after = await container.read(dataCenterCountsProvider.future);
      expect(
        after.value!.ledger.count,
        0,
        reason: '清空后账目计数 = 0（D-B7-02 根因修复点）',
      );
      expect(after.value!.expiry.count, 2, reason: '其余域不受影响（AUX-AC-14）');
      expect(after.value!.todo.count, 2);
      expect(after.value!.weight.count, 1);

      // 列表侧同样归零（列表与计数同域）。
      final list = await container.read(ledgerListProvider.future);
      expect(list.value!.records, isEmpty, reason: '账目列表也归零');
    });

    test('R2 · 清空全部 → 四域全零（不重启应用）', () async {
      final store = _seededStore();
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);

      final before = await container.read(dataCenterCountsProvider.future);
      expect(before.value!.ledger.count, 3);
      expect(before.value!.expiry.count, 2);
      expect(before.value!.todo.count, 2);
      expect(before.value!.weight.count, 1);

      final ops = DataOps(
        session: session,
        keyStore: FileKeyStore(
          rawStore: store,
          secureStore: FakeSecureSecretStore(),
        ),
      );
      final outcome = await ops.clearAll();
      expect(outcome.ok, isTrue);

      final after = await container.read(dataCenterCountsProvider.future);
      expect(after.value!.ledger.count, 0);
      expect(after.value!.expiry.count, 0);
      expect(after.value!.todo.count, 0);
      expect(after.value!.weight.count, 0);
    });
  });

  group('R4 分域刷新 · 清一个模块只重算那一个域', () {
    test('清账目 → 只有账目域的计数 Provider 重算（其余三域不重读）', () async {
      final store = _seededStore();
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);

      // 先把四个域的计数都读出来（建立缓存）。
      await container.read(dataCenterCountsProvider.future);

      // 订阅四个域的计数 Provider（**统计重算次数**）。
      var expiryRecomputes = 0;
      var ledgerRecomputes = 0;
      var todoRecomputes = 0;
      var weightRecomputes = 0;
      container.listen(expiryCountProvider, (Object? previous, Object? next) {
        expiryRecomputes++;
      });
      container.listen(ledgerCountProvider, (Object? previous, Object? next) {
        ledgerRecomputes++;
      });
      container.listen(todoCountProvider, (Object? previous, Object? next) {
        todoRecomputes++;
      });
      container.listen(weightCountProvider, (Object? previous, Object? next) {
        weightRecomputes++;
      });
      await container.read(dataCenterCountsProvider.future);
      final ledgerBefore = ledgerRecomputes;

      // 清账目。
      final ops = DataOps(
        session: session,
        keyStore: FileKeyStore(
          rawStore: store,
          secureStore: FakeSecureSecretStore(),
        ),
      );
      await ops.clearModule(ModuleKey.ledger);
      await container.read(dataCenterCountsProvider.future);

      expect(
        ledgerRecomputes,
        greaterThan(ledgerBefore),
        reason: '账目域**必须**重算（否则就是陈旧计数）',
      );
      expect(expiryRecomputes, 0, reason: '物品域不该被重算（**分域刷新**）');
      expect(todoRecomputes, 0, reason: '待办域不该被重算（**分域刷新**）');
      expect(weightRecomputes, 0, reason: '体重域不该被重算（**分域刷新**）');
    });
  });

  group('R10/R11/R12 分域刷新 · 另外三个模块清空口（审查回传 P2-1）', () {
    /// 订阅四个域的计数 Provider（**统计重算次数**；R4 同款手法）。
    List<int> watchRecomputes(ProviderContainer container) {
      final counts = <int>[0, 0, 0, 0];
      container.listen(expiryCountProvider, (Object? previous, Object? next) {
        counts[0]++;
      });
      container.listen(ledgerCountProvider, (Object? previous, Object? next) {
        counts[1]++;
      });
      container.listen(todoCountProvider, (Object? previous, Object? next) {
        counts[2]++;
      });
      container.listen(weightCountProvider, (Object? previous, Object? next) {
        counts[3]++;
      });
      return counts;
    }

    test('R10 · 清空物品（items）→ 物品域归零；账目/待办/体重三域重算次数=0', () async {
      final store = _seededStore();
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);

      // 先读（建缓存）+ 订阅重算计数。
      final before = await container.read(dataCenterCountsProvider.future);
      expect(before.value!.expiry.count, 2);
      expect(before.value!.ledger.count, 3);
      expect(before.value!.todo.count, 2);
      expect(before.value!.weight.count, 1);
      // ⚠️ **列表侧也要先建缓存**（否则「清空后列表为空」只是**首读为空**，
      //   钉不住「列表陈旧」——复核残余 P3）。
      final itemsBefore = await container.read(expiryListProvider.future);
      expect(itemsBefore.value!.records.length, 2, reason: '清空前物品列表 = 2 条');
      final recomputes = watchRecomputes(container);
      await container.read(dataCenterCountsProvider.future);
      final base = List<int>.of(recomputes);

      // 清空**物品**（`ModuleKey.items` → storage 的 `items` 列表）。
      final ops = DataOps(
        session: session,
        keyStore: FileKeyStore(
          rawStore: store,
          secureStore: FakeSecureSecretStore(),
        ),
      );
      final outcome = await ops.clearModule(ModuleKey.items);
      expect(outcome.ok, isTrue);

      final after = await container.read(dataCenterCountsProvider.future);
      expect(after.value!.expiry.count, 0, reason: '物品域计数归零');
      // ⚠️ **列表侧**：缓存里原本有 2 条 → 清空后必须**读到空**（不是陈旧的 2 条）。
      final items = await container.read(expiryListProvider.future);
      expect(
        items.value!.records,
        isEmpty,
        reason: '物品列表**陈旧性**也被钉住（清空前建过缓存 → 清空后读到空）',
      );

      // ⚠️ **其余三域：值不变 + 重算次数 = 0**（分域刷新）。
      expect(after.value!.ledger.count, 3, reason: '账目域不受影响');
      expect(after.value!.todo.count, 2);
      expect(after.value!.weight.count, 1);
      expect(recomputes[1] - base[1], 0, reason: '账目域**不重算**');
      expect(recomputes[2] - base[2], 0, reason: '待办域**不重算**');
      expect(recomputes[3] - base[3], 0, reason: '体重域**不重算**');
      expect(recomputes[0] - base[0], greaterThan(0), reason: '物品域**必须重算**');
    });

    test('R11 · 清除已完成待办 → 待办域刷新；其余三域不重算', () async {
      // 盘面：2 条进行中 + 1 条已完成。
      final store = _seededStore(doneTodos: 1);
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);

      final before = await container.read(dataCenterCountsProvider.future);
      expect(before.value!.todo.count, 3, reason: '清空前待办 3 条（2 进行中 + 1 已完成）');
      // ⚠️ **列表侧先建缓存**（钉「列表陈旧性」，复核残余 P3）。
      final todosBefore = await container.read(todoListProvider.future);
      expect(todosBefore.value!.length, 3, reason: '清空前待办列表 = 3 条');
      final recomputes = watchRecomputes(container);
      await container.read(dataCenterCountsProvider.future);
      final base = List<int>.of(recomputes);

      // 清除**已完成**待办（`ModuleKey.completedTodos`）。
      final ops = DataOps(
        session: session,
        keyStore: FileKeyStore(
          rawStore: store,
          secureStore: FakeSecureSecretStore(),
        ),
      );
      final outcome = await ops.clearModule(ModuleKey.completedTodos);
      expect(outcome.ok, isTrue);
      expect(outcome.removed, 1, reason: '如实上报清掉 1 条');

      final after = await container.read(dataCenterCountsProvider.future);
      expect(after.value!.todo.count, 2, reason: '待办域刷新：只剩 2 条进行中');
      final todos = await container.read(todoListProvider.future);
      expect(todos.value!.length, 2, reason: '列表同步（进行中保留、已完成清空）');
      expect(
        todos.value!.every((TodoRecord t) => t.completedAt == null),
        isTrue,
        reason: '**已完成已清空、进行中保留**',
      );

      // ⚠️ **其余三域：值不变 + 重算次数 = 0**。
      expect(after.value!.expiry.count, 2);
      expect(after.value!.ledger.count, 3);
      expect(after.value!.weight.count, 1);
      expect(recomputes[0] - base[0], 0, reason: '物品域**不重算**');
      expect(recomputes[1] - base[1], 0, reason: '账目域**不重算**');
      expect(recomputes[3] - base[3], 0, reason: '体重域**不重算**');
      expect(recomputes[2] - base[2], greaterThan(0), reason: '待办域**必须重算**');
    });

    test('R12 · 清空体重（weights）→ 体重域刷新（含显示单位提供者）；其余三域不重算', () async {
      final store = _seededStore();
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);

      final before = await container.read(dataCenterCountsProvider.future);
      expect(before.value!.weight.count, 1);

      // ⚠️ **先读显示单位（让它落定）→ 再订阅**：否则监听器捕获的是
      //   **provider 初始落定**（复核指出的假绿）→ 断言恒绿、探针摘掉
      //   `ref.watch(weightRevisionProvider)` 也不红。
      final unitBefore = await container.read(weightDisplayUnitProvider.future);
      expect(unitBefore.value, 'kg', reason: '初始显示单位 = kg');

      final recomputes = watchRecomputes(container);
      var unitRecomputes = 0;
      container.listen(weightDisplayUnitProvider, (
        Object? previous,
        Object? next,
      ) {
        unitRecomputes++;
      });
      // ⚠️ **让订阅后的初始落定先走完**（`await` 让出事件循环）→ 基线才准。
      await container.read(dataCenterCountsProvider.future);
      await Future<void>.delayed(Duration.zero);
      final base = List<int>.of(recomputes);
      final unitBase = unitRecomputes;

      // 清空**体重记录**（`ModuleKey.weights`）。
      final ops = DataOps(
        session: session,
        keyStore: FileKeyStore(
          rawStore: store,
          secureStore: FakeSecureSecretStore(),
        ),
      );
      final outcome = await ops.clearModule(ModuleKey.weights);
      expect(outcome.ok, isTrue);

      final after = await container.read(dataCenterCountsProvider.future);
      expect(after.value!.weight.count, 0, reason: '体重域计数归零');
      final weights = await container.read(weightListProvider.future);
      expect(weights.value!.entries, isEmpty, reason: '体重列表也归零');

      // ⚠️ **其余三域：值不变 + 重算次数 = 0**。
      expect(after.value!.expiry.count, 2);
      expect(after.value!.ledger.count, 3);
      expect(after.value!.todo.count, 2);
      expect(recomputes[0] - base[0], 0, reason: '物品域**不重算**');
      expect(recomputes[1] - base[1], 0, reason: '账目域**不重算**');
      expect(recomputes[2] - base[2], 0, reason: '待办域**不重算**');
      expect(recomputes[3] - base[3], greaterThan(0), reason: '体重域**必须重算**');

      // ⚠️ **值级证据（不依赖监听器）**：体重域变了（这里改**显示单位**本身）
      //   → 显示单位提供者必须**读到新值**；若它没跟着刷新 → 读到陈旧的
      //   'kg' → 断言红（这才是「不假绿」的判据）。
      final changed = await session.service.commit(() async {
        final db = getDB();
        if (db == null) return false;
        final settings = db['weightSettings'];
        if (settings is Map) settings['unit'] = 'jin';
        return session.service.save(db, quiet: true);
      });
      expect(changed, isTrue, reason: '改显示单位的写要成功');
      final unitAfter = await container.read(weightDisplayUnitProvider.future);
      expect(unitAfter.value, 'jin', reason: '体重域变了 → 显示单位提供者**读到新值**（值级证据）');
      expect(
        unitRecomputes - unitBase,
        greaterThan(0),
        reason: '显示单位提供者**确实重算过**（重算次数证据）',
      );
    });
  });

  group('R13/R14 AUX-AC-10 模块级分支 · 一域坏、其余域正常（审查回传 P3-2）', () {
    test('R13 · 体重集合结构损坏 → 体重域计数 failed，其余三域正常', () async {
      // ⚠️ `weights` 不是数组 → storage 层记**模块级错误**（`invalidCollection`）
      //   → **该域读不出来**，其余域照常（AUX-AC-10「其他域正常」）。
      final store = FakeRawStore();
      final today = coreToday();
      final dateKey =
          '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(4, '0')}-01';
      final envelope = _mainEnvelope(
        ledger: <Map<String, dynamic>>[_ledgerEntry(1, dateKey)],
        items: <Map<String, dynamic>>[_expiryItem(1)],
      );
      envelope['weights'] = '这不是数组';
      store.seed(StorageKeys.main, jsonEncode(envelope));
      final session = await _buildSession(store);
      expect(
        session.service.moduleErrors.containsKey('weights'),
        isTrue,
        reason: '模块级错误已登记（前置事实）',
      );

      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);

      final read = await container.read(dataCenterCountsProvider.future);
      expect(read.failed, isFalse, reason: '**不是整档坏** → 顶层不报失败');
      expect(
        read.value!.weight.failed,
        isTrue,
        reason: '体重域 = 读取失败（count 为 null）',
      );
      expect(read.value!.weight.count, isNull, reason: '读不出来**不造数**');
      // 其余三域正常。
      expect(read.value!.expiry.failed, isFalse);
      expect(read.value!.expiry.count, 1);
      expect(read.value!.ledger.failed, isFalse);
      expect(read.value!.ledger.count, 1);
      expect(read.value!.todo.failed, isFalse);
    });

    test('R14 · 物品集合结构损坏 → **整档判损坏**（不是单域坏）：顶层报读取失败', () async {
      // ⚠️ **事实澄清**：`items` 不是数组 → storage 层判**整档损坏**
      //   （`structurallyBad`）→ **不是**模块级错误 → 顶层「数据中心读取失败」
      //   → **不伪装空库**（AUX-AC-10）。`moduleErrors['items']` 在真实读盘
      //   路径上**不可达**（模块级错误只登记 `weights` / `ledgerEntries`）。
      final store = FakeRawStore();
      final envelope = _mainEnvelope();
      envelope['items'] = '这不是数组';
      store.seed(StorageKeys.main, jsonEncode(envelope));
      final session = await _buildSession(store);
      expect(session.service.readState, 'corrupted', reason: '前置事实：整档损坏');
      expect(
        session.service.moduleErrors.containsKey('items'),
        isFalse,
        reason: '`items` 坏 = 整档坏，**不是**模块级错误',
      );

      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);

      final read = await container.read(dataCenterCountsProvider.future);
      expect(read.failed, isTrue, reason: '整档坏 → 顶层如实报失败');
      expect(read.error, '数据中心读取失败');
    });
  });

  group('R5 普通写入路径回归（不只对清空生效）', () {
    test('新增一条账目 → 计数增加、列表出现新记录', () async {
      final store = _seededStore();
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);

      final before = await container.read(dataCenterCountsProvider.future);
      expect(before.value!.ledger.count, 3);

      // 走**对话里的同一条落库通道**（工具层仓储 → `StorageService.commit`）。
      final repo = PersistedLedgerRepository(session: session);
      await repo.add(
        const LedgerRecord(
          id: 'led_new',
          amountCents: 1234,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: '2026-11-01',
          note: '新增的一笔',
          source: RecordSource.manual,
        ),
      );

      final after = await container.read(dataCenterCountsProvider.future);
      expect(after.value!.ledger.count, 4, reason: '新增后计数 +1（读侧跟着变）');
      final list = await container.read(ledgerListProvider.future);
      expect(list.value!.records.length, 4);
    });
  });

  group('R6 失败路径 · 数值保持原值', () {
    test('清空写失败 → 计数保持原值（不误刷成空态 / 失败态）', () async {
      final store = _seededStore();
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);

      final before = await container.read(dataCenterCountsProvider.future);
      expect(before.value!.ledger.count, 3);

      // ⚠️ 让主键写不进去 → 清空**失败**（回滚 → 数据原样保留）。
      store.failWriteKeys.add(StorageKeys.main);

      // 订阅四个域的计数 Provider（**统计重算次数** → 断言「没有误刷新」）。
      var recomputes = 0;
      container.listen(ledgerCountProvider, (Object? previous, Object? next) {
        recomputes++;
      });
      container.listen(expiryCountProvider, (Object? previous, Object? next) {
        recomputes++;
      });
      container.listen(todoCountProvider, (Object? previous, Object? next) {
        recomputes++;
      });
      container.listen(weightCountProvider, (Object? previous, Object? next) {
        recomputes++;
      });
      await container.read(dataCenterCountsProvider.future);
      final before2 = recomputes;

      final ops = DataOps(
        session: session,
        keyStore: FileKeyStore(
          rawStore: store,
          secureStore: FakeSecureSecretStore(),
        ),
      );
      final outcome = await ops.clearModule(ModuleKey.ledger);
      expect(outcome.ok, isFalse, reason: '写失败 → 如实报失败');

      final after = await container.read(dataCenterCountsProvider.future);
      expect(after.value!.ledger.count, 3, reason: '失败 → **数值保持原值**');
      expect(after.value!.expiry.count, 2);
      expect(recomputes, before2, reason: '失败 → **不得误刷新**（不发变更信号）');
    });
  });

  group('R6b 取消路径 · 数值保持原值', () {
    testWidgets('清空 → 强确认弹窗里取消 → 数据中心数值不变', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(session),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (BuildContext context) => Scaffold(
                body: Column(
                  children: <Widget>[
                    ElevatedButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (BuildContext context) =>
                              const DataCenterPage(),
                        ),
                      ),
                      child: const Text('进数据中心'),
                    ),
                    ElevatedButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (BuildContext context) =>
                              const SettingsPage(),
                        ),
                      ),
                      child: const Text('进设置'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // ① 先看数据中心（账目 3 条）。
      await tester.tap(find.text('进数据中心'));
      await _settle(tester);
      expect(find.text('3'), findsOneWidget, reason: '清空前账目计数 = 3');
      await tester.pageBack();
      await _settle(tester);

      // ② 进设置 → 点「清空账目」→ **取消**（AUX-AC-14 取消则全保留）。
      await tester.tap(find.text('进设置'));
      await _settle(tester);
      // 设置组增多后，行可能尚未构建或已构建但在屏幕外。滚到可点击再操作。
      final clearLedger = find.text('清空记账');
      await tester.scrollUntilVisible(
        clearLedger,
        200,
        scrollable: find.descendant(
          of: find.byType(SettingsPage),
          matching: find.byType(Scrollable),
        ).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(clearLedger);
      await tester.pumpAndSettle();
      expect(find.text('要清空记账吗？'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await _settle(tester);
      await tester.pageBack();
      await _settle(tester);

      // ③ 回数据中心 → 数值**原样**（取消 = 什么都没做）。
      await tester.tap(find.text('进数据中心'));
      await _settle(tester);
      expect(find.text('3'), findsOneWidget, reason: '取消 → 数值保持原值');
    });
  });

  group('R7 页面级 · 退出 → 清空 → 再进入显示 0/空态', () {
    testWidgets('数据中心页读一次 → 退出 → 清空账目 → 再进入 → 账目 0', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      final ops = DataOps(
        session: session,
        keyStore: FileKeyStore(
          rawStore: store,
          secureStore: FakeSecureSecretStore(),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(session),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (BuildContext context) => Scaffold(
                body: Column(
                  children: <Widget>[
                    ElevatedButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (BuildContext context) =>
                              const DataCenterPage(),
                        ),
                      ),
                      child: const Text('进数据中心'),
                    ),
                    ElevatedButton(
                      onPressed: () async {
                        await ops.clearModule(ModuleKey.ledger);
                      },
                      child: const Text('清账目'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // ① 进数据中心 → 看到账目 3 条。
      await tester.tap(find.text('进数据中心'));
      await _settle(tester);
      expect(find.text('3'), findsOneWidget, reason: '账目计数 = 3');

      // ② 退出（回到首页）。
      await tester.pageBack();
      await _settle(tester);
      expect(find.text('进数据中心'), findsOneWidget);

      // ③ 清空账目。
      await tester.tap(find.text('清账目'));
      await _settle(tester);

      // ④ 再进数据中心 → **账目 0**（不再显示清空前的 3）。
      await tester.tap(find.text('进数据中心'));
      await _settle(tester);
      expect(find.text('3'), findsNothing, reason: '清空前的计数不该还在（D-B7-02）');
      // ⚠️ 批 9 · AD-019 六入口，P1-4 七入口：账目 0 + 笔记 0 + 习惯 0 + 睡眠 0 → **四个**「0」
      //   （盘面没种笔记 / 习惯 / 睡眠数据；八模块计数都是真实条数）。
      //   ⚠️ P1-1：日程 0 加入 → **五个**「0」。
      expect(find.text('0'), findsNWidgets(5), reason: '账目 / 笔记 / 习惯 / 日程 / 睡眠 计数 = 0');
      // ⚠️ 物品 = 2、待办 = 2 → **两个**「2」（其余域不受影响）。
      expect(
        find.text('2'),
        findsNWidgets(2),
        reason: '物品 / 待办计数仍是 2（其余域不受影响）',
      );
    });

    testWidgets('模块列表页同样归零（列表不是陈旧的）', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      final ops = DataOps(
        session: session,
        keyStore: FileKeyStore(
          rawStore: store,
          secureStore: FakeSecureSecretStore(),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(session),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (BuildContext context) => Scaffold(
                body: Column(
                  children: <Widget>[
                    ElevatedButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (BuildContext context) =>
                              const ModuleListPage(
                                module: DataCenterModule.ledger,
                              ),
                        ),
                      ),
                      child: const Text('进账目列表'),
                    ),
                    ElevatedButton(
                      onPressed: () async {
                        await ops.clearModule(ModuleKey.ledger);
                      },
                      child: const Text('清账目'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('进账目列表'));
      await _settle(tester);
      // ⚠️ **P1-3**：记账页顶部多了「预算与订阅」卡片 → 列表行被顶出可视区
      //   （ListView 懒建 → 尾部行未进树）→ 先滚到位再断言（与既有详情
      //   测试同口径：`scrollUntilVisible` + `data-center-list` 滚动体）。
      final listScroll = find.descendant(
        of: find.byKey(const Key('data-center-list')),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('第1笔'),
        200,
        scrollable: listScroll,
      );
      // ⚠️ 方向 C 把 note 并进副行 → 用精确标题匹配，避免副行双命中。
      expect(find.text('第1笔'), findsOneWidget, reason: '清空前能看到账目');

      await tester.pageBack();
      await _settle(tester);

      await tester.tap(find.text('清账目'));
      await _settle(tester);

      await tester.tap(find.text('进账目列表'));
      await _settle(tester);
      expect(find.text('第1笔'), findsNothing, reason: '列表不再显示清空前的记录');
      expect(find.text('还没有记账'), findsOneWidget, reason: '空态如实');
    });
  });

  group('R8 同类陈旧路径 · 对话新增业务数据后数据中心反映新值', () {
    test('读完数据中心 → 新增一条待办 → 再读 → 待办计数 +1', () async {
      final store = _seededStore();
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);

      final before = await container.read(dataCenterCountsProvider.future);
      expect(before.value!.todo.count, 2);

      // 走**对话里的同一条落库通道**（待办仓储 → 待办独立键）。
      final repo = PersistedTodoRepository(session: session);
      await repo.add(
        const TodoRecord(
          id: 't3',
          title: '新增待办',
          dueDate: '2026-11-01',
          completedAt: null,
          repeat: null,
        ),
      );

      final after = await container.read(dataCenterCountsProvider.future);
      expect(after.value!.todo.count, 3, reason: '新增后待办计数 +1（同根因路径也修好）');
    });
  });

  group('R9 AUX-AC-10 不回退 · 坏档仍显示「读取失败」', () {
    test('坏档 → 计数 Provider 报失败（不因刷新机制变假空态）', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys.main, '{ 这不是合法 JSON');
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);

      final read = await container.read(dataCenterCountsProvider.future);
      expect(read.failed, isTrue, reason: '坏档 → 如实报读取失败（不伪装空库）');
      expect(read.error, '数据中心读取失败');
    });

    testWidgets('坏档 → 数据中心页显示失败卡（不是空态）', (tester) async {
      final store = FakeRawStore();
      store.seed(StorageKeys.main, '{ 这不是合法 JSON');
      final session = await _buildSession(store);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(session),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
          ],
          child: const MaterialApp(home: DataCenterPage()),
        ),
      );
      await _settle(tester);

      expect(find.byType(DataCenterErrorState), findsOneWidget);
      expect(find.text('数据中心读取失败'), findsOneWidget);
    });
  });
}
