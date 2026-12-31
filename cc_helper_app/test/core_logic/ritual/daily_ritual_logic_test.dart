// ============================================================================
// test/core_logic/ritual/daily_ritual_logic_test.dart
// ----------------------------------------------------------------------------
// PA-2A 步骤 3（工单 §3 步骤 3 :57、§4 测试 3 :72）：每日规划仪式纯计算单测。
//
// 【覆盖】（与工单 §4 测试 3 的断言要点逐条对应）
//   X    repeat:'daily' 事件经 scheduleOccurrencesInRange 口径在今日计 1 件；
//        跨天日程（昨 20:00–今 02:00）只计当日 2 小时；全天事件（startTime
//        null）只计件不计时长；reschedulable 仅「非重复 + 单日 + 开始日今天」；
//   Y    今日到期 + 已逾期未完成数，与简报 todoDetail 口径一致
//        （briefing.dart 的 BriefingCopy.todoDetail；用真实 LocalBriefingBuilder
//        对照）；
//   Z    createdAtLocalDay ≤ 今日的习惯数；
//   N    窗口 − 日程占用 − ΣestimatedMinutes（无值按 0、不写回字段），负数
//        归 0 并标超量，分项可展开；
//   Top3 四档排序（已逾期 > 今日到期带截止 > linkedTodoId 关联 > 创建早）；
//   超量 移走项 = Top3 候选内位次最靠后者、同位次 estimatedMinutes 更长者
//        先移，列 1–2 项；Top3 外项不进移走建议，只进件数辅提示；
//   习惯不计入时长阈值；
//   晚间 A = 当天完成待办数 + 当天已结束日程数（全天事件在发生日计 1）、
//        B = 未完成且到期日为今天；三句话为中性事实行（每行 ≤200 字）；
//   读失败 任一域读失败 → 该域标「读取失败」、N 标「按可读数据估算」、
//        其余域照常（工单 §5 纪律 #9）；
//   纯 Dart 源码扫描钉住 import 区（不含 Flutter / storage / agent）。
//
// 【口径来由】
//   · Σ 对 Y 全体求和：工单与设计都没写明求和集合，本口径是主会话
//     2026-12-13 按设计 :253 / :287 / :319 读出来的（提问 dwfq-924e39dd-3；
//     **不是用户的决定、用户尚未确认**）。用例钉的是这个口径；将来改口径时
//     连同 lib/core_logic/ritual/daily_ritual_logic.dart 的文件头一起改。
//   · 「今日发生」：重复事件走注入回调（这里绑真实的
//     scheduleOccurrencesInRange），单场事件按开始日–结束日的日期跨度归属
//     （与今天页时间轴 _eventOccursOn / _scheduleOutcome 同口径）——
//     经主会话授权（同上，不是用户的决定）。
//
// 【说明】被测模块本身是纯 Dart；本测试为了钉「与简报同口径」而引用
//   agent / storage 层（test/core_logic 下已有同类先例）。
// ============================================================================

import 'dart:io';

import 'package:cc_helper_app/agent/briefing.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/schedule_rules.dart';
import 'package:cc_helper_app/core_logic/habit/habit.dart';
import 'package:cc_helper_app/core_logic/ritual/daily_ritual_logic.dart';
import 'package:cc_helper_app/core_logic/todo/todo.dart' show TodoTask;
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:flutter_test/flutter_test.dart';

/// 固定的「今天」（设备本地时刻；2026-12-13 是星期日）。
final DateTime _now = DateTime(2026, 12, 13, 7, 30);

/// 晚间复盘用的「现在」（同一天 21:00）。
final DateTime _eveningNow = DateTime(2026, 12, 13, 21, 0);

/// 固定「今天」的日期串。
const String _today = '2026-12-13';

/// `_task` 的「不带 estimatedMinutes 键」哨兵（区分「缺键」与「键值 null」）。
const Object _absent = Object();

/// 工单 §4 测试 5 点名的评价词（晚间三句话不许出现）。
const List<String> _factJudgementWords = <String>[
  '超支',
  '花太多',
  '建议',
  '坚持得不好',
  '效率',
];

/// 超量提示不许出现的评价词（工单 §5 纪律 #2）。
///
/// 不含「建议」：设计 :318 的原文动作就是「建议把 XX 移到明天」。
const List<String> _overloadJudgementWords = <String>[
  '超支',
  '花太多',
  '坚持得不好',
  '效率',
  '太贪心',
];

/// 晨间计算用的空待办域（读到空库 ≠ 读失败）。
const RitualDomain<List<TodoTask>> _noTasks =
    RitualDomain<List<TodoTask>>.ok(<TodoTask>[]);

/// 晨间计算用的空习惯域。
const RitualDomain<RitualHabitData> _noHabits =
    RitualDomain<RitualHabitData>.ok(
      RitualHabitData(habits: <HabitRecord>[], checkins: <HabitCheckin>[]),
    );

/// 简报频控的内存实现（只借简报生成器对照口径，不测频控）。
class _MemoryFrequency implements BriefingFrequency {
  final Set<String> _sent = <String>{};

  @override
  Future<bool> alreadySent(String dateKey) async => _sent.contains(dateKey);

  @override
  Future<void> markSent(String dateKey) async {
    _sent.add(dateKey);
  }
}

/// 定位包根（向上找含被测源文件的目录），用于「纯 Dart」源码扫描。
Directory _findPackageRoot() {
  var dir = Directory.current.absolute;
  for (var i = 0; i < 8; i++) {
    final probe = File(
      '${dir.path}/lib/core_logic/ritual/daily_ritual_logic.dart',
    );
    if (probe.existsSync()) return dir;
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  throw StateError('未能定位包根（找不到 daily_ritual_logic.dart）');
}

/// 步骤 5 要绑的真实规则：重复日程某日是否有发生场。
bool _occursOn(RitualScheduleEvent event, String day) {
  return scheduleOccurrencesInRange(
    ScheduleEvent.fromMap(event),
    day,
    day,
  ).isNotEmpty;
}

/// 毫秒 → ISO 时间戳串（与 L1 `todoToTimestamp` 同形）。
String _iso(int ms) =>
    DateTime.fromMillisecondsSinceEpoch(ms).toUtc().toIso8601String();

/// 设备本地时刻 → 毫秒。
int _msOf(int year, int month, int day, int hour, int minute) =>
    DateTime(year, month, day, hour, minute).millisecondsSinceEpoch;

/// 今天某时刻 → 毫秒。
int _ms(int hour, int minute) => _msOf(2026, 12, 13, hour, minute);

/// 日程事件（经 `ScheduleEvent.toMap()` 产出 = 存储形态）。
RitualScheduleEvent _event({
  required String id,
  required String title,
  String startDate = _today,
  String? startTime,
  String? endDate,
  String? endTime,
  String? repeat,
  String? linkedTodoId,
  int? estimatedMinutes,
}) {
  return ScheduleEvent(
    id: id,
    title: title,
    startDate: startDate,
    startTime: startTime,
    endDate: endDate,
    endTime: endTime,
    repeat: repeat,
    linkedTodoId: linkedTodoId,
    createdAt: 0,
    updatedAt: 0,
    estimatedMinutes: estimatedMinutes,
  ).toMap();
}

/// 待办（L1 `TodoTask` 形态；默认今日到期、未完成、无预估时长）。
TodoTask _task({
  required String id,
  String dueISO = _today,
  String? dueTime,
  bool done = false,
  int? doneAtMs,
  int createdAtMs = 0,
  int postponeCount = 0,
  Object estimatedMinutes = _absent,
}) {
  return <String, dynamic>{
    'id': id,
    'title': '待办$id',
    'dueISO': dueISO,
    'repeat': '',
    'done': done,
    'doneAt': doneAtMs == null ? null : _iso(doneAtMs),
    'createdAt': _iso(createdAtMs),
    'postponeCount': postponeCount,
    'dueTime': ?dueTime,
    if (!identical(estimatedMinutes, _absent))
      'estimatedMinutes': estimatedMinutes,
  };
}

/// 习惯（经 `Habit.toMap()` 产出）。
HabitRecord _habit(String id, {String created = '2026-12-01'}) {
  return Habit(id: id, name: '习惯$id', createdAtLocalDay: created).toMap();
}

/// 打卡（经 `CheckIn.toMap()` 产出）。
HabitCheckin _checkin(String habitId, {String day = _today}) {
  return CheckIn(habitId: habitId, dateKey: day, updatedAt: 0).toMap();
}

/// 工具层模型 → L1 形态（真实链路是反方向 `_toRecord`；这里只为把内存
/// 仓储 `list()` 的结果喂给模块）。
TodoTask _toTask(TodoRecord record) {
  return <String, dynamic>{
    'id': record.id,
    'title': record.title,
    'dueISO': record.dueDate ?? '',
    'repeat': record.repeat ?? '',
    'done': record.completedAt != null,
    'doneAt': record.completedAt == null ? null : _iso(record.completedAt!),
    'createdAt': _iso(record.createdAt),
    'dueTime': record.dueTime,
    'estimatedMinutes': record.estimatedMinutes,
  };
}

/// 晨间计算封装（默认 08:00–22:00 窗口、三个域都读到）。
RitualMorning _morning({
  List<RitualScheduleEvent> events = const <RitualScheduleEvent>[],
  List<TodoTask> tasks = const <TodoTask>[],
  List<HabitRecord> habits = const <HabitRecord>[],
  List<HabitCheckin> checkins = const <HabitCheckin>[],
  bool scheduleFailed = false,
  bool todoFailed = false,
  bool habitFailed = false,
  DateTime? now,
  int windowStart = 8 * 60,
  int windowEnd = 22 * 60,
}) {
  return computeMorningRitual(
    now: now ?? _now,
    repeatOccursOn: _occursOn,
    schedule: scheduleFailed
        ? const RitualDomain<List<RitualScheduleEvent>>.failed()
        : RitualDomain<List<RitualScheduleEvent>>.ok(events),
    dueTasks: todoFailed
        ? const RitualDomain<List<TodoTask>>.failed()
        : RitualDomain<List<TodoTask>>.ok(tasks),
    habits: habitFailed
        ? const RitualDomain<RitualHabitData>.failed()
        : RitualDomain<RitualHabitData>.ok(
            RitualHabitData(habits: habits, checkins: checkins),
          ),
    windowStartMinute: windowStart,
    windowEndMinute: windowEnd,
  );
}

/// 晚间计算封装（默认「现在」= 今天 21:00，体重 / 支出当天无记录）。
RitualEvening _evening({
  List<RitualScheduleEvent> events = const <RitualScheduleEvent>[],
  List<TodoTask> dueTasks = const <TodoTask>[],
  List<TodoTask> completedTasks = const <TodoTask>[],
  List<HabitRecord> habits = const <HabitRecord>[],
  List<HabitCheckin> checkins = const <HabitCheckin>[],
  bool scheduleFailed = false,
  bool dueFailed = false,
  bool completedFailed = false,
  bool habitFailed = false,
  bool weightFailed = false,
  bool expenseFailed = false,
  String weightTodayText = '',
  int expenseFen = 0,
  int expenseCount = 0,
  DateTime? now,
}) {
  return computeEveningRitual(
    now: now ?? _eveningNow,
    repeatOccursOn: _occursOn,
    schedule: scheduleFailed
        ? const RitualDomain<List<RitualScheduleEvent>>.failed()
        : RitualDomain<List<RitualScheduleEvent>>.ok(events),
    dueTasks: dueFailed
        ? const RitualDomain<List<TodoTask>>.failed()
        : RitualDomain<List<TodoTask>>.ok(dueTasks),
    completedTasks: completedFailed
        ? const RitualDomain<List<TodoTask>>.failed()
        : RitualDomain<List<TodoTask>>.ok(completedTasks),
    habits: habitFailed
        ? const RitualDomain<RitualHabitData>.failed()
        : RitualDomain<RitualHabitData>.ok(
            RitualHabitData(habits: habits, checkins: checkins),
          ),
    weightTodayText: weightFailed
        ? const RitualDomain<String>.failed()
        : RitualDomain<String>.ok(weightTodayText),
    expense: expenseFailed
        ? const RitualDomain<RitualExpenseFact>.failed()
        : RitualDomain<RitualExpenseFact>.ok(
            RitualExpenseFact(expenseFen: expenseFen, count: expenseCount),
          ),
  );
}

/// 推荐序列的 id 列表。
List<String> _ids(Iterable<RitualTodoPick> picks) {
  return <String>[for (final pick in picks) pick.id];
}

/// 移走建议的 id 列表。
List<String> _movedIds(RitualMorning morning) {
  return <String>[for (final item in morning.moveSuggestions) item.todo.id];
}

/// 三句话的文本列表。
List<String> _factTexts(RitualEvening evening) {
  return <String>[for (final line in evening.factLines) line.text];
}

void main() {
  group('X：今日日程数', () {
    test('自检：固定「今天」2026-12-13 是星期日（weekly 用例的前提）', () {
      expect(_now.weekday, DateTime.sunday);
    });

    test('「repeat:daily」事件经 scheduleOccurrencesInRange 口径在今日计 1 件', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(
            id: 'e1',
            title: '每日站会',
            startDate: '2026-11-01',
            repeat: 'daily',
            startTime: '09:00',
            endTime: '09:30',
          ),
        ],
      );
      expect(morning.schedule.state, RitualDomainState.ok);
      expect(morning.schedule.count, 1);
      expect(morning.schedule.items.single.id, 'e1');
      expect(morning.schedule.occupiedMinutes, 30);
    });

    test('reschedulable：仅「非重复 + 单日 + 开始日今天」为 true（C13）', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(
            id: 'single',
            title: '评审会',
            startTime: '10:00',
            endTime: '11:00',
          ),
          _event(
            id: 'repeat',
            title: '每日站会',
            startDate: '2026-12-01',
            repeat: 'daily',
            startTime: '09:00',
            endTime: '09:15',
          ),
          _event(
            id: 'cross',
            title: '出差',
            startTime: '14:00',
            endDate: '2026-12-14',
            endTime: '18:00',
          ),
        ],
      );
      final byId = <String, RitualScheduleSlice>{
        for (final item in morning.schedule.items) item.id: item,
      };
      expect(byId['single']!.reschedulable, isTrue);
      expect(byId['repeat']!.reschedulable, isFalse);
      expect(byId['cross']!.reschedulable, isFalse);
    });

    test('重复事件忽略 endDate：endDate 早于今天仍每日发生，当日块不看 endDate', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(
            id: 'e1',
            title: '每日站会',
            startDate: '2026-11-01',
            endDate: '2026-12-05',
            repeat: 'daily',
            startTime: '09:00',
            endTime: '10:00',
          ),
        ],
      );
      expect(morning.schedule.count, 1);
      // 当日块只用 startTime / endTime（09:00–10:00），不按 endDate 算成到 24:00
      expect(morning.schedule.occupiedMinutes, 60);
    });

    test('weekly 事件：今日是发生日才计（对照真实展开规则）', () {
      // 周日起的每周事件 → 今日（周日）发生；周一起的 → 今日不发生
      final onToday = _morning(
        events: <RitualScheduleEvent>[
          _event(
            id: 'w1',
            title: '周会',
            startDate: '2026-12-06',
            repeat: 'weekly',
          ),
        ],
      );
      final notToday = _morning(
        events: <RitualScheduleEvent>[
          _event(
            id: 'w2',
            title: '周会',
            startDate: '2026-12-07',
            repeat: 'weekly',
          ),
        ],
      );
      expect(onToday.schedule.count, 1);
      expect(notToday.schedule.count, 0);
    });

    test('过期 / 未来的单场事件今日不计；repeat 显式 none 按单场算', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(
            id: 'past',
            title: '已结束',
            startDate: '2026-12-10',
            endDate: '2026-12-12',
          ),
          _event(id: 'future', title: '未开始', startDate: '2026-12-14'),
          _event(id: 'today', title: '今天', repeat: 'none'),
        ],
      );
      expect(morning.schedule.count, 1);
      expect(morning.schedule.items.single.id, 'today');
    });

    test('跨天延续日：昨天开始今天结束的事件今天计 1 件', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(
            id: 'x',
            title: '跨天',
            startDate: '2026-12-12',
            startTime: '20:00',
            endDate: _today,
            endTime: '02:00',
          ),
        ],
      );
      expect(morning.schedule.count, 1);
    });

    test('跨天的全天事件在发生日各计 1 件、不计时长', () {
      final events = <RitualScheduleEvent>[
        _event(
          id: 'a',
          title: '三天全天',
          startDate: '2026-12-12',
          endDate: '2026-12-14',
        ),
      ];
      final first = _morning(events: events, now: DateTime(2026, 12, 12, 9));
      final middle = _morning(events: events);
      final last = _morning(events: events, now: DateTime(2026, 12, 14, 9));
      final outside = _morning(events: events, now: DateTime(2026, 12, 15, 9));
      expect(first.schedule.count, 1);
      expect(middle.schedule.count, 1);
      expect(last.schedule.count, 1);
      expect(outside.schedule.count, 0);
      expect(middle.schedule.occupiedMinutes, 0);
      expect(middle.schedule.items.single.allDay, isTrue);
    });

    test('注入回调只对重复事件调用，X 取回调的结果（无静默默认值）', () {
      var calls = 0;
      bool counting(RitualScheduleEvent event, String day) {
        calls += 1;
        expect(day, _today);
        return event['id'] == 'yes';
      }

      final morning = computeMorningRitual(
        now: _now,
        repeatOccursOn: counting,
        schedule: RitualDomain<List<RitualScheduleEvent>>.ok(
          <RitualScheduleEvent>[
            _event(id: 'single', title: '单场'),
            _event(
              id: 'yes',
              title: '重复·发生',
              startDate: '2026-12-01',
              repeat: 'daily',
            ),
            _event(
              id: 'no',
              title: '重复·回调说不发生',
              startDate: '2026-12-01',
              repeat: 'daily',
            ),
          ],
        ),
        dueTasks: _noTasks,
        habits: _noHabits,
        windowStartMinute: 8 * 60,
        windowEndMinute: 22 * 60,
      );
      expect(calls, 2);
      // X 计 2 件：单场事件按日期跨度归属（今天，不走回调）+ 重复事件
      // 'yes'（回调说今天发生）；'no' 按回调结果不计 → 没有静默默认值。
      expect(morning.schedule.count, 2);
      expect(
        morning.schedule.items.map((RitualScheduleSlice item) => item.id),
        <String>['single', 'yes'],
      );
    });
  });

  group('日程占用', () {
    test('跨天日程（昨 20:00–今 02:00）今天只计当日 2 小时；开始日计 4 小时', () {
      final events = <RitualScheduleEvent>[
        _event(
          id: 'x',
          title: '跨天',
          startDate: '2026-12-12',
          startTime: '20:00',
          endDate: _today,
          endTime: '02:00',
        ),
      ];
      final today = _morning(events: events);
      final firstDay = _morning(
        events: events,
        now: DateTime(2026, 12, 12, 12),
      );
      expect(today.schedule.count, 1);
      expect(today.schedule.occupiedMinutes, 120);
      expect(today.schedule.items.single.startMinute, 0);
      expect(today.schedule.items.single.endMinute, 120);
      expect(ritualFormatHours(today.schedule.occupiedMinutes ?? -1), '2.0 小时');
      expect(firstDay.schedule.occupiedMinutes, 240);
    });

    test('跨三天的日程：中间日全天占用（1440 分钟）', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(
            id: 'x',
            title: '跨三天',
            startDate: '2026-12-12',
            startTime: '20:00',
            endDate: '2026-12-14',
            endTime: '02:00',
          ),
        ],
      );
      expect(morning.schedule.occupiedMinutes, 1440);
    });

    test('跨天末日的剩余段按 estimatedMinutes 倒推', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(
            id: 'x',
            title: '跨天无结束',
            startDate: '2026-12-12',
            startTime: '20:00',
            endDate: _today,
            estimatedMinutes: 480,
          ),
        ],
      );
      // 20:00 起 8 小时 = 到今天 04:00 → 今天计 [00:00, 04:00)
      expect(morning.schedule.occupiedMinutes, 240);
      expect(morning.schedule.untimedCount, 0);
    });

    test('全天事件（startTime null）只计件不计时长', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[_event(id: 'a', title: '全天')],
      );
      expect(morning.schedule.count, 1);
      expect(morning.schedule.occupiedMinutes, 0);
      expect(morning.schedule.untimedCount, 0);
      expect(morning.freeMinutes, 840);
    });

    test('有起止事件按 endTime − startTime 之和计；预估不覆盖实际时长', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(id: 'a', title: '上午', startTime: '09:00', endTime: '10:30'),
          _event(
            id: 'b',
            title: '下午',
            startTime: '14:00',
            endTime: '15:00',
            estimatedMinutes: 300,
          ),
        ],
      );
      expect(morning.schedule.occupiedMinutes, 150);
    });

    test('只有开始时间：用 estimatedMinutes；没有预估只计件并计入 untimedCount', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(
            id: 'a',
            title: '有预估',
            startTime: '14:00',
            estimatedMinutes: 45,
          ),
          _event(id: 'b', title: '无预估', startTime: '16:00'),
        ],
      );
      expect(morning.schedule.count, 2);
      expect(morning.schedule.occupiedMinutes, 45);
      expect(morning.schedule.untimedCount, 1);
    });

    test('只有开始时间 + 预估越过 24:00：当日只计到 24:00', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(
            id: 'a',
            title: '夜谈',
            startTime: '22:00',
            estimatedMinutes: 240,
          ),
        ],
      );
      expect(morning.schedule.occupiedMinutes, 120);
    });

    test('重复事件跨午夜（22:00–01:00）当日只计到 24:00', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(
            id: 'n',
            title: '夜跑',
            startDate: '2026-12-01',
            repeat: 'daily',
            startTime: '22:00',
            endTime: '01:00',
          ),
        ],
      );
      expect(morning.schedule.count, 1);
      expect(morning.schedule.occupiedMinutes, 120);
    });

    test('时间非法的重复场次（end == start）只计件、不猜时长', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(
            id: 'bad',
            title: '零长',
            startDate: '2026-12-01',
            repeat: 'daily',
            startTime: '09:00',
            endTime: '09:00',
          ),
        ],
      );
      expect(morning.schedule.count, 1);
      expect(morning.schedule.occupiedMinutes, 0);
      expect(morning.schedule.untimedCount, 1);
    });

    // 评审 T4：脏存储能走到的四个防御分支（ScheduleEvent.toMap/fromMap
    // 不做归一）——钉住「只计件 + 进 untimedCount / 不归属今日、不猜时长」。

    test('脏开始时刻（25:99）：只计件、不猜时长、进 untimedCount', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(id: 'bad', title: '坏时刻', startTime: '25:99'),
        ],
      );
      expect(morning.schedule.count, 1);
      expect(morning.schedule.occupiedMinutes, 0);
      expect(morning.schedule.untimedCount, 1);
    });

    test('脏开始日（2026-02-30）：不算作今日发生（不猜日子）', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(
            id: 'bad',
            title: '坏日期',
            startDate: '2026-02-30',
            startTime: '09:00',
            endTime: '10:00',
          ),
        ],
      );
      expect(morning.schedule.count, 0);
      expect(morning.schedule.occupiedMinutes, 0);
      expect(morning.schedule.untimedCount, 0);
    });

    test('单场结束时刻 == 开始时刻：只计件、不猜时长', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(
            id: 'bad',
            title: '零长单场',
            startTime: '09:00',
            endTime: '09:00',
          ),
        ],
      );
      expect(morning.schedule.count, 1);
      expect(morning.schedule.occupiedMinutes, 0);
      expect(morning.schedule.untimedCount, 1);
    });

    test('结束日早于开始日：按开始日归属、只计件、不猜时长', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(
            id: 'bad',
            title: '倒挂日期',
            startDate: _today,
            startTime: '09:00',
            endDate: '2026-12-12',
            endTime: '10:00',
          ),
        ],
      );
      expect(morning.schedule.count, 1);
      expect(morning.schedule.occupiedMinutes, 0);
      expect(morning.schedule.untimedCount, 1);
    });
  });

  group('Y：今日到期 + 已逾期未完成', () {
    test('与简报待办块 todoDetail 同口径（真实 LocalBriefingBuilder 对照）', () async {
      final services = buildDefaultToolServices(clock: () => _now);
      await services.todo.add(
        const TodoRecord(id: 'T1', title: '今日到期', dueDate: _today),
      );
      await services.todo.add(
        const TodoRecord(id: 'T2', title: '已逾期', dueDate: '2026-12-12'),
      );
      await services.todo.add(
        TodoRecord(
          id: 'T3',
          title: '已完成的不算',
          dueDate: _today,
          completedAt: _now.millisecondsSinceEpoch,
        ),
      );
      await services.todo.add(
        const TodoRecord(id: 'T4', title: '没定日期的不算'),
      );
      await services.todo.add(
        const TodoRecord(id: 'T5', title: '明天到期不算', dueDate: '2026-12-14'),
      );
      final briefing = await LocalBriefingBuilder(
        services: services,
        frequency: _MemoryFrequency(),
        clock: () => _now,
      ).build();
      final item = briefing.items.firstWhere(
        (it) => it.title == BriefingCopy.todoTitle,
      );
      expect(item.state, BriefingBlockState.ok);
      expect(item.detail, '今日到期 1 项 · 已逾期 1 项');

      // 步骤 5 的接线形状：scope 'today' 与 'overdue' 两个列表的并集交给模块
      final dueToday = await services.todo.list(scope: 'today');
      final overdue = await services.todo.list(scope: 'overdue');
      final morning = _morning(
        tasks: <TodoTask>[
          for (final record in dueToday) _toTask(record),
          for (final record in overdue) _toTask(record),
        ],
      );
      expect(morning.todo.dueTodayCount, dueToday.length);
      expect(morning.todo.overdueCount, overdue.length);
      expect(morning.todo.dueCount, 2);
      expect(
        BriefingCopy.todoDetail(
          dueToday: morning.todo.dueTodayCount!,
          overdue: morning.todo.overdueCount!,
        ),
        item.detail,
      );
    });

    test('模块内再按 Y 的定义归属一次：已完成 / 无到期日 / 未来到期不计', () {
      final morning = _morning(
        tasks: <TodoTask>[
          _task(id: 'today', estimatedMinutes: 60),
          _task(id: 'overdue', dueISO: '2026-12-12', estimatedMinutes: 30),
          _task(
            id: 'done',
            done: true,
            doneAtMs: _ms(10, 0),
            estimatedMinutes: 120,
          ),
          _task(id: 'nodate', dueISO: '', estimatedMinutes: 120),
          _task(id: 'future', dueISO: '2026-12-14', estimatedMinutes: 120),
        ],
      );
      expect(morning.todo.dueTodayCount, 1);
      expect(morning.todo.overdueCount, 1);
      expect(morning.todo.dueCount, 2);
      expect(morning.todo.estimateMinutes, 90);
      expect(_ids(morning.todo.ranked), <String>['overdue', 'today']);
    });
  });

  group('Z：当日应打卡习惯数', () {
    test('Z = createdAtLocalDay ≤ 今日的习惯数（今日创建计入、明日创建不计）', () {
      final morning = _morning(
        habits: <HabitRecord>[
          _habit('h1', created: '2026-12-01'),
          _habit('h2', created: _today),
          _habit('h3', created: '2026-12-14'),
        ],
      );
      expect(morning.habitState, RitualDomainState.ok);
      expect(morning.habitCount, 2);
      // 习惯无固定时段：只计件，不扣减空闲
      expect(morning.freeMinutes, 840);
    });
  });

  group('N：空闲分钟数', () {
    test('N = 窗口 − 日程占用 − ΣestimatedMinutes', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(id: 'a', title: '上午', startTime: '09:00', endTime: '10:30'),
          _event(id: 'b', title: '下午', startTime: '14:00', endTime: '15:00'),
        ],
        tasks: <TodoTask>[_task(id: 't1', estimatedMinutes: 120)],
      );
      expect(morning.windowMinutes, 840);
      expect(morning.scheduleOccupiedMinutes, 150);
      expect(morning.todoEstimateMinutes, 120);
      expect(morning.rawFreeMinutes, 570);
      expect(morning.freeMinutes, 570);
      expect(ritualFormatHours(morning.freeMinutes), '9.5 小时');
      expect(morning.overloaded, isFalse);
    });

    test('Σ 对 Y 全体求和：Top3 外的待办也计入（主会话口径，用户未确认）', () {
      final morning = _morning(
        tasks: <TodoTask>[
          for (var i = 1; i <= 4; i++)
            _task(id: 't$i', createdAtMs: i, estimatedMinutes: 200),
        ],
      );
      expect(morning.todo.ranked, hasLength(4));
      expect(morning.todo.top3, hasLength(3));
      expect(morning.todoEstimateMinutes, 800);
      expect(morning.rawFreeMinutes, 40);
      expect(morning.unplannedDueCount, 1);
    });

    test('件数辅提示只数今日到期：纯逾期项不冒充「今日到期未排入」（C9）', () {
      final morning = _morning(
        tasks: <TodoTask>[
          for (var i = 1; i <= 4; i++)
            _task(id: 'o$i', dueISO: '2026-12-12', createdAtMs: i),
        ],
      );
      expect(morning.todo.dueTodayCount, 0);
      expect(morning.todo.overdueCount, 4);
      expect(morning.todo.top3, hasLength(3));
      expect(morning.unplannedDueCount, 0);
      expect(ritualUnplannedText(morning), isEmpty);
    });

    test('负数归 0 并标超量（超出分钟数如实给出）', () {
      final morning = _morning(
        tasks: <TodoTask>[
          _task(id: 'a', estimatedMinutes: 480),
          _task(id: 'b', createdAtMs: 1, estimatedMinutes: 420),
        ],
      );
      expect(morning.rawFreeMinutes, -60);
      expect(morning.freeMinutes, 0);
      expect(morning.overloaded, isTrue);
      expect(morning.overloadMinutes, 60);
    });

    test('恰好排满（占用 + 预估 = 窗口）不算超量', () {
      final morning = _morning(
        tasks: <TodoTask>[
          _task(id: 'a', estimatedMinutes: 480),
          _task(id: 'b', createdAtMs: 1, estimatedMinutes: 360),
        ],
      );
      expect(morning.rawFreeMinutes, 0);
      expect(morning.overloaded, isFalse);
      expect(morning.overloadMinutes, 0);
      expect(ritualOverloadText(morning), '');
      expect(morning.moveSuggestions, isEmpty);
    });

    test('无 estimatedMinutes 按 0 计、不写回字段（缺键与键值 null 两种形态）', () {
      final missing = _task(id: 'missing');
      final nullKey = <String, dynamic>{
        ..._task(id: 'nullKey'),
        'estimatedMinutes': null,
      };
      expect(missing.containsKey('estimatedMinutes'), isFalse);
      final snapshot = Map<String, dynamic>.from(missing);
      final morning = _morning(tasks: <TodoTask>[missing, nullKey]);
      expect(morning.todo.dueCount, 2);
      expect(morning.todoEstimateMinutes, 0);
      expect(morning.freeMinutes, 840);
      // 纯函数：入参不被改写，缺的键也不会被补上
      expect(missing, equals(snapshot));
      expect(missing.containsKey('estimatedMinutes'), isFalse);
      expect(nullKey['estimatedMinutes'], isNull);
      expect(
        <int?>[for (final pick in morning.todo.ranked) pick.estimatedMinutes],
        <int?>[null, null],
      );
    });

    test('越界 / 非 5 步进的预估按未填（0）计，不钳制', () {
      final morning = _morning(
        tasks: <TodoTask>[
          _task(id: 'a', estimatedMinutes: 600),
          _task(id: 'b', createdAtMs: 1, estimatedMinutes: 17),
        ],
      );
      expect(morning.todoEstimateMinutes, 0);
    });

    test('可用窗口必须是 0 ≤ start < end ≤ 1440（配置损坏在入口暴露）', () {
      expect(
        () => _morning(windowStart: 600, windowEnd: 600),
        throwsArgumentError,
      );
      expect(
        () => _morning(windowStart: 700, windowEnd: 600),
        throwsArgumentError,
      );
      expect(() => _morning(windowEnd: 1441), throwsArgumentError);
      expect(() => _morning(windowStart: -1), throwsArgumentError);
    });

    test('窗口可改：按新窗口重算', () {
      final morning = _morning(
        tasks: <TodoTask>[_task(id: 'a', estimatedMinutes: 480)],
        windowStart: 9 * 60,
        windowEnd: 17 * 60,
      );
      expect(morning.windowMinutes, 480);
      expect(morning.rawFreeMinutes, 0);
      expect(morning.overloaded, isFalse);
    });

    test('ritualFormatHours：保留 1 位小数、四舍五入、负数按 0', () {
      expect(ritualFormatHours(0), '0.0 小时');
      expect(ritualFormatHours(30), '0.5 小时');
      expect(ritualFormatHours(120), '2.0 小时');
      expect(ritualFormatHours(840), '14.0 小时');
      expect(ritualFormatHours(33), '0.6 小时');
      expect(ritualFormatHours(32), '0.5 小时');
      expect(ritualFormatHours(-60), '0.0 小时');
    });

    test('习惯不计入时长阈值：加多少习惯 N 与超量判定都不变', () {
      final tasks = <TodoTask>[
        _task(id: 'a', estimatedMinutes: 480),
        _task(id: 'b', createdAtMs: 1, estimatedMinutes: 300),
      ];
      final without = _morning(tasks: tasks);
      final withHabits = _morning(
        tasks: tasks,
        habits: <HabitRecord>[
          for (var i = 0; i < 20; i++) _habit('h$i'),
        ],
        checkins: <HabitCheckin>[_checkin('h0')],
      );
      expect(withHabits.habitCount, 20);
      expect(withHabits.rawFreeMinutes, without.rawFreeMinutes);
      expect(withHabits.overloaded, isFalse);
      expect(withHabits.freeMinutes, 60);
    });
  });

  group('Top3 推荐排序', () {
    test('四档排序：已逾期 > 今日到期带截止 > linkedTodoId 关联 > 创建早', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(
            id: 's',
            title: '日程',
            startTime: '09:00',
            endTime: '10:00',
            linkedTodoId: 'L',
          ),
        ],
        tasks: <TodoTask>[
          _task(id: 'R', createdAtMs: 1),
          _task(id: 'L', createdAtMs: 2),
          _task(id: 'D', createdAtMs: 3, dueTime: '18:00'),
          _task(id: 'O', createdAtMs: 4, dueISO: '2026-12-12'),
        ],
      );
      expect(_ids(morning.todo.top3), <String>['O', 'D', 'L']);
      expect(
        <int>[for (final pick in morning.todo.ranked) pick.tier],
        <int>[1, 2, 3, 4],
      );
      expect(morning.unplannedDueCount, 1);
    });

    test('今日到期里带截止时刻者优先于无截止', () {
      final morning = _morning(
        tasks: <TodoTask>[
          _task(id: 'R', createdAtMs: 1),
          _task(id: 'D', createdAtMs: 2, dueTime: '09:30'),
        ],
      );
      expect(_ids(morning.todo.ranked), <String>['D', 'R']);
    });

    test('无截止但被今日日程关联：排在带截止之后、其余之前', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(id: 's', title: '日程', startTime: '09:00', linkedTodoId: 'L'),
        ],
        tasks: <TodoTask>[
          _task(id: 'R', createdAtMs: 1),
          _task(id: 'L', createdAtMs: 2),
          _task(id: 'D', createdAtMs: 3, dueTime: '18:00'),
        ],
      );
      expect(_ids(morning.todo.ranked), <String>['D', 'L', 'R']);
    });

    test('档位互斥：逾期项即使带截止 / 被关联也按逾期档', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(id: 's', title: '日程', startTime: '09:00', linkedTodoId: 'OL'),
        ],
        tasks: <TodoTask>[
          _task(id: 'OL', dueISO: '2026-12-12', dueTime: '09:00'),
          _task(id: 'DL', dueTime: '10:00'),
        ],
      );
      expect(_ids(morning.todo.ranked), <String>['OL', 'DL']);
      expect(
        <int>[for (final pick in morning.todo.ranked) pick.tier],
        <int>[1, 2],
      );
    });

    test('关联只认今日发生的日程', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(
            id: 's',
            title: '明天',
            startDate: '2026-12-14',
            linkedTodoId: 'L',
          ),
        ],
        tasks: <TodoTask>[_task(id: 'L')],
      );
      expect(morning.todo.ranked.single.tier, 4);
    });

    test('同档按创建早者在前；Top3 只取前 3 条', () {
      final morning = _morning(
        tasks: <TodoTask>[
          for (var i = 1; i <= 4; i++) _task(id: 't$i', createdAtMs: i),
        ],
      );
      expect(_ids(morning.todo.ranked), <String>['t1', 't2', 't3', 't4']);
      expect(_ids(morning.todo.top3), <String>['t1', 't2', 't3']);
      expect(morning.unplannedDueCount, 1);
    });

    test('推荐条目透传 postponeCount 与截止时刻（本模块只读不改）', () {
      final morning = _morning(
        tasks: <TodoTask>[
          _task(id: 'a', dueTime: '18:00', postponeCount: 3),
          _task(id: 'b', createdAtMs: 1, postponeCount: -2),
        ],
      );
      final picks = morning.todo.ranked;
      expect(picks[0].dueTime, '18:00');
      expect(picks[0].postponeCount, 3);
      expect(picks[1].postponeCount, 0);
    });
  });

  group('超量与移走项', () {
    test('超量时移走 Top3 中位次最靠后者（推荐位次即优先级）', () {
      final morning = _morning(
        tasks: <TodoTask>[
          _task(id: 'A', dueTime: '18:00', estimatedMinutes: 300),
          _task(id: 'B', createdAtMs: 1, estimatedMinutes: 300),
          _task(
            id: 'C',
            createdAtMs: 2,
            dueTime: '18:00',
            estimatedMinutes: 300,
          ),
        ],
      );
      // Top3 = A（带截止）、C（带截止）、B（其余）；900 分钟 > 840 → 超量 60
      expect(_ids(morning.todo.top3), <String>['A', 'C', 'B']);
      expect(morning.overloaded, isTrue);
      expect(morning.overloadMinutes, 60);
      expect(_movedIds(morning), <String>['B']);
      expect(morning.moveSuggestions.single.remainingOverloadMinutes, 0);
    });

    test('同位次比 estimatedMinutes：更长先移', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(id: 's', title: '长会', startTime: '10:00', endTime: '20:00'),
        ],
        tasks: <TodoTask>[
          _task(id: 'A', createdAtMs: 1, estimatedMinutes: 120),
          _task(id: 'B', createdAtMs: 2, estimatedMinutes: 300),
        ],
      );
      // 同为其余档；Top3 创建序 A、B；840 − 600 − 420 = −180
      expect(_ids(morning.todo.top3), <String>['A', 'B']);
      expect(morning.overloadMinutes, 180);
      expect(_movedIds(morning), <String>['B']);
    });

    test('列 1–2 项：移走第 1 项后仍超量才列第 2 项，且不超过 2 项', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(id: 's', title: '长会', startTime: '10:00', endTime: '20:00'),
        ],
        tasks: <TodoTask>[
          _task(id: 'D', createdAtMs: 1, estimatedMinutes: 400),
          _task(id: 'C', createdAtMs: 2, estimatedMinutes: 60),
          _task(id: 'B', createdAtMs: 3, estimatedMinutes: 100),
          _task(id: 'A', createdAtMs: 4, estimatedMinutes: 120),
        ],
      );
      // Top3 = D、C、B（Σ 680 对全体求和，含 Top3 外的 A）；超量 440
      expect(_ids(morning.todo.top3), <String>['D', 'C', 'B']);
      expect(morning.overloadMinutes, 440);
      expect(_movedIds(morning), <String>['D', 'B']);
      expect(morning.moveSuggestions[0].remainingOverloadMinutes, 40);
      expect(morning.moveSuggestions[1].remainingOverloadMinutes, 0);
    });

    test('候选集 = 当日计划内 Top3：Top3 外的大项不进移走建议，只进件数辅提示', () {
      final morning = _morning(
        tasks: <TodoTask>[
          _task(id: 'P1', createdAtMs: 1, estimatedMinutes: 200),
          _task(id: 'P2', createdAtMs: 2, estimatedMinutes: 300),
          _task(id: 'P3', createdAtMs: 3, estimatedMinutes: 400),
          _task(id: 'P4', createdAtMs: 4, estimatedMinutes: 480),
          _task(id: 'P5', createdAtMs: 5, estimatedMinutes: 480),
        ],
      );
      expect(_ids(morning.todo.top3), <String>['P1', 'P2', 'P3']);
      expect(morning.overloaded, isTrue);
      expect(_movedIds(morning), <String>['P3', 'P2']);
      expect(
        morning.moveSuggestions.any((item) => item.todo.id == 'P5'),
        isFalse,
      );
      expect(morning.unplannedDueCount, 2);
      expect(ritualUnplannedText(morning), '另有 2 项今日到期未排入今日计划');
    });

    test('没有预估时长的条目移走不解决排不下 → 不列；只说排不下', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(id: 's', title: '长会', startTime: '10:00', endTime: '20:00'),
        ],
        tasks: <TodoTask>[
          _task(id: 'a', estimatedMinutes: 300),
          _task(id: 'b', createdAtMs: 1),
        ],
      );
      // 840 − 600 − 300 = −60 → 超量；无预估的 b 不进移走建议
      expect(morning.overloaded, isTrue);
      expect(_movedIds(morning), <String>['a']);
    });

    test('日程本身超量 + Top3 全无预估 → 不列移走项，只说「排不下」（T1）', () {
      final morning = _morning(
        // 窗口 08:00–18:00（600 分钟），日程 09:00–20:00 占 660 → 单独超 60。
        windowStart: 8 * 60,
        windowEnd: 18 * 60,
        events: <RitualScheduleEvent>[
          _event(id: 's', title: '长会', startTime: '09:00', endTime: '20:00'),
        ],
        tasks: <TodoTask>[
          _task(id: 'a', createdAtMs: 1),
          _task(id: 'b', createdAtMs: 2),
        ],
      );
      expect(morning.overloaded, isTrue);
      expect(morning.overloadMinutes, 60);
      expect(morning.todo.top3, hasLength(2));
      expect(
        morning.moveSuggestions,
        isEmpty,
        reason: '没有预估时长的条目移走不解决排不下 → 不列移走项',
      );
      final text = ritualOverloadText(morning);
      expect(text, contains('排不下'));
      expect(text, isNot(contains('建议把')), reason: '没有可移走项就不要给减不了负荷的建议');
    });

    test('未超量不列移走项', () {
      final morning = _morning(
        tasks: <TodoTask>[_task(id: 'a', estimatedMinutes: 120)],
      );
      expect(morning.overloaded, isFalse);
      expect(morning.moveSuggestions, isEmpty);
      expect(ritualOverloadText(morning), '');
      expect(ritualUnplannedText(morning), '');
    });

    test('仅日程超量（没有待办）：如实说排不下，无移走项', () {
      final morning = _morning(
        events: <RitualScheduleEvent>[
          _event(id: 's', title: '全天大会', startTime: '08:00', endTime: '23:00'),
        ],
      );
      expect(morning.schedule.occupiedMinutes, 900);
      expect(morning.overloaded, isTrue);
      expect(morning.overloadMinutes, 60);
      expect(morning.moveSuggestions, isEmpty);
      expect(
        ritualOverloadText(morning),
        '排不下：日程占用 15.0 小时 + 待办预估 0.0 小时，超出可用窗口 1.0 小时',
      );
    });

    test('超量文案只呈现事实：排不下 + 分项 + 移走项名；分项可展开', () {
      final morning = _morning(
        tasks: <TodoTask>[
          _task(id: 'A', dueTime: '18:00', estimatedMinutes: 300),
          _task(id: 'B', createdAtMs: 1, estimatedMinutes: 300),
          _task(
            id: 'C',
            createdAtMs: 2,
            dueTime: '18:00',
            estimatedMinutes: 300,
          ),
        ],
      );
      expect(
        ritualOverloadText(morning),
        '排不下：日程占用 0.0 小时 + 待办预估 15.0 小时，超出可用窗口 1.0 小时；'
        '建议把 待办B 移到明天',
      );
      expect(
        ritualFreeBreakdownLines(morning),
        <String>['日程占用 0.0 小时', '待办预估 15.0 小时'],
      );
      expect(ritualUnplannedText(morning), '');
      for (final word in _overloadJudgementWords) {
        expect(ritualOverloadText(morning), isNot(contains(word)));
      }
    });
  });

  group('晚间复盘', () {
    test('A = 当天完成待办数 + 当天已结束日程数；B = 未完成且到期日为今天', () {
      final evening = _evening(
        events: <RitualScheduleEvent>[
          _event(id: 'e1', title: '已结束', startTime: '09:00', endTime: '10:00'),
          _event(id: 'e2', title: '未结束', startTime: '21:30', endTime: '22:30'),
          _event(id: 'e3', title: '全天'),
          _event(id: 'e4', title: '定不了结束', startTime: '20:00'),
          _event(
            id: 'e5',
            title: '只有开始带预估',
            startTime: '19:00',
            estimatedMinutes: 30,
          ),
          _event(
            id: 'e6',
            title: '明天',
            startDate: '2026-12-14',
            startTime: '09:00',
            endTime: '10:00',
          ),
          _event(
            id: 'e7',
            title: '每日',
            startDate: '2026-12-01',
            repeat: 'daily',
            startTime: '20:00',
            endTime: '21:00',
          ),
        ],
        dueTasks: <TodoTask>[
          _task(id: 'D1'),
          _task(id: 'O1', dueISO: '2026-12-12'),
          _task(id: 'D2', done: true, doneAtMs: _ms(11, 0)),
        ],
        completedTasks: <TodoTask>[
          _task(id: 'T1', done: true, doneAtMs: _ms(10, 0)),
          _task(
            id: 'T2',
            dueISO: '2026-12-12',
            done: true,
            doneAtMs: _msOf(2026, 12, 12, 23, 0),
          ),
          _task(id: 'T3', done: true),
          _task(id: 'T4'),
        ],
      );
      // 已结束日程：e1、e5、e7（结束时刻已过）+ e3（全天在发生日计 1）= 4；
      // e2 未结束、e4 定不了结束时刻、e6 明天 → 不计
      expect(evening.schedulesEnded, 4);
      // 当天完成待办：只有 T1（T2 是昨天完成、T3 缺 doneAt 不猜、T4 未完成）
      expect(evening.todosCompletedToday, 1);
      expect(evening.completedCount, 5);
      // B：只有 D1（O1 是逾期、D2 已完成）
      expect(evening.dueTodayCount, 1);
      expect(_ids(evening.dueItems), <String>['D1']);
      expect(evening.dateKey, _today);
    });

    test('「当天完成待办数」吃真实仓储 scope:done 的数据也成立', () async {
      final services = buildDefaultToolServices(clock: () => _eveningNow);
      await services.todo.add(
        const TodoRecord(id: 'T1', title: '今天完成', dueDate: _today),
      );
      await services.todo.complete('T1');
      final done = await services.todo.list(scope: 'done');
      final evening = _evening(
        completedTasks: <TodoTask>[for (final record in done) _toTask(record)],
      );
      expect(done, hasLength(1));
      expect(evening.todosCompletedToday, 1);
    });

    test('晚间习惯打卡进度：应打卡数 = Z，已打卡按 dateKey 精确匹配', () {
      final evening = _evening(
        habits: <HabitRecord>[
          _habit('h1'),
          _habit('h2', created: _today),
          _habit('h3', created: '2026-12-14'),
          _habit('h4'),
        ],
        checkins: <HabitCheckin>[
          _checkin('h1'),
          _checkin('h2'),
          _checkin('h3'),
          _checkin('h4', day: '2026-12-12'),
        ],
      );
      // h1 今日已打、h2 今日创建且已打；h3 明日创建不算；h4 只是昨天打过
      expect(evening.habitCount, 3);
      expect(evening.habitsCheckedToday, 2);
    });

    test('三句话为中性事实行（体重 / 支出 / 习惯；每行 ≤200 字、无评价词）', () {
      final evening = _evening(
        habits: <HabitRecord>[_habit('h1'), _habit('h2'), _habit('h3')],
        checkins: <HabitCheckin>[_checkin('h1'), _checkin('h2')],
        weightTodayText: '65.2kg',
        expenseFen: 12345,
        expenseCount: 3,
      );
      expect(
        <RitualFactKind>[for (final line in evening.factLines) line.kind],
        <RitualFactKind>[
          RitualFactKind.weight,
          RitualFactKind.expense,
          RitualFactKind.habit,
        ],
      );
      expect(_factTexts(evening), <String>[
        '今日体重 65.2kg',
        '今日支出 123.45 元 · 3 笔',
        '今日习惯打卡 2 / 3',
      ]);
      for (final line in evening.factLines) {
        expect(line.state, RitualDomainState.ok);
        expect(line.text.length, lessThanOrEqualTo(200));
        for (final word in _factJudgementWords) {
          expect(line.text, isNot(contains(word)));
        }
      }
    });

    test('当天没有记录 → 如实说还没有记录（不是 0）', () {
      final evening = _evening();
      expect(_factTexts(evening), <String>[
        '今天还没有体重记录',
        '今天还没有支出记录',
        '今天没有要打卡的习惯',
      ]);
    });

    test('金额格式：分 → 元两位小数', () {
      final evening = _evening(expenseFen: 5, expenseCount: 1);
      expect(evening.factLines[1].text, '今日支出 0.05 元 · 1 笔');
    });

    test('域读失败 → 对应计数为 null、对应行如实标「读取失败」，其余照常', () {
      final evening = _evening(
        events: <RitualScheduleEvent>[
          _event(id: 'e1', title: '已结束', startTime: '09:00', endTime: '10:00'),
        ],
        dueTasks: <TodoTask>[_task(id: 'D1')],
        completedTasks: <TodoTask>[
          _task(id: 'T1', done: true, doneAtMs: _ms(10, 0)),
        ],
        habitFailed: true,
        expenseFailed: true,
        weightTodayText: '65.2kg',
      );
      expect(evening.habitCount, isNull);
      expect(evening.habitsCheckedToday, isNull);
      expect(evening.factLines[0].text, '今日体重 65.2kg');
      expect(evening.factLines[1].state, RitualDomainState.failed);
      expect(evening.factLines[1].text, '支出：读取失败');
      expect(evening.factLines[2].text, '习惯：读取失败');
      // 其余域照常
      expect(evening.schedulesEnded, 1);
      expect(evening.todosCompletedToday, 1);
      expect(evening.completedCount, 2);
      expect(evening.dueTodayCount, 1);
    });

    test('体重域读失败 → 体重行如实标「读取失败」（不写成没有记录）', () {
      final evening = _evening(weightFailed: true);
      expect(evening.factLines[0].state, RitualDomainState.failed);
      expect(evening.factLines[0].text, '体重：读取失败');
    });

    test('待办域读失败 → A 与 B 为 null（不伪装 0）', () {
      final evening = _evening(
        events: <RitualScheduleEvent>[
          _event(id: 'e1', title: '已结束', startTime: '09:00', endTime: '10:00'),
        ],
        dueFailed: true,
        completedFailed: true,
      );
      expect(evening.todosCompletedToday, isNull);
      expect(evening.completedCount, isNull);
      expect(evening.dueTodayCount, isNull);
      expect(evening.dueItems, isEmpty);
      expect(evening.schedulesEnded, 1);
    });

    test('日程域读失败 → 已结束日程数与 A 为 null，其余照常', () {
      final evening = _evening(
        dueTasks: <TodoTask>[_task(id: 'D1')],
        completedTasks: <TodoTask>[
          _task(id: 'T1', done: true, doneAtMs: _ms(10, 0)),
        ],
        scheduleFailed: true,
      );
      expect(evening.schedulesEnded, isNull);
      expect(evening.completedCount, isNull);
      expect(evening.todosCompletedToday, 1);
      expect(evening.dueTodayCount, 1);
    });
  });

  group('读失败（晨间）', () {
    test('读失败标记与简报 BriefingCopy.readFailed 同文', () {
      expect(kRitualReadFailedText, '读取失败');
      expect(kRitualReadFailedText, BriefingCopy.readFailed);
      expect(kRitualEstimateOnlyText, '按可读数据估算');
      expect(kRitualOverloadText, '排不下');
    });

    test('读失败 ≠ 空库：空库计数为 0（不是 null）、不标估算', () {
      final morning = _morning();
      expect(morning.schedule.count, 0);
      expect(morning.schedule.occupiedMinutes, 0);
      expect(morning.todo.dueCount, 0);
      expect(morning.habitCount, 0);
      expect(morning.estimateOnly, isFalse);
      expect(morning.freeMinutes, 840);
    });

    test('日程域读失败：X 与占用为 null、N 标按可读数据估算、其余域照常', () {
      final morning = _morning(
        scheduleFailed: true,
        tasks: <TodoTask>[
          _task(id: 'a', estimatedMinutes: 480),
          _task(id: 'b', createdAtMs: 1, estimatedMinutes: 420),
        ],
        habits: <HabitRecord>[_habit('h1')],
      );
      expect(morning.schedule.state, RitualDomainState.failed);
      expect(morning.schedule.failed, isTrue);
      expect(morning.schedule.count, isNull);
      expect(morning.scheduleOccupiedMinutes, isNull);
      expect(morning.schedule.items, isEmpty);
      // 其余域照常
      expect(morning.todo.dueCount, 2);
      expect(morning.todoEstimateMinutes, 900);
      expect(morning.habitCount, 1);
      expect(morning.habitState, RitualDomainState.ok);
      // N 按可读数据估算：缺失域按 0 参与，但如实标注
      expect(morning.estimateOnly, isTrue);
      expect(morning.rawFreeMinutes, -60);
      expect(morning.freeMinutes, 0);
      expect(morning.overloaded, isTrue);
      expect(
        ritualFreeBreakdownLines(morning),
        <String>['日程占用 读取失败', '待办预估 15.0 小时'],
      );
      expect(
        ritualOverloadText(morning),
        '排不下：日程占用 读取失败 + 待办预估 15.0 小时，超出可用窗口 1.0 小时；'
        '建议把 待办a 移到明天；按可读数据估算',
      );
    });

    test('待办域读失败：Y 与预估为 null、Top3 空、件数辅提示不猜', () {
      final morning = _morning(
        todoFailed: true,
        events: <RitualScheduleEvent>[_event(id: 'a', title: '全天')],
        habits: <HabitRecord>[_habit('h1')],
      );
      expect(morning.todo.state, RitualDomainState.failed);
      expect(morning.todo.dueTodayCount, isNull);
      expect(morning.todo.overdueCount, isNull);
      expect(morning.todo.dueCount, isNull);
      expect(morning.todoEstimateMinutes, isNull);
      expect(morning.todo.top3, isEmpty);
      expect(morning.moveSuggestions, isEmpty);
      // 其余域照常
      expect(morning.schedule.count, 1);
      expect(morning.habitCount, 1);
      expect(morning.estimateOnly, isTrue);
      expect(morning.freeMinutes, 840);
      expect(ritualUnplannedText(morning), '');
      expect(
        ritualFreeBreakdownLines(morning),
        <String>['日程占用 0.0 小时', '待办预估 读取失败'],
      );
    });

    test('习惯域读失败：Z 为 null；习惯不进时长阈值，N 不受影响', () {
      final morning = _morning(habitFailed: true);
      expect(morning.habitState, RitualDomainState.failed);
      expect(morning.habitFailed, isTrue);
      expect(morning.habitCount, isNull);
      expect(morning.estimateOnly, isTrue);
      expect(morning.freeMinutes, 840);
      expect(morning.overloaded, isFalse);
    });
  });

  group('纯 Dart 守卫', () {
    test('被测模块只 import core_logic 内部模块（零 Flutter / storage / agent）', () {
      final root = _findPackageRoot();
      final source = File(
        '${root.path}/lib/core_logic/ritual/daily_ritual_logic.dart',
      ).readAsStringSync();
      final directives = source
          .split('\n')
          .map((line) => line.trimRight())
          .where((line) => line.startsWith('import '))
          .toList();
      expect(directives, hasLength(3));
      expect(directives[0], "import '../calendar.dart';");
      expect(directives[1], contains('../habit/habit.dart'));
      expect(directives[2], contains('../todo/todo.dart'));
      final calendar = File(
        '${root.path}/lib/core_logic/calendar.dart',
      ).readAsStringSync();
      final dependency = RegExp(r'^\s*(import|export|part)\s', multiLine: true);
      expect(dependency.hasMatch(calendar), isFalse);
      for (final line in directives) {
        expect(line, startsWith('import '));
        expect(line, isNot(contains('package:')));
        expect(line, isNot(contains('/storage/')));
        expect(line, isNot(contains('/agent/')));
        expect(line, isNot(contains('/notify/')));
        expect(line, isNot(contains('/memory/')));
        expect(line, isNot(contains('dart:')));
      }
    });

    test('模块不自取时钟（「今天」必须注入）', () {
      final root = _findPackageRoot();
      final source = File(
        '${root.path}/lib/core_logic/ritual/daily_ritual_logic.dart',
      ).readAsStringSync();
      expect(source, isNot(contains('DateTime.now(')));
    });
  });
}
