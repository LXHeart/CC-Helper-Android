import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:material_ui/material_ui.dart';

import '../../agent/cards.dart';
import '../../agent/commands/command_outcome.dart';
import '../../agent/commands/habit_commands.dart' show habitTodayKey;
import '../../agent/commands/todo_commands.dart' show errUndoWindowExpired;
import '../../core_logic/core/core.dart' show coreNow;
import '../../core_logic/todo/todo.dart' show todoUndoMs;
import '../../data_center/data_center_controller.dart';
import '../../data_center/dc_writes.dart';
import '../../tokens/app_tokens.dart';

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
class RecordQuickActions extends ConsumerStatefulWidget {
  /// Attach controls to an identified todo or habit in a card.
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

  Future<void> _run(bool undo) async {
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
            ? await commands.uncheckToday(widget.id)
            : await commands.checkIn(widget.id);
      } else {
        return;
      }
      if (mounted && !outcome.ok) {
        // 「撤销超窗」不是本次操作出错，而是这条待办已经不可撤销的既有状态：
        // 重建时说明行（见 build）会给出同一句，这里不写进 _error——否则它
        // 会残留到窗口恢复（如系统时钟回拨）后，和可点的「撤销完成」并存。
        final undoWindowExpired = widget.module == CardModule.todo &&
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

  @override
  Widget build(BuildContext context) {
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
            undo: done,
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
            undo: checked,
            notes: const <String>[],
          );
        },
        loading: () => _message('正在读取当前习惯…'),
        error: (_, _) => _unavailable('当前习惯读取失败', habitsListProvider),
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
      fontSize: AppFontScale.bodySmall.size,
      color: AppTokens.of(Theme.of(context).brightness).color('sub'),
    ),
  );

  Widget _controls({
    required String status,
    required String label,
    required bool enabled,
    required bool undo,
    required List<String> notes,
  }) {
    final busy = ref.watch(_recordActionBusyProvider).contains(_busyKey);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _message(status),
            TextButton(
              key: Key('card-quick-${widget.module.name}-${widget.id}'),
              onPressed: enabled && !busy ? () => _run(undo) : null,
              child: Text(busy ? '保存中…' : label),
            ),
          ],
        ),
        for (final note in notes) _message(note),
        if (_error != null)
          Text(
            _error!,
            key: Key('card-quick-error-${widget.id}'),
            style: TextStyle(
              color: AppTokens.of(Theme.of(context).brightness).color('danger'),
              fontSize: AppFontScale.bodySmall.size,
            ),
          ),
      ],
    );
  }
}
