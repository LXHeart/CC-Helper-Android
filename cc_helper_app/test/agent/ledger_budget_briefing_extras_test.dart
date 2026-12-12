// ============================================================================
// test/agent/ledger_budget_briefing_extras_test.dart —— Q3 简报附加块三态
// ----------------------------------------------------------------------------
// 依据：工单 PA-0D-gap 第 5 步 / 5.4 节 + 设计文档第六章 2.9 Q3
//       （✅ 已定 2026-12-10：简报纳入待确认账单提醒；**只提醒、不自动入账**）
//       + 总则「不说谎」（读失败如实标「读取失败」，不伪装为 0）。
//
// 【三态】
//   ① 有 2 笔待确认账单 → extras 恰 1 条：条数 + 金额合计 + 确认入账引导、
//      无评价词；**账目仓储零新增**（生成账单不产生任何账目）；账单状态
//      仍是 pending；重复读幂等（账单不翻倍）；
//   ② 无待确认账单 → 空列表（简报保持原块数的输入）；
//   ③ 读侧失败（快照 ioError / 命令层未接）→ 恰 1 条如实标「读取失败」
//      的条目（对齐 cross_domain_test 的读失败先例口径）。
//
// 【接线形态】extras 挂进 LocalBriefingBuilder → 有账单时简报 6 + 1 块、
//   账单块（非置顶）追加在基础块之后。
// ============================================================================

import 'package:cc_helper_app/agent/briefing.dart';
import 'package:cc_helper_app/agent/commands/ledger_budget_commands.dart';
import 'package:cc_helper_app/agent/date_utils.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/ledger_budget_briefing.dart';
import 'package:cc_helper_app/agent/tools/ledger_tools.dart' show formatMoney;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// `YYYY-MM-DD` → `YYYY-MM`（与 extras 函数同一切法）。
String _monthKeyOf(String dateKey) => dateKey.substring(0, 7);

/// 登记两个月付订阅（扣款日都是 1 号：≤ 当天任意日期 → 当月已生成账单；
/// `startMonthKey` = 当月 → 当月即首个扣款月）。金额 2500 + 3500 = 6000 分。
Future<void> _addTwoSubscriptions(LedgerBudgetCommands commands) async {
  final monthKey = _monthKeyOf(todayIso());
  final addA = await commands.addSubscription(
    name: '视频会员',
    amountCents: 2500,
    dayOfMonth: 1,
    startMonthKey: monthKey,
  );
  final addB = await commands.addSubscription(
    name: '云盘会员',
    amountCents: 3500,
    categoryId: 'entertainment',
    dayOfMonth: 1,
    startMonthKey: monthKey,
  );
  expect(addA.ok, isTrue, reason: '订阅 A 登记成功是本组前置');
  expect(addB.ok, isTrue, reason: '订阅 B 登记成功是本组前置');
}

/// 频控存储（内存；接线用例用）。
class _MemoryFrequency implements BriefingFrequency {
  final Set<String> sent = <String>{};

  @override
  Future<bool> alreadySent(String dateKey) async => sent.contains(dateKey);

  @override
  Future<void> markSent(String dateKey) async {
    sent.add(dateKey);
  }
}

void main() {
  group('ledgerBudgetBriefingExtras · 三态（工单 5.4）', () {
    test('①有 2 笔待确认账单 → 恰 1 条；账目零新增；账单仍 pending；幂等', () async {
      final services = buildDefaultToolServices();
      final commands = services.ledgerBudgetCommands!;
      await _addTwoSubscriptions(commands);
      final today = todayIso();

      // 前置：还没记过任何账目。
      final entriesBefore = await services.ledger.list();
      expect(entriesBefore, isEmpty);

      final extras = await ledgerBudgetBriefingExtras(services, today);
      expect(extras, hasLength(1), reason: '待确认账单提醒恰好 1 条');
      final item = extras.single;
      expect(item.title, '待确认账单');
      expect(item.detail, contains('2 笔'), reason: '条数');
      expect(
        item.detail,
        contains(formatMoney(6000)),
        reason: '金额合计 25.00 + 35.00 = ¥60.00（格式与工具层同一函数）',
      );
      expect(item.detail, contains('确认入账'), reason: '引导');
      expect(item.detail, contains('数据中心'), reason: '引导落点');
      // 中性事实：无评价词（与预算呈现纪律同口径，工单纪律对照表 #1）。
      expect(item.detail, isNot(contains('超支')));
      expect(item.detail, isNot(contains('花太多')));
      expect(item.detail, isNot(contains('建议')));
      expect(item.detail, isNot(contains('省')));
      expect(item.state, BriefingBlockState.ok);
      expect(item.pinned, isFalse, reason: 'Q3 未定义置顶语义 → 默认不置顶');
      expect(item.route, 'ledger', reason: '落点 = 数据中心记账模块的预算与订阅卡');

      // ⚠️ 只提醒不入账：账目仓储零新增（生成账单 ≠ 记账）。
      final entriesAfter = await services.ledger.list();
      expect(entriesAfter, isEmpty, reason: '生成本身不产生任何账目');

      // 账单状态仍是 pending（extras 不确认、不忽略）。
      final state = await commands.store.loadState();
      expect(state.bills, hasLength(2));
      expect(state.bills.every((bill) => bill.isPending), isTrue);

      // 幂等读侧：再读一次 → 账单不翻倍、提醒仍恰 1 条、账目仍零。
      final extrasAgain = await ledgerBudgetBriefingExtras(services, today);
      expect(extrasAgain, hasLength(1));
      final stateAgain = await commands.store.loadState();
      expect(stateAgain.bills, hasLength(2));
      expect(stateAgain.bills.every((bill) => bill.isPending), isTrue);
      expect(await services.ledger.list(), isEmpty);
    });

    test('②无待确认账单 → 空列表（简报保持原块数的输入）', () async {
      final services = buildDefaultToolServices();
      final extras = await ledgerBudgetBriefingExtras(services, todayIso());
      expect(extras, isEmpty);
    });

    test('③a 快照读不出来（ioError）→ 恰 1 条「读取失败」条目', () async {
      final raw = FakeRawStore()
        ..failReadKeys.add(LedgerBudgetStore.ledgerBudgetKey);
      final commands = LedgerBudgetCommands(
        LedgerBudgetStore(rawStore: raw, queue: SerialWriteQueue()),
      );
      final services = ToolServices(
        ledger: InMemoryLedgerRepository(),
        expiry: InMemoryExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
        ledgerBudgetCommands: commands,
      );
      final extras = await ledgerBudgetBriefingExtras(services, todayIso());
      expect(extras, hasLength(1), reason: '读失败也如实占一块，不伪装为空');
      expect(extras.single.title, '待确认账单');
      expect(extras.single.detail, BriefingCopy.readFailed);
      expect(extras.single.state, BriefingBlockState.failed);
      expect(extras.single.route, 'ledger');
    });

    test('③b 命令层未接（ledgerBudgetCommands 为 null）→ 同口径「读取失败」', () async {
      final services = ToolServices(
        ledger: InMemoryLedgerRepository(),
        expiry: InMemoryExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
      );
      final extras = await ledgerBudgetBriefingExtras(services, todayIso());
      expect(extras, hasLength(1));
      expect(extras.single.title, '待确认账单');
      expect(extras.single.detail, BriefingCopy.readFailed);
      expect(extras.single.state, BriefingBlockState.failed);
    });
  });

  group('ledgerBudgetBriefingExtras · 进简报（接线形态）', () {
    test('有 2 笔待确认账单 → 简报 6 + 1 块；账单块追加在基础块之后', () async {
      final services = buildDefaultToolServices();
      await _addTwoSubscriptions(services.ledgerBudgetCommands!);
      final builder = LocalBriefingBuilder(
        services: services,
        frequency: _MemoryFrequency(),
        ledgerBudgetExtrasProvider: (String dateKey) =>
            ledgerBudgetBriefingExtras(services, dateKey),
      );
      final briefing = await builder.build();
      expect(briefing.items, hasLength(7), reason: '基础六块 + 待确认账单一块');
      expect(briefing.items.first.title, '物品', reason: '无置顶块 → 基础块顺序不变');
      expect(briefing.items.last.title, '待确认账单');
      expect(briefing.items.last.detail, contains('确认入账'));
      expect(briefing.items.last.state, BriefingBlockState.ok);
    });
  });
}
