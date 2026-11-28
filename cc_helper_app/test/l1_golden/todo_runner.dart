// ============================================================================
// test/l1_golden/todo_runner.dart —— `todo` 模块的 Dart 侧金样本路由
// ----------------------------------------------------------------------------
// 【契约】fixture 的 `id` 形态 = `todo/<fn>[#<序号>]`；同一 fn 下用
//   `input.input` / `input.tasks` 等区分场景（与 Node 侧用例一一对应）。
// 【纪律】只调 `lib/core_logic/todo/todo.dart` + `lib/core_logic/rule/rule_todo.dart`
//   的公开实现。
// ============================================================================

import 'dart:async';
import 'dart:convert';

import 'package:cc_helper_app/core_logic/rule/rule_todo.dart';
import 'package:cc_helper_app/core_logic/todo/todo.dart';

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

/// 挑几个字段（**避开自动 id** —— 它带模块级自增序号）。
Map<String, dynamic> _pick(Object? obj, List<String> keys) {
  final m = _map(obj);
  final out = <String, dynamic>{};
  for (final k in keys) {
    out[k] = m.containsKey(k) ? m[k] : null;
  }
  return out;
}

/// 待办条目的字段顺序（与 JS 的 `Object.keys(task)` 一致）。
const List<String> _taskKeys = <String>[
  'title',
  'dueISO',
  'repeat',
  'note',
  'source',
  'done',
  'doneAt',
  'createdAt',
];

/// `todo` 模块的路由表。
Map<String, GoldenRunner> todoRunners() {
  final map = <String, GoldenRunner>{};

  map['isRealDate'] = (input) {
    final m = _map(input);
    return <String, dynamic>{'ok': todoIsRealDate(m['iso'])};
  };

  map['todayISO'] = (input) {
    final m = _map(input);
    return <String, dynamic>{'iso': todoTodayIso(m['now'])};
  };

  map['addMonthsISO'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'iso': todoAddMonthsIso(m['iso'], (m['n'] as num?)?.toInt() ?? 0),
    };
  };

  map['nextDue'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'iso': todoNextDue(m['iso'], m['repeat'], m['today']),
    };
  };

  map['validateTask'] = (input) {
    final m = _map(input);
    final v = todoValidateTask(_map(m['input']));
    return <String, dynamic>{
      'ok': v['ok'],
      'err': v.containsKey('err') ? v['err'] : null,
    };
  };

  map['makeTask'] = (input) {
    final m = _map(input);
    final t = todoMakeTask(_map(m['input']));
    final out = _pick(t, _taskKeys);
    out['keys'] = t.keys.toList();
    out['titleLen'] = (t['title']! as String).length;
    out['noteLen'] = (t['note']! as String).length;
    return out;
  };

  map['makeTaskAutoId'] = (input) {
    final m = _map(input);
    final t = todoMakeTask(_map(m['input']));
    final id = t['id']! as String;
    return <String, dynamic>{
      'idNonEmpty': id.isNotEmpty,
      'idPrefix': id.substring(0, 1),
    };
  };

  map['editTask'] = (input) {
    final m = _map(input);
    final task = _map(m['task']);
    final e = todoEditTask(task, _map(m['patch']));
    final out = _pick(e, _taskKeys);
    out['idSame'] = e['id'] == task['id'];
    out['createdAtSame'] = e['createdAt'] == task['createdAt'];
    out['originalUntouched'] = task['title'] == '交周报';
    return out;
  };

  map['normTasks'] = (input) {
    final m = _map(input);
    final o = todoNormTasks(m['raw'], 0);
    final out = <String, dynamic>{
      'count': o.length,
      'titles': o.map((Map<String, dynamic> x) => x['title']).toList(),
      'repeats': o.map((Map<String, dynamic> x) => x['repeat']).toList(),
      'dueIsos': o.map((Map<String, dynamic> x) => x['dueISO']).toList(),
      'idNonEmpty': o
          .map((Map<String, dynamic> x) => (x['id']! as String).isNotEmpty)
          .toList(),
      'autoIds': o.map((Map<String, dynamic> x) => x['id']).toList(),
    };
    out['done'] = o.map((Map<String, dynamic> x) => x['done']).toList();
    out['doneAt'] = o.map((Map<String, dynamic> x) => x['doneAt']).toList();
    return out;
  };

  map['groupTasks'] = (input) {
    final m = _map(input);
    final g = todoGroupTasks(m['tasks'], m['today']);
    List<dynamic> idsOf(String key) => (g[key]! as List)
        .map((dynamic t) => (t as Map<String, dynamic>)['id'])
        .toList();
    return <String, dynamic>{
      'overdue': idsOf('overdue'),
      'today': idsOf('today'),
      'someday': idsOf('someday'),
      'later': idsOf('later'),
      'done': idsOf('done'),
    };
  };

  map['dueStatus'] = (input) {
    final m = _map(input);
    final s = todoDueStatus(m['iso'], m['today']);
    return <String, dynamic>{'status': s['status'], 'days': s['days']};
  };

  map['counts'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'dueSoon': todoDueSoonCount(m['tasks'], m['today']),
      'pending': todoPendingCount(m['tasks']),
    };
  };

  map['completeTaskErrors'] = (input) {
    final m = _map(input);
    final r1 = todoCompleteTask(m['tasks'], 'zzz', m['today'], m['now']);
    final r2 = todoCompleteTask(m['tasks'], 'a', m['today'], m['now']);
    return <String, dynamic>{
      'notFound': <String, dynamic>{
        'ok': r1['ok'],
        'err': r1.containsKey('err') ? r1['err'] : null,
      },
      'alreadyDone': <String, dynamic>{
        'ok': r2['ok'],
        'err': r2.containsKey('err') ? r2['err'] : null,
      },
    };
  };

  map['completeTask'] = (input) {
    final m = _map(input);
    final r = todoCompleteTask(
      m['tasks'],
      (m['taskId'] ?? '') as String,
      m['today'],
      m['now'],
    );
    final generated = r['generated'];
    final out = <String, dynamic>{
      'ok': r['ok'],
      'err': r.containsKey('err') ? r['err'] : null,
      'task': r.containsKey('task') ? _pick(r['task'], _taskKeys) : null,
      'generated': generated is Map ? _pick(generated, _taskKeys) : null,
      'taskCount': (r['tasks'] as List?)?.length ?? 0,
    };
    return out;
  };

  map['undoComplete'] = (input) {
    final m = _map(input);
    final r = todoUndoComplete(
      m['tasks'],
      (m['taskId'] ?? '') as String,
      m['generatedId'] as String?,
    );
    return <String, dynamic>{
      'ok': r['ok'],
      'err': r.containsKey('err') ? r['err'] : null,
      'task': r.containsKey('task') ? _pick(r['task'], _taskKeys) : null,
      'taskCount': (r['tasks'] as List?)?.length ?? 0,
      'ids': ((r['tasks'] as List?) ?? <dynamic>[])
          .map((dynamic t) => (t as Map<String, dynamic>)['id'])
          .toList(),
    };
  };

  map['uncompleteTask'] = (input) {
    final m = _map(input);
    final r = todoUncompleteTask(m['tasks'], (m['taskId'] ?? '') as String);
    final g = todoGroupTasks(r['tasks'], m['today'] ?? '2026-10-25');
    return <String, dynamic>{
      'ok': r['ok'],
      'task': r.containsKey('task') ? _pick(r['task'], _taskKeys) : null,
      'later': (g['later']! as List)
          .map((dynamic t) => (t as Map<String, dynamic>)['id'])
          .toList(),
    };
  };

  map['clearDone'] = (input) {
    final m = _map(input);
    final left = todoClearDone(m['tasks']);
    return <String, dynamic>{
      'ids': left.map((Map<String, dynamic> x) => x['id']).toList(),
    };
  };

  map['undoActive'] = (input) {
    final m = _map(input);
    // ⚠️ **AD-034 有意修订映射**（fixture 不动，手法同 AD-018 版本字段的
    //   路由层豁免）：JS 权威仍按 5000ms 判窗，Dart 侧 `todoUndoMs` 已改
    //   15000ms。把用例的流逝时长 ×3 后进 Dart 判定——边界形态逐值保留
    //   （窗内 → true、恰窗整 → false；#95 3000→9000、#96 4999→14997、
    //   #97 5000→15000）。
    final state = m['state'];
    final now = m['now'];
    if (state is Map && state['ts'] is num && now is num) {
      final ts = (state['ts']! as num).toInt();
      final scaled = ts + ((now.toInt() - ts) * 3);
      return <String, dynamic>{'active': todoUndoActive(state, scaled)};
    }
    return <String, dynamic>{'active': todoUndoActive(state, now)};
  };

  map['repeatLabelKey'] = (input) {
    final m = _map(input);
    return <String, dynamic>{'key': todoRepeatLabelKey(m['repeat'])};
  };

  map['exportTasksJSON'] = (input) {
    final m = _map(input);
    final opts = m['opts'];
    final text = todoExportTasksJson(m['tasks'], opts);
    final o = _map(_decode(text));
    final first = o['tasks'] is List && (o['tasks']! as List).isNotEmpty
        ? _map((o['tasks']! as List).first)
        : <String, dynamic>{};
    return <String, dynamic>{
      // ⚠️ **AD-018 有意修订（只动 version 这一个字段的路由映射）**：
      //   JS 权威导出 version = 1（fixture 保持不动）；Android 的 todo 信封
      //   按工程设计 §2.2 升为 version 2（`todoSchemaVersion`）→ 本路由把
      //   Android 契约版本映射回 JS 基线 **仅用于金样本对照**，
      //   其余字段逐值对照不受影响（手法同 storage_runner 的 AD-014 豁免）。
      'version': o['version'] == todoSchemaVersion ? 1 : o['version'],
      'updatedAt': o.containsKey('updatedAt') ? o['updatedAt'] : 'undefined',
      'exportedAt': o.containsKey('exportedAt') ? o['exportedAt'] : 'undefined',
      'keys': o.keys.toList(),
      'taskKeys': first.keys.toList(),
      'taskCount': (o['tasks'] as List?)?.length ?? 0,
      'title': first['title'],
      'repeat': first['repeat'],
      'source': first['source'],
      'hasApiKey': text.contains('apiKey'),
      'hasSk': text.contains('sk-'),
    };
  };

  map['parseExtract'] = (input) {
    final m = _map(input);
    final r = todoAiParseExtract(m['raw'], m['today'], m['transcript']);
    return <String, dynamic>{
      'ok': r['ok'],
      'title': r['title'],
      'dueISO': r['dueISO'],
      'relDate': r['relDate'],
      'repeat': r['repeat'],
      'note': r['note'],
      'reasons': (r['reasons']! as List)
          .map((dynamic x) => (x as Map<String, dynamic>)['code'])
          .toList(),
    };
  };

  map['resolveRelativeDate'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'iso': todoAiResolveRelativeDate(m['word'], m['today']),
    };
  };

  map['scanRelativeDate'] = (input) {
    final m = _map(input);
    return <String, dynamic>{'phrase': todoAiScanRelativeDate(m['text'])};
  };

  map['scanRepeat'] = (input) {
    final m = _map(input);
    final r = todoAiScanRepeat(m['text']);
    return <String, dynamic>{'repeat': r['repeat'], 'phrase': r['phrase']};
  };

  map['ruleFallback'] = (input) {
    final m = _map(input);
    final r = todoAiRuleFallback(m['text'], m['today']);
    return <String, dynamic>{
      'ok': r['ok'],
      'title': r['title'],
      'dueISO': r['dueISO'],
      'relDate': r['relDate'],
      'repeat': r['repeat'],
      'note': r['note'],
      'reasons': (r['reasons']! as List)
          .map((dynamic x) => (x as Map<String, dynamic>)['code'])
          .toList(),
    };
  };

  map['extractPrompt'] = (input) {
    const p = todoAiExtractPrompt;
    return <String, dynamic>{
      'promptHasHead': p.contains('你从一段中文口语里抽取待办信息'),
      'promptHasJson': p.contains('只输出一个 JSON 对象'),
      'promptHasRelative': p.contains('相对日期不要换算'),
      'promptHasEmpty': p.contains('留空'),
      'promptHasRepeats': p.contains('daily / weekly / monthly / yearly'),
      'withTodayHasToday': todoAiBuildExtractPrompt('2026-10-25')
          .contains('2026-10-25'),
      'withoutTodaySame': todoAiBuildExtractPrompt() == p,
    };
  };

  return map;
}

/// JSON 文本 → Map。
Map<String, dynamic> _decode(String text) {
  final out = <String, dynamic>{};
  final decoded = jsonDecode(text);
  if (decoded is Map) {
    decoded.forEach((Object? k, Object? v) {
      out[k.toString()] = v;
    });
  }
  return out;
}
