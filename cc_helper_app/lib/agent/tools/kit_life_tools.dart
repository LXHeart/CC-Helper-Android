part of 'kit_tools.dart';

/// `kit.life` —— 生活查询、选择与随机。
class KitLifeTool extends _KitActionTool {
  /// 构造工具。
  const KitLifeTool()
    : super(
        id: 'kit.life',
        description:
            '本地生活小工具：lunar 农历干支节气星座，kinship 亲戚称呼，'
            'random_pick 从候选里选一个，coin_dice 抛硬币或掷骰子，'
            'random_number 生成随机整数。农历表覆盖 1900-01-31 至 2100-12-31；'
            '表外或不存在日期会如实说明。kinship 支持爸爸 / 妈妈 / 哥哥 / 弟弟 / '
            '姐姐 / 妹妹 / 兄弟 / 姐妹 / 丈夫 / 妻子 / 老公 / 老婆 / 儿子 / 女儿 '
            '及 f、m、ob 等简写，最多四层；也可直接说常用称呼（父亲 / 母亲 / 祖父 / '
            '祖母 / 姥爷 / 姥娘 / 姥姥 / 伯伯 / 伯 / 姑妈 / 姑母 / 舅父 / 舅 / 姨母 / '
            '小姨 / 姑丈 / 姨丈 / 丈夫 / 妻子 / 侄 / 甥 / 堂兄弟 / 堂姐妹 / 表兄弟 / '
            '表姐妹，共 25 个）。',
        jsonSchema: _schema,
      );

  static const List<String> _actions = <String>[
    'lunar',
    'kinship',
    'random_pick',
    'coin_dice',
    'random_number',
  ];

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'action': <String, Object>{
        'type': 'string',
        'enum': _actions,
        'description':
            'lunar 农历；kinship 亲戚称呼；random_pick 选一个；'
            'coin_dice 硬币骰子；random_number 随机整数。',
      },
      'date': <String, Object>{
        'type': 'string',
        'description': 'lunar 公历日期 YYYY-MM-DD；不传则用设备本地今天。',
      },
      'chain': <String, Object>{
        'type': 'array',
        'items': <String, Object>{'type': 'string'},
        'description': 'kinship 关系链，从自己向外一层层写，最多四层。',
      },
      'mySex': <String, Object>{
        'type': 'string',
        'enum': <String>['male', 'female', 'any'],
        'description': 'kinship 我的性别；默认 any。',
      },
      'options': <String, Object>{
        'type': 'array',
        'items': <String, Object>{'type': 'string'},
        'description': 'random_pick 候选选项，最多取前 20 个参与抽取。',
      },
      'seed': <String, Object>{
        'type': 'integer',
        'description': 'random_pick 随机种子；同种子可复现。',
      },
      'mode': <String, Object>{
        'type': 'string',
        'enum': <String>['coin', 'dice'],
        'description': 'coin_dice：coin 抛硬币，dice 掷骰子；默认 coin。',
      },
      'count': <String, Object>{
        'type': 'integer',
        'description': '骰子颗数（1–6）或随机整数个数（1–100）。',
      },
      'sides': <String, Object>{
        'type': 'integer',
        'enum': <int>[4, 6, 8, 10, 12, 20],
        'description': '骰子面数；默认 6。',
      },
      'minimum': <String, Object>{
        'type': 'integer',
        'description': 'random_number 最小值，包含端点。',
      },
      'maximum': <String, Object>{
        'type': 'integer',
        'description': 'random_number 最大值，包含端点。',
      },
      'allowDuplicates': <String, Object>{
        'type': 'boolean',
        'description': 'random_number 是否允许重复；默认 true。',
      },
    },
    'required': <String>['action'],
  };

  @override
  String get actionQuestion => '要查农历、算亲戚称呼、随机选择，还是生成随机结果？';

  @override
  Future<ToolResult> runAction(
    String action,
    Map<String, Object> args,
    ToolContext ctx,
  ) async {
    switch (action) {
      case 'lunar':
        return _lunar(args, ctx);
      case 'kinship':
        return _kinship(args);
      case 'random_pick':
        return _randomPick(args, ctx);
      case 'coin_dice':
        return _coinDice(args);
      case 'random_number':
        return _randomNumber(args);
      default:
        return unsupportedAction(action, _actions);
    }
  }

  ToolResult _lunar(Map<String, Object> args, ToolContext ctx) {
    final outcome = const L1LunarService().lunar(
      date: asString(args['date']),
      todayIso: ctx.todayIso(),
    );
    if (outcome.status == KitComputeStatus.needsInput) {
      return needsInput(
        '还差一个日期',
        outcome.field ?? 'date',
        outcome.question ?? '要查哪一天？写成 YYYY-MM-DD 就行。',
      );
    }
    if (outcome.status == KitComputeStatus.failed) {
      return failed('这个日期的农历算不了', outcome.error ?? '算不了。');
    }
    final data = outcome.data!;
    final term = data.termToday.isNotEmpty
        ? '今日节气 · ${data.termToday}'
        : (data.termPrev.isEmpty
              ? '所在节气 · 跨年（还没到本年第一个节气）'
              : '所在节气 · ${data.termPrev}（已过 ${data.termPrevDays} 天）');
    final nextTerm = data.termNext.isEmpty
        ? '下一个节气在明年（本年节气已到冬至）'
        : '下一个节气 · ${data.termNext}（${data.termNextDays} 天后）';
    final ganzhi = <String>[
      '年 ${data.ganzhiYear}',
      '月 ${data.ganzhiMonth}',
      '日 ${data.ganzhiDay}',
    ].join(' · ');
    final copyText = <String>[
      '公历 ${data.iso}',
      '农历 ${data.lunarText}（${data.lunarYear} 年${data.isLeapMonth ? ' · 闰月' : ''}）',
      '干支 $ganzhi',
      '生肖 ${data.zodiac}',
      '节气 $term',
      '下一个节气 $nextTerm',
      '星座 ${data.constellation}',
    ].join('\n');
    return fieldsResult(
      '${data.iso} 的农历',
      <CardField>[
        field('公历', data.iso),
        field('农历', '${data.lunarText}（${data.lunarYear} 年）'),
        field('干支', ganzhi),
        field('生肖', data.zodiac),
        field('节气', term),
        field('下一个节气', nextTerm),
        field('星座', data.constellation),
      ],
      copyText: copyText,
      note: outcome.note,
    );
  }

  ToolResult _kinship(Map<String, Object> args) {
    final raw = args['chain'];
    final steps = <String>[];
    if (raw is List) {
      for (final item in raw) {
        final text = asString(item);
        if (text != null && text.trim().isNotEmpty) steps.add(text.trim());
      }
    } else {
      final text = asString(raw);
      if (text != null && text.trim().isNotEmpty) {
        steps.addAll(text.split(',').map((String item) => item.trim()));
      }
    }
    if (steps.isEmpty) {
      return needsInput('还差一层关系', 'chain', '要算哪一层关系？一层一层往外说，比如「爸爸的哥哥」。');
    }
    final outcome = const L1KinshipService().kinship(
      chain: steps,
      mySex: _mySexOf(asString(args['mySex'])),
    );
    if (outcome.status == KitComputeStatus.needsInput) {
      return needsInput(
        '还差一点信息',
        outcome.field ?? 'chain',
        outcome.question ?? '要算哪一层关系？',
      );
    }
    if (outcome.status == KitComputeStatus.failed) {
      return failed('这个关系算不了', outcome.error ?? '算不了。');
    }
    final data = outcome.data!;
    final copyText = <String>[
      '${data.callLabel}：${data.call}',
      '${data.reverseLabel}：${data.reverseCall}',
      '关系链：${data.chainText}',
    ].join('\n');
    return fieldsResult(
      '称呼算好了',
      <CardField>[
        field(data.callLabel, data.call),
        field(data.reverseLabel, data.reverseCall),
        field('关系链', data.chainText),
      ],
      copyText: copyText,
      note: outcome.note,
    );
  }

  ToolResult _randomPick(Map<String, Object> args, ToolContext ctx) {
    final raw = args['options'];
    final options = <String>[];
    if (raw is List) {
      for (final item in raw) {
        final text = asString(item);
        if (text != null && text.isNotEmpty) options.add(text);
      }
    }
    if (options.isEmpty) {
      return needsInput('还差候选选项', 'options', '要在哪几个选项里挑？');
    }
    return outcomeResult(
      ctx.requireServices().kit.randomPick(
        options: options,
        seed: asInt(args['seed']),
      ),
      failureSummary: '这组选不了',
    );
  }

  ToolResult _coinDice(Map<String, Object> args) {
    final mode = (asString(args['mode']) ?? 'coin').trim().toLowerCase();
    try {
      if (mode == 'coin') {
        return okResult(tossCoin() ? '正面' : '反面', note: '使用系统安全随机源抛一次。');
      }
      if (mode == 'dice') {
        final count = _intOrDefault(args, 'count', 1);
        final sides = _intOrDefault(args, 'sides', 6);
        final dice = rollDice(count: count, sides: sides);
        final sum = dice.fold<int>(0, (total, value) => total + value);
        return okResult(
          '每颗点数：${dice.join('、')}\n总和：$sum',
          note: '使用系统安全随机源掷 $count 颗 $sides 面骰子。',
        );
      }
      return failed('随机玩法不认识', 'mode 只能是 coin 或 dice。');
    } on FormatException catch (error) {
      return failed('这个随机结果生成不了', error.message);
    }
  }

  ToolResult _randomNumber(Map<String, Object> args) {
    final minimum = asInt(args['minimum']);
    final maximum = asInt(args['maximum']);
    final count = asInt(args['count']);
    if (minimum == null || maximum == null || count == null) {
      return needsInput(
        '还差随机范围或个数',
        minimum == null ? 'minimum' : (maximum == null ? 'maximum' : 'count'),
        '最小值、最大值和生成个数分别是多少？',
      );
    }
    try {
      final values = generateRandomNumbers(
        minimum: minimum,
        maximum: maximum,
        count: count,
        allowDuplicates: asBool(args['allowDuplicates']) ?? true,
      );
      return okResult(values.join('、'), note: '包含区间两端；使用系统安全随机源生成。');
    } on FormatException catch (error) {
      return failed('这组随机数生成不了', error.message);
    }
  }

  /// 入参性别 → L1 口径（1 男 / 0 女 / -1 不限）。
  static int _mySexOf(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'male':
        return 1;
      case 'female':
        return 0;
      default:
        return -1;
    }
  }
}
