import 'dart:async';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/ai/asr_client.dart' as asr;
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/composer_rules.dart';
import 'package:cc_helper_app/chat/voice_polish_providers.dart';
import 'package:cc_helper_app/chat/widgets/voice_recording_overlay.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/notify/notify_prefs.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../notify/notify_fakes.dart';
import '../support/mocks.dart';
import 'voice_fakes.dart';

Future<(ProviderContainer, ScriptedLlmClient)> _pumpApp(
  WidgetTester tester,
  FakeVoiceRecorder recorder,
  FakeAsrClient asrClient,
) async {
  final llm = ScriptedLlmClient(
    responses: <List<LlmEvent>>[
      <LlmEvent>[const TextDelta('收到。'), const Done()],
    ],
  );
  final container = ProviderContainer(
    overrides: [
      keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
      llmClientProvider.overrideWithValue(llm),
      chatHistoryProvider.overrideWithValue(InMemoryChatHistorySource()),
      voiceRecorderProvider.overrideWithValue(recorder),
      asrClientProvider.overrideWithValue(asrClient),
      voicePolisherProvider.overrideWithValue(FakeVoicePolisher()),
      notifyGatewayProvider.overrideWithValue(FakeNotifyGateway()),
      notifyPrefsProvider.overrideWith((ref) async => MemoryNotifyPrefs()),
      settingsPrefsProvider.overrideWith(
        (ref) async =>
            MemorySettingsPrefs({SettingsPrefKeys.briefingEnabled: false}),
      ),
    ],
  );
  addTearDown(container.dispose);
  await container.read(storageSessionProvider).load();
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const CcHelperApp()),
  );
  await tester.pumpAndSettle();
  return (container, llm);
}

List<ChatEntry> _userEntries(ProviderContainer container) => container
    .read(chatControllerProvider)
    .entries
    .where((entry) => entry.role == ChatRole.user)
    .toList();

Future<TestGesture> _hold(WidgetTester tester) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.byKey(const Key('chat-input'))),
  );
  await tester.pump(kVoiceHoldDelay);
  await tester.pump();
  return gesture;
}

void main() {
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    'real page submits a voice bubble before ASR finishes, then updates its id',
    (tester) async {
      final recorder = FakeVoiceRecorder();
      final asrClient = FakeAsrClient(text: '这是一条语音界面测试')
        ..gate = Completer<void>();
      final (container, llm) = await _pumpApp(tester, recorder, asrClient);
      final inputRect = tester.getRect(find.byKey(const Key('chat-input')));
      final gesture = await _hold(tester);

      expect(find.byType(VoiceRecordingOverlay), findsOneWidget);
      expect(tester.getRect(find.byKey(const Key('chat-input'))), inputRect);
      expect(_userEntries(container), isEmpty);
      await gesture.up();
      await tester.pump();

      final submitted = _userEntries(container).single;
      expect(submitted.voiceStatus, VoiceMessageStatus.processing);
      expect(submitted.text, isEmpty);
      expect(
        llm.callCount,
        0,
        reason: 'ASR is still blocked; no placeholder sent',
      );
      expect(find.byType(VoiceRecordingOverlay), findsNothing);
      expect(find.byKey(const Key('chat-voice-hint')), findsNothing);

      asrClient.completeGate();
      await tester.pumpAndSettle();
      final completed = _userEntries(container).single;
      expect(completed.id, submitted.id);
      expect(completed.text, '这是一条语音界面测试');
      expect(completed.voiceStatus, VoiceMessageStatus.ready);
      expect(llm.callCount, 1);
      expect(llm.received.single, '这是一条语音界面测试');
      expect(recorder.stopCalls, 1);
      expect(find.byKey(const Key('chat-voice-hint')), findsNothing);
    },
  );

  testWidgets(
    'sliding up cancels through the overlay without creating a message',
    (tester) async {
      final recorder = FakeVoiceRecorder();
      final asrClient = FakeAsrClient();
      final (container, llm) = await _pumpApp(tester, recorder, asrClient);
      final gesture = await _hold(tester);
      await gesture.moveBy(const Offset(0, -80));
      await tester.pump();
      expect(find.byType(VoiceRecordingOverlay), findsOneWidget);
      expect(
        tester
            .widget<VoiceRecordingOverlay>(find.byType(VoiceRecordingOverlay))
            .cancelArmed,
        isTrue,
      );
      await gesture.up();
      await tester.pumpAndSettle();

      expect(recorder.cancelCalls, 1);
      expect(asrClient.callCount, 0);
      expect(llm.callCount, 0);
      expect(_userEntries(container), isEmpty);
      expect(find.byType(VoiceRecordingOverlay), findsNothing);
      expect(find.text('已取消这次录音。'), findsNothing);
      expect(find.byKey(const Key('chat-voice-hint')), findsNothing);
    },
  );

  testWidgets(
    'ASR failure stays on the submitted message and never reaches business tools',
    (tester) async {
      final recorder = FakeVoiceRecorder();
      final asrClient = FakeAsrClient(error: const asr.NoValidSpeech())
        ..gate = Completer<void>();
      final (container, llm) = await _pumpApp(tester, recorder, asrClient);
      final gesture = await _hold(tester);
      await gesture.up();
      await tester.pump();
      final id = _userEntries(container).single.id;
      asrClient.completeGate();
      await tester.pumpAndSettle();

      final failed = _userEntries(container).single;
      expect(failed.id, id);
      expect(failed.voiceStatus, VoiceMessageStatus.failed);
      expect(failed.reason, isNotEmpty);
      expect(llm.callCount, 0);
      expect(await container.read(ledgerRepositoryProvider).list(), isEmpty);
      expect(find.byKey(const Key('chat-retry-button')), findsNothing);
      expect(find.byKey(const Key('chat-voice-hint')), findsNothing);
    },
  );
}
