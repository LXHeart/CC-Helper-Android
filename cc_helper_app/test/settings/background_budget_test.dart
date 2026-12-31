import 'dart:convert';

import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/settings/background_budget.dart';
import 'package:cc_helper_app/settings/background_budget_page.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_controller.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/strict_ui_preferences.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/storage/storage_session.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

class _CountingClient implements LlmClient {
  int calls = 0;

  @override
  Stream<LlmEvent> chat(LlmRequest req) {
    calls++;
    return const Stream.empty();
  }
}

class _FailBudgetPrefs extends MemorySettingsPrefs {
  @override
  Future<bool> trySetString(String key, String value) async =>
      key != kBackgroundBudgetPref && await super.trySetString(key, value);
}

ModelPoolConfig _pool({
  String model = 'model',
  String url = 'https://example.test/v1',
  bool enabled = true,
}) => ModelPoolConfig(
  providers: [
    PoolProvider(
      id: 'provider',
      name: '测试模型服务',
      baseUrl: url,
      protocol: AiProtocol.chatCompletions,
      models: [
        PoolModel(
          id: model,
          enabled: enabled,
          features: {ModelFeature.text, ModelFeature.usage},
        ),
      ],
    ),
  ],
  assignments: {
    AiCapability.review: 'provider::$model',
    AiCapability.opener: 'provider::$model',
  },
);

Finder _field(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

String _text(WidgetTester tester, String label) =>
    tester.widget<TextField>(_field(label)).controller!.text;

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

Future<ProviderContainer> _page(
  WidgetTester tester, {
  SettingsPrefs? prefs,
  bool settings = false,
}) async {
  tester.view.physicalSize = settings
      ? const Size(360, 800)
      : const Size(400, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final raw = FakeRawStore();
  final queue = SerialWriteQueue();
  final session = StorageSession(
    StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw, queue: queue),
      queue: queue,
    ),
  );
  await session.load();
  final preferences = prefs ?? MemorySettingsPrefs();
  final client = _CountingClient();
  addTearDown(() => expect(client.calls, 0, reason: '估算和确认预算都不能发起模型请求'));
  final container = ProviderContainer(
    overrides: [
      storageSessionProvider.overrideWithValue(session),
      settingsPrefsProvider.overrideWith((_) async => preferences),
      strictUiPreferencesProvider.overrideWith((_) async => preferences),
      poolLlmClientProvider.overrideWithValue(client),
      secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
    ],
  );
  addTearDown(container.dispose);
  await container.read(settingsProvider.future);

  await container.read(modelPoolProvider.notifier).save(_pool());
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildTheme(AppTokens.of(Brightness.light)),
        home: settings ? const SettingsPage() : const BackgroundBudgetPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _rates(WidgetTester tester, String input, String output) async {
  await tester.enterText(_field('输入价格 / 百万 Token'), input);
  await tester.enterText(_field('输出价格 / 百万 Token'), output);
  await _tap(tester, '重新估算');
}

void main() {
  test('L4 切换后台服务商后切回，旧的外发许可不能恢复', () async {
    final prefs = MemorySettingsPrefs();
    final container = ProviderContainer(
      overrides: [settingsPrefsProvider.overrideWith((_) async => prefs)],
    );
    addTearDown(container.dispose);
    await container.read(settingsPrefsProvider.future);
    final notifier = container.read(modelPoolProvider.notifier);
    expect(await notifier.save(_pool()), isTrue);
    final model = budgetModel(_pool())!;
    final budget = BackgroundBudgetConfig(
      enabled: true,
      modelAssignment: model.assignment,
      endpointId: model.endpoint,
      monthlyTokenLimit: 30000,
      confirmedAt: DateTime(2027, 1, 1),
      reviewMode: ReviewMode.notify,
    );
    expect(await writeBackgroundBudget(prefs, budget), isTrue);
    final original = reviewDestination(prefs)!.id;
    expect(await notifier.save(_pool()), isTrue);
    expect(reviewDestination(prefs)?.id, original);
    expect(await notifier.save(_pool(url: 'https://other.test/v1')), isTrue);
    expect(reviewDestination(prefs), isNull);
    expect(await notifier.save(_pool()), isTrue);
    expect(reviewDestination(prefs), isNull);
    expect(isCurrentBudgetModel(prefs, budget), isFalse);
  });
  test('按模型计费和每日上限估算整月金额与 Token', () {
    final estimate = estimateBackgroundBudget(
      month: DateTime(2027, 1, 8),
      inputTokensPerThought: 2000,
      outputTokensPerThought: 500,
      inputPricePerMillion: 10,
      outputPricePerMillion: 40,
    );

    expect(estimate.daysInMonth, 31);
    expect(estimate.monthlyTokens, 465000);
    expect(estimate.monthlyCost, closeTo(7.44, 0.000001));
    expect(estimate.hasReliablePrice, isTrue);
  });

  test('缺少任一价格时只给出 Token 预算，不显示金额', () {
    final estimate = estimateBackgroundBudget(
      month: DateTime(2027, 2, 1),
      inputTokensPerThought: 2000,
      outputTokensPerThought: 500,
      inputPricePerMillion: 10,
    );

    expect(estimate.daysInMonth, 28);
    expect(estimate.monthlyTokens, 420000);
    expect(estimate.monthlyCost, isNull);
    expect(estimate.hasReliablePrice, isFalse);
  });

  test('预算配置 JSON 往返保留确认状态和模型快照', () {
    final original = BackgroundBudgetConfig(
      enabled: true,
      modelAssignment: 'provider::model',
      endpointId: 'endpoint',
      unit: BackgroundBudgetUnit.currency,
      monthlyLimit: 7.44,
      inputPricePerMillion: 10,
      outputPricePerMillion: 40,
      confirmedAt: DateTime.utc(2027, 1, 8, 10),
    );

    final decoded = BackgroundBudgetConfig.fromJson(
      jsonDecode(jsonEncode(original.toJson())),
    );

    expect(decoded.enabled, isTrue);
    expect(decoded.matchesModel('provider::model', 'endpoint'), isTrue);
    expect(decoded.usableFor('provider::model', 'endpoint'), isTrue);
    expect(decoded.usableFor('provider::other', 'endpoint'), isFalse);
    expect(decoded.monthlyLimit, closeTo(7.44, 0.000001));
    expect(decoded.confirmedAt, DateTime.utc(2027, 1, 8, 10));
  });

  test('没有有效上限的脏配置不会恢复为已启用', () {
    final decoded = BackgroundBudgetConfig.fromJson({
      'enabled': true,
      'unit': 'currency',
      'monthlyLimit': 0,
    });

    expect(decoded.enabled, isFalse);
    expect(decoded.hasLimit, isFalse);
  });

  test('预算写入使用轻偏好并可读回', () async {
    final prefs = MemorySettingsPrefs();
    final config = BackgroundBudgetConfig(
      enabled: true,
      modelAssignment: 'provider::model',
      endpointId: 'endpoint',
      unit: BackgroundBudgetUnit.tokens,
      monthlyTokenLimit: 450000,
      confirmedAt: DateTime.utc(2027, 1, 8),
    );

    expect(await writeBackgroundBudget(prefs, config), isTrue);
    final read = readBackgroundBudget(prefs);
    expect(read.enabled, isTrue);
    expect(read.unit, BackgroundBudgetUnit.tokens);
    expect(read.monthlyTokenLimit, 450000);
  });

  test('AK1、AK3、AK6 整月、剩余完整日、日上限和缺价分别计算', () {
    BackgroundBudgetEstimate estimate(int count, {double? price}) =>
        estimateBackgroundBudget(
          month: DateTime(2027, 4, 20, 16),
          dailyThoughtLimit: count,
          inputTokensPerThought: 2000,
          outputTokensPerThought: 500,
          inputPricePerMillion: 10,
          outputPricePerMillion: price,
        );
    final normal = estimate(6, price: 40);
    expect(normal.costFor(1), 0.04);
    expect(normal.monthlyThoughts, 180);
    expect(normal.monthlyCost, 7.2);
    expect(normal.remainingDays, 10);
    expect(normal.remainingCost, 2.4);
    expect(estimate(3, price: 40).remainingCost, 1.2);
    expect(estimate(6).monthlyTokens, 450000);
    expect(estimate(6).remainingTokens, 150000);
    expect(estimate(6).monthlyCost, isNull);
    expect(estimate(6, price: double.infinity).monthlyCost, isNull);
    expect(() => estimate(7), throwsArgumentError);
    expect(() => estimate(0), throwsArgumentError);
    expect(
      estimateBackgroundBudget(month: DateTime(2028, 2, 1)).remainingDays,
      29,
    );
    expect(
      estimateBackgroundBudget(month: DateTime(2028, 2, 29, 1)).remainingDays,
      0,
    );
  });

  test('损坏的配置、缺失确认时间或费率不完整不能启用', () {
    final base = BackgroundBudgetConfig(
      enabled: true,
      modelAssignment: 'p::m',
      endpointId: 'host',
      unit: BackgroundBudgetUnit.currency,
      monthlyLimit: 5,
      inputPricePerMillion: 1,
      outputPricePerMillion: 2,
      confirmedAt: DateTime.utc(2027),
    ).toJson();
    expect(BackgroundBudgetConfig.fromJson(base).enabled, isTrue);
    for (final invalid in [
      {'version': 2},
      {'unit': 'unknown'},
      {'confirmedAt': null},
      {'modelAssignment': 3},
      {'endpointId': ''},
      {'dailyThoughtLimit': 7},
      {'monthlyLimit': double.infinity},
      {'monthlyLimit': 'NaN'},
      {'inputPricePerMillion': null},
      {'outputPricePerMillion': -1},
      {'inputTokensPerThought': 0.2},
      {'monthlyTokenLimit': 100},
    ]) {
      expect(
        BackgroundBudgetConfig.fromJson({...base, ...invalid}).enabled,
        isFalse,
        reason: '$invalid',
      );
    }
    expect(
      readBackgroundBudget(MemorySettingsPrefs({kBackgroundBudgetPref: '{bad'}))
          .enabled,
      isFalse,
    );
  });

  test('禁用或未分配后台模型不回退，旧版单密钥不隐式开启后台；同名模型不同地址不能沿用预算', () {
    expect(budgetModel(_pool(enabled: false)), isNull);
    expect(budgetModel(const ModelPoolConfig()), isNull);
    expect(
      budgetModel(
        _pool().copyWith(
          assignments: const {AiCapability.text: 'provider::model'},
        ),
      ),
      isNull,
    );
    final a = budgetModel(_pool())!;
    final b = budgetModel(_pool(url: 'https://other.test'))!;
    expect(a.assignment, b.assignment);
    expect(a.endpoint, isNot(b.endpoint));
  });

  testWidgets('仅分配本机模型时无需填写云端预算，次数和免打扰需要主动确认', (tester) async {
    final prefs = MemorySettingsPrefs();
    final container = await _page(tester, prefs: prefs);
    final notifier = container.read(modelPoolProvider.notifier);
    expect(
      await notifier.save(
        const ModelPoolConfig(
          assignments: {
            AiCapability.review: 'local::vl',
            AiCapability.opener: 'local::vl',
          },
        ),
      ),
      isTrue,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('后台思考 · 本机 Qwen3-VL-2B'), findsOneWidget);
    expect(find.textContaining('主动聊天 · 本机 Qwen3-VL-2B'), findsOneWidget);
    expect(find.text('本机调用限制'), findsOneWidget);
    expect(_field('输入价格 / 百万 Token'), findsNothing);
    expect(_field('确认的每月 Token 上限'), findsNothing);
    expect(readBackgroundBudget(prefs).enabled, isFalse);
    await _tap(tester, '关闭后台回顾');
    await tester.tap(find.text('仅在应用内显示').last);
    await tester.pumpAndSettle();
    await _tap(tester, '确认预算并允许后台回顾');
    final saved = readBackgroundBudget(prefs);
    expect(saved.enabled, isTrue);
    expect(saved.reviewMode, ReviewMode.inApp);
    expect(saved.unit, BackgroundBudgetUnit.calls);
    expect(saved.monthlyLimit, isNull);
    expect(saved.monthlyTokenLimit, isNull);
    expect(reviewDestination(prefs), isNull);
  });

  testWidgets('两项后台模型各自显示目标，使用合计 Token，总额与授权不随前台模型改变', (tester) async {
    final prefs = MemorySettingsPrefs();
    final container = await _page(tester, prefs: prefs);
    final notifier = container.read(modelPoolProvider.notifier);
    final pool = _pool().copyWith(
      providers: [
        ..._pool().providers,
        const PoolProvider(
          id: 'other',
          name: '另一家',
          baseUrl: 'https://b.example.test/v1',
          protocol: AiProtocol.chatCompletions,
          models: [
            PoolModel(
              id: 'model',
              features: {ModelFeature.text, ModelFeature.usage},
            ),
          ],
        ),
      ],
      assignments: {
        ..._pool().assignments,
        AiCapability.opener: 'other::model',
      },
    );
    expect(await notifier.save(pool), isTrue);
    await tester.pumpAndSettle();
    expect(find.textContaining('后台思考 · model · 测试模型服务'), findsOneWidget);
    expect(find.textContaining('主动聊天 · model · 另一家'), findsOneWidget);
    expect(_field('输入价格 / 百万 Token'), findsNothing);
    await _tap(tester, '关闭后台回顾');
    await tester.tap(find.text('仅在应用内显示').last);
    await tester.pumpAndSettle();
    await _tap(tester, '确认预算并允许后台回顾');
    final expected = reviewDestination(prefs)!;
    expect(expected.label, contains('测试模型服务'));
    expect(expected.label, isNot(contains('另一家')));
    expect(
      await notifier.save(
        pool.copyWith(
          assignments: {...pool.assignments, AiCapability.text: 'local::vl'},
        ),
      ),
      isTrue,
    );
    await tester.pumpAndSettle();
    expect(reviewDestination(prefs), expected);
    expect(await notifier.save(_pool()), isTrue);
    await tester.pumpAndSettle();
    expect(reviewDestination(prefs), isNull);
    expect(find.textContaining('原预算已暂停'), findsOneWidget);
    expect(find.text('关闭后台回顾'), findsOneWidget);
  });

  testWidgets('预算和后台授权分开，选择渠道和资料后才允许回顾，关闭立即撤销', (tester) async {
    final prefs = MemorySettingsPrefs();
    await _page(tester, prefs: prefs);
    await _tap(tester, '仅确认预算');
    expect(readBackgroundBudget(prefs).reviewVersion, isNull);
    await _tap(tester, '关闭后台回顾');
    await tester.tap(find.text('允许通知').last);
    await tester.pumpAndSettle();
    expect(readBackgroundBudget(prefs).reviewVersion, isNull);
    await _tap(tester, '允许用兴趣标签主动聊天');
    await _tap(tester, '本机检查日程，忙时不打扰');
    await _tap(tester, '确认预算并允许后台回顾');
    final saved = readBackgroundBudget(prefs);
    expect(saved.reviewVersion, isNotNull);
    expect(saved.reviewMode, ReviewMode.notify);
    expect(saved.reviewInterests, isTrue);
    expect(saved.checkCalendar, isTrue);
    expect((saved.quietStart, saved.quietEnd), (1380, 480));
    await _tap(tester, '关闭后台思考');
    expect(readBackgroundBudget(prefs).reviewVersion, isNull);
    expect(readBackgroundBudget(prefs).reviewInterests, isFalse);
  });

  testWidgets('AK2 首次展示不保存，支持接受建议、降低金额、关闭及暂不开启', (tester) async {
    final prefs = MemorySettingsPrefs();
    final container = await _page(tester, prefs: prefs);
    expect(find.textContaining('model · 测试模型服务'), findsOneWidget);
    expect(find.text('确认的每月 Token 上限'), findsOneWidget);
    expect(prefs.getString(kBackgroundBudgetPref), isNull);
    await _rates(tester, '10', '40');
    final suggestion = double.parse(_text(tester, '确认的每月金额上限'));
    expect(suggestion, greaterThan(0));
    expect(prefs.getString(kBackgroundBudgetPref), isNull);
    await _tap(tester, '仅确认预算');
    expect(readBackgroundBudget(prefs).monthlyLimit, suggestion);
    await tester.enterText(_field('确认的每月金额上限'), '1.25');
    await _tap(tester, '仅确认预算');
    expect(readBackgroundBudget(prefs).monthlyLimit, 1.25);
    expect(
      container.read(backgroundBudgetProvider).value?.modelAssignment,
      'provider::model',
    );
    await _tap(tester, '关闭后台思考');
    expect(readBackgroundBudget(prefs).enabled, isFalse);
    expect(readBackgroundBudget(prefs).confirmedAt, isNull);
    await _tap(tester, '暂不开启后台思考');
    expect(readBackgroundBudget(prefs).enabled, isFalse);
  });

  testWidgets('AK4、AK5 换模型清空单价，原额度暂停，重新估算不抬高上限', (tester) async {
    final prefs = MemorySettingsPrefs();
    final container = await _page(tester, prefs: prefs);
    await _rates(tester, '10', '40');
    await tester.enterText(_field('确认的每月金额上限'), '5');
    await _tap(tester, '仅确认预算');
    await container.read(modelPoolProvider.notifier).save(_pool(model: 'new'));
    await tester.pumpAndSettle();
    expect(find.textContaining('原预算已暂停'), findsOneWidget);
    expect(_text(tester, '输入价格 / 百万 Token'), isEmpty);
    expect(_text(tester, '输出价格 / 百万 Token'), isEmpty);
    expect(find.text('确认的每月 Token 上限'), findsOneWidget);
    expect(readBackgroundBudget(prefs).unit, BackgroundBudgetUnit.currency);
    await _rates(tester, '20', '80');
    expect(double.parse(_text(tester, '确认的每月金额上限')), 5);
    expect(readBackgroundBudget(prefs).modelAssignment, 'provider::model');
    await _tap(tester, '仅确认预算');
    expect(readBackgroundBudget(prefs).modelAssignment, 'provider::new');
    expect(readBackgroundBudget(prefs).monthlyLimit, 5);
    await container
        .read(modelPoolProvider.notifier)
        .save(_pool(model: 'new', url: 'https://other.test'));
    await tester.pumpAndSettle();
    expect(find.textContaining('原预算已暂停'), findsOneWidget);
    expect(_text(tester, '输入价格 / 百万 Token'), isEmpty);
    await _tap(tester, '仅确认预算');
    expect(readBackgroundBudget(prefs).unit, BackgroundBudgetUnit.tokens);
    expect(readBackgroundBudget(prefs).monthlyLimit, isNull);
  });

  testWidgets('改动假设后旧试算失效，拒绝非有限价格和小数 Token，支持手选用量', (tester) async {
    final prefs = MemorySettingsPrefs();
    await _page(tester, prefs: prefs);
    await tester.enterText(_field('每次输入 Token'), '-1');
    await tester.pumpAndSettle();
    expect(find.text('仅确认预算'), findsNothing);
    await _tap(tester, '重新估算');
    expect(find.textContaining('须为非负整数'), findsOneWidget);
    await tester.enterText(_field('每次输入 Token'), '2000');
    await _rates(tester, 'Infinity', '40');
    expect(find.textContaining('请输入非负单价'), findsOneWidget);
    expect(find.text('仅确认预算'), findsNothing);
    await _rates(tester, '0.000123', '40');
    await _tap(tester, '按 Token 限制用量');
    await tester.enterText(_field('确认的每月 Token 上限'), '0.6');
    await _tap(tester, '仅确认预算');
    expect(prefs.getString(kBackgroundBudgetPref), isNull);
    await tester.enterText(_field('确认的每月 Token 上限'), '900');
    await _tap(tester, '仅确认预算');
    expect(readBackgroundBudget(prefs).monthlyTokenLimit, 900);
    expect(_text(tester, '输入价格 / 百万 Token'), '0.000123');
  });

  testWidgets('轻偏好写入失败不显示已确认', (tester) async {
    final container = await _page(tester, prefs: _FailBudgetPrefs());
    await _tap(tester, '仅确认预算');
    expect(find.text('保存失败，请重试'), findsOneWidget);
    expect(container.read(backgroundBudgetProvider).value?.enabled, isFalse);
  });

  testWidgets('窄屏设置入口可以打开预算并取消，不改变已存设置', (tester) async {
    final prefs = MemorySettingsPrefs();
    await _page(tester, prefs: prefs, settings: true);
    await _tap(tester, '后台思考预算');
    expect(find.byType(BackgroundBudgetPage), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('暂不开启后台思考'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await _tap(tester, '暂不开启后台思考');
    expect(find.byType(BackgroundBudgetPage), findsNothing);
    expect(prefs.getString(kBackgroundBudgetPref), isNull);
  });

  testWidgets('预留前重读当前模型和已确认预算，旧任务不能沿用变更前的配置', (tester) async {
    final prefs = MemorySettingsPrefs();
    final container = await _page(tester, prefs: prefs);
    await _tap(tester, '仅确认预算');
    final previous = readBackgroundBudget(prefs);
    final ledger = container.read(backgroundBudgetLedgerProvider);
    Future<bool> reserve(int id) => ledger.reserve(
      requestId: id,
      assignment: previous.modelAssignment!,
      endpoint: previous.endpointId!,
      dataAuthorized: true,
      input: 200,
      maxOutput: 50,
    );
    expect(await reserve(1), isTrue);
    await prefs.setString(kModelPoolPref, _pool(model: 'changed').encode());
    expect(await reserve(2), isFalse);
    expect(
      await container.read(backgroundBudgetProvider.notifier).save(previous),
      isFalse,
    );
    await prefs.setString(kModelPoolPref, _pool().encode());
    await _tap(tester, '关闭后台思考');
    expect(await reserve(3), isFalse);
    expect((await ledger.usage()).reservedTokens, 250);
  });
}
