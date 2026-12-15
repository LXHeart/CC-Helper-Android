// ============================================================================
// test/storage/daily_plan_store_test.dart —— P1-A · PA-2A 步骤 4
// 每日规划草稿存储（独立键 · 仅当日有效 · 不进导出备份）
// ----------------------------------------------------------------------------
// 依据：docs/development/personal-agent-2026-12-10/workorders/PA-2A.md
//       §3 步骤 4、§4 测试行 4、§5 纪律对照 #5 / #6 / #10；
//       设计 docs/android/requirements/personal-agent-design-2026-12-10.md
//       第二章 §3.2「草稿有效期」、§8「存储键」、§9 A7；总则「不说谎」。
//
// 【覆盖】
//   D1 当日失效（读）：当日草稿可读；次日 00:00:01 → `empty` 且不返回草稿、
//      过期键顺手删掉（不留历史）；当日 23:59:59 仍可读；跨天 `mutate` 拿到的
//      是新一天的空草稿；
//   D2 读侧五态：`empty` / `ok` / `corrupted` / `badVersion` / `ioError`
//      （读不出来不伪装成空、不动盘）；v1 旧格式残留可读、下次写入迁到 v2，
//      过期 v1 照常按过期草稿清掉（M3）；
//   D3 写纪律：读不出来一律不写（`readFailed`）；清空 journal 在途 / 维护闸门
//      关闭 / 事务锁等待超时 → `busy`；写失败如实 `saveFailed`；`notToday` /
//      `invalidDraft` 不落盘；`onChanged` 只在真写成功后发；
//   D4 过期清理是 best-effort（改不了读结论；重读发现已是今日草稿就不删）；
//   D5 落盘形状：键序列钉子 + `version` + `dateKey` + `updatedAt`；
//   D6 经 `StorageService` 装配 + 导出备份不含 `dailyPlan` 键（24 键不回归）
//      + 清空全部后草稿键被删；
//   D7 与计算模块对齐：`kDailyPlanMaxItems == kRitualTopPickCount`；值对象契约。
//
// 【夹具】沿用 `test/support/fake_raw_store.dart` 的 `FakeRawStore`；
//   需要「事务拿不到锁 / 事务失败 / 两次读之间盘面变了」时**派生**一个
//   （不改共享夹具 → 不影响其他席位；手法同 clear_journal_test.dart）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/ritual/daily_ritual_logic.dart';
import 'package:cc_helper_app/storage/daily_plan_store.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/maintenance_gate.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

const String _key = 'shelf-life-manager-v1_daily_plan';

const String _today = '2026-12-13';
const String _tomorrow = '2026-12-14';
const String _yesterday = '2026-12-12';

/// 一份只进草稿、不该出现在别处的标题（导出用例拿它当探针）。
const String _probeTitle = '草稿标题不应出现在备份里';

/// 导出备份的 24 键冻结清单（对照 `storage_export_clear_queue_test.dart`）。
const Set<String> _backupKeys = <String>{
  'schemaVersion',
  'exportedAt',
  'threshold',
  'notify',
  'dnd',
  'analytics',
  'categories',
  'items',
  'weights',
  'weightSettings',
  'ledgerEntries',
  'todo',
  'notes',
  'habits',
  'schedule',
  'sleep',
  'personalMemory',
  'chat',
  'preferences',
  'weeklySummaries',
  'ledgerBudget',
  'scheduledTasks',
  'crossDomainLinks',
  'chat.archives',
};

const List<Map<String, dynamic>> _threePicks = <Map<String, dynamic>>[
  <String, dynamic>{'id': 't1', 'title': '交周报'},
  <String, dynamic>{'id': 't2', 'title': '买米'},
  <String, dynamic>{'id': 't3', 'title': '给妈妈打电话'},
];

/// 四件（**超过**件数上限）。
const List<Map<String, dynamic>> _fourPicks = <Map<String, dynamic>>[
  <String, dynamic>{'id': 't1', 'title': '交周报'},
  <String, dynamic>{'id': 't2', 'title': '买米'},
  <String, dynamic>{'id': 't3', 'title': '给妈妈打电话'},
  <String, dynamic>{'id': 't4', 'title': '第四件'},
];

/// 固定时钟：2026-12-13 09:00（设备本地时间）。
DateTime _fixedNow() => DateTime(2026, 12, 13, 9);

/// 「今天」的最后一秒。
DateTime _endOfToday() => DateTime(2026, 12, 13, 23, 59, 59);

/// 「明天」的第一秒（次日 00:00 之后 → 旧草稿失效）。
DateTime _startOfTomorrow() => DateTime(2026, 12, 14, 0, 0, 1);

/// 造 [count] 件草稿事（`t1` / `t2` / …）。
List<DailyPlanItem> _items(int count) => <DailyPlanItem>[
  for (var i = 1; i <= count; i++) DailyPlanItem(id: 't$i', title: '事项 $i'),
];

/// 造一份草稿信封落盘文本（**测试自建**，不经 `toMap` → 两边不一起漂）。
String _envelopeJson({
  required String dateKey,
  Object? recommended = const <Map<String, dynamic>>[],
  Object? selected,
  Object? eveningCompleted,
  Object? eveningDueToday,
  Object version = 2,
  int updatedAt = 1700000000000,
}) {
  return jsonEncode(<String, dynamic>{
    'version': version,
    'dateKey': dateKey,
    'updatedAt': updatedAt,
    'recommended': recommended,
    'selected': selected,
    'eveningCompleted': eveningCompleted,
    'eveningDueToday': eveningDueToday,
  });
}

/// 一份**合法**的当日信封字段（坏档用例在其上改一个字段 / 去一个字段）。
Map<String, Object?> _validFields() => <String, Object?>{
  'version': 2,
  'dateKey': _today,
  'updatedAt': 0,
  'recommended': _threePicks,
  'selected': null,
  'dismissed': <String>[],
  'eveningCompleted': null,
  'eveningDueToday': null,
};

/// 合法信封**改一个字段**后的落盘文本。
String _envelopeWith(String key, Object? value) =>
    jsonEncode(<String, Object?>{..._validFields(), key: value});

/// 合法信封**去掉一个字段**后的落盘文本。
String _envelopeWithout(String key) {
  final fields = Map<String, Object?>.from(_validFields())..remove(key);
  return jsonEncode(fields);
}

/// 草稿存储层（独立队列 + 独立闸门；[now] 缺省 = 固定在今天 09:00）。
DailyPlanStore _store(
  FakeRawStore raw, {
  DateTime Function()? now,
  SerialWriteQueue? queue,
}) {
  return DailyPlanStore(
    rawStore: raw,
    queue: queue ?? SerialWriteQueue(),
    gate: MaintenanceGate(),
    now: now ?? _fixedNow,
  );
}

/// 主信封（**字段照搬 clear_journal_test.dart**）。
Map<String, dynamic> _mainEnvelope() => <String, dynamic>{
  'schemaVersion': 5,
  'threshold': 7,
  'notify': true,
  'dnd': false,
  'analytics': true,
  'continuousMode': true,
  'categories': <dynamic>[],
  'items': <dynamic>[
    <String, dynamic>{
      'id': 'i1',
      'name': '牛奶',
      'categoryId': 'c1',
      'createdAt': 0,
      'expiresAt': 0,
      'status': 'fresh',
    },
  ],
  'weights': <dynamic>[],
  'ledgerEntries': <dynamic>[],
  'weightSettings': <String, dynamic>{'unit': 'kg'},
  'deviceId': 'd-test0001',
  'lastCategory': null,
  'lastShelfByCat': <String, dynamic>{},
};

/// 存储编排层（草稿存储层未注入 → 就地构造；时钟取 `coreNow`）。
StorageService _service(FakeRawStore raw, {DailyPlanStore? dailyPlanStore}) {
  final queue = SerialWriteQueue();
  return StorageService(
    rawStore: raw,
    todoStore: TodoStore(rawStore: raw, queue: queue),
    dailyPlanStore: dailyPlanStore,
    queue: queue,
  );
}

/// 读出盘上草稿信封（解码后的对象）。
Map<String, dynamic> _saved(FakeRawStore raw) =>
    jsonDecode(raw.disk[_key]! as String) as Map<String, dynamic>;

/// 往盘上放「主信封 + 一份当日草稿」，返回已装载的存储编排层。
Future<StorageService> _loadedWithDraft(FakeRawStore raw) async {
  raw.seed('shelf-life-manager-v1', jsonEncode(_mainEnvelope()));
  final service = _service(raw);
  expect((await service.load()).loadError, isFalse);
  final written = await service.dailyPlanStore.mutate(
    (current) => current.copyWith(
      recommended: <DailyPlanItem>[
        const DailyPlanItem(id: 't1', title: _probeTitle),
      ],
    ),
  );
  expect(written.written, isTrue, reason: '前置：草稿确实落盘了');
  return service;
}

/// 事务拿不到跨引擎文件锁（**回调没执行** = 什么都没写）。
class _LockTimeoutStore extends FakeRawStore {
  @override
  Future<T> transaction<T>(Future<T> Function() action) {
    throw RawStoreTransactionException('lockTimeout');
  }
}

/// 事务以 IO 错误失败。
class _TransactionIoErrorStore extends FakeRawStore {
  @override
  Future<T> transaction<T>(Future<T> Function() action) {
    throw RawStoreTransactionException('ioError');
  }
}

/// 草稿键**第一次读**返回 [staleOnce]、之后照常读盘（模拟「两次读之间
/// 另一引擎把过期草稿换成了今日草稿」）。
class _StaleThenFreshStore extends FakeRawStore {
  /// 第一次读草稿键时返回的过期值（读完即清）。
  String? staleOnce;

  @override
  Future<RawRead> read(String key) async {
    final stale = staleOnce;
    if (key == _key && stale != null) {
      staleOnce = null;
      return RawRead(RawReadState.present, stale);
    }
    return super.read(key);
  }
}

void main() {
  setUp(() {
    setDB(null);
    coreNow = _fixedNow;
  });

  tearDown(() {
    coreNow = DateTime.now;
  });

  group('D1 当日失效（读侧）', () {
    test('空盘 → empty（当日没有草稿；不是错误态）', () async {
      final raw = FakeRawStore();
      final read = await _store(raw).load();
      expect(read.state, 'empty');
      expect(read.draft, isNull);
      expect(read.readable, isTrue);
      expect(read.staleDiscarded, isFalse);
    });

    test('当日草稿 → ok，推荐 / 勾选 / 复盘数逐值往返', () async {
      final raw = FakeRawStore();
      raw.seed(
        _key,
        _envelopeJson(
          dateKey: _today,
          recommended: _threePicks,
          selected: <Map<String, dynamic>>[_threePicks[0]],
          eveningCompleted: 2,
          eveningDueToday: 1,
          updatedAt: 1234,
        ),
      );
      final read = await _store(raw).load();
      expect(read.state, 'ok');
      expect(read.draft, isNotNull);
      expect(read.draft!.dateKey, _today);
      expect(read.draft!.recommended, const <DailyPlanItem>[
        DailyPlanItem(id: 't1', title: '交周报'),
        DailyPlanItem(id: 't2', title: '买米'),
        DailyPlanItem(id: 't3', title: '给妈妈打电话'),
      ]);
      expect(read.draft!.selected, const <DailyPlanItem>[
        DailyPlanItem(id: 't1', title: '交周报'),
      ]);
      expect(read.draft!.eveningCompleted, 2);
      expect(read.draft!.eveningDueToday, 1);
      expect(read.updatedAt, 1234, reason: '存储原值如实带回');
      expect(read.staleDiscarded, isFalse);
    });

    test('「尚未勾选 / 尚未复盘」= null，往返仍是 null（不伪装成空数组 / 0）', () async {
      final raw = FakeRawStore();
      raw.seed(_key, _envelopeJson(dateKey: _today, recommended: _threePicks));
      final draft = (await _store(raw).load()).draft!;
      expect(draft.selected, isNull);
      expect(draft.eveningCompleted, isNull);
      expect(draft.eveningDueToday, isNull);
      expect(draft.recommended, hasLength(3));
    });

    test('当日 23:59:59 → 仍是今天的草稿（ok），盘不动', () async {
      final raw = FakeRawStore();
      raw.seed(_key, _envelopeJson(dateKey: _today, recommended: _threePicks));
      final read = await _store(raw, now: _endOfToday).load();
      expect(read.state, 'ok');
      expect(read.draft!.dateKey, _today);
      expect(raw.has(_key), isTrue, reason: '没过期就不动盘');
      expect(raw.removeLog, isEmpty);
    });

    test('次日 00:00:01 → empty：旧草稿不返回，过期键被删（不留历史）', () async {
      final raw = FakeRawStore();
      raw.seed(_key, _envelopeJson(dateKey: _today, recommended: _threePicks));
      var notified = 0;
      final store = _store(raw, now: _startOfTomorrow);
      store.onChanged = () => notified++;
      final read = await store.load();
      expect(read.state, 'empty');
      expect(read.draft, isNull, reason: '**过期草稿不返回**');
      expect(read.readable, isTrue, reason: '当日没有草稿是合法空态');
      expect(read.staleDiscarded, isTrue, reason: '过期键顺手删掉');
      expect(raw.has(_key), isFalse);
      expect(notified, 0, reason: '过期清理不是「写入成功」→ 不发 onChanged');
    });

    for (final staleDate in <String>[_yesterday, '2026-12-01', _tomorrow]) {
      test('盘上草稿 dateKey = $staleDate（≠ 今天）→ empty、不返回草稿', () async {
        final raw = FakeRawStore();
        raw.seed(
          _key,
          _envelopeJson(dateKey: staleDate, recommended: _threePicks),
        );
        final read = await _store(raw).load();
        expect(read.state, 'empty');
        expect(read.draft, isNull);
      });
    }

    test('跨天后 mutate → fn 拿到的是**新一天的空草稿**；盘上只留新的一份', () async {
      final raw = FakeRawStore();
      raw.seed(_key, _envelopeJson(dateKey: _today, recommended: _threePicks));
      final store = _store(raw, now: _startOfTomorrow);
      DailyPlanDraft? seen;
      final result = await store.mutate((current) {
        seen = current;
        return current.copyWith(recommended: _items(1));
      });
      expect(result.ok, isTrue, reason: '过期草稿不算「读不出来」');
      expect(seen!.dateKey, _tomorrow, reason: '旧草稿对今天而言不存在');
      expect(seen!.recommended, isEmpty);
      expect(_saved(raw)['dateKey'], _tomorrow);
      expect((_saved(raw)['recommended'] as List<dynamic>).length, 1);
    });
  });

  group('D2 读侧五态（读不出来不伪装成空、不动盘）', () {
    test('读抛错 → ioError；盘不动', () async {
      final raw = FakeRawStore();
      raw.seed(
        _key,
        _envelopeJson(dateKey: _yesterday, recommended: _threePicks),
      );
      raw.failReadKeys.add(_key);
      final read = await _store(raw).load();
      expect(read.state, 'ioError');
      expect(read.draft, isNull);
      expect(read.readable, isFalse);
      expect(raw.has(_key), isTrue, reason: '读不出来 ≠ 没有草稿 → 不删');
    });

    // ⚠️ 每条 = **合法信封只坏一处**（其余字段原样）→ 精确钉住是哪一处不合法。
    final corrupted = <(String, String)>[
      ('不是合法 JSON', '{ 这不是合法 JSON'),
      ('顶层不是对象', '[1, 2, 3]'),
      ('缺 updatedAt', _envelopeWithout('updatedAt')),
      ('updatedAt 为负', _envelopeWith('updatedAt', -1)),
      ('updatedAt 不是整数', _envelopeWith('updatedAt', '1')),
      ('updatedAt 是小数', _envelopeWith('updatedAt', 1.5)),
      ('缺 dateKey', _envelopeWithout('dateKey')),
      ('dateKey 不是真实日历日', _envelopeWith('dateKey', '2026-02-30')),
      ('dateKey 带时间', _envelopeWith('dateKey', '2026-12-13T09:00:00.000')),
      ('dateKey 不是字符串', _envelopeWith('dateKey', 20261213)),
      ('缺 recommended', _envelopeWithout('recommended')),
      ('recommended 不是列表', _envelopeWith('recommended', 't1')),
      ('推荐条目不是对象', _envelopeWith('recommended', <Object?>['t1'])),
      (
        '推荐条目缺 title',
        _envelopeWith('recommended', <Object?>[
          <String, Object?>{'id': 't1'},
        ]),
      ),
      (
        '推荐 id 为空串',
        _envelopeWith('recommended', <Object?>[
          <String, Object?>{'id': '', 'title': '交周报'},
        ]),
      ),
      (
        '推荐 id 重复',
        _envelopeWith('recommended', <Object?>[
          <String, Object?>{'id': 't1', 'title': '交周报'},
          <String, Object?>{'id': 't1', 'title': '买米'},
        ]),
      ),
      ('推荐 4 件（超上限）', _envelopeWith('recommended', _fourPicks)),
      (
        '勾选条目缺 id',
        _envelopeWith('selected', <Object?>[
          <String, Object?>{'title': '交周报'},
        ]),
      ),
      (
        '勾选 id 重复',
        _envelopeWith('selected', <Object?>[
          <String, Object?>{'id': 't1', 'title': '交周报'},
          <String, Object?>{'id': 't1', 'title': '交周报（重复）'},
        ]),
      ),
      ('勾选 4 件（超上限）', _envelopeWith('selected', _fourPicks)),
      ('eveningCompleted 为负', _envelopeWith('eveningCompleted', -1)),
      ('eveningDueToday 不是整数', _envelopeWith('eveningDueToday', '1')),
      ('eveningCompleted 是小数', _envelopeWith('eveningCompleted', 1.5)),
    ];
    for (final (label, rawValue) in corrupted) {
      test('$label → corrupted；坏档原样留在盘上', () async {
        final raw = FakeRawStore();
        raw.seed(_key, rawValue);
        final read = await _store(raw).load();
        expect(read.state, 'corrupted');
        expect(read.readable, isFalse);
        expect(raw.disk[_key], rawValue, reason: '坏档不删不改（读侧不动盘）');
        expect(raw.removeLog, isEmpty);
      });
    }

    test('坏档（dateKey 是昨天）也不会被「过期清理」误删', () async {
      final raw = FakeRawStore();
      const broken = '{"version":1,"dateKey":"$_yesterday","updatedAt":0,';
      raw.seed(_key, broken);
      final read = await _store(raw).load();
      expect(read.state, 'corrupted');
      expect(raw.disk[_key], broken);
      expect(raw.removeLog, isEmpty);
    });

    final badVersions = <String>[
      _envelopeJson(dateKey: _today, version: 3),
      _envelopeJson(dateKey: _today, version: 0),
      _envelopeJson(dateKey: _today, version: '1'),
      _envelopeJson(dateKey: _today, version: 1.5),
      _envelopeWithout('version'),
    ];
    for (var i = 0; i < badVersions.length; i++) {
      test('不认识的版本（用例 ${i + 1}）→ badVersion；原样留在盘上', () async {
        final raw = FakeRawStore();
        raw.seed(_key, badVersions[i]);
        final read = await _store(raw).load();
        expect(read.state, 'badVersion');
        expect(read.readable, isFalse);
        expect(raw.disk[_key], badVersions[i]);
      });
    }

    test('当前信封版本 = 2（含 dismissed 字段）', () {
      expect(kDailyPlanVersion, 2);
    });

    test('v1 残留（当日）→ 可读；下次写入落 v2（M3 懒迁移）', () async {
      final raw = FakeRawStore();
      raw.seed(
        _key,
        _envelopeJson(
          dateKey: _today,
          version: 1,
          recommended: _threePicks,
          eveningCompleted: 2,
        ),
      );
      final store = _store(raw);

      final read = await store.load();
      expect(read.state, 'ok', reason: '可解析的旧版本不让整键卡在 badVersion');
      expect(read.readable, isTrue);
      expect(read.draft!.dateKey, _today);
      expect(read.draft!.recommended, hasLength(3));
      expect(read.draft!.dismissed, isEmpty, reason: 'v1 没有 dismissed → 空列表');
      expect(read.draft!.eveningCompleted, 2);

      // 勾选 / 「不用了」/ 晚间快照的写入口不再 readFailed。
      final written = await store.saveDismissed(<String>['t1']);
      expect(written.ok, isTrue, reason: written.reason);
      expect(written.written, isTrue);
      expect(_saved(raw)['version'], kDailyPlanVersion, reason: '写入即迁到当前版本');
      expect(_saved(raw)['dismissed'], <String>['t1']);
      final again = await store.load();
      expect(again.state, 'ok');
      expect(again.draft!.dismissed, <String>['t1']);
    });

    test('v1 残留（dateKey 已过期）→ empty，且被过期清理删掉（M3）', () async {
      final raw = FakeRawStore();
      raw.seed(
        _key,
        _envelopeJson(
          dateKey: _yesterday,
          version: 1,
          recommended: _threePicks,
        ),
      );

      final read = await _store(raw).load();

      expect(read.state, 'empty');
      expect(read.staleDiscarded, isTrue);
      expect(raw.has(_key), isFalse, reason: '旧版本残留也按过期草稿清掉');
    });
  });

  group('D3 写纪律（读 → 改 → 写的唯一入口）', () {
    test('空盘 mutate → 落盘；fn 拿到 dateKey = 今天的空草稿', () async {
      final raw = FakeRawStore();
      final store = _store(raw);
      var notified = 0;
      store.onChanged = () => notified++;
      DailyPlanDraft? seen;
      final result = await store.mutate((current) {
        seen = current;
        return current.copyWith(recommended: _items(3));
      });
      expect(result.ok, isTrue);
      expect(result.reason, '');
      expect(result.written, isTrue);
      expect(seen!.dateKey, _today);
      expect(seen!.recommended, isEmpty);
      expect(seen!.selected, isNull);
      expect(result.draft!.dateKey, _today);
      expect(result.draft!.recommended, _items(3));
      expect(raw.has(_key), isTrue);
      expect(notified, 1, reason: '真写成功 → onChanged 发一次');
      final read = await store.load();
      expect(read.state, 'ok');
      expect(read.draft!.recommended, _items(3));
    });

    test('同日再写 → 读改写（推荐保持、勾选与复盘数落盘）', () async {
      final raw = FakeRawStore();
      final store = _store(raw);
      await store.mutate((current) => current.copyWith(recommended: _items(3)));
      final result = await store.mutate(
        (current) => current.copyWith(
          selected: <DailyPlanItem>[current.recommended[1]],
          eveningCompleted: 2,
          eveningDueToday: 1,
        ),
      );
      expect(result.written, isTrue);
      final read = await store.load();
      expect(read.state, 'ok');
      expect(read.draft!.recommended, _items(3), reason: '没改的字段保持');
      expect(read.draft!.selected, const <DailyPlanItem>[
        DailyPlanItem(id: 't2', title: '事项 2'),
      ]);
      expect(read.draft!.eveningCompleted, 2);
      expect(read.draft!.eveningDueToday, 1);
    });

    test('「今天」在任务出队时才取时钟（排在前面的写跨过午夜也落对日期）', () async {
      final raw = FakeRawStore();
      final queue = SerialWriteQueue();
      var clock = _fixedNow();
      final store = _store(raw, now: () => clock, queue: queue);
      // ⚠️ 先排一个「把时钟拨到明天」的任务：mutate 在它**出队之前**入队
      //   （同步代码先于队列的微任务）→ mutate 出队时「今天」已是明天。
      final flipping = queue.submit<void>(() async {
        clock = _startOfTomorrow();
      });
      final result = await store.mutate(
        (current) => current.copyWith(recommended: _items(1)),
      );
      await flipping;
      expect(result.written, isTrue);
      expect(result.draft!.dateKey, _tomorrow);
      expect(_saved(raw)['dateKey'], _tomorrow);
    });

    final unreadable = <(String, String, String)>[
      ('ioError', 'ioError', _envelopeJson(dateKey: _today)),
      ('坏 JSON', 'corrupted', '{ 这不是合法 JSON'),
      ('未来版本', 'badVersion', _envelopeJson(dateKey: _today, version: 3)),
    ];
    for (final (label, state, rawValue) in unreadable) {
      test('$label → readFailed：fn 不执行、不写盘（不整份覆盖坏档）', () async {
        final raw = FakeRawStore();
        raw.seed(_key, rawValue);
        if (state == 'ioError') raw.failReadKeys.add(_key);
        var calls = 0;
        var notified = 0;
        final store = _store(raw);
        store.onChanged = () => notified++;
        final result = await store.mutate((current) {
          calls++;
          return current.copyWith(recommended: _items(3));
        });
        expect(result.ok, isFalse);
        expect(result.reason, 'readFailed');
        expect(result.written, isFalse);
        expect(result.readState, state);
        expect(calls, 0);
        expect(raw.writeLog, isNot(contains(_key)));
        expect(notified, 0);
        if (state != 'ioError') expect(raw.disk[_key], rawValue);
      });
    }

    test('清空 journal 在途 → busy：fn 不执行、不写盘、journal 原样', () async {
      final raw = FakeRawStore();
      raw.seed(StorageKeys.clearUndo, 'pending-clear');
      var calls = 0;
      final result = await _store(raw).mutate((current) {
        calls++;
        return current.copyWith(recommended: _items(3));
      });
      expect(result.ok, isFalse);
      expect(result.reason, 'busy');
      expect(result.written, isFalse);
      expect(calls, 0);
      expect(raw.writeLog, isEmpty);
      expect(raw.disk[StorageKeys.clearUndo], 'pending-clear');
    });

    test('维护闸门关闭 → busy（不排队、不读盘）', () async {
      final raw = FakeRawStore();
      final gate = MaintenanceGate();
      await gate.close(MaintenancePhase.recoveryRequired);
      final store = DailyPlanStore(
        rawStore: raw,
        queue: SerialWriteQueue(),
        gate: gate,
        now: _fixedNow,
      );
      var calls = 0;
      final result = await store.mutate((current) {
        calls++;
        return current.copyWith(recommended: _items(3));
      });
      expect(result.ok, isFalse);
      expect(result.reason, 'busy');
      expect(calls, 0);
      expect(raw.readLog, isEmpty);
      expect(raw.writeLog, isEmpty);
    });

    test('事务锁等待超时（回调没执行）→ busy、不写盘', () async {
      final raw = _LockTimeoutStore();
      final result = await _store(raw)
          .mutate((current) => current.copyWith(recommended: _items(3)));
      expect(result.ok, isFalse);
      expect(result.reason, 'busy');
      expect(result.written, isFalse);
      expect(raw.writeLog, isEmpty);
    });

    test('事务以 IO 错误失败 → saveFailed（不谎报成功）', () async {
      final raw = _TransactionIoErrorStore();
      var notified = 0;
      final store = _store(raw);
      store.onChanged = () => notified++;
      final result = await store.mutate(
        (current) => current.copyWith(recommended: _items(3)),
      );
      expect(result.ok, isFalse);
      expect(result.reason, 'saveFailed');
      expect(result.written, isFalse);
      expect(notified, 0);
    });

    test('写盘失败 → saveFailed、written = false、onChanged 不发', () async {
      final raw = FakeRawStore();
      raw.failWriteKeys.add(_key);
      var notified = 0;
      final store = _store(raw);
      store.onChanged = () => notified++;
      final result = await store.mutate(
        (current) => current.copyWith(recommended: _items(3)),
      );
      expect(result.ok, isFalse);
      expect(result.reason, 'saveFailed');
      expect(result.written, isFalse);
      expect(result.draft, isNull, reason: '写之前盘上没有当日草稿');
      expect(raw.has(_key), isFalse);
      expect(notified, 0);
    });

    test('写盘失败时盘上已有的当日草稿原样保留（随结果带回）', () async {
      final raw = FakeRawStore();
      raw.seed(_key, _envelopeJson(dateKey: _today, recommended: _threePicks));
      raw.failWriteKeys.add(_key);
      final result = await _store(raw)
          .mutate((current) => current.copyWith(recommended: _items(1)));
      expect(result.reason, 'saveFailed');
      expect(result.draft!.recommended, hasLength(3), reason: '写之前的那份');
      expect(
        jsonDecode(raw.disk[_key]! as String),
        jsonDecode(_envelopeJson(dateKey: _today, recommended: _threePicks)),
      );
    });

    test('fn 返回 null → 本次不写（ok、written = false、onChanged 不发）', () async {
      final raw = FakeRawStore();
      var notified = 0;
      final store = _store(raw);
      store.onChanged = () => notified++;
      final result = await store.mutate((current) => null);
      expect(result.ok, isTrue);
      expect(result.reason, '');
      expect(result.written, isFalse);
      expect(result.draft, isNull);
      expect(raw.writeLog, isEmpty);
      expect(notified, 0);
    });

    test('草稿不属于今天（生成与落盘之间跨过午夜）→ notToday、不写盘', () async {
      final raw = FakeRawStore();
      final result = await _store(raw).mutate(
        (_) => DailyPlanDraft(dateKey: _yesterday, recommended: _items(1)),
      );
      expect(result.ok, isFalse);
      expect(result.reason, 'notToday');
      expect(result.written, isFalse);
      expect(raw.writeLog, isEmpty);
    });

    test('写出读不回来的草稿（超上限 / 空 id / id 重复）→ invalidDraft、不写盘', () async {
      final bad = <DailyPlanDraft>[
        DailyPlanDraft(dateKey: _today, recommended: _items(4)),
        const DailyPlanDraft(
          dateKey: _today,
          recommended: <DailyPlanItem>[DailyPlanItem(id: '', title: '空 id')],
        ),
        const DailyPlanDraft(
          dateKey: _today,
          recommended: <DailyPlanItem>[
            DailyPlanItem(id: 'dup', title: '第一件'),
            DailyPlanItem(id: 'dup', title: '第二件'),
          ],
        ),
        DailyPlanDraft(
          dateKey: _today,
          recommended: _items(1),
          eveningCompleted: -1,
        ),
      ];
      for (final draft in bad) {
        final raw = FakeRawStore();
        final result = await _store(raw).mutate((_) => draft);
        expect(result.ok, isFalse);
        expect(result.reason, 'invalidDraft');
        expect(result.written, isFalse);
        expect(raw.writeLog, isEmpty);
      }
    });

    test('对照：空推荐列表是合法草稿（当日还没有推荐）', () async {
      final raw = FakeRawStore();
      final result = await _store(raw).mutate(
        (_) => const DailyPlanDraft(
          dateKey: _today,
          recommended: <DailyPlanItem>[],
        ),
      );
      expect(result.written, isTrue);
      expect(_saved(raw)['recommended'], <Object>[]);
      expect((await _store(raw).load()).state, 'ok');
    });

    test('fn 抛错（含 copyWith 传错类型的 TypeError）→ saveFailed、不写盘', () async {
      for (final throws in <bool>[true, false]) {
        final raw = FakeRawStore();
        final result = await _store(raw).mutate((current) {
          if (throws) throw StateError('boom');
          return current.copyWith(selected: 'not-a-list');
        });
        expect(result.ok, isFalse);
        expect(result.reason, 'saveFailed');
        expect(raw.writeLog, isEmpty);
      }
    });
  });

  group('D4 过期清理是 best-effort（改不了读结论）', () {
    test('清空 journal 在途 → 过期草稿不删（读结论仍是 empty）', () async {
      final raw = FakeRawStore();
      raw.seed(StorageKeys.clearUndo, 'pending-clear');
      raw.seed(
        _key,
        _envelopeJson(dateKey: _yesterday, recommended: _threePicks),
      );
      final read = await _store(raw).load();
      expect(read.state, 'empty');
      expect(read.staleDiscarded, isFalse);
      expect(raw.has(_key), isTrue);
      expect(raw.removeLog, isEmpty);
    });

    test('维护闸门关闭 → 过期草稿不删', () async {
      final raw = FakeRawStore();
      raw.seed(
        _key,
        _envelopeJson(dateKey: _yesterday, recommended: _threePicks),
      );
      final gate = MaintenanceGate();
      await gate.close(MaintenancePhase.outcomeUnknown);
      final store = DailyPlanStore(
        rawStore: raw,
        queue: SerialWriteQueue(),
        gate: gate,
        now: _fixedNow,
      );
      final read = await store.load();
      expect(read.state, 'empty', reason: '读不受闸门限制，如实报当日没有草稿');
      expect(read.staleDiscarded, isFalse);
      expect(raw.has(_key), isTrue);
      expect(raw.removeLog, isEmpty);
    });

    test('删不掉（IO 失败）→ 读结论仍是 empty，键留在盘上', () async {
      final raw = FakeRawStore();
      raw.seed(
        _key,
        _envelopeJson(dateKey: _yesterday, recommended: _threePicks),
      );
      raw.failRemoveKeys.add(_key);
      final read = await _store(raw).load();
      expect(read.state, 'empty');
      expect(read.draft, isNull);
      expect(read.staleDiscarded, isFalse);
      expect(raw.has(_key), isTrue);
    });

    test('事务内重读发现盘上已是**今日**草稿 → 不删（不误删另一引擎刚写的）', () async {
      final raw = _StaleThenFreshStore();
      raw.staleOnce = _envelopeJson(
        dateKey: _yesterday,
        recommended: _threePicks,
      );
      raw.seed(_key, _envelopeJson(dateKey: _today, recommended: _threePicks));
      final read = await _store(raw).load();
      expect(read.state, 'empty', reason: '本次读看到的确实是过期草稿');
      expect(read.staleDiscarded, isFalse);
      expect(raw.has(_key), isTrue);
      expect(raw.removeLog, isEmpty);
    });

    test('清理事务本身失败 → 不抛出，读结论仍是 empty', () async {
      final raw = _TransactionIoErrorStore();
      raw.seed(
        _key,
        _envelopeJson(dateKey: _yesterday, recommended: _threePicks),
      );
      final read = await _store(raw).load();
      expect(read.state, 'empty');
      expect(read.staleDiscarded, isFalse);
      expect(raw.has(_key), isTrue);
    });
  });

  group('D5 落盘形状（键序列钉子）', () {
    test('写入后的 JSON：8 个键按序 + version = 2 + dateKey + updatedAt', () async {
      final raw = FakeRawStore();
      final written = await _store(raw)
          .mutate((current) => current.copyWith(recommended: _items(3)));
      expect(written.written, isTrue);
      final saved = _saved(raw);
      expect(saved.keys.toList(), <String>[
        'version',
        'dateKey',
        'updatedAt',
        'recommended',
        'selected',
        'dismissed',
        'eveningCompleted',
        'eveningDueToday',
      ]);
      expect(saved['version'], kDailyPlanVersion);
      expect(saved['dateKey'], _today);
      expect(saved['updatedAt'], _fixedNow().millisecondsSinceEpoch);
      expect(saved['recommended'], <Object>[
        <String, dynamic>{'id': 't1', 'title': '事项 1'},
        <String, dynamic>{'id': 't2', 'title': '事项 2'},
        <String, dynamic>{'id': 't3', 'title': '事项 3'},
      ]);
      expect(saved.containsKey('selected'), isTrue);
      expect(saved['selected'], isNull, reason: '「尚未勾选」显式落 null');
      expect(saved['dismissed'], <Object>[]);
      expect(saved['eveningCompleted'], isNull);
      expect(saved['eveningDueToday'], isNull);
    });
  });

  group('D6 经 StorageService：装配 / 导出 / 清空', () {
    test('装配：未注入 → 就地构造，与服务共用同一条写队列与同一个闸门', () {
      final raw = FakeRawStore();
      final service = _service(raw);
      final store = service.dailyPlanStore;
      expect(identical(store.queue, service.queue), isTrue);
      expect(identical(store.gate, service.gate), isTrue);
      expect(identical(store.rawStore, raw), isTrue);
      expect(DailyPlanStore.key, StorageKeys.dailyPlan);
      expect(StorageKeys.dailyPlan, _key);
      expect(store.todayKey, _today, reason: '时钟取 coreNow（与本文件各 store 同源）');
    });

    test('装配：可注入（调用方自带时钟 / 队列）', () {
      final raw = FakeRawStore();
      final injected = _store(raw, now: _startOfTomorrow);
      final service = _service(raw, dailyPlanStore: injected);
      expect(identical(service.dailyPlanStore, injected), isTrue);
      expect(service.dailyPlanStore.todayKey, _tomorrow);
    });

    test('启动装载清掉非今日草稿：不打开规划页也不留键（C7）', () async {
      final raw = FakeRawStore();
      raw.seed('shelf-life-manager-v1', jsonEncode(_mainEnvelope()));
      raw.seed(
        _key,
        _envelopeJson(dateKey: _yesterday, recommended: _threePicks),
      );
      coreNow = _startOfTomorrow;
      final service = _service(raw);

      final state = await service.load();

      expect(state.loadError, isFalse);
      expect(raw.has(_key), isFalse, reason: '昨天的草稿不应长期留在盘上');
      expect(raw.removeLog, contains(_key));
    });

    test('启动装载也能清掉 v1 残留（M3）', () async {
      final raw = FakeRawStore();
      raw.seed('shelf-life-manager-v1', jsonEncode(_mainEnvelope()));
      raw.seed(
        _key,
        _envelopeJson(
          dateKey: _yesterday,
          version: 1,
          recommended: _threePicks,
        ),
      );
      coreNow = _startOfTomorrow;
      final service = _service(raw);

      final state = await service.load();

      expect(state.loadError, isFalse);
      expect(raw.has(_key), isFalse, reason: '旧版本残留也要按非今日草稿清掉');
      expect(raw.removeLog, contains(_key));
    });

    test('启动清理不动读不出来的坏档（不猜、不误删）', () async {
      final raw = FakeRawStore();
      raw.seed('shelf-life-manager-v1', jsonEncode(_mainEnvelope()));
      raw.seed(_key, '{broken');
      coreNow = _startOfTomorrow;
      final service = _service(raw);

      await service.load();

      expect(raw.disk[_key], '{broken');
    });

    test('盘上有当日草稿 → exportBackup 不含 dailyPlan 键（24 键不回归）', () async {
      final raw = FakeRawStore();
      final service = await _loadedWithDraft(raw);
      expect(raw.has(_key), isTrue);

      final backup = await service.exportBackup();
      expect(backup.ok, isTrue);
      final payload = jsonDecode(backup.json!) as Map<String, dynamic>;
      expect(payload.keys.length, 24);
      expect(payload.keys.toSet(), _backupKeys);
      expect(payload.containsKey('dailyPlan'), isFalse);
      expect(backup.json!.contains(_probeTitle), isFalse, reason: '草稿内容不进备份');
    });

    test('草稿键读不出来（坏档 / IO 错误）→ 导出仍成功（导出根本不读本键）', () async {
      final raw = FakeRawStore();
      raw.seed(_key, '{ 这不是合法草稿');
      final service = _service(raw);
      expect((await service.load()).loadError, isFalse);
      // ⚠️ `load()` 本身会在装载事务里读一次草稿键做过期清理（评审 C7）→
      //   这里只把**导出期间**新增的读取拿来断言，不把这次合法读取算进去。
      final readsBeforeExport = raw.readLog
          .where((String key) => key == _key)
          .length;
      final backup = await service.exportBackup();
      expect(backup.ok, isTrue);
      raw.failReadKeys.add(_key);
      expect((await service.exportBackup()).ok, isTrue);
      expect(
        raw.readLog.where((String key) => key == _key).length,
        readsBeforeExport,
        reason: '导出全程没有读过草稿键',
      );
    });

    test('清空全部 → 草稿键被删；再读为 empty', () async {
      final raw = FakeRawStore();
      final service = await _loadedWithDraft(raw);
      final cleared = await service.clearAll();
      expect(cleared.ok, isTrue);
      expect(cleared.status, 'cleared');
      expect(raw.has(_key), isFalse, reason: '草稿键随槽位删除');
      final read = await service.dailyPlanStore.load();
      expect(read.state, 'empty');
      expect(read.draft, isNull);
    });
  });

  group('D7 与计算模块对齐 + 值对象契约', () {
    test('件数上限与晨间推荐数同值（kDailyPlanMaxItems == kRitualTopPickCount）', () {
      expect(kRitualTopPickCount, 3);
      expect(kDailyPlanMaxItems, kRitualTopPickCount);
    });

    test('DailyPlanItem 按值相等；copyWith 不传保持、传 null 清空、dateKey 不可改', () {
      const a = DailyPlanItem(id: 't1', title: '交周报');
      const b = DailyPlanItem(id: 't1', title: '交周报');
      const c = DailyPlanItem(id: 't1', title: '买米');
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a == c, isFalse);
      expect(a.toMap(), <String, dynamic>{'id': 't1', 'title': '交周报'});

      const full = DailyPlanDraft(
        dateKey: _today,
        recommended: <DailyPlanItem>[a],
        selected: <DailyPlanItem>[a],
        eveningCompleted: 1,
        eveningDueToday: 2,
      );
      final kept = full.copyWith();
      expect(kept.selected, <DailyPlanItem>[a]);
      expect(kept.eveningCompleted, 1);
      expect(kept.eveningDueToday, 2);
      final cleared = full.copyWith(
        selected: null,
        eveningCompleted: null,
        eveningDueToday: null,
      );
      expect(cleared.dateKey, _today, reason: 'dateKey 一经构建不可改');
      expect(cleared.recommended, <DailyPlanItem>[a]);
      expect(cleared.selected, isNull);
      expect(cleared.eveningCompleted, isNull);
      expect(cleared.eveningDueToday, isNull);
      expect(full.selected, <DailyPlanItem>[a], reason: '原对象不被改动');
    });

    test('dismissed：缺省 = 空列表；copyWith 可写；非法形状整份拒绝', () {
      final decoded = DailyPlanDraft.decode(<String, dynamic>{
        'dateKey': _today,
        'recommended': <Object>[],
      });
      expect(decoded?.dismissed, isEmpty, reason: '可选字段缺省按空列表读');

      const draft = DailyPlanDraft(
        dateKey: _today,
        recommended: <DailyPlanItem>[],
      );
      final marked = draft.copyWith(dismissed: <String>['a', 'b']);
      expect(marked.dismissed, <String>['a', 'b']);
      expect(draft.dismissed, isEmpty, reason: '原对象不被改动');

      for (final bad in <Object>[
        'a',
        <Object>['a', 1],
        <Object>['a', 'a'],
        <Object>[''],
      ]) {
        expect(
          DailyPlanDraft.decode(<String, dynamic>{
            'dateKey': _today,
            'recommended': <Object>[],
            'dismissed': bad,
          }),
          isNull,
          reason: '非法 dismissed（$bad）→ 整份不合法，不静默丢字段',
        );
      }
    });
  });
}
