import '../agent/latest_ledger_query.dart';
import '../core_logic/core/core.dart' show coreCnToNum;
import '../core_logic/rule/chat_rule_engine.dart';
import '../core_logic/rule/rule_ledger.dart'
    show normalizeMixedCurrency, ruleLedgerFallbackAmount;
import 'local_weekday_reply.dart';
import 'nav_intent.dart';
import 'reminder_request.dart';

/// 只接受完整的用户指令，模型输出不进入这个入口。
typedef LocalRow = (String, Map<String, Object>, String);

/// 语音和对话共用同一组确定性操作。识别成功不代表已经授权写入。
abstract final class LocalCommand {
  // 餐费和其他消费共用请求用语。只在指令位置识别，保留原话里的否定和金额。
  static const _askForMe = r'(?:(?:请|麻烦) *)?(?:你 *)?(?:帮我|给我) *';
  static const _record = r'记一下账?|记一笔|记个账|记账|记下来|记录一下';
  static const _payment = '微信|支付宝|现金|银行卡';
  static const _paymentPhrase =
      '(?:支付方式是?|是)? *(?:用 *)?(?<payment>$_payment) *(?:支付的?|付的|付款的?)?';

  // 只匹配整句，金额和记账动词之间允许有语音转写留下的空格或逗号。
  static final _meal = RegExp(
    '^(?:$_askForMe|(?:请|麻烦你)?我?)(?:把|(?<prefix>$_record))?[，, ]*'
    r'(?<day>昨晚|昨天|今天|今晚)? *(?<period>早上|上午|中午|下午|晚上)? *(?:我)?'
    r'(?<item>吃个?饭|(?:吃了?)?(?:火锅|烧烤|晚餐|晚饭|午餐|午饭|早餐|早饭|外卖))'
    r'(?:的钱)?(?:记一下|记一笔)?[，, ]*(?<spent>花了?|付了?|用了?|消费了?)? *'
    r'(?:(?<amount>\d{1,7}(?:\.\d{1,2})?|[一二两三四五六七八九十百零]{1,5}) *'
    r'(?<unit>[元块](?:钱|(?<jiao>[0-9零一二两三四五六七八九])(?:毛|角)?)?)?'
    '(?:[，,。 ]*$_paymentPhrase)?)?'
    '(?:[，,。 ]*(?:$_askForMe|请|麻烦你)?(?<suffix>$_record))?[。！!]*\$',
  );

  static ({String? day, String item, String? amount})? _matchMeal(String text) {
    if (text.length > 200) return null;
    final m = _meal.firstMatch(text.replaceAll(RegExp(' +'), ' '));
    if (m == null) return null;
    final day = m.namedGroup('day');
    final period = m.namedGroup('period');
    if (day?.endsWith('晚') == true && period != null) return null;
    // 没有日期时，要求明确指令，或同时说了金额单位和消费动作、支付方式之一。
    if (day == null &&
        m.namedGroup('suffix') == null &&
        (m.namedGroup('unit') == null ||
            m.namedGroup('prefix') == null &&
                m.namedGroup('spent') == null &&
                m.namedGroup('payment') == null)) {
      return null;
    }
    var amount = m.namedGroup('amount');
    if (amount != null && !RegExp(r'^\d').hasMatch(amount)) {
      if (!_chineseAmount.hasMatch(amount)) return null;
      amount = coreCnToNum(amount)?.toString();
    }
    final jiao = m.namedGroup('jiao');
    if (jiao != null) {
      if (amount == null || amount.contains('.')) return null;
      amount = '$amount.${coreCnToNum(jiao)}';
    }
    final payment = m.namedGroup('payment');
    final item = '${period ?? ""}${m.namedGroup("item")}';
    return (
      day: day,
      item: payment == null ? item : '$item · $payment支付',
      amount: amount,
    );
  }

  /// 餐费只生成待核对预览，缺少金额则只问金额。
  static String? mealItem(String text, {bool requireDate = false}) {
    final m = _matchMeal(text);
    if (m == null ||
        requireDate && m.day == null ||
        m.amount == null && !text.contains('记')) {
      return null;
    }
    return '${m.day ?? "今天"}${m.item}';
  }

  /// 保留原日期和项目，补齐金额后才允许预览。
  static LocalRow? meal(String text, DateTime now, {String? amount}) {
    final m = _matchMeal(text);
    if (m == null) return null;
    final money = adjustAmount({}, amount ?? m.amount ?? '');
    if (money == null) return null;
    final date = DateTime(
      now.year,
      now.month,
      now.day - (m.day?.startsWith('昨') == true ? 1 : 0),
    ).toIso8601String().substring(0, 10);
    return _mealRow({
      ...money,
      'note': m.item,
      'category': '餐饮',
      'direction': 'out',
      'date': date,
    });
  }

  static LocalRow _mealRow(Map<String, Object> args) => (
    'ledger.add',
    args,
    '${args["date"]} · ${args["note"]} · 餐饮支出 ${args["amount"]} 元',
  );

  static final _mealDetail = RegExp(
    '^(?:$_paymentPhrase|(?:记在|记到)?餐饮(?:分类)?下?)[。！!]*\$',
  );

  /// 只能补充当前单笔餐费预览。支付方式没有专属字段，随备注展示并保存。
  static LocalRow? followMeal(List<LocalRow>? rows, String text) {
    if (rows == null || rows.length != 1) return null;
    final (tool, args, _) = rows.single;
    if (tool != 'ledger.add' ||
        args['category'] != '餐饮' ||
        args['direction'] != 'out' ||
        args['note'] is! String) {
      return null;
    }
    final detail = _mealDetail.firstMatch(text);
    if (detail == null) return null;
    final payment = detail.namedGroup('payment');
    if (payment == null) return rows.single;
    final note = (args['note'] as String).replaceFirst(
      RegExp(' · (?:$_payment)支付\$'),
      '',
    );
    return _mealRow({...args, 'note': '$note · $payment支付'});
  }

  static final _stop = RegExp(
    r'^(?:先)?(?:取消|算了|不用了?|不要了?|别|不记了|不加了|取消这条|取消刚才的?[待代]办|不用提醒了|别提醒了|不要提醒了|取消提醒|取消这次提醒)[吧。！! ]*$',
  );
  static final _accept = RegExp(r'^(?:确认执行|确认|确定|好|好的|可以|同意|执行|是的?)[。！! ]*$');
  static final _unsafe = RegExp(
    r'取消|不用|别记|不要|删除|清空|如果|假如|然后|顺便|同时|并且|或者|提醒我|[？?「」\r\n]|<\||[吗呢嘛]$',
  );
  static const _prefix = r'^(?:请|麻烦)?(?:你)?(?:帮我|给我)?';
  static final _note = RegExp(
    '$_prefix(?:添加|新增|新建|记|写)(?:一个|一条|个|条)?(?:笔记|备忘录)[，,：: ]*(.+)\$',
  );
  static final _check = RegExp(
    '$_prefix(?:今天)?(?:给)?(?:打卡 *(.+)|(.+?) *打卡)[。！!]*\$',
  );
  static final _chineseAmount = RegExp(
    r'^(?:[一二两三四五六七八九]百(?:零[一二三四五六七八九]|[一二三四五六七八九]十[一二三四五六七八九]?)?|[一二三四五六七八九]?十[一二三四五六七八九]?|[一二两三四五六七八九])$',
  );
  static final _money = RegExp(
    r'^(?:第([一二两三四五六七八九十0-9]{1,2})笔)?(?:金额)?(?:改成|改为|换成|是|应该是|实际是)? *(\d{1,7}(?:\.\d{1,2})?|[一二两三四五六七八九十百零]{1,5}) *[元块]钱?[。！!]*$',
  );
  static final _missing = RegExp(
    '$_prefix(?:记一笔|记个账|记账)[，,：: ]*(早餐|早饭|午餐|午饭|晚餐|晚饭|打车|地铁|公交|咖啡|购物|水果|买菜|外卖|工资|奖金)[。！!]*\$',
  );
  static final _amounts = RegExp(r'[0-9零〇一二两三四五六七八九十百千]+\s*[元块]');
  static final _read = RegExp(
    r'^(?:请问|请|麻烦)?(?:你)?(?:帮我|给我)?(?:查一下|查查|查询|查看|看看|看一下|列出|告诉我)?(?:我的?)?',
  );
  static final _monthly = RegExp(
    r'^(这个月|本月|当月|上个月|上月)(?:的)?(?:我)?(?:一共|总共|累计)?(花了?|支出|消费了?|收入|收支|赚了?)(?:了)?(?:多少(?:钱|元)?|统计|情况|明细)?$',
  );

  /// 当前预览支持口头撤销，但口头同意只能引导点击。
  static bool cancel(String text) => _stop.hasMatch(text);

  /// 不签发任何确认凭证。
  static bool accept(String text) => _accept.hasMatch(text);

  /// 只缺金额时保留项目，避免让人重说一遍。
  static String? missingAmount(String text) => _missing.firstMatch(text)?[1];

  /// 只接受带货币单位的金额，避免把日期、时刻当成钱。
  static ({int? index, String amount})? correction(String text) {
    final m = _money.firstMatch(normalizeMixedCurrency(text));
    if (m == null) return null;
    if (!RegExp(r'^\d').hasMatch(m[2]!) && !_chineseAmount.hasMatch(m[2]!)) {
      return null;
    }
    final index = coreCnToNum(m[1]);
    if (m[1] != null && (index == null || index < 1)) return null;
    return (index: index == null ? null : index - 1, amount: m[2]!);
  }

  /// 延续上一轮查询，切换日期、收支方向或翻页。
  static LocalRow? followQuery(LocalRow previous, String text) {
    final key = text
        .replaceAll(' ', '')
        .replaceFirst(RegExp('^那'), '')
        .replaceFirst(RegExp(r'[呢吗呀啊？?。！!]*$'), '');
    if (previous.$1 == 'expiry.query' &&
        const ['继续', '下一页', '继续看', '看下一页'].contains(key)) {
      return previous;
    }
    if (previous.$1 == 'ledger.stats') {
      final month = previous.$2['scope'] == 'last' ? '上月' : '本月';
      final kind = previous.$2['direction'] == 'income'
          ? '收入'
          : previous.$2['direction'] == 'out'
          ? '支出'
          : '收支';
      if (const ['本月', '这个月', '上个月', '上月'].contains(key)) {
        return query('$key$kind');
      }
      if (const ['收入', '支出', '收支'].contains(key)) return query('$month$key');
    }
    if (!const ['今天', '明天', '后天'].contains(key)) return null;
    return switch (previous.$1) {
      'todo.query' => query('$key待办'),
      'schedule.query' => query('$key日程'),
      _ => null,
    };
  }

  /// 只改数值，保留用户之前给出的账目、日期和方向。
  static Map<String, Object>? adjustAmount(
    Map<String, Object> args,
    String amount,
  ) {
    final fen = ruleLedgerFallbackAmount('$amount元')['fen'];
    return fen is int && fen > 0
        ? {...args, 'amount': fen / 100, 'amountFen': fen}
        : null;
  }

  /// 限定到工具实际支持的查询范围。
  static LocalRow? query(String text) {
    final latest = LatestLedgerQuery.parse(text);
    if (latest != null) return ('ledger.query', latest.args, text);
    final key = text
        .replaceAll(' ', '')
        .replaceFirst(_read, '')
        .replaceFirst(RegExp(r'[呢吗呀啊？?。！!]*$'), '');
    final monthly = _monthly.firstMatch(key);
    if (monthly != null && !key.endsWith('明细')) {
      final kind = monthly[2]!;
      return (
        'ledger.stats',
        {
          'scope': key.startsWith('上') ? 'last' : 'current',
          if (kind != '收支')
            'direction': kind == '收入' || kind.startsWith('赚')
                ? 'income'
                : 'out',
        },
        text,
      );
    }
    final task = RegExp(
      r'^(今天|今日|明天|后天|逾期|过期|已完成|未完成|没完成|待完成)?(?:还)?(?:有哪些|有什么|有多少|还有多少|的)?(?:我的)?(?:待办事项|待办|代办|任务)(没完成|未完成|已完成|有哪些|有什么|列表|有多少)?$',
    ).firstMatch(key);
    if (task != null && (task[1] == null || !key.endsWith('完成'))) {
      final scope = switch (task[1] ?? task[2]) {
        '今天' || '今日' => 'today',
        '明天' => 'tomorrow',
        '后天' => 'dayAfterTomorrow',
        '逾期' || '过期' => 'overdue',
        '已完成' => 'done',
        _ => 'open',
      };
      return ('todo.query', {'scope': scope}, text);
    }
    if (RegExp(
      r'^(今天|今日|明天|后天|未来七天|未来7天|全部|所有)(?:的|有(?:哪些|什么|多少))?(?:日程|行程|安排)(?:有哪些|列表)?$',
    ).hasMatch(key)) {
      return (
        'schedule.query',
        {
          'scope': switch (key.substring(0, 2)) {
            '今天' || '今日' => 'today',
            '明天' => 'tomorrow',
            '后天' => 'dayAfterTomorrow',
            '未来' => 'upcoming',
            _ => 'all',
          },
        },
        text,
      );
    }
    if (RegExp(r'^(?:今天)?(?:有哪些|有什么|的)?习惯(?:要打卡|打卡情况|列表|有哪些)?$')
        .hasMatch(key)) {
      return ('habit.query', {}, text);
    }
    if (RegExp(r'^(?:最近|最新|上)(?:一条|一次|的)?体重(?:记录|是多少|多少)?$').hasMatch(key)) {
      return ('weight.query', {'latest': true}, text);
    }
    if (RegExp(r'^(?:有哪些|有什么|哪些)?(?:东西|物品)?(?:快过期了?|即将到期|已过期)(?:的物品)?$')
        .hasMatch(key)) {
      return (
        'expiry.query',
        {'status': key.contains('已过期') ? '已过期' : '即将到期'},
        text,
      );
    }
    return null;
  }

  /// 笔记正文和习惯名必须由用户明确提供，先预览再调用现有工具。
  static LocalRow? writing(String text) {
    if (text.length > 200 || _unsafe.hasMatch(text)) return null;
    final note = _note.firstMatch(text)?[1]?.trim();
    if (note != null && note.isNotEmpty) {
      return ('notes.add', {'body': note}, '笔记 · $note');
    }
    final match = _check.firstMatch(text);
    final name = (match?[1] ?? match?[2])
        ?.replaceFirst(RegExp(r'[。！!]+$'), '')
        .trim();
    if (name != null &&
        RegExp(r'^[\u4e00-\u9fffA-Za-z0-9]{1,20}$').hasMatch(name) &&
        !RegExp(
          '今天|昨天|明天|前天|后天|上周|每天|每日|已经|有没有|查看|查询|多少|哪些|什么|打卡|情况|记录|习惯|提醒|失败|怎么|如何|让我|叫我|帮他|他说|想要|能否|能不能|请问|可否|是否|[没不别]|了\$',
        ).hasMatch(name)) {
      return ('habit.check_in', {'name': name}, '今天打卡 · $name');
    }
    return null;
  }

  /// 完整听写才允许复用。普通聊天、含糊或有否定的录音仍按原配置识别。
  static String? transcript(String text) {
    if (text.isEmpty || text.length > 200) return null;
    // 仅修正指令开头，不能改写账目名称或笔记正文里的同音字。
    if (text.startsWith('当我')) {
      final candidate = '帮我${text.substring(2)}';
      if (expenses(candidate, const ChatRuleEngine())?.isNotEmpty == true ||
          missingAmount(candidate) != null ||
          ReminderRequest.draft(candidate) != null) {
        return candidate;
      }
    }
    if (cancel(text) ||
        accept(text) ||
        parseNavIntent(text) != null ||
        localWeekdayReply(text) != null ||
        query(text) != null ||
        RegExp(r'^那?(?:今天|明天|后天|上个?月|这个月|本月|收入|支出|收支)呢[？?。]*$')
            .hasMatch(text)) {
      return text;
    }
    final task = ReminderRequest.voiceCommand(text);
    if (task != null) return task;
    if (_unsafe.hasMatch(text)) return null;
    if (mealItem(text) != null ||
        _mealDetail.hasMatch(text) ||
        writing(text) != null ||
        missingAmount(text) != null ||
        correction(text) != null) {
      return text;
    }
    const engine = ChatRuleEngine();
    if (engine.respond(text) is RuleToolCall ||
        expenses(text, engine)?.isNotEmpty == true) {
      return text;
    }
    return null;
  }

  static final _requestSuffix = RegExp('$_askForMe(?:$_record)[。！!]*\$');

  /// 只有明确指令才能让原本走对话的消费描述直接进入核对。
  static bool requestsExpense(String text) => _requestSuffix.hasMatch(text);

  /// null 表示不是此类语句，空列表表示多个金额没有全部匹配，禁止部分写入。
  static List<LocalRow>? expenses(String rawText, ChatRuleEngine engine) {
    // Only normalize complete currency words, never dates or the original transcript.
    final request = _requestSuffix.firstMatch(rawText);
    final body = request == null
        ? rawText
        : rawText
              .substring(0, request.start)
              .replaceFirst(RegExp(r'[，, ]+$'), '');
    final text = normalizeMixedCurrency(body)
        .replaceAllMapped(RegExp(r'[零〇一二两三四五六七八九十百千]+(?=\s*[元块])'), (m) {
          final raw = m[0]!;
          if (!_chineseAmount.hasMatch(raw)) {
            return raw;
          }
          return coreCnToNum(raw)?.toString() ?? raw;
        });
    final count = _amounts.allMatches(text).length;
    if (count == 0) return null;
    final rows = <LocalRow>[];
    final input = text
        .replaceFirst(RegExp(r'^(?:帮我)?(?:记账|记一下|记一笔|记录)[:：， ]*'), '')
        .replaceFirst(RegExp('^今天'), '')
        .trim();
    final pattern = RegExp(
      r'[，,、。；;\s]*(?:然后|还有|和)?(?:早上|上午|中午|下午|晚上)?(?:吃了?|坐|买了?)?(早餐|早饭|午餐|午饭|晚餐|晚饭|吃饭|饭|打车|地铁|公交|咖啡|购物|水果|买菜|外卖)(?:花了?|用了?|付了?|消费了?)?\s*(\d{1,7}(?:\.\d{1,2})?)\s*[元块]钱?',
    );
    var cursor = 0;
    for (final match in pattern.allMatches(input)) {
      if (match.start != cursor || rows.length >= 12) break;
      var title = match[1]!;
      if (title == '饭' || title == '吃饭') {
        title = match[0]!.contains('中午')
            ? '午餐'
            : match[0]!.contains('晚上')
            ? '晚餐'
            : '餐饮';
      }
      final line = '$title${match[2]}元';
      final parsed = engine.respond('记一笔$line');
      if (parsed is! RuleToolCall ||
          parsed.result.toolId != 'ledger.add' ||
          (double.tryParse(match[2]!) ?? 0) <= 0) {
        break;
      }
      rows.add(('ledger.add', {...parsed.result.args, 'title': title}, line));
      cursor = match.end;
    }
    if (!RegExp(r'^[。！!\s]*$').hasMatch(input.substring(cursor)) ||
        rows.isEmpty) {
      return count < 2 ? null : const [];
    }
    return rows;
  }
}
