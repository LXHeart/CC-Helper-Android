import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:material_ui/material_ui.dart';

import '../island/island_page.dart';
import '../agent/data_repositories.dart';
import '../agent/commands/expiry_commands.dart';
import '../agent/domain_models.dart';
import '../agent/habit_progress.dart';
import '../agent/ledger_summary.dart';
import '../agent/schedule_rules.dart' show scheduleInDateRange;
import 'habit_calendar.dart';
import '../agent/expiry_rules.dart';
import '../agent/date_utils.dart' show daysBetween, parseIsoDate;
import '../core_logic/core/core.dart';
import '../core_logic/sleep/sleep.dart' show sleepFormatDuration;
import '../core_logic/weight/weight.dart' show weightFromGrams;
import '../storage/envelope.dart' show CheckIn, Note, ScheduleEvent;
import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import 'data_center_controller.dart';
import 'data_center_models.dart';
import 'data_center_record_deletion.dart';
import 'data_center_widgets.dart';
import 'dc_writes.dart'
    show TodoDcWrites, habitsReasonText, notesReasonText, todoReasonText;
import 'module_detail_page.dart';
import 'module_form_page.dart';
import 'ledger_budget_card.dart';
import 'ledger_summary_header.dart';
import 'sleep_trend_chart.dart';
import 'weight_trend_chart.dart';
import '../settings/settings_widgets.dart'
    show showSettingsChoice, showStrongConfirm;
import '../settings/settings_models.dart' show RecordListSettings;
import '../settings/settings_store.dart' show recordListSettingsProvider;

// 每页条数已改为用户偏好（设置 · 列表显示，默认 10、范围 1–100），见
// `settings/record_list_page.dart` 与 `recordListSettingsProvider`。

/// 标签改名 action 的**取消哨兵**（PA-0B-gap Q5）：用户在强确认框点取消 /
/// 关闭时，`_tagRow` 的改名 action 返回它，`_CategoryNameDialog._submit`
/// 据此关弹层、不显示错误（并列的第三种结局：正常返回 = 成功 →
/// `pop(true)`；抛 `Tool*` = 就地报错保弹层保输入；哨兵 = 取消 →
/// `pop(false)` 关弹层无错误）。**只有标签改名 action 会返回它**——
/// 物品分类新增 / 改名复用同一弹层，action 不返回哨兵、行为不变。
const String kTagRenameCancelled = 'dc_tag_rename_cancelled';

/// 模块列表页。
class ModuleListPage extends ConsumerStatefulWidget {
  /// 构造列表页。
  const ModuleListPage({
    super.key,
    required this.module,
    this.initialLedgerFilter,
    this.clock,
  });

  /// 读取「现在几点」的时钟（默认 [DateTime.now]；只服务跨零点刷新排程）。
  ///
  /// 测试注入固定时钟后「距下一个零点还有多久」可确定推算，不再随真实
  /// 时间（慢机器 / 恰好在零点前后）漂移；生产默认行为不变。
  final DateTime Function()? clock;

  /// 所属模块。
  final DataCenterModule module;

  /// Scope carried by a widget; controls visible filters from the first frame.
  final LedgerFilter? initialLedgerFilter;

  @override
  ConsumerState<ModuleListPage> createState() => _ModuleListPageState();
}

class _ModuleListPageState extends ConsumerState<ModuleListPage>
    with WidgetsBindingObserver {
  final ScrollController _scrollController = ScrollController();
  final FocusNode _categoryManageFocusNode = FocusNode(
    debugLabel: 'category-manage-entry',
  );
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _notesSearchController = TextEditingController();
  final TextEditingController _scheduleSearchController =
      TextEditingController();

  /// 跨零点的习惯刷新定时器（仅习惯模块；`todayKey` 只在读取时算一次）。
  Timer? _midnight;

  /// 当前页（0 起；分页关闭时不参与切片）。
  ///
  /// ⚠️ 每页行数来自设置里的「列表显示」偏好（默认 10）。翻页语义是
  ///   **按页切片**，不再是「上拉不断追加窗口」——追加会把已翻过的历史行
  ///   一直留在模型里，和原型的分页条对不上。
  int _pageIndex = 0;

  /// 上一次生效的列表显示偏好（用于「切模式 / 改页大小回第一页」）。
  RecordListSettings? _appliedListSettings;

  /// 物品筛选。
  ExpiryFilter _expiryFilter = const ExpiryFilter();

  /// 账目筛选。
  LedgerFilter _ledgerFilter = const LedgerFilter();

  /// 待办分段。
  TodoFilter _todoFilter = const TodoFilter();

  /// 笔记本地关键词。
  String _notesQuery = '';

  /// 日程本地关键词。
  String _scheduleQuery = '';
  String _range = '全部';
  String? _place;
  bool _history = false;
  bool _searchOpen = false;

  /// 笔记标签筛选（'' = 全部标签；P1-6）。
  String _notesTagFilter = '';

  /// 笔记时间筛选（'all' / 'today' / '7d' / '30d'；P1-6）。
  String _notesTimeFilter = 'all';

  String _healthTimeFilter = 'all';

  /// 「管理标签」入口焦点（管理页关闭后归还焦点；复用分类管理模式）。
  final FocusNode _noteTagManageFocusNode = FocusNode(
    debugLabel: 'note-tag-manage-entry',
  );

  /// 待办行内完成的**命令层通道**（与详情页同一 `TodoDcWrites`，§2.4）。
  late final TodoDcWrites _todoWrites = TodoDcWrites(
    ref.read(todoCommandsProvider),
  );

  /// 行内完成是否在途（同一时刻只放行一个写请求）。
  bool _inlineCompleting = false;

  String? _habitActionId;

  /// 行内完成的**就地失败**（写失败如实显示，不伪装完成）。
  String? _inlineError;

  // 滑动只更新可见行，不再重新筛选整库、统计或构造分页数据。
  final _swipedRowId = ValueNotifier<String?>(null);

  /// The row whose destructive dialog or write is currently active.
  String? _deletingRowId;

  void _refreshDate() {
    if (widget.module == DataCenterModule.habits) {
      ref.invalidate(habitsListProvider);
    }
    setState(() {});
    _scheduleMidnight();
  }

  @override
  void initState() {
    super.initState();
    _ledgerFilter = widget.initialLedgerFilter ?? const LedgerFilter();
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnight();
  }

  /// 排下一次零点刷新（每次触发后重排；dispose 时取消）。
  void _scheduleMidnight() {
    _midnight?.cancel();
    final now = (widget.clock ?? DateTime.now)();
    _midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      () {
        if (!mounted) return;
        _refreshDate();
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 回前台时重算「今天」（停了一夜后行内按钮要按今天的打卡状态显示）。
    if (state == AppLifecycleState.resumed) {
      _refreshDate();
    }
  }

  @override
  void dispose() {
    _midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _swipedRowId.dispose();
    _scrollController.dispose();
    _categoryManageFocusNode.dispose();
    _noteTagManageFocusNode.dispose();
    _searchController.dispose();
    _notesSearchController.dispose();
    _scheduleSearchController.dispose();
    super.dispose();
  }

  /// 总页数（**从完整业务查询算**，不看可见窗口）。
  ///
  /// 总数为零 → 1（列表走空态，不显示分页条）；大于零按
  /// `(总数 + 行数 - 1) ~/ 行数`。
  static int _totalPages(int total, int pageSize) {
    if (total <= 0) return 1;
    return (total + pageSize - 1) ~/ pageSize;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final searchable = const {
      DataCenterModule.expiry,
      DataCenterModule.notes,
      DataCenterModule.schedule,
    }.contains(widget.module);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: DataCenterAppBar(
        title: widget.module.listTitle,
        showBack: false,
        actions: [
          if (searchable)
            IconButton(
              key: const Key('dc-search-toggle'),
              tooltip: _searchOpen ? '收起查找' : '查找与筛选',
              onPressed: () => setState(() => _searchOpen = !_searchOpen),
              icon: LineIcon(
                'search',
                size: 18,
                color: tokens.color(_searchOpen ? 'green' : 'sub'),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.only(top: 8, bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildFilters(context, tokens),
                  if (_inlineError != null)
                    Padding(
                      key: const Key('dc-inline-error'),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        _inlineError!,
                        style: TextStyle(color: tokens.color('danger')),
                      ),
                    ),
                  _buildBody(
                    context,
                    tokens,
                    (constraints.maxHeight - 265).clamp(170.0, 520.0),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _actions(
    AppTokenSet tokens, {
    required bool hasRows,
    bool filtered = false,
  }) {
    final outline = recordActionStyle(tokens);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 6,
        runSpacing: 4,
        children: [
          FilledButton(
            key: const Key('dc-add'),
            onPressed: () => _openForm(context),
            style: recordActionStyle(tokens, primary: true),
            child: const Text('新增记录'),
          ),
          if (filtered)
            OutlinedButton(
              style: outline,
              onPressed: _clearFilter,
              child: const Text('清除筛选'),
            ),
          if (widget.module == DataCenterModule.expiry &&
              (hasRows || filtered || _searchOpen) &&
              ref.watch(expiryCategoriesProvider).value?.failed == false)
            OutlinedButton(
              key: const Key('dc-category-manage'),
              focusNode: _categoryManageFocusNode,
              style: outline,
              onPressed: () => _openCategoryManager(context),
              child: const Text('管理分类'),
            ),
          if (widget.module == DataCenterModule.notes &&
              (ref
                      .watch(notesListProvider)
                      .value
                      ?.value
                      ?.any((note) => note.tags.isNotEmpty) ??
                  false))
            OutlinedButton(
              key: const Key('dc-note-tag-manage'),
              focusNode: _noteTagManageFocusNode,
              style: outline,
              onPressed: () => _openNoteTagManager(context),
              child: const Text('管理标签'),
            ),
          if (widget.module == DataCenterModule.ledger)
            OutlinedButton(
              style: outline,
              onPressed: () => openBudgetPage(context),
              child: const Text('预算与订阅'),
            ),
          if (widget.module == DataCenterModule.weight ||
              widget.module == DataCenterModule.sleep)
            OutlinedButton(
              key: const Key('dc-trend'),
              style: outline,
              onPressed: _openTrend,
              child: const Text('趋势'),
            ),
          OutlinedButton(
            style: outline,
            onPressed: () => Navigator.maybePop(context),
            child: const Text('返回'),
          ),
        ],
      ),
    );
  }

  void _openTrend() {
    final weight = widget.module == DataCenterModule.weight;
    final date = _dateKey(_listNow);
    Navigator.of(context).push(
      IslandRoute<void>(
        builder: (_) => Scaffold(
          appBar: DataCenterAppBar(title: weight ? '体重趋势' : '睡眠趋势'),
          body: SafeArea(
            child: Consumer(
              builder: (context, ref, _) {
                final state = weight
                    ? ref.watch(weightListProvider)
                    : ref.watch(sleepListProvider);
                if (state.isLoading) return const DataCenterSkeleton();
                final data = state.value?.value;
                if (data == null) {
                  return DataCenterErrorState(
                    message: weight ? '体重读取失败' : '睡眠读取失败',
                    onRetry: () =>
                        reloadStorageAndRefresh(ref, <ProviderOrFamily>[
                          if (weight) weightListProvider else sleepListProvider,
                        ]),
                  );
                }
                return ListView(
                  children: [
                    switch (data) {
                      WeightListData() => WeightTrendCard(
                        data: data,
                        todayKey: date,
                        targetGrams: data.targetGrams,
                      ),
                      SleepListData() => SleepTrendCard(
                        data: data,
                        todayKey: date,
                      ),
                      _ => const Text('暂无可用记录'),
                    },
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  void _openForm(BuildContext context, {String? id}) {
    Navigator.of(context).push(
      IslandRoute<void>(
        builder: (BuildContext context) =>
            ModuleFormPage(module: widget.module, id: id),
      ),
    );
  }

  /// 待办行内完成（dc-list-todo 行首勾选圈）。
  ///
  /// ⚠️ 与详情页「完成」**同一命令层**（`TodoDcWrites.complete`，聊天路径
  ///   同因失败 AUX-AC-31）；撤销不在列表内提供（镜头未画），仍走详情页
  ///   「取消完成」→ 同一 `uncomplete` 通道、遵守 AD-032 / AD-034 的
  ///   `todoUndoMs` = 15 秒硬窗口（超窗由命令层拒绝）。状态刷新走既有
  ///   provider 链（写成功 → storage 信号 → 列表重算），无手动副本。
  Future<void> _completeTodoInline(String id) async {
    if (_inlineCompleting) return;
    setState(() {
      _inlineCompleting = true;
      _inlineError = null;
    });
    final outcome = await _todoWrites.complete(id);
    if (!mounted) return;
    setState(() {
      _inlineCompleting = false;
      if (!outcome.ok) _inlineError = todoReasonText(outcome.reason);
    });
  }

  Future<void> _toggleHabitInline(DataCenterRow row) async {
    if (_habitActionId != null) return;
    setState(() {
      _habitActionId = row.id;
      _inlineError = null;
    });
    try {
      final commands = ref.read(habitsCommandsProvider);
      final outcome = row.checkDone == true
          ? await commands.uncheckToday(row.id)
          : await commands.checkIn(row.id);
      if (!mounted) return;
      setState(() {
        if (!outcome.ok) _inlineError = habitsReasonText(outcome.reason);
      });
    } on Object {
      if (mounted) setState(() => _inlineError = '习惯操作未完成，请重试。');
    } finally {
      if (mounted) setState(() => _habitActionId = null);
    }
  }

  Future<void> _deleteRow(DataCenterRow row) async {
    if (_deletingRowId != null) return;
    setState(() {
      _deletingRowId = row.id;
      _inlineError = null;
    });
    final outcome = await confirmAndDeleteDataCenterRecord(
      context: context,
      ref: ref,
      module: widget.module,
      id: row.id,
    );
    if (!mounted) return;
    setState(() {
      _deletingRowId = null;
      if (outcome.kind == RecordDeleteOutcomeKind.missing) {
        _inlineError = '这条记录已经不在了，没法删除。';
      } else if (outcome.kind == RecordDeleteOutcomeKind.failed) {
        _inlineError = outcome.message;
      }
    });
  }

  // ── 筛选区 ────────────────────────────────────────────────────────────

  /// 筛选区（**模块差异**；design-spec §4.2）。
  Widget _buildFilters(BuildContext context, AppTokenSet tokens) {
    switch (widget.module) {
      case DataCenterModule.expiry:
        return _buildExpiryFilters(context, tokens);
      case DataCenterModule.ledger:
        return _buildLedgerFilters(context, tokens);
      case DataCenterModule.todo:
        return _buildTodoFilters(context, tokens);
      case DataCenterModule.weight:
        return _buildHealthFilters(context, keyPrefix: 'weight');
      case DataCenterModule.sleep:
        return _buildHealthFilters(context, keyPrefix: 'sleep');
      case DataCenterModule.notes:
        return _buildNotesFilters(context, tokens);
      case DataCenterModule.habits:
        return _chipRow(
          context,
          children: [
            for (final history in [false, true])
              DataCenterChip(
                label: history ? '历史记录' : '今天',
                selected: _history == history,
                onTap: () => setState(() {
                  _history = history;
                  _pageIndex = 0;
                }),
              ),
          ],
        );
      case DataCenterModule.schedule:
        return _buildScheduleFilters(context, tokens);
    }
  }

  Widget _buildHealthFilters(
    BuildContext context, {
    required String keyPrefix,
  }) {
    const options = <(String, String)>[
      ('7d', '近 7 天'),
      ('30d', '近 30 天'),
      ('90d', '近 90 天'),
      ('all', '全部'),
    ];
    return _chipRow(
      context,
      children: <Widget>[
        for (final (value, label) in options)
          DataCenterChip(
            key: Key('$keyPrefix-filter-$value'),
            label: label,
            selected: _healthTimeFilter == value,
            onTap: () => setState(() {
              _healthTimeFilter = value;
              _pageIndex = 0;
            }),
          ),
      ],
    );
  }

  DateTime get _listNow => (widget.clock ?? DateTime.now)();

  String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  List<T> _filterHealthEntries<T>(
    List<T> entries,
    String Function(T entry) dateKeyOf,
  ) {
    if (_healthTimeFilter == 'all') return entries;
    final days = int.parse(_healthTimeFilter.replaceFirst('d', ''));
    final now = _listNow;
    final todayKey = _dateKey(now);
    final startKey = _dateKey(
      DateTime(now.year, now.month, now.day - days + 1),
    );
    return entries.where((T entry) {
      final dateKey = dateKeyOf(entry);
      return dateKey.compareTo(startKey) >= 0 &&
          dateKey.compareTo(todayKey) <= 0;
    }).toList();
  }

  /// 日程筛选（**本地关键词**；只在本地检索，§4.5；与笔记同型）。
  Widget _buildScheduleFilters(BuildContext context, AppTokenSet tokens) {
    final events =
        ref.watch(scheduleListProvider).value?.value ?? const <ScheduleEvent>[];
    final places = {
      for (final event in events)
        if (event.location?.isNotEmpty == true) event.location!,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _chipRow(
          context,
          children: [
            for (final range in ['今天', '未来 7 天', '全部'])
              DataCenterChip(
                label: range,
                selected: _range == range,
                onTap: () => setState(() {
                  _range = range;
                  _pageIndex = 0;
                }),
              ),
            if (places.isNotEmpty || _place != null)
              PopupMenuButton<String>(
                onSelected: (value) => setState(() {
                  _place = value.isEmpty ? null : value;
                  _pageIndex = 0;
                }),
                itemBuilder: (_) => [
                  const PopupMenuItem(value: '', child: Text('全部地点')),
                  for (final place in places)
                    PopupMenuItem(value: place, child: Text(place)),
                ],
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(_place ?? '地点'),
                ),
              ),
          ],
        ),
        if (_searchOpen || _scheduleQuery.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.sp4,
              AppSpacing.sp2,
              AppSpacing.sp4,
              AppSpacing.sp2,
            ),
            child: TextField(
              key: const Key('schedule-search'),
              controller: _scheduleSearchController,
              style: TextStyle(
                fontSize: AppFontScale.body.size,
                color: tokens.color('text'),
              ),
              decoration: InputDecoration(
                hintText: '本地查找日程',
                isDense: true,
                prefixIcon: Align(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: LineIcon(
                    'search',
                    size: 18,
                    color: tokens.color('sub'),
                  ),
                ),
                filled: true,
                fillColor: tokens.color('card'),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sp3,
                  vertical: AppSpacing.sp3,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(tokens.radius('r-md')),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.all(tokens.radius('r-md')),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.all(tokens.radius('r-md')),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (String value) => setState(() {
                _scheduleQuery = value.trim();
                _pageIndex = 0;
              }),
            ),
          ),
      ],
    );
  }

  /// 笔记筛选（**本地关键词 + 时间 + 标签**；只在本地检索，§4.5；P1-6）。
  ///
  /// 检索口径与对话 `notes.query` **同一份**（`Note.matchesQuery`）：
  /// 关键词多词分词 AND，标题 / 正文 / 标签 / 附件摘要都参与。
  Widget _buildNotesFilters(BuildContext context, AppTokenSet tokens) {
    // ⚠️ 标签从现有笔记派生（无独立标签注册表：标签只活在笔记上，管理页
    //   改名 / 删除即批量改笔记；无标签时整行不出现，管理入口随之不可达——
    //   与分类「读失败整行不出现 → 管理也不可达」同一口径）。
    final read = ref.watch(notesListProvider).value;
    final counts = <String, int>{};
    for (final note in read?.value ?? const <Note>[]) {
      for (final tag in note.tags) {
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
    }
    final tags = counts.keys.toList()
      ..sort((String a, String b) {
        final byCount = counts[b]!.compareTo(counts[a]!);
        if (byCount != 0) return byCount;
        return a.compareTo(b);
      });
    const timeSegments = <(String, String)>[
      ('all', '全部'),
      ('today', '今天'),
      ('7d', '近 7 天'),
      ('30d', '近 30 天'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (_searchOpen || _notesQuery.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.sp4,
              AppSpacing.sp2,
              AppSpacing.sp4,
              AppSpacing.sp2,
            ),
            child: TextField(
              key: const Key('notes-search'),
              controller: _notesSearchController,
              style: TextStyle(
                fontSize: AppFontScale.body.size,
                color: tokens.color('text'),
              ),
              decoration: InputDecoration(
                hintText: '本地查找笔记',
                isDense: true,
                prefixIcon: Align(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: LineIcon(
                    'search',
                    size: 18,
                    color: tokens.color('sub'),
                  ),
                ),
                filled: true,
                // dc 镜头 .search：白卡底 r14、无描边（C4：描边只给必要边界）。
                fillColor: tokens.color('card'),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sp3,
                  vertical: AppSpacing.sp3,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(tokens.radius('r-md')),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.all(tokens.radius('r-md')),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.all(tokens.radius('r-md')),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (String value) => setState(() {
                _notesQuery = value.trim();
                _pageIndex = 0;
              }),
            ),
          ),
        _chipRow(
          context,
          children: <Widget>[
            for (final (String key, String label) in timeSegments)
              DataCenterChip(
                label: label,
                selected: _notesTimeFilter == key,
                onTap: () => setState(() {
                  _notesTimeFilter = key;
                  _pageIndex = 0;
                }),
              ),
            if (tags.isNotEmpty)
              DataCenterChip(
                label: '标签',
                selected: _searchOpen || _notesTagFilter.isNotEmpty,
                onTap: () => setState(() => _searchOpen = !_searchOpen),
              ),
          ],
        ),
        if ((_searchOpen || _notesTagFilter.isNotEmpty) && tags.isNotEmpty)
          _chipRow(
            context,
            children: <Widget>[
              DataCenterChip(
                label: '全部标签',
                selected: _notesTagFilter.isEmpty,
                onTap: () => setState(() {
                  _notesTagFilter = '';
                  _pageIndex = 0;
                }),
              ),
              for (final tag in tags)
                DataCenterChip(
                  label: tag,
                  selected: _notesTagFilter == tag,
                  onTap: () => setState(() {
                    _notesTagFilter = tag;
                    _pageIndex = 0;
                  }),
                ),
            ],
          ),
      ],
    );
  }

  /// 笔记时间筛选命中（按 `updatedAt`；边界用本地日界，时钟走 `coreNow`，
  /// 与测试固定时钟同一缝）。
  bool _matchesNoteTime(Note note, String segment, DateTime now) {
    switch (segment) {
      case 'today':
        final startOfToday = DateTime(now.year, now.month, now.day);
        return note.updatedAt >= startOfToday.millisecondsSinceEpoch;
      case '7d':
        return note.updatedAt >=
            now.subtract(const Duration(days: 7)).millisecondsSinceEpoch;
      case '30d':
        return note.updatedAt >=
            now.subtract(const Duration(days: 30)).millisecondsSinceEpoch;
      case 'all':
      default:
        return true;
    }
  }

  /// 物品筛选（状态 chips + 分类 chips + 搜索）。
  Widget _buildExpiryFilters(BuildContext context, AppTokenSet tokens) {
    final categories =
        ref.watch(expiryCategoriesProvider).value?.value ??
        const <ExpiryCategory>[];
    // ⚠️ **批 10 · S03-1**：补「已处理」chip（此前已处理物品混在主列表且
    //   无任何筛选入口；PRD §5.6：已处理默认不进列表、经「已处理」查看）。
    final statuses = <String?>[null, '即将到期', '已过期', '时间充足', '未定期', '已处理'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _chipRow(
          context,
          children: <Widget>[
            for (final String? status in statuses)
              DataCenterChip(
                label: status == '即将到期' ? '临期' : status ?? '全部',
                selected: _expiryFilter.status == status,
                onTap: () => setState(() {
                  _expiryFilter = ExpiryFilter(
                    status: status,
                    categoryId: _expiryFilter.categoryId,
                    keyword: _expiryFilter.keyword,
                  );
                  _pageIndex = 0;
                }),
              ),
          ],
        ),
        if ((_searchOpen || _expiryFilter.categoryId.isNotEmpty) &&
            categories.isNotEmpty)
          _chipRow(
            context,
            children: <Widget>[
              DataCenterChip(
                label: '全部分类',
                selected: _expiryFilter.categoryId.isEmpty,
                onTap: () => setState(() {
                  _expiryFilter = ExpiryFilter(
                    status: _expiryFilter.status,
                    keyword: _expiryFilter.keyword,
                  );
                  _pageIndex = 0;
                }),
              ),
              for (final ExpiryCategory category in categories)
                DataCenterChip(
                  label: category.name,
                  selected: _expiryFilter.categoryId == category.id,
                  onTap: () => setState(() {
                    _expiryFilter = ExpiryFilter(
                      status: _expiryFilter.status,
                      categoryId: category.id,
                      keyword: _expiryFilter.keyword,
                    );
                    _pageIndex = 0;
                  }),
                ),
            ],
          ),
        if (_searchOpen || _expiryFilter.keyword.isNotEmpty)
          _searchField(context, tokens),
      ],
    );
  }

  /// 搜索框（**物品按名称搜**）。
  Widget _searchField(BuildContext context, AppTokenSet tokens) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sp4,
        AppSpacing.sp2,
        AppSpacing.sp4,
        AppSpacing.sp2,
      ),
      child: TextField(
        controller: _searchController,
        style: TextStyle(
          fontSize: AppFontScale.body.size,
          color: tokens.color('text'),
        ),
        decoration: InputDecoration(
          hintText: '搜物品名',
          isDense: true,
          prefixIcon: Align(
            widthFactor: 1,
            heightFactor: 1,
            child: LineIcon('search', size: 18, color: tokens.color('sub')),
          ),
          filled: true,
          // dc 镜头 .search：白卡底 r14、无描边（C4）。
          fillColor: tokens.color('card'),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sp3,
            vertical: AppSpacing.sp3,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.all(tokens.radius('r-md')),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.all(tokens.radius('r-md')),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.all(tokens.radius('r-md')),
            borderSide: BorderSide.none,
          ),
        ),
        onChanged: (String value) => setState(() {
          _expiryFilter = ExpiryFilter(
            status: _expiryFilter.status,
            categoryId: _expiryFilter.categoryId,
            keyword: value.trim(),
          );
          _pageIndex = 0;
        }),
      ),
    );
  }

  /// `YYYY-MM` → 「YYYY年M月」。
  String _ledgerMonthLabel(String monthKey) =>
      '${monthKey.substring(0, 4)}年${int.parse(monthKey.substring(5))}月';

  /// 账目筛选（dc-list-ledger：月份卡行 + 一排 chips 全部 / 支出 / 收入 /
  /// 全部分类）。
  ///
  /// 月份与分类都改走既有居中选择器（`showSettingsChoice`）——功能与旧
  /// ◀ 月份 ▶ / 分类 chips 行一致，只是入口收敛。
  Widget _buildLedgerFilters(BuildContext context, AppTokenSet tokens) {
    final data = ref.watch(ledgerListProvider).value?.value;
    final months = data?.months ?? const <String>[];
    final current = _ledgerFilter.monthKey;
    final title = _ledgerFilter.dateKey.isNotEmpty
        ? _ledgerFilter.dateKey
        : current.isEmpty
        ? '全部月份'
        : _ledgerMonthLabel(current);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _chipRow(
          context,
          children: [
            DataCenterChip(
              key: const Key('dc-ledger-month-card'),
              label: title,
              selected: current.isNotEmpty || _ledgerFilter.dateKey.isNotEmpty,
              onTap: () => _pickLedgerMonth(context, months),
            ),
            DataCenterChip(
              label: '全部',
              selected: _ledgerFilter.direction == null,
              onTap: () => _updateLedgerFilter(
                LedgerFilter(
                  monthKey: _ledgerFilter.monthKey,
                  dateKey: _ledgerFilter.dateKey,
                  categoryId: _ledgerFilter.categoryId,
                ),
              ),
            ),
            DataCenterChip(
              label: '支出',
              selected: _ledgerFilter.direction == LedgerDirection.out,
              onTap: () => _updateLedgerFilter(
                LedgerFilter(
                  monthKey: _ledgerFilter.monthKey,
                  dateKey: _ledgerFilter.dateKey,
                  direction: LedgerDirection.out,
                  categoryId: _ledgerFilter.categoryId,
                ),
              ),
            ),
            DataCenterChip(
              label: '收入',
              selected: _ledgerFilter.direction == LedgerDirection.income,
              onTap: () => _updateLedgerFilter(
                LedgerFilter(
                  monthKey: _ledgerFilter.monthKey,
                  dateKey: _ledgerFilter.dateKey,
                  direction: LedgerDirection.income,
                  categoryId: _ledgerFilter.categoryId,
                ),
              ),
            ),
            DataCenterChip(
              label: _ledgerFilter.categoryId.isEmpty
                  ? '全部分类'
                  : (ledgerCategoryName(_ledgerFilter.categoryId) ??
                        _ledgerFilter.categoryId),
              selected: _ledgerFilter.categoryId.isNotEmpty,
              onTap: () => _pickLedgerCategory(context),
            ),
          ],
        ),
      ],
    );
  }

  void _updateLedgerFilter(LedgerFilter filter) {
    setState(() {
      _ledgerFilter = filter;
      _pageIndex = 0;
    });
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  /// 月份选择器（既有居中选择器；空值 = 全部月份）。
  Future<void> _pickLedgerMonth(
    BuildContext context,
    List<String> months,
  ) async {
    final selected = await showSettingsChoice<String>(
      context,
      title: '选择月份',
      options: <String>['', ...months],
      selected: _ledgerFilter.monthKey,
      labelOf: (String value) =>
          value.isEmpty ? '全部月份' : _ledgerMonthLabel(value),
    );
    if (selected == null || !mounted) return;
    _updateLedgerFilter(
      LedgerFilter(
        monthKey: selected,
        direction: _ledgerFilter.direction,
        categoryId: _ledgerFilter.categoryId,
      ),
    );
  }

  /// 分类选择器（**取列表里出现过的分类**；空值 = 全部分类）。
  Future<void> _pickLedgerCategory(BuildContext context) async {
    final records =
        ref.read(ledgerListProvider).value?.value?.records ??
        const <LedgerRecord>[];
    final ids = <String>{};
    for (final record in records) {
      ids.add(record.categoryId);
    }
    final selected = await showSettingsChoice<String>(
      context,
      title: '选择分类',
      options: <String>['', ...ids.toList()..sort()],
      selected: _ledgerFilter.categoryId,
      labelOf: (String value) =>
          value.isEmpty ? '全部分类' : (ledgerCategoryName(value) ?? value),
    );
    if (selected == null || !mounted) return;
    _updateLedgerFilter(
      LedgerFilter(
        monthKey: _ledgerFilter.monthKey,
        dateKey: _ledgerFilter.dateKey,
        direction: _ledgerFilter.direction,
        categoryId: selected,
      ),
    );
  }

  /// 待办日期与完成状态筛选。
  Widget _buildTodoFilters(BuildContext context, AppTokenSet tokens) {
    const segments = <String, String>{
      'today': '今天',
      'week': '未来 7 天',
      'undated': '未定日期',
      'overdue': '逾期',
      'later': '全部未来',
      'done': '已完成',
    };
    return _chipRow(
      context,
      children: <Widget>[
        for (final MapEntry<String, String> entry in segments.entries)
          DataCenterChip(
            label: entry.value,
            selected: _todoFilter.segment == entry.key,
            onTap: () => setState(() {
              _todoFilter = TodoFilter(segment: entry.key);
              _pageIndex = 0;
            }),
          ),
      ],
    );
  }

  /// chips 横排容器。
  Widget _chipRow(BuildContext context, {required List<Widget> children}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
      child: Wrap(
        spacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: children,
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    AppTokenSet tokens,
    double listHeight,
  ) {
    switch (widget.module) {
      case DataCenterModule.expiry:
        final async = ref.watch(expiryListProvider);
        return async.when(
          data: (DataCenterRead<ExpiryListData> read) {
            if (read.failed) {
              return DataCenterErrorState(
                message: read.error!,
                onRetry: () => reloadStorageAndRefresh(ref, <ProviderOrFamily>[
                  expiryListProvider,
                ]),
              );
            }
            final data = read.value!;
            final today = (widget.clock ?? coreToday)();
            final rows = <DataCenterRow>[];
            var handled = 0;
            var soon = 0;
            final status = _expiryFilter.status;
            for (final record in data.records) {
              final isHandled = record.handledAt != null;
              if (isHandled) handled++;
              if (isHandled && status != '已处理') continue;
              final date = effectiveExpiryDate(record);
              final state = expiryDateStatus(date, today, data.threshold);
              if (!isHandled && state == ExpiryStatus.expiring) soon++;
              if (isHandled != (status == '已处理')) continue;
              if (status == '未定期'
                  ? date != null
                  : !isHandled &&
                        status != null &&
                        expiryStatusLabel(state) != status) {
                continue;
              }
              if (_expiryFilter.categoryId.isNotEmpty &&
                  record.categoryId != _expiryFilter.categoryId) {
                continue;
              }
              if (!record.name.contains(_expiryFilter.keyword)) continue;
              rows.add(_expiryRowFor(record, date, today, state));
            }
            return _buildRows(
              context,
              tokens,
              listHeight,
              rows,
              handled > 0 ? '所有物品都已处理' : '还没有物品记录',
              header: data.records.isEmpty
                  ? null
                  : _stats(tokens, [
                      ('临期', '$soon件'),
                      ('在管', '${data.records.length - handled}件'),
                      ('处理', '$handled件'),
                    ]),
            );
          },
          loading: () => const DataCenterSkeleton(),
          error: (Object error, StackTrace stack) => DataCenterErrorState(
            message: '物品读取失败',
            onRetry: () => ref.invalidate(expiryListProvider),
          ),
        );
      case DataCenterModule.ledger:
        final async = ref.watch(ledgerListProvider);
        return async.when(
          skipLoadingOnRefresh: false,
          skipLoadingOnReload: false,
          data: (DataCenterRead<LedgerListData> read) {
            if (read.failed) {
              return DataCenterErrorState(
                message: read.error!,
                onRetry: () => reloadStorageAndRefresh(ref, <ProviderOrFamily>[
                  ledgerListProvider,
                ]),
              );
            }
            final records = filterLedger(read.value!.records, _ledgerFilter);
            final rows = records.map(ledgerRow).toList();
            // 空态标题统一「还没有××」（§4.2 / 原型空态措辞；批 9 S8a 收敛）。
            return _buildRows(
              context,
              tokens,
              listHeight,
              rows,
              '还没有记账记录',
              header: LedgerSummaryHeader(
                key: const Key('ledger-summary'),
                summary: summarizeLedger(records),
                scope: [
                  _ledgerFilter.dateKey.isNotEmpty
                      ? _ledgerFilter.dateKey
                      : _ledgerFilter.monthKey.isEmpty
                      ? '全部月份'
                      : _ledgerMonthLabel(_ledgerFilter.monthKey),
                  switch (_ledgerFilter.direction) {
                    LedgerDirection.out => '支出',
                    LedgerDirection.income => '收入',
                    null => '全部收支',
                  },
                  _ledgerFilter.categoryId.isEmpty
                      ? '全部分类'
                      : (ledgerCategoryName(_ledgerFilter.categoryId) ??
                            _ledgerFilter.categoryId),
                ].join(' · '),
              ),
            );
          },
          loading: () => const DataCenterSkeleton(),
          error: (Object error, StackTrace stack) => DataCenterErrorState(
            message: '记账读取失败',
            onRetry: () => ref.invalidate(ledgerListProvider),
          ),
        );
      case DataCenterModule.todo:
        final async = ref.watch(todoListProvider);
        return async.when(
          // Writes invalidate this dependency. Keep the mounted list (and its
          // scroll position) while re-reading, instead of flashing skeletons.
          skipLoadingOnReload: true,
          data: (DataCenterRead<List<TodoRecord>> read) {
            if (read.failed) {
              return DataCenterErrorState(
                message: read.error!,
                onRetry: () => reloadStorageAndRefresh(ref, <ProviderOrFamily>[
                  todoListProvider,
                ]),
              );
            }
            final now = (widget.clock ?? coreToday)();
            final today = coreToIso(now);
            final result = filterTodo(read.value!, _todoFilter, now: now);
            final rows = result.records
                .map((TodoRecord record) => todoRow(record, today))
                .toList();
            return _buildRows(
              context,
              tokens,
              listHeight,
              rows,
              read.value!.isEmpty ? '还没有待办记录' : '今天没有待办',
              header: read.value!.isEmpty
                  ? null
                  : _stats(tokens, [
                      ('今天', '${result.today}项'),
                      ('7天', '${result.week}项'),
                      ('完成', '${result.done}项'),
                    ]),
              onRowCheck: (DataCenterRow row) =>
                  row.checkDone == false &&
                      !_inlineCompleting &&
                      !async.isLoading
                  ? () => _completeTodoInline(row.id)
                  : null,
            );
          },
          loading: () => const DataCenterSkeleton(),
          error: (Object error, StackTrace stack) => DataCenterErrorState(
            message: '待办读取失败',
            onRetry: () => ref.invalidate(todoListProvider),
          ),
        );
      case DataCenterModule.weight:
        final async = ref.watch(weightListProvider);
        return async.when(
          data: (DataCenterRead<WeightListData> read) {
            if (read.failed) {
              return DataCenterErrorState(
                message: read.error!,
                onRetry: () => reloadStorageAndRefresh(ref, <ProviderOrFamily>[
                  weightListProvider,
                ]),
              );
            }
            final data = read.value!;

            final entries = _filterHealthEntries(
              data.entries,
              (WeightEntry entry) => entry.dateKey,
            );
            final rows = entries
                .map((entry) => weightRow(entry, data.unit))
                .toList();
            final diff = entries.length < 2
                ? null
                : entries.first.grams - entries[1].grams;
            final amount = diff == null
                ? null
                : weightFromGrams(diff.abs(), data.unit);
            final change = amount == null
                ? '—'
                : '${diff! < 0
                      ? '-'
                      : diff > 0
                      ? '+'
                      : ''}${amount.toStringAsFixed(data.unit == 'lb' ? 2 : 1)}';
            return _buildRows(
              context,
              tokens,
              listHeight,
              rows,
              '还没有体重记录',
              header: rows.isEmpty
                  ? null
                  : _stats(tokens, [
                      ('最新', rows.first.title),
                      ('变化', change),
                      ('记录', '${rows.length}条'),
                    ]),
            );
          },
          loading: () => const DataCenterSkeleton(),
          error: (Object error, StackTrace stack) => DataCenterErrorState(
            message: '体重记录读取失败',
            onRetry: () => ref.invalidate(weightListProvider),
          ),
        );
      case DataCenterModule.notes:
        final async = ref.watch(notesListProvider);
        return async.when(
          data: (DataCenterRead<List<Note>> read) {
            if (read.failed) {
              // ⚠️ 读失败不开放新增（不许基于未知库覆盖写入，§4.2 / NOTE-AC-05）。
              return DataCenterErrorState(
                message: read.error!,
                onRetry: () => reloadStorageAndRefresh(ref, <ProviderOrFamily>[
                  notesListProvider,
                ]),
              );
            }
            final all = read.value!;
            final query = _notesQuery;
            final tagFilter = _notesTagFilter;
            final timeFilter = _notesTimeFilter;
            final now = coreNow();
            // ⚠️ P1-6：关键词 / 标签 / 时间三者叠加；关键词口径与对话
            //   `notes.query` 同一份（`Note.matchesQuery`）。
            final notes = all
                .where(
                  (Note note) =>
                      (tagFilter.isEmpty || note.tags.contains(tagFilter)) &&
                      _matchesNoteTime(note, timeFilter, now) &&
                      note.matchesQuery(query),
                )
                .toList();
            final rows = notes.map(noteRow).toList();
            return _buildRows(
              context,
              tokens,
              listHeight,
              rows,
              '还没有笔记记录',
              header: all.isEmpty
                  ? null
                  : _stats(tokens, [
                      ('笔记', '${all.length}条'),
                      (
                        '今天',
                        '${all.where((note) => _matchesNoteTime(note, 'today', now)).length}条',
                      ),
                      (
                        '有标签',
                        '${all.where((note) => note.tags.isNotEmpty).length}条',
                      ),
                    ]),
            );
          },
          loading: () => const DataCenterSkeleton(),
          error: (Object error, StackTrace stack) => DataCenterErrorState(
            message: '笔记读取失败',
            onRetry: () => ref.invalidate(notesListProvider),
          ),
        );
      case DataCenterModule.habits:
        final async = ref.watch(habitsListProvider);
        return async.when(
          skipLoadingOnReload: true,
          data: (DataCenterRead<HabitsListData> read) {
            if (read.failed) {
              return DataCenterErrorState(
                message: read.error!,
                onRetry: () => reloadStorageAndRefresh(ref, <ProviderOrFamily>[
                  habitsListProvider,
                ]),
              );
            }
            final data = read.value!;
            if (_history && data.habits.isNotEmpty) {
              final grouped = <String, List<CheckIn>>{};
              for (final check in data.checkins) {
                (grouped[check.habitId] ??= []).add(check);
              }
              return SizedBox(
                height: listHeight + 116,
                child: ListView.builder(
                  itemCount: data.habits.length,
                  itemBuilder: (context, index) {
                    final habit = data.habits[index];
                    return Column(
                      children: [
                        Text(habit.name),
                        HabitHistoryCalendar(
                          key: ValueKey(habit.id),
                          habitId: habit.id,
                          createdAtLocalDay: habit.createdAtLocalDay,
                          checkins: habitCheckinMaps(
                            grouped[habit.id] ?? const [],
                          ),
                          todayKey: data.todayKey,
                        ),
                      ],
                    );
                  },
                ),
              );
            }
            final progress = HabitProgress(data.checkins, data.todayKey);
            final rows = [
              for (final habit in data.habits)
                habitRow(
                  habit,
                  data.checkins,
                  data.todayKey,
                  progress: progress,
                ),
            ];
            final completed = progress.checkedCount;
            final month = data.todayKey.substring(0, 7);
            final count = data.checkins
                .where((c) => c.dateKey.startsWith(month))
                .length;
            return _buildRows(
              context,
              tokens,
              listHeight,
              rows,
              '还没有习惯记录',
              header: rows.isEmpty
                  ? null
                  : _stats(tokens, [
                      ('完成', '$completed/${rows.length}'),
                      (
                        '连续',
                        '${rows.fold<int>(0, (max, row) => row.streak > max ? row.streak : max)}天',
                      ),
                      ('月打卡', '$count次'),
                    ]),
            );
          },
          loading: () => const DataCenterSkeleton(),
          error: (Object error, StackTrace stack) => DataCenterErrorState(
            message: '习惯读取失败',
            onRetry: () => ref.invalidate(habitsListProvider),
          ),
        );
      case DataCenterModule.schedule:
        final async = ref.watch(scheduleListProvider);
        return async.when(
          data: (DataCenterRead<List<ScheduleEvent>> read) {
            if (read.failed) {
              // ⚠️ 读失败不开放新增（不许基于未知库覆盖写入，§4.2 / NOTE-AC-05）。
              return DataCenterErrorState(
                message: read.error!,
                onRetry: () => reloadStorageAndRefresh(ref, <ProviderOrFamily>[
                  scheduleListProvider,
                ]),
              );
            }
            final all = read.value!;
            final query = _scheduleQuery;
            final now = (widget.clock ?? coreToday)();
            final from = coreToIso(now);
            final weekEnd = coreToIso(coreAddDays(now, 6));
            final to = _range == '未来 7 天' ? weekEnd : from;
            final events = all.where((event) {
              if (_place != null && event.location != _place) return false;
              if (query.isNotEmpty &&
                  !event.title.contains(query) &&
                  !(event.location?.contains(query) ?? false) &&
                  !event.note.contains(query)) {
                return false;
              }
              return _range == '全部' || scheduleInDateRange(event, from, to);
            });
            final rows = events.map(scheduleRow).toList();
            return _buildRows(
              context,
              tokens,
              listHeight,
              rows,
              '还没有日程记录',
              header: all.isEmpty
                  ? null
                  : _stats(tokens, [
                      (
                        '今天',
                        '${all.where((event) => scheduleInDateRange(event, from, from)).length}项',
                      ),
                      (
                        '7天',
                        '${all.where((event) => scheduleInDateRange(event, from, weekEnd)).length}项',
                      ),
                      (
                        '关联',
                        '${all.where((event) => event.linkedTodoId != null || event.linkedExpiryId != null).length}项',
                      ),
                    ]),
            );
          },
          loading: () => const DataCenterSkeleton(),
          error: (Object error, StackTrace stack) => DataCenterErrorState(
            message: '日程读取失败',
            onRetry: () => ref.invalidate(scheduleListProvider),
          ),
        );
      case DataCenterModule.sleep:
        final async = ref.watch(sleepListProvider);
        return async.when(
          data: (DataCenterRead<SleepListData> read) {
            if (read.failed) {
              return DataCenterErrorState(
                message: read.error!,
                onRetry: () => reloadStorageAndRefresh(ref, <ProviderOrFamily>[
                  sleepListProvider,
                ]),
              );
            }
            final data = read.value!;

            final rows = _filterHealthEntries(
              data.entries,
              (SleepEntry entry) => entry.dateKey,
            ).map(sleepRow).toList();
            final now = _listNow;
            final start = _dateKey(coreAddDays(now, -6));
            final end = _dateKey(now);
            final recent = data.entries
                .where(
                  (e) =>
                      e.dateKey.compareTo(start) >= 0 &&
                      e.dateKey.compareTo(end) <= 0,
                )
                .toList();
            final average = recent.isEmpty
                ? '—'
                : sleepFormatDuration(
                    (recent.fold<int>(0, (sum, e) => sum + e.minutes) /
                            recent.length)
                        .round(),
                  );
            return _buildRows(
              context,
              tokens,
              listHeight,
              rows,
              '还没有睡眠记录',
              header: rows.isEmpty
                  ? null
                  : _stats(tokens, [
                      ('最近', rows.first.title),
                      ('7天均值', average),
                      ('记录', '${rows.length}条'),
                    ]),
            );
          },
          loading: () => const DataCenterSkeleton(),
          error: (Object error, StackTrace stack) => DataCenterErrorState(
            message: '睡眠记录读取失败',
            onRetry: () => ref.invalidate(sleepListProvider),
          ),
        );
    }
  }

  /// 习惯行尾打卡钮（**图标按钮**；用户 2026-12-07 决定「行尾图标按钮」）。
  ///
  /// 形态：未打卡 = 空心圆（只有描边、里面无对勾）；已打卡 = 主题色
  /// （`blue`）填充的圆 + 白勾。画法沿用 [DataCenterCheckCircle] 的完成态
  /// （24 视觉圈 / 1.8 描边 / 14 对勾，见 data_center_widgets.dart:101）。
  /// 图标上没有文字 → 状态标签交给长按 [Tooltip] 与读屏标签。
  Widget? _habitAction(DataCenterRow row) {
    if (widget.module != DataCenterModule.habits) return null;
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final busy = _habitActionId == row.id;
    // 同一时刻只放行一个写请求（另一行在途 / 列表刷新中同样先不放行）。
    final unavailable =
        _habitActionId != null || ref.watch(habitsListProvider).isLoading;
    final done = row.checkDone == true;
    final label = busy
        ? '保存中…'
        : done
        ? '撤销打卡'
        : '打卡';
    // 同一列表里多个打卡钮读起来一模一样 → 读屏标签带上习惯名（保存中仍
    // 读「保存中…」）。
    final semanticLabel = busy ? label : '给「${row.title}」$label';
    return GestureDetector(
      // 不可用时按钮本体是禁用态（读屏读作不可用），但禁用的按钮不认领
      // 点击 → 点击会落到行本身（InkWell）打开详情页。这里在按钮位置认领
      // 点击但不做事：不发起第二次写入，也不误开详情页。
      // `excludeFromSemantics` 让读屏仍只听到按钮自身的「保存中… / 不可用」。
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: unavailable ? _absorbTap : null,
      child: Semantics(
        // 自成节点：默认会并进整行，读屏会把行文案和按钮名连起来念。
        // `excludeSemantics` 丢掉里面 InkWell / Tooltip 各自的语义，读屏只
        // 读到这一颗按钮自己的名称、可用状态与一个点击动作。
        container: true,
        excludeSemantics: true,
        button: true,
        enabled: !unavailable,
        label: semanticLabel,
        onTap: unavailable ? null : () => _toggleHabitInline(row),
        child: Tooltip(
          // 图标无文字：长按提示就是当前状态标签，保存中也切到「保存中…」。
          // 读屏名称由上面 Semantics 的 label 承担，且那颗节点
          // `excludeSemantics` 不收子树语义 → 提示不会重复进语义树；这里不设
          // `excludeFromSemantics`（那会把 RawTooltip.semanticsTooltip 置空，
          // 标准 find.byTooltip 就找不到这条提示，测试无从钉住提示文字）。
          message: label,
          child: InkWell(
            key: Key('dc-habit-action-${row.id}'),
            onTap: unavailable ? null : () => _toggleHabitInline(row),
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: 44, // 热区 ≥44×44（design-spec §7.1）。
              height: 44,
              child: Center(
                child: Container(
                  key: Key('dc-habit-check-${row.id}'),
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    // 已打卡 = 主题蓝实底 + 勾；未打卡 = 只有描边（空心圆）。
                    color: done ? tokens.color('blue') : null,
                    border: done
                        ? null
                        : Border.all(color: tokens.color('faint'), width: 1.8),
                  ),
                  child: done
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

  /// 动作不可用期间认领按钮位置的点击，但不做任何事。
  static void _absorbTap() {
    // 有意为空：只为让点击停在按钮位置（见 [_habitAction]）。
  }

  DataCenterRow _expiryRowFor(
    ExpiryRecord record,
    String? date,
    DateTime today,
    ExpiryStatus state,
  ) {
    final days = state == ExpiryStatus.invalid
        ? null
        : daysBetween(today, parseIsoDate(date)!);
    final relative = switch (days) {
      null => date == null ? '未定期' : '日期无效',
      0 => '今天到期',
      1 => '明天到期',
      < 0 => '已过期 ${-days} 天',
      _ => '$days 天后到期',
    };
    final value = record.handledAt != null
        ? '已处理'
        : record.ackAt != null
        ? '先别提醒'
        : days == null
        ? '—'
        : '$days 天';
    return DataCenterRow(
      id: record.id,
      thumbnail: record.images.firstOrNull,
      title: record.name,
      subtitle: '${record.categoryName} · $relative',
      value: value,
      danger: record.handledAt == null && state == ExpiryStatus.expired,
    );
  }

  Widget _stats(AppTokenSet tokens, List<(String, String)> stats) =>
      DataCenterCard(
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        borderRadius: BorderRadius.circular(13),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              for (final (index, stat) in stats.indexed) ...[
                if (index > 0)
                  Container(height: 16, width: 1, color: tokens.color('line')),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      text: '${stat.$1} ',
                      children: [
                        TextSpan(
                          text: stat.$2,
                          style: TextStyle(
                            color: tokens.color('text'),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.55,
                      color: tokens.color('sub'),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ],
          ),
        ),
      );

  Widget _buildRows(
    BuildContext context,
    AppTokenSet tokens,
    double listHeight,
    List<DataCenterRow> rows,
    String emptyText, {
    VoidCallback? Function(DataCenterRow row)? onRowCheck,
    Widget? header,
  }) {
    if (rows.isEmpty) {
      final filtered = _hasFilter();
      return Column(
        key: const Key('dc-empty'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?header,
          DataCenterCard(
            margin: const EdgeInsets.symmetric(horizontal: 14),
            child: Container(
              alignment: Alignment.center,
              constraints: const BoxConstraints(minHeight: 120),
              padding: const EdgeInsets.all(12),
              child: Text(
                filtered ? '这个条件下没有记录' : emptyText,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: tokens.color('text'),
                ),
              ),
            ),
          ),
          _actions(tokens, hasRows: false, filtered: filtered),
        ],
      );
    }
    final settings = ref.watch(recordListSettingsProvider);
    // 改页大小或切分页开关 → 回第一页（原型：切模式 / 改行数回第一页）。
    if (_appliedListSettings != settings) {
      if (_appliedListSettings != null) _pageIndex = 0;
      _appliedListSettings = settings;
    }
    final totalPages = _totalPages(rows.length, settings.rowsPerPage);
    // 总数变少（例如删掉末页最后一条）→ 页索引自动落回上一有效页。
    final pageIndex = _pageIndex.clamp(0, totalPages - 1);
    _pageIndex = pageIndex;
    final visible = settings.paginated
        ? rows.sublist(
            pageIndex * settings.rowsPerPage,
            (pageIndex * settings.rowsPerPage + settings.rowsPerPage) >
                    rows.length
                ? rows.length
                : pageIndex * settings.rowsPerPage + settings.rowsPerPage,
          )
        : rows;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?header,
        DataCenterCard(
          margin: const EdgeInsets.symmetric(horizontal: 14),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: ColoredBox(
                    color: tokens.color('bg'),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: listHeight),
                      child: ListView.builder(
                        key: const Key('data-center-list'),
                        controller: _scrollController,
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        itemCount: visible.length,
                        itemBuilder: (context, index) => _listItem(
                          context,
                          tokens,
                          visible,
                          index,
                          onRowCheck,
                        ),
                      ),
                    ),
                  ),
                ),
                if (settings.paginated && totalPages > 1)
                  _buildPager(tokens, pageIndex, totalPages),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    settings.paginated
                        ? '第 ${pageIndex + 1}/$totalPages 页 · 共 ${rows.length} 条'
                        : '共 ${rows.length} 条',
                    key: const Key('dc-list-count'),
                    style: TextStyle(fontSize: 11, color: tokens.color('sub')),
                  ),
                ),
              ],
            ),
          ),
        ),
        _actions(tokens, hasRows: true),
      ],
    );
  }

  Widget _buildPager(AppTokenSet tokens, int pageIndex, int totalPages) {
    Widget pageButton({
      required String key,
      required String label,
      required bool enabled,
      required VoidCallback onTap,
    }) {
      return FilledButton.tonal(
        key: Key(key),
        onPressed: enabled ? onTap : null,
        style: FilledButton.styleFrom(
          minimumSize: const Size(88, 44),
          backgroundColor: enabled
              ? tokens.color('blue-bg')
              : tokens.color('block'),
          foregroundColor: enabled
              ? tokens.color('blue-d')
              : tokens.color('sub'),
        ),
        child: Text(label),
      );
    }

    // ⚠️ 用 Wrap 而不是 Row：320dp + 2 倍字号时「上一页 / 当前页 / 下一页」
    //   一行放不下会直接溢出（不是省略号），换行比截断页码更可读。
    return Wrap(
      key: const Key('dc-pager'),
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sp3,
      runSpacing: AppSpacing.sp2,
      children: <Widget>[
        pageButton(
          key: 'dc-page-prev',
          label: '上一页',
          enabled: pageIndex > 0,
          onTap: () => _goToPage(pageIndex - 1),
        ),
        Text(
          '第 ${pageIndex + 1} / $totalPages 页',
          style: TextStyle(
            fontSize: AppFontScale.bodySmall.size,
            color: tokens.color('text'),
          ),
        ),
        pageButton(
          key: 'dc-page-next',
          label: '下一页',
          enabled: pageIndex < totalPages - 1,
          onTap: () => _goToPage(pageIndex + 1),
        ),
      ],
    );
  }

  /// 翻到指定页（**退回列表顶部**，避免停在上一页的滚动位置）。
  void _goToPage(int index) {
    _swipedRowId.value = null;
    setState(() => _pageIndex = index < 0 ? 0 : index);
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  /// 单个列表项：体重（带日期分组）= 组标题 + 独立一张卡；其余模块 =
  /// **一张连续白卡**（首行上圆角、末行下圆角、行间 inset 分隔线）。
  Widget _listItem(
    BuildContext context,
    AppTokenSet tokens,
    List<DataCenterRow> visible,
    int index,
    VoidCallback? Function(DataCenterRow row)? onRowCheck,
  ) {
    final row = visible[index];
    void openDetail() => Navigator.of(context).push(
      IslandRoute<void>(
        builder: (BuildContext context) =>
            ModuleDetailPage(module: widget.module, id: row.id),
      ),
    );
    const radius = Radius.circular(12);
    final last = index == visible.length - 1;
    final trailingAction = _habitAction(row);
    final onCheck = onRowCheck?.call(row);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (row.groupLabel != null) DataCenterGroupLabel(text: row.groupLabel!),
        ValueListenableBuilder<String?>(
          valueListenable: _swipedRowId,
          builder: (_, openId, _) => DataCenterSwipeDeleteRow(
            key: ValueKey<String>('dc-swipe-row-${row.id}'),
            id: row.id,
            label: row.title,
            open: openId == row.id,
            enabled: _deletingRowId == null,
            borderRadius: BorderRadius.vertical(
              top: index == 0 ? radius : Radius.zero,
              bottom: last ? radius : Radius.zero,
            ),
            onOpenChanged: (open) {
              if (open || _swipedRowId.value == row.id) {
                _swipedRowId.value = open ? row.id : null;
              }
            },
            onEdit: () => _openForm(context, id: row.id),
            onDelete: () => _deleteRow(row),
            rowBuilder: (hideTrailing) => DataCenterRowTile(
              icon: widget.module.iconKey,
              row: row,
              onTap: openDetail,
              onCheck: onCheck,
              trailingAction: trailingAction,
              hideTrailing: hideTrailing,
            ),
          ),
        ),
        if (!last)
          Container(
            height: 1,
            margin: const EdgeInsets.symmetric(horizontal: 7),
            color: tokens.color('line'),
          ),
      ],
    );
  }

  bool _hasFilter() {
    switch (widget.module) {
      case DataCenterModule.expiry:
        return _expiryFilter.status != null ||
            _expiryFilter.categoryId.isNotEmpty ||
            _expiryFilter.keyword.isNotEmpty;
      case DataCenterModule.ledger:
        return _ledgerFilter.dateKey.isNotEmpty ||
            _ledgerFilter.monthKey.isNotEmpty ||
            _ledgerFilter.direction != null ||
            _ledgerFilter.categoryId.isNotEmpty;
      case DataCenterModule.todo:
        return _todoFilter.segment != 'today';
      case DataCenterModule.weight:
        return _healthTimeFilter != 'all';
      case DataCenterModule.sleep:
        return _healthTimeFilter != 'all';
      case DataCenterModule.notes:
        return _notesQuery.isNotEmpty ||
            _notesTagFilter.isNotEmpty ||
            _notesTimeFilter != 'all';
      case DataCenterModule.habits:
        return false;
      case DataCenterModule.schedule:
        return _scheduleQuery.isNotEmpty || _place != null || _range != '全部';
    }
  }

  /// 清除筛选。
  void _clearFilter() {
    if (widget.module == DataCenterModule.ledger) {
      _updateLedgerFilter(const LedgerFilter());
      return;
    }
    setState(() {
      switch (widget.module) {
        case DataCenterModule.expiry:
          _expiryFilter = const ExpiryFilter();
          _searchController.clear();
          break;
        case DataCenterModule.ledger:
          _ledgerFilter = const LedgerFilter();
          break;
        case DataCenterModule.todo:
          _todoFilter = const TodoFilter();
          break;
        case DataCenterModule.weight:
          _healthTimeFilter = 'all';
          break;
        case DataCenterModule.sleep:
          _healthTimeFilter = 'all';
          break;
        case DataCenterModule.notes:
          _notesQuery = '';
          _notesTagFilter = '';
          _notesTimeFilter = 'all';
          _notesSearchController.clear();
          break;
        case DataCenterModule.habits:
          break;
        case DataCenterModule.schedule:
          _scheduleQuery = '';
          _place = null;
          _range = '全部';
          _scheduleSearchController.clear();
          break;
      }
      _pageIndex = 0;
    });
  }

  // ── 分类管理（AD-037 / 批 11 · S11-5） ──────────────────────────────────

  /// 打开「管理分类」整页（dc-category 镜头：返回 + 标题 +「完成」）；
  /// 关闭后**对账筛选**——当前分类筛选若已不在分类列表里（被删）→
  /// 回「全部分类」（不让筛选停在幽灵 id 上）。
  Future<void> _openCategoryManager(BuildContext context) async {
    _categoryManageFocusNode.requestFocus();
    await Navigator.of(context).push(
      IslandRoute<void>(
        builder: (BuildContext context) => const _CategoryManagePage(),
      ),
    );
    if (_categoryManageFocusNode.canRequestFocus && mounted) {
      _categoryManageFocusNode.requestFocus();
    }
    if (!mounted) return;
    final categories =
        ref.read(expiryCategoriesProvider).value?.value ??
        const <ExpiryCategory>[];
    final selected = _expiryFilter.categoryId;
    if (selected.isNotEmpty &&
        !categories.any((ExpiryCategory c) => c.id == selected)) {
      setState(() {
        _expiryFilter = ExpiryFilter(
          status: _expiryFilter.status,
          keyword: _expiryFilter.keyword,
        );
        _pageIndex = 0;
      });
    }
  }

  /// 打开「管理标签」整页（P1-6；复用分类管理模式）；
  /// 关闭后**对账筛选**——当前标签筛选若已不在标签列表里（被删 / 改名）→
  /// 回「全部标签」（不让筛选停在幽灵标签上）。
  Future<void> _openNoteTagManager(BuildContext context) async {
    _noteTagManageFocusNode.requestFocus();
    await Navigator.of(context).push(
      IslandRoute<void>(
        builder: (BuildContext context) => const _NoteTagManagePage(),
      ),
    );
    if (_noteTagManageFocusNode.canRequestFocus && mounted) {
      _noteTagManageFocusNode.requestFocus();
    }
    if (!mounted) return;
    final selected = _notesTagFilter;
    if (selected.isEmpty) return;
    final read = ref.read(notesListProvider).value;
    final tags = <String>{
      for (final note in read?.value ?? const <Note>[]) ...note.tags,
    };
    if (!tags.contains(selected)) {
      setState(() {
        _notesTagFilter = '';
        _pageIndex = 0;
      });
    }
  }
}

/// 「管理分类」整页（dc-category 镜头：返回 + 标题 +「完成」；AD-037 /
/// 批 11 · S11-5）。
///
/// 口径（克制，DISPATCH §S11-5）：只做**新增 / 改名 / 删除**三动作，
/// 不做归档模型、不做排序拖拽；
/// · 命名校验只在仓储一份（trim / 1–10 字 / 不重名；`PersistedExpiryRepository`
///   抛 [ToolWriteException] → 文案原样透传，两入口同因 AUX-AC-31）；
/// · 删除 = **先挡默认分类、再清物后删类**：默认分类不给改名 / 删除链接、
///   就地标「· 默认分类不可删除」（dc-category 镜头；仓储判据仍是权威），
///   其余分类把该分类下物品（含已处理 / 先别提醒）逐条置空 `cat`
///   （走既有仓储 update）后再删分类——物品保留、归类改「未分类」，
///   **不删物**；中途失败则删类被既有校验拒绝（该分类下还有物品），
///   不产生悬空物品；
/// · 每行「N 件」计数取自 `expiryListProvider`（含已处理 / 先别提醒——
///   它们同样保留置空，与删除确认范围同一口径）；
/// · 「新增分类」入口保留（AD-037）；
/// · 强确认文案写明对象与连带范围（design-spec §2.5，不泛「确定」）。
class _CategoryManagePage extends ConsumerStatefulWidget {
  const _CategoryManagePage();

  @override
  ConsumerState<_CategoryManagePage> createState() =>
      _CategoryManagePageState();
}

class _CategoryManagePageState extends ConsumerState<_CategoryManagePage> {
  /// 操作失败的就地报错（页面不关，输入 / 列表保留）。
  String? _errorText;

  /// 「完成」入口焦点，用于新增 / 改名对话框关闭后归还焦点。
  final FocusNode _managerReturnFocusNode = FocusNode(
    debugLabel: 'category-manager-entry',
  );

  @override
  void dispose() {
    _managerReturnFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    // ⚠️ 页面内容 watch 分类 / 列表 provider：新增 / 改名 / 删除落库后由
    //   域版本信号（D-B7-02）驱动重算，行与计数**自动跟随**。
    final read = ref.watch(expiryCategoriesProvider).value;
    final categories = read?.value ?? const <ExpiryCategory>[];
    final records =
        ref.watch(expiryListProvider).value?.value?.records ??
        const <ExpiryRecord>[];
    final countsByCategory = <String, int>{};
    for (final record in records) {
      countsByCategory[record.categoryId] =
          (countsByCategory[record.categoryId] ?? 0) + 1;
    }
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: DataCenterAppBar(
        title: '物品分类',
        actions: <Widget>[
          TextButton(
            key: const Key('dc-category-done'),
            focusNode: _managerReturnFocusNode,
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(),
            style: TextButton.styleFrom(
              foregroundColor: tokens.color('blue-d'),
              minimumSize: const Size(44, 44),
            ),
            child: const Text('完成'),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sp4,
            AppSpacing.sp2,
            AppSpacing.sp4,
            AppSpacing.sp8,
          ),
          children: <Widget>[
            // dc-category 镜头提示行（.hint 14px `sub`）。
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 2, 4, AppSpacing.sp3),
              child: Text(
                '删除分类前要把该分类下的物品迁到另一个分类；'
                '分类下没有物品时可直接删除。',
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  color: tokens.color('sub'),
                ),
              ),
            ),
            if (read == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.sp3),
                child: Text('分类读取中…'),
              )
            else if (read.failed) ...<Widget>[Text(read.error!)] else
              DataCenterCard(
                margin: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        '分类列表',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    for (var i = 0; i < categories.length; i++) ...<Widget>[
                      if (i > 0)
                        Container(
                          height: 1,
                          margin: const EdgeInsets.only(
                            left: 12,
                            right: AppSpacing.sp4,
                          ),
                          color: tokens.color('line'),
                        ),
                      _categoryRow(
                        tokens,
                        categories[i],
                        countsByCategory[categories[i].id] ?? 0,
                      ),
                    ],
                  ],
                ),
              ),
            if (_errorText != null) ...<Widget>[
              const SizedBox(height: AppSpacing.sp2),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sp2),
                decoration: BoxDecoration(
                  color: tokens.color('danger-bg'),
                  borderRadius: BorderRadius.all(tokens.radius('r-sm')),
                ),
                child: Text(
                  _errorText!,
                  style: TextStyle(
                    fontSize: AppFontScale.bodySmall.size,
                    color: tokens.color('danger'),
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.sp2),
            Center(
              child: TextButton(
                key: const Key('dc-category-add'),
                onPressed: () => _showNameDialog(
                  title: '新增分类',
                  helper: '1–10 个字，不与现有分类重名。',
                  confirmLabel: '新增',
                  action: (String name) =>
                      ref.read(expiryRepositoryProvider).addCategory(name),
                ),
                style: recordActionStyle(tokens, primary: true),
                child: const Text('新增分类'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 单个分类行（dc-category：tag 线性图标 + 名称 + 「N 件」小字 +
  /// 改名 / 删除链接；默认分类不给链接、就地标「· 默认分类不可删除」）。
  Widget _categoryRow(AppTokenSet tokens, ExpiryCategory category, int count) {
    final isDefault = _isDefaultCategory(category.id);
    final small = isDefault ? '$count 件 · 默认分类不可删除' : '$count 件';
    return ConstrainedBox(
      key: Key('dc-category-row-${category.id}'),
      constraints: const BoxConstraints(minHeight: 58),
      child: Row(
        children: <Widget>[
          const SizedBox(width: AppSpacing.sp3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  category.name,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    height: AppFontScale.rowTitle.lineHeight,
                    color: tokens.color('text'),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  small,
                  style: TextStyle(
                    fontSize: AppFontScale.micro.size,
                    color: tokens.color('sub'),
                  ),
                ),
              ],
            ),
          ),
          if (!isDefault) ...<Widget>[
            TextButton(
              onPressed: () => _showNameDialog(
                title: '重命名分类「${category.name}」',
                initial: category.name,
                confirmLabel: '保存',
                action: (String name) => ref
                    .read(expiryRepositoryProvider)
                    .renameCategory(category.id, name),
              ),
              style: recordActionStyle(tokens),
              child: const Text('改名'),
            ),
            TextButton(
              onPressed: () => _delete(category),
              style: recordActionStyle(tokens, danger: true),
              child: const Text('删除'),
            ),
            const SizedBox(width: AppSpacing.sp2),
          ] else
            const SizedBox(width: AppSpacing.sp4),
        ],
      ),
    );
  }

  /// 新增 / 改名的输入弹层（校验只在仓储一份：空输入禁用确认，
  /// 长度 / 重名由仓储抛错、就地显示，弹层不关、输入保留）。
  Future<void> _showNameDialog({
    required String title,
    String initial = '',
    String helper = '',
    required String confirmLabel,
    required Future<Object> Function(String name) action,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => _CategoryNameDialog(
        title: title,
        initial: initial,
        helper: helper,
        confirmLabel: confirmLabel,
        action: action,
      ),
    );
    if (_managerReturnFocusNode.canRequestFocus && mounted) {
      _managerReturnFocusNode.requestFocus();
    }
    if (ok == true && mounted) {
      setState(() {
        _errorText = null;
      });
    }
  }

  /// 删除一个分类：**先清物后删类**（物品保留、`cat` 置空 → 显示「未分类」）。
  ///
  /// 连带说明的数据源 = 该分类下的物品数（含已处理 / 先别提醒——它们同样
  /// 保留置空）；物品读不出来就**不删**（顺序保证：清不干净时既有校验会
  /// 拒绝删类，不会留下悬空物品）。
  Future<void> _delete(ExpiryCategory category) async {
    // ⚠️ **默认分类先挡在确认之前**（沿用 L1 `canDeleteCategory` 的 `def`
    //   口径）：否则「先清物后删类」会在默认分类上**先置空物品、再被仓储
    //   拒绝**——失败的操作还改了数据。这里只读 `def` 标记做前置挡板，
    //   仓储判据仍是权威（重复拒绝无害）；`getDB()` 直读的先例 = 控制器读
    //   `threshold`（data_center_controller.dart 物品列表）。
    if (_isDefaultCategory(category.id)) {
      setState(() {
        _errorText = '默认分类不可删除';
      });
      return;
    }
    List<ExpiryRecord> inCategory;
    try {
      final list = await ref.read(expiryListProvider.future);
      if (list.failed) throw StateError(list.error ?? '读取失败');
      inCategory = list.value!.records
          .where((ExpiryRecord record) => record.categoryId == category.id)
          .toList();
    } on Object {
      if (!mounted) return;
      setState(() {
        _errorText = '物品数据读不出来，暂不能删这个分类。';
      });
      return;
    }
    if (!mounted) return;
    // 原型 `items-category-delete-confirm`：分类下有物品时**先指定迁入分类**，
    // 未指定就拦在确认之前（零写入）；没有可迁入的分类同样拦。
    String? moveToCategoryId;
    String? moveToName;
    if (inCategory.isNotEmpty) {
      final allCategories =
          ref.read(expiryCategoriesProvider).value?.value ??
          const <ExpiryCategory>[];
      final others = allCategories
          .where((ExpiryCategory item) => item.id != category.id)
          .toList();
      if (others.isEmpty) {
        setState(() {
          _errorText = '没有可迁入的分类，请先新建一个分类再删除。';
        });
        return;
      }
      moveToCategoryId = await showDialog<String>(
        context: context,
        builder: (BuildContext dialogContext) => _CategoryMigrateDialog(
          categoryName: category.name,
          itemCount: inCategory.length,
          options: others,
        ),
      );
      if (moveToCategoryId == null) {
        // 没迁入目标（取消 / 系统返回）→ 整个删除流程停在这里，数据零改动。
        if (mounted) setState(() => _errorText = null);
        return;
      }
      for (final option in others) {
        if (option.id == moveToCategoryId) moveToName = option.name;
      }
    }
    if (!mounted) return;
    final allowed = await showStrongConfirm(
      context,
      title: '删除「${category.name}」？',
      scopeLines: <String>[
        '将删除分类「${category.name}」。',
        inCategory.isEmpty
            ? '分类下当前没有物品。'
            : '分类下的 ${inCategory.length} 件物品会迁到「${moveToName ?? moveToCategoryId}」'
                  '，物品本身不删除。',
        '此操作不可撤销。',
      ],
      confirmLabel: '删除这个分类',
      confirmButtonKey: const Key('dc-category-delete-confirm'),
    );
    if (allowed != true) return;
    try {
      final repo = ref.read(expiryRepositoryProvider);
      final outcome = await ExpiryCommands(repo).deleteCategory(
        categoryId: category.id,
        moveToCategoryId: moveToCategoryId,
      );
      if (!outcome.ok) {
        if (outcome.reason == 'category_delete_rollback_incomplete') {
          throw const _CategoryDeleteRollbackIncomplete();
        }
        throw StateError(outcome.reason);
      }
      if (!mounted) return;
      setState(() {
        _errorText = null;
      });
    } on ToolWriteException catch (error) {
      // ⚠️ AD-041③：删除分类是**单一提交边界**（置空与删类同一次提交）——
      //    失败即整体未提交，不再有「已将 N 件改为未分类」的部分成功文案。
      if (!mounted) return;
      setState(() {
        _errorText = '分类没删掉，本次没有改动任何物品：${error.reason}';
      });
    } on ToolReadException {
      if (!mounted) return;
      setState(() {
        _errorText = '数据读不出来，这次没有改动任何数据。';
      });
    } on _CategoryDeleteRollbackIncomplete {
      if (!mounted) return;
      setState(() {
        _errorText = '分类删除失败，回滚未完整完成，请检查数据。';
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        // 命令返回失败（含并发删除 / 已不存在的分类）同样不改任何物品。
        _errorText = '这个分类没能删掉，本次没有改动任何物品。';
      });
    }
  }

  /// 分类是否默认（`def == true`；**只读标记**，不复制仓储的删除判据）。
  bool _isDefaultCategory(String id) {
    final categories = getDB()?['categories'];
    if (categories is! List) return false;
    for (final raw in categories) {
      if (raw is Map && raw['id'] == id) return raw['def'] == true;
    }
    return false;
  }
}

/// 删除分类前的**迁入目标选择**（原型 `items-category-delete-confirm`）。
///
/// 口径：只在分类下有物品时出现；**不选就不能确认**（确认按钮禁用），
/// 取消 / 系统返回返回 null → 调用方停在删除之前，数据零改动。
class _CategoryMigrateDialog extends StatefulWidget {
  const _CategoryMigrateDialog({
    required this.categoryName,
    required this.itemCount,
    required this.options,
  });

  /// 将被删除的分类名。
  final String categoryName;

  /// 该分类下的物品数（迁入范围）。
  final int itemCount;

  /// 可选迁入分类（已排除被删的那个）。
  final List<ExpiryCategory> options;

  @override
  State<_CategoryMigrateDialog> createState() => _CategoryMigrateDialogState();
}

class _CategoryMigrateDialogState extends State<_CategoryMigrateDialog> {
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return AlertDialog(
      backgroundColor: tokens.color('card'),
      title: const Text('迁入哪个分类？'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              '删除「${widget.categoryName}」前，把 ${widget.itemCount} 件物品'
              '迁到下面一个分类。未选择时不能删除。',
              key: const Key('dc-category-migrate-hint'),
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                color: tokens.color('sub'),
              ),
            ),
            const SizedBox(height: AppSpacing.sp2),
            for (final option in widget.options)
              InkWell(
                key: Key('dc-category-migrate-${option.id}'),
                onTap: () => setState(() => _selected = option.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sp2),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        _selected == option.id
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                        size: 20,
                        color: _selected == option.id
                            ? tokens.color('blue')
                            : tokens.color('sub'),
                      ),
                      const SizedBox(width: AppSpacing.sp2),
                      Expanded(child: Text(option.name)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('dc-category-migrate-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          key: const Key('dc-category-migrate-confirm'),
          onPressed: _selected == null
              ? null
              : () => Navigator.of(context).pop(_selected),
          child: const Text('继续删除'),
        ),
      ],
    );
  }
}

/// 「管理标签」整页（P1-6；复用物品分类的管理模式）。
///
/// 口径（克制，与 `_CategoryManagePage` 同形）：只做**改名 / 删除**两动作，
/// 不做新增（标签只在笔记编辑页产生，见模块表单页；这里只整理已有标签）；
/// · 命名校验只在命令层一份（trim / 1–10 字 / 不重名；`NotesCommands`
///   返回失败码 → 文案经 `notesReasonText` 透传，两入口同因 AUX-AC-31）；
/// · 删除 = **只摘标签、不删笔记**：该标签从全部带它的笔记上摘掉，笔记
///   保留；中途失败则整次未提交，不产生半摘标签；
/// · 每行「N 条」计数取自 `notesListProvider`；
/// · 强确认文案写明对象与连带范围（design-spec §2.5，不泛「确定」）。
class _NoteTagManagePage extends ConsumerStatefulWidget {
  const _NoteTagManagePage();

  @override
  ConsumerState<_NoteTagManagePage> createState() => _NoteTagManagePageState();
}

class _NoteTagManagePageState extends ConsumerState<_NoteTagManagePage> {
  /// 操作失败的就地报错（页面不关，输入 / 列表保留）。
  String? _errorText;

  /// 「完成」入口焦点，用于改名对话框关闭后归还焦点。
  final FocusNode _managerReturnFocusNode = FocusNode(
    debugLabel: 'note-tag-manager-entry',
  );

  @override
  void dispose() {
    _managerReturnFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    // ⚠️ 页面内容 watch 笔记列表 provider：改名 / 删除落库后由
    //   域版本信号（D-B7-02）驱动重算，行与计数**自动跟随**。
    final read = ref.watch(notesListProvider).value;
    final counts = <String, int>{};
    for (final note in read?.value ?? const <Note>[]) {
      for (final tag in note.tags) {
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
    }
    final tags = counts.keys.toList()
      ..sort((String a, String b) {
        final byCount = counts[b]!.compareTo(counts[a]!);
        if (byCount != 0) return byCount;
        return a.compareTo(b);
      });
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: DataCenterAppBar(
        title: '笔记标签',
        actions: <Widget>[
          TextButton(
            key: const Key('dc-note-tag-done'),
            focusNode: _managerReturnFocusNode,
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(),
            style: TextButton.styleFrom(
              foregroundColor: tokens.color('blue-d'),
              minimumSize: const Size(44, 44),
            ),
            child: const Text('完成'),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sp4,
            AppSpacing.sp2,
            AppSpacing.sp4,
            AppSpacing.sp8,
          ),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 2, 4, AppSpacing.sp3),
              child: Text(
                '标签在笔记编辑页添加；这里可以改名或删除，删除后笔记保留，只是去掉这个标签。',
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  color: tokens.color('sub'),
                ),
              ),
            ),
            if (read == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.sp3),
                child: Text('标签读取中…'),
              )
            else if (read.failed) ...<Widget>[
              Text(read.error!),
            ] else if (tags.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.sp3),
                child: Text('还没有标签，去笔记里加一个吧。'),
              )
            else
              DataCenterCard(
                margin: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        '已有标签',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    for (var i = 0; i < tags.length; i++) ...<Widget>[
                      if (i > 0)
                        Container(
                          height: 1,
                          margin: const EdgeInsets.only(
                            left: 12,
                            right: AppSpacing.sp4,
                          ),
                          color: tokens.color('line'),
                        ),
                      _tagRow(tokens, tags[i], counts[tags[i]] ?? 0),
                    ],
                  ],
                ),
              ),
            if (_errorText != null) ...<Widget>[
              const SizedBox(height: AppSpacing.sp2),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sp2),
                decoration: BoxDecoration(
                  color: tokens.color('danger-bg'),
                  borderRadius: BorderRadius.all(tokens.radius('r-sm')),
                ),
                child: Text(
                  _errorText!,
                  style: TextStyle(
                    fontSize: AppFontScale.bodySmall.size,
                    color: tokens.color('danger'),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 单个标签行（tag 线性图标 + 名称 + 「N 条」小字 + 改名 / 删除链接）。
  Widget _tagRow(AppTokenSet tokens, String tag, int count) {
    return ConstrainedBox(
      key: Key('dc-note-tag-row-$tag'),
      constraints: const BoxConstraints(minHeight: 58),
      child: Row(
        children: <Widget>[
          const SizedBox(width: AppSpacing.sp3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  tag,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    height: AppFontScale.rowTitle.lineHeight,
                    color: tokens.color('text'),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$count 条',
                  style: TextStyle(
                    fontSize: AppFontScale.micro.size,
                    color: tokens.color('sub'),
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => _showNameDialog(
              title: '重命名标签「$tag」',
              initial: tag,
              helper: '1–10 个字，不与现有标签重名。',
              confirmLabel: '保存',
              action: (String name) async {
                // PA-0B-gap Q5：改名是批量改（带该标签的全部笔记换标签），
                // 执行前强确认（与删除同级；OV-6，每次改名前弹确认框）。
                // 用户取消 / 关闭 → 返回取消哨兵（_submit 关弹层、无错误）。
                if (!mounted) return kTagRenameCancelled;
                final allowed = await showStrongConfirm(
                  context,
                  title: '把标签「$tag」改名为「$name」？',
                  scopeLines: <String>[
                    '将把带这个标签的 $count 条笔记改用新标签「$name」，笔记正文不动。',
                    '此操作不可撤销。',
                  ],
                  confirmLabel: '改名',
                  confirmButtonKey: const Key('dc-note-tag-rename-confirm'),
                );
                if (allowed != true) return kTagRenameCancelled;
                final outcome = await ref
                    .read(notesCommandsProvider)
                    .renameTag(tag, name);
                if (!outcome.ok) {
                  throw ToolWriteException(notesReasonText(outcome.reason));
                }
                return outcome;
              },
            ),
            style: recordActionStyle(tokens),
            child: const Text('改名'),
          ),
          TextButton(
            onPressed: () => _delete(tag, count),
            style: recordActionStyle(tokens, danger: true),
            child: const Text('删除'),
          ),
          const SizedBox(width: AppSpacing.sp2),
        ],
      ),
    );
  }

  /// 改名的输入弹层（复用分类的 `_CategoryNameDialog`：校验只在命令层
  /// 一份，失败就地显示，弹层不关、输入保留）。
  Future<void> _showNameDialog({
    required String title,
    String initial = '',
    String helper = '',
    required String confirmLabel,
    required Future<Object> Function(String name) action,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => _CategoryNameDialog(
        title: title,
        initial: initial,
        helper: helper,
        hintText: '标签名',
        confirmLabel: confirmLabel,
        action: action,
      ),
    );
    if (_managerReturnFocusNode.canRequestFocus && mounted) {
      _managerReturnFocusNode.requestFocus();
    }
    if (ok == true && mounted) {
      setState(() {
        _errorText = null;
      });
    }
  }

  /// 删除一个标签：**只摘标签、不删笔记**（该标签从全部带它的笔记上摘掉）。
  Future<void> _delete(String tag, int count) async {
    if (!mounted) return;
    final allowed = await showStrongConfirm(
      context,
      title: '删除「$tag」？',
      scopeLines: <String>[
        '将删除标签「$tag」。',
        count == 0 ? '当前没有笔记带这个标签。' : '带这个标签的 $count 条笔记会保留，只是去掉这个标签。',
        '此操作不可撤销。',
      ],
      confirmLabel: '删除这个标签',
      confirmButtonKey: const Key('dc-note-tag-delete-confirm'),
    );
    if (allowed != true) return;
    try {
      final outcome = await ref.read(notesCommandsProvider).removeTag(tag);
      if (!outcome.ok) {
        throw ToolWriteException(notesReasonText(outcome.reason));
      }
      if (!mounted) return;
      setState(() {
        _errorText = null;
      });
    } on ToolWriteException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorText = '标签没删掉，本次没有改动任何笔记：${error.reason}';
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _errorText = '标签没能删掉，本次没有改动任何笔记。';
      });
    }
  }
}

/// 兼容仓储发生部分回滚时，向页面提供可区分的失败分支。
class _CategoryDeleteRollbackIncomplete implements Exception {
  const _CategoryDeleteRollbackIncomplete();
}

/// 新增 / 改名的输入弹层（校验只在仓储一份：空输入禁用确认，
/// 长度 / 重名由仓储抛错、就地显示，弹层不关、输入保留）。
///
/// ⚠️ 控制器由**本 State 持有**（dispose 走 State 生命周期，路由退场动画
///   结束后才真正卸载）——不能在 `showDialog` 返回后立即 dispose：此时
///   退场动画还在跑，TextField / ValueListenableBuilder 仍引用控制器
///   （组件测试实测「used after being disposed」）。
class _CategoryNameDialog extends StatefulWidget {
  const _CategoryNameDialog({
    required this.title,
    required this.initial,
    required this.helper,
    required this.confirmLabel,
    required this.action,
    this.hintText = '分类名',
  });

  final String title;
  final String initial;
  final String helper;
  final String confirmLabel;
  final Future<Object> Function(String name) action;

  /// 输入框提示文（默认「分类名」；标签管理复用时传「标签名」）。
  final String hintText;

  @override
  State<_CategoryNameDialog> createState() => _CategoryNameDialogState();
}

class _CategoryNameDialogState extends State<_CategoryNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  bool _busy = false;
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 提交（仓储是唯一校验源；失败就地显示，弹层不关、输入保留）。
  ///
  /// action 的三种结局（PA-0B-gap Q5 取消哨兵契约）：
  /// · 正常返回 → `pop(true)`（成功，关弹层）；
  /// · 抛 `Tool*` → 就地报错（弹层不关、输入保留，既有行为）；
  /// · 返回 [kTagRenameCancelled]（仅标签改名 action 在强确认框取消时
  ///   返回）→ `pop(false)` 关弹层、无错误文案（没有发生任何改动）。
  Future<void> _submit() async {
    if (_busy) return;
    final name = _controller.text.trim();
    if (name.isEmpty) return;
    setState(() {
      _busy = true;
      _errorText = null;
    });
    try {
      final result = await widget.action(name);
      if (!mounted) return;
      if (result == kTagRenameCancelled) {
        Navigator.of(context).pop(false);
        return;
      }
      Navigator.of(context).pop(true);
    } on ToolWriteException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errorText = error.reason;
      });
    } on ToolReadException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errorText = error.reason;
      });
    } on Object {
      // 非 Tool* 异常（存储层意外等）也如实就地显示并解除忙态（与 `_delete`
      // 的兜底同构）——否则「正在保存…」禁用态会卡死，只能点取消恢复。
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errorText = '没能保存，请再试一次。';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TextField(
            key: const Key('dc-category-name-input'),
            controller: _controller,
            style: TextStyle(
              fontSize: AppFontScale.body.size,
              color: tokens.color('text'),
            ),
            decoration: InputDecoration(
              hintText: widget.hintText,
              helperText: widget.helper.isEmpty ? null : widget.helper,
              isDense: true,
              filled: true,
              fillColor: tokens.color('card'),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sp3,
                vertical: AppSpacing.sp3,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.all(tokens.radius('r-md')),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.all(tokens.radius('r-md')),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          if (_errorText != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sp2),
            Text(
              _errorText!,
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                color: tokens.color('danger'),
              ),
            ),
          ],
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(
            foregroundColor: tokens.color('sub'),
            minimumSize: const Size(44, 44),
          ),
          child: const Text('取消'),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder:
              (
                BuildContext buildContext,
                TextEditingValue value,
                Widget? child,
              ) => TextButton(
                key: const Key('dc-category-save'),
                // 空输入直接禁用（其余校验以仓储抛错为准，不复制第二套）。
                onPressed: (value.text.trim().isEmpty || _busy)
                    ? null
                    : _submit,
                style: TextButton.styleFrom(
                  foregroundColor: tokens.color('blue-d'),
                  minimumSize: const Size(44, 44),
                ),
                child: Text(_busy ? '正在保存…' : widget.confirmLabel),
              ),
        ),
      ],
    );
  }
}
