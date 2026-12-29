// ============================================================================
// core_logic/ledger/ —— L1 移植层：L1 `ledger.js`（786 行 / 42 导出）→ Dart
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
// 【映射来源】tool/l1_golden/source/utils/ledger.js（历史业务规则兼容快照）
// 【护栏】tool/l1_golden/fixtures/ledger.json ⇄ test/l1_golden/
//
// 【口径要点】
//   · 金额**全程整数「分」**（不经过浮点）；
//   · 分类**固定 16 类**（只读；集外一律映射到兜底类并置 `mapped = true`）；
//   · 日期按**业务归属日**（`date`）而非创建时间；
//   · 写入侧来源枚举：`manual` / `voice` / `image`（读侧容忍全枚举）。
// ============================================================================

import '../core/core.dart';
import '../record_image_names.dart';

/// 收支类型：支出。
const String ledgerTypeExpense = 'expense';

/// 收支类型：收入。
const String ledgerTypeIncome = 'income';

/// 来源：手动。
const String ledgerSourceManual = 'manual';

/// 来源：语音。
const String ledgerSourceVoice = 'voice';

/// 来源：对话轮（AD-039①：聊天里打字创建的账目）。
const String ledgerSourceChat = 'chat';

/// 来源：图片。
const String ledgerSourceImage = 'image';

/// 金额下界（分）。
const int ledgerMinFen = 1;

/// 金额上界（分）。
const int ledgerMaxFen = 999999999;

/// 备注长度上限。
const int ledgerNoteMax = 50;

/// Top N 分类数。
const int ledgerTopCategories = 5;

/// 趋势月数。
const int ledgerTrendMonthCount = 6;

/// 固定 16 类（**只有 id 与 type**；名称走 i18n）。
const List<Map<String, String>> ledgerCategories = <Map<String, String>>[
  <String, String>{'id': 'food', 'type': 'expense'},
  <String, String>{'id': 'transport', 'type': 'expense'},
  <String, String>{'id': 'shopping', 'type': 'expense'},
  <String, String>{'id': 'daily', 'type': 'expense'},
  <String, String>{'id': 'housing', 'type': 'expense'},
  <String, String>{'id': 'medical', 'type': 'expense'},
  <String, String>{'id': 'entertainment', 'type': 'expense'},
  <String, String>{'id': 'telecom', 'type': 'expense'},
  <String, String>{'id': 'study', 'type': 'expense'},
  <String, String>{'id': 'social', 'type': 'expense'},
  <String, String>{'id': 'otherExpense', 'type': 'expense'},
  <String, String>{'id': 'salary', 'type': 'income'},
  <String, String>{'id': 'bonus', 'type': 'income'},
  <String, String>{'id': 'parttime', 'type': 'income'},
  <String, String>{'id': 'invest', 'type': 'income'},
  <String, String>{'id': 'otherIncome', 'type': 'income'},
];

/// 错误码（页面拿它去 i18n 取文案）。
const Map<String, String> ledgerErr = <String, String>{
  'amountEmpty': 'amount_empty',
  'amountFormat': 'amount_format',
  'amountRange': 'amount_range',
  'dateFuture': 'date_future',
  'dateInvalid': 'date_invalid',
  'categoryInvalid': 'category_invalid',
  'noteTooLong': 'note_too_long',
  'titleEmpty': 'title_empty',
};

/// 选图失败：用户自己取消。
const String ledgerPickFailCancel = 'cancel';

/// 选图失败：权限被拒。
const String ledgerPickFailDenied = 'denied';

/// 选图失败：其余。
const String ledgerPickFailOther = 'other';

/// 账目 id 的自增序号（**同一毫秒内连建多条**也要各有各的 id）。
int _entrySeq = 0;

/// 解析用户输入的金额（B1.4：只接受数字与至多一个小数点，最多 2 位小数）。
///
/// ⚠️ **全程整数运算，不经过浮点**（`"38.5"` → 3850 分，不是 `parseFloat * 100`）。
Map<String, dynamic> ledgerParseAmount(Object? str) {
  if (str == null) {
    return <String, dynamic>{'ok': false, 'err': ledgerErr['amountEmpty']};
  }
  var s = str.toString();
  if (str is num) {
    if (!str.isFinite) {
      return <String, dynamic>{'ok': false, 'err': ledgerErr['amountFormat']};
    }
    s = coreJsNumberToString(str);
  }
  // 只去掉空白（**不删任何非空白字符** → 非法字符照样判错）。
  s = s.replaceAll(RegExp(r'[\s　]'), '');
  if (s.isEmpty) {
    return <String, dynamic>{'ok': false, 'err': ledgerErr['amountEmpty']};
  }
  final m = RegExp(r'^(\d*)(?:\.(\d*))?$').firstMatch(s);
  if (m == null) {
    return <String, dynamic>{'ok': false, 'err': ledgerErr['amountFormat']};
  }
  final intRaw = m.group(1) ?? '';
  final frac = m.group(2) ?? '';
  if (intRaw.isEmpty && frac.isEmpty) {
    return <String, dynamic>{'ok': false, 'err': ledgerErr['amountFormat']};
  }
  if (frac.length > 2) {
    return <String, dynamic>{'ok': false, 'err': ledgerErr['amountFormat']};
  }
  // 前导零先去掉（"00000038.5" 与 "38.5" 等价）。
  final intPart = intRaw.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  if (intPart.length > 7) {
    return <String, dynamic>{'ok': false, 'err': ledgerErr['amountRange']};
  }
  final yuan = intPart.isEmpty ? 0 : int.parse(intPart);
  // ⚠️ **小数必须补齐到 2 位再取**（"5" → "50"，不是 "500"）。
  final cent = frac.isEmpty ? 0 : int.parse('${frac}00'.substring(0, 2));
  final fen = yuan * 100 + cent;
  if (fen < ledgerMinFen) {
    return <String, dynamic>{'ok': false, 'err': ledgerErr['amountRange']};
  }
  if (fen > ledgerMaxFen) {
    return <String, dynamic>{'ok': false, 'err': ledgerErr['amountRange']};
  }
  return <String, dynamic>{'ok': true, 'fen': fen};
}

/// 整数分 → 展示字符串（**始终 2 位小数**）。
String ledgerFenToYuanString(Object? fen) {
  final n = coreJsNumber(fen);
  if (!n.isFinite) return '0.00';
  final neg = n < 0;
  final abs = coreJsRound(n.abs());
  final yuan = abs ~/ 100;
  final cent = abs % 100;
  return '${neg ? '-' : ''}$yuan.${cent < 10 ? '0' : ''}$cent';
}

/// 整数分 → 展示字符串（**别名**，与 [ledgerFenToYuanString] 同一份实现）。
String ledgerFormatFen(Object? fen) => ledgerFenToYuanString(fen);

/// 某个收支类型下的分类 id 列表（支出 11 个 / 收入 5 个）。
List<String> ledgerCategoriesFor(String? type) {
  final t = type == ledgerTypeIncome ? ledgerTypeIncome : ledgerTypeExpense;
  return ledgerCategories
      .where((Map<String, String> c) => c['type'] == t)
      .map((Map<String, String> c) => c['id']!)
      .toList();
}

/// 某个 id 是不是该收支类型下的合法分类。
bool ledgerIsCategory(Object? id, [String? type]) {
  final s = id == null ? '' : id.toString();
  if (s.isEmpty) return false;
  if (type == null || type.isEmpty) {
    return ledgerCategories.any((Map<String, String> c) => c['id'] == s);
  }
  final t = type == ledgerTypeIncome ? ledgerTypeIncome : ledgerTypeExpense;
  return ledgerCategories.any(
    (Map<String, String> c) => c['id'] == s && c['type'] == t,
  );
}

/// 该收支类型的兜底分类。
String ledgerDefaultCategoryId(String? type) =>
    type == ledgerTypeIncome ? 'otherIncome' : 'otherExpense';

/// 分类归一化（**集外分类一律映射到兜底类并置 `mapped = true`**）。
Map<String, dynamic> ledgerNormalizeCategory(Object? id, String? type) {
  final t = type == ledgerTypeIncome ? ledgerTypeIncome : ledgerTypeExpense;
  final s = id == null ? '' : id.toString();
  if (s.isNotEmpty && ledgerIsCategory(s, t)) {
    return <String, dynamic>{'id': s, 'mapped': false};
  }
  return <String, dynamic>{'id': ledgerDefaultCategoryId(t), 'mapped': true};
}

/// 某年某月的天数（闰年判定：4 年一闰、百年不闰、四百年再闰）。
int ledgerDaysInMonth(int y, int mo) {
  const dim = <int>[31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  if (mo < 1 || mo > 12) return 0;
  final leap = (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;
  return mo == 2 && leap ? 29 : dim[mo - 1];
}

/// 是否是真实存在的日历日（拒 2 月 30 日 / `"2026-2-1"`）。
bool ledgerIsRealDate(Object? iso) {
  final s = iso == null ? '' : iso.toString();
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return false;
  final y = int.parse(s.substring(0, 4));
  final mo = int.parse(s.substring(5, 7));
  final d = int.parse(s.substring(8, 10));
  if (mo < 1 || mo > 12) return false;
  if (y < 1000 || y > 9999) return false;
  return d >= 1 && d <= ledgerDaysInMonth(y, mo);
}

/// 校验记账日期（B3.3 **不允许未来日期**）。
Map<String, dynamic> ledgerValidateDate(Object? iso, String? todayIso) {
  final s = iso == null ? '' : iso.toString();
  if (!ledgerIsRealDate(s)) {
    return <String, dynamic>{'ok': false, 'err': ledgerErr['dateInvalid']};
  }
  if (todayIso != null && todayIso.isNotEmpty && s.compareTo(todayIso) > 0) {
    return <String, dynamic>{'ok': false, 'err': ledgerErr['dateFuture']};
  }
  return <String, dynamic>{'ok': true, 'date': s};
}

/// 设备本地日期 → `YYYY-MM-DD`（**用本地时区**）。
///
/// [now] 缺省 = 当前时刻（经 `coreNow` 注入，便于金样本固定时钟）。
String ledgerTodayIso([DateTime? now]) {
  final d = now ?? coreNow();
  final mm = d.month.toString().padLeft(2, '0');
  final dd = d.day.toString().padLeft(2, '0');
  return '${d.year}-$mm-$dd';
}

/// `YYYY-MM-DD` → `YYYY-MM`（月键；非法日期 → `""`）。
String ledgerMonthKey(Object? iso) {
  final s = iso == null ? '' : iso.toString();
  if (!ledgerIsRealDate(s)) return '';
  return s.substring(0, 7);
}

/// 加减月份（**月末对齐**）。
String ledgerAddMonthsIso(Object? iso, Object? n) {
  final s = iso == null ? '' : iso.toString();
  if (!ledgerIsRealDate(s)) return '';
  final y = int.parse(s.substring(0, 4));
  final mo = int.parse(s.substring(5, 7));
  final d = int.parse(s.substring(8, 10));
  final step = coreJsNumber(n);
  if (!step.isFinite) return '';
  final total = y * 12 + (mo - 1) + step.truncate();
  final ny = (total / 12).floor();
  final nm = ((total % 12) + 12) % 12 + 1;
  final dim = ledgerDaysInMonth(ny, nm);
  final nd = d > dim ? dim : d;
  final mm = nm.toString().padLeft(2, '0');
  final dd = nd.toString().padLeft(2, '0');
  return '$ny-$mm-$dd';
}

/// 把任意输入规整成**整数分**（不合法的 → null）。
int? ledgerToIntFen(Object? v) {
  if (v is! num && (v is! String || v.trim().isEmpty)) return null;
  final n = coreJsNumber(v);
  if (!n.isFinite || n != n.roundToDouble()) return null;
  final i = n.toInt();
  return (i >= ledgerMinFen && i <= ledgerMaxFen) ? i : null;
}

/// 校验一条账目的入参。
Map<String, dynamic> ledgerValidateEntry(
  Map<String, dynamic>? p,
  String? todayIso,
) {
  final o = p ?? <String, dynamic>{};
  final type = o['type'] == ledgerTypeIncome
      ? ledgerTypeIncome
      : ledgerTypeExpense;
  final fen = ledgerToIntFen(o['amountFen']);
  if (fen == null || fen < ledgerMinFen || fen > ledgerMaxFen) {
    return <String, dynamic>{'ok': false, 'err': ledgerErr['amountRange']};
  }
  final date = o['date'] == null ? '' : o['date'].toString();
  final dv = ledgerValidateDate(date, todayIso);
  if (dv['ok'] != true) return <String, dynamic>{'ok': false, 'err': dv['err']};
  final note = o['note'] == null ? '' : o['note'].toString();
  if (note.length > ledgerNoteMax) {
    return <String, dynamic>{'ok': false, 'err': ledgerErr['noteTooLong']};
  }
  final cat = o['categoryId'];
  if (cat != null &&
      cat.toString() != '' &&
      !ledgerIsCategory(cat.toString(), type)) {
    return <String, dynamic>{'ok': false, 'err': ledgerErr['categoryInvalid']};
  }
  return <String, dynamic>{'ok': true};
}

/// 模块允许可靠数字字符串与待校正日期。
bool ledgerIsReadableEntry(Object? entry) {
  if (entry is! Map) return false;
  final id = entry['id'];
  final type = entry['type'];
  final createdAt = entry['createdAt'];
  return id is String &&
      id.trim().isNotEmpty &&
      (type == ledgerTypeExpense || type == ledgerTypeIncome) &&
      createdAt is int &&
      createdAt >= 0 &&
      ledgerToIntFen(entry['amountFen']) != null;
}

/// 一组账目是否都可读且 id 不重复。
bool ledgerIsReadableEntries(Object? entries) {
  if (entries is! List) return false;
  final ids = <String>{};
  for (final entry in entries) {
    if (!ledgerIsReadableEntry(entry)) return false;
    final id = (entry as Map)['id'].toString();
    if (ids.contains(id)) return false;
    ids.add(id);
  }
  return true;
}

/// 持久记录的聚合字段必须原本合法。
bool ledgerIsValidSummaryEntry(Object? entry) {
  if (entry is! Map) return false;
  final id = entry['id'];
  final type = entry['type'];
  final date = entry['date'];
  final amountFen = entry['amountFen'];
  return id is String &&
      id.trim().isNotEmpty &&
      (type == ledgerTypeExpense || type == ledgerTypeIncome) &&
      date is String &&
      ledgerValidateDate(date, null)['ok'] == true &&
      amountFen is int &&
      amountFen >= ledgerMinFen &&
      amountFen <= ledgerMaxFen;
}

/// 构造一条账目（**入参不合法 → 返回 null**，不落脏账目）。
Map<String, dynamic>? ledgerMakeEntry(Map<String, dynamic>? p) {
  final o = p ?? <String, dynamic>{};
  final type = o['type'] == ledgerTypeIncome
      ? ledgerTypeIncome
      : ledgerTypeExpense;
  final fen = ledgerToIntFen(o['amountFen']);
  if (fen == null || fen < ledgerMinFen || fen > ledgerMaxFen) return null;
  final date = o['date'] == null ? '' : o['date'].toString();
  if (!ledgerIsRealDate(date)) return null;
  final note = o['note'] == null ? '' : o['note'].toString();
  if (note.length > ledgerNoteMax) return null;
  final cat = ledgerNormalizeCategory(o['categoryId'], type);
  final sourceRaw = o['source'];
  // ⚠️ 白名单含 `chat`（AD-039①：对话轮打字创建的账目；集外收敛 manual）。
  final source =
      (sourceRaw == ledgerSourceVoice ||
          sourceRaw == ledgerSourceChat ||
          sourceRaw == ledgerSourceImage)
      ? sourceRaw.toString()
      : ledgerSourceManual;
  final nowRaw = o['now'];
  final nowNum = nowRaw == null
      ? coreNow().millisecondsSinceEpoch
      : coreJsNumber(nowRaw);
  final createdAt = nowNum.isFinite
      ? nowNum.toInt()
      : coreNow().millisecondsSinceEpoch;
  final idRaw = o['id'];
  final id = (idRaw != null && idRaw.toString() != '')
      ? idRaw.toString()
      : 'led_${createdAt}_${++_entrySeq}';
  return <String, dynamic>{
    'id': id,
    'type': type,
    'amountFen': fen,
    'categoryId': cat['id'],
    'date': date,
    'note': note,
    'source': source,
    'edited': false,
    'rawText': o['rawText'] == null ? '' : o['rawText'].toString(),
    'createdAt': createdAt,
    if (recordImagesWritable(o['images']))
      'images': List<String>.from((o['images']! as List).whereType<String>()),
  };
}

/// 编辑一条账目（**`source` 保留、`edited` 置真**；不改 `id` / `createdAt`）。
///
/// ⚠️ patch 里**不合法**的字段 → **保留原值**（宁可不改，也不写脏值）。
Map<String, dynamic> ledgerEditEntry(
  Map<String, dynamic>? entry,
  Map<String, dynamic>? patch,
) {
  final src = entry ?? <String, dynamic>{};
  final p = patch ?? <String, dynamic>{};
  final out = Map<String, dynamic>.from(src);
  final type = (p['type'] == ledgerTypeIncome || p['type'] == ledgerTypeExpense)
      ? p['type'].toString()
      : (src['type'] ?? ledgerTypeExpense).toString();
  out['type'] = type;
  if (p['amountFen'] != null) {
    final fen = ledgerToIntFen(p['amountFen']);
    if (fen != null && fen >= ledgerMinFen && fen <= ledgerMaxFen) {
      out['amountFen'] = fen;
    }
  }
  if (p['categoryId'] != null) {
    out['categoryId'] = ledgerNormalizeCategory(p['categoryId'], type)['id'];
  }
  if (p['date'] != null) {
    final d = p['date'].toString();
    if (ledgerIsRealDate(d)) out['date'] = d;
  }
  if (p['note'] != null) {
    final n = p['note'].toString();
    if (n.length <= ledgerNoteMax) out['note'] = n;
  }
  out['id'] = src['id'];
  out['createdAt'] = src['createdAt'];
  out['source'] = src['source'];
  out['edited'] = true;
  if (p.containsKey('images') && recordImagesWritable(p['images'])) {
    out['images'] = List<String>.from(
      (p['images']! as List).whereType<String>(),
    );
  }
  return out;
}

/// 账目列表 → `Map<String, dynamic>` 列表（拷贝）。
List<Map<String, dynamic>> _asEntries(Object? entries) {
  if (entries is! List) return <Map<String, dynamic>>[];
  final out = <Map<String, dynamic>>[];
  for (final e in entries) {
    if (e is Map) out.add(Map<String, dynamic>.from(e));
  }
  return out;
}

/// 列表排序（**日期倒序**；同一天内按创建时间倒序）。
List<Map<String, dynamic>> ledgerEntryListOrder(Object? entries) {
  final list = _asEntries(entries);
  list.sort((Map<String, dynamic> a, Map<String, dynamic> b) {
    final da = (a['date'] ?? '').toString();
    final db = (b['date'] ?? '').toString();
    if (da != db) return da.compareTo(db) < 0 ? 1 : -1; // 日期降序
    final ta = coreJsNumber(a['createdAt'] ?? 0);
    final tb = coreJsNumber(b['createdAt'] ?? 0);
    if (ta != tb) return tb.compareTo(ta);
    final ia = (a['id'] ?? '').toString();
    final ib = (b['id'] ?? '').toString();
    if (ia == ib) return 0;
    return ia.compareTo(ib) > 0 ? 1 : -1;
  });
  return list;
}

/// 按日期分组（**分组顺序 = 日期倒序**）。
List<Map<String, dynamic>> ledgerGroupByDate(
  Object? entries,
  String? todayIso,
) {
  final byDate = <String, List<Map<String, dynamic>>>{};
  for (final e in _asEntries(entries)) {
    final d = (e['date'] ?? '').toString();
    byDate.putIfAbsent(d, () => <Map<String, dynamic>>[]).add(e);
  }
  final today = todayIso ?? '';
  var yesterday = '';
  if (today.isNotEmpty && ledgerIsRealDate(today)) {
    final d = coreFromIso(today);
    if (d != null) yesterday = coreToIso(coreAddDays(d, -1));
  }
  final thisYear = today.isEmpty ? '' : today.substring(0, 4);
  final dates = byDate.keys.toList()
    ..sort((String a, String b) => b.compareTo(a));
  return dates.map((String date) {
    final items = ledgerEntryListOrder(byDate[date]);
    var expenseFen = 0;
    for (final e in items) {
      if (e['type'] == ledgerTypeExpense) {
        expenseFen += coreJsNumber(e['amountFen']).toInt();
      }
    }
    var key = 'date';
    if (date.isNotEmpty && date == today) {
      key = 'today';
    } else if (date.isNotEmpty && date == yesterday) {
      key = 'yesterday';
    } else if (thisYear.isNotEmpty && date.substring(0, 4) != thisYear) {
      key = 'dateWithYear';
    }
    return <String, dynamic>{
      'date': date,
      'key': key,
      'items': items,
      'expenseFen': expenseFen,
      'count': items.length,
    };
  }).toList();
}

/// 某个月的账目。
List<Map<String, dynamic>> ledgerMonthEntries(Object? entries, Object? mKey) {
  final k = mKey == null ? '' : mKey.toString();
  if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(k)) return <Map<String, dynamic>>[];
  return _asEntries(entries)
      .where((Map<String, dynamic> e) => ledgerMonthKey(e['date']) == k)
      .toList();
}

/// 月度汇总（**结余 = 收入合计 − 支出合计**）。
Map<String, dynamic> ledgerMonthSummary(Object? entries, Object? mKey) {
  final list = ledgerMonthEntries(entries, mKey);
  var expenseFen = 0;
  var incomeFen = 0;
  for (final e in list) {
    final v = coreJsNumber(e['amountFen']).toInt();
    if (e['type'] == ledgerTypeIncome) {
      incomeFen += v;
    } else {
      expenseFen += v;
    }
  }
  return <String, dynamic>{
    'expenseFen': expenseFen,
    'incomeFen': incomeFen,
    'balanceFen': incomeFen - expenseFen,
    'count': list.length,
  };
}

/// 某一天的汇总（**归属按业务日期 `date`**）。
Map<String, dynamic> ledgerDaySummary(Object? entries, Object? dateIso) {
  final d = dateIso == null ? '' : dateIso.toString();
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(d)) {
    return <String, dynamic>{'expenseFen': 0, 'incomeFen': 0, 'count': 0};
  }
  final list = _asEntries(entries)
      .where(
        (Map<String, dynamic> e) =>
            (e['date'] ?? '').toString().substring(0, 10) == d,
      )
      .toList();
  var expenseFen = 0;
  var incomeFen = 0;
  for (final e in list) {
    final v = coreJsNumber(e['amountFen']).toInt();
    if (e['type'] == ledgerTypeIncome) {
      incomeFen += v;
    } else {
      expenseFen += v;
    }
  }
  return <String, dynamic>{
    'expenseFen': expenseFen,
    'incomeFen': incomeFen,
    'count': list.length,
  };
}

/// 分类占比（**默认只统计支出**；按金额降序；百分比保留 1 位小数且合计 = 100.0）。
List<Map<String, dynamic>> ledgerCategoryShare(
  Object? entries,
  Object? mKey, {
  String? type,
}) {
  final t = type == ledgerTypeIncome ? ledgerTypeIncome : ledgerTypeExpense;
  final list = ledgerMonthEntries(
    entries,
    mKey,
  ).where((Map<String, dynamic> e) => e['type'] == t).toList();
  final byCat = <String, Map<String, dynamic>>{};
  for (final e in list) {
    final id = (e['categoryId'] ?? '').toString();
    final row = byCat.putIfAbsent(
      id,
      () => <String, dynamic>{'categoryId': id, 'amountFen': 0, 'count': 0},
    );
    row['amountFen'] =
        (row['amountFen'] as int) + coreJsNumber(e['amountFen']).toInt();
    row['count'] = (row['count'] as int) + 1;
  }
  final rows = byCat.values.toList();
  rows.sort((Map<String, dynamic> a, Map<String, dynamic> b) {
    final am = a['amountFen'] as int;
    final bm = b['amountFen'] as int;
    if (bm != am) return bm.compareTo(am);
    return (a['categoryId'] as String).compareTo(b['categoryId'] as String);
  });
  var total = 0;
  for (final r in rows) {
    total += r['amountFen'] as int;
  }
  if (total == 0) return <Map<String, dynamic>>[];
  // 百分比：整数「十分位」→ 尾差由最大项吸收 → 合计恰好 100.0。
  final tenths = rows
      .map(
        (Map<String, dynamic> r) =>
            coreJsRound((r['amountFen'] as int) * 1000 / total),
      )
      .toList();
  var sum = 0;
  for (final t2 in tenths) {
    sum += t2;
  }
  var maxIdx = 0;
  for (var i = 1; i < rows.length; i++) {
    if ((rows[i]['amountFen'] as int) > (rows[maxIdx]['amountFen'] as int)) {
      maxIdx = i;
    }
  }
  tenths[maxIdx] = tenths[maxIdx] + (1000 - sum);
  for (var i = 0; i < rows.length; i++) {
    rows[i]['percent'] = tenths[i] / 10;
  }
  return rows;
}

/// Top 5 + 「其他（合并 N 类）」桶。
Map<String, dynamic> ledgerMergeCategoryShare(Object? shares) {
  final list = shares is List
      ? shares.map((dynamic e) => Map<String, dynamic>.from(e as Map)).toList()
      : <Map<String, dynamic>>[];
  final top = list.length <= ledgerTopCategories
      ? list
      : list.sublist(0, ledgerTopCategories);
  final rest = list.length <= ledgerTopCategories
      ? <Map<String, dynamic>>[]
      : list.sublist(ledgerTopCategories);
  final merged = <String, dynamic>{
    'amountFen': 0,
    'count': 0,
    'percent': 0,
    'names': <String>[],
    'categoryIds': <String>[],
    'kind': 'merged',
  };
  for (final r in rest) {
    merged['amountFen'] =
        (merged['amountFen'] as int) + coreJsNumber(r['amountFen']).toInt();
    merged['count'] =
        (merged['count'] as int) + coreJsNumber(r['count']).toInt();
    merged['percent'] =
        coreJsRound(
          ((merged['percent'] as double) +
                  coreJsNumber(r['percent']).toDouble()) *
              10,
        ) /
        10;
    final id = (r['categoryId'] ?? '').toString();
    (merged['names'] as List).add(id);
    (merged['categoryIds'] as List).add(id);
  }
  return <String, dynamic>{'top': top, 'merged': merged};
}

/// 近 6 个月趋势（**含当前月**，按时间升序；无数据月 = 0）。
List<Map<String, dynamic>> ledgerTrendMonths(
  Object? entries,
  String? todayIso,
) {
  final today = todayIso ?? '';
  if (today.isEmpty || !ledgerIsRealDate(today)) {
    return <Map<String, dynamic>>[];
  }
  final cur =
      int.parse(today.substring(0, 4)) * 12 +
      int.parse(today.substring(5, 7)) -
      1;
  final months = <String, Map<String, dynamic>>{};
  for (var i = ledgerTrendMonthCount - 1; i >= 0; i--) {
    final total = cur - i;
    final year = total ~/ 12;
    final month = total % 12 + 1;
    final key = '$year-${month.toString().padLeft(2, '0')}';
    months[key] = {'monthKey': key, 'expenseFen': 0, 'incomeFen': 0};
  }
  if (entries is List) {
    // 同一天的多笔流水只需校验一次日期，缓存仅在本次统计内有效。
    final days = <String, String>{};
    for (final entry in entries) {
      if (entry is! Map) continue;
      final date = entry['date']?.toString() ?? '';
      final key = days[date] ??= ledgerMonthKey(date);
      final row = months[key];
      if (row == null) continue;
      final field = entry['type'] == ledgerTypeIncome
          ? 'incomeFen'
          : 'expenseFen';
      row[field] =
          (row[field] as int) + coreJsNumber(entry['amountFen']).toInt();
    }
  }
  return months.values.toList();
}

/// 把 `wx.chooseMedia` 的 fail 回调归成三类。
String ledgerClassifyPickFail(Object? err) {
  final raw = (err is Map) ? err['errMsg'] : null;
  final msg = raw is String ? raw.toLowerCase() : '';
  if (msg.isEmpty || RegExp(r'cancel').hasMatch(msg)) {
    return ledgerPickFailCancel;
  }
  if (RegExp(r'auth|permission|privacy|deny|denied|scope').hasMatch(msg)) {
    return ledgerPickFailDenied;
  }
  return ledgerPickFailOther;
}
