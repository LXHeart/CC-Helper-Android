import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/domain_models.dart';
import '../agent/l1_kit_service.dart';
import '../core_logic/kit/kit.dart' show kitInvestAmountError, kitInvestMonths, kitInvestPlan, kitInvestTarget;
import 'tool_form.dart';
import '../tokens/app_tokens.dart';

/// 金融工具统一表单页。
class KitFinanceToolPage extends StatefulWidget {
  /// 创建金融工具；[kind] 支持 mortgage 或 invest。
  const KitFinanceToolPage({super.key, required this.kind});

  /// 工具类型。
  final String kind;

  @override
  State<KitFinanceToolPage> createState() => _KitFinanceToolPageState();
}

class _KitFinanceToolPageState extends State<KitFinanceToolPage> {
  final _loanAmount = TextEditingController();
  final _investmentTarget = TextEditingController();
  final _years = TextEditingController();
  final _rate = TextEditingController();
  final _monthly = TextEditingController();
  final _service = const L1KitService();
  String _method = 'equal_payment';
  String _unit = 'wan';
  bool _reverse = false;
  KitOutcome? _result;

  bool get _mortgage => widget.kind == 'mortgage';
  String get _title => _mortgage ? '房贷计算器' : '复利 / 定投计算器';

  @override
  void dispose() {
    _loanAmount.dispose();
    _investmentTarget.dispose();
    _years.dispose();
    _rate.dispose();
    _monthly.dispose();
    super.dispose();
  }

  double? _number(TextEditingController controller) {
    final value = double.tryParse(controller.text.trim());
    return value != null && value.isFinite ? value : null;
  }

  void _calculate() {
    FocusScope.of(context).unfocus();
    if (_mortgage) {
      final amount = _number(_loanAmount);
      final rate = _number(_rate);
      final years = _number(_years);
      if (amount == null || years == null || rate == null) {
        setState(() => _result = const KitOutcome(ok: false, value: '', error: '请填写有效的贷款金额、年限和年利率。'));
        return;
      }
      final result = _service.finance(<String, Object>{
        'type': 'mortgage',
        'principal': amount * (_unit == 'wan' ? 10000 : 1),
        'years': years,
        'rate': rate,
        'method': _method,
      });
      setState(() => _result = result);
      return;
    }

    final years = _number(_years);
    final rate = _number(_rate);
    if (years == null || rate == null || years <= 0 || years > 60 || rate < 0 || rate > 50) {
      setState(() => _result = const KitOutcome(ok: false, value: '', error: '年限须大于 0 且不超过 60 年，年化收益率须在 0–50% 之间。'));
      return;
    }
    if (kitInvestMonths(years) == null) {
      setState(() => _result = const KitOutcome(ok: false, value: '', error: '投资年限不足一期，请增加年限。'));
      return;
    }
    if (_reverse) {
      final target = _number(_investmentTarget);
      if (target == null || target <= 0) {
        setState(() => _result = const KitOutcome(ok: false, value: '', error: '目标金额请输入大于 0 的有效数值。'));
        return;
      }
      final plan = kitInvestTarget(<String, dynamic>{'target': target, 'years': years, 'annualRate': rate});
      if (plan == null) {
        setState(() => _result = const KitOutcome(ok: false, value: '', error: kitInvestAmountError));
        return;
      }
      final monthlyNeed = (plan['monthly']! as num).toDouble();
      setState(() => _result = KitOutcome(ok: true, value: '每月约需定投 ${_money(monthlyNeed)}', note: '目标金额 ${_money(target)}，共 ${plan['months']} 期。'));
      return;
    }
    final monthly = _number(_monthly);
    if (monthly == null || monthly < 0) {
      setState(() => _result = const KitOutcome(ok: false, value: '', error: kitInvestAmountError));
      return;
    }
    final plan = kitInvestPlan(<String, dynamic>{'monthly': monthly, 'years': years, 'annualRate': rate});
    if (plan == null) {
      setState(() => _result = const KitOutcome(ok: false, value: '', error: kitInvestAmountError));
      return;
    }
    final yearly = (plan['yearly']! as List).cast<Map<String, dynamic>>();
    final yearlySummary = yearly.map((entry) => '第 ${entry['year']} 年：${_money((entry['value']! as num).toDouble())}').join('；');
    final principal = (plan['principal']! as num).toDouble();
    final future = (plan['future']! as num).toDouble();
    setState(() => _result = KitOutcome(
      ok: true,
      value: '期末资产约 ${_money(future)}',
      note: '共 ${plan['months']} 期，投入本金合计 ${_money(principal)}，收益约 ${_money(future - principal)}。'
          '${yearly.isEmpty ? '' : '年度明细：$yearlySummary。'}未计手续费与税费。',
    ));
  }

  String _money(double value) => '¥${value.toStringAsFixed(2)}';

  Widget _field(TextEditingController controller, String label, {String? hint}) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label, hintText: hint),
      onChanged: (_) => setState(() => _result = null),
    ),
  );

  Widget _choices(
    String selected,
    Map<String, String> choices,
    ValueChanged<String> changed,
  ) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final entry in choices.entries)
          Semantics(
            selected: selected == entry.key,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(48, 48),
                backgroundColor: tokens.color(
                  selected == entry.key ? 'blue-bg' : 'card',
                ),
              ),
              onPressed: () => setState(() {
                changed(entry.key);
                _result = null;
              }),
              child: Text(entry.value),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final result = _result;
    return ToolForm(
      title: _title,
      children: [
          if (_mortgage) ...[
            _field(_loanAmount, '贷款金额', hint: _unit == 'wan' ? '单位：万元' : '单位：元'),
            const SizedBox(height: 12),
            _choices(
              _unit,
              const <String, String>{'wan': '万元', 'yuan': '元'},
              (value) => _unit = value,
            ),
            _field(_years, '贷款年限（年）'),
            _field(_rate, '年利率（%）'),
            const SizedBox(height: 12),
            _choices(
              _method,
              const <String, String>{
                'equal_payment': '等额本息',
                'equal_principal': '等额本金',
              },
              (value) => _method = value,
            ),
          ] else ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('按目标金额反推每月定投'),
              value: _reverse,
              onChanged: (value) => setState(() { _reverse = value; _result = null; }),
              secondary: const SizedBox.shrink(),
            ),
            if (_reverse) _field(_investmentTarget, '目标金额（元）') else _field(_monthly, '每月定投（元）'),
            _field(_years, '投资年限（年）'),
            const Text('年限换算成月后四舍五入，至少 1 期。'),
            _field(_rate, '年化收益率（%）'),
          ],
          const SizedBox(height: 24),
          FilledButton(onPressed: _calculate, child: const Text('计算')),
          TextButton(
            onPressed: () {
              for (final controller in <TextEditingController>[_loanAmount, _investmentTarget, _years, _rate, _monthly]) { controller.clear(); }
              setState(() => _result = null);
            },
            child: const Text('清空输入'),
          ),
          if (result != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: tokens.color('card'), borderRadius: BorderRadius.all(tokens.radius('r-xl'))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(result.ok ? '计算结果' : '请检查输入', style: TextStyle(color: tokens.color(result.ok ? 'sub' : 'danger'))),
                  const SizedBox(height: 12),
                  SelectableText(result.ok ? result.value : (result.error ?? '计算未完成'), style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600, color: tokens.color('text'))),
                  if (result.note?.isNotEmpty ?? false) ...[const SizedBox(height: 10), SelectableText(result.note!, style: TextStyle(color: tokens.color('sub')))],
                  if (result.ok) TextButton(onPressed: () => _copy('${result.value}${result.note == null ? '' : '\n${result.note}'}'), child: const Text('复制结果')),
                ],
              ),
            ),
          ],
      ],
    );
  }

  Future<void> _copy(String value) async {
    try {
      await Clipboard.setData(ClipboardData(text: value));
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已复制结果')));
    } on Object {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('复制失败，请重试')));
    }
  }
}
