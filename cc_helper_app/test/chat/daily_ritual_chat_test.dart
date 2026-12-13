// ============================================================================
// test/chat/daily_ritual_chat_test.dart —— 对话内晨间规划卡（PA-2A 步骤 6）
// ----------------------------------------------------------------------------
// 依据：工单 docs/development/personal-agent-2026-12-10/workorders/PA-2A.md
//       §3 步骤 6（「当日首次进对话晨间卡挂在简报装配点旁、独立频控键」）、
//       §4 测试 6（触发条件 / 频控）；设计第二章 §3.1 / §4 第 3 条。
//
// 【覆盖】（接线级：走真实控制器与真实仓储，不泵界面）
//   ① 当日首次进对话出一张 `CardModule.ritual` 卡（摘要 = 标题行整句）；
//   ② 与晨间推送共用频控键：已有同日「已发」→ 不出卡；
//   ③ 同一天再调不重复出卡（会话内兜底）；
//   ④ 次日频控键换日 → 再出一张；
//   ⑤ 仪式开关关 → 不出卡、不写频控键；
//   ⑥ 三域全空 → 不出卡、不写频控键；
//   ⑦ 草稿**不入历史**（设计 §4 第 3 条）；
//   ⑧ 不消费简报频控键（两条频控互不影响）；
//   ⑨ 回前台链路（`onAppResumed`）里确实挂着这一步（不是只有方法没人调）。
//
// ⚠️ 本步不运行测试（流程串行执行）；每条断言都是照实现逐条推演写的。
// ============================================================================

import 'package:cc_helper_app/agent/cards.dart' show CardAction, CardModule;
import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/daily_ritual.dart'
    show
        DailyRitual,
        DailyRitualBuilder,
        DailyRitualPhase,
        DailyRitualPrefKeys,
        ritualConfirmActionId;
import 'package:cc_helper_app/agent/date_utils.dart' show todayIso;
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/chat/chat_state.dart' show ChatEntry, ChatRole;
import 'package:cc_helper_app/notify/daily_ritual_trigger.dart'
    show kDailyRitualChatEntryText;
import 'package:cc_helper_app/notify/notify_prefs.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/today/daily_plan_page.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../notify/notify_fakes.dart';
import '../support/fake_raw_store.dart';
import '../support/mocks.dart';

/// 造一份**独立的**内存存储会话（每用例一份；同 `briefing_render_test`）。
Future<StorageSession> _buildSession() async {
  final store = FakeRawStore();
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

/// 记账型历史源（既读得动，也记下写入 → 验证「草稿不入历史」）。
class _RecordingHistorySource implements ChatHistorySource, ChatHistoryWriter {
  /// 追加进来的历史条目。
  final List<ChatHistoryEntry> appended = <ChatHistoryEntry>[];

  @override
  Future<void> append(ChatHistoryEntry entry) async {
    appended.add(entry);
  }

  @override
  Future<ChatHistoryPage> loadOlder({String? beforeId, int limit = 50}) async {
    return ChatHistoryPage.empty;
  }
}

/// 对话控制器 + 轻偏好 + 历史源的装配。
class _ChatRig {
  /// 构造装配。
  _ChatRig({
    required this.container,
    required this.session,
    required this.prefs,
    required this.history,
  });

  /// Riverpod 容器（测试自建、用例结束 dispose）。
  final ProviderContainer container;

  /// 真实存储会话（可查库）。
  final StorageSession session;

  /// 轻偏好（设置 + 频控键，同一份）。
  final MemorySettingsPrefs prefs;

  /// 记账型历史源。
  final _RecordingHistorySource history;

  /// 对话控制器。
  ChatController get controller =>
      container.read(chatControllerProvider.notifier);

  /// 当前消息流。
  List<ChatEntry> get entries => container.read(chatControllerProvider).entries;

  /// 消息流里的仪式卡条目。
  List<ChatEntry> get ritualEntries => entries
      .where((ChatEntry entry) => entry.card?.module == CardModule.ritual)
      .toList();

  /// 造一条待办（走生产同款命令层；返回 id）。
  Future<String> addTodo(String title, {required String dueISO}) async {
    final commands = container.read(toolServicesProvider).todoCommands!;
    final outcome = await commands.add(title: title, dueISO: dueISO);
    expect(outcome.ok, isTrue, reason: '造数：新建待办「$title」');
    return ((outcome.data! as Map<String, dynamic>)['task']!
            as Map<String, dynamic>)['id']!
        as String;
  }
}

Future<_ChatRig> _buildChat({Map<String, Object>? prefs}) async {
  final session = await _buildSession();
  final history = _RecordingHistorySource();
  final settingsPrefs = MemorySettingsPrefs(prefs);
  final container = ProviderContainer(
    overrides: [
      storageSessionProvider.overrideWithValue(session),
      keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
      llmClientProvider.overrideWithValue(ScriptedLlmClient()),
      chatHistoryProvider.overrideWithValue(history),
      notifyGatewayProvider.overrideWithValue(FakeNotifyGateway()),
      notifyPrefsProvider.overrideWith((ref) async => MemoryNotifyPrefs()),
      settingsPrefsProvider.overrideWith((ref) async => settingsPrefs),
    ],
  );
  return _ChatRig(
    container: container,
    session: session,
    prefs: settingsPrefs,
    history: history,
  );
}

/// 固定的「今天」= 设备本地 2026-12-13 07:00。
DateTime _fixedClock() => DateTime(2026, 12, 13, 7, 0);

/// 记数版 builder（T8：证明 build 真的被执行，而不是接线异常被吞）。
class _CountingBuilder implements DailyRitualBuilder {
  /// 构造（包住真实 builder）。
  _CountingBuilder(this.inner, this.onBuild);

  /// 真实 builder。
  final DailyRitualBuilder inner;

  /// 每次 build 回调一次。
  final void Function() onBuild;

  @override
  Future<DailyRitual> build(DailyRitualPhase phase) {
    onBuild();
    return inner.build(phase);
  }

  @override
  Future<bool> alreadySent(DailyRitualPhase phase, String dateKey) =>
      inner.alreadySent(phase, dateKey);

  @override
  Future<void> markSent(DailyRitualPhase phase, String dateKey) =>
      inner.markSent(phase, dateKey);
}

/// 让 `unawaited` 的内部异步路径跑完（同 `card_action_routing_test`）。
Future<void> _settle() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('当日首次进对话出一张晨间规划卡：独立频控键、草稿不入历史', () async {
    final rig = await _buildChat();
    addTearDown(rig.container.dispose);
    await rig.addTodo('交周报', dueISO: '2026-12-13');

    await rig.controller.deliverMorningRitualIfNeeded(clock: _fixedClock);

    final cards = rig.ritualEntries;
    expect(cards, hasLength(1), reason: '当日首次进对话出且只出一张');
    expect(cards.single.text, kDailyRitualChatEntryText);
    expect(cards.single.card!.statusLabel, '待确认');
    expect(cards.single.card!.summary, startsWith('今天有 0 个日程、1 个待办、0 个习惯'));
    expect(
      rig.prefs.getString(DailyRitualPrefKeys.morningSentDate),
      '2026-12-13',
    );
    expect(rig.history.appended, isEmpty, reason: '草稿不留历史（设计 §4 第 3 条）');
  });

  test('同一天再调不重复出卡（会话内兜底）', () async {
    final rig = await _buildChat();
    addTearDown(rig.container.dispose);
    await rig.addTodo('交周报', dueISO: '2026-12-13');

    await rig.controller.deliverMorningRitualIfNeeded(clock: _fixedClock);
    await rig.controller.deliverMorningRitualIfNeeded(clock: _fixedClock);

    expect(rig.ritualEntries, hasLength(1));
    expect(
      rig.prefs.getString(DailyRitualPrefKeys.morningSentDate),
      '2026-12-13',
    );
  });

  test('晨间推送已发过（频控键 = 当日）→ 不出卡', () async {
    final rig = await _buildChat(
      prefs: <String, Object>{
        DailyRitualPrefKeys.morningSentDate: '2026-12-13',
      },
    );
    addTearDown(rig.container.dispose);
    await rig.addTodo('交周报', dueISO: '2026-12-13');

    await rig.controller.deliverMorningRitualIfNeeded(clock: _fixedClock);

    expect(rig.ritualEntries, isEmpty, reason: '推送与对话卡共用一枚频控键');
    expect(rig.history.appended, isEmpty);
  });

  test('仪式开关关 → 不出卡、不写频控键', () async {
    final rig = await _buildChat(
      prefs: <String, Object>{DailyRitualPrefKeys.enabled: false},
    );
    addTearDown(rig.container.dispose);
    await rig.addTodo('交周报', dueISO: '2026-12-13');

    await rig.controller.deliverMorningRitualIfNeeded(clock: _fixedClock);

    expect(rig.ritualEntries, isEmpty);
    expect(rig.prefs.getString(DailyRitualPrefKeys.morningSentDate), isNull);
    expect(rig.history.appended, isEmpty);
  });

  test('三域全空 → 不出卡、不写频控键（今日页那行不在这里）', () async {
    final rig = await _buildChat();
    addTearDown(rig.container.dispose);
    var builds = 0;

    await rig.controller.deliverMorningRitualIfNeeded(
      clock: _fixedClock,
      wrapBuilder: (DailyRitualBuilder inner) =>
          _CountingBuilder(inner, () => builds += 1),
    );

    expect(builds, 1, reason: 'build 真的被执行过 → 是「按规则不出」而不是接线异常被吞（T8）');
    expect(rig.ritualEntries, isEmpty);
    expect(rig.prefs.getString(DailyRitualPrefKeys.morningSentDate), isNull);
  });

  test('次日频控键换日 → 再出一张', () async {
    final rig = await _buildChat();
    addTearDown(rig.container.dispose);
    await rig.addTodo('交周报', dueISO: '2026-12-13');
    await rig.addTodo('买菜', dueISO: '2026-12-14');

    await rig.controller.deliverMorningRitualIfNeeded(clock: _fixedClock);
    expect(rig.ritualEntries, hasLength(1));

    await rig.controller.deliverMorningRitualIfNeeded(
      clock: () => DateTime(2026, 12, 14, 7, 0),
    );
    expect(rig.ritualEntries, hasLength(2));
    expect(
      rig.prefs.getString(DailyRitualPrefKeys.morningSentDate),
      '2026-12-14',
    );
  });

  test('仪式卡不消费简报频控键（两条频控互不影响）', () async {
    final rig = await _buildChat();
    addTearDown(rig.container.dispose);
    await rig.addTodo('交周报', dueISO: '2026-12-13');

    await rig.controller.deliverMorningRitualIfNeeded(clock: _fixedClock);

    expect(rig.ritualEntries, hasLength(1));
    expect(rig.prefs.getString(SettingsPrefKeys.briefingSentDate), isNull);
  });

  test('回前台链路（onAppResumed）里确实挂着晨间卡', () async {
    final rig = await _buildChat();
    addTearDown(rig.container.dispose);
    final today = todayIso();
    await rig.addTodo('交周报', dueISO: today);

    await rig.controller.onAppResumed();

    expect(rig.ritualEntries, hasLength(1), reason: '不是只有方法没人调');
    expect(rig.prefs.getString(DailyRitualPrefKeys.morningSentDate), today);
  });

  test('晨间卡「确认今日计划」有处理器：按 payload id 逐件落提醒（C1）', () async {
    final rig = await _buildChat();
    addTearDown(rig.container.dispose);
    final ids = <String>[
      await rig.addTodo('交周报', dueISO: '2026-12-13'),
      await rig.addTodo('买菜', dueISO: '2026-12-13'),
      await rig.addTodo('复盘', dueISO: '2026-12-13'),
    ];
    // 新建待办默认落 `mode:'default'`（AD-018）：确认后应改为 atDeadline
    // （M1），这个变化本身就是「CTA 真的写了」的证据，不需要先清空。

    await rig.controller.deliverMorningRitualIfNeeded(clock: _fixedClock);
    final card = rig.ritualEntries.single.card!;
    final action = card.actions.firstWhere(
      (item) => item.id == ritualConfirmActionId,
    );
    expect(
      (action.payload['todoIds']! as List<Object?>).cast<String>(),
      unorderedEquals(ids),
    );

    rig.controller.onCardAction(action);
    await _settle();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await _settle();

    final tasks = (await rig.session.service.todoStore.loadState()).tasks;
    for (final id in ids) {
      final task = tasks.firstWhere((item) => item['id'] == id);
      expect(task['reminder'], <String, dynamic>{
        'mode': 'atDeadline',
        'sound': 'inherit',
      }, reason: '卡片确认应为主 CTA 真实落提醒（不再是静默死按钮）');
    }
    final replies = rig.entries
        .where((ChatEntry entry) => entry.role == ChatRole.agent)
        .map((ChatEntry entry) => entry.text)
        .join(' | ');
    expect(replies, contains('已为 3 件落好提醒'));
  });

  test('晨间卡确认失败：回人类文案，不暴露 ritual 内部码（M2）', () async {
    final rig = await _buildChat();
    addTearDown(rig.container.dispose);
    // 没有到期日的待办：确认落提醒时聚合层回 `ritual_item_invalid`。
    final id = await rig.addTodo('整理桌面', dueISO: '');
    final before = (await rig.session.service.todoStore.loadState()).tasks
        .firstWhere((task) => task['id'] == id)['reminder'];

    rig.controller.onCardAction(
      CardAction(
        id: ritualConfirmActionId,
        label: '确认今日计划',
        payload: <String, Object>{
          'todoIds': <String>[id],
        },
      ),
    );
    await _settle();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await _settle();

    final replies = rig.entries
        .where((ChatEntry entry) => entry.role == ChatRole.agent)
        .map((ChatEntry entry) => entry.text)
        .join(' | ');
    expect(replies, contains('这条现在不适合这个操作'));
    expect(
      replies,
      isNot(contains('ritual_item_invalid')),
      reason: '内部原因码不展示给用户',
    );
    expect(replies, isNot(contains('这条没能记上')));
    final after = (await rig.session.service.todoStore.loadState()).tasks
        .firstWhere((task) => task['id'] == id)['reminder'];
    expect(after, before, reason: '失败不写库');
  });

  testWidgets('晨间卡「查看今日规划」打开今日规划页（C1）', (tester) async {
    // 首屏没有用户消息时页面按「空态引导顶部对齐视口顶」定位（ChatPage
    // `_jumpToLatest`），引导占到 ~571 逻辑像素高，默认 800×600 视口下
    // 上方的仪式卡根本不被 ListView 布局（`find.text` 找不到）。
    // 本用例要验证的是 CTA 导航，不是首屏定位 → 放大视口让整条消息流
    // 都参与布局（同目录 `briefing_render_test.dart` 的既有做法）。
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final rig = await _buildChat();
    addTearDown(rig.container.dispose);
    await rig.addTodo('交周报', dueISO: todayIso());

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: rig.container,
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const ChatPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // 首帧后的历史装载 / 简报闸 / 晨间卡是异步链 → 给真实时间再晾一帧。
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(find.text('查看今日规划'), findsOneWidget, reason: '前置：当日首次进对话出晨间卡');

    await tester.tap(find.text('查看今日规划'));
    await tester.pumpAndSettle();
    expect(find.byType(DailyPlanPage), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('未知卡片动作不静默：回一条如实引导（T10）', () async {
    final rig = await _buildChat();
    addTearDown(rig.container.dispose);

    rig.controller.onCardAction(
      const CardAction(id: 'no_such_action', label: '未知按钮'),
    );
    await _settle();

    final replies = rig.entries
        .where((ChatEntry entry) => entry.role == ChatRole.agent)
        .map((ChatEntry entry) => entry.text)
        .join(' | ');
    expect(replies, contains('这个按钮这次没有对应的动作'));
  });

  test('晨间卡确认 payload 为空：不写库、如实回（T10）', () async {
    final rig = await _buildChat();
    addTearDown(rig.container.dispose);
    final id = await rig.addTodo('交周报', dueISO: '2026-12-13');
    final before = (await rig.session.service.todoStore.loadState()).tasks
        .firstWhere((task) => task['id'] == id)['reminder'];

    rig.controller.onCardAction(
      const CardAction(
        id: ritualConfirmActionId,
        label: '确认今日计划',
        payload: <String, Object>{'todoIds': <String>[]},
      ),
    );
    await _settle();

    final after = (await rig.session.service.todoStore.loadState()).tasks
        .firstWhere((task) => task['id'] == id)['reminder'];
    expect(after, before, reason: '没有可确认 id 时不改动任何待办');
    final replies = rig.entries
        .where((ChatEntry entry) => entry.role == ChatRole.agent)
        .map((ChatEntry entry) => entry.text)
        .join(' | ');
    expect(replies, contains('这张卡没有可确认的待办'));
  });
}
