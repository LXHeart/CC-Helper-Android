// ============================================================================
// test/data_center/dc_restyle_test.dart —— 方向 C 数据中心重排的**新增件**回归
// ----------------------------------------------------------------------------
// 依据：docs/design/redesign-2026-12-06/proposal-c.md（方向 C 采纳 · 用户裁决）
//       + preview-c/index.html dc-list-* / dc-category 镜头与 shots-data.js
//
// 【覆盖】
//   · **行数据重排**（controller 纯展示映射，不动数据流）：
//     expiryRow 副行 =「分类 · 到期 日期」、右值 = 天数、状态 = 底色胶囊；
//     ledgerRow 标题 = 条目名、副行 =「MM-dd · 分类 · 方向」、右值 = 带符号
//     金额、修改过带「已修改」中性胶囊；
//     noteRow 来源并入副行标签化（右值不再出「语音 / 对话」）；
//     todoRow 副行 = 日期时刻 · 提醒信息、状态胶囊（今天到期 warn）。
//   · **FAB**：五个列表镜头模块有 54px 圆形 FAB 且可进表单；习惯列表不给。
//   · **dc-list-ledger 月份卡行**：点卡弹既有居中选择器、选月后筛选生效。
//   · **dc-category 整页**：行内「N 件」计数、默认分类行无链接并就地标注。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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

/// 等异步读取落定。
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

/// 主信封（字段照搬 C-1）。
Map<String, dynamic> _mainEnvelope({
  List<Map<String, dynamic>> ledger = const <Map<String, dynamic>>[],
  List<Map<String, dynamic>> categories = const <Map<String, dynamic>>[],
  List<Map<String, dynamic>> items = const <Map<String, dynamic>>[],
}) => <String, dynamic>{
  'schemaVersion': 5,
  'threshold': 7,
  'notify': true,
  'dnd': false,
  'analytics': true,
  'continuousMode': true,
  'categories': categories,
  'items': items,
  'weights': <dynamic>[],
  'ledgerEntries': ledger,
  'weightSettings': <String, dynamic>{'unit': 'kg'},
  'deviceId': 'd-test0001',
  'lastCategory': null,
  'lastShelfByCat': <String, dynamic>{},
};

void main() {
  setUp(() {
    // ⚠️ `core.getDB()` 是模块级状态 → 每个用例重置。
    setDB(null);
  });

  group('行数据重排（dc-list 镜头排布 · 纯展示映射）', () {
    test('expiryRow：副行 =「分类 · 到期 日期」，右值 = 天数，状态 = 底色胶囊', () {
      final today = DateTime(2026, 12, 6);
      const record = ExpiryRecord(
        id: 'it_1',
        name: '牛奶',
        categoryId: 'dairy',
        categoryName: '乳制品',
        directExpiryDate: '2026-12-07',
      );
      final row = expiryRow(record, today, 7);
      expect(row.subtitle, '乳制品 · 到期 2026-12-07');
      expect(row.value, '还剩 1 天');
      expect(row.pill!.label, '即将到期');
      expect(row.pill!.kind, DataCenterPillKind.warn);

      final expired = expiryRow(
        record.copyWith(directExpiryDate: '2026-12-04'),
        today,
        7,
      );
      expect(expired.value, '已过期 2 天');
      expect(expired.pill!.kind, DataCenterPillKind.danger);

      final ok = expiryRow(
        record.copyWith(directExpiryDate: '2026-12-20'),
        today,
        7,
      );
      expect(ok.pill!.kind, DataCenterPillKind.ok);
    });

    test('expiryRow 临期边界：刚好到阈值告警，超过一天不告警', () {
      final today = DateTime(2026, 12, 6);
      const record = ExpiryRecord(
        id: 'it_1',
        name: '牛奶',
        categoryId: 'dairy',
        categoryName: '乳制品',
        directExpiryDate: '2026-12-13',
      );
      final exact = expiryRow(record, today, 7);
      final over = expiryRow(
        record.copyWith(directExpiryDate: '2026-12-14'),
        today,
        7,
      );
      expect(exact.value, '还剩 7 天');
      expect(exact.pill!.label, '即将到期');
      expect(exact.pill!.kind, DataCenterPillKind.warn);
      expect(over.value, '还剩 8 天');
      expect(over.pill!.label, '时间充足');
      expect(over.pill!.kind, DataCenterPillKind.ok);
    });

    test('ledgerRow：标题 = 条目名、副行 =「MM-dd · 分类 · 方向」、右值 = 带符号金额、修改过带胶囊', () {
      final row = ledgerRow(
        const LedgerRecord(
          id: 'led_1',
          amountCents: 2800,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: '2026-12-05',
          note: '咖啡',
        ),
      );
      expect(row.title, '咖啡');
      expect(row.subtitle, '12-05 · 餐饮 · 支出 · 咖啡');
      expect(row.value, '-28.00');
      expect(row.pill, isNull);

      final income = ledgerRow(
        const LedgerRecord(
          id: 'led_2',
          amountCents: 850000,
          direction: LedgerDirection.income,
          categoryId: 'salary',
          categoryName: '收入',
          dateKey: '2026-12-01',
        ),
      );
      expect(income.title, '收入');
      expect(income.subtitle, '12-01 · 收入 · 收入');
      expect(income.value, '+8,500.00', reason: '千位分隔沿 formatMoney 同一份格式');

      final edited = ledgerRow(
        const LedgerRecord(
          id: 'led_3',
          amountCents: 3200,
          direction: LedgerDirection.out,
          categoryId: 'traffic',
          categoryName: '交通',
          dateKey: '2026-12-03',
          note: '打车',
          edited: true,
        ),
      );
      expect(edited.pill!.label, '已修改');
      expect(edited.pill!.kind, DataCenterPillKind.neutral);
    });

    test('noteRow：语音 / 对话来源并入副行标签化，右值不再出来源；手动不加段', () {
      final voice = noteRow(
        Note(
          id: 'n1',
          body: '买猫粮要买无谷的',
          createdAt: 1,
          updatedAt: DateTime(2026, 12, 5, 21, 14).millisecondsSinceEpoch,
          source: 'voice',
        ),
      );
      expect(voice.subtitle, contains(' · 来源 语音'));
      expect(voice.value, isNull);

      final chat = noteRow(
        const Note(
          id: 'n2',
          body: 'x',
          createdAt: 1,
          updatedAt: 2,
          source: 'chat',
        ),
      );
      expect(chat.subtitle, contains(' · 来源 对话'));
      expect(chat.value, isNull);

      final manual = noteRow(
        const Note(
          id: 'n3',
          body: 'x',
          createdAt: 1,
          updatedAt: 2,
          source: 'manual',
        ),
      );
      expect(manual.subtitle, isNot(contains('来源')));
      expect(manual.value, isNull);
    });

    test('todoRow：副行 = 日期时刻 · 提醒信息，状态胶囊 = 今天到期 / 已逾期；完成行 checkDone', () {
      final row = todoRow(
        const TodoRecord(
          id: 't1',
          title: '取快递',
          dueDate: '2026-12-06',
          dueTime: '15:00',
          reminder: <String, dynamic>{'mode': 'offset', 'offset': '10m'},
        ),
        '2026-12-06',
      );
      expect(row.subtitle, '今天 15:00 · 提醒：提前 10 分钟');
      expect(row.pill!.label, '今天到期');
      expect(row.pill!.kind, DataCenterPillKind.warn);
      expect(row.checkDone, isFalse);

      final overdue = todoRow(
        const TodoRecord(id: 't2', title: '交水电费', dueDate: '2026-12-05'),
        '2026-12-06',
      );
      expect(overdue.subtitle, '2026-12-05 · 无提醒');
      expect(overdue.pill!.kind, DataCenterPillKind.danger);
      expect(overdue.pill!.label, '已逾期');

      final later = todoRow(
        const TodoRecord(id: 't3', title: '买猫粮', dueDate: '2026-12-09'),
        '2026-12-06',
      );
      expect(later.pill, isNull, reason: '只有今天到期 / 已逾期才出胶囊');

      final done = todoRow(
        const TodoRecord(
          id: 't4',
          title: '寄生日贺卡',
          dueDate: '2026-12-03',
          completedAt: 1,
        ),
        '2026-12-06',
      );
      expect(done.subtitle, '2026-12-03 · 已完成');
      expect(done.pill, isNull);
      expect(done.checkDone, isTrue);
    });
  });

  group('底部操作', () {
    testWidgets('物品列表底部新增，点开本地表单（双保存入口）', (tester) async {
      final store = FakeRawStore();
      store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
      final session = await _buildSession(store);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(session)],
          child: const MaterialApp(
            home: ModuleListPage(module: DataCenterModule.expiry),
          ),
        ),
      );
      await _settle(tester);
      expect(find.byKey(const Key('dc-fab')), findsNothing);
      final add = find.byKey(const Key('dc-add'));
      expect(
        tester.getCenter(add).dy,
        greaterThan(tester.getBottomLeft(find.text('还没有物品记录')).dy),
      );
      await tester.tap(add);
      await _settle(tester);
      expect(find.byKey(const Key('dc-form-save')), findsOneWidget);
      expect(find.byKey(const Key('dc-form-save-top')), findsOneWidget);
    });

    testWidgets('习惯列表镜头未画 FAB → 不给', (tester) async {
      final store = FakeRawStore();
      final session = await _buildSession(store);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(session)],
          child: const MaterialApp(
            home: ModuleListPage(module: DataCenterModule.habits),
          ),
        ),
      );
      await _settle(tester);
      expect(find.byKey(const Key('dc-fab')), findsNothing);
    });
  });

  group('dc-list-ledger 月份卡行（点卡弹既有居中选择器）', () {
    testWidgets('选月后筛选生效：卡标题与值同步、列表只出该月记录', (tester) async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(
          _mainEnvelope(
            ledger: <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'led_1',
                'type': 'out',
                'amountFen': 2800,
                'categoryId': 'food',
                'date': '2026-12-05',
                'note': '咖啡',
                'source': 'manual',
                'edited': false,
                'createdAt': 1,
              },
              <String, dynamic>{
                'id': 'led_2',
                // ⚠️ L1 线上值是 'income' / 'expense'（ledger.dart:26-29）；
                // 'in' 会被解析兜底成支出，行值就出不了 +8,500.00。
                'type': 'income',
                'amountFen': 850000,
                'categoryId': 'salary',
                'date': '2026-11-01',
                'note': '工资',
                'source': 'manual',
                'edited': true,
                'createdAt': 2,
              },
            ],
          ),
        ),
      );
      final session = await _buildSession(store);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(session)],
          child: const MaterialApp(
            home: ModuleListPage(module: DataCenterModule.ledger),
          ),
        ),
      );
      await _settle(tester);

      // 默认全部月份：标题必须与实际范围一致，不能暗示只统计最新月。
      expect(find.text('全部月份'), findsOneWidget);
      expect(find.text('2026年12月'), findsNothing);
      expect(find.byKey(const Key('dc-ledger-month-card')), findsOneWidget);
      expect(find.text('支出'), findsNWidgets(2)); // 方向筛选 + 汇总标签。
      expect(find.text('收入'), findsNWidgets(2));
      expect(find.text('全部分类'), findsOneWidget);
      // 带符号金额 + 已修改胶囊（dc-list-ledger 行形态）。
      expect(find.text('-28.00'), findsOneWidget);
      expect(find.text('+8,500.00'), findsOneWidget);
      expect(find.text('已修改'), findsOneWidget);

      // 点卡 → 居中选择器 → 选「2026年12月」（对话框里的那一项）。
      await tester.tap(find.byKey(const Key('dc-ledger-month-card')));
      await _settle(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('2026年12月'),
        ),
      );
      await _settle(tester);

      // 筛选生效：值 = 所选月；11 月记录被滤掉。
      expect(find.text('+8,500.00'), findsNothing);
      expect(find.text('-28.00'), findsOneWidget);
      final valueLabelAfter = find.text('全部月份');
      expect(valueLabelAfter, findsNothing, reason: '选中月份后值不再是「全部月份」');
    });
  });

  group('dc-category 整页（计数 / 默认分类前置挡板）', () {
    testWidgets('行内 tag 图标 +「N 件」计数；默认分类行无链接并就地标注', (tester) async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(
          _mainEnvelope(
            categories: <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'c_food',
                'name': '食品',
                'def': true,
                'order': 1,
              },
              <String, dynamic>{
                'id': 'c_snack',
                'name': '零食',
                'def': false,
                'order': 2,
              },
            ],
            items: <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'it_1',
                'name': '牛奶',
                'cat': 'c_food',
                'prod': '',
                'shelfVal': '',
                'shelfUnit': 'm',
                'openDate': '',
                'openVal': '',
                'openUnit': 'm',
                'directExpiry': '2099-01-01',
                'note': '',
                'demo': false,
                'createdAt': 0,
              },
            ],
          ),
        ),
      );
      final session = await _buildSession(store);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(session)],
          child: const MaterialApp(
            home: ModuleListPage(module: DataCenterModule.expiry),
          ),
        ),
      );
      await _settle(tester);
      await tester.tap(find.byKey(const Key('dc-category-manage')));
      await _settle(tester);

      // 整页（无 AlertDialog）+「新增分类」保留（AD-037）。
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byKey(const Key('dc-category-add')), findsOneWidget);

      // 自建分类行：计数 + 改名 / 删除链接。
      final snackRow = find.byKey(const Key('dc-category-row-c_snack'));
      expect(
        find.descendant(of: snackRow, matching: find.textContaining('0 件')),
        findsOneWidget,
        reason: 'dc-category 行内「N 件」计数（取 expiryListProvider）',
      );
      expect(
        find.descendant(of: snackRow, matching: find.text('改名')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: snackRow, matching: find.text('删除')),
        findsOneWidget,
      );

      // 默认分类行：1 件 + 就地标注 + 无链接。
      final foodRow = find.byKey(const Key('dc-category-row-c_food'));
      expect(
        find.descendant(of: foodRow, matching: find.textContaining('默认分类不可删除')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: foodRow, matching: find.text('删除')),
        findsNothing,
      );
      expect(
        find.descendant(of: foodRow, matching: find.text('改名')),
        findsNothing,
      );

      // 「完成」关页（键锚点随整页化）。
      await tester.tap(find.byKey(const Key('dc-category-done')));
      await _settle(tester);
      expect(find.byKey(const Key('dc-category-done')), findsNothing);
    });
  });
}
