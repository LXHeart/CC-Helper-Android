import 'package:cc_helper_app/agent/date_utils.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/data_center/data_center_controller.dart'
    hide todayIso;
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/today/today_page.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/widgets/line_icons.dart';
import 'package:cc_helper_app/widgets/round_icon_button.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';

void main() {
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
        overrides: [storageSessionProvider.overrideWithValue(session)],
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
        overrides: [storageSessionProvider.overrideWithValue(session)],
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
        overrides: [storageSessionProvider.overrideWithValue(session)],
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
        overrides: [storageSessionProvider.overrideWithValue(session)],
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

      // 行图标：24px todo 线性图标色跟主文字，chevron 18px faint 色。
      final todoIcon = tester.widget<LineIcon>(
        find
            .descendant(
              of: row1,
              matching: find.byWidgetPredicate(
                (w) => w is LineIcon && w.name == 'todo',
              ),
            )
            .first,
      );
      expect(todoIcon.color, tokens.color('text'));
      final chevIcon = tester.widget<LineIcon>(
        find
            .descendant(
              of: row1,
              matching: find.byWidgetPredicate(
                (w) => w is LineIcon && w.name == 'chev',
              ),
            )
            .first,
      );
      expect(chevIcon.size, 18);
      expect(chevIcon.color, tokens.color('faint'));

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

      // 提示行：日期 sub 色，说明行压 text-2 强调色。
      expect(
        tester.widget<Text>(find.text(todayIso())).style?.color,
        tokens.color('sub'),
      );
      expect(
        tester
            .widget<Text>(find.text('从原记录整理，点开即可处理。完成、改期或打卡后，这里会同步更新。'))
            .style
            ?.color,
        tokens.color('text-2'),
      );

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

      // ghost 胶囊：bg block、高 48、与卡同宽（block）、999 圆角、16/600 主文字色。
      final ghostLabel = find.text('查看全部记录与未安排待办');
      final ghostButtonFinder = find.ancestor(
        of: ghostLabel,
        matching: find.byType(TextButton),
      );
      final ghostButton = tester.widget<TextButton>(ghostButtonFinder.first);
      expect(
        ghostButton.style?.backgroundColor?.resolve(<WidgetState>{}),
        tokens.color('block'),
      );
      final ghostShape = ghostButton.style?.shape?.resolve(<WidgetState>{});
      expect(ghostShape, isA<RoundedRectangleBorder>());
      expect(
        (ghostShape! as RoundedRectangleBorder).borderRadius,
        BorderRadius.all(tokens.radius('r-pill')),
      );
      final ghostSize = tester.getSize(ghostButtonFinder.first);
      expect(ghostSize.height, 48);
      // 整宽（block）：钮内容宽 = 分组卡宽 − 两侧 16（同一版心）。
      expect(
        ghostSize.width,
        tester.getSize(find.byWidget(card1)).width - AppSpacing.sp4 * 2,
      );
      final ghostTextStyle = DefaultTextStyle.of(tester.element(ghostLabel))
          .style;
      expect(ghostTextStyle.fontSize, 16);
      expect(ghostTextStyle.fontWeight, FontWeight.w600);
      expect(ghostTextStyle.color, tokens.color('text'));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
