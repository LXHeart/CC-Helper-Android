// ============================================================================
// agent/tools/alarm_tools.dart —— 系统闹钟拉起工具族（批 11 S11-4 · AD-036）
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-28-batch11/DISPATCH.md S11-4
//       + docs/android/history/decisions.md AD-036（不做应用内闹钟；经标准
//         `AlarmClock.ACTION_SET_ALARM` 拉起系统时钟「新建闹钟」界面并预填，
//         **用户在系统 UI 确认保存才生效**；SKIP_UI 静默建不用）
//
// 【口径要点】
//   · 本工具**不落库、不建本地提醒**：只是发起跳转 + 预填，保存与否由用户在
//     系统时钟界面决定 → `isWrite = false`、`needsConfirm = false`；
//   · 参数**全部可选**：不带任何参数 = 只打开时钟的新建闹钟界面（不预填）；
//   · 时刻 24 小时制：hour 0-23 / minute 0-59（Dart 先校验拒绝，Kotlin 兜底再
//     校验一道 —— 两道同一套边界，见 `MainActivity.handleSetAlarm`）；
//   · 重复日 = 1-7 的数字（**Calendar 常量口径：1=周日 … 7=周六**，与
//     AlarmClock.EXTRA_DAYS 契约一致）；缺省 / 空表 = 一次性闹钟；
//   · 结果卡**如实**：「已为你打开系统闹钟，确认保存后生效」——不把「已发起」
//     说成「已设好」（失败态无成功文案，OV-2）；
//   · 规则模式（无 key）**不走本工具**：本地规则引擎只有三个写入口
//     （expiry.add / ledger.add / weight.add），闹钟语义只在 LLM 路径可达。
// ============================================================================

import 'package:flutter/services.dart';

import '../card_helpers.dart';
import '../json_utils.dart';
import '../tool_registry.dart';

/// 系统闹钟拉起的平台通道名（与 Kotlin 侧 `MainActivity.CHANNEL_ALARM_CLOCK`
/// 同名；批 11 S11-4）。
const String kAlarmClockChannel = 'cc_helper/alarm_clock';

/// 系统闹钟拉起的方法名（与 Kotlin 侧 `MainActivity.METHOD_SET_ALARM` 同名）。
const String kAlarmSetMethod = 'set';

/// 时刻小时的上界（24 小时制）。
const int kAlarmMaxHour = 23;

/// 重复日的合法下界（Calendar 常量：1=周日 … 7=周六）。
const int kAlarmDayMin = 1;

/// 重复日的合法上界（Calendar 常量：1=周日 … 7=周六）。
const int kAlarmDayMax = 7;

/// 闹钟标签长度上限（与 todo 标题同量级的克制上限；超长拒绝，不静默截断）。
const int kAlarmLabelMaxLength = 100;

/// 重复日 → 中文名（`1=周日 … 7=周六`；表外值原样带回）。
String alarmDayLabel(int day) => switch (day) {
  1 => '周日',
  2 => '周一',
  3 => '周二',
  4 => '周三',
  5 => '周四',
  6 => '周五',
  7 => '周六',
  _ => '$day',
};

/// 一组闹钟参数的共用解析结果（工具路径与详情页路径**同一处判定**）。
class AlarmLaunchParse {
  /// 构造成功结果。
  const AlarmLaunchParse.ok({this.hour, this.minute, this.label, this.days})
    : error = null;

  /// 构造失败结果（[error] = 用户/模型可读的拒绝原因）。
  const AlarmLaunchParse.fail(this.error)
    : hour = null,
      minute = null,
      label = null,
      days = null;

  /// 小时（0-23；null = 不预填时刻）。
  final int? hour;

  /// 分钟（0-59；null = 不预填分钟）。
  final int? minute;

  /// 标签（非空已去首尾空白；null = 不预填标签）。
  final String? label;

  /// 重复日（1-7，去重升序；null = 一次性闹钟，不传 EXTRA_DAYS）。
  final List<int>? days;

  /// 拒绝原因（null = 解析成功）。
  final String? error;

  /// 是否解析成功。
  bool get isOk => error == null;
}

/// 解析并校验闹钟参数（**拒绝并说明原因，不猜、不静默改写**）。
///
/// 【规则】
///   · hour / minute：给了就必须是 0-23 / 0-59 的整数（宽松取整：
///     数字或数字字符串都收，`7.0` 视为 7 —— 模型常把整数发成小数）；
///   · 只给 minute 不给 hour → 拒绝（系统时钟 EXTRA_MINUTES 无 HOUR 时语义
///     不定，宁可如实追问也不瞎预填）；只给 hour → 合法（分钟按 0 预填，
///     AlarmClock 契约里 EXTRA_MINUTES 缺省 = 0）；
///   · label：字符串（去首尾空白），空串视同没给；超 [kAlarmLabelMaxLength] 拒绝；
///   · days：数字列表，每项 1-7；空列表视同没给（一次性闹钟）；重复项去重
///     （预填语义下「说了两遍周日」不是错误），乱序升序排。
AlarmLaunchParse parseAlarmLaunchArgs(
  Object? hourRaw,
  Object? minuteRaw,
  Object? labelRaw,
  Object? daysRaw,
) {
  // ── hour / minute ────────────────────────────────────────────────────
  int? hour;
  if (hourRaw != null) {
    hour = _integralOf(hourRaw);
    if (hour == null || hour < 0 || hour > kAlarmMaxHour) {
      return const AlarmLaunchParse.fail('闹钟的小时要在 0 到 23 之间。');
    }
  }
  int? minute;
  if (minuteRaw != null) {
    minute = _integralOf(minuteRaw);
    if (minute == null || minute < 0 || minute > 59) {
      return const AlarmLaunchParse.fail('闹钟的分钟要在 0 到 59 之间。');
    }
    if (hour == null) {
      return const AlarmLaunchParse.fail('说了分钟就要连小时一起说，比如「7:30」。');
    }
  }

  // ── label ────────────────────────────────────────────────────────────
  String? label;
  if (labelRaw != null) {
    final text = asString(labelRaw);
    if (text == null) {
      return const AlarmLaunchParse.fail('闹钟标签要是一段文字。');
    }
    label = text.trim();
    if (label.isEmpty) {
      label = null;
    } else if (label.length > kAlarmLabelMaxLength) {
      return const AlarmLaunchParse.fail('闹钟标签最长 $kAlarmLabelMaxLength 字。');
    }
  }

  // ── days ─────────────────────────────────────────────────────────────
  List<int>? days;
  if (daysRaw != null) {
    if (daysRaw is! List) {
      return const AlarmLaunchParse.fail('重复日要是 1 到 7 的数字列表（1=周日，7=周六）。');
    }
    final parsed = <int>{};
    for (final item in daysRaw) {
      final day = _integralOf(item);
      if (day == null || day < kAlarmDayMin || day > kAlarmDayMax) {
        return const AlarmLaunchParse.fail('重复日只能是 1 到 7 的数字（1=周日，7=周六）。');
      }
      parsed.add(day);
    }
    if (parsed.isNotEmpty) {
      days = parsed.toList()..sort();
    }
  }

  return AlarmLaunchParse.ok(
    hour: hour,
    minute: minute,
    label: label,
    days: days,
  );
}

/// 宽松取**整数**（数字必须真是整数；`1.5` 这类非整数值 → null 拒绝，
/// 不静默取整改写；数字字符串走 [asInt] 的整解析）。
int? _integralOf(Object? raw) {
  if (raw is num) {
    if (raw.truncate() != raw) return null;
    return raw.toInt();
  }
  return asInt(raw);
}

/// 「HH:mm」形态的时刻显示（两边都有才给；缺一侧 = 没预填时刻）。
String? alarmTimeLabel(int? hour, int? minute) {
  if (hour == null) return null;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(hour)}:${two(minute ?? 0)}';
}

/// 拉起系统时钟的「新建闹钟」界面（**预填，不代存**；AD-036）。
///
/// ⚠️ 返回值口径与 Kotlin 侧对齐：
///   · `true` = 已发起跳转（系统界面呈现预填，**保存与否由用户决定**）；
///   · `false` = 没打开成（本机无可处理 ACTION_SET_ALARM 的时钟应用 / 参数非法 /
///     通道不可用 —— 一律如实 false，不谎报）。
Future<bool> launchSystemAlarmClock({
  int? hour,
  int? minute,
  String? label,
  List<int>? days,
}) async {
  try {
    final launched = await const MethodChannel(kAlarmClockChannel)
        .invokeMethod<bool>(kAlarmSetMethod, <String, Object?>{
          // 「给了才带」→ 空字段不进参表（EXTRA_* 缺省语义见 Kotlin 侧）。
          'hour': ?hour,
          'minute': ?minute,
          'label': ?label,
          if (days != null && days.isNotEmpty) 'days': days,
        });
    return launched == true;
  } on MissingPluginException {
    // 通道未实现（Kotlin 侧未落 / 非 Android 环境）→ 如实报「没打开成」。
    return false;
  } on PlatformException {
    return false;
  } on Object {
    return false;
  }
}

/// 系统闹钟工具族。
class AlarmTools {
  /// 构造工具族（无状态）。
  const AlarmTools();

  /// 全部闹钟工具。
  List<ToolSpec> specs() => const <ToolSpec>[AlarmSetTool()];
}

/// `alarm.set` —— 拉起系统时钟新建闹钟界面并预填（AD-036）。
///
/// ⚠️ **不是落库工具**：本工具只是打开系统界面 + 预填，成功 = 「已发起」，
///   保存由用户在系统 UI 完成；`isWrite = false`（无业务身份键去重语义，
///   同消息重试复述既有结果卡由执行器的消息级标记承担）。
class AlarmSetTool extends ToolSpec {
  /// 构造工具。
  const AlarmSetTool()
    : super(
        id: 'alarm.set',
        description:
            '拉起手机系统时钟的「新建闹钟」界面并预填（时刻 / 标签 / 重复日），'
            '由用户在系统界面确认保存后才生效。只用于用户明确要系统闹钟的语义'
            '（「定个闹钟 / 上个闹钟 / 七点叫我起床」这类「叫」「闹钟」说法）；'
            '普通待办请用待办工具，两种语义并存时可以都建，不强绑。'
            'hour 取 0-23（24 小时制），minute 取 0-59；用户没说上下午先问一句。'
            'days 取 1-7 的数字列表（1=周日，7=周六），一次性闹钟不传 days。'
            '本工具不会替用户保存闹钟。',
        jsonSchema: _schema,
        module: CardModule.todo,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'hour': <String, Object>{
        'type': 'integer',
        'minimum': 0,
        'maximum': 23,
        'description': '小时（24 小时制 0-23）。',
      },
      'minute': <String, Object>{
        'type': 'integer',
        'minimum': 0,
        'maximum': 59,
        'description': '分钟（0-59）；给了 minute 必须同时给 hour。',
      },
      'label': <String, Object>{
        'type': 'string',
        'description': '闹钟标签（可省；建议用任务标题或「起床」这类短词）。',
      },
      'days': <String, Object>{
        'type': 'array',
        'items': <String, Object>{
          'type': 'integer',
          'minimum': 1,
          'maximum': 7,
        },
        'description': '重复日（1=周日 … 7=周六；可省，省略 = 一次性闹钟）。',
      },
    },
  };

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final parsed = parseAlarmLaunchArgs(
      args['hour'],
      args['minute'],
      args['label'],
      args['days'],
    );
    // 参数校验失败（schema 已挡一道，这里是业务边界复核）→ 如实拒绝。
    if (!parsed.isOk) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.todo,
          summary: '这个闹钟没设上',
          reason: parsed.error!,
          kind: CardKind.result,
        ),
      );
    }
    final launched = await launchSystemAlarmClock(
      hour: parsed.hour,
      minute: parsed.minute,
      label: parsed.label,
      days: parsed.days,
    );
    if (!launched) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.todo,
          summary: '这个闹钟没设上',
          reason: '没能打开系统时钟应用，请手动到系统时钟里设置。',
          kind: CardKind.result,
        ),
      );
    }
    // ⚠️ 如实口径（AD-036）：只说「已打开 + 待确认保存」，不说「已设好」。
    final time = alarmTimeLabel(parsed.hour, parsed.minute);
    final repeat = parsed.days == null
        ? '一次性（不重复）'
        : parsed.days!.map(alarmDayLabel).join('、');
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.todo,
        summary: '已为你打开系统闹钟，确认保存后生效',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('时刻', time ?? '未预填（在系统界面里选）'),
          field('重复', repeat),
          if (parsed.label != null) field('标签', parsed.label!),
        ],
        disclosures: <CardDisclosure>[
          const CardDisclosure(
            text: '预填只是草稿，要在系统时钟界面按保存才会建；没保存不会生效。',
            tone: 'hint',
          ),
        ],
      ),
    );
  }
}
