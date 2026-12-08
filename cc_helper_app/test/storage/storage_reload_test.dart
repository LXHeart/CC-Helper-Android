// ============================================================================
// test/storage/storage_reload_test.dart —— D-B3-01 **守卫式 reload** 回归（T1~T8）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/2026-11-23-storage-reload-ruling.md §1.6
//       （用例清单与断言要点）+ §1.2~§1.5（API 形态 / 并发纪律 / 一致性 / deviceId）。
//
// 【覆盖】
//   T1 坏档 → 修盘 → 重试 → 恢复（状态翻转 + 内存与磁盘逐条相等）；
//   T2 重试与写并发（reload 排在在途写之后 · 新写按新态判定）；
//   T3 好档时重试无副作用（不重读盘 / 不换库 / 无落盘写）；
//   T4 坏档未修时重试（仍失败 + 旧内存库保留 + 连点单飞）；
//   T5 badVersion / ioError 参数化（与 corrupted 行为一致）；
//   T6 重载产生新 deviceId → 同任务内立即落盘（冷启动不再生成）；
//   T7 过渡窗口遮蔽（重载在途时并发读等终态，initializing 不穿透）；
//   T8 健康路径零行为变化（load() 仍只装一次 → 缓存语义未动）。
//
// 【夹具】沿用 `test/support/fake_raw_store.dart` 的 `FakeRawStore`；
//   需要慢读 / 慢写时**派生**一个（不改共享夹具 → 不影响其他席位）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// 主信封（**字段照搬 C-1**）。
Map<String, dynamic> _envelope({
  List<Map<String, dynamic>> weights = const <Map<String, dynamic>>[],
  bool withDeviceId = true,
  int schemaVersion = 5,
}) {
  return <String, dynamic>{
    'schemaVersion': schemaVersion,
    'threshold': 7,
    'notify': true,
    'dnd': false,
    'analytics': true,
    'continuousMode': true,
    'categories': <dynamic>[],
    'items': <dynamic>[],
    'weights': weights,
    'ledgerEntries': <dynamic>[],
    'weightSettings': <String, dynamic>{'unit': 'kg'},
    if (withDeviceId) 'deviceId': 'd-test0001',
    'lastCategory': null,
    'lastShelfByCat': <String, dynamic>{},
  };
}

/// 一条体重记录（L1 信封字段）。
Map<String, dynamic> _weight(String id, String date, int grams) =>
    <String, dynamic>{
      'id': id,
      'weightG': grams,
      'unit': 'kg',
      'date': date,
      'note': '',
      'source': 'manual',
      'edited': false,
      'createdAt': 0,
    };

/// 新建一个**内存后端**的会话（主信封与待办信封共用一条写队列）。
Future<StorageSession> _newSession(RawStore store) async {
  final queue = SerialWriteQueue();
  final service = StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
  final session = StorageSession(service);
  await session.load();
  return session;
}

/// 慢盘（**读 / 写都可注入延迟**；用于 T2 / T7 的并发窗口）。
///
/// ⚠️ **派生自共享夹具**（不改 `test/support/fake_raw_store.dart` → 不影响其他席位）。
class _SlowStore extends FakeRawStore {
  /// 构造慢盘。
  _SlowStore({this.readDelay = Duration.zero, this.writeDelay = Duration.zero});

  /// 读延迟。
  final Duration readDelay;

  /// 写延迟。
  final Duration writeDelay;

  /// 有序操作流水（`read:<key>` / `write-start:<key>` / `write-end:<key>`）。
  final List<String> opLog = <String>[];

  @override
  Future<RawRead> read(String key) async {
    opLog.add('read:$key');
    if (readDelay > Duration.zero) {
      await Future<void>.delayed(readDelay);
    }
    return super.read(key);
  }

  @override
  Future<bool> write(String key, Object value) async {
    opLog.add('write-start:$key');
    if (writeDelay > Duration.zero) {
      await Future<void>.delayed(writeDelay);
    }
    final ok = await super.write(key, value);
    opLog.add('write-end:$key');
    return ok;
  }
}

/// 失败态场景（**参数化**：corrupted / badVersion / ioError）。
class _FailureScenario {
  /// 构造场景。
  const _FailureScenario({
    required this.name,
    required this.state,
    required this.corrupt,
    required this.repair,
  });

  /// 场景名。
  final String name;

  /// 期望的读盘状态。
  final String state;

  /// 把盘弄成这个失败态。
  final void Function(FakeRawStore store) corrupt;

  /// 把盘修好（**修好后必须能读到**）。
  final void Function(FakeRawStore store) repair;

  /// 全部场景。
  static final List<_FailureScenario> all = <_FailureScenario>[
    _FailureScenario(
      name: 'corrupted',
      state: 'corrupted',
      corrupt: (FakeRawStore store) {
        store.seed(StorageKeys2.main, '{ 这不是合法 JSON');
      },
      repair: (FakeRawStore store) {
        store.seed(
          StorageKeys2.main,
          jsonEncode(
            _envelope(
              weights: <Map<String, dynamic>>[
                _weight('w1', '2026-08-08', 65000),
              ],
            ),
          ),
        );
      },
    ),
    _FailureScenario(
      name: 'badVersion',
      state: 'badVersion',
      corrupt: (FakeRawStore store) {
        store.seed(StorageKeys2.main, jsonEncode(_envelope(schemaVersion: 99)));
      },
      repair: (FakeRawStore store) {
        store.seed(
          StorageKeys2.main,
          jsonEncode(
            _envelope(
              weights: <Map<String, dynamic>>[
                _weight('w1', '2026-08-08', 65000),
              ],
            ),
          ),
        );
      },
    ),
    _FailureScenario(
      name: 'ioError',
      state: 'ioError',
      corrupt: (FakeRawStore store) {
        store.failReadKeys.add(StorageKeys2.main);
      },
      repair: (FakeRawStore store) {
        store.failReadKeys.remove(StorageKeys2.main);
        store.seed(
          StorageKeys2.main,
          jsonEncode(
            _envelope(
              weights: <Map<String, dynamic>>[
                _weight('w1', '2026-08-08', 65000),
              ],
            ),
          ),
        );
      },
    ),
  ];
}

void main() {
  setUp(() {
    // ⚠️ `core.getDB()` 是**模块级状态** → 每个用例重置（与既有夹具同纪律）。
    setDB(null);
  });

  group('T1 坏档 → 修盘 → 重试 → 恢复', () {
    test('状态翻转 + 内存与磁盘逐条相等', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys2.main, '{ 这不是合法 JSON');
      final session = await _newSession(store);
      expect(session.service.readState, 'corrupted', reason: '坏档启动');
      expect(session.service.canWrite, isFalse, reason: '坏档不可写');

      // 用户在外面把磁盘修好了（**重试要能真正读到**）。
      store.seed(
        StorageKeys2.main,
        jsonEncode(
          _envelope(
            weights: <Map<String, dynamic>>[
              _weight('w1', '2026-08-08', 65000),
              _weight('w2', '2026-08-02', 64000),
            ],
          ),
        ),
      );

      final state = await session.reloadFromDisk();

      expect(state.state, 'ok', reason: '重试后读盘状态翻转');
      expect(session.service.readState, 'ok');
      expect(session.service.canWrite, isTrue, reason: '修好后可写');

      // 内存 == 磁盘（**长度 + id 集合逐条相等**；裁定 §1.4 核对口径）。
      final disk = jsonDecode(
        store.disk[StorageKeys2.main]! as String,
      ) as Map<String, dynamic>;
      final diskIds =
          (disk['weights']! as List<dynamic>)
              .map((Object? e) => (e! as Map<String, dynamic>)['id'] as String)
              .toList()
            ..sort();
      final entries = await PersistedWeightRepository(session: session).list();
      final memIds = entries.map((WeightEntry e) => e.id).toList()..sort();
      expect(memIds.length, diskIds.length, reason: '长度逐条相等');
      expect(memIds, diskIds, reason: 'id 集合逐条相等');
    });
  });

  group('T2 重试与写并发', () {
    test('reload 排在在途写之后（同一队列 → 不撕裂）', () async {
      final store = _SlowStore(writeDelay: const Duration(milliseconds: 40));
      store.seed(StorageKeys2.main, '{ 这不是合法 JSON');
      final session = await _newSession(store);
      expect(session.service.readState, 'corrupted');

      // 修好磁盘。
      store.seed(
        StorageKeys2.main,
        jsonEncode(
          _envelope(
            weights: <Map<String, dynamic>>[_weight('w1', '2026-08-08', 65000)],
          ),
        ),
      );

      // ⚠️ **模拟在途写**（队列层）：写任务在途时触发 reload →
      //   reload 必须**排在它后面**（发起顺序 = 完成顺序）。
      final inFlight = session.service.queue.submit<void>(() async {
        store.opLog.add('inflight-start');
        await Future<void>.delayed(const Duration(milliseconds: 60));
        store.opLog.add('inflight-end');
      });

      final mark = store.opLog.length;
      final reload = session.reloadFromDisk();
      await Future.wait<void>(<Future<void>>[inFlight, reload]);

      final after = store.opLog.sublist(mark);
      final inflightEnd = after.indexOf('inflight-end');
      final mainRead = after.indexOf('read:${StorageKeys2.main}');
      expect(inflightEnd, greaterThanOrEqualTo(0), reason: '在途写确实跑过');
      expect(
        mainRead,
        greaterThan(inflightEnd),
        reason: 'reload 的读盘排在在途写之后（**没有交错撕裂**）',
      );
    });

    test('reload 在途时的新写按新态判定（坏 → 被拒；好 → 正常写）', () async {
      final store = _SlowStore(readDelay: const Duration(milliseconds: 60));
      store.seed(StorageKeys2.main, '{ 这不是合法 JSON');
      final session = await _newSession(store);
      expect(session.service.readState, 'corrupted');

      // 修好磁盘（**缺 deviceId** → 重载会生成新的 → 触发同任务内落盘写）。
      store.seed(
        StorageKeys2.main,
        jsonEncode(
          _envelope(
            weights: <Map<String, dynamic>>[_weight('w1', '2026-08-08', 65000)],
            withDeviceId: false,
          ),
        ),
      );

      final reload = session.reloadFromDisk();
      // ⚠️ **重载在途**（读盘还没落定 → 状态仍是坏的）→ 新写**被入口拒绝**
      //   （`canWrite == false`；裁定 §1.3 ②「仍坏则写口直接拒绝」）。
      final duringReload = await session.service.save(
        getDB() ?? coreDefaults(),
        quiet: true,
      );
      expect(duringReload, isFalse, reason: '重载在途时状态仍坏 → 写口被拒（canWrite=false）');

      await reload;
      expect(session.service.readState, 'ok', reason: '重载落定 → 好档');

      // 重载后（好档）→ 新写**正常写**（按新态判定）。
      final db = getDB()!;
      db['marker'] = 'after-reload';
      final afterReload = await session.service.save(db, quiet: true);
      expect(afterReload, isTrue, reason: '坏 → 好：写口恢复正常（按新态判定）');

      final disk = jsonDecode(
        store.disk[StorageKeys2.main]! as String,
      ) as Map<String, dynamic>;
      expect(disk['marker'], 'after-reload', reason: '新写落在**重载后的新库**上');
      expect(disk['deviceId'], isNotNull, reason: 'deviceId 已同任务内落盘');
    });
  });

  group('T3 好档时重试无副作用', () {
    test('不重读盘 / 不换库 / 无落盘写', () async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys2.main,
        jsonEncode(
          _envelope(
            weights: <Map<String, dynamic>>[_weight('w1', '2026-08-08', 65000)],
          ),
        ),
      );
      final session = await _newSession(store);
      final dbBefore = identityHashCode(getDB());
      final readsBefore = store.readLog.length;
      final writesBefore = store.writeLog.length;

      final state = await session.reloadFromDisk();

      expect(state.state, 'ok');
      expect(store.readLog.length, readsBefore, reason: '好档 → 不重读盘');
      expect(store.writeLog.length, writesBefore, reason: '好档 → 无落盘写');
      expect(
        identityHashCode(getDB()),
        dbBefore,
        reason: '好档 → 不换库（identityHashCode 不变）',
      );
    });
  });

  group('T4 坏档未修时重试', () {
    test('仍失败 + 旧内存库保留 + 连点只重载一次（单飞）', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys2.main, '{ 这不是合法 JSON');
      final session = await _newSession(store);
      expect(session.service.readState, 'corrupted');

      // 放一份**旧内存库**（模拟「坏档前装过一次」）。
      final oldDb = <String, dynamic>{
        'marker': 'old-db',
        'weights': <dynamic>[],
      };
      setDB(oldDb);
      final readsBefore = store.readLog
          .where((String k) => k == StorageKeys2.main)
          .length;

      // 连点三次「重试」→ **单飞**（实际只重载一次）。
      final results = await Future.wait<StorageReadState>(
        <Future<StorageReadState>>[
          session.reloadFromDisk(),
          session.reloadFromDisk(),
          session.reloadFromDisk(),
        ],
      );

      expect(
        results.every((StorageReadState s) => s.state == 'corrupted'),
        isTrue,
        reason: '仍未修好 → 仍如实报失败（不伪装成功、不崩）',
      );
      final mainReads =
          store.readLog.where((String k) => k == StorageKeys2.main).length -
          readsBefore;
      expect(mainReads, 1, reason: '单飞：连点重试只重载一次');
      expect(identical(getDB(), oldDb), isTrue, reason: '失败保留旧内存库（引用不变）');
      expect(getDB()?['marker'], 'old-db', reason: '失败保留旧内存库（内容不变）');
    });
  });

  group('T5 badVersion / ioError 参数化', () {
    for (final scenario in _FailureScenario.all) {
      test('${scenario.name}：修好后重试 → 恢复', () async {
        final store = FakeRawStore();
        scenario.corrupt(store);
        final session = await _newSession(store);
        expect(session.service.readState, scenario.state, reason: '坏档启动');

        scenario.repair(store);
        final state = await session.reloadFromDisk();

        expect(state.state, 'ok', reason: '${scenario.name} 修好后恢复');
        expect(session.service.canWrite, isTrue);
      });

      test('${scenario.name}：未修时重试 → 仍失败（不崩）', () async {
        final store = FakeRawStore();
        scenario.corrupt(store);
        final session = await _newSession(store);
        expect(session.service.readState, scenario.state);

        final state = await session.reloadFromDisk();

        expect(state.state, scenario.state, reason: '未修 → 仍如实报失败');
        expect(session.service.canWrite, isFalse);
      });
    }
  });

  group('T6 重载 deviceIdFresh', () {
    test('同任务内立即落盘（冷启动不再生成）', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys2.main, '{ 这不是合法 JSON');
      final session = await _newSession(store);

      // 修好的信封**缺 deviceId**。
      store.seed(
        StorageKeys2.main,
        jsonEncode(
          _envelope(
            weights: <Map<String, dynamic>>[_weight('w1', '2026-08-08', 65000)],
            withDeviceId: false,
          ),
        ),
      );

      final state = await session.reloadFromDisk();
      expect(state.deviceIdFresh, isTrue, reason: '缺 deviceId → 本次新生成');
      expect(session.service.canWrite, isTrue);

      // 磁盘已带新 deviceId（**同任务内落盘**）。
      final disk = jsonDecode(
        store.disk[StorageKeys2.main]! as String,
      ) as Map<String, dynamic>;
      expect(disk['deviceId'], isNotNull);
      expect((disk['deviceId']! as String).isNotEmpty, isTrue);
      expect(disk['deviceId'], getDB()?['deviceId']);

      // 冷启动（**新的 service + 同一个盘**）→ 不再生成。
      final session2 = await _newSession(store);
      final state2 = await session2.load();
      expect(state2.state, 'ok');
      expect(state2.deviceIdFresh, isFalse, reason: '冷启动不再生成 deviceId');
      expect(state2.db?['deviceId'], disk['deviceId'], reason: 'deviceId 稳定');
    });
  });

  group('T7 过渡窗口遮蔽', () {
    test('重载在途时并发读等终态（initializing 不穿透）', () async {
      final store = _SlowStore(readDelay: const Duration(milliseconds: 60));
      store.seed(StorageKeys2.main, '{ 这不是合法 JSON');
      final session = await _newSession(store);
      expect(session.service.readState, 'corrupted');

      // 修好磁盘。
      store.seed(
        StorageKeys2.main,
        jsonEncode(
          _envelope(
            weights: <Map<String, dynamic>>[_weight('w1', '2026-08-08', 65000)],
          ),
        ),
      );

      final reload = session.reloadFromDisk();
      // ⚠️ **重载在途** → 并发读（`load()` / `ensureLoaded()` / `ensureReadable()`）。
      final concurrent = session.load();
      final ensured = session.ensureLoaded();
      final readable = ensureReadable(session);

      final state = await concurrent;
      expect(state.state, 'ok', reason: '并发读等的是**终态**（不是旧缓存、不是过渡态）');
      await ensured;
      await expectLater(readable, completes, reason: '并发读不报「读不出来」');
      expect(
        session.service.readState,
        isNot('initializing'),
        reason: '过渡态不穿透',
      );
      await reload;
    });
  });

  group('T8 健康路径零行为变化', () {
    test('load() 仍只装一次（缓存语义未动）', () async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys2.main,
        jsonEncode(
          _envelope(
            weights: <Map<String, dynamic>>[_weight('w1', '2026-08-08', 65000)],
          ),
        ),
      );
      final queue = SerialWriteQueue();
      final service = StorageService(
        rawStore: store,
        todoStore: TodoStore(rawStore: store, queue: queue),
        queue: queue,
      );
      final session = StorageSession(service);

      final first = await session.load();
      final readsAfterFirst = store.readLog.length;
      final second = await session.load();
      await session.ensureLoaded();
      await session.ensureLoaded();

      expect(first.state, 'ok');
      expect(second.state, 'ok');
      expect(
        store.readLog.length,
        readsAfterFirst,
        reason: '重复 load / ensureLoaded 不重读盘（**健康路径零行为变化**）',
      );
    });
  });

  group('体重记录 id（2026-12-08 真机走查抓出）', () {
    String todayKey() {
      final now = DateTime.now();
      final month = now.month.toString().padLeft(2, '0');
      final day = now.day.toString().padLeft(2, '0');
      return '${now.year}-$month-$day';
    }

    test('新加的记录带 id，且写进磁盘、能按 id 找回', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys2.main, jsonEncode(_envelope()));
      final session = await _newSession(store);
      final repo = PersistedWeightRepository(session: session);

      final first = await repo.add(
        WeightEntry(id: '', grams: 72300, dateKey: todayKey(), unit: 'kg'),
      );
      final second = await repo.add(
        WeightEntry(id: '', grams: 72400, dateKey: todayKey(), unit: 'kg'),
      );

      expect(first.id, isNotEmpty, reason: '对话工具与数据中心表单都传空 id，仓储必须补上');
      expect(second.id, isNotEmpty);
      expect(second.id, isNot(first.id), reason: '两次新增不能撞号');

      final disk = jsonDecode(store.disk[StorageKeys2.main]! as String) as Map<String, dynamic>;
      final ids = (disk['weights']! as List<dynamic>)
          .map((Object? e) => (e! as Map<String, dynamic>)['id'] as String)
          .toList();
      expect(ids, containsAll(<String>[first.id, second.id]), reason: '补好的 id 要落盘');

      final found = await repo.find(first.id);
      expect(found?.grams, 72300, reason: '卡上的查看 / 删除按 id 找回这条');
    });

    test('老数据里的空 id 在读列表时回填并落盘', () async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys2.main,
        jsonEncode(
          _envelope(
            weights: <Map<String, dynamic>>[
              _weight('', '2026-08-08', 65000),
              _weight('w2', '2026-08-09', 65100),
            ],
          ),
        ),
      );
      final session = await _newSession(store);
      final entries = await PersistedWeightRepository(session: session).list();

      expect(entries, hasLength(2));
      expect(
        entries.every((WeightEntry one) => one.id.isNotEmpty),
        isTrue,
        reason: '空 id 的记录编辑 / 删除会落到别的记录上',
      );
      expect(entries.map((WeightEntry one) => one.id).toSet(), hasLength(2), reason: '回填不能撞号');

      final disk = jsonDecode(store.disk[StorageKeys2.main]! as String) as Map<String, dynamic>;
      final diskIds = (disk['weights']! as List<dynamic>)
          .map((Object? e) => (e! as Map<String, dynamic>)['id'] as String)
          .toList()
        ..sort();
      final memIds = entries.map((WeightEntry one) => one.id).toList()..sort();
      expect(diskIds, memIds, reason: '回填要落盘，下次启动 id 不变');
    });
  });
}
