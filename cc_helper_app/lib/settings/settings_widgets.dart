// ============================================================================
// settings/settings_widgets.dart —— 设置页的**通用件**（分组卡 / 行 / 对话框）
// ----------------------------------------------------------------------------
// 依据：docs/design/design-spec.md §3.2（布局模式）、§3.3（各分组内容与特殊行）、
//       §2.5（强确认对话框）、§2.6（输入框规格）
//
// 【视觉口径 · 方向 C（AD-046 / 2026-12-06 用户裁决按原型实装）】
//   · 分组 = 无外框 surface 白卡 r22（`r-xl`=22px），组标题弱化为卡内首行
//     （bodySmall 14/600 `text-sub`；原型 `.grp` 无标题，标题按实装约束保留）；
//   · 设置行最小高 58dp；24dp 纯黑线性 leading 图标（`line_icons`，C2）；
//     标题 rowTitle 17/500 `text`，说明 bodySmall 14/400 `text-sub`；
//     右值 15px `text-sub` + 18dp chevron `faint`；行顶分隔 1dp `line-2`
//     并入下方行热区（有图标时从图标后起线，原型 `.row + .row::before`）；
//     窄屏 / 大字号时右侧控件换行；
//   · 危险行标题与图标同走 `danger`（说明照常 `text-sub`）。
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
import '../widgets/line_icons.dart';

/// 设置分组（**无外框 surface 白卡 r22；组标题弱化为卡内首行**）。
class SettingsGroup extends StatelessWidget {
  /// 构造设置分组。
  const SettingsGroup({
    super.key,
    this.title,
    this.onHelp,
    this.tokens,
    required this.children,
    this.note,
  });

  /// 组标题（bodySmall 14/600 `text-sub`；卡内首行，原型 `.sec-title` 样式）。
  ///
  /// 可空：无标题白卡（原型 `.grp` 不带标题）——「桌面小组件」入口等
  /// **单行独立卡**用 `title: null` 直出（方向 C 波次）。
  final String? title;

  /// 点击组标题旁的问号查看说明。
  final VoidCallback? onHelp;

  /// 允许局部使用与页面不同的配色。
  final AppTokenSet? tokens;

  /// 组内行（行间分隔线并入下方行热区；首行无分隔线）。
  final List<Widget> children;

  /// 组级说明（如密钥的备份排除说明）。
  final String? note;

  @override
  Widget build(BuildContext context) {
    final tokens = this.tokens ?? AppTokens.of(Theme.of(context).brightness);
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      // 行间线属于下方行的 InkWell，点中缝仍触发下方行；首行没有顶部线。
      rows.add(_withTopDivider(children[i], topDivider: i > 0));
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Container(
        key: ValueKey<String>('settings-group-card-$title'),
        decoration: BoxDecoration(
          color: tokens.color('card'),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: tokens.color('line')),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (title != null)
                Padding(
                  padding: onHelp == null
                      ? const EdgeInsets.fromLTRB(12, 12, 12, 8)
                      : const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          title!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            height: AppFontScale.bodySmall.lineHeight,
                            color: tokens.color('text'),
                            fontFamilyFallback: AppFontScale.sansStack,
                          ),
                        ),
                      ),
                      if (onHelp != null)
                        IconButton(
                          tooltip: '$title说明',
                          onPressed: onHelp,
                          icon: LineIcon(
                            'help',
                            size: 20,
                            color: tokens.color('green'),
                          ),
                        ),
                    ],
                  ),
                ),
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
                      color: tokens.color('sub'),
                      fontFamilyFallback: AppFontScale.sansStack,
                    ),
                  ),
                ),
            ],
          ),
        ),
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

/// 设置行（**图标 + 标题 + 说明 + 右侧控件**）。
class SettingsRow extends StatelessWidget {
  /// 构造设置行。
  const SettingsRow({
    super.key,
    required this.title,
    this.icon,
    this.description,
    this.trailing,
    this.onTap,
    this.danger = false,
    this.valueText,
    this.showChevron = true,
    this.topDivider = false,
    this.tokens,
  });

  /// 行标题（rowTitle 17/500）。
  final String title;

  /// leading 线性图标 key（[LineIcon]；与原型 ICONS 表同名，缺省无图标）。
  ///
  /// 方向 C：24dp 纯黑线性（C2）；危险行随标题走 `danger` 色
  /// （原型 `.row.danger .ri`）。
  final String? icon;

  /// 行说明（bodySmall 14/400 `text-sub`；可空；**如实披露不删**）。
  final String? description;

  /// 右侧控件（开关 / 文本钮 / null）。
  final Widget? trailing;

  /// 点击回调（null = 不可点）。
  final VoidCallback? onTap;

  /// 是否是危险行（标题与图标走 `--danger`）。
  final bool danger;

  /// 右侧值文本（15px `text-sub`；与 chevron 一起出现）。
  final String? valueText;

  /// 是否画右侧 chevron（原型 `chev:false` 的行：能力状态 / 密钥 / 版本）。
  final bool showChevron;

  /// 行**上方**的 1dp `line-2` 分隔线（**并入本行热区**；OBS-B4-01）。
  ///
  /// ⚠️ **为什么分隔线要归到「下方那一行」**：分隔线原本是组内的**独立
  ///   widget** → 不属于任何一行的热区 → 「瞄准行上沿」的点击落在分隔线上
  ///   就**无响应**（批 4 走查「行上段点击无响应」的机械成因）。
  ///   现在分隔线画在**本行的热区内部**（行盒顶部 1dp）→
  ///   · 点行上沿（含分隔线）→ 命中**本行**（不误触发上一行）；
  ///   · 命中域**只增不减**；有图标时线从图标后起（原型 `.row + .row::before`
  ///     的 `left:54px` 同口径）。
  ///   组首行不绘分隔线；其余行线高计入该行 58dp 最小高。
  final bool topDivider;

  /// 允许局部使用与页面不同的配色。
  final AppTokenSet? tokens;

  /// 复制一份（**只改分隔线**；组构建器用它给各行补上分隔线）。
  SettingsRow copyWith({bool? topDivider}) {
    return SettingsRow(
      key: key,
      title: title,
      icon: icon,
      description: description,
      trailing: trailing,
      onTap: onTap,
      danger: danger,
      valueText: valueText,
      showChevron: showChevron,
      topDivider: topDivider ?? this.topDivider,
      tokens: tokens,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = this.tokens ?? AppTokens.of(Theme.of(context).brightness);
    final titleColor = danger ? tokens.color('danger') : tokens.color('text');
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          title,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            height: AppFontScale.rowTitle.lineHeight,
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
              color: tokens.color('sub'),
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
          Flexible(
            child: Text(
              valueText!,
              textAlign: TextAlign.right,
              // 方向 C 右值：15px 次文字色（原型 `.row .rv`）。
              style: TextStyle(
                fontSize: 15,
                height: AppFontScale.bodySmall.lineHeight,
                color: tokens.color('sub'),
                fontFamilyFallback: AppFontScale.sansStack,
              ),
            ),
          ),
          if (showChevron) ...<Widget>[
            const SizedBox(width: AppSpacing.sp1),
            LineIcon('chev', size: 18, color: tokens.color('faint')),
          ],
        ],
      );
    } else if (right == null && showChevron) {
      // 无右值也保留 chevron 的行（纯导航行；原型 `.rchev` faint）。
      right = LineIcon('chev', size: 18, color: tokens.color('faint'));
    }
    final leading = icon == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sp3),
            child: Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tokens.color('block'),
                borderRadius: BorderRadius.circular(10),
              ),
              child: LineIcon(
                icon!,
                size: 16,
                color: tokens.color(danger ? 'danger' : 'green'),
              ),
            ),
          );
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
                if (leading != null)
                  // The stretched column must not widen the 24dp icon canvas.
                  Align(alignment: Alignment.centerLeft, child: leading),
                text,
                const SizedBox(height: AppSpacing.sp1),
                // stackTrailing 分支里 right 已被布尔提升为非空（281 行判过）。
                Align(alignment: Alignment.centerRight, child: right),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              ?leading,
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
    // 有图标时线从图标后起（sp4 + 24 + sp3，原型 left:54px 同口径）。
    final divider = Container(
      height: 1,
      margin: const EdgeInsets.only(left: 12, right: 12),
      color: tokens.color('line'),
    );
    final body = topDivider
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              divider,
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 58),
                child: content,
              ),
            ],
          )
        : ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 58),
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
        color: danger ? tokens.color('danger') : tokens.color('sub'),
      ),
    );
  }
}

/// 单选对话框（**选中即生效，无「确定/取消」**；design-spec §3.3）。
///
/// 返回选中的值；取消返回 null。
///
/// 方向 C 表现（原型 `.dlg`）：r26 卡（`r-lg`=26px）、标题 18/600 居中、
/// 选中行右侧 `blue` 勾、取消为整宽底置钮（发丝线分隔）；「选中即生效」
/// 契约不变。
Future<T?> showSettingsChoice<T>(
  BuildContext context, {
  required String title,
  required List<T> options,
  required T selected,
  required String Function(T option) labelOf,
  String? description,
  Set<T> disabled = const <Never>{},
  String Function(T option)? disabledReasonOf,
}) async {
  final tokens = AppTokens.of(Theme.of(context).brightness);
  final result = await showDialog<T>(
    context: context,
    barrierColor: tokens.mask('mask'),
    builder: (BuildContext dialogContext) {
      return AlertDialog(
        backgroundColor: tokens.color('card'),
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
          AppSpacing.sp6,
          AppSpacing.sp4,
          0,
        ),
        contentPadding: const EdgeInsets.fromLTRB(
          AppSpacing.sp4,
          AppSpacing.sp3,
          AppSpacing.sp4,
          AppSpacing.sp3,
        ),
        title: Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: AppFontScale.h1.size,
            fontWeight: FontWeight.w600,
            height: AppFontScale.h1.lineHeight,
            color: tokens.color('text'),
            fontFamilyFallback: AppFontScale.sansStack,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (description != null) ...<Widget>[
                Text(
                  description,
                  style: TextStyle(
                    fontSize: AppFontScale.bodySmall.size,
                    height: AppFontScale.bodySmall.lineHeight,
                    color: tokens.color('sub'),
                    fontFamilyFallback: AppFontScale.sansStack,
                  ),
                ),
                const SizedBox(height: AppSpacing.sp2),
              ],
              for (final option in options)
                if (disabled.contains(option))
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 50),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sp2,
                        vertical: AppSpacing.sp2,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            labelOf(option),
                            style: TextStyle(
                              fontSize: AppFontScale.body.size,
                              color: tokens.color('sub'),
                              fontFamilyFallback: AppFontScale.sansStack,
                            ),
                          ),
                          if (disabledReasonOf != null) ...<Widget>[
                            const SizedBox(height: 2),
                            Text(
                              disabledReasonOf(option),
                              style: TextStyle(
                                fontSize: AppFontScale.micro.size,
                                height: 1.45,
                                color: tokens.color('sub'),
                                fontFamilyFallback: AppFontScale.sansStack,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                else
                  InkWell(
                    borderRadius: BorderRadius.all(tokens.radius('r-md')),
                    onTap: () => Navigator.of(dialogContext).pop(option),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 50),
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
                              LineIcon(
                                'check',
                                size: 20,
                                color: tokens.color('blue'),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              const SizedBox(height: AppSpacing.sp3),
              Divider(height: 1, color: tokens.color('line')),
              SizedBox(
                height: 52,
                child: TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  style: TextButton.styleFrom(
                    foregroundColor: tokens.color('blue-d'),
                    minimumSize: const Size(44, 44),
                    textStyle: TextStyle(
                      fontSize: AppFontScale.body.size,
                      fontWeight: FontWeight.w500,
                      fontFamilyFallback: AppFontScale.sansStack,
                    ),
                  ),
                  child: const Text('取消'),
                ),
              ),
            ],
          ),
        ),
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
    barrierColor: tokens.mask('mask'),
    builder: (BuildContext dialogContext) {
      return AlertDialog(
        backgroundColor: tokens.color('card'),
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
                  color: tokens.color('sub'),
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
                  color: tokens.color('sub'),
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
              foregroundColor: tokens.color('sub'),
              minimumSize: const Size(44, 44),
            ),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext)
                    .pop(inputKey.currentState?.text.trim()),
            style: TextButton.styleFrom(
              foregroundColor: tokens.color('blue-d'),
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
/// 方向 C 表现（原型 strong-confirm 镜头）：`surface` / r26 卡（`r-lg`）、
/// 标题 18/600 居中、范围正文为**圆点列表**（统一强调色 `text-2`，**无逐行
/// 危险色**）；按钮**整宽纵排**（取消在上、危险执行钮红字，发丝线分隔）。
/// 焦点循环 / Esc / confirmButtonKey / Semantics 键契约保持既有口径；
/// 确认范围、返回值与取消路径不变。
Future<bool> showStrongConfirm(
  BuildContext context, {
  required String title,
  required List<String> scopeLines,
  required String confirmLabel,
  bool destructive = true,
  Key? confirmButtonKey,
}) {
  final mediaSize = MediaQuery.sizeOf(context);
  // 宽 min(360dp, 屏宽 − 32dp)：两侧各留 16dp 边距（§2.5）。
  final dialogWidth = mediaSize.width - 32 < 360 ? mediaSize.width - 32 : 360.0;
  return showDialog<bool>(
    context: context,
    barrierColor: AppTokens.of(Theme.of(context).brightness).mask('mask'),
    requestFocus: true,
    builder: (BuildContext dialogContext) => _StrongConfirmDialog(
      title: title,
      scopeLines: scopeLines,
      confirmLabel: confirmLabel,
      destructive: destructive,
      dialogWidth: dialogWidth,
      confirmButtonKey: confirmButtonKey,
    ),
  ).then((bool? result) => result ?? false);
}

/// 联动生成的待办后来有过编辑时，两处撤销入口展示相同的变更说明。
Future<bool> confirmChangedTodoUndo(BuildContext context, List<String> changes) async {
  if (!context.mounted) return false;
  final accepted = await showStrongConfirm(
    context,
    title: '撤销并删除已修改的待办？',
    scopeLines: [...changes, '撤销会删除这条待办及后续修改。'],
    confirmLabel: '仍然撤销',
  );
  return context.mounted && accepted;
}

class _StrongConfirmDialog extends StatefulWidget {
  const _StrongConfirmDialog({
    required this.title,
    required this.scopeLines,
    required this.confirmLabel,
    required this.destructive,
    required this.dialogWidth,
    this.confirmButtonKey,
  });

  final String title;
  final List<String> scopeLines;
  final String confirmLabel;
  final bool destructive;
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
  bool _closed = false;

  void _finish(bool result) {
    if (_closed) return;
    _closed = true;
    Navigator.of(context).pop(result);
  }

  @override
  void dispose() {
    _cancelFocusNode.dispose();
    _confirmFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Focus(
      onKeyEvent: (FocusNode node, KeyEvent event) {
        if ((event is KeyDownEvent || event is KeyRepeatEvent) &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          _finish(false);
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
        backgroundColor: tokens.color('card'),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(tokens.radius('r-lg')),
        ),
        titlePadding: const EdgeInsets.fromLTRB(
          AppSpacing.sp4,
          AppSpacing.sp6,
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
          AppSpacing.sp4,
          AppSpacing.sp4,
          AppSpacing.sp3,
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
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: AppFontScale.h1.size,
            fontWeight: FontWeight.w600,
            height: AppFontScale.h1.lineHeight,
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
              // 圆点列表（原型 `.dlg .db li`）：4dp 圆点 + 统一强调色正文。
              for (final String line in widget.scopeLines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sp1),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Container(
                        width: 4,
                        height: 4,
                        margin: const EdgeInsets.only(
                          left: AppSpacing.sp1,
                          top: 10,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.color('faint'),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sp2),
                      Expanded(
                        child: Text(
                          line,
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.6,
                            // 方向 C：范围正文统一强调色，无逐行危险色。
                            color: tokens.color('text-2'),
                            fontFamilyFallback: AppFontScale.sansStack,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: <Widget>[
          // 整宽纵排（原型 `.dlg .dbtn`）：取消在上、执行在下，发丝线分隔。
          // ⚠️ `actions` 由 OverflowBar 承载 → 子树拿不到有界宽 → 用与内容区
          //   同宽的显式宽度（dialogWidth − 两侧 sp4）撑满整行。
          SizedBox(
            width: widget.dialogWidth - AppSpacing.sp4 * 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Divider(height: 1, color: tokens.color('line')),
                FocusTraversalGroup(
                  policy: OrderedTraversalPolicy(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      FocusTraversalOrder(
                        order: const NumericFocusOrder(0),
                        child: Semantics(
                          key: const Key('strong-confirm-cancel-semantics'),
                          sortKey: const OrdinalSortKey(0),
                          child: TextButton(
                            key: const Key('strong-confirm-cancel'),
                            focusNode: _cancelFocusNode,
                            autofocus: true,
                            onPressed: () => _finish(false),
                            style: TextButton.styleFrom(
                              foregroundColor: tokens.color('blue-d'),
                              minimumSize: const Size(44, 52),
                              textStyle: TextStyle(
                                fontSize: AppFontScale.body.size,
                                fontWeight: FontWeight.w500,
                                fontFamilyFallback: AppFontScale.sansStack,
                              ),
                            ),
                            child: const Text('取消'),
                          ),
                        ),
                      ),
                      Divider(height: 1, color: tokens.color('line')),
                      FocusTraversalOrder(
                        order: const NumericFocusOrder(1),
                        child: Semantics(
                          key: const Key('strong-confirm-execute-semantics'),
                          sortKey: const OrdinalSortKey(1),
                          child: widget.destructive
                              ? OutlinedButton(
                                  key: widget.confirmButtonKey,
                                  focusNode: _confirmFocusNode,
                                  autofocus: false,
                                  onPressed: () => _finish(true),
                                  style: OutlinedButton.styleFrom(
                                    // 方向 C：红字执行钮（原型 `.dbtn.danger`），
                                    // 无 danger-bg 填充、无描边。
                                    foregroundColor: tokens.color('danger'),
                                    backgroundColor: Colors.transparent,
                                    minimumSize: const Size(120, 52),
                                    side: BorderSide.none,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.all(
                                        tokens.radius('r-sm'),
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    widget.confirmLabel,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                )
                              : FilledButton(
                                  key: widget.confirmButtonKey,
                                  focusNode: _confirmFocusNode,
                                  autofocus: false,
                                  onPressed: () => _finish(true),
                                  child: Text(widget.confirmLabel),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 设置页顶栏。右侧只放页面操作，返回交给系统手势或返回键。
///
/// 标题走 [SettingsPageTitle]（h1 18/600 居中）。个人记忆页的「新增」等右侧
/// 动作经 [actions] 传入。
class SettingsTopBar extends StatelessWidget implements PreferredSizeWidget {
  /// 构造顶栏。
  const SettingsTopBar({
    super.key,
    required this.title,
    this.actions,
    this.centerTitle = false,
  });

  /// 总览和二级分组使用左对齐标题。
  final bool centerTitle;

  /// 标题文本（18/600 居中）。
  final String title;

  /// 顶栏右侧动作（可空）。
  final List<Widget>? actions;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return AppBar(
      backgroundColor: tokens.color('bg'),
      foregroundColor: tokens.color('text'),
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: centerTitle,
      automaticallyImplyLeading: false,
      title: SettingsPageTitle(text: title),
      actions: actions,
    );
  }
}

/// 设置页标题（方向 C：h1 18/600 无衬线居中，随全局字阶）。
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
