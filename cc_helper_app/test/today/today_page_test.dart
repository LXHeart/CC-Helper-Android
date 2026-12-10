import 'package:cc_helper_app/agent/date_utils.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/data_center/data_center_controller.dart'
    hide todayIso;
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/today/schedule_preferences.dart';
import 'package:cc_helper_app/today/today_items.dart';
import 'package:cc_helper_app/today/today_page.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/widgets/round_icon_button.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  testWidgets(
    'retry reloads a recovered main store before rebuilding projections',
    (tester) async {
      final raw = FakeRawStore()..failReadKeys.add(StorageKeys.main);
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
          // P0-1 之后密钥槽口默认是平台通道，单测用内存替身（与 schedule_page_test
          // 同口径）；否则 FileKeyStore.load() 的读槽永不回，TodayPage 的
          // missedRemindersProvider 连带 settingsProvider 挂起。
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);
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
      expect(find.text('物品读取失败'), findsOneWidget);
      raw.failReadKeys.remove(StorageKeys.main);
      await tester.tap(find.text('重试').first);
      await tester.pumpAndSettle();
      expect(find.text('物品读取失败'), findsNothing);
      expect(find.text('没有临期或过期的物品'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'source detail opens exact ID and completed source disappears on refresh',
    (tester) async {
      final raw = FakeRawStore();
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
          // P0-1 之后密钥槽口默认是平台通道，单测用内存替身（与 schedule_page_test
          // 同口径）；否则 FileKeyStore.load() 的读槽永不回，TodayPage 的
          // missedRemindersProvider 连带 settingsProvider 挂起。
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);
      final repo = container.read(todoRepositoryProvider);
      final first = await repo.add(
        TodoRecord(id: '', title: '取件', note: '甲快递', dueDate: todayIso()),
      );
      final second = await repo.add(
        TodoRecord(id: '', title: '取件', note: '乙快递', dueDate: todayIso()),
      );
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
      expect(
        find.byKey(ValueKey<String>('today-todo-${first.id}')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(ValueKey<String>('today-todo-${second.id}')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<ModuleDetailPage>(find.byType(ModuleDetailPage)).id,
        second.id,
      );
      expect(find.text('乙快递'), findsOneWidget);
      await repo.complete(second.id);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey<String>('today-todo-${first.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey<String>('today-todo-${second.id}')),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'one corrupt source reports failure while other sources stay visible',
    (tester) async {
      final raw = FakeRawStore();
      final queue = SerialWriteQueue();
      final session = StorageSession(
        StorageService(
          rawStore: raw,
          queue: queue,
          todoStore: TodoStore(rawStore: raw, queue: queue),
        ),
      );
      await session.load();
      raw.seed(StorageKeys.todo, '{broken');
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          // P0-1 之后密钥槽口默认是平台通道，单测用内存替身（与 schedule_page_test
          // 同口径）；否则 FileKeyStore.load() 的读槽永不回，TodayPage 的
          // missedRemindersProvider 连带 settingsProvider 挂起。
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildTheme(AppTokens.dark),
            home: const TodayPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('待办读取失败'), findsOneWidget);
      expect(find.text('今天没有到期或逾期的待办'), findsNothing);
      expect(find.text('没有临期或过期的物品'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'rows form prototype group cards with linear icons and a ghost button',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final raw = FakeRawStore();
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
          // P0-1 之后密钥槽口默认是平台通道，单测用内存替身（与 schedule_page_test
          // 同口径）；否则 FileKeyStore.load() 的读槽永不回，TodayPage 的
          // missedRemindersProvider 连带 settingsProvider 挂起。
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);
      final repo = container.read(todoRepositoryProvider);
      final yesterday = formatIsoDate(
        parseIsoDate(todayIso())!.subtract(const Duration(days: 1)),
      );
      final first = await repo.add(
        TodoRecord(id: '', title: '甲待办', note: '甲快递', dueDate: todayIso()),
      );
      final second = await repo.add(
        TodoRecord(id: '', title: '乙待办', note: '乙快递', dueDate: yesterday),
      );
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
      const tokens = AppTokens.light;
      final row1 = find.byKey(ValueKey<String>('today-todo-${first.id}'));
      final row2 = find.byKey(ValueKey<String>('today-todo-${second.id}'));
      expect(row1, findsOneWidget);
      expect(row2, findsOneWidget);

      // 分组卡：两行共用同一张 card 色、r-xl 圆角的无描边 Material。
      final card1 = tester
          .element(row1)
          .findAncestorWidgetOfExactType<Material>()!;
      final card2 = tester
          .element(row2)
          .findAncestorWidgetOfExactType<Material>()!;
      expect(identical(card1, card2), isTrue);
      expect(card1.color, tokens.color('card'));
      expect(card1.borderRadius, BorderRadius.all(tokens.radius('r-xl')));

      // 分隔线：段内一条 line 色 1px 线，左缩进 54（16+24+14）、右 16。
      final divider = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.color == tokens.color('line') &&
            (w.constraints?.maxHeight ?? 0) == 1,
      );
      expect(divider, findsOneWidget);
      final dividerPad = tester
          .element(divider)
          .findAncestorWidgetOfExactType<Padding>()!;
      expect(
        dividerPad.padding,
        const EdgeInsets.only(
          left: AppSpacing.sp4 + 24 + 14,
          right: AppSpacing.sp4,
        ),
      );
      expect(tester.getSize(divider).height, 1);

      // 未完成待办用空框，直接完成有明确动作名。
      expect(find.byKey(Key('schedule-unchecked-${first.id}')), findsOneWidget);
      expect(find.byKey(Key('schedule-complete-${first.id}')), findsOneWidget);

      // 行排版：标题 17/500 主文字色，副行只留 reason（13px sub 色）。
      final titleStyle = tester.widget<Text>(find.text('甲待办')).style!;
      expect(titleStyle.fontSize, AppFontScale.rowTitle.size);
      expect(titleStyle.fontWeight, FontWeight.w500);
      expect(titleStyle.color, tokens.color('text'));
      final subStyle = tester
          .widget<Text>(find.text('待办 · 已逾期 · $yesterday'))
          .style!;
      expect(subStyle.fontSize, AppFontScale.micro.size);
      expect(subStyle.color, tokens.color('sub'));
      expect(find.text('查看并处理'), findsNothing);

      // 区块标题 .sec-title：14/600 sub 色，padding 18px 16px 8px。
      final secTitle = tester.widget<Text>(find.text('到期与逾期待办')).style!;
      expect(secTitle.fontSize, AppFontScale.bodySmall.size);
      expect(secTitle.fontWeight, FontWeight.w600);
      expect(secTitle.color, tokens.color('sub'));
      final secPad = tester
          .element(find.text('到期与逾期待办'))
          .findAncestorWidgetOfExactType<Padding>()!;
      expect(
        secPad.padding,
        const EdgeInsets.fromLTRB(
          AppSpacing.sp4,
          18,
          AppSpacing.sp4,
          AppSpacing.sp2,
        ),
      );

      // 日期保留，统计和解释文案按用户要求移除。
      expect(
        tester.widget<Text>(find.text(todayIso())).style?.color,
        tokens.color('sub'),
      );
      expect(find.byKey(const Key('schedule-count')), findsNothing);
      expect(find.text('从原记录整理，点开即可处理。完成、改期或打卡后，这里会同步更新。'), findsNothing);
      expect(find.byKey(const Key('schedule-grouping-setting')), findsNothing);

      // 顶栏：刷新是 20px 线性图标的圆钮；本页作根路由时无返回钮。
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is RoundIconButton && w.icon == 'refresh' && w.iconSize == 20,
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate((w) => w is RoundIconButton && w.icon == 'back'),
        findsNothing,
      );

      expect(find.text('查看全部记录与未安排待办'), findsNothing);
      expect(
        tester.widget<ListView>(find.byKey(const Key('schedule-list'))).padding,
        const EdgeInsets.only(top: 4, bottom: 24),
        reason: '移除底部入口后仍为列表保留尾部留白',
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'removed schedule summary copy stays absent across every range and grouping',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final raw = FakeRawStore();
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
          // P0-1 之后密钥槽口默认是平台通道，单测用内存替身（与 schedule_page_test
          // 同口径）；否则 FileKeyStore.load() 的读槽永不回，TodayPage 的
          // missedRemindersProvider 连带 settingsProvider 挂起。
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);
      await container
          .read(todoRepositoryProvider)
          .add(TodoRecord(id: '', title: '取件', dueDate: todayIso()));
      const removed = <String>['项待处理', '从原记录整理', '待办包含逾期', '习惯只看今天'];
      var page = 0;
      for (final grouping in ScheduleGrouping.values) {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildTheme(AppTokens.light),
              home: TodayPage(
                key: ValueKey<String>('today-page-$page'),
                groupingOverride: grouping,
              ),
            ),
          ),
        );
        page++;
        await tester.pumpAndSettle();
        for (final range in ScheduleRange.values) {
          await tester.tap(
            find.byKey(ValueKey<String>('schedule-range-${range.name}')),
          );
          await tester.pumpAndSettle();
          for (final phrase in removed) {
            expect(
              find.textContaining(phrase),
              findsNothing,
              reason: '${grouping.name}/${range.name} 页头不出现「$phrase」',
            );
          }
          expect(
            find.text('查看全部记录与未安排待办'),
            findsNothing,
            reason: '${grouping.name}/${range.name} 不再显示底部入口',
          );
          // 保留的区块标题 / 日期小标题照常显示（只对「今天」范围成立）。
          if (range == ScheduleRange.today) {
            if (grouping == ScheduleGrouping.module) {
              expect(find.text('到期与逾期待办'), findsOneWidget);
              expect(find.text('今天的习惯'), findsOneWidget);
            } else {
              expect(
                find.textContaining(' · 1 项'),
                findsOneWidget,
                reason: '按日期分组的「<日期> · N 项」小标题保留',
              );
            }
          }
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
