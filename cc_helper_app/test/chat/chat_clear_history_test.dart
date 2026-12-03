// ============================================================================
// test/chat/chat_clear_history_test.dart —— 批 7 · D **清空对话历史**
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-24-batch7/DISPATCH-data.md §二.D
//       + requirements/agent-chat.md §7 CHAT-AC-08（清空对话 · 业务数据不受影响）
//         / CHAT-AC-09（取消 = 历史保留不变）
//       + requirements/aux-ui.md §7 AUX-AC-14（原反向断言「设置页不出现入口」）
//       + 胶囊输入栏方案 M7（对话页去顶栏）/ M8（入口迁到设置页「数据」组）
//
// 【口径更新（M8 · ⚠️ 主控默认，待用户裁决）】
//   对话页不再有顶栏 → 「清空对话历史」入口迁到**设置页「数据」组**
//   （C1 的反向断言随之反转为存在性断言）。强确认（AD-007 确认门）、只删
//   对话那一个键、取消什么都不做、失败如实报错、待确认登记同步清——
//   **行为断言原样保留**，只换入口。
//
// 【覆盖】
//   C1 入口在**设置页「数据」组**（危险行 · 可点；对话页没有溢出菜单）；
//   C2 **强确认**文案写清范围（只清对话记录 · 不影响物品/账目/待办/体重/笔记/习惯与密钥）；
//   C3 确认 → 清 `StorageKeys.chat` 独立键 + **业务数据完全不受影响**；
//   C4 **取消 → 历史保留不变**（CHAT-AC-09）；
//   C5 内存流同步重置（回到对话页：可见条目归零 · 空态引导 · 分页游标归零）；
//   C5b 清空失败 → 设置页就地如实报错（不假报成功）· 历史原样保留；
//   C6 历史层 clear 能力 + 未决确认单登记同步清空（B05-6）；
//   C7 清空对话不丢没发出去的草稿。
// ============================================================================

import 'dart:async';
import 'dart:convert';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart' show ExecutionScope;
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/agent/tool_executor.dart' show ToolInvocation;
import 'package:cc_helper_app/agent/tool_registry.dart' show ToolContext;
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_page.dart';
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

/// 设置页整页较高（八个分组）：用与 test/settings/ 同口径的高视口（900×3400，
/// DPR = 1）让「数据」组一屏内建成、可点。
void _useTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 3400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// 从对话页进入设置页。
///
/// ⚠️ M7 起对话页无顶栏 → 走**对话命令「打开设置」**（纯本地识别，不进消息流），
///    也就是用户现在唯一的常规入口。
Future<void> _openSettings(WidgetTester tester) async {
  _useTallViewport(tester);
  await tester.pump();
  await tester.enterText(find.byKey(const Key('chat-input')), '打开设置');
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('chat-send-button')));
  await tester.pumpAndSettle();
  expect(find.byType(SettingsPage), findsOneWidget, reason: '前提：已进入设置页');
}

/// 从对话页进设置页 → 点「清空对话历史」行 → 弹出强确认。
Future<void> _openClearChatConfirm(WidgetTester tester) async {
  await _openSettings(tester);
  await tester.tap(find.text('清空对话历史'));
  await tester.pumpAndSettle();
}

/// 从设置页回到对话页。
Future<void> _backToChat(WidgetTester tester) async {
  await tester.pageBack();
  await tester.pumpAndSettle();
  expect(find.byType(ChatPage), findsOneWidget, reason: '已回到对话页');
  expect(find.byType(SettingsPage), findsNothing);
}

void main() {
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('C1 入口位置（设置页「数据」组 · 对话页无溢出菜单）', () {
    testWidgets('对话页不再有溢出菜单；设置页「数据」组里有「清空对话历史」行', (tester) async {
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

      // M7 起对话页无顶栏 → 原入口（溢出菜单）不在了。
      expect(find.byIcon(Icons.more_vert), findsNothing);
      expect(find.text('清空对话历史'), findsNothing);

      await _openSettings(tester);
      final titles = <String>[
        for (final row in tester.widgetList<SettingsRow>(
          find.byType(SettingsRow, skipOffstage: false),
        ))
          row.title,
      ];
      expect(
        titles,
        contains('清空对话历史'),
        reason: '入口 = **设置页「数据」组**（CHAT-AC-08）',
      );
      expect(
        titles.indexOf('清空对话历史'),
        titles.indexOf('清空习惯') + 1,
        reason: '位置：模块级清空六行之后',
      );
      expect(
        titles.indexOf('清空全部数据'),
        titles.indexOf('清空对话历史') + 1,
        reason: '位置：「清空全部数据」之前',
      );
      final row = tester.widget<SettingsRow>(
        find.widgetWithText(SettingsRow, '清空对话历史'),
      );
      expect(row.danger, isTrue, reason: '危险行');
      expect(row.onTap, isNotNull, reason: '可点');
    });

    testWidgets('设置页里可点的「对话历史」入口恰好一处 = 「清空对话历史」（全树扫描）', (tester) async {
      // ⚠️ **批 10 · S10-6**：设置页通知组新增五行 → 整页变长，原 2600 高视口
      //   已装不下「数据」组（ListView 懒建 → 前置断言 `find.text('数据')`
      //   报 Found 0 widgets）。这里两处一起加固：
      //   ① 视口加高到能一屏渲染全部分组（与 test/settings/ 同口径 3400）；
      //   ② 断言走**全树扫描**：`find.byType(SettingsRow, skipOffstage:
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
      // ⚠️ **M8 口径反转**（原为 AUX-AC-14 反向断言「设置页不出现入口」）：
      //   入口迁到设置页「数据」组（**主控默认，待用户裁决**）→ 改为**存在性
      //   断言**：全树扫描出「标题 / 值文本含『对话历史』且可点或为危险行」的
      //   设置行**恰好一处**，且就是「清空对话历史」。
      //   ⚠️ 仍不误伤如实披露：「导出 App 备份」行写着「不含密钥与对话历史」，
      //   但它是不可点的说明行 → 不计入。
      final entryTitles = <String>[];
      for (final row in tester.widgetList<SettingsRow>(
        find.byType(SettingsRow, skipOffstage: false),
      )) {
        final title = row.title;
        final value = row.valueText ?? '';
        final looksLikeEntry = title.contains('对话历史') || value.contains('对话历史');
        // 入口 = 可点（onTap != null）或危险行；纯说明行（onTap == null 且非
        // 危险）允许提到「不含对话历史」。
        if (looksLikeEntry && (row.onTap != null || row.danger)) {
          entryTitles.add(title);
        }
      }
      expect(entryTitles, <String>[
        '清空对话历史',
      ], reason: '设置页的「对话历史」入口恰好一处（M8：从对话顶栏迁来）');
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

      await _openClearChatConfirm(tester);

      expect(find.text('要清空对话历史吗？'), findsOneWidget);
      expect(find.textContaining('这段对话的全部消息记录'), findsOneWidget);
      expect(
        find.textContaining('物品、记账、待办、体重记录、笔记、习惯与模型密钥'),
        findsOneWidget,
        reason: '不受影响项写全（含批 9 新增的笔记 / 习惯）',
      );
      // ⚠️ 入口迁到设置页后，对话框背后的「数据」组说明也写着「清空都不可撤销」
      //   → 改用强确认范围行的**精确文案**（断言对象不变：强确认写明不可撤销）。
      expect(find.text('此操作不可撤销。'), findsOneWidget);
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

      await _openClearChatConfirm(tester);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      expect(_chatEntryCount(store), before, reason: '**取消 = 历史保留不变**');
      expect(store.has('shelf-life-manager-v1'), isTrue, reason: '业务数据不动');
      // 取消 = 什么都不做：强确认已关，设置页不出任何成功 / 失败反馈。
      expect(find.text('要清空对话历史吗？'), findsNothing, reason: '强确认已关');
      expect(find.text('对话历史已清空。'), findsNothing);
      expect(find.textContaining('没清掉'), findsNothing);
      // 回到对话页：可见流也不变。
      await _backToChat(tester);
      await _scrollHistoryToTop(tester);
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

      await _openClearChatConfirm(tester);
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

    testWidgets('确认 → 内存流同步重置（回到对话页：空态引导 · 分页游标归零）', (tester) async {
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

      await _openClearChatConfirm(tester);
      await tester.tap(find.widgetWithText(OutlinedButton, '清空对话历史'));
      await tester.pumpAndSettle();

      expect(
        find.text('对话历史已清空。'),
        findsOneWidget,
        reason: 'M8：清空发生在设置页 → 就地反馈如实说明已清空',
      );
      // M8：入口迁到设置页 → 回到对话页再看内存流。
      await _backToChat(tester);

      expect(find.text('记一笔午餐 35'), findsNothing, reason: '可见流已清');
      expect(
        find.text('你好，我是 CC Helper。'),
        findsOneWidget,
        reason: '**空态如实**回到引导语',
      );
      expect(
        find.text('直接对我说「打开设置」或「打开数据中心」，我来帮你打开。'),
        findsOneWidget,
        reason: '空态引导带页面入口提示行（M7：入口藏进对话后仍可发现）',
      );
      expect(
        find.text('没有更早的消息了'),
        findsOneWidget,
        reason: '**分页游标归零**（没有更早的历史）',
      );
    });
  });

  group('C5b 清空失败 → 如实报错（设置页就地反馈 · 不假报成功）', () {
    testWidgets('对话键删不掉 → 行下就地失败提示 + 历史原样保留', (tester) async {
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

      await _openClearChatConfirm(tester);
      await tester.tap(find.widgetWithText(OutlinedButton, '清空对话历史'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('没清掉'),
        findsOneWidget,
        reason: '**失败如实报错**（OV-2：不假报成功）',
      );
      expect(
        find.text('对话历史没清掉（保存失败）；历史原样保留。'),
        findsOneWidget,
        reason: '失败文案逐字',
      );
      expect(find.text('对话历史已清空。'), findsNothing, reason: '不假报成功');
      // 就地反馈贴在触发的那一行下方（D-B3-05 锚点 `data.clearChatHistory`）。
      expect(
        tester.getTopLeft(find.text('对话历史没清掉（保存失败）；历史原样保留。')).dy,
        greaterThanOrEqualTo(
          tester.getBottomLeft(find.widgetWithText(SettingsRow, '清空对话历史')).dy,
        ),
        reason: '失败提示在「清空对话历史」行之下',
      );
      expect(
        store.has('shelf-life-manager-v1_chat'),
        isTrue,
        reason: '没清成 → 历史**原样保留**',
      );
      // 回到对话页：可见流也不变。
      await _backToChat(tester);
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
      await _openClearChatConfirm(tester);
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

  group('C7 清空对话不丢没发出去的草稿', () {
    testWidgets('输入框里有草稿时清空历史 → 回到对话页草稿还在', (tester) async {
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
      await tester.enterText(find.byKey(const Key('chat-input')), '还没发的草稿');
      await tester.pumpAndSettle();

      // ⚠️ 对话命令要占用输入框（有草稿时用不了）→ 这里直接按路由进设置页。
      _useTallViewport(tester);
      await tester.pump();
      unawaited(
        Navigator.of(tester.element(find.byType(ChatPage)))
            .pushNamed('/settings'),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPage), findsOneWidget, reason: '前提：已进入设置页');
      await tester.tap(find.text('清空对话历史'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, '清空对话历史'));
      await tester.pumpAndSettle();
      expect(
        store.has('shelf-life-manager-v1_chat'),
        isFalse,
        reason: '前提：历史已清',
      );

      await _backToChat(tester);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('chat-input')))
            .controller!
            .text,
        '还没发的草稿',
        reason: '清对话 ≠ 丢草稿（先记住再还原）',
      );
    });
  });
}
