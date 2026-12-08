// ============================================================================
// test/data_center/data_center_retry_test.dart —— 数据中心失败卡「重试」真触达磁盘
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/2026-11-23-storage-reload-ruling.md §1.2
//       （调用方时序纪律：先 await reload、后 invalidate）+ §1.6 T1（用户可见口径）。
//
// 【覆盖】
//   · 坏档 → 数据中心首页显示**读取失败卡**（AUX-AC-10，不伪装空库）；
//   · 用户在外面修好磁盘 → 点「重试」→ **计数显示修好的数据**
//     （D-B3-01 的根因就是「重试没有通道触达磁盘」）；
//   · 点「重试」**不会**把好档读成坏档（时序写反 → 缓存短路 → 「点重试没反应」）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/data_center_page.dart';
import 'package:cc_helper_app/data_center/data_center_widgets.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';

/// 构造一个**内存后端**的存储会话（不碰真实文件）。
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

/// 造一条账目（L1 信封字段）。
Map<String, dynamic> _ledgerEntry(int index, String dateKey) =>
    <String, dynamic>{
      'id': 'led_$index',
      'type': 'out',
      'amountFen': 1000 + index,
      'categoryId': 'food',
      'date': dateKey,
      'note': '第$index笔',
      'source': 'manual',
      'edited': false,
      'createdAt': index,
    };

/// 造一条体重记录（L1 信封字段）。
Map<String, dynamic> _weight(String id, String date, int grams) =>
    <String, dynamic>{
      'id': id,
      'weightG': grams,
      'unit': 'kg',
      'date': date,
      'note': '',
      'source': 'manual',
      'edited': false,
      'createdAt': 0,
    };

/// 主信封（**字段照搬 C-1**）。
Map<String, dynamic> _mainEnvelope({
  List<Map<String, dynamic>> ledger = const <Map<String, dynamic>>[],
  List<Map<String, dynamic>> weights = const <Map<String, dynamic>>[],
}) => <String, dynamic>{
  'schemaVersion': 5,
  'threshold': 7,
  'notify': true,
  'dnd': false,
  'analytics': true,
  'continuousMode': true,
  'categories': <dynamic>[],
  'items': <dynamic>[],
  'weights': weights,
  'ledgerEntries': ledger,
  'weightSettings': <String, dynamic>{'unit': 'kg'},
  'deviceId': 'd-test0001',
  'lastCategory': null,
  'lastShelfByCat': <String, dynamic>{},
};

/// 等异步读取落定（**provider 的 future 不会自动排新帧** → 手动泵几帧）。
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    // ⚠️ `core.getDB()` 是**模块级状态** → 每个用例重置。
    setDB(null);
  });

  testWidgets('坏档 → 失败卡 → 修好磁盘后点「重试」→ 显示修好的数据（D-B3-01）', (tester) async {
    // ⚠️ **必须在 widget 用例体内构造会话**（假时钟区；见既有夹具纪律）。
    final store = FakeRawStore();
    store.seed(StorageKeys.main, '{ 这不是合法 JSON');
    final session = await _buildSession(store);
    expect(session.service.readState, 'corrupted');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageSessionProvider.overrideWithValue(session)],
        child: const MaterialApp(home: DataCenterPage()),
      ),
    );
    await _settle(tester);

    // 坏档 → **读取失败卡**（不伪装空库；AUX-AC-10）。
    expect(find.byType(DataCenterErrorState), findsOneWidget);
    expect(find.text('数据中心读取失败'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);

    // 用户在外面把磁盘修好了。
    final today = coreToday();
    final dateKey =
        '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-01';
    store.seed(
      StorageKeys.main,
      jsonEncode(
        _mainEnvelope(ledger: <Map<String, dynamic>>[_ledgerEntry(1, dateKey)]),
      ),
    );

    // 点「重试」→ **真正重读盘** → 计数显示修好的数据。
    await tester.tap(find.text('重试'));
    await _settle(tester);

    expect(
      find.byType(DataCenterErrorState),
      findsNothing,
      reason: '重试必须真正触达磁盘（D-B3-01 根因）',
    );
    expect(find.text('数据中心读取失败'), findsNothing);
    expect(find.text('1'), findsOneWidget, reason: '账目计数 = 修好后的真实条数');
    expect(session.service.readState, 'ok');
  });

  testWidgets('列表页失败卡点「重试」：修好磁盘后能读到修好的体重记录（D-B3-01）', (tester) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, '{ 这不是合法 JSON');
    final session = await _buildSession(store);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageSessionProvider.overrideWithValue(session)],
        child: const MaterialApp(
          home: ModuleListPage(module: DataCenterModule.weight),
        ),
      ),
    );
    await _settle(tester);

    // 坏档 → 列表页失败卡（不伪装空库；AUX-AC-10）。
    expect(find.byType(DataCenterErrorState), findsOneWidget);
    expect(find.text('体重记录读取失败'), findsOneWidget);

    // 修好磁盘（两条体重记录）。
    store.seed(
      StorageKeys.main,
      jsonEncode(
        _mainEnvelope(
          weights: <Map<String, dynamic>>[
            _weight('w1', '2026-08-08', 65000),
            _weight('w2', '2026-08-02', 64000),
          ],
        ),
      ),
    );

    await tester.tap(find.text('重试'));
    await _settle(tester);

    expect(find.byType(DataCenterErrorState), findsNothing, reason: '重试真正重读了盘');
    expect(find.text('65.0 公斤'), findsOneWidget, reason: '修好后的第一条体重记录');
    final listView = find.byKey(const Key('data-center-list'));
    final listScroll = find.descendant(
      of: listView,
      matching: find.byType(Scrollable),
    );
    final secondWeight = find.text('64.0 公斤');
    await tester.scrollUntilVisible(secondWeight, 160, scrollable: listScroll);
    expect(secondWeight, findsOneWidget, reason: '修好后的第二条体重记录');
    expect(session.service.readState, 'ok');
  });
}
