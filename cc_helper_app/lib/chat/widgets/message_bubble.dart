// ============================================================================
// chat/widgets/message_bubble.dart —— 消息气泡（用户 / agent）
// ----------------------------------------------------------------------------
// 依据：docs/design/design-spec.md §2.2（消息气泡 / 发送失败态 / 排队态）
//       + requirements/agent-chat.md §2.1（长按复制 = 系统文本选择菜单）
//       + 方向 C 重排（AD-046 §四④：design-spec §2.2 头像/时间戳行被 C 覆盖
//         —— 对话页**无头像**、每条 micro 时间戳改**居中分割行**（页面层））
//
// 【纪律】
//   · **长按复制走系统文本选择菜单**（`SelectableText` → 平台选择工具栏），
//     **不自绘 sheet**（AD-012 ⑨；原型里的复制 sheet 只是演示件）；
//   · 失败态**不整泡变红**（设计规范 §2.2）：16dp 感叹图标 + 下方文字动作行；
//   · 排队态 = 气泡下方 micro 胶囊「排队中」；放弃态 = 胶囊「已放弃」；
//   · 状态**不只靠颜色**（V9）→ 每处都带文字；正文使用 `body` 字阶。
//   · 带附件的用户消息：正文上方一行**紧凑附件行**（缩略图 / 类型图标 +
//     文件名）；缓存文件已被系统清掉 → 只显示文件名（第二层契约）。
//   · 方向 C 形态：agent = 整块浅灰 block 卡（r-blk 20、无头像、通栏）；
//     用户 = 蓝底泡（r-blk 20、右下 8）；颜色随真源 C 词汇。
// ============================================================================

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../tokens/app_tokens.dart';
import '../../settings/model_calls.dart';
import '../../settings/model_pool_page.dart' show ModelCallsPage;
import '../../widgets/line_icons.dart';
import '../attachment.dart';
import '../attachment_rules.dart';
import '../chat_state.dart';
import '../composer_rules.dart' show kMaxInputChars;
import '../voice_playback_service.dart';
import 'attachment_widgets.dart';

export 'attachment_widgets.dart' show AttachmentThumb, attachmentTypeIcon;

String _visibleMessageText(String value) => value.replaceAll('**', '');

/// 单条消息气泡。
class MessageBubble extends StatelessWidget {
  /// 构造消息气泡。
  const MessageBubble({
    super.key,
    required this.entry,
    this.onRetry,
    this.onAbandon,
    this.voicePlayback,
  });

  /// 消息条目。
  final ChatEntry entry;

  /// 重试回调（仅失败态）。
  final VoidCallback? onRetry;

  /// 放弃回调（仅失败态）。
  final VoidCallback? onAbandon;

  /// 本机语音回放服务。
  final VoicePlaybackService? voicePlayback;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final isUser = entry.role == ChatRole.user;
    final isVoiceUser = isUser && entry.voiceStatus != null;
    final hasBubble = isUser && !isVoiceUser;
    final foreground = tokens.color(hasBubble ? 'on-user' : 'text');
    final failed = entry.status == ChatStatus.failed;
    final voicePending = entry.voiceStatus == VoiceMessageStatus.processing;
    final voiceFailed = entry.voiceStatus == VoiceMessageStatus.failed;
    final pureAttachment =
        isUser &&
        entry.attachments.isNotEmpty &&
        entry.text == attachmentMessagePlaceholder(entry.attachments);
    final imageTiles = <AttachmentImageTile>[
      if (isUser)
        for (final (index, attachment) in entry.attachments.indexed)
          if (attachment.isImage())
            AttachmentImageTile(index: index, attachment: attachment),
    ];
    final files = <(int, ChatAttachment)>[
      if (isUser)
        for (final (index, attachment) in entry.attachments.indexed)
          if (!attachment.isImage()) (index, attachment),
    ];

    // 用户消息使用原型深色气泡；语音消息使用独立语音面；助手保持无底回复。
    final bubble = LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 300.0;
        final maxWidth = isVoiceUser || entry.attachments.isNotEmpty
            ? math.min(available * 0.88, 360.0)
            : available;
        return Container(
          constraints: isUser ? BoxConstraints(maxWidth: maxWidth) : null,
          width: isUser ? null : double.infinity,
          padding: hasBubble
              ? const EdgeInsets.symmetric(horizontal: 14, vertical: 12)
              : EdgeInsets.zero,
          decoration: BoxDecoration(
            color: hasBubble ? tokens.color('user') : null,
            borderRadius: isUser
                ? BorderRadius.only(
                    topLeft: tokens.radius('r-blk'),
                    topRight: tokens.radius('r-blk'),
                    bottomLeft: tokens.radius('r-blk'),
                    bottomRight: tokens.radius('r-tail'),
                  )
                : BorderRadius.zero,
          ),
          child: Stack(
            children: <Widget>[
              Padding(
                padding: EdgeInsets.only(right: failed ? 20 : 0),
                child: Column(
                  crossAxisAlignment: isVoiceUser
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    // 图片网格（单图更大，多图 2/3 列）+ 文件卡；点图片全屏预览。
                    if (imageTiles.isNotEmpty) ...<Widget>[
                      AttachmentImageGrid(
                        tiles: imageTiles,
                        onTap: (position) => openAttachmentPreview(
                          context,
                          images: <ChatAttachment>[
                            for (final tile in imageTiles) tile.attachment,
                          ],
                          initialIndex: position,
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    for (final (index, attachment) in files) ...<Widget>[
                      MessageFileCard(
                        attachment: attachment,
                        foreground: foreground,
                        titleKey: Key('chat-attachment-row-$index'),
                        detailKey: Key('chat-attachment-row-detail-$index'),
                      ),
                      const SizedBox(height: 6),
                    ],
                    if (entry.voiceStatus != null)
                      _VoiceMessagePanel(
                        key: ValueKey(entry.id),
                        entry: entry,
                        service: voicePlayback,
                        foreground: tokens.color('on-voice'),
                        pending: voicePending,
                        failed: voiceFailed,
                      )
                    else if (!pureAttachment)
                      SelectableText(
                        isUser ? entry.text : _visibleMessageText(entry.text),
                        style: TextStyle(
                          fontSize: AppFontScale.body.size,
                          height: AppFontScale.body.lineHeight,
                          color: foreground,
                        ),
                      ),
                  ],
                ),
              ),
              if (failed)
                Positioned(
                  top: 0,
                  right: 0,
                  child: LineIcon(
                    'alert',
                    size: 16,
                    color: hasBubble ? foreground : tokens.color('danger'),
                  ),
                ),
            ],
          ),
        );
      },
    );

    final body = Column(
      crossAxisAlignment: isUser
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: <Widget>[
        bubble,
        if (isUser)
          ValueListenableBuilder<List<ModelCall>>(
            valueListenable: modelCalls,
            builder: (context, calls, _) {
              if (!calls.any((call) => call.operationId == entry.id)) {
                return const SizedBox.shrink();
              }
              return TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => ModelCallsPage(operationId: entry.id),
                  ),
                ),
                child: const Text('调用详情'),
              );
            },
          ),
        if (entry.reason != null && failed)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              entry.reason!,
              textAlign: isUser ? TextAlign.right : TextAlign.left,
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                height: AppFontScale.bodySmall.lineHeight,
                color: tokens.color('danger'),
              ),
            ),
          ),
        if (voiceFailed)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              entry.text.isEmpty
                  ? '请再按住说一次。'
                  : entry.text.runes.length > kMaxInputChars
                  ? '请缩短文字后再发送。'
                  : '请核对记录后重新发送。',
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                color: tokens.color('sub'),
              ),
            ),
          ),
        if (failed)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: _actionRow(context, tokens),
          ),
        if (entry.status == ChatStatus.queued && !isVoiceUser)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: _pill(context, tokens, '排队中'),
          ),
        if (entry.status == ChatStatus.abandoned)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: _pill(context, tokens, '已放弃'),
          ),
        // ⚠️ 方向 C：每条气泡不再带 micro 时间戳——时间呈**居中分割行**，
        //   由页面层按天插入（chat_page.dart `chatDayDividerLabel`；AD-046 §四④）。
      ],
    );

    if (pureAttachment) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            Flexible(
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                label: '附件：${attachmentSummaryLabel(entry.attachments)}',
                child: body,
              ),
            ),
          ],
        ),
      );
    }

    if (isUser) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[Flexible(child: body)],
        ),
      );
    }

    // Assistant messages occupy the available width like the prototype reply card.
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: body);
  }

  /// 失败态的动作行（「重试」/「放弃」，热区 ≥44dp）。
  Widget _actionRow(BuildContext context, AppTokenSet tokens) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (entry.voiceStatus != VoiceMessageStatus.failed) ...<Widget>[
          _textAction(
            context,
            tokens,
            '重试',
            tokens.color('green'),
            onRetry,
            actionKey: const Key('chat-retry-button'),
          ),
          const SizedBox(width: 12),
        ],
        _textAction(
          context,
          tokens,
          '放弃',
          tokens.color('sub'),
          onAbandon,
          actionKey: const Key('chat-abandon-button'),
        ),
      ],
    );
  }

  /// 文本动作钮。
  Widget _textAction(
    BuildContext context,
    AppTokenSet tokens,
    String label,
    Color color,
    VoidCallback? onPressed, {
    Key? actionKey,
  }) {
    return InkWell(
      key: actionKey,
      onTap: onPressed,
      borderRadius: BorderRadius.all(tokens.radius('r-xs')),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: AppFontScale.action.size,
              fontWeight: AppFontScale.action.weight,
              height: AppFontScale.action.lineHeight,
              color: color,
            ),
          ),
        ),
      ),
    );
  }

  /// 状态胶囊（排队中 / 已放弃）。
  Widget _pill(BuildContext context, AppTokenSet tokens, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: tokens.color('block'),
        borderRadius: BorderRadius.all(tokens.radius('r-pill')),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: AppFontScale.micro.size,
          fontWeight: AppFontScale.micro.weight,
          height: AppFontScale.micro.lineHeight,
          color: tokens.color('text'),
        ),
      ),
    );
  }
}

/// 语音消息面：短按播放，长按 0.5 秒弹「转文字」，选中后才展开转写。
class _VoiceMessagePanel extends StatefulWidget {
  const _VoiceMessagePanel({
    super.key,
    required this.entry,
    required this.service,
    required this.foreground,
    required this.pending,
    required this.failed,
  });

  final ChatEntry entry;
  final VoicePlaybackService? service;
  final Color foreground;
  final bool pending;
  final bool failed;

  @override
  State<_VoiceMessagePanel> createState() => _VoiceMessagePanelState();
}

class _VoiceMessagePanelState extends State<_VoiceMessagePanel> {
  bool _showTranscript = false;

  int get _seconds => math.max(
    1,
    ((widget.entry.voiceDuration?.inMilliseconds ?? 0) / 1000).ceil(),
  );

  Future<void> _openTranscribeMenu(BuildContext buttonContext) async {
    if (widget.entry.text.isEmpty) return;
    final box = buttonContext.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;
    final origin = box.localToGlobal(Offset.zero, ancestor: overlay);
    final top = origin.dy > MediaQuery.paddingOf(context).top + 65
        ? origin.dy - 59
        : origin.dy + box.size.height + 8;
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final selected = await showMenu<bool>(
      context: context,
      position: RelativeRect.fromSize(
        Rect.fromLTWH(origin.dx + box.size.width - 86, top, 86, 50),
        overlay.size,
      ),
      color: tokens.color('card'),
      constraints: const BoxConstraints(minWidth: 86, maxWidth: 86),
      menuPadding: const EdgeInsets.all(5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(color: tokens.color('line')),
      ),
      items: [
        PopupMenuItem<bool>(
          key: Key('chat-voice-transcribe-menu-${widget.entry.id}'),
          value: true,
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: const Text('转文字', style: TextStyle(fontSize: 13)),
        ),
      ],
    );
    if (!mounted || selected != true || _showTranscript) return;
    final position = Scrollable.maybeOf(context)?.position;
    final atBottom = position != null && position.extentAfter < 0.5;
    setState(() => _showTranscript = true);
    // 展开转写会增高消息。只在原本贴底时跟随，避免打断历史阅读。
    if (atBottom) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || position.isScrollingNotifier.value) return;
        position.jumpTo(position.maxScrollExtent);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final service = widget.service;
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Column(
      key: Key('chat-voice-unit-${entry.id}'),
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        ListenableBuilder(
          listenable: Listenable.merge([
            service?.playingEntryId,
            service?.cacheRevision,
          ]),
          builder: (context, _) {
            final available = service?.hasAudio(entry.id) ?? false;
            final playing = service?.playingEntryId.value == entry.id;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Builder(
                  builder: (buttonContext) => Semantics(
                    label: '${playing ? '暂停' : '播放'}$_seconds秒语音',
                    button: true,
                    enabled: available,
                    onLongPressHint: entry.text.isEmpty ? null : '转文字',
                    child: GestureDetector(
                      key: Key('chat-voice-play-${entry.id}'),
                      behavior: HitTestBehavior.opaque,
                      onTap: available ? () => service!.toggle(entry.id) : null,
                      onLongPress: entry.text.isEmpty
                          ? null
                          : () => _openTranscribeMenu(buttonContext),
                      child: ExcludeSemantics(
                        child: _bubble(tokens, playing, available),
                      ),
                    ),
                  ),
                ),
                if (!available && !widget.pending)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '本机没有这条语音的录音',
                      key: Key('chat-voice-unavailable-${entry.id}'),
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.color('sub'),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        if (!widget.pending && widget.failed && entry.text.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '语音未能处理',
              key: const Key('chat-voice-failed'),
              style: TextStyle(fontSize: 13, color: tokens.color('sub')),
            ),
          )
        else if (_showTranscript || widget.failed)
          Container(
            constraints: const BoxConstraints(maxWidth: 276),
            margin: const EdgeInsets.only(top: 9),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            decoration: BoxDecoration(
              color: tokens.color('card'),
              borderRadius: const BorderRadius.all(Radius.circular(15))
                  .copyWith(topRight: const Radius.circular(5)),
            ),
            child: SelectableText(
              entry.text,
              key: Key('chat-voice-transcript-${entry.id}'),
              style: TextStyle(
                fontSize: 13,
                height: 1.8,
                color: tokens.color('text'),
              ),
            ),
          ),
      ],
    );
  }

  Widget _bubble(AppTokenSet tokens, bool playing, bool available) {
    final id = widget.entry.id;
    final short = _seconds <= 10;
    final ink = widget.foreground;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          key: Key('chat-voice-playback-row-$id'),
          width: short ? 180 : 224,
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
          decoration: BoxDecoration(
            color: tokens.color('voice'),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(17),
              topRight: Radius.circular(17),
              bottomLeft: Radius.circular(17),
              bottomRight: Radius.circular(5),
            ),
          ),
          child: Row(
            children: [
              Icon(
                playing ? Icons.pause : Icons.play_arrow,
                size: 20,
                color: available ? ink : ink.withValues(alpha: .45),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: StreamBuilder<Duration>(
                  stream: widget.service?.positionsFor(id),
                  builder: (context, snapshot) {
                    final elapsed = snapshot.data?.inMilliseconds ?? 0;
                    final duration =
                        widget.entry.voiceDuration?.inMilliseconds ?? 0;
                    final progress = playing && duration > 0
                        ? elapsed / duration
                        : 0.0;
                    return CustomPaint(
                      size: const Size(double.infinity, 28),
                      painter: _VoiceWave(ink, short ? 12 : 16, progress),
                    );
                  },
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '$_seconds″',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: ink,
                ),
              ),
            ],
          ),
        ),
        if (playing)
          for (final (left, bottom, size, alpha) in const [
            (-18.0, -7.0, 5.0, .85),
            (-25.0, -7.0, 4.0, .55),
            (-11.0, -13.0, 3.0, .4),
          ])
            Positioned(
              left: left,
              bottom: bottom,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: tokens.color('voice-accent').withValues(alpha: alpha),
                ),
              ),
            ),
      ],
    );
  }
}

class _VoiceWave extends CustomPainter {
  const _VoiceWave(this.ink, this.count, this.progress);
  final Color ink;
  final int count;
  final double progress;
  static const _bars = [
    7,
    12,
    19,
    10,
    25,
    16,
    11,
    22,
    27,
    16,
    7,
    13,
    23,
    18,
    10,
    20,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < count; i++) {
      paint.color = ink.withValues(alpha: i / count < progress ? .35 : .8);
      final x = 1 + (size.width - 2) * i / (count - 1);
      final y = (size.height - _bars[i]) / 2 + 1;
      canvas.drawLine(Offset(x, y), Offset(x, size.height - y), paint);
    }
  }

  @override
  bool shouldRepaint(_VoiceWave oldDelegate) =>
      oldDelegate.ink != ink ||
      oldDelegate.count != count ||
      oldDelegate.progress != progress;
}
