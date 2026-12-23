// ============================================================================
// core_logic/core/ —— L1 移植层：`core.js`（1145 行 / 60 导出）→ Dart
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.2「模块映射表」首行
//       + §2.3「测试护栏迁移方案」。
//
// 【移植纪律】（§2.1 定夺：移植 Dart，不嵌 QuickJS）
//   · 本包**纯 Dart、零 Flutter 依赖** → 可被 `flutter test` 与纯 Dart test 双跑；
//   · 本包**不碰存储与网络**：提醒扫描的**落盘**改经 storage 层接口注入；
//   · 原 JS 实现是**权威**：Dart 输出必须与金样本**逐值一致**，
//     不一致即移植缺陷（**不是改 fixture 凑绿**，quality 纪律）。
//
// 【映射来源】tool/l1_golden/source/utils/core.js（历史业务规则兼容快照）
// 【护栏】tool/l1_golden/fixtures/core.json ⇄ test/l1_golden/
//
// 【数据形态】原 JS 用「平面对象 + 动态键」表达库与条目；移植**保持同一形态**
//   （`Map<String, dynamic>`）—— 这是**逐值一致**的前提：换成强类型模型会引入
//   「哪些键存在 / 键值类型」的二次语义，与金样本的「逐值」口径冲突。
// ============================================================================

/// 一条记录（物品 / 分类 / 账目 / 体重记录等）的通用形态。
typedef CoreRecord = Map<String, dynamic>;

/// 全库对象形态。
typedef CoreDb = Map<String, dynamic>;

/// 时钟钩子（金样本对照用；默认取系统当前时刻）。
///
/// 原 JS 直接 `new Date()` / `Date.now()`；移植后**唯一**的时间来源是本钩子，
/// 金样本对照时两侧注入**同一固定时刻** → 输出逐值可比。
DateTime Function() coreNow = DateTime.now;

/// 一天毫秒数（照搬 `DAY_MS`）。
const int coreDayMs = 86400000;

/// 「保质期建议」的最长有效期（毫秒；照搬 `SUGGEST_MAX_AGE` = 30 天）。
const int coreSuggestMaxAge = 30 * 86400000;

/// 提醒阈值的合法闭集（照搬 `storage.js` 的 `THRESHOLD_SET`）。
const List<int> coreThresholdSet = <int>[3, 7, 15, 30];

/// 识别通道错误分类闭集（照搬 `AI_ERROR_KINDS`）。
const List<String> coreAiErrorKinds = <String>[
  'no_key',
  'domain_blocked',
  'network',
  'auth',
  'rate_limit',
  'server',
  'client',
  'bad_response',
  'upstream',
  'no_image',
  'unknown',
];

/// 中文数字 → 阿拉伯数字（照搬 `CN_DIGIT`）。
const Map<String, int> coreCnDigit = <String, int>{
  '零': 0,
  '〇': 0,
  '一': 1,
  '二': 2,
  '两': 2,
  '三': 3,
  '四': 4,
  '五': 5,
  '六': 6,
  '七': 7,
  '八': 8,
  '九': 9,
};

/// 工具注册表（照搬 `TOOLS`；D-187 后**不含**「默认工具」字段）。
const List<Map<String, dynamic>> coreTools = <Map<String, dynamic>>[
  <String, dynamic>{
    'id': 'expiry',
    'name': '保质期管家',
    'desc': '记下家里东西的到期日，之后自动帮你倒计时',
    'status': 'live',
    'page': '/pages/home/index',
  },
  <String, dynamic>{
    'id': 'ledger',
    'name': '记账',
    'desc': '随手记一笔，月底知道钱都去哪了',
    'status': 'live',
    'page': '/pages/ledger/index',
    'multi': true,
  },
  <String, dynamic>{
    'id': 'todo',
    'name': '待办',
    'desc': '记下要做的事，打开就知道今天该做什么',
    'status': 'live',
    'page': '/pages/todo/index',
    'multi': true,
  },
];

// ---------------------------------------------------------------------------
// 默认值（照搬 `DEFAULTS`）
// ---------------------------------------------------------------------------

/// 默认分类（照搬 `DEFAULTS.categories`）。
const List<Map<String, dynamic>> coreDefaultCategories = <Map<String, dynamic>>[
  <String, dynamic>{'id': 'c_cos', 'name': '化妆品', 'def': true, 'order': 1},
  <String, dynamic>{'id': 'c_food', 'name': '食品', 'def': true, 'order': 2},
  <String, dynamic>{'id': 'c_med', 'name': '药品', 'def': true, 'order': 3},
];

/// 默认体重工具设置（照搬 `DEFAULTS.weightSettings`）。
const Map<String, dynamic> coreDefaultWeightSettings = <String, dynamic>{
  'unit': 'kg',
  'heightCm': null,
  'targetWeightG': null,
  'targetDate': '',
  'onboarded': false,
};

/// 默认库对象（**每次调用返回新副本**，避免共享引用污染全局默认值）。
///
/// 照搬 `DEFAULTS`（schemaVersion = 5 / 14 键）。
Map<String, dynamic> coreDefaults() => <String, dynamic>{
  'schemaVersion': 5,
  'threshold': 7,
  'notify': true,
  'dnd': false,
  'analytics': true,
  'continuousMode': true,
  'categories': coreDefaultCategories
      .map((Map<String, dynamic> c) => Map<String, dynamic>.from(c))
      .toList(),
  'items': <dynamic>[],
  'weights': <dynamic>[],
  'weightSettings': Map<String, dynamic>.from(coreDefaultWeightSettings),
  'ledgerEntries': <dynamic>[],
};

// ---------------------------------------------------------------------------
// 全局库状态（照搬 `core.js` 的模块级 `DB`）
// ---------------------------------------------------------------------------

CoreDb? _db;

/// 取当前库对象（照搬 `getDB`；未装载时为 null）。
CoreDb? getDB() => _db;

/// 设置当前库对象（照搬 `setDB`）。
void setDB(CoreDb? value) {
  _db = value;
}

// ---------------------------------------------------------------------------
// 基础工具
// ---------------------------------------------------------------------------

/// 两位补零（照搬 `pad`）。
String corePad(num n) => n.toString().padLeft(2, '0');

/// 日期 → `YYYY-MM-DD`（照搬 `toISO`；**本地时区**）。
///
/// [d] 为 null 时照搬 JS `Invalid Date` 的 `toISO` 结果（`"NaN-NaN-NaN"`）。
String coreToIso(DateTime? d) {
  if (d == null) return 'NaN-NaN-NaN';
  return '${d.year}-${corePad(d.month)}-${corePad(d.day)}';
}

/// `YYYY-MM-DD` → 日期（照搬 `fromISO`）。
///
/// ⚠️ 与 JS 一致：非法日历日**滚进**下一月（`2026-02-30` → 2026-03-02）——
///   这正是原实现「严格日历日校验」（`isRealCalendarDate`）存在的原因。
DateTime? coreFromIso(String s) {
  final parts = s.split('-');
  if (parts.length < 3) return null;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(y, m, d);
}

/// 设备本地「今天」（零点）（照搬 `today`）。
DateTime coreToday() {
  final now = coreNow();
  return DateTime(now.year, now.month, now.day);
}

/// 加天数（照搬 `addDays`）。
DateTime coreAddDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

/// 从已按日期升序排列的体重或睡眠记录中取最近若干自然日，含今天。
List<CoreRecord> trendRange(
  List<CoreRecord> ordered,
  int? days,
  String? today,
) {
  if (days == null || today == null || today.isEmpty) return ordered;
  final end = coreFromIso(today);
  if (end == null) return ordered;
  final from = coreToIso(coreAddDays(end, 1 - days));
  var first = 0;
  var last = ordered.length;
  while (first < last) {
    final mid = (first + last) ~/ 2;
    final date = (ordered[mid]['date'] ?? '').toString();
    if (date.compareTo(from) < 0) {
      first = mid + 1;
    } else {
      last = mid;
    }
  }
  return ordered.sublist(first);
}

/// 两个日期之间的天数（照搬 `daysBetween`；**四舍五入**，容忍夏令时）。
int coreDaysBetween(DateTime a, DateTime b) {
  final from = coreFromIso(coreToIso(a));
  final to = coreFromIso(coreToIso(b));
  if (from == null || to == null) return 0;
  return coreJsRound(to.difference(from).inMilliseconds / coreDayMs);
}

/// 加月份（月末对齐；照搬 `addMonths`）。
DateTime coreAddMonths(DateTime d, int m) {
  final first = DateTime(d.year, d.month + m, 1);
  final last = DateTime(first.year, first.month + 1, 0).day;
  return DateTime(first.year, first.month, d.day < last ? d.day : last);
}

/// 加年份（闰日夹取；照搬 `addYears`）。
DateTime coreAddYears(DateTime d, int y) {
  final first = DateTime(d.year + y, d.month, 1);
  final last = DateTime(first.year, first.month + 1, 0).day;
  return DateTime(first.year, first.month, d.day < last ? d.day : last);
}

/// JS `Math.round` 语义（**半值朝 +∞**；与 Dart `double.round()` 在负半值上不同）。
int coreJsRound(num x) => (x + 0.5).floor();

/// JS 数字 → 字符串语义（`String(6.0)` → `"6"`；整数 double 不带 `.0`）。
String coreJsNumberToString(num value) {
  if (value is int) return value.toString();
  if (value.isNaN || value.isInfinite) return 'NaN';
  if (value == value.roundToDouble() && value.abs() < 1e21) {
    return value.toInt().toString();
  }
  return value.toString();
}

/// JS `Number(x)` 语义（照搬隐式数值化）。
///
/// 覆盖本仓 L1 实际用到的形态：`null`→0、`true/false`→1/0、字符串（去空白；
/// 空串→0；十进制/指数；`0x` 十六进制）、数组（空→0；单元素→元素值）、对象→NaN。
double coreJsNumber(Object? value) {
  if (value == null) return 0;
  if (value is bool) return value ? 1 : 0;
  if (value is num) return value.toDouble();
  if (value is String) {
    final s = value.trim();
    if (s.isEmpty) return 0;
    final hex = RegExp(r'^0[xX][0-9a-fA-F]+$').firstMatch(s);
    if (hex != null) {
      return int.parse(hex.group(0)!.substring(2), radix: 16).toDouble();
    }
    return double.tryParse(s) ?? double.nan;
  }
  if (value is List) {
    if (value.isEmpty) return 0;
    if (value.length == 1) return coreJsNumber(value.first);
    return double.nan;
  }
  return double.nan;
}

/// 年月日是否为真实存在的日历日（照搬 `isRealCalendarDate`；原实现未导出）。
bool coreIsRealCalendarDate(int y, int mo, int da) {
  if (mo < 1 || mo > 12 || da < 1) return false;
  final last = DateTime(y, mo + 1, 0).day;
  return da <= last;
}

// ---------------------------------------------------------------------------
// 到期日计算
// ---------------------------------------------------------------------------

/// 按保质期单位计算到期日（月末对齐；照搬 `calcExpiry`）。
///
/// ⚠️ **一律先转数字**（原 r36 防御）：`value` 可能是字符串（语音抽取路径），
///   不转数字会触发 `getMonth() + "1"` 的**字符串拼接** → 到期日静默算错。
DateTime? coreCalcExpiry(String prodIso, Object? value, String unit) {
  final n = coreJsNumber(value);
  if (!n.isFinite || n <= 0) return null;
  final d = coreFromIso(prodIso);
  if (d == null) return null;
  DateTime r;
  if (unit == 'y') {
    r = coreAddYears(d, n.toInt());
  } else if (unit == 'm') {
    r = coreAddMonths(d, n.toInt());
  } else {
    r = coreAddDays(d, n.toInt());
  }
  return r;
}

/// 开封后可用至（照搬 `calcOpenExpiry`；仅支持「月」）。
DateTime? coreCalcOpenExpiry(String? openIso, Object? months) {
  final n = coreJsNumber(months);
  if (openIso == null || openIso.isEmpty || !n.isFinite || n <= 0) return null;
  final d = coreFromIso(openIso);
  if (d == null) return null;
  return coreAddMonths(d, n.toInt());
}

/// 统一取开封后可用至（支持「月」与「天」；照搬 `openExpiryOf`）。
DateTime? coreOpenExpiryOf(CoreRecord item) {
  final openDate = item['openDate'];
  if (openDate == null) return null;
  final date = openDate is String ? openDate : openDate.toString();
  if (date.isEmpty) return null;
  final n = coreJsNumber(item['openVal'] ?? 0);
  if (n == 0 || !n.isFinite || n <= 0) return null;
  final unit = item['openUnit'];
  if (unit == 'd') {
    final d = coreFromIso(date);
    return d == null ? null : coreAddDays(d, n.toInt());
  }
  return coreCalcOpenExpiry(date, n);
}

/// 直填到期日的合法性判读（照搬 `validDirectExpiry`；不合法返回 null）。
DateTime? coreValidDirectExpiry(Object? s) {
  if (s is! String) return null;
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s)!;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final da = int.parse(m.group(3)!);
  if (!coreIsRealCalendarDate(y, mo, da)) return null;
  if (y < 1900 || y > 9999) return null;
  return coreFromIso(s);
}

/// 最终到期日 = min(生产日期+保质期, 开封后可用至, 直填到期日)（照搬 `effectiveExpiry`）。
///
/// 返回 `{date: DateTime, source: 'shelf'|'direct'|'open'}`；并列时优先级 **open > direct > shelf**。
Map<String, dynamic>? coreEffectiveExpiry(CoreRecord item) {
  final prod = item['prod'];
  final shelfUnit = item['shelfUnit'];
  final shelf = (prod is String && prod.isNotEmpty)
      ? coreCalcExpiry(
          prod,
          coreJsNumber(item['shelfVal'] ?? 0),
          shelfUnit is String && shelfUnit.isNotEmpty ? shelfUnit : 'd',
        )
      : null;
  final open = coreOpenExpiryOf(item);
  final direct = coreValidDirectExpiry(item['directExpiry']);

  DateTime? date;
  var source = '';
  if (shelf != null) {
    date = shelf;
    source = 'shelf';
  }
  if (direct != null && (date == null || !direct.isAfter(date))) {
    date = direct;
    source = 'direct';
  }
  if (open != null && (date == null || !open.isAfter(date))) {
    date = open;
    source = 'open';
  }
  if (date == null) return null;
  return <String, dynamic>{'date': date, 'source': source};
}

/// 状态判定（照搬 `statusOf`）。
String coreStatusOf(int days, int threshold) {
  if (days < 0) return 'expired';
  if (days <= threshold) return 'expiring';
  return 'normal';
}

/// 提醒档位（照搬 `reachedBuckets`；**区间**判据，最紧迫在前）。
List<String> coreReachedBuckets(int days, int threshold) {
  final list = <String>[];
  if (days < 0) {
    list.add('E');
    return list;
  }
  if (days <= 0) list.add('0');
  if (days <= 1) list.add('1');
  if (days <= 3) list.add('3');
  if (days <= threshold) list.add('T$threshold');
  return list;
}

/// 当前档位 = 最紧迫的已到达档位（照搬 `alertBucket`；空串 = 未到任何档位）。
String coreAlertBucket(int days, int threshold) {
  final list = coreReachedBuckets(days, threshold);
  return list.isEmpty ? '' : list.first;
}

/// 位集合判读（照搬 `hasBit`；**必须用分隔符集合匹配**，不能用子串匹配）。
bool coreHasBit(Object? bits, String ch) {
  if (bits == null) return false;
  final s = bits is String ? bits : bits.toString();
  if (s.isEmpty) return false;
  return s.split('|').contains(ch);
}

/// 往位集合追加一个位（幂等；照搬 `addBit`）。
String coreAddBit(Object? bits, String ch) {
  final s = bits == null ? '' : (bits is String ? bits : bits.toString());
  if (coreHasBit(s, ch)) return s;
  return s.isEmpty ? ch : '$s|$ch';
}

/// 剩余天数的呈现文案（照搬 `fmtRemain`）。
String coreFmtRemain(int? days) {
  if (days == null) return '日期无效';
  if (days < 0) return '已过期 ${days.abs()} 天';
  if (days == 0) return '今天到期';
  if (days >= 365) {
    final y = days ~/ 365;
    final r = days % 365;
    return r != 0 ? '$y 年 $r 天' : '$y 年';
  }
  return '$days 天';
}

/// 保质期文案（照搬 `fmtShelf`）。
String coreFmtShelf(Object? v, Object? u) {
  final unit = u is String ? u : '';
  final text = v is num ? coreJsNumberToString(v) : '$v';
  if (unit == 'y') return '$text 年';
  if (unit == 'm') return '$text 月';
  return '$text 天';
}

// ---------------------------------------------------------------------------
// 组判据
// ---------------------------------------------------------------------------

/// 组完整判据（照搬 `groupComplete`；正整数）。
bool coreGroupComplete(Object? dateStr, Object? val) {
  if (dateStr == null) return false;
  if (dateStr is String && dateStr.isEmpty) return false;
  final n = coreJsNumber(val);
  return n.isFinite && n == n.roundToDouble() && n > 0;
}

/// 半组判据辅助：字段是否携带信息（照搬 `groupHasValue`）。
bool coreGroupHasValue(Object? val) {
  if (val == null) return false;
  if (val is String && val.isEmpty) return false;
  final n = coreJsNumber(val);
  return n.isFinite && n > 0;
}

/// 是否为「半组」（照搬 `isHalfGroup`；语义歧义必须拒绝）。
bool coreIsHalfGroup(CoreRecord it) {
  final shelfHasDate = (it['prod'] ?? '').toString() != '';
  final shelfHasVal = coreGroupHasValue(it['shelfVal']);
  final shelfHalf =
      !coreGroupComplete(it['prod'], it['shelfVal']) &&
      (shelfHasDate || shelfHasVal);
  final openHasDate = (it['openDate'] ?? '').toString() != '';
  final openHasVal = coreGroupHasValue(it['openVal']);
  final openHalf =
      !coreGroupComplete(it['openDate'], it['openVal']) &&
      (openHasDate || openHasVal);
  return shelfHalf || openHalf;
}

// ---------------------------------------------------------------------------
// 中文数字与日期
// ---------------------------------------------------------------------------

/// 中文数字 → 阿拉伯数字（照搬 `cnToNum`；逐位读 + 算术读 + 千百位）。
int? coreCnToNum(Object? s) {
  if (s == null) return null;
  final str = s.toString().trim();
  if (str.isEmpty) return null;
  if (RegExp(r'^[0-9]+$').hasMatch(str)) return int.tryParse(str);

  // ① 千 / 百位：「二千零二十六」→ 2026
  if (RegExp(r'[千百]').hasMatch(str)) {
    if (!RegExp(r'^[零〇一二三四五六七八九两百千万十]+$').hasMatch(str)) return null;
    var total = 0;
    var section = 0;
    var num = 0;
    for (final ch in str.split('')) {
      if (ch == '零' || ch == '〇') {
        num = 0;
        continue;
      }
      if (ch == '十' || ch == '百' || ch == '千') {
        final unit = ch == '十' ? 10 : (ch == '百' ? 100 : 1000);
        section += (num != 0 || unit == 10 ? num : 0) * unit;
        num = 0;
        if (ch == '千') {
          total += section;
          section = 0;
        }
        continue;
      }
      final d = coreCnDigit[ch];
      if (d == null) return null;
      num = d;
    }
    return total + section + num;
  }

  // ② 逐位读（年份）：「二零二六」→ 2026
  if (RegExp(r'^[零〇一二三四五六七八九两]+$').hasMatch(str)) {
    final out = StringBuffer();
    for (final ch in str.split('')) {
      out.write(ch == '两' ? '2' : coreCnDigit[ch].toString());
    }
    return int.tryParse(out.toString());
  }

  final i = str.indexOf('十');
  if (i >= 0) {
    final tens = i == 0 ? 1 : coreCnDigit[str[i - 1]];
    final ones = i == str.length - 1 ? 0 : coreCnDigit[str[i + 1]];
    if (tens == null || ones == null) return null;
    return tens * 10 + ones;
  }
  return null;
}

/// 中文数字日期 → `YYYY-MM-DD`（照搬 `isoFromCn`；**不合法返回空串**）。
String coreIsoFromCn(Object? ys, Object? ms, Object? ds) {
  var y = coreCnToNum(ys);
  final mo = coreCnToNum(ms);
  final da = coreCnToNum(ds);
  if (y == null || mo == null || da == null) return '';
  if (y < 100) y = 2000 + y;
  if (y < 1900 || y > 2100) return '';
  if (!coreIsRealCalendarDate(y, mo, da)) return '';
  return '$y-${corePad(mo)}-${corePad(da)}';
}

/// 组合期限检测（照搬 `compoundTail`；**只看紧邻的下一段**）。
///
/// [m] 为正则匹配对象；用 [RegExpMatch] 传入以保留 `index` 与 `group(0)`。
bool coreCompoundTail(String text, RegExpMatch? m) {
  if (m == null) return false;
  final tail = text.substring(m.end);
  if (RegExp(
    r'^\s*[零〇一二三四五六七八九十两0-9]{1,4}\s*个?\s*年\s*'
    r'[零〇一二三四五六七八九十两0-9]{1,3}\s*个?\s*月',
  ).hasMatch(tail)) {
    return false;
  }
  return RegExp(r'^\s*[零〇一二三四五六七八九十两0-9]{1,4}\s*个?\s*(年|月|天|日)').hasMatch(tail);
}

/// 数「抽到了几个可用字段」（照搬 `countExtracted`；**唯一一份实现**）。
int coreCountExtracted(Object? o) {
  if (o is! Map) return 0;
  var n = 0;
  if (coreTruthy(o['name'])) n++;
  if (coreTruthy(o['prod'])) n++;
  if (coreTruthy(o['shelfVal'])) n++;
  if (coreTruthy(o['openDate'])) n++;
  if (coreTruthy(o['openVal'])) n++;
  if (coreTruthy(o['direct'])) n++;
  return n;
}

/// 任意值 → 记录形态（`Map<String, dynamic>`；**拷贝一份**，避免就地改原对象）。
Map<String, dynamic> coreAsRecord(Object? value) {
  if (value is Map) {
    final out = <String, dynamic>{};
    value.forEach((Object? k, Object? v) {
      out[k.toString()] = v;
    });
    return out;
  }
  return <String, dynamic>{};
}

/// JS 语境下的「真值」（`''` / `0` / `null` / `false` 为假）。
bool coreTruthy(Object? v) {
  if (v == null) return false;
  if (v is bool) return v;
  if (v is num) return v != 0 && !v.isNaN;
  if (v is String) return v.isNotEmpty;
  return true;
}

/// 空抽取结果的骨架（照搬 `parseVoiceText` / `normalizeExtracted` 的初始形态）。
Map<String, dynamic> coreEmptyExtracted({bool withDirect = false}) =>
    <String, dynamic>{
      'name': '',
      'prod': '',
      'shelfVal': '',
      'shelfUnit': 'm',
      'openDate': '',
      'openVal': '',
      'openUnit': 'm',
      if (withDirect) 'direct': '',
      'compoundShelf': false,
      'compoundOpen': false,
      'extracted': 0,
    };

/// 语音文本 → 结构化字段（纯函数；照搬 `parseVoiceText`）。
Map<String, dynamic> coreParseVoiceText(Object? raw) {
  final out = coreEmptyExtracted();
  if (raw == null) return out;
  final source = raw is String ? raw : raw.toString();

  var t = source.replaceAllMapped(RegExp(r'[\uFF01-\uFF5E]'), (Match m) {
    return String.fromCharCode(m.group(0)!.codeUnitAt(0) - 0xFEE0);
  });
  t = t.replaceAll(RegExp(r'[，,。.、；;：:！!？?]'), ' ');
  t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.isEmpty) return out;

  // ① 日期（必须带关键词才采纳）
  final dateRe = RegExp(
    r'([零〇一二三四五六七八九十两百千万0-9]{2,8})\s*年\s*'
    r'([零〇一二三四五六七八九十两百千万0-9]{1,3})\s*月\s*'
    r'([零〇一二三四五六七八九十两百千万0-9]{1,3})\s*日',
  );
  for (final m in dateRe.allMatches(t)) {
    final iso = coreIsoFromCn(m.group(1), m.group(2), m.group(3));
    if (iso.isEmpty) continue;
    final start = m.start - 8 < 0 ? 0 : m.start - 8;
    final before = t.substring(start, m.start);
    if (before.contains('开封')) {
      if ((out['openDate'] as String).isEmpty) out['openDate'] = iso;
    } else if (before.contains('生产')) {
      if ((out['prod'] as String).isEmpty) out['prod'] = iso;
    }
  }

  // ② 保质期
  final shelfRe = RegExp(
    r'(保质期|保质|有效期)\s*(是|为|有)?\s*([零〇一二三四五六七八九十两0-9]{1,4})\s*个?\s*(年|月|天|日)',
  );
  final sm = shelfRe.firstMatch(t);
  if (sm != null) {
    if (coreCompoundTail(t, sm)) {
      out['compoundShelf'] = true;
    } else {
      final v = coreCnToNum(sm.group(3));
      final u = sm.group(4) == '年' ? 'y' : (sm.group(4) == '月' ? 'm' : 'd');
      if (v != null && v > 0 && v <= 9999) {
        out['shelfVal'] = v;
        out['shelfUnit'] = u;
      }
    }
  }

  // ③ 开封后期限（`openUnit` 只允许 m/d）
  final openRe = RegExp(
    r'(开封后|开封以后|开封之后|开封)\s*(期限)?\s*(能放|可放|可以放|还能用|能使用)?\s*'
    r'(是|为|有)?\s*([零〇一二三四五六七八九十两0-9]{1,4})\s*个?\s*(年|月|天|日)',
  );
  final om = openRe.firstMatch(t);
  if (om != null) {
    if (coreCompoundTail(t, om)) {
      out['compoundOpen'] = true;
    } else {
      final v = coreCnToNum(om.group(5));
      final u = om.group(6) == '年' ? 'y' : (om.group(6) == '月' ? 'm' : 'd');
      if (v != null && v > 0 && v <= 9999 && u != 'y') {
        out['openVal'] = v;
        out['openUnit'] = u;
      }
    }
  }

  // ④ 名称 = 第一个「不是关键词、也不是纯数字、也不是规格词」的片段
  const keywords =
      '生产日期|生产日|开封日期|开封日|开封后|开封|保质期|保质|有效期'
      '|日期|期限|到期|个月|年|天';
  const specWords =
      '净含量|净重|毛重|规格|容量|重量|体积|产地|储存|贮存|配料|营养'
      '|条形码|许可证|执行标准';
  final keywordRe = RegExp(keywords);
  final specRe = RegExp(specWords);
  final onlyDigitsRe = RegExp(r'^[零〇一二三四五六七八九十两0-9年月日天个]+$');
  final hanRe = RegExp(r'[\u4E00-\u9FA5]');
  for (final seg in t.split(RegExp(r'\s+'))) {
    if (seg.isEmpty) continue;
    var cand = seg;
    final km = keywordRe.firstMatch(seg);
    if (km != null) cand = seg.substring(0, km.start);
    if (cand.isEmpty) continue;
    if (onlyDigitsRe.hasMatch(cand)) continue;
    if (!hanRe.hasMatch(cand)) continue;
    if (specRe.hasMatch(cand)) continue;
    var name = cand.replaceFirst(RegExp(r'^(是|有)'), '');
    name = name.replaceFirst(RegExp(r'(的|了)$'), '');
    if (name.length > 30) name = name.substring(0, 30);
    out['name'] = name;
    if (name.isNotEmpty) break;
  }

  out['extracted'] = coreCountExtracted(out);
  return out;
}

/// 把解析结果只填空字段地回填到表单（照搬 `applyVoiceToForm`）。
///
/// 返回被填入的字段名列表（照搬 JS 的 `filled`）。
List<String> coreApplyVoiceToForm(CoreRecord f, Map<String, dynamic>? parsed) {
  final filled = <String>[];
  if (parsed == null) return filled;
  if (f['fromVoice'] is! Map) f['fromVoice'] = <String, dynamic>{};

  if (!coreTruthy(f['name']) && coreTruthy(parsed['name'])) {
    f['name'] = parsed['name'];
    filled.add('name');
  }
  if (!coreTruthy(f['prod']) && coreTruthy(parsed['prod'])) {
    f['prod'] = parsed['prod'];
    filled.add('prod');
  }
  if (!coreTruthy(f['shelfVal']) && coreTruthy(parsed['shelfVal'])) {
    f['shelfVal'] = parsed['shelfVal'].toString();
    f['shelfUnit'] = parsed['shelfUnit'];
    filled.add('shelf');
  }
  if (!coreTruthy(f['openDate']) && coreTruthy(parsed['openDate'])) {
    f['openDate'] = parsed['openDate'];
    filled.add('openDate');
  }
  if (!coreTruthy(f['openVal']) && coreTruthy(parsed['openVal'])) {
    f['openVal'] = parsed['openVal'].toString();
    f['openUnit'] = parsed['openUnit'];
    filled.add('openVal');
  }
  if (!coreTruthy(f['directExpiry']) && coreTruthy(parsed['direct'])) {
    f['directExpiry'] = parsed['direct'];
    filled.add('directExpiry');
  }
  for (final k in filled) {
    (f['fromVoice'] as Map<String, dynamic>)[k] = true;
  }

  // 录入方式分组随识别结果切换（只控制渲染哪一组，另一组的值保留）
  final shelfDate = _parsedDate(parsed, 'prod', 'shelfVal', 'shelfUnit');
  final openDate = _parsedDate(parsed, 'openDate', 'openVal', 'openUnit');
  final directDate = parsed['direct'] == null
      ? ''
      : parsed['direct'].toString();
  final hasShelf = coreTruthy(parsed['prod']) || coreTruthy(parsed['shelfVal']);
  final hasOpen =
      coreTruthy(parsed['openDate']) || coreTruthy(parsed['openVal']);
  final hasDirect = directDate.isNotEmpty;
  if (hasShelf && hasOpen && shelfDate.isNotEmpty && openDate.isNotEmpty) {
    f['mode'] = openDate.compareTo(shelfDate) <= 0 ? 'open' : 'shelf';
  } else if (hasShelf &&
      hasDirect &&
      shelfDate.isNotEmpty &&
      directDate.isNotEmpty) {
    f['mode'] = directDate.compareTo(shelfDate) <= 0 ? 'direct' : 'shelf';
  } else if (hasOpen &&
      hasDirect &&
      openDate.isNotEmpty &&
      directDate.isNotEmpty) {
    f['mode'] = directDate.compareTo(openDate) <= 0 ? 'direct' : 'open';
  } else if (hasOpen) {
    f['mode'] = 'open';
  } else if (hasShelf) {
    f['mode'] = 'shelf';
  } else if (hasDirect) {
    f['mode'] = 'direct';
  }
  return filled;
}

/// 由解析结果算某一组的到期日（内部辅助；照搬 `applyVoiceToForm` 的内联逻辑）。
String _parsedDate(
  Map<String, dynamic> parsed,
  String dateKey,
  String valKey,
  String unitKey,
) {
  final date = parsed[dateKey];
  final val = parsed[valKey];
  if (!coreTruthy(date) || !coreTruthy(val)) return '';
  final unit = parsed[unitKey];
  final r = coreCalcExpiry(
    date.toString(),
    coreJsNumber(val),
    unit is String ? unit : 'm',
  );
  return r == null ? '' : coreToIso(r);
}

/// 大模型语义抽取结果的校验与归一（照搬 `normalizeExtracted`）。
Map<String, dynamic> coreNormalizeExtracted(Object? raw) {
  final out = coreEmptyExtracted(withDirect: true);
  if (raw is! Map) return out;

  // ① 名称
  final rawName = raw['name'];
  if (rawName is String) {
    var nm = rawName.trim();
    if (nm.length > 30) nm = nm.substring(0, 30);
    if (nm.isNotEmpty && RegExp(r'[\u4E00-\u9FA5]').hasMatch(nm)) {
      out['name'] = nm;
    }
  }

  // ② 日期：一律过客户端校验
  String normDate(Object? v) {
    if (v is! String) return '';
    final s = v.trim();
    if (s.isEmpty) return '';
    final m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(s);
    if (m != null) {
      final y = int.parse(m.group(1)!);
      final mo = int.parse(m.group(2)!);
      final da = int.parse(m.group(3)!);
      if (y < 1900 || y > 2100) return '';
      if (!coreIsRealCalendarDate(y, mo, da)) return '';
      return '$y-${corePad(mo)}-${corePad(da)}';
    }
    final cn = RegExp(
      r'([零〇一二三四五六七八九十两百千万0-9]{2,8})年\s*'
      r'([零〇一二三四五六七八九十两百千万0-9]{1,3})月\s*'
      r'([零〇一二三四五六七八九十两百千万0-9]{1,3})[日号]',
    ).firstMatch(s);
    if (cn != null) return coreIsoFromCn(cn.group(1), cn.group(2), cn.group(3));
    return '';
  }

  final rawProd = raw['prodDate'] ?? raw['prod'];
  out['prod'] = normDate(rawProd);
  out['openDate'] = normDate(raw['openDate']);
  out['direct'] = normDate(raw['directDate'] ?? raw['direct']);

  // ③ 期限：数字 + 单位；组合期限整组留空
  String normDur(Object? v, Object? u) {
    if (v == null) return '';
    if (v is String && v.isEmpty) return '';
    final n = coreJsNumber(v);
    if (!n.isFinite || n <= 0 || n > 9999) return '';
    final unit = u is String ? u : '';
    if (unit == 'y' || unit == 'm' || unit == 'd') {
      return n == n.roundToDouble() ? n.toInt().toString() : n.toString();
    }
    return '';
  }

  if (raw['compoundShelf'] == true || raw['shelfCompound'] == true) {
    out['compoundShelf'] = true;
  } else {
    final sv = normDur(raw['shelfVal'], raw['shelfUnit']);
    if (sv.isNotEmpty) {
      out['shelfVal'] = sv;
      out['shelfUnit'] = raw['shelfUnit'];
    }
  }
  if (raw['compoundOpen'] == true || raw['openCompound'] == true) {
    out['compoundOpen'] = true;
  } else {
    final ov = normDur(raw['openVal'], raw['openUnit']);
    if (ov.isNotEmpty && raw['openUnit'] != 'y') {
      out['openVal'] = ov;
      out['openUnit'] = raw['openUnit'];
    }
  }

  // ④ 相对日期必须被拒
  final relative = raw['relative'];
  if (relative is String && relative.trim().isNotEmpty) {
    out['prod'] = '';
    out['openDate'] = '';
    out['direct'] = '';
  }

  out['extracted'] = coreCountExtracted(out);
  return out;
}

/// 合并大模型抽取结果与规则解析器兜底结果（照搬 `mergeExtracted`）。
Map<String, dynamic> coreMergeExtracted(Object? llm, Object? fallback) {
  final a = llm is Map ? llm : null;
  final b = fallback is Map ? fallback : null;
  final out = coreEmptyExtracted(withDirect: true)
    ..['usedFallback'] = false
    ..['usedLlm'] = false;

  bool pick(String k, [String? fbKey]) {
    final key = fbKey ?? k;
    if (a != null && coreTruthy(a[k])) {
      out[k] = a[k];
      return true;
    }
    if (b != null && coreTruthy(b[key])) {
      out[k] = b[key];
      out['usedFallback'] = true;
      return true;
    }
    return false;
  }

  pick('name');
  pick('prod');
  pick('openDate');

  if (a != null && coreTruthy(a['shelfVal'])) {
    out['shelfVal'] = a['shelfVal'].toString();
    out['shelfUnit'] = a['shelfUnit'];
    out['usedLlm'] = true;
  } else if (b != null && coreTruthy(b['shelfVal'])) {
    out['shelfVal'] = b['shelfVal'].toString();
    out['shelfUnit'] = b['shelfUnit'];
    out['usedFallback'] = true;
  }
  if (a != null && coreTruthy(a['openVal'])) {
    out['openVal'] = a['openVal'].toString();
    out['openUnit'] = a['openUnit'];
    out['usedLlm'] = true;
  } else if (b != null && coreTruthy(b['openVal'])) {
    out['openVal'] = b['openVal'].toString();
    out['openUnit'] = b['openUnit'];
    out['usedFallback'] = true;
  }
  if (a != null && coreTruthy(a['direct'])) {
    out['direct'] = a['direct'];
    out['usedLlm'] = true;
  }
  out['compoundShelf'] =
      (a != null && a['compoundShelf'] == true) ||
      (b != null && b['compoundShelf'] == true);
  out['compoundOpen'] =
      (a != null && a['compoundOpen'] == true) ||
      (b != null && b['compoundOpen'] == true);
  if (out['compoundShelf'] == true) out['shelfVal'] = '';
  if (out['compoundOpen'] == true) out['openVal'] = '';
  out['extracted'] = coreCountExtracted(out);
  return out;
}

/// 识别结果分类（五类；照搬 `classifyVoiceResult`）。
///
/// 返回 `filled` / `no_field` / `not_extracted` / `empty`。
String coreClassifyVoiceResult(
  Object? parsed,
  List<String>? filled,
  bool hasText,
) {
  if (!hasText) return 'empty';
  final extracted = parsed is Map && parsed['extracted'] is num
      ? (parsed['extracted'] as num).toInt()
      : 0;
  final n = (filled == null || filled.isEmpty) ? 0 : filled.length;
  if (n > 0) return 'filled';
  if (extracted <= 0) return 'not_extracted';
  return 'no_field';
}

/// HTML 转义（照搬 `escapeHTML`）。
String coreEscapeHtml(Object? s) {
  final str = s == null ? '' : s.toString();
  final out = StringBuffer();
  for (final ch in str.split('')) {
    switch (ch) {
      case '&':
        out.write('&amp;');
      case '<':
        out.write('&lt;');
      case '>':
        out.write('&gt;');
      case '"':
        out.write('&quot;');
      case "'":
        out.write('&#39;');
      default:
        out.write(ch);
    }
  }
  return out.toString();
}

// ---------------------------------------------------------------------------
// 识别通道错误分类
// ---------------------------------------------------------------------------

/// 底层错误码 → 用户可诊断的分类（照搬 `classifyAiError`；**全函数**，闭集内）。
String coreClassifyAiError(Object? code) {
  final c = code is String ? code : '';
  if (c.isEmpty) return 'unknown';
  if (c == 'no_key') return 'no_key';
  if (c == 'domain_blocked') return 'domain_blocked';
  if (c == 'network') return 'network';
  if (c == 'no_image') return 'no_image';
  if (c == 'bad_json' || c == 'bad_shape') return 'bad_response';
  if (c.startsWith('upstream_')) return 'upstream';
  if (c.startsWith('http_')) {
    final st = int.tryParse(c.substring(5));
    if (st == 401 || st == 403) return 'auth';
    if (st == 429) return 'rate_limit';
    if (st != null && st >= 500) return 'server';
    if (st != null && st >= 400) return 'client';
  }
  return 'unknown';
}

// ---------------------------------------------------------------------------
// 库内派生视图
// ---------------------------------------------------------------------------

/// 装饰一条物品（照搬 `decorate`；附加 expiryISO / days / status / catName 等）。
CoreRecord coreDecorate(CoreRecord it) {
  final db = _db;
  final eff = coreEffectiveExpiry(it);
  final outOfRange =
      eff != null &&
      eff['date'] is DateTime &&
      (eff['date'] as DateTime).year > 9999;
  final expiryISO = (eff != null && !outOfRange)
      ? coreToIso(eff['date'] as DateTime?)
      : null;
  final days = expiryISO == null
      ? null
      : coreDaysBetween(coreToday(), coreFromIso(expiryISO)!);
  final threshold = db?['threshold'];
  final status = expiryISO == null
      ? 'invalid'
      : coreStatusOf(days!, threshold is num ? threshold.toInt() : 7);
  return <String, dynamic>{
    ...it,
    'expiryISO': expiryISO,
    'days': days,
    'status': status,
    'catName': _categoryName(db, it['cat']),
    // ⚠️ JS 的 `eff && eff.source === "open"` 在 `eff` 为 null 时**结果是 null**（不是 false）
    'openBased': eff == null ? null : eff['source'] == 'open',
    'directBased': eff == null ? null : eff['source'] == 'direct',
  };
}

/// 分类名（找不到 → 「未分类」；内部辅助）。
String _categoryName(CoreDb? db, Object? catId) {
  final categories = db?['categories'];
  if (categories is List) {
    for (final c in categories) {
      if (c is Map && c['id'] == catId) return (c['name'] ?? '').toString();
    }
  }
  return '未分类';
}

/// 统计计数（照搬 `statCount`）。
int coreStatCount(String cat, String status, {bool noDemo = false}) {
  final db = _db;
  final items = db?['items'];
  if (items is! List) return 0;
  var count = 0;
  for (final raw in items) {
    if (raw is! Map) continue;
    final it = coreDecorate(coreAsRecord(raw));
    if (coreTruthy(it['handledAt'])) continue;
    if (cat != 'all' && it['cat'] != cat) continue;
    if (it['status'] != status) continue;
    if (noDemo && it['demo'] == true) continue;
    count++;
  }
  return count;
}

/// 未读提醒（照搬 `unreadAlerts`；**全局口径**，不跟随分类筛选）。
List<CoreRecord> coreUnreadAlerts() {
  final db = _db;
  if (db == null) return <CoreRecord>[];
  if (db['notify'] != true) return <CoreRecord>[];
  final items = db['items'];
  if (items is! List) return <CoreRecord>[];
  final raw0 = db['threshold'];
  final threshold = raw0 is num ? raw0.toInt() : 7;
  final out = <CoreRecord>[];
  for (final raw in items) {
    if (raw is! Map) continue;
    final it = coreDecorate(coreAsRecord(raw));
    final st = it['status'];
    if (st == 'normal' || st == 'invalid') continue;
    if (coreTruthy(it['handledAt'])) continue;
    if (coreTruthy(it['ackAt'])) continue;
    final d = it['days'];
    final ch = coreAlertBucket(d is num ? d.toInt() : -1, threshold);
    if (ch.isEmpty) continue;
    out.add(it);
  }
  return out;
}

/// 是否处于免打扰时段（22:00–08:00；照搬 `inDND`）。
bool coreInDnd() {
  final db = _db;
  if (db == null) return false;
  if (db['dnd'] != true) return false;
  final h = coreNow().hour;
  return h >= 22 || h < 8;
}

/// 分类 id 是否仍存在（照搬 `categoryExists`；原实现未导出）。
bool coreCategoryExists(Object? id) {
  final db = _db;
  if (db == null) return false;
  if (id == null || id == '') return false;
  final categories = db['categories'];
  if (categories is! List) return false;
  for (final c in categories) {
    if (c is Map && c['id'] == id) return true;
  }
  return false;
}

/// 分类是否默认分类（读分类记录的 `def` 标志；S11-7 新增只读判据——
/// 对话删类挡板用，避免对 `canDeleteCategory` 的中文 reason 串做相等
/// 匹配：文案一改即静默失效。无金样本用例 = 不改 JS 存量行为与形状）。
bool coreCategoryIsDefault(Object? id) {
  final db = _db;
  final categories = db?['categories'];
  if (categories is List) {
    for (final c in categories) {
      if (c is Map && c['id'] == id) {
        return coreAsRecord(c)['def'] == true;
      }
    }
  }
  return false;
}

/// 分类能否删除（照搬 `canDeleteCategory`）。
Map<String, dynamic> coreCanDeleteCategory(Object? id) {
  final db = _db;
  final categories = db?['categories'];
  Map<String, dynamic>? found;
  if (categories is List) {
    for (final c in categories) {
      if (c is Map && c['id'] == id) {
        found = coreAsRecord(c);
        break;
      }
    }
  }
  if (found == null) {
    return <String, dynamic>{'ok': false, 'reason': '分类不存在'};
  }
  if (found['def'] == true) {
    return <String, dynamic>{'ok': false, 'reason': '默认分类不可删除'};
  }
  var n = 0;
  final items = db?['items'];
  if (items is List) {
    for (final i in items) {
      if (i is Map && i['cat'] == id) n++;
    }
  }
  if (n > 0) {
    return <String, dynamic>{'ok': false, 'reason': '该分类下还有 $n 件物品，无法删除'};
  }
  return <String, dynamic>{'ok': true, 'reason': ''};
}

/// 状态 → 样式类名（照搬 `cdClass`）。
String coreCdClass(String st) {
  if (st == 'expired') return 'dg';
  if (st == 'expiring') return 'warn';
  return '';
}

/// 剩余天数的呈现分支（照搬 `daysParts`）。
Map<String, String> coreDaysParts(int? d) {
  if (d == null) return <String, String>{'num': '—', 'unit': '日期无效'};
  if (d < 0) return <String, String>{'num': '${d.abs()}', 'unit': '天前'};
  if (d == 0) return <String, String>{'num': '今天', 'unit': '到期'};
  if (d >= 365) {
    final y = d ~/ 365;
    final r = d % 365;
    return <String, String>{'num': '$y', 'unit': r != 0 ? '年$r天' : '年'};
  }
  return <String, String>{'num': '$d', 'unit': '天'};
}

/// 空表单（照搬 `blankForm`）。
CoreRecord coreBlankForm() => <String, dynamic>{
  'cat': '',
  'name': '',
  'prod': '',
  'shelfVal': '',
  'shelfUnit': 'm',
  'openDate': '',
  'openVal': '',
  'openUnit': 'm',
  'directExpiry': '',
  'note': '',
  'mode': 'shelf',
  'errors': <String, dynamic>{},
  'fromVoice': <String, dynamic>{},
};

/// 相对时间文案（照搬 `relDays`）。
String coreRelDays(int ts) {
  final d = coreJsRound((coreNow().millisecondsSinceEpoch - ts) / coreDayMs);
  if (d <= 0) return '今天';
  if (d == 1) return '昨天';
  return '$d 天前';
}

/// 取「该分类上次用过的保质期」（照搬 `lastShelfOf`）。
Map<String, dynamic>? coreLastShelfOf(Object? catId) {
  final db = _db;
  if (db == null) return null;
  if (catId == null || catId == '') return null;
  final m = db['lastShelfByCat'];
  if (m is! Map) return null;
  final entry = m[catId];
  if (entry is! Map) return null;
  final v = coreJsNumber(entry['v']);
  if (!v.isFinite || v <= 0) return null;
  final at = entry['at'];
  if (coreTruthy(at) &&
      (coreNow().millisecondsSinceEpoch - coreJsNumber(at).toInt()) >
          coreSuggestMaxAge) {
    return null;
  }
  return <String, dynamic>{
    'v': v,
    'u': (entry['u'] == null || (entry['u'] as String).isEmpty)
        ? 'm'
        : entry['u'],
    'name': entry['name'] ?? '',
    'at': entry['at'] ?? 0,
  };
}

/// 连续录入模式的预填（照搬 `applyBatchDefaults`）。
CoreRecord coreApplyBatchDefaults(CoreRecord f) {
  final db = _db;
  if (db == null) return f;
  if (db['continuousMode'] == false) return f;
  if (!coreTruthy(f['cat']) &&
      coreTruthy(db['lastCategory']) &&
      coreCategoryExists(db['lastCategory'])) {
    f['cat'] = db['lastCategory'];
  }
  final ls = coreLastShelfOf(f['cat']);
  if (ls != null) {
    final cn = _categoryNameOrDefault(db, f['cat']);
    final src = coreTruthy(ls['name'])
        ? ' · 来自「${ls['name']}」'
              '${coreTruthy(ls['at']) ? ' · ${coreRelDays(coreJsNumber(ls['at']).toInt())}' : ''}'
        : '';
    f['lastShelfText'] = '上次用（$cn）：${coreFmtShelf(ls['v'], ls['u'])}$src（点击采用）';
    f['shelfUnit'] = ls['u'];
  } else {
    f['lastShelfText'] = '';
  }
  return f;
}

/// 分类名（找不到 → 「该分类」；内部辅助，照搬 `applyBatchDefaults` 的兜底）。
String _categoryNameOrDefault(CoreDb? db, Object? catId) {
  final categories = db?['categories'];
  if (categories is List) {
    for (final c in categories) {
      if (c is Map && c['id'] == catId) {
        final name = c['name'];
        return (name == null || (name as String).isEmpty)
            ? '该分类'
            : name.toString();
      }
    }
  }
  return '该分类';
}

// ---------------------------------------------------------------------------
// 导出产物
// ---------------------------------------------------------------------------

/// 导出产物（紧凑 JSON；照搬 `exportPayload`；**顶层恰好 11 键**）。
String coreExportPayload() {
  final db = _db ?? coreDefaults();
  final payload = <String, dynamic>{
    'schemaVersion': db['schemaVersion'] ?? 5,
    'exportedAt': coreNow().toUtc().toIso8601String(),
    'threshold': db['threshold'],
    'notify': db['notify'],
    'dnd': db['dnd'],
    'analytics': db['analytics'] != false,
    'categories': db['categories'],
    'items': db['items'],
    'weights': db['weights'] ?? <dynamic>[],
    'weightSettings':
        db['weightSettings'] ??
        Map<String, dynamic>.from(coreDefaultWeightSettings),
    'ledgerEntries': db['ledgerEntries'] ?? <dynamic>[],
  };
  return coreJsonEncode(payload);
}

/// 紧凑 JSON 编码（与 JS `JSON.stringify` 同形：无多余空白）。
///
/// ⚠️ **JS 语义差异**：JS 会**丢掉值为 `undefined` 的键**；Dart 无 `undefined`，
///   本移植在构造 payload 时已保证不含「未定义」语义位，故此处直接透传。
String coreJsonEncode(Object? value) => _jsonEncode(value);

String _jsonEncode(Object? value) {
  if (value == null) return 'null';
  if (value is String) return _jsonQuote(value);
  if (value is bool) return value ? 'true' : 'false';
  if (value is num) {
    if (value is int) return value.toString();
    if (value.isNaN || value.isInfinite) return 'null';
    if (value == value.roundToDouble() && value.abs() < 1e21) {
      return value.toInt().toString();
    }
    return value.toString();
  }
  if (value is List) {
    return '[${value.map((Object? v) => _jsonEncode(v)).join(',')}]';
  }
  if (value is Map) {
    final parts = <String>[];
    value.forEach((Object? k, Object? v) {
      parts.add('${_jsonQuote(k.toString())}:${_jsonEncode(v)}');
    });
    return '{${parts.join(',')}}';
  }
  if (value is DateTime) return _jsonQuote(value.toUtc().toIso8601String());
  return _jsonQuote(value.toString());
}

String _jsonQuote(String s) {
  final out = StringBuffer('"');
  for (final ch in s.split('')) {
    switch (ch) {
      case '"':
        out.write(r'\"');
      case r'\':
        out.write(r'\\');
      case '\n':
        out.write(r'\n');
      case '\r':
        out.write(r'\r');
      case '\t':
        out.write(r'\t');
      case '\b':
        out.write(r'\b');
      case '\f':
        out.write(r'\f');
      default:
        final code = ch.codeUnitAt(0);
        if (code < 0x20) {
          out.write('\\u${code.toRadixString(16).padLeft(4, '0')}');
        } else {
          out.write(ch);
        }
    }
  }
  out.write('"');
  return out.toString();
}

// ---------------------------------------------------------------------------
// 埋点上报白名单（照搬 `TRACK_ALLOWED` / `TRACK_ENUMS`）
// ---------------------------------------------------------------------------

/// 埋点上报白名单（§12 · r30 —— **两端共用同一份**）。
///
/// ⚠️ **它只回答「什么能报」** —— 上报动作本身在页面层。
/// ⚠️ **落点是数据、不是纪律**：不在白名单里的字段**直接丢弃**。
const Map<String, List<String>> coreTrackAllowed = <String, List<String>>{
  'home_view': <String>[
    'item_count',
    'filter',
    'expired',
    'expiring',
    'normal',
    'unread_count',
  ],
  'filter_tap': <String>['filter_type', 'filter_value'],
  'filter_clear': <String>['from_filter'],
  'bell_click': <String>['unread_count'],
  'alert_center_view': <String>['unread_count', 'expired', 'expiring'],
  'ack_item': <String>['item_id', 'bucket'],
  'ack_all': <String>['count'],
  'add_start': <String>['from', 'last_category'],
  'add_success': <String>[
    'category',
    'has_open_date',
    'has_direct_expiry',
    'shelf_unit',
    'is_expiring',
    'editing',
  ],
  'add_fail': <String>['fail_field'],
  'voice_example_view': <String>[],
  'voice_record': <String>['skipped_example'],
  'voice_result': <String>[
    'result',
    'text_len',
    'duration_ms',
    'filled',
    'err',
  ],
  'ocr_result': <String>['result', 'text_len', 'filled', 'err'],
  'detail_view': <String>['item_id', 'remaining_days', 'status'],
  'item_delete': <String>['item_id', 'status', 'age_days'],
  'category_create': <String>['name_len'],
  'threshold_change': <String>['from', 'to'],
  'notify_toggle': <String>['enabled'],
  'analytics_toggle': <String>['enabled'],
  'data_export': <String>['count'],
  'data_clear': <String>['count'],
  'weight_home_view': <String>['entry_count'],
  'weight_record_create': <String>['source', 'unit'],
  'weight_record_edit': <String>['source'],
  'weight_record_delete': <String>['source'],
  'weight_stats_view': <String>[],
  'weight_target_set': <String>[],
  'weight_voice_example_view': <String>[],
  'weight_voice_record': <String>[],
  'weight_voice_result': <String>['result', 'text_len'],
  'ledger_home_view': <String>['entry_count'],
  'ledger_entry_create': <String>['type', 'category_id', 'source'],
  'ledger_entry_edit': <String>['category_id', 'source'],
  'ledger_entry_delete': <String>['source'],
  'ledger_voice_example_view': <String>[],
  'ledger_voice_record': <String>[],
  'ledger_voice_result': <String>['result', 'text_len'],
  'ledger_image_result': <String>['result', 'kind'],
  'ledger_stats_view': <String>[],
  'todo_home_view': <String>['task_count'],
  'todo_task_create': <String>['source', 'repeat'],
  'todo_task_edit': <String>['repeat'],
  'todo_task_delete': <String>[],
  'todo_task_complete': <String>['repeat'],
  'todo_task_undo': <String>['repeat'],
  'todo_voice_example_view': <String>[],
  'todo_voice_record': <String>[],
  'todo_voice_result': <String>['result', 'text_len'],
  'todo_export': <String>['count'],
};

/// 埋点枚举闭集（§12 · r30）。
///
/// ⚠️ `voice_result.err` / `ocr_result.err` 的闭集**直接引用** [coreAiErrorKinds]
///   （不是另抄一份）→ 「分类函数能返回的值」与「埋点允许上报的值」**结构上不可能分叉**。
const Map<String, List<String>> coreTrackEnums = <String, List<String>>{
  'filter_tap.filter_type': <String>['cat', 'status'],
  'filter_clear.from_filter': <String>['cat', 'status'],
  'add_start.from': <String>['fab', 'edit'],
  'add_success.shelf_unit': <String>['y', 'm', 'd'],
  'add_fail.fail_field': <String>[
    'cat',
    'name',
    'prod',
    'shelf',
    'open',
    'form',
  ],
  'voice_result.result': <String>[
    'filled',
    'no_field',
    'not_extracted',
    'empty',
    'error',
  ],
  'ocr_result.result': <String>[
    'filled',
    'no_field',
    'not_extracted',
    'empty',
    'error',
  ],
  'voice_result.err': coreAiErrorKinds,
  'ocr_result.err': coreAiErrorKinds,
  'ack_item.bucket': <String>['T3', 'T7', 'T15', 'T30', '3', '1', '0', 'E'],
  'detail_view.status': <String>['expired', 'expiring', 'normal', 'invalid'],
  'item_delete.status': <String>['expired', 'expiring', 'normal', 'invalid'],
  'weight_record_create.source': <String>['manual', 'voice'],
  'weight_record_create.unit': <String>['kg', 'jin', 'lb'],
  'weight_record_edit.source': <String>['manual', 'voice'],
  'weight_record_delete.source': <String>['manual', 'voice'],
  'weight_voice_result.result': <String>['ok', 'fallback', 'empty', 'error'],
  'ledger_entry_create.type': <String>['expense', 'income'],
  'ledger_entry_create.source': <String>['manual', 'voice', 'image'],
  'ledger_entry_edit.source': <String>['manual', 'voice', 'image'],
  'ledger_entry_delete.source': <String>['manual', 'voice', 'image'],
  'ledger_voice_result.result': <String>['ok', 'fallback', 'empty', 'error'],
  'ledger_image_result.result': <String>['ok', 'fallback', 'empty', 'error'],
  'ledger_image_result.kind': <String>['screenshot', 'receipt', 'unknown'],
  'todo_task_create.source': <String>['manual', 'voice', 'repeat'],
  'todo_task_create.repeat': <String>[
    'none',
    'daily',
    'weekly',
    'monthly',
    'yearly',
  ],
  'todo_task_edit.repeat': <String>[
    'none',
    'daily',
    'weekly',
    'monthly',
    'yearly',
  ],
  'todo_task_complete.repeat': <String>[
    'none',
    'daily',
    'weekly',
    'monthly',
    'yearly',
  ],
  'todo_task_undo.repeat': <String>[
    'none',
    'daily',
    'weekly',
    'monthly',
    'yearly',
  ],
  'todo_voice_result.result': <String>['ok', 'fallback', 'empty', 'error'],
};

// ---------------------------------------------------------------------------
// 工具注册与种子数据
// ---------------------------------------------------------------------------

/// 查工具（照搬 `findTool`；找不到返回 null）。
Map<String, dynamic>? coreFindTool(String id) {
  for (final t in coreTools) {
    if (t['id'] == id) return t;
  }
  return null;
}

/// 反解起始日期（照搬 `solveBack`）。
String coreSolveBack(DateTime target, Object? val, String unit) {
  final t = coreFromIso(coreToIso(target))!;
  final n = coreJsNumber(val);
  final base = unit == 'y'
      ? coreAddYears(t, -n.toInt())
      : (unit == 'm'
            ? coreAddMonths(t, -n.toInt())
            : coreAddDays(t, -n.toInt()));
  for (var k = 0; k <= 60; k++) {
    final cand = coreAddDays(base, -k);
    final ex = coreCalcExpiry(coreToIso(cand), n, unit);
    if (ex != null && coreToIso(ex) == coreToIso(t)) return coreToIso(cand);
  }
  return coreToIso(base);
}

/// 反解生产日期（照搬 `solveProd`）。
String coreSolveProd(int targetDays, Object? shelfVal, String shelfUnit) =>
    coreSolveBack(coreAddDays(coreToday(), targetDays), shelfVal, shelfUnit);

/// 种子数据（照搬 `buildSeed`；**45 条**）。
List<CoreRecord> coreBuildSeed() {
  const specs = <List<Object>>[
    <Object>['藿香正气口服液', 'c_med', 135, 2, 'y'],
    <Object>['糠酸莫米松乳膏', 'c_med', 187, 2, 'y'],
    <Object>['复方甘草酸苷片', 'c_med', 221, 3, 'y'],
    <Object>['阿莫西林胶囊', 'c_med', 96, 2, 'y'],
    <Object>['布洛芬缓释胶囊', 'c_med', 168, 3, 'y'],
    <Object>['蒙脱石散', 'c_med', 240, 2, 'y'],
    <Object>['奥美拉唑肠溶胶囊', 'c_med', 305, 3, 'y'],
    <Object>['维生素C片', 'c_med', 420, 2, 'y'],
    <Object>['连花清瘟胶囊', 'c_med', 30, 3, 'y'],
    <Object>['双黄连口服液', 'c_med', 88, 2, 'y'],
    <Object>['开塞露', 'c_med', 500, 3, 'y'],
    <Object>['碘伏消毒液', 'c_med', 260, 2, 'y'],
    <Object>['医用棉签', 'c_med', 120, 3, 'y'],
    <Object>['云南白药膏', 'c_med', 700, 3, 'y'],
    <Object>['藿香正气水', 'c_med', 15, 2, 'y'],
    <Object>['清热解毒颗粒', 'c_med', 200, 2, 'y'],
    <Object>['氯雷他定片', 'c_med', 360, 2, 'y'],
    <Object>['板蓝根颗粒', 'c_med', 450, 3, 'y'],
    <Object>['人工泪液', 'c_med', 75, 1, 'y'],
    <Object>['医用口罩(盒)', 'c_med', 290, 3, 'y'],
    <Object>['创可贴', 'c_med', 600, 5, 'y'],
    <Object>['云南白药气雾剂', 'c_med', 180, 2, 'y'],
    <Object>['珂润面霜', 'c_cos', 60, 3, 'y'],
    <Object>['欧莱雅眼霜', 'c_cos', 97, 3, 'y'],
    <Object>['欧莱雅面霜', 'c_cos', 278, 3, 'y'],
    <Object>['兰蔻小黑瓶', 'c_cos', 120, 3, 'y'],
    <Object>['雅诗兰黛小棕瓶', 'c_cos', 90, 3, 'y'],
    <Object>['资生堂红腰子', 'c_cos', 45, 3, 'y'],
    <Object>['玉兰油身体乳', 'c_cos', 200, 2, 'y'],
    <Object>['碧欧泉爽肤水', 'c_cos', 150, 3, 'y'],
    <Object>['完美日记粉底液', 'c_cos', 80, 3, 'y'],
    <Object>['自然堂面膜', 'c_cos', 310, 3, 'y'],
    <Object>['纯牛奶', 'c_food', 5, 6, 'm'],
    <Object>['酸奶', 'c_food', 3, 21, 'd'],
    <Object>['鲜牛奶', 'c_food', 6, 7, 'd'],
    <Object>['全麦面包', 'c_food', 8, 15, 'd'],
    <Object>['切片面包', 'c_food', 5, 7, 'd'],
    <Object>['沙拉酱', 'c_food', -3, 6, 'm'],
    <Object>['鲜鸡蛋', 'c_food', -8, 30, 'd'],
    <Object>['大米', 'c_food', 365, 1, 'y'],
    <Object>['食用油', 'c_food', 400, 18, 'm'],
    <Object>['坚果礼盒', 'c_food', 240, 1, 'y'],
    <Object>['冷冻披萨', 'c_food', 90, 6, 'm'],
    <Object>['鸡蛋', 'c_food', 20, 30, 'd'],
    <Object>['奶粉', 'c_food', 500, 2, 'y'],
  ];
  final batch =
      'b${coreNow().millisecondsSinceEpoch.toRadixString(36)}'
      '${coreNow().microsecond.toRadixString(36).substring(1)}';
  final out = <CoreRecord>[];
  for (var i = 0; i < specs.length; i++) {
    final spec = specs[i];
    out.add(<String, dynamic>{
      'id': 'seed_${batch}_$i',
      'name': spec[0].toString(),
      'cat': spec[1].toString(),
      'prod': coreSolveProd(
        (spec[2] as num).toInt(),
        spec[3],
        spec[4].toString(),
      ),
      'shelfVal': spec[3],
      'shelfUnit': spec[4].toString(),
      'openDate': '',
      'openVal': '',
      'openUnit': 'm',
      'directExpiry': '',
      'note': '',
      'createdAt':
          coreNow().millisecondsSinceEpoch - (specs.length - i) * 3600000,
    });
  }
  for (final item in out) {
    if (item['name'] == '复方甘草酸苷片') {
      item['directExpiry'] = coreToIso(coreAddDays(coreToday(), 221));
      item['prod'] = '';
      item['shelfVal'] = '';
    }
  }
  return out;
}

/// 珂润面霜演示「开封后期限优先」（照搬 `applySeedDemo`）。
void coreApplySeedDemo() {
  final db = _db;
  final items = db?['items'];
  if (items is! List) return;
  for (final raw in items) {
    if (raw is! Map) continue;
    if (raw['name'] != '珂润面霜') continue;
    final target = coreAddDays(coreToday(), 60);
    raw['prod'] = coreSolveBack(target, 2, 'y');
    raw['shelfVal'] = 3;
    raw['shelfUnit'] = 'y';
    raw['openDate'] = coreSolveBack(target, 12, 'm');
    raw['openVal'] = 12;
    raw['openUnit'] = 'm';
    return;
  }
}
