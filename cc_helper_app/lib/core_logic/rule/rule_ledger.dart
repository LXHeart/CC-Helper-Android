// ============================================================================
// core_logic/rule/rule_ledger.dart —— 记账**规则兜底层**（L1 `ledger-ai.js` 移植）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.2「模块映射表」
//       （`ledger-ai.js` → `core_logic/rule/`；**全量**：提示词常量 + parseExtract +
//       ruleFallback）。
//
// 【映射来源】tool/l1_golden/source/utils/ledger-ai.js（历史业务规则兼容快照）
// 【护栏】tool/l1_golden/fixtures/rule.json ⇄ test/l1_golden/
//
// 【职责】
//   · `ruleLedgerFallback` —— **规则兜底**：大模型不可用时，从中文口语里抽
//     金额 / 日期 / 分类 / 备注（**抽不准就留空**，绝不填「看起来很合理的错值」）；
//   · `ruleLedgerParseExtract` —— **大模型抽取结果的归一化**（含日期/分类/备注校验）；
//   · `ruleLedgerParseImageExtract` —— 识图抽取结果的归一化（多一个 `kind`）。
//
// 【口径要点】
//   · 金额**全程整数「分」**；
//   · **相对日期由客户端按设备本地日期换算**（模型不该算）；
//   · **未来日期一律丢弃留空**（B3.4）；
//   · **集外分类一律映射到兜底类并置 `mapped = true`**（B2.7）。
// ============================================================================

import 'dart:convert';

import '../core/core.dart';
import '../ledger/ledger.dart';
import 'rule_ledger_data.dart';

/// 原因码（照搬 `ledger-ai.js` 的 `LEDGER_REASON`）。
const Map<String, String> ledgerReason = <String, String>{
  'AMOUNT_EMPTY': 'amount_empty',
  'AMOUNT_FORMAT': 'amount_format',
  'AMOUNT_RANGE': 'amount_range',
  'CATEGORY_MAPPED': 'category_mapped',
  'DATE_FUTURE': 'date_future',
  'DATE_INVALID': 'date_invalid',
  'NOTE_TOO_LONG': 'note_too_long',
};

/// 素材类型（照搬 `LEDGER_KIND`）。
const Map<String, String> ledgerKind = <String, String>{
  'SCREENSHOT': 'screenshot',
  'RECEIPT': 'receipt',
  'UNKNOWN': 'unknown',
};

/// 中文数字字符集（照搬 `CN_NUM_CLASS`）。
const String _cnNumClass = '零〇一二两三四五六七八九十百千万';

/// 货币符号的码位（`$` `€` `£` `¥` `￥`）。
const List<int> _currencyCodes = <int>[0x24, 0x20AC, 0xA3, 0xA5, 0xFFE5];

/// 模型返回的原始对象 → 对象（**坏结构 → null**，照搬 `toObject`）。
///
/// ⚠️ 模型可能回**带 ``` 围栏的 JSON 串** → 先剥围栏，再截取最外层 `{...}`。
Map<String, dynamic>? ruleLedgerToObject(Object? raw) {
  if (raw is Map) {
    final out = <String, dynamic>{};
    raw.forEach((Object? k, Object? v) {
      out[k.toString()] = v;
    });
    return out;
  }
  if (raw is String) {
    var s = raw
        .replaceFirst(RegExp(r'^\s*```(?:json)?', caseSensitive: false), '')
        .replaceFirst(RegExp(r'```\s*$'), '')
        .trim();
    final i = s.indexOf('{');
    final j = s.lastIndexOf('}');
    if (i >= 0 && j > i) s = s.substring(i, j + 1);
    try {
      final decoded = jsonDecode(s);
      if (decoded is Map) {
        final out = <String, dynamic>{};
        decoded.forEach((Object? k, Object? v) {
          out[k.toString()] = v;
        });
        return out;
      }
    } catch (_) {
      // 坏结构 → 走空值（不抛异常）。
    }
  }
  return null;
}

/// 全角 → 半角（照搬 `toHalfWidth`）。
String ruleLedgerToHalfWidth(String s) {
  final out = StringBuffer();
  for (final ch in s.split('')) {
    final c = ch.codeUnitAt(0);
    if (c >= 0xFF01 && c <= 0xFF5E) {
      out.writeCharCode(c - 0xFEE0);
    } else if (c == 0x3000) {
      out.write(' ');
    } else {
      out.write(ch);
    }
  }
  return out.toString();
}

/// 金额清洗（**只清格式，不改数值**）。
String ruleLedgerCleanAmountText(Object? v) {
  if (v == null) return '';
  var s = ruleLedgerToHalfWidth(v.toString());
  for (final code in _currencyCodes) {
    s = s.replaceAll(String.fromCharCode(code), '');
  }
  final words = <String>[...ledgerAmountUnit, ...ledgerCurrencyWord];
  for (final w in words) {
    if (w.isNotEmpty) s = s.replaceAll(w, '');
  }
  s = s.replaceAll(',', '').replaceAll(RegExp(r'\s+'), '');
  if (s.isNotEmpty && RegExp('^[$_cnNumClass]+\$').hasMatch(s)) {
    final v2 = coreCnToNum(s);
    if (v2 != null) s = v2.toString();
  }
  return s;
}

/// 可用于匹配分类的词（**分类名 + 别名**，按**长度降序**）。
///
/// ⚠️ **最长匹配优先**：「买衣服」必须先于「衣」命中。
List<Map<String, String>> get ruleLedgerCatWords {
  final arr = <Map<String, String>>[];
  ledgerCatNames.forEach((String id, String name) {
    arr.add(<String, String>{'word': name, 'id': id});
  });
  ledgerCatAlias.forEach((String word, String id) {
    arr.add(<String, String>{'word': word, 'id': id});
  });
  arr.sort(
    (Map<String, String> a, Map<String, String> b) =>
        b['word']!.length.compareTo(a['word']!.length),
  );
  return arr;
}

/// 文本里的分类（**最长匹配优先**；同位置命中多个 → 取更长的那个）。
///
/// 返回 `{id, word}`；没找到 → `{id: "", word: ""}`。
Map<String, String> ruleLedgerMatchCategory(Object? text) {
  final s = text == null ? '' : text.toString();
  if (s.isEmpty) return <String, String>{'id': '', 'word': ''};
  var bestId = '';
  var bestIdx = -1;
  var bestLen = 0;
  var bestWord = '';
  for (final w in ruleLedgerCatWords) {
    final word = w['word']!;
    if (word.isEmpty) continue;
    final idx = s.indexOf(word);
    if (idx < 0) continue;
    if (bestIdx < 0 ||
        idx < bestIdx ||
        (idx == bestIdx && word.length > bestLen)) {
      bestId = w['id']!;
      bestIdx = idx;
      bestLen = word.length;
      bestWord = word;
    }
  }
  return <String, String>{'id': bestId, 'word': bestWord};
}

/// 文本里找相对日期词（**最早出现的那个**）。
///
/// 返回 `{w, off}`；没有 → null。
Map<String, dynamic>? ruleLedgerMatchRelativeWord(Object? text) {
  final s = text == null ? '' : text.toString();
  if (s.isEmpty) return null;
  final list = <Map<String, dynamic>>[
    <String, dynamic>{'w': ledgerDateWord['today'], 'off': 0},
    <String, dynamic>{'w': ledgerDateWord['yesterday'], 'off': -1},
    <String, dynamic>{'w': ledgerDateWord['dayBefore'], 'off': -2},
    <String, dynamic>{'w': ledgerDateWord['tomorrow'], 'off': 1},
  ];
  Map<String, dynamic>? best;
  var bestIdx = -1;
  for (final it in list) {
    final w = it['w'];
    if (w is! String || w.isEmpty) continue;
    final idx = s.indexOf(w);
    if (idx >= 0 && (bestIdx < 0 || idx < bestIdx)) {
      best = it;
      bestIdx = idx;
    }
  }
  return best;
}

/// 相对日期词 → 绝对日期（**按设备本地日期换算**）。
String ruleLedgerShiftDate(String iso, int days) {
  if (!ledgerIsRealDate(iso)) return '';
  final d = coreFromIso(iso);
  if (d == null) return '';
  return coreToIso(coreAddDays(d, days));
}

/// 拼一个合法 ISO（**不合法就返回空串**）。
String ruleLedgerComposeIso(Object? y, Object? mo, Object? d) {
  final yy = int.tryParse(y.toString());
  final mm = int.tryParse(mo.toString());
  final dd = int.tryParse(d.toString());
  if (yy == null || mm == null || dd == null) return '';
  final iso =
      '$yy-${mm.toString().padLeft(2, '0')}-${dd.toString().padLeft(2, '0')}';
  return ledgerIsRealDate(iso) ? iso : '';
}

/// 模型给的日期 → 合法 ISO（**只做归一与校验，不做相对日期换算**）。
String ruleLedgerNormalizeIsoDate(Object? s, String? todayIso) {
  final str = (s == null ? '' : s.toString()).trim();
  if (str.isEmpty) return '';
  var m = RegExp(r'^(\d{4})[-/](\d{1,2})[-/](\d{1,2})$').firstMatch(str);
  if (m != null) {
    return ruleLedgerComposeIso(m.group(1), m.group(2), m.group(3));
  }
  m = RegExp(r'^(\d{4})年(\d{1,2})月(\d{1,2})日$').firstMatch(str);
  if (m != null) {
    return ruleLedgerComposeIso(m.group(1), m.group(2), m.group(3));
  }
  m = RegExp(r'^(\d{1,2})月(\d{1,2})日$').firstMatch(str);
  if (m != null) {
    final y = (todayIso == null || todayIso.isEmpty)
        ? ''
        : todayIso.substring(0, 4);
    if (y.isEmpty) return '';
    return ruleLedgerComposeIso(y, m.group(1), m.group(2));
  }
  return '';
}

/// 文本里扫**绝对日期**（`2026-10-24` / `10月24日`）。
Map<String, String> ruleLedgerFindIsoDateInText(
  Object? text,
  String? todayIso,
) {
  final s = text == null ? '' : text.toString();
  if (s.isEmpty) return <String, String>{'iso': '', 'text': ''};
  var m = RegExp(r'(\d{4})\s*[-/]\s*(\d{1,2})\s*[-/]\s*(\d{1,2})')
      .firstMatch(s);
  if (m != null) {
    return <String, String>{
      'iso': ruleLedgerComposeIso(m.group(1), m.group(2), m.group(3)),
      'text': m.group(0)!,
    };
  }
  m = RegExp(r'(\d{1,2})\s*月\s*(\d{1,2})\s*[日号]').firstMatch(s);
  if (m != null) {
    final y = (todayIso == null || todayIso.isEmpty)
        ? ''
        : todayIso.substring(0, 4);
    if (y.isEmpty) return <String, String>{'iso': '', 'text': ''};
    return <String, String>{
      'iso': ruleLedgerComposeIso(y, m.group(1), m.group(2)),
      'text': m.group(0)!,
    };
  }
  return <String, String>{'iso': '', 'text': ''};
}

/// 解析日期（**相对日期由客户端算；未来日期一律丢弃留空**）。
Map<String, String> ruleLedgerResolveDate(
  Object? rawDate,
  String todayIso,
  Object? rawText,
) {
  final s = (rawDate == null ? '' : rawDate.toString()).trim();
  if (s.isNotEmpty) {
    final rel = ruleLedgerMatchRelativeWord(s);
    if (rel != null) {
      final iso = ruleLedgerShiftDate(todayIso, (rel['off'] as num).toInt());
      if (iso.isEmpty) {
        return <String, String>{
          'date': '',
          'code': ledgerReason['DATE_INVALID']!,
        };
      }
      if (iso.compareTo(todayIso) > 0) {
        return <String, String>{
          'date': '',
          'code': ledgerReason['DATE_FUTURE']!,
        };
      }
      return <String, String>{'date': iso, 'code': ''};
    }
  }
  if (s.isNotEmpty) {
    final iso = ruleLedgerNormalizeIsoDate(s, todayIso);
    if (iso.isEmpty) {
      return <String, String>{
        'date': '',
        'code': ledgerReason['DATE_INVALID']!,
      };
    }
    if (iso.compareTo(todayIso) > 0) {
      return <String, String>{'date': '', 'code': ledgerReason['DATE_FUTURE']!};
    }
    return <String, String>{'date': iso, 'code': ''};
  }
  final rel2 = ruleLedgerMatchRelativeWord(rawText);
  if (rel2 != null) {
    final iso = ruleLedgerShiftDate(todayIso, (rel2['off'] as num).toInt());
    if (iso.isEmpty) {
      return <String, String>{
        'date': '',
        'code': ledgerReason['DATE_INVALID']!,
      };
    }
    if (iso.compareTo(todayIso) > 0) {
      return <String, String>{'date': '', 'code': ledgerReason['DATE_FUTURE']!};
    }
    return <String, String>{'date': iso, 'code': ''};
  }
  final abs2 = ruleLedgerFindIsoDateInText(rawText, todayIso);
  if (abs2['iso']!.isNotEmpty) {
    if (abs2['iso']!.compareTo(todayIso) > 0) {
      return <String, String>{'date': '', 'code': ledgerReason['DATE_FUTURE']!};
    }
    return <String, String>{'date': abs2['iso']!, 'code': ''};
  }
  return <String, String>{'date': '', 'code': ''};
}

/// 解析分类（**集外 → 兜底类 + `mapped = true`**）。
Map<String, dynamic> ruleLedgerResolveCategory(
  Object? rawCat,
  String type,
  Object? rawText,
) {
  final s = (rawCat == null ? '' : rawCat.toString()).trim();
  if (s.isNotEmpty) {
    if (ledgerIsCategory(s, type)) {
      return <String, dynamic>{'id': s, 'mapped': false, 'word': ''};
    }
    final byName = ledgerCatNames[s];
    if (byName != null && ledgerIsCategory(byName, type)) {
      return <String, dynamic>{'id': byName, 'mapped': false, 'word': s};
    }
    final hit = ruleLedgerMatchCategory(s);
    if (hit['id']!.isNotEmpty && ledgerIsCategory(hit['id'], type)) {
      return <String, dynamic>{
        'id': hit['id'],
        'mapped': false,
        'word': hit['word']!,
      };
    }
    final norm = ledgerNormalizeCategory('', type);
    return <String, dynamic>{...norm, 'word': ''};
  }
  final hit2 = ruleLedgerMatchCategory(rawText);
  if (hit2['id']!.isNotEmpty && ledgerIsCategory(hit2['id'], type)) {
    return <String, dynamic>{
      'id': hit2['id'],
      'mapped': false,
      'word': hit2['word']!,
    };
  }
  final norm = ledgerNormalizeCategory('', type);
  return <String, dynamic>{...norm, 'word': ''};
}

/// 备注归一（**超长就留空**，不静默截断）。
Map<String, String> ruleLedgerNormalizeNote(Object? rawNote) {
  final s = (rawNote == null ? '' : rawNote.toString()).trim();
  if (s.isEmpty) return <String, String>{'text': '', 'code': ''};
  if (s.length > ledgerNoteMax) {
    return <String, String>{'text': '', 'code': ledgerReason['NOTE_TOO_LONG']!};
  }
  return <String, String>{'text': s, 'code': ''};
}

/// 把日期片段摘掉（**否则「2026-10-24」里的数字会被当成金额**）。
String ruleLedgerStripDateParts(Object? text) {
  var t = text == null ? '' : text.toString();
  t = t.replaceAll(RegExp(r'\d{4}\s*[-/]\s*\d{1,2}\s*[-/]\s*\d{1,2}'), ' ');
  t = t.replaceAll(RegExp(r'\d{1,2}\s*月\s*\d{1,2}\s*[日号]'), ' ');
  t = t.replaceAll(RegExp(r'\d{1,2}\s*[月年]'), ' ');
  return t;
}

/// 匹配片段后面若紧跟单位词（「五十**块**」）→ 一并算进「抽到的金额片段」。
String ruleLedgerWithTrailingUnit(
  String t,
  RegExpMatch m,
  List<String> unitList,
) {
  final after = t.substring(m.end);
  for (final u in unitList) {
    if (u.isNotEmpty && after.startsWith(u)) return '${m.group(0)}$u';
  }
  return m.group(0)!;
}

// 听写会把整数部分转成数字，保留中文角位。如 32块五、45块六毛。
final _mixedCurrency = RegExp(
  r'(?<![0-9.])(\d+)\s*[元块]\s*([零〇一二两三四五六七八九])(?:毛|角)?(?=$|[，,。；;、！!\s]|然后|还有|和)',
);

String _mixedValue(Match m) => '${m[1]}.${coreCnToNum(m[2])}';

/// 只在解析金额时统一口语角位，保留原始转写。
String normalizeMixedCurrency(String input) =>
    input.replaceAllMapped(_mixedCurrency, (m) => '${_mixedValue(m)}元');

/// 兜底抽金额（**中文口语**：「二十三块五」= 23.5 元）。
Map<String, dynamic> ruleLedgerFallbackAmount(Object? text) {
  final t = ruleLedgerStripDateParts(text);
  if (t.trim().isEmpty) {
    return <String, dynamic>{'fen': 0, 'seen': false, 'code': '', 'text': ''};
  }
  final mixed = _mixedCurrency.firstMatch(t);
  if (mixed != null) {
    final p = ledgerParseAmount(_mixedValue(mixed));
    return <String, dynamic>{
      'fen': p['ok'] == true ? p['fen'] : 0,
      'seen': true,
      'code': p['ok'] == true ? '' : p['err'],
      'text': mixed[0]!,
    };
  }
  final unitCls = ledgerAmountUnit.join();
  if (unitCls.isNotEmpty) {
    final reBlock = RegExp('(\\d+)\\s*([$unitCls])\\s*(\\d)');
    var m = reBlock.firstMatch(t);
    if (m != null) {
      final dec = '${m.group(1)}.${m.group(3)}';
      final p = ledgerParseAmount(dec);
      return <String, dynamic>{
        'fen': p['ok'] == true ? p['fen'] : 0,
        'seen': true,
        'code': p['ok'] == true ? '' : p['err'],
        'text': ruleLedgerWithTrailingUnit(t, m, ledgerAmountUnit),
      };
    }
    final reCn = RegExp(
      '([$_cnNumClass]+)\\s*([$unitCls])\\s*([$_cnNumClass])',
    );
    m = reCn.firstMatch(t);
    if (m != null) {
      final base = coreCnToNum(m.group(1));
      final digit = coreCnToNum(m.group(3));
      if (base != null && digit != null && digit >= 0 && digit < 10) {
        final dec = '$base.$digit';
        final p = ledgerParseAmount(dec);
        return <String, dynamic>{
          'fen': p['ok'] == true ? p['fen'] : 0,
          'seen': true,
          'code': p['ok'] == true ? '' : p['err'],
          'text': ruleLedgerWithTrailingUnit(t, m, ledgerAmountUnit),
        };
      }
    }
  }
  var m = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(t);
  if (m != null) {
    final p = ledgerParseAmount(m.group(1));
    return <String, dynamic>{
      'fen': p['ok'] == true ? p['fen'] : 0,
      'seen': true,
      'code': p['ok'] == true ? '' : p['err'],
      'text': ruleLedgerWithTrailingUnit(t, m, ledgerAmountUnit),
    };
  }
  m = RegExp('([$_cnNumClass]+)').firstMatch(t);
  if (m != null) {
    final v = coreCnToNum(m.group(1));
    if (v != null) {
      final p = ledgerParseAmount(v.toString());
      return <String, dynamic>{
        'fen': p['ok'] == true ? p['fen'] : 0,
        'seen': true,
        'code': p['ok'] == true ? '' : p['err'],
        'text': ruleLedgerWithTrailingUnit(t, m, ledgerAmountUnit),
      };
    }
  }
  return <String, dynamic>{'fen': 0, 'seen': false, 'code': '', 'text': ''};
}

/// 原文里是不是在讲收入。
bool ruleLedgerMatchIncome(Object? text) {
  final s = text == null ? '' : text.toString();
  for (final w in ledgerIncomeWord) {
    if (w.isNotEmpty && s.contains(w)) return true;
  }
  return false;
}

/// 备注里要抹掉的标点（含中文标点与常见 ASCII 标点）。
const Set<int> _notePunctCodes = <int>{
  0x2C,
  0x2E,
  0x21,
  0x3F,
  0x3B,
  0x3A,
  0x27,
  0x22,
  0x28,
  0x29,
  0x5B,
  0x5D,
  0x7B,
  0x7D,
  0xFF0C,
  0x3002,
  0xFF01,
  0xFF1F,
  0xFF1B,
  0xFF1A,
  0x3001,
  0x201C,
  0x201D,
  0x2018,
  0x2019,
  0x300A,
  0x300B,
  0x3010,
  0x3011,
  0xFF08,
  0xFF09,
};

/// 抹掉标点与多余空白（**只影响备注**）。
String ruleLedgerStripNotePunct(String s) {
  final out = StringBuffer();
  for (final ch in s.split('')) {
    final cc = ch.codeUnitAt(0);
    if (cc == 32 || cc == 9 || cc == 10 || cc == 13) {
      out.write(' ');
      continue;
    }
    if (_notePunctCodes.contains(cc)) {
      out.write(' ');
      continue;
    }
    out.write(ch);
  }
  return out.toString().trim();
}

/// 兜底抽备注（**只抹日期词、金额片段与虚词**）。
String ruleLedgerFallbackNote(
  Object? text,
  String? amountText,
  String? dateWord,
) {
  var t = text == null ? '' : text.toString();
  if (dateWord != null && dateWord.isNotEmpty) t = t.replaceAll(dateWord, ' ');
  if (amountText != null && amountText.isNotEmpty) {
    t = t.replaceAll(amountText, ' ');
  }
  for (final w in ledgerFillerWord) {
    if (w.isNotEmpty) t = t.replaceAll(w, ' ');
  }
  t = ruleLedgerStripNotePunct(t);
  if (t.isEmpty) return '';
  if (t.length > ledgerNoteMax) return '';
  return t;
}

/// 规则兜底：从中文口语文本里抽金额 / 日期 / 分类 / 备注。
///
/// ⚠️ **抽不准就留空** —— 绝不填「看起来很合理的错值」。
Map<String, dynamic> ruleLedgerFallback(Object? text, String todayIso) {
  final s = text == null ? '' : text.toString();
  final reasons = <Map<String, String>>[];
  final out = <String, dynamic>{
    'type': ledgerTypeExpense,
    'amountFen': 0,
    'categoryId': ledgerDefaultCategoryId(ledgerTypeExpense),
    'categoryMapped': false,
    'date': '',
    'note': '',
    'reasons': reasons,
  };
  if (s.trim().isEmpty) return out;

  // ① 收支。
  out['type'] = ruleLedgerMatchIncome(s) ? ledgerTypeIncome : ledgerTypeExpense;

  // ② 金额。
  final amt = ruleLedgerFallbackAmount(s);
  out['amountFen'] = amt['fen'];
  if ((amt['fen'] as int) == 0) {
    reasons.add(<String, String>{
      'field': 'amount',
      'code': amt['seen'] == true
          ? ((amt['code'] as String).isEmpty
                ? ledgerReason['AMOUNT_FORMAT']!
                : amt['code'] as String)
          : ledgerReason['AMOUNT_EMPTY']!,
    });
  }

  // ③ 分类（**认不出就归兜底类**）。
  final hit = ruleLedgerMatchCategory(s);
  if (hit['id']!.isNotEmpty &&
      ledgerIsCategory(hit['id'], out['type'] as String)) {
    out['categoryId'] = hit['id'];
  } else {
    out['categoryId'] = ledgerDefaultCategoryId(out['type'] as String);
    out['categoryMapped'] = true;
    reasons.add(<String, String>{
      'field': 'category',
      'code': ledgerReason['CATEGORY_MAPPED']!,
    });
  }

  // ④ 日期（**相对日期按设备本地日期算；未来日期丢弃**）。
  final rel = ruleLedgerMatchRelativeWord(s);
  var dateWord = '';
  var dateText = '';
  if (rel != null) {
    dateWord = rel['w'] as String;
    final iso = ruleLedgerShiftDate(todayIso, (rel['off'] as num).toInt());
    if (iso.isEmpty) {
      reasons.add(<String, String>{
        'field': 'date',
        'code': ledgerReason['DATE_INVALID']!,
      });
    } else if (iso.compareTo(todayIso) > 0) {
      reasons.add(<String, String>{
        'field': 'date',
        'code': ledgerReason['DATE_FUTURE']!,
      });
    } else {
      out['date'] = iso;
    }
  } else {
    final abs = ruleLedgerFindIsoDateInText(s, todayIso);
    if (abs['iso']!.isNotEmpty) {
      dateText = abs['text']!;
      if (abs['iso']!.compareTo(todayIso) > 0) {
        reasons.add(<String, String>{
          'field': 'date',
          'code': ledgerReason['DATE_FUTURE']!,
        });
      } else {
        out['date'] = abs['iso'];
      }
    }
  }

  // ⑤ 备注。
  out['note'] = ruleLedgerFallbackNote(
    s,
    amt['text'] as String?,
    dateWord.isNotEmpty ? dateWord : dateText,
  );
  return out;
}

/// 语音抽取结果归一化（**大模型主路径**）。
Map<String, dynamic> ruleLedgerParseExtract(
  Object? raw,
  String todayIso,
  Object? rawText,
) {
  return _parseCommon(raw, todayIso, rawText, false);
}

/// 识图抽取结果归一化（**大模型主路径**；多一个 `kind`，备注带商户名兜底）。
Map<String, dynamic> ruleLedgerParseImageExtract(
  Object? raw,
  String todayIso,
  Object? rawText,
) {
  return _parseCommon(raw, todayIso, rawText, true);
}

/// [ruleLedgerParseExtract] / [ruleLedgerParseImageExtract] 的共同实现。
Map<String, dynamic> _parseCommon(
  Object? raw,
  String todayIso,
  Object? rawText,
  bool isImage,
) {
  final model = ruleLedgerToObject(raw) ?? <String, dynamic>{};
  final text = rawText == null ? '' : rawText.toString();
  final reasons = <Map<String, String>>[];
  final out = <String, dynamic>{
    'type': ledgerTypeExpense,
    'amountFen': 0,
    'categoryId': ledgerDefaultCategoryId(ledgerTypeExpense),
    'categoryMapped': false,
    'date': '',
    'note': '',
    'rawText': text,
    'reasons': reasons,
  };
  if (isImage) out['kind'] = ledgerKind['UNKNOWN'];

  // ① 收支（认不出来按「支出」）。
  final t = (model['type'] ?? '').toString().trim().toLowerCase();
  out['type'] = t == 'income' ? ledgerTypeIncome : ledgerTypeExpense;

  // ② 金额（**抽不准就留空**）。
  final amtText = ruleLedgerCleanAmountText(model['amount']);
  if (amtText.isEmpty) {
    reasons.add(<String, String>{
      'field': 'amount',
      'code': ledgerReason['AMOUNT_EMPTY']!,
    });
  } else {
    final p = ledgerParseAmount(amtText);
    if (p['ok'] == true) {
      out['amountFen'] = p['fen'];
    } else {
      reasons.add(<String, String>{
        'field': 'amount',
        'code': p['err'] as String,
      });
    }
  }

  // ③ 分类。
  final cat = ruleLedgerResolveCategory(
    model['category'],
    out['type'] as String,
    text,
  );
  out['categoryId'] = cat['id'];
  out['categoryMapped'] = cat['mapped'];
  if (cat['mapped'] == true) {
    reasons.add(<String, String>{
      'field': 'category',
      'code': ledgerReason['CATEGORY_MAPPED']!,
    });
  }

  // ④ 日期（**未来日期丢弃留空**）。
  final dv = ruleLedgerResolveDate(model['date'], todayIso, text);
  out['date'] = dv['date'];
  if ((dv['code'] as String).isNotEmpty) {
    reasons.add(<String, String>{
      'field': 'date',
      'code': dv['code'] as String,
    });
  }

  // ⑤ 备注（识图时**商户名兜底**）。
  var note = ruleLedgerNormalizeNote(model['note']);
  if ((note['text'] as String).isEmpty && isImage) {
    final merchant = (model['merchant'] ?? '').toString().trim();
    if (merchant.isNotEmpty) note = ruleLedgerNormalizeNote(merchant);
  }
  out['note'] = note['text'];
  if ((note['code'] as String).isNotEmpty) {
    reasons.add(<String, String>{
      'field': 'note',
      'code': note['code'] as String,
    });
  }

  // ⑥ 素材类型（闭集）。
  if (isImage) {
    final k = (model['kind'] ?? '').toString().trim().toLowerCase();
    if (k == ledgerKind['SCREENSHOT'] || k == ledgerKind['RECEIPT']) {
      out['kind'] = k;
    } else {
      out['kind'] = ledgerKind['UNKNOWN'];
    }
  }
  return out;
}
