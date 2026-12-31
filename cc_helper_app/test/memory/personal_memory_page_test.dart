import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow;
import 'package:cc_helper_app/memory/personal_memory_page.dart';
import 'package:cc_helper_app/memory/personal_memory.dart';
import 'package:cc_helper_app/memory/memory_policy.dart';
import 'package:cc_helper_app/memory/preference_store.dart';
import 'package:cc_helper_app/memory/user_preference.dart';
import 'package:cc_helper_app/memory/weekly_summary.dart';
import 'package:cc_helper_app/memory/weekly_summary_store.dart';
import 'package:cc_helper_app/settings/background_budget.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/strict_ui_preferences.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/outreach_state.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/review_models.dart';
import '../support/fake_raw_store.dart';

void main() {
  late FakeRawStore raw;
  late StorageService service;
  late StorageSession session;
  Future<void> initialize() async {
    raw = FakeRawStore();
    final queue = SerialWriteQueue();
    service = StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw, queue: queue),
      queue: queue,
    );
    await service.load();
    session = StorageSession(service);
  }

  Future<void> open(
    WidgetTester tester, {
    SettingsPrefs? prefs,
    bool dark = false,
    // 列表内容较长的用例用更高视口，保证两段列表都在构建范围内
    // （只做内容断言，不测滚动）。
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          if (prefs != null)
            settingsPrefsProvider.overrideWith((_) async => prefs),
          if (prefs != null)
            strictUiPreferencesProvider.overrideWith((_) async => prefs),
        ],
        child: MaterialApp(
          theme: buildTheme(dark ? AppTokens.dark : AppTokens.light),
          home: const PersonalMemoryPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('本机助手不需要模型即可查找已授权记忆，取消草稿不会新增', (tester) async {
    await initialize();
    await service.personalMemoryStore.save(
      title: '露营地点',
      content: '城北湖边',
      enabled: true,
    );
    await open(tester);
    await tester.tap(find.byTooltip('本机助手'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '露营');
    await tester.pumpAndSettle();
    await tester.tap(find.text('按关键词查找'));
    await tester.pumpAndSettle();
    expect(find.textContaining('城北湖边'), findsOneWidget);
    await tester.tap(find.text('办事情'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('新增待办'));
    await tester.tap(find.text('新增待办'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '取快递');
    await tester.tap(find.text('预览'));
    await tester.pumpAndSettle();
    expect(find.text('确认提交'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(
      await ProviderScope.containerOf(
        tester.element(find.text('办事情')),
        listen: false,
      ).read(toolServicesProvider).todo.list(),
      isEmpty,
    );
  });

  testWidgets('安装 BGE 和 VL 不会自动调用，单独选择记忆分类后只允许体验', (tester) async {
    await initialize();
    final prefs = MemorySettingsPrefs();
    const channel = MethodChannel('cc/local_models');
    final messenger = tester.binding.defaultBinaryMessenger;
    final requests = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'status') return {'bge': true, 'vl': true};
      if (['vocab','embed','plan'].contains(call.method)) requests.add(call.method);
      if (call.method == 'plan') return 'preference';
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await service.personalMemoryStore.save(title:'晨练',content:'湖边骑行',enabled:true);
    await open(tester, prefs:prefs);
    Future<void> press(Finder button) async {
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
    }
    await press(find.byTooltip('本机助手'));
    await tester.enterText(find.byType(TextField), '出门');
    await tester.pumpAndSettle();
    await press(find.text('按关键词查找'));
    await press(find.text('识别体验'));
    expect(find.text('试着识别'), findsNothing);
    expect(requests, isEmpty);
    final notifier = ProviderScope.containerOf(tester.element(find.text('识别体验')),listen:false).read(modelPoolProvider.notifier);
    expect(await notifier.save(const ModelPoolConfig(assignments:{AiCapability.memoryClassify: 'local::vl'})),isTrue);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '我喜欢湖边骑行');
    await tester.pumpAndSettle();
    await press(find.text('试着识别'));
    expect(requests,['plan']);
    expect((await service.personalMemoryStore.loadState()).items,hasLength(1));
    await press(find.text('办事情'));
    expect(find.text('试着识别'), findsNothing);
  });

  testWidgets('页面只重算新增记录，撤权后不再展示或编码旧内容', (tester) async {
    await initialize();
    final store = service.personalMemoryStore;
    await store.save(title: '晨练', content: '湖边骑行', enabled: true);
    final original = (await store.loadState()).items.single;
    const channel = MethodChannel('cc/local_models');
    final messenger = tester.binding.defaultBinaryMessenger;
    var count = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'status') return {'bge': true, 'vl': false};
      if (call.method == 'vocab') return List<String>.filled(21128, '我');
      if (call.method == 'embed') {
        count++;
        return Float32List(512)..[0] = 1;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await open(tester, prefs: MemorySettingsPrefs({
      kModelPoolPref: const ModelPoolConfig(assignments: {AiCapability.semantic: 'local::bge'}).encode(),
    }));
    await tester.tap(find.byTooltip('本机助手'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '出门');
    Future<void> search() async {
      await tester.pumpAndSettle();
      await tester.tap(find.text('关键词和语义查找'));
      await tester.pumpAndSettle();
    }

    await search();
    expect(count, 2);
    await store.save(title: '午后', content: '公园散步', enabled: true);
    await search();
    expect(count, 4);
    await store.setEnabled(original, false);
    await tester.pumpAndSettle();
    expect(find.textContaining('湖边骑行'), findsNothing);
    await search();
    expect(count, 5);
    expect(find.textContaining('公园散步'), findsOneWidget);
  });

  testWidgets('取消后忽略迟到识别，只写入用户最后确认的一版', (tester) async {
    await initialize();
    final delayed = Completer<String>();
    var requests = 0;
    const channel = MethodChannel('cc/local_models');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'status') return {'bge': false, 'vl': true};
      if (call.method == 'plan') {
        requests++;
        if (requests == 1) return delayed.future;
        return 'todo.add';
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await open(tester, prefs: MemorySettingsPrefs({
      kModelPoolPref: const ModelPoolConfig(assignments: {AiCapability.intent: 'local::vl'}).encode(),
    }));
    Future<void> press(Finder target) async {
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await press(find.byTooltip('本机助手'));
    await press(find.text('办事情'));
    final todo = ProviderScope.containerOf(
      tester.element(find.text('办事情')),
      listen: false,
    ).read(toolServicesProvider).todo;
    await tester.enterText(find.byType(TextField), '帮我记一下');
    await tester.pumpAndSettle();
    await press(find.text('试着识别'));
    expect(find.textContaining('想记一笔支出'), findsOneWidget);
    expect(requests, 0);
    await press(find.text('新增待办'));
    await press(find.text('取消'));
    expect(await todo.list(), isEmpty);
    await tester.enterText(find.byType(TextField), '帮我加个待办取快递');
    await tester.pumpAndSettle();
    await tester.tap(find.text('试着识别'));
    await tester.pump();
    await press(find.text('停止'));
    delayed.complete('ledger.out');
    await tester.pumpAndSettle();
    expect(find.textContaining('核对 ·'), findsNothing);
    await press(find.text('试着识别'));
    await press(find.text('核对 · 新增待办'));
    await press(find.text('预览'));
    expect(await todo.list(), isEmpty);
    await press(find.text('返回修改'));
    await tester.enterText(find.byType(TextField).first, '去南门取快递');
    await press(find.text('预览'));
    await press(find.text('确认提交'));
    expect((await todo.list()).single.title, '去南门取快递');
    expect(requests, 2);
  });

  testWidgets('G4 L3 手工笔记外发单独确认，取消不授权，撤销不关闭本机查阅', (tester) async {
    await initialize();
    final prefs = MemorySettingsPrefs();
    final model = await selectReviewModels(prefs);
    await writeBackgroundBudget(
      prefs,
      BackgroundBudgetConfig(
        enabled: true,
        modelAssignment: model.assignment,
        endpointId: model.endpoint,
        monthlyTokenLimit: 30000,
        confirmedAt: DateTime(2027, 1, 9, 10),
        reviewMode: ReviewMode.notify,
      ),
    );
    final state = OutreachState(raw);
    await state.edit(
      (b) => b.addAll({'reviewNotes': true, 'progressChat': true}),
    );
    await open(tester, size: const Size(360, 740), prefs: prefs);
    await tester.tap(find.byTooltip('主动建议与临时记忆'));
    await tester.pumpAndSettle();
    final toggle = find.byKey(const Key('grant-reviewNotes'));
    await tester.scrollUntilVisible(
      toggle,
      275,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    Future<void> press(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await press(toggle);
    await press(find.text('取消'));
    expect((await state.read())['reviewGrants'], isNull);
    await press(toggle);
    await press(find.text('允许发送'));
    expect((await state.read())['reviewGrants'], {
      'reviewNotes': reviewDestination(prefs)!.id,
    });
    await press(toggle);
    final after = await state.read();
    expect(after['reviewGrants'], isEmpty);
    expect(after['reviewNotes'], true);
  });

  testWidgets('CC-0295 主动建议页区分系统回执未知和提交成功', (tester) async {
    await initialize();
    final state = OutreachState(raw);
    await open(tester, size: const Size(360, 900));
    for (final (status, label) in [
      ('claimed', '尚未收到系统回执'),
      ('submitted', '已提交给系统'),
      ('failed', '本次未提交'),
      ('unknown', '无法确认系统是否收到'),
    ]) {
      await state.edit(
        (box) => box['noticeAttempts'] = [
          {'at': 123456789, 'status': status},
        ],
      );
      await tester.tap(find.byTooltip('主动建议与临时记忆'));
      await tester.pumpAndSettle();
      expect(find.textContaining(label), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('CC-0306 待办读失败时仍可撤回外发授权和总开关', (tester) async {
    await initialize();
    final state = OutreachState(raw);
    final prefs = MemorySettingsPrefs();
    final model = await selectReviewModels(prefs);
    await writeBackgroundBudget(
      prefs,
      BackgroundBudgetConfig(
        enabled: true,
        modelAssignment: model.assignment,
        endpointId: model.endpoint,
        monthlyTokenLimit: 30000,
        confirmedAt: DateTime(2027, 1, 9, 10),
        reviewMode: ReviewMode.notify,
      ),
    );
    await state.edit((box) => box.addAll({
      'todos': true,
      'progressChat': true,
      'reviewNotes': true,
      'reviewGrants': {'reviewNotes': reviewDestination(prefs)!.id},
    }));
    raw.failReadKeys.add(StorageKeys.todo);
    await open(tester, size: const Size(390, 2500), prefs: prefs);
    await tester.tap(find.byTooltip('主动建议与临时记忆'));
    await tester.pumpAndSettle();
    final grant = find.byKey(const Key('grant-reviewNotes'));
    expect(tester.widget<SwitchListTile>(grant).value, isTrue);
    await tester.ensureVisible(grant);
    await tester.tap(grant);
    await tester.pumpAndSettle();
    expect((await state.read())['reviewGrants'], isEmpty);
    expect(find.text('暂时无法读取待办清单'), findsOneWidget);
    final enabled = find.text('主动建议');
    await tester.ensureVisible(enabled);
    await tester.tap(enabled);
    await tester.pumpAndSettle();
    expect((await state.read())['enabled'], false);
  });

  testWidgets('CC-0307 撤权后写入失败时显示待清理', (tester) async {
    await initialize();
    final state = OutreachState(raw);
    await state.edit((box) => box['history'] = true);
    final event = ScheduleEvent(
      id: 'old-study', title: '学英语', note: '', source: 'confirmedStudy',
      startDate: '2027-01-07', endDate: '2027-01-07',
      startTime: '16:00', endTime: '16:30',
      createdAt: 1, updatedAt: 1,
    );
    expect((await service.scheduleStore.mutate((_) => [event]))['ok'], true);
    raw.failWriteKeys.add(StorageKeys.schedule);
    await open(tester, size: const Size(390, 1200));
    await tester.tap(find.byTooltip('主动建议与临时记忆'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('分析英语学习改期'));
    await tester.pumpAndSettle();
    final box = await state.read();
    expect(box['history'], isFalse);
    expect(box[OutreachState.historyCleanupPending], isTrue);
    expect(find.text('原时段记录尚未清理，存储恢复后会自动重试。'), findsOneWidget);
    expect((await service.scheduleStore.loadState()).events.single.originalStart,
        '2027-01-07 16:00');
  });

  testWidgets('调节入口打开独立用途，关闭聊天联想须确认，取消不清除', (tester) async {
    await initialize();
    await open(tester, size: const Size(360, 900));
    await tester.tap(find.byTooltip('主动建议与临时记忆'));
    await tester.pumpAndSettle();
    final state = OutreachState(raw);
    await tester.tap(find.text('本机查阅日程'));
    await tester.pumpAndSettle();
    expect((await state.read())['calendar'], true);
    expect((await state.read())['todos'], isNull);
    final toggle = find.text('聊天联想 · 暂时记着');
    await tester.scrollUntilVisible(
      toggle,
      240,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect((await state.read())['clues'], true);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect((await state.read())['clues'], true);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester.tap(find.text('关闭并清除'));
    await tester.pumpAndSettle();
    expect((await state.read())['clues'], false);
  });

  List<PersonalMemory> saved() {
    final value = raw.disk[StorageKeys.personalMemory];
    if (value == null) return <PersonalMemory>[];
    final envelope = jsonDecode(value as String) as Map;
    return (envelope['items'] as List)
        .map((item) => PersonalMemory.decode(item)!)
        .toList();
  }

  /// 切到「全部条目」屏（P1-D 顶部两屏切换）。
  Future<void> showList(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey<String>('memory-view-list')));
    await tester.pumpAndSettle();
  }

  void seedFacts(List<PersonalMemory> items) {
    raw.seed(
      StorageKeys.personalMemory,
      jsonEncode(<String, Object>{
        'version': 1,
        'updatedAt': 0,
        'items': items.map((item) => item.toJson()).toList(),
      }),
    );
  }

  void seedPreferences(List<UserPreference> items) {
    raw.seed(
      StorageKeys.preferences,
      jsonEncode(PreferenceRead('ok', items: items, updatedAt: 2000).toJson()),
    );
  }

  /// 已落盘的偏好条目（用于断言写路径的真实结果）。
  List<UserPreference> savedPreferences() {
    final value = raw.disk[StorageKeys.preferences];
    if (value == null) return <UserPreference>[];
    final envelope = jsonDecode(value as String) as Map;
    return (envelope['items'] as List)
        .map((item) => UserPreference.decode(item)!)
        .toList();
  }

  void seedWeekly(List<WeeklySummary> items) {
    raw.seed(
      StorageKeys.weeklySummaries,
      jsonEncode(
        WeeklySummaryRead('ok', items: items, updatedAt: 2000).toJson(),
      ),
    );
  }

  testWidgets(
    'create locally, enable, edit, pause, cancel and confirm forgetting',
    (tester) async {
      await initialize();
      await open(tester);
      await showList(tester);
      expect(find.text('还没有保存个人记忆'), findsOneWidget);
      await tester.tap(find.byKey(const Key('memory-add')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        false,
      );
      await tester.enterText(find.byKey(const Key('memory-title')), '鞋码');
      await tester.enterText(find.byKey(const Key('memory-content')), '42 码');
      await tester.tap(find.byKey(const Key('memory-save')));
      await tester.pumpAndSettle();
      expect(find.text('42 码'), findsOneWidget);
      expect(saved().where((item) => item.enabled).toList(), isEmpty);
      expect(find.textContaining('来源：你手动保存'), findsOneWidget);
      // 方向 C：开关行走 SettingsRow + Switch（不再用 SwitchListTile）。
      await tester.ensureVisible(find.byType(Switch));
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(
        (saved().where((item) => item.enabled).toList()).single.content,
        '42 码',
      );
      await tester.ensureVisible(find.text('编辑'));
      await tester.tap(find.text('编辑'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('memory-content')), '43 码');
      await tester.tap(find.byKey(const Key('memory-save')));
      await tester.pumpAndSettle();
      expect(
        (saved().where((item) => item.enabled).toList()).single.content,
        '43 码',
      );
      await tester.ensureVisible(find.byType(Switch));
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(saved().where((item) => item.enabled).toList(), isEmpty);
      await tester.ensureVisible(find.text('忘记'));
      await tester.tap(find.text('忘记'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(saved(), hasLength(1));
      await tester.tap(find.text('忘记'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('忘记这条记忆'));
      await tester.pumpAndSettle();
      expect(saved(), isEmpty);
      expect(find.text('还没有保存个人记忆'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'bad storage displays retry and disables creation without erasing anything',
    (tester) async {
      await initialize();
      raw.seed(StorageKeys.personalMemory, 'broken json');
      await open(tester);
      expect(find.text('个人记忆读取失败，已有内容未被覆盖。'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.byKey(const Key('memory-add')))
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(raw.disk[StorageKeys.personalMemory], 'broken json');
      expect(find.text('还没有保存个人记忆'), findsNothing);
    },
  );

  testWidgets(
    'edit keeps data on cancel and save failure, then persists all fields for cold load',
    (tester) async {
      await initialize();
      await service.personalMemoryStore.save(
        title: '鞋码',
        content: '42 码',
        enabled: true,
      );
      await open(tester);
      await showList(tester);

      await tester.tap(find.text('编辑'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('memory-title')), '新鞋码');
      await tester.enterText(find.byKey(const Key('memory-content')), '43 码');
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(saved().single.title, '鞋码');
      expect(saved().single.content, '42 码');
      expect(saved().single.enabled, isTrue);

      await tester.tap(find.text('编辑'));
      await tester.pumpAndSettle();
      raw.failWriteKeys.add(StorageKeys.personalMemory);
      await tester.enterText(find.byKey(const Key('memory-title')), '新鞋码');
      await tester.enterText(find.byKey(const Key('memory-content')), '43 码');
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('memory-save')));
      await tester.pumpAndSettle();
      expect(find.text('这次没有保存成功，请重试。'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('memory-title')))
            .controller
            ?.text,
        '新鞋码',
      );
      expect(saved().single.title, '鞋码');

      raw.failWriteKeys.clear();
      await tester.tap(find.byKey(const Key('memory-save')));
      await tester.pumpAndSettle();
      final stored = saved().single;
      expect(stored.title, '新鞋码');
      expect(stored.content, '43 码');
      expect(stored.enabled, isFalse);

      final coldQueue = SerialWriteQueue();
      final cold = StorageService(
        rawStore: raw,
        todoStore: TodoStore(rawStore: raw, queue: coldQueue),
        queue: coldQueue,
      );
      await cold.load();
      final coldItem =
          (await cold.personalMemoryStore.loadState()).items.single;
      expect(coldItem.title, '新鞋码');
      expect(coldItem.content, '43 码');
      expect(coldItem.enabled, isFalse);
    },
  );

  testWidgets(
    'failed save keeps editor and input; existing data remains unchanged',
    (tester) async {
      await initialize();
      await open(tester);
      raw.failWriteKeys.add(StorageKeys.personalMemory);
      await tester.tap(find.byKey(const Key('memory-add')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('memory-title')), '鞋码');
      await tester.enterText(find.byKey(const Key('memory-content')), '42 码');
      await tester.tap(find.byKey(const Key('memory-save')));
      await tester.pumpAndSettle();
      expect(find.text('这次没有保存成功，请重试。'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('memory-content')))
            .controller!
            .text,
        '42 码',
      );
      expect(raw.has(StorageKeys.personalMemory), isFalse);
    },
  );

  testWidgets(
    'dark mode long text and keyboard editor stay usable at phone width',
    (tester) async {
      await initialize();
      raw.seed(
        StorageKeys.personalMemory,
        jsonEncode(<String, Object>{
          'version': 1,
          'updatedAt': 0,
          'items': <Object>[
            PersonalMemory(
              id: 'long',
              title: '出行时的饮食偏好',
              content: '偏爱清淡口味。' * 30,
              createdAt: 0,
              updatedAt: 0,
            ).toJson(),
          ],
        }),
      );
      await open(tester, dark: true);
      await showList(tester);
      await tester.scrollUntilVisible(find.text('编辑'), 180);
      await tester.tap(find.text('编辑'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('memory-save')), findsOneWidget);
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
    },
  );

  testWidgets(
    'P1-2: propose a preference, confirm it, then generate the weekly summary',
    (tester) async {
      await initialize();
      await open(tester);
      await showList(tester);
      expect(find.text('还没有偏好。点右上角「新增偏好」，写下一条希望以后不用重复说的事。'), findsOneWidget);
      expect(find.text('还没有本周摘要。点右上角「生成本周摘要」，在本地汇总一次。'), findsOneWidget);

      await tester.tap(find.byKey(const Key('preference-add')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('preference-title')), '不吃辣');
      await tester.enterText(
        find.byKey(const Key('preference-content')),
        '做菜和点餐都不放辣椒',
      );
      await tester.tap(find.byKey(const Key('preference-save')));
      await tester.pumpAndSettle();
      expect(find.textContaining('不吃辣'), findsOneWidget);
      expect(find.textContaining('状态：待确认'), findsOneWidget);
      // 待确认时没有「用于 AI 对话」开关。
      expect(find.text('确认生效'), findsOneWidget);

      await tester.ensureVisible(find.text('确认生效'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认生效'));
      await tester.pumpAndSettle();
      expect(find.textContaining('状态：已生效'), findsOneWidget);
      expect(find.textContaining('生效于'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const Key('weekly-generate')),
        180,
      );
      await tester.tap(find.byKey(const Key('weekly-generate')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('weekly-preview-empty')), findsOneWidget);
      expect(find.text('这一周还没有可汇总的记录。'), findsOneWidget);
      expect(find.text('没有保存摘要。'), findsOneWidget);
      expect(find.textContaining('新增待办 0 项'), findsNothing);
      expect(raw.has(StorageKeys.weeklySummaries), isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'edit one pending proposal, reject it, then confirm only the second proposal',
    (tester) async {
      await initialize();
      await open(tester);
      await showList(tester);

      await tester.tap(find.byKey(const Key('preference-add')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('preference-title')), '早睡');
      await tester.enterText(
        find.byKey(const Key('preference-content')),
        '晚上十一点前睡',
      );
      await tester.tap(find.byKey(const Key('preference-save')));
      await tester.pumpAndSettle();

      final first = savedPreferences().single;
      await tester.ensureVisible(
        find.byKey(ValueKey<String>('preference-edit-${first.id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey<String>('preference-edit-${first.id}')),
      );
      await tester.pumpAndSettle();
      expect(find.text('编辑偏好提议'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('preference-title')))
            .controller
            ?.text,
        '早睡',
      );
      await tester.enterText(find.byKey(const Key('preference-title')), '七点起床');
      await tester.enterText(
        find.byKey(const Key('preference-content')),
        '周末也七点起床',
      );
      await tester.tap(find.byKey(const Key('preference-save')));
      await tester.pumpAndSettle();

      final edited = savedPreferences().single;
      expect(edited.id, first.id);
      expect(edited.status, PreferenceStatus.pending);
      expect(edited.title, '七点起床');
      expect(edited.content, '周末也七点起床');
      expect(edited.revision, first.revision + 1);
      expect(await service.preferenceStore.readEnabled(), isEmpty);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(find.textContaining('偏好提议已修改，仍需确认'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(ValueKey<String>('preference-reject-${first.id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey<String>('preference-reject-${first.id}')),
      );
      await tester.pumpAndSettle();
      expect(savedPreferences(), isEmpty);

      await tester.tap(find.byKey(const Key('preference-add')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('preference-title')), '不吃辣');
      await tester.enterText(
        find.byKey(const Key('preference-content')),
        '做菜和点餐都不放辣椒',
      );
      await tester.tap(find.byKey(const Key('preference-save')));
      await tester.pumpAndSettle();
      final second = savedPreferences().single;
      await tester.ensureVisible(
        find.byKey(ValueKey<String>('preference-confirm-${second.id}')),
      );
      await tester.tap(
        find.byKey(ValueKey<String>('preference-confirm-${second.id}')),
      );
      await tester.pumpAndSettle();

      final active = await service.preferenceStore.readEnabled();
      expect(active, hasLength(1));
      expect(active.single.title, '不吃辣');
      await expectLater(
        service.preferenceStore.confirm(savedPreferences().single),
        throwsA(isA<PersonalMemoryException>()),
      );
      expect(savedPreferences(), hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'weekly summary preview is discarded without writing, then saved for this week only',
    (tester) async {
      await initialize();
      final monday = mondayKeyOf(DateTime.now());
      final ledger = PersistedLedgerRepository(session: session);
      await ledger.add(
        LedgerRecord(
          id: 'this-week',
          amountCents: 1234,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: monday,
          note: '本周午饭',
        ),
      );
      await ledger.add(
        LedgerRecord(
          id: 'last-week',
          amountCents: 9999,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: addDaysKey(monday, -1),
          note: '上周消费',
        ),
      );
      await open(tester, size: const Size(390, 1800));
      await showList(tester);
      await tester.scrollUntilVisible(
        find.byKey(const Key('weekly-generate')),
        180,
      );

      await tester.tap(find.byKey(const Key('weekly-generate')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('weekly-preview')), findsOneWidget);
      expect(
        find.textContaining('记账 1 笔 · 支出 12.34 · 收入 0.00'),
        findsOneWidget,
      );
      expect(find.text('尚未保存；保存后才会在简报与对话里引用。'), findsOneWidget);
      expect(raw.disk[StorageKeys.weeklySummaries], isNull);

      await tester.tap(find.byKey(const Key('weekly-discard')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('weekly-preview')), findsNothing);
      expect(raw.disk[StorageKeys.weeklySummaries], isNull);

      await tester.tap(find.byKey(const Key('weekly-generate')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('weekly-save')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('weekly-preview')), findsNothing);
      expect(find.text('本周摘要已保存，可在简报与对话里引用。'), findsOneWidget);
      final saved = await service.weeklySummaryStore.loadState();
      expect(saved.readable, isTrue);
      expect(saved.items, hasLength(1));
      expect(saved.items.single.weekStart, monday);
      expect(saved.items.single.lines, contains('记账 1 笔 · 支出 12.34 · 收入 0.00'));
      expect(
        saved.items.single.lines.join(),
        isNot(contains('99.99')),
        reason: '上一周消费不计入本周摘要',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'P1-D: manual propose that dedups reports no new entry (review C3)',
    (tester) async {
      await initialize();
      seedPreferences(const <UserPreference>[
        UserPreference(
          id: 'pref_existing',
          category: PreferenceCategory.diet,
          title: '不吃辣',
          content: '做菜和点餐都不放辣椒',
          status: PreferenceStatus.active,
          source: 'correction',
          sourceDetail: '对话中检测到纠错句式',
          createdAt: 1000,
          updatedAt: 2000,
          confirmedAt: 2000,
          confidence: 0.7,
        ),
      ]);
      await open(tester, size: const Size(390, 2400));
      await showList(tester);

      await tester.tap(find.byKey(const Key('preference-add')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('preference-title')),
        '这次新写的标题',
      );
      await tester.enterText(
        find.byKey(const Key('preference-content')),
        '做菜和点餐都不放辣椒',
      );
      await tester.enterText(
        find.byKey(const Key('preference-source')),
        '这次是我手动补的',
      );
      await tester.tap(find.byKey(const Key('preference-save')));
      await tester.pumpAndSettle();

      // 命中去重 → 没有新条目可确认；提示必须如实说「没有新建」。
      expect(find.text('已有相同内容的偏好，这次只补了来源说明，没有新建；可在下面查看原条目。'), findsOneWidget);
      expect(find.text('偏好已提议，请确认是否生效。'), findsNothing);
      final saved = savedPreferences();
      expect(saved, hasLength(1), reason: '不新增重复条目');
      expect(saved.single.title, '不吃辣', reason: '原条目标题不被新标题覆盖');
      expect(
        saved.single.sourceDetail,
        '对话中检测到纠错句式；${PreferenceStore.duplicateDetailNoteManual}',
        reason: '手动入口的追加句不得写成「对话中再次提到」',
      );
      expect(saved.single.sourceDetail, isNot(contains('对话中再次提到')));
      expect(tester.takeException(), isNull);
    },
  );

  // ── P1-D 工单步骤 7：「关于你」摘要屏（只读三区块 + 删除/停用复用） ──

  testWidgets(
    'P1-D: about-you lists only enabled facts and active, unexpired preferences',
    (tester) async {
      await initialize();
      seedFacts(const <PersonalMemory>[
        PersonalMemory(
          id: 'fact_shoe',
          title: '鞋码',
          content: '42 码',
          createdAt: 1000,
          updatedAt: 1000,
          enabled: true,
        ),
        PersonalMemory(
          id: 'fact_store',
          title: '常去的超市',
          content: '楼下超市',
          createdAt: 1000,
          updatedAt: 1000,
        ),
      ]);
      seedPreferences(const <UserPreference>[
        UserPreference(
          id: 'pref_spicy',
          category: PreferenceCategory.diet,
          title: '不吃辣',
          content: '做菜和点餐都不放辣椒',
          status: PreferenceStatus.active,
          source: 'manual',
          sourceDetail: '',
          createdAt: 1000,
          updatedAt: 2000,
          confirmedAt: 2000,
          confidence: 1,
        ),
        UserPreference(
          id: 'pref_wake',
          category: PreferenceCategory.schedule,
          title: '七点起床',
          content: '周末也七点起',
          status: PreferenceStatus.active,
          source: 'correction',
          sourceDetail: '对话中提到',
          createdAt: 1000,
          updatedAt: 2000,
          confirmedAt: 2000,
          confidence: 0.7,
        ),
        UserPreference(
          id: 'pref_pending',
          category: PreferenceCategory.other,
          title: '少喝奶茶',
          content: '每周最多一杯',
          status: PreferenceStatus.pending,
          source: 'correction',
          sourceDetail: '对话中提到',
          createdAt: 1000,
          updatedAt: 1000,
          confidence: 0.5,
        ),
        UserPreference(
          id: 'pref_expired',
          category: PreferenceCategory.diet,
          title: '咖啡最多两杯',
          content: '每天不超过两杯',
          status: PreferenceStatus.active,
          source: 'correction',
          sourceDetail: '对话中提到',
          createdAt: 1000,
          updatedAt: 2000,
          confirmedAt: 2000,
          confidence: 0.7,
          expiresAt: 1500,
        ),
      ]);
      await open(tester, size: const Size(390, 2400));
      await tester.tap(find.byKey(const Key('memory-view-about')));
      await tester.pumpAndSettle();

      // 切到摘要后：三区块齐全。内容较多，按本文件 open() 的约定用高视口
      //   保证三段都在构建范围内（只做内容断言，不测滚动）。
      expect(find.text('事实'), findsOneWidget);
      expect(find.text('偏好'), findsOneWidget);
      expect(find.text('本周摘要'), findsOneWidget);

      // 事实：只列 enabled=true；来源固定「你手动记录」，带创建时间。
      expect(find.text('鞋码'), findsOneWidget);
      expect(find.text('42 码'), findsOneWidget);
      expect(find.text('常去的超市'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('about-fact-fact_shoe')),
          matching: find.textContaining('来源：你手动记录 · 创建于'),
        ),
        findsOneWidget,
      );

      // 偏好：按五档分类分组，只列 active 且未过期；带来源/提议时间/生效时间。
      expect(
        find.byKey(const ValueKey<String>('about-preference-group-diet')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('about-preference-group-schedule')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('about-preference-pref_spicy')),
          matching: find.textContaining('来源：你手动记录 · 提议于'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('about-preference-pref_wake')),
          matching: find.textContaining('来源：对话纠错 · 提议于'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('about-preference-pref_wake')),
          matching: find.textContaining('生效于'),
        ),
        findsOneWidget,
      );
      // pending 与过期条目都不进入摘要。
      expect(find.text('少喝奶茶'), findsNothing);
      expect(find.text('咖啡最多两杯'), findsNothing);
      expect(find.textContaining('状态：待确认'), findsNothing);

      // 列表仍是完整管理视图：pending 与过期条目仍在原列表里（未被删除）。
      await showList(tester);
      expect(find.text('常去的超市'), findsOneWidget);
      // P1-D：过期条目归入列表末尾的「已过期」分组，先滚到可见再断言。
      await tester.scrollUntilVisible(find.textContaining('少喝奶茶'), 200);
      expect(find.textContaining('少喝奶茶'), findsOneWidget);
      await tester.scrollUntilVisible(find.textContaining('咖啡最多两杯'), 200);
      expect(find.textContaining('咖啡最多两杯'), findsOneWidget);

      // 两向切换可用：切回摘要仍只呈现 enabled / active 条目。
      await tester.tap(find.byKey(const ValueKey<String>('memory-view-about')));
      await tester.pumpAndSettle();
      expect(find.text('鞋码'), findsOneWidget);
      expect(find.text('常去的超市'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'CC-0214 两个入口在周日和周一如实标示当前周和上周摘要',
    (tester) async {
      final originalNow = coreNow;
      addTearDown(() => coreNow = originalNow);
      coreNow = () => DateTime(2026, 12, 20, 23, 59);
      await initialize();
      final generatedAt = DateTime(2026, 12, 20, 21).millisecondsSinceEpoch;
      seedWeekly(<WeeklySummary>[
        const WeeklySummary(
          weekStart: '2026-12-07',
          lines: <String>['新增待办 1 项 · 完成 0 项'],
          generatedAt: 1,
        ),
        WeeklySummary(
          weekStart: '2026-12-14',
          lines: <String>['新增待办 2 项 · 完成 1 项', '记账 3 笔 · 支出 12.30 · 收入 0.00'],
          generatedAt: generatedAt,
        ),
      ]);
      await open(tester);
      await tester.tap(find.byKey(const Key('memory-view-about')));
      await tester.pumpAndSettle();
      // 评审 T1：先钉住「当前确实是摘要屏」——列表屏有一模一样的摘要文案，
      //   不先确认屏幕归属，下面的断言无法证明摘要屏存在该区块。
      expect(find.byKey(const Key('memory-about')), findsOneWidget);
      await tester.scrollUntilVisible(find.textContaining('生成于'), 200);
      // 只读呈现最新一条：weekStart、lines、generatedAt（本地时间）。
      //   按摘要页自己的 Key 断言（区分列表屏同名区块）。
      final weekly = find.byKey(
        const ValueKey<String>('about-weekly-2026-12-14'),
      );
      expect(weekly, findsOneWidget);
      expect(
        find.descendant(of: weekly, matching: find.text('本周（2026-12-14 起）')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: weekly, matching: find.text('新增待办 2 项 · 完成 1 项')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: weekly,
          matching: find.text('记账 3 笔 · 支出 12.30 · 收入 0.00'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: weekly,
          matching: find.text('生成于 2026-12-20 21:00 · 本地规则汇总，未调用 AI'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('2026-12-07 起'), findsNothing);
      await showList(tester);
      await tester.scrollUntilVisible(find.text('本周（2026-12-14 起）'), 200);
      expect(find.text('本周（2026-12-14 起）'), findsOneWidget);
      coreNow = () => DateTime(2026, 12, 21);
      await tester.tap(find.byKey(const Key('memory-view-about')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('上周（2026-12-14 起）'), 200);
      expect(find.text('本周摘要尚未生成'), findsOneWidget);
      expect(find.text('本周（2026-12-14 起）'), findsNothing);
      await showList(tester);
      await tester.scrollUntilVisible(find.text('上周（2026-12-14 起）'), 200);
      expect(find.text('本周摘要尚未生成'), findsOneWidget);
      expect(find.text('本周（2026-12-14 起）'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'P1-D: about-you marks a failed weekly-summary read instead of zeroes',
    (tester) async {
      await initialize();
      raw.seed(StorageKeys.weeklySummaries, 'broken json');
      await open(tester);
      await tester.tap(find.byKey(const Key('memory-view-about')));
      await tester.pumpAndSettle();
      // 评审 T1：摘要屏在场 + 按摘要页独立 Key 断言读失败态。
      expect(find.byKey(const Key('memory-about')), findsOneWidget);
      await tester.scrollUntilVisible(find.textContaining('读取失败'), 200);
      expect(
        find.byKey(const ValueKey<String>('about-weekly-error')),
        findsOneWidget,
      );
      expect(find.text('本周摘要读取失败，已有内容未被覆盖。'), findsOneWidget);
      expect(find.textContaining('本周（'), findsNothing);
      expect(find.textContaining('新增待办 0 项'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'P1-D: forgetting or disabling from about-you refreshes and keeps other items',
    (tester) async {
      await initialize();
      seedFacts(const <PersonalMemory>[
        PersonalMemory(
          id: 'fact_a',
          title: '鞋码',
          content: '42 码',
          createdAt: 1000,
          updatedAt: 1000,
          enabled: true,
        ),
        PersonalMemory(
          id: 'fact_b',
          title: '常去的超市',
          content: '楼下超市',
          createdAt: 1000,
          updatedAt: 1000,
          enabled: true,
        ),
      ]);
      await open(tester);
      await tester.tap(find.byKey(const Key('memory-view-about')));
      await tester.pumpAndSettle();
      expect(find.text('鞋码'), findsOneWidget);
      expect(find.text('常去的超市'), findsOneWidget);

      // 删除复用现有强确认门（与列表侧同一标题与确认钮文案）。
      await tester.tap(
        find.byKey(const ValueKey<String>('about-fact-forget-fact_a')),
      );
      await tester.pumpAndSettle();
      expect(find.text('要忘记「鞋码」吗？'), findsOneWidget);
      await tester.tap(find.text('忘记这条记忆'));
      await tester.pumpAndSettle();
      expect(find.text('鞋码'), findsNothing);
      expect(find.text('常去的超市'), findsOneWidget);
      expect(saved().map((item) => item.id), <String>['fact_b']);

      // 停用复用 setEnabled：条目保留，摘要只列 enabled，故即时消失。
      await tester.tap(
        find.byKey(const ValueKey<String>('about-fact-disable-fact_b')),
      );
      await tester.pumpAndSettle();
      expect(find.text('常去的超市'), findsNothing);
      expect(find.text('普通对话用途已关闭。'), findsOneWidget);
      final remaining = saved().single;
      expect(remaining.id, 'fact_b');
      expect(remaining.enabled, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('CC-0258 关闭对话后保留后台回顾并可单独撤回', (tester) async {
    await initialize();
    seedFacts(const [PersonalMemory(
      id: 'independent',
      title: '平日骑车',
      content: '周中骑车通勤',
      createdAt: 1000,
      updatedAt: 1000,
      enabled: true,
      allowedUses: [MemoryUse.backgroundReview],
    )]);
    await open(tester, size: const Size(390, 1100));
    await tester.tap(find.byKey(const Key('memory-view-about')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('about-fact-disable-independent')));
    await tester.pumpAndSettle();
    expect(find.textContaining('其他用途：后台回顾'), findsOneWidget);
    final store = service.personalMemoryStore;
    expect(await store.readEnabled(), isEmpty);
    expect(await store.readEnabled(use: MemoryUse.backgroundReview), hasLength(1));
    await tester.tap(find.byKey(const Key('about-fact-edit-independent')));
    await tester.pumpAndSettle();
    final review = find.byKey(const Key('memory-use-backgroundReview'));
    await tester.ensureVisible(review);
    await tester.tap(review);
    await tester.tap(find.byKey(const Key('memory-save')));
    await tester.pumpAndSettle();
    expect(await store.readEnabled(use: MemoryUse.backgroundReview), isEmpty);
    expect(saved().single.id, 'independent');
    expect(find.text('平日骑车'), findsNothing);
  });

  testWidgets('CC-0262 关于你、列表和编辑器使用同一到期时间', (tester) async {
    await initialize();
    final originalClock = coreNow;
    addTearDown(() => coreNow = originalClock);
    final expiry = DateTime(2030, 6, 20, 9, 15);
    final epoch = expiry.millisecondsSinceEpoch;
    coreNow = () => expiry.subtract(const Duration(minutes: 1));
    seedFacts([PersonalMemory(
      id: 'timed', title: '临时安排', content: '早班乘公交',
      createdAt: 1000, updatedAt: 1000, enabled: true, expiresAt: epoch,
    )]);
    await open(tester, size: const Size(390, 1100));
    final about = find.byKey(const Key('memory-view-about'));
    await tester.tap(about);
    await tester.pumpAndSettle();
    expect(find.text('临时安排'), findsOneWidget);
    await tester.tap(find.byKey(const Key('about-fact-edit-timed')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('memory-expiry')));
    await tester.pumpAndSettle();
    expect(find.text('保留原有效期（2030-06-20 09:15）'), findsOneWidget);
    await tester.tap(find.byKey(const Key('memory-save')));
    await tester.pumpAndSettle();
    expect(saved().single.expiresAt, epoch);
    await showList(tester);
    await tester.tap(find.text('使用中'));
    await tester.pumpAndSettle();
    expect(find.text('临时安排'), findsOneWidget);
    coreNow = () => expiry;
    await tester.tap(about);
    await tester.pumpAndSettle();
    expect(find.text('临时安排'), findsNothing);
    await showList(tester);
    expect(find.text('临时安排'), findsNothing);
    await tester.tap(find.text('已过期'));
    await tester.pumpAndSettle();
    expect(find.text('临时安排'), findsOneWidget);
    expect(find.text('已过期，各项用途均已失效'), findsOneWidget);
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('memory-expiry')));
    await tester.pumpAndSettle();
    expect(find.text('已过期（2030-06-20 09:15）'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(saved().single.expiresAt, epoch);
    expect(await service.personalMemoryStore.readEnabled(at: epoch), isEmpty);
  });

  testWidgets(
    'P1-D: about-you disables and forgets preferences with the shared gates',
    (tester) async {
      await initialize();
      seedPreferences(const <UserPreference>[
        UserPreference(
          id: 'pref_a',
          category: PreferenceCategory.diet,
          title: '不吃辣',
          content: '做菜和点餐都不放辣椒',
          status: PreferenceStatus.active,
          source: 'manual',
          sourceDetail: '',
          createdAt: 1000,
          updatedAt: 2000,
          confirmedAt: 2000,
          confidence: 1,
        ),
        UserPreference(
          id: 'pref_b',
          category: PreferenceCategory.schedule,
          title: '七点起床',
          content: '周末也七点起',
          status: PreferenceStatus.active,
          source: 'manual',
          sourceDetail: '',
          createdAt: 1000,
          updatedAt: 2000,
          confirmedAt: 2000,
          confidence: 1,
        ),
      ]);
      await open(tester, size: const Size(390, 2400));
      await tester.tap(find.byKey(const Key('memory-view-about')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('memory-about')), findsOneWidget);
      expect(find.text('不吃辣'), findsOneWidget);
      expect(find.text('七点起床'), findsOneWidget);

      // 「忘记」必须走既有强确认门；确认后该条消失、他条仍在。
      await tester.tap(
        find.byKey(const ValueKey<String>('about-preference-forget-pref_a')),
      );
      await tester.pumpAndSettle();
      expect(find.text('要忘记「不吃辣」这条偏好吗？'), findsOneWidget);
      await tester.tap(find.text('忘记这条偏好'));
      await tester.pumpAndSettle();
      expect(savedPreferences().map((item) => item.id), <String>['pref_b']);
      expect(find.text('不吃辣'), findsNothing);
      expect(find.text('七点起床'), findsOneWidget, reason: '只删本条');

      // 评审 T2：摘要屏偏好行的「停用」必须接偏好层 setEnabled（不是事实层
      //   控制器），落盘 disabled、条目仍在；摘要只列 active → 该条即时消失。
      await tester.tap(
        find.byKey(const ValueKey<String>('about-preference-disable-pref_b')),
      );
      await tester.pumpAndSettle();
      expect(find.text('偏好已停用，保留在本机。'), findsOneWidget);
      final afterDisable = savedPreferences();
      expect(afterDisable.single.id, 'pref_b');
      expect(afterDisable.single.status, PreferenceStatus.disabled);
      expect(find.text('七点起床'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'P1-D: about-you excludes expired preferences but they stay in the list',
    (tester) async {
      await initialize();
      final now = DateTime.now().millisecondsSinceEpoch;
      seedPreferences(<UserPreference>[
        UserPreference(
          id: 'pref_old',
          category: PreferenceCategory.spending,
          title: '咖啡最多两杯',
          content: '每天不超过两杯',
          status: PreferenceStatus.active,
          source: 'correction',
          sourceDetail: '对话中提到',
          createdAt: now - 200000,
          updatedAt: now - 100000,
          confirmedAt: now - 100000,
          confidence: 0.7,
          expiresAt: now - 1000,
        ),
        UserPreference(
          id: 'pref_new',
          category: PreferenceCategory.places,
          title: '常去健身房',
          content: '楼下那家',
          status: PreferenceStatus.active,
          source: 'manual',
          sourceDetail: '',
          createdAt: now - 200000,
          updatedAt: now - 100000,
          confirmedAt: now - 100000,
          confidence: 1,
          expiresAt: now + 86400000,
        ),
      ]);
      await open(tester);
      await tester.tap(find.byKey(const Key('memory-view-about')));
      await tester.pumpAndSettle();
      // 读侧现算过期：已过期的不进摘要，未过期的照常列出。
      expect(find.text('常去健身房'), findsOneWidget);
      expect(find.text('咖啡最多两杯'), findsNothing);
      await showList(tester);
      // P1-D：过期条目归入列表末尾的「已过期」分组，先滚到可见再断言。
      await tester.scrollUntilVisible(find.textContaining('咖啡最多两杯'), 200);
      expect(find.textContaining('咖啡最多两杯'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  // ── P1-D 工单步骤 8：列表侧可信度标注 +「已过期」分组 ──

  testWidgets(
    'P1-D: medium-confidence rows carry a confidence note, high ones do not',
    (tester) async {
      await initialize();
      seedPreferences(const <UserPreference>[
        UserPreference(
          id: 'pref_medium',
          category: PreferenceCategory.diet,
          title: '不吃辣',
          content: '做菜和点餐都不放辣椒',
          status: PreferenceStatus.active,
          source: 'correction',
          sourceDetail: '对话中提到',
          createdAt: 1000,
          updatedAt: 2000,
          confirmedAt: 2000,
          confidence: 0.7,
        ),
        UserPreference(
          id: 'pref_high',
          category: PreferenceCategory.places,
          title: '常去健身房',
          content: '楼下那家',
          status: PreferenceStatus.active,
          source: 'manual',
          sourceDetail: '',
          createdAt: 1000,
          updatedAt: 2000,
          confirmedAt: 2000,
          confidence: 1,
        ),
      ]);
      await open(tester, size: const Size(390, 2400));
      await showList(tester);

      // 中可信度（0.7）行尾出现「可信度 0.7」小字，紧跟既有来源文案之后。
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('preference-pref_medium')),
          matching: find.textContaining('可信度 0.7'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('状态：已生效 · 来源：对话纠错'), findsOneWidget);
      // 高可信度（1.0）不标注。
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('preference-pref_high')),
          matching: find.textContaining('可信度'),
        ),
        findsNothing,
      );
      expect(find.textContaining('状态：已生效 · 来源：你手动记录'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'P1-D: an expired candidate joins the expired group (real propose → read)',
    (tester) async {
      await initialize();
      // 评审 C1：主链走真实的 propose 写盘 → 页面读盘。正常操作里能到期的是
      //   对话检测生成的 pending 候选（确认会把 expiresAt 清空）；这里用
      //   「生成时就已过去的过期时刻」等价模拟时间推进，不手工改 JSON。
      final past = DateTime.now().millisecondsSinceEpoch - 1000;
      final result = await service.preferenceStore.propose(
        category: PreferenceCategory.schedule,
        title: '以后别在我睡觉时打电话',
        content: '以后别在我睡觉时打电话',
        source: 'correction',
        sourceDetail: '对话中检测到纠错句式',
        confidence: 0.5,
        expiresAt: past,
      );
      expect(result, PreferenceProposeResult.created);
      final item = (await service.preferenceStore.loadState()).items.single;
      expect(item.status, PreferenceStatus.pending);

      await open(tester, size: const Size(390, 2400));
      await showList(tester);
      final group = find.byKey(const Key('preference-expired-group'));
      expect(group, findsOneWidget);
      // 标题行（分类 · 标题）与内容行是两处独立 Text，且本例标题 == 内容：
      //   用 textContaining 会命中 2 个 widget（评审 T6），必须按精确文本各断一条。
      expect(
        find.descendant(of: group, matching: find.text('作息 · 以后别在我睡觉时打电话')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: group, matching: find.text('以后别在我睡觉时打电话')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: group, matching: find.textContaining('状态：已过期')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: group, matching: find.textContaining('过期于')),
        findsOneWidget,
      );
      // 过期候选不再以「待确认」留在常规列表；它有「确认生效」（用户明确
      //   确认后才生效），但没有「恢复生效」——它从未生效过，谈不上恢复。
      expect(find.textContaining('状态：待确认'), findsNothing);
      expect(find.text('恢复生效'), findsNothing);
      final confirmButton = find.byKey(
        ValueKey<String>('preference-expired-confirm-${item.id}'),
      );
      expect(confirmButton, findsOneWidget);

      // 确认后按来源重算（0.7）、过期时刻清空，条目回到常规列表。
      await tester.tap(confirmButton);
      await tester.pumpAndSettle();
      expect(find.text('偏好已生效，相关对话会参考它。'), findsOneWidget);
      final confirmed = savedPreferences().single;
      expect(confirmed.status, PreferenceStatus.active);
      expect(confirmed.expiresAt, isNull);
      expect(confirmed.confidence, 0.7);
      expect(confirmed.confirmedAt, isNotNull);
      expect(find.byKey(const Key('preference-expired-group')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(ValueKey<String>('preference-${item.id}')),
          matching: find.textContaining('状态：已生效'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'P1-D: an expired candidate can be rejected from the expired group (writes cooldown)',
    (tester) async {
      await initialize();
      // 评审 C8：过期候选仍占着「待确认」名额（store 的 pendingExists 不看过期），
      //   过期组必须同时给「不用此条」口——只给「忘记」不写冷却，同内容会立刻
      //   再被提议。这里走真实 propose 写盘 → 页面读盘 → reject 的真实链。
      final past = DateTime.now().millisecondsSinceEpoch - 1000;
      final result = await service.preferenceStore.propose(
        category: PreferenceCategory.schedule,
        title: '以后别在我睡觉时打电话',
        content: '以后别在我睡觉时打电话',
        source: 'correction',
        sourceDetail: '对话中检测到纠错句式',
        confidence: 0.5,
        expiresAt: past,
      );
      expect(result, PreferenceProposeResult.created);
      final item = (await service.preferenceStore.loadState()).items.single;

      await open(tester, size: const Size(390, 2400));
      await showList(tester);
      expect(find.byKey(const Key('preference-expired-group')), findsOneWidget);
      final rejectButton = find.byKey(
        ValueKey<String>('preference-expired-reject-${item.id}'),
      );
      expect(rejectButton, findsOneWidget);

      await tester.tap(rejectButton);
      await tester.pumpAndSettle();
      expect(find.text('已放弃这条偏好提议。'), findsOneWidget);

      final read = await service.preferenceStore.loadState();
      expect(read.items, isEmpty, reason: 'reject 删除提议');
      final rejected = read.rejectedCandidates.single;
      expect(rejected.category, 'schedule');
      expect(rejected.content, '以后别在我睡觉时打电话', reason: '归一化内容 + 分类指纹');
      expect(rejected.rejectedAt, greaterThan(0));
      expect(find.byKey(const Key('preference-expired-group')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'P1-D: expired active rows join the expired group, disabled rows do not',
    (tester) async {
      await initialize();
      // 旧数据 / 外部写入防御：confirm 会清空 expiresAt（裁决 3），正常流不会
      //   产生 active + 过期；读侧仍按设计 1.3.4 把它当过期呈现。
      final now = DateTime.now().millisecondsSinceEpoch;
      seedPreferences(<UserPreference>[
        UserPreference(
          id: 'pref_expired',
          category: PreferenceCategory.spending,
          title: '咖啡最多两杯',
          content: '每天不超过两杯',
          status: PreferenceStatus.active,
          source: 'correction',
          sourceDetail: '对话中提到',
          createdAt: now - 200000,
          updatedAt: now - 100000,
          confirmedAt: now - 100000,
          confidence: 0.7,
          expiresAt: now - 1000,
        ),
        UserPreference(
          id: 'pref_disabled',
          category: PreferenceCategory.places,
          title: '常去健身房',
          content: '楼下那家',
          status: PreferenceStatus.disabled,
          source: 'manual',
          sourceDetail: '',
          createdAt: now - 200000,
          updatedAt: now - 100000,
          confirmedAt: now - 100000,
          confidence: 1,
          // 已停用条目即使带着过去的时刻也不算「已过期」（读侧按状态排除
          //   disabled，见裁决 11）。
          expiresAt: now - 1000,
        ),
      ]);
      await open(tester, size: const Size(390, 2400));
      await showList(tester);

      final group = find.byKey(const Key('preference-expired-group'));
      expect(group, findsOneWidget);
      // 过期条目归入「已过期」分组，如实标「已过期」与过期时刻。
      expect(
        find.descendant(of: group, matching: find.textContaining('咖啡最多两杯')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: group, matching: find.textContaining('状态：已过期')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: group, matching: find.textContaining('过期于')),
        findsOneWidget,
      );
      // 已停用条目留在常规列表里，按「已停用」呈现，不混进「已过期」。
      expect(
        find.descendant(of: group, matching: find.textContaining('常去健身房')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('preference-pref_disabled')),
          matching: find.textContaining('状态：已停用'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('状态：已生效'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'P1-D: reconfirm restores an expired row and clears its expiry note',
    (tester) async {
      await initialize();
      // 旧数据防御：active + expiresAt 只能来自旧信封 / 外部写入（确认会清空
      //   过期时刻）；「恢复生效」仍按设计 1.3.4 对这组数据成立。
      final now = DateTime.now().millisecondsSinceEpoch;
      seedPreferences(<UserPreference>[
        UserPreference(
          id: 'pref_expired',
          category: PreferenceCategory.spending,
          title: '咖啡最多两杯',
          content: '每天不超过两杯',
          status: PreferenceStatus.active,
          source: 'correction',
          sourceDetail: '对话中提到',
          createdAt: now - 200000,
          updatedAt: now - 100000,
          confirmedAt: now - 100000,
          confidence: 0.7,
          expiresAt: now - 1000,
          revision: 3,
        ),
      ]);
      await open(tester, size: const Size(390, 2400));
      await showList(tester);
      expect(find.byKey(const Key('preference-expired-group')), findsOneWidget);
      expect(find.textContaining('过期于'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('preference-reconfirm-pref_expired')),
      );
      await tester.pumpAndSettle();

      // 恢复后回到常规列表（已过期分组消失），过期标注消失、按「已生效」呈现。
      expect(find.text('这条偏好已恢复生效。'), findsOneWidget);
      expect(find.byKey(const Key('preference-expired-group')), findsNothing);
      expect(find.textContaining('过期于'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('preference-pref_expired')),
          matching: find.textContaining('状态：已生效'),
        ),
        findsOneWidget,
      );
      // 落盘：active、expiresAt 清空、confidence 按来源默认（correction → 0.7）、
      // revision + 1。
      final saved = savedPreferences().single;
      expect(saved.status, PreferenceStatus.active);
      expect(saved.expiresAt, isNull);
      expect(saved.confidence, 0.7);
      expect(saved.revision, 4);
      expect(saved.confirmedAt, isNotNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'P1-D: forgetting inside the expired group goes through the confirm gate',
    (tester) async {
      await initialize();
      final now = DateTime.now().millisecondsSinceEpoch;
      seedPreferences(<UserPreference>[
        UserPreference(
          id: 'pref_expired',
          category: PreferenceCategory.spending,
          title: '咖啡最多两杯',
          content: '每天不超过两杯',
          status: PreferenceStatus.active,
          source: 'correction',
          sourceDetail: '对话中提到',
          createdAt: now - 200000,
          updatedAt: now - 100000,
          confirmedAt: now - 100000,
          confidence: 0.7,
          expiresAt: now - 1000,
        ),
      ]);
      await open(tester, size: const Size(390, 2400));
      await showList(tester);
      expect(find.byKey(const Key('preference-expired-group')), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('preference-forget-pref_expired')),
      );
      await tester.pumpAndSettle();
      // 走现有强确认门（与列表侧同一标题与确认钮文案）。
      expect(find.text('要忘记「咖啡最多两杯」这条偏好吗？'), findsOneWidget);
      await tester.tap(find.text('忘记这条偏好'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('preference-pref_expired')),
        findsNothing,
      );
      expect(find.byKey(const Key('preference-expired-group')), findsNothing);
      expect(savedPreferences(), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}
