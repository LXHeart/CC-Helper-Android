// ============================================================================
// agent/outbound_guard.dart —— 笔记出网**最终防线**（批 9 S7 · AD-024 / §6.2）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §6.2（出站最终
//       防线：`LlmRequest` 组装出口统一挂守卫；失败默认**不放行**）
//       + 需求稿 §6.7「架构前提：除工具编码外，须在每次最终出站请求组装处
//         核查本轮意图、命中范围、历史文本与快照；失败默认不放行」
//       + NOTE-AC-12/13/15（派生内容不回带 / 重试不扩大授权 / 模型自发索取
//         不构成授权）
//
// 【定位】
//   · 前三层隔离（工具回填白名单 / notesContext 专用注入 / notesDerived 历史
//     裁剪）都是**结构性**保证；本守卫是它们之后的**最后一道检查**——在请求
//     真正交给传输层之前，逐条断言：
//       ① countOnly 工具（notes.query 类本机检索）的回填白名单已生效：回填
//          JSON 的键集 ⊆ {status, matchedCount, note}（不含标题 / 正文 /
//          卡片字段）。notes **写类**工具（add/append/update/delete）的全量
//          回填**不在约束面**（C01-1 收窄：宽匹配 `notes.*` 曾把已落库的写类
//          续跑必然拦死）；
//       ② 带 `notesDerived` 标记的历史消息只在**当前轮授权**时保留；
//       ③ `[notesContext]` 注入段只在**当前轮授权**时存在。
//   · 任一断言失败 → 抛 [OutboundViolation] → 调用方**默认不放行**（不发送、
//     不静默降级、不改动请求后放行）。
//
// 【结构性 vs 文本扫描】
//   本守卫**不做笔记内容文本扫描**：三个断言都消费**结构性标记**——
//   工具回填的键集（S2 的 `ToolSpec.outboundPolicy` 决定）、`ChatMessage
//   .notesDerived`（内存标记，不进请求体）、`[notesContext]` 协议哨兵
//   （注入段专用首行）。文本扫描的误报 / 漏报问题不进本防线。
//
// 【失败默认不放行的落点】
//   · `chat_controller._buildRequest`（首请求组装出口）→ 抛
//     [OutboundViolation] → 队列结算为 `OutboundBlocked`（诚实反馈，未发送）；
//   · `agent_loop.runToolRound`（工具续跑组装出口）→ 抛 [OutboundViolation]
//     → 控制器终止续跑并如实反馈（不再出网）。
//
// 【守卫结果缓存（重试复用）】
//   按**请求对象同一性**（identical）缓存判定：重试复用同一 `LlmRequest`
//   对象时直接复用既有判定（§6.2 重试隔离点），不重复验证。
// ============================================================================

import 'dart:convert';

import '../ai/llm_client.dart';

/// `notesContext` 注入段的**协议哨兵**（首行 / 末行）。
///
/// ⚠️ 这是注入路径的**结构性标记**：只有命中注入路径才会生成带此首行的
///   消息段；守卫据此断言「注入段只在授权轮存在」。它不是对任意文本的扫描。
const String kNotesContextMarker = '[notesContext]';

/// `notesContext` 注入段的结束哨兵。
const String kNotesContextEndMarker = '[/notesContext]';

/// `notesDerived` 派生回复被裁剪后的**占位说明**（§9 Q3 推荐口径：占位替换、
/// 保留轮次结构，不静默丢整轮语义）。
///
/// ⚠️ 占位文本**不含**任何派生内容；后续未授权轮的请求里，带标记历史以此
///   占位出现，对话结构可读。
const String kNotesDerivedPlaceholder =
    '（这条回复当时基于你的笔记生成；按隐私策略，未获当前明确授权时不随请求携带，此处仅保留对话位置。）';

/// 受白名单约束的**默认 countOnly 工具 id**（生产注册面：notes_tools.dart 的
/// `notes.query`；C01-1 收窄口径的锚点）。
const String kCountOnlyQueryToolName = 'notes.query';

/// `notes.*` 工具回填的**白名单键集**（countOnly 最小集）。
const Set<String> kCountOnlyBackfillKeys = <String>{
  'status',
  'matchedCount',
  'note',
};

/// 出站守卫违规（**默认不放行**的信号）。
///
/// ⚠️ **异常文本白名单化**（NOTE-AC-13 日志纪律）：message 只用固定短语 +
///   结构描述，**绝不含**任何笔记标题 / 正文 / 用户输入原文。
class OutboundViolation implements Exception {
  /// 构造违规（[reason] 必须是固定短语，不得夹带内容）。
  const OutboundViolation(this.reason);

  /// 违规的固定短语（白名单文案）。
  final String reason;

  @override
  String toString() => '出站检查未通过（$reason）';
}

/// 断言①违规短语：`notes.*` 回填不是白名单最小集（固定文案，不夹带内容）。
const String kViolationToolBackfillNotMinimal = 'notes 回填不是白名单最小集';

/// 断言②违规短语：派生历史未获当前轮授权（固定文案，不夹带内容）。
const String kViolationDerivedWithoutAuthorization = '派生历史未获当前轮授权';

/// 断言③违规短语：notesContext 注入段未获当前轮授权（固定文案，不夹带内容）。
const String kViolationContextWithoutAuthorization = 'notesContext 注入段未获当前轮授权';

/// 笔记出网守卫（请求组装出口的**最终防线**）。
///
/// 无状态判定 + 按请求同一性的判定缓存（重试复用，NOTE-AC-13/15）。
class OutboundGuard {
  /// 构造守卫。
  ///
  /// [countOnlyToolNames] = 受断言①白名单约束的**countOnly 工具 id 集**。
  /// ⚠️ C01-1 修订：白名单**按注册面收窄**到 countOnly 工具（生产注册面
  ///   只有 `notes.query`；见 notes_tools.dart 的 outboundPolicy 标注）——
  ///   旧实现按 `name.startsWith('notes.')` 宽匹配，把 notes.add/append/
  ///   update/delete 四个写类工具的全量回填也拦下（工具已落库、卡片已出，
  ///   续跑必被终止且重试同败）。写类回填走 `encodeToolResult` 全量 payload，
  ///   **不属白名单约束面**，照常放行并续跑。
  OutboundGuard({Set<String>? countOnlyToolNames})
    : countOnlyToolNames =
          countOnlyToolNames ?? const <String>{kCountOnlyQueryToolName};

  /// 受白名单约束的 countOnly 工具 id 集。
  final Set<String> countOnlyToolNames;

  /// 判定缓存（请求对象同一性 → 判定；容量有界，超限即整表清空）。
  final List<({LlmRequest request, bool notesAuthorized, String? violation})>
  _cache = <({LlmRequest request, bool notesAuthorized, String? violation})>[];

  /// 缓存容量上界（重试复用的同一请求只会占一项；上界防长会话增长）。
  static const int _cacheCapacity = 32;

  /// 验证一次请求；违规抛 [OutboundViolation]，通过直接返回。
  ///
  /// [notesAuthorized] = 当前轮是否为「明确按笔记回答 / 总结」的授权轮
  /// （意图门的保守白名单结论；模型自发索取不构成授权，NOTE-AC-15）。
  void verify(LlmRequest request, {required bool notesAuthorized}) {
    for (final entry in _cache) {
      if (identical(entry.request, request) &&
          entry.notesAuthorized == notesAuthorized) {
        final cached = entry.violation;
        if (cached != null) {
          throw OutboundViolation(cached);
        }
        return;
      }
    }
    String? violation;
    try {
      _checkToolBackfillWhitelist(request);
      _checkDerivedRetention(request, notesAuthorized: notesAuthorized);
      _checkContextInjection(request, notesAuthorized: notesAuthorized);
    } on OutboundViolation catch (caught) {
      violation = caught.reason;
    }
    if (_cache.length >= _cacheCapacity) _cache.clear();
    _cache.add((
      request: request,
      notesAuthorized: notesAuthorized,
      violation: violation,
    ));
    if (violation != null) {
      throw OutboundViolation(violation);
    }
  }

  /// 断言①：**countOnly 工具**（[countOnlyToolNames]，即 notes.query 类本机
  /// 检索）的回填是白名单最小集（结构性，非文本扫描）。
  ///
  /// 只约束 `role == 'tool' && name ∈ countOnlyToolNames` 的消息：回填内容
  /// 必须是合法 JSON 对象，且键集 ⊆ [kCountOnlyBackfillKeys]。
  /// ⚠️ 解码失败（非 JSON / 非对象）= **不放行**（失败默认不放行）。
  /// notes 写类工具（add/append/update/delete）的**全量回填不在此约束面**。
  void _checkToolBackfillWhitelist(LlmRequest request) {
    for (final message in request.messages) {
      if (message.role != 'tool') continue;
      final name = message.name ?? '';
      if (!countOnlyToolNames.contains(name)) continue;
      Object? decoded;
      try {
        decoded = jsonDecode(message.content);
      } on Object {
        throw const OutboundViolation(kViolationToolBackfillNotMinimal);
      }
      if (decoded is! Map) {
        throw const OutboundViolation(kViolationToolBackfillNotMinimal);
      }
      for (final key in decoded.keys) {
        if (!kCountOnlyBackfillKeys.contains(key.toString())) {
          throw const OutboundViolation(kViolationToolBackfillNotMinimal);
        }
      }
    }
  }

  /// 断言②：带 `notesDerived` 标记的消息只在授权轮保留。
  void _checkDerivedRetention(
    LlmRequest request, {
    required bool notesAuthorized,
  }) {
    if (notesAuthorized) return;
    for (final message in request.messages) {
      if (message.notesDerived) {
        throw const OutboundViolation(kViolationDerivedWithoutAuthorization);
      }
    }
  }

  /// 断言③：`[notesContext]` 注入段只在授权轮存在。
  void _checkContextInjection(
    LlmRequest request, {
    required bool notesAuthorized,
  }) {
    if (notesAuthorized) return;
    for (final message in request.messages) {
      if (message.content.trimLeft().startsWith(kNotesContextMarker)) {
        throw const OutboundViolation(kViolationContextWithoutAuthorization);
      }
    }
  }
}
