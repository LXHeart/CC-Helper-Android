// ============================================================================
// chat/composer_rules.dart —— 输入区的**纯逻辑**（可单测，不含控件）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §2.2（CHAT-AC-03 空内容不可发送 /
//       CHAT-AC-04 单条 ≤ 2000 字）+ docs/design/design-spec.md §2.6（字数口径：
//       >1800 起显示「N/2000」；超 2000 禁用发送并提示，已输入保留可编辑）
//
// 【字数口径】
//   按**码点**计数（`runes.length`）——与原型 `countLen()`（`Array.from(v).length`）
//   同口径：代理对（emoji 等）算 1 个字，不按 UTF-16 码元算 2。
// ============================================================================

/// 单条消息的字数上限（需求硬值）。
const int kMaxInputChars = 2000;

/// 计数器的显示阈值（超过即显示「N/2000」）。
const int kCounterThreshold = 1800;

/// 输入框最小高度（dp）。
const double kComposerMinHeight = 44;

/// 输入框最大高度（dp；超过后内部滚动）。
const double kComposerMaxHeight = 120;

/// 输入区状态（**纯逻辑**）。
class ComposerState {
  /// 构造输入区状态。
  const ComposerState({
    required this.text,
    required this.length,
    required this.showCounter,
    required this.overLimit,
    required this.canSend,
    required this.voiceEnabled,
  });

  /// 当前文本（原文，未 trim）。
  final String text;

  /// 字数（码点）。
  final int length;

  /// 是否显示「N/2000」计数。
  final bool showCounter;

  /// 是否超限（> 2000）。
  final bool overLimit;

  /// 是否可发送（非纯空白 + 未超限）。
  final bool canSend;

  /// 语音入口是否可用（**批 1 恒为 false**：语音属批 5）。
  final bool voiceEnabled;

  /// 计数文案（如「1801/2000」）。
  String get counterText => '$length/$kMaxInputChars';
}

/// 依据当前文本计算输入区状态。
///
/// [voiceAvailable] 由降级状态机给出（`noKey` / `offline` 置灰，AD-011 ③）；
/// 批 1 的语音入口**恒不可用**（语音属批 5），故调用方传入 false。
ComposerState evaluateComposer({
  required String text,
  required bool voiceAvailable,
}) {
  final length = text.runes.length;
  final trimmed = text.trim();
  final overLimit = length > kMaxInputChars;
  return ComposerState(
    text: text,
    length: length,
    showCounter: length > kCounterThreshold,
    overLimit: overLimit,
    canSend: trimmed.isNotEmpty && !overLimit,
    voiceEnabled: voiceAvailable,
  );
}
