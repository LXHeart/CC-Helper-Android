// ============================================================================
// test/agent/alarm_tools_test.dart —— 系统闹钟拉起工具（批 11 S11-4 · AD-036）
// ----------------------------------------------------------------------------
// 依据：DISPATCH.md S11-4（测试：工具参数校验单测 —— 非法时刻拒绝 / days 格式
//       校验；通道层 mock 验证 intent 参数拼装）
//
// 【覆盖】
//   · `parseAlarmLaunchArgs`：hour 0-23 / minute 0-59 边界与非法拒绝；
//     「只给 minute 不给 hour」拒绝；label 类型 / 空串 / 超长；days 类型 /
//     越界 / 去重升序 / 空表 = 一次性；全空参数 = 只拉起界面不预填；
//   · schema 门：类型 / 范围在执行器公共层就该挡下（integer 0-23 / 0-59 /
//     days 1-7 整数数组）；
//   · 通道拼装（mock `cc_helper/alarm_clock`）：方法名 `set`、入参键按「给了才带」
//     拼（空 days 不带 = EXTRA_DAYS 缺省一次性）、通道 false / 平台异常 /
//     通道未实现 → 一律如实 false（不谎报已打开）；
//   · `alarm.set` execute：成功卡如实（「已为你打开系统闹钟，确认保存后生效」，
//     不说「已设好」）；拉不起 → 失败卡无成功文案；参数非法 → 失败卡带原因。
//
// ⚠️ Kotlin 侧（MainActivity.handleSetAlarm 的兜底校验与 intent 组装）无本地
//    编译 / 测试源集，正确性由代码审读 + 真机回归承接（门禁注意点，见交接报告）。
// ============================================================================

import 'package:cc_helper_app/agent/json_utils.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/alarm_tools.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(kAlarmClockChannel),
          null,
        );
  });

  /// 装一个假平台 handler（记录收到的通道调用）。
  void installHandler(Future<Object?> Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(kAlarmClockChannel), (
          MethodCall call,
        ) async {
          return handler(call);
        });
  }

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

    test('只给 hour → 放行（AlarmClock 契约 EXTRA_MINUTES 缺省 = 0）', () {
      final parsed = parseAlarmLaunchArgs(7, null, null, null);
      expect(parsed.isOk, isTrue);
      expect(parsed.hour, 7);
      expect(parsed.minute, isNull);
    });

    test('label：字符串收、去首尾空白、空串视同没给、超长拒绝、非文字拒绝', () {
      expect(parseAlarmLaunchArgs(7, null, '  起床  ', null).label, '起床');
      expect(parseAlarmLaunchArgs(7, null, '   ', null).label, isNull);
      expect(
        parseAlarmLaunchArgs(7, null, '字' * 101, null).isOk,
        isFalse,
        reason: '超 100 字应拒绝',
      );
      expect(parseAlarmLaunchArgs(7, null, '字' * 100, null).isOk, isTrue);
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

    test('全空参数 = 只拉起界面不预填（全字段可空，合法）', () {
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

    test('全部参数可省（无 required）——只拉起界面是合法调用', () {
      expect(validateAgainstSchema(schema, <String, Object>{}).isValid, isTrue);
    });
  });

  group('launchSystemAlarmClock（通道拼装与如实降级）', () {
    test('通道名 / 方法名与 Kotlin 侧同名（cc_helper/alarm_clock · set）', () async {
      final calls = <MethodCall>[];
      installHandler((MethodCall call) async {
        calls.add(call);
        return true;
      });
      await launchSystemAlarmClock(hour: 7);
      expect(calls, hasLength(1));
      expect(calls.single.method, kAlarmSetMethod);
      expect(kAlarmClockChannel, 'cc_helper/alarm_clock');
      expect(kAlarmSetMethod, 'set');
    });

    test('拼装：给了的字段才进参表（hour/minute/label/days）', () async {
      final calls = <MethodCall>[];
      installHandler((MethodCall call) async {
        calls.add(call);
        return true;
      });
      final ok = await launchSystemAlarmClock(
        hour: 7,
        minute: 30,
        label: '起床',
        days: <int>[2],
      );
      expect(ok, isTrue);
      expect(calls.single.arguments, <String, Object?>{
        'hour': 7,
        'minute': 30,
        'label': '起床',
        'days': <int>[2],
      });
    });

    test('没给的字段不进参表（空 days 不带 = EXTRA_DAYS 缺省一次性闹钟）', () async {
      final calls = <MethodCall>[];
      installHandler((MethodCall call) async {
        calls.add(call);
        return true;
      });
      await launchSystemAlarmClock(hour: 7, days: const <int>[]);
      expect(calls.single.arguments, <String, Object?>{'hour': 7});
    });

    test('平台返回 false → 如实 false', () async {
      installHandler((MethodCall call) async => false);
      expect(await launchSystemAlarmClock(hour: 7), isFalse);
    });

    test('平台抛异常 → 如实 false（不崩、不谎报）', () async {
      installHandler((MethodCall call) async {
        throw PlatformException(code: 'boom');
      });
      expect(await launchSystemAlarmClock(hour: 7), isFalse);
    });

    test('通道未实现（Kotlin 侧缺失 / 非 Android）→ 如实 false', () async {
      // 不装 handler → MissingPluginException → 上层如实降级。
      expect(await launchSystemAlarmClock(hour: 7), isFalse);
    });
  });

  group('alarm.set 工具（execute + 结果卡口径）', () {
    test('成功：拉起即报「已打开 + 待确认保存」，卡带预填字段', () async {
      final calls = <MethodCall>[];
      installHandler((MethodCall call) async {
        calls.add(call);
        return true;
      });
      final result = await const AlarmSetTool().execute(<String, Object>{
        'hour': 7,
        'minute': 30,
        'label': '起床',
        'days': <Object>[2],
      }, const ToolContext());
      expect(result.status, ToolStatus.ok);
      expect(calls.single.arguments, <String, Object?>{
        'hour': 7,
        'minute': 30,
        'label': '起床',
        'days': <int>[2],
      });
      final card = result.card;
      expect(card.summary, '已为你打开系统闹钟，确认保存后生效');
      expect(card.status, ToolStatus.ok);
      // 字段如实回显预填。
      expect(card.fields.first.label, '时刻');
      expect(card.fields.first.value, '07:30');
    });

    test('days 重复日在卡上按中文重复日回显（1=周日 … 7=周六）', () async {
      installHandler((MethodCall call) async => true);
      final result = await const AlarmSetTool().execute(<String, Object>{
        'hour': 22,
        'minute': 0,
        'days': <Object>[6, 2, 6],
      }, const ToolContext());
      expect(result.status, ToolStatus.ok);
      final repeat = result.card.fields
          .firstWhere((CardField f) => f.label == '重复')
          .value;
      expect(repeat, '周一、周五');
      final label = result.card.fields
          .map((CardField f) => f.label)
          .contains('标签');
      expect(label, isFalse, reason: '没给标签就不出标签行');
    });

    test('拉不起（平台 false）→ 失败卡，无任何成功文案', () async {
      installHandler((MethodCall call) async => false);
      final result = await const AlarmSetTool().execute(<String, Object>{
        'hour': 7,
        'minute': 30,
      }, const ToolContext());
      expect(result.status, ToolStatus.failed);
      expect(result.card.summary, '这个闹钟没设上');
      expect(result.card.failureReason, '没能打开系统时钟应用，请手动到系统时钟里设置。');
      expect(result.card.summary, isNot(contains('已为你打开')));
    });

    test('参数非法（hour 25）→ 失败卡带原因，不发起通道调用', () async {
      final calls = <MethodCall>[];
      installHandler((MethodCall call) async {
        calls.add(call);
        return true;
      });
      final result = await const AlarmSetTool().execute(<String, Object>{
        'hour': 25,
      }, const ToolContext());
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, '闹钟的小时要在 0 到 23 之间。');
      expect(calls, isEmpty, reason: '校验拒绝就不该发起跳转');
    });

    test('alarm.set 已注册且默认全量回填（结果卡无敏感数据）', () {
      final spec = buildDefaultToolRegistry().byId('alarm.set');
      expect(spec, isNotNull, reason: '应在默认注册表内（tool_registry_impl）');
      expect(spec!.isWrite, isFalse, reason: '不落库：保存由用户在系统 UI 完成');
      expect(spec.needsConfirm, isFalse, reason: '拉起界面可取消，非不可逆');
      expect(spec.outboundPolicy, kOutboundPolicyFull);
    });
  });
}
