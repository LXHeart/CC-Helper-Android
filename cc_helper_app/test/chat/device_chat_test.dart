import 'dart:async';
import 'dart:typed_data';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/voice_input.dart';
import 'package:cc_helper_app/chat/voice_polish_providers.dart';
import 'package:cc_helper_app/chat/voice_submission.dart';
import 'package:cc_helper_app/local_agent/routing.dart';
import 'package:cc_helper_app/local_agent/runtime.dart';
import 'package:cc_helper_app/notify/review_runtime.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;

import '../support/mocks.dart';
import '../support/fake_raw_store.dart';

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';

import 'voice_fakes.dart';

class _Device extends LocalRuntime {
  final prompts = <String>[];
  Completer<void>? gate;
  int stopped = 0;
  @override
  Future<Map<String, bool>> status() async => {
    'vl': true,
    'asr': true,
    'bge': false,
  };
  @override
  Future<void> cancel() async {
    stopped++;
  }

  @override
  Future<String> generate(
    String prompt,
    List<Uint8List> images,
    void Function(String) onText,
  ) async {
    prompts.add(prompt);
    onText('私密');
    await gate?.future;
    onText('回复');
    return '私密回复';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var hasLocal = true;
  late _Device device;
  late ProviderContainer c;
  late ChatController chat;
  late MemorySettingsPrefs prefs;
  late ScriptedLlmClient remote;
  late InMemoryLedgerRepository ledger;
  List<ChatEntry> entries() => c.read(chatControllerProvider).entries;
  Future<void> settle() async {
    for (var i = 0; i < 80; i++) {
      await Future<void>.delayed(Duration.zero);
      if (!entries().any(
        (e) =>
            e.status == ChatStatus.queued || e.status == ChatStatus.streaming,
      )) {
        return;
      }
    }
    fail('队列没有结束');
  }

  Future<void> mode(AiMode mode) async {
    await prefs.trySetString(modeKey, mode.name);
    c.invalidate(aiModeProvider);
    expect(c.read(aiModeProvider), mode);
  }

  setUp(() async {
    hasLocal = true;
    device = _Device();
    prefs = MemorySettingsPrefs({modeKey: 'local'});
    ledger = InMemoryLedgerRepository();
    remote = ScriptedLlmClient(
      responses: const [
        [TextDelta('完成'), Done()],
      ],
    );
    final raw = FakeRawStore();
    final queue = SerialWriteQueue();
    final session = StorageSession(
      StorageService(
        rawStore: raw,
        queue: queue,
        todoStore: TodoStore(rawStore: raw, queue: queue),
      ),
    );
    await session.load();
    c = ProviderContainer(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        activeModelsProvider.overrideWith(
          (_) async => hasLocal ? {'vl', 'asr'} : <String>{},
        ),
        localRuntimeProvider.overrideWithValue(device),
        settingsPrefsProvider.overrideWith((_) async => prefs),
        keyStoreProvider.overrideWithValue(FakeKeyStore('test-only')),
        llmClientProvider.overrideWithValue(remote),
        chatHistoryProvider.overrideWithValue(InMemoryChatHistorySource()),
        toolServicesProvider.overrideWithValue(
          ToolServices(
            ledger: ledger,
            expiry: InMemoryExpiryRepository(),
            todo: InMemoryTodoRepository(),
            weight: InMemoryWeightRepository(),
            kit: const TransitionalKitService(),
          ),
        ),
      ],
    );
    addTearDown(c.dispose);
    await c.read(settingsPrefsProvider.future);
    await c.read(activeModelsProvider.future);
    chat = c.read(chatControllerProvider.notifier);
  });

  test('已配密钥仍遵守纯本地，追问有上下文，重载后不回放给云端', () async {
    chat.send('私密问题');
    await settle();
    chat.send('请重复一次');
    await settle();
    expect(device.prompts.last, contains('私密回复'));
    expect(remote.requests, isEmpty);
    expect(await prepareReview(prefs), isNull);
    await mode(AiMode.cloud);
    c.invalidate(chatControllerProvider);
    chat = c.read(chatControllerProvider.notifier);
    await chat.initHistory();
    expect(entries().any((e) => e.text == '私密问题'), isTrue);
    chat.send('请回答新的问题');
    await settle();
    expect(
      remote.requests.single.messages.map((e) => e.content).join(),
      isNot(contains('私密')),
    );
  });

  test('本机回答只使用相关授权记忆，生成中撤权即废弃，不保留旧回答', () async {
    final store = c.read(storageSessionProvider).service.personalMemoryStore;
    await store.save(title: '饮食偏好', content: '不吃香菜', enabled: true);
    await store.save(title: '饮食其他', content: '不能读取的内容', enabled: false);
    device.gate = Completer<void>();
    chat.send('今晚吃什么？');
    for (var i = 0; i < 60 && device.prompts.isEmpty; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(device.prompts.single, contains('不吃香菜'));
    expect(device.prompts.single, isNot(contains('不能读取的内容')));
    expect(entries().last.text, isNot(contains('私密')));
    final item = (await store.loadState()).items.firstWhere((e) => e.enabled);
    await store.setEnabled(item, false);
    device.gate!.complete();
    await settle();
    expect(entries().last.text, contains('资料已变化'));
    chat.send('再推荐一顿晚餐');
    await settle();
    expect(device.prompts.last, isNot(contains('香菜')));
    expect(remote.requests, isEmpty);
  });

  test('纯本地模型不可用时提示启用方式，绝不转到已配置的云端', () async {
    hasLocal = false;
    c.invalidate(activeModelsProvider);
    await c.read(activeModelsProvider.future);
    chat.send('请推荐一部电影');
    await settle();
    expect(entries().last.text, contains('安装或启用'));
    expect(remote.requests, isEmpty);
  });

  test('混合优先本机，复杂请求不携带先前本机对话', () async {
    await mode(AiMode.auto);
    chat.send('私密提问');
    chat.send('请深度分析月球形成原因');
    await settle();
    expect(device.prompts, hasLength(1));
    expect(
      remote.requests.single.messages.map((e) => e.content).join(),
      isNot(contains('私密')),
    );
  });

  test('混合下按文字分配处理，指定本机的长文不会被后来的云端对话回放', () async {
    await mode(AiMode.auto);
    final pool = c.read(modelPoolProvider.notifier);
    await pool.save(
      const ModelPoolConfig(preferences: {AiCapability.text: AiMode.local}),
    );
    chat.send('请深度分析私密内容');
    await settle();
    expect(device.prompts, hasLength(1));
    expect(remote.requests, isEmpty);
    await pool.save(
      const ModelPoolConfig(preferences: {AiCapability.text: AiMode.cloud}),
    );
    chat.send('你好');
    await settle();
    expect(
      remote.requests.single.messages.map((m) => m.content).join(),
      isNot(contains('私密')),
    );
  });

  test('仅云端没有文字模型时保留快捷规则，普通请求给出配置提示', () async {
    await mode(AiMode.cloud);
    await c
        .read(modelPoolProvider.notifier)
        .save(const ModelPoolConfig(providers: [legacyProvider]));
    chat.send('请推荐一部电影');
    await settle();
    expect(entries().last.text, contains('文字对话'));
    expect(device.prompts, isEmpty);
    expect(remote.requests, isEmpty);
  });

  test('模型输出中途停止，不显示迟到的片段，后续继续处理', () async {
    device.gate = Completer<void>();
    chat.send('写一个长故事');
    for (var i = 0; i < 50 && device.prompts.isEmpty; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(entries().last.text, '私密');
    chat.abandon(entries().first.id);
    device.gate!.complete();
    chat.send('第二个问题');
    await settle();
    expect(entries().first.status, ChatStatus.abandoned);
    expect(entries().where((e) => e.role == ChatRole.agent), hasLength(1));
    expect(device.stopped, 1);
    expect(device.prompts.last, isNot(contains('长故事')));
  });

  test('多笔预览取消、双击确认和同额不同项目', () async {
    for (final accept in [false, true]) {
      chat.send('早餐12元午餐12元打车28元');
      await settle();
      expect(await ledger.list(), isEmpty);
      final id = entries().last.id;
      await Future.wait([
        for (var i = 0; i < 2; i++)
          chat.chooseLocal(id, accept ? '确认执行' : '取消'),
      ]);
    }
    expect(
      (await ledger.list()).map((e) => e.amountCents),
      unorderedEquals([1200, 1200, 2800]),
    );
    expect(remote.requests, isEmpty);
  });

  test('口语账单整句核对，否定、日期不明或金额不完整时不写入', () async {
    for (final text in [
      '别记早餐12元午餐35元',
      '昨天早餐12元，午餐35元',
      '记一笔早餐12元午餐0元',
      '早餐12元午餐35元，还有一笔',
    ]) {
      chat.send(text);
      await settle();
      expect(entries().last.localAnswer?.actions, isNot(contains('确认执行')));
      expect(await ledger.list(), isEmpty);
    }
    chat.send('今天早上吃早饭花了12元，中午吃饭35元，晚上打车28元。');
    await settle();
    expect(await ledger.list(), isEmpty);
    expect(entries().last.text, contains('合计 75.00 元'));
    await chat.chooseLocal(entries().last.id, '确认执行');
    expect(
      (await ledger.list()).map((e) => e.amountCents),
      unorderedEquals([1200, 3500, 2800]),
    );
  });

  test('直接提交语音中文金额，原文不变，核对后逐笔入账', () async {
    const transcript = '今天早上吃早饭花了十二元，中午吃饭三十五元，晚上打车二十八元。';
    await chat.sendVoice(
      VoiceSubmission(
        duration: const Duration(seconds: 7),
        result: Future.value(const VoiceSubmissionResult.success(transcript)),
      ),
    );
    await settle();
    expect(entries().first.text, transcript);
    expect(entries().last.text, contains('合计 75.00 元'));
    expect(await ledger.list(), isEmpty);
    final id = entries().last.id;
    await chat.chooseLocal(id, '确认执行');
    await chat.chooseLocal(id, '确认执行');
    final records = await ledger.list();
    expect(
      records.map((r) => r.amountCents),
      unorderedEquals([1200, 3500, 2800]),
    );
    expect(records.every((r) => r.source.name == 'voice'), isTrue);
    expect(remote.requests, isEmpty);
  });

  for (final selected in AiMode.values) {
    test('定时指令走确认卡，改口后旧卡不可执行，${selected.label}', () async {
      await mode(selected);
      if (selected == AiMode.cloud) {
        hasLocal = false;
        c.invalidate(activeModelsProvider);
      }
      Future<void> speak(String text) async {
        await chat.sendVoice(
          VoiceSubmission(
            duration: const Duration(seconds: 5),
            result: Future.value(VoiceSubmissionResult.success(text)),
          ),
        );
        await settle();
      }

      String pendingId() =>
          entries()
                  .lastWhere((e) => e.card != null)
                  .card!
                  .actions
                  .first
                  .payload['confirmationId']
              as String;
      await speak('你提醒我早上十点半吃饭');
      expect(entries().last.text, contains('10:30 吃饭'));
      final first = pendingId();
      await speak('我是让你帮我添加一个代办 早上十点钟吃饭');
      expect(entries().last.text, contains('10:00 吃饭'));
      expect(entries().last.text, contains('尚未保存'));
      final next = pendingId();
      final todo = c.read(toolServicesProvider).todo;
      expect(await chat.confirmAndRun(first), isFalse);
      expect(await todo.list(), isEmpty);
      expect(await chat.confirmAndRun(next), isTrue);
      expect(await chat.confirmAndRun(next), isFalse);
      final item = (await todo.list()).single;
      expect(item.title, '吃饭');
      expect(item.dueTime, '10:00');
      expect(item.reminder?['mode'], 'atDeadline');
      expect(item.source.name, 'voice');
      expect(device.prompts, isEmpty);
      expect(remote.requests, isEmpty);
    });
  }

  test('时间不明确先追问，非纠正的同名事项不覆盖旧卡', () async {
    chat.send('提醒我十点吃饭');
    await settle();
    expect(entries().last.text, contains('准确时间'));
    expect(entries().where((e) => e.card != null), isEmpty);
    chat.send('明天早上十点提醒我吃饭');
    await settle();
    chat.send('帮我添加一个待办，后天上午十点钟吃饭');
    await settle();
    final cards = entries().where((e) => e.card != null);
    expect(cards, hasLength(2));
    expect(cards.every((e) => e.card!.actions.isNotEmpty), isTrue);
    expect(await c.read(toolServicesProvider).todo.list(), isEmpty);
    expect(remote.requests, isEmpty);
  });

  test('两项提醒沿用原有逐条确认，未点确认时不写入', () async {
    chat.send('明天下午三点提醒我去医院复查，提前半小时提醒，顺便把今晚买药的事情也记下来。');
    await settle();
    expect(entries().last.text, contains('14:30 提醒'));
    expect(entries().last.text, contains('今晚买药，'));
    expect(entries().where((e) => e.card != null), hasLength(2));
    final todo = c.read(toolServicesProvider).todo;
    expect(await todo.list(), isEmpty);
    final ids = entries()
        .where((e) => e.card != null)
        .map((e) => e.card!.actions.first.payload['confirmationId'] as String)
        .toList();
    for (final id in ids) {
      expect(await chat.confirmAndRun(id), isTrue);
      expect(await chat.confirmAndRun(id), isFalse);
    }
    final records = await todo.list();
    expect(records.map((e) => e.title), unorderedEquals(['去医院复查', '今晚买药']));
    final exam = records.firstWhere((e) => e.title == '去医院复查');
    expect(exam.dueTime, '15:00');
    expect(exam.reminder?['mode'], 'custom');
    expect(exam.reminder?['customAt'].toString(), contains('14:30'));
    expect(remote.requests, isEmpty);
  });

  test('小票只提议固定支出，拒绝多行、无效日期和金额', () {
    Map<String, Object>? read(String s) => parseLocalReceipt(s, '2026-12-29');
    const valid = '示例超市|12.35|2026-12-01|购物';
    expect(read(valid)?['amountFen'], 1235);
    expect(read(valid)?['direction'], 'out');
    for (final text in [
      '未知',
      '$valid\n$valid',
      '$valid|删除',
      valid.replaceFirst('12.35', '-1'),
      valid.replaceFirst('12.35', '12.345'),
      valid.replaceFirst('12-01', '02-30'),
      valid.replaceFirst('12-01', '12-30'),
      valid.replaceFirst('购物', '工资'),
    ]) {
      expect(read(text), isNull, reason: text);
    }
  });

  test('支出追问从真实账本计算，按分类比较，不让模型编数字', () async {
    chat.send('早餐12元打车28元');
    await settle();
    await chat.chooseLocal(entries().last.id, '确认执行');
    chat.send('这个月花了多少钱？');
    await settle();
    chat.send('和上个月相比呢？');
    await settle();
    expect(entries().last.text, contains('多支出 40.00 元'));
    chat.send('主要多在哪些方面？');
    await settle();
    expect(entries().last.text, contains('交通 多支出 28.00 元'));
    expect(remote.requests, isEmpty);
    expect(device.prompts, isEmpty);
  });

  test('本机润色只交给本地模型，切换仅云端后不再调用本机模型', () async {
    final polisher = c.read(localVoicePolisherProvider)!;
    expect(await polisher.polish('转写原文').single, '私密回复');
    expect(device.prompts.single, contains('转写原文'));
    expect(remote.requests, isEmpty);
    await mode(AiMode.cloud);
    expect(c.read(localVoicePolisherProvider), isNull);
  });

  test('语音最终结果覆盖预览，纯本地禁止上传和整理', () async {
    final recorder = FakeVoiceRecorder(audio: Uint8List.fromList([1, 2, 3]));
    final asr = FakeAsrClient();
    final polisher = FakeVoicePolisher();
    final voice = VoiceInputController(
      recorder: recorder,
      asrClient: asr,
      polisher: polisher,
      useCloud: () => true,
      canUpload: () => false,
      localRecognition: (_) async => '最终文字',
    );
    addTearDown(voice.dispose);
    String? result;
    voice.onRecognized = (text) => result = text;
    await voice.press();
    recorder.emitTranscript?.call('中间结果');
    await voice.release();
    expect(result, '最终文字');
    expect(asr.callCount, 0);
    expect(polisher.callCount, 0);
  });

  test('仅装语音模型时，按住说话和整理不应提前走云端', () {
    expect(allowCloudVoice(AiMode.auto, {'asr'}), isFalse);
    expect(allowCloudVoice(AiMode.auto, {'vl'}), isFalse);
    expect(allowCloudVoice(AiMode.local, {}), isFalse);
    expect(allowCloudVoice(AiMode.cloud, {'vl', 'asr'}), isTrue);
    expect(allowCloudVoice(AiMode.auto, {'bge'}), isTrue);
  });

  test('自动选择四种安装组合和断网回退', () {
    TurnRoute route(bool vl, bool key, {bool offline = false}) => routeTurn(
      AiMode.auto,
      hasCloud: key,
      hasLocal: vl,
      text: '你好',
      document: false,
      offline: offline,
    );
    expect(route(false, false), TurnRoute.rules);
    expect(route(true, false), TurnRoute.device);
    expect(route(false, true), TurnRoute.remote);
    expect(route(true, true), TurnRoute.device);
    expect(route(true, true, offline: true), TurnRoute.device);
  });
}
