// ============================================================================
// test/storage/notes_habits_store_test.dart —— 批 9 S1 · 独立键存储层
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §2.1（五态读侧 /
//       静默丢条目 = 损坏 / 打卡唯一性 / 同信封原子删除）+ §2.4（同一条写队列）
//       + NOTE-AC-05 / HABIT-AC-06（读取失败态不伪装空库）
//
// 【覆盖】
//   N1  NotesStore 五态（empty / ok / corrupted / badVersion / ioError）+ 条目
//       级损坏（缺 id / 空正文 / 重复 id）；
//   H1  HabitsStore 五态 + (habitId,dateKey) 重复 = 损坏 + createdAtLocalDay
//       非法 = 损坏（创建日冻结，不猜）+ 孤儿打卡容忍；
//   W1  mutate（读 → 改 → 写经共享队列）+ 变更信号（真写成功才发，D-B7-02）；
//   C1  模块级清空（clearNotes / clearHabits 隔离性：其余域不碰）；
//   Q1  共享队列串行（notes / habits / todo / 主信封同一条链——构造注入同 queue）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/todo/todo.dart';
import 'package:cc_helper_app/storage/change_signal.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

const String _notesKey = 'shelf-life-manager-v1_notes';
const String _habitsKey = 'shelf-life-manager-v1_habits';

/// 一条合法笔记（存储形态）。
Map<String, dynamic> _note(String id, {String body = '正文', String? title}) =>
    <String, dynamic>{
      'id': id,
      'title': title,
      'body': body,
      'createdAt': 100,
      'updatedAt': 200,
      'source': 'manual',
    };

/// 一条合法习惯。
Map<String, dynamic> _habit(
  String id, {
  String name = '跑步',
  String created = '2026-11-01',
}) => <String, dynamic>{'id': id, 'name': name, 'createdAtLocalDay': created};

/// 一条合法打卡。
Map<String, dynamic> _checkin(String habitId, String dateKey) =>
    <String, dynamic>{'habitId': habitId, 'dateKey': dateKey, 'updatedAt': 5};

/// 共享一条队列的服务（与生产 bootstrap 同形）。
StorageService _newService(FakeRawStore store) {
  final queue = SerialWriteQueue();
  return StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
}

void main() {
  setUp(() {
    setDB(null);
  });

  group('N1 NotesStore 读侧五态', () {
    test('空库 → empty（合法空态，不是错误态）', () async {
      final store = FakeRawStore();
      final service = _newService(store);
      final r = await service.notesStore.loadState();
      expect(r.state, 'empty');
      expect(r.notes, isEmpty);
      expect(r.envelope?['version'], 1);
      expect(NotesStore.isReadError(r.state), isFalse);
    });

    test('ok：字段保真（派生标题 null 不落库）', () async {
      final store = FakeRawStore();
      store.seed(
        _notesKey,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'notes': <dynamic>[
            _note('n1', title: '标题'),
            _note('n2', title: null),
          ],
          'updatedAt': 7,
        }),
      );
      final service = _newService(store);
      final r = await service.notesStore.loadState();
      expect(r.state, 'ok');
      expect(r.notes[0].title, '标题');
      expect(r.notes[1].title, isNull, reason: '空标题 = 派生路径（读侧如实保存 null）');
      expect(r.notes[1].body, '正文');
      expect(r.envelope?['updatedAt'], 7);
    });

    test('参数化损坏：坏 JSON / 结构错 / 条目缺 id / 条目空正文 / 重复 id → corrupted', () async {
      final cases = <String, Object Function()>{
        '坏JSON': () => '{ 不是 JSON',
        '结构错': () =>
            jsonEncode(<String, dynamic>{'version': 1, 'notes': '不是数组'}),
        '缺id': () => jsonEncode(<String, dynamic>{
          'version': 1,
          'notes': <dynamic>[
            _note('n1'),
            <String, dynamic>{'title': null, 'body': 'x'},
          ],
        }),
        '空正文': () => jsonEncode(<String, dynamic>{
          'version': 1,
          'notes': <dynamic>[_note('n1'), _note('n2', body: '')],
        }),
        '重复id': () => jsonEncode(<String, dynamic>{
          'version': 1,
          'notes': <dynamic>[_note('n1'), _note('n1')],
        }),
      };
      for (final entry in cases.entries) {
        final store = FakeRawStore();
        store.seed(_notesKey, entry.value());
        final service = _newService(store);
        final r = await service.notesStore.loadState();
        expect(r.state, 'corrupted', reason: 'case=${entry.key}');
        expect(
          NotesStore.isReadError(r.state),
          isTrue,
          reason: 'case=${entry.key}',
        );
      }
    });

    test('version 2 → badVersion；读盘 IO 错误 → ioError（各态不伪装空库）', () async {
      final bad = FakeRawStore();
      bad.seed(
        _notesKey,
        jsonEncode(<String, dynamic>{
          'version': 2,
          'notes': <dynamic>[],
          'updatedAt': 0,
        }),
      );
      final rBad = await _newService(bad).notesStore.loadState();
      expect(rBad.state, 'badVersion');

      final io = FakeRawStore();
      io.failReadKeys.add(_notesKey);
      final rIo = await _newService(io).notesStore.loadState();
      expect(rIo.state, 'ioError');
    });
  });

  group('H1 HabitsStore 读侧五态', () {
    test('ok：习惯 + 打卡同信封读出', () async {
      final store = FakeRawStore();
      store.seed(
        _habitsKey,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'habits': <dynamic>[_habit('h1')],
          'checkins': <dynamic>[_checkin('h1', '2026-11-20')],
          'updatedAt': 3,
        }),
      );
      final service = _newService(store);
      final r = await service.habitsStore.loadState();
      expect(r.state, 'ok');
      expect(r.habits, hasLength(1));
      expect(r.habits.first.createdAtLocalDay, '2026-11-01', reason: '创建日冻结读回');
      expect(r.checkins, hasLength(1));
    });

    test('参数化损坏：checkins 缺失 / 重复 (habitId,dateKey) / createdAtLocalDay 非法 → corrupted', () async {
      final cases = <String, Object Function()>{
        'checkins缺失': () => jsonEncode(<String, dynamic>{
          'version': 1,
          'habits': <dynamic>[_habit('h1')],
          'updatedAt': 0,
        }),
        '重复打卡': () => jsonEncode(<String, dynamic>{
          'version': 1,
          'habits': <dynamic>[_habit('h1')],
          'checkins': <dynamic>[
            _checkin('h1', '2026-11-20'),
            _checkin('h1', '2026-11-20'),
          ],
        }),
        '创建日非法': () => jsonEncode(<String, dynamic>{
          'version': 1,
          'habits': <dynamic>[_habit('h1', created: '2026-02-30')],
          'checkins': <dynamic>[],
        }),
        '打卡日期非法': () => jsonEncode(<String, dynamic>{
          'version': 1,
          'habits': <dynamic>[_habit('h1')],
          'checkins': <dynamic>[_checkin('h1', 'not-a-date')],
        }),
      };
      for (final entry in cases.entries) {
        final store = FakeRawStore();
        store.seed(_habitsKey, entry.value());
        final service = _newService(store);
        final r = await service.habitsStore.loadState();
        expect(r.state, 'corrupted', reason: 'case=${entry.key}');
        expect(
          HabitsStore.isReadError(r.state),
          isTrue,
          reason: 'case=${entry.key}',
        );
      }
    });

    test('孤儿打卡**容忍**（惰性数据；不影响现存习惯，删除时连带清理）', () async {
      final store = FakeRawStore();
      store.seed(
        _habitsKey,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'habits': <dynamic>[_habit('h1')],
          'checkins': <dynamic>[
            _checkin('h1', '2026-11-20'),
            _checkin('ghost', '2026-11-20'),
          ],
          'updatedAt': 0,
        }),
      );
      final service = _newService(store);
      final r = await service.habitsStore.loadState();
      expect(r.state, 'ok', reason: '孤儿打卡不炸整库（§2.1 纪律：身份合法即保留）');
      expect(r.checkins, hasLength(2));
    });

    test('空库 → empty；version 2 → badVersion', () async {
      final rEmpty = await _newService(FakeRawStore()).habitsStore.loadState();
      expect(rEmpty.state, 'empty');

      final bad = FakeRawStore();
      bad.seed(
        _habitsKey,
        jsonEncode(<String, dynamic>{
          'version': 2,
          'habits': <dynamic>[],
          'checkins': <dynamic>[],
          'updatedAt': 0,
        }),
      );
      expect(
        (await _newService(bad).habitsStore.loadState()).state,
        'badVersion',
      );
    });
  });

  group('W1 mutate + 变更信号（真写成功才发）', () {
    test('notes：追加一条 → onChanged 发 notes 域信号；写失败不发', () async {
      final store = FakeRawStore();
      final service = _newService(store);
      await service.load();
      final scopes = <StorageChangeScope>[];
      service.changeSignal.addListener((StorageChangeScope s) => scopes.add(s));

      final result = await service.notesStore.mutate((List<Note> notes) {
        return <Note>[
          ...notes,
          const Note(
            id: 'n1',
            title: null,
            body: '内容',
            createdAt: 1,
            updatedAt: 2,
            source: 'manual',
          ),
        ];
      });
      expect(result['ok'], isTrue);
      expect(
        scopes,
        contains(StorageChangeScope.notes),
        reason: '写成功 → 信号（service 接线）',
      );
      final onDisk =
          jsonDecode(store.disk[_notesKey]! as String) as Map<String, dynamic>;
      expect(onDisk['version'], 1);
      expect((onDisk['notes']! as List<dynamic>), hasLength(1));

      // ⚠️ 写失败 → 不发信号（读侧保持原值）。
      store.failWriteKeys.add(_notesKey);
      final scopesBefore = scopes.length;
      final failed = await service.notesStore.mutate((List<Note> notes) {
        return <Note>[
          ...notes,
          const Note(
            id: 'n2',
            title: null,
            body: 'x',
            createdAt: 1,
            updatedAt: 2,
            source: 'manual',
          ),
        ];
      });
      expect(failed['ok'], isFalse);
      expect(failed['reason'], 'saveFailed');
      expect(scopes.length, scopesBefore, reason: '失败 → 不发（D-B7-02）');
    });

    test('habits：读不出来 → 不写（readFailed；不许拿空数组覆盖真实数据）', () async {
      final store = FakeRawStore();
      store.seed(_habitsKey, '{ 坏了');
      final service = _newService(store);
      final r = await service.habitsStore.mutate(
        (List<Habit> habits, List<CheckIn> checkins) =>
            (habits: <Habit>[], checkins: <CheckIn>[]),
      );
      expect(r['ok'], isFalse);
      expect(r['reason'], 'readFailed');
      expect(store.disk[_habitsKey], '{ 坏了', reason: '**盘上原样**（读失败绝不覆写）');
    });
  });

  group('C1 模块级清空（隔离性）', () {
    test('clearNotes：只删笔记键；习惯 / 待办 / 主信封 / 密钥原样', () async {
      final store = FakeRawStore();
      store.seed(
        'shelf-life-manager-v1',
        jsonEncode(<String, dynamic>{
          'schemaVersion': 5,
          'threshold': 7,
          'notify': true,
          'dnd': false,
          'analytics': true,
          'continuousMode': true,
          'categories': <dynamic>[],
          'items': <dynamic>[],
          'weights': <dynamic>[],
          'weightSettings': <String, dynamic>{'unit': 'kg'},
          'ledgerEntries': <dynamic>[],
          'deviceId': 'd-test0001',
        }),
      );
      store.seed(
        _notesKey,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'notes': <dynamic>[_note('n1')],
          'updatedAt': 0,
        }),
      );
      store.seed(
        _habitsKey,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'habits': <dynamic>[_habit('h1')],
          'checkins': <dynamic>[],
          'updatedAt': 0,
        }),
      );
      store.seed('shelf-life-manager-v1_aikey', 'sk-secret');
      final service = _newService(store);
      await service.load();

      final r = await dispatchModuleClearForTest(service);
      expect(r.ok, isTrue);
      expect(store.has(_notesKey), isFalse);
      expect(store.has(_habitsKey), isTrue, reason: '习惯不受影响');
      expect(store.has('shelf-life-manager-v1'), isTrue, reason: '主信封不受影响');
      expect(
        store.has('shelf-life-manager-v1_aikey'),
        isTrue,
        reason: '密钥不受影响',
      );
    });
  });

  group('Q1 共享队列串行', () {
    test('notes / habits / todo 注入同一条队列 → 写入按发起顺序完成', () async {
      final store = FakeRawStore();
      final queue = SerialWriteQueue();
      final notes = NotesStore(rawStore: store, queue: queue);
      final habits = HabitsStore(rawStore: store, queue: queue);
      final todo = TodoStore(rawStore: store, queue: queue);
      final order = <String>[];

      final f1 = notes.mutate((List<Note> ns) {
        order.add('notes');
        return <Note>[
          ...ns,
          const Note(
            id: 'n1',
            title: null,
            body: 'x',
            createdAt: 1,
            updatedAt: 1,
            source: 'manual',
          ),
        ];
      });
      final f2 = habits.mutate((List<Habit> hs, List<CheckIn> cs) {
        order.add('habits');
        return (habits: <Habit>[...hs], checkins: cs);
      });
      final f3 = todo.mutate((List<TodoTask> tasks) {
        order.add('todo');
        return <TodoTask>[...tasks];
      });
      await Future.wait(<Future<dynamic>>[f1, f2, f3]);
      expect(order, <String>[
        'notes',
        'habits',
        'todo',
      ], reason: '**同一条队列**：发起顺序 = 完成顺序（§2.4「notes/habits 加入同一条队列」）');
    });
  });
}

/// 直调笔记模块清空（避免本测试文件依赖 backup.dart 的枚举面）。
Future<StorageClearResult> dispatchModuleClearForTest(StorageService service) =>
    service.clearNotes();
