// ============================================================================
// test/data_center/expiry_category_manage_test.dart —— 批 11 S11-5 分类管理回归
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-28-batch11/DISPATCH.md §S11-5
//       + AD-037（物品分类管理入口实装；删分类不删物）
//
// 【覆盖】
//   · **新增**：管理弹层新增分类 → 筛选 chips 与表单分类选项同步出现；
//   · **命名边界**：空输入禁用确认；>10 字 / 重名 → 仓储文案就地透传；
//     首尾空白 trim 后落库；
//   · **改名**：chips、仓储分类名、物品展示名（读取时派生）同步；
//   · **删分类不删物**：先选迁入分类再确认删除；已处理件
//     同样保留；强确认连带说明带件数；取消零变更；删除当前筛选中的分类
//     → 关闭弹层后筛选回「全部分类」；
//   · **默认分类不可删**（既有 L1 口径，拒绝文案原样透传）；
//   · **表单归类联动**：编辑物品换分类保存 → 落库 categoryId / categoryName。
// ============================================================================

import 'dart:async';
import 'dart:convert';

import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/data_center_record_deletion.dart';
import 'package:cc_helper_app/data_center/data_center_widgets.dart'
    show DataCenterAppBar, DataCenterChip;
import 'package:cc_helper_app/data_center/module_form_page.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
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

/// 等异步读取落定。
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

/// 主信封（字段照搬 C-1；分类含默认 / 自建两类）。
Map<String, dynamic> _mainEnvelope({
  List<Map<String, dynamic>> items = const <Map<String, dynamic>>[],
}) => <String, dynamic>{
  'schemaVersion': 5,
  'threshold': 7,
  'notify': true,
  'dnd': false,
  'analytics': true,
  'continuousMode': true,
  'categories': <dynamic>[
    <String, dynamic>{'id': 'c_food', 'name': '食品', 'def': true, 'order': 1},
    <String, dynamic>{'id': 'c_med', 'name': '药品', 'def': true, 'order': 2},
    <String, dynamic>{'id': 'c_snack', 'name': '零食', 'def': false, 'order': 3},
  ],
  'items': items,
  'weights': <dynamic>[],
  'ledgerEntries': <dynamic>[],
  'weightSettings': <String, dynamic>{'unit': 'kg'},
  'deviceId': 'd-test0001',
  'lastCategory': null,
  'lastShelfByCat': <String, dynamic>{},
};

/// 直填到期日的普通物品（远未来 → 状态无关断言）。
Map<String, dynamic> _item({
  required String id,
  required String name,
  required String cat,
  String? handledAtMs,
}) => <String, dynamic>{
  'id': id,
  'name': name,
  'cat': cat,
  'prod': '',
  'shelfVal': '',
  'shelfUnit': 'm',
  'openDate': '',
  'openVal': '',
  'openUnit': 'm',
  'directExpiry': '2099-01-01',
  'note': '',
  'demo': false,
  'createdAt': 0,
  if (handledAtMs != null)
    'handledAt': DateTime(2026, 11, 20).millisecondsSinceEpoch,
};

/// 打开管理弹层（列表页 chips 行尾入口）。
Future<void> _openManager(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('dc-category-manage')));
  await tester.tap(find.byKey(const Key('dc-category-manage')));
  await _settle(tester);
}

/// 关闭管理弹层（「完成」）。
Future<void> _closeManager(WidgetTester tester) async {
  await tester.tap(find.text('完成'));
  await _settle(tester);
}

void main() {
  setUp(() {
    // ⚠️ `core.getDB()` 是模块级状态 → 每个用例重置。
    setDB(null);
  });

  testWidgets('CC-0048 删除前读失败可重试，重读不存在时返回 missing', (tester) async {
    final store = FakeRawStore();
    final session = await _buildSession(store);
    store.writeLog.clear();
    var attempts = 0;
    RecordDeleteOutcome? outcome;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          expiryListProvider.overrideWith((ref) async {
            if (++attempts == 1) {
              return const DataCenterRead<ExpiryListData>.failed('读取失败');
            }
            return const DataCenterRead<ExpiryListData>.data(
              ExpiryListData(records: [], threshold: 7),
            );
          }),
        ],
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, child) => TextButton(
              onPressed: () async {
                outcome = await confirmAndDeleteDataCenterRecord(
                  context: context,
                  ref: ref,
                  module: DataCenterModule.expiry,
                  id: 'absent',
                );
              },
              child: const Text('删除'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('删除'));
    await _settle(tester);
    expect(outcome?.kind, RecordDeleteOutcomeKind.failed);
    expect(outcome?.message, contains('重试'));
    await tester.tap(find.text('删除'));
    await _settle(tester);
    expect(outcome?.kind, RecordDeleteOutcomeKind.missing);
    expect(attempts, 2);
    expect(store.writeLog, isEmpty);
  });

  testWidgets('CC-0060/0251 分类独立重试，混合台账无匹配时可清除搜索', (tester) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope(items: [
      _item(id: 'a', name: '面包', cat: 'c_food'),
      _item(id: 'b', name: '牛奶', cat: 'c_food', handledAtMs: '1'),
    ])));
    final session = await _buildSession(store);
    final source = ProviderContainer(
      overrides: [storageSessionProvider.overrideWithValue(session)],
    );
    addTearDown(source.dispose);
    final categories = await source.read(expiryCategoriesProvider.future);
    final records = await source.read(expiryListProvider.future);
    var attempts = 0;
    var listReads = 0;
    store.writeLog.clear();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          expiryListProvider.overrideWith((ref) async {
            listReads++;
            return records;
          }),
          expiryCategoriesProvider.overrideWith((ref) async =>
            ++attempts == 1 ? const DataCenterRead.failed('分类读取失败') : categories),
        ],
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const ModuleListPage(module: DataCenterModule.expiry),
        ),
      ),
    );
    await _settle(tester);
    await tester.tap(find.text('分类读取失败，点击重试'));
    await _settle(tester);
    expect(attempts, 2);
    expect(listReads, 1);
    expect(find.text('管理分类'), findsOneWidget);
    await tester.tap(find.byKey(const Key('dc-search-toggle')));
    await _settle(tester);
    await tester.enterText(find.byType(TextField).first, '无匹配');
    await _settle(tester);
    expect(find.text('这个条件下没有记录'), findsOneWidget);
    expect(find.text('所有物品都已处理'), findsNothing);
    await tester.tap(find.text('清除筛选'));
    await _settle(tester);
    expect(find.text('面包'), findsOneWidget);
    expect(store.writeLog, isEmpty);
  });

  group('S11-5 · 分类管理（新增 / 命名边界 / 表单联动）', () {
    testWidgets('分类管理两主题 320dp / 2.0 字号下无溢出且取消保留原分类', (tester) async {
      final store = FakeRawStore();
      store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(session)],
      );
      addTearDown(container.dispose);
      expect(
        (await container.read(expiryCategoriesProvider.future)).value!.length,
        3,
        reason: '前置：分类 provider 预加载完成并有三类可管理项',
      );
      final view = tester.view;
      view.physicalSize = const Size(320, 800);
      view.devicePixelRatio = 1;
      addTearDown(view.resetPhysicalSize);
      addTearDown(view.resetDevicePixelRatio);

      for (final brightness in <Brightness>[
        Brightness.light,
        Brightness.dark,
      ]) {
        final tokens = AppTokens.of(brightness);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildTheme(tokens),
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
        if (find.byKey(const Key('dc-category-manage')).evaluate().isEmpty) {
          await tester.tap(find.byKey(const Key('dc-search-toggle')));
          await _settle(tester);
        }

        expect(
          find.byWidgetPredicate(
            (w) => w is ListView && w.scrollDirection == Axis.horizontal,
          ),
          findsNothing,
        );
        await tester.ensureVisible(find.byKey(const Key('dc-category-manage')));
        await _settle(tester);
        expect(find.byKey(const Key('dc-category-manage')), findsOneWidget);
        expect(find.text('管理分类'), findsOneWidget);
        await tester.tap(find.byKey(const Key('dc-category-manage')));
        await _settle(tester);
        // dc-category 镜头：分类管理是**整页**（返回 + 标题 +「完成」），
        // 不再是 AlertDialog。
        expect(find.byKey(const Key('dc-category-name-input')), findsNothing);
        expect(find.byKey(const Key('dc-category-add')), findsOneWidget);
        expect(find.byType(AlertDialog), findsNothing, reason: '整页化后无弹层');
        expect(find.byKey(const Key('dc-category-done')), findsOneWidget);
        final pageTitleFinder = find.descendant(
          of: find.byType(DataCenterAppBar),
          matching: find.text('物品分类'),
        );
        expect(pageTitleFinder, findsOneWidget);
        final categoryRow = find.byKey(const Key('dc-category-row-c_snack'));
        expect(categoryRow, findsOneWidget);
        expect(tester.getSize(categoryRow).height, greaterThanOrEqualTo(44));
        final pageTitleStyle = tester.widget<Text>(pageTitleFinder).style;
        expect(
          pageTitleStyle!.fontSize,
          AppFontScale.h1.size,
          reason: '整页顶栏标题 18/600（appBarTheme / h1）',
        );
        expect(pageTitleStyle.fontFamilyFallback, AppFontScale.sansStack);
        final manageButton = tester.widget<TextButton>(
          find.byKey(const Key('dc-category-add')),
        );
        expect(manageButton.onPressed, isNotNull);
        expect(
          tester.getSize(find.byKey(const Key('dc-category-add'))).height,
          greaterThanOrEqualTo(44),
        );
        await tester.tap(find.text('完成'));
        await _settle(tester);
        expect(find.byKey(const Key('dc-category-done')), findsNothing);
        expect(
          (await container.read(expiryRepositoryProvider).categories()).length,
          3,
          reason: '返回取消不写分类变更',
        );
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('新增分类：chips 与表单选项同步出现；空输入禁用；超长 / 重名就地拒绝；'
        'trim 后落库', (tester) async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(
          _mainEnvelope(
            items: <Map<String, dynamic>>[
              _item(id: 'it_2', name: '薯片', cat: 'c_snack'),
            ],
          ),
        ),
      );
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(session)],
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
      await tester.tap(find.byKey(const Key('dc-search-toggle')));
      await _settle(tester);
      expect(find.text('管理分类'), findsOneWidget);

      await _openManager(tester);
      expect(find.text('物品分类'), findsOneWidget);
      // 既有三行都在（默认分类 + 自建分类一并可见）。
      expect(find.text('食品'), findsWidgets);
      expect(find.byKey(const Key('dc-category-row-c_snack')), findsOneWidget);

      // 新增 → 空输入禁用确认（其余校验以仓储为唯一来源）。
      await tester.tap(find.byKey(const Key('dc-category-add')));
      await _settle(tester);
      expect(
        tester
            .widget<TextButton>(find.byKey(const Key('dc-category-save')))
            .onPressed,
        isNull,
        reason: '空输入禁用确认',
      );
      await tester.enterText(
        find.byKey(const Key('dc-category-name-input')),
        '   ',
      );
      await _settle(tester);
      expect(
        tester
            .widget<TextButton>(find.byKey(const Key('dc-category-save')))
            .onPressed,
        isNull,
        reason: '只含空格也按空名拒绝',
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('dc-category-name-input')))
            .controller!
            .text,
        '   ',
        reason: '拒绝后保留原输入',
      );

      // 超 10 字 → 仓储文案就地透传，弹层不关、输入保留。
      await tester.enterText(
        find.byKey(const Key('dc-category-name-input')),
        '一二三四五六七八九十一',
      );
      await _settle(tester);
      await tester.tap(find.byKey(const Key('dc-category-save')));
      await _settle(tester);
      expect(find.text('分类名要是 1 到 10 个字。'), findsOneWidget);
      expect(
        find.byKey(const Key('dc-category-name-input')),
        findsOneWidget,
        reason: '失败弹层不关，输入保留',
      );

      // 重名 → 就地拒绝。
      await tester.enterText(
        find.byKey(const Key('dc-category-name-input')),
        '食品',
      );
      await _settle(tester);
      await tester.tap(find.byKey(const Key('dc-category-save')));
      await _settle(tester);
      expect(find.text('已经有同名的分类了。'), findsOneWidget);

      // 首尾空白 trim 后成功落库（输入弹层关闭）。
      await tester.enterText(
        find.byKey(const Key('dc-category-name-input')),
        '  饲料  ',
      );
      await _settle(tester);
      await tester.tap(find.byKey(const Key('dc-category-save')));
      await _settle(tester);
      expect(find.byKey(const Key('dc-category-name-input')), findsNothing);

      // ⚠️ dc-category 改为**整页路由**（opaque MaterialPageRoute，
      //   module_list_page._openCategoryManager）→ 弹层开着时底下列表路由
      //   被收进 Offstage，页面 chip 不进查找树：此刻只有管理行一处「饲料」。
      //   页面 chip 的同步证据在关闭后（下方 findsOneWidget）+ 仓储落库核对。
      expect(find.text('饲料'), findsOneWidget);
      final names =
          (await container.read(expiryRepositoryProvider).categories())
              .map((category) => category.name)
              .toList();
      expect(names, contains('饲料'), reason: 'trim 后落库');

      await _closeManager(tester);
      // 弹层关闭后只剩页面 chip。
      expect(find.text('饲料'), findsOneWidget);

      // 表单联动：新增分类出现在表单分类选项里，可选为当前值。
      await tester.tap(find.byKey(const Key('dc-add')));
      await _settle(tester);
      await tester.tap(find.text('未分类'));
      await _settle(tester);
      expect(find.text('饲料'), findsOneWidget, reason: '表单分类选项含新分类');
      await tester.tap(find.text('饲料'));
      await _settle(tester);
      expect(find.text('饲料'), findsOneWidget, reason: '选为当前值');
    });

    testWidgets('改名：chips / 仓储分类名 / 物品展示名同步（读取时派生）', (tester) async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(
          _mainEnvelope(
            items: <Map<String, dynamic>>[
              _item(id: 'it_2', name: '薯片', cat: 'c_snack'),
            ],
          ),
        ),
      );
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(session)],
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
      await tester.tap(find.byKey(const Key('dc-search-toggle')));
      await _settle(tester);

      await _openManager(tester);
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('dc-category-row-c_snack')),
          matching: find.text('改名'),
        ),
      );
      await _settle(tester);
      // 输入预填当前名 → 改为新名。
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('dc-category-name-input')))
            .controller!
            .text,
        '零食',
      );
      await tester.enterText(
        find.byKey(const Key('dc-category-name-input')),
        '膨化食品',
      );
      await _settle(tester);
      await tester.tap(find.byKey(const Key('dc-category-save')));
      await _settle(tester);

      final names =
          (await container.read(expiryRepositoryProvider).categories())
              .map((category) => category.name)
              .toList();
      expect(names, contains('膨化食品'));
      expect(names, isNot(contains('零食')));
      // 物品本身不改：分类名读取时派生 → 展示名自动跟随。
      final record = await container
          .read(expiryRepositoryProvider)
          .find('it_2');
      expect(record, isNotNull);
      expect(record!.categoryId, 'c_snack');
      expect(record.categoryName, '膨化食品', reason: '展示名派生自动跟随');

      await _closeManager(tester);
      expect(find.text('膨化食品'), findsWidgets, reason: 'chip 与行标签都改名');
      expect(find.textContaining('零食'), findsNothing);
    });

    testWidgets('items-categories：管理页计数正确，新增分类返回仍停原分类筛选', (tester) async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(
          _mainEnvelope(
            items: <Map<String, dynamic>>[
              _item(id: 'it_1', name: '牛奶', cat: 'c_food'),
              _item(id: 'it_2', name: '薯片', cat: 'c_snack'),
              _item(id: 'it_3', name: '可乐', cat: 'c_food'),
            ],
          ),
        ),
      );
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(session)],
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
      await tester.tap(find.byKey(const Key('dc-search-toggle')));
      await _settle(tester);

      final snackChip = find.ancestor(
        of: find.text('零食'),
        matching: find.byType(DataCenterChip),
      );
      await tester.tap(snackChip.first);
      await _settle(tester);
      expect(find.text('薯片'), findsOneWidget);
      expect(find.text('牛奶'), findsNothing);

      await _openManager(tester);
      expect(
        find.descendant(
          of: find.byKey(const Key('dc-category-row-c_food')),
          matching: find.textContaining('2 件'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('dc-category-row-c_snack')),
          matching: find.textContaining('1 件'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('dc-category-add')));
      await _settle(tester);
      await tester.enterText(
        find.byKey(const Key('dc-category-name-input')),
        '饮料',
      );
      await _settle(tester);
      await tester.tap(find.byKey(const Key('dc-category-save')));
      await _settle(tester);
      expect(find.text('饮料'), findsOneWidget);
      expect(find.text('0 件'), findsWidgets);

      await _closeManager(tester);
      expect(find.text('薯片'), findsOneWidget);
      expect(find.text('牛奶'), findsNothing, reason: '返回后仍停在原分类筛选');
    });

    testWidgets('items-category-edit：两详情与筛选同步改名，保存失败后均保持旧值', (tester) async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(
          _mainEnvelope(
            items: <Map<String, dynamic>>[
              _item(id: 'it_1', name: '牛奶', cat: 'c_snack'),
              _item(id: 'it_2', name: '薯片', cat: 'c_snack'),
            ],
          ),
        ),
      );
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(session)],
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
      await tester.tap(find.byKey(const Key('dc-search-toggle')));
      await _settle(tester);

      Future<void> rename(String value) async {
        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('dc-category-row-c_snack')),
            matching: find.text('改名'),
          ),
        );
        await _settle(tester);
        expect(
          tester
              .widget<TextField>(
                find.byKey(const Key('dc-category-name-input')),
              )
              .controller!
              .text,
          '零食',
        );
        await tester.enterText(
          find.byKey(const Key('dc-category-name-input')),
          value,
        );
        await _settle(tester);
        await tester.tap(find.byKey(const Key('dc-category-save')));
        await _settle(tester);
      }

      Future<void> expectBothDetailsShow(String name) async {
        for (final title in <String>['牛奶', '薯片']) {
          await tester.tap(find.text(title));
          await _settle(tester);
          expect(find.text(name), findsWidgets);
          await tester.binding.handlePopRoute();
          await _settle(tester);
        }
      }

      await _openManager(tester);
      await rename('膨化食品');
      await _closeManager(tester);

      final chip = find.ancestor(
        of: find.text('膨化食品'),
        matching: find.byType(DataCenterChip),
      );
      await tester.tap(chip.first);
      await _settle(tester);
      expect(find.text('牛奶'), findsOneWidget);
      expect(find.text('薯片'), findsOneWidget);
      await expectBothDetailsShow('膨化食品');

      store.failWriteKeys.add(StorageKeys.main);
      await _openManager(tester);
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('dc-category-row-c_snack')),
          matching: find.text('改名'),
        ),
      );
      await _settle(tester);
      await tester.enterText(
        find.byKey(const Key('dc-category-name-input')),
        '新名称',
      );
      await _settle(tester);
      await tester.tap(find.byKey(const Key('dc-category-save')));
      await _settle(tester);
      expect(find.text('保存失败，这条没能记上。'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('dc-category-name-input')))
            .controller!
            .text,
        '新名称',
        reason: '保存失败保留输入供重试',
      );
      await tester.tap(find.text('取消'));
      await _settle(tester);
      await _closeManager(tester);

      expect(find.text('膨化食品'), findsWidgets);
      expect(find.text('新名称'), findsNothing);
      expect(find.text('牛奶'), findsOneWidget);
      expect(find.text('薯片'), findsOneWidget);
      await expectBothDetailsShow('膨化食品');
    });
  });

  group('S11-5 · 删分类不删物（CC-0248：物品迁入指定分类）', () {
    testWidgets('先迁移后删类：确认连带说明带件数；取消零变更；已处理件同样保留；'
        '筛选停在已删分类 → 关闭弹层回「全部分类」', (tester) async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(
          _mainEnvelope(
            items: <Map<String, dynamic>>[
              _item(id: 'it_1', name: '牛奶', cat: 'c_food'),
              _item(id: 'it_2', name: '薯片', cat: 'c_snack'),
              _item(id: 'it_3', name: '火腿肠', cat: 'c_snack', handledAtMs: '1'),
            ],
          ),
        ),
      );
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(session)],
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
      await tester.tap(find.byKey(const Key('dc-search-toggle')));
      await _settle(tester);

      // 先把筛选停在「零食」上（验证删除后的筛选对账）。
      // ⚠️ 「零食」同时出现在筛选 chip 与物品行标签上 → 点 chip 那一个。
      await tester.tap(
        find
            .ancestor(
              of: find.text('零食'),
              matching: find.byType(DataCenterChip),
            )
            .first,
      );
      await _settle(tester);
      expect(find.text('薯片'), findsOneWidget);
      expect(find.text('牛奶'), findsNothing);

      await tester.tap(find.byKey(const Key('dc-category-manage')));
      await _settle(tester);

      Future<void> tapDelete() async {
        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('dc-category-row-c_snack')),
            matching: find.text('删除'),
          ),
        );
        await _settle(tester);
      }

      // 第一段：**先选迁入分类**（原型 items-category-delete-confirm）。
      await tapDelete();
      expect(find.text('迁入哪个分类？'), findsOneWidget);
      expect(find.text('删除「零食」前，把 2 件物品迁到下面一个分类。未选择时不能删除。'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(
              find.byKey(const Key('dc-category-migrate-confirm')),
            )
            .onPressed,
        isNull,
        reason: '未选迁入目标时不能确认删除',
      );
      expect(find.text('删除「零食」？'), findsNothing, reason: '还没到强确认');

      // 取消迁入 → 分类与物品都零变更。
      await tester.tap(find.byKey(const Key('dc-category-migrate-cancel')));
      await _settle(tester);
      expect(
        await container.read(expiryRepositoryProvider).find('it_2'),
        isNotNull,
      );
      expect(
        (await container.read(expiryRepositoryProvider).categories()).any(
          (category) => category.id == 'c_snack',
        ),
        isTrue,
        reason: '取消零变更',
      );

      // 第二段：选「食品」→ 强确认说明迁入目标与件数 → 取消零变更。
      await tapDelete();
      await tester.tap(find.byKey(const Key('dc-category-migrate-c_food')));
      await _settle(tester);
      await tester.tap(find.byKey(const Key('dc-category-migrate-confirm')));
      await _settle(tester);

      expect(find.text('删除「零食」？'), findsOneWidget);
      expect(find.text('将删除分类「零食」。'), findsOneWidget);
      expect(find.text('分类下的 2 件物品会迁到「食品」，物品本身不删除。'), findsOneWidget);
      expect(find.text('此操作不可撤销。'), findsOneWidget);
      final initialCancel = tester.widget<TextButton>(
        find.byKey(const Key('strong-confirm-cancel')),
      );
      final initialConfirm = tester.widget<OutlinedButton>(
        find.byKey(const Key('dc-category-delete-confirm')),
      );
      expect(tester.binding.focusManager.primaryFocus, initialCancel.focusNode);
      expect(initialConfirm.autofocus, isFalse);
      expect(initialConfirm.focusNode!.hasFocus, isFalse);

      await tester.tap(find.text('取消'));
      await _settle(tester);
      expect(
        await container.read(expiryRepositoryProvider).find('it_2'),
        isNotNull,
      );
      expect(
        (await container.read(expiryRepositoryProvider).categories()).any(
          (category) => category.id == 'c_snack',
        ),
        isTrue,
        reason: '强确认取消时分类零变更',
      );

      // 第三段：系统返回取消（在迁入对话框上）→ 同样零变更。
      final managerReturnSemantics = tester.ensureSemantics();
      final managerReturn = tester.widget<TextButton>(
        find.byKey(const Key('dc-category-done')),
      );
      await tapDelete();
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.text('迁入哪个分类？'), findsNothing);
      expect(managerReturn.focusNode!.hasPrimaryFocus, isTrue);
      expect(
        await container.read(expiryRepositoryProvider).find('it_2'),
        isNotNull,
        reason: '系统返回取消时物品零变更',
      );
      expect(
        (await container.read(expiryRepositoryProvider).categories()).any(
          (category) => category.id == 'c_snack',
        ),
        isTrue,
        reason: '系统返回取消时分类零变更',
      );
      managerReturnSemantics.dispose();

      // 第四段：完整走完 → 物品迁到「食品」，原分类消失，物品不删。
      await tapDelete();
      await tester.tap(find.byKey(const Key('dc-category-migrate-c_food')));
      await _settle(tester);
      await tester.tap(find.byKey(const Key('dc-category-migrate-confirm')));
      await _settle(tester);
      await tester.tap(find.byKey(const Key('dc-category-delete-confirm')));
      await _settle(tester);

      final repo = container.read(expiryRepositoryProvider);
      expect(
        (await repo.categories()).any((category) => category.id == 'c_snack'),
        isFalse,
        reason: '分类已删',
      );
      final kept = await repo.list(includeHandled: true);
      expect(kept, hasLength(3), reason: '三件物品都保留（不删物）');
      final chips = await repo.find('it_2');
      expect(chips!.categoryId, 'c_food', reason: '迁到「食品」');
      expect(chips.categoryName, '食品');
      final handled = await repo.find('it_3');
      expect(handled!.categoryId, 'c_food', reason: '已处理件同样迁移保留');
      expect(handled.handledAt, isNotNull, reason: '已处理位不被动');

      // 管理行已消失（chips 行的「零食」也随之消失）。
      expect(find.byKey(const Key('dc-category-row-c_snack')), findsNothing);
      expect(find.text('零食'), findsNothing);

      await _closeManager(tester);
      // 筛选对账：原筛选分类已删 → 回「全部分类」，牛奶重新可见。
      expect(find.text('牛奶'), findsOneWidget);
      expect(find.text('薯片'), findsOneWidget);
      // dc 行副行 =「分类 · 到期 日期」→ 迁移后如实写「食品」。
      expect(find.textContaining('食品'), findsWidgets, reason: '行副行如实显示迁入后的分类');

      // 已处理件仍在台账里（经「已处理」chip 可见）。
      await tester.tap(find.text('已处理'));
      await _settle(tester);
      expect(find.text('火腿肠'), findsOneWidget);
      expect(find.text('薯片'), findsNothing, reason: '未处理件不混在已处理列表');
    });

    testWidgets('默认分类不可删：拒绝文案原样透传，分类与物品不动', (tester) async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(
          _mainEnvelope(
            items: <Map<String, dynamic>>[
              _item(id: 'it_1', name: '牛奶', cat: 'c_food'),
            ],
          ),
        ),
      );
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(session)],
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
      await tester.tap(find.byKey(const Key('dc-search-toggle')));
      await _settle(tester);

      await _openManager(tester);
      // ⚠️ dc-category 镜头：默认分类行不给改名 / 删除链接，就地标
      //   「· 默认分类不可删除」（失败路径前置到不可点，数据不会被先清）。
      final defaultRowFinder = find.byKey(const Key('dc-category-row-c_food'));
      expect(
        find.descendant(
          of: defaultRowFinder,
          matching: find.textContaining('默认分类不可删除'),
        ),
        findsOneWidget,
        reason: '默认分类行就地标注（dc-category 镜头）',
      );
      expect(
        find.descendant(of: defaultRowFinder, matching: find.text('删除')),
        findsNothing,
        reason: '默认分类不给删除链接',
      );
      expect(
        find.descendant(of: defaultRowFinder, matching: find.text('改名')),
        findsNothing,
        reason: '默认分类不给改名链接',
      );
      expect(find.text('删除「食品」？'), findsNothing, reason: '不进强确认');
      expect(
        find.byKey(const Key('dc-category-row-c_food')),
        findsOneWidget,
        reason: '分类还在',
      );
      // 计数：默认分类下 1 件（dc-category「N 件」）。
      expect(
        find.descendant(
          of: defaultRowFinder,
          matching: find.textContaining('1 件'),
        ),
        findsOneWidget,
      );
      final record = await container
          .read(expiryRepositoryProvider)
          .find('it_1');
      expect(record!.categoryId, 'c_food', reason: '物品归类不动');
      expect(record.categoryName, '食品');

      await _closeManager(tester);
    });
  });

  group('S11-5 · 表单归类联动（编辑物品换分类落库）', () {
    testWidgets('CC-0246 在编辑提交前排入删除，表单保留输入并提示物品已不在', (tester) async {
      final store = FakeRawStore()
        ..seed(
          StorageKeys.main,
          jsonEncode(
            _mainEnvelope(
              items: [_item(id: 'it_2', name: '薯片', cat: 'c_snack')],
            ),
          ),
        );
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(session)],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: ModuleFormPage(module: DataCenterModule.expiry, id: 'it_2'),
          ),
        ),
      );
      await _settle(tester);
      await tester.enterText(find.byType(TextField).first, '薯片新名称');
      final release = Completer<void>();
      final queue = session.service.queue.submit(() => release.future);
      final repo = container.read(expiryRepositoryProvider);
      final removed = repo.remove('it_2');
      await tester.tap(find.byKey(const Key('dc-form-save')));
      await tester.pump();
      release.complete();
      await queue;
      expect(await removed, isTrue);
      await _settle(tester);
      expect(find.textContaining('物品已经不在'), findsOneWidget);
      expect(find.text('薯片新名称'), findsOneWidget);
      expect(await repo.find('it_2'), isNull);
    });

    testWidgets('编辑物品选另一分类保存 → categoryId / categoryName 落库', (tester) async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(
          _mainEnvelope(
            items: <Map<String, dynamic>>[
              _item(id: 'it_2', name: '薯片', cat: 'c_snack'),
            ],
          ),
        ),
      );
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(session)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            // ⚠️ 直推编辑表单（到期日预填 → 不碰日历选择器；同 S10-4 先例）。
            home: ModuleFormPage(module: DataCenterModule.expiry, id: 'it_2'),
          ),
        ),
      );
      await _settle(tester);

      // 当前分类显示「零食」→ 换成「食品」。
      await tester.tap(find.text('零食'));
      await _settle(tester);
      await tester.tap(find.text('食品'));
      await _settle(tester);
      expect(find.text('食品'), findsOneWidget);

      // 保存（编辑态日期已预填；同模式 → 不弹隐藏组确认）。
      // ⚠️ dc-form 双保存入口 → 用底部主钮的 key 定位，语义不变。
      store.readLog.clear();
      await tester.tap(find.byKey(const Key('dc-form-save')));
      await _settle(tester);
      expect(store.readLog, isNot(contains('record-image-cleanup')));

      final record = await container
          .read(expiryRepositoryProvider)
          .find('it_2');
      expect(record!.categoryId, 'c_food');
      expect(record.categoryName, '食品');
      expect(record.name, '薯片');
      expect(record.directExpiryDate, '2099-01-01', reason: '到期组不被动');
    });
  });
}
