import 'package:cc_helper_app/notify/todo_alarm_bridge.dart'
    show kTodoAlarmChannel;
import 'package:cc_helper_app/chat/nav_intent.dart';

import 'dart:async';
import 'dart:typed_data';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart' show ExpiryRecord;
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
import 'package:cc_helper_app/local_agent/retrieval.dart';
import 'package:cc_helper_app/notify/review_runtime.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/model_calls.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;

import '../support/mocks.dart';
import '../support/fake_raw_store.dart';

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/storage_service.dart';

import 'voice_fakes.dart';

enum _Choice { none, local, cloud }

class _MemoryStore extends FakeRawStore {
  int? remaining;
  @override
  Future<RawRead> read(String key) {
    if (key == StorageKeys.personalMemory && remaining != null) {
      if (remaining == 0) {
        return Future.value(const RawRead(RawReadState.ioError));
      }
      remaining = remaining! - 1;
    }
    return super.read(key);
  }
}

class _Device extends LocalRuntime {
  int embeddings = 0;
  bool broken = false;
  bool hasBge = false;

  @override
  Future<Embed> encoder() async {
    if (broken) throw const FormatException();
    return (text) async {
      embeddings++;
      return Float32List(512)..[0] = 1;
    };
  }

  String result = '私密回复';
  int classifications = 0;
  @override
  Future<String> classify(String prompt, String grammar) async {
    classifications++;
    return 'clarify';
  }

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
  Stream<String> polish(
    String prompt, {
    required int limit,
    required Duration timeout,
  }) {
    prompts.add(prompt);
    return Stream.value(result);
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
    return result;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var hasLocal = true;
  final today = DateTime.now();
  final morning = DateTime(today.year, today.month, today.day, 11, 4);
  late DateTime clock;
  late _Device device;
  late _MemoryStore raw;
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

  ModelPoolConfig choices(_Choice choice) => ModelPoolConfig(
    providers: [legacyProvider],
    assignments: switch (choice) {
      _Choice.local => {
        for (final cap in [
          AiCapability.text,
          AiCapability.polish,
          AiCapability.intent,
          AiCapability.noteSummary,
          AiCapability.noteQa,
        ])
          cap: 'local::vl',
        AiCapability.asr: 'local::asr',
        AiCapability.semantic: 'local::bge',
      },
      _Choice.cloud => {
        AiCapability.text: 'legacy::${legacyProvider.models.first.id}',
      },
      _Choice.none => {},
    },
  );

  Future<void> mode(_Choice choice) async {
    expect(
      await c.read(modelPoolProvider.notifier).save(choices(choice)),
      isTrue,
    );
  }

  setUp(() async {
    clock = morning;
    hasLocal = true;
    device = _Device();
    prefs = MemorySettingsPrefs({
      kModelPoolPref: choices(_Choice.local).encode(),
    });
    ledger = InMemoryLedgerRepository();
    modelCalls.clear();
    remote = ScriptedLlmClient(
      responses: [
        const [TextDelta('完成'), Done()],
      ],
    );
    raw = _MemoryStore();
    final queue = SerialWriteQueue();
    final session = StorageSession(
      StorageService(
        rawStore: raw,
        queue: queue,
        todoStore: TodoStore(rawStore: raw, queue: queue),
      ),
    );
    await session.load();
    final services = buildPersistedToolServices(session: session);
    c = ProviderContainer(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        briefingClockProvider.overrideWithValue(() => clock),
        activeModelsProvider.overrideWith(
          (_) async => {
            if (hasLocal) ...['vl', 'asr'],
            if (device.hasBge) 'bge',
          },
        ),
        localRuntimeProvider.overrideWithValue(device),
        settingsPrefsProvider.overrideWith((_) async => prefs),
        keyStoreProvider.overrideWithValue(FakeKeyStore('test-only')),
        llmClientProvider.overrideWithValue(remote),
        chatHistoryProvider.overrideWithValue(InMemoryChatHistorySource()),
        toolServicesProvider.overrideWithValue(
          ToolServices(
            ledger: ledger,
            scheduleCommands: services.scheduleCommands,
            notesCommands: services.notesCommands,
            habitsCommands: services.habitsCommands,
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

  const preference = '请提取偏好：我不吃香菜';
  const proposed = '{"category":"diet","title":"忌口","content":"我不吃香菜"}';
  Future<void> configure(
    AiCapability capability, {
    bool permitted = true,
    bool local = false,
  }) async {
    final target = local ? 'local::vl' : 'p::plain';
    final config = ModelPoolConfig(
      providers: const [
        PoolProvider(
          id: 'p',
          name: '测试',
          baseUrl: 'https://example.invalid',
          protocol: AiProtocol.chatCompletions,
          models: [PoolModel(id: 'plain')],
        ),
      ],
      assignments: {AiCapability.text: 'local::vl', capability: target},
    ).withPermission(capability, permitted);
    expect(await c.read(modelPoolProvider.notifier).save(config), isTrue);
  }

  for (final local in [false, true]) {
    test('偏好提取只用本轮原话，不依赖工具，生成待确认卡 local=$local', () async {
      await configure(AiCapability.preference, local: local);
      chat.send('前文隐私');
      await settle();
      device.result = proposed;
      remote.responses[0] = const [TextDelta(proposed), Done()];
      chat.send(preference);
      await settle();
      if (local) {
        expect(remote.requests, isEmpty);
        expect(device.prompts.last, isNot(contains('前文隐私')));
        expect(device.prompts.last, contains(preference));
      } else {
        final request = remote.requests.single;
        expect(request.tools, isEmpty);
        expect(request.capability, AiCapability.preference);
        expect(
          request.operationId,
          entries().where((e) => e.text == preference).single.id,
        );
        expect(request.messages, hasLength(2));
        expect(request.messages.first.content, isNot(contains('前文隐私')));
        expect(request.messages.last.content, preference);
      }
      expect(entries().last.card, isNotNull);
      expect(
        await c
            .read(storageSessionProvider)
            .service
            .preferenceStore
            .readEnabled(),
        isEmpty,
      );
    });
  }

  test('云端偏好未授权、仅本机、拒绝外发均阻断，不能生成虚假偏好', () async {
    await configure(AiCapability.preference, permitted: false);
    chat.send(preference);
    await settle();
    await configure(AiCapability.preference);
    c.read(privateModeProvider.notifier).setEnabled(true);
    chat.send(preference);
    await settle();
    chat.send('请仅在我的手机上处理，$preference');
    await settle();
    expect(remote.requests, isEmpty);
    remote.responses[0] = const [
      TextDelta('{"category":"diet","title":"忌口","content":"不喝牛奶"}'),
      Done(),
    ];
    chat.send(preference);
    await settle();
    expect(remote.requests, hasLength(1));
    expect(entries().where((e) => e.card != null), isEmpty);
  });

  test('主动关闭 BGE 只显示按关键词查找', () async {
    await configure(AiCapability.intent, local: true);
    chat.send('查记忆旅行');
    await settle();
    expect(entries().last.text, contains('仅按关键词'));
    expect(entries().last.text, isNot(contains('不可用')));
  });

  test('意图规则追问不计推理，实际推理区分本机与云端', () async {
    chat.send('帮我记一下');
    await settle();
    expect(modelCalls.value.first.status, ModelCallStatus.rules);
    expect(device.classifications, 0);
    chat.send('帮我找一下丢失的钥匙');
    await settle();
    expect(device.classifications, 1);
    expect(modelCalls.value.first.status, ModelCallStatus.success);
    await configure(AiCapability.intent);
    remote.responses[0] = const [TextDelta('{"action":"none"}'), Done()];
    chat.send('帮我找一下遗失的手机');
    await settle();
    expect(remote.requests.single.capability, AiCapability.intent);
    expect(remote.requests.single.tools, isEmpty);
    expect(remote.requests.single.messages.last.content, '帮我找一下遗失的手机');
  });

  test('独立开启本机偏好规则，无需分配偏好模型', () async {
    await c
        .read(modelPoolProvider.notifier)
        .save(choices(_Choice.local).copyWith(rulePreferences: true));
    chat.send('我不吃香菜');
    await settle();
    expect(entries().where((e) => e.card != null), hasLength(1));
    expect(remote.requests, isEmpty);
  });

  test('已配密钥仍遵守纯本地，追问有上下文，重载后不回放给云端', () async {
    chat.send('私密问题');
    await settle();
    chat.send('请重复一次');
    await settle();
    expect(device.prompts.last, contains('私密回复'));
    expect(remote.requests, isEmpty);
    expect(await prepareReview(prefs, capability: AiCapability.review), isNull);
    await mode(_Choice.cloud);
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

  for (final text in [
    '早报添加封面这件事明天提醒一下我',
    '修改早报标题这件事明天提醒我',
    '早报添加封面这件事明天帮我设个提醒',
  ]) {
    test('事项与简报名重合时仍追问时间 $text', () async {
      chat.send(text);
      await settle();
      await pumpEventQueue();
      expect(entries().last.text, contains(text.split('这件事').first));
      expect(entries().last.text, contains('明天几点'));
      expect(chat.briefingProposalId, isNull);
      expect(await c.read(toolServicesProvider).todo.list(), isEmpty);
    });
  }

  for (final text in ['早报去掉待办，今天没有日程就改到08:30', '早报只看日程，只看记账']) {
    test('简报歧义先澄清，不生成提议 $text', () async {
      chat.send(text);
      await settle();
      await pumpEventQueue();
      expect(chat.briefingProposalId, isNull);
      expect(entries().last.card, isNull);
      expect(entries().last.text, contains(text.contains('没有') ? '按条件' : '冲突'));
    });
  }

  test('早报审核的提醒进入待办补问，改播报时间进入简报提议', () async {
    chat.send('早报审核这件事明天提醒我');
    await settle();
    expect(entries().last.text, contains('早报审核'));
    expect(entries().last.text, contains('明天几点'));
    expect(chat.briefingProposalId, isNull);
    chat.send('早报改为 08:15');
    await settle();
    await pumpEventQueue();
    expect(chat.briefingProposalId, isNotNull);
    expect(entries().last.card!.fields.single.value, contains('08:15'));
    expect(await c.read(toolServicesProvider).todo.list(), isEmpty);
  });

  test('仅本机查询已过期物品，继续只列最后一件且不调用模型', () async {
    final expiry = c.read(toolServicesProvider).expiry;
    for (var i = 1; i <= 51; i++) {
      await expiry.add(
        ExpiryRecord(
          id: 'e${i.toString().padLeft(2, '0')}',
          name: '食品$i',
          categoryId: 'c_food',
          categoryName: '食品',
          directExpiryDate: '2020-01-01',
        ),
      );
    }
    chat.send('有哪些已过期的物品');
    await settle();
    expect(entries().last.card!.rows, hasLength(50));
    chat.send('继续');
    await settle();
    expect(entries().last.card!.rows.single.payload['id'], 'e51');
    expect(entries().last.card!.pageHint, isNull);
    expect(remote.requests, isEmpty);
    expect(device.prompts, isEmpty);
  });

  Future<void> enableBge() async {
    device.hasBge = true;
    c.invalidate(activeModelsProvider);
    await c.read(activeModelsProvider.future);
  }

  test('CC-0158 50 条授权记录跨轮次复用，退后台清除，撤权后不再召回', () async {
    await enableBge();
    final store = c.read(storageSessionProvider).service.personalMemoryStore;
    final records = [
      for (var i = 0; i < 50; i++)
        await store.save(title: '地点$i', content: '公园编号$i', enabled: true),
    ];
    chat.send('查记忆远足');
    await settle();
    expect(device.embeddings, 51);
    chat.send('查记忆野餐');
    await settle();
    expect(device.embeddings, 52);
    chat.briefingForeground = false;
    chat.briefingForeground = true;
    chat.send('查记忆户外');
    await settle();
    expect(device.embeddings, 103);
    final shown = records.firstWhere(
      (m) => entries().last.text.contains('${m.title} ·'),
    );
    await store.setEnabled(shown, false);
    chat.send('查记忆远足');
    await settle();
    expect(entries().last.text, isNot(contains('${shown.title} ·')));
    expect(remote.requests, isEmpty);
  });

  test('CC-0160 语义故障披露关键词回退且保留匹配结果', () async {
    await enableBge();
    final store = c.read(storageSessionProvider).service.personalMemoryStore;
    await store.save(title: '旅行', content: '苏州园林', enabled: true);
    await store.save(title: '餐饮', content: '粥', enabled: true);
    device.broken = true;
    chat.send('查记忆旅行');
    await settle();
    expect(entries().last.text, contains('已按关键词查找'));
    expect(entries().last.text, contains('苏州园林'));
    expect(entries().last.text, isNot(contains('粥')));
    device.broken = false;
    chat.send('查记忆旅行');
    await settle();
    expect(entries().last.text, isNot(contains('已按关键词查找')));
  });

  test('本机记忆二次读取异常不展示首读结果，正常无命中提示不同', () async {
    final store = c.read(storageSessionProvider).service.personalMemoryStore;
    await store.save(title: '旅行', content: '苏州园林', enabled: true);
    raw.remaining = 0;
    chat.send('查记忆旅行');
    await settle();
    expect(entries().last.text, '记忆读取失败，请稍后重试。');
    raw.remaining = 1;
    chat.send('查记忆旅行');
    await settle();
    expect(raw.remaining, 0);
    expect(entries().last.text, contains('无法复核授权'));
    expect(entries().any((entry) => entry.text.contains('苏州园林')), isFalse);
    raw.remaining = null;
    chat.send('查记忆轮滑');
    await settle();
    expect(entries().last.text, contains('没有找到有效且获准的相关记忆'));
    chat.send('查记忆旅行');
    await settle();
    expect(entries().last.text, contains('苏州园林'));
    expect(remote.requests, isEmpty);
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

  test('未分配模型时，不从安装状态或复杂关键词推断目标', () async {
    await mode(_Choice.none);
    chat.send('私密提问');
    chat.send('请深度分析月球形成原因');
    await settle();
    expect(device.prompts, isEmpty);
    expect(remote.requests, isEmpty);
  });

  test('按文字分配处理，指定本机的长文不会被后来的云端对话回放', () async {
    await mode(_Choice.none);
    final pool = c.read(modelPoolProvider.notifier);
    await pool.save(choices(_Choice.local));
    chat.send('请深度分析私密内容');
    await settle();
    expect(device.prompts, hasLength(1));
    expect(remote.requests, isEmpty);
    await pool.save(choices(_Choice.cloud));
    chat.send('你好');
    await settle();
    expect(
      remote.requests.single.messages.map((m) => m.content).join(),
      isNot(contains('私密')),
    );
  });

  test('仅云端没有文字模型时保留快捷规则，普通请求给出配置提示', () async {
    await mode(_Choice.cloud);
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

  test('TinyASR 误听后即使切换模型，缺少项目仍须重说，不能确认或入账', () async {
    final config = choices(_Choice.cloud);
    await c
        .read(modelPoolProvider.notifier)
        .save(
          config.copyWith(
            assignments: {
              ...config.assignments,
              AiCapability.asr: 'local::tinyasr',
            },
          ),
        );
    final transcript = Completer<VoiceSubmissionResult>();
    final submitted = chat.sendVoice(
      VoiceSubmission(
        duration: const Duration(seconds: 2),
        result: transcript.future,
      ),
    );
    await c.read(modelPoolProvider.notifier).save(config);
    transcript.complete(const VoiceSubmissionResult.success('记一笔532块五。'));
    await submitted;
    await settle();
    expect(await ledger.list(), isEmpty);
    expect(remote.requests, isEmpty);
    expect(entries().last.text, contains('532.5 元'));
    expect(entries().last.text, contains('重新说出项目和金额'));
    expect(entries().last.localAnswer?.actions, isEmpty);
  });

  test('TinyASR 与云端文字共用时，混写金额仍须先核对才能入账', () async {
    final config = choices(_Choice.cloud);
    await c
        .read(modelPoolProvider.notifier)
        .save(
          config.copyWith(
            assignments: {
              ...config.assignments,
              AiCapability.asr: 'local::tinyasr',
            },
          ),
        );
    await chat.sendVoice(
      VoiceSubmission(
        duration: const Duration(seconds: 2),
        operationId: 'private-m12345',
        result: Future.value(const VoiceSubmissionResult.success('午饭花了32块五。')),
      ),
    );
    await settle();
    expect(entries().first.id, 'private-m12345');
    expect(modelCalls.value.first.operationId, 'private-m12345');
    expect(await ledger.list(), isEmpty);
    expect(remote.requests, isEmpty);
    expect(entries().last.localAnswer?.actions.keys, contains('确认执行'));
    await chat.chooseLocal(entries().last.id, '确认执行');
    expect((await ledger.list()).single.amountCents, 3250);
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

  for (final selected in _Choice.values) {
    test('定时指令走确认卡，改口后旧卡不可执行，${selected.name}', () async {
      await mode(selected);
      if (selected == _Choice.cloud) {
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

  test('连续两条吃饭语音保留首条回复，只有最后一张卡能保存', () async {
    Future<void> say(String text) async {
      await chat.sendVoice(
        VoiceSubmission(
          duration: const Duration(seconds: 4),
          result: Future.value(VoiceSubmissionResult.success(text)),
        ),
      );
      await settle();
    }

    final todo = c.read(toolServicesProvider).todo;
    await say('提醒我十一点半吃饭');
    final first = entries().last;
    expect(first.text, contains('今天'));
    expect(first.text, contains('11:30 吃饭'));
    expect(first.localAnswer, isNull);
    expect(first.id, startsWith('private-'));
    final old =
        entries()
                .singleWhere((e) => e.card != null)
                .card!
                .actions
                .first
                .payload['confirmationId']
            as String;
    await say('我刚才不是说了吗 提醒我十一点半吃饭 那就是今天的十一点半 今天的早上十一点半');
    expect(entries().singleWhere((e) => e.id == first.id).text, first.text);
    expect(entries().last.text, contains('11:30 吃饭'));
    final card = entries().singleWhere((e) => e.card?.confirm != null).card!;
    expect(await chat.confirmAndRun(old), isFalse);
    expect(await todo.list(), isEmpty);
    final id = card.actions.first.payload['confirmationId'] as String;
    expect(await chat.confirmAndRun(id), isTrue);
    expect(await chat.confirmAndRun(id), isFalse);
    final item = (await todo.list()).single;
    expect(item.title, '吃饭');
    expect(item.dueTime, '11:30');
    expect(item.source.name, 'voice');
    expect(item.reminder?['mode'], 'atDeadline');
    expect(remote.requests, isEmpty);
    expect(device.prompts, isEmpty);
    chat.send('改成中午十二点');
    await settle();
    expect(entries().where((e) => e.card?.confirm != null), isEmpty);
  });

  test('追问后只补日期和时段也能出卡，保留提前量，取消后不沿用', () async {
    chat.send('提醒我十点开会，提前半小时提醒');
    await settle();
    final question = entries().last;
    expect(question.text, contains('开会'));
    chat.send('明天上午');
    await settle();
    expect(entries().any((e) => e.id == question.id), isTrue);
    expect(entries().last.text, contains('10:00 开会'));
    expect(entries().last.text, contains('09:30 提醒'));
    chat.send('改成中午十二点');
    await settle();
    expect(entries().last.text, contains('12:00 开会'));
    expect(entries().last.text, contains('11:30 提醒'));
    expect(entries().where((e) => e.card?.confirm != null), hasLength(1));
    chat.send('取消');
    await settle();
    chat.send('今天的早上十一点半');
    await settle();
    expect(entries().where((e) => e.card?.confirm != null), isEmpty);
    expect(await c.read(toolServicesProvider).todo.list(), isEmpty);
  });

  test('今天的时间已过不顺延，直接说日期可接着修改', () async {
    chat.send('提醒我今天的早上十点半出发');
    await settle();
    expect(entries().last.text, contains('已经过去'));
    expect(entries().where((e) => e.card != null), isEmpty);
    chat.send('就明天');
    await settle();
    expect(entries().last.text, contains('10:30 出发'));
    expect(entries().where((e) => e.card?.confirm != null), hasLength(1));
    expect(await c.read(toolServicesProvider).todo.list(), isEmpty);
  });

  test('换话题后不再接续旧的时间追问', () async {
    chat.send('提醒我十点吃饭');
    await settle();
    final id = entries().last.id;
    chat.send('今天星期几');
    await settle();
    chat.send('今天的早上十一点半');
    await settle();
    expect(entries().any((e) => e.id == id), isTrue);
    expect(entries().where((e) => e.card != null), isEmpty);
  });

  test('时间不明确先追问，非纠正的同名事项不覆盖旧卡', () async {
    chat.send('提醒我十点吃饭');
    await settle();
    expect(entries().last.text, contains('十点'));
    expect(entries().last.text, contains('时段'));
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

  Future<void> say(String text) async {
    final nav = await chat.sendVoice(
      VoiceSubmission(
        duration: const Duration(seconds: 3),
        result: Future.value(VoiceSubmissionResult.success(text)),
      ),
    );
    await settle();
    expect(nav, isNull, reason: text);
  }

  Iterable<ChatEntry> pending() =>
      entries().where((e) => e.card?.confirm != null);
  String pendingId() => pending().single.card!.confirm!.confirmationId;

  const correction = '就是让你设置待办 然后待办设置闹钟 提前十分钟';
  for (final selected in _Choice.values) {
    test('语音纠正待办响铃，只有最后一张卡能执行 $selected', () async {
      await mode(selected);
      await say('下午四点提醒我领取物品');
      final first = pendingId();
      await say(correction);
      final second = pendingId();
      expect(pending().single.card!.confirm!.scope, contains('提前 10 分钟 · 闹钟'));
      expect(entries().last.text, contains('15:50 闹钟响铃'));
      await say('算了，改成五点');
      expect(entries().last.text, contains('17:00 领取物品'));
      expect(entries().last.text, contains('16:50 闹钟响铃'));
      final todo = c.read(toolServicesProvider).todo;
      expect(await chat.confirmAndRun(first), isFalse);
      expect(await chat.confirmAndRun(second), isFalse);
      expect(await todo.list(), isEmpty);
      final id = pendingId();
      expect(await chat.confirmAndRun(id), isTrue);
      expect(await chat.confirmAndRun(id), isFalse);
      final record = (await todo.list()).single;
      expect(record.title, '领取物品');
      expect(record.dueTime, '17:00');
      expect(record.reminder?['channel'], 'alarm');
      expect(record.reminder?['mode'], 'offset');
      expect(record.reminder?['offset'], '10m');
      expect(device.prompts, isEmpty);
      expect(remote.requests, isEmpty);
    });
  }

  test('明确口语更改提醒方式优先作用于当前待办，时间不变', () async {
    await say('明天下午四点提醒我领取物品');
    await say('设置闹钟');
    expect(pending().single.card!.confirm!.scope, contains('截止时 · 闹钟'));
    await say('改成用通知');
    expect(entries().last.text, contains('到点提醒'));
    expect(pending(), hasLength(1));
  });

  test('没有固定动作词时使用已选的本机意图模型，未确认不写入', () async {
    await say('帮我把下周那几条待办理一理');
    expect(device.classifications, 1);
    expect(device.prompts, isEmpty);
    expect(remote.requests, isEmpty);
    expect(await c.read(toolServicesProvider).todo.list(), isEmpty);
  });

  test('连续口语单独补提前量和方式，切回通知仍保留时间', () async {
    await say('下午四点提醒我领取物品');
    await say('提前十分钟');
    await say('用闹钟，别用通知');
    expect(entries().last.text, contains('15:50 闹钟响铃'));
    await say('算了 改成五点');
    expect(entries().last.text, contains('16:50 闹钟响铃'));
    await say('改用通知');
    expect(entries().last.text, contains('16:50 提醒'));
    expect(await chat.confirmAndRun(pendingId()), isTrue);
    final record = (await c.read(toolServicesProvider).todo.list()).single;
    expect(record.reminder?['channel'], isNot('alarm'));
    expect(record.reminder?['offset'], '10m');
  });

  test('只在本机续接上一轮用户语音，忽略助手生成的标题和时间', () async {
    await mode(_Choice.cloud);
    remote.responses[0] = const [TextDelta('下午五点去取快递'), Done()];
    await say('我今天下午四点要领取物品');
    expect(pending(), isEmpty);
    await say(correction);
    expect(entries().last.text, contains('16:00 领取物品'));
    expect(entries().last.text, contains('15:50 闹钟响铃'));
    expect(pending(), hasLength(1));
    expect(remote.requests, hasLength(1));
  });

  test('没有上下文先补事项，再补日期，取消后不能带回旧内容', () async {
    await say(correction);
    expect(pending(), isEmpty);
    expect(entries().last.text, contains('什么'));
    await say('领取物品');
    expect(entries().last.text, contains('几点'));
    await say('今天下午四点');
    expect(entries().last.text, contains('15:50 闹钟响铃'));
    await say('取消');
    await say(correction);
    expect(pending(), isEmpty);
    expect(entries().last.text, isNot(contains('领取物品')));
    await say('明天下午三点看电影');
    expect(entries().last.text, contains('14:50 闹钟响铃'));
  });

  test('系统拒绝响铃时旧提议失效，可以明确改用通知', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      kTodoAlarmChannel,
      (call) async => false,
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(kTodoAlarmChannel, null),
    );
    await say('下午四点提醒我领取物品');
    final old = pendingId();
    await say(correction);
    expect(pending(), isEmpty);
    expect(await chat.confirmAndRun(old), isFalse);
    expect(entries().any((e) => e.card?.summary == '闹钟未保存'), isTrue);
    expect(await c.read(toolServicesProvider).todo.list(), isEmpty);
    await say('用通知');
    expect(entries().last.text, contains('15:50 提醒'));
    expect(pending(), hasLength(1));
  });

  test('日程改待办只保留新的确认，跨日提醒算到前一晚', () async {
    await say('帮我设置日程明天00:05取文件');
    final old = entries().last.id;
    await say(correction);
    expect(entries().last.text, contains('23:55 闹钟响铃'));
    expect(pending(), hasLength(1));
    expect(entries().any((e) => e.id == old && e.localAnswer != null), isFalse);
    expect(await chat.confirmAndRun(pendingId()), isTrue);
    expect(
      (await c.read(toolServicesProvider).todo.list()).single.title,
      '取文件',
    );
  });

  test('只说事项，分三次补时间，今天不被导航截走', () async {
    await say('帮我提醒一下买菜');
    expect(entries().last.text, contains('买菜'));
    expect(entries().last.text, contains('时间'));
    await say('今天');
    await say('下午');
    await say('三点半');
    expect(entries().last.text, contains('15:30 买菜'));
    expect(pending(), hasLength(1));
    expect(chat.send('今天'), isNull);
    await settle();
    expect(pending(), hasLength(1));
    await say('先不用了');
    expect(pending(), isEmpty);
    expect(chat.send('今天'), ChatNavTarget.today);
    expect(device.prompts, isEmpty);
  });

  test('先说时间再补事项，支持改口、提前量和撤销，重复转写不产生两张卡', () async {
    await say('提醒我明天下午三点');
    expect(entries().last.text, contains('什么'));
    await say('接孩子');
    expect(entries().last.text, contains('15:00 接孩子'));
    final old = pendingId();
    await say('不是三点，是四点半');
    expect(entries().last.text, contains('16:30 接孩子'));
    expect(await chat.confirmAndRun(old), isFalse);
    await say('提前十五分钟提醒我');
    expect(entries().last.text, contains('16:15 提醒'));
    await say('改到后天');
    expect(entries().last.text, contains('16:30 接孩子'));
    expect(pending(), hasLength(1));
    await say('不用提醒了');
    expect(pending(), isEmpty);
    expect(await c.read(toolServicesProvider).todo.list(), isEmpty);
    await say('十分钟后提醒我关火');
    await say('十分钟后提醒我关火');
    expect(pending(), hasLength(1));
    expect(entries().last.text, contains('11:14 关火'));
    expect(device.prompts, isEmpty);
  });

  test('无时间的待办直接确认，补时间、改标题后保留日期', () async {
    await say('帮我加个待办明天取快递');
    expect(pending().single.card!.confirm!.question, contains('取快递'));
    await say('下午六点');
    expect(entries().last.text, contains('18:00 取快递'));
    await say('标题改成寄快递');
    expect(await chat.confirmAndRun(pendingId()), isTrue);
    final task = (await c.read(toolServicesProvider).todo.list()).single;
    expect(task.title, '寄快递');
    expect(task.dueTime, '18:00');
    expect(
      task.dueDate,
      morning.add(const Duration(days: 1)).toIso8601String().substring(0, 10),
    );
  });

  test('本地语音记账补金额、改金额、说确认不能直接写入，取消不影响早先提醒', () async {
    await say('提醒我明天上午八点跑步');
    final todo = pendingId();
    await say('帮我记一笔午餐');
    expect(entries().last.text, contains('金额'));
    await say('十二块钱');
    expect(entries().last.text, contains('12.00'));
    final first = entries().last.id;
    await say('改成十五元');
    expect(entries().last.text, contains('15.00'));
    expect(
      entries().any((e) => e.id == first && e.localAnswer == null),
      isTrue,
    );
    await chat.chooseLocal(first, '确认执行');
    await say('确认');
    expect(await ledger.list(), isEmpty);
    expect(entries().last.text, contains('请点击'));
    expect(
      entries().where(
        (e) => e.localAnswer?.actions.containsKey('确认执行') == true,
      ),
      hasLength(1),
    );
    await say('取消');
    expect(pendingId(), todo);
    expect(await ledger.list(), isEmpty);
    await say('午餐花了十二元');
    await say('改成十五元');
    final id = entries().last.id;
    await chat.chooseLocal(id, '确认执行');
    await chat.chooseLocal(id, '确认执行');
    expect((await ledger.list()).single.amountCents, 1500);
    expect(device.prompts, isEmpty);
  });

  test('多笔账单不能把不明金额套给其中一笔，点明确序号可以修改', () async {
    await say('早餐十二元打车二十元');
    await say('改成十五块');
    expect(entries().last.text, contains('哪一笔'));
    expect(entries().last.localAnswer?.actions, isEmpty);
    await say('第二笔改成二十五元');
    expect(entries().last.text, contains('37.00'));
    await chat.chooseLocal(entries().last.id, '确认执行');
    expect(
      (await ledger.list()).map((r) => r.amountCents),
      unorderedEquals([1200, 2500]),
    );
  });

  test('本地起床闹钟支持补时间和改口，只在确认后保存到日程', () async {
    final store = c.read(toolServicesProvider).scheduleCommands!.store;
    await say('帮我定个闹钟');
    expect(entries().last.text, contains('几点'));
    await say('明早七点');
    expect(entries().last.text, contains('CC Helper 闹钟'));
    await say('改到早上八点');
    expect(entries().last.text, contains('08:00'));
    expect((await store.loadState()).events, isEmpty);
    await chat.chooseLocal(entries().last.id, '确认执行');
    final event = (await store.loadState()).events.single;
    expect(event.startTime, '08:00');
    expect(event.reminder!['channel'], 'alarm');
    await say('每天早上七点叫我起床');
    expect(entries().last.text, contains('每天 07:00'));
    await chat.chooseLocal(entries().last.id, '确认执行');
    final saved = (await store.loadState()).events;
    expect(saved, hasLength(2));
    expect(saved.last.repeat, 'daily');
    expect(saved.last.reminder!['channel'], 'alarm');
    expect(remote.requests, isEmpty);
    expect(device.prompts, isEmpty);
  });

  test('日程、笔记和习惯有内容时原地预览，点确认才写入', () async {
    await say('帮我添加一个日程明天下午三点项目评审');
    expect(entries().last.text, contains('15:00'));
    await say('改到下午四点');
    expect(entries().last.text, contains('16:00'));
    await chat.chooseLocal(entries().last.id, '确认执行');
    expect(entries().last.text, contains('1 / 1'));
    await say('帮我记个笔记 牛奶放在冰箱第二层');
    expect(entries().last.text, contains('冰箱第二层'));
    await chat.chooseLocal(entries().last.id, '确认执行');
    expect(entries().last.text, contains('1 / 1'));
    await say('打卡阅读');
    expect(entries().last.localAnswer?.actions, contains('确认执行'));
    await say('算了');
    expect(entries().last.text, contains('取消'));
    expect(device.prompts, isEmpty);
  });

  test('常见只读问法不进生成模型，本月收入和上月支出不混用', () async {
    for (final text in [
      '今天有哪些待办',
      '还有哪些待办没完成',
      '今天有什么日程',
      '今天有哪些习惯要打卡',
      '我最近一次体重是多少',
      '有哪些东西快过期了',
      '这个月收入多少',
      '上个月花了多少钱',
      '查一下最近一笔支出',
    ]) {
      await say(text);
      expect(entries().last.card, isNotNull, reason: text);
      expect(entries().last.card!.confirm, isNull);
    }
    expect(await ledger.list(), isEmpty);
    expect(device.prompts, isEmpty);
    expect(remote.requests, isEmpty);
  });

  test('换话题、问句、否定、混合任务和转述不借用旧草稿建卡', () async {
    for (final text in [
      '提醒我今天下午三点开会吗',
      '别提醒我明天上午九点开会',
      '他说半小时后提醒我起床',
      '如果下雨就提醒我带伞',
      '帮我加个待办买菜然后记一笔午餐十元',
      '提醒我下午三点开会或者四点开会',
      '提醒我明天早上十点开会不用了',
    ]) {
      await say(text);
      expect(pending(), isEmpty, reason: text);
      expect(
        entries().last.localAnswer?.actions,
        isNot(contains('确认执行')),
        reason: text,
      );
    }
    await say('提醒我买菜');
    await say('今天星期几');
    await say('明天下午四点');
    expect(pending(), isEmpty);
    expect(await ledger.list(), isEmpty);
    expect(await c.read(toolServicesProvider).todo.list(), isEmpty);
  });

  test('待办和日程按指定日期查询，短追问延续同类查询', () async {
    await say('帮我加个待办明天取快递');
    expect(await chat.confirmAndRun(pendingId()), isTrue);
    await say('今天有哪些待办');
    expect(entries().last.card!.rows, isEmpty);
    await say('明天呢');
    expect(entries().last.card!.rows.single.title, '取快递');
    await say('那后天呢');
    expect(entries().last.card!.rows, isEmpty);
    await say('帮我添加一个日程后天下午三点项目评审');
    await say('改到下午四点');
    await chat.chooseLocal(entries().last.id, '确认执行');
    await say('明天有什么安排');
    expect(entries().last.card!.rows, isEmpty);
    await say('后天呢');
    final row = entries().last.card!.rows.single;
    expect(row.title, '项目评审');
    expect(row.tag, contains('16:00'));
    await say('今天');
    expect(entries().last.card!.rows, isEmpty);
    expect(device.prompts, isEmpty);
  });

  test('收支查询切换月份和方向，统计月份以询问为准', () async {
    await say('这个月收入多少');
    final month = entries().last.card!.summary;
    expect(entries().last.card!.disclosures.single.text, contains('收入趋势'));
    await say('上个月呢');
    final last = entries().last.card!.summary;
    expect(last, isNot(month));
    expect(entries().last.card!.disclosures.single.text, contains('收入趋势'));
    await say('那支出呢');
    expect(entries().last.card!.summary, last);
    expect(entries().last.card!.disclosures.single.text, contains('支出趋势'));
    expect(device.prompts, isEmpty);
  });

  test('日期、时段放在前面也要记住，连续补充不重问事项', () async {
    await say('明早提醒我领快递');
    expect(entries().last.text, contains('领快递'));
    expect(entries().last.text, contains('几点'));
    await say('七点半');
    expect(entries().last.text, contains('07:30 领快递'));
    expect(entries().last.text, contains('明天'));
    await say('取消');
    await say('后天帮我提醒一下交材料');
    await say('上午');
    await say('十点');
    expect(entries().last.text, contains('10:00 交材料'));
    expect(
      entries().last.text,
      contains(
        morning.add(const Duration(days: 2)).toIso8601String().substring(0, 10),
      ),
    );
    expect(device.prompts, isEmpty);
  });

  test('改口只替换说错的事项，重复、时间和日期都留下', () async {
    await say('每天早上七点提醒我背单词');
    expect(entries().last.text, contains('每天重复'));
    expect(pending().single.card!.confirm!.scope, contains('每天重复'));
    final first = pendingId();
    await say('不是背单词，是读课文');
    await say('改成八点半');
    expect(await chat.confirmAndRun(first), isFalse);
    expect(await chat.confirmAndRun(pendingId()), isTrue);
    final saved = (await c.read(toolServicesProvider).todo.list()).single;
    expect(saved.repeat, 'daily');
    expect(saved.title, '读课文');
    expect(saved.dueTime, '08:30');
    expect(
      saved.dueDate,
      morning.add(const Duration(days: 1)).toIso8601String().substring(0, 10),
    );
    await say('改成上午九点');
    expect(pending(), isEmpty);
  });

  test('相对时长只在改变时刻时重算，标题改口不推迟截止时间', () async {
    await say('十分钟后提醒我观火');
    clock = morning.add(const Duration(minutes: 2));
    await say('不是观火，是关火');
    expect(entries().last.text, contains('11:14 关火'));
    await say('改成十五分钟后');
    expect(entries().last.text, contains('11:21 关火'));
    expect(pending(), hasLength(1));
  });

  test('换话题后不取消旧提醒，切换模式或页面使金额预览失效', () async {
    await say('明早八点提醒我出发');
    final id = pendingId();
    await say('今天星期几');
    await say('取消');
    expect(pendingId(), id);
    await say('午餐十二元');
    final first = entries().last.id;
    await mode(_Choice.cloud);
    await chat.chooseLocal(first, '确认执行');
    expect(await ledger.list(), isEmpty);
    await mode(_Choice.local);
    await say('晚餐二十五元');
    final next = entries().last.id;
    expect(chat.send('打开设置'), isNotNull);
    await chat.chooseLocal(next, '确认执行');
    expect(await ledger.list(), isEmpty);
    expect(pendingId(), id);
  });

  test('未装对话模型也能问缺少的信息、记账和查询', () async {
    hasLocal = false;
    c.invalidate(activeModelsProvider);
    await c.read(activeModelsProvider.future);
    await say('提醒我买菜');
    await say('明早八点');
    expect(entries().last.text, contains('08:00 买菜'));
    await say('记一笔工资');
    await say('两百元');
    await say('改成三百元');
    await chat.chooseLocal(entries().last.id, '确认执行');
    final record = (await ledger.list()).single;
    expect(record.amountCents, 30000);
    expect(record.direction.name, 'income');
    await say('明天有哪些待办');
    expect(entries().last.card!.confirm, isNull);
    expect(device.prompts, isEmpty);
    expect(remote.requests, isEmpty);
  });

  test('只说时间后换成别的话题不把问题当成事项，习惯问句和转述不打卡', () async {
    for (final words in [
      '今天天气怎么样',
      '谢谢',
      '你是谁',
      '我想听故事',
      '如何打卡',
      '他让我跑步打卡',
      '明天打卡阅读',
      '阅读打卡了吗',
    ]) {
      await say('提醒我明天下午三点');
      await say(words);
      expect(pending(), isEmpty, reason: words);
      expect(
        entries().last.localAnswer?.actions,
        isNot(contains('确认执行')),
        reason: words,
      );
    }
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
    await mode(_Choice.cloud);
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

  test('明确拒绝外发优先于已选云端，后续历史也不携带这句', () async {
    await mode(_Choice.cloud);
    for (final text in ['请不要用云端', '不要上传我的资料', '只在本机处理', '别联网']) {
      chat.send(text);
      await settle();
      expect(entries().last.text, contains('没有发送'));
    }
    expect(remote.requests, isEmpty);
    chat.send('写一首诗');
    await settle();
    expect(
      remote.requests.single.messages
          .where((m) => m.role == 'user')
          .single
          .content,
      '写一首诗',
    );
    expect(device.prompts, isEmpty);
  });

  test('只选择 BGE 且未装 VL 时可以检索，未分配时只用关键词', () async {
    device.hasBge = true;
    hasLocal = false;
    c.invalidate(activeModelsProvider);
    await c.read(activeModelsProvider.future);
    await c
        .read(modelPoolProvider.notifier)
        .save(
          const ModelPoolConfig(
            assignments: {AiCapability.semantic: 'local::bge'},
          ),
        );
    await say('查找记忆：旅行');
    expect(entries().last.text, contains('没有找到'));
    expect(entries().last.text, isNot(contains('关键词')));
    await mode(_Choice.none);
    await say('查找记忆：旅行');
    expect(entries().last.text, contains('关键词'));
    expect(device.prompts, isEmpty);
    expect(remote.requests, isEmpty);
  });
}
