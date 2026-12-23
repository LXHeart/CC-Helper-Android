// ============================================================================
// test/today/schedule_events_test.dart —— 今天页日程投影（P1-1）
// ----------------------------------------------------------------------------
// scheduleEvents：
// · today 出当天有发生或有占用的事件各一行（含前夜跨入；地点 / 时刻文案；
//   全天标「全天」）；
// · next7Days 展开重复场次（不含今天；每天一场）；
// · undated 恒为空（日程没有「未定日期」形态）；
// · 过期的单场不出（不追发）。
// · PA-1A：ScheduleEvent.estimatedMinutes 的 toMap / fromMap 往返、缺键收敛
//   null、copyWith 加参不丢其他字段（设计第三章 §3.2）。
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

  group('ScheduleEvent.estimatedMinutes（PA-1A）', () {
    const sample = ScheduleEvent(
      id: 's1',
      title: '评审会',
      startDate: '2026-11-26',
      startTime: '15:00',
      endTime: '16:00',
      location: '三楼会议室',
      note: '带材料',
      repeat: 'weekly',
      linkedTodoId: 't1',
      createdAt: 100,
      updatedAt: 200,
      estimatedMinutes: 45,
    );

    test('toMap → fromMap 往返：estimatedMinutes 保真', () {
      final map = sample.toMap();
      expect(map['estimatedMinutes'], 45);
      final restored = ScheduleEvent.fromMap(map);
      expect(restored.estimatedMinutes, 45);
      // 其余字段不被新键挤掉。
      expect(restored.id, 's1');
      expect(restored.title, '评审会');
      expect(restored.startDate, '2026-11-26');
      expect(restored.startTime, '15:00');
      expect(restored.endTime, '16:00');
      expect(restored.location, '三楼会议室');
      expect(restored.note, '带材料');
      expect(restored.repeat, 'weekly');
      expect(restored.linkedTodoId, 't1');
      expect(restored.createdAt, 100);
      expect(restored.updatedAt, 200);
    });

    test('fromMap 缺 estimatedMinutes 键 → null（不伪装默认值）', () {
      final map = sample.toMap()..remove('estimatedMinutes');
      final restored = ScheduleEvent.fromMap(map);
      expect(restored.estimatedMinutes, isNull);
      expect(restored.title, '评审会');
    });

    test('fromMap 非法类型（字符串）→ null', () {
      final map = sample.toMap()..['estimatedMinutes'] = '45';
      expect(ScheduleEvent.fromMap(map).estimatedMinutes, isNull);
    });

    test('copyWith(estimatedMinutes:) 生效且不丢其他字段', () {
      final next = sample.copyWith(estimatedMinutes: 90);
      expect(next.estimatedMinutes, 90);
      expect(next.id, 's1');
      expect(next.title, '评审会');
      expect(next.startDate, '2026-11-26');
      expect(next.startTime, '15:00');
      expect(next.endTime, '16:00');
      expect(next.location, '三楼会议室');
      expect(next.note, '带材料');
      expect(next.repeat, 'weekly');
      expect(next.linkedTodoId, 't1');
      expect(next.createdAt, 100);
      expect(next.updatedAt, 200);
    });

    test('copyWith 不传时保留原值；clearEstimatedMinutes 清空', () {
      final kept = sample.copyWith(title: '改名');
      expect(kept.estimatedMinutes, 45);
      expect(kept.title, '改名');

      final cleared = sample.copyWith(clearEstimatedMinutes: true);
      expect(cleared.estimatedMinutes, isNull);
      expect(cleared.title, '评审会');
    });

    test('旧数据无该字段：toMap 写 null 键、往返仍为 null', () {
      final map = _event().toMap();
      expect(map.containsKey('estimatedMinutes'), isTrue);
      expect(map['estimatedMinutes'], isNull);
      expect(ScheduleEvent.fromMap(map).estimatedMinutes, isNull);
    });
  });
}
