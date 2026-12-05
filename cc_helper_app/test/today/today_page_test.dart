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
}
