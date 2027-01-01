import 'package:cc_helper_app/chat/reminder_draft.dart';
import 'package:cc_helper_app/local_agent/special_inference.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2027, 1, 1, 8, 23);
  ReminderDraft draft(Map<String, Object> fields) => ReminderDraft.decode({
    'kind': 'propose',
    'action': 'todo.add',
    'fields': {'title': '起床', ...fields},
  }, now);
  ReminderDraft patch(ReminderDraft base, Map<String, Object> changes) =>
      ReminderDraft.decode(
        {'kind': 'patch', 'changes': changes},
        now.add(const Duration(minutes: 5)),
        previous: base,
      );

  test('非标准提前量跨日换算，改口仍保留提前量', () {
    final initial = draft({
      'dueDate': '明天',
      'dueTime': '00:05',
      'reminderMode': 'offset',
      'reminderOffset': '15m',
      'reminderChannel': 'alarm',
    });
    expect(initial.check(now).args, {
      'title': '起床',
      'dueDate': '2027-01-02',
      'dueTime': '00:05',
      'reminderMode': 'custom',
      'reminderChannel': 'alarm',
      'reminderDate': '2027-01-01',
      'reminderTime': '23:50',
    });
    final later = patch(initial, {'shiftDueMinutes': 30}).check(now);
    expect(later.args['reminderDate'], '2027-01-02');
    expect(later.args['reminderTime'], '00:20');
    expect(later.args['dueTime'], '00:35');
  });

  test('跨日改口保留原来指定的响铃日期和时刻', () {
    final initial = draft({
      'dueTime': '23:55',
      'reminderMode': 'custom',
      'reminderTime': '23:30',
    });
    final later = patch(initial, {'shiftDueMinutes': 30}).check(now);
    expect(later.args['dueDate'], '2027-01-02');
    expect(later.remindAt, DateTime(2027, 1, 1, 23, 30));
  });

  test('固定提醒不随截止时间移动，切换提前模式清理原固定时刻', () {
    final initial = draft({
      'dueTime': '10:00',
      'reminderMode': 'custom',
      'reminderTime': '09:50',
    });
    final later = patch(initial, {'shiftDueMinutes': 30});
    expect(later.check(now).remindAt, DateTime(2027, 1, 1, 9, 50));
    final relative = patch(later, {
      'reminderMode': 'offset',
      'reminderOffset': '10m',
    });
    expect(relative.check(now).remindAt, DateTime(2027, 1, 1, 10, 20));
    expect(relative.check(now).args.containsKey('reminderTime'), isFalse);
  });

  test('漏提提前量后可改为到点、关闭，改标题仍须补齐提前量', () {
    final initial = ReminderDraft.decode(
      {
        'kind': 'propose',
        'action': 'todo.add',
        'fields': {
          'title': '吃饭',
          'delayMinutes': 30,
          'reminderChannel': 'alarm',
        },
      },
      now,
      explicitAdvance: true,
    );
    expect(initial.check(now).args, isEmpty);
    expect(patch(initial, {'title': '午饭'}).check(now).args, isEmpty);
    final atDue = patch(initial, {'reminderMode': 'atDeadline'}).check(now);
    expect(atDue.remindAt, DateTime(2027, 1, 1, 8, 53));
    expect(atDue.args['reminderChannel'], 'alarm');
    final off = patch(initial, {'reminderMode': 'off'}).check(now);
    expect(off.args['reminderMode'], 'off');
    expect(off.args.containsKey('reminderChannel'), isFalse);
    expect(off.remindAt, isNull);
  });

  test('倒计时基准不随改标题重置', () {
    final initial = draft({'delayMinutes': 30, 'reminderMode': 'atDeadline'});
    final changed = patch(initial, {'title': '喝水'});
    expect(changed.check(now).args['dueTime'], '08:53');
    expect(changed.check(now).args['title'], '喝水');
  });

  test('没有指定日期可选下一次，明确今天或错过提前量不顺延', () {
    expect(
      draft({'dueTime': '07:30'}).check(now).args['dueDate'],
      '2027-01-02',
    );
    expect(
      draft({'dueTime': '07:30', 'dueDate': '今天'}).check(now).args,
      isEmpty,
    );
    expect(
      draft({
        'dueTime': '08:25',
        'reminderMode': 'offset',
        'reminderOffset': '10m',
      }).check(now).args,
      isEmpty,
    );
  });

  for (final fields in <Map<String, Object>>[
    {'dueTime': '25:60'},
    {'dueDate': '2027-02-29'},
    {'dueTime': '10:00', 'reminderMode': 'offset'},
    {
      'dueTime': '10:00',
      'reminderMode': 'offset',
      'reminderOffset': '10m',
      'reminderTime': '09:00',
    },
    {'dueTime': '10:00', 'reminderMode': 'off', 'reminderChannel': 'alarm'},
    {'dueTime': '10:00', 'reminderMode': 'custom', 'reminderTime': '11:00'},
    {'repeat': 'weekly', 'dueTime': '10:00'},
    {'dueTime': '10:00', 'delayMinutes': 10},
    {
      'dueTime': '10:00',
      'repeat': 'daily',
      'reminderMode': 'offset',
      'reminderOffset': '25m',
    },
  ]) {
    test('错误或不支持的参数不能转入执行 $fields', () {
      final plan = draft(fields).check(now);
      expect(plan.args, isEmpty);
      expect(plan.question, isNotEmpty);
    });
  }

  test('拒绝多余字段、非法类型、无目标修改与重复键', () {
    expect(() => draft({'id': 'x'}), throwsFormatException);
    expect(() => draft({'dueTime': 10}), throwsFormatException);
    expect(
      () => ReminderDraft.decode({
        'kind': 'patch',
        'changes': {'title': '误写'},
      }, now),
      throwsFormatException,
    );
    expect(
      () =>
          SpecialInference.parse(r'{"fields":{"title":"a","titl\u0065":"b"}}'),
      throwsFormatException,
    );
    expect(
      SpecialInference.parse(r'{"fields":{"title":"看书 \"第一章\": 导论"}}'),
      isNotEmpty,
    );
  });
}
