import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/memory/personal_memory_page.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart';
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

void main() {
  for (final scenario in <String>['nonempty', 'empty', 'read-failure']) {
    testWidgets('个人记忆条数来自真实存储：$scenario', (tester) async {
      setDB(null);
      SharedPreferences.setMockInitialValues(<String, Object>{});
      tester.view.physicalSize = const Size(500, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final raw = FakeRawStore();
      final queue = SerialWriteQueue();
      final service = StorageService(
        rawStore: raw,
        todoStore: TodoStore(rawStore: raw, queue: queue),
        queue: queue,
      );
      final session = StorageSession(service);
      await session.load();
      if (scenario != 'empty') {
        // 通过真正的保存路径产生合法信封，失败态仍有真实数据，不能冒充0。
        await service.personalMemoryStore.save(
          title: '鞋码',
          content: '42',
          enabled: false,
        );
        await service.personalMemoryStore.save(
          title: '偏好',
          content: '清淡',
          enabled: true,
        );
      }
      final savedBefore = raw.disk[StorageKeys.personalMemory];
      if (scenario == 'read-failure') {
        raw.failReadKeys.add(StorageKeys.personalMemory);
      }
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(session),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
            themePrefsProvider.overrideWith((ref) async => MemoryThemePrefs()),
          ],
          child: MaterialApp(
            theme: buildTheme(AppTokens.light),
            home: const SettingsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final row = tester.widget<SettingsRow>(
        find.byWidgetPredicate(
          (widget) => widget is SettingsRow && widget.title == '个人记忆',
        ),
      );
      expect(row.valueText, switch (scenario) {
        'nonempty' => '2 条',
        'empty' => '0 条',
        _ => null,
      });
      expect(raw.readLog, contains(StorageKeys.personalMemory));
      expect(
        raw.disk[StorageKeys.personalMemory],
        savedBefore,
        reason: '只读计数不能覆盖原数据',
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('设置进入个人记忆，新增后返回，真实计数同步更新', (tester) async {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final raw = FakeRawStore();
    final queue = SerialWriteQueue();
    final service = StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw, queue: queue),
      queue: queue,
    );
    final session = StorageSession(service);
    await session.load();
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

    SettingsRow memoryRow() => tester.widget<SettingsRow>(
      find.byWidgetPredicate(
        (widget) => widget is SettingsRow && widget.title == '个人记忆',
      ),
    );

    expect(memoryRow().valueText, '0 条');
    await tester.tap(find.text('个人记忆'));
    await tester.pumpAndSettle();
    expect(find.byType(PersonalMemoryPage), findsOneWidget);

    await tester.tap(find.byKey(const Key('memory-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('memory-title')), '鞋码');
    await tester.enterText(find.byKey(const Key('memory-content')), '42 码');
    await tester.tap(find.byKey(const Key('memory-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('memory-view-list')));
    await tester.pumpAndSettle();
    expect(find.text('鞋码'), findsWidgets);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(memoryRow().valueText, '1 条');
  });
}
