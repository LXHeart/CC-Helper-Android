// ============================================================================
// ai/prompts.dart —— persona / 工具提示词常量
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.1（ai/ 层职责）与 §4 批 1
//       （persona 系统提示词 v1）。
//
// 【纪律】
//   · 提示词常量与 L1 的 `rule/` 提示词常量**同源**（agent-tools §7 / ledger-ai /
//     todo-ai / weight-ai 的提示词照搬），不得另造第二套；
//   · persona 话术以「暖管家」调性为准（样例随原型走查结论细化，批 1）。
//
// ⚠️ 批 0 只落**签名级 stub**（批 1 落具体文案）。
// ============================================================================

/// 提示词常量集合。
class AppPrompts {
  const AppPrompts._();

  /// persona 系统提示词（暖管家话术；批 1 落 v1 具体文案）。
  static const String persona = '';

  /// 工具调用提示词前缀（工具 id → 说明的拼装）。
  static const String toolPrefix = '';

  /// 规则模式标识（界面展示「本地规则模式（能力受限）」，CHAT-F05）。
  static const String ruleModeLabel = '本地规则模式（能力受限）';
}
