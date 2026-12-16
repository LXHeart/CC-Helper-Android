// ============================================================================
// data_center/module_list_page.dart —— 八模块列表页（**筛选 + 分页 + 可写**；P1-1 补日程，P1-4 再加睡眠）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/batch9-draft/01-analyst-requirements.md §9
//         （七类本地管理；空态可新增 AD-019 修订旧只读纪律，P1-4 再加睡眠）
//       + docs/design/design-spec.md §4.2（列表页统一模式：筛选区 / 列表行 /
//         分页 / 空态 / 读取失败态 / 加载骨架；顶栏有「新增」按钮）
//
// 【纪律（批 9 · S3）】
//   · **列表行点进详情页**；新增入口 = 顶栏「新增」+ 空态「新增××」
//     （AUX-AC-32；筛选空保留「清除筛选」，新增仍可达）；
//   · **读取失败不开放新增**（不许基于未知库覆盖写入，§4.2）；失败卡 + 重试，
//     **不伪装空库**（AUX-AC-10 / NOTE-AC-05 / HABIT-AC-06）；
//   · **分页**：上滚加载（每页 20 条），底部「上拉加载更多 / 已经到底」
//     （AUX-AC-08：200+ 条也能翻）。
// ============================================================================

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:material_ui/material_ui.dart';

import '../agent/data_repositories.dart';
import '../agent/commands/expiry_commands.dart';
import '../agent/domain_models.dart';
import '../agent/ledger_summary.dart';
import '../agent/expiry_rules.dart';
import '../core_logic/core/core.dart';
import '../core_logic/expiry/expiry_guard.dart' show expiryDateYearOutOfRange;
import '../storage/envelope.dart' show Habit, Note, ScheduleEvent;
import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import 'data_center_controller.dart';
import 'data_center_models.dart';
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

/// 每页条数（**分页步长**；AUX-AC-08）。
const int kDataCenterPageSize = 20;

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
    this.embedded = false,
    this.clock,
  });

  /// Display the existing content directly inside a hub tab.
  final bool embedded;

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

  /// 当前可见条数（**分页窗口**）。
  int _visibleCount = kDataCenterPageSize;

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

  /// 笔记标签筛选（'' = 全部标签；P1-6）。
  String _notesTagFilter = '';

  /// 笔记时间筛选（'all' / 'today' / '7d' / '30d'；P1-6）。
  String _notesTimeFilter = 'all';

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

  @override
  void initState() {
    super.initState();
    _ledgerFilter = widget.initialLedgerFilter ?? const LedgerFilter();
    if (widget.module == DataCenterModule.habits) {
      // 习惯列表的「今天」只在 provider 读取时算一次
      // （data_center_controller.dart:552）→ 跨零点 / 回前台要重读，
      // 否则隔夜后行内按钮仍按昨天的状态显示。
      WidgetsBinding.instance.addObserver(this);
      _scheduleMidnight();
    }
  }

  /// 排下一次零点刷新（每次触发后重排；dispose 时取消）。
  void _scheduleMidnight() {
    _midnight?.cancel();
    final now = (widget.clock ?? DateTime.now)();
    _midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      () {
        if (!mounted) return;
        ref.invalidate(habitsListProvider);
        _scheduleMidnight();
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 回前台时重算「今天」（停了一夜后行内按钮要按今天的打卡状态显示）。
    if (state == AppLifecycleState.resumed &&
        widget.module == DataCenterModule.habits) {
      ref.invalidate(habitsListProvider);
      _scheduleMidnight();
    }
  }

  @override
  void dispose() {
    _midnight?.cancel();
    if (widget.module == DataCenterModule.habits) {
      WidgetsBinding.instance.removeObserver(this);
    }
    _scrollController.dispose();
    _categoryManageFocusNode.dispose();
    _noteTagManageFocusNode.dispose();
    _searchController.dispose();
    _notesSearchController.dispose();
    _scheduleSearchController.dispose();
    super.dispose();
  }

  /// 上滚到接近底部 → 加载更多。
  ///
  /// ⚠️ **只在用户真的滚动时触发**（`ScrollUpdateNotification` 来自手势 /
  ///   惯性滚动；**布局变化不派发通知**）——若改用 ScrollController 的
  ///   监听器，首帧的排版通知（pixels 仍为 0）就会把分页窗口一次性撑开
  ///   → 分页失效（200 条会一次全进模型）。
  bool _onScrollNotification(ScrollNotification notification, int rowCount) {
    if (notification is! ScrollUpdateNotification) return false;
    if (!_scrollController.hasClients) return false;
    final position = _scrollController.position;
    if (position.maxScrollExtent <= 0) return false;
    if (position.pixels >= position.maxScrollExtent - 200) {
      _showMore(rowCount);
    }
    return false;
  }

  /// 扩大可见窗口（**只增不减，不重复加载**）。
  void _showMore(int rowCount) {
    if (_visibleCount >= rowCount) return;
    setState(() {
      _visibleCount = (_visibleCount + kDataCenterPageSize).clamp(0, rowCount);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: DataCenterAppBar(
        title: widget.module.listTitle,
        embedded: widget.embedded,
        actions: <Widget>[
          FilledButton.tonal(
            key: const Key('dc-add'),
            onPressed: () => _openForm(context),
            style: FilledButton.styleFrom(
              backgroundColor: tokens.color('blue-bg'),
              foregroundColor: tokens.color('blue-d'),
              minimumSize: const Size(44, 44),
            ),
            child: const Text('新增'),
          ),
        ],
      ),
      floatingActionButton: widget.embedded ? null : _buildFab(context, tokens),
      body: SafeArea(
        top: !widget.embedded,
        bottom: !widget.embedded,
        child: Column(
          children: <Widget>[
            _buildFilters(context, tokens),
            if (_inlineError != null)
              Container(
                key: const Key('dc-inline-error'),
                width: double.infinity,
                color: tokens.color('danger-bg'),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sp4,
                  vertical: AppSpacing.sp2,
                ),
                child: Text(
                  _inlineError!,
                  style: TextStyle(
                    fontSize: AppFontScale.bodySmall.size,
                    color: tokens.color('danger'),
                  ),
                ),
              ),
            Expanded(child: _buildBody(context, tokens)),
          ],
        ),
      ),
    );
  }

  /// 右下角 54px 蓝色圆形 FAB（dc-list 五镜头：物品 / 记账 / 待办 / 体重 /
  /// 笔记；习惯列表镜头未画，不给）。
  ///
  /// ⚠️ 与顶栏「新增」、空态动作**三入口并存**（不删既有入口，AUX-AC-32）；
  ///   读失败时沿用顶栏口径照常可达——写入口的准入裁决在表单 /
  ///   命令层（读失败的域打开表单即见失败态，不基于未知库写入）。
  Widget? _buildFab(BuildContext context, AppTokenSet tokens) {
    if (widget.module == DataCenterModule.habits) return null;
    return Semantics(
      button: true,
      label: '新增',
      child: InkWell(
        key: const Key('dc-fab'),
        onTap: () => _openForm(context),
        customBorder: const CircleBorder(),
        child: Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: tokens.color('blue'),
            boxShadow: tokens.shadow('sh2'),
          ),
          child: Center(
            child: LineIcon(
              'plus',
              size: 26,
              color: tokens.color('chart-text'),
            ),
          ),
        ),
      ),
    );
  }

  /// 打开新增表单（顶栏「新增」/ 空态动作 / FAB 共用）。
  void _openForm(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            ModuleFormPage(module: widget.module),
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
        return const SizedBox.shrink();
      case DataCenterModule.sleep:
        // 睡眠无筛选（单一列表，趋势卡在 header；§4.2 同体重）。
        return const SizedBox.shrink();
      case DataCenterModule.notes:
        return _buildNotesFilters(context, tokens);
      case DataCenterModule.habits:
        // 习惯无筛选（单一列表；无频率 / 归档维度，§4.2）。
        return const SizedBox.shrink();
      case DataCenterModule.schedule:
        return _buildScheduleFilters(context, tokens);
    }
  }

  /// 日程筛选（**本地关键词**；只在本地检索，§4.5；与笔记同型）。
  Widget _buildScheduleFilters(BuildContext context, AppTokenSet tokens) {
    return Padding(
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
            child: LineIcon('search', size: 18, color: tokens.color('sub')),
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
          _visibleCount = kDataCenterPageSize;
        }),
      ),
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
      ('all', '全部时间'),
      ('today', '今天'),
      ('7d', '近 7 天'),
      ('30d', '近 30 天'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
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
                child: LineIcon('search', size: 18, color: tokens.color('sub')),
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
              _visibleCount = kDataCenterPageSize;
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
                  _visibleCount = kDataCenterPageSize;
                }),
              ),
          ],
        ),
        if (tags.isNotEmpty)
          _chipRow(
            context,
            children: <Widget>[
              DataCenterChip(
                label: '全部标签',
                selected: _notesTagFilter.isEmpty,
                onTap: () => setState(() {
                  _notesTagFilter = '';
                  _visibleCount = kDataCenterPageSize;
                }),
              ),
              for (final tag in tags)
                DataCenterChip(
                  label: tag,
                  selected: _notesTagFilter == tag,
                  onTap: () => setState(() {
                    _notesTagFilter = tag;
                    _visibleCount = kDataCenterPageSize;
                  }),
                ),
              // ⚠️ P1-6：标签管理入口（改名 / 删除；复用物品分类管理模式，
              //   放标签 chips 行尾，列表页顶部口径）。
              DataCenterChip(
                key: const Key('dc-note-tag-manage'),
                label: '管理标签',
                selected: false,
                focusNode: _noteTagManageFocusNode,
                onTap: () => _openNoteTagManager(context),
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
    final statuses = <String?>[null, '已过期', '即将到期', '时间充足', '已处理'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _chipRow(
          context,
          children: <Widget>[
            for (final String? status in statuses)
              DataCenterChip(
                label: status ?? '全部',
                selected: _expiryFilter.status == status,
                onTap: () => setState(() {
                  _expiryFilter = ExpiryFilter(
                    status: status,
                    categoryId: _expiryFilter.categoryId,
                    keyword: _expiryFilter.keyword,
                  );
                  _visibleCount = kDataCenterPageSize;
                }),
              ),
          ],
        ),
        if (categories.isNotEmpty)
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
                  _visibleCount = kDataCenterPageSize;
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
                    _visibleCount = kDataCenterPageSize;
                  }),
                ),
              // ⚠️ **AD-037 / 批 11 · S11-5**：分类管理入口（新增 / 改名 / 删除）。
              //   放分类 chips 行尾（列表页顶部口径，DISPATCH §S11-5「列表页
              //   顶部或表单内」取其一，克制不加第二入口）；读失败整行不出现
              //   → 管理也不可达（读失败不开放写，§4.2 同一口径）。
              DataCenterChip(
                key: const Key('dc-category-manage'),
                label: '管理分类',
                selected: false,
                focusNode: _categoryManageFocusNode,
                onTap: () => _openCategoryManager(context),
              ),
            ],
          ),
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
          _visibleCount = kDataCenterPageSize;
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
        // P1-3：预算与订阅卡片（当月预算 / 待确认账单 / 订阅登记）。
        const LedgerBudgetCard(),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sp4,
            AppSpacing.sp2,
            AppSpacing.sp4,
            AppSpacing.sp1,
          ),
          child: DataCenterCard(
            margin: EdgeInsets.zero,
            child: InkWell(
              key: const Key('dc-ledger-month-card'),
              borderRadius: BorderRadius.all(tokens.radius('r-xl')),
              onTap: () => _pickLedgerMonth(context, months),
              child: Container(
                constraints: const BoxConstraints(minHeight: 58),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sp4,
                  vertical: AppSpacing.sp2,
                ),
                child: Row(
                  children: <Widget>[
                    LineIcon('calendar', size: 24, color: tokens.color('text')),
                    const SizedBox(width: AppSpacing.sp3),
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: AppFontScale.rowTitle.size,
                          fontWeight: AppFontScale.rowTitle.weight,
                          height: AppFontScale.rowTitle.lineHeight,
                          color: tokens.color('text'),
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                    Text(
                      '切换',
                      style: TextStyle(
                        fontSize: 15,
                        color: tokens.color('sub'),
                      ),
                    ),
                    const SizedBox(width: 2),
                    LineIcon('chev', size: 18, color: tokens.color('faint')),
                  ],
                ),
              ),
            ),
          ),
        ),
        _chipRow(
          context,
          children: <Widget>[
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
              selected: _ledgerFilter.categoryId.isEmpty,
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
      _visibleCount = kDataCenterPageSize;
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

  /// 待办分段（今天 / 以后 / 已完成）。
  Widget _buildTodoFilters(BuildContext context, AppTokenSet tokens) {
    const segments = <String, String>{
      'today': '今天',
      'later': '以后',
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
              _visibleCount = kDataCenterPageSize;
            }),
          ),
      ],
    );
  }

  /// chips 横排容器。
  Widget _chipRow(BuildContext context, {required List<Widget> children}) {
    return SizedBox(
      height: 60,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sp4,
          vertical: AppSpacing.sp2,
        ),
        children: <Widget>[
          for (final Widget child in children)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sp2),
              child: child,
            ),
        ],
      ),
    );
  }

  // ── 列表区 ────────────────────────────────────────────────────────────

  /// 列表区（**按模块取数**；三态分开表达）。
  Widget _buildBody(BuildContext context, AppTokenSet tokens) {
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
            final today = coreToday();
            // ⚠️ **批 10 · S03-1**：已处理（handledAt）物品默认不混在主列表
            //   （PRD §5.6：默认不在列表显示、经「已处理」chip 查看）；
            //   「先别提醒」（ackAt）物品仍按状态出现在主列表（可恢复）。
            final handledOnly = _expiryFilter.status == '已处理';
            final candidates = handledOnly
                ? data.records
                      .where((ExpiryRecord record) => record.handledAt != null)
                      .toList()
                : data.records
                      .where((ExpiryRecord record) => record.handledAt == null)
                      .toList();
            final records = handledOnly
                ? candidates
                : filterExpiry(
                    candidates,
                    _expiryFilter,
                    today,
                    data.threshold,
                  );
            final rows = records
                .map(
                  (ExpiryRecord record) =>
                      _expiryRowFor(record, today, data.threshold),
                )
                .toList();
            return _buildRows(context, tokens, rows, '还没有物品');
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
              rows,
              '还没有记账',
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
            final today = todayIso();
            final records = filterTodo(read.value!, _todoFilter);
            final rows = records
                .map((TodoRecord record) => todoRow(record, today))
                .toList();
            return _buildRows(
              context,
              tokens,
              rows,
              '还没有待办',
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
            final rows = data.entries
                .map((WeightEntry entry) => weightRow(entry, data.unit))
                .toList();
            return _buildRows(
              context,
              tokens,
              rows,
              '还没有记录',
              header: WeightTrendCard(data: data, todayKey: todayIso()),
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
            return _buildRows(context, tokens, rows, '还没有笔记。');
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
            final rawCheckins = habitCheckinMaps(data.checkins);
            final rows = data.habits
                .map(
                  (Habit habit) => habitRow(
                    habit,
                    data.checkins,
                    data.todayKey,
                    rawCheckins: rawCheckins,
                  ),
                )
                .toList();
            return _buildRows(context, tokens, rows, '还没有习惯。');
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
            final events = query.isEmpty
                ? all
                : all
                      .where(
                        (ScheduleEvent event) =>
                            event.title.contains(query) ||
                            (event.location?.contains(query) ?? false) ||
                            event.note.contains(query),
                      )
                      .toList();
            final rows = events.map(scheduleRow).toList();
            return _buildRows(context, tokens, rows, '还没有日程。');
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
            final rows = data.entries.map(sleepRow).toList();
            return _buildRows(
              context,
              tokens,
              rows,
              '还没有睡眠记录',
              header: SleepTrendCard(data: data, todayKey: todayIso()),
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

  /// 物品 → 列表行（**带状态值补写**；批 10 · S03-1 / B01-3）。
  ///
  /// 基行来自控制器同源 [expiryRow]；行值与胶囊再按状态补写：
  /// 已处理（handledAt）→ 值与胶囊都写「已处理」（中性，dc-list-items 镜头
  ///   同款）；先别提醒（ackAt）→ 值与胶囊都写「先别提醒」（中性）；
  /// 到期日年份 >9999 → 胶囊「日期无效」（与 core / 工具层同源判据）。
  DataCenterRow _expiryRowFor(
    ExpiryRecord record,
    DateTime today,
    int threshold,
  ) {
    final base = expiryRow(record, today, threshold);
    var value = base.value;
    var pill = base.pill;
    var danger = base.danger;
    if (record.handledAt != null) {
      value = '已处理';
      pill = const DataCenterPillData('已处理');
      danger = false;
    } else if (record.ackAt != null) {
      value = '先别提醒';
      pill = const DataCenterPillData('先别提醒');
    } else if (expiryDateYearOutOfRange(effectiveExpiryDate(record) ?? '')) {
      value = expiryStatusLabel(ExpiryStatus.invalid);
      pill = expiryStatusPill(ExpiryStatus.invalid);
      danger = false;
    }
    return DataCenterRow(
      id: base.id,
      title: base.title,
      subtitle: base.subtitle,
      tag: base.tag,
      value: value,
      danger: danger,
      groupLabel: base.groupLabel,
      pill: pill,
    );
  }

  /// 行列表 + 分页反馈条（dc-list 镜头：行装白卡、卡间 inset 分隔线、
  /// 体重每个日期一张独立卡、底部反馈 14px）。
  Widget _buildRows(
    BuildContext context,
    AppTokenSet tokens,
    List<DataCenterRow> rows,
    String emptyText, {
    VoidCallback? Function(DataCenterRow row)? onRowCheck,
    Widget? header,
  }) {
    if (rows.isEmpty) {
      final filtered = _hasFilter();
      return ListView(
        key: const Key('dc-empty'),
        children: <Widget>[
          ?header,
          DataCenterEmptyState(
            title: filtered ? '这个条件下没有记录' : emptyText,
            subtitle: filtered
                ? '可以清除筛选；用右上角「新增」也随时能记。'
                // ⚠️ 空态可新增（AUX-AC-32；AD-019 修订旧「空态不给新增钮」）。
                : '可以手动新增；无需密钥或网络。',
            actionLabel: filtered ? '清除筛选' : '新增${widget.module.title}',
            onAction: filtered ? _clearFilter : () => _openForm(context),
          ),
        ],
      );
    }
    final visible = rows.take(_visibleCount).toList();
    final hasMore = rows.length > visible.length;
    // ⚠️ **探针 P4**（D-B3-04 归因；门控 `--dart-define=kStorageTrace=true`）：
    //   体重分支到底构建了几行、可见几行、有没有更多、构建时刻滚到哪。
    //   （判别树第 3 条：`rows.length == visible.length` 但像素仍少 → 渲染层问题。）
    if (widget.module == DataCenterModule.weight) {
      final position = _scrollController.hasClients
          ? _scrollController.position
          : null;
      storageTrace(
        'P4',
        'weightRows rows=${rows.length} visible=${visible.length} hasMore=$hasMore '
            'scrollOffset=${position?.pixels ?? -1} maxScrollExtent=${position?.maxScrollExtent ?? -1}',
      );
    }
    return Column(
      children: <Widget>[
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) =>
                _onScrollNotification(notification, rows.length),
            child: ListView.builder(
              key: const Key('data-center-list'),
              controller: _scrollController,
              // 底部留出 FAB 不遮内容的余量（原型列表尾部 90px 空档）。
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: visible.length + (header == null ? 0 : 1),
              itemBuilder: (BuildContext context, int index) {
                if (header != null && index == 0) return header;
                return _listItem(
                  context,
                  tokens,
                  visible,
                  index - (header == null ? 0 : 1),
                  onRowCheck,
                );
              },
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sp4,
            AppSpacing.sp2,
            AppSpacing.sp4,
            AppSpacing.sp3,
          ),
          child: Text(
            hasMore ? '上拉加载更多' : '已经到底',
            textAlign: TextAlign.center,
            style: TextStyle(
              // dc-list 镜头：底部「已经到底」为 14px（.hint）。
              fontSize: AppFontScale.bodySmall.size,
              color: tokens.color('sub'),
            ),
          ),
        ),
      ],
    );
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
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            ModuleDetailPage(module: widget.module, id: row.id),
      ),
    );
    final radius = tokens.radius('r-xl');
    if (row.groupLabel != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sp3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DataCenterGroupLabel(text: row.groupLabel!),
            DataCenterCard(
              child: DataCenterRowTile(
                row: row,
                onTap: openDetail,
                onCheck: onRowCheck?.call(row),
                trailingAction: _habitAction(row),
              ),
            ),
          ],
        ),
      );
    }
    final isFirst = index == 0 || visible[index - 1].groupLabel != null;
    final isLast = index == visible.length - 1;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.sp4),
      decoration: BoxDecoration(
        color: tokens.color('card'),
        borderRadius: BorderRadius.vertical(
          top: isFirst ? radius : Radius.zero,
          bottom: isLast ? radius : Radius.zero,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DataCenterRowTile(
            row: row,
            onTap: openDetail,
            onCheck: onRowCheck?.call(row),
            trailingAction: _habitAction(row),
          ),
          if (!isLast)
            Container(
              height: 1,
              margin: const EdgeInsets.symmetric(horizontal: AppSpacing.sp4),
              color: tokens.color('line'),
            ),
        ],
      ),
    );
  }

  /// 当前是否有筛选。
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
        return false;
      case DataCenterModule.sleep:
        return false;
      case DataCenterModule.notes:
        return _notesQuery.isNotEmpty ||
            _notesTagFilter.isNotEmpty ||
            _notesTimeFilter != 'all';
      case DataCenterModule.habits:
        return false;
      case DataCenterModule.schedule:
        return _scheduleQuery.isNotEmpty;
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
          break;
        case DataCenterModule.sleep:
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
          _scheduleSearchController.clear();
          break;
      }
      _visibleCount = kDataCenterPageSize;
    });
  }

  // ── 分类管理（AD-037 / 批 11 · S11-5） ──────────────────────────────────

  /// 打开「管理分类」整页（dc-category 镜头：返回 + 标题 +「完成」）；
  /// 关闭后**对账筛选**——当前分类筛选若已不在分类列表里（被删）→
  /// 回「全部分类」（不让筛选停在幽灵 id 上）。
  Future<void> _openCategoryManager(BuildContext context) async {
    _categoryManageFocusNode.requestFocus();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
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
        _visibleCount = kDataCenterPageSize;
      });
    }
  }

  /// 打开「管理标签」整页（P1-6；复用分类管理模式）；
  /// 关闭后**对账筛选**——当前标签筛选若已不在标签列表里（被删 / 改名）→
  /// 回「全部标签」（不让筛选停在幽灵标签上）。
  Future<void> _openNoteTagManager(BuildContext context) async {
    _noteTagManageFocusNode.requestFocus();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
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
        _visibleCount = kDataCenterPageSize;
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
        title: '管理分类',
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
                '删除分类后，分类下的物品会保留并归为「未分类」。',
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
                child: Column(
                  children: <Widget>[
                    for (var i = 0; i < categories.length; i++) ...<Widget>[
                      if (i > 0)
                        Container(
                          height: 1,
                          margin: const EdgeInsets.only(
                            left: 54,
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
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('dc-category-add'),
                onPressed: () => _showNameDialog(
                  title: '新增分类',
                  helper: '1–10 个字，不与现有分类重名。',
                  confirmLabel: '新增',
                  action: (String name) =>
                      ref.read(expiryRepositoryProvider).addCategory(name),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: tokens.color('blue-d'),
                  minimumSize: const Size(44, 44),
                ),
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
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.sp4),
            child: LineIcon('tag', size: 24, color: tokens.color('text')),
          ),
          const SizedBox(width: AppSpacing.sp3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  category.name,
                  style: TextStyle(
                    fontSize: AppFontScale.rowTitle.size,
                    fontWeight: AppFontScale.rowTitle.weight,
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
              style: TextButton.styleFrom(
                foregroundColor: tokens.color('blue-d'),
                minimumSize: const Size(44, 44),
              ),
              child: const Text('改名'),
            ),
            TextButton(
              onPressed: () => _delete(category),
              style: TextButton.styleFrom(
                foregroundColor: tokens.color('danger'),
                minimumSize: const Size(44, 44),
              ),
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
    final allowed = await showStrongConfirm(
      context,
      title: '删除「${category.name}」？',
      scopeLines: <String>[
        '将删除分类「${category.name}」。',
        inCategory.isEmpty
            ? '分类下当前没有物品。'
            : '分类下的 ${inCategory.length} 件物品会保留，归类改为「未分类」。',
        '此操作不可撤销。',
      ],
      confirmLabel: '删除这个分类',
      confirmButtonKey: const Key('dc-category-delete-confirm'),
    );
    if (allowed != true) return;
    try {
      final repo = ref.read(expiryRepositoryProvider);
      final outcome = await ExpiryCommands(repo)
          .deleteCategory(categoryId: category.id);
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
        title: '管理标签',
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
                child: Column(
                  children: <Widget>[
                    for (var i = 0; i < tags.length; i++) ...<Widget>[
                      if (i > 0)
                        Container(
                          height: 1,
                          margin: const EdgeInsets.only(
                            left: 54,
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
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.sp4),
            child: LineIcon('tag', size: 24, color: tokens.color('text')),
          ),
          const SizedBox(width: AppSpacing.sp3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  tag,
                  style: TextStyle(
                    fontSize: AppFontScale.rowTitle.size,
                    fontWeight: AppFontScale.rowTitle.weight,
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
            style: TextButton.styleFrom(
              foregroundColor: tokens.color('blue-d'),
              minimumSize: const Size(44, 44),
            ),
            child: const Text('改名'),
          ),
          TextButton(
            onPressed: () => _delete(tag, count),
            style: TextButton.styleFrom(
              foregroundColor: tokens.color('danger'),
              minimumSize: const Size(44, 44),
            ),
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
