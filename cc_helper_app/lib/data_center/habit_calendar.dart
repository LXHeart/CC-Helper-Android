// ============================================================================
// data_center/habit_calendar.dart —— 习惯历史月历（批 9 · S3）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/batch9-draft/01-analyst-requirements.md §7.4
//         （历史已打卡日有标记；创建日之前不显示为「未打卡」）
//       + docs/design/design-spec.md §4.6（月份标题＋上/下月按钮≥44dp，可浏览
//         创建月至当前月，周一至周日 7 列【画法候选】；按日文本等价）
//       + lib/core_logic/habit/habit.dart（**纯函数现算**，不另算第二套口径）
//
// 【纪律】
//   · 创建日至今的格子可补打卡 / 撤销；创建前与未来日期不可操作；
//   · **中性呈现**：无「失败 / 断签 / 落后」负面词（OV-4 / HABIT-AC-04）；
//     创建前=「创建前，不适用」、未来=「尚未到」，不渲染成缺卡；
//   · 月浏览范围 = 创建月至当前月（不上探未来、不下探创建前）；
//   · **按日文本等价**：读屏 / 展开有逐日「已打卡 / 未打卡」文字（§7.5）；
//     可操作格至少 44dp，保存中有禁用状态和日期语义提示。
// ============================================================================

import 'dart:async' show unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core_logic/habit/habit.dart' as habit_fn;
import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';

/// 习惯历史月历（可选提供日期切换回调）。
class HabitHistoryCalendar extends ConsumerStatefulWidget {
  /// 构造历史月历。
  const HabitHistoryCalendar({
    super.key,
    required this.habitId,
    required this.createdAtLocalDay,
    required this.checkins,
    required this.todayKey,
    this.onToggleDay,
    this.busy = false,
    this.busyDateKey,
  });

  /// 习惯 id。
  final String habitId;

  /// 创建本地日（`YYYY-MM-DD`；浏览下界）。
  final String createdAtLocalDay;

  /// 全部打卡记录（该习惯的过滤在此处做）。
  final List<Map<String, dynamic>> checkins;

  /// 设备本地今天（`YYYY-MM-DD`）。
  final String todayKey;

  /// 点击创建日至今天范围内的可操作日期时调用；布尔值表示点击前是否已打卡。
  final Future<void> Function(String dateKey, bool currentlyChecked)? onToggleDay;

  /// 是否有打卡写入进行中（忙时禁用全部可操作日期格）。
  final bool busy;

  /// 当前正在保存的日期键（用于给该格提供保存中语义）。
  final String? busyDateKey;

  @override
  ConsumerState<HabitHistoryCalendar> createState() =>
      _HabitHistoryCalendarState();
}

class _HabitHistoryCalendarState extends ConsumerState<HabitHistoryCalendar> {
  /// 当前显示的月份（`YYYY-MM`；null = 默认今天所在月）。
  String? _month;

  String get _effectiveMonth {
    if (_month != null) return _month!;
    return widget.todayKey.length >= 7
        ? widget.todayKey.substring(0, 7)
        : '1970-01';
  }

  /// 上一个月（`YYYY-MM` → 上界不出创建月）。
  String? _prevMonth(String month) {
    final floor = widget.createdAtLocalDay.length >= 7
        ? widget.createdAtLocalDay.substring(0, 7)
        : '1970-01';
    final y = int.parse(month.substring(0, 4));
    final m = int.parse(month.substring(5, 7));
    var ny = y;
    var nm = m - 1;
    if (nm < 1) {
      ny -= 1;
      nm = 12;
    }
    final candidate = '$ny-${nm.toString().padLeft(2, '0')}';
    return candidate.compareTo(floor) < 0 ? null : candidate;
  }

  /// 下一个月（上界不出当前月——未来不可浏览成「缺卡」）。
  String? _nextMonth(String month) {
    final ceiling = widget.todayKey.length >= 7
        ? widget.todayKey.substring(0, 7)
        : '1970-01';
    final y = int.parse(month.substring(0, 4));
    final m = int.parse(month.substring(5, 7));
    var ny = y;
    var nm = m + 1;
    if (nm > 12) {
      ny += 1;
      nm = 1;
    }
    final candidate = '$ny-${nm.toString().padLeft(2, '0')}';
    return candidate.compareTo(ceiling) > 0 ? null : candidate;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final month = _effectiveMonth;
    final checkedDays = habit_fn.habitCheckedDaysInMonth(
      <String, dynamic>{'id': widget.habitId},
      widget.checkins,
      month,
    );
    final checkedSet = checkedDays.toSet();
    final prev = _prevMonth(month);
    final next = _nextMonth(month);
    final year = int.parse(month.substring(0, 4));
    final monthNum = int.parse(month.substring(5, 7));
    final firstWeekday = DateTime(year, monthNum, 1).weekday; // 1=周一 … 7=周日
    const dayNames = <String>['一', '二', '三', '四', '五', '六', '日'];
    final todayMonth = widget.todayKey.length >= 7
        ? widget.todayKey.substring(0, 7)
        : '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // dc-habit 镜头：日历段标题为卡外 `.sec-title`（14/600 `sub`）。
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
          child: Text(
            '打卡历史',
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              fontWeight: FontWeight.w600,
              color: tokens.color('sub'),
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.all(AppSpacing.sp3),
          decoration: BoxDecoration(
            color: tokens.color('card'),
            borderRadius: BorderRadius.all(tokens.radius('r-xl')),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  IconButton(
                    onPressed: prev == null
                        ? null
                        : () => setState(() {
                            _month = prev;
                          }),
                    icon: LineIcon(
                      'back',
                      size: 20,
                      color: tokens.color(prev == null ? 'faint' : 'sub'),
                    ),
                    tooltip: '上个月',
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '$year 年 $monthNum 月',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: AppFontScale.body.size,
                        fontWeight: FontWeight.w600,
                        color: tokens.color('text'),
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: next == null
                        ? null
                        : () => setState(() {
                            _month = next;
                          }),
                    icon: LineIcon(
                      'chev',
                      size: 20,
                      color: tokens.color(next == null ? 'faint' : 'sub'),
                    ),
                    tooltip: '下个月',
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sp1),
              // 星期表头（周一至周日 7 列；画法候选）。
              LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final gridWidth = constraints.maxWidth < 7 * 44.0
                      ? 7 * 44.0
                      : constraints.maxWidth;
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: gridWidth,
                      child: Row(
                        children: <Widget>[
                          for (final String name in dayNames)
                            Expanded(
                              child: Text(
                                name,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: AppFontScale.micro.size,
                                  color: tokens.color('sub'),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 2),
              _buildGrid(
                tokens,
                month,
                checkedSet,
                month == todayMonth,
                firstWeekday,
              ),
              const SizedBox(height: AppSpacing.sp2),
              _buildTextEquivalents(tokens, month, checkedSet, firstWeekday),
              const SizedBox(height: AppSpacing.sp1),
              Text(
                '点击创建日至今天的日期可补打卡或撤销，未来日期不可操作。',
                style: TextStyle(
                  fontSize: AppFontScale.micro.size,
                  color: tokens.color('sub'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 月格子（创建日至今天可交互；创建前 / 未来中性弱化）。
  Widget _buildGrid(
    AppTokenSet tokens,
    String month,
    Set<String> checkedSet,
    bool isCurrentMonth,
    int firstWeekday,
  ) {
    final year = int.parse(month.substring(0, 4));
    final monthNum = int.parse(month.substring(5, 7));
    const dim = <int>[31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    final isLeap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
    final daysInMonth = monthNum == 2 ? (isLeap ? 29 : 28) : dim[monthNum - 1];
    final creationDay = widget.createdAtLocalDay;
    final rows = <Widget>[];
    var cells = <Widget>[];
    for (var i = 1; i < firstWeekday; i++) {
      cells.add(const Expanded(child: SizedBox.shrink()));
    }
    for (var day = 1; day <= daysInMonth; day++) {
      final dateKey = '$month-${day.toString().padLeft(2, '0')}';
      final checked = checkedSet.contains(dateKey);
      final cellKey = ValueKey<String>('habit-calendar-$dateKey');
      final isToday = isCurrentMonth && dateKey == widget.todayKey;
      final beforeCreation = dateKey.compareTo(creationDay) < 0;
      final inFuture = dateKey.compareTo(widget.todayKey) > 0;
      final isActionable = !beforeCreation && !inFuture;
      final isSaving = widget.busyDateKey == dateKey;
      final decoration = BoxDecoration(
        color: isToday && checked
            ? tokens.color('blue')
            : checked
            ? tokens.color('blue-bg')
            : null,
        border: isToday && !checked
            ? Border.all(color: tokens.color('blue'), width: 1.8)
            : null,
        borderRadius: BorderRadius.all(tokens.radius('r-xs')),
      );
      final foreground = isToday && checked
          ? tokens.color('chart-text')
          : checked || isToday
          ? tokens.color('blue-d')
          : beforeCreation || inFuture
          ? tokens.color('faint')
          : tokens.color('text-2');
      final cell = Container(
        key: cellKey,
        height: widget.onToggleDay == null || !isActionable ? 36 : 44,
        margin: EdgeInsets.symmetric(
          horizontal: 1,
          vertical: widget.onToggleDay == null || !isActionable ? 1 : 0,
        ),
        alignment: Alignment.center,
        decoration: decoration,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Text(
              beforeCreation ? '·' : day.toString(),
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                fontWeight: checked || isToday ? FontWeight.w700 : null,
                color: foreground,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
            if (isSaving)
              Positioned(
                right: 2,
                top: 2,
                child: SizedBox(
                  width: 10,
                  height: 10,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.5,
                    color: tokens.color('blue-d'),
                  ),
                ),
              ),
          ],
        ),
      );
      final toggle = widget.onToggleDay;
      final child = toggle != null && isActionable
          ? Semantics(
              key: ValueKey<String>('habit-calendar-semantics-$dateKey'),
              label: '$dateKey，${checked ? '已打卡，点击撤销' : '未打卡，点击补打卡'}'
                  '${widget.busy ? '，保存中' : ''}',
              button: true,
              enabled: !widget.busy,
              onTap: widget.busy
                  ? null
                  : () => unawaited(toggle(dateKey, checked)),
              excludeSemantics: true,
              child: InkWell(
                onTap: widget.busy
                    ? null
                    : () => unawaited(toggle(dateKey, checked)),
                borderRadius: BorderRadius.all(tokens.radius('r-xs')),
                child: cell,
              ),
            )
          : Semantics(
              key: ValueKey<String>('habit-calendar-semantics-$dateKey'),
              label: beforeCreation
                  ? '$dateKey，创建前，不适用'
                  : inFuture
                  ? '$dateKey，尚未到'
                  : '$dateKey，${checked ? '已打卡' : '未打卡'}',
              child: cell,
            );
      cells.add(Expanded(child: child));
      if (cells.length == 7) {
        rows.add(Row(children: cells));
        cells = <Widget>[];
      }
    }
    if (cells.isNotEmpty) {
      while (cells.length < 7) {
        cells.add(const Expanded(child: SizedBox.shrink()));
      }
      rows.add(Row(children: cells));
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final gridWidth = constraints.maxWidth < 7 * 44.0
            ? 7 * 44.0
            : constraints.maxWidth;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: gridWidth,
            child: Column(children: rows),
          ),
        );
      },
    );
  }

  /// 按日文本等价（读屏 / 展开可读；§4.6「提供按日文本等价」）。
  Widget _buildTextEquivalents(
    AppTokenSet tokens,
    String month,
    Set<String> checkedSet,
    int firstWeekday,
  ) {
    final year = int.parse(month.substring(0, 4));
    final monthNum = int.parse(month.substring(5, 7));
    const dim = <int>[31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    final isLeap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
    final daysInMonth = monthNum == 2 ? (isLeap ? 29 : 28) : dim[monthNum - 1];
    final creationDay = widget.createdAtLocalDay;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: tokens.color('line')),
      // ⚠️ ExpansionTile 内部的 **ListTile 需要最近的 Material 祖先**：外层
      //   Container 有底色（`--surface`）会把 ListTile 的背景 / 墨水飞溅盖住
      //   （框架 debug 断言，S3 组件测试发现）→ 自带一层透明 Material。
      child: Material(
        type: MaterialType.transparency,
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: AppSpacing.sp1),
          childrenPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sp1,
          ),
          title: Text(
            '查看按日文本',
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              color: tokens.color('text-2'),
            ),
          ),
          iconColor: tokens.color('sub'),
          collapsedIconColor: tokens.color('sub'),
          children: <Widget>[
            for (var day = 1; day <= daysInMonth; day++)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _dayText(
                    '$month-${day.toString().padLeft(2, '0')}',
                    checkedSet,
                    creationDay,
                  ),
                  style: TextStyle(
                    fontSize: AppFontScale.micro.size,
                    color: tokens.color('sub'),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// 单日文本（创建前 / 未来 / 已打卡 / 未打卡；中性，无负面标签）。
  String _dayText(String dateKey, Set<String> checkedSet, String creationDay) {
    if (dateKey.compareTo(creationDay) < 0) return '$dateKey · 创建前，不适用';
    if (dateKey.compareTo(widget.todayKey) > 0) return '$dateKey · 尚未到';
    return '$dateKey · ${checkedSet.contains(dateKey) ? '已打卡' : '未打卡'}';
  }
}
