import 'dart:async';

import 'package:cc_helper_app/agent/data_repositories.dart';

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/ledger_tools.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/storage/memory_raw_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

LedgerRecord record(
  String id,
  int cents, {
  String date = '2026-12-07',
  String cat = 'food',
  bool income = false,
  String note = '',
}) => LedgerRecord(
  id: id,
  amountCents: cents,
  direction: income ? LedgerDirection.income : LedgerDirection.out,
  categoryId: cat,
  categoryName: cat == 'food'
      ? '餐饮'
      : cat == 'transport'
      ? '交通'
      : '工资',
  dateKey: date,
  note: note.isEmpty ? id : note,
);

Future<void> mount(
  WidgetTester tester,
  ProviderContainer container, {
  bool dark = false,
  double scale = 1,
  LedgerFilter? initialFilter,
}) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildTheme(dark ? AppTokens.dark : AppTokens.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: ModuleListPage(
          module: DataCenterModule.ledger,
          initialLedgerFilter: initialFilter,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;
Future<void> choose(WidgetTester tester, Finder entry, String option) async {
  await tester.tap(entry);
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

Future<StorageSession> session() async {
  final raw = MemoryRawStore();
  final queue = SerialWriteQueue();
  final result = StorageSession(
    StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw, queue: queue),
      queue: queue,
    ),
  );
  await result.load();
  return result;
}

void main() {
  setUp(() => setDB(null));
  tearDown(() => setDB(null));
  testWidgets(
    'widget daily expense opens the exact date; other filters retain it until month selection',
    (tester) async {
      final records = [
        record('today-food', 100),
        record('today-income', 500, income: true),
        record('yesterday', 900, date: '2026-12-06'),
        record('other-month', 1000, date: '2026-11-30'),
      ];
      final container = ProviderContainer(
        overrides: [
          ledgerListProvider.overrideWith(
            (ref) async => DataCenterRead.data(
              LedgerListData(records: records, months: ['2026-12', '2026-11']),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await mount(
        tester,
        container,
        initialFilter: const LedgerFilter(
          dateKey: '2026-12-07',
          direction: LedgerDirection.out,
        ),
      );
      expect(text(tester, 'ledger-summary-scope'), '2026-12-07 · 支出 · 全部分类');
      expect(text(tester, 'ledger-summary-count'), '1 笔记录');
      expect(text(tester, 'ledger-summary-支出'), '¥1.00');
      expect(find.text('yesterday'), findsNothing);
      await tester.tap(find.text('收入').first);
      await tester.pumpAndSettle();
      expect(text(tester, 'ledger-summary-scope'), '2026-12-07 · 收入 · 全部分类');
      expect(text(tester, 'ledger-summary-收入'), '¥5.00');
      await tester.tap(find.text('支出').first);
      await tester.pumpAndSettle();
      await choose(tester, find.text('全部分类'), '餐饮');
      expect(text(tester, 'ledger-summary-scope'), '2026-12-07 · 支出 · 餐饮');
      await choose(
        tester,
        find.byKey(const Key('dc-ledger-month-card')),
        '2026年12月',
      );
      expect(text(tester, 'ledger-summary-scope'), '2026年12月 · 支出 · 餐饮');
      expect(text(tester, 'ledger-summary-支出'), '¥10.00');
    },
  );
  testWidgets('真实仓储：跨月/方向筛选同步，对话共有条件相等，精确分类排除备注碰词', (tester) async {
    final storage = await session();
    final repo = PersistedLedgerRepository(session: storage);
    await repo.add(record('dinner', 1200));
    await repo.add(record('bus', 2300, cat: 'transport', note: '去餐饮店的车费'));
    await repo.add(record('salary', 10000, cat: 'salary', income: true));
    await repo.add(record('nov', 1, date: '2026-11-30'));
    final container = ProviderContainer(
      overrides: [storageSessionProvider.overrideWithValue(storage)],
    );
    addTearDown(container.dispose);
    await mount(tester, container);
    expect(text(tester, 'ledger-summary-scope'), '全部月份 · 全部收支 · 全部分类');
    expect(text(tester, 'ledger-summary-count'), '4 笔记录');
    expect(text(tester, 'ledger-summary-支出'), '¥35.01');
    expect(text(tester, 'ledger-summary-收入'), '¥100.00');
    expect(text(tester, 'ledger-summary-结余'), '¥64.99');
    await choose(
      tester,
      find.byKey(const Key('dc-ledger-month-card')),
      '2026年12月',
    );
    await tester.tap(find.text('支出').first);
    await tester.pumpAndSettle();
    expect(text(tester, 'ledger-summary-count'), '2 笔记录');
    expect(text(tester, 'ledger-summary-支出'), '¥35.00');
    expect(text(tester, 'ledger-summary-收入'), '¥0.00');
    final ctx = ToolContext(
      services: ToolServices(
        ledger: repo,
        expiry: InMemoryExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
      ),
      today: '2026-12-07',
    );
    final query = await const LedgerQueryTool().execute({
      'month': '2026-12',
      'direction': 'out',
    }, ctx);
    expect(query.data!['count'], 2);
    expect(query.data!['outCents'], 3500);
    await choose(tester, find.text('全部分类'), '餐饮');
    expect(text(tester, 'ledger-summary-scope'), '2026年12月 · 支出 · 餐饮');
    expect(text(tester, 'ledger-summary-count'), '1 笔记录');
    expect(text(tester, 'ledger-summary-支出'), '¥12.00');
    expect(find.text('去餐饮店的车费'), findsNothing);
    expect(
      await repo.list(
        monthKey: '2026-12',
        direction: LedgerDirection.out,
        keyword: '餐饮',
      ),
      hasLength(2),
    );
    await tester.tap(find.text('收入').first);
    await tester.pumpAndSettle();
    expect(text(tester, 'ledger-summary-count'), '0 笔记录');
    expect(find.text('这个条件下没有记录'), findsOneWidget);
    // ⚠️ **P1-3**：记账页顶部多了「预算与订阅」卡片 → 「清除筛选」被顶出
    //   可视区（直接 tap 命中不了）→ 先滚到位再点；`ensureVisible` 的
    //   滚动动画要再泵一帧才落定（否则 tap 取的还是滚动前中心点）。
    await tester.ensureVisible(find.text('清除筛选'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('清除筛选'));
    await tester.pumpAndSettle();
    expect(text(tester, 'ledger-summary-count'), '4 笔记录');
    expect(text(tester, 'ledger-summary-支出'), '¥35.01');
  });
  testWidgets('真实存储修订信号：改金额与删记录后汇总明细同步，无额外手动刷新', (tester) async {
    final storage = await session();
    final repo = PersistedLedgerRepository(session: storage);
    final first = await repo.add(record('first', 100));
    await repo.add(record('second', 225));
    final container = ProviderContainer(
      overrides: [storageSessionProvider.overrideWithValue(storage)],
    );
    addTearDown(container.dispose);
    await mount(tester, container);
    expect(text(tester, 'ledger-summary-支出'), '¥3.25');
    await repo.update(first.copyWith(amountCents: 101, note: '已改金额'));
    await tester.pumpAndSettle();
    expect(text(tester, 'ledger-summary-支出'), '¥3.26');
    expect(find.text('已改金额'), findsOneWidget);
    await repo.remove(first.id);
    await tester.pumpAndSettle();
    expect(text(tester, 'ledger-summary-支出'), '¥2.25');
    expect(text(tester, 'ledger-summary-count'), '1 笔记录');
    expect(find.text('已改金额'), findsNothing);
  });
  testWidgets('分页只限制行数：全量统计，翻页后筛选回顶且记录行仍打开正确详情', (tester) async {
    final records = [
      for (var i = 1; i <= 63; i++)
        record('记录$i', i, cat: i == 63 ? 'salary' : 'food', income: i == 63),
    ];
    final repo = InMemoryLedgerRepository(seed: records);
    final container = ProviderContainer(
      overrides: [
        ledgerRepositoryProvider.overrideWithValue(repo),
        ledgerListProvider.overrideWith(
          (ref) async => DataCenterRead.data(
            LedgerListData(records: records, months: ['2026-12']),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await mount(tester, container);
    expect(text(tester, 'ledger-summary-count'), '63 笔记录');
    expect(text(tester, 'ledger-summary-支出'), '¥19.53');
    expect(text(tester, 'ledger-summary-收入'), '¥0.63');
    for (var i = 0; i < 6; i++) {
      await tester.drag(
        find.byKey(const Key('data-center-list')),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const Key('ledger-summary-count')), findsNothing);
    await tester.tap(find.text('收入').first);
    await tester.pumpAndSettle();
    expect(text(tester, 'ledger-summary-count'), '1 笔记录');
    expect(text(tester, 'ledger-summary-支出'), '¥0.00');
    expect(text(tester, 'ledger-summary-收入'), '¥0.63');
    await tester.tap(find.text('记录63'));
    await tester.pumpAndSettle();
    expect(find.text('记账详情'), findsOneWidget);
    expect(find.textContaining('0.63'), findsWidgets);
  });
  testWidgets('成功空库与加载、失败严格分开；失败不得出现虚假零汇总', (tester) async {
    final pending = Completer<DataCenterRead<LedgerListData>>();
    var next = () => pending.future;
    final container = ProviderContainer(
      overrides: [ledgerListProvider.overrideWith((ref) => next())],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const ModuleListPage(module: DataCenterModule.ledger),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('ledger-summary')), findsNothing);
    pending.complete(const DataCenterRead.failed('记账读取失败'));
    await tester.pumpAndSettle();
    expect(find.text('记账读取失败'), findsOneWidget);
    expect(find.byKey(const Key('ledger-summary')), findsNothing);
    next = () => Future.value(
      const DataCenterRead.data(LedgerListData(records: [], months: [])),
    );
    container.invalidate(ledgerListProvider);
    await tester.pumpAndSettle();
    expect(text(tester, 'ledger-summary-count'), '0 笔记录');
    expect(find.text('还没有记账'), findsOneWidget);
    final refresh = Completer<DataCenterRead<LedgerListData>>();
    next = () => refresh.future;
    container.invalidate(ledgerListProvider);
    await tester.pump();
    expect(
      find.byKey(const Key('ledger-summary')),
      findsNothing,
      reason: '刷新在途不把之前的零笔当成当前读盘结果',
    );
    refresh.completeError(StateError('read failed'));
    await tester.pumpAndSettle();
    expect(find.text('记账读取失败'), findsOneWidget);
    expect(find.byKey(const Key('ledger-summary')), findsNothing);
  });
  for (final dark in [false, true]) {
    testWidgets('320dp 2倍文字 ${dark ? '深' : '浅'}色：完整大额和筛选范围可滚动阅读', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final records = [record('大额', 999999999), record('小额', 1)];
      final container = ProviderContainer(
        overrides: [
          ledgerListProvider.overrideWith(
            (ref) async => DataCenterRead.data(
              LedgerListData(records: records, months: ['2026-12']),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await mount(tester, container, dark: dark, scale: 2);
      expect(tester.takeException(), isNull);
      expect(text(tester, 'ledger-summary-支出'), '¥10,000,000.00');
      expect(text(tester, 'ledger-summary-结余'), '¥-10,000,000.00');
      expect(
        tester
            .widget<Text>(find.byKey(const Key('ledger-summary-支出')))
            .overflow,
        isNot(TextOverflow.ellipsis),
      );
      await tester.drag(
        find.byKey(const Key('data-center-list')),
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
