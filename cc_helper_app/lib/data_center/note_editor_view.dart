// ============================================================================
// data_center/note_editor_view.dart —— 极简笔记编辑画布
// ----------------------------------------------------------------------------
// 笔记新增 / 编辑共用：标题、实时字数元信息、可滚动正文与就地错误提示。
// ============================================================================

import 'package:material_ui/material_ui.dart';

import '../agent/commands/notes_commands.dart' show noteCodePoints;
import '../core_logic/core/core.dart' show coreNow;
import '../tokens/app_tokens.dart';

/// 小米风格的无框笔记编辑画布。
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
    _titleCodePoints = noteCodePoints(widget.titleController.text);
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
      _titleCodePoints = noteCodePoints(widget.titleController.text);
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

  void _updateCounts() {
    final titleCount = noteCodePoints(widget.titleController.text);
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
    final overLimit = _titleCodePoints > 50 || _bodyCodePoints > 5000;
    final overflowText = <String>[
      if (_titleCodePoints > 50) '标题超出${_titleCodePoints - 50}字',
      if (_bodyCodePoints > 5000) '正文超出${_bodyCodePoints - 5000}字',
    ].join(' · ');
    final metadata =
        '$dateTime  |  $_bodyCodePoints字'
        '${overLimit ? ' · $overflowText' : ''}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sp5,
        AppSpacing.sp4,
        AppSpacing.sp5,
        AppSpacing.sp3,
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints viewportConstraints) {
          return SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: viewportConstraints.maxHeight,
              ),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    TextField(
                      key: const ValueKey<String>('note-editor-title'),
                      controller: widget.titleController,
                      focusNode: widget.titleFocusNode,
                      enabled: !widget.isBusy,
                      readOnly: widget.isBusy,
                      textInputAction: TextInputAction.next,
                      onSubmitted: (_) => widget.bodyFocusNode.requestFocus(),
                      onChanged: widget.onTitleChanged,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                        color: tokens.color('text'),
                      ),
                      decoration: InputDecoration(
                        hintText: '标题',
                        hintStyle: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: tokens.color('faint'),
                        ),
                        isCollapsed: true,
                        filled: false,
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        focusedErrorBorder: InputBorder.none,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sp2),
                    SizedBox(
                      height:
                          AppFontScale.micro.size *
                          AppFontScale.micro.lineHeight *
                          MediaQuery.textScalerOf(context).scale(1),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          metadata,
                          key: const Key('note-editor-metadata'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: AppFontScale.micro.size,
                            height: AppFontScale.micro.lineHeight,
                            color: overLimit
                                ? tokens.color('danger')
                                : tokens.color('faint'),
                          ),
                        ),
                      ),
                    ),
                    if (widget.errorText != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.sp3),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sp3,
                          vertical: AppSpacing.sp2,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.color('danger-bg'),
                          borderRadius: BorderRadius.all(tokens.radius('r-sm')),
                        ),
                        child: Text(
                          widget.errorText!,
                          style: TextStyle(
                            fontSize: AppFontScale.bodySmall.size,
                            color: tokens.color('danger'),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.sp2),
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: widget.bodyFocusNode.requestFocus,
                        child: TextField(
                          key: const ValueKey<String>('note-editor-body'),
                          controller: widget.bodyController,
                          focusNode: widget.bodyFocusNode,
                          enabled: !widget.isBusy,
                          readOnly: widget.isBusy,
                          minLines: 12,
                          maxLines: null,
                          keyboardType: TextInputType.multiline,
                          textAlignVertical: TextAlignVertical.top,
                          onChanged: widget.onBodyChanged,
                          style: TextStyle(
                            fontSize: AppFontScale.body.size,
                            height: AppFontScale.body.lineHeight,
                            color: tokens.color('text'),
                          ),
                          decoration: InputDecoration(
                            hintText: '开始书写',
                            hintStyle: TextStyle(
                              fontSize: AppFontScale.body.size,
                              color: tokens.color('faint'),
                            ),
                            isCollapsed: true,
                            filled: false,
                            contentPadding: EdgeInsets.zero,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                          ),
                        ),
                      ),
                    ),
                    if (widget.footer != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.sp2),
                      widget.footer!,
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
