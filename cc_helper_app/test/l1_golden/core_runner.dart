// ============================================================================
// test/l1_golden/core_runner.dart —— `core` 模块的 Dart 侧金样本路由
// ----------------------------------------------------------------------------
// 【契约】fixture 的 `id` 形态 = `<module>/<fn>[#<序号>]`；
//   本文件提供 `core/<fn>` → 「用 fixture 的 input 调用 Dart 实现」的路由。
//
// 【纪律】
//   · **只调 `lib/core_logic/core/core.dart` 的公开实现**，不重写业务逻辑；
//   · 日期入参（fixture 里是 ISO 串）统一经 [_date] 转成**本地** DateTime
//     —— 与 JS 的 `new Date(年, 月-1, 日)`（本地构造）同口径；
//   · 输出统一经 `goldenComparable` 归一（DateTime → `yyyy-MM-dd`）。
// ============================================================================

import 'dart:async';
import 'dart:convert';

import 'package:cc_helper_app/core_logic/core/core.dart';

/// 金样本路由体（**同步或异步皆可**；消费方统一 `await`）。
///
/// ⚠️ **为什么是 `FutureOr`**：路由体既有同步函数也有 `async` 函数；
///   声明成 `Object?` 会让消费方的 `await` 落在「非 Future」类型上
///   （`await_only_futures`）→ 用 `FutureOr` 表达「可能是 Future」。
typedef GoldenRunner = FutureOr<Object?> Function(Object? input);

/// fixture 的 ISO 日期串 → 本地 DateTime（与 JS 本地构造同口径）。
DateTime? _date(Object? value) {
  if (value == null) return null;
  if (value is! String) return null;
  final parsed = DateTime.tryParse(value);
  if (parsed == null) return null;
  return parsed.isUtc ? parsed.toLocal() : parsed;
}

/// fixture 的 Map → `Map<String, dynamic>`。
Map<String, dynamic> _map(Object? value) {
  if (value is Map) {
    final out = <String, dynamic>{};
    value.forEach((Object? k, Object? v) {
      out[k.toString()] = v;
    });
    return out;
  }
  return <String, dynamic>{};
}

/// fixture 的 List → `List<dynamic>`。
List<dynamic> _list(Object? value) =>
    value is List ? value.cast<dynamic>() : <dynamic>[];

/// `core` 模块的路由表（键 = fixture id 里的 `<fn>` 段）。
Map<String, GoldenRunner> coreRunners() {
  final map = <String, GoldenRunner>{};

  map['pad'] = (input) => corePad(input is num ? input : coreJsNumber(input));

  map['toISO'] = (input) => coreToIso(_date(input));

  map['fromISO'] = (input) =>
      coreToIso(coreFromIso(input is String ? input : ''));

  map['today'] = (input) => coreToIso(coreToday());

  map['addDays'] = (input) {
    final l = _list(input);
    return coreToIso(coreAddDays(_date(l[0])!, (l[1] as num).toInt()));
  };

  map['addMonths'] = (input) {
    final l = _list(input);
    return coreToIso(coreAddMonths(_date(l[0])!, (l[1] as num).toInt()));
  };

  map['addYears'] = (input) {
    final l = _list(input);
    return coreToIso(coreAddYears(_date(l[0])!, (l[1] as num).toInt()));
  };

  map['daysBetween'] = (input) {
    final l = _list(input);
    return coreDaysBetween(
      coreFromIso(l[0].toString())!,
      coreFromIso(l[1].toString())!,
    );
  };

  map['calcExpiry'] = (input) {
    final l = _list(input);
    final r = coreCalcExpiry(l[0].toString(), l[1], l[2].toString());
    return r == null ? null : coreToIso(r);
  };

  map['calcOpenExpiry'] = (input) {
    final l = _list(input);
    final r = coreCalcOpenExpiry(l[0]?.toString(), l[1]);
    return r == null ? null : coreToIso(r);
  };

  map['openExpiryOf'] = (input) {
    final r = coreOpenExpiryOf(_map(input));
    return r == null ? null : coreToIso(r);
  };

  map['validDirectExpiry'] = (input) {
    final r = coreValidDirectExpiry(input);
    return r == null ? null : coreToIso(r);
  };

  map['effectiveExpiry'] = (input) {
    final r = coreEffectiveExpiry(_map(input));
    if (r == null) return null;
    return <String, dynamic>{
      'date': coreToIso(r['date'] as DateTime?),
      'source': r['source'],
    };
  };

  map['statusOf'] = (input) {
    final l = _list(input);
    return coreStatusOf((l[0] as num).toInt(), (l[1] as num).toInt());
  };

  map['reachedBuckets'] = (input) {
    final l = _list(input);
    return coreReachedBuckets((l[0] as num).toInt(), (l[1] as num).toInt());
  };

  map['alertBucket'] = (input) {
    final l = _list(input);
    return coreAlertBucket((l[0] as num).toInt(), (l[1] as num).toInt());
  };

  map['hasBit'] = (input) {
    final l = _list(input);
    return coreHasBit(l[0], l[1].toString());
  };

  map['addBit'] = (input) {
    final l = _list(input);
    return coreAddBit(l[0], l[1].toString());
  };

  map['fmtRemain'] = (input) =>
      coreFmtRemain(input is num ? input.toInt() : null);

  map['fmtShelf'] = (input) {
    final l = _list(input);
    return coreFmtShelf(l[0], l[1]);
  };

  map['groupComplete'] = (input) {
    final l = _list(input);
    return coreGroupComplete(l[0], l[1]);
  };

  map['groupHasValue'] = (input) => coreGroupHasValue(input);

  map['isHalfGroup'] = (input) => coreIsHalfGroup(_map(input));

  map['cnToNum'] = (input) => coreCnToNum(input);

  map['isoFromCn'] = (input) {
    final l = _list(input);
    return coreIsoFromCn(l[0], l[1], l[2]);
  };

  // compoundTail：入参 = {text, which}；两侧用**同一份正则**取匹配后调用。
  final shelfRegex = RegExp(
    r'(保质期|保质|有效期)\s*(是|为|有)?\s*([零〇一二三四五六七八九十两0-9]{1,4})\s*个?\s*(年|月|天|日)',
  );
  final openRegex = RegExp(
    r'(开封后|开封以后|开封之后|开封)\s*(期限)?\s*(能放|可放|可以放|还能用|能使用)?\s*'
    r'(是|为|有)?\s*([零〇一二三四五六七八九十两0-9]{1,4})\s*个?\s*(年|月|天|日)',
  );
  map['compoundTail'] = (input) {
    final m = _map(input);
    final text = m['text']?.toString() ?? '';
    final re = m['which'] == 'open' ? openRegex : shelfRegex;
    return coreCompoundTail(text, re.firstMatch(text));
  };

  map['parseVoiceText'] = (input) => coreParseVoiceText(input);

  map['applyVoiceToForm'] = (input) {
    final m = _map(input);
    final form = _map(m['form']);
    final filled = coreApplyVoiceToForm(form, _map(m['parsed']));
    return <String, dynamic>{'filled': filled, 'form': form};
  };

  map['normalizeExtracted'] = (input) => coreNormalizeExtracted(input);

  map['mergeExtracted'] = (input) {
    final l = _list(input);
    return coreMergeExtracted(
      l.isEmpty ? null : l[0],
      l.length < 2 ? null : l[1],
    );
  };

  map['classifyVoiceResult'] = (input) {
    final l = _list(input);
    final filled = l[1] == null
        ? null
        : _list(l[1]).map((Object? e) => e.toString()).toList();
    return coreClassifyVoiceResult(
      l.isEmpty ? null : l[0],
      filled,
      l[2] == true,
    );
  };

  map['escapeHTML'] = (input) => coreEscapeHtml(input);

  map['classifyAiError'] = (input) => coreClassifyAiError(input);

  map['decorate'] = (input) {
    final m = _map(input);
    setDB(_map(m['db']));
    final d = coreDecorate(_map(m['item']));
    return <String, dynamic>{
      'id': d['id'],
      'expiryISO': d['expiryISO'],
      'days': d['days'],
      'status': d['status'],
      'catName': d['catName'],
      'openBased': d['openBased'],
      'directBased': d['directBased'],
    };
  };

  map['statCount'] = (input) {
    final m = _map(input);
    setDB(_map(m['db']));
    return coreStatCount(
      m['cat'].toString(),
      m['status'].toString(),
      noDemo: m['noDemo'] == true,
    );
  };

  map['unreadAlerts'] = (input) {
    final m = _map(input);
    setDB(_map(m['db']));
    return coreUnreadAlerts().map((Map<String, dynamic> d) => d['id']).toList();
  };

  map['inDND'] = (input) {
    final m = _map(input);
    setDB(_map(m['db']));
    return coreInDnd();
  };

  map['canDeleteCategory'] = (input) {
    final m = _map(input);
    setDB(_map(m['db']));
    return coreCanDeleteCategory(m['id']);
  };

  map['cdClass'] = (input) => coreCdClass(input.toString());

  map['daysParts'] = (input) =>
      coreDaysParts(input is num ? input.toInt() : null);

  map['blankForm'] = (input) => coreBlankForm();

  map['relDays'] = (input) {
    final ts = input is num ? input.toInt() : 0;
    return coreRelDays(coreNow().millisecondsSinceEpoch - ts);
  };

  map['lastShelfOf'] = (input) {
    final m = _map(input);
    setDB(_map(m['db']));
    return coreLastShelfOf(m['catId']);
  };

  map['applyBatchDefaults'] = (input) {
    final m = _map(input);
    setDB(_map(m['db']));
    return coreApplyBatchDefaults(_map(m['form']));
  };

  map['exportPayload'] = (input) {
    final m = _map(input);
    setDB(_map(m['db']));
    return jsonDecode(coreExportPayload());
  };

  map['findTool'] = (input) => coreFindTool(input.toString());

  map['solveBack'] = (input) {
    final l = _list(input);
    return coreSolveBack(_date(l[0])!, l[1], l[2].toString());
  };

  map['solveProd'] = (input) {
    final l = _list(input);
    return coreSolveProd((l[0] as num).toInt(), l[1], l[2].toString());
  };

  map['TRACK_ALLOWED'] = (input) => coreTrackAllowed;
  map['TRACK_ENUMS'] = (input) => coreTrackEnums;

  // buildSeed：id 含随机后ixes → 两侧统一规整为 `seed_<序号>`。
  map['buildSeed'] = (input) {
    final out = <Map<String, dynamic>>[];
    final seed = coreBuildSeed();
    for (var i = 0; i < seed.length; i++) {
      out.add(<String, dynamic>{...seed[i], 'id': 'seed_$i'});
    }
    return out;
  };

  return map;
}
