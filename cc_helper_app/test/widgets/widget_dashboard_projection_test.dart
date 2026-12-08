import 'dart:ui' show Brightness;

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/core_logic/todo/todo.dart' show todoUndoMs;
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/widgets/widget_dashboard_projection.dart';
import 'package:cc_helper_app/widgets/widget_projection_compute.dart';
import 'package:cc_helper_app/widgets/widget_projection_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';

final now = DateTime(2026, 12, 7, 12);
const day = '2026-12-07';

WidgetSourceSnapshot snapshot({
  List<TodoRecord> todos = const [],
  List<TodoRecord> done = const [],
  List<ExpiryRecord> items = const [],
  List<Habit> habits = const [],
  List<CheckIn> checkins = const [],
  List<LedgerRecord> ledger = const [],
  String todoState = 'ok',
  String habitState = 'ok',
  bool itemsFailed = false,
  bool ledgerFailed = false,
  int threshold = 7,
}) => WidgetSourceSnapshot(
  todoState: todoState,
  todoOpen: todos,
  todoOverdue: const [],
  todoToday: const [],
  todoDone: done,
  items: items,
  itemsReadFailed: itemsFailed,
  expiryThreshold: threshold,
  notesState: 'empty',
  notes: const [],
  habitsState: habitState,
  habits: habits,
  checkins: checkins,
  ledgerMonth: ledger,
  hasAnyLedgerEntry: ledger.isNotEmpty,
  ledgerReadFailed: ledgerFailed,
  weights: const [],
  weightUnit: 'kg',
  monthKey: '2026-12',
);

Map<String, Object?> dashboard(
  WidgetSourceSnapshot source, {
  String? feedback,
}) => computeWidgetDashboard(
  source: source,
  dateKey: day,
  nowMs: now.millisecondsSinceEpoch,
  expiredUndoFeedbackId: feedback,
);

Map<String, Object?> scope(Map<String, Object?> value, String range) =>
    (value['schedule'] as Map)[range] as Map<String, Object?>;
List<Map<String, Object?>> rows(Map<String, Object?> value, String key) =>
    (value[key] as List).cast<Map<String, Object?>>();
Set<String> identities(List<Map<String, Object?>> value) => {
  for (final row in value) '${row['module']}:${row['id']}',
};
TodoRecord todo(String id, String? date, {int? completedAt}) =>
    TodoRecord(id: id, title: '任务$id', dueDate: date, completedAt: completedAt);
ExpiryRecord item(String id, String date) => ExpiryRecord(
  id: id,
  name: '物品$id',
  categoryId: '',
  categoryName: '',
  directExpiryDate: date,
);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() {
    setDB(null);
    binding.platformDispatcher.clearPlatformBrightnessTestValue();
  });

  test(
    'full-source filtering finds future and undated records after first five',
    () {
      final value = dashboard(
        snapshot(
          todos: [
            for (var i = 0; i < 9; i++) todo('old$i', '2026-12-01'),
            todo('tomorrow', '2026-12-08'),
            todo('last', '2026-12-14'),
            todo('outside', '2026-12-15'),
            todo('no-date', null),
          ],
          items: [item('milk', '2026-12-08')],
          habits: const [
            Habit(id: 'h', name: '喝水', createdAtLocalDay: '2026-12-01'),
          ],
        ),
      );
      final future = scope(value, 'next7Days');
      expect(future['total'], 3);
      expect(identities(rows(future, 'dateRows')), {
        'todo:tomorrow',
        'todo:last',
        'items:milk',
      });
      expect(
        identities(rows(future, 'moduleRows')),
        identities(rows(future, 'dateRows')),
      );
      final undated = scope(value, 'undated');
      expect(undated['total'], 1);
      expect(identities(rows(undated, 'dateRows')), {'todo:no-date'});
      expect(scope(value, 'today')['total'], 11);
    },
  );

  test(
    'both orderings retain identical identities and full totals at capacity',
    () {
      final value = scope(
        dashboard(
          snapshot(
            todos: [
              for (var i = 0; i < 65; i++)
                todo('t${i.toString().padLeft(2, '0')}', '2026-12-08'),
            ],
            items: [item('same-date', '2026-12-08')],
          ),
        ),
        'next7Days',
      );
      expect(value['total'], 66);
      expect(rows(value, 'dateRows'), hasLength(kWidgetDashboardMaxRows));
      expect(
        identities(rows(value, 'dateRows')),
        identities(rows(value, 'moduleRows')),
      );
      expect(rows(value, 'dateRows').first['group'], '2026-12-08');
      expect(rows(value, 'moduleRows').first['group'], '待办');
    },
  );

  test('today expiry uses saved threshold, future uses actual date, no future habits', () {
    final value = dashboard(
      snapshot(
        items: [item('near', '2026-12-09'), item('far', '2026-12-10')],
        threshold: 2,
        habits: const [
          Habit(id: 'pending', name: '同名', createdAtLocalDay: '2026-12-01'),
          Habit(id: 'done', name: '同名', createdAtLocalDay: '2026-12-01'),
          Habit(id: 'future', name: '未开始', createdAtLocalDay: '2026-12-08'),
        ],
        checkins: const [CheckIn(habitId: 'done', dateKey: day, updatedAt: 1)],
      ),
    );
    expect(identities(rows(scope(value, 'today'), 'dateRows')), {
      'items:near',
      'habits:pending',
    });
    expect(identities(rows(scope(value, 'next7Days'), 'dateRows')), {
      'items:near',
      'items:far',
    });
    final allHabits = rows(value['habits'] as Map<String, Object?>, 'rows');
    expect(allHabits, hasLength(3));
    expect(
      allHabits.singleWhere((row) => row['id'] == 'done')['doneToday'],
      isTrue,
    );
  });

  test('per-domain failures stay partial even with zero known rows; all failures are errors', () {
    final value = dashboard(snapshot(todoState: 'ioError', itemsFailed: true));
    expect(scope(value, 'today')['status'], 'partial');
    expect(scope(value, 'today')['errors'], ['todo', 'items']);
    expect(scope(value, 'next7Days')['status'], 'readError');
    expect(scope(value, 'undated')['status'], 'readError');
    final allFailed = dashboard(
      snapshot(
        todoState: 'ioError',
        itemsFailed: true,
        habitState: 'corrupted',
        ledgerFailed: true,
      ),
    );
    expect(scope(allFailed, 'today')['status'], 'readError');
    expect((allFailed['habits'] as Map)['status'], 'readError');
    expect((allFailed['ledger'] as Map)['status'], 'readError');
  });

  test('undo rows are range-specific and never included in pending totals', () {
    final at = now.millisecondsSinceEpoch;
    final source = snapshot(
      todos: [todo('pending', day)],
      done: [
        todo('recent', day, completedAt: at - 1000),
        todo('later', '2026-12-08', completedAt: at - 2000),
        todo('undated', null, completedAt: at - 1000),
        todo('expired', day, completedAt: at - todoUndoMs),
      ],
    );
    final today = scope(dashboard(source), 'today');
    expect(today['total'], 1);
    expect(identities(rows(today, 'dateRows')), {
      'todo:pending',
      'todo:recent',
    });
    final undo = rows(today, 'dateRows').first;
    expect(undo['action'], 'todo.uncomplete');
    expect(undo['undoExpiresAt'], at - 1000 + todoUndoMs);
    expect(scope(dashboard(source), 'next7Days')['total'], 0);
    expect(scope(dashboard(source), 'next7Days')['status'], 'ok');
    final feedback = rows(
      scope(dashboard(source, feedback: 'expired'), 'today'),
      'dateRows',
    ).first;
    expect(feedback['id'], 'expired');
    expect(feedback['undoExpiresAt'], at);
    expect(feedback['subtitle'], '已完成 · 撤销时间已过');
  });

  test('single habit reads all stable IDs, with same names kept distinct', () {
    final value = dashboard(
      snapshot(
        habits: [
          for (var i = 0; i < 70; i++)
            Habit(id: 'h$i', name: '同名', createdAtLocalDay: day),
        ],
      ),
    );
    final all = rows(value['habits'] as Map<String, Object?>, 'rows');
    expect(all, hasLength(70));
    expect(all.last['id'], 'h69');
    expect(all.where((row) => row['id'] == 'deleted'), isEmpty);
  });

  test(
    'today and month expense are exact integer sums and do not include income',
    () {
      LedgerRecord entry(
        String id,
        int fen,
        String date,
        LedgerDirection direction,
      ) => LedgerRecord(
        id: id,
        amountCents: fen,
        dateKey: date,
        direction: direction,
        categoryId: '',
        categoryName: '',
      );
      final value =
          dashboard(
                snapshot(
                  ledger: [
                    entry('today-a', 1, day, LedgerDirection.out),
                    entry('today-b', 2, day, LedgerDirection.out),
                    entry('earlier', 100, '2026-12-01', LedgerDirection.out),
                    entry('income', 5000, day, LedgerDirection.income),
                    entry(
                      'other-month',
                      9999,
                      '2026-11-30',
                      LedgerDirection.out,
                    ),
                  ],
                ),
              )['ledger']
              as Map;
      expect(value['status'], 'ok');
      expect(value['todayExpenseFen'], 3);
      expect(value['monthExpenseFen'], 103);
      expect(value['dateKey'], day);
      expect(value['monthKey'], '2026-12');
      expect((dashboard(snapshot())['ledger'] as Map)['status'], 'empty');
    },
  );

  test('headless default reader loads persisted theme and grouping like foreground', () async {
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
    var systemBrightness = Brightness.light;
    final reader = WidgetProjectionReader(
      session: session,
      brightnessOf: () => systemBrightness,
    );
    final prefs = await SharedPreferences.getInstance();
    for (final mode in AppThemeMode.values) {
      await prefs.setString(SettingsPrefKeys.themeMode, mode.name);
      await prefs.setString(SettingsPrefKeys.scheduleGrouping, 'date');
      for (final brightness in Brightness.values) {
        systemBrightness = brightness;
        final background = await reader.readObject(now: now);
        final foreground = await WidgetProjectionReader(
          session: session,
          themeModeOf: () => mode,
          brightnessOf: () => systemBrightness,
        ).readObject(now: now);
        expect(background.theme.isDark, foreground.theme.isDark);
        expect(
          background.theme.isDark,
          mode == AppThemeMode.dark ||
              (mode == AppThemeMode.system && brightness == Brightness.dark),
        );
        expect(background.dashboard!['grouping'], 'date');
        expect(background.dashboard!['groupingStatus'], 'ok');
      }
    }
  });
}
