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
//          卡片字段）。notes **写类**工具（add/append/update/delete）的回填
//          **先就地最小化**再放行（见下「写类回填最小化」），最小化结果的键集
//          同样受断言①b 复验（C01-1 收窄：宽匹配 `notes.*` 曾把已落库的写类
//          续跑必然拦死 → 改为「放行但剥内容」而不是「拦死」）；
//       ② 带 `notesDerived` 标记的历史消息只在**当前轮授权**时保留；
//       ③ `[notesContext]` 注入段只在**当前轮授权**时存在。
//   · 任一断言失败 → 抛 [OutboundViolation] → 调用方**默认不放行**（不发送、
//     不静默降级、不改动请求后放行）。
//
// 【写类回填最小化（批 10 安全审查 §1 修复）】
//   · 缺口：写类（add/append/update/delete）回填曾是 `encodeToolResult` 的
//     **全量 payload** → `summary` / `fields` 里的 `displayTitle`（= 正文首行）
//     与候选卡 `tag: firstLine` 会随续跑出网，且**未授权轮也一样**（违反
//     design-spec §6.2「卡片 summary/fields/rows 是本机 UI，不进回填」）。
//   · 修法：在**出网侧**（本守卫）就地把它替换为最小集
//     （[kNotesWriteBackfillKeys]），随后由断言①b 复验。
//   · **为什么不在工具层删 payload**：卡片不按 id 查库——`_onToolResult` 把
//     执行时的 `CardPayload` 对象直接挂到 `ChatEntry.card`，`ResultCard`
//     直读它的 `summary` / `rows` / `fields`；回填是另一次独立编码。两处
//     同源不同去处 → 只在出网侧剥除，**本机卡片仍显示标题**。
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

/// notes **写类**工具回填被最小化后的**键集**（写侧白名单；AD-024 / §6.2）。
///
/// ⚠️ 只允许这些键出网：
///   · `status` —— 状态语义（成功 / 失败 / 待补充 / 待选择 / 待确认）；
///   · `note` —— 恒定说明文案（[kNotesWriteBackfillNotice]，不含内容）；
///   · `matchedCount` —— 候选**条数**（只有数量，无标题 / 首行）；
///   · `needField` —— 缺字段的**字段名**（如 `target` / `body`）；
///   · `data` —— **只允许** `{module, id}`（见 [kNotesWriteBackfillDataKeys]）。
///
/// ⚠️ 明确**不在**白名单内：`summary` / `fields` / `rows` / `followUp` /
///   `reason` / `notes`（披露行）。其中 `followUp` 是重灾区——
///   `ConfirmFollowUp.question` 拼了 `displayTitle`（`notes.delete` 的
///   「要删掉「X」这条笔记吗？」），`CandidatesFollowUp.candidates[].tag`
///   直接是正文首行原文。**问句一律不回填**（本机卡片上有）。
const Set<String> kNotesWriteBackfillKeys = <String>{
  'status',
  'note',
  'matchedCount',
  'needField',
  'data',
};

/// notes 写类回填里 `data` 允许的**子键**（id 是标识不是内容；其余一律剥除）。
const Set<String> kNotesWriteBackfillDataKeys = <String>{'module', 'id'};

/// notes 写类回填的恒定说明文案（**不含任何已存内容**）。
const String kNotesWriteBackfillNotice = '本机笔记操作已处理；已存笔记的标题与正文不回传（完整信息在本机卡片上）。';

/// notes 工具 id 前缀（写类回填**就地最小化**的判据；不是断言①的约束面）。
const String kNotesToolPrefix = 'notes.';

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

/// 断言①b违规短语：notes **写类**回填未被最小化（固定文案，不夹带内容）。
const String kViolationNotesWriteBackfillNotMinimal = 'notes 写类回填仍含已存内容';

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
  ///   update/delete 四个写类工具也拦下（工具已落库、卡片已出，续跑必被
  ///   终止且重试同败）。
  /// ⚠️ **批 10 安全审查 §1**：收窄后的写类回填改为**出网侧最小化**
  ///   （[_scrubNotesWriteBackfill] + 断言①b），即「放行但剥掉已存标题 /
  ///   正文首行」，而不是「拦死」也不是「原样全量放行」。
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
  ///
  /// ⚠️ **写类回填就地最小化**（安全审查 §1 修复 · design-spec §6.2）：
  ///   本方法在断言之前先把 notes **写类**工具的 `role: 'tool'` 消息内容
  ///   替换为最小集（[kNotesWriteBackfillKeys]）。这是**出网侧的最后一改**，
  ///   不改 `ToolResult.payload` 本身 → 本机卡片（`ChatEntry.card` →
  ///   `ResultCard` 直读 `rows` / `fields`）**照常显示标题**。
  ///
  ///   为什么必须在这里做（而不是删工具里的 payload）：卡片**不按 id 查库**，
  ///   它直读执行时构造的 `CardPayload` 对象（`chat_controller._onToolResult`
  ///   → `ChatEntry.card` → `result_card.dart`），而回填是另一次独立编码
  ///   （`agent_loop.encodeToolResult(result)`）。两者同源但不同去处 →
  ///   只在出网侧剥除，卡片无损。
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
      // ⚠️ 顺序要紧：先最小化（**幂等**再入判据），再复验键集。
      _scrubNotesWriteBackfill(request);
      _checkNotesWriteBackfillMinimal(request);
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

  /// **出网侧最小化**：notes 写类工具的 `role: 'tool'` 回填就地替换为最小集。
  ///
  /// 只处理 `countOnlyToolNames` **之外**的 `notes.*`（写类四个工具：
  /// add / append / update / delete）；countOnly（`notes.query`）走既有
  /// `encodeToolResult` 最小集 + 断言①，不在此处动。
  ///
  /// 最小集来源（**只取结构性信息**）：
  ///   · `status` —— 原回填的状态串；
  ///   · `note` —— 恒定文案 [kNotesWriteBackfillNotice]；
  ///   · `matchedCount` —— 原回填 `followUp.candidates` 的长度（候选**条数**
  ///     有语境价值，标题 / 正文首行没有）；无候选则不带；
  ///   · `needField` —— 原回填 `followUp.field`（缺字段**字段名**）；
  ///   · `data` —— 只保留 `{module, id}`（id 是标识，不是内容）。
  ///
  /// ⚠️ **幂等**：已是最小集的回填再跑一次结果不变（重试复用同一请求）。
  /// ⚠️ 非 JSON / 非对象的写类回填**原样留下**，交给
  ///   [_checkNotesWriteBackfillMinimal] 判违规（失败默认不放行）。
  void _scrubNotesWriteBackfill(LlmRequest request) {
    for (var i = 0; i < request.messages.length; i++) {
      final message = request.messages[i];
      if (message.role != 'tool') continue;
      final name = message.name ?? '';
      if (!name.startsWith(kNotesToolPrefix)) continue;
      if (countOnlyToolNames.contains(name)) continue;
      Object? decoded;
      try {
        decoded = jsonDecode(message.content);
      } on Object {
        continue; // 交给断言①b 判违规（不在这里吞掉畸形回填）。
      }
      if (decoded is! Map) continue;
      final minimal = _minimalNotesWriteBackfill(decoded);
      final encoded = jsonEncode(minimal);
      if (encoded == message.content) continue; // 已是最小集 → 不动（幂等）。
      try {
        request.messages[i] = ChatMessage(
          role: 'tool',
          content: encoded,
          toolCallId: message.toolCallId,
          name: message.name,
        );
      } on Object {
        // 消息列表不可变（如 const / 固定长度列表）→ 无法最小化 → 交给
        //   断言①b 判违规（宁可不发，也不把已存内容放出去）。
        return;
      }
    }
  }

  /// 全量写类回填 → 最小集（**逐键白名单取值**，不做黑名单删除）。
  Map<String, Object?> _minimalNotesWriteBackfill(Map<dynamic, dynamic> raw) {
    final minimal = <String, Object?>{};
    final status = raw['status'];
    if (status is String) minimal['status'] = status;
    minimal['note'] = kNotesWriteBackfillNotice;

    // 候选条数（无候选则不出现该键）。
    final followUp = raw['followUp'];
    if (followUp is Map) {
      final candidates = followUp['candidates'];
      if (candidates is List) {
        minimal['matchedCount'] = candidates.length;
      }
      // 缺字段追问：只留**字段名**，问句（工具内置固定文案，但也可能被
      // 后续实现拼上内容）不回填。
      final field = followUp['field'];
      if (field is String && field.isNotEmpty) minimal['needField'] = field;
    }

    // data 只留标识（id 不是内容；其余键如 note 全文一律剥除）。
    final data = raw['data'];
    if (data is Map) {
      final kept = <String, Object?>{};
      for (final key in kNotesWriteBackfillDataKeys) {
        if (data.containsKey(key)) kept[key] = data[key];
      }
      if (kept.isNotEmpty) minimal['data'] = kept;
    }
    return minimal;
  }

  /// 断言①b：notes **写类**回填的最小化**已生效**（结构性复验）。
  ///
  /// 判据：`role == 'tool' && name` 是 `notes.*` 且不在 [countOnlyToolNames]
  /// → 回填必须是合法 JSON 对象，键集 ⊆ [kNotesWriteBackfillKeys]，且
  /// `data`（若有）子键 ⊆ [kNotesWriteBackfillDataKeys]。
  /// ⚠️ 解码失败 = 不放行（失败默认不放行）。
  void _checkNotesWriteBackfillMinimal(LlmRequest request) {
    for (final message in request.messages) {
      if (message.role != 'tool') continue;
      final name = message.name ?? '';
      if (!name.startsWith(kNotesToolPrefix)) continue;
      if (countOnlyToolNames.contains(name)) continue;
      Object? decoded;
      try {
        decoded = jsonDecode(message.content);
      } on Object {
        throw const OutboundViolation(kViolationNotesWriteBackfillNotMinimal);
      }
      if (decoded is! Map) {
        throw const OutboundViolation(kViolationNotesWriteBackfillNotMinimal);
      }
      for (final key in decoded.keys) {
        if (!kNotesWriteBackfillKeys.contains(key.toString())) {
          throw const OutboundViolation(kViolationNotesWriteBackfillNotMinimal);
        }
      }
      final data = decoded['data'];
      if (data != null) {
        if (data is! Map) {
          throw const OutboundViolation(kViolationNotesWriteBackfillNotMinimal);
        }
        for (final key in data.keys) {
          if (!kNotesWriteBackfillDataKeys.contains(key.toString())) {
            throw const OutboundViolation(
              kViolationNotesWriteBackfillNotMinimal,
            );
          }
        }
      }
    }
  }

  /// 断言①：**countOnly 工具**（[countOnlyToolNames]，即 notes.query 类本机
  /// 检索）的回填是白名单最小集（结构性，非文本扫描）。
  ///
  /// 只约束 `role == 'tool' && name ∈ countOnlyToolNames` 的消息：回填内容
  /// 必须是合法 JSON 对象，且键集 ⊆ [kCountOnlyBackfillKeys]。
  /// ⚠️ 解码失败（非 JSON / 非对象）= **不放行**（失败默认不放行）。
  /// notes 写类工具（add/append/update/delete）由断言①b
  /// （[_checkNotesWriteBackfillMinimal]）单独约束，本条只管 countOnly。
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
