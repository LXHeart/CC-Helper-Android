// ============================================================================
// chat/widgets/chat_composer.dart —— 底部胶囊输入栏与语音直发。
// ============================================================================

import 'dart:async';

import 'dart:io';

import '../../widgets/anchored_panel.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ai/asr_client.dart';
import '../../ai/llm_client.dart';
import '../../ai/voice_polisher.dart';
import '../../ai/voice_recorder.dart';
import '../../tokens/app_tokens.dart';
import '../../local_agent/routing.dart'
    show privateModeProvider, voiceCancelEpochProvider, refusesCloud;
import '../../settings/model_pool.dart' show AiCapability;
import '../../settings/model_pool_page.dart' show AiCapabilitiesPage;
import '../../settings/voice_haptics.dart';
import '../attachment.dart';
import '../attachment_album.dart';
import '../attachment_album_page.dart';
import '../attachment_cache.dart';
import '../attachment_channel.dart';
import '../attachment_image_fit.dart';
import '../attachment_payload.dart';
import '../attachment_rules.dart';
import '../capsule_state.dart';
import '../chat_controller.dart';
import '../chat_state.dart';
import '../composer_rules.dart';
import '../nav_intent.dart';
import '../prompts.dart';
import '../voice_input.dart';
import '../voice_permission.dart';
import '../voice_polish_providers.dart';
import '../voice_submission.dart';
import '../../widgets/line_icons.dart';
import 'composer_capsule.dart';
import 'attachment_composer_parts.dart';
import 'attachment_widgets.dart';
import 'voice_hold_surface.dart';
import 'voice_recording_overlay.dart';

/// 拍照预览的三个出口。
enum _CameraPreviewChoice { use, retake, cancel }

/// Bottom conversation input with a capsule layout and press-and-hold voice.
class ChatComposer extends ConsumerStatefulWidget {
  /// Creates the composer.
  const ChatComposer({
    super.key,
    required this.initialText,
    required this.onSend,
    required this.onDraftChanged,
    this.voiceAvailability = AgentAvailability.noKey,
    this.voiceRecorder,
    this.asrClient,
    this.voicePolisher,
    this.onOpenAppSettings,
    this.onHoldHaptic,
    this.onAttachmentChanged,
    this.onVoiceSubmitted,
    this.onRecordingChanged,
    this.onTranscript,
    this.layoutBuilder,
  });

  /// Initial draft restored from the chat controller.
  final String initialText;

  /// Sends a draft with its originating channel.
  final void Function(String text, DraftOrigin origin) onSend;

  /// Reports draft edits and their current origin.
  final void Function(String text, DraftOrigin origin) onDraftChanged;

  /// Current connectivity and key availability.
  final AgentAvailability voiceAvailability;

  /// Optional recorder override, primarily for tests.
  final VoiceRecorder? voiceRecorder;

  /// Optional speech recognition override, primarily for tests.
  final AsrClient? asrClient;

  /// Optional transcript polisher override, primarily for tests.
  final VoicePolisher? voicePolisher;

  /// Opens the operating-system microphone settings.
  final Future<bool> Function()? onOpenAppSettings;

  /// Optional override called once when recording has actually started.
  final VoidCallback? onHoldHaptic;

  /// 待发送的成功附件变了（添加 / 移除 / 发送后清空）时回报。
  ///
  /// 页面据此记住待发送附件，在 [onSend] 触发时交给控制器——**[onSend] 的
  /// 函数类型不变**（现有调用点与测试不用改）。不给 = 输入区不向外报附件。
  final ValueChanged<List<ChatAttachment>>? onAttachmentChanged;

  /// Receives a voice message synchronously on release, before ASR completes.
  final ValueChanged<VoiceSubmission>? onVoiceSubmitted;

  /// Drives the page-level glow without resizing the original gesture surface.
  final ValueChanged<VoiceRecordingDisplay>? onRecordingChanged;

  /// 当前长按的实时听写全文，独立于输入草稿。
  final ValueChanged<String?>? onTranscript;

  /// Lays out the input area alongside the message list on the chat page.
  /// A null top padding means accessories sit above the capsule.
  final Widget Function(Widget composer, double? capsuleTopPadding)?
  layoutBuilder;

  @override
  ConsumerState<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends ConsumerState<ChatComposer> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText,
  );
  late final FocusNode _focusNode = FocusNode()..addListener(_onFocusChanged);

  late DraftOrigin _origin = _initialOrigin(widget.initialText);
  late ComposerState _state = evaluateComposer(
    text: widget.initialText,
    voiceAvailable: false,
  );
  VoiceInputController? _voice;
  bool _suppressListener = false;
  bool _permissionDenied = false;
  bool _cancelArmed = false;
  bool _holdingVoice = false;
  bool _submissionInFlight = false;
  int _draftRevision = 0;
  VoiceRecordingDisplay _lastRecordingDisplay = VoiceRecordingDisplay.hidden;

  /// 待发送附件草稿，按选择顺序保存。
  final List<DraftAttachment> _attachments = <DraftAttachment>[];
  int _nextAttachmentId = 1;

  /// 原生拍照 / 选文件在途（期间相机钮与加号置灰）。
  bool _attachmentBusy = false;
  final _panelOverlay = OverlayPortalController();
  bool _panelOpen = false;
  bool _sendPreparing = false;
  PhotoAccessStatus? _photoAccess;
  bool _loadingRecent = false;
  String? _recentError;
  final _recentPhotos = <DevicePhoto>[];
  final _recentIds = <int>{};
  int _photoRequest = 0;
  int? _nextPhotoOffset;
  AlbumCursor? _photoCursor;
  final Map<int, String> _recentPhotoDrafts = <int, String>{};
  bool _recordingHapticSent = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
    _voice = createVoiceInput(
      ref,
      recorder: widget.voiceRecorder,
      asrClient: widget.asrClient,
      polisher: widget.voicePolisher,
    )..addListener(_onVoiceStateChanged);
    _voice!.onRecognized = _onVoiceRecognized;
    _voice!.onTranscript = (text) => widget.onTranscript?.call(text);
    _voice!.sendsAsMessage = _sendsAsMessage;
    _voice!.onSubmitted = widget.onVoiceSubmitted == null
        ? null
        : _onVoiceSubmitted;
  }

  @override
  void didUpdateWidget(ChatComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _voice!.onSubmitted = widget.onVoiceSubmitted == null
        ? null
        : _onVoiceSubmitted;
    if (widget.initialText != _controller.text) {
      _draftRevision++;
      _suppressListener = true;
      _controller.value = TextEditingValue(
        text: widget.initialText,
        selection: TextSelection.collapsed(offset: widget.initialText.length),
      );
      _suppressListener = false;
      _state = _evaluate(widget.initialText);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _controller.dispose();
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    _voice?.removeListener(_onVoiceStateChanged);
    _voice?.dispose();
    super.dispose();
  }

  DraftOrigin _initialOrigin(String text) =>
      text.trim().isEmpty ? DraftOrigin.none : DraftOrigin.handTyped;

  void _onFocusChanged() {
    if (!mounted) return;
    if (_focusNode.hasFocus && _panelOpen) {
      _closePanel();
      return;
    }
    setState(() {});
  }

  void _onChanged() {
    if (_suppressListener) return;
    _draftRevision++;
    _origin = resolveDraftOrigin(text: _controller.text, current: _origin);
    setState(() {
      _state = _evaluate(_controller.text);
    });
    widget.onDraftChanged(_controller.text, _origin);
  }

  /// 输入区状态（文本 + 是否带附件；带了附件时空白也可发送）。
  ComposerState _evaluate(String text) {
    return evaluateComposer(
      text: text,
      voiceAvailable: _voiceBlock == VoiceBlockReason.none,
      hasAttachment: _readyAttachments.isNotEmpty,
    );
  }

  List<ChatAttachment> get _readyAttachments => <ChatAttachment>[
    for (final draft in _attachments)
      if (draft.attachment != null) draft.attachment!,
  ];

  bool get _hasProcessingAttachment =>
      _attachments.any((draft) => draft.isProcessing);

  bool get _hasSendContent =>
      _state.text.trim().isNotEmpty ||
      (_readyAttachments.isNotEmpty && !_attachmentBusy);

  bool get _canSend =>
      _state.canSend &&
      !_attachmentBusy &&
      !_sendPreparing &&
      !_hasProcessingAttachment;

  bool get _actionsEnabled =>
      !_attachmentBusy &&
      !_sendPreparing &&
      !_holdingVoice &&
      !(_voice?.state.phase == VoiceInputPhase.recording);

  void _send() {
    if (!_canSend) {
      if (_hasProcessingAttachment) _showFeedback(ChatCopy.attachmentReading);
      return;
    }
    if (_needsImageBudgetPreflight()) {
      unawaited(_sendAfterPreflight());
      return;
    }
    _commitSend();
  }

  void _commitSend() {
    final text = _controller.text;
    final origin = _origin;
    widget.onSend(text, origin);
    _setDraft('');
    widget.onDraftChanged('', DraftOrigin.none);
    _clearAttachment();
  }

  Future<void> _sendAfterPreflight() async {
    final before = _readyAttachments;
    final ok = await _preflightImages();
    if (!mounted || !ok) return;
    if (!_canSend || !_sameAttachments(before, _readyAttachments)) return;
    _commitSend();
  }

  /// 整条消息的图片 data URL 合计是否超过模型预算（需要先压缩再发）。
  ///
  /// 缺文件的附件不在这里拦截：照旧交给发送链路，在失败气泡上如实报原因。
  bool _needsImageBudgetPreflight() {
    final loader = ref.read(attachmentPayloadProvider);
    final lengths = <int>[];
    for (final attachment in _readyAttachments) {
      if (attachment.isImage()) {
        final path = attachment.path;
        if (path == null || path.isEmpty) return false;
        final file = File(path);
        if (!file.existsSync()) return false;
        lengths.add(file.lengthSync());
      } else if (attachment.isPdf()) {
        for (final page in capAttachmentPages(attachment.pages)) {
          final file = File(page.path);
          if (!file.existsSync()) return false;
          lengths.add(file.lengthSync());
        }
      }
    }
    if (lengths.isEmpty) return false;
    return !attachmentDataUrlsFitBudget(
      lengths,
      budgetBytes: loader.imageBudgetBytes,
    );
  }

  /// 发送前压缩整条消息的图片：压不下来（或图片损坏）时保留草稿并提示原因。
  Future<bool> _preflightImages() async {
    setState(() {
      _sendPreparing = true;
      _state = _evaluate(_controller.text);
    });
    _showFeedback(ChatCopy.attachmentCompressing);
    final loader = ref.read(attachmentPayloadProvider);
    final result = await loader.loadAll(
      _readyAttachments,
      imageBudgetBytes: loader.imageBudgetBytes,
    );
    if (!mounted) return false;
    setState(() {
      _sendPreparing = false;
      _state = _evaluate(_controller.text);
    });
    final failure = result.failure;
    if (failure != null &&
        (failure.code == AttachmentErrorCode.imageBudgetExceeded ||
            failure.code == AttachmentErrorCode.decodeFailed)) {
      _showFeedback(failure.message);
      return false;
    }
    _clearFeedback();
    return true;
  }

  void _setDraft(String text, {DraftOrigin? origin}) {
    _draftRevision++;
    _suppressListener = true;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _suppressListener = false;
    _origin = origin ?? _initialOrigin(text);
    _state = _evaluate(text);
    if (mounted) setState(() {});
  }

  // ── 附件（拍照 / 选文件 → 附件条；第二层契约）──────────────────────────

  /// 相机钮：附件能力打开 → 调起相机；没打开 → 保留「暂不可用」兜底提示。
  void _onCameraTap() {
    _focusNode.unfocus();
    _closePanel();
    if (!kAttachmentsEnabled) {
      _showActionHint(ChatCopy.cameraNotAvailable);
      return;
    }
    if (!_actionsEnabled) return;
    if (remainingAttachmentQuota(_attachments, AttachmentQuota.image) == 0) {
      _showFeedback(ChatCopy.attachmentImageQuotaExceeded);
      return;
    }
    unawaited(_pickAttachment(AttachmentSource.camera));
  }

  /// 加号：展开 / 收起附件面板（相机 / 相册 / 文件 / 最近照片）。
  void _onAttachTap() {
    if (!kAttachmentsEnabled) {
      _showActionHint(ChatCopy.attachNotAvailable);
      return;
    }
    if (!_actionsEnabled) return;
    if (!_panelOpen &&
        remainingAttachmentQuota(_attachments, AttachmentQuota.image) == 0 &&
        remainingAttachmentQuota(_attachments, AttachmentQuota.file) == 0) {
      _showFeedback(ChatCopy.attachmentAllQuotasReached);
      return;
    }
    _focusNode.unfocus();
    setState(() => _panelOpen = !_panelOpen);
    if (_panelOpen) {
      _panelOverlay.show();
      unawaited(_refreshPhotoAccess());
    } else {
      _panelOverlay.hide();
    }
  }

  void _closePanel() {
    if (_panelOpen) {
      _panelOverlay.hide();
      setState(() => _panelOpen = false);
    }
  }

  void _panelCamera() {
    _closePanel();
    _onCameraTap();
  }

  void _panelFile() {
    _closePanel();
    if (!_actionsEnabled) return;
    unawaited(_pickAttachment(AttachmentSource.file));
  }

  void _panelOpenAlbum() {
    _closePanel();
    unawaited(_openAlbum());
  }

  void _panelSystemPicker() {
    _closePanel();
    if (!_actionsEnabled) return;
    unawaited(_pickAttachment(AttachmentSource.gallery));
  }

  Future<void> _refreshPhotoAccess({bool request = false}) async {
    final requestId = ++_photoRequest;
    _recentPhotos.clear();
    _recentIds.clear();
    _nextPhotoOffset = 0;
    _photoCursor = null;
    setState(() {
      _loadingRecent = true;
      _recentError = null;
    });
    final channel = ref.read(attachmentAlbumProvider);
    var status = await channel.photoAccess();
    if (!_currentPanel(requestId)) return;
    if (request &&
        (status == PhotoAccessStatus.prompt ||
            status == PhotoAccessStatus.denied)) {
      status = await channel.requestPhotoAccess();
    }
    if (!_currentPanel(requestId)) return;
    setState(() {
      _photoAccess = status;
      _loadingRecent = false;
    });
    if (status == PhotoAccessStatus.granted) await _loadRecentPhotos();
  }

  bool _currentPanel(int id) => mounted && _panelOpen && id == _photoRequest;

  Future<void> _allowPhotoAccess() => _refreshPhotoAccess(request: true);

  Future<void> _loadRecentPhotos() async {
    final offset = _nextPhotoOffset;
    final requestId = _photoRequest;
    if (offset == null || _loadingRecent || !_currentPanel(requestId)) return;
    setState(() {
      _loadingRecent = true;
      _recentError = null;
    });
    try {
      final columns = (MediaQuery.sizeOf(context).width / 76).ceil();
      final limit = (columns * 2 + 4).clamp(16, 60);
      final page = await ref
          .read(attachmentAlbumProvider)
          .queryPhotos(offset: offset, limit: limit, before: _photoCursor);
      if (!_currentPanel(requestId)) return;
      _recentPhotos.addAll(
        page.photos.where((photo) => _recentIds.add(photo.id)),
      );
      _photoCursor = page.nextCursor;
      _nextPhotoOffset = page.hasMore && page.nextOffset > offset
          ? page.nextOffset
          : null;
    } on AttachmentAlbumException catch (error) {
      if (!_currentPanel(requestId)) return;
      _recentError = error.message;
      if (error.code == AttachmentErrorCode.permissionDenied) {
        _photoAccess = PhotoAccessStatus.denied;
        _recentPhotos.clear();
        _recentIds.clear();
      }
    } on Object {
      if (_currentPanel(requestId)) {
        _recentError = ChatCopy.attachmentAlbumUnavailable;
      }
    } finally {
      if (_currentPanel(requestId)) setState(() => _loadingRecent = false);
    }
  }

  Future<void> _openAlbum() async {
    if (!_actionsEnabled) return;
    final remaining = remainingAttachmentQuota(
      _attachments,
      AttachmentQuota.image,
    );
    if (remaining <= 0) {
      _showFeedback(ChatCopy.attachmentImageQuotaExceeded);
      return;
    }
    final result = await Navigator.of(context).push<AttachmentAlbumResult>(
      MaterialPageRoute<AttachmentAlbumResult>(
        builder: (_) => AttachmentAlbumPage(remainingImages: remaining),
      ),
    );
    if (!mounted || result == null) return;
    if (result.useSystemPicker) {
      await _pickAttachment(AttachmentSource.gallery);
      return;
    }
    if (result.photoIds.isEmpty) return;
    await _processAlbumPhotos(result.photoIds);
  }

  Future<void> _processAlbumPhotos(List<int> ids) async {
    if (_attachmentBusy || ids.isEmpty) return;
    final cacheDirectory = ref.read(attachmentCacheDirectoryProvider);
    setState(() => _attachmentBusy = true);
    _clearFeedback();
    AttachmentPickResult result;
    try {
      result = await ref
          .read(attachmentAlbumProvider)
          .processPhotos(
            ids,
            limit: remainingAttachmentQuota(
              _attachments,
              AttachmentQuota.image,
            ),
          );
    } on Object {
      result = AttachmentPickResult.failed(
        attachmentFailureOf(AttachmentErrorCode.failed),
      );
    }
    if (!mounted) {
      unawaited(
        deleteAttachmentArtifacts(
          result.items
              .map((item) => item.attachment)
              .whereType<ChatAttachment>(),
          cacheDirectory: cacheDirectory,
        ),
      );
      return;
    }
    final added = _applyPickResult(result, source: AttachmentSource.gallery);
    if (ids.length == 1 && added.length == 1) {
      _recentPhotoDrafts[ids.single] = added.single;
    }
  }

  Future<void> _onToggleRecent(DevicePhoto photo) async {
    if (_attachmentBusy || _sendPreparing) return;
    final draftId = _recentPhotoDrafts[photo.id];
    if (draftId != null && _attachments.any((draft) => draft.id == draftId)) {
      _recentPhotoDrafts.remove(photo.id);
      _removeAttachment(draftId);
      return;
    }
    if (remainingAttachmentQuota(_attachments, AttachmentQuota.image) <= 0) {
      _showFeedback(ChatCopy.attachmentImageQuotaExceeded);
      return;
    }
    await _processAlbumPhotos(<int>[photo.id]);
  }

  List<int> get _selectedRecentIds {
    final byDraft = <String, int>{
      for (final entry in _recentPhotoDrafts.entries) entry.value: entry.key,
    };
    return <int>[for (final draft in _attachments) ?byDraft[draft.id]];
  }

  void _previewDraft(DraftAttachment draft) {
    final image = draft.attachment;
    if (image == null || !image.isImage()) return;
    final images = <ChatAttachment>[
      for (final item in _attachments)
        if (item.attachment?.isImage() == true) item.attachment!,
    ];
    final index = images.indexOf(image);
    unawaited(
      openAttachmentPreview(
        context,
        images: images,
        initialIndex: index < 0 ? 0 : index,
      ),
    );
  }

  /// 拍照 / 相册 / 文件多选 → 按原顺序追加成功项与逐项失败卡。
  Future<void> _pickAttachment(AttachmentSource source) async {
    if (_attachmentBusy) return;
    final cacheDirectory = ref.read(attachmentCacheDirectoryProvider);
    setState(() {
      _attachmentBusy = true;
    });
    _clearFeedback();
    AttachmentPickResult result;
    try {
      final channel = ref.read(attachmentChannelProvider);
      result = switch (source) {
        AttachmentSource.camera => await channel.takePhoto(),
        AttachmentSource.gallery => await channel.pickImages(
          remainingAttachmentQuota(_attachments, AttachmentQuota.image),
        ),
        AttachmentSource.file => await channel.pickFiles(
          remainingAttachmentQuota(_attachments, AttachmentQuota.file),
          imageLimit: remainingAttachmentQuota(
            _attachments,
            AttachmentQuota.image,
          ),
        ),
      };
    } on Object {
      // 契约里通道实装一律不抛；真抛了也只提示一句，不让输入区崩掉。
      result = AttachmentPickResult.failed(
        attachmentFailureOf(AttachmentErrorCode.failed),
      );
    }
    if (!mounted) {
      unawaited(
        deleteAttachmentArtifacts(
          result.items
              .map((item) => item.attachment)
              .whereType<ChatAttachment>(),
          cacheDirectory: cacheDirectory,
        ),
      );
      return;
    }
    if (source == AttachmentSource.camera) {
      await _reviewCameraResult(result, cacheDirectory);
      return;
    }
    _applyPickResult(result, source: source);
  }

  /// 系统相机返回后先预览：使用照片才入草稿；重拍成功替换候选。
  Future<void> _reviewCameraResult(
    AttachmentPickResult result,
    Future<Directory> Function() cacheDirectory,
  ) async {
    var candidate = result;
    while (mounted) {
      final attachment =
          candidate.failure == null &&
              candidate.itemFailures.isEmpty &&
              candidate.attachments.length == 1
          ? candidate.attachments.single
          : null;
      if (attachment == null) {
        _applyPickResult(candidate, source: AttachmentSource.camera);
        return;
      }
      final choice = await _showCameraPreview(attachment);
      if (!mounted) {
        await deleteAttachmentArtifacts(
          candidate.attachments,
          cacheDirectory: cacheDirectory,
        );
        return;
      }
      if (choice == _CameraPreviewChoice.use) {
        _applyPickResult(candidate, source: AttachmentSource.camera);
        return;
      }
      if (choice == _CameraPreviewChoice.retake) {
        AttachmentPickResult next;
        try {
          next = await ref.read(attachmentChannelProvider).takePhoto();
        } on Object {
          next = AttachmentPickResult.failed(
            attachmentFailureOf(AttachmentErrorCode.failed),
          );
        }
        if (!mounted) {
          await deleteAttachmentArtifacts(<ChatAttachment>[
            ...candidate.attachments,
            ...next.attachments,
          ], cacheDirectory: cacheDirectory);
          return;
        }
        if (next.isCancelled()) continue;
        unawaited(
          deleteAttachmentArtifacts(
            candidate.attachments,
            cacheDirectory: cacheDirectory,
          ),
        );
        candidate = next;
        continue;
      }
      await deleteAttachmentArtifacts(
        candidate.attachments,
        cacheDirectory: cacheDirectory,
      );
      if (mounted) {
        setState(() {
          _attachmentBusy = false;
        });
      }
      _clearFeedback();
      return;
    }
  }

  Future<_CameraPreviewChoice?> _showCameraPreview(ChatAttachment attachment) {
    return showDialog<_CameraPreviewChoice>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const Key('camera-preview-dialog'),
        title: const Text('照片预览'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Center(
              child: AttachmentThumb(
                key: const Key('camera-preview-photo'),
                attachment: attachment,
                size: 180,
                fallbackToIcon: true,
              ),
            ),
            const SizedBox(height: 12),
            const Text('照片将作为附件，点击发送后进入主对话。'),
          ],
        ),
        actions: <Widget>[
          TextButton(
            key: const Key('camera-preview-cancel'),
            onPressed: () =>
                Navigator.of(dialogContext).pop(_CameraPreviewChoice.cancel),
            child: const Text('取消'),
          ),
          TextButton(
            key: const Key('camera-preview-retake'),
            onPressed: () =>
                Navigator.of(dialogContext).pop(_CameraPreviewChoice.retake),
            child: const Text('重拍'),
          ),
          FilledButton(
            key: const Key('camera-preview-use'),
            onPressed: () =>
                Navigator.of(dialogContext).pop(_CameraPreviewChoice.use),
            child: const Text('使用照片'),
          ),
        ],
      ),
    );
  }

  /// 把一次选择结果并入草稿，返回新加入的就绪草稿 ID（按选择顺序）。
  List<String> _applyPickResult(
    AttachmentPickResult result, {
    required AttachmentSource source,
  }) {
    final before = _readyAttachments;
    final added = <String>[];
    final problems = <String>[];
    final overallFailure = result.failure;
    if (overallFailure != null) problems.add(overallFailure.message);
    var usedImages = attachmentQuotaUsed(_attachments, AttachmentQuota.image);
    var usedFiles = attachmentQuotaUsed(_attachments, AttachmentQuota.file);
    setState(() {
      _attachmentBusy = false;
      for (final item in result.items) {
        final attachment = item.attachment;
        if (attachment != null) {
          final quota = attachment.quota;
          final allowed = quota == AttachmentQuota.image
              ? usedImages < kMaxChatImages
              : usedFiles < kMaxChatFiles;
          if (!allowed) {
            final failure = attachmentFailureOf(
              quota == AttachmentQuota.image
                  ? AttachmentErrorCode.imageQuotaExceeded
                  : AttachmentErrorCode.fileQuotaExceeded,
            );
            _attachments.add(
              DraftAttachment.failed(
                id: 'a${_nextAttachmentId++}',
                source: source,
                failure: AttachmentFailure(
                  code: failure.code,
                  message: failure.message,
                  name: attachment.name,
                ),
              ),
            );
            problems.add('${attachment.name}：${failure.message}');
            continue;
          }
          if (quota == AttachmentQuota.image) {
            usedImages += 1;
          } else {
            usedFiles += 1;
          }
          final id = 'a${_nextAttachmentId++}';
          _attachments.add(
            DraftAttachment.ready(
              id: id,
              source: source,
              attachment: attachment,
            ),
          );
          added.add(id);
          continue;
        }
        final failure = item.failure;
        if (failure == null) continue;
        _attachments.add(
          DraftAttachment.failed(
            id: 'a${_nextAttachmentId++}',
            source: source,
            failure: failure,
          ),
        );
        final name = failure.name;
        problems.add(
          name == null || name.isEmpty
              ? failure.message
              : '$name：${failure.message}',
        );
      }
      _state = _evaluate(_controller.text);
    });
    if (!_sameAttachments(before, _readyAttachments)) {
      widget.onAttachmentChanged?.call(_readyAttachments);
    }
    if (problems.isNotEmpty) _showFeedback(problems.join('\n'));
    return added;
  }

  void _removeAttachment(String id) {
    if (_holdingVoice) return;
    final before = _readyAttachments;
    setState(() {
      _attachments.removeWhere((draft) => draft.id == id);
      _recentPhotoDrafts.removeWhere((_, draftId) => draftId == id);
      _state = _evaluate(_controller.text);
    });
    if (!_sameAttachments(before, _readyAttachments)) {
      widget.onAttachmentChanged?.call(_readyAttachments);
    }
  }

  /// 清掉全部待发送附件并回报页面（发送后清空 / 缓存清理）。
  void _clearAttachment() {
    if (_attachments.isEmpty) return;
    setState(() {
      _attachments.clear();
      _recentPhotoDrafts.clear();
      _state = _evaluate(_controller.text);
    });
    widget.onAttachmentChanged?.call(const <ChatAttachment>[]);
  }

  static bool _sameAttachments(List<ChatAttachment> a, List<ChatAttachment> b) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index += 1) {
      if (a[index] != b[index]) return false;
    }
    return true;
  }

  void _onVoiceHold() {
    _clearFeedback();
    final phase = _voice?.state.phase;
    if (phase == VoiceInputPhase.recognizing ||
        phase == VoiceInputPhase.polishing ||
        (_submissionInFlight && phase == VoiceInputPhase.recording)) {
      _showFeedback('正在思考，请稍候。');
      return;
    }
    if (_voiceBlock != VoiceBlockReason.none) {
      _showBlockedVoice();
      return;
    }
    _holdingVoice = true;
    _submissionInFlight = false;
    _recordingHapticSent = false;
    unawaited(_voice?.press());
  }

  void _onVoiceRelease() {
    _holdingVoice = false;
    _cancelArmed = false;
    _reportRecording();
    if (mounted) setState(() {});
    unawaited(_voice?.release());
  }

  void _onVoiceCancel() {
    _holdingVoice = false;
    _cancelArmed = false;
    _reportRecording();
    _clearFeedback();
    if (mounted) setState(() {});
    unawaited(_voice?.cancel());
  }

  void _onVoiceSubmitted(VoiceSubmission submission) {
    if (!mounted) return;
    _holdingVoice = false;
    _cancelArmed = false;
    _submissionInFlight = true;
    _reportRecording();
    // Page captures its attachment snapshot before this composer clears it.
    widget.onVoiceSubmitted?.call(submission);
    _setDraft('');
    widget.onDraftChanged('', DraftOrigin.none);
    _clearAttachment();
    final submittedRevision = _draftRevision;
    unawaited(
      submission.result.then((result) {
        if (!mounted || !result.tooLong) return;
        // Do not overwrite any typing started while recognition was pending.
        if (_draftRevision == submittedRevision &&
            _controller.text.isEmpty &&
            _attachments.isEmpty) {
          // 本轮提交已消耗开关。回填原文仍属于这次受保护的录音。
          if (submission.localOnly || refusesCloud(result.text)) {
            ref.read(privateModeProvider.notifier).setEnabled(true);
          }
          _setDraft(result.text, origin: voiceFilledOrigin);
          widget.onDraftChanged(result.text, voiceFilledOrigin);
          _showFeedback(ChatCopy.voiceTooLongFilled);
        }
      }),
    );
  }

  void _onVoiceRecognized(String text) {
    if (!mounted) return;
    final tooLong = text.runes.length > kMaxInputChars;
    if (tooLong || _voice?.transcriptTooLong == true) {
      _setDraft(text, origin: voiceFilledOrigin);
      widget.onDraftChanged(text, voiceFilledOrigin);
      _showFeedback(ChatCopy.voiceTooLongFilled);
      return;
    }
    if (_needsImageBudgetPreflight()) {
      unawaited(_voiceSendAfterPreflight(text));
      return;
    }
    _commitVoiceSend(text);
  }

  void _commitVoiceSend(String text) {
    widget.onSend(text, DraftOrigin.voice);
    _setDraft('');
    widget.onDraftChanged('', DraftOrigin.none);
    // 语音直发同样带上待发送附件（页面在 onSend 里交给控制器），发完清空。
    _clearAttachment();
  }

  Future<void> _voiceSendAfterPreflight(String text) async {
    final before = _readyAttachments;
    final ok = await _preflightImages();
    if (!mounted) return;
    if (!ok) {
      _setDraft(text, origin: voiceFilledOrigin);
      widget.onDraftChanged(text, voiceFilledOrigin);
      return;
    }
    if (!_sameAttachments(before, _readyAttachments)) return;
    _commitVoiceSend(text);
  }

  /// 这次语音交付会不会真的作为消息发出。
  ///
  /// 与页面同一口径（`ChatPage._onSend` → `ChatController.send`）：**不带附件**
  /// 且命中本地导航命令（「打开设置」「打开数据中心」）时只跳页、不入流 ——
  /// 那不是「发送」，语音流程就不该提示「语音已整理并发送。」。
  bool _sendsAsMessage(String text) =>
      _readyAttachments.isNotEmpty || parseNavIntent(text) == null;

  void _onVoiceStateChanged() {
    final voice = _voice;
    if (voice == null) return;
    if (voice.state.permissionDenied) _permissionDenied = true;
    if (!mounted) return;
    if (_holdingVoice &&
        voice.state.phase == VoiceInputPhase.recording &&
        !_recordingHapticSent) {
      _recordingHapticSent = true;
      if (widget.onHoldHaptic != null) {
        widget.onHoldHaptic!();
      } else {
        final strength = ref.read(voiceHapticStrengthProvider).asData?.value;
        if (strength != null) {
          unawaited(ref.read(voiceHapticsProvider).play(strength));
        }
      }
    }
    _reportRecording();
    if (voice.state.phase == VoiceInputPhase.idle && !voice.transcriptTooLong) {
      _clearFeedback();
      if (voice.warning.isNotEmpty) _showFeedback(voice.warning);
    }
    if (voice.state.phase == VoiceInputPhase.failed &&
        !_submissionInFlight &&
        voice.state.message != null) {
      _showFeedback(
        voice.state.message!,
        openSettings: voice.state.permissionDenied,
      );
    }
    setState(() {});
  }

  void _reportRecording() {
    final recording =
        _holdingVoice && _voice?.state.phase == VoiceInputPhase.recording;
    final display = !recording
        ? VoiceRecordingDisplay.hidden
        : _cancelArmed
        ? VoiceRecordingDisplay.cancelArmed
        : VoiceRecordingDisplay.recording;
    if (display == _lastRecordingDisplay) return;
    _lastRecordingDisplay = display;
    widget.onRecordingChanged?.call(display);
  }

  VoiceBlockReason get _voiceBlock => resolveVoiceBlock(
    availability: voiceAvailability(
      ref.read(voiceRoutingProvider),
      widget.voiceAvailability,
    ),
    origin: _origin,
    permissionDenied: _permissionDenied,
  );

  Future<void> _openAppSettings() async {
    final opened = await (widget.onOpenAppSettings ?? openAppSettings)();
    if (!mounted) return;
    if (opened) {
      setState(() => _permissionDenied = false);
    } else {
      _showFeedback(ChatCopy.voicePermissionManualPath);
    }
  }

  void _showActionHint(String text) {
    _showFeedback(text);
  }

  void _clearFeedback() {
    ScaffoldMessenger.maybeOf(context)?.removeCurrentSnackBar();
  }

  void _showFeedback(
    String message, {
    bool openSettings = false,
    bool chooseAsr = false,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          persist: false,
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
          action: openSettings
              ? SnackBarAction(label: '去设置', onPressed: _openAppSettings)
              : chooseAsr
              ? SnackBarAction(
                  label: '选择模型',
                  onPressed: () {
                    if (!mounted) return;
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            const AiCapabilitiesPage(initial: AiCapability.asr),
                      ),
                    );
                  },
                )
              : null,
        ),
      );
  }

  void _showBlockedVoice() {
    _showFeedback(
      _blockText(_voiceBlock),
      openSettings: _voiceBlock == VoiceBlockReason.permissionDenied,
      chooseAsr:
          _voiceBlock == VoiceBlockReason.noKey &&
          ref.read(voiceRoutingProvider).missingAsr,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(voiceRoutingProvider);
    ref.watch(voiceHapticStrengthProvider);
    ref.listen(voiceCancelEpochProvider, (_, _) {
      _draftRevision++;
      _onVoiceCancel();
    });
    ref.listen(privateModeProvider, (_, enabled) {
      if (enabled) _voice?.restrictToDevice();
    });
    // 附件缓存整目录被删（清空对话历史 / 清空全部数据）→ 待发送附件的缓存文件
    // 已不存在：同步移除附件条并回报页面。不摘的话附件条照旧显示，随后发送
    // 必报「附件文件已失效」。
    ref.listen<int>(attachmentCacheClearedProvider, (previous, next) {
      // Invalidate late transcripts even when there is no pending attachment.
      _draftRevision++;
      final hadAttachments = _attachments.isNotEmpty;
      _clearAttachment();
      if (hadAttachments) _showFeedback(ChatCopy.attachmentCacheCleared);
    });
    ref.listen<ChatState>(chatControllerProvider, (previous, next) {
      if (previous == null) return;
      final nextById = {for (final entry in next.entries) entry.id: entry};
      final interrupted = previous.entries.any(
        (entry) =>
            entry.voiceStatus == VoiceMessageStatus.processing &&
            (nextById[entry.id] == null ||
                nextById[entry.id]!.status == ChatStatus.abandoned),
      );
      // Clear-history cancels before its first await, including failed clears.
      if (interrupted) _draftRevision++;
    });
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final voice = _voice;
    final phase = voice?.state.phase ?? VoiceInputPhase.idle;
    final recording = _holdingVoice && phase == VoiceInputPhase.recording;
    final captureBusy = _holdingVoice || phase == VoiceInputPhase.recording;
    final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;
    final bottomInset = keyboardHeight > 0
        ? 0.0
        : MediaQuery.paddingOf(context).bottom;

    const topPadding = AppSpacing.sp2;
    final composer = Padding(
      key: const Key('chat-composer'),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.sp4,
        topPadding,
        AppSpacing.sp4,
        AppSpacing.sp2 + bottomInset,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_attachments.isNotEmpty) ...<Widget>[
            AttachmentDraftStrip(
              drafts: _attachments,
              onRemove: (id) {
                if (_sendPreparing) return;
                _removeAttachment(id);
              },
              onPreview: _previewDraft,
            ),
            const SizedBox(height: 6),
          ],
          if (_state.showCounter)
            Padding(
              key: const Key('chat-counter'),
              padding: const EdgeInsets.only(bottom: 6),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  _state.counterText,
                  style: TextStyle(
                    fontSize: AppFontScale.micro.size,
                    color: _state.overLimit
                        ? tokens.color('danger')
                        : tokens.color('sub'),
                  ),
                ),
              ),
            ),
          ComposerCapsule(
            recording: recording,
            cancelArmed: _cancelArmed,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                _capsuleAction(
                  key: const Key('chat-camera-button'),
                  label: '拍照',
                  icon: 'camera',
                  onTap: _attachmentBusy || captureBusy || _sendPreparing
                      ? null
                      : _onCameraTap,
                ),
                Expanded(
                  child: VoiceHoldSurface(
                    enabled: _voiceBlock == VoiceBlockReason.none,
                    onBlockedHold: _voiceBlock == VoiceBlockReason.handTyped
                        ? null
                        : _showBlockedVoice,
                    holdDelay: _origin == DraftOrigin.voice
                        ? kVoiceDraftHoldDelay
                        : kEmptyVoiceHoldDelay,
                    canStartHold: () =>
                        _origin != DraftOrigin.voice ||
                        _controller.selection.isCollapsed,
                    onTap: () => _focusNode.requestFocus(),
                    onPrepare: ref.read(voiceRoutingProvider).streaming
                        ? _voice?.prepareTranscription
                        : null,
                    onHold: _onVoiceHold,
                    onRelease: _onVoiceRelease,
                    onCancel: _onVoiceCancel,
                    onCancelArmedChanged: (armed) {
                      setState(() => _cancelArmed = armed);
                      _reportRecording();
                    },
                    semanticHint: recording
                        ? '正在录音，${_cancelArmed ? '松开取消' : '松开发送，上滑取消'}'
                        : _voiceBlock != VoiceBlockReason.none
                        ? _blockText(_voiceBlock)
                        : '长按开始录音，松开发送，上滑取消',
                    // 高度由输入框决定：外层 Row 的高度无上界，StackFit.expand 会断言无限高。
                    child: Stack(
                      alignment: Alignment.center,
                      children: <Widget>[
                        Opacity(
                          opacity: recording ? 0 : 1,
                          child: IgnorePointer(
                            ignoring: recording,
                            child: ExcludeFocus(
                              excluding: recording,
                              // 超长语音稿回填时输入区不得撑出屏幕（沿用旧版高度上限，超出内部滚动）。
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxHeight: kComposerMaxHeight,
                                ),
                                child: TextField(
                                  key: const Key('chat-input'),
                                  controller: _controller,
                                  focusNode: _focusNode,
                                  enableInteractiveSelection:
                                      _controller.text.isNotEmpty,
                                  minLines: 1,
                                  maxLines: null,
                                  keyboardType: TextInputType.multiline,
                                  textInputAction: TextInputAction.send,
                                  onSubmitted: (_) {
                                    if (_focusNode.hasFocus) _send();
                                  },
                                  style: TextStyle(
                                    fontSize: AppFontScale.field.size,
                                    color: tokens.color('text'),
                                  ),
                                  decoration: InputDecoration(
                                    filled: false,
                                    fillColor: null,
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    hintText: '发消息或按住说话',
                                    hintStyle: TextStyle(
                                      fontSize: AppFontScale.field.size,
                                      color: tokens.color('sub'),
                                    ),
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 11,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: IgnorePointer(
                            ignoring: !recording,
                            child: Opacity(
                              opacity: recording ? 1 : 0,
                              child: _recordingPrompt(tokens),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // 加号固定保留；有文字或成功附件时，在其右侧再显示发送钮。
                _capsuleAction(
                  key: const Key('chat-attach-button'),
                  label: _panelOpen ? '收起附件面板' : '添加附件',
                  icon: _panelOpen ? 'close' : 'plus',
                  onTap: _attachmentBusy || captureBusy || _sendPreparing
                      ? null
                      : _onAttachTap,
                ),
                if (_hasSendContent) ...<Widget>[
                  const SizedBox(width: 2),
                  _sendButton(tokens),
                ],
              ],
            ),
          ),
          // 免责文案（方向 C 原型 disc()；提案 §5 第 5 条已裁决「添加」）。
          // 落在本 Column 内：底部安全区由本容器的 padding 承接，页面层不被顶位。
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(
              ChatCopy.aiDisclaimer,
              key: const Key('chat-ai-disclaimer'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppFontScale.micro.size,
                height: AppFontScale.micro.lineHeight,
                color: tokens.color('sub'),
              ),
            ),
          ),
        ],
      ),
    );
    final anchored = AnchoredPanel(
      controller: _panelOverlay,
      above: true,
      inset: AppSpacing.sp4,
      onDismiss: _closePanel,
      panel: AttachmentPanel(
        usedImages: attachmentQuotaUsed(_attachments, AttachmentQuota.image),
        imageLimit: kMaxChatImages,
        photoAccess: _photoAccess,
        recentPhotos: _recentPhotos,
        hasMore: _nextPhotoOffset != null,
        selectedRecentIds: _selectedRecentIds,
        loadingRecent: _loadingRecent,
        recentError: _recentError,
        onCamera: _panelCamera,
        onAlbum: _panelOpenAlbum,
        onFile: _panelFile,
        onOpenAlbum: _panelOpenAlbum,
        onToggleRecent: (photo) => unawaited(_onToggleRecent(photo)),
        onAllowPhotos: () => unawaited(_allowPhotoAccess()),
        onSystemPicker: _panelSystemPicker,
        onOpenSettings: () => unawaited(openAppSettings()),
        onRetryRecent: () => unawaited(_loadRecentPhotos()),
      ),
      child: composer,
    );
    final hasAccessories = _attachments.isNotEmpty || _state.showCounter;
    return widget.layoutBuilder?.call(
          anchored,
          hasAccessories ? null : topPadding,
        ) ??
        anchored;
  }

  Widget _capsuleAction({
    required Key key,
    required String label,
    required String icon,
    VoidCallback? onTap,
  }) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: InkWell(
        key: key,
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 44,
          height: 44,
          // 统一线性图标；置灰使用次文字角色。
          child: Center(
            child: LineIcon(
              icon,
              size: 24,
              color: tokens.color(enabled ? 'text' : 'sub'),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sendButton(AppTokenSet tokens) {
    final enabled = _canSend;
    return Semantics(
      button: true,
      enabled: enabled,
      label: '发送',
      child: InkWell(
        key: const Key('chat-send-button'),
        onTap: enabled ? _send : null,
        customBorder: const CircleBorder(),
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: enabled
              ? BoxDecoration(
                  color: tokens.color('send'),
                  shape: BoxShape.circle,
                )
              : null,
          child: LineIcon(
            'send',
            size: 20,
            color: tokens.color(enabled ? 'chart-text' : 'sub'),
          ),
        ),
      ),
    );
  }

  Widget _recordingPrompt(AppTokenSet tokens) => Align(
    alignment: Alignment.centerLeft,
    child: Text(
      _cancelArmed ? '松开取消' : '正在聆听…松开发送',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: AppFontScale.bodySmall.size,
        color: tokens.color(_cancelArmed ? 'danger' : 'sub'),
      ),
    ),
  );

  String _blockText(VoiceBlockReason block) => switch (block) {
    VoiceBlockReason.none => '',
    VoiceBlockReason.noKey =>
      ref.read(voiceRoutingProvider).missingAsr
          ? ref.read(voiceRoutingProvider).missingMessage
          : ChatCopy.voiceBlockedNoKey,
    VoiceBlockReason.offline => ChatCopy.voiceBlockedOffline,
    VoiceBlockReason.permissionDenied => ChatCopy.voiceBlockedPermission,
    VoiceBlockReason.handTyped => ChatCopy.voiceBlockedHandTyped,
  };
}
