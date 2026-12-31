// ============================================================================
// data_center/note_editor_view.dart —— 极简笔记编辑画布
// ----------------------------------------------------------------------------
// 笔记新增 / 编辑共用：标题、实时字数元信息、可滚动正文与就地错误提示。
// ============================================================================

import 'package:material_ui/material_ui.dart';

import '../agent/commands/notes_commands.dart';
import '../core_logic/core/core.dart' show coreNow;
import '../tokens/app_tokens.dart';

/// 记录表单内的笔记字段与实时字数。
///
/// 标题和正文控制器由表单页持有，保存、错误状态与草稿保护仍由表单页负责。
/// [`footer`]（P1-6 标签栏）渲染在画布可滚动区底部，随画布一起滚动——
/// 小视口 + 大字号 + 键盘顶起时不另占固定高度、不顶出溢出。
class NoteEditorView extends StatefulWidget {
  /// 构造笔记编辑画布。
  const NoteEditorView({
    super.key,
    required this.titleController,
    required this.bodyController,
    required this.titleFocusNode,
    required this.bodyFocusNode,
    required this.errorText,
    required this.isBusy,
    required this.onTitleChanged,
    required this.onBodyChanged,
    this.footer,
  });

  /// 标题输入控制器。
  final TextEditingController titleController;

  /// 正文输入控制器。
  final TextEditingController bodyController;

  /// 标题焦点节点。
  final FocusNode titleFocusNode;

  /// 正文焦点节点。
  final FocusNode bodyFocusNode;

  /// 当前表单错误；为空时不显示错误条。
  final String? errorText;

  /// 保存过程中禁用两个输入框。
  final bool isBusy;

  /// 标题变化回调。
  final ValueChanged<String> onTitleChanged;

  /// 正文变化回调。
  final ValueChanged<String> onBodyChanged;

  /// 画布底部附加内容（P1-6 标签栏；可空，不占固定高度，随画布滚动）。
  final Widget? footer;

  @override
  State<NoteEditorView> createState() => _NoteEditorViewState();
}

class _NoteEditorViewState extends State<NoteEditorView> {
  late int _titleCodePoints;
  late int _bodyCodePoints;

  @override
  void initState() {
    super.initState();
    _titleCodePoints = _titleCount;
    _bodyCodePoints = noteCodePoints(widget.bodyController.text);
    widget.titleController.addListener(_updateCounts);
    widget.bodyController.addListener(_updateCounts);
  }

  @override
  void didUpdateWidget(NoteEditorView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.titleController != widget.titleController) {
      oldWidget.titleController.removeListener(_updateCounts);
      widget.titleController.addListener(_updateCounts);
      _titleCodePoints = _titleCount;
    }
    if (oldWidget.bodyController != widget.bodyController) {
      oldWidget.bodyController.removeListener(_updateCounts);
      widget.bodyController.addListener(_updateCounts);
      _bodyCodePoints = noteCodePoints(widget.bodyController.text);
    }
    _updateCounts();
  }

  @override
  void dispose() {
    widget.titleController.removeListener(_updateCounts);
    widget.bodyController.removeListener(_updateCounts);
    super.dispose();
  }

  int get _titleCount => noteIsBlank(widget.titleController.text)
      ? 0
      : noteCodePoints(widget.titleController.text);

  void _updateCounts() {
    final titleCount = _titleCount;
    final bodyCount = noteCodePoints(widget.bodyController.text);
    if (titleCount == _titleCodePoints && bodyCount == _bodyCodePoints) return;
    setState(() {
      _titleCodePoints = titleCount;
      _bodyCodePoints = bodyCount;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final now = coreNow().toLocal();
    final dateTime =
        '${now.month}月${now.day}日 ${now.hour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}';
    final overLimit = _titleCodePoints > kNoteTitleMaxCodePoints || _bodyCodePoints > kNoteBodyMaxCodePoints;
    final overflowText = <String>[
      if (_titleCodePoints > kNoteTitleMaxCodePoints) '标题超出${_titleCodePoints - kNoteTitleMaxCodePoints}字',
      if (_bodyCodePoints > kNoteBodyMaxCodePoints) '正文超出${_bodyCodePoints - kNoteBodyMaxCodePoints}字',
    ].join(' · ');
    final metadata =
        '$dateTime  |  $_bodyCodePoints字'
        '${overLimit ? ' · $overflowText' : ''}';

    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: BorderSide(color: tokens.color('line')),
    );
    final decoration = InputDecoration(
      filled: true,
      fillColor: tokens.color('bg'),
      enabledBorder: border,
      disabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: tokens.color('green')),
      ),
      contentPadding: const EdgeInsets.all(12),
    );
    final label = TextStyle(fontSize: 12, color: tokens.color('sub'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('标题（可空）', style: label),
        const SizedBox(height: 6),
        TextField(
          key: const Key('note-editor-title'),
          controller: widget.titleController,
          focusNode: widget.titleFocusNode,
          enabled: !widget.isBusy,
          readOnly: widget.isBusy,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => widget.bodyFocusNode.requestFocus(),
          onChanged: widget.onTitleChanged,
          decoration: decoration,
        ),
        const SizedBox(height: 12),
        Text('正文', style: label),
        const SizedBox(height: 6),
        TextField(
          key: const Key('note-editor-body'),
          controller: widget.bodyController,
          focusNode: widget.bodyFocusNode,
          enabled: !widget.isBusy,
          readOnly: widget.isBusy,
          minLines: 4,
          maxLines: null,
          keyboardType: TextInputType.multiline,
          onChanged: widget.onBodyChanged,
          decoration: decoration.copyWith(hintText: '开始书写'),
        ),
        const SizedBox(height: 6),
        Text(
          metadata,
          key: const Key('note-editor-metadata'),
          style: label.copyWith(
            color: tokens.color(overLimit ? 'danger' : 'sub'),
          ),
        ),
        if (widget.errorText != null)
          Text(
            widget.errorText!,
            style: label.copyWith(color: tokens.color('danger')),
          ),
        if (widget.footer != null) ...[
          const SizedBox(height: 12),
          Text('标签', style: label),
          ?widget.footer,
        ],
      ],
    );
  }
}
