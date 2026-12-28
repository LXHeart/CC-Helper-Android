// ============================================================================
// test/data_center/notes_tag_filter_test.dart —— P1-6 笔记升级：列表筛选 +
// 标签管理 + 编辑页标签
// ----------------------------------------------------------------------------
//
// · 列表关键词检索与对话 `notes.query` 同一口径（多词 AND、命中标签）；
// · 标签 chip 筛选、时间 chip 筛选（今天 / 近 7 天 / 近 30 天）；
// · 「管理标签」改名（chip 跟随；执行前强确认 + 取消哨兵契约——PA-0B-gap
//   Q5：取消 = 关弹层无错误、标签不变）与删除（筛选回落「全部标签」，笔记保留）；
// · 物品分类改名复用回归（PA-0B-gap 步骤 11）：分类改名走同一
//   `_CategoryNameDialog`，保存成功 / 失败就地报错 / 点弹层取消三种行为与
//   改前一致——强确认与取消哨兵只由标签 action 返回，分类侧无涟漪；
// · 编辑页加标签（默认最多 3 个，第 4 个就地报错）、保存后列表行显示标签；
// · 标签上限跟随设置（PA-0B-gap Q2：设 5 后可连加 5 个，第 6 个报错文案
//   为「最多 5 个」，hintText 同步——与命令层校验同一设置来源）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow, setDB;
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/data_center_widgets.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/settings/settings_store.dart'
    show SettingsPrefKeys;
import 'package:cc_helper_app/storage/envelope.dart' show Note, StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart' show buildTheme;
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';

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

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

Future<void> _pumpList(
  WidgetTester tester,
  StorageSession session, {
  DataCenterModule module = DataCenterModule.notes,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [storageSessionProvider.overrideWithValue(session)],
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        darkTheme: buildTheme(AppTokens.dark),
        home: ModuleListPage(module: module),
      ),
    ),
  );
  await _settle(tester);
  await tester.tap(find.byKey(const Key('dc-search-toggle')));
  await _settle(tester);
}

/// 固定「现在」：2026-12-08 17:20（与 note_editor_page_test 同一缝）。
DateTime _now() => DateTime(2026, 12, 8, 17, 20);

Note _seedNote(
  String id, {
  required String body,
  List<String> tags = const <String>[],
  int? updatedAt,
}) => Note(
  id: id,
  body: body,
  createdAt: updatedAt ?? _now().millisecondsSinceEpoch,
  updatedAt: updatedAt ?? _now().millisecondsSinceEpoch,
  source: 'manual',
  tags: tags,
);

void main() {
  setUp(() {
    setDB(null);
    addTearDown(() => coreNow = DateTime.now);
    coreNow = _now;
  });

  testWidgets('关键词检索与对话查询同一口径（多词 AND、命中标签）', (tester) async {
    final session = await _buildSession(FakeRawStore());
    await session.service.notesStore.mutate(
      (_) => <Note>[
        _seedNote('n1', body: '牛奶放在冰箱上层', tags: <String>['购物']),
        _seedNote('n2', body: '牛奶已经喝完了'),
        _seedNote('n3', body: '周报草稿', tags: <String>['工作']),
      ],
    );
    await _pumpList(tester, session);

    expect(find.text('牛奶放在冰箱上层'), findsOneWidget);
    expect(find.text('牛奶已经喝完了'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('notes-search')), '牛奶 冰箱');
    await _settle(tester);
    expect(find.text('牛奶放在冰箱上层'), findsOneWidget);
    expect(find.text('牛奶已经喝完了'), findsNothing);

    await tester.enterText(find.byKey(const Key('notes-search')), '购物');
    await _settle(tester);
    expect(find.text('牛奶放在冰箱上层'), findsOneWidget);
    expect(find.text('周报草稿'), findsNothing);
  });

  testWidgets('标签 chip 与时间 chip 筛选叠加', (tester) async {
    final session = await _buildSession(FakeRawStore());
    final old = DateTime(2026, 10, 20, 9).millisecondsSinceEpoch;
    await session.service.notesStore.mutate(
      (_) => <Note>[
        _seedNote('n1', body: '今天的购物单', tags: <String>['购物']),
        _seedNote('n2', body: '上个月的购物单', tags: <String>['购物'], updatedAt: old),
        _seedNote('n3', body: '今天的工作记录', tags: <String>['工作']),
      ],
    );
    await _pumpList(tester, session);

    await tester.tap(find.widgetWithText(DataCenterChip, '购物'));
    await _settle(tester);
    expect(find.text('今天的购物单'), findsOneWidget);
    expect(find.text('上个月的购物单'), findsOneWidget);
    expect(find.text('今天的工作记录'), findsNothing);

    await tester.tap(find.text('今天'));
    await _settle(tester);
    expect(find.text('今天的购物单'), findsOneWidget);
    expect(find.text('上个月的购物单'), findsNothing);

    await tester.tap(find.text('全部'));
    await _settle(tester);
    expect(find.text('上个月的购物单'), findsOneWidget);
  });

  testWidgets('管理标签：改名后 chip 跟随；删除后筛选回落，笔记保留', (tester) async {
    final session = await _buildSession(FakeRawStore());
    await session.service.notesStore.mutate(
      (_) => <Note>[
        _seedNote('n1', body: '购物清单', tags: <String>['购物']),
      ],
    );
    await _pumpList(tester, session);

    await tester.tap(find.widgetWithText(DataCenterChip, '购物'));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('dc-note-tag-manage')));
    await _settle(tester);
    expect(find.text('笔记标签'), findsOneWidget);

    await tester.tap(find.text('改名'));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('dc-category-name-input')),
      '采购',
    );
    await tester.tap(find.byKey(const Key('dc-category-save')));
    await _settle(tester);
    // PA-0B-gap Q5：改名保存后先弹强确认框，点确认才真正执行 renameTag。
    await tester.tap(find.byKey(const Key('dc-note-tag-rename-confirm')));
    await _settle(tester);
    expect(find.text('采购'), findsOneWidget);
    await tester.tap(find.byKey(const Key('dc-note-tag-done')));
    await _settle(tester);
    // 管理页关闭后，列表筛选的「购物」已不存在 → 回落「全部标签」。
    expect(find.text('购物清单'), findsOneWidget);
    expect(find.text('采购'), findsWidgets, reason: '标签 chip 与行内标签位都显示新名');

    await tester.tap(find.byKey(const Key('dc-note-tag-manage')));
    await _settle(tester);
    await tester.tap(find.text('删除'));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('dc-note-tag-delete-confirm')));
    await _settle(tester);
    expect(find.text('还没有标签，去笔记里加一个吧。'), findsOneWidget);
    await tester.tap(find.byKey(const Key('dc-note-tag-done')));
    await _settle(tester);
    expect(find.text('购物清单'), findsOneWidget, reason: '删标签不删笔记');
    expect(find.byKey(const Key('dc-note-tag-manage')), findsNothing);
  });

  testWidgets('管理标签改名强确认三态：出现 / 取消（哨兵关弹层无错误、标签不变）/'
      '再确认执行（PA-0B-gap Q5）', (tester) async {
    final session = await _buildSession(FakeRawStore());
    await session.service.notesStore.mutate(
      (_) => <Note>[
        _seedNote('n1', body: '购物清单', tags: <String>['购物']),
        _seedNote('n2', body: '记得买菜', tags: <String>['购物']),
      ],
    );
    await _pumpList(tester, session);
    await tester.tap(find.byKey(const Key('dc-note-tag-manage')));
    await _settle(tester);
    expect(find.text('笔记标签'), findsOneWidget);

    // ① 输入新名保存 → 先出现强确认框（title 写明新旧名；scopeLines 如实：
    //    连带 2 条笔记、正文不动、不可撤销），此时 renameTag 尚未执行。
    await tester.tap(find.text('改名'));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('dc-category-name-input')),
      '采购',
    );
    await tester.tap(find.byKey(const Key('dc-category-save')));
    await _settle(tester);
    expect(
      find.byKey(const Key('dc-note-tag-rename-confirm')),
      findsOneWidget,
      reason: '改名保存后先弹强确认框（confirmButtonKey），点确认才执行',
    );
    expect(find.text('把标签「购物」改名为「采购」？'), findsOneWidget);
    expect(find.textContaining('2 条笔记改用新标签'), findsOneWidget);
    expect(find.text('此操作不可撤销。'), findsOneWidget);

    // ② 点强确认框「取消」→ 取消哨兵契约：强确认框与改名弹层**都**关闭、
    //    无错误文案，标签未变（renameTag 未执行）。
    await tester.tap(find.byKey(const Key('strong-confirm-cancel')));
    await _settle(tester);
    expect(
      find.byKey(const Key('dc-note-tag-rename-confirm')),
      findsNothing,
      reason: '取消 → 强确认框关闭',
    );
    expect(
      find.byKey(const Key('dc-category-name-input')),
      findsNothing,
      reason: '取消哨兵 → _submit pop(false)：改名弹层一并关闭、无错误文案',
    );
    expect(find.text('购物'), findsOneWidget, reason: '标签未变');
    expect(find.text('采购'), findsNothing, reason: '取消未执行改名，新名不出现');

    // ③ 取消零副作用后仍能正常改名：弹层重开输入预填旧名（无任何改动），
    //    再走一遍保存 → 点强确认「改名」→ renameTag 执行成功。
    await tester.tap(find.text('改名'));
    await _settle(tester);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('dc-category-name-input')))
          .controller!
          .text,
      '购物',
      reason: '弹层重开输入预填旧名：取消没有改动任何数据',
    );
    await tester.enterText(
      find.byKey(const Key('dc-category-name-input')),
      '采购',
    );
    await tester.tap(find.byKey(const Key('dc-category-save')));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('dc-note-tag-rename-confirm')));
    await _settle(tester);
    expect(
      find.byKey(const Key('dc-note-tag-rename-confirm')),
      findsNothing,
      reason: '确认后强确认框关闭',
    );
    expect(find.text('采购'), findsOneWidget, reason: '确认后改名执行成功');
    expect(find.text('购物'), findsNothing, reason: '旧名已全部替换');
  });

  testWidgets('改名取消哨兵可区分锚点：预置面板错误文案后，取消哨兵 pop(false) 不清它'
      '（若哨兵误走 pop(true)，ok==true 分支会清 _errorText，本用例必红；'
      'PA-0B-gap Q5 契约段自动化钉住）', (tester) async {
    final store = FakeRawStore();
    final session = await _buildSession(store);
    // 先在写失败注入**之前**落两笔记（seed 本身是写操作，注入后再写会失败）。
    await session.service.notesStore.mutate(
      (_) => <Note>[
        _seedNote('n1', body: '购物清单', tags: <String>['购物']),
        _seedNote('n2', body: '记得买菜', tags: <String>['购物']),
      ],
    );
    // 预置面板错误文案：把笔记键写失败，先走一次「删除标签」失败路径
    //（removeTag 写失败 → _delete 就地报错置 _NoteTagManagePageState._errorText）。
    // 本用例窗口内（删除已注入写失败、恒走失败分支）能清面板错误的只有
    // _NoteTagManagePageState._showNameDialog 的 ok==true（弹层 pop(true)）
    // 分支——取消哨兵走 pop(false)，不清（_delete 成功分支也会清 _errorText，
    // 但本用例删除写失败、不触达该分支）。
    store.failWriteKeys.add(StorageKeys.notes);
    await _pumpList(tester, session);
    await tester.tap(find.byKey(const Key('dc-note-tag-manage')));
    await _settle(tester);
    await tester.tap(find.text('删除'));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('dc-note-tag-delete-confirm')));
    await _settle(tester);
    expect(
      find.textContaining('标签没删掉'),
      findsOneWidget,
      reason: '前置：删除标签写失败就地报错，面板 _errorText 非空',
    );
    expect(find.text('购物'), findsOneWidget, reason: '写失败整次拒绝，标签仍在');

    // 改名保存 → 强确认框出现 → 点取消 → 哨兵 → _CategoryNameDialog._submit
    // pop(false) 关弹层（ok 为 false，面板错误文案不被清）。
    await tester.tap(find.text('改名'));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('dc-category-name-input')),
      '采购',
    );
    await tester.tap(find.byKey(const Key('dc-category-save')));
    await _settle(tester);
    expect(
      find.byKey(const Key('dc-note-tag-rename-confirm')),
      findsOneWidget,
      reason: '改名保存后先弹强确认框',
    );
    await tester.tap(find.byKey(const Key('strong-confirm-cancel')));
    await _settle(tester);
    expect(
      find.byKey(const Key('dc-category-name-input')),
      findsNothing,
      reason: '取消哨兵 → pop(false)，改名弹层关闭',
    );
    expect(
      find.textContaining('标签没删掉'),
      findsOneWidget,
      reason:
          'pop(false) 不清面板错误文案；若哨兵分支被删、哨兵走 pop(true)，'
          'ok==true 会 setState 清 _errorText，本断言必红——'
          '「取消哨兵 → pop(false)」契约段由此钉进自动化',
    );
    expect(find.text('购物'), findsOneWidget, reason: '取消未执行改名，标签未变');
  });

  testWidgets('物品分类改名复用回归：同一弹层在分类侧三态与改前一致——失败就地报错 / '
      '取消零改动 / 成功直接执行，全程无强确认框（哨兵只由标签 action 返回，PA-0B-gap Q5）', (tester) async {
    // seed 主信封：两个默认分类 + 一个自建分类「零食」（信封同构照搬
    // expiry_category_manage_test；分类存主信封 categories 键，与笔记标签
    // 互不相干）。分类改名与标签改名复用同一 `_CategoryNameDialog`，但分类
    // action 不返回取消哨兵——三种结局都应与改前一致（步骤 11 的无涟漪证据）。
    final store = FakeRawStore();
    store.seed(
      StorageKeys.main,
      jsonEncode(<String, dynamic>{
        'schemaVersion': 5,
        'threshold': 7,
        'notify': true,
        'dnd': false,
        'analytics': true,
        'continuousMode': true,
        'categories': <dynamic>[
          <String, dynamic>{
            'id': 'c_food',
            'name': '食品',
            'def': true,
            'order': 1,
          },
          <String, dynamic>{
            'id': 'c_med',
            'name': '药品',
            'def': true,
            'order': 2,
          },
          <String, dynamic>{
            'id': 'c_snack',
            'name': '零食',
            'def': false,
            'order': 3,
          },
        ],
        'items': <dynamic>[],
        'weights': <dynamic>[],
        'ledgerEntries': <dynamic>[],
        'weightSettings': <String, dynamic>{'unit': 'kg'},
        'deviceId': 'd-test0001',
        'lastCategory': null,
        'lastShelfByCat': <String, dynamic>{},
      }),
    );
    final session = await _buildSession(store);
    await _pumpList(tester, session, module: DataCenterModule.expiry);

    await tester.tap(find.byKey(const Key('dc-category-manage')));
    await _settle(tester);
    expect(find.text('物品分类'), findsOneWidget);

    // ① 失败态：把「零食」改成重名「食品」→ 仓储 ToolWriteException 就地透传
    //    （弹层不关、输入保留，与改前一致）；**不弹标签强确认框**。
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('dc-category-row-c_snack')),
        matching: find.text('改名'),
      ),
    );
    await _settle(tester);
    expect(find.text('重命名分类「零食」'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('dc-category-name-input')),
      '食品',
    );
    await tester.tap(find.byKey(const Key('dc-category-save')));
    await _settle(tester);
    expect(find.text('已经有同名的分类了。'), findsOneWidget, reason: '失败就地报错（与改前一致）');
    expect(
      find.byKey(const Key('dc-category-name-input')),
      findsOneWidget,
      reason: '失败弹层不关、输入保留（与改前一致）',
    );
    expect(
      find.byKey(const Key('dc-note-tag-rename-confirm')),
      findsNothing,
      reason: '分类改名失败也不进强确认（哨兵只由标签 action 返回）',
    );

    // ② 点弹层「取消」→ pop(false) 关弹层、无错误文案，分类名零改动（取消走
    //    弹层自身 pop，不经 action，更不经哨兵路径——与改前一致）。
    await tester.tap(find.text('取消'));
    await _settle(tester);
    expect(find.byKey(const Key('dc-category-name-input')), findsNothing);
    expect(find.text('已经有同名的分类了。'), findsNothing, reason: '取消不残留错误文案');
    // 重开弹层：输入预填仍是旧名「零食」——失败与取消都没改动数据。
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('dc-category-row-c_snack')),
        matching: find.text('改名'),
      ),
    );
    await _settle(tester);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('dc-category-name-input')))
          .controller!
          .text,
      '零食',
      reason: '弹层重开输入预填旧名：失败与取消都没有改动数据',
    );

    // ③ 成功态：改成「膨化食品」→ 直接执行（pop(true) 关弹层），**不弹强确认框**——
    //    强确认与取消哨兵只属于标签改名，分类侧无涟漪（步骤 11）。
    await tester.enterText(
      find.byKey(const Key('dc-category-name-input')),
      '膨化食品',
    );
    await tester.tap(find.byKey(const Key('dc-category-save')));
    await _settle(tester);
    expect(
      find.byKey(const Key('dc-category-name-input')),
      findsNothing,
      reason: '成功 → pop(true) 关弹层（与改前一致）',
    );
    expect(
      find.byKey(const Key('dc-note-tag-rename-confirm')),
      findsNothing,
      reason: '分类改名成功也不弹标签强确认框（复用无涟漪的核心证据）',
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('dc-category-row-c_snack')),
        matching: find.text('膨化食品'),
      ),
      findsOneWidget,
      reason: '管理行已显示新名',
    );

    // 关闭管理页 → 列表 chips 跟随新名（分类名读取时派生，与改前一致）。
    await tester.tap(find.byKey(const Key('dc-category-done')));
    await _settle(tester);
    expect(find.text('膨化食品'), findsOneWidget);
    expect(find.textContaining('零食'), findsNothing, reason: '旧名已全部替换');
  });

  testWidgets('编辑页加标签：最多 3 个，第 4 个就地报错；保存后行内显示', (tester) async {
    final session = await _buildSession(FakeRawStore());
    await _pumpList(tester, session);
    await tester.tap(find.text('新增记录'));
    await _settle(tester);

    await tester.enterText(
      find.byKey(const ValueKey<String>('note-editor-body')),
      '带标签的笔记正文',
    );
    await tester.ensureVisible(find.byKey(const Key('note-tag-selector')));
    await tester.tap(find.byKey(const Key('note-tag-selector')));
    await _settle(tester);
    for (final tag in <String>['购物', '冰箱', '待办']) {
      await tester.enterText(find.byKey(const Key('note-tag-input')), tag);
      await tester.pumpAndSettle();
      await tester.pump();
      await tester.tap(find.byKey(const Key('note-tag-add')));
      await _settle(tester);
      expect(
        find.byKey(ValueKey<String>('note-tag-checked-$tag')),
        findsOneWidget,
      );
    }
    await tester.enterText(find.byKey(const Key('note-tag-input')), '第四个');
    await tester.pumpAndSettle();
    await tester.pump();
    await tester.tap(find.byKey(const Key('note-tag-add')));
    await _settle(tester);
    expect(find.byKey(const Key('note-tag-error')), findsOneWidget);
    expect(find.text('每条笔记最多 3 个标签。'), findsOneWidget);

    await tester.tapAt(const Offset(5, 5));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(find.text('带标签的笔记正文'), findsOneWidget);
    expect(find.text('购物 · 冰箱 · 待办'), findsOneWidget);
  });

  testWidgets('编辑页标签上限跟随设置：设 5 后可连加 5 个，第 6 个报错文案为 5（PA-0B-gap Q2）', (
    tester,
  ) async {
    // 预置轻偏好上限 5（生产同一来源：SettingsPrefKeys.noteMaxTags →
    // resolveNoteMaxTags → noteMaxTagsProvider，界面链与命令层读同一设置）。
    SharedPreferences.setMockInitialValues(<String, Object>{
      SettingsPrefKeys.noteMaxTags: '5',
    });
    final session = await _buildSession(FakeRawStore());
    await _pumpList(tester, session);
    await tester.tap(find.text('新增记录'));
    await _settle(tester);

    await tester.ensureVisible(find.byKey(const Key('note-tag-selector')));
    await tester.tap(find.byKey(const Key('note-tag-selector')));
    await _settle(tester);
    for (final tag in <String>['购物', '冰箱', '待办', '工作', '周报']) {
      await tester.enterText(find.byKey(const Key('note-tag-input')), tag);
      await tester.pumpAndSettle();
      await tester.pump();
      await tester.tap(find.byKey(const Key('note-tag-add')));
      await _settle(tester);
      expect(
        find.byKey(ValueKey<String>('note-tag-checked-$tag')),
        findsOneWidget,
        reason: '上限设 5 后，第 $tag 个标签应能正常添加（默认 3 时第 4 个就会报错）',
      );
      expect(find.byKey(const Key('note-tag-error')), findsNothing);
    }

    // 第 6 个就地报错，文案为**设置值** 5（不是默认 3）。
    await tester.enterText(find.byKey(const Key('note-tag-input')), '第六个');
    await tester.pumpAndSettle();
    await tester.pump();
    await tester.tap(find.byKey(const Key('note-tag-add')));
    await _settle(tester);
    expect(find.byKey(const Key('note-tag-error')), findsOneWidget);
    expect(find.text('每条笔记最多 5 个标签。'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('note-tag-checked-第六个')),
      findsNothing,
      reason: '超上限的标签不进草稿',
    );

    expect(find.byIcon(Icons.check), findsNothing);
    await tester.enterText(find.byKey(const Key('note-tag-input')), '');
    await _settle(tester);
    expect(find.byIcon(Icons.check), findsNWidgets(5));
  });
}
