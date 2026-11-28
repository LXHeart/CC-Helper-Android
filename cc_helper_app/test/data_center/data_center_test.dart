// ============================================================================
// test/data_center/data_center_test.dart —— 数据中心的**列表 / 分页 / 三态 /
// 首页六入口 / 详情可写化**
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/batch9-draft/01-analyst-requirements.md §9
//         （六类本地管理；AD-019 修订旧「只读数据中心」；AUX-AC-20/22/32/34）
//       + docs/design/design-spec.md §4.1~§4.4（六入口 / 列表三态 / 详情操作
//         矩阵 / 删除强确认文案=对象名）
//       + docs/android/requirements/aux-ui.md §3（旧 AUX-AC-08/10 保留；
//         ⚠️ 旧 AUX-AC-09「页内无编辑按钮」已被 AD-019 修订，不再成立）
//
// 【覆盖】
//   · **分页**：200+ 条账目可翻页浏览（AUX-AC-08）；翻到底有「已经到底」；
//   · **三态分开表达**：载（骨架）/ 空（空态）/ 败（失败卡，**不伪装空库**）；
//   · **损坏态**（AUX-AC-10）：主信封坏了 → 显示读取失败，**不是空库**；
//   · **首页六入口**（AUX-AC-20 · 批 9 AD-019 扩自四入口）+ 真实计数；
//   · **空态可新增**（AUX-AC-32）：空态有「新增××」入口（修订旧「回对话记一笔」）；
//   · **详情可写**（AD-019 修订旧 AUX-AC-09）：详情有编辑 / 删除；删除走
//     **强确认且文案 = 对象名**（§2.5 / AUX-AC-34）；「到对话中修改这条」
//     保留为次要出口（**只填输入框，不自动发送**）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/data_center_page.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/data_center_widgets.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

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
Map<String, dynamic> _expiryItem() => <String, dynamic>{
  'id': 'it_1',
  'name': '牛奶',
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

/// 等异步读取落定（**provider 的 future 不会自动排新帧** → 手动泵几帧）。
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

/// 主信封（**字段照搬 C-1**）。
Map<String, dynamic> _mainEnvelope({
  List<Map<String, dynamic>> ledger = const <Map<String, dynamic>>[],
  List<Map<String, dynamic>> items = const <Map<String, dynamic>>[],
}) => <String, dynamic>{
  'schemaVersion': 5,
  'threshold': 7,
  'notify': true,
  'dnd': false,
  'analytics': true,
  'continuousMode': true,
  'categories': <dynamic>[],
  'items': items,
  'weights': <dynamic>[],
  'ledgerEntries': ledger,
  'weightSettings': <String, dynamic>{'unit': 'kg'},
  'deviceId': 'd-test0001',
  'lastCategory': null,
  'lastShelfByCat': <String, dynamic>{},
};

void main() {
  setUp(() {
    // ⚠️ `core.getDB()` 是**模块级状态** → 每个用例重置（与金样本 runner 同纪律）。
    setDB(null);
  });

  /// 新建一个**内存后端**的会话。
  ///
  /// ⚠️ **必须在 widget 用例体内构造**：`testWidgets` 的用例体跑在**假时钟区**
  ///   里，而 `setUp` 跑在真实事件循环 → `setUp` 里造出来的 future 在假时钟区
  ///   里 await 不到（会永远挂住 → provider 停在「加载中」）。
  Future<StorageSession> newSession([FakeRawStore? store]) async {
    final raw = store ?? FakeRawStore();
    return _buildSession(raw);
  }

  group('列表分页（AUX-AC-08）', () {
    testWidgets('25 条账目：首屏只出 20 条，翻到底变「已经到底」', (tester) async {
      final today = coreToday();
      final dateKey =
          '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-01';
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(
          _mainEnvelope(
            ledger: <Map<String, dynamic>>[
              for (var i = 1; i <= 25; i++) _ledgerEntry(i, dateKey),
            ],
          ),
        ),
      );
      final ready = await newSession(store);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(ready)],
          child: const MaterialApp(
            home: ModuleListPage(module: DataCenterModule.ledger),
          ),
        ),
      );
      await _settle(tester);

      // ⚠️ **底部反馈条就是分页窗口的证据**：「上拉加载更多」= 模型只到 20 条，
      //   库里其实有 25 条。
      expect(find.text('上拉加载更多'), findsOneWidget);
      expect(find.text('已经到底'), findsNothing);
      expect(
        find.textContaining('第1笔'),
        findsNothing,
        reason: '最旧那条还没进模型（首屏只出 20 条）',
      );

      // 上滚 → 加载更多。
      await tester.drag(
        find.byKey(const Key('data-center-list')),
        const Offset(0, -4000),
      );
      await _settle(tester);

      expect(find.text('已经到底'), findsOneWidget, reason: '翻到底 → 模型补齐到 25 条');

      // 再滚一次 → 翻到最旧那条（模型补齐后才真正到底）。
      await tester.drag(
        find.byKey(const Key('data-center-list')),
        const Offset(0, -4000),
      );
      await _settle(tester);
      expect(find.textContaining('第1笔'), findsOneWidget, reason: '最旧那条也翻到了');
    });

    testWidgets('200+ 条账目：列表按页出，首页计数是真实条数', (tester) async {
      final today = coreToday();
      final dateKey =
          '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-01';
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(
          _mainEnvelope(
            ledger: <Map<String, dynamic>>[
              for (var i = 1; i <= 200; i++) _ledgerEntry(i, dateKey),
            ],
          ),
        ),
      );
      final ready = await newSession(store);
      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(ready)],
      );
      addTearDown(container.dispose);

      final counts = await container.read(dataCenterCountsProvider.future);
      expect(counts.value!.ledger.count, 200, reason: '计数是真实条数，不造数');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(ready)],
          child: const MaterialApp(
            home: ModuleListPage(module: DataCenterModule.ledger),
          ),
        ),
      );
      await _settle(tester);
      expect(
        find.text('上拉加载更多'),
        findsOneWidget,
        reason: '200 条也不一次全进模型（分页步长 20）',
      );
      expect(find.text('已经到底'), findsNothing);
    });
  });

  group('三态（载 / 空 / 败）', () {
    testWidgets('空库 → 空态（不是失败态）+ 空态可新增（AUX-AC-32）', (tester) async {
      final session = await newSession();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(session)],
          child: const MaterialApp(
            home: ModuleListPage(module: DataCenterModule.ledger),
          ),
        ),
      );
      await _settle(tester);
      expect(find.text('还没有记账'), findsOneWidget);
      expect(find.text('记账读取失败'), findsNothing);
      // ⚠️ 批 9 · AD-019 修订旧「回对话记一笔」：空态给**本地新增**入口
      //   （副文案沿原型 `app.js`：可以手动新增；无需密钥或网络）。
      expect(find.text('回对话记一笔'), findsNothing, reason: '旧只读空态文案已被 AD-019 修订');
      expect(find.text('可以手动新增；无需密钥或网络。'), findsOneWidget);
      expect(
        find.text('新增记账'),
        findsOneWidget,
        reason: '空态有「新增××」入口（AUX-AC-32）',
      );

      // 点空态「新增记账」→ 打开**本地新增表单**（不是回对话）。
      await tester.tap(find.text('新增记账'));
      await _settle(tester);
      expect(find.text('保存'), findsOneWidget, reason: '进入表单页（保存即提交，§4.4）');
      expect(
        find.textContaining('金额'),
        findsOneWidget,
        reason: '表单是本地录入面，不依赖对话',
      );
    });

    testWidgets('损坏态 → 读取失败卡，**不伪装空库**（AUX-AC-10）', (tester) async {
      // ⚠️ 主信封写成坏内容 → 读盘判为 corrupted → 界面必须显示「读取失败」。
      final store = FakeRawStore();
      store.seed(StorageKeys.main, '{ 这不是合法 JSON');
      final broken = await newSession(store);
      expect(broken.service.readState, 'corrupted');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(broken)],
          child: const MaterialApp(
            home: ModuleListPage(module: DataCenterModule.ledger),
          ),
        ),
      );
      await _settle(tester);
      expect(find.text('记账读取失败'), findsOneWidget);
      expect(
        find.text('还没有记账'),
        findsNothing,
        reason: '读不出来不许伪装成空库（AUX-AC-10）',
      );
      expect(find.byType(DataCenterErrorState), findsOneWidget);
    });

    test('加载态 ≠ 空态：刚读是加载态，落定后才给数据', () async {
      final session = await newSession();
      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(session)],
      );
      addTearDown(container.dispose);
      // ⚠️ 刚读时 = **加载中**（不是空库、也不是失败）。
      expect(container.read(ledgerListProvider).isLoading, isTrue);
      await container.read(ledgerListProvider.future);
      final settled = container.read(ledgerListProvider);
      expect(settled.hasValue, isTrue);
      expect(settled.value!.value!.records, isEmpty, reason: '真的是空库');
    });
  });

  group('首页（六入口 · 真实计数）', () {
    testWidgets('六模块入口都在（AUX-AC-20）；行尾是真实条数', (tester) async {
      final today = coreToday();
      final dateKey =
          '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-01';
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(
          _mainEnvelope(
            ledger: <Map<String, dynamic>>[
              for (var i = 1; i <= 3; i++) _ledgerEntry(i, dateKey),
            ],
            items: <Map<String, dynamic>>[_expiryItem()],
          ),
        ),
      );
      final session = await newSession(store);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(session)],
          child: const MaterialApp(home: DataCenterPage()),
        ),
      );
      await _settle(tester);

      // ⚠️ 批 9 · AD-019 扩自四入口：物品 / 账目 / 待办 / 体重 / 笔记 / 习惯。
      expect(find.text('物品'), findsOneWidget);
      // 批 9 S8a：用户可见名收敛为「记账」（主理人裁定，内部标识符不动）。
      expect(find.text('记账'), findsOneWidget);
      expect(find.text('待办'), findsOneWidget);
      expect(find.text('体重'), findsOneWidget);
      expect(find.text('笔记'), findsOneWidget, reason: '批 9 新域入口（AUX-AC-20）');
      expect(find.text('习惯'), findsOneWidget, reason: '批 9 新域入口（AUX-AC-20）');
      expect(find.text('1'), findsOneWidget, reason: '物品计数 = 1');
      expect(find.text('3'), findsOneWidget, reason: '账目计数 = 3');
      // 待办 / 体重 / 笔记 / 习惯 都没数据 → 四个「0」（真实计数，不造数）。
      expect(
        find.text('0'),
        findsNWidgets(4),
        reason: '待办 / 体重 / 笔记 / 习惯 计数 = 0',
      );
      expect(find.text('读取失败'), findsNothing);
    });
  });

  group('详情可写（AD-019 修订旧 AUX-AC-09 · §4.3 / §2.5）', () {
    testWidgets('详情字段可见 + 有编辑 / 删除 + 删除强确认文案=对象名 + 取消零变更 + 确认后删除', (
      tester,
    ) async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(_mainEnvelope(items: <Map<String, dynamic>>[_expiryItem()])),
      );
      final ready = await newSession(store);
      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(ready)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: ModuleListPage(module: DataCenterModule.expiry),
          ),
        ),
      );
      await _settle(tester);

      // 列表 → 详情。
      await tester.tap(find.text('牛奶'));
      await _settle(tester);

      // 完整字段可见（分类 / 到期日 / 剩余天数都在）。
      expect(find.text('牛奶'), findsOneWidget);
      expect(find.text('分类'), findsOneWidget);
      expect(find.text('到期日'), findsOneWidget);
      expect(find.text('剩余天数'), findsOneWidget);

      // ⚠️ AD-019 修订旧只读纪律：详情页**有编辑 / 删除**按钮（§4.3 矩阵）。
      expect(find.text('编辑'), findsOneWidget);
      expect(find.text('删除'), findsOneWidget);

      // 次要可选出口保留：到对话中修改这条（**只填输入框，不自动发送**）。
      expect(find.text('到对话中修改这条'), findsOneWidget);
      await tester.tap(find.text('到对话中修改这条'));
      await tester.pumpAndSettle();
      final draft = container.read(chatControllerProvider).draft;
      expect(draft, contains('牛奶'));
      expect(
        container.read(chatControllerProvider).entries,
        isEmpty,
        reason: '不自动发送任何消息',
      );

      // 回详情 → 删除走**强确认**：标题写明对象名（§2.5 不泛「确定」）。
      await tester.tap(find.text('牛奶'));
      await _settle(tester);
      await tester.tap(find.text('删除'));
      await _settle(tester);
      expect(
        find.text('删除「牛奶」？'),
        findsOneWidget,
        reason: '强确认标题 = 对象名（AUX-AC-34 / §2.5）',
      );
      expect(find.text('将删除物品「牛奶」，它的到期提醒一并停止。'), findsOneWidget);
      expect(find.text('此操作不可撤销。'), findsOneWidget);
      expect(find.text('取消'), findsOneWidget);
      expect(find.text('删除这件物品'), findsOneWidget, reason: '危险按钮文案写明对象，不是泛「确定」');

      // 取消 → **零变更**（AUX-AC-34）。
      await tester.tap(find.text('取消'));
      await _settle(tester);
      expect(find.text('删除「牛奶」？'), findsNothing);
      expect(find.text('牛奶'), findsOneWidget, reason: '取消后对象还在');

      // 再删 → 确认 → 删除成功，返回列表且该条不在（§4.4 成功后返回合法列表）。
      await tester.tap(find.text('删除'));
      await _settle(tester);
      await tester.tap(find.text('删除这件物品'));
      await _settle(tester);
      expect(find.text('牛奶'), findsNothing, reason: '确认后物品已删除');
      expect(find.text('还没有物品'), findsOneWidget, reason: '回到合法列表');
    });
  });
}
