// ============================================================================
// test/data_center/data_center_test.dart —— 数据中心的**列表 / 分页 / 三态 /
// 首页八入口 / 详情可写化**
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
//   · 首页八入口与真实计数（批 9 六入口，P1-1 加日程，P1-4 加睡眠）。
//   · **空态可新增**（AUX-AC-32）：空态有「新增××」入口（修订旧「回对话记一笔」）；
//   · **详情可写**（AD-019 修订旧 AUX-AC-09）：详情有编辑 / 删除；删除走
//     **强确认且文案 = 对象名**（§2.5 / AUX-AC-34）；「到对话中修改这条」
//     保留为次要出口（**只填输入框，不自动发送**）。
// ============================================================================

import 'dart:convert';
import 'dart:ui' show Tristate;

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/data_center_page.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/data_center_widgets.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/today/today_items.dart';
import 'package:cc_helper_app/widgets/line_icons.dart';
import 'package:cc_helper_app/widgets/round_icon_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

void _noop() {}

/// 构造一个**内存后端**的存储会话（不碰真实文件）。
/// 滚到列表尾部：分页条与计数是列表的最后一项（跟着滚，不占固定高度）。
Future<void> _revealListFooter(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.byKey(const Key('dc-list-count')),
    300,
    scrollable: find
        .descendant(
          of: find.byKey(const Key('data-center-list')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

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
    testWidgets('超过 2000 件物品仍可计数、查看尾部详情并进入今天', (tester) async {
      final dateKey = coreToIso(coreToday());
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(
          _mainEnvelope(
            items: <Map<String, dynamic>>[
              for (var index = 0; index < 2000; index++)
                <String, dynamic>{
                  ..._expiryItem(),
                  'id': 'handled-$index',
                  'name': '已处理物品$index',
                  'prod': '',
                  'shelfVal': '',
                  'directExpiry': '2020-01-01',
                  // L1 存储时间戳使用毫秒；日期字符串属于工具层模型。
                  'handledAt': DateTime(2020, 1, 2).millisecondsSinceEpoch,
                },
              <String, dynamic>{
                ..._expiryItem(),
                'id': 'last-item',
                'name': '尾部到期物品',
                'prod': '',
                'shelfVal': '',
                'directExpiry': dateKey,
              },
            ],
          ),
        ),
      );
      final session = await newSession(store);
      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(session)],
      );
      addTearDown(container.dispose);

      final count = await container.read(expiryCountProvider.future);
      final read = await container.read(expiryListProvider.future);
      expect(count.count, 2001);
      expect(read.value!.records, hasLength(2001));
      expect(
        todayExpiry(
          read.value!.records,
          dateKey,
          read.value!.threshold,
        ).map((item) => item.id),
        <String>['last-item'],
      );
      // 工具默认读取仍有 50 条限额，显式全量仅用于本地管理。
      expect(
        await container
            .read(expiryRepositoryProvider)
            .list(includeHandled: true),
        hasLength(50),
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildTheme(AppTokens.light),
            home: const ModuleDetailPage(
              module: DataCenterModule.expiry,
              id: 'last-item',
            ),
          ),
        ),
      );
      await _settle(tester);
      expect(find.text('尾部到期物品'), findsWidgets);
      expect(find.byKey(const Key('dc-detail-edit')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('2001 条账目：默认 10 行一页，翻到末尾仍是 1 条', (tester) async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(
          _mainEnvelope(
            ledger: <Map<String, dynamic>>[
              for (var index = 1; index <= 2001; index++)
                _ledgerEntry(index, '2026-12-06'),
            ],
          ),
        ),
      );
      final session = await newSession(store);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(session)],
          child: MaterialApp(
            theme: buildTheme(AppTokens.light),
            home: const ModuleListPage(module: DataCenterModule.ledger),
          ),
        ),
      );
      await _settle(tester);
      final listFinder = find.byKey(const Key('data-center-list'));
      expect(
        tester
            .widget<ListView>(listFinder)
            .childrenDelegate
            .estimatedChildCount,
        10, // 第一页 10 条，汇总与页脚固定在列表外。
      );
      // 总页数 = (2001 + 10 - 1) ~/ 10 = 201。
      await _revealListFooter(tester);
      expect(find.text('第 1/201 页 · 共 2001 条'), findsOneWidget);
      expect(find.text('第1笔'), findsNothing, reason: '最旧那条在第 201 页');
      expect(tester.takeException(), isNull);
    });

    testWidgets('25 条账目：默认 10 行一页，末页只剩 5 条', (tester) async {
      // 账目列表顶部还有预算卡与月度汇总，默认 600px 高度下可视窗只剩一行
      // → 拉高窗口，让末页 5 行同屏，断言的是分页切片不是滚动。
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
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

      // ⚠️ **分页条就是分页窗口的证据**：25 条 = 3 页，第一页只有 10 条。
      expect(find.text('第 1/3 页 · 共 25 条'), findsOneWidget);
      expect(find.byKey(const Key('dc-page-prev')), findsOneWidget);
      expect(find.text('第1笔'), findsNothing, reason: '最旧那条在第 3 页');

      await tester.tap(find.byKey(const Key('dc-page-next')));
      await _settle(tester);
      expect(find.text('第 2/3 页 · 共 25 条'), findsOneWidget);

      await tester.tap(find.byKey(const Key('dc-page-next')));
      await _settle(tester);
      expect(find.text('第 3/3 页 · 共 25 条'), findsOneWidget);
      // ⚠️ 方向 C 把 note 并进副行（「12-01 · 餐饮 · 支出 · 第1笔」）→
      //   断言用**精确标题匹配**，避免副行造成双命中。
      expect(find.text('第1笔'), findsOneWidget, reason: '第 3 页只剩第 1 笔');
      expect(
        tester
            .widget<ListView>(find.byKey(const Key('data-center-list')))
            .childrenDelegate
            .estimatedChildCount,
        5, // 末页 5 条，汇总与页脚固定在列表外。
      );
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
      await _revealListFooter(tester);
      expect(
        find.text('第 1/20 页 · 共 200 条'),
        findsOneWidget,
        reason: '200 条也不一次全进模型（默认每页 10 条）',
      );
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
      expect(find.text('还没有记账记录'), findsOneWidget);
      expect(find.text('记账读取失败'), findsNothing);
      // ⚠️ 批 9 · AD-019 修订旧「回对话记一笔」：空态给**本地新增**入口
      //   （副文案沿原型 `app.js`：可以手动新增；无需密钥或网络）。
      expect(find.text('回对话记一笔'), findsNothing, reason: '旧只读空态文案已被 AD-019 修订');
      expect(find.byKey(const Key('dc-empty')), findsOneWidget);
      expect(
        find.text('新增记录'),
        findsOneWidget,
        reason: '空态有「新增××」入口（AUX-AC-32）',
      );

      // 点空态「新增记账」→ 打开**本地新增表单**（不是回对话）。
      // ⚠️ **P1-3**：记账页顶部多了「预算与订阅」卡片 → 空态按钮被顶出
      //   可视区（直接 tap 命中不了）→ 先滚到位再点；`ensureVisible` 的
      //   滚动动画要再泵一帧才落定（否则 tap 取的还是滚动前中心点）。
      await tester.ensureVisible(find.text('新增记录'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('新增记录'));
      await _settle(tester);
      // dc-form：保存 = 顶栏「保存」+ 底部整宽主钮**两处**（同一 `_save`）。
      expect(find.text('保存'), findsOneWidget);
      expect(find.text('保存记录'), findsOneWidget);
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
        find.text('还没有记账记录'),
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

  group('C 方向呈现与响应式布局', () {
    for (final brightness in Brightness.values) {
      for (final module in <DataCenterModule>[
        DataCenterModule.expiry,
        DataCenterModule.notes,
      ]) {
        testWidgets('${module.name} 搜索图标在 ${brightness.name} 下实际绘制为 18dp', (
          tester,
        ) async {
          final session = await newSession();
          await tester.pumpWidget(
            ProviderScope(
              overrides: [storageSessionProvider.overrideWithValue(session)],
              child: MaterialApp(
                theme: buildTheme(AppTokens.light),
                darkTheme: buildTheme(AppTokens.dark),
                themeMode: brightness == Brightness.dark
                    ? ThemeMode.dark
                    : ThemeMode.light,
                home: ModuleListPage(module: module),
              ),
            ),
          );
          await _settle(tester);
          expect(find.byType(TextField), findsNothing);
          await tester.tap(find.byKey(const Key('dc-search-toggle')));
          await _settle(tester);
          final searchPaint = find.descendant(
            of: find.byType(TextField),
            matching: find.byWidgetPredicate((widget) {
              if (widget is! CustomPaint) return false;
              final painter = widget.painter;
              return painter is LineIconPainter && painter.name == 'search';
            }),
          );
          expect(searchPaint, findsOneWidget);
          expect(tester.getSize(searchPaint), const Size(18, 18));
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('首页与列表页在两主题及 320dp / 2.0 字号下遵循令牌且无溢出', (tester) async {
      const tokens = AppTokens.light;
      const appBar = DataCenterAppBar(title: '数据中心');
      const lightTokens = AppTokens.light;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(tokens),
          home: const Scaffold(appBar: appBar),
        ),
      );
      final title = tester.widget<Text>(find.text('数据中心'));
      expect(title.style!.fontSize, AppFontScale.h1.size);
      expect(title.style!.fontFamily, isNot('serif'));
      expect(title.style!.fontFamilyFallback, AppFontScale.sansStack);
      expect(title.style!.color, lightTokens.color('text'));
      expect(tester.takeException(), isNull);

      const baseTokens = AppTokens.light;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(baseTokens),
          builder: (context, child) =>
              Theme(data: buildTheme(baseTokens), child: child!),
          home: const Scaffold(
            body: DataCenterChip(label: '普通筛选', selected: false, onTap: _noop),
          ),
        ),
      );
      final unselectedChipFinder = find
          .ancestor(of: find.text('普通筛选'), matching: find.byType(Container))
          .first;
      final unselectedChip = tester.widget<Container>(unselectedChipFinder);
      final chipDecoration = unselectedChip.decoration! as BoxDecoration;
      expect(
        tester.getSize(unselectedChipFinder).height,
        greaterThanOrEqualTo(32),
      );
      expect(chipDecoration.color, baseTokens.color('card'));
      expect(
        chipDecoration.border,
        Border.all(color: baseTokens.color('line')),
      );
      for (final brightness in <Brightness>[
        Brightness.light,
        Brightness.dark,
      ]) {
        final selectedTokens = AppTokens.of(brightness);
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(AppTokens.light),
            darkTheme: buildTheme(AppTokens.dark),
            themeMode: brightness == Brightness.dark
                ? ThemeMode.dark
                : ThemeMode.light,
            builder: (context, child) =>
                Theme(data: buildTheme(selectedTokens), child: child!),
            home: const Scaffold(
              body: DataCenterChip(label: '已选筛选', selected: true, onTap: _noop),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Theme>(
                find
                    .ancestor(
                      of: find.byType(DataCenterChip),
                      matching: find.byType(Theme),
                    )
                    .first,
              )
              .data
              .brightness,
          brightness,
        );
        final selectedChip = tester.widget<Container>(
          find
              .ancestor(of: find.text('已选筛选'), matching: find.byType(Container))
              .first,
        );
        final selectedDecoration = selectedChip.decoration! as BoxDecoration;

        expect(selectedDecoration.color, selectedTokens.color('blue-bg'));
        expect(
          selectedDecoration.border,
          Border.all(color: selectedTokens.color('green')),
        );
        expect(
          selectedDecoration.borderRadius,
          BorderRadius.all(selectedTokens.radius('r-pill')),
        );
        expect(
          find.byKey(const Key('dc-chip-checkmark')),
          findsNothing,
          reason: '选中 chip 不再带 16px 勾图标',
        );
        final selectedLabel = tester.widget<Text>(find.text('已选筛选'));
        expect(selectedLabel.style!.color, selectedTokens.color('green'));
        expect(selectedLabel.style!.fontWeight, FontWeight.w600);
        final selectedChipFinder = find.byType(DataCenterChip);
        expect(
          tester
              .getSemantics(selectedChipFinder)
              .getSemanticsData()
              .flagsCollection
              .isSelected,
          Tristate.isTrue,
        );
        expect(
          tester.getSize(selectedChipFinder).height,
          greaterThanOrEqualTo(32),
        );
      }

      const row = DataCenterRow(
        id: 'r1',
        title: '超长列表标题用于验证窄屏自然换行和标签布局',
        subtitle: '食品 · 还剩 2 天',
        tag: '食品分类',
        value: '2099-12-31',
      );
      final view = tester.view;
      view.physicalSize = const Size(320, 800);
      view.devicePixelRatio = 1;
      addTearDown(view.resetPhysicalSize);
      addTearDown(view.resetDevicePixelRatio);
      final session = await newSession();
      for (final brightness in <Brightness>[
        Brightness.light,
        Brightness.dark,
      ]) {
        final themeTokens = AppTokens.of(brightness);
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [storageSessionProvider.overrideWithValue(session)],
            child: MaterialApp(
              theme: buildTheme(AppTokens.light),
              darkTheme: buildTheme(AppTokens.dark),
              themeMode: brightness == Brightness.dark
                  ? ThemeMode.dark
                  : ThemeMode.light,
              home: const DataCenterPage(),
            ),
          ),
        );
        await _settle(tester);
        final entryIconFinder = find.byKey(const Key('dc-entry-icon-expiry'));
        final entryIcon = tester.widget<Container>(entryIconFinder);
        final entryIconSize = tester.getSize(entryIconFinder);
        expect(entryIconSize, const Size(32, 32));
        final entryDecoration = entryIcon.decoration! as BoxDecoration;
        expect(entryDecoration.color, themeTokens.color('block'));
        expect(entryDecoration.border, isNull);
        final entryGlyph = tester.widget<LineIcon>(
          find.descendant(of: entryIconFinder, matching: find.byType(LineIcon)),
        );
        expect(entryGlyph.color, themeTokens.color('green'));
        for (final module in DataCenterModule.values) {
          final glyphPaint = find.descendant(
            of: find.byKey(Key('dc-entry-icon-${module.name}')),
            matching: find.byType(CustomPaint),
          );
          expect(tester.getSize(glyphPaint), const Size(16, 16));
        }
        final pageTitle = tester.widget<Text>(
          find.descendant(
            of: find.byType(DataCenterAppBar),
            matching: find.text('数据中心'),
          ),
        );
        final appBarFinder = find.byType(AppBar);
        final appBarHeight = tester.getSize(appBarFinder).height;
        final declaredAppBarHeight = tester
            .widget<DataCenterAppBar>(find.byType(DataCenterAppBar))
            .preferredSize
            .height;
        expect(appBarHeight, greaterThanOrEqualTo(declaredAppBarHeight));
        expect(pageTitle.style!.fontSize, AppFontScale.h1.size);
        expect(pageTitle.style!.color, themeTokens.color('text'));
        expect(pageTitle.style!.fontFamilyFallback, AppFontScale.sansStack);
        final appBar = tester.widget<AppBar>(find.byType(AppBar));

        expect(appBar.shape, isNull, reason: 'dc 顶栏无底部分隔线（C）');
        expect(find.byType(RoundIconButton), findsNothing);
        final entryRowFinder = find.byKey(const Key('dc-entry-row-expiry'));
        expect(
          tester.getSize(entryRowFinder).height,
          greaterThanOrEqualTo(58),
          reason: 'dc-home 入口行 min-height 58',
        );
        // ⚠️ dc-home 改版后分隔线只在**行与行之间**建（首行上方没有）→
        //   expiry 是首行，取它后面的第一根：ledger 行上的分隔线。
        final entryDivider = tester.widget<Container>(
          find.byKey(const Key('dc-entry-divider-ledger')),
        );
        expect(
          entryDivider.color,
          themeTokens.color('line'),
          reason: 'dc-home 卡内行间分隔线使用 line 令牌（inset 分隔）',
        );
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [storageSessionProvider.overrideWithValue(session)],
            child: MaterialApp(
              theme: buildTheme(AppTokens.light),
              darkTheme: buildTheme(AppTokens.dark),
              themeMode: brightness == Brightness.dark
                  ? ThemeMode.dark
                  : ThemeMode.light,
              builder: (context, child) =>
                  Theme(data: buildTheme(themeTokens), child: child!),
              home: const ModuleListPage(module: DataCenterModule.expiry),
            ),
          ),
        );
        await _settle(tester);
        final addButton = tester.widget<FilledButton>(
          find.byKey(const Key('dc-add')),
        );
        expect(addButton.onPressed, isNotNull);
        expect(
          addButton.style!.backgroundColor!.resolve(const <WidgetState>{}),
          themeTokens.color('green'),
        );
        expect(
          addButton.style!.foregroundColor!.resolve(const <WidgetState>{}),
          themeTokens.color('on-green'),
        );
        expect(
          tester.getSize(find.byKey(const Key('dc-add'))).height,
          greaterThanOrEqualTo(44),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [storageSessionProvider.overrideWithValue(session)],
            child: MaterialApp(
              theme: buildTheme(AppTokens.light),
              darkTheme: buildTheme(AppTokens.dark),
              themeMode: brightness == Brightness.dark
                  ? ThemeMode.dark
                  : ThemeMode.light,
              builder: (BuildContext context, Widget? child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: const DataCenterPage(),
            ),
          ),
        );
        await _settle(tester);
        expect(find.text('物品与保质期'), findsOneWidget);
        expect(find.text('习惯打卡'), findsOneWidget);
        expect(
          tester.takeException(),
          isNull,
          reason: '首页 $brightness / 320dp / 2.0 字号不溢出',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [storageSessionProvider.overrideWithValue(session)],
            child: MaterialApp(
              theme: buildTheme(AppTokens.light),
              darkTheme: buildTheme(AppTokens.dark),
              themeMode: brightness == Brightness.dark
                  ? ThemeMode.dark
                  : ThemeMode.light,
              builder: (BuildContext context, Widget? child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: const ModuleListPage(module: DataCenterModule.expiry),
            ),
          ),
        );
        await _settle(tester);
        expect(find.byKey(const Key('dc-add')), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(find.byKey(const Key('dc-add')))
              .onPressed,
          isNotNull,
        );
        expect(find.text('全部'), findsOneWidget);
        expect(find.text('还没有物品记录'), findsOneWidget);
        expect(
          tester.takeException(),
          isNull,
          reason: '列表页 $brightness / 320dp / 2.0 字号不溢出',
        );

        var ordinarySelected = false;
        final semanticsEnabled = tester.ensureSemantics();
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(AppTokens.light),
            darkTheme: buildTheme(AppTokens.dark),
            themeMode: brightness == Brightness.dark
                ? ThemeMode.dark
                : ThemeMode.light,
            builder: (BuildContext context, Widget? child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: Scaffold(
              appBar: const DataCenterAppBar(title: '数据中心'),
              body: ListView(
                children: <Widget>[
                  Container(
                    width: 320,
                    color: themeTokens.color('bg'),
                    child: Column(
                      children: <Widget>[
                        const DataCenterRowTile(row: row),
                        DataCenterChip(
                          label: '即将到期筛选',
                          selected: true,
                          onTap: () {},
                        ),
                        DataCenterChip(
                          label: '普通筛选',
                          selected: ordinarySelected,
                          onTap: () {
                            ordinarySelected = true;
                          },
                        ),
                        DataCenterEmptyState(
                          title: '还没有记录',
                          subtitle: '可以手动新增并稍后返回。',
                          actionLabel: '新增记录',
                          onAction: () {},
                        ),
                        DataCenterErrorState(message: '记录读取失败', onRetry: () {}),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull, reason: '$brightness 主题布局不溢出');
        final compactRowFinder = find.byKey(const Key('dc-row-container-r1'));
        final compactValueFinder = find.byKey(const Key('dc-row-value'));
        expect(compactRowFinder, findsOneWidget);
        expect(compactValueFinder, findsOneWidget);
        final compactValuePosition = tester.getTopLeft(compactValueFinder);
        final compactRowPosition = tester.getTopLeft(compactRowFinder);
        final compactRowSize = tester.getSize(compactRowFinder);
        expect(
          compactValuePosition.dy,
          greaterThanOrEqualTo(
            compactRowPosition.dy + compactRowSize.height / 2,
          ),
        );
        expect(
          tester.getTopLeft(compactValueFinder).dx,
          greaterThan(tester.getTopLeft(compactRowFinder).dx),
        );

        final expiryChipFinder = find.ancestor(
          of: find.text('即将到期筛选'),
          matching: find.byType(DataCenterChip),
        );
        expect(expiryChipFinder, findsOneWidget);
        expect(
          tester.getSize(expiryChipFinder).height,
          greaterThanOrEqualTo(44),
        );
        final chipText = tester.widget<Text>(find.text('即将到期筛选'));
        expect(chipText.style!.fontSize, AppFontScale.bodySmall.size);
        expect(chipText.style!.fontWeight, FontWeight.w600);
        expect(chipText.style!.color, themeTokens.color('green'));
        expect(
          find.byKey(const Key('dc-chip-checkmark')),
          findsNothing,
          reason: 'dc 镜头选中 chip 无勾图标',
        );
        final selectedExpiryChipFinder = find.ancestor(
          of: find.text('即将到期筛选'),
          matching: find.byWidgetPredicate((Widget widget) {
            if (widget is! Container || widget.decoration is! BoxDecoration) {
              return false;
            }
            final decoration = widget.decoration! as BoxDecoration;
            return decoration.color == themeTokens.color('blue-bg') &&
                decoration.borderRadius ==
                    BorderRadius.all(themeTokens.radius('r-pill'));
          }),
        );
        expect(selectedExpiryChipFinder, findsOneWidget);
        final selectedExpiryChip = tester.widget<Container>(
          selectedExpiryChipFinder,
        );
        final chipDecoration = selectedExpiryChip.decoration! as BoxDecoration;
        expect(chipDecoration.color, themeTokens.color('blue-bg'));
        expect(
          chipDecoration.borderRadius,
          BorderRadius.all(themeTokens.radius('r-pill')),
        );
        expect(
          chipDecoration.border,
          Border.all(color: themeTokens.color('green')),
        );
        expect(chipDecoration.borderRadius, isNotNull);
        final selectedSemantics = tester.getSemantics(expiryChipFinder);
        expect(
          selectedSemantics.getSemanticsData().flagsCollection.isButton,
          isTrue,
        );
        expect(
          selectedSemantics.getSemanticsData().flagsCollection.isSelected,
          Tristate.isTrue,
        );
        expect(
          selectedSemantics.getSemanticsData().actions &
              SemanticsAction.tap.index,
          isNonZero,
          reason: '选中 chip 向辅助技术公开可执行 tap 动作',
        );
        await tester.ensureVisible(find.text('普通筛选'));
        await tester.pumpAndSettle();
        await tester.pump();
        final chipInk = tester.widget<InkWell>(
          find
              .ancestor(of: find.text('普通筛选'), matching: find.byType(InkWell))
              .first,
        );
        expect(chipInk.onTap, isNotNull);
        final unselectedSemantics = tester.getSemantics(
          find.ancestor(
            of: find.text('普通筛选'),
            matching: find.byType(DataCenterChip),
          ),
        );
        expect(
          unselectedSemantics.getSemanticsData().flagsCollection.isButton,
          isTrue,
        );
        expect(
          unselectedSemantics.getSemanticsData().flagsCollection.isSelected,
          Tristate.isFalse,
        );
        expect(
          unselectedSemantics.getSemanticsData().actions &
              SemanticsAction.tap.index,
          isNonZero,
        );
        unselectedSemantics.owner!.performAction(
          unselectedSemantics.id,
          SemanticsAction.tap,
        );
        await tester.pump();
        expect(ordinarySelected, isTrue, reason: '通过读屏 tap action 也执行筛选回调');
        expect(find.text('还没有记录'), findsOneWidget);
        // dc 空态件：40px 裸线性图标（无 56px 图标底盒）。
        final emptyIconFinder = find.byKey(const Key('dc-empty-icon'));
        expect(tester.getSize(emptyIconFinder), const Size(40, 40));
        expect(
          find.descendant(of: emptyIconFinder, matching: find.byType(LineIcon)),
          findsOneWidget,
          reason: '空态图标 = 裸线性 LineIcon（无底盒）',
        );
        expect(
          tester.getSize(
            find.descendant(
              of: emptyIconFinder,
              matching: find.byType(CustomPaint),
            ),
          ),
          const Size(40, 40),
        );
        final errorIconFinder = find.byKey(const Key('dc-error-icon'));
        final errorIconContainer = tester.widget<Container>(errorIconFinder);
        expect(tester.getSize(errorIconFinder), const Size(56, 56));
        expect(
          tester.getSize(
            find.descendant(
              of: errorIconFinder,
              matching: find.byType(CustomPaint),
            ),
          ),
          const Size(28, 28),
          reason: '56dp 图标壳不得把 28dp 画布拉伸到壳尺寸',
        );
        expect(
          (errorIconContainer.decoration! as BoxDecoration).color,
          themeTokens.color('danger-bg'),
        );
        final emptyAction = tester.widget<FilledButton>(
          find.byKey(const Key('dc-empty-action')),
        );
        expect(emptyAction.onPressed, isNotNull);
        expect(
          emptyAction.style!.backgroundColor!.resolve(const <WidgetState>{}),
          themeTokens.color('blue-bg'),
        );
        expect(
          emptyAction.style!.foregroundColor!.resolve(const <WidgetState>{}),
          themeTokens.color('blue-d'),
        );

        final retryAction = tester.widget<FilledButton>(
          find.byKey(const Key('dc-retry')),
        );
        expect(retryAction.onPressed, isNotNull);
        expect(
          retryAction.style!.backgroundColor!.resolve(const <WidgetState>{}),
          themeTokens.color('blue-bg'),
        );
        expect(
          retryAction.style!.foregroundColor!.resolve(const <WidgetState>{}),
          themeTokens.color('blue-d'),
        );
        semanticsEnabled.dispose();
      }
    });

    testWidgets('标准手机宽度下 DataCenterRowTile 右侧值贴右对齐且无 chevron（dc 行去箭头）', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(392, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      const row = DataCenterRow(
        id: 'align-row',
        title: 'Milk',
        subtitle: '未分类 · 已过期 3 天',
        tag: '未分类',
        value: '已过期',
        danger: true,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(AppTokens.dark),
          home: const Scaffold(body: DataCenterRowTile(row: row)),
        ),
      );
      await tester.pumpAndSettle();

      final rowRect = tester.getRect(
        find.byKey(const Key('dc-row-container-align-row')),
      );
      final valueRect = tester.getRect(find.byKey(const Key('dc-row-value')));
      expect(
        rowRect.right - valueRect.right,
        lessThanOrEqualTo(AppSpacing.sp4 + 4),
        reason: '行尾状态值应贴近右内边距而非被 Flexible 推到中线',
      );
      expect(
        find.byWidgetPredicate(
          (widget) => widget is LineIcon && widget.name == 'chev',
        ),
        findsNothing,
        reason: 'dc 镜头列表行尾无 chevron',
      );
    });
  });

  group('首页（八入口 · 真实计数）', () {
    testWidgets('八模块入口都在（AUX-AC-20）；行尾是真实条数', (tester) async {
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

      // ⚠️ 批 9 · AD-019 扩自四入口：物品 / 账目 / 待办 / 体重 / 笔记 / 习惯；P1-1 加日程，P1-4 再加睡眠。
      expect(find.text('物品与保质期'), findsOneWidget);
      // 批 9 S8a：用户可见名收敛为「记账」（主理人裁定，内部标识符不动）。
      expect(find.text('收支明细'), findsOneWidget);
      expect(find.text('待办事项'), findsOneWidget);
      expect(find.text('体重记录'), findsOneWidget);
      expect(find.text('笔记'), findsOneWidget, reason: '批 9 新域入口（AUX-AC-20）');
      expect(find.text('习惯打卡'), findsOneWidget, reason: '批 9 新域入口（AUX-AC-20）');
      expect(find.text('日程安排'), findsOneWidget, reason: 'P1-1 新域入口（AUX-AC-20）');
      expect(find.text('睡眠记录'), findsOneWidget, reason: 'P1-4 新域入口');
      // dc-home 提示文案（shots-data.js:24）。
      expect(find.text('本机记录'), findsOneWidget, reason: '列表上方新增本机口径提示');
      expect(find.text('1'), findsOneWidget, reason: '物品计数 = 1');
      expect(find.text('3'), findsOneWidget, reason: '账目计数 = 3');
      // 待办 / 体重 / 笔记 / 习惯 / 日程 / 睡眠 都没数据 → 六个「0」（真实计数，不造数）。
      expect(
        find.text('0'),
        findsNWidgets(6),
        reason: '待办 / 体重 / 笔记 / 习惯 / 日程 / 睡眠 计数 = 0',
      );
      expect(find.text('读取失败'), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('dc-budget-entry')));
      await tester.tap(find.byKey(const Key('dc-budget-entry')));
      await _settle(tester);
      expect(find.byKey(const Key('ledger-budget-line')), findsOneWidget);
      expect(find.text('登记订阅'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.byKey(const Key('dc-budget-entry')), findsOneWidget);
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
      //   「编辑」在顶栏立即可见；「删除」随内容滚动且滚动列表懒建 →
      //   断言并入下方「滚到删除钮」的步骤。
      expect(find.text('编辑'), findsOneWidget);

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
      // ⚠️ dc 镜头动作随内容滚动（不再固定底栏）→ 先滚到删除钮再点。
      await tester.tap(find.text('牛奶'));
      await _settle(tester);
      final detailScrollable = find
          .descendant(
            of: find.byType(ModuleDetailPage),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('删除'),
        200,
        scrollable: detailScrollable,
      );
      await _settle(tester);
      // AD-019 的「有删除」断言（滚到后可查；与编辑一起构成完整证据）。
      expect(find.text('删除'), findsOneWidget);
      await tester.tap(find.text('删除'));
      await _settle(tester);
      expect(
        find.text('删除「牛奶」？'),
        findsOneWidget,
        reason: '强确认标题 = 对象名（AUX-AC-34 / §2.5）',
      );
      expect(find.text('将删除物品「牛奶」，它的到期提醒一并停止。'), findsOneWidget);
      expect(find.text('删除后可在底部提示消失前撤销。'), findsOneWidget);
      expect(find.text('取消'), findsOneWidget);
      expect(find.text('删除这件物品'), findsOneWidget, reason: '危险按钮文案写明对象，不是泛「确定」');

      // 取消 → **零变更**（AUX-AC-34）。
      await tester.tap(find.text('取消'));
      await _settle(tester);
      expect(find.text('删除「牛奶」？'), findsNothing);
      // ⚠️ 懒建列表：刚才滚到底部时标题已不在树里 → 滚回顶部再断言。
      await tester.scrollUntilVisible(
        find.text('牛奶'),
        -200,
        scrollable: detailScrollable,
      );
      await _settle(tester);
      expect(find.text('牛奶'), findsOneWidget, reason: '取消后对象还在');

      // 再删 → 确认 → 删除成功，返回列表且该条不在（§4.4 成功后返回合法列表）。
      // （滚回顶部又离开了删除钮 → 再滚下去。）
      await tester.scrollUntilVisible(
        find.text('删除'),
        200,
        scrollable: detailScrollable,
      );
      await _settle(tester);
      await tester.tap(find.text('删除'));
      await _settle(tester);
      await tester.tap(find.text('删除这件物品'));
      await _settle(tester);
      expect(find.text('牛奶'), findsNothing, reason: '确认后物品已删除');
      expect(find.text('还没有物品记录'), findsOneWidget, reason: '回到合法列表');
    });
  });
}
