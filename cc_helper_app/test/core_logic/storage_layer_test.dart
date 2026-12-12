// ============================================================================
// test/core_logic/storage_layer_test.dart —— 存储层语义单测（批 2 实现）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.4「storage-runtime 4 个
//       raw IO 适配点处置」+ §3 C-1「迁移/恢复口径」。
//
// 【覆盖的语义（批 0 的 stub 在本批落实现）】
//   · `RawStore` **三态**：`present` / `absent` / `ioError`；
//   · **「只有键枚举证明缺席」纪律**（IF-project-05）：读取失败**不得**伪装成 absent；
//   · `sameRaw` 深比较；
//   · maintenance gate：`admit/close/setPhase/open`、
//     `ready/recoveryRequired/outcomeUnknown`；
//   · 写队列：**串行**、**临界区内不重排队**、失败只回滚本次改动；
//   · 迁移链 **v1→v2→v3→v4→v5**（半组整组清空、旧档位编码升级、删「默认工具」键）；
//   · `ScheduleStore._normEvent` 读侧：`estimatedMinutes`（PA-1A）缺键 / 非法
//     值收敛 null、**不判损坏、不丢条目**，身份字段口径不变。
// ============================================================================

import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/storage/file_raw_store.dart';
import 'package:cc_helper_app/storage/maintenance_gate.dart';
import 'package:cc_helper_app/storage/migrate.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

void main() {
  group('RawStore · 三态与「只有枚举证明缺席」', () {
    test('内存实现：present / absent / ioError 三态可区分', () async {
      final store = FakeRawStore();
      store.seed('k1', 'v1');

      expect((await store.read('k1')).state, RawReadState.present);
      expect((await store.read('k2')).state, RawReadState.absent);

      store.failReadKeys.add('k3');
      expect(
        (await store.read('k3')).state,
        RawReadState.ioError,
        reason: '读取失败**不得**伪装成 absent（IF-project-05）',
      );
    });

    test('文件实现：写 → 读回一致；删后枚举证明 absent', () async {
      final dir = await Directory.systemTemp.createTemp('cc_helper_raw_store');
      try {
        final store = FileRawStore(dir);
        expect(await store.write('k1', '{"a":1}'), isTrue);
        final read = await store.read('k1');
        expect(read.state, RawReadState.present);
        expect(read.value, '{"a":1}');

        expect(await store.remove('k1'), isTrue);
        expect((await store.read('k1')).state, RawReadState.absent);
      } finally {
        await dir.delete(recursive: true);
      }
    });

    test('文件实现：写是**原子替换**（temp + rename），不留半截文件', () async {
      final dir = await Directory.systemTemp.createTemp(
        'cc_helper_raw_store_atomic',
      );
      try {
        final store = FileRawStore(dir);
        await store.write('k1', 'first');
        await store.write('k1', 'second');
        expect((await store.read('k1')).value, 'second');
        final leftovers = dir
            .listSync()
            .map((FileSystemEntity e) => e.path.split('/').last)
            .where((String n) => n.endsWith('.tmp'))
            .toList();
        expect(leftovers, isEmpty, reason: 'temp 文件必须已被 rename 掉');
      } finally {
        await dir.delete(recursive: true);
      }
    });
  });

  group('sameRaw · 深比较', () {
    test('结构相同即等价；键集合不同即不等价', () {
      expect(
        sameRaw(<String, dynamic>{'a': 1}, <String, dynamic>{'a': 1}),
        isTrue,
      );
      expect(
        sameRaw(<String, dynamic>{'a': 1}, <String, dynamic>{'a': 2}),
        isFalse,
      );
      expect(
        sameRaw(<String, dynamic>{'a': 1}, <String, dynamic>{'b': 1}),
        isFalse,
      );
      expect(
        sameRaw(
          <String, dynamic>{
            'a': <dynamic>[1, 2],
          },
          <String, dynamic>{
            'a': <dynamic>[1, 2],
          },
        ),
        isTrue,
      );
    });
  });

  group('maintenance gate · 阶段与准入', () {
    test('关闭 gate → 不再准入；`reason` 按阶段给', () {
      final gate = MaintenanceGate();
      expect(gate.isOpen, isTrue);
      expect(gate.admit(), isNotNull);

      gate.setPhase(MaintenancePhase.recoveryRequired);
      expect(gate.isOpen, isFalse);
      expect(gate.reason, 'recoveryRequired');
      expect(gate.admit(), isNull, reason: '关闭后不许再进');

      gate.setPhase(MaintenancePhase.outcomeUnknown);
      expect(gate.reason, 'recoveryRequired');
      expect(gate.status.blocked, isTrue);
    });

    test('`close` 等在途任务结束才兑现；`open` 后恢复可写并清空读视图', () async {
      final gate = MaintenanceGate();
      final release = gate.admit()!;
      var closed = false;
      final future = gate
          .close(MaintenancePhase.preparing)
          .then((_) => closed = true);
      await Future<void>.delayed(Duration.zero);
      expect(closed, isFalse, reason: '有在途任务 → 不立刻兑现');
      release();
      await future;
      expect(closed, isTrue);

      gate.remember('k', <String, Object?>{'state': 'present'});
      gate.open();
      expect(gate.isOpen, isTrue);
      expect(
        (gate.view('k') as Map)['state'],
        'ioError',
        reason: 'open 后读视图清空 → 未记住的键一律按 ioError 视图',
      );
    });
  });

  group('写队列 · 串行与临界区', () {
    test('写入严格串行（发起顺序 = 完成顺序）', () async {
      final queue = SerialWriteQueue();
      final log = <String>[];
      final futures = <Future<void>>[
        queue.submit(() async {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          log.add('a');
        }),
        queue.submit(() async {
          log.add('b');
        }),
      ];
      await Future.wait(futures);
      expect(log, <String>['a', 'b']);
    });

    test('临界区内再次提交 → **直接执行**（不排队，避免死锁）', () async {
      final queue = SerialWriteQueue();
      final log = <String>[];
      await queue.submit(() async {
        log.add('outer-start');
        await queue.submit(() async {
          log.add('inner');
        });
        log.add('outer-end');
      });
      expect(log, <String>['outer-start', 'inner', 'outer-end']);
    });

    test('快照回滚：回滚值取**操作前的快照**（不是自减）', () async {
      var state = <String, dynamic>{'count': 1};
      final rollback = MapSnapshotRollback(
        read: () async => state,
        write: (Map<String, dynamic> snapshot) async {
          state = snapshot;
          return true;
        },
      );
      final snapshot = await rollback.capture();
      state = <String, dynamic>{'count': 2};
      await rollback.restore(snapshot);
      expect(state['count'], 1);
    });
  });

  group('迁移链 · v1 → v5', () {
    late EnvelopeMigratorImpl migrator;

    setUp(() {
      migrator = EnvelopeMigratorImpl(deviceIdFactory: () => 'd-fixed');
    });

    test('v1：旧档位编码裸 "T" → "T{threshold}"；旧 ack → ackAt；半组整组清空', () async {
      final result = await migrator.migrate(<String, Object?>{
        'schemaVersion': 1,
        'threshold': 15,
        'items': <Object?>[
          <String, Object?>{
            'id': 'i1',
            'alerted': 'T|3',
            'ack': 1,
            'prod': '2026-01-01',
            'shelfVal': 1.5,
            'openDate': '',
            'openVal': '',
            'shelfUnit': '',
            'openUnit': '',
          },
        ],
      });
      expect(result.ok, isTrue);
      expect(result.schemaVersion, 5);
      final db = result.db!;
      final item = (db['items'] as List).first as Map<String, dynamic>;
      expect(item['alerted'], 'T15|3');
      expect(item.containsKey('ack'), isFalse, reason: '旧 ack 键要删');
      expect(item['ackAt'], isNotNull);
      expect(item['demo'], false);
      expect(item['prod'], '', reason: '半组（1.5 非正整数）整组清空');
      expect(item['shelfVal'], '');
      expect(item['shelfUnit'], 'm');
      expect(item['openUnit'], 'm');
    });

    test(
      'v3 → v4：新增顶层 ledgerEntries；v2 → v3：新增 weights + 归一化 weightSettings',
      () async {
        final result = await migrator.migrate(<String, Object?>{
          'schemaVersion': 2,
          'threshold': 7,
          'items': <Object?>[],
          'weightSettings': <String, Object?>{
            'unit': 'jin',
            'heightCm': 999,
            'targetWeightG': 0,
          },
        });
        final db = result.db!;
        expect(db['weights'], isA<List<Object?>>());
        expect(db['ledgerEntries'], isA<List<Object?>>());
        final settings = db['weightSettings'] as Map<String, dynamic>;
        expect(settings['unit'], 'jin');
        expect(settings['heightCm'], isNull, reason: '越界身高收敛为未设');
        expect(settings['targetWeightG'], isNull);
      },
    );

    test('v4 → v5：**删掉「默认工具」那个键**，其余键原样透传', () async {
      final result = await migrator.migrate(<String, Object?>{
        'schemaVersion': 4,
        'threshold': 7,
        'items': <Object?>[],
        'defaultTool': 'expiry',
        'customField': 'keep',
      });
      final db = result.db!;
      expect(db.containsKey('defaultTool'), isFalse);
      expect(db['customField'], 'keep');
      expect(db['schemaVersion'], 5);
    });

    test('幂等：v5 库再迁一次结果不变；缺 deviceId → 新生成', () async {
      final once = await migrator.migrate(<String, Object?>{
        'schemaVersion': 5,
        'threshold': 7,
        'items': <Object?>[],
      });
      final twice = await migrator.migrate(once.db!);
      expect(twice.db!['schemaVersion'], 5);
      expect(twice.db!['deviceId'], 'd-fixed');
    });

    test('坏结构（items 不是数组）→ **不伪装空库**，进 recoveryRequired', () async {
      final result = await migrator.migrate(<String, Object?>{
        'schemaVersion': 5,
        'items': 'not-an-array',
      });
      expect(result.ok, isFalse);
      expect(result.needsRecovery, isTrue);
      expect(result.reason, 'invalidStructure');
    });
  });

  // ── PA-1A · 步骤 9：日程读侧 `estimatedMinutes` 收敛（设计第三章 §7
  //    「ScheduleStore 形状校验不因缺字段判损坏」+ §3.2 读侧口径）。
  group('ScheduleStore · estimatedMinutes 读侧收敛（PA-1A）', () {
    Map<String, dynamic> baseEvent() => <String, dynamic>{
      'id': 's1',
      'title': '评审会',
      'startDate': '2026-12-13',
      'startTime': '15:00',
      'endDate': null,
      'endTime': null,
      'location': null,
      'note': '',
      'repeat': null,
      'reminder': null,
      'linkedTodoId': null,
      'linkedExpiryId': null,
      'createdAt': 1,
      'updatedAt': 2,
      'source': 'manual',
      'lastRemindedAtMs': null,
    };

    /// 盘上塞一份 **version: 1** 的日程信封（PA-1A 不递版本）。
    FakeRawStore diskWith(Map<String, dynamic> event) {
      final raw = FakeRawStore();
      raw.seed(
        ScheduleStore.scheduleKey,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'events': <dynamic>[event],
          'updatedAt': 123,
        }),
      );
      return raw;
    }

    test('缺 estimatedMinutes 键的旧 Map → 不判损坏、条目保留、收敛 null', () async {
      final store = ScheduleStore(rawStore: diskWith(baseEvent()));

      final result = await store.loadState();

      expect(result.state, 'ok', reason: '缺新字段的旧数据不是损坏');
      expect(result.events, hasLength(1), reason: '不静默丢条目');
      final event = result.events.single;
      expect(event.id, 's1');
      expect(event.title, '评审会');
      expect(event.startDate, '2026-12-13');
      expect(event.startTime, '15:00');
      expect(
        event.estimatedMinutes,
        isNull,
        reason: '缺键 = 未填，不伪装默认值（不写 0 / 30 之类占位）',
      );
      expect(ScheduleStore.scheduleVersion, 1, reason: '加可空字段无形状破坏，不递版本');
      final events = result.envelope!['events'] as List<dynamic>;
      final envelopeEvent = events.single as Map<String, dynamic>;
      expect(envelopeEvent['estimatedMinutes'], isNull);
      expect(
        envelopeEvent.containsKey('estimatedMinutes'),
        isTrue,
        reason: '内存归一化后信封带该键（下次正常保存惰性落盘）',
      );
    });

    test('含 estimatedMinutes 的 Map → 值如实读出、写回信封', () async {
      final store = ScheduleStore(
        rawStore: diskWith(baseEvent()..['estimatedMinutes'] = 45),
      );

      final result = await store.loadState();

      expect(result.state, 'ok');
      expect(result.events.single.estimatedMinutes, 45);
      final events = result.envelope!['events'] as List<dynamic>;
      final envelopeEvent = events.single as Map<String, dynamic>;
      expect(envelopeEvent['estimatedMinutes'], 45);
    });

    test('非法 estimatedMinutes（非 int / 越界 / 非 5 步进）→ 收敛 null、不判损坏', () async {
      for (final bad in <Object>['45', 45.5, 0, 3, -5, 33, 485]) {
        final store = ScheduleStore(
          rawStore: diskWith(baseEvent()..['estimatedMinutes'] = bad),
        );

        final result = await store.loadState();

        expect(result.state, 'ok', reason: '非法历史值 $bad 不是损坏（收敛 null 即可）');
        expect(result.events, hasLength(1), reason: '非法值 $bad 不丢条目');
        expect(
          result.events.single.estimatedMinutes,
          isNull,
          reason: '非法值 $bad → null（5–480、步进 5 之外一律未填）',
        );
      }
    });

    test('身份字段口径不变：缺 id → 仍判损坏（不因新字段放宽）', () async {
      final event = baseEvent()..remove('id');
      final store = ScheduleStore(rawStore: diskWith(event));

      final result = await store.loadState();

      expect(result.state, 'corrupted');
      expect(result.events, isEmpty);
    });
  });
}
