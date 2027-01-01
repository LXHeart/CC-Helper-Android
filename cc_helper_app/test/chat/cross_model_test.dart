import 'dart:async';

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/date_utils.dart';

import 'package:cc_helper_app/settings/model_calls.dart';

import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/notes_egress.dart';
import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/local_command.dart';
import 'package:cc_helper_app/chat/voice_clean.dart';
import 'package:cc_helper_app/chat/voice_submission.dart';
import 'package:cc_helper_app/chat/notes_egress_prefs.dart';
import 'package:cc_helper_app/local_agent/routing.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/memory_raw_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_secure_secret_store.dart';
import 'notes_sentinel_test.dart' as fixture;

// Exercise the production queue, model-pool client, HTTP serialization and
// attachment reader together. All user data and model replies are synthetic.
void main() {
  final http = HttpOverrides.current;
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = http;
  late ProviderContainer c;
  late ChatController chat;
  late FakeSecureSecretStore store;
  late MemoryNotesEgressConsentStore consent;
  final requests = <({String path, Map<String, Object?> body})>[];
  Completer<void>? hold;
  late Directory dir;

  Future<void> prepare({
    int window = kDefaultContextWindow,
    int threshold = kDefaultCompressionThreshold,
    bool old = false,
    bool sameDocument = false,
    bool failFirst = false,
    List<List<int>> replies = const [],
    Map<AiCapability, String> routes = const {},
  }) async {
    dir = await Directory.systemTemp.createTemp('cc-test-artifacts-');
    addTearDown(() => dir.delete(recursive: true));
    requests.clear();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((r) async {
      final body =
          jsonDecode(await utf8.decoder.bind(r).join()) as Map<String, Object?>;
      requests.add((path: r.uri.path, body: body));
      if (failFirst && requests.length == 1) {
        r.response.statusCode = HttpStatus.internalServerError;
        await r.response.close();
        return;
      }
      if (hold != null && requests.length == 2) await hold!.future;
      r.response.headers.contentType = ContentType('text', 'event-stream');
      r.response.add(
        requests.length <= replies.length
            ? replies[requests.length - 1]
            : switch (body['model']) {
                'receipt' => fixture.sseText('测试商店|13.25|2025-01-02|购物'),
                'tools' when requests.length == 1 => fixture.sseToolCall(
                  'first',
                  'notes.query',
                  {'keyword': '充电器'},
                ),
                _ => fixture.sseText('已回复'),
              },
      );
      await r.response.close();
    });
    final providers = [
      for (final id in ['a', 'b'])
        PoolProvider(
          id: id,
          name: id,
          baseUrl: 'http://127.0.0.1:${server.port}/$id',
          protocol: AiProtocol.chatCompletions,
          contextWindow: window,
          compressionThreshold: threshold,
          models: const [
            PoolModel(id: 'chat'),
            PoolModel(id: 'notes'),
            PoolModel(id: 'document'),
            PoolModel(id: 'interview'),
            PoolModel(id: 'announcement'),
            PoolModel(
              id: 'extract',
              features: {ModelFeature.text, ModelFeature.tools},
            ),
            PoolModel(
              id: 'scan',
              features: {ModelFeature.text, ModelFeature.vision},
            ),
            PoolModel(
              id: 'receipt',
              features: {
                ModelFeature.text,
                ModelFeature.vision,
                ModelFeature.tools,
              },
            ),
            PoolModel(
              id: 'vision',
              features: {ModelFeature.text, ModelFeature.vision},
            ),
            PoolModel(
              id: 'tools',
              features: {ModelFeature.text, ModelFeature.tools},
            ),
          ],
        ),
    ];
    final raw = old
        ? jsonEncode({
            'routingVersion': 2,
            'providers': [
              {
                ...providers.first.toJson(),
                'models': [
                  {'id': 'chat'},
                ],
              },
            ],
            'assignments': {'text': 'a::chat'},
            'preferences': {'text': 'cloud'},
          })
        : ModelPoolConfig(
            providers: providers,
            assignments: {
              AiCapability.text: 'a::chat',
              AiCapability.interview: 'b::interview',
              AiCapability.announcement: 'b::announcement',
              AiCapability.preference: 'b::extract',
              AiCapability.pdf: 'b::scan',
              AiCapability.tools: 'b::tools',
              AiCapability.noteSummary: 'a::notes',
              AiCapability.noteQa: 'a::notes',
              AiCapability.vision: 'a::vision',
              AiCapability.receipt: 'b::receipt',
              AiCapability.document: sameDocument ? 'a::notes' : 'b::document',
              ...routes,
            },
          ).withPermission(AiCapability.preference, true).encode();
    final prefs = MemorySettingsPrefs({kModelPoolPref: raw});
    consent = MemoryNotesEgressConsentStore();
    await consent.markExplained(
      NotesEgressEndpoint(
        providerId: 'a',
        baseUrl: providers.first.baseUrl,
        model: 'notes',
      ).fingerprint,
    );
    store = FakeSecureSecretStore({
      for (final id in ['a', 'b']) '$kModelPoolSecretPrefix$id': 'fixture',
    });
    final session = await fixture.buildSession(MemoryRawStore());
    c = ProviderContainer(
      overrides: [
        notesEgressStoreProvider.overrideWith((_) async => consent),
        settingsPrefsProvider.overrideWith((_) async => prefs),
        activeModelsProvider.overrideWith((_) async => <String>{}),
        secureSecretStoreProvider.overrideWithValue(store),
        storageSessionProvider.overrideWithValue(session),
      ],
    );
    addTearDown(c.dispose);
    await c.read(settingsPrefsProvider.future);
    await c.read(activeModelsProvider.future);
    chat = c.read(chatControllerProvider.notifier);
  }

  Future<ChatAttachment> file(String data, {bool image = false}) async {
    final name = image ? 'fixture.jpg' : 'fixture.txt';
    final file = await File('${dir.path}/$name')
        .writeAsBytes(utf8.encode(data));
    return ChatAttachment(
      kind: image ? AttachmentKind.image : AttachmentKind.text,
      name: name,
      bytes: await file.length(),
      path: file.path,
      width: 1,
      height: 1,
    );
  }

  Future<List<ChatEntry>> send(
    String words, {
    ChatAttachment? attachment,
    ChatAttachment? second,
  }) async {
    chat.send(words, attachments: [?attachment, ?second]);
    for (var i = 0; i < 300; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final entries = c.read(chatControllerProvider).entries;
      if (entries.any((e) => e.role == ChatRole.user) &&
          entries.every(
            (e) =>
                e.status != ChatStatus.queued &&
                e.status != ChatStatus.streaming,
          )) {
        await fixture.settle();
        return c.read(chatControllerProvider).entries;
      }
    }
    fail('处理未结束，未获得稳定的对话终态');
  }

  Future<void> approve(List<ChatEntry> rows) async {
    expect(
      rows.last.localAnswer?.actions,
      contains('确认执行'),
      reason: rows.last.text,
    );
    await chat.chooseLocal(rows.last.id, '确认执行');
    expect(c.read(chatControllerProvider).entries.last.text, contains('已保存'));
    expect(
      c
          .read(chatControllerProvider)
          .entries
          .lastWhere((e) => e.card != null)
          .card!
          .status
          .name,
      'ok',
    );
  }

  final now = DateTime.now();
  final monday = addDays(now, 8 - now.weekday);
  final previous = todayIso(DateTime(now.year, now.month - 1));
  test('接续 分类切换保留比较与分', () async {
    await prepare();
    final db = c.read(toolServicesProvider);
    for (final row in [
      (todayIso(), 103, 'food', '餐饮'),
      (previous, 102, 'food', '餐饮'),
      (previous, 321, 'transport', '交通'),
    ]) {
      await db.ledger.add(
        LedgerRecord(
          id: 'l${row.$2}',
          amountCents: row.$2,
          direction: LedgerDirection.out,
          categoryId: row.$3,
          categoryName: row.$4,
          dateKey: row.$1,
        ),
      );
    }
    expect((await send('本月餐饮多少钱')).last.text, contains('1.03'));
    expect((await send('跟上月比呢')).last.text, contains('多 0.01'));
    expect((await send('只看交通')).last.text, contains('少 3.21'));
    expect((await send('预算就按上个月的来')).last.text, contains('总预算'));
    expect(requests, isEmpty);
  });
  test('接续 重名组会跨日移动并转待办', () async {
    await prepare();
    final db = c.read(toolServicesProvider);
    final schedule = db.scheduleCommands!;
    for (final i in [0, 1]) {
      expect(
        (await schedule.add(
          title: '组会',
          startDate: todayIso(addDays(monday, i)),
          endDate: todayIso(addDays(monday, i + 1)),
          startTime: '23:00',
          endTime: '01:00',
          note: '保留$i',
        )).ok,
        isTrue,
      );
    }
    expect((await send('下周组会')).last.text, contains('序号'));
    await send('挪到周四');
    await approve(await send('第二场'));
    final event = (await schedule.store.loadState()).events.singleWhere(
      (e) => e.note == '保留1',
    );
    expect(event.startDate, todayIso(addDays(monday, 3)));
    expect(event.endDate, todayIso(addDays(monday, 4)));
    expect(event.endTime, '01:00');
    final rows = await send('再转待办');
    await approve(rows);
    await chat.chooseLocal(rows.last.id, '确认执行');
    expect((await db.todo.list()).single.title, '组会');
    expect(requests, isEmpty);
  });
  test('接续 笔记保留正文和展示顺序', () async {
    await prepare();
    final db = c.read(toolServicesProvider).notesCommands!;
    for (final n in ['甲', '乙']) {
      await db.add(title: '充电器$n', body: '原文$n');
    }
    final list = await send('找充电器');
    final title = list.last.text.split('2. ').last;
    await approve(await send('第二条补一句放在抽屉'));
    final notes = (await db.store.loadState()).notes;
    expect(notes.singleWhere((v) => v.title == title).body, contains('放在抽屉'));
    expect(notes.every((v) => v.body.startsWith('原文')), isTrue);
    expect(requests, isEmpty);
  });
  test('接续 云端检索后只向本机追加', () async {
    await prepare();
    final db = c.read(toolServicesProvider).notesCommands!;
    await db.add(title: '充电器甲', body: '私密内容');
    await db.add(title: '充电器乙', body: '私密内容');
    final rows = await send('找一下充电器');
    final id = rows
        .lastWhere((e) => e.card != null)
        .card!
        .rows[1]
        .payload['id'];
    await approve(await send('第二条补一句放在抽屉'));
    expect(
      (await db.store.loadState()).notes.singleWhere((n) => n.id == id).body,
      contains('放在抽屉'),
    );
    expect(requests, hasLength(1));
    await send('帮我查一下前一周的日程安排');
    expect(requests.length, greaterThan(1));
    for (final req in requests) {
      expect(jsonEncode(req.body), isNot(matches('私密内容|充电器甲|充电器乙|放在抽屉')));
    }
  });
  test('接续 订阅只暂停不记账', () async {
    await prepare();
    final db = c.read(toolServicesProvider);
    final service = db.ledgerBudgetCommands!;
    expect(
      (await service.addSubscription(
        name: '报纸',
        amountCents: 800,
        startMonthKey: todayIso().substring(0, 7),
        dayOfMonth: 1,
      )).ok,
      isTrue,
    );
    await approve(await send('暂停报纸订阅'));
    expect(
      (await service.store.loadState()).subscriptions.single.active,
      isFalse,
    );
    expect(await db.ledger.list(), isEmpty);
    expect(requests, isEmpty);
  });
  test('接续 饮水改量与取消和保存后避免累加', () async {
    await prepare();
    final old = await send('今天喝水300毫升');
    await send('取消');
    await chat.chooseLocal(old.last.id, '确认执行');
    await send('今天喝水300毫升');
    final preview = await send('改为200');
    final timing = modelCalls.timing(
      preview.lastWhere((e) => e.role == ChatRole.user).id,
    )!;
    expect(timing[TurnStage.card], isNotNull);
    expect(timing[TurnStage.confirm], isNull);
    await send('确认');
    await approve(preview);
    expect(
      timing[TurnStage.confirm],
      greaterThanOrEqualTo(timing[TurnStage.card]!),
    );
    expect(
      timing[TurnStage.saved],
      greaterThanOrEqualTo(timing[TurnStage.confirm]!),
    );
    expect((await send('改为100')).last.text, contains('未再次增加'));
    expect(
      (await c.read(toolServicesProvider).habitsCommands!.store.loadState())
          .checkins
          .single
          .amount,
      200,
    );
    expect(requests, isEmpty);
  });
  test('接续 物品按序号选择后外部改动禁止写入', () async {
    await prepare();
    final db = c.read(toolServicesProvider).expiry;
    final cat = await db.addCategory('奶制品');
    for (final n in [1, 2]) {
      await db.add(
        ExpiryRecord(
          id: 'milk$n',
          name: '牛奶$n',
          categoryId: cat.id,
          categoryName: cat.name,
          directExpiryDate: todayIso(addDays(now, n)),
        ),
      );
    }
    expect((await send('快到期的牛奶')).last.text, contains('序号'));
    final selected = (await send('第二盒')).last.text;
    final v = (await db.list()).singleWhere((v) => selected.contains(v.name));
    final preview = await send('改到周五');
    await db.update(v.copyWith(name: '已改名'));
    await chat.chooseLocal(preview.last.id, '确认执行');
    expect(c.read(chatControllerProvider).entries.last.localAnswer, isNull);
    expect((await db.find(v.id))!.directExpiryDate, v.directExpiryDate);
    expect((await db.find(v.id))!.name, '已改名');
    expect(requests, isEmpty);
  });
  test('接续 重复日程参与消歧', () async {
    await prepare();
    final db = c.read(toolServicesProvider).scheduleCommands!;
    expect(
      (await db.add(
        title: '组会',
        startDate: todayIso(addDays(monday, -7)),
        repeat: 'weekly',
      )).ok,
      isTrue,
    );
    expect(
      (await db.add(title: '组会', startDate: todayIso(addDays(monday, 1)))).ok,
      isTrue,
    );
    final rows = await send('下周组会');
    expect(rows.last.text, contains('重复日程'));
    expect(rows.last.text, contains('序号'));
    expect((await send('第一场挪到周四')).last.text, contains('详情'));
    expect(requests, isEmpty);
  });
  test('接续 换业务要澄清，新增并列使旧确认失效', () async {
    await prepare();
    final db = c.read(toolServicesProvider).weight;
    await db.add(WeightEntry(id: 'high', grams: 65000, dateKey: previous));
    await send('本月餐饮多少钱');
    expect((await send('删上月最高那条')).last.text, contains('明确对象'));
    expect(c.read(confirmationRegistryProvider).pending, isEmpty);
    await send('把上个月体重记录里最高的那条删掉');
    final token = c.read(confirmationRegistryProvider).pending.single;
    await db.add(
      WeightEntry(
        id: 'tied',
        grams: 65000,
        dateKey: todayIso(addDays(parseIsoDate(previous)!, 1)),
      ),
    );
    expect(await chat.confirmAndRun(token.confirmationId), isFalse);
    expect(await db.list(), hasLength(2));
    expect(requests, isEmpty);
  });
  test('接续 上月体重最高并列再删除', () async {
    await prepare();
    final db = c.read(toolServicesProvider).weight;
    for (final i in [0, 1, 2]) {
      await db.add(
        WeightEntry(
          id: 'w$i',
          grams: i == 0 ? 60000 : 65000,
          dateKey: todayIso(addDays(parseIsoDate(previous)!, i)),
        ),
      );
    }
    expect((await send('删上月最高那条')).last.text, contains('序号'));
    await send('第二条');
    final token = c.read(confirmationRegistryProvider).pending.single;
    expect(token.toolId, 'weight.delete');
    expect(await chat.confirmAndRun(token.confirmationId), isTrue);
    expect(await db.find(token.args['id'] as String), isNull);
    expect(await db.list(), hasLength(2));
    expect(requests, isEmpty);
  });
  test('接续 睡眠凌晨按前夜归属', () async {
    await prepare();
    final db = c.read(toolServicesProvider).sleep!;
    for (final i in [0, 1]) {
      await db.add(
        SleepEntry(
          id: 's$i',
          dateKey: todayIso(addDays(monday, i - 8)),
          bedtime: i == 0 ? '23:30' : '01:30',
          wakeTime: '07:00',
          minutes: i == 0 ? 450 : 330,
        ),
      );
    }
    expect((await send('上周最晚哪天睡')).last.text, contains('01:30'));
    expect((await send('那天睡了多久')).last.text, contains('5 小时 30'));
    expect(requests, isEmpty);
  });
  test('接续 每周一启用暂停恢复', () async {
    await prepare();
    final db = c.read(toolServicesProvider).scheduledTaskCommands!;
    await send('每周一09:00提醒我开会');
    Future<void> confirm(String tool) async {
      final token = c.read(confirmationRegistryProvider).pending.single;
      expect(token.toolId, tool);
      expect(await chat.confirmAndRun(token.confirmationId), isTrue);
    }

    await confirm('scheduled_task.add');
    expect((await db.list()).tasks.single.trigger.weekday, 1);
    await approve(await send('暂停'));
    expect((await db.list()).tasks.single.status, 'paused');
    await approve(await send('恢复'));
    expect((await db.list()).tasks.single.status, 'active');
    expect(requests, isEmpty);
  });
  for (final restricted in [true, false]) {
    test('核对预算范围并读回总额 $restricted', () async {
      await prepare(
        replies: [
          fixture.sseToolCall('b1', 'ledger.budget.set', {
            'amount': 800,
            'month': '2027-01',
          }),
          fixture.sseText('完成'),
        ],
      );
      final budget = c.read(toolServicesProvider).ledgerBudgetCommands!;
      expect(
        (await budget.setBudget(monthKey: '2027-01', amountCents: 300000)).ok,
        isTrue,
      );
      await send(restricted ? '帮我设置2027年1月的餐饮预算800元' : '帮我设置2027年1月的总预算800元');
      final data = (await budget.read()).data! as Map<String, dynamic>;
      expect(
        ((data['budgets'] as List).single as Map)['amountCents'],
        restricted ? 300000 : 80000,
      );
      if (restricted) expect(requests, isEmpty);
    });
    test('核对习惯频率并读回记录 $restricted', () async {
      await prepare(
        replies: [
          fixture.sseToolCall('h1', 'habit.add', {'name': '运动'}),
          fixture.sseText('完成'),
        ],
      );
      await send(restricted ? '给我设置一个每周运动三次的习惯' : '给我设置一个每天运动的习惯');
      final habits =
          (await c.read(toolServicesProvider).habitsCommands!.store.loadState())
              .habits;
      expect(habits.map((h) => h.name), restricted ? isEmpty : ['运动']);
    });
  }
  test('模型返回未知分类或错误金额时不写入', () async {
    await prepare(
      replies: [
        for (var i = 0; i < 2; i++)
          fixture.sseToolCall('wrong$i', 'ledger.budget.set', {
            'amount': 880,
            'month': '2027-01',
          }),
      ],
    );
    await send('帮我设置2027年1月的园艺预算880元');
    await send('帮我设置2027年1月的总预算800元');
    expect(requests, hasLength(2));
    final data =
        (await c.read(toolServicesProvider).ledgerBudgetCommands!.read()).data!
            as Map<String, dynamic>;
    expect(data['budgets'], isEmpty);
  });
  for (final words in ['帮我查询运动习惯', '我不添加运动习惯', '给我设置每礼拜运动一次的习惯']) {
    test('误报新增不保存 $words', () async {
      await prepare(
        replies: [
          fixture.sseToolCall('h', 'habit.add', {'name': '运动'}),
        ],
      );
      await send(words);
      expect(
        (await c.read(toolServicesProvider).habitsCommands!.store.loadState())
            .habits,
        isEmpty,
      );
    });
  }
  test('分组数字不能只保存末段', () async {
    await prepare(
      replies: [
        fixture.sseToolCall('a', 'ledger.add', {
          'amount': 200,
          'category': '餐饮',
        }),
      ],
    );
    await send('帮我记一笔午餐1,200元');
    expect(await c.read(toolServicesProvider).ledger.list(), isEmpty);
  });
  test('首次失败后重试按最后一次释放计时', () async {
    await prepare(failFirst: true);
    final user = (await send('重试前后计时')).first;
    final timing = modelCalls.timing(user.id)!;
    final first = timing[TurnStage.end]!;
    chat.retry(user.id);
    for (
      var i = 0;
      i < 200 &&
          c.read(chatControllerProvider).entries.first.status !=
              ChatStatus.done;
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(requests, hasLength(2));
    expect(timing.requests, 2);
    expect(timing[TurnStage.end], greaterThan(first));
    expect(
      timing[TurnStage.end],
      greaterThanOrEqualTo(timing[TurnStage.text]!),
    );
  });
  test('模型改错日期时不出待办确认', () async {
    await prepare(
      replies: [
        fixture.sseToolCall('t', 'todo.add', {
          'title': '领取物品',
          'dueDate': '后天',
          'dueTime': '16:00',
        }),
      ],
    );
    await send('麻烦你把明天下午四点领取物品加到待办里面去');
    expect(c.read(confirmationRegistryProvider).pending, isEmpty);
  });
  for (final tool in ['todo.add', 'todo.query']) {
    test('只追问或查询不能报已添加 $tool', () async {
      await prepare(
        replies: [fixture.sseToolCall('t', tool, {}), fixture.sseText('已添加待办')],
      );
      final entries = await send('麻烦你把领取物品加到待办里面去');
      expect(entries.map((e) => e.text).join(), contains('未确认成功'));
    });
  }
  for (final joint in [true, false]) {
    test('今日待办本地出卡，咨询不带工具 joint=$joint', () async {
      await prepare(
        routes: {if (joint) AiCapability.text: 'b::tools'},
        replies: [fixture.sseText('打开待办')],
      );
      final entries = await send('今天有哪些待办');
      expect(entries.last.card?.module.name, 'todo');
      expect(requests, isEmpty);
      await send('怎么设置待办提醒');
      expect(requests.single.body, isNot(contains('tools')));
    });
    test('昨晚餐费核对后按昨天入账 joint=$joint', () async {
      await prepare(routes: {if (joint) AiCapability.text: 'b::tools'});
      final rows = await send(joint ? '昨晚火锅 268' : '帮我把昨晚吃火锅的钱记一下，花了268');
      final repo = c.read(toolServicesProvider).ledger;
      expect(await repo.list(), isEmpty);
      expect(rows.last.localAnswer?.actions, contains('确认执行'));
      await chat.chooseLocal(rows.last.id, '确认执行');
      final item = (await repo.list()).single;
      final now = DateTime.now();
      expect(
        item.dateKey,
        DateTime(
          now.year,
          now.month,
          now.day - 1,
        ).toIso8601String().substring(0, 10),
      );
      expect(item.amountCents, 26800);
      expect(item.categoryName, '餐饮');
      expect(requests, isEmpty);
    });
  }
  Future<ChatEntry> speak(String words) async {
    final text = cleanVoiceText(words);
    expect(LocalCommand.transcript(text), text);
    await chat.sendVoice(
      VoiceSubmission(
        duration: const Duration(seconds: 5),
        result: Future.value(VoiceSubmissionResult.success(text)),
      ),
    );
    return c.read(chatControllerProvider).entries.last;
  }

  const meal = '今天下午吃饭花了二十块钱，帮我记一下。';
  const yesterdayMeal = '昨天下午吃饭花了二十块钱 你帮我记一下';
  test('口述昨天餐费后补充微信支付的，更新同一笔，只有新卡可保存', () async {
    await prepare();
    final repo = c.read(toolServicesProvider).ledger;
    final first = await speak(yesterdayMeal);
    final yesterday = todayIso(addDays(first.createdAt, -1));
    expect(first.localAnswer?.actions, contains('确认执行'));
    expect(first.text, contains(yesterday));
    expect(first.text, contains('20.00'));
    final updated = await speak('微信支付的');
    expect(updated.localAnswer?.actions, contains('确认执行'));
    expect(updated.text, contains('下午吃饭 · 微信支付'));
    expect(updated.text, contains(yesterday));
    await chat.chooseLocal(first.id, '确认执行');
    expect(await repo.list(), isEmpty);
    await chat.chooseLocal(updated.id, '确认执行');
    await chat.chooseLocal(updated.id, '确认执行');
    final record = (await repo.list()).single;
    expect(record.dateKey, yesterday);
    expect(record.amountCents, 2000);
    expect(record.direction, LedgerDirection.out);
    expect(record.categoryName, '餐饮');
    expect(record.note, '下午吃饭 · 微信支付');
    expect(record.source, RecordSource.voice);
    expect(requests, isEmpty);
  });

  test('口述支付方式只替换当前餐费的付款备注，拒绝否定和其他任务', () {
    final first = LocalCommand.meal(meal, DateTime(2027, 1, 1))!;
    final next = LocalCommand.followMeal([first], '微信支付的')!;
    expect(next.$2['note'], '下午吃饭 · 微信支付');
    final edited = LocalCommand.followMeal([next], '是用支付宝支付的。')!;
    expect(edited.$2['note'], '下午吃饭 · 支付宝支付');
    for (final text in ['不是微信支付的', '微信支付的吗', '微信支付的 再记一笔打车十元']) {
      expect(LocalCommand.followMeal([first], text), isNull, reason: text);
    }
    expect(LocalCommand.followMeal([first, first], '微信支付的'), isNull);
  });

  test('一口气说完付款方式和记账指令，跨年与分两次说得到相同的账目', () {
    final now = DateTime(2027, 1, 1);
    final text = cleanVoiceText('昨天下午吃饭花了二十块钱，微信支付的，你帮我记一下。');
    expect(LocalCommand.transcript(text), text);
    final combined = LocalCommand.meal(text, now)!;
    final first = LocalCommand.meal(yesterdayMeal, now)!;
    expect(combined.$2, LocalCommand.followMeal([first], '微信支付的')!.$2);
    expect(combined.$2['date'], '2026-12-31');
    expect(combined.$2['note'], '下午吃饭 · 微信支付');
  });

  for (final extra in [false, true]) {
    test('口述餐费一次出卡，核对后仅记一笔，补充支付方式和分类=$extra', () async {
      await prepare();
      final repo = c.read(toolServicesProvider).ledger;
      var card = await speak(meal);
      expect(card.localAnswer?.actions, contains('确认执行'));
      expect(card.text, contains('餐饮'));
      expect(card.text, contains('20.00'));
      expect(card.text, isNot(contains('支付方式')));
      if (extra) {
        final first = card;
        final second = await speak('微信');
        expect(second.text, contains('微信'));
        card = await speak('餐饮分类下');
        expect(card.text, contains('微信'));
        await chat.chooseLocal(first.id, '确认执行');
        await chat.chooseLocal(second.id, '确认执行');
        await speak('确认');
      }
      expect(await repo.list(), isEmpty);
      await chat.chooseLocal(card.id, '确认执行');
      await chat.chooseLocal(card.id, '确认执行');
      final record = (await repo.list()).single;
      expect(record.amountCents, 2000);
      expect(record.categoryName, '餐饮');
      expect(record.direction, LedgerDirection.out);
      expect(record.dateKey, todayIso());
      expect(record.source, RecordSource.voice);
      expect(record.note.contains('微信'), extra);
      expect(requests, isEmpty);
    });
  }
  test('取消后不再接续旧的餐费，单说支付方式或分类不能记账', () async {
    await prepare();
    final card = await speak(meal);
    await speak('取消');
    await chat.chooseLocal(card.id, '确认执行');
    for (final text in ['微信', '微信支付的', '餐饮分类下']) {
      expect((await send(text)).last.localAnswer, isNull);
    }
    expect(await c.read(toolServicesProvider).ledger.list(), isEmpty);
  });
  test('餐费解析保留日期和小数，拒绝否定、推测、疑问、两笔和错金额', () {
    final now = DateTime(2027, 1, 1);
    final row = LocalCommand.meal('昨天下午吃饭花了 20.59 元，帮我记一下。', now)!;
    expect(row.$2['amountFen'], 2059);
    expect(row.$2['date'], '2026-12-31');
    expect(LocalCommand.meal(yesterdayMeal, now)?.$2['date'], '2026-12-31');
    for (final (words, cents) in [
      ('帮我记一笔，下午吃饭花了二十块钱', 2000),
      ('记个账，午饭二十块五毛', 2050),
      ('我今天中午吃饭花了 20.59 元，给我记账', 2059),
      ('吃个饭花了32块五帮我记一下', 3250),
      ('吃饭花了十五元，帮我记一笔', 1500),
      ('请你帮我记一下，昨天下午吃饭花了二十块钱', 2000),
      ('昨天 下午吃饭花了20元，你 帮我 记一下', 2000),
    ]) {
      final text = cleanVoiceText(words);
      expect(LocalCommand.transcript(text), text, reason: words);
      expect(
        LocalCommand.meal(text, now)?.$2['amountFen'],
        cents,
        reason: words,
      );
    }
    for (final words in [
      '不要记今天下午吃饭花了二十块钱',
      '今天下午吃饭花了二十块钱别帮我记一下',
      '昨天下午吃饭花了二十块钱 你别帮我记一下',
      '昨天下午吃饭花了二十块钱 你帮我记一下吗',
      '昨天下午吃饭花了二十块钱 不是微信支付的 你帮我记一下',
      '昨天下午吃饭花了二十块钱 微信支付的 打车十元 你帮我记一下',
      '假如今天下午吃饭花了二十块钱，帮我记一下',
      '今天下午吃饭花了二十块钱吗',
      '今天下午吃饭花了二十块钱，打车十元，帮我记一下',
      '今天下午吃饭花了二十三四块钱，帮我记一下',
      '今天下午吃饭花了20.555元，帮我记一下',
      '今天下午吃饭花了20.5元五，帮我记一下',
      '昨晚早上吃饭花了二十块，帮我记一下',
      '明天下午吃饭花了二十块钱，帮我记一下',
    ]) {
      expect(LocalCommand.meal(words, now), isNull, reason: words);
      expect(LocalCommand.mealItem(words), isNull, reason: words);
    }
  });
  test('语音清理去掉问号后，即使命中餐费也不能自动写账', () async {
    await prepare();
    await speak('今天下午吃饭花了二十块钱？');
    expect(await c.read(toolServicesProvider).ledger.list(), isEmpty);
    expect(requests, isEmpty);
  });
  test('句尾记账同样支持交通等已有项目，不能漏掉第二笔', () async {
    await prepare();
    final repo = c.read(toolServicesProvider).ledger;
    final ride = await speak('打车花了二十块钱，你帮我记一下');
    expect(ride.localAnswer?.actions, contains('确认执行'));
    expect(await repo.list(), isEmpty);
    await chat.chooseLocal(ride.id, '确认执行');
    expect((await repo.list()).single.amountCents, 2000);
    expect((await repo.list()).single.categoryName, '交通');
    final two = await speak('午饭花了二十块钱，打车十元，帮我记一下');
    expect(two.text, contains('2 条记录'));
    expect(two.text, contains('30.00'));
    await chat.chooseLocal(two.id, '取消');
    expect(await repo.list(), hasLength(1));
    expect(requests, isEmpty);
  });
  test('只问餐费金额时保留昨天', () async {
    await prepare();
    expect((await send('帮我把昨晚吃火锅的钱记一下')).last.text, contains('多少元'));
    expect((await send('268元')).last.localAnswer?.actions, contains('确认执行'));
    expect(requests, isEmpty);
  });
  test('查询只开放账目读工具，拒绝模型私加写入', () async {
    await prepare(
      replies: [
        fixture.sseToolCall('bad', 'ledger.add', {
          'amount': 35,
          'category': '餐饮',
        }),
      ],
    );
    await send('帮我查看本月35元的支出');
    final tools = requests.single.body['tools'] as List;
    expect(tools, hasLength(2));
    expect(jsonEncode(tools), contains('ledger.query'));
    expect(jsonEncode(tools), contains('ledger.stats'));
    expect(await c.read(toolServicesProvider).ledger.list(), isEmpty);
  });
  for (final words in ['支持设置待办提醒吗', '可以删除笔记吗']) {
    test('合用时能力咨询不挂工具 $words', () async {
      await prepare(
        routes: {AiCapability.text: 'b::tools'},
        replies: [fixture.sseText('请查看说明')],
      );
      await send(words);
      expect(requests.single.body, isNot(contains('tools')));
    });
  }
  test('并列查询保留待办和账目工具', () async {
    await prepare(
      replies: [
        fixture.sseToolCall('t', 'todo.query', {'scope': 'today'}),
        fixture.sseToolCall('l', 'ledger.stats', {}),
        fixture.sseText('请看结果'),
      ],
    );
    final entries = await send('帮我查询今天待办和本月花销');
    expect(
      entries
          .where((e) => e.card?.status.name == 'ok')
          .map((e) => e.card?.module.name),
      containsAll(['todo', 'ledger']),
    );
  });
  test('两笔只返回后一笔不执行', () async {
    await prepare(
      replies: [
        fixture.sseToolCall('l', 'ledger.add', {
          'amount': 6,
          'direction': 'out',
          'category': '交通',
        }),
      ],
    );
    await send('记一笔午餐 35， 再记一笔打车 6');
    expect(await c.read(toolServicesProvider).ledger.list(), isEmpty);
  });
  test('礼貌请求查账仍投递给工具模型', () async {
    await prepare(
      replies: [
        fixture.sseToolCall('q', 'ledger.query', {}),
        fixture.sseText('请看卡片'),
      ],
    );
    final entries = await send('能帮我查看本月35元的支出吗');
    expect(requests.first.path, '/b/chat/completions');
    expect(
      entries.any(
        (e) => e.card?.module.name == 'ledger' && e.card?.status.name == 'ok',
      ),
      isTrue,
    );
  });
  test('调整组会仅需查和改', () async {
    await prepare(replies: [fixture.sseText('请确认时间')]);
    await send('帮我把下周日程里的项目评审挪到周四');
    final tools = requests.single.body['tools'] as List;
    expect(tools, hasLength(2));
    expect(jsonEncode(tools), contains('schedule.query'));
    expect(jsonEncode(tools), contains('schedule.update'));
  });
  test('单项检索不再请求总结', () async {
    await prepare();
    final result = await send('找一下充电器');
    expect(requests, hasLength(1));
    expect(result.any((e) => e.card != null), isTrue);
  });
  for (final moment in ['before', 'card', 'late']) {
    for (final words in ['算了，改成五点', '提前十分钟用闹钟提醒', '算了']) {
      test('单卡 $moment 接续 $words', () async {
        await prepare(
          replies: [
            fixture.sseToolCall('t', 'todo.add', {
              'title': '领取物品',
              'dueDate': '明天',
              'dueTime': '16:00',
              'reminderMode': 'atDeadline',
            }),
          ],
        );
        String? old, cardId;
        final sub = c.listen(chatControllerProvider, (_, state) {
          final card = state.entries
              .where((e) => e.card?.confirm != null)
              .firstOrNull;
          if (card == null || old != null) return;
          old = card.card!.confirm!.confirmationId;
          cardId = card.id;
          if (moment == 'card') scheduleMicrotask(() => chat.send(words));
        });
        final done = send('麻烦你把明天下午四点领取物品加到待办里面去');
        if (moment == 'before') chat.send(words);
        await done;
        if (moment == 'late') await send(words);
        await fixture.settle();
        sub.close();
        final cards = c
            .read(chatControllerProvider)
            .entries
            .where((e) => e.card != null);
        expect(cards.single.id, cardId);
        expect(await chat.confirmAndRun(old!), isFalse);
        expect(requests, hasLength(1));
        final pending = c.read(confirmationRegistryProvider).pending;
        if (words == '算了') {
          expect(pending, isEmpty);
          return;
        }
        final p = pending.single;
        expect(p.args['dueTime'], words.contains('五点') ? '17:00' : '16:00');
        if (words.contains('闹钟')) {
          expect(p.args['reminderChannel'], 'alarm');
          expect(p.args['reminderOffset'], '10m');
        }
        final saved = await Future.wait([
          chat.confirmAndRun(p.confirmationId),
          chat.confirmAndRun(p.confirmationId),
        ]);
        expect(saved.where((ok) => ok), hasLength(1));
        expect(
          (await c.read(toolServicesProvider).todo.list()).single.dueTime,
          p.args['dueTime'],
        );
      });
    }
  }

  test('只读续轮结束后仍可改唯一待办', () async {
    await prepare(
      replies: [
        fixture.sseToolCall('t', 'todo.add', {
          'title': '领取物品',
          'dueDate': '明天',
          'dueTime': '16:00',
          'reminderMode': 'atDeadline',
        }),
        fixture.sseToolCall('q', 'schedule.query', {'scope': 'upcoming'}),
        fixture.sseText('请核对'),
      ],
    );
    final entries = await send('麻烦你把明天下午四点领取物品加到待办里面去，再查一下未来七天的行程');
    expect(
      entries.any(
        (e) => e.card?.summary == '没有符合条件的日程' && e.card?.status.name == 'ok',
      ),
      isTrue,
    );
    await send('改成五点');
    expect(requests, hasLength(3));
    expect(
      c.read(confirmationRegistryProvider).pending.single.args['dueTime'],
      '17:00',
    );
  });
  test('扣住续轮可独立观察首卡和结束', () async {
    hold = Completer<void>();
    await prepare(
      replies: [
        fixture.sseToolCall('t1', 'todo.add', {
          'title': '领取物品',
          'dueDate': '明天',
          'dueTime': '16:00',
          'reminderMode': 'atDeadline',
        }),
        fixture.sseToolCall('again', 'todo.add', {
          'title': '领取物品',
          'dueDate': '明天',
          'dueTime': '16:00',
          'reminderMode': 'atDeadline',
        }),
      ],
    );
    final done = send('麻烦你把明天下午四点领取物品加到待办里面去，再查一下本周安排');
    for (var i = 0; i < 200 && requests.length < 2; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    final timing = modelCalls.timing(
      c.read(chatControllerProvider).entries.first.id,
    )!;
    expect(requests, hasLength(2));
    expect(timing.requests, 2);
    expect(timing[TurnStage.ready], isNotNull);
    expect(timing[TurnStage.card], isNotNull);
    expect(timing[TurnStage.end], isNull);
    final registry = c.read(confirmationRegistryProvider);
    final old = registry.pending.single.confirmationId;
    chat.send('改成五点');
    for (
      var i = 0;
      i < 100 && registry.pending.firstOrNull?.args['dueTime'] != '17:00';
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(registry.pending.single.args['dueTime'], '17:00');
    expect(await chat.confirmAndRun(old), isFalse);
    hold!.complete();
    hold = null;
    await done;
    expect(registry.pending.single.args['dueTime'], '17:00');
    expect(timing[TurnStage.ready], isNotNull);
    expect(
      timing[TurnStage.end],
      greaterThanOrEqualTo(timing[TurnStage.card]!),
    );
    expect(
      timing.bytes,
      requests.fold<int>(
        0,
        (sum, r) => sum + utf8.encode(jsonEncode(r.body)).length,
      ),
    );
  });

  for (final words in [
    '不要把这份资料发到网上',
    '仅在手机上处理',
    '请不要用云端',
    '禁止将此文件发送给第三方',
    '这份资料不出网',
    '只允许本地处理',
    '这份材料请勿发送到网络',
    '这段文字切勿离开本机',
    '这段语音不要传给服务器',
    '请不要用云服务处理这份文档',
    '请仅在我的手机上处理',
  ]) {
    test('明确拒绝外发，文档模型零请求 $words', () async {
      await prepare();
      final entries = await send(words, attachment: await file('PRIVATE_FILE'));
      expect(entries.last.text, contains('没有发送'));
      expect(requests, isEmpty);
      expect(store.readLog, isEmpty);
    });
  }

  test('失败消息选择仅本机重试，缓存请求及后续普通重试均不得外发', () async {
    await prepare(failFirst: true);
    final entries = await send('缓存重试测试');
    final user = entries.singleWhere((e) => e.role == ChatRole.user);
    expect(user.status, ChatStatus.failed);
    expect(requests, hasLength(1));
    c.read(privateModeProvider.notifier).setEnabled(true);
    for (var i = 0; i < 2; i++) {
      chat.retry(user.id);
      await fixture.settle();
      expect(c.read(privateModeProvider), isFalse);
      expect(
        c
            .read(chatControllerProvider)
            .entries
            .firstWhere((e) => e.id == user.id)
            .reason,
        contains('本机'),
      );
      expect(requests, hasLength(1));
    }
  });

  test('仅本机锁定当前消息及附件，自动复位后不会随下一条问题回放', () async {
    await prepare();
    c.read(privateModeProvider.notifier).setEnabled(true);
    await send('PRIVATE_WORDS', attachment: await file('PRIVATE_FILE'));
    expect(c.read(privateModeProvider), isFalse);
    expect(requests, isEmpty);
    expect(store.readLog, isEmpty);
    await send('下一条', attachment: await file('NEXT_FILE'));
    final wire = jsonEncode(requests.single.body);
    expect(wire, contains('NEXT_FILE'));
    expect(wire, isNot(contains('PRIVATE')));
  });

  for (final words in [
    '找一下充电器',
    '帮我算一下圆的面积',
    '帮我查一下如何提高睡眠质量',
    '请解释一下为什么今天消费更谨慎',
    '帮我记一下',
    '帮我算一下 2 加 3',
    '查一下上海天气',
    '今天消费为什么比以前更谨慎？',
  ]) {
    test('普通问答或本机意图不可切换到云端工具 $words', () async {
      await prepare(
        routes: {
          AiCapability.text: 'local::vl',
          AiCapability.intent: 'local::vl',
        },
      );
      await send(words);
      expect(requests, isEmpty);
      expect(store.readLog, isEmpty);
    });
  }

  for (final words in [
    '请总结我的笔记中关于出差的安排',
    '请根据我的笔记总结出差的安排',
    '请按笔记回答出差的安排',
    '我的笔记里记了什么出差计划',
  ]) {
    test('明确按笔记作答使用笔记模型 $words', () async {
      await prepare();
      await send(words);
      expect(requests.single.body['model'], 'notes');
      expect(jsonEncode(requests.single.body), contains(words));
    });
  }

  for (final words in ['请精简公告：周一营业。', '帮我复盘面试，我回答：添加了缓存。']) {
    test('本机专用任务与云端文档分配冲突，不发送正文或历史 $words', () async {
      await prepare(
        routes: {
          AiCapability.interview: 'local::vl',
          AiCapability.announcement: 'local::vl',
        },
      );
      await send('请阅读这份材料', attachment: await file('FIRST_FILE'));
      final entries = await send(words, attachment: await file('SECOND_FILE'));
      expect(entries.last.text, contains('分开'));
      expect(requests, hasLength(1));
      expect(jsonEncode(requests.single.body), isNot(contains('SECOND_FILE')));
    });
  }

  test('公告模型与 PDF 及图片分配一致，只发送新材料，不带历史或工具', () async {
    await prepare(
      routes: {
        AiCapability.announcement: 'b::scan',
        AiCapability.vision: 'b::scan',
      },
    );
    final image = await file('PAGE_MARKER', image: true);
    final pdf = ChatAttachment(
      kind: AttachmentKind.pdf,
      name: 'scan.pdf',
      bytes: image.bytes,
      totalPages: 1,
      pages: [AttachmentPage(path: image.path!, width: 1, height: 1)],
    );
    await send('上一轮问题', attachment: pdf);
    await send('请精简公告', attachment: pdf, second: image);
    final body = requests.last.body;
    expect(requests, hasLength(2));
    expect(body['model'], 'scan');
    expect(body, isNot(contains('tools')));
    final wire = jsonEncode(body);
    expect(wire, contains('精简稿'));
    expect(wire, isNot(contains('上一轮问题')));
    expect(
      base64Encode(utf8.encode('PAGE_MARKER')).allMatches(wire),
      hasLength(2),
    );
  });

  for (final docx in [true, false]) {
    test('模型窗口足够，文本和 DOCX 保留末尾 docx=$docx', () async {
      await prepare(window: 128000, threshold: 100000);
      final data = await file('HEADMARKER${'x' * 15000}TAILMARKER');
      await send(
        '请分析这份文件的末尾',
        attachment: docx
            ? data.copyWith(name: 'file.docx', kind: AttachmentKind.docx)
            : data,
      );
      final wire = jsonEncode(requests.single.body);
      expect(wire, contains('HEADMARKER'));
      expect(wire, contains('TAILMARKER'));
      expect(wire, contains('请分析这份文件的末尾'));
    });
  }

  test('用户主动选择末段，仅该段进入模型请求', () async {
    await prepare();
    await send(
      '分析日期，只读附件最后一段',
      attachment: await file('HEAD${'中' * 1600}TAIL'),
    );
    final wire = jsonEncode(requests.single.body);
    expect(wire, isNot(contains('HEAD')));
    expect(wire, contains('TAIL'));
    expect(wire, contains('共 3 段'));
  });

  for (final cancel in [true, false]) {
    test('笔记说明卡等待中改无关模型，取消整次请求=$cancel', () async {
      await prepare(sameDocument: true);
      await consent.resetAll();
      final commands = c.read(toolServicesProvider).notesCommands!;
      expect(
        (await commands.add(title: null, body: fixture.kSentinelJ1)).ok,
        isTrue,
      );
      chat.send('请总结我的笔记中关于体检日期的安排', attachments: [await file('NOTE_FILE')]);
      await fixture.settle();
      final card = c.read(chatControllerProvider).entries.last.card!;
      expect(
        card.disclosures.map((d) => d.text).join(),
        contains('仍会发送本次问题和附件'),
      );
      final current = c.read(modelPoolProvider);
      expect(
        await c
            .read(modelPoolProvider.notifier)
            .save(
              current.copyWith(
                assignments: {
                  ...current.assignments,
                  AiCapability.opener: 'local::vl',
                },
              ),
            ),
        isTrue,
      );
      chat.onCardAction(
        card.actions.singleWhere(
          (a) =>
              a.id == (cancel ? 'notes_egress_cancel' : 'notes_egress_allow'),
        ),
      );
      for (
        var i = 0;
        i < 100 && c.read(chatControllerProvider).processing;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await fixture.settle();
      expect(c.read(chatControllerProvider).processing, isFalse);
      if (cancel) {
        expect(requests, isEmpty);
        expect(store.readLog, isEmpty);
        expect(await consent.explainedCount(), 0);
      } else {
        expect(requests.single.body['model'], 'notes');
        expect(jsonEncode(requests.single.body), contains('NOTE_FILE'));
        expect(jsonEncode(requests.single.body), contains('SENJ1'));
      }
    });
  }

  test('冷启动后只发送同目标历史，其他服务、同服务其他模型与未知来源只留在本机', () async {
    await prepare();
    final providers = c.read(modelPoolProvider).providers;
    final history = c.read(chatHistoryProvider) as ChatHistoryWriter;
    String fingerprint(PoolProvider provider, String model) =>
        NotesEgressEndpoint(
          providerId: provider.id,
          baseUrl: provider.baseUrl,
          model: model,
        ).fingerprint;
    final rows = {
      'UNKNOWN_ORIGIN': null,
      'OTHER_PROVIDER': fingerprint(providers.last, 'chat'),
      'OTHER_MODEL': fingerprint(providers.first, 'notes'),
      'SAME_TARGET': fingerprint(providers.first, 'chat'),
    };
    for (final (index, row) in rows.entries.indexed) {
      await history.append(
        ChatHistoryEntry(
          id: 'row-$index',
          role: 'user',
          text: row.key,
          destination: row.value,
          createdAt: DateTime(2026, 10, 1, 10, index),
        ),
      );
    }
    await chat.initHistory();
    final entries = await send('接着上次聊吧');
    expect(entries.map((e) => e.text), containsAll(rows.keys));
    expect(requests.single.path, '/a/chat/completions');
    final wire = jsonEncode(requests.single.body);
    expect(wire, contains('SAME_TARGET'));
    expect(wire, contains('接着上次聊吧'));
    for (final forbidden in rows.keys.take(3)) {
      expect(wire, isNot(contains(forbidden)));
    }
  });

  for (final same in [false, true]) {
    test('笔记与文档目标${same ? "一致时仅发给授权方" : "不同时两家均不发送"}', () async {
      await prepare(sameDocument: same);
      final commands = c.read(toolServicesProvider).notesCommands!;
      expect(
        (await commands.add(title: null, body: fixture.kSentinelJ1)).ok,
        isTrue,
      );
      final entries = await send(
        '根据我的笔记总结体检日期',
        attachment: await file('DOCUMENT_MARKER'),
      );
      if (same) {
        expect(requests.single.path, '/a/chat/completions');
        expect(requests.single.body['model'], 'notes');
        final wire = jsonEncode(requests.single.body);
        expect(wire, contains('SENJ1'));
        expect(wire, contains('DOCUMENT_MARKER'));
        expect(wire, isNot(contains('fixture.txt')));
      } else {
        expect(requests, isEmpty);
        expect(store.readLog, isEmpty);
        expect(entries.last.text, contains('分开'));
      }
      expect(await consent.explainedCount(), 1);
    });
  }

  test('当轮附件与问题无法一起放入上下文，密钥和网络均不触碰', () async {
    await prepare(window: 1024, threshold: 800);
    final entries = await send('请检查文档', attachment: await file('中' * 4800));
    expect(
      entries.firstWhere((e) => e.role == ChatRole.user).reason,
      contains('分段'),
    );
    expect(requests, isEmpty);
    expect(store.readLog, isEmpty);
  });

  for (final phrase in ['先别记账，识别小票', '识别小票但不要记账']) {
    test('小票否定指令触发保护，未上传图片 $phrase', () async {
      await prepare();
      final entries = await send(
        phrase,
        attachment: await file('IMAGE_MARKER', image: true),
      );
      expect(requests, isEmpty);
      expect(store.readLog, isEmpty);
      expect(entries.last.text, contains('未记账'));
    });
  }

  test('小票只发给专用视觉模型，不附工具声明，收到识别结果仍需确认', () async {
    await prepare();
    final entries = await send(
      '识别小票',
      attachment: await file('IMAGE_MARKER', image: true),
    );
    final request = requests.single;
    expect(request.path, '/b/chat/completions');
    expect(request.body['model'], 'receipt');
    expect(request.body, isNot(contains('tools')));
    expect(
      jsonEncode(request.body),
      contains(base64Encode(utf8.encode('IMAGE_MARKER'))),
    );
    expect(entries.last.text, contains('确认后保存'));
    expect(entries.last.text, contains('13.25'));
    final timing = modelCalls.timing(
      entries.lastWhere((e) => e.role == ChatRole.user).id,
    )!;
    expect(timing[TurnStage.card], isNotNull);
    await chat.chooseLocal(entries.last.id, '确认执行');
    expect(
      timing[TurnStage.confirm],
      greaterThanOrEqualTo(timing[TurnStage.card]!),
    );
    expect(timing[TurnStage.saved], isNotNull);
  });

  for (final question in [
    '为什么良好的习惯有助于控制体重？',
    '今天消费为什么比以前更谨慎？',
    '帮我算一下 2 加 3',
    '帮我查一下如何提高睡眠质量',
    '帮我找一下天气预报',
  ]) {
    test('普通问题只交给文字模型 $question', () async {
      await prepare();
      await send(question);
      expect(requests.single.path, '/a/chat/completions');
      expect(requests.single.body['model'], 'chat');
      expect(requests.single.body, isNot(contains('tools')));
    });
  }

  test('分配不同模型时，本机待办改口不出网，也不尝试创建独立闹钟', () async {
    await prepare();
    await send('明天下午四点提醒我领取物品');
    final entries = await send('就是让你设置待办 然后待办设置闹钟 提前十分钟');
    expect(entries.last.text, contains('15:50 闹钟响铃'));
    expect(requests, isEmpty);
    final pending = c.read(confirmationRegistryProvider).pending.single;
    expect(pending.toolId, 'todo.add');
    expect(pending.args['reminderChannel'], 'alarm');
    expect(pending.args['reminderOffset'], '10m');
    expect(pending.args['dueTime'], '16:00');
  });

  test('模型创建的单条待办确认卡能本机续接，忽略无依据的权限否认', () async {
    await prepare(
      replies: [
        fixture.sseToolCall('todo1', 'todo.add', {
          'title': '领取物品',
          'dueDate': '明天',
          'dueTime': '16:00',
          'reminderMode': 'atDeadline',
        }),
        fixture.sseText('当前对话没有待办写入或闹钟设置权限。'),
      ],
    );
    final initial = await send('麻烦你把明天下午四点领取物品加到待办里面去');
    expect(requests, hasLength(1));
    expect(initial.any((e) => e.text.contains('没有待办写入')), isFalse);
    final registry = c.read(confirmationRegistryProvider);
    final old = registry.pending.single.confirmationId;
    await send('提前十分钟用闹钟提醒');
    final entries = await send('算了，改成五点');
    expect(entries.last.text, contains('17:00 领取物品'));
    expect(entries.last.text, contains('16:50 闹钟响铃'));
    expect(registry.pending.single.args['reminderChannel'], 'alarm');
    expect(await chat.confirmAndRun(old), isFalse);
    expect(requests, hasLength(1));
  });

  for (final words in [
    '麻烦你把取快递加到我的待办里面，周五日落前叫我',
    '帮我把下周日程里的项目评审挪到周四',

    '帮我把这周的采购支出记到另一笔账单',
    '麻烦你把门锁的说明写进备忘录',
    '我想查一下睡眠记录里最晚入睡的一天',
    '把水果保质期改到下周五',
    '把上个月体重记录里最早的那条删掉',

    '帮我暂停上个月新增的订阅服务',
    '帮我找一下每天早上的定时任务',
  ]) {
    test('跨业务口语交给工具模型且不能虚构权限 $words', () async {
      await prepare(replies: [fixture.sseText('当前对话没有写入权限，请手动设置。')]);
      final entries = await send(words);
      expect(requests.single.body['model'], 'tools');
      expect(requests.single.body['tools'], isNotEmpty);
      expect(entries.last.text, contains('没有执行操作'));
      expect(entries.last.text, isNot(contains('权限')));
      expect(c.read(confirmationRegistryProvider).pending, isEmpty);
    });
  }
  for (final words in ['怎么设置待办提醒', '请解释一下日程和闹钟的区别', '如果设置预算会怎样', '他说要修改笔记']) {
    test('讨论不向独立工具模型发送 $words', () async {
      await prepare();
      await send(words);
      expect(requests.single.body['model'], 'chat');
      expect(requests.single.body, isNot(contains('tools')));
      expect(jsonEncode(requests.single.body), isNot(contains('没有业务工具权限')));
    });
  }

  test('工具首轮和结果回填都发给工具模型，文字模型零请求', () async {
    await prepare();
    await send('找一下充电器，再比较两条记录');
    expect(requests, hasLength(2));
    for (final request in requests) {
      expect(request.path, '/b/chat/completions');
      expect(request.body['model'], 'tools');
      expect(request.body['tools'], isNotEmpty);
    }
    final rows = (requests.last.body['messages']! as List<Object?>)
        .cast<Map<String, Object?>>();
    expect(
      rows.singleWhere((r) => r['role'] == 'tool')['tool_call_id'],
      'first',
    );
    expect(
      rows.singleWhere((r) => r['role'] == 'user')['content'],
      '找一下充电器，再比较两条记录',
    );
  });

  for (final (words, target) in [
    ('帮我复盘面试，我当时回答：缓存可以减少数据库读取次数。', 'interview'),
    ('请精简公告：本店将于周一上午十点重新营业。', 'announcement'),
    ('请提取偏好：我想吃清淡些。', 'extract'),
  ]) {
    test('专用任务 $target 仅收到当次材料，普通文字模型不接收专用请求', () async {
      await prepare();
      await send('给我讲一个关于海边的故事');
      await send(words);
      expect(requests, hasLength(2));
      expect(requests.first.path, '/a/chat/completions');
      expect(requests.first.body['model'], 'chat');
      expect(requests.first.body, isNot(contains('tools')));
      expect(requests.last.path, '/b/chat/completions');
      final body = requests.last.body;
      expect(body['model'], target);
      expect(jsonEncode(body), isNot(contains('海边的故事')));
      final rows = (body['messages']! as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(rows.singleWhere((m) => m['role'] == 'user')['content'], words);
      expect(body, isNot(contains('tools')));
      if (target == 'extract') expect(rows.first['content'], contains('JSON'));
    });
  }

  for (final mix in [false, true]) {
    test(mix ? 'PDF 与照片的分配冲突时不投递' : '单独 PDF 使用扫描件模型，不切换为图片模型', () async {
      await prepare();
      final page = await file('PAGE_MARKER', image: true);
      final pdf = ChatAttachment(
        kind: AttachmentKind.pdf,
        name: 'scan.pdf',
        bytes: page.bytes,
        totalPages: 1,
        pages: [AttachmentPage(path: page.path!, width: 1, height: 1)],
      );
      final entries = await send(
        '总结这份材料',
        attachment: pdf,
        second: mix ? page : null,
      );
      if (mix) {
        expect(requests, isEmpty);
        expect(store.readLog, isEmpty);
        expect(entries.last.text, contains('分开'));
      } else {
        expect(requests.single.path, '/b/chat/completions');
        expect(requests.single.body['model'], 'scan');
        expect(
          jsonEncode(requests.single.body),
          contains(base64Encode(utf8.encode('PAGE_MARKER'))),
        );
      }
    });
  }

  test('旧版显式云端选择与默认 272/200 迁移后原问题完整到达', () async {
    await prepare(window: 272, threshold: 200, old: true);
    final question = '问题' * 420;
    await send(question);
    final request = requests.single;
    expect(request.path, '/a/chat/completions');
    expect(request.body['model'], 'chat');
    final rows = (request.body['messages']! as List<Object?>)
        .cast<Map<String, Object?>>();
    expect(rows.singleWhere((r) => r['role'] == 'user')['content'], question);
  });
}
