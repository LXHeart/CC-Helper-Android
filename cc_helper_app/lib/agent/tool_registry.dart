// ============================================================================
// C-6 · 工具注册表与结果卡片 payload（agent 工具面单一注册源）
// ----------------------------------------------------------------------------
// 冻结基线：docs/android/architecture/development-plan.md §3 C-6（2026-11-22-1）
// 本批（批 2 · client-tools-b2）落**实现级契约**（签名 + 语义补齐）。
//
// 【口径要点】
//   · `ToolSpec.id` 是**需求级稳定 ID**（`expiry.query` / `ledger.add` / `kit.calc` …，
//     全表见 agent-tools §3~§7）；
//   · [CardPayload] 是**唯一卡片模型**（定义在 `agent/cards.dart`，本文件转出）；
//   · `ToolResult.data` 供数据中心「查看」深链消费；
//   · **确认流**：不可逆工具先回 `confirmPending` 卡（含范围 + 不可撤销提示），
//     用户同意才执行（OV-6 / CHAT-F06）；
//   · **幂等**：同一消息重试不产生第二条记录（TOOL-AC-21）；
//   · **歧义阶梯**（agent-tools §2.1）是 `execute` 前的**公共层**。
//
// 【契约版本】C-6 **2026-11-22-2**（批 0 冻结版 2026-11-22-1）。本次扩展逐项登记：
//   ① [ToolContext] 注入受控依赖（仓储 / 录入来源 / 设备本地日 / 消息 id）——
//      批 0 的空壳 `ToolContext()` 无法承载工具执行所需的依赖；
//   ② [ToolResult.followUp] 承载**追问 / 多候选 / 确认门**三类后续动作
//      （歧义阶梯第 2/3/4/5 级），与 [ToolStatus] 的状态语义配套；
//   ③ [ToolStatus] 增补 `needsInput` / `candidates` 两态（批 0 的四态无法表达
//      「要追问」与「要选候选」，二者都不是失败）；
//   ④ [ToolSpec.businessKey] —— **业务身份键**：同一消息里「同一笔账」的唯一标识，
//      是幂等去重与双写消解的技术基础（**不是**参数逐字比对）；
//   ⑤ [ToolSpec.isWrite] / [ToolSpec.needsConfirm] —— 写类与不可逆类的显式标记。
// ============================================================================

import '../core_logic/scheduled_task/scheduled_task.dart'
    show ScheduledTaskRecord;
import '../storage/envelope.dart' show ScheduleEvent, Note, Subscription;
import 'cards.dart';
import 'data_repositories.dart';
import 'date_utils.dart';
import 'domain_models.dart';
import 'json_utils.dart';

export 'cards.dart'
    show
        CardAction,
        CardDisclosure,
        CardField,
        CardKind,
        CardModule,
        CardPayload,
        CardRow,
        ConfirmInfo,
        ToolStatus,
        TrendPoint;

/// 出站回填策略：全量（既有口径；默认值）。
const String kOutboundPolicyFull = 'full';

/// 出站回填策略：只回 `{status, matchedCount}`（notes 检索最小集 · U8/AD-024）。
const String kOutboundPolicyCountOnly = 'countOnly';

/// 工具执行上下文（供工具实现访问受控依赖）。
///
/// ⚠️ **依赖注入边界**：`ToolContext` 只暴露**端口**（仓储接口）与只读上下文，
/// 不暴露网络与文件 IO（分层纪律，development-plan.md §1.1）。
class ToolContext {
  /// 构造工具上下文。
  const ToolContext({
    this.services,
    this.source = RecordSource.manual,
    this.today,
    this.now,
    this.messageId,
    this.confirmationId,
    this.confirmTodoAdd = false,
    this.expectedSchedule,
    this.expectedNote,
    this.expectedItem,
    this.expectedPeak,
    this.expectedHabitName,
    this.expectedBudget,
    this.expectedTask,
    this.expectedSubscription,
  });

  /// 受控依赖包（仓储 + kit 计算服务）。
  ///
  /// 为 null 表示**数据层尚未接通**（工具据此如实失败，不静默成功）。
  final ToolServices? services;

  /// 录入来源（agent-tools §8：写侧首期仅 `manual` / `voice`）。
  final RecordSource source;

  /// 设备本地今天（`YYYY-MM-DD`；相对日期按此解析，OV-5）。
  final String? today;

  /// 当前时刻（缺省取系统时间）。
  final DateTime? now;

  /// 触发本次调用的**用户消息 id**（幂等作用域的根）。
  final String? messageId;

  /// 确认单 id（确认门执行时非空）。
  final String? confirmationId;

  /// 对话入口是否先确认再新增待办（数据中心直接命令层写入不受影响）。
  final bool confirmTodoAdd;

  /// 用户确认的日程快照，仅经本机上下文传入，不属于模型工具参数。
  final ScheduleEvent? expectedSchedule;

  /// 笔记写入时核对的本机原文快照。
  final Note? expectedNote;

  /// 物品写入时核对的本机快照。
  final ExpiryRecord? expectedItem;

  /// 删除确认时本机绑定的上月最高记录及并列名单。
  final WeightPeak? expectedPeak;

  /// 打卡时核对预览中选择的习惯名称。
  final String? expectedHabitName;

  /// 本机预览时的周期和总额。空金额表示当时尚未设置该周期。
  final ({String key, int? cents})? expectedBudget;

  /// 定时任务确认时的原记录，仅由本机传入。
  final ScheduledTaskRecord? expectedTask;

  /// 本机选定的订阅，包含状态和扣款规则。
  final Subscription? expectedSubscription;

  /// 设备本地今天（缺省取 [now] / 系统时间）。
  String todayIso() => today ?? dateToday(now);

  /// 当前时刻（缺省取系统时间）。
  DateTime clock() => now ?? DateTime.now();

  /// 受控依赖包（非空）；未接通时抛 [StateError]（由执行引擎兜住 → 失败卡片）。
  ToolServices requireServices() {
    final value = services;
    if (value == null) {
      throw StateError('数据层还没接上，这条操作没法落库。');
    }
    return value;
  }

  /// 复制一份并替换给定字段（执行引擎补确认单 id 时用）。
  ToolContext copyWith({
    ToolServices? services,
    RecordSource? source,
    String? today,
    DateTime? now,
    String? messageId,
    String? confirmationId,
    bool? confirmTodoAdd,
    ScheduleEvent? expectedSchedule,
  }) {
    return ToolContext(
      services: services ?? this.services,
      source: source ?? this.source,
      today: today ?? this.today,
      now: now ?? this.now,
      messageId: messageId ?? this.messageId,
      confirmationId: confirmationId ?? this.confirmationId,
      confirmTodoAdd: confirmTodoAdd ?? this.confirmTodoAdd,
      expectedSchedule: expectedSchedule ?? this.expectedSchedule,
      expectedNote: expectedNote,
      expectedItem: expectedItem,
      expectedPeak: expectedPeak,
      expectedHabitName: expectedHabitName,
      expectedBudget: expectedBudget,
      expectedTask: expectedTask,
      expectedSubscription: expectedSubscription,
    );
  }
}

/// 工具后续动作（歧义阶梯第 2/3/4/5 级）。
sealed class ToolFollowUp {
  /// 构造后续动作。
  const ToolFollowUp();
}

/// 缺必填字段 / 可选语义不明 → **追问一次**（歧义阶梯第 2/3 级）。
class MissingFieldFollowUp extends ToolFollowUp {
  /// 构造追问。
  const MissingFieldFollowUp({
    required this.field,
    required this.question,
    this.fallbackHint,
  });

  /// 缺失 / 待定的字段名。
  final String field;

  /// 追问文案（**一次只问一项**，design-spec 排版纪律）。
  final String question;

  /// 兜底说明（如「不答就按其他支出记」）。
  final String? fallbackHint;
}

/// 多候选命中 → **列出候选让用户选**（歧义阶梯第 4 级，不猜不默认取第一条）。
class CandidatesFollowUp extends ToolFollowUp {
  /// 构造候选追问。
  const CandidatesFollowUp({required this.question, required this.candidates});

  /// 问句文案。
  final String question;

  /// 候选行（每行 ≥44dp 可点）。
  final List<CardRow> candidates;
}

/// 仅在当前对话中续查物品，不写入历史，也不回传筛选条件给模型。
class ExpiryPageFollowUp extends ToolFollowUp {
  /// 保留下一页所需的参数。
  const ExpiryPageFollowUp(this.args);

  /// 上一页的筛选条件和下一页的起始位置。
  final Map<String, Object> args;
}

/// 不可逆操作 → **确认门**（歧义阶梯第 5 级；OV-6 / CHAT-F06）。
class ConfirmFollowUp extends ToolFollowUp {
  /// 构造确认门。
  const ConfirmFollowUp({
    required this.confirmationId,
    required this.question,
    required this.scope,
    required this.irreversible,
    this.destructive = true,
  });

  /// 确认单 id（幂等键的一部分：同一确认单只执行一次）。
  final String confirmationId;

  /// 确认问句（含范围与不可撤销提示）。
  final String question;

  /// 范围与后果说明。
  final String scope;

  /// 不可逆提示。
  final String irreversible;

  /// 是否为破坏性确认。
  final bool destructive;
}

/// 工具执行结果。
class ToolResult {
  /// 构造工具结果。
  const ToolResult({
    required this.status,
    required this.card,
    this.data,
    this.followUp,
    this.toolId,
    this.outboundPolicy,
  });

  /// 执行状态。
  final ToolStatus status;

  /// 唯一卡片模型。
  final CardPayload card;

  /// 结构化数据（数据中心「查看」深链消费）。
  final Map<String, Object>? data;

  /// 后续动作（追问 / 候选 / 确认门）。
  final ToolFollowUp? followUp;

  /// 产生本结果的工具 id（批 2 增补：视图层据此把「确认卡」原地迁移为
  /// 「结果卡」，并把动作映射回对应工具）。
  final String? toolId;

  /// 本结果的**出站策略**（来自 `ToolSpec.outboundPolicy`；执行器回填）。
  ///
  /// ⚠️ 批 9 S2 落注册面 + 回填编码消费（`agent_loop.encodeToolResult` 对
  ///   `countOnly` 工具只回 `{status, matchedCount}`，不带任何已存标题 /
  ///   正文）；S7 已接线请求组装出口的最终防线（`outbound_guard.dart` 的
  ///   OutboundGuard 对 notes 回填做白名单复验，AD-024）。
  final String? outboundPolicy;
}

/// 工具规格（agent 工具面**单一注册源**）。
abstract class ToolSpec {
  /// 构造工具规格。
  const ToolSpec({
    required this.id,
    required this.description,
    required this.jsonSchema,
    required this.module,
    this.isWrite = false,
    this.needsConfirm = false,
    this.outboundPolicy = kOutboundPolicyFull,
  });

  /// 需求级稳定工具 id。
  final String id;

  /// 工具说明（进 LLM 提示词）。
  final String description;

  /// OpenAI function parameters schema。
  final Map<String, Object> jsonSchema;

  /// 业务归属模块（CHAT-F06：卡片标注模块归属）。
  final CardModule module;

  /// 是否为写类工具（写类参与幂等去重与「同消息只取第一笔」判定）。
  final bool isWrite;

  /// 是否为不可逆工具（不可逆 → 先回确认门，OV-6）。
  final bool needsConfirm;

  /// **出站回填策略**（批 9 S2 · AD-024 / 工程设计 §6.2）。
  ///
  /// · [kOutboundPolicyFull]（默认）：回填全量（既有口径）；
  /// · [kOutboundPolicyCountOnly]：回填只带 `{status, matchedCount}`，
  ///   **不含任何已存标题 / 正文** —— notes.query（本地检索）按 U8
  ///   「已存笔记默认私有」最小化（结构性保证，非文本扫描）。
  ///
  /// ⚠️ S2 落注册面 + 回填编码消费；S7 已接线请求组装出口的最终防线
  ///   （`OutboundGuard`）与 `notesDerived` 历史裁剪（outbound_guard.dart /
  ///   chat_controller.dart）。
  final String outboundPolicy;

  /// 可**追问一次**的字段名（歧义阶梯第 2/3 级：缺必填字段 / 可选语义不明）。
  ///
  /// 这些字段缺失**不算参数校验失败** → 由工具产出「追问一次」卡；
  /// 其余必填字段缺失 → 执行引擎直接判失败（不落库）。
  List<String> get askableFields => const <String>[];

  /// 执行入口。
  ///
  /// ⚠️ 幂等与歧义阶梯由**公共层**（`tool_executor.dart`）保证，
  ///    本方法只负责业务语义。
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx);

  /// **业务身份键**（幂等去重的基础）。
  ///
  /// 同一组参数经**不同路径**（本地规则兜底 / LLM tool_calls）到达时，
  /// 只要指向**同一条业务记录**，本键必须相同 —— 这是「同一消息重试不产生
  /// 第二条记录」（TOOL-AC-21）与批 1 遗留**双写风险消解**的技术基础。
  ///
  /// 默认实现 = 参数的规范化 JSON 指纹；工具可覆写为业务口径
  /// （如账目按「日期+方向+金额+分类」而非原始参数）。
  String businessKey(Map<String, Object> args) => fingerprint(args);

  /// 是否指向**同一条业务记录**（写类去重的宽松判据）。
  ///
  /// 默认 = 业务身份键相同；工具可覆写为「同一笔生意」的判据
  /// （如账目：同一天 + 同方向 + 同金额即视为同一笔，**分类名不同也算同一笔**
  /// —— 规则路径与 LLM 路径的分类措辞可能不同，但那不是两条生意）。
  bool isSameBusiness(Map<String, Object> a, Map<String, Object> b) =>
      businessKey(a) == businessKey(b);
}

/// 工具注册表（单一注册源）。
abstract class ToolRegistry {
  /// 全部已注册工具。
  List<ToolSpec> get tools;

  /// 按 id 取工具；未注册返回 null。
  ToolSpec? byId(String id);
}

/// 内存工具注册表（按 id 索引）。
class InMemoryToolRegistry implements ToolRegistry {
  /// 构造注册表。
  InMemoryToolRegistry(List<ToolSpec> specs) {
    for (final spec in specs) {
      _byId[spec.id] = spec;
    }
  }

  final Map<String, ToolSpec> _byId = <String, ToolSpec>{};

  @override
  List<ToolSpec> get tools => _byId.values.toList(growable: false);

  @override
  ToolSpec? byId(String id) => _byId[id];
}

/// 设备本地今天（`YYYY-MM-DD`）。
String dateToday(DateTime? now) => todayIso(now);
