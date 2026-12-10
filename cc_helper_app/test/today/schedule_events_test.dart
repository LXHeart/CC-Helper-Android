// ============================================================================
// test/today/schedule_events_test.dart —— 今天页日程投影（P1-1）
// ----------------------------------------------------------------------------
// scheduleEvents：
// · today 只出当天发生场（含地点 / 时刻文案；全天标「全天」）；
// · next7Days 展开重复场次（不含今天；每天一场）；
// · undated 恒为空（日程没有「未定日期」形态）；
// · 过期的单场不出（不追发）。
// ============================================================================

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/today/today_items.dart';
import 'package:flutter_test/flutter_test.dart';

ScheduleEvent _event({
  String id = 's1',
  String title = '开会',
  String startDate = '2026-11-26',
  String? startTime = '15:00',
  String? location,
  String? repeat,
}) => ScheduleEvent(
  id: id,
  title: title,
  startDate: startDate,
  startTime: startTime,
  location: location,
  repeat: repeat,
  createdAt: 1,
  updatedAt: 1,
);

void main() {
  group('scheduleEvents', () {
    test('today 只出当天场：时刻 + 地点进 reason', () {
      final items = scheduleEvents(
        <ScheduleEvent>[
          _event(location: '三楼会议室'),
          _event(id: 's2', title: '明天的会', startDate: '2026-11-27'),
        ],
        '2026-11-26',
        ScheduleRange.today,
      );
      expect(items.map((item) => item.id), <String>['s1']);
      expect(items.first.date, '2026-11-26');
      expect(items.first.time, '15:00');
      expect(items.first.module.name, 'schedule');
      expect(items.first.reason, '日程 · 2026-11-26 15:00 · 三楼会议室');
    });

    test('全天事件标「全天」', () {
      final items = scheduleEvents(
        <ScheduleEvent>[_event(startTime: null)],
        '2026-11-26',
        ScheduleRange.today,
      );
      expect(items, hasLength(1));
      expect(items.first.time, isNull);
      expect(items.first.reason, contains('全天'));
    });

    test('next7Days：每天重复展开 7 场（不含今天），按日期排序', () {
      final items = scheduleEvents(
        <ScheduleEvent>[_event(repeat: 'daily', startTime: '07:00')],
        '2026-11-26',
        ScheduleRange.next7Days,
      );
      expect(items, hasLength(7));
      expect(items.map((item) => item.date).toList(), <String>[
        '2026-11-27',
        '2026-11-28',
        '2026-11-29',
        '2026-11-30',
        '2026-12-01',
        '2026-12-02',
        '2026-12-03',
      ]);
      // 同一场多行共享事件 id（行键由调用方按发生日区分）。
      expect(items.map((item) => item.id).toSet(), <String>{'s1'});
    });

    test('undated 恒为空；过期的单场不出', () {
      expect(
        scheduleEvents(
          <ScheduleEvent>[_event()],
          '2026-11-26',
          ScheduleRange.undated,
        ),
        isEmpty,
      );
      expect(
        scheduleEvents(
          <ScheduleEvent>[_event(startDate: '2026-11-25')],
          '2026-11-26',
          ScheduleRange.today,
        ),
        isEmpty,
      );
      expect(
        scheduleEvents(
          <ScheduleEvent>[_event(startDate: '2026-11-25')],
          '2026-11-26',
          ScheduleRange.next7Days,
        ),
        isEmpty,
      );
    });

    test('groupScheduleByDate 收进日程行（与待办同组按时间排）', () {
      final groups = groupScheduleByDate(<TodayItem>[
        ...scheduleEvents(
          <ScheduleEvent>[_event(startTime: '15:00')],
          '2026-11-26',
          ScheduleRange.today,
        ),
        ...todayTodos(const <TodoRecord>[
          TodoRecord(id: 't1', title: '取件', dueDate: '2026-11-26'),
        ], '2026-11-26'),
      ]);
      expect(groups, hasLength(1));
      expect(groups.first.date, '2026-11-26');
      expect(groups.first.items, hasLength(2));
      expect(groups.first.items.first.module.name, 'schedule');
    });
  });
}
