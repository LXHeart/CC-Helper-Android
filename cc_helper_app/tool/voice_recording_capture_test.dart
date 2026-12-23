// Manual component capture, not device/ASR acceptance:
// flutter test --no-pub tool/voice_recording_capture_test.dart
// Local Chinese font: --dart-define=CAPTURE_FONT=/path/to/font.ttf
// No service key, device, microphone, network, or business storage is used.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/composer_rules.dart';
import 'package:cc_helper_app/chat/voice_submission.dart';
import 'package:cc_helper_app/chat/widgets/chat_composer.dart';
import 'package:cc_helper_app/chat/widgets/message_bubble.dart';
import 'package:cc_helper_app/chat/widgets/voice_recording_overlay.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/chat/voice_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    const fontPath = String.fromEnvironment(
      'CAPTURE_FONT',
      defaultValue: '/System/Library/Fonts/Hiragino Sans GB.ttc',
    );
    final bytes = File(fontPath).readAsBytesSync();
    for (final family in ['Inter', 'Roboto', 'PingFang SC', 'Ahem']) {
      await (FontLoader(
        family,
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
    const iconPath = String.fromEnvironment(
      'CAPTURE_ICONS',
      defaultValue: '/opt/homebrew/share/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    final icons = File(iconPath).readAsBytesSync();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(Future.value(ByteData.sublistView(icons)))).load();
  });

  for (final dark in [false, true]) {
    for (final stage in ['recording', 'cancel', 'processing']) {
      testWidgets('${dark ? 'dark' : 'light'} $stage component capture', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final theme = buildTheme(dark ? AppTokens.dark : AppTokens.light);
        final captureTheme = theme.copyWith(
          textTheme: theme.textTheme.apply(fontFamily: 'Inter'),
          primaryTextTheme: theme.primaryTextTheme.apply(fontFamily: 'Inter'),
        );
        final recorder = FakeVoiceRecorder();
        final asr = FakeAsrClient(text: '记一笔午餐 35')..gate = Completer<void>();
        final boundaryKey = GlobalKey();
        await tester.pumpWidget(
          ProviderScope(
            child: RepaintBoundary(
              key: boundaryKey,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: captureTheme,
                // Freeze decorative animation only, keeping real component
                // layout, colors, text, gestures, and recording state intact.
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(disableAnimations: true),
                  child: child!,
                ),
                home: _CaptureConversation(recorder: recorder, asr: asr),
              ),
            ),
          ),
        );
        await tester.pump();
        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(const Key('chat-input'))),
        );
        await tester.pump(kVoiceHoldDelay + const Duration(milliseconds: 20));
        await tester.pump();
        expect(recorder.startCalls, 1);

        if (stage != 'processing') {
          recorder.emitTranscript!('明天下午三点，提醒我给花浇水');
          await tester.pump(const Duration(seconds: 4));
          expect(find.text('明天下午三点，提醒我给花浇水'), findsOneWidget);
        }
        if (stage == 'cancel') {
          await gesture.moveBy(const Offset(0, -120));
          await tester.pump();
          expect(
            find.byKey(const Key('voice-recording-instruction')),
            findsOneWidget,
          );
        } else if (stage == 'processing') {
          await gesture.up();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 20));
          expect(
            find.byKey(const Key('chat-voice-processing')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('voice-recording-overlay')),
            findsNothing,
          );
          expect(asr.callCount, 1);
        } else {
          expect(find.text('松开发送，上滑取消'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        final boundary =
            boundaryKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final rendered = await boundary.toImage(pixelRatio: 1);
          final png = await rendered.toByteData(format: ui.ImageByteFormat.png);
          final dir = Directory('build/voice-captures');
          await dir.create(recursive: true);
          await File(
            '${dir.path}/component-${dark ? 'dark' : 'light'}-$stage.png',
          ).writeAsBytes(png!.buffer.asUint8List());
          rendered.dispose();
        });
        if (stage != 'processing') await gesture.cancel();
        await tester.pumpWidget(const SizedBox.shrink());
        asr.completeGate();
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }
  }
}

class _CaptureConversation extends StatefulWidget {
  const _CaptureConversation({required this.recorder, required this.asr});

  final FakeVoiceRecorder recorder;
  final FakeAsrClient asr;

  @override
  State<_CaptureConversation> createState() => _CaptureConversationState();
}

class _CaptureConversationState extends State<_CaptureConversation> {
  VoiceRecordingDisplay _recording = VoiceRecordingDisplay.hidden;
  String? _transcript = '';
  ChatEntry? _submitted;
  String _draft = '';

  void _submit(VoiceSubmission submission) {
    setState(() {
      _submitted = ChatEntry(
        id: 'capture-voice',
        role: ChatRole.user,
        text: '',
        status: ChatStatus.queued,
        createdAt: DateTime(2026, 12, 5, 20, 31),
        source: RecordSource.voice,
        voiceDuration: submission.duration,
        voiceStatus: VoiceMessageStatus.processing,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 36, 16, 24),
                    children: [
                      MessageBubble(
                        entry: ChatEntry(
                          id: 'capture-question',
                          role: ChatRole.user,
                          text: '今天下班后想轻松一点。',
                          status: ChatStatus.done,
                          createdAt: DateTime(2026, 12, 5, 20, 30),
                        ),
                      ),
                      const SizedBox(height: 16),
                      MessageBubble(
                        entry: ChatEntry(
                          id: 'capture-answer',
                          role: ChatRole.agent,
                          text: '可以先安排一件小事，其他留给明天。',
                          status: ChatStatus.done,
                          createdAt: DateTime(2026, 12, 5, 20, 30),
                        ),
                      ),
                      if (_submitted case final entry?) ...[
                        const SizedBox(height: 16),
                        MessageBubble(entry: entry),
                      ],
                    ],
                  ),
                ),
                ChatComposer(
                  initialText: _draft,
                  voiceAvailability: AgentAvailability.normal,
                  voiceRecorder: widget.recorder,
                  asrClient: widget.asr,
                  voicePolisher: FakeVoicePolisher(text: '记一笔午餐 35'),
                  onHoldHaptic: () {},
                  onSend: (_, _) {},
                  onDraftChanged: (value, _) => setState(() => _draft = value),
                  onVoiceSubmitted: _submit,
                  onTranscript: (value) => setState(() => _transcript = value),
                  onRecordingChanged: (value) =>
                      setState(() => _recording = value),
                ),
              ],
            ),
            if (_recording != VoiceRecordingDisplay.hidden)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: VoiceRecordingOverlay(
                  transcript: _transcript,
                  cancelArmed: _recording == VoiceRecordingDisplay.cancelArmed,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
