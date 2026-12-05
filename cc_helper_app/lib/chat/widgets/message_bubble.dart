// ============================================================================
// chat/widgets/message_bubble.dart —— 消息气泡（用户 / agent）
// ----------------------------------------------------------------------------
// 依据：docs/design/design-spec.md §2.2（消息气泡 / 发送失败态 / 排队态）
//       + requirements/agent-chat.md §2.1（长按复制 = 系统文本选择菜单）
//
// 【纪律】
//   · **长按复制走系统文本选择菜单**（`SelectableText` → 平台选择工具栏），
//     **不自绘 sheet**（AD-012 ⑨；原型里的复制 sheet 只是演示件）；
//   · 失败态**不整泡变红**（设计规范 §2.2）：16dp 感叹图标 + 下方文字动作行；
//   · 排队态 = 气泡下方 micro 胶囊「排队中」；放弃态 = 胶囊「已放弃」；
//   · 状态**不只靠颜色**（V9）→ 每处都带文字；正文使用 `body` 字阶。
//   · 带附件的用户消息：正文上方一行**紧凑附件行**（缩略图 / 类型图标 +
//     文件名）；缓存文件已被系统清掉 → 只显示文件名（第二层契约）。
// ============================================================================

import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../tokens/app_tokens.dart';
import '../attachment.dart';
import '../capsule_state.dart';
import '../chat_state.dart';
import '../composer_rules.dart' show kMaxInputChars;

/// 附件类型图标（缩略图不可用时的替代；文本类附件本来就没有缩略图）。
IconData attachmentTypeIcon(ChatAttachment attachment) {
  return switch (attachment.kind) {
    AttachmentKind.image => Icons.image_outlined,
    AttachmentKind.pdf => Icons.picture_as_pdf_outlined,
    _ => Icons.description_outlined,
  };
}

/// 附件缩略图（输入区附件条与消息气泡共用）。
///
/// · 图片 → 图片本身；PDF → 首页；
/// · 文本类没有缩略图 → 类型图标；
/// · 缓存文件已不在（系统清过缓存）或解码失败 → [fallbackToIcon] 为 true
///   时退回类型图标，为 false 时**不占位**（气泡据此只显示文件名）。
///
/// ⚠️ 只读 `cacheDir/attachments/` 里的本地产物，**不出网**；按 [size]
///   解码（`cacheWidth` / `cacheHeight`），不把原图整个读进内存。
class AttachmentThumb extends StatelessWidget {
  /// 构造缩略图。
  const AttachmentThumb({
    super.key,
    required this.attachment,
    this.size = 40,
    this.fallbackToIcon = true,
  });

  /// 附件元数据。
  final ChatAttachment attachment;

  /// 边长（正方形）。
  final double size;

  /// 缩略图不可用时是否退回类型图标（false = 不占位）。
  final bool fallbackToIcon;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final textual = attachment.isTextual();
    final fileExists = attachmentThumbFileExists(attachment);
    if (fileExists) {
      // 按显示尺寸 × 屏幕密度解码（原图 1500px 级，整张解码占内存）。
      final pixels = (size * MediaQuery.devicePixelRatioOf(context)).ceil();
      final file = File(attachmentThumbPath(attachment)!);
      return ClipRRect(
        key: const Key('attachment-thumb'),
        borderRadius: BorderRadius.all(tokens.radius('r-xs')),
        child: Image.file(
          file,
          width: size,
          height: size,
          fit: BoxFit.cover,
          cacheWidth: pixels,
          cacheHeight: pixels,
          excludeFromSemantics: true,
          errorBuilder: (context, error, stackTrace) =>
              _icon(tokens, fallbackToIcon),
        ),
      );
    }
    // 图片 / PDF 的文件已丢失：气泡里只留文件名，不占位。
    if (!textual && !fallbackToIcon) return const SizedBox.shrink();
    return _icon(tokens, true);
  }

  Widget _icon(AppTokenSet tokens, bool show) {
    if (!show) return const SizedBox.shrink();
    return Container(
      key: const Key('attachment-type-icon'),
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tokens.color('tag-bg'),
        borderRadius: BorderRadius.all(tokens.radius('r-xs')),
      ),
      child: Icon(
        attachmentTypeIcon(attachment),
        size: size * 0.55,
        color: tokens.color('primary-deep'),
      ),
    );
  }
}

/// 单条消息气泡。
class MessageBubble extends StatelessWidget {
  /// 构造消息气泡。
  const MessageBubble({
    super.key,
    required this.entry,
    required this.showAvatar,
    this.onRetry,
    this.onAbandon,
  });

  /// 消息条目。
  final ChatEntry entry;

  /// 是否显示 agent 头像（每组首条）。
  final bool showAvatar;

  /// 重试回调（仅失败态）。
  final VoidCallback? onRetry;

  /// 放弃回调（仅失败态）。
  final VoidCallback? onAbandon;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final isUser = entry.role == ChatRole.user;
    final failed = entry.status == ChatStatus.failed;
    final voicePending = entry.voiceStatus == VoiceMessageStatus.processing;
    final voiceFailed = entry.voiceStatus == VoiceMessageStatus.failed;

    // 气泡最大宽 = 内容宽 76%（上限 300dp）——design-spec §2.2。
    final bubble = LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 300.0;
        final maxWidth = math.min(available * 0.76, 300.0);
        return Container(
          constraints: BoxConstraints(maxWidth: maxWidth),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: tokens.color(isUser ? 'primary' : 'surface'),
            borderRadius: BorderRadius.only(
              topLeft: tokens.radius('r-md'),
              topRight: tokens.radius('r-md'),
              bottomLeft: tokens.radius(isUser ? 'r-md' : 'r-xs'),
              bottomRight: tokens.radius(isUser ? 'r-xs' : 'r-md'),
            ),
          ),
          child: Stack(
            children: <Widget>[
              Padding(
                padding: EdgeInsets.only(right: failed ? 20 : 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    // 带附件的用户消息：正文上方一行紧凑附件行（只显示元数据）。
                    if (entry.attachment case final attachment?) ...<Widget>[
                      _attachmentRow(tokens, attachment),
                      const SizedBox(height: 4),
                    ],
                    if (entry.voiceStatus != null) ...<Widget>[
                      _voiceHeader(tokens, isUser, voicePending),
                      const SizedBox(height: 6),
                    ],
                    if (voicePending || (voiceFailed && entry.text.isEmpty))
                      Text(
                        voicePending ? '正在转成文字…' : '语音未能处理',
                        key: Key(
                          voicePending
                              ? 'chat-voice-processing'
                              : 'chat-voice-failed',
                        ),
                        style: TextStyle(
                          fontSize: AppFontScale.bodySmall.size,
                          height: AppFontScale.bodySmall.lineHeight,
                          color: tokens.color(isUser ? 'chart-text' : 'text'),
                        ),
                      )
                    else
                      SelectableText(
                        entry.text,
                        style: TextStyle(
                          fontSize: AppFontScale.body.size,
                          height: AppFontScale.body.lineHeight,
                          color: tokens.color(isUser ? 'chart-text' : 'text'),
                        ),
                      ),
                  ],
                ),
              ),
              if (failed)
                Positioned(
                  top: 0,
                  right: 0,
                  child: Icon(
                    Icons.error_outline,
                    size: 16,
                    color: tokens.color('danger'),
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
        if (entry.reason != null && failed)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              entry.reason!,
              textAlign: isUser ? TextAlign.right : TextAlign.left,
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                height: AppFontScale.bodySmall.lineHeight,
                color: tokens.color('danger-deep'),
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
                color: tokens.color('text-sub'),
              ),
            ),
          ),
        if (failed)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: _actionRow(context, tokens),
          ),
        if (entry.status == ChatStatus.queued)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: _pill(context, tokens, '排队中'),
          ),
        if (entry.status == ChatStatus.abandoned)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: _pill(context, tokens, '已放弃'),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            _formatTime(entry.createdAt),
            style: TextStyle(
              fontSize: AppFontScale.micro.size,
              color: tokens.color('text-sub'),
            ),
          ),
        ),
      ],
    );

    if (isUser) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[Flexible(child: body)],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(width: 28, child: showAvatar ? _avatar(tokens) : null),
          const SizedBox(width: 8),
          Expanded(child: body),
        ],
      ),
    );
  }

  Widget _voiceHeader(AppTokenSet tokens, bool isUser, bool processing) {
    final color = tokens.color(isUser ? 'chart-text' : 'text');
    final seconds = math.max(
      1,
      ((entry.voiceDuration?.inMilliseconds ?? 0) / 1000).ceil(),
    );
    return Semantics(
      label: '语音，$seconds 秒${processing ? '，正在转成文字' : ''}',
      child: ExcludeSemantics(
        child: Row(
          key: const Key('chat-voice-message-header'),
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.graphic_eq, size: 22, color: color),
            const SizedBox(width: 6),
            Text(
              '$seconds″',
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 紧凑附件行：缩略图（图片 / PDF 首页）或类型图标 + 文件名。
  ///
  /// 缓存文件已被系统清掉 → 图片 / PDF **只显示文件名**（不占位）。
  Widget _attachmentRow(AppTokenSet tokens, ChatAttachment attachment) {
    final textual = attachment.isTextual();
    final showLeading = textual || attachmentThumbFileExists(attachment);
    return Row(
      key: const Key('chat-attachment-row'),
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        AttachmentThumb(
          attachment: attachment,
          size: 28,
          fallbackToIcon: textual,
        ),
        if (showLeading) const SizedBox(width: 6),
        Flexible(
          child: Text(
            attachment.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: AppFontScale.micro.size,
              height: AppFontScale.micro.lineHeight,
              color: tokens.color('chart-text'),
            ),
          ),
        ),
      ],
    );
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
            tokens.color('primary-deep'),
            onRetry,
            actionKey: const Key('chat-retry-button'),
          ),
          const SizedBox(width: 12),
        ],
        _textAction(
          context,
          tokens,
          '放弃',
          tokens.color('text-sub'),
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
        color: tokens.color('label-bg'),
        borderRadius: BorderRadius.all(tokens.radius('r-pill')),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: AppFontScale.micro.size,
          fontWeight: AppFontScale.micro.weight,
          height: AppFontScale.micro.lineHeight,
          color: tokens.color('label-fg'),
        ),
      ),
    );
  }

  /// agent 头像（28dp 圆，底 `--tag-bg`，glyph `--primary-deep`）。
  Widget _avatar(AppTokenSet tokens) {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: tokens.color('tag-bg'),
        shape: BoxShape.circle,
      ),
      child: Icon(
        Icons.notifications_none,
        size: 16,
        color: tokens.color('primary-deep'),
      ),
    );
  }

  /// 时间戳（`HH:mm`）。
  static String _formatTime(DateTime time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }
}
