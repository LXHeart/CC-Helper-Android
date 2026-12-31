import 'package:cc_helper_app/notify/proactive_review.dart';
import 'package:cc_helper_app/notify/review_runtime.dart';
import 'package:cc_helper_app/settings/background_budget.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/background_budget_ledger.dart';
import 'package:cc_helper_app/storage/outreach_state.dart';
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
  final now = DateTime(2027, 1, 9, 20);
  late MemorySettingsPrefs prefs;
  late FakeRawStore raw;
  late BackgroundBudgetConfig budget;
  late BackgroundBudgetLedger ledger;
  late FakeSecureSecretStore secrets;

  Future<void> confirm(ModelPoolConfig pool) async {
    await prefs.setString(kModelPoolPref, pool.encode());
    final model = budgetModel(pool)!;
    budget = BackgroundBudgetConfig(
      enabled: true,
      reviewMode: ReviewMode.inApp,
      modelAssignment: model.assignment,
      endpointId: model.endpoint,
      confirmedAt: now,
      monthlyTokenLimit: 10000,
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
}
