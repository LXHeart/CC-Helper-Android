// ============================================================================
// test/today/today_five_sources_test.dart —— 日常安排五源与空态（E1 · 136 表）
// ----------------------------------------------------------------------------
// 依据：docs/development/plans/2026-12-21-obsidian-island-development-manual.md
//       §7.1（今日页与草稿边界）、136 表 E1 的 `today` / `today-empty` 两行。
//
// 【覆盖】
//   today       同日各一条待办 / 日程 / 到期物品 / 习惯 / 睡眠；五个 section
//               都在、计数按条数；从卡片进详情再返回；完成一项后计数同步。
//   today-empty 五源成功读空 → 只出「今天暂无安排」一张卡 + 两个新增入口；
//               从空态点「新增待办」进表单，返回后新记录可见；
//               睡眠读失败 → 该来源显示失败与重试，其余来源照常。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/commands/habit_commands.dart';
import 'package:cc_helper_app/agent/commands/schedule_commands.dart';
import 'package:cc_helper_app/agent/commands/todo_commands.dart';
import 'package:cc_helper_app/agent/date_utils.dart';
import 'package:cc_helper_app/agent/domain_models.dart'
    show ExpiryRecord, TodoRecord;
import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/data_center/data_center_controller.dart'
    hide todayIso;
import 'package:cc_helper_app/data_center/module_detail_page.dart'
    show ModuleDetailPage;
import 'package:cc_helper_app/data_center/module_form_page.dart'
    show ModuleFormPage;
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/storage/storage_session.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/today/today_page.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('五源同日各一条：进详情再返回，完成一项后计数同步', (tester) async {
    final harness = await _harness(tester);
    final today = todayIso();
    final repo = harness.container.read(todoRepositoryProvider);
    final first = await repo.add(
      TodoRecord(id: '', title: '取件', dueDate: today),
    );
    await repo.add(TodoRecord(id: '', title: '交周报', dueDate: today));
    final created = await ScheduleCommands(harness.session.service.scheduleStore)
        .add(
          title: '晨会',
          startDate: today,
          startTime: '10:00',
          endDate: today,
          endTime: '11:00',
        );
    expect(created.ok, isTrue, reason: '造数：日程（${created.reason}）');
    await harness.container
        .read(expiryRepositoryProvider)
        .add(
          ExpiryRecord(
            id: '',
            name: '牛奶',
            categoryId: 'c_food',
            categoryName: '食品',
            directExpiryDate: today,
          ),
        );
    final habit = await HabitsCommands(harness.session.service.habitsStore)
        .create(name: '喝水');
    expect(habit.ok, isTrue, reason: '造数：习惯（${habit.reason}）');
    await _mount(tester, harness.container);

    // 五个 section 都在（不是全空 → 不出空态卡）。
    expect(
      find.byKey(const ValueKey<String>('today-section-todos')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('today-section-schedule')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('today-section-expiry')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('today-section-habits')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('today-section-sleep')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey<String>('today-empty')), findsNothing);

    // 计数：待办 2 项、日程 1 项、物品 1 件、习惯 1 项。
    expect(_countOf(tester, 'todos'), '2 项');
    expect(_countOf(tester, 'schedule'), '1 项');
    expect(_countOf(tester, 'expiry'), '1 件');
    expect(_countOf(tester, 'habits'), '1 项');
    expect(find.textContaining('睡眠'), findsWidgets, reason: '睡眠行在（时长/日期）');

    // 从卡片进详情再返回。
    await tester.tap(find.byKey(ValueKey<String>('today-todo-${first.id}')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<ModuleDetailPage>(find.byType(ModuleDetailPage)).id,
      first.id,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ModuleDetailPage), findsNothing);

    // 完成一项 → 刷新后计数同步（2 → 1）。
    final done = await TodoCommands(
      harness.session.service.todoStore,
    ).complete(first.id);
    expect(done.ok, isTrue, reason: '造数：完成（${done.reason}）');
    await tester.tap(find.bySemanticsLabel('刷新日常安排'));
    await tester.pumpAndSettle();
    expect(_countOf(tester, 'todos'), '1 项');
    expect(
      find.byKey(ValueKey<String>('today-todo-${first.id}')),
      findsNothing,
      reason: '完成的一条不再出现在今天页',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('五源读空 → 空态卡；从空态新增待办返回可见', (tester) async {
    final harness = await _harness(tester, withSleep: false);
    await _mount(tester, harness.container);

    expect(
      find.byKey(const ValueKey<String>('today-empty')),
      findsOneWidget,
    );
    expect(find.text('今天暂无安排'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('today-add-todo')), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('today-add-schedule')),
      findsOneWidget,
    );
    for (final empty in <String>[
      '今天没有到期或逾期的待办',
      '今天没有日程',
      '没有临期或过期的物品',
      '今天没有习惯',
      '昨晚还没有睡眠记录',
    ]) {
      expect(
        find.text(empty),
        findsNothing,
        reason: '五源都空时不再逐段重复「没有…」（只出一张空态卡）',
      );
    }

    await tester.tap(find.byKey(const ValueKey<String>('today-add-todo')));
    await tester.pumpAndSettle();
    expect(find.byType(ModuleFormPage), findsOneWidget);

    // 表单里的日期行是真日期选择器（测试环境无法驱动）→ 这里模拟「用户已保存」
    // 的那一侧写入，返回后由今天页自己重新查询（这条正是要验的部分）。
    await harness.container
        .read(todoRepositoryProvider)
        .add(TodoRecord(id: '', title: '买灯泡', dueDate: todayIso()));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(ModuleFormPage), findsNothing);
    expect(find.text('买灯泡'), findsOneWidget, reason: '返回后重新查询，新记录可见');
    expect(
      find.byKey(const ValueKey<String>('today-empty')),
      findsNothing,
      reason: '有记录了就不再是空态',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('睡眠读失败：该来源显示失败与重试，其余来源照常', (tester) async {
    final harness = await _harness(tester);
    await harness.container
        .read(todoRepositoryProvider)
        .add(TodoRecord(id: '', title: '取件', dueDate: todayIso()));
    harness.raw.failReadKeys.add(StorageKeys.sleep);
    await _mount(tester, harness.container);

    expect(find.text('睡眠读取失败'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('today-section-sleep')),
        matching: find.text('重试'),
      ),
      findsOneWidget,
      reason: '失败来源带自己的重试入口',
    );
    expect(
      find.text('昨晚还没有睡眠记录'),
      findsNothing,
      reason: '读失败不谎称没有记录',
    );
    expect(
      find.byKey(const ValueKey<String>('today-section-todos')),
      findsOneWidget,
      reason: '成功来源仍可用',
    );
    expect(find.text('取件'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('today-empty')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

// ---------------------------------------------------------------------------
// 夹具
// ---------------------------------------------------------------------------

class _Harness {
  _Harness({required this.container, required this.session, required this.raw});

  final ProviderContainer container;
  final StorageSession session;
  final FakeRawStore raw;
}

Future<_Harness> _harness(
  WidgetTester tester, {
  bool withSleep = true,
}) async {
  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final raw = FakeRawStore();
  // 昨晚睡眠：合法信封（起床日记 = 今天）。
  if (withSleep) {
    raw.seed(
      StorageKeys.sleep,
      jsonEncode(<String, dynamic>{
        'version': 1,
        'records': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'sl1',
            'date': todayIso(),
            'bedtime': '23:30',
            'wakeTime': '06:30',
            'minutes': 420,
            'note': '',
            'source': 'manual',
            'edited': false,
            'createdAt': 0,
          },
        ],
        'updatedAt': 0,
      }),
    );
  }
  final queue = SerialWriteQueue();
  final session = StorageSession(
    StorageService(
      rawStore: raw,
      queue: queue,
      todoStore: TodoStore(rawStore: raw, queue: queue),
    ),
  );
  await session.load();
  final container = ProviderContainer(
    overrides: [
      storageSessionProvider.overrideWithValue(session),
      secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
    ],
  );
  addTearDown(container.dispose);
  return _Harness(container: container, session: session, raw: raw);
}

Future<void> _mount(WidgetTester tester, ProviderContainer container) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: const TodayPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String? _countOf(WidgetTester tester, String sectionId) =>
    tester.widget<Text>(find.byKey(ValueKey<String>('today-count-$sectionId'))).data;
