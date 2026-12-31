import 'dart:async';
import 'dart:typed_data';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/local_agent/routing.dart';
import 'package:cc_helper_app/local_agent/runtime.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/attachment_cache.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/composer_rules.dart';
import 'package:cc_helper_app/chat/prompts.dart';
import 'package:cc_helper_app/chat/voice_submission.dart';
import 'package:cc_helper_app/chat/voice_playback_service.dart';
import 'package:cc_helper_app/chat/widgets/chat_composer.dart';
import 'package:cc_helper_app/chat/widgets/message_bubble.dart';
import 'package:cc_helper_app/chat/widgets/voice_recording_overlay.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:just_audio/just_audio.dart';

import '../support/attachment_model_pool.dart';
import 'voice_fakes.dart';
import '../support/mocks.dart';

class _DelayedAsr extends LocalRuntime {
  final gate = Completer<String>();
  int calls = 0;
  @override
  Future<String> recognize(Uint8List audio) {
    calls++;
    return gate.future;
  }
}

class _LocalAsrPool extends AttachmentModelPool {
  @override
  ModelPoolConfig build() {
    final pool = super.build();
    return pool.copyWith(
      assignments: {...pool.assignments, AiCapability.asr: 'local::asr'},
    );
  }
}

class _SlowStopRecorder extends FakeVoiceRecorder {
  final completion = Completer<Uint8List>();

  @override
  Future<Uint8List> stop() {
    stopCalls++;
    return completion.future;
  }
}

class _UiAudioPlayer extends AudioPlayer {
  bool isPlaying = false;

  @override
  Stream<PlayerState> get playerStateStream =>
      const Stream<PlayerState>.empty();

  @override
  bool get playing => isPlaying;

  @override
  Future<void> stop() async => isPlaying = false;

  @override
  Future<void> pause() async => isPlaying = false;

  @override
  Future<void> seek(Duration? position, {int? index}) async {}

  @override
  Future<Duration?> setAudioSource(
    AudioSource source, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) async => null;

  @override
  Future<void> play() async => isPlaying = true;

  @override
  Future<void> dispose() async {}
}

class _VoicePlaybackHost extends ConsumerWidget {
  const _VoicePlaybackHost();

  @override
  Widget build(BuildContext context, WidgetRef ref) => MessageBubble(
    entry: ChatEntry(
      id: 'voice-ui',
      role: ChatRole.user,
      text: '回放测试',
      status: ChatStatus.done,
      createdAt: DateTime(2026, 12, 5),
      voiceDuration: const Duration(seconds: 1),
      voiceStatus: VoiceMessageStatus.ready,
    ),
    voicePlayback: ref.watch(voicePlaybackServiceProvider),
  );
}

class _ComposerHost extends StatefulWidget {
  const _ComposerHost({
    required this.recorder,
    required this.asr,
    this.dispatch = false,
    this.polisher,
  });

  final FakeVoiceRecorder recorder;
  final FakeAsrClient asr;
  final bool dispatch;
  final FakeVoicePolisher? polisher;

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
          voicePolisher: widget.polisher ?? FakeVoicePolisher(),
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
        // 方向 C：浮层整屏（遮罩 + 顶部头像胶囊 + 底部穹顶）。
        Positioned.fill(
          child: VoiceRecordingOverlay(
            cancelArmed: display == VoiceRecordingDisplay.cancelArmed,
          ),
        ),
    ],
  );
}

Widget _app(
  Widget child, {
  bool reducedMotion = false,
  LocalRuntime? runtime,
}) => ProviderScope(
  overrides: [
    if (runtime == null)
      modelPoolProvider.overrideWith(AttachmentModelPool.new)
    else ...[
      modelPoolProvider.overrideWith(_LocalAsrPool.new),
      activeModelsProvider.overrideWith((ref) async => {'asr'}),
      localRuntimeProvider.overrideWithValue(runtime),
    ],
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
  await tester.pump();
  final gesture = await tester.startGesture(
    tester.getCenter(find.byKey(const Key('chat-input'))),
  );
  await tester.pump(kVoiceHoldDelay);
  await tester.pump();
  return gesture;
}

void main() {
  testWidgets('仅本机语音超长回填后，即使删掉口头限制也保留本机开关', (tester) async {
    final spy = FakeVoicePolisher();
    final slow = _DelayedAsr();
    await tester.pumpWidget(
      _app(
        _ComposerHost(
          recorder: FakeVoiceRecorder(),
          asr: FakeAsrClient(),
          dispatch: true,
          polisher: spy,
        ),
        runtime: slow,
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ChatComposer)),
    );
    container.read(privateModeProvider.notifier).setEnabled(true);
    final gesture = await _hold(tester);
    await gesture.up();
    await tester.pump();
    expect(container.read(privateModeProvider), isFalse);
    slow.gate.complete('物' * 2001);
    await tester.pumpAndSettle();
    expect(container.read(privateModeProvider), isTrue);
    await tester.enterText(find.byKey(const Key('chat-input')), '编辑后的文字');
    expect(container.read(privateModeProvider), isTrue);
    expect(spy.callCount, 0);
  });

  testWidgets('清空已提交的语音后，迟到的本机转写结果不会进入云端润色', (tester) async {
    final spy = FakeVoicePolisher();
    final slow = _DelayedAsr();
    await tester.pumpWidget(
      _app(
        _ComposerHost(
          recorder: FakeVoiceRecorder(),
          asr: FakeAsrClient(),
          dispatch: true,
          polisher: spy,
        ),
        runtime: slow,
      ),
    );
    await tester.pumpAndSettle();
    final gesture = await _hold(tester);
    await gesture.up();
    await tester.pump();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ChatComposer)),
    );
    expect(slow.calls, 1);
    expect(
      container.read(modelPoolProvider).hasCloudModel(AiCapability.polish),
      isTrue,
    );
    expect(
      container.read(chatControllerProvider).entries.single.voiceStatus,
      VoiceMessageStatus.processing,
    );
    container
        .read(chatControllerProvider.notifier)
        .cancelPendingVoiceSubmissions();
    await tester.pump();
    slow.gate.complete('这是一条模拟转写文字用于验证在途取消');
    await tester.pumpAndSettle();
    expect(spy.callCount, 0);
    expect(
      container.read(chatControllerProvider).entries.single.status,
      ChatStatus.abandoned,
    );
  });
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
      expect(
        find.byKey(const Key('voice-recording-instruction')),
        findsOneWidget,
      );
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
          // 整屏浮层需要满幅紧约束（Scaffold body），不再用 Align 缩到内容大小。
          const VoiceRecordingOverlay(cancelArmed: true),
          reducedMotion: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('voice-recording-instruction')),
        findsOneWidget,
      );
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  testWidgets('录音波形在输入栏上方，取消时变红且计时连续', (tester) async {
    await tester.pumpWidget(
      _app(const VoiceRecordingOverlay(cancelArmed: false)),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('00:02'), findsOneWidget);
    expect(find.text('正在聆听'), findsOneWidget);
    expect(find.text('松开发送，上滑取消'), findsOneWidget);
    expect(find.byKey(const Key('voice-recording-veil')), findsNothing);
    await tester.pumpWidget(
      _app(const VoiceRecordingOverlay(cancelArmed: true)),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('00:03'), findsOneWidget);
    final instruction = tester.widget<Text>(find.text('松开取消'));
    expect(instruction.style!.color, AppTokens.light.color('danger'));
    final wave = tester.widget<CustomPaint>(
      find.byKey(const Key('voice-recording-rhythm')),
    );
    var bars = 0;
    expect(
      (Canvas canvas) => wave.painter!.paint(canvas, wave.size),
      paints..everything((method, args) {
        if (method != #drawRRect) return true;
        bars++;
        return (args[0] as RRect).width == 4 &&
            (args[1] as Paint).color.toARGB32() ==
                AppTokens.light.color('danger').toARGB32();
      }),
    );
    expect(bars, 15);
  });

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
    'overlong counter appears above input without duplicate temporary feedback',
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
      expect(find.byType(SnackBar), findsNothing);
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

  testWidgets('available voice cache enables playback and reflects pause', (
    tester,
  ) async {
    final playback = VoicePlaybackService(player: _UiAudioPlayer());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [voicePlaybackServiceProvider.overrideWithValue(playback)],
        child: _app(const _VoicePlaybackHost()),
      ),
    );
    playback.retain('voice-ui', Uint8List.fromList(<int>[1, 2, 3]));
    await tester.pump();
    final button = find.byKey(const Key('chat-voice-play-voice-ui'));
    expect(tester.widget<GestureDetector>(button).onTap, isNotNull);
    await tester.tap(button);
    await tester.pump();
    expect(find.byIcon(Icons.pause), findsOneWidget);
    await tester.tap(button);
    await tester.pump();
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
  });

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
              onRetry: () =>
                  fail('failed voice must never retry placeholder text'),
              onAbandon: () {},
            ),
          ),
        );
        expect(find.text('3″'), findsOneWidget);
        if (status != VoiceMessageStatus.processing) {
          expect(find.text('本机没有这条语音的录音'), findsOneWidget);
          expect(
            tester
                .widget<GestureDetector>(
                  find.byKey(const Key('chat-voice-play-voice-ui')),
                )
                .onTap,
            isNull,
            reason: '历史消息没有内存缓存时不得假装可回放',
          );
        }
        expect(find.byKey(const Key('chat-retry-button')), findsNothing);
        if (status == VoiceMessageStatus.processing) {
          expect(find.text('正在转成文字…'), findsNothing);
          expect(find.text('正在处理…'), findsNothing);
        } else if (failed) {
          expect(find.text('没有听清，请重说。'), findsOneWidget);
          expect(find.text('请再按住说一次。'), findsOneWidget);
          expect(find.byKey(const Key('chat-abandon-button')), findsOneWidget);
        } else {
          expect(
            find.byKey(const Key('chat-voice-transcript-voice-ui')),
            findsNothing,
            reason: '转写默认收起，长按后才出现转文字入口',
          );
          await tester.longPress(
            find.byKey(const Key('chat-voice-playback-row-voice-ui')),
          );
          await tester.pumpAndSettle();
          expect(find.text('转文字'), findsOneWidget);
          await tester.tap(find.text('转文字'));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('chat-voice-transcript-voice-ui')),
            findsOneWidget,
          );
          expect(find.text('记一笔午餐35'), findsOneWidget);
        }
      },
    );
  }
}
