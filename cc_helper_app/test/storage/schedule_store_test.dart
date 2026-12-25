// ============================================================================
// test/storage/schedule_store_test.dart —— P1-1 · 日程独立键存储层
// ----------------------------------------------------------------------------
//
// S1 ScheduleStore 读侧五态（empty / ok / corrupted / badVersion /
// ioError）+ 条目级损坏（缺 id / 空标题 / 非法开始日 / 重复 id → 损坏）；
// S2 字段收敛（repeat 集外 → null；非法 reminder → null；时间戳非法 → 0）；
// S3 mutate（读 → 改 → 写经共享队列）+ 变更信号（真写成功才发）；
// S4 模块级清空（clearSchedule 只清日程键：其余域不碰）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/change_signal.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

const String _scheduleKey = 'shelf-life-manager-v1_schedule';

/// 一场合法日程（存储形态）。
Map<String, dynamic> _event(
  String id, {
  String title = '开会',
  String startDate = '2026-11-27',
  String? startTime = '15:00',
  String? repeat,
  Map<String, dynamic>? reminder,
}) => <String, dynamic>{
  'id': id,
  'title': title,
  'startDate': startDate,
  'startTime': startTime,
  'endDate': null,
  'endTime': null,
  'location': null,
  'note': '',
  'repeat': repeat,
  'reminder': reminder,
  'linkedTodoId': null,
  'linkedExpiryId': null,
  'createdAt': 100,
  'updatedAt': 200,
  'source': 'manual',
  'lastRemindedAtMs': null,
};

String _envelope(List<Map<String, dynamic>> events, {int version = 1}) =>
    jsonEncode(<String, dynamic>{
      'version': version,
      'events': events,
      'updatedAt': 0,
    });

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

  group('S1 ScheduleStore 读侧五态', () {
    test('空库 → empty（合法空态，不是错误态）', () async {
      final store = FakeRawStore();
      final service = _newService(store);
      final r = await service.scheduleStore.loadState();
      expect(r.state, 'empty');
      expect(r.events, isEmpty);
      expect(r.envelope?['version'], 1);
      expect(ScheduleStore.isReadError(r.state), isFalse);
    });

    test('合法信封 → ok', () async {
      final store = FakeRawStore();
      store.seed(_scheduleKey, _envelope(<Map<String, dynamic>>[_event('s1')]));
      final service = _newService(store);
      final r = await service.scheduleStore.loadState();
      expect(r.state, 'ok');
      expect(r.events, hasLength(1));
      expect(r.events.first.title, '开会');
      expect(r.events.first.startDate, '2026-11-27');
    });

    test('非法 JSON → corrupted；版本不认识 → badVersion', () async {
      final badJson = FakeRawStore();
      badJson.seed(_scheduleKey, '{ 这不是合法 JSON');
      expect(
        (await _newService(badJson).scheduleStore.loadState()).state,
        'corrupted',
      );

      final badVersion = FakeRawStore();
      badVersion.seed(
        _scheduleKey,
        _envelope(<Map<String, dynamic>>[_event('s1')], version: 99),
      );
      expect(
        (await _newService(badVersion).scheduleStore.loadState()).state,
        'badVersion',
      );
    });

    test('条目级损坏 → 损坏（缺 id / 空标题 / 非法开始日 / 重复 id）', () async {
      for (final broken in <Map<String, dynamic>>[
        _event(''),
        _event('s1', title: ''),
        _event('s1', startDate: '2026-02-31'),
        _event('s1', startDate: '明天'),
      ]) {
        final store = FakeRawStore();
        store.seed(_scheduleKey, _envelope(<Map<String, dynamic>>[broken]));
        final r = await _newService(store).scheduleStore.loadState();
        expect(r.state, 'corrupted', reason: '损坏条目：$broken');
        expect(ScheduleStore.isReadError(r.state), isTrue);
      }

      final dup = FakeRawStore();
      dup.seed(
        _scheduleKey,
        _envelope(<Map<String, dynamic>>[_event('s1'), _event('s1')]),
      );
      final r = await _newService(dup).scheduleStore.loadState();
      expect(r.state, 'corrupted');
    });
  });

  group('S2 字段收敛（脏数据不炸库）', () {
    test('repeat 集外 → null；非 Map 的 reminder → null；时间戳非法 → 0', () async {
      final store = FakeRawStore();
      store.seed(
        _scheduleKey,
        _envelope(<Map<String, dynamic>>[
          _event('s1', repeat: 'every-second-tuesday')
            ..['reminder'] = 'junk'
            ..['createdAt'] = 'not-a-number',
        ]),
      );
      final r = await _newService(store).scheduleStore.loadState();
      expect(r.state, 'ok');
      expect(r.events.first.repeat, isNull);
      expect(r.events.first.reminder, isNull);
      expect(r.events.first.createdAt, 0);
    });

    test('reminder 是 Map 即原样保留（形状校验在命令层，不在存储层）', () async {
      // ⚠️ _normEvent 只要求 reminder 是 Map；mode 集外等形状问题由
      //   todoNormalizeReminder 在命令 / 规划层判 none，不由存储层丢弃。
      final store = FakeRawStore();
      store.seed(
        _scheduleKey,
        _envelope(<Map<String, dynamic>>[
          _event('s1', reminder: <String, dynamic>{'mode': 'nonsense'}),
        ]),
      );
      final r = await _newService(store).scheduleStore.loadState();
      expect(r.state, 'ok');
      expect(r.events.first.reminder, <String, dynamic>{'mode': 'nonsense'});
    });

    test('旧 reminder.default / inherit → 日程开始时提醒，保留明示声音与方式', () async {
      for (final legacyMode in <String>['default', 'inherit']) {
        final store = FakeRawStore();
        store.seed(
          _scheduleKey,
          _envelope(<Map<String, dynamic>>[
            _event(
              's1',
              reminder: <String, dynamic>{'mode': legacyMode, 'sound': 'sound'},
            ),
          ]),
        );
        final r = await _newService(store).scheduleStore.loadState();
        expect(r.events.single.reminder, <String, dynamic>{
          'mode': 'atDeadline',
          'sound': 'sound',
          'channel': 'notification',
        });
      }
    });
  });

  group('S3 mutate + 变更信号', () {
    test('mutate 写成功 → 读回新值 + 发 schedule 域信号', () async {
      final store = FakeRawStore();
      final service = _newService(store);
      await service.load();
      final scopes = <StorageChangeScope>[];
      service.changeSignal.addListener((StorageChangeScope s) => scopes.add(s));

      final result = await service.scheduleStore.mutate(
        (List<ScheduleEvent> events) => <ScheduleEvent>[
          ...events,
          const ScheduleEvent(
            id: 's1',
            title: '开会',
            startDate: '2026-11-27',
            startTime: '15:00',
            createdAt: 1,
            updatedAt: 1,
          ),
        ],
      );
      expect(result['ok'], isTrue);
      final r = await service.scheduleStore.loadState();
      expect(r.events, hasLength(1));
      expect(
        scopes,
        contains(StorageChangeScope.schedule),
        reason: '写成功 → 信号（service 接线）',
      );
      final onDisk = jsonDecode(
        store.disk[_scheduleKey]! as String,
      ) as Map<String, dynamic>;
      expect(onDisk['version'], 1);
      expect(onDisk['events']! as List<dynamic>, hasLength(1));
    });
  });

  group('S4 模块级清空隔离', () {
    test('clearSchedule 只清日程键，主信封与笔记不动', () async {
      final store = FakeRawStore();
      store.seed(_scheduleKey, _envelope(<Map<String, dynamic>>[_event('s1')]));
      store.seed(
        'shelf-life-manager-v1_notes',
        jsonEncode(<String, dynamic>{
          'version': 1,
          'notes': <dynamic>[
            <String, dynamic>{
              'id': 'n1',
              'title': null,
              'body': '正文',
              'createdAt': 0,
              'updatedAt': 0,
              'source': 'manual',
            },
          ],
          'updatedAt': 0,
        }),
      );
      final service = _newService(store);
      await service.load();

      final cleared = await service.clearSchedule();
      expect(cleared.ok, isTrue);
      expect((await service.scheduleStore.loadState()).state, 'empty');
      expect((await service.notesStore.loadState()).state, 'ok');
      expect(store.disk.containsKey(_scheduleKey), isFalse);
    });
  });
}
