import 'dart:async';

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/ai/service_check.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/ai_service_controller.dart';
import 'package:cc_helper_app/settings/ai_service_page.dart';
import 'package:cc_helper_app/settings/key_store.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_controller.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_ai_service_checker.dart';
import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

Future<
  ({
    ProviderContainer container,
    FakeRawStore store,
    FakeSecureSecretStore secure,
    FakeAiServiceChecker checker,
  })
>
_fixture({String? key}) async {
  setDB(null);
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final store = FakeRawStore(<String, Object>{StorageKeys.aiKey: ?key});
  final secure = FakeSecureSecretStore();
  final queue = SerialWriteQueue();
  final session = StorageSession(
    StorageService(
      rawStore: store,
      todoStore: TodoStore(rawStore: store, queue: queue),
      queue: queue,
    ),
  );
  await session.load();
  final checker = FakeAiServiceChecker();
  final container = ProviderContainer(
    overrides: [
      storageSessionProvider.overrideWithValue(session),
      keyStoreProvider.overrideWith((ref) => ref.read(fileKeyStoreProvider)),
      // P0-1：密钥口经 fileKeyStoreProvider 读加密槽口 → 单测用内存替身。
      secureSecretStoreProvider.overrideWithValue(secure),
      settingsPrefsProvider.overrideWith((_) async => MemorySettingsPrefs()),
      aiServiceCheckerProvider.overrideWithValue(checker),
    ],
  );
  await container.read(settingsProvider.future);
  return (container: container, store: store, secure: secure, checker: checker);
}

Future<void> _mount(
  WidgetTester tester,
  ProviderContainer container, {
  Widget home = const AiServicePage(),
  Brightness brightness = Brightness.light,
  double scale = 1,
}) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildTheme(AppTokens.of(brightness)),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('首页只有摘要入口，进出详情零请求，隐私说明按需展开', (tester) async {
    tester.view.physicalSize = const Size(500, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fixture = await _fixture(key: 'test-existing-secret');
    addTearDown(fixture.container.dispose);
    await _mount(tester, fixture.container, home: const SettingsPage());
    expect(find.text('AI 服务'), findsOneWidget);
    expect(find.text('待检查'), findsOneWidget);
    expect(find.text('删除密钥'), findsNothing);
    await tester.tap(find.text('AI 服务'));
    await tester.pumpAndSettle();
    expect(find.text('MiniMax-M2.7'), findsOneWidget);
    expect(find.text('密钥已保存，尚未检查连接。'), findsOneWidget);
    // 方向 C 直排行：掩码作右值（界面永不回显明文）。
    expect(find.text('test••••cret'), findsOneWidget);
    expect(find.text('test-existing-secret'), findsNothing);
    expect(find.textContaining('系统自动备份'), findsNothing);
    await tester.scrollUntilVisible(find.text('隐私与备份'), 250);
    await tester.tap(find.text('隐私与备份'));
    await tester.pumpAndSettle();
    expect(find.textContaining('系统自动备份'), findsOneWidget);
    // 方向 C：返回钮 = RoundIconButton（Tooltip 同 'Back' → pageBack 仍兼容）。
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(fixture.checker.calls, 0);
  });

  testWidgets('检查通过仅标记文字基础连接和操作格式，图片和文档仍待验证，语音默认本机', (tester) async {
    tester.view.physicalSize = const Size(500, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fixture = await _fixture(key: 'test-existing-secret');
    addTearDown(fixture.container.dispose);
    await _mount(tester, fixture.container);
    await tester.tap(find.text('检查连接'));
    await tester.pumpAndSettle();
    expect(find.text('检查已通过'), findsOneWidget);
    expect(find.text('基础连接已验证'), findsOneWidget);
    expect(find.text('待验证'), findsNWidgets(2));
    expect(
      tester
          .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, '云端语音识别'))
          .value,
      isFalse,
    );
    fixture.checker.result = const AiCheckResult.failure(AiCheckFailure.auth);
    await tester.tap(find.text('检查连接'));
    await tester.pumpAndSettle();
    expect(find.text('检查未通过'), findsOneWidget);
    expect(find.text('检查已通过'), findsNothing);
    expect(find.text('基础连接已验证'), findsNothing);
    expect(find.textContaining('无效或没有访问权限'), findsOneWidget);
  });

  testWidgets('换 key 检查失败就地报错且保留旧 key，取消不会写入', (tester) async {
    tester.view.physicalSize = const Size(500, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fixture = await _fixture(key: 'test-existing-secret');
    addTearDown(fixture.container.dispose);
    fixture.checker.result = const AiCheckResult.failure(AiCheckFailure.auth);
    await _mount(tester, fixture.container);
    // 方向 C：密钥行点击 = 打开管理 sheet（更换密钥路径保留）。
    await tester.tap(find.text('密钥'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('更换密钥'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.byKey(const Key('ai-key-input')),
    );
    expect(field.obscureText, isTrue);
    expect(field.controller!.text, isEmpty, reason: '不回填旧密钥');
    await tester.enterText(find.byType(TextField), 'test-new-secret');
    await tester.tap(find.text('检查并保存'));
    await tester.pumpAndSettle();
    expect(find.textContaining('原密钥仍保留。'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
    // P0-1：密钥的家是加密存储（_fixture 装载时旧明文文件已迁移进来并删除）。
    expect(fixture.secure.vault[kSecureApiKey], 'test-existing-secret');
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('删除密钥直排行：强确认取消保留，确认才移除（方向 C）', (tester) async {
    tester.view.physicalSize = const Size(500, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fixture = await _fixture(key: 'test-existing-secret');
    addTearDown(fixture.container.dispose);
    await _mount(tester, fixture.container);
    for (final confirm in <bool>[false, true]) {
      // 直排危险行触发既有强确认（与原「管理 → 移除」同一契约）。
      await tester.tap(find.text('删除密钥'));
      await tester.pumpAndSettle();
      expect(find.text('要移除 API 密钥吗？'), findsOneWidget);
      expect(
        fixture.secure.vault.containsKey(kSecureApiKey),
        isTrue,
        reason: 'P0-1：密钥在加密存储里（明文文件早已迁移删除）',
      );
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(confirm ? '删除密钥' : '取消'),
        ),
      );
      await tester.pumpAndSettle();
      expect(fixture.secure.vault.containsKey(kSecureApiKey), !confirm);
    }
    // 状态字段与密钥行右值都如实回「未配置」（两处各一）。
    expect(find.text('未配置'), findsNWidgets(2));
    expect(fixture.checker.calls, 0);
  });

  testWidgets('卸载详情页面立即取消请求，迟到成功不更新验证状态', (tester) async {
    final fixture = await _fixture(key: 'test-existing-secret');
    addTearDown(fixture.container.dispose);
    fixture.checker.pending = Completer<AiCheckResult>();
    await _mount(tester, fixture.container);
    await tester.tap(find.text('检查连接'));
    await tester.pump();
    await _mount(tester, fixture.container, home: const SizedBox());
    expect(fixture.checker.cancellations, greaterThan(0));
    fixture.checker.pending!.complete(const AiCheckResult.success());
    await tester.pumpAndSettle();
    expect(fixture.container.read(aiServiceProvider).result, isNull);
    expect(fixture.container.read(aiServiceProvider).busy, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('取消在途密钥弹窗后迟到成功不写密钥', (tester) async {
    final fixture = await _fixture();
    addTearDown(fixture.container.dispose);
    fixture.checker.pending = Completer<AiCheckResult>();
    await _mount(tester, fixture.container);
    await tester.tap(find.widgetWithText(FilledButton, '配置 API 密钥'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'test-new-secret');
    await tester.tap(find.text('检查并保存'));
    await tester.pump();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    fixture.checker.pending!.complete(const AiCheckResult.success());
    await tester.pumpAndSettle();
    expect(
      fixture.secure.vault.containsKey(kSecureApiKey),
      isFalse,
      reason: 'P0-1：取消的保存没写密钥（加密槽仍空）',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('旧弹窗退场不取消在 pop 之后启动的新检查', (tester) async {
    final fixture = await _fixture(key: 'test-existing-secret');
    addTearDown(fixture.container.dispose);
    await _mount(tester, fixture.container);
    await tester.scrollUntilVisible(find.text('密钥').hitTestable(), 150);
    await tester.tap(find.text('密钥'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('更换密钥'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    // 旧弹窗已经 pop，但其 State 尚在退场动画中。
    fixture.checker.pending = Completer<AiCheckResult>();
    final pending = fixture.container
        .read(aiServiceProvider.notifier)
        .checkCurrent();
    await tester.pumpAndSettle();
    expect(fixture.container.read(aiServiceProvider).checking, isTrue);
    expect(fixture.checker.cancellations, 0);
    fixture.checker.pending!.complete(const AiCheckResult.success());
    await pending;
    await tester.pumpAndSettle();
    expect(fixture.container.read(aiServiceProvider).result!.isSuccess, isTrue);
  });

  for (final brightness in Brightness.values) {
    testWidgets('详情与密钥输入在 ${brightness.name} 320dp 2倍字号下完整可达', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final fixture = await _fixture();
      addTearDown(fixture.container.dispose);
      await _mount(tester, fixture.container, brightness: brightness, scale: 2);
      final tokens = AppTokens.of(brightness);
      final decoration =
          tester
                  .widget<Container>(
                    find.byKey(const Key('ai-connection-card')),
                  )
                  .decoration!
              as BoxDecoration;
      expect(decoration.color, tokens.color('card'));
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(find.text('文档读取'), 180);
      expect(tester.getRect(find.text('文档读取')).right, lessThanOrEqualTo(320));
      await tester.scrollUntilVisible(find.text('隐私与备份'), 180);
      await tester.tap(find.text('隐私与备份'));
      await tester.pumpAndSettle();
      expect(find.textContaining('系统自动备份'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final configure = find.widgetWithText(FilledButton, '配置 API 密钥');
      for (
        var i = 0;
        i < 30 && configure.hitTestable().evaluate().isEmpty;
        i++
      ) {
        await tester.drag(find.byType(ListView), const Offset(0, 220));
        await tester.pumpAndSettle();
      }
      expect(configure.hitTestable(), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, '配置 API 密钥'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('检查并保存'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(fixture.checker.calls, 0);
    });
  }
}
