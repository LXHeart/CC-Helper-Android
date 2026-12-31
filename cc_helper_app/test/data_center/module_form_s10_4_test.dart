// ============================================================================
// test/data_center/module_form_s10_4_test.dart —— 批 10 S10-4 表单侧回归
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-28-batch10/FINDINGS-DIGEST.md S10-4
//
// 【覆盖】
//   · **S03-4 / C08-2**：多组记录按直填优先开模式；保存前提示将清除的
//     隐藏组（取消零变更）；productionDate 与其余组对称置空；重开表单
//     模式不再回跳；单模式记录保存不弹框；
//   · **C08-3**：编辑载入失败 → DataCenterErrorState（无字段、无保存条），
//     不再伪装空表单；
//   · **B02-2 / C08-1**：体重编辑按记录录入单位（标签 / 回填 / 保存同源），
//     单位不同编辑往返克数不变；
//   · **B03-1（表单侧）**：todo 空标题就地拒绝；
//   · **B01-2**：存量 openUnit 'y' 编辑载入按「月」解释，保存自愈为 m。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/data_center_widgets.dart'
    show DataCenterErrorState, DataCenterRowTile;
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/data_center/module_form_page.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/expiry/expiry_guard.dart'
    show isDateAfterToday;
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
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
  List<Map<String, dynamic>> items = const <Map<String, dynamic>>[],
  List<Map<String, dynamic>> weights = const <Map<String, dynamic>>[],
  Map<String, dynamic> weightSettings = const <String, dynamic>{'unit': 'kg'},
}) => <String, dynamic>{
  'schemaVersion': 5,
  'threshold': 7,
  'notify': true,
  'dnd': false,
  'analytics': true,
  'continuousMode': true,
  'categories': <dynamic>[
    {'id': 'dairy', 'name': '乳制品', 'def': false},
  ],
  'items': items,
  'weights': weights,
  'ledgerEntries': <dynamic>[],
  'weightSettings': weightSettings,
  'deviceId': 'd-test0001',
  'lastCategory': null,
  'lastShelfByCat': <String, dynamic>{},
};

/// 生产组 + 直填到期日的多组记录（对话侧允许多组并存；表单只表达单模式）。
Map<String, dynamic> _prodAndDirectItem() => <String, dynamic>{
  'id': 'it_1',
  'name': '牛奶',
  'cat': 'dairy',
  'prod': '2026-11-01',
  'shelfVal': 30,
  'shelfUnit': 'd',
  'openDate': '',
  'openVal': '',
  'openUnit': 'm',
  'directExpiry': '2027-06-01',
  'note': '',
  'demo': false,
  'createdAt': 0,
};

/// 单一开封组记录（存量 openUnit 'y'）。
Map<String, dynamic> _openLegacyYearItem() => <String, dynamic>{
  'id': 'it_2',
  'name': '面膜',
  'cat': 'dairy',
  'prod': '',
  'shelfVal': '',
  'shelfUnit': 'm',
  'openDate': '2026-11-01',
  'openVal': 6,
  'openUnit': 'y',
  'directExpiry': '',
  'note': '',
  'demo': false,
  'createdAt': 0,
};

/// 生产组单模式记录。
Map<String, dynamic> _prodOnlyItem() => <String, dynamic>{
  'id': 'it_3',
  'name': '酸奶',
  'cat': 'dairy',
  'prod': '2026-11-01',
  'shelfVal': 7,
  'shelfUnit': 'd',
  'openDate': '',
  'openVal': '',
  'openUnit': 'm',
  'directExpiry': '',
  'note': '',
  'demo': false,
  'createdAt': 0,
};

/// 体重记录（录入单位 jin；显示单位 kg → 两者不同）。
Map<String, dynamic> _weightJinEntry() => <String, dynamic>{
  'id': 'w1',
  'weightG': 67500,
  'date': '2026-11-20',
  'note': '',
  'unit': 'jin',
  'source': 'voice',
  'edited': false,
  'createdAt': 1,
};

void main() {
  setUp(() {
    // ⚠️ `core.getDB()` 是模块级状态 → 每个用例重置。
    setDB(null);
  });

  Future<ProviderContainer> newListApp(
    WidgetTester tester,
    FakeRawStore store, {
    required DataCenterModule module,
  }) async {
    final session = await _buildSession(store);
    final container = ProviderContainer(
      overrides: [storageSessionProvider.overrideWithValue(session)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: ModuleListPage(module: module)),
      ),
    );
    await _settle(tester);
    return container;
  }

  group('S03-4 / C08-2 · 多组记录：直填优先 + 隐藏组提示 + 对称置空', () {
    testWidgets('生产+直填多组记录：按直填开模式；保存前提示将清除的组；'
        '取消零变更；确认后 prod 组对称清空、直填保留；重开表单不回跳', (tester) async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(
          _mainEnvelope(items: <Map<String, dynamic>>[_prodAndDirectItem()]),
        ),
      );
      final container = await newListApp(
        tester,
        store,
        module: DataCenterModule.expiry,
      );

      // 列表 → 详情 → 编辑。
      await tester.tap(find.text('牛奶'));
      await _settle(tester);
      await tester.tap(find.text('编辑'));
      await _settle(tester);

      // ⚠️ dc-form 镜头：表单字段列表是**懒建 ListView**（B03-1 同坑）——
      //   首屏装不下全部字段，模式字段没滚到就不进树 → 先滚到位再断言。
      final formScrollable = find
          .descendant(
            of: find.byType(ModuleFormPage),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('到期日（必填）'),
        200,
        scrollable: formScrollable,
      );
      await _settle(tester);

      // ⚠️ S03-4：_dateModeOf 优先判 directExpiryDate → 直填日期可见，
      //   不再被 productionDate 残留误判回 prod 模式。
      expect(find.text('到期日（必填）'), findsOneWidget);
      expect(find.text('2027-06-01'), findsOneWidget);
      expect(find.text('生产日期（必填）'), findsNothing);

      // 保存 → 存在被隐藏的生产组 → 就地提示（C08-2 不静默丢组）。
      await tester.tap(find.byKey(const Key('dc-form-save')));
      await _settle(tester);
      expect(find.text('保存会清除原有的其他到期信息'), findsOneWidget);
      // ⚠️ dc-form 镜头把「到期方式」改为行内 seg chips → 表单底层也有一枚
      //   「生产日期 + 保质期」chip；断言锚在**对话框内**的那行（列将被清除
      //   的隐藏组，含原值），不被底层 chip 双命中。
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.textContaining('生产日期 + 保质期'),
        ),
        findsOneWidget,
      );

      // 取消 → 零变更（仍在表单，库还是原样）。
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('取消'),
        ),
      );
      await _settle(tester);
      expect(find.text('保存会清除原有的其他到期信息'), findsNothing);
      final before = await container
          .read(expiryRepositoryProvider)
          .find('it_1');
      expect(before!.productionDate, '2026-11-01', reason: '取消不落库');
      expect(before.directExpiryDate, '2027-06-01');

      // 再保存 → 继续保存 → 落库：prod 组对称清空、直填保留。
      await tester.tap(find.byKey(const Key('dc-form-save')));
      await _settle(tester);
      await tester.tap(find.text('继续保存'));
      await _settle(tester);

      final saved = await container.read(expiryRepositoryProvider).find('it_1');
      expect(
        saved!.productionDate,
        isNull,
        reason: 'S03-4：productionDate 与其余组对称（不再反常保留）',
      );
      expect(saved.shelfLifeValue, isNull);
      expect(saved.directExpiryDate, '2027-06-01', reason: '当前模式的组保留');

      // 重开表单 → 仍是直填模式、原样显示（不回跳 prod）。懒建列表同坑 →
      //   重开后再滚到位（新路由新列表）。
      await tester.tap(find.text('编辑'));
      await _settle(tester);
      final reopenScrollable = find
          .descendant(
            of: find.byType(ModuleFormPage),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('到期日（必填）'),
        200,
        scrollable: reopenScrollable,
      );
      await _settle(tester);
      expect(find.text('到期日（必填）'), findsOneWidget);
      expect(find.text('2027-06-01'), findsOneWidget);
      expect(find.text('生产日期（必填）'), findsNothing);
    });

    testWidgets('单模式记录编辑保存不弹隐藏组提示（不误伤普通编辑）', (tester) async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(
          _mainEnvelope(items: <Map<String, dynamic>>[_prodOnlyItem()]),
        ),
      );
      await newListApp(tester, store, module: DataCenterModule.expiry);

      await tester.tap(find.text('酸奶'));
      await _settle(tester);
      await tester.tap(find.text('编辑'));
      await _settle(tester);

      // ⚠️ 懒建 ListView（B03-1 同坑）→ 先滚到模式字段再断言。
      final formScrollable = find
          .descendant(
            of: find.byType(ModuleFormPage),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('生产日期（必填）'),
        200,
        scrollable: formScrollable,
      );
      await _settle(tester);
      expect(find.text('生产日期（必填）'), findsOneWidget);
      await tester.tap(find.byKey(const Key('dc-form-save')));
      await _settle(tester);
      expect(
        find.text('保存会清除原有的其他到期信息'),
        findsNothing,
        reason: '没有将被清除的隐藏组 → 不打扰',
      );
    });
  });

  group('B01-3（表单侧） · §6.4 生产 / 开封日期 ≤ 今天（两入口同因）', () {
    // ⚠️ 表单的日期行是「点开原生日期选择器」的只读行（`_dateField`），
    //   测试里无法直接输入日期文本 → 完整交互链（点行 → 选未来日 → 保存）
    //   需要驱动 showDatePicker，脆弱且非本项要点。本项要钉的是**规则本身
    //   与对话工具同源**：表单与工具都调同一个
    //   `core_logic/expiry/expiry_guard.isDateAfterToday`，故这里直接断该
    //   共享判据，并在工具侧用例（expiry_tools_s10_4_test）钉端到端追问。
    test('共享判据：isDateAfterToday 未来=真 / 今天与过去=假', () {
      const today = '2026-11-28';
      expect(isDateAfterToday('2026-11-29', today), isTrue);
      expect(isDateAfterToday('2027-01-01', today), isTrue);
      expect(isDateAfterToday(today, today), isFalse, reason: '当天可录');
      expect(isDateAfterToday('2026-01-01', today), isFalse);
    });

    testWidgets('表单 _prevalidate 接了该判据（生产日期未来 → 就地拒绝、不落库）', (tester) async {
      // 用一条「生产日期在未来」的记录做编辑态：保存时 _prevalidate 必须拦下。
      //   ⚠️ 记录本身来自库（绕过表单录入面），正是要验「保存前校验」这一段。
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(
          _mainEnvelope(
            items: <Map<String, dynamic>>[
              <String, dynamic>{
                ..._prodOnlyItem(),
                'prod': '2099-01-01', // 远未来 → 编辑后保存必被拦
              },
            ],
          ),
        ),
      );
      final container = await newListApp(
        tester,
        store,
        module: DataCenterModule.expiry,
      );

      await tester.tap(find.text('酸奶'));
      await _settle(tester);
      await tester.tap(find.text('编辑'));
      await _settle(tester);

      // 顺手改一个**无关字段**（物品名）：保存被拒后它必须仍是原值——
      // 只核对「原本就是 2099-01-01」的日期，排除不了「把同一个值又写回」。
      await tester.enterText(
        find.byKey(const Key('module-form-input-name')),
        '酸奶（改）',
      );
      await _settle(tester);

      await tester.tap(find.byKey(const Key('dc-form-save')));
      await _settle(tester);

      // ⚠️ 错误文案**就地**显示在出错字段（生产日期）下方（`_fieldErrorText`）。
      //   物品表单追加图片选择后字段列表变长，出错字段本身也可能落在视口外，
      //   故先滚到目标再断言；滚动步数受限，避免 scrollUntilVisible 反复试探。
      final listFinder = find
          .descendant(
            of: find.byType(ModuleFormPage),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('生产日期不能晚于今天，这条没加上。'),
        120,
        scrollable: listFinder,
        maxScrolls: 8,
      );
      await _settle(tester);

      expect(
        find.text('生产日期不能晚于今天，这条没加上。'),
        findsOneWidget,
        reason: 'B01-3 表单侧：§6.4 生产日期 ≤ 今天',
      );
      final saved = await container.read(expiryRepositoryProvider).find('it_3');
      expect(saved!.productionDate, '2099-01-01', reason: '就地拒绝 → 不落库（原值不变）');
      expect(saved.name, '酸奶', reason: '就地拒绝 → 无关字段也没被写回');
    });
  });

  group('C08-3 · 编辑载入失败 → 如实失败态（不伪装空表单）', () {
    testWidgets('记录不在 → 失败态（无字段、无保存条）', (tester) async {
      final store = FakeRawStore();
      store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(session)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: ModuleFormPage(
              module: DataCenterModule.expiry,
              id: 'it_missing',
            ),
          ),
        ),
      );
      await _settle(tester);

      // ⚠️ C08-3：必须是**失败态组件**（不是空表单 + 错误条）。
      expect(
        find.byType(DataCenterErrorState),
        findsOneWidget,
        reason: '载入失败 → DataCenterErrorState（如实失败页）',
      );
      expect(find.text('这条记录读不出来，没法编辑。'), findsOneWidget);
      expect(find.byType(TextField), findsNothing, reason: '失败态没有空表单');
      expect(find.text('保存'), findsNothing, reason: '失败态没有保存条');
      expect(find.text('重试'), findsOneWidget, reason: '失败态可重试重载');
    });
  });

  group('B02-2 / C08-1 · 体重编辑单位三处同源（克数不变）', () {
    testWidgets('录入单位 jin、显示单位 kg：编辑按「斤」回填与保存，往返克数不变', (tester) async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(
          _mainEnvelope(
            weights: <Map<String, dynamic>>[_weightJinEntry()],
            weightSettings: <String, dynamic>{'unit': 'kg'},
          ),
        ),
      );
      final container = await newListApp(
        tester,
        store,
        module: DataCenterModule.weight,
      );

      // 列表趋势卡可能位于首屏；滚动真实列表项再进入详情。
      await tester.pumpAndSettle();
      final listView = find.byKey(const Key('data-center-list'));
      final listScroll = find.descendant(
        of: listView,
        matching: find.byType(Scrollable),
      );
      expect(listScroll, findsOneWidget);
      final weightTitle = find.descendant(
        of: find.byType(DataCenterRowTile),
        matching: find.text('67.5 公斤'),
      );
      await tester.scrollUntilVisible(weightTitle, 160, scrollable: listScroll);
      final weightRow = find.ancestor(
        of: weightTitle,
        matching: find.byType(DataCenterRowTile),
      );
      expect(weightRow, findsOneWidget);
      // 趋势卡新增后行可能只部分进入视口；把整行滚入可点区域再导航。
      await tester.ensureVisible(weightRow);
      await tester.pumpAndSettle();
      await tester.tap(weightRow);
      await _settle(tester);
      expect(find.byType(ModuleDetailPage), findsOneWidget);
      expect(find.byKey(const Key('dc-detail-edit')), findsOneWidget);
      await tester.tap(find.byKey(const Key('dc-detail-edit')));
      await _settle(tester);

      // ⚠️ 编辑模式标签 = 记录录入单位（斤），不再是显示单位（公斤）。
      expect(find.textContaining('斤'), findsWidgets);
      final valueField = tester.widget<TextField>(find.byType(TextField).first);
      expect(
        valueField.controller!.text,
        '135.0',
        reason: '按 jin 回填：67500g = 135 斤',
      );

      // 不改任何内容直接保存 → 克数不变、录入单位不变（旧实现会翻倍成 135000g）。
      await tester.tap(find.byKey(const Key('dc-form-save')));
      await _settle(tester);

      final saved = await container.read(weightRepositoryProvider).find('w1');
      expect(saved!.grams, 67500, reason: '单位不同编辑往返克数不变（B02-2）');
      expect(saved.unit, 'jin', reason: '录入单位不被显示单位覆盖');
    });

    testWidgets('只改备注并重复保存：显示舍入不累积改写原始克数', (tester) async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(
          _mainEnvelope(
            weights: <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'w-round',
                'weightG': 67650,
                'date': '2026-12-20',
                'note': '',
                'unit': 'kg',
                'source': 'manual',
                'edited': false,
                'createdAt': 1,
              },
            ],
          ),
        ),
      );
      final container = await newListApp(
        tester,
        store,
        module: DataCenterModule.weight,
      );

      final weightTitle = find.descendant(
        of: find.byType(DataCenterRowTile),
        matching: find.text('67.7 公斤'),
      );
      await tester.scrollUntilVisible(
        weightTitle,
        160,
        scrollable: find.descendant(
          of: find.byKey(const Key('data-center-list')),
          matching: find.byType(Scrollable),
        ),
      );
      final weightRow = find.ancestor(
        of: weightTitle,
        matching: find.byType(DataCenterRowTile),
      );
      await tester.ensureVisible(weightRow);
      await tester.pumpAndSettle();
      await tester.tap(weightRow);
      await _settle(tester);
      await tester.tap(find.byKey(const Key('dc-detail-edit')));
      await _settle(tester);

      final noteField = find.byKey(
        const ValueKey<String>('module-form-input-note'),
      );
      await tester.ensureVisible(noteField);
      await tester.enterText(noteField, '只改备注');
      await tester.tap(find.byKey(const Key('dc-form-save')));
      await _settle(tester);

      var saved = await container
          .read(weightRepositoryProvider)
          .find('w-round');
      expect(saved!.grams, 67650);
      expect(saved.note, '只改备注');

      for (var round = 0; round < 2; round++) {
        await tester.tap(find.byKey(const Key('dc-detail-edit')));
        await _settle(tester);
        await tester.tap(find.byKey(const Key('dc-form-save')));
        await _settle(tester);
        saved = await container.read(weightRepositoryProvider).find('w-round');
        expect(saved!.grams, 67650, reason: '第 ${round + 2} 次保存仍保留原克数');
      }
    });
  });

  group('B03-1（表单侧） · todo 空标题就地拒绝', () {
    testWidgets('空标题保存 → 就地报错（文案与字段标注一致）、不落库、留在表单', (tester) async {
      final store = FakeRawStore();
      final container = await newListApp(
        tester,
        store,
        module: DataCenterModule.todo,
      );

      await tester.tap(find.byKey(const Key('dc-add')));
      await _settle(tester);

      await tester.tap(find.byKey(const Key('dc-form-save')));
      await _settle(tester);

      // ⚠️ 错误条渲染在字段列表**末尾**（且 ListView 懒建）→ 测试面 800×600
      //   装不下 8 个待办字段，错误条可能尚未构建 → 必须先滚到它再断言，
      //   否则 `find.text` 会误判「未就地报错」（B03-1 断言假红）。
      final listFinder = find
          .descendant(
            of: find.byType(ModuleFormPage),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('标题必填（1–50 字），不能是空的。'),
        200,
        scrollable: listFinder,
      );
      await _settle(tester);

      expect(find.text('标题必填（1–50 字），不能是空的。'), findsOneWidget);
      // dc-form 双保存入口（顶栏 + 底部主钮）都在 → 就地报错、留在表单。
      expect(find.byKey(const Key('dc-form-save')), findsOneWidget);
      expect(find.byKey(const Key('dc-form-save-top')), findsNothing);
      final tasks = await container.read(todoRepositoryProvider).list();
      expect(tasks, isEmpty, reason: '空标题不落库');
    });
  });

  group('D2 · todo 预估时长（5–480，按 5 分钟递增）', () {
    testWidgets('空值、0、5、7、480、485 按正式表单规则接受或拒绝', (tester) async {
      final store = FakeRawStore();
      final container = await newListApp(
        tester,
        store,
        module: DataCenterModule.todo,
      );
      await tester.tap(find.text('新增记录'));
      await _settle(tester);
      await tester.enterText(
        find.byKey(const Key('module-form-input-title')),
        '整理书桌',
      );
      final estimated = find.byKey(
        const Key('module-form-input-estimatedMinutes'),
      );
      final scrollable = find
          .descendant(
            of: find.byType(ModuleFormPage),
            matching: find.byType(Scrollable),
          )
          .first;

      for (final bad in <String>['0', '7', '485']) {
        await tester.enterText(estimated, bad);
        await tester.tap(find.byKey(const Key('dc-form-save')));
        await _settle(tester);
        await tester.scrollUntilVisible(
          find.text('预估时长要是 5 到 480 分钟，按 5 分钟递增。'),
          200,
          scrollable: scrollable,
        );
        await _settle(tester);
        expect(
          find.text('预估时长要是 5 到 480 分钟，按 5 分钟递增。'),
          findsOneWidget,
          reason: '$bad 应就地拒绝',
        );
        expect(await container.read(todoRepositoryProvider).list(), isEmpty);
      }

      for (final good in <String>['', '5', '480']) {
        await tester.enterText(estimated, good);
        await tester.tap(find.byKey(const Key('dc-form-save')));
        await _settle(tester);
        expect(find.byType(ModuleFormPage), findsNothing, reason: '$good 应保存');
        if (good != '480') {
          await tester.tap(find.byKey(const Key('dc-add')));
          await _settle(tester);
          await tester.enterText(
            find.byKey(const Key('module-form-input-title')),
            '整理书桌 2',
          );
        }
      }
      final tasks = await container.read(todoRepositoryProvider).list();
      expect(tasks, hasLength(3));
      expect(
        tasks.map((task) => task.estimatedMinutes).toList()
          ..sort((a, b) => (a ?? -1).compareTo(b ?? -1)),
        <int?>[null, 5, 480],
      );
    });
  });

  group('C 方向表单控件与窄屏布局', () {
    testWidgets('输入无描边 block 底、错误态 danger 描边、错误焦点仍可定位', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = FakeRawStore();
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(session)],
      );
      addTearDown(container.dispose);

      for (final brightness in <Brightness>[
        Brightness.light,
        Brightness.dark,
      ]) {
        final tokens = AppTokens.of(brightness);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildTheme(AppTokens.light),
              darkTheme: buildTheme(AppTokens.dark),
              themeMode: brightness == Brightness.dark
                  ? ThemeMode.dark
                  : ThemeMode.light,
              builder: (BuildContext context, Widget? child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: const ModuleFormPage(module: DataCenterModule.todo),
            ),
          ),
        );
        await _settle(tester);
        expect(find.text('标题（必填，1–50 字）'), findsOneWidget);
        expect(find.text('截止日期（可空）'), findsOneWidget);
        expect(find.byKey(const Key('dc-form-save-bar')), findsOneWidget);
        final saveBar = tester.widget<Container>(
          find.byKey(const Key('dc-form-save-bar')),
        );
        expect(saveBar.color, tokens.color('bg'));
        expect(saveBar.decoration, isNull, reason: '保存条不再使用上缘描边');

        // dc-form 输入：无描边（InputDecorator 各态均 InputBorder.none）。
        final titleInputFinder = find.byKey(
          const ValueKey<String>('module-form-input-title'),
        );
        final titleInput = tester.widget<TextField>(titleInputFinder);
        expect(titleInput.decoration!.border, InputBorder.none);
        expect(titleInput.decoration!.enabledBorder, InputBorder.none);
        expect(titleInput.decoration!.focusedBorder, InputBorder.none);
        expect(titleInput.decoration!.errorBorder, InputBorder.none);
        expect(titleInput.decoration!.focusedErrorBorder, InputBorder.none);
        // 日期 / 时刻 / 选择行：block 底、静息无描边（错误才给 danger）。
        for (final key in <String>['due', 'dueTime', 'repeat']) {
          final controlKey = switch (key) {
            'repeat' => 'module-form-choice-$key',
            'due' => 'module-form-date-$key',
            _ => 'module-form-time-$key',
          };
          final control = tester.widget<Container>(
            find.byKey(ValueKey<String>(controlKey)),
          );
          final decoration = control.decoration! as BoxDecoration;
          expect(decoration.color, tokens.color('bg'));
          expect(decoration.border, Border.all(color: tokens.color('line')));
        }
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const Key('dc-form-save')));
        await _settle(tester);

        // The title field is the focused first invalid field and is still in
        // the built viewport here. Inspect it before scrolling the lazy list to
        // its trailing error summary, which would evict the field widget.
        final invalidInput = tester.widget<TextField>(titleInputFinder);
        expect(
          invalidInput.focusNode!.hasFocus,
          isTrue,
          reason: '校验错误将焦点送至标题字段',
        );
        // 错误警示移到容器层（dc-form 输入本体无描边）：外包 Container 出
        // danger 描边。
        final titleWrapperFinder = find
            .ancestor(of: titleInputFinder, matching: find.byType(Container))
            .first;
        final errorDecoration =
            tester.widget<Container>(titleWrapperFinder).decoration!
                as BoxDecoration;
        expect(
          (errorDecoration.border! as Border).top.color,
          tokens.color('danger'),
          reason: '错误态容器给 danger 描边',
        );

        final scrollable = find
            .descendant(
              of: find.byType(ModuleFormPage),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('标题必填（1–50 字），不能是空的。'),
          200,
          scrollable: scrollable,
        );
        await _settle(tester);
        expect(find.text('标题必填（1–50 字），不能是空的。'), findsOneWidget);
        expect(find.text('记录内容'), findsOneWidget);
        expect(find.byKey(const Key('dc-form-save')), findsOneWidget);
        expect(tester.takeException(), isNull);

        // The next theme iteration updates the same MaterialApp route. Restore
        // the retained ListView position so its first field is mounted again.
        await tester.scrollUntilVisible(
          find.text('标题（必填，1–50 字）'),
          -300,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
      }
    });
  });

  group('B01-2 · 存量 openUnit y 编辑载入按「月」解释、保存自愈', () {
    testWidgets('openUnit y 的记录：编辑表单单位显示「个月」，保存后落 m', (tester) async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(
          _mainEnvelope(items: <Map<String, dynamic>>[_openLegacyYearItem()]),
        ),
      );
      final container = await newListApp(
        tester,
        store,
        module: DataCenterModule.expiry,
      );

      await tester.tap(find.text('面膜'));
      await _settle(tester);
      await tester.tap(find.text('编辑'));
      await _settle(tester);

      // ⚠️ 懒建 ListView（B03-1 同坑）→ 滚到开封组最末的单位行，让整组
      //   字段（开封日期 / 期限 / 单位）都进构建窗口再断言。
      final formScrollable = find
          .descendant(
            of: find.byType(ModuleFormPage),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('开封后期限单位（个月 / 天）'),
        200,
        scrollable: formScrollable,
      );
      await _settle(tester);

      // 开封组是当前模式；单位行显示收敛后的「个月」。
      expect(find.text('开封日期（必填）'), findsOneWidget);
      expect(find.text('个月'), findsOneWidget, reason: '存量 y 按月解释（PRD §7.1）');
      expect(find.text('年'), findsNothing);

      await tester.tap(find.byKey(const Key('dc-form-save')));
      await _settle(tester);
      expect(find.text('保存会清除原有的其他到期信息'), findsNothing);

      final saved = await container.read(expiryRepositoryProvider).find('it_2');
      expect(saved!.openLifeUnit, 'm', reason: '编辑保存即自愈为 m');
      expect(saved.openLifeValue, 6);
    });
  });
}
