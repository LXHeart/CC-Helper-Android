import 'dart:async';

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/today/schedule_grouping_setting.dart';
import 'package:cc_helper_app/today/schedule_preferences.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/widgets/line_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

class _TestPrefs extends MemorySettingsPrefs {
  bool failWrite = false;
  int writes = 0;
  Completer<void>? gate;

  @override
  Future<void> setString(String key, String value) async {
    writes++;
    if (gate != null) await gate!.future;
    if (failWrite) throw StateError('storage write failed');
    await super.setString(key, value);
  }
}

Future<StorageSession> _session() async {
  final raw = FakeRawStore();
  final queue = SerialWriteQueue();
  final session = StorageSession(
    StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw, queue: queue),
      queue: queue,
    ),
  );
  await session.load();
  return session;
}

Future<void> _pump(
  WidgetTester tester,
  ProviderContainer container, {
  AppTokenSet tokens = AppTokens.light,
  double textScale = 1,
}) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildTheme(tokens),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: <Widget>[
                SettingsGroup(
                  title: '显示',
                  children: <Widget>[ScheduleGroupingSetting()],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(
    find.byKey(const ValueKey<String>('schedule-grouping-setting')).first,
  );
  await tester.pumpAndSettle();
}

Future<void> _pick(WidgetTester tester, ScheduleGrouping grouping) async {
  await tester.tap(
    find.byKey(ValueKey<String>('schedule-grouping-option-${grouping.name}')),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    'settings keeps one grouping row that saves and shows the chosen grouping',
    (tester) async {
      tester.view.physicalSize = const Size(500, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final prefs = _TestPrefs();
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(await _session()),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          schedulePrefsProvider.overrideWith((_) async => prefs),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildTheme(AppTokens.light),
            home: const SettingsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final row = find.byKey(
        const ValueKey<String>('schedule-grouping-setting'),
      );
      await tester.scrollUntilVisible(
        row,
        400,
        scrollable: find
            .descendant(
              of: find.byType(SettingsPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(row, findsOneWidget);
      expect(find.byType(ScheduleGroupingSetting), findsOneWidget);
      expect(find.text('按模块分组'), findsOneWidget);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.textContaining('先看哪天要处理什么'), findsOneWidget);
      expect(find.textContaining('先看每类事项'), findsOneWidget);
      await _pick(tester, ScheduleGrouping.date);
      expect(prefs.getString(SettingsPrefKeys.scheduleGrouping), 'date');
      expect(find.text('按日期混排'), findsOneWidget);
      expect(find.text('按模块分组'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('cancel and choosing the saved selection perform no writes', (
    tester,
  ) async {
    final prefs = _TestPrefs();
    final container = ProviderContainer(
      overrides: [schedulePrefsProvider.overrideWith((_) async => prefs)],
    );
    addTearDown(container.dispose);
    await _pump(tester, container);
    await _open(tester);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(prefs.writes, 0);
    await _open(tester);
    await _pick(tester, ScheduleGrouping.module);
    expect(prefs.writes, 0);
    expect(find.text('按模块分组'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('save waits for disk, then failure offers an explicit retry', (
    tester,
  ) async {
    final gate = Completer<void>();
    final prefs = _TestPrefs()
      ..gate = gate
      ..failWrite = true;
    final container = ProviderContainer(
      overrides: [schedulePrefsProvider.overrideWith((_) async => prefs)],
    );
    addTearDown(container.dispose);
    await _pump(tester, container);
    await _open(tester);
    await _pick(tester, ScheduleGrouping.date);
    expect(find.text('正在保存…'), findsOneWidget);
    expect(
      container.read(scheduleGroupingProvider).asData?.value,
      ScheduleGrouping.module,
    );
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('分组未保存，仍使用按模块分组。'), findsOneWidget);
    expect(find.text('按模块分组'), findsOneWidget);
    expect(prefs.getString(SettingsPrefKeys.scheduleGrouping), isNull);
    prefs.failWrite = false;
    await tester.tap(find.text('重试保存'));
    await tester.pumpAndSettle();
    expect(find.text('按日期混排'), findsOneWidget);
    expect(find.text('重试保存'), findsNothing);
    expect(prefs.writes, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a read error is visible and row tap retries the real store', (
    tester,
  ) async {
    var available = false;
    final container = ProviderContainer(
      overrides: [
        schedulePrefsProvider.overrideWith((_) async {
          if (!available) throw StateError('storage read failed');
          return MemorySettingsPrefs(<String, Object>{
            SettingsPrefKeys.scheduleGrouping: 'date',
          });
        }),
      ],
    );
    addTearDown(container.dispose);
    await _pump(tester, container);
    expect(find.text('读取失败'), findsOneWidget);
    expect(find.textContaining('点击重试'), findsOneWidget);
    expect(find.text('按模块分组'), findsNothing);
    available = true;
    await _open(tester);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('按日期混排'), findsOneWidget);
    expect(find.text('读取失败'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('narrow dark large text keeps choices and cancel reachable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        schedulePrefsProvider.overrideWith((_) async => MemorySettingsPrefs()),
      ],
    );
    addTearDown(container.dispose);
    await _pump(tester, container, tokens: AppTokens.dark, textScale: 2);
    final icon = tester.getRect(
      find.byWidgetPredicate(
        (widget) => widget is LineIcon && widget.name == 'calendar',
      ),
    );
    expect(icon.size, const Size.square(24));
    for (final label in ['日常安排分组', '日常安排页使用此分组方式', '按模块分组']) {
      expect(
        icon.overlaps(tester.getRect(find.text(label))),
        isFalse,
        reason: '实际分组控件的大字图标不能覆盖 $label',
      );
    }
    await _open(tester);
    final dateChoice = find.byKey(
      const ValueKey<String>('schedule-grouping-option-date'),
    );
    await tester.ensureVisible(dateChoice);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('取消'));
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(BottomSheet), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('settings exposes the shared row inside the display group', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 3600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final raw = FakeRawStore();
    final queue = SerialWriteQueue();
    final session = StorageSession(
      StorageService(
        rawStore: raw,
        todoStore: TodoStore(rawStore: raw, queue: queue),
        queue: queue,
      ),
    );
    await session.load();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          schedulePrefsProvider.overrideWith(
            (_) async => MemorySettingsPrefs(),
          ),
        ],
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const SettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final display = find.byWidgetPredicate(
      (widget) => widget is SettingsGroup && widget.title == '显示',
    );
    expect(
      find.descendant(
        of: display,
        matching: find.byType(ScheduleGroupingSetting),
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
