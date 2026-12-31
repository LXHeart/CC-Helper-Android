import '../agent/tools/date_arg.dart';
import '../agent/tools/ledger_tools.dart' show parseLedgerAmountFen;

/// 先检查无法表达的限制，再核对模型提出的写入。返回值只在本机展示。
class ActionConstraints {
  static final _frequency = RegExp(
    r'礼拜|每周|每星期|每个星期|一周|每月|隔天|隔日|工作日|周末|星期[一二三四五六日天]|周[一二三四五六日天]|[两二三四五六七八九十0-9]+次|每隔',
  );
  static final _negative = RegExp(
    r'不要|别(?!用通知|用闹钟)|不许|禁止|取消(?:新增|创建|保存)|不用(?:记|存|添加|创建)|先不|无需|勿|不想|不再|不能',
  );
  static final _money = RegExp(
    r'(?<![0-9.,，+负-])([0-9]+(?:\.[0-9]{1,2})?)(?:元|块|(?=[，,]顺便)|$)',
  );
  static final _month = RegExp(
    r'(?:([0-9]{4})年)?([0-9]{1,2})月|上个月|上月|本月|这个月|下个月|下月',
  );
  static final _clock = RegExp(
    r'[0-9]{1,2}[:：][0-9]{2}|(?:早上|上午|中午|下午|晚上|凌晨)[一二两三四五六七八九十0-9]+点(?:半|[零一二两三四五六七八九十0-9]+分?)?',
  );
  static const _scope = '目前只支持周期总预算，不能设置分类预算。原预算未改动。';
  static const _daily = '目前只支持每日习惯，无法设置这个频率。要改成每天吗？';
  static const _check = '没有执行这项操作。请核对要修改的对象、金额和时间。';

  /// 对不能完整表达的操作直接说明范围，无需等待模型。
  static String? unsupported(String words) {
    if (RegExp('如何|怎么|假如|如果|查询|查看|有哪些|是多少|多少钱').hasMatch(words)) return null;
    if (words.contains('习惯') &&
        _frequency.hasMatch(words) &&
        RegExp('创建|养成|设置|新增|加|建立|设个|建个').hasMatch(words)) {
      return _daily;
    }
    if (words.contains('预算') &&
        RegExp('餐饮|吃饭|饮食|交通|购物|娱乐|旅游|旅行|宠物|分类|教育|医疗|房租|伙食|日用')
            .hasMatch(words) &&
        RegExp('设置|设为|调到|改为|改成|设个|[0-9]').hasMatch(words)) {
      return _scope;
    }
    return null;
  }

  /// 同轮多次写入也要逐项比对，不能以模型的合法参数代替原话。
  static String? check(
    String words,
    String tool,
    Map<String, Object> args,
    DateTime now,
  ) {
    final text = words.replaceAll(RegExp(r'[。，,！!]+$'), '').replaceAll(' ', '');
    if (_negative.hasMatch(text) ||
        RegExp('怎么|如何|假如|如果|他说|她说|举例').hasMatch(text)) {
      return '这次没有执行写入。需要操作时请明确说明。';
    }
    if (tool == 'habit.add' || tool == 'habit.update') {
      if (_frequency.hasMatch(text)) return _daily;
      if (tool == 'habit.add') {
        final name = args['name'];
        if (name is! String || name.isEmpty) return _check;
        final subject = RegExp.escape(name);
        if (!RegExp(
          '^(?:请|麻烦你)?(?:帮我|给我|我要|我想)?(?:新增|创建|添加|设立|建立|养成|设置|加|建|设)(?:一个|个)?(?:每天|每日)?(?:$subject(?:的)?习惯|习惯[：:]?$subject)'
          r'$',
        ).hasMatch(text)) {
          return _check;
        }
      }
    }
    if (text.contains('预算') &&
        tool != 'ledger.budget.set' &&
        !text.contains('订阅')) {
      return _check;
    }
    final budget = tool == 'ledger.budget.set';
    if (budget) {
      if (!RegExp('设置|设为|设定|设成|调整|改成|改为').hasMatch(text)) return _check;
      final months = _month.allMatches(text).toList();
      final amounts = _money.allMatches(text).toList();
      // 总额只接受能完全解释的句子。未知分类名也不能默认为总额。
      final rest = text
          .replaceAll(_month, '')
          .replaceAll(_money, '')
          .replaceAll(
            RegExp(
              r'麻烦你|请|给我|帮我|把|一个|一下|设定|设置|预算|总额|总|金额|调整|改成|改为|设为|设成|设|为|到|的|是|[，,：:]',
            ),
            '',
          );
      if (rest.isNotEmpty || !text.contains('预算')) return _scope;
      if (months.length > 1 ||
          amounts.length != 1 ||
          args['periodType'] == 'custom') {
        return _check;
      }
      final m = months.firstOrNull;
      if (m?[2] != null && (int.parse(m![2]!) < 1 || int.parse(m[2]!) > 12)) {
        return _check;
      }
      final month = m?[2] != null
          ? DateTime(int.tryParse(m?[1] ?? '') ?? now.year, int.parse(m![2]!))
          : DateTime(
              now.year,
              now.month +
                  ((m?[0] ?? '').startsWith('下')
                      ? 1
                      : (m?[0] ?? '').startsWith('上')
                      ? -1
                      : 0),
            );
      if ((args['month'] ?? now.toIso8601String().substring(0, 7)) !=
          month.toIso8601String().substring(0, 7)) {
        return _check;
      }
    }
    if (args.containsKey('amount') || budget) {
      final values = _money.allMatches(text).toList();
      final actual = parseLedgerAmountFen(args['amount']);
      if (values.length != 1 ||
          !actual.isOk ||
          actual.fen != parseLedgerAmountFen(values.single[1]).fen) {
        return _check;
      }
    }
    final id = args['id'];
    if (id != null &&
        !RegExp(
          '(?:ID|编号|记录[（(])[:：]?${RegExp.escape('$id')}(?![a-zA-Z0-9_-])',
          caseSensitive: false,
        ).hasMatch(text)) {
      return '无法核对要修改的记录，请先选择具体对象。';
    }
    if (tool.startsWith('todo.') ||
        tool.startsWith('schedule.') ||
        tool.startsWith('alarm.')) {
      final times = _clock.allMatches(text).toList();
      if (tool == 'todo.add') {
        final days = RegExp(r'大后天|今天|明天|后天|[0-9]{4}-[0-9]{2}-[0-9]{2}')
            .allMatches(text)
            .toList();
        if (days.length == 1) {
          final today = now.toIso8601String().substring(0, 10);
          final wanted = resolveDateArg(days.single[0], today);
          final given = resolveDateArg(args['dueDate']?.toString(), today);
          if (wanted is! DateArgResolved ||
              given is! DateArgResolved ||
              wanted.iso != given.iso) {
            return _check;
          }
        }
      }
      final time = args['dueTime'] ?? args['startTime'] ?? args['time'];
      if (times.length == 1 && (time != null || tool.endsWith('.add'))) {
        String normalize(String value) =>
            normalizeChineseTimeArg(value)?.hhmm ??
            value.replaceAll('：', ':').padLeft(5, '0');
        if (normalize(times.single[0]!) != normalize('$time')) return _check;
      }
    }
    return null;
  }
}
