import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/today/today_items.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'today uses source IDs and dates, excluding completed, future and undated',
    () {
      final records = <TodoRecord>[
        const TodoRecord(id: 'later', title: '取件', dueDate: '2026-12-06'),
        const TodoRecord(
          id: 'today',
          title: '取件',
          dueDate: '2026-12-05',
          dueTime: '18:00',
        ),
        const TodoRecord(id: 'old', title: '取件', dueDate: '2026-12-04'),
        const TodoRecord(
          id: 'done',
          title: '已完成',
          dueDate: '2026-12-05',
          completedAt: 1,
        ),
        const TodoRecord(id: 'inbox', title: '未安排'),
        const TodoRecord(id: 'invalid', title: '坏日期', dueDate: '2026-02-31'),
      ];
      final today = todayTodos(records, '2026-12-05');
      expect(today.map((item) => item.id), <String>['old', 'today']);
      expect(today.last.reason, contains('2026-12-05 18:00'));
      expect(today.first.reason, contains('已逾期'));
      expect(todayTodos(records, '2026-12-06').map((item) => item.id), <String>[
        'old',
        'today',
        'later',
      ]);
    },
  );

  test(
    'expiry reuses earliest date and configured threshold, excludes handled',
    () {
      final rows = <ExpiryRecord>[
        const ExpiryRecord(
          id: 'earliest',
          name: '牛奶',
          categoryId: '',
          categoryName: '',
          productionDate: '2026-12-01',
          shelfLifeValue: 7,
          shelfLifeUnit: 'd',
          directExpiryDate: '2026-12-10',
          openDate: '2026-12-02',
          openLifeValue: 2,
          openLifeUnit: 'd',
        ),
        const ExpiryRecord(
          id: 'threshold',
          name: '牛奶',
          categoryId: '',
          categoryName: '',
          directExpiryDate: '2026-12-12',
        ),
        const ExpiryRecord(
          id: 'handled',
          name: '处理过',
          categoryId: '',
          categoryName: '',
          directExpiryDate: '2026-12-04',
          handledAt: '2026-12-04',
        ),
        const ExpiryRecord(
          id: 'invalid',
          name: '日期未定',
          categoryId: '',
          categoryName: '',
        ),
      ];
      final today = todayExpiry(rows, '2026-12-05', 7);
      expect(today.map((item) => item.id), <String>['earliest', 'threshold']);
      expect(today.first.reason, contains('2026-12-04（开封日期推算）'));
      expect(
        todayExpiry(rows, '2026-12-05', 3).map((item) => item.id),
        <String>['earliest'],
      );
    },
  );

  test(
    'habit check-ins only hide the matching record on the matching local day',
    () {
      const habits = <Habit>[
        Habit(id: 'one', name: '阅读', createdAtLocalDay: '2026-12-01'),
        Habit(id: 'two', name: '阅读', createdAtLocalDay: '2026-12-01'),
        Habit(id: 'future', name: '稍后开始', createdAtLocalDay: '2026-12-07'),
      ];
      const checks = <CheckIn>[
        CheckIn(habitId: 'one', dateKey: '2026-12-05', updatedAt: 1),
        CheckIn(habitId: 'two', dateKey: '2026-12-04', updatedAt: 2),
      ];
      expect(
        todayHabits(habits, checks, '2026-12-05').map((item) => item.id),
        <String>['two'],
      );
      expect(todayHabits(habits, checks, '2026-12-06').length, 2);
      expect(
        todayHabits(habits, checks, '2026-12-05').map((item) => item.id),
        <String>['two'],
        reason: '桌面小组件原投影仍只包含今日未打卡习惯',
      );
      final schedule = scheduleTodayHabits(
        habits,
        checks,
        '2026-12-05',
      );
      expect(schedule.map((item) => item.id), <String>['two', 'one']);
      expect(schedule.map((item) => item.checked), <bool>[false, true]);
      expect(schedule.last.reason, contains('今天已打卡'));
      expect(
        scheduleTodayHabits(habits, checks, '2026-12-06').length,
        2,
        reason: '日程页展示当天已创建的所有习惯，未来创建的仍隐藏',
      );
    },
  );

  // --------------------------------------------------------------------------
  // PA-1A · 今日时间轴冲突检测（设计第三章 §3.3；B3 / B5 / B7）
  // --------------------------------------------------------------------------

  group('todayBlockConflicts：左闭右开、相接不冲突、缓冲可配（B3）', () {
    const a = TodayTimeBlock(
      module: DataCenterModule.schedule,
      id: 'a',
      title: '评审会',
      startMinute: 10 * 60,
      endMinute: 11 * 60,
    );

    test('相接（10:00–11:00 与 11:00–12:00）默认 0 缓冲不判冲突', () {
      const touching = TodayTimeBlock(
        module: DataCenterModule.todo,
        id: 'b',
        title: '写材料',
        startMinute: 11 * 60,
        endMinute: 12 * 60,
      );
      expect(todayBlockConflicts(<TodayTimeBlock>[a, touching]), isEmpty);
    });

    test('重叠 30 分钟判冲突，并报告原始重叠分钟数', () {
      const overlapping = TodayTimeBlock(
        module: DataCenterModule.todo,
        id: 'b',
        title: '写材料',
        startMinute: 10 * 60 + 30,
        endMinute: 11 * 60 + 30,
      );
      final conflict = todayBlockConflicts(
        <TodayTimeBlock>[a, overlapping],
      ).single;
      expect(conflict.a.id, 'a');
      expect(conflict.b.id, 'b');
      expect(conflict.overlapMinutes, 30);
      expect(conflict.gapMinutes, 0);
    });

    test('缓冲 15 分钟：相接两项判冲突（两侧各扩 15），原始重叠仍为 0', () {
      const touching = TodayTimeBlock(
        module: DataCenterModule.todo,
        id: 'b',
        title: '写材料',
        startMinute: 11 * 60,
        endMinute: 12 * 60,
      );
      final conflict = todayBlockConflicts(
        <TodayTimeBlock>[a, touching],
        bufferMinutes: kTodayConflictBufferConfiguredMinutes,
      ).single;
      expect(conflict.overlapMinutes, 0);
      expect(conflict.gapMinutes, 0);
    });

    test('空区间与任何块都不相交（B5 的 dueTime = 00:00 场景）', () {
      const zero = TodayTimeBlock(
        module: DataCenterModule.todo,
        id: 'zero',
        title: '零点截止',
        startMinute: 0,
        endMinute: 0,
      );
      expect(todayBlockConflicts(<TodayTimeBlock>[zero, a]), isEmpty);
    });
  });

  group('buildTodayTimeline：时间块推导与未排入分类（B7）', () {
    test('日程 10:00–11:00 与 10:30–11:30：冲突、重叠 30 分钟、备选 2 个', () {
      final timeline = buildTodayTimeline(
        dateKey: '2026-12-13',
        events: <ScheduleEvent>[
          _event(
            id: 'a',
            title: '评审会',
            startTime: '10:00',
            endTime: '11:00',
          ),
          _event(
            id: 'b',
            title: '对齐会',
            startTime: '10:30',
            endTime: '11:30',
          ),
        ],
        todos: const <TodoRecord>[],
      );
      expect(timeline.blocks.map((block) => block.id), <String>['a', 'b']);
      final conflict = timeline.conflicts.single;
      expect(conflict.a.id, 'a');
      expect(conflict.b.id, 'b');
      expect(conflict.overlapMinutes, 30);
      // 给目标项（a，60 分钟）的备选：08:00–10:30、11:30–22:00 两段。
      final slots = todayAlternativeSlots(
        timeline.blocks.first,
        timeline.blocks,
      );
      expect(
        slots.map((slot) => (slot.startMinute, slot.endMinute)).toList(),
        <(int, int)>[(8 * 60, 10 * 60 + 30), (11 * 60 + 30, 22 * 60)],
      );
    });

    test('日程 10:00–11:00 与 11:00–12:00：相接不冲突', () {
      final timeline = buildTodayTimeline(
        dateKey: '2026-12-13',
        events: <ScheduleEvent>[
          _event(
            id: 'a',
            startTime: '10:00',
            endTime: '11:00',
          ),
          _event(
            id: 'b',
            startTime: '11:00',
            endTime: '12:00',
          ),
        ],
        todos: const <TodoRecord>[],
      );
      expect(timeline.blocks, hasLength(2));
      expect(timeline.conflicts, isEmpty);
    });

    test('缓冲 15 分钟：相接两项判冲突，备选起点相应后移 2 × 15 分钟', () {
      final events = <ScheduleEvent>[
        _event(id: 'a', startTime: '10:00', endTime: '11:00'),
        _event(id: 'b', startTime: '11:00', endTime: '12:00'),
      ];
      final plain = buildTodayTimeline(
        dateKey: '2026-12-13',
        events: events,
        todos: const <TodoRecord>[],
      );
      final buffered = buildTodayTimeline(
        dateKey: '2026-12-13',
        events: events,
        todos: const <TodoRecord>[],
        bufferMinutes: kTodayConflictBufferConfiguredMinutes,
      );
      expect(plain.conflicts, isEmpty);
      expect(buffered.bufferMinutes, 15);
      expect(buffered.conflicts, hasLength(1));
      final target = plain.blocks.first;
      final plainSlots = todayAlternativeSlots(target, plain.blocks);
      final bufferedSlots = todayAlternativeSlots(
        target,
        buffered.blocks,
        bufferMinutes: kTodayConflictBufferConfiguredMinutes,
      );
      expect(
        plainSlots.map((slot) => slot.startMinute).toList(),
        <int>[8 * 60, 12 * 60],
      );
      expect(
        bufferedSlots.map((slot) => slot.startMinute).toList(),
        <int>[8 * 60, 12 * 60 + 30],
        reason: '判定口径 gap < 2×缓冲 ⇒ 备选空档让出 2×15 分钟',
      );
    });

    test('缓冲 15 分钟：接受备选后重新判定 conflicts 为空（C2）', () {
      final events = <ScheduleEvent>[
        _event(id: 'a', startTime: '10:00', endTime: '11:00'),
        _event(id: 'b', startTime: '11:00', endTime: '12:00'),
      ];
      final buffered = buildTodayTimeline(
        dateKey: '2026-12-13',
        events: events,
        todos: const <TodoRecord>[],
        bufferMinutes: kTodayConflictBufferConfiguredMinutes,
      );
      final target = buffered.blocks.first;
      final slots = todayAlternativeSlots(
        target,
        buffered.blocks,
        bufferMinutes: kTodayConflictBufferConfiguredMinutes,
      );
      expect(
        slots.map((slot) => slot.startMinute).toList(),
        <int>[8 * 60, 12 * 60 + 30],
      );
      // 接受 12:30 这个备选后：a 移到 [12:30, 13:30)，与 b [11:00, 12:00)
      // 的间隔 = 30 = 2×15 → 不再判冲突（接受备选必须让冲突消失）。
      final lastSlot = slots.last;
      final moved = TodayTimeBlock(
        module: target.module,
        id: target.id,
        title: target.title,
        startMinute: lastSlot.startMinute,
        endMinute: lastSlot.startMinute + target.durationMinutes,
      );
      final after = <TodayTimeBlock>[moved, buffered.blocks.last];
      expect(
        todayBlockConflicts(
          after,
          bufferMinutes: kTodayConflictBufferConfiguredMinutes,
        ),
        isEmpty,
      );
    });

    test('待办倒推块：dueTime 15:00 + 预估 60 → [14:00, 15:00)', () {
      final timeline = buildTodayTimeline(
        dateKey: '2026-12-13',
        events: const <ScheduleEvent>[],
        todos: <TodoRecord>[
          _todo(id: 't1', dueTime: '15:00', estimatedMinutes: 60),
        ],
      );
      final block = timeline.blocks.single;
      expect(block.module, DataCenterModule.todo);
      expect(block.startMinute, 14 * 60);
      expect(block.endMinute, 15 * 60);
      expect(block.durationMinutes, 60);
    });

    test('B5 跨午夜：dueTime 00:00 的倒推块裁剪为 [00:00, 00:00)，不冲突', () {
      final timeline = buildTodayTimeline(
        dateKey: '2026-12-14',
        events: <ScheduleEvent>[
          _event(
            id: 's',
            startDate: '2026-12-14',
            startTime: '10:00',
            endTime: '11:00',
          ),
        ],
        todos: <TodoRecord>[
          _todo(
            id: 't',
            dueDate: '2026-12-14',
            dueTime: '00:00',
            estimatedMinutes: 30,
          ),
        ],
      );
      expect(timeline.blocks, hasLength(2));
      final block = timeline.blocks.singleWhere((item) => item.id == 't');
      expect(block.startMinute, 0);
      expect(block.endMinute, 0);
      expect(block.isEmpty, isTrue);
      expect(timeline.conflicts, isEmpty);
      expect(
        todayAlternativeSlots(block, timeline.blocks),
        isEmpty,
        reason: '空区间没有时长，不给备选',
      );
    });

    test('倒推块被 00:00 裁剪：备选按该项时长而非几何时长', () {
      final timeline = buildTodayTimeline(
        dateKey: '2026-12-13',
        events: <ScheduleEvent>[
          _event(id: 'a', startTime: '08:00', endTime: '09:45'),
          _event(id: 'b', startTime: '10:30', endTime: '22:00'),
        ],
        todos: <TodoRecord>[
          _todo(id: 't', dueTime: '00:30', estimatedMinutes: 60),
        ],
      );
      final block = timeline.blocks.singleWhere((item) => item.id == 't');
      expect(block.startMinute, 0);
      expect(block.endMinute, 30);
      expect(
        block.durationMinutes,
        30,
        reason: '落入当日的几何时长只有 30 分钟',
      );
      // 08:00–22:00 窗口内只剩 09:45–10:30（45 分钟）一段空档。
      expect(
        todayAlternativeSlots(
          block,
          timeline.blocks,
        ).map((slot) => (slot.startMinute, slot.endMinute)).toList(),
        <(int, int)>[(9 * 60 + 45, 10 * 60 + 30)],
        reason: '几何时长 30 分钟放得进 45 分钟空档',
      );
      expect(
        todayAlternativeSlots(block, timeline.blocks, durationMinutes: 60),
        isEmpty,
        reason: '该项时长 60 分钟放不进 45 分钟空档',
      );
    });

    test('只开始无结束的日程：startTime 09:00 + 预估 30 → [09:00, 09:30)', () {
      final timeline = buildTodayTimeline(
        dateKey: '2026-12-13',
        events: <ScheduleEvent>[
          _event(id: 's', startTime: '09:00', estimatedMinutes: 30),
        ],
        todos: const <TodoRecord>[],
      );
      final block = timeline.blocks.single;
      expect(block.startMinute, 9 * 60);
      expect(block.endMinute, 9 * 60 + 30);
    });

    test('有起止时间的日程：实际 endTime − startTime 优先于预估时长', () {
      final timeline = buildTodayTimeline(
        dateKey: '2026-12-13',
        events: <ScheduleEvent>[
          _event(
            id: 's',
            startTime: '09:00',
            endTime: '10:00',
            estimatedMinutes: 30,
          ),
        ],
        todos: const <TodoRecord>[],
      );
      expect(timeline.blocks.single.durationMinutes, 60);
    });

    test('未排入时间轴：全天日程 / 无 dueTime 待办 / 无预估时长待办', () {
      final timeline = buildTodayTimeline(
        dateKey: '2026-12-13',
        events: <ScheduleEvent>[
          _event(id: 'allday', startTime: null),
          _event(id: 'placed', startTime: '10:00', endTime: '11:00'),
        ],
        todos: <TodoRecord>[
          _todo(id: 'noDueTime', dueTime: null),
          _todo(id: 'noEstimate', dueTime: '18:00'),
          _todo(
            id: 'done',
            dueTime: '18:00',
            estimatedMinutes: 30,
            completedAt: 1,
          ),
          _todo(
            id: 'tomorrow',
            dueDate: '2026-12-14',
            dueTime: '18:00',
            estimatedMinutes: 30,
          ),
        ],
      );
      expect(timeline.blocks.map((block) => block.id), <String>['placed']);
      expect(
        timeline.unplaced.map((item) => (item.id, item.reason)).toList(),
        <(String, TodayUnplacedReason)>[
          ('noDueTime', TodayUnplacedReason.todoWithoutDueTime),
          ('noEstimate', TodayUnplacedReason.todoWithoutEstimatedMinutes),
          ('allday', TodayUnplacedReason.allDaySchedule),
        ],
      );
      expect(timeline.conflicts, isEmpty);
      // 未排入项不占窗口：唯一块的备选就是整段 08:00–22:00。
      final slot = todayAlternativeSlots(
        timeline.blocks.single,
        timeline.blocks,
      ).single;
      expect(slot.startMinute, kTodayWindowStartMinute);
      expect(slot.endMinute, kTodayWindowEndMinute);
    });

    test('未排入时间轴：日程只有开始时刻、无结束与预估 → scheduleWithoutDuration（T5）', () {
      final timeline = buildTodayTimeline(
        dateKey: '2026-12-13',
        events: <ScheduleEvent>[
          _event(id: 'noDuration', startTime: '09:00'),
        ],
        todos: const <TodoRecord>[],
      );
      expect(timeline.blocks, isEmpty);
      expect(
        timeline.unplaced.single.reason,
        TodayUnplacedReason.scheduleWithoutDuration,
      );
    });

    test('未排入时间轴：时刻非法 → invalidTime（T5）', () {
      final timeline = buildTodayTimeline(
        dateKey: '2026-12-13',
        events: <ScheduleEvent>[
          _event(id: 'badTime', startTime: '25:00'),
        ],
        todos: const <TodoRecord>[],
      );
      expect(timeline.blocks, isEmpty);
      expect(
        timeline.unplaced.single.reason,
        TodayUnplacedReason.invalidTime,
      );
    });

    test('备选：窗口 08:00–22:00 内按时长找前 3 个空档、不跨天', () {
      final timeline = buildTodayTimeline(
        dateKey: '2026-12-13',
        events: <ScheduleEvent>[
          _event(id: 'a', startTime: '09:00', endTime: '10:00'),
          _event(id: 'b', startTime: '14:00', endTime: '15:00'),
        ],
        todos: const <TodoRecord>[],
      );
      const target = TodayTimeBlock(
        module: DataCenterModule.todo,
        id: 't',
        title: '写材料',
        startMinute: 15 * 60,
        endMinute: 16 * 60,
      );
      final slots = todayAlternativeSlots(target, timeline.blocks);
      expect(
        slots.map((slot) => (slot.startMinute, slot.endMinute)).toList(),
        <(int, int)>[
          (8 * 60, 9 * 60),
          (10 * 60, 14 * 60),
          (15 * 60, 22 * 60),
        ],
      );
      expect(
        todayAlternativeSlots(target, timeline.blocks, limit: 2).length,
        2,
      );
      expect(
        slots.every((slot) => slot.endMinute <= kTodayWindowEndMinute),
        isTrue,
        reason: '备选不跨天、不超出 22:00 窗口',
      );
    });

    test('重复事件只展开当日一场；单场跨天在起始日只计当日部分（裁到 24:00）', () {
      final timeline = buildTodayTimeline(
        dateKey: '2026-12-13',
        events: <ScheduleEvent>[
          _event(
            id: 'daily',
            startDate: '2026-12-01',
            startTime: '09:00',
            estimatedMinutes: 30,
            repeat: 'daily',
          ),
          _event(
            id: 'cross',
            startTime: '23:00',
            endDate: '2026-12-14',
            endTime: '01:00',
          ),
        ],
        todos: const <TodoRecord>[],
      );
      expect(timeline.blocks.map((block) => block.id), <String>[
        'daily',
        'cross',
      ]);
      final daily = timeline.blocks.firstWhere((block) => block.id == 'daily');
      expect(daily.startMinute, 9 * 60);
      expect(daily.endMinute, 9 * 60 + 30);
      final cross = timeline.blocks.firstWhere((block) => block.id == 'cross');
      expect(cross.startMinute, 23 * 60);
      expect(cross.endMinute, 24 * 60);
    });

    test('单场跨天反方向：昨天 22:00 → 今天 02:00，今天计 [00:00, 02:00)（C3 / T4）', () {
      final timeline = buildTodayTimeline(
        dateKey: '2026-12-13',
        events: <ScheduleEvent>[
          _event(
            id: 'overnight',
            startDate: '2026-12-12',
            startTime: '22:00',
            endDate: '2026-12-13',
            endTime: '02:00',
          ),
        ],
        todos: const <TodoRecord>[],
      );
      final block = timeline.blocks.single;
      expect(block.id, 'overnight');
      expect(block.startMinute, 0, reason: '昨天开始的部分不进今天');
      expect(block.endMinute, 2 * 60, reason: '今天只计 00:00–02:00');
      expect(timeline.unplaced, isEmpty);
    });

    test('重复日程的 endDate 不参与当日块长度：不延伸到 24:00（C3① / T9）', () {
      final timeline = buildTodayTimeline(
        dateKey: '2026-12-13',
        events: <ScheduleEvent>[
          _event(
            id: 'weekly',
            startDate: '2026-12-06',
            startTime: '09:00',
            endTime: '10:00',
            endDate: '2026-12-31',
            repeat: 'weekly',
          ),
        ],
        todos: const <TodoRecord>[],
      );
      final block = timeline.blocks.single;
      expect(block.id, 'weekly');
      expect(block.startMinute, 9 * 60);
      expect(
        block.endMinute,
        10 * 60,
        reason: '重复事件忽略 endDate；endDate 不参与当日块长度',
      );
      expect(timeline.conflicts, isEmpty);
      // ⚠️ T9/T13：本批口径是「重复事件忽略 endDate」——它既不是系列终点
      //   过滤条件，也不把当日块扩到 24:00；若以后要支持系列终点，需在
      //   scheduleOccurrencesInRange 展开处另立规则并补 endDate 之后的用例。
    });

    test('重复日程 endTime == startTime → invalidTime，不扩成 09:00–24:00（C8）', () {
      final timeline = buildTodayTimeline(
        dateKey: '2026-12-13',
        events: <ScheduleEvent>[
          _event(
            id: 'zero',
            startDate: '2026-12-13',
            startTime: '09:00',
            endTime: '09:00',
            repeat: 'daily',
          ),
        ],
        todos: const <TodoRecord>[],
      );
      expect(timeline.blocks, isEmpty);
      expect(
        timeline.unplaced.single.reason,
        TodayUnplacedReason.invalidTime,
      );
      expect(timeline.conflicts, isEmpty);
    });
  });
}

ScheduleEvent _event({
  String id = 's1',
  String title = '开会',
  String startDate = '2026-12-13',
  String? startTime = '15:00',
  String? endDate,
  String? endTime,
  String? repeat,
  int? estimatedMinutes,
}) => ScheduleEvent(
  id: id,
  title: title,
  startDate: startDate,
  startTime: startTime,
  endDate: endDate,
  endTime: endTime,
  repeat: repeat,
  estimatedMinutes: estimatedMinutes,
  createdAt: 1,
  updatedAt: 1,
);

TodoRecord _todo({
  String id = 't1',
  String title = '写材料',
  String? dueDate = '2026-12-13',
  String? dueTime,
  int? estimatedMinutes,
  int? completedAt,
}) => TodoRecord(
  id: id,
  title: title,
  dueDate: dueDate,
  dueTime: dueTime,
  estimatedMinutes: estimatedMinutes,
  completedAt: completedAt,
);
