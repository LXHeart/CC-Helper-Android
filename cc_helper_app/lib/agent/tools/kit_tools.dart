// ============================================================================
// agent/tools/kit_tools.dart —— kit 纯计算工具族（agent-tools §7）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §7（kit.convert / datediff / bmi / random_pick
//       / finance / kinship / lunar / text；**八族纯计算全部纳入首期**）
//       + §9（TOOL-AC-19：换算表不含汇率 → 如实说明，不编造数值）
//       + §9（TOOL-AC-20：表外 / 不存在日期 → 如实报不支持，不猜）
//
// 【范围声明】
//   · 首期注册**八族**纯计算工具；图像四族 + 二维码**不纳入首期**
//     （AD-009 定格）；
//   · 计算全部**本地、零出网**，输入输出皆文本；结果卡**可复制**。
// ============================================================================

import '../card_helpers.dart';
import '../json_utils.dart';
import '../l1_kit_service.dart';
import '../tool_registry.dart';

/// kit 工具族。
class KitTools {
  /// 构造工具族（无状态）。
  const KitTools();

  /// 全部 kit 工具（八族）。
  List<ToolSpec> specs() => const <ToolSpec>[
    KitConvertTool(),
    KitDateDiffTool(),
    KitBmiTool(),
    KitRandomPickTool(),
    KitFinanceTool(),
    KitTextTool(),
    KitLunarTool(),
    KitKinshipTool(),
  ];
}

/// kit 工具基类（结果卡统一为 kit 种类 + 复制动作）。
abstract class _KitTool extends ToolSpec {
  /// 构造工具。
  const _KitTool({
    required super.id,
    required super.description,
    required super.jsonSchema,
  }) : super(module: CardModule.kit);

  /// 成功卡（kit 计算卡：结果文本 + 复制动作）。
  CardPayload successCard(String summary, String value, {String? note}) {
    return CardPayload(
      kind: CardKind.kit,
      module: CardModule.kit,
      summary: summary,
      statusLabel: statusLabelFor(ToolStatus.ok),
      status: ToolStatus.ok,
      fields: <CardField>[field('结果', value)],
      actions: <CardAction>[copyAction(value)],
      disclosures: <CardDisclosure>[
        if (note != null && note.isNotEmpty)
          CardDisclosure(text: note, tone: 'hint'),
      ],
    );
  }

  /// 成功卡（**多字段**；复制动作复制 [copyText] 整段）。
  CardPayload successFieldsCard(
    String summary,
    List<CardField> fields, {
    required String copyText,
    String? note,
  }) {
    return CardPayload(
      kind: CardKind.kit,
      module: CardModule.kit,
      summary: summary,
      statusLabel: statusLabelFor(ToolStatus.ok),
      status: ToolStatus.ok,
      fields: fields,
      actions: <CardAction>[copyAction(copyText)],
      disclosures: <CardDisclosure>[
        if (note != null && note.isNotEmpty)
          CardDisclosure(text: note, tone: 'hint'),
      ],
    );
  }

  /// 失败卡。
  CardPayload failCard(String summary, String reason) => failureCard(
    module: CardModule.kit,
    summary: summary,
    reason: reason,
    kind: CardKind.kit,
  );

  /// 「还差一点信息」卡（歧义阶梯第 2 级：追问一次）。
  CardPayload needsInputCard(String summary) => CardPayload(
    kind: CardKind.kit,
    module: CardModule.kit,
    summary: summary,
    statusLabel: statusLabelFor(ToolStatus.needsInput),
    status: ToolStatus.needsInput,
  );
}

/// `kit.convert` —— 单位换算（TOOL-AC-19）。
class KitConvertTool extends _KitTool {
  /// 构造工具。
  const KitConvertTool()
    : super(
        id: 'kit.convert',
        description:
            '单位换算（长度 / 重量 / 面积 / 体积 / 温度 / 存储 / 时间）。'
            '换算表里**没有汇率**，涉及货币的换算要如实说明算不了。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'from': <String, Object>{
        'type': 'string',
        'description': '源单位（如 m、kg、c）。',
      },
      'to': <String, Object>{'type': 'string', 'description': '目标单位。'},
      'value': <String, Object>{'type': 'number', 'description': '数值。'},
    },
    'required': <String>['from', 'to', 'value'],
  };

  @override
  List<String> get askableFields => <String>['from', 'to', 'value'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final from = asString(args['from']) ?? '';
    final to = asString(args['to']) ?? '';
    final value = asDouble(args['value']);
    if (from.isEmpty || to.isEmpty || value == null) {
      return ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.kit,
          module: CardModule.kit,
          summary: '还差一点信息',
          statusLabel: statusLabelFor(ToolStatus.needsInput),
          status: ToolStatus.needsInput,
        ),
        followUp: const MissingFieldFollowUp(
          field: 'from',
          question: '要从哪个单位换成哪个单位、数值是多少？',
        ),
      );
    }
    final outcome = services.kit.convert(from: from, to: to, value: value);
    if (!outcome.ok) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failCard('这个换算算不了', outcome.error ?? '换不了。'),
      );
    }
    return ToolResult(
      status: ToolStatus.ok,
      card: successCard(outcome.value, outcome.value, note: outcome.note),
      data: <String, Object>{'module': 'kit', 'result': outcome.value},
    );
  }
}

/// `kit.datediff` —— 日期间隔。
class KitDateDiffTool extends _KitTool {
  /// 构造工具。
  const KitDateDiffTool()
    : super(
        id: 'kit.datediff',
        description: '算两个日期之间相隔多少天（自然日口径）。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'from': <String, Object>{
        'type': 'string',
        'description': '起始日期 YYYY-MM-DD。',
      },
      'to': <String, Object>{
        'type': 'string',
        'description': '结束日期 YYYY-MM-DD。',
      },
    },
    'required': <String>['from', 'to'],
  };

  @override
  List<String> get askableFields => <String>['from', 'to'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final from = asString(args['from']) ?? '';
    final to = asString(args['to']) ?? '';
    if (from.isEmpty || to.isEmpty) {
      return ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.kit,
          module: CardModule.kit,
          summary: '还差一个日期',
          statusLabel: statusLabelFor(ToolStatus.needsInput),
          status: ToolStatus.needsInput,
        ),
        followUp: const MissingFieldFollowUp(
          field: 'date',
          question: '要算哪两个日期？写成 YYYY-MM-DD 就行。',
        ),
      );
    }
    final outcome = services.kit.dateDiff(from: from, to: to);
    if (!outcome.ok) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failCard('这个日期算不了', outcome.error ?? '算不了。'),
      );
    }
    return ToolResult(
      status: ToolStatus.ok,
      card: successCard(outcome.value, outcome.value, note: outcome.note),
      data: <String, Object>{'module': 'kit', 'result': outcome.value},
    );
  }
}

/// `kit.bmi` —— BMI 计算（TOOL-AC-17/18）。
class KitBmiTool extends _KitTool {
  /// 构造工具。
  const KitBmiTool()
    : super(
        id: 'kit.bmi',
        description:
            '算 BMI。需要体重（公斤）和身高（厘米）；没给身高就先看体重模块'
            '里设过没有，没设就说还没设、给出设置路径，不给占位数值。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'weightKg': <String, Object>{'type': 'number', 'description': '体重（公斤）。'},
      'heightCm': <String, Object>{'type': 'number', 'description': '身高（厘米）。'},
    },
  };

  @override
  List<String> get askableFields => <String>['weightKg', 'heightCm'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    var weightKg = asDouble(args['weightKg']);
    if (weightKg == null) {
      final latest = await services.weight.latest();
      if (latest != null) weightKg = latest.grams / 1000;
    }
    if (weightKg == null) {
      return ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.kit,
          module: CardModule.kit,
          summary: '还差一个体重数值',
          statusLabel: statusLabelFor(ToolStatus.needsInput),
          status: ToolStatus.needsInput,
        ),
        followUp: const MissingFieldFollowUp(
          field: 'weightKg',
          question: '按多少公斤算？',
        ),
      );
    }
    var heightCm = asDouble(args['heightCm']);
    if (heightCm == null) {
      final profile = await services.weight.profile();
      heightCm = profile.heightCm;
    }
    if (heightCm == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failCard(
          '还没设身高，算不了 BMI',
          '体重模块里还没设身高，所以算不出 BMI。到「设置 · 瘦了么」填上身高就能算，'
              '这里不先给一个占位数字。',
        ),
      );
    }
    final outcome = services.kit.bmi(weightKg: weightKg, heightCm: heightCm);
    if (!outcome.ok) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failCard('这个 BMI 算不了', outcome.error ?? '算不了。'),
      );
    }
    return ToolResult(
      status: ToolStatus.ok,
      card: successCard(outcome.value, outcome.value, note: outcome.note),
      data: <String, Object>{'module': 'kit', 'result': outcome.value},
    );
  }
}

/// `kit.random_pick` —— 选择困难助手。
class KitRandomPickTool extends _KitTool {
  /// 构造工具。
  const KitRandomPickTool()
    : super(
        id: 'kit.random_pick',
        description: '从几个选项里随机挑一个（同种子可复现）。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'options': <String, Object>{
        'type': 'array',
        'items': <String, Object>{'type': 'string'},
        'description': '候选选项列表。',
      },
      'seed': <String, Object>{
        'type': 'integer',
        'description': '随机种子（同种子结果可复现）。',
      },
    },
    'required': <String>['options'],
  };

  @override
  List<String> get askableFields => <String>['options'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final raw = args['options'];
    final options = <String>[];
    if (raw is List) {
      for (final item in raw) {
        final text = asString(item);
        if (text != null && text.isNotEmpty) options.add(text);
      }
    }
    if (options.isEmpty) {
      return ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.kit,
          module: CardModule.kit,
          summary: '还差候选选项',
          statusLabel: statusLabelFor(ToolStatus.needsInput),
          status: ToolStatus.needsInput,
        ),
        followUp: const MissingFieldFollowUp(
          field: 'options',
          question: '要在哪几个选项里挑？',
        ),
      );
    }
    final outcome = services.kit.randomPick(
      options: options,
      seed: asInt(args['seed']),
    );
    if (!outcome.ok) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failCard('这组选不了', outcome.error ?? '选不了。'),
      );
    }
    return ToolResult(
      status: ToolStatus.ok,
      card: successCard(outcome.value, outcome.value, note: outcome.note),
      data: <String, Object>{'module': 'kit', 'result': outcome.value},
    );
  }
}

/// `kit.finance` —— 房贷 / 复利定投计算。
class KitFinanceTool extends _KitTool {
  /// 构造工具。
  const KitFinanceTool()
    : super(
        id: 'kit.finance',
        description: '房贷（等额本息 / 等额本金）或复利定投的纯公式计算。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'type': <String, Object>{
        'type': 'string',
        'enum': <String>['mortgage', 'compound'],
        'description': 'mortgage 房贷 / compound 复利定投。',
      },
      'principal': <String, Object>{
        'type': 'number',
        'description': '贷款金额（元）。',
      },
      'years': <String, Object>{'type': 'number', 'description': '年限（年）。'},
      'rate': <String, Object>{
        'type': 'number',
        'description': '年利率 / 年化收益率（%）。',
      },
      'monthly': <String, Object>{
        'type': 'number',
        'description': '每月投入（元，定投用）。',
      },
      'method': <String, Object>{
        'type': 'string',
        'enum': <String>['equal_payment', 'equal_principal'],
        'description': '还款方式（房贷用）。',
      },
    },
  };

  @override
  List<String> get askableFields => <String>['principal', 'years', 'rate'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final outcome = services.kit.finance(args);
    if (!outcome.ok) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failCard('这几个数算不了', outcome.error ?? '算不了。'),
      );
    }
    return ToolResult(
      status: ToolStatus.ok,
      card: successCard(outcome.value, outcome.value, note: outcome.note),
      data: <String, Object>{'module': 'kit', 'result': outcome.value},
    );
  }
}

/// `kit.text` —— 开发者文本族。
class KitTextTool extends _KitTool {
  /// 构造工具。
  const KitTextTool()
    : super(
        id: 'kit.text',
        description:
            '开发者文本工具：Base64 / URL 编解码、时间戳、进制转换、'
            '哈希、UUID、JSON 格式化。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'action': <String, Object>{
        'type': 'string',
        'enum': <String>[
          'base64_encode',
          'base64_decode',
          'url_encode',
          'url_decode',
          'timestamp',
          'radix',
          'hash',
          'uuid',
          'json_format',
        ],
        'description': '要做哪一种文本操作。',
      },
      'value': <String, Object>{'type': 'string', 'description': '要处理的文本。'},
      'direction': <String, Object>{
        'type': 'string',
        'enum': <String>['to_unix', 'to_date'],
        'description': '时间戳方向。',
      },
      'fromBase': <String, Object>{'type': 'integer', 'description': '源进制。'},
      'toBase': <String, Object>{'type': 'integer', 'description': '目标进制。'},
    },
    'required': <String>['action'],
  };

  @override
  List<String> get askableFields => <String>['action', 'value'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final outcome = services.kit.text(args);
    if (!outcome.ok) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failCard('这段处理不了', outcome.error ?? '处理不了。'),
      );
    }
    return ToolResult(
      status: ToolStatus.ok,
      card: successCard(outcome.value, outcome.value, note: outcome.note),
      data: <String, Object>{'module': 'kit', 'result': outcome.value},
    );
  }
}

/// `kit.lunar` —— 农历 / 干支 / 生肖 / 节气 / 星座（TOOL-AC-20）。
class KitLunarTool extends _KitTool {
  /// 构造工具。
  const KitLunarTool()
    : super(
        id: 'kit.lunar',
        description:
            '查农历：农历日期（闰月会标出来）、干支（年柱 / 月柱 / 日柱）、'
            '生肖、节气（当天是节气就标「今日节气」；否则给「所在节气（已过 N 天）」'
            '与「下一个节气（N 天后）」）与星座。'
            '日期写 YYYY-MM-DD，不写就按设备本地今天。'
            '数据表只覆盖 1900-01-31 ~ 2100-12-31，超范围或日期不存在会如实说算不了，'
            '不会猜一个近似值。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'date': <String, Object>{
        'type': 'string',
        'description': '公历日期 YYYY-MM-DD（缺省 = 设备本地今天）。',
      },
    },
  };

  @override
  List<String> get askableFields => <String>['date'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final outcome = const L1LunarService().lunar(
      date: asString(args['date']),
      todayIso: ctx.todayIso(),
    );
    if (outcome.status == KitComputeStatus.needsInput) {
      return ToolResult(
        status: ToolStatus.needsInput,
        card: needsInputCard('还差一个日期'),
        followUp: MissingFieldFollowUp(
          field: outcome.field ?? 'date',
          question: outcome.question ?? '要查哪一天？写成 YYYY-MM-DD 就行。',
        ),
      );
    }
    if (outcome.status == KitComputeStatus.failed) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failCard('这个日期的农历算不了', outcome.error ?? '算不了。'),
      );
    }
    final data = outcome.data!;
    // ⚠️ **节气口径（审查 P2 修正）**：
    //   · **当日是节气** → 「今日节气 X」；
    //   · **非节气日** → 「所在节气 X（已过 N 天）」（= 引擎的 `prevTerm*`，
    //     即当天之前最近的那个节气 = 当前所处的节气区间）；
    //   · **年初几天**（还没到本年第一个节气「小寒」）→ 引擎表内**没有**上一个
    //     节气 → 如实写「跨年」，**不写「表外没有节气」**（那句话会让人以为
    //     整个表都没节气）；
    //   · **年末几天**（本年已过「冬至」，下一个节气在明年）→ 「下一个节气在
    //     明年」，**同样不写「表外」**。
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
    return ToolResult(
      status: ToolStatus.ok,
      card: successFieldsCard(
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
      ),
      data: <String, Object>{'module': 'kit', 'result': copyText},
    );
  }
}

/// `kit.kinship` —— 亲戚关系计算（关系链 → 称呼 / 反查）。
class KitKinshipTool extends _KitTool {
  /// 构造工具。
  const KitKinshipTool()
    : super(
        id: 'kit.kinship',
        description:
            '算亲戚称呼：给一串关系（爸爸 / 妈妈 / 哥哥 / 弟弟 / 姐姐 / 妹妹 / '
            '兄弟 / 姐妹 / 丈夫 / 妻子 / 老公 / 老婆 / 儿子 / 女儿，也可以写 f、m、ob '
            '这类简写），给出「我该叫他什么」「他该叫我什么」和关系链。'
            '也可直接说常用称呼（父亲 / 母亲 / 祖父 / 祖母 / 姥爷 / 姥娘 / 姥姥 / '
            '伯伯 / 伯 / 姑妈 / 姑母 / 舅父 / 舅 / 姨母 / 小姨 / 姑丈 / 姨丈 / '
            '丈夫 / 妻子 / 侄 / 甥 / 堂兄弟 / 堂姐妹 / 表兄弟 / 表姐妹，共 25 个），'
            '系统会自己展开成关系链，不用先拆成一层层。'
            '最多 4 层，算不了的关系会如实说算不了，不会给空白。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'chain': <String, Object>{
        'type': 'array',
        'items': <String, Object>{'type': 'string'},
        'description':
            '关系链，从我往外一层层写（如 ["爸爸","哥哥"]）；'
            '空段会被忽略（["f",""] 按 ["f"] 算）。',
      },
      'mySex': <String, Object>{
        'type': 'string',
        'enum': <String>['male', 'female', 'any'],
        'description': '我的性别（male 男 / female 女 / any 不限，缺省不限）。',
      },
    },
    'required': <String>['chain'],
  };

  @override
  List<String> get askableFields => <String>['chain'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final raw = args['chain'];
    final steps = <String>[];
    // ⚠️ **空段忽略是有意的归一化**（**不改行为**）：链里的空串 / 纯空白段
    //   直接跳过（`["f",""]` 按 `["f"]` 算）→ 与 JS 的 `kinshipResolve` 串入参
    //   口径一致（`split(',').map(trim).filter(Boolean)`：空段被过滤）。
    //   → 这**不是**「不认识的关系词」：空段不报错，只有**非空且不认识**的词
    //   才如实失败。
    if (raw is List) {
      for (final item in raw) {
        final text = asString(item);
        if (text != null && text.trim().isNotEmpty) steps.add(text.trim());
      }
    } else {
      final text = asString(raw);
      if (text != null && text.trim().isNotEmpty) {
        steps.addAll(text.split(',').map((String s) => s.trim()));
      }
    }
    if (steps.isEmpty) {
      return ToolResult(
        status: ToolStatus.needsInput,
        card: needsInputCard('还差一层关系'),
        followUp: const MissingFieldFollowUp(
          field: 'chain',
          question: '要算哪一层关系？一层一层往外说，比如「爸爸的哥哥」。',
        ),
      );
    }
    final outcome = const L1KinshipService().kinship(
      chain: steps,
      mySex: _mySexOf(asString(args['mySex'])),
    );
    if (outcome.status == KitComputeStatus.needsInput) {
      return ToolResult(
        status: ToolStatus.needsInput,
        card: needsInputCard('还差一点信息'),
        followUp: MissingFieldFollowUp(
          field: outcome.field ?? 'chain',
          question: outcome.question ?? '要算哪一层关系？',
        ),
      );
    }
    if (outcome.status == KitComputeStatus.failed) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failCard('这个关系算不了', outcome.error ?? '算不了。'),
      );
    }
    final data = outcome.data!;
    final copyText = <String>[
      '${data.callLabel}：${data.call}',
      '${data.reverseLabel}：${data.reverseCall}',
      '关系链：${data.chainText}',
    ].join('\n');
    return ToolResult(
      status: ToolStatus.ok,
      card: successFieldsCard(
        '称呼算好了',
        <CardField>[
          field(data.callLabel, data.call),
          field(data.reverseLabel, data.reverseCall),
          field('关系链', data.chainText),
        ],
        copyText: copyText,
        note: outcome.note,
      ),
      data: <String, Object>{'module': 'kit', 'result': copyText},
    );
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
