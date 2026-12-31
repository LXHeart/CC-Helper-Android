import 'dart:convert';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/memory/memory_policy.dart';
import 'package:cc_helper_app/notify/notification_service.dart';
import 'package:cc_helper_app/notify/notify_prefs.dart';
import 'package:cc_helper_app/notify/proactive_review.dart';
import 'package:cc_helper_app/notify/review_evidence.dart';
import 'package:cc_helper_app/notify/review_runtime.dart';
import 'package:cc_helper_app/settings/background_budget.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/background_budget_ledger.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/outreach_state.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show Size, AppLifecycleState, Navigator, MaterialPageRoute, Scaffold, Text;
import 'package:cc_helper_app/chat/chat_page.dart';

import '../notify/notify_fakes.dart';
import '../support/review_models.dart';
import '../support/fake_raw_store.dart';
import '../support/mocks.dart';

const _question = '要是周末出门只拍一种颜色，你会选什么？';

void main() {
  late FakeRawStore raw;
  late ProviderContainer container;
  late MemorySettingsPrefs prefs;
  late ProactiveReview review;
  late BackgroundBudgetConfig config;
  late DateTime time;
  late bool useWallClock;
  late ScriptedLlmClient llm;
  late String id;

  Future<void> setup({
    bool wish = false,
    bool shift = false,
    bool invitation = false,
    bool progress = false,
    List<List<LlmEvent>>? responses,
  }) async {
    NotificationInbox.instance.reset();
    addTearDown(NotificationInbox.instance.reset);
    raw = FakeRawStore();
    final queue = SerialWriteQueue();
    final session = StorageSession(
      StorageService(
        rawStore: raw,
        queue: queue,
        todoStore: TodoStore(rawStore: raw, queue: queue),
      ),
    );
    await session.load();
    prefs = MemorySettingsPrefs();
    useWallClock = false;
    final today = DateTime.now();
    time = invitation || progress
        ? DateTime(today.year, today.month, today.day, 11)
        : DateTime(2027, 1, 9, 11);
    final model = await selectReviewModels(prefs);
    config = BackgroundBudgetConfig(
      enabled: true,
      modelAssignment: model.assignment,
      endpointId: model.endpoint,
      confirmedAt: time,
      reviewMode: ReviewMode.notify,
      monthlyTokenLimit: 2000,
      dailyThoughtLimit: 1,
    );
    await writeBackgroundBudget(prefs, config);
    if (shift) {
      await OutreachState(raw).edit(
        (box) => box.addAll({
          'reviewHistory': true,
          'reviewShifts': true,
          'emotionChat': true,
        }),
      );
      final history = PersistedChatHistorySource(rawStore: raw);
      for (final (i, text) in ['我很期待云海画册', '云海画册一直没等到反馈'].indexed) {
        await history.append(
          ChatHistoryEntry(
            id: 'authored-$i',
            role: 'user',
            text: text,
            createdAt: time.subtract(Duration(hours: 24 - 23 * i)),
          ),
        );
      }
    }
    if (wish) {
      await session.service.personalMemoryStore.save(
        title: '心愿',
        content: '想带爸妈去云南',
        enabled: true,
        allowedUses: [MemoryUse.backgroundReview, MemoryUse.proactiveChat],
      );
      await OutreachState(raw).edit((box) => box['wishChat'] = true);
    }
    if (progress) {
      await OutreachState(raw)
          .edit((b) => b.addAll({'progressChat': true, 'reviewNotes': true}));
      final ms = time.subtract(const Duration(hours: 1)).millisecondsSinceEpoch;
      await session.service.notesStore.mutate(
        (_) => [
          Note(
            id: 'progress',
            body: '小鹭工具终于上线了，还在等第一条反馈。底薪两万元。',
            source: 'manual',
            createdAt: ms,
            updatedAt: ms,
          ),
        ],
      );
    }
    if (invitation) {
      await OutreachState(raw)
          .edit((b) => b.addAll({'progressChat': true, 'reviewHistory': true}));
      final history = PersistedChatHistorySource(rawStore: raw);
      for (final (i, text) in [
        '我把做了一个月的萤火工具发到了群里，只写了一句「大家试试看」，等了一晚上没人回复。',
        '这句邀请语有改进建议的话，之后可以告诉我。',
        '晚安',
      ].indexed) {
        await history.append(
          ChatHistoryEntry(
            id: 'source-$i',
            role: 'user',
            text: text,
            createdAt: DateTime(time.year, time.month, time.day - 1, 11, i),
          ),
        );
      }
      expect(
        await ReviewEvidence.invitationRevision(
          raw,
          await OutreachState(raw).read(),
          time,
        ),
        isNotNull,
        reason: (await history.loadOlder()).entries
            .map((e) => (e.text, e.createdAt))
            .toList()
            .toString(),
      );
    }
    DateTime reviewClock() => useWallClock ? DateTime.now() : time;
    review = ProactiveReview(raw, () async => prefs, now: reviewClock);
    llm = ScriptedLlmClient(
      responses:
          responses ??
          const [
            [TextDelta('傍晚的蓝很适合拍照。'), Done()],
          ],
    );
    container = ProviderContainer(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        proactiveReviewProvider.overrideWithValue(review),
        if (invitation || wish || progress || shift)
          briefingClockProvider.overrideWithValue(reviewClock),
        settingsPrefsProvider.overrideWith((_) async => prefs),
        keyStoreProvider.overrideWithValue(FakeKeyStore('fixture')),
        llmClientProvider.overrideWithValue(llm),
        notifyGatewayProvider.overrideWithValue(FakeNotifyGateway()),
        notifyPrefsProvider.overrideWith((_) async => MemoryNotifyPrefs()),
      ],
    );
    addTearDown(container.dispose);
    expect(
      await review.run(
        version: config.reviewVersion!,
        prepare: (_, _) async =>
            (prompt, limit) async => (
              text: shift || wish || invitation || progress ? 'ASK' : _question,
              input: 50,
              output: 20,
            ),
        notify: (item) async {
          id = item.id;
          return ReviewSubmission.submitted;
        },
        foreground: () => false,
      ),
      ReviewResult.saved,
    );
  }

  Future<void> flush() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    await (container.read(
      chatHistoryProvider,
    ) as PersistedChatHistorySource).writesDone;
  }

  test('P3 Q3 刚发出的否认不应先删掉关心上下文，重开后仍停用旧依据', () async {
    await setup(shift: true);
    final controller = container.read(chatControllerProvider.notifier);
    await controller.initHistory();
    await controller.deliverReviewIfNeeded();
    expect(
      container.read(chatControllerProvider).entries.last.text,
      shiftQuestion,
    );
    container.read(connectivityProvider.notifier).reportKeyConfigured();
    controller.send('猜错了，我刚才在忙');
    await flush();
    expect(
      container.read(chatControllerProvider).entries.last.text,
      contains('理解错了'),
    );
    final controls = await OutreachState(raw).read();
    expect(controls['careStoppedAt'], time.millisecondsSinceEpoch);
    expect(
      await ReviewEvidence.recentEmotionShift(raw, controls, time),
      isNull,
    );
    expect(llm.callCount, 0);
  });

  test('陪伴和复盘分开，复盘失败后重试仍只发本轮材料且不执行工具', () async {
    await setup(
      responses: const [
        [Fail(HttpOther(503))],
        [
          TextDelta('可以再补上超时后的取舍。'),
          ToolCallStart(callId: 'n', toolId: 'notes.add'),
          ToolCallArgsDelta(callId: 'n', argsDelta: '{}'),
          ToolCallEnd(callId: 'n'),
          Done(),
        ],
        [TextDelta('聊聊摄影吧。'), Done()],
      ],
    );
    final controller = container.read(chatControllerProvider.notifier);
    await controller.initHistory();
    container.read(connectivityProvider.notifier).reportKeyConfigured();
    ChatState state() => container.read(chatControllerProvider);
    final db = container.read(storageSessionProvider).service;
    await db.personalMemoryStore.save(
      title: '队列',
      content: '不能出现在复盘中的记忆',
      enabled: true,
    );
    final savedAt = time.millisecondsSinceEpoch;
    await db.notesStore.mutate(
      (_) => [
        Note(
          id: 'n',
          body: '不能出现在复盘中的笔记',
          source: 'manual',
          createdAt: savedAt,
          updatedAt: savedAt,
        ),
      ],
    );
    controller.send('我就想吐槽，别劝我');
    await flush();
    expect(state().entries.last.text, contains('我在听'));
    controller.send('现在帮我看看哪里没答好：面试安排在今天下午。');
    await flush();
    expect(state().entries.last.text, contains('把当时的题目和你的回答贴一下'));
    expect(llm.callCount, 0);
    const answer = '题目：怎么处理队列超时？\n回答：不知道。';
    controller.send(answer);
    await flush();
    final turn = state().entries.singleWhere((e) => e.text == answer);
    expect(turn.status.name, 'failed');
    expect(llm.callCount, 1);
    controller.retry(turn.id);
    await flush();
    expect(llm.callCount, 2);
    for (final request in llm.requests) {
      expect(request.tools, isEmpty);
      expect(request.messages.map((e) => e.role), ['system', 'user']);
      expect(request.messages.first.content, contains('面试复盘'));
      expect(request.messages.last.content, answer);
    }
    expect(state().entries.last.text, '可以再补上超时后的取舍。');
    expect(state().entries.every((e) => e.card == null), isTrue);
    expect((await db.notesStore.loadState()).notes, hasLength(1));
    controller.send('我们聊聊摄影吧');
    await flush();
    expect(llm.callCount, 3);
    expect(llm.requests.last.tools, isNotEmpty);
    expect(state().entries.last.text, '聊聊摄影吧。');
    expect((await db.preferenceStore.readEnabled()), isEmpty);
  });

  test('P1 上线分享、明天再聊和改短公告分开处理', () async {
    await setup(
      responses: const [
        [TextDelta('小鹭工具上线，欢迎试用。'), Done()],
      ],
    );
    final controller = container.read(chatControllerProvider.notifier);
    await controller.initHistory();
    container.read(connectivityProvider.notifier).reportKeyConfigured();
    ChatState state() => container.read(chatControllerProvider);
    controller.send('我的小鹭工具上线了，太开心了！');
    await flush();
    expect(state().entries.last.text, contains('恭喜'));
    controller.send('我的小鹭工具上线了，明天再说。');
    await flush();
    expect(state().entries.last.text, contains('明天你想聊时'));
    final inbox =
        jsonDecode(raw.disk[ProactiveReview.inboxKey]! as String) as Map;
    final paused = DateTime.fromMillisecondsSinceEpoch(inbox['pause'] as int);
    expect(
      paused,
      DateTime(
        time.year,
        time.month,
        time.day + 1,
        config.quietEnd ~/ 60,
        config.quietEnd % 60,
      ),
    );
    controller.send('我只想把公告改短');
    await flush();
    expect(state().entries.last.text, contains('把公告原文发给我'));
    expect(llm.callCount, 0);
    const text = '公告原文：我们很高兴宣布小鹭工具正式上线，欢迎大家来试用。';
    controller.send(text);
    await flush();
    final request = llm.requests.single;
    expect(request.tools, isEmpty);
    expect(request.messages, hasLength(2));
    expect(request.messages.first.content, contains('精简稿'));
    expect(request.messages.last.content, text);
    expect(state().entries.last.text, '小鹭工具上线，欢迎试用。');
  });

  testWidgets('冷启动通知与回前台同时到达，只展示同一句并定位，重复点击不入账', (tester) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await setup();
    final response = NotificationResponse(
      notificationResponseType: NotificationResponseType.selectedNotification,
      payload: '$reviewPayloadPrefix$id',
    );
    NotificationInbox.instance.push(response);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const CcHelperApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text(_question), findsOneWidget);
    NotificationInbox.instance.push(response);
    await tester.pumpAndSettle();
    expect(container.read(alertFocusProvider), id);
    await tester.pump(const Duration(seconds: 3));
    expect(
      container
          .read(chatControllerProvider)
          .entries
          .where((entry) => entry.id == id),
      hasLength(1),
    );
    expect(llm.callCount, 0);
    final usage = await BackgroundBudgetLedger(
      raw,
      () async => config,
      now: () => time,
    ).usage();
    expect((usage.today, usage.usedTokens), (1, 70));
  });

  testWidgets('应用停在其他页面，解锁恢复后定位通知对应的来信', (tester) async {
    await setup();
    final inbox = raw.disk[ProactiveReview.inboxKey]!;
    await raw.remove(ProactiveReview.inboxKey);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const CcHelperApp(),
      ),
    );
    await tester.pumpAndSettle();
    final nav = Navigator.of(tester.element(find.byType(ChatPage)));
    nav.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('其他页面')),
      ),
    );
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    raw.seed(ProactiveReview.inboxKey, inbox);
    NotificationInbox.instance.push(
      NotificationResponse(
        notificationResponseType: NotificationResponseType.selectedNotification,
        payload: '$reviewPayloadPrefix$id',
      ),
    );
    await tester.pump();
    expect(find.text('其他页面'), findsOneWidget);
    expect(
      container.read(chatControllerProvider).entries.any((e) => e.id == id),
      isFalse,
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(container.read(alertFocusProvider), id);
    expect(find.text('其他页面'), findsNothing);
    expect(
      container
          .read(chatControllerProvider)
          .entries
          .where((e) => e.id == id)
          .single
          .text,
      _question,
    );
    expect(find.text(_question), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  test('手动打开保留草稿，写失败不丢原件，重启不会出现两次', () async {
    await setup();
    final controller = container.read(chatControllerProvider.notifier);
    await controller.initHistory();
    controller.setDraft('还没发的内容');
    raw.failWriteKeys.add(StorageKeys.chat);
    await controller.deliverReviewIfNeeded();
    expect(container.read(chatControllerProvider).entries, isEmpty);
    raw.failWriteKeys.clear();
    await Future.wait([
      controller.deliverReviewIfNeeded(),
      controller.handleNotificationPayload('$reviewPayloadPrefix$id'),
    ]);
    final state = container.read(chatControllerProvider);
    expect(state.draft, '还没发的内容');
    expect(state.entries.single.text, _question);
    expect(state.entries.single.createdAt, time);
    container.invalidate(chatControllerProvider);
    final again = container.read(chatControllerProvider.notifier);
    await again.initHistory();
    await again.handleNotificationPayload('$reviewPayloadPrefix$id');
    expect(container.read(chatControllerProvider).entries.single.id, id);
    expect(container.read(alertFocusProvider), id);
    expect(llm.callCount, 0);
  });

  test('G5 打开的本机笔记出处随来源删除而移除，普通回复不回放出处', () async {
    await setup(progress: true);
    final controller = container.read(chatControllerProvider.notifier);
    await controller.initHistory();
    await controller.deliverReviewIfNeeded();
    ChatState state() => container.read(chatControllerProvider);
    expect(state().entries.last.text, progressReviewQuestion);
    container.read(connectivityProvider.notifier).reportKeyConfigured();
    controller.send('为什么问');
    await flush();
    final card = state().entries.last;
    await controller.chooseLocal(card.id, '查看出处');
    expect(state().entries.last.text, contains('小鹭工具终于上线了'));
    expect(state().entries.last.text, isNot(contains('两万元')));
    expect(llm.callCount, 0);
    final db = container.read(storageSessionProvider).service;
    expect((await db.notesStore.mutate((_) => []))['ok'], isTrue);
    expect(state().entries.where((e) => e.localAnswer != null), isEmpty);
    controller.send('我们聊聊摄影吧');
    await flush();
    expect(llm.callCount, 1);
    expect(
      llm.requests.single.messages.map((m) => m.content).join('\n'),
      isNot(contains('小鹭工具')),
    );
  });

  for (final accept in [true, false]) {
    test('U1 确认心愿后再答复路线提议 $accept', () async {
      await setup(wish: true);
      final controller = container.read(chatControllerProvider.notifier);
      await controller.initHistory();
      await controller.deliverReviewIfNeeded();
      ChatState state() => container.read(chatControllerProvider);
      expect(state().entries.last.text, wishQuestion);
      container.read(connectivityProvider.notifier).reportKeyConfigured();

      controller.send('好啊');
      await flush();
      expect(state().entries.last.text, contains('要我帮你先拟'));
      expect(state().entries.any((e) => e.text.contains('第 1 天')), isFalse);

      controller.send(accept ? '好啊' : '先不用');
      await flush();
      expect(state().entries.last.text, contains(accept ? '第 5 天' : '先不处理'));
      expect(llm.callCount, 0);
      final db = container.read(storageSessionProvider).service;
      expect((await db.scheduleStore.loadState()).events, isEmpty);
      expect((await db.todoStore.loadState()).tasks, isEmpty);
      final history =
          (await container.read(chatHistoryProvider).loadOlder()).entries;
      expect(history.any((e) => e.text.contains('第 1 天')), isFalse);
    });
  }

  for (final accept in [true, false]) {
    test('U4 下一轮明确答复在本机处理 $accept', () async {
      await setup(invitation: true);
      final controller = container.read(chatControllerProvider.notifier);
      await controller.initHistory();
      await controller.deliverReviewIfNeeded();
      expect(
        container.read(chatControllerProvider).entries.last.text,
        invitationReviewQuestion,
      );
      container.read(connectivityProvider.notifier).reportKeyConfigured();
      final reply = accept ? '帮我改一句' : '以后再说';
      useWallClock = true;
      controller.send(reply);
      await flush();
      expect(
        container.read(chatControllerProvider).entries.last.text,
        contains(accept ? '哪一步最容易卡住' : '先不改这句'),
      );
      expect(llm.callCount, 0);
      final history =
          (await container.read(chatHistoryProvider).loadOlder()).entries;
      expect(history.where((entry) => entry.text == reply), hasLength(1));
      expect(history.any((entry) => entry.text.contains('哪一步最容易卡住')), isFalse);
      expect(
        await ReviewEvidence.invitationRevision(
          raw,
          await OutreachState(raw).read(),
          DateTime.now(),
        ),
        isNull,
      );
      final usage = await BackgroundBudgetLedger(
        raw,
        () async => config,
        now: () => time,
      ).usage();
      expect(usage.today, 1);
    });
  }

  for (final revoke in [true, false]) {
    test('U4 邀请语撤权或换话题后不改写 $revoke', () async {
      await setup(invitation: true);
      final controller = container.read(chatControllerProvider.notifier);
      await controller.initHistory();
      await controller.deliverReviewIfNeeded();
      container.read(connectivityProvider.notifier).reportKeyConfigured();
      useWallClock = true;
      if (revoke) {
        await OutreachState(raw).edit((b) => b['reviewHistory'] = false);
      } else {
        controller.send('我们聊聊摄影吧');
        await flush();
      }
      controller.send('帮我改一句');
      await flush();
      final entries = container.read(chatControllerProvider).entries;
      expect(entries.any((e) => e.text.contains('哪一步最容易卡住')), isFalse);
      expect(entries.where((e) => e.id == id), isEmpty);
      expect(llm.callCount, revoke ? 1 : 2);
    });
  }

  test('R4 页面已有来信，撤权后旧通知不能聚焦或从历史恢复', () async {
    await setup(wish: true);
    final controller = container.read(chatControllerProvider.notifier);
    await controller.initHistory();
    await controller.deliverReviewIfNeeded();
    expect(container.read(chatControllerProvider).entries.single.id, id);
    await OutreachState(raw).edit((box) => box['wishChat'] = false);
    await controller.handleNotificationPayload('$reviewPayloadPrefix$id');
    expect(container.read(alertFocusProvider), isNull);
    expect(container.read(chatControllerProvider).entries, isEmpty);
    expect(await review.observe(id), isFalse);
    final source = container.read(chatHistoryProvider);
    expect((await source.loadOlder()).entries, isEmpty);
  });

  test('R4 后台撤权，回前台或直接接话均移除原来信', () async {
    for (final resume in [true, false]) {
      await setup(wish: true);
      final controller = container.read(chatControllerProvider.notifier);
      await controller.initHistory();
      await controller.deliverReviewIfNeeded();
      expect(container.read(chatControllerProvider).entries.single.id, id);
      controller.briefingForeground = false;
      await OutreachState(raw).edit((box) => box['wishChat'] = false);
      controller.briefingForeground = true;
      if (resume) {
        await controller.onAppResumed();
      } else {
        container.read(connectivityProvider.notifier).reportKeyConfigured();
        controller.send('想啊');
        await flush();
        expect(llm.callCount, 1);
      }
      expect(
        container.read(chatControllerProvider).entries.any((e) => e.id == id),
        isFalse,
      );
      final source = container.read(chatHistoryProvider);
      expect(
        (await source.loadOlder()).entries.any((e) => e.id == id),
        isFalse,
      );
    }
  });

  testWidgets('对话页点选确认一次，取消后任务不再生效', (tester) async {
    tester.view.physicalSize = const Size(360, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await setup();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const CcHelperApp(),
      ),
    );
    await tester.pumpAndSettle();
    final tasks = container
        .read(storageSessionProvider)
        .service
        .scheduledTaskStore;
    container.read(chatControllerProvider.notifier).send('明天下午四点半问我面试结果');
    await tester.pumpAndSettle();
    expect((await tasks.loadState()).tasks, isEmpty);
    await tester.ensureVisible(find.text('确认约好'));
    await tester.tap(find.text('确认约好'));
    await tester.pumpAndSettle();
    expect((await tasks.loadState()).tasks.single.isActive, true);
    expect(find.text('确认约好'), findsNothing);
    await tester.ensureVisible(find.text('取消这次约定'));
    await tester.tap(find.text('取消这次约定'));
    await tester.pumpAndSettle();
    expect((await tasks.loadState()).tasks.single.isActive, false);
    expect(llm.callCount, 0);
  });

  test('临时卡仅本机渲染，确认才创建约定，普通聊天请求不回放卡片', () async {
    await setup();
    final controller = container.read(chatControllerProvider.notifier);
    await controller.initHistory();
    container.read(connectivityProvider.notifier).reportKeyConfigured();
    controller.send('明天下午四点半问我面试结果');
    await flush();
    final card = container.read(chatControllerProvider).entries.last;
    expect(card.localAnswer?.actions.keys, contains('确认约好'));
    expect(llm.callCount, 0);
    final tasks = container
        .read(storageSessionProvider)
        .service
        .scheduledTaskStore;
    expect((await tasks.loadState()).tasks, isEmpty);
    await controller.chooseLocal(card.id, '确认约好');
    await controller.chooseLocal(card.id, '确认约好');
    expect((await tasks.loadState()).tasks, hasLength(1));
    controller.send('蓝色');
    await flush();
    expect(
      llm.requests.single.messages.map((m) => m.content).join(),
      isNot(contains('我看不到邮箱')),
    );
    expect(raw.disk[StorageKeys.chat], isNot(contains('确认约好')));
  });

  test('后台已用尽，正常回复仍带来信上下文，晚安暂停写入本机', () async {
    await setup();
    final controller = container.read(chatControllerProvider.notifier);
    await controller.initHistory();
    await controller.deliverReviewIfNeeded();
    container.read(connectivityProvider.notifier).reportKeyConfigured();
    controller.send('蓝色');
    await flush();
    expect(
      llm.requests.single.messages.map((m) => m.content),
      contains(_question),
    );
    expect(llm.received, ['蓝色']);
    time = DateTime(2027, 1, 9, 21, 30);
    controller.send('晚安');
    await flush();
    expect(llm.received, ['蓝色', '晚安']);
    expect(raw.disk[ProactiveReview.inboxKey], contains('pause'));
    expect(raw.disk[ProactiveReview.inboxKey], isNot(contains('晚安')));
    expect(
      (await BackgroundBudgetLedger(
        raw,
        () async => config,
        now: () => time,
      ).usage()).today,
      1,
    );
  });

  test('关闭后点旧载荷、伪造其他条目编号，不生成或聚焦无关对话', () async {
    await setup();
    final controller = container.read(chatControllerProvider.notifier);
    await controller.initHistory();
    await writeBackgroundBudget(prefs, config.disabled());
    await controller.handleNotificationPayload('$reviewPayloadPrefix$id');
    await controller.handleNotificationPayload(
      '${reviewPayloadPrefix}briefing-2027-01-09-morning',
    );
    expect(container.read(chatControllerProvider).entries, isEmpty);
    expect(container.read(alertFocusProvider), isNull);
    expect(raw.disk[ProactiveReview.inboxKey], isNot(contains(_question)));
  });
}
