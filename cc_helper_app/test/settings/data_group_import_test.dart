import 'dart:async';
import 'dart:convert';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/confirmations.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show
        ChatController,
        chatArchivesProvider,
        chatControllerProvider,
        chatHistoryProvider,
        confirmationRegistryProvider;
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/widgets/message_bubble.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/auto_backup_controller.dart';
import 'package:cc_helper_app/settings/data_ops.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart';
import 'package:cc_helper_app/storage/backup.dart' show kSafDocumentChannel;
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/restore_snapshot.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/storage/storage_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

Map<String, dynamic> _chat(int count) => <String, dynamic>{
  'version': 1,
  'updatedAt': 10,
  'entries': List<Map<String, dynamic>>.generate(
    count,
    (i) => <String, dynamic>{
      'id': 'message-$i',
      'role': 'user',
      'text': '测试消息 $i',
      'createdAt': i,
      'voiceDeliveryPending': true,
    },
  ),
};

Map<String, dynamic> _payload() => <String, dynamic>{
  'schemaVersion': 5,
  'exportedAt': '2030-01-02T03:04:05.000Z',
  'items': <dynamic>[
    <String, dynamic>{'id': 'new', 'name': '备份物品'},
  ],
  'notes': <String, dynamic>{
    'version': 1,
    'notes': <dynamic>[],
    'updatedAt': 1,
  },
  'scheduledTasks': <String, dynamic>{
    'version': 1,
    'tasks': <dynamic>[
      <String, dynamic>{
        'id': 'reminder',
        'title': '测试提醒',
        'status': 'active',
        'trigger': <String, dynamic>{'repeat': 'daily', 'time': '09:00'},
        'actionKind': 'remind',
        'action': <String, dynamic>{'body': '测试'},
        'createdAt': 1,
        'updatedAt': 2,
        'consumedThrough': 100,
      },
    ],
    'updatedAt': 3,
  },
  'chat': _chat(2),
};

class _RecordingHistory extends PersistedChatHistorySource {
  _RecordingHistory({required super.rawStore});

  int restores = 0;

  @override
  Future<bool> restoreFromBackup(Object? envelope) {
    restores++;
    return super.restoreFromBackup(envelope);
  }
}

// 仅隔离与本组无关的到期询问和对话页启动扫描，恢复、历史读写和页面刷新走生产实现。
class _AutoBackupProbe extends AutoBackupController {
  int checks = 0;

  @override
  Future<void> checkDue({
    required bool Function() isForeground,
    bool force = false,
  }) async {
    checks++;
  }
}

class _ImportChatController extends ChatController {
  _ImportChatController(this.fixture);

  final _ImportFixture fixture;

  @override
  ChatState build() {
    fixture.chatBuilds++;
    return super.build();
  }

  @override
  Future<void> onAppResumed({DateTime Function()? clock}) async {}

  @override
  void cancelPendingVoiceSubmissions() {
    fixture.writesAtVoiceCancel.add(fixture.raw.writeLog.length);
    super.cancelPendingVoiceSubmissions();
  }

  void addInFlight(ChatStatus status) {
    state = state.copyWith(
      entries: <ChatEntry>[
        ...state.entries,
        ChatEntry(
          id: 'pending',
          role: ChatRole.user,
          text: '尚未完成',
          status: status,
          createdAt: DateTime(2030),
        ),
      ],
    );
  }
}

const _saf = MethodChannel(kSafDocumentChannel);
const _keyNotice = '密钥不在备份中，本机密钥已保留';
const _oldMessage = '将被替换的本机消息';

class _ImportStore extends FakeRawStore {
  bool? retainOnUnknown;

  @override
  Future<bool> remove(String key) async {
    final retain = retainOnUnknown;
    if (key != RestoreSnapshot.key || retain == null) return super.remove(key);
    retainOnUnknown = null;
    if (!retain) await super.remove(key);
    failReadKeys.add(key);
    throw StateError('删除结果暂不可读');
  }
}

class _ImportFixture {
  final raw = _ImportStore();
  final secure = FakeSecureSecretStore();
  final auto = _AutoBackupProbe();
  final calls = <MethodCall>[];
  final writesAtVoiceCancel = <int>[];
  int chatBuilds = 0;
  late final ProviderContainer container;
  late final Map<String, Object> before;
  Object? file = jsonEncode(_payload());

  _ImportChatController get controller =>
      container.read(chatControllerProvider.notifier) as _ImportChatController;
  ConfirmationRegistry get registry =>
      container.read(confirmationRegistryProvider);

  Future<void> mount(WidgetTester tester, {bool fromChat = false}) async {
    setDB(null);
    addTearDown(() => setDB(null));
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final queue = SerialWriteQueue();
    final session = StorageSession(
      StorageService(
        rawStore: raw,
        queue: queue,
        todoStore: TodoStore(rawStore: raw, queue: queue),
      ),
    );
    raw.seed(
      StorageKeys.main,
      jsonEncode(<String, dynamic>{
        ...coreDefaults(),
        'deviceId': 'import-test',
        'threshold': 7,
        'items': <dynamic>[
          <String, dynamic>{'id': 'old', 'name': '旧物品'},
        ],
      }),
    );
    raw.seed(
      StorageKeys.chat,
      jsonEncode(<String, dynamic>{
        'version': 1,
        'entries': <dynamic>[
          <String, dynamic>{
            'id': 'old-message',
            'role': 'user',
            'text': _oldMessage,
            'createdAt': 10,
          },
        ],
        'updatedAt': 10,
      }),
    );
    await session.ensureLoaded();
    container = ProviderContainer(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        secureSecretStoreProvider.overrideWithValue(secure),
        settingsPrefsProvider.overrideWith((_) async => MemorySettingsPrefs()),
        autoBackupControllerProvider.overrideWith(() => auto),
        chatControllerProvider.overrideWith(() => _ImportChatController(this)),
      ],
    );
    addTearDown(container.dispose);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_saf, (call) async {
      calls.add(call);
      final reply = file;
      if (reply is PlatformException) throw reply;
      return reply;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(_saf, null));
    tester.view.physicalSize = const Size(900, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: fromChat ? const ChatPage() : const SettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (fromChat) {
      expect(_message(_oldMessage), findsOneWidget);
      final navigator = Navigator.of(tester.element(find.byType(ChatPage)));
      unawaited(
        navigator.push<void>(
          MaterialPageRoute(builder: (_) => const SettingsPage()),
        ),
      );
      await tester.pumpAndSettle();
    }
    controller.setDraft('保留的草稿');
    registry.put(
      const PendingConfirmation(
        confirmationId: 'pending-test',
        messageId: 'old-message',
        toolId: 'expiry.delete',
        args: <String, Object>{'id': 'old'},
        question: '删除旧物品？',
      ),
    );
    await tester.pumpAndSettle();
    before = raw.disk;
    raw.writeLog.clear();
    raw.removeLog.clear();
    secure.readLog.clear();
    expect(chatBuilds, 1);
    expect(registry.pending, hasLength(1));
  }

  void expectUntouched() {
    expect(raw.disk.keys.toSet(), before.keys.toSet());
    for (final entry in before.entries) {
      expect(raw.disk[entry.key], entry.value, reason: entry.key);
    }
    expect(raw.writeLog, isEmpty);
    expect(raw.removeLog, isEmpty);
    expect(writesAtVoiceCancel, isEmpty);
    expectChatUnchanged();
    expect(secure.writeLog, isEmpty);
    expect(secure.deleteLog, isEmpty);
  }

  void expectChatUnchanged() {
    expect(chatBuilds, 1);
    expect(container.read(chatControllerProvider).draft, '保留的草稿');
    expect(registry.pending.single.confirmationId, 'pending-test');
    expect(raw.disk[StorageKeys.chat], before[StorageKeys.chat]);
  }
}

Finder _message(String text) => find.byWidgetPredicate(
  (widget) => widget is MessageBubble && widget.entry.text == text,
);

SettingsRow _row(WidgetTester tester, String title) =>
    tester.widget<SettingsRow>(find.widgetWithText(SettingsRow, title));

Future<void> _pick(WidgetTester tester) async {
  await tester.tap(find.text('导入备份恢复'));
  await tester.pumpAndSettle();
}

Future<void> _confirm(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(OutlinedButton, '确认恢复'));
  await tester.pumpAndSettle();
}

void main() {
  group('数据组导入入口与强确认', () {
    testWidgets('CC-0013 读取中取消或超过限额不会预检、写盘或清除草稿', (tester) async {
      final f = _ImportFixture();
      await f.mount(tester);
      final pending = Completer<String?>();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(_saf, (call) async {
        f.calls.add(call);
        if (call.method == 'cancelOpenDocument') {
          pending.complete(null);
          return null;
        }
        if (pending.isCompleted) throw PlatformException(code: 'tooLarge');
        return pending.future;
      });
      await _pick(tester);
      await tester.tap(find.text('取消读取'));
      await tester.pumpAndSettle();
      expect(f.calls.map((c) => c.method), [
        'openDocument',
        'cancelOpenDocument',
      ]);
      f.expectUntouched();
      await _pick(tester);
      expect(find.textContaining('64 MiB'), findsOneWidget);
      expect(find.text('要恢复这份备份吗？'), findsNothing);
      f.expectUntouched();
    });

    testWidgets('CC-0259 清空记忆前说明范围，保留对话、明确授权、跟进及备份', (tester) async {
      final f = _ImportFixture();
      await f.mount(tester);
      const memoryKeys = [
        StorageKeys.personalMemory,
        StorageKeys.preferences,
        StorageKeys.weeklySummaries,
      ];
      for (final key in memoryKeys) {
        f.raw.seed(key, '{"version":1,"items":[{"id":"example"}]}');
      }
      const box = 'cc.outreach.v1';
      const clues = 'cc.outreach.clues.v1';
      const inbox = 'cc.proactive.inbox.v1';
      f.raw.seed(
        box,
        '{"version":1,"reviewExperiences":true,"autoExperiences":true,"busyDay":"2026-12-25","followUps":[{"id":"keep"}]}',
      );
      f.raw.seed(clues, '{"version":1,"trip":{},"chair":{}}');
      f.raw.seed(
        inbox,
        '{"version":1,"pending":{},"restDays":["2026-12-24"],"restBusy":true}',
      );
      f.raw.seed('old-backup', '{"items":["old"]}');
      final before = f.raw.disk;
      await tester.tap(find.text('清空个人记忆与偏好'));
      await tester.pumpAndSettle();
      for (final hint in [
        '临时线索',
        '待发建议',
        '作息节奏',
        '关闭回顾',
        '保留原对话',
        '主动建议与临时记忆',
        '不会删除本机自动备份',
      ]) {
        expect(find.textContaining(hint), findsOneWidget);
      }
      expect(f.raw.disk, before);
      await tester.tap(find.widgetWithText(OutlinedButton, '清空个人记忆与偏好'));
      await tester.pumpAndSettle();
      expect(find.textContaining('个人记忆与偏好已清空'), findsOneWidget);
      for (final key in memoryKeys) {
        expect(f.raw.has(key), isFalse);
      }
      Map<String, dynamic> read(String key) =>
          jsonDecode(f.raw.disk[key] as String) as Map<String, dynamic>;
      expect(read(box)['autoExperiences'], true);
      expect(read(box)['followUps'], [
        {'id': 'keep'},
      ]);
      expect(read(box).containsKey('reviewExperiences'), isFalse);
      expect(read(box).containsKey('busyDay'), isFalse);
      expect(read(clues), {'version': 1});
      expect(read(inbox), {'version': 1});
      for (final key in [StorageKeys.chat, StorageKeys.main, 'old-backup']) {
        expect(f.raw.disk[key], before[key]);
      }
    });

    testWidgets('数据组导出与导入相邻，入口首先说明覆盖并建议先导出', (tester) async {
      final f = _ImportFixture();
      await f.mount(tester);
      final data = find.byKey(const ValueKey<String>('settings-group-card-数据'));
      final rows = tester
          .widgetList<SettingsRow>(
            find.descendant(of: data, matching: find.byType(SettingsRow)),
          )
          .toList();
      expect(rows.take(2).map((row) => row.title), ['导出数据', '导入备份恢复']);
      expect(rows[1].description, startsWith('恢复将覆盖下列对应数据。写入前自动保存回滚快照'));
      expect(rows[1].onTap, isNotNull);
      expect(f.calls, isEmpty);
    });

    testWidgets('导出行与通道选择单不再含「当前不支持在应用内恢复」', (tester) async {
      final f = _ImportFixture();
      await f.mount(tester);
      expect(_row(tester, '导出数据').description!, isNot(contains('当前不支持在应用内恢复')));
      await tester.tap(find.text('导出数据'));
      await tester.pumpAndSettle();
      expect(find.text('数据要导出到哪儿？'), findsOneWidget);
      expect(find.textContaining('导出为 JSON 文本'), findsOneWidget);
      expect(find.textContaining('当前不支持在应用内恢复'), findsNothing);
    });

    testWidgets('导出行描述含「联动记录已包含在内」并保留对话范围与排除项', (tester) async {
      final f = _ImportFixture();
      await f.mount(tester);
      final description = _row(tester, '导出数据').description;
      expect(description, contains('联动记录已包含在内'));
      expect(description, contains('最近 500 条，文字和附件信息约 512KB 以内'));
      expect(description, contains('记录和对话图片另计，备份不含密钥'));
    });
  });

  group('系统选文件和预检', () {
    testWidgets('选文件时单飞，回前台不叠加询问，选择器取消不报错也不写盘', (tester) async {
      final pending = Completer<String?>();
      final f = _ImportFixture()..file = pending.future;
      await f.mount(tester);
      await _pick(tester);
      expect(f.calls.single.method, 'openDocument');
      expect(f.calls.single.arguments, isNull);
      expect(_row(tester, '导入备份恢复').onTap, isNotNull);
      expect(find.text('取消读取'), findsOneWidget);
      expect(_row(tester, '导出数据').onTap, isNull);
      final checks = f.auto.checks;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(f.auto.checks, checks);
      pending.complete(null);
      await tester.pumpAndSettle();
      expect(_row(tester, '导入备份恢复').onTap, isNotNull);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.textContaining('读取备份文件失败'), findsNothing);
      expect(find.textContaining('拒绝恢复'), findsNothing);
      f.expectUntouched();
    });

    testWidgets('读取失败显示原因，空串和坏键在强确认前拒绝，均可重新选择', (tester) async {
      final f = _ImportFixture();
      await f.mount(tester);
      for (final (input, error) in <(Object, String)>[
        (
          PlatformException(code: 'permissionDenied', message: '平台报文'),
          '没有权限读取备份文件，请重新选择。',
        ),
        (PlatformException(code: 'invalidUtf8'), '备份文件不是有效的 UTF-8 文本。'),
        ('', '请选择有效的 JSON 备份文件。'),
        ('{"schemaVersion":6}', '备份版本较新，拒绝恢复。'),
        (jsonEncode(_payload()..['notes'] = false), '笔记损坏或版本不兼容，拒绝恢复。'),
      ]) {
        f.file = input;
        await _pick(tester);
        expect(find.text(error), findsOneWidget);
        expect(find.textContaining('平台报文'), findsNothing);
        expect(find.byType(AlertDialog), findsNothing);
        expect(_row(tester, '导入备份恢复').onTap, isNotNull);
        f.expectUntouched();
      }
    });

    testWidgets('强确认逐键列摘要、导出时间与原始键数，取消后逐键未动', (tester) async {
      final f = _ImportFixture();
      await f.mount(tester);
      await _pick(tester);
      expect(f.calls.single.method, 'openDocument');
      expect(f.calls.single.arguments, isNull);
      expect(find.text('要恢复这份备份吗？'), findsOneWidget);
      expect(find.textContaining('当前对话将被整体替换'), findsOneWidget);
      final local = DateTime.utc(
        2030,
        1,
        2,
        3,
        4,
        5,
      ).toLocal().toString().split('.').first;
      expect(find.text('导出时间：$local（本地时间）'), findsOneWidget);
      expect(find.text('备份键数：6'), findsOneWidget);
      expect(find.text('物品：1 条'), findsOneWidget);
      expect(find.text('笔记：0 条'), findsOneWidget);
      expect(find.text('待办：备份中无此键，未覆盖'), findsOneWidget);
      expect(find.text('定时任务：1 条'), findsOneWidget);
      expect(find.text('对话历史：2 条（本次导入未截断消息列表）'), findsOneWidget);
      expect(find.textContaining('已恢复'), findsNothing);
      expect(find.widgetWithText(OutlinedButton, '确认恢复'), findsOneWidget);
      f.expectUntouched();
      await tester.tap(find.byKey(const Key('strong-confirm-cancel')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text(_keyNotice), findsNothing);
      f.expectUntouched();
    });
  });

  group('恢复结果与页面刷新', () {
    testWidgets('确认后逐键列结果，刷新任务与对话，保留草稿，清除旧卡登记', (tester) async {
      final f = _ImportFixture();
      await f.mount(tester, fromChat: true);
      expect(_row(tester, '定时任务中心').valueText, '0 条');
      expect(_row(tester, '对话历史').valueText, startsWith('共 1 条'));
      await _pick(tester);
      f.expectUntouched();
      await _confirm(tester);
      expect(find.text('恢复完成'), findsOneWidget);
      expect(find.text('物品：已恢复 1 条'), findsOneWidget);
      expect(find.text('笔记：已恢复 0 条'), findsOneWidget);
      expect(find.text('待办：备份中无此键，未覆盖'), findsOneWidget);
      expect(find.text('定时任务：已恢复 1 条'), findsOneWidget);
      expect(find.text('对话历史：已恢复 2 条（本次导入未截断消息列表）'), findsOneWidget);
      expect(find.text(_keyNotice), findsOneWidget);
      expect(f.calls, hasLength(1));
      expect(f.writesAtVoiceCancel, [0]);
      expect(
        f.raw.writeLog.where((key) => key == StorageKeys.chat),
        hasLength(1),
      );
      expect(f.raw.disk[StorageKeys.main] as String, contains('备份物品'));
      expect(
        f.raw.disk[StorageKeys.scheduledTasks] as String,
        contains('"consumedThrough":100'),
      );
      expect(f.secure.writeLog, isEmpty);
      expect(f.secure.deleteLog, isEmpty);
      expect(f.registry.pending, isEmpty);
      expect(f.chatBuilds, 2);
      final state = f.container.read(chatControllerProvider);
      expect(state.entries.map((entry) => entry.text), ['测试消息 0', '测试消息 1']);
      expect(state.draft, '保留的草稿');
      await tester.tap(find.widgetWithText(TextButton, '完成'));
      await tester.pumpAndSettle();
      expect(_row(tester, '定时任务中心').valueText, '1 条');
      expect(_row(tester, '对话历史').valueText, startsWith('共 2 条'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ChatPage), findsOneWidget);
      expect(_message(_oldMessage), findsNothing);
      expect(_message('测试消息 0'), findsOneWidget);
      expect(_message('测试消息 1'), findsOneWidget);
    });

    testWidgets('小屏摘要和结果能滚到对话行，提交期间返回键不关闭进度或重复写入', (tester) async {
      final f = _ImportFixture()
        ..file = jsonEncode(<String, dynamic>{
          'schemaVersion': 5,
          'chat': _chat(501),
        });
      await f.mount(tester);
      await _pick(tester);
      tester.view.physicalSize = const Size(360, 640);
      await tester.pumpAndSettle();
      final preview = find.text('对话历史：500 条（本次导入已截断消息列表）');
      await tester.ensureVisible(preview);
      await tester.pumpAndSettle();
      expect(preview.hitTestable(), findsOneWidget);
      final release = Completer<void>();
      final queue = f.container.read(storageSessionProvider).service.queue;
      final blocked = queue.submit<void>(() => release.future);
      try {
        await tester.tap(find.widgetWithText(OutlinedButton, '确认恢复'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('正在恢复备份…'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.text('正在恢复备份…'), findsOneWidget);
        expect(f.raw.writeLog, isEmpty);
      } finally {
        release.complete();
        await blocked;
      }
      await tester.pumpAndSettle();
      expect(find.text(_keyNotice).hitTestable(), findsOneWidget);
      final restored = find.text('对话历史：已恢复 500 条（本次导入已截断消息列表）');
      await tester.ensureVisible(restored);
      await tester.pumpAndSettle();
      expect(restored.hitTestable(), findsOneWidget);
      expect(
        find.widgetWithText(TextButton, '完成').hitTestable(),
        findsOneWidget,
      );
      expect(
        f.raw.writeLog.where((key) => key == StorageKeys.chat),
        hasLength(1),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('缺 chat 不挡在途轮次，旧包不补导出时间，只刷新恢复的设置', (tester) async {
      final f = _ImportFixture()..file = '{"schemaVersion":5,"threshold":15}';
      await f.mount(tester);
      final chat = f.controller;
      chat.addInFlight(ChatStatus.queued);
      expect(_row(tester, '临期阈值').valueText, '7 天');
      await _pick(tester);
      expect(find.text('导出时间：备份中未记录'), findsOneWidget);
      expect(find.text('备份键数：2'), findsOneWidget);
      expect(find.textContaining('当前对话将被整体替换'), findsNothing);
      await _confirm(tester);
      expect(find.text('临期阈值：已恢复 1 条'), findsOneWidget);
      expect(find.text('对话历史：备份中无此键，未覆盖'), findsOneWidget);
      expect(find.text(_keyNotice), findsOneWidget);
      expect(f.writesAtVoiceCancel, isEmpty);
      expect(f.controller, same(chat));
      expect(
        f.container.read(chatControllerProvider).entries.single.status,
        ChatStatus.queued,
      );
      f.expectChatUnchanged();
      await tester.tap(find.widgetWithText(TextButton, '完成'));
      await tester.pumpAndSettle();
      expect(_row(tester, '临期阈值').valueText, '15 天');
    });

    for (final duringConfirm in [false, true]) {
      final status = duringConfirm ? ChatStatus.streaming : ChatStatus.queued;
      testWidgets('含 chat，${duringConfirm ? '确认期间' : '选择前'}出现 $status，拦截整库恢复', (
        tester,
      ) async {
        final f = _ImportFixture();
        await f.mount(tester);
        if (!duringConfirm) f.controller.addInFlight(status);
        await _pick(tester);
        if (duringConfirm) {
          expect(find.text('确认恢复'), findsOneWidget);
          f.controller.addInFlight(status);
          await _confirm(tester);
        }
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('有消息正在处理，等它完成再恢复。'), findsOneWidget);
        f.expectUntouched();
      });
    }
  });

  // 归档内容和索引副本来自生产导出。
  testWidgets('只恢复 chat.archives 刷新归档列表，不重建活动对话', (tester) async {
    final f = _ImportFixture();
    await f.mount(tester);
    final ops = f.container.read(restoreDataOpsProvider);
    final history = ops.chatHistory!;
    final chat = f.controller;
    final summary = (await history.archiveCurrent())!;
    final exported = await ops.exportBackup();
    expect(exported.ok, isTrue, reason: exported.reason);
    final payload = jsonDecode(exported.json!) as Map<String, dynamic>;
    expect(payload, contains('chat.archives'));
    // 恢复前保留本机的活动对话，移除归档并让列表缓存确实为空。
    await history.deleteArchive(summary.id);
    f.raw.seed(StorageKeys.chat, f.before[StorageKeys.chat]!);
    f.container.invalidate(chatArchivesProvider);
    await tester.pumpAndSettle();
    expect(_row(tester, '已归档的话题').valueText, '0 个');
    f.file = jsonEncode(<String, dynamic>{
      'schemaVersion': payload['schemaVersion'],
      'exportedAt': payload['exportedAt'],
      'chat.archives': payload['chat.archives'],
    });
    await _pick(tester);
    expect(find.text('备份键数：3'), findsOneWidget);
    expect(find.text('归档话题：1 个（与本机同 id 的话题会被覆盖，其余本机归档话题保留）'), findsOneWidget);
    await _confirm(tester);
    expect(find.text('恢复完成'), findsOneWidget);
    expect(find.text('归档话题：已恢复 1 个，本机其余归档话题保留'), findsOneWidget);
    expect(find.text('对话历史：备份中无此键，未覆盖'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '完成'));
    await tester.pumpAndSettle();
    expect(_row(tester, '已归档的话题').valueText, '1 个');
    final restored = await f.container.read(chatArchivesProvider.future);
    expect(restored.single.id, summary.id);
    expect(restored.single.title, summary.title);
    expect((await history.loadArchive(summary.id)).single.text, _oldMessage);
    expect(f.controller, same(chat));
    expect(f.writesAtVoiceCancel, isEmpty);
    f.expectChatUnchanged();
  });

  group('恢复异常', () {
    for (final retained in [true, false]) {
      testWidgets('快照删除后回读未知，界面提示核实，重开按实际留存 $retained 收敛', (tester) async {
        final f = _ImportFixture();
        await f.mount(tester);
        f.raw.retainOnUnknown = retained;
        final service = f.container.read(storageSessionProvider).service;
        await _pick(tester);
        await _confirm(tester);
        expect(find.text('恢复结果待核实'), findsOneWidget);
        expect(
          find.text('暂时无法确认恢复是否完成，已暂停读写。请检查存储空间并重新打开应用核对。'),
          findsOneWidget,
        );
        expect(find.text('物品：恢复结果无法确认'), findsOneWidget);
        expect(find.text('笔记：恢复结果无法确认'), findsOneWidget);
        expect(find.text('恢复未完成'), findsNothing);
        expect(find.text('恢复完成'), findsNothing);
        expect(find.textContaining('已恢复'), findsNothing);
        expect(find.textContaining('已回滚'), findsNothing);
        expect(f.raw.has(RestoreSnapshot.key), retained);
        expect(service.canWrite, isFalse);
        expect(await service.save(getDB()!, quiet: true), isFalse);
        expect((getDB()!['items'] as List).single['id'], 'old');
        expect(
          TodoStore.isReadError((await service.todoStore.loadState()).state),
          isTrue,
        );
        f.raw.failReadKeys.remove(RestoreSnapshot.key);
        final reopened = StorageService(
          rawStore: f.raw,
          todoStore: TodoStore(rawStore: f.raw),
        );
        expect((await reopened.load()).writable, isTrue);
        expect(f.raw.has(RestoreSnapshot.key), isFalse);
        expect(
          (getDB()!['items'] as List).single['id'],
          retained ? 'old' : 'new',
        );
        if (retained) {
          expect(f.raw.disk, f.before);
        } else {
          expect(
            (await reopened.scheduledTaskStore.loadState())
                .tasks
                .single
                .consumedThrough,
            100,
          );
          expect(f.raw.has(StorageKeys.notes), isTrue);
          expect(
            (jsonDecode(f.raw.disk[StorageKeys.chat] as String)['entries']
                    as List)
                .length,
            2,
          );
        }
      });
    }

    for (final failSnapshot in [true, false]) {
      testWidgets('${failSnapshot ? '快照失败' : '写入中途失败并回滚'}不重建对话或清登记，结果列明原因', (
        tester,
      ) async {
        final f = _ImportFixture();
        await f.mount(tester);
        f.raw.failWriteKeys.add(
          failSnapshot ? RestoreSnapshot.key : StorageKeys.chat,
        );
        await _pick(tester);
        await _confirm(tester);
        expect(find.text('恢复未完成'), findsOneWidget);
        expect(find.text('恢复完成'), findsNothing);
        expect(find.textContaining('已恢复'), findsNothing);
        expect(find.text('待办：备份中无此键，未覆盖'), findsOneWidget);
        expect(find.text(_keyNotice), findsOneWidget);
        if (failSnapshot) {
          expect(find.text('本机快照保存失败，未开始恢复。'), findsOneWidget);
          expect(find.text('物品：整份备份未恢复'), findsOneWidget);
          expect(f.raw.writeLog, [RestoreSnapshot.key]);
        } else {
          const reason = '对话历史写入失败。已回滚，本机数据未改动。';
          expect(find.text(reason), findsOneWidget);
          expect(find.text('对话历史：$reason'), findsOneWidget);
          expect(find.text('物品：未恢复，已回滚'), findsOneWidget);
          expect(f.raw.writeLog, contains(StorageKeys.main));
        }
        expect(f.raw.disk, f.before);
        f.expectChatUnchanged();
      });
    }

    testWidgets('回滚未完成如实提示并保留快照，不承诺本机未改动', (tester) async {
      final f = _ImportFixture();
      await f.mount(tester);
      f.raw.failWriteKeys.add(StorageKeys.chat);
      f.raw.failRemoveKeys.add(StorageKeys.notes);
      await _pick(tester);
      await _confirm(tester);
      expect(find.text('恢复失败，回滚也未完成。本机数据可能不完整，已保留快照。'), findsOneWidget);
      expect(find.text('笔记：恢复结果无法确认'), findsOneWidget);
      expect(find.textContaining('本机数据未改动'), findsNothing);
      expect(find.text(_keyNotice), findsOneWidget);
      expect(f.raw.has(RestoreSnapshot.key), isTrue);
      f.expectChatUnchanged();
    });
  });

  group('导入备份恢复的数据操作', () {
    late FakeRawStore raw;
    late FakeSecureSecretStore secure;
    late StorageSession session;
    late ProviderContainer container;
    late DataOps ops;

    setUp(() async {
      raw = FakeRawStore();
      raw.seed(
        StorageKeys.main,
        jsonEncode(<String, dynamic>{
          ...coreDefaults(),
          'deviceId': 'local-test',
          'items': <dynamic>[
            <String, dynamic>{'id': 'old', 'name': '本机物品'},
          ],
        }),
      );
      raw.seed(StorageKeys.chat, jsonEncode(_chat(1)));
      raw.seed(
        StorageKeys.todo,
        jsonEncode(<String, dynamic>{
          'version': 4,
          'tasks': <dynamic>[
            <String, dynamic>{'id': 'old', 'title': '本机待办', 'createdAt': 1},
          ],
          'updatedAt': 1,
        }),
      );
      final queue = SerialWriteQueue();
      session = StorageSession(
        StorageService(
          rawStore: raw,
          queue: queue,
          todoStore: TodoStore(rawStore: raw, queue: queue),
        ),
      );
      await session.ensureLoaded();
      secure = FakeSecureSecretStore();
      container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(secure),
        ],
      );
      ops = container.read(restoreDataOpsProvider);
      raw.readLog.clear();
      raw.writeLog.clear();
      raw.removeLog.clear();
    });

    tearDown(() {
      container.dispose();
      setDB(null);
    });

    void expectUnchanged(Map<String, Object> before) {
      expect(raw.disk.keys.toSet(), before.keys.toSet());
      for (final entry in before.entries) {
        expect(raw.disk[entry.key], entry.value, reason: entry.key);
      }
      expect(secure.readLog, isEmpty);
      expect(secure.writeLog, isEmpty);
      expect(secure.deleteLog, isEmpty);
    }

    test('只预检后取消，列原始时间、精确键数及各域条数，不读写本机', () async {
      final before = raw.disk;
      final memory = jsonEncode(getDB());
      final result = await ops.inspectBackupJson(jsonEncode(_payload()));
      expect(result.ok, isTrue, reason: result.reason);
      expect(result.exportedAt, DateTime.utc(2030, 1, 2, 3, 4, 5));
      expect(result.keyCount, 6);
      expect(result.entries.keys, isNot(contains('exportedAt')));
      expect(result.entries.keys, isNot(contains('schemaVersion')));
      expect(result.entries['items']!.status, RestoreStatus.validated);
      expect(result.entries['notes']!.status, RestoreStatus.validated);
      expect(result.entries['todo']!.status, RestoreStatus.missing);
      expect(
        result.lines,
        containsAll(<String>[
          '物品：1 条',
          '笔记：0 条',
          '待办：备份中无此键，未覆盖',
          '定时任务：1 条',
          '对话历史：2 条（本次导入未截断消息列表）',
        ]),
      );
      expect(result.lines.any((line) => line.contains('已恢复')), isFalse);
      expect(result.lines, hasLength(result.entries.length));
      expect(raw.readLog, isEmpty);
      expect(raw.writeLog, isEmpty);
      expect(raw.removeLog, isEmpty);
      expect(jsonEncode(getDB()), memory);
      expectUnchanged(before);
    });

    test('确认后恢复并复用对话页的历史源，区分空表和缺键，重复执行不重复创建', () async {
      final history = container.read(chatHistoryProvider);
      expect(ops.chatHistory, same(history));
      final before = raw.disk;
      final json = jsonEncode(_payload());
      for (var run = 0; run < 2; run++) {
        final result = await ops.restoreBackup(json);
        expect(result.ok, isTrue, reason: result.reason);
        expect(result.keyCount, 6);
        expect(
          result.lines,
          containsAll(<String>[
            '物品：已恢复 1 条',
            '笔记：已恢复 0 条',
            '待办：备份中无此键，未覆盖',
            '定时任务：已恢复 1 条',
            '对话历史：已恢复 2 条（本次导入未截断消息列表）',
          ]),
        );
        expect((await history.loadOlder()).entries.map((e) => e.id), <String>[
          'message-0',
          'message-1',
        ]);
        expect(
          raw.disk[StorageKeys.chat] as String,
          isNot(contains('voiceDeliveryPending')),
        );
        expect(raw.disk[StorageKeys.todo], before[StorageKeys.todo]);
        expect(raw.writeLog, isNot(contains(StorageKeys.todo)));
        expect(raw.writeLog, isNot(contains(StorageKeys.clearUndo)));
        expect(raw.has(RestoreSnapshot.key), isFalse);
        final tasks = jsonDecode(
          raw.disk[StorageKeys.scheduledTasks]! as String,
        ) as Map<String, dynamic>;
        final task =
            (tasks['tasks'] as List<dynamic>).single as Map<String, dynamic>;
        expect(task['consumedThrough'], 100);
        expect(task.containsKey('nextRunAt'), isFalse);
      }
      expect(secure.readLog, isEmpty);
      expect(secure.writeLog, isEmpty);
      expect(secure.deleteLog, isEmpty);
    });

    test('构造参数注入的实例只在提交时写，清洗后条数及截断提示一致', () async {
      final source = _RecordingHistory(rawStore: raw);
      final withHistory = DataOps(
        session: session,
        keyStore: ops.keyStore,
        chatHistory: source,
      );
      final json = jsonEncode(<String, dynamic>{
        'schemaVersion': 5,
        'chat': _chat(501),
      });
      final preview = await withHistory.inspectBackupJson(json);
      expect(preview.ok, isTrue);
      expect(preview.exportedAt, isNull);
      expect(preview.keyCount, 2);
      expect(preview.lines, contains('对话历史：500 条（本次导入已截断消息列表）'));
      expect(source.restores, 0);
      final result = await withHistory.restoreBackup(json);
      expect(result.ok, isTrue, reason: result.reason);
      expect(result.entries['chat'], (
        status: RestoreStatus.restored,
        count: 500,
        truncated: true,
      ));
      expect(result.lines, contains('对话历史：已恢复 500 条（本次导入已截断消息列表）'));
      expect(source.restores, 1);
      final entries = (await source.loadOlder(limit: 501)).entries;
      expect(entries, hasLength(500));
      expect(entries.first.id, 'message-1');
      expect(entries.last.id, 'message-500');
    });

    test('单条长正文预检和提交明确说明正文截断，带标记重导重入不再截断', () async {
      final text = '文' * 50000;
      final chat = _chat(1);
      chat['entries'][0]['text'] = '$text尾';
      final json = jsonEncode({'schemaVersion': 5, 'chat': chat});
      final preview = await ops.inspectBackupJson(json);
      expect(preview.lines, contains('对话历史：1 条（本次导入已截断部分消息正文）'));
      expect(preview.entries['chat']!.truncated, isTrue);
      expect(raw.writeLog, isEmpty);
      final result = await ops.restoreBackup(json);
      expect(result.lines, contains('对话历史：已恢复 1 条（本次导入已截断部分消息正文）'));
      expect(result.entries['chat']!.truncated, isTrue);
      final marked = '$text……（导出时已截断）';
      expect((await ops.chatHistory!.loadOlder()).entries.single.text, marked);
      final exported = await ops.exportBackup();
      expect(exported.ok, isTrue, reason: exported.reason);
      expect(exported.chatTruncated, isFalse);
      final second = exported.json!;
      final previewAgain = await ops.inspectBackupJson(second);
      expect(previewAgain.lines, contains('对话历史：1 条（本次导入未截断消息列表）'));
      final again = await ops.restoreBackup(second);
      expect(again.lines, contains('对话历史：已恢复 1 条（本次导入未截断消息列表）'));
      expect(again.entries['chat']!.truncated, isFalse);
      expect((await ops.chatHistory!.loadOlder()).entries.single.text, marked);
    });

    test('未注入、非本会话或非活动键的对话源拒绝写入，缺对话键时保留原文', () async {
      final before = raw.disk;
      final other = FakeRawStore();
      for (final source in <PersistedChatHistorySource?>[
        null,
        PersistedChatHistorySource(rawStore: other),
        PersistedChatHistorySource(
          rawStore: raw,
          key: StorageKeys.chatArchiveIndex,
        ),
      ]) {
        final invalid = DataOps(
          session: session,
          keyStore: ops.keyStore,
          chatHistory: source,
        );
        final json = jsonEncode(_payload());
        expect(
          (await invalid.inspectBackupJson(json)).reasonCode,
          'missingHandler',
        );
        final result = await invalid.restoreBackup(json);
        expect(result.reasonCode, 'missingHandler');
        expect(result.failedKey, 'chat');
        expect(result.reason, contains('对话历史'));
        final archivesOnly = jsonEncode({
          'schemaVersion': 5,
          'chat.archives': {
            'version': 1,
            'archives': [],
            'index': {'version': 1, 'sessions': []},
          },
        });
        for (final rejected in [
          await invalid.inspectBackupJson(archivesOnly),
          await invalid.restoreBackup(archivesOnly),
        ]) {
          expect(rejected.reasonCode, 'missingHandler');
          expect(rejected.failedKey, 'chat.archives');
        }
        expectUnchanged(before);
        expect(raw.writeLog, isEmpty);
        expect(other.writeLog, isEmpty);
      }
      final withoutChat = DataOps(session: session, keyStore: ops.keyStore);
      final result = await withoutChat.restoreBackup(
        jsonEncode(_payload()..remove('chat')),
      );
      expect(result.ok, isTrue, reason: result.reason);
      expect(result.lines, contains('对话历史：备份中无此键，未覆盖'));
      expect(raw.disk[StorageKeys.chat], before[StorageKeys.chat]);
    });

    test('预检通过后执行仍重新校验，损坏或未来版本在快照前拒绝且不回显文件内容', () async {
      final before = raw.disk;
      expect((await ops.inspectBackupJson(jsonEncode(_payload()))).ok, isTrue);
      final cases = <String, String>{
        '': 'invalidBackup',
        '[]': 'invalidBackup',
        '{': 'invalidBackup',
        '{"schemaVersion":0}': 'badVersion',
        '{"schemaVersion":6}': 'futureVersion',
        '{"schemaVersion":5}': 'emptyBackup',
        '{"schemaVersion":5,"unknown-field":1}': 'unknownKey',
        jsonEncode(_payload()..['notes'] = false): 'invalidKey',
        jsonEncode(
          _payload()
            ..['chat'] = <String, dynamic>{
              'entries': <dynamic>[null],
            },
        ): 'invalidKey',
      };
      for (final entry in cases.entries) {
        for (final result in <RestoreOutcome>[
          await ops.inspectBackupJson(entry.key),
          await ops.restoreBackup(entry.key),
        ]) {
          expect(result.ok, isFalse);
          expect(result.reasonCode, entry.value);
          expect(result.reason, isNotNull);
          expect(result.reason, isNot(contains('unknown-field')));
          if (entry.value == 'futureVersion') {
            expect(result.reason, '备份版本较新，拒绝恢复。');
          }
          expect(result.rolledBack, isFalse);
          expect(result.lines.any((line) => line.contains('已恢复')), isFalse);
        }
        expectUnchanged(before);
        expect(raw.writeLog, isEmpty);
        expect(raw.removeLog, isEmpty);
      }
      expect(ops.chatHistory!.lastError, contains('部分损坏'));
    });

    test('快照写失败和对话写失败分别反馈，成功回滚后逐键核对旧数据', () async {
      final before = raw.disk;
      final json = jsonEncode(_payload());
      raw.failWriteKeys.add(RestoreSnapshot.key);
      final rejected = await ops.restoreBackup(json);
      expect(rejected.reasonCode, 'snapshotWriteFailed');
      expect(rejected.reason, contains('未开始恢复'));
      expect(rejected.rolledBack, isFalse);
      expectUnchanged(before);
      raw.failWriteKeys
        ..clear()
        ..add(StorageKeys.chat);
      final result = await ops.restoreBackup(json);
      expect(result.ok, isFalse);
      expect(result.failedKey, 'chat');
      expect(result.reasonCode, 'writeFailed');
      expect(result.rolledBack, isTrue);
      expect(result.reason, contains('对话历史写入失败'));
      expect(result.lines, contains('物品：未恢复，已回滚'));
      expect(result.lines, contains('对话历史：${result.reason}'));
      expect(result.lines.any((line) => line.contains('已恢复')), isFalse);
      expectUnchanged(before);
    });

    test('写入后回滚失败不得声称数据未改动，保留本机快照', () async {
      raw.failWriteKeys.add(StorageKeys.chat);
      raw.failRemoveKeys.add(StorageKeys.notes);
      final result = await ops.restoreBackup(jsonEncode(_payload()));
      expect(result.ok, isFalse);
      expect(result.reasonCode, 'rollbackFailed');
      expect(result.rolledBack, isFalse);
      expect(result.reason, contains('回滚也未完成'));
      expect(result.reason, isNot(contains('本机数据未改动')));
      expect(result.lines, contains('笔记：恢复结果无法确认'));
      expect(raw.has(RestoreSnapshot.key), isTrue);
    });
  });
}
