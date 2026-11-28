// ============================================================================
// settings/settings_widgets.dart —— 设置页的**通用件**（分组卡 / 行 / 对话框）
// ----------------------------------------------------------------------------
// 依据：docs/design/design-spec.md §3.2（布局模式）、§3.3（各分组内容与特殊行）、
//       §2.5（强确认对话框）、§2.6（输入框规格）
//
// 【视觉口径】
//   · 分组卡：底 `--surface`、圆角 22dp（`r-xl`）、`--shadow-e1`、组间 16dp、
//     页面左右 16dp；组标题 16dp/600 `--text`，下带 1dp `--line-2` 分隔；
//   · 设置行：min-height 48dp（热区 ≥44dp）；标题 15dp `--text`；
//     说明 13dp `--text-sub` 自然换行；右侧 = 值+chevron / 开关 / 文本钮；
//     行分隔 1dp `--line-2`（末行无）；值 14dp `--text-2`；chevron 16dp `--text-sub`；
//   · 危险行：标题 `--danger`（说明照常 `--text-sub`）。
//
// 【纪律】
//   · **零裸色值**：颜色一律取自 `tokens/app_tokens.dart`（V 纪律）；
//   · **状态不只靠颜色**（V9）：危险行同时有「清除 / 清空」文案；
//   · 不用 opacity 表达禁用（V10）。
// ============================================================================

import 'package:material_ui/material_ui.dart';

import '../tokens/app_tokens.dart';

/// 设置分组卡（**组标题 + 行列表**）。
class SettingsGroup extends StatelessWidget {
  /// 构造分组卡。
  const SettingsGroup({
    super.key,
    required this.title,
    required this.children,
    this.note,
  });

  /// 组标题（16dp/600）。
  final String title;

  /// 组内行（**行间自动加 1dp 分隔线；末行无**）。
  final List<Widget> children;

  /// 组级说明（如密钥的备份排除说明）。
  final String? note;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      // ⚠️ **分隔线并入该行的热区**（OBS-B4-01）：分隔线原本是组内的**独立
      //   widget** → 不属于任何一行的热区 → 「瞄准行上沿」的点击落在分隔线上
      //   就**无响应**。现在每行自己带 1dp 顶部分隔线（**在行的 InkWell 内**）
      //   → 点分隔线 = 点**下方那一行**（不误触发上一行）。
      //   ⚠️ **视觉不变**：分隔线仍是 1dp `--line-2` 全宽细线，位置逐像素不变
      //   （从「组的兄弟节点」搬进「行的盒子顶部」→ 行盒 +1dp，位置不变）。
      rows.add(_withTopDivider(children[i]));
    }
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sp4),
      decoration: BoxDecoration(
        color: tokens.color('surface'),
        borderRadius: BorderRadius.all(tokens.radius('r-xl')),
        boxShadow: tokens.shadow('shadow-e1'),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.sp4,
              AppSpacing.sp4,
              AppSpacing.sp4,
              AppSpacing.sp3,
            ),
            child: Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: tokens.color('text'),
              ),
            ),
          ),
          // ⚠️ **组标题下的分隔线 = 第一行的顶部分隔线**（由行自己画）→
          //   这里不再单独画一条（否则会多出一条线）。
          if (children.isEmpty)
            Container(height: 1, color: tokens.color('line-2')),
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
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 给行补上「顶部分隔线」（**并入该行热区**；OBS-B4-01）。
  ///
  /// ⚠️ 非 [SettingsRow] 的子节点保持原样（不强行加线）。
  Widget _withTopDivider(Widget child) {
    if (child is SettingsRow) return child.copyWith(topDivider: true);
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

  /// 行标题（15dp）。
  final String title;

  /// 行说明（13dp `--text-sub`；可空）。
  final String? description;

  /// 右侧控件（开关 / 文本钮 / null）。
  final Widget? trailing;

  /// 点击回调（null = 不可点）。
  final VoidCallback? onTap;

  /// 是否是危险行（标题走 `--danger`）。
  final bool danger;

  /// 右侧值文本（14dp `--text-2`；与 chevron 一起出现）。
  final String? valueText;

  /// 行**上方**的 1dp 分隔线（**并入本行热区**；OBS-B4-01）。
  ///
  /// ⚠️ **为什么分隔线要归到「下方那一行」**：分隔线原本是组内的**独立
  ///   widget** → 不属于任何一行的热区 → 「瞄准行上沿」的点击落在分隔线上
  ///   就**无响应**（批 4 走查「行上段点击无响应」的机械成因）。
  ///   现在分隔线画在**本行的热区内部**（行盒顶部 1dp）→
  ///   · 点行上沿（含分隔线）→ 命中**本行**（不误触发上一行）；
  ///   · 命中域**只增不减**；视觉仍是 1dp `--line-2` 全宽细线。
  /// ⚠️ **布局不变**：分隔线从「组的兄弟节点」搬进「行的盒子里」→
  ///   总高与各行内容的 y 位置**逐像素不变**（行盒 +1dp，分隔线占那 1dp）。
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
            height: AppFontScale.body.lineHeight,
            color: titleColor,
          ),
        ),
        if (description != null) ...<Widget>[
          const SizedBox(height: 2),
          Text(
            description!,
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              height: AppFontScale.bodySmall.lineHeight,
              color: tokens.color('text-sub'),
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
                color: tokens.color('text-2'),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right, size: 16, color: tokens.color('text-sub')),
        ],
      );
    }
    final content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sp4,
        vertical: AppSpacing.sp3,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(child: text),
          if (right != null) ...<Widget>[
            const SizedBox(width: AppSpacing.sp3),
            right,
          ],
        ],
      ),
    );
    // ⚠️ **分隔线画在行的热区内部**（行盒顶部 1dp）→ 点它 = 点本行。
    final body = topDivider
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Container(height: 1, color: tokens.color('line-2')),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: content,
              ),
            ],
          )
        : ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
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
    builder: (BuildContext dialogContext) {
      return AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (description != null) ...<Widget>[
                Text(description),
                const SizedBox(height: AppSpacing.sp2),
              ],
              for (final option in options)
                InkWell(
                  onTap: () => Navigator.of(dialogContext).pop(option),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            labelOf(option),
                            style: TextStyle(
                              fontSize: AppFontScale.body.size,
                              color: tokens.color('text'),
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
    builder: (BuildContext dialogContext) {
      return AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (description != null) ...<Widget>[
              Text(description),
              const SizedBox(height: AppSpacing.sp3),
            ],
            if (label != null) ...<Widget>[
              Text(
                label,
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  color: tokens.color('text-sub'),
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
        filled: true,
        fillColor: tokens.color('surface-2'),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sp3,
          vertical: AppSpacing.sp3,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(tokens.radius('r-md')),
          borderSide: BorderSide(color: tokens.color('line-input')),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(tokens.radius('r-md')),
          borderSide: BorderSide(color: tokens.color('line-input')),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(tokens.radius('r-md')),
          borderSide: BorderSide(color: tokens.color('primary-deep')),
        ),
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
/// 【批 10 · S01-1 排版对齐 §2.5】
///   · 对话框：宽 `min(360dp, 屏宽−32dp)`、内边距 16、面底 `--surface` + `--line`；
///   · 标题 **17 / 700 / `--text`**；范围正文 **13 / `--text-sub`**；
///   · **不可逆行**（「此操作不可撤销」一类）走 **`--danger`**——由调用方经
///     [irreversibleLines] 显式标出；**未传时按关键字自动识别**（含「不可撤销」
///     的行）→ 数据中心删除 / 清空对话历史等**不在本包可写范围**的调用点
///     不需改动也拿到同一排版（同一句规格只表达一次）。
///   · 危险执行钮仍为 `--danger` 描边 + `--line-danger`（最小高 50）；
///     取消热区 ≥44。
Future<bool> showStrongConfirm(
  BuildContext context, {
  required String title,
  required List<String> scopeLines,
  required String confirmLabel,
  bool destructive = true,
  Set<int> irreversibleLines = const <int>{},
}) async {
  final tokens = AppTokens.of(Theme.of(context).brightness);
  // 不可逆行 = 调用方显式给的行号；未给 → 按关键字识别（「不可撤销」）。
  final irreversible = irreversibleLines.isNotEmpty
      ? irreversibleLines
      : <int>{
          for (var i = 0; i < scopeLines.length; i++)
            if (scopeLines[i].contains('不可撤销')) i,
        };
  final mediaSize = MediaQuery.sizeOf(context);
  // 宽 min(360dp, 屏宽 − 32dp)：两侧各留 16dp 边距（§2.5）。
  final dialogWidth = mediaSize.width - 32 < 360 ? mediaSize.width - 32 : 360.0;
  final result = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) {
      return AlertDialog(
        backgroundColor: tokens.color('surface'),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(tokens.radius('r-lg')),
          side: BorderSide(color: tokens.color('line')),
        ),
        insetPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sp4,
          vertical: AppSpacing.sp6,
        ),
        constraints: BoxConstraints(
          minWidth: dialogWidth,
          maxWidth: dialogWidth,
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
        title: Text(
          title,
          style: TextStyle(
            // §2.5：标题 **17 / 700 / `--text`**（对话框标题不套衬线栈——
            // 衬线是页面/卡片标题的字体，对话框沿用正文无衬线）。
            fontSize: 17,
            fontWeight: FontWeight.w700,
            height: 1.35,
            color: tokens.color('text'),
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
                  in scopeLines.indexed) ...<Widget>[
                Text(
                  line,
                  style: TextStyle(
                    fontSize: AppFontScale.bodySmall.size,
                    height: AppFontScale.bodySmall.lineHeight,
                    // ⚠️ 不可逆行走 `--danger`（§2.5「区间内 --danger」）；
                    //   其余范围行 `--text-sub`。
                    color: irreversible.contains(index)
                        ? tokens.color('danger')
                        : tokens.color('text-sub'),
                    fontWeight: irreversible.contains(index)
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
                const SizedBox(height: AppSpacing.sp1),
              ],
            ],
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(
          AppSpacing.sp4,
          AppSpacing.sp2,
          AppSpacing.sp4,
          AppSpacing.sp4,
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            style: TextButton.styleFrom(
              foregroundColor: tokens.color('text-sub'),
              minimumSize: const Size(44, 44),
            ),
            child: const Text('取消'),
          ),
          if (destructive)
            OutlinedButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: OutlinedButton.styleFrom(
                foregroundColor: tokens.color('danger'),
                minimumSize: const Size(120, 50),
                side: BorderSide(color: tokens.color('line-danger')),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(tokens.radius('r-pill')),
                ),
              ),
              child: Text(
                confirmLabel,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            )
          else
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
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
  return result ?? false;
}

/// 顶部标题（**衬线 20dp/700**；design-spec §3.2）。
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
        fontSize: AppFontScale.h2.size,
        fontWeight: AppFontScale.h2.weight,
        fontFamily: 'serif',
        fontFamilyFallback: AppFontScale.serifStack,
        color: tokens.color('text'),
      ),
    );
  }
}
