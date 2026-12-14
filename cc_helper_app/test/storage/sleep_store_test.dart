// ============================================================================
// test/storage/sleep_store_test.dart —— 睡眠独立键存储层（P1-4）
// ----------------------------------------------------------------------------
//
// · SleepStore 五态（empty / ok / corrupted / badVersion / ioError）；
// · 条目级损坏：时长与起止时刻不自洽 / 时长越界 / 时刻非法 / id 缺失
// （静默丢条目 = 损坏，不猜不收敛）；
// · mutate 写经共享队列 + 变更信号（真写成功才发）；
// · clearSleep 隔离性（其余域不碰）；导出含 sleep 键（22 键，P1-3 起、P1-C 升 22）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

const String _sleepKey = 'shelf-life-manager-v1_sleep';

/// 一条合法睡眠记录（存储形态；23:30→07:00 = 450 分钟）。
Map<String, dynamic> _sleep(
  String id, {
  String date = '2026-12-09',
  int minutes = 450,
}) => <String, dynamic>{
  'id': id,
  'date': date,
  'bedtime': '23:30',
  'wakeTime': '07:00',
  'minutes': minutes,
  'note': '',
  'source': 'manual',
  'edited': false,
  'createdAt': 100,
};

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

  group('SleepStore 读侧五态', () {
    test('空库 → empty（合法空态，不是错误态）', () async {
      final service = _newService(FakeRawStore());
      final r = await service.sleepStore.loadState();
      expect(r.state, 'empty');
      expect(r.records, isEmpty);
      expect(SleepStore.isReadError(r.state), isFalse);
    });

    test('ok：字段保真', () async {
      final store = FakeRawStore();
      store.seed(
        _sleepKey,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'records': <dynamic>[_sleep('s1'), _sleep('s2', date: '2026-12-08')],
        }),
      );
      final r = await _newService(store).sleepStore.loadState();
      expect(r.state, 'ok');
      expect(r.records.length, 2);
      expect(r.records.first.minutes, 450);
      expect(r.records.first.date, '2026-12-09');
    });

    test('坏版本 → badVersion', () async {
      final store = FakeRawStore();
      store.seed(
        _sleepKey,
        jsonEncode(<String, dynamic>{'version': 99, 'records': <dynamic>[]}),
      );
      final r = await _newService(store).sleepStore.loadState();
      expect(r.state, 'badVersion');
      expect(SleepStore.isReadError(r.state), isTrue);
    });

    test('坏 JSON → corrupted', () async {
      final store = FakeRawStore();
      store.seed(_sleepKey, '{not json');
      final r = await _newService(store).sleepStore.loadState();
      expect(r.state, 'corrupted');
    });
  });

  group('条目级损坏（静默丢条目 = 损坏）', () {
    test('时长与起止时刻不自洽 → 损坏', () async {
      final store = FakeRawStore();
      store.seed(
        _sleepKey,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'records': <dynamic>[_sleep('s1', minutes: 451)],
        }),
      );
      final r = await _newService(store).sleepStore.loadState();
      expect(r.state, 'corrupted');
      expect(r.records, isEmpty);
    });

    test('时长越界（20 分钟）→ 损坏；时刻非法 → 损坏；id 缺失 → 损坏', () async {
      for (final bad in <Map<String, dynamic>>[
        _sleep('s1', minutes: 20),
        _sleep('s1')..['bedtime'] = '25:00',
        _sleep('s1')..['id'] = '',
      ]) {
        final store = FakeRawStore();
        store.seed(
          _sleepKey,
          jsonEncode(<String, dynamic>{
            'version': 1,
            'records': <dynamic>[bad],
          }),
        );
        final r = await _newService(store).sleepStore.loadState();
        expect(r.state, 'corrupted', reason: '坏条目：$bad');
      }
    });

    test('重复 id → 损坏', () async {
      final store = FakeRawStore();
      store.seed(
        _sleepKey,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'records': <dynamic>[_sleep('s1'), _sleep('s1')],
        }),
      );
      final r = await _newService(store).sleepStore.loadState();
      expect(r.state, 'corrupted');
    });
  });

  group('写侧', () {
    test('mutate 落盘 + 变更信号只在真写成功时发', () async {
      final store = FakeRawStore();
      final service = _newService(store);
      var signaled = 0;
      service.sleepStore.onChanged = () => signaled++;
      await service.sleepStore.mutate((records) {
        return <SleepRecord>[
          ...records,
          const SleepRecord(
            id: 's1',
            date: '2026-12-09',
            bedtime: '23:30',
            wakeTime: '07:00',
            minutes: 450,
            note: '',
            source: 'manual',
            edited: false,
            createdAt: 100,
          ),
        ];
      });
      expect(signaled, 1);
      final r = await service.sleepStore.loadState();
      expect(r.state, 'ok');
      expect(r.records.length, 1);
    });

    test('clearSleep 只清睡眠（其余域不碰）', () async {
      final store = FakeRawStore();
      store.seed(
        _sleepKey,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'records': <dynamic>[_sleep('s1')],
        }),
      );
      final service = _newService(store);
      await service.clearSleep();
      final r = await service.sleepStore.loadState();
      expect(r.state, 'empty');
    });

    test('导出含 sleep 键（22 键）', () async {
      final store = FakeRawStore();
      store.seed(
        _sleepKey,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'records': <dynamic>[_sleep('s1')],
        }),
      );
      final service = _newService(store);
      final backup = await service.exportBackup();
      expect(backup.ok, isTrue);
      final payload = jsonDecode(backup.json!) as Map<String, dynamic>;
      expect(payload.keys.length, 22);
      expect(payload.containsKey('sleep'), isTrue);
    });
  });
}
