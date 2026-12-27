import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:cc_helper_app/agent/commands/schedule_commands.dart';
import 'package:cc_helper_app/agent/commands/todo_commands.dart';
import 'package:cc_helper_app/agent/persisted_data.dart'
    show PersistedExpiryRepository, buildPersistedToolServices;
import 'package:cc_helper_app/agent/tools/notes_tools.dart' show formatStamp;
import 'package:cc_helper_app/agent/tools/scheduled_task_tools.dart'
    show scheduledTaskLastResultLabel, scheduledTaskReasonText;
import 'package:cc_helper_app/data_center/data_center_controller.dart'
    show noteRow;
import 'package:cc_helper_app/notify/publish_gate.dart' show TodoPublishGate;
import 'package:cc_helper_app/notify/alert_storage_adapter.dart';
import 'package:cc_helper_app/notify/background_scan.dart'
    show writeAckToService, compensateAckFailure;
import 'package:cc_helper_app/notify/scheduled_task_engine.dart';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/cross_domain.dart';
import 'package:cc_helper_app/core_logic/alerts/alerts.dart' show alertsScanAll;
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/notify/missed_reminders.dart'
    show missedTodoReminders, MissedReason;
import 'package:cc_helper_app/notify/recovery_reconciler.dart';
import 'package:cc_helper_app/notify/reminder_commander.dart';
import 'package:cc_helper_app/notify/reminder_engine.dart';
import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/notify/schedule_reminder.dart'
    show ScheduleReminderSync;
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart';
import 'package:cc_helper_app/notify/todo_complete_action.dart';
import 'package:cc_helper_app/notify/todo_reminder_publisher.dart'
    show resetSharedTodoNotifyMaintenanceForTest, TodoReminderPublishRequest;
import 'package:cc_helper_app/settings/data_ops.dart'
    show ChatArchivesRestoreHandler;
import 'package:cc_helper_app/settings/notification_permission.dart'
    show NotificationPermissionState;
import 'package:cc_helper_app/storage/change_signal.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/file_raw_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/restore_snapshot.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/storage/storage_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../notify/notify_fakes.dart' show FakeNotifyGateway;
import '../notify/reminder_engine_fakes.dart'
    show FakeTodoAlarmGateway, FakeTodoReminderPublisher;
import '../support/fake_raw_store.dart';

const _pa2bKeys = <String>{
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
  'personalMemory',
  'preferences',
  'weeklySummaries',
  'notes',
  'habits',
  'chat',
  'schedule',
  'sleep',
  'ledgerBudget',
  'scheduledTasks',
};

const _stageOneKeys = <String>{..._pa2bKeys, 'crossDomainLinks'};
const _keys = <String>{..._stageOneKeys, 'chat.archives'};

const _link = CrossDomainLink(
  id: 'cd-expiry_todo-i-2030-01-01',
  rule: CrossDomainRule.expiryTodo,
  status: CrossDomainLinkStatus.suggested,
  sourceId: 'i',
  sourceName: '测试物品',
  detail: '测试到期日',
  dateKey: '2029-12-31',
  createdAtMs: 1,
);

Map<String, dynamic> _envelope(String field, List<dynamic> rows) =>
    <String, dynamic>{'version': 1, field: rows, 'updatedAt': 9};

Map<String, dynamic> _entry(int index) => <String, dynamic>{
  'id': 'c$index',
  'role': 'user',
  'text': '消息 $index',
  'createdAt': index,
};

Map<String, dynamic> _backup() => <String, dynamic>{
  'schemaVersion': 5,
  'exportedAt': '2030-01-01T00:00:00.000Z',
  'threshold': 15,
  'notify': false,
  'dnd': true,
  'analytics': false,
  'categories': <dynamic>[
    <String, dynamic>{'id': 'cat', 'name': '测试分类'},
  ],
  'items': <dynamic>[
    <String, dynamic>{'id': 'i', 'name': '测试物品', 'cat': 'cat'},
  ],
  'weights': <dynamic>[
    <String, dynamic>{
      'id': 'w',
      'date': '2020-01-01',
      'createdAt': 1,
      'weightG': 60000,
      'unit': 'kg',
    },
  ],
  'weightSettings': <String, dynamic>{
    ...coreDefaultWeightSettings,
    'heightCm': 170,
  },
  'ledgerEntries': <dynamic>[
    <String, dynamic>{
      'id': 'l',
      'type': 'expense',
      'amountFen': 123,
      'createdAt': 1,
      'date': '2020-01-01',
    },
  ],
  'todo': <String, dynamic>{
    'version': 4,
    'tasks': <dynamic>[
      <String, dynamic>{'id': 't', 'title': '测试待办', 'createdAt': 1},
    ],
    'updatedAt': 9,
  },
  'personalMemory': _envelope('items', <dynamic>[
    <String, dynamic>{
      'id': 'm',
      'title': '标签',
      'content': '测试事实',
      'enabled': false,
      'createdAt': 1,
      'updatedAt': 2,
      'revision': 1,
      'source': 'conversation',
      'sourceRef': 'source-test-1',
      'privacy': 'private',
      'allowedUses': ['scheduleSuggestion','backgroundReview','proactiveChat'],
      'expiresAt': 1893456000000,
    },
  ]),
  'preferences': _envelope('items', <dynamic>[
    <String, dynamic>{
      'id': 'p',
      'title': '偏好',
      'content': '测试偏好',
      'category': 'other',
      'status': 'pending',
      'source': 'manual',
      'sourceDetail': '测试来源',
      'createdAt': 1,
      'updatedAt': 2,
      'revision': 1,
    },
  ]),
  'weeklySummaries': _envelope('items', <dynamic>[
    <String, dynamic>{
      'weekStart': '2026-12-14',
      'lines': <String>['测试摘要'],
      'generatedAt': 1,
    },
  ]),
  'notes': _envelope('notes', <dynamic>[
    <String, dynamic>{'id': 'n', 'body': '测试笔记'},
    <String, dynamic>{'id': 'n2', 'body': '另一条测试笔记'},
  ]),
  'habits': <String, dynamic>{
    ..._envelope('habits', <dynamic>[
      <String, dynamic>{
        'id': 'h',
        'name': '测试习惯',
        'createdAtLocalDay': '2026-01-01',
      },
    ]),
    'checkins': <dynamic>[
      <String, dynamic>{'habitId': 'h', 'dateKey': '2026-01-01'},
    ],
  },
  'chat': _envelope('entries', <dynamic>[_entry(1)]),
  'schedule': _envelope('events', <dynamic>[
    <String, dynamic>{'id': 's', 'title': '测试日程', 'startDate': '2026-01-01'},
  ]),
  'sleep': _envelope('records', <dynamic>[
    <String, dynamic>{
      'id': 'z',
      'date': '2026-01-01',
      'bedtime': '23:00',
      'wakeTime': '07:00',
      'minutes': 480,
    },
  ]),
  'ledgerBudget': <String, dynamic>{
    ..._envelope('budgets', <dynamic>[
      <String, dynamic>{'monthKey': '2026-01', 'amountCents': 1000},
    ]),
    'subscriptions': <dynamic>[
      <String, dynamic>{
        'id': 'sub',
        'name': '测试订阅',
        'amountCents': 999,
        'categoryId': 'entertainment',
        'period': 'monthly',
        'dayOfMonth': 5,
        'startMonthKey': '2026-01',
        'active': true,
      },
    ],
    'bills': <dynamic>[
      <String, dynamic>{
        'id': 'bill',
        'subscriptionId': 'sub',
        'monthKey': '2026-01',
        'dueDateKey': '2026-01-05',
        'amountCents': 999,
        'status': 'pending',
      },
    ],
  },
  'scheduledTasks': _envelope('tasks', <dynamic>[
    <String, dynamic>{
      'id': 'st',
      'title': '测试提醒',
      'status': 'active',
      'trigger': <String, dynamic>{'repeat': 'daily', 'time': '09:00'},
      'actionKind': 'remind',
      'action': <String, dynamic>{'body': '测试'},
      'createdAt': 1,
      'updatedAt': 2,
      'consumedThrough': 100,
    },
  ]),
};

// 保留段一的 23 键包，另用含归档话题的完整包覆盖冷启动重导。
Map<String, dynamic> _stageOneBackup() => <String, dynamic>{
  ..._backup(),
  'crossDomainLinks': <dynamic>[
    _link.copyWith(status: CrossDomainLinkStatus.dismissed).toJson(),
  ],
};

Map<String, dynamic> _fullBackup() => <String, dynamic>{
  ..._stageOneBackup(),
  'chat.archives': <String, dynamic>{
    'version': 1,
    'archives': <dynamic>[
      <String, dynamic>{
        'id': 'a1',
        'title': '归档一',
        'updatedAt': 8,
        'entries': <dynamic>[_entry(7), _entry(8)],
      },
    ],
    'index': <String, dynamic>{
      'version': 1,
      'sessions': <dynamic>[
        <String, dynamic>{
          'id': 'a1',
          'title': '归档一',
          'createdAt': 7,
          'updatedAt': 8,
          'messageCount': 2,
        },
      ],
      'updatedAt': 9,
    },
  },
};

StorageService _service(RawStore store) {
  final queue = SerialWriteQueue();
  return StorageService(
    rawStore: store,
    queue: queue,
    todoStore: TodoStore(rawStore: store, queue: queue),
  );
}

Map<String, dynamic> _read(FakeRawStore store, String key) =>
    jsonDecode(store.disk[key]! as String) as Map<String, dynamic>;

// 不用预检条数当作往返证据。按造数时各域的业务字段投影，允许读侧补默认字段。
void _expectBusinessValues(Map<String, dynamic> actual) {
  final expected = _backup();
  // todoNormTask 将输入毫秒转为 UTC 时间戳，按规范化结果逐字比对。
  expected['todo']['tasks'][0]['createdAt'] = '1970-01-01T00:00:00.001Z';
  for (final key in restoreStoreKeys.keys) {
    final source = expected[key] as Map<String, dynamic>;
    final saved = actual[key] as Map<String, dynamic>;
    expect(saved['version'], source['version'], reason: key);
    expect(saved['updatedAt'], 9, reason: key);
    for (final field in source.keys.where((name) => source[name] is List)) {
      final rows = (saved[field] as List<dynamic>).cast<Map<String, dynamic>>();
      final originals = (source[field] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(rows.length, originals.length, reason: '$key.$field');
      for (final (i, row) in originals.indexed) {
        for (final entry in row.entries) {
          expect(
            rows[i][entry.key],
            entry.value,
            reason: '$key.$field[$i].${entry.key}',
          );
        }
      }
    }
  }
  expect(actual['chat']['entries'], [_entry(1)], reason: '活动对话只允许重新生成信封时间');
  final todo = actual['todo']['tasks'][0] as Map<String, dynamic>;
  expect(todo['postponeCount'], 0);
  expect(todo['reminder'], isNull);
  final task = actual['scheduledTasks']['tasks'][0] as Map<String, dynamic>;
  expect(task['consumedThrough'], 100);
  expect(task.containsKey('nextRunAt'), isFalse);
  expect((actual['scheduledTasks'] as Map<String, dynamic>).keys.toSet(), {
    'version',
    'tasks',
    'updatedAt',
  });
}

Map<String, dynamic> _independentDisk(FakeRawStore store) => {
  'chat': _read(store, StorageKeys.chat),
  for (final pair in restoreStoreKeys.entries)
    pair.key: _read(store, pair.value),
};

void _expectUnchanged(FakeRawStore store, Map<String, Object> before) {
  expect(store.disk.keys.toSet(), before.keys.toSet());
  for (final entry in before.entries) {
    expect(store.disk[entry.key], entry.value, reason: entry.key);
  }
  expect(store.writeLog, isNot(contains(StorageKeys.clearUndo)));
  expect(store.removeLog, isNot(contains(StorageKeys.clearUndo)));
}

// 只传路径与端口，使持锁方、后台装载方使用各自 isolate 的真实全局主库。
Future<void> _holdDirectory((String, SendPort) args) async {
  final release = ReceivePort();
  try {
    await FileRawStore(Directory(args.$1)).transaction(() async {
      args.$2.send(release.sendPort);
      await release.first;
    });
  } finally {
    release.close();
  }
}

Future<void> _backgroundAlerts((String, SendPort, String) args) async {
  final service = _service(FileRawStore(Directory(args.$1)));
  final read = await service.load();
  if (!read.writable) throw StateError('后台未能装载');
  final resume = ReceivePort();
  args.$2.send(resume.sendPort);
  await resume.first;
  resume.close();
  if (args.$3 == 'scan') {
    coreNow = () => DateTime(2030, 5, 8, 12);
    final result = await alertsScanAll(
      StorageAlertStorage(service, background: true),
    );
    args.$2.send(result.ok);
  } else if (args.$3 == 'bits') {
    final ok = await StorageAlertStorage(service, background: true)
        .commitInternal(() async {
          final row = (getDB()!['items'] as List).single;
          row['alerted'] = 'T7|3';
          row['handledAt'] = 500;
          return true;
        });
    args.$2.send(ok);
  } else {
    final ok = await writeAckToService(service, 'old');
    if (!ok) await compensateAckFailure(service, 'old');
    args.$2.send(ok);
  }
}

class _PauseScheduleFiles extends FileRawStore {
  _PauseScheduleFiles(super.directory, this.beforeClaim);
  final bool beforeClaim;
  final paused = Completer<void>();
  final resume = Completer<void>();
  int calls = 0;

  @override
  Future<T> transaction<T>(Future<T> Function() action) async {
    // 第一次是命令预读，第二次是整笔读改写。允许前台恢复先于第二次取得目录锁。
    calls++;
    if (beforeClaim && calls == 2) {
      paused.complete();
      await resume.future;
    }
    return super.transaction(action);
  }

  @override
  Future<bool> write(String key, Object value) async {
    if (!beforeClaim && key == StorageKeys.schedule && !paused.isCompleted) {
      paused.complete();
      await resume.future;
    }
    return super.write(key, value);
  }
}

class _SnapshotReadFiles extends FileRawStore {
  _SnapshotReadFiles(super.directory);
  bool unreadable = false;

  @override
  Future<RawRead> read(String key) {
    if (unreadable && key == RestoreSnapshot.key) {
      return Future.value(const RawRead(RawReadState.ioError));
    }
    return super.read(key);
  }
}

class _FailedRollbackFiles extends FileRawStore {
  _FailedRollbackFiles(super.directory);

  @override
  Future<bool> write(String key, Object value) =>
      key == StorageKeys.notes ? Future.value(false) : super.write(key, value);

  @override
  Future<bool> remove(String key) =>
      key == StorageKeys.todo ? Future.value(false) : super.remove(key);
}

class _RetireLog implements TodoCompleteNotifications {
  final retired = <String>[];
  @override
  Future<void> retireChild(String todoId) async {
    retired.add(todoId);
  }
}

// 子进程在真实目录持锁后发布预先构造的快照和未提交业务文件，等待测试中断。
Future<Process> _startLockOwner(
  Directory directory,
  File snapshot,
  File notes,
) async {
  const script = '''
import fcntl, os, sys
fd = os.open(sys.argv[1], os.O_RDONLY)
fcntl.flock(fd, fcntl.LOCK_EX)
for path in sys.argv[2:]:
    os.replace(path + '.staged', path)
print('locked', flush=True)
sys.stdin.read()
''';
  final failures = <String>[];
  for (final python in [
    'python3',
    '/usr/bin/python3',
    '/opt/homebrew/bin/python3',
    '/usr/local/bin/python3',
  ]) {
    try {
      return await Process.start(python, [
        '-I',
        '-c',
        script,
        directory.path,
        snapshot.path,
        notes.path,
      ]);
    } on ProcessException catch (error) {
      failures.add('$python (${error.errorCode})');
    }
  }
  fail('无法启动 python3 持锁进程，已尝试 ${failures.join(', ')}');
}

class _PendingTaskGateway extends FakeNotifyGateway {
  final started = Completer<void>();
  final release = Completer<void>();
  int attempts = 0;

  @override
  Future<bool> show(Object payload) async {
    attempts++;
    if (!started.isCompleted) started.complete();
    await release.future;
    return showSucceeds;
  }
}

/// 第一次读通知权限停住，直到放行（编排「扫描停在权限读取上」）。
class _PermissionPausingGateway extends FakeNotifyGateway {
  final started = Completer<void>();
  final release = Completer<void>();

  @override
  Future<NotificationPermissionState> readPermission() async {
    if (!started.isCompleted) {
      started.complete();
      await release.future;
    }
    return super.readPermission();
  }
}

class _Publishing extends FakeTodoReminderPublisher {
  final started = Completer<void>();
  final release = Completer<bool>();
  bool pause = false;

  @override
  Future<bool> publish(TodoReminderPublishRequest request) async {
    if (!pause || started.isCompleted) return super.publish(request);
    published.add(request);
    started.complete();
    return release.future;
  }
}

TodoAlarmDeps _fileAlarmDeps(
  StorageService service,
  FakeTodoReminderPublisher publisher,
  int second,
) => TodoAlarmDeps(
  session: StorageSession(service),
  zone: const FixedOffsetZone(),
  settings: () => const ReminderGlobalSettings(),
  bridge: FakeTodoAlarmGateway(),
  publisher: publisher,
  now: () => DateTime.utc(2030, 6, 25, 10, 0, second),
);

Future<void> _backgroundFirstPublish((String, SendPort) args) async {
  final service = _service(FileRawStore(Directory(args.$1)));
  final publisher = _Publishing()..pause = true;
  final release = ReceivePort();
  try {
    final gate = TodoPublishGate(
      _fileAlarmDeps(service, publisher, 20),
      switchReader: () async => true,
    );
    final result = gate.handleCallback(
      const TodoAlarmPayload(
        source: 'alarm',
        todoId: 'shared',
        deadlineRevision: 1,
        generation: 7,
      ),
    );
    await publisher.started.future.timeout(const Duration(seconds: 5));
    args.$2.send(release.sendPort);
    publisher.release.complete(await release.first as bool);
    await result;
    args.$2.send(publisher.published.length);
  } finally {
    release.close();
  }
}

class _AlarmBridge extends FakeTodoAlarmGateway {
  final started = Completer<void>();
  final release = Completer<void>();
  final actions = <String>[];
  final active = <String, (int?, int)>{};
  bool pause = false;
  bool pauseSchedule = false;
  // 接下来这么多次调用返回 false：设备上没排上 / 没撤掉，active 不动。
  int failScheduleTimes = 0;
  int failCancelTimes = 0;
  // 排桥成功后立刻执行的钩子（编排「排上之后复读失败」）。
  void Function(TodoAlarmPayload payload)? afterSchedule;

  @override
  Future<bool> cancel(String todoId) async {
    if (pause && !started.isCompleted) {
      started.complete();
      await release.future;
    }
    actions.add('cancel:$todoId');
    if (failCancelTimes > 0) {
      failCancelTimes--;
      return false;
    }
    active.remove(todoId);
    return super.cancel(todoId);
  }

  @override
  Future<bool> schedule(
    TodoAlarmPayload payload,
    int atMs, {
    bool? exact,
    bool timedTodo = false,
  }) async {
    if (pauseSchedule && !started.isCompleted) {
      started.complete();
      await release.future;
    }
    actions.add('schedule:${payload.todoId}:${payload.deadlineRevision}');
    if (failScheduleTimes > 0) {
      failScheduleTimes--;
      return false;
    }
    active[payload.todoId!] = (payload.deadlineRevision, atMs);
    final hook = afterSchedule;
    if (hook != null) hook(payload);
    return super.schedule(payload, atMs, exact: exact, timedTodo: timedTodo);
  }
}

class _RestoreZone implements ReminderZone {
  static const fixed = FixedOffsetZone(offsetMinutes: 480);
  bool ambiguous = false;

  @override
  ReminderWallClock resolve(String dateKey, String time, {int? occurrence}) {
    if (ambiguous &&
        dateKey == '2030-06-25' &&
        time == '18:00' &&
        occurrence == null) {
      final point = DateTime.utc(2030, 6, 25, 10).millisecondsSinceEpoch;
      return ReminderWallClockAmbiguous(
        candidates: [
          ReminderWallClockValid(epochMs: point, offsetMinutes: 480),
          ReminderWallClockValid(epochMs: point + 3600000, offsetMinutes: 420),
        ],
      );
    }
    return fixed.resolve(dateKey, time, occurrence: occurrence);
  }

  @override
  ({String dateKey, int minuteOfDay}) decompose(int epochMs) =>
      fixed.decompose(epochMs);
}

class _PausedStore extends FakeRawStore {
  String? pauseWrite;
  final reading = Completer<void>();
  final resume = Completer<void>();
  bool pauseMain = false;
  bool damageSnapshot = false;
  Object? firstSnapshot;
  void Function(bool restoring, Map<String, dynamic> envelope)? onTodoWrite;
  bool lockUnavailable = false;
  bool interruptDiscard = false;
  bool keepOnInterrupt = false;
  bool unreadableAfterDiscard = false;

  @override
  Future<bool> remove(String key) async {
    if (!interruptDiscard || key != RestoreSnapshot.key) {
      return super.remove(key);
    }
    interruptDiscard = false;
    if (!keepOnInterrupt) await super.remove(key);
    if (unreadableAfterDiscard) failReadKeys.add(key);
    // 只有删除提交点之后的逆向写才失败。
    failWriteKeys.add(StorageKeys.notes);
    throw const FileSystemException('删除后目录枚举异常');
  }

  @override
  Future<T> transaction<T>(Future<T> Function() action) {
    if (lockUnavailable) throw RawStoreTransactionException('lockTimeout');
    return super.transaction(action);
  }

  @override
  Future<RawRead> read(String key) async {
    if (pauseMain && key == StorageKeys.main) {
      pauseMain = false;
      reading.complete();
      await resume.future;
    }
    return super.read(key);
  }

  @override
  Future<bool> write(String key, Object value) {
    if (key == pauseWrite) {
      pauseWrite = null;
      reading.complete();
      return resume.future.then((_) => super.write(key, value));
    }
    if (key == StorageKeys.todo) {
      onTodoWrite?.call(
        disk.containsKey(RestoreSnapshot.key),
        jsonDecode(value as String) as Map<String, dynamic>,
      );
    }
    if (key == RestoreSnapshot.key) firstSnapshot ??= value;
    if (damageSnapshot && key == RestoreSnapshot.key) {
      return super.write(key, 'incomplete');
    }
    return super.write(key, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _PausedStore store;
  late StorageService service;
  late PersistedChatHistorySource history;
  late PersistedCrossDomainLinkRepository links;
  late Map<String, RestoreHandler> handlers;

  setUp(() async {
    store = _PausedStore();
    store.seed(
      StorageKeys.main,
      jsonEncode(<String, dynamic>{
        ...coreDefaults(),
        'deviceId': 'local-test',
        'continuousMode': false,
        'items': <dynamic>[
          <String, dynamic>{'id': 'old', 'name': '本机物品'},
        ],
        'crossDomainLinks': <dynamic>[_link.toJson()],
      }),
    );
    store.seed(
      StorageKeys.prefsShadow,
      jsonEncode(<String, dynamic>{'everAdded': 5}),
    );
    store.seed(
      StorageKeys.chat,
      jsonEncode(_envelope('entries', <dynamic>[_entry(9)])),
    );
    store.seed(
      StorageKeys.notes,
      jsonEncode(
        _envelope('notes', <dynamic>[
          <String, dynamic>{'id': 'old', 'body': '本机笔记'},
        ]),
      ),
    );
    service = _service(store);
    final session = StorageSession(service);
    await session.ensureLoaded();
    history = PersistedChatHistorySource(rawStore: store);
    links = PersistedCrossDomainLinkRepository(session: session);
    handlers = <String, RestoreHandler>{
      'chat': RestoreHandler.chat(
        history.restoreFromBackup,
        withHistoryLock: history.withRestoreLock<StorageRestoreResult>,
      ),
    };
    store.writeLog.clear();
    store.removeLog.clear();
    store.readLog.clear();
  });
  tearDown(() => setDB(null));

  void injectLinks([StorageService? target]) {
    final repository = target == null
        ? links
        : PersistedCrossDomainLinkRepository(session: StorageSession(target));
    handlers['crossDomainLinks'] = RestoreHandler(
      validate: (raw) {
        final parsed = parseCrossDomainLinksStrict(raw);
        return parsed == null
            ? null
            : RestoreValue(parsed.values, parsed.length);
      },
      write: (_) async => fail('联动恢复必须收到事务私有主库'),
      writeMain: (value, db) async {
        for (final row in value as Iterable<CrossDomainLink>) {
          await repository.save(row, restoreDatabase: db);
        }
        return true;
      },
    );
  }

  Future<StorageRestoreResult> restore(Object? data) =>
      service.restoreBackup(data, handlers);

  Future<void> reject(Object? data, String reason, [String? key]) async {
    final before = store.disk;
    final memory = jsonEncode(getDB());
    final result = await restore(data);
    expect(result.ok, isFalse, reason: key);
    expect(result.reason, reason, reason: key);
    expect(result.failedKey, key);
    expect(result.rolledBack, isFalse);
    expect(
      result.entries.values.any((e) => e.status == RestoreStatus.restored),
      isFalse,
    );
    _expectUnchanged(store, before);
    expect(jsonEncode(getDB()), memory);
    expect(store.writeLog, isEmpty, reason: '校验失败连快照也不能写');
    expect(store.removeLog, isEmpty);
  }

  void injectArchives([StorageService? target]) {
    handlers['chat.archives'] = ChatArchivesRestoreHandler(target ?? service)
        .handler;
  }

  test('逐键破坏 24 键中的任一键，整份拒绝且逐键比对原盘', () async {
    injectLinks();
    injectArchives();
    final bad = <String, Object?>{
      'schemaVersion': 0,
      'exportedAt': '2026-02-30T00:00:00Z',
      'threshold': 8,
      'notify': 'false',
      'dnd': 0,
      'analytics': null,
      'categories': <dynamic>[
        <String, dynamic>{'id': 'bad'},
      ],
      'items': <dynamic>[null],
      'weights': <dynamic>[
        <String, dynamic>{'id': 'w', 'weightG': 'bad'},
      ],
      'weightSettings': <String, dynamic>{'unit': 'bad'},
      'ledgerEntries': <dynamic>['bad'],
      'todo': _envelope('tasks', <dynamic>[
        <String, dynamic>{'id': 'bad'},
      ]),
      'personalMemory': _envelope('items', <dynamic>[<String, dynamic>{}]),
      'preferences': <String, dynamic>{
        ..._envelope('items', <dynamic>[]),
        'rejectedCandidates': <dynamic>[false],
      },
      'weeklySummaries': _envelope('items', <dynamic>[null]),
      'notes': _envelope('notes', <dynamic>[
        <String, dynamic>{'id': 'dup', 'body': 'a'},
        <String, dynamic>{'id': 'dup', 'body': 'b'},
      ]),
      'habits': <String, dynamic>{
        ..._envelope('habits', <dynamic>[]),
        'checkins': <dynamic>[false],
      },
      'chat': _envelope('entries', <dynamic>[
        _entry(1),
        <String, dynamic>{'id': 'x'},
      ]),
      'schedule': _envelope('events', <dynamic>[
        <String, dynamic>{'id': 's', 'title': '测试', 'startDate': '2026-02-30'},
      ]),
      'sleep': _envelope('records', <dynamic>[
        <String, dynamic>{
          'id': 'z',
          'date': '2026-01-01',
          'bedtime': '23:00',
          'wakeTime': '07:00',
          'minutes': 479,
        },
      ]),
      'ledgerBudget': <String, dynamic>{
        ..._envelope('budgets', <dynamic>[]),
        'subscriptions': <dynamic>[],
        'bills': <dynamic>[null],
      },
      'scheduledTasks': _envelope('tasks', <dynamic>[
        <String, dynamic>{'id': 'st'},
      ]),
      'crossDomainLinks': <dynamic>[
        <String, dynamic>{..._link.toJson(), 'status': 'bad'},
      ],
      'chat.archives': <String, dynamic>{
        'version': 1,
        'index': _envelope('sessions', []),
        'archives': [
          {
            'id': 'a1',
            'title': '归档一',
            'updatedAt': 8,
            'entries': [_entry(7), null],
          },
        ],
      },
    };
    expect(bad.keys.toSet(), _keys);
    final backup = _fullBackup();
    expect(backup.keys.toSet(), _keys);
    for (final entry in restoreStoreKeys.entries) {
      store.seed(entry.value, jsonEncode(backup[entry.key]));
    }
    for (final entry in bad.entries) {
      await reject(
        _fullBackup()..[entry.key] = entry.value,
        entry.key == 'schemaVersion' ? 'badVersion' : 'invalidKey',
        entry.key,
      );
    }
    expect(history.lastError, contains('部分损坏'));
    expect(store.readLog, isEmpty, reason: '本机快照读取前即拒绝');
  });

  for (final field in ['createdAt', 'ackAt', 'handledAt']) {
    test('物品 $field 不是有效毫秒值，当前与旧版本整包拒绝且零写入', () async {
      for (final version in [1, 5]) {
        for (final bad in <Object>[
          8640000000000001,
          -8640000000000001,
          '123',
          true,
        ]) {
          final data = _backup()..['schemaVersion'] = version;
          data['items'][0][field] = bad;
          final preview = await service.inspectBackup(data, handlers);
          expect(preview.ok, isFalse);
          expect(preview.failedKey, 'items');
          await reject(data, 'invalidKey', 'items');
        }
        for (final good in [-8640000000000000, 8640000000000000]) {
          final data = _backup()..['schemaVersion'] = version;
          data['items'][0][field] = good;
          expect((await service.inspectBackup(data, handlers)).ok, isTrue);
        }
      }
      final nonFinite = _backup();
      nonFinite['items'][0][field] = double.infinity;
      await reject(nonFinite, 'invalidBackup');
      expect(store.readLog, isEmpty);
      store.seed(StorageKeys.main, <String, dynamic>{
        ...coreDefaults(),
        'items': nonFinite['items'],
      });
      final exported = await service.exportBackup();
      expect(exported.ok, isFalse);
      expect(exported.reason, 'itemsReadFailed');
      expect(exported.json, isNull);
      expect(store.writeLog, isEmpty);
    });
  }

  for (final field in ['createdAt', 'updatedAt']) {
    test('笔记行 $field 越界拒绝整库，恢复零写入，手动导出失败', () async {
      for (final millis in [-8640000000000001, 8640000000000001]) {
        final data = _backup();
        data['notes']['notes'][1][field] = millis;
        final preview = await service.inspectBackup(data, handlers);
        expect(preview.ok, isFalse);
        expect(preview.failedKey, 'notes');
        await reject(data, 'invalidKey', 'notes');
        store.seed(StorageKeys.notes, jsonEncode(data['notes']));
        final result = await service.exportBackup();
        expect(result.ok, isFalse);
        expect(result.reason, 'notesReadFailed');
        expect(result.json, isNull);
        expect(store.writeLog, isEmpty);
      }
    });
  }

  test('笔记时间正负边界可恢复、展示和重新导出', () async {
    for (final millis in [-8640000000000000, 8640000000000000]) {
      final payload = {
        'schemaVersion': 5,
        'notes': _envelope('notes', [
          {
            'id': 'edge',
            'body': '边界笔记',
            'createdAt': millis,
            'updatedAt': millis,
          },
        ]),
      };
      expect((await service.inspectBackup(payload, handlers)).ok, isTrue);
      expect((await restore(payload)).ok, isTrue);
      final note = (await service.notesStore.loadState()).notes.single;
      expect(note.createdAt, millis);
      expect(note.updatedAt, millis);
      final label = formatStamp(millis);
      expect(label, matches(RegExp(r'^\d{1,2}-\d{2} \d{2}:\d{2}$')));
      expect(noteRow(note).subtitle, endsWith(label.padLeft(11, '0')));
      final exported = await service.exportBackup();
      expect(exported.ok, isTrue);
      expect(
        jsonDecode(exported.json!)['notes']['notes'].single['updatedAt'],
        millis,
      );
    }
  });

  test('活动消息时间在裁剪前校验，正负越界均不导出、不接受恢复', () async {
    for (final millis in [-8640000000000001, 8640000000000001]) {
      final entries = List<Map<String, dynamic>>.generate(501, _entry);
      entries.first['createdAt'] = millis;
      final chat = _envelope('entries', entries);
      final data = <String, dynamic>{'schemaVersion': 5, 'chat': chat};
      expect((await service.inspectBackup(data, handlers)).failedKey, 'chat');
      await reject(data, 'invalidKey', 'chat');
      store.seed(StorageKeys.chat, jsonEncode(chat));
      final result = await service.exportBackup();
      expect(result.ok, isFalse);
      expect(result.reason, 'chatReadFailed');
      expect(result.json, isNull);
      expect(store.writeLog, isEmpty);
    }
  });

  test('独立信封逐个校验版本、形状和读取错误，待办兼容 1 到 4 和裸数组', () async {
    injectArchives();
    final versions = <String, int>{
      'todo': 4,
      'personalMemory': 1,
      'preferences': 1,
      'weeklySummaries': 1,
      'notes': 1,
      'habits': 1,
      'schedule': 1,
      'sleep': 1,
      'ledgerBudget': 1,
      'scheduledTasks': 1,
      'chat': 1,
      'chat.archives': 1,
    };
    expect(versions.keys.toSet(), <String>{
      ...restoreStoreKeys.keys,
      'chat',
      'chat.archives',
    });
    for (final entry in versions.entries) {
      final key = entry.key;
      final valid = _fullBackup()[key] as Map<String, dynamic>;
      expect(valid['version'], entry.value);
      final data = <String, dynamic>{'schemaVersion': 5, key: valid};
      final inspected = await service.inspectBackup(data, handlers);
      expect(inspected.ok, isTrue, reason: key);
      for (final v in <Object>[entry.value + 1, '1', if (key != 'chat') 1.5]) {
        await reject(
          <String, dynamic>{
            ...data,
            key: <String, dynamic>{...valid, 'version': v},
          },
          'invalidKey',
          key,
        );
      }
      for (final bad in <Object?>[
        null,
        true,
        jsonEncode(valid),
        <String, dynamic>{'version': 1},
      ]) {
        await reject(<String, dynamic>{...data, key: bad}, 'invalidKey', key);
      }
      if (key != 'chat') {
        await reject(
          <String, dynamic>{
            ...data,
            key: Map<String, dynamic>.from(valid)..remove('version'),
          },
          'invalidKey',
          key,
        );
        // 归档的时间在索引副本内，按 DateTime 可表示的范围校验。
        await reject(
          <String, dynamic>{
            ...data,
            key: <String, dynamic>{
              ...valid,
              if (key == 'chat.archives')
                'index': <String, dynamic>{
                  ...valid['index'] as Map<String, dynamic>,
                  'updatedAt': 8640000000000001,
                }
              else
                'updatedAt': -1,
            },
          },
          'invalidKey',
          key,
        );
      }
    }
    // chat 保留清洗器的旧信封口径，无 version 也能按当前版清洗。
    final chat = await service.inspectBackup(<String, dynamic>{
      'schemaVersion': 1,
      'chat': <String, dynamic>{'entries': <dynamic>[]},
    }, handlers);
    expect(chat.ok, isTrue);
    expect(store.writeLog, isEmpty);
    final rows = <dynamic>[
      <String, dynamic>{'id': 't', 'title': '旧待办'},
    ];
    for (final version in <int>[0, 1, 2, 3, 4]) {
      final result = await restore(<String, dynamic>{
        'schemaVersion': 1,
        'todo': version == 0
            ? rows
            : <String, dynamic>{'version': version, 'tasks': rows},
      });
      expect(result.ok, isTrue, reason: '待办版本 $version');
      final todo = _read(store, StorageKeys.todo);
      expect(todo['version'], 4);
      final task =
          (todo['tasks'] as List<dynamic>).single as Map<String, dynamic>;
      expect(task['id'], 't');
      expect(task['postponeCount'], 0);
      expect(task['reminder'], isNull);
    }
  });

  test('PA-2B 旧包按原有 22 键计数，缺少的联动记录保留本机原值', () async {
    injectLinks();
    final data = _backup();
    expect(data.keys.toSet(), _pa2bKeys);
    final inspected = await service.inspectBackup(data, handlers);
    expect(inspected.ok, isTrue, reason: inspected.failedKey);
    expect(inspected.keyCount, 22);
    expect(
      inspected.entries['crossDomainLinks']!.status,
      RestoreStatus.missing,
    );
    expect(store.writeLog, isEmpty);

    final result = await restore(data);
    expect(result.ok, isTrue, reason: result.reason);
    expect(result.keyCount, 22);
    expect(result.entries['crossDomainLinks']!.status, RestoreStatus.missing);
    expect(_read(store, StorageKeys.main)['crossDomainLinks'], <dynamic>[
      _link.toJson(),
    ]);
    expect(_read(store, StorageKeys.main)['items'], data['items']);
    final exported = await service.exportBackup();
    expect(exported.ok, isTrue, reason: exported.reason);
    final payload = decodeBackupJson(exported.json!)!;
    expect(payload.keys.length, 24);
    expect(payload.keys.toSet(), _keys);
    expect(payload['chat.archives'], <String, dynamic>{
      'version': 1,
      'archives': <dynamic>[],
      'index': <String, dynamic>{'version': 1, 'sessions': <dynamic>[]},
    });
    expect(exported.chatArchivesTruncated, isFalse);
  });

  test('段一 23 键旧包缺归档，预检与恢复均注明缺键并保留旧话题', () async {
    injectLinks();
    injectArchives();
    final topic = (await history.archiveCurrent())!;
    final before = store.disk;
    final data = _stageOneBackup();
    expect(data.keys.toSet(), _stageOneKeys);
    final preview = await service.inspectBackup(data, handlers);
    expect(preview.ok, isTrue, reason: preview.reason);
    expect(preview.keyCount, 23);
    expect(preview.entries['chat.archives']!.status, RestoreStatus.missing);
    final result = await restore(data);
    expect(result.ok, isTrue, reason: result.reason);
    expect(result.entries['chat.archives']!.status, RestoreStatus.missing);
    for (final key in [
      StorageKeys.chatArchiveIndex,
      StorageKeys.chatArchiveKey(topic.id),
    ]) {
      expect(store.disk[key], before[key]);
    }
    expect((await history.listArchives()).single.toJson(), topic.toJson());
    expect((await history.loadArchive(topic.id)).single.text, '消息 9');
  });

  test('24 键预检零写入，恢复按实际条数汇总，冷启动重导仍可恢复', () async {
    injectLinks();
    injectArchives();
    final data = decodeBackupJson(jsonEncode(_fullBackup()))!;
    expect(data.keys.toSet(), _keys);
    final inspected = await service.inspectBackup(data, handlers);
    expect(inspected.ok, isTrue, reason: inspected.failedKey);
    expect(inspected.keyCount, 24);
    expect(inspected.exportedAt, DateTime.utc(2030));
    expect(
      inspected.entries.keys.toSet(),
      _keys.difference(<String>{'schemaVersion', 'exportedAt'}),
    );
    expect(
      inspected.entries.values.every(
        (e) => e.status == RestoreStatus.validated,
      ),
      isTrue,
    );
    expect(store.writeLog, isEmpty);
    expect(store.readLog, isEmpty);
    final result = await restore(data);
    expect(result.ok, isTrue, reason: '${result.reason} ${result.failedKey}');
    expect(result.keyCount, inspected.keyCount);
    expect(result.entries.keys, inspected.entries.keys);
    for (final entry in result.entries.entries) {
      final count = switch (entry.key) {
        'notes' || 'habits' => 2,
        'ledgerBudget' => 3,
        _ => 1,
      };
      expect(entry.value.status, RestoreStatus.restored, reason: entry.key);
      expect(entry.value.count, count, reason: entry.key);
      expect(inspected.entries[entry.key]!.count, count, reason: entry.key);
    }
    expect(store.writeLog.first, RestoreSnapshot.key);
    // 主信封基础键合并写一次，联动走仓储 upsert 再写一次。
    expect(
      store.writeLog.where((key) => key == StorageKeys.main),
      hasLength(2),
    );
    expect(store.writeLog.last, StorageKeys.chat);
    expect(store.writeLog, isNot(contains(StorageKeys.clearUndo)));
    expect(store.readLog, isNot(contains(StorageKeys.aiKey)));
    expect(store.removeLog, <String>[RestoreSnapshot.key]);
    expect(store.has(RestoreSnapshot.key), isFalse);
    expect(store.has(StorageKeys.clearUndo), isFalse);
    expect(_read(store, StorageKeys.prefsShadow)['threshold'], 15);
    expect(_read(store, StorageKeys.prefsShadow)['everAdded'], 5);
    expect(getDB()!['deviceId'], 'local-test');
    expect(getDB()!['continuousMode'], isFalse);
    expect(getDB()!['crossDomainLinks'], data['crossDomainLinks']);
    expect((await history.loadOlder()).entries.single.text, '消息 1');
    expect(history.lastError, isNull);
    for (final key in restoreStoreKeys.values) {
      expect(_read(store, key)['updatedAt'], 9, reason: key);
    }
    _expectBusinessValues(_independentDisk(store));
    final cold = _service(store);
    await cold.load();
    final exported = await cold.exportBackup();
    expect(exported.ok, isTrue, reason: exported.reason);
    final payload = decodeBackupJson(exported.json!)!;
    expect(payload.keys.length, 24);
    expect(payload.keys.toSet(), _keys);
    _expectBusinessValues(payload);
    expect((payload['personalMemory'] as Map)['items'],
        (data['personalMemory'] as Map)['items']);
    final archives = payload['chat.archives'] as Map<String, dynamic>;
    final source = data['chat.archives'] as Map<String, dynamic>;
    expect(archives['version'], 1);
    expect(archives['archives'], source['archives']);
    final index = archives['index'] as Map<String, dynamic>;
    expect(index['version'], 1);
    expect(
      index['sessions'],
      (source['index'] as Map<String, dynamic>)['sessions'],
    );
    expect(exported.chatArchivesTruncated, isFalse);
    for (final key in <String>[
      'threshold',
      'notify',
      'dnd',
      'analytics',
      'categories',
      'items',
      'weights',
      'weightSettings',
      'ledgerEntries',
      'crossDomainLinks',
    ]) {
      expect(payload[key], data[key], reason: key);
    }
    expect(
      (await history.listArchives()).single.toJson(),
      (index['sessions'] as List<dynamic>).single,
    );
    expect((await history.loadArchive('a1')).map((e) => e.id), ['c7', 'c8']);
    injectLinks(cold);
    injectArchives(cold);
    final again = await cold.restoreBackup(payload, handlers);
    expect(again.ok, isTrue, reason: again.failedKey);
    expect(again.keyCount, inspected.keyCount);
    expect(again.entries, result.entries);
    _expectBusinessValues(_independentDisk(store));
    expect(
      _read(store, StorageKeys.main)['crossDomainLinks'],
      data['crossDomainLinks'],
    );
    expect((await cold.notesStore.loadState()).notes, hasLength(2));
    expect((await cold.todoStore.loadState()).tasks, hasLength(1));
    expect(
      (await cold.scheduledTaskStore.loadState()).tasks.single.consumedThrough,
      100,
    );
    expect((await history.listArchives()).single.id, 'a1');
    expect((await history.loadArchive('a1')).map((e) => e.id), ['c7', 'c8']);
  });

  test('缺键保留原值并注明，显式空数组只覆盖对应域', () async {
    injectLinks();
    final before = store.disk;
    final result = await restore(<String, dynamic>{
      'schemaVersion': 5,
      'items': <dynamic>[],
    });
    expect(result.ok, isTrue);
    expect(result.entries['items'], (
      status: RestoreStatus.restored,
      count: 0,
      truncated: false,
    ));
    expect(StorageRestoreResult.missingMessage, '备份中无此键，未覆盖');
    for (final key in result.entries.keys.where((key) => key != 'items')) {
      expect(result.entries[key]!.status, RestoreStatus.missing, reason: key);
    }
    final main = _read(store, StorageKeys.main);
    expect(main['items'], isEmpty);
    expect(main['threshold'], 7);
    expect(main['crossDomainLinks'], <dynamic>[_link.toJson()]);
    expect(store.disk[StorageKeys.chat], before[StorageKeys.chat]);
    expect(store.disk[StorageKeys.notes], before[StorageKeys.notes]);
    expect(store.has(StorageKeys.todo), isFalse);
    final after = store.disk;
    final notes = await restore(<String, dynamic>{
      'schemaVersion': 5,
      'notes': _envelope('notes', <dynamic>[]),
    });
    expect(notes.entries['notes']!.status, RestoreStatus.restored);
    expect(_read(store, StorageKeys.notes)['notes'], isEmpty);
    expect(store.disk[StorageKeys.main], after[StorageKeys.main]);
    expect(store.disk[StorageKeys.prefsShadow], after[StorageKeys.prefsShadow]);
  });

  group('恢复的读侧刷新和真实提醒引擎', () {
    late _AlarmBridge bridge;
    late _Publishing publisher;
    late _RestoreZone zone;
    late TodoAlarmDeps deps;
    late RecoveryReconciler reconciler;
    late DateTime now;
    final target = DateTime.utc(2030, 6, 25, 10).millisecondsSinceEpoch;

    Map<String, dynamic> task(
      String id, {
      bool consumed = false,
      bool expired = false,
    }) => {
      'id': id,
      'title': '提醒 $id',
      'createdAt': 1,
      'deadlineRevision': 1,
      'dueISO': expired ? '2030-06-10' : '2030-06-25',
      'dueTime': '18:00',
      'reminder': {'mode': 'atDeadline', 'sound': 'inherit'},
      'ledger': {
        'state': consumed ? 'consumed' : 'scheduled',
        'generation': 7,
        'plannedAtEpoch': expired
            ? DateTime.utc(2030, 6, 10, 10).millisecondsSinceEpoch
            : target,
        'plannedAtZone': 'Asia/Shanghai',
        if (consumed) 'publishState': 'ok',
      },
    };

    Map<String, dynamic> todo(List<Map<String, dynamic>> rows) => {
      'version': 4,
      'updatedAt': 9,
      'tasks': rows,
    };

    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      resetSharedTodoNotifyMaintenanceForTest();
      addTearDown(resetSharedTodoNotifyMaintenanceForTest);
      bridge = _AlarmBridge();
      publisher = _Publishing();
      zone = _RestoreZone();
      addTearDown(() {
        if (!publisher.release.isCompleted) publisher.release.complete(false);
        if (!bridge.release.isCompleted) bridge.release.complete();
      });
      now = DateTime.utc(2030, 6, 19, 4);
      deps = TodoAlarmDeps(
        session: StorageSession(service),
        zone: zone,
        settings: () => const ReminderGlobalSettings(),
        bridge: bridge,
        publisher: publisher,
        now: () => now,
      );
      // 只挂生产监听，避免安装入口额外发起的启动对账污染观测。
      reconciler = RecoveryReconciler(deps: deps);
      final handle = ReminderEngineHandle(
        deps: deps,
        commander: ReminderCommander(deps),
        reconciler: reconciler,
      )..install();
      addTearDown(handle.dispose);
      expect(service.changeSignal.listenerCount, 3);
    });

    Future<void> settle({bool Function()? ready}) async {
      final watch = Stopwatch()..start();
      const limit = Duration(seconds: 5);
      String? previous;
      while (watch.elapsed < limit) {
        await Future<void>.delayed(Duration.zero);
        await service.queue.drain().timeout(limit - watch.elapsed);
        final current = jsonEncode([
          store.disk[StorageKeys.todo],
          store.writeLog.length,
          bridge.scheduled.length,
          bridge.cancelled.length,
          publisher.published.length,
        ]);
        if (!service.queue.hasPendingWrites && (ready?.call() ?? true)) {
          if (current == previous) return;
          previous = current;
        } else {
          previous = null;
        }
      }
      fail('提醒对账和后续同步未收敛');
    }

    for (final bothExpired in [false, true]) {
      test('备份恢复过点提醒并触发二次同步，保留终局和未送达清单，双超窗 $bothExpired', () async {
        now = DateTime.utc(2030, 6, 26, 4);
        final first = task('expired');
        final second = task('second', consumed: !bothExpired);
        if (!bothExpired) second['ledger']['consumedAtEpoch'] = target + 20000;
        final expectedFirst = {
          ...first['ledger'] as Map<String, dynamic>,
          'state': 'skipped',
        };
        final expectedSecond = {
          ...second['ledger'] as Map<String, dynamic>,
          if (bothExpired) 'state': 'skipped',
        };
        final result = await restore({
          'schemaVersion': 5,
          'todo': todo([first, second]),
        });
        expect(result.ok, isTrue, reason: result.reason);
        await settle(
          ready: () =>
              store.writeLog.where((key) => key == StorageKeys.todo).length >=
              (bothExpired ? 3 : 2),
        );
        final rows = (await service.todoStore.loadState()).tasks;
        expect(rows.map((row) => row['id']), ['expired', 'second']);
        expect(rows.first['ledger'], expectedFirst);
        expect(rows.last['ledger'], expectedSecond);
        final missed = missedTodoReminders(rows, now.millisecondsSinceEpoch);
        expect(missed.map((item) => item.todoId), [
          'expired',
          if (bothExpired) 'second',
        ]);
        expect(
          missed.every((item) => item.reason == MissedReason.outOfWindow),
          isTrue,
        );
        expect(bridge.scheduled, isEmpty);
        expect(publisher.published, isEmpty);
      });
    }

    test('恢复首条窗内迟发阻塞时，第二条超窗活账留给对账并记入未送达清单', () async {
      now = DateTime.utc(2030, 6, 25, 10, 0, 20);
      publisher.pause = true;
      // 昨天已经超出迟发窗口，仍在未送达清单的 7 天展示范围内。
      final expired = task('expired')..['dueISO'] = '2030-06-24';
      expired['ledger']['plannedAtEpoch'] = target - 86400000;
      final rows = [task('late'), expired];
      expect(
        (await restore({'schemaVersion': 5, 'todo': todo(rows)})).ok,
        isTrue,
      );
      await publisher.started.future.timeout(const Duration(seconds: 5));
      await settle();
      final during = (await service.todoStore.loadState()).tasks;
      expect(during.first['ledger']['state'], 'consumed');
      expect(during.last['ledger'], rows.last['ledger']);
      publisher.release.complete(true);
      await settle(
        ready: () =>
            _read(store, StorageKeys.todo)['tasks'].last['ledger']['state'] ==
            'skipped',
      );
      final after = (await service.todoStore.loadState()).tasks;
      expect(after.first['ledger']['publishState'], 'ok');
      expect(after.last['ledger'], {
        ...rows.last['ledger'] as Map<String, dynamic>,
        'state': 'skipped',
      });
      final missed = missedTodoReminders(after, now.millisecondsSinceEpoch);
      expect(missed.single.todoId, 'expired');
      expect(missed.single.reason, MissedReason.outOfWindow);
      expect(publisher.published.single.todoId, 'late');
      expect(bridge.scheduled, isEmpty);
    });

    test('恢复首发阻塞时新建下一分钟的截止提醒立即排桥，同时保留名单内超窗活账', () async {
      now = DateTime.utc(2030, 6, 25, 10, 0, 20);
      publisher.pause = true;
      final expired = task('expired')..['dueISO'] = '2030-06-24';
      expired['ledger']['plannedAtEpoch'] = target - 86400000;
      final result = await restore({
        'schemaVersion': 5,
        'todo': todo([task('late'), expired]),
      });
      expect(result.ok, isTrue, reason: result.reason);
      await publisher.started.future.timeout(const Duration(seconds: 5));
      final added = await TodoCommands(service.todoStore).add(
        title: '下一分钟提醒',
        dueISO: '2030-06-25',
        dueTime: '18:01',
        reminder: {'mode': 'atDeadline', 'sound': 'inherit'},
      );
      expect(added.ok, isTrue);
      final id = (added.data as Map<String, dynamic>)['task']['id'] as String;
      final nextMinute = target + 60000;
      await settle(ready: () => bridge.active.containsKey(id));
      expect(bridge.active, {id: (1, nextMinute)});
      expect(bridge.scheduled.single.payload.todoId, id);
      expect(bridge.scheduled.single.payload.generation, 1);
      final during = (await service.todoStore.loadState()).tasks;
      expect(during[1]['ledger'], expired['ledger']);
      expect(during.last['id'], id);
      final scheduled = during.last['ledger'];
      expect(scheduled['state'], 'scheduled');
      expect(scheduled['plannedAtEpoch'], nextMinute);
      expect(scheduled['generation'], 1);
      expect(publisher.published.single.todoId, 'late');
      now = DateTime.utc(2030, 6, 25, 10, 1, 10);
      publisher.release.complete(true);
      await settle(
        ready: () =>
            _read(store, StorageKeys.todo)['tasks'][1]['ledger']['state'] ==
            'skipped',
      );
      final after = (await service.todoStore.loadState()).tasks;
      expect(after.first['ledger']['publishState'], 'ok');
      expect(after[1]['ledger']['state'], 'skipped');
      expect(after.last['ledger'], scheduled);
      expect(bridge.active, {id: (1, nextMinute)});
      expect(bridge.scheduled, hasLength(1));
      // 让生产发布门处理设备已经收到的载荷，确认过点仍可投递且只投一次。
      final gate = TodoPublishGate(deps, switchReader: () async => true);
      final payload = bridge.scheduled.single.payload;
      expect((await gate.handleCallback(payload)).verdict, 'claimAndPublish');
      await settle();
      expect((await gate.handleCallback(payload)).reason, 'alreadyConsumed');
      final delivered =
          (await service.todoStore.loadState()).tasks.last['ledger'];
      expect(delivered['state'], 'consumed');
      expect(delivered['publishState'], 'ok');
      expect(publisher.published.map((request) => request.todoId), [
        'late',
        id,
      ]);
    });

    test('恢复首发阻塞时给名单内无账待办新设下一分钟的截止提醒，跨分钟前排桥且到点只投一次', () async {
      now = DateTime.utc(2030, 6, 25, 10, 0, 20);
      publisher.pause = true;
      final expired = task('expired')..['dueISO'] = '2030-06-24';
      expired['ledger']['plannedAtEpoch'] = target - 86400000;
      // 名单内原本没有提醒、没有账的任务：旧快照对它无事可裁决。
      final plain = <String, dynamic>{
        'id': 'plain',
        'title': '原本没有提醒',
        'createdAt': 1,
        'deadlineRevision': 1,
      };
      final result = await restore({
        'schemaVersion': 5,
        'todo': todo([task('late'), plain, expired]),
      });
      expect(result.ok, isTrue, reason: result.reason);
      await publisher.started.future.timeout(const Duration(seconds: 5));
      final edited = await TodoCommands(service.todoStore).edit('plain', {
        'dueISO': '2030-06-25',
        'dueTime': '18:01',
        'reminder': {'mode': 'atDeadline', 'sound': 'inherit'},
      });
      expect(edited.ok, isTrue);
      final changed =
          (edited.data as Map<String, dynamic>)['task'] as Map<String, dynamic>;
      final revision = changed['deadlineRevision'] as int;
      final nextMinute = target + 60000;
      await settle(ready: () => bridge.active.containsKey('plain'));
      expect(bridge.active, {'plain': (revision, nextMinute)});
      expect(bridge.actions.where((action) => action.contains('plain')), [
        'schedule:plain:$revision',
      ]);
      final during = (await service.todoStore.loadState()).tasks;
      expect(during[1]['ledger']['state'], 'scheduled');
      expect(during[1]['ledger']['plannedAtEpoch'], nextMinute);
      expect(during[2]['ledger'], expired['ledger']);
      expect(publisher.published.single.todoId, 'late');
      now = DateTime.utc(2030, 6, 25, 10, 1, 10);
      publisher.release.complete(true);
      await settle(
        ready: () =>
            _read(store, StorageKeys.todo)['tasks'][2]['ledger']['state'] ==
            'skipped',
      );
      final after = (await service.todoStore.loadState()).tasks;
      expect(after.first['ledger']['publishState'], 'ok');
      expect(after[2]['ledger']['state'], 'skipped');
      // 旧快照的撤桥因任务已改而退出，账与桥保持跨分钟前排好的样子。
      expect(after[1]['ledger'], during[1]['ledger']);
      expect(bridge.active, {'plain': (revision, nextMinute)});
      expect(bridge.actions.where((action) => action.contains('plain')), [
        'schedule:plain:$revision',
      ]);
      final gate = TodoPublishGate(deps, switchReader: () async => true);
      final payload = bridge.scheduled.single.payload;
      expect((await gate.handleCallback(payload)).verdict, 'claimAndPublish');
      await settle();
      expect((await gate.handleCallback(payload)).reason, 'alreadyConsumed');
      final delivered =
          (await service.todoStore.loadState()).tasks[1]['ledger'];
      expect(delivered['state'], 'consumed');
      expect(delivered['publishState'], 'ok');
      expect(publisher.published.map((request) => request.todoId), [
        'late',
        'plain',
      ]);
    });

    test('恢复首发阻塞时连续改期仍在同一时刻提醒，用新截止版本覆盖旧闹钟且只投一次', () async {
      now = DateTime.utc(2030, 6, 25, 10, 0, 20);
      publisher.pause = true;
      final plain = <String, dynamic>{
        'id': 'plain',
        'title': '连续改期',
        'createdAt': 1,
        'deadlineRevision': 1,
      };
      final result = await restore({
        'schemaVersion': 5,
        'todo': todo([task('late'), plain]),
      });
      expect(result.ok, isTrue, reason: result.reason);
      await publisher.started.future.timeout(const Duration(seconds: 5));
      final commands = TodoCommands(service.todoStore);
      expect(
        (await commands.edit('plain', {
          'dueISO': '2030-06-25',
          'dueTime': '18:01',
          'reminder': {'mode': 'atDeadline', 'sound': 'inherit'},
        })).ok,
        isTrue,
      );
      await settle(ready: () => bridge.active.containsKey('plain'));
      final first = bridge.scheduled.single;
      expect(first.atMs, target + 60000);
      expect(first.payload.deadlineRevision, 2);
      expect(first.payload.generation, 1);

      // 截止推迟一小时，同时改为提前一小时提醒，设备目标保持 18:01。
      expect(
        (await commands.edit('plain', {
          'dueTime': '19:01',
          'reminder': {'mode': 'offset', 'offset': '1h', 'sound': 'inherit'},
        })).ok,
        isTrue,
      );
      await settle();
      publisher.release.complete(true);
      await settle(
        ready: () =>
            _read(
              store,
              StorageKeys.todo,
            )['tasks'].first['ledger']['publishState'] ==
            'ok',
      );
      final latest = (await service.todoStore.loadState()).tasks.last;
      expect(latest['deadlineRevision'], 3);
      expect(latest['ledger']['plannedAtEpoch'], first.atMs);
      expect(latest['ledger']['generation'], first.payload.generation);
      final last = bridge.scheduled.last;
      expect(last.payload.deadlineRevision, latest['deadlineRevision']);
      expect(last.payload.source, 'alarm');
      expect(last.payload.todoId, 'plain');
      expect(last.payload.generation, first.payload.generation);
      expect(last.atMs, first.atMs);
      expect(bridge.active, {'plain': (3, first.atMs)});
      expect(bridge.actions.where((action) => action.contains('plain')), [
        'schedule:plain:2',
        'schedule:plain:3',
      ]);
      now = DateTime.utc(2030, 6, 25, 10, 1, 10);
      final gate = TodoPublishGate(deps, switchReader: () async => true);
      expect((await gate.handleCallback(first.payload)).reason, 'oldRevision');
      expect(
        (await gate.handleCallback(last.payload)).verdict,
        'claimAndPublish',
      );
      await settle();
      expect(
        (await gate.handleCallback(last.payload)).reason,
        'alreadyConsumed',
      );
      expect(publisher.published.map((request) => request.todoId), [
        'late',
        'plain',
      ]);
      expect(
        (await service.todoStore.loadState())
            .tasks
            .last['ledger']['publishState'],
        'ok',
      );
    });

    for (final succeeds in [true, false]) {
      test('第一笔通知在途重复导入，返回 $succeeds 后只允许明确失败补投一次', () async {
        now = DateTime.utc(2030, 6, 25, 10, 0, 20);
        publisher.pause = true;
        final bytes = jsonEncode({
          'schemaVersion': 5,
          'todo': todo([task('pending')]),
        });
        final writes = <String>[];
        final claims = <Map<String, dynamic>>[];
        final times = <int>[];
        store.onTodoWrite = (restoring, envelope) {
          final delivery =
              envelope['localDeliveries']?['pending'] as Map<String, dynamic>?;
          final ledger = envelope['tasks'].single['ledger'];
          if (ledger['state'] == 'consumed') {
            times.add(ledger['consumedAtEpoch'] as int);
          }
          if (restoring) {
            writes.add('restore');
          } else if (delivery?['pending'] == true) {
            writes.add(delivery!['retry'] == true ? 'retry' : 'claim');
            claims.add(delivery);
          } else {
            writes.add('result:${ledger['publishState']}');
          }
        };
        expect((await restore(decodeBackupJson(bytes))).ok, isTrue);
        await publisher.started.future.timeout(const Duration(seconds: 5));
        expect(writes, ['restore', 'claim']);
        final first = claims.single;
        expect(first['revision'], 1);
        expect(first['generation'], 7);
        expect(first['consumedAt'], now.millisecondsSinceEpoch);
        expect(first['pending'], isTrue);
        expect(first['retry'], isFalse);
        final claim =
            (await service.todoStore.loadState()).tasks.single['ledger'];
        expect(claim['state'], 'consumed');
        expect(claim['publishState'], 'publishFailed');
        expect(claim['consumedAtEpoch'], now.millisecondsSinceEpoch);
        now = now.add(const Duration(seconds: 7));
        expect((await restore(decodeBackupJson(bytes))).ok, isTrue);
        final inFlight = await reconciler.reconcile(source: 'scan');
        expect(inFlight.entries.single.reason, 'publishInFlight');
        await settle();
        expect(publisher.published, hasLength(1));
        expect(
          (await service.todoStore.loadState()).tasks.single['ledger'],
          claim,
        );
        expect(writes, ['restore', 'claim', 'restore']);
        expect(
          _read(store, StorageKeys.todo)['localDeliveries']['pending'],
          first,
        );
        expect(claims, [first]);
        expect(times, [first['consumedAt'], first['consumedAt']]);
        publisher.release.complete(succeeds);
        await settle(ready: () => writes.length >= 4);
        final outcome = succeeds ? 'result:ok' : 'result:publishFailed';
        expect(writes, ['restore', 'claim', 'restore', outcome]);
        expect(claims, [first]);
        if (!succeeds) {
          expect(_read(store, StorageKeys.todo)['localDeliveries']['pending'], {
            ...first,
            'pending': false,
          });
        }
        // 首发明确失败时，再令补投失败，证明第三次对账不会获得额外资格。
        publisher.publishSucceeds = false;
        for (var i = 0; i < 2; i++) {
          await reconciler.reconcile(source: 'scan');
          expect((await restore(decodeBackupJson(bytes))).ok, isTrue);
          await settle();
          expect(publisher.published, hasLength(succeeds ? 1 : 2));
          expect(writes, [
            'restore',
            'claim',
            'restore',
            outcome,
            if (!succeeds) ...['retry', 'result:publishFailed'],
            for (var j = 0; j <= i; j++) 'restore',
          ]);
          expect(claims, hasLength(succeeds ? 1 : 2));
          expect(claims.first, first);
          expect(times, everyElement(first['consumedAt']));
          if (!succeeds) {
            expect(claims.last['port'], isNot(first['port']));
            expect(claims.last, {
              ...first,
              'port': claims.last['port'],
              'retry': true,
            });
          }
        }
        final ledger =
            (await service.todoStore.loadState()).tasks.single['ledger'];
        expect(ledger['publishState'], succeeds ? 'ok' : 'publishFailed');
        expect(ledger['consumedAtEpoch'], claim['consumedAtEpoch']);
      });
    }

    for (final reimport in [false, true]) {
      test('首发在途完成待办，确认成功后${reimport ? '恢复未完成旧包' : '撤销完成'}再对账也只投一次', () async {
        now = DateTime.utc(2030, 6, 25, 10, 0, 20);
        publisher.pause = true;
        final old = todo([task('done')]);
        store.seed(StorageKeys.todo, jsonEncode(old));
        final gate = TodoPublishGate(deps, switchReader: () async => true);
        final callback = gate.handleCallback(
          const TodoAlarmPayload(
            source: 'alarm',
            todoId: 'done',
            deadlineRevision: 1,
            generation: 7,
          ),
        );
        await publisher.started.future.timeout(const Duration(seconds: 5));
        final commands = TodoCommands(service.todoStore);
        final claim = (await service.todoStore.loadState()).deliveries['done']!;
        expect(claim.pending, isTrue);
        expect(claim.retry, isFalse);
        expect((await commands.complete('done')).ok, isTrue);
        await settle();
        final before = await service.todoStore.loadState();
        expect(before.tasks.single['done'], isTrue);
        expect(before.deliveries['done'], claim);
        publisher.release.complete(true);
        await callback;
        await settle();
        final completed = await service.todoStore.loadState();
        expect(completed.tasks.single['done'], isTrue);
        expect(completed.tasks.single['doneAt'], before.tasks.single['doneAt']);
        expect(completed.deliveries, isEmpty);
        final ledger = completed.tasks.single['ledger'];
        expect(ledger['state'], 'consumed');
        expect(ledger['consumedAtEpoch'], claim.consumedAt);
        expect(ledger['generation'], claim.generation);
        expect(ledger['publishState'], 'ok');
        now = now.add(const Duration(seconds: 5));
        if (reimport) {
          expect((await restore({'schemaVersion': 5, 'todo': old})).ok, isTrue);
        } else {
          final doneAt = DateTime.parse(
            completed.tasks.single['doneAt'] as String,
          );
          expect(
            (await commands.uncomplete(
              'done',
              clock: () => doneAt.add(const Duration(seconds: 5)),
            )).ok,
            isTrue,
          );
        }
        await settle();
        final report = await reconciler.reconcile(source: 'scan');
        expect(report.entries.single.reason, 'consumed:ok');
        final current = await service.todoStore.loadState();
        expect(current.tasks.single['done'], isFalse);
        expect(current.tasks.single['ledger'], ledger);
        expect(current.deliveries, isEmpty);
        expect(publisher.published.single.todoId, 'done');
      });
    }

    test('首发在途完成待办后发布失败，凭据结束在途，完成状态不变', () async {
      now = DateTime.utc(2030, 6, 25, 10, 0, 20);
      publisher.pause = true;
      store.seed(StorageKeys.todo, jsonEncode(todo([task('failed')])));
      final gate = TodoPublishGate(deps, switchReader: () async => true);
      final callback = gate.handleCallback(
        const TodoAlarmPayload(
          source: 'alarm',
          todoId: 'failed',
          deadlineRevision: 1,
          generation: 7,
        ),
      );
      await publisher.started.future.timeout(const Duration(seconds: 5));
      expect(
        (await TodoCommands(service.todoStore).complete('failed')).ok,
        isTrue,
      );
      final pending =
          (await service.todoStore.loadState()).deliveries['failed']!;
      expect(pending.pending, isTrue);
      publisher.release.complete(false);
      await callback;
      await settle();
      final current = await service.todoStore.loadState();
      expect(current.tasks.single['done'], isTrue);
      expect(current.tasks.single['ledger']['publishState'], 'publishFailed');
      final failed = current.deliveries['failed']!;
      expect(failed.pending, isFalse);
      expect(failed.port, pending.port);
      expect(failed.retry, isFalse);
      expect(
        (await reconciler.reconcile(source: 'scan')).entries.single.reason,
        'inactive',
      );
      expect(publisher.published.single.todoId, 'failed');
    });

    test('旧发布成功回写不得污染新截止版本的活动账', () async {
      now = DateTime.utc(2030, 6, 25, 10, 0, 20);
      publisher.pause = true;
      expect(
        (await restore({
          'schemaVersion': 5,
          'todo': todo([task('rev')]),
        })).ok,
        isTrue,
      );
      await publisher.started.future.timeout(const Duration(seconds: 5));
      final next = task('rev')
        ..['deadlineRevision'] = 2
        ..['dueISO'] = '2030-06-26';
      next['ledger']['plannedAtEpoch'] = target + 86400000;
      expect(
        (await restore({
          'schemaVersion': 5,
          'todo': todo([next]),
        })).ok,
        isTrue,
      );
      await settle(ready: () => bridge.scheduled.isNotEmpty);
      publisher.release.complete(true);
      await settle();
      expect(
        (await service.todoStore.loadState()).tasks.single['ledger'],
        next['ledger'],
      );
      expect(bridge.scheduled.single.payload.deadlineRevision, 2);
      expect(publisher.published.single.deadlineRevision, 1);
    });

    test('旧撤桥等待时恢复新版本，最后有效动作是新版本排程', () async {
      bridge.pause = true;
      expect(
        (await restore({
          'schemaVersion': 5,
          'todo': todo([task('race', expired: true)]),
        })).ok,
        isTrue,
      );
      await bridge.started.future.timeout(const Duration(seconds: 5));
      expect(
        (await service.todoStore.loadState()).tasks.single['ledger']['state'],
        'skipped',
      );
      final next = task('race')..['deadlineRevision'] = 2;
      expect(
        (await restore({
          'schemaVersion': 5,
          'todo': todo([next]),
        })).ok,
        isTrue,
      );
      await settle();
      expect(bridge.scheduled, isEmpty);
      bridge.release.complete();
      await settle(ready: () => bridge.scheduled.isNotEmpty);
      expect(bridge.actions, ['cancel:race', 'schedule:race:2']);
      expect(bridge.scheduled.single.atMs, target);
      expect(
        (await service.todoStore.loadState()).tasks.single['ledger'],
        next['ledger'],
      );
      expect(publisher.published, isEmpty);
    });

    test('写账后尚未轮到撤桥便实际改期，旧动作明确跳过', () async {
      final commander = ReminderCommander(deps);
      store.seed(
        StorageKeys.todo,
        jsonEncode(todo([task('queued', expired: true)])),
      );
      final before = (await service.todoStore.loadState()).tasks.single;
      final entered = Completer<void>();
      final first = commander.guardedBridge('queued', before, () async {
        entered.complete();
        await bridge.release.future;
        return true;
      });
      await entered.future.timeout(const Duration(seconds: 5));
      final old = reconciler.reconcile(source: 'scan');
      await settle(
        ready: () =>
            _read(store, StorageKeys.todo)['tasks'].single['ledger']['state'] ==
            'skipped',
      );
      expect(
        (await TodoCommands(
          service.todoStore,
        ).edit('queued', {'dueISO': '2030-06-25'})).ok,
        isTrue,
      );
      await settle(
        ready: () =>
            _read(store, StorageKeys.todo)['tasks'].single['ledger']['state'] ==
            'scheduled',
      );
      bridge.release.complete();
      expect(await first, isNull);
      expect((await old).entries.single.reason, 'staleTask');
      await settle(ready: () => bridge.scheduled.isNotEmpty);
      expect(bridge.cancelled, isEmpty);
      expect(bridge.scheduled.single.payload.deadlineRevision, 2);
      expect(bridge.scheduled.single.atMs, target);
    });

    test('歧义时区恢复及二次同步、消歧都不复活同周期已发布账', () async {
      zone.ambiguous = true;
      final consumed = task('published', consumed: true);
      consumed['ledger']['consumedAtEpoch'] = target - 100;
      final rows = [consumed, task('past', expired: true)];
      expect(
        (await restore({'schemaVersion': 5, 'todo': todo(rows)})).ok,
        isTrue,
      );
      await settle(
        ready: () =>
            _read(store, StorageKeys.todo)['tasks'].last['ledger']['state'] ==
            'skipped',
      );
      final commands = TodoCommands(service.todoStore);
      final first = (await service.todoStore.loadState()).tasks.first;
      expect(first['ledger'], consumed['ledger']);
      expect(
        (await commands.resolveReminderAmbiguity('published', 1)).ok,
        isTrue,
      );
      await settle();
      final latest = (await service.todoStore.loadState()).tasks;
      expect(latest.first['deadlineRevision'], 1);
      expect(latest.first['reminder']['occurrence'], 1);
      expect(latest.first['ledger'], consumed['ledger']);
      expect(latest.last['ledger']['state'], 'skipped');
      expect(bridge.scheduled, isEmpty);
      expect(publisher.published, isEmpty);
    });

    const deferredAlarm = TodoAlarmPayload(
      source: 'alarm',
      todoId: 'schedule:quiet',
      deadlineRevision: 1,
      generation: 0,
    );
    Map<String, dynamic> quietEvent(int revision, String time) => {
      'id': 'quiet',
      'title': '早会',
      'startDate': '2030-06-25',
      'startTime': time,
      'createdAt': 1,
      'updatedAt': revision,
      'reminder': {'mode': 'atDeadline'},
    };
    void seedQuietEvent() {
      now = DateTime.utc(2030, 6, 24, 23, 30, 20); // 本地 07:30:20，处于免打扰时段。
      store.seed(
        StorageKeys.schedule,
        jsonEncode(_envelope('events', [quietEvent(1, '07:30')])),
      );
    }

    test('同版日程回调顺延使用门算出的 08:05，基础点已过也不撤桥', () async {
      seedQuietEvent();
      final gate = TodoPublishGate(deps, switchReader: () async => true);
      final outcome = await gate.handleCallback(deferredAlarm);
      final deferred = DateTime.utc(2030, 6, 25, 0, 5).millisecondsSinceEpoch;
      expect(outcome.verdict, 'defer');
      expect(outcome.deferredToEpoch, deferred);
      expect(bridge.active, {'schedule:quiet': (1, deferred)});
      expect(publisher.published, isEmpty);
    });

    test('顺延重读失败不会按删除撤桥或报排程成功', () async {
      seedQuietEvent();
      final gate = TodoPublishGate(
        deps,
        switchReader: () async {
          store.failReadKeys.add(StorageKeys.schedule);
          return true;
        },
      );
      final outcome = await gate.handleCallback(deferredAlarm);
      expect(outcome.verdict, 'drop');
      expect(outcome.reason, 'deferNotScheduled');
      expect(bridge.actions, isEmpty);
      expect(publisher.published, isEmpty);
    });

    test('顺延与同事件的全量恢复共享串行段，旧桥放行后只保留新版目标', () async {
      seedQuietEvent();
      bridge.pauseSchedule = true;
      final gate = TodoPublishGate(deps, switchReader: () async => true);
      final callback = gate.handleCallback(deferredAlarm);
      await bridge.started.future.timeout(const Duration(seconds: 5));
      expect(
        (await restore({
          'schemaVersion': 5,
          'schedule': _envelope('events', [quietEvent(2, '18:00')]),
        })).ok,
        isTrue,
      );
      await settle();
      expect(bridge.actions, isEmpty);
      bridge.release.complete();
      expect((await callback).verdict, 'drop');
      await settle(ready: () => bridge.active.containsKey('schedule:quiet'));
      expect(bridge.actions.first, 'schedule:schedule:quiet:1');
      expect(bridge.actions.last, 'schedule:schedule:quiet:2');
      expect(bridge.active, {'schedule:quiet': (2, target)});
    });

    for (final deleted in [false, true]) {
      test('日程顺延等开关时恢复${deleted ? '删除' : '改期'}，过期回调不碰设备桥', () async {
        seedQuietEvent();
        final reading = Completer<void>();
        final release = Completer<bool>();
        final gate = TodoPublishGate(
          deps,
          switchReader: () {
            reading.complete();
            return release.future;
          },
        );
        final callback = gate.handleCallback(deferredAlarm);
        try {
          await reading.future.timeout(const Duration(seconds: 5));
          expect(
            (await restore({
              'schemaVersion': 5,
              'schedule': _envelope('events', [
                if (!deleted) quietEvent(2, '18:00'),
              ]),
            })).ok,
            isTrue,
          );
          await settle(
            ready: () => deleted || bridge.active.containsKey('schedule:quiet'),
          );
        } finally {
          release.complete(true);
        }
        final outcome = await callback;
        expect(outcome.verdict, 'drop');
        expect(outcome.reason, 'deferNotScheduled');
        expect(bridge.actions, [if (!deleted) 'schedule:schedule:quiet:2']);
        expect(bridge.active, {if (!deleted) 'schedule:quiet': (2, target)});
        expect(publisher.published, isEmpty);
      });

      test('日程顺延排桥在途另一会话恢复${deleted ? '删除' : '改期'}，原回调主动纠正设备桥', () async {
        seedQuietEvent();
        bridge.pauseSchedule = true;
        final gate = TodoPublishGate(deps, switchReader: () async => true);
        final callback = gate.handleCallback(deferredAlarm);
        await bridge.started.future.timeout(const Duration(seconds: 5));
        // 独立会话不发本引擎的重排信号，最终动作只能来自顺延回调自己的复核。
        final other = _service(store);
        await other.load();
        final result = await other.restoreBackup({
          'schemaVersion': 5,
          'schedule': _envelope('events', [
            if (!deleted) quietEvent(2, '18:00'),
          ]),
        }, const <String, RestoreHandler>{});
        expect(result.ok, isTrue, reason: result.reason);
        expect(bridge.actions, isEmpty);
        bridge.release.complete();
        final outcome = await callback;
        expect(outcome.verdict, 'drop');
        expect(outcome.reason, 'deferNotScheduled');
        expect(bridge.actions, [
          'schedule:schedule:quiet:1',
          deleted ? 'cancel:schedule:quiet' : 'schedule:schedule:quiet:2',
        ]);
        expect(bridge.active, {if (!deleted) 'schedule:quiet': (2, target)});
        expect(publisher.published, isEmpty);
      });
    }

    for (final oldFuture in [false, true]) {
      test('首轮日程卡在其他事件，放行后不撤销或覆盖第二轮新目标，原目标未来 $oldFuture', () async {
        Map<String, dynamic> event(String id, int revision, String date) => {
          'id': id,
          'title': '会议',
          'startDate': date,
          'startTime': '18:00',
          'createdAt': 1,
          'updatedAt': revision,
          'reminder': {'mode': 'atDeadline'},
        };
        bridge.pause = true;
        expect(
          (await restore({
            'schemaVersion': 5,
            'schedule': _envelope('events', [
              event('block', 1, '2030-06-10'),
              event('target', 2, oldFuture ? '2030-06-24' : '2030-06-11'),
            ]),
          })).ok,
          isTrue,
        );
        await bridge.started.future.timeout(const Duration(seconds: 5));
        expect(
          (await restore({
            'schemaVersion': 5,
            'schedule': _envelope('events', [event('target', 3, '2030-06-25')]),
          })).ok,
          isTrue,
        );
        await settle(ready: () => bridge.active.containsKey('schedule:target'));
        expect(bridge.active, {'schedule:target': (3, target)});
        bridge.release.complete();
        await settle(
          ready: () => bridge.actions.contains('cancel:schedule:block'),
        );
        expect(
          bridge.actions.where((action) => action.contains('schedule:target')),
          ['schedule:schedule:target:3'],
        );
        expect(bridge.active, {'schedule:target': (3, target)});
      });
    }

    // 08:30 开始、提前一小时提醒：基础点 07:30 落在免打扰时段，顺延到 08:05。
    // 提前量的有效期到截止为止，08:05 仍可投递（截止时模式的窗只有 3 分钟）。
    Map<String, dynamic> leadEvent(int revision) => {
      'id': 'quiet',
      'title': '早会',
      'startDate': '2030-06-25',
      'startTime': '08:30',
      'createdAt': 1,
      'updatedAt': revision,
      'reminder': {'mode': 'offset', 'offset': '1h'},
    };
    final endedEvent = <String, dynamic>{
      'id': 'past',
      'title': '已结束',
      'startDate': '2030-06-10',
      'startTime': '18:00',
      'createdAt': 1,
      'updatedAt': 1,
      'reminder': {'mode': 'atDeadline'},
    };
    Future<int> resync() => const ScheduleReminderSync().syncAll(
      session: deps.session,
      zone: zone,
      settings: deps.settings,
      bridge: bridge,
      nowMs: deps.nowMs,
    );
    // 首轮卡在第一条事件的撤桥上。返回它自己的 future 与放行闸门。
    Future<(Future<int>, Completer<void>)> startStuckFirstRound() async {
      now = DateTime.utc(
        2030,
        6,
        24,
        23,
        29,
        20,
      ); // 本地 07:29:20，基础点 07:30 尚在未来。
      store.seed(
        StorageKeys.schedule,
        jsonEncode(_envelope('events', [endedEvent, leadEvent(1)])),
      );
      bridge.pause = true;
      final first = resync();
      await bridge.started.future.timeout(const Duration(seconds: 5));
      return (first, bridge.release);
    }

    // 第二轮只重排这一条：已结束的那条已随这次导入清掉，第二轮不等首轮卡住的尾巴。
    Future<int> resyncLeadOnly() {
      store.seed(
        StorageKeys.schedule,
        jsonEncode(_envelope('events', [leadEvent(1)])),
      );
      return resync();
    }

    test('同版日程两轮重排，首轮跨过基础点后才放行也不撤销第二轮排好的顺延闹钟，08:05 仍可投递', () async {
      final (first, release) = await startStuckFirstRound();
      final deferred = DateTime.utc(2030, 6, 25, 0, 5).millisecondsSinceEpoch;
      // 第二轮恢复的是同一版日程，在基础点前把顺延目标排上。
      expect(
        (await restore({
          'schemaVersion': 5,
          'schedule': _envelope('events', [leadEvent(1)]),
        })).ok,
        isTrue,
      );
      await settle(ready: () => bridge.active.containsKey('schedule:quiet'));
      expect(bridge.active, {'schedule:quiet': (1, deferred)});
      // 首轮仍在途：它还可能走到这条事件，登记只为它保留。
      expect(ScheduleReminderSync.settledCount, 1);
      // 时钟越过基础点后才放行首轮。
      now = DateTime.utc(2030, 6, 24, 23, 31, 20);
      release.complete();
      expect(await first, 0);
      expect(
        bridge.actions.where((action) => action.contains('schedule:quiet')),
        ['schedule:schedule:quiet:1'],
      );
      expect(bridge.active, {'schedule:quiet': (1, deferred)});
      expect(publisher.published, isEmpty);
      expect(ScheduleReminderSync.settledCount, 0);
      // 重放设备实际收到的顺延载荷，08:05 仍在提前量的有效期内。
      final scheduled = bridge.scheduled.single;
      expect(scheduled.atMs, deferred);
      final payload = scheduled.payload;
      expect(payload.source, 'alarm');
      expect(payload.todoId, 'schedule:quiet');
      expect(payload.deadlineRevision, 1);
      expect(payload.generation, 0);
      now = DateTime.utc(2030, 6, 25, 0, 5);
      final gate = TodoPublishGate(deps, switchReader: () async => true);
      expect((await gate.handleCallback(payload)).verdict, 'claimAndPublish');
      await settle();
      expect(publisher.published.map((request) => request.todoId), [
        'schedule:quiet',
      ]);
      await gate.handleCallback(payload);
      await settle();
      expect(publisher.published, hasLength(1));
    });

    test('新批次排桥失败不登记，旧批次在基础点前接手排上', () async {
      final (first, release) = await startStuckFirstRound();
      final deferred = DateTime.utc(2030, 6, 25, 0, 5).millisecondsSinceEpoch;
      // 第二轮重排同一版事件时排桥失败：设备上没有闹钟，不能让首轮以为已经排好。
      bridge.failScheduleTimes = 1;
      expect(await resyncLeadOnly(), 0);
      expect(bridge.active, isEmpty);
      // 时钟仍在基础点之前：首轮放行后接手，排上同一个顺延目标。
      release.complete();
      expect(await first, 1);
      expect(ScheduleReminderSync.settledCount, 0);
      expect(bridge.active, {'schedule:quiet': (1, deferred)});
      expect(
        bridge.actions.where((action) => action.contains('schedule:quiet')),
        ['schedule:schedule:quiet:1', 'schedule:schedule:quiet:1'],
      );
    });

    test('新批次排上后复读失败也保留登记，旧批次跨过基础点放行不撤桥', () async {
      final (first, release) = await startStuckFirstRound();
      final deferred = DateTime.utc(2030, 6, 25, 0, 5).millisecondsSinceEpoch;
      // 第二轮排桥成功后的那一次复读失败：登记不能等复读成功才写。
      bridge.afterSchedule = (payload) {
        if (payload.todoId == 'schedule:quiet') {
          store.failReadKeys.add(StorageKeys.schedule);
        }
      };
      expect(await resyncLeadOnly(), 0);
      expect(bridge.active, {'schedule:quiet': (1, deferred)});
      store.failReadKeys.clear();
      now = DateTime.utc(2030, 6, 24, 23, 31, 20);
      release.complete();
      expect(await first, 0);
      expect(
        bridge.actions.where((action) => action.contains('schedule:quiet')),
        ['schedule:schedule:quiet:1'],
      );
      expect(bridge.active, {'schedule:quiet': (1, deferred)});
      expect(ScheduleReminderSync.settledCount, 0);
    });

    test('登记随批次结束释放，多轮导入、删除与清空后不累积', () async {
      Map<String, dynamic> eventOf(String id) => {
        'id': id,
        'title': id,
        'startDate': '2030-06-25',
        'startTime': '18:00',
        'createdAt': 1,
        'updatedAt': 1,
        'reminder': {'mode': 'atDeadline'},
      };
      now = DateTime.utc(2030, 6, 25, 1, 0); // 本地 09:00，基础点 18:00 在未来。
      for (var round = 1; round <= 3; round++) {
        store.seed(
          StorageKeys.schedule,
          jsonEncode(
            _envelope('events', [
              for (var i = 0; i < 4; i++) eventOf('e$round-$i'),
            ]),
          ),
        );
        expect(await resync(), 4);
        expect(ScheduleReminderSync.settledCount, 0);
      }
      store.seed(StorageKeys.schedule, jsonEncode(_envelope('events', [])));
      expect(await resync(), 0);
      expect(ScheduleReminderSync.settledCount, 0);
    });

    test('旧日程撤桥动作跨过新提交，放行后同 id 设备桥按当前版本重挂', () async {
      final event = <String, dynamic>{
        'id': 'same',
        'title': '会议',
        'startDate': '2030-06-10',
        'startTime': '18:00',
        'createdAt': 1,
        'updatedAt': 1,
        'reminder': {'mode': 'atDeadline'},
      };
      bridge.pause = true;
      expect(
        (await restore({
          'schemaVersion': 5,
          'schedule': _envelope('events', [event]),
        })).ok,
        isTrue,
      );
      await bridge.started.future.timeout(const Duration(seconds: 5));
      final newer = {...event, 'startDate': '2030-06-25', 'updatedAt': 2};
      expect(
        (await restore({
          'schemaVersion': 5,
          'schedule': _envelope('events', [newer]),
        })).ok,
        isTrue,
      );
      await settle();
      expect(bridge.actions, isEmpty);
      bridge.release.complete();
      await settle(ready: () => bridge.active.containsKey('schedule:same'));
      expect(bridge.actions.first, 'cancel:schedule:same');
      expect(bridge.actions.last, 'schedule:schedule:same:2');
      expect(bridge.active, {'schedule:same': (2, target)});
    });

    for (final mode in ['commit', 'missing', 'rollback']) {
      test('日程生产监听只为成功提交的日程调用设备桥 $mode', () async {
        final old = jsonEncode(_backup()['schedule']);
        store.seed(StorageKeys.schedule, old);
        final event = <String, dynamic>{
          'id': 'new',
          'title': '会议',
          'startDate': '2030-06-25',
          'startTime': '18:00',
          'createdAt': 1,
          'updatedAt': 101,
          'reminder': {'mode': 'atDeadline'},
        };
        if (mode == 'rollback') store.failWriteKeys.add(StorageKeys.sleep);
        final result = await restore({
          'schemaVersion': 5,
          'notes': _backup()['notes'],
          if (mode != 'missing') 'schedule': _envelope('events', [event]),
          if (mode == 'rollback') 'sleep': _backup()['sleep'],
        });
        expect(result.ok, mode != 'rollback', reason: result.reason);
        await settle(
          ready: () => mode != 'commit' || bridge.scheduled.isNotEmpty,
        );
        if (mode == 'commit') {
          final scheduled = bridge.scheduled.single;
          expect(scheduled.payload.todoId, 'schedule:new');
          expect(scheduled.payload.deadlineRevision, 101);
          expect(scheduled.atMs, target);
        } else {
          expect(store.disk[StorageKeys.schedule], old);
          expect(bridge.scheduled, isEmpty);
          if (mode == 'rollback') {
            expect(
              store.writeLog.where((key) => key == StorageKeys.schedule),
              hasLength(2),
            );
          }
        }
        expect(bridge.cancelled, isEmpty);
        expect(publisher.published, isEmpty);
      });
    }

    test('截止后 20 秒重复导入同一原文，同一周期只迟发一次，不影响新截止版本', () async {
      now = DateTime.utc(2030, 6, 25, 10, 0, 20);
      final original = jsonEncode({
        'schemaVersion': 5,
        'todo': todo([task('late')]),
      });
      final consumed = {
        ...task('late')['ledger'] as Map<String, dynamic>,
        'state': 'consumed',
        'publishState': 'ok',
        'consumedAtEpoch': now.millisecondsSinceEpoch,
      };
      for (var round = 1; round <= 2; round++) {
        final result = await restore(decodeBackupJson(original));
        expect(result.ok, isTrue, reason: result.reason);
        await settle(
          ready: () =>
              publisher.published.isNotEmpty &&
              _read(
                    store,
                    StorageKeys.todo,
                  )['tasks'].single['ledger']['publishState'] ==
                  'ok',
        );
        expect(
          (await service.todoStore.loadState()).tasks.single['ledger'],
          consumed,
        );
        expect(publisher.published, hasLength(1), reason: '第 $round 次导入');
        expect(publisher.published.single.todoId, 'late');
        expect(publisher.published.single.deadlineRevision, 1);
        expect(publisher.published.single.generation, 7);
        expect(bridge.scheduled, isEmpty);
      }
      final next = task('late')
        ..['deadlineRevision'] = 2
        ..['dueISO'] = '2030-06-26';
      next['ledger']['plannedAtEpoch'] = DateTime.utc(
        2030,
        6,
        26,
        10,
      ).millisecondsSinceEpoch;
      expect(
        (await restore({
          'schemaVersion': 5,
          'todo': todo([next]),
        })).ok,
        isTrue,
      );
      await settle(ready: () => bridge.scheduled.isNotEmpty);
      expect(bridge.scheduled.single.payload.deadlineRevision, 2);
      expect(
        (await service.todoStore.loadState()).tasks.single['ledger'],
        next['ledger'],
      );
      expect(publisher.published, hasLength(1));
    });

    for (final fail in [false, true]) {
      test('仅笔记${fail ? '及中途失败的对话' : '成功提交'}，不重排或改写缺席的待办键', () async {
        final old = jsonEncode(
          todo([task('past', expired: true), task('future')]),
        );
        store.seed(StorageKeys.todo, old);
        if (fail) store.failWriteKeys.add(StorageKeys.chat);
        final result = await restore({
          'schemaVersion': 5,
          'notes': _backup()['notes'],
          if (fail) 'chat': _backup()['chat'],
        });
        expect(result.ok, !fail);
        expect(result.rolledBack, fail);
        await settle();
        expect(store.disk[StorageKeys.todo], old);
        expect(store.writeLog, isNot(contains(StorageKeys.todo)));
        expect(store.removeLog, isNot(contains(StorageKeys.todo)));
        expect(bridge.scheduled, isEmpty);
        expect(bridge.cancelled, isEmpty);
        expect(publisher.published, isEmpty);
        expect(service.changeSignal.restoredKeys, isNull);
      });
    }

    test('换机恢复已顺延的同态提醒，按免打扰结束后时间重挂且 generation 不变', () async {
      final deferredTo = DateTime.utc(2030, 6, 25, 0, 5).millisecondsSinceEpoch;
      final saved = task('deferred')
        ..['dueTime'] = '07:00'
        ..['ledger'] = {
          'state': 'deferred',
          'generation': 8,
          'plannedAtEpoch': DateTime.utc(
            2030,
            6,
            24,
            23,
          ).millisecondsSinceEpoch,
          'plannedAtZone': 'Asia/Shanghai',
          'deferralReason': 'dnd',
          'deferredToEpoch': deferredTo,
        };
      final result = await restore({
        'schemaVersion': 5,
        'todo': todo([saved]),
      });
      expect(result.ok, isTrue, reason: result.reason);
      await settle();
      final alarm = bridge.scheduled.single;
      expect(alarm.payload.todoId, 'deferred');
      expect(alarm.payload.generation, 8);
      expect(alarm.atMs, deferredTo);
      expect(
        (await service.todoStore.loadState()).tasks.single['ledger'],
        saved['ledger'],
      );
      expect(publisher.published, isEmpty);
    });

    test('有待办的包回滚也不触发对账，成功才向空桥重挂同态计划，已消费的不再投递', () async {
      final consumed = task('done', consumed: true);
      final data = <String, dynamic>{
        'schemaVersion': 5,
        'todo': todo([task('future'), consumed]),
        'chat': _backup()['chat'],
      };
      store.seed(StorageKeys.todo, jsonEncode(todo([task('local')])));
      store.failWriteKeys.add(StorageKeys.chat);
      expect((await restore(data)).rolledBack, isTrue);
      await settle();
      expect(bridge.scheduled, isEmpty);
      expect(bridge.cancelled, isEmpty);
      store.failWriteKeys.clear();
      store.writeLog.clear();
      final result = await restore(data);
      expect(result.ok, isTrue, reason: result.reason);
      await settle();
      final scheduled = bridge.scheduled.single;
      expect(scheduled.atMs, target);
      expect(scheduled.payload.todoId, 'future');
      expect(scheduled.payload.generation, 7);
      expect(publisher.published, isEmpty);
      final rows = (await service.todoStore.loadState()).tasks;
      expect(rows.first['ledger'], task('future')['ledger']);
      expect(rows.last['ledger'], consumed['ledger']);
      expect(
        store.writeLog.where((key) => key == StorageKeys.todo),
        hasLength(1),
      );
    });
  });

  test('同规则定时任务重复恢复旧包，扫描不再创建待办、日程或重复提醒', () async {
    const created = 1797177600000;
    const point = 1797210000000;
    final gateway = FakeNotifyGateway();
    final commands = TodoCommands(service.todoStore);
    final engine = ScheduledTaskEngine(
      ScheduledTaskEngineDeps(
        store: service.scheduledTaskStore,
        gateway: gateway,
        settings: () => const ReminderGlobalSettings(),
        zone: const FixedOffsetZone(),
        nowMs: () => 1797213600000,
        todoCommands: commands,
        scheduleCommands: ScheduleCommands(
          service.scheduleStore,
          todoCommands: commands,
        ),
      ),
    );
    final actions = <String, Map<String, dynamic>>{
      'create_todo': {'title': '买牛奶'},
      'create_schedule': {
        'title': '晨会',
        'startTime': '09:30',
        'endTime': '10:00',
      },
      'remind': {'body': '记得休息'},
    };
    final bytes = jsonEncode({
      'schemaVersion': 5,
      'scheduledTasks': _envelope('tasks', [
        for (final entry in actions.entries)
          {
            'id': 'st-${entry.key}',
            'title': '测试提醒',
            'status': 'active',
            'trigger': {'repeat': 'daily', 'time': '09:00'},
            'actionKind': entry.key,
            'action': entry.value,
            'createdAt': created,
            'updatedAt': created,
            'consumedThrough': created,
          },
      ]),
    });
    for (var round = 0; round < 3; round++) {
      expect((await restore(decodeBackupJson(bytes))).ok, isTrue);
      final loaded = (await service.scheduledTaskStore.loadState()).tasks;
      expect(loaded, hasLength(3));
      for (final row in loaded) {
        expect(row.consumedThrough, round == 0 ? created : point);
        expect(row.lastRunAt, round == 0 ? null : point);
        if (round != 0) expect(row.lastResult, 'success');
      }
      final report = await engine.runDueTasks();
      expect(report.state, 'ok');
      expect(report.executedCount, round == 0 ? 3 : 0);
      expect(report.failedCount, 0);
      expect(
        (await service.todoStore.loadState()).tasks.single['title'],
        '买牛奶',
      );
      expect(
        (await service.scheduleStore.loadState()).events.single.title,
        '晨会',
      );
      expect(gateway.shown, hasLength(3));
      expect(gateway.shown.where((item) => item.body == '记得休息'), hasLength(1));
    }
  });

  test('到点扫描等通知权限期间手动执行并重导扫描前的包，放行后按水位判已消费不重复执行', () async {
    const created = 1797177600000;
    const point = 1797210000000;
    const manual = 1797213600000;
    final gateway = _PermissionPausingGateway();
    final commands = TodoCommands(service.todoStore);
    final engine = ScheduledTaskEngine(
      ScheduledTaskEngineDeps(
        store: service.scheduledTaskStore,
        gateway: gateway,
        settings: () => const ReminderGlobalSettings(),
        zone: const FixedOffsetZone(),
        nowMs: () => manual,
        todoCommands: commands,
        scheduleCommands: ScheduleCommands(
          service.scheduleStore,
          todoCommands: commands,
        ),
      ),
    );
    final initial = {
      'schemaVersion': 5,
      'scheduledTasks': _envelope('tasks', [
        {
          'id': 'race',
          'title': '定时提醒',
          'status': 'active',
          'trigger': {'repeat': 'daily', 'time': '09:00'},
          'actionKind': 'create_todo',
          'action': {'title': '买牛奶'},
          'createdAt': created,
          'updatedAt': created,
          'consumedThrough': created,
        },
      ]),
    };
    expect((await restore(initial)).ok, isTrue);
    final scan = engine.runDueTasks();
    var beforeScan = <String, dynamic>{};
    try {
      await gateway.started.future.timeout(const Duration(seconds: 5));
      // 扫描已读完任务、停在权限读取上；此时导出的是扫描前的包。
      final exported = await service.exportBackup();
      expect(exported.ok, isTrue, reason: exported.reason);
      final data = decodeBackupJson(exported.json!)!;
      beforeScan = {
        'schemaVersion': data['schemaVersion'],
        'scheduledTasks': data['scheduledTasks'],
      };
      expect(
        beforeScan['scheduledTasks']['tasks'].single['consumedThrough'],
        created,
      );
      final run = await engine.runTaskNow(taskId: 'race');
      expect(run.verdict, scheduledTaskRunExecuted);
      expect((await service.todoStore.loadState()).tasks, hasLength(1));
      // 恢复保留本机较新的水位与执行时刻，updatedAt 回到包内旧值。
      expect((await restore(beforeScan)).ok, isTrue);
      final restored =
          (await service.scheduledTaskStore.loadState()).tasks.single;
      expect(restored.updatedAt, created);
      expect(restored.lastRunAt, manual);
      expect(restored.consumedThrough, manual);
    } finally {
      gateway.release.complete();
    }
    final report = await scan;
    expect(report.executedCount, 0);
    expect(report.runs.single.verdict, scheduledTaskRunAlreadyConsumed);
    expect(report.runs.single.executionPointMs, point);
    expect((await service.todoStore.loadState()).tasks, hasLength(1));
    final row = (await service.scheduledTaskStore.loadState()).tasks.single;
    expect(row.lastRunAt, manual);
    expect(row.consumedThrough, manual);
    expect(row.lastResult, 'success');
    expect(row.lastError, isNull);
  });

  for (final succeeds in [true, false]) {
    test('认领中真实导出的定时任务包不能覆盖同一执行点的确认结果，发布成功 $succeeds', () async {
      const created = 1797177600000;
      const point = 1797210000000;
      final gateway = _PendingTaskGateway()..showSucceeds = succeeds;
      final commands = TodoCommands(service.todoStore);
      final engine = ScheduledTaskEngine(
        ScheduledTaskEngineDeps(
          store: service.scheduledTaskStore,
          gateway: gateway,
          settings: () => const ReminderGlobalSettings(),
          zone: const FixedOffsetZone(),
          nowMs: () => 1797213600000,
          todoCommands: commands,
          scheduleCommands: ScheduleCommands(
            service.scheduleStore,
            todoCommands: commands,
          ),
        ),
      );
      final initial = {
        'schemaVersion': 5,
        'scheduledTasks': _envelope('tasks', [
          {
            'id': 'claim',
            'title': '定时提醒',
            'status': 'active',
            'trigger': {'repeat': 'daily', 'time': '09:00'},
            'actionKind': 'remind',
            'action': {'body': '记得休息'},
            'createdAt': created,
            'updatedAt': created,
            'consumedThrough': created,
          },
        ]),
      };
      expect((await restore(initial)).ok, isTrue);
      Future<Map<String, dynamic>> exportTask() async {
        final exported = await service.exportBackup();
        expect(exported.ok, isTrue, reason: exported.reason);
        final data = decodeBackupJson(exported.json!)!;
        return {
          'schemaVersion': data['schemaVersion'],
          'scheduledTasks': data['scheduledTasks'],
        };
      }

      final scan = engine.runDueTasks();
      late Map<String, dynamic> pending;
      try {
        await gateway.started.future.timeout(const Duration(seconds: 5));
        pending = await exportTask();
        final claim = pending['scheduledTasks']['tasks'].single;
        expect(claim['lastRunAt'], point);
        expect(claim['consumedThrough'], point);
        expect(claim['lastResult'], 'failed');
        expect(claim['lastError'], kScheduledTaskErrorClaimPending);
      } finally {
        gateway.release.complete();
      }
      final report = await scan;
      expect(report.executedCount, succeeds ? 1 : 0);
      expect(report.failedCount, succeeds ? 0 : 1);
      final confirmed = await exportTask();
      for (final localPending in [false, true]) {
        if (localPending) {
          // 反向恢复，用真实认领快照模拟本机在最终写盘前退出。
          store.seed(
            StorageKeys.scheduledTasks,
            jsonEncode(pending['scheduledTasks']),
          );
        }
        final incoming = localPending ? confirmed : pending;
        expect(
          (await restore(decodeBackupJson(jsonEncode(incoming)))).ok,
          isTrue,
        );
        final row = (await service.scheduledTaskStore.loadState()).tasks.single;
        expect(row.lastRunAt, point);
        expect(row.consumedThrough, point);
        expect(row.lastResult, succeeds ? 'success' : 'failed');
        expect(
          row.lastError,
          succeeds ? null : kScheduledTaskErrorPublishFailed,
        );
        expect(
          scheduledTaskLastResultLabel(row),
          succeeds
              ? '上次执行成功'
              : '上次执行失败：'
                    '${scheduledTaskReasonText(kScheduledTaskErrorPublishFailed)}',
        );
        expect((await engine.runDueTasks()).executedCount, 0);
        expect(gateway.attempts, 1);
      }
    });
  }

  for (final previousRun in [null, 1796605200000]) {
    test('实际扫描周一超窗后重导旧包，执行时刻 $previousRun 未变仍保留未执行原因', () async {
      const point = 1797210000000;
      final gateway = FakeNotifyGateway();
      final commands = TodoCommands(service.todoStore);
      final engine = ScheduledTaskEngine(
        ScheduledTaskEngineDeps(
          store: service.scheduledTaskStore,
          gateway: gateway,
          settings: () => const ReminderGlobalSettings(),
          zone: const FixedOffsetZone(),
          nowMs: () => 1797467400000,
          todoCommands: commands,
          scheduleCommands: ScheduleCommands(
            service.scheduleStore,
            todoCommands: commands,
          ),
        ),
      );
      final old = jsonEncode({
        'schemaVersion': 5,
        'scheduledTasks': _envelope('tasks', [
          {
            'id': 'weekly',
            'title': '每周提醒',
            'status': 'active',
            'trigger': {'repeat': 'weekly', 'time': '09:00', 'weekday': 1},
            'actionKind': 'remind',
            'action': {'body': '周一提醒'},
            'createdAt': 1796572800000,
            'updatedAt': 1796572800000,
            'consumedThrough': previousRun ?? 1797177600000,
            'lastRunAt': previousRun,
            if (previousRun != null) 'lastResult': 'success',
          },
        ]),
      });
      expect((await restore(decodeBackupJson(old))).ok, isTrue);
      final scan = await engine.runDueTasks();
      expect(scan.runs.single.reason, scheduledTaskSkipCatchUpExpired);
      expect(scan.runs.single.traceSaved, isTrue);
      final reason = scheduledTaskCatchUpExpiredError(
        executionDateKey: '2026-12-14',
        time: '09:00',
      );
      for (var i = 0; i < 2; i++) {
        expect((await restore(decodeBackupJson(old))).ok, isTrue);
        final row = (await service.scheduledTaskStore.loadState()).tasks.single;
        expect(row.consumedThrough, point);
        expect(row.lastRunAt, previousRun);
        expect(row.lastResult, 'failed');
        expect(row.lastError, reason);
        expect(scheduledTaskLastResultLabel(row), '上次执行失败：$reason');
        store.writeLog.clear();
        expect((await engine.runDueTasks()).executedCount, 0);
        expect(store.writeLog, isNot(contains(StorageKeys.scheduledTasks)));
        expect(gateway.shown, isEmpty);
      }
    });
  }

  test('同一暂停窗口回算错过次数后，旧包不把未执行改成成功', () async {
    final gateway = FakeNotifyGateway();
    final commands = TodoCommands(service.todoStore);
    final engine = ScheduledTaskEngine(
      ScheduledTaskEngineDeps(
        store: service.scheduledTaskStore,
        gateway: gateway,
        settings: () => const ReminderGlobalSettings(),
        zone: const FixedOffsetZone(),
        nowMs: () => 1797300000000,
        todoCommands: commands,
        scheduleCommands: ScheduleCommands(
          service.scheduleStore,
          todoCommands: commands,
        ),
      ),
    );
    final old = jsonEncode({
      'schemaVersion': 5,
      'scheduledTasks': _envelope('tasks', [
        {
          'id': 'paused',
          'title': '暂停提醒',
          'status': 'paused',
          'trigger': {'repeat': 'daily', 'time': '09:00'},
          'actionKind': 'remind',
          'action': {'body': '暂停提醒'},
          'createdAt': 1797091200000,
          'updatedAt': 1797177600000,
          'consumedThrough': 1797123600000,
          'lastRunAt': 1797123600000,
          'lastResult': 'success',
        },
      ]),
    });
    expect((await restore(decodeBackupJson(old))).ok, isTrue);
    expect((await engine.runDueTasks()).runs.single.missedCount, 2);
    expect((await restore(decodeBackupJson(old))).ok, isTrue);
    final row = (await service.scheduledTaskStore.loadState()).tasks.single;
    expect(row.lastResult, 'missed');
    expect(row.missedCount, 2);
    expect(scheduledTaskLastResultLabel(row), '暂停期间错过 2 次');
    expect(gateway.shown, isEmpty);
  });

  test('定时任务新包进度优先，同 id 换规则允许采用包内较早进度', () async {
    for (final (time, progress) in [
      ('09:00', 100),
      ('09:00', 200),
      ('10:00', 50),
    ]) {
      final data = _backup()['scheduledTasks'] as Map<String, dynamic>;
      final row = (data['tasks'] as List).single as Map<String, dynamic>;
      row['trigger']['time'] = time;
      row['consumedThrough'] = progress;
      row['lastRunAt'] = progress - 1;
      expect(
        (await restore({'schemaVersion': 5, 'scheduledTasks': data})).ok,
        isTrue,
      );
      final task = (await service.scheduledTaskStore.loadState()).tasks.single;
      expect(task.consumedThrough, progress);
      expect(task.lastRunAt, progress - 1);
    }
  });

  test('定时任务保留 consumedThrough，剔除 nextRunAt 和未确认草稿', () async {
    final data = _backup();
    final envelope = data['scheduledTasks'] as Map<String, dynamic>;
    final task =
        (envelope['tasks'] as List<dynamic>).single as Map<String, dynamic>;
    task['nextRunAt'] = 200;
    envelope['drafts'] = <dynamic>[
      <String, dynamic>{'title': '未确认'},
    ];
    service.scheduledTaskStore.setDraft('local', '本机会话草稿');
    for (var i = 0; i < 2; i++) {
      final result = await restore(data);
      expect(result.ok, isTrue, reason: result.failedKey);
      expect(result.entries['scheduledTasks']!.count, 1);
      final saved = _read(store, StorageKeys.scheduledTasks);
      expect(saved.keys.toSet(), <String>{'version', 'tasks', 'updatedAt'});
      expect(saved['updatedAt'], 9);
      final row =
          (saved['tasks'] as List<dynamic>).single as Map<String, dynamic>;
      expect(row['consumedThrough'], 100);
      expect(row.containsKey('nextRunAt'), isFalse);
      expect(service.scheduledTaskStore.getDraft('local'), '本机会话草稿');
    }
  });

  test('对话复用同一实例，截断后的条数与落盘一致，损坏留下原因', () async {
    await reject(
      <String, dynamic>{
        'schemaVersion': 5,
        'chat': <String, dynamic>{'version': 2, 'entries': <dynamic>[]},
      },
      'invalidKey',
      'chat',
    );
    expect(history.lastError, contains('版本较新'));
    final entries = List<Map<String, dynamic>>.generate(501, _entry);
    entries.last['voiceDeliveryPending'] = true;
    final result = await restore(<String, dynamic>{
      'schemaVersion': 5,
      'chat': _envelope('entries', entries),
    });
    expect(result.entries['chat'], (
      status: RestoreStatus.restored,
      count: 500,
      truncated: true,
    ));
    final saved = _read(store, StorageKeys.chat)['entries'] as List<dynamic>;
    expect(saved, hasLength(500));
    expect(saved.first['id'], 'c1');
    expect(saved.last['id'], 'c500');
    expect(
      (saved.last as Map<String, dynamic>).containsKey('voiceDeliveryPending'),
      isFalse,
    );
    expect(history.lastError, isNull);
  });

  test('主信封冷启动透传联动记录，无关写入后仍逐值相等', () async {
    for (final value in <Object>[
      <dynamic>[_link.toJson()],
      <dynamic>[
        _link.toJson(),
        <String, dynamic>{'status': 'bad'},
      ],
      '损坏的非列表',
    ]) {
      store.seed(
        StorageKeys.main,
        jsonEncode(<String, dynamic>{
          ...coreDefaults(),
          'crossDomainLinks': value,
        }),
      );
      setDB(null);
      final cold = _service(store);
      await cold.load();
      expect(getDB()!['crossDomainLinks'], value);
      final written = await cold.commit(() {
        final db = getDB()!;
        db['items'] = _backup()['items'];
        return cold.save(db, quiet: true);
      });
      expect(written, isTrue);
      expect(_read(store, StorageKeys.main)['crossDomainLinks'], value);
    }
  });

  test('主信封冷启动对缺失的联动键不补空表', () async {
    store.seed(StorageKeys.main, jsonEncode(coreDefaults()));
    setDB(null);
    await _service(store).load();
    expect(getDB()!.containsKey('crossDomainLinks'), isFalse);
  });

  test('注入联动严格解析，坏 rule 或 status 整库拒绝，同 id 恢复两次仍一条', () async {
    injectLinks();
    for (final field in <String>['rule', 'status']) {
      final bad = <dynamic>[
        _link.toJson(),
        <String, dynamic>{..._link.toJson(), field: 'bad'},
      ];
      await reject(
        _backup()..['crossDomainLinks'] = bad,
        'invalidKey',
        'crossDomainLinks',
      );
    }
    final changed = _link.copyWith(status: CrossDomainLinkStatus.dismissed);
    for (var i = 0; i < 2; i++) {
      final result = await restore(<String, dynamic>{
        'schemaVersion': 5,
        'crossDomainLinks': <dynamic>[changed.toJson()],
      });
      expect(result.ok, isTrue, reason: result.reason);
      expect(result.entries['crossDomainLinks']!.count, 1);
      expect(
        (await links.list()).single.status,
        CrossDomainLinkStatus.dismissed,
      );
      expect(_read(store, StorageKeys.main)['crossDomainLinks'], <dynamic>[
        changed.toJson(),
      ]);
      expect(store.has(StorageKeys.todo), isFalse);
    }
  });

  test('快照读取或写入失败拒绝启动，清空日志在途不消费', () async {
    final before = store.disk;
    for (final key in <String>[
      ...restoreStoreKeys.values,
      StorageKeys.dailyPlan,
      StorageKeys.chat,
      StorageKeys.chatArchiveIndex,
    ]) {
      store.failReadKeys.add(key);
      expect(
        (await restore(_backup())).reason,
        'snapshotReadFailed',
        reason: key,
      );
      expect(store.writeLog, isEmpty);
      _expectUnchanged(store, before);
      store.failReadKeys.clear();
    }
    store.failWriteKeys.add(RestoreSnapshot.key);
    final failed = await restore(_backup());
    expect(failed.reason, 'snapshotWriteFailed');
    expect(failed.rolledBack, isFalse);
    expect(store.writeLog, <String>[RestoreSnapshot.key]);
    _expectUnchanged(store, before);
    store.writeLog.clear();
    store.removeLog.clear();
    store.seed(StorageKeys.clearUndo, 'pending');
    await reject(_backup(), 'recoveryRequired');
  });

  test('本机主信封损坏或模块不可写按 mainReadFailed 拒绝', () async {
    for (final invalid in <String>[
      '{',
      jsonEncode(<String, dynamic>{...coreDefaults(), 'schemaVersion': 6}),
      jsonEncode(<String, dynamic>{...coreDefaults(), 'weights': false}),
      jsonEncode(<String, dynamic>{...coreDefaults(), 'ledgerEntries': false}),
    ]) {
      store.seed(StorageKeys.main, invalid);
      final before = store.disk;
      expect((await restore(_backup())).reason, 'mainReadFailed');
      expect(store.writeLog, isEmpty);
      _expectUnchanged(store, before);
    }
  });

  test('恢复重读窗口保持可读可写，新记账在恢复后执行且不弹失败提示', () async {
    store.pauseMain = true;
    final restoring = restore(_backup());
    await Future.any<void>(<Future<void>>[
      store.reading.future,
      restoring.then<void>((result) {
        if (!store.reading.isCompleted) {
          throw StateError('未进入重读 ${result.failedKey}');
        }
      }),
    ]);
    expect(service.readState, 'ok');
    expect(service.canWrite, isTrue);
    expect(() => links.ensureReadable('crossDomainLinks'), returnsNormally);
    var entered = false;
    final write = service.commit(() {
      entered = true;
      final db = getDB()!;
      (db['ledgerEntries'] as List<dynamic>).add(<String, dynamic>{
        'id': 'user',
        'type': 'expense',
        'amountFen': 300,
        'createdAt': 11,
      });
      return service.save(db, quiet: true);
    });
    await Future<void>.delayed(Duration.zero);
    expect(entered, isFalse);
    expect(service.lastFailToast, isNull);
    store.resume.complete();
    expect((await restoring).ok, isTrue);
    expect(await write, isTrue);
    expect(entered, isTrue);
    expect(service.lastFailToast, isNull);
    final rows =
        _read(store, StorageKeys.main)['ledgerEntries'] as List<dynamic>;
    expect(rows.map((row) => row['id']), <String>['l', 'user']);
  });

  for (final fail in <bool>[true, false]) {
    test('联动嵌套提交在恢复${fail ? '异常回滚' : '成功'}后统一刷新，后续普通提交继续通知', () async {
      injectLinks();
      final signals = <StorageChangeScope>[];
      final observed = <Object?>[];
      service.changeSignal.addListener((scope) {
        signals.add(scope);
        observed.add(getDB()!['threshold']);
      });
      await reject(_backup()..['notify'] = 'bad', 'invalidKey', 'notify');
      expect(signals, isEmpty);
      final chat = handlers['chat']!;
      if (fail) {
        handlers['chat'] = RestoreHandler(
          validate: chat.validate,
          withHistoryLock: chat.withHistoryLock,
          write: (_) async => throw StateError('模拟写入中断'),
        );
      }
      final data = _backup()
        ..['crossDomainLinks'] = <dynamic>[
          _link.copyWith(status: CrossDomainLinkStatus.dismissed).toJson(),
          <String, dynamic>{..._link.toJson(), 'id': 'another'},
        ];
      final result = await restore(data);
      expect(result.ok, !fail);
      expect(result.rolledBack, fail);
      expect(signals, <StorageChangeScope>[StorageChangeScope.all]);
      expect(observed, <Object?>[fail ? 7 : 15]);
      expect(service.readState, 'ok');
      expect(service.canWrite, isTrue);
      expect((await links.list()).length, fail ? 1 : 2);
      final written = await service.commit(() {
        final db = getDB()!;
        db['threshold'] = 30;
        return service.save(db, quiet: true);
      }, changeScope: StorageChangeScope.expiry);
      expect(written, isTrue);
      expect(signals.last, StorageChangeScope.expiry);
      expect(observed, <Object?>[fail ? 7 : 15, 30]);
    });
  }

  test('快照写后回读不一致就拒绝，旧数据原样保留', () async {
    final before = store.disk;
    store.damageSnapshot = true;
    final rejected = await restore(_backup());
    expect(rejected.reason, 'snapshotVerifyFailed');
    expect(store.writeLog, <String>[RestoreSnapshot.key]);
    _expectUnchanged(store, before);
  });

  test('每个物理写入点失败均回读还原旧值、撤销新增键并保留对话原文', () async {
    final before = store.disk;
    final memory = jsonEncode(getDB());
    final signals = <Object>[];
    service.changeSignal.addListener(signals.add);
    for (final key in <String>[
      StorageKeys.main,
      StorageKeys.prefsShadow,
      ...restoreStoreKeys.values,
      StorageKeys.chat,
    ]) {
      store.failWriteKeys.add(key);
      store.writeLog.clear();
      final result = await restore(_backup());
      expect(result.ok, isFalse, reason: key);
      expect(result.rolledBack, isTrue, reason: key);
      expect(result.reason, switch (key) {
        StorageKeys.main => 'mainWriteFailed',
        StorageKeys.prefsShadow => 'prefsWriteFailed',
        _ => 'writeFailed',
      });
      expect(
        result.entries.values.every(
          (e) => e.status == RestoreStatus.failed && e.count == 0,
        ),
        isTrue,
      );
      expect(store.writeLog.first, RestoreSnapshot.key);
      expect(store.writeLog, contains(key));
      expect(signals, <Object>[StorageChangeScope.all]);
      signals.clear();
      expect(jsonEncode(getDB()), memory);
      _expectUnchanged(store, before);
      store.failWriteKeys.clear();
    }
    expect(history.lastError, '恢复写入失败');
  });

  for (final fail in [false, true]) {
    test('对话写入暂停期间普通临期仓储和联动读者只看到旧库，后续失败 $fail', () async {
      injectLinks();
      final original = getDB();
      final reader = PersistedExpiryRepository(
        session: StorageSession(service),
      );
      final backup = _stageOneBackup();
      final added = {..._link.toJson(), 'id': 'cd-new', 'sourceId': 'i'};
      (backup['crossDomainLinks'] as List).add(added);
      store.pauseWrite = StorageKeys.chat;
      if (fail) store.failWriteKeys.add(StorageKeys.chat);
      final pending = restore(backup);
      try {
        await store.reading.future.timeout(const Duration(seconds: 5));
        expect(_read(store, StorageKeys.main)['items'].single['id'], 'i');
        expect(
          _read(store, StorageKeys.main)['crossDomainLinks'],
          hasLength(2),
        );
        expect(getDB(), same(original));
        expect((await reader.list()).single.id, 'old');
        expect(
          (await links.list()).single.status,
          CrossDomainLinkStatus.suggested,
        );
        expect(await links.find('cd-new'), isNull);
      } finally {
        store.resume.complete();
      }
      expect((await pending).ok, !fail);
      expect(identical(getDB(), original), fail);
      expect((await reader.list()).single.id, fail ? 'old' : 'i');
      expect((await links.list()).length, fail ? 1 : 2);
      expect((await links.find('cd-new')) != null, !fail);
      expect(
        _read(store, StorageKeys.main)['crossDomainLinks'],
        hasLength(fail ? 1 : 2),
      );
    });
  }

  for (final fail in [false, true]) {
    test('真实临期扫描在恢复暂停时启动，${fail ? '回滚后没有暂存库建议' : '提交后不覆盖确认决定'}', () async {
      injectLinks();
      const due = '2030-01-01';
      const id = 'cd-expiry_todo-source-2030-01-01';
      final item = <String, dynamic>{
        'id': 'source',
        'name': '临期物品',
        'directExpiry': due,
      };
      final old = <String, dynamic>{
        'schemaVersion': 5,
        'items': [if (!fail) item],
      };
      expect((await restore(old)).ok, isTrue);
      final original = store.disk[StorageKeys.main];
      final decision = {
        ..._link.toJson(),
        'id': id,
        'sourceId': 'source',
        'sourceDate': due,
        'status': 'confirmed',
        'targetTodoId': 'accepted',
        'decidedAtMs': 7,
      };
      final engine = CrossDomainEngine(
        services: buildPersistedToolServices(session: StorageSession(service)),
        links: links,
        settings: const CrossDomainSettings(),
        clock: () => DateTime(2029, 12, 31),
      );
      store.pauseWrite = StorageKeys.chat;
      if (fail) store.failWriteKeys.add(StorageKeys.chat);
      final pending = restore({
        'schemaVersion': 5,
        'items': [item],
        'crossDomainLinks': [if (!fail) decision],
        'chat': _backup()['chat'],
      });
      late Future<List<CrossDomainLink>> scan;
      var finished = false;
      try {
        await store.reading.future.timeout(const Duration(seconds: 5));
        expect(
          _read(store, StorageKeys.main)['items'].single['directExpiry'],
          due,
        );
        expect(await links.find(id), isNull);
        scan = engine.scanExpirySuggestions().whenComplete(() {
          finished = true;
        });
        await Future<void>.delayed(Duration.zero);
        expect(finished, isFalse);
      } finally {
        store.resume.complete();
      }
      final result = await pending;
      expect(result.ok, !fail);
      expect(result.rolledBack, fail);
      expect(await scan.timeout(const Duration(seconds: 5)), isEmpty);
      expect((await links.list()).length, fail ? 1 : 2);
      if (fail) {
        expect(store.disk[StorageKeys.main], original);
        expect(await links.find(id), isNull);
      } else {
        expect((await links.find(id))!.toJson(), decision);
        final rows = _read(store, StorageKeys.main)['crossDomainLinks'] as List;
        expect(rows.singleWhere((row) => row['id'] == id), decision);
      }
      expect((await service.todoStore.loadState()).tasks, isEmpty);
    });
  }

  test('联动提交后对话写失败，主信封和内存联动均还原', () async {
    injectLinks();
    final before = store.disk;
    store.failWriteKeys.add(StorageKeys.chat);
    final result = await restore(
      _backup()
        ..['crossDomainLinks'] = <dynamic>[
          _link.copyWith(status: CrossDomainLinkStatus.dismissed).toJson(),
        ],
    );
    expect(result.rolledBack, isTrue);
    expect(result.failedKey, 'chat');
    _expectUnchanged(store, before);
    expect((await links.list()).single.status, CrossDomainLinkStatus.suggested);
  });

  test('回滚自身失败不报成功，保留原始快照并阻止继续写主库', () async {
    store.failWriteKeys.add(StorageKeys.notes);
    store.failRemoveKeys.add(StorageKeys.todo);
    final before = store.disk;
    final signals = <StorageChangeScope>[];
    service.changeSignal.addListener(signals.add);
    final result = await restore(_backup());
    expect(result.reason, 'rollbackFailed');
    expect(signals, <StorageChangeScope>[StorageChangeScope.all]);
    expect(result.failedKey, 'notes');
    expect(result.rolledBack, isFalse);
    expect(service.canWrite, isFalse);
    expect(store.has(RestoreSnapshot.key), isTrue);
    final snapshot = _read(store, RestoreSnapshot.key);
    expect(snapshot[StorageKeys.main], before[StorageKeys.main]);
    expect(snapshot.containsKey(StorageKeys.todo), isTrue);
    expect(snapshot[StorageKeys.todo], isNull);
    expect(snapshot.containsKey(StorageKeys.aiKey), isFalse);
    expect(snapshot.containsKey(StorageKeys.clearUndo), isFalse);
    expect(store.disk[StorageKeys.main], before[StorageKeys.main]);
    expect(store.writeLog, isNot(contains(StorageKeys.clearUndo)));
    expect(snapshot['phase'], 'rollbackRequired');
    expect(snapshot['targets'], contains(StorageKeys.todo));
    final pending = store.disk;
    final cold = _service(store);
    final session = StorageSession(cold);
    expect((await session.load()).loadError, isTrue);
    expect(cold.canWrite, isFalse);
    expect(cold.gate.isOpen, isFalse);
    expect((await cold.exportBackup()).reason, 'recoveryRequired');
    expect((await cold.todoStore.loadState()).state, 'ioError');
    expect((await cold.notesStore.loadState()).state, 'ioError');
    expect((await cold.personalMemoryStore.loadState()).readable, isFalse);
    expect((await cold.scheduledTaskStore.loadState()).state, 'ioError');
    expect((await cold.clearAll()).ok, isFalse);
    await history.append(
      ChatHistoryEntry(
        id: 'during-recovery',
        role: 'user',
        text: '恢复中',
        createdAt: DateTime.utc(2030),
      ),
    );
    expect(history.lastError, isNotNull);
    expect((await cold.todoStore.mutate((tasks) => []))['ok'], isFalse);
    expect(
      (await cold.restoreBackup(_backup(), handlers)).reason,
      'snapshotPending',
    );
    _expectUnchanged(store, pending);
    store.failWriteKeys.clear();
    store.failRemoveKeys.clear();
    expect((await session.reloadFromDisk()).writable, isTrue);
    _expectUnchanged(store, before);
    expect((await cold.exportBackup()).ok, isTrue);
    expect((await cold.restoreBackup(_backup(), handlers)).ok, isTrue);
  });

  test('写完全部业务键后删除快照失败，原文保留，重建服务不覆盖，解除故障可重试', () async {
    injectLinks();
    injectArchives();
    final before = store.disk;
    final memory = jsonEncode(getDB());
    store.failRemoveKeys.add(RestoreSnapshot.key);
    final result = await restore(_fullBackup());
    expect(result.ok, isFalse);
    expect(result.rolledBack, isTrue);
    expect(result.reason, 'snapshotCleanupFailed');
    expect(
      result.entries.values.every((e) => e.status == RestoreStatus.failed),
      isTrue,
    );
    expect(
      store.writeLog,
      containsAll([
        StorageKeys.main,
        StorageKeys.prefsShadow,
        ...restoreStoreKeys.values,
        StorageKeys.chatArchiveIndex,
        StorageKeys.chatArchiveKey('a1'),
        StorageKeys.chat,
      ]),
    );
    expect(
      store.removeLog.where((key) => key == RestoreSnapshot.key),
      hasLength(2),
    );
    expect(jsonEncode(getDB()), memory);
    final retained = store.disk;
    final snapshot = retained.remove(RestoreSnapshot.key);
    expect(snapshot, isA<String>());
    expect(snapshot, store.firstSnapshot);
    expect(retained, before);
    expect(service.canWrite, isFalse);
    store.writeLog.clear();
    final cold = _service(store);
    expect((await cold.load()).loadError, isTrue);
    expect(
      (await cold.restoreBackup(_backup(), handlers)).reason,
      'snapshotPending',
    );
    expect(store.writeLog, isEmpty);
    expect(store.disk, {...before, RestoreSnapshot.key: snapshot});
    expect((await cold.exportBackup()).ok, isFalse);
    store.failRemoveKeys.clear();
    expect((await cold.load()).writable, isTrue);
    _expectUnchanged(store, before);
    expect((await cold.restoreBackup(_backup(), handlers)).ok, isTrue);
    expect(store.has(RestoreSnapshot.key), isFalse);
  });

  for (final (unknown, retained) in [
    (false, false),
    (true, false),
    (true, true),
  ]) {
    test('删除快照后异常，回读未知 $unknown，快照实际保留 $retained，无持久依据不逆向写', () async {
      final before = store.disk;
      store.interruptDiscard = true;
      store.keepOnInterrupt = retained;
      store.unreadableAfterDiscard = unknown;
      final result = await restore(_backup());
      expect(result.ok, !unknown);
      expect(result.reason, unknown ? 'snapshotCommitUnknown' : null);
      expect(result.rolledBack, isFalse);
      expect(service.canWrite, !unknown);
      expect(store.has(RestoreSnapshot.key), retained);
      expect(store.failWriteKeys, contains(StorageKeys.notes));
      expect(store.writeLog, [
        RestoreSnapshot.key,
        StorageKeys.main,
        StorageKeys.prefsShadow,
        ...restoreStoreKeys.values,
        StorageKeys.chat,
      ]);
      expect(
        store.removeLog,
        retained ? isEmpty : equals([RestoreSnapshot.key]),
      );
      _expectBusinessValues(_independentDisk(store));
      expect(_read(store, StorageKeys.main)['threshold'], 15);
      final forward = store.disk;
      if (unknown) {
        expect((await service.exportBackup()).ok, isFalse);
        expect((await service.notesStore.loadState()).state, 'ioError');
        expect((await _service(store).load()).loadError, isTrue);
        _expectUnchanged(store, forward);
      }
      store.failReadKeys.clear();
      store.failWriteKeys.clear();
      final cold = _service(store);
      expect((await cold.load()).writable, isTrue);
      expect(store.has(RestoreSnapshot.key), isFalse);
      _expectUnchanged(store, retained ? before : forward);
      expect(getDB()!['threshold'], retained ? 7 : 15);
      if (!retained) _expectBusinessValues(_independentDisk(store));
      expect((await cold.exportBackup()).ok, isTrue);
    });
  }

  test('恢复快照阶段未知或写集含未授权键，启动只隔离，不重放也不删除', () async {
    for (final corrupt in [
      'phase',
      StorageKeys.dailyPlan,
      StorageKeys.clearUndo,
    ]) {
      final data = <String, dynamic>{
        'version': 1,
        'phase': 'rollbackRequired',
        'targets': [StorageKeys.main],
        for (final key in [
          StorageKeys.main,
          StorageKeys.prefsShadow,
          StorageKeys.chat,
          StorageKeys.chatArchiveIndex,
          StorageKeys.dailyPlan,
          ...restoreStoreKeys.values,
        ])
          key: null,
      };
      if (corrupt == 'phase') {
        data['phase'] = 'unknown';
      } else {
        // 非法目标有原值，若只检查 containsKey 就会真的写回并删除快照。
        data['targets'] = [corrupt];
        data[corrupt] = '{"old":true}';
      }
      store.seed(RestoreSnapshot.key, jsonEncode(data));
      final before = store.disk;
      final cold = _service(store);
      expect((await cold.load()).loadError, isTrue);
      expect(cold.gate.isOpen, isFalse);
      expect((await cold.exportBackup()).ok, isFalse);
      _expectUnchanged(store, before);
      expect(store.writeLog, isEmpty);
      expect(store.removeLog, isEmpty);
    }
  });

  for (final fail in <bool>[false, true]) {
    test('恢复${fail ? '回滚' : '提交'}后才执行排队记账和导出，用户写入不丢', () async {
      final writing = Completer<void>();
      final resume = Completer<void>();
      final chat = handlers['chat']!;
      handlers['chat'] = RestoreHandler(
        validate: chat.validate,
        withHistoryLock: chat.withHistoryLock,
        write: (value) async {
          writing.complete();
          await resume.future;
          if (fail) throw StateError('注入中途写入异常');
          return chat.write(value);
        },
      );
      final restoring = restore(_backup());
      await Future.any<void>(<Future<void>>[
        writing.future,
        restoring.then<void>((result) {
          if (!writing.isCompleted) {
            throw StateError('未到写入点 ${result.reason} ${result.failedKey}');
          }
        }),
      ]);
      final snapshot = _read(store, RestoreSnapshot.key);
      expect(snapshot[StorageKeys.notes], isNotNull);
      expect(snapshot[StorageKeys.todo], isNull);
      expect(snapshot[StorageKeys.chat], isNotNull);
      expect(_read(store, StorageKeys.main)['threshold'], 15);
      var entered = false;
      final write = service.commit(() {
        entered = true;
        final db = getDB()!;
        (db['ledgerEntries'] as List<dynamic>).add(<String, dynamic>{
          'id': 'after',
          'type': 'expense',
          'amountFen': 500,
          'createdAt': 2,
          'date': '2020-01-01',
        });
        return service.save(db, quiet: true);
      });
      final exporting = service.exportBackup();
      await Future<void>.delayed(Duration.zero);
      expect(entered, isFalse);
      resume.complete();
      final result = await restoring;
      expect(result.ok, !fail);
      expect(result.rolledBack, fail);
      expect(await write, isTrue);
      expect(entered, isTrue);
      final exported = await exporting;
      expect(exported.ok, isTrue, reason: exported.reason);
      final data = decodeBackupJson(exported.json!)!;
      final ledger = data['ledgerEntries'] as List<dynamic>;
      expect(ledger.map((row) => row['id']), <String>[if (!fail) 'l', 'after']);
      expect(data['threshold'], fail ? 7 : 15);
      expect(data['notes']['notes'], hasLength(fail ? 1 : 2));
      expect(data['chat']['entries'][0]['id'], fail ? 'c9' : 'c1');
      expect(store.has(RestoreSnapshot.key), isFalse);
      expect(store.writeLog, isNot(contains(StorageKeys.clearUndo)));
    });
  }

  for (final fail in [false, true]) {
    test('快照后真实追加排在整段恢复${fail ? '回滚' : '提交'}之后，新消息恰好一次', () async {
      final writing = Completer<void>();
      final release = Completer<void>();
      final chat = handlers['chat']!;
      handlers['chat'] = RestoreHandler(
        validate: chat.validate,
        withHistoryLock: chat.withHistoryLock,
        write: (value) async {
          writing.complete();
          await release.future;
          final written = await chat.write(value);
          return written && !fail; // 失败分支模拟实际落盘后返回失败。
        },
      );
      final restoring = restore(_backup());
      await Future.any([
        writing.future,
        restoring.then((r) {
          if (!writing.isCompleted) throw StateError('未到写入点 ${r.reason}');
        }),
      ]);
      expect(
        _read(store, RestoreSnapshot.key)[StorageKeys.chat],
        store.disk[StorageKeys.chat],
      );
      final append = history.append(
        ChatHistoryEntry(
          id: 'after',
          role: 'agent',
          text: '并发简报',
          createdAt: DateTime.utc(2030),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(store.writeLog, isNot(contains(StorageKeys.chat)));
      release.complete();
      final result = await restoring;
      expect(result.ok, !fail);
      expect(result.rolledBack, fail);
      await append;
      await history.writesDone;
      await service.queue.drain();
      expect(history.lastError, isNull);
      final rows = (await history.loadOlder()).entries;
      expect(rows.map((e) => e.id), [fail ? 'c9' : 'c1', 'after']);
      expect(rows.last.text, '并发简报');
      expect(store.has(RestoreSnapshot.key), isFalse);
    });
  }

  test('归档和删除在恢复提交后依次执行，索引与正文均不被旧快照覆盖', () async {
    injectLinks();
    injectArchives();
    final chat = handlers['chat']!;
    final writing = Completer<void>();
    final release = Completer<void>();
    handlers['chat'] = RestoreHandler(
      validate: chat.validate,
      withHistoryLock: chat.withHistoryLock,
      write: (value) async {
        writing.complete();
        await release.future;
        return chat.write(value);
      },
    );
    final restoring = restore(_fullBackup());
    await Future.any([
      writing.future,
      restoring.then((r) {
        if (!writing.isCompleted) throw StateError('未到写入点 ${r.reason}');
      }),
    ]);
    final archive = history.archiveCurrent();
    final deletion = history.deleteArchive('a1');
    await Future<void>.delayed(Duration.zero);
    expect(store.has(StorageKeys.chatArchiveKey('a1')), isTrue);
    expect(store.removeLog, isEmpty);
    release.complete();
    expect((await restoring).ok, isTrue);
    final newTopic = (await archive)!;
    await deletion;
    await history.writesDone;
    expect((await history.listArchives()).single.id, newTopic.id);
    expect((await history.loadArchive(newTopic.id)).single.id, 'c1');
    expect(store.has(StorageKeys.chatArchiveKey('a1')), isFalse);
    expect(store.has(StorageKeys.chat), isFalse);
  });

  test('缺少私有主库写口的联动处理器在快照之前拒绝，不执行旧写回调', () async {
    injectLinks();
    final valid = handlers['crossDomainLinks']!;
    handlers['crossDomainLinks'] = RestoreHandler(
      validate: valid.validate,
      write: (_) async => fail('不能让旧处理器访问已发布的主库'),
    );
    await reject(_stageOneBackup(), 'missingHandler', 'crossDomainLinks');
  });

  test('拒绝非 JSON、非对象、无业务数据和不认识的键', () async {
    for (final text in <String>['', '{', 'null', '[]', 'true', '"文本"']) {
      final data = decodeBackupJson(text);
      expect(data, isNull);
      await reject(data, 'invalidBackup');
    }
    await reject(<dynamic>[], 'invalidBackup');
    await reject(<String, dynamic>{'schemaVersion': 5}, 'emptyBackup');
    await reject(_backup()..['unrecognized'] = true, 'unknownKey');
    await reject(_backup()..['dailyPlan'] = <String, dynamic>{}, 'unknownKey');
    await reject(_backup()..['scheduled_tasks'] = <dynamic>[], 'unknownKey');
    await reject(_backup()..['aiKey'] = null, 'unknownKey');
    handlers.clear();
    await reject(_backup(), 'missingHandler', 'chat');
  });

  group('真实目录中的恢复和跨引擎事务', () {
    late Directory directory;
    setUp(() async {
      directory = await Directory.systemTemp.createTemp('cc-restore-');
      addTearDown(() => directory.delete(recursive: true));
    });

    test('设置按白名单导出，v0 迁移，旧包缺设置时保留本机值', () async {
      const theme = 'cc_helper.theme_mode';
      const island = 'cc.island.preferences.v1';
      const notifications = 'cc_helper.todo_notify_children';
      SharedPreferences.setMockInitialValues({
        theme: 'dark',
        island: '{}',
        notifications: '[{"id":123}]',
        'private': 'local',
        'cc_helper.cloud_asr': true,
      });
      final prefs = await SharedPreferences.getInstance();
      final service = _service(FileRawStore(directory));
      await service.load();
      final exported = await service.exportBackup();
      expect(exported.ok, isTrue, reason: exported.reason);
      final payload = jsonDecode(exported.json!) as Map<String, dynamic>;
      expect(payload['settings'], {
        'version': 1,
        'values': {theme: 'dark', island: '{}'},
      });
      Future<StorageRestoreResult> apply(Map<String, dynamic> values) => service
          .restoreBackup(<String, dynamic>{'schemaVersion': 5, ...values}, {});
      expect(
        (await apply({
          'settings': {
            'version': 0,
            'prefs': {theme: 'light'},
          },
        })).ok,
        isTrue,
      );
      expect(prefs.getString(theme), 'light');
      expect(prefs.containsKey(island), isFalse);
      expect(prefs.getString('private'), 'local');
      expect(
        (await apply({
          'settings': {
            'version': 1,
            'values': {'private': 'remote'},
          },
        })).ok,
        isFalse,
      );
      expect((await apply({'threshold': 15})).ok, isTrue);
      expect(prefs.getString(theme), 'light');
      expect((await apply({'settings': payload['settings']})).ok, isTrue);
      expect(prefs.getString(theme), 'dark');
      expect(prefs.getString(island), '{}');
      expect(prefs.getString(notifications), '[{"id":123}]');
      expect(prefs.getBool('cc_helper.cloud_asr'), isTrue);
    });

    for (final outcome in ['ok', 'failed', 'exit']) {
      test('独立 isolate 首发暂停时前台恢复不抢投，首发 $outcome 后跨会话只补一次', () async {
        final files = FileRawStore(directory);
        final foreground = _service(files);
        expect((await foreground.load()).writable, isTrue);
        final bytes = jsonEncode({
          'schemaVersion': 5,
          'todo': {
            'version': 4,
            'updatedAt': 9,
            'tasks': [
              {
                'id': 'shared',
                'title': '跨引擎提醒',
                'createdAt': 1,
                'deadlineRevision': 1,
                'dueISO': '2030-06-25',
                'dueTime': '18:00',
                'reminder': {'mode': 'atDeadline'},
                'ledger': {
                  'state': 'scheduled',
                  'generation': 7,
                  'plannedAtEpoch': DateTime.utc(
                    2030,
                    6,
                    25,
                    10,
                  ).millisecondsSinceEpoch,
                  'plannedAtZone': 'Asia/Shanghai',
                },
              },
            ],
          },
        });
        Future<void> importAgain() async {
          final result = await foreground.restoreBackup(
            decodeBackupJson(bytes),
            const {},
          );
          expect(result.ok, isTrue, reason: result.reason);
        }

        await importAgain();
        final events = ReceivePort();
        final exited = ReceivePort();
        final exit = exited.first.timeout(const Duration(seconds: 15));
        final messages = StreamIterator<dynamic>(events);
        final worker = await Isolate.spawn(
          _backgroundFirstPublish,
          (directory.path, events.sendPort),
          onError: events.sendPort,
          onExit: exited.sendPort,
        );
        addTearDown(() async {
          worker.kill(priority: Isolate.immediate);
          await exit;
          await messages.cancel();
          events.close();
          exited.close();
        });
        expect(
          await messages.moveNext().timeout(const Duration(seconds: 5)),
          isTrue,
        );
        final release = messages.current as SendPort;
        final initial = await foreground.todoStore.loadState();
        final first = initial.deliveries['shared']!;
        expect(first.pending, isTrue);
        expect(first.retry, isFalse);
        expect(
          first.consumedAt,
          DateTime.utc(2030, 6, 25, 10, 0, 20).millisecondsSinceEpoch,
        );
        expect(first.revision, 1);
        expect(first.generation, 7);
        final publisher = FakeTodoReminderPublisher(publishSucceeds: false);
        Future<ReconcileReport> reconcile(StorageService service) =>
            RecoveryReconciler(
              deps: _fileAlarmDeps(service, publisher, 27),
              switchReader: () async => true,
            ).reconcile(source: 'backup');
        await importAgain();
        expect(
          (await reconcile(foreground)).entries.single.reason,
          'publishInFlight',
        );
        final during = await foreground.todoStore.loadState();
        expect(during.deliveries['shared'], first);
        expect(during.tasks.single['ledger'], initial.tasks.single['ledger']);
        expect(publisher.published, isEmpty);
        final exported = await foreground.exportBackup();
        expect(exported.ok, isTrue);
        expect(
          jsonDecode(exported.json!)['todo'].containsKey('localDeliveries'),
          isFalse,
        );
        if (outcome == 'exit') {
          worker.kill(priority: Isolate.immediate);
        } else {
          release.send(outcome == 'ok');
          expect(
            await messages.moveNext().timeout(const Duration(seconds: 5)),
            isTrue,
          );
          expect(messages.current, 1);
        }
        await exit;
        final after = await foreground.todoStore.loadState();
        if (outcome == 'failed') {
          expect(after.deliveries['shared']!.pending, isFalse);
          expect(after.deliveries['shared']!.retry, isFalse);
        }
        if (outcome == 'exit') expect(after.deliveries['shared'], first);
        if (outcome == 'ok') expect(after.deliveries, isEmpty);
        // 两个新会话同时争用同一认领，随后重导旧包，再新建第三个会话对账。
        final reports = await Future.wait([
          reconcile(_service(FileRawStore(directory))),
          reconcile(_service(FileRawStore(directory))),
        ]);
        final expected = outcome == 'ok' ? 0 : 1;
        expect(
          reports.where(
            (report) => report.entries.single.action == 'republish',
          ),
          hasLength(expected),
        );
        expect(publisher.published, hasLength(expected));
        await importAgain();
        final finalReport = await reconcile(_service(FileRawStore(directory)));
        expect(
          finalReport.entries.single.reason,
          outcome == 'ok' ? 'consumed:ok' : 'republishAlreadyAttempted',
        );
        expect(publisher.published, hasLength(expected));
        final latest = await foreground.todoStore.loadState();
        final ledger = latest.tasks.single['ledger'];
        expect(ledger['consumedAtEpoch'], first.consumedAt);
        expect(
          ledger['publishState'],
          outcome == 'ok' ? 'ok' : 'publishFailed',
        );
        if (outcome != 'ok') {
          expect(latest.deliveries['shared']!.retry, isTrue);
          expect(latest.deliveries['shared']!.pending, isFalse);
        }
      });
    }

    Future<({Isolate worker, SendPort release, Future<dynamic> exit})>
    hold() async {
      final ready = ReceivePort();
      final exited = ReceivePort();
      final exit = exited.first.timeout(const Duration(seconds: 15));
      final worker = await Isolate.spawn(
        _holdDirectory,
        (directory.path, ready.sendPort),
        onExit: exited.sendPort,
        onError: ready.sendPort,
      );
      addTearDown(() async {
        worker.kill(priority: Isolate.immediate);
        await exit;
        ready.close();
        exited.close();
      });
      final release = await ready.first.timeout(const Duration(seconds: 5));
      return (worker: worker, release: release as SendPort, exit: exit);
    }

    for (final operation in ['write', 'rename']) {
      test('登记 $operation 失败拒绝业务回调，移除故障后同进程能立即重新取锁', () async {
        final holder = '${directory.path}/.raw-store-holder';
        final obstruction = Directory(
          operation == 'write' ? '$holder.tmp' : holder,
        );
        await obstruction.create();
        var calls = 0;
        await expectLater(
          FileRawStore(directory).transaction(() async {
            calls++;
          }),
          throwsA(
            isA<RawStoreTransactionException>().having(
              (error) => error.code,
              'code',
              'ioError',
            ),
          ),
        );
        expect(calls, 0);
        expect(await obstruction.exists(), isTrue);
        await obstruction.delete();
        expect(await File('$holder.tmp').exists(), isFalse);
        await FileRawStore(directory)
            .transaction(() async {
              expect(await File(holder).exists(), isTrue);
              calls++;
            })
            .timeout(const Duration(seconds: 2));
        expect(calls, 1);
        expect(await File(holder).exists(), isFalse);
      });
    }

    for (final count in [1, 2]) {
      test('同进程持锁 isolate 退出后 $count 个等待者在原超时内分别进入一次', () async {
        final owner = await hold();
        final holder = File('${directory.path}/.raw-store-holder');
        final original = await holder.readAsString();
        final entered = <int>[];
        var inside = false;
        final waits = [
          for (var i = 0; i < count; i++)
            FileRawStore(directory).transaction(() async {
              expect(inside, isFalse);
              inside = true;
              entered.add(i);
              await Future<void>.delayed(const Duration(milliseconds: 25));
              inside = false;
            }),
        ];
        await Future<void>.delayed(const Duration(seconds: 1));
        expect(entered, isEmpty);
        expect(await holder.readAsString(), original);
        owner.worker.kill(priority: Isolate.immediate);
        await owner.exit;
        await Future.wait(waits).timeout(const Duration(seconds: 5));
        expect(entered, unorderedEquals(List.generate(count, (i) => i)));
        expect(await holder.exists(), isFalse);
      });
    }

    test('活跃 isolate 持锁四秒不被接管，正常退出清理本次登记', () async {
      final owner = await hold();
      final holder = File('${directory.path}/.raw-store-holder');
      final original = await holder.readAsString();
      var entered = 0;
      final waiting = FileRawStore(directory).transaction(() async {
        entered++;
      });
      await Future<void>.delayed(const Duration(seconds: 4));
      expect(entered, 0);
      expect(await holder.readAsString(), original);
      owner.release.send(null);
      await owner.exit;
      await waiting;
      expect(entered, 1);
      expect(await holder.exists(), isFalse);
    });

    test('登记属于另一进程时等到超时也不得接管或清理登记', () async {
      final owner = await hold();
      final holder = File('${directory.path}/.raw-store-holder');
      final original = await holder.readAsString();
      final foreign = jsonDecode(original) as Map<String, dynamic>;
      foreign['pid'] = pid + 1;
      await holder.writeAsString(jsonEncode(foreign));
      var calls = 0;
      await expectLater(
        FileRawStore(directory).transaction(() async {
          calls++;
        }),
        throwsA(
          isA<RawStoreTransactionException>().having(
            (error) => error.code,
            'code',
            'lockTimeout',
          ),
        ),
      );
      expect(calls, 0);
      expect(await holder.readAsString(), jsonEncode(foreign));
      await holder.writeAsString(original);
      owner.release.send(null);
      await owner.exit;
      expect(await holder.exists(), isFalse);
    });

    test('自举补写设备标识前主库已恢复，保留新数据与已生成标识', () async {
      final files = FileRawStore(directory);
      final background = _service(files);
      final initial = await background.load();
      expect(initial.deviceIdFresh, isTrue);
      final staleId = initial.db!['deviceId'] as String;
      final data = _backup();
      final restored = {
        ...coreDefaults(),
        'deviceId': 'already-persisted',
        for (final key in ['items', 'ledgerEntries', 'weights', 'categories'])
          key: data[key],
        'crossDomainLinks': [_link.toJson()],
      };
      await files.write(StorageKeys.main, jsonEncode(restored));
      final prefs = jsonEncode({
        'everAdded': 3,
        'deviceId': 'already-persisted',
      });
      await files.write(StorageKeys.prefsShadow, prefs);
      expect(await background.persistFreshDeviceId(staleId), isTrue);
      expect((await files.read(StorageKeys.main)).value, jsonEncode(restored));
      expect((await files.read(StorageKeys.prefsShadow)).value, prefs);
      expect(getDB()!['deviceId'], 'already-persisted');
    });

    for (final action in ['scan', 'bits', 'ack']) {
      for (final mode in [
        'same',
        'deleted',
        'rescheduled',
        'acknowledged',
        if (action == 'scan') 'threshold',
      ]) {
        test('后台独立 isolate 装载旧库，恢复后 $action 只合并未变目标 $mode', () async {
          final files = FileRawStore(directory);
          final old = <String, dynamic>{
            'id': 'old',
            'name': '旧物品',
            'directExpiry': '2030-05-10',
            'alerted': 'T7',
          };
          expect(
            await files.write(
              StorageKeys.main,
              jsonEncode({
                ...coreDefaults(),
                'deviceId': 'alert-test',
                'items': [old],
                'crossDomainLinks': [_link.toJson()],
              }),
            ),
            isTrue,
          );
          final foreground = _service(files);
          expect((await foreground.load()).writable, isTrue);
          final updates = ReceivePort();
          final results = StreamIterator<dynamic>(updates);
          final exited = ReceivePort();
          final exit = exited.first;
          final worker = await Isolate.spawn(
            _backgroundAlerts,
            (directory.path, updates.sendPort, action),
            onExit: exited.sendPort,
            onError: updates.sendPort,
          );
          try {
            expect(
              await results.moveNext().timeout(const Duration(seconds: 5)),
              isTrue,
            );
            final resume = results.current as SendPort;
            final data = _backup();
            final result = await foreground.restoreBackup({
              'schemaVersion': 5,
              if (action == 'ack' || mode == 'threshold')
                'threshold': data['threshold'],
              for (final key in [
                'categories',
                'ledgerEntries',
                'weights',
                'weightSettings',
              ])
                key: data[key],
              'items': [
                ...data['items'] as List,
                if (mode != 'deleted')
                  {
                    ...old,
                    if (mode == 'rescheduled') 'directExpiry': '2030-05-23',
                    if (mode == 'acknowledged') 'ackAt': 300,
                  },
              ],
            }, {});
            expect(result.ok, isTrue, reason: result.reason);
            final expected = jsonDecode(
              (await files.read(StorageKeys.main)).value as String,
            ) as Map<String, dynamic>;
            final prefs = (await files.read(StorageKeys.prefsShadow)).value;
            resume.send(null);
            expect(
              await results.moveNext().timeout(const Duration(seconds: 5)),
              isTrue,
            );
            expect(results.current, mode == 'same');
            final actual = jsonDecode(
              (await files.read(StorageKeys.main)).value as String,
            ) as Map<String, dynamic>;
            if (mode == 'same') {
              if (action != 'ack') {
                expected['items'].last['alerted'] = 'T7|3';
                if (action == 'bits') expected['items'].last['handledAt'] = 500;
              } else {
                expect(actual['items'].last['ackAt'], isA<int>());
                expected['items'].last['ackAt'] = actual['items'].last['ackAt'];
              }
            }
            expect(actual, expected);
            expect(actual['crossDomainLinks'], [_link.toJson()]);
            expect((await files.read(StorageKeys.prefsShadow)).value, prefs);
          } finally {
            worker.kill(priority: Isolate.immediate);
            await exit.timeout(const Duration(seconds: 5));
            await results.cancel();
            updates.close();
            exited.close();
          }
        });
      }
    }

    for (final firstRestore in [true, false]) {
      test('日程认领与恢复共用目录事务，恢复先行 $firstRestore，不覆盖新增或复活删除', () async {
        final files = FileRawStore(directory);
        final background = _PauseScheduleFiles(directory, firstRestore);
        final foreground = _service(files);
        expect((await foreground.load()).writable, isTrue);
        const event = ScheduleEvent(
          id: 's',
          title: '会议',
          startDate: '2030-06-25',
          startTime: '18:00',
          createdAt: 1,
          updatedAt: 10,
          reminder: {'mode': 'atDeadline'},
        );
        final point = DateTime.utc(2030, 6, 25, 10).millisecondsSinceEpoch;
        expect(
          await files.write(
            StorageKeys.schedule,
            jsonEncode(
              _envelope('events', [
                event.toMap(),
                {...event.toMap(), 'id': 'removed'},
              ]),
            ),
          ),
          isTrue,
        );
        final commands = ScheduleCommands(
          ScheduleStore(rawStore: background, queue: SerialWriteQueue()),
        );
        final claim = commands.markReminded('s', point, expectedEvent: event);
        await background.paused.future.timeout(const Duration(seconds: 5));
        final next = event.copyWith(updatedAt: 20, startTime: '20:00');
        final restoring = foreground.restoreBackup({
          'schemaVersion': 5,
          'schedule': _envelope('events', [
            next.toMap(),
            {...event.toMap(), 'id': 'new'},
          ]),
        }, {});
        try {
          if (firstRestore) {
            expect(
              (await restoring.timeout(const Duration(seconds: 5))).ok,
              isTrue,
            );
          } else {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            expect(
              (await files.read(RestoreSnapshot.key)).state,
              RawReadState.absent,
            );
          }
        } finally {
          background.resume.complete();
        }
        expect((await claim).ok, !firstRestore);
        expect((await restoring).ok, isTrue);
        final rows = (await foreground.scheduleStore.loadState()).events;
        expect(rows.map((e) => e.id), ['s', 'new']);
        expect(rows.first.updatedAt, 20);
        expect(rows.first.startTime, '20:00');
        expect(rows.first.lastRemindedAtMs, isNull);
        expect(
          (await commands.markReminded('s', point, expectedEvent: event)).ok,
          isFalse,
        );
        expect(
          (await commands.markReminded(
            's',
            point,
            expectedEvent: rows.first,
            currentBasePoint: (_) => point + 7200000,
          )).ok,
          isFalse,
        );
        final accepted = await commands.markReminded(
          's',
          point + 7200000,
          expectedEvent: rows.first,
        );
        expect(accepted.ok, isTrue);
        expect(
          (await commands.markReminded(
            's',
            point + 7200000,
            expectedEvent: rows.first,
          )).ok,
          isFalse,
        );
        final claimed =
            (accepted.data as Map<String, dynamic>)['claimed'] as ScheduleEvent;
        final replacement = claimed.copyWith(
          updatedAt: claimed.updatedAt + 1,
          title: '新版本已认领',
        );
        expect(
          (await foreground.restoreBackup({
            'schemaVersion': 5,
            'schedule': _envelope('events', [
              replacement.toMap(),
              rows.last.toMap(),
            ]),
          }, {})).ok,
          isTrue,
        );
        expect(
          (await commands.unmarkReminded(
            's',
            point + 7200000,
            expectedClaim: claimed,
          )).ok,
          isFalse,
        );
        final after = (await foreground.scheduleStore.loadState()).events;
        expect(after.map((e) => e.id), ['s', 'new']);
        expect(after.first.toMap(), replacement.toMap());
      });
    }

    test('两端均已装载，前台回滚失败后，后台不能读取、写入或报告通知完成', () async {
      final writer = _FailedRollbackFiles(directory);
      final second = _SnapshotReadFiles(directory);
      final foreground = _service(writer);
      final background = _service(second);
      expect((await foreground.load()).writable, isTrue);
      expect((await background.load()).writable, isTrue);
      expect((await background.todoStore.loadState()).state, 'empty');
      final result = await foreground.restoreBackup({
        'schemaVersion': 5,
        'todo': _backup()['todo'],
        'notes': _backup()['notes'],
      }, {});
      expect(result.reason, 'rollbackFailed');
      final snapshot = await second.read(RestoreSnapshot.key);
      final partial = await second.read(StorageKeys.todo);
      expect(snapshot.state, RawReadState.present);
      expect(jsonDecode(partial.value! as String)['tasks'].single['id'], 't');
      expect((await background.todoStore.loadState()).state, 'ioError');
      var entered = false;
      final mutation = await background.todoStore.mutate((tasks) {
        entered = true;
        return [];
      });
      expect(mutation['ok'], isFalse);
      expect(entered, isFalse);
      final retire = _RetireLog();
      final journal = TodoCompleteJournal('${directory.path}/intent.json');
      final completion = await TodoCompleteTransaction(
        store: background.todoStore,
        journal: journal,
        notifications: retire,
      ).run(todoId: 't', deadlineRevision: 1, generation: 0);
      expect(completion.status, 'failed');
      expect(completion.reason, 'busy');
      expect(retire.retired, isEmpty);
      expect(await journal.statusOf(todoCompleteOpId('t', 1)), 'intent');
      expect((await second.read(StorageKeys.todo)).value, partial.value);
      expect((await second.read(RestoreSnapshot.key)).value, snapshot.value);
      final cold = _service(FileRawStore(directory));
      expect((await cold.load()).writable, isTrue);
      expect((await background.todoStore.loadState()).state, 'empty');
      second.unreadable = true;
      expect((await background.todoStore.loadState()).state, 'ioError');
      expect((await background.todoStore.mutate((tasks) => []))['ok'], isFalse);
      expect((await second.read(StorageKeys.todo)).state, RawReadState.absent);
      second.unreadable = false;
      expect((await background.todoStore.mutate((tasks) => []))['ok'], isTrue);
    });

    test('跨进程持锁不可抢占，进程中断后新服务直接取锁回滚未提交快照', () async {
      final files = FileRawStore(directory);
      final notes = files.fileFor(StorageKeys.notes);
      final snapshot = files.fileFor(RestoreSnapshot.key);
      final old = store.disk[StorageKeys.notes]! as String;
      final pending = jsonEncode(_backup()['notes']);
      expect(await files.write(StorageKeys.notes, old), isTrue);
      await files.transaction(
        () => RestoreSnapshot.snapshot(files, targets: {StorageKeys.notes}),
      );
      await snapshot.rename('${snapshot.path}.staged');
      await File('${notes.path}.staged').writeAsString(pending, flush: true);
      final child = await _startLockOwner(directory, snapshot, notes);
      final stderr = child.stderr.transform(utf8.decoder).join();
      var exited = false;
      try {
        final ready = await child.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .first
            .timeout(const Duration(seconds: 10));
        expect(ready, 'locked');
        final holder = File('${directory.path}/.raw-store-holder');
        final oldOwner = jsonEncode({
          'pid': child.pid,
          'nativePort': 1,
          'fd': 3,
          'id': '${child.pid}-1-3-1',
        });
        await holder.writeAsString(oldOwner);
        expect(await notes.readAsString(), pending);
        expect(await snapshot.exists(), isTrue);
        var calls = 0;
        await expectLater(
          files.transaction(() async {
            calls++;
          }),
          throwsA(
            isA<RawStoreTransactionException>().having(
              (error) => error.code,
              'code',
              'lockTimeout',
            ),
          ),
        );
        expect(calls, 0);
        expect(await notes.readAsString(), pending);
        expect(await holder.readAsString(), oldOwner);
        expect(child.kill(ProcessSignal.sigkill), isTrue);
        expect(await child.exitCode, -ProcessSignal.sigkill.signalNumber);
        exited = true;
        final fresh = FileRawStore(directory);
        await fresh.transaction(() async {
          expect(jsonDecode(await holder.readAsString())['pid'], pid);
        });
        expect(await holder.exists(), isFalse);
        expect((await _service(fresh).load()).writable, isTrue);
        expect(await notes.readAsString(), old);
        expect(await snapshot.exists(), isFalse);
        await fresh.transaction(() async {
          calls++;
        });
        expect(calls, 1);
      } finally {
        if (!exited) {
          child.kill(ProcessSignal.sigkill);
          await child.exitCode;
        }
        await child.stdin.close();
        expect(await stderr, isEmpty);
      }
    });

    test('同进程独立描述符互斥，先持锁者放行后另一回调恰好执行一次', () async {
      final first = FileRawStore(directory);
      final second = FileRawStore(directory);
      final entered = Completer<void>();
      final release = Completer<void>();
      final order = <String>[];
      final a = first.transaction(() async {
        order.add('A进入');
        entered.complete();
        await release.future;
        order.add('A退出');
      });
      await entered.future;
      final b = second.transaction(() async {
        order.add('B进入');
      });
      try {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(order, ['A进入']);
      } finally {
        release.complete();
        await Future.wait([a, b]);
      }
      expect(order, ['A进入', 'A退出', 'B进入']);
    });

    test('旧 marker 不阻塞目录事务，回调抛错后仍能重新独占', () async {
      final marker = await File('${directory.path}/.raw-store.lock').create();
      final files = FileRawStore(directory);
      expect(await files.transaction(() async => 1), 1);
      expect(await marker.exists(), isFalse);
      await expectLater(
        files.transaction<void>(() async => throw StateError('写入中断')),
        throwsA(
          isA<RawStoreTransactionException>().having(
            (error) => error.code,
            'code',
            'ioError',
          ),
        ),
      );
      expect(await FileRawStore(directory).transaction(() async => 2), 2);
      expect(await marker.exists(), isFalse);
    });
  });

  test('重启发现未提交快照但拿不到目录锁，禁止读写，重新取锁后才回滚', () async {
    final before = store.disk;
    await RestoreSnapshot.snapshot(store, targets: {StorageKeys.notes});
    store.seed(StorageKeys.notes, jsonEncode(_backup()['notes']));
    final newerChat = jsonEncode(_envelope('entries', [_entry(10)]));
    store.seed(StorageKeys.chat, newerChat);
    final interrupted = store.disk;
    store.lockUnavailable = true;
    final cold = _service(store);
    expect((await cold.load()).loadError, isTrue);
    expect(cold.gate.isOpen, isFalse);
    expect((await cold.notesStore.loadState()).state, 'ioError');
    expect((await cold.exportBackup()).ok, isFalse);
    _expectUnchanged(store, interrupted);
    store.lockUnavailable = false;
    expect((await cold.load()).writable, isTrue);
    _expectUnchanged(store, {...before, StorageKeys.chat: newerChat});
    expect(store.writeLog, [RestoreSnapshot.key, StorageKeys.notes]);
    expect(store.removeLog, [RestoreSnapshot.key]);
  });

  test('schemaVersion 只认整数 1–5，版本检查先于坏键', () async {
    await reject(
      _backup()..remove('schemaVersion'),
      'badVersion',
      'schemaVersion',
    );
    for (final v in <Object?>[null, '5', -1, 0, 4.5]) {
      await reject(
        _backup()..['schemaVersion'] = v,
        'badVersion',
        'schemaVersion',
      );
    }
    await reject(
      _backup()
        ..['schemaVersion'] = 6
        ..['items'] = null,
      'futureVersion',
      'schemaVersion',
    );
  });

  test('低版本逐项迁移，无法转换则整库拒绝，补出的空键不覆盖本机', () async {
    await reject(
      <String, dynamic>{
        'schemaVersion': 1,
        'threshold': 3,
        'items': <dynamic>[null],
      },
      'invalidKey',
      'items',
    );
    for (final version in <int>[1, 2, 3, 4, 5]) {
      final data = <String, dynamic>{
        'schemaVersion': version,
        'items': <dynamic>[
          <String, dynamic>{'id': 'i', 'name': '测试物品', 'alerted': 'T'},
        ],
        'threshold': 15,
      };
      final original = jsonEncode(data);
      final result = await restore(data);
      expect(result.ok, isTrue, reason: result.reason);
      expect(result.exportedAt, isNull);
      final main = _read(store, StorageKeys.main);
      expect(main['schemaVersion'], 5);
      expect(
        (main['items'] as List<dynamic>).single['alerted'],
        version == 1 ? 'T15' : 'T',
      );
      expect(jsonEncode(data), original, reason: '迁移不能改调用方原件');
      expect(result.entries['weights']!.status, RestoreStatus.missing);
    }
  });
}
