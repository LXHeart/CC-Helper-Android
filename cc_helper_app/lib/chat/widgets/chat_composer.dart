// ============================================================================
// chat/widgets/chat_composer.dart —— 输入区（多行 / 计数 / 发送钮 / 语音钮）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §2.2（CHAT-AC-03/04）+ §2.5（CHAT-AC-22~34）
//       + docs/design/design-spec.md §2.6（输入区 / 语音钮互斥与置灰口径）
//       + AD-012 ⑩⑫⑬
//
// 【布局口径】
//   · 底部固定条：底 `--surface`、上缘 1dp `--line`、内边距 8dp（纵）×16dp（横）
//     + 底部安全区 inset；
//   · 输入框：底 `--surface-2`、1dp `--line-input` 描边、圆角 16dp、
//     min-height 44dp、max 120dp 后**内部滚动**；
//   · 发送钮：44dp 圆；可发送 = 底 `--primary` + `#FFFFFF` 图标；
//     不可发送 = 底 `--surface-sunken` + `--text-disabled` 图标（**换色不用 opacity**，V10）；
//   · **语音钮**（44dp 圆，位于输入框与发送钮之间）：按住录音、松手识别。
//
// 【语音互斥与置灰（AD-012 ⑬⑩ · design-spec §2.6）】
//   ① 输入框内已有**手打文本** → 语音钮**置灰**（图标 `--text-disabled`、底
//     `--surface-sunken`，**换色不用 opacity**；不隐藏、不挪位）；
//   ② **语音稿**在框 → 语音钮保持可用，重说**覆盖**（非拼接）；
//   ③ **整段清空**后按新发起通道重判；
//   ④ 语音稿**部分编辑不改标**（发送仍记 voice）。
//   ⑤ 置灰态**必须另有非颜色线索**（不可点 + 说明文案；V9）→ 输入区下方
//     的**语音提示行**给出可读原因。
//   ⑥ 无密钥 / 断网 / 麦克风权限被拒 → **同样置灰而非隐藏**，文本输入始终兜底。
//
// 【录音态】（原型 2026-11-22-2）
//   录音时输入框位置换成「松手结束 · 正在听」提示条（底 `--surface-note` +
//   `--line-mark-warn` 虚线描边），语音钮转深梅实心。
//
// 【纪律】
//   · 语音只**回填输入框**，**不自动发送**（AD-011 ②）；
//   · 识别失败**不落库、无消息入流、无错误卡片**（CHAT-AC-28 / OV-5 / OV-3）；
//   · 控件层只消费 `chat/` 的状态与 `ai/` 的接口，**不直接碰网络与存储**。
// ============================================================================

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ai/asr_client.dart';
import '../../ai/llm_client.dart';
import '../../ai/voice_recorder.dart';
import '../../tokens/app_tokens.dart';
import '../chat_controller.dart';
import '../composer_rules.dart';
import '../prompts.dart';
import '../voice_input.dart';
import '../voice_permission.dart';

/// 对话输入区。
class ChatComposer extends ConsumerStatefulWidget {
  /// 构造输入区。
  const ChatComposer({
    super.key,
    required this.initialText,
    required this.onSend,
    required this.onDraftChanged,
    this.voiceAvailability = AgentAvailability.noKey,
    this.voiceRecorder,
    this.asrClient,
    this.onOpenAppSettings,
  });

  /// 初始文本（草稿；应用内切换界面回来时带回，CHAT-AC-19）。
  final String initialText;

  /// 发送回调（**只走按钮**，不做 send-on-enter）。
  ///
  /// 第二个参数 = 草稿来源（AD-012 ⑬：语音稿 → 落库记 `voice`）。
  final void Function(String text, DraftOrigin origin) onSend;

  /// 草稿变更回调（含来源；切页面回来仍在）。
  final void Function(String text, DraftOrigin origin) onDraftChanged;

  /// 降级状态机的当前取值（`noKey` / `offline` → 语音置灰，AD-011 ③）。
  final AgentAvailability voiceAvailability;

  /// 录音器（**注入点**：测试用假实现；null → 走 provider）。
  final VoiceRecorder? voiceRecorder;

  /// 识别客户端（**注入点**：测试用假实现；null → 走 provider）。
  final AsrClient? asrClient;

  /// 「去系统设置开启麦克风」动作（null → 走默认跳转口）。
  final Future<bool> Function()? onOpenAppSettings;

  @override
  ConsumerState<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends ConsumerState<ChatComposer> {
  /// 外部灌值时抑制监听回调（避免 build 期间 setState / 草稿回环）。
  bool _suppressListener = false;

  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText,
  );

  /// 草稿来源（AD-012 ⑬；**运行时状态，不落库**）。
  late DraftOrigin _origin = _initialOrigin(widget.initialText);

  late ComposerState _state = evaluateComposer(
    text: widget.initialText,
    voiceAvailable: false,
  );

  /// 语音流程控制器（**懒建**：initState 里读 provider）。
  VoiceInputController? _voice;

  /// 麦克风权限是否在本会话被拒（CHAT-AC-27 → 置灰 + 就地引导）。
  bool _permissionDenied = false;

  /// 「去系统设置」跳不动时的手动路径提示（空 = 不显示）。
  String _permissionHint = '';

  /// 当前按下的指针 id（**全局跟踪**：滑出按钮也能收到 up → 不留悬空录音）。
  int? _activePointer;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
    _voice =
        VoiceInputController(
            recorder: widget.voiceRecorder ?? ref.read(voiceRecorderProvider),
            asrClient: widget.asrClient ?? ref.read(asrClientProvider),
          )
          ..addListener(_onVoiceStateChanged)
          ..onRecognized = _onVoiceRecognized;
  }

  @override
  void didUpdateWidget(ChatComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialText != _controller.text) {
      // ⚠️ 外部灌值（草稿回填）**不算用户输入** → 不回报草稿，也不在 build 期间 setState。
      _suppressListener = true;
      _controller.value = TextEditingValue(
        text: widget.initialText,
        selection: TextSelection.collapsed(offset: widget.initialText.length),
      );
      _suppressListener = false;
      _state = evaluateComposer(
        text: widget.initialText,
        voiceAvailable: false,
      );
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _controller.dispose();
    _voice?.removeListener(_onVoiceStateChanged);
    // ⚠️ 全局指针路由**必须摘掉**（否则泄漏到进程结束）。
    _detachGlobalPointer();
    // ⚠️ 释放时**只丢录音**（dispose 内部处理，不发状态变更）。
    _voice?.dispose();
    super.dispose();
  }

  /// 初始来源（**保守**：带回来的非空草稿**不继承语音来源标记**）。
  DraftOrigin _initialOrigin(String text) {
    if (text.trim().isEmpty) return DraftOrigin.none;
    return DraftOrigin.handTyped;
  }

  /// 输入变化 → 重算来源与状态并回报草稿。
  void _onChanged() {
    if (_suppressListener) return;
    final next = resolveDraftOrigin(text: _controller.text, current: _origin);
    _origin = next;
    setState(() {
      _state = evaluateComposer(
        text: _controller.text,
        voiceAvailable: _voiceBlock == VoiceBlockReason.none,
      );
    });
    widget.onDraftChanged(_controller.text, _origin);
  }

  /// 发送（**按来源落库**：语音稿 → `voice`；手打 → `manual`）。
  void _send() {
    if (!_state.canSend) return;
    widget.onSend(_controller.text, _origin);
    _controller.clear();
    _origin = DraftOrigin.none;
    setState(() {
      _state = evaluateComposer(
        text: '',
        voiceAvailable: _voiceBlock == VoiceBlockReason.none,
      );
    });
  }

  /// 语音钮按下 → 开始录音。
  ///
  /// ⚠️ 手指**滑出按钮**后 Flutter 不再把事件投递给本控件 → 若只听控件自身
  ///   的 up，指针抬起会丢 → 录音悬空到 60s 上限。故按下时注册**全局指针
  ///   路由**（见 [_onGlobalPointer]），保证「松手一定收尾」。
  void _onVoiceDown(PointerDownEvent event) {
    if (_voiceBlock != VoiceBlockReason.none) return;
    if (_activePointer != null) return;
    _activePointer = event.pointer;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onGlobalPointer);
    unawaited(_voice?.press());
  }

  /// 语音钮松手 → 停止并识别（**兜底**：全局路由先处理，这里只作备份）。
  void _onVoiceUp(PointerUpEvent event) {
    if (_activePointer != event.pointer) return;
    _detachGlobalPointer();
    unawaited(_voice?.release());
  }

  /// 手势中断（pointercancel）→ **丢弃本次录音**。
  void _onVoiceCancel(PointerCancelEvent event) {
    if (_activePointer != event.pointer) return;
    _detachGlobalPointer();
    unawaited(_voice?.cancel());
  }

  /// 全局指针路由（**按住期间全程有效**：滑出按钮也能收到 up / cancel）。
  void _onGlobalPointer(PointerEvent event) {
    final pointer = _activePointer;
    if (pointer == null) return;
    if (event.pointer != pointer) return;
    if (event is PointerUpEvent) {
      _detachGlobalPointer();
      unawaited(_voice?.release());
    } else if (event is PointerCancelEvent) {
      _detachGlobalPointer();
      unawaited(_voice?.cancel());
    }
  }

  /// 摘掉全局指针路由（**用完即摘**）。
  void _detachGlobalPointer() {
    if (_activePointer == null) return;
    _activePointer = null;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onGlobalPointer);
  }

  /// 语音流程状态变化 → 重算置灰态并刷新提示行。
  void _onVoiceStateChanged() {
    final voice = _voice;
    if (voice == null) return;
    if (voice.state.permissionDenied) _permissionDenied = true;
    if (!mounted) return;
    setState(() {
      _state = evaluateComposer(
        text: _controller.text,
        voiceAvailable: _voiceBlock == VoiceBlockReason.none,
      );
    });
  }

  /// 识别成功 → **回填输入框**（覆盖；不自动发送）。
  ///
  /// ⚠️ **D-B5-01（C1 · P1）**：识别在途时本控件可能已销毁 → **不得**再写
  ///   已释放的 [TextEditingController] / 调 `setState`（debug 必抛）。
  ///   （控制器侧已双管：`dispose` 清空回调 + 回调前查 `_disposed`；
  ///   这里再加一道 `mounted` 守卫 → 三重保险。）
  void _onVoiceRecognized(String text) {
    if (!mounted) return;
    _origin = DraftOrigin.voice;
    _suppressListener = true;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _suppressListener = false;
    setState(() {
      _state = evaluateComposer(
        text: text,
        voiceAvailable: _voiceBlock == VoiceBlockReason.none,
      );
    });
    widget.onDraftChanged(text, DraftOrigin.voice);
  }

  /// 语音入口的置灰原因（**四因合一**；见 `resolveVoiceBlock`）。
  VoiceBlockReason get _voiceBlock => resolveVoiceBlock(
    availability: widget.voiceAvailability,
    origin: _origin,
    permissionDenied: _permissionDenied,
  );

  /// 「去系统设置开启麦克风」（跳不动 → 给手动路径）。
  Future<void> _openAppSettings() async {
    final opener = widget.onOpenAppSettings ?? openAppSettings;
    final opened = await opener();
    if (!mounted) return;
    setState(() {
      _permissionHint = opened ? '' : ChatCopy.voicePermissionManualPath;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    // ⚠️ 键盘弹出时 **不能**再加底部安全区：Scaffold 已把 body 缩到键盘上沿
    //    （`minInsets.bottom = viewInsets.bottom`），再加一次会把输入区顶出屏幕。
    final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;
    final bottomInset = keyboardHeight > 0
        ? 0.0
        : MediaQuery.paddingOf(context).bottom;
    final voice = _voice;
    final recording = voice?.state.phase == VoiceInputPhase.recording;
    return Container(
      decoration: BoxDecoration(
        color: tokens.color('surface'),
        border: Border(top: BorderSide(color: tokens.color('line'), width: 1)),
      ),
      padding: EdgeInsets.fromLTRB(16, 8, 16, 8 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(
                child: recording
                    ? _recordingBar(tokens)
                    : ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: kComposerMinHeight,
                          maxHeight: kComposerMaxHeight,
                        ),
                        child: TextField(
                          key: const Key('chat-input'),
                          controller: _controller,
                          minLines: 1,
                          maxLines: null,
                          keyboardType: TextInputType.multiline,
                          textInputAction: TextInputAction.newline,
                          style: TextStyle(
                            fontSize: AppFontScale.body.size,
                            color: tokens.color('text'),
                          ),
                          decoration: InputDecoration(
                            hintText: '和 CC Helper 说点什么',
                            hintStyle: TextStyle(
                              fontSize: AppFontScale.body.size,
                              color: tokens.color('text-sub'),
                            ),
                            isDense: true,
                            filled: true,
                            fillColor: tokens.color('surface-2'),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 11,
                            ),
                            border: _border(tokens, tokens.color('line-input')),
                            enabledBorder: _border(
                              tokens,
                              tokens.color('line-input'),
                            ),
                            focusedBorder: _border(
                              tokens,
                              tokens.color('primary-deep'),
                            ),
                          ),
                        ),
                      ),
              ),
              const SizedBox(width: 8),
              _voiceButton(tokens, recording),
              const SizedBox(width: 8),
              _sendButton(tokens),
            ],
          ),
          _voiceHintRow(tokens),
          if (_state.showCounter)
            Padding(
              key: const Key('chat-counter'),
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  Text(
                    _state.counterText,
                    style: TextStyle(
                      fontSize: AppFontScale.micro.size,
                      color: _state.overLimit
                          ? tokens.color('danger')
                          : tokens.color('text-sub'),
                    ),
                  ),
                  if (_state.overLimit) ...<Widget>[
                    const SizedBox(width: 8),
                    Text(
                      '超出上限，请精简',
                      style: TextStyle(
                        fontSize: AppFontScale.bodySmall.size,
                        color: tokens.color('danger'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// 输入框描边。
  OutlineInputBorder _border(AppTokenSet tokens, Color color) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: color, width: 1),
    );
  }

  /// 发送钮（44dp 圆）。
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
          decoration: BoxDecoration(
            color: tokens.color(enabled ? 'primary' : 'surface-sunken'),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.arrow_upward,
            size: 20,
            color: enabled
                ? const Color(0xFFFFFFFF)
                : tokens.color('text-disabled'),
          ),
        ),
      ),
    );
  }

  /// 语音钮（44dp 圆；按住录音 / 松手识别）。
  Widget _voiceButton(AppTokenSet tokens, bool recording) {
    final block = _voiceBlock;
    final enabled = block == VoiceBlockReason.none;
    final voice = _voice;
    final busy = voice?.state.phase == VoiceInputPhase.recognizing;
    final label = recording
        ? '松手结束录音'
        : enabled
        ? '按住说话'
        : '按住说话（不可用：${_blockText(block)}）';
    return Semantics(
      button: true,
      enabled: enabled && !busy,
      label: label,
      child: Listener(
        key: const Key('chat-voice-button'),
        onPointerDown: enabled && !busy ? _onVoiceDown : null,
        onPointerUp: enabled && !busy ? _onVoiceUp : null,
        onPointerCancel: enabled && !busy ? _onVoiceCancel : null,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: tokens.color(
              recording
                  ? 'primary'
                  : enabled
                  ? 'surface-2'
                  : 'surface-sunken',
            ),
            shape: BoxShape.circle,
            border: Border.all(
              color: tokens.color(enabled ? 'line' : 'line-disabled'),
              width: 1,
            ),
          ),
          child: Icon(
            Icons.mic_none,
            size: 20,
            color: recording
                ? const Color(0xFFFFFFFF)
                : tokens.color(enabled ? 'primary-deep' : 'text-disabled'),
          ),
        ),
      ),
    );
  }

  /// 录音态提示条（**占输入框位置**；原型 2026-11-22-2）。
  Widget _recordingBar(AppTokenSet tokens) {
    return Container(
      key: const Key('chat-voice-recording'),
      constraints: const BoxConstraints(minHeight: kComposerMinHeight),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: tokens.color('surface-note'),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.color('line-mark-warn'), width: 1),
      ),
      child: Row(
        children: <Widget>[
          _wave(tokens),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              ChatCopy.voiceRecording,
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                color: tokens.color('hint'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 录音波形（静态波形条；**不用裸色**）。
  Widget _wave(AppTokenSet tokens) {
    const heights = <double>[6, 10, 14, 10, 6];
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        for (final height in heights)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1),
            child: Container(
              width: 3,
              height: height,
              decoration: BoxDecoration(
                color: tokens.color('hint'),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
      ],
    );
  }

  /// 语音提示行（**置灰原因 / 录音态 / 失败原因**；置灰的非颜色线索，V9）。
  Widget _voiceHintRow(AppTokenSet tokens) {
    final voice = _voice;
    final phase = voice?.state.phase ?? VoiceInputPhase.idle;
    final block = _voiceBlock;

    // ① 录音 / 识别中（提示条已在输入框位置 → 这里不再重复）。
    if (phase == VoiceInputPhase.recording) return const SizedBox.shrink();

    String? text;
    var color = tokens.color('text-sub');
    var tappable = false;

    if (phase == VoiceInputPhase.recognizing) {
      text = ChatCopy.voiceRecognizing;
      color = tokens.color('hint');
    } else if (phase == VoiceInputPhase.failed) {
      text = voice?.state.message;
      color = tokens.color('danger');
      // 权限被拒 → **就地引导**去系统设置（可点；CHAT-AC-27）。
      tappable = voice?.state.permissionDenied == true;
    } else if (block != VoiceBlockReason.none) {
      text = _blockText(block);
      color = tokens.color('text-sub');
      tappable = block == VoiceBlockReason.permissionDenied;
    } else {
      // 成功回填 / 手势取消的**一次性提示**（idle 态）。
      text = voice?.state.message;
      color = tokens.color('text-sub');
    }

    if (_permissionHint.isNotEmpty) {
      text = _permissionHint;
      color = tokens.color('text-sub');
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

  /// 置灰原因文案（**可读、非颜色线索**）。
  String _blockText(VoiceBlockReason block) {
    return switch (block) {
      VoiceBlockReason.none => '',
      VoiceBlockReason.noKey => ChatCopy.voiceBlockedNoKey,
      VoiceBlockReason.offline => ChatCopy.voiceBlockedOffline,
      VoiceBlockReason.permissionDenied => ChatCopy.voiceBlockedPermission,
      VoiceBlockReason.handTyped => ChatCopy.voiceBlockedHandTyped,
    };
  }
}
