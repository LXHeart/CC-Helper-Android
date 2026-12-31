// ============================================================================
// test/widgets/widget_projection_test.dart —— 桌面小组件投影单测（批 9 S6 验证门）
// ----------------------------------------------------------------------------
// 依据：工程设计 §7 S6 验证门「投影 schema 单测（六域同源、空/读错/陈旧、
//       computedAt 真实性、密钥/正文排除断言）」+「清空/恢复后投影失效或重算」
//       + WDG-AC-02/04~07/09/10 组件层断言（模拟器走查在验证门另行覆盖）。
//
// 【分层】
//   A. 纯函数层（computeWidgetProjection 表驱动）：computedAt 真实性、三态、
//      密钥/正文排除（结构白名单 + 哨兵）、排序候选口径、ledger/weight 边界。
//   B. 引擎/读取器集成层（真实 StorageService + FakeRawStore）：六域同源
//      （与仓储 scope / 简报同一调用面）、写后钩子（changeSignal）、
//      清空全部联动（clearAll → 重算为空态）、模块级读失败隔离、
//      密钥文件哨兵（投影链路永不读密钥）。
//
// 【同源断言口径】期望值**独立按同一规则现算**（todo 按 `_inScope` 三 scope、
//   ledger 整数分累加、weight 整数克差值、habit `habitStreak` 同函数），
//   与投影输出比对——widget 不允许出现第二套数字。
// ============================================================================

import 'dart:convert';
import 'dart:io' show ProcessInfo;

import 'package:cc_helper_app/agent/weekly_summary_collector.dart';
import 'package:cc_helper_app/storage/change_signal.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show getDB;

import 'package:cc_helper_app/agent/domain_models.dart'
    show
        ExpiryRecord,
        LedgerDirection,
        LedgerRecord,
        RecordSource,
        TodoRecord,
        WeightEntry;
import 'package:cc_helper_app/agent/persisted_data.dart'
    show StorageSession, buildPersistedToolServices;
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/core_logic/habit/habit.dart' show habitStreak;
import 'package:cc_helper_app/storage/envelope.dart'
    show CheckIn, Habit, Note, StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart'
    show StorageKeys2, StorageService, TodoStore;
import 'package:cc_helper_app/widgets/widget_projection.dart';
import 'package:cc_helper_app/widgets/widget_projection_compute.dart';
import 'package:cc_helper_app/widgets/widget_projection_engine.dart';
import 'package:cc_helper_app/widgets/widget_projection_reader.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

// ============================================================================
// 种子数据
// ============================================================================

/// 设备本地今天（真实时钟——待办 scope 与习惯「今日」都按真实今天判定）。
String _todayIso() {
  final now = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${now.year}-${two(now.month)}-${two(now.day)}';
}

String _dayShift(int days) {
  final d = DateTime.now().add(Duration(days: days));
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

String _monthKeyOf(DateTime now) {
  final month = now.month.toString().padLeft(2, '0');
  return '${now.year}-$month';
}

// ---- 主信封（C-1 字段） ----

Map<String, dynamic> _mainEnvelope({
  List<Object?> items = const <Object?>[],
  List<Object?> ledger = const <Object?>[],
  Object? weightsOverride,
}) => <String, dynamic>{
  'schemaVersion': 5,
  'threshold': 7,
  'notify': true,
  'dnd': false,
  'analytics': true,
  'categories': <dynamic>[],
  'items': items,
  'weights': weightsOverride ?? <dynamic>[],
  'ledgerEntries': ledger,
  'weightSettings': <String, dynamic>{'unit': 'kg'},
  'deviceId': 'd-test0001',
};

Map<String, dynamic> _itemDirect(String id, String name, String expiryDate) =>
    <String, dynamic>{
      'id': id,
      'name': name,
      'cat': 'c1',
      'prod': '',
      'shelfVal': '',
      'shelfUnit': 'm',
      'openDate': '',
      'openVal': '',
      'openUnit': 'm',
      'directExpiry': expiryDate,
      'note': '',
      'demo': false,
      'createdAt': 1,
    };

Map<String, dynamic> _ledgerEntry(
  String id,
  String type,
  int amountFen,
  String date,
) => <String, dynamic>{
  'id': id,
  'type': type,
  'amountFen': amountFen,
  'categoryId': 'food',
  'date': date,
  'note': '',
  'source': 'manual',
  'edited': false,
  'createdAt': 1,
};

Map<String, dynamic> _weight(String id, int grams, String date) =>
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

// ---- 待办独立键 ----

Map<String, dynamic> _todoEnvelope(List<Map<String, dynamic>> tasks) =>
    <String, dynamic>{'version': 2, 'tasks': tasks, 'updatedAt': 1};

Map<String, dynamic> _task(
  String id,
  String title, {
  String? dueISO,
  bool done = false,
  int? doneAt,
  int createdAt = 100,
}) => <String, dynamic>{
  'id': id,
  'title': title,
  'source': 'manual',
  'createdAt': createdAt,
  'dueISO': dueISO ?? '',
  'repeat': '',
  'note': '',
  'done': done,
  'doneAt': doneAt,
};

// ---- 笔记独立键 ----

Map<String, dynamic> _noteMap(
  String id, {
  String? title,
  required String body,
  required int updatedAt,
}) => <String, dynamic>{
  'id': id,
  'title': title,
  'body': body,
  'createdAt': 1,
  'updatedAt': updatedAt,
  'source': 'manual',
};

Map<String, dynamic> _notesEnvelope(List<Map<String, dynamic>> notes) =>
    <String, dynamic>{'version': 1, 'notes': notes, 'updatedAt': 1};

// ---- 习惯独立键 ----

Map<String, dynamic> _habitMap(String id, String name, String created) =>
    <String, dynamic>{'id': id, 'name': name, 'createdAtLocalDay': created};

Map<String, dynamic> _checkinMap(String habitId, String dateKey) =>
    <String, dynamic>{'habitId': habitId, 'dateKey': dateKey, 'updatedAt': 5};

Map<String, dynamic> _habitsEnvelope({
  List<Map<String, dynamic>> habits = const <Map<String, dynamic>>[],
  List<Map<String, dynamic>> checkins = const <Map<String, dynamic>>[],
}) => <String, dynamic>{
  'version': 1,
  'habits': habits,
  'checkins': checkins,
  'updatedAt': 1,
};

// ---- 纯函数层用的**类型化**模型（与仓储输出同形——同一读取面的产物） ----

TodoRecord _todo(
  String id,
  String title, {
  String? dueDate,
  int? completedAt,
  int createdAt = 100,
}) => TodoRecord(
  id: id,
  title: title,
  dueDate: dueDate,
  source: RecordSource.manual,
  createdAt: createdAt,
  completedAt: completedAt,
);

Note _note(
  String id, {
  String? title,
  required String body,
  required int updatedAt,
}) => Note(
  id: id,
  title: title,
  body: body,
  createdAt: 1,
  updatedAt: updatedAt,
  source: 'manual',
);

Habit _habit(String id, String name, String created) =>
    Habit(id: id, name: name, createdAtLocalDay: created);

CheckIn _checkin(String habitId, String dateKey) =>
    CheckIn(habitId: habitId, dateKey: dateKey, updatedAt: 5);

ExpiryRecord _expiry(String id, String name, String directExpiry) =>
    ExpiryRecord(
      id: id,
      name: name,
      categoryId: 'c1',
      categoryName: '食品',
      directExpiryDate: directExpiry.isEmpty ? null : directExpiry,
    );

LedgerRecord _ledger(
  String id,
  LedgerDirection direction,
  int fen,
  String date,
) => LedgerRecord(
  id: id,
  amountCents: fen,
  direction: direction,
  categoryId: 'food',
  categoryName: '餐饮',
  dateKey: date,
);

WeightEntry _weightEntry(String id, int grams, String date) => WeightEntry(
  id: id,
  grams: grams,
  dateKey: date,
  unit: 'kg',
  source: RecordSource.manual,
);

/// 共享一条队列的服务（与生产 bootstrap 同形；信号由 StorageService 接上）。
StorageService _newService(FakeRawStore store) {
  final queue = SerialWriteQueue();
  return StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
}

Future<StorageSession> _newLoadedSession(FakeRawStore store) async {
  final service = _newService(store);
  final session = StorageSession(service);
  await session.load();
  return session;
}

// ============================================================================
// 测试用网关（捕获提交；可注入提交失败）
// ============================================================================

class _FakeGateway implements WidgetProjectionGateway {
  final List<String> commits = <String>[];
  bool failCommit = false;
  String? launchTargetRaw;

  @override
  Future<bool> commit(String projectionJson) async {
    if (failCommit) return false;
    commits.add(projectionJson);
    return true;
  }

  @override
  Future<void> configureHeadlessHandle(int rawHandle) async {}

  @override
  Future<String?> consumeLaunchTarget() async => launchTargetRaw;

  @override
  void setLaunchHandler(void Function(WidgetLaunchTarget target)? handler) {}
}

/// 等到引擎提交了包含 [needle]（或任意）的投影（轮询；超时如实失败）。
Future<String> _waitForCommit(
  _FakeGateway gateway, {
  String? needle,
  int atLeast = 1,
  Duration timeout = const Duration(seconds: 3),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    if (gateway.commits.length >= atLeast) {
      final json = gateway.commits.last;
      if (needle == null || json.contains(needle)) return json;
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  fail('引擎没有在超时前完成提交（needle=$needle, commits=${gateway.commits.length}）');
}

class _Instances extends _FakeGateway implements WidgetInstanceGateway {
  bool present = false;
  Future<void> Function()? added;
  @override
  Future<bool> hasInstances() async => present;
  @override
  void setRefreshHandler(Future<void> Function()? handler) => added = handler;
}

void main() {
  test('CC-0155/0156 无实例不读不提交，首次添加及恢复正常刷新', () async {
    final raw = FakeRawStore();
    final session = await _newLoadedSession(raw);
    final bridge = _Instances();
    raw.readLog.clear();
    final engine = await installWidgetProjectionEngine(
      session: session,
      gateway: bridge,
      configureHeadless: false,
      installLifecycleObserver: false,
    );
    addTearDown(engine.dispose);
    await engine.refreshNow();
    expect(raw.readLog, isEmpty);
    expect(bridge.commits, isEmpty);
    bridge.present = true;
    await bridge.added!();
    expect(bridge.commits, hasLength(1));
    final changes = session.service.changeSignal;
    changes.emit(StorageChangeScope.personalMemory);
    changes.emit(StorageChangeScope.scheduledTasks);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(bridge.commits, hasLength(1));
    changes.emit(StorageChangeScope.ledger);
    await _waitForCommit(bridge, atLeast: 2);
    changes.emitRestore([StorageKeys.todo]);
    await _waitForCommit(bridge, atLeast: 3);
    expect(bridge.commits, hasLength(3));
  });

  test('CC-0026 5000 条待办按投影日一次读取', () async {
    final raw = FakeRawStore();
    raw.seed(
      StorageKeys.todo,
      jsonEncode(
        _todoEnvelope([
          for (var i = 0; i < 5000; i++)
            _task(
              't$i',
              '任务$i',
              dueISO: i.isEven ? '2027-01-01' : '2026-12-31',
            ),
        ]),
      ),
    );
    final session = await _newLoadedSession(raw);
    raw.readLog.clear();
    final timer = Stopwatch()..start();
    final p = await WidgetProjectionReader(session: session)
        .readObject(now: DateTime(2027));
    debugPrint('CC-0026 5000 rows ${timer.elapsedMilliseconds}ms');
    expect(raw.readLog.where((k) => k == StorageKeys.todo), hasLength(1));
    expect(p.todo.openTotal, 5000);
    expect(p.todo.today, 2500);
    expect(p.todo.overdue, 2500);
    expect(p.todo.rows.first.dueDate, '2026-12-31');
  });

  test('CC-0073/0078/0213 单月排序、账本空态、跨月周统计', () async {
    final session = await _newLoadedSession(FakeRawStore());
    final services = buildPersistedToolServices(session: session);
    final reader = WidgetProjectionReader(session: session);
    Future<WidgetProjection> read() => reader.readObject(now: DateTime(2027));
    final db = getDB()!;
    db['ledgerEntries'] = [];
    expect((await read()).ledger.status, 'empty');
    final rows = [
      for (var i = 0; i < 49997; i++)
        _ledgerEntry('h$i', 'expense', 7, '2026-12-30'),
    ];
    db['ledgerEntries'] = rows;
    expect((await read()).ledger.status, 'ok');
    rows.addAll([
      _ledgerEntry('a', 'expense', 11, '2027-01-01'),
      _ledgerEntry('z', 'income', 12, '2027-01-01'),
      _ledgerEntry('d', 'expense', 13, '2027-01-02'),
    ]);
    final rss = ProcessInfo.currentRss;
    final timer = Stopwatch()..start();
    final selected = await services.ledger.list(monthKey: '2027-01');
    debugPrint(
      'CC-0073 50000 rows ${timer.elapsedMicroseconds}us rssDelta=${ProcessInfo.currentRss - rss}',
    );
    expect(selected.map((e) => e.id), ['d', 'a', 'z']);
    expect((await read()).ledger.expenseFen, 24);
    rows.removeRange(0, 40000);
    final stats = await WeeklySummaryCollector().collect(
      services: services,
      weekStart: '2026-12-28',
    );
    expect(stats.ledgerCount, 10000);
    expect(stats.incomeFen, 12);
    expect(stats.expenseFen, 9997 * 7 + 24);
  });
  setUp(() {
    setDB(null);
  });

  // ==========================================================================
  // A. 纯函数层（computeWidgetProjection 表驱动）
  // ==========================================================================
  group('A1 computedAt 真实性（计算时刻，绝不伪造）', () {
    test('computedAt = 注入的 now（含偏移 ISO）；dateKey/monthKey 同源推导', () {
      final now = DateTime.parse('2026-11-27 10:30:00.123');
      final json = computeWidgetProjection(
        source: _emptySnapshot(),
        now: now,
        zone: 'Asia/Shanghai',
        theme: _theme(),
        revision: 7,
      );
      expect(json.computedAtMillis, now.millisecondsSinceEpoch);
      expect(json.computedAt, contains('2026-11-27T10:30:00.123'));
      expect(json.computedAt, contains('+08:00'));
      expect(json.dateKey, '2026-11-27');
      expect(json.monthKey, '2026-11');
      expect(json.zone, 'Asia/Shanghai');
      expect(json.revision, 7);
    });

    test('computedAt 随注入时钟变化（陈旧快照不会自己变新鲜）', () {
      final t1 = computeWidgetProjection(
        source: _emptySnapshot(),
        now: DateTime.parse('2026-11-27 10:00:00'),
        zone: '',
        theme: _theme(),
      );
      final t2 = computeWidgetProjection(
        source: _emptySnapshot(),
        now: DateTime.parse('2026-11-27 11:00:00'),
        zone: '',
        theme: _theme(),
      );
      expect(t2.computedAtMillis - t1.computedAtMillis, 3600 * 1000);
    });
  });

  group('A2 三态（空 / 读错 / ok；读失败不伪装空库 WDG-AC-09）', () {
    test('全空 → 六域 errors 全 empty，无 0 值假数据', () {
      final p = _compute(_emptySnapshot(), '2026-11-27 10:00:00');
      expect(p.errors, <String, String>{
        'todo': 'empty',
        'items': 'empty',
        'notes': 'empty',
        'habits': 'empty',
        'ledger': 'empty',
        'weight': 'empty',
      });
      // 空域不得用 0 伪造体重/金额：weight 无显示值、ledger 走 empty 态。
      expect(p.weight.latestDisplay, '');
      expect(p.weight.hasDelta, isFalse);
      expect(p.todo.rows, isEmpty);
      expect(p.notes.rows, isEmpty);
      expect(p.items.rows, isEmpty);
      expect(p.habits.rows, isEmpty);
    });

    test('读错 → readError（不是 empty，不是 0）', () {
      final failed = _failedSnapshot();
      final p = _compute(failed, '2026-11-27 10:00:00');
      expect(p.errors.values.toSet(), <String>{
        WidgetDomainStatus.readError,
      }, reason: '六域全部 readError（各 Store 五态收敛语义同源）');
    });

    test('模块级隔离：weights 坏不牵连 items/ledger', () {
      final base = _emptySnapshot();
      final p = _compute(
        WidgetSourceSnapshot(
          todoState: 'empty',
          todoOpen: base.todoOpen,
          todoOverdue: base.todoOverdue,
          todoToday: base.todoToday,
          items: base.items,
          notesState: 'empty',
          notes: base.notes,
          habitsState: 'empty',
          habits: base.habits,
          checkins: base.checkins,
          ledgerMonth: base.ledgerMonth,
          hasAnyLedgerEntry: true,
          weights: base.weights,
          weightUnit: 'kg',
          weightReadFailed: true,
          monthKey: '2026-11',
        ),
        '2026-11-27 10:00:00',
      );
      expect(p.errors['weight'], WidgetDomainStatus.readError);
      expect(p.errors['items'], WidgetDomainStatus.empty);
      expect(p.errors['ledger'], WidgetDomainStatus.ok);
    });

    test('ledger：账本全空(empty) 与 本月无支出(ok+0) 分开表达（§6.4）', () {
      final base = _emptySnapshot();
      final noExpenseThisMonth = _compute(
        _withLedger(base, hasAny: true),
        '2026-11-27 10:00:00',
      );
      expect(noExpenseThisMonth.ledger.status, WidgetDomainStatus.ok);
      expect(noExpenseThisMonth.ledger.expenseFen, 0);

      final ledgerAllEmpty = _compute(base, '2026-11-27 10:00:00');
      expect(ledgerAllEmpty.ledger.status, WidgetDomainStatus.empty);
    });

    test('weight：只 1 条不造变化；2 条先整数克相减再换算（WDG-AC-07）', () {
      final one = _compute(
        _withWeights(_emptySnapshot(), [
          _weightEntry('w1', 67500, _todayIso()),
        ]),
        '2026-11-27 10:00:00',
      );
      expect(one.weight.status, WidgetDomainStatus.ok);
      expect(one.weight.latestDisplay, '67.5');
      expect(one.weight.hasDelta, isFalse, reason: '只有 1 条 → 不显示变化');
      expect(one.weight.deltaDisplay, isNull);

      final two = _compute(
        _withWeights(_emptySnapshot(), [
          _weightEntry('w1', 68000, _todayIso()),
          _weightEntry('w2', 67500, _dayShift(-1)),
        ]),
        '2026-11-27 10:00:00',
      );
      expect(two.weight.hasDelta, isTrue);
      expect(two.weight.deltaDisplay, '+0.5');

      final down = _compute(
        _withWeights(_emptySnapshot(), [
          _weightEntry('w1', 67000, _todayIso()),
          _weightEntry('w2', 67500, _dayShift(-1)),
        ]),
        '2026-11-27 10:00:00',
      );
      expect(down.weight.deltaDisplay, '-0.5');
    });
  });

  group('A3 密钥 / 正文排除（结构白名单 + 哨兵；§5.2 排除项）', () {
    test('schema 字段白名单：顶层键固定，无任何可装密钥/正文的槽位', () {
      final p = _compute(_fullSnapshot(), '2026-11-27 10:00:00');
      final encoded = jsonDecode(p.encode()) as Map<String, dynamic>;
      expect(encoded.keys.toSet(), <String>{
        'schemaVersion',
        'revision',
        'computedAt',
        'computedAtMillis',
        'dateKey',
        'monthKey',
        'zone',
        'theme',
        'todo',
        'items',
        'notes',
        'habits',
        'ledger',
        'weight',
        'dashboard',
        'errors',
      }, reason: '顶层键集合 = schema 白名单（schemaVersion 独立于业务信封）');
      // 行级白名单：笔记行只有 id/title/updatedAt —— **没有 body**。
      final noteRow =
          (encoded['notes'] as Map<String, dynamic>)['rows'][0]
              as Map<String, dynamic>;
      expect(noteRow.keys.toSet(), <String>{'id', 'title', 'updatedAt'});
      // 全树无 body / 密钥类字段名（结构性保证，不靠文本扫描）。
      void assertNoSecretKey(Object? node, String path) {
        if (node is Map) {
          for (final key in node.keys) {
            expect(
              <String>{
                'body',
                'apiKey',
                'key',
                'secret',
                'context',
                'messages',
              }.contains(key.toString()),
              isFalse,
              reason: '$path 出现排除字段名：$key',
            );
            assertNoSecretKey(node[key], '$path.$key');
          }
        } else if (node is List) {
          for (var i = 0; i < node.length; i++) {
            assertNoSecretKey(node[i], '$path[$i]');
          }
        }
      }

      assertNoSecretKey(encoded, 'root');
    });

    test('笔记正文哨兵：首行派生标题进投影，首行之外的正文永不出现', () {
      final p = _compute(
        _withNotes(_emptySnapshot(), [
          _note(
            'n1',
            title: null,
            body: '第一行是派生标题\nSECRET_BODY_SENTINEL_LINE2\n第三行',
            updatedAt: 10,
          ),
        ]),
        '2026-11-27 10:00:00',
      );
      final encoded = p.encode();
      expect(p.notes.rows.first.title, '第一行是派生标题');
      expect(
        encoded.contains('SECRET_BODY_SENTINEL_LINE2'),
        isFalse,
        reason: '正文（首行之外）绝不进投影',
      );
      expect(encoded.contains('第三行'), isFalse);
    });

    test('显式标题优先；超长标题截断（40 码点 + 省略号）', () {
      final longBody = '宝剑锋从磨砺出，梅花香自苦寒来。' * 4;
      final p = _compute(
        _withNotes(_emptySnapshot(), [
          _note('n1', title: null, body: longBody, updatedAt: 10),
        ]),
        '2026-11-27 10:00:00',
      );
      expect(p.notes.rows.first.title.length, 41); // 40 + '…'
      expect(p.notes.rows.first.title.endsWith('…'), isTrue);
    });
  });

  group('A4 排序候选口径（design-spec §6.5）', () {
    test('todo：逾期在前、到期日升序、稳定 id 打平', () {
      final p = _compute(
        _withTodos(_emptySnapshot(), [
          _todo('t-b', 'later', dueDate: '2026-11-30'),
          _todo('t-a', 'later', dueDate: '2026-11-30'),
          _todo('t-c', 'overdue2', dueDate: '2026-11-25'),
          _todo('t-d', 'overdue1', dueDate: '2026-11-26'),
          _todo('t-e', 'today', dueDate: '2026-11-27'),
        ]),
        '2026-11-27 10:00:00',
      );
      expect(p.todo.rows.map((row) => row.id).toList(), <String>[
        't-c',
        't-d',
        't-e',
        't-a',
        't-b',
      ]);
      expect(p.todo.rows.first.overdue, isTrue);
    });

    test('notes：updatedAt 倒序、id 打平（WDG-AC-04）', () {
      final p = _compute(
        _withNotes(_emptySnapshot(), [
          _note('n1', title: '旧', body: 'b1', updatedAt: 1),
          _note('n2', title: '新', body: 'b2', updatedAt: 30),
          _note('n3', title: '中', body: 'b3', updatedAt: 10),
          _note('n0', title: '同刻', body: 'b0', updatedAt: 30),
        ]),
        '2026-11-27 10:00:00',
      );
      expect(p.notes.rows.map((row) => row.id).toList(), <String>[
        'n0',
        'n2',
        'n3',
        'n1',
      ], reason: '同刻按 id 升序打平 → n0 在 n2 前');
    });

    test('habits：未打在前、创建顺序（输入序）稳定打平', () {
      // ⚠️ **批 10 S10-7 · S04-4 处修：测试自相矛盾（不是实现缺陷）**。
      //   投影的「今天」= 注入的 now（`computeWidgetProjection` 里
      //   `todayIso(now)` 取 `2026-11-27`），而打卡记录原用 `_todayIso()`
      //   （= **真实**设备今天，例如 2026-11-28）→ 两者不等 → h1 的
      //   `doneToday` 恒为 false → 三行都「未打」→ 按输入序得
      //   `['h1','h2','h3']`，与断言的 `['h2','h3','h1']` 打架。
      //   实现侧 `_decorateSort`（未打在前 + 输入序打平）本身是对的 ——
      //   §6.5 口径「候选未打在前、创建顺序/id 稳定打平」。**故改测试**。
      const pinnedDay = '2026-11-27';
      final p = _compute(
        _withHabits(
          _emptySnapshot(),
          [
            _habit('h1', '已打', '2026-11-01'),
            _habit('h2', '未打', '2026-11-02'),
            _habit('h3', '也未打', '2026-11-03'),
          ],
          // 打卡日必须是**投影的今天**（同一注入时钟），不是真实今天。
          [_checkin('h1', pinnedDay)],
        ),
        '$pinnedDay 10:00:00',
      );
      expect(p.habits.rows.map((row) => row.id).toList(), <String>[
        'h2',
        'h3',
        'h1',
      ]);
      expect(p.habits.rows[0].doneToday, isFalse);
      expect(p.habits.rows[2].doneToday, isTrue);
    });

    test('items：已过期在前、到期日升序（WDG-AC-03 候选）；行数上限 5', () {
      final p = _compute(
        _withItems(_emptySnapshot(), [
          _expiry('i1', '还剩3天', _dayShift(3)),
          _expiry('i2', '已过期1天', _dayShift(-1)),
          _expiry('i3', '今天到期', _todayIso()),
          _expiry('i4', '已过期2天', _dayShift(-2)),
          _expiry('i5', '还剩1天', _dayShift(1)),
          _expiry('i6', '第6条', _dayShift(9)),
          _expiry('i7', '日期无效', ''),
        ]),
        _todayIso(),
      );
      expect(p.items.total, 6, reason: '日期无效的物品不进行也不进数');
      expect(p.items.rows.map((row) => row.id).toList(), <String>[
        'i4',
        'i2',
        'i3',
        'i5',
        'i1',
      ], reason: '已过期在前（更早过期更前）、到期日升序、截 5 行');
      expect(p.items.rows.first.days, -2);
    });

    test('列表域截 5 行 + total 支撑尾注「另有 N 条」', () {
      final tasks = List<TodoRecord>.generate(
        8,
        (i) => _todo('t-$i', '任务$i', dueDate: _dayShift(i + 1)),
      );
      final p = _compute(
        _withTodos(_emptySnapshot(), tasks),
        '2026-11-27 10:00:00',
      );
      expect(p.todo.rows.length, kWidgetProjectionMaxRows);
      expect(p.todo.openTotal, 8);
    });
  });

  group('A5 记账同源（整数分累加；不混收入 F-05）', () {
    test('本月支出 = out 累加；收入与跨月不计', () {
      final p = _compute(
        _withLedger(
          _emptySnapshot(),
          hasAny: true,
          // ⚠️ 纯函数消费**月内已过滤列表**（monthKey 过滤在引擎/仓储层，
          //   同源口径见 B1 的整链路断言；跨月条目不会进这份列表）。
          month: [
            _ledger('l1', LedgerDirection.out, 12345, '2026-11-01'),
            _ledger('l2', LedgerDirection.out, 6789, '2026-11-27'),
            _ledger('l3', LedgerDirection.income, 999999, '2026-11-02'),
          ],
        ),
        '2026-11-27 10:00:00',
      );
      expect(p.ledger.status, WidgetDomainStatus.ok);
      expect(p.ledger.expenseFen, 12345 + 6789, reason: '收入不计入');
      expect(p.ledger.monthKey, '2026-11');
    });
  });

  // ==========================================================================
  // B. 引擎 / 读取器集成层（真实 StorageService + FakeRawStore）
  // ==========================================================================
  group('B1 六域同源（WDG-AC-02/04~07：与数据中心/简报同一读取面）', () {
    test('投影数字 = 仓储 scope/整分累加/streak 的独立同规则现算', () async {
      final today = _todayIso();
      final store = FakeRawStore();
      store.seed(
        StorageKeys2.main,
        jsonEncode(
          _mainEnvelope(
            items: [
              _itemDirect('i1', '牛奶', _dayShift(-3)),
              _itemDirect('i2', '酸奶', _dayShift(2)),
            ],
            ledger: [
              _ledgerEntry(
                'l1',
                'expense',
                5000,
                '${today.substring(0, 7)}-05',
              ),
              _ledgerEntry('l2', 'expense', 250, today),
              _ledgerEntry('l3', 'income', 10000, today),
            ],
            weightsOverride: <dynamic>[
              _weight('w1', 66000, today),
              _weight('w2', 65500, _dayShift(-1)),
            ],
          ),
        ),
      );
      store.seed(
        StorageKeys.todo,
        jsonEncode(
          _todoEnvelope([
            _task('t1', '逾期任务', dueISO: _dayShift(-1)),
            _task('t2', '今日任务一', dueISO: today),
            _task('t3', '今日任务二', dueISO: today),
            _task('t4', '以后任务', dueISO: _dayShift(4)),
            _task('t5', '已完成', dueISO: today, done: true, doneAt: 999),
          ]),
        ),
      );
      store.seed(
        StorageKeys.notes,
        jsonEncode(
          _notesEnvelope([
            _noteMap('n1', title: '购物清单', body: '第一行正文', updatedAt: 1),
            _noteMap('n2', title: null, body: '派生标题行\n正文第二行', updatedAt: 2),
          ]),
        ),
      );
      store.seed(
        StorageKeys.habits,
        jsonEncode(
          _habitsEnvelope(
            habits: [
              _habitMap('h1', '跑步', '2026-11-01'),
              _habitMap('h2', '阅读', '2026-11-01'),
            ],
            checkins: [
              _checkinMap('h1', today),
              _checkinMap('h1', _dayShift(-1)),
            ],
          ),
        ),
      );

      final session = await _newLoadedSession(store);
      final reader = WidgetProjectionReader(session: session);
      final projection = WidgetProjection.tryDecode(
        await reader.readJson(now: DateTime.now()),
      );
      expect(projection, isNotNull);
      final p = projection!;

      // ── 期望值按**同一规则独立现算**（同一仓储面，不是从投影拷贝）──
      final services = buildPersistedToolServices(session: session);
      final openTasks = await services.todo.list(scope: 'open');
      final overdueTasks = await services.todo.list(scope: 'overdue');
      final todayTasks = await services.todo.list(scope: 'today');
      final ledgerAll = await services.ledger.list();
      final monthKey = _monthKeyOf(DateTime.now());
      final expectedMonthExpense = ledgerAll
          .where((e) => e.dateKey.startsWith(monthKey))
          .where((e) => e.direction == LedgerDirection.out)
          .fold<int>(0, (sum, e) => sum + e.amountCents);

      expect(p.todo.overdue, overdueTasks.length, reason: 'WDG-AC-02 逾期同源');
      expect(p.todo.overdue, 1);
      expect(p.todo.today, todayTasks.length, reason: 'WDG-AC-02 今日同源');
      expect(p.todo.today, 2);
      expect(p.todo.openTotal, openTasks.length);
      expect(p.todo.openTotal, 4);
      expect(
        p.todo.rows.map((r) => r.title),
        containsAll(<String>['逾期任务', '今日任务一']),
      );

      // items：剩余天数按数据中心同一规则层（expiryRules 直填组 = 日期差）。
      final expectedDaysI1 = DateTime.parse(_dayShift(-3))
          .difference(DateTime.parse(today))
          .inDays;
      expect(p.items.rows.first.id, 'i1', reason: '已过期在前');
      expect(p.items.rows.first.days, expectedDaysI1);
      expect(p.errors['items'], WidgetDomainStatus.ok);

      // ledger：整数分累加（income 不混入），与独立现算互证（WDG-AC-06）。
      expect(p.ledger.expenseFen, expectedMonthExpense);
      expect(p.ledger.expenseFen, 5000 + 250);
      expect(p.errors['ledger'], WidgetDomainStatus.ok);

      // weight：整数克差 → 显示换算（WDG-AC-07）。
      expect(p.weight.latestDisplay, '66.0');
      expect(p.weight.deltaDisplay, '+0.5');
      expect(p.weight.latestDateKey, today);

      // notes：最近更新倒序 + 派生标题；正文不出现（WDG-AC-04）。
      expect(p.notes.rows.map((r) => r.id).toList(), <String>[
        'n2',
        'n1',
      ], reason: 'WDG-AC-04 按更新时间倒序');
      expect(p.notes.rows[0].title, '派生标题行');
      expect(jsonEncode(p.toMap()).contains('正文第二行'), isFalse);

      // habits：今日布尔 + 连续数（habitStreak 同函数独立现算，WDG-AC-05）。
      final habitsResult = await session.service.habitsStore.loadState();
      final expectedStreakH1 = habitStreak(habitsResult.habits.first.toMap(), [
        for (final c in habitsResult.checkins) c.toMap(),
      ], today);
      final h1 = p.habits.rows.firstWhere((r) => r.id == 'h1');
      final h2 = p.habits.rows.firstWhere((r) => r.id == 'h2');
      expect(h1.doneToday, isTrue);
      expect(h1.streak, expectedStreakH1);
      expect(h1.streak, 2);
      expect(h2.doneToday, isFalse, reason: 'WDG-AC-05 今日状态同源');
      expect(h2.streak, 0);
    });
  });

  group('B2 写后钩子（changeSignal → 重算提交；只请求刷新不阻塞写路径）', () {
    test('写入一条待办 → 引擎自动提交含新标题的投影（WDG-AC-10 请求面）', () async {
      final store = FakeRawStore();
      final session = await _newLoadedSession(store);
      final gateway = _FakeGateway();
      final handle = await installWidgetProjectionEngine(
        session: session,
        gateway: gateway,
        installLifecycleObserver: false,
        configureHeadless: false,
      );
      final before = gateway.commits.length;
      expect(before, greaterThanOrEqualTo(1), reason: '启动即算（§5.3 额外刷新点）');

      // 业务写入（唯一落库入口；信号由 storage 层在写成功后同步发）。
      final result = await session.service.todoStore.mutate(
        (tasks) => <Map<String, dynamic>>[
          ...tasks,
          _task('t-new', '写后钩子新任务', dueISO: _todayIso()),
        ],
      );
      expect(result['ok'], true, reason: '业务写入本身必须成功（投影不阻塞写）');

      final json = await _waitForCommit(gateway, needle: '写后钩子新任务');
      expect(json, isNotEmpty);
      handle.dispose();
    });

    test('提交失败 → 不谎报已刷新；下次写入继续尝试', () async {
      final store = FakeRawStore();
      final session = await _newLoadedSession(store);
      final gateway = _FakeGateway()..failCommit = true;
      final handle = await installWidgetProjectionEngine(
        session: session,
        gateway: gateway,
        installLifecycleObserver: false,
        configureHeadless: false,
      );
      expect(handle.lastCommitAccepted, isFalse);
      expect(handle.lastCommittedJson, isNull);

      gateway.failCommit = false;
      final result = await session.service.todoStore.mutate(
        (tasks) => [...tasks, _task('t2', '恢复后写入', dueISO: _todayIso())],
      );
      expect(result['ok'], true);
      final json = await _waitForCommit(gateway, needle: '恢复后写入');
      expect(json, isNotEmpty);
      handle.dispose();
    });
  });

  group('B3 清空全部联动（clearAll → 全域信号 → 投影重算为空态）', () {
    test('clearAll 后投影不含旧内容，errors 全 empty（重算路线）', () async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys.todo,
        jsonEncode(_todoEnvelope([_task('t1', '清空前的任务', dueISO: _todayIso())])),
      );
      final session = await _newLoadedSession(store);
      final gateway = _FakeGateway();
      final handle = await installWidgetProjectionEngine(
        session: session,
        gateway: gateway,
        installLifecycleObserver: false,
        configureHeadless: false,
      );
      final staleJson = await _waitForCommit(gateway, needle: '清空前的任务');
      expect(staleJson, isNotNull);
      final beforeCount = gateway.commits.length;

      final clearResult = await session.service.clearAll();
      expect(clearResult.ok, isTrue, reason: '清空成功才发全域信号');
      final json = await _waitForCommit(
        gateway,
        needle: null,
        atLeast: beforeCount + 1,
      );
      expect(json.contains('清空前的任务'), isFalse, reason: '旧内容不再出现');
      final p = WidgetProjection.tryDecode(json)!;
      expect(p.errors['todo'], WidgetDomainStatus.empty);
      expect(p.errors['items'], WidgetDomainStatus.empty);
      handle.dispose();
    });
  });

  group('B4 读失败面（损坏 / 模块级错误 → readError；不伪装空库）', () {
    test('notes 键损坏 → notes readError，其余域不受牵连', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys.notes, '{ 不是 JSON');
      final session = await _newLoadedSession(store);
      final reader = WidgetProjectionReader(session: session);
      final p = WidgetProjection.tryDecode(
        await reader.readJson(now: DateTime.now()),
      )!;
      expect(p.errors['notes'], WidgetDomainStatus.readError);
      expect(p.errors['todo'], WidgetDomainStatus.empty);
      expect(p.errors['items'], WidgetDomainStatus.empty);
    });

    test('todo 键损坏 → todo readError（TodoStore 五态同源收敛）', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys.todo, '不是合法待办');
      final session = await _newLoadedSession(store);
      final reader = WidgetProjectionReader(session: session);
      final p = WidgetProjection.tryDecode(
        await reader.readJson(now: DateTime.now()),
      )!;
      expect(p.errors['todo'], WidgetDomainStatus.readError);
      expect(p.todo.overdue, 0, reason: '读失败不给 0 计数假象（渲染由 errors 裁决）');
    });

    test('主信封 weights 非列表（模块级错误）→ 只 weight readError', () async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys2.main,
        jsonEncode(_mainEnvelope(weightsOverride: '不是列表')),
      );
      final session = await _newLoadedSession(store);
      expect(session.service.moduleErrors['weights'], isNotEmpty);
      final reader = WidgetProjectionReader(session: session);
      final p = WidgetProjection.tryDecode(
        await reader.readJson(now: DateTime.now()),
      )!;
      expect(p.errors['weight'], WidgetDomainStatus.readError);
      expect(p.errors['items'], WidgetDomainStatus.empty);
      expect(p.errors['ledger'], WidgetDomainStatus.empty);
    });

    test('主信封整体损坏 → 主信封三域 readError，独立键三域不受牵连', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys2.main, '{ 完全坏掉');
      store.seed(
        StorageKeys.todo,
        jsonEncode(_todoEnvelope([_task('t1', '独立键待办', dueISO: _todayIso())])),
      );
      final session = await _newLoadedSession(store);
      final reader = WidgetProjectionReader(session: session);
      final p = WidgetProjection.tryDecode(
        await reader.readJson(now: DateTime.now()),
      )!;
      expect(p.errors['items'], WidgetDomainStatus.readError);
      expect(p.errors['ledger'], WidgetDomainStatus.readError);
      expect(p.errors['weight'], WidgetDomainStatus.readError);
      expect(p.errors['todo'], WidgetDomainStatus.ok);
      expect(p.todo.rows.first.title, '独立键待办');
    });
  });

  group('B5 密钥文件哨兵（投影链路永不读密钥；AF-3 呼应）', () {
    test('盘上存着密钥明文 → 投影 JSON 不含哨兵串', () async {
      final store = FakeRawStore();
      store.seed(StorageKeys.aiKey, 'SECRET_AI_KEY_SENTINEL_ZZ9');
      store.seed(
        StorageKeys.todo,
        jsonEncode(_todoEnvelope([_task('t1', '普通任务', dueISO: _todayIso())])),
      );
      final session = await _newLoadedSession(store);
      final reader = WidgetProjectionReader(session: session);
      final json = await reader.readJson(now: DateTime.now());
      expect(
        json.contains('SECRET_AI_KEY_SENTINEL_ZZ9'),
        isFalse,
        reason: '密钥不进投影（§5.2：投影是 launcher 进程可读的最小摘要）',
      );
    });
  });

  group('B6 深链目标解析（WDG-AC-08 点击契约的解析面）', () {
    test('模块键与「模块:行id」两种形态都能解析到数据中心模块', () {
      expect(WidgetLaunchTarget.tryParse('todo')?.module?.name, 'todo');
      expect(WidgetLaunchTarget.tryParse('todo:t9')?.rowId, 't9');
      expect(WidgetLaunchTarget.tryParse('items')?.module?.name, 'expiry');
      expect(WidgetLaunchTarget.tryParse('notes')?.module?.name, 'notes');
      expect(WidgetLaunchTarget.tryParse('habits')?.module?.name, 'habits');
      expect(WidgetLaunchTarget.tryParse('ledger')?.module?.name, 'ledger');
      expect(WidgetLaunchTarget.tryParse('weight')?.module?.name, 'weight');
      expect(WidgetLaunchTarget.tryParse(''), isNull);
      expect(WidgetLaunchTarget.tryParse('unknown')?.module, isNull);
    });
  });

  // =========================================================================
  // B7 月份键同源与边界（批 11 S11-6 · AD-038① 复现尝试：受控时钟）
  // -------------------------------------------------------------------------
  // 【目击疑点】2026-11-28 真机桌面「本月支出」卡显示「¥126.15 / 2025-11」，
  //   而页脚「更新于 2026/11/28 18:20」正确（仅目击一次，截图未留档）。
  // 【审查结论】Dart 侧月份推导只有一处（reader `_monthKeyOf`）：
  //   `'${now.year}-${pad2(now.month)}'`，取**设备本地** DateTime 字段，
  //   无 UTC/本地混用、无 off-by-one；标签（原生按 `ledger.monthKey` 原文
  //   渲染）与金额（同一 monthKey `startsWith` 过滤后整数分累加）**同一
  //   字符串同源**——「数值是 11 月的、标签是 12 月的」这类错位在结构上
  //   不可能（除非整键一起错，则页脚也会同错）。
  // 【本组断言】用受控时钟把事发时刻与全部月/年边界钉死：任一处推导回归
  //   （跨年回退、月份补零丢失、窗口与标签脱钩）都会在此红。
  // =========================================================================
  group('B7 月份键同源与边界（S11-6 · AD-038①）', () {
    /// 种一份记账库 → 按注入时钟跑**完整 reader 链路**（monthKey 推导点）。
    Future<(String, String, int)> readLedgerAt(
      DateTime now,
      List<Map<String, dynamic>> entries,
    ) async {
      final store = FakeRawStore();
      store.seed(StorageKeys2.main, jsonEncode(_mainEnvelope(ledger: entries)));
      final session = await _newLoadedSession(store);
      final p = WidgetProjection.tryDecode(
        await WidgetProjectionReader(session: session).readJson(now: now),
      )!;
      return (p.ledger.monthKey, p.monthKey, p.ledger.expenseFen);
    }

    test('事发时钟 2026-11-28 18:20 → monthKey=2026-11；标签与金额同窗同源', () async {
      final (label, rootMonthKey, expenseFen) = await readLedgerAt(
        DateTime(2026, 11, 28, 18, 20), // 目击时刻的页脚时刻。
        [
          _ledgerEntry('l1', 'expense', 5000, '2026-11-03'),
          _ledgerEntry('l2', 'expense', 7615, '2026-11-27'),
          _ledgerEntry('l3', 'expense', 10000, '2025-11-30'), // 去年同月：不混入。
          _ledgerEntry('l4', 'expense', 777, '2026-12-01'), // 下月：不混入。
          _ledgerEntry('l5', 'income', 999999, '2026-11-10'), // 收入：不混入 F-05。
        ],
      );
      expect(label, '2026-11', reason: '事发时刻的月键必须是 2026-11（复现失败=代码正确）');
      expect(rootMonthKey, '2026-11');
      expect(rootMonthKey, label, reason: 'AD-038① 错位排除：根键/标签同一字符串');
      expect(expenseFen, 5000 + 7615, reason: '窗口=本月 out（去年/下月/收入不混）');
    });

    test('跨年边界：2026-12-31 深夜 → 2027-01-01 零点，键与窗口同步跨年', () async {
      final entries = [
        _ledgerEntry('a', 'expense', 1200, '2026-12-31'),
        _ledgerEntry('b', 'expense', 3400, '2027-01-01'),
      ];
      final (lastLabel, _, lastFen) = await readLedgerAt(
        DateTime(2026, 12, 31, 23, 59, 59),
        entries,
      );
      expect(lastLabel, '2026-12');
      expect(lastFen, 1200);

      final (firstLabel, _, firstFen) = await readLedgerAt(
        DateTime(2027, 1, 1, 0, 0, 1),
        entries,
      );
      expect(firstLabel, '2027-01', reason: '跨年不得回退/滞留去年');
      expect(firstFen, 3400, reason: '窗口随键同步移动（数值/标签不错位）');
    });

    test('月界与格式：1 日零点 / 末日 23:59 / 闰年 02-29 / 个位月补零', () async {
      final cases = <(DateTime, String, String)>[
        // （注入时钟, 期望月键, 该月唯一一笔支出的日期）。
        (DateTime(2026, 11, 1), '2026-11', '2026-11-01'), // 月初零点。
        (DateTime(2026, 11, 30, 23, 59, 59), '2026-11', '2026-11-30'), // 小月末日。
        (DateTime(2028, 2, 29, 12), '2028-02', '2028-02-29'), // 闰日。
        (DateTime(2027, 3, 5, 8, 30), '2027-03', '2027-03-05'), // 个位月补零。
        (DateTime(2026, 12, 31, 12), '2026-12', '2026-12-31'), // 大月+跨年前夜。
      ];
      for (final (now, expectedKey, entryDate) in cases) {
        final (label, _, fen) = await readLedgerAt(now, [
          _ledgerEntry('x', 'expense', 456, entryDate),
        ]);
        expect(label, expectedKey, reason: '时钟 $now → 月键');
        expect(fen, 456, reason: '时钟 $now → 窗口含 $entryDate');
      }
    });

    test('纯函数层钉死：标签=快照 monthKey 原样透传，绝不自造第二个月份', () {
      final p = _compute(
        _withLedger(
          _emptySnapshot(),
          hasAny: true,
          month: [_ledger('l1', LedgerDirection.out, 12615, '2026-12-05')],
          monthKey: '2026-12',
        ),
        '2026-12-28 18:20:00',
      );
      expect(p.monthKey, '2026-12');
      expect(p.ledger.monthKey, '2026-12');
      expect(p.ledger.expenseFen, 12615);
      // 读失败态下标签同样透传（不换标签只换数值的中间态不存在）。
      final base = _withLedger(
        _emptySnapshot(),
        hasAny: true,
        month: [_ledger('l1', LedgerDirection.out, 12615, '2026-12-05')],
        monthKey: '2026-12',
      );
      final failed = _compute(
        WidgetSourceSnapshot(
          todoState: base.todoState,
          todoOpen: base.todoOpen,
          todoOverdue: base.todoOverdue,
          todoToday: base.todoToday,
          items: base.items,
          notesState: base.notesState,
          notes: base.notes,
          habitsState: base.habitsState,
          habits: base.habits,
          checkins: base.checkins,
          ledgerMonth: base.ledgerMonth,
          hasAnyLedgerEntry: base.hasAnyLedgerEntry,
          ledgerReadFailed: true,
          weights: base.weights,
          weightUnit: base.weightUnit,
          monthKey: base.monthKey,
        ),
        '2026-12-28 18:20:00',
      );
      expect(failed.ledger.status, WidgetDomainStatus.readError);
      expect(failed.ledger.monthKey, '2026-12');
      expect(failed.ledger.expenseFen, 0);
    });
  });
}

// ============================================================================
// A 组快照构造小工具（类型化模型；与仓储输出同形）
// ============================================================================

DateTime _at(String iso) => DateTime.parse(iso);

WidgetProjection _compute(WidgetSourceSnapshot source, String iso) {
  return computeWidgetProjection(
    source: source,
    now: _at(iso),
    zone: 'Asia/Shanghai',
    theme: _theme(),
  );
}

WidgetProjectionTheme _theme() => const WidgetProjectionTheme(
  isDark: false,
  surface: '#fffdfa',
  text: '#29251f',
  textSub: '#6a635a',
  line: '#ded5c8',
  danger: '#a5463d',
  ok: '#436d54',
);

WidgetSourceSnapshot _emptySnapshot() => const WidgetSourceSnapshot(
  todoState: 'empty',
  todoOpen: <TodoRecord>[],
  todoOverdue: <TodoRecord>[],
  todoToday: <TodoRecord>[],
  items: <ExpiryRecord>[],
  notesState: 'empty',
  notes: <Note>[],
  habitsState: 'empty',
  habits: <Habit>[],
  checkins: <CheckIn>[],
  ledgerMonth: <LedgerRecord>[],
  hasAnyLedgerEntry: false,
  weights: <WeightEntry>[],
  weightUnit: 'kg',
  monthKey: '2026-11',
);

WidgetSourceSnapshot _failedSnapshot() => const WidgetSourceSnapshot(
  todoState: 'corrupted',
  todoOpen: <TodoRecord>[],
  todoOverdue: <TodoRecord>[],
  todoToday: <TodoRecord>[],
  items: <ExpiryRecord>[],
  itemsReadFailed: true,
  notesState: 'ioError',
  notes: <Note>[],
  habitsState: 'badVersion',
  habits: <Habit>[],
  checkins: <CheckIn>[],
  ledgerMonth: <LedgerRecord>[],
  hasAnyLedgerEntry: false,
  ledgerReadFailed: true,
  weights: <WeightEntry>[],
  weightUnit: 'kg',
  weightReadFailed: true,
  monthKey: '2026-11',
);

/// 待办域覆盖（其余域保持空档）。
WidgetSourceSnapshot _withTodos(
  WidgetSourceSnapshot base,
  List<TodoRecord> open,
) {
  final today = _todayIso();
  return WidgetSourceSnapshot(
    todoState: open.isEmpty ? 'empty' : 'ok',
    todoOpen: open,
    todoOverdue: open
        .where(
          (t) =>
              t.completedAt == null &&
              t.dueDate != null &&
              t.dueDate!.compareTo(today) < 0,
        )
        .toList(),
    todoToday: open
        .where((t) => t.completedAt == null && t.dueDate == today)
        .toList(),
    items: base.items,
    notesState: base.notesState,
    notes: base.notes,
    habitsState: base.habitsState,
    habits: base.habits,
    checkins: base.checkins,
    ledgerMonth: base.ledgerMonth,
    hasAnyLedgerEntry: base.hasAnyLedgerEntry,
    weights: base.weights,
    weightUnit: base.weightUnit,
    monthKey: base.monthKey,
  );
}

/// 笔记域覆盖。
WidgetSourceSnapshot _withNotes(WidgetSourceSnapshot base, List<Note> notes) =>
    _rebind(base, notes: notes);

/// 物品域覆盖。
WidgetSourceSnapshot _withItems(
  WidgetSourceSnapshot base,
  List<ExpiryRecord> items,
) => _rebind(base, items: items, monthKey: _todayIso());

/// 习惯域覆盖。
WidgetSourceSnapshot _withHabits(
  WidgetSourceSnapshot base,
  List<Habit> habits,
  List<CheckIn> checkins,
) => _rebind(base, habits: habits, checkins: checkins);

/// 记账域覆盖。
WidgetSourceSnapshot _withLedger(
  WidgetSourceSnapshot base, {
  required bool hasAny,
  List<LedgerRecord> month = const <LedgerRecord>[],
  String monthKey = '2026-11',
}) => _rebind(
  base,
  ledgerMonth: month,
  hasAnyLedgerEntry: hasAny,
  monthKey: monthKey,
);

/// 体重域覆盖。
WidgetSourceSnapshot _withWeights(
  WidgetSourceSnapshot base,
  List<WeightEntry> weights,
) => _rebind(base, weights: weights);

/// 域重绑（**按仓储 scope 同一规则**派生 todoOverdue/todoToday）。
WidgetSourceSnapshot _rebind(
  WidgetSourceSnapshot base, {
  List<TodoRecord>? todoOpen,
  List<ExpiryRecord>? items,
  List<Note>? notes,
  List<Habit>? habits,
  List<CheckIn>? checkins,
  List<LedgerRecord>? ledgerMonth,
  bool? hasAnyLedgerEntry,
  List<WeightEntry>? weights,
  String? monthKey,
}) {
  final today = _todayIso();
  final open = todoOpen ?? base.todoOpen;
  return WidgetSourceSnapshot(
    todoState: open.isEmpty ? 'empty' : 'ok',
    todoOpen: open,
    todoOverdue: open
        .where(
          (t) =>
              t.completedAt == null &&
              t.dueDate != null &&
              t.dueDate!.compareTo(today) < 0,
        )
        .toList(),
    todoToday: open
        .where((t) => t.completedAt == null && t.dueDate == today)
        .toList(),
    items: items ?? base.items,
    notesState: (notes ?? base.notes).isEmpty ? 'empty' : 'ok',
    notes: notes ?? base.notes,
    habitsState: (habits ?? base.habits).isEmpty ? 'empty' : 'ok',
    habits: habits ?? base.habits,
    checkins: checkins ?? base.checkins,
    ledgerMonth: ledgerMonth ?? base.ledgerMonth,
    hasAnyLedgerEntry: hasAnyLedgerEntry ?? base.hasAnyLedgerEntry,
    weights: weights ?? base.weights,
    weightUnit: base.weightUnit,
    monthKey: monthKey ?? base.monthKey,
  );
}

/// 全量快照（A3 白名单测试用：六域都有内容）。
WidgetSourceSnapshot _fullSnapshot() {
  final today = _todayIso();
  return WidgetSourceSnapshot(
    todoState: 'ok',
    todoOpen: [_todo('t1', '一条待办', dueDate: today)],
    todoOverdue: const <TodoRecord>[],
    todoToday: [_todo('t1', '一条待办', dueDate: today)],
    items: [_expiry('i1', '牛奶', _dayShift(2))],
    notesState: 'ok',
    notes: [_note('n1', title: '标题', body: '正文', updatedAt: 1)],
    habitsState: 'ok',
    habits: [_habit('h1', '跑步', '2026-11-01')],
    checkins: [_checkin('h1', today)],
    ledgerMonth: [_ledger('l1', LedgerDirection.out, 100, today)],
    hasAnyLedgerEntry: true,
    weights: [_weightEntry('w1', 67500, today)],
    weightUnit: 'kg',
    monthKey: '2026-11',
  );
}
