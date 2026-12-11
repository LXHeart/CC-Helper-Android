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
// W1 设置页「对话」组四行在场；历史统计行如实显示条数与 token 粗估；
// 「最近一次发送」未发送时显示「尚未发送」；
// W2 新开话题：强确认 → 归档 → 活动键清空、归档键与索引落盘、反馈如实、
// 回到对话页是空态、归档行计数 1；
// W3 取消 → 什么都不改；
// W4 空会话开新话题 → 如实反馈「没有可归档的内容」；
// W5 已归档列表 → 点一行进只读查看页（条目原样、只读横幅、无输入区）；
// W6 超限轮次：14 条历史 + 1 条新消息 → 报告带了 12 条、掉了 3 条以上，
// 设置页「带了 12 条历史」在场、对话页截断提示行在场；
// W7 在途轮次开新话题 → 被挡下（busy 反馈）、历史原样保留。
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
import 'package:cc_helper_app/settings/settings_widgets.dart' show SettingsRow;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';
import '../support/mocks.dart';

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

/// 设置页整页较高：用与 test/settings/ 同口径的高视口（900×4600，DPR = 1），
// 让「数据」组与新增的「对话」组一屏内建成、可点（P1-5 加「跨域联动」后
// 整页约 4200 高，3400 盖不住末组 → ListView 懒构建会把「对话」组留在屏外）。
void _useTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 4600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// 从对话页进入设置页（对话命令「打开设置」，纯本地识别，不进消息流）。
Future<void> _openSettings(WidgetTester tester) async {
  _useTallViewport(tester);
  await tester.pump();
  await tester.enterText(find.byKey(const Key('chat-input')), '打开设置');
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('chat-send-button')));
  await tester.pumpAndSettle();
  expect(find.byType(SettingsPage), findsOneWidget, reason: '前提：已进入设置页');
}

/// 从设置页回到对话页。
Future<void> _backToChat(WidgetTester tester) async {
  await tester.pageBack();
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

  group('W1 设置页「对话」组', () {
    testWidgets('四行在场；统计行如实显示条数与 token；未发送显示「尚未发送」', (tester) async {
      final store = _storeWithChatEntries(2);
      final session = await _buildSession(store);
      final cacheRoot = await _createCacheRoot(tester);
      await _pumpApp(tester, store, session, cacheRoot);
      await _openSettings(tester);

      expect(find.text('对话'), findsOneWidget, reason: '新增的「对话」组');
      final titles = <String>[
        for (final row in tester.widgetList<SettingsRow>(
          find.byType(SettingsRow, skipOffstage: false),
        ))
          row.title,
      ];
      for (final title in <String>['新开话题', '已归档的话题', '对话历史', '最近一次发送']) {
        expect(titles, contains(title), reason: '对话组行：$title');
      }
      // 简报可能追加一条历史 → 条数不断言精确值，只断言形态如实。
      expect(find.textContaining('条 · 约'), findsOneWidget);
      expect(find.textContaining('token'), findsWidgets);
      expect(find.text('尚未发送'), findsOneWidget, reason: '还没发过消息');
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
      expect(find.text('我是 CC'), findsOneWidget, reason: '空态如实回到引导语');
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
        find.text('归档话题只读留存本机，暂不包含在备份中。'),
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
    testWidgets('超限轮次：报告带了 12 条、设置页与对话页提示都在场', (tester) async {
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
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();

      final report = container.read(chatControllerProvider).contextReport;
      expect(report, isNotNull, reason: '请求组装成功 → 报告已记');
      expect(report!.included, kContextWindowMaxEntries, reason: '只带最近 12 条');
      expect(report.truncated, isTrue, reason: '14 条历史 + 当轮消息 > 12 条');
      expect(report.dropped, greaterThanOrEqualTo(3));

      // 对话页截断提示行在场。
      expect(
        find.byKey(const Key('chat-context-truncated-hint')),
        findsOneWidget,
      );
      expect(find.textContaining('最早的'), findsOneWidget);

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
      await tester.tap(find.byKey(const Key('chat-send-button')));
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

      await tester.tap(find.text('新开话题'));
      await tester.pumpAndSettle();

      expect(find.text('要开启新话题吗？'), findsNothing, reason: '在途先挡下，不弹确认框');
      expect(find.text('有消息正在处理，等它完成再开新话题。'), findsOneWidget);
      expect(store.has('shelf-life-manager-v1_chat'), isTrue, reason: '历史原样保留');
      expect(_archiveKeys(store), isEmpty);
    });
  });
}

/// 固定时刻（摘要往返断言用）。
class _FakeTime {
  static final DateTime t0 = DateTime(2026, 12, 9, 9);
  static final DateTime t1 = DateTime(2026, 12, 9, 9, 1);
}
