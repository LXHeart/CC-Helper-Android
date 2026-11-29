// ============================================================================
// test/chat/voice_composer_widget_test.dart —— 语音输入的**界面层**断言
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §2.5（CHAT-AC-22~34）
//       + docs/design/design-spec.md §2.6（语音钮互斥与置灰口径）
//
// 【覆盖】
//   ① 按住 → 松手 → 识别文本**回填输入框**（不自动发送；CHAT-AC-22）；
//   ② **互斥状态机**在界面上的表现：
//      手打文本 → 语音钮置灰（CHAT-AC-31）/ 语音稿在框 → 仍可用（CHAT-AC-32）/
//      整段清空 → 恢复可用（CHAT-AC-33）；
//   ③ **识别失败全错误类** → 如实提示 + 输入框不变 + **无消息入流**（CHAT-AC-28）；
//   ④ 权限被拒 → 置灰 + **就地引导**去系统设置（CHAT-AC-27）；
//   ⑤ 端到端：识别成功 → 回填 → 编辑 → 发送 → **落库 source=voice**
//      （CHAT-AC-23 / CHAT-AC-29）；整段清空后手打 → source=chat
//      （CHAT-AC-33 通道重判口径不变；manual→chat 修订见 AD-039①）。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/ai/asr_client.dart';
import 'package:cc_helper_app/ai/llm_client.dart'
    hide Auth, BadResponse, HttpOther, Network, NoKey, Timeout, Unknown;
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/composer_rules.dart';
import 'package:cc_helper_app/chat/prompts.dart';
import 'package:cc_helper_app/chat/widgets/chat_composer.dart';
import 'package:cc_helper_app/chat/widgets/result_card.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;

import '../support/mocks.dart';
import 'voice_fakes.dart';

/// 包一层主题 + ProviderScope（**根层覆盖**：批 2 D-B3-03 实证）。
Widget _host(Widget child) {
  return ProviderScope(
    child: MaterialApp(
      theme: buildTheme(AppTokens.light),
      home: Scaffold(body: child),
    ),
  );
}

/// 按住语音钮（**不等松手**）。
Future<void> _pressVoice(WidgetTester tester) async {
  await tester.startGesture(
    tester.getCenter(find.byKey(const Key('chat-voice-button'))),
  );
  await tester.pump();
  await tester.pump();
}

/// 松手（→ 停止录音并识别）。
Future<void> _releaseVoice(WidgetTester tester) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.byKey(const Key('chat-voice-button'))),
  );
  await tester.pump();
  await tester.pump();
  await gesture.up();
  await tester.pumpAndSettle();
}

/// 输入框当前文本。
String _inputText(WidgetTester tester) {
  return tester
      .widget<TextField>(find.byKey(const Key('chat-input')))
      .controller!
      .text;
}

/// 让事件循环把挂起的微任务跑完（控制器内部有 `unawaited` 的异步路径）。
Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('语音钮 · 互斥与置灰（AD-012 ⑬⑩）', () {
    testWidgets('手打文本存在 → 语音钮置灰 + 说明文案（CHAT-AC-31）', (tester) async {
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient();
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: asr,
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 空框 → 可用。
      expect(find.text(ChatCopy.voiceBlockedHandTyped), findsNothing);

      await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐');
      await tester.pumpAndSettle();

      // 手打文本 → 置灰（**非颜色线索**：说明文案出现）。
      expect(find.text(ChatCopy.voiceBlockedHandTyped), findsOneWidget);
      final listener = tester.widget<Listener>(
        find.byKey(const Key('chat-voice-button')),
      );
      expect(listener.onPointerDown, isNull, reason: '置灰态不可点（不触发录音）');

      // 整段清空 → 恢复可用。
      await tester.enterText(find.byKey(const Key('chat-input')), '');
      await tester.pumpAndSettle();
      expect(find.text(ChatCopy.voiceBlockedHandTyped), findsNothing);
      final restored = tester.widget<Listener>(
        find.byKey(const Key('chat-voice-button')),
      );
      expect(restored.onPointerDown, isNotNull);
    });

    testWidgets('语音稿在框 → 语音钮**保持可用**（可重说覆盖，CHAT-AC-32）', (tester) async {
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient(text: '记一笔午餐 35');
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: asr,
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _releaseVoice(tester);
      expect(_inputText(tester), '记一笔午餐 35');
      expect(find.text(ChatCopy.voiceBlockedHandTyped), findsNothing);

      // 语音稿在框 → 语音钮仍可点（**重录覆盖**，非拼接）。
      final listener = tester.widget<Listener>(
        find.byKey(const Key('chat-voice-button')),
      );
      expect(listener.onPointerDown, isNotNull);

      // 再按住重说 → **覆盖**原语音稿（非拼接）。
      asr.text = '记一笔晚餐 28';
      await _releaseVoice(tester);
      expect(_inputText(tester), '记一笔晚餐 28');
    });

    testWidgets('未配置 key → 语音钮置灰（CHAT-AC-25）', (tester) async {
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.noKey,
            voiceRecorder: FakeVoiceRecorder(),
            asrClient: FakeAsrClient(),
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(ChatCopy.voiceBlockedNoKey), findsOneWidget);
      final listener = tester.widget<Listener>(
        find.byKey(const Key('chat-voice-button')),
      );
      expect(listener.onPointerDown, isNull, reason: '置灰态不触发录音');
    });

    testWidgets('断网 → 语音钮置灰（CHAT-AC-26）', (tester) async {
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.offline,
            voiceRecorder: FakeVoiceRecorder(),
            asrClient: FakeAsrClient(),
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(ChatCopy.voiceBlockedOffline), findsOneWidget);
    });
  });

  group('语音钮 · 按住说话与回填（CHAT-AC-22）', () {
    testWidgets('按住 → 松手 → 识别文本回填输入框（**不自动发送**）', (tester) async {
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient(text: '记一笔午餐 35');
      final sent = <String>[];
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: asr,
            onSend: (String text, DraftOrigin origin) =>
                sent.add('$origin:$text'),
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _releaseVoice(tester);

      expect(recorder.startCalls, 1);
      expect(recorder.stopCalls, 1);
      expect(asr.callCount, 1);
      expect(_inputText(tester), '记一笔午餐 35');
      expect(sent, isEmpty, reason: '识别文本只回填，**不自动发送**');
      expect(find.text(ChatCopy.voiceFilled), findsOneWidget);
    });

    testWidgets('手指滑出按钮再松手 → 录音**正常收尾**（不留悬空录音）', (tester) async {
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient(text: '记一笔午餐 35');
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: asr,
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('chat-voice-button'))),
      );
      await tester.pump();
      await tester.pump();
      // 滑出按钮（超出 44dp 热区）→ 控件自身不再收到事件。
      await gesture.moveBy(const Offset(0, 160));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(recorder.stopCalls, 1, reason: '滑出后松手仍要收尾（不得悬空到 60s）');
      expect(asr.callCount, 1);
      expect(_inputText(tester), '记一笔午餐 35');
    });

    testWidgets('录音中：输入框位置换成「松手结束 · 正在听」提示条', (tester) async {
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: FakeVoiceRecorder(),
            asrClient: FakeAsrClient(),
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _pressVoice(tester);
      expect(find.byKey(const Key('chat-voice-recording')), findsOneWidget);
      expect(find.text(ChatCopy.voiceRecording), findsOneWidget);
      expect(find.byKey(const Key('chat-input')), findsNothing);
    });
  });

  group('识别失败 · 全错误类（CHAT-AC-28）', () {
    /// 跑一次失败，断言「如实提示 + 输入框不变 + 不入流」。
    Future<void> expectFailure(
      WidgetTester tester,
      AsrError error,
      String copy,
    ) async {
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient()..error = error;
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: asr,
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _releaseVoice(tester);

      expect(find.text(copy), findsOneWidget, reason: '如实提示可读原因');
      expect(_inputText(tester), isEmpty, reason: '失败不得回填（不猜值）');
    }

    testWidgets('NoKey → 鉴权类文案', (tester) async {
      await expectFailure(tester, const NoKey(), ChatCopy.voiceAuthFailed);
    });

    testWidgets('Auth → 鉴权类文案', (tester) async {
      await expectFailure(tester, const Auth(), ChatCopy.voiceAuthFailed);
    });

    testWidgets('Network → 网络类文案', (tester) async {
      await expectFailure(tester, const Network(), ChatCopy.voiceNetworkFailed);
    });

    testWidgets('Timeout → 超时文案', (tester) async {
      await expectFailure(tester, const Timeout(), ChatCopy.voiceTimeoutFailed);
    });

    testWidgets('NoValidSpeech → 没听清文案', (tester) async {
      await expectFailure(
        tester,
        const NoValidSpeech(),
        ChatCopy.voiceNoValidSpeech,
      );
    });

    testWidgets('TooLong → 超限文案', (tester) async {
      await expectFailure(tester, const TooLong(), ChatCopy.voiceLimitFailed);
    });

    testWidgets('PayloadTooLarge → 超限文案', (tester) async {
      await expectFailure(
        tester,
        const PayloadTooLarge(),
        ChatCopy.voiceLimitFailed,
      );
    });

    testWidgets('HttpOther → 其它文案', (tester) async {
      await expectFailure(tester, const HttpOther(500), ChatCopy.voiceFailed);
    });

    testWidgets('BadResponse → 其它文案', (tester) async {
      await expectFailure(tester, const BadResponse(), ChatCopy.voiceFailed);
    });

    testWidgets('Unknown → 其它文案', (tester) async {
      await expectFailure(tester, const Unknown(), ChatCopy.voiceFailed);
    });
  });

  group('权限被拒（CHAT-AC-27）', () {
    testWidgets('拒绝 RECORD_AUDIO → 语音置灰 + 就地引导去系统设置', (tester) async {
      final recorder = FakeVoiceRecorder(granted: false);
      final asr = FakeAsrClient();
      var opened = 0;
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: asr,
            onOpenAppSettings: () async {
              opened += 1;
              return true;
            },
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _releaseVoice(tester);

      expect(recorder.requestCalls, 1, reason: '首次使用应弹系统权限框');
      expect(recorder.startCalls, 0, reason: '未授权**不碰麦克风**');
      expect(asr.callCount, 0, reason: '未授权不发任何识别请求');
      expect(find.text(ChatCopy.voiceBlockedPermission), findsOneWidget);

      // 置灰：不可点。
      final listener = tester.widget<Listener>(
        find.byKey(const Key('chat-voice-button')),
      );
      expect(listener.onPointerDown, isNull);

      // 就地引导可点 → 跳系统设置。
      await tester.tap(find.text(ChatCopy.voiceBlockedPermission));
      await tester.pumpAndSettle();
      expect(opened, 1);
    });

    testWidgets('跳不动 → 如实给手动路径（不说谎）', (tester) async {
      final recorder = FakeVoiceRecorder(granted: false);
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: FakeAsrClient(),
            onOpenAppSettings: () async => false,
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _releaseVoice(tester);
      await tester.tap(find.text(ChatCopy.voiceBlockedPermission));
      await tester.pumpAndSettle();

      expect(find.text(ChatCopy.voicePermissionManualPath), findsOneWidget);
    });
  });

  group('D-B5-01（C1 · P1）· 识别在途销毁控件', () {
    testWidgets('识别在途时移除输入区 → 识别完成**不抛**（不写已释放控件）', (tester) async {
      final asr = FakeAsrClient(text: '记一笔午餐 35');
      asr.gate = Completer<void>(); // 挂起识别 → 复现「在途」窗口
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: FakeVoiceRecorder(),
            asrClient: asr,
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 按住 → 松手 → 识别在途。
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('chat-voice-button'))),
      );
      await tester.pump();
      await tester.pump();
      await gesture.up();
      await tester.pump();
      expect(asr.callCount, 1, reason: '识别请求已在途');

      // 移除输入区（模拟退出对话页 / 页面重建）。
      await tester.pumpWidget(_host(const SizedBox.shrink()));
      await tester.pump();

      // 放行在途识别 → 若回调未受守卫，会写已释放的 TextEditingController
      // + setState → debug 必抛 FlutterError（测试框架会捕获 → 用例红）。
      asr.completeGate();
      await tester.pumpAndSettle();
    });
  });

  group('端到端 · 落库来源（CHAT-AC-23 / CHAT-AC-29 / CHAT-AC-33）', () {
    testWidgets('识别成功 → 回填 → 编辑 → 发送 → 落库 source=voice', (tester) async {
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          toolCallEvents('c1', 'ledger.add', <String, Object>{
            'amount': 35.0,
            'category': '餐饮',
            'direction': 'out',
            'date': '2026-11-22',
          }),
          <LlmEvent>[const TextDelta('记好了'), const Done()],
        ],
      );
      final ledger = InMemoryLedgerRepository();
      final services = ToolServices(
        ledger: ledger,
        expiry: InMemoryExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
      );
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient(text: '记一笔午餐 35');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
            toolServicesProvider.overrideWithValue(services),
            asrClientProvider.overrideWithValue(asr),
            voiceRecorderProvider.overrideWithValue(recorder),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      // ① 按住说话 → 松手 → 识别文本回填输入框（**消息流无新消息**）。
      await _releaseVoice(tester);
      expect(_inputText(tester), '记一笔午餐 35');
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ChatPage)),
      );
      expect(
        container
            .read(chatControllerProvider)
            .entries
            .where((ChatEntry entry) => entry.role == ChatRole.user)
            .toList(),
        isEmpty,
        reason: '不自动发送 → 不入流（CHAT-AC-22）',
      );

      // ② 编辑识别文本（35 → 36）后点发送（CHAT-AC-23）。
      await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐 36');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();

      // ③ 落库：来源仍是 voice（**部分编辑不改标**）。
      final records = await ledger.list();
      expect(records.length, 1);
      expect(records.first.source, RecordSource.voice);
      expect(records.first.amountCents, 3500, reason: '工具入参决定金额；来源标记独立');
      expect(llm.received.last, '记一笔午餐 36', reason: 'CHAT-AC-23：实际发送=编辑后文本');
      expect(
        find.byType(ResultCard),
        findsOneWidget,
        reason: 'CHAT-AC-24：出结果卡片',
      );
    });

    testWidgets('语音稿整段清空 → 再语音 → 发送 → 落库 source=voice（CHAT-AC-34）', (
      tester,
    ) async {
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          toolCallEvents('c1', 'ledger.add', <String, Object>{
            'amount': 35.0,
            'category': '餐饮',
            'direction': 'out',
            'date': '2026-11-22',
          }),
          <LlmEvent>[const TextDelta('记好了'), const Done()],
        ],
      );
      final ledger = InMemoryLedgerRepository();
      final services = ToolServices(
        ledger: ledger,
        expiry: InMemoryExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
            toolServicesProvider.overrideWithValue(services),
            asrClientProvider.overrideWithValue(FakeAsrClient()),
            voiceRecorderProvider.overrideWithValue(FakeVoiceRecorder()),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      // ① 语音稿 → 整段清空 → ② 再语音 → 发送（**按新发起通道重判 = voice**）。
      await _releaseVoice(tester);
      expect(_inputText(tester), '记一笔午餐 35');
      await tester.enterText(find.byKey(const Key('chat-input')), '');
      await tester.pumpAndSettle();
      await _releaseVoice(tester);
      expect(_inputText(tester), '记一笔午餐 35');
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();

      final records = await ledger.list();
      expect(records.length, 1);
      expect(records.first.source, RecordSource.voice);
    });

    testWidgets('整段清空后手打 → 落库 source=chat（CHAT-AC-33 重判口径；AD-039①）', (
      tester,
    ) async {
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          toolCallEvents('c1', 'ledger.add', <String, Object>{
            'amount': 12.0,
            'category': '餐饮',
            'direction': 'out',
            'date': '2026-11-22',
          }),
          <LlmEvent>[const TextDelta('记好了'), const Done()],
        ],
      );
      final ledger = InMemoryLedgerRepository();
      final services = ToolServices(
        ledger: ledger,
        expiry: InMemoryExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
            toolServicesProvider.overrideWithValue(services),
            asrClientProvider.overrideWithValue(FakeAsrClient()),
            voiceRecorderProvider.overrideWithValue(FakeVoiceRecorder()),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 语音稿 → 整段清空 → 手打 → 发送（**按新发起通道重判**）。
      await _releaseVoice(tester);
      expect(_inputText(tester), '记一笔午餐 35');
      await tester.enterText(find.byKey(const Key('chat-input')), '');
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('chat-input')), '记一笔早餐 12');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();

      final records = await ledger.list();
      expect(records.length, 1);
      // ⚠️ AD-039①：打字对话轮记 `chat`（不再记 manual）。
      expect(records.first.source, RecordSource.chat);
    });

    testWidgets('同一句分别经语音与键盘各发一次 → 两条都落库、来源分别 voice/chat'
        '（CHAT-AC-29；manual→chat 修订见 AD-039①）', (tester) async {
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          toolCallEvents('c1', 'ledger.add', <String, Object>{
            'amount': 35.0,
            'category': '餐饮',
            'direction': 'out',
            'date': '2026-11-22',
          }),
          <LlmEvent>[const TextDelta('记好了'), const Done()],
          toolCallEvents('c2', 'ledger.add', <String, Object>{
            'amount': 35.0,
            'category': '餐饮',
            'direction': 'out',
            'date': '2026-11-22',
          }),
          <LlmEvent>[const TextDelta('记好了'), const Done()],
        ],
      );
      final ledger = InMemoryLedgerRepository();
      final services = ToolServices(
        ledger: ledger,
        expiry: InMemoryExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
            toolServicesProvider.overrideWithValue(services),
            asrClientProvider.overrideWithValue(FakeAsrClient()),
            voiceRecorderProvider.overrideWithValue(FakeVoiceRecorder()),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      // ① 语音确认发送 → source=voice。
      await _releaseVoice(tester);
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();

      // ② 键盘输入同一句再发一次 → source=chat（AD-039①）。
      await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐 35');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();

      final records = await ledger.list();
      expect(records.length, 2, reason: '两条都正确落库');
      expect(records.map((LedgerRecord r) => r.source).toSet(), <RecordSource>{
        RecordSource.voice,
        RecordSource.chat,
      });
    });

    test('TOOL-AC-06 语音路径复验：一句话两笔 → **只取第一笔**', () async {
      final ledger = InMemoryLedgerRepository();
      final services = ToolServices(
        ledger: ledger,
        expiry: InMemoryExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
      );
      final container = ProviderContainer(
        overrides: [
          // 规则模式（零网络）：语音路径与键盘路径走**同一条**工具链。
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          toolServicesProvider.overrideWithValue(services),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(chatControllerProvider.notifier);
      controller.send('记午饭 20 打车 15', source: RecordSource.voice);
      await _settle();

      final records = await ledger.list();
      expect(records.length, 1, reason: 'TOOL-AC-06：多笔只取第一笔');
      expect(records.first.source, RecordSource.voice);
      expect(records.first.amountCents, 2000, reason: '取的是**第一笔**');
    });

    testWidgets('识别失败 → **无消息入流、无落库**（CHAT-AC-28）', (tester) async {
      final llm = ScriptedLlmClient();
      final ledger = InMemoryLedgerRepository();
      final services = ToolServices(
        ledger: ledger,
        expiry: InMemoryExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
      );
      final asr = FakeAsrClient()..error = const Network();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
            toolServicesProvider.overrideWithValue(services),
            asrClientProvider.overrideWithValue(asr),
            voiceRecorderProvider.overrideWithValue(FakeVoiceRecorder()),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      await _releaseVoice(tester);

      // 如实提示失败与可读原因。
      expect(find.text(ChatCopy.voiceNetworkFailed), findsOneWidget);
      // 无消息入流 / 无落库 / 不发 LLM 请求。
      expect(llm.callCount, 0);
      expect((await ledger.list()).length, 0);
      expect(find.text('你好，我是 CC Helper。'), findsOneWidget, reason: '消息流仍为空态');
    });
  });
}
