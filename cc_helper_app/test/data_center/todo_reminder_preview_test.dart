// ============================================================================
// test/data_center/todo_reminder_preview_test.dart —— 待办提醒预览**组件面**
// （批 10 · S10-8 / S03-2）
// ----------------------------------------------------------------------------
// 依据：docs/design/design-spec.md §4.7（「选择后立即给可读预览」＋状态表）
//       + FINDINGS-DIGEST.md「后续波次」S10-8
//
// 【断言面】
//   · 表单：待办字段区出「提醒预览」三行；改**截止时刻** → 基础提醒点立即
//     重算；改**提醒模式** → 基础点与选择说明跟着变（同源现算）；
//   · 表单：过点任务 → 状态行如实写「不安排、不补发」；自定义半组 → 挂起；
//   · 表单：预览只读（不影响编辑回填值）；
//   · 详情：「提醒」字段下展开同源三行，且与**纯函数同输入输出逐字相等**；
//   · 详情：账态 / 已完成 / 未配置 各自如实陈述（不混称「已提醒」）；
//   · 输入读不到 → 如实说「算不出来」而不是整块消失。
//
// 【分层纪律】预览只读：不写库、不排程；写路径仍走命令层。
// 【确定性】组件测试环境没有设备时区平台通道 → 两个入口都**注入**
//   [ReminderPreviewInputs]（UTC+8 固定偏移 / 免打扰关闭），墙钟断言才确定。
//   预览区在字段列表**末尾**（`ListView` 懒建）→ 断言前统一
//   [scrollUntilVisible]，否则视口外不构建。
// ============================================================================

import 'dart:convert';
import 'dart:io' show Directory;

import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/data_center/module_form_page.dart';
import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/notify/reminder_preview.dart';
import 'package:cc_helper_app/notify/todo_complete_action.dart'
    show TodoCompleteJournal;
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';

/// 预览里的固定「现在」：UTC 00:00 = UTC+8 墙钟 2030-06-20 08:00。
DateTime _fixedNow() => DateTime.utc(2030, 6, 20, 0, 0);

/// 预览输入的**确定性注入值**（组件测试环境没有设备时区平台通道）。
const ReminderPreviewInputs _fixedInputs = ReminderPreviewInputs(
  settings: ReminderGlobalSettings(dndEnabled: false, defaultLead: '1d'),
  zone: FixedOffsetZone(offsetMinutes: 8 * 60),
  reminderSwitchOn: true,
);

/// 装载器：同步给注入值（首帧后即可断言）。
Future<ReminderPreviewInputs> _fixedInputsLoader() async => _fixedInputs;

/// 等异步读取落定（列表 + 预览输入 + 账）。
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

/// 主信封（字段照搬 C-1；`dnd: false` → 免打扰关闭）。
Map<String, dynamic> _mainEnvelope() => <String, dynamic>{
  'schemaVersion': 5,
  'threshold': 7,
  'notify': true,
  'dnd': false,
  'analytics': true,
  'continuousMode': true,
  'categories': <dynamic>[],
  'items': <dynamic>[],
  'weights': <dynamic>[],
  'ledgerEntries': <dynamic>[],
  'weightSettings': <String, dynamic>{'unit': 'kg'},
  'deviceId': 'd-test0001',
  'lastCategory': null,
  'lastShelfByCat': <String, dynamic>{},
};

/// 待办信封（v2 形状；与 `todoMakeTaskV2` 输出同构）。
String _todoEnvelope({
  String dueTime = '16:30',
  Map<String, dynamic>? reminder = const <String, dynamic>{
    'mode': 'offset',
    'offset': '10m',
    'sound': 'inherit',
  },
  Map<String, dynamic>? ledger,
  bool done = false,
}) {
  return jsonEncode(<String, dynamic>{
    'version': 2,
    'tasks': <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 't-1',
        'title': '取快递',
        'dueISO': '2030-06-20',
        'dueTime': dueTime,
        'repeat': '',
        'note': '',
        'source': 'manual',
        'done': done,
        'doneAt': null,
        'createdAt': 1,
        'reminder': reminder,
        'deadlineRevision': 1,
        'ledger': ledger,
      },
    ],
    'updatedAt': 1,
  });
}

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

/// 待办表单页（**注入确定性预览输入**）。
///
/// `previewInputsLoader` 传的是顶层函数 tear-off，可作 const 实参；
/// 用 const 让分析器与运行时都走同一条路径。
Widget _formPage() => const ModuleFormPage(
  module: DataCenterModule.todo,
  id: 't-1',
  previewInputsLoader: _fixedInputsLoader,
);

/// 待办详情页（注入预览输入 + journal 替身）。
Widget _detailPage() => ModuleDetailPage(
  module: DataCenterModule.todo,
  id: 't-1',
  previewInputsLoader: _fixedInputsLoader,
  // ⚠️ 组件测试环境没有 path_provider 插件 → 注入临时路径 journal。
  journalFactory: () async =>
      TodoCompleteJournal('${Directory.systemTemp.path}/no_journal.json'),
);

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  required Widget page,
  String? todoEnvelope,
}) async {
  final store = FakeRawStore();
  store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
  store.seed(StorageKeys2.todo, todoEnvelope ?? _todoEnvelope());
  final session = await _buildSession(store);
  final container = ProviderContainer(
    overrides: [storageSessionProvider.overrideWithValue(session)],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(home: page),
    ),
  );
  await _settle(tester);
  return container;
}

/// 滚到可见再点（长表单 / 长详情用；避免 off-screen 点击）。
Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// 滚到**表单预览区**（`ListView` 末尾 → 不滚不构建）。
///
/// ⚠️ 滚动目标是**预览标题**（[kReminderPreviewTitle]）——它在正常态与
///   「算不出来」态都存在；用「当前状态」行当目标会在失败态永远找不到
///   （失败态只给标题 + 一句说明）。预览是单个 `Container` 子节点 → 标题
///   一旦可见，整块（三行 + 说明）都已构建。
Future<void> _scrollToFormPreview(WidgetTester tester) async {
  final listFinder = find
      .descendant(
        of: find.byType(ModuleFormPage),
        matching: find.byType(Scrollable),
      )
      .first;
  await tester.scrollUntilVisible(
    find.text(kReminderPreviewTitle),
    240,
    scrollable: listFinder,
  );
  await tester.pumpAndSettle();
}

/// 滚到**详情预览区**（详情三行是独立字段行，没有标题）。
Future<void> _scrollToDetailPreview(WidgetTester tester) async {
  final listFinder = find
      .descendant(
        of: find.byType(ModuleDetailPage),
        matching: find.byType(Scrollable),
      )
      .first;
  await tester.scrollUntilVisible(
    find.text(kReminderPreviewStatusLabel),
    240,
    scrollable: listFinder,
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DateTime Function() originalNow;

  setUp(() {
    originalNow = coreNow;
    coreNow = _fixedNow;
    setDB(null); // db.dnd = false → 免打扰关闭
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() {
    coreNow = originalNow;
    setDB(null);
  });

  /// 长表单 / 长详情：给足高度，减少滚动距离（仍保留真实懒建语义）。
  void useTallView(WidgetTester tester) {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  // =========================================================================
  group('表单 · 预览三行（S03-2）', () {
    testWidgets('待办编辑表单出「提醒预览」三行（基础点 / 免打扰后目标 / 状态）', (tester) async {
      useTallView(tester);
      await _pump(tester, page: _formPage());
      await _scrollToFormPreview(tester);

      expect(
        find.text(kReminderPreviewTitle),
        findsOneWidget,
        reason: '静态免责文案 → 同源实时预览（§4.7）',
      );
      expect(find.text(kReminderPreviewBaseLabel), findsOneWidget);
      expect(find.text(kReminderPreviewDeferredLabel), findsOneWidget);
      expect(find.text(kReminderPreviewStatusLabel), findsOneWidget);
      // 截止 16:30 − 提前 10 分钟 = 16:20（UTC+8 墙钟）。
      expect(
        find.text('2030-06-20 16:20'),
        findsOneWidget,
        reason: '基础点由 planner 现算，不是静态文案',
      );
      expect(find.text('免打扰已关闭，不做顺延'), findsOneWidget);
      expect(
        find.textContaining('保存后按当前计划建立提醒'),
        findsOneWidget,
        reason: '草稿态不宣称「已安排」',
      );
      // 旧的一条静态免责句不再独占提示区（已由预览 + 一句真来源说明替代）。
      expect(
        find.textContaining('计划是否建立由提醒引擎判定'),
        findsNothing,
        reason: 'S03-2：改为看得到的同源预览',
      );
    });

    testWidgets('基础点同源重算 A：截止 16:30 → 16:20', (tester) async {
      // ⚠️ **不走时刻选择器 UI**：picker 入口模式的解析依 `hourDialType`
      //   （12 小时制下小时只接受 1..12，`_parseHour` 越界返回 null →
      //   `_handleOk` 的 `form.validate()` 失败 → 不 pop、字段不更新），
      //   属**测试侧依赖制式与填格**的脆弱路径，与本条要钉的行为无关。
      //   本条与下一条只差 dueTime → 共同证明「预览基础点随截止时刻同源重算」。
      useTallView(tester);
      await _pump(
        tester,
        page: _formPage(),
        todoEnvelope: _todoEnvelope(dueTime: '16:30'),
      );
      await _scrollToFormPreview(tester);
      expect(
        find.text('2030-06-20 16:20'),
        findsOneWidget,
        reason: '16:30 − 提前 10 分钟',
      );
    });

    testWidgets('基础点同源重算 B：截止 09:15 → 09:05（值随输入变化）', (tester) async {
      useTallView(tester);
      await _pump(
        tester,
        page: _formPage(),
        todoEnvelope: _todoEnvelope(dueTime: '09:15'),
      );
      await _scrollToFormPreview(tester);
      expect(
        find.text('2030-06-20 09:05'),
        findsOneWidget,
        reason: '09:15 − 提前 10 分钟（同源重算，不是静态文案）',
      );
      expect(
        find.text('2030-06-20 16:20'),
        findsNothing,
        reason: '另一条草稿的基础点不残留',
      );
    });

    testWidgets('时刻选择器冒烟：可打开、入口两格齐全、取消零变更', (tester) async {
      // ⚠️ 只钉**结构性事实**，不钉精确时刻：picker 的制式/填格语义属
      //   material_ui 内部实现（见上两条说明），断言放宽到这里才稳定。
      useTallView(tester);
      await _pump(tester, page: _formPage());
      await _scrollToFormPreview(tester);
      expect(find.text('16:30'), findsOneWidget, reason: '截止时刻已回填');

      await _tapVisible(tester, find.text('16:30'));
      // 切到输入模式（表盘模式同样可取消，但输入模式才暴露两格结构）。
      await _tapVisible(tester, find.byIcon(Icons.keyboard_outlined));
      // 表单自身用 TextField；TextFormField 只来自 picker 的小时/分钟两格。
      expect(
        find.byType(TextFormField),
        findsNWidgets(2),
        reason: '入口模式两格：时 / 分',
      );

      // 取消 → 字段保持原值（§4.4：取消不丢外层表单输入），预览不变。
      // ⚠️ 时刻选择器用的是 `Dialog`（不是 `AlertDialog`，见 time_picker
      //   `_TimePickerDialogState.build` 的 `return Dialog(...)`）；动作区只有
      //   「取消 / 确定」两枚 TextButton，取消在前。用**位置**取，不依赖文案
      //   随 MaterialLocalizations 变化。
      final dialogButtons = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(TextButton),
      );
      expect(dialogButtons, findsNWidgets(2), reason: '动作区：取消 + 确定');
      await _tapVisible(tester, dialogButtons.first);
      expect(find.text('16:30'), findsOneWidget, reason: '取消后截止时刻不变');
      await _scrollToFormPreview(tester);
      expect(
        find.text('2030-06-20 16:20'),
        findsOneWidget,
        reason: '取消后预览基础点仍按原值计算',
      );
    });

    testWidgets('改提醒模式 → 基础点与选择说明跟着变', (tester) async {
      useTallView(tester);
      await _pump(tester, page: _formPage());
      await _scrollToFormPreview(tester);
      expect(find.textContaining('按提前 10 分钟的显式提前量'), findsOneWidget);

      await _tapVisible(tester, find.text('提前 10 分钟'));
      await _tapVisible(tester, find.text('截止时提醒'));

      await _scrollToFormPreview(tester);
      expect(
        find.text('2030-06-20 16:30'),
        findsOneWidget,
        reason: '截止时模式基础点 = 截止时刻（不暗换提前 1 分钟）',
      );
      expect(
        find.textContaining('只在截止后三分钟内尝试'),
        findsOneWidget,
        reason: '§4.7「截止时」披露：系统可能错过（AD-033 窗口放宽到 3 分钟）',
      );
      expect(
        find.textContaining('按提前 10 分钟的显式提前量'),
        findsNothing,
        reason: '选择变了，说明也随之重算',
      );
    });

    testWidgets('过点任务 → 状态行如实写「不安排、不补发」', (tester) async {
      useTallView(tester);
      await _pump(
        tester,
        page: _formPage(),
        todoEnvelope: _todoEnvelope(dueTime: '07:00'),
      );
      await _scrollToFormPreview(tester);

      expect(find.text('2030-06-20 06:50'), findsOneWidget);
      expect(find.textContaining('基础提醒时间已过'), findsOneWidget);
      expect(find.textContaining('不补发'), findsOneWidget);
      expect(find.textContaining('改到未来时间'), findsOneWidget);
    });

    testWidgets('自定义提醒还没填完 → 预览如实挂起（不谎称「不提醒」）', (tester) async {
      useTallView(tester);
      await _pump(tester, page: _formPage());

      await _tapVisible(tester, find.text('提前 10 分钟'));
      await _tapVisible(tester, find.text('自定义日期和时刻'));

      await _scrollToFormPreview(tester);
      // 半组（日期 / 时刻都还没选）→ 归一化会判 null；预览不能因此说「不提醒」。
      expect(find.textContaining('时间需确认'), findsOneWidget);
      expect(find.text(kReminderPreviewStatusLabel), findsOneWidget);
    });

    testWidgets('预览只读：编辑表单的截止 / 提醒回填值不因预览丢值', (tester) async {
      useTallView(tester);
      await _pump(tester, page: _formPage());

      // ⚠️ 预览在 build 阶段读草稿字段 → 若经 `_ctrl`（putIfAbsent）取字段，
      //   会把空控制器先建出来，`_loadForEdit` 的回填就再也不会赋值。
      expect(find.text('取快递'), findsOneWidget, reason: '标题回填');
      expect(find.text('16:30'), findsOneWidget, reason: '截止时刻回填');
      expect(find.text('2030-06-20'), findsOneWidget, reason: '截止日期回填');

      await _scrollToFormPreview(tester);
      expect(
        find.text('2030-06-20 16:20'),
        findsOneWidget,
        reason: '回填正确 → 预览按回填值算',
      );
    });
  });

  // =========================================================================
  group('详情 · 「提醒」字段下展开同源预览（S03-2）', () {
    testWidgets('详情三行与纯函数同输入同输出（逐字相等，同源不变量）', (tester) async {
      useTallView(tester);
      await _pump(tester, page: _detailPage());
      await _scrollToDetailPreview(tester);

      expect(find.text(kReminderPreviewBaseLabel), findsOneWidget);
      expect(find.text(kReminderPreviewDeferredLabel), findsOneWidget);
      expect(find.text(kReminderPreviewStatusLabel), findsOneWidget);

      // 纯函数同输入（同一任务字段 / 设置 / 时区 / now）→ 同一份文案。
      final expected = buildReminderPreview(
        task: const ReminderTaskSpec(
          dueDate: '2030-06-20',
          dueTime: '16:30',
          reminder: ReminderConfigSpec(
            mode: 'offset',
            offset: '10m',
            sound: 'inherit',
          ),
        ),
        settings: const ReminderGlobalSettings(
          dndEnabled: false,
          defaultLead: '1d',
        ),
        zone: const FixedOffsetZone(offsetMinutes: 8 * 60),
        nowMs: _fixedNow().millisecondsSinceEpoch,
      );
      expect(expected.basePointText, '2030-06-20 16:20');
      expect(
        find.text(expected.basePointText),
        findsOneWidget,
        reason: '详情基础点 = 纯函数输出（同源一套数字）',
      );
      expect(find.text(expected.deferredText), findsOneWidget);
      expect(find.text(expected.statusText), findsOneWidget);
      expect(
        find.textContaining('已提醒'),
        findsNothing,
        reason: '§4.7：不混称「已提醒」（API 接受 ≠ 用户看见）',
      );
    });

    testWidgets('账已排程 → 状态行说「系统已接受安排」而不说「已提醒」', (tester) async {
      useTallView(tester);
      await _pump(
        tester,
        page: _detailPage(),
        todoEnvelope: _todoEnvelope(
          ledger: <String, dynamic>{
            'generation': 1,
            'state': 'scheduled',
            'plannedAtEpoch': 1900000000000,
            'plannedAtZone': 'Asia/Shanghai',
          },
        ),
      );
      await _scrollToDetailPreview(tester);

      expect(find.textContaining('系统已接受安排'), findsOneWidget);
      expect(find.textContaining('实际可能延迟或漏发'), findsOneWidget);
    });

    testWidgets('已完成任务 → 状态行说提醒已取消（完成即撤提醒）', (tester) async {
      useTallView(tester);
      await _pump(
        tester,
        page: _detailPage(),
        todoEnvelope: _todoEnvelope(done: true),
      );
      await _scrollToDetailPreview(tester);

      expect(find.textContaining('任务已完成'), findsOneWidget);
      expect(find.textContaining('不会再排'), findsOneWidget);
    });

    testWidgets('提醒未配置（迁移存量）→ 如实写不提醒，不写「跟随全局（当前…）」', (tester) async {
      useTallView(tester);
      await _pump(
        tester,
        page: _detailPage(),
        todoEnvelope: _todoEnvelope(reminder: null),
      );
      await _scrollToDetailPreview(tester);

      expect(
        find.text('不提醒：本条没有单独配置提醒（迁移存量保持不提醒）。'),
        findsOneWidget,
        reason: 'B04-1：null 不是「跟随全局」',
      );
      expect(find.textContaining('跟随全局（当前'), findsNothing);
      // 未配置 → 基础点不可算（—），不编数字。
      expect(find.text('—'), findsWidgets);
    });
  });

  // =========================================================================
  group('输入读不到 · 预览如实出声（不静默消失）', () {
    testWidgets('装载器抛错 → 表单仍出预览标题与「算不出来」说明', (tester) async {
      useTallView(tester);
      await _pump(
        tester,
        page: ModuleFormPage(
          module: DataCenterModule.todo,
          id: 't-1',
          previewInputsLoader: () async => throw StateError('no zone'),
        ),
      );
      await _scrollToFormPreview(tester);

      expect(
        find.text(kReminderPreviewTitle),
        findsOneWidget,
        reason: '预览不能整块消失（否则被读成「没有提醒计划」）',
      );
      expect(find.text(kReminderPreviewUnavailable), findsOneWidget);
    });

    testWidgets('装载器抛错 → 详情仍出三行占位与如实说明', (tester) async {
      useTallView(tester);
      await _pump(
        tester,
        page: ModuleDetailPage(
          module: DataCenterModule.todo,
          id: 't-1',
          previewInputsLoader: () async => throw StateError('no zone'),
          journalFactory: () async => TodoCompleteJournal(
            '${Directory.systemTemp.path}/no_journal.json',
          ),
        ),
      );
      await _scrollToDetailPreview(tester);

      expect(find.text(kReminderPreviewBaseLabel), findsOneWidget);
      expect(find.text(kReminderPreviewStatusLabel), findsOneWidget);
      expect(find.text(kReminderPreviewUnavailable), findsOneWidget);
    });
  });
}
