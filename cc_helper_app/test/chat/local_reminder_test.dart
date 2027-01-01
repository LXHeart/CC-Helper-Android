import 'package:cc_helper_app/chat/local_reminder.dart';
import 'package:cc_helper_app/chat/reminder_draft.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final morning = DateTime(2027, 1, 1, 8, 23);
  ReminderDraft read(Map<String, dynamic> result, [ReminderDraft? base]) =>
      ReminderDraft.decode(
        localReminderResult(result, editing: base != null),
        morning,
        previous: base,
      );

  test('时段不明确只追问时段，补充后保留日期、事项，再推迟仍按提前量计算', () {
    final first = read({'待办': '取件', '时间': '十点', '日期': '明天'});
    expect(first.check(morning).question, contains('上午还是下午'));
    expect(first.check(morning).args, isEmpty);
    final next = read({'时段': '上午', '提前': '十分钟', '方式': '闹钟'}, first);
    expect(next.check(morning).remindAt, DateTime(2027, 1, 2, 9, 50));
    final later = read({'推迟': '半小时'}, next).check(morning);
    expect(later.args, {
      'title': '取件',
      'dueDate': '2027-01-02',
      'dueTime': '10:30',
      'reminderMode': 'offset',
      'reminderOffset': '10m',
      'reminderChannel': 'alarm',
    });
    expect(later.remindAt, DateTime(2027, 1, 2, 10, 20));
  });

  test('固定提醒缺时段时，补充只修正提醒，不会把下午的截止时间改到上午', () {
    final base = read({
      '待办': '寄信',
      '日期': '明天',
      '时间': '下午三点',
      '提醒时间': '两点四十',
      '方式': '闹钟',
    });
    expect(base.check(morning).question, contains('提醒时间是上午还是下午'));
    expect(base.check(morning).args, isEmpty);
    final shifted = read({'推迟': '半小时'}, base);
    expect(shifted.check(morning).args, isEmpty);
    final result = read({'时段': '上午'}, shifted).check(morning);
    expect(result.args['dueTime'], '15:30');
    expect(result.remindAt, DateTime(2027, 1, 2, 2, 40));
    expect(
      read({'时段': '下午'}, base).check(morning).remindAt,
      DateTime(2027, 1, 2, 14, 40),
    );
  });

  test('固定时刻不跟着截止时间推迟，提醒方式可单独修改', () {
    final base = read({
      '待办': '寄信',
      '日期': '后天',
      '时间': '下午三点',
      '提醒时间': '下午两点四十',
      '方式': '闹钟',
    });
    final later = read({'推迟': '半小时'}, base);
    final result = read({'方式': '通知'}, later).check(morning);
    expect(result.remindAt, DateTime(2027, 1, 3, 14, 40));
    expect(result.args['dueTime'], '15:30');
    expect(result.args['reminderChannel'], 'notification');
  });

  test('独立闹钟和不指定提醒方式的待办分开处理', () {
    final alarm = read({'独立闹钟': '早上七点半', '日期': '明天'});
    expect(alarm.action, 'alarm.set');
    expect(alarm.check(morning).remindAt, DateTime(2027, 1, 2, 7, 30));
    final todo = read({'待办': '交表', '时间': '上午十一点'});
    expect(todo.action, 'todo.add');
    expect(
      todo.check(morning).args.keys,
      unorderedEquals(['title', 'dueDate', 'dueTime']),
    );
    expect(todo.check(morning).remindAt, DateTime(2027, 1, 1, 10, 50));
  });

  test('拒绝冲突、非法时刻、未声明的字段及不完整的时长', () {
    for (final invalid in [
      {'时间': '早上十点', '时段': '晚上'},
      {'时间': '25:60'},
      {'时间': '十三点半'},
      {'时间': '早上十点', '独立闹钟': '早上九点'},
      {'独立闹钟': '早上九点', '待办': '跑步'},
      {'待办': '跑步', '提前': '十分钟', '提醒时间': '早上九点'},
      {'时间': '三点', '提醒时间': '两点四十'},
      {'提前': '十分钟加半小时'},
      {'提前': '十分钟后'},
      {'提前': 10},
      {'待办': '跑步', 'confirmed': 'true'},
      {'日期': '明天', '重复': '每周'},
      {'推迟': '半小时'},
    ]) {
      expect(
        () => read(invalid),
        throwsFormatException,
        reason: invalid.toString(),
      );
    }
  });
}
