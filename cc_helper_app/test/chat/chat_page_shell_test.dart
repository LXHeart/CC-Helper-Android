// ============================================================================
// test/chat/chat_page_shell_test.dart —— 对话页**页面外壳**断言（无顶栏）
// ----------------------------------------------------------------------------
// 依据：docs/design/design-spec.md §2.1（页头）/ §2.7（对话页布局与安全区）
//       + requirements/agent-chat.md §2.1、§7（CHAT-AC-01、CHAT-AC-21）
//       + 胶囊输入栏方案 M7（对话页去顶栏、接导航与语音直发闭环）
//
// 【覆盖】
//   ① 无顶栏：没有 AppBar / 品牌字 / 数据中心·设置·「更多」三个入口；
//   ② 状态栏样式由对话页自己接管（`AnnotatedRegion<SystemUiOverlayStyle>`，
//      只复刻状态栏四字段——不套用带导航栏颜色的 `.light / .dark` 常量）；
//   ③ 顶部安全区：`padding.top = 44` 时消息流从状态栏下沿开始，底色铺到状态栏后面；
//   ④ 底部安全区**只由输入区处理一次**（`SafeArea.bottom` 必须为 false，否则输入区被顶高）；
//   ⑤ 键盘弹出：胶囊仍在键盘上沿之上，顶部安全区照常；
//   ⑥ 空态引导与常驻灵动岛入口；
//   ⑦ 输入超限的就地提示行（CHAT-AC-04：紧贴胶囊上方，降回上限内即消失）。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/composer_rules.dart';
import 'package:cc_helper_app/chat/voice_polish_providers.dart';
import 'package:cc_helper_app/chat/widgets/chat_composer.dart';
import 'package:cc_helper_app/chat/widgets/degradation_banner.dart';
import 'package:cc_helper_app/chat/widgets/voice_recording_overlay.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/local_agent/routing.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/attachment_model_pool.dart';
import '../support/mocks.dart';
import '../support/fake_secure_secret_store.dart';
import 'voice_fakes.dart';

const String _emptyTitle = '你好，今天想先处理什么？';
const String _emptySubtitle = '把一件小事交给我，剩下的慢慢来。';

/// 包一层主题 + ProviderScope（**根层覆盖**：批 2 D-B3-03 实证）。
Widget _host({
  required ThemeMode themeMode,
  ScriptedLlmClient? llm,
  List<Override> overrides = const <Override>[],
}) {
  return ProviderScope(
    overrides: <Override>[
      llmClientProvider.overrideWithValue(llm ?? ScriptedLlmClient()),
      keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
      chatHistoryProvider.overrideWithValue(InMemoryChatHistorySource()),
      ...overrides,
    ],
    child: MaterialApp(
      theme: buildTheme(AppTokens.light),
      darkTheme: buildTheme(AppTokens.dark),
      themeMode: themeMode,
      home: const ChatPage(),
    ),
  );
}

/// 整个应用（对话页为根路由）。
Widget _app({FakeKeyStore? keyStore, ScriptedLlmClient? llm}) {
  return ProviderScope(
    overrides: <Override>[
      llmClientProvider.overrideWithValue(llm ?? ScriptedLlmClient()),
      if (keyStore == null)
        modelPoolProvider.overrideWith(AttachmentModelPool.new),
      keyStoreProvider.overrideWithValue(keyStore ?? FakeKeyStore('sk-test')),
    ],
    child: const CcHelperApp(),
  );
}

/// 对话页里的 Scaffold（只有对话页自己的那一层）。
Finder _chatScaffold() {
  return find.descendant(
    of: find.byType(ChatPage),
    matching: find.byType(Scaffold),
  );
}

/// 消息流（对话页里唯一的 ListView）。
Finder _flow() => find.byType(ListView).first;

Finder _capsule() => find.byKey(const Key('chat-capsule'));

/// 超限就地提示行（页面级；见 chat_page.dart `_overLimitHint` 的落位说明）。
Finder _overLimitHint() => find.byKey(const Key('chat-overlimit-hint'));

/// 安全区用例统一用 **DPR = 1**。
///
/// ⚠️ `FakeViewPadding` 是**物理像素**（默认测试视图 DPR = 3 → `top: 44` 只合
///    14.67dp）；DPR = 1 时 padding / viewInsets 的数值与逻辑像素 1:1，
///    断言可以直接按 dp 书写。
void _useDprOne(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1280);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// 检查实际送入 RenderParagraph 的合并样式，而不只检查 Text 自己的局部 style。
void _expectOverlayTextStyle(WidgetTester tester) {
  final paragraphs = find.descendant(
    of: find.byType(VoiceRecordingOverlay),
    matching: find.byType(RichText),
  );
  expect(paragraphs, findsNWidgets(4));
  for (final element in paragraphs.evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    expect(
      paragraph.text.style!.decoration,
      anyOf(isNull, TextDecoration.none),
      reason: '${paragraph.text.toPlainText()} 不得继承 Scaffold 外的诊断下划线',
    );
    expect(
      DefaultTextStyle.of(element).style,
      Theme.of(element).textTheme.bodyMedium,
      reason: '浮层中的文字从应用主题继承基线样式',
    );
  }
}

void main() {
  testWidgets('窄屏下本次仅本机按钮可用，提交后关闭且云端零调用', (tester) async {
    _useDprOne(tester);
    tester.view.physicalSize = const Size(320, 720);
    final llm = ScriptedLlmClient();
    await tester.pumpWidget(
      _host(
        themeMode: ThemeMode.light,
        llm: llm,
        overrides: [modelPoolProvider.overrideWith(AttachmentModelPool.new)],
      ),
    );
    await tester.pumpAndSettle();
    final button = find.byKey(const Key('chat-only-local'));
    expect(
      tester
          .getRect(button)
          .overlaps(tester.getRect(find.byKey(const Key('island-capsule')))),
      isFalse,
    );
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('仅本机'), findsOneWidget);
    final container = ProviderScope.containerOf(tester.element(button));
    expect(container.read(privateModeProvider), isTrue);
    container.read(chatControllerProvider.notifier).send('本地消息');
    await tester.pumpAndSettle();
    expect(container.read(privateModeProvider), isFalse);
    expect(llm.callCount, 0);
    expect(
      container.read(chatControllerProvider).entries.last.text,
      contains('没有发送'),
    );
  });

  testWidgets('录音面板在输入区上方，输入命中位置保持不变', (tester) async {
    _useDprOne(tester);
    tester.view.padding = const FakeViewPadding(top: 44, bottom: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 44, bottom: 24);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpWidget(_host(themeMode: ThemeMode.light));
    await tester.pumpAndSettle();
    final before = tester.getRect(_capsule());
    tester.widget<ChatComposer>(find.byType(ChatComposer)).onRecordingChanged!(
      VoiceRecordingDisplay.recording,
    );
    await tester.pump();
    final panel = tester.getRect(
      find.byKey(const Key('voice-recording-panel')),
    );
    expect(panel.bottom, lessThanOrEqualTo(before.top));
    expect(tester.getRect(_capsule()), before);
    expect(
      tester
          .widget<IgnorePointer>(
            find.byKey(const Key('voice-recording-overlay')),
          )
          .ignoring,
      isTrue,
    );
    _expectOverlayTextStyle(tester);
    tester.widget<ChatComposer>(find.byType(ChatComposer)).onRecordingChanged!(
      VoiceRecordingDisplay.hidden,
    );
    await tester.pumpAndSettle();
    expect(find.byType(VoiceRecordingOverlay), findsNothing);
    expect(tester.getRect(_capsule()), before);
  });

  testWidgets('深色录音与取消态文字使用主题基线，无诊断下划线', (tester) async {
    await tester.pumpWidget(_host(themeMode: ThemeMode.dark));
    await tester.pumpAndSettle();
    for (final display in [
      VoiceRecordingDisplay.recording,
      VoiceRecordingDisplay.cancelArmed,
    ]) {
      tester
          .widget<ChatComposer>(find.byType(ChatComposer))
          .onRecordingChanged!(display);
      await tester.pump();
      _expectOverlayTextStyle(tester);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final cancel in [false, true]) {
    testWidgets('已聚焦输入框长按录音，IME退场后${cancel ? '上滑取消不入流' : '原指针释放只发送一次'}', (
      tester,
    ) async {
      _useDprOne(tester);
      tester.view.padding = const FakeViewPadding(top: 44, bottom: 24);
      tester.view.viewPadding = const FakeViewPadding(top: 44, bottom: 24);
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient(text: '这是一条语音消息')..gate = Completer<void>();
      final polisher = FakeVoicePolisher(text: '这是一条语音消息');
      final llm = ScriptedLlmClient(
        responses: const [
          [TextDelta('收到这条语音消息。'), Done()],
        ],
      );
      addTearDown(asr.completeGate);
      await tester.pumpWidget(
        _host(
          themeMode: ThemeMode.light,
          llm: llm,
          overrides: [
            voiceRecorderProvider.overrideWithValue(recorder),
            modelPoolProvider.overrideWith(AttachmentModelPool.new),
            asrClientProvider.overrideWithValue(asr),
            voicePolisherProvider.overrideWithValue(polisher),
          ],
        ),
      );
      await tester.pumpAndSettle();
      final input = find.byKey(const Key('chat-input'));
      await tester.tap(input);
      await tester.pump();
      expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      final inputWithKeyboard = tester.getRect(input);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ChatPage)),
      );
      expect(container.read(chatControllerProvider).entries, isEmpty);

      final gesture = await tester.startGesture(inputWithKeyboard.center);
      await tester.pump(kVoiceHoldDelay);
      await tester.pump();
      expect(recorder.startCalls, 1);
      expect(find.byType(VoiceRecordingOverlay), findsOneWidget);
      expect(tester.widget<TextField>(input).focusNode!.hasFocus, isFalse);

      // 模拟系统键盘退场；输入框移走后，原来按住的指针仍应被全局路由追踪。
      tester.view.viewInsets = const FakeViewPadding();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        tester.getRect(input).top,
        greaterThan(inputWithKeyboard.top + 200),
        reason: '必须实际发生输入区位移，才能覆盖浮层与 IME 的手势回归',
      );
      expect(find.byType(VoiceRecordingOverlay), findsOneWidget);
      expect(
        tester
            .widget<VoiceRecordingOverlay>(find.byType(VoiceRecordingOverlay))
            .cancelArmed,
        isFalse,
        reason: '输入区因 IME 移动不能自行触发取消',
      );
      expect(recorder.stopCalls, 0);
      expect(recorder.cancelCalls, 0);
      _expectOverlayTextStyle(tester);

      if (cancel) {
        await gesture.moveBy(const Offset(0, -70));
        await tester.pump();
        expect(
          tester
              .widget<VoiceRecordingOverlay>(find.byType(VoiceRecordingOverlay))
              .cancelArmed,
          isTrue,
        );
      }
      await gesture.up();
      await tester.pump();
      expect(find.byType(VoiceRecordingOverlay), findsNothing);
      if (cancel) {
        await tester.pumpAndSettle();
        expect(recorder.cancelCalls, 1);
        expect(recorder.stopCalls, 0);
        expect(asr.callCount, 0);
        expect(polisher.callCount, 0);
        expect(llm.callCount, 0);
        expect(container.read(chatControllerProvider).entries, isEmpty);
      } else {
        final submitted = container.read(chatControllerProvider).entries;
        expect(submitted, hasLength(1));
        expect(submitted.single.role, ChatRole.user);
        expect(submitted.single.voiceStatus, VoiceMessageStatus.processing);
        expect(recorder.stopCalls, 1);
        expect(recorder.cancelCalls, 0);
        expect(asr.callCount, 1);
        final voiceId = submitted.single.id;

        asr.completeGate();
        await tester.pumpAndSettle();
        final userEntries = container
            .read(chatControllerProvider)
            .entries
            .where((entry) => entry.role == ChatRole.user);
        expect(userEntries, hasLength(1));
        expect(userEntries.single.id, voiceId);
        expect(userEntries.single.text, '这是一条语音消息');
        expect(userEntries.single.voiceStatus, VoiceMessageStatus.ready);
        expect(recorder.startCalls, 1);
        expect(recorder.stopCalls, 1);
        expect(asr.callCount, 1);
        expect(polisher.callCount, 1);
        expect(llm.callCount, 1);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    });
  }

  group('对话页外壳 · 无顶栏', () {
    testWidgets('没有 AppBar、品牌字与顶栏三入口；Scaffold.appBar 为 null', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();

      expect(find.byType(ChatPage), findsOneWidget, reason: '前提：对话页在场');
      expect(find.byType(AppBar), findsNothing, reason: '对话页不再有 AppBar');
      final scaffold = tester.widget<Scaffold>(_chatScaffold());
      expect(scaffold.appBar, isNull);
      expect(find.text('CC'), findsNothing, reason: '顶栏不再有孤立品牌字，入口统一收进灵动岛');
      for (final tooltip in <String>['数据中心', '设置', '更多']) {
        expect(
          find.byTooltip(tooltip),
          findsNothing,
          reason: '顶栏入口「$tooltip」已移除',
        );
      }
      expect(find.byIcon(Icons.more_vert), findsNothing);
      expect(find.byIcon(Icons.storage_outlined), findsNothing);
      expect(find.byIcon(Icons.settings_outlined), findsNothing);
      expect(find.byType(PopupMenuButton<String>), findsNothing);
      expect(find.text('清空对话历史'), findsNothing, reason: '入口已迁出对话页');

      // 页面结构不变：消息流（「回到最新」浮钮为消息流上的覆盖层）→ 胶囊输入区。
      expect(find.byType(DegradationBanner), findsNothing);
      expect(_flow(), findsOneWidget);
      expect(find.byType(ChatComposer), findsOneWidget);
    });

    testWidgets('状态栏样式随主题：浅色暗字 / 深色亮字，背景透明，不碰系统导航栏', (tester) async {
      const cases = <(ThemeMode, Brightness)>[
        (ThemeMode.light, Brightness.dark),
        (ThemeMode.dark, Brightness.light),
      ];
      for (final (ThemeMode mode, Brightness iconBrightness) in cases) {
        await tester.pumpWidget(_host(themeMode: mode));
        await tester.pumpAndSettle();

        final regionFinder = find
            .descendant(
              of: find.byType(ChatPage),
              matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
            )
            .first;
        expect(
          regionFinder,
          findsOneWidget,
          reason: '对话页自己写状态栏样式（不再依赖 AppBar）',
        );
        final style = tester
            .widget<AnnotatedRegion<SystemUiOverlayStyle>>(regionFinder)
            .value;
        expect(
          style.statusBarColor,
          Colors.transparent,
          reason: 'bg 底色铺到状态栏后面',
        );
        expect(
          style.statusBarIconBrightness,
          iconBrightness,
          reason: 'Android：浅色主题暗字 / 深色主题亮字（$mode）',
        );
        expect(
          style.statusBarBrightness,
          iconBrightness == Brightness.dark
              ? Brightness.light
              : Brightness.dark,
          reason: 'iOS 口径相反（$mode）',
        );
        expect(
          style.systemStatusBarContrastEnforced,
          isFalse,
          reason: 'Android 不再给透明状态栏叠白色对比度遮罩',
        );
        expect(
          style.systemNavigationBarColor,
          isNull,
          reason: '不套用 .light / .dark 常量（它们带导航栏颜色）',
        );
        expect(style.systemNavigationBarIconBrightness, isNull);
        expect(style.systemNavigationBarDividerColor, isNull);
      }
    });
  });

  group('对话页外壳 · 安全区', () {
    testWidgets('padding.top = 44：消息流与渐隐延伸进状态栏区域，横幅留在安全区', (tester) async {
      _useDprOne(tester);
      tester.view.padding = const FakeViewPadding(top: 44);
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();

      final screenHeight =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      expect(
        MediaQuery.paddingOf(tester.element(find.byType(ChatPage))).top,
        moreOrLessEquals(44, epsilon: 0.5),
        reason: '前提：对话页读到 44dp 顶部安全区',
      );
      final scaffoldRect = tester.getRect(_chatScaffold());
      expect(
        scaffoldRect.top,
        moreOrLessEquals(0, epsilon: 0.5),
        reason: 'Scaffold 从屏幕顶端铺起（bg 在状态栏后面）',
      );
      expect(
        scaffoldRect.height,
        moreOrLessEquals(screenHeight, epsilon: 0.5),
        reason: 'Scaffold 满屏',
      );

      final flowRect = tester.getRect(_flow());
      expect(
        flowRect.top,
        moreOrLessEquals(0, epsilon: 0.5),
        reason: '消息列表从屏幕顶部绘制，使旧消息滚入状态栏后淡出',
      );
      final fadeRect = tester.getRect(
        find.byKey(const Key('chat-message-fade')),
      );
      expect(fadeRect.top, 0, reason: '渐隐绘制层从屏幕顶部覆盖状态栏');
      expect(fadeRect, flowRect, reason: '渐隐遮罩包住整个消息视口');
      final capsuleRect = tester.getRect(_capsule());
      final listPadding =
          tester.widget<ListView>(_flow()).padding! as EdgeInsets;
      expect(flowRect.bottom - capsuleRect.top, 51);
      expect(flowRect.left + listPadding.left, capsuleRect.left);
      expect(flowRect.right - listPadding.right, capsuleRect.right);
      expect(flowRect.bottom - listPadding.bottom, lessThan(capsuleRect.top));
      expect(
        scaffoldRect.bottom - flowRect.bottom,
        greaterThan(0),
        reason: '消息在 AI 提示上方淡出',
      );
      expect(find.byKey(const Key('chat-message-fade')), findsOneWidget);
      final fade = tester.widget<ShaderMask>(
        find.byKey(const Key('chat-message-fade')),
      );
      expect(fade.blendMode, BlendMode.dstIn);
      expect(fade.shaderCallback, isNotNull);
      final shader = fade.shaderCallback(const Rect.fromLTWH(0, 0, 100, 800));
      expect(shader, isA<Shader>(), reason: '渐隐蒙层覆盖整段消息视口');
      expect(find.byType(ListView), findsOneWidget);
    });

    testWidgets('渐隐蒙层不遮输入区，降级横幅仍位于状态栏下方', (tester) async {
      _useDprOne(tester);
      tester.view.padding = const FakeViewPadding(top: 44, bottom: 24);
      await tester.pumpWidget(
        _app(
          llm: ScriptedLlmClient(
            responses: <List<LlmEvent>>[
              <LlmEvent>[const Fail(LlmError.network)],
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('chat-input')), '你好');
      await tester.pump();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();
      final fadeRect = tester.getRect(
        find.byKey(const Key('chat-message-fade')),
      );
      final bannerRect = tester.getRect(find.byType(DegradationBanner));
      expect(fadeRect.bottom - tester.getRect(_capsule()).top, 51);
      expect(bannerRect.top, greaterThanOrEqualTo(44));
    });

    testWidgets('padding.top = 44 且无密钥：连接 AI 卡在状态栏之下', (tester) async {
      _useDprOne(tester);
      tester.view.padding = const FakeViewPadding(top: 44);
      await tester.pumpWidget(_app(keyStore: FakeKeyStore(null)));
      await tester.pumpAndSettle();

      expect(find.byType(DegradationBanner), findsNothing);
      expect(
        tester.getRect(find.byKey(const Key('connect-ai-card'))).top,
        greaterThanOrEqualTo(44),
        reason: '连接 AI 卡不进入状态栏区域',
      );
      expect(
        tester.getRect(_flow()).top,
        moreOrLessEquals(0, epsilon: 0.5),
        reason: '消息列表视口和渐隐绘制从屏幕顶部起，首条内容通过列表内边距避开状态栏',
      );
      final list = tester.widget<ListView>(_flow());
      expect(
        (list.padding! as EdgeInsets).top,
        greaterThan(44),
        reason: '首条内容避开安全区',
      );
    });

    testWidgets('底部安全区只由输入区处理一次：padding.bottom = 34 → 胶囊恰好上移 34', (
      tester,
    ) async {
      _useDprOne(tester);
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      final withoutInset = tester.getRect(_capsule()).bottom;

      tester.view.padding = const FakeViewPadding(bottom: 34);
      await tester.pumpAndSettle();

      final withInset = tester.getRect(_capsule()).bottom;
      expect(
        withoutInset - withInset,
        moreOrLessEquals(34, epsilon: 0.5),
        reason: '底部安全区恰好处理一次（SafeArea.bottom=false，不替输入区吃第二次）',
      );
      // 输入区内部仍读得到底部安全区（没有被外层 SafeArea 吃掉）。
      expect(
        MediaQuery.paddingOf(tester.element(find.byType(ChatComposer))).bottom,
        moreOrLessEquals(34, epsilon: 0.5),
      );
    });

    testWidgets('键盘弹出（viewInsets.bottom = 300）：胶囊在键盘上沿之上，顶部安全区照常', (
      tester,
    ) async {
      const keyboardHeight = 300.0;
      _useDprOne(tester);
      tester.view.padding = const FakeViewPadding(top: 44);
      tester.view.viewInsets = const FakeViewPadding(bottom: keyboardHeight);
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();

      final screenHeight =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      final keyboardTop = screenHeight - keyboardHeight;
      final capsuleRect = tester.getRect(_capsule());
      expect(capsuleRect.height, greaterThan(0));
      expect(
        capsuleRect.bottom,
        lessThanOrEqualTo(keyboardTop),
        reason: '胶囊不被键盘遮挡（CHAT-AC-21）',
      );
      expect(
        keyboardTop - capsuleRect.bottom,
        lessThan(44),
        reason: '胶囊紧贴键盘上沿（只隔输入区自身的内边距）',
      );
      expect(
        tester.getRect(_flow()).top,
        moreOrLessEquals(0, epsilon: 0.5),
        reason: '键盘不影响消息列表从屏幕顶部绘制',
      );
      expect(
        tester.getRect(_flow()).bottom - capsuleRect.top,
        51,
        reason: '键盘弹出时，渐隐区依然从胶囊上沿开始',
      );
    });
  });

  group('对话页外壳 · 空态引导与灵动岛', () {
    testWidgets('无密钥：首屏显示连接 AI 卡与灵动岛', (tester) async {
      await tester.pumpWidget(_app(keyStore: FakeKeyStore(null)));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('connect-ai-card')), findsOneWidget);
      expect(find.byKey(const Key('connect-ai-title')), findsOneWidget);
      expect(find.byKey(const Key('connect-ai-button')), findsOneWidget);
      expect(find.text('先逛逛'), findsOneWidget);
      expect(find.text('去设置'), findsNothing);
      expect(find.byKey(const Key('island-capsule')), findsOneWidget);
    });

    testWidgets('文字已分配且密钥可用：两句引导与灵动岛同样在场', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();

      expect(find.text(_emptyTitle), findsOneWidget);
      expect(find.text(_emptySubtitle), findsOneWidget);
      expect(find.byKey(const Key('island-capsule')), findsOneWidget);
      expect(find.text('去设置'), findsNothing, reason: '有密钥不需要去设置入口');
    });

    testWidgets('安装本地模型仍需分配文字对话，保存返回后显示已连接卡，不自动进入对话', (tester) async {
      _useDprOne(tester);
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeModelsProvider.overrideWith((_) async => {'vl'}),
            keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('connect-ai-card')), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ChatPage)),
      );

      await tester.tap(find.byKey(const Key('connect-ai-button')));
      await tester.pumpAndSettle();
      expect(find.text('模型管理'), findsOneWidget);
      await tester.tap(find.text('AI 能力'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('文字对话'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('本机 · '));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(
        container.read(modelPoolProvider).localFor(AiCapability.text),
        'vl',
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 120));
      }
      expect(find.text('已连接'), findsOneWidget);
      expect(find.byKey(const Key('connect-ai-continue')), findsOneWidget);
      expect(find.text(_emptyTitle), findsNothing);

      await tester.tap(find.byKey(const Key('connect-ai-continue')));
      await tester.pumpAndSettle();
      expect(find.text(_emptyTitle), findsOneWidget);
    });

    testWidgets('有消息后空态文案消失，灵动岛保持常驻', (tester) async {
      await tester.pumpWidget(
        _app(
          llm: ScriptedLlmClient(
            responses: <List<LlmEvent>>[
              <LlmEvent>[const TextDelta('收到'), const Done()],
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(_emptyTitle), findsOneWidget);

      await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐 35');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();

      expect(find.text(_emptyTitle), findsNothing);
      expect(find.text(_emptySubtitle), findsNothing);
      expect(find.byKey(const Key('island-capsule')), findsOneWidget);
      expect(find.text('记一笔午餐 35'), findsOneWidget, reason: '前提：这句按普通消息入流');
    });
  });

  group('对话页外壳 · 超限就地提示（CHAT-AC-04）', () {
    testWidgets('草稿超过 2000 字：提示行紧贴胶囊上方；降回上限内即消失', (tester) async {
      _useDprOne(tester);
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      expect(_overLimitHint(), findsNothing, reason: '平时不占位');
      expect(find.text('没有更早的消息了'), findsNothing, reason: '空态不显示历史结束提示');

      await tester.enterText(find.byKey(const Key('chat-input')), 'a' * 2001);
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: _overLimitHint(), matching: find.text('超出上限，请精简')),
        findsOneWidget,
      );
      // ⚠️ 提示只能在胶囊**上方**：输入区自己处理底部安全区，提示放到胶囊
      //    下方会把它挤进安全区（CHAT-AC-21）。
      expect(find.byType(SnackBar), findsNothing, reason: '已有就地反馈与计数，不重复短暂提示');
      final hintRect = tester.getRect(_overLimitHint());
      final capsuleRect = tester.getRect(_capsule());
      expect(hintRect.height, greaterThan(0));
      expect(
        hintRect.bottom,
        lessThanOrEqualTo(capsuleRect.top),
        reason: '提示行在胶囊上方',
      );
      final counterRect = tester.getRect(find.text('2001/2000'));
      expect(counterRect.top, greaterThanOrEqualTo(hintRect.bottom));
      expect(counterRect.bottom, lessThanOrEqualTo(capsuleRect.top));
      expect(
        capsuleRect.top - counterRect.bottom,
        lessThanOrEqualTo(8.5),
        reason: 'AD-045：提示和计数均在胶囊上方，计数紧贴胶囊',
      );
      expect(
        hintRect.bottom,
        moreOrLessEquals(
          tester.getRect(find.byKey(const Key('chat-composer'))).top,
          epsilon: 0.5,
        ),
        reason: '提示行紧接输入区上沿（中间不夹别的东西）',
      );
      expect(
        find.text('2001/2000'),
        findsOneWidget,
        reason: '输入区自己的计数行仍在（与提示同源：evaluateComposer）',
      );

      // 降回上限内 → 提示消失（不是一次出现就常驻）。
      await tester.enterText(find.byKey(const Key('chat-input')), 'a' * 2000);
      await tester.pumpAndSettle();
      expect(_overLimitHint(), findsNothing);
      expect(find.text('2001/2000'), findsNothing);
    });
  });
}
