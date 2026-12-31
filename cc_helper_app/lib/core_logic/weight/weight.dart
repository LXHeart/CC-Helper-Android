// ============================================================================
// core_logic/weight/ —— L1 移植层：L1 `weight.js`（1073 行 / 61 导出）→ Dart
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.2「模块映射表」
//       + §2.3「测试护栏迁移方案」。
//
// 【移植纪律】（§2.1 定夺：移植 Dart，不嵌 QuickJS）
//   · 本包**纯 Dart、零 Flutter 依赖** → 可被 `flutter test` 与纯 Dart test 双跑；
//   · 本包**不碰存储与网络**；
//   · 原 JS 实现是**权威**：Dart 输出必须与金样本**逐值一致**，
//     不一致即移植缺陷（**不是改 fixture 凑绿**，quality 纪律）。
//
// 【映射来源】tool/l1_golden/source/utils/weight.js（历史业务规则兼容快照）
// 【护栏】tool/l1_golden/fixtures/weight.json ⇄ test/l1_golden/
//
// 【数据形态】记录 = `Map<String, dynamic>`（与 core 层同形，理由见 core.dart 头注）。
// ============================================================================

import '../core/core.dart';

/// 一条体重记录。
typedef WeightRecordRow = Map<String, dynamic>;

/// 支持的**录入单位**（B1.2：kg / 斤 / lb —— 不含「克」，克只是存储基准）。
const List<String> weightUnits = <String>['kg', 'jin', 'lb'];

/// 存储基准 = 千克（落盘用**整数克**）。
const String weightUnitKg = 'kg';

/// 斤（显示单位）。
const String weightUnitJin = 'jin';

/// 磅（显示单位）。
const String weightUnitLb = 'lb';

/// 记录合法区间下界（10.0 kg）。
const int weightMinG = 10000;

/// 记录合法区间上界（500.0 kg）。
const int weightMaxG = 500000;

/// 目标体重上界（> 0 且 ≤ 500 kg，**不套记录区间**）。
const int weightTargetMaxG = 500000;

/// 目标体重下界。
const int weightTargetMinG = 1;

/// 身高区间下界（cm）。
const int weightHeightMinCm = 50;

/// 身高区间上界（cm）。
const int weightHeightMaxCm = 250;

/// 1 斤 = 500 g。
const int weightGPerJin = 500;

/// 1 lb = 45359237 / 100000 g。
const int weightGPerLbNum = 45359237;

/// 1 lb 的分母。
const int weightGPerLbDen = 100000;

/// 1 kg = 1000 g。
const int weightGPerKg = 1000;

/// 精度粒度（0.1 kg = 100 g）。
const int weightPrecisionG = 100;

/// 备注长度上限。
const int weightNoteMax = 50;

/// 记录来源：手动。
const String weightSourceManual = 'manual';

/// 记录来源：语音。
const String weightSourceVoice = 'voice';

/// 记录来源：对话轮（AD-039①：聊天里打字创建的体重记录）。
const String weightSourceChat = 'chat';

/// 录音时长上限（毫秒）。
const int weightVoiceMaxMs = 30000;

/// 错误码（页面层拿它去 i18n 取文案）。
const Map<String, String> weightErr = <String, String>{
  'EMPTY': 'E_WT_EMPTY',
  'CHARS': 'E_WT_CHARS',
  'UNIT': 'E_WT_UNIT',
  'RANGE': 'E_WT_RANGE',
  'ROUNDED': 'E_WT_ROUNDED',
  'DATE': 'E_WT_DATE',
  'FUTURE': 'E_WT_FUTURE',
  'TARGET': 'E_WT_TARGET',
  'HEIGHT': 'E_WT_HEIGHT',
  'NOTE': 'E_WT_NOTE',
};

/// 瘦了么的工具描述（**不进 `core.TOOLS`**）。
const Map<String, dynamic> weightTool = <String, dynamic>{
  'id': 'weight',
  'page': '/pages/weight/index',
  'status': 'live',
};

/// 语音结算结果枚举（**与埋点白名单 `weight_voice_result.result` 逐字一致**）。
const Map<String, String> weightVoiceResult = <String, String>{
  'OK': 'ok',
  'FALLBACK': 'fallback',
  'EMPTY': 'empty',
  'ERROR': 'error',
};

/// 结果枚举的**有序取值**。
const List<String> weightVoiceResultValues = <String>[
  'ok',
  'fallback',
  'empty',
  'error',
];

/// 可识别的单位词 → 规范单位（F03-B6：模型**只转述**单位，换算在客户端）。
const Map<String, String> _voiceUnitMap = <String, String>{
  'kg': weightUnitKg,
  'kgs': weightUnitKg,
  'kilogram': weightUnitKg,
  'kilograms': weightUnitKg,
  '公斤': weightUnitKg,
  '千克': weightUnitKg,
  'jin': weightUnitJin,
  '斤': weightUnitJin,
  'lb': weightUnitLb,
  'lbs': weightUnitLb,
  'pound': weightUnitLb,
  'pounds': weightUnitLb,
  '磅': weightUnitLb,
  'g': 'g',
  'gram': 'g',
  'grams': 'g',
  '克': 'g',
};

/// 相对日期词表（**与 `weightRelativeDate` 的词表逐字一致**）。
const List<String> _voiceRelTokens = <String>['今天', '昨天', '前天', '明天'];

/// 记录列表。
typedef WeightRecords = List<dynamic>;

/// 解析用户输入的数值（B1.6：**不静默过滤** → 非法就报错）。
Map<String, dynamic> weightParseNumber(Object? text) {
  if (text == null) {
    return <String, dynamic>{'ok': false, 'code': weightErr['EMPTY']};
  }
  var s = text.toString().trim();
  if (s.isEmpty) {
    return <String, dynamic>{'ok': false, 'code': weightErr['EMPTY']};
  }
  if (s.endsWith('.')) s = s.substring(0, s.length - 1);
  if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(s)) {
    return <String, dynamic>{'ok': false, 'code': weightErr['CHARS']};
  }
  final dot = s.indexOf('.');
  final decimals = dot < 0 ? 0 : s.length - dot - 1;
  return <String, dynamic>{
    'ok': true,
    'value': double.parse(s),
    'decimals': decimals,
  };
}

/// 数值 → 整数克（B1.1 / B1.3）。
///
/// ⚠️ 磅走**整数化公式**（放大 10 倍 × 整数系数），避免浮点在边界上抖。
int? weightToGrams(Object? value, String unit) {
  final n = coreJsNumber(value);
  if (!n.isFinite) return null;
  if (unit == weightUnitKg) return coreJsRound(n * weightGPerKg);
  if (unit == weightUnitJin) return coreJsRound(n * weightGPerJin);
  if (unit == weightUnitLb) {
    final scaled = coreJsRound(n * 10);
    return coreJsRound(scaled * weightGPerLbNum / (weightGPerLbDen * 10));
  }
  return null;
}

/// 整数克 → 展示数值（B1.7：切换显示单位**不重算历史数据**，只改展示）。
double? weightFromGrams(Object? weightG, String unit, [int? decimals]) {
  final g = coreJsNumber(weightG);
  if (!g.isFinite) return null;
  double v;
  if (unit == weightUnitKg) {
    v = g / weightGPerKg;
  } else if (unit == weightUnitJin) {
    v = g / weightGPerJin;
  } else if (unit == weightUnitLb) {
    v = g * weightGPerLbDen / weightGPerLbNum;
  } else {
    return null;
  }
  final d = decimals ?? (unit == weightUnitLb ? 2 : 1);
  final f = _pow10(d);
  return coreJsRound(v * f) / f;
}

/// `10^d`（避免 `dart:math` 的 pow 返回 double 的噪声）。
double _pow10(int d) {
  var r = 1.0;
  for (var i = 0; i < d; i++) {
    r *= 10;
  }
  return r;
}

/// 两个录入入口共享数值精度。数值型的对话参数不会保留末尾的零。
Map<String, dynamic> weightNormalizeEntry(Object? value, String unit) {
  final parsed = weightParseNumber(value);
  if (parsed['ok'] != true) return parsed;
  final number = parsed['value'] as double;
  if (!number.isFinite || number > 10000) {
    return {'ok': false, 'code': weightErr['RANGE']};
  }
  return weightNormalizeInput(number.toString(), unit);
}

/// 提示最终落库的体重，表单和对话共用。
String weightRoundingLabel(int grams) =>
    '按 0.1 公斤的精度四舍五入成了 ${(grams / 1000).toStringAsFixed(1)} 公斤。';

/// **录入归一化**：输入文本 + 单位 → 可落盘的整数克。
Map<String, dynamic> weightNormalizeInput(Object? text, String unit) {
  if (!weightUnits.contains(unit)) {
    return <String, dynamic>{'ok': false, 'code': weightErr['UNIT']};
  }
  final p = weightParseNumber(text);
  if (p['ok'] != true) {
    return <String, dynamic>{'ok': false, 'code': p['code']};
  }
  var grams = weightToGrams(p['value'], unit);
  if (grams == null) {
    return <String, dynamic>{'ok': false, 'code': weightErr['UNIT']};
  }
  // ① 精度取整：**只在输入超过 1 位小数时**发生，四舍五入到 0.1 kg。
  final rounded = (p['decimals'] as int) > 1;
  if (rounded) {
    grams = coreJsRound(grams / weightPrecisionG) * weightPrecisionG;
  }
  // ② 区间校验查的是**真正要落库的那个值**。
  if (grams < weightMinG || grams > weightMaxG) {
    return <String, dynamic>{'ok': false, 'code': weightErr['RANGE']};
  }
  return <String, dynamic>{
    'ok': true,
    'grams': grams,
    'value': weightFromGrams(grams, unit),
    'unit': unit,
    'rounded': rounded,
  };
}

/// 是否是真实存在的日历日（拒 2 月 30 日 / 4 月 31 日 / 非闰年 2 月 29 日）。
bool weightIsRealDate(int y, int mo, int d) {
  if (mo < 1 || mo > 12) return false;
  final leap = (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;
  final dim = <int>[31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  return d >= 1 && d <= dim[mo - 1];
}

/// 校验记录日期（B2.1 默认今天 · B2.2 允许回填 · B2.3 **禁止未来**）。
Map<String, dynamic> weightValidateDate(Object? dateIso, String? todayIso) {
  final s = (dateIso ?? '').toString();
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) {
    return <String, dynamic>{'ok': false, 'code': weightErr['DATE']};
  }
  final y = int.parse(s.substring(0, 4));
  final mo = int.parse(s.substring(5, 7));
  final d = int.parse(s.substring(8, 10));
  if (!weightIsRealDate(y, mo, d)) {
    return <String, dynamic>{'ok': false, 'code': weightErr['DATE']};
  }
  if (todayIso != null && todayIso.isNotEmpty && s.compareTo(todayIso) > 0) {
    return <String, dynamic>{'ok': false, 'code': weightErr['FUTURE']};
  }
  return <String, dynamic>{'ok': true};
}

/// 相对日期 → 绝对日期（B2.5：**在客户端按设备本地日期解析**）。
String? weightRelativeDate(Object? token, String? todayIso) {
  if (todayIso == null || todayIso.isEmpty) return null;
  final t = (token ?? '').toString().trim();
  const map = <String, int>{'今天': 0, '昨天': -1, '前天': -2, '明天': 1};
  if (!map.containsKey(t)) return null;
  final d = coreFromIso(todayIso);
  if (d == null) return null;
  return coreToIso(coreAddDays(d, map[t]!));
}

/// 校验备注长度（≤ 50 字；**超长报错，不静默截断**）。
Map<String, dynamic> weightValidateNote(Object? note) {
  if (note == null) return <String, dynamic>{'ok': true};
  if (note.toString().isEmpty) return <String, dynamic>{'ok': true};
  if (note.toString().length > weightNoteMax) {
    return <String, dynamic>{'ok': false, 'code': weightErr['NOTE']};
  }
  return <String, dynamic>{'ok': true};
}

/// 模块兼容可靠数字字符串；不改原记录。
bool weightIsReadableRecord(Object? record) {
  if (record is! Map) return false;
  final value = record['weightG'];
  if (value is! num && (value is! String || value.trim().isEmpty)) return false;
  final grams = coreJsNumber(value);
  final id = record['id'];
  final date = record['date'];
  final createdAt = record['createdAt'];
  return id is String &&
      id.trim().isNotEmpty &&
      date is String &&
      weightValidateDate(date, null)['ok'] == true &&
      createdAt is int &&
      createdAt >= 0 &&
      grams.isFinite &&
      grams == grams.roundToDouble() &&
      grams >= weightMinG &&
      grams <= weightMaxG &&
      record['unit'] is String &&
      weightUnits.contains(record['unit']);
}

/// 一组记录是否都可读且 id 不重复。
bool weightIsReadableRecords(Object? records) {
  if (records is! List) return false;
  final ids = <String>{};
  for (final record in records) {
    if (!weightIsReadableRecord(record)) return false;
    final id = (record as Map)['id'].toString();
    if (ids.contains(id)) return false;
    ids.add(id);
  }
  return true;
}

/// 总览排序、单位显示与差值所需的持久字段。
bool weightIsValidSummaryRecord(Object? record) {
  if (record is! Map) return false;
  final id = record['id'];
  final date = record['date'];
  final createdAt = record['createdAt'];
  final grams = record['weightG'];
  return id is String &&
      id.trim().isNotEmpty &&
      date is String &&
      weightValidateDate(date, null)['ok'] == true &&
      createdAt is int &&
      createdAt >= 0 &&
      grams is int &&
      grams >= weightMinG &&
      grams <= weightMaxG &&
      record['unit'] is String &&
      weightUnits.contains(record['unit']);
}

/// 构造一条记录（B3.1 **一天多条** → 同一天再次记录**直接新增**）。
Map<String, dynamic> weightMakeRecord(Map<String, dynamic> p) {
  // ⚠️ 白名单含 `chat`（AD-039①：对话轮打字创建；集外收敛 manual）。
  final src =
      p['source'] == weightSourceVoice || p['source'] == weightSourceChat
      ? p['source'].toString()
      : weightSourceManual;
  final n = weightNormalizeInput(p['text'], (p['unit'] ?? '').toString());
  if (n['ok'] != true) return <String, dynamic>{'ok': false, 'code': n['code']};
  final dv = weightValidateDate(p['date'], p['today']?.toString());
  if (dv['ok'] != true) {
    return <String, dynamic>{'ok': false, 'code': dv['code']};
  }
  final nv = weightValidateNote(p['note']);
  if (nv['ok'] != true) {
    return <String, dynamic>{'ok': false, 'code': nv['code']};
  }
  return <String, dynamic>{
    'ok': true,
    'record': <String, dynamic>{
      'id': p['id'] == null ? '' : p['id'].toString(),
      'weightG': n['grams'],
      'unit': n['unit'],
      'date': p['date'],
      'note': p['note'] == null ? '' : p['note'].toString(),
      'source': src,
      'edited': false,
      'rawText': '',
      'createdAt': p['createdAt'] ?? 0,
    },
    'rounded': n['rounded'],
  };
}

/// 编辑一条记录（B3.4：**`source` 保留、`edited` 置真**）。
Map<String, dynamic> weightEditRecord(
  Map<String, dynamic> rec,
  Map<String, dynamic>? changes,
) {
  final out = Map<String, dynamic>.from(rec);
  if (changes != null && changes['text'] != null && changes['unit'] != null) {
    final n = weightNormalizeInput(changes['text'], changes['unit'].toString());
    if (n['ok'] != true) {
      return <String, dynamic>{'ok': false, 'code': n['code']};
    }
    out['weightG'] = n['grams'];
    out['unit'] = n['unit'];
  }
  if (changes != null && changes['date'] != null) out['date'] = changes['date'];
  if (changes != null && changes['note'] != null) {
    out['note'] = changes['note'].toString();
  }
  out['edited'] = true;
  return <String, dynamic>{'ok': true, 'record': out, 'source': rec['source']};
}

/// 校验目标体重（**不套记录区间** → 只要求 > 0 且 ≤ 500 kg）。
Map<String, dynamic> weightValidateTarget(Object? grams) {
  final t = grams == null ? double.nan : coreJsNumber(grams);
  if (t.isNaN || !t.isFinite) {
    return <String, dynamic>{'ok': false, 'code': weightErr['TARGET']};
  }
  if (t <= 0 || t > weightTargetMaxG) {
    return <String, dynamic>{'ok': false, 'code': weightErr['TARGET']};
  }
  return <String, dynamic>{'ok': true};
}

/// 校验身高（50 ~ 250 cm；**可空** —— 不设就不显示 BMI 区块）。
Map<String, dynamic> weightValidateHeight(Object? cm) {
  if (cm == null) return <String, dynamic>{'ok': true};
  if (cm.toString().isEmpty) return <String, dynamic>{'ok': true};
  final v = coreJsNumber(cm);
  if (!v.isFinite || v < weightHeightMinCm || v > weightHeightMaxCm) {
    return <String, dynamic>{'ok': false, 'code': weightErr['HEIGHT']};
  }
  return <String, dynamic>{'ok': true};
}

/// 趋势口径的**唯一顺序**：`date` 升序 → `createdAt` 升序 → `id` 升序。
List<Map<String, dynamic>> weightCanonicalOrder(Object? records) {
  final list = _asRows(records);
  list.sort((Map<String, dynamic> a, Map<String, dynamic> b) {
    final ad = (a['date'] ?? '').toString();
    final bd = (b['date'] ?? '').toString();
    if (ad != bd) return ad.compareTo(bd);
    final ac = a['createdAt'] ?? 0;
    final bc = b['createdAt'] ?? 0;
    final an = ac is num ? ac : 0;
    final bn = bc is num ? bc : 0;
    if (an != bn) return an.compareTo(bn);
    final ai = (a['id'] ?? '').toString();
    final bi = (b['id'] ?? '').toString();
    return ai.compareTo(bi);
  });
  return list;
}

/// 列表口径：**记录时间倒序**。
List<Map<String, dynamic>> weightListOrder(Object? records) {
  final list = _asRows(records);
  list.sort((Map<String, dynamic> a, Map<String, dynamic> b) {
    final ac = a['createdAt'] ?? 0;
    final bc = b['createdAt'] ?? 0;
    final an = ac is num ? ac : 0;
    final bn = bc is num ? bc : 0;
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

/// 列表分组（按 `date` 分组、组内 `createdAt` 倒序）。
List<Map<String, dynamic>> weightGroupByDate(
  Object? records,
  String? todayIso,
) {
  final byDate = <String, List<Map<String, dynamic>>>{};
  for (final r in _asRows(records)) {
    final date = (r['date'] ?? '').toString();
    byDate.putIfAbsent(date, () => <Map<String, dynamic>>[]).add(r);
  }
  final dates = byDate.keys.toList()
    ..sort((String a, String b) => b.compareTo(a));
  final today = todayIso ?? '';
  var yesterday = '';
  if (today.isNotEmpty) {
    final d = coreFromIso(today);
    if (d != null) yesterday = coreToIso(coreAddDays(d, -1));
  }
  final thisYear = today.isEmpty ? '' : today.substring(0, 4);
  return dates.map((String date) {
    final items = weightListOrder(byDate[date]);
    var key = 'date';
    if (date == today) {
      key = 'today';
    } else if (date == yesterday) {
      key = 'yesterday';
    } else if (thisYear.isNotEmpty && date.substring(0, 4) != thisYear) {
      key = 'dateWithYear';
    }
    return <String, dynamic>{'date': date, 'key': key, 'items': items};
  }).toList();
}

/// 今日卡片（今日体重 = 当日最新一条）。
Map<String, dynamic> weightTodayCard(Object? records, String? todayIso) {
  final today = todayIso ?? '';
  final todays = _asRows(records)
      .where((Map<String, dynamic> r) => r['date'] == today)
      .toList();
  final sorted = weightListOrder(todays);
  return <String, dynamic>{
    'latest': sorted.isEmpty ? null : sorted.first,
    'countToday': sorted.length,
  };
}

/// 变化量 Δ（最近一条 − 上一条；**没有上一条就不显示**）。
Map<String, dynamic>? weightDelta(Object? records) {
  final ord = weightCanonicalOrder(records);
  if (ord.length < 2) return null;
  final to = ord[ord.length - 1];
  final from = ord[ord.length - 2];
  final tg = to['weightG'];
  final fg = from['weightG'];
  return <String, dynamic>{
    'grams': (tg is num ? tg : 0) - (fg is num ? fg : 0),
    'from': from,
    'to': to,
  };
}

/// MA7（**最近 7 条**记录的均值；不足 2 条不显示）。
int? weightMa7(Object? records) {
  return weightMa7Ordered(weightCanonicalOrder(records));
}

/// 对已排序的记录取最近七条均值，供趋势图复用同一份有序数据。
int? weightMa7Ordered(List<Map<String, dynamic>> ord) {
  if (ord.length < 2) return null;
  final tail = ord.length <= 7 ? ord : ord.sublist(ord.length - 7);
  var sum = 0.0;
  for (final r in tail) {
    sum += coreJsNumber(r['weightG']);
  }
  return coreJsRound(sum / tail.length);
}

/// 区间过滤（`days` 天窗口 = **含今天在内的最近 N 个自然日**）。
List<Map<String, dynamic>> weightInRange(
  Object? records,
  int? days,
  String? todayIso,
) {
  return trendRange(weightCanonicalOrder(records), days, todayIso);
}

/// 区间变化（区间内**最晚一条 − 最早一条**；只含 1 条 → null）。
Map<String, dynamic>? weightRangeChange(
  Object? records,
  int? days,
  String? todayIso,
) {
  return weightChangeInRange(weightInRange(records, days, todayIso));
}

/// 计算已按日期排序并选定区间的记录变化。
Map<String, dynamic>? weightChangeInRange(List<Map<String, dynamic>> inr) {
  if (inr.length < 2) return null;
  final first = inr.first;
  final last = inr[inr.length - 1];
  final lg = last['weightG'];
  final fg = first['weightG'];
  return <String, dynamic>{
    'grams': (lg is num ? lg : 0) - (fg is num ? fg : 0),
    'first': first,
    'last': last,
    'count': inr.length,
  };
}

/// 趋势点（同一天 2 条 → 画 2 个点；**缺测不补零**）。
List<Map<String, dynamic>> weightTrendPoints(
  Object? records,
  int? days,
  String? todayIso,
) {
  return weightInRange(records, days, todayIso).map((Map<String, dynamic> r) {
    return <String, dynamic>{
      'id': r['id'],
      'date': r['date'],
      'createdAt': r['createdAt'] ?? 0,
      'grams': r['weightG'],
    };
  }).toList();
}

/// BMI（体重(kg) ÷ 身高(m)²；**未设身高 → null**）。
Map<String, dynamic>? weightBmi(Object? records, Object? heightCm) {
  if (heightCm == null) return null;
  final cm = coreJsNumber(heightCm);
  if (!cm.isFinite || cm < weightHeightMinCm || cm > weightHeightMaxCm) {
    return null;
  }
  final ord = weightCanonicalOrder(records);
  if (ord.isEmpty) return null;
  final g = ord[ord.length - 1]['weightG'];
  final kg = (g is num ? g : 0) / weightGPerKg;
  final m = cm / 100;
  final v = kg / (m * m);
  final band = v < 18.5 ? 0 : (v < 24 ? 1 : (v < 28 ? 2 : (v < 32 ? 3 : 4)));
  return <String, dynamic>{'value': coreJsRound(v * 10) / 10, 'band': band};
}

/// 坐标轴刻度（整数克，升序，含覆盖首尾的刻度）。
List<int> weightAxisTicks(Object? minG, Object? maxG, int? count) {
  var lo = coreJsNumber(minG);
  var hi = coreJsNumber(maxG);
  if (!lo.isFinite || !hi.isFinite) return <int>[];
  if (lo > hi) {
    final t = lo;
    lo = hi;
    hi = t;
  }
  final n = count == null || count == 0 ? 4 : (count < 2 ? 2 : count);
  final range = (hi - lo) == 0 ? weightPrecisionG.toDouble() : hi - lo;
  final raw = range / (n - 1);
  const ladder = <double>[1, 2, 2.5, 5, 10];
  var step = weightPrecisionG.toDouble();
  for (var k = -1; k <= 6; k++) {
    var found = false;
    for (var i = 0; i < ladder.length; i++) {
      final cand = ladder[i] * _pow10(k + 2);
      if (cand >= raw) {
        step = cand;
        found = true;
        break;
      }
    }
    if (found) break;
    if (step != weightPrecisionG || raw <= weightPrecisionG) break;
    if (k == 6) break;
  }
  if (step < weightPrecisionG) step = weightPrecisionG.toDouble();
  var start = (lo / step).floorToDouble() * step;
  var end = (hi / step).ceilToDouble() * step;
  if (start == end) {
    start -= step;
    end += step;
  }
  final out = <int>[];
  var v = start;
  while (v <= end + step / 2) {
    out.add(coreJsRound(v));
    v += step;
  }
  return out;
}

/// 目标进度（进度 = (起始 − 当前) ÷ (起始 − 目标)；**达 100% 即止**）。
Map<String, dynamic>? weightGoalProgress(Object? records, Object? targetG) {
  final t = targetG == null ? double.nan : coreJsNumber(targetG);
  if (t.isNaN || !t.isFinite || t <= 0) return null;
  final ord = weightCanonicalOrder(records);
  if (ord.isEmpty) return null;
  final startG = ord.first['weightG'];
  final currentG = ord[ord.length - 1]['weightG'];
  final sg = startG is num ? startG : 0;
  final cg = currentG is num ? currentG : 0;
  if (sg == t) {
    return <String, dynamic>{
      'percent': 100,
      'reached': true,
      'remainingG': 0,
      'startG': sg,
      'currentG': cg,
    };
  }
  final span = sg - t;
  var pct = span == 0 ? 100.0 : (sg - cg) / span * 100;
  if (span < 0) pct = (cg - sg) / (-span) * 100;
  if (pct < 0) pct = 0;
  if (pct > 100) pct = 100;
  final reached = pct >= 100;
  return <String, dynamic>{
    'percent': coreJsRound(pct),
    'reached': reached,
    'remainingG': reached ? 0 : (t - cg).abs(),
    'startG': sg,
    'currentG': cg,
  };
}

/// 剩余天数（目标日期 − 今天，**N ≥ 0**；目标日期已过去 → null）。
int? weightDaysToTarget(String? targetDateIso, String? todayIso) {
  if (targetDateIso == null || targetDateIso.isEmpty) return null;
  if (todayIso == null || todayIso.isEmpty) return null;
  final a = coreFromIso(targetDateIso);
  final b = coreFromIso(todayIso);
  if (a == null || b == null) return null;
  final diff = coreJsRound(a.difference(b).inMilliseconds / coreDayMs);
  return diff < 0 ? null : diff;
}

/// 双单位展示（**公斤为主、括号里给「斤」**）。
Map<String, dynamic> weightFormatPair(Object? grams, String? displayUnit) {
  final u = weightUnits.contains(displayUnit) ? displayUnit! : weightUnitKg;
  final other = u == weightUnitKg ? weightUnitJin : weightUnitKg;
  return <String, dynamic>{
    'primary': <String, dynamic>{'value': weightFromGrams(grams, u), 'unit': u},
    'secondary': <String, dynamic>{
      'value': weightFromGrams(grams, other),
      'unit': other,
    },
  };
}

/// 规则兜底：从口语原文里抽「数值 + 单位」（**只抽数值与单位，不猜**）。
Map<String, dynamic>? weightExtractFallback(
  Object? text,
  int? Function(String)? cnToNum,
) {
  if (text == null) return null;
  final s = text.toString();
  const units = <List<String>>[
    <String>[weightUnitKg, '公斤'],
    <String>[weightUnitJin, '斤'],
    <String>[weightUnitLb, '磅'],
    <String>['g', '克'],
  ];
  String? hitUnit;
  var hitIdx = -1;
  for (var i = 0; i < s.length && hitUnit == null; i++) {
    for (final u in units) {
      final w = u[1];
      if (i + w.length <= s.length && s.substring(i, i + w.length) == w) {
        hitUnit = u[0];
        hitIdx = i;
        break;
      }
    }
  }
  if (hitUnit == null) return null;
  final head = s.substring(0, hitIdx);
  final m = RegExp(r'(\d+(?:\.\d+)?)\s*$').firstMatch(head);
  double? value;
  if (m != null) {
    value = double.parse(m.group(1)!);
  } else {
    final cm = RegExp(r'([零〇一二两三四五六七八九十百千万]+)\s*$').firstMatch(head);
    if (cm != null && cnToNum != null) {
      final v = cnToNum(cm.group(1)!);
      if (v != null) value = v.toDouble();
    }
  }
  if (value == null || !value.isFinite) return null;
  return <String, dynamic>{'value': value, 'unit': hitUnit};
}

/// 归一化语音里的单位（F03-B6 的第一道）。
String? weightNormalizeVoiceUnit(Object? u) {
  if (u == null) return null;
  final s = u.toString().trim().toLowerCase();
  if (s.isEmpty) return null;
  return _voiceUnitMap[s];
}

/// 原文里扫相对日期词（取**出现位置最靠前**的那个）。
String? weightExtractRelativeToken(Object? text) {
  if (text == null) return null;
  final s = text.toString();
  String? best;
  var bestIdx = -1;
  for (final token in _voiceRelTokens) {
    final idx = s.indexOf(token);
    if (idx >= 0 && (bestIdx < 0 || idx < bestIdx)) {
      best = token;
      bestIdx = idx;
    }
  }
  return best;
}

/// 原文里的**明确日期**。
String? weightExtractIsoDate(Object? text, String? todayIso) {
  if (text == null) return null;
  final s = text.toString();
  var m = RegExp(r'(\d{4})\s*[-/]\s*(\d{1,2})\s*[-/]\s*(\d{1,2})')
      .firstMatch(s);
  if (m != null) {
    return weightNormalizeVoiceIsoDate(
      '${m.group(1)}-${m.group(2)}-${m.group(3)}',
      todayIso,
    );
  }
  m = RegExp(r'(\d{1,2})\s*月\s*(\d{1,2})\s*[日号]').firstMatch(s);
  if (m != null) {
    return weightNormalizeVoiceIsoDate(
      '${m.group(1)}月${m.group(2)}日',
      todayIso,
    );
  }
  return null;
}

/// 模型给的日期 → 合法 ISO（**客户端只做归一与校验，不做换算**）。
String? weightNormalizeVoiceIsoDate(Object? raw, String? todayIso) {
  if (raw == null) return null;
  final s = raw.toString().trim();
  if (s.isEmpty) return null;
  var m = RegExp(r'^(\d{4})\s*[-/]\s*(\d{1,2})\s*[-/]\s*(\d{1,2})$')
      .firstMatch(s);
  if (m != null) {
    final y = int.parse(m.group(1)!);
    final mo = int.parse(m.group(2)!);
    final d = int.parse(m.group(3)!);
    if (!weightIsRealDate(y, mo, d)) return null;
    return '$y-${corePad(mo)}-${corePad(d)}';
  }
  m = RegExp(r'^(\d{1,2})\s*月\s*(\d{1,2})\s*[日号]$').firstMatch(s);
  if (m != null && todayIso != null && todayIso.isNotEmpty) {
    final y = int.parse(todayIso.substring(0, 4));
    final mo = int.parse(m.group(1)!);
    final d = int.parse(m.group(2)!);
    if (!weightIsRealDate(y, mo, d)) return null;
    return '$y-${corePad(mo)}-${corePad(d)}';
  }
  return null;
}

/// 只说数字、没带单位时，从原文里抽那个数字。
double? weightExtractBareNumber(Object? text, int? Function(String)? cnToNum) {
  if (text == null) return null;
  var s = text.toString();
  s = s.replaceAll(RegExp(r'\d{4}\s*[-/]\s*\d{1,2}\s*[-/]\s*\d{1,2}'), ' ');
  s = s.replaceAll(RegExp(r'\d{1,2}\s*月\s*\d{1,2}\s*[日号]'), ' ');
  s = s.replaceAll(RegExp(r'\d{1,2}\s*[月年]'), ' ');
  final m = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(s);
  if (m != null) return double.parse(m.group(1)!);
  final cm = RegExp(r'([零〇一二两三四五六七八九十百千万]+)').firstMatch(s);
  if (cm != null && cnToNum != null) {
    final v = cnToNum(cm.group(1)!);
    if (v != null) return v.toDouble();
  }
  return null;
}

/// 语音体重值 → 整数克（**客户端换算** · F03-B6）。
int? weightVoiceGrams(Object? value, Object? unit) {
  final u = weightNormalizeVoiceUnit(unit);
  if (u == null) return null;
  final n = coreJsNumber(value);
  if (!n.isFinite) return null;
  if (u == 'g') return coreJsRound(n);
  return weightToGrams(n, u);
}

/// 模型给的数值 → 数字（**只收合法数值**）。
double? _pickModelNumber(Object? raw) {
  if (raw == null) return null;
  if (raw is num) return raw.isFinite ? raw.toDouble() : null;
  final p = weightParseNumber(raw.toString());
  return p['ok'] == true ? (p['value'] as double) : null;
}

/// **语音抽取的结算入口**（F03-B4 ~ B14）。
///
/// [options] 形如 `{model, todayISO, cnToNum, defaultUnit}`。
Map<String, dynamic> weightSettleVoice(
  Object? text,
  Map<String, dynamic>? options,
) {
  final opts = options ?? <String, dynamic>{};
  final src = text == null ? '' : text.toString();
  final todayIso = (opts['todayISO'] ?? '').toString();
  final cnToNum = opts['cnToNum'] is int? Function(String)
      ? opts['cnToNum'] as int? Function(String)
      : null;
  final modelRaw = opts['model'];
  final model = (modelRaw is Map && modelRaw.isNotEmpty)
      ? Map<String, dynamic>.from(modelRaw)
      : null;

  final du = weightNormalizeVoiceUnit(opts['defaultUnit']);
  final defaultUnit =
      (du == weightUnitKg || du == weightUnitJin || du == weightUnitLb)
      ? du!
      : weightUnitKg;

  final out = <String, dynamic>{
    'result': weightVoiceResult['EMPTY'],
    'heard': src,
    'heardValue': null,
    'heardUnit': null,
    'usedUnit': null,
    'weightG': null,
    'storeValue': null,
    'storeUnit': weightUnitKg,
    'dateISO': null,
    'dateToken': null,
    'note': '',
    'dropped': <Map<String, dynamic>>[],
  };

  // ① 体重：模型主路径优先 → 规则兜底补空（**换算在客户端**）
  final textPair = weightExtractFallback(src, cnToNum);
  double? value;
  String? heardUnit;
  var fromModel = false;

  if (model != null) {
    final mv = _pickModelNumber(model['value']);
    if (mv != null) {
      final mu = weightNormalizeVoiceUnit(model['unit']);
      if (mu != null) {
        value = mv;
        heardUnit = mu;
        fromModel = true;
      } else if (textPair != null) {
        value = textPair['value'] as double;
        heardUnit = textPair['unit'] as String;
      } else {
        value = mv;
        fromModel = true;
      }
    }
  }
  if (value == null && textPair != null) {
    value = textPair['value'] as double;
    heardUnit = textPair['unit'] as String;
  }
  value ??= weightExtractBareNumber(src, cnToNum);
  final usedUnit = heardUnit ?? defaultUnit;

  if (value != null) {
    final grams = weightVoiceGrams(value, usedUnit);
    if (grams == null) {
      (out['dropped'] as List).add(<String, dynamic>{
        'field': 'weight',
        'code': weightErr['UNIT'],
      });
    } else if (grams < weightMinG || grams > weightMaxG) {
      (out['dropped'] as List).add(<String, dynamic>{
        'field': 'weight',
        'code': weightErr['RANGE'],
      });
    } else {
      out['heardValue'] = value;
      out['heardUnit'] = heardUnit;
      out['usedUnit'] = usedUnit;
      out['weightG'] = grams;
      out['storeValue'] = weightFromGrams(grams, weightUnitKg);
      out['storeUnit'] = weightUnitKg;
    }
  }

  // ② 日期：客户端解析（四级优先序）
  String? dateToken;
  if (model != null && model['relDate'] != null) {
    final t = model['relDate'].toString().trim();
    if (_voiceRelTokens.contains(t)) dateToken = t;
  }
  dateToken ??= weightExtractRelativeToken(src);
  if (dateToken != null) {
    out['dateToken'] = dateToken;
    out['dateISO'] = weightRelativeDate(dateToken, todayIso);
  } else if (model != null && model['date'] != null) {
    out['dateISO'] = weightNormalizeVoiceIsoDate(model['date'], todayIso);
  } else {
    out['dateISO'] = weightExtractIsoDate(src, todayIso);
  }
  if (out['dateISO'] != null) {
    final dv = weightValidateDate(out['dateISO'], todayIso);
    if (dv['ok'] != true) {
      (out['dropped'] as List).add(<String, dynamic>{
        'field': 'date',
        'code': dv['code'],
      });
      out['dateISO'] = null;
    }
  }

  // ③ 备注：模型抽的，抽不准 / 超长就留空
  if (model != null && model['note'] != null) {
    final n = model['note'].toString().trim();
    if (n.isNotEmpty && n.length <= weightNoteMax) out['note'] = n;
  }

  // ④ 结算：报什么结果（兜底 ≠ 识别失败 → **不报 error**）
  if (out['weightG'] == null) {
    out['result'] = weightVoiceResult['EMPTY'];
  } else {
    final modelHelped =
        fromModel ||
        (out['dateISO'] != null && model != null) ||
        (out['note'] != '');
    out['result'] = modelHelped
        ? weightVoiceResult['OK']
        : weightVoiceResult['FALLBACK'];
  }
  return out;
}

/// 工具设置归一化（§6.6 · F05-B3 / F07-B5 / F07-B6 / F07-B7）。
///
/// ⚠️ **脏值一律收敛，不抛错**；**每次都返回新对象**。
Map<String, dynamic> weightNormSettings(Object? raw) {
  final s = (raw is Map) ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
  final unitRaw = s['unit'];
  final unit = (unitRaw is String && weightUnits.contains(unitRaw))
      ? unitRaw
      : weightUnitKg;

  double? heightCm;
  final hRaw = s['heightCm'];
  if (hRaw != null && hRaw != '') {
    final h = coreJsNumber(hRaw);
    if (h.isFinite && h >= weightHeightMinCm && h <= weightHeightMaxCm) {
      heightCm = h;
    }
  }

  int? targetWeightG;
  final tRaw = s['targetWeightG'];
  if (tRaw != null && tRaw != '') {
    final t = coreJsNumber(tRaw);
    if (t.isFinite && t > 0 && t <= weightTargetMaxG) {
      targetWeightG = coreJsRound(t);
    }
  }

  var targetDate = '';
  final td = (s['targetDate'] ?? '').toString();
  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(td)) {
    final y = int.parse(td.substring(0, 4));
    final mo = int.parse(td.substring(5, 7));
    final d = int.parse(td.substring(8, 10));
    if (weightIsRealDate(y, mo, d)) targetDate = td;
  }

  return <String, dynamic>{
    'unit': unit,
    'heightCm': heightCm,
    'targetWeightG': targetWeightG,
    'targetDate': targetDate,
    'onboarded': s['onboarded'] == true,
  };
}
