import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/daily_ritual.dart' show DailyRitualBuilder;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show ChatController, chatControllerProvider;
import 'package:cc_helper_app/core_logic/core/core.dart'
    show setDB, coreDefaults;
import 'package:cc_helper_app/storage/file_raw_store.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/settings/auto_backup_controller.dart';
import 'package:cc_helper_app/settings/data_ops.dart';
import 'package:cc_helper_app/settings/key_store.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart' show SettingsRow;
import 'package:cc_helper_app/storage/auto_backup_store.dart';
import 'package:cc_helper_app/storage/backup.dart'
    show kSafDocumentChannel, kSafCreateDocumentMethod;
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/storage/storage_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

/// Flutter 3.50 的 `AppLifecycleListener` 只接受合法迁移，不能从 inactive 直接到 paused；
/// 后台：inactive → hidden → paused；回前台：paused → hidden → inactive → resumed。
void _goBackground(WidgetTester tester) {
  for (final state in const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

void _returnForeground(WidgetTester tester) {
  for (final state in const [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

class _RejectBackupWrites extends MemorySettingsPrefs {
  @override
  Future<bool> trySetString(String key, String value) async {
    if (key == SettingsPrefKeys.autoBackupCycle) return false;
    return super.trySetString(key, value);
  }

  @override
  Future<void> setInt(String key, int value) async {
    if (key == SettingsPrefKeys.autoBackupRetentionCount) {
      throw StateError('写入失败');
    }
    await super.setInt(key, value);
  }
}

// 组件测试只替换目录 IO。校验、命名、写队列、轮转和状态发布均走生产实现。
class _MemoryPackages extends FileRawStore {
  _MemoryPackages() : super(Directory('unused'));
  final files = <String, String>{};
  final _transactions = FakeRawStore();
  int writes = 0;
  bool failPrune = false;
  Completer<void>? release;

  @override
  Future<T> transaction<T>(Future<T> Function() action) =>
      _transactions.transaction(action);

  @override
  List<String> listKeys() => files.keys.toList();

  @override
  Future<RawRead> read(String key) async => files.containsKey(key)
      ? RawRead(RawReadState.present, files[key])
      : const RawRead(RawReadState.absent);

  @override
  Future<bool> write(String key, Object value) async {
    writes++;
    await release?.future;
    files[key] = value as String;
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    if (failPrune) return false;
    files.remove(key);
    return true;
  }

  String keyFor(int day) {
    final date = DateTime(
      2026,
      1,
      day,
    ).toIso8601String().substring(0, 10).replaceAll('-', '');
    return 'cc-helper-backup-$date-123000';
  }

  void seed(int day, String json) => files[keyFor(day)] = json;
  String? package(int day) => files[keyFor(day)];
}

// 只替换各步骤的外部效果，onAppResumed 及其生命周期守卫走实际编排。
class _ForegroundChat extends ChatController {
  final steps = <String>[];
  Completer<void>? scan;
  Completer<void>? briefing;

  @override
  Future<void> runReminderScan() async {
    steps.add('扫描');
    await scan?.future;
  }

  @override
  Future<void> deliverBriefingIfNeeded() async {
    steps.add('简报');
    await briefing?.future;
  }

  @override
  Future<void> deliverMorningRitualIfNeeded({
    DateTime Function()? clock,
    DailyRitualBuilder Function(DailyRitualBuilder inner)? wrapBuilder,
  }) async {
    steps.add('晨间仪式');
  }

  @override
  Future<void> runScheduledTaskDueCheck() async {
    steps.add('定时任务');
  }

  @override
  Future<void> runExpiryCheckIfDue({DateTime Function()? clock}) async {
    steps.add('物品巡检');
  }
}

/// 普通测试用真实私有目录，组件测试用内存目录。
class _Fixture {
  _Fixture(this.documents, this.prefs) {
    session = StorageSession(
      StorageService(
        rawStore: raw,
        todoStore: TodoStore(rawStore: raw, queue: queue),
        queue: queue,
      ),
    );
    store = AutoBackupStore(
      canRestore: (data) => DataOps(
        session: session,
        keyStore: container.read(fileKeyStoreProvider),
        chatHistory: PersistedChatHistorySource(rawStore: raw),
      ).canRestore(data),
      openFiles: documents != null
          ? null
          : () async {
              opens++;
              if (directoryUnavailable) throw const FileSystemException('不可用');
              return memory;
            },
      documentsDirectory: () async {
        opens++;
        if (directoryUnavailable) throw const FileSystemException('不可用');
        return documents!;
      },
    );
    container = ProviderContainer(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        chatControllerProvider.overrideWith(_ForegroundChat.new),
        secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        settingsPrefsProvider.overrideWith((ref) async => prefs),
        autoBackupStoreProvider.overrideWithValue(store),
        autoBackupControllerProvider.overrideWith(
          () => AutoBackupController(clock: () => now),
        ),
      ],
    );
  }

  final Directory? documents;
  final memory = _MemoryPackages();
  final FakeRawStore raw = FakeRawStore();
  final SerialWriteQueue queue = SerialWriteQueue();
  final SettingsPrefs prefs;
  late final StorageSession session;
  late final AutoBackupStore store;
  late final ProviderContainer container;
  DateTime now = DateTime(2026, 1, 9, 12, 30);
  int opens = 0;
  bool directoryUnavailable = false;

  Directory get backups => Directory('${documents!.path}/auto_backups');
  File package(int day) => File(
    '${backups.path}/cc-helper-backup-202601${day.toString().padLeft(2, '0')}-123000.json',
  );

  AutoBackupStatus? get status => container.read(autoBackupControllerProvider);

  void seedLongChat() {
    raw.seed(
      StorageKeys.chat,
      jsonEncode({
        'version': 1,
        'entries': List.generate(
          501,
          (i) => {
            'id': 'test-$i',
            'role': 'user',
            'text': '测试',
            'createdAt': i,
          },
        ),
        'updatedAt': 501,
      }),
    );
  }

  // 每条均未超过单条文字上限。两条约 300 KiB，四条超过整个归档键上限。
  void seedLargeArchives({required bool omitAll}) {
    final rows = <Map<String, dynamic>>[];
    for (final id in ['new', 'old']) {
      final count = omitAll ? 4 : 2;
      final row = <String, dynamic>{
        'id': id,
        'title': '话题 $id',
        'createdAt': 1,
        'updatedAt': count,
      };
      rows.add({...row, 'messageCount': count});
      raw.seed(
        StorageKeys.chatArchiveKey(id),
        jsonEncode({
          'version': 1,
          ...row,
          'entries': [
            for (var i = 1; i <= count; i++)
              {
                'id': 'm$i',
                'role': 'user',
                'createdAt': i,
                'text': '字' * 50000,
              },
          ],
        }),
      );
    }
    raw.seed(
      StorageKeys.chatArchiveIndex,
      jsonEncode({'version': 1, 'sessions': rows}),
    );
  }

  Future<void> check({bool Function()? foreground, bool force = false}) =>
      container
          .read(autoBackupControllerProvider.notifier)
          .checkDue(isForeground: foreground ?? () => true, force: force);

  Future<void> dispose() async {
    container.dispose();
    if (documents != null) {
      await queue.drain();
      documents!.deleteSync(recursive: true);
    }
  }
}

Future<_Fixture> _fixture({SettingsPrefs? prefs}) async {
  final documents = Directory.systemTemp.createTempSync('cc_auto_backup_ui_');
  final fixture = _Fixture(documents, prefs ?? MemorySettingsPrefs());
  addTearDown(fixture.dispose);
  await fixture.session.load();
  return fixture;
}

Future<_Fixture> _widgetFixture({SettingsPrefs? prefs}) async {
  final fixture = _Fixture(null, prefs ?? MemorySettingsPrefs());
  addTearDown(fixture.dispose);
  await fixture.session.load();
  return fixture;
}

Future<void> _mount(
  WidgetTester tester,
  _Fixture fixture, {
  double height = 5800,
}) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  tester.view.physicalSize = Size(900, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: fixture.container,
      child: const MaterialApp(home: SettingsPage()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpUntil(WidgetTester tester, bool Function() ready) async {
  await tester.pump();
  await tester.pumpAndSettle();
  expect(ready(), isTrue);
}

SettingsRow _row(WidgetTester tester, String title) =>
    tester.widget<SettingsRow>(find.widgetWithText(SettingsRow, title));

String _description(WidgetTester tester) => _row(tester, '自动备份').description!;

Future<void> _choose(WidgetTester tester, String title, String label) async {
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(of: find.byType(AlertDialog), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  tearDown(() => setDB(null));

  test('CC-0291 较新的损坏包不推迟到期日，也不替换有效包', () async {
    final f = await _fixture();
    f.now = DateTime(2026, 1, 1, 12, 30);
    await f.check(force: true);
    final original = await f.package(1).readAsString();
    await f.package(8).writeAsString('{');
    await f.package(7).writeAsString('{"schemaVersion":5,"items":"bad"}');
    final listed = await f.store.list();
    expect(listed.lastBackupAt, f.now);
    expect(listed.invalidCount, 2);
    f.now = DateTime(2026, 1, 9, 12, 30);
    await f.check();
    expect(f.status!.lastBackupAt, f.now);
    expect(f.status!.invalidCount, 2);
    expect(f.status!.count, 2);
    expect(await f.package(8).readAsString(), '{');
    expect(await f.package(1).readAsString(), original);
  });

  for (final omitAll in [false, true]) {
    testWidgets('CC-0298 重建控制器后从文件恢复对话与归档提示 omitAll=$omitAll', (tester) async {
      final f = await _widgetFixture();
      f.seedLongChat();
      f.seedLargeArchives(omitAll: omitAll);
      await f.check(force: true);
      expect(f.status?.failure, isNull);
      f.container.invalidate(autoBackupControllerProvider);
      f.memory.seed(10, '{');
      await _mount(tester, f);
      final description = _description(tester);
      expect(description, contains('对话历史已截断'));
      expect(
        description,
        contains(omitAll ? '上次备份：归档话题因体积' : '上次备份：部分归档话题因体积'),
      );
      expect(description, contains('1 份备份损坏'));
      expect(f.status?.lastBackupAt, f.now);
    });
  }

  test('从未自动备份即到期，每天、每周、每月均在到点时触发，月底和跨年正确', () {
    for (final cycle in AutoBackupCycle.values) {
      expect(
        cycle.isDue(lastBackupAt: null, now: DateTime(2026)),
        cycle != AutoBackupCycle.manual,
      );
    }
    final last = DateTime(2026, 1, 31, 15, 20, 30);
    for (final (cycle, due) in [
      (AutoBackupCycle.daily, DateTime(2026, 2, 1, 15, 20, 30)),
      (AutoBackupCycle.weekly, DateTime(2026, 2, 7, 15, 20, 30)),
      (AutoBackupCycle.monthly, DateTime(2026, 2, 28, 15, 20, 30)),
    ]) {
      expect(
        cycle.isDue(
          lastBackupAt: last,
          now: due.subtract(const Duration(microseconds: 1)),
        ),
        isFalse,
      );
      expect(cycle.isDue(lastBackupAt: last, now: due), isTrue);
      expect(cycle.isDue(lastBackupAt: last, now: DateTime(2025)), isFalse);
    }
    expect(
      AutoBackupCycle.monthly.isDue(
        lastBackupAt: DateTime(2028, 1, 31),
        now: DateTime(2028, 2, 28, 23, 59),
      ),
      isFalse,
    );
    expect(
      AutoBackupCycle.monthly.isDue(
        lastBackupAt: DateTime(2026, 12, 31),
        now: DateTime(2027, 1, 31),
      ),
      isTrue,
    );
  });

  test('默认每周和 4 份，切换每天和 2 份后到期自动生成并滚动', () async {
    final f = await _fixture();
    for (final day in [7, 8]) {
      expect(
        (await f.store.write(
          '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-0$day"}',
          now: DateTime(2026, 1, day, 12, 30),
        )).ok,
        isTrue,
      );
    }
    await f.check();
    expect(await f.package(9).exists(), isFalse);
    expect(f.status?.cycle, AutoBackupCycle.weekly);
    expect(f.status?.keep, 4);
    expect(f.status?.due, isFalse);
    expect(f.status?.count, 2);
    expect(await writeAutoBackupCycle(f.prefs, 'daily'), isTrue);
    expect(await writeAutoBackupRetentionCount(f.prefs, 2), isTrue);
    await f.check();
    expect(f.status?.keep, 2);
    expect(f.status?.failure, isNull);
    expect(f.status?.lastBackupAt, f.now);
    expect(f.status?.count, 2);
    expect(await f.package(7).exists(), isFalse);
    expect(
      await f.package(8).readAsString(),
      '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-08"}',
    );
    expect(await f.package(9).exists(), isTrue);
  });

  test('立即备份落盘的 JSON 与手动导出键集完全一致，精确 24 键，截断标记透传', () async {
    final f = await _fixture();
    f.seedLongChat();
    final manual = await DataOps(
      session: f.session,
      keyStore: f.container.read(fileKeyStoreProvider),
    ).exportBackup();
    expect(manual.ok, isTrue, reason: manual.reason);
    expect(manual.chatTruncated, isTrue);
    await f.check(force: true);
    expect(f.status?.failure, isNull);
    expect(f.status?.chatTruncated, isTrue);
    final text = await f.package(9).readAsString();
    final payload = jsonDecode(text) as Map<String, dynamic>;
    final exported = jsonDecode(manual.json!) as Map<String, dynamic>;
    expect(payload.keys.toSet(), exported.keys.toSet());
    expect(payload.length, 24);
    expect(payload.keys.toSet(), <String>{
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
      'crossDomainLinks',
      'chat.archives',
    });
    expect(payload['chat.archives'], exported['chat.archives']);
    expect(payload['crossDomainLinks'], exported['crossDomainLinks']);
    expect(payload['scheduledTasks'], exported['scheduledTasks']);
    expect(payload['chat'], exported['chat']);
    expect(
      (payload['chat'] as Map<String, dynamic>)['entries'],
      hasLength(500),
    );
    await f.check();
    expect(f.status?.chatTruncated, isTrue);
  });

  test('后台不生成，重入时只检查一次，首次满七天才生成', () async {
    final f = await _fixture();
    await f.check(foreground: () => false);
    expect(f.opens, 0);
    await Future.wait([f.check(), f.check()]);
    expect(f.opens, 1);
    expect(f.status?.due, isFalse);
    f.now = f.now.add(const Duration(days: 7));
    var foreground = true;
    f.raw.readLog.clear();
    final pending = f.check(foreground: () => foreground);
    foreground = false;
    await pending;
    expect(f.raw.readLog, isEmpty);
    expect(await f.backups.exists(), isFalse);
    await f.check();
    expect(f.status?.lastBackupAt, f.now);
  });

  for (final (label, key, invalid, reason) in [
    (
      '主库物品有坏行',
      StorageKeys.main,
      {
        ...coreDefaults(),
        'items': [null],
      },
      '物品记录损坏，导出没完成。',
    ),
    (
      '笔记信封时间为负',
      StorageKeys.notes,
      {
        'version': 1,
        'notes': [
          {'id': 'n', 'body': '笔记'},
        ],
        'updatedAt': -1,
      },
      '笔记读不出来，导出没完成。',
    ),
    for (final field in ['createdAt', 'updatedAt'])
      for (final millis in [-8640000000000001, 8640000000000001])
        (
          '笔记行 $field 为 $millis',
          StorageKeys.notes,
          {
            'version': 1,
            'notes': [
              {'id': 'n', 'body': '笔记', field: millis},
            ],
            'updatedAt': 1,
          },
          '笔记读不出来，导出没完成。',
        ),
    (
      '活动对话时间越界',
      StorageKeys.chat,
      {
        'version': 1,
        'updatedAt': 1,
        'entries': [
          {
            'id': 'c',
            'role': 'user',
            'text': '消息',
            'createdAt': 8640000000000001,
          },
        ],
      },
      '对话历史读不出来，导出没完成。',
    ),
  ]) {
    test('四份可恢复包已满，$label时手动与自动导出均拒绝，旧包逐字保留', () async {
      final f = await _fixture();
      final ops = DataOps(
        session: f.session,
        keyStore: f.container.read(fileKeyStoreProvider),
        chatHistory: PersistedChatHistorySource(rawStore: f.raw),
      );
      final originals = <int, String>{};
      for (var day = 1; day <= 4; day++) {
        final now = DateTime(2026, 1, day, 12, 30);
        final good = await f.session.service.exportBackup(
          now.millisecondsSinceEpoch,
        );
        expect(good.ok, isTrue);
        expect((await ops.inspectBackupJson(good.json!)).ok, isTrue);
        originals[day] = good.json!;
        expect((await f.store.write(good.json!, now: now)).ok, isTrue);
      }
      f.now = DateTime(2026, 1, 12, 12, 30);
      final opens = f.opens;
      f.raw.seed(key, jsonEncode(invalid));
      final manual = await ops.exportBackup();
      expect(manual.ok, isFalse);
      expect(manual.reason, reason);
      expect(manual.json, isNull);
      await f.check();
      expect(f.status?.failure, manual.reason);
      expect(f.status?.count, 4);
      expect(f.status?.lastBackupAt, DateTime(2026, 1, 4, 12, 30));
      expect(f.opens, opens + 1, reason: '只允许到期枚举，不得进入写包或轮转');
      expect(await f.backups.list().length, 4);
      for (final entry in originals.entries) {
        expect(await f.package(entry.key).readAsString(), entry.value);
      }
    });
  }

  test('主信封联动记录损坏时自动备份显示中文原因，保留上一份可用包', () async {
    final f = await _fixture();
    final before = f.now.subtract(const Duration(days: 7));
    expect(
      (await f.store.write(
        '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-01"}',
        now: before,
      )).ok,
      isTrue,
    );
    f.raw.seed(
      StorageKeys.main,
      jsonEncode(<String, dynamic>{
        'schemaVersion': 5,
        'items': <dynamic>[],
        'crossDomainLinks': <dynamic>[false],
      }),
    );
    await f.check();
    expect(f.status?.failure, '联动记录读取失败或已决记录超过 200 条，导出没完成。');
    expect(f.status?.lastBackupAt, before);
    expect(f.status?.due, isTrue);
    expect(
      await f.package(2).readAsString(),
      '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-01"}',
    );
    expect(await f.package(9).exists(), isFalse);
    expect(await f.backups.list().length, 1);
  });

  test('归档索引损坏时自动备份显示中文原因，保留上一份可用包', () async {
    final f = await _fixture();
    final before = f.now.subtract(const Duration(days: 7));
    expect(
      (await f.store.write(
        '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-01"}',
        now: before,
      )).ok,
      isTrue,
    );
    f.raw.seed(StorageKeys.chatArchiveIndex, '{');
    await f.check();
    expect(f.status?.failure, '归档话题读不出来，导出没完成。');
    expect(f.status?.lastBackupAt, before);
    expect(f.status?.due, isTrue);
    expect(
      await f.package(2).readAsString(),
      '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-01"}',
    );
    expect(await f.package(9).exists(), isFalse);
    expect(await f.backups.list().length, 1);
  });

  test('坏对话导致整体导出失败，写盘失败也不删旧包，均可重试', () async {
    final f = await _fixture();
    final before = f.now.subtract(const Duration(days: 7));
    expect(
      (await f.store.write(
        '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-01"}',
        now: before,
      )).ok,
      isTrue,
    );
    f.raw.seed(StorageKeys.chat, '{');
    await f.check();
    expect(f.status?.failure, contains('对话历史读不出来'));
    expect(f.status?.lastBackupAt, before);
    expect(f.status?.due, isTrue);
    expect(
      await f.package(2).readAsString(),
      '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-01"}',
    );
    expect(await f.backups.list().length, 1);
    expect(await f.raw.remove(StorageKeys.chat), isTrue);
    final blocker = await Directory(f.package(9).path).create();
    await f.check();
    expect(f.status?.failure, contains('写入失败'));
    expect(
      await f.package(2).readAsString(),
      '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-01"}',
    );
    expect(f.status?.lastBackupAt, before);
    await blocker.delete();
    await f.check();
    expect(f.status?.failure, isNull);
    expect(f.status?.lastBackupAt, f.now);
    expect(
      await f.package(2).readAsString(),
      '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-01"}',
    );
  });

  testWidgets('设置页单路由：离屏回前台不误弹，滚入数据组点立即备份后只生成一份备份', (tester) async {
    final f = await _widgetFixture();
    f.raw.seed(
      StorageKeys.chat,
      jsonEncode({
        'version': 1,
        'entries': [
          {'id': 'local', 'role': 'user', 'text': '本机消息', 'createdAt': 1},
        ],
      }),
    );
    await _mount(tester, f, height: 850);
    expect(f.opens, 0);
    final settingsScroll = find
        .descendant(
          of: find.byType(SettingsPage),
          matching: find.byType(Scrollable),
        )
        .first;
    Future<void> resume() async {
      _goBackground(tester);
      _returnForeground(tester);
      await tester.pumpAndSettle();
    }

    await resume();
    expect(f.opens, 1, reason: '离屏回前台只检查是否到期，不弹确认');
    expect(find.text('现在备份'), findsNothing);
    expect(f.memory.writes, 0);
    expect(f.memory.files, isEmpty);
    expect(f.status?.due, isFalse);

    await tester.scrollUntilVisible(
      find.text('导出数据'),
      250,
      scrollable: settingsScroll,
    );
    await tester.pumpAndSettle();
    final offset = tester
        .state<ScrollableState>(settingsScroll)
        .position
        .pixels;
    await resume();
    expect(
      tester.state<ScrollableState>(settingsScroll).position.pixels,
      offset,
    );
    expect(f.memory.writes, 0);
    expect(find.text('现在备份'), findsNothing);
    f.memory.release = Completer<void>();
    await tester.ensureVisible(find.text('立即备份'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('立即备份'));
    await tester.pumpAndSettle();
    expect(f.memory.writes, 1);
    expect(f.memory.files, isEmpty);
    f.memory.release!.complete();
    await tester.pumpAndSettle();
    expect(f.memory.files, hasLength(1));
    expect(f.status?.lastBackupAt, f.now);
    expect(f.opens, 5, reason: '写包时重新打开目录一次');

    tester.state<ScrollableState>(settingsScroll).position.jumpTo(0);
    await tester.pumpAndSettle();
    await resume();
    expect(f.opens, 6, reason: '离屏回前台只枚举，不再次询问');
    expect(find.text('现在备份'), findsNothing);
    expect(f.memory.writes, 1);

    await tester.scrollUntilVisible(
      find.text('导出数据'),
      250,
      scrollable: settingsScroll,
    );
    await tester.pumpAndSettle();
    expect(f.opens, 7, reason: '重新滚入数据组时未到期，不再询问或写包');
    expect(find.text('现在备份'), findsNothing);
    expect(f.memory.writes, 1);
    expect(f.memory.files, hasLength(1));
  });

  for (final stop in ['扫描', '简报']) {
    testWidgets('前台$stop未完成时控制器失效，旧调用停在当前步骤', (tester) async {
      final f = await _widgetFixture();
      final chat =
          f.container.read(chatControllerProvider.notifier) as _ForegroundChat;
      final release = Completer<void>();
      if (stop == '扫描') {
        chat.scan = release;
      } else {
        chat.briefing = release;
      }
      final pending = chat.onAppResumed();
      await tester.pump();
      final expected = ['扫描', if (stop == '简报') '简报'];
      expect(chat.steps, expected);
      f.container.invalidate(chatControllerProvider);
      f.container.read(chatControllerProvider);
      release.complete();
      await pending;
      expect(chat.steps, expected);
      expect(f.memory.writes, 0);
    });
  }

  testWidgets('CC-0297 未到期检查和重开仍提示，单独清理不生成新包', (tester) async {
    final f = await _widgetFixture();
    expect(await writeAutoBackupRetentionCount(f.prefs, 2), isTrue);
    f.memory.seed(
      1,
      '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-02"}',
    );
    f.memory.seed(
      2,
      '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-03"}',
    );
    f.memory.failPrune = true;
    await _mount(tester, f);
    final newest = f.memory.package(9);
    expect(newest, isNotNull);
    final writes = f.memory.writes;
    await f.check();
    expect(f.status?.cleanupPending, isTrue);
    f.container.invalidate(autoBackupControllerProvider);
    await tester.pump();
    await f.check();
    await tester.pumpAndSettle();
    expect(_description(tester), contains('1 份旧备份待清理'));
    expect(_row(tester, '自动备份').danger, isTrue);
    await tester.tap(find.text('清理多余备份'));
    await tester.pumpAndSettle();
    expect(f.status?.cleanupPending, isTrue);
    f.memory.failPrune = false;
    await tester.tap(find.text('清理多余备份'));
    await tester.pumpAndSettle();
    expect(f.memory.writes, writes);
    expect(f.memory.package(9), newest);
    expect(
      f.memory.package(2),
      '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-03"}',
    );
    expect(f.memory.package(1), isNull);
    expect(f.status?.cleanupPending, isFalse);
    expect(f.status?.failure, isNull);
    expect(find.text('清理多余备份'), findsNothing);
  });

  testWidgets('CC-0297 清理重试失败后调高保留份数，不残留失效的错误提示', (tester) async {
    final f = await _widgetFixture();
    expect(await writeAutoBackupRetentionCount(f.prefs, 2), isTrue);
    f.memory.seed(
      1,
      '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-02"}',
    );
    f.memory.seed(
      2,
      '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-03"}',
    );
    f.memory.failPrune = true;
    await _mount(tester, f);
    await tester.tap(find.text('清理多余备份'));
    await tester.pumpAndSettle();
    expect(f.status?.cleanupPending, isTrue);
    expect(_description(tester), contains('清理未完成'));
    await _choose(tester, '保留份数', '4 份');
    expect(f.status?.count, 3);
    expect(f.status?.cleanupPending, isFalse);
    expect(f.status?.failure, isNull);
    expect(_row(tester, '自动备份').danger, isFalse);
    expect(find.text('清理多余备份'), findsNothing);
  });

  testWidgets('写入成功但旧包删除失败，显示新时间、真实份数和清理提示，下次收敛', (tester) async {
    final f = await _widgetFixture();
    expect(await writeAutoBackupRetentionCount(f.prefs, 2), isTrue);
    f.memory.seed(
      1,
      '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-02"}',
    );
    f.memory.seed(
      2,
      '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-03"}',
    );
    f.memory.failPrune = true;
    await _mount(tester, f);
    expect(find.text('现在备份'), findsNothing);
    await tester.pumpAndSettle();
    expect(
      f.memory.package(1),
      '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-02"}',
    );
    expect(
      f.memory.package(2),
      '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-03"}',
    );
    final newest = f.memory.package(9)!;
    expect(jsonDecode(newest), hasLength(24));
    expect(f.status?.count, f.memory.files.length);
    expect(f.status?.lastBackupAt, f.now);
    expect(_description(tester), contains('新备份已写入，旧备份未能按保留份数清理。'));
    expect(_description(tester), contains('上次自动备份：2026-01-09 12:30（本地保留 3 份）'));
    expect(_row(tester, '自动备份').danger, isTrue);
    f.now = DateTime(2026, 1, 16, 12, 30);
    f.memory.failPrune = false;
    _goBackground(tester);
    _returnForeground(tester);
    await tester.pumpAndSettle();
    expect(find.text('现在备份'), findsNothing);
    await tester.pumpAndSettle();
    expect(f.memory.files, hasLength(2));
    expect(f.memory.package(9), newest);
    expect(f.memory.package(16), isNotNull);
    expect(f.status?.failure, isNull);
    expect(_description(tester), contains('上次自动备份：2026-01-16 12:30（本地保留 2 份）'));
  });

  for (final marked in [false, true]) {
    testWidgets('单条长正文仅在本次实际删减时提示截断，已有标记 $marked', (tester) async {
      final f = await _widgetFixture();
      final text = '文' * 50000;
      final saved = '$text……（导出时已截断）';
      f.raw.seed(
        StorageKeys.chat,
        jsonEncode({
          'version': 1,
          'entries': [
            {
              'id': 'long',
              'role': 'user',
              'text': marked ? saved : '$text尾',
              'createdAt': 1,
            },
          ],
        }),
      );
      await _mount(tester, f);
      await tester.tap(find.text('立即备份'));
      await tester.pumpAndSettle();
      final data = jsonDecode(f.memory.package(9)!) as Map<String, dynamic>;
      expect(data['chat']['entries'][0]['text'], saved);
      expect(f.status?.chatTruncated, !marked);
      expect(f.status?.chatTextTruncated, !marked);
      expect(f.status?.chatListTruncated, isFalse);
      expect(_description(tester).contains('部分消息正文已截断（每条最多 50000 字）'), !marked);
      expect(_description(tester), isNot(contains('最近 500 条')));
    });
  }

  testWidgets('数据组首次进入视口只记录起始时间，页面重建不弹窗', (tester) async {
    final f = await _widgetFixture();
    await _mount(tester, f, height: 850);
    expect(f.opens, 0);
    expect(find.text('现在备份'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('导出数据'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('strong-confirm-cancel')), findsNothing);
    expect(f.memory.files, isEmpty);
    tester.view.physicalSize = const Size(900, 900);
    await tester.pumpAndSettle();
    expect(find.text('现在备份'), findsNothing);
    expect(f.status?.due, isFalse);
    expect(f.opens, 1);
    expect(f.memory.files.isNotEmpty, isFalse);
    expect(_description(tester), '尚无本机备份，可点立即备份');
  });

  testWidgets('数据组可见期间回前台重新判断，刚好满一周自动生成', (tester) async {
    final f = await _widgetFixture();
    final due = f.now;
    f.memory.seed(2, '{"schemaVersion":5,"items":[]}');
    f.now = due.subtract(const Duration(seconds: 1));
    await _mount(tester, f);
    await _pumpUntil(tester, () => f.status != null);
    expect(f.status?.due, isFalse);
    expect(find.text('现在备份'), findsNothing);
    final opens = f.opens;
    _goBackground(tester);
    f.now = due;
    expect(f.opens, opens);
    _returnForeground(tester);
    expect(find.text('现在备份'), findsNothing);
    await _pumpUntil(tester, () => f.status?.lastBackupAt == due);
    expect(f.memory.package(9) != null, isTrue);
    expect(f.status?.failure, isNull);
    expect(f.status?.count, 2);
    expect(f.status?.due, isFalse);
    expect(
      _description(tester),
      '上次自动备份：2026-01-09 12:30（本地保留 2 份）\n'
      '建议导出一份到系统分享 / 文件保存，换机时用得上',
    );
    expect(_row(tester, '自动备份').onTap, isNull);
  });

  testWidgets('到期静默备份，生成后在自动备份行披露截断', (tester) async {
    final f = await _widgetFixture();
    f.now = DateTime(2026, 1, 10, 7, 5, 42);
    f.memory.seed(1, '{"schemaVersion":5,"items":[]}');
    f.seedLongChat();
    await _mount(tester, f);
    expect(find.text('现在备份'), findsNothing);
    await _pumpUntil(tester, () => f.status?.lastBackupAt == f.now);
    expect(f.status?.chatTruncated, isTrue);
    expect(f.memory.files.values, hasLength(2));
    expect(
      _description(tester),
      '上次自动备份：2026-01-10 07:05（本地保留 2 份）\n'
      '上次备份中的对话历史已截断（最近 500 条、约 512KB 以内）。\n'
      '建议导出一份到系统分享 / 文件保存，换机时用得上',
    );
  });

  for (final omitAll in [false, true]) {
    final notice = omitAll ? '归档话题因体积未包含在备份中。' : '部分归档话题因体积未包含在备份中。';
    testWidgets('自动备份和手动保存都提示$notice', (tester) async {
      final f = await _widgetFixture();
      f.seedLargeArchives(omitAll: omitAll);
      await _mount(tester, f);
      await tester.tap(find.text('立即备份'));
      await _pumpUntil(tester, () => f.status?.lastBackupAt == f.now);
      expect(f.status?.chatTruncated, isFalse);
      expect(f.status?.archiveNotice, notice);
      expect(_description(tester), contains('上次备份：$notice'));
      final saved = jsonDecode(f.memory.package(9)!) as Map<String, dynamic>;
      final archives = saved['chat.archives'] as Map<String, dynamic>;
      expect(archives['archives'], hasLength(omitAll ? 0 : 1));
      await _choose(tester, '保留份数', '2 份');
      expect(f.status?.archiveNotice, notice);
      _goBackground(tester);
      f.now = f.now.add(const Duration(minutes: 1));
      _returnForeground(tester);
      await _pumpUntil(tester, () => f.status?.checkedAt == f.now);
      expect(_description(tester), contains('上次备份：$notice'));

      const saf = MethodChannel(kSafDocumentChannel);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(saf, (call) async {
        calls.add(call);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(saf, null));
      await tester.tap(find.text('导出数据'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存为文件'));
      await tester.pumpAndSettle();
      expect(calls.single.method, kSafCreateDocumentMethod);
      expect(find.textContaining('并存成文件；数据不含密钥。\n$notice'), findsOneWidget);
    });
  }

  testWidgets('周期与份数默认每周和 4 份，修改后立即刷新，偏好重载仍能读回', (tester) async {
    final shared = await SharedPreferences.getInstance();
    final f = await _widgetFixture(prefs: SharedSettingsPrefs(shared));
    for (final day in [6, 7, 8]) {
      f.memory.seed(
        day,
        '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-0$day"}',
      );
    }
    await _mount(tester, f);
    await _pumpUntil(tester, () => f.status != null);
    expect(_row(tester, '自动备份周期').valueText, '每周');
    expect(_row(tester, '保留份数').valueText, '4 份');
    expect(_description(tester), contains('上次自动备份：2026-01-08 12:30（本地保留 3 份）'));

    await _choose(tester, '保留份数', '2 份');
    expect(_row(tester, '保留份数').valueText, '2 份');
    expect(_description(tester), contains('本地保留 3 份'));
    expect(f.memory.files.values, hasLength(3));
    await _choose(tester, '自动备份周期', '每天');
    expect(_row(tester, '自动备份周期').valueText, '每天');
    expect(
      _description(tester),
      '还有 1 份旧备份待清理，可点下方清理多余备份。\n已 1 天未自动备份\n上次备份未记录裁剪情况，对话和归档的保留范围未知。',
    );
    expect(f.memory.package(9) != null, isFalse);
    await shared.reload();
    final reopened = SharedSettingsPrefs(await SharedPreferences.getInstance());
    expect(readAutoBackupCycle(reopened), 'daily');
    expect(readAutoBackupRetentionCount(reopened), 2);

    await tester.tap(find.text('自动备份'));
    expect(find.text('现在备份'), findsNothing);
    await _pumpUntil(tester, () => f.status?.lastBackupAt == f.now);
    expect(_description(tester), contains('本地保留 2 份'));
    expect(f.memory.files.values, hasLength(2));
    expect(
      f.memory.package(8),
      '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-08"}',
    );
    expect(f.memory.package(9) != null, isTrue);
  });

  testWidgets('写入被拒或抛错时保留原档位，就地显示失败，取消选择不触发写入', (tester) async {
    final f = await _widgetFixture(prefs: _RejectBackupWrites());
    f.memory.seed(8, '{"schemaVersion":5,"items":[]}');
    await _mount(tester, f);
    await _pumpUntil(tester, () => f.status != null);
    final previous = _description(tester);
    expect(_row(tester, '自动备份周期').description, contains('仅本次运行有效'));
    await _choose(tester, '自动备份周期', '取消');
    expect(find.textContaining('自动备份周期保存失败'), findsNothing);
    await _choose(tester, '自动备份周期', '每天');
    expect(find.text('自动备份周期保存失败，仍为「每周」。'), findsOneWidget);
    expect(_row(tester, '自动备份周期').valueText, '每周');
    expect(readAutoBackupCycle(f.prefs), 'weekly');
    expect(_description(tester), previous);

    await _choose(tester, '保留份数', '8 份');
    expect(find.text('保留份数保存失败，仍为「4 份」。'), findsOneWidget);
    expect(_row(tester, '保留份数').valueText, '4 份');
    expect(readAutoBackupRetentionCount(f.prefs), 4);
    expect(_description(tester), previous);
    expect(f.memory.files.values, hasLength(1));
  });

  testWidgets('到期时对话历史损坏，数据组显示具体失败原因并保留旧包', (tester) async {
    final f = await _widgetFixture();
    f.memory.seed(
      2,
      '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-01"}',
    );
    f.raw.seed(StorageKeys.chat, '{');
    await _mount(tester, f);
    await tester.pumpAndSettle();
    expect(find.textContaining('对话历史读不出来'), findsOneWidget);
    expect(find.textContaining('chatReadFailed'), findsNothing);
    expect(_row(tester, '自动备份').danger, isTrue);
    expect(
      _description(tester),
      '对话历史读不出来，导出没完成。\n已 7 天未自动备份\n上次备份未记录裁剪情况，对话和归档的保留范围未知。',
    );
    expect(
      f.memory.package(2),
      '{"schemaVersion":5,"items":[],"exportedAt":"2026-01-01"}',
    );
    expect(f.memory.package(9) != null, isFalse);
    expect(f.status?.due, isTrue);
  });

  testWidgets('目录不可用如实就地报错，未当作零份或弹确认，不妨碍其他设置操作', (tester) async {
    final f = await _widgetFixture();
    f.directoryUnavailable = true;
    await _mount(tester, f);
    await _pumpUntil(tester, () => f.status?.failure != null);
    expect(f.status?.count, isNull);
    expect(f.status?.due, isFalse);
    expect(find.textContaining('自动备份目录读不出来'), findsOneWidget);
    expect(_description(tester), '自动备份目录读不出来，请稍后重试。');
    expect(_row(tester, '自动备份').danger, isTrue);
    expect(find.text('现在备份'), findsNothing);
    expect(f.memory.files.isNotEmpty, isFalse);
    await tester.tap(find.text('导出数据'));
    await tester.pumpAndSettle();
    expect(find.text('数据要导出到哪儿？'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(f.opens, 1, reason: '已有操作和弹层时不叠加备份询问');
    expect(tester.takeException(), isNull);
  });
}
