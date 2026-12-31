import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core_logic/record_image_names.dart';
import '../tokens/app_tokens.dart';
import 'record_image_store.dart';

/// 表单里最多三张记录图片的草稿编辑区。
class RecordImagePicker extends ConsumerStatefulWidget {
  /// 构造最多三张记录图片的表单编辑区。
  const RecordImagePicker({
    super.key,
    required this.images,
    required this.onChanged,
    required this.onAdd,
  });

  /// 最多三张图片的当前顺序；空列表显示添加入口，满三张不再显示添加按钮。
  final List<String> images;

  /// 图片变化回调，顺序与选择顺序一致。
  final ValueChanged<List<String>> onChanged;

  /// 调起原生图片选择，最多使用剩余配额。
  final Future<void> Function() onAdd;

  @override
  ConsumerState<RecordImagePicker> createState() => _RecordImagePickerState();
}

class _RecordImagePickerState extends ConsumerState<RecordImagePicker> {
  bool _adding = false;

  Future<void> _add() async {
    if (_adding || widget.images.length >= kMaxRecordImages) return;
    setState(() => _adding = true);
    try {
      await widget.onAdd();
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sp3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '图片附件',
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              color: tokens.color('sub'),
            ),
          ),
          const SizedBox(height: AppSpacing.sp2),
          Wrap(
            spacing: AppSpacing.sp2,
            runSpacing: AppSpacing.sp2,
            children: <Widget>[
              for (var i = 0; i < widget.images.length; i++)
                RecordImageThumb(
                  key: ValueKey<String>('record-image-${widget.images[i]}'),
                  name: widget.images[i],
                  index: i,
                  onPreview: () => _preview(i),
                  onRemove: _adding
                      ? null
                      : () => widget.onChanged(
                          <String>[...widget.images]..removeAt(i),
                        ),
                ),
              if (widget.images.length < kMaxRecordImages)
                OutlinedButton(
                  key: const Key('record-image-add'),
                  onPressed: _adding ? null : _add,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: tokens.color('text-2'),
                    side: BorderSide(color: tokens.color('line')),
                    minimumSize: const Size(76, 76),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(tokens.radius('r-md')),
                    ),
                  ),
                  child: Text(_adding ? '选择中…' : '添加图片'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _preview(int index) => showRecordImage(context, widget.images[index]);
}

/// 在当前页面上方查看完整图片，关闭后保留原列表位置。
void showRecordImage(BuildContext context, String name) {
  showDialog<void>(
    context: context,
    builder: (dialog) => Dialog(
      insetPadding: const EdgeInsets.all(12),
      child: Stack(
        alignment: Alignment.topRight,
        children: [
          GestureDetector(
            key: const Key('record-image-preview'),
            excludeFromSemantics: true,
            onTap: () => Navigator.pop(dialog),
            child: InteractiveViewer(
              child: _RecordImageView(
                name: name,
                decodeSize: MediaQuery.sizeOf(dialog).width,
                showMissingText: true,
                full: true,
              ),
            ),
          ),
          IconButton(
            onPressed: () => Navigator.pop(dialog),
            tooltip: '关闭图片预览',
            icon: const Icon(Icons.close),
            style: IconButton.styleFrom(
              backgroundColor: Theme.of(dialog).colorScheme.surface,
            ),
          ),
        ],
      ),
    ),
  );
}

/// 记录图片的缩略图。文件缺失或解码失败时显示真实不可用状态。
class RecordImageThumb extends ConsumerWidget {
  /// 构造记录图片缩略图。
  const RecordImageThumb({
    super.key,
    required this.name,
    this.index = 0,
    this.size = 76,
    this.onRemove,
    this.onPreview,
    this.showMissingText = true,
  });

  /// 应用私有图片文件名。
  final String name;

  /// 在图片列表中的序号。
  final int index;

  /// 显示边长。
  final double size;

  /// 可移除时的回调。
  final VoidCallback? onRemove;

  /// 打开大图预览的回调。
  final VoidCallback? onPreview;

  /// 缺图时是否显示文字说明。
  final bool showMissingText;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.all(tokens.radius('r-md')),
              child: _RecordImageView(
                name: name,
                decodeSize: size,
                showMissingText: showMissingText,
                label: '第 ${index + 1} 张图片',
                onPreview: onPreview,
              ),
            ),
          ),
          if (onRemove != null)
            Positioned(
              top: 0,
              right: 0,
              height: 44,
              width: 44,
              child: Semantics(
                container: true,
                label: '移除第 ${index + 1} 张图片',
                button: true,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    key: ValueKey<String>('record-image-remove-$index'),
                    onTap: onRemove,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2, right: 2),
                      child: Align(
                        alignment: Alignment.topRight,
                        child: ExcludeSemantics(
                          child: Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: tokens.mask('mask'),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '×',
                              style: TextStyle(
                                color: tokens.color('on-green'),
                                fontSize: 16,
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RecordImageView extends ConsumerStatefulWidget {
  const _RecordImageView({
    required this.name,
    required this.decodeSize,
    required this.showMissingText,
    this.full = false,
    this.label = '图片',
    this.onPreview,
  });

  final String name;
  final double decodeSize;
  final bool full;
  final String label;
  final VoidCallback? onPreview;
  final bool showMissingText;

  @override
  ConsumerState<_RecordImageView> createState() => _RecordImageViewState();
}

class _RecordImageViewState extends ConsumerState<_RecordImageView> {
  Future<String>? _path;
  @override
  void didUpdateWidget(_RecordImageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.name != widget.name) _path = _resolve();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _path ??= _resolve();
  }

  Future<String> _resolve() async {
    if (!isRecordImageName(widget.name)) return '';
    final directory = await ref.read(recordImageDirectoryProvider)();
    final file = File(
      '${directory.path}${Platform.pathSeparator}record_images'
      '${Platform.pathSeparator}${widget.name}',
    );
    return await file.exists() ? file.path : '';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final missing = Semantics(
      label: '${widget.label}不可用',
      image: true,
      excludeSemantics: true,
      child: Container(
        key: const Key('record-image-missing'),
        color: tokens.color('block'),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.broken_image_outlined,
              size: 22,
              color: tokens.color('sub'),
            ),
            if (widget.showMissingText)
              Text(
                '图片不可用',
                style: TextStyle(
                  fontSize: AppFontScale.micro.size,
                  color: tokens.color('sub'),
                ),
              ),
          ],
        ),
      ),
    );
    final loading = Semantics(
      label: '正在加载${widget.label}',
      image: true,
      child: ColoredBox(color: tokens.color('block')),
    );
    return FutureBuilder<String>(
      future: _path,
      builder: (BuildContext context, AsyncSnapshot<String> snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return loading;
        }
        final path = snapshot.data ?? '';
        if (path.isEmpty) return missing;
        final pixels =
            (widget.decodeSize * MediaQuery.devicePixelRatioOf(context)).ceil();
        return Image.file(
          File(path),
          fit: widget.full ? BoxFit.contain : BoxFit.cover,
          cacheWidth: pixels,
          cacheHeight: widget.full ? null : pixels,
          excludeFromSemantics: true,
          frameBuilder: (_, child, frame, sync) {
            if (frame == null) return loading;
            final preview = widget.onPreview;
            return Semantics(
              container: true,
              label: preview == null ? widget.label : '预览${widget.label}',
              image: true,
              button: preview != null,
              child: preview == null
                  ? child
                  : Material(
                      type: MaterialType.transparency,
                      child: InkWell(onTap: preview, child: child),
                    ),
            );
          },
          errorBuilder:
              (BuildContext context, Object error, StackTrace? stack) {
                return missing;
              },
        );
      },
    );
  }
}
