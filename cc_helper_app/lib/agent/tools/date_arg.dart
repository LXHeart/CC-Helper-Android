// ============================================================================
// agent/tools/date_arg.dart —— 工具层日期参数的**客户端解析**（批 9 · D00b）
// ----------------------------------------------------------------------------
// 依据：需求稿 §5.4 第一层（正确性）：相对日期一律由**客户端**按设备本地
//       「今天」换算，落库日期不依赖模型心算；歧义 / 认不出 → 追问一次、
//       未答不写入、不猜、不静默丢（CHAT-AC-38 / TOOL-AC-26 / OV-5）。
//
// 【口径】
//   · 解析函数复用已移植的 `todoAiResolveRelativeDate`（与小程序同源；
//     F-03 曾定位「已移植但未接入工具路径」——本文件就是接入点）；
//   · 覆盖词表：今天 / 明天 / 后天 / 大后天 / 昨天 / 前天 / 周末 /
//     下周（→ 下周一）/ 周X / 星期X / 礼拜X（本周已过 → 下周；下周X → 下周）；
//   · 「下下周」等词表外说法 → **不在词表 = 不猜** → [DateArgUnknown]，
//     由工具产出「追问一次具体日期」卡（不落库）；
//   · 中文时刻（「下午三点」「晚上七点半」）由 [normalizeChineseTimeArg] 直解
//     为 `HH:mm` + 跨天偏移；无时段词 / 越界组合 / 无法识别 → null（追问一次、
//     不猜：B1 / B2 / D4）；数字形 `H:mm` / `HH:mm` 仍走 [normalizeTimeArg]；
//   · [resolveDateTimeArg] 把日期与时刻拼成**统一入口**：日期走 [resolveDateArg]，
//     时刻先数字形、再中文形，跨天偏移并入日期；解析失败拆「时刻追问（回显已解析
//     日期）」与「日期追问（回显已解析时刻）」两场景，各有回显、一律不猜
//     （设计 :432 / :438-:439）；
//   · 已是 `YYYY-MM-DD` 的真实日期原样放行（模型拿到 system 注入的今天后
//     自己算好的日期也走同一校验口）。
// ============================================================================

import '../date_utils.dart';
import '../../core_logic/rule/rule_todo.dart'
    show
        kAm,
        kBan,
        kDawn,
        kDian,
        kFen,
        kMorning,
        kNight,
        kNoon,
        kPm,
        todoAiResolveRelativeDate;

/// 一次日期参数的解析结果。
sealed class DateArgResolution {
  /// 构造解析结果。
  const DateArgResolution();
}

/// 参数本来就空（未提供日期）→ 按各工具自身的「缺日期」语义处理。
class DateArgAbsent extends DateArgResolution {
  /// 构造。
  const DateArgAbsent();
}

/// 解析成功 → 落库用的 `YYYY-MM-DD`。
class DateArgResolved extends DateArgResolution {
  /// 构造。
  const DateArgResolved(this.iso);

  /// 解析出的设备本地日（`YYYY-MM-DD`）。
  final String iso;
}

/// 认不出（词表外 / 非真实日期）→ **不猜**：工具追问一次，未答不落库。
class DateArgUnknown extends DateArgResolution {
  /// 构造。
  ///
  /// [resolvedTime] 为统一入口（[resolveDateTimeArg]）的**可选回显**：日期词表外、
  /// 但时刻已解析出 `HH:mm` 时，日期追问卡把它带回、不丢（设计 :432）。
  /// [dayOffset] 与 [resolvedTime] 配套：午夜零点语义为 `1`（次日），追问卡
  /// 必须如实提示「日期定了会加一天」，不能把已解析的 +1 天静默丢掉。
  /// 既有 `resolveDateArg` 调用点不传，行为与之前完全一致。
  const DateArgUnknown(this.raw, {this.resolvedTime, this.dayOffset = 0});

  /// 原始入参（原样带回，便于卡片复述）。
  final String raw;

  /// 已解析时刻（严格 `HH:mm`；`null` = 无回显）。
  final String? resolvedTime;

  /// 已解析时刻带来的跨天偏移天数（`0` / `1`）。
  final int dayOffset;
}

/// 解析工具日期参数（[raw] 为空 → [DateArgAbsent]）。
///
/// ⚠️ 「真实日期」以 [parseIsoDate] 为准（2 月 30 日这类不存在的日期
///   算 unknown → 追问，不猜、不静默改）。
DateArgResolution resolveDateArg(Object? raw, String todayIso) {
  if (raw == null) return const DateArgAbsent();
  final text = raw.toString().trim();
  if (text.isEmpty) return const DateArgAbsent();
  final explicit = parseIsoDate(text);
  if (explicit != null) return DateArgResolved(formatIsoDate(explicit));
  final relative = todoAiResolveRelativeDate(text, todayIso);
  if (relative.isNotEmpty) return DateArgResolved(relative);
  return DateArgUnknown(text);
}

/// 归一化时刻入参（`H:mm` / `HH:mm` → 严格 `HH:mm`；认不出 → null）。
///
/// ⚠️ 模型常把「七点」写成 `7:00` / `19:0` —— 小时补零是**客户端宽容解析**；
///   「7点」「早上七点」这类自然语言**不在此解析**（模型必须先追问上下午，
///   CHAT-AC-43 的提示词规则），非数字形状一律 null。
String? normalizeTimeArg(Object? raw) {
  if (raw == null) return null;
  final text = raw.toString().trim();
  final m = RegExp(r'^(\d{1,2}):(\d{1,2})$').firstMatch(text);
  if (m == null) return null;
  final h = int.parse(m.group(1)!);
  final min = int.parse(m.group(2)!);
  if (h > 23 || min > 59) return null;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(h)}:${two(min)}';
}

/// 中文时刻的归一化结果：严格 `HH:mm` + 跨天偏移。
class ChineseTimeArg {
  /// 构造。
  const ChineseTimeArg(this.hhmm, {this.dayOffset = 0});

  /// 归一化后的严格 `HH:mm`（两位小时 + 两位分钟）。
  final String hhmm;

  /// 跨天偏移天数：`0` = 当天，`1` = 次日。
  ///
  /// 仅午夜零点语义（「晚上 / 凌晨 / 半夜十二点」→ `00:00`）为 `1`，
  /// 落库日期需 +1 天（B5；凌晨 / 半夜同口径见 D2）。
  final int dayOffset;
}

/// 归一化中文时刻入参（「下午三点」→ `15:00`；认不出 / 有歧义 → null）。
///
/// 实现为**两维表**（PA-1A 工单 §3）：时段词只决定小时换算，分钟后缀独立
/// 决定分钟，两者组合后输出 `HH:mm`；示例见工单映射表。
///
/// 【小时维度】时段词 + 小时：
///   · 早上 / 上午 + 6–11 → 原值；
///   · 中午 + 11、12 → 原值；+ 1、2 → `12 + h`；
///   · 下午 + 12 → 原值（不加 12）；+ 1–5 → `12 + h`；
///   · 晚上 + 6–11 → `12 + h`；+ 12 → 次日 `00:00`（[ChineseTimeArg.dayOffset] = 1）；
///   · 凌晨 / 半夜 + 1–5 → 原值；+ 12 → 次日 `00:00`（D2 与 B5 同口径）。
///   时段词与小时越界（「下午六点」「早上一点」「凌晨六点」）→ null（不猜）。
///
/// 【分钟维度】无后缀 → `:00`；「半」→ `:30`；「一刻」/「三刻」→ `:15` / `:45`
///   （「二刻」不在词表 → null）；「点 X 分」/「点过 X 分」→ `:XX`，X 支持
///   阿拉伯 0–59 与中文 1–59（D1）。
///
/// 【不猜纪律】
///   · 无时段词的裸中文时刻（「三点」「两点半」「七点二十」「三点 30 分」）
///     一律返回 null → 由上层追问一次（B1 / B2 / D4）；
///   · 中文数字「两」=「二」（D3）；
///   · 数字形 `H:mm` / `HH:mm` 不在此处理（本函数返回 null），仍走
///     [normalizeTimeArg]。
ChineseTimeArg? normalizeChineseTimeArg(Object? raw) {
  if (raw == null) return null;
  // 口语里常有「下午 三点」「三点 30 分」这类空格 / 全角空格，先去掉再解析。
  final text = raw
      .toString()
      .replaceAll(RegExp(r'\s+'), '')
      .replaceAll('两', '二');
  if (text.isEmpty) return null;

  _DayPeriod? period;
  var periodLength = 0;
  for (final entry in _chineseTimePeriods.entries) {
    if (text.startsWith(entry.key)) {
      period = entry.value;
      periodLength = entry.key.length;
      break;
    }
  }
  // 无时段词 = 不猜：裸中文时刻由上层追问一次（D4），数字形走 normalizeTimeArg。
  if (period == null) return null;

  final rest = text.substring(periodLength);
  final dian = rest.indexOf(kDian);
  if (dian <= 0) return null;
  final hour = _parseHourText(rest.substring(0, dian));
  if (hour == null) return null;
  final converted = _convertPeriodHour(period, hour);
  if (converted == null) return null;
  final minute = _parseMinuteSuffix(rest.substring(dian + kDian.length));
  if (minute == null) return null;

  return ChineseTimeArg(
    '${_twoDigits(converted)}:${_twoDigits(minute)}',
    dayOffset: _crossesDay(period, hour) ? 1 : 0,
  );
}

/// 时段词大类：只影响小时换算与跨天判定，不影响分钟。
enum _DayPeriod { morning, noon, afternoon, evening, midnight }

/// 「半夜」：`rule_todo` 未建同名常量，本文件自持（与「凌晨」同组）。
const String _kMidnight = '半夜';

/// 「过」：`点过 X 分` 与 `点 X 分` 同义。
const String _kGuo = '过';

/// 「一刻」。
const String _kQuarter = '一刻';

/// 「三刻」。
const String _kThreeQuarters = '三刻';

/// 时段词 → 大类（「早上 / 上午」、「凌晨 / 半夜」各自同组）。
const Map<String, _DayPeriod> _chineseTimePeriods = <String, _DayPeriod>{
  kAm: _DayPeriod.morning,
  kMorning: _DayPeriod.morning,
  kNoon: _DayPeriod.noon,
  kPm: _DayPeriod.afternoon,
  kNight: _DayPeriod.evening,
  kDawn: _DayPeriod.midnight,
  _kMidnight: _DayPeriod.midnight,
};

/// 两位补零。
String _twoDigits(int value) => value.toString().padLeft(2, '0');

/// 解析「点」前的小时：阿拉伯两位以内数字，或中文 1–12（D1；「两」已归一化为「二」）。
int? _parseHourText(String text) {
  if (RegExp(r'^\d{1,2}$').hasMatch(text)) return int.parse(text);
  final value = _parseChineseNumber(text);
  return (value != null && value >= 1 && value <= 12) ? value : null;
}

/// 只解析结构化时刻字段中的十二小时制数字，时段由调用方追问。
String? normalizeUnqualifiedClock(String raw) {
  final parts = raw.replaceAll('两', '二').split(kDian);
  if (parts.length != 2) return null;
  final hour = _parseHourText(parts.first);
  final minute = _parseMinuteSuffix(parts.last);
  if (hour == null || hour < 1 || hour > 12 || minute == null) return null;
  return '${_twoDigits(hour)}:${_twoDigits(minute)}';
}

/// 时段词 × 小时 → 24 小时制小时；越界组合返回 null（不猜）。
int? _convertPeriodHour(_DayPeriod period, int hour) {
  switch (period) {
    case _DayPeriod.morning:
      return (hour >= 6 && hour <= 11) ? hour : null;
    case _DayPeriod.noon:
      if (hour == 11 || hour == 12) return hour;
      return (hour >= 1 && hour <= 2) ? 12 + hour : null;
    case _DayPeriod.afternoon:
      if (hour == 12) return 12;
      return (hour >= 1 && hour <= 5) ? 12 + hour : null;
    case _DayPeriod.evening:
      if (hour == 12) return 0;
      return (hour >= 6 && hour <= 11) ? 12 + hour : null;
    case _DayPeriod.midnight:
      if (hour == 12) return 0;
      return (hour >= 1 && hour <= 5) ? hour : null;
  }
}

/// 午夜零点语义（十二点）→ 落库日期 +1 天（B5；凌晨 / 半夜同口径见 D2）。
bool _crossesDay(_DayPeriod period, int hour) =>
    hour == 12 &&
    (period == _DayPeriod.evening || period == _DayPeriod.midnight);

/// 解析「点」后的分钟后缀；无法识别 / 越界 → null（不猜）。
int? _parseMinuteSuffix(String text) {
  if (text.isEmpty) return 0;
  if (text == kBan) return 30;
  if (text == _kQuarter) return 15;
  if (text == _kThreeQuarters) return 45;

  var body = text;
  if (body.endsWith(kFen)) body = body.substring(0, body.length - kFen.length);
  if (body.startsWith(_kGuo)) body = body.substring(_kGuo.length);
  if (body.isEmpty) return null;
  if (RegExp(r'^\d{1,2}$').hasMatch(body)) {
    final value = int.parse(body);
    return (value >= 0 && value <= 59) ? value : null;
  }
  final value = _parseChineseNumber(body);
  return (value != null && value >= 1 && value <= 59) ? value : null;
}

/// 严格解析中文数字（只认「零X」个位写法与一至九十九的「十」进制写法）。
int? _parseChineseNumber(String text) {
  if (text.isEmpty) return null;
  const digits = <String, int>{
    '零': 0,
    '一': 1,
    '二': 2,
    '三': 3,
    '四': 4,
    '五': 5,
    '六': 6,
    '七': 7,
    '八': 8,
    '九': 9,
  };
  final ten = text.indexOf('十');
  if (ten < 0) {
    if (text.length == 1) return digits[text];
    // 「零五」这类口语个位写法（分钟 1–59 的中文范围，D1）。
    if (text.length == 2 && text[0] == '零') return digits[text[1]];
    return null;
  }
  final before = text.substring(0, ten);
  final after = text.substring(ten + 1);
  final int tens;
  if (before.isEmpty) {
    tens = 1;
  } else if (before.length == 1 && (digits[before] ?? 0) > 0) {
    tens = digits[before]!;
  } else {
    return null;
  }
  final int ones;
  if (after.isEmpty) {
    ones = 0;
  } else if (after.length == 1 && (digits[after] ?? 0) > 0) {
    ones = digits[after]!;
  } else {
    return null;
  }
  return tens * 10 + ones;
}

// ============================================================================
// 统一入口：日期 + 时刻（PA-1A · 步骤 2）
// ============================================================================

/// 统一入口 [resolveDateTimeArg] 的解析结果。
sealed class DateTimeArgResolution {
  /// 构造。
  const DateTimeArgResolution();
}

/// 日期与时刻都没提供 → 按各工具自身的「缺参数」语义处理。
class DateTimeArgAbsent extends DateTimeArgResolution {
  /// 构造。
  const DateTimeArgAbsent();
}

/// 日期已解析（时刻可以没给 / 已解析）；跨天偏移已并入 [iso]。
class DateTimeArgResolved extends DateTimeArgResolution {
  /// 构造。跨天偏移（[dayOffset]）**已并入** [iso]，此处只留着给卡片明示
  /// 「已记为明天 00:00」（B5 / D2）。
  const DateTimeArgResolved(this.iso, {this.hhmm, this.dayOffset = 0});

  /// 落库用的设备本地日（`YYYY-MM-DD`）。
  final String iso;

  /// 严格 `HH:mm`（数字形 / 中文形同口径）；`null` = 时刻参数本来没给。
  final String? hhmm;

  /// 时刻带来的跨天偏移天数（`0` / `1`）；[iso] 已经加过。
  final int dayOffset;
}

/// 只解析出时刻、日期没给 → 追问一次日期，回显 [hhmm]、不丢（既有「时刻要有
/// 到期日」口径）。
class DateTimeArgTimeOnly extends DateTimeArgResolution {
  /// 构造。
  const DateTimeArgTimeOnly(this.hhmm, {this.dayOffset = 0});

  /// 已解析时刻（严格 `HH:mm`）。
  final String hhmm;

  /// 跨天偏移（`0` / `1`）：日期补齐后并入日期（B5 / D2）。
  final int dayOffset;
}

/// 日期已解析、时刻给了但解析不出 → 追问一次时刻、不猜（B1 / B2 / D4）。
class DateTimeArgTimeUnknown extends DateTimeArgResolution {
  /// 构造。
  const DateTimeArgTimeUnknown({this.iso, required this.rawTime});

  /// 已解析日期（`YYYY-MM-DD`；`null` = 日期也没定）→ 时刻追问卡回显用
  /// （设计 :438-:439）。
  final String? iso;

  /// 时刻原入参（原样带回，便于卡片复述）。
  final String rawTime;
}

/// 日期认不出（词表外 / 非真实日期）→ 追问一次日期；[date] 携带已解析时刻回显。
class DateTimeArgDateUnknown extends DateTimeArgResolution {
  /// 构造。
  const DateTimeArgDateUnknown(this.date);

  /// 日期侧的认不出结果；其 `resolvedTime` / `dayOffset` 为已解析时刻的
  /// 回显（设计 :432，不丢；午夜零点语义的 +1 天也不丢）。
  final DateArgUnknown date;

  /// 日期原入参（复述用）。
  String get raw => date.raw;

  /// 已解析时刻（严格 `HH:mm`；`null` = 没有可回显的时刻）。
  String? get resolvedTime => date.resolvedTime;

  /// 已解析时刻的跨天偏移（`0` / `1`；`1` = 次日零点，日期定了要 +1 天）。
  int get dayOffset => date.dayOffset;
}

/// 统一解析「日期 + 时刻」两个参数（PA-1A 工单步骤 2）。
///
/// · 日期走 [resolveDateArg]（词表外 / 非真实日期 → 不猜、追问）；
/// · 时刻**先数字形** [normalizeTimeArg]（`7:00` / `19:30` 原样归一化，映射表
///   :423 行不重复处理），**失败再走中文形** [normalizeChineseTimeArg]；
/// · 中文形给出的跨天偏移（「晚上 / 凌晨 / 半夜十二点」→ 次日 00:00，B5 / D2）
///   **并入日期**：[DateTimeArgResolved.iso] 已是 +1 天后的日期。
///
/// 【解析失败拆两个场景，各有回显、不猜】
///   ① 日期已解析 + 时刻不可解析 → [DateTimeArgTimeUnknown]（`iso` 回显已解析
///      日期，设计 :438-:439）；
///   ② 日期词表外 + 时刻已解析 → [DateTimeArgDateUnknown]，其
///      [DateArgUnknown.resolvedTime] 回显已解析时刻、不丢（设计 :432）。
///   两边都认不出 → 先追问日期（与既有 `resolveDateArg` 短路顺序一致），时刻在
///   下一轮再问（原入参由追问机制保留）。
///   只给时刻没给日期 → [DateTimeArgTimeOnly]（回显时刻、追问日期）。
DateTimeArgResolution resolveDateTimeArg(
  Object? dateRaw,
  Object? timeRaw,
  String todayIso,
) {
  final date = resolveDateArg(dateRaw, todayIso);
  final timeText = timeRaw == null ? '' : timeRaw.toString().trim();
  final hasTime = timeText.isNotEmpty;
  final time = hasTime ? _parseTimeArgText(timeText) : null;

  switch (date) {
    case DateArgAbsent():
      if (!hasTime) return const DateTimeArgAbsent();
      if (time == null) return DateTimeArgTimeUnknown(rawTime: timeText);
      return DateTimeArgTimeOnly(time.hhmm, dayOffset: time.dayOffset);
    case DateArgResolved(:final iso):
      if (!hasTime) return DateTimeArgResolved(iso);
      if (time == null) {
        return DateTimeArgTimeUnknown(iso: iso, rawTime: timeText);
      }
      return DateTimeArgResolved(
        _shiftIsoByDays(iso, time.dayOffset),
        hhmm: time.hhmm,
        dayOffset: time.dayOffset,
      );
    case DateArgUnknown(:final raw):
      if (!hasTime || time == null) {
        return DateTimeArgDateUnknown(DateArgUnknown(raw));
      }
      return DateTimeArgDateUnknown(
        DateArgUnknown(raw, resolvedTime: time.hhmm, dayOffset: time.dayOffset),
      );
  }
}

/// 时刻入参文本 → 已解析时刻：**先数字形** [normalizeTimeArg]（`7:00` / `19:30`
/// 原样归一化，映射表 :423 行不重复处理），**失败再走中文形**
/// [normalizeChineseTimeArg]；都认不出 → null（不猜）。
ChineseTimeArg? _parseTimeArgText(String text) {
  final numeric = normalizeTimeArg(text);
  if (numeric != null) return ChineseTimeArg(numeric);
  return normalizeChineseTimeArg(text);
}

/// 日期加天数（跨天偏移并入日期）；[days] 为 `0` → 原样返回。
///
/// [DateArgResolved.iso] 恒为真实日期（[resolveDateArg] 的口径），解析不出时
/// 原样返回（不猜、不静默改日期）。
String _shiftIsoByDays(String iso, int days) {
  if (days == 0) return iso;
  final parsed = parseIsoDate(iso);
  if (parsed == null) return iso;
  return formatIsoDate(addDays(parsed, days));
}
