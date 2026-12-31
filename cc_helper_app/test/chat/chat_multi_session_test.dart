// ============================================================================
// test/chat/chat_multi_session_test.dart —— P1-8 · 对话多会话 + 上下文裁剪可见化
// ----------------------------------------------------------------------------
// 依据：审阅报告 P1-8（对话体验：多会话 + 上下文裁剪可见化）。
//
//
// U1 token 粗估（空串 / 中文 / 英文 / 混合）；
// U2 归档标题推导（首条用户消息 / 超长截断 / 空白折叠 / 无用户消息取首条）；
// U3 归档摘要 JSON 往返与非法行 → null；
// U4 持久化归档：归档后活动键清空、归档键与索引落盘、摘要最新在前、
// loadArchive 原样读回、stats 归零；
// U5 空会话归档 → null（不是失败）；
// U6 两次归档 → 索引两条、最新在前；
// U7 清空对话历史不碰归档；
// U8 内存实现归档往返；
// U9 活动档损坏 → 归档抛错、旧对话原样保留；索引损坏 → listArchives 抛错；
// U10 ContextWindowReport 的 dropped / truncated；
// U11 上下文窗口档位常量与解析（8 / 12 / 20 原样返回，非法值回退默认 12）；
// U12 上下文窗口档位持久化（cc_helper.chat_context_window 读写、非法/脏值回退 12、
// SharedPreferences 重建容器读回、写失败不假报成功）；
// U13 控制器按档位组装（8 / 20 / 缺省 / 非法 15、重启读回直接生效、
// 切档不改旧报告、OutboundGuard.verify 拦截不记报告）；
// U14 归档删除口（存储层：ChatHistoryArchiveDeleter 持久化源与内存源——
// 顺序先摘索引再删归档键、不存在抛错不改盘、删键失败如实报错残留键不可见、
// 索引损坏/写失败不删键、归档与删除共用串行写链）；
// W1 设置页「对话」组八行在场（PA-0C-gap 新增「上下文窗口」行，五行的断言已按
// PA-1B 追加偏好阈值 / 过期时长两行更新为七行）；历史统计行
// 如实显示条数与 token 粗估；「最近一次发送」未发送时显示「尚未发送」与默认上限；
// W2 新开话题：强确认 → 归档 → 活动键清空、归档键与索引落盘、反馈如实、
// 回到对话页是空态、归档行计数 1；
// W3 取消 → 什么都不改；
// W4 空会话开新话题 → 如实反馈「没有可归档的内容」；
// W5 已归档列表 → 点一行进只读查看页（条目原样、只读横幅、无输入区）；
// W6 超限轮次：14 条历史 + 1 条新消息 → 报告带了 12 条、掉了 3 条以上，
// 设置页「带了 12 条历史」在场、对话页截断提示行在场；
// W7 在途轮次开新话题 → 被挡下（busy 反馈）、历史原样保留；
// W8 设置页「上下文窗口」档位行与拍板项 F：三档切换与持久化读回、未发送态上限联动、
// 写失败就地报错不改档位（OV-2）、以及已发送后切档不改写旧报告与本地历史；
// W9 归档列表删除入口（UI）：强确认文案核对与取消路径（零变更）、确认删除后
// 列表与设置页计数刷新且不动另一归档/活动会话/主信封、查看页无删除入口（拍板项 D）、
// 删键 IO 失败如实报错不假报成功且刷新后残留键不可见；
// W10 归档超 50 提示与不设硬上限（Q2 / 拍板项 E）：恰 50 个无提示行、
// 第 51 个归档照常成功落盘（含内存源 51 次归档验证）、列表页顶部渲染拍板项 E
// 提示行且设置页不加提示、提示不阻断后续删除并在删回 50 后自动消失。
//
//
// 本文件不碰附件缓存（新开话题不删缓存目录），故不用 `_settleClearChatRealIo`；
// 缓存根仍用 `createTemp` 隔离目录注入 `attachmentCacheDirectoryProvider`。
// ============================================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/agent/context_window.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/outbound_guard.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/attachment_cache.dart';
import 'package:cc_helper_app/chat/chat_archive_view_page.dart';
import 'package:cc_helper_app/chat/chat_archives_page.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/chat/widgets/message_bubble.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart'
    show SettingsNoteText, SettingsRow;
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';
import '../support/mocks.dart';
import '../support/scripted_chat_models.dart';

/// 构造一个**内存后端**的存储会话。
Future<StorageSession> _buildSession(FakeRawStore store) async {
  final queue = SerialWriteQueue();
  final service = StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
  final session = StorageSession(service);
  await session.load();
  return session;
}

/// 一份带主信封（最小合法）+ N 条对话历史的盘面。
FakeRawStore _storeWithChatEntries(int count) {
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
      'ledgerEntries': <dynamic>[],
      'weightSettings': <String, dynamic>{'unit': 'kg'},
      'deviceId': 'd-test0001',
      'lastCategory': null,
      'lastShelfByCat': <String, dynamic>{},
    }),
  );
  store.seed(
    'shelf-life-manager-v1_chat',
    jsonEncode(<String, dynamic>{
      'version': 1,
      'entries': <dynamic>[
        for (var i = 0; i < count; i++)
          <String, dynamic>{
            'id': 'm$i',
            'destination': scriptedEndpoint.fingerprint,
            'role': i.isEven ? 'user' : 'agent',
            'text': '第${i + 1}条消息内容',
            'createdAt': 1700000000000 + i * 1000,
          },
      ],
      'updatedAt': 1700000000000 + count * 1000,
    }),
  );
  return store;
}

/// 盘上归档键（`shelf-life-manager-v1_chat.archive.*`）。
Iterable<String> _archiveKeys(FakeRawStore store) {
  return store.disk.keys.where(
    (key) => key.startsWith('shelf-life-manager-v1_chat.archive.'),
  );
}

/// 设置页整页较高：用高视口（900×8000，DPR = 1），让「数据」组与「对话」组一屏内建成、可点
/// （PA-3A 在数据组加「自动备份」「自动备份周期」「保留份数」三行后整页超过 4600 高：
/// 「新开话题」行被推到 4683，4600 高的视口点不到它 → ListView 懒构建会把「对话」组留在屏外）。
void _useTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 8000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// 从对话页进入设置页（对话命令「打开设置」，纯本地识别，不进消息流）。
Future<void> _openSettings(WidgetTester tester) async {
  _useTallViewport(tester);
  await tester.pump();
  await tester.enterText(find.byKey(const Key('chat-input')), '打开设置');
  await tester.pumpAndSettle();
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await tester.pumpAndSettle();
  expect(find.byType(SettingsPage), findsOneWidget, reason: '前提：已进入设置页');
  await tester.tap(find.text('对话历史与上下文'));
  await tester.pumpAndSettle();
}

/// 从设置页回到对话页。
Future<void> _backToChat(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
  expect(find.byType(ChatPage), findsOneWidget, reason: '已回到对话页');
  expect(find.byType(SettingsPage), findsNothing);
}

/// 建一个**隔离的**缓存根目录（供用例注入 `attachmentCacheDirectoryProvider`）。
Future<Directory> _createCacheRoot(WidgetTester tester) async {
  late Directory cacheRoot;
  await tester.runAsync(() async {
    cacheRoot = await Directory.systemTemp.createTemp('cch_multi_session_');
  });
  addTearDown(() => cacheRoot.delete(recursive: true));
  return cacheRoot;
}

/// 泵起整应用（内存后端 + 脚本 LLM + 有 key + 内存密钥替身）。
Future<void> _pumpApp(
  WidgetTester tester,
  FakeRawStore store,
  StorageSession session,
  Directory cacheRoot, {
  ScriptedLlmClient? llm,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        llmClientProvider.overrideWithValue(llm ?? ScriptedLlmClient()),
        scriptedChatModels,
        keyStoreProvider.overrideWithValue(FakeKeyStore('test-key')),
        storageSessionProvider.overrideWithValue(session),
        secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        attachmentCacheDirectoryProvider.overrideWithValue(
          () async => cacheRoot,
        ),
      ],
      child: const CcHelperApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// 从设置页「对话」组内按标题取指定 [SettingsRow]（锚定反馈期间行会被包进
/// Column，经 `find.descendant` 下钻查找可同时覆盖常态与反馈态）。
SettingsRow _chatGroupRow(WidgetTester tester, String title) {
  final rows = tester
      .widgetList<SettingsRow>(
        find.descendant(
          of: find.byKey(const ValueKey<String>('settings-group-card-对话')),
          matching: find.byType(SettingsRow, skipOffstage: false),
        ),
      )
      .where((row) => row.title == title)
      .toList();
  expect(rows, hasLength(1), reason: '「对话」组内应恰有一行「$title」');
  return rows.single;
}

/// 直接挂载设置页（用于独立验证轻偏好读回、重建容器重启与写失败分支）。
Future<void> _pumpStandaloneSettings(
  WidgetTester tester,
  StorageSession session, {
  SettingsPrefs? prefs,
}) async {
  _useTallViewport(tester);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        if (prefs != null)
          settingsPrefsProvider.overrideWith((_) async => prefs),
      ],
      child: const MaterialApp(home: SettingsPage()),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

/// 写整数必失败的测试轻偏好（验证写失败不改状态、不假报成功）。
class _FailingIntSettingsPrefs extends MemorySettingsPrefs {
  _FailingIntSettingsPrefs([super.initial]);

  @override
  Future<void> setInt(String key, int value) async {
    throw StateError('模拟持久化写入失败');
  }
}

/// 模拟旧版 SharedPreferences 在平台写入失败前的乐观缓存（用于验证
/// [SharedSettingsPrefs.setInt] 对返回 false / 抛错的抛错与 `reload()` 清脏缓存）。
class _RejectedIntPlatformPrefs implements SharedPreferences {
  _RejectedIntPlatformPrefs({
    int initial = 8,
    this.throwOnWrite = false,
    this.throwOnReload = false,
  }) : _disk = initial,
       _cached = initial;

  final int _disk;
  int? _cached;
  final bool throwOnWrite;
  final bool throwOnReload;
  int reloadCalls = 0;

  @override
  Object? get(String key) => _cached;

  @override
  int? getInt(String key) => _cached;

  @override
  Future<bool> setInt(String key, int value) async {
    // 复现 SharedPreferences 先更新内存缓存、再落盘失败的行为。
    _cached = value;
    if (throwOnWrite) {
      throw StateError('模拟平台 setInt 异常');
    }
    return false;
  }

  @override
  Future<void> reload() async {
    reloadCalls++;
    if (throwOnReload) {
      throw StateError('模拟平台 reload 异常');
    }
    _cached = _disk;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 可切换拦截状态的出站守卫（验证 OutboundGuard.verify 失败时不记入 contextReport）。
class _ToggleableOutboundGuard extends OutboundGuard {
  _ToggleableOutboundGuard({this.shouldBlock = false});

  bool shouldBlock;

  @override
  void verify(LlmRequest request, {required bool notesAuthorized}) {
    if (shouldBlock) {
      throw const OutboundViolation(kViolationContextWithoutAuthorization);
    }
    super.verify(request, notesAuthorized: notesAuthorized);
  }
}

/// 记录读写删顺序并支持按需挂起/抛错的 [FakeRawStore] 扩展（用于 U14）。
class _OrderedFakeRawStore extends FakeRawStore {
  final List<String> ops = <String>[];
  final Set<String> throwOnRemoveKeys = <String>{};
  final Set<String> throwOnWriteKeys = <String>{};
  Completer<void>? gateBeforeArchiveWrite;
  Completer<void>? archiveWriteEntered;

  @override
  Future<RawRead> read(String key) {
    ops.add('read:$key');
    return super.read(key);
  }

  @override
  Future<bool> write(String key, Object value) async {
    ops.add('write:$key');
    if (gateBeforeArchiveWrite != null &&
        key.startsWith('${StorageKeys.chat}.archive.')) {
      final gate = gateBeforeArchiveWrite!;
      gateBeforeArchiveWrite = null;
      if (archiveWriteEntered != null && !archiveWriteEntered!.isCompleted) {
        archiveWriteEntered!.complete();
      }
      await gate.future;
    }
    if (throwOnWriteKeys.contains(key)) {
      throw StateError('模拟写入异常: $key');
    }
    return super.write(key, value);
  }

  @override
  Future<bool> remove(String key) async {
    ops.add('remove:$key');
    if (throwOnRemoveKeys.contains(key)) {
      throw StateError('模拟删键异常: $key');
    }
    return super.remove(key);
  }
}

/// 让控制器异步发送与落盘微任务跑完（用于纯 ProviderContainer 控制器测试）。
Future<void> _settleChatAsync() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// 构造控制器组装测试夹具（预置 [initialHistoryCount] 条历史并装载进控制器）。
Future<
  ({ProviderContainer container, ScriptedLlmClient llm, FakeRawStore store})
>
_createControllerHarness({
  required int initialHistoryCount,
  OutboundGuard? outboundGuard,
  int replyCount = 1,
}) async {
  final store = _storeWithChatEntries(initialHistoryCount);
  final session = await _buildSession(store);
  final llm = ScriptedLlmClient(
    responses: <List<LlmEvent>>[
      for (var i = 0; i < replyCount; i++)
        <LlmEvent>[const TextDelta('好的。'), const Done()],
    ],
  );
  final container = ProviderContainer(
    overrides: [
      llmClientProvider.overrideWithValue(llm),
      scriptedChatModels,
      keyStoreProvider.overrideWithValue(FakeKeyStore('test-key')),
      storageSessionProvider.overrideWithValue(session),
      if (outboundGuard != null)
        outboundGuardProvider.overrideWithValue(outboundGuard),
    ],
  );
  addTearDown(container.dispose);
  await container.read(chatControllerProvider.notifier).initHistory();
  return (container: container, llm: llm, store: store);
}

void main() {
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('U1 token 粗估', () {
    test('空串 0；中文约 1.5 字 1 token；英文约 4 字符 1 token', () {
      expect(estimateTokens(''), 0);
      // 4 个汉字 → ceil(4 / 1.5) = 3。
      expect(estimateTokens('你好世界'), 3);
      // 11 个拉丁字符（含空格）→ ceil(11 / 4) = 3。
      expect(estimateTokens('hello world'), 3);
      // 混合：2 汉字 + 8 拉丁字符 → 2 + 2 = 4。
      expect(estimateTokens('你好abcdefgh'), 4);
    });
  });

  group('U2 归档标题推导', () {
    test('取首条用户消息；空白折叠；超 20 字截断', () {
      final entries = <ChatHistoryEntry>[
        ChatHistoryEntry(
          id: 'm1',
          role: 'agent',
          text: '记好了。',
          createdAt: DateTime(2026, 12, 9, 9),
        ),
        ChatHistoryEntry(
          id: 'm2',
          role: 'user',
          text: ' 帮我\n记一下 明天的安排 ',
          createdAt: DateTime(2026, 12, 9, 9, 1),
        ),
      ];
      expect(deriveArchiveTitle(entries), '帮我 记一下 明天的安排');
      final long = <ChatHistoryEntry>[
        ChatHistoryEntry(
          id: 'm1',
          role: 'user',
          text: '一二三四五六七八九十一二三四五六七八九十一二三四五',
          createdAt: DateTime(2026, 12, 9, 9),
        ),
      ];
      expect(deriveArchiveTitle(long).runes.length, 20);
      final noUser = <ChatHistoryEntry>[
        ChatHistoryEntry(
          id: 'm1',
          role: 'agent',
          text: '今日简报',
          createdAt: DateTime(2026, 12, 9, 9),
        ),
      ];
      expect(deriveArchiveTitle(noUser), '今日简报');
    });
  });

  group('U3 归档摘要 JSON 往返', () {
    test('toJson/fromJson 往返；非法行 → null', () {
      final summary = ChatSessionSummary(
        id: 'a1',
        title: '记一笔午餐',
        createdAt: _FakeTime.t0,
        updatedAt: _FakeTime.t1,
        messageCount: 2,
      );
      final restored = ChatSessionSummary.fromJson(
        jsonDecode(jsonEncode(summary.toJson())),
      );
      expect(restored?.id, 'a1');
      expect(restored?.title, '记一笔午餐');
      expect(restored?.messageCount, 2);
      expect(restored?.createdAt, _FakeTime.t0);
      expect(
        ChatSessionSummary.fromJson(<String, Object?>{'id': 'a1'}),
        isNull,
      );
      expect(ChatSessionSummary.fromJson('not-a-map'), isNull);
    });
  });

  group('U4-U7 持久化归档', () {
    test('归档后活动键清空、归档键与索引落盘、读回原样、stats 归零', () async {
      final store = _storeWithChatEntries(2);
      final history = PersistedChatHistorySource(rawStore: store);

      final summary = await history.archiveCurrent();
      expect(summary, isNotNull);
      expect(summary!.title, '第1条消息内容', reason: '标题 = 首条用户消息');
      expect(summary.messageCount, 2);
      expect(
        store.has('shelf-life-manager-v1_chat'),
        isFalse,
        reason: '活动键已清空',
      );
      expect(_archiveKeys(store).length, 1, reason: '归档键落盘');
      expect(store.has('shelf-life-manager-v1_chat_archives'), isTrue);

      final listed = await history.listArchives();
      expect(listed.length, 1);
      expect(listed.single.id, summary.id);
      final loaded = await history.loadArchive(summary.id);
      expect(loaded.length, 2);
      expect(loaded.first.text, '第1条消息内容');
      expect(loaded.last.text, '第2条消息内容');
      final stats = await history.stats();
      expect(stats.entryCount, 0);
      expect(stats.estimatedTokens, 0);
    });

    test('空会话归档 → null（不是失败）；活动键不动', () async {
      final store = _storeWithChatEntries(0);
      final history = PersistedChatHistorySource(rawStore: store);
      expect(await history.archiveCurrent(), isNull);
      expect(_archiveKeys(store), isEmpty);
      expect(store.has('shelf-life-manager-v1_chat_archives'), isFalse);
    });

    test('两次归档 → 索引两条、最新在前', () async {
      final store = _storeWithChatEntries(2);
      final history = PersistedChatHistorySource(rawStore: store);
      final first = await history.archiveCurrent();
      await history.append(
        ChatHistoryEntry(
          id: 'm9',
          role: 'user',
          text: '第二段话题',
          createdAt: DateTime(2026, 12, 10, 9),
        ),
      );
      final second = await history.archiveCurrent();
      expect(first, isNotNull);
      expect(second, isNotNull);
      final listed = await history.listArchives();
      expect(listed.map((item) => item.id).toList(), <String>[
        second!.id,
        first!.id,
      ], reason: '最新在前');
      expect(listed.first.title, '第二段话题');
    });

    test('清空对话历史不碰归档（活动键清、归档键与索引都在）', () async {
      final store = _storeWithChatEntries(2);
      final history = PersistedChatHistorySource(rawStore: store);
      await history.archiveCurrent();
      await history.append(
        ChatHistoryEntry(
          id: 'm9',
          role: 'user',
          text: '新话题第一条',
          createdAt: DateTime(2026, 12, 10, 9),
        ),
      );
      expect(await history.clear(), isTrue);
      expect(store.has('shelf-life-manager-v1_chat'), isFalse);
      expect(_archiveKeys(store).length, 1, reason: '归档键不受影响');
      expect((await history.listArchives()).length, 1, reason: '索引不受影响');
    });

    test('stats 的条数与 token 粗估与盘上一致', () async {
      final store = _storeWithChatEntries(2);
      final history = PersistedChatHistorySource(rawStore: store);
      final stats = await history.stats();
      expect(stats.entryCount, 2);
      expect(
        stats.estimatedTokens,
        estimateTokens('第1条消息内容') + estimateTokens('第2条消息内容'),
      );
    });
  });

  group('U8 内存实现归档往返', () {
    test('append → archive → list/load/stats', () async {
      final history = InMemoryChatHistorySource();
      await history.append(
        ChatHistoryEntry(
          id: 'm1',
          role: 'user',
          text: '记一笔午餐 35',
          createdAt: DateTime(2026, 12, 9, 9),
        ),
      );
      await history.append(
        ChatHistoryEntry(
          id: 'm2',
          role: 'agent',
          text: '记好了。',
          createdAt: DateTime(2026, 12, 9, 9, 1),
        ),
      );
      final summary = await history.archiveCurrent();
      expect(summary, isNotNull);
      expect(summary!.title, '记一笔午餐 35');
      expect(history.length, 0);
      expect((await history.listArchives()).length, 1);
      expect((await history.loadArchive(summary.id)).length, 2);
      expect((await history.stats()).entryCount, 0);
      expect(await history.archiveCurrent(), isNull, reason: '已空 → null');
      await expectLater(
        history.loadArchive('no-such-id'),
        throwsA(isA<ToolReadException>()),
      );
    });
  });

  group('U9 坏档如实报错', () {
    test('活动档损坏 → 归档抛错、旧对话原样保留', () async {
      final store = _storeWithChatEntries(2);
      store.seed('shelf-life-manager-v1_chat', 'not-json{{{');
      final history = PersistedChatHistorySource(rawStore: store);
      await expectLater(
        history.archiveCurrent(),
        throwsA(isA<ToolReadException>()),
      );
      expect(
        store.disk['shelf-life-manager-v1_chat'],
        'not-json{{{',
        reason: '坏档留底，不整份重写',
      );
      expect(_archiveKeys(store), isEmpty);
      await expectLater(
        history.stats(),
        throwsA(isA<ToolReadException>()),
        reason: '统计读不出来也不伪装 0 条',
      );
    });

    test('索引损坏 → listArchives 抛错（不伪装成「没有归档」）', () async {
      final store = _storeWithChatEntries(0);
      store.seed('shelf-life-manager-v1_chat_archives', 'not-json{{{');
      final history = PersistedChatHistorySource(rawStore: store);
      await expectLater(
        history.listArchives(),
        throwsA(isA<ToolReadException>()),
      );
    });
  });

  group('U10 裁剪报告', () {
    test('dropped / truncated', () {
      const report = ContextWindowReport(
        included: 12,
        available: 15,
        estimatedTokens: 100,
        limit: 12,
      );
      expect(report.dropped, 3);
      expect(report.truncated, isTrue);
      const full = ContextWindowReport(
        included: 5,
        available: 5,
        estimatedTokens: 40,
        limit: 12,
      );
      expect(full.dropped, 0);
      expect(full.truncated, isFalse);
    });
  });

  group('U11 上下文窗口档位与解析', () {
    test('kContextWindowChoices 恰为三档且含默认档 12', () {
      expect(kContextWindowMaxEntries, 12);
      expect(kContextWindowChoices, const <int>[8, 12, 20]);
      expect(kContextWindowChoices.length, 3);
      expect(kContextWindowChoices, contains(kContextWindowMaxEntries));
    });

    test('resolveContextWindowEntries 对三档原样返回，非法值一律回退 12', () {
      for (final choice in const <int>[8, 12, 20]) {
        expect(
          resolveContextWindowEntries(choice),
          choice,
          reason: '合法档位 $choice 应原样返回',
        );
      }
      for (final invalid in const <Object?>[
        0,
        -8,
        15,
        100,
        null,
        '12',
        'abc',
        12.0,
        true,
      ]) {
        expect(
          resolveContextWindowEntries(invalid),
          kContextWindowMaxEntries,
          reason: '非法值 $invalid 应回退默认档 12',
        );
      }
    });
  });

  group('U12 上下文窗口档位持久化', () {
    test('键名为 cc_helper.chat_context_window；读封装缺省/非法/非整数均回退 12', () async {
      expect(
        SettingsPrefKeys.chatContextWindow,
        'cc_helper.chat_context_window',
      );
      expect(readChatContextWindow(null), kContextWindowMaxEntries);
      expect(
        readChatContextWindow(MemorySettingsPrefs()),
        kContextWindowMaxEntries,
      );

      for (final choice in kContextWindowChoices) {
        final prefs = MemorySettingsPrefs(<String, Object>{
          SettingsPrefKeys.chatContextWindow: choice,
        });
        expect(readChatContextWindow(prefs), choice);
      }

      for (final invalid in const <Object>[0, -8, 15, '8', 12.0, true]) {
        final prefs = MemorySettingsPrefs(<String, Object>{
          SettingsPrefKeys.chatContextWindow: invalid,
        });
        expect(
          readChatContextWindow(prefs),
          kContextWindowMaxEntries,
          reason: '内存轻偏好中非法值 $invalid 应回退 12',
        );
      }

      // SharedSettingsPrefs 遇到非 int 脏值不抛 TypeError，安全回退 12。
      SharedPreferences.setMockInitialValues(<String, Object>{
        SettingsPrefKeys.chatContextWindow: 'not-an-int',
      });
      final shared = SharedSettingsPrefs(await SharedPreferences.getInstance());
      expect(shared.getInt(SettingsPrefKeys.chatContextWindow), isNull);
      expect(readChatContextWindow(shared), kContextWindowMaxEntries);
    });

    test('写封装只接受三档；闭集外拒绝且不覆盖旧值；底层失败返回 false', () async {
      final prefs = MemorySettingsPrefs();
      expect(await writeChatContextWindow(prefs, 8), isTrue);
      expect(prefs.getInt(SettingsPrefKeys.chatContextWindow), 8);
      expect(readChatContextWindow(prefs), 8);

      // 闭集外值拒绝且保留旧值 8。
      expect(await writeChatContextWindow(prefs, 15), isFalse);
      expect(await writeChatContextWindow(prefs, 0), isFalse);
      expect(prefs.getInt(SettingsPrefKeys.chatContextWindow), 8);

      // 底层写失败返回 false，不假报成功且旧值原样保留。
      final failing = _FailingIntSettingsPrefs(<String, Object>{
        SettingsPrefKeys.chatContextWindow: 8,
      });
      expect(await writeChatContextWindow(failing, 20), isFalse);
      expect(readChatContextWindow(failing), 8);
    });

    test('SharedSettingsPrefs.setInt 平台返回 false 或抛错时抛异常并 reload 清除脏缓存', () async {
      // ① 平台 setInt 返回 false → 抛 StateError，触发 reload 清掉乐观缓存的 20。
      final falsePlatform = _RejectedIntPlatformPrefs(initial: 8);
      final falsePrefs = SharedSettingsPrefs(falsePlatform);
      await expectLater(
        falsePrefs.setInt(SettingsPrefKeys.chatContextWindow, 20),
        throwsA(isA<StateError>()),
      );
      expect(falsePlatform.reloadCalls, 1);
      expect(
        falsePrefs.getInt(SettingsPrefKeys.chatContextWindow),
        8,
        reason: '写失败后必须 reload 清除未落盘的乐观缓存值',
      );
      expect(readChatContextWindow(falsePrefs), 8);

      // ② 经 writeChatContextWindow 走生产 SharedSettingsPrefs 链路同样返回 false 且清脏缓存。
      final writeFalsePlatform = _RejectedIntPlatformPrefs(initial: 8);
      final writeFalsePrefs = SharedSettingsPrefs(writeFalsePlatform);
      expect(await writeChatContextWindow(writeFalsePrefs, 20), isFalse);
      expect(writeFalsePlatform.reloadCalls, 1);
      expect(readChatContextWindow(writeFalsePrefs), 8);

      // ③ 平台 setInt 直接抛错 → 原样抛出并 reload 恢复旧值。
      final throwPlatform = _RejectedIntPlatformPrefs(
        initial: 8,
        throwOnWrite: true,
      );
      final throwPrefs = SharedSettingsPrefs(throwPlatform);
      await expectLater(
        throwPrefs.setInt(SettingsPrefKeys.chatContextWindow, 20),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            '模拟平台 setInt 异常',
          ),
        ),
      );
      expect(throwPlatform.reloadCalls, 1);
      expect(throwPrefs.getInt(SettingsPrefKeys.chatContextWindow), 8);

      // ④ reload 自身抛错时不覆盖原始写失败异常。
      final reloadFailPlatform = _RejectedIntPlatformPrefs(
        initial: 8,
        throwOnReload: true,
      );
      final reloadFailPrefs = SharedSettingsPrefs(reloadFailPlatform);
      await expectLater(
        reloadFailPrefs.setInt(SettingsPrefKeys.chatContextWindow, 20),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('偏好未保存'),
          ),
        ),
      );
      expect(reloadFailPlatform.reloadCalls, 1);
    });

    test('SharedPreferences 写入后重建 ProviderContainer 仍读回生效（重启口径）', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final first = ProviderContainer();
      addTearDown(first.dispose);

      await first.read(settingsPrefsProvider.future);
      expect(
        first.read(chatContextWindowProvider),
        kContextWindowMaxEntries,
        reason: '缺省（从未设置）回退默认档 12',
      );

      final saved = await first
          .read(chatContextWindowProvider.notifier)
          .setEntries(8);
      expect(saved, isTrue);
      expect(first.read(chatContextWindowProvider), 8);

      // 验证底层 SharedPreferences 已落 int 键。
      final rawPrefs = await SharedPreferences.getInstance();
      expect(rawPrefs.getInt(SettingsPrefKeys.chatContextWindow), 8);

      // 模拟重启：释放旧容器、新建容器（不重设 mock 初始值）→ 读回 8。
      first.dispose();
      final restarted = ProviderContainer();
      addTearDown(restarted.dispose);
      expect(
        restarted.read(chatContextWindowProvider),
        kContextWindowMaxEntries,
        reason: '轻偏好尚未就绪时先同步回退默认档 12，不阻塞',
      );
      await restarted.read(settingsPrefsProvider.future);
      expect(
        restarted.read(chatContextWindowProvider),
        8,
        reason: '轻偏好就绪后自动合并重启前写入的档位 8',
      );
    });

    test('手写非法值 15 重建容器回退 12；Notifier 写非法或失败时不改状态', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SettingsPrefKeys.chatContextWindow: 15,
      });
      final badContainer = ProviderContainer();
      addTearDown(badContainer.dispose);
      await badContainer.read(settingsPrefsProvider.future);
      expect(badContainer.read(chatContextWindowProvider), 12);

      // 写非法档位与底层写失败均返回 false 且保持旧状态不变。
      final failingPrefs = _FailingIntSettingsPrefs(<String, Object>{
        SettingsPrefKeys.chatContextWindow: 20,
      });
      final failContainer = ProviderContainer(
        overrides: [
          settingsPrefsProvider.overrideWith((Ref ref) async => failingPrefs),
        ],
      );
      addTearDown(failContainer.dispose);
      await failContainer.read(settingsPrefsProvider.future);
      expect(failContainer.read(chatContextWindowProvider), 20);

      expect(
        await failContainer
            .read(chatContextWindowProvider.notifier)
            .setEntries(15),
        isFalse,
      );
      expect(failContainer.read(chatContextWindowProvider), 20);

      expect(
        await failContainer
            .read(chatContextWindowProvider.notifier)
            .setEntries(8),
        isFalse,
      );
      expect(
        failContainer.read(chatContextWindowProvider),
        20,
        reason: '写失败不得改可见状态（OV-2）',
      );

      // 偏好未就绪时同步读回默认档 12（不阻塞）。
      final pending = ProviderContainer(
        overrides: [
          settingsPrefsProvider.overrideWith(
            (Ref ref) => Completer<SettingsPrefs>().future,
          ),
        ],
      );
      addTearDown(pending.dispose);
      expect(pending.read(chatContextWindowProvider), kContextWindowMaxEntries);
    });
  });

  group('U13 控制器按档位组装与报告纪律', () {
    test(
      '档位 8、available 12：只带最近 8 条、limit=8、dropped=4、truncated=true，本地历史完整保留',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          SettingsPrefKeys.chatContextWindow: 8,
        });
        final harness = await _createControllerHarness(initialHistoryCount: 11);

        harness.container
            .read(chatControllerProvider.notifier)
            .send('第12条触发消息');
        await _settleChatAsync();

        expect(harness.llm.callCount, 1);
        final dialogMessages = harness.llm.requests.single.messages
            .where((item) => item.role != 'system')
            .toList();
        expect(dialogMessages.length, 8, reason: '档位 8 应只带最近 8 条');
        expect(dialogMessages.first.content, '第5条消息内容', reason: '最早 4 条已裁掉');
        expect(dialogMessages.last.content, '第12条触发消息', reason: '触发消息自身保留在尾部');

        final report = harness.container
            .read(chatControllerProvider)
            .contextReport;
        expect(report, isNotNull);
        expect(report!.included, 8);
        expect(report.available, 12);
        expect(report.limit, 8);
        expect(report.dropped, 4);
        expect(report.truncated, isTrue);
        expect(report.estimatedTokens, greaterThan(0));

        final stats = await PersistedChatHistorySource(rawStore: harness.store)
            .stats();
        expect(stats.entryCount, 13, reason: '裁剪只影响出网组装，盘上完整历史不删减');
      },
    );

    test(
      '档位 8、available 8：满窗不截断、全带 8 条、limit=8、dropped=0、truncated=false',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          SettingsPrefKeys.chatContextWindow: 8,
        });
        final harness = await _createControllerHarness(initialHistoryCount: 7);

        harness.container.read(chatControllerProvider.notifier).send('第8条触发消息');
        await _settleChatAsync();

        expect(harness.llm.callCount, 1);
        final dialogMessages = harness.llm.requests.single.messages
            .where((item) => item.role != 'system')
            .toList();
        expect(dialogMessages.length, 8, reason: 'available == 8 满窗应全带 8 条');
        expect(dialogMessages.first.content, '第1条消息内容');
        expect(dialogMessages.last.content, '第8条触发消息');

        final report = harness.container
            .read(chatControllerProvider)
            .contextReport;
        expect(report, isNotNull);
        expect(report!.included, 8);
        expect(report.available, 8);
        expect(report.limit, 8);
        expect(report.dropped, 0);
        expect(report.truncated, isFalse);
      },
    );

    test(
      '档位 20、available 12：全带 12 条、limit=20、dropped=0、truncated=false',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          SettingsPrefKeys.chatContextWindow: 20,
        });
        final harness = await _createControllerHarness(initialHistoryCount: 11);

        harness.container
            .read(chatControllerProvider.notifier)
            .send('第12条触发消息');
        await _settleChatAsync();

        expect(harness.llm.callCount, 1);
        final dialogMessages = harness.llm.requests.single.messages
            .where((item) => item.role != 'system')
            .toList();
        expect(dialogMessages.length, 12);
        expect(dialogMessages.first.content, '第1条消息内容');
        expect(dialogMessages.last.content, '第12条触发消息');

        final report = harness.container
            .read(chatControllerProvider)
            .contextReport;
        expect(report, isNotNull);
        expect(report!.included, 12);
        expect(report.available, 12);
        expect(report.limit, 20);
        expect(report.dropped, 0);
        expect(report.truncated, isFalse);
      },
    );

    test(
      '档位 20、available 22：只带最近 20 条、limit=20、dropped=2、truncated=true，本地历史完整保留',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          SettingsPrefKeys.chatContextWindow: 20,
        });
        final harness = await _createControllerHarness(initialHistoryCount: 21);

        harness.container
            .read(chatControllerProvider.notifier)
            .send('第22条触发消息');
        await _settleChatAsync();

        expect(harness.llm.callCount, 1);
        final dialogMessages = harness.llm.requests.single.messages
            .where((item) => item.role != 'system')
            .toList();
        expect(dialogMessages.length, 20, reason: '档位 20 超限时应只带最近 20 条');
        expect(dialogMessages.first.content, '第3条消息内容', reason: '最早 2 条已裁掉');
        expect(dialogMessages.last.content, '第22条触发消息', reason: '触发消息自身保留在尾部');

        final report = harness.container
            .read(chatControllerProvider)
            .contextReport;
        expect(report, isNotNull);
        expect(report!.included, 20);
        expect(report.available, 22);
        expect(report.limit, 20);
        expect(report.dropped, 2);
        expect(report.truncated, isTrue);
        expect(report.estimatedTokens, greaterThan(0));

        final stats = await PersistedChatHistorySource(rawStore: harness.store)
            .stats();
        expect(stats.entryCount, 23, reason: '档位 20 超限裁剪也不删减盘上完整历史');
      },
    );

    test('缺省（从未设置）与手写非法值 15：均按默认档 12 组装且 report.limit == 12', () async {
      // ① 缺省（setUp 已清为空）
      final defaultHarness = await _createControllerHarness(
        initialHistoryCount: 14,
      );
      defaultHarness.container
          .read(chatControllerProvider.notifier)
          .send('第15条触发消息');
      await _settleChatAsync();

      expect(defaultHarness.llm.callCount, 1);
      final defaultDialog = defaultHarness.llm.requests.single.messages
          .where((item) => item.role != 'system')
          .toList();
      expect(defaultDialog.length, 12);
      expect(defaultDialog.first.content, '第4条消息内容');
      expect(defaultDialog.last.content, '第15条触发消息');

      final defaultReport = defaultHarness.container
          .read(chatControllerProvider)
          .contextReport;
      expect(defaultReport, isNotNull);
      expect(defaultReport!.included, 12);
      expect(defaultReport.available, 15);
      expect(defaultReport.limit, 12);
      expect(defaultReport.dropped, 3);
      expect(defaultReport.truncated, isTrue);

      // ② 手写非法值 15
      SharedPreferences.setMockInitialValues(<String, Object>{
        SettingsPrefKeys.chatContextWindow: 15,
      });
      final invalidHarness = await _createControllerHarness(
        initialHistoryCount: 14,
      );
      invalidHarness.container
          .read(chatControllerProvider.notifier)
          .send('第15条触发消息');
      await _settleChatAsync();

      expect(invalidHarness.llm.callCount, 1);
      final invalidDialog = invalidHarness.llm.requests.single.messages
          .where((item) => item.role != 'system')
          .toList();
      expect(invalidDialog.length, 12);
      final invalidReport = invalidHarness.container
          .read(chatControllerProvider)
          .contextReport;
      expect(invalidReport, isNotNull);
      expect(invalidReport!.included, 12);
      expect(invalidReport.available, 15);
      expect(invalidReport.limit, 12);
      expect(invalidReport.dropped, 3);
      expect(invalidReport.truncated, isTrue);
    });

    test('重启口径：偏好经 SharedPreferences 写入后重建容器直接组装仍按新档位生效', () async {
      final first = ProviderContainer();
      addTearDown(first.dispose);
      final saved = await first
          .read(chatContextWindowProvider.notifier)
          .setEntries(8);
      expect(saved, isTrue);
      first.dispose();

      // 重建容器，不预先等待 settingsPrefsProvider.future，也不读 chatContextWindowProvider。
      final restarted = await _createControllerHarness(initialHistoryCount: 11);
      restarted.container.read(chatControllerProvider.notifier).send('重启后触发消息');
      await _settleChatAsync();

      expect(restarted.llm.callCount, 1);
      final dialogMessages = restarted.llm.requests.single.messages
          .where((item) => item.role != 'system')
          .toList();
      expect(dialogMessages.length, 8);
      final report = restarted.container
          .read(chatControllerProvider)
          .contextReport;
      expect(report, isNotNull);
      expect(report!.limit, 8);
      expect(report.included, 8);
      expect(report.available, 12);
      expect(report.dropped, 4);
      expect(report.truncated, isTrue);
    });

    test('切档不改写既有 contextReport 且不改盘上历史，下次组装自然刷新（拍板项 F）', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SettingsPrefKeys.chatContextWindow: 8,
      });
      final harness = await _createControllerHarness(
        initialHistoryCount: 11,
        replyCount: 2,
      );

      harness.container.read(chatControllerProvider.notifier).send('第一轮消息');
      await _settleChatAsync();

      final firstReport = harness.container
          .read(chatControllerProvider)
          .contextReport;
      expect(firstReport, isNotNull);
      expect(firstReport!.limit, 8);
      expect(firstReport.included, 8);
      expect(firstReport.available, 12);
      expect(firstReport.dropped, 4);
      expect(firstReport.truncated, isTrue);

      final historySource = PersistedChatHistorySource(rawStore: harness.store);
      final countBeforeSwitch = (await historySource.stats()).entryCount;

      // 切档到 20：不清空、不改写旧报告，也不改盘上历史。
      final switched = await harness.container
          .read(chatContextWindowProvider.notifier)
          .setEntries(20);
      expect(switched, isTrue);

      final afterSwitch = harness.container
          .read(chatControllerProvider)
          .contextReport;
      expect(
        identical(afterSwitch, firstReport),
        isTrue,
        reason: '切档不得清空或改写既有 contextReport（拍板项 F）',
      );
      expect(afterSwitch!.limit, 8);
      expect((await historySource.stats()).entryCount, countBeforeSwitch);

      // 下一次成功组装自然刷新为新档位 20。
      harness.container.read(chatControllerProvider.notifier).send('第二轮消息');
      await _settleChatAsync();

      expect(harness.llm.callCount, 2);
      final secondReport = harness.container
          .read(chatControllerProvider)
          .contextReport;
      expect(secondReport, isNotNull);
      expect(secondReport!.limit, 20);
      expect(secondReport.available, 14);
      expect(secondReport.included, 14);
      expect(secondReport.dropped, 0);
      expect(secondReport.truncated, isFalse);
    });

    test('OutboundGuard.verify 拦截时不记入也不覆盖 contextReport', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SettingsPrefKeys.chatContextWindow: 8,
      });
      final guard = _ToggleableOutboundGuard(shouldBlock: true);
      final harness = await _createControllerHarness(
        initialHistoryCount: 11,
        outboundGuard: guard,
        replyCount: 2,
      );

      // ① 首次被守卫拦截 → 不发出请求、不记入 contextReport。
      harness.container.read(chatControllerProvider.notifier).send('会被守卫拦截');
      await _settleChatAsync();

      expect(harness.llm.callCount, 0);
      expect(
        harness.container.read(chatControllerProvider).contextReport,
        isNull,
        reason: '报告记入须在 OutboundGuard.verify 之后，被拦截不产出报告',
      );

      // ② 放行成功组装一轮 → 记入档位 8 的报告。
      guard.shouldBlock = false;
      harness.container.read(chatControllerProvider.notifier).send('放行的一轮');
      await _settleChatAsync();

      expect(harness.llm.callCount, 1);
      final passedReport = harness.container
          .read(chatControllerProvider)
          .contextReport;
      expect(passedReport, isNotNull);
      expect(passedReport!.limit, 8);
      expect(passedReport.included, 8);
      expect(passedReport.truncated, isTrue);

      // ③ 切档到 20 后再次开启守卫拦截 → 失败组装不得覆盖既有报告。
      expect(
        await harness.container
            .read(chatContextWindowProvider.notifier)
            .setEntries(20),
        isTrue,
      );
      guard.shouldBlock = true;
      harness.container.read(chatControllerProvider.notifier).send('再次被守卫拦截');
      await _settleChatAsync();

      expect(harness.llm.callCount, 1);
      final afterSecondBlock = harness.container
          .read(chatControllerProvider)
          .contextReport;
      expect(
        identical(afterSecondBlock, passedReport),
        isTrue,
        reason: '被 OutboundGuard 拦截的组装不得覆盖上一次成功组装的报告',
      );
      expect(afterSecondBlock!.limit, 8);
    });

    test('轻偏好通道未就绪（挂起）时不阻塞发送，回退默认档 12；就绪后下一轮按落盘档位生效', () async {
      final prefsCompleter = Completer<SettingsPrefs>();
      final store = _storeWithChatEntries(14);
      final session = await _buildSession(store);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('第一轮回复。'), const Done()],
          <LlmEvent>[const TextDelta('第二轮回复。'), const Done()],
        ],
      );
      final container = ProviderContainer(
        overrides: [
          llmClientProvider.overrideWithValue(llm),
          scriptedChatModels,
          keyStoreProvider.overrideWithValue(FakeKeyStore('test-key')),
          storageSessionProvider.overrideWithValue(session),
          settingsPrefsProvider.overrideWith((_) => prefsCompleter.future),
        ],
      );
      addTearDown(container.dispose);
      await container.read(chatControllerProvider.notifier).initHistory();

      // 偏好通道持续挂起时：不阻塞发送，按默认档 12 组装。
      container.read(chatControllerProvider.notifier).send('偏好未就绪时的消息');
      await Future<void>.delayed(Duration.zero);

      expect(llm.callCount, 1);
      final firstDialog = llm.requests.first.messages
          .where((item) => item.role != 'system')
          .toList();
      expect(firstDialog.length, kContextWindowMaxEntries);
      final firstReport = container.read(chatControllerProvider).contextReport;
      expect(firstReport, isNotNull);
      expect(firstReport!.limit, kContextWindowMaxEntries);
      expect(firstReport.included, 12);
      expect(firstReport.available, 15);
      expect(firstReport.dropped, 3);
      expect(firstReport.truncated, isTrue);

      // 稍后偏好通道就绪（落盘为 8 条）→ 下一轮发送直接按 8 条生效。
      prefsCompleter.complete(
        MemorySettingsPrefs(<String, Object>{
          SettingsPrefKeys.chatContextWindow: 8,
        }),
      );
      await _settleChatAsync();

      container.read(chatControllerProvider.notifier).send('偏好就绪后的消息');
      await _settleChatAsync();

      expect(llm.callCount, 2);
      final secondDialog = llm.requests.last.messages
          .where((item) => item.role != 'system')
          .toList();
      expect(secondDialog.length, 8);
      final secondReport = container.read(chatControllerProvider).contextReport;
      expect(secondReport, isNotNull);
      expect(secondReport!.limit, 8);
      expect(secondReport.included, 8);
      expect(secondReport.truncated, isTrue);
    });
  });

  group('U14 归档删除口（存储层）', () {
    test('①② 持久化源：两归档删其一，先重写索引再删归档键，另一归档/活动会话/主信封原样', () async {
      final store = _OrderedFakeRawStore();
      final seedStore = _storeWithChatEntries(2);
      for (final entry in seedStore.disk.entries) {
        store.seed(entry.key, entry.value);
      }
      final mainBefore = store.disk[StorageKeys.main];
      final history = PersistedChatHistorySource(rawStore: store);
      expect(history, isA<ChatHistoryArchiveDeleter>());

      // 构造两份归档 + 一条当前活动会话消息。
      final first = await history.archiveCurrent();
      await history.append(
        ChatHistoryEntry(
          id: 'm-second',
          role: 'user',
          text: '第二段归档话题',
          createdAt: DateTime(2026, 12, 10, 9),
        ),
      );
      final second = await history.archiveCurrent();
      await history.append(
        ChatHistoryEntry(
          id: 'm-active',
          role: 'user',
          text: '当前活动对话不该被删',
          createdAt: DateTime(2026, 12, 10, 10),
        ),
      );
      expect(first, isNotNull);
      expect(second, isNotNull);
      final secondArchiveRawBefore =
          store.disk[StorageKeys.chatArchiveKey(second!.id)];
      final activeChatRawBefore = store.disk[StorageKeys.chat];

      store.ops.clear();
      await history.deleteArchive(first!.id);

      // 顺序：必须先原子重写索引信封，再删除归档键（拍板项 C）。
      final writeIndexPos = store.ops.indexOf(
        'write:${StorageKeys.chatArchiveIndex}',
      );
      final removeArchivePos = store.ops.indexOf(
        'remove:${StorageKeys.chatArchiveKey(first.id)}',
      );
      expect(writeIndexPos, greaterThanOrEqualTo(0));
      expect(removeArchivePos, greaterThan(writeIndexPos));

      // 被删归档键消失；索引只剩 second 且与 _encodeIndex 同构。
      expect(store.has(StorageKeys.chatArchiveKey(first.id)), isFalse);
      expect(
        store.disk[StorageKeys.chatArchiveKey(second.id)],
        secondArchiveRawBefore,
        reason: '另一归档键原样不动',
      );
      final rawIndex = jsonDecode(
        store.disk[StorageKeys.chatArchiveIndex]! as String,
      ) as Map<String, dynamic>;
      expect(rawIndex['version'], chatArchiveVersion);
      expect(rawIndex['updatedAt'], isA<int>());
      expect((rawIndex['sessions'] as List<dynamic>).length, 1);

      final listed = await history.listArchives();
      expect(listed.map((item) => item.id).toList(), <String>[second.id]);
      expect((await history.loadArchive(second.id)).single.text, '第二段归档话题');
      await expectLater(
        history.loadArchive(first.id),
        throwsA(isA<ToolReadException>()),
      );

      // 活动会话与业务主信封完全不受影响。
      expect(store.disk[StorageKeys.chat], activeChatRawBefore);
      expect(store.disk[StorageKeys.main], mainBefore);
      expect((await history.stats()).entryCount, 1);
      expect(history.lastError, isNull);
    });

    test('③ 持久化源：索引中不存在的 id 抛 ToolReadException，索引与归档键均未动', () async {
      // 场景 A：空盘（索引尚不存在）→ 抛错、不写不删。
      final emptyStore = _OrderedFakeRawStore();
      final emptyHistory = PersistedChatHistorySource(rawStore: emptyStore);
      await expectLater(
        emptyHistory.deleteArchive('missing-id'),
        throwsA(
          isA<ToolReadException>().having(
            (error) => error.reason,
            'reason',
            '这个已归档的话题找不到了。',
          ),
        ),
      );
      expect(emptyStore.writeLog, isEmpty);
      expect(emptyStore.removeLog, isEmpty);

      // 场景 B：已有归档 + 盘上存在不在索引内的孤立键 → 不存在的 id 与空串均抛错，盘面零变更。
      final store = _OrderedFakeRawStore();
      final seedStore = _storeWithChatEntries(2);
      for (final entry in seedStore.disk.entries) {
        store.seed(entry.key, entry.value);
      }
      final history = PersistedChatHistorySource(rawStore: store);
      final existing = await history.archiveCurrent();
      expect(existing, isNotNull);
      const orphanId = 'orphan-not-in-index';
      final orphanKey = StorageKeys.chatArchiveKey(orphanId);
      store.seed(orphanKey, '{"version":1,"entries":[]}');

      final indexBefore = store.disk[StorageKeys.chatArchiveIndex];
      final existingArchiveBefore =
          store.disk[StorageKeys.chatArchiveKey(existing!.id)];
      final writeCountBefore = store.writeLog.length;
      final removeCountBefore = store.removeLog.length;

      for (final missing in const <String>[orphanId, 'no-such-id', '']) {
        await expectLater(
          history.deleteArchive(missing),
          throwsA(isA<ToolReadException>()),
        );
      }
      expect(store.disk[StorageKeys.chatArchiveIndex], indexBefore);
      expect(
        store.disk[StorageKeys.chatArchiveKey(existing.id)],
        existingArchiveBefore,
      );
      expect(store.has(orphanKey), isTrue, reason: '索引无行时不得越权删键');
      expect(store.writeLog.length, writeCountBefore);
      expect(store.removeLog.length, removeCountBefore);
    });

    test('⑤ 持久化源：删键失败（返回 false 或抛异常）→ 索引已摘行、如实报错、残留键不可见', () async {
      final store = _OrderedFakeRawStore();
      final seedStore = _storeWithChatEntries(2);
      for (final entry in seedStore.disk.entries) {
        store.seed(entry.key, entry.value);
      }
      final history = PersistedChatHistorySource(rawStore: store);
      final first = await history.archiveCurrent();
      await history.append(
        ChatHistoryEntry(
          id: 'm-second',
          role: 'user',
          text: '第二个归档',
          createdAt: DateTime(2026, 12, 10, 9),
        ),
      );
      final second = await history.archiveCurrent();
      expect(first, isNotNull);
      expect(second, isNotNull);

      // 子场景 A：remove 返回 false。
      store.failRemoveKeys.add(StorageKeys.chatArchiveKey(first!.id));
      await expectLater(
        history.deleteArchive(first.id),
        throwsA(
          isA<ToolReadException>().having(
            (error) => error.reason,
            'reason',
            '已从列表移除，但内容文件删除失败',
          ),
        ),
      );
      expect(history.lastError, '已从列表移除，但内容文件删除失败');
      expect(
        history.lastError,
        isNot(contains('再次尝试')),
        reason: '拍板项 C / 评审员 P4：不承诺不存在的清理入口',
      );
      expect(
        (await history.listArchives()).map((item) => item.id).toList(),
        <String>[second!.id],
        reason: '索引已摘行，残留键不再出现在列表可见范围',
      );
      expect(
        store.has(StorageKeys.chatArchiveKey(first.id)),
        isTrue,
        reason: '内容文件删除确实失败，盘上残留键如实存在',
      );
      // 再次删除同一 id → 索引已无行，走「找不到」口径。
      await expectLater(
        history.deleteArchive(first.id),
        throwsA(
          isA<ToolReadException>().having(
            (error) => error.reason,
            'reason',
            '这个已归档的话题找不到了。',
          ),
        ),
      );

      // 子场景 B：remove 抛异常 → 同样转为如实文案，不泄漏底层异常。
      store.throwOnRemoveKeys.add(StorageKeys.chatArchiveKey(second.id));
      await expectLater(
        history.deleteArchive(second.id),
        throwsA(
          isA<ToolReadException>().having(
            (error) => error.reason,
            'reason',
            '已从列表移除，但内容文件删除失败',
          ),
        ),
      );
      expect(history.lastError, '已从列表移除，但内容文件删除失败');
      expect(await history.listArchives(), isEmpty);
      expect(store.has(StorageKeys.chatArchiveKey(second.id)), isTrue);
    });

    test('持久化源：索引重写失败或索引损坏 → 抛 ToolReadException 且绝不删归档键', () async {
      final store = _OrderedFakeRawStore();
      final seedStore = _storeWithChatEntries(2);
      for (final entry in seedStore.disk.entries) {
        store.seed(entry.key, entry.value);
      }
      final history = PersistedChatHistorySource(rawStore: store);
      final first = await history.archiveCurrent();
      expect(first, isNotNull);

      // ② 写索引返回 false → 抛错且不执行 ③ 删归档键。
      final removeCountBefore = store.removeLog.length;
      store.failWriteKeys.add(StorageKeys.chatArchiveIndex);
      await expectLater(
        history.deleteArchive(first!.id),
        throwsA(isA<ToolReadException>()),
      );
      expect(store.has(StorageKeys.chatArchiveKey(first.id)), isTrue);
      expect(store.removeLog.length, removeCountBefore);
      expect((await history.listArchives()).single.id, first.id);

      // ② 写索引抛异常 → 同样抛 ToolReadException 且不删归档键。
      store.failWriteKeys.clear();
      store.throwOnWriteKeys.add(StorageKeys.chatArchiveIndex);
      await expectLater(
        history.deleteArchive(first.id),
        throwsA(isA<ToolReadException>()),
      );
      expect(store.has(StorageKeys.chatArchiveKey(first.id)), isTrue);
      expect(store.removeLog.length, removeCountBefore);

      // 索引损坏 → 抛错、坏索引与归档键均原样保留。
      store.throwOnWriteKeys.clear();
      store.seed(StorageKeys.chatArchiveIndex, 'not-json{{{');
      final writeCountBeforeCorrupt = store.writeLog.length;
      await expectLater(
        history.deleteArchive(first.id),
        throwsA(isA<ToolReadException>()),
      );
      expect(store.disk[StorageKeys.chatArchiveIndex], 'not-json{{{');
      expect(store.has(StorageKeys.chatArchiveKey(first.id)), isTrue);
      expect(store.writeLog.length, writeCountBeforeCorrupt);
      expect(store.removeLog.length, removeCountBefore);
    });

    test('⑦ 持久化源：归档与删除并发/连续发起走同一串行写链，结果确定且错误不卡链', () async {
      final store = _OrderedFakeRawStore();
      final seedStore = _storeWithChatEntries(2);
      for (final entry in seedStore.disk.entries) {
        store.seed(entry.key, entry.value);
      }
      final history = PersistedChatHistorySource(rawStore: store);
      final first = await history.archiveCurrent();
      expect(first, isNotNull);

      // 往活动会话写入新话题，门控住下一次归档写盘。
      await history.append(
        ChatHistoryEntry(
          id: 'm-concurrent',
          role: 'user',
          text: '并发归档的新话题',
          createdAt: DateTime(2026, 12, 10, 11),
        ),
      );
      final gate = Completer<void>();
      final entered = Completer<void>();
      store.gateBeforeArchiveWrite = gate;
      store.archiveWriteEntered = entered;

      // 并发发起：先 archiveCurrent()（在写归档键处挂起），同时发起 deleteArchive(first.id)。
      final archiveFuture = history.archiveCurrent();
      await entered.future;
      final opsBeforeDelete = store.ops.length;
      final deleteFuture = history.deleteArchive(first!.id);
      await Future<void>.delayed(Duration.zero);
      expect(
        store.ops.length,
        opsBeforeDelete,
        reason: 'deleteArchive 必须在 _writeChain 上等待在途 archiveCurrent 完成',
      );

      // 放行归档 → 两者按序完成：索引保留新归档、摘掉旧归档，无竞态丢失。
      gate.complete();
      final second = await archiveFuture;
      await deleteFuture;
      expect(second, isNotNull);
      expect(
        (await history.listArchives()).map((item) => item.id).toList(),
        <String>[second!.id],
      );
      expect(store.has(StorageKeys.chatArchiveKey(first.id)), isFalse);
      expect(store.has(StorageKeys.chatArchiveKey(second.id)), isTrue);

      // 先归档紧接着删除刚归档的 id；并在一次失败删除后验证写链仍畅通。
      await history.append(
        ChatHistoryEntry(
          id: 'm-third',
          role: 'user',
          text: '第三段立刻删除',
          createdAt: DateTime(2026, 12, 10, 12),
        ),
      );
      final third = await history.archiveCurrent();
      expect(third, isNotNull);
      await history.deleteArchive(third!.id);
      expect(store.has(StorageKeys.chatArchiveKey(third.id)), isFalse);
      await expectLater(
        history.loadArchive(third.id),
        throwsA(isA<ToolReadException>()),
      );

      await expectLater(
        history.deleteArchive('does-not-exist'),
        throwsA(isA<ToolReadException>()),
      );
      await history.deleteArchive(second.id);
      expect(await history.listArchives(), isEmpty);
      expect(_archiveKeys(store), isEmpty);
    });

    test('内存源：InMemoryChatHistorySource 删除归档与不存在报错', () async {
      final history = InMemoryChatHistorySource();
      expect(history, isA<ChatHistoryArchiveDeleter>());

      await history.append(
        ChatHistoryEntry(
          id: 'm1',
          role: 'user',
          text: '内存归档一',
          createdAt: DateTime(2026, 12, 9, 9),
        ),
      );
      final first = await history.archiveCurrent();
      await history.append(
        ChatHistoryEntry(
          id: 'm2',
          role: 'user',
          text: '内存归档二',
          createdAt: DateTime(2026, 12, 9, 10),
        ),
      );
      final second = await history.archiveCurrent();
      await history.append(
        ChatHistoryEntry(
          id: 'm3',
          role: 'user',
          text: '当前活动消息',
          createdAt: DateTime(2026, 12, 9, 11),
        ),
      );
      expect(first, isNotNull);
      expect(second, isNotNull);

      await history.deleteArchive(first!.id);
      expect(
        (await history.listArchives()).map((item) => item.id).toList(),
        <String>[second!.id],
      );
      await expectLater(
        history.loadArchive(first.id),
        throwsA(isA<ToolReadException>()),
      );
      expect((await history.loadArchive(second.id)).single.text, '内存归档二');
      expect(history.length, 1, reason: '删除归档不碰当前活动会话');
      expect((await history.stats()).entryCount, 1);

      // 再次删除已删 id 或未知 id → 抛 ToolReadException，其余归档与活动会话不受影响。
      for (final missing in <String>[first.id, 'missing-id']) {
        await expectLater(
          history.deleteArchive(missing),
          throwsA(
            isA<ToolReadException>().having(
              (error) => error.reason,
              'reason',
              '这个已归档的话题找不到了。',
            ),
          ),
        );
      }
      expect((await history.listArchives()).single.id, second.id);
      expect(history.length, 1);
    });
  });

  group('W1 设置页「对话」组', () {
    testWidgets('八行在场；统计行如实显示条数与 token；未发送显示「尚未发送」与默认上限', (tester) async {
      final store = _storeWithChatEntries(2);
      final session = await _buildSession(store);
      final cacheRoot = await _createCacheRoot(tester);
      await _pumpApp(tester, store, session, cacheRoot);
      await _openSettings(tester);

      expect(find.text('对话'), findsOneWidget, reason: '新增的「对话」组');
      final chatRows = tester
          .widgetList<SettingsRow>(
            find.descendant(
              of: find.byKey(const ValueKey<String>('settings-group-card-对话')),
              matching: find.byType(SettingsRow, skipOffstage: false),
            ),
          )
          .toList();
      expect(chatRows.map((row) => row.title).toList(), <String>[
        '新开话题',
        '已归档的话题',
        '上下文窗口',
        '对话历史',
        '最近一次发送',
        '偏好可信度阈值',
        '候选提议过期时长',
      ], reason: '对话组七行按序在场');
      final windowRow = _chatGroupRow(tester, '上下文窗口');
      expect(windowRow.valueText, '12 条', reason: '未设置时默认 12 条');
      expect(windowRow.description, contains('本地历史始终完整保存'));
      expect(
        windowRow.description!.toLowerCase(),
        isNot(contains('token')),
        reason: '上下文窗口行说明不含 token 承诺（设计 4.4 纪律 3）',
      );
      expect(windowRow.onTap, isNotNull, reason: '上下文窗口行可点击切换档位');
      final lastSendRow = _chatGroupRow(tester, '最近一次发送');
      expect(lastSendRow.valueText, '尚未发送', reason: '还没发过消息');
      expect(lastSendRow.description, '还没发送过消息；上下文上限 12 条');
      // 简报可能追加一条历史 → 条数不断言精确值，只断言形态如实。
      expect(find.textContaining('条 · 约'), findsOneWidget);
      expect(find.textContaining('token'), findsWidgets);
      expect(find.text('尚未发送'), findsOneWidget, reason: '还没发过消息');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('数据与备份'));
      await tester.pumpAndSettle();
      expect(find.text('清空对话历史'), findsOneWidget, reason: '数据组原行还在');
    });
  });

  group('W2/W3/W4 新开话题流程', () {
    testWidgets('确认 → 归档：活动键清空、归档落盘、反馈如实、对话页回空态', (tester) async {
      final store = _storeWithChatEntries(2);
      final session = await _buildSession(store);
      final cacheRoot = await _createCacheRoot(tester);
      await _pumpApp(tester, store, session, cacheRoot);

      await _openSettings(tester);
      await tester.tap(find.text('新开话题'));
      await tester.pumpAndSettle();

      expect(find.text('要开启新话题吗？'), findsOneWidget);
      expect(find.textContaining('当前对话的全部消息记录'), findsOneWidget);
      expect(find.textContaining('不会被删掉'), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, '归档并开新话题'),
        findsOneWidget,
        reason: '确认按钮写明对象',
      );

      await tester.tap(find.widgetWithText(FilledButton, '归档并开新话题'));
      await tester.pumpAndSettle();

      expect(find.text('旧对话已归档，新话题开始了。'), findsOneWidget);
      expect(
        store.has('shelf-life-manager-v1_chat'),
        isFalse,
        reason: '活动键已清空',
      );
      expect(_archiveKeys(store).length, 1, reason: '归档键落盘');
      expect(store.has('shelf-life-manager-v1'), isTrue, reason: '业务数据不动');
      expect(find.text('1 个'), findsOneWidget, reason: '归档行计数 1');

      await _backToChat(tester);
      expect(find.text('你好，今天想先处理什么？'), findsOneWidget, reason: '空态如实回到引导语');
      expect(find.text('第1条消息内容'), findsNothing, reason: '可见流已归零');
    });

    testWidgets('取消 → 什么都不改', (tester) async {
      final store = _storeWithChatEntries(2);
      final session = await _buildSession(store);
      final cacheRoot = await _createCacheRoot(tester);
      await _pumpApp(tester, store, session, cacheRoot);

      await _openSettings(tester);
      await tester.tap(find.text('新开话题'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      expect(store.has('shelf-life-manager-v1_chat'), isTrue);
      expect(_archiveKeys(store), isEmpty);
      expect(find.text('旧对话已归档，新话题开始了。'), findsNothing);
      await _backToChat(tester);
      expect(find.text('第1条消息内容'), findsOneWidget, reason: '可见流也不变');
    });

    testWidgets('空会话开新话题 → 如实反馈「没有可归档的内容」', (tester) async {
      // ⚠️ 今日简报启动时会写一条历史 → 先关掉它，否则「空会话」不空。
      SharedPreferences.setMockInitialValues(<String, Object>{
        'cc_helper.briefing_enabled': false,
      });
      final store = _storeWithChatEntries(0);
      final session = await _buildSession(store);
      final cacheRoot = await _createCacheRoot(tester);
      await _pumpApp(tester, store, session, cacheRoot);

      await _openSettings(tester);
      await tester.tap(find.text('新开话题'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '归档并开新话题'));
      await tester.pumpAndSettle();

      expect(find.text('当前对话是空的，没有可归档的内容。'), findsOneWidget);
      expect(_archiveKeys(store), isEmpty);
    });
  });

  group('W5 已归档话题查看', () {
    testWidgets('列表 → 只读查看页：条目原样、只读横幅、无输入区', (tester) async {
      final store = _storeWithChatEntries(2);
      final session = await _buildSession(store);
      final cacheRoot = await _createCacheRoot(tester);
      await _pumpApp(tester, store, session, cacheRoot);

      // 先归档一次。
      await _openSettings(tester);
      await tester.tap(find.text('新开话题'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '归档并开新话题'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('已归档的话题'));
      await tester.pumpAndSettle();
      expect(find.byType(ChatArchivesPage), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ChatArchivesPage),
          matching: find.text('第1条消息内容'),
        ),
        findsOneWidget,
        reason: '归档标题 = 首条用户消息',
      );
      expect(find.textContaining('条 · '), findsOneWidget);
      expect(
        find.text(
          '归档话题只读。备份最多取最近 10 个归档话题，每个最多取最近 500 条。'
          '合计超过 512 KiB 时，从最旧的话题起整项略过，备份结果会提示。',
        ),
        findsOneWidget,
        reason: '备份口径如实写明',
      );

      await tester.tap(
        find.descendant(
          of: find.byType(ChatArchivesPage),
          matching: find.text('第1条消息内容'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ChatArchiveViewPage), findsOneWidget);
      expect(find.textContaining('这是已归档的话题，只读。'), findsOneWidget);
      // 标题与气泡同文（标题就是首条用户消息）→ 各断言一次：标题出现两次
      // （顶栏标题 + 气泡），气泡条目按 MessageBubble.entry 断言。
      expect(find.text('第1条消息内容'), findsWidgets, reason: '顶栏标题 + 气泡');
      final bubbles = <String>[
        for (final bubble in tester.widgetList<MessageBubble>(
          find.byType(MessageBubble),
        ))
          bubble.entry.text,
      ];
      expect(bubbles, contains('第1条消息内容'), reason: '归档条目原样读回');
      expect(bubbles, contains('第2条消息内容'));
      expect(
        find.byKey(const Key('chat-input')),
        findsNothing,
        reason: '只读页没有输入区',
      );
      expect(find.text('回到当前对话'), findsOneWidget);

      await tester.tap(find.text('回到当前对话'));
      await tester.pumpAndSettle();
      expect(find.byType(ChatArchivesPage), findsOneWidget, reason: '回到列表');
    });
  });

  group('W6 上下文裁剪可见化', () {
    testWidgets('超限轮次：对话页不显示裁剪提示，设置页保留统计', (tester) async {
      final store = _storeWithChatEntries(14);
      final session = await _buildSession(store);
      final cacheRoot = await _createCacheRoot(tester);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('好的。'), const Done()],
        ],
      );
      final container = ProviderContainer(
        overrides: [
          llmClientProvider.overrideWithValue(llm),
          scriptedChatModels,
          keyStoreProvider.overrideWithValue(FakeKeyStore('test-key')),
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          attachmentCacheDirectoryProvider.overrideWithValue(
            () async => cacheRoot,
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('chat-input')), '你好');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      final report = container.read(chatControllerProvider).contextReport;
      expect(report, isNotNull, reason: '请求组装成功 → 报告已记');
      expect(report!.included, kContextWindowMaxEntries, reason: '只带最近 12 条');
      expect(report.truncated, isTrue, reason: '14 条历史 + 当轮消息 > 12 条');
      expect(report.dropped, greaterThanOrEqualTo(3));

      // 对话页不再展示本轮历史条数等组装细节。
      expect(
        find.byKey(const Key('chat-context-truncated-hint')),
        findsNothing,
      );
      expect(find.textContaining('本轮只带了最近'), findsNothing);

      // 设置页「最近一次发送」行在场。
      await _openSettings(tester);
      expect(find.textContaining('带了 12 条历史'), findsOneWidget);
      expect(find.textContaining('已超限：最早的'), findsOneWidget);
    });
  });

  group('W7 在途轮次挡下新开话题', () {
    testWidgets('处理中的轮次 → busy 反馈、历史原样保留', (tester) async {
      final store = _storeWithChatEntries(2);
      final session = await _buildSession(store);
      final cacheRoot = await _createCacheRoot(tester);
      // autoClose = false：流保持打开 → 轮次一直「处理中」。
      final llm = ScriptedLlmClient(autoClose: false);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            scriptedChatModels,
            keyStoreProvider.overrideWithValue(FakeKeyStore('test-key')),
            storageSessionProvider.overrideWithValue(session),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
            attachmentCacheDirectoryProvider.overrideWithValue(
              () async => cacheRoot,
            ),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('chat-input')), '你好');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();

      // 不等回复，直接进设置页开新话题。
      _useTallViewport(tester);
      await tester.pump();
      unawaited(
        Navigator.of(tester.element(find.byType(ChatPage)))
            .pushNamed('/settings'),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPage), findsOneWidget);
      await tester.tap(find.text('对话历史与上下文'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('新开话题'));
      await tester.pumpAndSettle();

      expect(find.text('要开启新话题吗？'), findsNothing, reason: '在途先挡下，不弹确认框');
      expect(find.text('有消息正在处理，等它完成再开新话题。'), findsOneWidget);
      expect(store.has('shelf-life-manager-v1_chat'), isTrue, reason: '历史原样保留');
      expect(_archiveKeys(store), isEmpty);
    });
  });

  group('W8 设置页「上下文窗口」档位行与拍板项 F', () {
    testWidgets('⑥⑦ 三档切换、取消无动作、未发送态上限跟随当前档位且重启读回一致', (tester) async {
      final store = _storeWithChatEntries(2);
      final session = await _buildSession(store);
      await _pumpStandaloneSettings(tester, session);

      // 缺省默认 12 条；未发送态显示默认档位 12。
      expect(_chatGroupRow(tester, '上下文窗口').valueText, '12 条');
      expect(_chatGroupRow(tester, '最近一次发送').description, '还没发送过消息；上下文上限 12 条');

      // 打开三档弹层 → 三档俱全；点取消什么都不改。
      await tester.tap(find.text('上下文窗口'));
      await tester.pumpAndSettle();
      for (final label in <String>['8 条', '12 条', '20 条']) {
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text(label),
          ),
          findsOneWidget,
          reason: '选项弹层应列出档位 $label',
        );
      }
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('取消'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(_chatGroupRow(tester, '上下文窗口').valueText, '12 条');
      expect(find.textContaining('上下文窗口已改为'), findsNothing);
      final prefsAfterCancel = await SharedPreferences.getInstance();
      expect(
        prefsAfterCancel.getInt(SettingsPrefKeys.chatContextWindow),
        isNull,
        reason: '取消不写轻偏好',
      );

      // 切到 8 条 → 行值、未发送态上限与轻偏好全部更新为 8。
      await tester.tap(find.text('上下文窗口'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('8 条'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('上下文窗口已改为 8 条，下次发送生效。'), findsOneWidget);
      expect(_chatGroupRow(tester, '上下文窗口').valueText, '8 条');
      expect(
        _chatGroupRow(tester, '最近一次发送').description,
        '还没发送过消息；上下文上限 8 条',
        reason: '未发送态不再写死 12，如实显示当前档位 8',
      );
      final prefsAfterPick8 = await SharedPreferences.getInstance();
      expect(prefsAfterPick8.getInt(SettingsPrefKeys.chatContextWindow), 8);

      // 模拟重启（卸载并重建全新 ProviderScope）→ 读回 8 条，未发送态仍显示 8。
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await _pumpStandaloneSettings(tester, session);
      expect(
        _chatGroupRow(tester, '上下文窗口').valueText,
        '8 条',
        reason: '重建容器后从 SharedPreferences 读回 8 条',
      );
      expect(_chatGroupRow(tester, '最近一次发送').description, '还没发送过消息；上下文上限 8 条');

      // 再切到 20 条 → 行值与未发送态上限更新为 20。
      await tester.tap(find.text('上下文窗口'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('20 条'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('上下文窗口已改为 20 条，下次发送生效。'), findsOneWidget);
      expect(_chatGroupRow(tester, '上下文窗口').valueText, '20 条');
      expect(_chatGroupRow(tester, '最近一次发送').description, '还没发送过消息；上下文上限 20 条');
      final prefsAfterPick20 = await SharedPreferences.getInstance();
      expect(prefsAfterPick20.getInt(SettingsPrefKeys.chatContextWindow), 20);
    });

    testWidgets('写失败就地报错且不改档位与未发送态上限（OV-2）', (tester) async {
      final store = _storeWithChatEntries(2);
      final session = await _buildSession(store);
      final failingPrefs = _FailingIntSettingsPrefs(<String, Object>{
        SettingsPrefKeys.chatContextWindow: 20,
      });
      await _pumpStandaloneSettings(tester, session, prefs: failingPrefs);

      expect(_chatGroupRow(tester, '上下文窗口').valueText, '20 条');
      expect(_chatGroupRow(tester, '最近一次发送').description, '还没发送过消息；上下文上限 20 条');

      await tester.tap(find.text('上下文窗口'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('8 条'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('上下文窗口保存失败，档位未改。'), findsOneWidget);
      expect(_chatGroupRow(tester, '上下文窗口').valueText, '20 条');
      expect(_chatGroupRow(tester, '最近一次发送').description, '还没发送过消息；上下文上限 20 条');
    });

    testWidgets('冷启动轻偏好异步就绪期间打开弹层，再选 12 条不因过期快照跳过落盘', (tester) async {
      final store = _storeWithChatEntries(2);
      final session = await _buildSession(store);
      final prefsCompleter = Completer<SettingsPrefs>();
      final loadedPrefs = MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.chatContextWindow: 8,
      });

      _useTallViewport(tester);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            storageSessionProvider.overrideWithValue(session),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
            settingsPrefsProvider.overrideWith((_) => prefsCompleter.future),
          ],
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      // 轻偏好尚未就绪时界面先显示默认档 12 条。
      expect(_chatGroupRow(tester, '上下文窗口').valueText, '12 条');

      // 打开弹层（此时捕获的打开前参数为 12）。
      await tester.tap(find.text('上下文窗口'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);

      // 弹层打开期间落盘档位 8 加载完成，chatContextWindowProvider 更新为 8。
      prefsCompleter.complete(loadedPrefs);
      await tester.pumpAndSettle();

      // 用户在弹层中再选「12 条」：应与实时状态 8 比对而非过期快照 12，正常落盘 12。
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('12 条'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('上下文窗口已改为 12 条，下次发送生效。'), findsOneWidget);
      expect(_chatGroupRow(tester, '上下文窗口').valueText, '12 条');
      expect(
        loadedPrefs.getInt(SettingsPrefKeys.chatContextWindow),
        12,
        reason: '弹层期间落盘档位 8 就绪后再选 12，不应被打开前快照 12 误判为未变化',
      );
    });

    testWidgets('⑧ 拍板项 F：已发送后切档不改写旧报告与本地历史，下次发送按新档位刷新', (tester) async {
      // 关闭今日简报使条数完全确定（14 条预置历史 + 当轮消息）。
      SharedPreferences.setMockInitialValues(<String, Object>{
        'cc_helper.briefing_enabled': false,
      });
      final store = _storeWithChatEntries(14);
      final session = await _buildSession(store);
      final cacheRoot = await _createCacheRoot(tester);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('第一轮回复。'), const Done()],
          <LlmEvent>[const TextDelta('第二轮回复。'), const Done()],
        ],
      );
      final container = ProviderContainer(
        overrides: [
          llmClientProvider.overrideWithValue(llm),
          scriptedChatModels,
          keyStoreProvider.overrideWithValue(FakeKeyStore('test-key')),
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          attachmentCacheDirectoryProvider.overrideWithValue(
            () async => cacheRoot,
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 第一轮按默认档 12 发送 → available 15、included 12、dropped 3、truncated true。
      await tester.enterText(find.byKey(const Key('chat-input')), '第一轮消息');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      final firstReport = container.read(chatControllerProvider).contextReport;
      expect(firstReport, isNotNull);
      expect(firstReport!.limit, 12);
      expect(firstReport.included, 12);
      expect(firstReport.available, 15);
      expect(firstReport.dropped, 3);
      expect(firstReport.truncated, isTrue);

      final beforeSwitchEntries =
          ((jsonDecode(store.disk['shelf-life-manager-v1_chat']! as String)
                  as Map<String, dynamic>)['entries']
              as List<dynamic>);
      final beforeSwitchCount = beforeSwitchEntries.length;

      // 进设置页：档位行显 12 条，最近一次发送行显旧报告（limit 12、dropped 3）。
      await _openSettings(tester);
      expect(_chatGroupRow(tester, '上下文窗口').valueText, '12 条');
      final lastSendBeforeSwitch = _chatGroupRow(tester, '最近一次发送');
      expect(lastSendBeforeSwitch.valueText, contains('带了 12 条历史'));
      expect(
        lastSendBeforeSwitch.description,
        '已超限：最早的 3 条没带上，仅带最近 12 条；完整历史仍在本地',
      );

      // 切档到 20 条 → 档位行变为 20 条，但「最近一次发送」行与 contextReport 原样保留。
      await tester.tap(find.text('上下文窗口'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('20 条'),
        ),
      );
      await tester.pumpAndSettle();

      expect(_chatGroupRow(tester, '上下文窗口').valueText, '20 条');
      final lastSendAfterSwitch = _chatGroupRow(tester, '最近一次发送');
      expect(
        lastSendAfterSwitch.valueText,
        lastSendBeforeSwitch.valueText,
        reason: '拍板项 F：切档不改写既有发送报告值',
      );
      expect(
        lastSendAfterSwitch.description,
        lastSendBeforeSwitch.description,
        reason: '拍板项 F：切档不改写旧报告的 limit / dropped 说明',
      );
      expect(
        identical(
          container.read(chatControllerProvider).contextReport,
          firstReport,
        ),
        isTrue,
        reason: '拍板项 F：切档不清空也不替换 ChatState.contextReport',
      );
      final afterSwitchEntries =
          ((jsonDecode(store.disk['shelf-life-manager-v1_chat']! as String)
                  as Map<String, dynamic>)['entries']
              as List<dynamic>);
      expect(
        afterSwitchEntries.length,
        beforeSwitchCount,
        reason: '改档不改任何已存本地历史（设计 4.4 / 工单纪律 9）',
      );

      // 回到对话页再发一轮 → 按新档位 20 组装，报告与设置页「最近一次发送」自然刷新。
      await _backToChat(tester);
      await tester.enterText(find.byKey(const Key('chat-input')), '第二轮消息');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      final secondReport = container.read(chatControllerProvider).contextReport;
      expect(secondReport, isNotNull);
      expect(secondReport!.limit, 20);
      expect(secondReport.available, 17);
      expect(secondReport.included, 17);
      expect(secondReport.dropped, 0);
      expect(secondReport.truncated, isFalse);

      await _openSettings(tester);
      expect(_chatGroupRow(tester, '上下文窗口').valueText, '20 条');
      final lastSendAfterSecondSend = _chatGroupRow(tester, '最近一次发送');
      expect(lastSendAfterSecondSend.valueText, contains('带了 17 条历史'));
      expect(lastSendAfterSecondSend.description, '上下文上限 20 条；超出时只带最近的 20 条');
    });
  });

  group('W9 归档列表删除入口（UI）', () {
    Future<
      ({
        FakeRawStore store,
        StorageSession session,
        PersistedChatHistorySource history,
        ChatSessionSummary first,
        ChatSessionSummary second,
      })
    >
    seedTwoArchives({
      String firstText = '话题一内容',
      String secondText = '话题二内容',
    }) async {
      final store = _storeWithChatEntries(0);
      final history = PersistedChatHistorySource(rawStore: store);
      await history.append(
        ChatHistoryEntry(
          id: 'm-first-1',
          role: 'user',
          text: firstText,
          createdAt: DateTime(2026, 12, 10, 8),
        ),
      );
      await history.append(
        ChatHistoryEntry(
          id: 'm-first-2',
          role: 'agent',
          text: '话题一回复',
          createdAt: DateTime(2026, 12, 10, 8, 1),
        ),
      );
      final first = (await history.archiveCurrent())!;
      await history.append(
        ChatHistoryEntry(
          id: 'm-second-1',
          role: 'user',
          text: secondText,
          createdAt: DateTime(2026, 12, 10, 9),
        ),
      );
      final second = (await history.archiveCurrent())!;
      await history.append(
        ChatHistoryEntry(
          id: 'm-active-1',
          role: 'user',
          text: '当前活动对话不该被删',
          createdAt: DateTime(2026, 12, 10, 10),
        ),
      );
      final session = await _buildSession(store);
      return (
        store: store,
        session: session,
        history: history,
        first: first,
        second: second,
      );
    }

    testWidgets('④ 强确认文案符合规范；取消后归档键与索引逐字未动', (tester) async {
      final fixture = await seedTwoArchives();
      final indexBefore = fixture.store.disk[StorageKeys.chatArchiveIndex];
      final firstArchiveBefore =
          fixture.store.disk[StorageKeys.chatArchiveKey(fixture.first.id)];
      final secondArchiveBefore =
          fixture.store.disk[StorageKeys.chatArchiveKey(fixture.second.id)];
      final activeChatBefore = fixture.store.disk[StorageKeys.chat];
      final mainBefore = fixture.store.disk[StorageKeys.main];

      await _pumpStandaloneSettings(tester, fixture.session);
      expect(_chatGroupRow(tester, '已归档的话题').valueText, '2 个');
      await tester.tap(find.text('已归档的话题'));
      await tester.pumpAndSettle();

      expect(find.byType(ChatArchivesPage), findsOneWidget);
      expect(find.text('话题一内容'), findsOneWidget);
      expect(find.text('话题二内容'), findsOneWidget);

      await tester.tap(
        find.byKey(ValueKey<String>('archive-delete-${fixture.first.id}')),
      );
      await tester.pumpAndSettle();

      // 核对强确认文案（工单 §9 风险 4；OV-6）。
      expect(find.text('要删除这个已归档的话题吗？'), findsOneWidget);
      expect(find.text('会被删除：这个话题的全部归档消息记录。删除后不可恢复。'), findsOneWidget);
      expect(find.text('不会被删掉：当前对话、其他已归档的话题与业务数据。'), findsOneWidget);
      expect(
        find.widgetWithText(OutlinedButton, '删除归档话题'),
        findsOneWidget,
        reason: '危险确认按钮必须写明删除对象',
      );

      // 取消 → 盘上索引、归档键、活动会话、业务数据逐字未动。
      await tester.tap(find.byKey(const Key('strong-confirm-cancel')));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byKey(const Key('chat-archives-feedback')), findsNothing);
      expect(find.text('话题一内容'), findsOneWidget);
      expect(find.text('话题二内容'), findsOneWidget);
      expect(fixture.store.disk[StorageKeys.chatArchiveIndex], indexBefore);
      expect(
        fixture.store.disk[StorageKeys.chatArchiveKey(fixture.first.id)],
        firstArchiveBefore,
      );
      expect(
        fixture.store.disk[StorageKeys.chatArchiveKey(fixture.second.id)],
        secondArchiveBefore,
      );
      expect(fixture.store.disk[StorageKeys.chat], activeChatBefore);
      expect(fixture.store.disk[StorageKeys.main], mainBefore);
    });

    testWidgets('①②⑥ 确认删除后列表与设置页计数刷新、其余数据原样；查看页无删除入口（拍板项 D）', (tester) async {
      final fixture = await seedTwoArchives();
      final secondArchiveBefore =
          fixture.store.disk[StorageKeys.chatArchiveKey(fixture.second.id)];
      final activeChatBefore = fixture.store.disk[StorageKeys.chat];
      final mainBefore = fixture.store.disk[StorageKeys.main];

      await _pumpStandaloneSettings(tester, fixture.session);
      expect(_chatGroupRow(tester, '已归档的话题').valueText, '2 个');
      await tester.tap(find.text('已归档的话题'));
      await tester.pumpAndSettle();

      // 删除第一个归档 → 强确认执行。
      await tester.tap(
        find.byKey(ValueKey<String>('archive-delete-${fixture.first.id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, '删除归档话题'));
      await tester.pumpAndSettle();

      // 列表经 ref.invalidate(chatArchivesProvider) 刷新，不含已删项。
      expect(find.text('话题一内容'), findsNothing);
      expect(
        find.byKey(ValueKey<String>('archive-delete-${fixture.first.id}')),
        findsNothing,
      );
      expect(find.text('话题二内容'), findsOneWidget);
      final feedback = tester.widget<SettingsNoteText>(
        find.byKey(const Key('chat-archives-feedback')),
      );
      expect(feedback.text, '已删除归档话题。');
      expect(feedback.danger, isFalse);

      // 存储层核对：已删键消失、loadArchive 抛错、另一归档/活动会话/主信封原样。
      expect(
        fixture.store.has(StorageKeys.chatArchiveKey(fixture.first.id)),
        isFalse,
      );
      expect(
        fixture.store.disk[StorageKeys.chatArchiveKey(fixture.second.id)],
        secondArchiveBefore,
      );
      expect(fixture.store.disk[StorageKeys.chat], activeChatBefore);
      expect(fixture.store.disk[StorageKeys.main], mainBefore);
      expect(
        (await fixture.history.listArchives()).map((item) => item.id).toList(),
        <String>[fixture.second.id],
      );
      await expectLater(
        fixture.history.loadArchive(fixture.first.id),
        throwsA(isA<ToolReadException>()),
      );

      // 拍板项 D：进入只读查看页不提供任何删除入口。
      await tester.tap(find.text('话题二内容'));
      await tester.pumpAndSettle();
      expect(find.byType(ChatArchiveViewPage), findsOneWidget);
      expect(find.text('删除'), findsNothing, reason: '查看页保持纯只读，不加删除入口');
      expect(find.text('删除归档话题'), findsNothing);
      await tester.tap(find.text('回到当前对话'));
      await tester.pumpAndSettle();
      expect(find.byType(ChatArchivesPage), findsOneWidget);

      // 返回设置页 → 「已归档的话题」计数已同步刷新为 1 个。
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPage), findsOneWidget);
      expect(_chatGroupRow(tester, '已归档的话题').valueText, '1 个');

      // 再进列表删掉最后一个归档 → 列表刷新回到空态。
      await tester.tap(find.text('已归档的话题'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey<String>('archive-delete-${fixture.second.id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, '删除归档话题'));
      await tester.pumpAndSettle();

      expect(find.text('话题二内容'), findsNothing);
      expect(find.text('还没有已归档的话题。开新话题后，旧对话会出现在这里。'), findsOneWidget);
      expect(find.text('已删除归档话题。'), findsOneWidget);
    });

    testWidgets('⑤ 删键 IO 失败：如实报错并回滚归档索引', (tester) async {
      final fixture = await seedTwoArchives(
        firstText: '删键失败话题',
        secondText: '保留话题',
      );
      fixture.store.failRemoveKeys.add(
        StorageKeys.chatArchiveKey(fixture.first.id),
      );

      await _pumpStandaloneSettings(tester, fixture.session);
      await tester.tap(find.text('已归档的话题'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(ValueKey<String>('archive-delete-${fixture.first.id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, '删除归档话题'));
      await tester.pumpAndSettle();

      final feedback = tester.widget<SettingsNoteText>(
        find.byKey(const Key('chat-archives-feedback')),
      );
      expect(feedback.text, '删除归档失败');
      expect(feedback.danger, isTrue, reason: '删键失败必须如实走错误态，不假报成功');
      expect(feedback.text, isNot(contains('再次尝试')));
      expect(find.text('已删除归档话题。'), findsNothing);

      // 有关联删除确认时，内容删除失败后恢复索引，仍可重新尝试。
      expect(find.text('删键失败话题'), findsOneWidget);
      expect(find.text('保留话题'), findsOneWidget);
      expect(
        fixture.store.has(StorageKeys.chatArchiveKey(fixture.first.id)),
        isTrue,
        reason: '内容文件删除失败，索引和内容均保留',
      );
      expect(
        (await fixture.history.listArchives()).map((item) => item.id).toList(),
        <String>[fixture.second.id, fixture.first.id],
      );
    });
  });

  group('W10 归档超 50 提示与不设硬上限（Q2 / 拍板项 E）', () {
    /// 最小构造 N 条合法归档索引行（最新在前），避免为提示测试全量写 50 个归档键。
    FakeRawStore storeWithSeededArchiveIndex(int count) {
      final store = _storeWithChatEntries(0);
      final sessions = <Map<String, Object?>>[
        for (var i = count; i >= 1; i--)
          ChatSessionSummary(
            id: 'a_seed_$i',
            title: '历史归档话题 $i',
            createdAt: DateTime(2026, 12, 1, 8).add(Duration(minutes: i)),
            updatedAt: DateTime(2026, 12, 1, 8, 1).add(Duration(minutes: i)),
            messageCount: 2,
          ).toJson(),
      ];
      store.seed(
        StorageKeys.chatArchiveIndex,
        jsonEncode(<String, dynamic>{
          'version': chatArchiveVersion,
          'sessions': sessions,
          'updatedAt': DateTime(2026, 12, 1, 10).millisecondsSinceEpoch,
        }),
      );
      return store;
    }

    testWidgets('② 恰 50 个归档 → 列表页不显示超 50 提示行', (tester) async {
      final store = storeWithSeededArchiveIndex(kArchiveCountHintThreshold);
      final session = await _buildSession(store);

      await _pumpStandaloneSettings(tester, session);
      expect(_chatGroupRow(tester, '已归档的话题').valueText, '50 个');
      await tester.tap(find.text('已归档的话题'));
      await tester.pumpAndSettle();

      expect(find.byType(ChatArchivesPage), findsOneWidget);
      expect(
        find.text(
          '归档话题只读。备份最多取最近 10 个归档话题，每个最多取最近 500 条。'
          '合计超过 512 KiB 时，从最旧的话题起整项略过，备份结果会提示。',
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('chat-archives-count-hint')),
        findsNothing,
        reason: '恰 50 个未超过阈值，不渲染超 50 提示行',
      );
      expect(find.textContaining('超过 50 个'), findsNothing);
      expect(find.textContaining('归档不设上限'), findsNothing);
      expect(find.text('历史归档话题 50'), findsOneWidget);
    });

    testWidgets('①③④ 第 51 个归档照常成功落盘 → 列表页顶部显示拍板项 E 提示行，且不阻断后续删除', (
      tester,
    ) async {
      expect(kArchiveCountHintThreshold, 50);
      final store = storeWithSeededArchiveIndex(50);
      final history = PersistedChatHistorySource(rawStore: store);

      // ③ 已有 50 个归档时再归档第 51 个：不设硬上限，归档照常成功，键与索引都落盘。
      await history.append(
        ChatHistoryEntry(
          id: 'm-51-1',
          role: 'user',
          text: '第 51 个归档话题',
          createdAt: DateTime(2026, 12, 10, 12),
        ),
      );
      final archived51 = await history.archiveCurrent();
      expect(archived51, isNotNull, reason: '第 51 个归档不应被硬上限阻断');
      expect(archived51!.title, '第 51 个归档话题');
      expect(archived51.messageCount, 1);
      expect(
        store.has(StorageKeys.chatArchiveKey(archived51.id)),
        isTrue,
        reason: '第 51 个归档键必须落盘',
      );
      expect(store.has(StorageKeys.chat), isFalse, reason: '归档成功后活动会话键照常清空');
      final loaded51 = await history.loadArchive(archived51.id);
      expect(loaded51, hasLength(1));
      expect(loaded51.single.text, '第 51 个归档话题');

      final archivesAfter51 = await history.listArchives();
      expect(archivesAfter51, hasLength(51), reason: '索引落盘共 51 行，不自动删除旧归档');
      expect(archivesAfter51.first.id, archived51.id);
      expect(archivesAfter51[1].id, 'a_seed_50');
      expect(archivesAfter51.last.id, 'a_seed_1');

      final session = await _buildSession(store);
      await _pumpStandaloneSettings(tester, session);

      // 拍板项 E：设置页只显「51 个」，不加超 50 提示。
      expect(_chatGroupRow(tester, '已归档的话题').valueText, '51 个');
      expect(find.textContaining('超过 50 个'), findsNothing);

      await tester.tap(find.text('已归档的话题'));
      await tester.pumpAndSettle();

      // ① 列表页顶部提示行出现且文案符合拍板项 E（含「50」与「不设上限」要点）。
      expect(find.byType(ChatArchivesPage), findsOneWidget);
      final hintFinder = find.byKey(const Key('chat-archives-count-hint'));
      expect(hintFinder, findsOneWidget);
      const expectedHint = '已归档 51 个话题（超过 50 个）。归档不设上限，全部只读留存本机；不需要的可逐个删除。';
      expect(buildArchiveCountHintText(51), expectedHint);
      final renderedHint = tester
          .widget<Text>(
            find.descendant(of: hintFinder, matching: find.byType(Text)),
          )
          .data;
      expect(renderedHint, expectedHint);
      expect(renderedHint, contains('50'));
      expect(renderedHint, contains('不设上限'));

      // ④ 提示不阻断后续删除操作：在提示行在场状态下删掉第 51 个归档。
      await tester.tap(
        find.byKey(ValueKey<String>('archive-delete-${archived51.id}')),
      );
      await tester.pumpAndSettle();
      expect(find.text(kDeleteArchiveTitle), findsOneWidget);
      await tester.tap(
        find.widgetWithText(OutlinedButton, kDeleteArchiveConfirmLabel),
      );
      await tester.pumpAndSettle();

      final feedback = tester.widget<SettingsNoteText>(
        find.byKey(const Key('chat-archives-feedback')),
      );
      expect(feedback.text, '已删除归档话题。');
      expect(feedback.danger, isFalse);
      expect(
        store.has(StorageKeys.chatArchiveKey(archived51.id)),
        isFalse,
        reason: '删除成功后第 51 个归档键已从盘上移除',
      );
      expect(await history.listArchives(), hasLength(50));
      expect(find.text('第 51 个归档话题'), findsNothing);
      expect(find.text('历史归档话题 50'), findsOneWidget);
      expect(
        find.byKey(const Key('chat-archives-count-hint')),
        findsNothing,
        reason: '删回 50 个后，超 50 提示行应随之消失',
      );

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_chatGroupRow(tester, '已归档的话题').valueText, '50 个');
    });

    test('③ 内存源连续归档 51 次全部成功，不设硬上限也不自动删除早期归档', () async {
      final memory = InMemoryChatHistorySource();
      ChatSessionSummary? first;
      ChatSessionSummary? fiftyFirst;
      for (var i = 1; i <= 51; i++) {
        await memory.append(
          ChatHistoryEntry(
            id: 'mem-$i',
            role: 'user',
            text: '内存归档话题 $i',
            createdAt: DateTime(2026, 12, 10, 9).add(Duration(seconds: i)),
          ),
        );
        final summary = await memory.archiveCurrent();
        expect(summary, isNotNull, reason: '第 $i 次归档应成功');
        if (i == 1) first = summary;
        if (i == 51) fiftyFirst = summary;
      }

      final all = await memory.listArchives();
      expect(all, hasLength(51));
      expect(all.first.id, fiftyFirst!.id);
      expect(all.last.id, first!.id);
      expect(
        (await memory.loadArchive(fiftyFirst.id)).single.text,
        '内存归档话题 51',
      );
      expect((await memory.loadArchive(first.id)).single.text, '内存归档话题 1');
    });
  });
}

/// 固定时刻（摘要往返断言用）。
class _FakeTime {
  static final DateTime t0 = DateTime(2026, 12, 9, 9);
  static final DateTime t1 = DateTime(2026, 12, 9, 9, 1);
}
