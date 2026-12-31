import 'dart:convert';

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/sleep_tools.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/dc_writes.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/settings/health_settings_page.dart';
import 'package:cc_helper_app/settings/health_connect.dart';
import 'package:cc_helper_app/settings/health_connect_section.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/theme/theme_preferences.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter/services.dart';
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
  const healthChannel = MethodChannel('cc_helper/health_connect');
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(healthChannel, (call) async {
          if (call.method == 'status') {
            return <String, Object?>{'status': 'unavailable'};
          }
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(healthChannel, null);
  });

  test('CC-0217 单项可读，均未授权时不返回快照', () async {
    for (final (sleep, steps) in [(true, false), (false, true), (false, false)]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(healthChannel, (call) async => switch (call.method) {
        'permissions' => {'sleep': sleep, 'steps': steps},
        'read' => {
          'permissionRequired': !sleep && !steps,
          if (sleep) 'sleep': [{'id': 'one', 'modifiedMs': 42}],
          if (steps) 'steps': 5100,
        },
        _ => null,
      });
      final service = HealthConnectService();
      expect((await service.permissions()).canRead, sleep || steps);
      final data = await service.read();
      if (!sleep && !steps) {
        expect(data, isNull);
      } else {
        expect(data!.steps, steps ? 5100 : 0);
        expect(data.sleep.length, sleep ? 1 : 0);
        if (sleep) expect(data.sleep.single.modifiedMs, 42);
      }
    }
  });

  test('CC-0011/0012 原始时刻跨夏令时、同 ID 修正和手工编辑冲突', () async {
    final (raw, session) = await _session();
    final store = session.service.sleepStore;
    final repo = buildPersistedToolServices(session: session).sleep!;
    HealthConnectSleepSession night(bool spring, int change, int version) {
      final start = spring ? DateTime.utc(2025, 3, 29, 23) : DateTime.utc(2025, 10, 25, 22);
      return HealthConnectSleepSession(
        id: spring ? 'spring' : 'fall',
        startMs: start.millisecondsSinceEpoch, startOffset: spring ? 0 : 3600,
        endMs: start.add(Duration(hours: spring ? 7 : 9, minutes: change)).millisecondsSinceEpoch,
        endOffset: spring ? 3600 : 0,
        source: 'watch', deviceType: 'watch', manufacturer: null, model: null, modifiedMs: version,
      );
    }
    final initial = [night(true, 0, 10), night(false, 0, 10)];
    expect((await importHealthConnectSleep(initial, store)).added, 2);
    final rows = await repo.list();
    expect(rows.map((r) => (r.dateKey, r.bedtime, r.wakeTime, r.minutes)), [
      ('2025-10-26', '23:00', '07:00', 540),
      ('2025-03-30', '23:00', '07:00', 420),
    ]);
    expect(rows.last.deviceTiming!.startMs, initial.first.startMs);
    await repo.update(rows.first.copyWith(note: '手动备注'));
    final reopened = SleepStore(rawStore: raw);
    final synced = await importHealthConnectSleep([night(true, 15, 11), night(false, 15, 11)], reopened);
    expect((synced.updated, synced.conflict, synced.added), (1, 1, 0));
    expect(synced.description, contains('已保留本机记录'));
    final after = await repo.list();
    expect(after.length, 2);
    expect((after.last.wakeTime, after.last.minutes, after.last.createdAt), ('07:15', 435, rows.last.createdAt));
    expect((after.first.wakeTime, after.first.minutes, after.first.note, after.first.edited), ('07:00', 540, '手动备注', true));
    expect((await importHealthConnectSleep(initial, reopened)).updated, 0);
    expect((await importHealthConnectSleep([night(true, 30, 11)], reopened)).conflict, 1);
    expect((await repo.list()).last.minutes, 435);
    await repo.update(after.last.copyWith(wakeTime: '08:00'));
    expect((await importHealthConnectSleep([night(true, 45, 12)], store)).conflict, 1);
    expect((await repo.list()).last.wakeTime, '08:00');
  });

  test('CC-0012 旧版未保存编辑标志时保留自定义备注，默认备注可升级', () async {
    final (_, session) = await _session();
    final store = session.service.sleepStore;
    final night = HealthConnectSleepSession(
      id: 'legacy',
      startMs: DateTime(2025, 1, 1, 23).millisecondsSinceEpoch,
      endMs: DateTime(2025, 1, 2, 7, 30).millisecondsSinceEpoch,
      source: 'watch',
      deviceType: 'watch',
      manufacturer: null,
      model: null,
      modifiedMs: 30,
    );
    SleepRecord old(String note) => SleepRecord(
      id: night.localId,
      date: '2025-01-02',
      bedtime: '23:00',
      wakeTime: '07:00',
      source: 'health_connect',
      minutes: 480,
      createdAt: 1,
      note: note,
    );
    await store.mutate((_) => [old('夜里醒了一次')]);
    expect((await importHealthConnectSleep([night], store)).conflict, 1);
    final saved = (await store.loadState()).records.single;
    expect((saved.note, saved.minutes), ('夜里醒了一次', 480));
    await store.mutate((_) => [old('Health Connect 同步')]);
    expect((await importHealthConnectSleep([night], store)).updated, 1);
    final migrated = (await store.loadState()).records.single;
    expect((migrated.minutes, migrated.deviceTiming?.modifiedMs), (510, 30));
  });

  test('睡眠与步数分别授权，跨来源相同时段只同步一次', () async {
    final (_, session) = await _session();
    final service = HealthConnectService();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(healthChannel, (call) async {
          expect(call.method, 'requestPermissions');
          final type = (call.arguments as Map)['type'];
          return {'sleep': type == 'sleep', 'steps': type == 'steps'};
        });
    final steps = await service.requestPermissions(type: 'steps');
    expect((steps.canRead, steps.steps, steps.sleep), (true, true, false));
    final sleep = await service.requestPermissions(type: 'sleep');
    expect((sleep.canRead, sleep.steps, sleep.sleep), (true, false, true));
    final start = DateTime(2025, 1, 1, 23);
    HealthConnectSleepSession entry(String source) => HealthConnectSleepSession(
      id: source,
      startMs: start.millisecondsSinceEpoch,
      endMs: start.add(const Duration(hours: 8)).millisecondsSinceEpoch,
      source: source,
      deviceType: 'watch',
      manufacturer: null,
      model: null,
    );
    final store = session.service.sleepStore;
    final imported = await importHealthConnectSleep([
      entry('one'),
      entry('two'),
    ], store);
    expect((imported.added, imported.skipped), (1, 1));
    expect((await importHealthConnectSleep([entry('other')], store)).added, 0);
    expect((await store.loadState()).records.single.source, 'health_connect');
  });

  testWidgets('CC-0049/0215 读取、新增、重复、无效、未来和时区变化分别计数', (tester) async {
    final (raw, session) = await _session();
    Map<String, Object> entry(String id, DateTime start, int minutes) => {
      'id': id, 'source': 'watch',
      'startMs': start.millisecondsSinceEpoch,
      'endMs': start.add(Duration(minutes: minutes)).millisecondsSinceEpoch,
    };
    final start = DateTime(2025, 1, 1, 23);
    final valid = entry('a', start, 420);
    final rows = [
      valid, valid,
      entry('b', start, 1),
      entry('c', DateTime.now().add(const Duration(days: 1)), 90),
      {...entry('d', DateTime(2025, 1, 8, 23), 480), 'startOffset': 3600, 'endOffset': 7200},
    ];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      healthChannel,
      (call) async => switch (call.method) {
        'status' => {'status': 'available'},
        'permissions' => {'sleep': true},
        'read' => {'sleep': rows},
        _ => null,
      },
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [storageSessionProvider.overrideWithValue(session)],
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: const Scaffold(body: SingleChildScrollView(child: HealthConnectSection())),
      ),
    ));
    await tester.pumpAndSettle();
    for (final part in ['读取 5 段，新增 2 段，跳过 3 段', '重复 1 段',
      '时间或时长无效 1 段', '尚未结束 1 段', '时区偏移变化，按实际时长计算']) {
      expect(find.textContaining(part), findsOneWidget);
    }
    final store = session.service.sleepStore;
    expect((await store.loadState()).records.map((r) => r.minutes), [420, 480]);
    final again = await importHealthConnectSleep((await HealthConnectService().read())!.sleep, store);
    expect((again.added, again.skipped, again.duplicate), (0, 5, 3));
    raw.failWriteKeys.add(StorageKeys.sleep);
    rows.add(entry('write-error', DateTime(2025, 1, 4, 23), 420));
    final snapshot = (await HealthConnectService().read())!;
    await expectLater(
      importHealthConnectSleep(snapshot.sleep, store),
      throwsA(isA<HealthConnectException>().having(
        (e) => e.message, '错误说明', contains('读取 6 段，新增 0 段，写入失败 1 段'),
      )),
    );
    expect((await store.loadState()).records, hasLength(2));
  });

  testWidgets('CC-0216 从设备数据查看第十五段的日期、时刻和来源', (tester) async {
    final (_, session) = await _session();
    final start = DateTime.utc(2026, 1, 1, 23);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      healthChannel,
      (call) async => switch (call.method) {
        'status' => {'status': 'available'},
        'permissions' => {'sleep': true},
        'read' => {
          'sleep': [
            for (var i = 0; i < 15; i++)
              {
                'id': 'sleep$i',
                'source': 'source.$i',
                'manufacturer': '测试',
                'model': '手表$i',
                'startMs': start.add(Duration(hours: i * 8)).millisecondsSinceEpoch,
                'endMs': start.add(Duration(hours: i * 8 + 2)).millisecondsSinceEpoch,
                'startOffset': 0,
                'endOffset': 0,
              },
          ],
        },
        _ => null,
      },
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [storageSessionProvider.overrideWithValue(session)],
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: const Scaffold(body: SingleChildScrollView(child: HealthConnectSection())),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('已展示 14 / 15 段'), findsOneWidget);
    expect(find.textContaining('1月2日 23:00–01:00'), findsNothing);
    final all = find.text('查看全部');
    await tester.ensureVisible(all);
    await tester.tap(all);
    await tester.pumpAndSettle();
    expect(find.text('全部设备睡眠'), findsOneWidget);
    final fifteenth = find.text('来源 source.0 · 设备 测试 手表0');
    await tester.scrollUntilVisible(fifteenth, 300);
    expect(fifteenth, findsOneWidget);
    expect(find.textContaining('2026-01-01 23:00 至 2026-01-02 01:00'), findsOneWidget);
  });

  testWidgets('CC-0024 两来源相差两分钟只汇总一段，同时标明来源和待核对时段', (tester) async {
    final (_, session) = await _session();
    Map<String, Object> entry(String source, int offset) => {
      'id': source,
      'source': source,
      'startMs': DateTime(2025, 1, 1, 23, offset).millisecondsSinceEpoch,
      'endMs': DateTime(2025, 1, 2, 7, offset).millisecondsSinceEpoch,
    };
    final rows = [
      entry('watch.b', 2),
      entry('watch.a', 0),
      entry('watch.a', 0),
    ];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      healthChannel,
      (call) async => switch (call.method) {
        'status' => {'status': 'available'},
        'permissions' => {'sleep': true},
        'read' => {'sleep': rows},
        _ => null,
      },
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageSessionProvider.overrideWithValue(session)],
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const Scaffold(
            body: SingleChildScrollView(child: HealthConnectSection()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('睡眠时段重叠，待核对'), findsOneWidget);
    expect(find.textContaining('watch.b'), findsOneWidget);
    expect(find.textContaining('采用 23:00–07:00 · watch.a'), findsOneWidget);
    expect(find.textContaining('已展示 1 / 2 段'), findsOneWidget);
    expect(find.textContaining('读取 3 段，新增 1 段，跳过 2 段'), findsOneWidget);
    expect(find.textContaining('重复 1 段'), findsOneWidget);
    expect(find.textContaining('时段重叠 1 段'), findsOneWidget);
    final store = session.service.sleepStore;
    expect((await store.loadState()).records.single.id, 'hc_watch.a');
    final snapshot = (await HealthConnectService().read())!;
    final again = await importHealthConnectSleep(
      snapshot.sleep.reversed.toList(),
      store,
    );
    expect(again.added, 0);
    expect(again.overlaps['hc_watch.b']?.id, 'hc_watch.a');
  });

  test('CC-0024 旧版本已导入的重叠设备记录统计一次，保留所有原始记录', () async {
    final (_, session) = await _session();
    final store = session.service.sleepStore;
    final services = buildPersistedToolServices(session: session);
    SleepRecord row(String id, String wake, int length) => SleepRecord(
      id: id,
      date: '2025-01-02',
      bedtime: '23:00',
      wakeTime: wake,
      source: 'health_connect',
      minutes: length,
      createdAt: 1,
    );
    await store.mutate(
      (_) => [row('hc_a', '07:00', 480), row('hc_b', '07:02', 482)],
    );
    final stats = await const SleepStatsTool().execute({
      'window': 'all',
    }, ToolContext(services: services));
    expect(stats.data!['count'], 1);
    expect(stats.data!['avgMinutes'], 482);
    expect((await services.sleep!.list()), hasLength(2));
    expect((await store.loadState()).records, hasLength(2));
  });

  test('CC-0024 跨午夜按实际重叠分钟判定，九成含等号，较短独立记录保留', () async {
    final (_, session) = await _session();
    final store = session.service.sleepStore;
    HealthConnectSleepSession entry(String id, int offset, int length) {
      final start = DateTime(2025, 1, 1, 16, offset);
      return HealthConnectSleepSession(
        id: id,
        source: id,
        deviceType: 'watch',
        manufacturer: null,
        model: null,
        startMs: start.millisecondsSinceEpoch,
        endMs: start.add(Duration(minutes: length)).millisecondsSinceEpoch,
      );
    }

    final result = await importHealthConnectSleep([
      entry('b', 0, 480),
      entry('a', -48, 480),
      entry('c', 1, 480),
      entry('nap', 20, 40),
    ], store);
    expect(result.overlaps['hc_b']?.id, 'hc_a');
    expect(result.added, 3);
    expect((await store.loadState()).records.map((r) => r.id), [
      'hc_a',
      'hc_c',
      'hc_nap',
    ]);
  });

  test('CC-0211 同步、编辑、删除、冷启动同步，再撤销删除', () async {
    final (raw, session) = await _session();
    HealthConnectSleepSession entry(String id, int day) =>
        HealthConnectSleepSession(
          id: id,
          startMs: DateTime(2025, 1, day, 23).millisecondsSinceEpoch,
          endMs: DateTime(2025, 1, day + 1, 7).millisecondsSinceEpoch,
          source: 'watch',
          deviceType: 'watch',
          manufacturer: null,
          model: null,
        );
    final first = entry('one', 1);
    final second = entry('two', 2);
    final store = session.service.sleepStore;
    final services = buildPersistedToolServices(session: session);
    final repo = services.sleep!;
    expect((await importHealthConnectSleep([first], store)).added, 1);
    final record = (await repo.list()).single;
    await repo.update(record.copyWith(note: '更新备注'));
    final original = (await store.loadState()).records.single;
    expect(original.source, 'health_connect');
    final copy = deleteConfirmCopyOf(
      DataCenterModule.sleep,
      name: '设备睡眠',
      deviceSleep: true,
    );
    expect(copy.confirmLabel, '仅在本机隐藏');
    const tool = SleepDeleteTool();
    final ctx = ToolContext(services: services);
    final args = {'id': record.id};
    final pending = await tool.execute(args, ctx);
    final prompt = pending.followUp! as ConfirmFollowUp;
    expect(prompt.scope, contains('仅在本机隐藏'));
    final confirmed = ctx.copyWith(confirmationId: prompt.confirmationId);
    raw.failWriteKeys.add(StorageKeys.sleep);
    expect((await tool.execute(args, confirmed)).status, ToolStatus.failed);
    raw.failWriteKeys.clear();
    expect((await store.loadState()).excludedDeviceIds, isEmpty);
    expect((await tool.execute(args, confirmed)).status, ToolStatus.ok);
    expect(await repo.list(), isEmpty);
    final reopened = SleepStore(rawStore: raw);
    final imported = await importHealthConnectSleep([first, second], reopened);
    expect((imported.added, imported.skipped), (1, 1));
    expect(imported.excludedDeviceIds, {first.localId});
    expect((await repo.list()).single.id, second.localId);
    expect(
      (await reopened.loadState()).envelope!.containsKey('excludedDeviceIds'),
      isFalse,
    );
    expect(
      (await importHealthConnectSleep([first, second], reopened)).added,
      0,
    );
    await reopened.mutate((rows) => [...rows, original]);
    expect((await reopened.loadState()).excludedDeviceIds, isEmpty);
    expect(await repo.list(), hasLength(2));
    expect(await repo.remove(second.localId), isTrue);
    expect((await reopened.loadState()).excludedDeviceIds, {second.localId});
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
    expect(find.text('体重、睡眠与手表和手环的同步状态'), findsOneWidget);
    await tester.tap(healthEntry);
    await tester.pumpAndSettle();

    expect(find.byType(HealthSettingsPage), findsOneWidget);
    expect(find.text('设置 · 健康'), findsOneWidget);
    expect(find.text('管理手动健康记录，并通过 Health Connect 读取设备睡眠与步数。'), findsOneWidget);
    expect(find.text('手动记录'), findsOneWidget);
    expect(find.text('数据接入方式'), findsOneWidget);
    expect(find.text('手机健康应用 → Health Connect'), findsOneWidget);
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

  testWidgets('手表/手环（通过手机健康同步） 说明页展示接入路径，不伪造授权或读数', (tester) async {
    final (_, session) = await _session();
    await _pumpSettings(tester, session);

    final healthEntry = find.text('健康记录与设备');
    await _scrollTo(tester, healthEntry, 300);
    await tester.tap(healthEntry);
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看接入说明'));
    await tester.pumpAndSettle();

    expect(find.byType(WearablesSettingsPage), findsOneWidget);
    expect(find.text('手表/手环（通过手机健康同步） 数据接入'), findsOneWidget);
    expect(find.text('1. 将手表或手环连接到手机健康应用，确认能看到睡眠或步数。'), findsOneWidget);
    expect(find.text('设备数据 · Health Connect'), findsOneWidget);
    expect(find.text('接入状态'), findsOneWidget);
    expect(find.text('手机暂不支持'), findsOneWidget);
    expect(find.text('当前手机没有可用的 Health Connect'), findsOneWidget);
    expect(find.text('准备工作'), findsOneWidget);
    expect(find.text('2. 在手机健康应用中开启与 Health Connect 的数据共享。'), findsOneWidget);
    expect(find.text('支持范围'), findsOneWidget);
    expect(find.text('3. 在 CC 中分别授权步数或睡眠，睡眠将自动导入。'), findsOneWidget);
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
