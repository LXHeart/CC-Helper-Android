// ============================================================================
// test/l1_golden/todo_store_runner.dart —— `todo-store` 模块的 Dart 侧金样本路由
// ----------------------------------------------------------------------------
// 【契约】fixture 的 `id` 形态 = `todo-store/<fn>[#<序号>]`；同一 fn 下用
//   `input.disk` 区分场景（与 Node 侧用例一一对应）。
// 【纪律】只调 `lib/storage/storage_service.dart` 的 `TodoStore` +
//   `test/support/fake_raw_store.dart` 的内存 RawStore。
// ============================================================================

import 'dart:async';
import 'dart:convert';

import 'package:cc_helper_app/core_logic/todo/todo.dart';
import 'package:cc_helper_app/storage/storage_service.dart';

import '../support/fake_raw_store.dart';

/// 金样本路由体（**同步或异步皆可**；消费方统一 `await`）。
///
/// ⚠️ **为什么是 `FutureOr`**：路由体既有同步函数也有 `async` 函数；
///   声明成 `Object?` 会让消费方的 `await` 落在「非 Future」类型上
///   （`await_only_futures`）→ 用 `FutureOr` 表达「可能是 Future」。
typedef GoldenRunner = FutureOr<Object?> Function(Object? input);

/// 待办键（与小程序一致）。
const String _todoKey = 'shelf-life-manager-v1_todo';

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

/// 一条合法待办（与 Node 侧同形）。
Map<String, dynamic> _oneTask([String id = 't1']) => <String, dynamic>{
  'id': id,
  'title': '买菜',
  'dueISO': '2026-10-30',
  'repeat': '',
  'note': '',
  'done': false,
  'source': 'manual',
};

/// 按场景造盘（与 Node 侧 `todo-store_cases.mjs` 同形）。
FakeRawStore _disk(String scenario) {
  final store = FakeRawStore();
  switch (scenario) {
    case 'ok':
      store.seed(
        _todoKey,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'updatedAt': 1700000000000,
          'tasks': <dynamic>[_oneTask('t1'), _oneTask('t2')],
        }),
      );
    case 'loadOk':
      store.seed(
        _todoKey,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'tasks': <dynamic>[_oneTask('t1')],
        }),
      );
    case 'countOk':
      store.seed(
        _todoKey,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'tasks': <dynamic>[
            _oneTask('t1'),
            <String, dynamic>{..._oneTask('t2'), 'done': true},
          ],
        }),
      );
    case 'corrupted':
      store.seed(_todoKey, '{ 这不是 JSON');
    case 'structurallyBad':
      store.seed(
        _todoKey,
        jsonEncode(<String, dynamic>{'version': 1, 'tasks': '不是数组'}),
      );
    case 'badVersion':
      store.seed(
        _todoKey,
        jsonEncode(<String, dynamic>{
          'version': 99,
          'tasks': <dynamic>[],
          'updatedAt': 1,
        }),
      );
    case 'legacyArray':
      store.seed(_todoKey, jsonEncode(<dynamic>[_oneTask('t1')]));
    case 'dirty':
      store.seed(
        _todoKey,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'updatedAt': 5,
          'tasks': <dynamic>[
            <String, dynamic>{'id': 'a', 'title': '干净', 'dueISO': '2026-10-30'},
            <String, dynamic>{'id': 'b', 'title': '', 'dueISO': '2026-10-30'},
            <String, dynamic>{
              'id': 'c',
              'title': '脏重复',
              'dueISO': '2026-10-30',
              'repeat': '每小时',
            },
          ],
        }),
      );
    case 'ioError':
      store.failReadKeys.add(_todoKey);
    case 'mutateOk':
      store.seed(
        _todoKey,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'updatedAt': 7,
          'tasks': <dynamic>[_oneTask('t1')],
        }),
      );
    case 'empty':
      break;
    default:
      break;
  }
  return store;
}

/// 存储现状快照（与 Node 侧 `storedInfo` 同形）。
Map<String, dynamic> _storedInfo(FakeRawStore store) {
  final raw = store.disk[_todoKey];
  Object? v;
  if (raw is String) {
    try {
      v = jsonDecode(raw);
    } catch (_) {
      v = null;
    }
  } else {
    v = raw;
  }
  if (v is! Map || v['tasks'] is! List) {
    return <String, dynamic>{
      'storedVersion': null,
      'storedTaskCount': null,
      'storedTitles': <dynamic>[],
    };
  }
  // ⚠️ version 字段过 AD-018 修订垫片（见 `_androidRevisionVersion`）。
  final tasks = v['tasks']! as List<dynamic>;
  return <String, dynamic>{
    'storedVersion': _androidRevisionVersion(v['version']),
    'storedTaskCount': tasks.length,
    'storedTitles': tasks
        .map((dynamic t) => (t as Map<String, dynamic>)['title'])
        .toList(),
  };
}

/// **AD-018 有意修订垫片（只动信封 version 这一个字段的路由映射）**。
///
/// ⚠️ JS 权威（`todo-store_cases.mjs` / fixture）的信封 version = 1（**fixture
///   保持不动**）；Android 的待办信封按工程设计 §2.2 升为 version 2
///   （`todoSchemaVersion`，迁移 1→2 零追发）→ 本垫片把 Android 契约版本
///   映射回 JS 基线 **仅用于金样本对照**（1 之外的原值原样透传——
///   v99 场景的 null / 99 行为仍被逐值对照）。
///   手法同 storage_runner 的 AD-014 豁免（不削弱其余字段的覆盖面）。
Object? _androidRevisionVersion(Object? v) => v == todoSchemaVersion ? 1 : v;

/// `todo-store` 模块的路由表。
Map<String, GoldenRunner> todoStoreRunners() {
  final map = <String, GoldenRunner>{};

  map['loadState'] = (input) async {
    final m = _map(input);
    final scenario = (m['disk'] ?? 'empty') as String;
    final store = _disk(scenario);
    final todoStore = TodoStore(rawStore: store);
    final r = await todoStore.loadState();
    final envelope = r.envelope;
    return <String, dynamic>{
      'state': r.state,
      'taskCount': r.tasks.length,
      'titles': r.tasks.map((Map<String, dynamic> t) => t['title']).toList(),
      'ids': r.tasks.map((Map<String, dynamic> t) => t['id']).toList(),
      'envelopeIsNull': envelope == null,
      'envelopeVersion': _androidRevisionVersion(envelope?['version']),
      'envelopeUpdatedAt': envelope?['updatedAt'],
      'envelopeTaskCount': envelope?['tasks'] == null
          ? null
          : (envelope!['tasks']! as List).length,
    };
  };

  map['load'] = (input) async {
    final m = _map(input);
    final store = _disk(
      (m['disk'] ?? 'empty') == 'ok'
          ? 'loadOk'
          : (m['disk'] ?? 'empty') as String,
    );
    final todoStore = TodoStore(rawStore: store);
    final tasks = await todoStore.load();
    return <String, dynamic>{
      'count': tasks.length,
      'titles': tasks.map((Map<String, dynamic> t) => t['title']).toList(),
    };
  };

  map['countPending'] = (input) async {
    final m = _map(input);
    final store = _disk(
      (m['disk'] ?? 'empty') == 'ok'
          ? 'countOk'
          : (m['disk'] ?? 'empty') as String,
    );
    final todoStore = TodoStore(rawStore: store);
    return <String, dynamic>{'count': await todoStore.countPending()};
  };

  map['mutate'] = (input) async {
    final m = _map(input);
    final scenario = (m['disk'] ?? 'empty') as String;
    final store = _disk(scenario == 'ok' ? 'mutateOk' : scenario);
    if (m['failWrite'] == true) store.failWriteKeys.add(_todoKey);
    final todoStore = TodoStore(rawStore: store);
    final before = store.disk[_todoKey];
    var fnCalled = false;
    final mode = (m['mode'] ?? 'keep') as String;
    final List<TodoTask>? Function(List<TodoTask>)? fn;
    if (mode == 'append') {
      fn = (List<TodoTask> tasks) {
        fnCalled = true;
        return <TodoTask>[
          ...tasks,
          <String, dynamic>{..._oneTask('t2'), 'title': '新增'},
        ];
      };
    } else if (mode == 'notFound') {
      fn = (List<TodoTask> tasks) {
        fnCalled = true;
        return null;
      };
    } else if (mode == 'new') {
      fn = (List<TodoTask> tasks) {
        fnCalled = true;
        return <TodoTask>[_oneTask('new1')];
      };
    } else {
      fn = (List<TodoTask> tasks) {
        fnCalled = true;
        return tasks;
      };
    }
    final r = await todoStore.mutate(fn);
    final after = store.disk[_todoKey];
    final out = <String, dynamic>{
      'ok': r['ok'],
      'reason': r['reason'],
      'taskCount': ((r['tasks'] as List?) ?? <dynamic>[]).length,
      ..._storedInfo(store),
      'unchanged': before == after,
      'writes': store.writeLog.length,
    };
    if (m['fnCalled'] == true) out['fnCalled'] = fnCalled;
    return out;
  };

  map['clear'] = (input) async {
    final m = _map(input);
    final store = _disk((m['disk'] ?? 'empty') as String);
    store.seed('shelf-life-manager-v1', '{"items":[]}');
    final todoStore = TodoStore(rawStore: store);
    final ok = await todoStore.clear();
    return <String, dynamic>{
      'ok': ok,
      'removed': List<String>.from(store.removeLog),
      'remainingKeys': store.disk.keys.toList()..sort(),
    };
  };

  map['isReadError'] = (input) {
    final m = _map(input);
    return <String, dynamic>{
      'error': TodoStore.isReadError((m['state'] ?? '') as String),
    };
  };

  map['drafts'] = (input) {
    final store = FakeRawStore();
    final todoStore = TodoStore(rawStore: store);
    todoStore.setDraft('new', <String, dynamic>{'title': '草稿'});
    final got = todoStore.getDraft('new');
    todoStore.deleteDraft('new');
    return <String, dynamic>{
      'setAndGet': got is Map ? got['title'] : null,
      'afterDelete': todoStore.getDraft('new'),
      'missingIsNull': todoStore.getDraft('zzz') == null,
    };
  };

  return map;
}
