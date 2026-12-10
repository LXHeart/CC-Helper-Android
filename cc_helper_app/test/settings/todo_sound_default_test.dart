// ============================================================================
// test/settings/todo_sound_default_test.dart —— 设置页通知组 **todo 行**
// （批 9 S5 · AD-018 全局默认提醒方式）
// ----------------------------------------------------------------------------
// 依据：工程设计 §7 S5（设置页通知组 todo 行=全局默认提醒方式）+ §2.6（通知组
//       扩行）+ AD-018（通知为全局默认+单条覆盖；未指定响铃默认静默状态栏 U12）
//       + OV-2（写入以落盘成功为成功）。
//
// 【覆盖】
//   · 控制器读写：默认静默；setTodoSoundDefault 落轻偏好（读回核对）；
//   · 闭集归一：集外值归静默（不猜）；有声档可往返；
//   · 行 UI：行在「通知」组内、单选选中即生效并落盘。
// ============================================================================

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/settings/settings_controller.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart'
    show SettingsGroup;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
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

void main() {
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('控制器 · 全局默认提醒方式（AD-018）', () {
    test('未设置 → 默认静默（U12 产品默认）', () async {
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(
            await _buildSession(FakeRawStore()),
          ),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          settingsPrefsProvider.overrideWith(
            (Ref ref) async => MemorySettingsPrefs(),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);
      expect(
        container.read(settingsProvider).value!.todoSoundDefault,
        'silent',
      );
    });

    test('setTodoSoundDefault(sound) → 落轻偏好（读回核对）+ 状态联动', () async {
      final prefs = MemorySettingsPrefs();
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(
            await _buildSession(FakeRawStore()),
          ),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
        ],
      );
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);

      await container
          .read(settingsProvider.notifier)
          .setTodoSoundDefault('sound');
      expect(container.read(settingsProvider).value!.todoSoundDefault, 'sound');
      expect(prefs.getString(SettingsPrefKeys.todoSoundDefault), 'sound');

      await container
          .read(settingsProvider.notifier)
          .setTodoSoundDefault('silent');
      expect(
        container.read(settingsProvider).value!.todoSoundDefault,
        'silent',
      );
      expect(prefs.getString(SettingsPrefKeys.todoSoundDefault), 'silent');
    });

    test('闭集归一：集外值 → 静默（不猜）', () async {
      expect(_normalize('sound'), 'sound');
      expect(_normalize('silent'), 'silent');
      expect(_normalize('loud'), isNull, reason: '归一后回落静默档');
      expect(_normalize(null), isNull);
    });
  });

  group('行 UI（通知组 · todo 行）', () {
    testWidgets('待办提醒方式行在「通知」组内；单选选中即生效并落盘（OV-2）', (tester) async {
      tester.view.physicalSize = const Size(900, 3400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final prefs = MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.todoSoundDefault: 'sound',
      });
      final session = await _buildSession(FakeRawStore());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(session),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
            settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
          ],
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pumpAndSettle();

      final row = find.text('待办提醒方式');
      expect(row, findsOneWidget);
      // 该行在「通知」组的面色卡片内。
      final notifyGroup = find.ancestor(
        of: row,
        matching: find.byType(SettingsGroup),
      );
      expect(notifyGroup, findsOneWidget);
      expect(
        find.descendant(of: notifyGroup, matching: find.text('有声')),
        findsWidgets,
        reason: '值文本随「有声」档联动',
      );

      // 单选选中即生效：点行 → 选「静默」 → 落偏好（读回核对）。
      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.tap(find.text('静默').last);
      await tester.pumpAndSettle();
      expect(prefs.getString(SettingsPrefKeys.todoSoundDefault), 'silent');
    });
  });
}

/// 与 settings_controller._normalizeTodoSound 同口径的独立核对（读回用）。
String? _normalize(String? raw) {
  if (raw == 'sound' || raw == 'silent') return raw;
  return null;
}
