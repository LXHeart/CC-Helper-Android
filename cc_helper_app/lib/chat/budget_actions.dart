part of 'chat_controller.dart';

const _financeProtocol = '''
只返回单个 JSON 对象，不执行、不提供编号。金额 amount 为元的数字，月份用本月、上月、下月或 YYYY-MM，日期用 YYYY-MM-DD 或今天、明天。未提及的字段省略，不猜值。
改口或单独补答用 {"kind":"patch","changes":{"amount":20}}，只给变化字段。歧义用 kind=clarify，保留 action、fields，另给 missing 为待补字段名。
否定、假设、转述或咨询用 {"kind":"none"}。多项、无法完整表达、消费评价及建议用 {"kind":"unsupported"}。''';

const _budgetInstruction = '''
只理解周期预算。设置用 {"kind":"propose","action":"ledger.budget.set","fields":{"scope":"total","amount":3000,"month":"本月"}}，查用 ledger.budget.query，不填金额。
scope 必填。周期总额用 total，涉及某项开支用 category 并在 category 写明类别，金额触发提醒用 threshold，不明确用 unknown。餐饮预算八百是 category，禁止改成总额。
自然月用 month，自定义周期只给 periodStart 和 periodEnd。没有明确金额时不得从历史推算。
$_financeProtocol''';

final Set<String> _expenseNames = kLedgerCategories
    .where((c) => c.direction == LedgerDirection.out)
    .map((c) => c.name)
    .toSet();
final _subscriptionInstruction =
    '''
只理解订阅。登记用 {"kind":"propose","action":"ledger.subscription.add","fields":{"name":"报纸","period":"monthly","amount":30,"dayOfMonth":5,"startMonthKey":"本月"}}。
period 为 monthly、quarterly、yearly 或 weekly。前三者给扣款日 dayOfMonth 和首次扣款月 startMonthKey。每周只给首次扣款日期 firstDueDate。category 可选 ${_expenseNames.join('、')}。
暂停或恢复用 ledger.subscription.setActive，fields 给完整名称 name（不含动作和订阅二字）和布尔 active，暂停为 false，恢复为 true。查询用 ledger.subscription.query，可给 keyword、month。
不支持删除、修改已登记的扣款规则、确认或忽略账单。
$_financeProtocol''';

const _budgetPeriodFields = {
  'scope',
  'category',
  'month',
  'periodStart',
  'periodEnd',
};
const Map<String, Set<String>> _financeKeys = {
  'ledger.budget.set': {..._budgetPeriodFields, 'amount'},
  'ledger.budget.query': _budgetPeriodFields,
  'ledger.subscription.add': {
    'name',
    'period',
    'amount',
    'dayOfMonth',
    'startMonthKey',
    'firstDueDate',
    'category',
  },
  'ledger.subscription.query': {'keyword', 'month'},
  'ledger.subscription.setActive': {'name', 'active'},
};
const _financeQuestions = {
  'scope': '目前只支持周期总预算。要设置或查询的是总额吗？',
  'amount': '金额是多少元？',
  'month': '请说明要操作的月份，例如 2027-01。',
  'periodStart': '自定义预算从哪天开始？',
  'periodEnd': '自定义预算到哪天结束？',
  'name': '请提供完整的订阅名称。',
  'keyword': '要查哪项订阅？',
  'active': '要暂停还是恢复订阅？',
  'period': '订阅是每周、每月、每季度还是每年扣款？',
  'dayOfMonth': '扣款日是几号？请填写 1 到 31。',
  'startMonthKey': '首次扣款是哪个月？',
  'firstDueDate': '每周订阅的首次扣款是哪一天？',
  'category': '请核对支出分类。',
};

class _BudgetDraft implements ActionDraft {
  const _BudgetDraft(
    this.action,
    this.fields,
    this.anchor,
    this.missing, [
    this.target,
  ]);
  @override
  final String action;
  @override
  final Map<String, Object> fields;
  @override
  final DateTime anchor;
  @override
  final String? missing;
  final _Choice? target;

  bool get isQuery => action.endsWith('.query');
  bool get needsAnswer => check(anchor).question != null;

  static _BudgetDraft decode(
    Map<String, dynamic> result,
    DateTime submitted,
    ActionScope scope,
    _BudgetDraft? previous,
  ) {
    final change = DraftChange.read(result, previous, _financeQuestions);
    final keys = _financeKeys[change.action];
    if (keys == null ||
        !scope.actions.contains(change.action) ||
        change.missing != null && !keys.contains(change.missing)) {
      throw const FormatException();
    }
    for (final MapEntry(:key, :value) in change.values.entries) {
      if (!keys.contains(key) ||
          switch (key) {
            'amount' => value is! num,
            'active' => value is! bool,
            'dayOfMonth' => value is! int,
            _ => value is! String,
          }) {
        throw const FormatException();
      }
    }
    final old = change.patch ? previous : null;
    final values = change.values;
    final fields = {...?old?.fields};
    if (scope == ActionScope.budget) {
      if (values.containsKey('month')) {
        fields.remove('periodStart');
        fields.remove('periodEnd');
      }
      if (values.containsKey('periodStart') ||
          values.containsKey('periodEnd')) {
        fields.remove('month');
      }
      if (values['scope'] == 'total') fields.remove('category');
    } else if (values.containsKey('period')) {
      if (values['period'] == 'weekly') {
        fields.remove('startMonthKey');
        fields.remove('dayOfMonth');
      } else {
        fields.remove('firstDueDate');
      }
    }
    final target =
        values.containsKey('name') && values['name'] != old?.fields['name']
        ? null
        : old?.target;
    return _BudgetDraft(
      change.action,
      Map.unmodifiable({...fields, ...values}),
      old?.anchor ?? submitted,
      change.missing,
      target,
    );
  }

  _BudgetDraft bind(_Choice choice) =>
      _BudgetDraft(action, fields, anchor, missing, choice);

  String? _month(Object? raw) {
    final offset = switch (raw) {
      '上月' => -1,
      '本月' => 0,
      '下月' => 1,
      _ => null,
    };
    if (offset != null) {
      return todayIso(DateTime(anchor.year, anchor.month + offset))
          .substring(0, 7);
    }
    return raw is String && budget_rules.budgetIsMonthKey(raw) ? raw : null;
  }

  @override
  DraftPlan check(DateTime now) {
    DraftPlan need(String key) => ask(_financeQuestions[key]!);
    DraftPlan ready(Map<String, Object> args) =>
        (args: args, question: null, remindAt: null);
    final budget = action.startsWith('ledger.budget.');
    if (budget) {
      if (fields.containsKey('category') || fields['scope'] == 'category') {
        return ask('目前只支持周期总预算，不能设置或查询分类预算。原总额未改动。');
      }
      if (fields['scope'] == 'threshold') return ask('目前不支持按金额触发提醒，原预算未改动。');
      if (fields['scope'] != 'total') return need('scope');
    }
    if (missing != null) return need(missing!);
    if (action == 'ledger.subscription.setActive') {
      if (fields['name'] == null) return need('name');
      if (fields['active'] == null) return need('active');
      if (target?.subscription == null) return ask('请先选定一项订阅。');
      return ready({'id': target!.id, 'active': fields['active']!});
    }
    final args = <String, Object>{};
    if (!isQuery) {
      if (fields['amount'] == null) return need('amount');
      final amount = parseLedgerAmountFen(fields['amount']);
      if (!amount.isOk) return ask(amount.error!);
      args['amount'] = fields['amount']!;
    }
    if (budget &&
        (fields.containsKey('periodStart') ||
            fields.containsKey('periodEnd'))) {
      if (fields.containsKey('month')) return ask('请只选一种周期，月份或起止日期。');
      final start = draftDate(fields['periodStart'], anchor);
      final end = draftDate(fields['periodEnd'], anchor);
      if (start == null) return need('periodStart');
      if (end == null) return need('periodEnd');
      if (start.compareTo(end) > 0) return ask('预算结束日期不能早于开始日期。');
      return ready({
        ...args,
        if (!isQuery) 'periodType': 'custom',
        'periodStart': start,
        'periodEnd': end,
      });
    }
    if (budget || isQuery) {
      if (budget || fields.containsKey('month')) {
        final month = _month(fields['month'] ?? '本月');
        if (month == null) return need('month');
        args['month'] = month;
      }
      if (fields['keyword'] case final keyword?) args['keyword'] = keyword;
      return ready(args);
    }
    final name = fields['name'] as String?;
    if (name == null) return need('name');
    final error = validateSubscriptionName(name);
    if (error != null) return ask(ledgerBudgetReasonText(error));
    final period = fields['period'] as String?;
    if (period == null || !budget_rules.budgetIsPeriod(period)) {
      return need('period');
    }
    final category = fields['category'] ?? '其他支出';
    if (!_expenseNames.contains(category)) return need('category');
    args.addAll({'name': name, 'period': period, 'category': category});
    if (period == 'weekly') {
      if (fields.containsKey('dayOfMonth') ||
          fields.containsKey('startMonthKey')) {
        return ask('每周订阅请只指定首次扣款日期。');
      }
      final date = draftDate(fields['firstDueDate'], anchor);
      if (date == null || !budget_rules.budgetIsWeeklyFirstDueDate(date)) {
        return need('firstDueDate');
      }
      args['firstDueDate'] = date;
      args['startMonthKey'] = date.substring(0, 7);
    } else {
      if (fields.containsKey('firstDueDate')) return ask('请核对扣款周期、首次扣款月和扣款日。');
      final month = _month(fields['startMonthKey']);
      if (month == null) return need('startMonthKey');
      final day = fields['dayOfMonth'] as int?;
      if (day == null || day < 1 || day > 31) return need('dayOfMonth');
      args['startMonthKey'] = month;
      args['dayOfMonth'] = day;
    }
    return ready(args);
  }

  String preview(DraftPlan plan) {
    final a = plan.args;
    final range = a['month'] ?? '${a["periodStart"]} 至 ${a["periodEnd"]}';
    if (isQuery) {
      final subject = action == 'ledger.budget.query'
          ? '$range 总预算'
          : '订阅 · ${a["keyword"] ?? "全部"} · ${a["month"] ?? "截至本月"}';
      return '$subject。可能补生成已到期的待确认账单，不会自动入账。';
    }
    if (action == 'ledger.subscription.setActive') {
      return '${a["active"] == true ? "恢复" : "暂停"}订阅 · ${target!.label}。只影响新账单的生成，保留已有账单，不会自动入账。';
    }
    final amount = formatMoney(parseLedgerAmountFen(a['amount']).fen);
    if (action == 'ledger.budget.set') {
      final before = target!.budget!.cents;
      return '$range 总预算 · ${before == null ? "新增" : "覆盖 ${formatMoney(before)} →"} $amount';
    }
    final due = a['period'] == 'weekly'
        ? '首期扣款 ${a["firstDueDate"]}'
        : '首次扣款 ${a["startMonthKey"]} · ${a["dayOfMonth"]} 号扣款（短月取月末）';
    return '新增订阅 · ${a["name"]} · $amount · ${a["category"]} · ${subscriptionPeriodLabel(a["period"] as String)} · $due。到期生成待确认账单，不会自动入账。';
  }
}

_Choice _subscriptionChoice(Subscription s) => _Choice(
  s.id,
  '${s.name} · ${formatMoney(s.amountCents)} · ${subscriptionIdentityLabel(s)} · ${s.active ? "启用中" : "已暂停"}',
  s.toMap(),
  subscription: s,
);

extension _ResolveBudget on ChatController {
  Future<_BudgetDraft?> _resolveBudget(
    ChatEntry entry,
    _BudgetDraft draft,
    bool Function() active,
    _Choice? selected,
  ) async {
    void stop(String message) => _appendAgentReply(message, private: true);
    if (draft.action == 'ledger.subscription.setActive') {
      final name = draft.fields['name'] as String?;
      if (name == null ||
          draft.fields['active'] == null ||
          draft.missing != null) {
        return draft;
      }
      final choices = await _choices(_Focus(_Kind.subscription, term: name));
      if (!active()) return null;
      final target = selected ?? draft.target;
      if (target != null) {
        if (choices.any(
          (c) => c.id == target.id && c.version == target.version,
        )) {
          return draft.bind(target);
        }
        stop('选中的订阅已变化，请重新核对。');
        return null;
      }
      if (choices.length == 1) return draft.bind(choices.single);
      if (choices.isEmpty || choices.length > 10) {
        stop(choices.isEmpty ? '未找到同名订阅，没有改动。' : '同名订阅超过十项，请到数据中心选择。');
        return null;
      }
      if (choices.map((c) => c.label).toSet().length != choices.length) {
        stop('有多项订阅的显示信息完全一样，请到数据中心核对，没有改动。');
        return null;
      }
      final labels = [
        for (final (i, c) in choices.indexed) '${i + 1}. ${c.label}',
      ];
      stop('请按序号选择订阅。\n${labels.join("\n")}');
      _draft = _Draft(
        _deviceHistory.last.id,
        entry.id,
        draft: draft,
        candidates: choices,
      );
      return null;
    }
    if (draft.action != 'ledger.budget.set') return draft;
    final plan = draft.check(draft.anchor);
    if (plan.question != null) return draft;
    final args = plan.args;
    final key =
        args['month'] as String? ??
        budget_rules.budgetCustomPeriodKey(
          periodStart: args['periodStart']! as String,
          periodEnd: args['periodEnd']! as String,
        );
    final range = budget_rules.budgetRangeOfKey(key)!;
    final state = await _deviceRef
        .read(toolServicesProvider)
        .ledgerBudgetCommands!
        .store
        .loadState();
    if (!active()) return null;
    if (LedgerBudgetStore.isReadError(state.state)) {
      stop('预算读取失败，没有修改。');
      return null;
    }
    if (hasOverlappingBudget(
      state.budgets,
      periodKey: key,
      rangeStart: range.start,
      rangeEnd: range.end,
    )) {
      stop('这个周期与已有预算重叠，请按原周期设置总额。');
      return null;
    }
    final cents = state.budgets
        .where((b) => b.monthKey == key)
        .firstOrNull
        ?.amountCents;
    return draft.bind(
      _Choice(key, key, cents ?? 0, budget: (key: key, cents: cents)),
    );
  }
}
