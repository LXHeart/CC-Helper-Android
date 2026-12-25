// ============================================================================
// agent/tools/kit_tools.dart —— 工具箱本地计算工具族
// ----------------------------------------------------------------------------
// 对话面只暴露 4 个合并入口：
//   · kit.calc    基础计算、换算、日期 / 时间、科学计算、中文数字；
//   · kit.finance 房贷、定投、个税；
//   · kit.text    开发文本工具与文本处理；
//   · kit.life    农历、称呼、选择与随机。
//
// 29 个计算 / 查询类工具箱能力全部映射到这 4 个入口。随机密码、番茄时钟、
// 手持弹幕、记分牌、屏幕尺子保留传统界面，不进入对话工具面；原有 34 个
// 工具箱界面入口全部不变。
// ============================================================================

import 'dart:math' as math;

import '../../core_logic/kit/dev_tools.dart';
import '../../tools/extra/extra_tools_logic.dart';
import '../card_helpers.dart';
import '../domain_models.dart';
import '../json_utils.dart';
import '../l1_kit_service.dart';
import '../tool_registry.dart';

part 'kit_calc_finance_tools.dart';
part 'kit_life_tools.dart';
part 'kit_text_tools.dart';

/// 本地工具箱工具族。
class KitTools {
  /// 构造工具族（无状态）。
  const KitTools();

  /// 对话面全部 4 个合并工具。
  List<ToolSpec> specs() => const <ToolSpec>[
    KitCalcTool(),
    KitFinanceTool(),
    KitTextTool(),
    KitLifeTool(),
  ];
}

/// 合并工具基类：统一动作路由、缺失输入和结果卡。
abstract class _KitActionTool extends ToolSpec {
  /// 构造工具。
  const _KitActionTool({
    required super.id,
    required super.description,
    required super.jsonSchema,
  }) : super(module: CardModule.kit);

  /// 缺少 action 时向用户说明可选动作。
  String get actionQuestion;

  @override
  List<String> get askableFields => const <String>['action'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final action = normalizedAction(args);
    if (action.isEmpty) {
      return needsInput('还差一个操作', 'action', actionQuestion);
    }
    return runAction(action, args, ctx);
  }

  /// 读取 action；旧调用只传历史字段时由具体工具补出动作名。
  String normalizedAction(Map<String, Object> args) {
    return (asString(args['action']) ?? '').trim().toLowerCase();
  }

  /// 执行已规范化的动作。
  Future<ToolResult> runAction(
    String action,
    Map<String, Object> args,
    ToolContext ctx,
  );

  /// 成功卡。
  ToolResult okResult(String value, {String? note}) {
    return ToolResult(
      status: ToolStatus.ok,
      card: successCard(value, value, note: note),
      data: <String, Object>{'module': 'kit', 'result': value},
    );
  }

  /// 多字段成功卡。
  ToolResult fieldsResult(
    String summary,
    List<CardField> fields, {
    required String copyText,
    String? note,
  }) {
    return ToolResult(
      status: ToolStatus.ok,
      card: successFieldsCard(summary, fields, copyText: copyText, note: note),
      data: <String, Object>{'module': 'kit', 'result': copyText},
    );
  }

  /// 把计算服务的返回值转换成统一结果卡。
  ToolResult outcomeResult(
    KitOutcome outcome, {
    required String failureSummary,
  }) {
    if (!outcome.ok) {
      return failed(failureSummary, outcome.error ?? '算不了。');
    }
    return okResult(outcome.value, note: outcome.note);
  }

  /// 缺少必要输入时追问一次。
  ToolResult needsInput(String summary, String field, String question) {
    return ToolResult(
      status: ToolStatus.needsInput,
      card: CardPayload(
        kind: CardKind.kit,
        module: CardModule.kit,
        summary: summary,
        statusLabel: statusLabelFor(ToolStatus.needsInput),
        status: ToolStatus.needsInput,
      ),
      followUp: MissingFieldFollowUp(field: field, question: question),
    );
  }

  /// 用户输入或计算失败时的如实结果。
  ToolResult failed(String summary, String reason) {
    return ToolResult(
      status: ToolStatus.failed,
      card: failureCard(
        module: CardModule.kit,
        summary: summary,
        reason: reason,
        kind: CardKind.kit,
      ),
    );
  }

  /// 不认识的 action。
  ToolResult unsupportedAction(String action, List<String> supported) {
    return failed('没有这个计算操作', '暂不支持「$action」。可以选：${supported.join('、')}。');
  }

  /// 成功卡（kit 模块）。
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

  /// 多字段成功卡（kit 模块）。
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
}

/// 文本参数：允许空字符串，但键必须存在。
String? _textArg(Map<String, Object> args, String key) {
  if (!args.containsKey(key) || args[key] == null) return null;
  return asString(args[key]);
}

/// 可选数值参数：未提供用默认值，提供了但不是数字则报错。
double _numberOrDefault(
  Map<String, Object> args,
  String key,
  double defaultValue,
) {
  if (!args.containsKey(key) || args[key] == null) return defaultValue;
  final value = asDouble(args[key]);
  if (value == null) throw FormatException('「$key」需要是数字');
  return value;
}

/// 可选整数参数：未提供用默认值，提供了但不是整数则报错。
int _intOrDefault(Map<String, Object> args, String key, int defaultValue) {
  if (!args.containsKey(key) || args[key] == null) return defaultValue;
  final value = asInt(args[key]);
  if (value == null) throw FormatException('「$key」需要是整数');
  return value;
}
