// ============================================================================
// lib/core_logic/kit/kit.dart —— L1 `utils/kit.js` 移植（纯计算八族子集）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.2
//   「`kit.js`（3581/151）→ `core_logic/kit/` —— **子集**：纯计算八族
//     （convert/datediff/bmi/random_pick/finance/kinship/lunar/text）所需函数+常量；
//     **图像族（压缩/拼图/证件照/拼豆/二维码）不迁**」。
//
// 【权威】原 JS 实现是权威；本文件逐值对齐（**不一致即移植缺陷**）。
// 【不含】图像族（压缩 / 拼图 / 证件照 / 拼豆 / 二维码）—— 按 §2.2 **本批不迁**，
//   其兼容性范围登记在 `tool/l1_golden/SOURCE-INVENTORY.md`。
//
// 【JS 语义要点（照搬，不得简化）】
//   · `Number(x)` 强制数值化（复用 `core.dart` 的 `coreJsNumber`）；
//   · `Math.imul` = **32 位有符号**乘法；`>>> 0` = **无符号右移**（ToUint32）；
//   · `Math.round` = **半值朝 +∞**；
//   · `toFixed` 后去尾零。
// ============================================================================

import 'dart:math' as math;

import '../core/core.dart';
import '../ledger/ledger.dart' show ledgerMaxFen;

/// 目录项（**只放结构**，不放文案 —— 文案走 i18n）。
class KitItem {
  /// 构造目录项。
  const KitItem({
    required this.id,
    required this.cat,
    required this.route,
    required this.mode,
    required this.status,
  });

  /// 目录项 id。
  final String id;

  /// 分类 id。
  final String cat;

  /// 承载页路由（空串 = 本期没有页面）。
  final String route;

  /// 该页内的子模式。
  final String mode;

  /// `live` 已上线 / `planned` 占位。
  final String status;

  /// 转成 Map（**键序照搬 JS**）。
  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'cat': cat,
    'route': route,
    'mode': mode,
    'status': status,
  };
}

/// 百宝箱作为一个**工具**的描述。
const Map<String, dynamic> kitTool = <String, dynamic>{
  'id': 'kit',
  'page': '/pages/kit/index',
  'status': 'live',
};

/// 分类 id（名字走 i18n `kit.cats.*`）。
const List<String> kitCats = <String>[
  'image',
  'collage',
  'calc',
  'other',
  'dev',
];

/// 目录表（**只放结构**）。
const List<KitItem> kitItems = <KitItem>[
  KitItem(
    id: 'compress',
    cat: 'image',
    route: 'img',
    mode: 'compress',
    status: 'live',
  ),
  KitItem(
    id: 'resize',
    cat: 'image',
    route: 'img',
    mode: 'resize',
    status: 'live',
  ),
  KitItem(
    id: 'watermark',
    cat: 'image',
    route: 'img',
    mode: 'watermark',
    status: 'live',
  ),
  KitItem(
    id: 'grid',
    cat: 'collage',
    route: 'collage',
    mode: 'grid',
    status: 'live',
  ),
  KitItem(
    id: 'stitch',
    cat: 'collage',
    route: 'collage',
    mode: 'stitch',
    status: 'live',
  ),
  KitItem(id: 'unit', cat: 'calc', route: 'calc', mode: 'unit', status: 'live'),
  KitItem(
    id: 'datediff',
    cat: 'calc',
    route: 'calc',
    mode: 'datediff',
    status: 'live',
  ),
  KitItem(
    id: 'choose',
    cat: 'calc',
    route: 'calc',
    mode: 'choose',
    status: 'live',
  ),
  KitItem(id: 'bmi', cat: 'calc', route: 'calc', mode: 'bmi', status: 'live'),
  KitItem(
    id: 'mortgage',
    cat: 'calc',
    route: 'calc',
    mode: 'mortgage',
    status: 'live',
  ),
  KitItem(
    id: 'invest',
    cat: 'calc',
    route: 'calc',
    mode: 'invest',
    status: 'live',
  ),
  KitItem(
    id: 'photo',
    cat: 'image',
    route: 'photo',
    mode: 'bgcolor',
    status: 'live',
  ),
  KitItem(
    id: 'printsheet',
    cat: 'image',
    route: 'photo',
    mode: 'print',
    status: 'live',
  ),
  KitItem(
    id: 'beads',
    cat: 'image',
    route: 'beads',
    mode: 'pattern',
    status: 'live',
  ),
  KitItem(
    id: 'jsonfmt',
    cat: 'dev',
    route: 'devtool',
    mode: 'json',
    status: 'live',
  ),
  KitItem(
    id: 'base64',
    cat: 'dev',
    route: 'devtool',
    mode: 'base64',
    status: 'live',
  ),
  KitItem(
    id: 'urlcode',
    cat: 'dev',
    route: 'devtool',
    mode: 'url',
    status: 'live',
  ),
  KitItem(
    id: 'timestamp',
    cat: 'dev',
    route: 'devtool',
    mode: 'time',
    status: 'live',
  ),
  KitItem(
    id: 'cron',
    cat: 'dev',
    route: 'devtool',
    mode: 'cron',
    status: 'live',
  ),
  KitItem(
    id: 'colorconv',
    cat: 'dev',
    route: 'devtool',
    mode: 'color',
    status: 'live',
  ),
  KitItem(id: 'qr', cat: 'other', route: 'qrcode', mode: 'qr', status: 'live'),
  KitItem(
    id: 'kinship',
    cat: 'other',
    route: 'kinship',
    mode: 'kin',
    status: 'live',
  ),
  KitItem(
    id: 'lunar',
    cat: 'other',
    route: 'lunar',
    mode: 'lunar',
    status: 'live',
  ),
  KitItem(
    id: 'hash',
    cat: 'dev',
    route: 'devtool',
    mode: 'hash',
    status: 'live',
  ),
  KitItem(
    id: 'uuid',
    cat: 'dev',
    route: 'devtool',
    mode: 'uuid',
    status: 'live',
  ),
  KitItem(
    id: 'radix',
    cat: 'dev',
    route: 'devtool',
    mode: 'radix',
    status: 'live',
  ),
  KitItem(
    id: 'fullwidth',
    cat: 'dev',
    route: 'devtool',
    mode: 'fullwidth',
    status: 'live',
  ),
  KitItem(
    id: 'dedupe',
    cat: 'dev',
    route: 'devtool',
    mode: 'dedupe',
    status: 'live',
  ),
  KitItem(
    id: 'charcount',
    cat: 'dev',
    route: 'devtool',
    mode: 'charcount',
    status: 'live',
  ),
];

/// 找目录项（找不到 → null）。
KitItem? kitFindItem(String id) {
  for (final i in kitItems) {
    if (i.id == id) return i;
  }
  return null;
}

/// 某分类下的目录项。
List<KitItem> kitItemsOfCat(String catId) =>
    kitItems.where((KitItem i) => i.cat == catId).toList();

/// 目录项 Map 化（**注入文案后的列表**也走这里）。
List<Map<String, dynamic>> _kitAsMaps(Object? list) {
  if (list is! List) {
    return kitItems.map((KitItem i) => i.toMap()).toList();
  }
  return list
      .map(
        (dynamic e) => e is Map
            ? e.map((Object? k, Object? v) => MapEntry(k.toString(), v))
            : <String, dynamic>{},
      )
      .toList();
}

/// 搜索：**名称 / 说明 / 关键词**三处命中即算命中（不区分大小写）。
///
/// ⚠️ [list] 由页面注入文案后的目录项列表（**本层不含任何文案**）。
List<Map<String, dynamic>> kitSearchItems(
  Object? list,
  Object? q, [
  Object? catId,
]) {
  final src = _kitAsMaps(list);
  final s = (q == null ? '' : q.toString()).trim().toLowerCase();
  var out = src;
  final cat = catId?.toString();
  if (cat != null && cat.isNotEmpty && cat != 'all') {
    out = out.where((Map<String, dynamic> i) => i['cat'] == cat).toList();
  }
  if (s.isEmpty) return out;
  return out.where((Map<String, dynamic> i) {
    final kw = i['kw'];
    final parts = <String>[
      if (i['name'] != null) i['name'].toString(),
      if (i['desc'] != null) i['desc'].toString(),
      if (kw is List) ...kw.map((dynamic e) => e.toString()),
    ];
    final hay = parts.join(' ').toLowerCase();
    return hay.contains(s);
  }).toList();
}

/// 推荐区：**只推已上线的**（占位项不该出现在推荐位），最多 n 条。
List<Map<String, dynamic>> kitRecommendedItems(Object? list, Object? n) {
  final src = _kitAsMaps(list);
  final limit = n is num ? n.toInt() : 0;
  return src
      .where((Map<String, dynamic> i) => i['status'] == 'live')
      .take(limit == 0 ? 6 : limit)
      .toList();
}

// ============================================================================
// 1. 单位换算
// ============================================================================

/// 换算单位（`k` = 换算到基准单位的倍率）。
class KitUnit {
  /// 构造单位。
  const KitUnit(this.id, this.k);

  /// 单位 id。
  final String id;

  /// 倍率。
  final double k;
}

/// 一类单位（`base` = 基准单位 id）。
class KitUnitGroup {
  /// 构造单位组。
  const KitUnitGroup(this.base, this.items);

  /// 基准单位 id。
  final String base;

  /// 单位表。
  final List<KitUnit> items;
}

/// 换算表（基准：长度 m / 重量 kg / 面积 m2 / 体积 l / 存储 mb / 时间 s）。
const Map<String, KitUnitGroup> kitUnits = <String, KitUnitGroup>{
  'length': KitUnitGroup('m', <KitUnit>[
    KitUnit('mm', 0.001),
    KitUnit('cm', 0.01),
    KitUnit('m', 1),
    KitUnit('km', 1000),
    KitUnit('in', 0.0254),
    KitUnit('ft', 0.3048),
    KitUnit('li', 1 / 3),
    KitUnit('chi', 1 / 30),
  ]),
  'weight': KitUnitGroup('kg', <KitUnit>[
    KitUnit('g', 0.001),
    KitUnit('kg', 1),
    KitUnit('t', 1000),
    KitUnit('jin', 0.5),
    KitUnit('liang', 0.05),
    KitUnit('lb', 0.45359237),
    KitUnit('oz', 0.028349523125),
  ]),
  'area': KitUnitGroup('m2', <KitUnit>[
    KitUnit('mm2', 1e-6),
    KitUnit('cm2', 1e-4),
    KitUnit('m2', 1),
    KitUnit('km2', 1e6),
    KitUnit('mu', 2000 / 3),
    KitUnit('ft2', 0.09290304),
  ]),
  'volume': KitUnitGroup('l', <KitUnit>[
    KitUnit('ml', 0.001),
    KitUnit('l', 1),
    KitUnit('m3', 1000),
    KitUnit('gal', 3.785411784),
    KitUnit('cup', 0.2365882365),
  ]),
  'storage': KitUnitGroup('mb', <KitUnit>[
    KitUnit('b', 1 / 1048576),
    KitUnit('kb', 1 / 1024),
    KitUnit('mb', 1),
    KitUnit('gb', 1024),
    KitUnit('tb', 1048576),
  ]),
  'time': KitUnitGroup('s', <KitUnit>[
    KitUnit('ms', 0.001),
    KitUnit('s', 1),
    KitUnit('min', 60),
    KitUnit('h', 3600),
    KitUnit('d', 86400),
    KitUnit('wk', 604800),
  ]),
};

/// 全部单位分类。
List<String> kitUnitCats() => kitUnits.keys.toList();

/// 某分类下的某单位（找不到 → null）。
KitUnit? kitUnitOf(String catId, String unitId) {
  final g = kitUnits[catId];
  if (g == null) return null;
  for (final u in g.items) {
    if (u.id == unitId) return u;
  }
  return null;
}

/// 换算：**只做同类单位互换**（跨类不换算）。不可换算 → null。
double? kitConvert(Object? value, String fromCat, String fromId, String toId) {
  final n = coreJsNumber(value);
  if (!n.isFinite) return null;
  if (!kitUnits.containsKey(fromCat)) return null;
  final from = kitUnitOf(fromCat, fromId);
  final to = kitUnitOf(fromCat, toId);
  if (from == null || to == null) return null;
  return n * from.k / to.k;
}

/// 温度：摄氏 / 华氏 / 开尔文（**不是倍率**，必须单独算）。
double? kitConvertTemp(Object? celsius, String fromId, String toId) {
  final n = coreJsNumber(celsius);
  if (!n.isFinite) return null;
  var c = n;
  if (fromId == 'f') {
    c = (n - 32) * 5 / 9;
  } else if (fromId == 'k') {
    c = n - 273.15;
  } else if (fromId != 'c') {
    return null;
  }
  if (toId == 'f') return c * 9 / 5 + 32;
  if (toId == 'k') return c + 273.15;
  if (toId == 'c') return c;
  return null;
}

/// 展示用：保留 [digits] 位有效小数并去尾零（36.6 → `36.6`；0.5 → `0.5`）。
String kitFmtNum(Object? v, [Object? digits]) {
  final n = coreJsNumber(v);
  if (!n.isFinite) return '';
  final d = digits == null ? 4 : coreJsNumber(digits).toInt();
  var s = n.toStringAsFixed(d);
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    s = s.replaceFirst(RegExp(r'\.$'), '');
  }
  return s;
}

/// 温度结果保留 1 位。
String kitFmtTemp(Object? v) => kitFmtNum(v, 1);

// ============================================================================
// 2. BMI（中国成人标准 WS/T 428-2013）
// ============================================================================

/// 身高输入下限（cm）。
const int kitBmiMinCm = 30;

/// 身高输入上限（cm）。
const int kitBmiMaxCm = 250;

/// 体重输入下限（kg）。
const int kitBmiMinKg = 2;

/// 体重输入上限（kg）。
const int kitBmiMaxKg = 300;

/// BMI 值（越界 → null；**不就近取整**）。
double? kitCalcBMI(Object? kg, Object? cm) {
  final w = coreJsNumber(kg);
  final h = coreJsNumber(cm);
  if (!w.isFinite || !h.isFinite) return null;
  if (h < kitBmiMinCm || h > kitBmiMaxCm) return null;
  if (w < kitBmiMinKg || w > kitBmiMaxKg) return null;
  return w / math.pow(h / 100, 2);
}

/// BMI 分级（<18.5 / [18.5,24) / [24,28) / >=28）。
Map<String, dynamic>? kitBmiLevel(Object? bmi) {
  final v = coreJsNumber(bmi);
  if (!v.isFinite) return null;
  if (v < 18.5) {
    return <String, dynamic>{'key': 'light', 'range': 'BMI < 18.5'};
  }
  if (v < 24.0) {
    return <String, dynamic>{'key': 'normal', 'range': '18.5 ≤ BMI < 24.0'};
  }
  if (v < 28.0) {
    return <String, dynamic>{'key': 'heavy', 'range': '24.0 ≤ BMI < 28.0'};
  }
  return <String, dynamic>{'key': 'obese', 'range': 'BMI ≥ 28.0'};
}

// ============================================================================
// 3. 日期间隔（自然日；工作日只算周一~周五）
// ============================================================================

/// 把 `YYYY-MM-DD` 解析成「本地零点」（非法日历日 → null）。
DateTime? kitParseYmd(Object? s) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$')
      .firstMatch(s == null ? '' : s.toString());
  if (m == null) return null;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!);
  final dt = DateTime(y, mo, d);
  if (dt.year != y || dt.month != mo || dt.day != d) return null;
  return dt;
}

/// DateTime → `YYYY-MM-DD`。
String kitYmd(DateTime d) {
  String p(int n) => n < 10 ? '0$n' : '$n';
  return '${d.year}-${p(d.month)}-${p(d.day)}';
}

/// 按年月日取天序号，避免时区和夏令时改变相邻自然日的间隔。
int kitDayIndex(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;

/// 相差天数口径：**结束日 − 开始日**（不含开始日，含结束日）。
Map<String, dynamic>? kitDateDiff(Object? startStr, Object? endStr) {
  final a = kitParseYmd(startStr);
  final b = kitParseYmd(endStr);
  if (a == null || b == null) return null;
  final days = kitDayIndex(b) - kitDayIndex(a);
  // 与自然日一致，按公历星期计数，不受本地时区跳日影响。
  final weeks = days > 0 ? days ~/ 7 : 0;
  var workdays = weeks * 5;
  for (var i = 0; i < days - weeks * 7; i++) {
    if ((a.weekday + i) % 7 < 5) workdays++;
  }
  return <String, dynamic>{
    'days': days,
    'workdays': days > 0 ? workdays : 0,
    'sign': days < 0 ? -1 : (days > 0 ? 1 : 0),
  };
}

/// 距今天数（今天 = 0）。
int? kitDaysFromToday(Object? todayStr, Object? targetStr) {
  final a = kitParseYmd(todayStr);
  final b = kitParseYmd(targetStr);
  if (a == null || b == null) return null;
  return kitDayIndex(b) - kitDayIndex(a);
}

/// 生日还有多少天（跨年自动处理；2/29 落到非闰年 → 退回 2/28）。
int? kitDaysToBirthday(Object? todayStr, Object? bmdStr) {
  final t = kitParseYmd(todayStr);
  final b = kitParseYmd(bmdStr);
  if (t == null || b == null) return null;
  DateTime? mk(int baseYear, int m, int d) {
    final x = DateTime(baseYear, m, d);
    if (x.month != m) return null; // 2/29 落到非闰年 → 退回 2/28
    return x;
  }

  var next = mk(t.year, b.month, b.day);
  next ??= DateTime(t.year, b.month, 28);
  if (kitDayIndex(next) < kitDayIndex(t)) {
    final y = t.year + 1;
    var n2 = mk(y, b.month, b.day);
    n2 ??= DateTime(y, b.month, 28);
    next = n2;
  }
  return kitDayIndex(next) - kitDayIndex(t);
}

// ============================================================================
// 4. 选择困难（同种子同结果，可复现）
// ============================================================================

/// 候选上限（F05 输入表：候选列表 ≤ 20 个）。
const int kitMaxPickCandidates = 20;

/// JS `Math.imul` 的**无符号** 32 位结果。
int kitImulU(int a, int b) =>
    ((BigInt.from(a) * BigInt.from(b)) & BigInt.from(0xFFFFFFFF)).toInt();

/// JS `>>> 0`（ToUint32）。
int kitUint32(num x) =>
    (BigInt.from(x.toInt()) & BigInt.from(0xFFFFFFFF)).toInt();

/// 字符串 → 32 位种子（FNV-1a 变体）。
int kitSeedOf(Object? str) {
  var h = 2166136261;
  final s = str == null ? '' : str.toString();
  for (var i = 0; i < s.length; i++) {
    h ^= s.codeUnitAt(i);
    h = kitImulU(h, 16777619);
  }
  return kitUint32(h);
}

/// 线性同余：seed → [0,1)。
double kitRand01(int seed) {
  var x = kitUint32(seed);
  if (x == 0) x = 1;
  x = kitUint32(kitImulU(x, 1103515245) + 12345);
  return x / 4294967296;
}

/// 候选去重（**保序**）。
List<dynamic> kitUniqItems(Object? items) {
  final uniq = <dynamic>[];
  final seen = <String, bool>{};
  if (items is! List) return uniq;
  for (final x in items) {
    final k = x.toString();
    if (!seen.containsKey(k)) {
      seen[k] = true;
      uniq.add(x);
    }
  }
  return uniq;
}

/// 从候选项里挑一个：**同候选序列 + 同种子 → 同结果**。
Map<String, dynamic>? kitPickBySeed(Object? items, Object? seed) {
  final uniq = kitUniqItems(items);
  if (uniq.isEmpty) return null;
  final s = seed is num ? kitUint32(seed) : kitSeedOf(seed);
  final idx = (kitRand01(s) * uniq.length).floor() % uniq.length;
  return <String, dynamic>{
    'item': uniq[idx],
    'index': idx,
    'total': uniq.length,
    'seed': s,
  };
}

/// LCG 常数（与 [kitRand01] 一致）。
const int kitLcgA = 1103515245;

/// LCG 常数（增量）。
const int kitLcgC = 12345;

/// LCG 模数（2^32）。
const int kitLcgM = 4294967296;

/// `LCG_A` 的模逆（Newton 迭代）。
final int kitLcgAInv = _kitLcgAInv();

int _kitLcgAInv() {
  var x = 1;
  for (var i = 0; i < 6; i++) {
    final raw = kitImulU(kitLcgA, x);
    final signed = raw >= 0x80000000 ? raw - 0x100000000 : raw;
    x = kitImulU(x, (2 - signed) & 0xFFFFFFFF);
  }
  return kitUint32(x);
}

/// LCG 前进一步（x → a·x + c mod 2³²）。
int kitLcgNext(int x) => kitUint32(kitImulU(x, kitLcgA) + kitLcgC);

/// LCG 的逆（y → 唯一的 x 使 LCG(x) === y）。
int kitLcgInv(int y) =>
    kitUint32(kitImulU((y - kitLcgC) & 0xFFFFFFFF, kitLcgAInv));

/// MurmurHash3 finalizer（种子混合器）。
int kitFmix32(int h0) {
  var h = kitUint32(h0);
  h ^= h >> 16;
  h = kitImulU(h, 0x85ebca6b);
  h ^= h >> 13;
  h = kitImulU(h, 0xc2b2ae35);
  h ^= h >> 16;
  return kitUint32(h);
}

/// 造一个「落在第 j 桶」的种子。
int? kitSeedForIndex(int n, int j, int mix) {
  final start = (j * kitLcgM / n).floor();
  final end = ((j + 1) * kitLcgM / n).floor();
  final width = end - start;
  if (width <= 0) return null;
  final v0 = kitUint32(start + (kitRand01(mix) * width).floor());
  for (var k = 0; k < 64; k++) {
    final v = kitUint32(v0 + k);
    if (v < start || v >= end) break;
    final s = kitLcgInv(v);
    if (s != 0) return s;
  }
  // ⚠️ **兜底**：从桶首再顺扫一遍。
  for (var v = start; v < end && v < start + 64; v++) {
    final s = kitLcgInv(v);
    if (s != 0) return s;
  }
  return null;
}

/// 「换一个」：**保证换得掉**，且新种子填回去能复现同一项。
Map<String, dynamic>? kitPickNext(Object? items, Object? seed, Object? index) {
  final uniq = kitUniqItems(items);
  final n = uniq.length;
  if (n < 2) return null;
  final s = seed is num ? kitUint32(seed) : kitSeedOf(seed);
  final int cur;
  if (index is num && index >= 0 && index < n) {
    cur = index.toInt();
  } else {
    cur = kitPickBySeed(uniq, s)!['index']! as int;
  }
  final off = (kitRand01(kitFmix32(s)) * (n - 1)).floor();
  final next = (cur + 1 + off) % n;
  final s2 = kitSeedForIndex(n, next, kitFmix32(kitUint32(s ^ 0x9E3779B9)));
  return <String, dynamic>{
    'item': uniq[next],
    'index': next,
    'total': n,
    'seed': s2,
  };
}

/// 候选项管线：**去重 → 上限裁剪**。
Map<String, dynamic> kitPrepareCandidates(Object? raw) {
  final uniq = kitUniqItems(raw);
  final capped = uniq.length > kitMaxPickCandidates;
  return <String, dynamic>{
    'items': capped ? uniq.sublist(0, kitMaxPickCandidates) : uniq,
    'total': uniq.length,
    'capped': capped,
  };
}

/// 种子输入框的解析（界面输入的是**十进制无符号 32 位整数**）。
Map<String, dynamic> kitParseSeed(Object? text) {
  final s = (text == null ? '' : text.toString()).trim();
  if (s.isEmpty) {
    return <String, dynamic>{'ok': true, 'empty': true, 'seed': 0};
  }
  if (!RegExp(r'^[0-9]+$').hasMatch(s)) {
    return <String, dynamic>{'ok': false, 'empty': false, 'seed': 0};
  }
  final n = double.tryParse(s);
  if (n == null || !n.isFinite || !(n >= 0) || n % 1 != 0 || n > 4294967295) {
    return <String, dynamic>{'ok': false, 'empty': false, 'seed': 0};
  }
  return <String, dynamic>{'ok': true, 'empty': false, 'seed': n.toInt()};
}

// ============================================================================
// 5. 日常计算器（房贷 / 复利定投）
// ============================================================================

/// 房贷年限下限。
const int kitMortgageMinYears = 1;

/// 房贷年限上限。
const int kitMortgageMaxYears = 50;

/// 房贷年化利率上限（%）。
const int kitMortgageMaxRate = 30;

/// 定投年限上限。
const int kitInvestMaxYears = 60;

/// 定投年化收益率上限（%）。
const int kitInvestMaxRate = 50;

/// 每月投入上限沿用单笔支出的金额上限（元）。
const double kitInvestMaxMonthly = ledgerMaxFen / 100;

/// 表单与聊天共用的金额限制说明。
const String kitInvestAmountError = '每月定投金额须在 0 到 $kitInvestMaxMonthly 元之间。';

/// 取输入字段并按 JS `Number()` 语义数值化（**缺字段 → NaN**，照搬 `undefined`）。
double _kitField(Map<String, dynamic>? o, String key) {
  if (o == null) return 0;
  if (!o.containsKey(key)) return double.nan;
  return coreJsNumber(o[key]);
}

/// 房贷方案（等额本息 / 等额本金）。
Map<String, dynamic>? kitMortgagePlan(Map<String, dynamic>? o) {
  final p = _kitField(o, 'principal');
  final y = _kitField(o, 'years');
  final rate = _kitField(o, 'annualRate');
  if (!p.isFinite || !y.isFinite || !rate.isFinite) return null;
  if (p <= 0 || y < kitMortgageMinYears || y > kitMortgageMaxYears) return null;
  if (rate < 0 || rate > kitMortgageMaxRate) return null;
  final n = coreJsRound(y * 12);
  final i = rate / 100 / 12;
  final method = (o != null && o['method'] == 'principal')
      ? 'principal'
      : 'equal';
  final schedule = <Map<String, dynamic>>[];
  if (method == 'equal') {
    // 极小利率下 (1 + i)^n - 1 会丢失精度甚至为零，改用每期现值之和。
    final double monthly;
    if (i < 1e-6) {
      var factor = 0.0;
      for (var k = 0; k < n; k++) {
        factor = (factor + 1) / (1 + i);
      }
      monthly = p / factor;
    } else {
      final growth = math.pow(1 + i, n);
      monthly = p * i * growth / (growth - 1);
    }
    var remain = p;
    for (var k = 1; k <= n; k++) {
      final interest = remain * i;
      // ⚠️ **末期把尾差一次结清**
      final pay = (k == n) ? (remain + interest) : monthly;
      final principalPay = pay - interest;
      remain -= principalPay;
      schedule.add(<String, dynamic>{
        'm': k,
        'pay': pay,
        'principal': principalPay,
        'interest': interest,
      });
    }
  } else {
    final base = p / n;
    var remain = p;
    for (var k = 1; k <= n; k++) {
      final interest = remain * i;
      final pay = base + interest;
      remain -= base;
      schedule.add(<String, dynamic>{
        'm': k,
        'pay': pay,
        'principal': base,
        'interest': interest,
      });
    }
  }
  var totalPay = 0.0;
  var totalInterest = 0.0;
  for (final s in schedule) {
    totalPay += s['pay']! as double;
    totalInterest += s['interest']! as double;
  }
  if (!totalPay.isFinite || !totalInterest.isFinite) return null;
  return <String, dynamic>{
    'months': n,
    'method': method,
    'first': schedule.first['pay'],
    'last': schedule.last['pay'],
    'totalPay': totalPay,
    'totalInterest': totalInterest,
    'schedule': schedule,
  };
}

/// 年限折算月数后四舍五入，最少一期。非法或不足一期时返回 null。
int? kitInvestMonths(double years) {
  if (!years.isFinite || years <= 0 || years > kitInvestMaxYears) return null;
  final months = coreJsRound(years * 12);
  return months > 0 ? months : null;
}

/// 复利定投：每月固定投入，按年化收益率复利（**期末投入**口径）。
Map<String, dynamic>? kitInvestPlan(Map<String, dynamic>? o) {
  final m = _kitField(o, 'monthly');
  final y = _kitField(o, 'years');
  final r = _kitField(o, 'annualRate');
  final n = kitInvestMonths(y);
  if (n == null ||
      !m.isFinite ||
      m < 0 ||
      m > kitInvestMaxMonthly ||
      !r.isFinite ||
      r < 0 ||
      r > kitInvestMaxRate) {
    return null;
  }
  // ⚠️ **几何月率**（(1+r)^(1/12) − 1），不是 r/12 的线性近似。
  final i = math.pow(1 + r / 100, 1 / 12) - 1;
  var value = 0.0;
  var contributed = 0.0;
  final yearly = <Map<String, dynamic>>[];
  for (var k = 1; k <= n; k++) {
    value = value * (1 + i) + m; // 先计息、后投入
    contributed += m;
    if (!value.isFinite || !contributed.isFinite) return null;
    if (k % 12 == 0) {
      yearly.add(<String, dynamic>{
        'year': k / 12,
        'value': value,
        'contributed': contributed,
      });
    }
  }
  return <String, dynamic>{
    'months': n,
    'future': value,
    'principal': contributed,
    'interest': value - contributed,
    'yearly': yearly,
  };
}

/// 目标倒推：想在 N 年后有 X 元，每月要存多少（**定投的反函数**）。
Map<String, dynamic>? kitInvestTarget(Map<String, dynamic>? o) {
  final target = _kitField(o, 'target');
  final y = _kitField(o, 'years');
  final r = _kitField(o, 'annualRate');
  final n = kitInvestMonths(y);
  if (n == null ||
      !target.isFinite ||
      target <= 0 ||
      !r.isFinite ||
      r < 0 ||
      r > kitInvestMaxRate) {
    return null;
  }
  final i = math.pow(1 + r / 100, 1 / 12) - 1;
  final factor = i == 0 ? n.toDouble() : (math.pow(1 + i, n) - 1) / i;
  if (!factor.isFinite || factor <= 0) return null;
  final monthly = target / factor;
  if (!monthly.isFinite || monthly > kitInvestMaxMonthly) return null;
  return <String, dynamic>{'months': n, 'monthly': monthly, 'target': target};
}
