import 'dart:convert';
import 'dart:ui' show Brightness;

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/widgets/widget_projection_headless.dart';
import 'package:cc_helper_app/widgets/widget_projection_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Map<String, dynamic>? committed;
  setUp(() {
    setDB(null);
    committed = null;
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(kWidgetProjectionBackgroundChannel, (
          call,
        ) async {
          expect(call.method, 'commit');
          committed = jsonDecode(
            (call.arguments as Map)['json'] as String,
          ) as Map<String, dynamic>;
          return true;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(kWidgetProjectionBackgroundChannel, null);
    setDB(null);
  });

  Future<WidgetProjectionReader> reader(
    FakeRawStore raw,
    Brightness brightness,
  ) async {
    final queue = SerialWriteQueue();
    final session = StorageSession(
      StorageService(
        rawStore: raw,
        queue: queue,
        todoStore: TodoStore(rawStore: raw, queue: queue),
      ),
    );
    await session.load();
    return WidgetProjectionReader(
      session: session,
      brightnessOf: () => brightness,
    );
  }

  test('headless commit honors persisted fixed theme against opposite system brightness', () async {
    final prefs = await SharedPreferences.getInstance();
    for (final dark in [false, true]) {
      await prefs.setString(
        SettingsPrefKeys.themeMode,
        dark ? 'dark' : 'light',
      );
      await prefs.setString(SettingsPrefKeys.scheduleGrouping, 'date');
      final report = await runWidgetProjectionHeadless(
        projectionReader: await reader(
          FakeRawStore(),
          dark ? Brightness.light : Brightness.dark,
        ),
      );
      expect(report['ok'], isTrue);
      expect(report['reason'], 'recomputed');
      expect((committed!['theme'] as Map)['isDark'], dark);
      expect((committed!['dashboard'] as Map)['grouping'], 'date');
    }
  });

  test('headless failed habit action commits failure to all dashboard presentations', () async {
    final raw = FakeRawStore();
    raw.seed(
      StorageKeys.habits,
      jsonEncode({
        'version': 1,
        'habits': [
          {'id': 'h', 'name': '读书', 'createdAtLocalDay': '2020-01-01'},
        ],
        'checkins': [],
        'updatedAt': 1,
      }),
    );
    raw.failWriteKeys.add(StorageKeys.habits);
    final report = await runWidgetProjectionHeadless(
      action: 'habit.checkin',
      id: 'h',
      projectionReader: await reader(raw, Brightness.light),
    );
    expect(report['ok'], isFalse);
    expect(report['reason'], 'save_failed');
    expect(
      ((committed!['habits'] as Map)['rows'] as List).single['writeError'],
      'save_failed',
    );
    final dashboard = committed!['dashboard'] as Map;
    expect(
      ((dashboard['habits'] as Map)['rows'] as List).single['writeError'],
      'save_failed',
    );
    final today = (dashboard['schedule'] as Map)['today'] as Map;
    for (final key in ['dateRows', 'moduleRows']) {
      final row = (today[key] as List).single as Map;
      expect(row['writeError'], 'save_failed');
      expect(row['id'], 'h');
      expect(row['action'], 'habit.checkin');
    }
  });
}
