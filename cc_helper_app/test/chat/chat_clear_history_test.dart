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
import 'package:cc_helper_app/agent/execution_ledger.dart' show ExecutionScope;
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/agent/tool_executor.dart' show ToolInvocation;
import 'package:cc_helper_app/agent/tool_registry.dart' show ToolContext;
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart' show SettingsRow;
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
    }),
  );
  store.seed(
    'shelf-life-manager-v1_chat',
    jsonEncode(<String, dynamic>{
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
    }),
  );
  return store;
}

/// 读盘上的对话条目数。
int _chatEntryCount(FakeRawStore store) {
  final raw = store.disk['shelf-life-manager-v1_chat_chat'];
  if (raw == null) return 0;
  final decoded = jsonDecode(raw as String) as Map<String, dynamic>;
  return (decoded['entries']! as List<dynamic>).length;
}

/// 冷启动按 G-02 定位最新；回看历史断言前先滚回列表顶部。
Future<void> _scrollHistoryToTop(WidgetTester tester) async {
  await tester.drag(find.byType(ListView).first, const Offset(0, 600));
  await tester.pumpAndSettle();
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
      expect(
        find.text('清空对话历史'),
        findsOneWidget,
        reason: '入口 = **对话顶栏溢出菜单**（CHAT-AC-08）',
      );
    });

    testWidgets('设置页**不出现**「清空对话历史」入口（AUX-AC-14 反向断言）', (tester) async {
      // ⚠️ **批 10 · S10-6**：设置页通知组新增五行 → 整页变长，原 2600 高视口
      //   已装不下「数据」组（ListView 懒建 → 前置断言 `find.text('数据')`
      //   报 Found 0 widgets）。这里两处一起加固：
      //   ① 视口加高到能一屏渲染全部分组（与 test/settings/ 同口径 3400）；
      //   ② 反向断言改为**全树扫描**：`find.byType(SettingsRow, skipOffstage:
      //      false)` 取出所有设置行对象，直接读其 `title` / `valueText` 字段
      //      → 不受「文本节点是否在视口内可见」影响。
      //      ⚠️ 注意 `skipOffstage: false` 只能覆盖**已构建**的 widget；ListView
      //      未构建的元素它同样看不见 → ① 的高视口（一屏装下全部分组）是
      //      本条断言**覆盖面**的前提，两者缺一不可。
      tester.view.physicalSize = const Size(900, 3400);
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
      // ⚠️ **变体不敏感**（批 7 · F11）：不断言精确文案，只断言**设置页没有
      //   「清空对话历史」这个入口**（将来文案改写也不会漏检）。
      //
      // ⚠️ **批 10 · S10-6 口径校正**：旧断言用 `find.textContaining('对话历史')`
      //   在**整页任意文本**上找 → 与批 10 S04-6 的如实披露**必然冲突**：
      //   「导出 App 备份」行现在合法地写着「不含密钥与对话历史」（design-spec
      //   §3.2 明文要求），清空全部确认框也写着「不会被清掉：…与对话历史」。
      //   AUX-AC-14 禁止的是**入口**（能据此清空对话历史的那一行），不是
      //   「对话历史」这个词本身 → 断言收窄为「**没有标题/值文本含『对话历史』
      //   且可点或为危险行**的设置行」，既不漏检入口、也不误伤如实披露。
      final offending = <String>[];
      for (final row in tester.widgetList<SettingsRow>(
        find.byType(SettingsRow, skipOffstage: false),
      )) {
        final title = row.title;
        final value = row.valueText ?? '';
        final looksLikeEntry = title.contains('对话历史') || value.contains('对话历史');
        // 入口 = 可点（onTap != null）或危险行；纯说明行（onTap == null 且非
        // 危险）允许提到「不含对话历史」。
        if (looksLikeEntry && (row.onTap != null || row.danger)) {
          offending.add('$title | $value');
        }
      }
      expect(
        offending,
        isEmpty,
        reason: '设置页不得出现可点的「对话历史」入口（AUX-AC-14）：$offending',
      );
    });
  });

  group('C2 强确认（写清范围）', () {
    testWidgets('点入口 → 弹强确认；写清「只清对话记录」与不受影响项', (tester) async {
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
      expect(find.textContaining('物品、记账、待办、体重记录与模型密钥'), findsOneWidget);
      expect(find.textContaining('不可撤销'), findsOneWidget);
      expect(
        find.widgetWithText(OutlinedButton, '清空对话历史'),
        findsOneWidget,
        reason: '确认按钮写明对象',
      );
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
      await _scrollHistoryToTop(tester);
      expect(find.text('记一笔午餐 35'), findsOneWidget, reason: '历史在场');
      // ⚠️ 取**当下**的条数做基线（批 6 的「今日简报」启动时也会写一条历史）。
      final before = _chatEntryCount(store);

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('清空对话历史'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      await _scrollHistoryToTop(tester);

      expect(_chatEntryCount(store), before, reason: '**取消 = 历史保留不变**');
      expect(store.has('shelf-life-manager-v1'), isTrue, reason: '业务数据不动');
      expect(find.text('记一笔午餐 35'), findsOneWidget, reason: '可见流也不变');
    });

    testWidgets('确认 → 对话键清空 + 业务数据完全不受影响（CHAT-AC-08）', (tester) async {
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
      await _scrollHistoryToTop(tester);
      expect(find.text('记一笔午餐 35'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('清空对话历史'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, '清空对话历史'));
      await tester.pumpAndSettle();

      expect(
        store.has('shelf-life-manager-v1_chat'),
        isFalse,
        reason: '**只删对话那一个键**',
      );
      expect(
        store.has('shelf-life-manager-v1'),
        isTrue,
        reason: '**业务数据完全不受影响**',
      );
      final db = jsonDecode(
        store.disk['shelf-life-manager-v1']! as String,
      ) as Map<String, dynamic>;
      expect((db['items']! as List<dynamic>).length, 1, reason: '物品还在');
    });

    testWidgets('确认 → 内存流同步重置（空态如实 · 分页游标归零）', (tester) async {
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
      expect(
        find.text('你好，我是 CC Helper。'),
        findsOneWidget,
        reason: '**空态如实**回到引导语',
      );
      expect(
        find.text('没有更早的消息了'),
        findsOneWidget,
        reason: '**分页游标归零**（没有更早的历史）',
      );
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
      await _scrollHistoryToTop(tester);

      // ⚠️ **注入删除失败**（对话键删不掉）→ 清空没成。
      store.failRemoveKeys.add('shelf-life-manager-v1_chat');

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('清空对话历史'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, '清空对话历史'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('没清掉'),
        findsOneWidget,
        reason: '**失败如实报错**（OV-2：不假报成功）',
      );
      expect(
        store.has('shelf-life-manager-v1_chat'),
        isTrue,
        reason: '没清成 → 历史**原样保留**',
      );
      await _scrollHistoryToTop(tester);
      expect(find.text('记一笔午餐 35'), findsOneWidget, reason: '可见流也不变');
    });
  });

  group('C6 历史层 clear 能力', () {
    test('`PersistedChatHistorySource.clear()` → 只删对话那一个键', () async {
      final store = _seededStore();
      final history = PersistedChatHistorySource(rawStore: store);
      expect(await history.clear(), isTrue);
      expect(store.has('shelf-life-manager-v1_chat'), isFalse);
      expect(store.has('shelf-life-manager-v1'), isTrue, reason: '业务数据键不动');
    });

    // ── 批 10 · B05-6：清空历史必须**同步清确认单登记** ────────────────────
    // 缺陷背景：清空只 invalidate chatControllerProvider；确认登记是独立
    // Provider → 未决确认单残留 → 下一句「确认」仍会执行已不可见的不可逆操作。
    testWidgets('清空历史后，未决确认单登记同步清空（B05-6）', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          storageSessionProvider.overrideWithValue(session),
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

      // 先造一张**未决确认单**（对种子物品 i1 发起删除 → 确认门）。
      final executor = container.read(toolExecutorProvider);
      await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'i1'},
          ctx: ToolContext(
            services: container.read(toolServicesProvider),
            today: '2026-11-28',
            messageId: 'm-confirm-seed',
          ),
          scope: ExecutionScope.message('m-confirm-seed'),
        ),
      );
      expect(
        container.read(confirmationRegistryProvider).pending.length,
        1,
        reason: '前置：确认单已在册',
      );

      // 清空对话历史（强确认 → 执行）。
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('清空对话历史'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, '清空对话历史'));
      await tester.pumpAndSettle();

      expect(
        container.read(confirmationRegistryProvider).pending,
        isEmpty,
        reason: '问句卡已随流消失 → 登记同步清（OV-6 范围行不可见即不可回达）',
      );

      // 兜底断言：此刻再说「确认」也不会执行（物品仍在）。
      final notifier = container.read(chatControllerProvider.notifier);
      notifier.send('确认');
      await tester.pumpAndSettle();
      final db = jsonDecode(
        store.disk['shelf-life-manager-v1']! as String,
      ) as Map<String, dynamic>;
      expect(
        (db['items']! as List<dynamic>).length,
        1,
        reason: '残留登记已清 → 「确认」不再命中不可见确认单',
      );
    });

    test('`InMemoryChatHistorySource.clear()` → 内存表整体作废', () async {
      final history = InMemoryChatHistorySource();
      await history.append(
        ChatHistoryEntry(
          id: 'm1',
          role: 'user',
          text: '记一笔午餐 35',
          createdAt: DateTime(2026, 11, 22, 9),
        ),
      );
      expect(history.length, 1);
      expect(await history.clear(), isTrue);
      expect(history.length, 0);
      final page = await history.loadOlder();
      expect(page.entries, isEmpty);
    });
  });
}
