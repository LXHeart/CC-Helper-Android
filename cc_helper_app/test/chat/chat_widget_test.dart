import 'package:cc_helper_app/widgets/line_icons.dart';
// ============================================================================
// test/chat/chat_widget_test.dart —— 对话页 widget 测试
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §7
//       · CHAT-AC-01（无 key → 首屏连接 AI 卡 + 先逛逛 + 不白屏）
//       · CHAT-AC-03（纯空白不可发送）
//       · CHAT-AC-04（>2000 禁发 + 就地提示）
//       · CHAT-AC-06（失败就地标记 + 重试 / 放弃）
//       + design-spec §2.8（降级横幅两态）
// ============================================================================

import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/agent/cards.dart';
import 'package:cc_helper_app/chat/prompts.dart';
import 'package:cc_helper_app/chat/widgets/degradation_banner.dart';
import 'package:cc_helper_app/chat/widgets/message_bubble.dart';
import 'package:cc_helper_app/chat/widgets/result_card.dart';
import 'package:cc_helper_app/chat/widgets/scroll_to_latest_fab.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cc_helper_app/agent/chat_history.dart';

import '../support/mocks.dart';
import '../support/scripted_chat_models.dart';

/// 假历史源（分页可编排）。
class _FakeHistorySource implements ChatHistorySource {
  _FakeHistorySource(this.entries);

  final List<ChatHistoryEntry> entries;
  int calls = 0;

  @override
  Future<ChatHistoryPage> loadOlder({String? beforeId, int limit = 50}) async {
    calls += 1;
    return ChatHistoryPage(entries: entries, hasMore: false);
  }
}

/// 读取必失败的假历史源（B05-3 读失败分态用）。
class _ThrowingHistorySource implements ChatHistorySource {
  @override
  Future<ChatHistoryPage> loadOlder({String? beforeId, int limit = 50}) async {
    throw Exception('模拟读档损坏');
  }
}

/// 空回调。
void _noop() {}

/// 包一层主题。
Widget _themed(Widget child) {
  return MaterialApp(
    theme: buildTheme(AppTokens.light),
    home: Scaffold(body: child),
  );
}

void main() {
  group('降级横幅两态', () {
    testWidgets('无 key：横幅不显示，由首屏连接 AI 卡引导', (tester) async {
      await tester.pumpWidget(
        _themed(const DegradationBanner(availability: AgentAvailability.noKey)),
      );
      expect(find.textContaining('本地规则模式（能力受限）'), findsNothing);
      expect(find.text('去设置'), findsNothing);
      expect(tester.getSize(find.byType(DegradationBanner)).height, 0);
    });

    testWidgets('断网横幅具有 16dp 页边距、令牌圆角且动作热区不缩小', (tester) async {
      await tester.pumpWidget(
        _themed(
          const DegradationBanner(availability: AgentAvailability.offline),
        ),
      );
      final banner = find.byType(DegradationBanner);
      expect(
        find.descendant(of: banner, matching: find.textContaining('连接不上服务')),
        findsOneWidget,
      );
      expect(find.text('重试'), findsOneWidget);
      final bannerPadding = tester.widget<Padding>(
        find.descendant(of: banner, matching: find.byType(Padding)).first,
      );
      expect(bannerPadding.padding, const EdgeInsets.symmetric(horizontal: 16));
      final container = tester.widget<Container>(
        find.descendant(of: banner, matching: find.byType(Container)).first,
      );
      final decoration = container.decoration! as BoxDecoration;
      expect(
        (decoration.borderRadius! as BorderRadius).topLeft,
        AppTokens.light.radius('r-sm'),
      );
      expect(decoration.border, isNull);
      expect(tester.getSize(banner).height, greaterThanOrEqualTo(44));
      expect(
        tester.getSize(find.byType(TextButton)).height,
        greaterThanOrEqualTo(44),
      );
    });

    testWidgets('恢复：横幅自动消失（不占位）', (tester) async {
      await tester.pumpWidget(
        _themed(
          const DegradationBanner(availability: AgentAvailability.normal),
        ),
      );
      expect(
        find.descendant(
          of: find.byType(DegradationBanner),
          matching: find.textContaining('本地规则模式'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(DegradationBanner),
          matching: find.textContaining('连接不上服务'),
        ),
        findsNothing,
      );
      expect(find.byType(DegradationBanner), findsOneWidget);
      expect(tester.getSize(find.byType(DegradationBanner)).height, 0);
    });
  });

  group('对话页', () {
    testWidgets('聊天页 C 样式：浅深主题与 320dp / 2× 大字布局', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      for (final tokens in <AppTokenSet>[AppTokens.light, AppTokens.dark]) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              llmClientProvider.overrideWithValue(ScriptedLlmClient()),
              keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
            ],
            child: MaterialApp(
              theme: buildTheme(tokens),
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(320, 800),
                  textScaler: TextScaler.linear(2),
                ),
                child: ChatPage(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // ① 无顶栏：数据中心 / 设置 / 「更多」三个入口与溢出菜单整体移除；
        //    AD-042 修订（AD-046 §一）后品牌字随方向 C 空态 hero 回归。
        expect(find.byType(AppBar), findsNothing, reason: '对话页不再有 AppBar');
        expect(find.byKey(const Key('connect-ai-card')), findsOneWidget);
        expect(find.text('CC'), findsNothing, reason: '不再有孤立的顶栏品牌字，入口统一收进灵动岛');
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

        // ② 底部胶囊输入栏：左相机槽钮 → 中间输入框 → 右侧固定加号。
        final capsuleFinder = find.byKey(const Key('chat-capsule'));
        expect(capsuleFinder, findsOneWidget);
        final capsuleRect = tester.getRect(capsuleFinder);
        final cameraRect = tester.getRect(
          find.byKey(const Key('chat-camera-button')),
        );
        final inputRect = tester.getRect(find.byKey(const Key('chat-input')));
        final attachRect = tester.getRect(
          find.byKey(const Key('chat-attach-button')),
        );
        expect(
          find.byKey(const Key('chat-send-button')),
          findsNothing,
          reason: '空稿没有发送钮',
        );
        expect(
          cameraRect.right,
          lessThanOrEqualTo(inputRect.left + 0.5),
          reason: '相机槽钮在输入框左侧',
        );
        expect(
          inputRect.right,
          lessThanOrEqualTo(attachRect.left + 0.5),
          reason: '右槽在输入框右侧',
        );
        for (final rect in <Rect>[cameraRect, attachRect, inputRect]) {
          expect(
            rect.left,
            greaterThanOrEqualTo(capsuleRect.left - 0.5),
            reason: '槽钮与输入框不出胶囊左缘',
          );
          expect(
            rect.right,
            lessThanOrEqualTo(capsuleRect.right + 0.5),
            reason: '槽钮与输入框不出胶囊右缘',
          );
        }
        for (final rect in <Rect>[cameraRect, attachRect]) {
          expect(
            rect.width,
            greaterThanOrEqualTo(44),
            reason: '槽钮命中区 ≥44dp（design-spec §7.1）',
          );
          expect(rect.height, greaterThanOrEqualTo(44));
        }
        expect(
          capsuleRect.right,
          lessThanOrEqualTo(320),
          reason: '胶囊不出 320dp 窄屏',
        );

        // ③ 令牌：card 表面 + 细描边 + 轻投影；输入框自身无底色。
        final capsule = tester.widget<Container>(capsuleFinder);
        final capsuleDecoration = capsule.decoration! as BoxDecoration;
        expect(capsuleDecoration.color, tokens.color('card'));
        expect(
          capsuleDecoration.border,
          Border.all(color: tokens.color('line')),
        );
        expect(
          capsuleDecoration.borderRadius,
          BorderRadius.all(tokens.radius('r-composer')),
        );
        expect(capsuleDecoration.boxShadow, tokens.shadow('sh1'));
        final inputDecoration = tester
            .widget<TextField>(find.byKey(const Key('chat-input')))
            .decoration!;
        expect(inputDecoration.filled, isFalse, reason: '底色由胶囊承担，输入框不再 filled');
        expect(inputDecoration.fillColor, isNull);
        // 输入区外层改为无底色 Padding，聊天画布底色直接透出。
        final composer = tester.widget<Padding>(
          find.byKey(const Key('chat-composer')),
        );
        expect(composer.child, isA<Column>());
        expect(
          tester.getRect(find.byKey(const Key('chat-camera-button'))).right,
          lessThanOrEqualTo(320),
        );
        expect(tester.takeException(), isNull, reason: '窄屏大字聊天布局不溢出');
        const bubbleText = '这是一条助手消息，用于检查气泡的表面层级和正文排版。';
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(tokens),
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 800),
                textScaler: TextScaler.linear(2),
              ),
              child: Scaffold(
                body: MessageBubble(
                  entry: ChatEntry(
                    id: 'style-entry',
                    role: ChatRole.agent,
                    text: bubbleText,
                    status: ChatStatus.done,
                    createdAt: DateTime.utc(2026, 12, 2, 10),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final bubbleFinder = find.byWidgetPredicate(
          (widget) => widget is Container && widget.padding == EdgeInsets.zero,
        );
        expect(bubbleFinder, findsOneWidget);
        final bubbleDecoration =
            tester.widget<Container>(bubbleFinder).decoration! as BoxDecoration;
        expect(
          bubbleDecoration.color,
          isNull,
          reason: '曜石灵岛 assistant 回复使用无底色文本',
        );
        expect(bubbleDecoration.border, isNull, reason: '助手气泡无描边');
        expect(
          (bubbleDecoration.borderRadius! as BorderRadius).bottomLeft,
          Radius.zero,
          reason: '回复文本没有容器圆角',
        );
        expect(
          (bubbleDecoration.borderRadius! as BorderRadius).bottomRight,
          Radius.zero,
        );
        // 方向 C：agent 消息无头像、无每条时间戳（时间呈页面层居中分割行）。
        expect(
          find.byIcon(Icons.notifications_none),
          findsNothing,
          reason: 'AD-046 §四④：对话页无头像',
        );
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is Text &&
                RegExp(r'^\d{2}:\d{2}$').hasMatch(widget.data ?? ''),
          ),
          findsNothing,
          reason: '气泡下不再有 HH:mm 时间戳',
        );
        final bodyFinder = find.descendant(
          of: bubbleFinder,
          matching: find.byType(SelectableText),
        );
        final body = tester.widget<SelectableText>(bodyFinder);
        expect(body.data, bubbleText);
        expect(tester.getRect(bodyFinder).right, lessThanOrEqualTo(320));
        final style = body.style!;
        expect(style.fontSize, AppFontScale.body.size);
        final defaultStyle = DefaultTextStyle.of(tester.element(bodyFinder));
        expect(
          defaultStyle.style.merge(style).fontWeight,
          AppFontScale.body.weight,
        );
        expect(style.height, AppFontScale.body.lineHeight);
        expect(style.color, tokens.color('text'));
        expect(tester.takeException(), isNull, reason: '窄屏大字气泡自然换行');
      }
    });

    testWidgets('无 key：进入对话页即见连接 AI 卡，可跳过进入本地规则模式（CHAT-AC-01）', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
            keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('connect-ai-card')), findsOneWidget);
      expect(find.byKey(const Key('connect-ai-title')), findsOneWidget);
      expect(find.byKey(const Key('connect-ai-button')), findsOneWidget);
      expect(find.text('先逛逛'), findsOneWidget);
      expect(find.textContaining('本地规则模式（能力受限）'), findsNothing);

      await tester.tap(find.byKey(const Key('connect-ai-skip')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('connect-ai-card')), findsNothing);
      expect(find.text('你好，今天想先处理什么？'), findsOneWidget);
      expect(find.byKey(const Key('island-capsule')), findsOneWidget);
    });

    testWidgets('纯空白不可发送（CHAT-AC-03）', (tester) async {
      final llm = ScriptedLlmClient();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            scriptedChatModels,
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('chat-input')), '    ');
      await tester.pumpAndSettle();
      // 胶囊输入栏：空稿（含纯空白）只保留加号。
      expect(
        find.byKey(const Key('chat-send-button')),
        findsNothing,
        reason: '纯空白时没有发送钮（CHAT-AC-03）',
      );
      expect(find.byKey(const Key('chat-attach-button')), findsOneWidget);
      expect(llm.callCount, 0);
    });

    testWidgets('超过 2000 字：禁发 + 就地提示，输入内容保留（CHAT-AC-04）', (tester) async {
      final llm = ScriptedLlmClient();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            scriptedChatModels,
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      final longText = 'a' * 2001;
      await tester.enterText(find.byKey(const Key('chat-input')), longText);
      await tester.pumpAndSettle();
      expect(find.text('超出上限，请精简'), findsOneWidget);
      expect(find.text('2001/2000'), findsOneWidget);
      final send = find.byKey(const Key('chat-send-button'));
      expect(send, findsOneWidget);
      expect(tester.widget<InkWell>(send).onTap, isNull);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(llm.callCount, 0, reason: '超限内容不可发送');
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('chat-input')))
            .controller!
            .text,
        longText,
        reason: '已输入内容保留可编辑',
      );
    });

    testWidgets('发送失败：就地标记 + 重试 / 放弃；重试成功（CHAT-AC-06）', (tester) async {
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const Fail(LlmError.network)],
          <LlmEvent>[const TextDelta('记好了'), const Done()],
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            scriptedChatModels,
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐 35');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();

      // 失败就地标记：气泡仍在 + 失败原因 + 重试 / 放弃。
      // ⚠️ **批 2 调整**：LLM 失败后规则兜底接管并**出结果卡片**（直接落库 + 卡片，
      //    AD-007）→ 消息流内容变高 → 自动滚到最新（design-spec §2.7）。
      //    因此断言用户气泡前**先滚回顶部**（ListView 只构建可见项）。
      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(find.text('记一笔午餐 35'), findsOneWidget);
      expect(find.text('网络不通，连不上服务。'), findsOneWidget);
      // AD-045：失败仍在消息中，语音阻断原因只在长按时短暂反馈；
      // 输入框下没有常驻提示，文字可继续输入。
      expect(find.text(ChatCopy.voiceBlockedOffline), findsNothing);
      expect(find.byKey(const Key('chat-voice-hint')), findsNothing);
      await tester.enterText(find.byKey(const Key('chat-input')), '还能接着输');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chat-attach-button')), findsOneWidget);
      expect(
        tester.widget<InkWell>(find.byKey(const Key('chat-send-button'))).onTap,
        isNotNull,
        reason: '断网态下文字输入可继续发送',
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('chat-input')))
            .textInputAction,
        TextInputAction.send,
        reason: '键盘动作提供文字发送',
      );
      expect(llm.callCount, 1, reason: '只验证可输入，没有真的发出去');
      await tester.enterText(find.byKey(const Key('chat-input')), '');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chat-retry-button')), findsOneWidget);
      expect(find.byKey(const Key('chat-abandon-button')), findsOneWidget);

      // 重试：同一条重跑 → 成功回复。
      // ⚠️ 批 2：重试走**同一个消息 id 的幂等作用域** → 若规则兜底已落库，
      //    命中「消息级已执行标记」→ 不重复落库（TOOL-AC-21）。
      await tester.tap(find.byKey(const Key('chat-retry-button')));
      await tester.pumpAndSettle();
      // 上面为了找重试钮已滚到顶部 → 新的回复在最下方，先滚回底部再断言。
      await tester.drag(find.byType(ListView), const Offset(0, -800));
      await tester.pumpAndSettle();
      expect(find.text('记好了'), findsOneWidget);
      expect(llm.callCount, 2, reason: '重试是同一条消息重跑');
    });

    testWidgets('放弃：消息标记为已放弃', (tester) async {
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const Fail(LlmError.network)],
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            scriptedChatModels,
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐 35');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();
      // 批 2：兜底会出结果卡片 → 内容变高 → 自动滚到最新；先滚回顶部找放弃钮。
      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-abandon-button')));
      await tester.pumpAndSettle();
      expect(find.text('已放弃'), findsOneWidget);
    });

    testWidgets('规则模式：未配 key 时不发任何请求，走本地规则应答', (tester) async {
      final llm = ScriptedLlmClient();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐 35');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();
      expect(llm.callCount, 0, reason: 'DoD 98：未配 key 不发任何请求');
      expect(find.textContaining('本地规则模式（能力受限）已识别'), findsOneWidget);
      // 批 2：规则模式**直接落库 + 出结果卡片**（AD-007）→ 金额同时出现在
      // 卡片摘要、卡片字段与兜底文案里（不再断言「恰好一处」）。
      expect(find.textContaining('¥35.00'), findsAtLeastNWidgets(1));
    });

    testWidgets('上滚分页：更早历史可加载，到底有提示', (tester) async {
      final history = _FakeHistorySource(<ChatHistoryEntry>[
        ChatHistoryEntry(
          id: 'old1',
          role: 'user',
          text: '更早的一条',
          createdAt: DateTime(2026, 11, 20, 9),
        ),
      ]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
            keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
            chatHistoryProvider.overrideWithValue(history),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      // 第一页历史进入消息流。
      expect(find.text('更早的一条'), findsOneWidget);
      expect(find.text('没有更早的消息了'), findsOneWidget);
      expect(history.calls, 1);
    });

    testWidgets('排队式：处理中继续发送 → 排队胶囊；上滚出「回到最新」钮', (tester) async {
      final llm = ScriptedLlmClient(autoClose: false);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            scriptedChatModels,
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 第一条：请求挂起（不结束）→ 处理中。
      await tester.enterText(find.byKey(const Key('chat-input')), '第一条');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();
      expect(find.text('正在思考…'), findsOneWidget);

      // 处理中继续发送 → 第二条带「排队中」胶囊。
      await tester.enterText(find.byKey(const Key('chat-input')), '第二条');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();
      expect(find.text('排队中'), findsOneWidget);
      expect(llm.callCount, 1, reason: '排队中的消息还没开始处理');

      // 第一条完成 → 第二条按序开始。
      llm.controllers[0].add(const TextDelta('第一条的回复'));
      llm.controllers[0].add(const Done());
      await tester.pumpAndSettle();
      expect(find.text('第一条的回复'), findsOneWidget);
      expect(llm.callCount, 2, reason: '第二条按序开始处理');
    });

    testWidgets('结果卡和趋势图展示使用浅深主题令牌', (tester) async {
      for (final tokens in <AppTokenSet>[AppTokens.light, AppTokens.dark]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(tokens),
            home: const Scaffold(
              body: ResultCard(
                card: CardPayload(
                  kind: CardKind.result,
                  module: CardModule.ledger,
                  summary: '已记一笔支出',
                  statusLabel: '成功',
                  status: ToolStatus.ok,
                  trend: <TrendPoint>[
                    TrendPoint(month: '2026-01', amountFen: 100000),
                    TrendPoint(month: '2026-02', amountFen: 200000),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final cardContainer = tester.widget<Container>(
          find.byWidgetPredicate(
            (widget) =>
                widget is Container &&
                widget.padding ==
                    const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
          ),
        );
        final cardDecoration = cardContainer.decoration! as BoxDecoration;
        final pine = tokens.id == 'light' ? PineTokens.light : PineTokens.dark;
        expect(cardDecoration.color, pine.color('card'));
        expect(
          (cardDecoration.borderRadius! as BorderRadius).topLeft,
          tokens.radius('r-sm'),
          reason: '松绿手帐结果卡 16 圆角',
        );
        expect(cardDecoration.boxShadow, pine.shadow('sh1'));
        expect(cardDecoration.border, isNull);
        expect(find.text('已记一笔支出'), findsOneWidget);
        expect(find.text('26-01'), findsOneWidget);
        expect(find.text('26-02'), findsOneWidget);
        expect(find.byType(CustomPaint), findsWidgets);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('回到最新浮钮浅深主题绘制单个圆钮（blue 底 + sh2 投影 + 白箭头），'
        '保留44dp热区（2026-12-07-c-5）', (tester) async {
      for (final tokens in <AppTokenSet>[AppTokens.light, AppTokens.dark]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(tokens),
            home: const Scaffold(
              body: Center(
                child: ScrollToLatestFab(
                  visible: true,
                  unread: 0,
                  onPressed: _noop,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.getSize(find.byType(ScrollToLatestFab)),
          const Size(44, 44),
          reason: '热区 ≥44（§2.7 / §7.1）',
        );
        final circleFinder = find
            .descendant(
              of: find.byType(ScrollToLatestFab),
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is Container &&
                    widget.decoration is BoxDecoration &&
                    (widget.decoration! as BoxDecoration).shape ==
                        BoxShape.circle,
              ),
            )
            .first;
        final circle = tester.widget<Container>(circleFinder);
        expect(
          tester.getSize(circleFinder),
          const Size(40, 40),
          reason: '视觉 40（§2.7「视觉40、热区≥44」）',
        );
        final decoration = circle.decoration! as BoxDecoration;
        expect(
          decoration.color,
          tokens.color('blue'),
          reason: '实底圆钮：浮在任意消息底色上箭头都可读',
        );
        expect(decoration.border, isNull);
        expect(decoration.boxShadow, tokens.shadow('sh2'));
        final icon = tester.widget<LineIcon>(
          find.descendant(
            of: find.byType(ScrollToLatestFab),
            matching: find.byWidgetPredicate(
              (widget) => widget is LineIcon && widget.name == 'arrowDown',
            ),
          ),
        );
        expect(icon.size, 20);
        expect(icon.color, tokens.color('chart-text'), reason: '纯白下箭头');
      }
    });

    testWidgets('回到最新浮动钮：可见性与未读角标（>9 显示 9+）', (tester) async {
      await tester.pumpWidget(
        _themed(
          const ScrollToLatestFab(visible: true, unread: 12, onPressed: _noop),
        ),
      );
      expect(find.text('9+'), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w is LineIcon && w.name == 'arrowDown'),
        findsOneWidget,
      );

      await tester.pumpWidget(
        _themed(
          const ScrollToLatestFab(visible: false, unread: 3, onPressed: _noop),
        ),
      );
      expect(find.text('3'), findsNothing, reason: '不可见时不显示角标');
      expect(
        find.byWidgetPredicate((w) => w is LineIcon && w.name == 'arrowDown'),
        findsNothing,
      );
    });

    testWidgets('回到最新浮钮：单个圆钮浮在消息流上（水平居中、输入区上方），'
        '该行两侧不再被整行白带遮住（2026-12-07-c-5）', (tester) async {
      final entries = <ChatHistoryEntry>[
        for (var i = 1; i <= 60; i++)
          ChatHistoryEntry(
            id: 'h$i',
            role: i.isOdd ? 'user' : 'agent',
            text: '历史第$i条',
            createdAt: DateTime(2026, 11, 22, 15, i % 60),
          ),
      ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
            scriptedChatModels,
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
            chatHistoryProvider.overrideWithValue(_FakeHistorySource(entries)),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      final listFinder = find.byKey(const Key('chat-message-list'));
      final composerFinder = find.byKey(const Key('chat-composer'));
      final viewportAtLatest = tester.getSize(listFinder).height;

      // 滚离底部 → 浮钮出现。
      await tester.drag(find.byType(ListView), const Offset(0, 400));
      await tester.pumpAndSettle();
      final fabFinder = find.byType(ScrollToLatestFab);
      final fabRect = tester.getRect(fabFinder);
      expect(
        tester.widget<ScrollToLatestFab>(fabFinder).visible,
        isTrue,
        reason: '从最新消息向下滑动浏览历史后显示回到底部按钮',
      );
      final screenWidth =
          tester.view.physicalSize.width / tester.view.devicePixelRatio;
      expect(
        (fabRect.center.dx - screenWidth / 2).abs(),
        lessThan(1.5),
        reason: '浮钮水平居中（用户参考图）',
      );
      expect(fabRect.width, 44, reason: '只有钮本身，不横向铺开成一条');

      // ① 不占位：浮钮显隐前后消息流视口高度一致。
      expect(
        tester.getSize(listFinder).height,
        viewportAtLatest,
        reason: '浮钮浮在消息流上，不挤占消息流视口（旧停靠带会让视口矮一截）',
      );
      // ② 消息流延伸到胶囊背后，浮钮仍停在输入区上方。
      final listRect = tester.getRect(listFinder);
      final composerRect = tester.getRect(composerFinder);
      expect(listRect.bottom, greaterThan(composerRect.top));
      // ③ 浮钮热区下沿距输入区 20dp，独立于消息的渐隐区。
      expect(
        fabRect.bottom,
        closeTo(composerRect.top - 20, 0.01),
        reason: '浮钮浮在渐隐区上方，热区下沿距输入区 20dp',
      );
      expect(fabRect.top, greaterThan(listRect.top));
      // ④ 该行两侧仍是消息流：与钮中心同高的左右两端命中消息列表、不命中浮钮。
      final listBox = tester.renderObject(listFinder);
      final fabBox = tester.renderObject(fabFinder);
      for (final probe in <Offset>[
        Offset(listRect.left + 8, fabRect.center.dy),
        Offset(listRect.right - 8, fabRect.center.dy),
      ]) {
        final result = tester.hitTestOnBinding(probe);
        expect(
          result.path.any((entry) => entry.target == listBox),
          isTrue,
          reason: '浮钮所在行的两侧必须仍是消息流（可见、可滚、可点）：$probe',
        );
        expect(
          result.path.any((entry) => entry.target == fabBox),
          isFalse,
          reason: '浮钮只在钮本身的位置拦截触摸：$probe',
        );
      }
      final centerHit = tester.hitTestOnBinding(fabRect.center);
      expect(
        centerHit.path.any((entry) => entry.target == fabBox),
        isTrue,
        reason: '钮中心可点',
      );
      // ⑤ 浮钮不属于滚动列表（不随消息滚动、不进列表项语义顺序）。
      expect(
        find.ancestor(of: fabFinder, matching: listFinder),
        findsNothing,
        reason: '浮钮是消息流的覆盖层，不是列表项',
      );
      // ⑥ 点击 → 回到底部并隐藏。
      await tester.tap(fabFinder);
      await tester.pumpAndSettle();
      expect(
        tester.widget<ScrollToLatestFab>(fabFinder).visible,
        isFalse,
        reason: '回到最新后浮钮隐藏',
      );
    });

    test('未读计数：不在底部时新消息累加未读', () {
      final container = ProviderContainer(
        overrides: [
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          scriptedChatModels,
          keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(chatControllerProvider.notifier);
      expect(container.read(chatControllerProvider).unread, 0);
      notifier.addUnread();
      notifier.addUnread();
      expect(container.read(chatControllerProvider).unread, 2);
      notifier.markRead();
      expect(container.read(chatControllerProvider).unread, 0);
    });

    testWidgets('键盘弹出时最新回复跟随底边，翻看历史时保留滚动位置', (tester) async {
      addTearDown(tester.view.resetViewInsets);
      final history = _FakeHistorySource([
        for (var i = 0; i < 60; i++)
          ChatHistoryEntry(
            id: 'k$i',
            role: i.isEven ? 'user' : 'agent',
            text: '回复$i',
            voiceStatus: i == 58 ? 'ready' : null,
            voiceDurationMs: i == 58 ? 3000 : null,
            createdAt: DateTime(2026, 12, 1, 12, i),
          ),
      ]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
            scriptedChatModels,
            keyStoreProvider.overrideWithValue(FakeKeyStore('test')),
            chatHistoryProvider.overrideWithValue(history),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      final list = find.byKey(const Key('chat-message-list'));
      final position = tester.widget<ListView>(list).controller!.position;
      expect(position.extentAfter, lessThan(1));
      await tester.longPress(find.byKey(const Key('chat-voice-play-k58')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-voice-transcribe-menu-k58')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chat-voice-transcript-k58')), findsOneWidget);
      expect(position.extentAfter, lessThan(1));
      final keyboard = FakeViewPadding(
        bottom: 240 * tester.view.devicePixelRatio,
      );
      tester.view.viewInsets = keyboard;
      await tester.pumpAndSettle();
      expect(position.extentAfter, lessThan(1));
      expect(
        tester.getBottomLeft(find.text('回复59')).dy,
        lessThan(tester.getTopLeft(find.byKey(const Key('chat-capsule'))).dy),
      );
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(position.extentAfter, lessThan(1));
      position.jumpTo(position.maxScrollExtent - 400);
      await tester.pumpAndSettle();
      final previous = position.pixels;
      tester.view.viewInsets = keyboard;
      await tester.pumpAndSettle();
      expect(position.pixels, closeTo(previous, 1));
    });

    testWidgets('键盘弹出：空稿时胶囊在键盘上沿之上；有稿时输入区与发送钮不被键盘遮挡（CHAT-AC-21）', (
      tester,
    ) async {
      const keyboardHeight = 300.0;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(400, 800),
            viewInsets: EdgeInsets.only(bottom: keyboardHeight),
          ),
          child: ProviderScope(
            overrides: [
              llmClientProvider.overrideWithValue(ScriptedLlmClient()),
              keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
            ],
            child: const CcHelperApp(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final screenHeight =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      // 胶囊输入栏：空稿时只有加号 → 断言整条胶囊在键盘上沿之上。
      expect(
        find.byKey(const Key('chat-send-button')),
        findsNothing,
        reason: '空稿时无键盘发送入口',
      );
      final capsuleRect = tester.getRect(find.byKey(const Key('chat-capsule')));
      expect(
        capsuleRect.bottom,
        lessThanOrEqualTo(screenHeight - keyboardHeight),
        reason: '空稿时胶囊不被键盘遮挡',
      );
      expect(capsuleRect.height, greaterThan(0));

      // 有稿：输入区、固定加号与发送钮不被键盘遮挡。
      await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐 35');
      await tester.pumpAndSettle();
      final inputRect = tester.getRect(find.byKey(const Key('chat-input')));
      final attachRect = tester.getRect(
        find.byKey(const Key('chat-attach-button')),
      );
      final sendRect = tester.getRect(
        find.byKey(const Key('chat-send-button')),
      );
      expect(
        inputRect.bottom,
        lessThanOrEqualTo(screenHeight - keyboardHeight),
      );
      expect(
        attachRect.bottom,
        lessThanOrEqualTo(screenHeight - keyboardHeight),
      );
      expect(sendRect.bottom, lessThanOrEqualTo(screenHeight - keyboardHeight));
      expect(inputRect.height, greaterThan(0));
    });

    testWidgets('草稿保留：切到设置页再回来，输入框内容仍在（CHAT-AC-19）', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
            keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('chat-input')), '没发出去的草稿');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('connect-ai-button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('模型管理'), findsOneWidget);
      expect(find.text('运行模式'), findsNothing);
      expect(find.text('AI 能力'), findsOneWidget);
      // 返回。
      await tester.binding.handlePopRoute();
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 120));
      }
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('chat-input')))
            .controller!
            .text,
        '没发出去的草稿',
      );
    });
  });

  group('批 2 · 跨进程 id 唯一性（D-B2-01 走查缺陷回归）', () {
    // ⚠️ 缺陷背景（2026-11-22 V4 断网复验实测发现）：旧 `_nextId()` 每进程
    //    从 `m1` 重计数 → 重启后与已装载历史的 `m1` 撞 id → LLM 失败接管的
    //    `_find(id)` **首命中历史旧条目** → 把历史里的「记一笔午餐 35」当新
    //    消息重放解析并**重复落库**（设备账本多出一笔 ¥35）。
    testWidgets('失败接管不重放历史旧句：历史 m1 与新消息不撞 id', (tester) async {
      final history = _FakeHistorySource(<ChatHistoryEntry>[
        ChatHistoryEntry(
          id: 'm1',
          role: 'user',
          text: '记一笔午餐 35',
          createdAt: DateTime(2026, 11, 22, 16, 24),
        ),
        ChatHistoryEntry(
          id: 'm3',
          role: 'agent',
          text: '本地规则模式（能力受限）已识别：已记一笔支出 · ¥35.00。已经记上了。',
          createdAt: DateTime(2026, 11, 22, 16, 24, 1),
        ),
      ]);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const Fail(LlmError.network)],
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            scriptedChatModels,
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
            chatHistoryProvider.overrideWithValue(history),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('记一笔午餐 35'), findsOneWidget, reason: '历史先装载');

      // 发一条与任何句式都不匹配的英文 → LLM 断网失败 → 规则接管。
      await tester.enterText(
        find.byKey(const Key('chat-input')),
        'test offline 1',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();

      expect(llm.callCount, 1);
      // 接管应答针对**新消息原文**（覆盖不到 → 如实说明），不是历史旧句。
      expect(find.textContaining('理解不了'), findsOneWidget);
      // 缺陷签名（旧版实测形态）：带降级前缀的「已记一笔支出」接管回复。
      expect(
        find.textContaining('已切本地规则模式。本地规则模式（能力受限）已识别：已记一笔支出'),
        findsNothing,
        reason: '历史旧句「记一笔午餐 35」被重放 = 旧版撞 id 缺陷复发',
      );
      // 历史旧气泡保持原样（不被误标失败/误删）。
      // ⚠️ 失败接管会出新回复 → 自动滚到最新 → 旧气泡滚出视口（ListView
      //    只构建可见项）→ 先滚回顶部再断言（与上方「发送失败」用例同款）。
      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(find.text('记一笔午餐 35'), findsOneWidget);
    });

    test('新消息 id 不与历史 id 撞号（进程内全局唯一）', () async {
      final history = _FakeHistorySource(<ChatHistoryEntry>[
        ChatHistoryEntry(
          id: 'm1',
          role: 'user',
          text: '记一笔午餐 35',
          createdAt: DateTime(2026, 11, 22, 16, 24),
        ),
        ChatHistoryEntry(
          id: 'm3',
          role: 'agent',
          text: '本地规则模式（能力受限）已识别：已记一笔支出 · ¥35.00。已经记上了。',
          createdAt: DateTime(2026, 11, 22, 16, 24, 1),
        ),
      ]);
      final container = ProviderContainer(
        overrides: [
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          chatHistoryProvider.overrideWithValue(history),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(chatControllerProvider.notifier);
      await notifier.initHistory();
      final beforeIds = container
          .read(chatControllerProvider)
          .entries
          .map((entry) => entry.id)
          .toSet();

      notifier.send('帮我把冰箱整理一下');
      await Future<void>.delayed(Duration.zero);

      final entries = container.read(chatControllerProvider).entries;
      final ids = entries.map((entry) => entry.id).toList();
      expect(ids.toSet().length, ids.length, reason: '会话内不得出现重复 id');
      expect(
        beforeIds.contains(ids.last),
        isFalse,
        reason: '新消息 id 不得撞上已装载的历史 id（旧版缺陷：重启后第一条又是 m1）',
      );
    });
  });

  group('AF-2 · LLM 上下文窗口（D-AF2-01 真连走查缺陷回归）', () {
    // ⚠️ 缺陷背景（2026-11-22 AF-2 真 key 联调实测发现，双缝合一）：
    //    ① 旧 `_buildRequest` 用 `.take(12)` 取**最旧** 12 条（entries 尾插新）
    //      → 历史超 12 条时触发消息自身掉出窗口，模型答非所问
    //      （实测：发记账句被答成历史牛奶线程的「缺生产日期年份」）；
    //    ② 无「当前消息」截断 → 排在后面、尚未处理的排队消息泄漏进本请求
    //      → 模型合并应答 + 后续轮次重复应答（实测 q2/q3 出两条相同气泡）。
    List<String> userContentsOf(LlmRequest req) => req.messages
        .where((message) => message.role == 'user')
        .map((message) => message.content)
        .toList();

    testWidgets('排队消息不泄漏进在途请求（q1 的请求不含 q2）', (tester) async {
      final llm = ScriptedLlmClient(autoClose: false);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            scriptedChatModels,
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('chat-input')), '第一条 alpha');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('chat-input')), '第二条 beta');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();

      expect(llm.callCount, 1, reason: '第一条在途，第二条应仍在排队');
      final firstContents = userContentsOf(llm.requests.first);
      expect(firstContents, contains('第一条 alpha'));
      expect(
        firstContents,
        isNot(contains('第二条 beta')),
        reason: '旧版缺陷签名：未处理的排队消息泄漏进在途请求上下文',
      );

      // 放行第一条 → 第二条出队，其请求包含前一轮对话与自身，不含更晚内容。
      llm.controllers.first.add(const Done());
      await llm.controllers.first.close();
      await tester.pumpAndSettle();
      expect(llm.callCount, 2);
      final secondContents = userContentsOf(llm.requests.last);
      expect(secondContents, contains('第二条 beta'));
      expect(secondContents, contains('第一条 alpha'), reason: '前一轮对话仍在窗口内');
    });

    test('上下文窗口取最新 12 条且必含触发消息（>12 条历史）', () async {
      final entries = <ChatHistoryEntry>[
        for (var i = 1; i <= 14; i++)
          ChatHistoryEntry(
            id: 'h$i',
            role: i.isOdd ? 'user' : 'agent',
            destination: scriptedEndpoint.fingerprint,
            text: '历史第$i条',
            createdAt: DateTime(2026, 11, 22, 15, i),
          ),
      ];
      final container = ProviderContainer(
        overrides: [
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          scriptedChatModels,
          keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          chatHistoryProvider.overrideWithValue(_FakeHistorySource(entries)),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(chatControllerProvider.notifier);
      await notifier.initHistory();

      notifier.send('新触发消息');
      await Future<void>.delayed(Duration.zero);

      final llm = container.read(llmClientProvider) as ScriptedLlmClient;
      expect(llm.callCount, 1);
      final req = llm.requests.first;
      expect(req.messages.first.role, 'system', reason: 'persona 系统提示在最前');
      final contents = req.messages.map((message) => message.content).toList();
      expect(contents, contains('新触发消息'), reason: '旧版缺陷签名：触发消息掉出最旧 12 条窗口');
      expect(
        contents,
        isNot(contains('历史第3条')),
        reason: '15 条取尾部 12：最旧 3 条被窗口淘汰',
      );
      expect(
        contents,
        contains('历史第4条'),
        reason: '第 4 条起应在窗口内（user/agent 均计入窗口）',
      );
    });

    test('D00b 请求断言：system 消息带设备本地今天（YYYY-MM-DD）', () async {
      final container = ProviderContainer(
        overrides: [
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          scriptedChatModels,
          keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(chatControllerProvider.notifier);
      notifier.send('麻烦你把明天领取外卖加到待办里面去');
      await Future<void>.delayed(Duration.zero);

      final llm = container.read(llmClientProvider) as ScriptedLlmClient;
      expect(llm.callCount, 1);
      final req = llm.requests.first;
      final system = req.messages.first;
      expect(system.role, 'system');
      // ⚠️ D00b：模型必须有确定的「今天」来源（不再为取日期被迫调用小工具）。
      expect(
        system.content,
        contains('当前设备本地日期'),
        reason: 'system 注入设备今天（D00b 请求断言）',
      );
      expect(
        RegExp(r'\d{4}-\d{2}-\d{2}').hasMatch(system.content),
        isTrue,
        reason: '日期为 YYYY-MM-DD 形态',
      );
      // 相对词由客户端换算的规则也在 system 里（模型不自己算日期）。
      expect(system.content, contains('客户端换算'));
    });
  });

  // ── 批 10 · S10-5 修复面（对话页·样式）─────────────────────────────────
  group('批 10 · S10-5 修复面', () {
    testWidgets('空流引导分态：有 key → 中性欢迎句，不再说「需要先配置模型密钥」'
        '（B05-3 / C03-4）', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
            scriptedChatModels,
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('需要先配置模型密钥'),
        findsNothing,
        reason: '有 key 的空态出现「缺密钥」引导 = 与事实矛盾（OV-3）',
      );
      expect(find.text('你好，今天想先处理什么？'), findsOneWidget, reason: '空态 hero 在场');
      expect(
        find.text('把一件小事交给我，剩下的慢慢来。'),
        findsOneWidget,
        reason: '空态副标与确认原型一致',
      );
      expect(find.text('去设置'), findsNothing, reason: '有 key 不需要去设置入口');
    });

    testWidgets('空流引导分态：历史读失败 → 只留错误行，不叠加引导'
        '（B05-3 / C03-4 · §2.7）', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
            scriptedChatModels,
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
            chatHistoryProvider.overrideWithValue(_ThrowingHistorySource()),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('对话历史读取失败'), findsOneWidget);
      expect(
        find.textContaining('需要先配置模型密钥'),
        findsNothing,
        reason: '读失败态不叠加空流引导',
      );
      expect(
        find.textContaining('你好，今天想先处理什么'),
        findsNothing,
        reason: '读失败不说空会话',
      );
    });

    testWidgets('降级横幅「重试」：确有失败条目 → 可见且真的重发同一条'
        '（B05-2 / S05-5）', (tester) async {
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const Fail(LlmError.network)],
          <LlmEvent>[const TextDelta('恢复了'), const Done()],
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            scriptedChatModels,
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('chat-input')),
        'hello retry',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();

      // 失败 → 横幅出现；有失败条目 → 「重试」可见（可见即有效）。
      // ⚠️ 用**精确文案**匹配横幅（规则接管的气泡也含「连接不上服务」子串）。
      expect(find.text('连接不上服务，已切本地规则模式'), findsOneWidget);
      // ⚠️ 失败气泡本身也带一个「重试」文本钮（message_bubble.dart）→
      //   全页 `find.text('重试')` 会命中 2 个 → 必须限定在横幅内定位。
      final bannerRetry = find.descendant(
        of: find.byType(DegradationBanner),
        matching: find.text('重试'),
      );
      expect(bannerRetry, findsOneWidget, reason: '横幅「重试」可见（可见即有效）');

      // 点横幅「重试」→ 重发同一条 → LLM 成功 → 横幅消失。
      await tester.tap(bannerRetry);
      await tester.pumpAndSettle();
      expect(llm.callCount, 2, reason: '重试 = 真的第二次调用（旧版只清未读角标）');
      expect(find.text('恢复了'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(DegradationBanner),
          matching: find.text('重试'),
        ),
        findsNothing,
        reason: '恢复 → 横幅自动消失',
      );
    });

    testWidgets('降级横幅「重试」：无失败条目 → 隐藏按钮（不摆死按钮）', (tester) async {
      await tester.pumpWidget(
        _themed(
          const DegradationBanner(
            availability: AgentAvailability.offline,
            retryAvailable: false,
          ),
        ),
      );
      expect(find.textContaining('连接不上服务'), findsOneWidget);
      expect(
        find.text('重试'),
        findsNothing,
        reason: '没有失败条目可重发 → 不渲染重试钮（B05-2）',
      );
    });

    testWidgets('未读角标深色档：danger-bg 底 + danger 字 + line-danger 描边'
        '（S02-4 · §7.3）', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(AppTokens.dark),
          home: const Scaffold(
            body: Center(
              child: ScrollToLatestFab(
                visible: true,
                unread: 3,
                onPressed: _noop,
              ),
            ),
          ),
        ),
      );
      final text = tester.widget<Text>(find.text('3'));
      expect(
        text.style!.color,
        AppTokens.dark.color('danger'),
        reason: '深色档字色 = --danger（白字对比度仅约 2.5:1，不沿浅色红底白字）',
      );
      final badge = tester.widget<Container>(
        find
            .ancestor(of: find.text('3'), matching: find.byType(Container))
            .first,
      );
      final decoration = badge.decoration! as BoxDecoration;
      expect(decoration.color, AppTokens.dark.color('danger-bg'));
      final border = decoration.border! as Border;
      expect(border.top.color, AppTokens.dark.color('danger'));
    });

    testWidgets('未读角标浅色档：danger 底 + 纯白字保持（V22）', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const Scaffold(
            body: Center(
              child: ScrollToLatestFab(
                visible: true,
                unread: 3,
                onPressed: _noop,
              ),
            ),
          ),
        ),
      );
      final text = tester.widget<Text>(find.text('3'));
      expect(text.style!.color, AppTokens.light.color('chart-text'));
      final badge = tester.widget<Container>(
        find
            .ancestor(of: find.text('3'), matching: find.byType(Container))
            .first,
      );
      final decoration = badge.decoration! as BoxDecoration;
      expect(decoration.color, AppTokens.light.color('danger'));
      expect(decoration.border, isNull);
    });
  });
}
