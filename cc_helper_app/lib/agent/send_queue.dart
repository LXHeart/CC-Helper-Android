// ============================================================================
// C-3 配套 · 发送队列（排队式输入）
// ----------------------------------------------------------------------------
// 冻结基线：docs/android/architecture/development-plan.md §3 C-3（2026-11-22-1）
// 本批（批 0）只落**签名级 stub**，不写实现。
//
// 【排队口径】（AD-012 ②）
//   · 处理中**允许继续输入**，按序处理；
//   · 消息**立即入流**并显示「排队中」胶囊；
//   · 失败**就地标记 + 可重试**；重试幂等按 TOOL-AC-21（同一条消息重试不产生第二条记录）。
// ============================================================================

import 'dart:async';

import '../ai/llm_client.dart';

/// 队列事件。
sealed class QueueEvent {
  const QueueEvent();
}

/// 一条消息进入队列（立即入流）。
class Queued extends QueueEvent {
  /// 构造入队事件。
  const Queued(this.message);

  /// 用户消息。
  final ChatMessage message;
}

/// 某条消息开始处理。
class Started extends QueueEvent {
  /// 构造开始处理事件。
  const Started(this.message);

  /// 用户消息。
  final ChatMessage message;
}

/// 某条消息处理完成。
class Succeeded extends QueueEvent {
  /// 构造处理成功事件。
  const Succeeded(this.message);

  /// 用户消息。
  final ChatMessage message;
}

/// 已达工具轮次上限。保留结果，不触发失败重试和本地兜底。
class ToolLimitReached extends QueueEvent {
  /// 仅保留调用名称，不在提示和历史中暴露工具参数。
  const ToolLimitReached(this.message, this.rounds, this.pending);

  /// 对应消息。
  final ChatMessage message;

  /// 已处理的工具轮数。
  final int rounds;

  /// 模型最后请求、尚未执行的工具。
  final List<String> pending;
}

/// 某条消息处理失败（就地标记 + 可重试）。
class Failed extends QueueEvent {
  /// 构造处理失败事件。
  const Failed(this.message, this.error);

  /// 用户消息。
  final ChatMessage message;

  /// 失败原因。
  final LlmError error;
}

/// 某条消息被放弃。
class Abandoned extends QueueEvent {
  /// 构造放弃事件。
  const Abandoned(this.message);

  /// 用户消息。
  final ChatMessage message;
}

/// 发送队列（按序处理；处理中允许继续输入）。
abstract class SendQueue {
  /// 构造发送队列。
  const SendQueue();

  /// 队列事件流。
  Stream<QueueEvent> get events;

  /// 入队一条用户消息（立即入流 + 「排队中」胶囊）。
  void enqueue(ChatMessage m);

  /// 重试某条失败的消息（幂等：同一条消息重试不产生第二条记录，TOOL-AC-21）。
  void retry(ChatMessage m);

  /// 放弃某条排队中的消息。
  void abandon(ChatMessage m);
}
