// ============================================================================
// chat/widgets/chat_composer.dart —— 底部胶囊输入栏与语音直发。
// ============================================================================

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ai/asr_client.dart';
import '../../ai/llm_client.dart';
import '../../ai/voice_polisher.dart';
import '../../ai/voice_recorder.dart';
import '../../tokens/app_tokens.dart';
import '../../settings/voice_haptics.dart';
import '../attachment.dart';
import '../attachment_cache.dart';
import '../attachment_channel.dart';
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
import 'message_bubble.dart' show AttachmentThumb;
import 'voice_hold_surface.dart';
import 'voice_recording_overlay.dart';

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

  /// 待发送附件变了（带上 / 替换 / 移除 / 发送后清空）时回报。
  ///
  /// 页面据此记住待发送附件，在 [onSend] 触发时交给控制器——**[onSend] 的
  /// 函数类型不变**（现有调用点与测试不用改）。不给 = 输入区不向外报附件。
  final ValueChanged<ChatAttachment?>? onAttachmentChanged;

  /// Receives a voice message synchronously on release, before ASR completes.
  final ValueChanged<VoiceSubmission>? onVoiceSubmitted;

  /// Drives the page-level glow without resizing the original gesture surface.
  final ValueChanged<VoiceRecordingDisplay>? onRecordingChanged;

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

  /// 待发送附件（**单附件**：再次拍照 / 选文件 = 替换）。
  ChatAttachment? _attachment;

  /// 原生拍照 / 选文件在途（期间相机钮与加号置灰）。
  bool _attachmentBusy = false;
  bool _recordingHapticSent = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
    _voice = VoiceInputController(
      recorder: widget.voiceRecorder ?? ref.read(voiceRecorderProvider),
      asrClient: widget.asrClient ?? ref.read(asrClientProvider),
      polisher: widget.voicePolisher ?? ref.read(voicePolisherProvider),
    )..addListener(_onVoiceStateChanged);
    _voice!.onRecognized = _onVoiceRecognized;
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
    if (mounted) setState(() {});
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
      hasAttachment: _attachment != null,
    );
  }

  void _send() {
    if (!_state.canSend) return;
    final text = _controller.text;
    final origin = _origin;
    widget.onSend(text, origin);
    _setDraft('');
    widget.onDraftChanged('', DraftOrigin.none);
    _clearAttachment();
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
    if (kAttachmentsEnabled) {
      unawaited(_pickAttachment(AttachmentSource.camera));
    } else {
      _showActionHint(ChatCopy.cameraNotAvailable);
    }
  }

  /// 加号：附件能力打开 → 调起文件选择器；没打开 → 保留「暂不可用」兜底提示。
  void _onAttachTap() {
    if (kAttachmentsEnabled) {
      unawaited(_pickAttachment(AttachmentSource.file));
    } else {
      _showActionHint(ChatCopy.attachNotAvailable);
    }
  }

  /// 拍照 / 选文件 → 得到附件就放上附件条（已有附件 = **替换**）。
  ///
  /// · 在途期间相机钮与加号置灰；
  /// · 失败 / 超时 → 用临时 SnackBar 给出可读原因；
  /// · 用户取消 → 什么都不提示，原有附件保持不动。
  Future<void> _pickAttachment(AttachmentSource source) async {
    if (_attachmentBusy) return;
    setState(() {
      _attachmentBusy = true;
    });
    _clearFeedback();
    AttachmentPickResult result;
    try {
      final channel = ref.read(attachmentChannelProvider);
      result = await (source == AttachmentSource.camera
          ? channel.takePhoto()
          : channel.pickFile());
    } on Object {
      // 契约里通道实装一律不抛；真抛了也只提示一句，不让输入区崩掉。
      result = AttachmentPickResult.failed(
        attachmentFailureOf(AttachmentErrorCode.failed),
      );
    }
    if (!mounted) return;
    final failure = result.failure;
    final attachment = result.attachment;
    setState(() {
      _attachmentBusy = false;
      if (attachment != null) {
        // 单附件：已有的直接被替换。
        _attachment = attachment;
        _state = _evaluate(_controller.text);
      }
    });
    if (failure != null) _showFeedback(failure.message);
    if (attachment != null) widget.onAttachmentChanged?.call(attachment);
  }

  /// 清掉待发送附件并回报页面（发送后清空 / 用户点移除）。
  void _clearAttachment() {
    if (_attachment == null) return;
    setState(() {
      _attachment = null;
      _state = _evaluate(_controller.text);
    });
    widget.onAttachmentChanged?.call(null);
  }

  void _onVoiceHold() {
    _clearFeedback();
    final phase = _voice?.state.phase;
    if (phase == VoiceInputPhase.recognizing ||
        phase == VoiceInputPhase.polishing ||
        (_submissionInFlight && phase == VoiceInputPhase.recording)) {
      _showFeedback('上一条语音正在转成文字，请稍候。');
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
            _attachment == null) {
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
    widget.onSend(text, DraftOrigin.voice);
    _setDraft('');
    widget.onDraftChanged('', DraftOrigin.none);
    // 语音直发同样带上待发送附件（页面在 onSend 里交给控制器），发完清空。
    _clearAttachment();
  }

  /// 这次语音交付会不会真的作为消息发出。
  ///
  /// 与页面同一口径（`ChatPage._onSend` → `ChatController.send`）：**不带附件**
  /// 且命中本地导航命令（「打开设置」「打开数据中心」）时只跳页、不入流 ——
  /// 那不是「发送」，语音流程就不该提示「语音已整理并发送。」。
  bool _sendsAsMessage(String text) =>
      _attachment != null || parseNavIntent(text) == null;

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
    availability: widget.voiceAvailability,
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

  void _showFeedback(String message, {bool openSettings = false}) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
          action: openSettings
              ? SnackBarAction(label: '去设置', onPressed: _openAppSettings)
              : null,
        ),
      );
  }

  void _showBlockedVoice() {
    _showFeedback(
      _blockText(_voiceBlock),
      openSettings: _voiceBlock == VoiceBlockReason.permissionDenied,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(voiceHapticStrengthProvider);
    // 附件缓存整目录被删（清空对话历史 / 清空全部数据）→ 待发送附件的缓存文件
    // 已不存在：同步移除附件条并回报页面。不摘的话附件条照旧显示，随后发送
    // 必报「附件文件已失效」。
    ref.listen<int>(attachmentCacheClearedProvider, (previous, next) {
      // Invalidate late transcripts even when there is no pending attachment.
      _draftRevision++;
      _clearAttachment();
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

    return Container(
      key: const Key('chat-composer'),
      // 方向 C：对话页底 bg-chat 纯白（原型 composer-wrap 透明、页面底透出）。
      color: tokens.color('bg-chat'),
      padding: EdgeInsets.fromLTRB(16, 8, 16, 8 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // 附件条：胶囊上方（单附件；再次拍照 / 选文件 = 替换）。
          if (_attachment case final attachment?) ...<Widget>[
            _attachmentBar(tokens, attachment),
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
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                _capsuleAction(
                  key: const Key('chat-camera-button'),
                  label: '拍照',
                  icon: 'camera',
                  onTap: _attachmentBusy || captureBusy ? null : _onCameraTap,
                ),
                Expanded(
                  child: VoiceHoldSurface(
                    enabled: _voiceBlock == VoiceBlockReason.none,
                    onBlockedHold: _voiceBlock == VoiceBlockReason.handTyped
                        ? null
                        : _showBlockedVoice,
                    holdDelay: _origin == DraftOrigin.voice
                        ? kVoiceHoldDelay + const Duration(milliseconds: 150)
                        : kVoiceHoldDelay,
                    canStartHold: () =>
                        _origin != DraftOrigin.voice ||
                        _controller.selection.isCollapsed,
                    onTap: () => _focusNode.requestFocus(),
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
                                  textInputAction: TextInputAction.newline,
                                  style: TextStyle(
                                    fontSize: AppFontScale.bodySmall.size,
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
                                      fontSize: AppFontScale.bodySmall.size,
                                      color: tokens.color('faint'),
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
                              opacity:
                                  recording && widget.onRecordingChanged == null
                                  ? 1
                                  : 0,
                              child: _recordingPrompt(tokens),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // 右侧槽位：文本为空且没带附件 → 添加文件；否则 → 发送
                // （契约：有附件时即使文本为空也显示发送钮）。
                if (resolveRightSlot(
                      hasText: _controller.text.trim().isNotEmpty,
                      hasAttachment: _attachment != null,
                    ) ==
                    CapsuleRightSlot.attach)
                  _capsuleAction(
                    key: const Key('chat-attach-button'),
                    label: '添加文件',
                    icon: 'plus',
                    onTap: _attachmentBusy || captureBusy ? null : _onAttachTap,
                  )
                else
                  _sendButton(tokens),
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
          // C2：24 栅格纯黑线性图标（随主题 text 令牌），置灰换 faint。
          child: Center(
            child: LineIcon(
              icon,
              size: 24,
              color: tokens.color(enabled ? 'text' : 'faint'),
            ),
          ),
        ),
      ),
    );
  }

  /// 附件条：缩略图（图片 / PDF 首页）或类型图标 + 文件名 + 大小或页数，
  /// 右侧移除钮（热区 ≥44dp）。
  ///
  /// 点缩略图 / 文件名 = 重新选文件（已有附件 → 替换）；原生在途时不可点。
  Widget _attachmentBar(AppTokenSet tokens, ChatAttachment attachment) {
    final detail = attachmentSubtitle(attachment);
    final totalPages = attachmentPdfTotalPages(attachment);
    final keptPages = capAttachmentPages(attachment.pages).length;
    final pageNote =
        attachment.kind == AttachmentKind.pdf && totalPages > keptPages
        ? attachmentPagesDroppedNote(totalPages, keptPages)
        : null;
    final replaceable =
        kAttachmentsEnabled && !_attachmentBusy && !_holdingVoice;
    // 方向 C 原型 .att：白卡 + r-sm 圆角 + sh1（附件条属「卡上小件」，AD-046 §五）。
    return Container(
      key: const Key('chat-attachment-bar'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: tokens.color('card'),
        borderRadius: BorderRadius.all(tokens.radius('r-sm')),
        boxShadow: tokens.shadow('sh1'),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Semantics(
              button: true,
              enabled: replaceable,
              label: ChatCopy.attachmentReplace,
              child: InkWell(
                key: const Key('chat-attachment-replace'),
                onTap: replaceable ? _onAttachTap : null,
                borderRadius: BorderRadius.all(tokens.radius('r-xs')),
                child: Row(
                  children: <Widget>[
                    AttachmentThumb(attachment: attachment, size: 44),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Semantics(
                        label: <String>[
                          ChatCopy.attachmentBarLabel(attachment.name, detail),
                          ?pageNote,
                        ].join('，'),
                        excludeSemantics: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              attachment.name,
                              key: const Key('chat-attachment-name'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: AppFontScale.bodySmall.size,
                                height: AppFontScale.bodySmall.lineHeight,
                                color: tokens.color('text'),
                              ),
                            ),
                            Text(
                              detail,
                              key: const Key('chat-attachment-detail'),
                              style: TextStyle(
                                fontSize: AppFontScale.micro.size,
                                height: AppFontScale.micro.lineHeight,
                                color: tokens.color('sub'),
                              ),
                            ),
                            if (pageNote != null)
                              Text(
                                pageNote,
                                key: const Key('chat-attachment-note'),
                                style: TextStyle(
                                  fontSize: AppFontScale.micro.size,
                                  height: AppFontScale.micro.lineHeight,
                                  color: tokens.color('sub'),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Semantics(
            button: true,
            label: ChatCopy.attachmentRemove,
            child: InkWell(
              key: const Key('chat-attachment-remove'),
              onTap: _holdingVoice ? null : _clearAttachment,
              customBorder: const CircleBorder(),
              child: SizedBox(
                width: 44,
                height: 44,
                child: Center(
                  child: LineIcon(
                    'close',
                    size: 20,
                    color: tokens.color('sub'),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 发送钮（方向 C 原型 .cbtn.send）：蓝底白箭头圆钮；禁用时去掉实底、
  /// 图标换 faint（禁用换色不用 opacity）。
  Widget _sendButton(AppTokenSet tokens) {
    final enabled = _state.canSend;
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
                  color: tokens.color('blue'),
                  shape: BoxShape.circle,
                )
              : null,
          child: LineIcon(
            'send',
            size: 20,
            color: tokens.color(enabled ? 'chart-text' : 'faint'),
          ),
        ),
      ),
    );
  }

  Widget _recordingPrompt(AppTokenSet tokens) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: <Widget>[
          LineIcon(
            _cancelArmed ? 'close' : 'voice',
            size: 20,
            color: tokens.color(_cancelArmed ? 'danger' : 'blue-d'),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _cancelArmed ? '松开取消' : '松开发送 · 上滑取消',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                color: tokens.color(_cancelArmed ? 'danger' : 'sub'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _blockText(VoiceBlockReason block) => switch (block) {
    VoiceBlockReason.none => '',
    VoiceBlockReason.noKey => ChatCopy.voiceBlockedNoKey,
    VoiceBlockReason.offline => ChatCopy.voiceBlockedOffline,
    VoiceBlockReason.permissionDenied => ChatCopy.voiceBlockedPermission,
    VoiceBlockReason.handTyped => ChatCopy.voiceBlockedHandTyped,
  };
}
