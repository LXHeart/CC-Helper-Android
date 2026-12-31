import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:material_ui/material_ui.dart';

import '../../agent/cards.dart';
import '../../agent/commands/command_outcome.dart';
import '../../agent/commands/habit_commands.dart' show habitTodayKey;
import '../../agent/commands/todo_commands.dart' show errUndoWindowExpired;
import '../../agent/data_repositories.dart'
    show ToolReadException, ToolWriteException;
import '../../agent/domain_models.dart' show ExpiryRecord, LedgerRecord;
import '../../core_logic/core/core.dart' show coreNow;
import '../../core_logic/todo/todo.dart' show todoUndoMs;
import '../../data_center/data_center_controller.dart';
import '../../data_center/data_center_record_deletion.dart';
import '../../data_center/data_center_models.dart' show DataCenterModule;
import '../../data_center/dc_writes.dart';
import '../../notify/notify_hooks.dart' show cancelScheduledFor;
import '../../settings/settings_widgets.dart' show showStrongConfirm;
import '../../storage/envelope.dart' show Note;
import '../../tokens/app_tokens.dart';
import '../../widgets/line_icons.dart';

/// Shared across duplicate cards so rapid taps cannot queue competing writes.
final _recordActionBusyProvider =
    NotifierProvider<_RecordActionBusy, Set<String>>(_RecordActionBusy.new);

/// 完成重复待办后的说明（与日程页同口径：只生成下一期，撤销不收回）。
const String _generatedNextCopy = '已生成下一期；撤销只恢复本条。';

class _RecordActionBusy extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  bool acquire(String key) {
    if (state.contains(key)) return false;
    state = {...state, key};
    return true;
  }

  void release(String key) {
    if (ref.mounted) state = {...state}..remove(key);
  }
}

/// A card receipt stays historical; controls always read today's actual record.
/// Only the stable module/id is accepted, never a replayable action payload.
///
/// 记录类模块的卡尾快操作：
/// · 待办 / 习惯：完成 / 撤销完成、打卡 / 撤销打卡（行为不变）；
/// · 记账 / 笔记 / 体重：删除这一条（强确认 → 与数据中心详情页同一删除入口）；
/// · 物品：标记已用完（强确认 → 写 handledAt + 撤该物品的准点预排）。
class RecordQuickActions extends ConsumerStatefulWidget {
  /// Attach controls to an identified record in a card.
  const RecordQuickActions({super.key, required this.module, required this.id});

  /// Domain boundary used for both reads and writes.
  final CardModule module;

  /// Exact record identity; names are never used as fallback selectors.
  final String id;

  @override
  ConsumerState<RecordQuickActions> createState() => _RecordQuickActionsState();
}

class _RecordQuickActionsState extends ConsumerState<RecordQuickActions> {
  String? _error;

  /// 删除 / 标记成功后的结果说明（按钮原位收起，换成这一句）。
  String? _done;

  /// 强确认框在开时挡住再次点按钮（此时还没开始写，不显示「保存中…」）。
  bool _confirming = false;

  Timer? _undoTimer;
  int? _expiresAt;

  /// 本次完成是否生成了重复任务的下一期（成功后给一句说明）。
  bool _generatedNext = false;

  String get _busyKey => '${widget.module.name}:${widget.id}';

  @override
  void dispose() {
    _undoTimer?.cancel();
    super.dispose();
  }

  void _watchUndo(int? completedAt) {
    final expires = completedAt == null ? null : completedAt + todoUndoMs;
    if (expires == _expiresAt) return;
    _expiresAt = expires;
    _undoTimer?.cancel();
    if (expires == null) return;
    final remaining = expires - coreNow().millisecondsSinceEpoch;
    if (remaining > 0) {
      _undoTimer = Timer(Duration(milliseconds: remaining), () {
        if (mounted) setState(() {});
      });
    }
  }

  Future<void> _run(bool undo, {String? expectedDay}) async {
    final busy = ref.read(_recordActionBusyProvider.notifier);
    final key = _busyKey;
    if (!busy.acquire(key)) return;
    setState(() {
      _error = null;
      _generatedNext = false;
    });
    try {
      final CommandOutcome outcome;
      if (widget.module == CardModule.todo) {
        final commands = ref.read(todoCommandsProvider);
        outcome = undo
            ? await commands.uncomplete(widget.id)
            : await commands.complete(widget.id);
      } else if (widget.module == CardModule.habits) {
        final commands = ref.read(habitsCommandsProvider);
        outcome = undo
            ? await commands.uncheckToday(widget.id, expectedDay: expectedDay)
            : await commands.checkIn(widget.id, expectedDay: expectedDay);
        if (mounted) {
          ref.invalidate(habitsListProvider);
          await ref.read(habitsListProvider.future);
        }
      } else {
        return;
      }
      if (mounted && !outcome.ok) {
        // 「撤销超窗」不是本次操作出错，而是这条待办已经不可撤销的既有状态：
        // 重建时说明行（见 build）会给出同一句，这里不写进 _error——否则它
        // 会残留到窗口恢复（如系统时钟回拨）后，和可点的「撤销完成」并存。
        final undoWindowExpired =
            widget.module == CardModule.todo &&
            undo &&
            outcome.reason == errUndoWindowExpired;
        setState(() {
          if (undoWindowExpired) {
            _error = null;
          } else if (widget.module == CardModule.todo) {
            _error = todoReasonText(outcome.reason);
          } else {
            _error = habitsReasonText(outcome.reason);
          }
        });
      } else if (mounted && outcome.ok) {
        // 重复待办完成时命令层返回下一期 id（日程页同口径的说明）。
        final data = outcome.data;
        final generatedId = data is Map ? data['generatedId'] : null;
        if (widget.module == CardModule.todo &&
            !undo &&
            generatedId is String) {
          setState(() => _generatedNext = true);
        }
      }
    } on Object {
      if (mounted) setState(() => _error = '操作未完成，请重试。');
    } finally {
      busy.release(key);
    }
  }

  /// 弹删除强确认（文案与数据中心详情页同一份），取消零变更。
  Future<void> _confirmDelete(DataCenterModule module) async {
    if (_confirming) return;
    final busy = ref.read(_recordActionBusyProvider.notifier);
    final key = _busyKey;
    if (!busy.acquire(key)) return;
    _confirming = true;
    try {
      final result = await confirmAndDeleteDataCenterRecord(
        context: context,
        ref: ref,
        module: module,
        id: widget.id,
        onRestored: () {
          if (mounted) setState(() => _done = null);
        },
      );
      if (!mounted || result.kind == RecordDeleteOutcomeKind.cancelled) return;
      setState(() {
        if (result.deleted) {
          _done = switch (module) {
            DataCenterModule.ledger => '这笔记账已删除',
            DataCenterModule.weight => '这条体重记录已删除',
            DataCenterModule.sleep => '这条睡眠记录已删除',
            _ => '这条笔记已删除',
          };
        } else {
          _error = result.message ?? '这条记录已经不在了，没法删除。';
        }
      });
    } finally {
      busy.release(key);
      _confirming = false;
    }
  }

  Future<void> _confirmExpiryHandled(ExpiryRecord record) async {
    if (_confirming) return;
    final confirmed = await _askExpiryHandledConfirm(record);
    if (!mounted || !confirmed) return;
    await _runExpiryHandled(record);
  }

  Future<bool> _askExpiryHandledConfirm(ExpiryRecord record) async {
    _confirming = true;
    try {
      return await showStrongConfirm(
        context,
        title: '要把「${record.name}」标记为已用完吗？',
        scopeLines: const <String>[
          '标记后它会退出统计卡和提醒（物品本身仍留在台账里）。',
          '可从物品页的「已处理」列表打开详情，点「恢复管理」。',
        ],
        confirmLabel: '标记为已用完',
      );
    } finally {
      _confirming = false;
    }
  }

  /// 标记已用完（与详情页 _toggleExpiryHandled、对话 expiry.handle 同一落库口）。
  Future<void> _runExpiryHandled(ExpiryRecord record) async {
    final busy = ref.read(_recordActionBusyProvider.notifier);
    final key = _busyKey;
    if (!busy.acquire(key)) return;
    setState(() => _error = null);
    String? failure;
    String? done;
    try {
      final saved = await ref
          .read(expiryRepositoryProvider)
          .update(record.copyWith(handledAt: todayIso()));
      // ⚠️ 终局归档 → 撤掉该物品的准点预排（与详情页 / 对话同款）。
      await cancelScheduledFor(saved.id);
      done = '「${saved.name}」已标记为已用完';
    } on ToolWriteException catch (error) {
      failure = error.reason;
    } on ToolReadException {
      failure = '数据读不出来，这次没有改动任何数据。';
    } on Object {
      failure = '操作失败，记录仍保留，可重试。';
    } finally {
      busy.release(key);
    }
    if (!mounted) return;
    setState(() {
      if (done != null) {
        _done = done;
      } else {
        _error = failure ?? '操作失败，记录仍保留，可重试。';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_done != null) return _message(_done!);
    if (widget.module == CardModule.todo) {
      final value = ref.watch(todoListProvider);
      return value.when(
        skipLoadingOnReload: true,
        data: (read) {
          if (read.failed) return _unavailable('当前待办读取失败', todoListProvider);
          final records = read.value!.where((record) => record.id == widget.id);
          if (records.isEmpty) return _message('原待办已不存在');
          final record = records.first;
          final done = record.completedAt != null;
          _watchUndo(record.completedAt);
          final elapsed = done
              ? coreNow().millisecondsSinceEpoch - record.completedAt!
              : 0;
          final canUndo = done && elapsed >= 0 && elapsed < todoUndoMs;
          return _controls(
            status: done ? '当前：已完成' : '当前：未完成',
            label: done ? '撤销完成' : '完成',
            enabled: !value.isLoading && (!done || canUndo),
            onRun: () => _run(done),
            notes: <String>[
              // 已超撤销窗口 / 完成时刻在未来（时钟异常）→ 置灰并说明原因。
              if (done && !canUndo) todoUndoExpiredCopy,
              if (_generatedNext) _generatedNextCopy,
            ],
          );
        },
        loading: () => _message('正在读取当前待办…'),
        error: (_, _) => _unavailable('当前待办读取失败', todoListProvider),
      );
    }
    if (widget.module == CardModule.habits) {
      final value = ref.watch(habitsListProvider);
      return value.when(
        skipLoadingOnReload: true,
        data: (read) {
          if (read.failed) return _unavailable('当前习惯读取失败', habitsListProvider);
          final data = read.value!;
          if (!data.habits.any((habit) => habit.id == widget.id)) {
            return _message('原习惯已不存在');
          }
          final today = habitTodayKey();
          final checked = data.checkins.any(
            (item) => item.habitId == widget.id && item.dateKey == today,
          );
          return _controls(
            status: checked ? '今天已打卡' : '今天未打卡',
            label: checked ? '撤销打卡' : '打卡',
            enabled: !value.isLoading,
            onRun: () => _run(checked, expectedDay: today),
            checked: checked,
            notes: const <String>[],
          );
        },
        loading: () => _message('正在读取当前习惯…'),
        error: (_, _) => _unavailable('当前习惯读取失败', habitsListProvider),
      );
    }
    if (widget.module == CardModule.ledger) {
      final value = ref.watch(ledgerListProvider);
      return value.when(
        skipLoadingOnReload: true,
        data: (read) {
          if (read.failed) {
            return _unavailable('当前记账读取失败', ledgerListProvider);
          }
          final records = read.value!.records
              .where((LedgerRecord record) => record.id == widget.id)
              .toList();
          if (records.isEmpty) return _message('原记账已不存在');
          return _controls(
            label: '删除这笔',
            enabled: !value.isLoading,
            onRun: () => _confirmDelete(DataCenterModule.ledger),
          );
        },
        loading: () => _message('正在读取当前记账…'),
        error: (_, _) => _unavailable('当前记账读取失败', ledgerListProvider),
      );
    }
    if (widget.module == CardModule.notes) {
      final value = ref.watch(notesListProvider);
      return value.when(
        skipLoadingOnReload: true,
        data: (read) {
          if (read.failed) {
            return _unavailable('当前笔记读取失败', notesListProvider);
          }
          final notes = read.value!
              .where((Note note) => note.id == widget.id)
              .toList();
          if (notes.isEmpty) return _message('原笔记已不存在');
          return _controls(
            label: '删除',
            enabled: !value.isLoading,
            onRun: () => _confirmDelete(DataCenterModule.notes),
          );
        },
        loading: () => _message('正在读取当前笔记…'),
        error: (_, _) => _unavailable('当前笔记读取失败', notesListProvider),
      );
    }
    if (widget.module == CardModule.weight) {
      final value = ref.watch(weightListProvider);
      return value.when(
        skipLoadingOnReload: true,
        data: (read) {
          if (read.failed) {
            return _unavailable('当前体重记录读取失败', weightListProvider);
          }
          final data = read.value!;
          final entries = data.entries
              .where((entry) => entry.id == widget.id)
              .toList();
          if (entries.isEmpty) {
            return _message('原体重记录已不存在');
          }
          return _controls(
            label: '删除记录',
            enabled: !value.isLoading,
            onRun: () => _confirmDelete(DataCenterModule.weight),
          );
        },
        loading: () => _message('正在读取当前体重记录…'),
        error: (_, _) => _unavailable('当前体重记录读取失败', weightListProvider),
      );
    }
    if (widget.module == CardModule.expiry) {
      final value = ref.watch(expiryListProvider);
      return value.when(
        skipLoadingOnReload: true,
        data: (read) {
          if (read.failed) {
            return _unavailable('当前物品读取失败', expiryListProvider);
          }
          final records = read.value!.records
              .where((ExpiryRecord record) => record.id == widget.id)
              .toList();
          if (records.isEmpty) return _message('原物品已不存在');
          final record = records.first;
          if (record.handledAt != null) return _message('这件物品已经标记为已用完');
          return _controls(
            label: '已用完',
            enabled: !value.isLoading,
            onRun: () => _confirmExpiryHandled(record),
          );
        },
        loading: () => _message('正在读取当前物品…'),
        error: (_, _) => _unavailable('当前物品读取失败', expiryListProvider),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _unavailable(String message, ProviderOrFamily target) => Row(
    children: [
      Expanded(child: _message(message)),
      TextButton(
        onPressed: () => reloadStorageAndRefresh(ref, [target]),
        child: const Text('重试'),
      ),
    ],
  );

  Widget _message(String text) => Text(
    text,
    style: TextStyle(
      fontSize: AppFontScale.micro.size,
      color: PineTokens.of(Theme.of(context).brightness).color('sub'),
    ),
  );

  /// 出错行（仅写失败；读侧缺记录用中性的 [_message]，与待办 / 习惯同口径）。
  Widget _errorLine(String text) => Text(
    text,
    key: Key('card-quick-error-${widget.id}'),
    style: TextStyle(
      color: PineTokens.of(Theme.of(context).brightness).color('danger'),
      fontSize: AppFontScale.bodySmall.size,
    ),
  );

  Widget _controls({
    String? status,
    required String label,
    required bool enabled,
    required VoidCallback onRun,
    bool? checked,
    List<String> notes = const <String>[],
  }) {
    final busy = ref.watch(_recordActionBusyProvider).contains(_busyKey);
    final tokens = PineTokens.of(Theme.of(context).brightness);
    final style = TextButton.styleFrom(
      foregroundColor: tokens.color('green'),
      minimumSize: const Size(44, 44),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (status != null) _message(status),
            if (widget.module == CardModule.habits && checked != null)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    key: ValueKey<String>(
                      'card-quick-habits-check-${widget.id}',
                    ),
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: checked ? tokens.color('blue') : null,
                      border: checked
                          ? null
                          : Border.all(
                              color: tokens.color('faint'),
                              width: 1.8,
                            ),
                    ),
                    child: checked
                        ? Center(
                            child: LineIcon(
                              'check',
                              size: 12,
                              color: tokens.color('chart-text'),
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(width: 6),
                  TextButton(
                    key: Key('card-quick-${widget.module.name}-${widget.id}'),
                    style: style,
                    onPressed: enabled && !busy ? onRun : null,
                    child: Text(busy ? '保存中…' : label),
                  ),
                ],
              )
            else
              TextButton(
                key: Key('card-quick-${widget.module.name}-${widget.id}'),
                style: style,
                onPressed: enabled && !busy ? onRun : null,
                child: Text(busy ? '保存中…' : label),
              ),
          ],
        ),
        for (final note in notes) _message(note),
        if (_error != null) _errorLine(_error!),
      ],
    );
  }
}
