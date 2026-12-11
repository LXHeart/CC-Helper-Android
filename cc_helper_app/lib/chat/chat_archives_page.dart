// ============================================================================
// chat/chat_archives_page.dart —— 已归档的话题（列表；只读入口）
// ----------------------------------------------------------------------------
// 依据：审阅报告 P1-8（对话体验：多会话 + 上下文裁剪可见化）。
//
//
// · 本页只**列出**归档摘要（标题 / 条数 / 时间）；点一行进
// [ChatArchiveViewPage] 只读查看；
// · 归档话题**只存本机、暂不包含在备份中**（P1-8 与 P0-5 的协调口径，
// 见 `StorageKeys.chatArchiveKey` 注释）——本页顶部如实写明，不让
// 用户以为「归档 = 已备份」；
// · 索引读不出来 → 如实报错，不伪装成「没有归档」。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/chat_history.dart';
import '../settings/settings_widgets.dart';
import '../tokens/app_tokens.dart';
import 'chat_archive_view_page.dart';
import 'chat_controller.dart';

/// 归档时间格式化（`yyyy-MM-dd HH:mm`；本地时间，不依赖 intl）。
String formatArchiveTime(DateTime time) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${time.year}-${two(time.month)}-${two(time.day)} '
      '${two(time.hour)}:${two(time.minute)}';
}

/// 已归档的话题列表页。
class ChatArchivesPage extends ConsumerWidget {
  /// 构造归档列表页。
  const ChatArchivesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final archives = ref.watch(chatArchivesProvider);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: const SettingsTopBar(title: '已归档的话题'),
      body: SafeArea(
        child: archives.when(
          data: (summaries) => _body(context, tokens, summaries),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (Object error, StackTrace stack) => _failure(tokens, ref),
        ),
      ),
    );
  }

  Widget _failure(AppTokenSet tokens, WidgetRef ref) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              '归档列表读不出来，已有内容未被覆盖。',
              style: TextStyle(color: tokens.color('text')),
            ),
            TextButton(
              onPressed: () => ref.invalidate(chatArchivesProvider),
              child: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    AppTokenSet tokens,
    List<ChatSessionSummary> summaries,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: <Widget>[
        Text(
          '归档话题只读留存本机，暂不包含在备份中。',
          style: TextStyle(
            fontSize: AppFontScale.bodySmall.size,
            color: tokens.color('sub'),
          ),
        ),
        const SizedBox(height: 12),
        if (summaries.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Text(
              '还没有已归档的话题。开新话题后，旧对话会出现在这里。',
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                color: tokens.color('sub'),
              ),
            ),
          )
        else
          for (final summary in summaries) _row(context, tokens, summary),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    AppTokenSet tokens,
    ChatSessionSummary summary,
  ) {
    return InkWell(
      onTap: () {
        Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => ChatArchiveViewPage(summary: summary),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    summary.title,
                    style: TextStyle(
                      fontSize: AppFontScale.rowTitle.size,
                      color: tokens.color('text'),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${summary.messageCount} 条 · '
                    '${formatArchiveTime(summary.updatedAt)}',
                    style: TextStyle(
                      fontSize: AppFontScale.bodySmall.size,
                      color: tokens.color('sub'),
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: tokens.color('sub')),
          ],
        ),
      ),
    );
  }
}
