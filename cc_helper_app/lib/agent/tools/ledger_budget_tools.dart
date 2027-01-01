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
// · P1-3 裁决 A 将预算与订阅登记作为例外纳入，仍排除消费评价与消费建议（PRD §3.3）。
//
//
// · 写路径只经 [LedgerBudgetCommands]（本层不另开第二条落库路径）；
// · 账单确认走 `lib/agent/ledger_budget_billing.dart` 的共享流（与数据
// 中心同一条，AUX-AC-31）；
// · 预算金额与订阅金额复用 ledger.add 的整数分解析（两位小数合法、超两位
// 与越界拒绝）；
// · 查询时按需生成当月待确认账单（`ensureBillsForMonth`，幂等，不重复
// 生成；生成本身不产生任何账目）；
// · 预算周期用户自选：自然月（周期键 `YYYY-MM`）或自定义起止（周期键
// `起..止`）；同周期键重复设置 = 覆盖，其余区间重叠由命令层拒绝；
// 查询按「周期区间与所查月份有交集」找当期预算、按区间聚合已支出；
// · 订阅周期锚点 = 用户登记的**首次扣款月**（`startMonthKey`；缺字段
// 追问一次、不猜），扣款月按它算，不取登记月；业务身份键含该字段
// （只改锚的重登记是另一笔业务，不能被当成同一笔复述旧结果）；
// · 暂停 / 恢复订阅（PA-0D-gap Q4）在聊天侧暴露 `ledger.subscription.setActive`
// （`active` 必填；可逆，**不走确认门**）；业务身份键含 `active`，同一消息里
// 「先停用再恢复」两步都执行；
// · 删除订阅走确认门（OV-6）；多候选走歧义阶梯，不猜；**凡是「哪一条订阅 /
// 哪一张账单」要用户对上的地方都带锚点**——查询卡的订阅行与待确认账单行、
// 确认 / 忽略 / 删除的候选行（`subscriptionIdentityLabel` /
// `billDueDateTag`）、删除确认单问句都写「首次扣款 YYYY-MM」；删除、确认入账、
// 忽略的成功卡写「首次扣款月」字段（同名同额同周期同扣款日、只有锚不同的两条
// 订阅在其余字段上完全相同，不带锚就是两行同字、确认前后都无从核对）；
// · 金额一律整数分；日期一律 `YYYY-MM-DD` 业务归属；未来扣款日不入账。
// ============================================================================

import '../../core_logic/ledger/budget.dart'
    show
        budgetIsMonthKey,
        budgetCustomPeriodKey,
        budgetIsPeriod,
        budgetIsPeriodType,
        budgetIsWeeklyFirstDueDate,
        budgetPermilleText,
        budgetPeriodTypeCustom,
        budgetPeriodTypeMonth,
        budgetRangeContainsMonth,
        budgetRangeOf,
        budgetRangeOfKey,
        budgetSumSpentInRange,
        budgetUsedPermille;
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

/// 记账闭环工具族（8 项：预算 2 + 订阅 6）。
///
/// 订阅 6 项 = add / query / setActive / confirm / dismiss / delete；其中
/// `setActive` 是 PA-0D-gap Q4 的「暂停 / 恢复」聊天工具（与命令层
/// `setSubscriptionActive` 一一对应，`active` 布尔天然覆盖停 / 启两向）。
class LedgerBudgetTools {
  /// 构造工具族（无状态）。
  const LedgerBudgetTools();

  /// 全部记账闭环工具。
  List<ToolSpec> specs() => const <ToolSpec>[
    LedgerBudgetSetTool(),
    LedgerBudgetQueryTool(),
    LedgerSubscriptionAddTool(),
    LedgerSubscriptionQueryTool(),
    LedgerSubscriptionSetActiveTool(),
    LedgerSubscriptionConfirmTool(),
    LedgerSubscriptionDismissTool(),
    LedgerSubscriptionDeleteTool(),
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

  /// 生成和查询分开处理。写入失败时，后续仍尝试读取已有快照。
  Future<bool> _ensureBills(
    LedgerBudgetCommands commands,
    String month,
    String today,
  ) async {
    try {
      final outcome = await commands.ensureBillsForMonth(
        monthKey: month,
        todayIso: today,
      );
      return outcome.ok;
    } on Object {
      return false;
    }
  }

  /// 生成失败仍可展示读到的记录，但不能把已有数量当作全部。
  ToolResult _billQuery({
    required bool complete,
    required CardPayload card,
    required Map<String, Object> data,
  }) {
    if (complete) {
      return ToolResult(status: ToolStatus.ok, card: card, data: data);
    }
    return ToolResult(
      status: ToolStatus.failed,
      card: card.copyWith(
        status: ToolStatus.failed,
        statusLabel: '查询不完整',
        summary: '订阅账单生成失败，查询不完整',
        failureReason: '仅展示已保存的记录，可能缺少到期账单。请稍后重新查询。',
      ),
      data: {
        ...data,
        'billsComplete': false,
        'knownPendingBills': data['pendingBills']!,
      }..remove('pendingBills'),
    );
  }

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
    if (args.containsKey('month')) {
      return monthArg != null && budgetIsMonthKey(monthArg) ? monthArg : null;
    }
    final today = ctx.todayIso();
    if (asString(args['scope']) == 'last') {
      final now = ctx.clock();
      return formatIsoDate(DateTime(now.year, now.month - 1, 1))
          .substring(0, 7);
    }
    return today.substring(0, 7);
  }

  /// 预算的适用区间（自然月 = 整月 / 自定义 = 起止；解析不出来 → null）。
  ({String start, String end})? periodRangeOf(MonthlyBudget budget) =>
      budgetRangeOf(
        periodType: budget.periodType,
        monthKey: budget.monthKey,
        periodStart: budget.periodStart,
        periodEnd: budget.periodEnd,
      );

  /// 按周期区间聚合已用（只计支出方向；**含两端**）。
  int spentInRange(
    List<LedgerRecord> records, {
    required String periodStart,
    required String periodEnd,
  }) => budgetSumSpentInRange(
    entries: records.map(
      (LedgerRecord record) => (
        dateKey: record.dateKey,
        isExpense: record.direction == LedgerDirection.out,
        amountCents: record.amountCents,
      ),
    ),
    periodStart: periodStart,
    periodEnd: periodEnd,
  );
}

/// 订阅周期中文标签（只做展示，不参与任何判定）。
String subscriptionPeriodLabel(String period) => switch (period) {
  'weekly' => '每周',
  'quarterly' => '每季度',
  'yearly' => '每年',
  _ => '每月',
};

/// 订阅身份行文案：`周期 · 扣款日 N 号 · 首次扣款 YYYY-MM`（单点拼法）。
///
/// Q5 之后「同名同额同周期同扣款日、仅首次扣款月不同」的两条订阅是合法并存态，
/// 只靠名称 / 金额 / 周期 / 扣款日区分不开 → 需要用户对上「是哪一条」的每一处
/// （查询卡的订阅行、删除候选行、删除确认单问句）都用这一个拼法，避免各写一套
/// 文案后漂移（C10 / C12）。
String subscriptionIdentityLabel(Subscription subscription) =>
    subscription.period == 'weekly'
    ? '每周 · 首期扣款 ${subscription.firstDueDate}'
    : '${subscriptionPeriodLabel(subscription.period)} · '
          '扣款日 ${subscription.dayOfMonth} 号 · '
          '首次扣款 ${subscription.startMonthKey}';

/// 待确认账单行文案：`扣款日 YYYY-MM-DD · 首次扣款 YYYY-MM`（单点拼法）。
///
/// [startMonthKey] 取账单所属订阅的锚点；锚点缺失（订阅已删、只剩已确认账单）
/// 时只写扣款日，不编一个锚点出来。
String billDueDateTag(String dueDateKey, String startMonthKey) =>
    startMonthKey.isEmpty ? dueDateKey : '$dueDateKey · 首次扣款 $startMonthKey';

/// `ledger.budget.set` —— 设预算（只存金额，不评价消费）。
///
/// 周期两种：`month` 自然月（默认，`month` = `YYYY-MM`）与 `custom` 自定义
/// 起止（`periodStart`..`periodEnd`）。同周期键重复设置 = 覆盖；不同周期键
/// 日期区间重叠 → 命令层拒绝（同一时刻至多一条生效）。
class LedgerBudgetSetTool extends _LedgerBudgetTool {
  /// 构造工具。
  const LedgerBudgetSetTool()
    : super(
        id: 'ledger.budget.set',
        description:
            '设置预算金额（元）。只记录预算数字，不评价消费；'
            '默认按自然月（不填月份就是本月），也可以给自定义周期起止日期；'
            '同一个周期重复设置会覆盖。',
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
        'description': '月份 YYYY-MM，默认本月（periodType=month 时用）。',
      },
      'periodType': <String, Object>{
        'type': 'string',
        'enum': <String>['month', 'custom'],
        'description': '预算周期：month 自然月（默认）/ custom 自定义起止。',
      },
      'periodStart': <String, Object>{
        'type': 'string',
        'description': '自定义周期的开始日期 YYYY-MM-DD（periodType=custom 时必填）。',
      },
      'periodEnd': <String, Object>{
        'type': 'string',
        'description': '自定义周期的结束日期 YYYY-MM-DD（periodType=custom 时必填）。',
      },
    },
    'required': <String>['amount'],
  };

  @override
  List<String> get askableFields => <String>[
    'amount',
    'periodStart',
    'periodEnd',
  ];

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
    final periodTypeArg = asString(args['periodType'])?.trim() ?? '';
    final periodType = periodTypeArg.isEmpty
        ? budgetPeriodTypeMonth
        : periodTypeArg;
    if (!budgetIsPeriodType(periodType)) {
      return failOf(errBudgetPeriodTypeInvalid, summary: '预算没设上');
    }
    var periodStart = '';
    var periodEnd = '';
    String? month;
    if (periodType == budgetPeriodTypeCustom) {
      // 缺起止 → 追问一次，不猜（格式 / 先后顺序由命令层校验并给稳定原因码）。
      final startArg = asString(args['periodStart'])?.trim() ?? '';
      if (startArg.isEmpty) {
        return askField('periodStart', '自定义周期从哪天开始？写成 YYYY-MM-DD。');
      }
      final endArg = asString(args['periodEnd'])?.trim() ?? '';
      if (endArg.isEmpty) {
        return askField('periodEnd', '这个周期到哪天结束？写成 YYYY-MM-DD。');
      }
      periodStart = startArg;
      periodEnd = endArg;
    } else {
      month = monthOf(args, ctx);
      if (month == null) {
        return failOf(errBudgetMonthInvalid, summary: '预算没设上');
      }
    }
    final outcome = await commands.setBudget(
      expectedBudget: ctx.expectedBudget,
      amountCents: amount.fen,
      monthKey: month ?? '',
      periodType: periodType,
      periodStart: periodStart,
      periodEnd: periodEnd,
    );
    if (!outcome.ok) return failOf(outcome.reason, summary: '预算没设上');
    final saved =
        (outcome.data! as Map<String, dynamic>)['budget']!
            as Map<String, dynamic>;
    final savedMonthKey = saved['monthKey'] as String? ?? '';
    final custom = periodType == budgetPeriodTypeCustom;
    final periodLabel = custom ? '$periodStart 至 $periodEnd' : (month ?? '');
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.ledger,
        summary: '已设置 $periodLabel 预算 · ${formatMoney(amount.fen)}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field(custom ? '周期' : '月份', periodLabel),
          numberField('预算', formatMoney(amount.fen)),
        ],
        disclosures: const <CardDisclosure>[
          CardDisclosure(text: '预算只作提示用，不作消费评价。', tone: 'hint'),
        ],
      ),
      data: <String, Object>{
        'module': 'ledger',
        if (!custom) 'month': month!,
        'periodType': periodType,
        'periodKey': savedMonthKey,
        if (custom) 'periodStart': periodStart,
        if (custom) 'periodEnd': periodEnd,
        'budgetCents': amount.fen,
      },
    );
  }

  /// 周期参数（缺省 = 自然月）。
  static String _periodTypeOf(Map<String, Object> args) {
    final raw = asString(args['periodType'])?.trim() ?? '';
    return raw.isEmpty ? budgetPeriodTypeMonth : raw;
  }

  @override
  String businessKey(Map<String, Object> args) {
    final parsed = parseLedgerAmountFen(args['amount']);
    final periodType = _periodTypeOf(args);
    final custom = periodType == budgetPeriodTypeCustom;
    return fingerprint(<String, Object?>{
      'type': periodType,
      'month': custom ? '' : (asString(args['month']) ?? ''),
      'start': custom ? (asString(args['periodStart']) ?? '') : '',
      'end': custom ? (asString(args['periodEnd']) ?? '') : '',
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
    final aType = _periodTypeOf(a);
    final bType = _periodTypeOf(b);
    if (aType != bType) return false;
    if (aType == budgetPeriodTypeCustom) {
      final aStart = asString(a['periodStart']) ?? '';
      final bStart = asString(b['periodStart']) ?? '';
      final aEnd = asString(a['periodEnd']) ?? '';
      final bEnd = asString(b['periodEnd']) ?? '';
      // 起止是自定义周期的业务字段：**任一侧缺失即不是同一笔业务**，
      // 把「缺起止」交给 execute 的 askField 追问，不能被这里误判成同笔去重。
      return aStart.isNotEmpty &&
          bStart.isNotEmpty &&
          aEnd.isNotEmpty &&
          bEnd.isNotEmpty &&
          aStart == bStart &&
          aEnd == bEnd;
    }
    final aMonth = (asString(a['month']) ?? '').trim();
    final bMonth = (asString(b['month']) ?? '').trim();
    // 任一侧没写月份 = 该侧按「本月」解释（由 execute 解析），这里判不出两者
    // 是否同一个月 → 不当成同一笔业务（宁可再执行一次同月覆盖，也不能把
    // 「显式 11 月」的旧成功卡当成「本月」的复述、让本月预算静默不落库）。
    return aMonth.isNotEmpty && bMonth.isNotEmpty && aMonth == bMonth;
  }
}

/// `ledger.budget.query` —— 查预算（只给事实：预算 / 已支出 / 已用 X%）。
class LedgerBudgetQueryTool extends _LedgerBudgetTool {
  /// 构造工具。
  const LedgerBudgetQueryTool()
    : super(
        id: 'ledger.budget.query',
        description:
            '查某个月的预算使用情况：预算金额、已支出、已用百分之几。'
            '同月多段预算按日期列出。精确查自定义周期可传起止日期或周期键。'
            '只呈现事实，不评价消费；不填月份就是本月。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'month': <String, Object>{'type': 'string', 'description': '月份 YYYY-MM。'},
      'periodKey': <String, Object>{
        'type': 'string',
        'description': '自定义预算的周期键 YYYY-MM-DD..YYYY-MM-DD。',
      },
      'periodStart': <String, Object>{
        'type': 'string',
        'description': '精确查自定义周期的开始日期 YYYY-MM-DD，须与结束日期一起填写。',
      },
      'periodEnd': <String, Object>{
        'type': 'string',
        'description': '自定义周期的结束日期 YYYY-MM-DD。',
      },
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
    final requested = asString(args['periodKey'])?.trim();
    final byDates =
        args.containsKey('periodStart') || args.containsKey('periodEnd');
    final key = byDates
        ? budgetCustomPeriodKey(
            periodStart: asString(args['periodStart'])?.trim() ?? '',
            periodEnd: asString(args['periodEnd'])?.trim() ?? '',
          )
        : requested;
    final exact = key == null ? null : budgetRangeOfKey(key);
    if (key != null &&
        (exact == null || requested != null && requested != key)) {
      return failOf(errBudgetPeriodInvalid, summary: '预算没查出来');
    }
    final month =
        exact != null &&
            !args.containsKey('month') &&
            !args.containsKey('scope')
        ? exact.start.substring(0, 7)
        : monthOf(args, ctx);
    if (month == null) {
      return failOf(errBudgetMonthInvalid, summary: '预算没查出来');
    }
    if (exact != null &&
        !budgetRangeContainsMonth(
          periodStart: exact.start,
          periodEnd: exact.end,
          monthKey: month,
        )) {
      return failOf(errBudgetPeriodInvalid, summary: '所查月份与预算周期不相交');
    }
    final today = ctx.todayIso();
    final complete =
        month != today.substring(0, 7) ||
        await _ensureBills(commands, month, today);
    final snapshot = await snapshotOf(commands);
    final matches = snapshot.budgets.where((candidate) {
      if (key != null) return candidate.monthKey == key;
      final range = periodRangeOf(candidate)!;
      return budgetRangeContainsMonth(
        periodStart: range.start,
        periodEnd: range.end,
        monthKey: month,
      );
    }).toList()..sort((a, b) => a.monthKey.compareTo(b.monthKey));
    final entries = await services.ledger.list();
    final pendingBills = snapshot.bills
        .where((PendingBill b) => b.dueMonth == month && b.isPending)
        .toList();
    final deferredBills = snapshot.bills
        .where((PendingBill b) => b.dueMonth == month && b.isDeferred)
        .toList();
    if (matches.length > 1) {
      final rows = <CardRow>[];
      final periods = <Map<String, Object>>[];
      for (final item in matches) {
        final spent = spentInRange(
          entries,
          periodStart: item.periodStart,
          periodEnd: item.periodEnd,
        );
        final used = budgetUsedPermille(
          spentCents: spent,
          budgetCents: item.amountCents,
        )!;
        rows.add(
          CardRow(
            title: '${item.periodStart} 至 ${item.periodEnd}',
            desc:
                '预算 ${formatMoney(item.amountCents)} · 已支出 ${formatMoney(spent)}',
            value: '已用 ${budgetPermilleText(used)}',
          ),
        );
        periods.add({
          'periodKey': item.monthKey,
          'periodType': item.periodType,
          'periodStart': item.periodStart,
          'periodEnd': item.periodEnd,
          'budgetCents': item.amountCents,
          'spentCents': spent,
          'usedPermille': used,
        });
      }
      return _billQuery(
        complete: complete,
        card: CardPayload(
          kind: CardKind.query,
          module: CardModule.ledger,
          summary: '$month 共 ${rows.length} 段预算',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
          rows: rows,
        ),
        data: {
          'module': 'ledger',
          'month': month,
          'budgets': periods,
          'pendingBills': pendingBills.length,
          'deferredBills': deferredBills.length,
        },
      );
    }
    final budget = matches.firstOrNull;
    final range = exact ?? budgetRangeOfKey(budget?.monthKey ?? month)!;
    final spentCents = spentInRange(
      entries,
      periodStart: range.start,
      periodEnd: range.end,
    );
    if (budget == null) {
      return _billQuery(
        complete: complete,
        card: CardPayload(
          kind: CardKind.query,
          module: CardModule.ledger,
          summary: '${key ?? month} 还没有设置预算',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
          fields: <CardField>[
            numberField('已支出', formatMoney(spentCents)),
            if (pendingBills.isNotEmpty)
              numberField('待确认账单', '${pendingBills.length} 笔'),
            if (deferredBills.isNotEmpty)
              numberField('已延后账单', '${deferredBills.length} 笔'),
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
          'deferredBills': deferredBills.length,
        },
      );
    }
    final permille = budgetUsedPermille(
      spentCents: spentCents,
      budgetCents: budget.amountCents,
    );
    final custom = budget.periodType == budgetPeriodTypeCustom;
    final periodLabel = custom
        ? '${budget.periodStart} 至 ${budget.periodEnd}'
        : month;
    return _billQuery(
      complete: complete,
      card: CardPayload(
        kind: CardKind.query,
        module: CardModule.ledger,
        summary: '$periodLabel 预算 · 已用 ${budgetPermilleText(permille)}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          if (custom) field('周期', periodLabel),
          numberField('预算', formatMoney(budget.amountCents)),
          numberField('已支出', formatMoney(spentCents)),
          numberField('已用', budgetPermilleText(permille)),
          if (pendingBills.isNotEmpty)
            numberField('待确认账单', '${pendingBills.length} 笔'),
          if (deferredBills.isNotEmpty)
            numberField('已延后账单', '${deferredBills.length} 笔'),
        ],
      ),
      data: <String, Object>{
        'module': 'ledger',
        'month': month,
        'periodType': budget.periodType,
        'periodKey': budget.monthKey,
        'periodStart': range.start,
        'periodEnd': range.end,
        'budgetCents': budget.amountCents,
        'spentCents': spentCents,
        'usedPermille': permille ?? 0,
        'pendingBills': pendingBills.length,
        'deferredBills': deferredBills.length,
      },
    );
  }
}

/// `ledger.subscription.add` —— 登记订阅 / 固定支出（只登记，不入账）。
class LedgerSubscriptionAddTool extends _LedgerBudgetTool {
  /// 构造工具。
  const LedgerSubscriptionAddTool()
    : super(
        id: 'ledger.subscription.add',
        description:
            '登记一项订阅或固定支出：名称、每期金额、周期（每月 / 每季度 / 每年 / 每周）、'
            '首次扣款月（YYYY-MM，周期从哪个月开始算）、扣款日（1–31 号）。'
            '每周订阅改给首期扣款日期 YYYY-MM-DD。'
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
        'enum': <String>['monthly', 'quarterly', 'yearly', 'weekly'],
        'description':
            '周期：monthly 每月 / quarterly 每季度 / yearly 每年 / weekly 每周；'
            '默认每月。',
      },
      'firstDueDate': <String, Object>{
        'type': 'string',
        'description': '每周订阅的首期扣款日期 YYYY-MM-DD（weekly 时必填）。',
      },
      'dayOfMonth': <String, Object>{
        'type': 'integer',
        'description': '每期扣款日 1–31（超当月天数按月末算）。',
      },
      'startMonthKey': <String, Object>{
        'type': 'string',
        'description': '首次扣款月 YYYY-MM（周期锚点），如 2026-02。',
      },
      'category': <String, Object>{
        'type': 'string',
        'description': '入账分类（固定 16 类里的支出类，如 餐饮/交通；默认其他支出）。',
      },
    },
    'required': <String>['name', 'amount', 'startMonthKey'],
  };

  @override
  List<String> get askableFields => <String>[
    'name',
    'amount',
    'startMonthKey',
    'dayOfMonth',
  ];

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
    final period = asString(args['period']) ?? 'monthly';
    if (!budgetIsPeriod(period)) {
      return failOf(errSubscriptionPeriodInvalid, summary: '订阅没记上');
    }
    final weekly = period == 'weekly';
    var dayOfMonth = 0;
    var startMonthKey = '';
    var firstDueDate = '';
    if (weekly) {
      final firstRaw = asString(args['firstDueDate']);
      if (firstRaw == null || firstRaw.trim().isEmpty) {
        return askField('firstDueDate', '第一次扣款是哪一天？写成 YYYY-MM-DD。');
      }
      firstDueDate = firstRaw.trim();
      if (!budgetIsWeeklyFirstDueDate(firstDueDate)) {
        return failOf(errSubscriptionFirstDueDateInvalid, summary: '订阅没记上');
      }
      startMonthKey = firstDueDate.substring(0, 7);
      dayOfMonth = int.parse(firstDueDate.substring(8, 10));
    } else {
      final dayRaw = args['dayOfMonth'];
      if (dayRaw == null) {
        return askField('dayOfMonth', '每月几号扣款？说个 1 到 31 号。');
      }
      final parsedDay = dayRaw is num
          ? dayRaw.toInt()
          : int.tryParse(dayRaw.toString());
      if (parsedDay == null) {
        return failOf(errSubscriptionDayInvalid, summary: '订阅没记上');
      }
      dayOfMonth = parsedDay;
      final startMonthArg = asString(args['startMonthKey']);
      if (startMonthArg == null || startMonthArg.trim().isEmpty) {
        return askField('startMonthKey', '第一次扣款是哪个月？写成 YYYY-MM，比如 2026-02。');
      }
      startMonthKey = startMonthArg.trim();
      if (!budgetIsMonthKey(startMonthKey)) {
        return failOf(errSubscriptionStartMonthInvalid, summary: '订阅没记上');
      }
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
      startMonthKey: startMonthKey,
      dayOfMonth: dayOfMonth,
      firstDueDate: firstDueDate,
    );
    if (!outcome.ok) return failOf(outcome.reason, summary: '订阅没记上');
    final created = Subscription.fromMap(
      (outcome.data! as Map<String, dynamic>)['subscription']
          as Map<String, dynamic>,
    );
    // 同名同额同周期同扣款日、只有首次扣款月不同的既有订阅（命令层按快照实测）。
    // 改锚是合法操作，但旧锚那条会留下 → 成功卡必须如实披露，不假装只有一条。
    final otherRaw =
        (outcome.data! as Map<String, dynamic>)['otherStartMonthKeys'];
    final otherStartMonthKeys = otherRaw is List
        ? otherRaw.whereType<String>().toList()
        : <String>[];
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
          if (created.period == 'weekly')
            field('首期扣款', created.firstDueDate)
          else ...<CardField>[
            field('首次扣款月', created.startMonthKey),
            field('扣款日', '${created.dayOfMonth} 号'),
          ],
          field(
            '分类',
            ledgerCategoryName(created.categoryId) ?? created.categoryId,
          ),
        ],
        disclosures: <CardDisclosure>[
          const CardDisclosure(
            text: '到扣款日会生成一条待确认账单，由你确认才入账，不会自动记账。',
            tone: 'hint',
          ),
          if (otherStartMonthKeys.isNotEmpty)
            CardDisclosure(
              // 文案与数据中心「登记订阅」弹层共用同一句（C11：两入口同口径）。
              text: ledgerOtherStartMonthDisclosure(otherStartMonthKeys),
              tone: 'hint',
            ),
        ],
      ),
      data: <String, Object>{
        'module': 'ledger',
        'id': created.id,
        'name': created.name,
        'amountCents': created.amountCents,
        'period': created.period,
        'startMonthKey': created.startMonthKey,
        'dayOfMonth': created.dayOfMonth,
        'otherStartMonthKeys': otherStartMonthKeys,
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
      // 首次扣款月是 Q5 之后由用户指定的业务字段（决定扣款月份）→ 计入业务身份。
      'startMonth': (asString(args['startMonthKey']) ?? '').trim(),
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
    if ((a['dayOfMonth']?.toString() ?? '') !=
        (b['dayOfMonth']?.toString() ?? '')) {
      return false;
    }
    // 首次扣款月（锚）是业务身份的一部分：同名同额同周期同扣款日、只有锚不同
    // = 两笔不同登记（不能按同一笔去重复述旧结果）。两侧任一为空 → 不是同一笔。
    final aStart = (asString(a['startMonthKey']) ?? '').trim();
    final bStart = (asString(b['startMonthKey']) ?? '').trim();
    return aStart.isNotEmpty && bStart.isNotEmpty && aStart == bStart;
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
            '以及待确认的账单（金额与扣款日）。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'keyword': <String, Object>{'type': 'string', 'description': '订阅名称关键词。'},
      'month': <String, Object>{
        'type': 'string',
        'description': '账单月份 YYYY-MM，默认含截至本月的历史待处理账单。',
      },
    },
  };

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final month = monthOf(args, ctx);
    if (month == null) {
      return failOf(errBudgetMonthInvalid, summary: '账单月份应为 YYYY-MM');
    }
    final commands = commandsOf(ctx);
    final today = ctx.todayIso();
    // 只补齐所查月份已到期的账单，不自动入账。
    final complete =
        month.compareTo(today.substring(0, 7)) > 0 ||
        await _ensureBills(commands, month, today);
    final snapshot = await snapshotOf(commands);
    final keyword = asString(args['keyword'])?.trim() ?? '';
    final byId = {
      for (final subscription in snapshot.subscriptions)
        subscription.id: subscription,
    };
    final explicitMonth = args.containsKey('month') || args['scope'] == 'last';
    final matchedIds = <String>{};
    var corrected = 0;
    final pendingBills = <PendingBill>[];
    final billsBySubscription = <String, PendingBill>{};
    var deferredCount = 0;
    for (final bill in snapshot.bills) {
      final subscription = byId[bill.subscriptionId];
      if (subscription == null || !_matchesBill(bill, subscription, keyword)) {
        continue;
      }
      if (explicitMonth
          ? bill.dueMonth != month
          : bill.dueMonth.compareTo(month) > 0) {
        continue;
      }
      if (bill.monthKey != bill.dueMonth) corrected++;
      matchedIds.add(bill.subscriptionId);
      if (bill.isDeferred) deferredCount++;
      if (!bill.isPending) continue;
      pendingBills.add(bill);
      billsBySubscription[bill.subscriptionId] = bill;
    }
    final subscriptions = snapshot.subscriptions
        .where((s) => s.name.contains(keyword) || matchedIds.contains(s.id))
        .toList();
    if (subscriptions.isEmpty && pendingBills.isEmpty) {
      return _billQuery(
        complete: complete,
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
      final subscription = byId[bill.subscriptionId]!;
      final rule = subscription.ruleOn(bill.dueDateKey) ?? subscription;
      final name = bill.subscriptionName.isEmpty
          ? rule.name
          : bill.subscriptionName;
      rows.add(
        CardRow(
          title: '待确认 · $name',
          // 本站也有「同名同额同周期同扣款日、只有锚不同」的两张账单：
          // 卡上同样只显示名称 / 扣款日 / 金额 → tag 必须带锚点（D1）。
          tag: billDueDateTag(bill.dueDateKey, bill.subscriptionStartMonth),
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
          tag: subscriptionIdentityLabel(subscription),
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
    return _billQuery(
      complete: complete,
      card: CardPayload(
        kind: CardKind.query,
        module: CardModule.ledger,
        summary:
            '共 ${subscriptions.length} 项订阅，${explicitMonth ? '' : '截至'}$month 待确认 ${pendingBills.length} 笔'
            '${deferredCount > 0 ? '（已延后 $deferredCount 笔）' : ''}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          if (pendingBills.isNotEmpty)
            numberField('待确认合计', formatMoney(pendingTotal)),
          if (deferredCount > 0) numberField('已延后账单', '$deferredCount 笔'),
        ],
        rows: rows,
        disclosures: [
          if (corrected > 0)
            CardDisclosure(
              text: '有 $corrected 笔历史账单的原月份与扣款日不符。本次按扣款日展示，原记录和确认状态均未改动。',
              tone: 'hint',
            ),
        ],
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
              'startMonthKey': s.startMonthKey,
              'dayOfMonth': s.dayOfMonth,
              'firstDueDate': s.firstDueDate,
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
        'deferredBills': deferredCount,
      },
    );
  }
}

bool _matchesBill(
  PendingBill bill,
  Subscription? subscription,
  String keyword,
) =>
    bill.subscriptionName.contains(keyword) ||
    (subscription?.ruleOn(bill.dueDateKey)?.name.contains(keyword) ?? false) ||
    (subscription?.name.contains(keyword) ?? false);

/// 待确认账单定位（`id` 优先；`keyword` 按订阅名找本月待确认账单）。
///
/// [statuses] = 调用方接受的账单状态：确认接受 `pending` + `confirmed`
/// （重复确认走幂等成功）；忽略只接受 `pending`。待确认优先于已确认。
/// [originToolId] = 候选卡重放的目标工具（多候选时按原工具重放，不串台）。
///
/// 返回账单或相应的候选、失败卡。账单展示使用自身留存的字段。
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
  Subscription? subscriptionOf(String subscriptionId) {
    for (final s in subscriptions) {
      if (s.id == subscriptionId) return s;
    }
    return null;
  }

  if (id != null && id.isNotEmpty) {
    for (final bill in bills) {
      if (bill.id == id) {
        return (bill, null);
      }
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
  final keyword = (asString(args['keyword']) ?? asString(args['name']))?.trim();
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
  final matches = bills
      .where(
        (bill) =>
            statuses.contains(bill.status) &&
            _matchesBill(bill, subscriptionOf(bill.subscriptionId), keyword),
      )
      .toList();
  final pending = matches.where((bill) => bill.isPending).toList();
  final hits = pending.isEmpty ? matches : pending;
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
  if (hits.length == 1) {
    return (hits.first, null);
  }
  final rows = hits.map((PendingBill bill) {
    // ⚠️ 同名同额同周期同扣款日、只有首次扣款月不同的两条订阅（Q5 之后是合法
    //   并存态）在同月各生成一张金额与扣款日都相同的待确认账单 → 候选行必须
    //   带出首次扣款月，否则两行字面完全一样，用户无从判断该确认哪一笔（C10）。
    final current = subscriptionOf(bill.subscriptionId);
    final subscription = current?.ruleOn(bill.dueDateKey) ?? current;
    final name = bill.subscriptionName.isNotEmpty
        ? bill.subscriptionName
        : subscription?.name ?? bill.subscriptionId;
    return CardRow(
      title: '${bill.isConfirmed ? '已确认' : '待确认'} · $name',
      tag: billDueDateTag(bill.dueDateKey, bill.subscriptionStartMonth),
      value: formatMoney(bill.amountCents),
      payload: <String, Object>{
        'id': bill.id,
        'originToolId': originToolId,
        'originArgs': originArgsOf(args),
      },
    );
  }).toList();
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
      final entryId = result.ledgerEntryId;
      if (entryId != null) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: CardModule.ledger,
            summary: '支出已入账，账单待确认',
            reason: billConfirmationInterrupted,
            actions: [viewAction('ledger', entryId)],
          ),
          data: {
            'module': 'ledger',
            'billId': bill.id,
            'ledgerEntryId': entryId,
          },
        );
      }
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
          field('账单月份', confirmedBill.dueMonth),
          // 入账是不可逆的一步：同名同额同周期同扣款日、只有锚不同的两条订阅
          // 生成的账单在这三项上完全相同 → 成功卡也要带出锚点，用户才能核对
          // 「记进来的是哪一条」（C12）。缺快照的旧账单不显示首次扣款月。
          if (confirmedBill.subscriptionStartMonth.isNotEmpty)
            field('首次扣款月', confirmedBill.subscriptionStartMonth),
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
          // 与确认入账成功卡同口径：忽略也不可撤销，成功卡要能对上「哪一条」
          // （同名同额同扣款日的两张账单在本卡上同样只差锚点，C12）。
          if (bill.subscriptionStartMonth.isNotEmpty)
            field('首次扣款月', bill.subscriptionStartMonth),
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
          // 首次扣款月是周期锚点，也是「同名同额同周期同扣款日」两条订阅之间
          // 唯一的可见差异 → 候选行必须带出，否则两行字面一样、删错无从发现
          // （C10；文案与 `ledger.subscription.query` 行同口径）。
          tag: subscriptionIdentityLabel(s),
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
            '删除一项订阅登记。待确认、已延后与已忽略账单一并删，已确认入账的历史账目不受影响。'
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
        // 不可逆的一步：候选行里让用户选中的是「周期 · 扣款日 · 首次扣款」
        // 这一行字，确认单问句用同一个拼法把锚点再说一遍，用户才能核对即将
        // 删的是哪一条（同名同额同周期同扣款日的两条订阅只差锚点，C12）。
        question:
            '要删掉「${subscription.name}」'
            '（${subscriptionIdentityLabel(subscription)}）这项订阅吗？',
        scope: subscriptionDeletionScope(
          (await snapshotOf(commands)).bills,
          subscription.id,
        ),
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
          // 删除后订阅已不在库里，成功卡是用户核对「删掉的是哪一条锚」的最后
          // 一处可见证据（同名同额同周期同扣款日只差锚点，C12）。
          field('首次扣款月', subscription.startMonthKey),
        ],
      ),
      data: <String, Object>{'module': 'ledger', 'id': subscription.id},
    );
  }
}

/// `ledger.subscription.setActive` —— 暂停 / 恢复一项订阅（**不走确认门**）。
///
/// PA-0D-gap Q4：聊天侧可停可恢复；与数据中心卡片的启用开关同走命令层
/// `setSubscriptionActive`（唯一写入路径）。暂停只停**新账单生成**——已生成
/// 的待确认账单仍可确认入账；恢复后按周期继续生成。暂停 / 恢复可逆，
/// 不是删除，故不进确认门。
///
/// ⚠️ **业务身份键含 `active`**：同 id 同 active 重复设置 = 同一条业务
///   （执行器复述既有结果，不再执行）；同 id 异 active 是两次不同设置——
///   若只按订阅 id 做键，执行器会把同一条消息里「先停用 X 再恢复 X」按
///   同笔业务去重、第二次不执行（`tool_executor.dart:161–225`）。
class LedgerSubscriptionSetActiveTool extends _LedgerBudgetTool {
  /// 构造工具。
  const LedgerSubscriptionSetActiveTool()
    : super(
        id: 'ledger.subscription.setActive',
        description:
            '暂停或恢复一项订阅：暂停后不再生成新的待确认账单'
            '（已经生成的待确认账单还能确认入账），恢复后继续按周期生成。'
            '需要订阅 id 与目标状态（active=false 停用 / true 恢复）。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{
        'type': 'string',
        'description': '订阅 id（订阅查询结果里的 id）。',
      },
      'active': <String, Object>{
        'type': 'boolean',
        'description': '目标状态：false 停用 / true 恢复启用。',
      },
    },
    'required': <String>['id', 'active'],
  };

  // ⚠️ 只有 `active` 可追问（「停用还是恢复？」）；`id` 是必填标识，
  //   缺 id 按参数校验失败处理，不猜是哪一项订阅。
  @override
  List<String> get askableFields => <String>['active'];

  /// 订阅 id（trim 后；空串按失败处理）。
  static String _idOf(Map<String, Object> args) =>
      asString(args['id'])?.trim() ?? '';

  /// 目标状态（缺失 / 非布尔 → null，由 execute 追问；业务键里保留 null）。
  static bool? _activeOf(Map<String, Object> args) {
    final value = args['active'];
    return value is bool ? value : null;
  }

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final id = _idOf(args);
    if (id.isEmpty) {
      return failOf(CommandOutcome.reasonInvalidInput, summary: '这项订阅没改上');
    }
    final active = _activeOf(args);
    if (active == null) {
      return askField('active', '这项订阅是停用还是恢复？');
    }
    // `id` 必填且非空 → 定位只走「按 id 命中 / 没找到」两支，不产出多候选卡
    // （多候选是 keyword 路径的事，本工具不收 keyword）。
    final (subscription, cardResult) = await _resolveSubscription(
      commands,
      args,
    );
    if (cardResult != null) return cardResult;
    if (subscription == null) {
      return failOf(CommandOutcome.reasonNotFound, summary: '这项订阅没改上');
    }
    final outcome = await commands.setSubscriptionActive(
      subscription.id,
      expectedSubscription: ctx.expectedSubscription,
      active: active,
    );
    if (!outcome.ok) return failOf(outcome.reason, summary: '这项订阅没改上');
    final changed = subscription.active != active;
    final statusText = active ? '启用中' : '已暂停';
    final unchangedText = active ? '启用' : '暂停';
    final String summary;
    if (!changed) {
      summary = '这项订阅已经是$unchangedText状态 · ${subscription.name}';
    } else if (active) {
      summary = '已恢复订阅 · ${subscription.name}';
    } else {
      summary = '已暂停订阅 · ${subscription.name}';
    }
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.ledger,
        summary: summary,
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('名称', subscription.name),
          field('状态', statusText),
          numberField('每期金额', formatMoney(subscription.amountCents)),
          field('周期', subscriptionPeriodLabel(subscription.period)),
          field('扣款日', '${subscription.dayOfMonth} 号'),
          field('首次扣款月', subscription.startMonthKey),
        ],
        disclosures: <CardDisclosure>[
          if (!changed)
            const CardDisclosure(text: '这项订阅本来就是目标状态，这次没有改动。', tone: 'hint'),
          const CardDisclosure(
            text: '停用只停新的待确认账单；已经生成的待确认账单仍可确认入账。',
            tone: 'hint',
          ),
        ],
      ),
      data: <String, Object>{
        'module': 'ledger',
        'id': subscription.id,
        'name': subscription.name,
        'active': active,
        'previousActive': subscription.active,
        'changed': changed,
      },
    );
  }

  @override
  String businessKey(Map<String, Object> args) => fingerprint(<String, Object?>{
    'id': _idOf(args),
    'active': _activeOf(args),
  });

  @override
  bool isSameBusiness(Map<String, Object> a, Map<String, Object> b) {
    final aId = _idOf(a);
    final bId = _idOf(b);
    if (aId.isEmpty || bId.isEmpty || aId != bId) return false;
    final aActive = _activeOf(a);
    final bActive = _activeOf(b);
    if (aActive == null || bActive == null) return false;
    return aActive == bActive;
  }
}

/// 按状态列出删除订阅涉及的账单。
String subscriptionDeletionScope(List<PendingBill> bills, String id) {
  final counts = <String, int>{};
  for (final bill in bills) {
    if (bill.subscriptionId == id) {
      counts.update(bill.status, (n) => n + 1, ifAbsent: () => 1);
    }
  }
  return '将删除待确认 ${counts["pending"] ?? 0} 笔、已延后 ${counts["deferred"] ?? 0} 笔、已忽略 ${counts["dismissed"] ?? 0} 笔。已确认 ${counts["confirmed"] ?? 0} 笔及对应账目保留。';
}
