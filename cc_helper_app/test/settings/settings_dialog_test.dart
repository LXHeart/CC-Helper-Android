// ============================================================================
// settings/settings_dialog_test.dart —— 对话框输入生命周期回归（D-B3-02）
// ----------------------------------------------------------------------------
// 缺陷背景（批 3 设备走查 AUX-AC-01 复现）：旧 `showSettingsTextInput` 在
// `await showDialog` 返回时即 `controller.dispose()`，而退出动画仍在引用
// 输入框 → 动画期读已销毁控制器 → 整树红屏。
// 修复：控制器由输入框 State 自持，随卸载（=动画完成）才释放。
// 本测试走**真实对话框路径**（点行 → 输入 → 保存 → 过场动画帧）守住该回归。
// ============================================================================
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/settings_controller.dart';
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
import '../support/fake_ai_service_checker.dart';

import 'package:cc_helper_app/settings/ai_service_controller.dart';

void main() {
  testWidgets('D-B3-02 回归：对话框保存密钥 → 退出动画期不读已销毁控制器', (tester) async {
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
          aiServiceCheckerProvider.overrideWithValue(FakeAiServiceChecker()),
        ],
        child: const MaterialApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('AI 服务'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('配置 API 密钥'));
    await tester.pumpAndSettle();
    expect(find.text('粘贴你的密钥'), findsOneWidget, reason: '对话框已开');

    await tester.enterText(
      find.byType(EditableText),
      'sk-dummy-batch3-not-a-real-key-0123456789',
    );
    await tester.tap(find.text('检查并保存'));
    // 关键帧：退出动画进行中（旧实现此刻抛「used after being disposed」）。
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull, reason: '保存后整树不应崩（D-B3-02）');
    // 方向 C：密钥直排行右值直接给掩码（不再走「已保存 · 掩码」描述）。
    expect(find.text('sk-d••••6789'), findsOneWidget);
    await tester.tap(find.text('密钥'));
    await tester.pumpAndSettle();
    expect(find.text('更换密钥'), findsOneWidget, reason: '配置后可从管理 sheet 更换');
    expect(
      find.text('移除密钥'),
      findsNWidgets(2),
      reason: '移除入口在管理 sheet 内；页面另有直排「移除密钥」行',
    );
    // 掩码行可能滚出视口 → 读状态断言（界面永不回显明文）。
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SettingsPage, skipOffstage: false)),
    );
    final state = container.read(settingsProvider).value!;
    expect(state.keyConfigured, isTrue);
    expect(state.keyMask, 'sk-d••••6789');
    expect(state.keyMask, isNot(contains('0123456789')));
  });
}
