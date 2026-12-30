// ============================================================================
// chat/attachment_album_page.dart —— 本机相册选择页（原型「选择照片」）
// ----------------------------------------------------------------------------
// 进入时按 Android 版本申请媒体读取权限；允许后按日期分组展示本机照片，
// 勾选顺序即附件顺序；拒绝 / 永久拒绝 / 查询失败都保留「用系统照片选择器」，
// 用户不必开放整个相册也能选图。
// ============================================================================

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../settings/settings_widgets.dart';
import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import 'attachment.dart';
import 'attachment_album.dart';
import 'prompts.dart';
import 'voice_permission.dart' show openAppSettings;

/// 本机相册选择页：返回 [AttachmentAlbumResult]（选中照片或改用系统选择器）。
class AttachmentAlbumPage extends ConsumerStatefulWidget {
  /// 构造相册页；[remainingImages] = 这条消息还剩多少张图片配额。
  ///
  /// [referenceNow] 是「今天 / 昨天」分组的基准时刻，默认取页面构建时的
  /// 本机时间；组件测试注入固定本地中午，样本就不再随真实日期漂移
  /// （否则隔日执行会把样本的「今天」判成「昨天」）。
  const AttachmentAlbumPage({
    super.key,
    required this.remainingImages,
    this.referenceNow,
  });

  /// 剩余图片配额。
  final int remainingImages;

  /// 分组参考时刻（null = 页面构建时取本机时间）。
  final DateTime? referenceNow;

  @override
  ConsumerState<AttachmentAlbumPage> createState() =>
      _AttachmentAlbumPageState();
}

class _AttachmentAlbumPageState extends ConsumerState<AttachmentAlbumPage>
    with WidgetsBindingObserver {
  /// 分组参考时刻：**页面构建时取一次**，同一次进入内分组口径一致。
  late final DateTime _referenceNow = widget.referenceNow ?? DateTime.now();
  PhotoAccessStatus? _status;
  bool _loadingPhotos = false;
  bool _loadingMore = false;
  bool _hasMore = false;
  int _nextOffset = 0;
  AlbumCursor? _cursor;
  int _generation = 0;
  final _photoIds = <int>{};
  String? _error;
  final List<DevicePhoto> _photos = <DevicePhoto>[];
  final List<int> _selectedIds = <int>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_bootstrap(askIfPrompt: true));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (_status == PhotoAccessStatus.granted) {
      // 回到前台时重读一次本机相册（分组随之刷新；已选 ID 保留，
      // 用户回来看到的勾选顺序与离开前一致）。
      unawaited(_reload());
      return;
    }
    unawaited(_bootstrap(askIfPrompt: false));
  }

  Future<void> _bootstrap({required bool askIfPrompt}) async {
    final channel = ref.read(attachmentAlbumProvider);
    var status = await channel.photoAccess();
    if (askIfPrompt && status == PhotoAccessStatus.prompt) {
      status = await channel.requestPhotoAccess();
    }
    if (!mounted) return;
    setState(() => _status = status);
    if (status == PhotoAccessStatus.granted) await _reload();
  }

  Future<void> _requestAccess() async {
    final channel = ref.read(attachmentAlbumProvider);
    final status = await channel.requestPhotoAccess();
    if (!mounted) return;
    setState(() => _status = status);
    if (status == PhotoAccessStatus.granted) await _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _generation++;
      _loadingPhotos = _loadingMore = false;
      _cursor = null;
      _photoIds.clear();
      _photos.clear();
      _nextOffset = 0;
      _hasMore = false;
      _error = null;
    });
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loadingPhotos || _loadingMore) return;
    final generation = _generation;
    bool current() => mounted && generation == _generation;
    setState(() {
      if (_photos.isEmpty) {
        _loadingPhotos = true;
      } else {
        _loadingMore = true;
      }
      _error = null;
    });
    try {
      final page = await ref
          .read(attachmentAlbumProvider)
          .queryPhotos(offset: _nextOffset, limit: 60, before: _cursor);
      if (!current()) return;
      setState(() {
        _photos.addAll(page.photos.where((photo) => _photoIds.add(photo.id)));
        _hasMore = page.hasMore && page.nextOffset > _nextOffset;
        _cursor = page.nextCursor;
        _nextOffset = page.nextOffset;
      });
    } on AttachmentAlbumException catch (error) {
      if (!current()) return;
      if (error.code == AttachmentErrorCode.permissionDenied) {
        setState(() => _status = PhotoAccessStatus.denied);
      } else {
        setState(() => _error = error.message);
      }
    } on Object {
      if (!current()) return;
      setState(() => _error = ChatCopy.attachmentAlbumUnavailable);
    } finally {
      if (current()) {
        setState(() {
          _loadingPhotos = false;
          _loadingMore = false;
        });
      }
    }
  }

  void _toggle(int photoId) {
    if (_selectedIds.contains(photoId)) {
      setState(() => _selectedIds.remove(photoId));
      return;
    }
    if (_selectedIds.length >= widget.remainingImages) {
      _showFeedback(
        ChatCopy.attachmentAlbumLimitReached(
          widget.remainingImages - _selectedIds.length,
        ),
      );
      return;
    }
    setState(() => _selectedIds.add(photoId));
  }

  void _showFeedback(String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _useSystemPicker() {
    Navigator.of(context).pop(const AttachmentAlbumResult.systemPicker());
  }

  Future<void> _openSettings() async {
    await openAppSettings();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final status = _status;
    return Scaffold(
      key: const Key('attachment-album-page'),
      backgroundColor: tokens.color('bg'),
      appBar: const SettingsTopBar(title: ChatCopy.attachmentAlbumTitle),
      body: SafeArea(child: _body(tokens, status)),
      bottomNavigationBar: status == PhotoAccessStatus.granted
          ? _bottomBar(tokens)
          : null,
    );
  }

  Widget _body(AppTokenSet tokens, PhotoAccessStatus? status) {
    if (status == null || (_loadingPhotos && _photos.isEmpty)) {
      return _centerState(
        tokens,
        icon: 'image',
        title: ChatCopy.attachmentAlbumOpening,
        children: const <Widget>[
          SizedBox(height: 12),
          SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
        ],
      );
    }
    if (status != PhotoAccessStatus.granted) {
      return _permissionState(tokens, status);
    }
    final error = _error;
    if (error != null && _photos.isEmpty) {
      return _centerState(
        tokens,
        icon: 'info',
        title: error,
        children: <Widget>[
          const SizedBox(height: 14),
          _primaryButton(
            key: const Key('attachment-album-retry'),
            label: ChatCopy.attachmentAlbumRetry,
            onTap: _reload,
          ),
          const SizedBox(height: 8),
          _secondaryButton(
            key: const Key('attachment-album-system-picker'),
            label: ChatCopy.attachmentAlbumSystemPicker,
            onTap: _useSystemPicker,
          ),
        ],
      );
    }
    if (_photos.isEmpty) {
      return _centerState(
        tokens,
        icon: 'image',
        title: ChatCopy.attachmentAlbumEmpty,
        children: <Widget>[
          const SizedBox(height: 14),
          _secondaryButton(
            key: const Key('attachment-album-system-picker'),
            label: ChatCopy.attachmentAlbumSystemPicker,
            onTap: _useSystemPicker,
          ),
        ],
      );
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (_hasMore &&
            !_loadingMore &&
            notification.metrics.pixels >=
                notification.metrics.maxScrollExtent - 240) {
          unawaited(_loadMore());
        }
        return false;
      },
      child: ListView(
        key: const Key('attachment-album-list'),
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 4, 2, 10),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    ChatCopy.attachmentAlbumAllPhotos,
                    style: TextStyle(
                      fontSize: AppFontScale.body.size,
                      fontWeight: FontWeight.w600,
                      color: tokens.color('text'),
                    ),
                  ),
                ),
                Text(
                  '${_photos.length} 张',
                  style: TextStyle(
                    fontSize: AppFontScale.micro.size,
                    color: tokens.color('sub'),
                  ),
                ),
                IconButton(
                  tooltip: '刷新相册',
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
          ..._groupedSections(tokens),
          if (_hasMore)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Center(
                child: _loadingMore
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.2),
                      )
                    : _secondaryButton(
                        key: const Key('attachment-album-load-more'),
                        label: ChatCopy.attachmentAlbumLoadMore,
                        onTap: _loadMore,
                      ),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Center(
                child: Text(
                  _error!,
                  style: TextStyle(
                    fontSize: AppFontScale.micro.size,
                    color: tokens.color('danger'),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _groupedSections(AppTokenSet tokens) {
    final sections = <Widget>[];
    String? lastLabel;
    final buffer = <DevicePhoto>[];
    void flush() {
      if (buffer.isEmpty) return;
      sections.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 8, 2, 6),
          child: Text(
            lastLabel!,
            key: Key('attachment-album-day-$lastLabel'),
            style: TextStyle(
              fontSize: AppFontScale.micro.size,
              color: tokens.color('sub'),
            ),
          ),
        ),
      );
      sections.add(_photoGrid(lastLabel, List<DevicePhoto>.of(buffer)));
      buffer.clear();
    }

    for (final photo in _photos) {
      final label = photoDayLabel(photo.dateTaken, now: _referenceNow);
      if (lastLabel != null && label != lastLabel) flush();
      lastLabel = label;
      buffer.add(photo);
    }
    flush();
    return sections;
  }

  Widget _photoGrid(String dayLabel, List<DevicePhoto> photos) {
    return GridView.builder(
      key: Key('attachment-album-grid-$dayLabel'),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        crossAxisSpacing: 4,
        mainAxisSpacing: 4,
      ),
      itemCount: photos.length,
      itemBuilder: (context, index) => _photoTile(photos[index]),
    );
  }

  Widget _photoTile(DevicePhoto photo) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final order = _selectedIds.indexOf(photo.id);
    final selected = order >= 0;
    final thumbPath = photo.thumbPath;
    final hasThumb =
        thumbPath != null &&
        thumbPath.isNotEmpty &&
        File(thumbPath).existsSync();
    final size = (MediaQuery.sizeOf(context).width - 24 - 12) / 4;
    final pixels = (size * MediaQuery.devicePixelRatioOf(context)).ceil();
    return Semantics(
      button: true,
      selected: selected,
      label: photo.name,
      child: GestureDetector(
        key: Key('attachment-album-photo-${photo.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _toggle(photo.id),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.all(tokens.radius('r-md')),
            border: Border.all(
              color: selected
                  ? tokens.color('send')
                  : tokens.color('send').withValues(alpha: 0),
              width: 2,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.all(tokens.radius('r-xs')),
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (hasThumb)
                  Image.file(
                    File(thumbPath),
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
                      key: Key('attachment-album-order-${photo.id}'),
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: tokens.color('send'),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: tokens.color('chart-text'),
                          width: 1.5,
                        ),
                      ),
                      child: Text(
                        '${order + 1}',
                        style: TextStyle(
                          fontSize: 12,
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
      child: LineIcon('image', size: 22, color: tokens.color('sub')),
    );
  }

  Widget _permissionState(AppTokenSet tokens, PhotoAccessStatus status) {
    final blocked = status == PhotoAccessStatus.permanentlyDenied;
    final message = blocked
        ? ChatCopy.attachmentAlbumPermissionBlocked
        : ChatCopy.attachmentAlbumPermissionDenied;
    return _centerState(
      tokens,
      icon: 'shield',
      title: '无法读取本机相册',
      subtitle: message,
      children: <Widget>[
        const SizedBox(height: 14),
        if (blocked)
          _secondaryButton(
            key: const Key('attachment-album-open-settings'),
            label: ChatCopy.attachmentAlbumOpenSettings,
            onTap: _openSettings,
          )
        else
          _secondaryButton(
            key: const Key('attachment-album-allow'),
            label: ChatCopy.attachmentAlbumAllow,
            onTap: _requestAccess,
          ),
        if (blocked) ...<Widget>[
          const SizedBox(height: 6),
          TextButton(
            key: const Key('attachment-album-allow'),
            onPressed: _requestAccess,
            child: const Text('重新检查权限'),
          ),
        ],
        const SizedBox(height: 8),
        _primaryButton(
          key: const Key('attachment-album-system-picker'),
          label: ChatCopy.attachmentAlbumSystemPicker,
          onTap: _useSystemPicker,
        ),
      ],
    );
  }

  Widget _centerState(
    AppTokenSet tokens, {
    required String icon,
    required String title,
    String? subtitle,
    required List<Widget> children,
  }) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            LineIcon(icon, size: 40, color: tokens.color('sub')),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppFontScale.body.size,
                fontWeight: FontWeight.w600,
                color: tokens.color('text'),
              ),
            ),
            if (subtitle != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  height: AppFontScale.bodySmall.lineHeight,
                  color: tokens.color('sub'),
                ),
              ),
            ],
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _bottomBar(AppTokenSet tokens) {
    final selected = _selectedIds.length;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: BoxDecoration(
          color: tokens.color('card'),
          border: Border(top: BorderSide(color: tokens.color('line'))),
        ),
        child: Row(
          children: <Widget>[
            TextButton(
              key: const Key('attachment-album-cancel'),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(ChatCopy.attachmentAlbumCancel),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                key: const Key('attachment-album-done'),
                onPressed: selected == 0
                    ? null
                    : () => Navigator.of(context).pop(
                        AttachmentAlbumResult.photos(
                          List<int>.unmodifiable(_selectedIds),
                        ),
                      ),
                child: Text(
                  ChatCopy.attachmentAlbumDone(
                    selected,
                    widget.remainingImages,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _primaryButton({
    required Key key,
    required String label,
    required VoidCallback onTap,
  }) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44, minWidth: 160),
      child: FilledButton(key: key, onPressed: onTap, child: Text(label)),
    );
  }

  Widget _secondaryButton({
    required Key key,
    required String label,
    required VoidCallback onTap,
  }) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44, minWidth: 160),
      child: OutlinedButton(key: key, onPressed: onTap, child: Text(label)),
    );
  }
}

/// 照片所属日期的分组标题：今天 / 昨天 / `2026年12月19日`。
String photoDayLabel(DateTime date, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final diff = _calendarDaysBetween(current, date);
  if (diff == 0) return '今天';
  if (diff == 1) return '昨天';
  return '${date.year}年${date.month}月${date.day}日';
}

/// 两个本地时刻之间的**自然日**差。
///
/// 按日历日期（而非 24 小时时长）比较：夏令时切换那天只有 23 小时，
/// 用 `DateTime.difference(...).inDays` 会把「昨天」算成今天。
int _calendarDaysBetween(DateTime from, DateTime to) {
  final a = DateTime.utc(from.year, from.month, from.day);
  final b = DateTime.utc(to.year, to.month, to.day);
  return a.difference(b).inDays;
}
