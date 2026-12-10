import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/date_utils.dart';
import '../chat/chat_controller.dart' show storageSessionProvider;
import '../data_center/data_center_controller.dart' hide todayIso;
import '../data_center/data_center_models.dart';
import '../data_center/module_detail_page.dart';
import '../data_center/dc_writes.dart';
import '../notify/missed_reminders.dart';
import '../notify/notify_prefs.dart' show loadNotifyPrefs;
import '../notify/publish_gate.dart' show readTodoReminderSwitch;
import '../settings/settings_controller.dart' show settingsProvider;
import '../storage/storage_service.dart' show TodoStore;
import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import '../widgets/round_icon_button.dart';
import 'today_items.dart';
import 'schedule_preferences.dart';

/// Clock seam for local-day refresh and date-boundary checks.
final scheduleClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// 未送达提醒（批 P0-3 · 提醒必达：派生自 todo 信封账态，已读确认过滤后）。
///
/// ⚠️ 读盘失败 → 空列表（中心不展示；读失败本身由待办列表的「读取失败」行承担）。
/// ⚠️ **总开关关 → 空列表**（与发布门同口径：关了就不投递，中心也不展示；
///   设置页切换后经 `settingsProvider` 重算，立即生效；设置尚未读出时
///   回落到 `readTodoReminderSwitch` 直接读同一键，默认开）。
final FutureProvider<List<MissedReminder>> missedRemindersProvider =
    FutureProvider<List<MissedReminder>>((Ref ref) async {
      // 待办域变了 → 重算（与 todoListProvider 同口径 · D-B7-02）。
      ref.watch(todoRevisionProvider);
      final settings = ref.watch(settingsProvider).value;
      final enabled =
          settings?.todoReminderEnabled ?? await readTodoReminderSwitch();
      if (!enabled) return <MissedReminder>[];
      final session = ref.read(storageSessionProvider);
      try {
        final read = await session.service.todoStore.loadState();
        if (TodoStore.isReadError(read.state)) return <MissedReminder>[];
        final prefs = await loadNotifyPrefs();
        final acks = await prefs.loadMissedAcks();
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        return missedTodoReminders(
          read.tasks,
          nowMs,
        ).where((item) => !acks.contains(item.ackKey)).toList();
      } on Object {
        return <MissedReminder>[];
      }
    });

/// Local, source-linked daily schedule with two saved grouping choices.
///
/// 视觉依据：docs/design/redesign-2026-12-06/proposal-c.md §2 C2 / C4 / C5
/// 与原型镜头 today（preview-c/index.html:75-85，shots-chat.js:145-165）——
/// 每段一张无描边卡片（card / r-xl 22）、行间分隔线左缩进 54、
/// 行图标 todo/box/flame 线性，列表结束保留底部留白。
class TodayPage extends ConsumerStatefulWidget {
  /// Creates the today page without making any model request.
  const TodayPage({
    super.key,
    this.initialRange = ScheduleRange.today,
    this.groupingOverride,
    this.embedded = false,
  });

  /// Removes nested back navigation and system padding inside the hub.
  final bool embedded;

  /// Widget navigation opens the same range shown on the desktop.
  final ScheduleRange initialRange;

  /// Instance-specific grouping is local to this visit, never a saved app edit.
  final ScheduleGrouping? groupingOverride;

  @override
  ConsumerState<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends ConsumerState<TodayPage>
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
    return Scaffold(
      appBar: AppBar(
        primary: !widget.embedded,
        automaticallyImplyLeading: false,
        centerTitle: !widget.embedded,
        title: const Text('日常安排'),
        leading: !widget.embedded && Navigator.of(context).canPop()
            ? RoundIconButton(
                icon: 'back',
                semanticLabel: '返回',
                onPressed: () => Navigator.of(context).maybePop(),
              )
            : null,
        actions: <Widget>[
          RoundIconButton(
            icon: 'refresh',
            iconSize: 20,
            semanticLabel: '刷新日常安排',
            onPressed: _refresh,
          ),
        ],
      ),
      body: SafeArea(
        top: !widget.embedded,
        bottom: !widget.embedded,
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
                        ChoiceChip(
                          key: ValueKey<String>('schedule-range-${range.name}'),
                          label: Text(range.label),
                          // ChoiceChip merges its label style without resolving
                          // WidgetStateTextStyle; use the current state explicitly.
                          labelStyle: TextStyle(
                            fontSize: AppFontScale.bodySmall.size,
                            fontWeight: _range == range
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: tokens.color(
                              _range == range ? 'chart-text' : 'text-2',
                            ),
                            fontFamilyFallback: AppFontScale.sansStack,
                          ),
                          selected: _range == range,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _range = range),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _rangeLabel,
                    style: TextStyle(color: tokens.color('sub')),
                  ),
                ],
              ),
            ),
            if (grouping == ScheduleGrouping.module) ...<Widget>[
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
              ),
              if (_range != ScheduleRange.undated)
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
                ),
              if (_range != ScheduleRange.undated)
                _section(
                  '物品到期',
                  _sourceRows(
                    expiry,
                    _range == ScheduleRange.today ? '没有临期或过期的物品' : '未来7天没有到期物品',
                  ),
                ),
            ] else
              ..._dateSections(todos, expiry, schedule),
            if (_range == ScheduleRange.today)
              _section('今天的习惯', _sourceRows(habits, '今天没有习惯'))
            else
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sp4,
                  vertical: 12,
                ),
                child: TextButton(
                  onPressed: () => setState(() => _range = ScheduleRange.today),
                  child: const Text('查看今天的习惯'),
                ),
              ),
            if (_range == ScheduleRange.today)
              _section('昨晚睡眠', _sourceRows(sleep, '昨晚还没有睡眠记录')),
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
      if (groups.isEmpty &&
          !todos.loading &&
          !expiry.loading &&
          !schedule.loading &&
          todos.error == null &&
          expiry.error == null &&
          schedule.error == null)
        _section(
          _range == ScheduleRange.undated ? '未定日期的待办' : '待办、物品与日程',
          _rows(
            const <TodayItem>[],
            null,
            _range == ScheduleRange.undated ? '没有未定日期的待办' : '此范围没有待处理的待办、物品或日程',
          ),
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

  Future<void> _openItem(TodayItem item) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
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
          ? await commands.uncheckToday(item.id)
          : await commands.checkIn(item.id);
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
      MaterialPageRoute<void>(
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

  /// 未送达提醒区（批 P0-3 · 提醒必达：置顶补推；点行进详情，点「知道了」认领；
  /// 区头「全部标记已读」一键认领全部）。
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
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final (index, missed) in items.indexed) ...<Widget>[
                  if (index > 0) _divider(tokens),
                  _missedRow(missed, tokens),
                ],
              ],
            ),
          ),
        ),
      ),
      trailing: TextButton(
        onPressed: _ackingAllMissed ? null : () => _ackAllMissed(items),
        child: const Text('全部标记已读'),
      ),
    );
  }

  /// 未送达提醒行（样式与 `_row` 同版心；动作位是「知道了」不是「完成」）。
  Widget _missedRow(MissedReminder missed, AppTokenSet tokens) {
    final item = TodayItem(
      module: DataCenterModule.todo,
      id: missed.todoId,
      title: missed.title,
      reason: '${missed.reason.label} · ${missed.dueLabel ?? '未定日期'}',
    );
    return InkWell(
      key: ValueKey<String>('missed-${missed.todoId}'),
      onTap: () => _openItem(item),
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
                    '${missed.reason.label} · ${missed.dueLabel ?? '未定日期'}',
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

  Widget _section(String title, Widget content, {Widget? trailing}) {
    final titleText = Text(
      title,
      style: TextStyle(
        fontSize: AppFontScale.bodySmall.size,
        fontWeight: FontWeight.w600,
        // 原型 letter-spacing .02em（随字号换算）。
        letterSpacing: AppFontScale.bodySmall.size * 0.02,
        color: AppTokens.of(Theme.of(context).brightness).color('sub'),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // .sec-title：14/600、sub 色、padding 18px 16px 8px（index.html:75）。
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sp4,
            18,
            AppSpacing.sp4,
            AppSpacing.sp2,
          ),
          child: trailing == null
              ? titleText
              : Row(
                  children: <Widget>[
                    Expanded(child: titleText),
                    trailing,
                  ],
                ),
        ),
        content,
      ],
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
    return Padding(
      // .grp margin：左右 16、下 14（index.html:78），与提示行共用同一版心。
      padding: const EdgeInsets.fromLTRB(AppSpacing.sp4, 0, AppSpacing.sp4, 14),
      child: Material(
        color: tokens.color('card'),
        borderRadius: BorderRadius.all(tokens.radius('r-xl')),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final (index, item) in items.indexed) ...<Widget>[
                if (index > 0) _divider(tokens),
                _row(item, tokens),
              ],
            ],
          ),
        ),
      ),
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
        constraints: const BoxConstraints(minHeight: 58),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sp4,
          vertical: 10,
        ),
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
                      fontSize: AppFontScale.rowTitle.size,
                      fontWeight: AppFontScale.rowTitle.weight,
                      height: AppFontScale.rowTitle.lineHeight,
                      color: tokens.color('text'),
                    ),
                  ),
                  // .rt small：13px、sub 色、上距 2（index.html:83）。
                  const SizedBox(height: 2),
                  Text(
                    item.reason,
                    style: TextStyle(
                      fontSize: AppFontScale.micro.size,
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
