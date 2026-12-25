// ============================================================================
// data_center/module_detail_page.dart —— 八模块详情页（**可写**；批 9 · S3；P1-1 补日程，P1-4 再加睡眠）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/batch9-draft/01-analyst-requirements.md §9
//         （管理矩阵：按模块适用的新增 / 编辑 / 删除 / 状态操作；AD-019 修订旧
//           「只读详情」；删除强确认文案写明对象 §2.5）
//       + docs/design/design-spec.md §4.3（详情完整字段可读；底部操作区随文字
//         增高、避安全区）+ §4.4（写失败保留对象，不导航到假空态）
//
// 【纪律】
//   · **写走命令层 / 既有仓储**（§2.4）：todo/notes/habits 经 commands；
//     expiry/ledger/weight 沿 Persisted*Repository；
//   · **删除强确认**：对象名 / 范围文案（不泛「确定」）；**取消零变更**；
//     删除失败保留对象、不跳假空态；
//   · **「到对话中修改这条」作为次要可选出口保留**（§4.3；只填输入框，不发送）；
//   · **对象已删 / 读取失败如实表达**：失效详情不能继续提交旧对象；
//   · 习惯详情支持今天打卡和历史日历补卡。
// ============================================================================

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:material_ui/material_ui.dart';

import '../island/island_page.dart';
import '../agent/data_repositories.dart';
import '../agent/domain_models.dart';
import '../agent/expiry_rules.dart';
import '../agent/schedule_rules.dart'
    show scheduleDisplayDates, scheduleDisplayTime, scheduleRepeatLabel;
import '../agent/tools/alarm_tools.dart';
import '../agent/tools/expiry_tools.dart' show guardedStatusOf;
import '../agent/tools/ledger_tools.dart';
import '../core_logic/core/core.dart';
import '../core_logic/habit/habit.dart' as habit_fn;
import '../core_logic/sleep/sleep.dart' show sleepFormatDuration;
import '../core_logic/weight/weight.dart';
import '../notify/notify_copy.dart';
import '../settings/notification_permission.dart';
import '../notify/habit_reminder.dart';
import '../notify/notify_hooks.dart' show cancelScheduledFor;
import '../notify/reminder_preview.dart';
import '../records/record_images.dart';
import '../notify/todo_complete_action.dart'
    show TodoCompleteJournal, defaultTodoCompleteJournal;
import '../settings/settings_widgets.dart' show showStrongConfirm;
import '../storage/envelope.dart'
    show CheckIn, Habit, Note, NoteHistoryEntry, ScheduleEvent;
import '../tokens/app_tokens.dart';
import 'data_center_controller.dart';
import 'data_center_models.dart';
import 'data_center_record_deletion.dart';
import 'data_center_widgets.dart';
import 'note_history_page.dart' show NoteHistoryPage;
import 'dc_writes.dart';
import 'habit_calendar.dart';
import 'module_form_page.dart';

/// 详情页的一个动作。
class _DetailAction {
  /// 构造动作。
  const _DetailAction({
    required this.label,
    required this.onTap,
    this.primary = false,
    this.danger = false,
  });

  /// 动作文案（**有文字**，不只靠颜色）。
  final String label;

  /// 点击回调。
  final VoidCallback onTap;

  /// 是否主动作（primary 实底）。
  final bool primary;

  /// 是否危险动作（删除 → 危险色 + 文字）。
  final bool danger;
}

/// 解析后的详情（展示数据 + 动作行 + 可选正文，如笔记正文）。
class _ResolvedDetail {
  /// 构造解析结果。
  const _ResolvedDetail(
    this.detail,
    this.actions, [
    this.body,
    this.todoDone,
    this.alarmPrefill,
  ]);

  /// 详情数据。
  final DataCenterDetail detail;

  /// 动作行。
  final List<_DetailAction> actions;

  /// 正文（笔记域：完整正文；其余为 null）。
  final String? body;

  /// todo 域：任务当前是否已完成（「通知完成」状态行的掩蔽条件；其余域 null）。
  final bool? todoDone;

  /// 「设为系统闹钟」的参数（批 11 S11-4 · AD-036）。
  ///
  /// ⚠️ 仅 todo 且**有截止时刻**的条目才给（`dueTime` 非空且能解析成
  ///   HH:mm）；仅日期条目为 null → 页脚不出按钮。
  final _AlarmPrefill? alarmPrefill;
}

/// 「设为系统闹钟」按钮参数（时刻 + 标签；批 11 S11-4 · AD-036）。
class _AlarmPrefill {
  /// 构造系统闹钟参数。
  const _AlarmPrefill({
    required this.hour,
    required this.minute,
    required this.label,
  });

  /// 小时（0-23，取自 `dueTime`）。
  final int hour;

  /// 分钟（0-59，取自 `dueTime`）。
  final int minute;

  /// 闹钟标签（= 待办标题）。
  final String label;
}

/// 「HH:mm」→ (hour, minute)（认不出 → null，出按钮的前提是时刻可解析）。
(int, int)? _parseDueTimeParts(String? dueTime) {
  if (dueTime == null) return null;
  final m = RegExp(r'^(\d{1,2}):(\d{1,2})$').firstMatch(dueTime.trim());
  if (m == null) return null;
  final hour = int.parse(m.group(1)!);
  final minute = int.parse(m.group(2)!);
  if (hour > 23 || minute > 59) return null;
  return (hour, minute);
}

/// 详情页预览的占位值（**不编数字**；与 `_kNotComputable` 同一语义）。
const String _kPreviewPlaceholder = '—';

/// 模块详情页。
class ModuleDetailPage extends ConsumerStatefulWidget {
  /// 构造详情页。
  ///
  /// [previewInputsLoader] = 提醒预览的输入装载器（**仅测试注入**；生产 =
  ///   [loadReminderPreviewInputs]，与发布门同一读取路径）。
  const ModuleDetailPage({
    super.key,
    required this.module,
    required this.id,
    this.journalFactory,
    this.previewInputsLoader,
    this.clock,
  });

  /// 所属模块。
  final DataCenterModule module;

  /// 业务 id。
  final String id;

  /// todo 完成 journal 工厂（**仅测试注入**；生产 = 文档目录既有文件）。
  final Future<TodoCompleteJournal> Function()? journalFactory;

  /// 预览输入装载器（null = 生产实现）。
  ///
  /// ⚠️ 组件测试环境没有平台通道（设备时区）→ 不注入就只能靠隐式降级，
  ///   预览会静默消失（与 [journalFactory] 同一先例的注入点）。
  final Future<ReminderPreviewInputs> Function()? previewInputsLoader;

  /// 读取当前时刻（仅习惯详情跨日刷新使用；默认 [DateTime.now]）。
  final DateTime Function()? clock;

  @override
  ConsumerState<ModuleDetailPage> createState() => _ModuleDetailPageState();
}

class _ModuleDetailPageState extends ConsumerState<ModuleDetailPage>
    with WidgetsBindingObserver {
  bool _busy = false;

  Timer? _midnight;

  /// 详情内容的稳定滚动状态。打卡刷新数据时保留当前阅读位置。
  final ScrollController _detailScrollController = ScrollController();

  /// 就地错误（写失败保留对象，不导航走）。
  String? _errorText;

  /// 中性结果提示（打卡幂等 / 完成 / 撤销的事实说明）。
  String? _noticeText;

  /// todo「通知完成」是否有未确认意图（D-B9-02 状态行；null = 还没探到）。
  bool? _todoPendingComplete;

  /// todo 完成 / 撤销通道（命令层 + 下一期回滚）。
  late final TodoDcWrites _todoWrites = TodoDcWrites(
    ref.read(todoCommandsProvider),
  );

  /// todo 提醒预览的**运行期输入**（设置 / 时区 / 总开关；批 10 · S10-8）。
  ///
  /// ⚠️ null = 还没读到 / 读不出来 → 渲染 [kReminderPreviewUnavailable]
  ///   如实行（**不编数字、不猜状态**，但也不静默消失）。
  ReminderPreviewInputs? _previewInputs;

  /// 输入装载是否失败（决定占位文案用「算不出来」还是「读取中」）。
  bool _previewInputsFailed = false;

  /// 该待办的提醒账（详情展开预览用；null = 无账 / 读不出来）。
  Map<String, dynamic>? _ledger;

  @override
  void initState() {
    super.initState();
    if (widget.module == DataCenterModule.todo) {
      _probePendingComplete();
      _loadPreviewData();
    }
    if (widget.module == DataCenterModule.habits) {
      WidgetsBinding.instance.addObserver(this);
      _scheduleMidnight();
    }
  }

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
    if (state == AppLifecycleState.resumed &&
        widget.module == DataCenterModule.habits) {
      ref.invalidate(habitsListProvider);
      _scheduleMidnight();
    }
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _detailScrollController.dispose();
    if (widget.module == DataCenterModule.habits) {
      WidgetsBinding.instance.removeObserver(this);
    }
    super.dispose();
  }

  /// 读预览输入 + 本条账（**只读**；两段各自降级，输入失败 → 如实行）。
  Future<void> _loadPreviewData() async {
    // ⚠️ 先同步取 store（await 之后组件可能已销毁 → 不再碰 `ref`）。
    final store = ref.read(todoCommandsProvider).store;
    final loader = widget.previewInputsLoader ?? loadReminderPreviewInputs;
    ReminderPreviewInputs? inputs;
    var failed = false;
    try {
      inputs = await loader();
    } on Object {
      inputs = null;
      failed = true;
    }
    Map<String, dynamic>? ledger;
    try {
      ledger = await loadTodoLedgerOf(store, widget.id);
    } on Object {
      ledger = null;
    }
    if (!mounted) return;
    setState(() {
      _previewInputs = inputs;
      _previewInputsFailed = failed;
      _ledger = ledger;
    });
  }

  /// 探测该待办是否有未确认的通知完成意图（journal 读不出来 = 如实不示行）。
  ///
  /// ⚠️ **批 9 S5b · D-B9-02**：journal 是 intent → done 两态，「处理中」与
  ///   「已失败」在此不可区分 → 状态行按 NotifyCopy 的「结果未确认」双态文案
  ///   陈述；重试接本页既有「完成」动作（同一写路径，不另起第二落库口）。
  Future<void> _probePendingComplete() async {
    try {
      final journal =
          await (widget.journalFactory ?? defaultTodoCompleteJournal)();
      final pending = await journal.hasPendingIntent(widget.id);
      if (!mounted) return;
      setState(() => _todoPendingComplete = pending);
    } on Object {
      if (!mounted) return;
      setState(() => _todoPendingComplete = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      // 普通记录从顶栏编辑；习惯的名称编辑按钮放在详情标题旁。
      // 对象不在时不给编辑入口，避免对着失效对象开表单。
      appBar: DataCenterAppBar(
        title: widget.module.detailTitle,
        actions: widget.module != DataCenterModule.habits && _alive()
            ? <Widget>[
                TextButton(
                  key: const Key('dc-detail-edit'),
                  onPressed: _busy ? null : () => _openForm(context),
                  style: TextButton.styleFrom(
                    foregroundColor: tokens.color('blue-d'),
                    minimumSize: const Size(44, 44),
                  ),
                  child: const Text('编辑'),
                ),
              ]
            : null,
      ),
      body: SafeArea(child: _buildBody(context, tokens)),
    );
  }

  /// 当前对象是否可编辑（同步探针：provider 已落定且记录还在）。
  bool _alive() {
    final id = widget.id;
    switch (widget.module) {
      case DataCenterModule.expiry:
        return _findInRead(
          expiryListProvider,
          id,
          (ExpiryRecord r) => r.id,
          (ExpiryListData d) => d.records,
        );
      case DataCenterModule.ledger:
        return _findInRead(
          ledgerListProvider,
          id,
          (LedgerRecord r) => r.id,
          (LedgerListData d) => d.records,
        );
      case DataCenterModule.todo:
        return _findInRead(
          todoListProvider,
          id,
          (TodoRecord r) => r.id,
          (List<TodoRecord> d) => d,
        );
      case DataCenterModule.weight:
        return _findInRead(
          weightListProvider,
          id,
          (WeightEntry r) => r.id,
          (WeightListData d) => d.entries,
        );
      case DataCenterModule.notes:
        return _findInRead(
          notesListProvider,
          id,
          (Note r) => r.id,
          (List<Note> d) => d,
        );
      case DataCenterModule.habits:
        return _findInRead(
          habitsListProvider,
          id,
          (Habit r) => r.id,
          (HabitsListData d) => d.habits,
        );
      case DataCenterModule.schedule:
        return _findInRead(
          scheduleListProvider,
          id,
          (ScheduleEvent r) => r.id,
          (List<ScheduleEvent> d) => d,
        );
      case DataCenterModule.sleep:
        return _findInRead(
          sleepListProvider,
          id,
          (SleepEntry r) => r.id,
          (SleepListData d) => d.entries,
        );
    }
  }

  /// 从已落定的读结果里找 id（读失败 / 加载中 / 已删 → 假）。
  /// 泛型 D / R 均由 provider 与闭包实参推断（显式只给一个类型实参是编译错）。
  bool _findInRead<D, R>(
    FutureProvider<DataCenterRead<D>> provider,
    String id,
    String Function(R record) keyOf,
    List<R> Function(D data) recordsOf,
  ) {
    final read = ref.watch(provider).value;
    if (read == null || read.failed) return false;
    final data = read.value;
    if (data == null) return false;
    for (final record in recordsOf(data)) {
      if (keyOf(record) == id) return true;
    }
    return false;
  }

  // ── 主体（按模块取详情） ──────────────────────────────────────────────

  Widget _buildBody(BuildContext context, AppTokenSet tokens) {
    switch (widget.module) {
      case DataCenterModule.expiry:
        final async = ref.watch(expiryListProvider);
        return _whenDetail<ExpiryListData>(
          async,
          tokens,
          (ExpiryListData data) {
            final record = _find(
              data.records,
              widget.id,
              (ExpiryRecord r) => r.id,
            );
            return record == null
                ? null
                : _ResolvedDetail(
                    _expiryDetail(record),
                    // ⚠️ **批 10 · S03-1**：物品详情补状态操作入口（批 9 矩阵
                    //   「先别提醒 / 恢复 / 标记已处理」；此前只有编辑 / 删除，
                    //   无 key / 断网用户没有任何可用入口）。走既有仓储 update
                    //   （与对话 expiry.ack / restore / handle 同一落库口）。
                    <_DetailAction>[
                      // ⚠️ 「编辑」已移到顶栏右侧（dc-detail 镜头），不再入动作区。
                      _DetailAction(
                        label: record.ackAt == null ? '先别提醒' : '恢复提醒',
                        onTap: _toggleExpiryAck,
                      ),
                      _DetailAction(
                        label: record.handledAt == null ? '标记已处理' : '恢复管理',
                        onTap: _toggleExpiryHandled,
                        primary: record.handledAt == null,
                      ),
                      _deleteAction(),
                    ],
                  );
          },
          retryTargets: <ProviderOrFamily>[expiryListProvider],
          failureFallback: '物品读取失败',
        );
      case DataCenterModule.ledger:
        final async = ref.watch(ledgerListProvider);
        return _whenDetail<LedgerListData>(
          async,
          tokens,
          (LedgerListData data) {
            final record = _find(
              data.records,
              widget.id,
              (LedgerRecord r) => r.id,
            );
            return record == null
                ? null
                : _ResolvedDetail(_ledgerDetail(record), <_DetailAction>[
                    _deleteAction(),
                  ]);
          },
          retryTargets: <ProviderOrFamily>[ledgerListProvider],
          failureFallback: '记账读取失败',
        );
      case DataCenterModule.todo:
        final async = ref.watch(todoListProvider);
        return _whenDetail<List<TodoRecord>>(
          async,
          tokens,
          (List<TodoRecord> records) {
            final record = _find(records, widget.id, (TodoRecord r) => r.id);
            if (record == null) return null;
            final done = record.completedAt != null;
            // ⚠️ **批 11 S11-4 · AD-036**：有截止时刻的条目 → 页脚给
            //   「设为系统闹钟」（用截止时刻 + 标题请求系统设置）；
            //   仅日期条目（dueTime 为空）不出按钮。
            final parts = _parseDueTimeParts(record.dueTime);
            final alarmPrefill = parts == null
                ? null
                : _AlarmPrefill(
                    hour: parts.$1,
                    minute: parts.$2,
                    label: record.title,
                  );
            return _ResolvedDetail(
              _todoDetail(record),
              <_DetailAction>[
                if (!done)
                  _DetailAction(
                    label: '完成',
                    onTap: _completeTodo,
                    primary: true,
                  )
                else
                  _DetailAction(label: '取消完成', onTap: _undoCompleteTodo),
                _deleteAction(),
              ],
              null,
              done,
              alarmPrefill,
            );
          },
          retryTargets: <ProviderOrFamily>[todoListProvider],
          failureFallback: '待办读取失败',
        );
      case DataCenterModule.weight:
        final async = ref.watch(weightListProvider);
        return _whenDetail<WeightListData>(
          async,
          tokens,
          (WeightListData data) {
            final record = _find(
              data.entries,
              widget.id,
              (WeightEntry e) => e.id,
            );
            return record == null
                ? null
                : _ResolvedDetail(
                    _weightDetail(record, data.unit, data.targetGrams),
                    <_DetailAction>[_deleteAction()],
                  );
          },
          retryTargets: <ProviderOrFamily>[weightListProvider],
          failureFallback: '体重记录读取失败',
        );
      case DataCenterModule.notes:
        final async = ref.watch(notesListProvider);
        return _whenDetail<List<Note>>(
          async,
          tokens,
          (List<Note> notes) {
            final record = _find(notes, widget.id, (Note n) => n.id);
            return record == null
                ? null
                : _ResolvedDetail(_notesDetail(record), <_DetailAction>[
                    _deleteAction(),
                  ], record.body);
          },
          retryTargets: <ProviderOrFamily>[notesListProvider],
          failureFallback: '笔记读取失败',
        );
      case DataCenterModule.habits:
        final async = ref.watch(habitsListProvider);
        return _whenDetail<HabitsListData>(
          async,
          tokens,
          (HabitsListData data) {
            final record = _find(data.habits, widget.id, (Habit h) => h.id);
            if (record == null) return null;
            return _ResolvedDetail(_habitsDetail(record), <_DetailAction>[
              _deleteAction(),
            ]);
          },
          retryTargets: <ProviderOrFamily>[habitsListProvider],
          failureFallback: '习惯读取失败',
        );
      case DataCenterModule.schedule:
        final async = ref.watch(scheduleListProvider);
        return _whenDetail<List<ScheduleEvent>>(
          async,
          tokens,
          (List<ScheduleEvent> events) {
            final record = _find(events, widget.id, (ScheduleEvent e) => e.id);
            if (record == null) return null;
            final linked = record.linkedTodoId;
            return _ResolvedDetail(_scheduleDetail(record), <_DetailAction>[
              if (linked != null && linked.isNotEmpty)
                _DetailAction(label: '查看关联待办', onTap: _openLinkedTodo)
              else
                _DetailAction(label: '转待办', onTap: _toTodoFromSchedule),
              _deleteAction(),
            ], record.note);
          },
          retryTargets: <ProviderOrFamily>[scheduleListProvider],
          failureFallback: '日程读取失败',
        );
      case DataCenterModule.sleep:
        final async = ref.watch(sleepListProvider);
        return _whenDetail<SleepListData>(
          async,
          tokens,
          (SleepListData data) {
            final record = _find(
              data.entries,
              widget.id,
              (SleepEntry e) => e.id,
            );
            return record == null
                ? null
                : _ResolvedDetail(_sleepDetail(record), <_DetailAction>[
                    _deleteAction(),
                  ]);
          },
          retryTargets: <ProviderOrFamily>[sleepListProvider],
          failureFallback: '睡眠记录读取失败',
        );
    }
  }

  /// 读结果 → 详情（失败 / 失效分别表达；泛型收敛公共 when 骨架）。
  Widget _whenDetail<T>(
    AsyncValue<DataCenterRead<T>> async,
    AppTokenSet tokens,
    _ResolvedDetail? Function(T data) resolve, {
    required List<ProviderOrFamily> retryTargets,
    required String failureFallback,
  }) {
    return async.when(
      skipLoadingOnReload: widget.module == DataCenterModule.habits,
      data: (DataCenterRead<T> read) {
        if (read.failed) {
          return DataCenterErrorState(
            message: read.error ?? failureFallback,
            // ⚠️ **业务失败态** → 先重读盘、后失效重算（D-B3-01）。
            onRetry: () => reloadStorageAndRefresh(ref, retryTargets),
          );
        }
        final data = read.value;
        if (data == null) {
          return DataCenterErrorState(
            message: '这条记录已经不在了',
            onRetry: () => Navigator.of(context).maybePop(),
          );
        }
        final resolved = resolve(data);
        if (resolved == null) {
          return DataCenterErrorState(
            message: '这条记录已经不在了',
            onRetry: () => Navigator.of(context).maybePop(),
          );
        }
        return _buildDetail(
          context,
          tokens,
          resolved.detail,
          resolved.actions,
          resolved.body,
          resolved.todoDone,
          resolved.alarmPrefill,
        );
      },
      loading: () => const DataCenterSkeleton(rows: 5),
      error: (Object error, StackTrace stack) => DataCenterErrorState(
        message: failureFallback,
        onRetry: () => ref.invalidate(retryTargets.first),
      ),
    );
  }

  /// 详情内容 + 动作区（随内容滚动）+ 页脚固定引导。
  Widget _buildDetail(
    BuildContext context,
    AppTokenSet tokens,
    DataCenterDetail detail,
    List<_DetailAction> actions, [
    String? body,
    bool? todoDone,
    _AlarmPrefill? alarmPrefill,
  ]) {
    final pillKind =
        detail.pillKind ??
        (detail.danger
            ? DataCenterPillKind.danger
            : DataCenterPillKind.neutral);
    return Column(
      children: <Widget>[
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.sp4,
              AppSpacing.sp2,
              AppSpacing.sp4,
              AppSpacing.sp8,
            ),
            controller: _detailScrollController,
            children: <Widget>[
              // dc-detail 镜头 dhead：对象标题 24/700 + 副行（胶囊 + 到期日 /
              // 日期等说明）。
              if (widget.module != DataCenterModule.expiry) ...[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            detail.title,
                            style: TextStyle(
                              fontSize: AppFontScale.h3.size,
                              fontWeight: AppFontScale.h3.weight,
                              color: tokens.color('text'),
                            ),
                          ),
                        ),
                        if (widget.module == DataCenterModule.habits)
                          IconButton(
                            key: const Key('dc-detail-edit'),
                            tooltip: '修改习惯名称',
                            onPressed: _busy ? null : () => _openForm(context),
                            icon: Icon(
                              Icons.edit_outlined,
                              size: 18,
                              color: tokens.color('sub'),
                            ),
                          ),
                      ],
                    ),
                    if (detail.statusLabel != null ||
                        detail.headlineNote != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.sp2),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          if (detail.statusLabel != null) ...<Widget>[
                            DataCenterPill(
                              label: detail.statusLabel!,
                              kind: pillKind,
                            ),
                            const SizedBox(width: AppSpacing.sp2),
                          ],
                          Flexible(
                            child: Text(
                              detail.headlineNote ?? '',
                              style: TextStyle(
                                fontSize: AppFontScale.bodySmall.size,
                                color: tokens.color('sub'),
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: AppSpacing.sp3),
              ],
              Container(
                key: const Key('dc-detail-fields-card'),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sp4,
                  vertical: AppSpacing.sp2,
                ),
                decoration: BoxDecoration(
                  color: tokens.color('card'),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: tokens.color('line')),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (var i = 0; i < detail.fields.length; i++) ...<Widget>[
                      if (i > 0)
                        Container(height: 1, color: tokens.color('line')),
                      DataCenterFieldTile(field: detail.fields[i]),
                    ],
                  ],
                ),
              ),
              // ⚠️ **批 9 S5b · D-B9-02**：todo 的「通知完成」未确认状态行
              //   （处理中 / 失败可重试的详情内诚实呈现）。整行可点 = 接既有
              //   「完成」写路径（TodoCommands，不另起第二落库口）；任务已完成
              //   或没有未确认意图时不出行（不制造噪音）。
              if (widget.module == DataCenterModule.todo &&
                  todoDone != true &&
                  _todoPendingComplete == true)
                _todoPendingCompleteRow(tokens),
              if (body != null && body.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.sp3),
                Container(height: 1, color: tokens.color('line')),
                const SizedBox(height: AppSpacing.sp3),
                Text(
                  '正文',
                  style: TextStyle(
                    fontSize: AppFontScale.bodySmall.size,
                    color: tokens.color('sub'),
                  ),
                ),
                const SizedBox(height: AppSpacing.sp1),
                // ⚠️ 笔记正文**完整可读、原样保留**（不渲染 Markdown，§4.5）。
                Text(
                  body,
                  style: TextStyle(
                    fontSize: AppFontScale.body.size,
                    height: 1.55,
                    color: tokens.color('text'),
                  ),
                ),
              ],
              // 习惯：可交互历史月历（日期与连续统计复用 habit.dart 纯函数）。
              if (widget.module == DataCenterModule.habits)
                _habitCalendarSection(tokens),
              // 笔记：修改前的笔记内容（F2：只读入口，点进「操作记录」看全文）。
              if (widget.module == DataCenterModule.notes)
                ..._noteHistorySection(tokens),
              // dc-detail 镜头：动作钮随内容滚动（ghost 胶囊同排 + 删除整宽）。
              ..._recordImageSection(tokens),
              _actionsSection(tokens, actions),
            ],
          ),
        ),
        if (_errorText != null || _noticeText != null) _feedbackBar(tokens),
        if (widget.module != DataCenterModule.weight &&
            widget.module != DataCenterModule.habits)
          _footer(context, ref, tokens, detail, alarmPrefill),
      ],
    );
  }

  /// 笔记「修改前的笔记内容」卡（F2；原型 notes-detail 的 extra 卡）。
  ///
  /// ⚠️ 这张卡**只放条数 + 入口**：全文在「操作记录」页（长正文不进详情，
  ///   详情已有正文区）；读不出来如实写失败，不伪装 0 条。
  List<Widget> _noteHistorySection(AppTokenSet tokens) {
    final read = ref.watch(notesHistoryProvider).value;
    final failed = read != null && read.failed;
    final count = read?.value
        ?.where((NoteHistoryEntry e) => e.noteId == widget.id)
        .length;
    final label = failed
        ? '修改记录读取失败'
        : count == null
        ? '读取中…'
        : count == 0
        ? '还没有修改记录'
        : '$count 条记录';
    return <Widget>[
      const SizedBox(height: AppSpacing.sp3),
      Container(
        key: const Key('dc-detail-note-history'),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sp4,
          vertical: AppSpacing.sp3,
        ),
        decoration: BoxDecoration(
          color: tokens.color('card'),
          borderRadius: BorderRadius.all(tokens.radius('r-xl')),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '修改前的笔记内容',
                    style: TextStyle(
                      fontSize: AppFontScale.body.size,
                      fontWeight: AppFontScale.h3.weight,
                      color: tokens.color('text'),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sp1),
                  Text(
                    label,
                    key: const Key('dc-detail-note-history-count'),
                    style: TextStyle(
                      fontSize: AppFontScale.bodySmall.size,
                      color: tokens.color('sub'),
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              key: const Key('note-history-open'),
              onPressed: () => Navigator.of(context).push<void>(
                IslandRoute<void>(
                  builder: (BuildContext context) =>
                      NoteHistoryPage(noteId: widget.id),
                ),
              ),
              style: TextButton.styleFrom(
                foregroundColor: tokens.color('blue-d'),
                minimumSize: const Size(44, 44),
              ),
              child: const Text('查看操作记录'),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _recordImageSection(AppTokenSet tokens) {
    final names = switch (widget.module) {
      DataCenterModule.expiry => _find(
        ref.read(expiryListProvider).value?.value?.records ??
            const <ExpiryRecord>[],
        widget.id,
        (ExpiryRecord r) => r.id,
      )?.images,
      DataCenterModule.ledger => _find(
        ref.read(ledgerListProvider).value?.value?.records ??
            const <LedgerRecord>[],
        widget.id,
        (LedgerRecord r) => r.id,
      )?.images,
      DataCenterModule.todo => _find(
        ref.read(todoListProvider).value?.value ?? const <TodoRecord>[],
        widget.id,
        (TodoRecord r) => r.id,
      )?.images,
      DataCenterModule.schedule => _find(
        ref.read(scheduleListProvider).value?.value ?? const <ScheduleEvent>[],
        widget.id,
        (ScheduleEvent r) => r.id,
      )?.images,
      _ => null,
    };
    if (names == null || names.isEmpty) return const <Widget>[];
    return <Widget>[
      const SizedBox(height: AppSpacing.sp3),
      Text(
        '图片附件（${names.length} / 3 张）',
        style: TextStyle(
          fontSize: AppFontScale.bodySmall.size,
          color: tokens.color('sub'),
        ),
      ),
      const SizedBox(height: AppSpacing.sp2),
      Wrap(
        spacing: AppSpacing.sp2,
        runSpacing: AppSpacing.sp2,
        children: <Widget>[
          for (var i = 0; i < names.length; i++)
            RecordImageThumb(
              name: names[i],
              index: i,
              onPreview: () => showRecordImage(context, names[i]),
            ),
        ],
      ),
    ];
  }

  /// 「通知完成」未确认状态行（D-B9-02；文案取 [NotifyCopy] 闭集）。
  Widget _todoPendingCompleteRow(AppTokenSet tokens) {
    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.sp3),
      decoration: BoxDecoration(
        color: tokens.color('blue-bg'),
        borderRadius: BorderRadius.all(tokens.radius('r-md')),
      ),
      child: InkWell(
        // ⚠️ 整行 = 重试入口，接既有 `_completeTodo`（命令层；`_busy` 时禁用，
        //   与底部动作行同一把闸——不并发写）。
        onTap: _busy ? null : _completeTodo,
        borderRadius: BorderRadius.all(tokens.radius('r-md')),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sp3,
            AppSpacing.sp2,
            AppSpacing.sp3,
            AppSpacing.sp2,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Text(
                  NotifyCopy.todoCompleteUnconfirmedNotice,
                  style: TextStyle(
                    fontSize: AppFontScale.bodySmall.size,
                    height: 1.45,
                    color: tokens.color('text-2'),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sp2),
              Text(
                NotifyCopy.todoCompleteRetryLabel,
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  fontWeight: FontWeight.w600,
                  color: _busy ? tokens.color('sub') : tokens.color('blue-d'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 习惯的历史月历段（从 provider 读数组装月历）。
  Widget _habitCalendarSection(AppTokenSet tokens) {
    final async = ref.watch(habitsListProvider);
    final data = async.value?.value;
    if (data == null) return const SizedBox.shrink();
    final habit = _find(data.habits, widget.id, (Habit h) => h.id);
    if (habit == null) return const SizedBox.shrink();
    final checkins = _rawCheckins(data.checkins);
    final checked = habit_fn.habitHasCheckedOn(
      habit.toMap(),
      checkins,
      data.todayKey,
    );
    final minute = habit.reminderMinute;
    final time = minute == null
        ? null
        : TimeOfDay(hour: minute ~/ 60, minute: minute % 60);
    return Column(
      children: [
        const SizedBox(height: 12),
        TextButton.icon(
          key: const Key('habit-daily-toggle'),
          onPressed: _busy
              ? null
              : checked
              ? _uncheckToday
              : _checkInToday,
          icon: Icon(
            checked ? Icons.check_circle : Icons.radio_button_unchecked,
            color: tokens.color(checked ? 'danger' : 'sub'),
            size: 30,
          ),
          label: Text('（日常打卡）', style: TextStyle(color: tokens.color('text'))),
        ),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
          title: const Text('每日提醒'),
          subtitle: Text(time?.format(context) ?? '点击选择时间'),
          onTap: _busy ? null : () => _pickReminder(time),
          trailing: Switch(
            value: time != null,
            onChanged: _busy
                ? null
                : (enabled) {
                    if (enabled) {
                      _pickReminder(time);
                    } else {
                      _saveReminder(null);
                    }
                  },
          ),
        ),
        HabitHistoryCalendar(
          habitId: habit.id,
          createdAtLocalDay: habit.createdAtLocalDay,
          checkins: checkins,
          todayKey: data.todayKey,
          onToggleDate: _toggleHabitDate,
        ),
      ],
    );
  }

  Future<void> _pickReminder(TimeOfDay? current) async {
    final selected = await showTimePicker(
      context: context,
      initialTime: current ?? TimeOfDay.now(),
    );
    if (selected == null || !mounted) return;
    await _saveReminder(selected.hour * 60 + selected.minute);
  }

  Future<void> _saveReminder(int? minute) async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _clearFeedbackState();
    });
    try {
      if (minute != null &&
          await NotificationPermission.readEnabled() !=
              NotificationPermissionState.allowed &&
          await NotificationPermission.requestNotificationsPermission() !=
              NotificationPermissionState.allowed) {
        if (mounted) setState(() => _errorText = '请在系统设置中允许 CC 发送通知，再开启习惯提醒。');
        return;
      }
      if (!mounted) return;
      final commands = ref.read(habitsCommandsProvider);
      final result = await commands.setReminder(widget.id, minute);
      if (!result.ok) {
        if (mounted) {
          setState(() => _errorText = habitsReasonText(result.reason));
        }
        return;
      }
      final scheduled = await syncHabitReminders(commands.store);
      if (!scheduled && mounted) {
        setState(() => _errorText = '设置已保存，提醒安排失败，请重新选择时间。');
      }
    } on Object {
      if (mounted) setState(() => _errorText = '习惯提醒设置失败，请重试。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _actionsSection(AppTokenSet tokens, List<_DetailAction> actions) {
    return Padding(
      key: const Key('dc-detail-action-bar'),
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 6,
        runSpacing: 4,
        children: [
          for (final action in actions)
            FilledButton(
              onPressed: _busy ? null : action.onTap,
              style: recordActionStyle(
                tokens,
                primary: action.primary,
                danger: action.danger,
              ),
              child: Text(action.label),
            ),
        ],
      ),
    );
  }

  /// 反馈条（错误 = 危险色如实报错；提示 = 中性事实说明；不导航走）。
  Widget _feedbackBar(AppTokenSet tokens) {
    final String text;
    final bool danger;
    if (_errorText != null) {
      text = _errorText!;
      danger = true;
    } else {
      text = _noticeText ?? '';
      danger = false;
    }
    return Container(
      width: double.infinity,
      color: danger ? tokens.color('danger-bg') : tokens.color('blue-bg'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sp4,
        vertical: AppSpacing.sp2,
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: AppFontScale.bodySmall.size,
          color: danger ? tokens.color('danger') : tokens.color('text-2'),
        ),
      ),
    );
  }

  // ── 写动作 ────────────────────────────────────────────────────────────

  _DetailAction _deleteAction() {
    return _DetailAction(danger: true, label: '删除', onTap: _delete);
  }

  Future<void> _openForm(BuildContext context) async {
    await Navigator.of(context).push(
      IslandRoute<void>(
        builder: (BuildContext context) =>
            ModuleFormPage(module: widget.module, id: widget.id),
      ),
    );
    // ⚠️ 编辑返回后账可能已重排（改截止 / 提醒方式 → 新计划）→ 预览按新账态
    //   重读（只读；读失败保持原值，不把预览清空成假态）。
    if (!mounted || widget.module != DataCenterModule.todo) return;
    await _loadPreviewData();
  }

  /// 删除（**强确认 → 命令层 / 仓储执行**；取消零变更；失败保留对象）。
  Future<void> _delete() async {
    setState(() {
      _busy = true;
      _errorText = null;
      _noticeText = null;
    });
    final outcome = await confirmAndDeleteDataCenterRecord(
      context: context,
      ref: ref,
      module: widget.module,
      id: widget.id,
    );
    if (!mounted) return;
    if (outcome.deleted) {
      Navigator.of(context).pop(true);
      return;
    }
    if (outcome.kind == RecordDeleteOutcomeKind.cancelled) {
      setState(() => _busy = false);
      return;
    }
    setState(() {
      _busy = false;
      _errorText = outcome.kind == RecordDeleteOutcomeKind.missing
          ? '这条记录已经不在了，没法删除。'
          : outcome.message;
    });
  }

  /// 取详情页当前物品（读失败 / 已不在 → null，动作如实中止）。
  Future<ExpiryRecord?> _currentExpiry() async {
    try {
      final read = await ref.read(expiryListProvider.future);
      if (read.failed) return null;
      return _find(read.value!.records, widget.id, (ExpiryRecord r) => r.id);
    } on Object {
      return null;
    }
  }

  /// 「先别提醒 / 恢复提醒」（批 10 · S03-1；写 ackAt / 清 ackAt，与对话
  /// expiry.ack / restore 同一落库口：物品仍在台账与统计，只是不再提醒）。
  Future<void> _toggleExpiryAck() async {
    final record = await _currentExpiry();
    if (!mounted) return;
    if (record == null) {
      setState(() {
        _errorText = '这件物品已经不在了，没法操作。';
        _noticeText = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _clearFeedbackState();
    });
    String? failure;
    String notice;
    try {
      if (record.ackAt == null) {
        final saved = await ref
            .read(expiryRepositoryProvider)
            .update(record.copyWith(ackAt: todayIso()));
        // ⚠️ 与对话 expiry.ack 同款：先别提醒 → 撤掉该物品的准点预排。
        await cancelScheduledFor(saved.id);
        notice = '已先别提醒；物品还在台账和统计里，只是先不提醒。';
      } else {
        await ref
            .read(expiryRepositoryProvider)
            .update(record.copyWith(clearAckAt: true));
        notice = '已恢复提醒。';
      }
    } on ToolWriteException catch (error) {
      failure = error.reason;
      notice = '';
    } on ToolReadException {
      failure = '数据读不出来，这次没有改动任何数据。';
      notice = '';
    } on Object {
      failure = '操作失败，记录仍保留，可重试。';
      notice = '';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (failure != null) {
        _errorText = failure;
      } else {
        _noticeText = notice;
      }
    });
  }

  /// 「标记已处理 / 恢复管理」（批 10 · S03-1；写 / 清 handledAt，与对话
  /// expiry.handle 同一落库口；handle 沿对话口径带后果说明确认）。
  Future<void> _toggleExpiryHandled() async {
    final record = await _currentExpiry();
    if (!mounted) return;
    if (record == null) {
      setState(() {
        _errorText = '这件物品已经不在了，没法操作。';
        _noticeText = null;
      });
      return;
    }
    if (record.handledAt == null) {
      // ⚠️ 终局归档是单向动作 → 强确认 + 后果说明（对话 expiry.handle 口径）。
      final confirmed = await showStrongConfirm(
        context,
        title: '要把「${record.name}」标记为已处理吗？',
        scopeLines: <String>['标记后它会退出统计卡和提醒（物品本身仍留在台账里）。', '此操作不可撤销。'],
        confirmLabel: '标记为已处理',
      );
      if (!mounted || !confirmed) return; // 取消零变更（AUX-AC-34）
    }
    setState(() {
      _busy = true;
      _clearFeedbackState();
    });
    String? failure;
    String notice;
    try {
      if (record.handledAt == null) {
        final saved = await ref
            .read(expiryRepositoryProvider)
            .update(record.copyWith(handledAt: todayIso()));
        // ⚠️ 终局归档 → 撤掉该物品的准点预排（与对话 expiry.handle 同款）。
        await cancelScheduledFor(saved.id);
        notice = '已标记处理；它已退出统计卡和提醒，物品本身还留在台账里。';
      } else {
        await ref
            .read(expiryRepositoryProvider)
            .update(record.copyWith(clearHandledAt: true));
        notice = '已恢复管理；重新回到统计和提醒。';
      }
    } on ToolWriteException catch (error) {
      failure = error.reason;
      notice = '';
    } on ToolReadException {
      failure = '数据读不出来，这次没有改动任何数据。';
      notice = '';
    } on Object {
      failure = '操作失败，记录仍保留，可重试。';
      notice = '';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (failure != null) {
        _errorText = failure;
      } else {
        _noticeText = notice;
      }
    });
  }

  /// 完成（统一走 TodoCommands；已完成 → 幂等如实说明）。
  Future<void> _completeTodo() async {
    // ⚠️ 重入保护：连点两次时第二次在 setState 重建前就到了 —— 没有这道
    //   拦截会再发一条命令，命令层虽只生成一次后继，但会拿 already_done
    //   覆盖刚写的成功提示（D2 验收：连点完成仅生成一次后继）。
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _clearFeedbackState();
    });
    final outcome = await _todoWrites.complete(widget.id);
    if (!mounted) return;
    if (!outcome.ok) {
      setState(() {
        _busy = false;
        _errorText = todoReasonText(outcome.reason);
      });
      return;
    }
    var notice = '完成已保存。';
    final data = outcome.data;
    if (data is Map && data['generatedId'] is String) {
      notice = '完成已保存；重复任务已生成下一条。';
    }
    setState(() {
      _busy = false;
      _noticeText = notice;
      // ⚠️ 完成落上 → 「通知完成」未确认状态行随之掩蔽（任务面 done 为准；
      //   journal 里旧通知的 intent 残留是有意保留的可恢复序，不影响展示）。
      _todoPendingComplete = false;
    });
    // 完成会撤桥 / 改账 → 预览按新账态重读（只读，不写）。
    await _loadPreviewData();
  }

  /// 取消完成（批 10 · C02-1 改线：走 `TodoDcWrites.uncomplete`，**只回退
  /// 本条完成状态**；不动已生成的下一期、不增提醒额度；命令层撤销硬窗口（AD-034 起 15 秒），
  /// 超窗拒绝按诚实失败态展示）。
  Future<void> _undoCompleteTodo() async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _clearFeedbackState();
    });
    final outcome = await _todoWrites.uncomplete(widget.id);
    if (!mounted) return;
    if (!outcome.ok) {
      setState(() {
        _busy = false;
        _errorText = todoReasonText(outcome.reason);
      });
      return;
    }
    setState(() {
      _busy = false;
      // ⚠️ C02-1：旧文案「不回收已生成下一期，不增加提醒额度」描述的是
      //   undoComplete 的整体回滚语义，与本通道相反 —— 新语义下这两点
      //   天然成立，成功提示只陈述事实。
      _noticeText = '已取消完成。';
    });
    // 取消完成会重开提醒资格 → 预览按当前账态重读（只读，不写）。
    await _loadPreviewData();
  }

  /// 今日打卡（命令层只许今天；重复幂等如实说明）。
  Future<void> _checkInToday() async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _clearFeedbackState();
    });
    final outcome = await ref.read(habitsCommandsProvider).checkIn(widget.id);
    if (!mounted) return;
    if (!outcome.ok) {
      setState(() {
        _busy = false;
        _errorText = habitsReasonText(outcome.reason);
      });
      return;
    }
    setState(() {
      _busy = false;
    });
    // HabitsStore 成功写入时发出的 habits change signal 会自动刷新列表与详情。
  }

  /// 撤销今天打卡（只撤今天；未打如实说明）。
  Future<void> _uncheckToday() async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _clearFeedbackState();
    });
    final outcome = await ref
        .read(habitsCommandsProvider)
        .uncheckToday(widget.id);
    if (!mounted) return;
    if (!outcome.ok) {
      setState(() {
        _busy = false;
        _errorText = habitsReasonText(outcome.reason);
      });
      return;
    }
    setState(() {
      _busy = false;
    });
    // HabitsStore 成功写入时发出的 habits change signal 会自动刷新列表与详情。
  }

  /// 日历中的历史日期切换。成功后只清掉旧反馈，不弹出额外提示。
  Future<void> _toggleHabitDate(String dateKey) async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _clearFeedbackState();
    });
    final outcome = await ref
        .read(habitsCommandsProvider)
        .toggleDate(widget.id, dateKey);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!outcome.ok) _errorText = habitsReasonText(outcome.reason);
    });
  }

  void _clearFeedbackState() {
    _errorText = null;
    _noticeText = null;
  }

  // ── 详情组装 ──────────────────────────────────────────────────────────

  DataCenterDetail _expiryDetail(ExpiryRecord record) {
    final today = coreToday();
    final threshold = _threshold();
    // ⚠️ **批 10 · B01-3**：带年份守卫的状态（到期日年份 >9999 → invalid，
    //   与 core 移植层同源；不再「统计显示时间充足、提醒层落 invalid」）。
    final status = guardedStatusOf(record, today, threshold);
    final days = remainingDaysOf(record, today);
    final expiryDate = effectiveExpiryDate(record);
    // ⚠️ **批 10 · B01-2**：存量开封单位 'y' 按导入容错口径**按月解释**
    //   （PRD §7.1 只有 m/d；引擎口径本就按月）→ 详情如实标注，不再按
    //   「年」展示成另一条到期日。
    final openUnitLabel = record.openLifeUnit == 'y'
        ? '个月（存量「年」，已按月计）'
        : _shelfUnitLabel(record.openLifeUnit);
    return DataCenterDetail(
      module: DataCenterModule.expiry,
      title: record.name,
      statusLabel: expiryStatusLabel(status),
      danger: status == ExpiryStatus.expired,
      // dc-detail 镜头副行：胶囊 + 「到期 2026-12-07」。
      headlineNote: '到期 ${expiryDate ?? '未填到期日'}',
      guideDraft: DataCenterModule.expiry.guideDraft(record.name),
      fields: <DataCenterField>[
        DataCenterField(label: '名称', value: record.name),
        DataCenterField(label: '分类', value: record.categoryName),
        DataCenterField(
          label: '到期方式',
          value: switch (expirySource(record)) {
            'direct' => '直填到期日',
            'shelf' => '生产日期 + 保质期',
            'open' => '开封日期 + 开封后期限',
            _ => '未定期',
          },
        ),
        DataCenterField(label: '状态', value: expiryStatusLabel(status)),
        DataCenterField(
          label: '剩余天数',
          value: status == ExpiryStatus.invalid
              ? '—'
              : remainingDaysLabel(days),
          numeric: true,
        ),
        DataCenterField(label: '到期日', value: expiryDate ?? '未填到期日'),
        DataCenterField(label: '生产日期', value: record.productionDate ?? '未填'),
        DataCenterField(
          label: '保质期',
          value: record.shelfLifeValue == null
              ? '未填'
              : '${record.shelfLifeValue} ${_shelfUnitLabel(record.shelfLifeUnit)}',
        ),
        DataCenterField(label: '开封日期', value: record.openDate ?? '未开封'),
        DataCenterField(
          label: '开封后期限',
          value: record.openLifeValue == null
              ? '未填'
              : '${record.openLifeValue} $openUnitLabel',
        ),
        if (record.directExpiryDate != null &&
            record.directExpiryDate != expiryDate)
          DataCenterField(label: '直填到期日', value: record.directExpiryDate!),
        DataCenterField(label: '先别提醒于', value: record.ackAt ?? '未静默'),
        DataCenterField(label: '已处理于', value: record.handledAt ?? '未处理'),
        DataCenterField(
          label: '记录日期',
          value: record.createdAt.isEmpty ? '未知' : record.createdAt,
        ),
      ],
    );
  }

  DataCenterDetail _ledgerDetail(LedgerRecord record) {
    return DataCenterDetail(
      module: DataCenterModule.ledger,
      title:
          '${directionLabel(record.direction)} · ${formatMoney(record.amountCents)}',
      statusLabel: record.edited ? '已修改' : null,
      headlineNote: record.dateKey,
      guideDraft: DataCenterModule.ledger.guideDraft(
        formatMoney(record.amountCents),
      ),
      fields: <DataCenterField>[
        DataCenterField(
          label: '金额',
          value: formatMoney(record.amountCents),
          numeric: true,
        ),
        DataCenterField(label: '方向', value: directionLabel(record.direction)),
        DataCenterField(label: '分类', value: record.categoryName),
        DataCenterField(label: '日期', value: record.dateKey),
        DataCenterField(
          label: '备注',
          value: record.note.isEmpty ? '无' : record.note,
        ),
        DataCenterField(label: '来源', value: _sourceLabel(record.source)),
        DataCenterField(label: '是否修改过', value: record.edited ? '是' : '否'),
      ],
    );
  }

  DataCenterDetail _todoDetail(TodoRecord record) {
    final done = record.completedAt != null;
    return DataCenterDetail(
      module: DataCenterModule.todo,
      title: record.title,
      statusLabel: done ? '已完成' : '未完成',
      headlineNote: record.dueDate ?? '未定日期',
      guideDraft: DataCenterModule.todo.guideDraft(record.title),
      fields: <DataCenterField>[
        DataCenterField(label: '到期日', value: record.dueDate ?? '未定日期'),
        // ⚠️ 批 9 v2：null = 仅日期任务（≠ 当日 00:00 截止，§2.2）。
        DataCenterField(label: '截止时刻', value: record.dueTime ?? '仅日期，未定时刻'),
        DataCenterField(label: '提醒', value: reminderLabel(record.reminder)),
        // ⚠️ **批 10 · S10-8 / S03-2**：详情「提醒」字段下展开**同源**预览
        //   （基础提醒点 / 免打扰后目标 / 当前状态；与表单同一纯函数）。
        //   读不到设置 / 时区 / 账 → 不示预览（不编数字、不猜状态）。
        ..._reminderPreviewFields(record, done),
        DataCenterField(
          label: '提醒方式',
          value: reminderChannelLabel(record.reminder),
        ),
        DataCenterField(
          label: '提醒声音',
          value: reminderSoundLabel(record.reminder),
        ),
        DataCenterField(label: '重复规则', value: _repeatLabel(record.repeat)),
        DataCenterField(
          label: '备注',
          value: record.note.isEmpty ? '无' : record.note,
        ),
        DataCenterField(label: '来源', value: _sourceLabel(record.source)),
        DataCenterField(
          label: '完成时刻',
          value: record.completedAt == null
              ? '未完成'
              : _millisLabel(record.completedAt!),
        ),
        DataCenterField(
          label: '创建时刻',
          value: record.createdAt == 0 ? '未知' : _millisLabel(record.createdAt),
        ),
      ],
    );
  }

  /// 详情页的提醒预览三行（+ 可选说明）。
  ///
  /// ⚠️ **同源不变量**：`task` 规格经 [reminderTaskSpecOfFields]（内部即
  ///   `reminderTaskSpecOf`）同一映射构造，计划经 `planTodoReminder` 同一入口
  ///   算——与发布门 / 排程指挥器 / 表单预览**同一份数字**。
  /// ⚠️ 账 → 状态行（已投递 / 已跳过 / 已取消 / 窗内迟发）；无账 = 尚未建立。
  /// ⚠️ **输入读不到也出声**：给三行占位 + [kReminderPreviewUnavailable]，
  ///   不静默消失（否则会被读成「没有提醒」）。
  List<DataCenterField> _reminderPreviewFields(TodoRecord record, bool done) {
    final inputs = _previewInputs;
    if (inputs == null) {
      return <DataCenterField>[
        const DataCenterField(
          label: kReminderPreviewBaseLabel,
          value: _kPreviewPlaceholder,
        ),
        const DataCenterField(
          label: kReminderPreviewDeferredLabel,
          value: _kPreviewPlaceholder,
        ),
        DataCenterField(
          label: kReminderPreviewStatusLabel,
          value: _previewInputsFailed
              ? kReminderPreviewUnavailable
              : '正在按当前设备时区与全局设置计算…',
        ),
      ];
    }
    final ledger = _ledger;
    final preview = buildReminderPreview(
      task: reminderTaskSpecOfFields(
        dueDate: record.dueDate,
        dueTime: record.dueTime,
        reminder: record.reminder,
      ),
      settings: inputs.settings,
      zone: inputs.zone,
      nowMs: coreNow().millisecondsSinceEpoch,
      ledgerState: ledger?['state'] as String?,
      publishState: ledger?['publishState'] as String?,
      reminderSwitchOn: inputs.reminderSwitchOn,
      taskDone: done,
    );
    return <DataCenterField>[
      DataCenterField(
        label: kReminderPreviewBaseLabel,
        value: preview.basePointText,
      ),
      DataCenterField(
        label: kReminderPreviewDeferredLabel,
        value: preview.deferredText,
      ),
      DataCenterField(
        label: kReminderPreviewStatusLabel,
        value: preview.statusText,
      ),
      if (preview.note != null)
        DataCenterField(label: '预览说明', value: preview.note!),
    ];
  }

  DataCenterDetail _weightDetail(
    WeightEntry record,
    String unit,
    int? targetGrams,
  ) {
    final value = weightFromGrams(record.grams, unit);
    final decimals = unit == 'lb' ? 2 : 1;
    String formatGrams(int grams) {
      final shown = weightFromGrams(grams, unit);
      return shown == null
          ? '—'
          : '${shown.toStringAsFixed(decimals)} ${_unitLabel(unit)}';
    }

    final targetText = targetGrams == null ? '未设置' : formatGrams(targetGrams);
    final differenceText = targetGrams == null
        ? '未设置目标'
        : record.grams == targetGrams
        ? '与目标相同'
        : record.grams > targetGrams
        ? '高于目标 ${formatGrams(record.grams - targetGrams)}'
        : '低于目标 ${formatGrams(targetGrams - record.grams)}';
    return DataCenterDetail(
      module: DataCenterModule.weight,
      title: value == null
          ? '—'
          : '${value.toStringAsFixed(decimals)} ${_unitLabel(unit)}',
      statusLabel: record.edited ? '已修改' : null,
      // dc-detail-weight 镜头副行：日期（无状态胶囊时只给日期）。
      headlineNote: record.dateKey,
      guideDraft: DataCenterModule.weight.guideDraft(record.dateKey),
      fields: <DataCenterField>[
        DataCenterField(
          label: '体重',
          value: value == null
              ? '—'
              : '${value.toStringAsFixed(decimals)} ${_unitLabel(unit)}',
          numeric: true,
        ),
        DataCenterField(label: '录入单位', value: _unitLabel(record.unit)),
        DataCenterField(label: '目标体重', value: targetText, numeric: true),
        DataCenterField(label: '与目标差值', value: differenceText, numeric: true),
        DataCenterField(label: '日期', value: record.dateKey),
        DataCenterField(
          label: '备注',
          value: record.note.isEmpty ? '无' : record.note,
        ),
        DataCenterField(label: '来源', value: _sourceLabel(record.source)),
        DataCenterField(label: '是否修改过', value: record.edited ? '是' : '否'),
      ],
    );
  }

  /// 睡眠详情（时长 + 起止时刻 + 日期；**只呈现事实，不评价**）。
  DataCenterDetail _sleepDetail(SleepEntry record) {
    return DataCenterDetail(
      module: DataCenterModule.sleep,
      title: sleepFormatDuration(record.minutes),
      statusLabel: record.edited ? '已修改' : null,
      headlineNote: record.dateKey,
      guideDraft: DataCenterModule.sleep.guideDraft(record.dateKey),
      fields: <DataCenterField>[
        DataCenterField(
          label: '时长',
          value: sleepFormatDuration(record.minutes),
          numeric: true,
        ),
        DataCenterField(
          label: '时间',
          value: '${record.bedtime}–${record.wakeTime}',
        ),
        DataCenterField(label: '日期', value: record.dateKey),
        DataCenterField(
          label: '备注',
          value: record.note.isEmpty ? '无' : record.note,
        ),
        DataCenterField(label: '来源', value: _sourceLabel(record.source)),
        DataCenterField(label: '是否修改过', value: record.edited ? '是' : '否'),
      ],
    );
  }

  DataCenterDetail _notesDetail(Note record) {
    final explicitTitle =
        record.title != null && record.title!.trim().isNotEmpty;
    return DataCenterDetail(
      module: DataCenterModule.notes,
      // ⚠️ 空显式标题 → 派生标题 = 正文首行（不落库，NOTE-AC-06）。
      title: noteDisplayTitle(record),
      // ⚠️ AD-039①：笔记 source 是自由 String（manual / voice / chat）。
      //   statusLabel 与下方「来源」行/列表徽标同口径（chat 不再缺标——
      //   正确性审 F-03：voice 有标而 chat 无标不一致）。
      statusLabel: record.source == 'voice'
          ? '语音'
          : record.source == 'chat'
          ? '对话'
          : null,
      headlineNote: '更新于 ${_millisLabel(record.updatedAt)}',
      guideDraft: DataCenterModule.notes.guideDraft(noteDisplayTitle(record)),
      fields: <DataCenterField>[
        DataCenterField(
          label: '标题',
          value: explicitTitle ? record.title! : '未填（按正文首行显示）',
        ),
        DataCenterField(label: '更新时间', value: _millisLabel(record.updatedAt)),
        // ⚠️ Note.source 是 String（manual / voice / chat），与 RecordSource
        //   不是一套枚举；标签映射与 `_sourceLabel` 同口径（AD-039①）。
        DataCenterField(
          label: '来源',
          value: record.source == 'voice'
              ? '语音'
              : record.source == 'chat'
              ? '对话'
              : '手动',
        ),
        DataCenterField(label: '创建时间', value: _millisLabel(record.createdAt)),
        // ⚠️ P1-6：标签与附件摘要（字段值完整可见，不截断，AUX-AC-09）。
        DataCenterField(
          label: '标签',
          value: record.tags.isEmpty ? '未设置' : record.tags.join('、'),
        ),
        if (record.attachmentSummary != null &&
            record.attachmentSummary!.isNotEmpty)
          DataCenterField(label: '附件摘要', value: record.attachmentSummary!),
      ],
    );
  }

  DataCenterDetail _scheduleDetail(ScheduleEvent record) {
    return DataCenterDetail(
      module: DataCenterModule.schedule,
      title: record.title,
      statusLabel: scheduleRepeatLabel(record.repeat),
      headlineNote:
          '${scheduleDisplayDates(record, record.startDate)} ${scheduleDisplayTime(record)}',
      guideDraft: DataCenterModule.schedule.guideDraft(record.title),
      fields: <DataCenterField>[
        DataCenterField(
          label: '时间',
          value:
              '${scheduleDisplayDates(record, record.startDate)} ${scheduleDisplayTime(record)}',
        ),
        DataCenterField(
          label: '地点',
          value: record.location != null && record.location!.isNotEmpty
              ? record.location!
              : '未填',
        ),
        DataCenterField(label: '重复', value: scheduleRepeatLabel(record.repeat)),
        DataCenterField(label: '提醒', value: reminderLabel(record.reminder)),
        DataCenterField(
          label: '提醒方式',
          value: reminderChannelLabel(record.reminder),
        ),
        DataCenterField(
          label: '提醒声音',
          value: reminderSoundLabel(record.reminder),
        ),
        DataCenterField(
          label: '关联待办',
          value: record.linkedTodoId != null && record.linkedTodoId!.isNotEmpty
              ? '已关联（可点「查看关联待办」）'
              : '未关联',
        ),
        DataCenterField(label: '创建时间', value: _millisLabel(record.createdAt)),
        DataCenterField(label: '更新时间', value: _millisLabel(record.updatedAt)),
      ],
    );
  }

  /// 日程转待办（P1-1 互链入口；同一场只建一次，成功后跳到新待办详情）。
  Future<void> _toTodoFromSchedule() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _errorText = null;
    });
    final outcome = await ref
        .read(scheduleCommandsProvider)
        .toTodo(widget.id, source: 'manual');
    if (!mounted) return;
    if (!outcome.ok) {
      setState(() {
        _busy = false;
        _errorText = scheduleReasonText(outcome.reason);
      });
      return;
    }
    setState(() => _busy = false);
    final data = outcome.data;
    final todoId = data is Map<String, dynamic>
        ? data['todoId'] as String?
        : null;
    if (todoId == null || todoId.isEmpty) return;
    await Navigator.of(context).push(
      IslandRoute<void>(
        builder: (BuildContext context) =>
            ModuleDetailPage(module: DataCenterModule.todo, id: todoId),
      ),
    );
  }

  /// 打开已关联的待办详情。
  Future<void> _openLinkedTodo() async {
    final read = await ref.read(scheduleListProvider.future);
    if (!mounted || read.failed) return;
    final record = _find(read.value!, widget.id, (ScheduleEvent e) => e.id);
    final linked = record?.linkedTodoId;
    if (linked == null || linked.isEmpty) return;
    await Navigator.of(context).push(
      IslandRoute<void>(
        builder: (BuildContext context) =>
            ModuleDetailPage(module: DataCenterModule.todo, id: linked),
      ),
    );
  }

  DataCenterDetail _habitsDetail(Habit record) {
    return DataCenterDetail(
      module: DataCenterModule.habits,
      title: record.name,
      guideDraft: DataCenterModule.habits.guideDraft(record.name),
      fields: <DataCenterField>[
        DataCenterField(label: '创建日期', value: record.createdAtLocalDay),
      ],
    );
  }

  /// 打卡记录 → 纯函数入参（裸 Map 形态）。
  List<Map<String, dynamic>> _rawCheckins(List<CheckIn> checkins) {
    return checkins
        .map(
          (CheckIn c) => <String, dynamic>{
            'habitId': c.habitId,
            'dateKey': c.dateKey,
          },
        )
        .toList();
  }

  // ── 页脚（次要可选出口） ───────────────────────────────────────────────

  /// 页脚固定条（**次要可选出口**：到对话中修改这条；只填输入框，不自动发送）。
  ///
  /// ⚠️ **批 11 S11-4 · AD-036**：todo 且有截止时刻的条目追加次级按钮
  ///   「设为系统闹钟」（截止时刻 + 标题请求系统设置）；
  ///   仅日期条目（[alarmPrefill] 为 null）不出该按钮。
  ///   窄屏 / 大字号下用 Wrap（放不下自动换行，与动作行同口径）。
  Widget _footer(
    BuildContext context,
    WidgetRef ref,
    AppTokenSet tokens,
    DataCenterDetail detail,
    _AlarmPrefill? alarmPrefill,
  ) {
    return Container(
      key: const Key('dc-detail-footer'),
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          OutlinedButton(
            onPressed: () {
              final draft = detail.guideDraft;
              if (draft == null) return;
              backToChatWithDraft(context, ref, draft);
            },
            style: recordActionStyle(tokens),
            child: const Text('到对话中修改这条'),
          ),
          if (alarmPrefill != null)
            OutlinedButton(
              onPressed: () => _launchSystemAlarm(alarmPrefill),
              style: recordActionStyle(tokens),
              child: const Text('设为系统闹钟'),
            ),
        ],
      ),
    );
  }

  /// 系统时钟只反馈请求是否发出。
  Future<void> _launchSystemAlarm(_AlarmPrefill prefill) async {
    final launched = await launchSystemAlarmClock(
      hour: prefill.hour,
      minute: prefill.minute,
      label: prefill.label,
    );
    if (!mounted) return;
    setState(() {
      if (launched) {
        final time = alarmTimeLabel(prefill.hour, prefill.minute);
        _noticeText = '已向系统时钟发送 $time 的闹钟请求。';
        _errorText = null;
      } else {
        _errorText = '没能打开系统时钟应用，请手动到系统时钟里设置。';
        _noticeText = null;
      }
    });
  }

  // ── 工具 ──────────────────────────────────────────────────────────────

  /// 按 id 找条目。
  T? _find<T>(List<T> records, String id, String Function(T) keyOf) {
    for (final record in records) {
      if (keyOf(record) == id) return record;
    }
    return null;
  }

  /// 临期阈值（取信封里的设置）。
  int _threshold() {
    final value = getDB()?['threshold'];
    return value is num ? value.toInt() : 7;
  }

  /// 来源标签（AD-039①：chat = 对话）。
  String _sourceLabel(RecordSource source) => switch (source) {
    RecordSource.voice => '语音',
    RecordSource.chat => '对话',
    RecordSource.device => '设备同步',
    RecordSource.manual => '手动',
  };

  /// 重复规则标签。
  String _repeatLabel(String? repeat) {
    switch (repeat) {
      case null:
        return '不重复';
      case '':
        return '不重复';
      case 'daily':
        return '每天';
      case 'weekly':
        return '每周';
      case 'monthly':
        return '每月';
      case 'yearly':
        return '每年';
      default:
        return repeat;
    }
  }

  /// 保质期单位标签。
  String _shelfUnitLabel(String? unit) {
    switch (unit) {
      case 'y':
        return '年';
      case 'm':
        return '个月';
      case 'd':
        return '天';
      default:
        return unit ?? '天';
    }
  }

  /// 体重单位标签。
  String _unitLabel(String unit) {
    switch (unit) {
      case 'kg':
        return '公斤';
      case 'jin':
        return '斤';
      case 'lb':
        return '磅';
      default:
        return unit;
    }
  }

  /// 毫秒 → 可读时刻。
  String _millisLabel(int millis) {
    final at = DateTime.fromMillisecondsSinceEpoch(millis);
    final y = at.year.toString().padLeft(4, '0');
    final m = at.month.toString().padLeft(2, '0');
    final d = at.day.toString().padLeft(2, '0');
    final hh = at.hour.toString().padLeft(2, '0');
    final mm = at.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }
}
