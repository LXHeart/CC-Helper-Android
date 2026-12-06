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
//   ⑥ 空态引导的页面入口提示行（无密钥 / 有密钥都有；无密钥态「去设置」仍在）；
//   ⑦ 输入超限的就地提示行（CHAT-AC-04：紧贴胶囊上方，降回上限内即消失）。
// ============================================================================

import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/chat/widgets/chat_composer.dart';
import 'package:cc_helper_app/chat/widgets/degradation_banner.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/mocks.dart';

/// 空态引导里的页面入口提示行（chat_page.dart 私有常量的对外可观察文案）。
const String _navHint = '直接对我说「打开设置」或「打开数据中心」，我来帮你打开。';

/// 包一层主题 + ProviderScope（**根层覆盖**：批 2 D-B3-03 实证）。
Widget _host({required ThemeMode themeMode}) {
  return ProviderScope(
    overrides: <Override>[
      llmClientProvider.overrideWithValue(ScriptedLlmClient()),
      keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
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

void main() {
  group('对话页外壳 · 无顶栏', () {
    testWidgets('没有 AppBar、品牌字与顶栏三入口；Scaffold.appBar 为 null', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();

      expect(find.byType(ChatPage), findsOneWidget, reason: '前提：对话页在场');
      expect(find.byType(AppBar), findsNothing, reason: '对话页不再有 AppBar');
      final scaffold = tester.widget<Scaffold>(_chatScaffold());
      expect(scaffold.appBar, isNull);
      expect(
        find.text('CC Helper'),
        findsNothing,
        reason: '顶栏不再有孤立品牌字（AD-042 修订后品牌字在空态 hero「我是 CC Helper」与语音胶囊）',
      );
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

      // 页面结构不变：降级横幅 → 消息流 → 浮钮停靠带 → 胶囊输入区。
      expect(find.byType(DegradationBanner), findsOneWidget);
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
    testWidgets('padding.top = 44：消息流从状态栏下沿开始，底色铺到状态栏后面', (tester) async {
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
      expect(flowRect.top, greaterThanOrEqualTo(44), reason: '消息流不进入状态栏区域');
      expect(
        flowRect.top,
        moreOrLessEquals(44, epsilon: 0.5),
        reason: '无降级横幅时消息流紧贴状态栏下沿',
      );
      expect(
        scaffoldRect.bottom - flowRect.bottom,
        greaterThan(0),
        reason: '消息流下方是输入区',
      );
    });

    testWidgets('padding.top = 44 且无密钥：降级横幅与空态引导都在状态栏之下', (tester) async {
      _useDprOne(tester);
      tester.view.padding = const FakeViewPadding(top: 44);
      await tester.pumpWidget(_app(keyStore: FakeKeyStore(null)));
      await tester.pumpAndSettle();

      final bannerRect = tester.getRect(find.byType(DegradationBanner));
      expect(bannerRect.top, greaterThanOrEqualTo(44), reason: '降级横幅不进入状态栏区域');
      expect(bannerRect.height, greaterThan(0), reason: '前提：无密钥横幅在场');
      expect(
        tester.getRect(find.text('去设置').first).top,
        greaterThanOrEqualTo(44),
        reason: '「去设置」按钮整个落在状态栏之下',
      );
      expect(
        tester.getRect(find.text(_navHint)).top,
        greaterThanOrEqualTo(44),
        reason: '空态引导的提示行也在状态栏之下',
      );
      expect(
        tester.getRect(_flow()).top,
        greaterThanOrEqualTo(bannerRect.bottom),
        reason: '消息流在横幅之下',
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
        moreOrLessEquals(44, epsilon: 0.5),
        reason: '键盘不影响顶部安全区',
      );
      expect(
        tester.getRect(_flow()).bottom,
        lessThanOrEqualTo(capsuleRect.top),
        reason: '消息流仍在输入区之上',
      );
    });
  });

  group('对话页外壳 · 空态引导的页面入口提示行', () {
    testWidgets('无密钥：提示行在场，「去设置」两处（横幅 + 空态引导）仍在', (tester) async {
      await tester.pumpWidget(_app(keyStore: FakeKeyStore(null)));
      await tester.pumpAndSettle();

      expect(find.text(_navHint), findsOneWidget, reason: '入口藏进对话后仍可发现');
      expect(find.text('我是 CC Helper'), findsOneWidget);
      expect(
        find.text('去设置'),
        findsNWidgets(2),
        reason: 'CHAT-AC-01：两处「去设置」不变',
      );
    });

    testWidgets('有密钥：提示行同样在场', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();

      expect(find.text(_navHint), findsOneWidget);
      expect(find.text('去设置'), findsNothing, reason: '有密钥不需要去设置入口');
    });

    testWidgets('有消息后提示行随空态一起消失（不是常驻装饰）', (tester) async {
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
      expect(find.text(_navHint), findsOneWidget);

      await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐 35');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();

      expect(find.text(_navHint), findsNothing);
      expect(find.text('记一笔午餐 35'), findsOneWidget, reason: '前提：这句按普通消息入流');
    });
  });

  group('对话页外壳 · 超限就地提示（CHAT-AC-04）', () {
    testWidgets('草稿超过 2000 字：提示行紧贴胶囊上方；降回上限内即消失', (tester) async {
      _useDprOne(tester);
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      expect(_overLimitHint(), findsNothing, reason: '平时不占位');

      await tester.enterText(find.byKey(const Key('chat-input')), 'a' * 2001);
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: _overLimitHint(), matching: find.text('超出上限，请精简')),
        findsOneWidget,
      );
      // ⚠️ 提示只能在胶囊**上方**：输入区自己处理底部安全区，提示放到胶囊
      //    下方会把它挤进安全区（CHAT-AC-21）。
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
