// ============================================================================
// test/data_center/habit_inline_checkin_test.dart —— dc-list-habits **行内打卡**
// ----------------------------------------------------------------------------
// 依据：用户反馈第 7 条「在习惯页面，列表上就能进行打卡，而不是要点击进去才可以
//       打卡」+ dc-list 镜头（行尾直接动作按钮）。
//
// 【覆盖】
//   · 行尾「打卡 / 撤销打卡」走与详情页、桌面小组件**同一条命令层**
//     （`habitsCommandsProvider` 的 checkIn / uncheckToday）：真实落库，
//     行状态与连续天数随 provider 链刷新；
//   · 写入失败 → 页顶 dc-inline-error 如实报因，行状态不变、不伪装成已打卡；
//   · 行尾打卡钮是**图标按钮**（用户 2026-12-07 决定「行尾图标按钮」）：
//     未打卡 = 空心圆，已打卡 = 主题色实底圆 + 对勾；热区 ≥44×44；
//     图标上没有文字 → 状态标签走长按 Tooltip 与读屏标签；浅 / 深两套主题
//     各按自己的令牌渲染（深色描边走深色 faint）；
//   · 写入在途 → 长按提示与读屏都是「保存中…」、对读屏表达不可用；期间
//     点按钮位置不发起第二次写入，也不打开详情页；
//   · 点行内按钮只打卡，不打开详情页；
//   · 普通页面形态、320 宽 2 倍字号下无溢出且按钮可点；
//   · 读屏标签带上习惯名（不再是一串一样的「打卡」）。
// ============================================================================

import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:cc_helper_app/agent/commands/habit_commands.dart';
import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/storage/envelope.dart'
    show CheckIn, Habit, StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/widgets/line_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// 构造一个**内存后端**的存储会话（不碰真实文件）。
Future<StorageSession> _buildSession(RawStore store) async {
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

/// 走命令层建一个习惯（创建日 = 测试固定的「今天」）。
Future<String> _createHabit(StorageSession session, String name) async {
  final outcome = await HabitsCommands(session.service.habitsStore)
      .create(name: name);
  expect(outcome.ok, isTrue, reason: '造数成功（命令层直接落库）');
  // 命令层 outcome.data 形状：`{'habit': Habit.toMap()}`（裸 Map）。
  final data = outcome.data! as Map<String, dynamic>;
  final habit = Habit.fromMap(data['habit']! as Map<String, dynamic>);
  return habit.id;
}

/// 挂载习惯列表。
///
/// [observer] 挂到 MaterialApp 的 Navigator 上，用来观察点击是否真的发起了
/// 路由 push（「忙态点击不穿透到行」的钉子，见忙态用例）。
/// [brightness] 为 dark 时挂 app 深色主题（让 `Theme.of(context).brightness`
/// 真的变深）；light 沿用 MaterialApp 默认主题（既有用例行为不动）。
Future<void> _mount(
  WidgetTester tester,
  StorageSession session, {
  double scale = 1,
  Brightness brightness = Brightness.light,
  NavigatorObserver? observer,
}) async {
  final observers = <NavigatorObserver>[?observer];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [storageSessionProvider.overrideWithValue(session)],
      child: MaterialApp(
        // 浅色用例沿用 MaterialApp 默认主题（既有行为不动）；深色用例显式挂
        // app 深色主题，`Theme.of(context).brightness` 才会真的变深。
        theme: brightness == Brightness.dark
            ? buildTheme(AppTokens.dark)
            : null,
        navigatorObservers: observers,
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const ModuleListPage(module: DataCenterModule.habits),
      ),
    ),
  );
  await _settle(tester);
}

/// 行尾动作按钮。
Finder _action(String id) => find.byKey(Key('dc-habit-action-$id'));

/// 按钮当前的长按提示（= 状态标签；图标上没有文字，见按钮内的 Tooltip）。
///
/// `find.byTooltip` 按 Tooltip 建出的 `RawTooltip.semanticsTooltip` 命中，
/// 所以按钮的 Tooltip 不能设 `excludeFromSemantics`（设了这里就找不到，
/// 提示文字无从钉住）；读屏不重复念同一句由外层 Semantics 的
/// `excludeSemantics` 负责。
void _expectTooltip(String id, String message) {
  expect(
    find.ancestor(of: _action(id), matching: find.byTooltip(message)),
    findsOneWidget,
    reason: '行尾图标按钮的长按提示是「$message」',
  );
}

/// 按钮里的圆形指示（未打卡空心圆 / 已打卡实底圆 + 对勾）。
Finder _checkCircle(String id) => find.byKey(Key('dc-habit-check-$id'));

BoxDecoration _circleDecoration(WidgetTester tester, String id) =>
    tester.widget<Container>(_checkCircle(id)).decoration! as BoxDecoration;

Finder _checkGlyph(String id) =>
    find.descendant(of: _checkCircle(id), matching: find.byType(LineIcon));

/// 图标钮里不能有可见文字（主人拍板「图标按钮」；状态只走 Tooltip 与读屏）。
void _expectNoVisibleText(String id) {
  expect(
    find.descendant(of: _action(id), matching: find.byType(Text)),
    findsNothing,
    reason: '行尾图标钮里没有可见文字',
  );
}

/// 未打卡 = 空心圆：无填充、只有描边、里面没有对勾。
void _expectHollowCircle(WidgetTester tester, String id, AppTokenSet tokens) {
  _expectNoVisibleText(id);
  final decoration = _circleDecoration(tester, id);
  expect(decoration.shape, BoxShape.circle, reason: '行尾是一颗圆');
  expect(decoration.color, isNull, reason: '未打卡：圆是空心的（无填充）');
  expect(decoration.border, isNotNull, reason: '未打卡：只有一圈描边');
  final border = decoration.border! as Border;
  expect(
    border.top.color,
    tokens.color('faint'),
    reason: '空心圆描边取当前主题的 faint 令牌（图形 ≥3:1）',
  );
  expect(border.top.width, 1.8, reason: '描边宽 1.8（与 C2 线性图标同一套）');
  expect(_checkGlyph(id), findsNothing, reason: '未打卡：空心圆里没有对勾');
}

/// 已打卡 = 主题色填充的圆 + 对勾。
void _expectCheckedCircle(WidgetTester tester, String id, AppTokenSet tokens) {
  _expectNoVisibleText(id);
  final decoration = _circleDecoration(tester, id);
  expect(decoration.shape, BoxShape.circle, reason: '行尾是一颗圆');
  expect(decoration.color, tokens.color('blue'), reason: '已打卡：圆用主题色填充');
  expect(decoration.border, isNull, reason: '已打卡：实心圆不再描边');
  final glyph = tester.widget<LineIcon>(_checkGlyph(id));
  expect(glyph.name, 'check', reason: '已打卡：实心圆里是一个对勾');
  expect(
    glyph.color,
    tokens.color('chart-text'),
    reason: '对勾用 chart-text（与待办勾选圈同一套画法）',
  );
}

InkWell _actionButton(WidgetTester tester, String id) =>
    tester.widget<InkWell>(_action(id));

/// 记录 Navigator 的 push 次数（用例只比较点击前后的增量，不依赖初始路由
/// 是否计入）。忙态点击若穿透到行本身，`openDetail` 会 push 详情页 →
/// 计数 +1；用它断言「点击确实停在按钮位置」，不依赖详情页是否还留在树上。
class _PushRecorder extends NavigatorObserver {
  int pushedCount = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushedCount += 1;
    super.didPush(route, previousRoute);
  }
}

/// 包住假存储：把**某键的下一次写入**挂在 Completer 上（观察「写入在途」）。
class _WriteGatedStore implements RawStore {
  _WriteGatedStore(this._inner);

  final FakeRawStore _inner;

  /// 每一次 [write] 调用（含被挡住的；用于断言「没有第二次写入」）。
  final List<String> writeAttempts = <String>[];

  Completer<void>? _gate;
  String? _gatedKey;
  bool _writeArrived = false;

  /// 写入是否已到达并被挡住。
  bool get isWriteBlocked => _writeArrived && _gate != null;

  /// 挡住下一次对 [key] 的写入。
  void blockNextWrite(String key) {
    _gate = Completer<void>();
    _gatedKey = key;
    _writeArrived = false;
  }

  /// 放行被挡住的写入。
  void releaseWrite() {
    final gate = _gate;
    _gate = null;
    _gatedKey = null;
    gate?.complete();
  }

  @override
  Future<RawRead> read(String key) => _inner.read(key);

  @override
  Future<bool> write(String key, Object value) async {
    writeAttempts.add(key);
    if (_gate != null && _gatedKey == key) {
      _gatedKey = null;
      _writeArrived = true;
      await _gate!.future;
    }
    return _inner.write(key, value);
  }

  @override
  Future<bool> remove(String key) => _inner.remove(key);

  @override
  Future<RawReadState> removeState(String key) => _inner.removeState(key);

  @override
  Future<T> transaction<T>(Future<T> Function() action) =>
      _inner.transaction(action);
}

void main() {
  setUp(() {
    // ⚠️ `core.getDB()` 是模块级状态 → 每个用例重置。
    setDB(null);
    coreNow = DateTime.now;
  });


  Future<void> mountDetail(WidgetTester tester, StorageSession session, String id) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageSessionProvider.overrideWithValue(session)],
        child: MaterialApp(
          home: ModuleDetailPage(module: DataCenterModule.habits, id: id),
        ),
      ),
    );
    await _settle(tester);
  }

  for (final detail in [true, false]) {
    testWidgets('CC-0231 ${detail ? '详情' : '列表'}跨午夜不写，刷新后再次点击只写次日', (tester) async {
      coreNow = () => DateTime(2026, 12, 1, 23, 59, 59);
      addTearDown(() => coreNow = DateTime.now);
      final session = await _buildSession(FakeRawStore());
      final id = await _createHabit(session, '读书');
      final store = session.service.habitsStore;
      if (detail) {
        await mountDetail(tester, session, id);
      } else {
        await _mount(tester, session);
      }
      final button = detail ? find.byKey(const Key('habit-daily-toggle')) : _action(id);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      final gate = Completer<void>();
      final blocking = store.queue.submit(() => gate.future);
      await tester.tap(button);
      await tester.pump();
      coreNow = () => DateTime(2026, 12, 2, 0, 0, 1);
      gate.complete();
      await blocking;
      await _settle(tester);
      expect((await store.loadState()).checkins, isEmpty);
      expect(find.textContaining('日期已变化'), findsOneWidget);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await _settle(tester);
      expect((await store.loadState()).checkins.single.dateKey, '2026-12-02');
    });
  }

  for (final water in [true, false]) {
    testWidgets('CC-0230 日历核对${water ? '喝水量' : '运动次数和时长'}、取消零写、清除后撤销', (tester) async {
      coreNow = () => DateTime(2026, 12, 8, 9);
      addTearDown(() => coreNow = DateTime.now);
      final raw = FakeRawStore();
      final session = await _buildSession(raw);
      final commands = HabitsCommands(session.service.habitsStore);
      final (habit, _) = await commands.ensureHealthHabit(
        kind: water ? 'water' : 'exercise',
        name: water ? '喝水' : '运动',
      );
      final id = habit!.id;
      if (water) {
        await commands.checkInWithAmount(id, amount: 725);
      } else {
        await commands.checkInWithAmount(id, amount: 20, count: 1);
        await commands.checkInWithAmount(id, amount: 25, count: 1);
      }
      final before = (await commands.store.loadState()).checkins.single;
      coreNow = () => DateTime(2026, 12, 9, 9);
      await mountDetail(tester, session, id);
      final cell = find.byKey(const ValueKey<String>('habit-calendar-2026-12-08'));
      await tester.ensureVisible(cell);
      await tester.pumpAndSettle();
      raw.writeLog.clear();
      await tester.tap(cell);
      await _settle(tester);
      expect(find.textContaining(water ? '725 毫升' : '2 次 · 45 分钟'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await _settle(tester);
      expect(raw.writeLog, isNot(contains(StorageKeys.habits)));
      expect((await commands.store.loadState()).checkins.single.toMap(), before.toMap());
      await tester.tap(cell);
      await _settle(tester);
      await tester.tap(find.text('清除打卡和累计量'));
      await _settle(tester);
      expect((await commands.store.loadState()).checkins, isEmpty);
      await tester.tap(find.text('撤销'));
      await _settle(tester);
      expect((await commands.store.loadState()).checkins.single.toMap(), before.toMap());
    });
  }

  testWidgets('行内打卡 → 今天已打卡 + 连续 +1；撤销打卡 → 回到未打卡', (tester) async {
    coreNow = () => DateTime(2026, 12, 7, 9);
    addTearDown(() => coreNow = DateTime.now);
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final id = await _createHabit(session, '喝水');
    await _mount(tester, session);

    // 打卡前：未打卡、连续 0 天、按钮为「打卡」；行尾是一颗空心圆。
    expect(find.text('今天未打卡 · 当前连续 0 天'), findsOneWidget);
    _expectTooltip(id, '打卡');
    expect(_actionButton(tester, id).onTap, isNotNull);
    _expectHollowCircle(tester, id, AppTokens.light);
    // 图标钮的可点区域 ≥44×44 逻辑像素（design-spec §7.1）。
    final hitArea = tester.getSize(_action(id));
    expect(hitArea.width, greaterThanOrEqualTo(44), reason: '可点宽 ≥44');
    expect(hitArea.height, greaterThanOrEqualTo(44), reason: '可点高 ≥44');

    await tester.tap(_action(id));
    await _settle(tester);

    // 打卡后：行状态与连续天数都跟着 provider 链刷新；真实落库。
    expect(find.text('今天已打卡 · 当前连续 1 天'), findsOneWidget);
    _expectTooltip(id, '撤销打卡');
    // 行尾从空心圆变成主题色实底圆 + 对勾。
    _expectCheckedCircle(tester, id, AppTokens.light);
    final checked = await session.service.habitsStore.loadState();
    expect(checked.checkins.single.habitId, id);
    expect(checked.checkins.single.dateKey, '2026-12-07');

    await tester.tap(_action(id));
    await _settle(tester);

    expect(find.text('今天未打卡 · 当前连续 0 天'), findsOneWidget);
    _expectTooltip(id, '打卡');
    _expectHollowCircle(tester, id, AppTokens.light);
    final unchecked = await session.service.habitsStore.loadState();
    expect(unchecked.checkins, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('CC-0236 列表行内打卡和撤销只修改当天，昨日记录保持原样', (tester) async {
    coreNow = () => DateTime(2026, 12, 6, 9);
    addTearDown(() => coreNow = DateTime.now);
    final session = await _buildSession(FakeRawStore());
    final id = await _createHabit(session, '读书');
    final store = session.service.habitsStore;
    expect((await HabitsCommands(store).checkIn(id)).ok, isTrue);
    final previous = (await store.loadState()).checkins.single.toMap();
    coreNow = () => DateTime(2026, 12, 7, 9);
    await _mount(tester, session);
    expect(find.text('今天未打卡 · 当前连续 1 天'), findsOneWidget);
    await tester.tap(_action(id));
    await _settle(tester);
    final dates = {for (final row in (await store.loadState()).checkins) row.dateKey: row.toMap()};
    expect(dates.keys, unorderedEquals(['2026-12-06', '2026-12-07']));
    expect(dates['2026-12-06'], previous);
    await tester.tap(_action(id));
    await _settle(tester);
    expect((await store.loadState()).checkins.single.toMap(), previous);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('多习惯共享打卡投影仍按习惯分别呈现状态、连续天数与饮水量', (tester) async {
    coreNow = () => DateTime(2026, 12, 7, 9);
    addTearDown(() => coreNow = DateTime.now);
    const habits = <Habit>[
      Habit(
        id: 'h_water',
        name: '喝水',
        createdAtLocalDay: '2026-12-05',
        kind: 'water',
      ),
      Habit(id: 'h_read', name: '读书', createdAtLocalDay: '2026-12-05'),
    ];
    const checkins = <CheckIn>[
      CheckIn(habitId: 'h_water', dateKey: '2026-12-06', updatedAt: 1),
      CheckIn(
        habitId: 'h_water',
        dateKey: '2026-12-07',
        updatedAt: 2,
        amount: 750,
      ),
    ];
    final container = ProviderContainer(
      overrides: [
        habitsListProvider.overrideWith(
          (ref) async => const DataCenterRead<HabitsListData>.data(
            HabitsListData(
              habits: habits,
              checkins: checkins,
              todayKey: '2026-12-07',
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await _mountHabits(tester, container);

    expect(find.text('今天已打卡 · 750 毫升（3.0 杯） · 当前连续 2 天'), findsOneWidget);
    expect(find.text('今天未打卡 · 当前连续 0 天'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('深色主题：空心圆描边走深色 faint，已打卡仍是 blue 实底 + 白勾', (tester) async {
    coreNow = () => DateTime(2026, 12, 7, 9);
    addTearDown(() => coreNow = DateTime.now);
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final id = await _createHabit(session, '喝水');
    await _mount(tester, session, brightness: Brightness.dark);

    // 深色 faint（#6E737D）≠ 浅色 faint（#878C95）：实现若写死浅色令牌，
    // 这里的描边色断言会红；blue 实底 + 白勾两套同值，仍按深色令牌核对。
    _expectHollowCircle(tester, id, AppTokens.dark);

    await tester.tap(_action(id));
    await _settle(tester);
    _expectCheckedCircle(tester, id, AppTokens.dark);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('写入失败：页顶 dc-inline-error 如实报因，行状态不变', (tester) async {
    coreNow = () => DateTime(2026, 12, 7, 9);
    addTearDown(() => coreNow = DateTime.now);
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final id = await _createHabit(session, '喝水');
    await _mount(tester, session);
    raw.failWriteKeys.add(StorageKeys.habits);

    await tester.tap(_action(id));
    await _settle(tester);

    expect(find.byKey(const Key('dc-inline-error')), findsOneWidget);
    expect(find.text('习惯数据没能写进去，可以再试一次。'), findsOneWidget);
    expect(find.text('今天未打卡 · 当前连续 0 天'), findsOneWidget);
    expect(find.text('今天已打卡 · 当前连续 1 天'), findsNothing);
    _expectTooltip(id, '打卡');
    expect(
      find.byTooltip('撤销打卡'),
      findsNothing,
      reason: '写失败后按钮仍停在「打卡」，没有切到撤销态',
    );
    final stored = await session.service.habitsStore.loadState();
    expect(stored.checkins, isEmpty, reason: '写失败不改原存储，不伪装成已打卡');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('写入在途：显示「保存中…」，再点不写第二次也不打开详情页', (tester) async {
    // ⚠️ 读屏句柄在用例体内显式释放：框架的「SemanticsHandle active at end
    //   of test」校验先于 teardown 执行（同本文件读屏标签用例的写法）。
    final semantics = tester.ensureSemantics();
    coreNow = () => DateTime(2026, 12, 7, 9);
    addTearDown(() => coreNow = DateTime.now);
    final raw = FakeRawStore();
    final gated = _WriteGatedStore(raw);
    final session = await _buildSession(gated);
    final id = await _createHabit(session, '喝水');
    final pushes = _PushRecorder();
    await _mount(tester, session, observer: pushes);
    final pushedBefore = pushes.pushedCount;
    int habitWrites() =>
        raw.writeLog.where((String key) => key == StorageKeys.habits).length;
    final writesBefore = habitWrites();
    int habitAttempts() => gated.writeAttempts
        .where((String key) => key == StorageKeys.habits)
        .length;
    final attemptsBefore = habitAttempts();

    gated.blockNextWrite(StorageKeys.habits);
    await tester.tap(_action(id));
    // ⚠️ 至少 pump 一帧：写路径的微任务可能在 tap 返回前就跑完并停在
    //   Completer 上（`isWriteBlocked` 已为 true）→ 若先判条件再进循环，
    //   一帧都不会画，「保存中…」的忙态就看不到。do-while 保证先画一帧。
    var frames = 0;
    do {
      await tester.pump(const Duration(milliseconds: 16));
      frames++;
    } while (!gated.isWriteBlocked && frames < 20);
    expect(gated.isWriteBlocked, isTrue, reason: '写入已到达并被挡住');

    _expectTooltip(id, '保存中…');
    _expectNoVisibleText(id);
    // 无障碍要求：忙态按钮读作不可用。本条守的是需求本身（与外面是否包了
    // 点击吸收层无关）；点击吸收的钉子见下面的 push 计数与模块详情页断言。
    final busySemantics = tester.getSemantics(_action(id)).getSemanticsData();
    expect(
      busySemantics.flagsCollection.isEnabled,
      Tristate.isFalse,
      reason: '在途时读屏把按钮读作不可用',
    );
    // 期间再点按钮位置：点击停在按钮位置，不发起第二次写入，也不穿透到行
    // 本身打开详情页。
    await tester.tap(_action(id), warnIfMissed: false);
    await tester.pump();
    // 「没有第二次写入」守的是写通道不被连点打穿（注意：写入在途时
    // onTap 已为 null、_toggleHabitInline 也有在途 guard，任何实现下都
    // 不该写第二次 → 它**不**承担点击吸收层的验证）。
    expect(habitAttempts(), attemptsBefore + 1, reason: '在途期间再点没有写第二次');
    // 点击吸收层的钉子：点击若落到行本身，openDetail 会同步 push 详情页，
    // 计数必然 +1（去掉按钮位置的吸收层时这条会红）。
    expect(
      pushes.pushedCount,
      pushedBefore,
      reason: '在途期间点按钮位置没有穿透到行（没有发起详情页路由）',
    );
    expect(
      find.byType(ModuleDetailPage),
      findsNothing,
      reason: '在途期间点按钮位置不打开详情页',
    );

    // 再点按钮热区的边角（不是中心）：44×44 整块可点区域都要吸收点击——
    // 若吸收层只包住 24 视觉圆，边角会落到行上打开详情页。
    await tester.tapAt(tester.getTopLeft(_action(id)) + const Offset(2, 2));
    await tester.pump();
    expect(habitAttempts(), attemptsBefore + 1, reason: '按热区边角点也没有第二次写入');
    expect(
      pushes.pushedCount,
      pushedBefore,
      reason: '按热区边角点也没有穿透到行（没有发起详情页路由）',
    );

    gated.releaseWrite();
    await _settle(tester);
    expect(
      find.byType(ModuleDetailPage),
      findsNothing,
      reason: '在途期间的点击没有留下详情页',
    );
    expect(find.text('今天已打卡 · 当前连续 1 天'), findsOneWidget);
    _expectTooltip(id, '撤销打卡');
    _expectCheckedCircle(tester, id, AppTokens.light);
    expect(habitWrites(), writesBefore + 1, reason: '只发生一次落库写入');
    await tester.pumpWidget(const SizedBox.shrink());
    semantics.dispose();
  });

  testWidgets('点行内按钮只打卡，不会打开该习惯的详情页', (tester) async {
    coreNow = () => DateTime(2026, 12, 7, 9);
    addTearDown(() => coreNow = DateTime.now);
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final id = await _createHabit(session, '喝水');
    await _mount(tester, session);

    await tester.tap(_action(id));
    await _settle(tester);

    expect(find.byType(ModuleDetailPage), findsNothing, reason: '行内按钮不打开详情页');
    expect(find.text('今天已打卡 · 当前连续 1 天'), findsOneWidget);

    // 对照：点行本身才进详情页（证明上面的 findsNothing 不是恒真）。
    await tester.tap(find.text('喝水'));
    await _settle(tester);
    expect(find.byType(ModuleDetailPage), findsOneWidget);
    expect(
      tester.widget<ModuleDetailPage>(find.byType(ModuleDetailPage)).id,
      id,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('320 宽 2 倍字号：行内按钮不溢出且能点到', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    coreNow = () => DateTime(2026, 12, 7, 9);
    addTearDown(() => coreNow = DateTime.now);
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final id = await _createHabit(session, '每天喝八杯水并记录');
    await _mount(tester, session, scale: 2);
    expect(tester.takeException(), isNull, reason: '窄屏大字号下没有布局溢出');

    expect(_action(id), findsOneWidget);
    final rect = tester.getRect(_action(id));
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(320));
    expect(rect.width, greaterThan(0));
    expect(rect.height, greaterThan(0));
    // 热区不因窄屏 / 大字号缩水（design-spec §7.1）。
    expect(rect.width, greaterThanOrEqualTo(44), reason: '可点宽 ≥44');
    expect(rect.height, greaterThanOrEqualTo(44), reason: '可点高 ≥44');

    await tester.tap(_action(id));
    await _settle(tester);
    expect(find.text('今天已打卡 · 当前连续 1 天'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('行内按钮的读屏标签带上习惯名（保存中读「保存中…」）', (tester) async {
    // ⚠️ 在用例体内显式 dispose（不是 addTearDown）：框架的
    //   「SemanticsHandle active at end of test」校验先于 teardown 执行
    //   （同 test/widgets/round_icon_button_test.dart:72 的既有写法）。
    final semantics = tester.ensureSemantics();
    coreNow = () => DateTime(2026, 12, 7, 9);
    addTearDown(() => coreNow = DateTime.now);
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final first = await _createHabit(session, '喝水');
    final second = await _createHabit(session, '读书');
    await _mount(tester, session);

    // 图标钮没有文字：读屏标签挂在按钮自身的语义节点上。
    String labelOf(String id) =>
        tester.getSemantics(_action(id)).getSemanticsData().label;
    expect(labelOf(first), '给「喝水」打卡');
    expect(labelOf(second), '给「读书」打卡');

    await tester.tap(_action(first));
    await _settle(tester);
    expect(labelOf(first), '给「喝水」撤销打卡');

    // 写入在途：仍读「保存中…」（不冒充对象名）。
    final gatedRaw = FakeRawStore();
    final gated = _WriteGatedStore(gatedRaw);
    final gatedSession = await _buildSession(gated);
    final third = await _createHabit(gatedSession, '冥想');
    // ⚠️ 先卸载旧树：再 pump 一个新的 ProviderScope 会复用已建好的容器
    //   （旧 session）→ 第三个习惯根本不会出现在列表里。
    await tester.pumpWidget(const SizedBox.shrink());
    await _mount(tester, gatedSession);
    gated.blockNextWrite(StorageKeys.habits);
    await tester.tap(_action(third));
    var frames = 0;
    do {
      await tester.pump(const Duration(milliseconds: 16));
      frames++;
    } while (!gated.isWriteBlocked && frames < 20);
    expect(gated.isWriteBlocked, isTrue);
    expect(labelOf(third), '保存中…');
    gated.releaseWrite();
    await _settle(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    semantics.dispose();
  });

  testWidgets('回前台后习惯行按今天的打卡状态重读（停一夜不按昨天显示）', (tester) async {
    var checkedToday = true;
    final container = ProviderContainer(
      overrides: [
        habitsListProvider.overrideWith(
          (ref) async => DataCenterRead<HabitsListData>.data(
            _habitListData(checkedToday: checkedToday),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await _mountHabits(tester, container);
    expect(find.text('今天已打卡 · 当前连续 1 天'), findsOneWidget);
    _expectTooltip('h1', '撤销打卡');

    checkedToday = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.text('今天未打卡 · 当前连续 0 天'), findsOneWidget);
    _expectTooltip('h1', '打卡');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('跨零点定时器到点后重读习惯（今天状态跟着变）', (tester) async {
    var checkedToday = true;
    final container = ProviderContainer(
      overrides: [
        habitsListProvider.overrideWith(
          (ref) async => DataCenterRead<HabitsListData>.data(
            _habitListData(checkedToday: checkedToday),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    // 固定「现在」= 23:59:30 → 距下一个本地零点 30 秒。等待时长由注入的
    // 时钟确定推算，不再按真实时间算（慢机器 / 恰好在零点前后跑都不会红）。
    DateTime fixedNow() => DateTime(2026, 12, 7, 23, 59, 30);
    await _mountHabits(tester, container, clock: fixedNow);
    expect(find.text('今天已打卡 · 当前连续 1 天'), findsOneWidget);

    checkedToday = false;
    // 推进到刚过零点（31s > 30s）→ 定时器触发一次、重读「今天」。
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();

    expect(find.text('今天未打卡 · 当前连续 0 天'), findsOneWidget);
    _expectTooltip('h1', '打卡');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

/// 覆盖 habitsListProvider 用的读侧数据（昨天创建，今天已/未打卡）。
HabitsListData _habitListData({required bool checkedToday}) => HabitsListData(
  habits: <Habit>[
    const Habit(id: 'h1', name: '喝水', createdAtLocalDay: '2026-12-06'),
  ],
  checkins: checkedToday
      ? <CheckIn>[
          const CheckIn(habitId: 'h1', dateKey: '2026-12-07', updatedAt: 1),
        ]
      : const <CheckIn>[],
  todayKey: '2026-12-07',
);

/// 挂载习惯列表（覆盖 provider，不碰存储；[clock] 固定跨零点排程的「现在」）。
Future<void> _mountHabits(
  WidgetTester tester,
  ProviderContainer container, {
  DateTime Function()? clock,
}) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: ModuleListPage(module: DataCenterModule.habits, clock: clock),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
