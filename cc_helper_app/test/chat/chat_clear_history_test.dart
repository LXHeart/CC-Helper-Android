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
//   C5c 附件缓存清理失败 → 就地区分反馈（不假报「全部清空」）；
//   C6 历史层 clear 能力 + 未决确认单登记同步清空（B05-6）；
//   C7 清空对话不丢没发出去的草稿（含清空在途期间继续输入的那一段）；
//   C8 确认后立刻返回离开设置页 → 不抛 StateError · 对话内存流仍被重置。
//
// 【真实 IO 纪律】
//   清附件缓存走 dart:io（`Directory.exists` / `delete`）——`testWidgets` 的
//   FakeAsync 下真实 IO **不返回**：点确认后会走到附件清理的用例，必须经
//   `_settleClearChatRealIo`（`runAsync` 让出真实事件循环 → `pump()` 刷续体，
//   交替）落定，否则 `clearChatHistory` 的续体（内存流重置 / 草稿还原）在
//   用例里根本不执行。
//   缓存根一律用 `_createCacheRoot` 的 **createTemp 隔离目录**（绝不把
//   `Directory.systemTemp` 本身当缓存根：清附件缓存会递归删 `<根>/attachments`）。
// ============================================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart' show ExecutionScope;
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/agent/tool_executor.dart' show ToolInvocation;
import 'package:cc_helper_app/agent/tool_registry.dart' show ToolContext;
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/attachment_cache.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/widgets/message_bubble.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart' show SettingsRow;
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';
import '../support/mocks.dart';

/// Look for actual chat history, excluding the same text in first-use examples.
Finder _userMessage(String text) => find.byWidgetPredicate(
  (widget) =>
      widget is MessageBubble &&
      widget.entry.role == ChatRole.user &&
      widget.entry.text == text,
);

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
  final raw = store.disk[StorageKeys.chat];
  if (raw == null) return 0;
  final decoded = jsonDecode(raw as String) as Map<String, dynamic>;
  return (decoded['entries']! as List<dynamic>).length;
}

/// 冷启动按 G-02 定位最新；回看历史断言前先滚回列表顶部。
Future<void> _scrollHistoryToTop(WidgetTester tester) async {
  await tester.drag(find.byType(ListView).first, const Offset(0, 600));
  await tester.pumpAndSettle();
}

/// 高视口让「数据」组建成。组内行数会变化，点击前另把目标行滚到可见位置。
void _useTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 4400);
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
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await tester.pumpAndSettle();
  expect(find.byType(SettingsPage), findsOneWidget, reason: '前提：已进入设置页');
  await tester.tap(find.text('数据与备份'));
  await tester.pumpAndSettle();
}

/// 从对话页进设置页 → 点「清空对话历史」行 → 弹出强确认。
Future<void> _openClearChatConfirm(WidgetTester tester) async {
  await _openSettings(tester);
  await _tapClearChat(tester);
}

Future<void> _tapClearChat(WidgetTester tester) async {
  final row = find.text('清空对话历史');
  final scroll = find
      .descendant(
        of: find.byType(SettingsPage),
        matching: find.byType(Scrollable),
      )
      .first;
  await tester.scrollUntilVisible(row, 300, scrollable: scroll);
  await tester.pumpAndSettle();
  await tester.tap(row.hitTestable());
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

/// 点「清空对话历史」确认后，让**清附件缓存的真实 IO 走完**再落定。
///
/// ⚠️ `clearChatHistory → clearAttachmentArtifacts` 里有 dart:io 真实 IO
///    （`Directory.exists`）。`testWidgets` 的 FakeAsync 下它的续体刷不出来
///    → 成功提示「对话历史与附件缓存已清空。」从不出现。每轮：`runAsync`
///    让出真实事件循环（IO 响应送达）→ `pump()` 刷出续体（可能发起下一次
///    真实 IO）；最后 `pumpAndSettle()` 收掉确认框动画。
Future<void> _settleClearChatRealIo(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

/// 建一个**隔离的**缓存根目录（供用例注入 `attachmentCacheDirectoryProvider`）。
///
/// ⚠️ **绝不把 `Directory.systemTemp` 本身当缓存根**：清附件缓存会递归删
///    `<缓存根>/attachments`（`clearAttachmentArtifacts`）→ 那会删到本机共享的
///    `$TMPDIR/attachments`。一律 `createTemp` 隔离目录，用完整目录回收。
/// ⚠️ FakeAsync 下 `createTemp` 是真实 IO、不返回 → 必须走 `runAsync`。
Future<Directory> _createCacheRoot(WidgetTester tester) async {
  late Directory cacheRoot;
  await tester.runAsync(() async {
    cacheRoot = await Directory.systemTemp.createTemp('cch_clear_history_');
  });
  addTearDown(() => cacheRoot.delete(recursive: true));
  return cacheRoot;
}

/// 在缓存根下预置一个**真实的**附件缓存文件（`<根>/attachments/<name>`）。
///
/// ⚠️ 空目录下「`attachments` 本就不存在」也算清理成功 → 不预置文件的话，
///    「附件缓存已清空」的断言就是空过（删掉实现里的清理分支也不会红）。
/// ⚠️ 建目录 / 写文件 / 回读都是真实 IO → 必须走 `runAsync`。
Future<File> _seedAttachmentCache(
  WidgetTester tester,
  Directory cacheRoot,
  String name,
) async {
  late File file;
  var seeded = false;
  await tester.runAsync(() async {
    final attachments = Directory(
      '${cacheRoot.path}${Platform.pathSeparator}attachments',
    );
    await attachments.create(recursive: true);
    file = File('${attachments.path}${Platform.pathSeparator}$name');
    await file.writeAsString('attachment-cache');
    seeded = await file.exists();
  });
  expect(seeded, isTrue, reason: '前提：点确认前缓存文件已在盘上');
  return file;
}

/// 真实 IO 的 `exists()`（走 `runAsync`；FakeAsync 下直接 `await` 不返回）。
Future<bool> _cacheFileExists(WidgetTester tester, File file) async {
  var exists = false;
  await tester.runAsync(() async {
    exists = await file.exists();
  });
  return exists;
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
      final cacheRoot = await _createCacheRoot(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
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
        titles.indexOf('清空预算与订阅'),
        titles.indexOf('清空睡眠记录') + 1,
        reason: '位置：清空预算与订阅行在模块级清空九行的末尾（清空睡眠记录之后；P1-3 新增）',
      );
      expect(
        titles.indexOf('清空对话历史'),
        titles.indexOf('清空预算与订阅') + 1,
        reason: '位置：模块级清空九行之后',
      );
      expect(titles.skip(titles.indexOf('清空对话历史')).take(5), [
        '清空对话历史',
        '清空个人记忆与偏好',
        '密钥与缓存',
        '清理本机缓存',
        '清空全部数据',
      ], reason: '清除操作按范围排列，清空全部数据放在最后');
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
      //   ① 视口加高到能一屏渲染全部分组（与 test/settings/ 同口径；PA-0A 批
      //      个性化组新增一行后 3400 已盖不住「数据」组末行 → 提到 3600）；
      //   ② 断言走**全树扫描**：`find.byType(SettingsRow, skipOffstage:
      //      false)` 取出所有设置行对象，直接读其 `title` / `valueText` 字段
      //      → 不受「文本节点是否在视口内可见」影响。
      //      ⚠️ 注意 `skipOffstage: false` 只能覆盖**已构建**的 widget；ListView
      //      未构建的元素它同样看不见 → ① 的高视口（一屏装下全部分组）是
      //      本条断言**覆盖面**的前提，两者缺一不可。
      tester.view.physicalSize = const Size(900, 3600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final store = _seededStore();
      final session = await _buildSession(store);
      final cacheRoot = await _createCacheRoot(tester);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(session),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
            attachmentCacheDirectoryProvider.overrideWithValue(
              () async => cacheRoot,
            ),
          ],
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
      //   ⚠️ 仍不误伤如实披露：「导出数据」行的描述写着对话历史在备份中
      //   （P0-5），但标题与值文本都不含「对话历史」→ 不计入。
      final entryTitles = <String>[];
      for (final row in tester.widgetList<SettingsRow>(
        find.byType(SettingsRow, skipOffstage: false),
      )) {
        final title = row.title;
        final value = row.valueText ?? '';
        final looksLikeEntry = title.contains('对话历史') || value.contains('对话历史');
        // 入口 = 可点（onTap != null）或危险行；标题 / 值文本不含「对话历史」
        // 的行（如「导出数据」，描述里提到对话历史在备份中）不计入。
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
      final cacheRoot = await _createCacheRoot(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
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

      await _openClearChatConfirm(tester);

      expect(find.text('要清空对话历史吗？'), findsOneWidget);
      expect(find.textContaining('当前对话、全部归档话题、语音录音和附件缓存文件'), findsOneWidget);
      expect(
        find.textContaining('物品、记账、待办、体重记录、笔记、习惯、睡眠与模型密钥'),
        findsOneWidget,
        reason: '不受影响项写全（含批 9 新增的笔记 / 习惯与 P1-4 新增的睡眠）',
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
      final cacheRoot = await _createCacheRoot(tester);
      final cacheFile = await _seedAttachmentCache(
        tester,
        cacheRoot,
        'cancel.jpg',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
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
      await _scrollHistoryToTop(tester);
      expect(_userMessage('记一笔午餐 35'), findsOneWidget, reason: '历史在场');
      // ⚠️ 取**当下**的条数做基线（批 6 的「今日简报」启动时也会写一条历史）。
      final before = _chatEntryCount(store);
      expect(before, greaterThanOrEqualTo(2), reason: '取消前应读到预置的两条历史');

      await _openClearChatConfirm(tester);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      expect(_chatEntryCount(store), before, reason: '**取消 = 历史保留不变**');
      expect(store.has('shelf-life-manager-v1'), isTrue, reason: '业务数据不动');
      expect(
        await _cacheFileExists(tester, cacheFile),
        isTrue,
        reason: '取消 = 什么都不做：附件缓存文件也不动',
      );
      // 取消 = 什么都不做：强确认已关，设置页不出任何成功 / 失败反馈。
      expect(find.text('要清空对话历史吗？'), findsNothing, reason: '强确认已关');
      expect(find.text('对话历史与附件缓存已清空。'), findsNothing);
      expect(find.text('对话历史已清空，但附件或语音缓存未能全部删除。'), findsNothing);
      expect(find.textContaining('没清掉'), findsNothing);
      // 回到对话页：可见流也不变。
      await _backToChat(tester);
      await _scrollHistoryToTop(tester);
      expect(_userMessage('记一笔午餐 35'), findsOneWidget, reason: '可见流也不变');
    });

    testWidgets('确认 → 对话键清空 + 业务数据完全不受影响（CHAT-AC-08）', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      final cacheRoot = await _createCacheRoot(tester);
      // ⚠️ 预置**真实**缓存文件：空目录下「`attachments` 本就不存在」也算成功 →
      //    不预置的话，删掉实现里的附件缓存清理分支全文件也不会红。
      final cacheFile = await _seedAttachmentCache(
        tester,
        cacheRoot,
        'history.jpg',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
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
      await _scrollHistoryToTop(tester);
      expect(_userMessage('记一笔午餐 35'), findsOneWidget);

      await _openClearChatConfirm(tester);
      await tester.tap(find.widgetWithText(OutlinedButton, '清空对话历史'));
      await _settleClearChatRealIo(tester);

      expect(
        store.has('shelf-life-manager-v1_chat'),
        isFalse,
        reason: '**只删对话那一个键**',
      );
      expect(
        await _cacheFileExists(tester, cacheFile),
        isFalse,
        reason: '**附件缓存文件一并删除**（预置文件确实被清，不是空目录空过）',
      );
      expect(
        find.text('对话历史与附件缓存已清空。'),
        findsOneWidget,
        reason: '成功提示同时明确附件缓存清理完成',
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
      final cacheRoot = await _createCacheRoot(tester);
      // ⚠️ 预置**真实**缓存文件（同 C3：空目录下「目录本就不存在」也算成功）。
      final cacheFile = await _seedAttachmentCache(
        tester,
        cacheRoot,
        'stream.jpg',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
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

      await _openClearChatConfirm(tester);
      await tester.tap(find.widgetWithText(OutlinedButton, '清空对话历史'));
      await _settleClearChatRealIo(tester);

      expect(
        await _cacheFileExists(tester, cacheFile),
        isFalse,
        reason: '附件缓存文件一并删除（预置文件确实被清，不是空目录空过）',
      );
      expect(
        find.text('对话历史与附件缓存已清空。'),
        findsOneWidget,
        reason: 'M8：清空发生在设置页 → 就地反馈如实说明已清空',
      );
      // M8：入口迁到设置页 → 回到对话页再看内存流。
      await _backToChat(tester);

      expect(_userMessage('记一笔午餐 35'), findsNothing, reason: '可见流已清');
      expect(
        find.byKey(const Key('connect-ai-card')),
        findsOneWidget,
        reason: '**空态如实**回到未连接引导',
      );
      expect(find.text('连接 AI'), findsWidgets);
      expect(find.byKey(const Key('island-capsule')), findsOneWidget);
      expect(find.text('没有更早的消息了'), findsNothing, reason: '清空后的引导不显示历史结束提示');
      final state = ProviderScope.containerOf(
        tester.element(find.byType(ChatPage)),
      ).read(chatControllerProvider);
      expect(state.hasMoreHistory, isFalse, reason: '分页游标真实归零');
    });
  });

  group('C5b 清空失败 → 如实报错（设置页就地反馈 · 不假报成功）', () {
    testWidgets('对话键删不掉 → 行下就地失败提示 + 历史原样保留', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      final cacheRoot = await _createCacheRoot(tester);
      final cacheFile = await _seedAttachmentCache(
        tester,
        cacheRoot,
        'keep.jpg',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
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
      expect(find.text('对话历史与附件缓存已清空。'), findsNothing, reason: '不假报成功');
      expect(
        find.text('对话历史已清空，但附件或语音缓存未能全部删除。'),
        findsNothing,
        reason: '保留原保存失败场景的既有断言口径',
      );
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
      expect(
        await _cacheFileExists(tester, cacheFile),
        isTrue,
        reason: '没清成 → **什么都不改**：附件缓存文件原样保留',
      );
      // 回到对话页：可见流也不变。
      await _backToChat(tester);
      await _scrollHistoryToTop(tester);
      expect(_userMessage('记一笔午餐 35'), findsOneWidget, reason: '可见流也不变');
    });
  });

  group('C5c 附件缓存清理失败 → 如实区分反馈（不假报「全部清空」）', () {
    testWidgets('对话键已清、附件缓存清理失败 → 就地提示「已清空，但附件缓存未能全部删除」', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      // ⚠️ **注入附件缓存清理失败**：`clearChatHistory` 只经
      //    `attachmentCacheDirectoryProvider` 这一个口触达附件清理 → 让缓存目录
      //    解析抛 `FileSystemException`。它与「删除时抛 FileSystemException」在
      //    `clearAttachmentArtifacts` 里走同一条 `on Object → false` 分支，落到
      //    同一个 `attachmentCleanupFailed`。（本路径不触达 dart:io，故不建缓存根。）
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
            storageSessionProvider.overrideWithValue(session),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
            attachmentCacheDirectoryProvider.overrideWithValue(
              () async => throw const FileSystemException('注入：附件缓存目录不可用'),
            ),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      await _openClearChatConfirm(tester);
      await tester.tap(find.widgetWithText(OutlinedButton, '清空对话历史'));
      // 与成功路径同口径落定（本例在解析处即抛、不触达真实 IO；统一走 helper，
      // 免得注入方式一改就挂死在 FakeAsync 上）。
      await _settleClearChatRealIo(tester);

      expect(
        store.has('shelf-life-manager-v1_chat'),
        isFalse,
        reason: '历史键已删（不是「保存失败」那一支）',
      );
      expect(
        find.text('对话历史已清空，但附件或语音缓存未能全部删除。'),
        findsOneWidget,
        reason: '**附件缓存没清干净 → 如实区分反馈**（OV-2：不假报成功）',
      );
      expect(
        find.text('对话历史与附件缓存已清空。'),
        findsNothing,
        reason: '附件缓存没清干净 → 不假报「全部清空」',
      );
      expect(
        find.text('对话历史没清掉（保存失败）；历史原样保留。'),
        findsNothing,
        reason: '不是「保存失败」那一支',
      );
      // 这一支的历史键与内存状态都已清理 → 回到对话页：内存流照样重置。
      await _backToChat(tester);
      expect(_userMessage('记一笔午餐 35'), findsNothing, reason: '内存流已重置');
      expect(
        find.byKey(const Key('connect-ai-card')),
        findsOneWidget,
        reason: '空态如实',
      );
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
      final cacheRoot = await _createCacheRoot(tester);
      final cacheFile = await _seedAttachmentCache(
        tester,
        cacheRoot,
        'confirm.jpg',
      );
      final container = ProviderContainer(
        overrides: [
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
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
      // ⚠️ 清空要等附件缓存的**真实 IO**（FakeAsync 下不返回）→ 必须经 runAsync
      //    落定；只 pumpAndSettle 的话续体（内存流重置）在本用例里根本不执行。
      await _settleClearChatRealIo(tester);

      expect(
        container.read(confirmationRegistryProvider).pending,
        isEmpty,
        reason: '问句卡已随流消失 → 登记同步清（OV-6 范围行不可见即不可回达）',
      );
      expect(
        await _cacheFileExists(tester, cacheFile),
        isFalse,
        reason: '附件缓存文件已删——清空确实走完（不是卡在真实 IO 上的假通过）',
      );

      // 兜底断言：此刻再说「确认」也不会执行（物品仍在）。
      // ⚠️ 跑在**重建后**的控制器上：清空已真正完成、内存流已被重置。
      expect(
        container.read(chatControllerProvider).entries,
        isEmpty,
        reason: '前提：内存流已重置（下面的兜底断言跑在重建后的控制器上）',
      );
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
      final cacheRoot = await _createCacheRoot(tester);
      final cacheFile = await _seedAttachmentCache(
        tester,
        cacheRoot,
        'draft.jpg',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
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
      await tester.enterText(find.byKey(const Key('chat-input')), '还没发的草稿');
      await tester.pumpAndSettle();

      // ⚠️ 对话命令要占用输入框（有草稿时用不了）→ 这里直接按路由进设置页。
      _useTallViewport(tester);
      await tester.pump();
      expect(
        find.text('你好，今天想先处理什么？'),
        findsNothing,
        reason: '前提：清空前可见流里有历史（空态引导不在场）',
      );
      unawaited(
        Navigator.of(tester.element(find.byType(ChatPage)))
            .pushNamed('/settings'),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPage), findsOneWidget, reason: '前提：已进入设置页');
      await tester.tap(find.text('数据与备份'));
      await tester.pumpAndSettle();
      await _tapClearChat(tester);
      await tester.tap(find.widgetWithText(OutlinedButton, '清空对话历史'));
      // ⚠️ 清空要等附件缓存的**真实 IO**（FakeAsync 下不返回）→ 必须经 runAsync
      //    落定。只 pumpAndSettle 的话续体（内存流重置 + 草稿还原）在本用例里
      //    根本不执行，「草稿还在」就只是控制器没被重建的空过。
      await _settleClearChatRealIo(tester);
      expect(
        store.has('shelf-life-manager-v1_chat'),
        isFalse,
        reason: '前提：历史已清',
      );
      expect(
        await _cacheFileExists(tester, cacheFile),
        isFalse,
        reason: '前提：清空**真正走完**（附件缓存已删）——下面的断言发生在它之后',
      );

      await _backToChat(tester);
      expect(
        _userMessage('记一笔午餐 35'),
        findsNothing,
        reason: '前提：内存流**已被重置**（否则「草稿还在」只是控制器没被重建的空过）',
      );
      expect(
        find.byKey(const Key('connect-ai-card')),
        findsOneWidget,
        reason: '前提：空态如实（可见条目已归零）',
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('chat-input')))
            .controller!
            .text,
        '还没发的草稿',
        reason: '清对话 ≠ 丢草稿（先记住再还原）',
      );
    });

    // 缺陷背景：草稿若在**第一个 await 之前**读取，清空在途（真实 IO）期间用户
    // 回到对话页继续输入的内容，会在内存流重置时被旧草稿覆盖——「草稿保留」
    // 变成「丢掉清空在途期间的新输入」。草稿必须在重置前一刻现读。
    testWidgets('清空在途时回到对话页继续输入 → 重置后这段新输入还在（还原的是最新草稿）', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      final cacheRoot = await _createCacheRoot(tester);
      final cacheFile = await _seedAttachmentCache(
        tester,
        cacheRoot,
        'inflight.jpg',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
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

      await _openClearChatConfirm(tester);
      await tester.tap(find.widgetWithText(OutlinedButton, '清空对话历史'));
      // 确认框关闭；清空在途——卡在附件缓存的真实 IO 上（FakeAsync 下不推进）。
      await tester.pumpAndSettle();

      // 清空在途：**不等它完成**，立刻回到对话页继续输入。
      await _backToChat(tester);
      await tester.enterText(
        find.byKey(const Key('chat-input')),
        '清空在途时继续输入的草稿',
      );
      await tester.pumpAndSettle();

      // 让真实 IO 走完 → 内存流的重置发生在上面这段输入**之后**。
      await _settleClearChatRealIo(tester);

      expect(
        await _cacheFileExists(tester, cacheFile),
        isFalse,
        reason: '前提：清空确实走完（附件缓存已删）',
      );
      expect(
        store.has('shelf-life-manager-v1_chat'),
        isFalse,
        reason: '前提：历史已清',
      );
      expect(_userMessage('记一笔午餐 35'), findsNothing, reason: '内存流已被重置');
      expect(
        find.byKey(const Key('connect-ai-card')),
        findsOneWidget,
        reason: '前提：空态如实（可见条目已归零）',
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('chat-input')))
            .controller!
            .text,
        '清空在途时继续输入的草稿',
        reason: '清对话 ≠ 丢草稿：还原的必须是**重置一刻**的最新草稿（不是确认那一刻的旧值）',
      );
    });
  });

  group('C8 确认后立刻返回离开设置页（第一个 await 之后不得再碰 ref）', () {
    // 缺陷背景：清附件缓存是 `await` 的真实 IO。用户确认后立刻返回离开设置页 →
    // 设置页 Element 卸载、`ref` 不可用 → 续体再读 `ref` 抛 StateError
    // （flutter_riverpod：WidgetRef 随 Element 卸载即不可用）——历史键已删、
    // 内存流却没重置。
    testWidgets('确认后立刻返回离开设置页 → 不抛 StateError；对话内存流仍被重置', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      final cacheRoot = await _createCacheRoot(tester);
      final cacheFile = await _seedAttachmentCache(
        tester,
        cacheRoot,
        'leave.jpg',
      );
      final container = ProviderContainer(
        overrides: [
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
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

      await _openClearChatConfirm(tester);
      await tester.tap(find.widgetWithText(OutlinedButton, '清空对话历史'));
      // 确认框关闭；清空已在途——卡在附件缓存的真实 IO 上（FakeAsync 下不推进）。
      await tester.pumpAndSettle();
      expect(find.text('要清空对话历史吗？'), findsNothing, reason: '前提：已确认');

      // **不等清空完成**，立刻返回离开设置页。
      await _backToChat(tester);
      expect(
        container.read(chatControllerProvider).entries,
        isNotEmpty,
        reason: '前提：清空仍在途，内存流尚未重置',
      );

      // 让真实 IO 走完 → `clearChatHistory` 的续体在设置页**已卸载**之后才执行。
      await _settleClearChatRealIo(tester);

      expect(
        tester.takeException(),
        isNull,
        reason: '设置页已卸载 → 续体不得再经 ref 读写（StateError）',
      );
      expect(
        await _cacheFileExists(tester, cacheFile),
        isFalse,
        reason: '前提：清空确实走完（附件缓存已删）',
      );
      expect(store.has('shelf-life-manager-v1_chat'), isFalse, reason: '历史键已删');
      final state = container.read(chatControllerProvider);
      expect(state.entries, isEmpty, reason: '对话控制器仍被重置（不因离开设置页而漏掉）');
      expect(state.hasMoreHistory, isFalse, reason: '分页游标归零');
      expect(_userMessage('记一笔午餐 35'), findsNothing, reason: '可见流已清');
      expect(
        find.byKey(const Key('connect-ai-card')),
        findsOneWidget,
        reason: '空态如实',
      );
    });

    testWidgets('清空在途时整棵树被收掉（容器已释放）→ 续体不抛 StateError', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      final cacheRoot = await _createCacheRoot(tester);
      final cacheFile = await _seedAttachmentCache(
        tester,
        cacheRoot,
        'teardown.jpg',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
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

      await _openClearChatConfirm(tester);
      await tester.tap(find.widgetWithText(OutlinedButton, '清空对话历史'));
      // 清空在途：历史键已删（内存写，微任务即完成），卡在附件缓存的真实 IO 上。
      await tester.pumpAndSettle();
      expect(
        store.has('shelf-life-manager-v1_chat'),
        isFalse,
        reason: '前提：清空在途（存储已清、附件 IO 未回）',
      );

      // 应用在清空完成前被整体收掉 → `ProviderScope` 随之释放。
      await tester.pumpWidget(const SizedBox.shrink());
      expect(find.byType(CcHelperApp), findsNothing, reason: '前提：整棵树已卸载');

      // 让真实 IO 走完 → 续体在**容器已释放**之后才执行。
      await _settleClearChatRealIo(tester);

      expect(
        await _cacheFileExists(tester, cacheFile),
        isFalse,
        reason: '前提：清空确实走完（附件缓存已删）',
      );
      expect(
        tester.takeException(),
        isNull,
        reason: '容器已释放 → 没有内存流可重置，不得抛 StateError',
      );
    });
  });
}
