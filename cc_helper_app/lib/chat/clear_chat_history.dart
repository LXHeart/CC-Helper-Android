// ============================================================================
// chat/clear_chat_history.dart —— 清空对话历史（**单一实现**；无界面依赖）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/agent-chat.md §7（CHAT-AC-08 / CHAT-AC-09）
//       + AD-007（删除 / 清空仍走**确认门**）
//       + 胶囊输入栏方案 M8（对话页去顶栏 → 入口迁到设置页「数据」组）
//
// 【口径】
//   · **强确认由调用方先做**（文案用本文件导出的三个常量）；取消 = 调用方
//     根本不调本函数（CHAT-AC-09：什么都不做）；
//   · 顺序与旧 `chat_page.dart` 顶栏溢出菜单逐行一致：
//     ① 先使在途语音失效，再清历史那一个键；没清成返回 `failed`，
//        保留既有历史与待确认登记；已取消语音不恢复；
//     ② 清成后才：清待确认登记（B05-6）→ 重置内存流（分页游标 + 可见条目）
//        → 还原没发出去的草稿；附件缓存目录删成后通知输入区摘掉待发送附件
//        （它的缓存文件已随目录一起没了）；
//   · 入口迁到设置页「数据」组已获用户确认（AD-044）。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../agent/chat_history.dart';
import '../storage/outreach_state.dart';
import 'attachment_cache.dart';
import 'chat_controller.dart';
import 'voice_playback_service.dart';

/// 清空对话历史的强确认标题。
const String kClearChatTitle = '要清空对话历史吗？';

/// 清空对话历史的强确认范围说明（**写清受影响与不受影响项**；OV-6）。
const List<String> kClearChatScopeLines = <String>[
  '会被清掉：当前对话、全部归档话题、语音录音和附件缓存文件。',
  '不会被清掉：物品、记账、待办、体重记录、笔记、习惯、睡眠与模型密钥。',
  '此操作不可撤销。',
];

/// 清空对话历史的强确认按钮文案（**必须写明对象**）。
const String kClearChatConfirmLabel = '清空对话历史';

/// 清空对话历史的结果。
enum ChatHistoryClearOutcome {
  /// 历史键已删，缓存目录解析与附件缓存删除均成功。
  ok,

  /// 历史键及内存状态已清理，但附件缓存删除未成功。
  attachmentCleanupFailed,

  /// 历史键没删掉；既有历史保留，已取消的在途语音不恢复。
  failed,
}

/// 清空对话历史（CHAT-AC-08/09；**调用方须先过强确认**，AD-007 确认门）。
///
/// ⚠️ 清理当前会话、归档索引和正文→ 业务数据与密钥**完全不受影响**。
/// ⚠️ **失败如实上报**（OV-2：不假报成功）：返回 [ChatHistoryClearOutcome.failed]
///    时保留待确认登记与既有历史；在途语音已取消，不再继续。
/// ⚠️ **第一个 `await` 之后不再碰 `ref`**：`ref` 绑定在调用方（设置页）的
///    Element 上，`await` 期间用户可能已经返回离开 → 之后再用 `ref` 会抛
///    `StateError`（历史键已删、内存流却没重置）。内存流的重置改走**事先取出的
///    容器**，且只在容器仍可安全使用时执行（见 [resetChatStreamAfterHistoryChange]）。
Future<ChatHistoryClearOutcome> clearChatHistory(
  WidgetRef ref, {
  String? retainExperience,
  ExperienceDeletion? experienceDecision,
}) async {
  // ⚠️ **先取后等**：对 `ref` 的读取**全部**放在第一个 `await` 之前。
  //   `container` 随应用存活、不随设置页卸载而失效 → 之后哪怕用户已经离开
  //   设置页，内存流重置照样生效。
  final container = ProviderScope.containerOf(ref.context, listen: false);
  final source = ref.read(chatHistoryProvider);
  final registry = ref.read(confirmationRegistryProvider);
  final cacheDirectory = ref.read(attachmentCacheDirectoryProvider);
  final voicePlayback = ref.read(voicePlaybackServiceProvider);
  // 用户已经确认清空：立即使未完成的语音提交失效，避免清历史的 IO
  // 在途期间，迟到的识别结果重新进入业务队列或写回刚清空的历史。
  container
      .read(chatControllerProvider.notifier)
      .cancelPendingVoiceSubmissions();
  var ok = false;
  if (source is PersistedChatHistorySource) {
    final storage = ref.read(storageSessionProvider).service;
    ok = await storage.clearPersonalData(
      conversations: true,
      retainExperience: retainExperience,
      experienceDecision: experienceDecision,
      withHistoryLock: source.withRestoreLock<bool>,
    );
  } else if (source case final ChatHistoryClearer clearer) {
    ok = await clearer.clear();
  }
  if (!ok) return ChatHistoryClearOutcome.failed;

  // ⚠️ **B05-6**：待确认单登记随历史一起清——问句卡片已随流消失，
  //   残留登记会让下一句「确认」命中一条已不可见的不可逆操作
  //   （OV-6「确认文案写清范围」：此时范围行已不可见）。
  registry.clear();
  final attachmentsCleared = await clearAttachmentArtifacts(
    cacheDirectory: cacheDirectory,
  );
  final voiceCleared = await voicePlayback.clear();
  final outcome = attachmentsCleared && voiceCleared
      ? ChatHistoryClearOutcome.ok
      : ChatHistoryClearOutcome.attachmentCleanupFailed;
  // ⚠️ 附件缓存目录已删 → 输入区待发送附件的缓存文件已不存在：通知输入区同步
  //   移除（见 `attachmentCacheClearedProvider`）。同样只经事先取出的容器，且
  //   只在容器仍可安全使用时执行。
  if (attachmentsCleared) _notifyAttachmentCacheCleared(container);
  // ⚠️ **内存流同步重置**：分页游标（`hasMoreHistory`）+ 可见条目一起归零，
  //   空态如实回到「你好，我是 CC」。
  //   ⚠️ **草稿保留**：清对话**不等于**丢用户没发出去的输入 → 先记住再还原
  //   （两者都在 [resetChatStreamAfterHistoryChange] 里做）。
  resetChatStreamAfterHistoryChange(container);
  return outcome;
}

/// 经**容器**通知输入区：附件缓存目录已删，丢掉待发送附件。
///
/// ⚠️ 与 [resetChatStreamAfterHistoryChange] 同理：`await` 之后容器可能已随整棵树一起被收掉，
///    已释放的容器上读 Provider 会抛 `StateError`——那时输入区已不存在，无从
///    也无需通知。同样只兜「容器已释放」这一种情况，不吞其它异常。
void _notifyAttachmentCacheCleared(ProviderContainer container) {
  try {
    container.read(attachmentCacheClearedProvider.notifier).noteCleared();
  } on StateError {
    // 容器已释放 → 输入区已不在，没有可摘的附件条。
  }
}

/// 经**容器**重置对话内存流（让 [chatControllerProvider] 失效重建）并还原草稿。
/// 容器已随应用释放时什么都不做（那时内存流已不存在，无从也无需重置）。
///
/// ⚠️ 只在容器仍可安全使用时才重置：`await` 之后容器可能已随整棵树一起被
///    收掉，已释放的容器上读 Provider 会抛 `StateError`（`invalidate` 本身是
///    空操作）。这里只兜「容器已释放」这一种情况，不吞其它异常。
/// ⚠️ 草稿在**重置前一刻现读**（与原先经 `ref` 读取的时序一致）：清空在途
///    （两个 `await` 都是真实 IO）期间用户可能已经回到对话页继续输入 →
///    记住的必须是最新草稿；拿第一个 `await` 之前的旧值还原会把这段新输入
///    覆盖掉。
/// ⚠️ 本方法也是「新开话题」的内存流重置（`start_new_topic.dart` 共用：
///    归档后活动键已空，内存流同样要归零、草稿同样要保留）。
void resetChatStreamAfterHistoryChange(ProviderContainer container) {
  try {
    final draft = container.read(chatControllerProvider).draft;
    container.invalidate(chatControllerProvider);
    final controller = container.read(chatControllerProvider.notifier);
    if (draft.isNotEmpty) controller.setDraft(draft);
  } on StateError {
    // 容器已释放 → 没有内存流可重置。
  }
}
