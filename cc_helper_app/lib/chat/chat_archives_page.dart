// ============================================================================
// chat/chat_archives_page.dart —— 已归档的话题（列表；只读查看 + 逐项删除入口）
// ----------------------------------------------------------------------------
// 依据：审阅报告 P1-8（对话体验：多会话 + 上下文裁剪可见化）
//       + PA-0C-gap Q2（归档不设硬上限，超过 50 个时在列表页顶部提示，拍板项 E）
//       + PA-0C-gap Q3（归档列表页提供删除入口，走强确认；查看页保持纯只读）。
//
//
// · 本页列出归档摘要（标题 / 条数 / 时间）；点一行进 [ChatArchiveViewPage]
//   只读查看；行尾提供「删除」入口（强确认 → 删索引行与归档键 → 刷新列表），
//   查看页不加删除入口（拍板项 D）；
// · PA-3A 备份最多取最近 10 个归档话题。超出归档键体积上限时，
//   从最旧话题起整项裁剪，并在设置页的备份结果中提示。
// · 归档不设硬上限，超过 [kArchiveCountHintThreshold]（50）个时在顶部补充
//   提示行（拍板项 E），只提示、不阻断归档与删除、不自动删除任何数据；
// · 索引读不出来 → 如实报错，不伪装成「没有归档」。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../island/island_page.dart';
import '../agent/chat_history.dart';
import '../agent/data_repositories.dart';
import '../settings/settings_widgets.dart';
import '../tokens/app_tokens.dart';
import 'chat_archive_view_page.dart';
import 'chat_controller.dart';
import 'experience_retention.dart';
import '../storage/change_signal.dart';
import 'voice_playback_service.dart';

/// 删除已归档话题的强确认标题（PA-0C-gap · Q3）。
const String kDeleteArchiveTitle = '要删除这个已归档的话题吗？';

/// 删除已归档话题的强确认范围说明（**写清受影响与不受影响项**；OV-6）。
const List<String> kDeleteArchiveScopeLines = <String>[
  '会被删除：这个话题的全部归档消息记录。删除后不可恢复。',
  '不会被删掉：当前对话、其他已归档的话题与业务数据。',
];

/// 删除已归档话题的强确认按钮文案（**必须写明对象**）。
const String kDeleteArchiveConfirmLabel = '删除归档话题';

/// 归档列表页顶部「数量较多」提示阈值（PA-0C-gap · Q2：超过 50 个时提示，不设硬上限）。
const int kArchiveCountHintThreshold = 50;

/// 构造归档数超过 [kArchiveCountHintThreshold] 时的顶部提示文案（拍板项 E）。
String buildArchiveCountHintText(int count) {
  return '已归档 $count 个话题（超过 $kArchiveCountHintThreshold 个）。'
      '归档不设上限，全部只读留存本机；不需要的可逐个删除。';
}

/// 归档时间格式化（`yyyy-MM-dd HH:mm`；本地时间，不依赖 intl）。
String formatArchiveTime(DateTime time) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${time.year}-${two(time.month)}-${two(time.day)} '
      '${two(time.hour)}:${two(time.minute)}';
}

/// 已归档的话题列表页。
class ChatArchivesPage extends ConsumerStatefulWidget {
  /// 构造归档列表页。
  const ChatArchivesPage({super.key});

  @override
  ConsumerState<ChatArchivesPage> createState() => _ChatArchivesPageState();
}

class _ChatArchivesPageState extends ConsumerState<ChatArchivesPage> {
  bool _busy = false;
  String? _feedbackText;
  bool _feedbackDanger = false;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final archives = ref.watch(chatArchivesProvider);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: const SettingsTopBar(title: '已归档的话题'),
      body: SafeArea(
        child: archives.when(
          data: (summaries) => _body(context, tokens, summaries),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (Object error, StackTrace stack) => _failure(tokens),
        ),
      ),
    );
  }

  Widget _failure(AppTokenSet tokens) {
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
          '归档话题只读。备份最多取最近 10 个归档话题，每个最多取最近 500 条。'
          '合计超过 512 KiB 时，从最旧的话题起整项略过，备份结果会提示。',
          style: TextStyle(
            fontSize: AppFontScale.bodySmall.size,
            color: tokens.color('sub'),
          ),
        ),
        if (summaries.length > kArchiveCountHintThreshold) ...<Widget>[
          const SizedBox(height: 8),
          Container(
            key: const Key('chat-archives-count-hint'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: tokens.color('warn-bg'),
              borderRadius: BorderRadius.all(tokens.radius('r-sm')),
            ),
            child: Text(
              buildArchiveCountHintText(summaries.length),
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                height: AppFontScale.bodySmall.lineHeight,
                color: tokens.color('warn'),
              ),
            ),
          ),
        ],
        if (_feedbackText != null) ...<Widget>[
          const SizedBox(height: 8),
          SettingsNoteText(
            key: const Key('chat-archives-feedback'),
            text: _feedbackText!,
            danger: _feedbackDanger,
          ),
        ],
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
    return Row(
      children: <Widget>[
        Expanded(
          child: InkWell(
            onTap: _busy
                ? null
                : () {
                    Navigator.of(context).push<void>(
                      IslandRoute<void>(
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
          ),
        ),
        TextButton(
          key: ValueKey<String>('archive-delete-${summary.id}'),
          onPressed: _busy ? null : () => _deleteArchive(summary),
          style: TextButton.styleFrom(
            foregroundColor: tokens.color('danger'),
            minimumSize: const Size(44, 48),
            padding: const EdgeInsets.symmetric(horizontal: 12),
          ),
          child: const Text('删除'),
        ),
      ],
    );
  }

  /// 删除指定已归档话题（强确认 → 删索引行与归档键 → 刷新列表）。
  ///
  /// ⚠️ 取消 = 什么都不做；删键失败但索引已摘行时同样刷新列表并如实报错
  ///   （不假报成功，也不让已从索引移除的条目滞留在界面上）。
  Future<void> _deleteArchive(ChatSessionSummary summary) async {
    if (_busy) return;
    final confirmed = await showStrongConfirm(
      context,
      title: kDeleteArchiveTitle,
      scopeLines: kDeleteArchiveScopeLines,
      confirmLabel: kDeleteArchiveConfirmLabel,
    );
    if (!mounted || !confirmed) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final source = ref.read(chatHistoryProvider);
    setState(() {
      _busy = true;
      _feedbackText = null;
      _feedbackDanger = false;
    });
    String feedbackText;
    var feedbackDanger = false;
    try {
      if (source case final ChatHistoryArchiveDeleter deleter) {
        final playback = ref.read(voicePlaybackServiceProvider);
        final voices = <String>[];
        if (source case final ChatHistoryArchiver archiver) {
          try {
            final entries = await archiver.loadArchive(summary.id);
            voices.addAll(
              entries
                  .where((item) => item.voiceStatus != null)
                  .map((item) => item.id),
            );
          } on ToolReadException {
            // 损坏的归档仍允许删除，无法确定归属的录音可从设置清理。
            feedbackDanger = true;
          }
        }
        if (source is PersistedChatHistorySource) {
          if (!mounted) return;
          final db = ref.read(storageSessionProvider).service;
          final choice = await experienceChoice(
            context,
            db,
            archive: summary.id,
          );
          if (!mounted) return;
          if (!choice.proceed) {
            setState(() => _busy = false);
            return;
          }
          await source.deleteArchive(
            summary.id,
            experienceDecision: choice.decision,
          );
          db.changeSignal.emit(StorageChangeScope.personalMemory);
        } else {
          await deleter.deleteArchive(summary.id);
        }
        for (final id in voices) {
          if (!await playback.remove(id)) feedbackDanger = true;
        }
        feedbackText = feedbackDanger ? '已删除归档话题，请在设置中清理残留的语音缓存。' : '已删除归档话题。';
      } else {
        throw const ToolReadException('归档删除不可用。');
      }
    } on ToolReadException catch (error) {
      feedbackText = error.reason;
      feedbackDanger = true;
    } on Object {
      feedbackText = '删除归档没完成。';
      feedbackDanger = true;
    }
    _invalidateArchives(container);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _feedbackText = feedbackText;
      _feedbackDanger = feedbackDanger;
    });
  }

  void _invalidateArchives(ProviderContainer container) {
    if (mounted) {
      ref.invalidate(chatArchivesProvider);
      return;
    }
    try {
      container.invalidate(chatArchivesProvider);
    } on StateError {
      // 容器已释放 → 列表与设置页均已不在，无需刷新。
    }
  }
}
