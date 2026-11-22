// ============================================================================
// test/l1_golden/storage_runner.dart —— `storage` 编排层的 Dart 侧金样本路由
// ----------------------------------------------------------------------------
// 【契约】fixture 的 `id` 形态 = `storage/<fn>[#<序号>]`；同一 fn 下用
//   `input.disk` 区分场景（与 Node 侧用例一一对应）。
// 【纪律】只调 `lib/storage/storage_service.dart` 的公开实现 +
//   `test/support/fake_raw_store.dart` 的内存 RawStore。
// ============================================================================

import 'dart:async';
import 'dart:convert';

import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/storage_service.dart';

import '../support/fake_raw_store.dart';

/// 金样本路由体（**同步或异步皆可**；消费方统一 `await`）。
///
/// ⚠️ **为什么是 `FutureOr`**：路由体既有同步函数也有 `async` 函数；
///   声明成 `Object?` 会让消费方的 `await` 落在「非 Future」类型上
///   （`await_only_futures`）→ 用 `FutureOr` 表达「可能是 Future」。
typedef GoldenRunner = FutureOr<Object?> Function(Object? input);

const String _lsKey = 'shelf-life-manager-v1';
const String _prefsKey = 'shelf-life-manager-v1_prefs';
const String _corruptedKey = 'shelf-life-manager-v1_corrupted';
const String _todoKey = 'shelf-life-manager-v1_todo';
const String _aiKey = 'shelf-life-manager-v1_aikey';

/// 一份 v5 主键 + 影子键的磁盘（与 Node 侧 `seedDisk()` 同形）。
Map<String, Object> _seedDisk() {
  final db = <String, dynamic>{
    'schemaVersion': 5,
    'threshold': 15,
    'notify': true,
    'dnd': false,
    'analytics': false,
    'continuousMode': true,
    'categories': <dynamic>[
      <String, dynamic>{'id': 'c_cos', 'name': '化妆品', 'def': true, 'order': 1},
      <String, dynamic>{'id': 'c_food', 'name': '食品', 'def': true, 'order': 2},
      <String, dynamic>{'id': 'c_med', 'name': '药品', 'def': true, 'order': 3},
    ],
    'items': <dynamic>[
      <String, dynamic>{
        'id': 'i1',
        'name': '牛奶',
        'cat': 'c_food',
        'prod': '2026-11-01',
        'shelfVal': 30,
        'shelfUnit': 'd',
      },
    ],
    'weights': <dynamic>[],
    'weightSettings': <String, dynamic>{
      'unit': 'kg',
      'heightCm': null,
      'targetWeightG': null,
      'targetDate': '',
      'onboarded': false,
    },
    'ledgerEntries': <dynamic>[],
    'deviceId': 'd-seed',
    'lastCategory': 'c_food',
    'lastShelfByCat': <String, dynamic>{},
  };
  return <String, Object>{
    _lsKey: jsonEncode(db),
    _prefsKey: jsonEncode(<String, dynamic>{
      'analytics': false,
      'notify': true,
      'dnd': false,
      'threshold': 15,
      'everAdded': 7,
      'favHintOff': true,
      'deviceId': 'd-seed',
    }),
  };
}

/// 构造一套「磁盘 + 服务」。
({FakeRawStore store, StorageService service, TodoStore todoStore}) _env(
  Map<String, Object> disk,
) {
  // ⚠️ **每个场景重置全局库**（`core.getDB()` 是模块级状态；跨场景残留会串味
  //   —— JS 侧每个场景都是全新模块实例，`getDB()` 恒为 null）。
  setDB(null);
  final store = FakeRawStore();
  disk.forEach(store.seed);
  final todoStore = TodoStore(rawStore: store);
  final service = StorageService(rawStore: store, todoStore: todoStore);
  return (store: store, service: service, todoStore: todoStore);
}

/// 排序后的键列表。
List<String> _sortedKeys(Map<Object?, Object?> obj) {
  final keys = obj.keys.map((Object? k) => k.toString()).toList()..sort();
  return keys;
}

/// 把「影子键」标进**同步通道**（照搬 JS：`wx.setStorageSync(PREFS_KEY, ...)`）。
///
/// ⚠️ **JS → Dart 的通道映射**（本 runner 唯一的通道约定）：
///   JS 的 `wx.setStorage`（异步）与 `wx.setStorageSync`（同步）在 Dart 侧都走
///   `RawStore.write` 这一条异步出口 → 通道只能按**调用点语义**还原：
///   **主键 = 异步通道，影子键 = 同步通道**
///   （已核 `storage.js`：模块内 `wx.setStorageSync` 只用于影子键）。
void _markSyncChannel(FakeRawStore store) {
  store.syncChannelKeys.add(_prefsKey);
}

/// 通道日志里的**异步**条目（`async:<key>`；照搬 wx 桩的 `calls.order`）。
List<String> _asyncEntries(FakeRawStore store) => store.writeOrderLog
    .where((String e) => e.startsWith('async:'))
    .toList();

/// 通道日志里的**同步**条目（`sync:<key>`；照搬 wx 桩的 `calls.syncWrites`）。
List<String> _syncEntries(FakeRawStore store) => store.writeOrderLog
    .where((String e) => e.startsWith('sync:'))
    .toList();

/// 异步通道写过的**键名**（去掉 `async:` 前缀；照搬 wx 桩的 `calls.writes`）。
List<String> _asyncWriteKeys(FakeRawStore store) => _asyncEntries(store)
    .map((String e) => e.substring('async:'.length))
    .toList();

/// 同步通道写过的**键名**（去掉 `sync:` 前缀；照搬 wx 桩的 `calls.syncWrites`）。
List<String> _syncWriteKeys(FakeRawStore store) => _syncEntries(store)
    .map((String e) => e.substring('sync:'.length))
    .toList();

/// `storage` 模块的路由表。
Map<String, GoldenRunner> storageRunners() {
  final map = <String, GoldenRunner>{};

  map['load'] = (input) async {
    final m = input is Map ? input : <String, dynamic>{};
    switch (m['disk']) {
      case 'seeded':
        final env = _env(_seedDisk());
        final r = await env.service.load();
        return <String, dynamic>{
          'state': r.state,
          'writable': r.writable,
          'corrupted': r.corrupted,
          'deviceIdFresh': r.deviceIdFresh,
          'dbKeys': _sortedKeys(r.db!),
          'itemCount': (r.db!['items'] as List).length,
          'deviceId': r.db!['deviceId'],
          'everAdded': env.service.everAdded,
          'favHintOff': env.service.favHintOff,
        };
      case 'empty':
        final env = _env(<String, Object>{});
        final r = await env.service.load();
        return <String, dynamic>{
          'state': r.state,
          'writable': r.writable,
          'corrupted': r.corrupted,
          'deviceIdFresh': r.deviceIdFresh,
          'dbKeys': _sortedKeys(r.db!),
          'itemCount': (r.db!['items'] as List).length,
        };
      case 'corrupted':
        final env = _env(<String, Object>{_lsKey: '{ 这不是 JSON'});
        final r = await env.service.load();
        return <String, dynamic>{
          'state': r.state,
          'writable': r.writable,
          'corrupted': r.corrupted,
          'loadError': r.loadError,
        };
      case 'structurallyBad':
        final env = _env(<String, Object>{
          _lsKey: jsonEncode(<String, dynamic>{'schemaVersion': 5, 'items': 'x'}),
        });
        final r = await env.service.load();
        return <String, dynamic>{
          'state': r.state,
          'writable': r.writable,
          'corrupted': r.corrupted,
        };
      case 'badVersion':
        final env = _env(<String, Object>{
          _lsKey: jsonEncode(<String, dynamic>{'schemaVersion': 99, 'items': <dynamic>[]}),
        });
        final r = await env.service.load();
        return <String, dynamic>{
          'state': r.state,
          'writable': r.writable,
          'corrupted': r.corrupted,
        };
      case 'recover':
        final env = _env(<String, Object>{
          _lsKey: '{ 这不是 JSON',
          _prefsKey: jsonEncode(<String, dynamic>{
            'deviceId': 'd-old',
            'analytics': false,
            'notify': false,
          }),
        });
        final r = await env.service.load(recoverCorrupted: true);
        return <String, dynamic>{
          'state': r.state,
          'writable': r.writable,
          'corrupted': r.corrupted,
          'deviceId': r.db?['deviceId'],
          'analytics': r.db?['analytics'],
          'notify': r.db?['notify'],
          'dbKeys': r.db == null ? null : _sortedKeys(r.db!),
        };
      default:
        throw StateError('未知 load 场景：${m['disk']}');
    }
  };

  map['save'] = (input) async {
    final m = input is Map ? input : <String, dynamic>{};
    final env = _env(_seedDisk());
    _markSyncChannel(env.store);
    await env.service.load();
    if (m['failMain'] == true) {
      env.store.failWriteKeys.add(_lsKey);
    }
    final ok = await env.service.save(getDB()!, quiet: m['quiet'] == true);
    if (m['quiet'] == true) {
      return <String, dynamic>{
        'ok': ok,
        'warned': env.service.lastWarn != null,
        // ⚠️ **静默写失败不弹提示**（照搬 JS `save(db, true)` 的 fail 分支）。
        'toasts': List<String>.from(env.service.toasts),
      };
    }
    if (m['failMain'] == true) {
      return <String, dynamic>{
        'ok': ok,
        'writes': _asyncWriteKeys(env.store),
      };
    }
    final main = jsonDecode(env.store.disk[_lsKey]! as String) as Map<String, dynamic>;
    final prefs = jsonDecode(env.store.disk[_prefsKey]! as String) as Map<String, dynamic>;
    return <String, dynamic>{
      'ok': ok,
      'writes': _asyncWriteKeys(env.store),
      'syncWrites': _syncWriteKeys(env.store),
      'mainHasDeviceId': main['deviceId'],
      'prefsHasDeviceId': prefs['deviceId'],
      'prefsEverAdded': prefs['everAdded'],
    };
  };

  map['commit'] = (input) async {
    final m = input is Map ? input : <String, dynamic>{};
    final env = _env(_seedDisk());
    await env.service.load();
    if (m['failMain'] == true) {
      env.store.failWriteKeys.add(_lsKey);
    }
    bool ok;
    if (m['applyThrows'] == true) {
      ok = await env.service.commit(() {
        throw StateError('boom');
      });
    } else {
      ok = await env.service.commit(() async {
        (getDB()!['items'] as List).add(<String, dynamic>{'id': 'i2', 'name': 'x'});
        // ⚠️ apply 必须返回 save() 的兑现值（照搬 JS 契约）。
        return env.service.save(getDB()!, quiet: true);
      });
    }
    if (m['failMain'] == true) {
      return <String, dynamic>{
        'ok': ok,
        'itemCount': (getDB()!['items'] as List).length,
        'everAdded': env.service.everAdded,
      };
    }
    return <String, dynamic>{
      'ok': ok,
      'itemCount': (getDB()!['items'] as List).length,
    };
  };

  // ── commit：成功 → 只弹成功提示（照搬 JS `commit(apply, '保存成功')`） ──────
  map['commitToast'] = (input) async {
    final env = _env(_seedDisk());
    await env.service.load();
    final ok = await env.service.commit(() async {
      (getDB()!['items'] as List).add(<String, dynamic>{'id': 'i2', 'name': 'x'});
      // ⚠️ apply 必须返回 save() 的兑现值（照搬 JS 契约）。
      return env.service.save(getDB()!, quiet: true);
    }, okMessage: '保存成功');
    final toasts = env.service.toasts;
    return <String, dynamic>{
      'ok': ok,
      'toastCount': toasts.length,
      'toastIsOk': toasts.isNotEmpty && toasts.first == '保存成功',
      'itemCount': (getDB()!['items'] as List).length,
    };
  };

  // ── commit：落盘失败 → 快照式回滚，**不弹**提示（照搬 JS：兑现值为假 → 静默回滚） ──
  map['commitFail'] = (input) async {
    final env = _env(_seedDisk());
    await env.service.load();
    env.store.failWriteKeys.add(_lsKey);
    final ok = await env.service.commit(() async {
      (getDB()!['items'] as List).add(<String, dynamic>{'id': 'i2', 'name': 'x'});
      return env.service.save(getDB()!, quiet: true);
    }, okMessage: '保存成功');
    return <String, dynamic>{
      'ok': ok,
      'toastCount': env.service.toasts.length,
      'itemCount': (getDB()!['items'] as List).length,
      'everAdded': env.service.everAdded,
    };
  };

  // ── commit：apply 抛异常 → 回滚 + 失败提示（不崩） ────────────────────────
  map['commitThrows'] = (input) async {
    final env = _env(_seedDisk());
    await env.service.load();
    final ok = await env.service.commit(() {
      throw StateError('boom');
    });
    return <String, dynamic>{
      'ok': ok,
      'toastCount': env.service.toasts.length,
      'itemCount': (getDB()!['items'] as List).length,
      'everAdded': env.service.everAdded,
    };
  };

  map['clearAll'] = (input) async {
    final m = input is Map ? input : <String, dynamic>{};
    final disk = _seedDisk();
    disk[_corruptedKey] = '{ 坏副本';
    if (m['disk'] == 'seededWithExtras') {
      disk[_aiKey] = 'sk-secret';
      disk[_todoKey] = jsonEncode(<String, dynamic>{
        'version': 1,
        'tasks': <dynamic>[],
        'updatedAt': 0,
      });
    }
    final env = _env(disk);
    await env.service.load();
    if (m['failMainRemove'] == true) {
      env.store.failRemoveKeys.add(_lsKey);
    }
    final r = await env.service.clearAll();
    final remaining = env.store.disk.keys.toList()..sort();
    if (m['failMainRemove'] == true) {
      return <String, dynamic>{
        'ok': r.ok,
        'mainDeleted': r.mainDeleted,
        'status': r.status,
        'failures': r.failures,
        'remainingKeys': remaining,
      };
    }
    return <String, dynamic>{
      'ok': r.ok,
      'mainDeleted': r.mainDeleted,
      'status': r.status,
      'remainingKeys': remaining,
      'itemCount': (getDB()!['items'] as List).length,
      'categoryCount': (getDB()!['categories'] as List).length,
    };
  };

  map['exportBackup'] = (input) async {
    final m = input is Map ? input : <String, dynamic>{};
    final disk = _seedDisk();
    if (m['disk'] == 'seededWithTodo') {
      disk[_todoKey] = jsonEncode(<String, dynamic>{
        'version': 1,
        'updatedAt': 1700000000000,
        'tasks': <dynamic>[
          <String, dynamic>{
            'id': 't1',
            'title': '交周报',
            'dueISO': '2026-11-25',
            'repeat': '',
            'note': '',
            'source': 'manual',
            'done': false,
            'doneAt': null,
            'createdAt': '2026-11-22T00:00:00.000Z',
          },
        ],
      });
    }
    if (m['disk'] == 'todoCorrupted') {
      disk[_todoKey] = '{ 这不是 JSON';
    }
    final env = _env(disk);
    final r = await env.service.exportBackup(
      m['disk'] == 'seededWithTodo' ? 1700000000000 : null,
    );
    final payload = r.json == null ? null : jsonDecode(r.json!) as Map<String, dynamic>;
    final todo = payload?['todo'];
    if (m['disk'] == 'todoCorrupted') {
      return <String, dynamic>{
        'ok': r.ok,
        'reason': r.reason,
        'todoState': r.todoState,
      };
    }
    if (m['disk'] == 'noTodo') {
      return <String, dynamic>{
        'ok': r.ok,
        'reason': r.reason,
        'todoState': r.todoState,
        'todoTaskCount': todo is Map ? (todo['tasks'] as List).length : null,
      };
    }
    return <String, dynamic>{
      'ok': r.ok,
      'reason': r.reason,
      'todoState': r.todoState,
      'keys': payload == null ? null : _sortedKeys(payload),
      'todoKeys': todo is Map ? _sortedKeys(todo) : null,
      'todoTaskCount': todo is Map ? (todo['tasks'] as List).length : null,
      'todoUpdatedAt': todo is Map ? todo['updatedAt'] : null,
    };
  };

  map['migrate'] = (input) async {
    final m = input is Map ? input : <String, dynamic>{};
    late final Map<String, Object> disk;
    if (m['disk'] == 'v1') {
      disk = <String, Object>{
        _lsKey: jsonEncode(<String, dynamic>{
          'schemaVersion': 1,
          'threshold': 15,
          'items': <dynamic>[
            <String, dynamic>{
              'id': 'i1',
              'name': 'x',
              'prod': '2026-01-01',
              'shelfVal': 1.5,
              'alerted': 'T|3',
              'ack': 1,
            },
          ],
          'defaultTool': 'expiry',
        }),
      };
    } else {
      disk = <String, Object>{
        _lsKey: jsonEncode(<String, dynamic>{
          'schemaVersion': 5,
          'threshold': 7,
          'items': <dynamic>[],
          'defaultTool': 'expiry',
        }),
      };
    }
    final env = _env(disk);
    final r = await env.service.load();
    final db = r.db!;
    if (m['disk'] == 'v1') {
      return <String, dynamic>{
        'state': r.state,
        'schemaVersion': db['schemaVersion'],
        'dbKeys': _sortedKeys(db),
        'item': (db['items'] as List).isEmpty ? null : (db['items'] as List).first,
      };
    }
    return <String, dynamic>{
      'state': r.state,
      'schemaVersion': db['schemaVersion'],
      'dbKeys': _sortedKeys(db),
      'hasDefaultTool': db.containsKey('defaultTool'),
    };
  };

  // ── save：主键成功后影子键才写（**顺序是可保证的事实**） ─────────────────
  map['saveOrder'] = (input) async {
    final env = _env(_seedDisk());
    _markSyncChannel(env.store);
    await env.service.load();
    final ok = await env.service.save(getDB()!, quiet: false);
    final asyncEntries = _asyncEntries(env.store);
    final syncEntries = _syncEntries(env.store);
    return <String, dynamic>{
      'ok': ok,
      // ⚠️ JS 桩的 `calls.order` 只记**异步**通道（`async:` 前缀）。
      'order': asyncEntries,
      'writes': asyncEntries.length,
      'syncWrites': syncEntries.length,
    };
  };

  // ── save：主键失败 → 弹失败提示（非静默写） ─────────────────────────────
  map['saveFail'] = (input) async {
    final env = _env(_seedDisk());
    _markSyncChannel(env.store);
    await env.service.load();
    env.store.failWriteKeys.add(_lsKey);
    final ok = await env.service.save(getDB()!, quiet: false);
    return <String, dynamic>{
      'ok': ok,
      'toast': env.service.toasts.isNotEmpty,
      // ⚠️ 主键失败 → 影子键**不写**（顺序不可保证的那一步不能发生）。
      'syncWrites': _syncWriteKeys(env.store).length,
    };
  };

  // ── 迁移链：v2 / v3 / v4 → v5（其余键原样透传） ─────────────────────────
  map['migrateChain'] = (input) async {
    final m = input is Map ? input : <String, dynamic>{};
    final version = int.tryParse((m['disk'] ?? '').toString().replaceFirst('v', ''));
    if (version == null) {
      throw StateError('未知 migrateChain 场景：${m['disk']}');
    }
    final env = _env(<String, Object>{
      _lsKey: jsonEncode(<String, dynamic>{
        'schemaVersion': version,
        'threshold': 15,
        'items': <dynamic>[
          <String, dynamic>{
            'id': 'i1',
            'name': 'x',
            'prod': '2026-01-01',
            'shelfVal': 1.5,
          },
        ],
        'defaultTool': 'expiry',
      }),
    });
    final r = await env.service.load();
    final db = r.db!;
    return <String, dynamic>{
      'state': r.state,
      'schemaVersion': db['schemaVersion'],
      'hasDefaultTool': db.containsKey('defaultTool'),
      'itemCount': (db['items'] as List).length,
      'dbKeys': _sortedKeys(db),
    };
  };

  // ── deviceId：盘上有 → 原样沿用；盘上没有 → 每次生成都是**新**标识 ───────
  map['deviceId'] = (input) async {
    final m = input is Map ? input : <String, dynamic>{};
    switch (m['disk']) {
      case 'seeded':
        final env = _env(_seedDisk());
        if (m['reload'] == true) {
          // 同一实例二次读盘：主键里已有标识 → 不是新设备、标识不变。
          await env.service.load();
          final r2 = await env.service.load();
          return <String, dynamic>{
            'deviceIdFresh': r2.deviceIdFresh,
            'deviceId': r2.db!['deviceId'],
          };
        }
        final r = await env.service.load();
        final id = r.db!['deviceId'];
        return <String, dynamic>{
          'deviceIdFresh': r.deviceIdFresh,
          'deviceId': id,
          'isGenerated': id is String && id.isNotEmpty,
        };
      case 'empty':
        // ⚠️ **空盘首载不落主键**（`load()` 只读不写；落盘是调用方的责任）→
        //   二次冷启仍是空盘 → **重新生成**标识 → 与首个不同 → 不稳定。
        final env1 = _env(<String, Object>{});
        final r1 = await env1.service.load();
        final first = r1.db!['deviceId'];
        // 二冷启 = 同一块盘（首载没写任何东西）。
        final env2 = _env(env1.store.disk);
        final r2 = await env2.service.load();
        final second = r2.db!['deviceId'];
        return <String, dynamic>{
          'deviceIdFresh': r1.deviceIdFresh,
          'firstIsNonEmpty': first is String && first.isNotEmpty,
          'stable': second == first,
        };
      default:
        throw StateError('未知 deviceId 场景：${m['disk']}');
    }
  };

  return map;
}
