import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/schedule_rules.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/today/today_items.dart';
import 'package:flutter_test/flutter_test.dart';

ScheduleEvent _event({
  String id = 'e1',
  String startDate = '2026-12-21',
  String? startTime,
  String? endDate,
  String? endTime,
  String? repeat,
  int? estimatedMinutes,
}) {
  return ScheduleEvent(
    id: id,
    title: '日程 $id',
    startDate: startDate,
    startTime: startTime,
    endDate: endDate,
    endTime: endTime,
    repeat: repeat,
    estimatedMinutes: estimatedMinutes,
    createdAt: 0,
    updatedAt: 0,
  );
}

List<ScheduleDayBlock> _blocksOn(ScheduleEvent event, String dateKey) =>
    scheduleDayBlocksOf(
      startDate: event.startDate,
      startTime: event.startTime,
      endDate: event.endDate,
      endTime: event.endTime,
      repeat: event.repeat,
      estimatedMinutes: event.estimatedMinutes,
      dateKey: dateKey,
    );

List<int> _minutesOn(ScheduleEvent event, String dateKey) =>
    _blocksOn(event, dateKey).map((block) => block.minutes).toList();

void main() {
  group('整段时长', () {
    test('明确起止优先于预估', () {
      expect(
        scheduleDurationMinutesOf(
          startDate: '2026-12-21',
          startTime: '09:00',
          endDate: '2026-12-21',
          endTime: '10:00',
          estimatedMinutes: 30,
        ),
        60,
      );
    });

    test('只有开始时刻按预估时长', () {
      expect(
        scheduleDurationMinutesOf(
          startDate: '2026-12-21',
          startTime: '23:30',
          estimatedMinutes: 90,
        ),
        90,
      );
      expect(
        scheduleDurationMinutesOf(
          startDate: '2026-12-21',
          startTime: '10:00',
        ),
        0,
      );
    });

    test('全天事件按日期跨度每天整天', () {
      expect(
        scheduleDurationMinutesOf(
          startDate: '2026-12-21',
          endDate: '2026-12-22',
        ),
        2880,
      );
    });

    test('重复场次跨午夜按当日到 24:00 加次日', () {
      expect(
        scheduleDurationMinutesOf(
          startDate: '2026-12-21',
          startTime: '23:30',
          endTime: '01:00',
          repeat: 'weekly',
        ),
        90,
      );
    });

    test('单场跨日按日期跨度加起止差', () {
      expect(
        scheduleDurationMinutesOf(
          startDate: '2026-12-21',
          startTime: '23:00',
          endDate: '2026-12-22',
          endTime: '02:00',
        ),
        180,
      );
    });

    test('重复事件忽略结束日期', () {
      expect(
        scheduleDurationMinutesOf(
          startDate: '2026-12-21',
          startTime: '09:00',
          endDate: '2027-01-31',
          endTime: '10:00',
          repeat: 'weekly',
        ),
        60,
      );
    });

    test('非法日期与倒置日期返回 null', () {
      expect(
        scheduleDurationMinutesOf(startDate: '2026-02-30', startTime: '09:00'),
        isNull,
      );
      expect(
        scheduleDurationMinutesOf(
          startDate: '2026-12-22',
          startTime: '09:00',
          endDate: '2026-12-21',
          endTime: '10:00',
        ),
        isNull,
      );
      expect(
        scheduleDurationMinutesOf(startDate: '2026-12-21', startTime: '25:00'),
        isNull,
      );
    });
  });

  group('当日占用块', () {
    test('同日一场只占当日', () {
      final event = _event(startTime: '09:00', endTime: '10:00', estimatedMinutes: 30);
      expect(_minutesOn(event, '2026-12-21'), <int>[60]);
      expect(_minutesOn(event, '2026-12-20'), isEmpty);
      expect(_minutesOn(event, '2026-12-22'), isEmpty);
      expect(_blocksOn(event, '2026-12-21').single.start, 9 * 60);
      expect(_blocksOn(event, '2026-12-21').single.end, 10 * 60);
    });

    test('预估时长越过午夜时次日补足剩余', () {
      final event = _event(startTime: '23:30', estimatedMinutes: 90);
      expect(_minutesOn(event, '2026-12-21'), <int>[30]);
      expect(_blocksOn(event, '2026-12-21').single.start, 23 * 60 + 30);
      expect(_minutesOn(event, '2026-12-22'), <int>[60]);
      expect(_blocksOn(event, '2026-12-22').single.start, 0);
      expect(_blocksOn(event, '2026-12-22').single.end, 60);
      expect(_minutesOn(event, '2026-12-23'), isEmpty);
    });

    test('缺时长的事件没有占用块', () {
      final event = _event(startTime: '10:00');
      expect(_minutesOn(event, '2026-12-21'), isEmpty);
      expect(_minutesOn(event, '2026-12-22'), isEmpty);
    });

    test('全天两日逐日整天', () {
      final event = _event(endDate: '2026-12-22');
      expect(_minutesOn(event, '2026-12-21'), <int>[1440]);
      expect(_minutesOn(event, '2026-12-22'), <int>[1440]);
      expect(_minutesOn(event, '2026-12-23'), isEmpty);
    });

    test('每周重复跨午夜次日照常有占用且只计一场', () {
      final event = _event(
        startTime: '23:30',
        endTime: '01:00',
        repeat: 'weekly',
      );
      expect(_minutesOn(event, '2026-12-21'), <int>[30]);
      expect(_minutesOn(event, '2026-12-22'), <int>[60]);
      expect(_blocksOn(event, '2026-12-22').single.start, 0);
      expect(_minutesOn(event, '2026-12-23'), isEmpty);
      expect(_minutesOn(event, '2026-12-28'), <int>[30]);
      // 下一场前的空档日不因回看而重复计。
      expect(_minutesOn(event, '2026-12-29'), <int>[60]);
      expect(_minutesOn(event, '2026-12-30'), isEmpty);
    });

    test('到次日 00:00 结束不占次日', () {
      final event = _event(
        startTime: '23:00',
        endDate: '2026-12-22',
        endTime: '00:00',
      );
      expect(_minutesOn(event, '2026-12-21'), <int>[60]);
      expect(_blocksOn(event, '2026-12-22'), isEmpty);
      final timeline = buildTodayTimeline(
        dateKey: '2026-12-22',
        events: <ScheduleEvent>[event],
        todos: const <TodoRecord>[],
      );
      expect(timeline.blocks, isEmpty);
      final next = _event(id: 'e2', startDate: '2026-12-22', startTime: '00:00');
      expect(next.startTime, '00:00');
      expect(_minutesOn(next, '2026-12-22'), isEmpty);
    });

    test('非法的时刻与结束日不产生占用', () {
      final badTime = _event(startTime: '09:60', endTime: '10:00');
      expect(_minutesOn(badTime, '2026-12-21'), isEmpty);
      final badEndDate = _event(
        startTime: '09:00',
        endDate: '2026-02-30',
        endTime: '10:00',
      );
      expect(_minutesOn(badEndDate, '2026-12-21'), isEmpty);
    });

    test('长预估按时长回看逐日裁切', () {
      final event = _event(startTime: '09:00', estimatedMinutes: 2880);
      expect(_minutesOn(event, '2026-12-21'), <int>[900]);
      expect(_minutesOn(event, '2026-12-22'), <int>[1440]);
      expect(_minutesOn(event, '2026-12-23'), <int>[540]);
      expect(_minutesOn(event, '2026-12-24'), isEmpty);
    });

    test('每天重复的跨午夜场次与自身当日场次各成一块', () {
      final event = _event(
        startTime: '23:00',
        endTime: '01:00',
        repeat: 'daily',
      );
      final blocks = _blocksOn(event, '2026-12-22');
      expect(blocks.map((block) => block.minutes).toList(), <int>[60, 60]);
      expect(blocks.first.start, 0);
      expect(blocks.last.end, 1440);
    });
  });

  group('今天页时间轴复用同一口径', () {
    test('缺时长的事件仍列出但归入未排入', () {
      final event = _event(startTime: '10:00');
      final timeline = buildTodayTimeline(
        dateKey: '2026-12-21',
        events: <ScheduleEvent>[event],
        todos: const <TodoRecord>[],
      );
      expect(timeline.blocks, isEmpty);
      expect(timeline.unplaced.single.id, 'e1');
      expect(
        timeline.unplaced.single.reason,
        TodayUnplacedReason.scheduleWithoutDuration,
      );
    });

    test('跨入次日早晨的一段出现在次日时间轴', () {
      final event = _event(startTime: '23:30', estimatedMinutes: 90);
      final timeline = buildTodayTimeline(
        dateKey: '2026-12-22',
        events: <ScheduleEvent>[event],
        todos: const <TodoRecord>[],
      );
      expect(timeline.blocks.single.id, 'e1');
      expect(timeline.blocks.single.startMinute, 0);
      expect(timeline.blocks.single.endMinute, 60);
      expect(timeline.unplaced, isEmpty);
    });

    test('今天范围收前夜跨入与当日重复实例各一次', () {
      final overnight = _event(
        id: 'carry',
        startDate: '2026-12-21',
        startTime: '22:00',
        endDate: '2026-12-22',
        endTime: '02:00',
      );
      final daily = _event(
        id: 'daily',
        startDate: '2026-12-01',
        startTime: '07:00',
        endTime: '08:00',
        repeat: 'daily',
      );
      final tomorrow = _event(
        id: 'tomorrow',
        startDate: '2026-12-23',
        startTime: '09:00',
        endTime: '10:00',
      );
      final items = scheduleEvents(
        <ScheduleEvent>[overnight, daily, tomorrow],
        '2026-12-22',
        ScheduleRange.today,
      );
      expect(items.map((item) => item.id).toList(), <String>['daily', 'carry']);
      expect(items.every((item) => item.date == '2026-12-22'), isTrue);
      expect(items.firstWhere((item) => item.id == 'carry').time, '22:00');
    });
  });
}
