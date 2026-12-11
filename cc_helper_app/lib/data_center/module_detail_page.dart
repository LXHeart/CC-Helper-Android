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
//   · 习惯今天动作保持原签名；历史打卡 / 撤销经命令层临界区校验。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:material_ui/material_ui.dart';

import '../agent/commands/command_outcome.dart';
import '../agent/commands/habit_commands.dart' show habitTodayKey;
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
import '../notify/notify_hooks.dart' show cancelScheduledFor;
import '../notify/reminder_preview.dart';
import '../notify/todo_complete_action.dart'
    show TodoCompleteJournal, defaultTodoCompleteJournal;
import '../settings/settings_widgets.dart' show showStrongConfirm;
import '../storage/envelope.dart' show CheckIn, Habit, Note, ScheduleEvent;
import '../tokens/app_tokens.dart';
import 'data_center_controller.dart';
import 'data_center_models.dart';
import 'data_center_widgets.dart';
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
    this.enabled = true,
  });

  /// 动作文案（**有文字**，不只靠颜色）。
  final String label;

  /// 点击回调。
  final VoidCallback onTap;

  /// 是否主动作（primary 实底）。
  final bool primary;

  /// 是否危险动作（删除 → 危险色 + 文字）。
  final bool danger;

  /// 是否可点（不可用时**置灰但仍渲染**；如习惯今日状态二选一的另一端）。
  final bool enabled;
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

  /// 「设为系统闹钟」的预填（批 11 S11-4 · AD-036）。
  ///
  /// ⚠️ 仅 todo 且**有截止时刻**的条目才给（`dueTime` 非空且能解析成
  ///   HH:mm）；仅日期条目为 null → 页脚不出按钮。
  final _AlarmPrefill? alarmPrefill;
}

/// 「设为系统闹钟」按钮的预填参数（时刻 + 标签；批 11 S11-4 · AD-036）。
class _AlarmPrefill {
  /// 构造预填。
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

  @override
  ConsumerState<ModuleDetailPage> createState() => _ModuleDetailPageState();
}

class _ModuleDetailPageState extends ConsumerState<ModuleDetailPage> {
  bool _busy = false;

  /// 当前正在写入的历史打卡日期（忙时日历所有日期操作均禁用）。
  String? _busyHabitDateKey;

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
      // dc-detail 镜头：「编辑」（习惯 =「改名」）移到顶栏右侧；对象不在
      // （加载 / 失败 / 已删）时不给编辑入口，避免对着失效对象开表单。
      appBar: DataCenterAppBar(
        title: widget.module.detailTitle,
        actions: _alive()
            ? <Widget>[
                TextButton(
                  key: const Key('dc-detail-edit'),
                  onPressed: _busy ? null : () => _openForm(context),
                  style: TextButton.styleFrom(
                    foregroundColor: tokens.color('blue-d'),
                    minimumSize: const Size(44, 44),
                  ),
                  child: Text(
                    widget.module == DataCenterModule.habits ? '改名' : '编辑',
                  ),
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
            //   「设为系统闹钟」（用截止时刻 + 标题预填拉起系统时钟，保存与否
            //   由用户在系统 UI 决定）；仅日期条目（dueTime 为空）不出按钮。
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
                    _weightDetail(record, data.unit),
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
            final checkedToday = habit_fn.habitHasCheckedOn(
              <String, dynamic>{'id': record.id},
              _rawCheckins(data.checkins),
              data.todayKey,
            );
            return _ResolvedDetail(_habitsDetail(record, data), <_DetailAction>[
              // ⚠️ dc-habit 镜头：动作区同排画「撤销今天打卡」+「今天打卡」
              //   两个钮，但语义保持 checkedToday **互斥**——不可用的一端置灰
              //   仍渲染，不出现双活钮（「改名」已移顶栏右侧）。
              _DetailAction(
                label: '撤销今天打卡',
                onTap: _uncheckToday,
                enabled: checkedToday,
              ),
              _DetailAction(
                label: '今天打卡',
                onTap: _checkInToday,
                primary: true,
                enabled: !checkedToday,
              ),
              _deleteAction(checkinCount: _checkinCount(data.checkins)),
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
                : _ResolvedDetail(
                    _sleepDetail(record),
                    <_DetailAction>[_deleteAction()],
                  );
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
            children: <Widget>[
              // dc-detail 镜头 dhead：对象标题 24/700 + 副行（胶囊 + 到期日 /
              // 日期等说明）。
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    detail.title,
                    style: TextStyle(
                      fontSize: AppFontScale.h3.size,
                      fontWeight: AppFontScale.h3.weight,
                      color: tokens.color('text'),
                    ),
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
              Container(
                key: const Key('dc-detail-fields-card'),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sp4,
                  vertical: AppSpacing.sp2,
                ),
                decoration: BoxDecoration(
                  color: tokens.color('card'),
                  borderRadius: BorderRadius.all(tokens.radius('r-xl')),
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
              // dc-detail 镜头：动作钮随内容滚动（ghost 胶囊同排 + 删除整宽）。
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
    return HabitHistoryCalendar(
      habitId: habit.id,
      createdAtLocalDay: habit.createdAtLocalDay,
      checkins: _rawCheckins(data.checkins),
      todayKey: data.todayKey,
      onToggleDay: _toggleHabitDay,
      busy: _busy,
      busyDateKey: _busyHabitDateKey,
    );
  }

  /// 动作区（dc-detail 镜头：随内容滚动；ghost 无描边胶囊与 primary 同排、
  /// 放不下整体换行；删除 danger 整宽在最下）。
  Widget _actionsSection(AppTokenSet tokens, List<_DetailAction> actions) {
    final ghosts = actions
        .where((_DetailAction a) => !a.primary && !a.danger)
        .toList();
    final primaries = actions.where((_DetailAction a) => a.primary).toList();
    final dangers = actions.where((_DetailAction a) => a.danger).toList();
    final hasRow = ghosts.isNotEmpty || primaries.isNotEmpty;
    return Container(
      key: const Key('dc-detail-action-bar'),
      padding: const EdgeInsets.only(top: AppSpacing.sp3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (hasRow)
            Wrap(
              spacing: AppSpacing.sp3,
              runSpacing: AppSpacing.sp2,
              children: <Widget>[
                for (final _DetailAction action in ghosts)
                  FilledButton(
                    onPressed: (_busy || !action.enabled) ? null : action.onTap,
                    style: FilledButton.styleFrom(
                      // .btn.ghost：block 底、无描边、纯文字（C4）。
                      backgroundColor: tokens.color('block'),
                      foregroundColor: tokens.color('text'),
                      disabledForegroundColor: tokens.color('faint'),
                      minimumSize: const Size(48, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.all(tokens.radius('r-pill')),
                      ),
                    ),
                    child: Text(
                      action.label,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                for (final _DetailAction action in primaries)
                  FilledButton(
                    onPressed: (_busy || !action.enabled) ? null : action.onTap,
                    style: FilledButton.styleFrom(
                      backgroundColor: tokens.color('blue'),
                      foregroundColor: tokens.color('chart-text'),
                      disabledForegroundColor: tokens.color('faint'),
                      minimumSize: const Size(48, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.all(tokens.radius('r-pill')),
                      ),
                    ),
                    child: Text(
                      action.label,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          for (final _DetailAction action in dangers) ...<Widget>[
            if (hasRow) const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _busy ? null : action.onTap,
                style: FilledButton.styleFrom(
                  // .btn.danger：danger-bg 底、danger 字、整宽。
                  backgroundColor: tokens.color('danger-bg'),
                  foregroundColor: tokens.color('danger'),
                  disabledForegroundColor: tokens.color('faint'),
                  minimumSize: const Size(48, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(tokens.radius('r-pill')),
                  ),
                ),
                child: Text(
                  action.label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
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

  _DetailAction _deleteAction({int checkinCount = 0}) {
    return _DetailAction(
      danger: true,
      label: '删除',
      onTap: () => _delete(checkinCount),
    );
  }

  Future<void> _openForm(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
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
  Future<void> _delete(int checkinCount) async {
    final name = await _resolveDisplayName();
    if (!mounted) return;
    if (name == null) {
      setState(() {
        _errorText = '这条记录已经不在了，没法删除。';
        _noticeText = null;
      });
      return;
    }
    final copy = deleteConfirmCopyOf(
      widget.module,
      name: name,
      checkinCount: checkinCount,
    );
    final confirmed = await showStrongConfirm(
      context,
      title: copy.title,
      scopeLines: copy.scopeLines,
      confirmLabel: copy.confirmLabel,
    );
    if (!mounted || !confirmed) return; // 取消零变更（AUX-AC-34）
    setState(() {
      _busy = true;
      _errorText = null;
      _noticeText = null;
    });
    String? failure;
    try {
      switch (widget.module) {
        case DataCenterModule.expiry:
          final ok = await ref.read(expiryRepositoryProvider).remove(widget.id);
          if (!ok) failure = '这件物品已经不在了，删除没落上。';
          break;
        case DataCenterModule.ledger:
          final ok = await ref.read(ledgerRepositoryProvider).remove(widget.id);
          if (!ok) failure = '这笔记账已经不在了，删除没落上。';
          break;
        case DataCenterModule.todo:
          final outcome = await _todoWrites.delete(widget.id);
          if (!outcome.ok) failure = todoReasonText(outcome.reason);
          break;
        case DataCenterModule.weight:
          final ok = await ref.read(weightRepositoryProvider).remove(widget.id);
          if (!ok) failure = '这条体重记录已经不在了，删除没落上。';
          break;
        case DataCenterModule.notes:
          final outcome = await ref
              .read(notesCommandsProvider)
              .delete(widget.id);
          if (!outcome.ok) failure = notesReasonText(outcome.reason);
          break;
        case DataCenterModule.habits:
          final outcome = await ref
              .read(habitsCommandsProvider)
              .delete(widget.id);
          if (!outcome.ok) failure = habitsReasonText(outcome.reason);
          break;
        case DataCenterModule.schedule:
          final outcome = await ref
              .read(scheduleCommandsProvider)
              .delete(widget.id);
          if (!outcome.ok) failure = scheduleReasonText(outcome.reason);
          break;
        case DataCenterModule.sleep:
          final ok = await ref.read(sleepRepositoryProvider).remove(widget.id);
          if (!ok) failure = '这条睡眠记录已经不在了，删除没落上。';
          break;
      }
    } on ToolWriteException catch (error) {
      failure = error.reason;
    } on ToolReadException {
      failure = '数据读不出来，这次没有改动任何数据。';
    } on Object {
      failure = '删除失败，记录仍保留，可重试。';
    }
    if (!mounted) return;
    if (failure != null) {
      // ⚠️ 写失败保留对象、不导航到假空态（§4.4 / OV-2）。
      setState(() {
        _busy = false;
        _errorText = failure;
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  /// 删除确认用的展示名（详情标题 = 对象名）。
  Future<String?> _resolveDisplayName() async {
    try {
      switch (widget.module) {
        case DataCenterModule.expiry:
          final read = await ref.read(expiryListProvider.future);
          if (read.failed) return null;
          final record = _find(
            read.value!.records,
            widget.id,
            (ExpiryRecord r) => r.id,
          );
          return record?.name;
        case DataCenterModule.ledger:
          final read = await ref.read(ledgerListProvider.future);
          if (read.failed) return null;
          final record = _find(
            read.value!.records,
            widget.id,
            (LedgerRecord r) => r.id,
          );
          if (record == null) return null;
          return '${directionLabel(record.direction)} · ${formatMoney(record.amountCents)}';
        case DataCenterModule.todo:
          final read = await ref.read(todoListProvider.future);
          if (read.failed) return null;
          final record = _find(read.value!, widget.id, (TodoRecord r) => r.id);
          return record?.title;
        case DataCenterModule.weight:
          final read = await ref.read(weightListProvider.future);
          if (read.failed) return null;
          final record = _find(
            read.value!.entries,
            widget.id,
            (WeightEntry e) => e.id,
          );
          if (record == null) return null;
          final unit = read.value!.unit;
          final value = weightFromGrams(record.grams, unit);
          return value == null
              ? record.dateKey
              : '${value.toStringAsFixed(unit == 'lb' ? 2 : 1)} ${_unitShort(unit)}';
        case DataCenterModule.notes:
          final read = await ref.read(notesListProvider.future);
          if (read.failed) return null;
          final record = _find(read.value!, widget.id, (Note n) => n.id);
          return record == null ? null : noteDisplayTitle(record);
        case DataCenterModule.habits:
          final read = await ref.read(habitsListProvider.future);
          if (read.failed) return null;
          final record = _find(
            read.value!.habits,
            widget.id,
            (Habit h) => h.id,
          );
          return record?.name;
        case DataCenterModule.schedule:
          final read = await ref.read(scheduleListProvider.future);
          if (read.failed) return null;
          final record = _find(
            read.value!,
            widget.id,
            (ScheduleEvent e) => e.id,
          );
          return record?.title;
        case DataCenterModule.sleep:
          final read = await ref.read(sleepListProvider.future);
          if (read.failed) return null;
          final record = _find(
            read.value!.entries,
            widget.id,
            (SleepEntry e) => e.id,
          );
          if (record == null) return null;
          return '${sleepFormatDuration(record.minutes)}（${record.dateKey}）';
      }
    } on Object {
      return null;
    }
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
    final already = (outcome.data is Map)
        ? (outcome.data! as Map)['alreadyChecked'] == true
        : false;
    setState(() {
      _busy = false;
      // ⚠️ 幂等如实说明（HABIT-AC-02 口径：第二次如实回复已打过）。
      _noticeText = already ? '今天已打卡，不重复记。' : '今天已打卡。';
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
    final wasChecked = (outcome.data is Map)
        ? (outcome.data! as Map)['wasChecked'] == true
        : false;
    setState(() {
      _busy = false;
      _noticeText = wasChecked ? '已撤销今天打卡。' : '今天尚未打卡。';
    });
    // HabitsStore 成功写入时发出的 habits change signal 会自动刷新列表与详情。
  }

  /// 切换指定历史日期的打卡状态（与今天的动作共用 `_busy` 互斥锁）。
  Future<void> _toggleHabitDay(String dateKey, bool currentlyChecked) async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _busyHabitDateKey = dateKey;
      _clearFeedbackState();
    });
    CommandOutcome outcome;
    try {
      final commands = ref.read(habitsCommandsProvider);
      outcome = currentlyChecked
          ? await commands.uncheckOnDate(widget.id, dateKey)
          : await commands.checkInOnDate(widget.id, dateKey);
    } on Object {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _busyHabitDateKey = null;
        _errorText = habitsReasonText(CommandOutcome.reasonSaveFailed);
      });
      return;
    }
    if (!mounted) return;
    if (!outcome.ok) {
      setState(() {
        _busy = false;
        _busyHabitDateKey = null;
        _errorText = habitsReasonText(outcome.reason);
      });
      return;
    }
    final changed = currentlyChecked
        ? (outcome.data is Map && (outcome.data! as Map)['wasChecked'] == true)
        : (outcome.data is Map &&
              (outcome.data! as Map)['alreadyChecked'] != true);
    setState(() {
      _busy = false;
      _busyHabitDateKey = null;
      _noticeText = !changed
          ? currentlyChecked
                ? '该日期尚未打卡。'
                : '该日期已打卡，不重复记。'
          : currentlyChecked
          ? '已撤销 $dateKey 的打卡。'
          : dateKey == habitTodayKey()
          ? '今天已打卡。'
          : '已补打 $dateKey 的卡。';
    });
    // HabitsStore 写成功时已同步发 habits change signal：列表 / 详情 provider
    // 自动重算，widget projection engine 也订阅同一信号并刷新桌面小组件；
    // 此处不重复 invalidate，避免一次写入触发两轮并发读刷新覆盖反馈状态。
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
        DataCenterField(label: '分类', value: record.categoryName),
        DataCenterField(label: '状态', value: expiryStatusLabel(status)),
        DataCenterField(
          label: '剩余天数',
          value: remainingDaysLabel(days),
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
        DataCenterField(label: '直填到期日', value: record.directExpiryDate ?? '未填'),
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

  DataCenterDetail _weightDetail(WeightEntry record, String unit) {
    final value = weightFromGrams(record.grams, unit);
    return DataCenterDetail(
      module: DataCenterModule.weight,
      title: value == null
          ? '—'
          : '${value.toStringAsFixed(unit == 'lb' ? 2 : 1)} ${_unitLabel(unit)}',
      statusLabel: record.edited ? '已修改' : null,
      // dc-detail-weight 镜头副行：日期（无状态胶囊时只给日期）。
      headlineNote: record.dateKey,
      guideDraft: DataCenterModule.weight.guideDraft(record.dateKey),
      fields: <DataCenterField>[
        DataCenterField(
          label: '体重',
          value: value == null
              ? '—'
              : '${value.toStringAsFixed(unit == 'lb' ? 2 : 1)} ${_unitLabel(unit)}',
          numeric: true,
        ),
        DataCenterField(label: '录入单位', value: _unitLabel(record.unit)),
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
      MaterialPageRoute<void>(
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
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            ModuleDetailPage(module: DataCenterModule.todo, id: linked),
      ),
    );
  }

  DataCenterDetail _habitsDetail(Habit record, HabitsListData data) {
    final rawCheckins = _rawCheckins(data.checkins);
    final habitMap = <String, dynamic>{
      'id': record.id,
      'name': record.name,
      'createdAtLocalDay': record.createdAtLocalDay,
    };
    final streak = habit_fn.habitStreak(habitMap, rawCheckins, data.todayKey);
    final checkedToday = habit_fn.habitHasCheckedOn(
      habitMap,
      rawCheckins,
      data.todayKey,
    );
    return DataCenterDetail(
      module: DataCenterModule.habits,
      title: record.name,
      statusLabel: checkedToday ? '今天已打卡' : '今天未打卡',
      // dc-habit 镜头：胶囊用 ok 系；副行 = 连续天数。
      pillKind: checkedToday
          ? DataCenterPillKind.ok
          : DataCenterPillKind.neutral,
      headlineNote: '连续 $streak 天',
      guideDraft: DataCenterModule.habits.guideDraft(record.name),
      // ⚠️ dc-habit 镜头字段集：今日状态 / 连续天数 / 创建日期（无「名称」行
      //   ——标题已承载名称）。
      fields: <DataCenterField>[
        DataCenterField(label: '今日状态', value: checkedToday ? '已打卡' : '未打卡'),
        // ⚠️ 连续 = 派生值不落盘，查询时现算（复用 habit.dart，不另算第二套）。
        DataCenterField(label: '连续天数', value: '$streak 天', numeric: true),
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

  /// 该习惯的打卡条数（删除确认范围如实）。
  int _checkinCount(List<CheckIn> checkins) {
    var count = 0;
    for (final c in checkins) {
      if (c.habitId == widget.id) count += 1;
    }
    return count;
  }

  // ── 页脚（次要可选出口） ───────────────────────────────────────────────

  /// 页脚固定条（**次要可选出口**：到对话中修改这条；只填输入框，不自动发送）。
  ///
  /// ⚠️ **批 11 S11-4 · AD-036**：todo 且有截止时刻的条目追加次级按钮
  ///   「设为系统闹钟」（截止时刻 + 标题预填拉起系统时钟，保存与否由用户在
  ///   系统 UI 决定）；仅日期条目（[alarmPrefill] 为 null）不出该按钮。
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
      color: tokens.color('card'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sp4,
        AppSpacing.sp3,
        AppSpacing.sp4,
        AppSpacing.sp4,
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          OutlinedButton(
            onPressed: () {
              final draft = detail.guideDraft;
              if (draft == null) return;
              backToChatWithDraft(context, ref, draft);
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: tokens.color('blue-d'),
              side: BorderSide(color: tokens.color('faint')),
              minimumSize: const Size(0, 44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.all(tokens.radius('r-pill')),
              ),
            ),
            child: const Text(
              '到对话中修改这条',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
          if (alarmPrefill != null)
            OutlinedButton(
              onPressed: () => _launchSystemAlarm(alarmPrefill),
              style: OutlinedButton.styleFrom(
                foregroundColor: tokens.color('blue-d'),
                side: BorderSide(color: tokens.color('faint')),
                minimumSize: const Size(0, 44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(tokens.radius('r-pill')),
                ),
              ),
              child: const Text(
                '设为系统闹钟',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ),
        ],
      ),
    );
  }

  /// 「设为系统闹钟」→ 预填拉起系统时钟（fire-and-forget；**如实反馈**）。
  ///
  /// ⚠️ 保存与否由用户在系统 UI 决定：打开成功只说「已打开 + 待确认保存」，
  ///   不说「已设好」（AD-036 / OV-2）；打不开如实报错并留手动路径。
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
        _noticeText =
            '已为你打开系统闹钟（$time 预填「${prefill.label}」），'
            '确认保存后生效。';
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

/// 体重单位短名（删除确认的展示名用）。
String _unitShort(String unit) {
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
