// ============================================================================
// chat/widgets/attachment_composer_parts.dart —— 输入区附件面板与横向缩略条
// ----------------------------------------------------------------------------
// 原型结构：
//   · 附件面板：横排「相册 / 相机 / 文件」+ 可下滑的最近照片网格；
//   · 横向缩略条：图片缩略块、文件卡（名称 + 类型/大小）、右上角移除钮；
//   · 缺文件 / 缓存被清理时在缩略块上明确标「已失效」；
//   · 长 PDF 的截页说明与出网说明放在缩略条下方，不挤进缩略块。
// ============================================================================

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../tokens/app_tokens.dart';
import '../../widgets/line_icons.dart';
import '../attachment.dart';
import '../attachment_album.dart';
import '../attachment_rules.dart';
import '../capsule_state.dart';
import '../prompts.dart';
import 'attachment_widgets.dart';

/// 输入区上方的横向草稿缩略条。
class AttachmentDraftStrip extends StatelessWidget {
  /// 构造缩略条。
  const AttachmentDraftStrip({
    super.key,
    required this.drafts,
    required this.onRemove,
    required this.onPreview,
  });

  /// 草稿项（按选择顺序，含逐项失败卡）。
  final List<DraftAttachment> drafts;

  /// 移除某一项。
  final ValueChanged<String> onRemove;

  /// 点开图片预览。
  final ValueChanged<DraftAttachment> onPreview;

  @override
  Widget build(BuildContext context) {
    if (drafts.isEmpty) return const SizedBox.shrink();
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 360.0;
        final tileWidth = (width * 0.23).clamp(76.0, 96.0);
        final notes = <(String, String)>[
          for (final draft in drafts)
            if (_pageNote(draft.attachment) case final note?) (draft.id, note),
        ];
        return Column(
          key: const Key('chat-attachment-strip-wrap'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SingleChildScrollView(
              key: const Key('chat-attachment-strip'),
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (
                    var index = 0;
                    index < drafts.length;
                    index += 1
                  ) ...<Widget>[
                    if (index > 0) const SizedBox(width: 8),
                    _tileBox(context, tokens, drafts[index], tileWidth),
                  ],
                ],
              ),
            ),
            for (final (id, note) in notes)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  note,
                  key: Key('chat-attachment-note-$id'),
                  style: TextStyle(
                    fontSize: AppFontScale.bodySmall.size,
                    height: AppFontScale.bodySmall.lineHeight,
                    color: tokens.color('sub'),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                ChatCopy.attachmentEgressNote,
                key: const Key('chat-attachment-egress-note'),
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  height: AppFontScale.bodySmall.lineHeight,
                  color: tokens.color('sub'),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _tileBox(
    BuildContext context,
    AppTokenSet tokens,
    DraftAttachment draft,
    double width,
  ) {
    final attachment = draft.attachment;
    if (attachment != null && attachment.isImage()) {
      return SizedBox(
        width: width,
        height: width,
        child: _imageTile(context, tokens, draft, attachment),
      );
    }
    return ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: width,
        maxWidth: width,
        minHeight: width,
      ),
      child: attachment == null
          ? _failedTile(tokens, draft)
          : _fileTile(tokens, draft, attachment),
    );
  }

  Widget _imageTile(
    BuildContext context,
    AppTokenSet tokens,
    DraftAttachment draft,
    ChatAttachment attachment,
  ) {
    final intact = attachmentArtifactsPresent(attachment);
    final hasThumb = attachmentThumbFileExists(attachment);
    final pixels = (96 * MediaQuery.devicePixelRatioOf(context)).ceil();
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Semantics(
          button: true,
          label: intact ? '图片 ${attachment.name}' : '图片 ${attachment.name}，已失效',
          excludeSemantics: true,
          child: GestureDetector(
            key: Key('chat-attachment-bar-${draft.id}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => onPreview(draft),
            child: ClipRRect(
              borderRadius: BorderRadius.all(tokens.radius('r-md')),
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  if (hasThumb)
                    Image.file(
                      File(attachmentThumbPath(attachment)!),
                      fit: BoxFit.cover,
                      cacheWidth: pixels,
                      cacheHeight: pixels,
                      excludeFromSemantics: true,
                      errorBuilder: (context, error, stackTrace) =>
                          _imagePlaceholder(tokens),
                    )
                  else
                    _imagePlaceholder(tokens),
                  if (!intact)
                    Container(
                      key: Key('chat-attachment-missing-${draft.id}'),
                      color: tokens.color('user').withValues(alpha: 0.55),
                      alignment: Alignment.center,
                      child: Text(
                        '已失效',
                        style: TextStyle(
                          fontSize: AppFontScale.bodySmall.size,
                          fontWeight: FontWeight.w600,
                          color: tokens.color('on-user'),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        Positioned(top: 0, right: 0, child: _removeButton(tokens, draft)),
      ],
    );
  }

  Widget _imagePlaceholder(AppTokenSet tokens) {
    return Container(
      color: tokens.color('block'),
      alignment: Alignment.center,
      child: LineIcon('image', size: 24, color: tokens.color('sub')),
    );
  }

  Widget _fileTile(
    AppTokenSet tokens,
    DraftAttachment draft,
    ChatAttachment attachment,
  ) {
    final intact = attachmentArtifactsPresent(attachment);
    final detail = intact
        ? _draftFileDetail(attachment)
        : ChatCopy.attachmentFileMissing;
    return Container(
      key: Key('chat-attachment-bar-${draft.id}'),
      decoration: BoxDecoration(
        color: tokens.color('card'),
        borderRadius: BorderRadius.all(tokens.radius('r-md')),
        border: Border.all(color: tokens.color('line')),
      ),
      child: Stack(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                LineIcon(
                  attachmentTypeIcon(attachment),
                  size: 18,
                  color: tokens.color('sub'),
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: Text(
                    attachment.name,
                    key: Key('chat-attachment-name-${draft.id}'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppFontScale.bodySmall.size,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                      color: tokens.color('text'),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  key: Key('chat-attachment-detail-${draft.id}'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppFontScale.bodySmall.size,
                    color: tokens.color(intact ? 'sub' : 'danger'),
                  ),
                ),
              ],
            ),
          ),
          Positioned(top: 0, right: 0, child: _removeButton(tokens, draft)),
        ],
      ),
    );
  }

  Widget _failedTile(AppTokenSet tokens, DraftAttachment draft) {
    final failure = draft.failure;
    final title = (failure?.name?.isNotEmpty ?? false)
        ? failure!.name!
        : '附件未添加';
    final detail = failure?.message ?? ChatCopy.attachmentFailed;
    return Container(
      key: Key('chat-attachment-bar-${draft.id}'),
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      decoration: BoxDecoration(
        color: tokens.color('danger-bg'),
        borderRadius: BorderRadius.all(tokens.radius('r-md')),
        border: Border.all(
          color: tokens.color('danger').withValues(alpha: 0.35),
        ),
      ),
      child: Stack(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                LineIcon('info', size: 18, color: tokens.color('danger')),
                const SizedBox(height: 3),
                Text(
                  title,
                  key: Key('chat-attachment-name-${draft.id}'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppFontScale.bodySmall.size,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: tokens.color('danger'),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  key: Key('chat-attachment-detail-${draft.id}'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppFontScale.bodySmall.size,
                    height: 1.3,
                    color: tokens.color('danger'),
                  ),
                ),
              ],
            ),
          ),
          Positioned(top: 0, right: 0, child: _removeButton(tokens, draft)),
        ],
      ),
    );
  }

  Widget _removeButton(AppTokenSet tokens, DraftAttachment draft) {
    return Semantics(
      button: true,
      label: ChatCopy.attachmentRemove,
      child: GestureDetector(
        key: Key('chat-attachment-remove-${draft.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => onRemove(draft.id),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.only(top: 2, right: 2),
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: tokens.color('user').withValues(alpha: 0.72),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: LineIcon(
                    'close',
                    size: 14,
                    color: tokens.color('on-user'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String? _pageNote(ChatAttachment? attachment) {
    if (attachment == null || attachment.kind != AttachmentKind.pdf) {
      return null;
    }
    final total = attachmentPdfTotalPages(attachment);
    final kept = capAttachmentPages(attachment.pages).length;
    return total > kept ? attachmentPagesDroppedNote(total, kept) : null;
  }

  static String _draftFileDetail(ChatAttachment attachment) {
    final size = attachmentSizeLabel(attachment.bytes);
    final total = attachment.totalPages ?? attachment.pages.length;
    final kept = capAttachmentPages(attachment.pages).length;
    if (attachment.isPdf() && total > 0) {
      return total > kept ? '仅前 $kept 页' : 'PDF · $total 页';
    }
    return '${attachmentKindLabel(attachment)} · $size';
  }
}

/// 输入区上方的附件面板（相机 / 相册 / 文件 + 最近照片）。
class AttachmentPanel extends StatelessWidget {
  /// 构造附件面板。
  const AttachmentPanel({
    super.key,
    required this.usedImages,
    required this.imageLimit,
    required this.photoAccess,
    required this.recentPhotos,
    required this.hasMore,
    required this.selectedRecentIds,
    required this.loadingRecent,
    required this.recentError,
    required this.onCamera,
    required this.onAlbum,
    required this.onFile,
    required this.onOpenAlbum,
    required this.onToggleRecent,
    required this.onAllowPhotos,
    required this.onSystemPicker,
    required this.onOpenSettings,
    required this.onRetryRecent,
  });

  /// 已占用的图片配额。
  final int usedImages;

  /// 图片配额上限（9）。
  final int imageLimit;

  /// 相册授权状态（null = 还没查）。
  final PhotoAccessStatus? photoAccess;

  /// 已分页加载的最近照片。
  final List<DevicePhoto> recentPhotos;

  /// 原生相册仍有下一页。
  final bool hasMore;

  /// 已选中的最近照片 ID（按加入草稿的顺序）。
  final List<int> selectedRecentIds;

  /// 是否正在读取最近照片。
  final bool loadingRecent;

  /// 最近照片读取失败原因。
  final String? recentError;

  /// 面板动作：相机。
  final VoidCallback onCamera;

  /// 面板动作：相册。
  final VoidCallback onAlbum;

  /// 面板动作：文件。
  final VoidCallback onFile;

  /// 面板动作：照片区「全部」。
  final VoidCallback onOpenAlbum;

  /// 点选 / 取消最近照片。
  final ValueChanged<DevicePhoto> onToggleRecent;

  /// 面板照片区：申请相册权限。
  final VoidCallback onAllowPhotos;

  /// 面板照片区：改用系统照片选择器。
  final VoidCallback onSystemPicker;

  /// 面板照片区：去系统设置。
  final VoidCallback onOpenSettings;

  /// 面板照片区：重试读取最近照片。
  final VoidCallback onRetryRecent;

  @override
  Widget build(BuildContext context) {
    final tokens = PineTokens.of(Theme.of(context).brightness);
    return Container(
      key: const Key('chat-attachment-panel'),
      margin: const EdgeInsets.only(bottom: 8),
      constraints: const BoxConstraints(maxHeight: 380),
      decoration: BoxDecoration(
        color: tokens.color('card'),
        borderRadius: BorderRadius.all(tokens.radius('r-sm')),
        boxShadow: tokens.shadow('sh1'),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: [
                _action(
                  tokens,
                  key: const Key('attachment-action-album'),
                  icon: 'image',
                  label: ChatCopy.attachmentPanelAlbum,
                  onTap: onAlbum,
                ),
                _action(
                  tokens,
                  key: const Key('attachment-action-camera'),
                  icon: 'camera',
                  label: ChatCopy.attachmentPanelCamera,
                  onTap: onCamera,
                ),
                _action(
                  tokens,
                  key: const Key('attachment-action-file'),
                  icon: 'file',
                  label: ChatCopy.attachmentPanelFile,
                  onTap: onFile,
                ),
              ],
            ),
            Divider(height: 1, color: tokens.color('line')),
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 2,
                      children: <Widget>[
                        Text(
                          ChatCopy.attachmentPanelPhotos,
                          style: TextStyle(
                            fontSize: AppFontScale.cardTitle.size,
                            fontWeight: AppFontScale.cardTitle.weight,
                            color: tokens.color('text'),
                          ),
                        ),
                        Text(
                          ChatCopy.attachmentPhotoCount(usedImages, imageLimit),
                          key: const Key('attachment-panel-photo-count'),
                          style: TextStyle(
                            fontSize: AppFontScale.bodySmall.size,
                            color: tokens.color('sub'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    key: const Key('attachment-open-album'),
                    onPressed: onOpenAlbum,
                    style: TextButton.styleFrom(
                      foregroundColor: tokens.color('green'),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(44, 44),
                    ),
                    child: const Text(ChatCopy.attachmentPanelAll),
                  ),
                ],
              ),
            ),
            _recentSection(context, tokens),
          ],
        ),
      ),
    );
  }

  Widget _action(
    AppTokenSet tokens, {
    required Key key,
    required String icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        key: key,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          alignment: Alignment.center,
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            children: [
              LineIcon(icon, size: 18, color: tokens.color('green')),
              Text(
                label,
                style: TextStyle(
                  fontSize: AppFontScale.action.size,
                  fontWeight: FontWeight.w600,
                  color: tokens.color('text'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _recentSection(BuildContext context, AppTokenSet tokens) {
    if (loadingRecent && recentPhotos.isEmpty) {
      return const SizedBox(
        height: 64,
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          ),
        ),
      );
    }
    final status = photoAccess;
    if (status == PhotoAccessStatus.granted) {
      if (recentError != null && recentPhotos.isEmpty) {
        return _hintRow(
          tokens,
          text: recentError!,
          actions: <Widget>[
            TextButton(
              key: const Key('attachment-panel-retry'),
              onPressed: onRetryRecent,
              child: const Text(ChatCopy.attachmentPanelRetry),
            ),
            TextButton(
              key: const Key('attachment-panel-system-picker'),
              onPressed: onSystemPicker,
              child: const Text(ChatCopy.attachmentPanelSystemPicker),
            ),
          ],
        );
      }
      if (recentPhotos.isEmpty) {
        return _hintRow(
          tokens,
          text: ChatCopy.attachmentPanelNoPhotos,
          actions: <Widget>[
            TextButton(
              key: const Key('attachment-panel-system-picker'),
              onPressed: onSystemPicker,
              child: const Text(ChatCopy.attachmentPanelSystemPicker),
            ),
          ],
        );
      }
      return _recentGrid(context, tokens);
    }
    final blocked = status == PhotoAccessStatus.permanentlyDenied;
    return _hintRow(
      tokens,
      text: blocked || status == PhotoAccessStatus.unknown
          ? ChatCopy.attachmentPanelDeniedHint
          : ChatCopy.attachmentPanelRecentHint,
      actions: <Widget>[
        if (!blocked && status != PhotoAccessStatus.unknown)
          TextButton(
            key: const Key('attachment-panel-allow'),
            onPressed: onAllowPhotos,
            child: const Text(ChatCopy.attachmentPanelAllow),
          ),
        if (blocked)
          TextButton(
            key: const Key('attachment-panel-open-settings'),
            onPressed: onOpenSettings,
            child: const Text(ChatCopy.attachmentAlbumOpenSettings),
          ),
        TextButton(
          key: const Key('attachment-panel-system-picker'),
          onPressed: onSystemPicker,
          child: const Text(ChatCopy.attachmentPanelSystemPicker),
        ),
      ],
    );
  }

  Widget _hintRow(
    AppTokenSet tokens, {
    required String text,
    required List<Widget> actions,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          text,
          style: TextStyle(
            fontSize: AppFontScale.bodySmall.size,
            height: AppFontScale.bodySmall.lineHeight,
            color: tokens.color('sub'),
          ),
        ),
        Wrap(children: actions),
      ],
    );
  }

  Widget _recentGrid(BuildContext context, AppTokenSet tokens) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 5.0;
        final columns = (constraints.maxWidth / 80).floor().clamp(4, 12);
        final tile = (constraints.maxWidth - gap * (columns - 1)) / columns;
        final pixels = (tile * MediaQuery.devicePixelRatioOf(context)).ceil();
        return SizedBox(
          height: !hasMore && recentPhotos.length <= columns
              ? tile
              : tile * 2 + gap,
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (event) {
              if (hasMore &&
                  !loadingRecent &&
                  recentError == null &&
                  event.metrics.extentAfter < tile * 3) {
                onRetryRecent();
              }
              return false;
            },
            child: GridView.builder(
              key: const Key('attachment-panel-recent-grid'),
              // 最新照片靠近输入栏，手指从上往下滑即可翻到更早的照片。
              reverse: true,
              primary: false,
              padding: EdgeInsets.zero,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: gap,
                crossAxisSpacing: gap,
              ),
              itemCount: recentPhotos.length + (hasMore ? 1 : 0),
              itemBuilder: (_, index) {
                if (index < recentPhotos.length) {
                  return _recentTile(tokens, recentPhotos[index], tile, pixels);
                }
                if (loadingRecent) {
                  return const Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  );
                }
                return TextButton(
                  key: const Key('attachment-panel-more'),
                  onPressed: onRetryRecent,
                  child: Text(recentError == null ? '更多' : '重试'),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _recentTile(
    AppTokenSet tokens,
    DevicePhoto photo,
    double size,
    int pixels,
  ) {
    final order = selectedRecentIds.indexOf(photo.id);
    final selected = order >= 0;
    final thumb = photo.thumbPath;
    final hasThumb = thumb != null && thumb.isNotEmpty;
    return Semantics(
      button: true,
      selected: selected,
      label: photo.name,
      child: GestureDetector(
        key: Key('attachment-recent-photo-${photo.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => onToggleRecent(photo),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? tokens.color('send')
                  : tokens.color('send').withValues(alpha: 0),
              width: 2,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (hasThumb)
                  Image.file(
                    File(thumb),
                    fit: BoxFit.cover,
                    cacheWidth: pixels,
                    cacheHeight: pixels,
                    excludeFromSemantics: true,
                    errorBuilder: (context, error, stackTrace) =>
                        _photoPlaceholder(tokens),
                  )
                else
                  _photoPlaceholder(tokens),
                if (selected)
                  Positioned(
                    top: 4,
                    right: 4,
                    child: Container(
                      key: Key('attachment-recent-order-${photo.id}'),
                      width: 20,
                      height: 20,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: tokens.color('send'),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: tokens.color('chart-text'),
                          width: 1.2,
                        ),
                      ),
                      child: Text(
                        '${order + 1}',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: tokens.color('chart-text'),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _photoPlaceholder(AppTokenSet tokens) {
    return Container(
      color: tokens.color('block'),
      alignment: Alignment.center,
      child: LineIcon('image', size: 20, color: tokens.color('sub')),
    );
  }
}
