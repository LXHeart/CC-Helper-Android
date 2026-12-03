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
import '../chat_controller.dart';
import '../composer_rules.dart';
import '../prompts.dart';
import '../voice_input.dart';
import '../voice_permission.dart';
import '../voice_polish_providers.dart';
import 'composer_capsule.dart';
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
      _state = evaluateComposer(
        text: widget.initialText,
        voiceAvailable: _voiceBlock == VoiceBlockReason.none,
      );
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
      _state = evaluateComposer(
        text: _controller.text,
        voiceAvailable: _voiceBlock == VoiceBlockReason.none,
      );
      _actionHint = '';
    });
    widget.onDraftChanged(_controller.text, _origin);
  }

  void _send() {
    if (!_state.canSend) return;
    final text = _controller.text;
    final origin = _origin;
    widget.onSend(text, origin);
    _setDraft('');
    widget.onDraftChanged('', DraftOrigin.none);
  }

  void _setDraft(String text, {DraftOrigin? origin}) {
    _suppressListener = true;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _suppressListener = false;
    _origin = origin ?? _initialOrigin(text);
    _state = evaluateComposer(
      text: text,
      voiceAvailable: _voiceBlock == VoiceBlockReason.none,
    );
    if (mounted) setState(() {});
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
          ComposerCapsule(
            focused: _focusNode.hasFocus,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                _capsuleAction(
                  key: const Key('chat-camera-button'),
                  label: '拍照',
                  icon: Icons.photo_camera_outlined,
                  onTap: () => _showActionHint(ChatCopy.cameraNotAvailable),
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
                if (_controller.text.trim().isEmpty)
                  _capsuleAction(
                    key: const Key('chat-attach-button'),
                    label: '添加文件',
                    icon: Icons.add_circle_outline,
                    onTap: () => _showActionHint(ChatCopy.attachNotAvailable),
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
    required VoidCallback onTap,
  }) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        key: key,
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, size: 20, color: tokens.color('primary-deep')),
        ),
      ),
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
