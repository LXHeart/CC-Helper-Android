// ============================================================================
// chat/widgets/attachment_widgets.dart —— 附件缩略图、图片网格、文件卡与预览
// ----------------------------------------------------------------------------
// 输入区缩略条、消息气泡和归档页共用同一套呈现：
//   · 图片：缓存 JPEG 按显示尺寸解码；文件不在（缓存被清）显示「已失效」；
//   · 文件：名称 + 类型/大小/页数；缺文件时明确标注「文件已失效」；
//   · 图片网格：单图更大，多图 2/3 列；点开全屏预览（左右翻页、双指缩放）。
// ============================================================================

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../tokens/app_tokens.dart';
import '../../widgets/line_icons.dart';
import '../attachment.dart';
import '../capsule_state.dart';
import '../prompts.dart';

/// 附件类型图标（缩略图不可用时的替代；文本类附件本来就没有缩略图）。
String attachmentTypeIcon(ChatAttachment attachment) {
  return switch (attachment.kind) {
    AttachmentKind.image => 'image',
    AttachmentKind.pdf => 'file',
    _ => 'file',
  };
}

/// 文件卡上的类型读法：`PDF` / `文本` / `文档` / `图片`。
String attachmentKindLabel(ChatAttachment attachment) {
  return switch (attachment.kind) {
    AttachmentKind.image => '图片',
    AttachmentKind.pdf => 'PDF',
    AttachmentKind.docx => '文档',
    _ => '文本',
  };
}

/// 文件卡的副标题：`PDF · 3 页 · 245 KB` / `文本 · 512 B`。
String attachmentFileDetail(ChatAttachment attachment) {
  final size = attachmentSizeLabel(attachment.bytes);
  final pages = attachment.totalPages;
  if (attachment.isPdf() && pages != null && pages > 0) {
    return 'PDF · $pages 页 · $size';
  }
  return '${attachmentKindLabel(attachment)} · $size';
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
        color: tokens.color('mint'),
        borderRadius: BorderRadius.all(tokens.radius('r-xs')),
      ),
      child: Center(
        child: LineIcon(
          attachmentTypeIcon(attachment),
          size: size * 0.55,
          color: tokens.color('green'),
        ),
      ),
    );
  }
}

/// 从附件缓存加载一张图（图片本身或 PDF 首页）；缺失 / 解码失败时显示占位。
///
/// [decodeSize] 是显示区域的逻辑边长，用来限制解码分辨率；[showMissingText]
/// 控制占位是否带「已失效」文字（很小的小格只放图标）。
class AttachmentCacheImage extends StatelessWidget {
  /// 构造缓存图。
  const AttachmentCacheImage({
    super.key,
    required this.attachment,
    this.decodeSize = 120,
    this.fit = BoxFit.cover,
    this.showMissingText = true,
    this.missingIconSize = 20,
  });

  /// 附件元数据（图片 / PDF 首页）。
  final ChatAttachment attachment;

  /// 解码边长（逻辑像素）。
  final double decodeSize;

  /// 图片填充方式。
  final BoxFit fit;

  /// 缺文件时是否显示文字说明。
  final bool showMissingText;

  /// 缺文件占位图标大小。
  final double missingIconSize;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final path = attachmentThumbPath(attachment);
    if (path != null) {
      final file = File(path);
      if (file.existsSync()) {
        final pixels = (decodeSize * MediaQuery.devicePixelRatioOf(context))
            .ceil();
        return Image.file(
          file,
          fit: fit,
          cacheWidth: pixels,
          excludeFromSemantics: true,
          errorBuilder: (context, error, stackTrace) =>
              _missing(tokens, showText: showMissingText),
        );
      }
    }
    return _missing(tokens, showText: showMissingText);
  }

  Widget _missing(AppTokenSet tokens, {required bool showText}) {
    return Container(
      key: const Key('attachment-image-missing'),
      color: tokens.color('block'),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          LineIcon('image', size: missingIconSize, color: tokens.color('sub')),
          if (showText) ...<Widget>[
            const SizedBox(height: 2),
            Text(
              '图片已失效',
              style: TextStyle(
                fontSize: AppFontScale.micro.size,
                height: AppFontScale.micro.lineHeight,
                color: tokens.color('sub'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 图片网格里的一项：原始下标 + 附件。
class AttachmentImageTile {
  /// 构造一项。
  const AttachmentImageTile({required this.index, required this.attachment});

  /// 在原附件列表中的下标（保持选择顺序）。
  final int index;

  /// 图片附件。
  final ChatAttachment attachment;
}

/// 消息气泡里的图片网格：单图更大，2/4 张两列，其余三列。
class AttachmentImageGrid extends StatelessWidget {
  /// 构造网格。
  const AttachmentImageGrid({
    super.key,
    required this.tiles,
    this.onTap,
  });

  /// 图片项（按选择顺序）。
  final List<AttachmentImageTile> tiles;

  /// 点击某一项（参数为 [tiles] 的下标）。
  final ValueChanged<int>? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    if (tiles.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 280.0;
        final single = tiles.length == 1;
        final columns = single
            ? 1
            : (tiles.length == 2 || tiles.length == 4 ? 2 : 3);
        const gap = 6.0;
        final square = ((available - gap * (columns - 1)) / columns).clamp(
          64.0,
          120.0,
        );
        return Wrap(
          key: const Key('chat-image-grid'),
          spacing: gap,
          runSpacing: gap,
          children: <Widget>[
            for (var position = 0; position < tiles.length; position += 1)
              _tile(
                context,
                tokens,
                tiles[position],
                position,
                single ? _singleSize(available, tiles[position].attachment) : null,
                square,
              ),
          ],
        );
      },
    );
  }

  Size _singleSize(double available, ChatAttachment attachment) {
    final width = available.clamp(120.0, 220.0);
    final ratio = (attachment.width ?? 4) / (attachment.height ?? 3);
    final height = (width / ratio.clamp(0.7, 1.5)).clamp(96.0, 240.0);
    return Size(width, height);
  }

  Widget _tile(
    BuildContext context,
    AppTokenSet tokens,
    AttachmentImageTile tile,
    int position,
    Size? single,
    double square,
  ) {
    final size = single ?? Size(square, square);
    final missing = !attachmentArtifactsPresent(tile.attachment);
    final label = missing
        ? '${tile.attachment.name}，图片已失效'
        : '预览图片 ${tile.attachment.name}';
    final content = ClipRRect(
      borderRadius: BorderRadius.all(tokens.radius('r-md')),
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: AttachmentCacheImage(
          attachment: tile.attachment,
          decodeSize: size.width,
          showMissingText: size.width >= 84,
        ),
      ),
    );
    return Semantics(
      button: onTap != null,
      label: label,
      child: GestureDetector(
        key: Key('chat-message-image-${tile.index}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap == null || missing ? null : () => onTap!(position),
        child: content,
      ),
    );
  }
}

/// 消息气泡里的文件卡：图标 + 文件名 + 类型/大小；缺文件时明确标注。
class MessageFileCard extends StatelessWidget {
  /// 构造文件卡。
  const MessageFileCard({
    super.key,
    required this.attachment,
    required this.foreground,
    this.titleKey,
    this.detailKey,
  });

  /// 非图片附件。
  final ChatAttachment attachment;

  /// 气泡前景色（用户深色气泡 / 助手浅色底）。
  final Color foreground;

  /// 文件名文本键。
  final Key? titleKey;

  /// 副标题文本键。
  final Key? detailKey;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final missing = !attachmentArtifactsPresent(attachment);
    final detail = missing ? '文件已失效' : attachmentFileDetail(attachment);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: foreground.withValues(alpha: 0.08),
        borderRadius: BorderRadius.all(tokens.radius('r-md')),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AttachmentThumb(
            attachment: attachment,
            size: 32,
            fallbackToIcon: true,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  attachment.name,
                  key: titleKey,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppFontScale.bodySmall.size,
                    height: AppFontScale.bodySmall.lineHeight,
                    color: foreground,
                  ),
                ),
                Text(
                  detail,
                  key: detailKey,
                  style: TextStyle(
                    fontSize: AppFontScale.micro.size,
                    height: AppFontScale.micro.lineHeight,
                    color: missing
                        ? tokens.color('danger')
                        : foreground.withValues(alpha: 0.72),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 打开全屏图片预览（左右翻页、双指缩放、点击关闭）。
Future<void> openAttachmentPreview(
  BuildContext context, {
  required List<ChatAttachment> images,
  required int initialIndex,
}) {
  if (images.isEmpty) return Future<void>.value();
  final index = initialIndex.clamp(0, images.length - 1);
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => AttachmentPreviewPage(
        images: images,
        initialIndex: index,
      ),
    ),
  );
}

/// 全屏图片预览页。
class AttachmentPreviewPage extends StatefulWidget {
  /// 构造预览页。
  const AttachmentPreviewPage({
    super.key,
    required this.images,
    this.initialIndex = 0,
  });

  /// 可预览的图片（按消息顺序）。
  final List<ChatAttachment> images;

  /// 初始下标。
  final int initialIndex;

  @override
  State<AttachmentPreviewPage> createState() => _AttachmentPreviewPageState();
}

class _AttachmentPreviewPageState extends State<AttachmentPreviewPage> {
  late final PageController _controller = PageController(
    initialPage: widget.initialIndex,
  );
  late int _current = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final foreground = tokens.color('on-user');
    final current = widget.images[_current];
    return Scaffold(
      key: const Key('attachment-preview-page'),
      backgroundColor: tokens.color('island'),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            SizedBox(
              height: 52,
              child: Row(
                children: <Widget>[
                  Semantics(
                    button: true,
                    label: '关闭预览',
                    child: InkWell(
                      key: const Key('attachment-preview-close'),
                      onTap: () => Navigator.of(context).maybePop(),
                      customBorder: const CircleBorder(),
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Center(
                          child: LineIcon(
                            'close',
                            size: 22,
                            color: foreground,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Text(
                          '${_current + 1} / ${widget.images.length}',
                          key: const Key('attachment-preview-counter'),
                          style: TextStyle(
                            fontSize: AppFontScale.bodySmall.size,
                            color: foreground,
                          ),
                        ),
                        Text(
                          current.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: AppFontScale.micro.size,
                            color: foreground.withValues(alpha: 0.72),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 44),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: widget.images.length,
                onPageChanged: (index) => setState(() => _current = index),
                itemBuilder: (context, index) {
                  final attachment = widget.images[index];
                  final path = attachment.path;
                  final missing =
                      path == null ||
                      path.isEmpty ||
                      !File(path).existsSync();
                  if (missing) {
                    return _missing(foreground);
                  }
                  return InteractiveViewer(
                    key: Key('attachment-preview-image-$index'),
                    minScale: 1,
                    maxScale: 4,
                    child: Center(
                      child: Image.file(
                        File(path),
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) =>
                            _missing(foreground),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _missing(Color foreground) {
    return Center(
      key: const Key('attachment-preview-missing'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          LineIcon('image', size: 40, color: foreground),
          const SizedBox(height: 10),
          Text(
            ChatCopy.attachmentPreviewMissing,
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }
}
