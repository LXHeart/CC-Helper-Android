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
//     recordId 后 quickRecordId 取得到记录 id。
// ============================================================================

import 'package:cc_helper_app/agent/cards.dart';
import 'package:cc_helper_app/agent/commands/habit_commands.dart'
    show HabitsCommands, habitTodayKey;
import 'package:cc_helper_app/agent/commands/todo_commands.dart'
    show TodoCommands;
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart' show TodoRecord;
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart' show TransitionalKitService;
import 'package:cc_helper_app/agent/persisted_data.dart'
    show PersistedTodoRepository, StorageSession;
import 'package:cc_helper_app/agent/tool_registry.dart' show ToolContext;
import 'package:cc_helper_app/agent/tools/habit_tools.dart';
import 'package:cc_helper_app/agent/tools/todo_tools.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/chat/widgets/record_quick_actions.dart';
import 'package:cc_helper_app/chat/widgets/result_card.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow, setDB;
import 'package:cc_helper_app/data_center/data_center_controller.dart'
    show todoListProvider;
import 'package:cc_helper_app/data_center/data_center_models.dart'
    show DataCenterRead;
import 'package:cc_helper_app/data_center/dc_writes.dart'
    show todoUndoExpiredCopy;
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
      expect(result.card.quickRecordId, habitId);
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
  final services = ToolServices(
    ledger: InMemoryLedgerRepository(),
    expiry: InMemoryExpiryRepository(),
    todo: todoRepo,
    weight: InMemoryWeightRepository(),
    kit: const TransitionalKitService(),
    todoCommands: todoRepo.commands,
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
