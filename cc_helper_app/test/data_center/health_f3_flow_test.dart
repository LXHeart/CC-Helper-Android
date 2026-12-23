import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/data_center/weight_trend_chart.dart';
import 'package:cc_helper_app/settings/settings_models.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

String _dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

List<String> _boundaryDates(DateTime today) =>
    <int>[0, 6, 7, 29, 30, 89, 90].map((days) {
      final date = DateTime(today.year, today.month, today.day - days);
      return _dateKey(date);
    }).toList();

Future<void> _pumpHealthList(
  WidgetTester tester, {
  required DataCenterModule module,
  required DataCenterRead<WeightListData>? weight,
  required DataCenterRead<SleepListData>? sleep,
  required DateTime now,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        recordListSettingsProvider.overrideWithValue(
          const RecordListSettings(rowsPerPage: 100, paginated: false),
        ),
        if (weight != null)
          weightListProvider.overrideWith((Ref ref) async => weight),
        if (weight != null)
          weightTrendProfileProvider.overrideWith((Ref ref) async => null),
        if (sleep != null)
          sleepListProvider.overrideWith((Ref ref) async => sleep),
      ],
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: ModuleListPage(module: module, clock: () => now),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _expectListCount(WidgetTester tester, int count) async {
  final list = find.byKey(const Key('data-center-list'));
  expect(list, findsOneWidget);
  final footer = find.text('共 $count 条');
  await tester.scrollUntilVisible(
    footer,
    320,
    scrollable: find.descendant(of: list, matching: find.byType(Scrollable)),
    maxScrolls: 30,
  );
  expect(footer, findsOneWidget);
}

void main() {
  final now = DateTime(2026, 12, 21, 12);
  final dates = _boundaryDates(now);

  for (final module in <DataCenterModule>[
    DataCenterModule.weight,
    DataCenterModule.sleep,
  ]) {
    final prefix = module == DataCenterModule.weight ? 'weight' : 'sleep';
    final entries = <dynamic>[
      if (module == DataCenterModule.weight)
        for (var index = 0; index < dates.length; index++)
          WeightEntry(
            id: 'w$index',
            grams: 65000 + index * 500,
            dateKey: dates[index],
          )
      else
        for (var index = 0; index < dates.length; index++)
          SleepEntry(
            id: 's$index',
            dateKey: dates[index],
            bedtime: '23:30',
            wakeTime: '07:00',
            minutes: 450,
            createdAt: index,
          ),
    ];
    final weightRead = module == DataCenterModule.weight
        ? DataCenterRead<WeightListData>.data(
            WeightListData(entries: entries.cast<WeightEntry>(), unit: 'kg'),
          )
        : null;
    final sleepRead = module == DataCenterModule.sleep
        ? DataCenterRead<SleepListData>.data(
            SleepListData(entries: entries.cast<SleepEntry>()),
          )
        : null;

    testWidgets('${module.title}按本地自然日筛选 7/30/90 天和全部', (tester) async {
      await _pumpHealthList(
        tester,
        module: module,
        weight: weightRead,
        sleep: sleepRead,
        now: now,
      );

      expect(find.byKey(Key('$prefix-filter-all')), findsOneWidget);
      expect(find.byKey(Key('$prefix-filter-7d')), findsOneWidget);
      expect(find.byKey(Key('$prefix-filter-30d')), findsOneWidget);
      expect(find.byKey(Key('$prefix-filter-90d')), findsOneWidget);
      await _expectListCount(tester, 7);

      for (final (filter, expected) in <(String, int)>[
        ('7d', 2),
        ('30d', 4),
        ('90d', 6),
        ('all', 7),
      ]) {
        await tester.tap(find.byKey(Key('$prefix-filter-$filter')));
        await tester.pumpAndSettle();
        await _expectListCount(tester, expected);
      }
    });
  }

  for (final module in <DataCenterModule>[
    DataCenterModule.weight,
    DataCenterModule.sleep,
  ]) {
    testWidgets('${module.title}区分筛选无结果与真实空库，并可清除筛选', (tester) async {
      final oldDate = _dateKey(DateTime(now.year, now.month, now.day - 100));
      final weightRead = module == DataCenterModule.weight
          ? DataCenterRead<WeightListData>.data(
              WeightListData(
                entries: <WeightEntry>[
                  WeightEntry(id: 'w-old', grams: 65000, dateKey: oldDate),
                ],
                unit: 'kg',
              ),
            )
          : null;
      final sleepRead = module == DataCenterModule.sleep
          ? DataCenterRead<SleepListData>.data(
              SleepListData(
                entries: <SleepEntry>[
                  SleepEntry(
                    id: 's-old',
                    dateKey: oldDate,
                    bedtime: '23:30',
                    wakeTime: '07:00',
                    minutes: 450,
                  ),
                ],
              ),
            )
          : null;
      final prefix = module == DataCenterModule.weight ? 'weight' : 'sleep';
      await _pumpHealthList(
        tester,
        module: module,
        weight: weightRead,
        sleep: sleepRead,
        now: now,
      );

      await tester.tap(find.byKey(Key('$prefix-filter-7d')));
      await tester.pumpAndSettle();
      expect(find.text('这个条件下没有记录'), findsOneWidget);
      final clear = find.text('清除筛选');
      await tester.ensureVisible(clear);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      await _expectListCount(tester, 1);

      await tester.pumpWidget(const SizedBox.shrink());
      await _pumpHealthList(
        tester,
        module: module,
        weight: module == DataCenterModule.weight
            ? const DataCenterRead<WeightListData>.data(
                WeightListData(entries: <WeightEntry>[], unit: 'kg'),
              )
            : null,
        sleep: module == DataCenterModule.sleep
            ? const DataCenterRead<SleepListData>.data(
                SleepListData(entries: <SleepEntry>[]),
              )
            : null,
        now: now,
      );
      expect(
        find.text(module == DataCenterModule.weight ? '还没有体重记录' : '还没有睡眠记录'),
        findsOneWidget,
      );
      expect(find.text('这个条件下没有记录'), findsNothing);
    });
  }

  for (final (target, value, expected) in <(int?, int, String)>[
    (null, 67500, '未设置目标'),
    (67000, 67000, '与目标相同'),
    (67000, 67500, '高于目标 0.5 公斤'),
    (67000, 66500, '低于目标 0.5 公斤'),
  ]) {
    testWidgets('体重详情目标差值：$expected', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            weightListProvider.overrideWith(
              (Ref ref) async => DataCenterRead<WeightListData>.data(
                WeightListData(
                  entries: <WeightEntry>[
                    WeightEntry(id: 'w1', grams: value, dateKey: '2026-12-21'),
                  ],
                  unit: 'kg',
                  targetGrams: target,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: buildTheme(AppTokens.light),
            home: const ModuleDetailPage(
              module: DataCenterModule.weight,
              id: 'w1',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('目标体重'), findsOneWidget);
      expect(find.text('与目标差值'), findsOneWidget);
      expect(find.text(expected), findsOneWidget);
    });
  }

  testWidgets('体重详情完整呈现日期、显示单位、录入单位、备注和目标差值', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          weightListProvider.overrideWith(
            (Ref ref) async => const DataCenterRead<WeightListData>.data(
              WeightListData(
                entries: <WeightEntry>[
                  WeightEntry(
                    id: 'w-full',
                    grams: 60000,
                    dateKey: '2026-12-21',
                    note: '晨起空腹',
                    unit: 'kg',
                  ),
                ],
                unit: 'jin',
                targetGrams: 50000,
              ),
            ),
          ),
        ],
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const ModuleDetailPage(
            module: DataCenterModule.weight,
            id: 'w-full',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('120.0 斤'), findsWidgets);
    expect(find.text('录入单位'), findsOneWidget);
    expect(find.text('公斤'), findsOneWidget);
    expect(find.text('日期'), findsOneWidget);
    expect(find.text('2026-12-21'), findsWidgets);
    expect(find.text('备注'), findsOneWidget);
    expect(find.text('晨起空腹'), findsOneWidget);
    expect(find.text('高于目标 20.0 斤'), findsOneWidget);
  });
}
