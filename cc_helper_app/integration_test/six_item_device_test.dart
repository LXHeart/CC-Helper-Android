// ============================================================================
// integration_test/six_item_device_test.dart —— 「六项体验优化」真机走查
// ----------------------------------------------------------------------------
// 【跑法】由主流程编成独立调试包（包名 com.cchelper.app.widgettest）后直接启动；
//   没有 flutter test 在另一端收结果 → 产物全部写进应用缓存目录
//   `cache/redesign-capture/six-item-device/`，最后一项固定写 `done.json`。
//
// 【依据】用户六条反馈（编号 2~7；站点 id 前缀 item2- … item7-）：
//   2. 模块管理进设置（勾选显示 + 上移 / 下移排序）；
//   3. 「日常安排分组」进设置（日程页自身不再有第二个分组控件）；
//   4. 日程页去掉「N 项待处理」与后续提示四句；
//   5. 待办勾选完成不闪（不换骨架屏 / 进度 / 正在读取，不跳回顶部）；
//   6. 对话卡片快操作（完成 ↔ 撤销完成；打卡 ↔ 撤销打卡）；
//   7. 习惯列表行内打卡（连续天数随行状态变化）。
//
// 【补充站点 d4-…（4 组 × 3 站）】用户后续拍板「卡尾快操作扩到全部卡片」：
//   记账 / 物品 / 笔记 / 体重四类结果卡也在卡尾挂动作（删除类强确认 / 物品
//   「已用完」）。每组三站连着走：卡 → 强确认框 → 确认后的终局；记账多走
//   一遍「取消」，确认取消零变更。站点 id 与主流程验收清单一一对应。
//
// 【为什么只写一个 testWidgets】
//   真机上「一个应用实例从头走到尾」——同一份内存会话、同一套轻偏好，
//   六条之间的状态（模块隐藏 / 分组方式 / 习惯打卡）必须连续。整轮给
//   30 分钟超时（18 个原站点 + 12 个 d4 站点，每站浅 / 深两张）；每个站点体
//   包在 `context.guard(...)` 里，一站出错只记账，不中断整轮；每站后
//   `context.checkpoint()` 增量落盘。
//
// 【替身口径】完全沿用 `redesign_capture_support.dart` 的逐页截图装置：
//   `pumpCaptureApp` 的内存 FakeRawStore 会话 + 脚本化 LLM + 假 ASR / 录音 /
//   通知 + 进程内 mock SharedPreferences。**不碰**设备上的真实数据目录、
//   真实偏好、真实网络与系统通知。
//
// 【真机纪律】
//   · 真实时间运行：不推进假时钟，等待一律 `pump` 短间隔轮询；
//   · 打字只走 `context.type` / `context.send`，收键盘走装置已有的 hideKeyboard；
//   · 中间态（点击后第一帧等）用 `captureRoot` + `store.writeBytes`
//     直接落盘，文件名以站点 id 开头。
// ============================================================================
import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/agent/cards.dart' show CardModule, CardPayload;
import 'package:cc_helper_app/agent/domain_models.dart'
    show RecordSource, TodoRecord;
import 'package:cc_helper_app/agent/persisted_data.dart'
    show
        PersistedExpiryRepository,
        PersistedLedgerRepository,
        PersistedTodoRepository,
        PersistedWeightRepository,
        StorageSession;
import 'package:cc_helper_app/ai/llm_client.dart'
    show Done, LlmEvent, TextDelta;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show chatControllerProvider, storageSessionProvider, toolServicesProvider;
import 'package:cc_helper_app/data_center/data_center_controller.dart'
    show todayIso, todoListProvider;
import 'package:cc_helper_app/data_center/data_center_widgets.dart'
    show DataCenterSkeleton;
import 'package:cc_helper_app/island/island_preferences.dart'
    show
        IslandDestination,
        IslandPreferences,
        islandConfigurableDestinations,
        islandDefaultOrder,
        islandPreferencesProvider;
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

/// d4-… 四组用的假数据：四类记录各造一条（内存会话，脚本化模型回工具调用）。
///
/// 展示名即强确认框里点名的对象——记账按钮的展示名由工具层的
/// 「收支 · 金额」格式拼出（88.8 元 → ¥88.80），体重由「克数 / 1000 + 单位」拼出。
const String _d4LedgerShown = '支出 · ¥88.80';
const String _d4ItemName = '真机走查物品 D4';
const String _d4NoteTitle = '真机走查笔记';
const String _d4WeightShown = '72.3 公斤';

/// 清单里的逐站摘要（站点 id + 走了什么 + 断言了什么）。
const List<String> _stationSummaries = <String>[
  'item2-manage — 设置 → 个性化 → 模块显示管理：默认顺序、可配置入口全部勾选；断言「设置」始终保留且不可取消',
  'item2-manage-order — 点「工具」上移再下移：断言真实按钮手势更新顺序、行位置跟随变化、恢复默认顺序且不丢不重',
  'item2-manage-hidden — 取消勾选「工具」后返回对话页：断言隐藏集合写入、该行未勾选、灵动岛菜单不再显示工具而其余入口仍在',
  'item2-manage-restored — 点「恢复默认」：断言入口顺序回到默认、隐藏集合为空、可配置入口恢复勾选、设置仍锁定，没有保存失败提示',
  'item2-island-menu — 恢复默认后打开对话页灵动岛菜单：断言所有入口按默认顺序显示，工具入口回来',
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
  'item7-habits — 习惯列表：断言「背 20 个单词」今天未打卡、行尾图标按钮的 Tooltip 为「打卡」（按钮上无文字）并记下当前连续天数',
  'item7-habits-done — 点行尾图标按钮：断言按钮 Tooltip 变「撤销打卡」、行状态变「今天已打卡」、连续天数 +1',
  'item7-habits-undone — 再点行尾图标按钮：断言 Tooltip 恢复「打卡」、行状态回到「今天未打卡」、连续天数回到打卡前',
  'd4-ledger-card — 对话发一条记账（ledger.add）：断言出现记账结果卡、卡尾「删除这笔」可点、卡上 id 在内存会话里有对应账目',
  'd4-ledger-confirm — 点「删除这笔」：断言强确认框标题点名这一笔（支出 · ¥88.80）、范围写明只删这一笔且可以限时撤销',
  'd4-ledger-deleted — 先点取消：断言记录仍在、按钮与卡片原样、无删除结果；再开框点确认：断言记录已不在（仓储核实）、按钮收起、原位显示「这笔记账已删除」',
  'd4-item-card — 对话发一件物品（expiry.add）：断言出现物品结果卡、卡尾「已用完」可点、物品尚未处理（handledAt 为空）',
  'd4-item-confirm — 点「已用完」：断言确认框点名这件物品，并说明「退出统计卡和提醒、物品本身仍留在台账里」',
  'd4-item-done — 确认之后：断言 handledAt 已写上（仓储核实）、记录仍在台账、默认列表里已不出现、按钮收起、原位显示已标记说明',
  'd4-note-card — 对话发一条笔记（notes.add）：断言出现笔记结果卡、卡尾「删除」可点',
  'd4-note-confirm — 点「删除」：断言确认框点名这条笔记，并说明删除后没有回收站、可以限时撤销',
  'd4-note-deleted — 确认之后：断言笔记已不在（内存会话核实）、按钮收起、原位显示「这条笔记已删除」',
  'd4-weight-card — 对话记一次体重（weight.add）：断言出现体重结果卡、卡尾「删除记录」可点',
  'd4-weight-confirm — 点「删除记录」：断言确认框点名这条记录（72.3 公斤）、范围写明只删这一条、其他记录与设置不受影响',
  'd4-weight-deleted — 确认之后：断言体重记录已不在（仓储核实）、按钮收起、原位显示「这条体重记录已删除」',
];

/// 真机上没覆盖到的点（写进清单）。
const List<String> _limitations = <String>[
  '第 6 条没有真等 15 秒撤销窗口：完成→撤销在一次真实往返内做完，超窗置灰由组件测试覆盖。',
  '第 5 条的「读取在途」没有被拉长：内存假存储的写入/重读在一帧内完成，逐帧断言的是「不出现骨架屏/进度/正在读取，列表与滚动位置稳定」，不是在读被阻塞时的稳定。',
  '截图只含 Flutter 图层（根部 RepaintBoundary），不含系统状态栏；真实软键盘只通过 viewInsets 影响版面，键盘本身不入镜。',
  '全部数据、模型、通知都是内存替身：不验证真实写盘、真实 LLM、真实系统通知。',
  '主题切换只走应用三档状态机（浅/深），不改系统设置。',
  '模块管理通过上移 / 下移按钮验证排序，不再走旧的拖动排序或 Hub 标签栏。',
  '第 7 条的行尾按钮状态读自按钮自带的 Tooltip（长按提示）；读屏标签（带习惯名的「给「…」打卡」）由组件测试覆盖，本轮未进语义树断言。',
  'd4-… 四组的「取消」只把记账完整走了一遍；笔记 / 体重 / 物品的取消路径由组件测试覆盖，本轮只走确认分支。',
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
  await _waitFor(ctx.tester, find.text('AI 服务'), what: '设置页首屏');
  await ctx.settle();
}

/// 打开设置页并滚到「日常安排分组」行。
Future<void> _openDisplayScheduleSetting(CaptureContext ctx) async {
  await _openSettings(ctx);
  await ctx.scrollUntilVisible(find.text('显示与语言'), delta: 300);
  await ctx.tapText('显示与语言');
  await _waitFor(ctx.tester, find.text('日常安排分组'), what: '日常安排分组');
  await ctx.settle();
}

/// 打开「设置 → 个性化 → 模块显示管理」。
Future<void> _openModuleManagement(CaptureContext ctx) async {
  await _openSettings(ctx);
  await ctx.scrollUntilVisible(find.text('模块显示管理'), delta: 300);
  await ctx.tapText('模块显示管理');
  await _waitFor(ctx.tester, _k('island-module-order-list'), what: '模块管理列表');
  await ctx.settle();
}

/// 返回对话页并打开顶部灵动岛菜单。
Future<void> _openIslandMenu(CaptureContext ctx) async {
  await ctx.resetToRoot();
  await _closeIslandMenu(ctx);
  await _waitFor(ctx.tester, _k('island-capsule'), what: '对话页灵动岛胶囊');
  await ctx.tap(_k('island-capsule'));
  await _waitFor(ctx.tester, _k('island-menu-panel'), what: '灵动岛菜单');
  await ctx.settle();
}

/// 收起仍展开的灵动岛菜单。
Future<void> _closeIslandMenu(CaptureContext ctx) async {
  if (_k('island-menu-panel').evaluate().isEmpty) return;
  await ctx.tap(_k('island-capsule'));
  await _waitUntil(
    ctx.tester,
    () => _k('island-menu-panel').evaluate().isEmpty,
    what: '灵动岛菜单关闭',
  );
  await ctx.settle();
}

bool _sameOrder(
  List<IslandDestination>? actual,
  List<IslandDestination> expected,
) {
  if (actual == null || actual.length != expected.length) return false;
  for (var index = 0; index < expected.length; index++) {
    if (actual[index] != expected[index]) return false;
  }
  return true;
}

List<IslandDestination> _moduleRowOrder(WidgetTester tester) {
  final rows = <(IslandDestination, double)>[];
  for (final destination in islandDefaultOrder) {
    final finder = _k('island-module-row-${destination.name}');
    expect(finder, findsOneWidget, reason: '模块管理应显示「${destination.label}」行');
    rows.add((destination, tester.getTopLeft(finder).dy));
  }
  rows.sort((a, b) => a.$2.compareTo(b.$2));
  return <IslandDestination>[for (final row in rows) row.$1];
}

List<IslandDestination> _islandMenuOrder(
  WidgetTester tester,
  Iterable<IslandDestination> expected,
) {
  final items = <(IslandDestination, Offset)>[];
  for (final destination in expected) {
    final finder = _k('island-menu-${destination.name}');
    expect(finder, findsOneWidget, reason: '灵动岛菜单应显示「${destination.label}」');
    items.add((destination, tester.getTopLeft(finder)));
  }
  items.sort((a, b) {
    final rowDelta = a.$2.dy - b.$2.dy;
    if (rowDelta.abs() > 0.5) return rowDelta < 0 ? -1 : 1;
    return a.$2.dx.compareTo(b.$2.dx);
  });
  return <IslandDestination>[for (final item in items) item.$1];
}

/// 从数据中心首页进入某个模块列表。
Future<void> _openDataCenterModule(CaptureContext ctx, String module) async {
  await ctx.resetToRoot();
  await ctx.pushNamed('/data-center');
  final entry = _k('dc-entry-row-$module');
  await _waitFor(ctx.tester, entry, what: '数据中心 $module 入口');
  await ctx.tap(find.ancestor(of: entry, matching: find.byType(InkWell)));
  await _waitFor(ctx.tester, _k('data-center-list'), what: '$module 列表');
}

/// 从根进入日常安排页（独立路由）。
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

/// 习惯行尾按钮（**图标按钮**；图标上没有文字 → 状态标签只在长按 Tooltip 上）。
Finder _habitAction(String id) => _k('dc-habit-action-$id');

/// 习惯行尾按钮的长按提示（= 当前状态标签）；拿不到就如实报（不返回空串）。
String _habitActionTooltip(WidgetTester tester, String id) {
  final tooltip = find.ancestor(
    of: _habitAction(id),
    matching: find.byType(Tooltip),
  );
  if (tooltip.evaluate().isEmpty) {
    throw StateError('习惯行尾按钮 $id 上没有 Tooltip（图标按钮的状态标签丢了）');
  }
  return tester.widget<Tooltip>(tooltip.first).message ?? '';
}

/// 等待用：行尾按钮的长按提示是否已是 [message]（按钮还没建出来时为 false）。
bool _habitTooltipIs(WidgetTester tester, String id, String message) {
  final tooltip = find.ancestor(
    of: _habitAction(id),
    matching: find.byType(Tooltip),
  );
  if (tooltip.evaluate().isEmpty) return false;
  return tester.widget<Tooltip>(tooltip.first).message == message;
}

/// 等待用：行尾按钮当前可点（在途 / 列表刷新中不可点）。
bool _habitEnabled(WidgetTester tester, String id) {
  final action = _habitAction(id);
  if (action.evaluate().isEmpty) return false;
  final widget = tester.widget<Widget>(action);
  return widget is InkWell && widget.onTap != null;
}

/// 断言习惯行尾图标按钮上没有任何文字（尤其没有「打卡 / 撤销打卡」字样）。
void _expectHabitButtonTextless(WidgetTester tester, String id) {
  final action = _habitAction(id);
  expect(
    find.descendant(of: action, matching: find.byType(Text)),
    findsNothing,
    reason: '第 7 条：行尾是图标按钮，按钮上不应有 Text',
  );
  for (final word in const <String>['打卡', '撤销打卡']) {
    expect(
      find.descendant(of: action, matching: find.textContaining(word)),
      findsNothing,
      reason: '第 7 条：行尾按钮上不应出现文字「$word」',
    );
  }
}

/// 断言行尾按钮的长按提示是 [message]。
void _expectHabitTooltip(WidgetTester tester, String id, String message) {
  expect(
    _habitActionTooltip(tester, id),
    message,
    reason: '第 7 条：行尾按钮的长按提示应为「$message」',
  );
}

/// 卡片尾部的快捷操作按钮（key 契约：`card-quick-<module.name>-<记录id>`）。
Finder _quickButton(CardModule module, String id) =>
    _k('card-quick-${module.name}-$id');

/// 卡尾写失败时那张卡自己的出错行（key 契约：`card-quick-error-<记录id>`，
/// 见 lib/chat/widgets/record_quick_actions.dart:502）。
///
/// ⚠️ 不能拿一个**固定** key 去检查四张不同的卡：出错行按记录 id 建 key，
///   而记账 / 物品 / 笔记 / 体重四站的记录 id 各自不同 —— 固定 key 永远
///   命中不了，`findsNothing` 就成了恒真断言（写失败也照样绿）。
Finder _quickError(String id) => _k('card-quick-error-$id$id');

/// 走查全程共用的内存会话（卡尾操作与控件同一条 Provider 链的落库口）。
StorageSession _memorySession(CaptureContext ctx) =>
    ctx.container.read(storageSessionProvider);

/// 打开卡尾操作的强确认框（关掉上一主题落点留下的框再重开 → 深色截图里
/// 也是深色框；弹层会冻结展示时的主题）。
Future<void> _openCardConfirm(
  CaptureContext ctx,
  Finder quick,
  String title,
) async {
  if (find.byKey(const Key('strong-confirm-cancel')).evaluate().isNotEmpty) {
    await ctx.pop();
  }
  await _revealCardAction(ctx, quick);
  await ctx.tap(quick);
  await _waitFor(ctx.tester, find.text(title), what: '强确认框「$title」');
}

/// 点强确认框里的执行钮（危险按钮文案写明对象，不写「确定」）。
Future<void> _tapConfirm(CaptureContext ctx, String label) async {
  final button = find.widgetWithText(OutlinedButton, label);
  if (button.evaluate().isEmpty) {
    throw StateError('强确认框里没有「$label」按钮');
  }
  await ctx.tap(button);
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
// 设备上产物目录的句柄（收尾兜底用）
// ─────────────────────────────────────────────────────────────────────────────

/// 设备上的产物落点（**打开目录之前就能算出来的路径**）。
///
/// 「设备上一个文件都没有」有两种完全不同的原因 —— ① 测试根本没跑起来
/// （装不上 / 起不来 / 被系统杀掉）；② 跑起来了但第一步就炸（关旧产物、
/// 重建目录失败）。`CaptureStore.open` 会先**清空并重建**目录，它自己失败时
/// 后面什么都写不出来，主流程只能看到「0 个文件」。记住落点与原文，收尾时
/// 至少能就地写一份 done.json 说清是哪一种。
String? _outputDir;

/// 站点开跑之前的致命错误（打开产物目录阶段）的原文。
String? _fatalError;

/// 启动段面包屑：立刻打到平台日志（stderr → logcat / test-log.txt）。
///
/// **不经过** [CaptureStore.log]：那条路要等产物目录可用、而且是同步写，
/// 目录一坏它自己也抛。进程被系统杀掉时，这几行是唯一能说明推进到哪一步
/// 的现场（设备上的产物可能只有一个 0 字节的 `.tmp`）。
void _trace(String line) {
  try {
    stderr.writeln('[six-item] $line');
  } on Object {
    // 日志通道不可用不影响走查本身。
  }
}

/// 打开设备产物目录；失败时把原文记进 [_fatalError] 再抛出。
Future<CaptureStore> _openOutputDir() async {
  try {
    final opened = await CaptureStore.open(subdir: 'six-item-device');
    _outputDir = opened.devicePath;
    return opened;
  } on Object catch (error, stack) {
    _fatalError = 'CaptureStore.open 失败：$error';
    stderr.writeln('$_fatalError\n$stack');
    rethrow;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 走查
// ─────────────────────────────────────────────────────────────────────────────

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // 最外层的面包屑：证明「Dart 的 main 真的跑到了」。进程被外部（系统 / 启动器
  // 的 instrumentation 收尾）秒级杀掉时，这一行之后什么都没有，就是最有力的
  // 证据 —— 与「目录不可写」的失败形状完全不同。
  _trace('main: 注册走查用例（预计 ${_stationSummaries.length} 站）');

  CaptureStore? store;
  CaptureLedger? ledger;

  // 无论成败都写结束标记：主流程看到 done.json 才来取产物。
  //
  // ⚠️ 真机上 `tearDownAll` 是落盘的最后一次机会（进程被杀时它也不会跑），
  //   所以不做「拿到 store 才写」的短路：没有 store 就按 `_outputDir` 直接写。
  //   done.json 里带上站点 id 清单与逐站错误原文 —— 清单之外的信息（预期站数、
  //   哪些站真的跑到了）不再依赖 manifest.json 还在不在。
  tearDownAll(() async {
    final stationLedger = ledger;
    final stations = stationLedger?.stations ?? <StationRecord>[];
    final failed = stations.fold<int>(
      0,
      (int total, StationRecord record) => total + record.errors.length,
    );
    final done = jsonEncode(<String, Object>{
      'finished': true,
      'failed': failed,
      'stationCount': stations.length,
      'expectedStationCount': _stationSummaries.length,
      'stationIds': <String>[for (final record in stations) record.id],
      'stationErrors': <Map<String, Object>>[
        for (final record in stations)
          if (record.errors.isNotEmpty)
            <String, Object>{'id': record.id, 'errors': record.errors},
      ],
      'fatal': ?_fatalError,
      'writtenAt': DateTime.now().toIso8601String(),
    });
    final captureStore = store;
    if (captureStore != null) {
      try {
        await captureStore.writeText('done.json', done);
      } on Object catch (error) {
        // 目录不可写（本轮真机的形状：只剩一个 0 字节 tmp）→ 至少把结论
        // 打到平台日志上，主流程从 test-log.txt 里仍能读到逐站错误。
        _trace('done.json 没写成：$error');
        _trace('done.json 内容：$done');
      }
      return;
    }
    // 目录都没打开：按落点直接写（写不下去就如实打到平台日志上）。
    final dir = _outputDir;
    if (dir == null) return;
    try {
      final target = Directory(dir);
      if (!await target.exists()) await target.create(recursive: true);
      await File('$dir/done.json').writeAsString(done, flush: true);
    } on Object catch (error) {
      _trace('done.json fallback write failed: $error');
      _trace('done.json 内容：$done');
    }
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

    // 启动段的每一步都往平台日志（stderr → logcat / test-log.txt）打一行：
    // 真机被系统杀掉时**不会**留下任何站点产物，日志是唯一能定位「死在哪一步」
    // 的东西（本轮实测：设备上只剩一个 0 字节的 boot.json.tmp，分不清是没起来、
    // 目录不可写、还是装载应用时被杀）。
    _trace('打开产物目录');
    final captureStore = await _openOutputDir();
    store = captureStore;
    _trace('产物目录 ${captureStore.devicePath}');
    final collector = OverflowCollector()..install();
    final stationLedger = CaptureLedger(
      store: captureStore,
      collector: collector,
    )..extra = device;
    ledger = stationLedger;
    // 第一件落盘的东西：证明「这一轮真的在设备上跑起来了」。
    //
    // 旧版要等第一站跑完的 checkpoint 才有文件；应用在装载阶段被系统杀掉时，
    // 设备上就是 0 个文件 —— 「没启动」与「启动后死掉」完全无法区分。boot.json
    // 一出现就排除了「没启动」，预计站点清单也一并写在这里。
    final bootText = jsonEncode(<String, Object>{
      'startedAt': DateTime.now().toIso8601String(),
      'device': device,
      'expectedStationCount': _stationSummaries.length,
      'expectedStations': <String>[
        for (final summary in _stationSummaries) summary.split(' ').first,
      ],
    });
    String? bootError;
    for (var attempt = 1; attempt <= 2; attempt++) {
      try {
        await captureStore.writeText('boot.json', bootText);
        bootError = null;
        break;
      } on Object catch (error) {
        bootError = 'boot.json 第 $attempt 次没写成：$error';
        _fatalError = bootError;
        _trace(bootError);
        // ⚠️ `CaptureStore.log` 是**同步**写：目录不可写时它自己也会抛。
        //   旧版在 catch 里直接 log → 这条诊断把「一条记录没写成」升级成
        //   「整轮中止」，现场只剩一个 0 字节 tmp（本轮真机就是这个形状）。
        try {
          captureStore.log(bootError);
        } on Object catch (logError) {
          _trace('run.log 也写不进去：$logError');
        }
        if (attempt == 1) {
          // 目录可能在 open 之后被外部清掉了 → 重建一次再试。
          try {
            if (!await captureStore.dir.exists()) {
              await captureStore.dir.create(recursive: true);
            }
          } on Object catch (recreateError) {
            _trace('重建产物目录失败：$recreateError');
          }
        }
      }
    }
    if (bootError != null) {
      // 启动证据都写不进去 → 后面 30 站的截图 / 清单同样写不进去。
      // 如实中止：把「产物目录坏了」伪装成 30 个站点失败，主流程就再也
      // 分不清是应用坏了还是证据通道坏了。
      throw StateError('产物目录不可写，走查没有开始：$bootError');
    }
    _trace('boot.json 已写（预计 ${_stationSummaries.length} 站）');
    try {
      captureStore.log(
        'boot: 开始走查（预计 ${_stationSummaries.length} 站）device: $device',
      );
    } on Object catch (error) {
      _trace('run.log 写不进去：$error');
    }

    _trace('装载应用');
    final ctx = await pumpCaptureApp(
      tester,
      store: captureStore,
      apiKey: _fakeApiKey,
      withData: true,
      sweep: false,
      collector: collector,
      ledger: stationLedger,
    );
    _trace('应用已装载，开始第一站');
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

    // d4-… 四组之间要传的记录 id（卡尾按钮 key 与仓储核实都用它）。
    String? ledgerQuickId;
    String? itemQuickId;
    String? noteQuickId;
    String? weightQuickId;

    try {
      // ── 第 2 条：模块管理进设置 ─────────────────────────────────────────
      await ctx.guard('item2-manage', () async {
        await _openModuleManagement(ctx);
        await ctx.station(
          'item2-manage',
          state: '设置 → 个性化 → 模块显示管理：默认顺序、可配置入口全部勾选、「设置」始终保留',
        );
        final prefs = ctx.container
            .read(islandPreferencesProvider)
            .requireValue;
        expect(
          prefs.order,
          islandDefaultOrder,
          reason: '第 2 条 item2-manage：初始顺序应为默认入口',
        );
        expect(prefs.hidden, isEmpty, reason: '第 2 条 item2-manage：初始不应有隐藏模块');
        expect(
          _moduleRowOrder(tester),
          islandDefaultOrder,
          reason: '第 2 条 item2-manage：管理列表应按默认入口排列',
        );
        for (final destination in islandConfigurableDestinations) {
          final toggle = tester.widget<Switch>(
            _k('island-module-visible-${destination.name}'),
          );
          expect(
            toggle.value,
            isTrue,
            reason: '第 2 条 item2-manage：${destination.label} 应默认勾选',
          );
          expect(
            toggle.onChanged,
            isNotNull,
            reason: '第 2 条 item2-manage：${destination.label} 应可切换显示',
          );
        }
        expect(
          find.text('始终保留'),
          findsOneWidget,
          reason: '第 2 条 item2-manage：「设置」行应标注「始终保留」',
        );
        final settingsSwitch = tester.widget<Switch>(
          _k('island-module-visible-settings'),
        );
        expect(
          settingsSwitch.onChanged,
          isNull,
          reason: '第 2 条 item2-manage：「设置」这一行取消勾选不了',
        );
        expect(
          settingsSwitch.value,
          isTrue,
          reason: '第 2 条 item2-manage：「设置」行应始终勾选',
        );
        ctx.log('item2-manage: 默认顺序 / 可配置勾选 / 设置锁定');
      });

      await ctx.guard('item2-manage-order', () async {
        await _openModuleManagement(ctx);
        expect(_k('island-module-up-tools'), findsOneWidget);
        expect(_k('island-module-down-tools'), findsOneWidget);
        final movedOrder = IslandPreferences()
            .moveUp(IslandDestination.tools)
            .order;
        await ctx.tap(_k('island-module-up-tools'));
        await _waitUntil(tester, () {
          final prefs = ctx.container.read(islandPreferencesProvider).value;
          return prefs != null && _sameOrder(prefs.order, movedOrder);
        }, what: '「工具」上移后的顺序');
        await ctx.settle();
        var prefs = ctx.container.read(islandPreferencesProvider).requireValue;
        expect(
          prefs.order,
          movedOrder,
          reason: '第 2 条 item2-manage-order：上移按钮应只交换相邻入口',
        );
        expect(
          _moduleRowOrder(tester),
          movedOrder,
          reason: '第 2 条 item2-manage-order：界面行位置应跟随新顺序',
        );
        await ctx.station(
          'item2-manage-order',
          state: '点「工具」行「上移」后：工具上移一位，其余入口不丢不重',
        );
        await ctx.tap(_k('island-module-down-tools'));
        await _waitUntil(tester, () {
          final prefs = ctx.container.read(islandPreferencesProvider).value;
          return prefs != null && _sameOrder(prefs.order, islandDefaultOrder);
        }, what: '「工具」下移后恢复默认顺序');
        await ctx.settle();
        prefs = ctx.container.read(islandPreferencesProvider).requireValue;
        expect(
          prefs.order,
          islandDefaultOrder,
          reason: '第 2 条 item2-manage-order：下移按钮应恢复默认顺序',
        );
        expect(_moduleRowOrder(tester), islandDefaultOrder);
        ctx.log('item2-manage-order: 上移 / 下移真实手势与行顺序一致');
      });

      await ctx.guard('item2-manage-hidden', () async {
        await _openModuleManagement(ctx);
        await ctx.tap(_k('island-module-visible-tools'));
        await _waitUntil(
          tester,
          () =>
              ctx.container
                  .read(islandPreferencesProvider)
                  .value
                  ?.hidden
                  .contains(IslandDestination.tools) ==
              true,
          what: '「工具」写入隐藏集合',
        );
        await ctx.settle();
        final toolsSwitch = tester.widget<Switch>(
          _k('island-module-visible-tools'),
        );
        expect(
          toolsSwitch.value,
          isFalse,
          reason: '第 2 条 item2-manage-hidden：「工具」行应显示未勾选',
        );
        await _openIslandMenu(ctx);
        expect(
          _k('island-menu-tools'),
          findsNothing,
          reason: '第 2 条 item2-manage-hidden：灵动岛菜单不应出现已取消勾选的「工具」',
        );
        final hiddenMenuOrder = islandDefaultOrder
            .where((destination) => destination != IslandDestination.tools)
            .toList(growable: false);
        expect(
          _islandMenuOrder(tester, hiddenMenuOrder),
          hiddenMenuOrder,
          reason: '第 2 条 item2-manage-hidden：其余入口仍按默认顺序显示',
        );
        await ctx.station(
          'item2-manage-hidden',
          state: '隐藏「工具」后返回对话页：灵动岛菜单只显示其余入口，工具入口不再出现',
        );
        ctx.log('item2-manage-hidden: 隐藏集合与对话页灵动岛菜单一致');
        await _closeIslandMenu(ctx);
      });

      await ctx.guard('item2-manage-restored', () async {
        await _openModuleManagement(ctx);
        final resetFinder = _k('island-module-reset');
        // 内部排序列表禁止滚动，手势需落在模块管理的外层列表。
        await tester.scrollUntilVisible(
          resetFinder,
          250,
          scrollable: find
              .descendant(
                of: _k('island-module-order-list'),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await ctx.tap(resetFinder);
        await _waitUntil(tester, () {
          final prefs = ctx.container.read(islandPreferencesProvider).value;
          return prefs != null &&
              _sameOrder(prefs.order, islandDefaultOrder) &&
              prefs.hidden.isEmpty;
        }, what: '恢复灵动岛默认顺序与显示');
        await ctx.settle();
        final prefs = ctx.container
            .read(islandPreferencesProvider)
            .requireValue;
        expect(
          prefs.order,
          islandDefaultOrder,
          reason: '第 2 条 item2-manage-restored：顺序应回到默认入口',
        );
        expect(
          prefs.hidden,
          isEmpty,
          reason: '第 2 条 item2-manage-restored：隐藏集合应清空',
        );
        for (final destination in islandConfigurableDestinations) {
          final toggleFinder = _k('island-module-visible-${destination.name}');
          await ctx.scrollUntilVisible(toggleFinder, delta: 200);
          final toggle = tester.widget<Switch>(toggleFinder);
          expect(
            toggle.value,
            isTrue,
            reason: '第 2 条 item2-manage-restored：${destination.label} 应恢复勾选',
          );
          expect(
            toggle.onChanged,
            isNotNull,
            reason: '第 2 条 item2-manage-restored：${destination.label} 恢复可切换',
          );
        }
        final settingsSwitchFinder = _k('island-module-visible-settings');
        await ctx.scrollUntilVisible(settingsSwitchFinder, delta: 200);
        final settingsSwitch = tester.widget<Switch>(settingsSwitchFinder);
        expect(settingsSwitch.value, isTrue);
        expect(
          settingsSwitch.onChanged,
          isNull,
          reason: '第 2 条 item2-manage-restored：「设置」行仍应锁定勾选',
        );
        expect(
          find.text('没有保存成功，请重试。'),
          findsNothing,
          reason: '第 2 条 item2-manage-restored：恢复默认应保存成功',
        );
        await ctx.jumpTo(0);
        expect(_moduleRowOrder(tester), islandDefaultOrder);
        await ctx.station(
          'item2-manage-restored',
          state: '点「恢复默认」后：所有入口回到默认顺序、可配置入口全部恢复勾选、设置仍锁定',
        );
      });

      await ctx.guard('item2-island-menu', () async {
        await _openIslandMenu(ctx);
        await ctx.station(
          'item2-island-menu',
          state: '恢复默认后回到对话页：灵动岛菜单按默认顺序显示全部入口，工具入口回来',
        );
        final prefs = ctx.container
            .read(islandPreferencesProvider)
            .requireValue;
        expect(
          prefs.order,
          islandDefaultOrder,
          reason: '第 2 条 item2-island-menu：应使用默认入口顺序',
        );
        expect(
          prefs.hidden,
          isEmpty,
          reason: '第 2 条 item2-island-menu：不应还有隐藏入口',
        );
        expect(
          _k('island-menu-tools'),
          findsOneWidget,
          reason: '第 2 条 item2-island-menu：恢复默认后「工具」应回到菜单',
        );
        expect(
          _islandMenuOrder(tester, islandDefaultOrder),
          islandDefaultOrder,
          reason: '第 2 条 item2-island-menu：所有入口应按默认顺序排列',
        );
        ctx.log('item2-island-menu: 默认顺序与恢复后的工具入口一致');
        await _closeIslandMenu(ctx);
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

        await _openDataCenterModule(ctx, 'todo');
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
        final accept = _k('card-action-confirm_accept');
        await _waitFor(tester, accept, what: '新增待办确认按钮');
        final repo = ctx.container.read(toolServicesProvider).todo;
        Future<bool> hasTask() async =>
            (await repo.list()).any((t) => t.title == '真机走查卡片快捷完成');
        expect(await hasTask(), isFalse, reason: '确认前不能新增待办');
        await ctx.tap(accept);
        expect(await hasTask(), isTrue, reason: '确认后新增待办');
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
        await _openDataCenterModule(ctx, 'habits');
        await _waitFor(tester, _habitAction('h_words'), what: '习惯行尾按钮');
        final subtitle = _habitSubtitle(tester, 'h_words');
        habitStreakBefore = _streakOf(subtitle);
        expect(
          subtitle,
          startsWith('今天未打卡'),
          reason: '第 7 条 item7-habits：种子习惯「背 20 个单词」应为今天未打卡',
        );
        // 行尾是图标按钮：状态标签只在长按 Tooltip 上，按钮上不再有文字。
        _expectHabitTooltip(tester, 'h_words', '打卡');
        _expectHabitButtonTextless(tester, 'h_words');
        await ctx.station(
          'item7-habits',
          state:
              '习惯列表：行尾图标按钮（空心圆，长按提示「打卡」；'
              '背 20 个单词 · 今天未打卡 · 连续 $habitStreakBefore 天）',
        );
      });

      await ctx.guard('item7-habits-done', () async {
        await _openDataCenterModule(ctx, 'habits');
        final action = _habitAction('h_words');
        await _waitFor(tester, action, what: '习惯行尾按钮');
        await _waitUntil(
          tester,
          () => _habitEnabled(tester, 'h_words'),
          what: '行尾按钮可点',
        );
        if (_habitTooltipIs(tester, 'h_words', '打卡')) {
          await ctx.tap(action);
        }
        await _waitUntil(
          tester,
          () => _habitTooltipIs(tester, 'h_words', '撤销打卡'),
          what: '行尾按钮的长按提示变为「撤销打卡」',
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
        _expectHabitTooltip(tester, 'h_words', '撤销打卡');
        _expectHabitButtonTextless(tester, 'h_words');
        habitStreakChecked = streak;
        await ctx.station(
          'item7-habits-done',
          state: '点行尾图标按钮之后：长按提示变「撤销打卡」（实心对勾），连续天数变为 $streak 天',
        );
      });

      await ctx.guard('item7-habits-undone', () async {
        await _openDataCenterModule(ctx, 'habits');
        final action = _habitAction('h_words');
        await _waitFor(tester, action, what: '习惯行尾按钮');
        await _waitUntil(
          tester,
          () => _habitEnabled(tester, 'h_words'),
          what: '行尾按钮可点',
        );
        if (_habitTooltipIs(tester, 'h_words', '撤销打卡')) {
          await ctx.tap(action);
        }
        await _waitUntil(
          tester,
          () => _habitTooltipIs(tester, 'h_words', '打卡'),
          what: '行尾按钮的长按提示恢复「打卡」',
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
        _expectHabitTooltip(tester, 'h_words', '打卡');
        _expectHabitButtonTextless(tester, 'h_words');
        await ctx.station(
          'item7-habits-undone',
          state: '再点行尾图标按钮之后：长按提示恢复「打卡」（空心圆），连续天数回到 $streak 天',
        );
      });

      // ── 卡尾快捷操作：记账 / 物品 / 笔记 / 体重（用户 2026-12-07：扩到全部卡片）──
      // 每组三站连着走：卡 → 强确认框 → 确认后的终局；记账多走一遍「取消」。
      // 数据全在内存会话里，用脚本化模型回工具调用造记录（工具名见
      // lib/agent/tools/{ledger,expiry,notes,weight}_tools.dart 的 id）。
      await ctx.guard('d4-ledger-card', () async {
        await ctx.resetToRoot();
        await _sendTool(
          ctx,
          text: '记一笔：午餐 88.8 元（真机走查）',
          callId: 'device-d4-ledger-add',
          tool: 'ledger.add',
          args: <String, Object>{
            'amount': 88.8,
            'category': '餐饮',
            'note': '真机走查记账',
          },
          reply: '已记好这笔账。',
        );
        final card = _lastQuickCard(ctx, CardModule.ledger);
        final id = card.quickRecordId!;
        ledgerQuickId = id;
        final quick = _quickButton(CardModule.ledger, id);
        await ctx.jumpToBottom();
        await _waitFor(tester, quick, what: '记账卡快捷操作');
        await _revealCardAction(ctx, quick);
        expect(
          find.text('已记一笔$_d4LedgerShown'),
          findsOneWidget,
          reason: 'd4-ledger-card：对话里应出现这张记账结果卡',
        );
        expect(
          tester.widget<TextButton>(quick).onPressed,
          isNotNull,
          reason: 'd4-ledger-card：卡尾「删除这笔」应可点',
        );
        expect(
          _quickText(quick, '删除这笔'),
          findsOneWidget,
          reason: 'd4-ledger-card：按钮文案应为「删除这笔」',
        );
        final stored = await PersistedLedgerRepository(
          session: _memorySession(ctx),
        ).find(id);
        if (stored == null) {
          throw StateError('d4-ledger-card：卡上的记录 id 在内存会话里找不到');
        }
        expect(
          stored.amountCents,
          8880,
          reason: 'd4-ledger-card：内存会话里这一笔应是 88.8 元（8880 分）',
        );
        await ctx.station(
          'd4-ledger-card',
          state: '对话里的记账结果卡：卡尾快捷操作「删除这笔」（记录 $_d4LedgerShown）',
        );
        ctx.log('d4-ledger-card: id=$id amount=${stored.amountCents}');
      });

      await ctx.guard('d4-ledger-confirm', () async {
        final id = ledgerQuickId;
        if (id == null) {
          throw StateError('d4-ledger-confirm：上一站没有留下记账卡 id');
        }
        final quick = _quickButton(CardModule.ledger, id);
        const title = '删除「$_d4LedgerShown」？';
        await _openCardConfirm(ctx, quick, title);
        await ctx.station(
          'd4-ledger-confirm',
          state: '点记账卡尾「删除这笔」后的强确认框：标题点名这一笔（$_d4LedgerShown）',
          arrive: (AppThemeMode mode) => _openCardConfirm(ctx, quick, title),
        );
        expect(
          find.text(title),
          findsOneWidget,
          reason: 'd4-ledger-confirm：确认框标题应点名这一笔',
        );
        expect(
          find.text('将删除记账「$_d4LedgerShown」，相关统计将随之更新。'),
          findsOneWidget,
          reason: 'd4-ledger-confirm：范围正文应点名被删的账目',
        );
        expect(
          find.text('只删这一笔，其他记账不受影响。'),
          findsOneWidget,
          reason: 'd4-ledger-confirm：范围应写明只删这一条',
        );
        expect(
          find.text('删除后可在底部提示消失前撤销。'),
          findsOneWidget,
          reason: 'd4-ledger-confirm：范围应写明限时撤销',
        );
        expect(
          find.byKey(const Key('strong-confirm-cancel')),
          findsOneWidget,
          reason: 'd4-ledger-confirm：强确认框应提供「取消」',
        );
        expect(
          find.widgetWithText(OutlinedButton, '删除这笔记账'),
          findsOneWidget,
          reason: 'd4-ledger-confirm：执行钮应写明对象（不写「确定」）',
        );
      });

      await ctx.guard('d4-ledger-deleted', () async {
        final id = ledgerQuickId;
        if (id == null) {
          throw StateError('d4-ledger-deleted：上一站没有留下记账卡 id');
        }
        final quick = _quickButton(CardModule.ledger, id);
        final repo = PersistedLedgerRepository(session: _memorySession(ctx));
        // ① 取消：记录与卡片都不变（上一站拍完时确认框还开着）。
        await ctx.tap(find.byKey(const Key('strong-confirm-cancel')));
        expect(
          await repo.find(id),
          isNotNull,
          reason: 'd4-ledger-deleted：点取消后记录不该消失',
        );
        expect(quick, findsOneWidget, reason: 'd4-ledger-deleted：取消后按钮仍在');
        expect(
          _quickText(quick, '删除这笔'),
          findsOneWidget,
          reason: 'd4-ledger-deleted：取消后卡片原样（按钮文案不变）',
        );
        expect(
          _quickError(id),
          findsNothing,
          reason: 'd4-ledger-deleted：取消不该产生出错行',
        );
        expect(
          find.text('这笔记账已删除'),
          findsNothing,
          reason: 'd4-ledger-deleted：取消不该出现删除结果',
        );
        expect(
          find.text('已记一笔$_d4LedgerShown'),
          findsOneWidget,
          reason: 'd4-ledger-deleted：取消后卡片本体原样还在',
        );
        // ② 再点一次「删除这笔」进确认框 → 确认。
        await _openCardConfirm(ctx, quick, '删除「$_d4LedgerShown」？');
        await _tapConfirm(ctx, '删除这笔记账');
        await _waitFor(tester, find.text('这笔记账已删除'), what: '删除结果说明');
        await ctx.station(
          'd4-ledger-deleted',
          state: '确认删除之后：记录已不在，按钮收起，原位换成「这笔记账已删除」',
        );
        expect(quick, findsNothing, reason: 'd4-ledger-deleted：成功后按钮收起');
        expect(
          find.text('这笔记账已删除'),
          findsOneWidget,
          reason: 'd4-ledger-deleted：原位应有结果说明',
        );
        expect(
          _quickError(id),
          findsNothing,
          reason: 'd4-ledger-deleted：删除成功不该出现出错行',
        );
        expect(
          await repo.find(id),
          isNull,
          reason: 'd4-ledger-deleted：记录已不在（仓储核实）',
        );
        final remaining = await repo.list();
        expect(
          remaining.any((record) => record.id == id),
          isFalse,
          reason: 'd4-ledger-deleted：记账列表里也没有这一笔',
        );
      });

      await ctx.guard('d4-item-card', () async {
        await ctx.resetToRoot();
        await _sendTool(
          ctx,
          text: '记一件物品：$_d4ItemName，10 天后到期',
          callId: 'device-d4-expiry-add',
          tool: 'expiry.add',
          args: <String, Object>{
            'name': _d4ItemName,
            'directExpiryDate': isoFromToday(10),
          },
          reply: '已记下这件物品。',
        );
        final card = _lastQuickCard(ctx, CardModule.expiry);
        final id = card.quickRecordId!;
        itemQuickId = id;
        final quick = _quickButton(CardModule.expiry, id);
        await ctx.jumpToBottom();
        await _waitFor(tester, quick, what: '物品卡快捷操作');
        await _revealCardAction(ctx, quick);
        expect(
          find.text('已记一件物品 · $_d4ItemName'),
          findsOneWidget,
          reason: 'd4-item-card：对话里应出现这张物品结果卡',
        );
        expect(
          tester.widget<TextButton>(quick).onPressed,
          isNotNull,
          reason: 'd4-item-card：卡尾「已用完」应可点',
        );
        expect(
          _quickText(quick, '已用完'),
          findsOneWidget,
          reason: 'd4-item-card：按钮文案应为「已用完」',
        );
        final stored = await PersistedExpiryRepository(
          session: _memorySession(ctx),
        ).find(id);
        if (stored == null) {
          throw StateError('d4-item-card：卡上的物品 id 在内存会话里找不到');
        }
        expect(
          stored.handledAt,
          isNull,
          reason: 'd4-item-card：点之前这件物品还没被标记为已用完',
        );
        await ctx.station(
          'd4-item-card',
          state: '对话里的物品结果卡：卡尾快捷操作「已用完」（$_d4ItemName）',
        );
      });

      await ctx.guard('d4-item-confirm', () async {
        final id = itemQuickId;
        if (id == null) {
          throw StateError('d4-item-confirm：上一站没有留下物品卡 id');
        }
        final quick = _quickButton(CardModule.expiry, id);
        const title = '要把「$_d4ItemName」标记为已用完吗？';
        await _openCardConfirm(ctx, quick, title);
        await ctx.station(
          'd4-item-confirm',
          state: '点物品卡尾「已用完」后的强确认框：写明退出统计和提醒、物品仍留在台账',
          arrive: (AppThemeMode mode) => _openCardConfirm(ctx, quick, title),
        );
        expect(
          find.text(title),
          findsOneWidget,
          reason: 'd4-item-confirm：确认框应点名这件物品',
        );
        expect(
          find.text('标记后它会退出统计卡和提醒（物品本身仍留在台账里）。'),
          findsOneWidget,
          reason: 'd4-item-confirm：确认框应说清「退出统计和提醒、物品留在台账」',
        );
        expect(
          find.text('之后可以在物品页的「已处理」下看到它。'),
          findsOneWidget,
          reason: 'd4-item-confirm：确认框应说清之后在哪里还能看到',
        );
        expect(
          find.text('此操作不可撤销。'),
          findsOneWidget,
          reason: 'd4-item-confirm：范围应写明不可撤销',
        );
        expect(
          find.widgetWithText(OutlinedButton, '标记为已用完'),
          findsOneWidget,
          reason: 'd4-item-confirm：执行钮应写明动作',
        );
      });

      await ctx.guard('d4-item-done', () async {
        final id = itemQuickId;
        if (id == null) {
          throw StateError('d4-item-done：上一站没有留下物品卡 id');
        }
        final quick = _quickButton(CardModule.expiry, id);
        final repo = PersistedExpiryRepository(session: _memorySession(ctx));
        await _tapConfirm(ctx, '标记为已用完');
        await _waitFor(
          tester,
          find.text('「$_d4ItemName」已标记为已用完'),
          what: '物品标记结果说明',
        );
        await ctx.station(
          'd4-item-done',
          state: '确认之后：物品已标记为已用完（handledAt 已写上），按钮收起，原位换成结果说明',
        );
        expect(quick, findsNothing, reason: 'd4-item-done：成功后按钮收起');
        expect(
          find.text('「$_d4ItemName」已标记为已用完'),
          findsOneWidget,
          reason: 'd4-item-done：原位应有结果说明',
        );
        expect(
          _quickError(id),
          findsNothing,
          reason: 'd4-item-done：标记成功不该出现出错行',
        );
        final saved = await repo.find(id);
        if (saved == null) {
          throw StateError('d4-item-done：物品不该被删掉，台账里要还在');
        }
        expect(
          saved.handledAt,
          todayIso(),
          reason: 'd4-item-done：handledAt 已写上（仓储核实）',
        );
        final active = await repo.list();
        expect(
          active.any((record) => record.id == id),
          isFalse,
          reason: 'd4-item-done：默认列表（不含已处理）里不再出现，即退出统计和提醒',
        );
      });

      await ctx.guard('d4-note-card', () async {
        await ctx.resetToRoot();
        await _sendTool(
          ctx,
          text: '记一条笔记：$_d4NoteTitle',
          callId: 'device-d4-note-add',
          tool: 'notes.add',
          args: <String, Object>{
            'title': _d4NoteTitle,
            'body': '真机走查：卡尾「删除」先弹强确认，确认之后才删。',
          },
          reply: '已记下这条笔记。',
        );
        final card = _lastQuickCard(ctx, CardModule.notes);
        final id = card.quickRecordId!;
        noteQuickId = id;
        final quick = _quickButton(CardModule.notes, id);
        await ctx.jumpToBottom();
        await _waitFor(tester, quick, what: '笔记卡快捷操作');
        await _revealCardAction(ctx, quick);
        expect(
          find.text('已记一条笔记 · $_d4NoteTitle'),
          findsOneWidget,
          reason: 'd4-note-card：对话里应出现这张笔记结果卡',
        );
        expect(
          tester.widget<TextButton>(quick).onPressed,
          isNotNull,
          reason: 'd4-note-card：卡尾「删除」应可点',
        );
        expect(
          _quickText(quick, '删除'),
          findsOneWidget,
          reason: 'd4-note-card：按钮文案应为「删除」',
        );
        final state = await _memorySession(ctx).service.notesStore.loadState();
        expect(
          state.notes.any((note) => note.id == id),
          isTrue,
          reason: 'd4-note-card：卡上的笔记 id 应在内存会话里有一条笔记',
        );
        await ctx.station(
          'd4-note-card',
          state: '对话里的笔记结果卡：卡尾快捷操作「删除」（$_d4NoteTitle）',
        );
      });

      await ctx.guard('d4-note-confirm', () async {
        final id = noteQuickId;
        if (id == null) {
          throw StateError('d4-note-confirm：上一站没有留下笔记卡 id');
        }
        final quick = _quickButton(CardModule.notes, id);
        const title = '删除「$_d4NoteTitle」？';
        await _openCardConfirm(ctx, quick, title);
        await ctx.station(
          'd4-note-confirm',
          state: '点笔记卡尾「删除」后的强确认框：标题点名这条笔记',
          arrive: (AppThemeMode mode) => _openCardConfirm(ctx, quick, title),
        );
        expect(
          find.text(title),
          findsOneWidget,
          reason: 'd4-note-confirm：确认框标题应点名这条笔记',
        );
        expect(
          find.text('将删除笔记「$_d4NoteTitle」。'),
          findsOneWidget,
          reason: 'd4-note-confirm：范围正文应点名被删的笔记',
        );
        expect(
          find.text('笔记没有回收站。'),
          findsOneWidget,
          reason: 'd4-note-confirm：范围应写明没有回收站',
        );
        expect(
          find.text('删除后可在底部提示消失前撤销。'),
          findsOneWidget,
          reason: 'd4-note-confirm：范围应写明限时撤销',
        );
        expect(
          find.widgetWithText(OutlinedButton, '删除这条笔记'),
          findsOneWidget,
          reason: 'd4-note-confirm：执行钮应写明对象（不写「确定」）',
        );
      });

      await ctx.guard('d4-note-deleted', () async {
        final id = noteQuickId;
        if (id == null) {
          throw StateError('d4-note-deleted：上一站没有留下笔记卡 id');
        }
        final quick = _quickButton(CardModule.notes, id);
        final store = _memorySession(ctx).service.notesStore;
        await _tapConfirm(ctx, '删除这条笔记');
        await _waitFor(tester, find.text('这条笔记已删除'), what: '笔记删除结果说明');
        await ctx.station(
          'd4-note-deleted',
          state: '确认删除之后：笔记已不在，按钮收起，原位换成「这条笔记已删除」',
        );
        expect(quick, findsNothing, reason: 'd4-note-deleted：成功后按钮收起');
        expect(
          find.text('这条笔记已删除'),
          findsOneWidget,
          reason: 'd4-note-deleted：原位应有结果说明',
        );
        expect(
          _quickError(id),
          findsNothing,
          reason: 'd4-note-deleted：删除成功不该出现出错行',
        );
        final after = await store.loadState();
        expect(
          after.notes.any((note) => note.id == id),
          isFalse,
          reason: 'd4-note-deleted：笔记已不在（内存会话核实）',
        );
      });

      await ctx.guard('d4-weight-card', () async {
        await ctx.resetToRoot();
        await _sendTool(
          ctx,
          text: '记一次体重：72.3 公斤（真机走查）',
          callId: 'device-d4-weight-add',
          tool: 'weight.add',
          args: <String, Object>{'value': 72.3, 'unit': 'kg'},
          reply: '已记下这次体重。',
        );
        // 体重卡没出现时把现场直接写进站点错误（manifest 会被取回）：卡片状态与最后几条消息。
        final entries = ctx.container.read(chatControllerProvider).entries;
        CardPayload? found;
        for (final entry in entries.reversed) {
          final each = entry.card;
          if (each != null &&
              each.module == CardModule.weight &&
              each.quickRecordId != null) {
            found = each;
            break;
          }
        }
        if (found == null) {
          final dump = entries.reversed
              .take(6)
              .map(
                (entry) =>
                    '${entry.role.name}：${entry.card == null ? "无卡" : "${entry.card!.module.name}/${entry.card!.kind.name}/${entry.card!.status.name}/confirm=${entry.card!.confirm != null}/id=${entry.card!.quickRecordId ?? "无"}/act=${entry.card!.actions.map((a) => a.id).join(",")}"}'
                    '｜${entry.text.length > 30 ? entry.text.substring(0, 30) : entry.text}',
              )
              .join(' ⏎ ');
          throw StateError('d4-weight-card 现场：$dump');
        }
        final card = found;
        final id = card.quickRecordId!;
        weightQuickId = id;
        final quick = _quickButton(CardModule.weight, id);
        await ctx.jumpToBottom();
        await _waitFor(tester, quick, what: '体重卡快捷操作');
        await _revealCardAction(ctx, quick);
        expect(
          find.text('已记一次体重 · $_d4WeightShown'),
          findsOneWidget,
          reason: 'd4-weight-card：对话里应出现这张体重结果卡',
        );
        expect(
          tester.widget<TextButton>(quick).onPressed,
          isNotNull,
          reason: 'd4-weight-card：卡尾「删除记录」应可点',
        );
        expect(
          _quickText(quick, '删除记录'),
          findsOneWidget,
          reason: 'd4-weight-card：按钮文案应为「删除记录」',
        );
        final stored = await PersistedWeightRepository(
          session: _memorySession(ctx),
        ).find(id);
        if (stored == null) {
          throw StateError('d4-weight-card：卡上的体重记录 id 在内存会话里找不到');
        }
        expect(
          stored.grams,
          72300,
          reason: 'd4-weight-card：内存会话里这次应是 72.3 公斤（72300 克）',
        );
        await ctx.station(
          'd4-weight-card',
          state: '对话里的体重结果卡：卡尾快捷操作「删除记录」（$_d4WeightShown）',
        );
      });

      await ctx.guard('d4-weight-confirm', () async {
        final id = weightQuickId;
        if (id == null) {
          throw StateError('d4-weight-confirm：上一站没有留下体重记录 id');
        }
        final quick = _quickButton(CardModule.weight, id);
        const title = '删除「$_d4WeightShown」？';
        await _openCardConfirm(ctx, quick, title);
        await ctx.station(
          'd4-weight-confirm',
          state: '点体重卡尾「删除记录」后的强确认框：标题点名这一条（$_d4WeightShown）',
          arrive: (AppThemeMode mode) => _openCardConfirm(ctx, quick, title),
        );
        expect(
          find.text(title),
          findsOneWidget,
          reason: 'd4-weight-confirm：确认框标题应点名这条记录',
        );
        expect(
          find.text('将删除体重记录「$_d4WeightShown」，相关统计将随之更新。'),
          findsOneWidget,
          reason: 'd4-weight-confirm：范围正文应点名被删的记录',
        );
        expect(
          find.text('只删这一条，其他记录与体重设置不受影响。'),
          findsOneWidget,
          reason: 'd4-weight-confirm：范围应写明只删这一条',
        );
        expect(
          find.text('删除后可在底部提示消失前撤销。'),
          findsOneWidget,
          reason: 'd4-weight-confirm：范围应写明限时撤销',
        );
        expect(
          find.widgetWithText(OutlinedButton, '删除这条体重记录'),
          findsOneWidget,
          reason: 'd4-weight-confirm：执行钮应写明对象（不写「确定」）',
        );
      });

      await ctx.guard('d4-weight-deleted', () async {
        final id = weightQuickId;
        if (id == null) {
          throw StateError('d4-weight-deleted：上一站没有留下体重记录 id');
        }
        final quick = _quickButton(CardModule.weight, id);
        final repo = PersistedWeightRepository(session: _memorySession(ctx));
        await _tapConfirm(ctx, '删除这条体重记录');
        await _waitFor(tester, find.text('这条体重记录已删除'), what: '体重删除结果说明');
        await ctx.station(
          'd4-weight-deleted',
          state: '确认删除之后：体重记录已不在，按钮收起，原位换成「这条体重记录已删除」',
        );
        expect(quick, findsNothing, reason: 'd4-weight-deleted：成功后按钮收起');
        expect(
          find.text('这条体重记录已删除'),
          findsOneWidget,
          reason: 'd4-weight-deleted：原位应有结果说明',
        );
        expect(
          _quickError(id),
          findsNothing,
          reason: 'd4-weight-deleted：删除成功不该出现出错行',
        );
        expect(
          await repo.find(id),
          isNull,
          reason: 'd4-weight-deleted：记录已不在（仓储核实）',
        );
        final remaining = await repo.list();
        expect(
          remaining.any((entry) => entry.id == id),
          isFalse,
          reason: 'd4-weight-deleted：体重记录列表里也没有这一条',
        );
      });
    } finally {
      try {
        await ctx.writeManifest(
          extra: <String, Object>{
            'device': device,
            'summary': _stationSummaries,
            'limitations': _limitations,
            'scope':
                '六项体验优化（第 2~7 条）+ 卡尾快操作扩到记账 / 物品 / 笔记 / 体重'
                '四类卡片（d4-…）真机走查；数据全部来自内存替身',
          },
        );
      } on Object catch (error) {
        _trace('writeManifest failed: $error');
        try {
          ctx.log('writeManifest failed: $error');
        } on Object catch (logError) {
          _trace('run.log 也写不进去：$logError');
        }
      }
      collector.uninstall();
      final finished =
          'walkthrough finished: ${stationLedger.stations.length} stations, '
          '${stationLedger.stations.fold<int>(0, (int n, StationRecord r) => n + r.errors.length)} errors';
      _trace(finished);
      try {
        captureStore.log(finished);
      } on Object catch (error) {
        // 收尾这行只是索引；落盘失败不能把 finally 变成第二个失败点。
        _trace('run.log 收尾行没写成：$error');
      }
    }
    final records = ledger?.stations ?? <StationRecord>[];
    expect(_fatalError, isNull);
    expect(
      [
        for (final record in records)
          for (final e in record.errors) '${record.id} $e',
      ],
      isEmpty,
      reason: '逐站走查发现异常',
    );
    expect(
      records.map((r) => r.id),
      unorderedEquals(_stationSummaries.map((s) => s.split(' ').first)),
      reason: '走查清单必须逐项执行且没有重复',
    );
  }, timeout: const Timeout(Duration(minutes: 30)));
}
