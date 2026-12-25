// ============================================================================
// test/settings/todo_reminder_switch_test.dart —— 批 10 S10-6 · AD-030
// 「待办到期提醒」总开关
// ----------------------------------------------------------------------------
// 依据：decisions.md **AD-030**（AUX-AC-19 二选一裁定=补实现）
//       + design-spec §3.2（物品到期提醒与待办到期提醒**分开标名**）
//       + OV-2（写入以落盘成功为成功）。
//
// 【覆盖】
//   · 偏好键集中表：开关键在 SettingsPrefKeys；
//   · 控制器：总开关默认开、写入落轻偏好、读回核对；
//   · 行 UI：「物品到期提醒」「待办到期提醒」两行都在通知组内；
//     旧文案「到期提醒」（未限定的）**不再单独出现**。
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

ProviderContainer _container(StorageSession session, SettingsPrefs prefs) {
  return ProviderContainer(
    overrides: [
      storageSessionProvider.overrideWithValue(session),
      secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
      settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
    ],
  );
}

void main() {
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('偏好键 · 集中表（开关键在 SettingsPrefKeys）', () {
    test('键名稳定（与信封 db["notify"] 分键）', () {
      expect(
        SettingsPrefKeys.todoReminderEnabled,
        'cc_helper.todo_reminder_enabled',
      );
      // 与物品链的信封键（db['notify']）分道：待办开关不落信封。
      expect(
        SettingsPrefKeys.todoReminderEnabled.contains('notify'),
        isFalse,
        reason: '不叫 notify*，避免与 db[notify]（物品链）混淆',
      );
    });
  });

  group('控制器 · 总开关（AD-030）', () {
    test('默认开；写入落轻偏好（读回核对）+ 状态联动', () async {
      final prefs = MemorySettingsPrefs();
      final container = _container(await _buildSession(FakeRawStore()), prefs);
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);

      expect(
        container.read(settingsProvider).value!.todoReminderEnabled,
        isTrue,
        reason: '总开关默认开（AUX-AC-19 候选口径）',
      );

      await container
          .read(settingsProvider.notifier)
          .setTodoReminderEnabled(false);
      expect(
        container.read(settingsProvider).value!.todoReminderEnabled,
        isFalse,
      );
      expect(
        prefs.getBool(SettingsPrefKeys.todoReminderEnabled),
        isFalse,
        reason: '落轻偏好（不是信封 db[notify]）',
      );

      await container
          .read(settingsProvider.notifier)
          .setTodoReminderEnabled(true);
      expect(prefs.getBool(SettingsPrefKeys.todoReminderEnabled), isTrue);
    });

    test('预置关闭 → 装载读到关闭（默认开不是硬编码）', () async {
      final prefs = MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.todoReminderEnabled: false,
      });
      final container = _container(await _buildSession(FakeRawStore()), prefs);
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);
      // 轻偏好由 _mergePrefs 异步合并 → 等一拍。
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(settingsProvider).value!.todoReminderEnabled,
        isFalse,
      );
    });
  });

  group('行 UI · 两行都在通知组内（分开标名）', () {
    testWidgets('物品到期提醒 / 待办到期提醒', (tester) async {
      tester.view.physicalSize = const Size(900, 3400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final prefs = MemorySettingsPrefs();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(
              await _buildSession(FakeRawStore()),
            ),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
            settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
          ],
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pumpAndSettle();

      final notifyGroup = find.ancestor(
        of: find.text('物品到期提醒'),
        matching: find.byType(SettingsGroup),
      );
      expect(notifyGroup, findsOneWidget, reason: '通知组存在');

      for (final title in <String>['待办到期提醒']) {
        expect(
          find.descendant(of: notifyGroup, matching: find.text(title)),
          findsOneWidget,
          reason: '行在通知组内：$title',
        );
      }
      // 旧文案「到期提醒」（未限定对象）不再作为独立行标题出现。
      expect(
        find.text('到期提醒'),
        findsNothing,
        reason: 'AD-030：改标「物品到期提醒」，不留无对象名的旧标题',
      );
    });
  });
}
