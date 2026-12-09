// ============================================================================
// chat/composer_rules.dart —— 输入区的**纯逻辑**（可单测，不含控件）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §2.2（CHAT-AC-03 空内容不可发送 /
//       CHAT-AC-04 单条 ≤ 2000 字）+ docs/design/design-spec.md §2.6（字数口径：
//       >1800 起显示「N/2000」；超 2000 禁用发送并提示，已输入保留可编辑）
//       + §2.5（AD-012 ⑬ 打字与语音互斥）
//
// 【字数口径】
//   按**码点**计数（`runes.length`）——与原型 `countLen()`（`Array.from(v).length`）
//   同口径：代理对（emoji 等）算 1 个字，不按 UTF-16 码元算 2。
//
// 【语音互斥（AD-012 ⑬ · 本批新增）】
//   输入框文本按**产生方式**区分「手打文本」与「语音稿」——
//   这是输入框的**运行时状态，不落库**（agent-chat §2.5 明文）：
//     ① 手打文本存在 → 语音入口置灰（防语音覆盖手打内容）；
//     ② 语音稿在框 → 语音入口保持可用，重说**覆盖**（非拼接），落库仍 voice；
//     ③ 整段清空 → 回到空态，按**新发起通道**重判；
//     ④ 语音稿**部分编辑不改标**（仍 voice）。
//   → 转移表见 [resolveDraftOrigin]（纯函数 → **可全枚举单测**）。
// ============================================================================

import 'package:flutter/gestures.dart' show kLongPressTimeout;

import '../ai/llm_client.dart';

/// 空输入框长按启动语音的等待时间。
const Duration kEmptyVoiceHoldDelay = Duration(milliseconds: 350);

/// 语音稿长按启动语音的等待时间：原生 TextField 选词后额外保留 150ms 缓冲。
/// Flutter 原生长按选词先于此自定义计时器完成，避免同刻竞速。
final Duration kVoiceDraftHoldDelay = Duration(
  milliseconds: kLongPressTimeout.inMilliseconds + 150,
);

/// 通用语音长按等待时间，与 Flutter 长按手势识别器一致。
const Duration kVoiceHoldDelay = kLongPressTimeout;

/// 长按录音向上滑入取消区的阈值（dp）。
const double kVoiceCancelArmDistance = 56;

/// 长按录音向上滑出取消区的阈值（dp）。
const double kVoiceCancelDisarmDistance = 32;

/// 单条消息的字数上限（需求硬值）。
const int kMaxInputChars = 2000;

/// 计数器的显示阈值（超过即显示「N/2000」）。
const int kCounterThreshold = 1800;

/// 输入框最小高度（dp）。
const double kComposerMinHeight = 44;

/// 输入框最大高度（dp；超过后内部滚动）。
const double kComposerMaxHeight = 120;

/// 草稿来源（AD-012 ⑬；**运行时状态，不落库**）。
enum DraftOrigin {
  /// 空（整段清空 → 按新发起通道重判）。
  none,

  /// 手打文本（键盘输入）。
  handTyped,

  /// 语音稿（语音识别填入；**部分编辑不改标**）。
  voice,
}

/// 语音入口被**置灰**的原因（置灰必须有**非颜色线索** → 附带文案，V9）。
enum VoiceBlockReason {
  /// 可用（不置灰）。
  none,

  /// 未配置密钥（规则模式；AD-011 ③）。
  noKey,

  /// 网络不通（AD-011 ③）。
  offline,

  /// 麦克风权限被拒（CHAT-AC-27 → 置灰 + 就地引导去系统设置）。
  permissionDenied,

  /// 输入框已有手打文本（AD-012 ⑬ 规则①）。
  handTyped,
}

/// 文本变化 → 新的草稿来源（AD-012 ⑬ 规则①③④）。
///
/// · **整段清空** → [DraftOrigin.none]（规则③：此后按新发起通道重判）；
/// · 当前是**语音稿** → **保持 voice**（规则④：部分编辑不改标）；
/// · 其余（键盘输入）→ [DraftOrigin.handTyped]（规则①：手打文本锁语音）。
DraftOrigin resolveDraftOrigin({
  required String text,
  required DraftOrigin current,
}) {
  if (text.trim().isEmpty) return DraftOrigin.none;
  if (current == DraftOrigin.voice) return DraftOrigin.voice;
  return DraftOrigin.handTyped;
}

/// 语音识别回填后的来源（规则②：**覆盖**原语音稿，不拼接；落库仍 voice）。
const DraftOrigin voiceFilledOrigin = DraftOrigin.voice;

/// 语音入口是否可用 + 置灰原因（**四因合一**）。
///
/// 优先级：**能力不可用（noKey / offline）> 权限被拒 > 手打互斥**
/// —— 前两者是「用不了」，后者是「此刻不该用」；权限项**可行动**
/// （去系统设置开启）→ 排在手打互斥之前。
///
/// ⚠️ `llmDegraded`（有 key、网络可达但模型返回坏结构）→ **语音保持可用**
///   （依赖口径 = 「已配 key + 网络可用」，AD-011 ③；与
///   `ai/connectivity.dart` 的 `voiceInputEnabled` 同口径）。
VoiceBlockReason resolveVoiceBlock({
  required AgentAvailability availability,
  required DraftOrigin origin,
  required bool permissionDenied,
}) {
  switch (availability) {
    case AgentAvailability.noKey:
      return VoiceBlockReason.noKey;
    case AgentAvailability.offline:
      return VoiceBlockReason.offline;
    case AgentAvailability.normal:
    case AgentAvailability.llmDegraded:
      break;
  }
  if (permissionDenied) return VoiceBlockReason.permissionDenied;
  if (origin == DraftOrigin.handTyped) return VoiceBlockReason.handTyped;
  return VoiceBlockReason.none;
}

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

  /// 是否可发送（非纯空白 + 未超限；**带了附件时空白也可发送**）。
  final bool canSend;

  /// 语音入口是否可用（**批 5 起由语音互斥状态机给出**）。
  final bool voiceEnabled;

  /// 计数文案（如「1801/2000」）。
  String get counterText => '$length/$kMaxInputChars';
}

/// 依据当前文本计算输入区状态。
///
/// [voiceAvailable] 由调用方给出（语音互斥状态机见 [resolveVoiceBlock]）。
/// [hasAttachment] = 输入区是否已带待发送附件（**可选**，缺省不带）：带了附件
/// 时文本可以为空（契约：有附件时即使文本为空也可发送）；超限规则不变。
ComposerState evaluateComposer({
  required String text,
  required bool voiceAvailable,
  bool hasAttachment = false,
}) {
  final length = text.runes.length;
  final trimmed = text.trim();
  final overLimit = length > kMaxInputChars;
  return ComposerState(
    text: text,
    length: length,
    showCounter: length > kCounterThreshold,
    overLimit: overLimit,
    canSend: (trimmed.isNotEmpty || hasAttachment) && !overLimit,
    voiceEnabled: voiceAvailable,
  );
}
