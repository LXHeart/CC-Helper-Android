// ============================================================================
// chat/chat_archive_view_page.dart —— 已归档话题的只读查看页
// ----------------------------------------------------------------------------
// 依据：审阅报告 P1-8（对话体验：多会话 + 上下文裁剪可见化）。
//
//
// · 只读：没有输入区、没有重试 / 放弃、没有卡片动作 —— 归档条目是历史
// 快照（`historySnapshot`），卡片上的可执行控件已剥离；
// · 读不出来 → 如实报错（不伪装成空话题）；归档不存在 → 同样如实报错；
// · 顶部横幅写明「只读」并给「回到当前对话」（pop 回列表；列表再返回
// 即回到设置页 / 对话页，当前会话不受影响）。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/cards.dart';
import '../agent/chat_history.dart';
import '../agent/data_repositories.dart';
import '../agent/domain_models.dart';
import '../notify/review_runtime.dart';
import '../settings/settings_widgets.dart';
import '../tokens/app_tokens.dart';
import 'attachment.dart';
import 'chat_controller.dart';
import 'voice_playback_service.dart';
import 'chat_state.dart';
import 'widgets/message_bubble.dart';
import 'widgets/result_card.dart';

/// 已归档话题的只读查看页。
class ChatArchiveViewPage extends ConsumerStatefulWidget {
  /// 构造只读查看页。
  const ChatArchiveViewPage({super.key, required this.summary});

  /// 归档摘要（列表页传过来；条目正文现读归档键）。
  final ChatSessionSummary summary;

  @override
  ConsumerState<ChatArchiveViewPage> createState() =>
      _ChatArchiveViewPageState();
}

class _ChatArchiveViewPageState extends ConsumerState<ChatArchiveViewPage> {
  late final Future<List<ChatHistoryEntry>> _entriesFuture;

  @override
  void initState() {
    super.initState();
    _entriesFuture = _loadEntries();
  }

  Future<List<ChatHistoryEntry>> _loadEntries() async {
    final source = ref.read(chatHistoryProvider);
    if (source case final ChatHistoryArchiver archiver) {
      final playback = ref.read(voicePlaybackServiceProvider);
      final review = ref.read(proactiveReviewProvider);
      final entries = <ChatHistoryEntry>[];
      for (final item in await archiver.loadArchive(widget.summary.id)) {
        final revision = item.proactiveDerived ? item.memorySource : null;
        if (revision == null || await review.sourceStillAuthorized(revision)) {
          entries.add(item);
        }
      }
      final voices = entries.where((item) => item.voiceStatus != null);
      if (voices.isNotEmpty) {
        await playback.restore(voices.map((item) => item.id));
      }
      return entries;
    }
    throw const ToolReadException('已归档的话题读不出来。');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: SettingsTopBar(title: widget.summary.title),
      body: SafeArea(
        child: FutureBuilder<List<ChatHistoryEntry>>(
          future: _entriesFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            final error = snapshot.error;
            if (error != null) {
              return _failure(tokens, error);
            }
            final entries = snapshot.data ?? const <ChatHistoryEntry>[];
            if (entries.isEmpty) {
              return _failure(tokens, const ToolReadException('这个话题没有消息。'));
            }
            return Column(
              children: <Widget>[
                _readOnlyBanner(context, tokens),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                    itemCount: entries.length,
                    itemBuilder: (context, index) {
                      final card = entries[index].card;
                      if (card != null && card.module == CardModule.briefing) {
                        return ResultCard(card: card);
                      }
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: MessageBubble(
                          entry: _toViewEntry(entries[index]),
                          voicePlayback: ref.read(voicePlaybackServiceProvider),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _readOnlyBanner(BuildContext context, AppTokenSet tokens) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: tokens.color('block'),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              '这是已归档的话题，只读。共 ${widget.summary.messageCount} 条。',
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                color: tokens.color('sub'),
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('回到当前对话'),
          ),
        ],
      ),
    );
  }

  Widget _failure(AppTokenSet tokens, Object error) {
    final message = error is ToolReadException ? error.reason : '已归档的话题读不出来。';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(message, style: TextStyle(color: tokens.color('text'))),
            TextButton(
              onPressed: () {
                setState(() {
                  _entriesFuture = _loadEntries();
                });
              },
              child: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }

  /// 归档条目 → 只读查看条目（**全部 done 态**：没有重试 / 放弃，没有
  /// 可执行卡片；语音中断的条目只留文字，不挂失败动作）。
  ChatEntry _toViewEntry(ChatHistoryEntry item) {
    return ChatEntry(
      id: item.id,
      role: item.role == 'user' ? ChatRole.user : ChatRole.agent,
      text: item.text,
      status: ChatStatus.done,
      createdAt: item.createdAt,
      card: item.card?.historySnapshot(),
      historyReadOnly: item.card != null,
      notesDerived: item.notesDerived,
      memoryDerived: item.memoryDerived,
      source: item.voiceStatus != null
          ? RecordSource.voice
          : RecordSource.manual,
      voiceDuration: item.voiceDurationMs == null
          ? null
          : Duration(milliseconds: item.voiceDurationMs!),
      voiceStatus: switch (item.voiceStatus) {
        'ready' => VoiceMessageStatus.ready,
        'processing' || 'failed' => VoiceMessageStatus.failed,
        _ => null,
      },
      attachments: <ChatAttachment>[
        for (final attachment in item.attachments)
          ChatAttachment.fromJson(attachment),
      ],
    );
  }
}
