// ============================================================================
// test/notify/missed_reminders_test.dart —— 未送达提醒中心（批 P0-3 · 提醒必达）
// ----------------------------------------------------------------------------
// 依据：审阅报告 P0-3（提醒必达：失败兜底）+ `lib/notify/missed_reminders.dart`
// 口径（派生自 todo 信封账态，不另起提醒存储；只收最近 7 天；
// 确认键 `todoId|deadlineRevision`）。
//
//
// · 账态矩阵：skipped → outOfWindow；consumed+publishFailed → publishFailed；
// consumed+ok / 无账 → 不收；
// · 边界：已完成 / 未配置提醒 / 未来计划点 / 超 7 天窗口 / 无可锚定时刻 → 不收；
// · 派生：无 plannedAtEpoch 时用截止时刻锚定；无标题 → 「未命名待办」；
// · 排序：最近错过的在前；确认键格式。
// ============================================================================

import 'package:cc_helper_app/notify/missed_reminders.dart';
import 'package:flutter_test/flutter_test.dart';

/// 受控时钟（本地时间；期望值用同一构造口径，不依赖测试机时区）。
int at(int y, int m, int d, int hh, int mm) =>
    DateTime(y, m, d, hh, mm).millisecondsSinceEpoch;

/// 构造一条任务原 map（只填本用例关心的键）。
///
/// ⚠️ 生产侧账的 `plannedAtEpoch` 与 `plannedAtZone` 总是**成对出现**
///   （`todoNormalizeLedger`：一半缺失 → 另一半不补）→ 含 `plannedAtEpoch`
///   的账在这里统一补 `plannedAtZone`，否则归一化会丢掉锚点时刻。
Map<String, dynamic> task({
  required String id,
  String? title = '买牛奶',
  bool done = false,
  Map<String, dynamic>? reminder = const <String, dynamic>{
    'mode': 'at',
    'offset': '0m',
    'sound': 'silent',
  },
  Map<String, dynamic>? ledger,
  String? dueISO,
  String? dueTime,
  int deadlineRevision = 1,
}) {
  final normalizedLedger = ledger == null
      ? null
      : <String, dynamic>{
          ...ledger,
          if (ledger.containsKey('plannedAtEpoch'))
            'plannedAtZone': 'Asia/Shanghai',
        };
  return <String, dynamic>{
    'id': id,
    'title': title,
    'done': done,
    'reminder': reminder,
    'ledger': normalizedLedger,
    'dueISO': dueISO,
    'dueTime': dueTime,
    'deadlineRevision': deadlineRevision,
  };
}

void main() {
  final now = at(2026, 12, 9, 12, 0);

  test('skipped 且在窗内 → outOfWindow', () {
    final result = missedTodoReminders(<Map<String, dynamic>>[
      task(
        id: 't1',
        ledger: <String, dynamic>{
          'state': 'skipped',
          'generation': 3,
          'plannedAtEpoch': at(2026, 12, 9, 9, 0),
        },
      ),
    ], now);
    expect(result, hasLength(1));
    expect(result.first.todoId, 't1');
    expect(result.first.reason, MissedReason.outOfWindow);
    expect(result.first.missedAtEpochMs, at(2026, 12, 9, 9, 0));
    expect(result.first.ackKey, 't1|1');
  });

  test('consumed + publishFailed → publishFailed', () {
    final result = missedTodoReminders(<Map<String, dynamic>>[
      task(
        id: 't2',
        ledger: <String, dynamic>{
          'state': 'consumed',
          'generation': 2,
          'publishState': 'publishFailed',
          'plannedAtEpoch': at(2026, 12, 9, 11, 0),
        },
      ),
    ], now);
    expect(result, hasLength(1));
    expect(result.first.reason, MissedReason.publishFailed);
  });

  test('consumed + ok → 不收', () {
    final result = missedTodoReminders(<Map<String, dynamic>>[
      task(
        id: 't3',
        ledger: <String, dynamic>{
          'state': 'consumed',
          'generation': 2,
          'publishState': 'ok',
          'plannedAtEpoch': at(2026, 12, 9, 9, 0),
        },
      ),
    ], now);
    expect(result, isEmpty);
  });

  test('无账 → 不收', () {
    final result = missedTodoReminders(<Map<String, dynamic>>[
      task(id: 't4', ledger: null),
    ], now);
    expect(result, isEmpty);
  });

  test('已完成 → 不收', () {
    final result = missedTodoReminders(<Map<String, dynamic>>[
      task(
        id: 't5',
        done: true,
        ledger: <String, dynamic>{
          'state': 'skipped',
          'generation': 1,
          'plannedAtEpoch': at(2026, 12, 9, 9, 0),
        },
      ),
    ], now);
    expect(result, isEmpty);
  });

  test('未配置提醒 → 不收', () {
    final result = missedTodoReminders(<Map<String, dynamic>>[
      task(
        id: 't6',
        reminder: null,
        ledger: <String, dynamic>{
          'state': 'skipped',
          'generation': 1,
          'plannedAtEpoch': at(2026, 12, 9, 9, 0),
        },
      ),
    ], now);
    expect(result, isEmpty);
  });

  test('计划点仍在未来 → 不收', () {
    final result = missedTodoReminders(<Map<String, dynamic>>[
      task(
        id: 't7',
        ledger: <String, dynamic>{
          'state': 'skipped',
          'generation': 1,
          'plannedAtEpoch': at(2026, 12, 9, 15, 0),
        },
      ),
    ], now);
    expect(result, isEmpty);
  });

  test('超 7 天窗口 → 不收', () {
    final result = missedTodoReminders(<Map<String, dynamic>>[
      task(
        id: 't8',
        ledger: <String, dynamic>{
          'state': 'skipped',
          'generation': 1,
          'plannedAtEpoch': at(2026, 12, 1, 9, 0),
        },
      ),
    ], now);
    expect(result, isEmpty);
  });

  test('无 plannedAtEpoch 时用截止时刻锚定（含 dueTime）', () {
    final result = missedTodoReminders(<Map<String, dynamic>>[
      task(
        id: 't9',
        ledger: <String, dynamic>{'state': 'skipped', 'generation': 1},
        dueISO: '2026-12-08',
        dueTime: '09:30',
      ),
    ], now);
    expect(result, hasLength(1));
    expect(result.first.missedAtEpochMs, at(2026, 12, 8, 9, 30));
    expect(result.first.dueLabel, '2026-12-08 09:30');
  });

  test('无 plannedAtEpoch 且无截止 → 不收（不猜时间）', () {
    final result = missedTodoReminders(<Map<String, dynamic>>[
      task(
        id: 't10',
        ledger: <String, dynamic>{'state': 'skipped', 'generation': 1},
      ),
    ], now);
    expect(result, isEmpty);
  });

  test('无标题 → 「未命名待办」', () {
    final result = missedTodoReminders(<Map<String, dynamic>>[
      task(
        id: 't11',
        title: '',
        ledger: <String, dynamic>{
          'state': 'skipped',
          'generation': 1,
          'plannedAtEpoch': at(2026, 12, 9, 9, 0),
        },
      ),
    ], now);
    expect(result.first.title, '未命名待办');
  });

  test('排序：最近错过的在前', () {
    final result = missedTodoReminders(<Map<String, dynamic>>[
      task(
        id: 'old',
        ledger: <String, dynamic>{
          'state': 'skipped',
          'generation': 1,
          'plannedAtEpoch': at(2026, 12, 8, 9, 0),
        },
      ),
      task(
        id: 'new',
        ledger: <String, dynamic>{
          'state': 'consumed',
          'generation': 1,
          'publishState': 'publishFailed',
          'plannedAtEpoch': at(2026, 12, 9, 11, 0),
        },
      ),
    ], now);
    expect(result.map((item) => item.todoId).toList(), <String>['new', 'old']);
  });

  test('确认键按 revision 区分周期', () {
    final missed = missedTodoReminders(<Map<String, dynamic>>[
      task(
        id: 't12',
        deadlineRevision: 4,
        ledger: <String, dynamic>{
          'state': 'skipped',
          'generation': 1,
          'plannedAtEpoch': at(2026, 12, 9, 9, 0),
        },
      ),
    ], now);
    expect(missed.first.ackKey, 't12|4');
  });
}
