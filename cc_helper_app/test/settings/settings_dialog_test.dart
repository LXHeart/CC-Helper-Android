// ============================================================================
// settings/settings_dialog_test.dart —— 对话框输入生命周期回归（D-B3-02）
// ----------------------------------------------------------------------------
// 缺陷背景（批 3 设备走查 AUX-AC-01 复现）：旧 `showSettingsTextInput` 在
// `await showDialog` 返回时即 `controller.dispose()`，而退出动画仍在引用
// 输入框 → 动画期读已销毁控制器 → 整树红屏。
// 修复：控制器由输入框 State 自持，随卸载（=动画完成）才释放。
// 通过模型池的供应商表单，验证输入后关闭表单的过场动画。
// ============================================================================
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

void main() {
  testWidgets('供应商表单关闭时不遗留输入控制器异常', (tester) async {
    tester.view.physicalSize = const Size(900, 3400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final store = FakeRawStore();
    final queue = SerialWriteQueue();
    final service = StorageService(
      rawStore: store,
      todoStore: TodoStore(rawStore: store, queue: queue),
      queue: queue,
    );
    final session = StorageSession(service);
    await session.load();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
        child: const MaterialApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('AI 服务'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加供应商').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('阿里云 · 通义千问'));
    await tester.pumpAndSettle();
    expect(find.text('供应商名称'), findsOneWidget);

    await tester.enterText(find.byType(EditableText).first, '测试供应商');
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(SettingsPage), findsOneWidget);
  });
}
