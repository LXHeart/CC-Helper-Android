// ============================================================================
// test/storage/scheduled_task_store_test.dart —— P1-C · PA-2B 步骤 1
// 定时任务独立键存储（独立信封 · 五态读盘 · 落盘不含 nextRunAt · 会话草稿）
// ----------------------------------------------------------------------------
// 依据：docs/development/personal-agent-2026-12-10/workorders/PA-2B.md
//       §2「新增」表（`ScheduledTaskStore`）、§3 步骤 1、§4 测试行 1、
//       §2「命名口径」（键字符串值不变、负载键 / 槽名驼峰）；
//       设计 docs/android/requirements/personal-agent-design-2026-12-10.md
//       第四章 §3.1（`nextRunAt` 读侧投影不落盘 :559）、§3.3（草稿不落库 :582）、
//       §7（存储键 :639）；总则「不说谎」与信封读盘纪律。
//
// 【覆盖】
//   S1 键与版本：字符串值 `shelf-life-manager-v1_scheduled_tasks` 不变；
//      `StorageKeys.scheduledTasks` 与 `ScheduledTaskStore.key` 同一处真相。
//   S2 读侧五态：`empty` / `ok` / `corrupted` / `badVersion` / `ioError`；
//      条目级损坏（身份字段 / 触发规则 / status 集外 / 重复 id）→ 整份损坏；
//      读抛异常 → `ioError`（不伪装成 empty）。
//   S3 落盘往返：逐字段相等；盘上信封 = `{version, tasks, updatedAt}`；
//      **`nextRunAt` 不在盘上、不在读出的信封里**（读侧投影）；「从未执行」
//      写显式 null；已消费水位 `consumedThrough` 落盘往返（评审 C4），盘上
//      没有这个键的存量记录照常解码。
//   S4 写纪律：`mutate` 读失败一律不写（不整份覆盖坏档）；`fn` 返回 null →
//      `notFound`；`fn` 抛异常 / 写失败 → `saveFailed`；`onChanged` 只在真写
//      成功后发一次。
//   S5 损坏留副本：坏档原样留在盘上（不删、不改），读与写都不静默清空。
//   S6 会话草稿：进程内内存、`setDraft` 不产生盘上键；删 / 清各自生效；
//      `clear()` 一并作废草稿。
//   S7 `clear()`：只删任务键；清空 journal 在途 → 不删、不谎报成功。
//   S8 `exportEnvelope`：与存储信封同构（供步骤 3 的 `exportBackup` 直接挂键）。
//
// 【夹具】沿用 `test/support/fake_raw_store.dart` 的 `FakeRawStore`；
//   「读抛异常」用例派生一个会抛的替身（不改共享夹具，手法同
//   `daily_plan_store_test.dart`）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/scheduled_task/scheduled_task.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/scheduled_task_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

const String _key = StorageKeys.scheduledTasks;

/// 固定时钟（`updatedAt` 的可断言值）。
const int _fixedMs = 1700000500000;

DateTime _fixedNow() => DateTime.fromMillisecondsSinceEpoch(_fixedMs);

/// 一条合法任务（`weekly` 周一 09:00，`remind` 动作）。
ScheduledTaskRecord _task({
  String id = 'st1700000000000n0',
  String title = '提醒我交物业费',
  String status = scheduledTaskStatusActive,
}) => ScheduledTaskRecord.newTask(
  id: id,
  title: title,
  trigger: const ScheduledTaskTrigger(
    repeat: scheduledTaskRepeatWeekly,
    time: '09:00',
    weekday: 1,
  ),
  action: const <String, dynamic>{'title': '交物业费', 'body': '今天是最后一天'},
  status: status,
  nowMs: 1700000000000,
);

Map<String, dynamic> _taskMap({
  String id = 'st1700000000000n0',
  String title = '提醒我交物业费',
}) => _task(id: id, title: title).toMap();

String _envelopeJson(
  List<Map<String, dynamic>> tasks, {
  int version = kScheduledTaskVersion,
  int updatedAt = 0,
}) => jsonEncode(<String, dynamic>{
  'version': version,
  'tasks': tasks,
  'updatedAt': updatedAt,
});

ScheduledTaskStore _store(FakeRawStore raw) =>
    ScheduledTaskStore(rawStore: raw);

/// 读就抛异常的替身（真实文件后端不会抛，但读抛异常不等于键不存在）。
class _ThrowingRawStore extends FakeRawStore {
  @override
  Future<RawRead> read(String key) async {
    throw StateError('read boom');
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

  group('S1 键与版本', () {
    test('键字符串值不变（字符串值不是负载键名，census 不读它）', () {
      expect(
        StorageKeys.scheduledTasks,
        'shelf-life-manager-v1_scheduled_tasks',
      );
      expect(ScheduledTaskStore.key, StorageKeys.scheduledTasks);
      expect(kScheduledTaskVersion, 1);
      expect(ScheduledTaskStore.version, kScheduledTaskVersion);
    });

    test('空信封是合法空态（version + 空 tasks + updatedAt）', () {
      expect(ScheduledTaskStore.emptyEnvelope(), <String, dynamic>{
        'version': 1,
        'tasks': <dynamic>[],
        'updatedAt': 0,
      });
    });
  });

  group('S2 读侧五态', () {
    test('空盘 → empty（合法空态，不是错误态）', () async {
      final raw = FakeRawStore();
      final read = await _store(raw).loadState();
      expect(read.state, 'empty');
      expect(read.tasks, isEmpty);
      expect(read.envelope, ScheduledTaskStore.emptyEnvelope());
      expect(ScheduledTaskStore.isReadError(read.state), isFalse);
    });

    test('合法信封 → ok（字段解出来）', () async {
      final raw = FakeRawStore()
        ..seed(_key, _envelopeJson(<Map<String, dynamic>>[_taskMap()]));
      final read = await _store(raw).loadState();
      expect(read.state, 'ok');
      expect(ScheduledTaskStore.isReadError(read.state), isFalse);
      expect(read.tasks, hasLength(1));
      final task = read.tasks.single;
      expect(task.id, 'st1700000000000n0');
      expect(task.title, '提醒我交物业费');
      expect(task.trigger.repeat, scheduledTaskRepeatWeekly);
      expect(task.trigger.weekday, 1);
      expect(task.trigger.time, '09:00');
      expect(task.status, scheduledTaskStatusActive);
      expect(task.action['body'], '今天是最后一天');
    });

    test('非法 JSON / tasks 不是数组 → corrupted', () async {
      final badJson = FakeRawStore()..seed(_key, '{ 这不是合法 JSON');
      final readJson = await _store(badJson).loadState();
      expect(readJson.state, 'corrupted');
      expect(ScheduledTaskStore.isReadError(readJson.state), isTrue);

      final badShape = FakeRawStore()
        ..seed(_key, jsonEncode(<String, dynamic>{'version': 1, 'tasks': 7}));
      expect((await _store(badShape).loadState()).state, 'corrupted');
    });

    test('版本不认识 → badVersion（不猜形状）', () async {
      final raw = FakeRawStore()
        ..seed(
          _key,
          _envelopeJson(<Map<String, dynamic>>[
            _taskMap(),
          ], version: kScheduledTaskVersion + 98),
        );
      final read = await _store(raw).loadState();
      expect(read.state, 'badVersion');
      expect(read.tasks, isEmpty);
      expect(ScheduledTaskStore.isReadError(read.state), isTrue);
    });

    test('条目级损坏 → 整份 corrupted（静默丢条目 = 损坏）', () async {
      final brokenTasks = <Map<String, dynamic>>[
        // 缺 id
        _taskMap()..remove('id'),
        // 空标题
        _taskMap()..['title'] = '',
        // 触发规则结构不对
        _taskMap()..['trigger'] = 'weekly',
        // 触发规则「有值但不合法」
        _taskMap()
          ..['trigger'] = <String, dynamic>{
            'repeat': 'hourly',
            'time': '09:00',
          },
        // status 集外
        _taskMap()..['status'] = 'archived',
      ];
      for (final broken in brokenTasks) {
        final raw = FakeRawStore()
          ..seed(_key, _envelopeJson(<Map<String, dynamic>>[broken]));
        final read = await _store(raw).loadState();
        expect(read.state, 'corrupted', reason: '应判损坏：$broken');
        expect(read.tasks, isEmpty);
      }

      // 重复 id 也是损坏（同一份信封里两条同 id）。
      final dup = FakeRawStore()
        ..seed(
          _key,
          _envelopeJson(<Map<String, dynamic>>[
            _taskMap(id: 'st1n0'),
            _taskMap(id: 'st1n0', title: '另一条'),
          ]),
        );
      expect((await _store(dup).loadState()).state, 'corrupted');
    });

    test('IO 错误 → ioError（不伪装成 empty）', () async {
      final raw = FakeRawStore()..failReadKeys.add(_key);
      final read = await _store(raw).loadState();
      expect(read.state, 'ioError');
      expect(read.tasks, isEmpty);
      expect(ScheduledTaskStore.isReadError(read.state), isTrue);
    });

    test('读抛异常 → ioError（异常不等于键不存在）', () async {
      final read = await _store(_ThrowingRawStore()).loadState();
      expect(read.state, 'ioError');
      expect(ScheduledTaskStore.isReadError(read.state), isTrue);
    });

    test('缺口不是损坏（weekly 缺 weekday 照常可读）', () async {
      final raw = FakeRawStore()
        ..seed(
          _key,
          _envelopeJson(<Map<String, dynamic>>[
            _taskMap()
              ..['trigger'] = <String, dynamic>{
                'repeat': 'weekly',
                'time': '09:00',
              },
          ]),
        );
      final read = await _store(raw).loadState();
      expect(read.state, 'ok');
      expect(read.tasks.single.trigger.weekday, isNull);
      expect(
        read.tasks.single.trigger.errorCode,
        scheduledTaskErrorWeekdayRequired,
      );
    });
  });

  group('S3 落盘往返（nextRunAt 不落盘）', () {
    test('逐字段相等；盘上信封 = {version, tasks, updatedAt}', () async {
      final raw = FakeRawStore();
      final store = _store(raw);
      final record = _task().copyWith(
        lastRunAt: 1700000400000,
        lastResult: scheduledTaskResultFailed,
        lastError: '提醒写盘失败',
        missedCount: 2,
      );
      final result = await store.mutate(
        (tasks) => <ScheduledTaskRecord>[...tasks, record],
      );
      expect(result['ok'], isTrue);
      expect(result['reason'], '');

      final onDisk =
          jsonDecode(raw.disk[_key]! as String) as Map<String, dynamic>;
      expect(onDisk['version'], kScheduledTaskVersion);
      expect(onDisk['updatedAt'], _fixedMs, reason: '写入时刻取注入时钟');
      final tasksOnDisk = onDisk['tasks']! as List<dynamic>;
      expect(tasksOnDisk, hasLength(1));
      final mapOnDisk = tasksOnDisk.single as Map<String, dynamic>;
      expect(mapOnDisk.containsKey('nextRunAt'), isFalse, reason: '读侧投影不落盘');
      expect(mapOnDisk.keys.toSet(), <String>{
        'id',
        'title',
        'trigger',
        'actionKind',
        'action',
        'status',
        'createdAt',
        'updatedAt',
        'lastRunAt',
        'lastResult',
        'lastError',
        'missedCount',
        // PA-2B 评审 C4：已消费水位与 updatedAt 拆开后的新增键（可空）。
        'consumedThrough',
      });

      final read = await store.loadState();
      expect(read.state, 'ok');
      final back = read.tasks.single;
      expect(back.id, record.id);
      expect(back.title, record.title);
      expect(back.trigger, record.trigger);
      expect(back.actionKind, record.actionKind);
      expect(back.action, record.action);
      expect(back.status, record.status);
      expect(back.createdAt, record.createdAt);
      expect(back.updatedAt, record.updatedAt);
      expect(back.lastRunAt, record.lastRunAt);
      expect(back.lastResult, record.lastResult);
      expect(back.lastError, record.lastError);
      expect(back.missedCount, record.missedCount);
      expect(back.consumedThrough, record.consumedThrough);
    });

    test('盘上没有 consumedThrough 键（存量记录）→ 照常解码、水位为 null', () async {
      // 本键是 PA-2B 评审 C4 之后加的：加键之前写下的记录不能被判成损坏。
      final map = _taskMap()..remove('consumedThrough');
      expect(map.containsKey('consumedThrough'), isFalse);
      final raw = FakeRawStore()
        ..seed(_key, _envelopeJson(<Map<String, dynamic>>[map]));
      final read = await _store(raw).loadState();
      expect(read.state, 'ok');
      final back = read.tasks.single;
      expect(back.id, 'st1700000000000n0');
      expect(back.consumedThrough, isNull);
      // 存量记录的水位按回退口径算：max(lastRunAt ?? createdAt, updatedAt)。
      expect(back.consumedThroughMs, back.updatedAt);
    });

    test('盘上带着 nextRunAt → 解出来的信封也不写它', () async {
      final map = _taskMap()..['nextRunAt'] = 1700000600000;
      final raw = FakeRawStore()
        ..seed(_key, _envelopeJson(<Map<String, dynamic>>[map]));
      final read = await _store(raw).loadState();
      expect(read.state, 'ok');
      final envelopeTasks = read.envelope!['tasks']! as List<dynamic>;
      final taskMap = envelopeTasks.single as Map<String, dynamic>;
      expect(taskMap.containsKey('nextRunAt'), isFalse);
      expect(taskMap['id'], 'st1700000000000n0');
    });

    test('「从未执行」写显式 null（不伪装 0 / 空串）', () async {
      final raw = FakeRawStore();
      final store = _store(raw);
      await store.mutate((tasks) => <ScheduledTaskRecord>[_task()]);
      final onDisk =
          jsonDecode(raw.disk[_key]! as String) as Map<String, dynamic>;
      final mapOnDisk =
          (onDisk['tasks']! as List<dynamic>).single as Map<String, dynamic>;
      expect(mapOnDisk.containsKey('lastRunAt'), isTrue);
      expect(mapOnDisk['lastRunAt'], isNull);
      expect(mapOnDisk['lastResult'], isNull);
      expect(mapOnDisk['lastError'], isNull);
      expect(mapOnDisk['missedCount'], 0);
    });

    test('mutate 在多条之间按传入顺序落盘', () async {
      final raw = FakeRawStore();
      final store = _store(raw);
      await store.mutate((tasks) => <ScheduledTaskRecord>[_task(id: 'st1n0')]);
      await store.mutate(
        (tasks) => <ScheduledTaskRecord>[...tasks, _task(id: 'st2n0')],
      );
      final read = await store.loadState();
      expect(read.tasks.map((ScheduledTaskRecord t) => t.id).toList(), <String>[
        'st1n0',
        'st2n0',
      ]);
    });
  });

  group('S4 写纪律', () {
    test('读失败 → readFailed 且不写盘（不整份覆盖坏档）', () async {
      final raw = FakeRawStore()..seed(_key, '{ 坏档');
      final store = _store(raw);
      final result = await store.mutate(
        (tasks) => <ScheduledTaskRecord>[_task()],
      );
      expect(result['ok'], isFalse);
      expect(result['reason'], 'readFailed');
      expect(raw.writeLog, isEmpty);
      expect(raw.disk[_key], '{ 坏档');
    });

    test('fn 返回 null → notFound（本次不写）', () async {
      final raw = FakeRawStore()
        ..seed(_key, _envelopeJson(<Map<String, dynamic>>[_taskMap()]));
      final result = await _store(raw).mutate((tasks) => null);
      expect(result['ok'], isFalse);
      expect(result['reason'], 'notFound');
      expect(raw.writeLog, isEmpty);
    });

    test('fn 抛异常 → saveFailed（不谎报成功）', () async {
      final raw = FakeRawStore();
      final result = await _store(raw)
          .mutate((tasks) => throw StateError('boom'));
      expect(result['ok'], isFalse);
      expect(result['reason'], 'saveFailed');
      expect(raw.writeLog, isEmpty);
    });

    test('写失败 → saveFailed，且不发变更信号', () async {
      final raw = FakeRawStore()..failWriteKeys.add(_key);
      final store = _store(raw);
      var changed = 0;
      store.onChanged = () => changed++;
      final result = await store.mutate(
        (tasks) => <ScheduledTaskRecord>[_task()],
      );
      expect(result['ok'], isFalse);
      expect(result['reason'], 'saveFailed');
      expect(changed, 0);
    });

    test('真写成功才发一次变更信号（失败那次不发）', () async {
      final raw = FakeRawStore();
      final store = _store(raw);
      var changed = 0;
      store.onChanged = () => changed++;

      await store.mutate((tasks) => <ScheduledTaskRecord>[_task()]);
      expect(changed, 1);

      raw.failWriteKeys.add(_key);
      await store.mutate(
        (tasks) => <ScheduledTaskRecord>[...tasks, _task(id: 'st2n0')],
      );
      expect(changed, 1, reason: '写失败不发');
    });
  });

  group('S5 损坏留副本（不静默清空）', () {
    test('坏档原样留在盘上：读不删、写不覆盖', () async {
      const broken = '{ 这不是合法 JSON';
      final raw = FakeRawStore()..seed(_key, broken);
      final store = _store(raw);
      var changed = 0;
      store.onChanged = () => changed++;

      final read = await store.loadState();
      expect(read.state, 'corrupted');
      expect(raw.disk[_key], broken);
      expect(raw.removeLog, isEmpty);

      final result = await store.mutate(
        (tasks) => <ScheduledTaskRecord>[_task()],
      );
      expect(result['reason'], 'readFailed');
      expect(raw.disk[_key], broken);
      expect(raw.writeLog, isEmpty);
      expect(changed, 0);
    });
  });

  group('S6 会话草稿（进程内内存、不落盘）', () {
    test('setDraft 不产生盘上键、不写盘；取值 / 删 / 清各自生效', () {
      final raw = FakeRawStore();
      final store = _store(raw);

      store.setDraft('create', <String, dynamic>{'title': '交物业费'});
      expect(store.getDraft('create'), <String, dynamic>{'title': '交物业费'});
      expect(raw.disk, isEmpty, reason: '草稿不落盘');
      expect(raw.writeLog, isEmpty);

      store.setDraft('create', <String, dynamic>{'title': '改过的草稿'});
      expect(store.getDraft('create'), <String, dynamic>{'title': '改过的草稿'});

      store.deleteDraft('create');
      expect(store.getDraft('create'), isNull);

      store.setDraft('a', 1);
      store.setDraft('b', 2);
      store.clearDrafts();
      expect(store.getDraft('a'), isNull);
      expect(store.getDraft('b'), isNull);
      expect(raw.disk, isEmpty);
    });

    test('两个 Store 实例的草稿互不可见（进程内、不进存储）', () {
      final raw = FakeRawStore();
      final a = _store(raw);
      final b = _store(raw);
      a.setDraft('create', 'draft-a');
      expect(b.getDraft('create'), isNull);
    });
  });

  group('S7 clear()', () {
    test('只删任务键、清空草稿、发一次变更信号', () async {
      final raw = FakeRawStore()
        ..seed(_key, _envelopeJson(<Map<String, dynamic>>[_taskMap()]));
      final store = _store(raw);
      var changed = 0;
      store.onChanged = () => changed++;
      store.setDraft('create', 'draft');

      expect(await store.clear(), isTrue);
      expect(raw.has(_key), isFalse);
      expect(store.getDraft('create'), isNull);
      expect(changed, 1);
    });

    test('清空 journal 在途 → 不删、返回 false（不谎报成功）', () async {
      final raw = FakeRawStore()
        ..seed(_key, _envelopeJson(<Map<String, dynamic>>[_taskMap()]))
        ..seed(StorageKeys.clearUndo, '{"version":8,"entries":[]}');
      final store = _store(raw);
      var changed = 0;
      store.onChanged = () => changed++;

      expect(await store.clear(), isFalse);
      expect(raw.has(_key), isTrue);
      expect(changed, 0);
    });

    test('删除失败 → false、不发变更信号', () async {
      final raw = FakeRawStore()
        ..seed(_key, _envelopeJson(<Map<String, dynamic>>[_taskMap()]));
      raw.failRemoveKeys.add(_key);
      final store = _store(raw);
      var changed = 0;
      store.onChanged = () => changed++;

      expect(await store.clear(), isFalse);
      expect(raw.has(_key), isTrue);
      expect(changed, 0);
    });
  });

  group('S8 exportEnvelope（步骤 3 的备份挂键形状）', () {
    test('与存储信封同构、任务内容一致、不含 nextRunAt', () {
      final record = _task();
      final envelope = ScheduledTaskStore.exportEnvelope(<ScheduledTaskRecord>[
        record,
      ], updatedAt: 1700000500000);
      expect(envelope['version'], kScheduledTaskVersion);
      expect(envelope['updatedAt'], 1700000500000);
      final tasks = envelope['tasks']! as List<dynamic>;
      expect(tasks, hasLength(1));
      final map = tasks.single as Map<String, dynamic>;
      expect(map, record.toMap());
      expect(map.containsKey('nextRunAt'), isFalse);
    });

    test('空列表导出仍是合法信封（不是 null / 缺席）', () {
      final envelope = ScheduledTaskStore.exportEnvelope(
        const <ScheduledTaskRecord>[],
        updatedAt: 0,
      );
      expect(envelope['tasks'], isEmpty);
      expect(envelope['version'], kScheduledTaskVersion);
    });
  });
}
