// ============================================================================
// settings/settings_widgets.dart —— 设置页的**通用件**（分组卡 / 行 / 对话框）
// ----------------------------------------------------------------------------
// 依据：docs/design/design-spec.md §3.2（布局模式）、§3.3（各分组内容与特殊行）、
//       §2.5（强确认对话框）、§2.6（输入框规格）
//
// 【视觉口径 · 方向 B】
//   · 分组标题置于卡片外，bodySmall 14/600 `text-sub`；无外框 surface 色阶卡，r-xl；
//   · 设置行最小高 56dp；标题 body 16/500 `text`，说明 bodySmall 14/400 `text-sub`；
//     右值 bodySmall 14 `text-2` + 18dp chevron `text-sub`；行顶分隔 1dp `line-2`，
//     并入下方行热区；窄屏 / 大字号时右侧控件换行；
//   · 危险行标题 `danger`（说明照常 `text-sub`）。
//
// 【纪律】
//   · **零裸色值**：颜色一律取自 `tokens/app_tokens.dart`（V 纪律）；
//   · **状态不只靠颜色**（V9）：危险行同时有「清除 / 清空」文案；
//   · 不用 opacity 表达禁用（V10）。
// ============================================================================

import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter/services.dart'
    show
        HardwareKeyboard,
        KeyEvent,
        KeyDownEvent,
        KeyRepeatEvent,
        LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../tokens/app_tokens.dart';

/// 设置分组（**标题在色阶卡外；卡片本身无外框**）。
class SettingsGroup extends StatelessWidget {
  /// 构造设置分组。
  const SettingsGroup({
    super.key,
    required this.title,
    required this.children,
    this.note,
  });

  /// 组标题（bodySmall 14/600 `text-sub`）。
  final String title;

  /// 组内行（行间分隔线并入下方行热区；首行无分隔线）。
  final List<Widget> children;

  /// 组级说明（如密钥的备份排除说明）。
  final String? note;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      // 行间线属于下方行的 InkWell，点中缝仍触发下方行；首行没有顶部线。
      rows.add(_withTopDivider(children[i], topDivider: i > 0));
    }
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sp5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(
              left: AppSpacing.sp4,
              bottom: AppSpacing.sp2,
            ),
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                fontWeight: FontWeight.w600,
                height: AppFontScale.bodySmall.lineHeight,
                color: tokens.color('text-sub'),
                fontFamilyFallback: AppFontScale.sansStack,
              ),
            ),
          ),
          Container(
            key: ValueKey<String>('settings-group-card-$title'),
            decoration: BoxDecoration(
              color: tokens.color('surface'),
              borderRadius: BorderRadius.all(tokens.radius('r-xl')),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ...rows,
                if (note != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.sp4,
                      AppSpacing.sp3,
                      AppSpacing.sp4,
                      AppSpacing.sp4,
                    ),
                    child: Text(
                      note!,
                      style: TextStyle(
                        fontSize: AppFontScale.bodySmall.size,
                        height: AppFontScale.bodySmall.lineHeight,
                        color: tokens.color('text-sub'),
                        fontFamilyFallback: AppFontScale.sansStack,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 给行补上顶部分隔线；线保留在该行命中区域内。
  Widget _withTopDivider(Widget child, {required bool topDivider}) {
    if (child is SettingsRow) {
      return child.copyWith(topDivider: topDivider);
    }
    return child;
  }
}

/// 设置行（**标题 + 说明 + 右侧控件**）。
class SettingsRow extends StatelessWidget {
  /// 构造设置行。
  const SettingsRow({
    super.key,
    required this.title,
    this.description,
    this.trailing,
    this.onTap,
    this.danger = false,
    this.valueText,
    this.topDivider = false,
  });

  /// 行标题（body 16/500）。
  final String title;

  /// 行说明（bodySmall 14/400 `text-sub`；可空）。
  final String? description;

  /// 右侧控件（开关 / 文本钮 / null）。
  final Widget? trailing;

  /// 点击回调（null = 不可点）。
  final VoidCallback? onTap;

  /// 是否是危险行（标题走 `--danger`）。
  final bool danger;

  /// 右侧值文本（bodySmall 14 `text-2`；与 chevron 一起出现）。
  final String? valueText;

  /// 行**上方**的 1dp `line-2` 分隔线（**并入本行热区**；OBS-B4-01）。
  ///
  /// ⚠️ **为什么分隔线要归到「下方那一行」**：分隔线原本是组内的**独立
  ///   widget** → 不属于任何一行的热区 → 「瞄准行上沿」的点击落在分隔线上
  ///   就**无响应**（批 4 走查「行上段点击无响应」的机械成因）。
  ///   现在分隔线画在**本行的热区内部**（行盒顶部 1dp）→
  ///   · 点行上沿（含分隔线）→ 命中**本行**（不误触发上一行）；
  ///   · 命中域**只增不减**；视觉为 1dp `line-2` 全宽细线。
  ///   组首行不绘分隔线；其余行线高计入该行 56dp 最小高。
  final bool topDivider;

  /// 复制一份（**只改分隔线**；组构建器用它给各行补上分隔线）。
  SettingsRow copyWith({bool? topDivider}) {
    return SettingsRow(
      key: key,
      title: title,
      description: description,
      trailing: trailing,
      onTap: onTap,
      danger: danger,
      valueText: valueText,
      topDivider: topDivider ?? this.topDivider,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final titleColor = danger ? tokens.color('danger') : tokens.color('text');
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          title,
          style: TextStyle(
            fontSize: AppFontScale.body.size,
            fontWeight: FontWeight.w500,
            height: AppFontScale.body.lineHeight,
            color: titleColor,
            fontFamilyFallback: AppFontScale.sansStack,
          ),
        ),
        if (description != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sp1),
          Text(
            description!,
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              height: AppFontScale.bodySmall.lineHeight,
              color: tokens.color('text-sub'),
              fontFamilyFallback: AppFontScale.sansStack,
            ),
          ),
        ],
      ],
    );
    var right = trailing;
    if (right == null && valueText != null) {
      right = Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 180),
            child: Text(
              valueText!,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                height: AppFontScale.bodySmall.lineHeight,
                color: tokens.color('text-2'),
                fontFamilyFallback: AppFontScale.sansStack,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sp1),
          Icon(Icons.chevron_right, size: 18, color: tokens.color('text-sub')),
        ],
      );
    }
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sp4,
        vertical: AppSpacing.sp3,
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final stackTrailing =
              right != null && (constraints.maxWidth < 280 || textScale >= 1.5);
          if (stackTrailing) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                text,
                const SizedBox(height: AppSpacing.sp1),
                Align(alignment: Alignment.centerRight, child: right),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Expanded(child: text),
              if (right != null) ...<Widget>[
                const SizedBox(width: AppSpacing.sp2),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth * 0.48,
                  ),
                  child: right,
                ),
              ],
            ],
          );
        },
      ),
    );
    // 分隔线画在行的热区内部；中缝因此仍属于下方这一行。
    final body = topDivider
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Container(height: 1, color: tokens.color('line-2')),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: content,
              ),
            ],
          )
        : ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: content,
          );
    if (onTap == null) {
      return body;
    }
    return InkWell(onTap: onTap, child: body);
  }
}

/// 说明块（**组内 / 行下的补充口径**；13dp `--text-sub`）。
class SettingsNoteText extends StatelessWidget {
  /// 构造说明块。
  const SettingsNoteText({super.key, required this.text, this.danger = false});

  /// 说明文本。
  final String text;

  /// 是否走危险色（失败原因行）。
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Text(
      text,
      style: TextStyle(
        fontSize: AppFontScale.bodySmall.size,
        height: AppFontScale.bodySmall.lineHeight,
        color: danger ? tokens.color('danger-deep') : tokens.color('text-sub'),
      ),
    );
  }
}

/// 单选对话框（**选中即生效，无「确定/取消」**；design-spec §3.3）。
///
/// 返回选中的值；取消返回 null。
Future<T?> showSettingsChoice<T>(
  BuildContext context, {
  required String title,
  required List<T> options,
  required T selected,
  required String Function(T option) labelOf,
  String? description,
}) async {
  final tokens = AppTokens.of(Theme.of(context).brightness);
  final result = await showDialog<T>(
    context: context,
    barrierColor: tokens.mask('mask-strong'),
    builder: (BuildContext dialogContext) {
      return AlertDialog(
        backgroundColor: tokens.color('surface'),
        scrollable: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(tokens.radius('r-lg')),
        ),
        insetPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sp4,
          vertical: AppSpacing.sp6,
        ),
        titlePadding: const EdgeInsets.fromLTRB(
          AppSpacing.sp4,
          AppSpacing.sp4,
          AppSpacing.sp4,
          0,
        ),
        contentPadding: const EdgeInsets.fromLTRB(
          AppSpacing.sp4,
          AppSpacing.sp3,
          AppSpacing.sp4,
          0,
        ),
        actionsPadding: const EdgeInsets.fromLTRB(
          AppSpacing.sp4,
          AppSpacing.sp2,
          AppSpacing.sp4,
          AppSpacing.sp4,
        ),
        title: Text(
          title,
          style: TextStyle(
            fontSize: AppFontScale.h3.size,
            fontWeight: FontWeight.w700,
            height: AppFontScale.h3.lineHeight,
            color: tokens.color('text'),
            fontFamilyFallback: AppFontScale.sansStack,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (description != null) ...<Widget>[
                Text(
                  description,
                  style: TextStyle(
                    fontSize: AppFontScale.bodySmall.size,
                    height: AppFontScale.bodySmall.lineHeight,
                    color: tokens.color('text-sub'),
                    fontFamilyFallback: AppFontScale.sansStack,
                  ),
                ),
                const SizedBox(height: AppSpacing.sp2),
              ],
              for (final option in options)
                InkWell(
                  borderRadius: BorderRadius.all(tokens.radius('r-md')),
                  onTap: () => Navigator.of(dialogContext).pop(option),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sp2,
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              labelOf(option),
                              style: TextStyle(
                                fontSize: AppFontScale.body.size,
                                color: tokens.color('text'),
                                fontFamilyFallback: AppFontScale.sansStack,
                              ),
                            ),
                          ),
                          if (option == selected)
                            Icon(
                              Icons.check,
                              size: 20,
                              color: tokens.color('primary-deep'),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            style: TextButton.styleFrom(
              foregroundColor: tokens.color('text-sub'),
              minimumSize: const Size(44, 44),
            ),
            child: const Text('取消'),
          ),
        ],
      );
    },
  );
  return result;
}

/// 文本输入对话框（**输入框按 §2.6 规格**）。
///
/// 返回输入文本；取消返回 null。
///
/// ⚠️ **D-B3-02 修复**：控制器生命周期由 [_SettingsInputField] 持有——
///   `showDialog` 的 Future 在 pop 时即完成，**退出动画还在引用输入框**；
///   旧实现此时就 `controller.dispose()` → 动画期读到已销毁控制器 → 整树红屏
///   （设备走查 AUX-AC-01 复现）。现在 dispose 随输入框真正卸载（=动画完成）。
Future<String?> showSettingsTextInput(
  BuildContext context, {
  required String title,
  String? description,
  String? label,
  String? initialValue,
  bool obscure = false,
  String confirmLabel = '保存',
  String? hintText,
}) async {
  final tokens = AppTokens.of(Theme.of(context).brightness);
  final inputKey = GlobalKey<_SettingsInputFieldState>();
  return showDialog<String>(
    context: context,
    barrierColor: tokens.mask('mask-strong'),
    builder: (BuildContext dialogContext) {
      return AlertDialog(
        backgroundColor: tokens.color('surface'),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(tokens.radius('r-lg')),
        ),
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sp4,
          vertical: AppSpacing.sp6,
        ),
        titlePadding: const EdgeInsets.fromLTRB(
          AppSpacing.sp4,
          AppSpacing.sp4,
          AppSpacing.sp4,
          0,
        ),
        contentPadding: const EdgeInsets.fromLTRB(
          AppSpacing.sp4,
          AppSpacing.sp3,
          AppSpacing.sp4,
          0,
        ),
        actionsPadding: const EdgeInsets.fromLTRB(
          AppSpacing.sp4,
          AppSpacing.sp2,
          AppSpacing.sp4,
          AppSpacing.sp4,
        ),
        title: Text(
          title,
          style: TextStyle(
            fontSize: AppFontScale.h3.size,
            fontWeight: FontWeight.w700,
            height: AppFontScale.h3.lineHeight,
            color: tokens.color('text'),
            fontFamilyFallback: AppFontScale.sansStack,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (description != null) ...<Widget>[
              Text(
                description,
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  height: AppFontScale.bodySmall.lineHeight,
                  color: tokens.color('text-sub'),
                  fontFamilyFallback: AppFontScale.sansStack,
                ),
              ),
              const SizedBox(height: AppSpacing.sp3),
            ],
            if (label != null) ...<Widget>[
              Text(
                label,
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  height: AppFontScale.bodySmall.lineHeight,
                  color: tokens.color('text-sub'),
                  fontFamilyFallback: AppFontScale.sansStack,
                ),
              ),
              const SizedBox(height: AppSpacing.sp1),
            ],
            _SettingsInputField(
              key: inputKey,
              initialValue: initialValue,
              obscure: obscure,
              hintText: hintText,
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            style: TextButton.styleFrom(
              foregroundColor: tokens.color('text-sub'),
              minimumSize: const Size(44, 44),
            ),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext)
                    .pop(inputKey.currentState?.text.trim()),
            style: TextButton.styleFrom(
              foregroundColor: tokens.color('primary-deep'),
              minimumSize: const Size(44, 44),
            ),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
}

/// 对话框输入框（**自持控制器**：随输入框卸载才释放，D-B3-02）。
class _SettingsInputField extends StatefulWidget {
  const _SettingsInputField({
    super.key,
    this.initialValue,
    this.obscure = false,
    this.hintText,
  });

  /// 初始文本。
  final String? initialValue;

  /// 是否打码显示。
  final bool obscure;

  /// 占位提示。
  final String? hintText;

  @override
  State<_SettingsInputField> createState() => _SettingsInputFieldState();
}

class _SettingsInputFieldState extends State<_SettingsInputField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue ?? '',
  );

  /// 当前输入（去掉首尾空白）。
  String get text => _controller.text;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return TextField(
      controller: _controller,
      obscureText: widget.obscure,
      autofocus: true,
      style: TextStyle(
        fontSize: AppFontScale.body.size,
        color: tokens.color('text'),
      ),
      decoration: InputDecoration(
        hintText: widget.hintText,
        isDense: true,
        fillColor: tokens.color('bg'),
      ),
    );
  }
}

/// 时间选择对话框（**返回 `HH:mm` 文本**；取消返回 null）。
Future<String?> showSettingsTime(
  BuildContext context, {
  required String title,
  required String initial,
}) async {
  final parts = initial.split(':');
  final hour = int.tryParse(parts.isEmpty ? '' : parts.first) ?? 22;
  final minute = parts.length < 2 ? 0 : (int.tryParse(parts[1]) ?? 0);
  final picked = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(
      hour: hour.clamp(0, 23),
      minute: minute.clamp(0, 59),
    ),
    helpText: title,
  );
  if (picked == null) return null;
  final hh = picked.hour.toString().padLeft(2, '0');
  final mm = picked.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}

/// 日期选择对话框（**返回 `YYYY-MM-DD` 文本**；取消返回 null）。
Future<String?> showSettingsDate(
  BuildContext context, {
  String? initial,
}) async {
  final parsed = initial == null ? null : DateTime.tryParse(initial);
  final now = DateTime.now();
  final picked = await showDatePicker(
    context: context,
    initialDate: parsed ?? now,
    firstDate: DateTime(now.year - 30),
    lastDate: DateTime(now.year + 30),
    helpText: '目标日期',
  );
  if (picked == null) return null;
  final y = picked.year.toString().padLeft(4, '0');
  final m = picked.month.toString().padLeft(2, '0');
  final d = picked.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// 强确认对话框（**清空全部 / 模块级清空 / 删除**；design-spec §2.5）。
///
/// ⚠️ 危险按钮**文案必须写明对象**（不写「确定」）；范围正文逐行列出
///   受影响数据与不受影响项（OV-6）。
///
/// 方向 B 表现：`surface` / `r-lg`、h3 18/700 标题、bodySmall 14 范围正文；
/// 不可逆行维持 `danger` 600。危险执行钮维持 OutlinedButton 语义，视觉使用
/// `danger-bg` 色调填充、无描边，最小高 50；取消热区 ≥44。确认范围、返回值与取消
/// 路径保持既有契约。
Future<bool> showStrongConfirm(
  BuildContext context, {
  required String title,
  required List<String> scopeLines,
  required String confirmLabel,
  bool destructive = true,
  Set<int> irreversibleLines = const <int>{},
  Key? confirmButtonKey,
}) {
  final irreversible = irreversibleLines.isNotEmpty
      ? irreversibleLines
      : <int>{
          for (var i = 0; i < scopeLines.length; i++)
            if (scopeLines[i].contains('不可撤销')) i,
        };
  final mediaSize = MediaQuery.sizeOf(context);
  // 宽 min(360dp, 屏宽 − 32dp)：两侧各留 16dp 边距（§2.5）。
  final dialogWidth = mediaSize.width - 32 < 360 ? mediaSize.width - 32 : 360.0;
  return showDialog<bool>(
    context: context,
    barrierColor: AppTokens.of(Theme.of(context).brightness)
        .mask('mask-strong'),
    requestFocus: true,
    builder: (BuildContext dialogContext) => _StrongConfirmDialog(
      title: title,
      scopeLines: scopeLines,
      confirmLabel: confirmLabel,
      destructive: destructive,
      irreversibleLines: irreversible,
      dialogWidth: dialogWidth,
      confirmButtonKey: confirmButtonKey,
    ),
  ).then((bool? result) => result ?? false);
}

class _StrongConfirmDialog extends StatefulWidget {
  const _StrongConfirmDialog({
    required this.title,
    required this.scopeLines,
    required this.confirmLabel,
    required this.destructive,
    required this.irreversibleLines,
    required this.dialogWidth,
    this.confirmButtonKey,
  });

  final String title;
  final List<String> scopeLines;
  final String confirmLabel;
  final bool destructive;
  final Set<int> irreversibleLines;
  final double dialogWidth;
  final Key? confirmButtonKey;

  @override
  State<_StrongConfirmDialog> createState() => _StrongConfirmDialogState();
}

class _StrongConfirmDialogState extends State<_StrongConfirmDialog> {
  late final FocusNode _cancelFocusNode = FocusNode(
    debugLabel: 'strong-confirm-cancel',
  );
  late final FocusNode _confirmFocusNode = FocusNode(
    debugLabel: 'strong-confirm-execute',
  );

  @override
  void dispose() {
    _cancelFocusNode.dispose();
    _confirmFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final mediaSize = MediaQuery.sizeOf(context);
    return Focus(
      onKeyEvent: (FocusNode node, KeyEvent event) {
        if ((event is KeyDownEvent || event is KeyRepeatEvent) &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          Navigator.of(context).pop(false);
          return KeyEventResult.handled;
        }
        if ((event is KeyDownEvent || event is KeyRepeatEvent) &&
            event.logicalKey == LogicalKeyboardKey.tab) {
          if (HardwareKeyboard.instance.isShiftPressed &&
              _cancelFocusNode.hasPrimaryFocus) {
            _confirmFocusNode.requestFocus();
            return KeyEventResult.handled;
          }
          if (!HardwareKeyboard.instance.isShiftPressed &&
              _confirmFocusNode.hasPrimaryFocus) {
            _cancelFocusNode.requestFocus();
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
      child: AlertDialog(
        backgroundColor: tokens.color('surface'),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(tokens.radius('r-lg')),
        ),
        titlePadding: const EdgeInsets.fromLTRB(
          AppSpacing.sp4,
          AppSpacing.sp4,
          AppSpacing.sp4,
          0,
        ),
        contentPadding: const EdgeInsets.fromLTRB(
          AppSpacing.sp4,
          AppSpacing.sp3,
          AppSpacing.sp4,
          0,
        ),
        actionsPadding: const EdgeInsets.fromLTRB(
          AppSpacing.sp4,
          AppSpacing.sp2,
          AppSpacing.sp4,
          AppSpacing.sp4,
        ),
        insetPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sp4,
          vertical: AppSpacing.sp6,
        ),
        constraints: BoxConstraints(
          minWidth: widget.dialogWidth,
          maxWidth: widget.dialogWidth,
        ),
        title: Text(
          widget.title,
          style: TextStyle(
            fontSize: AppFontScale.h3.size,
            fontWeight: FontWeight.w700,
            height: AppFontScale.h3.lineHeight,
            color: tokens.color('text'),
            fontFamilyFallback: AppFontScale.sansStack,
          ),
        ),
        content: SingleChildScrollView(
          // 范围正文最多四行（清空全部）→ 小屏 + 大字号下仍可能超高
          //（§2.5「大字/窄屏」两完整按钮的同一考虑）→ 可滚，不溢出。
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (final (int index, String line)
                  in widget.scopeLines.indexed) ...<Widget>[
                Text(
                  line,
                  style: TextStyle(
                    fontSize: AppFontScale.bodySmall.size,
                    height: AppFontScale.bodySmall.lineHeight,
                    // ⚠️ 不可逆行走 `--danger`（§2.5「区间内 --danger」）；
                    //   其余范围行 `--text-sub`。
                    color: widget.irreversibleLines.contains(index)
                        ? tokens.color('danger')
                        : tokens.color('text-sub'),
                    fontWeight: widget.irreversibleLines.contains(index)
                        ? FontWeight.w600
                        : FontWeight.w400,
                    fontFamilyFallback: AppFontScale.sansStack,
                  ),
                ),
                const SizedBox(height: AppSpacing.sp1),
              ],
            ],
          ),
        ),
        actions: <Widget>[
          Builder(
            builder: (BuildContext actionsContext) {
              final stackActions =
                  mediaSize.width < 300 ||
                  MediaQuery.textScalerOf(actionsContext).scale(1) >= 1.5;
              final cancel = FocusTraversalOrder(
                order: const NumericFocusOrder(0),
                child: Semantics(
                  key: const Key('strong-confirm-cancel-semantics'),
                  sortKey: const OrdinalSortKey(0),
                  child: TextButton(
                    key: const Key('strong-confirm-cancel'),
                    focusNode: _cancelFocusNode,
                    autofocus: true,
                    onPressed: () => Navigator.of(context).pop(false),
                    style: TextButton.styleFrom(
                      foregroundColor: tokens.color('text-sub'),
                      minimumSize: const Size(44, 44),
                    ),
                    child: const Text('取消'),
                  ),
                ),
              );
              final confirmChild = widget.destructive
                  ? OutlinedButton(
                      key: widget.confirmButtonKey,
                      focusNode: _confirmFocusNode,
                      autofocus: false,
                      onPressed: () => Navigator.of(context).pop(true),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: tokens.color('danger'),
                        backgroundColor: tokens.color('danger-bg'),
                        minimumSize: const Size(120, 50),
                        side: BorderSide.none,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.all(
                            tokens.radius('r-pill'),
                          ),
                        ),
                      ),
                      child: Text(
                        widget.confirmLabel,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    )
                  : FilledButton(
                      key: widget.confirmButtonKey,
                      focusNode: _confirmFocusNode,
                      autofocus: false,
                      onPressed: () => Navigator.of(context).pop(true),
                      child: Text(widget.confirmLabel),
                    );
              final confirm = FocusTraversalOrder(
                order: const NumericFocusOrder(1),
                child: Semantics(
                  key: const Key('strong-confirm-execute-semantics'),
                  sortKey: const OrdinalSortKey(1),
                  child: confirmChild,
                ),
              );
              return FocusTraversalGroup(
                policy: OrderedTraversalPolicy(),
                child: stackActions
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[cancel, confirm],
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[cancel, confirm],
                      ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// 设置页标题（使用主题 h1：22/700 无衬线）。
class SettingsPageTitle extends StatelessWidget {
  /// 构造标题。
  const SettingsPageTitle({super.key, required this.text});

  /// 标题文本。
  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Text(
      text,
      style: TextStyle(
        fontSize: AppFontScale.h1.size,
        fontWeight: AppFontScale.h1.weight,
        height: AppFontScale.h1.lineHeight,
        letterSpacing: AppFontScale.h1.letterSpacing,
        fontFamilyFallback: AppFontScale.sansStack,
        color: tokens.color('text'),
      ),
    );
  }
}
