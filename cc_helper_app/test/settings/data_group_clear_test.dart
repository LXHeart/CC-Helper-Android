// ============================================================================
// test/settings/data_group_clear_test.dart —— 批 7 · 设置页「数据」组的清空行为
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-24-batch7/DISPATCH-data.md §三
//       + requirements/aux-ui.md §7
//         · AUX-AC-06（清空全部：四模块 + 密钥 + 临时态；各域空态如实）
//         · AUX-AC-07（**取消 = 无任何数据变更**）
//         · AUX-AC-14（模块级只清自己域；**取消则全保留**）
//
// 【覆盖】
//   D1 数据组的行都在（导出 + **六行**模块清空 + 清空全部；批 9 AD-019 扩自
//     四行，AUX-AC-21）；
//   D2 清空全部 → **取消** → 磁盘**原样**（AUX-AC-07；范围文案随批 9 六类化）；
//   D3 模块级清空 → **取消** → 磁盘**原样**（AUX-AC-14；「不会被清掉」清单
//     含笔记 / 习惯）；
//   D4 清空全部 → **确认** → 四模块 + 密钥 + 临时态全清（AUX-AC-06）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/data_ops.dart';
import 'package:cc_helper_app/settings/key_store.dart';
import 'package:cc_helper_app/settings/settings_controller.dart'
    show settingsProvider;
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';

const String _lsKey = 'shelf-life-manager-v1';
const String _prefsKey = 'shelf-life-manager-v1_prefs';
const String _todoKey = 'shelf-life-manager-v1_todo';
const String _aiKey = 'shelf-life-manager-v1_aikey';

/// 一份**四模块都有数据 + 有密钥**的盘面。
FakeRawStore _seededStore() {
  final store = FakeRawStore();
  store.seed(
    _lsKey,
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
      'weights': <dynamic>[
        <String, dynamic>{
          'id': 'w1',
          'weightG': 65000,
          'unit': 'kg',
          'date': '2026-08-08',
          'note': '',
          'source': 'manual',
          'edited': false,
          'createdAt': 0,
        },
      ],
      'ledgerEntries': <dynamic>[
        <String, dynamic>{
          'id': 'l1',
          'amountFen': 3500,
          'type': 'expense',
          'categoryId': 'food',
          'date': '2026-08-08',
          'note': '午餐',
          'source': 'manual',
          'edited': false,
          'createdAt': 0,
        },
      ],
      'weightSettings': <String, dynamic>{'unit': 'kg'},
      'deviceId': 'd-test0001',
      'lastCategory': null,
      'lastShelfByCat': <String, dynamic>{},
    }),
  );
  store.seed(
    _prefsKey,
    jsonEncode(<String, dynamic>{'deviceId': 'd-test0001'}),
  );
  store.seed(
    _todoKey,
    jsonEncode(<String, dynamic>{
      'version': 1,
      'tasks': <dynamic>[],
      'updatedAt': 0,
    }),
  );
  store.seed(_aiKey, 'sk-secret');
  return store;
}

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

/// 打开设置页（高视口 → 八分组全渲染）。
Future<void> _pumpSettings(WidgetTester tester, StorageSession session) async {
  tester.view.physicalSize = const Size(900, 3400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [storageSessionProvider.overrideWithValue(session)],
      child: const MaterialApp(home: SettingsPage()),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('D1 数据组的行', () {
    testWidgets('导出 + 六行模块清空 + 清空全部都在（AUX-AC-21）', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      await _pumpSettings(tester, session);

      expect(find.text('导出 App 备份'), findsOneWidget);
      expect(find.text('清空记账'), findsOneWidget);
      expect(find.text('清除已完成待办'), findsOneWidget);
      expect(find.text('清空物品'), findsOneWidget);
      expect(find.text('清空体重记录'), findsOneWidget);
      // ⚠️ 批 9 · AD-019：数据组扩为六行（清空笔记 / 清空习惯，习惯含打卡）。
      expect(find.text('清空笔记'), findsOneWidget, reason: 'AUX-AC-21 新行');
      expect(find.text('清空习惯'), findsOneWidget, reason: 'AUX-AC-21 新行');
      expect(
        find.textContaining('含全部打卡记录'),
        findsOneWidget,
        reason: '清空习惯行的说明写明范围（HABIT-AC-05）',
      );
      expect(find.text('清空全部数据'), findsOneWidget);
    });
  });

  group('D2 清空全部 → 取消 = 无任何变更（AUX-AC-07）', () {
    testWidgets('强确认 → 系统返回取消 → 磁盘原样', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      await _pumpSettings(tester, session);
      final before = Map<String, Object>.from(store.disk);

      await tester.tap(find.text('清空全部数据'));
      await tester.pumpAndSettle();
      expect(find.text('要清空全部数据吗？'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(store.disk, before, reason: '系统返回 = 取消，持久数据原样');
      expect(store.has(_lsKey), isTrue);
      expect(store.has(_aiKey), isTrue, reason: '密钥保留');
    });

    testWidgets('强确认 → 取消 → 磁盘原样', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      await _pumpSettings(tester, session);
      final before = Map<String, Object>.from(store.disk);

      await tester.tap(find.text('清空全部数据'));
      await tester.pumpAndSettle();
      expect(find.text('要清空全部数据吗？'), findsOneWidget);
      // ⚠️ 批 9 六类化：范围文案含笔记与习惯（习惯写明含全部打卡）。
      expect(find.textContaining('物品、记账、待办、体重记录、笔记、习惯（含全部打卡）'), findsOneWidget);

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      expect(store.disk, before, reason: '**取消 = 无任何数据变更**（AUX-AC-07）');
      expect(store.has(_lsKey), isTrue);
      expect(store.has(_aiKey), isTrue, reason: '密钥也还在');
    });
  });

  group('D3 模块级清空 → 取消 = 全保留（AUX-AC-14）', () {
    testWidgets('清空物品 → 强确认 → 取消 → 磁盘原样', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      await _pumpSettings(tester, session);
      final before = Map<String, Object>.from(store.disk);

      await tester.tap(find.text('清空物品'));
      await tester.pumpAndSettle();
      expect(find.text('要清空物品吗？'), findsOneWidget);
      // ⚠️ 批 9 S3 复核：「不会被清掉」清单如实补上笔记 / 习惯。
      expect(find.textContaining('不会被清掉：记账、待办、体重记录、笔记、习惯与密钥'), findsOneWidget);

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      expect(store.disk, before, reason: '**取消则全保留**');
    });
  });

  group('D4 清空全部 → 确认 = 四模块 + 密钥 + 临时态全清（AUX-AC-06）', () {
    testWidgets('确认 → 主键 / 待办 / 密钥 / 损坏副本 / journal 全清（偏好按 AD-014 保留、临时态清零）', (
      tester,
    ) async {
      final store = _seededStore();
      store.seed('shelf-life-manager-v1_corrupted', '{ 坏副本');
      final session = await _buildSession(store);
      await _pumpSettings(tester, session);

      await tester.tap(find.text('清空全部数据'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, '清空全部数据'));
      await tester.pumpAndSettle();

      expect(store.has(_lsKey), isFalse, reason: '主键清空');
      expect(store.has(_todoKey), isFalse, reason: '待办清空');
      expect(store.has(_aiKey), isFalse, reason: '**密钥清除**');
      expect(
        store.has('shelf-life-manager-v1_corrupted'),
        isFalse,
        reason: '损坏副本一起删（隐私承诺）',
      );
      expect(
        store.has('shelf-life-manager-v1_clear_undo'),
        isFalse,
        reason: 'journal 也删了（删 journal = 提交）',
      );
      // ⚠️ **D-B8-02 · AD-014**：偏好**影子键被重写回来**（只含偏好、**临时态归零**）
      //   → 冷启动才不会把用户偏好回落成默认（阈值 30→7、deviceId 重生）。
      expect(
        store.has(_prefsKey),
        isTrue,
        reason: '偏好影子重写回来（AD-014：清数据 ≠ 恢复出厂）',
      );
      final shadow =
          jsonDecode(store.disk[_prefsKey]! as String) as Map<String, dynamic>;
      expect(shadow['everAdded'], 0, reason: '**临时态**（曾录入件数）清零');
      expect(shadow['favHintOff'], isFalse, reason: '**临时态**（引导条）清零');
      expect(shadow.containsKey('items'), isFalse, reason: '影子里**不含数据**');
    });

    testWidgets('清空全部 → **密钥内存缓存也同步清掉**（F9 · 不留雷）', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      final keyStore = FileKeyStore(rawStore: store);
      await keyStore.load();
      expect(keyStore.currentKey, 'sk-secret', reason: '缓存里有密钥');

      final ops = DataOps(session: session, keyStore: keyStore);
      final outcome = await ops.clearAll();
      expect(outcome.ok, isTrue);
      expect(store.has(_aiKey), isFalse, reason: '盘上密钥已删');
      expect(
        keyStore.currentKey,
        isNull,
        reason: '**内存缓存也清掉**（否则界面还显示掩码 = 「清空了却还像配着」）',
      );
    });
  });

  // =========================================================================
  group('D5 C09-4：清空成功后**不闪加载态**（refreshSilently 不置 loading）', () {
    /// ⚠️ 断言口径：`refreshSilently()`（settings_controller.dart:157-162）直接赋
    ///   `AsyncValue.data`、**从不置 loading**；`reload()` 才会先置 loading
    ///   （:145-148）。若实现退回 `reload()`，逐帧采样必捕获到 loading → 红。
    testWidgets('模块级清空确认后：provider 全程非 loading，且页面不出现加载文案', (tester) async {
      final store = _seededStore();
      final session = await _buildSession(store);
      await _pumpSettings(tester, session);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(SettingsPage)),
      );
      expect(
        container.read(settingsProvider).isLoading,
        isFalse,
        reason: '前提：首帧已 data（不是还在首读）',
      );

      await tester.tap(find.text('清空物品'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('清空物品').last);

      // ⚠️ 逐帧采样（不用 pumpAndSettle 一次到底——那会跳过中间的 loading 帧）。
      var sawLoading = false;
      var sawLoadingText = false;
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        if (container.read(settingsProvider).isLoading) sawLoading = true;
        if (find.text('正在读取设置…').evaluate().isNotEmpty) {
          sawLoadingText = true;
        }
      }
      await tester.pumpAndSettle();

      expect(
        sawLoading,
        isFalse,
        reason:
            'C09-4：清空后**不得**出现 AsyncValue.loading（refreshSilently 不置 loading）',
      );
      expect(sawLoadingText, isFalse, reason: 'C09-4：页面不得闪「正在读取设置…」（整页加载态）');
      expect(
        find.byType(SettingsPage),
        findsOneWidget,
        reason: '仍在设置页（没被换成加载态）',
      );
      expect(
        container.read(settingsProvider).hasValue,
        isTrue,
        reason: '结束后仍是 data',
      );
    });
  });
}
