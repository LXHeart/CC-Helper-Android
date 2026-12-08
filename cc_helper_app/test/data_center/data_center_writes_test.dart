// ============================================================================
// test/data_center/data_center_writes_test.dart —— 数据中心**可写化**的组件断言
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/batch9-draft/01-analyst-requirements.md §9
//         （AUX-AC-29~34 / NOTE-AC-16 / HABIT-AC-02/05/13/14 的组件面）
//       + docs/design/design-spec.md §4.4（表单共同契约：保存即校验落盘、
//         写失败保留输入、脏稿返回保护）+ §2.5（删除强确认文案=对象名）
//       + 原型 docs/design/prototypes/app.js（校验文案 / 脏稿措辞对齐）
//
// 【覆盖】
//   · **笔记**：空标题 → 列表 / 详情按正文首行显示，改首行标题跟随
//     （NOTE-AC-06 / AUX-AC-29）；51 码点标题就地报失败不落库、输入保留
//     （NOTE-AC-16 / AUX-AC-33）；50 码点非 BMP 标题可存（按码点不按
//     UTF-16 单元）；正文空白拒绝；
//   · **习惯**：31 码点 / 含换行 / 空白名称就地报失败（HABIT-AC-14）；
//     今天打卡 / 撤销（幂等如实 HABIT-AC-02/13 组件面）；历史日历可补卡 / 撤销；
//     删除强确认范围 = 全部打卡记录（HABIT-AC-05）；
//   · **待办**：数据中心手动删除 = Android 入口增量，强确认文案 = 对象名
//     + 范围（提醒取消；不删下一期 / 历史；AUX-AC-24 / §4.3）；
//   · **两入口同因失败**（AUX-AC-31）：同一非法输入，对话工具失败卡原因
//     与数据中心表单就地文案**逐字一致**（真实命令层同码表）；
//   · **脏稿返回保护**（§4.4）：有未保存修改 →「继续编辑 / 放弃本次修改」。
//
// 【纪律】写一律走 S1 命令层（不另开第二条落库路径）；会话用内存后端。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/agent/commands/habit_commands.dart'
    show errHabitNameMultiline, errHabitNameTooLong, habitTodayKey;
import 'package:cc_helper_app/agent/commands/notes_commands.dart';
import 'package:cc_helper_app/agent/commands/todo_commands.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart'
    show ToolContext, ToolStatus;
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow, setDB;
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/dc_writes.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/data_center/module_form_page.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';

class _PausedNotesStore extends FakeRawStore {
  Completer<void>? gate;

  @override
  Future<bool> write(String key, Object value) async {
    if (key == NotesStore.notesKey) await gate?.future;
    return super.write(key, value);
  }
}

/// 构造一个**内存后端**的存储会话（不碰真实文件；与只读测试同一纪律）。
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

/// 等异步读取 / 写队列落定。
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

/// 向表单第 [index] 个输入框填字（notes：0=标题 / 1=正文；habits：0=名称）。
Future<void> _enterAt(WidgetTester tester, int index, String text) async {
  await tester.enterText(find.byType(TextField).at(index), text);
  await tester.pump();
}

void main() {
  setUp(() {
    // ⚠️ `core.getDB()` 是**模块级状态** → 每个用例重置（与金样本 runner 同纪律）。
    setDB(null);
  });

  group('笔记 · 派生标题与码点上限（NOTE-AC-06/16 · AUX-AC-29/33）', () {
    testWidgets('空标题新增 → 列表 / 详情按正文首行显示；改首行标题跟随', (tester) async {
      final store = FakeRawStore();
      final session = await _buildSession(store);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(session)],
          child: const MaterialApp(
            home: ModuleListPage(module: DataCenterModule.notes),
          ),
        ),
      );
      await _settle(tester);
      // 空态 → 新增入口（AUX-AC-32 的笔记面）。
      expect(find.text('还没有笔记。'), findsOneWidget);
      expect(find.text('新增笔记'), findsOneWidget);
      await tester.tap(find.text('新增笔记'));
      await _settle(tester);

      // 标题留空，正文两行 → 派生标题 = 首行（U3 / NOTE-AC-06）。
      await _enterAt(tester, 0, '');
      await _enterAt(tester, 1, '下周三体检\n带好医保卡');
      await tester.tap(find.byKey(const Key('dc-form-save')));
      await _settle(tester);

      // 回列表：标题 = 正文首行（不落库，读侧现算）。
      expect(find.text('下周三体检'), findsOneWidget, reason: '列表标题 = 正文首行');
      expect(find.textContaining('更新于'), findsOneWidget);

      // 详情：标题派生 + 完整正文原样可见（不渲染 Markdown）。
      await tester.tap(find.text('下周三体检'));
      await _settle(tester);
      expect(find.text('下周三体检'), findsOneWidget);
      expect(
        find.text('未填（按正文首行显示）'),
        findsOneWidget,
        reason: '显式标题字段如实标出「未填」',
      );
      expect(find.textContaining('带好医保卡'), findsOneWidget, reason: '正文完整可见');

      // 编辑：改首行 → 标题跟随（AUX-AC-29）。
      await tester.tap(find.text('编辑'));
      await _settle(tester);
      await _enterAt(tester, 1, '下周四体检\n带好医保卡');
      await tester.tap(find.byKey(const Key('dc-form-save')));
      await _settle(tester);
      expect(find.text('下周四体检'), findsOneWidget, reason: '派生标题随首行更新');
    });

    testWidgets('51 码点标题 → 就地报失败、不落库、输入保留（NOTE-AC-16 / AUX-AC-33）', (
      tester,
    ) async {
      final store = FakeRawStore();
      final session = await _buildSession(store);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(session)],
          child: const MaterialApp(
            home: ModuleListPage(module: DataCenterModule.notes),
          ),
        ),
      );
      await _settle(tester);
      await tester.tap(find.text('新增笔记'));
      await _settle(tester);

      await _enterAt(tester, 0, '字' * 51);
      await _enterAt(tester, 1, '正文内容');
      await tester.tap(find.byKey(const Key('dc-form-save')));
      await _settle(tester);

      // ⚠️ 与对话工具同因同文案（AUX-AC-31 码表；逐字断言）。
      expect(
        find.text(notesReasonText(errNoteTitleTooLong)),
        findsOneWidget,
        reason: '就地报失败（原因 = 命令层码表）',
      );
      // 输入保留（不静默裁剪、不清空）。
      final titleField = tester.widget<TextField>(find.byType(TextField).first);
      expect(titleField.controller!.text, '字' * 51, reason: '已填内容不丢');

      // 返回（脏稿 → 放弃）→ 不落库：列表还是空态。
      await tester.pageBack();
      await _settle(tester);
      await tester.tap(find.text('放弃本次修改'));
      await _settle(tester);
      expect(find.text('还没有笔记。'), findsOneWidget, reason: '失败输入没有落库');
    });

    testWidgets('50 码点非 BMP 标题可存：按 Unicode 码点计，不按 UTF-16 单元', (tester) async {
      final store = FakeRawStore();
      final session = await _buildSession(store);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(session)],
          child: const MaterialApp(
            home: ModuleListPage(module: DataCenterModule.notes),
          ),
        ),
      );
      await _settle(tester);
      await tester.tap(find.text('新增笔记'));
      await _settle(tester);

      // U+20000（𠀀）是**非 BMP** 字符：50 码点 = 100 个 UTF-16 代码单元。
      // 若按单元计会误判超限 → 恰好证明「按码点、不按字节 / 单元」（§15.2）。
      final title = '𠀀' * 50;
      await _enterAt(tester, 0, title);
      await _enterAt(tester, 1, '正文');
      await tester.tap(find.byKey(const Key('dc-form-save')));
      await _settle(tester);

      expect(find.text(title), findsOneWidget, reason: '50 码点显式标题正常落库');
      expect(find.text(notesReasonText(errNoteTitleTooLong)), findsNothing);
    });

    testWidgets('正文全空白 → 拒绝并如实报原因（NOTE-AC-16）', (tester) async {
      final store = FakeRawStore();
      final session = await _buildSession(store);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(session)],
          child: const MaterialApp(
            home: ModuleListPage(module: DataCenterModule.notes),
          ),
        ),
      );
      await _settle(tester);
      await tester.tap(find.text('新增笔记'));
      await _settle(tester);

      await _enterAt(tester, 1, '   ');
      await tester.tap(find.byKey(const Key('dc-form-save')));
      await _settle(tester);
      expect(find.text(notesReasonText(errNoteBodyEmpty)), findsOneWidget);
    });
  });

  group('习惯 · 名称校验 / 打卡撤销 / 只读日历 / 删除范围', () {
    testWidgets('31 码点 / 空白名称 → 就地报失败（HABIT-AC-14）', (tester) async {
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
      expect(find.text('还没有习惯。'), findsOneWidget);
      await tester.tap(find.text('新增习惯'));
      await _settle(tester);

      // ① 31 码点。
      await _enterAt(tester, 0, '跑' * 31);
      await tester.tap(find.byKey(const Key('dc-form-save')));
      await _settle(tester);
      expect(find.text('习惯名称最多 30 个字，这条没有写入。'), findsOneWidget);

      // ② 纯空白。
      await _enterAt(tester, 0, '   ');
      await tester.tap(find.byKey(const Key('dc-form-save')));
      await _settle(tester);
      expect(find.text('习惯名称不能是空的。'), findsOneWidget);
      expect(find.text('还没有习惯。'), findsNothing, reason: '此时还在表单页（不因失败退出）');
      // ⚠️ 单行约束（含换行拒绝）的入口是**命令层唯一校验**：
      //   `validateHabitName`（test/agent/commands/commands_test.dart 已钉）；
      //   单行 TextField 的 IME 通道发不出换行 → 组件层不重复模拟。
      expect(
        habitsReasonText(errHabitNameMultiline),
        '习惯名称要一行写完，不能带换行。',
        reason: '多行拒绝文案在码表（dc_writes ↔ habit_tools 同字面）',
      );
    });

    testWidgets('今天与历史日期都可打卡 / 撤销；连续天数如实重算', (
      tester,
    ) async {
      final store = FakeRawStore();
      coreNow = () => DateTime(2026, 12, 7, 9);
      addTearDown(() => coreNow = DateTime.now);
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
      await tester.tap(find.text('新增习惯'));
      await _settle(tester);
      await _enterAt(tester, 0, '跑步');
      await tester.tap(find.byKey(const Key('dc-form-save')));
      await _settle(tester);
      // 建立习惯的日期是 7 日；随后进入下一天，昨天才成为可补卡的历史日。
      coreNow = () => DateTime(2026, 12, 8, 9);

      // 列表：今天未打卡 + 当前连续 0 天。
      expect(find.text('今天未打卡 · 当前连续 0 天'), findsOneWidget);
      await tester.tap(find.text('跑步'));
      await _settle(tester);

      // 详情动作：今天打卡 / 改名（顶栏）/ 删除（§4.6；打卡是主操作、有文字）。
      // ⚠️ dc-habit 镜头：两钮同排渲染、checkedToday 互斥——未打时「撤销」
      //   置灰在场、可点的「今天打卡」唯一。
      expect(find.text('改名'), findsOneWidget);
      // ⚠️ dc 镜头动作随内容滚动且滚动列表**懒建**（视野外不进树）→
      //   断言跟随版式自上而下逐段滚到位再做。
      final scrollable = find
          .descendant(
            of: find.byType(ModuleDetailPage),
            matching: find.byType(Scrollable),
          )
          .first;

      // 历史日历：可操作日期可补打卡 / 撤销，创建前与未来日期不可操作。
      await tester.scrollUntilVisible(
        find.text('打卡历史'),
        200,
        scrollable: scrollable,
      );
      await _settle(tester);
      expect(find.text('打卡历史'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('点击创建日至今天的日期可补打卡或撤销，未来日期不可操作。'),
        200,
        scrollable: scrollable,
      );
      await _settle(tester);
      expect(find.text('点击创建日至今天的日期可补打卡或撤销，未来日期不可操作。'), findsOneWidget);
      final todayKey = habitTodayKey();
      final todayDate = DateTime.parse(todayKey);
      final yesterdayKey = DateTime(
        todayDate.year,
        todayDate.month,
        todayDate.day - 1,
      );
      final yesterday = '${yesterdayKey.year.toString().padLeft(4, '0')}-'
          '${yesterdayKey.month.toString().padLeft(2, '0')}-'
          '${yesterdayKey.day.toString().padLeft(2, '0')}';
      final yesterdayCell = find.byKey(
        ValueKey<String>('habit-calendar-$yesterday'),
      );
      await tester.ensureVisible(yesterdayCell);
      await tester.tap(yesterdayCell);
      await _settle(tester);
      expect(find.text('已补打 $yesterday 的卡。'), findsOneWidget);
      expect(
        (await session.service.habitsStore.loadState()).checkins.map((c) => c.dateKey),
        contains(yesterday),
        reason: '历史日期点击后真正落库',
      );
      expect(find.text('1 天'), findsOneWidget, reason: '历史补卡后详情连续天数实时重算');
      await tester.ensureVisible(yesterdayCell);
      await tester.tap(yesterdayCell);
      await _settle(tester);
      expect(find.text('已撤销 $yesterday 的打卡。'), findsOneWidget);
      expect(
        (await session.service.habitsStore.loadState()).checkins,
        isEmpty,
        reason: '撤销历史日期后移除对应打卡记录',
      );
      expect(find.text('0 天'), findsOneWidget, reason: '撤销历史打卡后连续天数回落');

      // 动作区（日历之下）→ 滚到再断言。
      await tester.scrollUntilVisible(
        find.text('今天打卡'),
        200,
        scrollable: scrollable,
      );
      await _settle(tester);
      expect(find.text('今天打卡'), findsOneWidget);
      expect(find.text('删除'), findsOneWidget);

      // 打卡 → 「今天已打卡。」+「撤销今天打卡」转可用（另一端置灰）。
      // ⚠️ 落库重算会让详情滚回顶部 → 动作区又回到视野下方，往下滚到位。
      await tester.tap(find.text('今天打卡'));
      await _settle(tester);
      expect(find.text('今天已打卡。'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('撤销今天打卡'),
        200,
        scrollable: scrollable,
      );
      await _settle(tester);
      expect(find.text('撤销今天打卡'), findsOneWidget);
      // 连续字段在版式顶部 → 滚回去断言。
      await tester.scrollUntilVisible(
        find.text('1 天'),
        -200,
        scrollable: scrollable,
      );
      await _settle(tester);
      expect(find.text('1 天'), findsOneWidget, reason: '打卡后连续 = 1（今天已打从今天向前数）');

      // 撤销 → 如实说明；连续回 0；当天可再打（仍唯一）。
      await tester.scrollUntilVisible(
        find.text('撤销今天打卡'),
        200,
        scrollable: scrollable,
      );
      await _settle(tester);
      await tester.tap(find.text('撤销今天打卡'));
      await _settle(tester);
      expect(find.text('已撤销今天打卡。'), findsOneWidget);
      // ⚠️ 撤销重算又滚回顶部 → 再往下滚到动作区断言「今天打卡」回来了。
      await tester.scrollUntilVisible(
        find.text('今天打卡'),
        200,
        scrollable: scrollable,
      );
      await _settle(tester);
      expect(find.text('今天打卡'), findsOneWidget, reason: '撤销后可再打（当天仍唯一）');
      await tester.scrollUntilVisible(
        find.text('0 天'),
        -200,
        scrollable: scrollable,
      );
      await _settle(tester);
      expect(find.text('0 天'), findsOneWidget, reason: '撤销今天后连续重算为 0');
    });

    testWidgets('删除强确认：标题=对象名、范围=全部打卡记录、取消零变更（HABIT-AC-05）', (tester) async {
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
      await tester.tap(find.text('新增习惯'));
      await _settle(tester);
      await _enterAt(tester, 0, '跑步');
      await tester.tap(find.byKey(const Key('dc-form-save')));
      await _settle(tester);
      await tester.tap(find.text('跑步'));
      await _settle(tester);

      // 打卡一次 → 范围文案要如实写「1 条」（先滚到动作区）。
      final scrollable = find
          .descendant(
            of: find.byType(ModuleDetailPage),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('今天打卡'),
        200,
        scrollable: scrollable,
      );
      await _settle(tester);
      await tester.tap(find.text('今天打卡'));
      await _settle(tester);
      await tester.scrollUntilVisible(
        find.text('删除'),
        200,
        scrollable: scrollable,
      );
      await _settle(tester);
      await tester.tap(find.text('删除'));
      await _settle(tester);

      expect(find.text('删除「跑步」？'), findsOneWidget, reason: '强确认标题 = 对象名');
      expect(
        find.text('将删除习惯「跑步」及其全部打卡记录（1 条）。'),
        findsOneWidget,
        reason: '范围如实 = 该习惯及全部打卡（HABIT-AC-05 / §2.5）',
      );
      expect(find.text('打卡历史无法恢复；其他习惯不受影响。'), findsOneWidget);
      expect(find.text('此操作不可撤销。'), findsOneWidget);
      expect(find.text('删除这个习惯'), findsOneWidget, reason: '危险按钮写明对象');

      // 取消 → 零变更（详情页仍在；dc-habit 字段集已无「名称」行 →
      // 详情里只有标题一处「跑步」）。
      await tester.tap(find.text('取消'));
      await _settle(tester);
      // ⚠️ 懒建列表：滚到底后标题不在树里 → 滚回顶部断言（下方再滚回删除钮）。
      await tester.scrollUntilVisible(
        find.text('跑步'),
        -200,
        scrollable: scrollable,
      );
      await _settle(tester);
      expect(find.text('跑步'), findsOneWidget, reason: '取消后习惯还在（详情标题）');

      // 确认 → 删除成功，回合法空列表。
      await tester.scrollUntilVisible(
        find.text('删除'),
        200,
        scrollable: scrollable,
      );
      await _settle(tester);
      await tester.tap(find.text('删除'));
      await _settle(tester);
      await tester.tap(find.text('删除这个习惯'));
      await _settle(tester);
      expect(find.text('跑步'), findsNothing);
      expect(find.text('还没有习惯。'), findsOneWidget, reason: '回到合法列表');
    });
  });

  group('待办 · 数据中心手动删除（Android 增量 · AUX-AC-24 / §4.3）', () {
    testWidgets('删除强确认：文案=对象名 + 提醒取消 + 不删下一期/历史；取消零变更', (tester) async {
      final store = FakeRawStore();
      final session = await _buildSession(store);
      // 造数走**真实命令层**（与聊天同一条落库通道；v2 schema 完整）。
      // ⚠️ 无日期待办落在「今天」分段（列表默认分段）→ 详情 / 删除可达。
      final created = await TodoCommands(session.service.todoStore)
          .add(title: '交周报', dueISO: '');
      expect(created.ok, true, reason: '造数成功（命令层直接落库）');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(session)],
          child: const MaterialApp(
            home: ModuleListPage(module: DataCenterModule.todo),
          ),
        ),
      );
      await _settle(tester);
      expect(find.text('交周报'), findsOneWidget);
      await tester.tap(find.text('交周报'));
      await _settle(tester);

      // §4.3 矩阵：未完成待办可编辑、可完成、可删（不强加归档状态）。
      // 「编辑」在顶栏（dc 镜头）；完成 / 删除随内容滚动且懒建 → 逐一滚到。
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text('编辑')),
        findsOneWidget,
      );
      final scrollable = find
          .descendant(
            of: find.byType(ModuleDetailPage),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('完成'),
        200,
        scrollable: scrollable,
      );
      await _settle(tester);
      expect(find.text('完成'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('删除'),
        200,
        scrollable: scrollable,
      );
      await _settle(tester);
      expect(find.text('删除'), findsOneWidget);

      await tester.tap(find.text('删除'));
      await _settle(tester);
      expect(find.text('删除「交周报」？'), findsOneWidget, reason: '强确认标题 = 对象名');
      expect(
        find.text('将删除待办「交周报」，它的提醒安排一并取消。'),
        findsOneWidget,
        reason: '范围写明提醒一并取消',
      );
      expect(
        find.text('不影响其他待办；重复任务生成的下一期与历史记录不会被删除。'),
        findsOneWidget,
        reason: '不扩删下一期 / 历史（U13 / PRO-AC-41）',
      );
      expect(find.text('此操作不可撤销。'), findsOneWidget);
      expect(find.text('删除这条待办'), findsOneWidget, reason: '危险按钮写明对象');

      // 取消 → 零变更。
      await tester.tap(find.text('取消'));
      await _settle(tester);
      // ⚠️ 懒建列表：滚到底后标题不在树里 → 滚回顶部断言。
      await tester.scrollUntilVisible(
        find.text('交周报'),
        -200,
        scrollable: scrollable,
      );
      await _settle(tester);
      expect(find.text('交周报'), findsOneWidget, reason: '取消后待办还在');

      // 确认 → 删除，回合法空列表。
      await tester.scrollUntilVisible(
        find.text('删除'),
        200,
        scrollable: scrollable,
      );
      await _settle(tester);
      await tester.tap(find.text('删除'));
      await _settle(tester);
      await tester.tap(find.text('删除这条待办'));
      await _settle(tester);
      expect(find.text('交周报'), findsNothing);
      expect(find.text('还没有待办'), findsOneWidget, reason: '回到合法列表');
    });
  });

  group('两入口同因失败（AUX-AC-31）：对话工具与数据中心表单逐字同文案', () {
    test('对话入口：notes.add 标题超 51 码点 → 失败卡原因 = 命令层码表文案', () async {
      final services = buildDefaultToolServices();
      final executor = ToolExecutor(
        registry: buildDefaultToolRegistry(),
        ledger: ExecutionLedger(),
      );
      final result = await executor.execute(
        ToolInvocation(
          toolId: 'notes.add',
          args: <String, Object>{'title': '字' * 51, 'body': '正文内容'},
          ctx: ToolContext(
            services: services,
            today: '2026-11-26',
            now: DateTime(2026, 11, 26, 9),
            messageId: 'm1',
          ),
          scope: ExecutionScope.message('m1'),
        ),
      );
      expect(result.status, ToolStatus.failed, reason: '超限整次拒绝（不静默裁剪）');
      expect(
        result.card.failureReason,
        notesReasonText(errNoteTitleTooLong),
        reason: '对话失败卡原因 = dc_writes 码表逐字一致',
      );
    });

    test('对话入口：habit.add 名称超 31 码点 → 失败卡原因 = 命令层码表文案', () async {
      final services = buildDefaultToolServices();
      final executor = ToolExecutor(
        registry: buildDefaultToolRegistry(),
        ledger: ExecutionLedger(),
      );
      final result = await executor.execute(
        ToolInvocation(
          toolId: 'habit.add',
          args: <String, Object>{'name': '跑' * 31},
          ctx: ToolContext(
            services: services,
            today: '2026-11-26',
            now: DateTime(2026, 11, 26, 9),
            messageId: 'm2',
          ),
          scope: ExecutionScope.message('m2'),
        ),
      );
      expect(result.status, ToolStatus.failed);
      expect(
        result.card.failureReason,
        '习惯名称最多 30 个字，这条没有写入。',
        reason: '与表单就地文案同一码表（habitsReasonText 同字面）',
      );
      expect(result.card.failureReason, habitsReasonText(errHabitNameTooLong));
    });

    testWidgets('数据中心表单入口：同输入 → 就地文案与对话失败卡逐字一致', (tester) async {
      final store = FakeRawStore();
      final session = await _buildSession(store);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(session)],
          child: const MaterialApp(
            home: ModuleListPage(module: DataCenterModule.notes),
          ),
        ),
      );
      await _settle(tester);
      await tester.tap(find.text('新增笔记'));
      await _settle(tester);

      // 同一非法输入（51 码点标题）。
      await _enterAt(tester, 0, '字' * 51);
      await _enterAt(tester, 1, '正文内容');
      await tester.tap(find.byKey(const Key('dc-form-save')));
      await _settle(tester);

      // ⚠️ AUX-AC-31：表单就地文案 = 对话工具失败卡原因（同码表，两入口同因）。
      expect(find.text(notesReasonText(errNoteTitleTooLong)), findsOneWidget);
    });
  });

  group('表单脏稿返回保护（§4.4 / 原型措辞）', () {
    testWidgets('保存期间返回不会误报放弃草稿，输入冻结，写失败后可继续编辑', (tester) async {
      final store = _PausedNotesStore();
      final session = await _buildSession(store);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(session)],
          child: const MaterialApp(
            home: ModuleListPage(module: DataCenterModule.notes),
          ),
        ),
      );
      await _settle(tester);
      await tester.tap(find.text('新增笔记'));
      await _settle(tester);
      await _enterAt(tester, 1, '保存期间保留这段输入');
      final gate = Completer<void>();
      store.gate = gate;
      store.failWriteKeys.add(NotesStore.notesKey);
      addTearDown(() {
        if (!gate.isCompleted) gate.complete();
      });

      await tester.tap(find.byKey(const Key('dc-form-save')));
      await tester.pump();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('放弃本次修改？'), findsNothing);
      expect(find.byType(ModuleFormPage), findsOneWidget);
      final body = tester.widget<TextField>(find.byType(TextField).at(1));
      expect(body.enabled == false || body.readOnly, isTrue);
      expect(body.controller!.text, '保存期间保留这段输入');

      gate.complete();
      await _settle(tester);
      final editable = tester.widget<TextField>(find.byType(TextField).at(1));
      expect(editable.enabled, isNot(false));
      expect(editable.readOnly, isFalse);
      expect(editable.controller!.text, '保存期间保留这段输入');
      expect((await session.service.notesStore.loadState()).notes, isEmpty);

      store.failWriteKeys.clear();
      await tester.tap(find.byKey(const Key('dc-form-save')));
      await _settle(tester);
      expect(find.byType(ModuleFormPage), findsNothing);
      expect(
        (await session.service.notesStore.loadState()).notes,
        hasLength(1),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('有未保存修改 → 「继续编辑 / 放弃本次修改」；继续保留草稿，放弃不落盘', (tester) async {
      final store = FakeRawStore();
      final session = await _buildSession(store);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(session)],
          child: const MaterialApp(
            home: ModuleListPage(module: DataCenterModule.notes),
          ),
        ),
      );
      await _settle(tester);
      await tester.tap(find.text('新增笔记'));
      await _settle(tester);

      // 输入未保存 → 返回触发保护。
      await _enterAt(tester, 1, '还没写完的笔记');
      await tester.pageBack();
      await _settle(tester);
      expect(find.text('放弃本次修改？'), findsOneWidget);
      expect(find.text('未保存内容只在本页保留，不会自动提交。'), findsOneWidget);
      expect(find.text('继续编辑'), findsOneWidget);
      expect(find.text('放弃本次修改'), findsOneWidget);

      // 继续编辑 → 草稿保留。
      await tester.tap(find.text('继续编辑'));
      await _settle(tester);
      final bodyField = tester.widget<TextField>(find.byType(TextField).at(1));
      expect(bodyField.controller!.text, '还没写完的笔记', reason: '继续编辑保留当前草稿');

      // 再返回 → 放弃 → 回列表且不落盘。
      await tester.pageBack();
      await _settle(tester);
      await tester.tap(find.text('放弃本次修改'));
      await _settle(tester);
      expect(find.text('还没有笔记。'), findsOneWidget, reason: '放弃后不落盘');
    });

    testWidgets('无修改返回 → 直接退出，不打扰（§4.4）', (tester) async {
      final store = FakeRawStore();
      final session = await _buildSession(store);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageSessionProvider.overrideWithValue(session)],
          child: const MaterialApp(
            home: ModuleListPage(module: DataCenterModule.notes),
          ),
        ),
      );
      await _settle(tester);
      await tester.tap(find.text('新增笔记'));
      await _settle(tester);
      expect(find.text('放弃本次修改？'), findsNothing);

      await tester.pageBack();
      await _settle(tester);
      expect(find.text('放弃本次修改？'), findsNothing, reason: '无修改直接退出，不弹保护框');
      expect(find.text('还没有笔记。'), findsOneWidget, reason: '已回到列表');
    });
  });
}
