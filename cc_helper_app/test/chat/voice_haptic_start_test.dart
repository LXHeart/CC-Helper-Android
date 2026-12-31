import 'dart:async';

import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/composer_rules.dart';
import 'package:cc_helper_app/chat/widgets/chat_composer.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/strict_ui_preferences.dart';
import 'package:cc_helper_app/settings/voice_haptics.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/attachment_model_pool.dart';
import 'voice_fakes.dart';

class _GatedRecorder extends FakeVoiceRecorder {
  final gate = Completer<void>();
  @override
  Future<void> start({void Function(String? text)? onTranscript}) async {
    await gate.future;
    await super.start(onTranscript: onTranscript);
  }
}

void main() {
  Future<void> pump(
    WidgetTester tester,
    FakeVoiceRecorder recorder,
    String strength,
    List<String> pulses,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(VoiceHaptics.channel, (call) async {
          expect(
            recorder.startCalls,
            1,
            reason: 'pulse must follow successful capture start',
          );
          pulses.add((call.arguments as Map)['strength'] as String);
          return 'requested';
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(VoiceHaptics.channel, null),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          modelPoolProvider.overrideWith(AttachmentModelPool.new),
          strictUiPreferencesProvider.overrideWith(
            (_) async =>
                MemorySettingsPrefs({voiceHapticStrengthKey: strength}),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: ChatComposer(
                initialText: '',
                voiceAvailability: AgentAvailability.normal,
                voiceRecorder: recorder,
                asrClient: FakeAsrClient(),
                voicePolisher: FakeVoicePolisher(),
                onSend: (_, _) {},
                onDraftChanged: (_, _) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('pulse waits for recorder start and fires once', (tester) async {
    final recorder = _GatedRecorder();
    final pulses = <String>[];
    await pump(tester, recorder, 'strong', pulses);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('chat-input'))),
    );
    await tester.pump(kVoiceHoldDelay);
    await tester.pump();
    expect(pulses, isEmpty);
    recorder.gate.complete();
    await tester.pump();
    await tester.pump();
    expect(pulses, ['strong']);
    await gesture.moveBy(const Offset(0, -90));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(pulses, ['strong']);
  });

  for (final reason in ['permission denied', 'start failed', 'off']) {
    testWidgets('$reason never sends a vibration', (tester) async {
      final recorder = FakeVoiceRecorder(
        granted: reason != 'permission denied',
      );
      if (reason == 'start failed') {
        recorder.startError = StateError('mic failure');
      }
      final pulses = <String>[];
      await pump(tester, recorder, reason == 'off' ? 'off' : 'medium', pulses);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('chat-input'))),
      );
      await tester.pump(kVoiceHoldDelay);
      await tester.pump();
      await gesture.moveBy(const Offset(0, -90));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(pulses, isEmpty);
    });
  }
}
