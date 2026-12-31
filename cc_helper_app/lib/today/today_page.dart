import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../island/island_page.dart';
import '../agent/commands/command_outcome.dart';
import '../agent/commands/schedule_commands.dart' show PlanScheduleEntry;
import '../agent/schedule_rules.dart' show scheduleMinuteOfDay;
import '../settings/settings_widgets.dart' show showStrongConfirm;
import '../agent/commands/scheduled_task_commands.dart'
    show scheduledTaskOnceAwaitingScan;
import '../agent/date_utils.dart';
import '../agent/domain_models.dart' show TodoRecord;
import '../agent/tools/scheduled_task_tools.dart'
    show scheduledTaskNextRunLabel;
import '../core_logic/scheduled_task/next_scheduled_run.dart'
    show NextScheduledRun;
import '../core_logic/scheduled_task/scheduled_task.dart'
    show ScheduledTaskRecord;
import '../data_center/data_center_controller.dart' hide todayIso;
import '../data_center/data_center_models.dart';
import '../data_center/module_detail_page.dart';
import '../data_center/module_form_page.dart';
import '../data_center/dc_writes.dart';
import '../notify/missed_reminders.dart';
import '../notify/notify_prefs.dart' show loadNotifyPrefs;
import '../notify/scheduled_task_engine.dart'
    show kScheduledTaskTimingShort, missedScheduledReminders;
import '../notify/publish_gate.dart' show readTodoReminderSwitch;
import '../settings/settings_controller.dart' show settingsProvider;
import '../settings/settings_store.dart'
    show readDailyRitualSettings, settingsPrefsProvider;
import '../storage/envelope.dart' show ScheduleEvent;
import '../storage/storage_service.dart' show TodoStore;
import '../storage/storage_session.dart' show storageSessionProvider;
import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import '../data_center/data_center_widgets.dart';
import 'daily_plan_page.dart' show DailyPlanPage;
import 'scheduled_task_center_page.dart'
    show
        ScheduledTaskCenterPage,
        scheduledTaskCommandsProvider,
        scheduledTaskListProvider;
import 'today_items.dart';
import 'schedule_preferences.dart';

/// Clock seam for local-day refresh and date-boundary checks.
final scheduleClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// 汇总各自的失败记录，待办开关只控制待办来源，已读不影响任何补发状态。
final FutureProvider<List<MissedReminder>> missedRemindersProvider =
    FutureProvider<List<MissedReminder>>((Ref ref) async {
      // 待办域变了 → 重算（与 todoListProvider 同口径 · D-B7-02）。
      ref.watch(todoRevisionProvider);
      final settings = ref.watch(settingsProvider).value;
      final session = ref.read(storageSessionProvider);
      final scheduled = ref.watch(scheduledTaskListProvider).value;
      final enabled =
          settings?.todoReminderEnabled ?? await readTodoReminderSwitch();
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final items = missedScheduledReminders(
        scheduled?.tasks ?? const [],
        nowMs,
      );
      if (enabled) {
        try {
          final read = await session.service.todoStore.loadState();
          if (!TodoStore.isReadError(read.state)) {
            items.addAll(missedTodoReminders(read.tasks, nowMs));
          }
        } on Object {
          // 待办不可读时仍可查看定时任务。
        }
      }
      final prefs = await loadNotifyPrefs();
      final acks = await prefs.loadMissedAcks();
      items.removeWhere((item) => acks.contains(item.ackKey));
      items.sort((a, b) => b.missedAtEpochMs.compareTo(a.missedAtEpochMs));
      return items;
    });

/// Local, source-linked daily schedule with two saved grouping choices.
///
/// 视觉依据：docs/design/redesign-2026-12-06/proposal-c.md §2 C2 / C4 / C5
/// 与原型镜头 today（preview-c/index.html:75-85，shots-chat.js:145-165）——
/// 每段一张无描边卡片（card / r-xl 22）、行间分隔线左缩进 54、
/// 行图标 todo/box/flame 线性，列表结束保留底部留白。
class TodayPage extends StatelessWidget {
  /// Creates the today page without making any model request.
  const TodayPage({
    super.key,
    this.initialRange = ScheduleRange.today,
    this.groupingOverride,
  });

  /// Widget navigation opens the same range shown on the desktop.
  final ScheduleRange initialRange;

  /// Instance-specific grouping is local to this visit, never a saved app edit.
  final ScheduleGrouping? groupingOverride;

  @override
  Widget build(BuildContext context) {
    // 撤销依赖当前页面的状态，离开后不能把操作带到下一个页面。
    return ScaffoldMessenger(
      child: _TodayContent(
        initialRange: initialRange,
        groupingOverride: groupingOverride,
      ),
    );
  }
}

class _TodayContent extends ConsumerStatefulWidget {
  const _TodayContent({
    required this.initialRange,
    required this.groupingOverride,
  });

  final ScheduleRange initialRange;
  final ScheduleGrouping? groupingOverride;

  @override
  ConsumerState<_TodayContent> createState() => _TodayPageState();
}

class _TodayPageState extends ConsumerState<_TodayContent>
    with WidgetsBindingObserver {
  late String _dateKey;
  Timer? _midnight;
  bool _refreshing = false;
  bool _acting = false;
  String? _habitActionId;
  late ScheduleRange _range;

  /// 正在确认已读的未送达提醒（ack 键集合；防重复点按）。
  final Set<String> _ackingMissed = <String>{};

  /// 正在「全部标记已读」（防重复点按）。
  bool _ackingAllMissed = false;

  /// 已点「保留原样」的冲突对（本次访问内有效）。
  ///
  /// ⚠️ 只关**提示卡**；时间轴上的冲突标注照常显示（验收 §6 第 5 条）。
  final Set<String> _dismissedConflicts = <String>{};

  /// 正在提交备选时段的块键（防重复点按；null = 空闲）。
  String? _movingBlockKey;

  /// 时间轴是纯读投影；同一组 provider 快照因提示卡 setState 重建时直接复用。
  TodayTimeline? _cachedTimeline;
  List<TodoRecord>? _cachedTimelineTodos;
  List<ScheduleEvent>? _cachedTimelineEvents;
  String? _cachedTimelineDateKey;
  int? _cachedTimelineBuffer;

  @override
  void initState() {
    super.initState();
    _range = widget.initialRange;
    _dateKey = todayIso(ref.read(scheduleClockProvider)());
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnight();
    // A notification may have changed the disk while this page was closed.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_refresh());
    });
  }

  void _scheduleMidnight() {
    _midnight?.cancel();
    final now = ref.read(scheduleClockProvider)();
    _midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      () {
        if (mounted) unawaited(_refresh());
      },
    );
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      // The session deliberately caches read failures. Retry must use its
      // guarded disk reload before invalidating projections, just like DC.
      await ref.read(storageSessionProvider).reloadFromDisk();
      if (!mounted) return;
      setState(() => _dateKey = todayIso(ref.read(scheduleClockProvider)()));
      ref.invalidate(todoListProvider);
      ref.invalidate(expiryListProvider);
      ref.invalidate(habitsListProvider);
      ref.invalidate(missedRemindersProvider);
      ref.invalidate(scheduleListProvider);
      ref.invalidate(sleepListProvider);
      ref.invalidate(scheduledTaskListProvider);
    } finally {
      _refreshing = false;
      if (mounted) _scheduleMidnight();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refresh());
  }

  @override
  void dispose() {
    _midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final todos = _ScheduleSource.from(
      ref.watch(todoListProvider),
      (data) => scheduleTodos(data, _dateKey, _range),
      '待办读取失败',
    );
    final expiry = _range == ScheduleRange.undated
        ? const _ScheduleSource()
        : _ScheduleSource.from(
            ref.watch(expiryListProvider),
            (data) =>
                scheduleExpiry(data.records, _dateKey, data.threshold, _range),
            '物品读取失败',
          );
    final habits = _range != ScheduleRange.today
        ? const _ScheduleSource()
        : _ScheduleSource.from(
            ref.watch(habitsListProvider),
            (data) => scheduleTodayHabits(data.habits, data.checkins, _dateKey),
            '习惯读取失败',
          );
    // ⚠️ 日程没有「未定日期」形态：undated 范围恒为空源（不读库、不报错）。
    final schedule = _range == ScheduleRange.undated
        ? const _ScheduleSource()
        : _ScheduleSource.from(
            ref.watch(scheduleListProvider),
            (data) => scheduleEvents(data, _dateKey, _range),
            '日程读取失败',
          );
    final sleep = _range != ScheduleRange.today
        ? const _ScheduleSource()
        : _ScheduleSource.from(
            ref.watch(sleepListProvider),
            (data) => todaySleep(data.entries, _dateKey),
            '睡眠读取失败',
          );
    final savedGrouping = ref.watch(scheduleGroupingProvider).value;
    final grouping =
        widget.groupingOverride ?? savedGrouping ?? ScheduleGrouping.module;
    // 批 P0-3 · 提醒必达：未送达提醒置顶补推（读失败 → 空列表，不展示）。
    final missedItems =
        ref.watch(missedRemindersProvider).value ?? const <MissedReminder>[];
    // PA-2A · 每日规划仪式的入口展示开关（设计 §3.1：开关只控推送与入口，
    // 不删当日草稿；与步骤 7 读 / 写同一枚轻偏好键；未设置 / 未就绪 = 默认开）。
    final ritualEnabled = readDailyRitualSettings(
      ref.watch(settingsPrefsProvider).value,
    ).enabled;
    // PA-1A：今天的读侧时间轴与冲突提示（只在「今天」范围出现）。
    final timelineSection = _range == ScheduleRange.today
        ? _timelineSection(tokens)
        : const SizedBox.shrink();
    // PA-2B · 定时任务入口行（下一个即将执行的生效中任务；没有就不渲染）。
    final scheduledTaskEntry = _scheduledTaskEntry(tokens);
    // E1 · 今日空态口径：五个来源都读成功（不在读、无失败）且都没有事项。
    final allSourcesEmpty =
        <_ScheduleSource>[todos, schedule, expiry, habits, sleep].every(
          (_ScheduleSource s) =>
              !s.loading && s.error == null && s.items.isEmpty,
        );
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        centerTitle: false,
        title: const Text('日常安排'),
        actions: <Widget>[
          Semantics(
            label: '刷新日常安排',
            button: true,
            onTap: _refresh,
            excludeSemantics: true,
            child: IconButton(
              icon: LineIcon('refresh', size: 18, color: tokens.color('sub')),
              tooltip: '刷新日常安排',
              onPressed: _refresh,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          key: const Key('schedule-list'),
          padding: const EdgeInsets.only(top: 4, bottom: 24),
          children: <Widget>[
            // 批 P0-3 · 提醒必达：未送达提醒置顶（打开应用即见）。
            if (missedItems.isNotEmpty) _missedSection(missedItems),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sp4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final range in ScheduleRange.values)
                        DataCenterChip(
                          key: ValueKey<String>('schedule-range-${range.name}'),
                          label: range.label,
                          selected: _range == range,
                          onTap: () => setState(() => _range = range),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _rangeLabel,
                    style: TextStyle(fontSize: 12, color: tokens.color('sub')),
                  ),
                ],
              ),
            ),
            // E1：五个来源都读成功且都没有事项 → 只显示一张空态卡
            // （任一来源失败或仍在读时，由该 section 的失败行 / 加载行说明）。
            if (allSourcesEmpty)
              if (_range == ScheduleRange.today)
                _emptyCard(tokens)
              else
                const Center(child: Text('当前范围暂无安排'))
            else ...<Widget>[
              // PA-1A：时间轴排布与冲突提示（新增分支；不改下面五个常驻
              // section 与未送达置顶区的既有结构）。

              if (grouping == ScheduleGrouping.module) ...<Widget>[
                if (todos.visible)
                  _section(
                    switch (_range) {
                      ScheduleRange.today => '到期与逾期待办',
                      ScheduleRange.next7Days => '待办',
                      ScheduleRange.undated => '未定日期的待办',
                    },
                    _sourceRows(todos, switch (_range) {
                      ScheduleRange.today => '今天没有到期或逾期的待办',
                      ScheduleRange.next7Days => '未来7天没有到期待办',
                      ScheduleRange.undated => '没有未定日期的待办',
                    }),
                    sectionId: 'todos',
                    trailing: _countText(tokens, todos, '项', 'todos'),
                  ),
                if (_range != ScheduleRange.undated && schedule.visible)
                  _section(
                    switch (_range) {
                      ScheduleRange.today => '今天的日程',
                      ScheduleRange.next7Days => '日程',
                      ScheduleRange.undated => '日程',
                    },
                    _sourceRows(schedule, switch (_range) {
                      ScheduleRange.today => '今天没有日程',
                      ScheduleRange.next7Days => '未来7天没有日程',
                      ScheduleRange.undated => '没有日程',
                    }),
                    sectionId: 'schedule',
                    trailing: _countText(tokens, schedule, '项', 'schedule'),
                  ),
                if (_range != ScheduleRange.undated && expiry.visible)
                  _section(
                    '物品到期',
                    _sourceRows(
                      expiry,
                      _range == ScheduleRange.today
                          ? '没有临期或过期的物品'
                          : '未来7天没有到期物品',
                    ),
                    sectionId: 'expiry',
                    trailing: _countText(tokens, expiry, '件', 'expiry'),
                  ),
              ] else
                ..._dateSections(todos, expiry, schedule),
              if (_range == ScheduleRange.today && habits.visible)
                _section(
                  '今天的习惯',
                  _sourceRows(habits, '今天没有习惯'),
                  sectionId: 'habits',
                  trailing: _countText(tokens, habits, '项', 'habits'),
                )
              else if (_range != ScheduleRange.today)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sp4,
                    vertical: 12,
                  ),
                  child: TextButton(
                    onPressed: () =>
                        setState(() => _range = ScheduleRange.today),
                    child: const Text('查看今天的习惯'),
                  ),
                ),
              if (_range == ScheduleRange.today && sleep.visible)
                _section(
                  '昨晚睡眠',
                  _sourceRows(sleep, '昨晚还没有睡眠记录'),
                  sectionId: 'sleep',
                ),
            ],
            // 原型 today / today-empty 的两个新增入口（只在「今天」范围出现：
            // 未来七天与未定日期不猜新记录的归属日）。
            if (_range == ScheduleRange.today) _addRow(tokens),
            if (!allSourcesEmpty) timelineSection,
            if (ritualEnabled) _dailyPlanEntry(tokens),
            ?scheduledTaskEntry,
          ],
        ),
      ),
    );
  }

  String get _rangeLabel => switch (_range) {
    ScheduleRange.today => _dateKey,
    ScheduleRange.next7Days =>
      '${formatIsoDate(addDays(parseIsoDate(_dateKey)!, 1))} — ${formatIsoDate(addDays(parseIsoDate(_dateKey)!, 7))}',
    ScheduleRange.undated => '未定日期',
  };

  Widget _sourceRows(_ScheduleSource source, String empty) {
    if (source.loading) return _loading();
    if (source.error != null) return _error(source.error!);
    return _rows(source.items, null, empty);
  }

  /// 小节计数（读成功且有条目才显示；空态与失败由内容行自己说明）。
  Widget? _countText(
    AppTokenSet tokens,
    _ScheduleSource source,
    String unit,
    String id,
  ) {
    if (source.loading || source.error != null || source.items.isEmpty) {
      return null;
    }
    return Text(
      '${source.items.length} $unit',
      key: ValueKey<String>('today-count-$id'),
      style: TextStyle(
        fontSize: AppFontScale.micro.size,
        color: tokens.color('sub'),
      ),
    );
  }

  /// 今日空态卡（只在五个来源都读成功且都没有事项时出现）。
  Widget _emptyCard(AppTokenSet tokens) => Padding(
    padding: const EdgeInsets.fromLTRB(AppSpacing.sp4, 8, AppSpacing.sp4, 14),
    child: Container(
      key: const ValueKey<String>('today-empty'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sp4,
        vertical: AppSpacing.sp5,
      ),
      decoration: BoxDecoration(
        color: tokens.color('card'),
        borderRadius: BorderRadius.all(tokens.radius('r-xl')),
      ),
      child: Text(
        '今天暂无安排',
        style: TextStyle(
          fontSize: AppFontScale.bodySmall.size,
          fontWeight: FontWeight.w600,
          color: tokens.color('text'),
        ),
      ),
    ),
  );

  /// 底部两个新增入口（原型 today / today-empty 的按钮对）。
  Widget _addRow(AppTokenSet tokens) => Padding(
    padding: const EdgeInsets.fromLTRB(AppSpacing.sp4, 0, AppSpacing.sp4, 8),
    child: Row(
      children: <Widget>[
        Expanded(
          child: FilledButton(
            key: const ValueKey<String>('today-add-todo'),
            onPressed: () => _openAdd(DataCenterModule.todo),
            style: FilledButton.styleFrom(minimumSize: const Size(44, 44)),
            child: const Text('新增待办'),
          ),
        ),
        const SizedBox(width: AppSpacing.sp2),
        Expanded(
          child: FilledButton.tonal(
            key: const ValueKey<String>('today-add-schedule'),
            onPressed: () => _openAdd(DataCenterModule.schedule),
            style: FilledButton.styleFrom(
              minimumSize: const Size(44, 44),
              backgroundColor: tokens.color('block'),
              foregroundColor: tokens.color('text'),
            ),
            child: const Text('新增日程'),
          ),
        ),
      ],
    ),
  );

  /// 打开新增表单；返回后刷新（新记录要立刻出现在今天页）。
  Future<void> _openAdd(DataCenterModule module) async {
    await Navigator.of(context).push<void>(
      IslandRoute<void>(builder: (_) => ModuleFormPage(module: module)),
    );
    if (mounted) await _refresh();
  }

  List<Widget> _dateSections(
    _ScheduleSource todos,
    _ScheduleSource expiry,
    _ScheduleSource schedule,
  ) {
    final groups = groupScheduleByDate(<TodayItem>[
      ...todos.items,
      ...expiry.items,
      ...schedule.items,
    ]);
    return <Widget>[
      if (todos.loading) _section('待办', _loading()),
      if (todos.error != null) _section('待办', _error(todos.error!)),
      if (expiry.loading) _section('物品', _loading()),
      if (expiry.error != null) _section('物品', _error(expiry.error!)),
      if (schedule.loading) _section('日程', _loading()),
      if (schedule.error != null) _section('日程', _error(schedule.error!)),
      for (final group in groups)
        _section(
          '${_dateLabel(group.date)} · ${group.items.length} 项',
          _rows(group.items, null, ''),
        ),
    ];
  }

  String _dateLabel(String? date) {
    if (date == null) return '未定日期';
    if (date == _dateKey) return '今天 · $date';
    final parsed = parseIsoDate(date)!;
    const weekdays = <String>['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    return '$date · ${weekdays[parsed.weekday - 1]}';
  }

  // ==========================================================================
  // PA-1A · 今日时间轴与冲突提示（设计第三章 §3.3 :453-:462）
  // --------------------------------------------------------------------------
  // 【纪律】
  //   · 只读投影 + 建议：时间轴 / 冲突 / 备选全部来自 `buildTodayTimeline` /
  //     `todayAlternativeSlots`（纯函数、无副作用）；不自动移动、不自动重排
  //     任何项——用户点备选才经命令层改**这一项**（设计 §4 / §5）；
  //   · 「保留原样」只关提示卡；时间轴上的冲突标注保留（验收 §6 第 5 条）；
  //   · 只陈述中性事实（时段、重叠分钟数），不写评价语（设计 §4）；
  //   · 任一来源读失败 / 尚未读出 → 不出时间轴：不拿不完整的数据算冲突，也不
  //     把「读取失败」伪装成「没有冲突」（失败本身由各 section 的失败行承担）。
  // ==========================================================================

  /// 今天的时间轴：块 + 未排入区 + 备选时段卡。
  ///
  /// 没有已排入的块、也没有冲突时返回零尺寸占位（不出空标题占版面；未排入
  /// 项随块一起出现，没有时间轴时不单列）。
  Widget _timelineSection(AppTokenSet tokens) {
    final todoRead = ref.watch(todoListProvider).value;
    final scheduleRead = ref.watch(scheduleListProvider).value;
    if (todoRead == null || scheduleRead == null) {
      return const SizedBox.shrink();
    }
    if (todoRead.failed || scheduleRead.failed) {
      return const SizedBox.shrink();
    }
    final todos = todoRead.value ?? const <TodoRecord>[];
    final events = scheduleRead.value ?? const <ScheduleEvent>[];
    final bufferMinutes =
        ref.watch(settingsProvider).value?.todayConflictBufferMinutes ?? 0;
    final sameSnapshot =
        identical(_cachedTimelineTodos, todos) &&
        identical(_cachedTimelineEvents, events) &&
        _cachedTimelineDateKey == _dateKey &&
        _cachedTimelineBuffer == bufferMinutes;
    final timeline = sameSnapshot && _cachedTimeline != null
        ? _cachedTimeline!
        : buildTodayTimeline(
            dateKey: _dateKey,
            events: events,
            todos: todos,
            bufferMinutes: bufferMinutes,
          );
    if (!sameSnapshot) {
      _cachedTimelineTodos = todos;
      _cachedTimelineEvents = events;
      _cachedTimelineDateKey = _dateKey;
      _cachedTimelineBuffer = bufferMinutes;
      _cachedTimeline = timeline;
    }
    if (timeline.blocks.isEmpty && timeline.conflicts.isEmpty) {
      return const SizedBox.shrink();
    }
    final todoById = <String, TodoRecord>{
      for (final todo in todos) todo.id: todo,
    };
    final eventById = <String, ScheduleEvent>{
      for (final event in events) event.id: event,
    };
    final conflictCards = <Widget>[];
    for (final conflict in timeline.conflicts) {
      if (_dismissedConflicts.contains(_conflictKey(conflict))) continue;
      final card = _conflictCard(
        conflict,
        timeline,
        todoById,
        eventById,
        tokens,
      );
      if (card != null) conflictCards.add(card);
    }
    return _section(
      '今天的时间轴',
      Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.sp4,
          0,
          AppSpacing.sp4,
          14,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (timeline.blocks.isNotEmpty)
              _timelineCard(tokens, <Widget>[
                for (final block in timeline.blocks)
                  _timelineRow(block, [
                    if (_planTodo(block, todoById, eventById) case final todo?)
                      '${block.module == DataCenterModule.todo ? '预估处理时段' : '处理计划'} ${_timeRangeLabel(block)} · 截止 ${todo.dueDate ?? '未定'} ${todo.dueTime ?? ''}',
                    ..._conflictNotes(timeline, block),
                  ], tokens),
              ]),
            if (timeline.unplaced.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                '未排入时间轴',
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  fontWeight: FontWeight.w600,
                  color: tokens.color('sub'),
                ),
              ),
              const SizedBox(height: AppSpacing.sp2),
              _timelineCard(tokens, <Widget>[
                for (final item in timeline.unplaced)
                  _unplacedRow(item, tokens),
              ]),
            ],
            ...conflictCards,
          ],
        ),
      ),
    );
  }

  /// 时间轴 / 未排入区共用的无描边卡片（与 `_rows` 同版心、同圆角）。
  Widget _timelineCard(AppTokenSet tokens, List<Widget> rows) => Material(
    color: tokens.color('card'),
    borderRadius: BorderRadius.all(tokens.radius('r-xl')),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final (index, row) in rows.indexed) ...<Widget>[
            if (index > 0) _divider(tokens),
            row,
          ],
        ],
      ),
    ),
  );

  /// 时间轴一行：`HH:mm–HH:mm · 标题`，有冲突时下方逐条标注。
  Widget _timelineRow(
    TodayTimeBlock block,
    List<String> notes,
    AppTokenSet tokens,
  ) {
    return Container(
      key: ValueKey<String>('today-timeline-${_blockKey(block)}'),
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sp4,
        vertical: 10,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            '${_timeRangeLabel(block)} · ${block.title}',
            style: TextStyle(
              fontSize: AppFontScale.rowTitle.size,
              fontWeight: AppFontScale.rowTitle.weight,
              height: AppFontScale.rowTitle.lineHeight,
              color: tokens.color('text'),
            ),
          ),
          for (final note in notes) ...<Widget>[
            const SizedBox(height: 2),
            Text(
              note,
              style: TextStyle(
                fontSize: AppFontScale.micro.size,
                height: 1.45,
                color: tokens.color('sub'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 未排入时间轴一行：如实写原因（全天 / 没有截止时刻 / 没有预估时长）。
  Widget _unplacedRow(TodayUnplacedItem item, AppTokenSet tokens) {
    return Container(
      key: ValueKey<String>('today-unplaced-${item.module.name}-${item.id}'),
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sp4,
        vertical: 10,
      ),
      child: Text(
        '${item.title} · ${item.reason.label}',
        style: TextStyle(
          fontSize: AppFontScale.micro.size,
          height: 1.45,
          color: tokens.color('sub'),
        ),
      ),
    );
  }

  /// 某个块的全部冲突标注（一个块可能同时与多项冲突）。
  List<String> _conflictNotes(TodayTimeline timeline, TodayTimeBlock block) {
    final notes = <String>[];
    for (final conflict in timeline.conflicts) {
      final TodayTimeBlock other;
      if (_sameBlock(conflict.a, block)) {
        other = conflict.b;
      } else if (_sameBlock(conflict.b, block)) {
        other = conflict.a;
      } else {
        continue;
      }
      notes.add(_conflictNote(other, conflict, timeline.bufferMinutes));
    }
    return notes;
  }

  /// 冲突标注：只陈述事实（重叠分钟数；缓冲触发时写明间隔与缓冲值）。
  String _conflictNote(
    TodayTimeBlock other,
    TodayBlockConflict conflict,
    int bufferMinutes,
  ) {
    if (conflict.overlapMinutes > 0) {
      return '与「${other.title}」冲突（重叠 ${conflict.overlapMinutes} 分钟）';
    }
    return '与「${other.title}」冲突（间隔 ${conflict.gapMinutes} 分钟，'
        '缓冲 $bufferMinutes 分钟）';
  }

  TodoRecord? _planTodo(
    TodayTimeBlock block,
    Map<String, TodoRecord> todos,
    Map<String, ScheduleEvent> events,
  ) {
    if (block.module == DataCenterModule.todo) return todos[block.id];
    final event = events[block.id];
    return event?.source == 'plan' ? todos[event?.linkedTodoId] : null;
  }

  /// 备选时段卡：待办只调处理计划，重复日程提交前确认整组范围。
  ///
  /// 目标的备选空档排除目标自身、时长取该项自己的时长（倒推块被 00:00
  /// 裁剪过时也按原时长找），缓冲沿用时间轴口径（B3 默认 0 分钟）。
  Widget? _conflictCard(
    TodayBlockConflict conflict,
    TodayTimeline timeline,
    Map<String, TodoRecord> todoById,
    Map<String, ScheduleEvent> eventById,
    AppTokenSet tokens,
  ) {
    final target = _movableTarget(conflict, todoById, eventById);
    if (target == null) return null;
    final todo = _planTodo(target.block, todoById, eventById);
    final due = todo?.dueDate == _dateKey
        ? scheduleMinuteOfDay(todo?.dueTime)
        : null;
    final windowEnd = due != null && due < kTodayWindowEndMinute
        ? due
        : kTodayWindowEndMinute;
    final slots = todayAlternativeSlots(
      target.block,
      timeline.blocks,
      durationMinutes: target.durationMinutes,
      windowEndMinute: windowEnd,
      bufferMinutes: timeline.bufferMinutes,
    );
    final pending = _movingBlockKey != null;
    return Container(
      key: ValueKey<String>('today-conflict-card-${_conflictKey(conflict)}'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(AppSpacing.sp4, 12, AppSpacing.sp4, 4),
      decoration: BoxDecoration(
        color: tokens.color('card'),
        borderRadius: BorderRadius.all(tokens.radius('r-xl')),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            todo == null
                ? '把「${target.block.title}」挪到：'
                : '调整「${target.block.title}」的处理计划，截止和待办提醒不变',
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              fontWeight: FontWeight.w600,
              color: tokens.color('text'),
            ),
          ),
          const SizedBox(height: AppSpacing.sp2),
          if (slots.isEmpty)
            Text(
              windowEnd <= kTodayWindowStartMinute
                  ? '截止时刻不晚于 ${_minuteLabel(kTodayWindowStartMinute)}，没有可用空档。'
                  : '今天 ${_minuteLabel(kTodayWindowStartMinute)}–'
                        '${_minuteLabel(windowEnd)} 没有 '
                        '${target.durationMinutes} 分钟以上的空档。',
              style: TextStyle(
                fontSize: AppFontScale.micro.size,
                height: 1.45,
                color: tokens.color('sub'),
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final slot in slots)
                  TextButton(
                    key: ValueKey<String>(
                      'today-alt-${_blockKey(target.block)}-'
                      '${slot.startMinute}',
                    ),
                    onPressed: pending
                        ? null
                        : () => _acceptAlternative(target, slot),
                    child: Text(_slotLabel(slot, target.durationMinutes)),
                  ),
              ],
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              key: ValueKey<String>('today-alt-keep-${_conflictKey(conflict)}'),
              onPressed: () => setState(
                () => _dismissedConflicts.add(_conflictKey(conflict)),
              ),
              child: const Text('保留原样'),
            ),
          ),
        ],
      ),
    );
  }

  /// 冲突对里可一键改期的目标：优先**后开始**的一项（a 不晚于 b 开始）。
  ///
  /// 跨天日程、没有可算时长的项不作目标（见 [_blockDuration]）；两项都
  /// 不可动时不给卡，只在时间轴上标注冲突。
  ({TodayTimeBlock block, int durationMinutes, ScheduleEvent? event})?
  _movableTarget(
    TodayBlockConflict conflict,
    Map<String, TodoRecord> todoById,
    Map<String, ScheduleEvent> eventById,
  ) {
    for (final block in <TodayTimeBlock>[conflict.b, conflict.a]) {
      final duration = _blockDuration(block, todoById, eventById);
      if (duration == null || duration <= 0) continue;
      return (
        block: block,
        durationMinutes: duration,
        event: block.module == DataCenterModule.schedule
            ? eventById[block.id]
            : null,
      );
    }
    return null;
  }

  /// 目标项**自己的时长**（分钟）；不可在此改期 → null。
  ///
  /// · 待办：`estimatedMinutes`（倒推块被 00:00 裁剪过时仍按原时长找空档）；
  /// · 日程：有结束时刻 → 块几何时长；只有开始时刻 → `estimatedMinutes`；
  /// · 跨天日程（含预估时长跨午夜）→ null：块只是当日残段，改开始时刻会
  ///   连带改动另一天的部分，这里不替用户做这个决定（点开详情改）。
  int? _blockDuration(
    TodayTimeBlock block,
    Map<String, TodoRecord> todoById,
    Map<String, ScheduleEvent> eventById,
  ) {
    if (block.module == DataCenterModule.todo) {
      return todoById[block.id]?.estimatedMinutes;
    }
    if (block.module != DataCenterModule.schedule) return null;
    final event = eventById[block.id];
    if (event == null) return null;
    final endDate = event.endDate?.trim() ?? '';
    if (endDate.isNotEmpty && endDate != event.startDate) return null;
    final endTime = event.endTime?.trim() ?? '';
    // 重复日程跨午夜时，时间轴上只是一段，不能用它覆盖整组时长。
    if (endTime.isNotEmpty) {
      if (endTime.compareTo(event.startTime ?? '') < 0) return null;
      return block.durationMinutes;
    }
    // 预估时长也可能跨午夜。只有当天时间块与整场起点、时长都一致才可移动。
    if (block.startMinute != scheduleMinuteOfDay(event.startTime) ||
        block.durationMinutes != event.estimatedMinutes) {
      return null;
    }
    return block.durationMinutes;
  }

  /// 已有计划只改关联日程。首次安排时复用每日规划的关联关系，不写待办。
  Future<void> _acceptAlternative(
    ({TodayTimeBlock block, int durationMinutes, ScheduleEvent? event}) target,
    TodayFreeSlot slot,
  ) async {
    if (_movingBlockKey != null) return;
    final block = target.block;
    final startMinute = slot.startMinute;
    final endMinute = startMinute + target.durationMinutes;
    // 备选只在当日窗口内（不跨天推荐）：终点撑到 24:00 的不写入。
    if (startMinute < 0 || endMinute > 1440) return;
    final startTime = _hhmm(startMinute);
    final endTime = _hhmm(endMinute);
    if (startTime == null) return;
    final event = target.event;
    final hasEndTime =
        event != null && (event.endTime?.trim() ?? '').isNotEmpty;
    if (hasEndTime && endTime == null) return;
    if (event == null && endTime == null) return;
    setState(() => _movingBlockKey = _blockKey(block));
    try {
      final CommandOutcome outcome;
      if (event != null) {
        final repeat = event.repeat?.trim() ?? '';
        final recurring = repeat.isNotEmpty && repeat != 'none';
        if (recurring) {
          final confirmed = await showStrongConfirm(
            context,
            title: '调整整组重复日程？',
            scopeLines: [
              '暂不支持只改本场。确认后，「${event.title}」从 ${event.startDate} 起的所有场次都将改为 ${_slotLabel(slot, target.durationMinutes)}，包括过去的场次。',
              '只检查了今天的空档。之后按开始时间设置的提醒也会随之调整。',
            ],
            confirmLabel: '确认调整整组',
            destructive: false,
          );
          if (!mounted || !confirmed) return;
        }
        final canFillEndDate =
            hasEndTime && !recurring && (event.endDate?.trim() ?? '').isEmpty;
        final endDate = canFillEndDate ? event.startDate : null;
        outcome = await ref
            .read(scheduleCommandsProvider)
            .update(
              event.id,
              expectedEvent: event,
              startTime: startTime,
              endTime: hasEndTime ? endTime : null,
              endDate: endDate,
            );
      } else {
        final clock = ref.read(scheduleClockProvider);
        outcome = await ref
            .read(scheduleCommandsProvider)
            .addPlanBatch(
              dateKey: _dateKey,
              today: () => todayIso(clock()),
              todos: ref.read(todoCommandsProvider).store,
              fromTimeline: true,
              windowStart: kTodayWindowStartMinute,
              windowEnd: kTodayWindowEndMinute,
              entries: [
                PlanScheduleEntry(
                  todoId: block.id,
                  title: block.title,
                  start: startMinute,
                  end: endMinute,
                ),
              ],
            );
      }
      if (!mounted) return;
      if (!outcome.ok) {
        _snack(switch (outcome.reason) {
          'plan_conflict' ||
          'plan_expired' ||
          'ritual_item_changed' => '日期、待办或日程已变化，请刷新后重新选择空档。',
          _ => scheduleReasonText(outcome.reason),
        });
        ref.invalidate(scheduleListProvider);
        ref.invalidate(todoListProvider);
        return;
      }
      _snack(
        '已把「${block.title}」改到 ${_minuteLabel(startMinute)}–'
        '${_minuteLabel(endMinute)}。',
      );
      ref.invalidate(scheduleListProvider);
      ref.invalidate(todoListProvider);
    } on Object {
      if (mounted) {
        _snack('改期未完成，请重试。');
        ref.invalidate(scheduleListProvider);
        ref.invalidate(todoListProvider);
      }
    } finally {
      if (mounted) setState(() => _movingBlockKey = null);
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _blockKey(TodayTimeBlock block) => '${block.module.name}-${block.id}';

  String _conflictKey(TodayBlockConflict conflict) =>
      '${_blockKey(conflict.a)}|${_blockKey(conflict.b)}';

  bool _sameBlock(TodayTimeBlock a, TodayTimeBlock b) =>
      a.module == b.module && a.id == b.id;

  /// 展示用时段（1440 记为当日 24:00）。
  String _timeRangeLabel(TodayTimeBlock block) {
    if (block.isEmpty) return _minuteLabel(block.startMinute);
    return '${_minuteLabel(block.startMinute)}–'
        '${_minuteLabel(block.endMinute)}';
  }

  /// 备选按钮文案：从空档起点开始、按该项时长算终点。
  String _slotLabel(TodayFreeSlot slot, int durationMinutes) {
    final end = slot.startMinute + durationMinutes;
    return '${_minuteLabel(slot.startMinute)}–'
        '${_minuteLabel(end > 1440 ? 1440 : end)}';
  }

  /// 分钟数 → 展示用 `HH:mm`（1440 = 当日 24:00）。
  String _minuteLabel(int minute) {
    final hour = (minute ~/ 60).toString().padLeft(2, '0');
    final rest = (minute % 60).toString().padLeft(2, '0');
    return '$hour:$rest';
  }

  /// 分钟数 → 写入用 `HH:mm`；≥ 24:00 不合法（命令层只认 00:00–23:59）。
  String? _hhmm(int minute) =>
      minute >= 0 && minute < 1440 ? _minuteLabel(minute) : null;

  Future<void> _openItem(TodayItem item) async {
    await Navigator.of(context).push<void>(
      IslandRoute<void>(
        builder: (_) => ModuleDetailPage(module: item.module, id: item.id),
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _toggleHabit(TodayItem item) async {
    if (_habitActionId != null) return;
    setState(() => _habitActionId = item.id);
    try {
      final commands = ref.read(habitsCommandsProvider);
      final result = item.checked
          ? await commands.uncheckToday(item.id, expectedDay: _dateKey)
          : await commands.checkIn(item.id, expectedDay: _dateKey);
      if (!mounted) return;
      ref.invalidate(habitsListProvider);
      await ref.read(habitsListProvider.future);
      if (!mounted) return;
      if (!result.ok) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(habitsReasonText(result.reason))),
        );
      }
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('习惯操作未完成，请重试。')));
        ref.invalidate(habitsListProvider);
      }
    } finally {
      if (mounted) setState(() => _habitActionId = null);
    }
  }

  /// 日程行内转待办（P1-1 互链；同一场只建一次，成功后可跳去看新待办）。
  Future<void> _toTodo(TodayItem item) async {
    if (_acting) return;
    setState(() => _acting = true);
    try {
      final outcome = await ref
          .read(scheduleCommandsProvider)
          .toTodo(item.id, source: 'manual');
      if (!mounted) return;
      final data = outcome.data;
      final todoId = data is Map<String, dynamic>
          ? data['todoId'] as String?
          : null;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      if (!outcome.ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(scheduleReasonText(outcome.reason))),
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已转待办「${item.title}」。'),
          persist: false,
          duration: const Duration(seconds: 15),
          action: todoId == null || todoId.isEmpty
              ? null
              : SnackBarAction(
                  label: '查看',
                  onPressed: () => unawaited(_openTodo(todoId)),
                ),
        ),
      );
      ref.invalidate(scheduleListProvider);
      ref.invalidate(todoListProvider);
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('转待办未完成，请重试。')));
      }
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _openTodo(String todoId) async {
    await Navigator.of(context).push<void>(
      IslandRoute<void>(
        builder: (_) =>
            ModuleDetailPage(module: DataCenterModule.todo, id: todoId),
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _completeTodo(TodayItem item, {bool undo = false}) async {
    if (_acting) return;
    setState(() => _acting = true);
    try {
      final writes = TodoDcWrites(ref.read(todoCommandsProvider));
      final result = undo
          ? await writes.uncomplete(item.id)
          : await writes.complete(item.id);
      if (!mounted) return;
      final repeated =
          result.data is Map && (result.data! as Map)['generatedId'] is String;
      final text = !result.ok
          ? todoReasonText(result.reason)
          : undo
          ? '已取消完成「${item.title}」。'
          : repeated
          ? '已完成「${item.title}」，已生成下一期；撤销只恢复本条。'
          : '已完成「${item.title}」。';
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(text),
          persist: false,
          duration: const Duration(seconds: 15),
          action: result.ok && !undo
              ? SnackBarAction(
                  label: '撤销',
                  onPressed: () => unawaited(_completeTodo(item, undo: true)),
                )
              : null,
        ),
      );
      ref.invalidate(todoListProvider);
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('待办操作未能确认，请刷新后查看。')));
        ref.invalidate(todoListProvider);
      }
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  /// 确认一条未送达提醒已读（批 P0-3 · 提醒必达：只认领本周期；
  /// 新一轮提醒 revision 变了 → 重新出现；写失败不谎报已读；
  /// 成功后给「撤销」——误点可一键恢复该条）。
  Future<void> _ackMissed(MissedReminder missed) async {
    if (_ackingMissed.contains(missed.ackKey)) return;
    setState(() => _ackingMissed.add(missed.ackKey));
    try {
      final prefs = await loadNotifyPrefs();
      final acks = await prefs.loadMissedAcks();
      acks.add(missed.ackKey);
      await prefs.saveMissedAcks(acks);
      if (!mounted) return;
      ref.invalidate(missedRemindersProvider);
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('已标记已读。'),
          persist: false,
          action: SnackBarAction(
            label: '撤销',
            onPressed: () => _unackMissed(<String>{missed.ackKey}),
          ),
        ),
      );
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('确认未完成，请重试。')));
      }
    } finally {
      if (mounted) setState(() => _ackingMissed.remove(missed.ackKey));
    }
  }

  /// 撤销已读确认（批 P0-3 · 提醒必达：只移除给定的 ack 键；
  /// 写失败不谎报恢复，失败时如实提示）。
  Future<void> _unackMissed(Set<String> keys) async {
    if (keys.isEmpty) return;
    try {
      final prefs = await loadNotifyPrefs();
      final acks = await prefs.loadMissedAcks();
      acks.removeAll(keys);
      await prefs.saveMissedAcks(acks);
      if (!mounted) return;
      ref.invalidate(missedRemindersProvider);
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('撤销未完成，请重试。')));
      }
    }
  }

  /// 全部标记已读（批 P0-3 · 提醒必达：一键认领当前区内全部条目；
  /// 只写本次新增的键；成功后给「撤销」——误触可一键恢复）。
  Future<void> _ackAllMissed(List<MissedReminder> items) async {
    if (items.isEmpty || _ackingAllMissed) return;
    setState(() => _ackingAllMissed = true);
    try {
      final prefs = await loadNotifyPrefs();
      final acks = await prefs.loadMissedAcks();
      final added = <String>{
        for (final item in items)
          if (!acks.contains(item.ackKey)) item.ackKey,
      };
      if (added.isEmpty) return;
      acks.addAll(added);
      await prefs.saveMissedAcks(acks);
      if (!mounted) return;
      ref.invalidate(missedRemindersProvider);
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('已全部标记已读。'),
          persist: false,
          action: SnackBarAction(
            label: '撤销',
            onPressed: () => _unackMissed(added),
          ),
        ),
      );
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('确认未完成，请重试。')));
      }
    } finally {
      if (mounted) setState(() => _ackingAllMissed = false);
    }
  }

  /// 未送达提醒入口（批 P0-3 · 提醒必达：有未送达才出现；点开看列表）。
  Widget _missedSection(List<MissedReminder> items) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return _section(
      '未送达提醒',
      Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.sp4,
          0,
          AppSpacing.sp4,
          14,
        ),
        child: Material(
          color: tokens.color('card'),
          borderRadius: BorderRadius.all(tokens.radius('r-xl')),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const ValueKey<String>('missed-entry'),
            onTap: _openMissedSheet,
            child: Container(
              constraints: const BoxConstraints(minHeight: 58),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sp4,
                vertical: 10,
              ),
              child: Row(
                children: <Widget>[
                  LineIcon('alert', color: tokens.color('text')),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      '${items.length} 条提醒没送到，点开查看',
                      style: TextStyle(
                        fontSize: AppFontScale.rowTitle.size,
                        fontWeight: AppFontScale.rowTitle.weight,
                        height: AppFontScale.rowTitle.lineHeight,
                        color: tokens.color('text'),
                      ),
                    ),
                  ),
                  RotatedBox(
                    quarterTurns: 1,
                    child: LineIcon(
                      'chev',
                      size: 18,
                      color: tokens.color('sub'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 未送达提醒列表（底部弹层；「知道了」认领，区头可全部认领）。
  void _openMissedSheet() {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: tokens.color('card'),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: tokens.radius('r-xl')),
      ),
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: Consumer(
            builder: (BuildContext context, WidgetRef ref, Widget? _) {
              final items =
                  ref.watch(missedRemindersProvider).value ??
                  const <MissedReminder>[];
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.sp4,
                      AppSpacing.sp3,
                      AppSpacing.sp2,
                      0,
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            '未送达提醒',
                            style: TextStyle(
                              fontSize: AppFontScale.rowTitle.size,
                              fontWeight: AppFontScale.rowTitle.weight,
                              color: tokens.color('text'),
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: items.isEmpty || _ackingAllMissed
                              ? null
                              : () => _ackAllMissed(items),
                          child: const Text('全部标记已读'),
                        ),
                      ],
                    ),
                  ),
                  if (items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.sp4,
                        AppSpacing.sp3,
                        AppSpacing.sp4,
                        AppSpacing.sp5,
                      ),
                      child: Text(
                        '没有未送达提醒了。',
                        style: TextStyle(
                          fontSize: AppFontScale.body.size,
                          color: tokens.color('sub'),
                        ),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.only(bottom: AppSpacing.sp3),
                        itemCount: items.length,
                        itemBuilder: (BuildContext context, int index) =>
                            _missedRow(items[index], tokens),
                      ),
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  /// 未送达提醒行（样式与 `_row` 同版心；动作位是「知道了」不是「完成」）。
  Widget _missedRow(MissedReminder missed, AppTokenSet tokens) {
    final item = TodayItem(
      module: DataCenterModule.todo,
      id: missed.todoId,
      title: missed.title,
      reason:
          '${missed.source} · ${missed.reason.label} · ${missed.dueLabel ?? '未定日期'}',
    );
    return InkWell(
      key: ValueKey<String>('missed-${missed.todoId}'),
      onTap: () {
        Navigator.of(context).pop();
        if (missed.isScheduled) {
          _openScheduledTaskCenter(missed.todoId);
        } else {
          _openItem(item);
        }
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 58),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sp4,
          vertical: 10,
        ),
        child: Row(
          children: <Widget>[
            LineIcon('alert', color: tokens.color('text')),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    missed.title,
                    style: TextStyle(
                      fontSize: AppFontScale.rowTitle.size,
                      fontWeight: AppFontScale.rowTitle.weight,
                      height: AppFontScale.rowTitle.lineHeight,
                      color: tokens.color('text'),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${missed.source} · ${missed.reason.label} · ${missed.dueLabel ?? '未定日期'}',
                    style: TextStyle(
                      fontSize: AppFontScale.micro.size,
                      height: 1.45,
                      color: tokens.color('sub'),
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              key: ValueKey<String>('missed-ack-${missed.todoId}'),
              onPressed: _ackingMissed.contains(missed.ackKey)
                  ? null
                  : () => _ackMissed(missed),
              child: const Text('知道了'),
            ),
          ],
        ),
      ),
    );
  }

  /// PA-2A · 「今日规划」入口行（设计第二章 §7 `:350`「入口挂在今天页顶部」）。
  ///
  /// ⚠️ 本行**只加在**未送达置顶区之后、范围筛选之前：下方五个常驻 section
  ///   与未送达置顶区结构不变（工单 §1 明确不做项）；视觉沿用今天页卡片版心
  ///   （无描边、`r-xl`、左右 `sp4`），不新增分隔线（既有版式测试按「段内一条
  ///   分隔线」钉住今天页，这里不插第二种线）。
  Widget _dailyPlanEntry(AppTokenSet tokens) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.sp4, 4, AppSpacing.sp4, 2),
      child: Material(
        color: tokens.color('card'),
        borderRadius: BorderRadius.all(tokens.radius('r-xl')),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey<String>('today-daily-plan-entry'),
          onTap: _openDailyPlan,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sp4,
              vertical: 8,
            ),
            child: Row(
              children: <Widget>[
                LineIcon('sun', color: tokens.color('text')),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        '每日规划',
                        style: TextStyle(
                          fontSize: AppFontScale.rowTitle.size,
                          fontWeight: AppFontScale.rowTitle.weight,
                          height: AppFontScale.rowTitle.lineHeight,
                          color: tokens.color('text'),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '晨间规划 · 晚间复盘',
                        style: TextStyle(
                          fontSize: AppFontScale.micro.size,
                          height: 1.45,
                          color: tokens.color('sub'),
                        ),
                      ),
                    ],
                  ),
                ),
                LineIcon('chev', size: 18, color: tokens.color('faint')),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 打开「今日规划」页；返回后刷新今天页（顺延 / 确认可能改了待办）。
  Future<void> _openDailyPlan() async {
    await Navigator.of(context)
        .push<void>(IslandRoute<void>(builder: (_) => const DailyPlanPage()));
    if (mounted) await _refresh();
  }

  /// PA-2B · 「定时任务」入口行（设计第四章 §9-C7：设置页 + 今日页双入口）。
  ///
  /// · 只展示**下一个即将执行**的生效中任务（下次时间由命令层的读侧投影
  ///   现算，与中心页 / 对话工具同一口径）；
  /// · 没有生效中任务 → **不渲染**（不白占位）；有生效中任务但都算不出下次
  ///   时间 → 如实写「下次执行时间算不出来」，不伪装成一个时间；
  /// · 已执行完 / 已过期的一次性任务不算「生效中」，入口跳过（评审 C2）；
  /// · 行上带一句「不保证准点」（评审 C5：与中心页 / 工具卡同一份原文）；
  /// · 读失败 / 数据层没接上 → 也不渲染：读失败不伪装成「没有任务」，读态由
  ///   中心页如实显示（设置页入口始终可达）。
  Widget? _scheduledTaskEntry(AppTokenSet tokens) {
    final commands = ref.watch(scheduledTaskCommandsProvider);
    if (commands == null) return null;
    final read = ref.watch(scheduledTaskListProvider).value;
    if (read == null || !read.ok) return null;
    final active = read.tasks
        .where(
          (ScheduledTaskRecord task) =>
              task.isActive && !commands.isOnceTerminal(task),
        )
        .toList();
    if (active.isEmpty) return null;
    ScheduledTaskRecord? best;
    NextScheduledRun? bestNext;
    for (final task in active) {
      final next = commands.nextRunOf(task);
      if (!next.isComputable) continue;
      if (bestNext == null || next.nextRunAt! < bestNext.nextRunAt!) {
        best = task;
        bestNext = next;
      }
    }
    final task = best ?? active.first;
    final String label;
    if (best != null) {
      label = scheduledTaskNextRunLabel(task, bestNext!, commands.zone);
    } else {
      final next = commands.nextRunOf(task);
      // 执行点已过、仍在补发窗口内的一次性任务有明确文案（评审 C9：下一次
      // 扫描就会补发，不能写「算不出来」）；其余算不出的仍用通用说法，不把
      // 内部原因码暴露给用户。
      label = next.reasonCode == scheduledTaskOnceAwaitingScan
          ? scheduledTaskNextRunLabel(task, next, commands.zone)
          : '下次执行时间算不出来';
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.sp4, 4, AppSpacing.sp4, 2),
      child: Material(
        color: tokens.color('card'),
        borderRadius: BorderRadius.all(tokens.radius('r-xl')),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey<String>('today-scheduled-task-entry'),
          onTap: _openScheduledTaskCenter,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sp4,
              vertical: 8,
            ),
            child: Row(
              children: <Widget>[
                LineIcon('calendar', color: tokens.color('text')),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        '定时任务',
                        style: TextStyle(
                          fontSize: AppFontScale.rowTitle.size,
                          fontWeight: AppFontScale.rowTitle.weight,
                          height: AppFontScale.rowTitle.lineHeight,
                          color: tokens.color('text'),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '下一步：${task.title} · $label',
                        style: TextStyle(
                          fontSize: AppFontScale.micro.size,
                          height: 1.45,
                          color: tokens.color('sub'),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        kScheduledTaskTimingShort,
                        key: const ValueKey<String>(
                          'today-scheduled-task-timing',
                        ),
                        style: TextStyle(
                          fontSize: AppFontScale.micro.size,
                          height: 1.45,
                          color: tokens.color('sub'),
                        ),
                      ),
                    ],
                  ),
                ),
                LineIcon('chev', size: 18, color: tokens.color('faint')),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 打开定时任务中心页；返回后刷新今天页（入口行要按最新任务重算）。
  Future<void> _openScheduledTaskCenter([String? focusId]) async {
    await Navigator.of(context).push<void>(
      IslandRoute<void>(
        builder: (_) => ScheduledTaskCenterPage(focusId: focusId),
      ),
    );
    if (mounted) await _refresh();
  }

  Widget _section(
    String title,
    Widget content, {
    Widget? trailing,
    String? sectionId,
  }) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return DataCenterCard(
      key: sectionId == null
          ? null
          : ValueKey<String>('today-section-$sectionId'),
      margin: const EdgeInsets.fromLTRB(14, 8, 14, 0),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Wrap(
                spacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: tokens.color('text'),
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
            content,
          ],
        ),
      ),
    );
  }

  Widget _loading() => const Padding(
    padding: EdgeInsets.symmetric(horizontal: AppSpacing.sp4),
    child: Text('正在读取…'),
  );

  Widget _error(String message) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sp4),
    child: Row(
      children: <Widget>[
        Expanded(child: Text(message)),
        TextButton(onPressed: _refresh, child: const Text('重试')),
      ],
    ),
  );

  Widget _rows(List<TodayItem>? items, String? error, String empty) {
    if (error != null) return _error(error);
    if (items == null || items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sp4),
        child: Text(empty),
      );
    }
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Column(
      children: [
        for (final item in items)
          Container(
            margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            decoration: BoxDecoration(
              border: Border.all(color: tokens.color('line')),
              borderRadius: BorderRadius.circular(11),
            ),
            child: _row(item, tokens),
          ),
      ],
    );
  }

  /// 行间分隔线：左缩进 54（= 行左 16 + 图标 24 + 间距 14）、右 16（index.html:80）。
  Widget _divider(AppTokenSet tokens) => Padding(
    padding: const EdgeInsets.only(
      left: AppSpacing.sp4 + 24 + 14,
      right: AppSpacing.sp4,
    ),
    child: Container(height: 1, color: tokens.color('line')),
  );

  Widget _row(TodayItem item, AppTokenSet tokens) {
    // 行图标键取自原型镜头 today（todo/box/flame，shots-chat.js:149-159）；
    // 日程用 calendar，睡眠行用 moon；其余模块不会进今天页
    // （TodayItem 只产自四段投影）。
    final icon = switch (item.module) {
      DataCenterModule.todo => 'todo',
      DataCenterModule.expiry => 'box',
      DataCenterModule.schedule => 'calendar',
      DataCenterModule.sleep => 'moon',
      _ => 'flame',
    };
    return InkWell(
      // ⚠️ 同一场重复日程在区间内可出多行（同 id 多行）→ 日程行键必须带
      //   发生日区分；其余模块一行一记录，沿用旧键（测试按 `today-<模块>-<id>` 找行）。
      key: item.module == DataCenterModule.schedule
          ? ValueKey<String>('today-schedule-${item.id}-${item.date ?? ''}')
          : ValueKey<String>('today-${item.module.name}-${item.id}'),
      onTap: () => _openItem(item),
      // .row：最小高 58、左右 16、上下 10（index.html:79）。
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Row(
          children: <Widget>[
            // C2：24 栅格线性图标，色跟主文字（shots-chat.js:149-159）。
            if (item.module == DataCenterModule.todo)
              Container(
                key: ValueKey<String>('schedule-unchecked-${item.id}'),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  border: Border.all(color: tokens.color('text'), width: 1.8),
                  borderRadius: BorderRadius.circular(5),
                ),
              )
            else
              LineIcon(icon, color: tokens.color('text')),
            // 图标–文字间距 14（原型 gap；54 分隔缩进即由它构成）。
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    item.title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      height: AppFontScale.rowTitle.lineHeight,
                      color: tokens.color('text'),
                    ),
                  ),
                  // .rt small：13px、sub 色、上距 2（index.html:83）。
                  const SizedBox(height: 2),
                  Text(
                    item.reason,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: tokens.color('sub'),
                    ),
                  ),
                ],
              ),
            ),
            if (item.module == DataCenterModule.todo)
              TextButton(
                key: ValueKey<String>('schedule-complete-${item.id}'),
                onPressed: _acting ? null : () => _completeTodo(item),
                child: const Text('完成'),
              )
            else if (item.module == DataCenterModule.habits)
              _habitAction(item, tokens)
            else if (item.module == DataCenterModule.schedule)
              // ⚠️ P1-1 互链行操作：点行进详情（详情页另有「转待办」），
              //   行内直接给「转待办」快操作（同一场只建一次）。
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  TextButton(
                    key: ValueKey<String>(
                      'schedule-to-todo-${item.id}-${item.date ?? ''}',
                    ),
                    onPressed: _acting ? null : () => _toTodo(item),
                    child: const Text('转待办'),
                  ),
                  LineIcon('chev', size: 18, color: tokens.color('faint')),
                ],
              )
            else
              LineIcon('chev', size: 18, color: tokens.color('faint')),
          ],
        ),
      ),
    );
  }

  Widget _habitAction(TodayItem item, AppTokenSet tokens) {
    final busy = _habitActionId == item.id;
    final unavailable =
        _habitActionId != null || ref.watch(habitsListProvider).isLoading;
    final label = busy
        ? '保存中…'
        : item.checked
        ? '撤销打卡'
        : '打卡';
    final semanticLabel = busy ? label : '给「${item.title}」$label';
    return GestureDetector(
      key: ValueKey<String>('schedule-habit-action-${item.id}'),
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: unavailable ? _absorbHabitTap : null,
      child: Semantics(
        container: true,
        excludeSemantics: true,
        button: true,
        enabled: !unavailable,
        label: semanticLabel,
        onTap: unavailable ? null : () => _toggleHabit(item),
        child: Tooltip(
          message: label,
          child: InkWell(
            onTap: unavailable ? null : () => _toggleHabit(item),
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: Container(
                  key: ValueKey<String>('schedule-habit-check-${item.id}'),
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: item.checked ? tokens.color('blue') : null,
                    border: item.checked
                        ? null
                        : Border.all(color: tokens.color('faint'), width: 1.8),
                  ),
                  child: item.checked
                      ? Center(
                          child: LineIcon(
                            'check',
                            size: 14,
                            color: tokens.color('chart-text'),
                          ),
                        )
                      : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static void _absorbHabitTap() {}
}

/// Source availability is kept separate from an honestly empty result.
class _ScheduleSource {
  const _ScheduleSource({
    this.items = const <TodayItem>[],
    this.loading = false,
    this.error,
  });

  bool get visible => loading || error != null || items.isNotEmpty;

  static _ScheduleSource from<T>(
    AsyncValue<DataCenterRead<T>> source,
    List<TodayItem> Function(T) project,
    String failure,
  ) {
    // ⚠️ 写后 `ref.invalidate` 的重读期间，AsyncValue 是「带着旧值的加载中」
    //   → 只有**没有旧值**才是首次加载态；有旧值就保留原内容，等新数据到达
    //   再换（不把已有列表换成「正在读取…」）。
    if (source.isLoading && !source.hasValue) {
      return const _ScheduleSource(loading: true);
    }
    if (source.hasError) return _ScheduleSource(error: failure);
    final read = source.value;
    if (read == null) return const _ScheduleSource(loading: true);
    if (read.failed || read.value == null) {
      return _ScheduleSource(error: read.error ?? failure);
    }
    return _ScheduleSource(items: project(read.value as T));
  }

  final List<TodayItem> items;
  final bool loading;
  final String? error;
}
