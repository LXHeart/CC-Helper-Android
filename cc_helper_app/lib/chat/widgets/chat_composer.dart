// ============================================================================
// chat/widgets/chat_composer.dart —— 输入区（多行 / 计数 / 发送钮 / 语音位）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §2.2（CHAT-AC-03 空内容不可发送、
//       CHAT-AC-04 单条 ≤ 2000 字）+ docs/design/design-spec.md §2.6
//
// 【布局口径】
//   · 底部固定条：底 `--surface`、上缘 1dp `--line`、内边距 8dp（纵）×16dp（横）
//     + 底部安全区 inset；
//   · 输入框：底 `--surface-2`、1dp `--line-input` 描边、圆角 16dp、
//     min-height 44dp、max 120dp 后**内部滚动**；
//   · 发送钮：44dp 圆；可发送 = 底 `--primary` + `#FFFFFF` 图标；
//     不可发送 = 底 `--surface-sunken` + `--text-disabled` 图标（**换色不用 opacity**，V10）；
//   · **麦克风位预留**（批 5 接语音）：本批**恒置灰**且**不发任何声学请求**。
// ============================================================================

import 'package:material_ui/material_ui.dart';

import '../../tokens/app_tokens.dart';
import '../composer_rules.dart';

/// 对话输入区。
class ChatComposer extends StatefulWidget {
  /// 构造输入区。
  const ChatComposer({
    super.key,
    required this.initialText,
    required this.onSend,
    required this.onDraftChanged,
    this.voiceAvailable = false,
  });

  /// 初始文本（草稿；应用内切换界面回来时带回，CHAT-AC-19）。
  final String initialText;

  /// 发送回调（**只走按钮**，不做 send-on-enter）。
  final ValueChanged<String> onSend;

  /// 草稿变更回调。
  final ValueChanged<String> onDraftChanged;

  /// 语音入口是否可用（批 1 恒为 false）。
  final bool voiceAvailable;

  @override
  State<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends State<ChatComposer> {
  /// 外部灌值时抑制监听回调（避免 build 期间 setState / 草稿回环）。
  bool _suppressListener = false;

  late final TextEditingController _controller =
      TextEditingController(text: widget.initialText);
  late ComposerState _state = evaluateComposer(
    text: widget.initialText,
    voiceAvailable: widget.voiceAvailable,
  );

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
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
        voiceAvailable: widget.voiceAvailable,
      );
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _controller.dispose();
    super.dispose();
  }

  /// 输入变化 → 重算状态并回报草稿。
  void _onChanged() {
    if (_suppressListener) return;
    final next = evaluateComposer(
      text: _controller.text,
      voiceAvailable: widget.voiceAvailable,
    );
    setState(() => _state = next);
    widget.onDraftChanged(_controller.text);
  }

  /// 发送。
  void _send() {
    if (!_state.canSend) return;
    widget.onSend(_controller.text);
    _controller.clear();
    setState(() {
      _state = evaluateComposer(text: '', voiceAvailable: widget.voiceAvailable);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    // ⚠️ 键盘弹出时 **不能**再加底部安全区：Scaffold 已把 body 缩到键盘上沿
    //    （`minInsets.bottom = viewInsets.bottom`），再加一次会把输入区顶出屏幕。
    final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;
    final bottomInset = keyboardHeight > 0 ? 0.0 : MediaQuery.paddingOf(context).bottom;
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
                child: ConstrainedBox(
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
                      enabledBorder: _border(tokens, tokens.color('line-input')),
                      focusedBorder: _border(tokens, tokens.color('primary-deep')),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // 语音位（**批 5 接语音**；本批恒置灰，不发任何声学请求）。
              _voiceSlot(tokens),
              const SizedBox(width: 8),
              _sendButton(tokens),
            ],
          ),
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

  /// 语音位（预留槽位；批 1 恒置灰）。
  Widget _voiceSlot(AppTokenSet tokens) {
    final enabled = widget.voiceAvailable;
    return Semantics(
      button: true,
      enabled: enabled,
      label: '按住说话（语音输入后续版本开放）',
      child: Container(
        key: const Key('chat-voice-slot'),
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: tokens.color(enabled ? 'surface-2' : 'surface-sunken'),
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.mic_none,
          size: 20,
          color: tokens.color(enabled ? 'primary-deep' : 'text-disabled'),
        ),
      ),
    );
  }
}
