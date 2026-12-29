// ============================================================================
// integration_test/eight_item_device_test.dart —— 八项体验优化与本地工具扩展走查
// ----------------------------------------------------------------------------
// 真机运行时截图写入 cache/redesign-capture/eight-item-device；业务数据由
// redesign_capture_support.dart 的 FakeRawStore / StorageSession 全程保存在内存。
// 整轮只有一个 testWidgets；每个站点由 guard 隔离，station 自动浅 / 深截图，
// guard 结束后 checkpoint 增量刷新 manifest.json 与 overflow-sweep.json。
// ============================================================================
import 'dart:async' show FutureOr;
import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/agent/cards.dart'
    show CardKind, CardModule, CardPayload;
import 'package:cc_helper_app/agent/domain_models.dart' show WeightEntry;
import 'package:cc_helper_app/agent/persisted_data.dart'
    show PersistedWeightRepository, StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show chatControllerProvider, storageSessionProvider;
import 'package:cc_helper_app/core_logic/habit/habit.dart' show habitStreak;
import 'package:cc_helper_app/core_logic/weight/weight.dart'
    show weightAxisTicks, weightTrendPoints;
import 'package:cc_helper_app/data_center/data_center_controller.dart'
    show habitsListProvider, weightListProvider;
import 'package:cc_helper_app/data_center/data_center_widgets.dart'
    show DataCenterChip;
import 'package:cc_helper_app/data_center/weight_trend_chart.dart'
    show weightTickLabels;
import 'package:cc_helper_app/ai/llm_client.dart'
    show Done, LlmEvent, TextDelta;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../test/support/mocks.dart' show toolCallEvents;
import 'redesign_capture_support.dart';

const String _fakeApiKey = 'sk-eight-item-device-memory-only';

const List<String> _stationSummaries = <String>[
  'e1-schedule-clean — 日程页首屏；顶部区段正常',
  'e1-schedule-clean-bottom — 日程页滚到底；断言「今天的习惯」之后直接结束、没有「查看全部记录与未安排待办」',
  'e3-schedule-habit-toggle — 日程页对习惯行尾按钮打卡、撤销；断言已打卡仍在今日列表、存储变化并恢复；截图保留已打卡态',
  'e3-chat-habit-card — 对话触发习惯查询卡；卡片内打卡、撤销；断言内存打卡记录与按钮状态往返变化',
  'e4-weight-detail — 体重列表进入记录详情；断言详情底部没有「到对话中修改这条」',
  'e5-weight-trend — 体重列表预置跨 45 天记录；断言趋势图渲染且 30 天、90 天、全部区间切换无异常',
  'e5-weight-trend-narrow — 体重波动不足 1 公斤；断言纵轴刻度标签互不重复且带小数、图例齐全',
  'e5-weight-trend-crowded — 三条记录里后两条隔一天、首点落在最高刻度上；断言图表渲染，横轴标签是否跳过由主控放大截图核对；截图后恢复原记录',
  'e6-habit-detail — 习惯列表进入习惯详情；顶部字段与打卡历史日历',
  'e6-habit-detail-bottom — 习惯详情滚到底；断言页尾只有打卡动作、没有「到对话中修改这条」',
  'e7-habit-backfill — 习惯详情日历补打昨天；断言日期在创建日范围内、内存落库且连续天数增长',
  'e8-note-editor-blank — 新增笔记空白画布；只有标题占位、日期与 0 字、正文占位',
  'e8-note-editor — 新增笔记页；断言无旧提示、字数实时更新、保存后内存笔记存在',
  'e2-tools-catalog — 本地工具分类目录；搜索房贷与科学计算器均命中',
  'e2-tools-kit-calc — 原版房贷计算器输入金额、年限、利率并计算出等额本息结果',
  'e2-tools-catalog-recent — 用过一个工具后回到目录；断言出现「最近使用」快捷入口',
  'e2-tools-catalog-list — 清空搜索后滚到工具列表底部；断言列表能走到底',
  'e2-tools-wooden-extra — 木函科学计算器输入表达式并计算出数值结果',
];

const List<String> _limitations = <String>[
  '所有业务数据、设置轻偏好、模型响应均来自内存替身；不验证真实文件写入、真实网络或系统通知。',
  '截图为 Flutter 根部 RepaintBoundary 内容，不包含系统状态栏与软键盘图层。',
  '双主题只通过应用浅 / 深状态机切换，不修改系统主题。',
  '本轮只走查各站点指定的正向操作；历史卡片与工具的异常输入分支由对应组件测试覆盖。',
];

Finder _key(String value) => find.byKey(Key(value));

Finder _toolTile(String title) => find.byWidgetPredicate(
  (Widget widget) =>
      widget is ListTile &&
      widget.title is Text &&
      (widget.title! as Text).data == title,
);

Finder _scheduleHabitRow(String habitId) => _key('today-habits-$habitId');

Finder _scheduleReason(String habitId, String status) => find.descendant(
  of: _scheduleHabitRow(habitId),
  matching: find.textContaining(status),
);

Future<void> _waitFor(
  WidgetTester tester,
  Finder finder, {
  required String what,
  int seconds = 15,
}) async {
  final deadline = DateTime.now().add(Duration(seconds: seconds));
  while (finder.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  if (finder.evaluate().isEmpty) {
    throw StateError('$what 等待超过 $seconds 秒');
  }
}

Future<void> _waitUntil(
  WidgetTester tester,
  FutureOr<bool> Function() predicate, {
  required String what,
  int seconds = 15,
}) async {
  final deadline = DateTime.now().add(Duration(seconds: seconds));
  while (!await predicate() && DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  if (!await predicate()) throw StateError('$what 等待超过 $seconds 秒');
}

/// 滚到主滚动视图真正的底部。
///
/// 惰性列表的 `maxScrollExtent` 会随新子项构建继续增长，贴底一两次未必到底；
/// 这里反复贴底直到位置稳定，保证列表末尾的子树确实已构建、可断言、可入镜。
Future<void> _scrollToEnd(CaptureContext context) async {
  for (var round = 0; round < 6; round++) {
    await context.jumpToBottom();
    final position = context.primaryScrollable()?.position;
    if (position == null) throw StateError('scrollToEnd: 页面上没有主滚动视图');
    if (position.pixels >= position.maxScrollExtent - 1) return;
  }
  throw StateError('scrollToEnd: 贴底 6 轮后滚动位置仍未稳定');
}

Future<void> _openModuleList(CaptureContext context, String title) async {
  await context.resetToRoot();
  await context.pushNamed('/data-center');
  final entry = _key('dc-entry-row-$title');
  await _waitFor(context.tester, entry, what: '数据中心 $title 入口');
  await context.tap(find.ancestor(of: entry, matching: find.byType(InkWell)));
  await _waitFor(context.tester, _key('data-center-list'), what: '$title 列表');
}

Future<void> _openHabitDetail(CaptureContext context, String habitId) async {
  await _openModuleList(context, 'habits');
  final row = _key('dc-row-container-$habitId');
  await _waitFor(context.tester, row, what: '习惯行 $habitId');
  await context.tap(find.ancestor(of: row, matching: find.byType(InkWell)));
  await _waitFor(context.tester, _key('dc-detail-fields-card'), what: '习惯详情字段');
}

Future<void> _openWeightDetail(CaptureContext context) async {
  await _openModuleList(context, 'weight');
  final session = _memorySession(context);
  final entries = await PersistedWeightRepository(session: session).list();
  if (entries.length < 5) throw StateError('体重详情预置记录不足 5 条');
  final row = _key('dc-row-container-${entries.first.id}');
  await _waitFor(context.tester, row, what: '体重列表首条记录');
  await context.tap(find.ancestor(of: row, matching: find.byType(InkWell)));
  await _waitFor(context.tester, _key('dc-detail-fields-card'), what: '体重详情字段');
}

StorageSession _memorySession(CaptureContext context) =>
    context.container.read(storageSessionProvider);

/// 把内存里的体重记录整体换成 [records]（先清空再逐条写入）。
Future<void> _replaceWeights(
  CaptureContext context,
  List<(int, int)> records,
) async {
  final repo = PersistedWeightRepository(session: _memorySession(context));
  for (final entry in await repo.list()) {
    await repo.remove(entry.id);
  }
  for (final (offset, grams) in records) {
    await repo.add(
      WeightEntry(id: '', grams: grams, dateKey: isoFromToday(offset)),
    );
  }
}

Future<bool> _hasHabitCheckIn(
  CaptureContext context,
  String habitId,
  String dateKey,
) async {
  final state = await _memorySession(context).service.habitsStore.loadState();
  return state.checkins.any(
    (checkin) => checkin.habitId == habitId && checkin.dateKey == dateKey,
  );
}

List<Map<String, dynamic>> _checkInMaps(CaptureContext context) =>
    context.container
        .read(habitsListProvider)
        .value
        ?.value
        ?.checkins
        .map(
          (checkin) => <String, dynamic>{
            'habitId': checkin.habitId,
            'dateKey': checkin.dateKey,
            'updatedAt': checkin.updatedAt,
          },
        )
        .toList() ??
    <Map<String, dynamic>>[];

int _streak(CaptureContext context, String habitId) {
  final data = context.container.read(habitsListProvider).value?.value;
  if (data == null) throw StateError('习惯列表尚未就绪');
  final habit = data.habits.firstWhere((item) => item.id == habitId);
  return habitStreak(habit.toMap(), _checkInMaps(context), data.todayKey);
}

Finder _quickButton(CardModule module, String id) =>
    _key('card-quick-${module.name}-$id');

Finder _quickColumn(Finder quick) =>
    find.ancestor(of: quick, matching: find.byType(Column)).first;

Finder _quickText(Finder quick, String text) =>
    find.descendant(of: _quickColumn(quick), matching: find.text(text));

CardPayload _lastHabitCard(CaptureContext context) {
  final entries = context.container.read(chatControllerProvider).entries;
  for (final entry in entries.reversed) {
    final card = entry.card;
    if (card != null &&
        card.module == CardModule.habits &&
        card.kind == CardKind.query &&
        card.rows.any((row) => row.payload['id'] is String)) {
      return card;
    }
  }
  throw StateError('对话中没有习惯查询卡');
}

Future<void> _sendHabitQuery(CaptureContext context) async {
  await context.send(
    '查看背 20 个单词这个习惯',
    toolResponse: toolCallEvents(
      'eight-device-habit-query',
      'habit.query',
      <String, Object>{'keyword': '背 20 个单词'},
    ),
    continuation: const <LlmEvent>[TextDelta('这是本地习惯查询结果。'), Done()],
  );
}

String? _outputDir;
String? _fatalError;
CaptureLedger? _captureLedger;

Future<String> _resolveOutputDir() async {
  Directory base;
  try {
    base = await getApplicationCacheDirectory();
  } on Object {
    base = await getTemporaryDirectory();
  }
  return '${base.path}/redesign-capture/eight-item-device';
}

void _trace(String message) {
  try {
    stderr.writeln('[eight-item] $message');
  } on Object {
    // 平台日志不可用时不改变走查结果。
  }
}

Future<CaptureStore> _openOutput() async {
  try {
    final opened = await CaptureStore.open(subdir: 'eight-item-device');
    _outputDir = opened.devicePath;
    return opened;
  } on Object catch (error, stack) {
    _fatalError = '打开八项走查产物目录失败：$error';
    _trace('$_fatalError\n$stack');
    rethrow;
  }
}

Future<void> _writeFallbackArtifacts(String done) async {
  final dirPath = _outputDir;
  if (dirPath == null) return;
  try {
    final dir = Directory(dirPath);
    await dir.create(recursive: true);
    const encoder = JsonEncoder.withIndent('  ');
    final ledger = _captureLedger;
    await File('$dirPath/manifest.json').writeAsString(
      encoder.convert(<String, Object>{
        'summary': _stationSummaries,
        'limitations': _limitations,
        'stations': <Map<String, Object?>>[
          for (final record in ledger?.stations ?? <StationRecord>[])
            record.toJson(),
        ],
      }),
      flush: true,
    );
    await File('$dirPath/overflow-sweep.json').writeAsString(
      encoder.convert(<String, Object>{
        'collectorTotal': ledger?.collector.records.length ?? 0,
        'overflowCount': ledger?.collector.records.length ?? 0,
        'otherErrors': ledger?.collector.otherErrors ?? <String>[],
        'stations': <Map<String, Object>>[
          for (final record in ledger?.sweeps ?? <SweepRecord>[])
            record.toJson(),
        ],
      }),
      flush: true,
    );
    await File(
      '$dirPath/run.log',
    ).writeAsString('[eight-item] fallback artifacts written\n', flush: true);
    await File('$dirPath/done.json').writeAsString(done, flush: true);
  } on Object catch (error, stack) {
    _trace('fallback evidence write failed: $error\n$stack');
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  CaptureStore? store;
  CaptureLedger? ledger;
  OverflowCollector? collector;

  tearDownAll(() async {
    final stations = ledger?.stations ?? <StationRecord>[];
    final failed =
        stations.fold<int>(
          0,
          (int count, StationRecord record) => count + record.errors.length,
        ) +
        (_fatalError == null ? 0 : 1);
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

    final opened = store;
    if (opened != null) {
      try {
        await ledger?.flush();
        opened.log(
          'walkthrough finished: ${stations.length} stations, $failed errors',
        );
        await opened.writeText('done.json', done);
        return;
      } on Object catch (error, stack) {
        _trace('常规收尾写入失败，改用目录直写：$error\n$stack');
      }
    }
    await _writeFallbackArtifacts(done);
    collector?.uninstall();
  });

  testWidgets('八项体验优化与本地工具扩展：真机逐站双主题走查', (WidgetTester tester) async {
    CaptureContext? context;
    try {
      _outputDir = await _resolveOutputDir();
      final captureStore = await _openOutput();
      store = captureStore;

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
      final overflowCollector = OverflowCollector()..install();
      collector = overflowCollector;
      final captureLedger = CaptureLedger(
        store: captureStore,
        collector: overflowCollector,
      )..extra = device;
      ledger = captureLedger;
      _captureLedger = captureLedger;
      captureStore.log('boot: eight-item-device started; ${device.toString()}');

      context = await pumpCaptureApp(
        tester,
        store: captureStore,
        apiKey: _fakeApiKey,
        withData: true,
        sweep: false,
        collector: overflowCollector,
        ledger: captureLedger,
      );
      final ctx = context;

      // 八项优化 1：日程页清洁状态。
      await ctx.guard('e1-schedule-clean', () async {
        await ctx.resetToRoot();
        await ctx.pushNamed('/today');
        await _waitFor(tester, find.text('日常安排'), what: '日程页标题');
        await ctx.station('e1-schedule-clean', state: '日常安排首屏');
      });

      // 八项优化 1（页尾）：日程页是惰性 ListView，底部入口若还在只会在列表末尾；
      // 不滚动时「找不到」是空过的，必须滚到底再断言。
      await ctx.guard('e1-schedule-clean-bottom', () async {
        await _scrollToEnd(ctx);
        await _waitFor(tester, find.text('今天的习惯'), what: '日程页底部习惯小节');
        // 已打卡的「晨间拉伸」排在习惯小节最后，它入镜即证明已到列表末尾。
        expect(
          find.text('晨间拉伸 10 分钟').hitTestable(),
          findsOneWidget,
          reason: 'e1：滚到底后最后一行习惯在视口内，确认已到达日程列表末尾',
        );
        expect(
          find.text('查看全部记录与未安排待办'),
          findsNothing,
          reason: 'e1：日程页滚到底后也不应出现查看全部入口',
        );
        await ctx.station(
          'e1-schedule-clean-bottom',
          state: '日程页滚到底：「今天的习惯」小节之后直接结束，没有「查看全部记录与未安排待办」',
        );
      });

      // 八项优化 3：日程行尾习惯按钮打卡，已打卡行仍留在今日列表。
      const scheduleHabitId = 'h_sleep';
      const scheduleHabitTitle = '23 点前放下手机';
      final scheduleTodayKey = isoFromToday(0);
      await ctx.guard('e3-schedule-habit-toggle', () async {
        final habitsRead = await ctx.container.read(habitsListProvider.future);
        if (habitsRead.failed || habitsRead.value == null) {
          throw StateError('日程习惯内存数据未就绪');
        }
        if (!habitsRead.value!.habits.any(
          (habit) => habit.id == scheduleHabitId,
        )) {
          throw StateError('日程习惯预置项不存在：$scheduleHabitId');
        }
        await ctx.resetToRoot();
        await ctx.pushNamed('/today');
        await _waitFor(tester, _key('schedule-list'), what: '日程列表');
        // 日程页是惰性 ListView，「今天的习惯」在首屏之下：先滚到习惯行尾按钮，
        // 再等标题与行（不滚动时这段子树根本没构建，等再久也不会出现）。
        final action = _key('schedule-habit-action-$scheduleHabitId');
        await ctx.scrollUntilVisible(action);
        await _waitFor(tester, find.text(scheduleHabitTitle), what: '日程习惯标题');
        final scheduleRow = _scheduleHabitRow(scheduleHabitId);
        await _waitFor(tester, scheduleRow, what: '日程习惯行');
        expect(find.text('今天的习惯'), findsOneWidget, reason: 'e3 日程：今天区间列出习惯小节');
        expect(
          await _hasHabitCheckIn(ctx, scheduleHabitId, scheduleTodayKey),
          isFalse,
          reason: 'e3 日程：打卡前内存存储中没有今天的记录',
        );
        await ctx.tap(action);
        await _waitUntil(
          tester,
          () => _scheduleReason(
            scheduleHabitId,
            '习惯 · 今天已打卡',
          ).evaluate().isNotEmpty,
          what: '日程显示习惯今天已打卡',
        );
        final checkedAction = _key('schedule-habit-action-$scheduleHabitId');
        await _waitFor(tester, checkedAction, what: '已打卡习惯行尾动作');
        expect(
          _key('today-habits-$scheduleHabitId'),
          findsOneWidget,
          reason: 'e3 日程：已打卡习惯仍留在今日列表',
        );
        expect(
          await _hasHabitCheckIn(ctx, scheduleHabitId, isoFromToday(0)),
          isTrue,
          reason: 'e3 日程：打卡应写入同一内存会话',
        );
        // 取景：让「今天的习惯」小节标题进画面；打卡后未打卡行排前，再确认
        // 目标行与其行尾按钮仍在视口内（截图必须拍到已打卡的那一行）。
        await tester.ensureVisible(find.text('今天的习惯'));
        await tester.pumpAndSettle();
        expect(
          action.hitTestable(),
          findsOneWidget,
          reason: 'e3 日程：已打卡习惯的行尾按钮应留在视口内供截图核对',
        );
        expect(
          find.text(scheduleHabitTitle).hitTestable(),
          findsOneWidget,
          reason: 'e3 日程：已打卡习惯标题应留在视口内供截图核对',
        );
        await ctx.station(
          'e3-schedule-habit-toggle',
          state: '日程里的「23 点前放下手机」已打卡且仍留在今日列表',
        );
        await ctx.tap(action);
        await _waitUntil(
          tester,
          () => _scheduleReason(
            scheduleHabitId,
            '习惯 · 今天未打卡',
          ).evaluate().isNotEmpty,
          what: '日程显示习惯今天未打卡',
        );
        expect(
          await _hasHabitCheckIn(ctx, scheduleHabitId, isoFromToday(0)),
          isFalse,
          reason: 'e3 日程：撤销后内存存储中的今天记录应移除',
        );
        expect(
          _key('today-habits-$scheduleHabitId'),
          findsOneWidget,
          reason: 'e3 日程：撤销后习惯仍在今日列表',
        );
      });

      // 八项优化 3：从习惯查询卡直接操作，并核对卡片状态与存储往返。
      const chatHabitId = 'h_words';
      await ctx.guard('e3-chat-habit-card', () async {
        await ctx.resetToRoot();
        await _sendHabitQuery(ctx);
        final card = _lastHabitCard(ctx);
        final row = card.rows.firstWhere(
          (item) => item.payload['id'] == chatHabitId,
        );
        final quick = _quickButton(CardModule.habits, chatHabitId);
        await ctx.jumpToBottom();
        await _waitFor(tester, quick, what: '查询卡习惯快捷操作');
        await ctx.scrollUntilVisible(quick, delta: -240);
        expect(row.title, '背 20 个单词');
        expect(
          _quickText(quick, '今天未打卡'),
          findsOneWidget,
          reason: 'e3 对话：查询卡快捷操作初始状态为今天未打卡',
        );
        expect(
          await _hasHabitCheckIn(ctx, chatHabitId, isoFromToday(0)),
          isFalse,
          reason: 'e3 对话：点击前存储中无今天的打卡',
        );
        await ctx.tap(quick);
        await _waitFor(tester, _quickText(quick, '撤销打卡'), what: '查询卡撤销打卡按钮');
        expect(
          _quickText(quick, '今天已打卡'),
          findsOneWidget,
          reason: 'e3 对话：点卡片打卡后状态变为今天已打卡',
        );
        expect(
          await _hasHabitCheckIn(ctx, chatHabitId, isoFromToday(0)),
          isTrue,
          reason: 'e3 对话：卡片打卡写入内存存储',
        );
        await ctx.station(
          'e3-chat-habit-card',
          state: '对话习惯查询卡直接打卡；状态与内存记录均已更新',
        );
        await ctx.tap(quick);
        await _waitFor(tester, _quickText(quick, '打卡'), what: '查询卡打卡按钮恢复');
        expect(
          _quickText(quick, '今天未打卡'),
          findsOneWidget,
          reason: 'e3 对话：撤销后卡片恢复今天未打卡',
        );
        expect(
          await _hasHabitCheckIn(ctx, chatHabitId, isoFromToday(0)),
          isFalse,
          reason: 'e3 对话：撤销后内存存储中的今天记录移除',
        );
      });

      // 八项优化 4：体重详情页不再提供跳回对话的页脚出口。
      await ctx.guard('e4-weight-detail', () async {
        await _openWeightDetail(ctx);
        expect(
          _key('dc-detail-footer'),
          findsNothing,
          reason: 'e4：体重详情底部不应渲染详情页脚',
        );
        expect(
          find.text('到对话中修改这条'),
          findsNothing,
          reason: 'e4：体重详情不应显示到对话中修改这条',
        );
        await ctx.station('e4-weight-detail', state: '体重记录详情页；没有对话修改页脚');
      });

      // 八项优化 5：预置超过 40 天跨度的记录，验证趋势图和三个区间。
      await ctx.guard('e5-weight-trend', () async {
        final repo = PersistedWeightRepository(session: _memorySession(ctx));
        for (final (offset, grams) in const <(int, int)>[
          (-45, 74200),
          (-36, 73800),
          (-24, 73100),
          (-18, 72700),
          (-7, 71900),
        ]) {
          await repo.add(
            WeightEntry(id: '', grams: grams, dateKey: isoFromToday(offset)),
          );
        }
        ctx.container.invalidate(weightListProvider);
        await _openModuleList(ctx, 'weight');
        await ctx.tap(_key('dc-trend'));
        await _waitFor(tester, _key('weight-trend-card'), what: '体重趋势卡');
        expect(
          _key('weight-trend-chart'),
          findsOneWidget,
          reason: 'e5：至少两条数据时应渲染趋势图',
        );
        final data = ctx.container.read(weightListProvider).value?.value;
        expect(data, isNotNull, reason: 'e5：体重列表读到内存记录');
        expect(data!.entries.length, greaterThanOrEqualTo(11));
        final dates = data.entries.map((entry) => entry.dateKey).toList()
          ..sort();
        expect(
          DateTime.parse(dates.last)
              .difference(DateTime.parse(dates.first))
              .inDays,
          greaterThanOrEqualTo(40),
          reason: 'e5：体重数据至少跨 40 天',
        );
        for (final (suffix, label) in const <(String, String)>[
          ('30', '近 30 天记录'),
          ('90', '近 90 天记录'),
          ('all', '全部记录'),
        ]) {
          await ctx.tap(_key('weight-trend-range-$suffix'));
          expect(
            find.textContaining(label),
            findsOneWidget,
            reason: 'e5：切换 $label 后趋势范围文案同步更新',
          );
          final rangeCount = tester
              .widget<Text>(_key('weight-trend-count'))
              .data;
          expect(
            rangeCount,
            contains(label),
            reason: 'e5：图表计数应反映切换后的 $label 范围',
          );
          expect(
            _key('weight-trend-chart'),
            findsOneWidget,
            reason: 'e5：切换 $label 后图表仍渲染',
          );
          expect(
            tester.takeException(),
            isNull,
            reason: 'e5：切换 $label 无 Flutter 异常',
          );
        }
        // 取景：回到列表顶部，标题、区间按钮、摘要与趋势图整卡入镜
        //（逐个点区间按钮时 ensureVisible 会把列表滚到按钮贴顶）。
        await ctx.jumpTo(0);
        expect(
          find.text('体重趋势').hitTestable(),
          findsOneWidget,
          reason: 'e5：趋势卡标题应回到视口内供截图核对',
        );
        expect(
          _key('weight-trend-chart').hitTestable(),
          findsOneWidget,
          reason: 'e5：趋势图应在视口内供截图核对',
        );
        await ctx.station(
          'e5-weight-trend',
          state: '体重趋势图（独立页面）；已依次切换 30 天、90 天与全部区间',
        );
      });

      // 八项优化 5 补充：体重波动不足 1 公斤时刻度不到 1 公斤一档，
      // 纵轴标签要带小数才不会重复。
      await ctx.guard('e5-weight-trend-narrow', () async {
        await _replaceWeights(ctx, const <(int, int)>[
          (-22, 72150),
          (-15, 72300),
          (-9, 72600),
          (-5, 72200),
          (0, 72400),
        ]);
        ctx.container.invalidate(weightListProvider);
        await _openModuleList(ctx, 'weight');
        await ctx.tap(_key('dc-trend'));
        await _waitFor(tester, _key('weight-trend-card'), what: '窄幅体重趋势卡');
        expect(
          tester.widget<Text>(_key('weight-trend-count')).data,
          contains('近 30 天记录 5 条'),
          reason: 'e5 窄幅：内存里只有本站预置的 5 条',
        );
        final data = ctx.container.read(weightListProvider).value?.value;
        expect(data, isNotNull, reason: 'e5 窄幅：体重列表读到内存记录');
        final records = <Map<String, dynamic>>[
          for (final entry in data!.entries)
            <String, dynamic>{
              'id': entry.id,
              'date': entry.dateKey,
              'createdAt': 0,
              'weightG': entry.grams,
            },
        ];
        final points = weightTrendPoints(records, 30, isoFromToday(0));
        final grams = points.map((point) => point['grams'] as int).toList()
          ..sort();
        expect(
          grams.last - grams.first,
          lessThan(1000),
          reason: 'e5 窄幅：全部记录落在 1 公斤以内',
        );
        final labels = weightTickLabels(
          weightAxisTicks(grams.first, grams.last, 4),
          'kg',
        );
        expect(
          labels.toSet().length,
          labels.length,
          reason: 'e5 窄幅：纵轴刻度标签互不重复：$labels',
        );
        expect(
          labels.every((label) => label.contains('.')),
          isTrue,
          reason: 'e5 窄幅：不足 1 公斤一档的刻度标签带小数：$labels',
        );
        for (final label in const <String>['记录', '最近 7 条均值']) {
          expect(
            find.text(label),
            findsOneWidget,
            reason: 'e5 窄幅：图例应有「$label」',
          );
        }
        expect(
          _key('weight-trend-legend-record'),
          findsOneWidget,
          reason: 'e5 窄幅：记录的图例样例是与数据点同形的圆环',
        );
        expect(tester.takeException(), isNull, reason: 'e5 窄幅：渲染无 Flutter 异常');
        await ctx.jumpTo(0);
        expect(
          _key('weight-trend-chart').hitTestable(),
          findsOneWidget,
          reason: 'e5 窄幅：趋势图应在视口内供截图核对',
        );
        await ctx.station(
          'e5-weight-trend-narrow',
          state: '体重波动不足 1 公斤；纵轴刻度带小数，图例与图上标记同形',
        );
      });

      // 八项优化 5 补充：记录集中在近期时，横轴相邻两个日期标签会互相压住，
      // 放不下的不标；首点落在最高一档刻度上，顺带核对圆环不压刻度字。
      await ctx.guard('e5-weight-trend-crowded', () async {
        await _replaceWeights(ctx, const <(int, int)>[
          (-12, 74000),
          (-2, 71500),
          (-1, 71800),
        ]);
        ctx.container.invalidate(weightListProvider);
        await _openModuleList(ctx, 'weight');
        await ctx.tap(_key('dc-trend'));
        await _waitFor(tester, _key('weight-trend-card'), what: '日期拥挤的体重趋势卡');
        final data = ctx.container.read(weightListProvider).value?.value;
        expect(data, isNotNull, reason: 'e5 拥挤：体重列表读到内存记录');
        final dates = data!.entries.map((entry) => entry.dateKey).toList()
          ..sort();
        expect(dates, hasLength(3), reason: 'e5 拥挤：内存里只有本站预置的 3 条');
        expect(
          DateTime.parse(dates[2]).difference(DateTime.parse(dates[1])).inDays,
          1,
          reason: 'e5 拥挤：后两条记录只隔一天，中间的日期标签必然放不下',
        );
        expect(
          tester.widget<Text>(_key('weight-trend-count')).data,
          contains('近 30 天记录 3 条'),
          reason: 'e5 拥挤：图表计数反映本站的 3 条记录',
        );
        expect(
          _key('weight-trend-chart'),
          findsOneWidget,
          reason: 'e5 拥挤：图表照常渲染',
        );
        expect(
          find.text('最近 7 条均值'),
          findsOneWidget,
          reason: 'e5 拥挤：三条记录时图例含均值',
        );
        expect(tester.takeException(), isNull, reason: 'e5 拥挤：渲染无 Flutter 异常');
        await ctx.jumpTo(0);
        expect(
          _key('weight-trend-chart').hitTestable(),
          findsOneWidget,
          reason: 'e5 拥挤：趋势图应在视口内供截图核对',
        );
        await ctx.station(
          'e5-weight-trend-crowded',
          state: '三条记录、后两条隔一天；首点落在最高刻度上',
        );
        // 后面的站点不再读体重，仍把记录恢复成走查到这里之前的 11 条。
        await _replaceWeights(ctx, const <(int, int)>[
          (-45, 74200),
          (-36, 73800),
          (-30, 73400),
          (-24, 73100),
          (-24, 72900),
          (-18, 72700),
          (-17, 72500),
          (-10, 72100),
          (-7, 71900),
          (-4, 71800),
          (0, 71500),
        ]);
        ctx.container.invalidate(weightListProvider);
      });

      // 八项优化 6：习惯详情同样取消底部对话修改出口。
      await ctx.guard('e6-habit-detail', () async {
        await _openHabitDetail(ctx, 'h_words');
        expect(
          _key('dc-detail-fields-card'),
          findsOneWidget,
          reason: 'e6：习惯详情字段卡',
        );
        await ctx.station('e6-habit-detail', state: '习惯详情页顶部：字段与打卡历史日历');
      });

      // 八项优化 6（页尾）：详情是惰性 ListView，对话修改页脚若还在只会在列表
      // 末尾；滚到底让页尾子树真正构建后再断言，并拍下页尾实际内容。
      await ctx.guard('e6-habit-detail-bottom', () async {
        await _scrollToEnd(ctx);
        await _waitFor(tester, _key('habit-daily-toggle'), what: '习惯详情页尾打卡按钮');
        expect(
          _key('habit-daily-toggle').hitTestable(),
          findsOneWidget,
          reason: 'e6：滚到底后页尾打卡按钮可见，确认已到达列表末尾',
        );
        expect(
          _key('dc-detail-footer'),
          findsNothing,
          reason: 'e6：习惯详情滚到底后也不应渲染详情页脚',
        );
        expect(
          find.text('到对话中修改这条'),
          findsNothing,
          reason: 'e6：习惯详情滚到底后也不应显示到对话中修改这条',
        );
        await ctx.station(
          'e6-habit-detail-bottom',
          state: '习惯详情滚到底：页尾只有今天打卡 / 撤销今天打卡，没有「到对话中修改这条」',
        );
      });

      // 八项优化 7：在创建日到今天的范围内补记昨天，连续天数应增长。
      await ctx.guard('e7-habit-backfill', () async {
        const habitId = 'h_sleep';
        await _openHabitDetail(ctx, habitId);
        final data = ctx.container.read(habitsListProvider).value?.value;
        if (data == null) throw StateError('e7：习惯列表数据未就绪');
        final habit = data.habits.firstWhere((item) => item.id == habitId);
        final yesterday = isoFromToday(-1);
        expect(
          yesterday.compareTo(habit.createdAtLocalDay),
          greaterThanOrEqualTo(0),
          reason: 'e7：昨天不早于该习惯创建日',
        );
        final before = _streak(ctx, habitId);
        final dayCell = _key('habit-calendar-$yesterday');
        await _waitFor(tester, dayCell, what: '习惯日历昨天格');
        await ctx.tap(dayCell);
        await _waitUntil(
          tester,
          () => _hasHabitCheckIn(ctx, habitId, yesterday),
          what: '昨天补卡写入内存存储',
        );
        await _waitUntil(
          tester,
          () => ctx.container.read(habitsListProvider).value?.value != null,
          what: '习惯列表刷新',
        );
        final after = _streak(ctx, habitId);
        expect(after, greaterThan(before), reason: 'e7：补打昨天后连续天数应增长');
        expect(
          await _hasHabitCheckIn(ctx, habitId, yesterday),
          isTrue,
          reason: 'e7：昨天补卡确实落入同一内存会话',
        );
        expect(
          tester
              .widget<Semantics>(_key('habit-calendar-semantics-$yesterday'))
              .properties
              .label,
          '$yesterday，已打卡',
          reason: 'e7：对应的日历格必须更新为已打卡',
        );
        await ctx.station(
          'e7-habit-backfill',
          state: '习惯详情日历已补打昨天；内存记录存在，连续天数从 $before 增至 $after',
        );
      });

      // 八项优化 8：新笔记编辑画布、实时字数与命令层保存。
      await ctx.guard('e8-note-editor', () async {
        await _openModuleList(ctx, 'notes');
        await ctx.tap(_key('dc-add'));
        await _waitFor(tester, _key('note-editor-title'), what: '笔记标题输入框');
        expect(find.textContaining('保存即校验并落盘'), findsNothing);
        expect(find.textContaining('Unicode码点'), findsNothing);
        // 空白画布先拍一张：占位符、日期与 0 字是对照参考页（小米笔记新建页）的形态。
        await ctx.hideKeyboard();
        expect(find.text('标题（可空）'), findsOneWidget, reason: 'e8：空白画布只有标题占位');
        expect(find.text('开始书写'), findsOneWidget, reason: 'e8：空白画布只有正文占位');
        expect(
          find.textContaining('0字'),
          findsOneWidget,
          reason: 'e8：空白画布元信息显示 0 字',
        );
        await ctx.station(
          'e8-note-editor-blank',
          state: '新增笔记空白画布：仅「标题」占位、日期与 0 字、正文占位「开始书写」',
        );
        final title = _key('note-editor-title');
        final body = _key('note-editor-body');
        await ctx.type(title, '走查笔记');
        await ctx.type(body, '正文🙂');
        await ctx.hideKeyboard();
        final metadata =
            tester.widget<Text>(_key('note-editor-metadata')).data ?? '';
        expect(
          metadata,
          contains('3字'),
          reason: 'e8：正文的两个汉字与一个表情按 Unicode 码点实时计为 3 字',
        );
        expect(
          tester.takeException(),
          isNull,
          reason: 'e8：编辑画布输入后无 Flutter 异常',
        );
        await ctx.station(
          'e8-note-editor',
          state: '新增笔记画布：标题与正文已输入，实时正文码点数为 3，未出现旧提示',
        );
        await ctx.tap(_key('dc-form-save'));
        await _waitFor(tester, find.text('走查笔记'), what: '保存后笔记列表标题');
        final notes = await _memorySession(ctx).service.notesStore.loadState();
        expect(
          notes.notes.any(
            (note) => note.title == '走查笔记' && note.body == '正文🙂',
          ),
          isTrue,
          reason: 'e8：保存成功后标题和正文都在内存笔记仓储中',
        );
      });

      // 本地工具目录：分类齐全，两个关键字都能命中。
      await ctx.guard('e2-tools-catalog', () async {
        await ctx.resetToRoot();
        await ctx.pushNamed('/tools');
        await ctx.tap(_key('tool-search-toggle'));
        final search = find.byType(TextField).first;
        await _waitFor(tester, search, what: '本地工具搜索框');
        for (final category in const <String>['计算换算', '金融计算', '日常效率', '开发文本']) {
          expect(
            find.descendant(
              of: find.byType(DataCenterChip),
              matching: find.text(category),
            ),
            findsOneWidget,
            reason: 'e2 目录：显示「$category」分类',
          );
        }
        await ctx.type(search, '房贷');
        final mortgageTile = _toolTile('房贷计算器');
        await _waitFor(tester, mortgageTile, what: '房贷计算器目录项');
        expect(mortgageTile, findsOneWidget, reason: 'e2 目录：搜索房贷命中原版计算器');
        await ctx.type(search, '科学计算器');
        final scientificTile = _toolTile('科学计算器');
        await _waitFor(tester, scientificTile, what: '科学计算器目录项');
        expect(
          scientificTile,
          findsOneWidget,
          reason: 'e2 目录：搜索科学计算器命中原版或木函工具',
        );
        await ctx.type(search, '');
        // 取景用目录默认状态：收起搜索框焦点，不把光标与键盘态拍进对照图。
        await ctx.hideKeyboard();
        await ctx.station('e2-tools-catalog', state: '本地工具目录：搜索框、五个分类与离线工具列表');
      });

      // 原版找回工具：房贷计算器输入有效贷款参数并出结果。
      await ctx.guard('e2-tools-kit-calc', () async {
        await ctx.resetToRoot();
        await ctx.pushNamed('/tools');
        await ctx.tap(_key('tool-search-toggle'));
        final search = find.byType(TextField).first;
        await _waitFor(tester, search, what: '本地工具搜索框');
        await ctx.type(search, '房贷');
        final mortgageTile = _toolTile('房贷计算器');
        await _waitFor(tester, mortgageTile, what: '房贷计算器目录项');
        await ctx.tap(mortgageTile);
        await _waitFor(tester, find.text('房贷计算器'), what: '房贷计算器页面');
        Finder field(String label) => find.byWidgetPredicate(
          (Widget widget) =>
              widget is TextField && widget.decoration?.labelText == label,
        );
        await ctx.type(field('贷款金额'), '100');
        await ctx.type(field('贷款年限（年）'), '20');
        await ctx.type(field('年利率（%）'), '3.5');
        await ctx.tap(find.text('计算'));
        await _waitFor(tester, find.text('计算结果'), what: '房贷计算结果');
        expect(
          find.textContaining('等额本息：月供'),
          findsOneWidget,
          reason: 'e2 房贷：有效参数应产生等额本息月供结果',
        );
        expect(
          tester.takeException(),
          isNull,
          reason: 'e2 房贷：计算过程无 Flutter 异常',
        );
        await ctx.station(
          'e2-tools-kit-calc',
          state: '原版房贷计算器：贷款 100 万元、20 年、年利率 3.5%，已生成月供结果',
        );
      });

      // 本地工具目录（续）：用过一个工具后回到目录应出现「最近使用」；
      // 清空搜索后列表能滚到底（34 项离线工具整列排布）。
      await ctx.guard('e2-tools-catalog-recent', () async {
        await ctx.pop();
        final search = find.byType(TextField).first;
        await _waitFor(tester, search, what: '回到本地工具目录');
        // 「最近使用」只在没有搜索词、没有分类筛选时出现，先清空搜索框。
        await ctx.type(search, '');
        await ctx.hideKeyboard();
        await _waitFor(tester, find.text('最近使用'), what: '目录最近使用小节');
        expect(
          find.widgetWithText(ActionChip, '房贷计算器'),
          findsOneWidget,
          reason: 'e2 目录：刚用过的房贷计算器进入最近使用',
        );
        await ctx.station(
          'e2-tools-catalog-recent',
          state: '用过一个工具后回到目录：分类下方出现「最近使用」快捷入口',
        );
      });

      await ctx.guard('e2-tools-catalog-list', () async {
        await _scrollToEnd(ctx);
        await ctx.tapText('已折叠，点一下展开');
        await _scrollToEnd(ctx);
        await _waitFor(tester, _toolTile('摩斯电码'), what: '工具列表最后一项');
        expect(
          _toolTile('摩斯电码').hitTestable(),
          findsOneWidget,
          reason: 'e2 目录：最后一项工具在视口内，确认已滚到列表末尾',
        );
        expect(
          find.text('没有匹配的工具'),
          findsNothing,
          reason: 'e2 目录：清空搜索后列表不应是空态',
        );
        await ctx.station(
          'e2-tools-catalog-list',
          state: '清空搜索后滚到本地工具列表底部：离线工具整列排布、可走到底',
        );
      });

      // 木函新增工具：科学计算器表达式求值并显示结果。
      await ctx.guard('e2-tools-wooden-extra', () async {
        await ctx.resetToRoot();
        await ctx.pushNamed('/tools');
        await ctx.tap(_key('tool-search-toggle'));
        final search = find.byType(TextField).first;
        await _waitFor(tester, search, what: '本地工具搜索框');
        await ctx.type(search, '科学计算器');
        final scientificTile = _toolTile('科学计算器');
        await _waitFor(tester, scientificTile, what: '科学计算器目录项');
        await ctx.tap(scientificTile);
        await _waitFor(tester, _key('expression'), what: '科学计算器输入框');
        await ctx.type(_key('expression'), '2^3+sqrt(9)');
        await ctx.tap(_key('calculate'));
        await _waitFor(tester, _key('tool-result'), what: '科学计算器结果卡');
        final result = tester.widget<SelectableText>(
          find.descendant(
            of: _key('tool-result'),
            matching: find.byType(SelectableText),
          ),
        );
        expect(result.data, '11', reason: 'e2 科学计算器：表达式结果为 11');
        expect(
          tester.takeException(),
          isNull,
          reason: 'e2 科学计算器：求值无 Flutter 异常',
        );
        await ctx.station(
          'e2-tools-wooden-extra',
          state: '木函新增科学计算器：表达式 2 的 3 次方加 3 的平方根，结果为 11',
        );
      });
    } on Object catch (error, stack) {
      _fatalError = '整轮走查执行异常：$error';
      _trace('$_fatalError\n$stack');
      rethrow;
    } finally {
      final activeCollector = collector;
      if (activeCollector != null) {
        try {
          await ledger?.flush();
        } on Object catch (error, stack) {
          _trace('最终清单刷新失败：$error\n$stack');
        }
        activeCollector.uninstall();
      }
      final ctx = context;
      if (ctx != null) {
        try {
          await ctx.writeManifest(
            extra: <String, Object>{
              'device': <String, Object>{
                'platform': Platform.operatingSystem,
                'version': Platform.operatingSystemVersion,
              },
              'summary': _stationSummaries,
              'limitations': _limitations,
              'scope': '八项体验优化与本地工具目录扩展；数据全部来自内存假存储。',
            },
          );
        } on Object catch (error, stack) {
          _trace('writeManifest failed: $error\n$stack');
        }
      }
      final opened = store;
      if (opened != null) {
        try {
          opened.log(
            'walkthrough test body finished: ${ledger?.stations.length ?? 0} stations',
          );
        } on Object catch (error) {
          _trace('run.log 收尾记录失败：$error');
        }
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
  }, timeout: const Timeout(Duration(minutes: 15)));
}
