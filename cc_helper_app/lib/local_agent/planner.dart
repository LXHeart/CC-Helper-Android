import '../agent/tool_policy.dart';
import '../agent/tool_registry.dart';
import '../outreach/experience_rules.dart';

/// 模型只能提议这里的一项。所有可变字段均由用户在本机表单中提供。
enum LocalAction {
  /// 今天到期的待办。
  today('todo.today', '今天到期的待办', 'todo.query', scope: 'today'),

  /// 已逾期待办。
  overdue('todo.overdue', '已逾期待办', 'todo.query', scope: 'overdue'),

  /// 未完成待办。
  open('todo.open', '未完成待办', 'todo.query', scope: 'open'),

  /// 已完成待办。
  done('todo.done', '已完成待办', 'todo.query', scope: 'done'),

  /// 今天的日程。
  calendar('schedule.today', '今天的日程', 'schedule.query', scope: 'today'),

  /// 今天到未来第七天，含首尾。
  upcoming(
    'schedule.upcoming',
    '今天及之后七天的日程',
    'schedule.query',
    scope: 'upcoming',
  ),

  /// 全部日程。
  all('schedule.all', '全部日程', 'schedule.query', scope: 'all'),

  /// 本月收支统计。
  current('ledger.current', '本月收支统计', 'ledger.stats', scope: 'current'),

  /// 上月收支统计。
  last('ledger.last', '上月收支统计', 'ledger.stats', scope: 'last'),

  /// 按关键词查笔记。
  search('notes.search', '按关键词查笔记', 'notes.query'),

  /// 习惯和今日打卡情况。
  habits('habit.list', '习惯和今日打卡情况', 'habit.query'),

  /// 新增待办。
  todo('todo.add', '新增待办', 'todo.add', write: true),

  /// 新增笔记。
  note('notes.add', '新增笔记', 'notes.add', write: true),

  /// 新增日程。
  event('schedule.add', '新增日程', 'schedule.add', write: true),

  /// 记一笔支出。
  expense('ledger.out', '记一笔支出', 'ledger.add', write: true),

  /// 记一笔收入。
  income('ledger.income', '记一笔收入', 'ledger.add', write: true),

  /// 给今天的习惯打卡。
  checkIn('habit.check', '给今天的习惯打卡', 'habit.check_in', write: true);

  const LocalAction(
    this.code,
    this.label,
    this.tool, {
    this.scope,
    this.write = false,
  });

  /// 模型代号、用户可见名称与注册工具标识。
  final String code, label, tool;

  /// 预设查询范围。
  final String? scope;

  /// 是否需要写入业务数据。
  final bool write;

  /// 只开放注册表和实际风险都符合约定的动作。
  bool allowed(ToolRegistry registry) {
    final spec = registry.byId(tool);
    if (spec == null ||
        spec.needsConfirm ||
        spec.isWrite != write ||
        ToolPolicy.risk(spec, {}) != (write ? ToolRisk.write : ToolRisk.read)) {
      return false;
    }
    if (scope == null) return true;
    final props = spec.jsonSchema['properties'];
    final field = props is Map ? props['scope'] : null;
    final options = field is Map ? field['enum'] : null;
    return options is List && options.contains(scope);
  }
}

/// 本机记忆识别实验的展示结果，不直接触发保存。
enum MemoryIntent {
  /// 长期偏好。
  preference('长期偏好'),

  /// 重要经历。
  event('重要经历'),

  /// 心愿。
  wish('心愿'),

  /// 心愿已实现。
  achieved('心愿已实现'),

  /// 放弃心愿。
  abandoned('放弃心愿'),

  /// 不记录或停止提及。
  stop('不记录或停止提及'),

  /// 未识别到可保存的信息。
  none('未识别到可保存的信息');

  const MemoryIntent(this.label);

  /// 展示给用户的判断。
  final String label;
}

/// 推理只接触提示和限制输出的语法。
typedef Classify = Future<String> Function(String prompt, String grammar);

/// 模型建议、追问和可选项都不能携带执行参数。
typedef ActionAdvice = ({
  String code,
  String? question,
  List<LocalAction> choices,
});

/// 只允许完整枚举输出。没有参数通道、工具、存储或确认凭证。
class LocalPlanner {
  /// 注入可替换的纯识别函数。
  const LocalPlanner(Classify classify) : _classify = classify, _remote = null;

  /// 云端只读取本轮原话和允许的代号，不接收本机模型的模板或语法。
  const LocalPlanner.remote(this._remote) : _classify = null;

  /// 返回受限枚举，不返回可执行的参数。
  final Classify? _classify;
  final Future<String> Function(String, String, Iterable<String>)? _remote;

  static final _stop = RegExp(
    '不要记|别记|不记录|不保存|不要保存|别保存|忘记|忘掉|忘了|别再主动提|别再提|不要再提|停止提',
  );
  static final _unsafe = RegExp(
    r'<\||\|>|[\x00-\x1f]|假如|如果|举例|转述|他说|她说|顺便|同时|并且|[「」]|删除|清空|撤销',
  );

  /// 跳过超长、敏感、转述和撤回请求。
  static bool blocked(String input) =>
      input.trim().isEmpty ||
      input.length > 240 ||
      _unsafe.hasMatch(input) ||
      _stop.hasMatch(input) ||
      ExperienceFact.restricted(input);

  Future<String> _choose(
    String input,
    String task,
    Map<String, String> choices,
  ) async {
    final catalog = choices.entries.map((e) => '${e.key} ${e.value}').join('、');
    final instruction = '$task。返回一个 JSON 对象，action 字段必须从下面选择一个代号。$catalog。';
    if (_remote case final remote?) {
      final code = await remote(input, instruction, choices.keys);
      return choices.containsKey(code) ? code : 'none';
    }
    final prompt =
        '<|im_start|>system\n$instruction<|im_end|>\n'
        '<|im_start|>user\n$input<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n{"action":"';
    final grammar = 'root ::= ${choices.keys.map((k) => '"$k"').join(" | ")}';
    final prediction = await _classify!(prompt, grammar);
    return choices.containsKey(prediction) ? prediction : 'none';
  }

  static final _domains = {
    'todo': RegExp('[待代]办|任务|事项|提醒我'),
    'schedule': RegExp('日程|日历|行程'),
    'ledger': RegExp('账|收支|支出|花了|消费|开销|进账|收入|费用'),
    'notes': RegExp('笔记|备忘录'),
    'habit': RegExp('习惯|打卡|签到'),
  };
  static final _read = RegExp('查|搜|看看|看一下|找|列出|统计|多少|哪些|什么|有没有|情况|总共');
  static final _write = RegExp(
    '提醒我|添加|新建|新增|增加|加到|加个|加进|写进|存到|记下来|记一笔|记笔|记一下账|安排一|打个卡|签到|(?:设置?|创建)(?:个|一个|一条)?(?:[待代]办|日程|笔记)',
  );
  static final Map<LocalAction, RegExp> _scope = {
    LocalAction.open: RegExp('未完成|没做完|没完成|未做完'),
    LocalAction.overdue: RegExp('过期|逾期'),
    LocalAction.done: RegExp('已完成|已做完|打勾'),
    LocalAction.current: RegExp('本月|这个月|当月'),
    LocalAction.last: RegExp('上月|上个月'),
    LocalAction.today: RegExp('今天|今日'),
    LocalAction.calendar: RegExp('今天|今日'),
    LocalAction.upcoming: RegExp('未来七天|未来7天'),
    LocalAction.all: RegExp('全部|所有'),
  };

  /// 明示的范围约束候选集。没有业务词时仍保留语义模型的跨域判断。
  Future<ActionAdvice> advise(
    String text,
    Iterable<LocalAction> available,
  ) async {
    ActionAdvice result(
      String code, [
      String? question,
      List<LocalAction> choices = const [],
    ]) => (code: code, question: question, choices: choices);
    if (RegExp('删除|清空|撤销|修改|改成|顺便|同时|并且').hasMatch(text)) {
      return result('unsupported');
    }
    if (blocked(text) ||
        RegExp('不要|别帮|不想|不用|取消|不必|没让|没有让|别给|别查|别加').hasMatch(text)) {
      return result('none');
    }
    final domains = _domains.entries
        .where((e) => e.value.hasMatch(text))
        .map((e) => e.key)
        .toSet();
    final read = _read.hasMatch(text);
    final write = _write.hasMatch(
      text.replaceAll(RegExp('签到(?:情况|记录|列表)'), ''),
    );
    final expense = RegExp('支出|花了|消费|费用|开销').hasMatch(text);
    final income = RegExp('收入|进账').hasMatch(text);
    final candidates = available
        .where(
          (a) =>
              (domains.isEmpty || domains.contains(a.code.split('.').first)) &&
              (read == write || a.write == write) &&
              !(expense && a == LocalAction.income) &&
              !(income && a == LocalAction.expense),
        )
        .toList();
    if (expense && income && !read) {
      return result('clarify', '这笔账是收入还是支出？请说明一个方向。');
    }
    if (candidates.isEmpty) return result('unsupported');
    final scopes = candidates
        .where((a) => _scope[a]?.hasMatch(text) ?? false)
        .toList();
    ActionAdvice ask(String question, List<LocalAction> options) =>
        result('clarify', question, options.length <= 4 ? options : const []);
    if (domains.length > 1 || (read && write)) {
      return ask('你想先办哪一件事？请选一个操作，或换句话说。', candidates);
    }
    if (scopes.length > 1) return ask('你想查哪个范围？', scopes);
    if (RegExp(r'^(?:请|麻烦)?(?:帮我)?(?:记一下|记个事|记下来|记录一下)[。？?]?$')
        .hasMatch(text.trim())) {
      return ask(
        '想记一笔支出、写笔记，还是加待办？',
        candidates
            .where(
              (a) => const [
                LocalAction.expense,
                LocalAction.note,
                LocalAction.todo,
              ].contains(a),
            )
            .toList(),
      );
    }
    if (domains.isEmpty && RegExp('刚才|上次那个|照旧|还是那个').hasMatch(text)) {
      return ask('这次要办什么事？请说出具体内容。', const []);
    }
    final choices = read && scopes.isNotEmpty ? scopes : candidates;
    if (read &&
        scopes.isEmpty &&
        choices.length > 1 &&
        domains.length == 1 &&
        !choices.any((a) => a.write)) {
      return ask('要查哪个范围？请选择或补充时间、状态。', choices);
    }
    final code = await _choose(text, '识别明确的个人助手操作，缺少目标时追问', {
      for (final a in choices) a.code: a.label,
      'clarify': '信息不足',
      'unsupported': '其他操作或多个任务',
      'none': '否定、假设、转述或闲聊',
    });
    if (code == 'clarify') return ask('你想办什么事？请选择操作或补充具体内容。', choices);
    return result(code);
  }

  /// 只读代号供离线评测使用。
  Future<String> action(String text, Iterable<LocalAction> available) async =>
      (await advise(text, available)).code;

  /// 明确拒绝优先于任何正向分类。
  Future<MemoryIntent> memory(String text) async {
    if (_stop.hasMatch(text)) return MemoryIntent.stop;
    if (blocked(text) || RegExp('例句|台词|同学|同事|没有|只是|假设').hasMatch(text)) {
      return MemoryIntent.none;
    }
    final code = await _choose(
      text,
      '你给用户刚说的一句话分类。只接受用户本人。愿望、梦想、未来想做的事情选wish，已经发生的重要经历或人生里程碑选event，一贯喜好或以后都要遵守的习惯选preference。只有明确说实现或放弃原有心愿才选achieved或abandoned。转述、假设、举例、否定、临时要求和闲聊选none',
      {for (final m in MemoryIntent.values) m.name: m.label},
    );
    return MemoryIntent.values.byName(code);
  }
}
