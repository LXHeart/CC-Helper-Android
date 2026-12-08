// ============================================================================
// test/chat/record_quick_actions_test.dart —— 对话卡片上的快操作控件
// ----------------------------------------------------------------------------
// 依据：用户清单第 6 条「对话页面弹出的待办卡片、习惯打卡卡片等需要可以在
//       卡片上进行简单操作，比如完成等」
//       + 设计口径：卡片本体是历史快照，控件读当前记录；同一记录只留一个
//         撤销入口；超窗置灰并说明。
//
// 【覆盖】
//   · 待办：完成 / 撤销完成走命令层真写入，控件状态文字跟着变；
//   · 习惯：打卡 / 撤销打卡同理；
//   · 写入失败：出现对应原因文字，状态不变；
//   · 撤销窗口：窗口内可点，过期（含完成时刻在未来）自动置灰并给
//     [todoUndoExpiredCopy] 说明；
//   · 记录已被删除：如实说明原记录不存在；
//   · 读取失败：「当前待办读取失败」+「重试」；
//   · 完成重复待办：说明已生成下一期；
//   · 四类原无身份的卡（重复完成 / 取消完成 / 撤销打卡 / 习惯统计）补
//     recordId 后 quickRecordId 取得到记录 id；
//   · 记账 / 笔记 / 体重：卡尾「删除这笔 / 删除 / 删除记录」先弹强确认，
//     取消零变更，确认后走与数据中心详情页同一删除入口；
//   · 物品：卡尾「已用完」先弹强确认，确认后写 handledAt 并撤准点预排；
//   · 四类卡的写失败：原因显示在出错行，记录不变；记录已不在（读侧读取
//     时就没找到）用与待办 / 习惯一致的中性说明，不画成红色出错行；
//   · 保存中：按钮置灰并显示「保存中…」。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/agent/cards.dart';
import 'package:cc_helper_app/agent/commands/command_outcome.dart';
import 'package:cc_helper_app/agent/commands/habit_commands.dart'
    show HabitsCommands, habitTodayKey;
import 'package:cc_helper_app/agent/commands/notes_commands.dart'
    show NotesCommands;
import 'package:cc_helper_app/agent/commands/todo_commands.dart'
    show TodoCommands;
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart'
    show
        ExpiryRecord,
        LedgerDirection,
        LedgerRecord,
        TodoRecord,
        WeightEntry;
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart' show TransitionalKitService;
import 'package:cc_helper_app/agent/persisted_data.dart'
    show
        PersistedExpiryRepository,
        PersistedLedgerRepository,
        PersistedTodoRepository,
        PersistedWeightRepository,
        StorageSession;
import 'package:cc_helper_app/agent/tool_registry.dart' show ToolContext;
import 'package:cc_helper_app/agent/tools/expiry_tools.dart' show ExpiryAddTool;
import 'package:cc_helper_app/agent/tools/habit_tools.dart';
import 'package:cc_helper_app/agent/tools/ledger_tools.dart' show LedgerAddTool;
import 'package:cc_helper_app/agent/tools/notes_tools.dart' show NotesAddTool;
import 'package:cc_helper_app/agent/tools/todo_tools.dart';
import 'package:cc_helper_app/agent/tools/weight_tools.dart' show WeightAddTool;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/chat/widgets/record_quick_actions.dart';
import 'package:cc_helper_app/chat/widgets/result_card.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow, setDB;
import 'package:cc_helper_app/data_center/data_center_controller.dart'
    show
        expiryRepositoryProvider,
        habitsCommandsProvider,
        ledgerRepositoryProvider,
        notesCommandsProvider,
        todayIso,
        todoListProvider,
        weightRepositoryProvider;
import 'package:cc_helper_app/data_center/data_center_models.dart'
    show DataCenterRead;
import 'package:cc_helper_app/data_center/dc_writes.dart'
    show todoUndoExpiredCopy;
import 'package:cc_helper_app/notify/notify_hooks.dart'
    show installScheduledCancelHook, uninstallScheduledCancelHook;
import 'package:cc_helper_app/storage/queue.dart' show SerialWriteQueue;
import 'package:cc_helper_app/storage/storage_service.dart'
    show HabitsStore, StorageService, TodoStore;
import 'package:cc_helper_app/theme/app_theme.dart' show buildTheme;
import 'package:cc_helper_app/tokens/app_tokens.dart' show AppTokens;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';

/// 与生产同形的会话：主信封 / 待办 / 习惯共用一条写队列与同一份内存盘。
Future<StorageSession> _buildSession(FakeRawStore raw) async {
  final queue = SerialWriteQueue();
  final service = StorageService(
    rawStore: raw,
    todoStore: TodoStore(rawStore: raw, queue: queue),
    queue: queue,
  );
  final session = StorageSession(service);
  await session.load();
  return session;
}

/// 建一条待办并返回 id（可通过 [repeat] 造重复任务）。
Future<String> _seedTodo(TodoCommands commands, {String repeat = ''}) async {
  final added = await commands.add(
    title: repeat.isEmpty ? '交周报' : '跑步',
    dueISO: repeat.isEmpty ? '' : '2026-12-07',
    repeat: repeat,
  );
  expect(added.ok, isTrue, reason: '前置：待办已建');
  final task = (added.data! as Map<String, dynamic>)['task']
      as Map<String, dynamic>;
  return task['id'] as String;
}

/// 建一个习惯并返回 id。
Future<String> _seedHabit(HabitsCommands commands) async {
  final created = await commands.create(name: '跑步');
  expect(created.ok, isTrue, reason: '前置：习惯已建');
  final habit = (created.data! as Map<String, dynamic>)['habit']
      as Map<String, dynamic>;
  return habit['id'] as String;
}

/// 建一笔记账并返回记录（仓储生成 id）。
Future<LedgerRecord> _seedLedger(StorageSession session) {
  return PersistedLedgerRepository(session: session).add(
    const LedgerRecord(
      id: '',
      amountCents: 3500,
      direction: LedgerDirection.out,
      categoryId: 'food',
      categoryName: '餐饮',
      dateKey: '2026-12-07',
    ),
  );
}

/// 建一条体重记录并返回记录。
Future<WeightEntry> _seedWeight(StorageSession session) {
  return PersistedWeightRepository(session: session).add(
    const WeightEntry(
      id: 'w-quick',
      grams: 65000,
      dateKey: '2026-12-07',
      unit: 'kg',
    ),
  );
}

/// 建一件物品并返回记录。
Future<ExpiryRecord> _seedExpiry(StorageSession session) {
  return PersistedExpiryRepository(session: session).add(
    const ExpiryRecord(
      id: 'e-quick',
      name: '酸奶',
      categoryId: 'c_food',
      categoryName: '食品',
      directExpiryDate: '2026-12-20',
    ),
  );
}

/// 建一条笔记并返回 id。
Future<String> _seedNote(StorageSession session, {String title = '会议纪要'}) async {
  final created = await NotesCommands(
    session.service.notesStore,
  ).add(title: title, body: '下周一前交草稿');
  expect(created.ok, isTrue, reason: '前置：笔记已建');
  final note = (created.data! as Map<String, dynamic>)['note']
      as Map<String, dynamic>;
  return note['id'] as String;
}

/// 挂载单个快操作控件（与对话页同一 Provider 链：命令层与读侧同一份存储）。
Future<void> _pumpQuickActions(
  WidgetTester tester,
  StorageSession session, {
  required CardModule module,
  required String id,
  List<Override> overrides = const <Override>[],
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        storageSessionProvider.overrideWithValue(session),
        ...overrides,
      ],
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: Scaffold(body: RecordQuickActions(module: module, id: id)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => setDB(null));

  tearDown(() {
    coreNow = DateTime.now;
    setDB(null);
    uninstallScheduledCancelHook();
  });

  testWidgets('待办：完成 → 撤销完成 → 状态文字跟着变（写走命令层）', (tester) async {
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final commands = TodoCommands(session.service.todoStore);
    final id = await _seedTodo(commands);

    await _pumpQuickActions(tester, session, module: CardModule.todo, id: id);

    final button = find.byKey(Key('card-quick-todo-$id'));
    expect(button, findsOneWidget);
    expect(find.text('当前：未完成'), findsOneWidget);
    expect(find.text('完成'), findsOneWidget);
    expect(
      tester.widget<TextButton>(button).onPressed,
      isNotNull,
      reason: '未完成时「完成」可点',
    );

    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.text('当前：已完成'), findsOneWidget);
    expect(find.text('撤销完成'), findsOneWidget);
    final done = (await session.service.todoStore.loadState()).tasks
        .firstWhere((task) => task['id'] == id);
    expect(done['doneAt'], isNotNull, reason: '点完成 = 命令层真写入落库');

    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.text('当前：未完成'), findsOneWidget);
    expect(find.text('完成'), findsOneWidget);
    final reverted = (await session.service.todoStore.loadState()).tasks
        .firstWhere((task) => task['id'] == id);
    expect(reverted['doneAt'], isNull, reason: '撤销完成只回退本条');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('习惯：打卡 → 撤销打卡 → 状态文字跟着变（写走命令层）', (tester) async {
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final commands = HabitsCommands(session.service.habitsStore);
    final id = await _seedHabit(commands);

    await _pumpQuickActions(tester, session, module: CardModule.habits, id: id);

    final button = find.byKey(Key('card-quick-habits-$id'));
    expect(button, findsOneWidget);
    expect(find.text('今天未打卡'), findsOneWidget);
    expect(find.text('打卡'), findsOneWidget);
    expect(tester.widget<TextButton>(button).onPressed, isNotNull);

    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.text('今天已打卡'), findsOneWidget);
    expect(find.text('撤销打卡'), findsOneWidget);
    final checked = await session.service.habitsStore.loadState();
    expect(
      checked.checkins.any(
        (item) => item.habitId == id && item.dateKey == habitTodayKey(),
      ),
      isTrue,
      reason: '点打卡 = 命令层真写入今天这一条',
    );

    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.text('今天未打卡'), findsOneWidget);
    expect(find.text('打卡'), findsOneWidget);
    final reverted = await session.service.habitsStore.loadState();
    expect(
      reverted.checkins.where(
        (item) => item.habitId == id && item.dateKey == habitTodayKey(),
      ),
      isEmpty,
      reason: '撤销打卡只撤今天这一条',
    );
  });

  testWidgets('待办写入失败：出现原因文字，状态不变', (tester) async {
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final commands = TodoCommands(session.service.todoStore);
    final id = await _seedTodo(commands);
    raw.failWriteKeys.add(TodoStore.todoKey);

    await _pumpQuickActions(tester, session, module: CardModule.todo, id: id);
    await tester.tap(find.byKey(Key('card-quick-todo-$id')));
    await tester.pumpAndSettle();

    expect(find.text('待办没能写进去，可以再试一次。'), findsOneWidget);
    expect(find.text('当前：未完成'), findsOneWidget, reason: '失败不改状态');
    expect(find.text('完成'), findsOneWidget, reason: '仍可再次尝试');
    final store = await session.service.todoStore.loadState();
    expect(
      store.tasks.firstWhere((task) => task['id'] == id)['doneAt'],
      isNull,
    );
  });

  testWidgets('习惯查询卡每行独立读当前状态并可直接打卡撤销', (tester) async {
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final commands = HabitsCommands(session.service.habitsStore);
    final first = await _seedHabit(commands);
    final secondOutcome = await commands.create(name: '拉伸');
    expect(secondOutcome.ok, isTrue);
    final second =
        ((secondOutcome.data! as Map<String, dynamic>)['habit']
            as Map<String, dynamic>)['id'] as String;

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          storageSessionProvider.overrideWithValue(session),
        ],
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: Scaffold(
            body: ResultCard(
              card: CardPayload(
                kind: CardKind.query,
                module: CardModule.habits,
                summary: '共 2 个习惯',
                statusLabel: '成功',
                rows: <CardRow>[
                  CardRow(
                    title: '跑步',
                    value: '历史显示已打卡',
                    payload: <String, Object>{'id': first},
                  ),
                  CardRow(
                    title: '拉伸',
                    value: '历史显示未打卡',
                    payload: <String, Object>{'id': second},
                  ),
                ],
              ),
              recordActionBuilder: (id) =>
                  RecordQuickActions(module: CardModule.habits, id: id),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final firstButton = find.byKey(Key('card-quick-habits-$first'));
    final secondButton = find.byKey(Key('card-quick-habits-$second'));
    expect(firstButton, findsOneWidget);
    expect(secondButton, findsOneWidget);
    expect(find.text('今天未打卡'), findsNWidgets(2));

    await tester.tap(firstButton);
    await tester.pumpAndSettle();
    expect(find.text('今天已打卡'), findsOneWidget);
    expect(find.text('今天未打卡'), findsOneWidget);
    await tester.tap(firstButton);
    await tester.pumpAndSettle();
    expect(find.text('今天未打卡'), findsNWidgets(2));
    final state = await session.service.habitsStore.loadState();
    expect(
      state.checkins.where((item) => item.dateKey == habitTodayKey()),
      isEmpty,
      reason: '行内撤销回滚到当前未打卡状态',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('习惯卡快操作保留状态按钮并显示圆形状态指示', (tester) async {
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final commands = HabitsCommands(session.service.habitsStore);
    final id = await _seedHabit(commands);
    await _pumpQuickActions(tester, session, module: CardModule.habits, id: id);

    final button = find.byKey(Key('card-quick-habits-$id'));
    expect(button, findsOneWidget);
    expect(find.text('今天未打卡'), findsOneWidget);
    expect(find.text('打卡'), findsOneWidget);
    final circle = find.byKey(ValueKey<String>('card-quick-habits-check-$id'));
    expect(circle, findsOneWidget);
    final decoration =
        tester.widget<Container>(circle).decoration! as BoxDecoration;
    expect(decoration.shape, BoxShape.circle);
    expect(decoration.color, isNull);
    expect(decoration.border, isNotNull);
    expect(tester.getSize(button).height, greaterThanOrEqualTo(44));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('习惯保存中：按钮保留 key 并显示禁用的保存提示', (tester) async {
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final commands = _BlockingHabitsCommands(session.service.habitsStore);
    final id = await _seedHabit(HabitsCommands(session.service.habitsStore));
    await _pumpQuickActions(
      tester,
      session,
      module: CardModule.habits,
      id: id,
      overrides: <Override>[habitsCommandsProvider.overrideWithValue(commands)],
    );
    final button = find.byKey(Key('card-quick-habits-$id'));
    await tester.tap(button);
    await tester.pump();
    expect(find.text('保存中…'), findsOneWidget);
    expect(tester.widget<TextButton>(button).onPressed, isNull);
    commands.gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('今天已打卡'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('习惯写入失败：出现原因文字，状态不变', (tester) async {
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final commands = HabitsCommands(session.service.habitsStore);
    final id = await _seedHabit(commands);
    raw.failWriteKeys.add(HabitsStore.habitsKey);

    await _pumpQuickActions(tester, session, module: CardModule.habits, id: id);
    await tester.tap(find.byKey(Key('card-quick-habits-$id')));
    await tester.pumpAndSettle();

    expect(find.text('习惯数据没能写进去，可以再试一次。'), findsOneWidget);
    expect(find.text('今天未打卡'), findsOneWidget, reason: '失败不改状态');
    expect(find.text('打卡'), findsOneWidget);
  });

  testWidgets('撤销窗口内可点；到期自动置灰并说明原因', (tester) async {
    final t0 = DateTime(2026, 12, 7, 9);
    coreNow = () => t0;
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final commands = TodoCommands(session.service.todoStore);
    final id = await _seedTodo(commands);
    expect((await commands.complete(id)).ok, isTrue);

    await _pumpQuickActions(tester, session, module: CardModule.todo, id: id);
    final button = find.byKey(Key('card-quick-todo-$id'));
    expect(
      tester.widget<TextButton>(button).onPressed,
      isNotNull,
      reason: '刚完成（窗口内）可撤销',
    );
    expect(find.text(todoUndoExpiredCopy), findsNothing);

    // 窗口到期：时钟越过 15 秒，定时器触发重建 → 置灰并给出说明。
    coreNow = () => t0.add(const Duration(seconds: 20));
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();

    expect(tester.widget<TextButton>(button).onPressed, isNull);
    expect(find.text('撤销完成'), findsOneWidget, reason: '仍如实显示已完成');
    expect(find.text(todoUndoExpiredCopy), findsOneWidget);
    expect(
      tester.getTopLeft(find.text(todoUndoExpiredCopy)).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(button).dy),
      reason: '说明在控件下方',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('界面停在窗口内、点下时已过窗 → 超窗说明只出现一次', (tester) async {
    final t0 = DateTime(2026, 12, 7, 9);
    coreNow = () => t0;
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final commands = TodoCommands(session.service.todoStore);
    final id = await _seedTodo(commands);
    expect((await commands.complete(id)).ok, isTrue);

    await _pumpQuickActions(tester, session, module: CardModule.todo, id: id);
    final button = find.byKey(Key('card-quick-todo-$id'));
    expect(
      tester.widget<TextButton>(button).onPressed,
      isNotNull,
      reason: '前置：界面按「窗口内可撤销」画出',
    );
    expect(find.text(todoUndoExpiredCopy), findsNothing);

    // 不 pump 帧（界面仍画成窗口内），只把时钟拨到过窗后再点「撤销完成」：
    // 命令层按点击时刻拒绝，卡片只在说明行给出这一句。
    coreNow = () => t0.add(const Duration(seconds: 20));
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(
      find.text(todoUndoExpiredCopy),
      findsOneWidget,
      reason: '超窗说明只出现一次（失败原因不重复说明行）',
    );
    expect(find.text('当前：已完成'), findsOneWidget, reason: '如实显示仍是已完成');
    expect(
      tester.widget<TextButton>(button).onPressed,
      isNull,
      reason: '过窗后如实置灰',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('超窗失败后窗口恢复（时钟回拨）→ 不残留超窗说明', (tester) async {
    final t0 = DateTime(2026, 12, 7, 9);
    coreNow = () => t0;
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final commands = TodoCommands(session.service.todoStore);
    final id = await _seedTodo(commands);
    expect((await commands.complete(id)).ok, isTrue);

    await _pumpQuickActions(tester, session, module: CardModule.todo, id: id);
    final button = find.byKey(Key('card-quick-todo-$id'));

    // 过窗点「撤销完成」：命令层拒绝，说明行给出唯一一处超窗说明。
    coreNow = () => t0.add(const Duration(seconds: 20));
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(
      find.text(todoUndoExpiredCopy),
      findsOneWidget,
      reason: '前置：过窗失败后说明行给出这一句',
    );

    // 时钟回拨到窗口内：撤销重新可用；下一次重建（撤销定时器触发）时，
    // 旧的超窗说明不能残留成红字、与可点的「撤销完成」并存。
    coreNow = () => t0.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 16));

    expect(
      tester.widget<TextButton>(button).onPressed,
      isNotNull,
      reason: '窗口恢复后「撤销完成」重新可点',
    );
    expect(
      find.text(todoUndoExpiredCopy),
      findsNothing,
      reason: '窗口恢复后不残留「已超时」说明',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('完成时刻在未来（时钟异常）→ 同样置灰并说明', (tester) async {
    final t0 = DateTime(2026, 12, 7, 9);
    coreNow = () => t0.add(const Duration(hours: 1));
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final commands = TodoCommands(session.service.todoStore);
    final id = await _seedTodo(commands);
    expect((await commands.complete(id)).ok, isTrue);

    // 读侧时钟早于完成时刻：elapsed < 0 → 不能撤销。
    coreNow = () => t0;
    await _pumpQuickActions(tester, session, module: CardModule.todo, id: id);

    expect(
      tester
          .widget<TextButton>(find.byKey(Key('card-quick-todo-$id')))
          .onPressed,
      isNull,
    );
    expect(find.text(todoUndoExpiredCopy), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('记录已被删除 → 如实说明原记录不存在', (tester) async {
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final todoCommands = TodoCommands(session.service.todoStore);
    final todoId = await _seedTodo(todoCommands);
    expect((await todoCommands.delete(todoId)).ok, isTrue);

    await _pumpQuickActions(
      tester,
      session,
      module: CardModule.todo,
      id: todoId,
    );
    expect(find.text('原待办已不存在'), findsOneWidget);

    final habitCommands = HabitsCommands(session.service.habitsStore);
    final habitId = await _seedHabit(habitCommands);
    expect((await habitCommands.delete(habitId)).ok, isTrue);

    await _pumpQuickActions(
      tester,
      session,
      module: CardModule.habits,
      id: habitId,
    );
    expect(find.text('原习惯已不存在'), findsOneWidget);
  });

  testWidgets('待办读取失败 → 「当前待办读取失败」+「重试」', (tester) async {
    final raw = FakeRawStore();
    final session = await _buildSession(raw);

    await _pumpQuickActions(
      tester,
      session,
      module: CardModule.todo,
      id: 't1',
      overrides: <Override>[
        todoListProvider.overrideWith(
          (Ref ref) async =>
              const DataCenterRead<List<TodoRecord>>.failed('待办读取失败'),
        ),
      ],
    );

    expect(find.text('当前待办读取失败'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
  });

  testWidgets('完成重复待办 → 说明已生成下一期', (tester) async {
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final commands = TodoCommands(session.service.todoStore);
    final id = await _seedTodo(commands, repeat: 'daily');

    await _pumpQuickActions(tester, session, module: CardModule.todo, id: id);
    expect(find.text('已生成下一期；撤销只恢复本条。'), findsNothing);

    await tester.tap(find.byKey(Key('card-quick-todo-$id')));
    await tester.pumpAndSettle();

    expect(find.text('当前：已完成'), findsOneWidget);
    expect(find.text('已生成下一期；撤销只恢复本条。'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('已生成下一期；撤销只恢复本条。')).dy,
      greaterThanOrEqualTo(
        tester
            .getBottomLeft(find.byKey(Key('card-quick-todo-$id')))
            .dy,
      ),
      reason: '说明在控件下方',
    );
    final tasks = (await session.service.todoStore.loadState()).tasks;
    expect(tasks.length, 2, reason: '重复任务只生成唯一一条下一期');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('待办查询卡的每个非候选行都挂真控件，卡尾说明只出现一次', (tester) async {
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final commands = TodoCommands(session.service.todoStore);
    final first = await _seedTodo(commands);
    final second = await _seedTodo(commands);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          storageSessionProvider.overrideWithValue(session),
        ],
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: Scaffold(
            body: ResultCard(
              card: CardPayload(
                kind: CardKind.query,
                module: CardModule.todo,
                summary: '待办 · 2 条',
                statusLabel: '成功',
                rows: <CardRow>[
                  CardRow(
                    title: '交周报',
                    payload: <String, Object>{'id': first},
                  ),
                  CardRow(
                    title: '交周报',
                    payload: <String, Object>{'id': second},
                  ),
                ],
              ),
              recordActionBuilder: (String id) =>
                  RecordQuickActions(module: CardModule.todo, id: id),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(Key('card-quick-todo-$first')), findsOneWidget);
    expect(find.byKey(Key('card-quick-todo-$second')), findsOneWidget);
    expect(find.text(recordActionSnapshotNote), findsOneWidget);
  });

  // ── 记录类模块的卡尾快操作（用户拍板：所有卡片都加）─────────────────────
  group('四类卡的卡尾快操作', () {
    testWidgets('记账卡：删除这笔先弹强确认，取消不变，确认后走记账仓储删除', (tester) async {
      final raw = FakeRawStore();
      final session = await _buildSession(raw);
      final repo = PersistedLedgerRepository(session: session);
      final record = await _seedLedger(session);
      final id = record.id;

      await _pumpQuickActions(
        tester,
        session,
        module: CardModule.ledger,
        id: id,
      );
      final button = find.byKey(Key('card-quick-ledger-$id'));
      expect(button, findsOneWidget);
      expect(find.text('删除这笔'), findsOneWidget);
      expect(tester.widget<TextButton>(button).onPressed, isNotNull);

      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(
        find.text('删除「支出 · ¥35.00」？'),
        findsOneWidget,
        reason: '标题点名删哪一条',
      );
      expect(
        find.text('只删这一笔，其他记账不受影响。'),
        findsOneWidget,
        reason: '范围写明只删这一条',
      );
      expect(find.text('此操作不可撤销。'), findsOneWidget);
      await tester.tap(find.byKey(const Key('strong-confirm-cancel')));
      await tester.pumpAndSettle();
      expect(await repo.find(id), isNotNull, reason: '取消零变更');
      expect(button, findsOneWidget, reason: '取消后按钮仍在');

      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除这笔记账'));
      await tester.pumpAndSettle();
      expect(await repo.find(id), isNull, reason: '确认后与详情页同一删除入口');
      expect(find.text('这笔记账已删除'), findsOneWidget, reason: '原位换成结果说明');
      expect(button, findsNothing, reason: '成功后按钮收起');
    });

    testWidgets('笔记卡：删除先弹强确认，取消不变，确认后走笔记命令层删除', (tester) async {
      final raw = FakeRawStore();
      final session = await _buildSession(raw);
      final id = await _seedNote(session);

      await _pumpQuickActions(
        tester,
        session,
        module: CardModule.notes,
        id: id,
      );
      final button = find.byKey(Key('card-quick-notes-$id'));
      expect(button, findsOneWidget);
      expect(find.text('删除'), findsOneWidget);

      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('删除「会议纪要」？'), findsOneWidget, reason: '标题点名删哪一条');
      expect(find.text('笔记删除后没有回收站，找不回来。'), findsOneWidget);
      expect(find.text('此操作不可撤销。'), findsOneWidget);
      await tester.tap(find.byKey(const Key('strong-confirm-cancel')));
      await tester.pumpAndSettle();
      final kept = await session.service.notesStore.loadState();
      expect(kept.notes.any((note) => note.id == id), isTrue, reason: '取消零变更');

      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除这条笔记'));
      await tester.pumpAndSettle();
      final after = await session.service.notesStore.loadState();
      expect(
        after.notes.any((note) => note.id == id),
        isFalse,
        reason: '确认后与详情页同一删除入口',
      );
      expect(find.text('这条笔记已删除'), findsOneWidget);
      expect(button, findsNothing, reason: '成功后按钮收起');
    });

    testWidgets('体重卡：删除记录先弹强确认，取消不变，确认后走体重仓储删除', (tester) async {
      coreNow = () => DateTime(2026, 12, 7, 9);
      final raw = FakeRawStore();
      final session = await _buildSession(raw);
      final repo = PersistedWeightRepository(session: session);
      final record = await _seedWeight(session);
      final id = record.id;

      await _pumpQuickActions(
        tester,
        session,
        module: CardModule.weight,
        id: id,
      );
      final button = find.byKey(Key('card-quick-weight-$id'));
      expect(button, findsOneWidget);
      expect(find.text('删除记录'), findsOneWidget);

      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('删除「65.0 公斤」？'), findsOneWidget, reason: '标题点名删哪一条');
      expect(
        find.text('只删这一条，其他记录与体重设置不受影响。'),
        findsOneWidget,
        reason: '范围写明只删这一条',
      );
      await tester.tap(find.byKey(const Key('strong-confirm-cancel')));
      await tester.pumpAndSettle();
      expect(
        (await repo.list()).any((entry) => entry.id == id),
        isTrue,
        reason: '取消零变更',
      );

      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除这条体重记录'));
      await tester.pumpAndSettle();
      expect(
        (await repo.list()).any((entry) => entry.id == id),
        isFalse,
        reason: '确认后与详情页同一删除入口',
      );
      expect(find.text('这条体重记录已删除'), findsOneWidget);
      expect(button, findsNothing, reason: '成功后按钮收起');
    });

    testWidgets('物品卡：已用完先弹强确认，取消不变，确认后写 handledAt 并撤预排', (
      tester,
    ) async {
      coreNow = () => DateTime(2026, 12, 7, 9);
      final raw = FakeRawStore();
      final session = await _buildSession(raw);
      final repo = PersistedExpiryRepository(session: session);
      final record = await _seedExpiry(session);
      final id = record.id;
      final cancelled = <String>[];
      installScheduledCancelHook((String itemId) async {
        cancelled.add(itemId);
      });

      await _pumpQuickActions(
        tester,
        session,
        module: CardModule.expiry,
        id: id,
      );
      final button = find.byKey(Key('card-quick-expiry-$id'));
      expect(button, findsOneWidget);
      expect(find.text('已用完'), findsOneWidget);

      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(
        find.text('要把「酸奶」标记为已用完吗？'),
        findsOneWidget,
        reason: '标题点名哪件物品',
      );
      expect(
        find.text('标记后它会退出统计卡和提醒（物品本身仍留在台账里）。'),
        findsOneWidget,
        reason: '后果说清：退出统计和提醒、物品仍在台账',
      );
      expect(
        find.text('之后可以在物品页的「已处理」下看到它。'),
        findsOneWidget,
        reason: '说清之后在哪里还能看到',
      );
      expect(find.text('此操作不可撤销。'), findsOneWidget);
      await tester.tap(find.byKey(const Key('strong-confirm-cancel')));
      await tester.pumpAndSettle();
      expect((await repo.find(id))!.handledAt, isNull, reason: '取消零变更');
      expect(cancelled, isEmpty, reason: '取消不撤预排');

      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text('标记为已用完'));
      await tester.pumpAndSettle();
      final saved = await repo.find(id);
      expect(saved!.handledAt, todayIso(), reason: '确认后写 handledAt');
      expect(cancelled, <String>[id], reason: '撤掉这件物品的准点预排');
      expect(find.text('「酸奶」已标记为已用完'), findsOneWidget);
      expect(button, findsNothing, reason: '成功后按钮收起');
    });
  });

  testWidgets('记录已不在：四类卡都用中性说明、不挂按钮（不是红色出错行）', (tester) async {
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    const cases = <(CardModule, String, String)>[
      (CardModule.ledger, 'L-missing', '原记账已不存在'),
      (CardModule.notes, 'n-missing', '原笔记已不存在'),
      (CardModule.weight, 'w-missing', '原体重记录已不存在'),
      (CardModule.expiry, 'e-missing', '原物品已不存在'),
    ];

    for (final (module, id, expected) in cases) {
      await _pumpQuickActions(tester, session, module: module, id: id);
      final text = find.text(expected);
      expect(text, findsOneWidget, reason: module.name);
      expect(
        find.byKey(Key('card-quick-error-$id')),
        findsNothing,
        reason: '读侧缺记录是正常状态，不是写失败的出错行',
      );
      expect(
        tester.widget<Text>(text).style?.color,
        AppTokens.light.color('sub'),
        reason: '与待办 / 习惯同口径：中性说明色',
      );
      expect(
        find.byKey(Key('card-quick-${module.name}-$id')),
        findsNothing,
        reason: '拿不到记录就不挂按钮',
      );
    }
  });

  testWidgets('同一记录的两张卡：一张删除后另一张显示中性「原记账已不存在」', (
    tester,
  ) async {
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final record = await _seedLedger(session);
    final id = record.id;
    final key = Key('card-quick-ledger-$id');

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          storageSessionProvider.overrideWithValue(session),
        ],
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: Scaffold(
            body: Column(
              children: <Widget>[
                RecordQuickActions(module: CardModule.ledger, id: id),
                RecordQuickActions(module: CardModule.ledger, id: id),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(key), findsNWidgets(2), reason: '两张卡都挂着删除按钮');

    await tester.tap(find.byKey(key).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除这笔记账'));
    await tester.pumpAndSettle();

    expect(find.text('这笔记账已删除'), findsOneWidget, reason: '操作的那张卡给结果说明');
    final neutral = find.text('原记账已不存在');
    expect(neutral, findsOneWidget, reason: '另一张卡读侧缺记录用中性说明');
    expect(
      tester.widget<Text>(neutral).style?.color,
      AppTokens.light.color('sub'),
      reason: '不能画成红色错误',
    );
    expect(find.byKey(Key('card-quick-error-$id')), findsNothing);
  });

  testWidgets('记账删除失败：出错行如实报因，记录不变、仍可重试', (tester) async {
    const record = LedgerRecord(
      id: 'L-fail',
      amountCents: 1200,
      direction: LedgerDirection.out,
      categoryId: 'food',
      categoryName: '餐饮',
      dateKey: '2026-12-07',
    );
    final repo = _FailingLedgerRepository(
      seed: const <LedgerRecord>[record],
    );
    final raw = FakeRawStore();
    final session = await _buildSession(raw);

    await _pumpQuickActions(
      tester,
      session,
      module: CardModule.ledger,
      id: record.id,
      overrides: <Override>[
        ledgerRepositoryProvider.overrideWithValue(repo),
      ],
    );
    await tester.tap(find.byKey(Key('card-quick-ledger-${record.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除这笔记账'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(Key('card-quick-error-${record.id}')),
      findsOneWidget,
      reason: '原因显示在现有出错行',
    );
    expect(find.text('这笔记账已经不在了，删除没落上。'), findsOneWidget);
    expect(await repo.find(record.id), isNotNull, reason: '失败记录不变');
    expect(
      find.byKey(Key('card-quick-ledger-${record.id}')),
      findsOneWidget,
      reason: '仍可再次尝试',
    );
  });

  testWidgets('笔记删除失败：出错行如实报因，记录不变、仍可重试', (tester) async {
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final id = await _seedNote(session, title: '周报草稿');
    final commands = _FailingNotesCommands(session.service.notesStore);

    await _pumpQuickActions(
      tester,
      session,
      module: CardModule.notes,
      id: id,
      overrides: <Override>[
        notesCommandsProvider.overrideWithValue(commands),
      ],
    );
    await tester.tap(find.byKey(Key('card-quick-notes-$id')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除这条笔记'));
    await tester.pumpAndSettle();

    expect(find.byKey(Key('card-quick-error-$id')), findsOneWidget);
    expect(find.text('笔记没能写进去，可以再试一次。'), findsOneWidget);
    final kept = await session.service.notesStore.loadState();
    expect(kept.notes.any((note) => note.id == id), isTrue, reason: '失败记录不变');
    expect(find.byKey(Key('card-quick-notes-$id')), findsOneWidget, reason: '仍可重试');
  });

  testWidgets('写失败且记录已被删：出错行如实说「可能已经被删了」', (tester) async {
    final raw = FakeRawStore();
    final session = await _buildSession(raw);
    final id = await _seedNote(session, title: '周报草稿');
    final commands = _NotFoundNotesCommands(session.service.notesStore);

    await _pumpQuickActions(
      tester,
      session,
      module: CardModule.notes,
      id: id,
      overrides: <Override>[
        notesCommandsProvider.overrideWithValue(commands),
      ],
    );
    await tester.tap(find.byKey(Key('card-quick-notes-$id')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除这条笔记'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(Key('card-quick-error-$id')),
      findsOneWidget,
      reason: '写失败（对象已不存在）仍走出错行',
    );
    expect(find.text('没找到这条笔记，可能已经被删了。'), findsOneWidget);
  });

  testWidgets('体重删除失败：出错行如实报因，记录不变、仍可重试', (tester) async {
    const record = WeightEntry(
      id: 'w-fail',
      grams: 65000,
      dateKey: '2026-12-07',
      unit: 'kg',
    );
    final repo = _FailingWeightRepository(seed: const <WeightEntry>[record]);
    final raw = FakeRawStore();
    final session = await _buildSession(raw);

    await _pumpQuickActions(
      tester,
      session,
      module: CardModule.weight,
      id: record.id,
      overrides: <Override>[
        weightRepositoryProvider.overrideWithValue(repo),
      ],
    );
    await tester.tap(find.byKey(Key('card-quick-weight-${record.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除这条体重记录'));
    await tester.pumpAndSettle();

    expect(find.byKey(Key('card-quick-error-${record.id}')), findsOneWidget);
    expect(find.text('这条体重记录已经不在了，删除没落上。'), findsOneWidget);
    expect(
      (await repo.list()).any((entry) => entry.id == record.id),
      isTrue,
      reason: '失败记录不变',
    );
    expect(
      find.byKey(Key('card-quick-weight-${record.id}')),
      findsOneWidget,
      reason: '仍可重试',
    );
  });

  testWidgets('物品标记失败：出错行如实报因，记录不变、仍可重试', (tester) async {
    const record = ExpiryRecord(
      id: 'e-fail',
      name: '牛奶',
      categoryId: 'c_food',
      categoryName: '食品',
      directExpiryDate: '2026-12-20',
    );
    final repo = _FailingExpiryRepository(items: const <ExpiryRecord>[record]);
    final raw = FakeRawStore();
    final session = await _buildSession(raw);

    await _pumpQuickActions(
      tester,
      session,
      module: CardModule.expiry,
      id: record.id,
      overrides: <Override>[
        expiryRepositoryProvider.overrideWithValue(repo),
      ],
    );
    await tester.tap(find.byKey(Key('card-quick-expiry-${record.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('标记为已用完'));
    await tester.pumpAndSettle();

    expect(find.byKey(Key('card-quick-error-${record.id}')), findsOneWidget);
    expect(find.text('这件物品已经不在了，修改没落上。'), findsOneWidget);
    expect((await repo.find(record.id))!.handledAt, isNull, reason: '失败记录不变');
    expect(
      find.byKey(Key('card-quick-expiry-${record.id}')),
      findsOneWidget,
      reason: '仍可重试',
    );
  });

  testWidgets('保存进行中：按钮置灰并显示「保存中…」，完成后换成结果说明', (tester) async {
    const record = LedgerRecord(
      id: 'L-slow',
      amountCents: 3500,
      direction: LedgerDirection.out,
      categoryId: 'food',
      categoryName: '餐饮',
      dateKey: '2026-12-07',
    );
    final repo = _BlockingLedgerRepository(
      seed: const <LedgerRecord>[record],
    );
    final raw = FakeRawStore();
    final session = await _buildSession(raw);

    await _pumpQuickActions(
      tester,
      session,
      module: CardModule.ledger,
      id: record.id,
      overrides: <Override>[
        ledgerRepositoryProvider.overrideWithValue(repo),
      ],
    );
    final button = find.byKey(Key('card-quick-ledger-${record.id}'));
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除这笔记账'));
    await tester.pumpAndSettle();

    expect(find.text('保存中…'), findsOneWidget);
    expect(
      tester.widget<TextButton>(button).onPressed,
      isNull,
      reason: '保存中按钮不能再点',
    );

    repo.gate.complete(true);
    await tester.pumpAndSettle();

    expect(find.text('保存中…'), findsNothing);
    expect(find.text('这笔记账已删除'), findsOneWidget);
    expect(await repo.find(record.id), isNull);
  });

  group('四类真实结果卡：id 只在卡内动作里（生产形状）', () {
    setUp(() {
      coreNow = () => DateTime(2026, 12, 7, 9);
    });

    test('ledger.add 的卡尾 id 来自 view 动作', () async {
      final signed = await _toolRig();
      final result = await const LedgerAddTool().execute(<String, Object>{
        'amount': 35.0,
        'category': '餐饮',
        'direction': 'out',
        'date': '2026-12-07',
      }, signed.ctx);
      expect(result.status, ToolStatus.ok);
      expect(result.card.recordId, isNull, reason: '生产结果卡不写 recordId');
      final id = result.data!['id'] as String;
      expect(result.card.quickRecordId, id, reason: 'id 只能从卡内 view 动作取');
    });

    test('notes.add 的卡尾 id 来自 view 动作', () async {
      final signed = await _toolRig();
      final result = await const NotesAddTool().execute(<String, Object>{
        'title': '会议纪要',
        'body': '下周一前交草稿',
      }, signed.ctx);
      expect(result.status, ToolStatus.ok);
      expect(result.card.recordId, isNull);
      final id = result.data!['id'] as String;
      expect(result.card.quickRecordId, id);
    });

    test('weight.add 的卡尾 id 来自 view 动作', () async {
      final signed = await _toolRig();
      final result = await const WeightAddTool().execute(<String, Object>{
        'value': 65.0,
        'date': '2026-12-07',
      }, signed.ctx);
      expect(result.status, ToolStatus.ok);
      expect(result.card.recordId, isNull);
      final id = result.data!['id'] as String;
      expect(result.card.quickRecordId, id);
    });

    test('expiry.add 的卡尾 id 来自 view 动作', () async {
      final signed = await _toolRig();
      final result = await const ExpiryAddTool().execute(<String, Object>{
        'name': '酸奶',
        'directExpiryDate': '2026-12-20',
      }, signed.ctx);
      expect(result.status, ToolStatus.ok);
      expect(result.card.recordId, isNull);
      final id = result.data!['id'] as String;
      expect(result.card.quickRecordId, id);
    });
  });

  group('原无身份的卡片补 recordId（quickRecordId 取得到记录 id）', () {
    setUp(() {
      coreNow = () => DateTime(2026, 12, 7, 9);
    });

    test('todo.complete 的「已经是完成状态了」卡', () async {
      final signed = await _toolRig();
      final todoId = await _seedTodo(signed.todoCommands);
      expect((await signed.todoCommands.complete(todoId)).ok, isTrue);

      final result = await const TodoCompleteTool().execute(
        <String, Object>{'id': todoId},
        signed.ctx,
      );
      expect(result.card.summary, contains('已经是完成状态了'));
      expect(result.card.quickRecordId, todoId);
    });

    test('todo.uncomplete 成功卡', () async {
      final signed = await _toolRig();
      final todoId = await _seedTodo(signed.todoCommands);
      expect((await signed.todoCommands.complete(todoId)).ok, isTrue);

      final result = await const TodoUncompleteTool().execute(
        <String, Object>{'id': todoId},
        signed.ctx,
      );
      expect(result.status, ToolStatus.ok);
      expect(result.card.summary, contains('已取消完成'));
      expect(result.card.quickRecordId, todoId);
    });

    test('habit.uncheck 成功卡', () async {
      final signed = await _toolRig();
      final habitId = await _seedHabit(signed.habitsCommands);
      expect((await signed.habitsCommands.checkIn(habitId)).ok, isTrue);

      final result = await const HabitUncheckTool().execute(
        <String, Object>{'id': habitId},
        signed.ctx,
      );
      expect(result.status, ToolStatus.ok);
      expect(result.card.summary, contains('已撤销今天的打卡'));
      expect(result.card.recordId, habitId);
      expect(result.card.quickRecordId, habitId);
      final restored = result.card.historySnapshot();
      expect(restored.recordId, habitId);
      expect(restored.quickRecordId, habitId);
    });

    test('habit.stats 查询卡', () async {
      final signed = await _toolRig();
      final habitId = await _seedHabit(signed.habitsCommands);
      expect((await signed.habitsCommands.checkIn(habitId)).ok, isTrue);

      final result = await const HabitStatsTool().execute(
        <String, Object>{'id': habitId},
        signed.ctx,
      );
      expect(result.card.kind, CardKind.query);
      expect(result.card.fields.map((item) => item.label), contains('连续'));
      expect(result.card.recordId, habitId);
      expect(result.card.quickRecordId, habitId);
    });
  });
}

/// 工具 rig：命令层 / 服务包共用同一份存储（与生产绑定同形）。
class _ToolRig {
  _ToolRig(this.todoCommands, this.habitsCommands, this.ctx);

  final TodoCommands todoCommands;
  final HabitsCommands habitsCommands;
  final ToolContext ctx;
}

Future<_ToolRig> _toolRig() async {
  final raw = FakeRawStore();
  final session = await _buildSession(raw);
  final todoRepo = PersistedTodoRepository(session: session);
  final habitsCommands = HabitsCommands(session.service.habitsStore);
  final notesCommands = NotesCommands(session.service.notesStore);
  final services = ToolServices(
    ledger: InMemoryLedgerRepository(),
    expiry: InMemoryExpiryRepository(),
    todo: todoRepo,
    weight: InMemoryWeightRepository(),
    kit: const TransitionalKitService(),
    todoCommands: todoRepo.commands,
    notesCommands: notesCommands,
    habitsCommands: habitsCommands,
  );
  return _ToolRig(
    todoRepo.commands,
    habitsCommands,
    ToolContext(
      services: services,
      today: '2026-12-07',
      now: DateTime(2026, 12, 7, 9),
      messageId: 'm-quick-actions',
    ),
  );
}

/// 用 Completer 门控习惯打卡写入，覆盖保存中的按钮状态。
class _BlockingHabitsCommands extends HabitsCommands {
  _BlockingHabitsCommands(super.store);

  final Completer<void> gate = Completer<void>();

  @override
  Future<CommandOutcome> checkIn(String habitId) async {
    await gate.future;
    return super.checkIn(habitId);
  }
}

/// 删除失败（返回 false）的账目仓储：失败后记录仍在。
class _FailingLedgerRepository extends InMemoryLedgerRepository {
  _FailingLedgerRepository({super.seed});

  @override
  Future<bool> remove(String id) async => false;
}

/// 删除失败（返回 false）的体重仓储：失败后记录仍在。
class _FailingWeightRepository extends InMemoryWeightRepository {
  _FailingWeightRepository({super.seed});

  @override
  Future<bool> remove(String id) async => false;
}

/// 标记失败（抛写异常）的物品仓储：失败后记录保持原样。
class _FailingExpiryRepository extends InMemoryExpiryRepository {
  _FailingExpiryRepository({super.items});

  @override
  Future<ExpiryRecord> update(ExpiryRecord record) async {
    throw const ToolWriteException('这件物品已经不在了，修改没落上。');
  }
}

/// 删除失败的笔记命令层（记录仍在）。
class _FailingNotesCommands extends NotesCommands {
  _FailingNotesCommands(super.store);

  @override
  Future<CommandOutcome> delete(String noteId) async =>
      CommandOutcome.failOf(CommandOutcome.reasonSaveFailed);
}

/// 删除时「对象已不存在」的笔记命令层（模拟确认后记录被删的写失败）。
class _NotFoundNotesCommands extends NotesCommands {
  _NotFoundNotesCommands(super.store);

  @override
  Future<CommandOutcome> delete(String noteId) async =>
      CommandOutcome.failOf(CommandOutcome.reasonNotFound);
}

/// 删除卡在 Completer 上的账目仓储：用来观察「保存中…」。
class _BlockingLedgerRepository extends InMemoryLedgerRepository {
  _BlockingLedgerRepository({super.seed});

  final Completer<bool> gate = Completer<bool>();

  @override
  Future<bool> remove(String id) async {
    await gate.future;
    return super.remove(id);
  }
}
