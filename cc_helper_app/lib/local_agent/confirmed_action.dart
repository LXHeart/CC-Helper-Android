import '../agent/data_repositories.dart';
import '../agent/execution_ledger.dart';
import '../agent/domain_models.dart';
import '../agent/tools/ledger_tools.dart';
import '../agent/json_utils.dart';
import '../agent/tool_executor.dart';
import '../agent/tool_policy.dart';
import '../agent/tool_registry.dart';
import '../core_logic/rule/chat_rule_engine.dart';
import '../core_logic/rule/rule_ledger.dart';
import 'planner.dart';

/// 所有输入来自用户可见的表单。金额用十进制字符串校验，日期只接受真实日历日。
class LocalForm {
  /// 收集可编辑字段，未指定的值保持为空。
  const LocalForm(
    this.action, {
    this.text = '',
    this.date = '',
    this.time = '',
    this.amount = '',
    this.incomeBreakdown = false,
  });

  /// 仅采用方向一致的单笔金额。未提供日期时留给用户选择。
  factory LocalForm.ledgerDraft(
    LocalAction action,
    String source,
    String today,
  ) {
    assert(action.tool == 'ledger.add');
    final parsed = ChatRuleEngine(todayIso: today).respond(source);
    if (parsed is! RuleToolCall || parsed.result.toolId != action.tool) {
      return LocalForm(action);
    }
    final args = parsed.result.args;
    final direction = action == LocalAction.income ? 'income' : 'out';
    if (args['direction'] != direction) return LocalForm(action);
    final fen = args['amountFen'] as int;
    final date = ruleLedgerResolveDate('', today, source)['date']!;
    return LocalForm(
      action,
      amount: (fen / 100).toStringAsFixed(2),
      date: date,
    );
  }

  /// 用户最终选择的操作。
  final LocalAction action;

  /// 表单原文、日期、时刻和金额。
  final String text, date, time, amount;

  /// 收支统计的分类方向。
  final bool incomeBreakdown;

  /// 转换用户核对过的字段，不解析模型提供的参数。
  Map<String, Object> arguments(String today) {
    final value = text.trim();
    final a = action;
    if (a == LocalAction.search || a.write) {
      if (value.isEmpty) throw const FormatException('请填写内容。');
    }
    if (!a.write) {
      return {
        if (a.scope != null) 'scope': a.scope!,
        if (a.tool == 'ledger.stats')
          'direction': incomeBreakdown ? 'income' : 'out'
        else if (value.isNotEmpty)
          'keyword': value,
      };
    }
    if (a == LocalAction.note) return {'body': value};
    if (a == LocalAction.checkIn) return {'name': value, 'date': today};
    if (value.length > 50) throw const FormatException('请缩短到 50 字以内。');
    if (date.isNotEmpty) {
      final parsed = DateTime.tryParse(date);
      if (parsed == null ||
          parsed.toIso8601String().split('T').first != date ||
          parsed.year < 1) {
        throw const FormatException('请按 2026-12-28 的格式填写有效日期。');
      }
    }
    if (a == LocalAction.income || a == LocalAction.expense) {
      if (!RegExp(r'^(0|[1-9]\d{0,6})(\.\d{1,2})?$').hasMatch(amount) ||
          !parseLedgerAmountFen(amount).isOk) {
        throw const FormatException('请填写正数金额，最多 7 位整数、2 位小数。');
      }
      final direction = a == LocalAction.income
          ? LedgerDirection.income
          : LedgerDirection.out;
      if (!kLedgerCategories.any(
        (c) => c.name == value && c.direction == direction,
      )) {
        throw const FormatException('请选择对应的收支分类。');
      }
      if (date.isEmpty) throw const FormatException('请选择记账日期。');
      if (date.compareTo(today) > 0) {
        throw const FormatException('记账日期不能晚于今天。');
      }
      return {
        'direction': a == LocalAction.income ? 'income' : 'out',
        'date': date,
        'amount': double.parse(amount),
        'category': value,
      };
    }
    final todo = a == LocalAction.todo;
    if (!todo && date.isEmpty) throw const FormatException('请选择日程日期。');
    if (time.isNotEmpty &&
        (date.isEmpty ||
            !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(time))) {
      throw const FormatException('请填写日期和有效时刻，例如 09:30。');
    }
    return {
      'title': value,
      'reminderMode': 'off',
      if (date.isNotEmpty) (todo ? 'dueDate' : 'startDate'): date,
      if (time.isNotEmpty) (todo ? 'dueTime' : 'startTime'): time,
    };
  }
}

/// 一个预览只可确认一次。不保存、恢复或重试未知结果。
class ConfirmedAction {
  ConfirmedAction._(this.action, this.args, this.day, this.services);
  static int _sequence = 0;

  /// 仅用于当前进程内的执行去重。
  final id = 'local-${DateTime.now().microsecondsSinceEpoch}-${++_sequence}';

  /// 锁定用户选中的操作。
  final LocalAction action;

  /// 预览生成的不可变参数。
  final Map<String, Object> args;

  /// 打开预览时的本地日期。
  final String day;

  /// 预览所属的存储会话。
  final ToolServices services;
  bool _consumed = false;

  /// 打卡只按完整名称定位唯一记录。
  static Future<ConfirmedAction> preview(
    LocalForm form,
    ToolServices services,
    String today,
  ) async {
    final args = form.arguments(today);
    if (form.action == LocalAction.checkIn) {
      final state = await services.habitsCommands?.store.loadState();
      final matches = state?.habits
          .where((h) => h.name == args['name'])
          .toList();
      if (matches == null || matches.length != 1) {
        throw const FormatException('请填写唯一且完整的习惯名。');
      }
      args['id'] = matches.single.id;
    }
    return ConfirmedAction._(
      form.action,
      Map.unmodifiable(args),
      today,
      services,
    );
  }

  /// 消费预览，重新检查日期、权限、对象和工具契约。
  Future<ToolResult> confirm(
    ToolExecutor executor,
    ToolServices current,
    DateTime now, {
    bool Function()? active,
  }) async {
    if (_consumed) throw StateError('consumed');
    _consumed = true;
    final ctx = ToolContext(services: current, now: now, messageId: id);
    final spec = executor.registry.byId(action.tool);
    if (!identical(services, current) ||
        ctx.todayIso() != day ||
        spec == null ||
        !action.allowed(executor.registry) ||
        ToolPolicy.risk(spec, args) !=
            (action.write ? ToolRisk.write : ToolRisk.read) ||
        !validateAgainstSchema(spec.jsonSchema, args).isValid) {
      throw const FormatException('日期、操作或数据已变化，请重新核对。');
    }
    if (action == LocalAction.checkIn) {
      final refreshed = await preview(
        LocalForm(action, text: args['name'] as String),
        current,
        day,
      );
      if (refreshed.args['id'] != args['id']) {
        throw const FormatException('习惯已变化，请重新选择。');
      }
    }
    if (active != null && !active()) throw const FormatException('预览已失效。');
    return executor.execute(
      ToolInvocation(
        toolId: action.tool,
        args: args,
        ctx: ctx,
        scope: ExecutionScope.message(id),
      ),
    );
  }
}
