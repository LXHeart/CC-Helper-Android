import 'dart:async';

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/data_center/module_form_page.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/notify/todo_deep_link.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/today/schedule_preferences.dart';
import 'package:cc_helper_app/today/today_items.dart';
import 'package:cc_helper_app/today/today_page.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/tools/local_tools_page.dart';
import 'package:cc_helper_app/widgets/widget_preferences_signal.dart';
import 'package:cc_helper_app/widgets/widget_projection_engine.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';

class Gateway implements WidgetProjectionGateway {
  Gateway({this.coldTarget});
  final String? coldTarget;
  void Function(WidgetLaunchTarget)? onLaunch;
  int commits = 0;
  @override
  Future<bool> commit(String projectionJson) async {
    commits++;
    return true;
  }

  @override
  Future<void> configureHeadlessHandle(int rawHandle) async {}
  @override
  Future<String?> consumeLaunchTarget() async => coldTarget;
  @override
  void setLaunchHandler(void Function(WidgetLaunchTarget)? handler) =>
      onLaunch = handler;
}

class DeferredTodoStore extends FakeRawStore {
  Completer<void>? gate;

  @override
  Future<bool> write(String key, Object value) async {
    final result = await super.write(key, value);
    if (key == TodoStore.todoKey) await gate?.future;
    return result;
  }
}

Future<StorageSession> session([FakeRawStore? store]) async {
  final raw = store ?? FakeRawStore();
  final queue = SerialWriteQueue();
  final result = StorageSession(
    StorageService(
      rawStore: raw,
      queue: queue,
      todoStore: TodoStore(rawStore: raw, queue: queue),
    ),
  );
  await result.load();
  return result;
}

Future<WidgetProjectionEngineHandle> _installBeforeFirstFrame(
  WidgetTester tester,
  StorageSession storage,
  Gateway gateway,
) async {
  // 内存盘的串行事务在测试时钟里执行，时区通道在真实事件循环返回。
  // 用 idle 推进微任务，保留导航器尚未挂载的冷启动前提。
  final pending = installWidgetProjectionEngine(
    session: storage,
    gateway: gateway,
    configureHeadless: false,
    installLifecycleObserver: false,
  );
  await tester.idle();
  for (var i = 0; i < 100 && gateway.commits == 0; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.idle();
  }
  expect(gateway.commits, 1, reason: '首帧前首次投影已提交');
  final handle = await pending;
  addTearDown(handle.dispose);
  expect(handle.lastCommitAccepted, isTrue);
  return handle;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => setDB(null));

  test('legacy module/ID and typed range/new-record targets are distinct', () {
    expect(WidgetLaunchTarget.tryParse('todo:stable:id')!.rowId, 'stable:id');
    expect(
      WidgetLaunchTarget.tryParse('items')!.module,
      DataCenterModule.expiry,
    );
    final schedule = WidgetLaunchTarget.tryParse(
      'schedule?range=next7Days&grouping=date',
    )!;
    expect(schedule.scheduleRange, ScheduleRange.next7Days);
    expect(schedule.grouping, ScheduleGrouping.date);
    expect(schedule.rowId, isNull);
    expect(
      WidgetLaunchTarget.tryParse('schedule?grouping=followApp')!.grouping,
      isNull,
    );
    expect(
      WidgetLaunchTarget.tryParse('ledger?month=2026-12&direction=expense')!
          .ledgerMonth,
      '2026-12',
    );
    final daily = WidgetLaunchTarget.tryParse(
      'ledger?date=2026-12-07&direction=expense',
    )!;
    expect(daily.ledgerDate, '2026-12-07');
    expect(daily.ledgerDirection, LedgerDirection.out);
    for (final module in ['todo', 'ledger', 'notes']) {
      expect(
        WidgetLaunchTarget.tryParse('create?module=$module')!
            .createModule!
            .name,
        module,
      );
    }
    expect(WidgetLaunchTarget.tryParse('tools')!.moduleKey, 'tools');
  });

  test('invalid or ambiguous query payloads never become record IDs', () {
    for (final raw in [
      '',
      'unknown',
      'todo:',
      'todo?range=today',
      'todo:t1?x=1',
      'schedule?range=nextMonth',
      'schedule?grouping=bad',
      'schedule?range=today&range=undated',
      'schedule?unexpected=1',
      'ledger?month=2026-13&direction=expense',
      'ledger?month=2026-1&direction=expense',
      'ledger?date=2026-02-30&direction=expense',
      'ledger?date=2026-1-01&direction=expense',
      'ledger?date=2026-12-07&month=2026-12&direction=expense',
      'ledger?month=2026-12',
      'ledger?month=2026-12&direction=income',
      'create?module=habits',
      'create?module=todo&module=notes',
      'tools?x=1',
      'https://example.test/schedule?range=today',
      'schedule?range=today#fragment',
      ' schedule',
    ]) {
      expect(WidgetLaunchTarget.tryParse(raw), isNull, reason: raw);
    }
  });

  test('saved preference notification triggers the installed engine', () async {
    final storage = await session();
    final gateway = Gateway();
    final handle = await installWidgetProjectionEngine(
      session: storage,
      gateway: gateway,
      configureHeadless: false,
      installLifecycleObserver: false,
    );
    addTearDown(handle.dispose);
    final before = gateway.commits;
    widgetPreferencesRevision.value++;
    for (var i = 0; i < 30 && gateway.commits == before; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(gateway.commits, before + 1);
  });

  testWidgets(
    'cold target before navigator readiness survives first frame; warm targets preserve scope',
    (tester) async {
      final storage = await session();
      final gateway = Gateway(coldTarget: 'create?module=ledger');
      final handle = await _installBeforeFirstFrame(tester, storage, gateway);
      final prefs = MemorySettingsPrefs();
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(storage),
          schedulePrefsProvider.overrideWith((_) async => prefs),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            navigatorKey: todoDeepLinkNavigatorKey,
            theme: buildTheme(AppTokens.light),
            home: const Scaffold(body: Text('root')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<ModuleFormPage>(find.byType(ModuleFormPage)).module,
        DataCenterModule.ledger,
      );
      expect(
        tester.widget<ModuleFormPage>(find.byType(ModuleFormPage)).id,
        isNull,
      );
      Future<void> open(String raw) async {
        todoDeepLinkNavigatorKey.currentState!.popUntil(
          (route) => route.isFirst,
        );
        await tester.pumpAndSettle();
        gateway.onLaunch!(WidgetLaunchTarget.tryParse(raw)!);
        await tester.pumpAndSettle();
      }

      await open('schedule?range=undated&grouping=date');
      final page = tester.widget<TodayPage>(find.byType(TodayPage));
      expect(page.initialRange, ScheduleRange.undated);
      expect(page.groupingOverride, ScheduleGrouping.date);
      expect(prefs.getString(SettingsPrefKeys.scheduleGrouping), isNull);
      await open('ledger?month=2026-11&direction=expense');
      var list = tester.widget<ModuleListPage>(find.byType(ModuleListPage));
      expect(list.initialLedgerFilter!.monthKey, '2026-11');
      expect(list.initialLedgerFilter!.direction, LedgerDirection.out);
      expect(find.text('2026年11月 · 支出 · 全部分类'), findsOneWidget);
      await open('ledger?date=2026-12-07&direction=expense');
      list = tester.widget<ModuleListPage>(find.byType(ModuleListPage));
      expect(list.initialLedgerFilter!.dateKey, '2026-12-07');
      expect(find.text('2026-12-07 · 支出 · 全部分类'), findsOneWidget);
      await open('create?module=todo');
      expect(
        tester.widget<ModuleFormPage>(find.byType(ModuleFormPage)).module,
        DataCenterModule.todo,
      );
      await open('tools');
      expect(find.byType(LocalToolsPage), findsOneWidget);
      await open('todo:stable-id');
      expect(
        tester.widget<ModuleDetailPage>(find.byType(ModuleDetailPage)).id,
        'stable-id',
      );
      handle.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final failSave in [false, true]) {
    testWidgets(
      'new widget target remains open when covered form save ${failSave ? 'fails' : 'succeeds'}',
      (tester) async {
        final raw = DeferredTodoStore();
        final storage = await session(raw);
        final gateway = Gateway();
        final handle = await _installBeforeFirstFrame(tester, storage, gateway);
        final container = ProviderContainer(
          overrides: [storageSessionProvider.overrideWithValue(storage)],
        );
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              navigatorKey: todoDeepLinkNavigatorKey,
              theme: buildTheme(AppTokens.light),
              home: const Scaffold(body: Text('root')),
            ),
          ),
        );
        await tester.pumpAndSettle();
        gateway.onLaunch!(WidgetLaunchTarget.tryParse('create?module=todo')!);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, '只保存一次');
        final gate = Completer<void>();
        raw.gate = gate;
        if (failSave) raw.failWriteKeys.add(TodoStore.todoKey);
        addTearDown(() {
          if (!gate.isCompleted) gate.complete();
        });
        await tester.tap(find.byKey(const Key('dc-form-save-top')));
        await tester.pump();
        expect(
          tester
              .widget<TextButton>(find.byKey(const Key('dc-form-save-top')))
              .onPressed,
          isNull,
        );
        // 写入尚未放行，业务读要等事务结束。先从内存盘快照核对物理写入结果。
        expect(raw.writeLog, contains(TodoStore.todoKey));
        final snapshot = TodoStore(rawStore: FakeRawStore(raw.disk));
        final onDisk = await snapshot.loadState();
        expect(TodoStore.isReadError(onDisk.state), isFalse);
        expect(onDisk.tasks, hasLength(failSave ? 0 : 1));
        final afterWrite = storage.service.todoStore.loadState();
        gateway.onLaunch!(WidgetLaunchTarget.tryParse('habits')!);
        await tester.pumpAndSettle();
        expect(
          tester.widget<ModuleListPage>(find.byType(ModuleListPage)).module,
          DataCenterModule.habits,
        );
        gate.complete();
        await tester.pumpAndSettle();
        final saved = await afterWrite;
        expect(TodoStore.isReadError(saved.state), isFalse);
        expect(saved.tasks, hasLength(failSave ? 0 : 1));
        expect(
          tester.widget<ModuleListPage>(find.byType(ModuleListPage)).module,
          DataCenterModule.habits,
        );
        if (failSave) {
          todoDeepLinkNavigatorKey.currentState!.pop();
          await tester.pumpAndSettle();
          expect(find.byType(ModuleFormPage), findsOneWidget);
          expect(
            tester
                .widget<TextField>(find.byType(TextField).first)
                .controller!
                .text,
            '只保存一次',
          );
          expect(
            tester
                .widget<TextButton>(find.byKey(const Key('dc-form-save-top')))
                .onPressed,
            isNotNull,
          );
          await tester.scrollUntilVisible(
            find.text('待办没能写进去，可以再试一次。'),
            300,
            scrollable: find
                .descendant(
                  of: find.byType(ModuleFormPage),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          expect(find.text('待办没能写进去，可以再试一次。'), findsOneWidget);
        } else {
          expect(
            find.byType(ModuleFormPage, skipOffstage: false),
            findsNothing,
          );
          todoDeepLinkNavigatorKey.currentState!.pop();
          await tester.pumpAndSettle();
          expect(find.text('root'), findsOneWidget);
          expect(
            (await storage.service.todoStore.loadState()).tasks,
            hasLength(1),
          );
        }
        handle.dispose();
        await tester.pumpWidget(const SizedBox.shrink());
        expect(tester.takeException(), isNull);
      },
    );
  }
}
