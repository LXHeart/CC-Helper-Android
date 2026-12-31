// ============================================================================
// core_logic/sleep/ —— 睡眠统计纯函数（P1-4 健康三件套 · 睡眠域）
// ----------------------------------------------------------------------------
//
// （同 core_logic/weight、core_logic/habit）
// · 本包**纯 Dart、零 Flutter 依赖**，且**不碰存储与网络**；
// · **无 JS 权威**（睡眠是 Android 新域）→ 自建金样本由单测钉住。
//
//
// · 一条记录 = 一晚睡眠：手动记录**入睡时刻 + 起床时刻**；
// · `date` = **起床日期**（`YYYY-MM-DD`；入睡时刻可落在前一天）；
// · 时长 = 起床时刻 − 入睡时刻（**跨午夜**：起床 ≤ 入睡 → 起床 +24h）；
// · 合法时长 **30 分钟 ~ 16 小时**（含端点；超出 → 拒绝，不静默收敛）；
// · 日期校验同体重：真实日历日、**禁止未来**；备注 ≤ 50 字；
// · **只呈现事实与趋势**：本包不产生任何健康评价（无「睡得好不好」类输出）。
//
//
// · 趋势 / 区间一律按 `YYYY-MM-DD` 字符串比较（ISO 序 = 日历序）；
// · 「今天」由调用方传入，本包不自取时钟。
// ============================================================================

import '../core/core.dart';
import 'device_timing.dart';

/// 一条睡眠记录。
typedef SleepRecordRow = Map<String, dynamic>;

/// 时刻格式 `HH:mm`（24 小时制）。
final RegExp sleepTimePattern = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$');

/// 最短时长（分钟；30 分钟）。
const int sleepMinMinutes = 30;

/// 最长时长（分钟；16 小时）。
const int sleepMaxMinutes = 960;

/// 一天分钟数。
const int sleepMinutesPerDay = 1440;

/// 备注长度上限。
const int sleepNoteMax = 50;

/// 记录来源：手动。
const String sleepSourceManual = 'manual';

/// 记录来源：语音。
const String sleepSourceVoice = 'voice';

/// 记录来源：对话轮。
const String sleepSourceChat = 'chat';

/// 错误码。
const Map<String, String> sleepErr = <String, String>{
  'TIME': 'E_SLEEP_TIME',
  'DURATION': 'E_SLEEP_DURATION',
  'DATE': 'E_SLEEP_DATE',
  'FUTURE': 'E_SLEEP_FUTURE',
  'NOTE': 'E_SLEEP_NOTE',
};

/// `HH:mm` → 自 00:00 起的分钟数；不合法 → null。
int? sleepParseTime(Object? text) {
  if (text is! String) return null;
  final m = sleepTimePattern.firstMatch(text.trim());
  if (m == null) return null;
  return int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
}

/// 分钟数 → `HH:mm`（0 ≤ minutes < 1440；越界 → null）。
String? sleepFormatTime(int? minutes) {
  if (minutes == null || minutes < 0 || minutes >= sleepMinutesPerDay) {
    return null;
  }
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(minutes ~/ 60)}:${two(minutes % 60)}';
}

/// 入睡 → 起床的时长（分钟；**跨午夜**：起床 ≤ 入睡 → 起床 +24h）。
///
/// ⚠️ 起床时刻等于入睡时刻 → 按 24 小时计（再由区间校验拒绝）。
int sleepDurationMinutes(int bedMinutes, int wakeMinutes) {
  var wake = wakeMinutes;
  if (wake <= bedMinutes) wake += sleepMinutesPerDay;
  return wake - bedMinutes;
}

/// 校验一条时刻（`HH:mm`，真实时刻）。
Map<String, dynamic> sleepValidateTime(Object? time) {
  if (sleepParseTime(time) == null) {
    return <String, dynamic>{'ok': false, 'code': sleepErr['TIME']};
  }
  return <String, dynamic>{'ok': true};
}

/// 校验时长（30 分钟 ~ 16 小时，含端点）。
Map<String, dynamic> sleepValidateDuration(int minutes) {
  if (minutes < sleepMinMinutes || minutes > sleepMaxMinutes) {
    return <String, dynamic>{'ok': false, 'code': sleepErr['DURATION']};
  }
  return <String, dynamic>{'ok': true};
}

/// 是否是真实存在的日历日（拒 2 月 30 日 / 4 月 31 日 / 非闰年 2 月 29 日）。
bool sleepIsRealDate(int y, int mo, int d) {
  if (mo < 1 || mo > 12) return false;
  final leap = (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;
  final dim = <int>[31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  return d >= 1 && d <= dim[mo - 1];
}

/// 校验起床日期（真实日历日；**禁止未来**）。
Map<String, dynamic> sleepValidateDate(Object? dateIso, String? todayIso) {
  final s = (dateIso ?? '').toString();
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) {
    return <String, dynamic>{'ok': false, 'code': sleepErr['DATE']};
  }
  final y = int.parse(s.substring(0, 4));
  final mo = int.parse(s.substring(5, 7));
  final d = int.parse(s.substring(8, 10));
  if (!sleepIsRealDate(y, mo, d)) {
    return <String, dynamic>{'ok': false, 'code': sleepErr['DATE']};
  }
  if (todayIso != null && todayIso.isNotEmpty && s.compareTo(todayIso) > 0) {
    return <String, dynamic>{'ok': false, 'code': sleepErr['FUTURE']};
  }
  return <String, dynamic>{'ok': true};
}

/// 校验备注长度（≤ 50 字；**超长报错，不静默截断**）。
Map<String, dynamic> sleepValidateNote(Object? note) {
  if (note == null) return <String, dynamic>{'ok': true};
  if (note.toString().isEmpty) return <String, dynamic>{'ok': true};
  if (note.toString().length > sleepNoteMax) {
    return <String, dynamic>{'ok': false, 'code': sleepErr['NOTE']};
  }
  return <String, dynamic>{'ok': true};
}

/// 构造一条记录（`date` = 起床日期；`bedtime` / `wakeTime` 为 `HH:mm`）。
Map<String, dynamic> sleepMakeRecord(Map<String, dynamic> p) {
  final src = p['source'] == sleepSourceChat
      ? sleepSourceChat
      : p['source'] == sleepSourceVoice
          ? sleepSourceVoice
          : sleepSourceManual;
  final bed = sleepParseTime(p['bedtime']);
  if (bed == null) {
    return <String, dynamic>{'ok': false, 'code': sleepErr['TIME']};
  }
  final wake = sleepParseTime(p['wakeTime']);
  if (wake == null) {
    return <String, dynamic>{'ok': false, 'code': sleepErr['TIME']};
  }
  final minutes = sleepDurationMinutes(bed, wake);
  final dv = sleepValidateDuration(minutes);
  if (dv['ok'] != true) {
    return <String, dynamic>{'ok': false, 'code': dv['code']};
  }
  final dateCheck = sleepValidateDate(p['date'], p['today']?.toString());
  if (dateCheck['ok'] != true) {
    return <String, dynamic>{'ok': false, 'code': dateCheck['code']};
  }
  final nv = sleepValidateNote(p['note']);
  if (nv['ok'] != true) {
    return <String, dynamic>{'ok': false, 'code': nv['code']};
  }
  return <String, dynamic>{
    'ok': true,
    'record': <String, dynamic>{
      'id': p['id'] == null ? '' : p['id'].toString(),
      'date': p['date'],
      'bedtime': sleepFormatTime(bed),
      'wakeTime': sleepFormatTime(wake),
      'minutes': minutes,
      'note': p['note'] == null ? '' : p['note'].toString(),
      'source': src,
      'edited': false,
      'createdAt': p['createdAt'] ?? 0,
    },
    'minutes': minutes,
  };
}

/// 编辑一条记录（**`source` 保留、`edited` 置真**；时刻改了 → 时长重算）。
Map<String, dynamic> sleepEditRecord(
  Map<String, dynamic> rec,
  Map<String, dynamic>? changes,
) {
  final out = Map<String, dynamic>.from(rec);
  var bed = sleepParseTime(out['bedtime']);
  var wake = sleepParseTime(out['wakeTime']);
  if (changes != null && changes['bedtime'] != null) {
    bed = sleepParseTime(changes['bedtime']);
    if (bed == null) {
      return <String, dynamic>{'ok': false, 'code': sleepErr['TIME']};
    }
    out['bedtime'] = sleepFormatTime(bed);
  }
  if (changes != null && changes['wakeTime'] != null) {
    wake = sleepParseTime(changes['wakeTime']);
    if (wake == null) {
      return <String, dynamic>{'ok': false, 'code': sleepErr['TIME']};
    }
    out['wakeTime'] = sleepFormatTime(wake);
  }
  if (changes != null && changes['date'] != null) out['date'] = changes['date'];
  final timing = DeviceSleepTiming.parse(out['deviceTiming']);
  if (bed != null && wake != null && timing?.matches(out) != true) {
    out.remove('deviceTiming');
    final minutes = sleepDurationMinutes(bed, wake);
    final dv = sleepValidateDuration(minutes);
    if (dv['ok'] != true) {
      return <String, dynamic>{'ok': false, 'code': dv['code']};
    }
    out['minutes'] = minutes;
  }
  if (changes != null && changes['note'] != null) {
    out['note'] = changes['note'].toString();
  }
  out['edited'] = true;
  return <String, dynamic>{'ok': true, 'record': out, 'source': rec['source']};
}

/// 是否是可读的睡眠记录（id / 日期 / 时刻 / 时长自洽）。
bool sleepIsReadableRecord(Object? record) {
  if (record is! Map) return false;
  final id = record['id'];
  final date = record['date'];
  final createdAt = record['createdAt'];
  final bed = sleepParseTime(record['bedtime']);
  final wake = sleepParseTime(record['wakeTime']);
  final minutes = record['minutes'];
  if (id is! String || id.trim().isEmpty) return false;
  if (date is! String || sleepValidateDate(date, null)['ok'] != true) {
    return false;
  }
  if (createdAt is! int || createdAt < 0) return false;
  if (bed == null || wake == null) return false;
  if (minutes is! int) return false;
  final consistent = record.containsKey('deviceTiming')
      ? DeviceSleepTiming.parse(record['deviceTiming'])?.matches(record) == true
      : minutes == sleepDurationMinutes(bed, wake);
  return consistent &&
      minutes >= sleepMinMinutes &&
      minutes <= sleepMaxMinutes;
}

/// 趋势口径的**唯一顺序**：`date` 升序 → `createdAt` 升序 → `id` 升序。
List<Map<String, dynamic>> sleepCanonicalOrder(Object? records) {
  final list = _asRows(records);
  list.sort((Map<String, dynamic> a, Map<String, dynamic> b) {
    final ad = (a['date'] ?? '').toString();
    final bd = (b['date'] ?? '').toString();
    if (ad != bd) return ad.compareTo(bd);
    final an = a['createdAt'] is num ? (a['createdAt'] as num).toInt() : 0;
    final bn = b['createdAt'] is num ? (b['createdAt'] as num).toInt() : 0;
    if (an != bn) return an.compareTo(bn);
    return (a['id'] ?? '').toString().compareTo((b['id'] ?? '').toString());
  });
  return list;
}

/// 列表口径：**记录时间倒序**（日期倒序 → 同日创建倒序）。
List<Map<String, dynamic>> sleepListOrder(Object? records) {
  final list = _asRows(records);
  list.sort((Map<String, dynamic> a, Map<String, dynamic> b) {
    final ad = (a['date'] ?? '').toString();
    final bd = (b['date'] ?? '').toString();
    if (bd != ad) return bd.compareTo(ad);
    final an = a['createdAt'] is num ? (a['createdAt'] as num).toInt() : 0;
    final bn = b['createdAt'] is num ? (b['createdAt'] as num).toInt() : 0;
    if (bn != an) return bn.compareTo(an);
    return (b['id'] ?? '').toString().compareTo((a['id'] ?? '').toString());
  });
  return list;
}

/// 记录列表 → `Map<String, dynamic>` 列表（拷贝；不改原数组）。
List<Map<String, dynamic>> _asRows(Object? records) {
  if (records is! List) return <Map<String, dynamic>>[];
  final out = <Map<String, dynamic>>[];
  for (final r in records) {
    if (r is Map) out.add(Map<String, dynamic>.from(r));
  }
  return out;
}

/// 区间过滤（`days` 天窗口 = **含今天在内的最近 N 个自然日**）。
List<Map<String, dynamic>> sleepInRange(
  Object? records,
  int? days,
  String? todayIso,
) {
  return trendRange(sleepCanonicalOrder(records), days, todayIso);
}

/// 趋势点（**缺测不补零**；一天多条 → 各画一个点）。
List<Map<String, dynamic>> sleepTrendPoints(
  Object? records,
  int? days,
  String? todayIso,
) {
  return sleepInRange(records, days, todayIso).map((Map<String, dynamic> r) {
    return <String, dynamic>{
      'id': r['id'],
      'date': r['date'],
      'createdAt': r['createdAt'] ?? 0,
      'minutes': r['minutes'],
      'bedtime': r['bedtime'],
      'wakeTime': r['wakeTime'],
    };
  }).toList();
}

/// 区间统计（**只呈现事实**：条数 / 总时长 / 平均时长 / 区间变化）。
///
/// · 平均 = 总时长 ÷ 条数（四舍五入到分钟）；不足 1 条 → null；
/// · 区间变化 = 区间内最晚一条 − 最早一条（只含 1 条 → null）。
Map<String, dynamic>? sleepRangeStats(
  Object? records,
  int? days,
  String? todayIso,
) {
  return sleepStatsInRange(sleepInRange(records, days, todayIso));
}

/// 统计已按日期排序并选定区间的睡眠记录。
Map<String, dynamic>? sleepStatsInRange(List<Map<String, dynamic>> inr) {
  if (inr.isEmpty) return null;
  var total = 0;
  for (final r in inr) {
    total += (r['minutes'] is num ? (r['minutes'] as num).toInt() : 0);
  }
  final avg = coreJsRound(total / inr.length);
  int? change;
  if (inr.length >= 2) {
    final first = inr.first['minutes'] is num
        ? (inr.first['minutes'] as num).toInt()
        : 0;
    final last = inr.last['minutes'] is num
        ? (inr.last['minutes'] as num).toInt()
        : 0;
    change = last - first;
  }
  return <String, dynamic>{
    'count': inr.length,
    'totalMinutes': total,
    'avgMinutes': avg,
    'changeMinutes': change,
  };
}

/// 今日卡片（今日 = 起床日期是今天的那条；一天多条取最新一条）。
Map<String, dynamic> sleepTodayCard(Object? records, String? todayIso) {
  final today = todayIso ?? '';
  final todays = _asRows(records)
      .where((Map<String, dynamic> r) => r['date'] == today)
      .toList();
  final sorted = sleepListOrder(todays);
  return <String, dynamic>{
    'latest': sorted.isEmpty ? null : sorted.first,
    'countToday': sorted.length,
  };
}

/// 时长 → 中性展示（`7小时30分钟` / `45分钟`；**不评价**）。
String sleepFormatDuration(int? minutes) {
  if (minutes == null || minutes < 0) return '—';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h <= 0) return '$m分钟';
  if (m == 0) return '$h小时';
  return '$h小时$m分钟';
}

/// 时长变化 → 中性展示（`+30分钟` / `−45分钟` / `0分钟`）。
String sleepFormatChange(int? minutes) {
  if (minutes == null) return '—';
  if (minutes == 0) return '0分钟';
  final sign = minutes < 0 ? '−' : '+';
  return '$sign${sleepFormatDuration(minutes.abs())}';
}

/// 坐标轴刻度（分钟，升序，含覆盖首尾的刻度；阶梯 30/60/120/180/240/360）。
List<int> sleepAxisTicks(Object? minMinutes, Object? maxMinutes, int? count) {
  var lo = coreJsNumber(minMinutes);
  var hi = coreJsNumber(maxMinutes);
  if (!lo.isFinite || !hi.isFinite) return <int>[];
  if (lo > hi) {
    final t = lo;
    lo = hi;
    hi = t;
  }
  final n = count == null || count == 0 ? 4 : (count < 2 ? 2 : count);
  final range = (hi - lo) == 0 ? 60.0 : hi - lo;
  final raw = range / (n - 1);
  const ladder = <int>[30, 60, 120, 180, 240, 360, 720];
  var step = 60;
  for (final cand in ladder) {
    if (cand >= raw) {
      step = cand;
      break;
    }
    step = cand;
  }
  var start = (lo / step).floor() * step;
  var end = (hi / step).ceil() * step;
  if (start == end) {
    start -= step;
    end += step;
  }
  final out = <int>[];
  var v = start;
  while (v <= end + step / 2) {
    out.add(v);
    v += step;
  }
  return out;
}

/// 轴刻度标签（分钟 → `7.5小时` / `8小时`；整小时不带小数）。
List<String> sleepTickLabels(List<int> ticks) {
  String at(int minutes) {
    if (minutes % 60 == 0) return '${minutes ~/ 60}小时';
    final v = minutes / 60;
    final text = (v * 10).round() / 10;
    return text == text.roundToDouble()
        ? '${text.toInt()}小时'
        : '${text.toStringAsFixed(1)}小时';
  }

  return <String>[for (final t in ticks) at(t)];
}
