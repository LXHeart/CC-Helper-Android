import 'dart:convert';

import 'package:cc_helper_app/ai/dio_llm_client.dart' show ReviewNotSent;
import 'package:cc_helper_app/notify/proactive_review.dart';
import 'package:cc_helper_app/notify/review_runtime.dart';
import 'package:cc_helper_app/settings/background_budget.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/background_budget_ledger.dart';
import 'package:cc_helper_app/storage/outreach_state.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

class _ChangedDuringRead extends FakeSecureSecretStore {
  _ChangedDuringRead(this.prefs);
  final SettingsPrefs prefs;

  @override
  Future<String?> read(String key) async {
    readLog.add(key);
    await prefs.setString(kModelPoolPref, _pool(opener: false).encode());
    return 'fixture';
  }
}

ModelPoolConfig _pool({bool review = true, bool opener = true}) =>
    ModelPoolConfig(
      providers: [
        for (final id in ['a', 'b'])
          PoolProvider(
            id: id,
            name: '供应商$id',
            baseUrl: 'https://$id.example.test/v1',
            protocol: AiProtocol.chatCompletions,
            models: const [
              PoolModel(
                id: 'same',
                features: {ModelFeature.text, ModelFeature.usage},
              ),
            ],
          ),
      ],
      assignments: {
        AiCapability.text: 'local::vl',
        if (review) AiCapability.review: 'a::same',
        if (opener) AiCapability.opener: 'b::same',
      },
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2027, 1, 9, 20);
  late MemorySettingsPrefs prefs;
  late FakeRawStore raw;
  late BackgroundBudgetConfig budget;
  late BackgroundBudgetLedger ledger;
  late FakeSecureSecretStore secrets;

  Future<void> confirm(
    ModelPoolConfig pool, {
    int limit = 10000,
    int daily = 6,
  }) async {
    await prefs.setString(kModelPoolPref, pool.encode());
    final model = budgetModel(pool)!;
    budget = BackgroundBudgetConfig(
      enabled: true,
      reviewMode: ReviewMode.inApp,
      modelAssignment: model.assignment,
      endpointId: model.endpoint,
      confirmedAt: now,
      dailyThoughtLimit: daily,
      unit: model.localOnly
          ? BackgroundBudgetUnit.calls
          : BackgroundBudgetUnit.tokens,
      monthlyTokenLimit: model.localOnly ? null : limit,
    );
    expect(await writeBackgroundBudget(prefs, budget), isTrue);
  }

  setUp(() async {
    prefs = MemorySettingsPrefs();
    raw = FakeRawStore();
    secrets = FakeSecureSecretStore({
      '${kModelPoolSecretPrefix}a': 'fixture',
      '${kModelPoolSecretPrefix}b': 'fixture',
    });
    ledger = BackgroundBudgetLedger(raw, () async => budget, now: () => now);
    await confirm(_pool());
  });

  Future<ReviewResult> run(PrepareReview prepare) =>
      ProactiveReview(raw, () async => prefs, now: () => now).run(
        version: budget.reviewVersion!,
        prepare: prepare,
        foreground: () => false,
        notify: (_) async => fail('不应通知'),
      );
  for (final isBusy in [false, true]) {
    test('前台仅本机，不影响分别授权的后台分支。忙碌=$isBusy', () async {
      if (isBusy) {
        await OutreachState(raw, now: () => now).edit(
          (box) => box.addAll({
            'busyDay': '2027-01-09',
            'busyVersion': 1,
            'care': true,
          }),
        );
      }
      final cap = isBusy ? AiCapability.review : AiCapability.opener;
      final id = isBusy ? 'a' : 'b';
      final requests = <String>[];
      final result = await run((settings, selected) async {
        expect(selected, cap);
        expect(
          await prepareReview(settings, capability: selected, secrets: secrets),
          isNotNull,
        );
        return (String prompt, int limit) async {
          requests.add(prompt);
          return (text: 'SILENT', input: 30, output: 2);
        };
      });
      expect(result, ReviewResult.silent);
      expect(requests, hasLength(1));
      expect(requests.single.contains('忙碌'), isBusy);
      expect(secrets.readLog, ['$kModelPoolSecretPrefix$id']);
      final usage = await ledger.usage();
      expect(
        (
          usage.lastCapability,
          usage.lastModel,
          usage.lastTokens,
          usage.lastPending,
        ),
        (cap.name, '$id::same', 32, false),
      );
      expect(
        raw.disk[BackgroundBudgetLedger.storageName],
        isNot(contains('SILENT')),
      );
    });
  }
  test('只开判断时不发生成请求，只开生成时不能授权资料片段', () async {
    await confirm(_pool(opener: false));
    expect(await run((_, _) async => fail('不应借用判断模型')), ReviewResult.skipped);
    expect((await ledger.usage()).today, 0);
    await confirm(_pool(review: false));
    expect(reviewDestination(prefs), isNull);
    expect(await prepareReview(prefs, secrets: secrets), isNull);
    expect(secrets.readLog, isEmpty);
  });
  test('密钥读取期间取消主动聊天，准备阶段直接停止，不请求也不预留', () async {
    final changed = _ChangedDuringRead(prefs);
    expect(
      await run(
        (settings, cap) =>
            prepareReview(settings, capability: cap, secrets: changed),
      ),
      ReviewResult.skipped,
    );
    expect(changed.readLog, ['${kModelPoolSecretPrefix}b']);
    expect(raw.disk[BackgroundBudgetLedger.storageName], isNull);
  });
  test('读取密钥后配置发生变化，不得发送，释放未使用的额度', () async {
    final result = await run((settings, cap) async {
      final call = await prepareReview(
        settings,
        capability: cap,
        secrets: secrets,
      );
      return (String prompt, int limit) async {
        await prefs.setString(kReviewDestinationEpoch, '1');
        return call!(prompt, limit);
      };
    });
    expect(result, ReviewResult.skipped);
    expect((await ledger.usage()).today, 0);
    expect(reviewDestination(prefs), isNull);
  });
  test('两家同名模型不得使用一组单价，改掉任一绑定均暂停授权', () async {
    expect(reviewDestination(prefs)?.label, contains('a.example.test'));
    final money = BackgroundBudgetConfig.fromJson({
      ...budget.toJson(),
      'unit': 'currency',
      'monthlyTokenLimit': null,
      'monthlyLimit': 2,
      'inputPricePerMillion': 8,
      'outputPricePerMillion': 9,
    });
    expect(money.valid, isTrue);
    expect(isCurrentBudgetModel(prefs, money), isFalse);
    await prefs.setString(kModelPoolPref, _pool(opener: false).encode());
    expect(isCurrentBudgetModel(prefs, budget), isFalse);
    expect(reviewDestination(prefs), isNull);
  });
  const channel = MethodChannel('cc_helper/outreach');
  const local = ModelPoolConfig(
    assignments: {
      AiCapability.review: 'local::vl',
      AiCapability.opener: 'local::vl',
    },
  );
  void bridge(Future<Object?> Function(MethodCall) call) {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, call);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  Future<ReviewResult> headless() => run(
    (settings, cap) =>
        prepareReview(settings, capability: cap, secrets: secrets),
  );

  test('V17 纯语音和文字模型升级后保留原分配，缺用量的云端不能进后台，资料许可不继承', () async {
    final legacy = jsonEncode({
      'routingVersion': 3,
      'providers': [
        {
          ..._pool().providers.first.toJson(),
          'models': [
            {
              'id': 'speech',
              'features': ['asr', 'text'],
            },
            {
              'id': 'same',
              'features': ['text'],
            },
          ],
        },
      ],
      'assignments': {
        'text': 'a::same',
        'asr': 'a::speech',
        'preference': 'a::same',
      },
    });
    final migrated = ModelPoolConfig.decode(legacy);
    expect(migrated.assignmentFor(AiCapability.asr), 'a::speech');
    expect(migrated.assignmentFor(AiCapability.text), 'a::same');
    expect(migrated.permits(AiCapability.preference), isFalse);
    for (final cap in [
      AiCapability.memoryClassify,
      AiCapability.intent,
      AiCapability.preference,
    ]) {
      expect(migrated.supports(cap, 'a::same'), isTrue);
      expect(migrated.supports(cap, 'local::vl'), isTrue);
      expect(migrated.supports(cap, 'a::speech'), isFalse);
    }
    for (final cap in [AiCapability.review, AiCapability.opener]) {
      expect(migrated.supports(cap, 'a::same'), isFalse);
      expect(migrated.supports(cap, 'local::vl'), isTrue);
      expect(migrated.supports(cap, 'a::speech'), isFalse);
    }
    final assigned = migrated
        .copyWith(
          assignments: {
            ...migrated.assignments,
            AiCapability.intent: 'a::same',
            AiCapability.memoryClassify: 'a::same',
          },
        )
        .withPermission(AiCapability.preference, true);
    final restored = ModelPoolConfig.decode(assigned.encode());
    expect(restored.permits(AiCapability.preference), isTrue);
    expect(restored.permits(AiCapability.intent), isFalse);
    expect(restored.permits(AiCapability.memoryClassify), isFalse);
    final moved = PoolProvider.fromJson({
      ...restored.providers.single.toJson(),
      'baseUrl': 'https://new.example.test/v1',
    });
    final changed = restored.copyWith(providers: [moved]);
    expect(changed.permits(AiCapability.preference), isFalse);
    expect(
      changed
          .copyWith(providers: restored.providers)
          .permits(AiCapability.preference),
      isFalse,
    );
    await prefs.setString(kModelPoolPref, restored.encode());
    expect(await headless(), ReviewResult.skipped);
    expect(secrets.readLog, isEmpty);
  });

  test('纯本机后台引擎只调用本机入口，不读取密钥，不需要云端回执或金额', () async {
    await confirm(local, daily: 1);
    expect(readBackgroundBudget(prefs).unit, BackgroundBudgetUnit.calls);
    expect(reviewDestination(prefs), isNull);
    final sent = <MethodCall>[];
    bridge((call) async {
      sent.add(call);
      return '如果你能把云朵画成一幅画，你会用什么颜色？';
    });
    expect(await headless(), ReviewResult.saved);
    expect(await headless(), ReviewResult.skipped);
    expect(sent.single.method, 'localReview');
    final args = sent.single.arguments as Map;
    expect(args.keys, unorderedEquals(['prompt', 'limit']));
    expect(args['prompt'], contains('新话题'));
    expect(args['limit'], 256);
    expect(secrets.readLog, isEmpty);
    final usage = await ledger.usage();
    expect(usage.today, 1);
    expect(usage.localCalls, 1);
    expect(usage.usedTokens, 0);
    expect(usage.reservedTokens, 0);
    expect(usage.usedYuan, 0);
    expect(usage.pending, 0);
    final call = usage.calls.single;
    expect(call.capability, 'opener');
    expect(call.local, isTrue);
    expect(call.tokens, isNull);
    expect(call.elapsedMs, greaterThanOrEqualTo(0));
    expect(call.cost, 0);
    expect(call.started, now);
    final log = raw.disk[BackgroundBudgetLedger.storageName];
    expect(log, isNot(contains('新话题')));
    expect(log, isNot(contains('云朵')));
  });

  test('只有本机后台思考时可以判断问候，混用云端模型也不借用云端额度', () async {
    final mixed = _pool().copyWith(
      assignments: const {
        AiCapability.review: 'local::vl',
        AiCapability.opener: 'b::same',
      },
    );
    await confirm(mixed, limit: 1);
    expect(reviewDestination(prefs), isNull);
    expect(
      await ledger.reserve(
        requestId: 23,
        assignment: budget.modelAssignment!,
        endpoint: budget.endpointId!,
        dataAuthorized: true,
        input: 1,
        maxOutput: 0,
        capability: 'opener',
        model: 'b::same',
      ),
      isTrue,
    );
    expect(await ledger.settle(23, input: 1, output: 0), isTrue);
    await OutreachState(raw, now: () => now).edit(
      (box) =>
          box.addAll({'busyDay': '2027-01-09', 'busyVersion': 1, 'care': true}),
    );
    final prompts = <String>[];
    bridge((call) async {
      prompts.add((call.arguments as Map)['prompt'] as String);
      return 'ASK';
    });
    expect(await headless(), ReviewResult.saved);
    expect(prompts.single, contains('ASK'));
    expect(secrets.readLog, isEmpty);
    final usage = await ledger.usage();
    expect(usage.localCalls, 1);
    expect(usage.today, 2);
    expect(usage.usedTokens, 1);
    expect(usage.lastCapability, 'review');
    expect(usage.lastModel, 'local::vl');
  });

  test('本机未安装或停用时不扣次数，已启动但失败时只计一次，绝不读取密钥', () async {
    await confirm(local);
    var count = 0;
    bridge((call) async {
      count++;
      throw PlatformException(code: count == 1 ? 'unavailable' : 'failed');
    });
    final prepared = await prepareReview(
      prefs,
      capability: AiCapability.opener,
      secrets: secrets,
    );
    await prefs.trySetBool('local_enabled_vl', false);
    await expectLater(prepared!('测试', 1), throwsA(isA<ReviewNotSent>()));
    expect(await headless(), ReviewResult.skipped);
    expect(count, 0);
    await prefs.trySetBool('local_enabled_vl', true);
    expect(await headless(), ReviewResult.skipped);
    expect((await ledger.usage()).today, 0);
    expect(await headless(), ReviewResult.silent);
    final usage = await ledger.usage();
    expect(usage.today, 1);
    expect(usage.calls.single.failed, isTrue);
    expect(usage.pending, 0);
    expect(count, 2);
    expect(secrets.readLog, isEmpty);
  });

  test('本机次数授权不能在切换到云端后继续使用，云端缺少回执不得展示', () async {
    await confirm(local);
    final prepared = await prepareReview(
      prefs,
      capability: AiCapability.opener,
      secrets: secrets,
    );
    await prefs.setString(kModelPoolPref, _pool().encode());
    await expectLater(prepared!('测试', 1), throwsA(isA<ReviewNotSent>()));
    expect(await headless(), ReviewResult.skipped);
    expect(secrets.readLog, isEmpty);
    await confirm(_pool());
    expect(
      await run(
        (_, _) async =>
            (prompt, limit) async =>
                (text: '如果你能把云朵画成一幅画，你会用什么颜色？', input: null, output: null),
      ),
      ReviewResult.uncertain,
    );
    final usage = await ledger.usage();
    expect(usage.pending, 1);
    expect(usage.localCalls, 0);
    expect(usage.reservedTokens, greaterThan(0));
  });
}
