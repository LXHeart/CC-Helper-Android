// ============================================================================
// agent/tools/kit_tools.dart —— kit 纯计算工具族（agent-tools §7）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §7（kit.convert / datediff / bmi / random_pick
//       / finance / text；**kinship 与 lunar 已裁定后移，不注册**）
//       + §9（TOOL-AC-19：换算表不含汇率 → 如实说明，不编造数值）
//
// 【范围声明】
//   · 首期注册**六族**纯计算工具；`kit.kinship` / `kit.lunar` **不注册**
//     （development-plan.md §6.3 裁量项 3：已裁定后移）；
//   · 图像四族 + 二维码**不纳入首期**（AD-009 定格）；
//   · 计算全部**本地、零出网**，输入输出皆文本；结果卡**可复制**。
// ============================================================================

import '../card_helpers.dart';
import '../json_utils.dart';
import '../tool_registry.dart';

/// kit 工具族。
class KitTools {
  /// 构造工具族（无状态）。
  const KitTools();

  /// 全部 kit 工具（六族；**不含 kinship / lunar**）。
  List<ToolSpec> specs() => const <ToolSpec>[
        KitConvertTool(),
        KitDateDiffTool(),
        KitBmiTool(),
        KitRandomPickTool(),
        KitFinanceTool(),
        KitTextTool(),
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

  /// 失败卡。
  CardPayload failCard(String summary, String reason) => failureCard(
        module: CardModule.kit,
        summary: summary,
        reason: reason,
        kind: CardKind.kit,
      );
}

/// `kit.convert` —— 单位换算（TOOL-AC-19）。
class KitConvertTool extends _KitTool {
  /// 构造工具。
  const KitConvertTool()
      : super(
          id: 'kit.convert',
          description: '单位换算（长度 / 重量 / 面积 / 体积 / 温度 / 存储 / 时间）。'
              '换算表里**没有汇率**，涉及货币的换算要如实说明算不了。',
          jsonSchema: _schema,
        );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'from': <String, Object>{'type': 'string', 'description': '源单位（如 m、kg、c）。'},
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
      'from': <String, Object>{'type': 'string', 'description': '起始日期 YYYY-MM-DD。'},
      'to': <String, Object>{'type': 'string', 'description': '结束日期 YYYY-MM-DD。'},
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
          description: '算 BMI。需要体重（公斤）和身高（厘米）；没给身高就先看体重模块'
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
      'seed': <String, Object>{'type': 'integer', 'description': '随机种子（同种子结果可复现）。'},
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
    final outcome = services.kit.randomPick(options: options, seed: asInt(args['seed']));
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
      'principal': <String, Object>{'type': 'number', 'description': '贷款金额（元）。'},
      'years': <String, Object>{'type': 'number', 'description': '年限（年）。'},
      'rate': <String, Object>{'type': 'number', 'description': '年利率 / 年化收益率（%）。'},
      'monthly': <String, Object>{'type': 'number', 'description': '每月投入（元，定投用）。'},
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
          description: '开发者文本工具：Base64 / URL 编解码、时间戳、进制转换、'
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
