import 'dart:async';
import 'dart:typed_data';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/ai/asr_client.dart' as asr;
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/attachment_payload.dart';
import 'package:cc_helper_app/chat/attachment_rules.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/nav_intent.dart';
import 'package:cc_helper_app/chat/voice_input.dart';
import 'package:cc_helper_app/chat/voice_submission.dart';
import 'package:cc_helper_app/chat/voice_playback_service.dart';
import 'package:cc_helper_app/storage/memory_raw_store.dart';
import 'package:cc_helper_app/settings/model_calls.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;

import '../support/attachment_model_pool.dart';
import '../support/mocks.dart';
import 'voice_fakes.dart';

class _Harness {
  _Harness({
    String? key = 'test-key',
    ChatHistorySource? history,
    ScriptedLlmClient? client,
    _OrderedLedger? ledger,
  }) {
    llm =
        client ??
        ScriptedLlmClient(
          responses: const [
            [TextDelta('收到。'), Done()],
          ],
        );
    this.ledger = ledger ?? _OrderedLedger();
    this.history = history ?? InMemoryChatHistorySource();
    container = ProviderContainer(
      overrides: [
        modelPoolProvider.overrideWith(AttachmentModelPool.new),
        keyStoreProvider.overrideWithValue(FakeKeyStore(key)),
        llmClientProvider.overrideWithValue(llm),
        chatHistoryProvider.overrideWithValue(this.history),
        voicePlaybackServiceProvider.overrideWithValue(VoicePlaybackService()),
        attachmentPayloadProvider.overrideWithValue(loader),
        toolServicesProvider.overrideWithValue(
          ToolServices(
            ledger: this.ledger,
            expiry: InMemoryExpiryRepository(),
            todo: InMemoryTodoRepository(),
            weight: InMemoryWeightRepository(),
            kit: const TransitionalKitService(),
          ),
        ),
      ],
    );
    chat = container.read(chatControllerProvider.notifier);
  }

  late final ProviderContainer container;
  late final ChatController chat;
  late final ChatHistorySource history;
  late final _OrderedLedger ledger;
  final loader = _AttachmentLoader();
  late final ScriptedLlmClient llm;

  List<ChatEntry> get users => container
      .read(chatControllerProvider)
      .entries
      .where((entry) => entry.role == ChatRole.user)
      .toList();
}

class _OrderedLedger extends InMemoryLedgerRepository {
  final additions = <int>[];

  @override
  Future<LedgerRecord> add(LedgerRecord record) {
    additions.add(record.amountCents);
    return super.add(record);
  }
}

class _GatedLedger extends _OrderedLedger {
  final entered = Completer<void>();
  final release = Completer<void>();

  @override
  Future<LedgerRecord> add(LedgerRecord record) async {
    if (!entered.isCompleted) entered.complete();
    await release.future;
    return super.add(record);
  }
}

class _GatedHistory extends InMemoryChatHistorySource {
  final loading = Completer<void>();
  final release = Completer<void>();
  bool first = true;

  @override
  Future<ChatHistoryPage> loadOlder({String? beforeId, int limit = 50}) async {
    if (first) {
      first = false;
      final snapshot = await super.loadOlder(beforeId: beforeId, limit: limit);
      loading.complete();
      await release.future;
      return snapshot;
    }
    return super.loadOlder(beforeId: beforeId, limit: limit);
  }
}

class _AttachmentLoader extends AttachmentPayloadLoader {
  final loaded = <ChatAttachment>[];

  @override
  Future<AttachmentLoadResult> loadAll(
    List<ChatAttachment> attachments, {
    int textLimit = kAttachmentTextLimit,
    int imageBudgetBytes = kAttachmentImageBudgetBytes,
  }) async {
    if (attachments.isEmpty) {
      return const AttachmentLoadResult.loaded(
        AttachmentPayload(text: '', images: <String>[], notes: <String>[]),
      );
    }
    final texts = <String>[];
    final images = <String>[];
    final notes = <String>[];
    for (final attachment in attachments) {
      final result = await load(
        attachment,
        textLimit: textLimit,
        imageBudgetBytes: imageBudgetBytes,
      );
      final failure = result.failure;
      if (failure != null) return AttachmentLoadResult.failed(failure);
      final payload = result.payload!;
      if (payload.text.isNotEmpty) texts.add(payload.text);
      images.addAll(payload.images);
      notes.addAll(payload.notes);
    }
    return AttachmentLoadResult.loaded(
      AttachmentPayload(text: texts.join('\n\n'), images: images, notes: notes),
    );
  }

  @override
  Future<AttachmentLoadResult> load(
    ChatAttachment attachment, {
    int textLimit = 12000,
    int imageBudgetBytes = 10 * 1024 * 1024,
  }) async {
    loaded.add(attachment);
    return const AttachmentLoadResult.loaded(
      AttachmentPayload(text: '随这条语音发送的资料', images: [], notes: []),
    );
  }
}

class _SlowStopRecorder extends FakeVoiceRecorder {
  final stopped = Completer<Uint8List>();

  @override
  Future<Uint8List> stop() {
    stopCalls++;
    return stopped.future;
  }
}

VoiceSubmission _submission(Future<VoiceSubmissionResult> result) =>
    VoiceSubmission(duration: const Duration(seconds: 3), result: result);

Future<void> _settle() => pumpEventQueue(times: 40);

void main() {
  test('字幕和整段定稿不同，按定稿出餐费卡，点确认才执行一次', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    modelCalls.clear();
    addTearDown(modelCalls.clear);
    final h = _Harness();
    addTearDown(h.container.dispose);
    final recorder = FakeVoiceRecorder();
    final asrClient = FakeAsrClient();
    final polisher = FakeVoicePolisher(text: '错误金额');
    const pool = ModelPoolConfig(
      assignments: {
        AiCapability.asr: 'local::asr',
        AiCapability.captions: 'local::tinyasr',
        AiCapability.polish: 'local::vl',
      },
    );
    final finalText = Completer<String>();
    final voice = VoiceInputController(
      recorder: recorder,
      asrClient: asrClient,
      routing: () => (
        pool: pool,
        asr: false,
        missingAsr: false,
        captions: true,
        polish: false,
        localPolish: true,
      ),
      localRecognition: (_) => finalText.future,
      localPolisher: () => polisher,
    );
    addTearDown(voice.dispose);
    late Future<ChatNavTarget?> delivery;
    voice.onSubmitted = (s) => delivery = h.chat.sendVoice(s);
    await voice.press();
    recorder.emitTranscript!('今天下午吃饭花了两百块钱 帮我记一下');
    final released = voice.release();
    await _settle();
    expect(h.users.single.voiceStatus, VoiceMessageStatus.processing);
    expect(h.ledger.additions, isEmpty);
    finalText.complete('今天下午吃饭花了二十块钱 帮我记一下');
    await released;
    await delivery;
    final id = h.users.single.id;
    final timing = modelCalls.timing(id)!;
    expect(timing[TurnStage.card], isNotNull);
    final preview = timing[TurnStage.preview]!;
    expect(timing.summary, contains('松手到待确认 ${preview}ms'));
    expect(
      timing.summary,
      contains('转写后到待确认 ${preview - timing[TurnStage.asr]!}ms'),
    );
    expect(timing[TurnStage.saved], isNull);
    expect(timing.localExecutions, 0);
    expect(asrClient.callCount, 0);
    expect(polisher.callCount, 0);
    expect(h.llm.callCount, 0);
    expect(
      modelCalls.value
          .singleWhere(
            (call) =>
                call.operationId == id &&
                call.capability == AiCapability.polish,
          )
          .status,
      ModelCallStatus.completeCommand,
    );
    final card = h.container.read(chatControllerProvider).entries.last;
    expect(card.localAnswer?.actions, contains('确认执行'));
    expect(h.ledger.additions, isEmpty);
    await h.chat.chooseLocal(card.id, '确认执行');
    await h.chat.chooseLocal(card.id, '确认执行');
    expect(h.ledger.additions, [2000]);
    expect((await h.ledger.list()).single.categoryName, '餐饮');
    expect(timing[TurnStage.saved], isNotNull);
    expect(timing.summary, contains('本机工具执行 1 次'));
    expect(timing.requests, 0);
  });

  for (final proposal in ['打开设置', '帮我打开设置。', '明天上午十点提醒我开会', '记一笔午餐 35']) {
    test('整理稿不能把普通原话变成指令 · $proposal', () async {
      final h = _Harness();
      addTearDown(h.container.dispose);
      const raw = '讲一个关于春天的故事。';
      final result = VoiceSubmissionResult.success(proposal, original: raw);
      expect(await h.chat.sendVoice(_submission(Future.value(result))), isNull);
      await _settle();
      expect(h.users.single.text, raw);
      final entries = h.container.read(chatControllerProvider).entries;
      expect(entries.where((e) => e.card != null), isEmpty);
      expect(h.ledger.additions, isEmpty);
      expect(await h.container.read(toolServicesProvider).todo.list(), isEmpty);
    });
  }

  test('原话超过上限时即使整理稿变短也只保留可编辑原文', () async {
    final h = _Harness();
    addTearDown(h.container.dispose);
    final raw = '长' * 2001;
    final result = VoiceSubmissionResult.success('打开设置', original: raw);
    expect(await h.chat.sendVoice(_submission(Future.value(result))), isNull);
    expect(h.users.single.text, raw);
    expect(h.users.single.voiceStatus, VoiceMessageStatus.failed);
    expect(h.llm.callCount, 0);
  });

  test('captured audio is cached only after a message ID exists', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final h = _Harness();
    addTearDown(h.container.dispose);
    final result = Completer<VoiceSubmissionResult>();
    final submission = _submission(result.future);
    final captured = Uint8List.fromList(<int>[3, 4, 5]);
    final delivery = h.chat.sendVoice(submission);
    submission.capture(Uint8List.fromList(captured));
    final playback = h.container.read(voicePlaybackServiceProvider);
    final entryId = h.users.single.id;
    expect(playback.hasAudio(entryId), isTrue);
    expect(playback.retainedBytes, 3);
    expect(captured, <int>[3, 4, 5]);
    result.complete(const VoiceSubmissionResult.success('记一笔午餐 35'));
    await delivery;
    await _settle();
  });

  test(
    'invalidate reuses notifier safely and new text/voice both send',
    () async {
      final h = _Harness();
      addTearDown(h.container.dispose);
      final oldResult = Completer<VoiceSubmissionResult>();
      final oldDelivery = h.chat.sendVoice(_submission(oldResult.future));
      h.container.invalidate(chatControllerProvider);
      final rebuilt = h.container.read(chatControllerProvider.notifier);
      // Riverpod rebuilds this Notifier instance: build must restore usability.
      expect(identical(rebuilt, h.chat), isTrue);
      rebuilt.send('重建后的文字');
      final freshResult = Completer<VoiceSubmissionResult>();
      final freshDelivery = rebuilt.sendVoice(_submission(freshResult.future));
      oldResult.complete(const VoiceSubmissionResult.success('迟到旧语音'));
      expect(await oldDelivery, isNull);
      freshResult.complete(const VoiceSubmissionResult.success('重建后的语音'));
      await freshDelivery;
      await _settle();
      expect(h.llm.received, ['重建后的文字', '重建后的语音']);
      expect(h.users.map((e) => e.text), ['重建后的文字', '重建后的语音']);
    },
  );

  test(
    'old history read cannot merge its snapshot into rebuilt state',
    () async {
      final history = _GatedHistory();
      await history.append(
        ChatHistoryEntry(
          id: 'old-history',
          role: 'user',
          text: '清理前旧记录',
          createdAt: DateTime(2026, 12, 5),
        ),
      );
      final h = _Harness(history: history);
      addTearDown(h.container.dispose);
      final oldLoad = h.chat.initHistory();
      await history.loading.future;
      await history.clear();
      h.container.invalidate(chatControllerProvider);
      final rebuilt = h.container.read(chatControllerProvider.notifier);
      rebuilt.send('清理后的新消息');
      history.release.complete();
      await oldLoad;
      await _settle();
      expect(h.users.map((e) => e.text), ['清理后的新消息']);
      expect(h.llm.received, ['清理后的新消息']);
    },
  );

  test(
    'old rule completion cannot append into rebuild or drain new pending voice',
    () async {
      final ledger = _GatedLedger();
      final history = InMemoryChatHistorySource();
      final h = _Harness(key: null, ledger: ledger, history: history);
      addTearDown(h.container.dispose);
      final oldDelivery = h.chat.sendVoice(
        _submission(
          Future.value(const VoiceSubmissionResult.success('记一笔午餐 35')),
        ),
      );
      await ledger.entered.future;
      h.chat.cancelPendingVoiceSubmissions();
      await history.clear();
      h.container.invalidate(chatControllerProvider);
      final rebuilt = h.container.read(chatControllerProvider.notifier);
      final freshResult = Completer<VoiceSubmissionResult>();
      final freshDelivery = rebuilt.sendVoice(_submission(freshResult.future));
      rebuilt.send('记一笔晚餐 6');
      ledger.release.complete();
      await oldDelivery;
      await _settle();
      // The already-started write survives, but neither its receipt nor the new
      // pending transcript can be processed by the old drain continuation.
      expect(ledger.additions, [3500]);
      expect(
        h.container
            .read(chatControllerProvider)
            .entries
            .where((e) => e.role == ChatRole.agent),
        isEmpty,
      );
      freshResult.complete(const VoiceSubmissionResult.success('记一笔早餐 8'));
      await freshDelivery;
      await _settle();
      expect(ledger.additions, [3500, 800, 600]);
      expect(h.users.map((e) => e.text), ['记一笔早餐 8', '记一笔晚餐 6']);
      expect(
        (await history.loadOlder()).entries.any((e) => e.text.contains('35')),
        isFalse,
      );
    },
  );

  test('release submits synchronously before stop returns; ASR waits and same ID delivers once', () async {
    final h = _Harness();
    final recorder = _SlowStopRecorder();
    final client = FakeAsrClient(text: '帮我计划午餐')..gate = Completer<void>();
    final voice = VoiceInputController(
      useCloud: () => true,
      recorder: recorder,
      asrClient: client,
    );
    addTearDown(h.container.dispose);
    addTearDown(voice.dispose);
    var submitted = 0;
    var legacy = 0;
    Future<ChatNavTarget?>? delivery;
    voice.onRecognized = (_) => legacy++;
    voice.onSubmitted = (submission) {
      submitted++;
      delivery = h.chat.sendVoice(submission);
    };
    await voice.press();
    final release = voice.release();
    expect(h.users, hasLength(1));
    final id = h.users.single.id;
    expect(h.users.single.voiceStatus, VoiceMessageStatus.processing);
    expect(h.users.single.text, isEmpty);
    expect(h.llm.callCount, 0);
    expect(client.callCount, 0);
    recorder.stopped.complete(Uint8List.fromList([1, 2, 3]));
    await _settle();
    expect(client.callCount, 1);
    expect(h.llm.callCount, 0, reason: '挂起 ASR 不能送占位文本');
    expect(h.users.single.id, id);
    client.completeGate();
    await release;
    await delivery;
    await _settle();
    expect(submitted, 1);
    expect(legacy, 0);
    expect(h.users.single.id, id);
    expect(h.users.single.text, '帮我计划午餐');
    expect(h.llm.received, ['帮我计划午餐']);
    final history = await h.history.loadOlder();
    expect(history.entries.where((e) => e.role == 'user'), hasLength(1));
    expect(history.entries.singleWhere((e) => e.id == id).text, '帮我计划午餐');
  });

  test(
    '60 second auto stop and release submit exactly once at the duration cap',
    () async {
      final clock = FakeVoiceClock();
      final recorder = _SlowStopRecorder();
      final voice = VoiceInputController(
        useCloud: () => true,
        recorder: recorder,
        asrClient: FakeAsrClient(),
        timerFactory: clock.factory,
      );
      addTearDown(voice.dispose);
      final submissions = <VoiceSubmission>[];
      voice.onSubmitted = submissions.add;
      await voice.press();
      clock.timer!.fire();
      await voice.release();
      expect(submissions, hasLength(1));
      expect(submissions.single.duration, const Duration(seconds: 60));
      expect(recorder.stopCalls, 1);
      recorder.stopped.complete(Uint8List.fromList([1]));
      expect((await submissions.single.result).text, '记一笔午餐 35');
    },
  );

  test(
    'polishing keeps the same pending bubble and completes only once',
    () async {
      final h = _Harness();
      final gate = Completer<void>();
      final polisher = FakeVoicePolisher(text: '春天来了，花开了。', gate: gate);
      final voice = VoiceInputController(
        useCloud: () => true,
        recorder: FakeVoiceRecorder(),
        asrClient: FakeAsrClient(text: '春天来了 花开了'),
        polisher: polisher,
      );
      addTearDown(h.container.dispose);
      addTearDown(voice.dispose);
      Future<ChatNavTarget?>? delivery;
      voice.onSubmitted = (s) => delivery = h.chat.sendVoice(s);
      await voice.press();
      final release = voice.release();
      final id = h.users.single.id;
      await _settle();
      expect(voice.state.phase, VoiceInputPhase.polishing);
      expect(h.users.single.id, id);
      expect(h.users.single.voiceStatus, VoiceMessageStatus.processing);
      expect(h.llm.callCount, 0);
      gate.complete();
      await release;
      await delivery;
      await _settle();
      expect(h.users.single.id, id);
      expect(h.llm.received, ['春天来了，花开了。']);
      expect(polisher.callCount, 1);
    },
  );

  test('disposing voice while stop is pending settles submission without cancelling stop twice', () async {
    final recorder = _SlowStopRecorder();
    final client = FakeAsrClient();
    final voice = VoiceInputController(
      useCloud: () => true,
      recorder: recorder,
      asrClient: client,
    );
    VoiceSubmission? submission;
    voice.onSubmitted = (s) => submission = s;
    await voice.press();
    final release = voice.release();
    voice.dispose();
    expect((await submission!.result).failureReason, contains('已中断'));
    expect(recorder.cancelCalls, 0);
    recorder.stopped.complete(Uint8List.fromList([1, 2, 3]));
    await release;
    expect(client.callCount, 0);
  });

  test('permission failure and gesture cancellation do not submit', () async {
    for (final granted in [false, true]) {
      final voice = VoiceInputController(
        useCloud: () => true,
        recorder: FakeVoiceRecorder(granted: granted),
        asrClient: FakeAsrClient(),
      );
      var submissions = 0;
      voice.onSubmitted = (_) => submissions++;
      await voice.press();
      await voice.cancel();
      await voice.release();
      expect(submissions, 0);
      voice.dispose();
    }
  });

  test(
    'ASR failure settles the existing bubble and cannot retry its placeholder',
    () async {
      final h = _Harness();
      final voice = VoiceInputController(
        useCloud: () => true,
        recorder: FakeVoiceRecorder(),
        asrClient: FakeAsrClient(error: const asr.Network()),
      );
      addTearDown(h.container.dispose);
      addTearDown(voice.dispose);
      voice.onSubmitted = (s) => unawaited(h.chat.sendVoice(s));
      await voice.press();
      final release = voice.release();
      final id = h.users.single.id;
      await release;
      await _settle();
      expect(h.users.single.id, id);
      expect(h.users.single.voiceStatus, VoiceMessageStatus.failed);
      expect(h.users.single.reason, isNotEmpty);
      h.chat.retry(id);
      expect(h.chat.retryLatestFailed(), isFalse);
      h.chat.send('接下来聊午餐');
      await _settle();
      expect(h.llm.callCount, 1);
      expect(
        h.llm.requests.single.messages
            .where((m) => m.role == 'user')
            .map((m) => m.content),
        ['接下来聊午餐'],
      );
      expect(await h.ledger.list(), isEmpty);
    },
  );

  test('voice then text preserves online delivery and history order', () async {
    final h = _Harness();
    addTearDown(h.container.dispose);
    final result = Completer<VoiceSubmissionResult>();
    final delivery = h.chat.sendVoice(_submission(result.future));
    h.chat.send('第二条文字');
    await _settle();
    expect(h.users, hasLength(2));
    expect(h.llm.callCount, 0);
    result.complete(const VoiceSubmissionResult.success('第一条语音'));
    await delivery;
    await _settle();
    expect(h.llm.received, ['第一条语音', '第二条文字']);
    expect(
      (await h.history.loadOlder()).entries
          .where((e) => e.role == 'user')
          .map((e) => e.text),
      ['第一条语音', '第二条文字'],
    );
  });

  test(
    'voice then text executes each local ledger mutation once in order',
    () async {
      final h = _Harness(key: null);
      addTearDown(h.container.dispose);
      final result = Completer<VoiceSubmissionResult>();
      final delivery = h.chat.sendVoice(_submission(result.future));
      h.chat.send('记一笔晚餐 6');
      await _settle();
      expect(await h.ledger.list(), isEmpty);
      result.complete(const VoiceSubmissionResult.success('记一笔午餐 35'));
      await delivery;
      await _settle();
      final records = await h.ledger.list();
      expect(records, hasLength(2));
      expect(records.map((r) => r.amountCents), containsAll([3500, 600]));
      expect(h.ledger.additions, [3500, 600]);
      expect(h.llm.callCount, 0);
      expect(h.users.map((e) => e.text), ['记一笔午餐 35', '记一笔晚餐 6']);
    },
  );

  test(
    'later voice may recognize first but cannot execute ahead of earlier voice',
    () async {
      final h = _Harness();
      addTearDown(h.container.dispose);
      final first = Completer<VoiceSubmissionResult>();
      final second = Completer<VoiceSubmissionResult>();
      final a = h.chat.sendVoice(_submission(first.future));
      final b = h.chat.sendVoice(_submission(second.future));
      second.complete(const VoiceSubmissionResult.success('第二段'));
      await _settle();
      expect(h.llm.callCount, 0);
      first.complete(const VoiceSubmissionResult.success('第一段'));
      await Future.wait([a, b]);
      await _settle();
      expect(h.llm.received, ['第一段', '第二段']);
    },
  );

  test(
    'failed first voice releases later text without a model placeholder',
    () async {
      final h = _Harness();
      addTearDown(h.container.dispose);
      final result = Completer<VoiceSubmissionResult>();
      final delivery = h.chat.sendVoice(_submission(result.future));
      h.chat.send('后续消息');
      result.complete(const VoiceSubmissionResult.failure('没听清，请重新说一次。'));
      await delivery;
      await _settle();
      expect(h.llm.received, ['后续消息']);
      expect(h.users.first.voiceStatus, VoiceMessageStatus.failed);
    },
  );

  test('abandon unready voice releases text and ignores late successful transcript', () async {
    final h = _Harness();
    addTearDown(h.container.dispose);
    final result = Completer<VoiceSubmissionResult>();
    final delivery = h.chat.sendVoice(_submission(result.future));
    final id = h.users.single.id;
    h.chat.send('后续消息');
    h.chat.abandon(id);
    expect(await delivery, isNull);
    await _settle();
    result.complete(const VoiceSubmissionResult.success('记一笔午餐 35'));
    await _settle();
    expect(h.llm.received, ['后续消息']);
    expect(h.users.first.status, ChatStatus.abandoned);
    expect(await h.ledger.list(), isEmpty);
  });

  test('clear cancellation removes in-flight voice and waiting text without revival', () async {
    final history = PersistedChatHistorySource(rawStore: MemoryRawStore());
    final h = _Harness(history: history, key: null);
    addTearDown(h.container.dispose);
    final result = Completer<VoiceSubmissionResult>();
    final delivery = h.chat.sendVoice(_submission(result.future));
    h.chat.send('记一笔晚餐 6');
    h.chat.cancelPendingVoiceSubmissions();
    expect(await history.clear(), isTrue);
    h.container.invalidate(chatControllerProvider);
    h.container.read(chatControllerProvider.notifier);
    expect(await delivery, isNull);
    result.complete(const VoiceSubmissionResult.success('记一笔午餐 35'));
    await _settle();
    expect(h.users, isEmpty);
    expect((await history.loadOlder()).entries, isEmpty);
    expect(await h.ledger.list(), isEmpty);
    expect(h.llm.callCount, 0);
  });

  test(
    'clear while recognized voice LLM is hanging cannot append a late reply',
    () async {
      final history = PersistedChatHistorySource(rawStore: MemoryRawStore());
      final client = ScriptedLlmClient(autoClose: false);
      final h = _Harness(history: history, client: client);
      addTearDown(h.container.dispose);
      await h.chat.sendVoice(
        _submission(
          Future.value(const VoiceSubmissionResult.success('帮我计划午餐')),
        ),
      );
      await _settle();
      expect(client.callCount, 1);
      expect(h.users.single.status, ChatStatus.streaming);
      h.chat.cancelPendingVoiceSubmissions();
      expect(await history.clear(), isTrue);
      // Keep the controller alive: this represents the awaited attachment-cache
      // cleanup window before clearChatHistory invalidates the provider.
      client.controllers.single.add(const TextDelta('迟到的回复'));
      client.controllers.single.add(const Done());
      await _settle();
      expect((await history.loadOlder()).entries, isEmpty);
      expect(
        h.container
            .read(chatControllerProvider)
            .entries
            .any((e) => e.role == ChatRole.agent && e.text.contains('迟到')),
        isFalse,
      );
      expect(h.users.single.status, ChatStatus.abandoned);
    },
  );

  test('clear does not undo an already-started voice write, but drops its late receipt', () async {
    final ledger = _GatedLedger();
    final history = PersistedChatHistorySource(rawStore: MemoryRawStore());
    final h = _Harness(key: null, history: history, ledger: ledger);
    addTearDown(h.container.dispose);
    final delivery = h.chat.sendVoice(
      _submission(
        Future.value(const VoiceSubmissionResult.success('记一笔午餐 35')),
      ),
    );
    await ledger.entered.future;
    h.chat.cancelPendingVoiceSubmissions();
    expect(await history.clear(), isTrue);
    ledger.release.complete();
    await delivery;
    await _settle();
    // The tool's storage operation had already started. Cancellation is not a
    // rollback and must not claim the record was removed.
    expect((await ledger.list()).single.amountCents, 3500);
    expect((await history.loadOlder()).entries, isEmpty);
    expect(
      h.container
          .read(chatControllerProvider)
          .entries
          .where((e) => e.role == ChatRole.agent),
      isEmpty,
    );
  });

  test('clear voice cancellation leaves an already-submitted ordinary text turn alone', () async {
    final client = ScriptedLlmClient(autoClose: false);
    final h = _Harness(client: client);
    addTearDown(h.container.dispose);
    h.chat.send('普通文字');
    await _settle();
    h.chat.cancelPendingVoiceSubmissions();
    client.controllers.single.add(const TextDelta('正常回复'));
    client.controllers.single.add(const Done());
    await _settle();
    expect(h.users.single.status, ChatStatus.done);
    expect(h.container.read(chatControllerProvider).entries.last.text, '正常回复');
  });

  test('controller disposal resolves pending delivery and cannot run business later', () async {
    final h = _Harness(key: null);
    final result = Completer<VoiceSubmissionResult>();
    final delivery = h.chat.sendVoice(_submission(result.future));
    h.container.dispose();
    expect(await delivery, isNull);
    result.complete(const VoiceSubmissionResult.success('记一笔午餐 35'));
    await _settle();
    expect(await h.ledger.list(), isEmpty);
  });

  test(
    'overlong transcript stays editable on failed message and never executes',
    () async {
      final h = _Harness(key: null);
      addTearDown(h.container.dispose);
      final text = '记一笔午餐 35${'。' * 2001}';
      await h.chat.sendVoice(
        _submission(Future.value(VoiceSubmissionResult.success(text))),
      );
      expect(h.users.single.text, text);
      expect(h.users.single.voiceStatus, VoiceMessageStatus.failed);
      expect(h.users.single.reason, contains('尚未执行'));
      h.chat.retry(h.users.single.id);
      await _settle();
      expect(await h.ledger.list(), isEmpty);
      expect(h.llm.callCount, 0);
    },
  );

  test(
    'voice navigation removes only its placeholder and never replays to model',
    () async {
      final h = _Harness();
      addTearDown(h.container.dispose);
      final result = Completer<VoiceSubmissionResult>();
      final delivery = h.chat.sendVoice(_submission(result.future));
      final id = h.users.single.id;
      h.chat.send('导航后的一条消息');
      result.complete(const VoiceSubmissionResult.success('打开设置'));
      expect(await delivery, ChatNavTarget.settings);
      await _settle();
      expect(h.users.map((e) => e.text), ['导航后的一条消息']);
      expect(h.users.any((e) => e.id == id), isFalse);
      expect(h.llm.callCount, 1);
      expect(
        h.llm.requests.single.messages.any((m) => m.content.contains('打开设置')),
        isFalse,
      );
      expect(
        (await h.history.loadOlder()).entries.any((e) => e.id == id),
        isFalse,
      );
      expect(
        (await h.history.loadOlder()).entries
            .where((e) => e.role == 'user')
            .map((e) => e.text),
        ['导航后的一条消息'],
      );
    },
  );

  test(
    'attachment is bound at submission and suppresses local navigation',
    () async {
      final h = _Harness();
      addTearDown(h.container.dispose);
      const attachment = ChatAttachment(
        kind: AttachmentKind.text,
        name: '原附件.txt',
        bytes: 12,
      );
      final result = Completer<VoiceSubmissionResult>();
      final delivery = h.chat.sendVoice(
        _submission(result.future),
        attachments: const <ChatAttachment>[attachment],
      );
      expect(h.users.single.attachments.single, same(attachment));
      result.complete(const VoiceSubmissionResult.success('打开设置'));
      expect(await delivery, isNull);
      await _settle();
      expect(h.loader.loaded, [attachment]);
      expect(h.llm.callCount, 1);
      expect(h.llm.received.single, contains('随这条语音发送的资料'));
      expect(
        (await h.history.loadOlder()).entries.first.attachments.single['name'],
        '原附件.txt',
      );
    },
  );

  test('cold start restores unfinished voice as failure, keeps completed voice metadata', () async {
    final store = MemoryRawStore();
    final history = PersistedChatHistorySource(rawStore: store);
    await history.append(
      ChatHistoryEntry(
        id: 'v1',
        role: 'user',
        text: '',
        createdAt: DateTime(2026, 12, 5),
        voiceStatus: 'processing',
        voiceDurationMs: 3200,
      ),
    );
    await history.append(
      ChatHistoryEntry(
        id: 'queued',
        role: 'user',
        text: '识别完成仍在排队',
        createdAt: DateTime(2026, 12, 5),
        voiceStatus: 'ready',
        voiceDurationMs: 4000,
        voiceDeliveryPending: true,
      ),
    );
    await history.append(
      ChatHistoryEntry(
        id: 'v2',
        role: 'user',
        text: '已识别文字',
        createdAt: DateTime(2026, 12, 5),
        voiceStatus: 'ready',
        voiceDurationMs: 4000,
      ),
    );
    final h = _Harness(history: PersistedChatHistorySource(rawStore: store));
    addTearDown(h.container.dispose);
    await h.chat.initHistory();
    expect(h.users.first.voiceStatus, VoiceMessageStatus.failed);
    expect(h.users.first.reason, contains('已中断'));
    expect(h.users.first.voiceDuration, const Duration(milliseconds: 3200));
    expect(h.users[1].voiceStatus, VoiceMessageStatus.failed);
    expect(h.users[1].reason, contains('未处理完成'));
    expect(h.users.last.voiceStatus, VoiceMessageStatus.ready);
    expect(h.users.last.text, '已识别文字');
    h.chat.retry('v1');
    h.chat.retry('queued');
    await _settle();
    expect(h.llm.callCount, 0);
  });

  test(
    'history replacement updates once in place and cannot recreate cleared IDs',
    () async {
      final history = PersistedChatHistorySource(rawStore: MemoryRawStore());
      final date = DateTime(2026, 12, 5);
      final pending = ChatHistoryEntry(
        id: 'v',
        role: 'user',
        text: '',
        createdAt: date,
        voiceStatus: 'processing',
      );
      final ready = ChatHistoryEntry(
        id: 'v',
        role: 'user',
        text: '最终文字',
        createdAt: date,
        voiceStatus: 'ready',
      );
      final add = history.append(pending);
      final replace = history.replace(ready);
      await Future.wait([add, replace]);
      expect((await history.loadOlder()).entries, hasLength(1));
      expect((await history.loadOlder()).entries.single.text, '最终文字');
      final clear = history.clear();
      final late = history.replace(ready);
      expect(await clear, isTrue);
      await late;
      expect((await history.loadOlder()).entries, isEmpty);
    },
  );
}
