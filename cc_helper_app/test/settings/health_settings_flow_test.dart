import 'dart:convert';

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/settings/health_settings_page.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/storage/envelope.dart';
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

String _dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

Future<(FakeRawStore, StorageSession)> _session() async {
  final raw = FakeRawStore();
  final queue = SerialWriteQueue();
  final service = StorageService(
    rawStore: raw,
    todoStore: TodoStore(rawStore: raw, queue: queue),
    queue: queue,
  );
  final session = StorageSession(service);
  await session.load();
  return (raw, session);
}

Future<void> _pumpSettings(WidgetTester tester, StorageSession session) async {
  tester.view.physicalSize = const Size(500, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        themePrefsProvider.overrideWith((ref) async => MemoryThemePrefs()),
      ],
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: const SettingsPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Finder target, double delta) async {
  await tester.scrollUntilVisible(
    target,
    delta,
    scrollable: find.byType(Scrollable).first,
    maxScrolls: 100,
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('健康设置进入真实记录并说明 Health Connect 接入方式', (tester) async {
    final (raw, session) = await _session();
    final today = _dateKey(coreToday());
    await PersistedWeightRepository(session: session)
        .add(WeightEntry(id: 'w1', grams: 65000, dateKey: today));
    await PersistedSleepRepository(session: session).add(
      SleepEntry(
        id: 's1',
        dateKey: today,
        bedtime: '23:30',
        wakeTime: '07:00',
        minutes: 450,
        createdAt: 1,
      ),
    );
    await _pumpSettings(tester, session);

    final healthEntry = find.text('健康记录与设备');
    await _scrollTo(tester, healthEntry, 300);
    expect(find.text('体重、睡眠与 OPPO Watch 2 接入状态'), findsOneWidget);
    await tester.tap(healthEntry);
    await tester.pumpAndSettle();

    expect(find.byType(HealthSettingsPage), findsOneWidget);
    expect(find.text('设置 · 健康'), findsOneWidget);
    expect(find.text('管理手动健康记录，并通过 Health Connect 读取设备睡眠与步数。'), findsOneWidget);
    expect(find.text('手动记录'), findsOneWidget);
    expect(find.text('数据接入方式'), findsOneWidget);
    expect(find.text('欢太健康 → Health Connect'), findsOneWidget);
    expect(find.text('手机暂不支持'), findsOneWidget);

    await tester.tap(find.text('体重记录'));
    await tester.pumpAndSettle();
    expect(find.byType(ModuleListPage), findsOneWidget);
    expect(find.text('65.0 公斤'), findsOneWidget);
    await tester.ensureVisible(find.text('返回'));
    await tester.tap(find.text('返回'));
    await tester.pumpAndSettle();
    expect(find.byType(HealthSettingsPage), findsOneWidget);

    await tester.tap(find.text('睡眠记录'));
    await tester.pumpAndSettle();
    expect(find.byType(ModuleListPage), findsOneWidget);
    expect(find.text('7小时30分钟'), findsWidgets);
    await tester.ensureVisible(find.text('返回'));
    await tester.tap(find.text('返回'));
    await tester.pumpAndSettle();
    expect(find.byType(HealthSettingsPage), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('显示单位'), -300);
    await tester.tap(find.text('显示单位'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('斤'));
    await tester.pumpAndSettle();

    final envelope = jsonDecode(
      raw.disk[StorageKeys.main]! as String,
    ) as Map<String, dynamic>;
    final weightSettings = envelope['weightSettings'] as Map<String, dynamic>;
    final weights = envelope['weights'] as List<dynamic>;
    expect(weightSettings['unit'], 'jin');
    expect((weights.single as Map<String, dynamic>)['weightG'], 65000);

    final healthEntryAgain = find.text('健康记录与设备');
    await _scrollTo(tester, healthEntryAgain, 300);
    await tester.tap(healthEntryAgain);
    await tester.pumpAndSettle();
    await tester.tap(find.text('体重记录'));
    await tester.pumpAndSettle();
    expect(find.text('130.0 斤'), findsWidgets);
    expect(find.text('65.0 公斤'), findsNothing);
  });

  testWidgets('OPPO Watch 2 说明页展示接入路径，不伪造授权或读数', (tester) async {
    final (_, session) = await _session();
    await _pumpSettings(tester, session);

    final healthEntry = find.text('健康记录与设备');
    await _scrollTo(tester, healthEntry, 300);
    await tester.tap(healthEntry);
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看接入说明'));
    await tester.pumpAndSettle();

    expect(find.byType(WearablesSettingsPage), findsOneWidget);
    expect(find.text('OPPO Watch 2 数据接入'), findsOneWidget);
    expect(
      find.text(
        'OPPO Watch 先通过欢太健康把睡眠和步数同步到手机，CC 再通过 Android Health Connect 读取。',
      ),
      findsOneWidget,
    );
    expect(find.text('设备数据 · Health Connect'), findsOneWidget);
    expect(find.text('接入状态'), findsOneWidget);
    expect(find.text('手机暂不支持'), findsOneWidget);
    expect(find.text('当前手机没有可用的 Health Connect'), findsOneWidget);
    expect(find.text('准备工作'), findsOneWidget);
    expect(find.text('在欢太健康中开启与手机健康数据的共享'), findsOneWidget);
    expect(find.text('支持范围'), findsOneWidget);
    expect(find.text('读取睡眠和步数，睡眠可同步到现有健康记录'), findsOneWidget);
    expect(find.textContaining('上次同步'), findsNothing);
    expect(find.textContaining('步数：'), findsNothing);
    expect(find.textContaining('心率：'), findsNothing);
    expect(find.textContaining('已连接'), findsNothing);
    expect(find.text('未连接'), findsNothing);
    expect(find.text('已授权'), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(HealthSettingsPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
  });
}
