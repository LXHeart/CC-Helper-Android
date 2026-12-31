// ============================================================================
// test/data_center/module_state_actions_test.dart —— 批 10 S10-4 状态操作回归
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-28-batch10/FINDINGS-DIGEST.md S10-4
//       （S03-1 物品详情状态操作 + 列表「已处理」chip；
//         C02-1 详情「取消完成」改走 TodoDcWrites.uncomplete）
//
// 【覆盖】
//   · **S03-1 详情**：「先别提醒 / 恢复提醒」「标记已处理 / 恢复管理」
//     切换钮（写 ackAt / handledAt，走既有仓储 update）；
//   · **S03-1 handle 确认**：后果说明强确认、取消零变更；
//   · **S03-1 列表**：「已处理」chip（已处理默认不混主列表，PRD §5.6）+
//     行值状态（已处理 / 先别提醒）；
//   · **C02-1**：详情「取消完成」→ uncomplete：本条回未完成、下一期仍在；
//     成功文案「已取消完成。」（不再出现与行为相反的旧文案）。
// ============================================================================

import 'dart:convert';
import 'dart:io' show Directory;

import 'package:cc_helper_app/agent/commands/todo_commands.dart';
import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/habit_calendar.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/notify/todo_complete_action.dart'
    show TodoCompleteJournal;
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// 构造一个**内存后端**的存储会话（不碰真实文件）。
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

/// 等异步读取落定。
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

/// 主信封（字段照搬 C-1）。
Map<String, dynamic> _mainEnvelope({
  List<Map<String, dynamic>> items = const <Map<String, dynamic>>[],
}) => <String, dynamic>{
  'schemaVersion': 5,
  'threshold': 7,
  'notify': true,
  'dnd': false,
  'analytics': true,
  'continuousMode': true,
  'categories': <dynamic>[],
  'items': items,
  'weights': <dynamic>[],
  'ledgerEntries': <dynamic>[],
  'weightSettings': <String, dynamic>{'unit': 'kg'},
  'deviceId': 'd-test0001',
  'lastCategory': null,
  'lastShelfByCat': <String, dynamic>{},
};

/// 普通在售物品（生产组，到期日在未来）。
Map<String, dynamic> _item() => <String, dynamic>{
  'id': 'it_1',
  'name': '牛奶',
  'cat': 'dairy',
  'prod': '2026-11-01',
  'shelfVal': 30,
  'shelfUnit': 'd',
  'openDate': '',
  'openVal': '',
  'openUnit': 'm',
  'directExpiry': '',
  'note': '',
  'demo': false,
  'createdAt': 0,
};

/// 已处理物品（handledAt = 2026-11-20 本地日零点毫秒）。
Map<String, dynamic> _handledItem() => <String, dynamic>{
  ..._item(),
  'id': 'it_2',
  'name': '面包',
  'handledAt': DateTime(2026, 11, 20).millisecondsSinceEpoch,
};

void main() {
  setUp(() {
    // ⚠️ `core.getDB()` 是模块级状态 → 每个用例重置。
    setDB(null);
  });

  /// 详情动作随内容滚动（dc 镜头）→ 先滚到目标钮再交互。
  Future<void> revealAction(WidgetTester tester, String label) async {
    final scrollable = find
        .descendant(
          of: find.byType(ModuleDetailPage),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text(label),
      200,
      scrollable: scrollable,
    );
    await _settle(tester);
  }

  group('S03-1 · 物品详情状态操作（先别提醒 / 恢复提醒 / 标记已处理）', () {
    testWidgets('状态切换钮可用：ack 写 / 清 + handle 强确认（取消零变更、确认落库）+ '
        '列表已处理 chip 与行值状态', (tester) async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(_mainEnvelope(items: <Map<String, dynamic>>[_item()])),
      );
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(session)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: ModuleListPage(module: DataCenterModule.expiry),
          ),
        ),
      );
      await _settle(tester);
      await tester.tap(find.text('牛奶'));
      await _settle(tester);

      // ⚠️ S03-1：详情此前只有编辑 / 删除两动作 → 状态操作入口补齐。
      //   「编辑」已移顶栏（dc 镜头）；状态动作在滚动内容里。
      expect(
        find.descendant(
          of: find.byKey(const Key('dc-detail-action-bar')),
          matching: find.text('编辑'),
        ),
        findsOneWidget,
      );
      await revealAction(tester, '先别提醒');
      expect(find.text('先别提醒'), findsOneWidget);
      expect(find.text('标记已处理'), findsOneWidget);
      expect(find.text('恢复提醒'), findsNothing);
      expect(find.text('恢复管理'), findsNothing);

      // 先别提醒 → ackAt 落库 + 如实提示（沿对话口径：不是删除）。
      await tester.tap(find.text('先别提醒'));
      await _settle(tester);
      expect(find.text('已先别提醒；物品还在台账和统计里，只是先不提醒。'), findsOneWidget);
      expect(
        (await container.read(expiryRepositoryProvider).find('it_1'))!.ackAt,
        isNotNull,
      );
      // ⚠️ 动作区随内容滚动且滚动列表懒建：ack 落库后详情页重算回顶，
      //   「恢复提醒」钮在视野外还没被建出 → 先滚到它再断言（与下方
      //   revealAction 同一纪律）。
      await revealAction(tester, '恢复提醒');
      expect(find.text('恢复提醒'), findsOneWidget);

      // 列表行值补「先别提醒」状态（dc 行：值 + 底色胶囊都写「先别提醒」）。
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.text('先别提醒'), findsOneWidget, reason: '行尾只显示一次提醒状态');

      // 回详情 → 恢复提醒。
      await tester.tap(find.text('牛奶'));
      await _settle(tester);
      await revealAction(tester, '恢复提醒');
      await tester.tap(find.text('恢复提醒'));
      await _settle(tester);
      expect(find.text('已恢复提醒。'), findsOneWidget);
      expect(
        (await container.read(expiryRepositoryProvider).find('it_1'))!.ackAt,
        isNull,
      );

      // 标记已处理 → 强确认 + 后果说明（对话 expiry.handle 口径）。
      await revealAction(tester, '标记已处理');
      await tester.tap(find.text('标记已处理'));
      await _settle(tester);
      expect(find.text('要把「牛奶」标记为已处理吗？'), findsOneWidget);
      expect(find.text('标记后它会退出统计卡和提醒（物品本身仍留在台账里）。'), findsOneWidget);
      expect(find.text('可从物品页的「已处理」列表打开详情，点「恢复管理」。'), findsOneWidget);
      expect(find.text('此操作不可撤销。'), findsNothing);

      // 取消 → 零变更（AUX-AC-34）。
      await tester.tap(find.text('取消'));
      await _settle(tester);
      expect(
        (await container.read(expiryRepositoryProvider).find('it_1'))!
            .handledAt,
        isNull,
      );

      // CC-0253 已暂停的物品在标记处理、恢复管理后保留暂停标记。
      await revealAction(tester, '先别提醒');
      await tester.tap(find.text('先别提醒'));
      await _settle(tester);
      // 确认 → handledAt 落库 + 退出统计和提醒的后果已说明。
      await revealAction(tester, '标记已处理');
      await tester.tap(find.text('标记已处理'));
      await _settle(tester);
      await tester.tap(find.text('标记为已处理'));
      await _settle(tester);
      expect(find.text('已标记处理；它已退出统计卡和提醒，物品本身还留在台账里。'), findsOneWidget);
      expect(
        (await container.read(expiryRepositoryProvider).find('it_1'))!
            .handledAt,
        isNotNull,
      );

      // 列表：已处理默认不混主列表（PRD §5.6），经「已处理」chip 查看。
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.text('牛奶'), findsNothing, reason: '已处理不混在主列表');
      await tester.tap(find.text('已处理'));
      await _settle(tester);
      expect(find.text('牛奶'), findsOneWidget, reason: '「已处理」chip 可见');
      // chip + 行值 + 行胶囊都写「已处理」（dc-list-items 镜头同款）。
      expect(find.text('已处理'), findsNWidgets(2));
      await tester.tap(find.text('牛奶'));
      await _settle(tester);
      await revealAction(tester, '恢复管理');
      await tester.tap(find.text('恢复管理'));
      await _settle(tester);
      expect(find.textContaining('提醒仍暂停'), findsOneWidget);
      final restored = await container.read(expiryRepositoryProvider).find('it_1');
      expect(restored!.handledAt, isNull);
      expect(restored.ackAt, isNotNull);
      await revealAction(tester, '恢复提醒');
      expect(find.text('恢复提醒'), findsOneWidget);
    });

    testWidgets('已处理物品详情出「恢复管理」，恢复后回到统计与提醒', (tester) async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(
          _mainEnvelope(items: <Map<String, dynamic>>[_handledItem()]),
        ),
      );
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(session)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: ModuleDetailPage(module: DataCenterModule.expiry, id: 'it_2'),
          ),
        ),
      );
      await _settle(tester);

      await revealAction(tester, '恢复管理');
      expect(find.text('恢复管理'), findsOneWidget);
      await tester.tap(find.text('恢复管理'));
      await _settle(tester);
      expect(find.text('已恢复管理，已重新纳入统计和提醒。'), findsOneWidget);
      expect(
        (await container.read(expiryRepositoryProvider).find('it_2'))!
            .handledAt,
        isNull,
      );
    });
  });

  group('C 方向详情布局', () {
    testWidgets('字段卡 card 白底、动作随内容滚动（ghost/primary/删除整宽）在两主题和 320dp / 2×下成立', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(_mainEnvelope(items: <Map<String, dynamic>>[_item()])),
      );
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(session)],
      );
      addTearDown(container.dispose);

      for (final brightness in <Brightness>[
        Brightness.light,
        Brightness.dark,
      ]) {
        final tokens = AppTokens.of(brightness);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildTheme(AppTokens.light),
              darkTheme: buildTheme(AppTokens.dark),
              themeMode: brightness == Brightness.dark
                  ? ThemeMode.dark
                  : ThemeMode.light,
              builder: (BuildContext context, Widget? child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: const ModuleDetailPage(
                module: DataCenterModule.expiry,
                id: 'it_1',
              ),
            ),
          ),
        );
        await _settle(tester);
        final fieldsCardFinder = find.byKey(const Key('dc-detail-fields-card'));
        final fieldsCard = tester.widget<Container>(fieldsCardFinder);
        final fieldsDecoration = fieldsCard.decoration! as BoxDecoration;
        expect(fieldsDecoration.color, tokens.color('card'));
        expect(
          fieldsDecoration.border,
          Border.all(color: tokens.color('line')),
        );
        final fieldLabelFinder = find.descendant(
          of: fieldsCardFinder,
          matching: find.text('分类'),
        );
        final fieldValueFinder = find.descendant(
          of: fieldsCardFinder,
          matching: find.text('未分类'),
        );
        final fieldLabel = tester.widget<Text>(fieldLabelFinder);
        expect(fieldLabel.style!.fontSize, AppFontScale.micro.size);
        expect(fieldLabel.style!.color, tokens.color('sub'));
        final fieldValue = tester.widget<Text>(fieldValueFinder);
        expect(fieldValue.style!.fontSize, 13);
        final labelRect = tester.getRect(fieldLabelFinder);
        final valueRect = tester.getRect(fieldValueFinder);
        final cardRect = tester.getRect(fieldsCardFinder);
        expect(
          labelRect.left - cardRect.left,
          lessThanOrEqualTo(AppSpacing.sp4 + 2),
          reason: '堆叠态字段标签也必须贴卡片左内边距，不可居中',
        );
        expect(
          valueRect.top,
          greaterThanOrEqualTo(labelRect.bottom),
          reason: '320dp / 2×时标签与字段值纵向堆叠，保证自然换行',
        );

        // dc 镜头：动作区随内容滚动 → 先滚到底再断言按钮样式。
        final scrollable = find
            .descendant(
              of: find.byType(ModuleDetailPage),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('删除'),
          200,
          scrollable: scrollable,
        );
        await _settle(tester);
        final ghostButton = tester.widget<FilledButton>(
          find
              .ancestor(
                of: find.text('先别提醒'),
                matching: find.byType(FilledButton),
              )
              .first,
        );
        expect(
          ghostButton.style!.backgroundColor!.resolve(const <WidgetState>{}),
          tokens.color('card'),
        );
        expect(
          ghostButton.style!.side!.resolve(const <WidgetState>{})!.color,
          tokens.color('line'),
        );
        final deleteRect = tester.getRect(
          find
              .ancestor(
                of: find.text('删除'),
                matching: find.byType(FilledButton),
              )
              .first,
        );
        expect(deleteRect.width, lessThan(cardRect.width));
        expect(deleteRect.height, greaterThanOrEqualTo(44));
        expect(tester.takeException(), isNull);

        // 下一主题迭代重建 MaterialApp：滚回顶部，保证首屏字段可达。
        await tester.drag(scrollable, const Offset(0, 12000));
        await _settle(tester);
      }
    });

    testWidgets('标准手机宽度下详情状态胶囊不拉伸全宽，字段卡横排两列且左对齐', (tester) async {
      tester.view.physicalSize = const Size(392, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(_mainEnvelope(items: <Map<String, dynamic>>[_item()])),
      );
      final session = await _buildSession(store);
      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(session)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildTheme(AppTokens.dark),
            home: const ModuleDetailPage(
              module: DataCenterModule.expiry,
              id: 'it_1',
            ),
          ),
        ),
      );
      await _settle(tester);

      final fieldsCardFinder = find.byKey(const Key('dc-detail-fields-card'));
      final cardRect = tester.getRect(fieldsCardFinder);
      final labelRect = tester.getRect(
        find.descendant(of: fieldsCardFinder, matching: find.text('分类')),
      );
      final valueRect = tester.getRect(
        find.descendant(of: fieldsCardFinder, matching: find.text('未分类')),
      );
      expect(
        labelRect.left - cardRect.left,
        lessThanOrEqualTo(AppSpacing.sp4 + 2),
        reason: '字段标签紧贴卡片左内边距',
      );
      expect(
        valueRect.left,
        greaterThan(labelRect.right),
        reason: '392dp 标准手机下字段标签与值应左右横排',
      );

      expect(
        find.descendant(of: fieldsCardFinder, matching: find.text('状态')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: fieldsCardFinder, matching: find.text('到期方式')),
        findsOneWidget,
      );
      expect(tester.widget<Text>(find.text('未分类')).textAlign, TextAlign.end);
    });
  });

  group('习惯月历样式语义（dc-habit 蓝系）', () {
    testWidgets('历史打卡日 = blue-bg、今天未打卡蓝描边、普通日无底色、无日历溢出', (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      for (final brightness in <Brightness>[
        Brightness.light,
        Brightness.dark,
      ]) {
        final tokens = AppTokens.of(brightness);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(tokens),
            home: const Scaffold(
              body: HabitHistoryCalendar(
                habitId: 'h-1',
                createdAtLocalDay: '2026-11-01',
                checkins: <Map<String, dynamic>>[
                  <String, dynamic>{'habitId': 'h-1', 'dateKey': '2026-11-02'},
                ],
                todayKey: '2026-11-03',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('打卡历史'), findsOneWidget);
        final ordinary = tester.widget<Container>(
          find.byKey(const ValueKey<String>('habit-calendar-2026-11-01')),
        );
        final ordinaryDecoration = ordinary.decoration! as BoxDecoration;
        final ordinaryForeground = tester
            .widget<Text>(
              find
                  .descendant(
                    of: find.byKey(
                      const ValueKey<String>('habit-calendar-2026-11-01'),
                    ),
                    matching: find.byType(Text),
                  )
                  .first,
            )
            .style!
            .color;
        expect(
          tester
              .getSize(
                find.byKey(const ValueKey<String>('habit-calendar-2026-11-01')),
              )
              .height,
          36,
          reason: '只读日期格保持紧凑行高',
        );
        expect(ordinaryDecoration.border, isNull);
        expect(ordinaryDecoration.color, isNull);
        expect(ordinaryForeground, tokens.color('text-2'));
        expect(
          tester
              .getSize(
                find.byKey(const ValueKey<String>('habit-calendar-2026-11-02')),
              )
              .height,
          36,
          reason: '历史日期为只读展示',
        );
        final checked = tester.widget<Container>(
          find.byKey(const ValueKey<String>('habit-calendar-2026-11-02')),
        );
        final checkedDecoration = checked.decoration! as BoxDecoration;
        expect(checkedDecoration.color, tokens.color('blue-bg'));
        expect(checkedDecoration.border, isNull);
        expect(
          checkedDecoration.borderRadius,
          BorderRadius.all(tokens.radius('r-xs')),
          reason: '日历格使用真源 r-xs',
        );
        final today = tester.widget<Container>(
          find.byKey(const ValueKey<String>('habit-calendar-2026-11-03')),
        );
        expect(
          tester
              .getSize(
                find.byKey(const ValueKey<String>('habit-calendar-2026-11-03')),
              )
              .height,
          36,
          reason: '今天在日历内也只读，操作由详情动作区提供',
        );
        final todayDecoration = today.decoration! as BoxDecoration;
        expect(todayDecoration.color, isNull);
        expect(todayDecoration.border!.top.width, 1.8);
        expect(todayDecoration.border!.top.color, tokens.color('blue'));
        expect(tester.takeException(), isNull);

        // Each iteration replaces the MaterialApp root with another app theme.
        // Unmount the prior Navigator before the next MaterialApp reuses its
        // framework GlobalObjectKey.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
      semanticsHandle.dispose();
    });
  });

  group('C02-1 · 详情「取消完成」走 uncomplete（只回退本条）', () {
    testWidgets('取消完成 → 本条回未完成、下一期仍在；成功文案只陈述事实', (tester) async {
      // ⚠️ **钉住时钟**：`uncomplete` 的 15 秒硬窗口（AD-034）拿 `coreNow()` 与落库
      //   `doneAt` 相比（todo_commands.dart:303/319）。若用真实时钟，完成与
      //   点击之间的真实耗时（首次布局 / 字体加载在慢机上可达数秒）会让窗口
      //   随机超时 → 与断言无关的假红。这里把完成时刻与撤销时刻都钉死，
      //   窗口判定只由用例自己决定。
      var now = DateTime(2026, 11, 28, 9);
      final prevNow = coreNow;
      coreNow = () => now;
      addTearDown(() => coreNow = prevNow);

      final store = FakeRawStore();
      final session = await _buildSession(store);
      final commands = TodoCommands(session.service.todoStore);
      await commands.add(title: '倒垃圾', dueISO: '2026-11-28', repeat: 'daily');
      final seeded = await commands.store.loadState();
      final originId = seeded.tasks.first['id']! as String;
      await commands.complete(originId);
      final afterDone = await commands.store.loadState();
      expect(afterDone.tasks, hasLength(2), reason: '完成生成下一期');

      final container = ProviderContainer(
        overrides: [storageSessionProvider.overrideWithValue(session)],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: ModuleDetailPage(
              module: DataCenterModule.todo,
              id: originId,
              // ⚠️ 注入 journal（同 todo_detail_pending_test.dart 的既有做法）：
              //   不注入会走 defaultTodoCompleteJournal → path_provider 插件在
              //   组件测试环境不可用 → initState 的「通知完成」探测进异常路径。
              //   本用例只验取消完成，不需要真实 journal 链路。
              journalFactory: () async => TodoCompleteJournal(
                '${Directory.systemTemp.path}/no_such_journal.json',
              ),
            ),
          ),
        ),
      );
      await _settle(tester);

      // 窗口内 1 秒撤销（钉住的时钟，与真实耗时无关）。
      now = now.add(const Duration(seconds: 1));

      // dc 镜头：动作随内容滚动 → 先滚到「取消完成」再点（窗口判定不受影响）。
      final scrollable = find
          .descendant(
            of: find.byType(ModuleDetailPage),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('取消完成'),
        200,
        scrollable: scrollable,
      );
      await _settle(tester);
      expect(find.text('取消完成'), findsOneWidget);
      await tester.tap(find.text('取消完成'));
      await _settle(tester);

      // ⚠️ C02-1：成功文案只陈述事实（旧文案「不回收已生成下一期，不增加
      //   提醒额度」描述的是整体回滚语义，与本通道相反 → 不再出现）。
      expect(find.text('已取消完成。'), findsOneWidget);
      expect(find.textContaining('不回收已生成下一期'), findsNothing);

      // 本条回未完成；下一期（source = repeat）仍在且未被回退。
      final after = await commands.store.loadState();
      expect(after.tasks, hasLength(2), reason: '下一期不被回收');
      final origin = after.tasks.firstWhere((task) => task['id'] == originId);
      expect(origin['done'], isNot(true), reason: '本条回未完成');
      final next = after.tasks
          .where((task) => task['id'] != originId && task['source'] == 'repeat')
          .toList();
      expect(next, hasLength(1), reason: '生成的下一期仍在台账');
      expect(next.single['done'], isNot(true));
    });
  });
}
