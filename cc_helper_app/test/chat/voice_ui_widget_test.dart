import 'dart:async';
import 'dart:typed_data';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/attachment_cache.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/composer_rules.dart';
import 'package:cc_helper_app/chat/prompts.dart';
import 'package:cc_helper_app/chat/voice_submission.dart';
import 'package:cc_helper_app/chat/widgets/chat_composer.dart';
import 'package:cc_helper_app/chat/widgets/message_bubble.dart';
import 'package:cc_helper_app/chat/widgets/voice_recording_overlay.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'voice_fakes.dart';
import '../support/mocks.dart';

class _SlowStopRecorder extends FakeVoiceRecorder {
  final completion = Completer<Uint8List>();

  @override
  Future<Uint8List> stop() {
    stopCalls++;
    return completion.future;
  }
}

class _ComposerHost extends StatefulWidget {
  const _ComposerHost({
    required this.recorder,
    required this.asr,
    this.dispatch = false,
  });

  final FakeVoiceRecorder recorder;
  final FakeAsrClient asr;
  final bool dispatch;

  @override
  State<_ComposerHost> createState() => _ComposerHostState();
}

class _ComposerHostState extends State<_ComposerHost> {
  final submissions = <VoiceSubmission>[];
  VoiceRecordingDisplay display = VoiceRecordingDisplay.hidden;
  String draft = '';

  @override
  Widget build(BuildContext context) => Stack(
    children: <Widget>[
      Align(
        alignment: Alignment.bottomCenter,
        child: ChatComposer(
          initialText: draft,
          voiceAvailability: AgentAvailability.normal,
          voiceRecorder: widget.recorder,
          asrClient: widget.asr,
          voicePolisher: FakeVoicePolisher(),
          onSend: (_, _) {},
          onDraftChanged: (text, _) => draft = text,
          onVoiceSubmitted: (submission) {
            submissions.add(submission);
            if (widget.dispatch) {
              unawaited(
                ProviderScope.containerOf(context)
                    .read(chatControllerProvider.notifier)
                    .sendVoice(submission),
              );
            }
          },
          onRecordingChanged: (next) => setState(() => display = next),
        ),
      ),
      if (display != VoiceRecordingDisplay.hidden)
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: VoiceRecordingOverlay(
            cancelArmed: display == VoiceRecordingDisplay.cancelArmed,
          ),
        ),
    ],
  );
}

Widget _app(Widget child, {bool reducedMotion = false}) => ProviderScope(
  overrides: [
    llmClientProvider.overrideWithValue(ScriptedLlmClient()),
    keyStoreProvider.overrideWithValue(FakeKeyStore('test-only')),
    chatHistoryProvider.overrideWithValue(InMemoryChatHistorySource()),
  ],
  child: MaterialApp(
    theme: buildTheme(AppTokens.light),
    builder: (context, content) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reducedMotion),
      child: content!,
    ),
    home: Scaffold(body: child),
  ),
);

Future<TestGesture> _hold(WidgetTester tester) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.byKey(const Key('chat-input'))),
  );
  await tester.pump(kVoiceHoldDelay);
  await tester.pump();
  return gesture;
}

void main() {
  testWidgets(
    'overlay preserves hold geometry and disappears before stop completes',
    (tester) async {
      final recorder = _SlowStopRecorder();
      await tester.pumpWidget(
        _app(_ComposerHost(recorder: recorder, asr: FakeAsrClient())),
      );
      final before = tester.getRect(find.byKey(const Key('chat-voice-button')));
      final gesture = await _hold(tester);
      expect(find.byType(VoiceRecordingOverlay), findsOneWidget);
      expect(
        tester.getRect(find.byKey(const Key('chat-voice-button'))),
        before,
      );
      expect(
        tester
            .widget<IgnorePointer>(
              find.byKey(const Key('voice-recording-overlay')),
            )
            .ignoring,
        isTrue,
      );
      for (final key in ['chat-camera-button', 'chat-attach-button']) {
        expect(tester.widget<InkWell>(find.byKey(Key(key))).onTap, isNull);
      }
      await gesture.up();
      final host = tester.state<_ComposerHostState>(find.byType(_ComposerHost));
      expect(host.display, VoiceRecordingDisplay.hidden);
      expect(host.submissions, hasLength(1));
      await tester.pump();
      expect(find.byType(VoiceRecordingOverlay), findsNothing);
      expect(recorder.completion.isCompleted, isFalse);
      recorder.completion.complete(Uint8List.fromList([1, 2, 3]));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chat-voice-hint')), findsNothing);
      expect(find.text(ChatCopy.voicePolishedAndSent), findsNothing);
    },
  );

  testWidgets(
    'global pointer moves through overlay into cancel with no residue',
    (tester) async {
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient();
      await tester.pumpWidget(
        _app(_ComposerHost(recorder: recorder, asr: asr)),
      );
      final gesture = await _hold(tester);
      await gesture.moveBy(const Offset(0, -70));
      await tester.pump();
      expect(find.text('松手取消，移回继续'), findsOneWidget);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(recorder.cancelCalls, 1);
      expect(asr.callCount, 0);
      expect(find.byType(VoiceRecordingOverlay), findsNothing);
      expect(find.text(ChatCopy.voiceCancelled), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(
        tester
            .state<_ComposerHostState>(find.byType(_ComposerHost))
            .submissions,
        isEmpty,
      );
    },
  );

  testWidgets(
    'reduced motion overlay settles and keeps cancellation instructions',
    (tester) async {
      await tester.pumpWidget(
        _app(
          const Align(
            alignment: Alignment.bottomCenter,
            child: VoiceRecordingOverlay(cancelArmed: true),
          ),
          reducedMotion: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('松手取消，移回继续'), findsOneWidget);
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  testWidgets('overlong async transcript never replaces newer typing', (
    tester,
  ) async {
    final asr = FakeAsrClient(text: '物' * 2001)..gate = Completer<void>();
    await tester.pumpWidget(
      _app(_ComposerHost(recorder: FakeVoiceRecorder(), asr: asr)),
    );
    final gesture = await _hold(tester);
    await gesture.up();
    await tester.pump();
    await tester.enterText(find.byKey(const Key('chat-input')), '我正在输入的新消息');
    asr.completeGate();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('chat-input')))
          .controller!
          .text,
      '我正在输入的新消息',
    );
    expect(find.byKey(const Key('chat-voice-hint')), findsNothing);
  });

  testWidgets(
    'overlong counter appears above input and failure stays temporary',
    (tester) async {
      await tester.pumpWidget(
        _app(
          _ComposerHost(recorder: FakeVoiceRecorder(), asr: FakeAsrClient()),
        ),
      );
      await tester.enterText(find.byKey(const Key('chat-input')), '物' * 2001);
      await tester.pump();
      expect(
        tester.getBottomLeft(find.byKey(const Key('chat-counter'))).dy,
        lessThanOrEqualTo(
          tester.getTopLeft(find.byKey(const Key('chat-capsule'))).dy,
        ),
      );
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.byKey(const Key('chat-voice-hint')), findsNothing);
    },
  );

  for (final earlyCancellation in [false, true]) {
    testWidgets(
      'clear invalidates late draft; before storage result=$earlyCancellation',
      (tester) async {
        final asr = FakeAsrClient(text: '物' * 2001)..gate = Completer<void>();
        await tester.pumpWidget(
          _app(
            _ComposerHost(
              recorder: FakeVoiceRecorder(),
              asr: asr,
              dispatch: earlyCancellation,
            ),
          ),
        );
        final gesture = await _hold(tester);
        await gesture.up();
        await tester.pump();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(ChatComposer)),
        );
        if (earlyCancellation) {
          // The clear may later fail. No cache-cleared event is emitted here.
          container
              .read(chatControllerProvider.notifier)
              .cancelPendingVoiceSubmissions();
        } else {
          container.read(attachmentCacheClearedProvider.notifier).noteCleared();
        }
        asr.completeGate();
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<TextField>(find.byKey(const Key('chat-input')))
              .controller!
              .text,
          isEmpty,
        );
        expect(find.text(ChatCopy.voiceTooLongFilled), findsNothing);
      },
    );
  }

  for (final text in ['记一笔午餐35', '物' * 2001]) {
    testWidgets('voice failure guidance follows actual length ${text.length}', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          ListView(
            children: [
              MessageBubble(
                entry: ChatEntry(
                  id: 'interrupted',
                  role: ChatRole.user,
                  text: text,
                  status: ChatStatus.failed,
                  createdAt: DateTime(2026, 12, 5),
                  voiceStatus: VoiceMessageStatus.failed,
                  voiceDuration: const Duration(seconds: 2),
                  reason: '上次处理未完成。',
                ),
                showAvatar: false,
                onAbandon: () {},
              ),
            ],
          ),
        ),
      );
      final abandon = find.byKey(const Key('chat-abandon-button'));
      await tester.ensureVisible(abandon);
      await tester.pumpAndSettle();
      expect(
        find.text(text.length > 2000 ? '请缩短文字后再发送。' : '请核对记录后重新发送。'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('chat-retry-button')), findsNothing);
      expect(abandon.hitTestable(), findsOneWidget);
    });
  }

  for (final status in VoiceMessageStatus.values) {
    testWidgets(
      'voice bubble $status has honest local status and safe actions',
      (tester) async {
        final failed = status == VoiceMessageStatus.failed;
        await tester.pumpWidget(
          _app(
            MessageBubble(
              entry: ChatEntry(
                id: 'voice-ui',
                role: ChatRole.user,
                text: status == VoiceMessageStatus.ready ? '记一笔午餐35' : '',
                status: failed ? ChatStatus.failed : ChatStatus.done,
                createdAt: DateTime(2026, 12, 5),
                reason: failed ? '没有听清，请重说。' : null,
                voiceDuration: const Duration(milliseconds: 2500),
                voiceStatus: status,
              ),
              showAvatar: false,
              onRetry: () =>
                  fail('failed voice must never retry placeholder text'),
              onAbandon: () {},
            ),
          ),
        );
        expect(find.text('3″'), findsOneWidget);
        expect(find.byKey(const Key('chat-retry-button')), findsNothing);
        if (status == VoiceMessageStatus.processing) {
          expect(find.text('正在转成文字…'), findsOneWidget);
        } else if (failed) {
          expect(find.text('没有听清，请重说。'), findsOneWidget);
          expect(find.text('请再按住说一次。'), findsOneWidget);
          expect(find.byKey(const Key('chat-abandon-button')), findsOneWidget);
        } else {
          expect(find.text('记一笔午餐35'), findsOneWidget);
        }
      },
    );
  }
}
