import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../storage/background_budget_ledger.dart';
import '../tokens/app_tokens.dart';
import 'background_budget.dart';
import 'strict_ui_preferences.dart';

/// 后台预算只控制自主回顾，不替用户授权资料外发。
class BackgroundBudgetPage extends ConsumerWidget {
  /// 设置中的预算入口。
  const BackgroundBudgetPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final model = ref.watch(budgetModelProvider);
    return Scaffold(
      backgroundColor: AppTokens.of(Theme.of(context).brightness).color('bg'),
      appBar: AppBar(title: const Text('后台思考预算')),
      body: ref
          .watch(backgroundBudgetProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Center(
              child: TextButton(
                onPressed: () => ref.invalidate(strictUiPreferencesProvider),
                child: const Text('预算读取失败，点击重试'),
              ),
            ),
            data: (config) => _BudgetForm(
              // 换模型、变更端点或恢复备份时，丢弃上一次的价格和未提交的编辑。
              key: ValueKey((model?.assignment, model?.endpoint, config)),
              config: config,
              model: model,
            ),
          ),
    );
  }
}

String _amount(double value) {
  if (value > 0 && value < 0.000001) return '<0.000001';
  return value.toStringAsFixed(6).replaceFirst(RegExp(r'0{1,4}$'), '');
}

String _limitLabel(BackgroundBudgetConfig config) =>
    config.unit == BackgroundBudgetUnit.currency
    ? '${_amount(config.monthlyLimit!)} 元'
    : '${config.monthlyTokenLimit} Token';

class _BudgetForm extends ConsumerStatefulWidget {
  const _BudgetForm({super.key, required this.config, required this.model});
  final BackgroundBudgetConfig config;
  final BudgetModel? model;

  @override
  ConsumerState<_BudgetForm> createState() => _BudgetFormState();
}

class _BudgetFormState extends ConsumerState<_BudgetForm> {
  final _input = TextEditingController();
  final _output = TextEditingController();
  final _inputPrice = TextEditingController();
  final _outputPrice = TextEditingController();
  final _limit = TextEditingController();
  late int _daily;
  late bool _preferTokens;
  ReviewMode _mode = ReviewMode.off;
  bool _interests = false;
  bool _calendar = false;
  late int _openings;
  late int _quietStart;
  late int _quietEnd;
  bool _saving = false;
  String? _error;
  BackgroundBudgetEstimate? _estimate;

  BackgroundBudgetConfig get _config => widget.config;
  bool get _local => widget.model?.localOnly == true;
  bool get _sameModel =>
      _config.matchesModel(widget.model?.assignment, widget.model?.endpoint);
  bool get _money => _estimate?.hasReliablePrice == true && !_preferTokens;

  @override
  void initState() {
    super.initState();
    _input.text = '${_config.inputTokensPerThought}';
    _output.text = '${_config.outputTokensPerThought}';
    _daily = _config.dailyThoughtLimit;
    _preferTokens =
        _config.hasLimit && _config.unit == BackgroundBudgetUnit.tokens;
    _openings = _config.dailyOpeningLimit;
    _quietStart = _config.quietStart;
    _quietEnd = _config.quietEnd;
    if (_sameModel) {
      _mode = _config.reviewMode;
      _interests = _config.reviewInterests;
      _calendar = _config.checkCalendar;
      _inputPrice.text = _config.inputPricePerMillion?.toString() ?? '';
      _outputPrice.text = _config.outputPricePerMillion?.toString() ?? '';
    }
    _calculate();
  }

  @override
  void dispose() {
    for (final field in [_input, _output, _inputPrice, _outputPrice, _limit]) {
      field.dispose();
    }
    super.dispose();
  }

  void _invalidate(String _) => setState(() {
    _estimate = null;
    _error = null;
  });

  double? _price(TextEditingController field) =>
      double.tryParse(field.text.trim());

  void _calculate() {
    _estimate = null;
    _error = null;
    final input = int.tryParse(_input.text.trim(), radix: 10);
    final output = int.tryParse(_output.text.trim(), radix: 10);
    if (input == null ||
        output == null ||
        !validTokenCount(input) ||
        !validTokenCount(output) ||
        input + output == 0) {
      _error = 'Token 数量须为非负整数，输入和输出不能同时为 0';
      return;
    }
    for (final field in [_inputPrice, _outputPrice]) {
      if (field.text.trim().isNotEmpty && !validBudgetAmount(_price(field))) {
        _error = '请输入非负单价，最多保留六位小数。不确定时可留空。';
        return;
      }
    }
    _estimate = estimateBackgroundBudget(
      month: DateTime.now(),
      dailyThoughtLimit: _daily,
      inputTokensPerThought: input,
      outputTokensPerThought: output,
      inputPricePerMillion: _price(_inputPrice),
      outputPricePerMillion: _price(_outputPrice),
    );
    _suggestLimit();
  }

  void _suggestLimit() {
    final estimate = _estimate!;
    // 同单位沿用用户确认过的上限。建议值再高，也不替用户调高。
    if (_money) {
      final suggestion = _amount(estimate.monthlyCost!);
      _limit.text =
          _config.monthlyLimit?.toString() ??
          (suggestion.startsWith('<') ? '0.000001' : suggestion);
    } else {
      _limit.text = '${_config.monthlyTokenLimit ?? estimate.monthlyTokens}';
    }
  }

  Future<void> _save(BackgroundBudgetConfig next) async {
    if (_saving) return;
    setState(() {
      _error = null;
      _saving = true;
    });
    final messenger = ScaffoldMessenger.of(context);
    final ok = await ref.read(backgroundBudgetProvider.notifier).save(next);
    if (ok && messenger.mounted) {
      messenger.showSnackBar(
        SnackBar(content: Text(next.enabled ? '后台预算已确认' : '后台思考已关闭')),
      );
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (!ok) _error = '保存失败，请重试';
    });
  }

  void _confirm() {
    final model = widget.model;
    if (_estimate == null || model == null) return;
    final amount = _money ? _price(_limit) : null;
    final tokens = _money || _local
        ? null
        : int.tryParse(_limit.text.trim(), radix: 10);
    final next = BackgroundBudgetConfig(
      enabled: true,
      modelAssignment: model.assignment,
      endpointId: model.endpoint,
      unit: _local
          ? BackgroundBudgetUnit.calls
          : _money
          ? BackgroundBudgetUnit.currency
          : BackgroundBudgetUnit.tokens,
      monthlyLimit: amount,
      monthlyTokenLimit: tokens,
      inputPricePerMillion: _price(_inputPrice),
      outputPricePerMillion: _price(_outputPrice),
      inputTokensPerThought: int.parse(_input.text.trim(), radix: 10),
      outputTokensPerThought: int.parse(_output.text.trim(), radix: 10),
      dailyThoughtLimit: _daily,
      confirmedAt: DateTime.now(),
      reviewMode: _mode,
      dailyOpeningLimit: _openings,
      reviewInterests: _mode != ReviewMode.off && _interests,
      checkCalendar: _mode != ReviewMode.off && _calendar,
      quietStart: _quietStart,
      quietEnd: _quietEnd,
    );
    if (_quietStart == _quietEnd) {
      setState(() => _error = '免打扰开始和结束时间不能相同');
      return;
    }
    if (!next.valid) {
      setState(
        () => _error = _money ? '请输入大于 0 的金额，最多保留六位小数' : '请输入大于 0 的整数 Token 上限',
      );
      return;
    }
    _save(next);
  }

  @override
  Widget build(BuildContext context) {
    final stale = _config.enabled && !_sameModel;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        _section('后台使用的模型', [
          Text(widget.model?.label ?? '请在「AI 能力」为后台思考或主动聊天选择可用的模型。'),
          if (_config.unit == BackgroundBudgetUnit.calls)
            Text('上次确认的本机上限为每天 ${_config.dailyThoughtLimit} 次')
          else if (_config.hasLimit)
            Text(
              '${_config.enabled ? '已确认' : '上次设置'}的每月上限为 ${_limitLabel(_config)}',
            ),
          if (stale) const Text('后台模型或服务地址已更换。原预算已暂停，请核对新价格并重新确认。'),
          if (widget.model?.hasLocal == true)
            const Text('本机推理只计次数，不消耗云端额度。本机模型不可用时跳过，不会自动改用云端。')
          else
            const Text('估算只在本机完成，不读取个人内容或调用模型。是否允许后台调用模型和使用兴趣标签，请在下方单独选择。'),
          if (_config.hasLimit) _usage(),
        ]),
        if (widget.model != null) ...[
          _section(_local ? '本机调用限制' : '估算依据', [
            if (!_local) const Text('以下是每次云端回顾的预计用量，可自行修改。没有可靠的人民币单价时，请留空。'),
            DropdownButtonFormField<int>(
              initialValue: _daily,
              decoration: const InputDecoration(labelText: '每天最多思考'),
              items: [
                for (
                  var n = 1;
                  n <= BackgroundBudgetConfig.kDefaultDailyThoughtLimit;
                  n++
                )
                  DropdownMenuItem(value: n, child: Text('$n 次')),
              ],
              onChanged: _saving
                  ? null
                  : (n) => setState(() {
                      _daily = n!;
                      _calculate();
                    }),
            ),
            if (!_local) ...[
              _field('每次输入 Token', _input),
              _field('每次输出 Token', _output),
              if (widget.model!.multiple)
                const Text('两项功能选用了不同模型，按合计 Token 限制用量，避免混用单价。')
              else ...[
                _field('输入价格 / 百万 Token', _inputPrice, decimal: true),
                _field('输出价格 / 百万 Token', _outputPrice, decimal: true),
              ],
              OutlinedButton(
                onPressed: _saving ? null : () => setState(_calculate),
                child: const Text('重新估算'),
              ),
            ],
          ]),
          if (_estimate case final estimate?) _suggestion(estimate),
        ],
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        TextButton(
          onPressed: _saving
              ? null
              : () {
                  if (_config.enabled) {
                    _save(_config.disabled());
                  } else {
                    Navigator.of(context).maybePop();
                  }
                },
          child: Text(_config.enabled ? '关闭后台思考' : '暂不开启后台思考'),
        ),
      ],
    );
  }

  Widget _usage() => ref
      .watch(backgroundUsageProvider)
      .when(
        loading: () => const Text('正在读取用量…'),
        error: (_, _) => const Text('本月用量暂时无法核对，已暂停新的回顾'),
        data: (usage) {
          final source = switch (usage.lastReviewSource) {
            'reviewNotes' => '手工笔记',
            'reviewHistory' => '对话',
            'reviewSummary' => '近期进展摘要',
            _ => null,
          };
          final last = usage.lastCapability == 'opener' ? '主动聊天' : '后台思考';
          final summary =
              "${usage.lastCapability == null
                  ? ''
                  : usage.lastModel == 'local::vl'
                  ? '最近一次$last · 本机 Qwen3-VL-2B。\n'
                  : '最近一次$last · ${usage.lastModel ?? '模型标识已隐藏'} · ${usage.lastPending ? '预留' : '用量'} ${usage.lastTokens} Token。\n'}"
              "${source == null ? '' : '本月最近一次进展问候使用了$source片段，${usage.lastReviewPending ? "预留" : "用量"} ${usage.lastReviewTokens} Token。\n'}"
              '今日已用或预留 ${usage.today}/${_config.dailyThoughtLimit} 次'
              '，本月本机 ${usage.localCalls} 次，云端 ${usage.pending} 笔待核实。\n';
          Widget details(String value) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value),
              if (usage.calls.isNotEmpty)
                TextButton(
                  onPressed: () => _showCalls(usage.calls.reversed.toList()),
                  child: const Text('查看本月后台调用记录'),
                ),
            ],
          );
          if (_config.unit == BackgroundBudgetUnit.calls) {
            return details(summary.trim());
          }
          if (_config.unit == BackgroundBudgetUnit.tokens) {
            return details(
              '$summary本月已用 ${usage.usedTokens}，预留 ${usage.reservedTokens}，'
              '剩余 ${usage.remainingTokens(_config.monthlyTokenLimit!)} Token',
            );
          }
          final left = usage.remainingYuan(_config.monthlyLimit!);
          if (left == null) return details('$summary本月有用量无法核价，已暂停按金额回顾');
          return details(
            '$summary本月估算已用 ${_amount(usage.usedYuan!)} 元，'
            '预留 ${_amount(usage.reservedYuan!)} 元，剩余 ${_amount(left)} 元',
          );
        },
      );

  void _showCalls(List<BackgroundCall> calls) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView.builder(
          itemCount: calls.length,
          itemBuilder: (context, index) {
            final call = calls[index];
            final status = call.failed
                ? '失败'
                : call.pending
                ? '待核实'
                : '已完成';
            final capability = call.capability == 'opener' ? '主动聊天' : '后台思考';
            final source = switch (call.source) {
              'reviewNotes' => '手工笔记片段',
              'reviewHistory' => '对话片段',
              'reviewSummary' => '近期进展摘要',
              _ => '周期回顾',
            };
            return ListTile(
              title: Text('$capability · $status'),
              subtitle: Text(
                [
                  if (call.started != null)
                    call.started.toString().split('.').first,
                  '${call.operationId} · $source',
                  call.local ? '本机 Qwen3-VL-2B · 不计费' : call.model ?? '模型标识已隐藏',
                  if (call.elapsedMs != null) '${call.elapsedMs} 毫秒',
                  if (!call.local)
                    '${call.pending ? '预留' : '用量'} ${call.tokens} Token · ${call.cost == null ? '费用未知' : '估算 ${_amount(call.cost!)} 元'}',
                ].join('\n'),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _suggestion(BackgroundBudgetEstimate estimate) {
    final previous = _config.monthlyLimit;
    final difference = previous != null && estimate.monthlyCost != null
        ? estimate.monthlyCost! - previous
        : null;
    return _section(_local ? '回顾与开场' : '本月建议', [
      if (!_local) ...[
        Text(
          '${estimate.daysInMonth} 天，每天最多 $_daily 次，整月最多 ${estimate.monthlyThoughts} 次',
        ),
        if (estimate.hasReliablePrice) ...[
          Text(
            '估算每次 ${_amount(estimate.costFor(1)!)} 元，整月 ${_amount(estimate.monthlyCost!)} 元',
          ),
          Text(
            '剩余 ${estimate.remainingDays} 个完整日，估算 ${_amount(estimate.remainingCost!)} 元',
          ),
          if (difference != null && difference.abs() >= 0.000001)
            Text(
              '整月估算比原上限${difference > 0 ? '高' : '低'} ${_amount(difference.abs())} 元，原上限未变。',
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('按 Token 限制用量'),
            value: _preferTokens,
            onChanged: _saving
                ? null
                : (v) => setState(() {
                    _preferTokens = v;
                    _error = null;
                    _suggestLimit();
                  }),
          ),
        ] else
          const Text('缺少可靠单价，仅估算 Token 用量。'),
        if (!_money)
          Text(
            '整月估算 ${estimate.monthlyTokens} Token，'
            '剩余 ${estimate.remainingDays} 个完整日约 ${estimate.remainingTokens} Token',
          ),
        const Text('建议值可修改。即使没有发消息，已发出的模型请求也可能计费。'),
        _field(
          _money ? '确认的每月金额上限' : '确认的每月 Token 上限',
          _limit,
          decimal: _money,
        ),
      ],
      DropdownButtonFormField<ReviewMode>(
        initialValue: _mode,
        isExpanded: true,
        decoration: const InputDecoration(labelText: '主动聊天'),
        items: const [
          DropdownMenuItem(value: ReviewMode.off, child: Text('关闭后台回顾')),
          DropdownMenuItem(value: ReviewMode.inApp, child: Text('仅在应用内显示')),
          DropdownMenuItem(value: ReviewMode.notify, child: Text('允许通知')),
        ],
        onChanged: _saving ? null : (mode) => setState(() => _mode = mode!),
      ),
      if (_mode != ReviewMode.off) ...[
        const Text('后台思考判断何时问候，主动聊天生成新话题。每次只调用对应的一个模型，未分配则跳过。默认只发送星期和时段。'),
        if (_mode == ReviewMode.notify)
          const Text('普通闲聊可在锁屏上显示原话。涉及个人兴趣或无法判断时只提示有新消息。未获通知权限时只在应用内显示。'),
        DropdownButtonFormField<int>(
          initialValue: _openings,
          decoration: const InputDecoration(labelText: '每天最多主动开场'),
          items: const [
            DropdownMenuItem(value: 1, child: Text('1 次')),
            DropdownMenuItem(value: 2, child: Text('2 次')),
          ],
          onChanged: _saving ? null : (n) => setState(() => _openings = n!),
        ),
        if (widget.model!.canOpen)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _interests,
            title: const Text('允许用兴趣标签主动聊天'),
            subtitle: const Text(
              '仅向主动聊天模型提供已允许 AI 使用的单个兴趣标签，如摄影、阅读或音乐。不会发送记忆原文。',
            ),
            onChanged: _saving
                ? null
                : (value) => setState(() => _interests = value!),
          ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _calendar,
          title: const Text('本机检查日程，忙时不打扰'),
          onChanged: _saving
              ? null
              : (value) => setState(() => _calendar = value!),
        ),
        const Text('主动聊天免打扰 · 同时遵守全局免打扰'),
        Wrap(children: [_timeButton(true), _timeButton(false)]),
      ],
      if (_mode == ReviewMode.off) const Text('只保存预算上限。主动聊天已选关闭，不会在后台请求模型。'),
      FilledButton(
        onPressed: _saving ? null : _confirm,
        child: Text(
          _saving
              ? '正在保存…'
              : _mode == ReviewMode.off
              ? '仅确认预算'
              : '确认预算并允许后台回顾',
        ),
      ),
    ]);
  }

  Widget _timeButton(bool start) {
    final minute = start ? _quietStart : _quietEnd;
    final time = TimeOfDay(hour: minute ~/ 60, minute: minute % 60);
    return TextButton(
      onPressed: _saving
          ? null
          : () async {
              final next = await showTimePicker(
                context: context,
                initialTime: time,
              );
              if (!mounted || next == null) return;
              setState(() {
                final value = next.hour * 60 + next.minute;
                if (start) {
                  _quietStart = value;
                } else {
                  _quietEnd = value;
                }
                _error = null;
              });
            },
      child: Text('${start ? '开始' : '结束'} ${time.format(context)}'),
    );
  }

  Widget _section(String title, List<Widget> children) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          ...children,
        ],
      ),
    ),
  );

  Widget _field(
    String label,
    TextEditingController field, {
    bool decimal = false,
  }) => TextField(
    controller: field,
    enabled: !_saving,
    keyboardType: TextInputType.numberWithOptions(decimal: decimal),
    onChanged: field == _limit ? null : _invalidate,
    decoration: InputDecoration(
      labelText: label,
      suffixText: decimal ? '元' : null,
    ),
  );
}
