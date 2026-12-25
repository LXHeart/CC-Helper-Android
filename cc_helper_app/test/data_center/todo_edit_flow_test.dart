// ============================================================================
// test/data_center/todo_edit_flow_test.dart —— 待办编辑（D2 · todo-edit）
// ----------------------------------------------------------------------------
// 依据：docs/development/plans/2026-12-21-obsidian-island-development-manual.md
//       §6.4（新增、编辑、清空和恢复各走一次；表单 `_parseEstimatedMinutes`
//       对空值返回未填）+ 136 表 `todo-edit`（清空预计时长并改提醒到自定义
//       时刻，重开时长为空）。
//
// 【断言面】
//   · 列表 → 详情 → 编辑：清空预计时长 + 把提醒改成「自定义日期和时刻」→
//     保存后落库为未填时长与 custom 配置（日期 / 时刻取界面选中的真实值）；
//   · 重开编辑表单：预计时长确实为空、提醒模式回填为自定义。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/module_form_page.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// 主信封（字段照搬 C-1）。
String _mainEnvelope() => jsonEncode(<String, dynamic>{
  'schemaVersion': 5,
  'threshold': 7,
  'notify': true,
  'dnd': false,
  'analytics': true,
  'continuousMode': true,
  'categories': <dynamic>[],
  'items': <dynamic>[],
  'weights': <dynamic>[],
  'ledgerEntries': <dynamic>[],
  'weightSettings': <String, dynamic>{'unit': 'kg'},
  'deviceId': 'd-test0001',
  'lastCategory': null,
  'lastShelfByCat': <String, dynamic>{},
});

/// 一条已填时长与提醒的待办（v3 形状；截止日给今天 → 落在「今天」分段）。
String _todoEnvelope(String dueISO) => jsonEncode(<String, dynamic>{
  'version': 2,
  'tasks': <Map<String, dynamic>>[
    <String, dynamic>{
      'id': 't-1',
      'title': '整理书桌',
      'dueISO': dueISO,
      'dueTime': '16:30',
      'repeat': '',
      'note': '',
      'source': 'manual',
      'done': false,
      'doneAt': null,
      'createdAt': 1,
      'reminder': <String, dynamic>{
        'mode': 'offset',
        'offset': '10m',
        'sound': 'inherit',
      },
      'estimatedMinutes': 30,
      'deadlineRevision': 1,
      'ledger': null,
    },
  ],
  'updatedAt': 1,
});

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

void main() {
  setUp(() {
    setDB(null);
  });

  testWidgets('清空预计时长 + 改提醒到自定义时刻：落库、重开为空', (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = FakeRawStore();
    final today = DateTime.now();
    final todayKey =
        '${today.year.toString().padLeft(4, '0')}-'
        '${today.month.toString().padLeft(2, '0')}-'
        '${today.day.toString().padLeft(2, '0')}';
    store.seed(StorageKeys.main, _mainEnvelope());
    store.seed(StorageKeys2.todo, _todoEnvelope(todayKey));
    final session = await _buildSession(store);
    final container = ProviderContainer(
      overrides: [storageSessionProvider.overrideWithValue(session)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: ModuleListPage(module: DataCenterModule.todo),
        ),
      ),
    );
    await _settle(tester);

    // ── 列表 → 详情 → 编辑 ───────────────────────────────────────────────
    await tester.tap(find.text('整理书桌'));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('dc-detail-edit')));
    await _settle(tester);

    final estimated = find.byKey(
      const Key('module-form-input-estimatedMinutes'),
    );
    expect(
      tester.widget<TextField>(estimated).controller!.text,
      '30',
      reason: '编辑回填预计时长',
    );

    // ── 清空预计时长 ─────────────────────────────────────────────────────
    await tester.enterText(estimated, '');
    await _settle(tester);

    // ── 提醒改成自定义日期和时刻（真实选择器）────────────────────────────
    await tester.ensureVisible(find.text('提前 10 分钟'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('提前 10 分钟'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自定义日期和时刻'));
    await tester.pumpAndSettle();

    // 日期：点日历里当前选中的那天（初始值 = 今天），确定。
    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('module-form-date-customDate')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('module-form-date-customDate')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('${today.day}').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await _settle(tester);

    // 时刻：切到输入模式，填 09 / 05，确定。
    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('module-form-time-customTime')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('module-form-time-customTime')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.keyboard_outlined));
    await tester.pumpAndSettle();
    final timeInputs = find.byType(TextFormField);
    expect(timeInputs, findsNWidgets(2), reason: '时刻输入模式两格');
    await tester.enterText(timeInputs.at(0), '09');
    await tester.enterText(timeInputs.at(1), '05');
    await tester.tap(find.text('OK'));
    await _settle(tester);
    // ⚠️ 不硬编码 09:05：picker 的 12/24 制由本地化决定（12 制下同一次输入
    //   可能落成 21:05）。断言取**界面选中的真实值**，再核它原样落库。
    final chosenTime = tester
        .widget<Text>(
          find
              .descendant(
                of: find.byKey(
                  const ValueKey<String>('module-form-time-customTime'),
                ),
                matching: find.byType(Text),
              )
              .first,
        )
        .data!;
    expect(chosenTime, matches(RegExp(r'^\d{2}:\d{2}$')));

    // ── 保存 → 回详情 ────────────────────────────────────────────────────
    await tester.ensureVisible(find.byKey(const Key('dc-form-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(find.byType(ModuleFormPage), findsNothing, reason: '保存成功回详情');

    final record = await container.read(todoRepositoryProvider).find('t-1');
    expect(record, isNotNull);
    expect(record!.estimatedMinutes, isNull, reason: '清空 = 未填（不回落默认）');
    expect(record.dueTime, '16:30', reason: '只改指定字段，截止时刻不动');
    expect(record.reminder?['mode'], 'custom');
    expect(record.reminder?['customAt'], <String, dynamic>{
      'dateKey': todayKey,
      'time': chosenTime,
    });

    // ── 重开编辑表单：时长为空、提醒回填自定义 ───────────────────────────
    await tester.tap(find.byKey(const Key('dc-detail-edit')));
    await _settle(tester);
    expect(
      tester
          .widget<TextField>(
            find.byKey(const Key('module-form-input-estimatedMinutes')),
          )
          .controller!
          .text,
      '',
      reason: '重开时长为空',
    );
    expect(find.text('自定义日期和时刻'), findsOneWidget, reason: '提醒模式回填');
  });

  testWidgets('自定义提醒缺日期或时刻：保存就地提示、不落库', (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = FakeRawStore();
    store.seed(StorageKeys.main, _mainEnvelope());
    final session = await _buildSession(store);
    final container = ProviderContainer(
      overrides: [storageSessionProvider.overrideWithValue(session)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: ModuleListPage(module: DataCenterModule.todo),
        ),
      ),
    );
    await _settle(tester);

    await tester.tap(find.byKey(const Key('dc-add')));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('module-form-input-title')),
      '交水电费',
    );
    await tester.ensureVisible(
      find.byKey(const Key('module-form-choice-reminderMode')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('module-form-choice-reminderMode')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自定义日期和时刻'));
    await tester.pumpAndSettle();

    // 日期 / 时刻都留空 → 就地拒绝。
    await tester.ensureVisible(find.byKey(const Key('dc-form-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    final scroller = find
        .descendant(
          of: find.byType(ModuleFormPage),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('自定义提醒要选具体的日期和时刻。'),
      200,
      scrollable: scroller,
    );
    await _settle(tester);
    expect(find.text('自定义提醒要选具体的日期和时刻。'), findsOneWidget);
    expect(find.byType(ModuleFormPage), findsOneWidget, reason: '未保存留在表单');
    expect(await container.read(todoRepositoryProvider).list(), isEmpty);
  });
}
