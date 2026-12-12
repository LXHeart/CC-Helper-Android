// ============================================================================
// test/data_center/module_form_schedule_repeat_test.dart —— PA-1A · M4
// ----------------------------------------------------------------------------
// 依据：工单 PA-1A §9.3（重复日程忽略 `endDate`）+ 评审 M4。
//
// 【覆盖】
//   · 重复日程「有 endTime、无 endDate」是合法形状（M1 命令层放行）——
//     数据中心表单只改标题也能保存，`endDate` 仍为 null；
//   · 非重复日程仍拦：清空结束日期但保留结束时刻 → 就地报错、不落库
//     （表单层不放宽）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_form_page.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';

/// 构造一个**内存后端**的存储会话（不碰真实文件；与 data_center 既有测试同型）。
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

/// 等异步读取 / 写队列落定。
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

/// 一场日程（存储形态；字段与 `ScheduleEvent.toMap` 对齐）。
Map<String, dynamic> _event({
  required String id,
  required String title,
  String? startTime = '10:00',
  String? endDate,
  String? endTime,
  String? repeat = 'weekly',
}) => <String, dynamic>{
  'id': id,
  'title': title,
  'startDate': '2026-11-27',
  'startTime': startTime,
  'endDate': endDate,
  'endTime': endTime,
  'location': null,
  'note': '',
  'repeat': repeat,
  'reminder': <String, dynamic>{'mode': 'atDeadline'},
  'linkedTodoId': null,
  'linkedExpiryId': null,
  'createdAt': 100,
  'updatedAt': 200,
  'source': 'manual',
  'lastRemindedAtMs': null,
};

/// 日程信封（版本 1）。
String _envelope(List<Map<String, dynamic>> events) => jsonEncode(
  <String, dynamic>{'version': 1, 'events': events, 'updatedAt': 0},
);

/// 列表页 → 详情 → 编辑（与数据中心既有表单测试同一路径）。
Future<void> _openEditForm(WidgetTester tester, String title) async {
  await tester.tap(find.text(title));
  await _settle(tester);
  await tester.tap(find.byKey(const Key('dc-detail-edit')));
  await _settle(tester);
}

void main() {
  setUp(() {
    setDB(null);
  });

  testWidgets('重复日程 + endTime、无 endDate：只改标题可保存，endDate 仍为 null（M4）', (
    tester,
  ) async {
    final store = FakeRawStore();
    store.seed(
      ScheduleStore.scheduleKey,
      _envelope(<Map<String, dynamic>>[
        _event(id: 's1', title: '周会', endTime: '11:00'),
      ]),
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
          home: ModuleListPage(module: DataCenterModule.schedule),
        ),
      ),
    );
    await _settle(tester);

    await _openEditForm(tester, '周会');
    await tester.enterText(
      find.byKey(const Key('module-form-input-title')),
      '周会（改）',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);

    expect(
      find.byType(ModuleFormPage),
      findsNothing,
      reason: '重复日程「endTime 无 endDate」是合法形状 → 只改标题必须能保存',
    );
    final state = await session.service.scheduleStore.loadState();
    final event = state.events.single;
    expect(event.title, '周会（改）');
    expect(event.startTime, '10:00');
    expect(event.endTime, '11:00');
    expect(event.endDate, isNull, reason: '重复日程忽略 endDate（M1 / M4）');
    expect(event.repeat, 'weekly');
  });

  testWidgets('非重复日程清空 endDate 但保留 endTime → 仍就地拦截、不落库（M4 不放宽）', (
    tester,
  ) async {
    final store = FakeRawStore();
    store.seed(
      ScheduleStore.scheduleKey,
      _envelope(<Map<String, dynamic>>[
        _event(
          id: 's2',
          title: '单场',
          endDate: '2026-11-27',
          endTime: '16:00',
          repeat: 'none',
        ),
      ]),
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
          home: ModuleListPage(module: DataCenterModule.schedule),
        ),
      ),
    );
    await _settle(tester);

    await _openEditForm(tester, '单场');
    await tester.enterText(
      find.byKey(const Key('module-form-input-title')),
      '单场（改）',
    );
    await tester.pump();
    // 表单字段列表是懒建 ListView → 先把结束日期行滚进可点区域再清空。
    final formScrollable = find
        .descendant(
          of: find.byType(ModuleFormPage),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey<String>('module-form-date-endDate')),
      150,
      scrollable: formScrollable,
    );
    await _settle(tester);
    final clearEndDate = find.byTooltip('清除');
    expect(clearEndDate, findsOneWidget, reason: '清空结束日期（保留结束时刻）');
    await tester.tap(clearEndDate);
    await tester.pump();
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);

    // 错误条渲染在字段列表末尾（懒建 ListView）→ 先滚到它再断言。
    await tester.scrollUntilVisible(
      find.text('有结束时刻必须先有结束日期。'),
      200,
      scrollable: formScrollable,
    );
    await _settle(tester);
    expect(find.text('有结束时刻必须先有结束日期。'), findsOneWidget);
    expect(find.byType(ModuleFormPage), findsOneWidget, reason: '拦截 → 留在表单');

    final state = await session.service.scheduleStore.loadState();
    final event = state.events.single;
    expect(event.title, '单场', reason: '拦截 → 标题也未保存');
    expect(event.endDate, '2026-11-27', reason: '不落库：结束日期保持原值');
    expect(event.endTime, '16:00');
    expect(event.repeat, 'none');
  });
}
