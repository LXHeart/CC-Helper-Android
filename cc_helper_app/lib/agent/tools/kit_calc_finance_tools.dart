part of 'kit_tools.dart';

/// `kit.calc` —— 基础计算、换算、日期 / 时间与中文数字。
class KitCalcTool extends _KitActionTool {
  /// 构造工具。
  const KitCalcTool()
    : super(
        id: 'kit.calc',
        description:
            '本地计算：单位换算、日期间隔、BMI、科学计算、时间计算、数字转中文。'
            '先选 action；换算表不含汇率，日期用 YYYY-MM-DD，时刻用 HH:mm。'
            '所有计算都在设备本地完成。',
        jsonSchema: _schema,
      );

  static const List<String> _actions = <String>[
    'convert',
    'date_diff',
    'bmi',
    'scientific',
    'time_calc',
    'chinese_number',
  ];

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'action': <String, Object>{
        'type': 'string',
        'enum': _actions,
        'description':
            'convert 单位换算；date_diff 日期间隔；bmi；scientific 科学计算；'
            'time_calc 时长或时刻计算；chinese_number 数字转中文。',
      },
      'from': <String, Object>{
        'type': 'string',
        'description': '换算源单位，或 date_diff 起始日期 YYYY-MM-DD。',
      },
      'to': <String, Object>{
        'type': 'string',
        'description': '换算目标单位，或 date_diff 结束日期 YYYY-MM-DD。',
      },
      'value': <String, Object>{
        'type': 'number',
        'description': 'convert 的待换算数值。',
      },
      'weightKg': <String, Object>{
        'type': 'number',
        'description': 'BMI 用的体重（公斤）；不传则读体重记录。',
      },
      'heightCm': <String, Object>{
        'type': 'number',
        'description': 'BMI 用的身高（厘米）；不传则读体重设置。',
      },
      'expression': <String, Object>{
        'type': 'string',
        'description': '科学计算表达式，例如 sin(30) + 2^3。',
      },
      'degrees': <String, Object>{
        'type': 'boolean',
        'description': '科学计算是否用角度制；默认 true，false 为弧度制。',
      },
      'mode': <String, Object>{
        'type': 'string',
        'enum': <String>['duration', 'clock'],
        'description': 'time_calc：duration 时长加减，clock 时刻推算。',
      },
      'subtract': <String, Object>{
        'type': 'boolean',
        'description': 'time_calc 是否做减法；默认 false。',
      },
      'firstHours': <String, Object>{
        'type': 'integer',
        'description': 'duration 第一段小时数。',
      },
      'firstMinutes': <String, Object>{
        'type': 'integer',
        'description': 'duration 第一段分钟数。',
      },
      'firstSeconds': <String, Object>{
        'type': 'integer',
        'description': 'duration 第一段秒数。',
      },
      'secondHours': <String, Object>{
        'type': 'integer',
        'description': 'duration 第二段小时数。',
      },
      'secondMinutes': <String, Object>{
        'type': 'integer',
        'description': 'duration 第二段分钟数。',
      },
      'secondSeconds': <String, Object>{
        'type': 'integer',
        'description': 'duration 第二段秒数。',
      },
      'start': <String, Object>{
        'type': 'string',
        'description': 'clock 起始时刻 HH:mm。',
      },
      'hours': <String, Object>{
        'type': 'integer',
        'description': 'clock 增减的小时数；默认 0。',
      },
      'minutes': <String, Object>{
        'type': 'integer',
        'description': 'clock 增减的分钟数；默认 0。',
      },
      'number': <String, Object>{
        'type': 'string',
        'description': 'chinese_number 要转换的十进制数字字符串。',
      },
      'financial': <String, Object>{
        'type': 'boolean',
        'description': 'chinese_number 是否转人民币财务大写；默认 true。',
      },
    },
    'required': <String>['action'],
  };

  @override
  String get actionQuestion => '要换算单位、算日期 / BMI、科学计算、算时间，还是转中文数字？';

  @override
  Future<ToolResult> runAction(
    String action,
    Map<String, Object> args,
    ToolContext ctx,
  ) async {
    switch (action) {
      case 'convert':
        return _convert(args, ctx);
      case 'date_diff':
        return _dateDiff(args, ctx);
      case 'bmi':
        return _bmi(args, ctx);
      case 'scientific':
        return _scientific(args);
      case 'time_calc':
        return _timeCalc(args);
      case 'chinese_number':
        return _chineseNumber(args);
      default:
        return unsupportedAction(action, _actions);
    }
  }

  ToolResult _convert(Map<String, Object> args, ToolContext ctx) {
    final from = (asString(args['from']) ?? '').trim();
    final to = (asString(args['to']) ?? '').trim();
    final value = asDouble(args['value']);
    if (from.isEmpty || to.isEmpty || value == null) {
      return needsInput(
        '还差一点换算信息',
        from.isEmpty ? 'from' : (to.isEmpty ? 'to' : 'value'),
        '要从哪个单位换成哪个单位、数值是多少？',
      );
    }
    return outcomeResult(
      ctx.requireServices().kit.convert(from: from, to: to, value: value),
      failureSummary: '这个换算算不了',
    );
  }

  ToolResult _dateDiff(Map<String, Object> args, ToolContext ctx) {
    final from = (asString(args['from']) ?? '').trim();
    final to = (asString(args['to']) ?? '').trim();
    if (from.isEmpty || to.isEmpty) {
      return needsInput(
        '还差一个日期',
        from.isEmpty ? 'from' : 'to',
        '要算哪两个日期？写成 YYYY-MM-DD 就行。',
      );
    }
    return outcomeResult(
      ctx.requireServices().kit.dateDiff(from: from, to: to),
      failureSummary: '这个日期算不了',
    );
  }

  Future<ToolResult> _bmi(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    var weightKg = asDouble(args['weightKg']);
    if (weightKg == null) {
      final latest = await services.weight.latest();
      if (latest != null) weightKg = latest.grams / 1000;
    }
    if (weightKg == null) {
      return needsInput('还差一个体重数值', 'weightKg', '按多少公斤算？');
    }
    var heightCm = asDouble(args['heightCm']);
    heightCm ??= (await services.weight.profile()).heightCm;
    if (heightCm == null) {
      return failed(
        '还没设身高，算不了 BMI',
        '体重模块里还没设身高，所以算不出 BMI。到「设置 · 瘦了么」填上身高就能算，'
            '这里不先给一个占位数字。',
      );
    }
    return outcomeResult(
      services.kit.bmi(weightKg: weightKg, heightCm: heightCm),
      failureSummary: '这个 BMI 算不了',
    );
  }

  ToolResult _scientific(Map<String, Object> args) {
    final expression = (asString(args['expression']) ?? '').trim();
    if (expression.isEmpty) {
      return needsInput('还差一个算式', 'expression', '要把哪个式子算出来？例如 sin(30) + 2^3。');
    }
    final degrees = asBool(args['degrees']) ?? true;
    try {
      final value = formatToolNumber(
        evaluateScientific(expression, degrees: degrees),
      );
      return okResult(value, note: '按${degrees ? '角度制' : '弧度制'}在本地计算。');
    } on FormatException catch (error) {
      return failed('这个算式算不了', error.message);
    }
  }

  ToolResult _timeCalc(Map<String, Object> args) {
    final mode = (asString(args['mode']) ?? 'duration').trim().toLowerCase();
    final subtract = asBool(args['subtract']) ?? false;
    try {
      if (mode == 'duration') {
        final first = durationSeconds(
          _intOrDefault(args, 'firstHours', 0),
          _intOrDefault(args, 'firstMinutes', 0),
          _intOrDefault(args, 'firstSeconds', 0),
        );
        final second = durationSeconds(
          _intOrDefault(args, 'secondHours', 0),
          _intOrDefault(args, 'secondMinutes', 0),
          _intOrDefault(args, 'secondSeconds', 0),
        );
        final value = formatDuration(
          calculateDuration(first, second, subtract: subtract),
        );
        return okResult(value, note: subtract ? '第一段时长减第二段时长。' : '两段时长相加。');
      }
      if (mode == 'clock') {
        final start = (asString(args['start']) ?? '').trim();
        if (start.isEmpty) {
          return needsInput('还差一个起始时刻', 'start', '从几点开始算？请写成 HH:mm。');
        }
        final delta = durationSeconds(
          _intOrDefault(args, 'hours', 0),
          _intOrDefault(args, 'minutes', 0),
          0,
        );
        final result = shiftClock(start, (delta ~/ 60) * (subtract ? -1 : 1));
        final day = result.dayOffset > 0
            ? '+${result.dayOffset}'
            : '${result.dayOffset}';
        return okResult(
          '目标时刻：${result.time}\n跨天天数：$day 天',
          note: '按 ${subtract ? '向前' : '向后'}推算 ${delta ~/ 60} 分钟。',
        );
      }
      return failed('时间计算模式不认识', 'mode 只能是 duration（时长加减）或 clock（时刻推算）。');
    } on FormatException catch (error) {
      return failed('这个时间算不了', error.message);
    }
  }

  ToolResult _chineseNumber(Map<String, Object> args) {
    final number = _textArg(args, 'number')?.trim() ?? '';
    if (number.isEmpty) {
      return needsInput('还差一个数字', 'number', '要把哪个数字转成中文？');
    }
    final financial = asBool(args['financial']) ?? true;
    try {
      return okResult(
        numberToChinese(number, financial: financial),
        note: financial ? '按人民币财务大写转换。' : '按普通中文数字转换。',
      );
    } on FormatException catch (error) {
      return failed('这个数字转不了', error.message);
    }
  }
}

/// `kit.finance` —— 房贷、定投与个税估算。
class KitFinanceTool extends _KitActionTool {
  /// 构造工具。
  const KitFinanceTool()
    : super(
        id: 'kit.finance',
        description:
            '纯公式金融计算：mortgage 房贷、investment 复利定投、income_tax 个税估算。'
            '金额单位为元，利率填百分数本身（例如 4.9 表示 4.9%）。'
            '结果为估算，不含费率、税费或提前还款。',
        jsonSchema: _schema,
      );

  static const List<String> _actions = <String>[
    'mortgage',
    'investment',
    'income_tax',
  ];

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'action': <String, Object>{
        'type': 'string',
        'enum': _actions,
        'description': 'mortgage 房贷；investment 复利定投；income_tax 综合所得年度估算。',
      },
      'principal': <String, Object>{
        'type': 'number',
        'description': '房贷贷款金额（元）。',
      },
      'years': <String, Object>{'type': 'number', 'description': '年限（年）。'},
      'rate': <String, Object>{
        'type': 'number',
        'description': '年利率或年化收益率（百分数）。',
      },
      'monthly': <String, Object>{
        'type': 'number',
        'description': '定投每月投入（元）。',
      },
      'method': <String, Object>{
        'type': 'string',
        'enum': <String>['equal_payment', 'equal_principal'],
        'description': '房贷还款方式；默认等额本息。',
      },
      'monthlySalary': <String, Object>{
        'type': 'number',
        'description': '个税估算：税前月薪（元）。',
      },
      'monthlyInsurance': <String, Object>{
        'type': 'number',
        'description': '个税估算：每月五险一金个人缴纳（元）。',
      },
      'monthlyDeduction': <String, Object>{
        'type': 'number',
        'description': '个税估算：每月专项附加扣除（元）。',
      },
      'annualBonus': <String, Object>{
        'type': 'number',
        'description': '个税估算：全年一次性奖金（元），并入综合所得。',
      },
    },
    'required': <String>['action'],
  };

  @override
  String get actionQuestion => '要算房贷、复利定投，还是个税？';

  @override
  String normalizedAction(Map<String, Object> args) {
    final action = super.normalizedAction(args);
    if (action.isNotEmpty) return action;
    final legacyType = (asString(args['type']) ?? '').trim().toLowerCase();
    return switch (legacyType) {
      'compound' || 'invest' => 'investment',
      'mortgage' => 'mortgage',
      _ => '',
    };
  }

  @override
  Future<ToolResult> runAction(
    String action,
    Map<String, Object> args,
    ToolContext ctx,
  ) async {
    switch (action) {
      case 'mortgage':
        return _mortgage(args, ctx);
      case 'investment':
        return _investment(args, ctx);
      case 'income_tax':
        return _incomeTax(args);
      default:
        return unsupportedAction(action, _actions);
    }
  }

  ToolResult _mortgage(Map<String, Object> args, ToolContext ctx) {
    final principal = asDouble(args['principal']);
    final years = asDouble(args['years']);
    final rate = asDouble(args['rate']);
    if (principal == null || years == null || rate == null) {
      return needsInput(
        '还差房贷信息',
        principal == null ? 'principal' : (years == null ? 'years' : 'rate'),
        '贷款金额、年限和年利率分别是多少？',
      );
    }
    return outcomeResult(
      ctx.requireServices().kit.finance(<String, Object>{
        ...args,
        'type': 'mortgage',
        'principal': principal,
        'years': years,
        'rate': rate,
      }),
      failureSummary: '这个房贷算不了',
    );
  }

  ToolResult _investment(Map<String, Object> args, ToolContext ctx) {
    final monthly = asDouble(args['monthly']);
    final years = asDouble(args['years']);
    final rate = asDouble(args['rate']);
    if (monthly == null || years == null || rate == null) {
      return needsInput(
        '还差定投信息',
        monthly == null ? 'monthly' : (years == null ? 'years' : 'rate'),
        '每月投入、年限和年化收益率分别是多少？',
      );
    }
    return outcomeResult(
      ctx.requireServices().kit.finance(<String, Object>{
        ...args,
        'type': 'compound',
        'monthly': monthly,
        'years': years,
        'rate': rate,
      }),
      failureSummary: '这个定投算不了',
    );
  }

  ToolResult _incomeTax(Map<String, Object> args) {
    final salary = asDouble(args['monthlySalary']);
    if (salary == null) {
      return needsInput('还差税前月薪', 'monthlySalary', '税前月薪是多少？');
    }
    try {
      final tax = estimateIncomeTax(
        monthlySalary: salary,
        monthlyInsurance: _numberOrDefault(args, 'monthlyInsurance', 0),
        monthlyDeduction: _numberOrDefault(args, 'monthlyDeduction', 0),
        annualBonus: _numberOrDefault(args, 'annualBonus', 0),
      );
      final copyText = <String>[
        '全年应纳税所得额：${tax.taxableIncome.toStringAsFixed(2)} 元',
        '适用税率：${(tax.rate * 100).toStringAsFixed(0)}%',
        '全年个税：${tax.annualTax.toStringAsFixed(2)} 元',
        '月均税后实发：${tax.monthlyTakeHome.toStringAsFixed(2)} 元',
      ].join('\n');
      return fieldsResult(
        '个税估算结果',
        <CardField>[
          field('全年应纳税所得额', '${tax.taxableIncome.toStringAsFixed(2)} 元'),
          field('适用税率', '${(tax.rate * 100).toStringAsFixed(0)}%'),
          field('全年个税', '${tax.annualTax.toStringAsFixed(2)} 元'),
          field('月均税后实发', '${tax.monthlyTakeHome.toStringAsFixed(2)} 元'),
        ],
        copyText: copyText,
        note:
            '按月度 5000 元基本减除费用估算；年终奖并入全年综合所得，'
            '不计算单独计税、劳务报酬或其他减免。',
      );
    } on FormatException catch (error) {
      return failed('这几个数算不了', error.message);
    }
  }
}
