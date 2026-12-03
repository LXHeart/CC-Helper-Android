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
//     ① 先清历史那一个键；没清成 → 立即返回 `failed`（OV-2 不假报成功），
//        **不动**待确认登记与内存流（历史原样保留）；
//     ② 清成后才：清待确认登记（B05-6）→ 重置内存流（分页游标 + 可见条目）
//        → 还原没发出去的草稿；
//   · ⚠️ 入口迁到设置页「数据」组是**主控默认，待用户裁决**（本文件只搬实现，
//     不代表用户已选定入口位置）。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../agent/chat_history.dart';
import 'chat_controller.dart';

/// 清空对话历史的强确认标题。
const String kClearChatTitle = '要清空对话历史吗？';

/// 清空对话历史的强确认范围说明（**写清受影响与不受影响项**；OV-6）。
const List<String> kClearChatScopeLines = <String>[
  '会被清掉：这段对话的全部消息记录。',
  '不会被清掉：物品、记账、待办、体重记录、笔记、习惯与模型密钥。',
  '此操作不可撤销。',
];

/// 清空对话历史的强确认按钮文案（**必须写明对象**）。
const String kClearChatConfirmLabel = '清空对话历史';

/// 清空对话历史的结果。
enum ChatHistoryClearOutcome {
  /// 已清空（历史键已删；待确认登记与内存流已同步重置）。
  ok,

  /// 没清成（历史键没删掉；**什么都不改**，历史原样保留）。
  failed,
}

/// 清空对话历史（CHAT-AC-08/09；**调用方须先过强确认**，AD-007 确认门）。
///
/// ⚠️ **只删对话那一个键**（`StorageKeys.chat`）→ 业务数据与密钥**完全不受影响**。
/// ⚠️ **失败如实上报**（OV-2：不假报成功）：返回 [ChatHistoryClearOutcome.failed]
///    时不改待确认登记、不动内存流。
Future<ChatHistoryClearOutcome> clearChatHistory(WidgetRef ref) async {
  final source = ref.read(chatHistoryProvider);
  var ok = false;
  if (source case final ChatHistoryClearer clearer) {
    ok = await clearer.clear();
  }
  if (!ok) return ChatHistoryClearOutcome.failed;

  // ⚠️ **B05-6**：待确认单登记随历史一起清——问句卡片已随流消失，
  //   残留登记会让下一句「确认」命中一条已不可见的不可逆操作
  //   （OV-6「确认文案写清范围」：此时范围行已不可见）。
  ref.read(confirmationRegistryProvider).clear();
  // ⚠️ **内存流同步重置**：分页游标（`hasMoreHistory`）+ 可见条目一起归零，
  //   空态如实回到「你好，我是 CC Helper」。
  //   ⚠️ **草稿保留**：清对话**不等于**丢用户没发出去的输入 → 先记住再还原。
  final draft = ref.read(chatControllerProvider).draft;
  ref.invalidate(chatControllerProvider);
  final controller = ref.read(chatControllerProvider.notifier);
  if (draft.isNotEmpty) controller.setDraft(draft);
  return ChatHistoryClearOutcome.ok;
}
