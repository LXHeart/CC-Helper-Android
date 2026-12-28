import 'dart:io';

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart'
    show PersistedLedgerRepository, StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/data_center_widgets.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/records/record_image_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';

class _RecordingImageStore extends RecordImageStore {
  _RecordingImageStore() : super(directory: () async => Directory.systemTemp);

  final List<String> deleted = <String>[];

  @override
  Future<bool> removeIfPresent(String name) async {
    deleted.add(name);
    return true;
  }
}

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

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

void _useTallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  setUp(() => setDB(null));
  tearDown(() => setDB(null));

  testWidgets(
    'left swipe confirms the record name; system back cancels with no write',
    (tester) async {
      _useTallView(tester);
      final session = await _buildSession(FakeRawStore());
      final repository = PersistedLedgerRepository(session: session);
      final target = await repository.add(
        const LedgerRecord(
          id: '',
          amountCents: 3500,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: '2026-12-21',
          note: '午餐',
          images: <String>['ri_a.jpg', 'ri_b.png'],
        ),
      );
      final other = await repository.add(
        const LedgerRecord(
          id: '',
          amountCents: 1800,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: '2026-12-20',
          note: '晚餐',
          images: <String>['ri_b.png'],
        ),
      );
      final imageStore = _RecordingImageStore();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(session),
            recordImageStoreProvider.overrideWithValue(imageStore),
          ],
          child: const MaterialApp(
            home: ModuleListPage(module: DataCenterModule.ledger),
          ),
        ),
      );
      await _settle(tester);

      final swipeRow = find.byKey(Key('dc-swipe-row-${target.id}'));
      final content = find.byKey(Key('dc-row-container-${target.id}'));
      final start = tester.getTopLeft(content).dx;
      final size = tester.getSize(content);
      await tester.drag(swipeRow, const Offset(-120, 0));
      await tester.pumpAndSettle();
      final edit = find.byKey(Key('dc-swipe-edit-${target.id}'));
      expect(tester.getTopLeft(content).dx, lessThan(start));
      expect(tester.getSize(content), size);
      expect(
        tester.getTopRight(content).dx,
        lessThan(tester.getTopLeft(edit).dx),
      );
      await tester.tapAt(tester.getCenter(content));
      await tester.pumpAndSettle();
      expect(edit, findsNothing);
      expect(swipeRow, findsOneWidget);
      await tester.drag(swipeRow, const Offset(-120, 0));
      await tester.pumpAndSettle();
      expect(find.byKey(Key('dc-swipe-delete-${target.id}')), findsOneWidget);
      await tester.tap(find.byKey(Key('dc-swipe-delete-${target.id}')));
      await tester.pumpAndSettle();

      expect(find.text('删除「支出 · ¥35.00」？'), findsOneWidget);
      expect(find.text('将删除记账「支出 · ¥35.00」，相关统计将随之更新。'), findsOneWidget);
      expect(find.text('只删这一笔，其他记账不受影响。'), findsOneWidget);
      expect(find.text('删除后可在底部提示消失前撤销。'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect((await repository.list()).length, 2);
      expect(other.id, isNot(target.id));
      expect(imageStore.deleted, isEmpty);
      await tester.drag(
        find.byKey(Key('dc-swipe-row-${target.id}')),
        const Offset(-145, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('dc-swipe-edit-${target.id}')));
      await tester.pumpAndSettle();
      expect(find.text('编辑记账'), findsOneWidget);
      expect(find.text('午餐'), findsWidgets);
      expect((await repository.list()).length, 2);
    },
  );

  testWidgets(
    'confirming a swipe deletes only the target and undo restores the original images',
    (tester) async {
      _useTallView(tester);
      final session = await _buildSession(FakeRawStore());
      final repository = PersistedLedgerRepository(session: session);
      final target = await repository.add(
        const LedgerRecord(
          id: '',
          amountCents: 3500,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: '2026-12-21',
          note: '午餐',
          images: <String>['ri_a.jpg', 'ri_b.png'],
        ),
      );
      final other = await repository.add(
        const LedgerRecord(
          id: '',
          amountCents: 1800,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: '2026-12-20',
          note: '晚餐',
          images: <String>['ri_b.png'],
        ),
      );
      final imageStore = _RecordingImageStore();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(session),
            recordImageStoreProvider.overrideWithValue(imageStore),
          ],
          child: const MaterialApp(
            home: ModuleListPage(module: DataCenterModule.ledger),
          ),
        ),
      );
      await _settle(tester);

      await tester.drag(
        find.byKey(ValueKey<String>('dc-swipe-row-${target.id}')),
        const Offset(-120, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('dc-swipe-delete-${target.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除这笔记账'));
      await _settle(tester);

      final remaining = await repository.list();
      expect(remaining.map((record) => record.id), <String>[other.id]);
      expect(find.text('晚餐'), findsOneWidget);
      expect(find.text('午餐'), findsNothing);
      expect(imageStore.deleted, isEmpty);
      await tester.tap(find.text('撤销'));
      await tester.pumpAndSettle();
      expect((await repository.find(target.id))?.images, target.images);
      expect(find.text('午餐'), findsOneWidget);
      expect(imageStore.deleted, isEmpty);
    },
  );

  testWidgets('opening another swipe row closes the previously revealed row', (
    tester,
  ) async {
    _useTallView(tester);
    final session = await _buildSession(FakeRawStore());
    final repository = PersistedLedgerRepository(session: session);
    final ids = <String>[];
    for (final note in <String>['午餐', '晚餐']) {
      final added = await repository.add(
        LedgerRecord(
          id: '',
          amountCents: 3500,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: '2026-12-21',
          note: note,
        ),
      );
      ids.add(added.id);
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageSessionProvider.overrideWithValue(session)],
        child: const MaterialApp(
          home: ModuleListPage(module: DataCenterModule.ledger),
        ),
      ),
    );
    await _settle(tester);

    await tester.drag(
      find.byKey(ValueKey<String>('dc-swipe-row-${ids[0]}')),
      const Offset(-120, 0),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DataCenterSwipeDeleteRow>(
            find.byKey(ValueKey<String>('dc-swipe-row-${ids[0]}')),
          )
          .open,
      isTrue,
    );

    await tester.drag(
      find.byKey(ValueKey<String>('dc-swipe-row-${ids[1]}')),
      const Offset(-120, 0),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DataCenterSwipeDeleteRow>(
            find.byKey(ValueKey<String>('dc-swipe-row-${ids[0]}')),
          )
          .open,
      isFalse,
    );
    expect(
      tester
          .widget<DataCenterSwipeDeleteRow>(
            find.byKey(ValueKey<String>('dc-swipe-row-${ids[1]}')),
          )
          .open,
      isTrue,
    );
  });
}
