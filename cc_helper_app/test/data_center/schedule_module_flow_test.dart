// ============================================================================
// test/data_center/schedule_module_flow_test.dart —— D3 日程模块入口
// ----------------------------------------------------------------------------
// 依据：开发手册 §6.5（D3 · 日程）与 136 验收表 D3 五行。
//
// 【覆盖】
//   · 空态新增全天日程（不填时刻）→ 列表可查、库里 startTime 为 null；
//   · 详情显示地点、备注、起止与关联待办入口。
//
// ⚠️ 时刻字段走平台 `showTimePicker`：测试环境里文本框输入不改变对话框内部
//   选中时刻（点确定仍回初始值），因此「23:30 → 次日 00:30」与「同日倒置
//   拒绝」改由命令层用例覆盖（`test/agent/schedule_command_fields_test.dart`
//   与 `test/today/schedule_day_blocks_test.dart`），表单控件与设备待 J。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB, coreNow;
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';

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

Future<void> _pumpList(WidgetTester tester, StorageSession session) async {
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
}

Map<String, dynamic> _event({
  required String id,
  required String title,
  String startDate = '2026-11-27',
  String? startTime = '10:00',
  String? endDate,
  String? endTime,
  String? location,
  String note = '',
  String? linkedTodoId,
}) => <String, dynamic>{
  'id': id,
  'title': title,
  'startDate': startDate,
  'startTime': startTime,
  'endDate': endDate,
  'endTime': endTime,
  'location': location,
  'note': note,
  'repeat': 'none',
  'reminder': <String, dynamic>{'mode': 'atDeadline'},
  'linkedTodoId': linkedTodoId,
  'linkedExpiryId': null,
  'createdAt': 100,
  'updatedAt': 200,
  'source': 'manual',
  'lastRemindedMs': null,
  'images': const <String>[],
};

String _scheduleEnvelope(List<Map<String, dynamic>> events) => jsonEncode(
  <String, dynamic>{'version': 1, 'events': events, 'updatedAt': 0},
);

void main() {
  setUp(() {
    setDB(null);
  });

  testWidgets('日程按今天、含今天的七天和地点组合筛选，跨夜场次也可见', (tester) async {
    coreNow = () => DateTime(2026, 11, 27, 9);
    addTearDown(() => coreNow = DateTime.now);
    final store = FakeRawStore()
      ..seed(
        ScheduleStore.scheduleKey,
        _scheduleEnvelope([
          _event(
            id: 's1',
            title: '通宵值班',
            startDate: '2026-11-26',
            startTime: '23:00',
            endDate: '2026-11-27',
            endTime: '01:00',
            location: '前台',
          ),
          _event(id: 'repeat', title: '每周例会', startDate: '2026-11-20')
            ..['repeat'] = 'weekly',
          _event(
            id: 's2',
            title: '每周总结',
            startDate: '2026-12-03',
            location: '会议室',
          ),
          _event(
            id: 's3',
            title: '下周计划',
            startDate: '2026-12-04',
            location: '会议室',
          ),
        ]),
      );
    await _pumpList(tester, await _buildSession(store));
    Future<void> choose(String label) async {
      await tester.tap(find.text(label));
      await _settle(tester);
    }

    await choose('今天');
    expect(find.text('通宵值班'), findsOneWidget);
    expect(find.text('每周例会'), findsOneWidget);
    expect(find.text('每周总结'), findsNothing);
    await choose('未来 7 天');
    expect(find.text('每周总结'), findsOneWidget);
    expect(find.text('下周计划'), findsNothing);
    await choose('地点');
    await choose('会议室');
    expect(find.text('通宵值班'), findsNothing);
    expect(find.text('每周总结'), findsOneWidget);
    await choose('全部');
    expect(find.text('下周计划'), findsOneWidget);
  });

  testWidgets('空态新增全天日程：列表可查、库里没有时刻', (tester) async {
    final store = FakeRawStore();
    final session = await _buildSession(store);
    await _pumpList(tester, session);

    expect(find.byKey(const Key('dc-empty')), findsOneWidget);
    await tester.tap(find.text('新增记录'));
    await _settle(tester);

    await tester.enterText(
      find.byKey(const Key('module-form-input-title')),
      '整理书架',
    );
    store.readLog.clear();
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(store.readLog, isNot(contains('record-image-cleanup')));

    expect(find.text('整理书架'), findsOneWidget, reason: '回到列表能查到');
    final state = await session.service.scheduleStore.loadState();
    expect(state.events.single.startTime, isNull, reason: '不填时刻 = 全天');
    expect(state.events.single.startDate, isNotEmpty);
  });

  testWidgets('详情显示地点、备注、起止与关联待办入口', (tester) async {
    final store = FakeRawStore();
    store.seed(
      ScheduleStore.scheduleKey,
      _scheduleEnvelope(<Map<String, dynamic>>[
        _event(
          id: 's1',
          title: '季度评审',
          startDate: '2026-11-27',
          startTime: '09:00',
          endDate: '2026-11-27',
          endTime: '10:30',
          location: '三号会议室',
          note: '带上预估表',
          linkedTodoId: 't1',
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
          home: ModuleDetailPage(module: DataCenterModule.schedule, id: 's1'),
        ),
      ),
    );
    await _settle(tester);

    expect(find.textContaining('三号会议室'), findsOneWidget);
    expect(find.textContaining('09:00–10:30'), findsWidgets);
    await tester.scrollUntilVisible(
      find.textContaining('带上预估表'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('带上预估表'), findsOneWidget);
    expect(find.text('查看关联待办'), findsOneWidget);
  });
}
