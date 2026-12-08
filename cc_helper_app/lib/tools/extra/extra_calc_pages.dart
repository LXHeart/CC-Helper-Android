part of 'extra_tools_pages.dart';

/// 带角度制切换和本页历史的科学计算器。
class ExtraScientificCalculatorPage extends StatefulWidget {
  /// 创建科学计算器。
  const ExtraScientificCalculatorPage({super.key});

  @override
  State<ExtraScientificCalculatorPage> createState() => _ScientificState();
}

class _ScientificState extends _FormState<ExtraScientificCalculatorPage> {
  bool _degrees = true;
  final List<(String, String, bool)> _history = <(String, String, bool)>[];

  void _calculate() => run(() {
    final expression = text('expression');
    final value = formatToolNumber(evaluateScientific(expression, degrees: _degrees));
    _history.insert(0, (expression, value, _degrees));
    if (_history.length > 10) _history.removeLast();
    return value;
  });

  void _insert(String value) {
    final input = controller('expression');
    final selection = input.selection;
    final start = selection.isValid ? selection.start : input.text.length;
    final end = selection.isValid ? selection.end : input.text.length;
    input.value = TextEditingValue(
      text: input.text.replaceRange(start, end, value),
      selection: TextSelection.collapsed(offset: start + value.length),
    );
    clearResult();
  }

  @override
  Widget build(BuildContext context) => _toolPage(context, '科学计算器', [
    field('expression', '表达式', hint: '例如 sin(30) + 2^3 × sqrt(9)'),
    _toggle('角度制（关闭为弧度制）', _degrees, (value) { setState(() => _degrees = value); clearResult(); }),
    _actions([
      for (final symbol in ['+', '-', '×', '÷', '^', '(', ')', 'sin(', 'cos(', 'tan(', 'sqrt(', 'ln(', 'log(', 'abs(', 'π', 'e'])
        _button(symbol, () => _insert(symbol)),
    ]),
    _button('计算', _calculate, id: 'calculate', primary: true),
    ...output,
    if (_history.isNotEmpty) const Text('最近计算 · 点击回填表达式与角度模式'),
    for (var index = 0; index < _history.length; index++)
      _button(
        '${_history[index].$1} = ${_history[index].$2}（${_history[index].$3 ? '角度' : '弧度'}）',
        () {
          final entry = _history[index];
          controller('expression').text = entry.$1;
          setState(() => _degrees = entry.$3);
          clearResult();
        },
        id: 'calc-history-$index',
      ),
  ]);
}

/// 中国大陆综合所得七级税率年度估算。
class ExtraTaxPage extends StatefulWidget {
  /// 创建个税估算页面。
  const ExtraTaxPage({super.key});

  @override
  State<ExtraTaxPage> createState() => _TaxState();
}

class _TaxState extends _FormState<ExtraTaxPage> {
  @override
  Widget build(BuildContext context) => _toolPage(context, '个税计算器', [
    const Text('按现行综合所得税率估算，仅供参考'),
    const Text('基本减除费用：每月 5000 元、全年 60000 元。年终奖并入全年综合所得；不计算单独计税、劳务报酬或其他减免。'),
    field('salary', '税前月薪（元）', numeric: true),
    field('insurance', '每月五险一金个人缴纳（元）', initial: '0', numeric: true),
    field('deduction', '每月专项附加扣除（元）', initial: '0', numeric: true),
    field('bonus', '年终奖（元，可不填）', numeric: true),
    _button('估算全年个税', () => run(() {
      final tax = estimateIncomeTax(
        monthlySalary: number('salary'),
        monthlyInsurance: number('insurance'),
        monthlyDeduction: number('deduction'),
        annualBonus: number('bonus', optional: true),
      );
      return '全年应纳税所得额：${tax.taxableIncome.toStringAsFixed(2)} 元\n'
          '适用税率：${(tax.rate * 100).toStringAsFixed(0)}%\n'
          '全年个税：${tax.annualTax.toStringAsFixed(2)} 元\n'
          '月均税后实发：${tax.monthlyTakeHome.toStringAsFixed(2)} 元\n'
          '月均实发含年终奖摊销，专项附加扣除只减少应税所得，不作为实际支出扣除。';
    }), id: 'calculate', primary: true),
    ...output,
  ]);
}

/// 时长加减与跨日时刻推算。
class ExtraTimeCalculatorPage extends StatefulWidget {
  /// 创建时间计算器。
  const ExtraTimeCalculatorPage({super.key});

  @override
  State<ExtraTimeCalculatorPage> createState() => _TimeState();
}

class _TimeState extends _FormState<ExtraTimeCalculatorPage> {
  String _mode = 'duration';
  bool _subtract = false;

  @override
  Widget build(BuildContext context) => _toolPage(context, '时间计算器', [
    _choice('模式', _mode, const {'duration': '时长加减', 'clock': '时刻推算'}, (value) { setState(() => _mode = value); clearResult(); }),
    _toggle('减去（关闭为加上）', _subtract, (value) { setState(() => _subtract = value); clearResult(); }),
    if (_mode == 'duration') ...[
      const Text('第一段时长'),
      for (final unit in const {'h': '小时', 'm': '分钟', 's': '秒'}.entries)
        field('a${unit.key}', '第一段${unit.value}', initial: '0', numeric: true),
      const Text('第二段时长'),
      for (final unit in const {'h': '小时', 'm': '分钟', 's': '秒'}.entries)
        field('b${unit.key}', '第二段${unit.value}', initial: '0', numeric: true),
    ] else ...[
      field('start', '起始时刻 HH:mm', initial: '23:30'),
      field('hours', '增减小时', initial: '1', numeric: true),
      field('minutes', '增减分钟', initial: '0', numeric: true),
    ],
    _button('计算时间', () => run(() {
      if (_mode == 'duration') {
        final first = durationSeconds(integer('ah'), integer('am'), integer('as'));
        final second = durationSeconds(integer('bh'), integer('bm'), integer('bs'));
        return formatDuration(calculateDuration(first, second, subtract: _subtract));
      }
      final seconds = durationSeconds(integer('hours'), integer('minutes'), 0);
      final clock = shiftClock(text('start'), (seconds ~/ 60) * (_subtract ? -1 : 1));
      return '目标时刻：${clock.time}\n跨天天数：${clock.dayOffset > 0 ? '+' : ''}${clock.dayOffset} 天';
    }), id: 'calculate', primary: true),
    ...output,
  ]);
}

/// 精确十进制字符串转人民币大写或普通中文数字。
class ExtraChineseNumberPage extends StatefulWidget {
  /// 创建数字转换页面。
  const ExtraChineseNumberPage({super.key});

  @override
  State<ExtraChineseNumberPage> createState() => _ChineseNumberState();
}

class _ChineseNumberState extends _FormState<ExtraChineseNumberPage> {
  bool _financial = true;

  @override
  Widget build(BuildContext context) => _toolPage(context, '数字转中文大写', [
    field('number', '数字', hint: '例如 1234.56', numeric: true),
    _toggle('财务人民币大写（关闭为普通中文数字）', _financial, (value) { setState(() => _financial = value); clearResult(); }),
    const Text('整数最多十二位；人民币最多两位小数，普通数字最多八位小数；超限不做隐式舍入。'),
    _button('转换数字', () => run(() => numberToChinese(text('number'), financial: _financial)), id: 'calculate', primary: true),
    ...output,
  ]);
}
