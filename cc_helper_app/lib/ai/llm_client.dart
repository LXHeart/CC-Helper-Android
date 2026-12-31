// ============================================================================
// C-3 · LLM 客户端接口（SSE + tool_calls、排队、断网降级状态机）
// ----------------------------------------------------------------------------
// 冻结基线：docs/android/architecture/development-plan.md §3 C-3（2026-11-22-1）
// 本批（批 0）只落**签名级 stub**，不写实现。
//
// 【端点口径】
//   · MiniMax 国内域名、OpenAI 兼容端点、Bearer 用户 key；
//   · **SSE + tool_calls 组合行为 = AF-2 保留子项**，批 1 首切片联调核验；
//     **通过前流式呈现不作承诺**（验收只认「回复完整到达」），通过后流式为可选增强。
//
// 【上下文注入最小化口径】（AD-013 / OQ-13）
//   `LlmRequest.messages` 构造器职责 = **仅拉取与当前问题相关记录**；此约束写进接口契约注释。
//
// 【契约版本沿革】
//   · 2026-11-22-1：批 0 冻结版（`LlmClient` / `LlmEvent` / `LlmError` / `ChatMessage`）；
//   · 2026-11-22-2：批 2 落地 agent loop → `ChatMessage` 增补 [toolCalls] / [name]；
//   · **2026-11-25-1：批 8 修 D-B8-01 → `LlmEvent` 增补 [ToolCallName]（名称更新事件）**
//     ——网关把 `function.name` 放在后续不带 id 的分片时，名字不再被静默丢弃；
//     **既有事件语义与字段一个未改**（新增事件仅在名字后到时出现）。
//   · **2026-11-27-1：批 9 S7（AD-024）→ `ChatMessage` 增补 [ChatMessage.notesDerived]
//     （仅内存的结构标记，不进请求体序列化）；`LlmError` 增补 [OutboundBlocked]
//     （出站守卫拦截 = 请求未发出，不驱动降级）。既有事件与字段语义未改。**
//   · **2026-12-04：拍照与单文件附件（方案 A）→ `ChatMessage` 增补 [ChatMessage.images]
//     （可选，默认空；仅 user 消息使用）。既有字段与构造方式未改；没有任何图片时
//     `dio_llm_client._buildBody` 产出的请求体与增补前完全一致。**
//
// 【降级状态机】（CHAT-F05）
//   noKey --配置key--> normal
//   normal --网络失败--> offline（规则兜底接管可覆盖指令）--> 恢复--> normal
//   normal --LLM坏结构/不可达--> llmDegraded（合并规则兜底，主路径优先）
//   noKey / offline 下**语音入口同置灰**（AD-011 ③）；规则模式 = 事实本地路径，**不设独立开关**。
// ============================================================================

import 'dart:async';

import '../settings/model_pool.dart' show AiCapability, ModelPoolConfig;

/// 一次工具调用（assistant 消息的 `tool_calls` 项；OpenAI 兼容口径）。
///
/// 【契约版本】C-3 **2026-11-22-2**（批 0 冻结版 2026-11-22-1）：
///   批 2 落地 agent loop 时，`ChatMessage` 增补 [toolCalls] 与 [name] 两个字段——/
///   · **tool_calls**：工具结果回填时，assistant 那一轮必须带上原始 tool_calls，
///     否则模型拿不到「刚才调了哪个函数」；
///   · **name**：`role == 'tool'` 的消息要带函数名（部分网关要求）。
///   批 0 的三字段（role / content / tool_callId）语义**未变**。
class ChatToolCall {
  /// 构造工具调用。
  const ChatToolCall({
    required this.id,
    required this.name,
    required this.arguments,
  });

  /// 调用 id（回填时作为 `tool_call_id`）。
  final String id;

  /// 函数名（= 需求级工具 id）。
  final String name;

  /// 参数 JSON 串。
  final String arguments;

  /// 拷贝一份。
  ChatToolCall copy() => ChatToolCall(id: id, name: name, arguments: arguments);
}

/// 聊天消息（一条对话记录）。
class ChatMessage {
  /// 构造聊天消息。
  const ChatMessage({
    required this.role,
    required this.content,
    this.toolCallId,
    this.toolCalls = const <ChatToolCall>[],
    this.name,
    this.notesDerived = false,
    this.personalMemoryContext = false,
    this.images = const <String>[],
    this.localDisplayDedupeKey,
    this.localMessageId,
  });

  /// 消息角色（`system` / `user` / `assistant` / `tool`）。
  final String role;

  /// 消息正文。
  final String content;

  /// 工具调用 id（`role == 'tool'` 时非空）。
  final String? toolCallId;

  /// 助手消息携带的工具调用列表（`role == 'assistant'` 且本轮调过工具时非空）。
  final List<ChatToolCall> toolCalls;

  /// 函数名（`role == 'tool'` 时 = 被调用的工具 id）。
  final String? name;

  /// 是否为「按笔记生成」的**派生回复**（批 9 S7 · AD-024）。
  ///
  /// ⚠️ **仅内存结构标记**（OutboundGuard 的断言②消费它；§6.2 隔离点），
  ///   **不进请求体序列化**（`dio_llm_client._buildBody` 逐字段拼装，不含本
  ///   字段）；持久化面走 `ChatHistoryEntry.notesDerived`（独立键信封的可选
  ///   字段，旧版本读侧容忍未知键）。
  final bool notesDerived;

  /// Local-only marker for explicitly shared personal memory; never serialized.
  final bool personalMemoryContext;

  /// 附件图片（`role == 'user'` 时使用；每项是一个 data URL，如
  /// `data:image/jpeg;base64,…`）。默认空 = 与增补前完全一致。
  ///
  /// 【契约版本】C-3 **2026-12-04**（拍照与单文件附件 · 方案 A）：`ChatMessage`
  /// 增补 [images]。⚠️ 只有**发送当轮**的那条 user 消息携带；写进历史的条目
  /// **不存**图片数据，所以历史回放不再带图。请求体里只有**最后一条 user 消息**
  /// 的图片会被序列化（更早的 user 消息即使带 images 也只发文本），见
  /// `dio_llm_client._buildBody`。
  final List<String> images;

  /// In-memory UI-only fingerprint for duplicate result-card presentation.
  /// Never include it in [content], history, exports or LLM serialization.
  final String? localDisplayDedupeKey;

  /// 用户消息在本机对话中的唯一编号，仅用于发送去重，不进入模型请求。
  final String? localMessageId;
}

/// 工具 schema（OpenAI 兼容 function 定义；C-6 的 [ToolSpec] 为其注册源）。
class ToolSchema {
  /// 构造工具 schema。
  const ToolSchema({
    required this.id,
    required this.description,
    required this.jsonSchema,
  });

  /// 需求级稳定工具 id（如 `expiry.query` / `ledger.add` / `kit.calc`）。
  final String id;

  /// 工具说明（进 LLM 提示词）。
  final String description;

  /// OpenAI function parameters schema。
  final Map<String, Object> jsonSchema;
}

/// LLM 请求。
class LlmRequest {
  /// 构造 LLM 请求。
  ///
  /// ⚠️ 构造器职责约束（AD-013 / OQ-13）：
  ///    `messages` **仅应包含与当前问题相关的记录**，不得整库注入。
  const LlmRequest({
    required this.model,
    required this.messages,
    this.tools = const <ToolSchema>[],
    this.stream = true,
    this.personalMemorySnapshot,
    this.purpose = LlmPurpose.text,
    this.capability,
    this.pinnedPool,
    this.operationId,
    this.beforeDispatch,
  });

  /// 模型标识（照搬 ai.js 实测口径）。
  final String model;

  /// 上下文消息（**仅相关记录**）。
  final List<ChatMessage> messages;

  /// 可用工具集（C-6 注册表投影）。
  final List<ToolSchema> tools;

  /// 是否流式（SSE）。
  final bool stream;

  /// Local-only consent snapshot used to stop a stale multi-step continuation.
  /// This value is never serialized into the provider's request body.
  final String? personalMemorySnapshot;

  /// Semantic route used to select a configured model pool assignment.
  final LlmPurpose purpose;

  /// 首轮确定的功能及模型池快照。仅在进程内传递，不发给服务商。
  final AiCapability? capability;

  /// 续轮和重试均须沿用原快照，切换模型后原请求失效。
  final ModelPoolConfig? pinnedPool;

  /// 本机调用记录的关联标识，不传给服务商。
  final String? operationId;

  /// 读取密钥等异步操作之后、真正发送之前再次核对资料许可。仅用于本次请求。
  final Future<void> Function()? beforeDispatch;
}

/// Request purpose for per-capability model routing.
enum LlmPurpose {
  /// Standard conversational request.
  text,

  /// Request containing an image for visual interpretation.
  vision,

  /// Voice transcript cleanup request.
  polish,
}

/// LLM 流事件（`chat()` 的流元素）。
sealed class LlmEvent {
  const LlmEvent();
}

/// 文本增量。
class TextDelta extends LlmEvent {
  /// 构造文本增量。
  const TextDelta(this.text);

  /// 增量文本。
  final String text;
}

/// 工具调用开始。
class ToolCallStart extends LlmEvent {
  /// 构造工具调用开始事件。
  const ToolCallStart({required this.callId, required this.toolId});

  /// 工具调用 id。
  final String callId;

  /// 工具 id。
  final String toolId;
}

/// 工具调用**名称更新**（**批 8 · D-B8-01 修复**新增的契约扩展）。
///
/// 【契约版本】C-3 **2026-11-25-1**（批 0 冻结版 2026-11-22-1 / 批 2 版 2026-11-22-2）：
///   OpenAI 兼容网关**可能把 `function.name` 放在后续不带 `id` 的分片**
///   （`{index:0,function:{name:"kit.lunar"}}`）。旧口径只在**带 id 的那个分片**取名字，
///   后续分片的名字被静默丢弃 → 工具 id 为空 → 执行器按「未知工具」失败
///   （缺陷 D-B8-01，设备实证：失败卡「」空名）。
///   本事件承载**名称更新**：解析器按 `index` 记忆名字，名字后到时补发本事件，
///   队列据此**按 callId 回填** `ToolCallTrace.toolId`。
///   **既有事件语义一个未改**（`ToolCallStart` / `ToolCallArgsDelta` / `ToolCallEnd` 原样），
///   正常路径（name 与 id 同片）**不产生**本事件。
class ToolCallName extends LlmEvent {
  /// 构造工具调用名称更新事件。
  const ToolCallName({required this.callId, required this.toolId});

  /// 工具调用 id（= 所属调用的 id）。
  final String callId;

  /// 工具 id（需求级稳定 ID；= 累计后的完整函数名）。
  final String toolId;
}

/// 工具调用参数增量。
class ToolCallArgsDelta extends LlmEvent {
  /// 构造参数增量事件。
  const ToolCallArgsDelta({required this.callId, required this.argsDelta});

  /// 工具调用 id。
  final String callId;

  /// 参数 JSON 增量串。
  final String argsDelta;
}

/// 工具调用结束。
class ToolCallEnd extends LlmEvent {
  /// 构造工具调用结束事件。
  const ToolCallEnd({required this.callId});

  /// 工具调用 id。
  final String callId;
}

/// 正常结束。
class Done extends LlmEvent {
  /// 构造结束事件。
  const Done({this.tokens, this.costCny});

  /// 仅采用供应商明确标注为人民币元的费用。
  final double? costCny;

  /// 供应商回执中的总用量。没有明确数字时保持为空。
  final int? tokens;
}

/// 失败（携带错误分类）。
class Fail extends LlmEvent {
  /// 构造失败事件。
  const Fail(this.error);

  /// 失败原因。
  final LlmError error;
}

/// LLM 错误分类。
sealed class LlmError {
  const LlmError();

  /// 「鉴权」类：未配 key（不发请求）。
  static const NoKey noKey = NoKey();

  /// 「鉴权」类：401 / 403。
  static const Auth auth = Auth();

  /// 「网络」类：网络不可达。
  static const Network network = Network();

  /// 「网络」类：超时。
  static const Timeout timeout = Timeout();

  /// 「网络」类：响应结构不可解析（→ `llmDegraded`）。
  static const BadResponse badResponse = BadResponse();

  /// 「网络」类：其他 HTTP 错误码。
  static const HttpOther httpOther = HttpOther(0);

  /// 未知错误。
  static const Unknown unknown = Unknown();
}

/// 未配 key。
class NoKey extends LlmError {
  /// 构造未配 key 错误。
  const NoKey();
}

/// 鉴权失败。
class Auth extends LlmError {
  /// 构造鉴权错误。
  const Auth();
}

/// 网络不可达。
class Network extends LlmError {
  /// 构造网络错误。
  const Network();
}

/// 请求超时。
class Timeout extends LlmError {
  /// 构造超时错误。
  const Timeout();
}

/// 响应结构不可解析。
class BadResponse extends LlmError {
  /// 构造坏响应错误。
  const BadResponse({this.tooLarge = false});

  /// 流式响应超过安全上限，已主动断开。
  final bool tooLarge;
}

/// 其他 HTTP 错误码。
class HttpOther extends LlmError {
  /// 构造其他 HTTP 错误。
  const HttpOther(this.statusCode);

  /// HTTP 状态码。
  final int statusCode;
}

/// 未知错误。
class Unknown extends LlmError {
  /// 构造未知错误。
  const Unknown();
}

/// 出站守卫拦截（批 9 S7 · AD-024：「失败默认不放行」的用户可见结算）。
///
/// ⚠️ 语义：请求**没有发出去**（本地拦截，服务商标从来没收到）——
///   · **不是**服务商故障 → 不驱动降级状态机（可用性不变）；
///   · 异常 / 失败文案只走**固定短语**（NOTE-AC-13 日志纪律：不夹带任何
///     笔记标题 / 正文 / 用户输入原文）。
class OutboundBlocked extends LlmError {
  /// 构造出站拦截错误。
  const OutboundBlocked();
}

/// LLM 客户端接口（SSE 流式 + tool_calls）。
abstract class LlmClient {
  /// 发起一次对话，流式返回事件。
  ///
  /// 事件序列语义：`TextDelta* → (ToolCallStart → (ToolCallName)* → ToolCallArgsDelta* → ToolCallEnd)* → Done`；
  /// 失败以 [Fail] 事件结束（不抛异常出流）。
  ///
  /// ⚠️ `ToolCallName`（C-3 2026-11-25-1）为**名称更新**事件：仅在网关把
  /// `function.name` 放到后续不带 id 的分片时出现（正常路径不出现）。
  Stream<LlmEvent> chat(LlmRequest req);
}

/// Agent 可用性（降级状态机的状态取值，CHAT-F05）。
enum AgentAvailability {
  /// 正常（已配 key、网络可达、LLM 正常）。
  normal,

  /// 未配 key（语音入口同置灰）。
  noKey,

  /// 离线（网络失败；规则兜底接管可覆盖指令）。
  offline,

  /// LLM 降级（坏结构/不可达；合并规则兜底，主路径优先）。
  llmDegraded,
}
