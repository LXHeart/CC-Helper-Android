// ============================================================================
// chat/widgets/chat_composer.dart —— 底部胶囊输入栏与语音直发。
// ============================================================================

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ai/asr_client.dart';
import '../../ai/llm_client.dart';
import '../../ai/voice_polisher.dart';
import '../../ai/voice_recorder.dart';
import '../../tokens/app_tokens.dart';
import '../attachment.dart';
import '../attachment_channel.dart';
import '../capsule_state.dart';
import '../chat_controller.dart';
import '../composer_rules.dart';
import '../prompts.dart';
import '../voice_input.dart';
import '../voice_permission.dart';
import '../voice_polish_providers.dart';
import 'composer_capsule.dart';
import 'message_bubble.dart' show AttachmentThumb;
import 'voice_hold_surface.dart';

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

  /// Optional haptic callback; defaults to a selection haptic.
  final VoidCallback? onHoldHaptic;

  /// 待发送附件变了（带上 / 替换 / 移除 / 发送后清空）时回报。
  ///
  /// 页面据此记住待发送附件，在 [onSend] 触发时交给控制器——**[onSend] 的
  /// 函数类型不变**（现有调用点与测试不用改）。不给 = 输入区不向外报附件。
  final ValueChanged<ChatAttachment?>? onAttachmentChanged;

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
  String _actionHint = '';
  String _permissionHint = '';

  /// 待发送附件（**单附件**：再次拍照 / 选文件 = 替换）。
  ChatAttachment? _attachment;

  /// 原生拍照 / 选文件在途（期间相机钮与加号置灰，提示行说明原因）。
  bool _attachmentBusy = false;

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
  }

  @override
  void didUpdateWidget(ChatComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialText != _controller.text) {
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
    _origin = resolveDraftOrigin(text: _controller.text, current: _origin);
    setState(() {
      _state = _evaluate(_controller.text);
      _actionHint = '';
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
  /// · 在途期间相机钮与加号置灰，提示行说明「正在读取」；
  /// · 失败 / 超时 → 用现有提示行给一句中文（**不弹对话框**）；
  /// · 用户取消 → 什么都不提示，原有附件保持不动。
  Future<void> _pickAttachment(AttachmentSource source) async {
    if (_attachmentBusy) return;
    setState(() {
      _attachmentBusy = true;
      _actionHint = ChatCopy.attachmentReading;
    });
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
      _actionHint = failure?.message ?? '';
      if (attachment != null) {
        // 单附件：已有的直接被替换。
        _attachment = attachment;
        _state = _evaluate(_controller.text);
      }
    });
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
    if (_voiceBlock != VoiceBlockReason.none) {
      setState(() {});
      return;
    }
    widget.onHoldHaptic?.call();
    if (widget.onHoldHaptic == null) unawaited(HapticFeedback.selectionClick());
    unawaited(_voice?.press());
  }

  void _onVoiceRelease() {
    _cancelArmed = false;
    unawaited(_voice?.release());
  }

  void _onVoiceCancel() {
    _cancelArmed = false;
    unawaited(_voice?.cancel());
  }

  void _onVoiceRecognized(String text) {
    if (!mounted) return;
    final tooLong = text.runes.length > kMaxInputChars;
    if (tooLong) {
      _setDraft(text, origin: voiceFilledOrigin);
      widget.onDraftChanged(text, voiceFilledOrigin);
      return;
    }
    if (_voice?.transcriptTooLong == true) {
      _setDraft(text, origin: voiceFilledOrigin);
      widget.onDraftChanged(text, voiceFilledOrigin);
      return;
    }
    widget.onSend(text, DraftOrigin.voice);
    _setDraft('');
    widget.onDraftChanged('', DraftOrigin.none);
    // 语音直发同样带上待发送附件（页面在 onSend 里交给控制器），发完清空。
    _clearAttachment();
  }

  void _onVoiceStateChanged() {
    final voice = _voice;
    if (voice == null) return;
    if (voice.state.permissionDenied) _permissionDenied = true;
    if (!mounted) return;
    setState(() {});
  }

  VoiceBlockReason get _voiceBlock => resolveVoiceBlock(
    availability: widget.voiceAvailability,
    origin: _origin,
    permissionDenied: _permissionDenied,
  );

  Future<void> _openAppSettings() async {
    final opened = await (widget.onOpenAppSettings ?? openAppSettings)();
    if (!mounted) return;
    setState(() {
      _permissionHint = opened ? '' : ChatCopy.voicePermissionManualPath;
    });
  }

  void _showActionHint(String text) {
    setState(() => _actionHint = text);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final voice = _voice;
    final phase = voice?.state.phase ?? VoiceInputPhase.idle;
    final recording = phase == VoiceInputPhase.recording;
    final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;
    final bottomInset = keyboardHeight > 0
        ? 0.0
        : MediaQuery.paddingOf(context).bottom;

    return Container(
      key: const Key('chat-composer'),
      color: tokens.color('surface'),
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
          ComposerCapsule(
            focused: _focusNode.hasFocus,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                _capsuleAction(
                  key: const Key('chat-camera-button'),
                  label: '拍照',
                  icon: Icons.photo_camera_outlined,
                  onTap: _attachmentBusy ? null : _onCameraTap,
                ),
                Expanded(
                  child: VoiceHoldSurface(
                    enabled: _voiceBlock == VoiceBlockReason.none,
                    onTap: () => _focusNode.requestFocus(),
                    onHold: _onVoiceHold,
                    onRelease: _onVoiceRelease,
                    onCancel: _onVoiceCancel,
                    onCancelArmedChanged: (armed) => setState(() {
                      _cancelArmed = armed;
                    }),
                    semanticHint: recording
                        ? '正在录音，${_cancelArmed ? '松开取消' : '松开发送，上滑取消'}'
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
                                    fontSize: AppFontScale.body.size,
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
                                      fontSize: AppFontScale.body.size,
                                      color: tokens.color('text-sub'),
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
                    icon: Icons.add_circle_outline,
                    onTap: _attachmentBusy ? null : _onAttachTap,
                  )
                else
                  _sendButton(tokens),
              ],
            ),
          ),
          _hintRow(tokens, phase),
          if (_state.showCounter)
            Padding(
              key: const Key('chat-counter'),
              padding: const EdgeInsets.only(top: 6),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  _state.counterText,
                  style: TextStyle(
                    fontSize: AppFontScale.micro.size,
                    color: _state.overLimit
                        ? tokens.color('danger')
                        : tokens.color('text-sub'),
                  ),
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
    required IconData icon,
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
          child: Icon(
            icon,
            size: 20,
            color: tokens.color(enabled ? 'primary-deep' : 'text-disabled'),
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
    final replaceable = kAttachmentsEnabled && !_attachmentBusy;
    return Row(
      key: const Key('chat-attachment-bar'),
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
                      label: ChatCopy.attachmentBarLabel(
                        attachment.name,
                        detail,
                      ),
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
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: AppFontScale.micro.size,
                              height: AppFontScale.micro.lineHeight,
                              color: tokens.color('text-sub'),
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
            onTap: _clearAttachment,
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: 44,
              height: 44,
              child: Icon(
                Icons.close,
                size: 20,
                color: tokens.color('text-sub'),
              ),
            ),
          ),
        ),
      ],
    );
  }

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
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: Icon(
              Icons.arrow_upward,
              size: 22,
              color: tokens.color(enabled ? 'primary-deep' : 'text-disabled'),
            ),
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
          Icon(
            _cancelArmed ? Icons.close : Icons.graphic_eq,
            size: 20,
            color: tokens.color(_cancelArmed ? 'danger' : 'primary-deep'),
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
                color: tokens.color(_cancelArmed ? 'danger' : 'text-sub'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _hintRow(AppTokenSet tokens, VoiceInputPhase phase) {
    String? text = _actionHint.isNotEmpty ? _actionHint : null;
    var color = tokens.color('text-sub');
    var tappable = false;

    if (text == null &&
        _actionHint.isEmpty &&
        phase == VoiceInputPhase.polishing) {
      text = ChatCopy.voicePolishing;
      color = tokens.color('hint');
    } else if (text == null && phase == VoiceInputPhase.recognizing) {
      text = ChatCopy.voiceRecognizing;
      color = tokens.color('hint');
    } else if (text == null && phase == VoiceInputPhase.failed) {
      text = _voice?.state.message;
      color = tokens.color('danger');
      tappable = _voice?.state.permissionDenied == true;
    } else if (text == null && _voiceBlock != VoiceBlockReason.none) {
      text = _blockText(_voiceBlock);
      tappable = _voiceBlock == VoiceBlockReason.permissionDenied;
    } else if (text == null) {
      text = _voice?.state.message;
    }

    if (_permissionHint.isNotEmpty) {
      text = _permissionHint;
      tappable = false;
    }
    if (text == null || text.isEmpty) return const SizedBox.shrink();
    final label = Text(
      text,
      style: TextStyle(fontSize: AppFontScale.bodySmall.size, color: color),
    );
    return Padding(
      key: const Key('chat-voice-hint'),
      padding: const EdgeInsets.only(top: 6),
      child: tappable
          ? GestureDetector(onTap: _openAppSettings, child: label)
          : label,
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
