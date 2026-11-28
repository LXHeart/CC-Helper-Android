// ============================================================================
// data_center/module_list_page.dart —— 六模块列表页（**筛选 + 分页 + 可写**）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/batch9-draft/01-analyst-requirements.md §9
//         （六类本地管理；空态可新增 AD-019 修订旧只读纪律）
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

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:material_ui/material_ui.dart';

import '../agent/data_repositories.dart';
import '../agent/domain_models.dart';
import '../agent/expiry_rules.dart';
import '../core_logic/core/core.dart';
import '../core_logic/expiry/expiry_guard.dart' show expiryDateYearOutOfRange;
import '../storage/envelope.dart' show Habit, Note;
import '../tokens/app_tokens.dart';
import 'data_center_controller.dart';
import 'data_center_models.dart';
import 'data_center_widgets.dart';
import 'module_detail_page.dart';
import 'module_form_page.dart';

/// 每页条数（**分页步长**；AUX-AC-08）。
const int kDataCenterPageSize = 20;

/// 模块列表页。
class ModuleListPage extends ConsumerStatefulWidget {
  /// 构造列表页。
  const ModuleListPage({super.key, required this.module});

  /// 所属模块。
  final DataCenterModule module;

  @override
  ConsumerState<ModuleListPage> createState() => _ModuleListPageState();
}

class _ModuleListPageState extends ConsumerState<ModuleListPage> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _notesSearchController = TextEditingController();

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

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    _notesSearchController.dispose();
    super.dispose();
  }

  /// 上滚到接近底部 → 加载更多。
  ///
  /// ⚠️ **只在用户真的滚动时触发**（`ScrollUpdateNotification` 来自手势 /
  ///   惯性滚动；**布局变化不派发通知**）——若改用 ScrollController 的
  ///   监听器，首帧的排版通知（pixels 仍为 0）就会把分页窗口一次性撑开
  ///   → 分页失效（200 条会一次全进模型）。
  bool _onScrollNotification(ScrollNotification notification) {
    if (notification is! ScrollUpdateNotification) return false;
    if (!_scrollController.hasClients) return false;
    final position = _scrollController.position;
    if (position.maxScrollExtent <= 0) return false;
    if (position.pixels >= position.maxScrollExtent - 200) {
      _showMore();
    }
    return false;
  }

  /// 扩大可见窗口（**只增不减，不重复加载**）。
  void _showMore() {
    if (_visibleCount >= kDataCenterFetchLimit) return;
    setState(() {
      _visibleCount += kDataCenterPageSize;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: DataCenterAppBar(
        title: widget.module.listTitle,
        actions: <Widget>[
          TextButton(
            key: const Key('dc-add'),
            onPressed: () => _openForm(context),
            style: TextButton.styleFrom(
              foregroundColor: tokens.color('primary-deep'),
              minimumSize: const Size(44, 44),
            ),
            child: const Text('新增'),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            _buildFilters(context, tokens),
            Expanded(child: _buildBody(context, tokens)),
          ],
        ),
      ),
    );
  }

  /// 打开新增表单（顶栏「新增」/ 空态动作共用）。
  void _openForm(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            ModuleFormPage(module: widget.module),
      ),
    );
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
      case DataCenterModule.notes:
        return _buildNotesFilters(context, tokens);
      case DataCenterModule.habits:
        // 习惯无筛选（单一列表；无频率 / 归档维度，§4.2）。
        return const SizedBox.shrink();
    }
  }

  /// 笔记筛选（**本地关键词**；只在本地检索，§4.5）。
  Widget _buildNotesFilters(BuildContext context, AppTokenSet tokens) {
    return Padding(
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
          prefixIcon: Icon(
            Icons.search,
            size: 18,
            color: tokens.color('text-sub'),
          ),
          filled: true,
          fillColor: tokens.color('surface'),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sp3,
            vertical: AppSpacing.sp3,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.all(tokens.radius('r-md')),
            borderSide: BorderSide(color: tokens.color('line-2')),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.all(tokens.radius('r-md')),
            borderSide: BorderSide(color: tokens.color('line-2')),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.all(tokens.radius('r-md')),
            borderSide: BorderSide(color: tokens.color('primary-deep')),
          ),
        ),
        onChanged: (String value) => setState(() {
          _notesQuery = value.trim();
          _visibleCount = kDataCenterPageSize;
        }),
      ),
    );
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
          prefixIcon: Icon(
            Icons.search,
            size: 18,
            color: tokens.color('text-sub'),
          ),
          filled: true,
          fillColor: tokens.color('surface'),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sp3,
            vertical: AppSpacing.sp3,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.all(tokens.radius('r-md')),
            borderSide: BorderSide(color: tokens.color('line-2')),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.all(tokens.radius('r-md')),
            borderSide: BorderSide(color: tokens.color('line-2')),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.all(tokens.radius('r-md')),
            borderSide: BorderSide(color: tokens.color('primary-deep')),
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

  /// 账目筛选（月份切换 + 收支 chips + 分类 chips）。
  Widget _buildLedgerFilters(BuildContext context, AppTokenSet tokens) {
    final months =
        ref.watch(ledgerListProvider).value?.value?.months ?? const <String>[];
    final current = _ledgerFilter.monthKey;
    final index = current.isEmpty ? -1 : months.indexOf(current);
    final label = current.isEmpty
        ? '全部月份'
        : '${current.substring(0, 4)}年${int.parse(current.substring(5))}月';
    // ⚠️ 月份倒序（新的在前）：◀ = 更早的一个月，▶ = 更近的一个月。
    final older = index < 0
        ? (months.isEmpty ? null : months.first)
        : (index + 1 < months.length ? months[index + 1] : null);
    final newer = index <= 0 ? null : months[index - 1];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sp4,
            AppSpacing.sp2,
            AppSpacing.sp4,
            AppSpacing.sp1,
          ),
          child: Row(
            children: <Widget>[
              IconButton(
                onPressed: older == null
                    ? null
                    : () => setState(() {
                        _ledgerFilter = LedgerFilter(
                          monthKey: older,
                          direction: _ledgerFilter.direction,
                          categoryId: _ledgerFilter.categoryId,
                        );
                        _visibleCount = kDataCenterPageSize;
                      }),
                icon: Icon(
                  Icons.chevron_left,
                  size: 20,
                  color: tokens.color('text-sub'),
                ),
                tooltip: '上个月',
              ),
              Expanded(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: AppFontScale.body.size,
                    fontWeight: FontWeight.w600,
                    color: tokens.color('text'),
                  ),
                ),
              ),
              IconButton(
                onPressed: newer == null
                    ? null
                    : () => setState(() {
                        _ledgerFilter = LedgerFilter(
                          monthKey: newer,
                          direction: _ledgerFilter.direction,
                          categoryId: _ledgerFilter.categoryId,
                        );
                        _visibleCount = kDataCenterPageSize;
                      }),
                icon: Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: tokens.color('text-sub'),
                ),
                tooltip: '下个月',
              ),
            ],
          ),
        ),
        _chipRow(
          context,
          children: <Widget>[
            DataCenterChip(
              label: '全部月份',
              selected: current.isEmpty,
              onTap: () => setState(() {
                _ledgerFilter = LedgerFilter(
                  direction: _ledgerFilter.direction,
                  categoryId: _ledgerFilter.categoryId,
                );
                _visibleCount = kDataCenterPageSize;
              }),
            ),
            DataCenterChip(
              label: '全部',
              selected: _ledgerFilter.direction == null,
              onTap: () => setState(() {
                _ledgerFilter = LedgerFilter(
                  monthKey: _ledgerFilter.monthKey,
                  categoryId: _ledgerFilter.categoryId,
                );
                _visibleCount = kDataCenterPageSize;
              }),
            ),
            DataCenterChip(
              label: '支出',
              selected: _ledgerFilter.direction == LedgerDirection.out,
              onTap: () => setState(() {
                _ledgerFilter = LedgerFilter(
                  monthKey: _ledgerFilter.monthKey,
                  direction: LedgerDirection.out,
                  categoryId: _ledgerFilter.categoryId,
                );
                _visibleCount = kDataCenterPageSize;
              }),
            ),
            DataCenterChip(
              label: '收入',
              selected: _ledgerFilter.direction == LedgerDirection.income,
              onTap: () => setState(() {
                _ledgerFilter = LedgerFilter(
                  monthKey: _ledgerFilter.monthKey,
                  direction: LedgerDirection.income,
                  categoryId: _ledgerFilter.categoryId,
                );
                _visibleCount = kDataCenterPageSize;
              }),
            ),
          ],
        ),
        _categoryChips(context),
      ],
    );
  }

  /// 账目分类 chips（**取列表里出现过的分类**）。
  Widget _categoryChips(BuildContext context) {
    final records =
        ref.watch(ledgerListProvider).value?.value?.records ??
        const <LedgerRecord>[];
    final ids = <String>{};
    for (final record in records) {
      ids.add(record.categoryId);
    }
    if (ids.isEmpty) return const SizedBox.shrink();
    return _chipRow(
      context,
      children: <Widget>[
        DataCenterChip(
          label: '全部分类',
          selected: _ledgerFilter.categoryId.isEmpty,
          onTap: () => setState(() {
            _ledgerFilter = LedgerFilter(
              monthKey: _ledgerFilter.monthKey,
              direction: _ledgerFilter.direction,
            );
            _visibleCount = kDataCenterPageSize;
          }),
        ),
        for (final String id in ids.toList()..sort())
          DataCenterChip(
            label: ledgerCategoryName(id) ?? id,
            selected: _ledgerFilter.categoryId == id,
            onTap: () => setState(() {
              _ledgerFilter = LedgerFilter(
                monthKey: _ledgerFilter.monthKey,
                direction: _ledgerFilter.direction,
                categoryId: id,
              );
              _visibleCount = kDataCenterPageSize;
            }),
          ),
      ],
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
            return _buildRows(context, tokens, rows, '还没有记账');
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
            return _buildRows(context, tokens, rows, '还没有待办');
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
            return _buildRows(context, tokens, rows, '还没有记录');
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
            final notes = query.isEmpty
                ? all
                : all
                      .where(
                        (Note note) =>
                            (note.title ?? '').contains(query) ||
                            note.body.contains(query),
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
            final rows = data.habits
                .map(
                  (Habit habit) =>
                      habitRow(habit, data.checkins, data.todayKey),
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
    }
  }

  /// 物品 → 列表行（**带状态值补写**；批 10 · S03-1 / B01-3）。
  ///
  /// 基行来自控制器同源 [expiryRow]；行值再按状态补写：
  /// 已处理（handledAt）→「已处理」；先别提醒（ackAt）→「先别提醒」；
  /// 到期日年份 >9999 →「日期无效」（与 core / 工具层同源判据）。
  DataCenterRow _expiryRowFor(
    ExpiryRecord record,
    DateTime today,
    int threshold,
  ) {
    final base = expiryRow(record, today, threshold);
    var value = base.value;
    var danger = base.danger;
    if (record.handledAt != null) {
      value = '已处理';
      danger = false;
    } else if (record.ackAt != null) {
      value = '先别提醒';
    } else if (expiryDateYearOutOfRange(effectiveExpiryDate(record) ?? '')) {
      value = expiryStatusLabel(ExpiryStatus.invalid);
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
    );
  }

  /// 行列表 + 分页反馈条。
  Widget _buildRows(
    BuildContext context,
    AppTokenSet tokens,
    List<DataCenterRow> rows,
    String emptyText,
  ) {
    if (rows.isEmpty) {
      final filtered = _hasFilter();
      return ListView(
        key: const Key('dc-empty'),
        children: <Widget>[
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
            onNotification: _onScrollNotification,
            child: ListView.builder(
              key: const Key('data-center-list'),
              controller: _scrollController,
              padding: const EdgeInsets.only(bottom: AppSpacing.sp2),
              itemCount: visible.length,
              itemBuilder: (BuildContext context, int index) {
                final row = visible[index];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (row.groupLabel != null)
                      DataCenterGroupLabel(text: row.groupLabel!),
                    DataCenterRowTile(
                      row: row,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (BuildContext context) => ModuleDetailPage(
                            module: widget.module,
                            id: row.id,
                          ),
                        ),
                      ),
                    ),
                    Container(
                      height: 1,
                      margin: const EdgeInsets.only(left: AppSpacing.sp4),
                      color: tokens.color('line-2'),
                    ),
                  ],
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
              fontSize: AppFontScale.micro.size,
              color: tokens.color('text-sub'),
            ),
          ),
        ),
      ],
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
        return _ledgerFilter.monthKey.isNotEmpty ||
            _ledgerFilter.direction != null ||
            _ledgerFilter.categoryId.isNotEmpty;
      case DataCenterModule.todo:
        return _todoFilter.segment != 'today';
      case DataCenterModule.weight:
        return false;
      case DataCenterModule.notes:
        return _notesQuery.isNotEmpty;
      case DataCenterModule.habits:
        return false;
    }
  }

  /// 清除筛选。
  void _clearFilter() {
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
        case DataCenterModule.notes:
          _notesQuery = '';
          _notesSearchController.clear();
          break;
        case DataCenterModule.habits:
          break;
      }
      _visibleCount = kDataCenterPageSize;
    });
  }
}
