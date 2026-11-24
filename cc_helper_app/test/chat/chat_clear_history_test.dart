// ============================================================================
// test/chat/chat_clear_history_test.dart —— 批 7 · D **清空对话历史**
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-24-batch7/DISPATCH-data.md §二.D
//       + requirements/agent-chat.md §7 CHAT-AC-08（清空对话 · 业务数据不受影响）
//         / CHAT-AC-09（取消 = 历史保留不变）
//       + requirements/aux-ui.md §7 AUX-AC-14（**设置页不出现**「清空对话历史」入口）
//
// 【覆盖】
//   C1 入口在**对话顶栏溢出菜单**（设置页**没有**这个入口 —— 反向断言）；
//   C2 **强确认**文案写清范围（只清对话记录 · 不影响物品/账目/待办/体重与密钥）；
//   C3 确认 → 清 `StorageKeys.chat` 独立键 + **业务数据完全不受影响**；
//   C4 **取消 → 历史保留不变**（CHAT-AC-09）；
//   C5 内存流同步重置（可见条目归零 · 空态如实 · 分页游标归零）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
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

/// 一份**有业务数据 + 有对话历史**的盘面。
FakeRawStore _seededStore() {
  final store = FakeRawStore();
  store.seed('shelf-life-manager-v1', jsonEncode(<String, dynamic>{
    'schemaVersion': 5,
    'threshold': 7,
    'notify': true,
    'dnd': false,
    'analytics': true,
    'continuousMode': true,
    'categories': <dynamic>[],
    'items': <dynamic>[
      <String, dynamic>{
        'id': 'i1',
        'name': '牛奶',
        'categoryId': 'c1',
        'createdAt': 0,
        'expiresAt': 0,
        'status': 'fresh',
      },
    ],
    'weights': <dynamic>[],
    'ledgerEntries': <dynamic>[],
    'weightSettings': <String, dynamic>{'unit': 'kg'},
    'deviceId': 'd-test0001',
    'lastCategory': null,
    'lastShelfByCat': <String, dynamic>{},
  }));
  store.seed('shelf-life-manager-v1_chat', jsonEncode(<String, dynamic>{
    'version': 1,
    'entries': <dynamic>[
      <String, dynamic>{
        'id': 'm1',
        'role': 'user',
        'text': '记一笔午餐 35',
        'createdAt': 1700000000000,
      },
      <String, dynamic>{
        'id': 'm2',
        'role': 'agent',
        'text': '记好了。',
        'createdAt': 1700000001000,
      },
    ],
    'updatedAt': 1700000001000,
  }));
  return store;
}

/// 读盘上的对话条目数。
int _chatEntryCount(FakeRawStore store) {
  final raw = store.disk['shelf-life-manager-v1_chat'];
  if (raw == null) return 0;
  final decoded = jsonDecode(raw as String) as Map<String, dynamic>;
  return (decoded['entries']! as List<dynamic>).length;
}

void main() {
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('C1 入口位置（对话顶栏溢出菜单 · 设置页没有）', () {
    testWidgets('对话页顶栏溢出菜单里有「清空对话历史」', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
            storageSessionProvider.overrideWithValue(session),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      expect(find.text('清空对话历史'), findsOneWidget,
          reason: '入口 = **对话顶栏溢出菜单**（CHAT-AC-08）');
    });

    testWidgets('设置页**不出现**「清空对话历史」入口（AUX-AC-14 反向断言）',
        (tester) async {
      tester.view.physicalSize = const Size(900, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final store = _seededStore();
      final session = await _buildSession(store);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(session)],
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(find.text('数据'), findsOneWidget, reason: '数据组在');
      // ⚠️ **变体不敏感**（批 7 · F11）：不断言精确文案，只断言**设置页没有任何
      //   「对话历史」相关入口**（将来文案改写也不会漏检）。
      expect(find.textContaining('对话历史'), findsNothing,
          reason: '**设置页不得出现**该入口（AD-012 ③/④ · 变体不敏感）');
    });
  });

  group('C2 强确认（写清范围）', () {
    testWidgets('点入口 → 弹强确认；写清「只清对话记录」与不受影响项',
        (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
            storageSessionProvider.overrideWithValue(session),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('清空对话历史'));
      await tester.pumpAndSettle();

      expect(find.text('要清空对话历史吗？'), findsOneWidget);
      expect(find.textContaining('这段对话的全部消息记录'), findsOneWidget);
      expect(find.textContaining('物品、账目、待办、体重记录与模型密钥'), findsOneWidget);
      expect(find.textContaining('不可撤销'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, '清空对话历史'), findsOneWidget,
          reason: '确认按钮写明对象');
      expect(find.text('取消'), findsOneWidget);
    });
  });

  group('C3/C4 确认清空 / 取消保留', () {
    testWidgets('取消 → 历史保留不变（CHAT-AC-09）', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
            storageSessionProvider.overrideWithValue(session),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('记一笔午餐 35'), findsOneWidget, reason: '历史在场');
      // ⚠️ 取**当下**的条数做基线（批 6 的「今日简报」启动时也会写一条历史）。
      final before = _chatEntryCount(store);

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('清空对话历史'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      expect(_chatEntryCount(store), before, reason: '**取消 = 历史保留不变**');
      expect(store.has('shelf-life-manager-v1'), isTrue, reason: '业务数据不动');
      expect(find.text('记一笔午餐 35'), findsOneWidget,
          reason: '可见流也不变');
    });

    testWidgets('确认 → 对话键清空 + 业务数据完全不受影响（CHAT-AC-08）',
        (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
            storageSessionProvider.overrideWithValue(session),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('记一笔午餐 35'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('清空对话历史'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, '清空对话历史'));
      await tester.pumpAndSettle();

      expect(store.has('shelf-life-manager-v1_chat'), isFalse,
          reason: '**只删对话那一个键**');
      expect(store.has('shelf-life-manager-v1'), isTrue,
          reason: '**业务数据完全不受影响**');
      final db = jsonDecode(store.disk['shelf-life-manager-v1']! as String)
          as Map<String, dynamic>;
      expect((db['items']! as List<dynamic>).length, 1, reason: '物品还在');
    });

    testWidgets('确认 → 内存流同步重置（空态如实 · 分页游标归零）',
        (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
            storageSessionProvider.overrideWithValue(session),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('清空对话历史'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, '清空对话历史'));
      await tester.pumpAndSettle();

      expect(find.text('记一笔午餐 35'), findsNothing, reason: '可见流已清');
      expect(find.text('你好，我是 CC Helper。'), findsOneWidget,
          reason: '**空态如实**回到引导语');
      expect(find.text('没有更早的消息了'), findsOneWidget,
          reason: '**分页游标归零**（没有更早的历史）');
    });
  });

  group('C5b 清空失败 → 如实报错（SnackBar · 不假报成功）', () {
    testWidgets('对话键删不掉 → 弹失败提示 + 历史原样保留', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
            storageSessionProvider.overrideWithValue(session),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      // ⚠️ **注入删除失败**（对话键删不掉）→ 清空没成。
      store.failRemoveKeys.add('shelf-life-manager-v1_chat');

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('清空对话历史'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, '清空对话历史'));
      await tester.pumpAndSettle();

      expect(find.textContaining('没清掉'), findsOneWidget,
          reason: '**失败如实报错**（OV-2：不假报成功）');
      expect(store.has('shelf-life-manager-v1_chat'), isTrue,
          reason: '没清成 → 历史**原样保留**');
      expect(find.text('记一笔午餐 35'), findsOneWidget,
          reason: '可见流也不变');
    });
  });

  group('C6 历史层 clear 能力', () {
    test('`PersistedChatHistorySource.clear()` → 只删对话那一个键', () async {
      final store = _seededStore();
      final history = PersistedChatHistorySource(rawStore: store);
      expect(await history.clear(), isTrue);
      expect(store.has('shelf-life-manager-v1_chat'), isFalse);
      expect(store.has('shelf-life-manager-v1'), isTrue,
          reason: '业务数据键不动');
    });

    test('`InMemoryChatHistorySource.clear()` → 内存表整体作废', () async {
      final history = InMemoryChatHistorySource();
      await history.append(ChatHistoryEntry(
        id: 'm1',
        role: 'user',
        text: '记一笔午餐 35',
        createdAt: DateTime(2026, 11, 22, 9),
      ));
      expect(history.length, 1);
      expect(await history.clear(), isTrue);
      expect(history.length, 0);
      final page = await history.loadOlder();
      expect(page.entries, isEmpty);
    });
  });
}
