import 'dart:async';

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/data_center_widgets.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';

Future<StorageSession> _session() async {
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

void main() {
  setUp(() => setDB(null));
  tearDown(() => setDB(null));

  testWidgets('loading：延迟骨架 → 失败重试 → 成功零条后才显示空态', (tester) async {
    final session = await _session();
    final firstRead = Completer<DataCenterRead<WeightListData>>();
    var reads = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          weightListProvider.overrideWith((Ref ref) {
            reads += 1;
            if (reads == 1) return firstRead.future;
            return Future<DataCenterRead<WeightListData>>.value(
              const DataCenterRead<WeightListData>.data(
                WeightListData(entries: <WeightEntry>[], unit: 'kg'),
              ),
            );
          }),
        ],
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const ModuleListPage(module: DataCenterModule.weight),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(DataCenterSkeleton), findsOneWidget);
    expect(find.byKey(const Key('dc-empty')), findsNothing);

    firstRead.completeError(StateError('read failed'));
    await tester.pump();
    await tester.pump();
    expect(find.text('体重记录读取失败'), findsOneWidget);
    expect(find.byKey(const Key('dc-empty')), findsNothing);

    await tester.tap(find.byKey(const Key('dc-retry')));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(reads, 2);
    expect(find.byKey(const Key('dc-empty')), findsOneWidget);
    expect(find.text('还没有体重记录'), findsOneWidget);
  });
}
