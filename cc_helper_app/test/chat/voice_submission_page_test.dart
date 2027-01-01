import 'dart:async';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/ai/asr_client.dart' as asr;
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/composer_rules.dart';
import 'package:cc_helper_app/chat/voice_capture_page.dart';
import 'package:cc_helper_app/chat/voice_submission.dart';
import 'package:cc_helper_app/chat/voice_polish_providers.dart';
import 'package:cc_helper_app/chat/widgets/voice_recording_overlay.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/notify/notify_prefs.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/local_agent/routing.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/attachment_model_pool.dart';
import '../notify/notify_fakes.dart';
import '../support/mocks.dart';
import 'voice_fakes.dart';

Future<(ProviderContainer, ScriptedLlmClient)> _pumpApp(
  WidgetTester tester,
  FakeVoiceRecorder recorder,
  FakeAsrClient asrClient, {
  bool cloud = false,
}) async {
  final llm = ScriptedLlmClient(
    responses: <List<LlmEvent>>[
      <LlmEvent>[const TextDelta('收到。'), const Done()],
    ],
  );
  final container = ProviderContainer(
    overrides: [
      if (cloud) modelPoolProvider.overrideWith(AttachmentModelPool.new),
      keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
      llmClientProvider.overrideWithValue(llm),
      chatHistoryProvider.overrideWithValue(InMemoryChatHistorySource()),
      activeModelsProvider.overrideWith((_) async => {'zipformer'}),
      voiceRecorderProvider.overrideWithValue(recorder),
      asrClientProvider.overrideWithValue(asrClient),
      voicePolisherProvider.overrideWithValue(FakeVoicePolisher()),
      notifyGatewayProvider.overrideWithValue(FakeNotifyGateway()),
      notifyPrefsProvider.overrideWith((ref) async => MemoryNotifyPrefs()),
      settingsPrefsProvider.overrideWith(
        (ref) async => MemorySettingsPrefs({
          SettingsPrefKeys.briefingEnabled: false,
          if (!cloud)
            kModelPoolPref: const ModelPoolConfig(
              assignments: {
                AiCapability.asr: 'local::zipformer',
                AiCapability.captions: 'local::zipformer',
              },
            ).encode(),
        }),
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

  testWidgets('两次按住说话补全餐费，点聊天页唯一的确认按钮后可读回账目', (tester) async {
    final recorder = FakeVoiceRecorder();
    final (container, llm) = await _pumpApp(tester, recorder, FakeAsrClient());
    final ledger = container.read(toolServicesProvider).ledger;
    for (final words in ['昨天下午吃饭花了二十块钱 你帮我记一下', '微信支付的']) {
      final gesture = await _hold(tester);
      recorder.emitTranscript!(words);
      await tester.pump(const Duration(seconds: 2));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('确认执行'), findsOneWidget);
      expect(await ledger.list(), isEmpty);
    }
    await tester.tap(find.text('确认执行'));
    await tester.pumpAndSettle();
    final record = (await ledger.list()).single;
    expect(record.note, '下午吃饭 · 微信支付');
    expect(record.amountCents, 2000);
    expect(llm.requests, isEmpty);
  });

  testWidgets('桌面语音只在完整定稿后打开设置，返回时不再录音', (tester) async {
    final recorder = FakeVoiceRecorder();
    final (container, llm) = await _pumpApp(tester, recorder, FakeAsrClient());
    final nav = Navigator.of(
      tester.element(find.byKey(const Key('chat-input'))),
    );
    unawaited(
      nav.push(
        MaterialPageRoute<void>(builder: (_) => const VoiceCapturePage()),
      ),
    );
    await tester.pumpAndSettle();
    recorder.emitTranscript!('打开设置');
    await tester.pump();
    expect(find.byType(VoiceCapturePage), findsOneWidget);
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(_userEntries(container), isEmpty);
    expect(llm.requests, isEmpty);
    nav.pop();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chat-input')), findsOneWidget);
    expect(recorder.startCalls, 1);
  });
  for (final cover in [true, false]) {
    testWidgets('桌面语音导航排队时${cover ? "被覆盖" : "主动退出"}不误跳转', (tester) async {
      final recorder = FakeVoiceRecorder();
      final (container, _) = await _pumpApp(tester, recorder, FakeAsrClient());
      final gate = Completer<VoiceSubmissionResult>();
      unawaited(
        container
            .read(chatControllerProvider.notifier)
            .sendVoice(
              VoiceSubmission(
                duration: const Duration(seconds: 1),
                result: gate.future,
              ),
            ),
      );
      final nav = Navigator.of(
        tester.element(find.byKey(const Key('chat-input'))),
      );
      unawaited(
        nav.push(
          MaterialPageRoute<void>(builder: (_) => const VoiceCapturePage()),
        ),
      );
      await tester.pumpAndSettle();
      recorder.emitTranscript!('打开设置');
      await tester.pump();
      await tester.tap(find.text('发送'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.textContaining('可关闭此页'), findsOneWidget);
      if (cover) {
        unawaited(
          nav.push(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('新页面')),
            ),
          ),
        );
      } else {
        await tester.binding.handlePopRoute();
      }
      await tester.pumpAndSettle();
      gate.complete(const VoiceSubmissionResult.failure('没有听清'));
      await tester.pumpAndSettle();
      if (cover) {
        expect(find.text('新页面'), findsOneWidget);
        nav.pop();
        await tester.pumpAndSettle();
      }
      expect(find.byType(VoiceCapturePage), findsNothing);
      expect(find.byType(SettingsPage), findsNothing);
      expect(find.byKey(const Key('chat-input')), findsOneWidget);
    });
  }

  testWidgets('桌面录音按下仅本机后中止云端识别并引导重新选择', (tester) async {
    final recorder = FakeVoiceRecorder();
    final asr = FakeAsrClient();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          modelPoolProvider.overrideWith(AttachmentModelPool.new),
          voiceRecorderProvider.overrideWithValue(recorder),
          asrClientProvider.overrideWithValue(asr),
          keyStoreProvider.overrideWithValue(FakeKeyStore('test')),
          connectivityProvider.overrideWithBuild(
            (ref, notifier) => AgentAvailability.normal,
          ),
        ],
        child: const MaterialApp(home: VoiceCapturePage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(recorder.startCalls, 1);
    await tester.tap(find.text('仅本机'));
    await tester.pumpAndSettle();
    expect(recorder.cancelCalls, 1);
    expect(asr.callCount, 0);
    expect(find.text('选择模型'), findsOneWidget);
  });

  testWidgets('桌面语音入口缺少分配时不申请麦克风或调用云服务', (tester) async {
    final recorder = FakeVoiceRecorder(granted: false);
    final asr = FakeAsrClient();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsPrefsProvider.overrideWith(
            (_) async => MemorySettingsPrefs(),
          ),
          voiceRecorderProvider.overrideWithValue(recorder),
          asrClientProvider.overrideWithValue(asr),
          keyStoreProvider.overrideWithValue(FakeKeyStore('test')),
        ],
        child: const MaterialApp(home: VoiceCapturePage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('选择语音识别模型'), findsOneWidget);
    await tester.tap(find.text('选择模型'));
    await tester.pumpAndSettle();
    expect(find.textContaining('语音识别'), findsWidgets);
    expect(find.textContaining('TinyASR'), findsWidgets);
    expect(recorder.requestCalls, 0);
    expect(recorder.startCalls, 0);
    expect(asr.callCount, 0);
  });

  testWidgets('桌面语音入口按本机分配录音，补授麦克风权限后可重试', (tester) async {
    final recorder = FakeVoiceRecorder(granted: false);
    final asr = FakeAsrClient();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsPrefsProvider.overrideWith(
            (_) async => MemorySettingsPrefs({
              kModelPoolPref: const ModelPoolConfig(
                assignments: {AiCapability.asr: 'local::zipformer'},
              ).encode(),
            }),
          ),
          activeModelsProvider.overrideWith((_) async => {'zipformer'}),
          voiceRecorderProvider.overrideWithValue(recorder),
          asrClientProvider.overrideWithValue(asr),
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
        ],
        child: const MaterialApp(home: VoiceCapturePage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(recorder.requestCalls, 1);
    expect(recorder.startCalls, 0);
    recorder.granted = true;
    await tester.tap(find.text('重新录音'));
    await tester.pumpAndSettle();
    expect(recorder.startCalls, 1);
    expect(find.text('正在聆听'), findsOneWidget);
    recorder.emitTranscript!('隐去字幕');
    await tester.pump();
    expect(find.text('隐去字幕'), findsNothing);
    expect(asr.callCount, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('按住时持续转写，停顿保留全文，再说接着显示，松手只提交一次', (tester) async {
    final recorder = FakeVoiceRecorder();
    final asrClient = FakeAsrClient();
    final (container, llm) = await _pumpApp(tester, recorder, asrClient);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('chat-input'))),
    );
    await tester.pump(kEmptyVoiceHoldDelay - const Duration(milliseconds: 1));
    expect(recorder.prepareCalls, 1);
    expect(recorder.startCalls, 0);
    expect(recorder.requestCalls, 0);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(recorder.startCalls, 1);
    final emit = recorder.emitTranscript!;
    const first = '明天下午三点';
    const full = '明天下午三点，提醒我给花浇水';
    emit('明天');
    await tester.pump();
    expect(find.text('明天'), findsOneWidget);
    emit(first);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text(first), findsOneWidget);
    expect(find.text('明天'), findsNothing);
    expect(find.text('00:02'), findsOneWidget);
    emit(full);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(full), findsOneWidget);
    expect(recorder.stopCalls, 0);
    expect(_userEntries(container), isEmpty);
    expect(container.read(chatControllerProvider).draft, isEmpty);
    expect(llm.callCount, 0);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(asrClient.callCount, 0);
    expect(recorder.stopCalls, 1);
    expect(llm.callCount, 0, reason: '明确的定时提醒直接出确认卡');
    expect(_userEntries(container).single.text, full, reason: '业务定稿保留原始标点');
    final confirmation = container
        .read(chatControllerProvider)
        .entries
        .where((entry) => entry.card?.confirm != null)
        .single
        .card!
        .confirm!;
    expect(confirmation.question, contains('给花浇水'));
    expect(confirmation.scope, contains('15:00'));
    expect(find.byType(VoiceRecordingOverlay), findsNothing);
  });

  testWidgets('取消后丢弃实时文本，上一段迟到的转写不能混入下一段', (tester) async {
    final recorder = FakeVoiceRecorder();
    final asrClient = FakeAsrClient();
    final (container, llm) = await _pumpApp(tester, recorder, asrClient);
    final first = await _hold(tester);
    final previous = recorder.emitTranscript!;
    previous('上一段');
    await first.moveBy(const Offset(0, -80));
    await tester.pump();
    expect(find.text('上一段'), findsOneWidget);
    await first.up();
    await tester.pumpAndSettle();
    final second = await _hold(tester);
    expect(find.text('上一段'), findsNothing);
    final text = '很长的一段语音' * 45;
    recorder.emitTranscript!(text);
    previous('迟到的内容');
    await tester.pump();
    expect(find.text(text), findsOneWidget);
    expect(find.text('迟到的内容'), findsNothing);
    final live = tester.getRect(find.byKey(const Key('voice-live-transcript')));
    final hint = tester.getRect(
      find.byKey(const Key('voice-recording-instruction')),
    );
    expect(live.bottom, lessThanOrEqualTo(hint.top));
    expect(live.bottom, greaterThan(hint.top - 50));
    await second.cancel();
    await tester.pumpAndSettle();
    expect(_userEntries(container), isEmpty);
    expect(asrClient.callCount, 0);
    expect(llm.callCount, 0);
  });

  testWidgets('本机识别中断丢弃半句话，录音不上传', (tester) async {
    final recorder = FakeVoiceRecorder();
    final asrClient = FakeAsrClient(text: '完整的一句话');
    final (container, llm) = await _pumpApp(tester, recorder, asrClient);
    final gesture = await _hold(tester);
    recorder.emitTranscript!('半句');
    await tester.pump();
    recorder.emitTranscript!(null);
    await tester.pump();
    expect(find.text('实时转写暂不可用'), findsOneWidget);
    expect(asrClient.callCount, 0);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(asrClient.callCount, 0);
    expect(llm.received, isEmpty);
    expect(_userEntries(container).single.status, ChatStatus.failed);
  });

  testWidgets(
    'real page submits a voice bubble before ASR finishes, then updates its id',
    (tester) async {
      final recorder = FakeVoiceRecorder();
      final asrClient = FakeAsrClient(text: '这是一条语音界面测试')
        ..gate = Completer<void>();
      final (container, llm) = await _pumpApp(
        tester,
        recorder,
        asrClient,
        cloud: true,
      );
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
      final (container, llm) = await _pumpApp(
        tester,
        recorder,
        asrClient,
        cloud: true,
      );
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
      final (container, llm) = await _pumpApp(
        tester,
        recorder,
        asrClient,
        cloud: true,
      );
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
