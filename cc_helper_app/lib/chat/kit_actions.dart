part of 'chat_controller.dart';

// 同一份字段清单用于模型说明和本机核对。类型、枚举和数值边界由原工具校验。
const _kitFields = {
  'kit.calc': {
    'convert': 'value from to',
    'date_diff': 'from to',
    'bmi': 'weightKg heightCm',
    'scientific': 'expression degrees?',
    'chinese_number': 'number financial?',
    'time_calc': 'mode subtract? firstHours? firstMinutes? firstSeconds? secondHours? secondMinutes? secondSeconds? start? hours? minutes?',
  },
  'kit.finance': {
    'mortgage': 'principal years rate method?',
    'investment': 'monthly years rate',
    'income_tax':
        'monthlySalary monthlyInsurance? monthlyDeduction? annualBonus?',
  },
  'kit.text': {
    'json_format': 'value spaces?',
    'base64': 'value direction',
    'urlcode': 'value direction',
    'timestamp': 'value direction',
    'cron': 'value',
    'color': 'value',
    'hash': 'value algorithm?',
    'uuid': 'count? uppercase? removeDashes?',
    'radix': 'value fromBase toBase',
    'fullwidth': 'value direction',
    'dedupe': 'value sortOrder? ignoreCase? trim?',
    'char_count': 'value',
    'text_diff': 'original updated',
    'pangu': 'value',
    'morse': 'value direction',
  },
  'kit.life': {
    'lunar': 'date?',
    'kinship': 'chain mySex?',
    'random_pick': 'options',
    'coin_dice': 'mode count? sides?',
    'random_number': 'minimum maximum count allowDuplicates?',
  },
};
final _kitInstruction =
    '''
只理解一个工具箱计算或查询请求，返回单个 JSON 对象，不计算结果，不执行，不补造数据。
例如 {"kind":"propose","action":"kit.calc","fields":{"action":"convert","value":5,"from":"km","to":"m"}}。外层 action 为工具，fields.action 为操作，参数如下，? 表示可选。
${jsonEncode(_kitFields)}
金额为元，rate 为百分数。method 用 equal_payment 或 equal_principal。BMI 须明确提供公斤和厘米。日期用 YYYY-MM-DD 或今天、昨天、明天。time_calc 的 mode 为 clock（start 为 HH:mm，增减 hours 或 minutes）或 duration（first 和 second 两组时长），减法给 subtract:true。number 为十进制字符串。科学计算 expression 保留表达式。
文本工具的 value、original、updated 为原样字符串。direction 用 encode/decode，时间戳用 to_unix/to_date，全半角用 half_to_full/full_to_half。algorithm 用 md5/sha1/sha256/all。chain、options 是字符串数组。coin_dice 的 mode 为 coin 或 dice。
改口或补答只给变化，如 {"kind":"patch","changes":{"value":3}}。歧义用 kind=clarify 保留 action 和 fields，另给 missing 为缺失字段。否定、假设和咨询用 {"kind":"none"}。交互页面、读取个人记录、写入、多项和无法完整表达的请求用 {"kind":"unsupported"}。''';

final Map<String, String> _kitQuestions = {
  'action': '要使用工具箱中的哪一项？',
  for (final group in _kitFields.values)
    for (final spec in group.values)
      for (final key in spec.replaceAll('?', '').split(' '))
        key: '请补充这项计算缺少的参数。',
  'from': '请补充起始日期或原单位。',
  'to': '请补充结束日期或目标单位。',
  'value': '请补充要处理的原始值。',
  'expression': '要计算哪个表达式？',
  'weightKg': '请提供体重（公斤），不会读取已有记录。',
  'heightCm': '请提供身高（厘米）。',
  'direction': '请说明转换方向。',
  'mode': '请说明要使用的计算方式。',
  'years': '按多少年计算？',
  'rate': '年利率或年化收益率是多少？',
  'principal': '贷款金额是多少元？',
  'monthly': '每月投入多少元？',
  'monthlySalary': '税前月薪是多少元？',
  'options': '要从哪些选项中随机选择？最多 20 个。',
  'chain': '请从自己开始逐层说明亲属关系。',
  'minimum': '最小值是多少？',
  'maximum': '最大值是多少？',
  'count': '需要生成几个？',
};

class _KitDraft implements ActionDraft {
  const _KitDraft(this.action, this.fields, this.anchor, this.missing);
  @override
  final String action;
  @override
  final Map<String, Object> fields;
  @override
  final DateTime anchor;
  @override
  final String? missing;

  static _KitDraft decode(
    Map<String, dynamic> result,
    DateTime now,
    _KitDraft? previous,
  ) {
    final c = DraftChange.read(result, previous, _kitQuestions, kit: true);
    final f = <String, Object>{if (c.patch) ...previous!.fields, ...c.values};
    final operation = f['action'];
    if (operation == null && f.isEmpty && c.missing == 'action') {
      return _KitDraft(c.action, f, now, 'action');
    }
    final spec = _kitFields[c.action]?[operation];
    if (spec == null ||
        c.patch &&
            previous!.fields['action'] != null &&
            previous.fields['action'] != operation) {
      throw const FormatException();
    }
    final allowed = {'action', ...spec.replaceAll('?', '').split(' ')};
    if (!allowed.containsAll(f.keys) ||
        c.missing != null && !allowed.contains(c.missing) ||
        f.values.whereType<num>().any((n) => !n.isFinite)) {
      throw const FormatException();
    }
    final required = spec.split(' ').where((key) => !key.endsWith('?'));
    final missing =
        c.missing ?? required.where((key) => !f.containsKey(key)).firstOrNull;
    return _KitDraft(
      c.action,
      Map.unmodifiable(f),
      c.patch ? previous!.anchor : now,
      missing,
    );
  }

  @override
  DraftPlan check(DateTime now) {
    if (missing != null) return ask(_kitQuestions[missing]!);
    final f = Map.of(fields);
    final operation = f['action'];
    if (operation == 'date_diff' || operation == 'lunar') {
      for (final key in operation == 'date_diff' ? ['from', 'to'] : ['date']) {
        final date = draftDate(f[key] ?? '今天', anchor);
        if (date == null) return ask('请给出有效日期，例如 2027-01-01。');
        f[key] = date;
      }
    }
    if (operation == 'time_calc') {
      final clock = f['mode'] == 'clock';
      final time = f.keys.any(
        (k) => const {'start', 'hours', 'minutes'}.contains(k),
      );
      final first = f.keys.any((k) => k.startsWith('first'));
      final second = f.keys.any((k) => k.startsWith('second'));
      if (clock
          ? first ||
                second ||
                !f.containsKey('start') ||
                !(f.containsKey('hours') || f.containsKey('minutes'))
          : time || !first || !second) {
        return ask('请给出起始时刻和偏移量，或两段完整时长。');
      }
    }
    if (operation == 'coin_dice' && f['mode'] == 'coin' && f.length != 2) {
      return ask('一次只能抛一枚硬币。');
    }
    if (f.containsKey('direction')) {
      final choices = switch (operation) {
        'timestamp' => const {'to_unix', 'to_date'},
        'fullwidth' => const {'half_to_full', 'full_to_half'},
        _ => const {'encode', 'decode'},
      };
      if (!choices.contains(f['direction'])) return ask('转换方向与工具不匹配，请重新说明。');
    }
    return (args: f, question: null, remindAt: null);
  }
}

extension _KitActions on ChatController {
  Future<void> _calculate(
    ChatEntry entry,
    _KitDraft draft,
    bool Function() active,
  ) async {
    final plan = draft.check(_deviceRef.read(briefingClockProvider)());
    final spec = _deviceRef.read(toolRegistryProvider).byId(draft.action);
    if (spec == null ||
        draft.fields.isNotEmpty &&
            !validateAgainstSchema(spec.jsonSchema, draft.fields).isValid) {
      throw const FormatException();
    }
    if (plan.question case final question?) {
      _appendAgentReply(question, private: true);
    } else {
      await _deviceExecute(entry, draft.action, plan.args, active);
    }
    if (active()) {
      _draft = _Draft(_deviceHistory.last.id, entry.id, draft: draft);
    }
  }
}
