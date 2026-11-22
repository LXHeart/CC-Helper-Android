// ============================================================================
// test/l1_golden/kit_runner.dart —— `kit` 模块的 Dart 侧金样本路由
// ----------------------------------------------------------------------------
// 【契约】fixture 的 `id` 形态 = `kit/<fn>[#<序号>]`；同一 fn 下用 `input.*`
//   区分场景（与 Node 侧用例一一对应）。
// 【纪律】只调 `lib/core_logic/kit/` 的公开实现。
// ============================================================================

import 'dart:async';
import 'package:cc_helper_app/core_logic/kit/dev_tools.dart';
import 'package:cc_helper_app/core_logic/kit/kit.dart';

/// 金样本路由体（**同步或异步皆可**；消费方统一 `await`）。
///
/// ⚠️ **为什么是 `FutureOr`**：路由体既有同步函数也有 `async` 函数；
///   声明成 `Object?` 会让消费方的 `await` 落在「非 Future」类型上
///   （`await_only_futures`）→ 用 `FutureOr` 表达「可能是 Future」。
typedef GoldenRunner = FutureOr<Object?> Function(Object? input);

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
List<dynamic> _list(Object? value) => value is List ? value : <dynamic>[];

/// `kit` 模块的路由表。
Map<String, GoldenRunner> kitRunners() {
  final map = <String, GoldenRunner>{};

  map['catalog'] = (input) {
    return <String, dynamic>{
      'tool': kitTool,
      'cats': kitCats,
      'itemCount': kitItems.length,
      'itemIds': kitItems.map((KitItem i) => i.id).toList(),
      'catCounts': kitCats
          .map((String cat) => <String, dynamic>{
                'cat': cat,
                'count': kitItemsOfCat(cat).length,
              })
          .toList(),
    };
  };

  map['findItem'] = (input) {
    final m = _map(input);
    final it = kitFindItem((m['id'] ?? '') as String);
    return <String, dynamic>{
      'found': it != null,
      'item': it?.toMap(),
    };
  };

  map['searchItems'] = (input) {
    final m = _map(input);
    final list = _list(m['list'])
        .map((dynamic e) => _map(e))
        .toList();
    final byName = kitSearchItems(list, m['q'], m['cat']);
    final byKw = kitSearchItems(list, '关键词', 'all');
    final byCat = kitSearchItems(list, '', 'dev');
    return <String, dynamic>{
      'count': byName.length,
      'ids': byName.map((Map<String, dynamic> i) => i['id']).toList(),
      'kwCount': byKw.length,
      'catCount': byCat.length,
      'catIds': byCat.map((Map<String, dynamic> i) => i['id']).toList(),
    };
  };

  map['recommendedItems'] = (input) {
    final m = _map(input);
    final rec = kitRecommendedItems(
      kitItems.map((KitItem i) => i.toMap()).toList(),
      m['n'],
    );
    return <String, dynamic>{
      'count': rec.length,
      'ids': rec.map((Map<String, dynamic> i) => i['id']).toList(),
      'allLive': rec.every((Map<String, dynamic> i) => i['status'] == 'live'),
    };
  };

  map['units'] = (input) {
    return <String, dynamic>{
      'cats': kitUnitCats(),
      'length': kitUnitOf('length', 'km')!.k,
      'weight': kitUnitOf('weight', 'jin')!.k,
      'missing': kitUnitOf('length', 'nope'),
      'missingCat': kitUnitOf('nope', 'km'),
    };
  };

  map['convert'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'value': kitConvert(
        m['value'],
        (m['cat'] ?? '') as String,
        (m['from'] ?? '') as String,
        (m['to'] ?? '') as String,
      ),
    };
  };

  map['convertTemp'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'value': kitConvertTemp(
        m['celsius'],
        (m['from'] ?? '') as String,
        (m['to'] ?? '') as String,
      ),
    };
  };

  map['fmtNum'] = (input) {
    final m = _map(input);
    final d = m['digits'];
    return <String, dynamic>{
      'out': kitFmtNum(m['v'], d),
    };
  };

  map['fmtTemp'] = (input) {
    final m = _map(input);
    return <String, dynamic>{'out': kitFmtTemp(m['v'])};
  };

  map['calcBMI'] = (input) {
    final m = _map(input);
    return <String, dynamic>{'bmi': kitCalcBMI(m['kg'], m['cm'])};
  };

  map['bmiLevel'] = (input) {
    final m = _map(input);
    return <String, dynamic>{'level': kitBmiLevel(m['bmi'])};
  };

  map['dateDiff'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'result': kitDateDiff(m['start'], m['end']),
    };
  };

  map['daysFromToday'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'days': kitDaysFromToday(m['today'], m['target']),
    };
  };

  map['daysToBirthday'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'days': kitDaysToBirthday(m['today'], m['bmd']),
    };
  };

  map['parseYMD'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'ok': kitParseYmd(m['s']) != null,
    };
  };

  map['seedOf'] = (input) {
    final m = _map(input);
    return <String, dynamic>{'seed': kitSeedOf(m['s'])};
  };

  map['rand01'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'v': kitRand01((m['seed'] as num?)?.toInt() ?? 0),
    };
  };

  map['pickBySeed'] = (input) {
    final m = _map(input);
    final items = _list(m['items']);
    final p = kitPickBySeed(items, m['seed']);
    if (p == null) {
      return <String, dynamic>{'result': null};
    }
    return <String, dynamic>{
      'item': p['item'],
      'index': p['index'],
      'total': p['total'],
      'seed': p['seed'],
    };
  };

  map['pickNext'] = (input) {
    final m = _map(input);
    final items = _list(m['items']);
    final next = kitPickNext(items, m['seed'], m['index']);
    if (next == null) {
      return <String, dynamic>{'result': null};
    }
    final back = kitPickBySeed(items, next['seed'])!;
    return <String, dynamic>{
      'item': next['item'],
      'index': next['index'],
      'total': next['total'],
      'seed': next['seed'],
      'reproducible': back['index'] == next['index'],
    };
  };

  map['prepareCandidates'] = (input) {
    final m = _map(input);
    final raw = m['raw'] is List
        ? _list(m['raw'])
        : List<dynamic>.generate(
            (m['rawCount'] as num?)?.toInt() ?? 0,
            (int i) => 'i$i',
          );
    final p = kitPrepareCandidates(raw);
    final items = _list(p['items']);
    return <String, dynamic>{
      'items': p['items'],
      'total': p['total'],
      'capped': p['capped'],
      'itemCount': items.length,
      'first': items.isEmpty ? null : items.first,
      'last': items.isEmpty ? null : items.last,
    };
  };

  map['parseSeed'] = (input) {
    final m = _map(input);
    return <String, dynamic>{'result': kitParseSeed(m['text'])};
  };

  map['mortgagePlan'] = (input) {
    final m = _map(input);
    final r = kitMortgagePlan(_map(m['o']));
    if (r == null) {
      return <String, dynamic>{
        'months': null,
        'method': null,
        'first': null,
        'last': null,
        'totalPay': null,
        'totalInterest': null,
        'scheduleCount': null,
        'scheduleFirst': null,
        'scheduleLast': null,
      };
    }
    final schedule = _list(r['schedule']);
    return <String, dynamic>{
      'months': r['months'],
      'method': r['method'],
      'first': r['first'],
      'last': r['last'],
      'totalPay': r['totalPay'],
      'totalInterest': r['totalInterest'],
      'scheduleCount': schedule.length,
      'scheduleFirst': schedule.isEmpty ? null : schedule.first,
      'scheduleLast': schedule.isEmpty ? null : schedule.last,
    };
  };

  map['investPlan'] = (input) {
    final m = _map(input);
    final r = kitInvestPlan(_map(m['o']));
    if (r == null) {
      return <String, dynamic>{
        'months': null,
        'future': null,
        'principal': null,
        'interest': null,
        'yearly': null,
      };
    }
    return <String, dynamic>{
      'months': r['months'],
      'future': r['future'],
      'principal': r['principal'],
      'interest': r['interest'],
      'yearly': r['yearly'],
    };
  };

  map['investTarget'] = (input) {
    final m = _map(input);
    final r = kitInvestTarget(_map(m['o']));
    return <String, dynamic>{
      'months': r?['months'],
      'monthly': r?['monthly'],
      'target': r?['target'],
    };
  };

  map['devJsonFormat'] = (input) {
    final m = _map(input);
    final spaces = m['spaces'];
    final opts = spaces == null ? null : <String, dynamic>{'spaces': spaces};
    final r = devJsonFormat(m['text'], opts);
    return <String, dynamic>{
      'ok': r['ok'],
      'err': r['err'],
      'out': r['out'],
      'minified': r['minified'],
      'spaces': r['spaces'],
      'pos': r['pos'],
      'line': r['line'],
      'col': r['col'],
    };
  };

  map['devJsonLineCol'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'result': devJsonLineCol(m['src'], m['pos']),
    };
  };

  map['devBase64Encode'] = (input) {
    final m = _map(input);
    final opts = m['urlSafe'] == true ? <String, dynamic>{'urlSafe': true} : null;
    final r = devBase64Encode(m['text'], opts);
    return <String, dynamic>{
      'ok': r['ok'],
      'out': r['out'],
      'urlSafe': r['urlSafe'],
    };
  };

  map['devBase64Decode'] = (input) {
    final m = _map(input);
    final r = devBase64Decode(m['text']);
    return <String, dynamic>{
      'ok': r['ok'],
      'out': r['out'],
      'err': r['err'],
    };
  };

  map['devUrlEncode'] = (input) {
    final m = _map(input);
    final r = devUrlEncode(m['text']);
    return <String, dynamic>{
      'ok': r['ok'],
      'out': r['out'],
      'err': r['err'],
    };
  };

  map['devUrlDecode'] = (input) {
    final m = _map(input);
    final r = devUrlDecode(m['text']);
    return <String, dynamic>{
      'ok': r['ok'],
      'out': r['out'],
      'err': r['err'],
    };
  };

  map['devUrlQuery'] = (input) {
    final m = _map(input);
    final r = devUrlQuery(m['url']);
    return <String, dynamic>{
      'ok': r['ok'],
      'err': r['err'],
      'path': r['path'],
      'items': r['items'],
    };
  };

  map['devTimestampToMs'] = (input) {
    final m = _map(input);
    final unit = m['unit'];
    final opts = unit == null ? null : <String, dynamic>{'unit': unit};
    final r = devTimestampToMs(m['input'], opts);
    return <String, dynamic>{
      'ok': r['ok'],
      'ms': r['ms'],
      'unit': r['unit'],
      'err': r['err'],
    };
  };

  map['devFormatDateTime'] = (input) {
    final m = _map(input);
    final tz = m['tz'];
    final opts = tz == null ? null : <String, dynamic>{'tzOffsetMinutes': tz};
    final r = devFormatDateTime(m['ms'], opts);
    return <String, dynamic>{
      'ok': r['ok'],
      'out': r['out'],
      'tzOffsetMinutes': r['tzOffsetMinutes'],
    };
  };

  map['devDateTimeToMs'] = (input) {
    final m = _map(input);
    final tz = m['tz'];
    final opts = tz == null ? null : <String, dynamic>{'tzOffsetMinutes': tz};
    final r = devDateTimeToMs(m['input'], opts);
    return <String, dynamic>{
      'ok': r['ok'],
      'ms': r['ms'],
      'tzOffsetMinutes': r['tzOffsetMinutes'],
      'err': r['err'],
    };
  };

  map['devRelativeTime'] = (input) {
    final m = _map(input);
    final r = devRelativeTime(m['ms'], m['nowMs'], <String, dynamic>{
      'tzOffsetMinutes': 0,
    });
    return <String, dynamic>{
      'ok': r['ok'],
      'num': r['num'],
      'unit': r['unit'],
      'past': r['past'],
      'diffMs': r['diffMs'],
    };
  };

  map['devCronParse'] = (input) {
    final m = _map(input);
    final r = devCronParse(m['expr']);
    return <String, dynamic>{
      'ok': r['ok'],
      'err': r['err'],
      'field': r['field'],
      'sets': r['sets'],
      'expr': r['expr'],
      'domRestricted': r['domRestricted'],
      'dowRestricted': r['dowRestricted'],
    };
  };

  map['devCronNext'] = (input) {
    final m = _map(input);
    final r = devCronNext(m['expr'], m['from'], m['n'], <String, dynamic>{
      'tzOffsetMinutes': 0,
    });
    return <String, dynamic>{
      'ok': r['ok'],
      'err': r['err'],
      'times': r['times'],
      'tzOffsetMinutes': r['tzOffsetMinutes'],
    };
  };

  map['devColorParse'] = (input) {
    final m = _map(input);
    final r = devColorParse(m['input']);
    return <String, dynamic>{
      'ok': r['ok'],
      'err': r['err'],
      'hex': r['hex'],
      'rgb': r['rgb'],
      'hsl': r['hsl'],
    };
  };

  map['devColorComplement'] = (input) {
    final m = _map(input);
    final r = devColorComplement(m['input']);
    return <String, dynamic>{
      'ok': r['ok'],
      'err': r['err'],
      'hex': r['hex'],
      'rgb': r['rgb'],
      'hsl': r['hsl'],
    };
  };

  map['devHash'] = (input) {
    final m = _map(input);
    final r = devHash(m['text'], m['alg']);
    return <String, dynamic>{
      'ok': r['ok'],
      'err': r['err'],
      'alg': r['alg'],
      'hex': r['hex'],
      'bytes': r['bytes'],
    };
  };

  map['devHashAll'] = (input) {
    final m = _map(input);
    final r = devHashAll((m['text'] ?? '').toString());
    return <String, dynamic>{
      'bytes': r['bytes'],
      'md5': r['md5'],
      'sha1': r['sha1'],
      'sha256': r['sha256'],
    };
  };

  map['devUuidV4'] = (input) {
    final m = _map(input);
    final r = devUuidV4(_list(m['bytes']));
    final out = <String, dynamic>{
      'ok': r['ok'],
      'uuid': r['uuid'],
      'err': r['err'],
    };
    // ⚠️ **失败态没有 version / variant 键**（照搬 JS 的返回形状）。
    if (r.containsKey('version')) out['version'] = r['version'];
    if (r.containsKey('variant')) out['variant'] = r['variant'];
    return out;
  };

  map['devUuidIsV4'] = (input) {
    final m = _map(input);
    return <String, dynamic>{'isV4': devUuidIsV4(m['s'])};
  };

  map['devRadixConvert'] = (input) {
    final m = _map(input);
    final r = devRadixConvert(m['text'], m['from']);
    return <String, dynamic>{
      'ok': r['ok'],
      'err': r['err'],
      'from': r['from'],
      'negative': r['negative'],
      'digits': r['digits'],
      'list': r['list'],
    };
  };

  map['devRadixConvertTo'] = (input) {
    final m = _map(input);
    final r = devRadixConvertTo(m['text'], m['from'], m['to']);
    return <String, dynamic>{
      'ok': r['ok'],
      'value': r['value'],
      'err': r['err'],
    };
  };

  map['devFullToHalf'] = (input) {
    final m = _map(input);
    final r = devFullToHalf(m['text']);
    return <String, dynamic>{
      'ok': r['ok'],
      'text': r['text'],
      'changed': r['changed'],
      'count': r['count'],
      'err': r['err'],
    };
  };

  map['devHalfToFull'] = (input) {
    final m = _map(input);
    final r = devHalfToFull(m['text']);
    return <String, dynamic>{
      'ok': r['ok'],
      'text': r['text'],
      'changed': r['changed'],
      'count': r['count'],
      'err': r['err'],
    };
  };

  map['devDedupeSort'] = (input) {
    final m = _map(input);
    final opts = m['ignoreCase'] == false
        ? <String, dynamic>{'ignoreCase': false}
        : null;
    final r = devDedupeSort(m['text'], opts);
    return <String, dynamic>{
      'ok': r['ok'],
      'lines': r['lines'],
      'total': r['total'],
      'blank': r['blank'],
      'dup': r['dup'],
      'unique': r['unique'],
      'err': r['err'],
    };
  };

  map['devCharCount'] = (input) {
    final m = _map(input);
    final r = devCharCount(m['text']);
    return <String, dynamic>{
      'ok': r['ok'],
      'codePoints': r['codePoints'],
      'utf16': r['utf16'],
      'chars': r['chars'],
      'spaces': r['spaces'],
      'words': r['words'],
      'han': r['han'],
      'lines': r['lines'],
      'bytes': r['bytes'],
      'err': r['err'],
    };
  };

  return map;
}
