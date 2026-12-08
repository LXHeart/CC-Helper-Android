// ============================================================================
// integration_test/six_item_device_test.dart —— 「六项体验优化」真机走查
// ----------------------------------------------------------------------------
// 【跑法】由主流程编成独立调试包（包名 com.cchelper.app.widgettest）后直接启动；
//   没有 flutter test 在另一端收结果 → 产物全部写进应用缓存目录
//   `cache/redesign-capture/six-item-device/`，最后一项固定写 `done.json`。
//
// 【依据】用户六条反馈（编号 2~7；站点 id 前缀 item2- … item7-）：
//   2. 模块管理进设置（勾选显示 + 拖动排序）；
//   3. 「日常安排分组」进设置（日程页自身不再有第二个分组控件）；
//   4. 日程页去掉「N 项待处理」与后续提示四句；
//   5. 待办勾选完成不闪（不换骨架屏 / 进度 / 正在读取，不跳回顶部）；
//   6. 对话卡片快操作（完成 ↔ 撤销完成；打卡 ↔ 撤销打卡）；
//   7. 习惯列表行内打卡（连续天数随行状态变化）。
//
// 【为什么只写一个 testWidgets】
//   真机上「一个应用实例从头走到尾」——同一份内存会话、同一套轻偏好，
//   六条之间的状态（模块隐藏 / 分组方式 / 习惯打卡）必须连续。整轮给
//   15 分钟超时；每个站点体包在 `context.guard(...)` 里，一站出错只记账，
//   不中断整轮；每站后 `context.checkpoint()` 增量落盘。
//
// 【替身口径】完全沿用 `redesign_capture_support.dart` 的逐页截图装置：
//   `pumpCaptureApp` 的内存 FakeRawStore 会话 + 脚本化 LLM + 假 ASR / 录音 /
//   通知 + 进程内 mock SharedPreferences。**不碰**设备上的真实数据目录、
//   真实偏好、真实网络与系统通知。
//
// 【真机纪律】
//   · 真实时间运行：不推进假时钟，等待一律 `pump` 短间隔轮询；
//   · 打字只走 `context.type` / `context.send`，收键盘走装置已有的 hideKeyboard；
//   · 中间态（拖动进行中、点击后第一帧）用 `captureRoot` + `store.writeBytes`
//     直接落盘，文件名以站点 id 开头。
// ============================================================================
import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/agent/cards.dart' show CardModule, CardPayload;
import 'package:cc_helper_app/agent/domain_models.dart'
    show RecordSource, TodoRecord;
import 'package:cc_helper_app/agent/persisted_data.dart'
    show PersistedTodoRepository;
import 'package:cc_helper_app/ai/llm_client.dart'
    show Done, LlmEvent, TextDelta;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show chatControllerProvider, storageSessionProvider;
import 'package:cc_helper_app/data_center/data_center_controller.dart'
    show todoListProvider;
import 'package:cc_helper_app/data_center/data_center_widgets.dart'
    show DataCenterSkeleton;
import 'package:cc_helper_app/hub/hub_preferences.dart'
    show HubTab, hubPreferencesProvider;
import 'package:cc_helper_app/theme/app_theme.dart' show AppThemeMode;
import 'package:cc_helper_app/today/schedule_grouping_setting.dart'
    show ScheduleGroupingSetting;
import 'package:cc_helper_app/today/schedule_preferences.dart'
    show ScheduleGrouping, scheduleGroupingProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/support/mocks.dart' show toolCallEvents;
import 'redesign_capture_support.dart';

// ─────────────────────────────────────────────────────────────────────────────
// 常量
// ─────────────────────────────────────────────────────────────────────────────

/// 假密钥：只在本机内存里，脚本化 LLM 从不联网。
const String _fakeApiKey = 'sk-six-item-device-fake';

/// 第 4 条要求已从日程页删除的四句文案（任一出现都算回归）。
const List<String> _removedScheduleCopy = <String>[
  '项待处理',
  '从原记录整理',
  '待办包含逾期',
  '习惯只看今天',
];

/// 清单里的逐站摘要（站点 id + 走了什么 + 断言了什么）。
const List<String> _stationSummaries = <String>[
  'item2-manage — 设置 → 我的 CC → 模块管理：九行模块默认顺序、全部勾选；断言默认顺序、无隐藏模块、「设置」行 onChanged 为 null（始终保留且勾选）',
  'item2-manage-hidden — 取消勾选「工具」：断言隐藏集合写入、该行未勾选；随后进 /hub 断言标签栏没有「工具」而其余模块仍在',
  'item2-manage-drag — 按住「日程」手柄向下拖到「待办」：拖动中截一帧（item2-manage-drag-mid.png），松手后断言顺序变化、日程后移、九个模块不丢不重',
  'item2-manage-restored — 点「恢复默认顺序并显示全部」：断言顺序回到默认九项、隐藏集合为空、九行全部恢复勾选、没有保存失败提示',
  'item2-hub-tabs — 回到入口页 /hub：断言标签栏按默认顺序（日程 → 工具）显示，模块全部回来',
  'item3-setting — 设置 → 显示 →「日常安排分组」行与选择面板：断言面板同时提供「按模块分组」「按日期混排」及各自说明',
  'item3-schedule-by-date — 面板选「按日期混排」后进日常安排页：断言日程页没有第二个分组控件（无 ScheduleGroupingSetting / 无分组行文案），并出现「今天 · 日期 · N 项」小标题',
  'item4-schedule-by-module — 按模块分组的日程页：断言保留「到期与逾期待办 / 物品到期 / 今天的习惯」区块，可见文字里没有「项待处理 / 从原记录整理 / 待办包含逾期 / 习惯只看今天」',
  'item4-schedule-by-date — 按日期混排的日程页：断言出现按日期小标题、不再出现模块区块标题，可见文字里同样没有上述四句',
  'item5-todo-before — 造 12 条今天到期的待办并滚到「今天」分段中部：断言列表离开顶部、至少三条今天待办可见',
  'item5-todo-after — 点其中一行勾选：逐帧断言无骨架屏 / 圆形进度 /「正在读取」、列表仍在、滚动位置不变、相邻两行仍在；首帧另存 item5-todo-after-first-frame.png；落定后断言目标行退出「今天」分段、相邻行仍在、不跳回顶部',
  'item6-card-todo — 走真实输入框发送，脚本化模型回 todo.add：断言结果卡快捷操作初始为「当前：未完成」+「完成」',
  'item6-card-todo-done — 点「完成」：断言按钮变「撤销完成」、状态文字变「当前：已完成」（并记录耗时，确认仍在 15 秒窗口内）；截图后再点撤销，断言恢复「当前：未完成」+「完成」',
  'item6-card-habit — 发送 habit.add：断言习惯结果卡快捷操作为「今天未打卡」+「打卡」',
  'item6-card-habit-done — 点「打卡」：断言按钮变「撤销打卡」、状态变「今天已打卡」；截图后点撤销，断言恢复「今天未打卡」+「打卡」',
  'item7-habits — 习惯列表：断言「背 20 个单词」今天未打卡、行尾按钮为「打卡」并记下当前连续天数',
  'item7-habits-done — 点行尾「打卡」：断言按钮变「撤销打卡」、行状态变「今天已打卡」、连续天数 +1',
  'item7-habits-undone — 再点「撤销打卡」：断言按钮恢复「打卡」、行状态回到「今天未打卡」、连续天数回到打卡前',
];

/// 真机上没覆盖到的点（写进清单）。
const List<String> _limitations = <String>[
  '第 6 条没有真等 15 秒撤销窗口：完成→撤销在一次真实往返内做完，超窗置灰由组件测试覆盖。',
  '第 5 条的「读取在途」没有被拉长：内存假存储的写入/重读在一帧内完成，逐帧断言的是「不出现骨架屏/进度/正在读取，列表与滚动位置稳定」，不是在读被阻塞时的稳定。',
  '截图只含 Flutter 图层（根部 RepaintBoundary），不含系统状态栏；真实软键盘只通过 viewInsets 影响版面，键盘本身不入镜。',
  '全部数据、模型、通知都是内存替身：不验证真实写盘、真实 LLM、真实系统通知。',
  '主题切换只走应用三档状态机（浅/深），不改系统设置。',
  '拖动站点只截了拖动中的一帧；松手后的顺序另有浅/深两张。',
];

// ─────────────────────────────────────────────────────────────────────────────
// 小工具
// ─────────────────────────────────────────────────────────────────────────────

/// 按字符串 key 找控件。
Finder _k(String value) => find.byKey(Key(value));

/// 真实时间等待 finder 出现（最多 [seconds] 秒）。
Future<void> _waitFor(
  WidgetTester tester,
  Finder finder, {
  String what = 'finder',
  int seconds = 15,
}) async {
  final deadline = DateTime.now().add(Duration(seconds: seconds));
  while (finder.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  if (finder.evaluate().isEmpty) {
    throw StateError('waitFor: $what 超过 ${seconds}s 仍未出现');
  }
}

/// 真实时间等待条件成立（最多 [seconds] 秒）。
Future<void> _waitUntil(
  WidgetTester tester,
  bool Function() predicate, {
  String what = 'condition',
  int seconds = 15,
}) async {
  final deadline = DateTime.now().add(Duration(seconds: seconds));
  while (!predicate() && DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  if (!predicate()) {
    throw StateError('waitUntil: $what 超过 ${seconds}s 仍未成立');
  }
}

/// 根部截图直接落盘（中间态用；文件名 = `<name>.png`）。
Future<void> _shootFrame(
  CaptureContext ctx,
  String name, {
  bool withText = false,
}) async {
  final png = await captureRoot(ctx.rootKey);
  final size = pngSize(png);
  if (size == null) throw StateError('$name: PNG signature missing');
  await ctx.store.writeBytes('$name.png', png);
  if (withText) {
    final lines = visibleTextLines(ctx.tester);
    await ctx.store.writeText('$name.txt', '${lines.join('\n')}\n');
  }
  ctx.log('frame $name: ${size.width}x${size.height} ${png.length} bytes');
}

/// 主滚动视图的当前偏移（列表页）。
double _scrollOffset(WidgetTester tester, Finder list) {
  final scrollable = find
      .descendant(of: list, matching: find.byType(Scrollable))
      .first;
  return tester.state<ScrollableState>(scrollable).position.pixels;
}

/// 第 4 条：四句被删文案不得以任何形式出现在可见文字里。
void _expectRemovedScheduleCopyAbsent(WidgetTester tester, String step) {
  final lines = visibleTextLines(tester);
  for (final phrase in _removedScheduleCopy) {
    expect(
      find.textContaining(phrase),
      findsNothing,
      reason: '$step：日程页不应再出现「$phrase」',
    );
    expect(
      lines.where((String line) => line.contains(phrase)),
      isEmpty,
      reason: '$step：可见文字抄录里不应出现「$phrase」',
    );
  }
}

/// 打开设置页（等首屏分组出来，再交给调用方滚动）。
Future<void> _openSettings(CaptureContext ctx) async {
  await ctx.resetToRoot();
  await ctx.pushNamed('/settings');
  await _waitFor(ctx.tester, find.text('我的 CC'), what: '设置页首屏');
  await ctx.settle();
}

/// 打开设置页并滚到「日常安排分组」行。
Future<void> _openDisplayScheduleSetting(CaptureContext ctx) async {
  await _openSettings(ctx);
  await ctx.scrollUntilVisible(find.text('日常安排分组'), delta: 300);
  await ctx.settle();
}

/// 打开「设置 → 我的 CC → 模块管理」。
Future<void> _openModuleManagement(CaptureContext ctx) async {
  await _openSettings(ctx);
  await ctx.scrollUntilVisible(find.text('模块管理'), delta: 300);
  await ctx.tapText('模块管理');
  await _waitFor(ctx.tester, _k('hub-module-order-list'), what: '模块管理列表');
  await ctx.settle();
}

/// 从数据中心首页进入某个模块列表。
Future<void> _openDataCenterModule(CaptureContext ctx, String module) async {
  await ctx.resetToRoot();
  await ctx.pushNamed('/data-center');
  await ctx.tapText(module);
}

/// 从根进入日常安排页（独立路由，非入口页内嵌）。
Future<void> _openSchedule(CaptureContext ctx) async {
  await ctx.resetToRoot();
  await ctx.pushNamed('/today');
}

/// 通过应用自己的状态机改日程分组（真实偏好写入，不覆盖 provider）。
Future<void> _setScheduleGrouping(
  CaptureContext ctx,
  ScheduleGrouping grouping,
) async {
  await ctx.container.read(scheduleGroupingProvider.future);
  final saved = await ctx.container
      .read(scheduleGroupingProvider.notifier)
      .setGrouping(grouping);
  if (!saved) {
    throw StateError('日常安排分组没能保存为「${grouping.label}」');
  }
  await ctx.tester.pump(const Duration(milliseconds: 200));
}

/// 发送一条消息，并让脚本化模型回一段工具调用 + 续轮文本。
Future<void> _sendTool(
  CaptureContext ctx, {
  required String text,
  required String callId,
  required String tool,
  required Map<String, Object> args,
  required String reply,
}) async {
  await ctx.send(
    text,
    toolResponse: toolCallEvents(callId, tool, args),
    continuation: <LlmEvent>[TextDelta(reply), const Done()],
  );
  await ctx.tester.pump(const Duration(milliseconds: 200));
}

/// 对话里最后一张带快捷操作的目标模块卡片。
CardPayload _lastQuickCard(CaptureContext ctx, CardModule module) {
  final entries = ctx.container.read(chatControllerProvider).entries;
  for (final entry in entries.reversed) {
    final card = entry.card;
    if (card != null && card.module == module && card.quickRecordId != null) {
      return card;
    }
  }
  throw StateError('对话里没有找到带快捷操作的 $module 卡片');
}

/// 卡片快捷操作所在列（状态文字与按钮同一列）。
Finder _quickColumn(Finder quick) =>
    find.ancestor(of: quick, matching: find.byType(Column)).first;

/// 卡片快捷操作列里的一段文字。
Finder _quickText(Finder quick, String text) =>
    find.descendant(of: _quickColumn(quick), matching: find.text(text));

/// 把对话里的卡片快捷操作滚到可见（消息多时卡片可能不在视口内）。
Future<void> _revealCardAction(CaptureContext ctx, Finder quick) async {
  await ctx.jumpToBottom();
  await ctx.settle();
  if (quick.evaluate().isEmpty) {
    await ctx.scrollUntilVisible(quick, delta: -300);
  }
  await ctx.tester.ensureVisible(quick.first);
  await ctx.settle();
}

/// 习惯行的副标题（今天状态 + 当前连续）。
String _habitSubtitle(WidgetTester tester, String id) {
  final finder = find.descendant(
    of: _k('dc-row-container-$id'),
    matching: find.textContaining('当前连续'),
  );
  return tester.widget<Text>(finder.first).data ?? '';
}

/// 习惯行尾按钮的可见文案。
String _habitActionLabel(WidgetTester tester, String id) {
  final finder = find.descendant(
    of: _k('dc-habit-action-$id'),
    matching: find.byType(Text),
  );
  return tester.widget<Text>(finder.first).data ?? '';
}

/// 从「…当前连续 N 天」里取 N。
int _streakOf(String subtitle) {
  final match = RegExp(r'当前连续 (\d+) 天').firstMatch(subtitle);
  if (match == null) {
    throw StateError('习惯副标题里没有连续天数：$subtitle');
  }
  return int.parse(match.group(1)!);
}

/// 第 5 条：点勾选之后，每一帧都应保持的样子。
void _expectStableTodoFrame(
  WidgetTester tester,
  Finder list,
  double offsetBefore,
  String previousId,
  String nextId,
  int frame,
) {
  expect(
    find.byType(DataCenterSkeleton),
    findsNothing,
    reason: '第 5 条：点击后第 $frame 帧出现了骨架屏',
  );
  expect(
    find.byType(CircularProgressIndicator),
    findsNothing,
    reason: '第 5 条：点击后第 $frame 帧出现了圆形进度',
  );
  expect(
    find.textContaining('正在读取'),
    findsNothing,
    reason: '第 5 条：点击后第 $frame 帧出现了「正在读取」',
  );
  expect(list, findsOneWidget, reason: '第 5 条：点击后第 $frame 帧列表被换掉了');
  expect(
    _k('dc-row-check-$previousId'),
    findsOneWidget,
    reason: '第 5 条：点击后第 $frame 帧上一行不见了',
  );
  expect(
    _k('dc-row-check-$nextId'),
    findsOneWidget,
    reason: '第 5 条：点击后第 $frame 帧下一行不见了',
  );
  expect(
    _scrollOffset(tester, list),
    moreOrLessEquals(offsetBefore, epsilon: 0.01),
    reason: '第 5 条：点击后第 $frame 帧滚动位置变了（跳回顶部）',
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// 走查
// ─────────────────────────────────────────────────────────────────────────────

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  CaptureStore? store;
  CaptureLedger? ledger;

  // 无论成败都写结束标记：主流程看到 done.json 才来取产物。
  tearDownAll(() async {
    final captureStore = store;
    if (captureStore == null) return;
    final stationLedger = ledger;
    final failed = stationLedger == null
        ? 0
        : stationLedger.stations.fold<int>(
            0,
            (int total, StationRecord record) => total + record.errors.length,
          );
    await captureStore.writeText(
      'done.json',
      jsonEncode(<String, Object>{
        'finished': true,
        'failed': failed,
        'stationCount': stationLedger?.stations.length ?? 0,
        'writtenAt': DateTime.now().toIso8601String(),
      }),
    );
  });

  testWidgets('六项体验优化：真机逐条走查', (WidgetTester tester) async {
    final physical = tester.view.physicalSize;
    final dpr = tester.view.devicePixelRatio;
    final device = <String, Object>{
      'capturedAt': DateTime.now().toIso8601String(),
      'platform':
          '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
      'physicalWidth': physical.width,
      'physicalHeight': physical.height,
      'devicePixelRatio': dpr,
      'logicalWidth': physical.width / dpr,
      'logicalHeight': physical.height / dpr,
    };

    final captureStore = await CaptureStore.open(subdir: 'six-item-device');
    store = captureStore;
    final collector = OverflowCollector()..install();
    final stationLedger = CaptureLedger(
      store: captureStore,
      collector: collector,
    )..extra = device;
    ledger = stationLedger;
    captureStore.log('device: $device');

    final ctx = await pumpCaptureApp(
      tester,
      store: captureStore,
      apiKey: _fakeApiKey,
      withData: true,
      sweep: false,
      collector: collector,
      ledger: stationLedger,
    );
    final today = isoFromToday(0);

    // item5 / item6 / item7 之间要传的现场值。
    Finder? todoList;
    String? todoTargetId;
    String? todoPrevId;
    String? todoNextId;
    String? todoTargetTitle;
    double? todoOffsetBefore;
    String? todoCardId;
    String? habitCardId;
    int? habitStreakBefore;
    int? habitStreakChecked;

    try {
      // ── 第 2 条：模块管理进设置 ─────────────────────────────────────────
      await ctx.guard('item2-manage', () async {
        await _openModuleManagement(ctx);
        await ctx.station(
          'item2-manage',
          state: '设置 → 我的 CC → 模块管理：九行模块默认顺序、全部勾选、右侧拖动手柄',
        );
        final prefs = ctx.container.read(hubPreferencesProvider).requireValue;
        expect(
          prefs.order,
          HubTab.values,
          reason: '第 2 条 item2-manage：初始顺序应为默认九项',
        );
        expect(prefs.hidden, isEmpty, reason: '第 2 条 item2-manage：初始不应有隐藏模块');
        expect(
          find.text('始终保留'),
          findsOneWidget,
          reason: '第 2 条 item2-manage：「设置」行应标注「始终保留」',
        );
        final settingsTile = tester.widget<CheckboxListTile>(
          _k('hub-visible-settings'),
        );
        expect(
          settingsTile.onChanged,
          isNull,
          reason: '第 2 条 item2-manage：「设置」这一行取消勾选不了',
        );
        expect(
          settingsTile.value,
          isTrue,
          reason: '第 2 条 item2-manage：「设置」行应始终勾选',
        );
        ctx.log('item2-manage: 默认顺序 / 全部勾选 / 设置行不可取消勾选');
      });

      await ctx.guard('item2-manage-hidden', () async {
        await _openModuleManagement(ctx);
        await ctx.tap(_k('hub-visible-tools'));
        await _waitUntil(
          tester,
          () =>
              ctx.container
                  .read(hubPreferencesProvider)
                  .value
                  ?.hidden
                  .contains(HubTab.tools) ==
              true,
          what: '「工具」写入隐藏集合',
        );
        await ctx.station(
          'item2-manage-hidden',
          state: '模块管理：取消勾选「工具」之后（该行未勾选，其余模块与顺序不变）',
        );
        final toolsTile = tester.widget<CheckboxListTile>(
          _k('hub-visible-tools'),
        );
        expect(
          toolsTile.value,
          isFalse,
          reason: '第 2 条 item2-manage-hidden：「工具」行应显示未勾选',
        );
        // 取消勾选后入口页标签栏里没有这个模块。
        await ctx.pushNamed('/hub');
        await _waitFor(tester, _k('hub-tab-schedule'), what: '入口页标签栏');
        expect(
          _k('hub-tab-tools'),
          findsNothing,
          reason: '第 2 条 item2-manage-hidden：入口页标签栏不应出现已取消勾选的「工具」',
        );
        expect(
          _k('hub-tab-expiry'),
          findsOneWidget,
          reason: '第 2 条 item2-manage-hidden：其余模块仍应在标签栏里',
        );
        await ctx.pop();
        await _waitFor(tester, _k('hub-module-order-list'), what: '返回模块管理页');
        ctx.log('item2-manage-hidden: 隐藏集合与入口页标签栏一致');
      });

      await ctx.guard('item2-manage-drag', () async {
        await _openModuleManagement(ctx);
        // 真实手势：按住手柄 → 按步移动 → 拖动中截一帧 → 抬手。
        final source = _k('hub-reorder-schedule');
        final target = _k('hub-reorder-todo');
        await tester.ensureVisible(source);
        await ctx.settle();
        final start = tester.getCenter(source);
        final end = tester.getCenter(target) - const Offset(0, 24);
        final gesture = await tester.startGesture(start);
        await tester.pump();
        for (var step = 1; step <= 14; step++) {
          await gesture.moveTo(Offset.lerp(start, end, step / 14)!);
          await tester.pump(const Duration(milliseconds: 40));
          if (step == 10) {
            await _shootFrame(ctx, 'item2-manage-drag-mid', withText: true);
          }
        }
        await tester.pump(const Duration(milliseconds: 300));
        await gesture.up();
        await ctx.settle();
        await _waitUntil(tester, () {
          final prefs = ctx.container.read(hubPreferencesProvider).value;
          return prefs != null && prefs.order.first != HubTab.schedule;
        }, what: '拖动后顺序变化');
        final prefs = ctx.container.read(hubPreferencesProvider).requireValue;
        expect(
          prefs.order,
          isNot(HubTab.values),
          reason: '第 2 条 item2-manage-drag：拖动后顺序应变化',
        );
        expect(
          prefs.order.indexOf(HubTab.schedule),
          greaterThan(1),
          reason: '第 2 条 item2-manage-drag：「日程」应被拖到后面',
        );
        expect(
          prefs.order.length,
          HubTab.values.length,
          reason: '第 2 条 item2-manage-drag：拖动不应丢失模块',
        );
        expect(
          prefs.order.toSet().length,
          HubTab.values.length,
          reason: '第 2 条 item2-manage-drag：拖动不应重复模块',
        );
        await ctx.station(
          'item2-manage-drag',
          state: '拖动松手后的新顺序（按住手柄拖动中的一帧见 item2-manage-drag-mid.png）',
        );
        ctx.log('item2-manage-drag: new order ${prefs.order}');
      });

      await ctx.guard('item2-manage-restored', () async {
        await _openModuleManagement(ctx);
        await ctx.scrollUntilVisible(find.text('恢复默认顺序并显示全部'), delta: 300);
        await ctx.tapText('恢复默认顺序并显示全部');
        await _waitUntil(tester, () {
          final prefs = ctx.container.read(hubPreferencesProvider).value;
          return prefs != null &&
              prefs.order.first == HubTab.schedule &&
              prefs.hidden.isEmpty;
        }, what: '恢复默认顺序并显示全部');
        await ctx.jumpTo(0);
        await ctx.station(
          'item2-manage-restored',
          state: '点「恢复默认顺序并显示全部」之后：九行回到默认顺序且全部勾选',
        );
        final prefs = ctx.container.read(hubPreferencesProvider).requireValue;
        expect(
          prefs.order,
          HubTab.values,
          reason: '第 2 条 item2-manage-restored：顺序应回到默认九项',
        );
        expect(
          prefs.hidden,
          isEmpty,
          reason: '第 2 条 item2-manage-restored：隐藏集合应清空',
        );
        for (final tab in HubTab.values) {
          final tileFinder = _k('hub-visible-${tab.name}');
          await ctx.scrollUntilVisible(tileFinder, delta: 200);
          expect(
            tester.widget<CheckboxListTile>(tileFinder).value,
            isTrue,
            reason: '第 2 条 item2-manage-restored：${tab.title} 应恢复勾选',
          );
        }
        expect(
          find.text('没有保存成功，请重试。'),
          findsNothing,
          reason: '第 2 条 item2-manage-restored：恢复默认应保存成功',
        );
      });

      await ctx.guard('item2-hub-tabs', () async {
        await ctx.resetToRoot();
        await ctx.pushNamed('/hub');
        await _waitFor(tester, _k('hub-tab-schedule'), what: '入口页标签栏');
        await ctx.station('item2-hub-tabs', state: '回到入口页：标签栏按默认顺序显示全部九个模块');
        final prefs = ctx.container.read(hubPreferencesProvider).requireValue;
        expect(
          prefs.order,
          HubTab.values,
          reason: '第 2 条 item2-hub-tabs：入口页应使用默认顺序',
        );
        expect(prefs.hidden, isEmpty, reason: '第 2 条 item2-hub-tabs：不应还有隐藏模块');
        final scheduleX = tester.getTopLeft(_k('hub-tab-schedule')).dx;
        final toolsX = tester.getTopLeft(_k('hub-tab-tools')).dx;
        expect(
          toolsX,
          greaterThan(scheduleX),
          reason: '第 2 条 item2-hub-tabs：标签栏顺序应为「日程」在「工具」之前',
        );
        expect(
          _k('hub-tab-tools'),
          findsOneWidget,
          reason: '第 2 条 item2-hub-tabs：恢复后「工具」应回到标签栏',
        );
      });

      // ── 第 3 条：日常安排分组进设置 ─────────────────────────────────────
      await ctx.guard('item3-setting', () async {
        await _openDisplayScheduleSetting(ctx);
        await ctx.station(
          'item3-setting',
          state: '设置 → 显示 →「日常安排分组」行 + 选择面板（按模块分组 / 按日期混排）',
          arrive: (AppThemeMode mode) async {
            if (find.byType(BottomSheet).evaluate().isNotEmpty) {
              await ctx.pop();
            }
            await ctx.scrollUntilVisible(find.text('日常安排分组'), delta: -200);
            await ctx.tap(
              find.byKey(const ValueKey<String>('schedule-grouping-setting')),
            );
            await _waitFor(
              tester,
              find.byKey(
                const ValueKey<String>('schedule-grouping-option-date'),
              ),
              what: '日常安排分组选择面板',
            );
          },
        );
        expect(
          find.byType(BottomSheet),
          findsOneWidget,
          reason: '第 3 条 item3-setting：点「日常安排分组」行应弹出选择面板',
        );
        expect(
          find.byKey(const ValueKey<String>('schedule-grouping-option-module')),
          findsOneWidget,
          reason: '第 3 条 item3-setting：面板应提供「按模块分组」',
        );
        expect(
          find.byKey(const ValueKey<String>('schedule-grouping-option-date')),
          findsOneWidget,
          reason: '第 3 条 item3-setting：面板应提供「按日期混排」',
        );
        expect(
          find.textContaining('先看哪天要处理什么'),
          findsOneWidget,
          reason: '第 3 条 item3-setting：面板应说明按日期混排的用途',
        );
        expect(
          find.textContaining('先看每类事项'),
          findsOneWidget,
          reason: '第 3 条 item3-setting：面板应说明按模块分组的用途',
        );
      });

      await ctx.guard('item3-schedule-by-date', () async {
        await _openDisplayScheduleSetting(ctx);
        await ctx.tap(
          find.byKey(const ValueKey<String>('schedule-grouping-setting')),
        );
        await _waitFor(
          tester,
          find.byKey(const ValueKey<String>('schedule-grouping-option-date')),
          what: '日常安排分组选择面板',
        );
        await ctx.tap(
          find.byKey(const ValueKey<String>('schedule-grouping-option-date')),
        );
        await _waitUntil(
          tester,
          () =>
              ctx.container.read(scheduleGroupingProvider).value ==
              ScheduleGrouping.date,
          what: '分组保存为按日期混排',
        );
        await _openSchedule(ctx);
        await _waitFor(tester, find.text('周五站会准备'), what: '日程页今天到期的待办行');
        await ctx.station(
          'item3-schedule-by-date',
          state: '选「按日期混排」之后的日常安排页：按日期小标题（今天 · 日期 · N 项）',
        );
        expect(
          find.byType(ScheduleGroupingSetting),
          findsNothing,
          reason: '第 3 条 item3-schedule-by-date：日程页自身不应出现第二个分组控件',
        );
        expect(
          find.text('日常安排分组'),
          findsNothing,
          reason: '第 3 条 item3-schedule-by-date：日程页不应出现设置里的分组行',
        );
        expect(
          find.textContaining('今天 · $today · '),
          findsWidgets,
          reason: '第 3 条 item3-schedule-by-date：按日期混排后应出现「今天 · 日期 · N 项」小标题',
        );
      });

      // ── 第 4 条：日程页去掉「N 项待处理」与后续提示 ─────────────────────
      await ctx.guard('item4-schedule-by-module', () async {
        await _setScheduleGrouping(ctx, ScheduleGrouping.module);
        await _openSchedule(ctx);
        await _waitFor(tester, find.text('周五站会准备'), what: '日程页今天到期的待办行');
        await ctx.station(
          'item4-schedule-by-module',
          state: '按模块分组的日常安排页：到期与逾期待办 / 物品到期 / 今天的习惯',
        );
        expect(
          find.text('到期与逾期待办'),
          findsOneWidget,
          reason: '第 4 条 item4-schedule-by-module：应保留「到期与逾期待办」区块',
        );
        expect(
          find.text('物品到期'),
          findsOneWidget,
          reason: '第 4 条 item4-schedule-by-module：应保留「物品到期」区块',
        );
        await ctx.scrollUntilVisible(find.text('今天的习惯'), delta: 200);
        expect(
          find.text('今天的习惯'),
          findsOneWidget,
          reason: '第 4 条 item4-schedule-by-module：应保留「今天的习惯」区块',
        );
        _expectRemovedScheduleCopyAbsent(
          tester,
          '第 4 条 item4-schedule-by-module',
        );
      });

      await ctx.guard('item4-schedule-by-date', () async {
        await _setScheduleGrouping(ctx, ScheduleGrouping.date);
        await _openSchedule(ctx);
        await _waitFor(tester, find.text('周五站会准备'), what: '日程页今天到期的待办行');
        await ctx.station(
          'item4-schedule-by-date',
          state: '按日期混排的日常安排页：按日期小标题，不再有模块区块标题',
        );
        expect(
          find.text('到期与逾期待办'),
          findsNothing,
          reason: '第 4 条 item4-schedule-by-date：按日期混排不应再有模块区块标题',
        );
        expect(
          find.textContaining('今天 · $today · '),
          findsWidgets,
          reason: '第 4 条 item4-schedule-by-date：应出现按日期小标题',
        );
        _expectRemovedScheduleCopyAbsent(
          tester,
          '第 4 条 item4-schedule-by-date',
        );
      });

      // ── 第 5 条：待办勾选完成不闪 ───────────────────────────────────────
      await ctx.guard('item5-todo-before', () async {
        // 装置种子数据里今天到期的待办不够 12 条 → 经真实仓储往内存会话里加。
        final session = ctx.container.read(storageSessionProvider);
        final todos = PersistedTodoRepository(session: session);
        final added = <TodoRecord>[];
        for (var i = 1; i <= 12; i++) {
          added.add(
            await todos.add(
              TodoRecord(
                id: '',
                title: '真机走查今天待办 $i',
                dueDate: today,
                source: RecordSource.manual,
              ),
            ),
          );
        }
        ctx.container.invalidate(todoListProvider);
        await tester.pump(const Duration(milliseconds: 200));

        await _openDataCenterModule(ctx, '待办');
        await _waitFor(tester, _k('data-center-list'), what: '待办列表');
        final list = _k('data-center-list');
        await tester.drag(list, const Offset(0, -260));
        await ctx.settle();
        await ctx.station(
          'item5-todo-before',
          state: '待办列表「今天」分段滚到中部（12 条今天到期的待办已写入内存会话）',
        );

        final listRect = tester.getRect(list);
        final visible = <(String, double, String)>[];
        for (final record in added) {
          final check = _k('dc-row-check-${record.id}');
          if (check.evaluate().isEmpty) continue;
          final rect = tester.getRect(check);
          if (rect.top >= listRect.top && rect.bottom <= listRect.bottom) {
            visible.add((record.id, rect.top, record.title));
          }
        }
        visible.sort(
          ((String, double, String) a, (String, double, String) b) =>
              a.$2.compareTo(b.$2),
        );
        expect(
          visible.length,
          greaterThanOrEqualTo(3),
          reason: '第 5 条 item5-todo-before：滚到中部后至少应有三条今天待办可见',
        );
        final index = visible.length ~/ 2;
        todoList = list;
        todoTargetId = visible[index].$1;
        todoTargetTitle = visible[index].$3;
        todoPrevId = visible[index - 1].$1;
        todoNextId = visible[index + 1].$1;
        todoOffsetBefore = _scrollOffset(tester, list);
        expect(
          todoOffsetBefore,
          greaterThan(0),
          reason: '第 5 条 item5-todo-before：列表应已离开顶部',
        );
        ctx.log(
          'item5 target=$todoTargetId prev=$todoPrevId next=$todoNextId '
          'offset=$todoOffsetBefore visible=${visible.length}',
        );
      });

      await ctx.guard('item5-todo-after', () async {
        final list = todoList;
        final targetId = todoTargetId;
        final prevId = todoPrevId;
        final nextId = todoNextId;
        final targetTitle = todoTargetTitle;
        final offsetBefore = todoOffsetBefore;
        if (list == null ||
            targetId == null ||
            prevId == null ||
            nextId == null ||
            targetTitle == null ||
            offsetBefore == null) {
          throw StateError('第 5 条 item5-todo-after：上一站没有留下可点的目标行');
        }
        final check = _k('dc-row-check-$targetId');
        await tester.tap(check);
        // 第一帧即落盘（点击后第一帧）。
        for (var frame = 1; frame <= 8; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          _expectStableTodoFrame(
            tester,
            list,
            offsetBefore,
            prevId,
            nextId,
            frame,
          );
          if (frame == 1) {
            await _shootFrame(ctx, 'item5-todo-after-first-frame');
          }
        }
        final deadline = DateTime.now().add(const Duration(seconds: 10));
        while (check.evaluate().isNotEmpty &&
            DateTime.now().isBefore(deadline)) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await ctx.settle();
        expect(
          check,
          findsNothing,
          reason: '第 5 条 item5-todo-after：完成后目标行应退出「今天」分段',
        );
        expect(
          find.text(targetTitle),
          findsNothing,
          reason: '第 5 条 item5-todo-after：目标待办不应还留在「今天」分段',
        );
        expect(
          _k('dc-row-check-$prevId'),
          findsOneWidget,
          reason: '第 5 条 item5-todo-after：相邻的上一行应还在',
        );
        expect(
          _k('dc-row-check-$nextId'),
          findsOneWidget,
          reason: '第 5 条 item5-todo-after：相邻的下一行应还在',
        );
        expect(
          _scrollOffset(tester, list),
          moreOrLessEquals(offsetBefore, epsilon: 0.01),
          reason: '第 5 条 item5-todo-after：完成后不应跳回顶部',
        );
        await ctx.station(
          'item5-todo-after',
          state: '勾选完成之后：目标行退出「今天」分段，列表仍在原滚动位置，无骨架屏 / 圆形进度 /「正在读取」',
        );
      });

      // ── 第 6 条：对话卡片快操作 ─────────────────────────────────────────
      await ctx.guard('item6-card-todo', () async {
        await ctx.resetToRoot();
        await _sendTool(
          ctx,
          text: '加个待办：真机走查卡片快捷完成',
          callId: 'device-todo-add',
          tool: 'todo.add',
          args: <String, Object>{'title': '真机走查卡片快捷完成', 'dueDate': today},
          reply: '已记下待办「真机走查卡片快捷完成」。',
        );
        final card = _lastQuickCard(ctx, CardModule.todo);
        final id = card.quickRecordId!;
        todoCardId = id;
        final quick = _k('card-quick-${CardModule.todo.name}-$id');
        await ctx.jumpToBottom();
        await _waitFor(tester, quick, what: '待办卡快捷操作');
        await _revealCardAction(ctx, quick);
        expect(
          tester.widget<TextButton>(quick).onPressed,
          isNotNull,
          reason: '第 6 条 item6-card-todo：卡片「完成」按钮应可点',
        );
        expect(
          _quickText(quick, '当前：未完成'),
          findsOneWidget,
          reason: '第 6 条 item6-card-todo：待办卡状态应为「当前：未完成」',
        );
        expect(
          _quickText(quick, '完成'),
          findsOneWidget,
          reason: '第 6 条 item6-card-todo：按钮文案应为「完成」',
        );
        await ctx.station(
          'item6-card-todo',
          state: '对话里的待办结果卡：快捷操作「当前：未完成」+「完成」',
        );
      });

      await ctx.guard('item6-card-todo-done', () async {
        final id = todoCardId;
        if (id == null) throw StateError('第 6 条：没有上一站留下的待办卡 id');
        final quick = _k('card-quick-${CardModule.todo.name}-$id');
        await _waitFor(tester, quick, what: '待办卡快捷操作');
        await _revealCardAction(ctx, quick);
        final startedAt = DateTime.now();
        await ctx.tap(quick);
        await _waitFor(tester, _quickText(quick, '撤销完成'), what: '卡片按钮变为「撤销完成」');
        final elapsed = DateTime.now().difference(startedAt);
        ctx.log(
          'item6-card-todo-done: 完成 → 可撤销耗时 ${elapsed.inMilliseconds}ms'
          '（撤销窗口 15000ms；不等窗口到期，超窗置灰由组件测试覆盖）',
        );
        expect(
          _quickText(quick, '当前：已完成'),
          findsOneWidget,
          reason: '第 6 条 item6-card-todo-done：状态文字应变为「当前：已完成」',
        );
        await ctx.station(
          'item6-card-todo-done',
          state: '点卡片「完成」之后：按钮变「撤销完成」、状态文字「当前：已完成」',
        );
        expect(
          tester.widget<TextButton>(quick).onPressed,
          isNotNull,
          reason: '第 6 条 item6-card-todo-done：15 秒撤销窗口内「撤销完成」应可点',
        );
        await ctx.tap(quick);
        await _waitFor(tester, _quickText(quick, '完成'), what: '卡片按钮恢复「完成」');
        expect(
          _quickText(quick, '当前：未完成'),
          findsOneWidget,
          reason: '第 6 条 item6-card-todo-done：再点撤销应恢复「当前：未完成」',
        );
      });

      await ctx.guard('item6-card-habit', () async {
        await ctx.resetToRoot();
        await _sendTool(
          ctx,
          text: '加个习惯：真机走查冥想 5 分钟',
          callId: 'device-habit-add',
          tool: 'habit.add',
          args: <String, Object>{'name': '真机走查冥想 5 分钟'},
          reply: '已加一个习惯「真机走查冥想 5 分钟」。',
        );
        final card = _lastQuickCard(ctx, CardModule.habits);
        final id = card.quickRecordId!;
        habitCardId = id;
        final quick = _k('card-quick-habits-$id');
        await ctx.jumpToBottom();
        await _waitFor(tester, quick, what: '习惯卡快捷操作');
        await _revealCardAction(ctx, quick);
        expect(
          tester.widget<TextButton>(quick).onPressed,
          isNotNull,
          reason: '第 6 条 item6-card-habit：卡片「打卡」按钮应可点',
        );
        expect(
          _quickText(quick, '今天未打卡'),
          findsOneWidget,
          reason: '第 6 条 item6-card-habit：习惯卡状态应为「今天未打卡」',
        );
        expect(
          _quickText(quick, '打卡'),
          findsOneWidget,
          reason: '第 6 条 item6-card-habit：按钮文案应为「打卡」',
        );
        await ctx.station(
          'item6-card-habit',
          state: '对话里的习惯结果卡：快捷操作「今天未打卡」+「打卡」',
        );
      });

      await ctx.guard('item6-card-habit-done', () async {
        final id = habitCardId;
        if (id == null) throw StateError('第 6 条：没有上一站留下的习惯卡 id');
        final quick = _k('card-quick-habits-$id');
        await _waitFor(tester, quick, what: '习惯卡快捷操作');
        await _revealCardAction(ctx, quick);
        await ctx.tap(quick);
        await _waitFor(
          tester,
          _quickText(quick, '撤销打卡'),
          what: '习惯卡按钮变为「撤销打卡」',
        );
        expect(
          _quickText(quick, '今天已打卡'),
          findsOneWidget,
          reason: '第 6 条 item6-card-habit-done：状态文字应变为「今天已打卡」',
        );
        await ctx.station(
          'item6-card-habit-done',
          state: '点习惯卡「打卡」之后：按钮变「撤销打卡」、状态文字「今天已打卡」',
        );
        expect(
          tester.widget<TextButton>(quick).onPressed,
          isNotNull,
          reason: '第 6 条 item6-card-habit-done：撤销打卡按钮应可点',
        );
        await ctx.tap(quick);
        await _waitFor(tester, _quickText(quick, '打卡'), what: '习惯卡按钮恢复「打卡」');
        expect(
          _quickText(quick, '今天未打卡'),
          findsOneWidget,
          reason: '第 6 条 item6-card-habit-done：再点撤销应恢复「今天未打卡」',
        );
      });

      // ── 第 7 条：习惯列表行内打卡 ───────────────────────────────────────
      await ctx.guard('item7-habits', () async {
        await _openDataCenterModule(ctx, '习惯');
        await _waitFor(tester, _k('dc-habit-action-h_words'), what: '习惯行尾按钮');
        final subtitle = _habitSubtitle(tester, 'h_words');
        habitStreakBefore = _streakOf(subtitle);
        expect(
          subtitle,
          startsWith('今天未打卡'),
          reason: '第 7 条 item7-habits：种子习惯「背 20 个单词」应为今天未打卡',
        );
        expect(
          _habitActionLabel(tester, 'h_words'),
          '打卡',
          reason: '第 7 条 item7-habits：未打卡时行尾按钮应为「打卡」',
        );
        await ctx.station(
          'item7-habits',
          state: '习惯列表：行尾「打卡」按钮（背 20 个单词 · 今天未打卡 · 连续 $habitStreakBefore 天）',
        );
      });

      await ctx.guard('item7-habits-done', () async {
        await _openDataCenterModule(ctx, '习惯');
        final action = _k('dc-habit-action-h_words');
        await _waitFor(tester, action, what: '习惯行尾按钮');
        await _waitUntil(
          tester,
          () => tester.widget<TextButton>(action).onPressed != null,
          what: '行尾按钮可点',
        );
        if (_habitActionLabel(tester, 'h_words') == '打卡') {
          await ctx.tap(action);
        }
        await _waitUntil(
          tester,
          () => _habitActionLabel(tester, 'h_words') == '撤销打卡',
          what: '行尾按钮变为「撤销打卡」',
        );
        final subtitle = _habitSubtitle(tester, 'h_words');
        final streak = _streakOf(subtitle);
        final before = habitStreakBefore;
        if (before != null) {
          expect(
            streak,
            before + 1,
            reason: '第 7 条 item7-habits-done：打卡后连续天数应 +1',
          );
        }
        expect(
          subtitle,
          startsWith('今天已打卡'),
          reason: '第 7 条 item7-habits-done：打卡后行状态应为「今天已打卡」',
        );
        habitStreakChecked = streak;
        await ctx.station(
          'item7-habits-done',
          state: '点行尾「打卡」之后：按钮变「撤销打卡」，连续天数变为 $streak 天',
        );
      });

      await ctx.guard('item7-habits-undone', () async {
        await _openDataCenterModule(ctx, '习惯');
        final action = _k('dc-habit-action-h_words');
        await _waitFor(tester, action, what: '习惯行尾按钮');
        await _waitUntil(
          tester,
          () => tester.widget<TextButton>(action).onPressed != null,
          what: '行尾按钮可点',
        );
        if (_habitActionLabel(tester, 'h_words') == '撤销打卡') {
          await ctx.tap(action);
        }
        await _waitUntil(
          tester,
          () => _habitActionLabel(tester, 'h_words') == '打卡',
          what: '行尾按钮恢复「打卡」',
        );
        final subtitle = _habitSubtitle(tester, 'h_words');
        final streak = _streakOf(subtitle);
        final before = habitStreakBefore;
        final checked = habitStreakChecked;
        if (before != null) {
          expect(
            streak,
            before,
            reason: '第 7 条 item7-habits-undone：撤销打卡后连续天数应回到打卡前',
          );
        } else if (checked != null) {
          expect(
            streak,
            checked - 1,
            reason: '第 7 条 item7-habits-undone：撤销打卡后连续天数应回到打卡前',
          );
        }
        expect(
          subtitle,
          startsWith('今天未打卡'),
          reason: '第 7 条 item7-habits-undone：撤销打卡后行状态应回到「今天未打卡」',
        );
        await ctx.station(
          'item7-habits-undone',
          state: '再点「撤销打卡」之后：按钮恢复「打卡」，连续天数回到 $streak 天',
        );
      });
    } finally {
      try {
        await ctx.writeManifest(
          extra: <String, Object>{
            'device': device,
            'summary': _stationSummaries,
            'limitations': _limitations,
            'scope': '六项体验优化（第 2~7 条）真机走查；数据全部来自内存替身',
          },
        );
      } on Object catch (error) {
        ctx.log('writeManifest failed: $error');
      }
      collector.uninstall();
      captureStore.log(
        'walkthrough finished: ${stationLedger.stations.length} stations, '
        '${stationLedger.stations.fold<int>(0, (int n, StationRecord r) => n + r.errors.length)} errors',
      );
    }
  }, timeout: const Timeout(Duration(minutes: 15)));
}
