// ============================================================================
// test/agent/ledger_budget_briefing_extras_test.dart —— 简报「待确认账单」附加块
// ----------------------------------------------------------------------------
// 依据：docs/development/personal-agent-2026-12-10/workorders/PA-0D-gap.md
//       第 5 步（Q3）+ §5.4 测试计划
//       + docs/android/requirements/personal-agent-design-2026-12-10.md
//       第六章 2.3.3 / 2.4 / 2.9 Q3
//
// 【覆盖（三态 + 接线）】
//   ① 有 2 笔待确认账单 → extras **恰好 1 条**（条数 + 金额合计 + 确认入账
//      引导 + 无评价词），且**账目仓储零新增**、账单仍是 pending（只提醒不入账）；
//   ①b 同日重复调用幂等（仍 1 条、账单不翻倍）；
//   ② 当月没有待确认账单 → 空列表（且非扣款月不生成账单）；
//   ③ 读侧失败（ensure 先读失败 / ensure 成功后 store 读失败 / 读侧直接抛异常）
//      / 服务包未接 → 恰 1 条如实标「读取失败」（不伪装为 0）；
//   接线：`LocalBriefingBuilder` 两来源顺序拼接、各自 try/catch 标失败。
// ============================================================================

import 'package:cc_helper_app/agent/briefing.dart';
import 'package:cc_helper_app/agent/commands/ledger_budget_commands.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/ledger_budget_briefing.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// 频控存储（**内存**；记录已发过的本地日）。
class _MemoryFrequency implements BriefingFrequency {
  final Set<String> sent = <String>{};

  @override
  Future<bool> alreadySent(String dateKey) async => sent.contains(dateKey);

  @override
  Future<void> markSent(String dateKey) async {
    sent.add(dateKey);
  }
}

/// 可编排「从第 N 次读 `ledgerBudget` 起失败」的 [RawStore] 夹具。
///
/// [FakeRawStore.failReadKeys] 从**第一次**读就返回 ioError → 只能走到命令层
/// `ensureBillsForMonth` 先读失败那一支；本夹具让前 N-1 次读正常返回（空信封），
/// 从第 N 次起返回 ioError（[throwInsteadOfError] 时改成直接抛异常）——用来走
/// `ensureBillsForMonth` **成功之后**的 `store.loadState()` 读失败判定与外层
/// `on Object` 兜底。
class _FailAfterReadsRawStore implements RawStore {
  _FailAfterReadsRawStore(
    this.delegate, {
    required this.failFromRead,
    this.throwInsteadOfError = false,
  });

  final FakeRawStore delegate;

  /// 从第几次读（1 起算）开始失败。
  final int failFromRead;

  /// true = 抛异常（走 `on Object` 兜底）；false = 返回 ioError（走读错误态）。
  final bool throwInsteadOfError;

  /// 已读 `ledgerBudget` 键的次数（供断言确实走到了目标分支）。
  int ledgerBudgetReads = 0;

  @override
  Future<RawRead> read(String key) async {
    if (key == StorageKeys.ledgerBudget) {
      ledgerBudgetReads += 1;
      if (ledgerBudgetReads >= failFromRead) {
        if (throwInsteadOfError) {
          throw StateError('读侧抛错');
        }
        return const RawRead(RawReadState.ioError);
      }
    }
    return delegate.read(key);
  }

  @override
  Future<bool> write(String key, Object value) => delegate.write(key, value);

  @override
  Future<bool> remove(String key) => delegate.remove(key);

  @override
  Future<RawReadState> removeState(String key) => delegate.removeState(key);

  @override
  Future<T> transaction<T>(Future<T> Function() action) =>
      delegate.transaction(action);
}

/// 只接了记账 / 物品 / 待办 / 体重 / kit、**没有**预算订阅命令层的服务包。
ToolServices _servicesWithoutLedgerBudget() => ToolServices(
  ledger: InMemoryLedgerRepository(),
  expiry: InMemoryExpiryRepository(),
  todo: InMemoryTodoRepository(),
  weight: InMemoryWeightRepository(),
  kit: const TransitionalKitService(),
);

void main() {
  setUp(() => setDB(null));

  /// 登记一项订阅（夹具；失败即测试自己有问题，直接断言掉）。
  Future<void> addSubscription(
    ToolServices services, {
    required String name,
    required int amountCents,
    String period = 'monthly',
    String startMonthKey = '2026-12',
    int dayOfMonth = 10,
  }) async {
    final outcome = await services.ledgerBudgetCommands!.addSubscription(
      name: name,
      amountCents: amountCents,
      period: period,
      startMonthKey: startMonthKey,
      dayOfMonth: dayOfMonth,
    );
    expect(outcome.ok, isTrue, reason: '夹具订阅要能登记上（${outcome.reason}）');
  }

  group('ledgerBudgetBriefingExtras · 待确认账单附加块（Q3）', () {
    test('① 有 2 笔待确认账单 → 恰好 1 条中性提醒；账目零新增、账单仍 pending', () async {
      final services = buildDefaultToolServices();
      await addSubscription(
        services,
        name: '视频会员',
        amountCents: 2500,
        dayOfMonth: 10,
      );
      await addSubscription(
        services,
        name: '网盘',
        amountCents: 1500,
        dayOfMonth: 15,
      );

      final extras = await ledgerBudgetBriefingExtras(
        services: services,
        dateKey: '2026-12-20',
      );

      expect(extras, hasLength(1), reason: '两笔待确认也只出一条提醒');
      final item = extras.single;
      expect(item.title, kLedgerBudgetBriefingTitle);
      expect(item.route, kLedgerBudgetBriefingRoute);
      // 条数 + 金额合计（25.00 + 15.00 = 40.00）。
      expect(item.detail, contains('2 笔'));
      expect(item.detail, contains('合计 40.00 元'));
      // 引导：到数据中心 → 预算与订阅确认入账。
      expect(item.detail, contains('到数据中心'));
      expect(item.detail, contains('确认入账'));
      expect(item.state, BriefingBlockState.ok);
      expect(item.pinned, isFalse, reason: '只提醒，不抢占置顶位');
      // 不做消费评价（中性事实，无评价词；词表沿用工具层超支钉住用例）。
      for (final word in <String>['超支', '花太多', '花得太多', '建议', '省', '控制']) {
        expect(item.detail, isNot(contains(word)), reason: '文案不含「$word」');
      }
      // **只提醒、不自动入账**：账目仓储零新增。
      expect(await services.ledger.list(), isEmpty);
      // 账单仍是 pending（不确认、不忽略）。
      final state = await services.ledgerBudgetCommands!.store.loadState();
      expect(state.bills, hasLength(2));
      expect(state.bills.every((bill) => bill.isPending), isTrue);
    });

    test('①b 同日重复调用幂等：仍 1 条、账单不翻倍', () async {
      final services = buildDefaultToolServices();
      await addSubscription(
        services,
        name: '视频会员',
        amountCents: 2500,
        dayOfMonth: 10,
      );

      final first = await ledgerBudgetBriefingExtras(
        services: services,
        dateKey: '2026-12-20',
      );
      final second = await ledgerBudgetBriefingExtras(
        services: services,
        dateKey: '2026-12-20',
      );

      expect(first, hasLength(1));
      expect(second, hasLength(1));
      expect(second.single.detail, first.single.detail);
      final state = await services.ledgerBudgetCommands!.store.loadState();
      expect(state.bills, hasLength(1), reason: '每月只生成一条待确认账单');
    });

    test('② 当月没有待确认账单 → 空列表（非扣款月不生成账单）', () async {
      final services = buildDefaultToolServices();
      // 首次扣款月 2027-03 的季度订阅：2026-12 不是扣款月 → 不生成账单。
      await addSubscription(
        services,
        name: '按季的会员',
        amountCents: 9900,
        period: 'quarterly',
        startMonthKey: '2027-03',
        dayOfMonth: 10,
      );

      final extras = await ledgerBudgetBriefingExtras(
        services: services,
        dateKey: '2026-12-20',
      );

      expect(extras, isEmpty);
      final state = await services.ledgerBudgetCommands!.store.loadState();
      expect(state.bills, isEmpty, reason: '不是扣款月 → 一条都不生成');
    });

    test('③ 读侧失败 → 恰好 1 条如实标「读取失败」（不伪装为 0）', () async {
      final raw = FakeRawStore()..failReadKeys.add(StorageKeys.ledgerBudget);
      final services = ToolServices(
        ledger: InMemoryLedgerRepository(),
        expiry: InMemoryExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
        ledgerBudgetCommands: LedgerBudgetCommands(
          LedgerBudgetStore(rawStore: raw, queue: SerialWriteQueue()),
        ),
      );

      final extras = await ledgerBudgetBriefingExtras(
        services: services,
        dateKey: '2026-12-20',
      );

      expect(extras, hasLength(1));
      expect(extras.single.title, kLedgerBudgetBriefingTitle);
      expect(extras.single.detail, BriefingCopy.readFailed);
      expect(extras.single.state, BriefingBlockState.failed);
      expect(extras.single.detail, isNot(contains('0 笔')));
    });

    test('③a ensure 成功之后的 store 读失败 → 仍恰 1 条读取失败（异常不冒泡）', () async {
      // 第一次读（ensureBillsForMonth）拿到空信封 → 生成阶段成功；第二次读
      // （store.loadState）返 ioError → 走「ensure 之后的读侧失败」判定。
      final disk = FakeRawStore()
        ..seed(StorageKeys.ledgerBudget, LedgerBudgetStore.emptyEnvelope());
      final raw = _FailAfterReadsRawStore(disk, failFromRead: 2);
      final services = ToolServices(
        ledger: InMemoryLedgerRepository(),
        expiry: InMemoryExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
        ledgerBudgetCommands: LedgerBudgetCommands(
          LedgerBudgetStore(rawStore: raw, queue: SerialWriteQueue()),
        ),
      );

      final extras = await ledgerBudgetBriefingExtras(
        services: services,
        dateKey: '2026-12-20',
      );

      expect(
        raw.ledgerBudgetReads,
        2,
        reason: 'ensure 先读一次（成功）、loadState 再读一次（失败）',
      );
      expect(extras, hasLength(1), reason: '读失败只出一条，不冒充 0 条');
      expect(extras.single.title, kLedgerBudgetBriefingTitle);
      expect(extras.single.detail, BriefingCopy.readFailed);
      expect(extras.single.state, BriefingBlockState.failed);
    });

    test('③b 读侧直接抛异常 → 外层兜底仍恰 1 条读取失败，异常不冒泡', () async {
      final disk = FakeRawStore()
        ..seed(StorageKeys.ledgerBudget, LedgerBudgetStore.emptyEnvelope());
      final raw = _FailAfterReadsRawStore(
        disk,
        failFromRead: 2,
        throwInsteadOfError: true,
      );
      final services = ToolServices(
        ledger: InMemoryLedgerRepository(),
        expiry: InMemoryExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
        ledgerBudgetCommands: LedgerBudgetCommands(
          LedgerBudgetStore(rawStore: raw, queue: SerialWriteQueue()),
        ),
      );

      // 不包 try/catch：异常若冒泡出 extras，这里会直接失败。
      final extras = await ledgerBudgetBriefingExtras(
        services: services,
        dateKey: '2026-12-20',
      );

      expect(raw.ledgerBudgetReads, 2);
      expect(extras, hasLength(1));
      expect(extras.single.title, kLedgerBudgetBriefingTitle);
      expect(extras.single.detail, BriefingCopy.readFailed);
      expect(extras.single.state, BriefingBlockState.failed);
    });

    test('③ 服务包未接预算订阅命令层 → 同样如实标「读取失败」，不冒充没有账单', () async {
      final extras = await ledgerBudgetBriefingExtras(
        services: _servicesWithoutLedgerBudget(),
        dateKey: '2026-12-20',
      );

      expect(extras, hasLength(1));
      expect(extras.single.detail, BriefingCopy.readFailed);
      expect(extras.single.state, BriefingBlockState.failed);
    });
  });

  group('简报接线 · 两来源顺序拼接、各自 try/catch（Q3）', () {
    test('预算附加块与跨域附加块各自成块；跨域抛错只标它自己失败', () async {
      final services = buildDefaultToolServices();
      await addSubscription(
        services,
        name: '视频会员',
        amountCents: 2500,
        dayOfMonth: 10,
      );
      final builder = LocalBriefingBuilder(
        services: services,
        frequency: _MemoryFrequency(),
        // 固定「今天」= 2026-12-20（简报日期链；同一夹具的扣款日 12-10 已到）。
        clock: () => DateTime(2026, 12, 20, 9),
        extrasProvider: (String dateKey) async => throw StateError('跨域读失败'),
        ledgerBudgetExtrasProvider: (String dateKey) =>
            ledgerBudgetBriefingExtras(services: services, dateKey: dateKey),
      );

      final briefing = await builder.build();

      // 基础六块 + 跨域失败块 + 待确认账单块（本来源不置顶 → 追加在末尾）。
      expect(briefing.items, hasLength(8));
      expect(briefing.items[6].title, '联动提醒');
      expect(briefing.items[6].detail, BriefingCopy.readFailed);
      expect(briefing.items[6].state, BriefingBlockState.failed);
      expect(briefing.items[7].title, kLedgerBudgetBriefingTitle);
      expect(briefing.items[7].detail, contains('确认入账'));
      expect(briefing.items[7].state, BriefingBlockState.ok);
    });

    test('预算附加块提供方抛错 → 只这一块标失败，其余六块照常', () async {
      final services = buildDefaultToolServices();
      final builder = LocalBriefingBuilder(
        services: services,
        frequency: _MemoryFrequency(),
        clock: () => DateTime(2026, 12, 20, 9),
        ledgerBudgetExtrasProvider: (_) async => throw StateError('读失败'),
      );

      final briefing = await builder.build();

      expect(briefing.items, hasLength(7), reason: '六块标准 + 1 块读失败');
      expect(briefing.items.last.title, kLedgerBudgetBriefingTitle);
      expect(briefing.items.last.detail, BriefingCopy.readFailed);
      expect(briefing.items.last.state, BriefingBlockState.failed);
      for (final item in briefing.items.take(6)) {
        expect(item.state, BriefingBlockState.ok, reason: '其余六块照常');
      }
    });
  });
}
