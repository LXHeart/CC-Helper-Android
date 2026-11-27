// ============================================================================
// data_center/module_detail_page.dart —— 六模块详情页（**可写**；批 9 · S3）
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
//   · 习惯打卡 / 撤销**只动今天**（命令层唯一校验）；幂等如实说明。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:material_ui/material_ui.dart';

import '../agent/data_repositories.dart';
import '../agent/domain_models.dart';
import '../agent/expiry_rules.dart';
import '../agent/tools/ledger_tools.dart';
import '../core_logic/core/core.dart';
import '../core_logic/habit/habit.dart' as habit_fn;
import '../core_logic/weight/weight.dart';
import '../notify/notify_copy.dart';
import '../notify/todo_complete_action.dart'
    show TodoCompleteJournal, defaultTodoCompleteJournal;
import '../settings/settings_widgets.dart' show showStrongConfirm;
import '../storage/envelope.dart' show CheckIn, Habit, Note;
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
    this.danger = false,
  });

  /// 动作文案（**有文字**，不只靠颜色）。
  final String label;

  /// 点击回调。
  final VoidCallback onTap;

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
  ]);

  /// 详情数据。
  final DataCenterDetail detail;

  /// 动作行。
  final List<_DetailAction> actions;

  /// 正文（笔记域：完整正文；其余为 null）。
  final String? body;

  /// todo 域：任务当前是否已完成（「通知完成」状态行的掩蔽条件；其余域 null）。
  final bool? todoDone;
}

/// 模块详情页。
class ModuleDetailPage extends ConsumerStatefulWidget {
  /// 构造详情页。
  const ModuleDetailPage({
    super.key,
    required this.module,
    required this.id,
    this.journalFactory,
  });

  /// 所属模块。
  final DataCenterModule module;

  /// 业务 id。
  final String id;

  /// todo 完成 journal 工厂（**仅测试注入**；生产 = 文档目录既有文件）。
  final Future<TodoCompleteJournal> Function()? journalFactory;

  @override
  ConsumerState<ModuleDetailPage> createState() => _ModuleDetailPageState();
}

class _ModuleDetailPageState extends ConsumerState<ModuleDetailPage> {
  bool _busy = false;

  /// 就地错误（写失败保留对象，不导航走）。
  String? _errorText;

  /// 中性结果提示（打卡幂等 / 完成 / 撤销的事实说明）。
  String? _noticeText;

  /// todo「通知完成」是否有未确认意图（D-B9-02 状态行；null = 还没探到）。
  bool? _todoPendingComplete;

  /// todo 完成 / 撤销通道（命令层 + 下一期回滚）。
  late final TodoDcWrites _todoWrites = TodoDcWrites(ref.read(todoCommandsProvider));

  @override
  void initState() {
    super.initState();
    if (widget.module == DataCenterModule.todo) {
      _probePendingComplete();
    }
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
      appBar: DataCenterAppBar(title: widget.module.detailTitle),
      body: SafeArea(
        child: _buildBody(context, tokens),
      ),
    );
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
            final record = _find(data.records, widget.id, (ExpiryRecord r) => r.id);
            return record == null
                ? null
                : _ResolvedDetail(
                    _expiryDetail(record),
                    <_DetailAction>[
                      _editAction(),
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
            final record = _find(data.records, widget.id, (LedgerRecord r) => r.id);
            return record == null
                ? null
                : _ResolvedDetail(
                    _ledgerDetail(record),
                    <_DetailAction>[
                      _editAction(),
                      _deleteAction(),
                    ],
                  );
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
            return _ResolvedDetail(
              _todoDetail(record),
              <_DetailAction>[
                if (!done)
                  _DetailAction(label: '完成', onTap: _completeTodo)
                else
                  _DetailAction(label: '取消完成', onTap: _undoCompleteTodo),
                if (!done) _editAction(),
                _deleteAction(),
              ],
              null,
              done,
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
            final record = _find(data.entries, widget.id, (WeightEntry e) => e.id);
            return record == null
                ? null
                : _ResolvedDetail(
                    _weightDetail(record, data.unit),
                    <_DetailAction>[
                      _editAction(),
                      _deleteAction(),
                    ],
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
                : _ResolvedDetail(
                    _notesDetail(record),
                    <_DetailAction>[
                      _editAction(),
                      _deleteAction(),
                    ],
                    record.body,
                  );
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
            return _ResolvedDetail(
              _habitsDetail(record, data),
              <_DetailAction>[
                checkedToday
                    ? _DetailAction(label: '撤销今天打卡', onTap: _uncheckToday)
                    : _DetailAction(label: '今天打卡', onTap: _checkInToday),
                _DetailAction(
                  label: '改名',
                  onTap: () => _openForm(context),
                ),
                _deleteAction(checkinCount: _checkinCount(data.checkins)),
              ],
            );
          },
          retryTargets: <ProviderOrFamily>[habitsListProvider],
          failureFallback: '习惯读取失败',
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
        return _buildDetail(context, tokens, resolved.detail, resolved.actions,
            resolved.body, resolved.todoDone);
      },
      loading: () => const DataCenterSkeleton(rows: 5),
      error: (Object error, StackTrace stack) => DataCenterErrorState(
        message: failureFallback,
        onRetry: () => ref.invalidate(retryTargets.first),
      ),
    );
  }

  /// 详情内容 + 动作行 + 页脚固定引导。
  Widget _buildDetail(
    BuildContext context,
    AppTokenSet tokens,
    DataCenterDetail detail,
    List<_DetailAction> actions, [
    String? body,
    bool? todoDone,
  ]) {
    return Column(
      children: <Widget>[
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.sp4,
              AppSpacing.sp4,
              AppSpacing.sp4,
              AppSpacing.sp8,
            ),
            children: <Widget>[
              Text(
                detail.title,
                style: TextStyle(
                  fontSize: AppFontScale.h3.size,
                  fontWeight: AppFontScale.h3.weight,
                  color: tokens.color('text'),
                ),
              ),
              if (detail.statusLabel != null) ...<Widget>[
                const SizedBox(height: AppSpacing.sp2),
                _StatusPill(label: detail.statusLabel!, danger: detail.danger),
              ],
              const SizedBox(height: AppSpacing.sp3),
              Container(height: 1, color: tokens.color('line-2')),
              for (final DataCenterField field in detail.fields)
                DataCenterFieldTile(field: field),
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
                Container(height: 1, color: tokens.color('line-2')),
                const SizedBox(height: AppSpacing.sp3),
                Text(
                  '正文',
                  style: TextStyle(
                    fontSize: AppFontScale.bodySmall.size,
                    color: tokens.color('text-sub'),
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
              // 习惯：只读历史月历（复用 habit.dart 纯函数）。
              if (widget.module == DataCenterModule.habits)
                _habitCalendarSection(tokens),
            ],
          ),
        ),
        if (_errorText != null || _noticeText != null) _feedbackBar(tokens),
        _actionBar(tokens, actions),
        _footer(context, ref, tokens, detail),
      ],
    );
  }

  /// 「通知完成」未确认状态行（D-B9-02；文案取 [NotifyCopy] 闭集）。
  Widget _todoPendingCompleteRow(AppTokenSet tokens) {
    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.sp3),
      decoration: BoxDecoration(
        color: tokens.color('tag-bg'),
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
                  color: _busy
                      ? tokens.color('text-sub')
                      : tokens.color('primary-deep'),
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
    );
  }

  /// 动作行（同排横排、宽随文字、间距 ≥12；放不下整体换行）。
  Widget _actionBar(AppTokenSet tokens, List<_DetailAction> actions) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: tokens.color('surface'),
        border: Border(top: BorderSide(color: tokens.color('line'))),
      ),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sp4,
        AppSpacing.sp2,
        AppSpacing.sp4,
        AppSpacing.sp2,
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        children: <Widget>[
          for (final _DetailAction action in actions)
            OutlinedButton(
              onPressed: _busy ? null : action.onTap,
              style: OutlinedButton.styleFrom(
                foregroundColor:
                    action.danger ? tokens.color('danger') : tokens.color('primary-deep'),
                minimumSize: const Size(44, 44),
                side: BorderSide(
                  color: action.danger
                      ? tokens.color('line-danger')
                      : tokens.color('line-btn'),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(tokens.radius('r-pill')),
                ),
              ),
              child: Text(
                action.label,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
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
      color: danger ? tokens.color('danger-bg') : tokens.color('tag-bg'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sp4,
        vertical: AppSpacing.sp2,
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: AppFontScale.bodySmall.size,
          color: danger ? tokens.color('danger-deep') : tokens.color('text-2'),
        ),
      ),
    );
  }

  // ── 写动作 ────────────────────────────────────────────────────────────

  _DetailAction _editAction() {
    return _DetailAction(
      label: widget.module == DataCenterModule.habits ? '改名' : '编辑',
      onTap: () => _openForm(context),
    );
  }

  _DetailAction _deleteAction({int checkinCount = 0}) {
    return _DetailAction(danger: true, label: '删除', onTap: () => _delete(checkinCount));
  }

  void _openForm(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            ModuleFormPage(module: widget.module, id: widget.id),
      ),
    );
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
          final outcome =
              await ref.read(notesCommandsProvider).delete(widget.id);
          if (!outcome.ok) failure = notesReasonText(outcome.reason);
          break;
        case DataCenterModule.habits:
          final outcome =
              await ref.read(habitsCommandsProvider).delete(widget.id);
          if (!outcome.ok) failure = habitsReasonText(outcome.reason);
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
          final record = _find(read.value!.records, widget.id, (ExpiryRecord r) => r.id);
          return record?.name;
        case DataCenterModule.ledger:
          final read = await ref.read(ledgerListProvider.future);
          if (read.failed) return null;
          final record = _find(read.value!.records, widget.id, (LedgerRecord r) => r.id);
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
          final record =
              _find(read.value!.entries, widget.id, (WeightEntry e) => e.id);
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
          final record = _find(read.value!.habits, widget.id, (Habit h) => h.id);
          return record?.name;
      }
    } on Object {
      return null;
    }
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
  }

  /// 撤销完成（整体回滚，含已生成的下一期）。
  Future<void> _undoCompleteTodo() async {
    setState(() {
      _busy = true;
      _clearFeedbackState();
    });
    final outcome = await _todoWrites.undoComplete(widget.id);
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
      _noticeText = '已取消完成；不回收已生成下一期，不增加提醒额度。';
    });
  }

  /// 今日打卡（命令层只许今天；重复幂等如实说明）。
  Future<void> _checkInToday() async {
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
  }

  /// 撤销今天打卡（只撤今天；未打如实说明）。
  Future<void> _uncheckToday() async {
    setState(() {
      _busy = true;
      _clearFeedbackState();
    });
    final outcome = await ref.read(habitsCommandsProvider).uncheckToday(widget.id);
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
  }

  void _clearFeedbackState() {
    _errorText = null;
    _noticeText = null;
  }

  // ── 详情组装 ──────────────────────────────────────────────────────────

  DataCenterDetail _expiryDetail(ExpiryRecord record) {
    final today = coreToday();
    final threshold = _threshold();
    final status = statusOf(record, today, threshold);
    final days = remainingDaysOf(record, today);
    final expiryDate = effectiveExpiryDate(record);
    return DataCenterDetail(
      module: DataCenterModule.expiry,
      title: record.name,
      statusLabel: expiryStatusLabel(status),
      danger: status == ExpiryStatus.expired,
      guideDraft: DataCenterModule.expiry.guideDraft(record.name),
      fields: <DataCenterField>[
        DataCenterField(label: '分类', value: record.categoryName),
        DataCenterField(label: '状态', value: expiryStatusLabel(status)),
        DataCenterField(label: '剩余天数', value: remainingDaysLabel(days)),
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
              : '${record.openLifeValue} ${_shelfUnitLabel(record.openLifeUnit)}',
        ),
        DataCenterField(label: '直填到期日', value: record.directExpiryDate ?? '未填'),
        DataCenterField(label: '先别提醒于', value: record.ackAt ?? '未静默'),
        DataCenterField(label: '已处理于', value: record.handledAt ?? '未处理'),
        DataCenterField(label: '记录日期', value: record.createdAt.isEmpty ? '未知' : record.createdAt),
      ],
    );
  }

  DataCenterDetail _ledgerDetail(LedgerRecord record) {
    return DataCenterDetail(
      module: DataCenterModule.ledger,
      title: '${directionLabel(record.direction)} · ${formatMoney(record.amountCents)}',
      statusLabel: record.edited ? '已修改' : null,
      guideDraft: DataCenterModule.ledger.guideDraft(formatMoney(record.amountCents)),
      fields: <DataCenterField>[
        DataCenterField(label: '金额', value: formatMoney(record.amountCents), numeric: true),
        DataCenterField(label: '方向', value: directionLabel(record.direction)),
        DataCenterField(label: '分类', value: record.categoryName),
        DataCenterField(label: '日期', value: record.dateKey),
        DataCenterField(label: '备注', value: record.note.isEmpty ? '无' : record.note),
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
      guideDraft: DataCenterModule.todo.guideDraft(record.title),
      fields: <DataCenterField>[
        DataCenterField(
          label: '到期日',
          value: record.dueDate ?? '未定日期',
        ),
        // ⚠️ 批 9 v2：null = 仅日期任务（≠ 当日 00:00 截止，§2.2）。
        DataCenterField(label: '截止时刻', value: record.dueTime ?? '仅日期，未定时刻'),
        DataCenterField(label: '提醒', value: reminderLabel(record.reminder)),
        DataCenterField(
          label: '提醒声音',
          value: reminderSoundLabel(record.reminder),
        ),
        DataCenterField(label: '重复规则', value: _repeatLabel(record.repeat)),
        DataCenterField(label: '备注', value: record.note.isEmpty ? '无' : record.note),
        DataCenterField(label: '来源', value: _sourceLabel(record.source)),
        DataCenterField(
          label: '完成时刻',
          value: record.completedAt == null ? '未完成' : _millisLabel(record.completedAt!),
        ),
        DataCenterField(
          label: '创建时刻',
          value: record.createdAt == 0 ? '未知' : _millisLabel(record.createdAt),
        ),
      ],
    );
  }

  DataCenterDetail _weightDetail(WeightEntry record, String unit) {
    final value = weightFromGrams(record.grams, unit);
    return DataCenterDetail(
      module: DataCenterModule.weight,
      title: value == null
          ? '—'
          : '${value.toStringAsFixed(unit == 'lb' ? 2 : 1)} ${_unitLabel(unit)}',
      statusLabel: record.edited ? '已修改' : null,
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
        DataCenterField(label: '备注', value: record.note.isEmpty ? '无' : record.note),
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
      statusLabel: record.source == 'voice' ? '语音' : null,
      guideDraft: DataCenterModule.notes.guideDraft(noteDisplayTitle(record)),
      fields: <DataCenterField>[
        DataCenterField(
          label: '标题',
          value: explicitTitle ? record.title! : '未填（按正文首行显示）',
        ),
        DataCenterField(label: '更新时间', value: _millisLabel(record.updatedAt)),
        // ⚠️ Note.source 是 String（manual / voice），与 RecordSource 不是一套枚举。
        DataCenterField(label: '来源', value: record.source == 'voice' ? '语音' : '手动'),
        DataCenterField(label: '创建时间', value: _millisLabel(record.createdAt)),
      ],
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
    final checkedToday =
        habit_fn.habitHasCheckedOn(habitMap, rawCheckins, data.todayKey);
    return DataCenterDetail(
      module: DataCenterModule.habits,
      title: record.name,
      statusLabel: checkedToday ? '今天已打卡' : '今天未打卡',
      guideDraft: DataCenterModule.habits.guideDraft(record.name),
      fields: <DataCenterField>[
        DataCenterField(label: '名称', value: record.name),
        DataCenterField(label: '创建日', value: record.createdAtLocalDay),
        DataCenterField(label: '今天状态', value: checkedToday ? '已打卡' : '未打卡'),
        // ⚠️ 连续 = 派生值不落盘，查询时现算（复用 habit.dart，不另算第二套）。
        DataCenterField(label: '当前连续', value: '$streak 天'),
      ],
    );
  }

  /// 打卡记录 → 纯函数入参（裸 Map 形态）。
  List<Map<String, dynamic>> _rawCheckins(List<CheckIn> checkins) {
    return checkins
        .map((CheckIn c) => <String, dynamic>{
              'habitId': c.habitId,
              'dateKey': c.dateKey,
            })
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
  Widget _footer(
    BuildContext context,
    WidgetRef ref,
    AppTokenSet tokens,
    DataCenterDetail detail,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: tokens.color('surface'),
        border: Border(top: BorderSide(color: tokens.color('line'))),
      ),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sp4,
        AppSpacing.sp3,
        AppSpacing.sp4,
        AppSpacing.sp4,
      ),
      child: SizedBox(
        height: 44,
        child: OutlinedButton(
          onPressed: () {
            final draft = detail.guideDraft;
            if (draft == null) return;
            backToChatWithDraft(context, ref, draft);
          },
          style: OutlinedButton.styleFrom(
            foregroundColor: tokens.color('primary-deep'),
            side: BorderSide(color: tokens.color('line-btn')),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(tokens.radius('r-pill'))),
          ),
          child: const Text(
            '到对话中修改这条',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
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

  /// 来源标签。
  String _sourceLabel(RecordSource source) =>
      source == RecordSource.voice ? '语音' : '手动';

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

/// 状态胶囊（**必有文字**，不只靠颜色；V9）。
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.danger});

  final String label;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sp2, vertical: 3),
      decoration: BoxDecoration(
        color: danger ? tokens.color('danger-bg') : tokens.color('label-bg'),
        borderRadius: BorderRadius.all(tokens.radius('r-pill')),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: AppFontScale.micro.size,
          color: danger ? tokens.color('danger') : tokens.color('label-fg'),
        ),
      ),
    );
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
