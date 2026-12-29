import 'package:cc_helper_app/agent/json_utils.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/alarm_tools.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:flutter/services.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/storage/envelope.dart' show ScheduleEvent;
import 'package:cc_helper_app/agent/tool_policy.dart';
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('parseAlarmLaunchArgs（Dart 侧第一道校验）', () {
    test('hour 越界 / 非数字 → 拒绝并给可读原因', () {
      for (final bad in <Object>[24, 25, -1, 'abc', 1.5]) {
        final parsed = parseAlarmLaunchArgs(bad, null, null, null);
        expect(parsed.isOk, isFalse, reason: 'hour=$bad 应拒绝');
        expect(parsed.error, '闹钟的小时要在 0 到 23 之间。');
      }
    });

    test('hour 边界 0 与 23 → 放行', () {
      expect(parseAlarmLaunchArgs(0, null, null, null).isOk, isTrue);
      expect(parseAlarmLaunchArgs(23, null, null, null).isOk, isTrue);
    });

    test('hour 宽松取整：double 7.0 / 数字串「7」→ 7（模型常把整数发成小数）', () {
      expect(parseAlarmLaunchArgs(7.0, null, null, null).hour, 7);
      expect(parseAlarmLaunchArgs('7', null, null, null).hour, 7);
    });

    test('minute 越界 / 非数字 → 拒绝', () {
      for (final bad in <Object>[60, -1, 'x']) {
        final parsed = parseAlarmLaunchArgs(7, bad, null, null);
        expect(parsed.isOk, isFalse, reason: 'minute=$bad 应拒绝');
        expect(parsed.error, '闹钟的分钟要在 0 到 59 之间。');
      }
    });

    test('minute 边界 0 与 59（配 hour）→ 放行', () {
      expect(parseAlarmLaunchArgs(7, 0, null, null).isOk, isTrue);
      expect(parseAlarmLaunchArgs(7, 59, null, null).isOk, isTrue);
    });

    test('只给 minute 不给 hour → 拒绝（不瞎预填）', () {
      final parsed = parseAlarmLaunchArgs(null, 30, null, null);
      expect(parsed.isOk, isFalse);
      expect(parsed.error, '说了分钟就要连小时一起说，比如「7:30」。');
    });

    test('只给 hour → 放行（分钟默认为零）', () {
      final parsed = parseAlarmLaunchArgs(7, null, null, null);
      expect(parsed.isOk, isTrue);
      expect(parsed.hour, 7);
      expect(parsed.minute, isNull);
    });

    test('label：字符串收、去首尾空白、空串视同没给、超长拒绝、非文字拒绝', () {
      expect(parseAlarmLaunchArgs(7, null, '  起床  ', null).label, '起床');
      expect(parseAlarmLaunchArgs(7, null, '   ', null).label, isNull);
      expect(
        parseAlarmLaunchArgs(7, null, '字' * 51, null).isOk,
        isFalse,
        reason: '超 50 字应拒绝',
      );
      expect(parseAlarmLaunchArgs(7, null, '字' * 50, null).isOk, isTrue);
      expect(parseAlarmLaunchArgs(7, null, <Object>['x'], null).isOk, isFalse);
    });

    test('days：非列表 / 越界项拒绝；1-7 放行', () {
      expect(parseAlarmLaunchArgs(7, null, null, '周一').isOk, isFalse);
      expect(parseAlarmLaunchArgs(7, null, null, <Object>[0]).isOk, isFalse);
      expect(parseAlarmLaunchArgs(7, null, null, <Object>[8]).isOk, isFalse);
      expect(
        parseAlarmLaunchArgs(7, null, null, <Object>[1, 3, 'x']).isOk,
        isFalse,
        reason: '混入非数字项应整组拒绝，不静默丢',
      );
      expect(parseAlarmLaunchArgs(7, null, null, <Object>[1, 7]).isOk, isTrue);
    });

    test('days 去重升序；空列表 = 一次性（days 为 null）', () {
      final parsed = parseAlarmLaunchArgs(7, null, null, <Object>[6, 2, 6, 3]);
      expect(parsed.days, <int>[2, 3, 6]);
      expect(parseAlarmLaunchArgs(7, null, null, <Object>[]).days, isNull);
      expect(parseAlarmLaunchArgs(7, null, null, null).days, isNull);
    });

    test('全空参数 = 等待追问时刻（全字段可空，合法）', () {
      final parsed = parseAlarmLaunchArgs(null, null, null, null);
      expect(parsed.isOk, isTrue);
      expect(parsed.hour, isNull);
      expect(parsed.minute, isNull);
      expect(parsed.label, isNull);
      expect(parsed.days, isNull);
    });

    test('时刻显示：HH:mm 两位补零；缺 hour = 没预填时刻', () {
      expect(alarmTimeLabel(7, 30), '07:30');
      expect(alarmTimeLabel(7, null), '07:00');
      expect(alarmTimeLabel(23, 5), '23:05');
      expect(alarmTimeLabel(null, 30), isNull);
    });
  });

  group('schema 门（执行器公共层的第一道）', () {
    final schema = const AlarmSetTool().jsonSchema;

    test('hour 非整数 / 越界 → 校验失败', () {
      expect(
        validateAgainstSchema(schema, <String, Object>{'hour': '7'}).isValid,
        isFalse,
        reason: '字符串不是 integer（schema 比 parse 更严）',
      );
      expect(
        validateAgainstSchema(schema, <String, Object>{'hour': 25}).isValid,
        isFalse,
      );
      expect(
        validateAgainstSchema(schema, <String, Object>{'hour': -1}).isValid,
        isFalse,
      );
    });

    test('minute 越界 → 校验失败；范围内放行', () {
      expect(
        validateAgainstSchema(schema, <String, Object>{
          'hour': 7,
          'minute': 60,
        }).isValid,
        isFalse,
      );
      expect(
        validateAgainstSchema(schema, <String, Object>{
          'hour': 7,
          'minute': 59,
        }).isValid,
        isTrue,
      );
    });

    test('days 项越界 / 非整数 → 校验失败；1-7 整数放行', () {
      expect(
        validateAgainstSchema(schema, <String, Object>{
          'hour': 7,
          'days': <Object>[8],
        }).isValid,
        isFalse,
      );
      expect(
        validateAgainstSchema(schema, <String, Object>{
          'hour': 7,
          'days': <Object>['1'],
        }).isValid,
        isFalse,
      );
      expect(
        validateAgainstSchema(schema, <String, Object>{
          'hour': 7,
          'days': <Object>[1, 7],
        }).isValid,
        isTrue,
      );
    });

    test('全部参数可省（无 required）——由工具追问时刻', () {
      expect(validateAgainstSchema(schema, <String, Object>{}).isValid, isTrue);
    });
  });

  group('alarm.set 保存到日程', () {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final spec = buildDefaultToolRegistry().byId('alarm.set')!;
    late ToolContext ctx;
    final calls = <String>[];
    var allowed = true;
    setUp(() {
      ctx = ToolContext(
        services: buildDefaultToolServices(),
        now: DateTime(2026, 12, 31, 9),
      );
      calls.clear();
      allowed = true;
      messenger.setMockMethodCallHandler(kTodoAlarmChannel, (call) async {
        calls.add(call.method);
        return allowed;
      });
      messenger.setMockMethodCallHandler(
        const MethodChannel('cc_helper/alarm_clock'),
        (call) async {
          calls.add('external');
          return false;
        },
      );
    });
    tearDown(() {
      messenger.setMockMethodCallHandler(kTodoAlarmChannel, null);
      messenger.setMockMethodCallHandler(
        const MethodChannel('cc_helper/alarm_clock'),
        null,
      );
    });
    Future<List<ScheduleEvent>> events() async =>
        (await ctx.services!.scheduleCommands!.store.loadState()).events;
    test('下一次七点跨年，带有应用内闹钟和可编辑的日程', () async {
      expect(spec.isWrite, isTrue);
      expect(ToolPolicy.risk(spec, {}), ToolRisk.write);
      final result = await spec.execute({'hour': 7, 'label': '起床'}, ctx);
      expect(result.status, ToolStatus.ok);
      expect(result.card.summary, contains('CC Helper 闹钟'));
      final event = (await events()).single;
      expect(event.id, result.data!['id']);
      expect(event.startDate, '2027-01-01');
      expect(event.startTime, '07:00');
      expect(event.reminder!['channel'], 'alarm');
      expect(event.reminder!['mode'], 'atDeadline');
      expect(event.repeat, isNull);
      expect(calls, ['canScheduleExactAlarms', 'canShowRing']);
    });
    test('未说时刻、过期或日期不明时不写入', () async {
      for (final args in <Map<String, Object>>[
        {},
        {'hour': 8, 'date': '今天'},
        {'hour': 15, 'date': '下个月底'},
      ]) {
        expect((await spec.execute(args, ctx)).status, ToolStatus.needsInput);
      }
      expect((await spec.execute({'hour': 25}, ctx)).status, ToolStatus.failed);
      expect(calls, isEmpty);
      expect(await events(), isEmpty);
    });
    test('单次指定日期和分钟，不提前到今天', () async {
      expect(
        (await spec.execute({
          'hour': 18,
          'minute': 25,
          'date': '后天',
        }, ctx)).status,
        ToolStatus.ok,
      );
      final event = (await events()).single;
      expect(event.startTime, '18:25');
      expect(event.startDate, '2027-01-02');
    });
    test('全部七天只存一个每日闹钟', () async {
      await spec.execute({
        'hour': 10,
        'days': [1, 2, 3, 4, 5, 6, 7],
      }, ctx);
      final event = (await events()).single;
      expect(event.repeat, 'daily');
      expect(event.startDate, '2026-12-31');
    });
    test('周四已过则排下周四，周日换算正确，重复日去重', () async {
      await spec.execute({
        'hour': 9,
        'days': [1, 5, 1],
      }, ctx);
      final saved = await events();
      expect(saved.map((e) => e.startDate), ['2027-01-03', '2027-01-07']);
      expect(saved.map((e) => e.repeat), everyElement('weekly'));
    });
    test('无权限时给出原因且整组不写入', () async {
      allowed = false;
      final result = await spec.execute({
        'hour': 7,
        'days': [1, 7],
      }, ctx);
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('闹钟和提醒权限'));
      expect(await events(), isEmpty);
    });
  });
}
