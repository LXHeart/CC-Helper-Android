// ============================================================================
// test/settings/cross_domain_settings_test.dart —— P1-5 跨域联动 · 设置页
// ----------------------------------------------------------------------------
// 依据：research_notes/cc-helper-review-20261209/report.md P1-5 验收
// 「每条联动都有开关」+ 任务派发。
//
//
// · 偏好键集中表：三键都在 SettingsPrefKeys，键名稳定且互不相同；
// · 控制器：三开关默认开、写入落轻偏好、读回核对；预置关闭 → 装载读到关闭；
// · 行 UI：「跨域联动」组内三行开关 + 「联动记录」行都在。
//
// ⚠️ 凡解析 fileKeyStoreProvider 的容器，都要 override
// secureSecretStoreProvider 为内存替身（P0-1 Keystore 改动）。
// ============================================================================

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_controller.dart';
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

  group('偏好键 · 集中表（三键都在 SettingsPrefKeys）', () {
    test('键名稳定且互不相同', () {
      expect(SettingsPrefKeys.linkExpiryTodo, 'cc_helper.link_expiry_todo');
      expect(
        SettingsPrefKeys.linkOverdueBriefing,
        'cc_helper.link_overdue_briefing',
      );
      expect(SettingsPrefKeys.linkHabitBreak, 'cc_helper.link_habit_break');
      expect(
        <String>{
          SettingsPrefKeys.linkExpiryTodo,
          SettingsPrefKeys.linkOverdueBriefing,
          SettingsPrefKeys.linkHabitBreak,
        }.length,
        3,
        reason: '三条联动的开关必须是三个键',
      );
    });
  });

  group('控制器 · 三开关默认开、写入落轻偏好', () {
    test('默认全开；逐个关 → 偏好与状态都关', () async {
      final prefs = MemorySettingsPrefs();
      final container = _container(await _buildSession(FakeRawStore()), prefs);
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);

      final initial = container.read(settingsProvider).value!;
      expect(initial.linkExpiryTodo, isTrue);
      expect(initial.linkOverdueBriefing, isTrue);
      expect(initial.linkHabitBreak, isTrue);

      await container.read(settingsProvider.notifier).setLinkExpiryTodo(false);
      expect(container.read(settingsProvider).value!.linkExpiryTodo, isFalse);
      expect(prefs.getBool(SettingsPrefKeys.linkExpiryTodo), isFalse);

      await container
          .read(settingsProvider.notifier)
          .setLinkOverdueBriefing(false);
      expect(
        container.read(settingsProvider).value!.linkOverdueBriefing,
        isFalse,
      );
      expect(prefs.getBool(SettingsPrefKeys.linkOverdueBriefing), isFalse);

      await container.read(settingsProvider.notifier).setLinkHabitBreak(false);
      expect(container.read(settingsProvider).value!.linkHabitBreak, isFalse);
      expect(prefs.getBool(SettingsPrefKeys.linkHabitBreak), isFalse);
    });

    test('预置关闭 → 装载读到关闭（默认开不是硬编码）', () async {
      final prefs = MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.linkOverdueBriefing: false,
        SettingsPrefKeys.linkHabitBreak: false,
      });
      final container = _container(await _buildSession(FakeRawStore()), prefs);
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      final state = container.read(settingsProvider).value!;
      expect(state.linkOverdueBriefing, isFalse);
      expect(state.linkHabitBreak, isFalse);
      expect(state.linkExpiryTodo, isTrue, reason: '未设置的开关默认开');
    });
  });

  group('行 UI · 「跨域联动」组', () {
    testWidgets('三行开关 + 联动记录行', (tester) async {
      tester.view.physicalSize = const Size(900, 3400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(
              await _buildSession(FakeRawStore()),
            ),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
            settingsPrefsProvider.overrideWith(
              (Ref ref) async => MemorySettingsPrefs(),
            ),
          ],
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pumpAndSettle();

      final group = find.ancestor(
        of: find.text('物品到期 → 待办建议'),
        matching: find.byType(SettingsGroup),
      );
      expect(group, findsOneWidget, reason: '跨域联动组存在');
      for (final title in <String>['待办逾期 → 简报置顶', '习惯中断 → 简报提示', '联动记录']) {
        expect(
          find.descendant(of: group, matching: find.text(title)),
          findsOneWidget,
          reason: '行在跨域联动组内：$title',
        );
      }
    });
  });
}
