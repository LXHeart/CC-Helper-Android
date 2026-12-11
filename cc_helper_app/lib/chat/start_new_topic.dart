// ============================================================================
// chat/start_new_topic.dart —— 新开话题（归档当前会话 + 开一段新对话）
// ----------------------------------------------------------------------------
// 依据：审阅报告 P1-8（对话体验：多会话 + 上下文裁剪可见化）。
//
//
// · **归档 ≠ 删除**：当前时间线原样搬进归档键（`ChatHistoryArchiver`），
// 索引记一笔，活动键清空 —— 旧话题在设置页「已归档的话题」里可查看；
// · 归档是**不可逆的「换话题」**（不是删除）：仍走**强确认**（AD-007），
// 文案写清「归档后只读、可查看、不删除」与不受影响项；取消 = 什么都不做；
// · 顺序与 `clear_chat_history.dart` 逐行一致：
// ① 先使在途语音失效，再归档；归档没成返回 `failed`，保留既有历史
// 与待确认登记；已取消语音不恢复；
// ② 归档成后才：清待确认登记（问句卡已随流消失，残留登记会让下一句
// 「确认」命中一条已不可见的不可逆操作）→ 重置内存流（分页游标 +
// 可见条目）→ 还原没发出去的草稿；
// · **在途轮次先挡下**：有消息正在排队 / 处理时不开新话题（那条的回复
// 在归档后无处可落）→ 调用方先以 [hasInFlightChatTurn] 拦在确认框外，
// 归档前再复核一次（确认框打开期间也可能新起一轮）。
// · 入口在设置页「对话」组（Q5 已定 2026-12-10，用户拍板：设置页对话组
// 是**唯一入口**；与「清空对话历史」迁到设置页同口径 M8：对话页去顶栏
// 后，会话管理动作归设置页）。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../agent/chat_history.dart';
import '../agent/data_repositories.dart';
import 'chat_controller.dart';
import 'chat_state.dart';
import 'clear_chat_history.dart';

/// 新开话题的强确认标题。
const String kNewTopicTitle = '要开启新话题吗？';

/// 新开话题的强确认范围说明（**写清受影响与不受影响项**；OV-6）。
const List<String> kNewTopicScopeLines = <String>[
  '会被归档：当前对话的全部消息记录（归档后只读，可在「已归档的话题」里查看）。',
  '不会被删掉：归档话题、物品、记账、待办、体重记录、笔记、习惯与模型密钥。',
  '新话题从空白开始；旧话题不会丢失。',
];

/// 新开话题的强确认按钮文案（**必须写明对象**）。
const String kNewTopicConfirmLabel = '归档并开新话题';

/// 新开话题的结果。
enum NewTopicOutcome {
  /// 已归档并开了新话题。
  ok,

  /// 当前对话是空的，没有可归档的内容（**不是失败**；什么都不改）。
  empty,

  /// 有消息正在排队 / 处理（调用方请用户等它完成再开新话题）。
  busy,

  /// 归档没成；旧对话原样保留。
  failed,
}

/// 新开话题的返回（结果 + 失败时的如实原因）。
class NewTopicResult {
  /// 构造新开话题结果。
  const NewTopicResult(this.outcome, {this.reason});

  /// 结果。
  final NewTopicOutcome outcome;

  /// 失败时的如实原因（成功 / 空会话 / 在途时为 null）。
  final String? reason;
}

/// 是否有在途轮次（排队中 / 处理中）。
///
/// ⚠️ 归档时内存流会被重置 → 在途轮次的回复无处可落（旧控制器已释放），
/// 那条消息会只剩用户半截。调用方在弹确认框**前**先拦一次，归档前再
/// 复核一次。
bool hasInFlightChatTurn(ChatState state) {
  return state.entries.any(
    (entry) =>
        entry.status == ChatStatus.queued ||
        entry.status == ChatStatus.streaming,
  );
}

/// 新开话题（**调用方须先过强确认**，AD-007 确认门）。
///
/// ⚠️ **只动对话**（归档键 + 索引键 + 活动键）→ 业务数据与密钥**完全不受影响**。
/// ⚠️ **失败如实上报**（OV-2：不假报成功）：返回 [NewTopicOutcome.failed]
/// 时保留待确认登记与既有历史；在途语音已取消，不再继续。
/// ⚠️ **第一个 `await` 之后不再碰 `ref`**（与 [clearChatHistory] 同口径）：
/// `ref` 绑定在调用方（设置页）的 Element 上，`await` 期间用户可能已经
/// 返回离开 → 之后再用 `ref` 会抛 `StateError`。内存流的重置改走
/// **事先取出的容器**，且只在容器仍可安全使用时执行。
Future<NewTopicResult> startNewTopic(WidgetRef ref) async {
  // ⚠️ **先取后等**：对 `ref` 的读取**全部**放在第一个 `await` 之前。
  final container = ProviderScope.containerOf(ref.context, listen: false);
  final source = ref.read(chatHistoryProvider);
  final registry = ref.read(confirmationRegistryProvider);
  if (hasInFlightChatTurn(container.read(chatControllerProvider))) {
    return const NewTopicResult(NewTopicOutcome.busy);
  }
  // 用户已经确认开新话题：立即使未完成的语音提交失效，避免归档的 IO
  // 在途期间，迟到的识别结果重新进入业务队列或写回刚归档的历史。
  container
      .read(chatControllerProvider.notifier)
      .cancelPendingVoiceSubmissions();
  ChatSessionSummary? summary;
  try {
    if (source case final ChatHistoryArchiver archiver) {
      summary = await archiver.archiveCurrent();
    }
  } on ToolReadException catch (error) {
    // 归档没成 → 旧对话原样保留；原因随结果带回（调用方如实呈现）。
    return NewTopicResult(NewTopicOutcome.failed, reason: error.reason);
  }
  if (summary == null) {
    return const NewTopicResult(NewTopicOutcome.empty);
  }

  // ⚠️ 待确认单登记随历史一起清（与清空同口径 B05-6）：问句卡已随流消失，
  // 残留登记会让下一句「确认」命中一条已不可见的不可逆操作。
  registry.clear();
  // ⚠️ **内存流同步重置**：分页游标 + 可见条目一起归零，空态如实回到
  // 「你好，我是 CC」；**草稿保留**（归档 ≠ 丢草稿）。
  resetChatStreamAfterHistoryChange(container);
  return const NewTopicResult(NewTopicOutcome.ok);
}
