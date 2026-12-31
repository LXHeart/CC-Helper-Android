import 'dart:convert';

import 'package:cc_helper_app/agent/briefing.dart';
import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/cards.dart'
    show CardRow, CardKind, CardModule, CardField, CardPayload;
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/briefing_change.dart';
import 'package:cc_helper_app/chat/chat_archive_view_page.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/daily_briefings.dart';
import 'package:cc_helper_app/chat/widgets/briefing_card.dart';
import 'package:cc_helper_app/notify/notify_prefs.dart';
import 'package:cc_helper_app/notify/reminder_preview.dart';
import 'package:cc_helper_app/settings/briefing_preferences.dart';
import 'package:cc_helper_app/settings/briefing_settings_page.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/settings_backup.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../notify/notify_fakes.dart';
import '../support/fake_raw_store.dart';
import '../support/mocks.dart';

class _Prefs extends MemorySettingsPrefs {
  _Prefs({bool active = true})
    : super({SettingsPrefKeys.briefingEnabled: active});
  int writes = 0;
  bool fail = false;
  @override
  Future<bool> trySetString(String key, String value) async {
    writes++;
    if (fail) return false;
    return super.trySetString(key, value);
  }
}

Future<ProviderContainer> _app({
  required SettingsPrefs prefs,
  required DateTime Function() clock,
  FakeRawStore? store,
}) async {
  final raw = store ?? FakeRawStore();
  final queue = SerialWriteQueue();
  final session = StorageSession(
    StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw, queue: queue),
      queue: queue,
    ),
  );
  await session.load();
  final container = ProviderContainer(
    overrides: [
      briefingClockProvider.overrideWithValue(clock),
      storageSessionProvider.overrideWithValue(session),
      keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
      llmClientProvider.overrideWithValue(ScriptedLlmClient()),
      notifyGatewayProvider.overrideWithValue(FakeNotifyGateway()),
      notifyPrefsProvider.overrideWith((_) async => MemoryNotifyPrefs()),
      settingsPrefsProvider.overrideWith((_) async => prefs),
    ],
  );
  addTearDown(container.dispose);
  await container.read(briefingPreferencesProvider.future);
  return container;
}

BriefingConfig _config(ProviderContainer app, BriefingPeriod period) =>
    app.read(briefingPreferencesProvider).requireValue.configs[period]!;

ChatHistoryEntry _legacyReport() => ChatHistoryEntry(
  id: 'm-legacy',
  role: 'agent',
  text: BriefingCopy.guidance,
  createdAt: DateTime(2026, 12, 23, 7, 12),
  card: briefingCard(
    const Briefing(
      dateKey: '2026-12-23',
      guidance: BriefingCopy.guidance,
      items: [
        BriefingItem(title: '物品', detail: '即将到期 2 件', route: 'expiry'),
        BriefingItem(
          title: '今日记账',
          detail: '支出 12.34 · 收入 0.00 · 1 笔',
          route: 'ledger',
        ),
        BriefingItem(title: '待办', detail: '今日到期 3 项 · 已逾期 1 项', route: 'todo'),
        BriefingItem(title: '瘦了么', detail: '还没有体重记录', route: 'weight'),
        BriefingItem(title: '睡眠', detail: '读取失败', route: 'sleep'),
        BriefingItem(title: '运动', detail: '今天还没运动', route: 'habits'),
        BriefingItem(title: '本周回顾', detail: '已完成 5 项', route: 'memory'),
      ],
    ),
  ),
);

void main() {
  test('CC-0044 独立投递器并发检查两次仅追加一条早报', () async {
    final app = await _app(
      prefs: _Prefs(),
      clock: () => DateTime(2026, 12, 23, 8),
    );
    final entries = <ChatEntry>[];
    final delivery = app.read(
      Provider(
        (ref) => ChatDeliveryCoordinator(
          ref: ref,
          generation: () => 1,
          isCurrent: (n) => n == 1,
          foreground: () => true,
          hasPendingSends: () => false,
          readState: () => ChatState.empty,
          find: (id) => entries.where((e) => e.id == id).firstOrNull,
          append: entries.add,
          replace: (_) => fail('不应替换'),
          suggest: (_) {},
          observeOpen: (_) async => true,
        ),
      ),
    );
    await Future.wait([
      delivery.deliverBriefingIfNeeded(),
      delivery.deliverBriefingIfNeeded(),
    ]);
    expect(entries.single.id, 'briefing-2026-12-23-morning');
  });
  TestWidgetsFlutterBinding.ensureInitialized();
  const morning = BriefingPeriod.morning, evening = BriefingPeriod.evening;
  testWidgets('CC-0164 历史重开后逾期在六块之前，普通附加项在末尾', (tester) async {
    final card = CardPayload(
      kind: CardKind.query,
      module: CardModule.briefing,
      summary: '早报',
      statusLabel: '周三',
      fields: const [
        CardField(label: '一般', value: '月底'),
        CardField(label: '逾期', value: '一项', pinned: true),
      ],
      rows: [
        for (var i = 0; i < 6; i++)
          CardRow(title: '模块$i', tag: 'todo', value: '1 项'),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BriefingCard(card: card.historySnapshot()),
          ),
        ),
      ),
    );
    double y(String label) => tester.getTopLeft(find.text(label)).dy;
    expect(y('逾期 · 一项'), lessThan(y('模块0')));
    expect(y('模块5'), lessThan(y('一般 · 月底')));
  });

  testWidgets('CC-0170 只选无记录的笔记时到点显示空提示，重开不重发', (tester) async {
    final raw = FakeRawStore();
    final prefs = _Prefs();
    for (var run = 0; run < 2; run++) {
      final app = await _app(
        prefs: prefs,
        store: raw,
        clock: () => DateTime(2026, 12, 23, 8),
      );
      if (run == 0) {
        await app
            .read(briefingPreferencesProvider.notifier)
            .save(_config(app, morning).copyWith(enabled: ['notes']));
      }
      final controller = app.read(chatControllerProvider.notifier);
      await controller.initHistory();
      await controller.deliverBriefingIfNeeded();
      final entries = (await app.read(chatHistoryProvider).loadOlder()).entries;
      final card = entries.singleWhere((e) => e.card?.summary == '早报').card!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: BriefingCard(card: card)),
        ),
      );
      expect(find.text('所选模块暂无内容'), findsOneWidget);
    }
  });

  testWidgets('CC-0173 另一份修改不影响撤销，同份修改使旧回执失效', (tester) async {
    final app = await _app(
      prefs: _Prefs(active: false),
      clock: () => DateTime(2026, 12, 23, 6),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(container: app, child: const CcHelperApp()),
    );
    await tester.pumpAndSettle();
    app.read(chatControllerProvider.notifier).send('晚报改为 21:00，记账显示本月');
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认修改'));
    await tester.pumpAndSettle();
    final writer = app.read(briefingPreferencesProvider.notifier);
    expect(
      await writer.save(_config(app, morning).copyWith(time: '08:15')),
      isNull,
    );
    await tester.pumpAndSettle();
    expect(find.text('撤销修改'), findsOneWidget);
    expect(
      await writer.save(_config(app, evening).copyWith(time: '21:15')),
      isNull,
    );
    await tester.pumpAndSettle();
    expect(find.text('撤销修改'), findsNothing);
    expect(find.text('撤销已失效'), findsOneWidget);
  });
  test('CC-0167 偏好键类型损坏可单独恢复，旧版开关损坏不阻挡新版读取', () async {
    const key = 'cc.briefings.v1';
    SharedPreferences.setMockInitialValues({
      key: 42,
      SettingsPrefKeys.briefingEnabled: 'bad',
    });
    final prefs = SharedSettingsPrefs(await SharedPreferences.getInstance());
    final app = await _app(prefs: prefs, clock: DateTime.now);
    final initial = app.read(briefingPreferencesProvider).requireValue;
    expect(initial.needsReset(morning), isTrue);
    expect(initial.needsReset(evening), isTrue);
    final controller = app.read(briefingPreferencesProvider.notifier);
    expect(await controller.resetPeriod(evening), isNull);
    expect(
      await controller.save(_config(app, evening).copyWith(active: true)),
      isNull,
    );
    final reopened = await _app(prefs: prefs, clock: DateTime.now);
    final restored = reopened.read(briefingPreferencesProvider).requireValue;
    expect(restored.needsReset(morning), isTrue);
    expect(restored.needsReset(evening), isFalse);
    expect(restored.configs[evening]!.active, isTrue);
  });

  for (final damageUndo in [false, true]) {
    testWidgets('损坏${damageUndo ? '撤销快照' : '早报'}仅暂停受损项，晚报正常播报，支持单独修复', (
      tester,
    ) async {
      const key = 'cc.briefings.v1';
      final now = DateTime(2026, 12, 23, 22);
      final prefs = _Prefs();
      final first = await _app(prefs: prefs, clock: () => now);
      await first
          .read(briefingPreferencesProvider.notifier)
          .save(
            _config(first, evening).copyWith(time: '21:12'),
            receipt: 'last',
          );
      final data = jsonDecode(prefs.getString(key)!) as Map;
      if (damageUndo) {
        data['undo']['before']['enabled'] = 0;
      } else {
        data['morning']['time'] = '29:89';
      }
      await prefs.setString(key, jsonEncode(data));
      final app = await _app(prefs: prefs, clock: () => now);
      final config = app.read(briefingPreferencesProvider).requireValue;
      expect(config.invalidUndo, damageUndo);
      expect(config.needsReset(morning), !damageUndo);
      expect(config.due(now).map((c) => c.period), [
        if (damageUndo) morning,
        evening,
      ]);
      final chat = app.read(chatControllerProvider.notifier);
      await chat.initHistory();
      await chat.deliverBriefingIfNeeded();
      final history = await app.read(chatHistoryProvider).loadOlder();
      expect(history.entries.map((e) => e.card?.summary), contains('晚报'));
      await app
          .read(briefingPreferencesProvider.notifier)
          .save(_config(app, evening).copyWith(time: '21:15'));
      final damaged = damageUndo ? 'undo' : 'morning';
      expect(jsonDecode(prefs.getString(key)!)[damaged], data[damaged]);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: app,
          child: const MaterialApp(home: BriefingSettingsPage()),
        ),
      );
      await tester.pumpAndSettle();
      final repair = find.text(damageUndo ? '放弃损坏的撤销记录' : '重置早报');
      await tester.tap(repair);
      await tester.pumpAndSettle();
      expect(repair, findsNothing);
      final restored = await _app(prefs: prefs, clock: () => now);
      final result = restored.read(briefingPreferencesProvider).requireValue;
      expect(result.needsReset(morning), isFalse);
      expect(result.invalidUndo, isFalse);
      expect(result.configs[evening]!.time, '21:15');
      expect(result.configs[morning]!.active, damageUndo);
      expect(result.undo?.id, damageUndo ? null : 'last');
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('覆盖安装后，当天已播的旧卡原位补齐早报，重启不重算，晚报独立出现', (tester) async {
    tester.view.physicalSize = const Size(390, 1180);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final raw = FakeRawStore();
    final prefs = _Prefs();
    await prefs.setString(SettingsPrefKeys.briefingSentDate, '2026-12-23');
    var now = DateTime(2026, 12, 23, 8, 49);
    final app = await _app(prefs: prefs, clock: () => now, store: raw);
    final history = app.read(chatHistoryProvider) as PersistedChatHistorySource;
    final original = _legacyReport();
    await history.append(original);
    await history.append(
      ChatHistoryEntry(id: 'later', role: 'user', text: '下一条', createdAt: now),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(container: app, child: const CcHelperApp()),
    );
    await tester.pumpAndSettle();
    expect(find.text('今日简报 · 2026-12-23'), findsNothing);
    expect(find.text('早报'), findsOneWidget);
    expect(find.text('07:30 · 12 月 23 日'), findsOneWidget);
    expect(find.text('本周（截至昨晚）记账'), findsNothing);
    expect(find.text('今日记账'), findsNothing);
    expect(find.text('本周回顾 · 已完成 5 项'), findsOneWidget);
    expect(find.text('查看日常安排'), findsOneWidget);
    for (final tag in morning.defaults) {
      expect(find.byKey(Key('briefing-$tag')), findsNothing);
    }
    final saved = (await history.loadOlder()).entries;
    expect(saved.map((e) => e.id), [original.id, 'later']);
    expect(saved.first.createdAt, original.createdAt);
    expect(saved.first.card!.rows.map((r) => r.tag), morning.defaults);
    expect(
      saved.first.card!.fields.map((f) => f.value),
      original.card!.fields.map((f) => f.value),
    );
    expect(saved.first.memoryDerived, isTrue);
    await tester.pumpWidget(const SizedBox());
    final second = await _app(prefs: prefs, clock: () => now, store: raw);
    final chat = second.read(chatControllerProvider.notifier);
    await chat.initHistory();
    await second
        .read(briefingPreferencesProvider.notifier)
        .save(_config(second, morning).copyWith(enabled: ['notes']));
    now = DateTime(2026, 12, 23, 20, 30);
    await Future.wait([
      chat.deliverBriefingIfNeeded(),
      chat.deliverBriefingIfNeeded(),
    ]);
    final entries = (await history.loadOlder()).entries;
    expect(entries.map((e) => e.card?.summary), ['早报', null, '晚报']);
    expect(entries.first.card!.rows.map((r) => r.tag), morning.defaults);
    expect(entries.last.card!.rows.map((r) => r.tag), evening.defaults);
  });

  test('旧卡在第二页时，上滑加载按当前配置补齐，保留顺序并只更新一次', () async {
    final prefs = _Prefs();
    await prefs.setString(SettingsPrefKeys.briefingSentDate, '2026-12-23');
    final now = DateTime(2026, 12, 23, 10);
    final app = await _app(prefs: prefs, clock: () => now);
    final history = app.read(chatHistoryProvider) as PersistedChatHistorySource;
    await history.append(_legacyReport());
    for (var i = 0; i < 50; i++) {
      await history.append(
        ChatHistoryEntry(id: 'm$i', role: 'user', text: '消息', createdAt: now),
      );
    }
    await app
        .read(briefingPreferencesProvider.notifier)
        .save(
          _config(
            app,
            morning,
          ).copyWith(enabled: ['notes', 'sleep'], order: ['notes', 'sleep']),
        );
    final chat = app.read(chatControllerProvider.notifier);
    await chat.initHistory();
    await chat.deliverBriefingIfNeeded();
    expect(app.read(chatControllerProvider).entries, hasLength(50));
    await chat.loadOlder();
    final entries = (await history.loadOlder(limit: 60)).entries;
    expect(entries, hasLength(51));
    expect(entries.first.notesDerived, isTrue);
    expect(entries.first.card!.rows.map((r) => r.tag), ['notes', 'sleep']);
  });

  test('旧卡写入失败可重试，已归档的卡不会被延迟写入恢复', () async {
    final raw = FakeRawStore();
    final prefs = _Prefs();
    await prefs.setString(SettingsPrefKeys.briefingSentDate, '2026-12-23');
    final app = await _app(
      prefs: prefs,
      clock: () => DateTime(2026, 12, 23, 9),
      store: raw,
    );
    final history = app.read(chatHistoryProvider) as PersistedChatHistorySource;
    await history.append(_legacyReport());
    final chat = app.read(chatControllerProvider.notifier);
    await chat.initHistory();
    raw.failWriteKeys.add(StorageKeys.chat);
    await chat.deliverBriefingIfNeeded();
    expect((await history.loadOlder()).entries.single.card!.rows, isEmpty);
    raw.failWriteKeys.clear();
    await chat.deliverBriefingIfNeeded();
    final upgraded = (await history.loadOlder()).entries.single;
    expect(upgraded.card!.summary, '早报');
    expect(await history.upgradeBriefingOnce(upgraded), isFalse);
    await history.archiveCurrent();
    expect(await history.upgradeBriefingOnce(upgraded), isFalse);
    expect((await history.loadOlder()).entries, isEmpty);
  });

  testWidgets('往期和归档简报按原快照显示彩色卡片，读取失败和附加信息保留', (tester) async {
    tester.view.physicalSize = const Size(360, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = await _app(
      prefs: _Prefs(),
      clock: () => DateTime(2026, 12, 24, 6),
    );
    final history = app.read(chatHistoryProvider) as PersistedChatHistorySource;
    await history.append(_legacyReport());
    void checkCard() {
      expect(find.byType(BriefingCard), findsOneWidget);
      expect(find.text('已汇总'), findsNothing);
      expect(find.text('支出 12.34'), findsOneWidget);
      expect(find.text('今日到期 3 项'), findsOneWidget);
      expect(find.text('读取失败'), findsOneWidget);
      expect(find.text('本周回顾 · 已完成 5 项'), findsOneWidget);
      expect(find.text('查看日常安排'), findsOneWidget);
      for (final tag in [
        'todo',
        'sleep',
        'ledger',
        'items',
        'weight',
        'habits',
      ]) {
        expect(find.byKey(Key('briefing-$tag')), findsOneWidget);
      }
    }

    await tester.pumpWidget(
      UncontrolledProviderScope(container: app, child: const CcHelperApp()),
    );
    await tester.pumpAndSettle();
    checkCard();
    final summary = await history.archiveCurrent();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: app,
        child: MaterialApp(home: ChatArchiveViewPage(summary: summary!)),
      ),
    );
    await tester.pumpAndSettle();
    checkCard();
    expect((await history.loadArchive(summary.id)).single.card!.rows, isEmpty);
  });

  test('旧开关迁移、两份分开、只保留一项、失败保留上次值、冷启撤销与版本冲突', () async {
    final prefs = _Prefs(active: false);
    final app = await _app(prefs: prefs, clock: DateTime.now);
    final controller = app.read(briefingPreferencesProvider.notifier);
    final settings = app.read(briefingPreferencesProvider).requireValue;
    expect(settings.next(DateTime.now()), isNull);
    expect(_config(app, morning).time, '07:30');
    expect(_config(app, evening).time, '20:30');
    expect(_config(app, evening).visible, [
      'todo',
      'schedule',
      'habits',
      'sleep',
    ]);
    for (final text in ['早报改为 24:00', '早报记账改为今天', '早报晚报都停用', '早报去掉待办睡眠习惯日程']) {
      expect(() => BriefingChange.parse(text, settings), throwsFormatException);
    }
    final proposal = BriefingChange.parse('早报只显示提醒和待办', settings);
    expect(proposal.after.visible, ['reminders', 'todo']);
    expect(prefs.writes, 0);
    prefs.fail = true;
    expect(await controller.save(proposal.after), contains('失败'));
    expect(_config(app, morning).version, 0);
    prefs.fail = false;
    expect(await controller.save(proposal.after, receipt: 'a'), isNull);
    expect(await controller.save(proposal.after), contains('已变化'));
    expect(
      await controller.save(_config(app, evening).copyWith(active: true)),
      isNull,
    );
    final second = await _app(prefs: prefs, clock: DateTime.now);
    expect(_config(second, morning).visible, ['reminders', 'todo']);
    final writer = second.read(briefingPreferencesProvider.notifier);
    expect(await writer.undo('a'), isNull);
    expect(_config(second, morning).visible, morning.defaults);
    expect(_config(second, evening).active, isTrue);
    expect(await writer.undo('a'), isNotNull);
    await writer.save(
      _config(second, morning).copyWith(active: true),
      receipt: 'b',
    );
    await writer.save(_config(second, morning).copyWith(time: '06:00'));
    expect(await writer.undo('b'), contains('核对'));
    expect(_config(second, morning).time, '06:00');
  });

  test('简报按片段组合提议，普通待办不被配置入口拦截，歧义请求零写入', () async {
    final prefs = _Prefs();
    final app = await _app(prefs: prefs, clock: DateTime.now);
    final settings = app.read(briefingPreferencesProvider).requireValue;
    final mixed = BriefingChange.parse('早报去掉待办，加上记账', settings);
    expect(mixed.after.visible, ['schedule', 'habits', 'sleep', 'ledger']);
    expect(mixed.after.active, isTrue);
    final off = BriefingChange.parse('关闭早报，今天没有待办', settings);
    expect(off.after.active, isFalse);
    expect(off.after.visible, morning.defaults);
    expect(BriefingChange.matches('早报审核这件事明天提醒我'), isFalse);
    expect(BriefingChange.matches('早报审核进度如何？'), isFalse);
    expect(BriefingChange.matches('早报播报时间改为 08:45'), isTrue);
    expect(
      BriefingChange.parse('早报播报时间改为 08:45', settings).after.time,
      '08:45',
    );
    for (final invalid in [
      '早报去掉待办，今天没有日程就改到08:30',
      '早报只看日程，只看记账',
      '早报去掉待办，加上待办',
      '早报记账本周，记账本月',
      '关闭早报，开启',
      '早报去掉待办，加上未知内容',
      '早报去掉待办加上记账',
      '早报改成 07:45 或 08:20',
    ]) {
      expect(
        () => BriefingChange.parse(invalid, settings),
        throwsFormatException,
      );
    }
    expect(prefs.writes, 0);
  });

  testWidgets('设置跨午夜预览按新日期统计，排序修改后仍显示当天待办', (tester) async {
    var now = DateTime(2026, 12, 30, 23, 59, 58);
    final app = await _app(prefs: _Prefs(), clock: () => now);
    final todo = app.read(toolServicesProvider).todoCommands!;
    expect((await todo.add(title: '昨天完成', dueISO: '2026-12-30')).ok, isTrue);
    expect((await todo.add(title: '今天完成', dueISO: '2026-12-31')).ok, isTrue);
    tester.view.physicalSize = const Size(430, 1850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: app,
        child: const MaterialApp(home: BriefingSettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    String date() =>
        tester.widget<BriefingCard>(find.byType(BriefingCard)).card.statusLabel;
    expect(date(), contains('12 月 30 日'));
    expect(find.textContaining('昨天完成'), findsOneWidget);
    now = DateTime(2026, 12, 31);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(date(), contains('12 月 31 日'));
    await tester.tap(find.byTooltip('上移日程'));
    await tester.pumpAndSettle();
    expect(find.textContaining('今天完成'), findsOneWidget);
    expect(find.textContaining('昨天完成'), findsNothing);
    expect(_config(app, morning).visible.first, 'schedule');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('设置、对话及备份导入均允许全部九项，预览不截断', (tester) async {
    final prefs = _Prefs();
    final app = await _app(prefs: prefs, clock: DateTime.now);
    final draft = BriefingChange.parse(
      '早报只显示待办、日程、物品到期、记账、习惯、体重、睡眠、笔记、提醒',
      app.read(briefingPreferencesProvider).requireValue,
    );
    expect(draft.after.visible, briefingLabels.keys);
    tester.view.physicalSize = const Size(430, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: app,
        child: const MaterialApp(home: BriefingSettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    for (final key in briefingLabels.keys.where(
      (k) => !morning.defaults.contains(k),
    )) {
      final row = find.byKey(ValueKey('briefing-option-$key'));
      await tester.tap(find.descendant(of: row, matching: find.byType(Switch)));
      await tester.pumpAndSettle();
    }
    final enabled = _config(app, morning).visible;
    expect(enabled, hasLength(9));
    expect(
      tester
          .widget<BriefingCard>(find.byType(BriefingCard))
          .card
          .rows
          .map((r) => r.tag),
      enabled,
    );
    const key = 'cc.briefings.v1';
    final transfer = SettingsBackup.forTransfer({
      'version': 1,
      'values': {key: prefs.getString(key)!},
    })!;
    final restored = await _app(
      prefs: MemorySettingsPrefs(
        Map<String, Object>.from(transfer['values'] as Map<String, dynamic>),
      ),
      clock: DateTime.now,
    );
    expect(_config(restored, morning).visible, enabled);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('早报启用记账后只提醒一次到期订阅，重读后可进入预算与订阅，不自动入账', (tester) async {
    final app = await _app(
      prefs: _Prefs(),
      clock: () => DateTime(2026, 12, 23, 8),
    );
    await app
        .read(briefingPreferencesProvider.notifier)
        .save(_config(app, morning).copyWith(enabled: ['ledger']));
    final services = app.read(toolServicesProvider);
    final added = await services.ledgerBudgetCommands!.addSubscription(
      name: '视频会员',
      amountCents: 2500,
      dayOfMonth: 1,
      startMonthKey: '2026-12',
    );
    expect(added.ok, isTrue, reason: added.reason);
    final chat = app.read(chatControllerProvider.notifier);
    await chat.initHistory();
    await chat.deliverBriefingIfNeeded();
    await chat.deliverBriefingIfNeeded();
    final history = await app.read(chatHistoryProvider).loadOlder();
    final bills = history.entries
        .expand((entry) => entry.card?.fields ?? const [])
        .where((field) => field.label == '待确认账单');
    expect(bills, hasLength(1));
    expect(bills.single.value, contains('待确认 1 笔 · 合计 25.00 元'));
    expect(bills.single.value, contains('确认入账'));
    expect(bills.single.route, 'ledger');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BriefingCard(
            card: history.entries
                .firstWhere((e) => e.card?.summary == '早报')
                .card!,
          ),
        ),
        routes: {'/budget': (_) => const Text('预算与订阅')},
      ),
    );
    await tester.tap(find.textContaining('待确认账单'));
    await tester.pumpAndSettle();
    expect(find.text('预算与订阅'), findsOneWidget);
    expect(await services.ledger.list(), isEmpty);
  });

  test('周一和月初的早报允许空区间，晚报按分合计并排除未来日期', () async {
    final app = await _app(prefs: _Prefs(), clock: DateTime.now);
    final services = app.read(toolServicesProvider);
    for (final (day, amount) in [
      ('2027-01-31', 900),
      ('2027-02-01', 105),
      ('2027-02-02', 251),
      ('2027-02-03', 1100),
    ]) {
      await services.ledger.add(
        LedgerRecord(
          id: day,
          amountCents: amount,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: day,
        ),
      );
    }
    Future<String?> amount(int day, BriefingPeriod period, String range) async {
      final builder = DailyBriefings(
        services,
        DateTime(2027, 2, day, 21),
        loadReminderPreviewInputs,
      );
      final card = await builder.build(
        BriefingConfig(period, enabled: ['ledger'], range: range),
      );
      return card.rows.single.value;
    }

    for (final range in ['本周', '本月']) {
      expect(await amount(1, morning, range), '¥0.00');
      expect(await amount(2, morning, range), '¥1.05');
      expect(await amount(2, evening, range), '¥3.56');
    }
    expect(await amount(2, evening, '今日'), '¥2.51');
  });

  test('单域读取失败保留其他内容，未选择的域不读', () async {
    final raw = FakeRawStore();
    final app = await _app(prefs: _Prefs(), clock: DateTime.now, store: raw);
    final services = app.read(toolServicesProvider);
    raw.readLog.clear();
    raw.failReadKeys.add(StorageKeys.notes);
    final card =
        await DailyBriefings(
          services,
          DateTime(2026, 12, 23),
          loadReminderPreviewInputs,
        ).build(
          BriefingConfig(
            morning,
            enabled: ['notes', 'todo'],
            order: ['notes', 'todo'],
          ),
        );
    expect(card.rows.map((row) => row.value), ['读取失败', '暂无待办']);
    expect(raw.readLog, contains(StorageKeys.notes));
    expect(raw.readLog, isNot(contains(StorageKeys.habits)));
    expect(raw.readLog, isNot(contains(StorageKeys.sleep)));
  });

  test('零点仅检查新的一天，关闭早报后到晚报时间才触发', () async {
    final app = await _app(prefs: _Prefs(), clock: DateTime.now);
    final notifier = app.read(briefingPreferencesProvider.notifier);
    await notifier.save(_config(app, morning).copyWith(time: '00:00'));
    final midnight = DateTime(2027);
    final prefs = app.read(briefingPreferencesProvider).requireValue;
    expect(prefs.next(DateTime(2026, 12, 31, 23, 59)), midnight);
    expect(prefs.due(midnight).single.period, morning);
    await notifier.save(_config(app, morning).copyWith(active: false));
    final disabled = app.read(briefingPreferencesProvider).requireValue;
    expect(disabled.due(midnight), isEmpty);
    expect(disabled.next(midnight), DateTime(2027, 1, 1, 20, 30));
  });

  testWidgets('老配置展示全部九项，色块和底部按钮打开对应清单', (tester) async {
    tester.view.physicalSize = const Size(360, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = await _app(prefs: _Prefs(), clock: DateTime.now);
    final legacy = BriefingConfig(morning, enabled: briefingLabels.keys);
    expect(legacy.enabled, hasLength(9));
    expect(legacy.visible, [
      'todo',
      'schedule',
      'habits',
      'sleep',
      'items',
      'ledger',
      'weight',
      'notes',
      'reminders',
    ]);
    final card = await DailyBriefings(
      app.read(toolServicesProvider),
      DateTime(2026, 12, 23),
      loadReminderPreviewInputs,
    ).build(legacy);
    expect(card.rows, hasLength(9));
    // 用有内容的快照遍历各模块入口，空项过滤单独由空库用例断言。
    final populated = card.historySnapshot().copyWith(
      rows: [
        for (final row in card.rows)
          CardRow(
            title: row.title,
            tag: row.tag,
            value: '1 条记录',
            payload: row.payload,
          ),
      ],
    );
    final navigator = GlobalKey<NavigatorState>();
    const paths = {
      'todo': '/records/todo',
      'ledger': '/records/ledger',
      'notes': '/records/notes',
      'sleep': '/records/sleep',
      'items': '/records/expiry',
      'habits': '/records/habits',
      'schedule': '/records/schedule',
      'weight': '/records/weight',
      'reminders': '/today',
    };
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: Scaffold(body: BriefingCard(card: populated)),
        routes: {for (final path in paths.values) path: (_) => Text(path)},
      ),
    );
    await tester.pumpAndSettle();
    for (final path in paths.entries.where(
      (e) => legacy.visible.contains(e.key),
    )) {
      await tester.tap(find.byKey(Key('briefing-${path.key}')));
      await tester.pumpAndSettle();
      expect(find.text(path.value), findsOneWidget);
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('查看日常安排'));
    await tester.pumpAndSettle();
    expect(find.text('/today'), findsOneWidget);
  });

  test('补报只取当天，按时刻排序，历史写失败可重试，重启后快照和去重键仍有效', () async {
    final raw = FakeRawStore();
    final prefs = _Prefs();
    var now = DateTime(2026, 12, 23, 7, 29);
    final app = await _app(prefs: prefs, clock: () => now, store: raw);
    final chat = app.read(chatControllerProvider.notifier);
    final prefsController = app.read(briefingPreferencesProvider.notifier);
    await chat.deliverBriefingIfNeeded();
    expect(app.read(chatControllerProvider).entries, isEmpty);
    await prefsController.save(_config(app, evening).copyWith(time: '07:30'));
    now = DateTime(2026, 12, 23, 7, 30);
    raw.failWriteKeys.add(StorageKeys.chat);
    await chat.deliverBriefingIfNeeded();
    expect(app.read(chatControllerProvider).entries, isEmpty);
    expect(prefs.getString(SettingsPrefKeys.briefingSentDate), isNull);
    raw.failWriteKeys.clear();
    await Future.wait([
      chat.deliverBriefingIfNeeded(),
      chat.deliverBriefingIfNeeded(),
    ]);
    final entries = app.read(chatControllerProvider).entries;
    expect(entries.map((e) => e.card?.summary), ['早报', '晚报']);
    expect(
      entries.first.card!.rows.map((r) => r.value),
      isNot(contains('读取失败')),
    );
    await prefsController.save(
      _config(app, evening).copyWith(time: '06:50', enabled: ['notes']),
    );
    final second = await _app(prefs: prefs, clock: () => now, store: raw);
    final fresh = second.read(chatControllerProvider.notifier);
    await fresh.initHistory();
    await fresh.deliverBriefingIfNeeded();
    final history = second.read(chatControllerProvider).entries;
    expect(history, hasLength(2));
    expect(history.last.card!.rows.map((r) => r.tag), evening.defaults);
    now = DateTime(2026, 12, 27, 21);
    await fresh.deliverBriefingIfNeeded();
    expect(
      second.read(chatControllerProvider).entries.map((e) => e.card?.summary),
      ['早报', '晚报', '晚报', '早报'],
    );
    expect(
      second.read(chatControllerProvider).entries[2].card!.rows.single.tag,
      'notes',
    );
    final third = await _app(prefs: _Prefs(), clock: () => now, store: raw);
    await third.read(chatControllerProvider.notifier).deliverBriefingIfNeeded();
    expect(
      (await third.read(chatHistoryProvider).loadOlder()).entries,
      hasLength(4),
    );
  });

  testWidgets('对话提议取消不写、重复确认一次生效，重启后撤销', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final raw = FakeRawStore();
    final prefs = _Prefs(active: false);
    Future<ProviderContainer> open() async {
      final app = await _app(
        prefs: prefs,
        clock: () => DateTime(2026, 12, 23, 6),
        store: raw,
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(container: app, child: const CcHelperApp()),
      );
      await tester.pumpAndSettle();
      return app;
    }

    final app = await open();
    final controller = app.read(chatControllerProvider.notifier);
    controller.send('早报只显示待办和提醒');
    await tester.pumpAndSettle();
    expect(find.text('待办、提醒'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(prefs.writes, 0);
    controller.send('晚报改为 21:00，记账显示本月');
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认修改'));
    await tester.tap(find.text('确认修改'));
    await tester.pumpAndSettle();
    expect(prefs.writes, 1);
    expect(_config(app, evening).time, '21:00');
    expect(_config(app, evening).range, '本月');
    await tester.pumpWidget(const SizedBox());
    final second = await open();
    await tester.tap(find.text('撤销修改'));
    await tester.pumpAndSettle();
    expect(_config(second, evening).time, '20:30');
    expect(_config(second, evening).range, '今日');
  });

  testWidgets('前台到点播报，后台暂停计时，恢复后只补发当日晚报', (tester) async {
    tester.view.physicalSize = const Size(390, 1350);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var now = DateTime(2026, 12, 23, 7, 29, 59);
    final app = await _app(prefs: _Prefs(), clock: () => now);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: app, child: const CcHelperApp()),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BriefingCard), findsNothing);
    now = DateTime(2026, 12, 23, 7, 30);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(
      app
          .read(chatControllerProvider)
          .entries
          .where((e) => e.card?.summary == '早报'),
      hasLength(1),
    );
    expect(find.byType(BriefingCard), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    now = DateTime(2026, 12, 23, 21);
    await tester.pump(const Duration(hours: 14));
    expect(
      app
          .read(chatControllerProvider)
          .entries
          .where((e) => e.card?.summary == '晚报'),
      isEmpty,
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(
      app
          .read(chatControllerProvider)
          .entries
          .where((e) => e.card?.summary == '晚报'),
      hasLength(1),
    );
  });

  testWidgets('设置页小屏大字下预览、调整顺序并分别停用', (tester) async {
    tester.view.physicalSize = const Size(320, 950);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = await _app(prefs: _Prefs(), clock: DateTime.now);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: app,
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: const MediaQuery(
            data: MediaQueryData(
              size: Size(320, 950),
              textScaler: TextScaler.linear(1.5),
            ),
            child: BriefingSettingsPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('07:30 · 预览'), findsOneWidget);
    final move = find.byTooltip('上移睡眠');
    await tester.scrollUntilVisible(
      move,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(move);
    await tester.pumpAndSettle();
    expect(_config(app, morning).visible[2], 'sleep');
    await tester.scrollUntilVisible(
      find.text('晚报'),
      -250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ChoiceChip).last);
    await tester.pumpAndSettle();
    expect(find.text('20:30 · 预览'), findsOneWidget);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(_config(app, evening).active, isFalse);
    expect(_config(app, morning).active, isTrue);
  });
}
