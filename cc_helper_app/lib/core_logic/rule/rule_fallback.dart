// ============================================================================
// C-7 · 规则解析兜底接口（本地规则指令模式）
// ----------------------------------------------------------------------------
// 冻结基线：docs/android/architecture/development-plan.md §3 C-7（2026-11-22-1）
// 本批（批 0）只落**签名级 stub**，不写实现。
//
// 【口径要点】
//   · `tryParse` 返回 **null = 句式覆盖不到** → **如实说明，不猜**；
//   · 实现 = `core_logic/rule/`（`parseVoiceText` 家族 +
//     ledger-ai / todo-ai / weight-ai 的 `ruleFallback` 移植）；
//   · 覆盖范围与小程序**同源**；无 key / LLM 不可用时**接管可覆盖指令**；
//   · 界面标识「**本地规则模式（能力受限）**」（CHAT-F05）。
// ============================================================================

/// 规则解析上下文（供规则实现访问受控依赖）。
class RuleContext {
  /// 构造规则上下文。
  const RuleContext();
}

/// 规则解析结果。
class RuleParseResult {
  /// 构造规则解析结果。
  const RuleParseResult({
    required this.toolId,
    required this.args,
    required this.confidence,
    this.candidates = const <Map<String, Object>>[],
  });

  /// 命中的工具 id（需求级稳定 ID）。
  final String toolId;

  /// 解析出的参数。
  final Map<String, Object> args;

  /// 置信度（0..1；低于阈值时上层应走多候选澄清）。
  final double confidence;

  /// 多候选（歧义时的候选列表）。
  final List<Map<String, Object>> candidates;
}

/// 规则解析兜底接口（本地规则指令模式）。
abstract class RuleFallback {
  /// 尝试把一句自然语言解析成工具调用。
  ///
  /// 返回 **null 表示句式覆盖不到**（上层据此如实说明「本地规则模式能力受限」，
  /// **不得猜测**）。
  RuleParseResult? tryParse(String input, RuleContext ctx);
}
