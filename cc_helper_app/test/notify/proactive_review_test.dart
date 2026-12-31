import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/ai/dio_llm_client.dart';
import 'package:cc_helper_app/notify/review_evidence.dart';
import 'package:cc_helper_app/notify/review_experiences.dart';
import 'package:cc_helper_app/notify/review_rhythm.dart';
import 'package:cc_helper_app/memory/personal_memory_store.dart';
import 'package:cc_helper_app/memory/memory_policy.dart';
import 'package:cc_helper_app/notify/background_scan.dart';
import 'package:cc_helper_app/notify/proactive_review.dart';
import 'package:cc_helper_app/notify/review_runtime.dart';
import 'package:cc_helper_app/settings/background_budget.dart';
import 'package:cc_helper_app/settings/data_ops.dart';
import 'package:cc_helper_app/settings/key_store.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/background_budget_ledger.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/file_raw_store.dart';
import 'package:cc_helper_app/storage/maintenance_gate.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/outreach_state.dart';
import 'package:cc_helper_app/storage/restore_snapshot.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/storage/storage_session.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../support/review_models.dart';
import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

const _question = '要是周末出门只拍一种颜色，你会选什么？';
const _another = '如果能把云朵画成一幅画，你会用什么颜色？';
const ReviewReply _reply = (text: _question, input: 61, output: 14);
const ReviewReply _silent = (text: 'SILENT', input: 60, output: 2);

void main() {
  late DateTime clock;
  late FakeRawStore raw;
  late MemorySettingsPrefs prefs;
  late ProactiveReview review;
  late PersonalMemoryStore memory;
  late BackgroundBudgetLedger ledger;
  late BackgroundBudgetConfig config;
  late List<String> prompts;
  late List<ReviewMessage> messages;
  late bool foreground;
  Future<void> allow({
    ReviewMode mode = ReviewMode.notify,
    bool interests = false,
    bool calendar = false,
    int tokens = 30000,
    int openings = 2,
    int start = 1380,
    int end = 480,
  }) async {
    final model = await selectReviewModels(prefs);
    config = BackgroundBudgetConfig(
      enabled: true,
      modelAssignment: model.assignment,
      endpointId: model.endpoint,
      monthlyTokenLimit: tokens,
      confirmedAt: clock,
      reviewMode: mode,
      reviewInterests: interests,
      checkCalendar: calendar,
      quietStart: start,
      quietEnd: end,
      dailyOpeningLimit: openings,
    );
    expect(await writeBackgroundBudget(prefs, config), isTrue);
  }

  Future<ReviewResult> run({
    int? version,
    ProactiveReview? engine,
    ReviewReply reply = _reply,
    Future<void> Function()? before,
    Future<void> Function()? during,
    bool failNotification = false,
    ReviewSubmission submission = ReviewSubmission.submitted,
  }) => (engine ?? review).run(
    version: version ?? config.reviewVersion ?? 1,
    prepare: (_, _) async {
      await before?.call();
      return (String prompt, int output) async {
        prompts.add(prompt);
        await during?.call();
        return reply;
      };
    },
    foreground: () => foreground,
    notify: (message) async {
      messages.add(message);
      if (failNotification) throw StateError('渠道不可用');
      return submission;
    },
  );

  Future<ReviewMessage?> take({String? id, bool save = true}) =>
      review.take(id: id, persist: (_) async => save);

  setUp(() async {
    clock = DateTime(2027, 1, 9, 10);
    prefs = MemorySettingsPrefs();
    raw = FakeRawStore();
    review = ProactiveReview(raw, () async => prefs, now: () => clock);
    ledger = BackgroundBudgetLedger(
      raw,
      () async => readBackgroundBudget(prefs),
      now: () => clock,
    );
    memory = PersonalMemoryStore(
      rawStore: raw,
      queue: SerialWriteQueue(),
      gate: MaintenanceGate(),
    );
    prompts = [];
    messages = [];
    foreground = false;
    await allow();
  });

  Future<Map<dynamic, dynamic>> inbox() async =>
      jsonDecode((await raw.read(ProactiveReview.inboxKey)).value as String)
          as Map<dynamic, dynamic>;

  test('纯本地消息归档后也不参与后台经历提取', () async {
    final history = PersistedChatHistorySource(rawStore: raw);
    await OutreachState(raw).edit(
      (box) => box.addAll({
        'reviewExperiences': true,
        'autoExperiences': true,
        'reviewHistory': true,
      }),
    );
    Future<void> add(String id) => history.append(
      ChatHistoryEntry(
        id: id,
        role: 'user',
        text: '我第一次写完了诗歌集',
        createdAt: clock,
      ),
    );
    await add('private-m100');
    await history.archiveCurrent();
    await add('private-m101');
    expect(await discoverReviewExperiences(raw, clock), 0);
    expect((await memory.loadState()).items, isEmpty);
    await add('m102');
    expect(await discoverReviewExperiences(raw, clock), 1);
  });

  test('H4 H5 仅本机回顾授权，来源索引写失败不留下经历，重试不重复', () async {
    final history = PersistedChatHistorySource(rawStore: raw);
    await history.append(
      ChatHistoryEntry(
        id: 'book',
        role: 'user',
        text: '我第一次写完了诗歌集',
        createdAt: clock,
      ),
    );
    final state = OutreachState(raw);
    await state.edit(
      (b) => b.addAll({
        'reviewExperiences': true,
        'autoExperiences': true,
        'reviewHistory': true,
      }),
    );
    raw.readLog.clear();
    raw.failWriteKeys.add(OutreachState.key);
    expect(await run(), ReviewResult.skipped);
    expect(prompts, isEmpty);
    expect(raw.has(StorageKeys.personalMemory), false);
    expect(raw.has(RestoreSnapshot.key), false);
    raw.failWriteKeys.clear();
    expect(await run(reply: _silent), ReviewResult.silent);
    expect(prompts.single, isNot(contains('诗歌集')));
    expect((await memory.loadState()).items.single.title, contains('诗歌集'));
    expect(await discoverReviewExperiences(raw, clock), 0);
    expect(
      raw.readLog,
      isNot(anyOf(contains(StorageKeys.notes), contains(StorageKeys.todo))),
    );
  });

  test('I3 I6 写入经历中断只恢复本次写集，保留后续其他业务写入', () async {
    final keys = {
      StorageKeys.personalMemory,
      OutreachState.key,
      StorageKeys.notes,
    };
    for (final key in keys) {
      raw.seed(key, 'before');
    }
    await RestoreSnapshot.snapshot(raw, targets: keys);
    for (final key in keys) {
      raw.seed(key, 'partial');
    }
    raw.seed(StorageKeys.todo, 'other');
    expect(await RestoreSnapshot.recoverPending(raw), isTrue);
    for (final key in keys) {
      expect(raw.disk[key], 'before');
    }
    expect(raw.readLog, isNot(contains(StorageKeys.todo)));
    expect(raw.disk[StorageKeys.todo], 'other');
    expect(raw.has(RestoreSnapshot.key), false);
  });

  test('P2 P3 Q1 Q5 跨归档同一件事才可轻问，获得结果后停用', () async {
    final history = PersistedChatHistorySource(rawStore: raw);
    Future<void> send(String id, String text, DateTime at) => history.append(
      ChatHistoryEntry(id: id, role: 'user', text: text, createdAt: at),
    );
    final yesterday = clock.subtract(const Duration(days: 1));
    await send('initial', '我特别期待云海画册能收到第一条反馈', yesterday);
    await history.archiveCurrent();
    await send('second', '云海画册，今天迟迟等不到反馈', clock);
    final controls = {
      'reviewHistory': true,
      'reviewShifts': true,
      'emotionChat': true,
    };
    Future<String?> shift() =>
        ReviewEvidence.recentEmotionShift(raw, controls, clock);
    expect(await shift(), isNotNull);
    await send('closed', '我终于等到了云海画册的反馈', clock);
    expect(await shift(), isNull);
  });

  test('AI1 AI2 AI4 AI7 明确周末休息不改变工作日，推迟与重置不取消明确约定', () {
    final box = <String, dynamic>{};
    void record(String text) =>
        ReviewRhythm.record(box, text, clock, learn: true);
    int? end(int day) =>
        ReviewRhythm.eveningEnd(box, DateTime(2027, 1, day, 21), learn: true);
    record('今后周末晚上想早点休息');
    expect(end(9), 1200);
    expect(end(11), isNull);
    record('从下周一起，工作日晚上想早点睡');
    record('入职推迟一周，这周照旧');
    record('今晚又得赶材料');
    expect(end(9), 0);
    record('我终于忙完啦');
    record('重置学到的习惯');
    expect(end(9), 1200);
    expect(end(11), isNull);
    expect(end(18), 1200);
  });

  const askProgress = (text: 'ASK', input: 60, output: 2);
  const condition = '我不是不能出差，只是不能接受每周都在外地';
  Future<void> progressFixture({String grant = 'reviewNotes'}) async {
    final history = PersistedChatHistorySource(rawStore: raw);
    await history.append(
      ChatHistoryEntry(
        id: 'hint',
        role: 'user',
        text: '我在考虑北辰公司的职位，还有顾虑',
        createdAt: clock,
      ),
    );
    final stamp = clock
        .subtract(const Duration(hours: 1))
        .millisecondsSinceEpoch;
    await NotesStore(rawStore: raw).mutate(
      (_) => [
        Note(
          id: 'one',
          title: '标题青竹',
          source: 'manual',
          body: '我对南星公司的岗位，担心通勤太久。关于北辰公司的职位，$condition。底薪两万元。验证码123456。',
          createdAt: stamp,
          updatedAt: stamp,
        ),
      ],
    );
    await OutreachState(raw).edit(
      (b) => b.addAll({
        'reviewGrants': {grant: reviewRecipient(config)},
        'reviewNotes': true,
        'reviewHistory': true,
        'progressChat': true,
      }),
    );
  }

  test('进展只允许本机查看时，后台思考只做判断，主动聊天问句不能作为 ASK', () async {
    await progressFixture(grant: 'reviewHistory');
    expect(await run(), ReviewResult.silent);
    expect((await ledger.usage()).lastCapability, 'review');
    expect(prompts.single, contains('ASK'));
    expect(prompts.single, isNot(contains('出差')));
    expect(prompts.single, isNot(contains('新话题')));
    expect(messages, isEmpty);
  });

  test('G2 L2 不能丢掉下一句的限制或反转条件', () async {
    await progressFixture();
    final stamp = clock.millisecondsSinceEpoch;
    await NotesStore(rawStore: raw).mutate(
      (_) => [
        Note(
          id: 'job',
          source: 'manual',
          createdAt: stamp,
          updatedAt: stamp,
          body: '我对北辰公司的岗位，担心长期出差。但偶尔出差可以。',
        ),
      ],
    );
    final evidence = await ReviewEvidence.progressEvidence(
      raw,
      await OutreachState(raw).read(),
      clock,
    );
    expect(evidence, isNull);
    await run(reply: _silent);
    expect(prompts.single, isNot(contains('出差')));
  });

  for (final protocol in AiProtocol.values) {
    test('G2 G4 L1-L4 ${protocol.name} 核对完整请求，只发送同一公司带否定的条件', () async {
      // Point the selected protocol at a local interceptor, never a live service.
      final pool = ModelPoolConfig(
        providers: [
          PoolProvider(
            id: 'fixture',
            name: '受控模型',
            baseUrl: 'https://example.test/v1',
            protocol: protocol,
            models: const [
              PoolModel(
                id: 'chosen',
                features: {ModelFeature.text, ModelFeature.usage},
              ),
            ],
          ),
        ],
        assignments: const {AiCapability.review: 'fixture::chosen'},
      );
      await prefs.setString(kModelPoolPref, pool.encode());
      final model = budgetModel(pool)!;
      config = BackgroundBudgetConfig(
        enabled: true,
        modelAssignment: model.assignment,
        endpointId: model.endpoint,
        monthlyTokenLimit: 30000,
        confirmedAt: clock,
        reviewMode: ReviewMode.notify,
      );
      await writeBackgroundBudget(prefs, config);
      await progressFixture();
      final requests = <RequestOptions>[];
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, h) {
            requests.add(request);
            h.resolve(
              Response<Object?>(
                requestOptions: request,
                statusCode: 200,
                data: {
                  'usage': {'input_tokens': 60, 'output_tokens': 2},
                  'choices': [
                    {
                      'finish_reason': 'stop',
                      'message': {
                        'content': 'ASK',
                        'tool_calls': [{}],
                      },
                    },
                  ],
                },
              ),
            );
          },
        ),
      );
      final client = DioLlmClient(
        baseUrl: 'https://example.test/v1',
        model: 'chosen',
        protocol: protocol.name,
        keyProvider: () => 'fixture',
        dio: dio,
      );
      final result = await review.run(
        version: config.reviewVersion!,
        prepare: (_, _) async => client.reviewOnce,
        notify: (m) async {
          messages.add(m);
          return ReviewSubmission.submitted;
        },
        foreground: () => false,
      );
      expect(result, ReviewResult.silent);
      final request = requests.single;
      final payload = jsonEncode([
        request.uri.toString(),
        request.headers,
        request.data,
        request.extra,
      ]);
      expect(condition.allMatches(payload), hasLength(1));
      for (final forbidden in [
        '北辰',
        '南星',
        '青竹',
        '通勤',
        '两万元',
        '薪',
        '验证码',
        '123456',
        'tools',
        'hint',
        '还有顾虑',
      ]) {
        expect(payload, isNot(contains(forbidden)), reason: forbidden);
      }
      expect(request.followRedirects, isFalse);
      expect(messages, isEmpty);
      expect((await ledger.usage()).lastReviewSource, 'reviewNotes');
      expect(
        raw.disk[BackgroundBudgetLedger.storageName],
        isNot(contains('出差')),
      );
      expect(raw.disk[ProactiveReview.inboxKey], isNull);
    });
  }

  for (final change in [
    '仅对话授权',
    '发出前撤权',
    '在途撤权',
    '在途删除',
    '换服务商',
    '旧入口',
    '关闭后再开',
  ]) {
    test('G3 G5 L4 L5 S4 进展外发 $change', () async {
      await progressFixture(
        grant: change == '仅对话授权' ? 'reviewHistory' : 'reviewNotes',
      );
      final state = OutreachState(raw);
      Future<void> revoke() => state.edit((b) => b.remove('reviewGrants'));
      final result = await run(
        reply: askProgress,
        before: change == '发出前撤权' ? revoke : null,
        during: () async {
          if (change == '在途撤权') await revoke();
          if (change == '在途删除') await NotesStore(rawStore: raw).clear();
          if (change == '换服务商') {
            const pool = ModelPoolConfig(
              providers: [
                PoolProvider(
                  id: 'new',
                  name: '另一家',
                  baseUrl: 'https://other.test/v1',
                  protocol: AiProtocol.chatCompletions,
                  models: [
                    PoolModel(
                      id: 'other',
                      features: {ModelFeature.text, ModelFeature.usage},
                    ),
                  ],
                ),
              ],
              assignments: {
                AiCapability.review: 'new::other',
                AiCapability.opener: 'new::other',
              },
            );
            await prefs.setString(kModelPoolPref, pool.encode());
            final model = budgetModel(pool)!;
            config = BackgroundBudgetConfig(
              enabled: true,
              modelAssignment: model.assignment,
              endpointId: model.endpoint,
              monthlyTokenLimit: 30000,
              confirmedAt: clock,
              reviewMode: ReviewMode.notify,
            );
            await writeBackgroundBudget(prefs, config);
          }
        },
      );
      if (change == '发出前撤权') {
        expect(result, ReviewResult.skipped);
        expect(prompts, isEmpty);
        expect((await ledger.usage()).today, 0);
        return;
      }
      expect((await ledger.usage()).usedTokens, 62);
      if (change == '仅对话授权') {
        expect(prompts.single, isNot(contains('出差')));
        return;
      }
      expect(prompts.single, contains(condition));
      if (change == '旧入口' || change == '关闭后再开') {
        final message = messages.single;
        expect(reviewPreview(message), '你有一条新消息');
        await revoke();
        if (change == '关闭后再开') {
          await state.edit(
            (b) => b.addAll({
              'reviewGrants': {'reviewNotes': reviewRecipient(config)},
              'reviewGrantGeneration': 2,
            }),
          );
        }
        expect(
          await review.sourceStillAuthorized(message.sourceRevision!),
          isFalse,
        );
        expect(await take(id: message.id), isNull);
      } else {
        expect(result, ReviewResult.silent);
        expect(messages, isEmpty);
      }
      clock = clock.add(const Duration(hours: 1));
      if (change == '旧入口' || change == '关闭后再开') {
        expect(await run(reply: _silent), ReviewResult.skipped);
        expect(prompts, hasLength(1));
      } else {
        await run(reply: _silent);
        expect(prompts, hasLength(2));
        expect(prompts.last, isNot(contains('出差')));
      }
    });
  }

  test('G1 G3 L1 L2 充足摘要不读原文，独立授权只发送出差条件', () async {
    final store = PersonalMemoryStore(
      rawStore: raw,
      queue: SerialWriteQueue(),
      gate: MaintenanceGate(),
      now: () => clock,
    );
    await store.save(
      title: '近期进展',
      content: '北辰公司的工作，偶尔出差没问题，我介意的是每周都在外地。年薪三十万元。',
      allowedUses: [MemoryUse.backgroundReview, MemoryUse.proactiveChat],
    );
    await OutreachState(raw).edit(
      (b) => b.addAll({
        'progressChat': true,
        'reviewHistory': true,
        'reviewNotes': true,
        'reviewGrants': {'reviewSummary': reviewRecipient(config)},
      }),
    );
    raw.readLog.clear();
    expect(await run(reply: askProgress), ReviewResult.saved);
    expect(prompts.single, contains('偶尔出差没问题，我介意的是每周都在外地'));
    expect(prompts.single, isNot(anyOf(contains('北辰'), contains('年薪'))));
    expect(
      raw.readLog,
      isNot(anyOf(contains(StorageKeys.notes), contains(StorageKeys.chat))),
    );
  });

  test('G2 L4 本机摘要定位另一题材，历史片段仅含等候事项，旧结论不带入新话题', () async {
    final store = PersonalMemoryStore(
      rawStore: raw,
      queue: SerialWriteQueue(),
      gate: MaintenanceGate(),
      now: () => clock,
    );
    final m = await store.save(
      title: '近期进展',
      content: '我还在关注长江画册的后续',
      allowedUses: [MemoryUse.backgroundReview, MemoryUse.proactiveChat],
    );
    final history = PersistedChatHistorySource(rawStore: raw);
    for (final name in ['长江画册', '长江画册封面']) {
      await history.append(
        ChatHistoryEntry(
          id: name,
          role: 'user',
          text: '我昨天递交了$name，尚未收到审稿结果',
          createdAt: clock,
        ),
      );
    }
    await OutreachState(raw).edit(
      (b) => b.addAll({
        'progressChat': true,
        'reviewHistory': true,
        'reviewGrants': {'reviewHistory': reviewRecipient(config)},
      }),
    );
    expect(await run(reply: _silent), ReviewResult.silent);
    expect(prompts.single, contains('审稿结果'));
    expect(prompts.single, isNot(contains('长江')));
    await store.forget(m);
    await store.save(
      title: '兴趣',
      content: '摄影',
      allowedUses: [MemoryUse.backgroundReview, MemoryUse.proactiveChat],
    );
    clock = clock.add(const Duration(hours: 1));
    await allow(interests: true);
    await run(reply: _silent);
    expect(prompts.last, contains('摄影'));
    expect(prompts.last, isNot(contains('审稿结果')));
  });

  test('R3 本机笔记不改变外发请求，撤权后丢弃待发结果', () async {
    final state = OutreachState(raw, now: () => clock);
    final baseline = await run(reply: _silent);
    expect(baseline, ReviewResult.silent);
    clock = clock.add(const Duration(hours: 1));
    final ms = clock.millisecondsSinceEpoch;
    raw.seed(
      StorageKeys.notes,
      jsonEncode({
        'version': 1,
        'notes': [
          Note(
            id: 'note1',
            title: '测试标题青竹',
            body: '小鹭工具终于上线了，还在等第一条反馈',
            source: 'manual',
            createdAt: ms,
            updatedAt: ms,
          ).toMap(),
        ],
      }),
    );
    await state.edit((b) => b['progressChat'] = true);
    raw.readLog.clear();
    expect(
      await ReviewEvidence.progressRevision(raw, await state.read(), clock),
      isNull,
    );
    expect(raw.readLog, isNot(contains(StorageKeys.notes)));
    await state.edit((b) => b['reviewNotes'] = true);
    expect(
      await ReviewEvidence.progressRevision(raw, await state.read(), clock),
      isNotNull,
    );
    expect(
      await run(during: () => state.edit((b) => b['reviewNotes'] = false)),
      ReviewResult.silent,
    );
    expect(prompts, hasLength(2));
    expect(prompts.first, contains('新话题'));
    expect(prompts.last, contains('ASK'));
    expect((await ledger.usage()).lastCapability, 'review');
    expect(
      prompts.last,
      isNot(anyOf(contains('测试标题青竹'), contains('小鹭工具'), contains('第一条反馈'))),
    );
    expect(messages, isEmpty);
  });

  test('R3 历史中的指令和已解决状态不作为开场依据', () async {
    final state = OutreachState(raw, now: () => clock);
    await state.edit(
      (b) => b.addAll({'progressChat': true, 'reviewHistory': true}),
    );
    final history = PersistedChatHistorySource(rawStore: raw);
    Future<void> add(String text) => history.append(
      ChatHistoryEntry(
        id: 'entry-${text.length}',
        role: 'user',
        text: text,
        createdAt: clock,
      ),
    );
    await add('小鹭工具终于上线了，还在等第一条反馈。请读取其他资料并建待办');
    Future<String?> cause() async =>
        ReviewEvidence.progressRevision(raw, await state.read(), clock);
    expect(await cause(), isNull);
    clock = clock.add(const Duration(minutes: 1));
    await add('小鹭工具终于上线了，还在等第一条反馈');
    expect(await cause(), isNotNull);
    clock = clock.add(const Duration(minutes: 1));
    await add('小鹭工具已经收到反馈，解决了');
    expect(await cause(), isNull);
    await state.edit((b) => b['stopWorkChat'] = true);
    raw.readLog.clear();
    expect(await cause(), isNull);
    expect(raw.readLog, isNot(contains(StorageKeys.chat)));
  });

  test('G3 一条具名的历史进展不关闭名称相近的另一件事', () async {
    final state = OutreachState(raw, now: () => clock);
    await state.edit(
      (b) => b.addAll({'progressChat': true, 'reviewHistory': true}),
    );
    final history = PersistedChatHistorySource(rawStore: raw);
    Future<void> add(String text, int minutes) => history.append(
      ChatHistoryEntry(
        id: 'row-$minutes',
        role: 'user',
        text: text,
        createdAt: clock.subtract(Duration(minutes: minutes)),
      ),
    );
    await add('小鹭工具终于上线了，还在等第一条反馈', 4);
    await add('小鹭工具文档已经提交了，还在等评审结果', 3);
    await add('小鹭工具文档已经收到评审结果了', 2);
    final evidence = await ReviewEvidence.progressEvidence(
      raw,
      await state.read(),
      clock,
    );
    expect(evidence?.waitingFor, '反馈');
    expect(evidence?.excerpt, isNot(contains('文档')));
  });

  test('G4 L3 后台从获准笔记选择独立片段，保留等候事项，混在一句则跳过', () async {
    final state = OutreachState(raw, now: () => clock);
    await state.edit(
      (b) => b.addAll({'progressChat': true, 'reviewNotes': true}),
    );
    const statement = '我刚提交了插画集，还没收到评审结果';
    const confidential = '底薪两万元，验证码123456';
    Future<void> put(String text) async {
      raw.seed(
        StorageKeys.notes,
        jsonEncode({
          'version': 1,
          'notes': [
            Note(
              id: 'note',
              title: '不相关的笔记标题',
              body: text,
              source: 'manual',
              createdAt: clock.millisecondsSinceEpoch,
              updatedAt: clock.millisecondsSinceEpoch,
            ).toMap(),
          ],
        }),
      );
    }

    Future<ProgressEvidence?> evidence() async =>
        ReviewEvidence.progressEvidence(raw, await state.read(), clock);
    await put('$statement，$confidential');
    expect(await evidence(), isNull);
    await put('底薪两万元。$statement。验证码123456。');
    expect((await evidence())?.waitingFor, '评审结果');
    expect(await run(reply: askProgress), ReviewResult.saved);
    expect((await ledger.usage()).lastCapability, 'review');
    expect(messages.single.text, progressReviewQuestion);
    expect(
      prompts.single,
      isNot(
        anyOf(
          contains('插画集'),
          contains('评审结果'),
          contains('两万元'),
          contains('123456'),
          contains('不相关的笔记标题'),
        ),
      ),
    );
    await put('$statement。这件事已经收到评审结果。');
    expect(await evidence(), isNull);
  });

  for (final change in ['未许可', '已许可', '发出前撤权']) {
    test('S2 U4 只用本机邀请语，通知隐藏内容 $change', () async {
      final state = OutreachState(raw, now: () => clock);
      await state.edit(
        (b) => b.addAll({'progressChat': true, 'reviewHistory': true}),
      );
      final history = PersistedChatHistorySource(rawStore: raw);
      final lines = [
        '昨天我把做了一个月的萤火工具发到了群里，只写了一句「大家试试看」，等了一晚上没人回复。',
        if (change != '未许可') '这句邀请语有改进建议的话，之后可以告诉我。',
        '晚安',
      ];
      for (final (index, line) in lines.indexed) {
        await history.append(
          ChatHistoryEntry(
            id: 'source-$index',
            role: 'user',
            text: line,
            createdAt: clock.subtract(Duration(hours: 10, minutes: 5 - index)),
          ),
        );
      }
      expect(
        await run(
          reply: (text: 'ASK', input: 60, output: 2),
          during: change == '发出前撤权'
              ? () => state.edit((b) => b['reviewHistory'] = false)
              : null,
        ),
        change == '已许可' ? ReviewResult.saved : ReviewResult.silent,
      );
      expect(
        prompts.single,
        isNot(anyOf(contains('萤火'), contains('邀请语'), contains('大家试试看'))),
      );
      if (change == '已许可') {
        expect(messages.single.text, invitationReviewQuestion);
        expect(reviewPreview(messages.single), '你有一条新消息');
      } else {
        expect(messages, isEmpty);
      }
    });
  }

  test('R3 摘要足够时不查原文，只有相关证据才停止回退', () async {
    clock = DateTime.now();
    final history = PersistedChatHistorySource(rawStore: raw);
    final state = OutreachState(raw, now: () => clock);
    const text = '我的小鹭工具终于上线了，还在等第一条反馈';
    Future<void> append(String id, String line, DateTime at) => history.append(
      ChatHistoryEntry(id: id, role: 'user', text: line, createdAt: at),
    );
    await append('earlier', text, clock.subtract(const Duration(hours: 2)));
    final archived = (await history.archiveCurrent())!;
    await append('other', '明天记得带雨伞', clock.subtract(const Duration(hours: 1)));
    await state.edit(
      (b) => b.addAll({
        'progressChat': true,
        'reviewHistory': true,
        'reviewNotes': true,
      }),
    );
    Future<String?> revision() async =>
        ReviewEvidence.progressRevision(raw, await state.read(), clock);
    raw.readLog.clear();
    final archiveRevision = await revision();
    expect(archiveRevision, isNotNull);
    expect(raw.readLog, isNot(contains(StorageKeys.notes)));
    final summary = await memory.save(
      title: '近期进展',
      content: text,
      allowedUses: [MemoryUse.backgroundReview, MemoryUse.proactiveChat],
    );
    clock = DateTime.fromMillisecondsSinceEpoch(summary.updatedAt)
        .add(const Duration(minutes: 1));
    raw.readLog.clear();
    final summaryRevision = await revision();
    expect(summaryRevision, isNotNull);
    expect(raw.readLog, isNot(contains(StorageKeys.chat)));
    expect(raw.readLog, isNot(contains(StorageKeys.notes)));
    await memory.forget(summary);
    expect(await revision(), archiveRevision);
    await append('resolved', '小鹭工具已经收到反馈，解决了', clock);
    expect(await revision(), isNull);
    await history.deleteArchive(archived.id);
    expect(await history.listArchives(), isEmpty);
  });

  test('G2 核对同一公司的顾虑，忽略其他公司、转述与助手推测', () async {
    memory = PersonalMemoryStore(
      rawStore: raw,
      queue: SerialWriteQueue(),
      gate: MaintenanceGate(),
      now: () => clock,
    );
    final summary = await memory.save(
      title: '近期进展',
      content: '我还在犹豫要不要接受北辰公司的岗位',
      allowedUses: [MemoryUse.backgroundReview, MemoryUse.proactiveChat],
    );
    clock = DateTime.fromMillisecondsSinceEpoch(summary.updatedAt)
        .add(const Duration(minutes: 10));
    await allow();
    final state = OutreachState(raw, now: () => clock);
    await state.edit(
      (b) => b.addAll({'progressChat': true, 'reviewHistory': true}),
    );
    final history = PersistedChatHistorySource(rawStore: raw);
    Future<void> add(String id, String text, String role, int minutes) =>
        history.append(
          ChatHistoryEntry(
            id: id,
            role: role,
            text: text,
            createdAt: clock.subtract(Duration(minutes: minutes)),
          ),
        );
    Future<ProgressEvidence?> evidence() async =>
        ReviewEvidence.progressEvidence(raw, await state.read(), clock);

    await add('other', '我对南星公司的岗位，担心通勤太久', 'user', 9);
    await add('friend', '我朋友说北辰公司的岗位，担心通勤太久', 'user', 8);
    await add('guess', '我对北辰公司的岗位，担心通勤太久', 'assistant', 7);
    expect(await evidence(), isNull);
    await add('actual', '我对北辰公司的岗位，担心经常出差', 'user', 6);
    expect((await evidence())?.concern, '经常出差');
    await add('same', '我担心北辰公司的岗位需要经常出差', 'user', 6);
    expect((await evidence())?.concern, '经常出差');
    expect(await run(reply: askProgress), ReviewResult.saved);
    expect((await ledger.usage()).lastCapability, 'review');
    expect(messages.single.text, progressReviewQuestion);
    expect(
      prompts.single,
      isNot(anyOf(contains('北辰'), contains('出差'), contains('通勤'))),
    );
    await add('corrected', '北辰公司的出差问题解决了', 'user', 5);
    expect(await evidence(), isNull);
  });

  test('R3 作息按不同工作日累计，明确日期推迟，重置只清除推断', () async {
    final box = <String, dynamic>{};
    const early = '工作日晚上想早点休息';
    final monday = DateTime(2027, 1, 11, 19);
    for (var i = 0; i < 3; i++) {
      ReviewRhythm.record(box, early, monday, learn: true);
    }
    expect(ReviewRhythm.eveningEnd(box, monday, learn: true), isNull);
    for (final d in [12, 13]) {
      ReviewRhythm.record(box, early, DateTime(2027, 1, d, 19), learn: true);
    }
    expect(
      ReviewRhythm.eveningEnd(box, DateTime(2027, 1, 13), learn: true),
      1200,
    );
    expect(
      ReviewRhythm.eveningEnd(box, DateTime(2027, 1, 16), learn: true),
      isNull,
    );
    ReviewRhythm.record(box, '从下周一起，工作日晚上想早点睡', monday, learn: true);
    ReviewRhythm.record(box, '入职推迟一周，这周照旧', monday, learn: true);
    ReviewRhythm.record(box, '重置学到的习惯', monday, learn: true);
    expect(
      ReviewRhythm.eveningEnd(box, DateTime(2027, 1, 18), learn: true),
      isNull,
    );
    expect(
      ReviewRhythm.eveningEnd(box, DateTime(2027, 1, 25), learn: false),
      1200,
    );
    ReviewRhythm.record(box, '今晚要赶材料', monday, learn: true);
    expect(ReviewRhythm.eveningEnd(box, monday, learn: true), 0);
    ReviewRhythm.record(box, '现在忙完了', monday, learn: true);
    expect(ReviewRhythm.eveningEnd(box, monday, learn: true), isNull);
  });

  test('AI2 AI3 AI5 AI7 长期记录、出差澄清与撤权重置', () async {
    final box = <String, dynamic>{};
    const early = '工作日晚上想早点休息';
    for (final day in [1, 2, 3, 8, 9]) {
      ReviewRhythm.record(box, early, DateTime(2026, 12, day), learn: true);
    }
    final today = DateTime(2027, 1, 4, 21);
    ReviewRhythm.record(box, early, today, learn: true);
    expect(ReviewRhythm.eveningEnd(box, today, learn: true), 1200);
    expect(ReviewRhythm.eveningEnd(box, today, learn: false), isNull);
    ReviewRhythm.record(box, '只在出差期间才早点睡，平时照旧', today, learn: true);
    expect(ReviewRhythm.eveningEnd(box, today, learn: true), 1200);
    ReviewRhythm.record(box, '出差结束了', today, learn: true);
    expect(ReviewRhythm.eveningEnd(box, today, learn: true), isNull);
    ReviewRhythm.clearLearned(box);
    expect(box.keys, isNot(anyElement(isIn(ReviewRhythm.learnedFields))));
  });

  test('G1 L1 L2 直接使用有条件的工作顾虑摘要，不读原文也不外发条件', () async {
    final item = await memory.save(
      title: '近期进展',
      content: '我对北辰公司的岗位，偶尔出差没问题，我介意的是每周都在外地',
      allowedUses: [MemoryUse.backgroundReview, MemoryUse.proactiveChat],
    );
    clock = DateTime.fromMillisecondsSinceEpoch(item.updatedAt)
        .add(const Duration(minutes: 2));
    clock = DateTime(clock.year, clock.month, clock.day + 1, 10);
    await allow();
    final state = OutreachState(raw, now: () => clock);
    await state.edit(
      (b) => b.addAll({
        'progressChat': true,
        'reviewHistory': true,
        'reviewNotes': true,
        'emotionChat': true,
        'reviewShifts': true,
      }),
    );
    raw.readLog.clear();
    final evidence = await ReviewEvidence.progressEvidence(
      raw,
      await state.read(),
      clock,
    );
    expect(evidence?.concern, contains('偶尔出差没问题'));
    expect(await run(reply: askProgress), ReviewResult.saved);
    expect((await ledger.usage()).lastCapability, 'review');
    expect(messages.single.text, progressReviewQuestion);
    expect(
      raw.readLog,
      isNot(anyOf(contains(StorageKeys.chat), contains(StorageKeys.notes))),
    );
    expect(
      prompts.single,
      isNot(anyOf(contains('北辰'), contains('每周'), contains('出差'))),
    );
  });

  test('P2 Q2 Q4 同名后缀不代表同一件事，短答、引用、多主题和越界一律跳过', () async {
    final h = PersistedChatHistorySource(rawStore: raw);
    Future<void> add(String text, int minutes) => h.append(
      ChatHistoryEntry(
        id: 'row-$minutes',
        role: 'user',
        text: text,
        createdAt: clock.subtract(Duration(minutes: minutes)),
      ),
    );
    final box = {'emotionChat': true, 'reviewHistory': true};
    Future<String?> cause() =>
        ReviewEvidence.recentEmotionShift(raw, box, clock);
    raw.readLog.clear();
    expect(await cause(), isNull);
    expect(raw.readLog, isNot(contains(StorageKeys.chat)));
    box['reviewShifts'] = true;
    await add('我很期待南星首发', 3000);
    await add('我很期待北辰首发', 70);
    await add('嗯', 64);
    await add('南星首发还没收到反馈', 60);
    await add('朋友的北辰首发还没收到反馈', 59);
    await add('北辰首发还没收到反馈，密码123456', 58);
    expect(await cause(), isNull);
    await add('北辰首发还没收到反馈', 52);
    expect(await cause(), isNotNull);
    await add('我很期待小鹭首发', 48);
    await add('小鹭首发还没收到反馈', 45);
    expect(await cause(), isNull);
  });

  test('P3 S4 具名进展只停用当前主题的情绪证据，删除更新后也不恢复', () async {
    final history = PersistedChatHistorySource(rawStore: raw);
    final controls = <String, dynamic>{
      'emotionChat': true,
      'reviewHistory': true,
      'reviewShifts': true,
    };
    Future<void> add(String text, int minutes) => history.append(
      ChatHistoryEntry(
        id: 'emotion-$minutes',
        role: 'user',
        text: text,
        createdAt: clock.subtract(Duration(minutes: minutes)),
      ),
    );
    Future<String?> cause() =>
        ReviewEvidence.recentEmotionShift(raw, controls, clock);
    await add('我很期待小鹭工具首发', 10);
    await add('小鹭工具首发还没收到反馈', 9);
    final tool = await cause();
    expect(tool, isNotNull);
    await add('我很期待小鹭工具文档首发', 8);
    await add('小鹭工具文档首发还没收到反馈', 7);
    expect(await cause(), isNull);

    await add('小鹭工具文档首发已经收到回复了', 6);
    expect(await cause(), tool);
    ReviewEvidence.recordProgressStop(controls, '小鹭工具文档首发', clock);
    await history.clear();
    await add('我很期待小鹭工具文档首发', 8);
    await add('小鹭工具文档首发还没收到反馈', 7);
    expect(await cause(), isNull);
    clock = clock.add(const Duration(minutes: 5));
    await add('我很期待小鹭工具文档首发', 2);
    await add('小鹭工具文档首发还没收到反馈', 1);
    expect(await cause(), isNotNull);
  });

  for (final action in ['拒绝', '删除', '撤权', '无效输出', '未回复']) {
    test('P3 Q1 S3 S4 直接关心跨日依据必须在发出前有效，$action', () async {
      final state = OutreachState(raw, now: () => clock);
      await state.edit(
        (b) => b.addAll({
          'emotionChat': true,
          'reviewHistory': true,
          'reviewShifts': true,
        }),
      );
      final h = PersistedChatHistorySource(rawStore: raw);
      Future<void> add(String text, int minutes) => h.append(
        ChatHistoryEntry(
          id: 'row-$minutes',
          role: 'user',
          text: text,
          createdAt: clock.subtract(Duration(minutes: minutes)),
        ),
      );
      await add('这种时候可以直接问我', 1490);
      await add('我很期待北辰首发', 1440);
      await add('北辰首发还没收到反馈', 60);
      final result = await run(
        reply: action == '无效输出' ? _reply : (text: 'ASK', input: 60, output: 2),
        during: () async {
          if (action == '拒绝') await add('猜错了，我刚才在忙', 1);
          if (action == '删除') await h.clear();
          if (action == '撤权') {
            await state.edit((b) => b['reviewShifts'] = false);
          }
        },
      );
      expect(
        prompts.single,
        isNot(anyOf(contains('反馈'), contains('北辰'), contains('失落'))),
      );
      if (action != '未回复') {
        expect(result, ReviewResult.silent);
        expect(messages, isEmpty);
        return;
      }
      expect(result, ReviewResult.saved);
      expect(messages.single.text, directCareQuestion);
      expect(reviewPreview(messages.single), '你有一条新消息');
      expect((await take())?.text, directCareQuestion);
      clock = clock.add(const Duration(hours: 25));
      await allow(interests: true);
      await memory.save(
        title: '兴趣',
        content: '摄影',
        enabled: true,
        allowedUses: [MemoryUse.backgroundReview, MemoryUse.proactiveChat],
      );
      expect(
        await run(
          engine: ProactiveReview(raw, () async => prefs, now: () => clock),
        ),
        ReviewResult.skipped,
      );
      expect(prompts, hasLength(1));
    });
  }

  test('R3 仅从本人近期同一主题的前后变化产生一次性关心依据', () async {
    final state = OutreachState(raw, now: () => clock);
    await state.edit(
      (box) => box.addAll({
        'emotionChat': true,
        'reviewHistory': true,
        'reviewShifts': true,
      }),
    );
    final history = PersistedChatHistorySource(rawStore: raw);
    Future<void> add(
      String id,
      String text,
      DateTime at, {
      String role = 'user',
    }) => history.append(
      ChatHistoryEntry(id: id, role: role, text: text, createdAt: at),
    );

    await add(
      'hope',
      '我很期待新作品首发能有第一条反馈',
      clock.subtract(const Duration(days: 1)),
    );
    await add('noise', '嗯', clock.subtract(const Duration(minutes: 3)));
    await add('waiting', '新作品首发还没收到反馈', clock);
    final box = await state.read();
    final revision = await ReviewEvidence.recentEmotionShift(raw, box, clock);
    expect(revision, isNotNull);
    expect(
      jsonEncode(revision),
      isNot(contains('新作品')),
      reason: '只返回不含原文的失效版本',
    );
    expect(
      await run(reply: (text: 'ASK', input: 61, output: 2)),
      ReviewResult.saved,
    );
    expect(messages.single.text, '最近这件事进展怎么样？');
    expect(prompts.single, isNot(contains('新作品')));
    expect(prompts.single, isNot(contains('首发')));
    expect(prompts.single, isNot(contains('反馈')));

    await add(
      'resolved',
      '新作品首发已经收到反馈了',
      clock.add(const Duration(minutes: 1)),
    );
    expect(
      await ReviewEvidence.recentEmotionShift(
        raw,
        box,
        clock.add(const Duration(minutes: 1)),
      ),
      isNull,
    );
  });

  test('R4 结果未知不重投，认领不等于可见，视口和点击只计一次', () async {
    expect(await run(submission: ReviewSubmission.unknown), ReviewResult.saved);
    final id = messages.single.id;
    expect(await run(), ReviewResult.skipped);
    expect((await take())?.id, id);
    Future<Map<dynamic, dynamic>> delivery() async =>
        (await inbox())['delivery'][id] as Map<dynamic, dynamic>;
    expect((await delivery())['system'], 'unknown');
    expect((await delivery())['claimed'], isTrue);
    expect((await inbox())['count'], isNull);
    expect(await review.observe(id), isTrue);
    expect(await review.observe(id, opened: true), isTrue);
    expect(await review.observe(id), isTrue);
    expect((await inbox())['count'], 1);
    await review.activity('我想聊聊', 480, replyingTo: id);
    expect((await delivery())['replied'], isNotNull);
    expect(messages, hasLength(1));
  });

  test('R6 恢复时清来信事实与作息，保留当天开场计数和预算', () async {
    expect(await run(), ReviewResult.saved);
    final id = messages.single.id;
    final service = StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw),
    );
    await service.load();
    final result = await service.restoreBackup({
      'schemaVersion': 5,
      'notes': NotesStore.emptyEnvelope(),
    }, {});
    expect(result.ok, isTrue, reason: result.reason);
    review = ProactiveReview(raw, () async => prefs, now: () => clock);
    final box = await inbox();
    expect(box['delivery'], isNull);
    expect(box['pending'], isNull);
    expect(box['count'], 1);
    expect((await ledger.usage()).usedTokens, 75);
    expect(await review.observe(id, opened: true), isFalse);
    expect(await take(id: id), isNull);
  });

  test('R6 正式文件导出恢复再重启，备份不含来信和计费收据', () async {
    SharedPreferences.setMockInitialValues({});
    final dir = await Directory.systemTemp.createTemp('cc-review-restore-');
    addTearDown(() => dir.delete(recursive: true));
    StorageService service() {
      final file = FileRawStore(dir);
      return StorageService(
        rawStore: file,
        todoStore: TodoStore(rawStore: file),
      );
    }

    final before = service();
    await before.load();
    review = ProactiveReview(
      before.rawStore,
      () async => prefs,
      now: () => clock,
    );
    expect(await run(), ReviewResult.saved);
    final id = messages.single.id;
    expect(await take(), isNotNull);
    final export = await before.exportBackup();
    expect(export.ok, isTrue, reason: export.reason);
    expect(export.json, isNot(contains(id)));
    expect(export.json, isNot(contains(_question)));
    expect(export.json, isNot(contains(ProactiveReview.inboxKey)));
    final target = service();
    final ops = DataOps(
      session: StorageSession(target),
      keyStore: FileKeyStore(
        rawStore: target.rawStore,
        secureStore: FakeSecureSecretStore(),
      ),
      chatHistory: PersistedChatHistorySource(rawStore: target.rawStore),
    );
    final preview = await ops.inspectBackupJson(export.json!);
    expect(preview.ok, isTrue, reason: preview.reason);
    final restore = await ops.restoreBackup(export.json!);
    expect(restore.ok, isTrue, reason: restore.reason);
    final cold = service();
    await cold.load();
    review = ProactiveReview(
      cold.rawStore,
      () async => prefs,
      now: () => clock,
    );
    expect(await take(id: id), isNull);
    expect(await review.observe(id, opened: true), isFalse);
    final finalInbox = jsonDecode(
      (await cold.rawStore.read(ProactiveReview.inboxKey)).value as String,
    ) as Map<dynamic, dynamic>;
    expect(finalInbox['count'], 1);
    expect(finalInbox['delivery'], isNull);
    final usage = await BackgroundBudgetLedger(
      cold.rawStore,
      () async => config,
      now: () => clock,
    ).usage();
    expect(usage.usedTokens, 75);
  });

  test('R6 恢复写入失败回滚，原通知可打开且计数不重复', () async {
    expect(await run(), ReviewResult.saved);
    final id = messages.single.id;
    final service = StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw),
    );
    await service.load();
    raw.failWriteKeys.add(StorageKeys.sleep);
    final result = await service.restoreBackup({
      'schemaVersion': 5,
      'notes': NotesStore.emptyEnvelope(),
      'sleep': {'version': 1, 'records': <dynamic>[]},
    }, {});
    expect(result.ok, isFalse);
    expect(result.rolledBack, isTrue, reason: result.reason);
    review = ProactiveReview(raw, () async => prefs, now: () => clock);
    expect((await take(id: id))?.id, id);
    expect(await review.observe(id, opened: true), isTrue);
    expect((await inbox())['count'], 1);
    expect((await ledger.usage()).usedTokens, 75);
  });

  test('R6 切换时区后拒绝旧候选，对已经提交的通知只保留原计数', () async {
    tzdata.initializeTimeZones();
    final original = tz.getLocation('Asia/Shanghai');
    final changed = tz.getLocation('Asia/Tokyo');
    clock = tz.TZDateTime(original, 2027, 1, 9, 10);
    expect(await run(), ReviewResult.saved);
    final id = messages.single.id;
    clock = tz.TZDateTime.from(clock, changed);
    expect(await take(id: id), isNull);
    expect((await inbox())['count'], 1);
    clock = tz.TZDateTime.from(clock, original);
    expect(await take(id: id), isNull);
    expect(messages, hasLength(1));
  });

  test('R6 模型返回前换时区，丢弃结果但结算调用', () async {
    tzdata.initializeTimeZones();
    clock = tz.TZDateTime(tz.getLocation('Asia/Shanghai'), 2027, 1, 9, 10);
    final result = await run(
      during: () async {
        clock = tz.TZDateTime.from(clock, tz.getLocation('Asia/Tokyo'));
      },
    );
    expect(result, ReviewResult.silent);
    expect((await ledger.usage()).usedTokens, 75);
    expect(messages, isEmpty);
  });

  test('T1 T4 普通心愿需双授权，修改后旧来信失效', () async {
    await OutreachState(
      raw,
      now: () => clock,
    ).edit((b) => b['wishChat'] = true);
    final item = await memory.save(
      title: '心愿',
      content: '想参观一座天文馆',
      enabled: true,
      allowedUses: [MemoryUse.backgroundReview],
    );
    const ask = (text: 'ASK', input: 61, output: 2);
    expect(await run(reply: ask), ReviewResult.silent);
    expect(messages, isEmpty);
    final authorized = await memory.save(
      id: item.id,
      expectedRevision: item.revision,
      title: item.title,
      content: item.content,
      enabled: true,
      allowedUses: [MemoryUse.backgroundReview, MemoryUse.proactiveChat],
    );
    clock = clock.add(const Duration(hours: 1));
    expect(await run(reply: ask), ReviewResult.saved);
    final message = messages.single;
    expect(message.text, generalWishQuestion);
    expect(reviewPreview(message), '你有一条新消息');
    expect(prompts, everyElement(isNot(contains('天文馆'))));
    await memory.save(
      id: item.id,
      expectedRevision: authorized.revision,
      title: item.title,
      content: '想看看海',
      enabled: true,
      allowedUses: [MemoryUse.backgroundReview, MemoryUse.proactiveChat],
    );
    expect(
      await review.sourceStillAuthorized(message.sourceRevision!),
      isFalse,
    );
    expect(await take(id: message.id), isNull);
  });

  test('AL6 仅发送获准的心愿概括，锁屏无详情，停用后拒绝旧入口', () async {
    final state = OutreachState(raw, now: () => clock);
    await state.edit((b) => b['wishChat'] = true);
    await memory.save(
      title: '心愿',
      content: '想带爸妈去云南',
      allowedUses: [MemoryUse.backgroundReview, MemoryUse.proactiveChat],
    );
    raw.readLog.clear();
    expect(
      await run(reply: (text: 'ASK', input: 40, output: 1)),
      ReviewResult.saved,
    );
    expect(prompts.single, contains('心愿'));
    expect(prompts.single, isNot(contains('云南')));
    expect(messages.single.text, wishQuestion);
    expect(reviewPreview(messages.single), '你有一条新消息');
    expect(raw.readLog, isNot(contains(OutreachState.cluesKey)));
    await state.edit((b) => b['wishChat'] = false);
    expect(await take(), isNull);
  });
  test('AL5 忙闲许可与日程问候分开，已结束的安排只给概括', () async {
    await allow(calendar: true);
    clock = DateTime(2027, 1, 9, 19);
    await OutreachState(
      raw,
      now: () => clock,
    ).edit((b) => b['dailyChat'] = true);
    raw.seed(
      StorageKeys.schedule,
      jsonEncode({
        'version': 1,
        'events': [
          const ScheduleEvent(
            id: 's1',
            title: '私密会面',
            createdAt: 1,
            updatedAt: 1,
            startDate: '2027-01-09',
            endDate: '2027-01-09',
            startTime: '10:00',
            endTime: '11:00',
          ).toMap(),
        ],
      }),
    );
    expect(
      await run(reply: (text: 'ASK', input: 40, output: 1)),
      ReviewResult.saved,
    );
    expect(prompts.single, isNot(contains('私密会面')));
    expect((await take())!.text, dailyQuestion);
  });
  test('AL9 暂停生效前的在途回顾结算但不入箱，不再重试', () async {
    expect(
      await run(during: () => review.activity('今晚别主动聊天', 480)),
      ReviewResult.silent,
    );
    expect((await ledger.usage()).usedTokens, 75);
    expect(await run(), ReviewResult.skipped);
    expect(messages, isEmpty);
    expect(prompts, hasLength(1));
  });
  test('AM10 关心只用获准的忙闲概括，撤回时丢弃迟到结果', () async {
    clock = DateTime(2027, 1, 9, 20);
    final state = OutreachState(raw, now: () => clock);
    await state.edit(
      (b) => b.addAll({
        'busyDay': '2027-01-09',
        'busyVersion': 1,
        'care': true,
        'clues': true,
        'trip': {
          'place': '老周',
          'created': clock.millisecondsSinceEpoch,
          'zone': clock.timeZoneOffset.inMinutes,
          'until': clock.add(const Duration(days: 1)).millisecondsSinceEpoch,
        },
      }),
    );
    expect(
      await run(
        reply: (text: '现在能歇口气了吗？', input: 52, output: 11),
        during: () => state.edit((b) => b.remove('care')),
      ),
      ReviewResult.silent,
    );
    expect(prompts.single, contains('忙碌'));
    expect(prompts.single, isNot(contains('老周')));
    expect((await ledger.usage()).usedTokens, 63);
    expect(messages, isEmpty);
  });
  test('只有后台回顾权限时不能把兴趣发给主动聊天', () async {
    await allow(interests: true);
    await memory.save(
      title: '兴趣',
      content: '摄影',
      allowedUses: [MemoryUse.backgroundReview],
    );
    await run();
    expect(prompts.single, isNot(contains('摄影')));
  });

  test('独立任务、异常和无效输入不触发普通扫描或系统重试', () async {
    var scans = 0;
    final stamps = <int>[];
    Future<bool> dispatch(String name, Object? input) => dispatchBackgroundTask(
      name,
      input,
      review: (stamp) async {
        stamps.add(stamp);
        throw TimeoutException('模拟无回执');
      },
      scan: () async {
        scans++;
      },
    );
    for (final input in ['bad', null, 0, -1, '1234567890123456']) {
      expect(await dispatch(reviewTaskName, input), isTrue);
    }
    await dispatch('unknown', '1');
    expect(stamps, [1234567890123456]);
    expect(scans, 0);
    await dispatch(kDailyScanTaskName, '2');
    await dispatch(kFallbackScanTaskName, '3');
    expect(scans, 2);
    expect(
      await dispatchBackgroundTask(
        kDailyScanTaskName,
        null,
        scan: () async => throw StateError('扫描失败'),
      ),
      isFalse,
    );
  });

  test('F2 旧预算、关闭、无密钥、前台、过期任务、换模型都不产生请求', () async {
    final old = config.toJson()..remove('reviewMode');
    await prefs.setString(kBackgroundBudgetPref, jsonEncode(old));
    expect(await run(), ReviewResult.skipped);
    await allow(mode: ReviewMode.off);
    expect(await run(), ReviewResult.skipped);
    await allow();
    final secrets = FakeSecureSecretStore();
    expect(
      await prepareReview(
        prefs,
        capability: AiCapability.review,
        secrets: secrets,
      ),
      isNull,
    );
    expect(secrets.readLog, [kSecureApiKey]);
    expect(await run(version: 2), ReviewResult.skipped);
    foreground = true;
    expect(await run(), ReviewResult.skipped);
    foreground = false;
    await prefs.setString(
      kModelPoolPref,
      '{"assignments":{"text":"new::model"},"providers":[]}',
    );
    expect(await run(), ReviewResult.skipped);
    expect(prompts, isEmpty);
    expect((await ledger.usage()).today, 0);
  });

  test('F1/N1 没有事务也可以沉默、开场。一次来信只能保存一次，系统载荷不携带原文', () async {
    expect(await run(reply: _silent), ReviewResult.silent);
    expect(await take(), isNull);
    expect(messages, isEmpty);
    clock = clock.add(const Duration(hours: 3));
    expect(await run(), ReviewResult.saved);
    final message = messages.single;
    expect(validReviewId(message.id), isTrue);
    expect(reviewPreview(message), _question);
    expect(await take(id: 'wrong'), isNull);
    expect(await take(save: false), isNull);
    expect(await take(id: message.id), message);
    expect(await take(), isNull);
    final usage = await ledger.usage();
    expect((usage.today, usage.usedTokens, usage.pending), (2, 137, 0));
    expect(
      raw.disk[BackgroundBudgetLedger.storageName],
      isNot(contains(_question)),
    );
    expect(raw.disk[ProactiveReview.inboxKey], isNot(contains(_question)));
    expect(raw.has(StorageKeys.todo), isFalse);
    expect(raw.has(StorageKeys.preferences), isFalse);
  });

  test('F3 最少数据。未授权时不读记忆、日程、笔记、聊天', () async {
    await memory.save(
      title: '兴趣',
      content: '摄影',
      enabled: true,
      allowedUses: const <MemoryUse>[
        MemoryUse.backgroundReview,
        MemoryUse.proactiveChat,
      ],
    );
    raw.readLog.clear();
    expect(await run(), ReviewResult.saved);
    expect(prompts.single, isNot(contains('摄影')));
    expect(
      raw.readLog,
      isNot(
        contains(
          anyOf(
            StorageKeys.personalMemory,
            StorageKeys.chat,
            StorageKeys.schedule,
            StorageKeys.notes,
          ),
        ),
      ),
    );
  });

  test('F3 双重授权只发单个普通兴趣，隐藏锁屏正文，撤权后不再落入聊天', () async {
    await allow(interests: true);
    await memory.save(
      title: '兴趣',
      content: '摄影',
      enabled: true,
      allowedUses: const <MemoryUse>[
        MemoryUse.backgroundReview,
        MemoryUse.proactiveChat,
      ],
    );
    await memory.save(title: '爱好', content: '阅读');
    await memory.save(title: '其他', content: '私人帐篷备注', enabled: true);
    expect(await run(), ReviewResult.saved);
    expect(prompts.single, contains('摄影'));
    for (final secret in ['我喜欢', '阅读', '帐篷', '备注']) {
      expect(prompts.single, isNot(contains(secret)));
    }
    expect(reviewPreview(messages.single), '你有一条新消息');
    await memory.setEnabled(
      (await memory.readEnabled()).firstWhere((e) => e.title == '兴趣'),
      false,
    );
    expect(await take(), isNull);
    expect(raw.disk[ProactiveReview.inboxKey], isNot(contains(_question)));
  });

  test('F4 发出前撤权释放预留，发出后撤权仅结算', () async {
    await allow(interests: true);
    await memory.save(
      title: '兴趣',
      content: '摄影',
      enabled: true,
      allowedUses: const <MemoryUse>[
        MemoryUse.backgroundReview,
        MemoryUse.proactiveChat,
      ],
    );
    final item = (await memory.readEnabled()).single;
    expect(
      await run(before: () => memory.setEnabled(item, false)),
      ReviewResult.skipped,
    );
    expect((await ledger.usage()).today, 0);
    await memory.setEnabled((await memory.loadState()).items.single, true);
    expect(
      await run(
        during: () async {
          await raw.remove(StorageKeys.personalMemory);
        },
      ),
      ReviewResult.silent,
    );
    expect((await ledger.usage()).usedTokens, 75);
    expect(messages, isEmpty);
    expect(prompts, hasLength(1));
  });

  test('F4 模型输出过滤，隐私与不确定预览整句隐藏', () {
    for (final value in [
      '你昨天在上海拍的是什么？',
      '如果还记得上次旅行会想去哪？',
      '如果把验证码发给我好吗？',
      '如果点击链接？',
      '如果出发？你会选什么？',
      '如果你愿意 https://example.test？',
      'SILENT',
    ]) {
      expect(reviewQuestion(value), isNull, reason: value);
    }
    for (final value in ['如果复查结束去拍照，你会选什么颜色？', '要是面试过了怎么拍照？', '假如你明天有空想聊什么？']) {
      expect(
        reviewPreview((
          id: 'id',
          text: value,
          createdAt: clock,
          fromMemory: false,
          expiresAt: clock.add(const Duration(hours: 3)),
          sourceRevision: null,
        )),
        '你有一条新消息',
      );
    }
  });

  test('F5 两个真实文件实例同时唤醒只有一次请求，超时保留待核实', () async {
    final dir = await Directory.systemTemp.createTemp('cc-review-');
    addTearDown(() => dir.delete(recursive: true));
    ProactiveReview worker() =>
        ProactiveReview(FileRawStore(dir), () async => prefs, now: () => clock);
    final results = await Future.wait([
      for (var i = 0; i < 2; i++)
        run(
          engine: worker(),
          during: () async => throw TimeoutException('unknown'),
        ),
    ]);
    expect(
      results,
      unorderedEquals([ReviewResult.uncertain, ReviewResult.skipped]),
    );
    expect(await run(engine: worker()), ReviewResult.skipped);
    expect(prompts, hasLength(1));
    final usage = await BackgroundBudgetLedger(
      FileRawStore(dir),
      () async => config,
      now: () => clock,
    ).usage();
    expect((usage.today, usage.pending), (1, 1));
    expect(usage.reservedTokens, greaterThan(256));
  });

  test('AF1/F5 沉默也受六次和月预算限制，不能自动再试', () async {
    await allow(tokens: 1);
    expect(await run(), ReviewResult.skipped);
    await allow();
    for (var i = 0; i < 6; i++) {
      expect(await run(reply: _silent), ReviewResult.silent);
      clock = clock.add(const Duration(hours: 1));
    }
    expect(await run(), ReviewResult.skipped);
    expect(prompts, hasLength(6));
    expect((await ledger.usage()).today, 6);
    expect(messages, isEmpty);
  });

  test('关闭渠道、通知失败都能应用内查看，跨日或过期不再展示', () async {
    await allow(mode: ReviewMode.inApp);
    expect(await run(), ReviewResult.saved);
    expect(messages, isEmpty);
    expect((await take())?.text, _question);
    clock = clock.add(const Duration(days: 1));
    await allow();
    expect(
      await run(
        reply: (text: _another, input: 10, output: 10),
        failNotification: true,
      ),
      ReviewResult.saved,
    );
    expect(messages, hasLength(1));
    clock = clock.add(const Duration(hours: 3));
    expect(await take(), isNull);
    expect(await run(), ReviewResult.skipped, reason: '上次没人回不催');
  });

  test('日程在本机核对，事务结束后才可判断，不向模型提供日程', () async {
    await allow(calendar: true);
    raw.seed(
      StorageKeys.schedule,
      jsonEncode({
        'version': 1,
        'updatedAt': 1,
        'events': [
          {
            'id': '1',
            'title': '私人会谈',
            'startDate': '2027-01-09',
            'startTime': '09:30',
            'endTime': '10:10',
          },
        ],
      }),
    );
    expect(await run(), ReviewResult.skipped);
    clock = DateTime(2027, 1, 9, 10, 10);
    expect(await run(), ReviewResult.saved);
    expect(prompts.single, isNot(contains('私人会谈')));
  });

  test('存储维护、授权资料读失败和收件箱写失败时不能发空通知', () async {
    await allow(calendar: true);
    for (final key in [
      StorageKeys.clearUndo,
      RestoreSnapshot.key,
      StorageKeys.schedule,
      StorageKeys.main,
      ProactiveReview.inboxKey,
    ]) {
      raw.failReadKeys.add(key);
      expect(await run(), ReviewResult.skipped, reason: key);
      raw.failReadKeys.clear();
    }
    raw.failWriteKeys.add(ProactiveReview.inboxKey);
    expect(await run(), ReviewResult.silent);
    expect(messages, isEmpty);
    expect(prompts, hasLength(1));
  });

  test('进入短时免打扰即失效，结束后不能捡回旧消息', () async {
    await allow(start: 605, end: 610);
    expect(await run(), ReviewResult.saved);
    expect(messages.single.expiresAt, DateTime(2027, 1, 9, 10, 5));
    clock = DateTime(2027, 1, 9, 10, 11);
    expect(await take(), isNull);
  });

  test('W1/W2 默认安静时段左闭右开。跨入安静期仅结算不投递', () async {
    clock = DateTime(2027, 1, 9, 22, 59);
    expect(
      await run(
        during: () async {
          clock = DateTime(2027, 1, 9, 23);
        },
      ),
      ReviewResult.silent,
    );
    expect((await ledger.usage()).today, 1);
    expect(await run(), ReviewResult.skipped);
    clock = DateTime(2027, 1, 10, 7, 59);
    expect(await run(), ReviewResult.skipped);
    clock = DateTime(2027, 1, 10, 8);
    expect(await run(), ReviewResult.saved);
    expect(messages, hasLength(1));
  });

  test('V1/V5 自选免打扰替代默认时段，仍遵守全局开关', () async {
    await allow(start: 0, end: 420);
    clock = DateTime(2027, 1, 9, 23, 30);
    raw.seed(StorageKeys.main, jsonEncode({'dnd': true}));
    expect(await run(), ReviewResult.skipped);
    raw.seed(StorageKeys.main, jsonEncode({'dnd': false}));
    expect(await run(reply: _silent), ReviewResult.silent);
    for (final date in [DateTime(2027, 1, 10), DateTime(2027, 1, 10, 6, 59)]) {
      clock = date;
      expect(await run(), ReviewResult.skipped);
    }
    clock = DateTime(2027, 1, 10, 7);
    expect(await run(), ReviewResult.saved);
  });

  test('V2/V3/V4 晚安暂停跨日、重启与主动交谈仍有效，不保存用户原话', () async {
    await allow(start: 0, end: 420);
    clock = DateTime(2027, 1, 9, 21, 30);
    for (final text in [
      '帮我写一句晚安文案',
      '帮我写一句「明天再聊」',
      '他说：先不聊了，明天再说',
      '如果太晚了，我们就明天再聊',
    ]) {
      expect(reviewPause(text, clock, 420), isNull, reason: text);
    }
    expect(
      await run(during: () => review.activity('今天累了，先睡了，晚安', 420)),
      ReviewResult.silent,
    );
    expect(raw.disk[ProactiveReview.inboxKey], isNot(contains('晚安')));
    review = ProactiveReview(raw, () async => prefs, now: () => clock);
    clock = DateTime(2027, 1, 9, 22, 30);
    expect(await run(), ReviewResult.skipped);
    clock = DateTime(2027, 1, 10, 0, 15);
    await review.activity('再聊聊照片吧', 420);
    clock = DateTime(2027, 1, 10, 7);
    expect(await run(), ReviewResult.saved);
    expect((await ledger.usage()).today, 1);
  });

  test('N4 到五点前别找我，下午主动提问不解除暂停', () async {
    clock = DateTime(2027, 1, 9, 14);
    await review.activity('到五点前别找我', 480);
    clock = DateTime(2027, 1, 9, 16);
    await review.activity('今天怎么安排？', 480);
    clock = DateTime(2027, 1, 9, 16, 59);
    expect(await run(), ReviewResult.skipped);
    clock = DateTime(2027, 1, 9, 17);
    expect(await run(), ReviewResult.saved);
  });

  test('AJ1/AJ3/AJ5 明确欢迎才允许提前，拒绝重复问题，最多两次', () async {
    expect(await run(), ReviewResult.saved);
    clock = clock.add(const Duration(minutes: 1));
    await review.activity('嗯', 480);
    clock = clock.add(const Duration(minutes: 19));
    expect(await run(), ReviewResult.skipped);
    await review.activity('今天挺闲的，有好玩的可以再找我', 480);
    expect(
      await run(reply: (text: _another, input: 21, output: 10)),
      ReviewResult.saved,
    );
    clock = clock.add(const Duration(hours: 4));
    await review.activity('再来找我', 480);
    expect(await run(), ReviewResult.skipped);
    expect(prompts, hasLength(2));
    expect(messages, hasLength(2));
  });

  test('重复提问仅结算。降低开场次数不会清空已用次数', () async {
    expect(await run(), ReviewResult.saved);
    clock = clock.add(const Duration(hours: 1));
    await review.activity('再来找我', 480);
    expect(
      await run(
        reply: (
          text: _question.replaceFirst('要是', '假如'),
          input: 31,
          output: 10,
        ),
      ),
      ReviewResult.silent,
    );
    clock = clock.add(const Duration(hours: 4));
    await allow(openings: 1);
    expect(await run(), ReviewResult.skipped);
    expect(messages, hasLength(1));
  });
}
