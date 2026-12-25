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

/// 清空 undo journal 的键（与 Node 侧 `UNDO_KEY` 同款）。
const String _undoKey = 'shelf-life-manager-v1_clear_undo';

/// 一份**合法 journal**的载荷（与 Node 侧 `journalPayload()` 同款）。
///
/// ⚠️ `prefs` 槽的值取**盘上的真值**（否则还原时的读回核对必然不匹配）。
String _journalPayload(Map<String, Object> disk) {
  return jsonEncode(<String, dynamic>{
    'version': 1,
    'kind': 'clearAllUndo',
    'operationId': 'clear-node-golden',
    'createdAt': 1700000000000,
    'entries': <Map<String, dynamic>>[
      <String, dynamic>{'slot': 'main', 'present': true, 'value': disk[_lsKey]},
      <String, dynamic>{
        'slot': 'prefs',
        'present': true,
        'value': disk[_prefsKey],
      },
      <String, dynamic>{'slot': 'aiKey', 'present': false},
      <String, dynamic>{'slot': 'todo', 'present': false},
      <String, dynamic>{'slot': 'corrupted', 'present': false},
    ],
  });
}

/// 排序后的键列表。
List<String> _sortedKeys(Map<Object?, Object?> obj) {
  final keys = obj.keys.map((Object? k) => k.toString()).toList()..sort();
  return keys;
}

/// 排序后的键列表（**批 9 · AD-019/AD-020 有意修订垫片**）。
///
/// ⚠️ JS 权威的备份 = **12 键**（fixture 保持不动）；Android 按工程设计 §2.6
///   扩为 **20 键**（+ `notes` + `habits`，AD-020；+ `personalMemory`，
///   2026-12-05 个人助理优化；+ `preferences` + `weeklySummaries`，P1-2；
///   + `chat`，P0-5；+ `schedule`，P1-1；+ `sleep`，P1-4）
///   → 只滤出这些 Android 新增键，原 12 键仍逐键
///   对照。新增信封另由 personal_memory_store_test / export_channels_test 验证。
///   手法同本文件 `_remainingKeys` 的 AD-014 豁免。
/// ⚠️ **P1-3**：Android 备份再扩为 **21 键**（+ `ledgerBudget`；预算 +
///   订阅 + 待确认账单同键）→ 同口径滤出，原 12 键仍逐键对照；新增信封另由
///   ledger_budget_store_test / clear_journal_test J10 验证。
/// ⚠️ **P1-C（PA-2B）**：Android 备份再扩为 **22 键**（+ `scheduledTasks`，
///   定时任务独立键）→ 同口径滤出，原 12 键仍逐键对照；该信封另由
///   scheduled_task_store_test / storage_export_clear_queue_test 验证。
List<String> _sortedExportKeys(Map<Object?, Object?> obj) {
  final keys = _sortedKeys(obj)
    ..remove('notes')
    ..remove('habits')
    ..remove('personalMemory')
    ..remove('chat')
    // ⚠️ **P1-1**：`schedule` 同为 Dart 侧新增域，JS 参照实现没有该键，
    //   沿用批 9 的口径（notes / habits / personalMemory）从金样本比较中排除；
    //   fixture 本身不动（不许改 fixture 凑绿）。
    ..remove('schedule')
    ..remove('preferences')
    ..remove('weeklySummaries')
    // ⚠️ **P1-4**：`sleep` 同为 Dart 侧新增域，JS 参照实现没有该键，同口径排除。
    ..remove('sleep')
    // ⚠️ **P1-3**：`ledgerBudget` 同为 Dart 侧新增域，JS 参照实现没有该键，
    //   同口径排除（预算 + 订阅 + 待确认账单同键）。
    ..remove('ledgerBudget')
    // ⚠️ **P1-C（PA-2B）**：`scheduledTasks` 同为 Dart 侧新增域，JS 参照实现
    //   没有该键，同口径排除；fixture 本身不动（不许改 fixture 凑绿）。
    ..remove('scheduledTasks')
    // PA-3A：第 23 键 `crossDomainLinks` 仅 Android 侧新增，JS 参照实现没有，
    // 按原 12 键对照，fixture 不动。联动键另见 cross_domain_backup_test。
    ..remove('crossDomainLinks')
    // 第 24 键 `chat.archives` 同口径排除，另见 chat_archives_backup_test。
    ..remove('chat.archives');
  return keys;
}

/// 清空后的**剩余键集合**（与 Node 基线可比的口径）。
///
/// ⚠️ **AD-014 豁免（只在「清空成功」这一条路径上）**：Android 的「清空全部」
///   **保留用户偏好**（清数据 ≠ 恢复出厂）→ 清空成功后**偏好影子键会被重写回来**
///   （D-B8-02：不重写 → 冷启动走 `fresh` 分支 → 偏好回落默认）；
///   JS 侧 `finishCleared` 把偏好**重置为默认值**且**不重写影子**
///   → 两者在「成功清空后的剩余键」上**有意不同**
///   （与本文件 `clearJournal` 路由「偏好字段不进对照」同款豁免）。
/// ⚠️ **只豁免成功清空**：失败 / 回滚路径上 `prefs` 槽由 journal **原样还原**
///   → 仍与 Node 基线**逐值对照**（不削弱覆盖面）。
List<String> _remainingKeys(FakeRawStore store, StorageClearResult r) {
  final keys = store.disk.keys.toList()..sort();
  if (r.ok && r.status == 'cleared') {
    keys.remove(_prefsKey);
    // Android v10 已把密钥移出清空范围，留存原值由 journal 基线独立断言。
    keys.remove(_aiKey);
  }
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
List<String> _asyncEntries(FakeRawStore store) =>
    store.writeOrderLog.where((String e) => e.startsWith('async:')).toList();

/// 通道日志里的**同步**条目（`sync:<key>`；照搬 wx 桩的 `calls.syncWrites`）。
List<String> _syncEntries(FakeRawStore store) =>
    store.writeOrderLog.where((String e) => e.startsWith('sync:')).toList();

/// 异步通道写过的**键名**（去掉 `async:` 前缀；照搬 wx 桩的 `calls.writes`）。
List<String> _asyncWriteKeys(FakeRawStore store) =>
    _asyncEntries(store)
        .map((String e) => e.substring('async:'.length))
        .toList();

/// 同步通道写过的**键名**（去掉 `sync:` 前缀；照搬 wx 桩的 `calls.syncWrites`）。
List<String> _syncWriteKeys(FakeRawStore store) =>
    _syncEntries(store).map((String e) => e.substring('sync:'.length)).toList();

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
          _lsKey: jsonEncode(<String, dynamic>{
            'schemaVersion': 5,
            'items': 'x',
          }),
        });
        final r = await env.service.load();
        return <String, dynamic>{
          'state': r.state,
          'writable': r.writable,
          'corrupted': r.corrupted,
        };
      case 'badVersion':
        final env = _env(<String, Object>{
          _lsKey: jsonEncode(<String, dynamic>{
            'schemaVersion': 99,
            'items': <dynamic>[],
          }),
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
      return <String, dynamic>{'ok': ok, 'writes': _asyncWriteKeys(env.store)};
    }
    final main =
        jsonDecode(env.store.disk[_lsKey]! as String) as Map<String, dynamic>;
    final prefs = jsonDecode(
      env.store.disk[_prefsKey]! as String,
    ) as Map<String, dynamic>;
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
        (getDB()!['items'] as List).add(<String, dynamic>{
          'id': 'i2',
          'name': 'x',
        });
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
      (getDB()!['items'] as List).add(<String, dynamic>{
        'id': 'i2',
        'name': 'x',
      });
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
      (getDB()!['items'] as List).add(<String, dynamic>{
        'id': 'i2',
        'name': 'x',
      });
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
    final remaining = _remainingKeys(env.store, r);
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

  // ── clearJournal：D-221 持久 undo journal 的**六个分支** ─────────────────
  // 【批 7 · F5】与 Node 侧 `cc_helper_app/tool/l1_golden/cases/storage_cases.mjs` 的
  //   `clearJournal` 用例**逐字对齐**（期望值 = JS 权威实现实跑输出）。
  //
  // ⚠️ **偏好字段不进对照（AD-014）**：Android 的「清空全部」**保留用户偏好**
  //   （清数据 ≠ 恢复出厂设置；主理人裁定 2026-11-24），
  //   而 JS `finishCleared` 会把偏好重置为默认值 → 两者在偏好字段上**有意不同**
  //   → 该字段**豁免**，本路由只对照**状态 / 失败项 / 剩余键集合**。
  //   （偏好保留行为由 `test/storage/clear_journal_test.dart` J11 **钉住**。）
  // ⚠️ **剩余键集合里也豁免 `prefs` 影子键（只在「清空成功」这条路径上）**：
  //   Android 成功后会把**保留的偏好重写回影子**（D-B8-02）→ 盘上多这一个键；
  //   JS 侧不重写 → 两者**有意不同**（详见 [_remainingKeys] 的说明）。
  map['clearJournal'] = (input) async {
    final m = input is Map ? input : <String, dynamic>{};
    final scenario = m['scenario']?.toString() ?? 'normal';
    // ⚠️ 六条用例**同款盘面**（与 Node 侧 `journalDisk()` 一一对应）。
    final disk = _seedDisk();
    disk[_corruptedKey] = '{ 坏副本';
    disk[_aiKey] = 'sk-secret';
    disk[_todoKey] = jsonEncode(<String, dynamic>{
      'version': 1,
      'tasks': <dynamic>[],
      'updatedAt': 0,
    });
    final env = _env(disk);
    await env.service.load();
    // ⚠️ **故障注入**（与 Node 侧 `wx` 桩的旋钮一一对应）。
    switch (scenario) {
      case 'mainRemoveFail':
        env.store.failRemoveKeys.add(_lsKey);
      case 'attachedRemoveFail':
        env.store.failRemoveKeys.add(_todoKey);
      case 'journalWriteFail':
        env.store.failWriteKeys.add(_undoKey);
      case 'journalRemoveFail':
        env.store.failRemoveKeys.add(_undoKey);
      case 'priorJournal':
        // ⚠️ **装载之后再放 journal**：Dart 侧在 `load()` 里自动恢复
        //   （Android 特有的**触发时机**，见 `storage_service.dart`）→
        //   要与 JS 对照「清空请求发生时 prior 仍在」这一条 → 两侧都在装载后放。
        env.store.seed(_undoKey, _journalPayload(disk));
      default:
        break;
    }
    final r = await env.service.clearAll();
    final remaining = _remainingKeys(env.store, r);
    return <String, dynamic>{
      'ok': r.ok,
      'mainDeleted': r.mainDeleted,
      'status': r.status,
      'reason': r.reason,
      'failures': r.failures,
      'recoveryRequired': r.recoveryRequired,
      'remainingKeys': remaining,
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
    final payload = r.json == null
        ? null
        : jsonDecode(r.json!) as Map<String, dynamic>;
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
      'keys': payload == null ? null : _sortedExportKeys(payload),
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
        'item': (db['items'] as List).isEmpty
            ? null
            : (db['items'] as List).first,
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
    final version = int.tryParse(
      (m['disk'] ?? '').toString().replaceFirst('v', ''),
    );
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
