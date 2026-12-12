// ============================================================================
// agent/ledger_budget_briefing.dart —— 简报「待确认账单」附加块（Q3 · 只读）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/personal-agent-design-2026-12-10.md
//       第六章 2.9 Q3（✅ 已定 2026-12-10：本批纳入；有待确认账单时在简报里
//       以联动附加块呈现，与简报「6 块基础 + 联动附加块」口径协调；
//       **只提醒、不自动入账**）
//       + 工单 docs/development/personal-agent-2026-12-10/workorders/
//         PA-0D-gap.md 第 5 步 / 第 5.4 节（三态测试）
//       + 总则「不说谎」（读失败如实标「读取失败」，不伪装为 0）。
//
// 【口径全记录】
//   · **读口径与 `ledgerBudgetProvider` 同一**（data_center_controller.dart）：
//     幂等 `ensureBillsForMonth`（按需生成当月待确认账单；**生成本身不产生
//     任何账目**）+ store 读侧 `loadState` + 当月 `isPending` 过滤；
//   · **不依赖 Flutter provider**：纯 Dart 函数，读侧经
//     `ToolServices.ledgerBudgetCommands` 注入（与工具层同一条命令层链）；
//   · **只提醒**：本函数零写账目、零改账单状态——三态测试钉住
//     「调用前后账目仓储零新增、账单状态仍是 pending」；
//   · **中性事实**：条数 + 金额合计 + 确认入账引导；无评价词
//     （不出现「超支 / 花太多 / 建议 / 省」，与预算呈现纪律同口径）。
// ============================================================================

import 'briefing.dart';
import 'data_repositories.dart';
import 'storage/envelope.dart' show PendingBill;
import 'storage/storage_service.dart' show LedgerBudgetStore;
import 'tools/ledger_tools.dart' show formatMoney;

/// 简报「待确认账单」附加块的块标题（Q3）。
const String kLedgerBudgetBriefingTitle = '待确认账单';

/// 简报「待确认账单」附加块的落点路由（数据中心记账模块 = 预算与订阅卡）。
const String kLedgerBudgetBriefingRoute = 'ledger';

/// 读当月待确认账单，拼成简报附加块（**恰好 0 或 1 条**）。
///
/// · 有待确认账单 → 恰 1 条中性提醒（条数 + 金额合计 + 引导到数据中心
///   「预算与订阅」确认入账）；
/// · 无待确认账单 → 空列表（简报保持原块数，附加块机制零侵入）；
/// · 读失败（命令层未接 / 快照读不出来 / 幂等生成抛错）→ 恰 1 条如实标
///   「读取失败」的条目（**不伪装为 0**、不抛——失败语义在块内如实呈现，
///   文案模式沿用 `LocalBriefingBuilder._extras` 既有失败块口径）。
///
/// [dateKey] = 简报当日（`YYYY-MM-DD`，与 LocalBriefingBuilder 的日期键
/// 同源）；当月 = 其前 7 位。
Future<List<BriefingItem>> ledgerBudgetBriefingExtras(
  ToolServices services,
  String dateKey,
) async {
  try {
    final commands = services.ledgerBudgetCommands;
    if (commands == null) {
      // 命令层未接（过渡期内存包不接的形态）→ 与工具层同语义如实失败。
      return <BriefingItem>[_failedItem()];
    }
    final monthKey = dateKey.length >= 7 ? dateKey.substring(0, 7) : '';
    // ⚠️ 与 provider 同口径：查询时按需生成当月待确认账单（幂等；
    //    **生成本身不产生任何账目**——生成只写账单键，零账目写入）。
    if (monthKey.isNotEmpty) {
      await commands.ensureBillsForMonth(monthKey: monthKey, todayIso: dateKey);
    }
    final state = await commands.store.loadState();
    if (LedgerBudgetStore.isReadError(state.state)) {
      return <BriefingItem>[_failedItem()];
    }
    final pending = state.bills
        .where(
          (PendingBill bill) => bill.monthKey == monthKey && bill.isPending,
        )
        .toList();
    if (pending.isEmpty) return const <BriefingItem>[];
    var totalCents = 0;
    for (final bill in pending) {
      totalCents += bill.amountCents;
    }
    return <BriefingItem>[
      BriefingItem(
        title: kLedgerBudgetBriefingTitle,
        detail:
            '本月待确认 ${pending.length} 笔 · 合计 ${formatMoney(totalCents)}'
            ' · 到数据中心「预算与订阅」确认入账',
        route: kLedgerBudgetBriefingRoute,
      ),
    ];
  } on Object {
    // 读链路抛错 → 如实标「读取失败」，不伪装为空 / 0。
    return <BriefingItem>[_failedItem()];
  }
}

/// 读失败块（如实标「读取失败」；F9.5：读失败 ≠ 0）。
BriefingItem _failedItem() {
  return BriefingItem(
    title: kLedgerBudgetBriefingTitle,
    detail: BriefingCopy.readFailed,
    route: kLedgerBudgetBriefingRoute,
    state: BriefingBlockState.failed,
  );
}
