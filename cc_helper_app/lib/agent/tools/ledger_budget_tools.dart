// ============================================================================
// agent/tools/ledger_budget_tools.dart —— 记账闭环工具族（P1-3）
// ----------------------------------------------------------------------------
// 依据：审阅报告 P1-3（记账闭环：预算 + 订阅/固定支出）+ 设计文档
// `docs/android/requirements/ledger/p1-3-budget-subscription.md`。
//
//
// · **中性呈现、不评价消费**：预算查询只给「预算 / 已支出 / 已用 X%」
// 三个事实，不出任何消费评价与建议；超 100% 也只呈现数字本身；
// · **订阅账单绝不静默记账**：账单只生成**待确认**项，入账必须经
// `ledger.subscription.confirm`（用户一点确认才落库）；
// · **PRD 排除项松动点（已裁决：选 A，2026-12-10）**：PRD 明确排除消费
// 评价/预算；本批只做两件中性事实功能，仍排除消费评价与消费建议
// （见主设计文档第六章 §2.0）。
//
//
// · 写路径只经 [LedgerBudgetCommands]（本层不另开第二条落库路径）；
// · 账单确认走 `lib/agent/ledger_budget_billing.dart` 的共享流（与数据
// 中心同一条，AUX-AC-31）；
// · 预算金额与订阅金额复用 ledger.add 的整数分解析（两位小数合法、超两位
// 与越界拒绝）；
// · 查询时按需生成当月待确认账单（`ensureBillsForMonth`，幂等，不重复
// 生成；生成本身不产生任何账目）；
// · 删除订阅走确认门（OV-6）；多候选走歧义阶梯，不猜；
// · 金额一律整数分；日期一律 `YYYY-MM-DD` 业务归属；未来扣款日不入账。
// ============================================================================

import '../../core_logic/ledger/budget.dart'
    show
        budgetApplicablePeriodKeyOf,
        budgetIsMonthKey,
        budgetIsPeriod,
        budgetIsPeriodType,
        budgetMonthsCoveredBy,
        budgetPeriodRangeOf,
        budgetPeriodSpanMonths,
        budgetPeriodTypeCustom,
        budgetPeriodTypeMonth,
        budgetPermilleText,
        budgetSpentInPeriod,
        budgetUsedPermille,
        kBudgetCustomPeriodMaxMonths;
import '../../storage/envelope.dart';
import '../card_helpers.dart';
import '../commands/command_outcome.dart';
import '../commands/ledger_budget_commands.dart';
import '../data_repositories.dart';
import '../date_utils.dart';
import '../domain_models.dart';
import '../json_utils.dart';
import '../ledger_budget_billing.dart';
import '../tool_executor.dart' show originArgsOf;
import '../tool_registry.dart';
import 'ledger_tools.dart' show formatMoney, parseLedgerAmountFen;

/// 记账闭环工具族（8 项：预算 2 + 订阅 6；Q4 暴露暂停/启用）。
class LedgerBudgetTools {
  /// 构造工具族（无状态）。
  const LedgerBudgetTools();

  /// 全部记账闭环工具。
  List<ToolSpec> specs() => const <ToolSpec>[
    LedgerBudgetSetTool(),
    LedgerBudgetQueryTool(),
    LedgerSubscriptionAddTool(),
    LedgerSubscriptionQueryTool(),
    LedgerSubscriptionConfirmTool(),
    LedgerSubscriptionDismissTool(),
    LedgerSubscriptionDeleteTool(),
    LedgerSubscriptionSetActiveTool(),
  ];
}

/// 记账闭环工具基类（命令层取用 + 原因码渲染）。
abstract class _LedgerBudgetTool extends ToolSpec {
  /// 构造工具。
  const _LedgerBudgetTool({
    required super.id,
    required super.description,
    required super.jsonSchema,
    super.isWrite = false,
    super.needsConfirm = false,
  }) : super(module: CardModule.ledger);

  /// 取记账闭环命令层（未接 → 如实失败，不静默成功）。
  LedgerBudgetCommands commandsOf(ToolContext ctx) {
    final services = ctx.requireServices();
    final commands = services.ledgerBudgetCommands;
    if (commands == null) {
      throw const ToolReadException('预算与订阅存储还没接上，这条操作暂时用不了。');
    }
    return commands;
  }

  /// 命令失败 → 失败卡（OV-2：如实失败，无成功文案）。
  ToolResult failOf(String code, {String summary = '这条没记上'}) => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.ledger,
      summary: summary,
      reason: ledgerBudgetReasonText(code),
    ),
  );

  /// 缺字段 → 追问一次（OV-5：不猜值）。
  ToolResult askField(String field, String question) => ToolResult(
    status: ToolStatus.needsInput,
    card: CardPayload(
      kind: CardKind.result,
      module: CardModule.ledger,
      summary: '还差一点信息',
      statusLabel: statusLabelFor(ToolStatus.needsInput),
      status: ToolStatus.needsInput,
    ),
    followUp: MissingFieldFollowUp(field: field, question: question),
  );

  /// 读快照（预算 + 订阅 + 账单；读失败 → 抛 [ToolReadException]）。
  Future<
    ({
      List<MonthlyBudget> budgets,
      List<Subscription> subscriptions,
      List<PendingBill> bills,
    })
  >
  snapshotOf(LedgerBudgetCommands commands) async {
    final outcome = await commands.read();
    if (!outcome.ok || outcome.data == null) {
      throw ToolReadException(ledgerBudgetReasonText(outcome.reason));
    }
    final data = outcome.data! as Map<String, dynamic>;
    return (
      budgets: (data['budgets'] as List<dynamic>)
          .map(
            (dynamic raw) => MonthlyBudget.fromMap(raw as Map<String, dynamic>),
          )
          .toList(),
      subscriptions: (data['subscriptions'] as List<dynamic>)
          .map(
            (dynamic raw) => Subscription.fromMap(raw as Map<String, dynamic>),
          )
          .toList(),
      bills: (data['bills'] as List<dynamic>)
          .map(
            (dynamic raw) => PendingBill.fromMap(raw as Map<String, dynamic>),
          )
          .toList(),
    );
  }

  /// 月份参数解析（`month` / `scope`；默认本月；非法 → null 由调用方报）。
  String? monthOf(Map<String, Object> args, ToolContext ctx) {
    final monthArg = asString(args['month']);
    if (monthArg != null && monthArg.isNotEmpty) {
      return budgetIsMonthKey(monthArg) ? monthArg : null;
    }
    final today = ctx.todayIso();
    if (asString(args['scope']) == 'last') {
      final now = ctx.clock();
      return formatIsoDate(DateTime(now.year, now.month - 1, 1))
          .substring(0, 7);
    }
    return today.substring(0, 7);
  }
}

/// 订阅周期中文标签（只做展示，不参与任何判定）。
String subscriptionPeriodLabel(String period) => switch (period) {
  'quarterly' => '每季度',
  'yearly' => '每年',
  _ => '每月',
};

/// `ledger.budget.set` —— 设预算（只存金额，不评价消费；Q1：周期自选）。
class LedgerBudgetSetTool extends _LedgerBudgetTool {
  /// 构造工具。
  const LedgerBudgetSetTool()
    : super(
        id: 'ledger.budget.set',
        description:
            '设置预算金额（元）。默认按自然月：不填月份就是本月；'
            '同周期重复设置会覆盖。也可设自定义周期：periodType 填 custom '
            '并给出起止日（YYYY-MM-DD），此时以起止为准、month 不生效；'
            '自定义周期与已有预算的日期区间重叠会被拒绝。'
            '只记录预算数字，不评价消费。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'amount': <String, Object>{
        'type': 'number',
        'description': '预算金额（元）。0.01–9999999.99，最多两位小数。',
      },
      'month': <String, Object>{
        'type': 'string',
        'description': '月份 YYYY-MM，默认本月；periodType 为 custom 时不生效。',
      },
      'periodType': <String, Object>{
        'type': 'string',
        'enum': <String>['month', 'custom'],
        'description': '预算周期：month 自然月（默认）/ custom 自定义起止。',
      },
      'periodStart': <String, Object>{
        'type': 'string',
        'description': '自定义周期开始日 YYYY-MM-DD，仅 periodType 为 custom 时必填。',
      },
      'periodEnd': <String, Object>{
        'type': 'string',
        'description': '自定义周期结束日 YYYY-MM-DD，仅 periodType 为 custom 时必填。',
      },
    },
    'required': <String>['amount'],
  };

  @override
  List<String> get askableFields =>
      <String>['amount', 'periodType', 'periodStart', 'periodEnd'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final amountArg = args['amount'];
    if (amountArg == null) {
      return askField('amount', '这个月预算设多少？');
    }
    final amount = parseLedgerAmountFen(amountArg);
    if (!amount.isOk) {
      return failOf(errBudgetAmountInvalid, summary: '预算没设上');
    }
    // Q1 周期：缺省自然月（现行为不变）；集外类型不猜，如实失败。
    final rawPeriodType = asString(args['periodType']);
    final periodType =
        rawPeriodType == null || rawPeriodType.isEmpty
            ? budgetPeriodTypeMonth
            : rawPeriodType;
    if (!budgetIsPeriodType(periodType)) {
      return failOf(errBudgetPeriodTypeInvalid, summary: '预算没设上');
    }
    final isCustom = periodType == budgetPeriodTypeCustom;
    final periodStart = asString(args['periodStart']) ?? '';
    final periodEnd = asString(args['periodEnd']) ?? '';
    // 歧义阶梯（评审 C2）：给了起止而周期类型不是 custom → 起止会被静默
    // 丢弃、按自然月设上还返回成功——显式输入不静默忽略，追问一次周期
    // 类型，不猜。
    if (!isCustom && (periodStart.isNotEmpty || periodEnd.isNotEmpty)) {
      return askField(
        'periodType',
        '给了起止日：要设自定义周期预算（periodType: custom）还是自然月预算？',
      );
    }
    if (isCustom) {
      // 歧义阶梯：custom 起止缺失追问一次，不猜（先缺哪项先问哪项）。
      if (periodStart.isEmpty) {
        return askField('periodStart', '自定义周期从哪天开始？（YYYY-MM-DD）');
      }
      if (periodEnd.isEmpty) {
        return askField('periodEnd', '自定义周期到哪天结束？（YYYY-MM-DD）');
      }
    }
    final month = isCustom ? '' : monthOf(args, ctx);
    if (!isCustom && month == null) {
      return failOf(errBudgetMonthInvalid, summary: '预算没设上');
    }
    final outcome = await commands.setBudget(
      monthKey: month ?? '',
      amountCents: amount.fen,
      periodType: periodType,
      periodStart: periodStart,
      periodEnd: periodEnd,
    );
    if (!outcome.ok) return failOf(outcome.reason, summary: '预算没设上');
    final periodLabel = isCustom ? '$periodStart..$periodEnd' : month!;
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.ledger,
        summary: '已设置 $periodLabel 预算 · ${formatMoney(amount.fen)}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          if (isCustom) ...<CardField>[
            field('周期开始', periodStart),
            field('周期结束', periodEnd),
          ] else
            field('月份', month!),
          numberField('预算', formatMoney(amount.fen)),
        ],
        disclosures: const <CardDisclosure>[
          CardDisclosure(text: '预算只作提示用，不作消费评价。', tone: 'hint'),
        ],
      ),
      data: <String, Object>{
        'module': 'ledger',
        'month': periodLabel,
        'budgetCents': amount.fen,
        'periodType': periodType,
        if (isCustom) ...<String, Object>{
          'periodStart': periodStart,
          'periodEnd': periodEnd,
        },
      },
    );
  }

  @override
  String businessKey(Map<String, Object> args) {
    final parsed = parseLedgerAmountFen(args['amount']);
    final rawPeriodType = asString(args['periodType']) ?? '';
    return fingerprint(<String, Object?>{
      'periodType': rawPeriodType,
      'month': asString(args['month']) ?? '',
      'periodStart': asString(args['periodStart']) ?? '',
      'periodEnd': asString(args['periodEnd']) ?? '',
      'cents': parsed.isOk ? parsed.fen : 0,
    });
  }

  @override
  bool isSameBusiness(Map<String, Object> a, Map<String, Object> b) {
    final aCents = parseLedgerAmountFen(a['amount']);
    final bCents = parseLedgerAmountFen(b['amount']);
    if (!aCents.isOk || !bCents.isOk || aCents.fen != bCents.fen) {
      return false;
    }
    // 周期不同 = 两次不同设置（哪怕金额相同），不去重。
    final aPeriod = _periodIdentityOf(a);
    final bPeriod = _periodIdentityOf(b);
    if (aPeriod != bPeriod) return false;
    if (aPeriod == budgetPeriodTypeMonth) {
      final aMonth = asString(a['month']) ?? '';
      final bMonth = asString(b['month']) ?? '';
      if (aMonth.isNotEmpty && bMonth.isNotEmpty && aMonth != bMonth) {
        return false;
      }
    }
    return true;
  }

  /// 参数的周期身份（custom → `custom|start|end`；其余 → 自然月）。
  String _periodIdentityOf(Map<String, Object> args) {
    final rawPeriodType = asString(args['periodType']) ?? '';
    if (rawPeriodType == budgetPeriodTypeCustom) {
      return '$rawPeriodType|${asString(args['periodStart']) ?? ''}|'
          '${asString(args['periodEnd']) ?? ''}';
    }
    return budgetPeriodTypeMonth;
  }
}

/// `ledger.budget.query` —— 查预算使用情况（只给事实：预算 / 已支出 / 已用 X%）。
///
/// Q1 读侧口径：按**周期区间**找查询月适用的预算（优先包含今天的那条；
/// 否则取起点最晚的），已支出 = 该周期区间内的支出合计（自然月预算的
/// 区间即当月 → 与旧行为一致）。
class LedgerBudgetQueryTool extends _LedgerBudgetTool {
  /// 构造工具。
  const LedgerBudgetQueryTool()
    : super(
        id: 'ledger.budget.query',
        description:
            '查某个月的预算使用情况：预算金额、周期内已支出、已用百分之几。'
            '预算支持自然月或自定义周期，命中哪条按周期区间判定。'
            '只呈现事实，不评价消费；不填月份就是本月。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'month': <String, Object>{'type': 'string', 'description': '月份 YYYY-MM。'},
      'scope': <String, Object>{
        'type': 'string',
        'enum': <String>['current', 'last'],
        'description': 'current 本月 / last 上个月。',
      },
    },
  };

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final commands = commandsOf(ctx);
    final month = monthOf(args, ctx);
    if (month == null) {
      return failOf(errBudgetMonthInvalid, summary: '预算没查出来');
    }
    final todayIso = ctx.todayIso();
    // ⚠️ 查询时按需生成当月待确认账单（幂等；生成本身不产生任何账目）。
    if (month == todayIso.substring(0, 7)) {
      await commands.ensureBillsForMonth(
        monthKey: month,
        todayIso: todayIso,
      );
    }
    final snapshot = await snapshotOf(commands);
    // Q1：按周期区间找查询月适用的预算（与 ledgerBudgetProvider 同一
    // 辅助口径）；未命中 → 按月已支出如实呈现 + 如实说没设预算。
    final periodKey = budgetApplicablePeriodKeyOf(
      periodKeys: snapshot.budgets.map((MonthlyBudget b) => b.monthKey).toList(),
      monthKey: month,
      todayKey: todayIso,
    );
    MonthlyBudget? budget;
    for (final candidate in snapshot.budgets) {
      if (candidate.monthKey == periodKey) budget = candidate;
    }
    final pendingBills = snapshot.bills
        .where((PendingBill b) => b.monthKey == month && b.isPending)
        .toList();
    if (budget == null) {
      final records = await services.ledger.list(monthKey: month);
      final spentCents = _spentSumOf(records, start: '', end: '');
      return ToolResult(
        status: ToolStatus.ok,
        card: CardPayload(
          kind: CardKind.query,
          module: CardModule.ledger,
          summary: '$month 还没有设置预算',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
          fields: <CardField>[
            numberField('已支出', formatMoney(spentCents)),
            if (pendingBills.isNotEmpty)
              numberField('待确认账单', '${pendingBills.length} 笔'),
          ],
          disclosures: const <CardDisclosure>[
            CardDisclosure(text: '说「本月预算设为 5000 元」可以设置预算。', tone: 'hint'),
          ],
        ),
        data: <String, Object>{
          'module': 'ledger',
          'month': month,
          'budgetCents': 0,
          'spentCents': spentCents,
          'pendingBills': pendingBills.length,
        },
      );
    }
    // 已用按命中预算的周期区间聚合（自定义周期可跨月 → 逐月拉取再按区间过滤）。
    final range = budgetPeriodRangeOf(budget.monthKey)!;
    final spentCents = await _spentInPeriodOf(services, range, month);
    final permille = budgetUsedPermille(
      spentCents: spentCents,
      budgetCents: budget.amountCents,
    );
    final periodLabel = budget.isCustomPeriod
        ? budget.monthKey
        : month;
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.query,
        module: CardModule.ledger,
        summary: '$periodLabel 预算 · 已用 ${budgetPermilleText(permille)}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          numberField('预算', formatMoney(budget.amountCents)),
          numberField('已支出', formatMoney(spentCents)),
          numberField('已用', budgetPermilleText(permille)),
          if (budget.isCustomPeriod) ...<CardField>[
            field('周期开始', budget.periodStart),
            field('周期结束', budget.periodEnd),
          ],
          if (pendingBills.isNotEmpty)
            numberField('待确认账单', '${pendingBills.length} 笔'),
        ],
      ),
      data: <String, Object>{
        'module': 'ledger',
        'month': month,
        'periodKey': budget.monthKey,
        'budgetCents': budget.amountCents,
        'spentCents': spentCents,
        'usedPermille': permille ?? 0,
        'pendingBills': pendingBills.length,
      },
    );
  }

  /// 周期区间内的支出合计（区间覆盖的月份逐月拉取，再按区间过滤——
  /// 自定义周期可跨月；自然月区间即单月，行为与旧口径一致）。
  ///
  /// ⚠️ 读侧兜底（Q1）：上限外（[kBudgetCustomPeriodMaxMonths] 个月以上）的
  /// 历史超长周期键不逐月展开万级循环——如实降级为按查询月聚合
  /// （数据不丢，聚合口径如实缩小，与 `ledgerBudgetProvider` 同一口径）。
  Future<int> _spentInPeriodOf(
    ToolServices services,
    ({String start, String end}) range,
    String monthKey,
  ) async {
    final months =
        budgetPeriodSpanMonths(start: range.start, end: range.end) >
            kBudgetCustomPeriodMaxMonths
        ? <String>[monthKey]
        : budgetMonthsCoveredBy(start: range.start, end: range.end);
    final records = <LedgerRecord>[];
    for (final m in months) {
      records.addAll(await services.ledger.list(monthKey: m));
    }
    return _spentSumOf(records, start: range.start, end: range.end);
  }
}

/// 支出合计（`start` / `end` 为空串 = 不过滤日期，只按方向计——仅用于
/// 「未设预算」时的当月读数；否则转通用形状交给 budget.dart 的区间
/// 聚合纯函数 `budgetSpentInPeriod`）。
int _spentSumOf(
  List<LedgerRecord> records, {
  required String start,
  required String end,
}) {
  if (start.isEmpty) {
    var total = 0;
    for (final record in records) {
      if (record.direction == LedgerDirection.out) {
        total += record.amountCents;
      }
    }
    return total;
  }
  return budgetSpentInPeriod(
    records: records
        .map(
          (LedgerRecord r) => (
            dateKey: r.dateKey,
            isOut: r.direction == LedgerDirection.out,
            amountCents: r.amountCents,
          ),
        )
        .toList(),
    start: start,
    end: end,
  );
}

/// `ledger.subscription.add` —— 登记订阅 / 固定支出（只登记，不入账）。
class LedgerSubscriptionAddTool extends _LedgerBudgetTool {
  /// 构造工具。
  const LedgerSubscriptionAddTool()
    : super(
        id: 'ledger.subscription.add',
        description:
            '登记一项订阅或固定支出：名称、每期金额、周期（每月 / 每季度 / 每年）、'
            '扣款日（1–31 号）、首次扣款月（YYYY-MM，季度 / 年度订阅的扣款月以它为锚）。'
            '只登记，到扣款日会生成一条待确认账单，'
            '由用户确认才入账，不会自动记账。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'name': <String, Object>{
        'type': 'string',
        'description': '订阅名称（1–30 字）。',
      },
      'amount': <String, Object>{
        'type': 'number',
        'description': '每期金额（元）。0.01–9999999.99，最多两位小数。',
      },
      'period': <String, Object>{
        'type': 'string',
        'enum': <String>['monthly', 'quarterly', 'yearly'],
        'description': '周期：monthly 每月 / quarterly 每季度 / yearly 每年；默认每月。',
      },
      'dayOfMonth': <String, Object>{
        'type': 'integer',
        'description': '每期扣款日 1–31（超当月天数按月末算）。',
      },
      'startMonthKey': <String, Object>{
        'type': 'string',
        'description': '首次扣款月，如 2026-02。YYYY-MM 真实月份；'
            '季度 / 年度订阅的扣款月以它为锚（用户指定的月份，不取登记月）。',
      },
      'category': <String, Object>{
        'type': 'string',
        'description': '入账分类（固定 16 类里的支出类，如 餐饮/交通；默认其他支出）。',
      },
    },
    'required': <String>['name', 'amount', 'startMonthKey'],
  };

  @override
  List<String> get askableFields =>
      <String>['name', 'amount', 'dayOfMonth', 'startMonthKey'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final name = asString(args['name']);
    if (name == null || name.trim().isEmpty) {
      return askField('name', '这项订阅叫什么名字？');
    }
    final amountArg = args['amount'];
    if (amountArg == null) {
      return askField('amount', '这项订阅每期多少钱？');
    }
    final amount = parseLedgerAmountFen(amountArg);
    if (!amount.isOk) {
      return failOf(errSubscriptionAmountInvalid, summary: '订阅没记上');
    }
    final dayRaw = args['dayOfMonth'];
    if (dayRaw == null) {
      return askField('dayOfMonth', '每月几号扣款？说个 1 到 31 号。');
    }
    final dayOfMonth = dayRaw is num
        ? dayRaw.toInt()
        : int.tryParse(dayRaw.toString());
    if (dayOfMonth == null) {
      return failOf(errSubscriptionDayInvalid, summary: '订阅没记上');
    }
    final period = asString(args['period']) ?? 'monthly';
    if (!budgetIsPeriod(period)) {
      return failOf(errSubscriptionPeriodInvalid, summary: '订阅没记上');
    }
    // Q5 改锚：首次扣款月必填（缺失追问一次不猜；不再取登记月兜底）。
    final startRaw = asString(args['startMonthKey']);
    if (startRaw == null || startRaw.trim().isEmpty) {
      return askField(
        'startMonthKey',
        '第一次扣款是哪个月？说个 YYYY-MM，比如 2026-02。',
      );
    }
    final startMonthKey = startRaw.trim();
    if (!budgetIsMonthKey(startMonthKey)) {
      return failOf(errSubscriptionStartMonthInvalid, summary: '订阅没记上');
    }
    final categoryArg = asString(args['category']);
    var categoryId = 'otherExpense';
    if (categoryArg != null && categoryArg.isNotEmpty) {
      var found = false;
      for (final item in kLedgerCategories) {
        if (item.id == categoryArg || item.name == categoryArg) {
          categoryId = item.id;
          found = true;
          break;
        }
      }
      if (!found) {
        return failOf(errSubscriptionCategoryInvalid, summary: '订阅没记上');
      }
    }
    final outcome = await commands.addSubscription(
      name: name,
      amountCents: amount.fen,
      categoryId: categoryId,
      period: period,
      dayOfMonth: dayOfMonth,
      startMonthKey: startMonthKey,
    );
    if (!outcome.ok) return failOf(outcome.reason, summary: '订阅没记上');
    final created = Subscription.fromMap(
      (outcome.data! as Map<String, dynamic>)['subscription']
          as Map<String, dynamic>,
    );
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.ledger,
        summary:
            '已登记订阅 · ${created.name} · ${formatMoney(created.amountCents)}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('名称', created.name),
          numberField('每期金额', formatMoney(created.amountCents)),
          field('周期', subscriptionPeriodLabel(created.period)),
          field('扣款日', '每月 ${created.dayOfMonth} 号'),
          field(
            '分类',
            ledgerCategoryName(created.categoryId) ?? created.categoryId,
          ),
        ],
        disclosures: const <CardDisclosure>[
          CardDisclosure(text: '到扣款日会生成一条待确认账单，由你确认才入账，不会自动记账。', tone: 'hint'),
        ],
      ),
      data: <String, Object>{
        'module': 'ledger',
        'id': created.id,
        'name': created.name,
        'amountCents': created.amountCents,
        'period': created.period,
        'dayOfMonth': created.dayOfMonth,
      },
    );
  }

  @override
  String businessKey(Map<String, Object> args) {
    final parsed = parseLedgerAmountFen(args['amount']);
    return fingerprint(<String, Object?>{
      'name': (asString(args['name']) ?? '').trim(),
      'cents': parsed.isOk ? parsed.fen : 0,
      'period': asString(args['period']) ?? 'monthly',
      'day': args['dayOfMonth'],
      'category': asString(args['category']) ?? '',
    });
  }

  @override
  bool isSameBusiness(Map<String, Object> a, Map<String, Object> b) {
    final aName = (asString(a['name']) ?? '').trim();
    final bName = (asString(b['name']) ?? '').trim();
    if (aName.isEmpty || bName.isEmpty || aName != bName) return false;
    final aCents = parseLedgerAmountFen(a['amount']);
    final bCents = parseLedgerAmountFen(b['amount']);
    if (!aCents.isOk || !bCents.isOk || aCents.fen != bCents.fen) {
      return false;
    }
    final aPeriod = asString(a['period']) ?? 'monthly';
    final bPeriod = asString(b['period']) ?? 'monthly';
    if (aPeriod != bPeriod) return false;
    return (a['dayOfMonth']?.toString() ?? '') ==
        (b['dayOfMonth']?.toString() ?? '');
  }
}

/// `ledger.subscription.query` —— 查订阅与待确认账单。
class LedgerSubscriptionQueryTool extends _LedgerBudgetTool {
  /// 构造工具。
  const LedgerSubscriptionQueryTool()
    : super(
        id: 'ledger.subscription.query',
        description:
            '查已登记的订阅和待确认账单：每项订阅的名称、金额、周期、扣款日，'
            '以及本月待确认的账单（金额与扣款日）。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'keyword': <String, Object>{'type': 'string', 'description': '订阅名称关键词。'},
      'month': <String, Object>{
        'type': 'string',
        'description': '账单月份 YYYY-MM，默认本月。',
      },
    },
  };

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final month = monthOf(args, ctx) ?? ctx.todayIso().substring(0, 7);
    // ⚠️ 查询时按需生成当月待确认账单（幂等；生成本身不产生任何账目）。
    if (month == ctx.todayIso().substring(0, 7)) {
      await commands.ensureBillsForMonth(
        monthKey: month,
        todayIso: ctx.todayIso(),
      );
    }
    final snapshot = await snapshotOf(commands);
    final keyword = asString(args['keyword']);
    var subscriptions = snapshot.subscriptions;
    if (keyword != null && keyword.isNotEmpty) {
      subscriptions = subscriptions
          .where((Subscription s) => s.name.contains(keyword))
          .toList();
    }
    final billsBySubscription = <String, PendingBill>{};
    for (final bill in snapshot.bills) {
      if (bill.monthKey != month || !bill.isPending) continue;
      if (keyword != null &&
          keyword.isNotEmpty &&
          !subscriptions.any((Subscription s) => s.id == bill.subscriptionId)) {
        continue;
      }
      billsBySubscription[bill.subscriptionId] = bill;
    }
    final pendingBills = billsBySubscription.values.toList();
    if (subscriptions.isEmpty && pendingBills.isEmpty) {
      return ToolResult(
        status: ToolStatus.ok,
        card: CardPayload(
          kind: CardKind.query,
          module: CardModule.ledger,
          summary: '还没有登记订阅',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
          disclosures: const <CardDisclosure>[
            CardDisclosure(
              text: '说「登记订阅，每月 15 号扣视频会员 25 元」可以登记。',
              tone: 'hint',
            ),
          ],
        ),
        data: <String, Object>{
          'module': 'ledger',
          'count': 0,
          'pendingBills': 0,
        },
      );
    }
    final rows = <CardRow>[];
    for (final bill in pendingBills) {
      final subscription = snapshot.subscriptions.firstWhere(
        (Subscription s) => s.id == bill.subscriptionId,
        orElse: () => const Subscription(
          id: '',
          name: '',
          amountCents: 0,
          categoryId: '',
          period: '',
          dayOfMonth: 0,
          startMonthKey: '',
          active: false,
          createdAt: 0,
        ),
      );
      if (subscription.id.isEmpty) continue;
      rows.add(
        CardRow(
          title: '待确认 · ${subscription.name}',
          tag: bill.dueDateKey,
          value: formatMoney(bill.amountCents),
          payload: <String, Object>{
            'id': bill.id,
            'kind': 'bill',
            'originToolId': 'ledger.subscription.confirm',
            'originArgs': originArgsOf(args),
          },
        ),
      );
    }
    for (final subscription in subscriptions) {
      final pending = billsBySubscription[subscription.id];
      rows.add(
        CardRow(
          title:
              '订阅 · ${subscription.name}${subscription.active ? '' : '（已暂停）'}',
          tag:
              '${subscriptionPeriodLabel(subscription.period)} · 每月 ${subscription.dayOfMonth} 号',
          value: formatMoney(subscription.amountCents),
          payload: <String, Object>{
            'id': subscription.id,
            'kind': 'subscription',
            if (pending != null) 'billId': pending.id,
          },
        ),
      );
    }
    var pendingTotal = 0;
    for (final bill in pendingBills) {
      pendingTotal += bill.amountCents;
    }
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.query,
        module: CardModule.ledger,
        summary:
            '共 ${subscriptions.length} 项订阅，$month 待确认 ${pendingBills.length} 笔',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          if (pendingBills.isNotEmpty)
            numberField('待确认合计', formatMoney(pendingTotal)),
        ],
        rows: rows,
        pageHint: pendingBills.isNotEmpty ? '说「确认入账 + 名称」可以把待确认账单记进来。' : null,
      ),
      data: <String, Object>{
        'module': 'ledger',
        'count': subscriptions.length,
        'pendingBills': pendingBills.length,
        'subscriptions': <Map<String, Object>>[
          for (final s in subscriptions)
            <String, Object>{
              'id': s.id,
              'name': s.name,
              'amountCents': s.amountCents,
              'period': s.period,
              'dayOfMonth': s.dayOfMonth,
              'active': s.active,
            },
        ],
        'bills': <Map<String, Object>>[
          for (final b in pendingBills)
            <String, Object>{
              'id': b.id,
              'subscriptionId': b.subscriptionId,
              'dueDate': b.dueDateKey,
              'amountCents': b.amountCents,
            },
        ],
      },
    );
  }
}

/// 待确认账单定位（`id` 优先；`keyword` 按订阅名找本月待确认账单）。
///
/// [statuses] = 调用方接受的账单状态：确认接受 `pending` + `confirmed`
/// （重复确认走幂等成功）；忽略只接受 `pending`。待确认优先于已确认。
/// [originToolId] = 候选卡重放的目标工具（多候选时按原工具重放，不串台）。
///
/// 返回 `null` 表示**已产出多候选 / 失败卡**（调用方应直接返回该卡）。
Future<(PendingBill?, ToolResult?)> _resolveBill(
  LedgerBudgetCommands commands,
  Map<String, Object> args, {
  required String originToolId,
  required Set<String> statuses,
}) async {
  final id = asString(args['id']);
  final outcome = await commands.read();
  if (!outcome.ok || outcome.data == null) {
    return (
      null,
      ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.ledger,
          summary: '这笔账单没处理上',
          reason: ledgerBudgetReasonText(outcome.reason),
        ),
      ),
    );
  }
  final data = outcome.data! as Map<String, dynamic>;
  final bills = (data['bills'] as List<dynamic>)
      .map((dynamic raw) => PendingBill.fromMap(raw as Map<String, dynamic>))
      .toList();
  final subscriptions = (data['subscriptions'] as List<dynamic>)
      .map((dynamic raw) => Subscription.fromMap(raw as Map<String, dynamic>))
      .toList();
  String subscriptionName(String subscriptionId) {
    for (final s in subscriptions) {
      if (s.id == subscriptionId) return s.name;
    }
    return subscriptionId;
  }

  if (id != null && id.isNotEmpty) {
    for (final bill in bills) {
      if (bill.id == id) return (bill, null);
    }
    return (
      null,
      ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.ledger,
          summary: '没找到这笔账单',
          reason: '没找到这笔待确认账单，可能已经被处理或删掉了。',
        ),
      ),
    );
  }
  final keyword = asString(args['keyword']) ?? asString(args['name']);
  if (keyword == null || keyword.isEmpty) {
    return (
      null,
      ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.ledger,
          summary: '要处理哪笔账单？',
          statusLabel: statusLabelFor(ToolStatus.needsInput),
          status: ToolStatus.needsInput,
        ),
        followUp: const MissingFieldFollowUp(
          field: 'target',
          question: '要处理哪笔待确认账单？说个订阅名字就行。',
        ),
      ),
    );
  }
  // ⚠️ 待确认优先于已确认（同名订阅既有待确认、又有已确认历史时，
  //   确认动作应落到待确认那笔；只剩已确认时才走幂等成功）。
  var hits = bills
      .where((PendingBill b) => b.isPending && statuses.contains(b.status))
      .where(
        (PendingBill b) => subscriptionName(b.subscriptionId).contains(keyword),
      )
      .toList();
  if (hits.isEmpty) {
    hits = bills
        .where((PendingBill b) => statuses.contains(b.status))
        .where(
          (PendingBill b) =>
              subscriptionName(b.subscriptionId).contains(keyword),
        )
        .toList();
  }
  if (hits.isEmpty) {
    return (
      null,
      ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.ledger,
          summary: '没找到这笔账单',
          reason: '没找到「$keyword」相关的待确认账单。',
        ),
      ),
    );
  }
  if (hits.length == 1) return (hits.first, null);
  final rows = hits
      .map(
        (PendingBill bill) => CardRow(
          title: '待确认 · ${subscriptionName(bill.subscriptionId)}',
          tag: bill.dueDateKey,
          value: formatMoney(bill.amountCents),
          payload: <String, Object>{
            'id': bill.id,
            'originToolId': originToolId,
            'originArgs': originArgsOf(args),
          },
        ),
      )
      .toList();
  return (
    null,
    ToolResult(
      status: ToolStatus.candidates,
      card: candidatesCard(
        module: CardModule.ledger,
        summary: '找到 ${hits.length} 笔相关的待确认账单',
        question: '要确认哪一笔入账？',
        candidates: rows,
        hint: '选一笔再确定，也可以直接说清楚是哪个订阅。',
      ),
      followUp: CandidatesFollowUp(question: '要确认哪一笔入账？', candidates: rows),
    ),
  );
}

/// `ledger.subscription.confirm` —— 确认一条待确认账单入账。
class LedgerSubscriptionConfirmTool extends _LedgerBudgetTool {
  /// 构造工具。
  const LedgerSubscriptionConfirmTool()
    : super(
        id: 'ledger.subscription.confirm',
        description:
            '确认一条待确认订阅账单入账：按扣款日记一笔支出。'
            '只认待确认态；已确认过的重复确认不会记第二笔。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '待确认账单 id。'},
      'keyword': <String, Object>{
        'type': 'string',
        'description': '订阅名称关键词（找不到唯一账单时用）。',
      },
      'name': <String, Object>{
        'type': 'string',
        'description': '订阅名称（与 keyword 同义）。',
      },
    },
  };

  @override
  List<String> get askableFields => <String>['id', 'keyword'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final commands = commandsOf(ctx);
    final (bill, cardResult) = await _resolveBill(
      commands,
      args,
      originToolId: 'ledger.subscription.confirm',
      statuses: const <String>{'pending', 'confirmed'},
    );
    if (cardResult != null) return cardResult;
    if (bill == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.ledger,
          summary: '这笔账单没处理上',
          reason: '没找到要确认的待确认账单。',
        ),
      );
    }
    final result = await confirmSubscriptionBill(
      ledger: services.ledger,
      commands: commands,
      billId: bill.id,
      todayIso: ctx.todayIso(),
      source: ctx.source,
    );
    if (!result.ok) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.ledger,
          summary: '这笔账单没记上',
          reason: billConfirmReasonText(result.reason ?? 'save_failed'),
        ),
      );
    }
    final confirmedBill = result.bill ?? bill;
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.ledger,
        summary: result.alreadyConfirmed
            ? '这笔已经确认入账了 · ${formatMoney(confirmedBill.amountCents)}'
            : '已确认入账 · ${formatMoney(confirmedBill.amountCents)}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          numberField('金额', formatMoney(confirmedBill.amountCents)),
          field('扣款日', confirmedBill.dueDateKey),
          field('账单月份', confirmedBill.monthKey),
          if (result.ledgerEntryId != null) field('账目', result.ledgerEntryId!),
        ],
        actions: result.ledgerEntryId == null
            ? const <CardAction>[]
            : <CardAction>[viewAction('ledger', result.ledgerEntryId!)],
        disclosures: result.alreadyConfirmed
            ? const <CardDisclosure>[
                CardDisclosure(text: '这笔之前已经确认过，没有重复记账。', tone: 'hint'),
              ]
            : const <CardDisclosure>[],
      ),
      data: <String, Object>{
        'module': 'ledger',
        'billId': confirmedBill.id,
        'alreadyConfirmed': result.alreadyConfirmed,
        if (result.ledgerEntryId != null)
          'ledgerEntryId': result.ledgerEntryId!,
      },
    );
  }
}

/// `ledger.subscription.dismiss` —— 忽略一条待确认账单（明确说「这笔不记」）。
class LedgerSubscriptionDismissTool extends _LedgerBudgetTool {
  /// 构造工具。
  const LedgerSubscriptionDismissTool()
    : super(
        id: 'ledger.subscription.dismiss',
        description: '忽略一条待确认订阅账单：这笔不记账。已忽略的账单不再出现。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '待确认账单 id。'},
      'keyword': <String, Object>{'type': 'string', 'description': '订阅名称关键词。'},
      'name': <String, Object>{
        'type': 'string',
        'description': '订阅名称（与 keyword 同义）。',
      },
    },
  };

  @override
  List<String> get askableFields => <String>['id', 'keyword'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final (bill, cardResult) = await _resolveBill(
      commands,
      args,
      originToolId: 'ledger.subscription.dismiss',
      statuses: const <String>{'pending'},
    );
    if (cardResult != null) return cardResult;
    if (bill == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.ledger,
          summary: '这笔账单没处理上',
          reason: '没找到要忽略的待确认账单。',
        ),
      );
    }
    final outcome = await commands.dismissBill(bill.id);
    if (!outcome.ok) return failOf(outcome.reason, summary: '这笔账单没处理上');
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.ledger,
        summary: '已忽略这笔待确认账单 · ${formatMoney(bill.amountCents)}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          numberField('金额', formatMoney(bill.amountCents)),
          field('扣款日', bill.dueDateKey),
        ],
      ),
      data: <String, Object>{'module': 'ledger', 'billId': bill.id},
    );
  }
}

/// 订阅定位（`id` 优先；`keyword` 按订阅名找；多候选 → 候选卡，不猜）。
Future<(Subscription?, ToolResult?)> _resolveSubscription(
  LedgerBudgetCommands commands,
  Map<String, Object> args,
) async {
  final outcome = await commands.read();
  if (!outcome.ok || outcome.data == null) {
    return (
      null,
      ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.ledger,
          summary: '这项订阅没处理上',
          reason: ledgerBudgetReasonText(outcome.reason),
        ),
      ),
    );
  }
  final data = outcome.data! as Map<String, dynamic>;
  final subscriptions = (data['subscriptions'] as List<dynamic>)
      .map((dynamic raw) => Subscription.fromMap(raw as Map<String, dynamic>))
      .toList();
  final id = asString(args['id']);
  if (id != null && id.isNotEmpty) {
    for (final s in subscriptions) {
      if (s.id == id) return (s, null);
    }
    return (
      null,
      ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.ledger,
          summary: '没找到这项订阅',
          reason: '没找到这项订阅，可能已经被删了。',
        ),
      ),
    );
  }
  final keyword = asString(args['keyword']) ?? asString(args['name']);
  if (keyword == null || keyword.isEmpty) {
    return (
      null,
      ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.ledger,
          summary: '要处理哪项订阅？',
          statusLabel: statusLabelFor(ToolStatus.needsInput),
          status: ToolStatus.needsInput,
        ),
        followUp: const MissingFieldFollowUp(
          field: 'target',
          question: '要处理哪项订阅？说个名字就行。',
        ),
      ),
    );
  }
  final hits = subscriptions
      .where((Subscription s) => s.name.contains(keyword))
      .toList();
  if (hits.isEmpty) {
    return (
      null,
      ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.ledger,
          summary: '没找到这项订阅',
          reason: '没找到「$keyword」相关的订阅。',
        ),
      ),
    );
  }
  if (hits.length == 1) return (hits.first, null);
  final rows = hits
      .map(
        (Subscription s) => CardRow(
          title: '订阅 · ${s.name}',
          tag: '${subscriptionPeriodLabel(s.period)} · 每月 ${s.dayOfMonth} 号',
          value: formatMoney(s.amountCents),
          payload: <String, Object>{
            'id': s.id,
            'originToolId': 'ledger.subscription.delete',
            'originArgs': originArgsOf(args),
          },
        ),
      )
      .toList();
  return (
    null,
    ToolResult(
      status: ToolStatus.candidates,
      card: candidatesCard(
        module: CardModule.ledger,
        summary: '找到 ${hits.length} 项相关的订阅',
        question: '要删哪一项？',
        candidates: rows,
        hint: '选一项再确定，也可以直接说清楚是哪个订阅。',
      ),
      followUp: CandidatesFollowUp(question: '要删哪一项？', candidates: rows),
    ),
  );
}

/// `ledger.subscription.delete` —— 删除一项订阅（**确认门**）。
class LedgerSubscriptionDeleteTool extends _LedgerBudgetTool {
  /// 构造工具。
  const LedgerSubscriptionDeleteTool()
    : super(
        id: 'ledger.subscription.delete',
        description:
            '删除一项订阅登记。待确认与已忽略账单一并删，已确认入账的历史账目不受影响。'
            '不可撤销，必须先经用户确认。',
        jsonSchema: _schema,
        isWrite: true,
        needsConfirm: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '订阅 id。'},
      'keyword': <String, Object>{'type': 'string', 'description': '订阅名称关键词。'},
      'name': <String, Object>{
        'type': 'string',
        'description': '订阅名称（与 keyword 同义）。',
      },
    },
  };

  @override
  List<String> get askableFields => <String>['id'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final (subscription, cardResult) = await _resolveSubscription(
      commands,
      args,
    );
    if (cardResult != null) return cardResult;
    if (subscription == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.ledger,
          summary: '没找到这项订阅',
          reason: '没找到要删的订阅。',
        ),
      );
    }
    // ⚠️ **D-B8-04**：确认凭证 = **确认单**（`ctx.confirmationId`），
    // 不是模型可自填的 `args['confirmed']`（一律忽略，防御纵深）。
    final confirmed =
        ctx.confirmationId != null && ctx.confirmationId!.isNotEmpty;
    if (!confirmed) {
      final confirmationId = 'ledger.subscription.delete:${subscription.id}';
      final info = ConfirmInfo(
        confirmationId: confirmationId,
        question: '要删掉「${subscription.name}」这项订阅吗？',
        scope: '待确认与已忽略账单一并删；已经确认入账的历史账目不受影响。',
        irreversible: '此操作不可撤销。',
      );
      return ToolResult(
        status: ToolStatus.confirmPending,
        card: confirmCard(module: CardModule.ledger, confirm: info),
        followUp: ConfirmFollowUp(
          confirmationId: confirmationId,
          question: info.question,
          scope: info.scope,
          irreversible: info.irreversible,
        ),
        data: <String, Object>{'module': 'ledger', 'id': subscription.id},
      );
    }
    final outcome = await commands.deleteSubscription(subscription.id);
    if (!outcome.ok) return failOf(outcome.reason, summary: '这项订阅没删掉');
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.ledger,
        summary: '已删除订阅 · ${subscription.name}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('名称', subscription.name),
          numberField('每期金额', formatMoney(subscription.amountCents)),
        ],
      ),
      data: <String, Object>{'module': 'ledger', 'id': subscription.id},
    );
  }
}

/// `ledger.subscription.setActive` —— 停用 / 恢复一项订阅（Q4 暴露）。
///
/// · 直调命令层 `setSubscriptionActive`（与数据中心卡片开关同一入口）；
/// · 暂停 / 启用**可逆、非删除** → **不走确认门**；只改 `active` 标记，
///   不触任何账目（绝不静默记账）；
/// · 幂等键构成**含 active**：同 id 同 active 重复设置 = 同笔业务（复述
///   既有结果），同 id 异 active 是两次不同设置——同一条消息「先停用
///   再恢复」**两步都执行**，不被同订阅身份去重；
/// · 停用后到扣款日不再生成**新的**待确认账单（已生成的保留，仍可确认）；
///   恢复后重新生成（命令层 `ensureBillsForMonth` 跳过非启用订阅）；
/// · 返回值只含状态事实，无消费评价文案。
class LedgerSubscriptionSetActiveTool extends _LedgerBudgetTool {
  /// 构造工具。
  const LedgerSubscriptionSetActiveTool()
    : super(
        id: 'ledger.subscription.setActive',
        description:
            '停用或恢复一项订阅（按订阅 id）：停用后到扣款日不再生成新的'
            '待确认账单（已生成的账单不受影响），恢复后重新生成。'
            '只改启用状态，不动任何账目。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '订阅 id。'},
      'active': <String, Object>{
        'type': 'boolean',
        'description': '目标状态：false 停用 / true 恢复（启用）。',
      },
    },
    'required': <String>['id'],
  };

  @override
  List<String> get askableFields => <String>['active'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final id = asString(args['id']) ?? '';
    // 缺 id 在 schema 校验层已判失败（required 且不可追问）；这里兜底空串
    // 同因失败，不猜目标。
    if (id.isEmpty) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.ledger,
          summary: '这项订阅没处理上',
          reason: '没说要停用或恢复哪项订阅。',
        ),
      );
    }
    // 歧义阶梯：缺 active 追问一次（停用还是恢复？），不猜。
    final rawActive = args['active'];
    if (rawActive == null) {
      return askField('active', '要停用还是恢复这项订阅？');
    }
    final active = asBool(rawActive);
    if (active == null) {
      return failOf(CommandOutcome.reasonInvalidInput, summary: '订阅状态没改上');
    }
    // 先读订阅（与数据中心卡片同源）：拿名称与改前状态；找不到如实失败。
    final outcome = await commands.read();
    if (!outcome.ok || outcome.data == null) {
      throw ToolReadException(ledgerBudgetReasonText(outcome.reason));
    }
    final subscriptions =
        ((outcome.data! as Map<String, dynamic>)['subscriptions']
                as List<dynamic>)
            .map(
              (dynamic raw) =>
                  Subscription.fromMap(raw as Map<String, dynamic>),
            )
            .toList();
    Subscription? target;
    for (final s in subscriptions) {
      if (s.id == id) {
        target = s;
        break;
      }
    }
    if (target == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.ledger,
          summary: '没找到这项订阅',
          reason: '没找到这项订阅，可能已经被删了。',
        ),
      );
    }
    final changed = target.active != active;
    final result = await commands.setSubscriptionActive(id, active: active);
    if (!result.ok) return failOf(result.reason, summary: '订阅状态没改上');
    final stateLabel = active ? '启用中' : '已暂停';
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.ledger,
        summary: '${active ? '已恢复' : '已停用'}订阅 · ${target.name}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('名称', target.name),
          numberField('每期金额', formatMoney(target.amountCents)),
          field('状态', stateLabel),
        ],
        disclosures: <CardDisclosure>[
          // 文案如实：本来就是该状态时如实说「没变化」，不谎称刚改过。
          if (!changed)
            CardDisclosure(
              text: '这项订阅原本就是$stateLabel，状态没有变化。',
              tone: 'hint',
            )
          else if (!active)
            const CardDisclosure(
              text: '停用后到扣款日不再生成新的待确认账单；已生成的账单不受影响。',
              tone: 'hint',
            )
          else
            const CardDisclosure(
              text: '恢复后到扣款日会重新生成待确认账单，由你确认才入账。',
              tone: 'hint',
            ),
        ],
      ),
      data: <String, Object>{
        'module': 'ledger',
        'id': target.id,
        'name': target.name,
        'active': active,
        'changed': changed,
      },
    );
  }

  @override
  String businessKey(Map<String, Object> args) {
    // 键构成含 active（推荐键 = id + active）：同 id 同 active = 同笔业务
    // （幂等复述）；同 id 异 active = 两次不同设置（先停后启两步都执行）。
    return fingerprint(<String, Object?>{
      'id': asString(args['id']) ?? '',
      'active': args['active'],
    });
  }

  @override
  bool isSameBusiness(Map<String, Object> a, Map<String, Object> b) {
    return (asString(a['id']) ?? '') == (asString(b['id']) ?? '') &&
        (a['active']?.toString() ?? '') == (b['active']?.toString() ?? '');
  }
}
