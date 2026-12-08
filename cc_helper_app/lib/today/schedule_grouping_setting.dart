import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../settings/settings_widgets.dart';
import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import 'schedule_preferences.dart';

/// The settings row and selector for the daily schedule grouping.
///
/// Mounted by the settings page only; the schedule page just reads the saved
/// value and never renders this selector.
class ScheduleGroupingSetting extends ConsumerStatefulWidget {
  /// Can be placed directly inside a shared SettingsGroup or another card.
  const ScheduleGroupingSetting({
    super.key,
    this.enabled = true,
    this.topDivider = false,
  });

  /// Parent actions can temporarily disable changes.
  final bool enabled;

  /// Whether this row follows another row in the same card.
  final bool topDivider;

  @override
  ConsumerState<ScheduleGroupingSetting> createState() =>
      _ScheduleGroupingSettingState();
}

class _ScheduleGroupingSettingState
    extends ConsumerState<ScheduleGroupingSetting> {
  bool _saving = false;
  ScheduleGrouping? _failedSelection;

  @override
  Widget build(BuildContext context) {
    final grouping = ref.watch(scheduleGroupingProvider);
    final current = grouping.asData?.value;
    final readFailed = grouping.hasError;
    final canTap = widget.enabled && !_saving && !grouping.isLoading;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SettingsRow(
          key: const ValueKey<String>('schedule-grouping-setting'),
          title: '日常安排分组',
          icon: 'calendar',
          topDivider: widget.topDivider,
          description: readFailed ? '未能读取已保存的分组方式，点击重试' : '日常安排页使用此分组方式',
          valueText: _saving
              ? '正在保存…'
              : grouping.isLoading
              ? '正在读取…'
              : current?.label ?? '读取失败',
          onTap: !canTap
              ? null
              : readFailed
              ? () => ref.read(scheduleGroupingProvider.notifier).retry()
              : () => _choose(current!),
        ),
        if (_failedSelection != null && !_saving && current != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.sp4,
              0,
              AppSpacing.sp4,
              AppSpacing.sp2,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SettingsNoteText(
                  text: '分组未保存，仍使用${current.label}。',
                  danger: true,
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    key: const ValueKey<String>('schedule-grouping-retry-save'),
                    onPressed: widget.enabled
                        ? () => _save(_failedSelection!)
                        : null,
                    child: const Text('重试保存'),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _choose(ScheduleGrouping current) async {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final selected = await showModalBottomSheet<ScheduleGrouping>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: tokens.color('card'),
      barrierColor: tokens.mask('mask'),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: tokens.radius('r-lg')),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85,
          ),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sp4),
              child: Column(
                key: const ValueKey<String>('schedule-grouping-options'),
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sp4,
                      vertical: AppSpacing.sp2,
                    ),
                    child: Text(
                      '日常安排分组',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: AppFontScale.h1.size,
                        fontWeight: AppFontScale.h1.weight,
                        color: tokens.color('text'),
                      ),
                    ),
                  ),
                  for (final option in ScheduleGrouping.values)
                    Semantics(
                      selected: option == current,
                      child: SettingsRow(
                        key: ValueKey<String>(
                          'schedule-grouping-option-${option.name}',
                        ),
                        title: option.label,
                        description: option == ScheduleGrouping.date
                            ? '按日期把待办与到期物品放在一起，先看哪天要处理什么'
                            : '待办、物品和习惯分别成组，先看每类事项',
                        showChevron: false,
                        trailing: option == current
                            ? LineIcon(
                                'check',
                                size: 24,
                                color: tokens.color('blue'),
                              )
                            : null,
                        onTap: () => Navigator.of(sheetContext).pop(option),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sp4,
                    ),
                    child: TextButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      child: const Text('取消'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!mounted || selected == null) return;
    await _save(selected);
  }

  Future<void> _save(ScheduleGrouping grouping) async {
    if (_saving) return;
    setState(() => _saving = true);
    final saved = await ref
        .read(scheduleGroupingProvider.notifier)
        .setGrouping(grouping);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _failedSelection = saved ? null : grouping;
    });
  }
}
