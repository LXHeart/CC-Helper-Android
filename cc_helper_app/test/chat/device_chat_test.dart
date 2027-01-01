import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cc_helper_app/agent/cards.dart' show ToolStatus;
import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/commands/scheduled_task_commands.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart'
    show ExpiryRecord, WeightEntry, WeightProfile, SleepEntry;
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/l1_kit_service.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/nav_intent.dart';
import 'package:cc_helper_app/chat/voice_input.dart';
import 'package:cc_helper_app/chat/voice_polish_providers.dart';
import 'package:cc_helper_app/chat/voice_submission.dart';
import 'package:cc_helper_app/core_logic/scheduled_task/next_scheduled_run.dart';
import 'package:cc_helper_app/core_logic/sleep/device_timing.dart';
import 'package:cc_helper_app/local_agent/retrieval.dart';
import 'package:cc_helper_app/local_agent/routing.dart';
import 'package:cc_helper_app/local_agent/runtime.dart';
import 'package:cc_helper_app/notify/reminder_planner.dart'
    show FixedOffsetZone, ReminderGlobalSettings;
import 'package:cc_helper_app/notify/review_runtime.dart';
import 'package:cc_helper_app/notify/scheduled_task_engine.dart';
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart'
    show kTodoAlarmChannel;
import 'package:cc_helper_app/settings/model_calls.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;

import '../notify/notify_fakes.dart';
import '../support/fake_raw_store.dart';
import '../support/mocks.dart';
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
    final response = result;
    await gate?.future;
    onText('回复');
    return response;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var hasLocal = true;
  final today = DateTime.now();
  final morning = DateTime(today.year, today.month, today.day, 11, 4);
  late DateTime clock;
  late _Device device;
  late ScheduledTaskCommands tasks;
  late FakeNotifyGateway taskGateway;
  late DateTime taskNow;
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
    taskGateway = FakeNotifyGateway();
    taskNow = DateTime.utc(2027, 1, 1, 8);
    final taskStore = session.service.scheduledTaskStore;
    tasks = ScheduledTaskCommands(
      taskStore,
      zone: const FixedOffsetTaskZone(offsetMinutes: 0),
      nowMs: () => taskNow.millisecondsSinceEpoch,
      engine: ScheduledTaskEngine(
        ScheduledTaskEngineDeps(
          store: taskStore,
          gateway: taskGateway,
          settings: () => const ReminderGlobalSettings(dndEnabled: false),
          zone: const FixedOffsetZone(offsetMinutes: 0),
          nowMs: () => taskNow.millisecondsSinceEpoch,
          scheduleCommands: services.scheduleCommands,
          todoCommands: services.todoCommands,
        ),
      ),
    );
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
            ledgerBudgetCommands: services.ledgerBudgetCommands,
            expiry: InMemoryExpiryRepository(),
            todo: InMemoryTodoRepository(),
            weight: InMemoryWeightRepository(),
            sleep: InMemorySleepRepository(),
            scheduledTaskCommands: tasks,
            kit: const L1KitService(),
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

  test('语音设置起床待办直接预览提前响铃，确认后只保存一条', () async {
    clock = DateTime(today.year, today.month, today.day, 8, 23);
    await say('帮我设置待办：早上十点起床，提前十分钟用闹钟提醒我。');
    expect(device.classifications, 0);
    expect(remote.requests, isEmpty);
    expect(pending().single.card!.confirm!.scope, contains('提前 10 分钟 · 闹钟'));
    expect(entries().last.text, contains('10:00 起床'));
    expect(entries().last.text, contains('09:50 闹钟响铃'));
    final todo = c.read(toolServicesProvider).todo;
    expect(await todo.list(), isEmpty);
    final id = pendingId();
    expect(await chat.confirmAndRun(id), isTrue);
    expect(await chat.confirmAndRun(id), isFalse);
    final saved = (await todo.list()).single;
    expect(saved.title, '起床');
    expect(saved.dueDate, clock.toIso8601String().substring(0, 10));
    expect(saved.dueTime, '10:00');
    expect(saved.reminder?['channel'], 'alarm');
    expect(saved.reminder?['mode'], 'offset');
    expect(saved.reminder?['offset'], '10m');
  });

  const wake = '帮我设置待办：早上十点起床，提前十分钟用闹钟提醒我。';
  const proposal =
      '{"kind":"propose","action":"todo.add","fields":{"title":"起床","dueTime":"10:00","reminderMode":"offset","reminderOffset":"10m","reminderChannel":"alarm"}}';
  const shift = '{"kind":"patch","changes":{"shiftDueMinutes":30}}';
  Future<void> enable({bool local = true, bool tools = false}) async {
    clock = DateTime(today.year, today.month, today.day, 8, 23);
    if (tools) {
      await c
          .read(modelPoolProvider.notifier)
          .save(
            ModelPoolConfig(
              providers: [legacyProvider],
              assignments: {
                AiCapability.tools: 'legacy::${legacyProvider.models.first.id}',
              },
            ),
          );
    } else {
      await configure(AiCapability.intent, local: local);
    }
    final settings = c.read(modelPoolProvider);
    expect(settings.aiReminders, isFalse);
    expect(
      await c
          .read(modelPoolProvider.notifier)
          .save(settings.withAiReminders(true)),
      isTrue,
    );
    expect(c.read(modelPoolProvider).aiReminders, isTrue);
    device.result = proposal;
    remote.responses[0] = const [TextDelta(proposal), Done()];
  }

  const eat = '帮我设置代办 提醒我半个小时以后吃饭 提前十分钟是闹钟提醒我';
  const simple = '提醒我半小时以后吃饭';
  for (final (name, words, fields) in [
    ('待办理解关闭仍能处理口述代办', eat, ''),
    ('保留模型原话半个小时', eat, '{"待办":"吃饭","倒计时":"半个小时","提前":"十分钟","方式":"闹钟"}'),
    ('兼容半小时', eat, '{"待办":"吃饭","倒计时":"半小时","提前":"十分钟","方式":"闹钟"}'),
    ('本机按松手时间计算', simple, ''),
    ('模型标注到点', simple, '{"待办":"吃饭","倒计时":"半小时","提醒设置":"到点"}'),
    ('明确提醒不能套用普通待办默认值', simple, '{"待办":"吃饭","倒计时":"半小时"}'),
    ('本机按提前量响铃', wake, ''),
    ('改口不重复润色', wake, proposal),
    ('本机半个小时', '提醒我半个小时以后吃饭', ''),
  ]) {
    test('语音全流程 · $name', () async {
      if (fields.isNotEmpty) {
        await enable();
        device.result = fields;
      } else {
        await configure(AiCapability.intent, local: true);
      }
      clock = DateTime(
        today.year,
        today.month,
        today.day,
        words == wake ? 8 : 12,
        words == wake ? 23 : 30,
        55,
      );
      final polish = FakeVoicePolisher(error: TimeoutException('synthetic'));
      final recorder = FakeVoiceRecorder();
      late Future<ChatNavTarget?> delivered;
      var source = words;
      final controller = VoiceInputController(
        recorder: recorder,
        asrClient: FakeAsrClient(),
        routing: () => (
          pool: c.read(modelPoolProvider),
          asr: false,
          missingAsr: false,
          polish: true,
          captions: true,
          localPolish: false,
        ),
        polisher: polish,
        localRecognition: (_) async {
          clock = clock.add(const Duration(seconds: 10));
          return source;
        },
      );
      addTearDown(controller.dispose);
      controller.onSubmitted = (submission) {
        delivered = chat.sendVoice(submission);
      };
      Future<void> speak() async {
        await controller.press();
        recorder.emitTranscript?.call('临时字幕');
        await controller.release();
        expect(await delivered, isNull);
        await settle();
      }

      await speak();
      final edit = fields == proposal;
      if (edit) {
        final old = pendingId();
        source = '往后推迟半小时';
        device.result = shift;
        await speak();
        expect(await chat.confirmAndRun(old), isFalse);
      }
      final todo = c.read(toolServicesProvider).todo;
      expect(await todo.list(), isEmpty);
      expect(remote.requests, isEmpty);
      expect(polish.callCount, 0);
      expect(device.classifications, 0);
      expect(
        device.prompts.length,
        fields.isEmpty
            ? 0
            : edit
            ? 2
            : 1,
      );
      final user = entries().lastWhere((e) => e.role == ChatRole.user);
      final timing = modelCalls.timing(user.id)!;
      expect(timing.summary, contains('松手到待确认'));
      expect(timing.summary, contains('转写后到待确认'));
      expect(timing[TurnStage.saved], isNull);
      final scope = pending().single.card!.confirm!.scope;
      final due = words == wake ? (edit ? '10:30' : '10:00') : '13:00';
      final alarm = words == eat || words == wake;
      expect(scope, contains(due));
      expect(
        scope,
        contains(
          words == wake
              ? (edit ? '10:20' : '09:50')
              : alarm
              ? '12:50'
              : '截止时',
        ),
      );
      final id = pendingId();
      expect(await chat.confirmAndRun(id), isTrue);
      expect(await chat.confirmAndRun(id), isFalse);
      final saved = (await todo.list()).single;
      expect(saved.title, words == wake ? '起床' : '吃饭');
      expect(saved.dueTime, due);
      expect(saved.reminder?['mode'], alarm ? 'offset' : 'atDeadline');
      if (alarm) {
        expect(saved.reminder?['channel'], 'alarm');
        expect(saved.reminder?['offset'], '10m');
      }
    });
  }

  test('上一句提取未完成时录入标题，按顺序补齐且不润色', () async {
    await enable();
    final gate = device.gate = Completer<void>();
    device.result = '{"kind":"clarify","action":"todo.add","fields":{"delayMinutes":30,"reminderMode":"atDeadline"},"missing":"title"}';
    final recorder = FakeVoiceRecorder();
    final polish = FakeVoicePolisher(text: '去买苹果');
    var source = '半小时后提醒我';
    final delivered = <Future<ChatNavTarget?>>[];
    final input = VoiceInputController(
      recorder: recorder,
      asrClient: FakeAsrClient(),
      routing: () => (
        pool: c.read(modelPoolProvider),
        asr: false,
        missingAsr: false,
        polish: true,
        captions: false,
        localPolish: false,
      ),
      polisher: polish,
      localRecognition: (_) async => source,
    );
    addTearDown(input.dispose);
    addTearDown(() {
      if (!gate.isCompleted) gate.complete();
    });
    input.onSubmitted = (s) => delivered.add(chat.sendVoice(s));
    await input.press();
    await input.release();
    for (var i = 0; i < 80 && device.prompts.isEmpty; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(device.prompts, hasLength(1));
    final todo = c.read(toolServicesProvider).todo;
    clock = clock.add(const Duration(minutes: 5));
    source = '给兰花浇水';
    await input.press();
    final secondRecording = input.release();
    expect(delivered, hasLength(2));
    await Future<void>.delayed(Duration.zero);
    expect(polish.callCount, 0);
    expect(pending(), isEmpty);
    expect(await todo.list(), isEmpty);
    device.result = '{"kind":"patch","changes":{"title":"给兰花浇水"}}';
    gate.complete();
    await delivered.first;
    expect(entries().any((e) => e.text == '这条待办要记什么？'), isTrue);
    await secondRecording;
    expect(await delivered.last, isNull);
    await settle();
    expect(device.prompts, hasLength(2));
    expect(device.prompts.last, contains(source));
    expect(polish.callCount, 0);
    expect(await todo.list(), isEmpty);
    final id = pendingId();
    expect(await chat.confirmAndRun(id), isTrue);
    expect(await chat.confirmAndRun(id), isFalse);
    final saved = (await todo.list()).single;
    expect(saved.title, source);
    expect(saved.dueTime, '08:53');
    expect(saved.reminder?['mode'], 'atDeadline');
  });

  test('跨午夜的倒计时在次日截止和响铃', () async {
    clock = DateTime(today.year, today.month, today.day, 23, 50);
    await say('半个小时后提醒我吃饭，提前十分钟闹钟');
    final dueDay = clock
        .add(const Duration(days: 1))
        .toIso8601String()
        .substring(0, 10);
    expect(entries().last.text, contains('00:20 吃饭'));
    expect(entries().last.text, contains('$dueDay 00:10 闹钟响铃'));
    final todo = c.read(toolServicesProvider).todo;
    expect(await todo.list(), isEmpty);
    final id = pendingId();
    expect(await chat.confirmAndRun(id), isTrue);
    expect(await chat.confirmAndRun(id), isFalse);
    final saved = (await todo.list()).single;
    expect(saved.dueDate, dueDay);
    expect(saved.dueTime, '00:20');
    expect(saved.reminder?['offset'], '10m');
    expect(saved.reminder?['channel'], 'alarm');
  });

  for (final ai in [false, true]) {
    test('到提醒时间后拒绝确认待办，旧卡不能重用 · AI $ai', () async {
      if (ai) await enable();
      clock = DateTime(today.year, today.month, today.day, 8, 23);
      await say(wake);
      final id = pendingId();
      final todo = c.read(toolServicesProvider).todo;
      expect(await todo.list(), isEmpty);
      clock = DateTime(today.year, today.month, today.day, 9, 50);
      expect(await chat.confirmAndRun(id), isFalse);
      expect(entries().last.text, contains('提醒时间已经过去了'));
      expect(await chat.confirmAndRun(id), isFalse);
      expect(await todo.list(), isEmpty);
    });
  }

  test('本机独立闹钟的预览过期后不能保存到日程', () async {
    clock = DateTime(today.year, today.month, today.day, 8, 23);
    await say('早上十点设个闹钟');
    final card = entries().last.id;
    expect(entries().last.text, contains('CC Helper 闹钟'));
    final store = c.read(toolServicesProvider).scheduleCommands!.store;
    expect((await store.loadState()).events, isEmpty);
    clock = DateTime(today.year, today.month, today.day, 10);
    await chat.chooseLocal(card, '确认执行');
    expect(entries().last.text, contains('时间已经过去了'));
    await chat.chooseLocal(card, '确认执行');
    expect((await store.loadState()).events, isEmpty);
  });

  test('待办理解漏掉提前量时先核对，补齐后按提前量出卡', () async {
    await enable();
    device.result = '{"待办":"吃饭","倒计时":"半个小时","方式":"闹钟"}';
    await say(eat);
    expect(entries().last.text, contains('提前多长时间'));
    expect(pending(), isEmpty);
    device.result = '{"提前":"十分钟"}';
    await say('提前十分钟');
    expect(pending().single.card!.confirm!.scope, contains('08:43'));
    expect(pending().single.card!.confirm!.scope, contains('闹钟'));
    expect(await c.read(toolServicesProvider).todo.list(), isEmpty);
  });

  test('本机无法提取完整的口述新增要求时提示重说，无需分类', () async {
    await say('帮我加个待办，开完会提醒我交表，提前一些');
    expect(entries().last.text, contains('请再说一次事项、截止时间'));
    expect(device.classifications, 0);
    expect(pending(), isEmpty);
    expect(await c.read(toolServicesProvider).todo.list(), isEmpty);
  });

  test('事项拆开且响铃时间不明确时停下核对，不交给分类器猜', () async {
    await configure(AiCapability.intent, local: true);
    await say('饭半小时后吃，帮我记一下，快到前十分钟响铃');
    expect(entries().last.text, contains('还没有保存'));
    expect(device.classifications, 0);
    expect(device.prompts, isEmpty);
    expect(remote.requests, isEmpty);
    expect(pending(), isEmpty);
    expect(await c.read(toolServicesProvider).todo.list(), isEmpty);
  });

  Future<void> enableAction(
    ActionScope scope, {
    bool local = true,
    bool tools = false,
  }) async {
    await enable(local: local, tools: tools);
    final pool = c.read(modelPoolProvider);
    expect(pool.allowsAction(scope), isFalse);
    expect(
      await c.read(modelPoolProvider.notifier).save(pool.withActions({scope})),
      isTrue,
    );
    expect(c.read(modelPoolProvider).aiReminders, isFalse);
  }

  const taxi =
      '{"kind":"propose","action":"ledger.add","fields":{"category":"交通","amount":28,"direction":"out","date":"昨天","note":"打车，微信支付"}}';
  const meeting =
      '{"kind":"propose","action":"schedule.add","fields":{"title":"评审","startDate":"明天","startTime":"14:00","durationMinutes":45,"location":"小会议室","note":"带资料","reminderMode":"offset","reminderOffset":"10m"}}';

  test('口述午饭三十二块五改金额，保留微信备注并只保存一笔', () async {
    await enableAction(ActionScope.ledger);
    device.result = '{"kind":"propose","action":"ledger.add","fields":{"category":"餐饮","amount":32.5,"direction":"out","note":"午饭，微信付的"}}';
    await say('午饭三十二块五，微信付的');
    final old = entries().last.id;
    expect(entries().last.text, contains('32.50'));
    device.result = '{"kind":"patch","changes":{"amount":35.5}}';
    await say('改成三十五块五');
    final latest = entries().last.id;
    expect(entries().last.text, contains('35.50'));
    expect(entries().last.text, contains('微信付的'));
    await chat.chooseLocal(old, '确认执行');
    expect(await ledger.list(), isEmpty);
    await chat.chooseLocal(latest, '确认执行');
    await chat.chooseLocal(latest, '确认执行');
    final bill = (await ledger.list()).single;
    expect(bill.amountCents, 3550);
    expect(bill.note, '午饭，微信付的');
  });

  test('AI 记账语音定稿改口保留日期分类方向和备注，旧卡失效，重复确认只写一笔', () async {
    await enableAction(ActionScope.ledger);
    device.result = taxi;
    await say('昨天打车花了二十八，微信付的');
    final first = entries().last;
    expect(first.text, contains('28.00'));
    device.result = '{"kind":"patch","changes":{"amount":38}}';
    await say('改成三十八');
    final last = entries().last;
    expect(last.text, contains('38.00'));
    expect(last.text, contains('微信支付'));
    expect(device.prompts, hasLength(2));
    expect(remote.requests, isEmpty);
    await chat.chooseLocal(first.id, '确认执行');
    expect(await ledger.list(), isEmpty);
    await chat.chooseLocal(last.id, '确认执行');
    await chat.chooseLocal(last.id, '确认执行');
    final bill = (await ledger.list()).single;
    expect(bill.amountCents, 3800);
    expect(bill.direction.name, 'out');
    expect(bill.categoryName, '交通');
    expect(
      bill.dateKey,
      DateTime(
        today.year,
        today.month,
        today.day - 1,
      ).toIso8601String().substring(0, 10),
    );
    expect(bill.note, contains('微信支付'));
  });

  test('AI 记账云端只收到当前句，补金额后可以取消', () async {
    await enableAction(ActionScope.ledger, local: false);
    remote.responses[0] = const [
      TextDelta(
        '{"kind":"clarify","action":"ledger.add","fields":{"category":"工资","direction":"income"},"missing":"amount"}',
      ),
      Done(),
    ];
    chat.send('记一笔工资');
    await settle();
    expect(entries().last.text, contains('金额'));
    remote.responses[0] = const [
      TextDelta('{"kind":"patch","changes":{"amount":200}}'),
      Done(),
    ];
    await say('两百元');
    expect(remote.requests, hasLength(2));
    expect(remote.requests.last.messages, hasLength(2));
    expect(remote.requests.last.messages.last.content, '两百元');
    expect(remote.requests.last.tools, isEmpty);
    expect(entries().last.text, contains('收入'));
    expect(entries().last.text, contains('200.00'));
    await say('算了');
    expect(await ledger.list(), isEmpty);
    expect(remote.requests, hasLength(2));
  });

  test('AI 日程平移保留时长和地点，确认后读取生效提醒', () async {
    await enableAction(ActionScope.schedule);
    final store = c.read(toolServicesProvider).scheduleCommands!.store;
    device.result = meeting;
    chat.send('给我安排明天的评审会议，提前十分钟提醒');
    await settle();
    final old = entries().last;
    expect(old.text, contains('14:45'));
    device.result = '{"kind":"patch","changes":{"shiftStartMinutes":30}}';
    await say('往后推迟半小时');
    final last = entries().last;
    expect(last.text, contains('15:15'));
    expect(last.text, contains('14:20'));
    await chat.chooseLocal(old.id, '确认执行');
    expect((await store.loadState()).events, isEmpty);
    await chat.chooseLocal(last.id, '确认执行');
    final event = (await store.loadState()).events.single;
    expect(event.startTime, '14:30');
    expect(event.endTime, '15:15');
    expect(event.endDate, event.startDate);
    expect(event.location, '小会议室');
    expect(event.note, '带资料');
    expect(event.reminder?['offset'], '10m');
  });

  for (final change in [true, false]) {
    test('AI 日程同名先选，确认前检查原记录版本 change=$change', () async {
      await enableAction(ActionScope.schedule, local: false);
      final commands = c.read(toolServicesProvider).scheduleCommands!;
      final day = DateTime(
        today.year,
        today.month,
        today.day + 1,
      ).toIso8601String().substring(0, 10);
      for (final room in ['甲', '乙']) {
        await commands.add(
          title: '周会',
          startDate: day,
          startTime: '10:00',
          endDate: day,
          endTime: '11:15',
          location: room,
          note: '内部备注',
        );
      }
      remote.responses[0] = const [
        TextDelta(
          '{"kind":"propose","action":"schedule.update","fields":{"targetTitle":"周会","startDate":"后天","reminderMode":"offset","reminderOffset":"10m"}}',
        ),
        Done(),
      ];
      await say('把周会挪到后天，提前十分钟提醒');
      final list = entries().last.text;
      expect(list, contains('按序号'));
      final chosen = list.split('2. ').last.contains('乙') ? '乙' : '甲';
      final original = (await commands.store.loadState()).events.singleWhere(
        (e) => e.location == chosen,
      );
      await say('第二场');
      expect(entries().last.text, contains('09:50'));
      expect(remote.requests, hasLength(1));
      expect(
        remote.requests.single.messages.last.content,
        isNot(contains('内部备注')),
      );
      final id = entries().last.id;
      if (change) await commands.update(original.id, note: '其他入口修改');
      await chat.chooseLocal(id, '确认执行');
      final events = (await commands.store.loadState()).events;
      expect(events, hasLength(2));
      final saved = events.singleWhere((e) => e.id == original.id);
      expect(saved.note, change ? '其他入口修改' : '内部备注');
      expect(
        saved.startDate,
        change
            ? day
            : DateTime(
                today.year,
                today.month,
                today.day + 2,
              ).toIso8601String().substring(0, 10),
      );
      expect(saved.endDate, saved.startDate);
      expect(saved.endTime, '11:15');
      expect(saved.location, chosen);
      if (!change) expect(saved.reminder?['offset'], '10m');
      expect(events.singleWhere((e) => e.id != original.id).startDate, day);
    });
  }

  test('AI 日程工具模型只提议，不能跨用途或冒充已有日程编号', () async {
    await enableAction(ActionScope.schedule, tools: true);
    for (final body in [
      taxi,
      '{"kind":"propose","action":"schedule.update","fields":{"id":"fake","startTime":"18:00"}}',
      meeting,
    ]) {
      remote.responses[0] = [
        const ToolCallStart(callId: 'a', toolId: 'propose_schedule'),
        ToolCallArgsDelta(callId: 'a', argsDelta: body),
        const ToolCallEnd(callId: 'a'),
        const Done(),
      ];
      await say('安排明天的日程');
      expect(remote.requests.last.tools.single.id, 'propose_schedule');
      expect(entries().last.localAnswer != null, body == meeting);
    }
    await chat.chooseLocal(entries().last.id, '取消');
    expect(
      (await c.read(toolServicesProvider).scheduleCommands!.store.loadState())
          .events,
      isEmpty,
    );
    expect(await ledger.list(), isEmpty);
  });

  test('AI 记账返回无操作时不走旧规则，受限输入零外发', () async {
    await enableAction(ActionScope.ledger, local: false);
    remote.responses[0] = const [TextDelta('{"kind":"none"}'), Done()];
    await say('记一笔午饭20元');
    expect(entries().last.localAnswer, isNull);
    await say('请仅在我的手机上处理，昨天打车花了二十八，微信付的');
    expect(remote.requests, hasLength(1));
    expect(await ledger.list(), isEmpty);
  });
  test('AI 记账工具只接收账目提议，撤销授权使未确认预览失效', () async {
    await enableAction(ActionScope.ledger, tools: true);
    remote.responses[0] = const [
      ToolCallStart(callId: 'bill', toolId: 'propose_ledger'),
      ToolCallArgsDelta(callId: 'bill', argsDelta: taxi),
      ToolCallEnd(callId: 'bill'),
      Done(),
    ];
    await say('昨天打车花了二十八，微信付的');
    expect(remote.requests.single.tools.single.id, 'propose_ledger');
    final preview = entries().last;
    expect(preview.text, contains('28.00'));
    await c
        .read(modelPoolProvider.notifier)
        .save(c.read(modelPoolProvider).withActions({}));
    await chat.chooseLocal(preview.id, '确认执行');
    expect(await ledger.list(), isEmpty);
  });

  test('AI 日程模型没给时刻时追问，确认已过提醒点时不保存', () async {
    await enableAction(ActionScope.schedule);
    device.result = '{"kind":"propose","action":"schedule.add","fields":{"title":"例会","startDate":"今天","reminderMode":"offset","reminderOffset":"10m"}}';
    await say('日程加一场今天的例会，提前十分钟提醒');
    expect(entries().last.text, contains('几点'));
    device.result = '{"kind":"patch","changes":{"startTime":"10:00"}}';
    await say('上午十点');
    expect(entries().last.text, contains('09:50'));
    clock = DateTime(today.year, today.month, today.day, 9, 55);
    await chat.chooseLocal(entries().last.id, '确认执行');
    expect(entries().last.text, contains('过去'));
    expect(
      (await c.read(toolServicesProvider).scheduleCommands!.store.loadState())
          .events,
      isEmpty,
    );
  });

  test('AI 记账改口断网时冻结旧预览，重试沿用原草稿', () async {
    await enableAction(ActionScope.ledger, local: false);
    remote.responses[0] = const [TextDelta(taxi), Done()];
    await say('昨天打车花了二十八，微信付的');
    final first = entries().last.id;
    remote.responses[0] = const [Fail(LlmError.network)];
    await say('改成三十八');
    expect(entries().last.text, contains('暂停原卡'));
    await chat.chooseLocal(first, '确认执行');
    expect(await ledger.list(), isEmpty);
    remote.responses[0] = const [
      TextDelta('{"kind":"patch","changes":{"amount":38}}'),
      Done(),
    ];
    await say('改成三十八');
    expect(entries().last.text, contains('微信支付'));
    await chat.chooseLocal(entries().last.id, '确认执行');
    expect((await ledger.list()).single.amountCents, 3800);
    expect(remote.requests, hasLength(3));
  });

  const findCharger =
      '{"kind":"propose","action":"notes.query","fields":{"keyword":"充电器"}}';
  const findMilk =
      '{"kind":"propose","action":"expiry.query","fields":{"keyword":"牛奶","status":"即将到期"}}';
  String date(int offset) => DateTime(
    today.year,
    today.month,
    today.day + offset,
  ).toIso8601String().substring(0, 10);
  Future<ExpiryRecord> milk(String name, int offset) => c
      .read(toolServicesProvider)
      .expiry
      .add(
        ExpiryRecord(
          id: '',
          name: name,
          categoryId: 'c_food',
          categoryName: '食品',
          ackAt: date(0),
          directExpiryDate: date(offset),
        ),
      );

  test('AI 笔记云端只看当轮，按原列表给第二条追加，重复确认保留原文与标签', () async {
    await enableAction(ActionScope.notes, local: false);
    final commands = c.read(toolServicesProvider).notesCommands!;
    for (final label in ['家里', '公司']) {
      await commands.add(title: '充电器', body: '私密$label。', tags: ['位置']);
    }
    remote.responses[0] = const [TextDelta(findCharger), Done()];
    chat.send('找充电器');
    await settle();
    final list = entries().last.text;
    expect(list, contains('2. 充电器'));
    final body = list.split('2. ').last.contains('家里') ? '私密家里。' : '私密公司。';
    await commands.add(title: '充电器', body: '私密新记录。');
    remote.responses[0] = const [
      TextDelta(
        '{"kind":"propose","action":"notes.append","fields":{"index":2,"text":"放在抽屉"}}',
      ),
      Done(),
    ];
    await say('第二条补一句放在抽屉');
    final preview = entries().last;
    expect(preview.text, contains(body));
    expect(preview.text, contains('末尾追加'));
    expect(remote.requests, hasLength(2));
    for (final request in remote.requests) {
      expect(request.messages, hasLength(2));
      expect(
        request.messages.map((m) => m.content).join(),
        isNot(contains('私密')),
      );
    }
    expect(remote.requests.last.messages.last.content, '第二条补一句放在抽屉');
    await chat.chooseLocal(preview.id, '确认执行');
    await chat.chooseLocal(preview.id, '确认执行');
    final notes = (await commands.store.loadState()).notes;
    expect(notes, hasLength(3));
    expect(notes.singleWhere((n) => n.body.contains('抽屉')).body, '$body放在抽屉');
    expect(notes.singleWhere((n) => n.body.contains('抽屉')).tags, ['位置']);
    expect(remote.requests, hasLength(2));
  });

  test('AI 笔记本机澄清后保存多行，接着只改标题，结束接续保留记录', () async {
    await enableAction(ActionScope.notes);
    final commands = c.read(toolServicesProvider).notesCommands!;
    device.result = '{"kind":"clarify","action":"notes.add","fields":{"tags":["清单"]},"missing":"body"}';
    await say('新建一条笔记');
    expect(entries().last.text, contains('正文'));
    device.result = r'{"kind":"patch","changes":{"body":"苹果\n香蕉"}}';
    await say('苹果和香蕉');
    expect(entries().last.text, contains('苹果\n香蕉'));
    await chat.chooseLocal(entries().last.id, '确认执行');
    expect((await commands.store.loadState()).notes.single.tags, ['清单']);
    device.result = '{"kind":"patch","changes":{"title":"水果"}}';
    await say('标题改为水果');
    expect(entries().last.text, contains('修改笔记'));
    await chat.chooseLocal(entries().last.id, '确认执行');
    final note = (await commands.store.loadState()).notes.single;
    expect(note.title, '水果');
    expect(note.body, '苹果\n香蕉');
    expect(note.tags, ['清单']);
    await say('算了');
    expect(entries().last.text, contains('保留'));
    expect(remote.requests, isEmpty);
  });

  test('AI 笔记查询补答仍为查找，确认前外部修改不能被覆盖', () async {
    await enableAction(ActionScope.notes);
    final commands = c.read(toolServicesProvider).notesCommands!;
    await commands.add(title: '充电器', body: '原文');
    final before = (await commands.store.loadState()).notes.single;
    device.result = '{"kind":"clarify","action":"notes.query","fields":{},"missing":"keyword"}';
    await say('找笔记');
    expect(entries().last.text, contains('关键词'));
    device.result = '{"kind":"patch","changes":{"keyword":"充电器"}}';
    await say('充电器');
    expect(entries().last.text, contains('已找到'));
    device.result = '{"kind":"patch","changes":{"body":"新正文"}}';
    await say('正文改为新正文');
    expect(entries().last.text, contains('替换整篇正文'));
    await commands.append(before.id, text: '外部修改');
    await chat.chooseLocal(entries().last.id, '确认执行');
    expect(entries().last.text, contains('变更'));
    await commands.append(before.id, text: '不该写入', expected: before);
    await commands.update(before.id, body: '不该覆盖', expected: before);
    expect((await commands.store.loadState()).notes.single.body, '原文外部修改');
  });

  test('AI 笔记只允许提议，拒绝编号、跨用途、重复标签和无操作，撤权后不能写入', () async {
    await enableAction(ActionScope.notes, tools: true);
    const valid =
        '{"kind":"propose","action":"notes.add","fields":{"body":"测试"}}';
    for (final proposal in [
      '{"kind":"none"}',
      taxi,
      '{"kind":"propose","action":"notes.update","fields":{"id":"fake","body":"覆盖"}}',
      '{"kind":"propose","action":"notes.add","fields":{"body":"测试","tags":["重复","重复"]}}',
      valid,
    ]) {
      remote.responses[0] = [
        const ToolCallStart(callId: 'n', toolId: 'propose_notes'),
        ToolCallArgsDelta(callId: 'n', argsDelta: proposal),
        const ToolCallEnd(callId: 'n'),
        const Done(),
      ];
      await say('帮我记个笔记 测试');
      expect(remote.requests.last.tools.single.id, 'propose_notes');
      expect(
        entries().last.localAnswer != null,
        proposal == valid,
        reason: proposal,
      );
    }
    final id = entries().last.id;
    await c
        .read(modelPoolProvider.notifier)
        .save(c.read(modelPoolProvider).withActions({}));
    await chat.chooseLocal(id, '确认执行');
    expect(
      (await c.read(toolServicesProvider).notesCommands!.store.loadState())
          .notes,
      isEmpty,
    );
    expect(await ledger.list(), isEmpty);
  });

  test('AI 物品临期列表第二盒改到周五，新增物品不改变序号，保存后可继续改名', () async {
    await enableAction(ActionScope.expiry, local: false);
    final repo = c.read(toolServicesProvider).expiry;
    final friday = (DateTime.friday - today.weekday) % 7;
    final offset = friday == 2 ? 3 : 2;
    final a = await milk('牛奶甲', 1);
    final b = await milk('牛奶乙', offset);
    await milk('牛奶丙', 15);
    await milk('酸奶', 1);
    remote.responses[0] = const [TextDelta(findMilk), Done()];
    await say('快到期的牛奶');
    expect(entries().last.text, contains('2. 牛奶乙'));
    expect(entries().last.text, isNot(contains('牛奶丙')));
    expect(entries().last.text, isNot(contains('酸奶')));
    await milk('牛奶丁', 0);
    await say('第十一盒');
    expect(entries().last.text, contains('选择序号'));
    await say('第三盒');
    expect(entries().last.text, contains('选择序号'));
    await say('第二盒');
    expect(entries().last.text, contains('牛奶乙'));
    expect(remote.requests, hasLength(1));
    remote.responses[0] = const [
      TextDelta('{"kind":"patch","changes":{"directExpiryDate":"周五"}}'),
      Done(),
    ];
    await say('改到周五');
    expect(remote.requests.last.messages.last.content, '改到周五');
    expect(
      remote.requests.last.messages.map((m) => m.content).join(),
      isNot(contains('牛奶乙')),
    );
    expect(entries().last.text, contains('实际到期日 ${date(friday)}'));
    expect(entries().last.text, contains('重新计算提醒'));
    await chat.chooseLocal(entries().last.id, '确认执行');
    expect((await repo.find(b.id))!.directExpiryDate, date(friday));
    expect((await repo.find(b.id))!.ackAt, isNull);
    expect((await repo.find(a.id))!.directExpiryDate, date(1));
    remote.responses[0] = const [
      TextDelta('{"kind":"patch","changes":{"name":"鲜奶"}}'),
      Done(),
    ];
    await say('改名为鲜奶');
    await chat.chooseLocal(entries().last.id, '确认执行');
    expect((await repo.find(b.id))!.name, '鲜奶');
    expect(remote.requests, hasLength(3));
  });

  test('AI 物品已删除的候选不能选，预览后改动则拒绝保存', () async {
    await enableAction(ActionScope.expiry);
    final repo = c.read(toolServicesProvider).expiry;
    final a = await milk('牛奶甲', 1);
    final b = await milk('牛奶乙', 2);
    device.result = findMilk;
    await say('快到期的牛奶');
    await repo.remove(b.id);
    await say('第二盒');
    expect(entries().last.text, contains('变更'));
    await say('快到期的牛奶');
    device.result = '{"kind":"patch","changes":{"directExpiryDate":"后天"}}';
    await say('改到后天');
    expect(entries().last.text, contains('修改物品'));
    await repo.update(a.copyWith(name: '已改名'));
    await chat.chooseLocal(entries().last.id, '确认执行');
    expect(entries().last.text, contains('变更'));
    expect((await repo.find(a.id))!.directExpiryDate, date(1));
  });

  test('AI 物品核对分类、未来生产日和期限缺项，三个日期取最早值', () async {
    await enableAction(ActionScope.expiry);
    final repo = c.read(toolServicesProvider).expiry;
    device.result = '{"kind":"propose","action":"expiry.add","fields":{"name":"牛奶","category":"不存在","productionDate":"明天","directExpiryDate":"后天","openDate":"今天","openLifeValue":1,"openLifeUnit":"d"}}';
    await say('新增物品牛奶');
    expect(entries().last.text, contains('已有分类'));
    device.result = '{"kind":"patch","changes":{"category":"食品"}}';
    await say('分类改为食品');
    expect(entries().last.text, contains('生产日期'));
    device.result = '{"kind":"patch","changes":{"productionDate":"今天"}}';
    await say('生产日期今天');
    expect(entries().last.text, contains('保质期是多久'));
    device.result =
        '{"kind":"patch","changes":{"shelfLifeValue":5,"shelfLifeUnit":"d"}}';
    await say('五天');
    expect(entries().last.text, contains('实际到期日 ${date(1)}'));
    expect(await repo.list(), isEmpty);
    await chat.chooseLocal(entries().last.id, '确认执行');
    final item = (await repo.list()).single;
    expect(item.categoryName, '食品');
    expect(item.productionDate, date(0));
    expect(item.shelfLifeValue, 5);
    expect(item.directExpiryDate, date(2));
    expect(item.openLifeValue, 1);
  });

  test('AI 物品修改不借用空生产组的默认单位，补齐后拒绝无效改期', () async {
    await enableAction(ActionScope.expiry);
    final repo = c.read(toolServicesProvider).expiry;
    final item = await milk('牛奶', 6);
    await repo.update(item.copyWith(shelfLifeUnit: 'm'));
    device.result = findMilk;
    await say('快到期的牛奶');
    device.result =
        '{"kind":"patch","changes":{"productionDate":"今天","shelfLifeValue":2}}';
    await say('生产日期是今天，保质期二');
    expect(entries().last.text, contains('年、月还是天'));
    device.result = '{"kind":"patch","changes":{"shelfLifeUnit":"d"}}';
    await say('天');
    final preview = entries().last;
    expect(preview.text, contains('实际到期日 ${date(2)}'));
    device.result =
        '{"kind":"patch","changes":{"directExpiryDate":"${date(5)}"}}';
    await say('改到${date(5)}');
    expect(entries().last.text, contains('期限更早'));
    await chat.chooseLocal(preview.id, '确认执行');
    expect((await repo.find(item.id))!.productionDate, isNull);
  });

  test('AI 笔记模型序号越界不执行，重新查询后可改口和取消', () async {
    await enableAction(ActionScope.notes);
    final commands = c.read(toolServicesProvider).notesCommands!;
    await commands.add(title: '充电器甲', body: '甲');
    await commands.add(title: '充电器乙', body: '乙');
    device.result = findCharger;
    await say('找充电器');
    device.result = '{"kind":"patch","changes":{"index":3,"text":"抽屉"}}';
    await say('第三条补一句抽屉');
    expect(entries().last.text, contains('序号不在'));
    device.result = findCharger;
    await say('找充电器');
    device.result = r'{"kind":"patch","changes":{"index":1,"text":"\n抽屉"}}';
    await say('第一条补一句抽屉');
    final first = entries().last;
    expect(first.text, contains('\n抽屉'));
    device.result = '{"kind":"patch","changes":{"text":"书架"}}';
    await say('改成书架');
    expect(entries().last.text, contains('末尾追加 · 书架'));
    await say('算了');
    await chat.chooseLocal(first.id, '确认执行');
    expect((await commands.store.loadState()).notes.map((n) => n.body), [
      '甲',
      '乙',
    ]);
  });

  test('AI 物品只接收对应工具，取消和仅本机模式不新增记录', () async {
    await enableAction(ActionScope.expiry, tools: true);
    remote.responses[0] = const [
      ToolCallStart(callId: 'e', toolId: 'propose_expiry'),
      ToolCallArgsDelta(
        callId: 'e',
        argsDelta: '{"kind":"propose","action":"expiry.add","fields":{"name":"面包","directExpiryDate":"昨天"}}',
      ),
      ToolCallEnd(callId: 'e'),
      Done(),
    ];
    await say('新增物品面包，昨天到期');
    expect(entries().last.text, contains('已过期'));
    expect(remote.requests.single.tools.single.id, 'propose_expiry');
    await chat.chooseLocal(entries().last.id, '取消');
    await say('请仅在我的手机上处理，新增物品面包，昨天到期');
    expect(remote.requests, hasLength(1));
    expect(await c.read(toolServicesProvider).expiry.list(), isEmpty);
  });

  const drink =
      '{"kind":"propose","action":"habit.water_log","fields":{"ml":300}}';
  const removeMax =
      '{"kind":"propose","action":"weight.delete","fields":{"period":"lastMonth","rank":"highest"}}';
  const latestBedtime =
      '{"kind":"propose","action":"sleep.query","fields":{"period":"lastWeek","mode":"latestBedtime"}}';
  const durationQuery =
      '{"kind":"propose","action":"sleep.query","fields":{"mode":"duration"}}';
  String previous(int day) => DateTime(
    today.year,
    today.month - 1,
    day,
  ).toIso8601String().substring(0, 10);
  Future<WeightEntry> weigh(int day, int grams) => c
      .read(toolServicesProvider)
      .weight
      .add(
        WeightEntry(
          id: '',
          dateKey: previous(day),
          grams: grams,
          note: '本机备注$day',
        ),
      );
  Future<void> confirmPreview() async {
    final preview = entries().last;
    expect(preview.localAnswer, isNotNull, reason: preview.text);
    await chat.chooseLocal(preview.id, '确认执行');
  }

  test('AI 习惯每周三次暂停，明确选择每日后才可确认', () async {
    await enableAction(ActionScope.habit);
    final store = c.read(toolServicesProvider).habitsCommands!.store;
    device.result = '{"kind":"propose","action":"habit.add","fields":{"name":"运动","frequency":"weekly"}}';
    await say('给我设置一个每周运动三次的习惯');
    expect(entries().last.text, contains('只支持每日'));
    expect(entries().last.localAnswer, isNull);
    expect((await store.loadState()).habits, isEmpty);
    device.result = '{"kind":"patch","changes":{"frequency":"daily"}}';
    await say('那就改成每天');
    expect(entries().last.text, contains('每日习惯 · 运动'));
    await confirmPreview();
    expect((await store.loadState()).habits.single.name, '运动');
    expect(device.prompts, hasLength(2));
    expect(remote.requests, isEmpty);
  });

  test('AI 习惯饮水确认前替换，保存后改口不重复累计，云端仅收到当轮', () async {
    await enableAction(ActionScope.habit, local: false);
    final store = c.read(toolServicesProvider).habitsCommands!.store;
    remote.responses[0] = const [TextDelta(drink), Done()];
    chat.send('今天喝水 300 毫升');
    await settle();
    final old = entries().last;
    expect(old.text, contains('300 毫升'));
    remote.responses[0] = const [
      TextDelta('{"kind":"patch","changes":{"ml":200}}'),
      Done(),
    ];
    await say('改为 200');
    expect(entries().last.text, contains('200 毫升'));
    expect(remote.requests.last.messages, hasLength(2));
    expect(remote.requests.last.messages.last.content, '改为 200');
    await chat.chooseLocal(old.id, '确认执行');
    expect((await store.loadState()).habits, isEmpty);
    final preview = entries().last;
    await confirmPreview();
    await chat.chooseLocal(preview.id, '确认执行');
    expect((await store.loadState()).checkins.single.amount, 200);
    await say('改为两百');
    expect(entries().last.text, contains('未再次增加'));
    expect(entries().last.localAnswer, isNull);
    expect((await store.loadState()).checkins.single.amount, 200);
    expect(remote.requests, hasLength(3));
  });

  test('AI 习惯拒绝补记、超量和双单位，改杯数不保留毫升，运动按次数累计', () async {
    await enableAction(ActionScope.habit);
    final store = c.read(toolServicesProvider).habitsCommands!.store;
    for (final fields in [
      '"ml":5001',
      '"ml":100,"date":"昨天"',
      '"ml":200,"cups":1',
    ]) {
      device.result =
          '{"kind":"propose","action":"habit.water_log","fields":{$fields}}';
      await say('记一下喝水');
      expect(entries().last.localAnswer, isNull);
    }
    expect((await store.loadState()).habits, isEmpty);
    device.result = drink;
    await say('今天喝水三百毫升');
    device.result = '{"kind":"patch","changes":{"cups":2}}';
    await say('改成两杯');
    expect(entries().last.text, contains('500 毫升'));
    await confirmPreview();
    device.result = '{"kind":"propose","action":"habit.exercise_log","fields":{"minutes":40,"count":2}}';
    await say('今天运动两次共四十分钟');
    await confirmPreview();
    final rows = (await store.loadState()).checkins;
    expect(rows.map((r) => r.amount), containsAll([500, 40]));
    expect(rows.last.count, 2);
  });

  test('AI 习惯相似名称需选择，重命名使原打卡预览失效', () async {
    await enableAction(ActionScope.habit);
    final cmd = c.read(toolServicesProvider).habitsCommands!;
    await cmd.create(name: '读书');
    await cmd.create(name: '读报');
    final habit = (await cmd.store.loadState()).habits.last;
    device.result =
        '{"kind":"propose","action":"habit.check_in","fields":{"name":"读"}}';
    await say('打卡阅读');
    expect(entries().last.text, contains('2. 读报'));
    await say('第二个');
    expect(entries().last.text, contains('今天打卡 · 读报'));
    await cmd.rename(habit.id, name: '朗诵');
    await confirmPreview();
    expect(entries().last.text, contains('变更'));
    expect((await cmd.store.loadState()).checkins, isEmpty);
    device.result =
        '{"kind":"propose","action":"habit.query","fields":{"keyword":"朗诵"}}';
    await say('查询朗诵习惯');
    expect(entries().last.text, contains('今天未打卡'));
    device.result = '{"kind":"propose","action":"habit.check_in","fields":{}}';
    await say('打卡');
    await confirmPreview();
    expect((await cmd.store.loadState()).checkins.single.habitId, habit.id);
  });

  test('AI 体重上月最高值并列按序号选定，只凭原确认卡删除一次', () async {
    await enableAction(ActionScope.weight, local: false);
    final repo = c.read(toolServicesProvider).weight;
    final a = await weigh(1, 67000);
    final b = await weigh(2, 67000);
    await weigh(3, 61000);
    await repo.add(WeightEntry(id: 't', dateKey: date(0), grams: 80000));
    remote.responses[0] = const [TextDelta(removeMax), Done()];
    await say('删上月最高那条');
    expect(entries().last.text, contains('2. ${previous(1)}'));
    expect(pending(), isEmpty);
    await say('第二条');
    expect(remote.requests, hasLength(1));
    expect(
      remote.requests.single.messages.map((m) => m.content).join(),
      isNot(contains('本机备注')),
    );
    final token = pendingId();
    expect(await repo.list(), hasLength(4));
    expect(await chat.confirmAndRun(token), isTrue);
    expect(await chat.confirmAndRun(token), isFalse);
    expect(await repo.find(a.id), isNull);
    expect(await repo.find(b.id), isNotNull);
    expect(await repo.list(), hasLength(3));
  });

  test('AI 体重无匹配不发确认，出现新并列或授权撤销则原卡不能删除', () async {
    await enableAction(ActionScope.weight);
    final repo = c.read(toolServicesProvider).weight;
    device.result = removeMax;
    await say('删掉上个月最高的体重记录');
    expect(entries().last.text, contains('没有体重记录'));
    expect(pending(), isEmpty);
    await weigh(1, 62000);
    await say('删除上月最高体重');
    final first = pendingId();
    await weigh(2, 62000);
    expect(await chat.confirmAndRun(first), isFalse);
    await say('删除上月最高体重');
    await say('第一条');
    final second = pendingId();
    await c
        .read(modelPoolProvider.notifier)
        .save(c.read(modelPoolProvider).withActions({}));
    expect(await chat.confirmAndRun(second), isFalse);
    expect(await repo.list(), hasLength(2));
  });

  test('AI 体重补答和改口保留默认单位与日期，保存后查上月最低', () async {
    await enableAction(ActionScope.weight);
    final repo = c.read(toolServicesProvider).weight;
    await repo.saveProfile(const WeightProfile(unit: 'jin'));
    device.result = '{"kind":"clarify","action":"weight.add","fields":{"date":"昨天"},"missing":"value"}';
    await say('记昨天的体重');
    expect(entries().last.text, contains('体重数值'));
    device.result = '{"kind":"patch","changes":{"value":120}}';
    await say('一百二十');
    expect(entries().last.text, contains('斤（按设置）'));
    await repo.saveProfile(const WeightProfile(unit: 'kg'));
    device.result = '{"kind":"patch","changes":{"value":121}}';
    await say('改成一百二十一');
    expect(entries().last.text, contains('60500 克'));
    await confirmPreview();
    final row = (await repo.list()).single;
    expect(row.grams, 60500);
    expect(row.dateKey, date(-1));
    await weigh(4, 55000);
    device.result = '{"kind":"propose","action":"weight.query","fields":{"period":"lastMonth","rank":"lowest"}}';
    await say('查询上月最低体重');
    expect(entries().last.text, contains('55.0 千克'));
  });

  test('AI 体重工具拒绝指定编号、伪造确认、跨用途与非法数值', () async {
    await enableAction(ActionScope.weight, tools: true);
    await weigh(1, 62000);
    for (final value in [
      '{"kind":"propose","action":"weight.delete","fields":{"id":"W1","confirmed":true}}',
      '{"kind":"propose","action":"weight.delete","fields":{}}',
      '{"kind":"propose","action":"weight.add","fields":{"value":600,"unit":"kg"}}',
      '{"kind":"propose","action":"weight.add","fields":{"value":62,"date":"明天"}}',
      drink,
      '{"kind":"none"}',
    ]) {
      remote.responses[0] = [
        const ToolCallStart(callId: 'a', toolId: 'propose_weight'),
        ToolCallArgsDelta(callId: 'a', argsDelta: value),
        const ToolCallEnd(callId: 'a'),
        const Done(),
      ];
      await say('记体重62公斤');
      expect(remote.requests.last.tools.single.id, 'propose_weight');
      expect(entries().last.localAnswer, isNull);
      expect(pending(), isEmpty);
    }
    expect(await c.read(toolServicesProvider).weight.list(), hasLength(1));
  });

  test('AI 睡眠上周最晚入睡按前夜归属，追问原记录时长，修改后失效', () async {
    await enableAction(ActionScope.sleep, local: false);
    final repo = c.read(toolServicesProvider).sleep!;
    final monday = 1 - today.weekday;
    await repo.add(
      SleepEntry(
        id: 'a',
        dateKey: date(monday - 2),
        bedtime: '23:30',
        wakeTime: '07:00',
        minutes: 450,
      ),
    );
    final selected = await repo.add(
      SleepEntry(
        id: 'b',
        dateKey: date(monday),
        bedtime: '01:30',
        wakeTime: '07:00',
        minutes: 330,
        note: '只在本机',
      ),
    );
    remote.responses[0] = const [TextDelta(latestBedtime), Done()];
    await say('上周最晚哪天睡');
    expect(entries().last.text, contains('${date(monday - 1)} 夜'));
    expect(entries().last.text, contains('01:30'));
    remote.responses[0] = const [TextDelta(durationQuery), Done()];
    await say('那天睡了多久');
    expect(entries().last.text, contains('5 小时 30 分钟'));
    expect(remote.requests.last.messages, hasLength(2));
    expect(
      remote.requests.last.messages.map((m) => m.content).join(),
      isNot(contains('01:30')),
    );
    expect(remote.requests.last.messages.last.content, '那天睡了多久');
    await repo.update(selected.copyWith(wakeTime: '08:00', minutes: 390));
    await say('那天睡了多久');
    expect(entries().last.text, contains('已变更'));
  });

  test('AI 睡眠设备跨时区取实际分钟，最晚并列可按序号追问', () async {
    await enableAction(ActionScope.sleep);
    final repo = c.read(toolServicesProvider).sleep!;
    final monday = 1 - today.weekday;
    final instant = DateTime.parse('${date(monday - 3)}T01:30:00Z')
        .millisecondsSinceEpoch;
    final timing = DeviceSleepTiming(
      startMs: instant,
      endMs: instant + 270 * 60000,
      startOffset: 0,
      endOffset: 3600,
      origin: 'device',
    );
    await repo.add(
      SleepEntry(
        id: 'a',
        dateKey: date(monday - 3),
        bedtime: '01:30',
        wakeTime: '07:00',
        minutes: timing.minutes,
        deviceTiming: timing,
      ),
    );
    await repo.add(
      SleepEntry(
        id: 'b',
        dateKey: date(monday - 4),
        bedtime: '01:30',
        wakeTime: '07:00',
        minutes: 330,
      ),
    );
    device.result = latestBedtime;
    await say('上周最晚哪天睡');
    expect(entries().last.text, contains('选择'));
    await say('第一晚');
    device.result = durationQuery;
    await say('那天睡了多久');
    expect(entries().last.text, contains('4 小时 30 分钟'));
    expect(device.prompts, hasLength(2));
  });

  test('AI 睡眠补充起床时刻，跨午夜按起床日保存，拒绝不合法时长和重复确认', () async {
    await enableAction(ActionScope.sleep);
    final repo = c.read(toolServicesProvider).sleep!;
    device.result = '{"kind":"propose","action":"sleep.add","fields":{"bedtime":"23:30","wakeTime":"23:35"}}';
    await say('记睡眠');
    expect(entries().last.text, contains('30 分钟'));
    device.result = '{"kind":"clarify","action":"sleep.add","fields":{"bedtime":"23:30","date":"今天"},"missing":"wakeTime"}';
    await say('昨天十一点半入睡');
    device.result = '{"kind":"patch","changes":{"wakeTime":"07:00"}}';
    await say('早上七点');
    final card = entries().last;
    expect(card.text, contains('${date(-1)} 23:30'));
    expect(card.text, contains('${date(0)} 07:00'));
    await confirmPreview();
    await chat.chooseLocal(card.id, '确认执行');
    final saved = (await repo.list()).single;
    expect(saved.minutes, 450);
    expect(saved.dateKey, date(0));
  });

  test('AI 习惯累计满额后不给预览，模型无操作不重放，取消与仅本机零外发', () async {
    await enableAction(ActionScope.habit, local: false);
    final commands = c.read(toolServicesProvider).habitsCommands!;
    remote.responses[0] = const [TextDelta('{"kind":"none"}'), Done()];
    await say('今天喝水300毫升');
    expect(entries().last.localAnswer, isNull);
    remote.responses[0] = const [TextDelta(drink), Done()];
    await say('今天喝水300毫升');
    await chat.chooseLocal(entries().last.id, '取消');
    await say('请仅在我的手机上处理，今天喝水300毫升');
    expect(remote.requests, hasLength(2));
    expect((await commands.store.loadState()).habits, isEmpty);
    final (habit, _) = await commands.ensureHealthHabit(
      kind: 'water',
      name: '喝水',
    );
    await commands.checkInWithAmount(habit!.id, amount: 9900);
    await say('今天喝水300毫升');
    expect(entries().last.text, contains('10000'));
    expect(entries().last.localAnswer, isNull);
    expect((await commands.store.loadState()).checkins.single.amount, 9900);
  });

  test('AI 睡眠缺失接续对象不读其他记录，工具仅可提议本用途，取消后无新增', () async {
    await enableAction(ActionScope.sleep, tools: true);
    for (final value in [
      durationQuery,
      drink,
      '{"kind":"propose","action":"sleep.add","fields":{"bedtime":"23:00","wakeTime":"06:00"}}',
    ]) {
      remote.responses[0] = [
        const ToolCallStart(callId: 's', toolId: 'propose_sleep'),
        ToolCallArgsDelta(callId: 's', argsDelta: value),
        const ToolCallEnd(callId: 's'),
        const Done(),
      ];
      await say('记录睡眠');
      expect(remote.requests.last.tools.single.id, 'propose_sleep');
      if (value == durationQuery || value == drink) {
        expect(entries().last.localAnswer, isNull);
      }
    }
    expect(entries().last.localAnswer, isNotNull);
    await say('算了');
    expect(await c.read(toolServicesProvider).sleep!.list(), isEmpty);
    expect(remote.requests, hasLength(3));
  });

  final currentMonth = today.toIso8601String().substring(0, 7);
  const totalBudget =
      '{"kind":"propose","action":"ledger.budget.set","fields":{"scope":"total","amount":800}}';
  const pausePaper =
      '{"kind":"propose","action":"ledger.subscription.setActive","fields":{"name":"报纸","active":false}}';
  Future<void> addPaper(String month) async {
    final result = await c
        .read(toolServicesProvider)
        .ledgerBudgetCommands!
        .addSubscription(
          name: '报纸',
          amountCents: 1850,
          startMonthKey: month,
          dayOfMonth: 1,
        );
    expect(result.ok, isTrue);
  }

  test('AI 预算分类、缺范围、矛盾范围和阈值均不能覆盖已有总额，拒绝跨用途和无操作重放', () async {
    await enableAction(ActionScope.budget);
    final db = c.read(toolServicesProvider).ledgerBudgetCommands!;
    await db.setBudget(monthKey: currentMonth, amountCents: 300000);
    for (final fields in [
      '"scope":"category","category":"餐饮",',
      '"scope":"total","category":"园艺",',
      '"scope":"threshold",',
      '',
    ]) {
      device.result =
          '{"kind":"propose","action":"ledger.budget.set","fields":{$fields"amount":800}}';
      await say('餐饮预算八百');
      expect(entries().last.localAnswer, isNull);
      expect(entries().last.text, contains('预算'));
    }
    for (final response in [
      taxi,
      pausePaper,
      '{"kind":"none"}',
      '{"kind":"unsupported"}',
    ]) {
      device.result = response;
      await say('帮我设置本月总预算800元');
      expect(entries().last.localAnswer, isNull);
    }
    expect(device.prompts, hasLength(8));
    expect((await db.store.loadState()).budgets.single.amountCents, 300000);
    expect(await ledger.list(), isEmpty);
  });

  test('AI 预算覆盖显示前后金额，改口只确认新卡，其他入口改动后旧卡失效', () async {
    await enableAction(ActionScope.budget, local: false);
    final db = c.read(toolServicesProvider).ledgerBudgetCommands!;
    await db.setBudget(monthKey: currentMonth, amountCents: 300000);
    remote.responses[0] = const [TextDelta(totalBudget), Done()];
    chat.send('本月总预算设成八百元');
    await settle();
    final old = entries().last;
    expect(old.text, contains('总预算 · 覆盖 ¥3,000.00 → ¥800.00'));
    remote.responses[0] = const [
      TextDelta('{"kind":"patch","changes":{"amount":899.99}}'),
      Done(),
    ];
    await say('改成899.99元');
    expect(remote.requests.last.messages.last.content, '改成899.99元');
    expect(remote.requests.last.messages, hasLength(2));
    expect(
      remote.requests.last.messages.first.content,
      isNot(contains('3,000.00')),
    );
    expect(entries().last.text, contains('¥899.99'));
    await chat.chooseLocal(old.id, '确认执行');
    expect((await db.store.loadState()).budgets.single.amountCents, 300000);
    await confirmPreview();
    expect((await db.store.loadState()).budgets.single.amountCents, 89999);
    remote.responses[0] = const [TextDelta(totalBudget), Done()];
    await say('设置本月总预算800元');
    await db.setBudget(monthKey: currentMonth, amountCents: 420000);
    await confirmPreview();
    expect((await db.store.loadState()).budgets.single.amountCents, 420000);
    expect(
      entries().any((e) => e.card?.failureReason?.contains('记录已变化') == true),
      isTrue,
    );
    expect(await ledger.list(), isEmpty);
  });

  test('AI 预算自定义周期补答、精度校验、冲突与读失败不保存', () async {
    await enableAction(ActionScope.budget);
    final db = c.read(toolServicesProvider).ledgerBudgetCommands!;
    device.result = '{"kind":"propose","action":"ledger.budget.set","fields":{"scope":"total","amount":10.123,"periodStart":"2027-02-01"}}';
    await say('设置一段时间的总预算');
    expect(entries().last.localAnswer, isNull);
    device.result = '{"kind":"patch","changes":{"amount":10.12}}';
    await say('改为10.12元');
    expect(entries().last.text, contains('结束'));
    device.result = '{"kind":"patch","changes":{"periodEnd":"2027-02-17"}}';
    await say('2027-02-17');
    expect(entries().last.text, contains('2027-02-01 至 2027-02-17'));
    await confirmPreview();
    device.result = '{"kind":"propose","action":"ledger.budget.set","fields":{"scope":"total","amount":50,"month":"2027-02"}}';
    await say('设置二月总预算');
    expect(entries().last.text, contains('重叠'));
    raw.failReadKeys.add(StorageKeys.ledgerBudget);
    await say('设置二月总预算');
    expect(entries().last.text, contains('读取失败'));
    raw.failReadKeys.clear();
    expect((await db.store.loadState()).budgets.single.amountCents, 1012);
  });

  test('AI 订阅同名同额按首次扣款月选定，改动后原选择失效，暂停和恢复不改变已有账单', () async {
    await enableAction(ActionScope.subscription, local: false);
    final db = c.read(toolServicesProvider).ledgerBudgetCommands!;
    await addPaper('2020-01');
    await addPaper('2021-02');
    await db.ensureBillsForMonth(monthKey: '2021-02', todayIso: '2021-02-28');
    final before = await db.store.loadState();
    expect(before.bills, hasLength(2));
    remote.responses[0] = const [TextDelta(pausePaper), Done()];
    await say('暂停报纸订阅');
    expect(entries().last.text, contains('首次扣款 2020-01'));
    expect(entries().last.text, contains('首次扣款 2021-02'));
    expect(
      remote.requests.single.messages.first.content,
      isNot(contains('2021-02')),
    );
    await db.setSubscriptionActive(before.subscriptions.last.id, active: false);
    await say('第二条');
    expect(entries().last.text, contains('已变化'));
    expect(entries().last.localAnswer, isNull);
    await db.setSubscriptionActive(before.subscriptions.last.id, active: true);
    await say('暂停报纸订阅');
    await say('第二条');
    expect(remote.requests, hasLength(2));
    expect(entries().last.text, contains('2021-02'));
    expect(entries().last.text, contains('暂停订阅'));
    await confirmPreview();
    final paused = await db.store.loadState();
    expect(paused.subscriptions.map((s) => s.active), [true, false]);
    remote.responses[0] = [
      TextDelta(pausePaper.replaceFirst('false', 'true')),
      const Done(),
    ];
    await say('恢复报纸订阅');
    await say('第二条');
    await confirmPreview();
    final after = await db.store.loadState();
    expect(after.subscriptions.map((s) => s.active), [true, true]);
    expect(
      after.bills.map((b) => b.toMap()),
      before.bills.map((b) => b.toMap()),
    );
    expect(await ledger.list(), isEmpty);
  });

  test('AI 订阅预览后金额被修改不能暂停，没找到同名不猜目标', () async {
    await enableAction(ActionScope.subscription);
    final db = c.read(toolServicesProvider).ledgerBudgetCommands!;
    device.result = pausePaper;
    await say('暂停报纸订阅');
    expect(entries().last.text, contains('未找到'));
    await addPaper(currentMonth);
    await say('暂停报纸订阅');
    final saved = (await db.store.loadState()).subscriptions.single;
    await db.updateSubscription(saved.id, amountCents: 2200);
    await confirmPreview();
    final after = (await db.store.loadState()).subscriptions.single;
    expect(after.amountCents, 2200);
    expect(after.active, isTrue);
    expect(await ledger.list(), isEmpty);
  });

  test('AI 订阅首次扣款月须明确，补答后登记只写一次，每周按首期日期计算', () async {
    await enableAction(ActionScope.subscription);
    final db = c.read(toolServicesProvider).ledgerBudgetCommands!;
    device.result = '{"kind":"clarify","action":"ledger.subscription.add","fields":{"name":"报纸","period":"monthly","amount":18.5,"dayOfMonth":31},"missing":"startMonthKey"}';
    await say('登记报纸订阅每月31号18.5元');
    expect(entries().last.text, contains('首次扣款'));
    device.result = '{"kind":"patch","changes":{"startMonthKey":"本月"}}';
    await say('本月');
    final card = entries().last;
    expect(card.text, contains(currentMonth));
    expect(card.text, contains('其他支出'));
    expect((await db.store.loadState()).subscriptions, isEmpty);
    await confirmPreview();
    await chat.chooseLocal(card.id, '确认执行');
    device.result = '{"kind":"propose","action":"ledger.subscription.add","fields":{"name":"鲜花","amount":12,"period":"weekly","firstDueDate":"2027-03-08","category":"日用"}}';
    await say('登记每周鲜花订阅');
    await confirmPreview();
    final state = await db.store.loadState();
    expect(state.subscriptions, hasLength(2));
    expect(state.subscriptions.first.dayOfMonth, 31);
    expect(state.subscriptions.first.amountCents, 1850);
    expect(state.subscriptions.last.firstDueDate, '2027-03-08');
    expect(state.subscriptions.last.startMonthKey, '2027-03');
    expect(state.bills, isEmpty);
    expect(await ledger.list(), isEmpty);
  });

  for (final scope in [ActionScope.budget, ActionScope.subscription]) {
    test('AI ${scope.label}查询仅在确认后补到期账单，取消不生成，工具不能越权', () async {
      await enableAction(scope, tools: true);
      final db = c.read(toolServicesProvider).ledgerBudgetCommands!;
      await addPaper(currentMonth);
      final query = scope == ActionScope.budget
          ? '{"kind":"propose","action":"ledger.budget.query","fields":{"scope":"total"}}'
          : '{"kind":"propose","action":"ledger.subscription.query","fields":{}}';
      for (final value in [
        '{"kind":"propose","action":"ledger.subscription.confirm","fields":{"id":"x"}}',
        '{"kind":"propose","action":"ledger.subscription.setActive","fields":{"name":"报纸","id":"x","active":false}}',
        query,
        query,
      ]) {
        remote.responses[0] = [
          ToolCallStart(callId: 'q', toolId: 'propose_${scope.name}'),
          ToolCallArgsDelta(callId: 'q', argsDelta: value),
          const ToolCallEnd(callId: 'q'),
          const Done(),
        ];
        await say('查询本月${scope.label}');
        expect(remote.requests.last.tools.single.id, 'propose_${scope.name}');
        if (value != query) {
          expect(entries().last.localAnswer, isNull);
        } else {
          expect(entries().last.text, contains('不会自动入账'));
          if (remote.requests.length == 3) await say('算了');
        }
        expect((await db.store.loadState()).bills, isEmpty);
      }
      await confirmPreview();
      expect((await db.store.loadState()).bills.single.isPending, isTrue);
      expect(await ledger.list(), isEmpty);
    });
  }

  test('AI 预算改口失败后旧卡不能执行，修正后可重试，仅本机不外发', () async {
    await enableAction(ActionScope.budget, local: false);
    final db = c.read(toolServicesProvider).ledgerBudgetCommands!;
    remote.responses[0] = const [TextDelta(totalBudget), Done()];
    await say('请仅在我的手机上处理，设置本月总预算800元');
    expect(remote.requests, isEmpty);
    expect(entries().last.localAnswer, isNull);
    await say('设置本月总预算800元');
    final original = entries().last;
    expect(original.localAnswer, isNotNull);
    remote.responses[0] = const [
      TextDelta('{"kind":"patch","changes":{"amount":100,"confirmed":true}}'),
      Done(),
    ];
    await say('改成一百元');
    await chat.chooseLocal(original.id, '确认执行');
    expect((await db.store.loadState()).budgets, isEmpty);
    remote.responses[0] = const [
      TextDelta('{"kind":"patch","changes":{"amount":100}}'),
      Done(),
    ];
    await say('改成一百元');
    await confirmPreview();
    expect((await db.store.loadState()).budgets.single.amountCents, 10000);
  });

  test('AI 订阅无法区分的同名项不猜目标，登记改口跨周期不沿用旧扣款日', () async {
    await enableAction(ActionScope.subscription);
    final db = c.read(toolServicesProvider).ledgerBudgetCommands!;
    await addPaper(currentMonth);
    await addPaper(currentMonth);
    device.result = pausePaper;
    await say('暂停报纸订阅');
    expect(entries().last.text, contains('完全一样'));
    expect(entries().last.localAnswer, isNull);
    device.result = '{"kind":"propose","action":"ledger.subscription.add","fields":{"name":"牛奶","amount":18,"period":"monthly","startMonthKey":"本月","dayOfMonth":2}}';
    await say('登记每月2号牛奶订阅');
    final original = entries().last;
    device.result = '{"kind":"patch","changes":{"period":"weekly"}}';
    await say('改成每周');
    expect(entries().last.text, contains('首次扣款'));
    await chat.chooseLocal(original.id, '确认执行');
    device.result = '{"kind":"patch","changes":{"firstDueDate":"2027-02-29"}}';
    await say('2027-02-29');
    expect(entries().last.localAnswer, isNull);
    device.result = '{"kind":"patch","changes":{"firstDueDate":"2027-03-01"}}';
    await say('2027-03-01');
    await confirmPreview();
    final after = await db.store.loadState();
    expect(after.subscriptions, hasLength(3));
    expect(after.subscriptions.every((s) => s.active), isTrue);
    expect(after.subscriptions.last.dayOfMonth, 1);
  });

  const weeklyTask =
      '{"kind":"propose","action":"scheduled_task.add","fields":{"title":"交周报","repeat":"weekly","weekday":1,"time":"09:00","actionKind":"remind"}}';
  const pauseTask =
      '{"kind":"propose","action":"scheduled_task.pause","fields":{}}';
  const resumeTask =
      '{"kind":"propose","action":"scheduled_task.resume","fields":{}}';
  const conversion =
      '{"kind":"propose","action":"kit.calc","fields":{"action":"convert","from":"m","to":"cm","value":1.5}}';

  test('AI 定时任务语音改口只保留最新确认，按周一执行，暂停后恢复同一条', () async {
    await enableAction(ActionScope.task);
    device.result = weeklyTask;
    await say('每周一九点提醒我交周报');
    final old = pendingId();
    expect((await tasks.list()).tasks, isEmpty);
    device.result = '{"kind":"patch","changes":{"time":"09:30"}}';
    await say('改为九点半');
    expect(await chat.confirmAndRun(old), isFalse);
    expect(pending().single.card!.confirm!.scope, contains('每周一 09:30'));
    final key = pendingId();
    expect(await chat.confirmAndRun(key), isTrue);
    expect(await chat.confirmAndRun(key), isFalse);
    final task = (await tasks.list()).tasks.single;
    expect(
      tasks.nextRunOf(task).nextRunAt,
      DateTime.utc(2027, 1, 4, 9, 30).millisecondsSinceEpoch,
    );
    device.result = pauseTask;
    await say('暂停');
    expect(entries().last.text, contains('交周报'));
    expect((await tasks.list()).tasks.single.isActive, isTrue);
    await confirmPreview();
    expect((await tasks.list()).tasks.single.isPaused, isTrue);
    device.result = resumeTask;
    await say('恢复');
    await confirmPreview();
    final current = (await tasks.list()).tasks.single;
    expect(current.isActive, isTrue);
    expect(current.id, task.id);
    expect(taskGateway.shown, isEmpty);
    expect(device.prompts, hasLength(4));
  });

  test('AI 定时任务补全动作后保留事项，后台按执行日建待办、按计划时刻建日程', () async {
    await enableAction(ActionScope.task);
    final storage = c.read(storageSessionProvider).service;
    device.result = weeklyTask.replaceFirst(
      '"actionKind":"remind"',
      '"actionTitle":"交周报","actionDueDate":"明天"',
    );
    await say('设置每周一的定时任务');
    expect(entries().last.text, contains('建待办'));
    device.result = '{"kind":"patch","changes":{"actionKind":"create_todo"}}';
    await say('建待办');
    expect(pending().single.card!.confirm!.scope, contains('交周报'));
    expect(await chat.confirmAndRun(pendingId()), isTrue);
    device.result = weeklyTask
        .replaceFirst('交周报', '部门晨会')
        .replaceFirst(
          '"remind"',
          '"create_schedule","actionTitle":"晨会","actionBody":"带周报","actionLocation":"小会议室"',
        );
    await say('每周一九点自动创建日程');
    expect(pending().single.card!.confirm!.scope, contains('30 分钟'));
    expect(await chat.confirmAndRun(pendingId()), isTrue);
    expect((await storage.todoStore.loadState()).tasks, isEmpty);
    expect((await storage.scheduleStore.loadState()).events, isEmpty);
    await mode(_Choice.none);
    taskNow = DateTime.utc(2027, 1, 4, 10);
    final engine = tasks.engine!;
    expect((await engine.runDueTasks()).executedCount, 2);
    expect((await engine.runDueTasks()).executedCount, 0);
    final todo = (await storage.todoStore.loadState()).tasks.single;
    expect(todo['title'], '交周报');
    expect(todo['dueISO'], '2027-01-05');
    final event = (await storage.scheduleStore.loadState()).events.single;
    expect(event.title, '晨会');
    expect(event.startDate, '2027-01-04');
    expect(event.startTime, '09:00');
    expect(event.endTime, '09:30');
    expect(event.note, '带周报');
    expect(event.location, '小会议室');
    expect(device.prompts, hasLength(3));
    expect(remote.requests, isEmpty);
  });

  test('AI 定时任务改执行日再改回来，最早的确认卡仍然失效', () async {
    await enableAction(ActionScope.task);
    device.result = weeklyTask.replaceFirst(
      '"weekly","weekday":1',
      '"none","onceDate":"2027-01-03"',
    );
    await say('设置单次定时任务');
    final old = pendingId();
    device.result = '{"kind":"patch","changes":{"onceDate":"2027-01-04"}}';
    await say('改到四号');
    expect(pending().single.card!.confirm!.scope, contains('2027-01-04'));
    expect(tasks.draftOf(old), isNull);
    device.result = '{"kind":"patch","changes":{"onceDate":"2027-01-03"}}';
    await say('改到三号');
    final latest = pendingId();
    expect(latest, isNot(old));
    expect(await chat.confirmAndRun(old), isFalse);
    expect(await chat.confirmAndRun(latest), isTrue);
    expect((await tasks.list()).tasks.single.trigger.onceDate, '2027-01-03');
  });

  test('AI 定时任务周日错过单独确认，补跑只发一次，模型不参与执行', () async {
    await enableAction(ActionScope.task);
    device.result = weeklyTask.replaceFirst('"weekday":1', '"weekday":7');
    await say('每周日九点提醒我交周报');
    expect(await chat.confirmAndRun(pendingId()), isTrue);
    final task = (await tasks.list()).tasks.single;
    expect(
      tasks.nextRunOf(task).nextRunAt,
      DateTime.utc(2027, 1, 3, 9).millisecondsSinceEpoch,
    );
    device.result = pauseTask;
    await say('暂停');
    await confirmPreview();
    taskNow = DateTime.utc(2027, 1, 3, 10);
    device.result = resumeTask;
    await say('恢复');
    await confirmPreview();
    expect((await tasks.list()).tasks.single.isActive, isTrue);
    expect(taskGateway.shown, isEmpty);
    final token = pendingId();
    final stale = await tasks.confirmResume(task.id, token, expected: task);
    expect(stale.ok, isFalse);
    expect(taskGateway.shown, isEmpty);
    expect(await chat.confirmAndRun(token), isTrue);
    expect(await chat.confirmAndRun(token), isFalse);
    expect(taskGateway.shown, hasLength(1));
    expect(device.prompts, hasLength(3));
  });

  test('AI 定时任务工具模型只提议，恢复后取消补跑不撤销恢复', () async {
    await enableAction(ActionScope.task, tools: true);
    Future<void> propose(String words, String body) async {
      remote.responses[0] = [
        const ToolCallStart(callId: 'proposal', toolId: 'propose_task'),
        ToolCallArgsDelta(callId: 'proposal', argsDelta: body),
        const ToolCallEnd(callId: 'proposal'),
        const Done(),
      ];
      await say(words);
      expect(remote.requests.last.tools.single.id, 'propose_task');
    }

    await propose('创建定时任务', conversion);
    expect(entries().last.card, isNull);
    await propose('每周一九点提醒我交周报', weeklyTask);
    expect(await chat.confirmAndRun(pendingId()), isTrue);
    await propose('暂停', pauseTask);
    await confirmPreview();
    taskNow = DateTime.utc(2027, 1, 4, 10);
    await propose('恢复', resumeTask);
    await confirmPreview();
    final token = pendingId();
    await say('取消');
    expect(await chat.confirmAndRun(token), isFalse);
    expect((await tasks.list()).tasks.single.isActive, isTrue);
    expect((await tasks.engine!.runDueTasks()).executedCount, 0);
    expect(taskGateway.shown, isEmpty);
    expect(remote.requests, hasLength(4));
  });

  test('AI 定时任务同名按列表选择，确认前或写队列中记录已变更就停止', () async {
    await enableAction(ActionScope.task);
    for (final time in ['09:00', '10:00']) {
      device.result = weeklyTask.replaceFirst('09:00', time);
      await say('创建定时任务');
      expect(await chat.confirmAndRun(pendingId()), isTrue);
    }
    device.result = '{"kind":"propose","action":"scheduled_task.pause","fields":{"title":"交周报"}}';
    await say('暂停交周报定时任务');
    expect(entries().last.text, contains('按序号'));
    final second = (await tasks.list()).tasks.last;
    await say('第二条');
    expect(device.prompts, hasLength(3));
    expect(entries().last.text, contains(second.trigger.time!));
    expect((await tasks.update(second.id, title: '已改名')).ok, isTrue);
    expect(entries().last.localAnswer, isNull);
    await chat.chooseLocal(entries().last.id, '确认执行');
    expect((await tasks.pause(second.id, expected: second)).ok, isFalse);
    expect((await tasks.runNow(second.id, expected: second)).ok, isFalse);
    expect((await tasks.list()).tasks.every((t) => t.isActive), isTrue);
    expect(taskGateway.shown, isEmpty);
  });

  test('AI 定时任务补答与取消，越权字段、错误频率和模型放弃都不重放旧规则', () async {
    await enableAction(ActionScope.task);
    device.result = weeklyTask.replaceFirst('"time":"09:00",', '');
    await say('每周一提醒我交周报');
    expect(entries().last.text, contains('执行时刻'));
    device.result = '{"kind":"patch","changes":{"time":"09:00"}}';
    await say('上午九点');
    final token = pendingId();
    await say('取消');
    expect(await chat.confirmAndRun(token), isFalse);
    for (final output in [
      weeklyTask.replaceFirst('weekly', 'hourly'),
      weeklyTask.replaceFirst('"weekday":1', '"weekday":0'),
      weeklyTask.replaceFirst('"title"', '"confirmed":true,"title"'),
      pauseTask.replaceFirst('{}', '{"id":"x"}'),
      taxi,
      '{"kind":"none"}',
      '{"kind":"unsupported"}',
    ]) {
      device.result = output;
      await say('每周一九点提醒我交周报');
      expect(pending(), isEmpty, reason: output);
    }
    expect((await tasks.list()).tasks, isEmpty);
    expect(await ledger.list(), isEmpty);
  });

  test('AI 定时任务云端只见本轮，试运行不执行，立即执行须确认，撤权失效', () async {
    await enableAction(ActionScope.task, local: false);
    remote.responses[0] = const [TextDelta(weeklyTask), Done()];
    await say('创建交周报定时任务');
    expect(await chat.confirmAndRun(pendingId()), isTrue);
    final id = (await tasks.list()).tasks.single.id;
    remote.responses[0] = const [
      TextDelta(
        '{"kind":"propose","action":"scheduled_task.query","fields":{"dryRun":true}}',
      ),
      Done(),
    ];
    await say('试运行定时任务');
    expect(entries().last.card, isNotNull);
    expect(remote.requests.last.messages.last.content, '试运行定时任务');
    expect(remote.requests.last.messages.first.content, isNot(contains(id)));
    expect(taskGateway.shown, isEmpty);
    remote.responses[0] = const [
      TextDelta(
        '{"kind":"propose","action":"scheduled_task.run","fields":{"title":"交周报"}}',
      ),
      Done(),
    ];
    await say('执行一次交周报定时任务');
    expect(taskGateway.shown, isEmpty);
    await confirmPreview();
    expect(taskGateway.shown, hasLength(1));
    remote.responses[0] = const [TextDelta(weeklyTask), Done()];
    await say('再建一条定时任务');
    final key = pendingId();
    await mode(_Choice.none);
    expect(await chat.confirmAndRun(key), isFalse);
    expect((await tasks.list()).tasks, hasLength(1));
  });

  test('AI 工具箱本机换算后可改口，缺参数追问，不隐式读取体重', () async {
    await enableAction(ActionScope.kit);
    device.result = conversion;
    await say('换算1.5米到厘米');
    expect(entries().last.card!.fields.first.value, contains('150'));
    device.result = '{"kind":"patch","changes":{"value":2}}';
    await say('改成2米');
    expect(entries().last.card!.fields.first.value, contains('200'));
    device.result = '{"kind":"propose","action":"kit.calc","fields":{"action":"bmi","heightCm":170}}';
    await say('算一下BMI');
    expect(entries().last.text, contains('公斤'));
    device.result = '{"kind":"patch","changes":{"weightKg":60}}';
    await say('60公斤');
    expect(entries().last.card!.fields.first.value, contains('20.8'));
    expect(pending(), isEmpty);
    expect(remote.requests, isEmpty);
  });

  test('AI 工具箱文本保留换行和空格，生活选项为数组，金融只估算不记账', () async {
    await enableAction(ActionScope.kit);
    device.result = r'{"kind":"propose","action":"kit.text","fields":{"action":"base64","direction":"encode","value":" a\nb "}}';
    await say('工具箱做Base64编码');
    expect(entries().last.card!.fields.first.value, contains('IGEKYiA='));
    device.result = '{"kind":"propose","action":"kit.life","fields":{"action":"random_pick","options":["苹果","梨"]}}';
    await say('随机选一个水果');
    expect(
      entries().last.card!.fields.first.value,
      anyOf(contains('苹果'), contains('梨')),
    );
    device.result = '{"kind":"propose","action":"kit.finance","fields":{"action":"income_tax","monthlySalary":8000}}';
    await say('计算8000元工资的个税');
    expect(entries().last.card!.summary, contains('估算'));
    expect(await ledger.list(), isEmpty);
  });

  test('AI 工具箱四组操作都经真实本机工具出卡', () async {
    await enableAction(ActionScope.kit);
    const cases = <String, Map<String, Map<String, Object>>>{
      'calc': {
        'convert': {'from': 'km', 'to': 'm', 'value': 5},
        'bmi': {'heightCm': 170, 'weightKg': 60},
        'scientific': {'expression': 'sin(30)+2^3'},
        'date_diff': {'from': '今天', 'to': '明天'},
        'chinese_number': {'number': '18.20'},
        'time_calc': {'mode': 'clock', 'start': '23:58', 'minutes': 4},
      },
      'finance': {
        'mortgage': {'principal': 500000, 'years': 20, 'rate': 3.5},
        'investment': {'monthly': 500, 'years': 5, 'rate': 3},
        'income_tax': {'monthlySalary': 8000},
      },
      'text': {
        'json_format': {'value': '{"a":1}'},
        'base64': {'value': 'abc', 'direction': 'encode'},
        'urlcode': {'value': 'a b', 'direction': 'encode'},
        'timestamp': {'value': '1700000000', 'direction': 'to_date'},
        'cron': {'value': '0 9 * * 1'},
        'color': {'value': '#ff9911'},
        'hash': {'value': 'abc'},
        'uuid': {},
        'radix': {'value': 'ff', 'fromBase': 16, 'toBase': 10},
        'fullwidth': {'value': 'abc', 'direction': 'half_to_full'},
        'dedupe': {'value': 'a\nb\na'},
        'char_count': {'value': '三个字'},
        'text_diff': {'original': 'A', 'updated': 'B'},
        'pangu': {'value': '你好Dart'},
        'morse': {'value': 'SOS', 'direction': 'encode'},
      },
      'life': {
        'lunar': {'date': '2027-01-01'},
        'kinship': {
          'chain': ['爸爸', '妈妈'],
        },
        'random_pick': {
          'options': ['苹果', '梨'],
        },
        'coin_dice': {'mode': 'dice'},
        'random_number': {'minimum': 1, 'maximum': 10, 'count': 2},
      },
    };
    for (final group in cases.entries) {
      for (final item in group.value.entries) {
        device.result = jsonEncode({
          'kind': 'propose',
          'action': 'kit.${group.key}',
          'fields': {'action': item.key, ...item.value},
        });
        await say('用工具箱处理这次请求');
        final result = entries().last.card;
        expect(
          result?.status,
          ToolStatus.ok,
          reason: '${item.key} ${result?.failureReason}',
        );
        expect(result!.fields, isNotEmpty);
      }
    }
    expect(device.prompts, hasLength(29));
    expect(pending(), isEmpty);
    expect(remote.requests, isEmpty);
  });

  test('AI 工具箱工具模型仅见提议接口，跨动作字段、结果和写工具均拒绝', () async {
    await enableAction(ActionScope.kit, tools: true);
    for (final body in [
      weeklyTask,
      conversion.replaceFirst('"value"', '"result":150,"value"'),
      conversion.replaceFirst('"value"', '"weightKg":20,"value"'),
      conversion,
    ]) {
      remote.responses[0] = [
        const ToolCallStart(callId: 'a', toolId: 'propose_kit'),
        ToolCallArgsDelta(callId: 'a', argsDelta: body),
        const ToolCallEnd(callId: 'a'),
        const Done(),
      ];
      await say('帮我换算长度');
      expect(remote.requests.last.tools.single.id, 'propose_kit');
      expect(entries().last.card != null, body == conversion);
    }
    expect((await tasks.list()).tasks, isEmpty);
  });

  test('工具箱五个交互工具仅本机导航，不交给模型或后台执行', () async {
    await enableAction(ActionScope.kit, local: false);
    for (final row in {
      '随机密码生成': ChatNavTarget.password,
      '手持弹幕': ChatNavTarget.barrage,
      '番茄时钟': ChatNavTarget.pomodoro,
      '记分牌': ChatNavTarget.scoreboard,
      '屏幕尺子': ChatNavTarget.ruler,
    }.entries) {
      expect(chat.send('打开${row.key}'), row.value);
    }
    expect(entries(), isEmpty);
    expect(remote.requests, isEmpty);
  });

  test('AI 待办由本机模型理解口语和连续改口，只能确认最新版本一次', () async {
    await enable();
    await say('十点起床这事给我记到待办里，早上，提前十分钟响铃');
    expect(device.prompts, hasLength(1));
    expect(device.classifications, 0);
    expect(remote.requests, isEmpty);
    final old = pendingId();
    final card = pending().single.id;
    expect(pending().single.card!.confirm!.scope, contains('09:50'));
    device.result = shift;
    device.gate = Completer<void>();
    chat.send('推迟半小时，闹钟照旧');
    await Future<void>.delayed(Duration.zero);
    expect(await chat.confirmAndRun(old), isFalse);
    device.gate!.complete();
    await settle();
    expect(device.prompts, hasLength(2));
    expect(pending().single.id, card);
    expect(pending().single.card!.confirm!.scope, contains('10:20'));
    final todo = c.read(toolServicesProvider).todo;
    expect(await todo.list(), isEmpty);
    final token = pendingId();
    expect(
      await Future.wait([chat.confirmAndRun(token), chat.confirmAndRun(token)]),
      [true, false],
    );
    final saved = (await todo.list()).single;
    expect(saved.dueTime, '10:30');
    expect(saved.reminder?['offset'], '10m');
    expect(saved.reminder?['channel'], 'alarm');
  });

  test('AI 待办云端只收本次定稿，改口不回放历史，不开放执行工具', () async {
    await enable(local: false);
    await chat.sendVoice(
      VoiceSubmission(
        duration: const Duration(seconds: 2),
        result: Future.value(
          const VoiceSubmissionResult.success('待办，十一点开会', original: wake),
        ),
      ),
    );
    await settle();
    expect(remote.requests.single.messages.last.content, wake);
    expect(remote.requests.single.tools, isEmpty);
    expect(remote.requests.single.capability, AiCapability.intent);
    remote.responses[0] = const [TextDelta(shift), Done()];
    await say('往后挪半小时');
    expect(remote.requests, hasLength(2));
    expect(remote.requests.last.messages, hasLength(2));
    expect(remote.requests.last.messages.last.content, '往后挪半小时');
    expect(pending().single.card!.confirm!.scope, contains('10:20'));
    await say('算了');
    expect(pending(), isEmpty);
    expect(remote.requests, hasLength(2));
  });

  test('AI 待办工具模型只可提一份草稿，分片名称和参数正确合并', () async {
    await enable(tools: true);
    remote.responses[0] = const [
      ToolCallStart(callId: 'a', toolId: ''),
      ToolCallName(callId: 'a', toolId: 'propose_reminder'),
      ToolCallArgsDelta(callId: 'a', argsDelta: proposal),
      ToolCallEnd(callId: 'a'),
      Done(),
    ];
    await say(wake);
    expect(remote.requests.single.tools.single.id, 'propose_reminder');
    expect(remote.requests.single.capability, AiCapability.tools);
    expect(pending().single.card!.confirm!.scope, contains('09:50'));
    expect(await c.read(toolServicesProvider).todo.list(), isEmpty);
  });

  for (final output in [
    '{"kind":"none"}',
    '{"kind":"unsupported"}',
    '{"kind":"none","kind":"propose","action":"todo.add","fields":{"title":"起床"}}',
    '不是 JSON',
    '{"kind":"propose","action":"todo.add","fields":{"title":"起床","confirmed":true}}',
  ]) {
    test('AI 待办不因离线规则可命中而重放 $output', () async {
      await enable();
      device.result = output;
      await say(wake);
      expect(device.prompts, hasLength(1));
      expect(pending(), isEmpty);
      expect(await c.read(toolServicesProvider).todo.list(), isEmpty);
    });
  }

  test('AI 待办合法但错误的提前量由用户核对，过期后不可保存', () async {
    await enable();
    device.result = proposal.replaceFirst('10m', '1h');
    await say(wake);
    expect(pending().single.card!.confirm!.scope, contains('提前 1 小时'));
    expect(pending().single.card!.confirm!.scope, contains('09:00'));
    clock = clock.add(const Duration(hours: 1));
    expect(await chat.confirmAndRun(pendingId()), isFalse);
    expect(await c.read(toolServicesProvider).todo.list(), isEmpty);
  });

  test('AI 待办时段不明保留标题日期，补充后只出一张卡', () async {
    await enable();
    device.result = '{"kind":"clarify","action":"todo.add","fields":{"title":"取件","dueDate":"明天","dueTime":"10:00"},"missing":"period"}';
    await say('十点取件，帮我加到明天的待办');
    expect(entries().last.text, contains('上午还是下午'));
    expect(pending(), isEmpty);
    device.result = '{"kind":"patch","changes":{"period":"pm","reminderMode":"offset","reminderOffset":"10m","reminderChannel":"alarm"}}';
    await say('下午，提前十分钟用闹钟');
    expect(pending().single.card!.confirm!.scope, contains('21:50'));
    expect(pending().single.card!.confirm!.question, contains('取件'));
  });

  for (final revoke in [false, true]) {
    test(revoke ? 'AI 待办出卡后撤权，恢复权限也不能执行旧卡' : 'AI 待办缺少闹钟权限，用户改用通知才出卡', () async {
      await enable();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var granted = revoke;
      messenger.setMockMethodCallHandler(
        kTodoAlarmChannel,
        (call) async => granted,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(kTodoAlarmChannel, null),
      );
      device.result = '{"待办":"起床","时间":"早上十点","提前":"十分钟","方式":"闹钟"}';
      await say(wake);
      final old = revoke ? pendingId() : null;
      if (old != null) {
        granted = false;
        expect(await chat.confirmAndRun(old), isFalse);
        granted = true;
        expect(await chat.confirmAndRun(old), isFalse);
      }
      expect(pending(), isEmpty);
      expect(entries().any((e) => e.card?.summary == '闹钟未保存'), isTrue);
      final todo = c.read(toolServicesProvider).todo;
      expect(await todo.list(), isEmpty);
      device.result = '{"方式":"通知"}';
      await say('改用通知');
      expect(device.prompts, hasLength(2));
      expect(device.prompts.last, isNot(contains(wake)));
      expect(remote.requests, isEmpty);
      final card = pending().single.card!.confirm!;
      expect(card.confirmationId, isNot(old));
      expect(card.question, contains('起床'));
      expect(card.scope, contains('09:50'));
      expect(card.scope, contains('静默通知'));
      expect(await todo.list(), isEmpty);
      expect(await chat.confirmAndRun(card.confirmationId), isTrue);
      expect((await todo.list()).single.reminder?['channel'], 'notification');
    });
  }

  test('AI 待办仅本机时不给云端，原句走离线确认', () async {
    await enable(local: false);
    c.read(privateModeProvider.notifier).setEnabled(true);
    await say(wake);
    expect(remote.requests, isEmpty);
    expect(pending().single.card!.confirm!.scope, contains('09:50'));
  });

  test('AI 待办停用期间丢弃本机迟到结果', () async {
    await enable();
    device.gate = Completer<void>();
    chat.send(wake);
    await Future<void>.delayed(Duration.zero);
    expect(device.prompts, hasLength(1));
    await mode(_Choice.none);
    device.gate!.complete();
    await settle();
    expect(pending(), isEmpty);
    expect(device.stopped, greaterThan(0));
  });

  test('AI 待办改口尚未完成时点取消，迟到的修改不能恢复确认卡', () async {
    await enable();
    await say(wake);
    final cancel = pending().single.card!.actions.singleWhere(
      (a) => a.id == 'confirm_cancel',
    );
    device.result = shift;
    device.gate = Completer<void>();
    chat.send('推迟半小时');
    await Future<void>.delayed(Duration.zero);
    expect(device.prompts, hasLength(2));
    chat.onCardAction(cancel);
    device.gate!.complete();
    await settle();
    expect(pending(), isEmpty);
    expect(await c.read(toolServicesProvider).todo.list(), isEmpty);
  });

  test('AI 待办未指定提醒时显示默认静默通知，明确关闭则不提醒', () async {
    await enable();
    device.result = '{"kind":"propose","action":"todo.add","fields":{"title":"取件","dueTime":"10:00"}}';
    await say('明早十点取件，放进待办');
    final scope = pending().single.card!.confirm!.scope;
    expect(scope, contains('默认'));
    expect(scope, contains('静默通知'));
    expect(scope, contains('09:50'));
    device.result = '{"kind":"patch","changes":{"reminderMode":"off"}}';
    await say('改成不提醒');
    expect(pending().single.card!.confirm!.scope, contains('不设提醒'));
  });

  test('AI 待办模型网络不可用才回到离线确认，不再请求第二个模型', () async {
    await enable(local: false);
    remote.responses[0] = const [Fail(LlmError.network)];
    await say(wake);
    expect(remote.requests, hasLength(1));
    expect(device.prompts, isEmpty);
    expect(pending().single.card!.confirm!.scope, contains('09:50'));
  });

  test('AI 待办工具模型不能直接调用写入工具', () async {
    await enable(tools: true);
    remote.responses[0] = const [
      ToolCallStart(callId: 'a', toolId: 'alarm.set'),
      ToolCallArgsDelta(callId: 'a', argsDelta: proposal),
      ToolCallEnd(callId: 'a'),
      Done(),
    ];
    await say(wake);
    expect(pending(), isEmpty);
    expect(entries().last.text, contains('没有保存'));
    expect(remote.requests, hasLength(1));
  });

  test('AI 独立闹钟使用独立预览，取消不创建待办', () async {
    await enable();
    device.result = '{"kind":"propose","action":"alarm.set","fields":{"dueTime":"10:00","title":"起床"}}';
    await say('十点喊我起床');
    expect(entries().last.text, contains('独立闹钟'));
    expect(pending(), isEmpty);
    await chat.chooseLocal(entries().last.id, '取消');
    expect(await c.read(toolServicesProvider).todo.list(), isEmpty);
  });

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
