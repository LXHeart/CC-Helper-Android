// ============================================================================
// test/data_center/record_list_paging_test.dart —— 设置 · 列表显示 + 八类共享分页
// ----------------------------------------------------------------------------
// 依据：原型 `recordListSettings`（默认 10 行、1–100、分页开）
//       + 开发手册 §3.3 的样本表（0、1、10、11、20、21 条 / 删除末页最后一条 /
//         101 条改 100 后关闭分页）
//       + 136 项表 `settings-record-list` 行的操作与预期
//
// 【覆盖】
//   · resolveRecordListSettings：缺键 / 非 JSON / 行数越界 / 开关非布尔 → 整条
//     目回默认（不猜半截值）；
//   · 设置页 · 列表显示：空、0、101、2.5 就地拦截并保留输入；1 与 100 保存
//     成功并落盘；返回不写盘；
//   · 列表切片：10 行一页、页数按完整查询算、删除末页最后一条回上一有效页、
//     关闭分页后可滚到全部记录。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/commands/habit_commands.dart';
import 'package:cc_helper_app/agent/commands/notes_commands.dart';
import 'package:cc_helper_app/agent/commands/schedule_commands.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/data_center/data_center_controller.dart'
    show ledgerRepositoryProvider;
import 'package:cc_helper_app/core_logic/core/core.dart'
    show coreToIso, coreToday, setDB;
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/settings/record_list_page.dart';
import 'package:cc_helper_app/settings/settings_controller.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart'
    show secureSecretStoreProvider;
import 'package:cc_helper_app/settings/settings_models.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/theme/theme_preferences.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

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

/// 本月 1 日的业务日期键（账目按业务月份归属）。
String _monthDateKey() {
  final today = coreToday();
  return '${today.year.toString().padLeft(4, '0')}-'
      '${today.month.toString().padLeft(2, '0')}-01';
}

Map<String, dynamic> _ledger(int index, String dateKey) => <String, dynamic>{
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

/// 造一条体重记录（跨 11 天，列表按新到旧分组）。
Map<String, dynamic> _weight(int index, String dateKey) => <String, dynamic>{
  'id': 'w_$index',
  'weightG': 60000 + index * 100,
  'unit': 'kg',
  'date': dateKey,
  'note': '',
  'source': 'manual',
  'edited': false,
  'createdAt': index,
};

/// 只落账目集合的最小主信封（其余模块留空）。
String _envelopeWithLedger(List<Map<String, dynamic>> ledger) =>
    jsonEncode(<String, dynamic>{
      'schemaVersion': 5,
      'threshold': 7,
      'notify': true,
      'dnd': false,
      'analytics': true,
      'continuousMode': true,
      'categories': <dynamic>[
        {'id': 'dairy', 'name': '乳品', 'def': false},
      ],
      'items': <dynamic>[],
      'weights': <dynamic>[],
      'ledgerEntries': ledger,
      'weightSettings': <String, dynamic>{'unit': 'kg'},
      'deviceId': 'd-test0001',
      'lastCategory': null,
      'lastShelfByCat': <String, dynamic>{},
    });

Future<StorageSession> _sessionWithWeights(int count) async {
  final store = FakeRawStore();
  final today = coreToday();
  store.seed(
    StorageKeys.main,
    jsonEncode(<String, dynamic>{
      'schemaVersion': 5,
      'threshold': 7,
      'notify': true,
      'dnd': false,
      'analytics': true,
      'continuousMode': true,
      'categories': <dynamic>[],
      'items': <dynamic>[],
      'weights': <dynamic>[
        for (var i = 1; i <= count; i++)
          _weight(
            i,
            coreToIso(DateTime(today.year, today.month, today.day - i + 1)),
          ),
      ],
      'ledgerEntries': <dynamic>[],
      'weightSettings': <String, dynamic>{'unit': 'kg'},
      'deviceId': 'd-test0001',
      'lastCategory': null,
      'lastShelfByCat': <String, dynamic>{},
    }),
  );
  return _buildSession(store);
}

Future<StorageSession> _sessionWithLedger(int count) async {
  final store = FakeRawStore();
  final dateKey = _monthDateKey();
  store.seed(
    StorageKeys.main,
    _envelopeWithLedger(<Map<String, dynamic>>[
      for (var i = 1; i <= count; i++) _ledger(i, dateKey),
    ]),
  );
  return _buildSession(store);
}

Future<StorageSession> _sessionWithModuleRecords(
  DataCenterModule module,
  int count,
) async {
  final store = FakeRawStore()
    ..seed(StorageKeys.main, _envelopeWithLedger(<Map<String, dynamic>>[]));
  final session = await _buildSession(store);
  for (var index = 1; index <= count; index++) {
    switch (module) {
      case DataCenterModule.expiry:
        await PersistedExpiryRepository(session: session).add(
          ExpiryRecord(
            id: 'it_$index',
            name: '物品$index',
            categoryId: 'dairy',
            categoryName: '乳品',
            directExpiryDate: '2026-12-${index.toString().padLeft(2, '0')}',
          ),
        );
      case DataCenterModule.ledger:
        await PersistedLedgerRepository(session: session).add(
          LedgerRecord(
            id: 'led_$index',
            amountCents: 1000 + index,
            direction: LedgerDirection.out,
            categoryId: 'food',
            categoryName: '餐饮',
            dateKey: '2026-12-01',
            note: '第$index笔',
          ),
        );
      case DataCenterModule.todo:
        await PersistedTodoRepository(session: session).add(
          TodoRecord(
            id: 'todo_$index',
            title: '待办$index',
            dueDate: coreToIso(coreToday()),
          ),
        );
      case DataCenterModule.weight:
        await PersistedWeightRepository(session: session).add(
          WeightEntry(
            id: 'weight_$index',
            grams: 60000 + index * 100,
            dateKey: '2026-12-01',
            unit: 'kg',
          ),
        );
      case DataCenterModule.notes:
        final outcome = await NotesCommands(session.service.notesStore)
            .add(title: '笔记$index', body: '正文$index');
        expect(outcome.ok, isTrue);
      case DataCenterModule.habits:
        final outcome = await HabitsCommands(session.service.habitsStore)
            .create(name: '习惯$index');
        expect(outcome.ok, isTrue);
      case DataCenterModule.schedule:
        final outcome = await ScheduleCommands(session.service.scheduleStore)
            .add(title: '日程$index', startDate: '2026-12-01');
        expect(outcome.ok, isTrue);
      case DataCenterModule.sleep:
        await PersistedSleepRepository(session: session).add(
          SleepEntry(
            id: 'sleep_$index',
            dateKey: '2026-12-01',
            bedtime: '23:00',
            wakeTime: '07:00',
            minutes: 480,
            note: '第$index晚',
          ),
        );
    }
  }
  return session;
}

Widget _listApp(StorageSession session, {RecordListSettings? settings}) {
  return ProviderScope(
    overrides: [
      storageSessionProvider.overrideWithValue(session),
      if (settings != null)
        recordListSettingsProvider.overrideWithValue(settings),
    ],
    child: MaterialApp(
      theme: buildTheme(AppTokens.light),
      home: const ModuleListPage(module: DataCenterModule.ledger),
    ),
  );
}

/// 滚到列表尾部：分页条与计数现在是列表的最后一项（跟着滚），不占固定高度。
Future<void> _revealFooter(WidgetTester tester, {bool settle = true}) async {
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
  if (settle) await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('列表显示 · 偏好解析（唯一口径）', () {
    test('缺键 / 空串 → 默认 10 行 + 分页开', () {
      expect(resolveRecordListSettings(null), RecordListSettings.defaults);
      expect(resolveRecordListSettings(''), RecordListSettings.defaults);
      expect(RecordListSettings.defaults.rowsPerPage, 10);
      expect(RecordListSettings.defaults.paginated, isTrue);
    });

    test('合法值原样读回', () {
      final settings = resolveRecordListSettings(
        '{"rowsPerPage":100,"paginated":false}',
      );
      expect(settings.rowsPerPage, 100);
      expect(settings.paginated, isFalse);
    });

    test('非 JSON / 越界行数 / 开关非布尔 → 整条目回默认（不猜半截）', () {
      expect(
        resolveRecordListSettings('not json'),
        RecordListSettings.defaults,
        reason: '非 JSON 回默认',
      );
      expect(
        resolveRecordListSettings('{"rowsPerPage":0,"paginated":true}'),
        RecordListSettings.defaults,
        reason: '行数 0 越界',
      );
      expect(
        resolveRecordListSettings('{"rowsPerPage":101,"paginated":true}'),
        RecordListSettings.defaults,
        reason: '行数 101 越界',
      );
      expect(
        resolveRecordListSettings('{"rowsPerPage":10.5,"paginated":true}'),
        RecordListSettings.defaults,
        reason: '行数不是整数',
      );
      expect(
        resolveRecordListSettings('{"rowsPerPage":10,"paginated":"yes"}'),
        RecordListSettings.defaults,
        reason: '开关不是布尔',
      );
    });

    test('provider 冷启读回持久值，脏值回默认', () async {
      final container = ProviderContainer(
        overrides: [
          settingsPrefsProvider.overrideWith(
            (Ref ref) async => MemorySettingsPrefs(<String, Object>{
              SettingsPrefKeys.recordListSettings:
                  '{"rowsPerPage":25,"paginated":false}',
            }),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(settingsPrefsProvider.future);
      expect(container.read(recordListSettingsProvider).rowsPerPage, 25);
      expect(container.read(recordListSettingsProvider).paginated, isFalse);
    });
  });

  group('设置页 · 列表显示', () {
    Future<void> pump(WidgetTester tester, MemorySettingsPrefs prefs) async {
      final session = await _buildSession(FakeRawStore());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(session),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
            themePrefsProvider.overrideWith(
              (Ref ref) async => MemoryThemePrefs(),
            ),
            settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
          ],
          child: MaterialApp(
            theme: buildTheme(AppTokens.light),
            home: const RecordListPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('默认值 = 10 行 + 分页开，说明文案在', (tester) async {
      await pump(tester, MemorySettingsPrefs());
      expect(find.text('每页显示行数'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('record-list-rows')))
            .controller!
            .text,
        '10',
      );
      expect(
        tester
            .widget<Switch>(find.byKey(const Key('record-list-paginated')))
            .value,
        isTrue,
      );
      expect(find.text('设置数据列表每页显示数量与是否启用分页。默认每页 10 条记录。'), findsOneWidget);
    });

    testWidgets('空、0、101、小数就地拦截并保留输入', (tester) async {
      final prefs = MemorySettingsPrefs();
      await pump(tester, prefs);
      for (final raw in <String>['', '0', '101', '2.5']) {
        await tester.enterText(find.byKey(const Key('record-list-rows')), raw);
        await tester.tap(find.byKey(const Key('record-list-save')));
        await tester.pumpAndSettle();
        expect(
          find.text('请输入 1–100 的整数。'),
          findsOneWidget,
          reason: '「$raw」应就地报错',
        );
        expect(
          tester
              .widget<TextField>(find.byKey(const Key('record-list-rows')))
              .controller!
              .text,
          raw,
          reason: '拒绝后保留输入',
        );
        expect(
          prefs.getString(SettingsPrefKeys.recordListSettings),
          isNull,
          reason: '「$raw」不落盘',
        );
      }
    });

    testWidgets('保存 1 与 100 成功落盘，关闭分页一并写入', (tester) async {
      final prefs = MemorySettingsPrefs();
      await pump(tester, prefs);

      await tester.enterText(find.byKey(const Key('record-list-rows')), '1');
      await tester.tap(find.byKey(const Key('record-list-save')));
      await tester.pumpAndSettle();
      expect(find.text('已保存，列表按新设置显示。'), findsOneWidget);
      expect(
        resolveRecordListSettings(
          prefs.getString(SettingsPrefKeys.recordListSettings),
        ).rowsPerPage,
        1,
      );

      await tester.tap(find.byKey(const Key('record-list-paginated')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('record-list-rows')), '100');
      await tester.tap(find.byKey(const Key('record-list-save')));
      await tester.pumpAndSettle();
      final saved = resolveRecordListSettings(
        prefs.getString(SettingsPrefKeys.recordListSettings),
      );
      expect(saved.rowsPerPage, 100);
      expect(saved.paginated, isFalse, reason: '两项同一次提交');
    });

    testWidgets('改完直接返回 → 不写盘（返回 = 取消）', (tester) async {
      final prefs = MemorySettingsPrefs();
      await pump(tester, prefs);
      await tester.enterText(find.byKey(const Key('record-list-rows')), '42');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('返回不保存本次改动。'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('返回不保存本次改动。'), findsOneWidget);
      expect(prefs.getString(SettingsPrefKeys.recordListSettings), isNull);
    });
  });

  group('共享列表 · 分页切片', () {
    testWidgets('0 条 → 空态且没有分页条', (tester) async {
      final session = await _sessionWithLedger(0);
      await tester.pumpWidget(_listApp(session));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dc-empty')), findsOneWidget);
      expect(find.byKey(const Key('dc-pager')), findsNothing);
      expect(
        find.byKey(const Key('dc-list-count')),
        findsNothing,
        reason: '空态不报条数',
      );
    });

    testWidgets('1 条 → 只有一页，不显示分页条', (tester) async {
      final session = await _sessionWithLedger(1);
      await tester.pumpWidget(_listApp(session));
      await tester.pumpAndSettle();
      await _revealFooter(tester);
      expect(find.byKey(const Key('dc-pager')), findsNothing);
      expect(find.text('第 1/1 页 · 共 1 条'), findsOneWidget);
    });

    testWidgets('10 条 → 正好一页，不显示分页条', (tester) async {
      final session = await _sessionWithLedger(10);
      await tester.pumpWidget(_listApp(session));
      await tester.pumpAndSettle();
      await _revealFooter(tester);
      expect(find.byKey(const Key('dc-pager')), findsNothing);
      expect(find.text('第 1/1 页 · 共 10 条'), findsOneWidget);
    });

    testWidgets('11 条 → 两页，第二页只见第 11 条', (tester) async {
      final session = await _sessionWithLedger(11);
      await tester.pumpWidget(_listApp(session));
      await tester.pumpAndSettle();
      expect(find.text('第1笔'), findsNothing, reason: '最旧那条在第 2 页');
      await _revealFooter(tester);
      expect(find.text('第 1/2 页 · 共 11 条'), findsOneWidget);

      await tester.tap(find.byKey(const Key('dc-page-next')));
      await tester.pumpAndSettle();
      await _revealFooter(tester);
      expect(find.text('第 2/2 页 · 共 11 条'), findsOneWidget);
      expect(find.text('第1笔'), findsOneWidget);
      expect(find.text('第2笔'), findsNothing, reason: '第 2 页只剩 1 条');
      expect(
        tester
            .widget<ListView>(find.byKey(const Key('data-center-list')))
            .childrenDelegate
            .estimatedChildCount,
        1,
        reason: '末页 1 条，汇总与页脚固定在列表外',
      );
    });

    testWidgets('21 条第 3 页删除最后一条 → 回第 2 页', (tester) async {
      final session = await _sessionWithLedger(21);
      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(session)],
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
      await tester.pumpAndSettle();
      for (var i = 0; i < 2; i++) {
        await _revealFooter(tester);
        await tester.tap(find.byKey(const Key('dc-page-next')));
        await tester.pumpAndSettle();
      }
      await _revealFooter(tester);
      expect(find.text('第 3/3 页 · 共 21 条'), findsOneWidget);

      // 第 3 页最后一条 = 最旧的第 1 笔（列表按新到旧）。
      expect(
        await container.read(ledgerRepositoryProvider).remove('led_1'),
        isTrue,
      );
      await tester.pumpAndSettle();
      await _revealFooter(tester);

      expect(find.text('第 2/2 页 · 共 20 条'), findsOneWidget);
      expect(find.text('第1笔'), findsNothing, reason: '删掉的记录不再出现');
    });

    testWidgets('关闭分页 → 可滚到全部 21 条', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final session = await _sessionWithLedger(21);
      await tester.pumpWidget(
        _listApp(session, settings: const RecordListSettings(paginated: false)),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ListView>(find.byKey(const Key('data-center-list')))
            .childrenDelegate
            .estimatedChildCount,
        21,
        reason: '不分页 → 全部 21 条，汇总与页脚固定在列表外（同一份完整查询）',
      );
      await _revealFooter(tester);
      expect(find.byKey(const Key('dc-pager')), findsNothing);
      expect(find.text('共 21 条'), findsOneWidget);
    });

    testWidgets('320dp + 2 倍字号：分页条不溢出', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final session = await _sessionWithLedger(11);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(session)],
          child: MaterialApp(
            theme: buildTheme(AppTokens.light),
            builder: (BuildContext context, Widget? child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: const ModuleListPage(module: DataCenterModule.ledger),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _revealFooter(tester);
      expect(find.byKey(const Key('dc-pager')), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '窄屏大字号不溢出');
    });

    testWidgets('冷启读回偏好：25 行 + 不分页直接生效', (tester) async {
      final session = await _sessionWithLedger(30);
      final prefs = MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.recordListSettings:
            '{"rowsPerPage":25,"paginated":false}',
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(session),
            settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
          ],
          child: MaterialApp(
            theme: buildTheme(AppTokens.light),
            home: const ModuleListPage(module: DataCenterModule.ledger),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ListView>(find.byKey(const Key('data-center-list')))
            .childrenDelegate
            .estimatedChildCount,
        30,
        reason: '不分页 → 30 条，汇总与页脚固定在列表外',
      );
      await _revealFooter(tester);
      expect(find.text('共 30 条'), findsOneWidget);
      expect(find.byKey(const Key('dc-pager')), findsNothing);
    });

    testWidgets('分组模块（体重）同样按偏好分页', (tester) async {
      final session = await _sessionWithWeights(11);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(session)],
          child: MaterialApp(
            theme: buildTheme(AppTokens.light),
            home: const ModuleListPage(module: DataCenterModule.weight),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _revealFooter(tester);
      expect(find.text('第 1/2 页 · 共 11 条'), findsOneWidget);
      await tester.tap(find.byKey(const Key('dc-page-next')));
      await tester.pumpAndSettle();
      await _revealFooter(tester);
      expect(find.text('第 2/2 页 · 共 11 条'), findsOneWidget);
      expect(find.text('61.1 公斤'), findsOneWidget, reason: '第 2 页只剩最旧一条');
    });

    for (final module in DataCenterModule.values) {
      testWidgets('settings-record-list：${module.title}应用同一每页行数偏好', (
        tester,
      ) async {
        final session = await _sessionWithModuleRecords(module, 11);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              storageSessionProvider.overrideWithValue(session),
              recordListSettingsProvider.overrideWithValue(
                const RecordListSettings(rowsPerPage: 2, paginated: true),
              ),
            ],
            child: MaterialApp(
              theme: buildTheme(AppTokens.light),
              home: ModuleListPage(module: module),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await _revealFooter(tester);
        expect(find.text('第 1/6 页 · 共 11 条'), findsOneWidget);
        await tester.tap(find.byKey(const Key('dc-page-next')));
        await tester.pumpAndSettle();
        await _revealFooter(tester);
        expect(find.text('第 2/6 页 · 共 11 条'), findsOneWidget);
      });
    }
  });

  group('设置写入 · 控制器 → 信号源', () {
    test('setRecordListSettings 落盘并让 provider 立刻读到新值', () async {
      final prefs = MemorySettingsPrefs();
      final session = await _buildSession(FakeRawStore());
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
        ],
      );
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);
      expect(container.read(recordListSettingsProvider).rowsPerPage, 10);

      await container
          .read(settingsProvider.notifier)
          .setRecordListSettings(
            const RecordListSettings(rowsPerPage: 25, paginated: false),
          );
      expect(
        resolveRecordListSettings(
          prefs.getString(SettingsPrefKeys.recordListSettings),
        ),
        const RecordListSettings(rowsPerPage: 25, paginated: false),
        reason: '两项同一个版本化值',
      );
      expect(container.read(recordListSettingsProvider).rowsPerPage, 25);
      expect(container.read(recordListSettingsProvider).paginated, isFalse);
    });

    test('越界行数被拒：不落盘、不改信号源', () async {
      final prefs = MemorySettingsPrefs();
      final session = await _buildSession(FakeRawStore());
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
        ],
      );
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);

      await container
          .read(settingsProvider.notifier)
          .setRecordListSettings(const RecordListSettings(rowsPerPage: 101));
      expect(
        prefs.getString(SettingsPrefKeys.recordListSettings),
        isNull,
        reason: '越界不落盘',
      );
      expect(container.read(recordListSettingsProvider).rowsPerPage, 10);
    });
  });
}
