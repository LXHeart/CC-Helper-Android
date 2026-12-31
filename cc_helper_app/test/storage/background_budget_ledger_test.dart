import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/settings/background_budget.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/background_budget_ledger.dart';
import 'package:cc_helper_app/storage/file_raw_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/settings_backup.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';

BackgroundBudgetConfig _tokens({int limit = 1000, int daily = 6}) =>
    BackgroundBudgetConfig(
      enabled: true,
      modelAssignment: 'vendor::one',
      endpointId: 'host',
      monthlyTokenLimit: limit,
      dailyThoughtLimit: daily,
      confirmedAt: DateTime.utc(2027, 4),
    );

BackgroundBudgetConfig _money({bool changed = false, double limit = 7.2}) =>
    BackgroundBudgetConfig(
      enabled: true,
      modelAssignment: changed ? 'vendor::two' : 'vendor::one',
      endpointId: 'host',
      unit: BackgroundBudgetUnit.currency,
      monthlyLimit: limit,
      inputPricePerMillion: changed ? 20 : 10,
      outputPricePerMillion: changed ? 80 : 40,
      confirmedAt: DateTime.utc(2027, 4),
    );

Future<bool> _reserve(
  BackgroundBudgetLedger ledger,
  int id, {
  int input = 500,
  int output = 300,
  bool authorized = true,
  bool changed = false,
  String endpoint = 'host',
}) => ledger.reserve(
  requestId: id,
  assignment: changed ? 'vendor::two' : 'vendor::one',
  endpoint: endpoint,
  dataAuthorized: authorized,
  input: input,
  maxOutput: output,
);

Future<Directory> _directory() async {
  final directory = await Directory.systemTemp.createTemp('cc-budget-test-');
  addTearDown(() => directory.delete(recursive: true));
  return directory;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeRawStore raw;
  late DateTime now;
  late BackgroundBudgetConfig config;
  BackgroundBudgetLedger open(RawStore store) =>
      BackgroundBudgetLedger(store, () async => config, now: () => now);
  late BackgroundBudgetLedger ledger;

  setUp(() {
    raw = FakeRawStore();
    config = _tokens();
    now = DateTime(2027, 4, 30, 23, 59);
    ledger = open(raw);
  });

  test('跨引擎用量只记录功能和用量，隐藏带参数或疑似密钥的模型名', () async {
    var request = 0;
    for (final model in [
      'vendor::secret?private=value',
      'vendor::SK-sample',
      'vendor::a\nprivate',
    ]) {
      expect(
        await ledger.reserve(
          requestId: ++request,
          assignment: 'vendor::one',
          endpoint: 'host',
          dataAuthorized: true,
          capability: 'review',
          model: model,
          input: 10,
          maxOutput: 30,
        ),
        isTrue,
      );
      expect(await ledger.settle(request, input: 8, output: 12), isTrue);
      final usage = await open(raw).usage();
      expect(usage.lastModel, isNull);
      expect(usage.lastTokens, 20);
      expect(usage.lastCapability, 'review');
      expect(
        raw.disk[BackgroundBudgetLedger.storageName],
        isNot(contains('vendor::')),
      );
    }
  });

  test('AK2、AK5 未确认、无授权、端点或模型不符时不占额度', () async {
    config = config.disabled();
    expect(await _reserve(ledger, 1), isFalse);
    config = _tokens();
    expect(await _reserve(ledger, 2, authorized: false), isFalse);
    expect(await _reserve(ledger, 3, changed: true), isFalse);
    expect(await _reserve(ledger, 4, endpoint: 'another'), isFalse);
    expect(raw.writeLog, isEmpty);
  });

  test('AK4 旧模型已用 3 元、预留 0.20 元，提价换模型后只剩 4 元', () async {
    config = _money();
    expect(await _reserve(ledger, 1, input: 300000, output: 0), isTrue);
    expect(await ledger.settle(1, input: 300000, output: 0), isTrue);
    expect(await _reserve(ledger, 2, input: 20000, output: 0), isTrue);
    config = _money(changed: true);
    final usage = await open(raw).usage();
    expect(usage.usedYuan, 3);
    expect(usage.reservedYuan, 0.2);
    expect(usage.remainingYuan(config.monthlyLimit!), 4);
    expect(
      await _reserve(ledger, 3, changed: true, input: 200001, output: 0),
      isFalse,
    );
    expect(
      await _reserve(ledger, 3, changed: true, input: 200000, output: 0),
      isTrue,
    );
    expect(await ledger.settle(2, input: 20000, output: 0), isTrue);
    expect((await ledger.usage()).remainingYuan(7.2), 0);
    expect((await ledger.usage()).usedYuan, 3.2);
    config = _money(changed: true, limit: 1);
    expect(await _reserve(ledger, 4, changed: true), isFalse);
  });

  test('AF3 两个真实文件实例争抢最后 1000 Token，只能预留一份 800', () async {
    final dir = await _directory();
    final a = open(FileRawStore(dir));
    final b = open(FileRawStore(dir));
    final accepted = await Future.wait([_reserve(a, 1), _reserve(b, 2)]);
    expect(accepted.where((ok) => ok), hasLength(1));
    final id = accepted.indexOf(true) + 1;
    expect((await a.usage()).reservedTokens, 800);
    expect(await _reserve(b, id, input: 1, output: 1), isFalse);
    expect(await b.settle(id, input: 400, output: 100), isTrue);
    final usage = await a.usage();
    expect(usage.remainingTokens(1000), 500);
    expect(usage.today, 1);
    expect(usage.pending, 0);
    expect(await a.releaseUnsent(id), isFalse);
    expect(await _reserve(a, 3, input: 400, output: 100), isTrue);
    expect(await b.releaseUnsent(3), isTrue);
    expect((await a.usage()).today, 1);
    expect((await a.usage()).remainingTokens(1000), 500);
  });

  test('AF4 上月未知结果保留，跨月迟到回执只结算一次', () async {
    expect(await _reserve(ledger, 1), isTrue);
    final restart = open(raw);
    expect((await restart.usage()).pending, 1);
    expect(await _reserve(restart, 1), isFalse);
    now = DateTime(2027, 5, 1);
    expect((await restart.usage()).today, 0);
    expect(await _reserve(restart, 2), isTrue);
    expect(await restart.settle(1, input: 150, output: 100), isTrue);
    expect(await restart.settle(1, input: 600, output: 100), isFalse);
    expect((await restart.usage()).remainingTokens(1000), 200);
    now = DateTime(2027, 4, 30);
    expect((await restart.usage()).usedTokens, 250);
  });

  test('AF1、AK6 沉默仍计一次，换日只重置日次数，降额后停止新预留', () async {
    now = DateTime(2027, 4, 9);
    config = _tokens(daily: 3);
    for (var i = 1; i <= 3; ++i) {
      expect(await _reserve(ledger, i, input: 100, output: 100), isTrue);
      expect(await ledger.settle(i, input: 100, output: 0), isTrue);
    }
    expect(await _reserve(ledger, 4, input: 1, output: 1), isFalse);
    now = DateTime(2027, 4, 10);
    expect((await ledger.usage()).today, 0);
    expect((await ledger.usage()).remainingTokens(1000), 700);
    config = _tokens(limit: 299);
    expect(await _reserve(ledger, 5, input: 1, output: 1), isFalse);
    config = _money();
    expect((await ledger.usage()).remainingYuan(7.2), isNull);
    expect(await _reserve(ledger, 6), isFalse);
  });

  test('不以空账本覆盖损坏记录，写失败不放行，结算失败保留预留', () async {
    const key = BackgroundBudgetLedger.storageName;
    raw.failReadKeys.add(key);
    expect(await _reserve(ledger, 1), isFalse);
    raw.failReadKeys.clear();
    raw.failWriteKeys.add(key);
    expect(await _reserve(ledger, 1), isFalse);
    raw.failWriteKeys.clear();
    expect(await _reserve(ledger, 1), isTrue);
    raw.failWriteKeys.add(key);
    expect(await ledger.settle(1, input: 150, output: 0), isFalse);
    expect((await ledger.usage()).reservedTokens, 800);
    raw.failWriteKeys.clear();
    raw.seed(key, '{bad');
    expect(await _reserve(ledger, 2), isFalse);
    expect(raw.disk[key], '{bad');
  });

  test('真实导出只带草稿，即使导入携带开启状态也要求重确认，本机用量保留', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = SharedSettingsPrefs(await SharedPreferences.getInstance());
    final store = FileRawStore(await _directory());
    final queue = SerialWriteQueue();
    final service = StorageService(
      rawStore: store,
      todoStore: TodoStore(rawStore: store, queue: queue),
      queue: queue,
    );
    await service.load();
    expect(await writeBackgroundBudget(prefs, config), isTrue);
    expect(await _reserve(open(store), 1), isTrue);
    final before = await SettingsBackup.read();
    final backup = await service.exportBackup();
    expect(backup.ok, isTrue, reason: backup.reason);
    final exported = jsonDecode(backup.json!) as Map<String, dynamic>;
    final settings = exported['settings'] as Map<String, dynamic>;
    final values = settings['values'] as Map<String, dynamic>;
    final draft = BackgroundBudgetConfig.fromJson(
      jsonDecode(values[kBackgroundBudgetPref] as String),
    );
    expect(draft.enabled, isFalse);
    expect(draft.confirmedAt, isNull);
    expect(draft.modelAssignment, 'unassigned');
    expect(draft.endpointId, 'unassigned');
    expect(draft.monthlyTokenLimit, 1000);
    expect(readBackgroundBudget(prefs).enabled, isTrue);
    expect(backup.json, isNot(contains(BackgroundBudgetLedger.storageName)));
    values[kBackgroundBudgetPref] = jsonEncode(config.toJson());
    final result = await service.restoreBackup({
      'schemaVersion': 5,
      'settings': settings,
    }, {});
    expect(result.ok, isTrue, reason: result.reason);
    expect(readBackgroundBudget(prefs).enabled, isFalse);
    expect((await open(store).usage()).reservedTokens, 800);
    expect(await SettingsBackup.write(before.value!), isTrue);
    expect(readBackgroundBudget(prefs).enabled, isTrue);
  });
}
