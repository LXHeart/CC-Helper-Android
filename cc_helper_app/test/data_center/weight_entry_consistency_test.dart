import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart'
    show InMemoryWeightRepository;
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/weight_tools.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_form_page.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/storage/storage_session.dart'
    show storageSessionProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';

void main() {
  late StorageSession session;
  late ToolContext ctx;
  Future<void> startSession() async {
    setDB(null);
    coreNow = () => DateTime(2026, 12, 8, 9);
    final store = FakeRawStore();
    final queue = SerialWriteQueue();
    session = StorageSession(
      StorageService(
        rawStore: store,
        todoStore: TodoStore(rawStore: store, queue: queue),
        queue: queue,
      ),
    );
    await session.load();
    ctx = ToolContext(
      services: buildPersistedToolServices(session: session),
      today: '2026-12-08',
      now: coreNow(),
    );
  }

  tearDown(() {
    coreNow = DateTime.now;
    setDB(null);
  });

  test('CC-0226 两仓储分别按本库创建时间和编号稳定排序，编辑保留时间', () async {
    await startSession();
    final repo = ctx.requireServices().weight;
    for (final id in ['z', 'b', 'c']) {
      coreNow = () => DateTime(2026, 12, 8, id == 'z' ? 9 : 10);
      await repo.add(WeightEntry(id: id, grams: 67500, dateKey: '2026-12-08'));
    }
    final entries = await repo.list();
    expect(entries.map((e) => e.id), ['c', 'b', 'z']);
    expect(entries.first.createdAt, coreNow().millisecondsSinceEpoch);
    expect(
      (await repo.update(entries.last.copyWith(note: '补充'))).createdAt,
      entries.last.createdAt,
    );
    final replacement = InMemoryWeightRepository(
      seed: [
        for (final e in entries)
          WeightEntry(
            id: e.id,
            grams: e.grams,
            dateKey: e.dateKey,
            createdAt: -e.createdAt,
          ),
      ],
    );
    expect((await replacement.list()).map((e) => e.id), ['z', 'c', 'b']);
    expect((await repo.latest())!.id, 'c');
    final added = await replacement.add(
      const WeightEntry(id: '', grams: 62500, dateKey: '2026-12-08'),
    );
    expect(added.createdAt, coreNow().millisecondsSinceEpoch);
    final edited = await replacement.update(
      added.copyWith(createdAt: 0, grams: 62600),
    );
    expect(edited.createdAt, added.createdAt);
  });

  for (final (unit, value, grams, change, after) in [
    ('kg', 67.539, 67500, 68.78, 68800),
    ('jin', 135.17, 67600, 134.42, 67200),
    ('lb', 148.11, 67200, 150.42, 68200),
    ('kg', 10.0, 10000, 500.0, 500000),
    ('lb', 148.0, 67132, 147.0, 66678),
  ]) {
    testWidgets('CC-0225 同会话表单与对话新增和修改 $value $unit', (tester) async {
      await startSession();
      final repo = ctx.requireServices().weight;
      await repo.saveProfile(WeightProfile(unit: unit));
      final rounded = value != value.roundToDouble();
      Future<void> form(double number, int expected, {String? id}) async {
        final key = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [storageSessionProvider.overrideWithValue(session)],
            child: MaterialApp(navigatorKey: key, home: const Scaffold()),
          ),
        );
        await tester.pumpAndSettle();
        key.currentState!.push<void>(
          MaterialPageRoute(
            builder: (_) =>
                ModuleFormPage(module: DataCenterModule.weight, id: id),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey<String>('module-form-input-value')),
          number.toStringAsFixed(3),
        );
        await tester.tap(find.byKey(const Key('dc-form-save')));
        await tester.pumpAndSettle();
        expect(find.byType(ModuleFormPage), findsNothing);
        expect(
          find.textContaining('四舍五入'),
          rounded ? findsOneWidget : findsNothing,
        );
        if (rounded) {
          expect(
            find.textContaining((expected / 1000).toStringAsFixed(1)),
            findsOneWidget,
          );
        }
        await tester.pumpWidget(const SizedBox.shrink());
      }

      await form(value, grams);
      final original = (await repo.list()).single;
      expect(original.grams, grams);
      expect(original.unit, unit);
      final added = await const WeightAddTool().execute({
        'value': value,
        'unit': unit,
      }, ctx);
      expect(added.status, ToolStatus.ok);
      final chatId = added.data!['id'] as String;
      expect((await repo.find(chatId))!.grams, original.grams);
      expect(
        added.card.disclosures.any((d) => d.text.contains('四舍五入')),
        rounded,
      );
      await form(change, after, id: original.id);
      final edited = await const WeightUpdateTool().execute({
        'id': chatId,
        'value': change,
      }, ctx);
      expect(edited.status, ToolStatus.ok);
      expect(
        edited.card.disclosures.any((d) => d.text.contains('四舍五入')),
        rounded,
      );
      expect((await repo.list()).map((e) => e.grams), [after, after]);
    });
  }

  testWidgets('CC-0225 两端都拒绝 9 与 501 公斤，仓储无新增', (tester) async {
    await startSession();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageSessionProvider.overrideWithValue(session)],
        child: const MaterialApp(
          home: ModuleFormPage(module: DataCenterModule.weight),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final value in [9, 501]) {
      await tester.enterText(
        find.byKey(const ValueKey<String>('module-form-input-value')),
        '$value',
      );
      await tester.tap(find.byKey(const Key('dc-form-save')));
      await tester.pumpAndSettle();
      expect(find.textContaining('体重要在 10.0 到 500.0 公斤之间'), findsWidgets);
      final added = await const WeightAddTool().execute({
        'value': value,
        'unit': 'kg',
      }, ctx);
      expect(added.status, ToolStatus.failed);
      expect(await ctx.requireServices().weight.list(), isEmpty);
    }
  });
}
