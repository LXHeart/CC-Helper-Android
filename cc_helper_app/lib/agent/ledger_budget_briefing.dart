// ============================================================================
// agent/ledger_budget_briefing.dart —— 今日简报的「待确认账单」附加块（P1-3 · Q3）
// ----------------------------------------------------------------------------
// 依据：docs/development/personal-agent-2026-12-10/workorders/PA-0D-gap.md
//       第 5 步（Q3 简报附加块）
//       + docs/android/requirements/personal-agent-design-2026-12-10.md
//       第六章 2.3.3（每月一笔待确认账单）/ 2.4（绝不静默记账）/ 2.9 Q3
//       （已定：本批纳入，只提醒、不自动入账）
//
// 【口径】
//   · **只提醒、不入账**：本文件只做两件事——幂等生成当月待确认账单
//     （`ensureBillsForMonth`，生成本身不产生任何账目）与读快照；绝不调
//     `ledger.add`、绝不改账单状态（不确认、不忽略）。
//   · **与数据中心 `ledgerBudgetProvider` 同口径**（`ledgerBudgetProvider` 的
//     读法）：先 `ensureBillsForMonth` 再 `store.loadState()`，待确认账单 =
//     本月 + `isPending`。
//   · **不依赖 Flutter / provider**：经 `ToolServices.ledgerBudgetCommands`
//     取读侧，纯 Dart，可被纯 Dart 单测直接消费（简报本身在 agent 层聚合）。
//   · **读失败不伪装 0**（总则「不说谎」）：读不出来 / 生成不了 / 服务包未接
//     → 返回 1 条如实标「读取失败」的条目（`BriefingCopy.readFailed`），
//     不返回空列表冒充「今天没有待确认账单」。
//   · **中性事实、不评价**：一条提醒只写条数与金额合计 + 到数据中心确认入账
//     的引导，无「超支 / 花太多 / 建议 / 省」类评价词。
// ============================================================================

import '../core_logic/ledger/budget.dart' show budgetIsMonthKey;
import '../storage/storage_service.dart' show LedgerBudgetStore;
import 'briefing.dart' show BriefingBlockState, BriefingCopy, BriefingItem;
import 'data_repositories.dart' show ToolServices;

/// 简报附加块标题（有 / 无 / 读失败三态同题；`briefing.dart` 的兜底块同题）。
const String kLedgerBudgetBriefingTitle = '待确认账单';

/// 简报附加块点击落点（数据中心「记账」模块页；卡片在该页顶部）。
const String kLedgerBudgetBriefingRoute = 'ledger';

/// 当月待确认账单的简报附加块（**只提醒、不自动入账**）。
///
/// 返回：
///   · 有待确认账单 → **恰好 1 条**中性提醒（条数 + 金额合计 + 确认入账引导）；
///   · 没有 → 空列表（简报保持原六 / 七块，附加块机制零侵入）；
///   · 读不出来 → 1 条如实标「读取失败」的条目（**不伪装为 0**）。
///
/// [dateKey] = 简报所在本地日（`YYYY-MM-DD`）；月份与「今天」都由它推出
/// （简报的日期链，不另取系统时钟）。
Future<List<BriefingItem>> ledgerBudgetBriefingExtras({
  required ToolServices services,
  required String dateKey,
}) async {
  try {
    final commands = services.ledgerBudgetCommands;
    final monthKey = dateKey.length >= 7 ? dateKey.substring(0, 7) : '';
    // 服务包没接命令层 / 日期串不成形 → 这一块判断不了，如实标失败
    // （不冒充「没有待确认账单」）。
    if (commands == null || !budgetIsMonthKey(monthKey)) {
      return <BriefingItem>[_failedItem()];
    }
    // ⚠️ 与数据中心卡片同口径：读时按需生成当月待确认账单（幂等；生成本身
    //   不产生任何账目）。生成不成功 → 当月账单集合不确定，如实标失败。
    final ensured = await commands.ensureBillsForMonth(
      monthKey: monthKey,
      todayIso: dateKey,
    );
    if (!ensured.ok) return <BriefingItem>[_failedItem()];
    final state = await commands.store.loadState();
    if (LedgerBudgetStore.isReadError(state.state)) {
      return <BriefingItem>[_failedItem()];
    }
    var count = 0;
    var totalCents = 0;
    var deferredCount = 0;
    for (final bill in state.bills) {
      if (bill.monthKey.compareTo(monthKey) > 0) continue;
      if (bill.isDeferred) {
        deferredCount += 1;
        continue;
      }
      if (!bill.isPending) continue;
      count += 1;
      totalCents += bill.amountCents;
    }
    if (count == 0 && deferredCount == 0) return const <BriefingItem>[];
    return <BriefingItem>[
      BriefingItem(
        title: kLedgerBudgetBriefingTitle,
        detail: _detail(
          count: count,
          totalCents: totalCents,
          deferredCount: deferredCount,
        ),
        route: kLedgerBudgetBriefingRoute,
      ),
    ];
  } on Object {
    // 读侧抛错 / 数据形状不认识 → 如实标失败（不伪装为 0，不影响其余块）。
    return <BriefingItem>[_failedItem()];
  }
}

/// 中性提醒文案（条数 + 金额合计 + 确认入账引导；**无评价词**）。
String _detail({
  required int count,
  required int totalCents,
  required int deferredCount,
}) =>
    '待确认 $count 笔 · 合计 ${BriefingCopy.yuan(totalCents)} 元'
    '${deferredCount > 0 ? ' · 已延后 $deferredCount 笔' : ''} · '
    '到数据中心 → 预算与订阅确认入账';

/// 如实标「读取失败」的条目（口径同 `briefing.dart` `_extras` 的失败块）。
BriefingItem _failedItem() => const BriefingItem(
  title: kLedgerBudgetBriefingTitle,
  detail: BriefingCopy.readFailed,
  route: kLedgerBudgetBriefingRoute,
  state: BriefingBlockState.failed,
);
