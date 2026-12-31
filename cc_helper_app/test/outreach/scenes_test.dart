import 'dart:convert';
import 'dart:io' show ProcessInfo;

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/commands/todo_commands.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/scheduled_task/scheduled_task.dart';
import 'package:cc_helper_app/memory/memory_policy.dart';
import 'package:cc_helper_app/notify/proactive_review.dart';
import 'package:cc_helper_app/notify/outreach_runtime.dart';
import 'package:cc_helper_app/notify/review_evidence.dart';
import 'package:cc_helper_app/notify/review_experiences.dart';
import 'package:cc_helper_app/notify/scheduled_task_engine.dart';
import 'package:cc_helper_app/outreach/conversation.dart';
import 'package:cc_helper_app/outreach/notices.dart';
import 'package:cc_helper_app/outreach/planning.dart';
import 'package:cc_helper_app/settings/background_budget.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/data_ops.dart';
import 'package:cc_helper_app/settings/key_store.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/memory_raw_store.dart';
import 'package:cc_helper_app/storage/outreach_state.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/storage/storage_session.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_secure_secret_store.dart';
import '../support/fake_raw_store.dart';

void main() {
  late StorageService db;
  late FakeRawStore raw;
  late DateTime time;
  late LocalConversation cc;
  late OutreachState state;
  late List<Suggestion> posted;
  late List<String> cancelled;
  late bool available;
  DateTime clock() => time;
  setUp(() async {
    time = DateTime(2027, 1, 8, 12, 10);
    raw = FakeRawStore();
    final queue = SerialWriteQueue();
    db = StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw, queue: queue),
      queue: queue,
    );
    await db.load();
    await raw.write(
      StorageKeys.main,
      jsonEncode({'notify': true, 'dnd': false}),
    );
    cc = LocalConversation(db, now: clock);
    state = cc.state;
    await state.edit(
      (b) => b.addAll({
        'calendar': true,
        'todos': true,
        'history': true,
        'clues': true,
      }),
    );
    posted = [];
    cancelled = [];
    available = true;
  });
  Future<String> task(
    String title, {
    String day = '2027-01-08',
    String note = '',
    bool permit = false,
    bool ordinary = false,
  }) async {
    final result = await TodoCommands(db.todoStore)
        .add(title: title, dueISO: day, note: note, dueTime: '17:00');
    expect(result.ok, true, reason: result.reason);
    final row = (result.data as Map)['task'] as Map;
    final id = row['id'] as String;
    if (permit) {
      await state.edit((b) {
        (b['items'] ??= <String, dynamic>{})[id] = {
          'created': row['createdAt'],
          'mention': true,
          'notify': true,
          'ordinary': ordinary,
        };
      });
    }
    return id;
  }

  Future<void> event(
    String id,
    String start,
    String end, {
    String? link,
    String title = '评审会',
    String day = '2027-01-08',
    String note = '',
    bool reminder = true,
  }) async {
    final r = await db.scheduleStore.mutate(
      (rows) => [
        ...rows,
        ScheduleEvent(
          id: id,
          title: title,
          note: note,
          startDate: day,
          endDate: day,
          startTime: start,
          endTime: end,
          source: link == null ? 'manual' : 'plan',
          linkedTodoId: link,
          createdAt: 1,
          updatedAt: 1,
          reminder: reminder ? const {'mode': 'atDeadline'} : null,
        ),
      ],
    );
    expect(r['ok'], true);
  }

  Future<void> conflict() async {
    final id = await task('写材料');
    await event('meeting', '14:00', '15:00');
    await event('plan', '14:30', '15:00', link: id, title: '写材料');
  }

  Future<LocalAnswer> say(String text) async =>
      (await cc.respond(text, 'entry-id'))!;
  Future<LocalAnswer> tap(LocalAnswer a, String label) async {
    expect(a.actions.keys, contains(label), reason: a.text);
    return cc.choose(a, label);
  }

  Future<void> scan({bool fail = false}) => NoticeEngine(db, now: clock).scan(
    prefs: MemorySettingsPrefs(),
    available: () async => available,
    cancel: (key) async => cancelled.add(key),
    post: (s, remaining) async {
      if (fail) return false;
      posted.add(s);
      return true;
    },
  );
  Future<String> registration({
    bool ordinary = true,
    String suffix = '',
    bool permit = true,
  }) => task(
    '借投影仪',
    day: '2027-01-11',
    note: '借用说明：2027-01-08 16:00 前登记，逾期无法借用$suffix',
    permit: permit,
    ordinary: ordinary,
  );

  for (final permission in ['notifications', 'calendar', 'enabled']) {
    test('CC-0288 $permission 撤权不依赖待办或日程来源', () async {
      await tap(await say('今天下午四点半问我面试结果'), '确认约好');
      final explicitReminder = (await db.scheduledTaskStore.loadState())
          .tasks
          .single
          .toMap();
      await registration();
      await scan();
      final notice = posted.single;
      await state.edit((box) => box[permission] = false);
      raw.failReadKeys.addAll([StorageKeys.todo, StorageKeys.schedule]);
      raw.readLog.clear();
      await scan();
      expect(cancelled, [notice.id]);
      expect(raw.readLog, isNot(contains(StorageKeys.todo)));
      expect(raw.readLog, isNot(contains(StorageKeys.schedule)));
      expect((await state.read())['retired'], contains(notice.id));
      expect(
        (await db.scheduledTaskStore.loadState()).tasks.single.toMap(),
        explicitReminder,
      );
    });
  }
  test('CC-0307 日程写失败时原时段不参与分析，恢复后由同步自动擦除', () async {
    final study = ScheduleEvent(
      id: 'study',
      title: '英语学习',
      note: '',
      source: 'confirmedStudy',
      startDate: '2027-01-06',
      endDate: '2027-01-06',
      startTime: '20:00',
      endTime: '20:30',
      createdAt: 1,
      updatedAt: 1,
    );
    expect((await db.scheduleStore.mutate((_) => [study]))['ok'], true);
    expect(
      (await db.scheduleStore.mutate(
        (events) => [
          events.single.copyWith(startTime: '21:00', endTime: '21:30'),
        ],
      ))['ok'],
      true,
    );
    expect((await PlanView.read(db, time)).evidence, hasLength(1));
    await state.edit(
      (box) => box.addAll({
        'history': false,
        OutreachState.historyCleanupPending: true,
      }),
    );
    raw.failWriteKeys.add(StorageKeys.schedule);
    await syncSuggestions(db);
    final waiting = await db.scheduleStore.loadState();
    expect(waiting.events.single.originalStart, '2027-01-06 20:00');
    expect((await PlanView.read(db, time)).evidence, isEmpty);
    expect((await state.read())[OutreachState.historyCleanupPending], isTrue);
    raw.failWriteKeys.clear();
    await syncSuggestions(db);
    expect(
      (await db.scheduleStore.loadState()).events.single.originalStart,
      isNull,
    );
    expect((await state.read())[OutreachState.historyCleanupPending], isNull);
  });

  test('通知标识在有符号整数回绕时仍是十六位十六进制', () {
    for (var i = 0; i < 1500; i++) {
      expect(stamp(i), matches(RegExp(r'^[0-9a-f]{16}$')));
    }
  });
  test('AL1 通知只在首场开始前 15 至 120 分钟，端点可发', () async {
    await conflict();
    for (final (hour, minute, push) in [
      (11, 59, false),
      (12, 0, true),
      (13, 45, true),
      (13, 46, false),
    ]) {
      time = DateTime(2027, 1, 8, hour, minute);
      final items = await cc.notices.candidates(await PlanView.read(db, time));
      expect(items.single.push, push);
    }
  });
  test('AL2 两场重要会议可提前协调，过午夜后同一冲突不重发', () async {
    const note = '本人必须参加，需要协调';
    await event('甲', '09:00', '10:00', day: '2027-01-09', note: note);
    await event(
      '乙',
      '09:30',
      '10:00',
      day: '2027-01-09',
      note: note,
      title: '项目会',
    );
    await scan();
    expect(posted.single.important, true);
    time = DateTime(2027, 1, 9, 8);
    await scan();
    expect(posted, hasLength(1));
    final a = (await cc.open(key: posted.single.id))!;
    expect(a.text, contains('30 分钟'));
  });
  test('AL3 上下文补齐面试、相同约定不重建、结束后不再问', () async {
    await say('想知道面试结果');
    final ask = await say('周五下午三点，如果还没消息提醒我问问');
    expect(ask.text, contains('15:00'));
    await tap(ask, '确认约好');
    final again = await tap(await say('今天下午三点问我面试结果'), '确认约好');
    expect(again.text, contains('不重复'));
    await tap(again, '取消这次约定');
    expect(
      (await db.scheduledTaskStore.loadState()).tasks.single.isActive,
      false,
    );
  });
  test('AL4 随口提及不创建待办，临时内容不在后台控制键中', () async {
    await say('周六去露营，帐篷还在老周那儿');
    expect(raw.disk[OutreachState.cluesKey], contains('老周'));
    expect(raw.disk[OutreachState.key], isNot(contains('老周')));
    expect(await cc.respond('今晚去老周家拿相机', 's'), isNull);
    expect((await db.todoStore.loadState()).tasks, isEmpty);
  });
  test('临时计划改期不能突破三十天，无日期的弱关联随时间减弱', () async {
    await say('12天后去露营，帐篷还在老周那儿');
    final created = time;
    time = plusDays(time, 1);
    await say('露营改到40天后');
    expect(
      (await state.read())['trip']['until'],
      created.add(const Duration(days: 30)).millisecondsSinceEpoch,
    );
    await say('最近想换把椅子');
    time = plusDays(time, 6);
    expect(await cc.respond('周末想去家具城逛逛', 'q'), isNull);
    expect((await say('我要去店里试坐，有什么要留意的？')).text, contains('双脚'));
    await say('已经买了');
    expect((await state.read())['chair'], isNull);
    time = created.add(const Duration(days: 30));
    expect((await state.read())['trip'], isNull);
  });
  test('AL5 AL6 否认后收住，想去不等于授权列问题', () async {
    final denial = await cc.respond('我没失落，刚才在忙', 's', review: careQuestion);
    expect(denial!.actions, isEmpty);
    await state.edit((b) => b['wishChat'] = true);
    final item = await db.personalMemoryStore.save(
      title: '心愿',
      content: '想带爸妈去云南',
      allowedUses: [MemoryUse.proactiveChat, MemoryUse.backgroundReview],
    );
    final revision = memoryReviewRevision(item, 'wish');
    final wish = (await cc.respond(
      '想啊',
      's',
      review: wishQuestion,
      reviewSource: revision,
    ))!;
    expect(wish.text, isNot(contains('预算')));
    expect((await tap(wish, '先不用')).actions, isEmpty);
    final accepted = (await cc.respond(
      '还想',
      's',
      review: wishQuestion,
      reviewSource: revision,
    ))!;
    expect((await tap(accepted, '列几个问题')).text, contains('预算'));
    expect((await db.todoStore.loadState()).tasks, isEmpty);
    await say('以后别问我日程了');
    expect((await state.read())['dailyChat'], false);
  });
  test('AM11 只记录忙时明确肯定，恢复闲聊不改额度或日程', () async {
    await conflict();
    await say('今天好忙');
    await say('帮我找空档很有用');
    await say('忙时调日程很有帮助');
    await say('以后我忙的时候别主动找我闲聊');
    expect((await state.read())['noBusyChat'], true);
    await say('忙时恢复闲聊');
    final b = await state.read();
    expect(b['noBusyChat'], false);
    expect(b['scheduleThanks'], 2);
    expect(b['normal'], isNull);
    expect((await db.scheduleStore.loadState()).events.last.startTime, '14:30');
  });
  test('AN 小事没有日程冲突时仍保留首层入口并可展开', () async {
    await registration();
    await task('周报', permit: true);
    final answer = await say('今天好忙');
    expect(answer.text, contains('小事'));
    expect(answer.actions.keys.single, contains('展开'));
    final expanded = await tap(answer, answer.actions.keys.single);
    expect(expanded.text, contains('周报'));
  });
  test('AN10 AN11 直接列提纲还能回到原方案，变更后只去掉无效事项，换话题后好不执行', () async {
    await conflict();
    await registration();
    final id = await task('周报', permit: true);
    await say('今天好忙');
    await say('好');
    final answer = await say('帮我列周报提纲');
    expect(answer.text, contains('周报提纲'));
    final plan = await tap(answer, '回到日程');
    expect(plan.actions, contains('确认调整'));
    final items = await tap(plan, '另外 2 件小事 · 展开');
    await state.edit((b) => (b['items'] as Map).remove(id));
    final fresh = (await cc.refresh(items))!;
    expect(fresh.text, isNot(contains('周报')));
    expect(fresh.text, contains('投影仪'));
    expect(await cc.respond('换个话题', 's'), isNull);
    expect((await say('好')).text, contains('哪一项'));
  });
  test('事务建议独立保持夜间安静，已有约定前后十五分钟让路', () async {
    await registration();
    time = DateTime(2027, 1, 8, 7, 59);
    await scan();
    expect(posted, isEmpty);
    await tap(await say('今天上午八点15问我面试结果'), '确认约好');
    time = DateTime(2027, 1, 8, 8);
    await scan();
    expect(posted, isEmpty);
    time = DateTime(2027, 1, 8, 8, 31);
    await scan();
    expect(posted, hasLength(1));
  });
  test('AO2 AO10 旧登记说明仅改标题不会变成新要求，时区未确认静默', () async {
    final id = await registration();
    final row = (await db.todoStore.loadState()).tasks.single;
    await state.edit(
      (b) => b['items'][id]['baseline'] = registrationVersion(
        row['note'] as String,
      ),
    );
    await db.todoStore.mutate(
      (tasks) => [
        {...tasks.single, 'title': '借用投影仪'},
      ],
    );
    await scan();
    expect(posted, isEmpty);
    await state.edit((b) {
      b['items'][id].remove('baseline');
      b['items'][id]['zone'] = 999;
    });
    await scan();
    expect(posted, isEmpty);
  });
  for (final remove in [false, true]) {
    test('CC-0286 首条${remove ? '删除' : '过期'}后保留第二项，最后一项失效才撤组', () async {
      final first = await registration(suffix: '，本人必须到场协调');
      final second = await task(
        '借相机',
        day: '2027-01-11',
        permit: true,
        note: '借用说明：2027-01-08 17:00 前登记，逾期无法借用，本人必须到场协调',
      );
      await state.edit((box) {
        for (final id in [first, second]) {
          box['items'][id]['critical'] = true;
        }
      });
      await scan();
      final notice = posted.single;
      expect(notice.until, 17 * 60);
      if (remove) {
        expect((await TodoCommands(db.todoStore).delete(first)).ok, isTrue);
      } else {
        time = DateTime(2027, 1, 8, 16);
      }
      await scan();
      expect(cancelled, isEmpty);
      expect((await cc.open(key: notice.id))!.text, contains('相机'));
      time = DateTime(2027, 1, 8, 17);
      await scan();
      expect(cancelled, [notice.id]);
      expect(posted, hasLength(1));
      expect(await cc.open(key: notice.id), isNull);
    });
  }
  test('CC-0309 同段 300 场分组，稀疏无冲突，撤权不回显', () async {
    for (final dense in [true, false]) {
      final events = [
        for (var i = 0; i < 300; i++)
          ScheduleEvent(
            id: 'id$i',
            title: '会议$i',
            startDate: '2027-01-08',
            endDate: '2027-01-08',
            startTime: clockText(800 + (dense ? 0 : i * 2)),
            endTime: clockText(dense ? 860 : 801 + i * 2),
            source: 'manual',
            createdAt: 1,
            updatedAt: 1,
          ),
      ];
      final v = await PlanView.read(db, time, current: events);
      final timer = Stopwatch()..start();
      final found = v.conflicts;
      debugPrint(
        'CC-0309 dense=$dense ${timer.elapsedMicroseconds}us maxRss=${ProcessInfo.maxRss}',
      );
      expect(found, hasLength(dense ? 1 : 0));
      if (dense) {
        expect(
          found.single.members.map((e) => e.id).toSet(),
          events.map((e) => e.id).toSet(),
        );
        expect(found.single.overlap, 60);
      }
    }
    await state.edit((b) => b['calendar'] = false);
    expect((await PlanView.read(db, time)).conflicts, isEmpty);
  });
  test('CC-0309 多场冲突按页查看，撤权后不能翻页', () async {
    for (var i = 0; i < 12; i++) {
      await event('m$i', '14:00', '15:00', title: '会议$i', note: '本人必须参加，需要协调');
    }
    await scan();
    final answer = (await cc.open(key: posted.single.id))!;
    final page = await tap(answer, '查看安排');
    expect(page.text.split('\n'), hasLength(11));
    final next = await tap(page, '下一页');
    expect(next.text.split('\n'), hasLength(3));
    await state.edit((b) => b['calendar'] = false);
    expect((await tap(next, '上一页')).text, contains('失效'));
  });
  test('CC-0309 固定场次错开和相邻，重要场次在混排中保留提醒资格', () async {
    const note = '本人必须参加，需要协调';
    await event('a', '14:00', '14:40', note: note);
    await event('b', '14:20', '15:00', note: note);
    await event('c', '14:30', '15:30', reminder: false);
    await event('d', '14:40', '15:00');
    await event('adjacent', '15:30', '16:00', note: note);
    final view = await PlanView.read(db, time);
    final groups = {
      for (final c in view.conflicts)
        c.members.map((e) => e.id).join(''): (c.overlap, c.notificationEnabled),
    };
    expect(groups, {'ab': (20, true), 'abc': (10, false), 'bcd': (20, false)});
    final notices = await cc.notices.candidates(view, forNotification: true);
    expect(notices.where((s) => s.push).single.important, isTrue);
  });

  test('CC-0309 可分别调整各场计划，早场进入 15 分钟内仍保留另一场提醒', () async {
    final first = await task('第一项');
    final second = await task('第二项');
    await event('early', '12:15', '14:30');
    await event('fixed', '14:00', '14:40');
    await event('first', '14:00', '14:30', link: first, title: '第一项');
    await event('second', '14:25', '14:55', link: second, title: '第二项');
    final view = await PlanView.read(db, time);
    final plans = {
      for (final c in view.conflicts)
        if (c.plan != null) c.plan!.id: c,
    };
    expect(plans.keys, unorderedEquals(['first', 'second']));
    expect(plans['first']!.id, isNot(plans['second']!.id));
    expect(plans['first']!.reminderMinutes, [12 * 60 + 15, 14 * 60]);
    expect(
      (await cc.notices.candidates(
        view,
        forNotification: true,
      )).where((s) => s.push).map((s) => s.id),
      containsAll(plans.values.map((c) => c.id)),
    );
  });
  test('CC-0289 同名周会分开判断，同来源重复读取只计算一次', () async {
    await event('部门1', '14:00', '15:00');
    await event('部门2', '14:00', '15:00');
    final view = await PlanView.read(db, time);
    expect(view.conflicts.single.overlap, 60);
    final repeated = await PlanView.read(
      db,
      time,
      current: [...view.events, ...view.events],
    );
    expect(repeated.conflicts.single.id, view.conflicts.single.id);
  });
  for (final repeat in ['daily', 'weekly', 'none']) {
    test('CC-0292 避让 $repeat 场次，离开时间窗才投递', () async {
      await registration();
      final reminder = ScheduledTaskRecord.newTask(
        title: '午间提醒',
        nowMs: time.subtract(const Duration(hours: 2)).millisecondsSinceEpoch,
        trigger: ScheduledTaskTrigger(
          repeat: repeat,
          time: '12:10',
          weekday: repeat == 'weekly' ? time.weekday : null,
          onceDate: repeat == 'none' ? dayOf(time) : null,
        ),
      );
      await db.scheduledTaskStore.mutate((_) => [reminder]);
      await scan();
      time = DateTime(2027, 1, 8, 12, 25);
      await scan();
      expect(posted, isEmpty);
      time = DateTime(2027, 1, 8, 12, 26);
      await scan();
      expect(posted, hasLength(1));
    });
  }
  test('CC-0292 跨午夜和已消费、暂停的场次', () {
    final task = ScheduledTaskRecord.newTask(
      title: '午夜提醒',
      nowMs: time.millisecondsSinceEpoch,
      trigger: const ScheduledTaskTrigger(repeat: 'daily', time: '00:05'),
    );
    final before = DateTime(2027, 1, 8, 23, 50);
    expect(nearExplicitReminder(task, before), isTrue);
    expect(
      nearExplicitReminder(
        task.copyWith(status: scheduledTaskStatusPaused),
        before,
      ),
      isFalse,
    );
    final point = DateTime(2027, 1, 9, 0, 5);
    expect(
      nearExplicitReminder(
        task.copyWith(consumedThrough: point.millisecondsSinceEpoch),
        point,
      ),
      isFalse,
    );
  });
  Future<void> recentNotices({
    String status = 'submitted',
    bool legacy = false,
  }) => state.edit((box) {
    box['noticeDay'] = '2027-01-07';
    box['normal'] = 2;
    final attempts = <Map<String, Object>>[];
    final dates = <String, String>{};
    final groups = <String, String>{};
    for (final d in [6, 7]) {
      for (final hour in [10, 15]) {
        final at = DateTime(2027, 1, d, hour);
        final id = 'notice-$d-$hour';
        dates[id] = dayOf(at);
        groups[id] = id;
        attempts.add({
          'id': id,
          'at': at.millisecondsSinceEpoch,
          'status': status,
        });
      }
    }
    box['sent'] = {for (final id in dates.keys) id: 'preview'};
    box['sentDays'] = dates;
    box['groups'] = groups;
    if (!legacy) box['noticeAttempts'] = attempts;
  });

  test('CC-0294 停用一个月后重建扫描器，清理投递账并保留明确跟进', () async {
    await recentNotices();
    await state.edit((box) => box['notifications'] = false);
    await scan();
    expect((await state.read())['retired'], isNotEmpty);
    time = DateTime(2027, 2, 8, 12);
    await tap(await say('今天下午四点半问我面试结果'), '确认约好');
    final before = (await db.scheduledTaskStore.loadState()).tasks.single;
    await scan();
    final box = await OutreachState(raw, now: clock).read();
    for (final key in [
      'sent',
      'sentDays',
      'retired',
      'groups',
      'noticeAttempts',
    ]) {
      expect(box[key], isEmpty, reason: key);
    }
    expect(
      (await db.scheduledTaskStore.loadState()).tasks.single.id,
      before.id,
    );
    expect(posted, isEmpty);
  });

  for (final legacy in [false, true]) {
    test('CC-0293 连续两天密集投递后普通建议先留在应用内，临近截止可发 legacy=$legacy', () async {
      await registration();
      await recentNotices(legacy: legacy);
      await scan();
      expect(posted, isEmpty);
      expect((await state.read())['normal'], 0);
      final view = await PlanView.read(db, time, forNotices: true);
      expect(
        (await cc.notices.candidates(view)).single.detail,
        contains('投影仪'),
      );
      time = DateTime(2027, 1, 8, 15, 30);
      await scan();
      expect(posted.single.important, isFalse);
      expect((await state.read())['normal'], 1);
    });
  }

  Future<void> lastWritingSlot() async {
    final id = await task('写材料');
    await event('meeting', '14:00', '17:00');
    await event('plan', '14:30', '15:00', link: id, title: '写材料');
    await recentNotices();
  }

  test('CC-0293 AD2 密集历史下仍能在最后一个完整空档前提醒，只扣普通次数', () async {
    await lastWritingSlot();
    time = DateTime(2027, 1, 8, 13, 25);
    await scan();
    await scan();
    expect(posted, hasLength(1));
    expect(posted.single.important, isFalse);
    expect(posted.single.until, 13 * 60 + 30);
    final box = await state.read();
    expect(box['normal'], 1);
    expect(box['extra'], 0);
    final offer = await cc.open(key: posted.single.id);
    expect((await tap(offer!, '看看空档')).text, contains('13:30–14:00'));
    time = DateTime(2027, 1, 8, 13, 30);
    expect(await cc.open(key: posted.single.id), isNull);
    await scan();
    expect(cancelled, contains(posted.single.id));
    expect(posted, hasLength(1));
    expect(
      (await cc.notices.candidates(await PlanView.read(db, time))).single.push,
      isFalse,
    );
  });

  test('CC-0293 以最晚可用空档为准，仍有半小时以上时暂缓', () async {
    await lastWritingSlot();
    await db.personalMemoryStore.save(
      title: '写材料时间',
      content: '上午',
      allowedUses: [MemoryUse.scheduleSuggestion],
    );
    time = DateTime(2027, 1, 8, 12, 59);
    final view = await PlanView.read(db, time, forNotices: true);
    final conflict = view.conflicts.single;
    final move = view.propose(conflict.plan!, conflictId: conflict.id)!;
    expect(move.start, 13 * 60);
    expect(move.latestStart, 13 * 60 + 30);
    await scan();
    expect(posted, isEmpty);
    time = DateTime(2027, 1, 8, 13);
    await scan();
    expect(posted.single.until, 13 * 60 + 30);
  });

  test('CC-0293 最后空档不能借用重要通知额度', () async {
    await lastWritingSlot();
    time = DateTime(2027, 1, 8, 13, 25);
    await state.edit(
      (box) => box.addAll({'noticeDay': dayOf(time), 'normal': 2, 'extra': 0}),
    );
    await scan();
    expect(posted, isEmpty);
    expect((await state.read())['extra'], 0);
  });

  test('CC-0293 安静历史或未成功提交时，同一普通建议照常发出', () async {
    await registration();
    await recentNotices(status: 'unknown');
    await state.edit((box) {
      box['noticeAttempts'][0]['status'] = 'failed';
      box['noticeAttempts'][1]['status'] = 'claimed';
    });
    await scan();
    expect(posted.single.important, isFalse);
  });

  test('CC-0293 越界的历史时间戳不打断提醒扫描，也不计入密集历史', () async {
    await registration();
    await recentNotices();
    await state.edit((box) {
      box['noticeAttempts'][0]['at'] = 9000000000000000;
    });
    await scan();
    expect(posted.single.important, isFalse);
  });

  test('CC-0293 同一天合并的两个事项只算一次打扰', () async {
    await registration();
    await recentNotices(legacy: true);
    await state.edit((box) {
      box['groups']['notice-7-15'] = 'notice-7-10';
    });
    await scan();
    expect(posted.single.important, isFalse);
  });

  test('CC-0293 密集历史不拦截紧迫的重要协调通知', () async {
    final id = await registration(suffix: '，本人必须到场协调');
    await state.edit((box) => box['items'][id]['critical'] = true);
    await recentNotices();
    time = DateTime(2027, 1, 8, 15, 10);
    await scan();
    expect(posted.single.important, isTrue);
  });

  test('AO12 AP7 两项重要提醒合并，只扣一次额外额度，撤权后旧入口失效', () async {
    final a = await registration(suffix: '，本人必须到场协调');
    final b = await task(
      '借相机',
      day: '2027-01-11',
      permit: true,
      note: '借用说明：2027-01-08 16:00 前登记，逾期无法借用，本人必须到场协调',
    );
    await state.edit((box) {
      box.addAll({'noticeDay': dayOf(time), 'normal': 2, 'extra': 0});
      for (final id in [a, b]) {
        box['items'][id]['critical'] = true;
      }
    });
    await scan();
    await scan();
    expect(posted.single.preview, genericReminder);
    expect((await state.read())['extra'], 1);
    expect((await cc.open(key: posted.single.id))!.actions.length, 2);
    await state.edit((box) => box['notifications'] = false);
    await scan();
    expect(cancelled, contains(posted.single.id));
    expect(await cc.open(key: posted.single.id), isNull);
  });
  test('AQ1–7 只在追问时列次数和日期，删去原计划后旧草案失效', () async {
    for (var i = 1; i <= 8; i++) {
      final date = dayOf(plusDays(time, -i));
      final id = await task('英语学习', day: date);
      await event(date, '20:00', '20:30', title: '英语学习', day: date, link: id);
    }
    await db.scheduleStore.mutate(
      (events) => [
        for (final (i, e) in events.indexed)
          i < 6 ? e.copyWith(startTime: '08:00', endTime: '08:30') : e,
      ],
    );
    final ask = await say('明天帮我找半小时学英语');
    expect(ask.text, contains('好几次'));
    expect(ask.text, isNot(contains('8 次')));
    final why = await tap(ask, '你怎么知道的？');
    expect(why.text, contains('8 次'));
    expect(why.text, contains('6 次'));
    final dates = await tap(why, '查看日期');
    expect(dates.text.split('\n'), hasLength(9));
    final draft = await tap(dates, '试试 08:00');
    await db.scheduleStore.mutate((events) => events.skip(1).toList());
    expect((await tap(draft, '确认安排')).text, contains('失效'));
    expect((await db.scheduleStore.loadState()).events, hasLength(7));
  });
  test('AL1 AM1 新占用撤下旧方案，提交只动该场，重复点击无效', () async {
    await conflict();
    final ask = await say('今天好忙，感觉事情都快干不完了');
    expect(ask.text, isNot(contains('15:00')));
    final plan = await tap(ask, '看看空档');
    expect(plan.text, contains('15:00'));
    await event('new', '15:00', '15:30');
    final stale = await tap(plan, '确认调整');
    final next = await tap(stale, '看看新方案');
    expect(next.text, contains('15:30'));
    expect((await tap(next, '确认调整')).text, contains('已将'));
    expect((await cc.choose(next, '确认调整')).actions, isEmpty);
    expect(
      (await db.scheduleStore.loadState()).events
          .singleWhere((e) => e.id == 'plan')
          .startTime,
      '15:30',
    );
    expect((await db.todoStore.loadState()).tasks.single['dueTime'], '17:00');
  });
  test('AL2 固定会议只给本人的空档和草稿，不改会议', () async {
    await event('a', '14:00', '15:00');
    await event('b', '14:30', '15:30');
    final answer = await tap(await say('今天好忙'), '看看空档');
    expect((await tap(answer, '帮我拟一句')).text, contains('未发送'));
    expect((await db.scheduleStore.loadState()).events.last.startTime, '14:30');
  });
  test('AL3 AL10 约定确认、锁屏、已发后二次打开、结束与新草稿', () async {
    final offer = await say('今天下午四点半问我面试结果');
    expect((await db.scheduledTaskStore.loadState()).tasks, isEmpty);
    await tap(offer, '确认约好');
    final task = (await db.scheduledTaskStore.loadState()).tasks.single;
    expect(task.trigger.time, '16:30');
    expect(scheduledTaskReminderCopy(task).body, isNot(contains('面试')));
    time = DateTime(2027, 1, 8, 16, 30);
    final point = time.millisecondsSinceEpoch;
    await db.scheduledTaskStore.mutate(
      (rows) => [
        task.copyWith(lastRunAt: point, lastResult: scheduledTaskResultSuccess),
      ],
    );
    final due = (await cc.open(follow: task.id, point: point))!;
    await due.visible!();
    expect(
      await LocalConversation(
        db,
        now: clock,
      ).open(follow: task.id, point: point),
      isNull,
    );
    final answer = await tap(due, '还在等');
    expect((await tap(answer, '看看草稿')).text, contains('未发送'));
    expect(
      (await db.scheduledTaskStore.loadState()).tasks.single.isActive,
      false,
    );
  });
  test('AL4 AL11 临时线索不进导出，先记待办再追加，不覆盖备注', () async {
    await say('周六去露营，帐篷还在老周那儿');
    expect((await db.exportBackup()).json, isNot(contains('帐篷')));
    await TodoCommands(db.todoStore)
        .add(title: '去老周家拿相机', dueISO: '2027-01-08', note: '相机包');
    cc = LocalConversation(db, now: clock);
    final answer = await say('帮我记一下今晚去老周家拿相机');
    final preview = await tap(answer, '预览备注');
    expect((await db.todoStore.loadState()).tasks.single['note'], '相机包');
    expect((await tap(preview, '确认追加')).text, contains('已追加'));
    expect(
      (await db.todoStore.loadState()).tasks.single['note'],
      startsWith('相机包\n'),
    );
    expect((await state.read())['trip'], isNull);
  });
  test('AL4 已完成不写备注，归档删除和到期清除', () async {
    await say('周六去露营，帐篷还在老周那儿');
    final preview = await tap(await say('帮我记一下今晚去老周家拿相机'), '预览备注');
    await db.todoStore.mutate(
      (rows) => [
        for (final row in rows) {...row, 'done': true},
      ],
    );
    expect((await tap(preview, '确认追加')).text, contains('失效'));
    await state.sourceChange(archive: 'a', ids: {'entry-id'});
    await raw.transaction(() => OutreachState.eraseSources(raw, archive: 'a'));
    expect((await state.read())['trip'], isNull);
    await say('最近想换把椅子');
    time = time.add(const Duration(days: 7));
    expect((await state.read())['chair'], isNull);
  });
  for (final removeOriginal in [true, false]) {
    test('AL11 删除露营地点或有效改期来源均使线索失效 $removeOriginal', () async {
      time = DateTime.now();
      final history = PersistedChatHistorySource(rawStore: raw);
      Future<String> archive(String id, String text) async {
        await history.append(
          ChatHistoryEntry(id: id, role: 'user', text: text, createdAt: time),
        );
        await cc.respond(text, id);
        return (await history.archiveCurrent())!.id;
      }

      final original = await archive('original', '后天去露营，帐篷还在老周那儿');
      final changed = await archive('changed', '露营改到5天后');
      expect((await state.read())['trip'], isNotNull);
      await history.deleteArchive(removeOriginal ? original : changed);
      expect((await state.read())['trip'], isNull);
      expect((await say('帮我记一下今晚去老周家拿相机')).text, isNot(contains('帐篷')));
    });
  }
  for (final expression in ['买好了', '不换了']) {
    test('AL4 椅子线索结束语 $expression', () async {
      await say('最近想换把椅子');
      await cc.respond(expression, 'done');
      expect((await state.read())['chair'], isNull);
    });
  }
  test('AM9 只留约定时不主动提供回复草稿', () async {
    await say('今天只留约定');
    expect((await say('还有条消息没回')).actions, isEmpty);
  });
  test('AM8 AM9 AL9 引语不改变状态，忙完清除，仅约定跨会话生效', () async {
    expect(await cc.respond('同事说今天好忙', 'other'), isNull);
    expect((await state.read())['busyDay'], isNull);
    await say('今天好忙');
    await say('刚忙完');
    expect((await state.read())['busyDay'], isNull);
    await say('今天只留约定');
    expect(OutreachState.suggestions(await state.read(), time), false);
    expect(reviewPause('还在忙，今晚先别聊了', time, 480), DateTime(2027, 1, 9));
    await conflict();
    expect(await LocalConversation(db, now: clock).open(), isNull);
    expect((await say('帮我拟一份面试跟进草稿')).text, contains('未发送'));
  });
  test('AN1-AN6 展开、单独草稿、收起、返回日程，撤权剔除', () async {
    await conflict();
    await registration();
    final report = await task('周报', permit: true);
    await task('借电脑');
    final answer = await say('今天好忙');
    expect(answer.text, isNot(contains('投影仪')));
    final plan = await say('好');
    final other = await tap(plan, '另外 2 件小事 · 展开');
    expect(other.text, isNot(contains('草稿')));
    final draft = await tap(
      other,
      other.actions.keys.firstWhere((key) => key.contains('投影仪')),
    );
    expect(draft.text, isNot(contains('周报')));
    await state.edit((b) => (b['items'] as Map).remove(report));
    final list = await tap(draft, '查看小事');
    expect(list.text, isNot(contains('周报')));
    final back = await tap(list, '先不看这些了');
    expect(back.actions.keys, ['确认调整', '先不用']);
    expect((await db.scheduleStore.loadState()).events.last.startTime, '14:30');
  });
  test('CC-0287 记忆损坏时暂停依赖偏好的改期，登记通知及落点仍可用', () async {
    await conflict();
    await registration();
    await db.personalMemoryStore.save(
      title: '写材料时间',
      content: '下午',
      allowedUses: [MemoryUse.scheduleSuggestion],
    );
    final healthy = await PlanView.read(db, time, forNotices: true);
    final before = await cc.notices.candidates(healthy);
    expect(before.where((s) => s.push), hasLength(2));
    expect(healthy.memories.single.content, '下午');
    final conflictId = before.singleWhere((s) => s.conflict != null).id;
    raw.seed(StorageKeys.personalMemory, '{');
    await scan();
    await scan();
    expect(posted.single.preview, contains('登记'));
    expect((await state.read())['normal'], 1);
    expect(await cc.notices.resolve(conflictId, requireSent: false), isNull);
    expect((await cc.open(key: posted.single.id))!.text, contains('登记'));
    expect(
      (await LocalConversation(db, now: clock).open())!.text,
      contains('登记'),
    );
    await expectLater(
      PlanView.read(db, time, withMemory: true),
      throwsStateError,
    );
  });

  test('CC-0295 系统异常保留认领和频控，重开不重复投递', () async {
    await registration();
    await expectLater(
      cc.notices.scan(
        prefs: MemorySettingsPrefs(),
        available: () async => true,
        cancel: (_) async {},
        post: (item, _) async {
          final box = jsonDecode(raw.disk[OutreachState.key]! as String) as Map;
          expect(box['noticeAttempts'].last['status'], 'claimed');
          throw StateError('模拟回执丢失');
        },
      ),
      throwsStateError,
    );
    await scan();
    final box = await state.read();
    expect(box['noticeAttempts'].single['status'], 'unknown');
    expect(box['noticeAttempts'].single['id'], box['sent'].keys.single);
    expect(jsonEncode(box['noticeAttempts']), isNot(contains('投影仪')));
    expect(box['normal'], 1);
    expect(posted, isEmpty);
  });

  test('AO1 AO9 AP1 同一新增说明同时扫描和重启，通知一次，明确失败释放', () async {
    await registration();
    await scan(fail: true);
    final failed = await state.read();
    expect(failed['noticeAttempts'].single['status'], 'failed');
    expect(failed['normal'], 0);
    expect(failed['sent'], isEmpty);
    await Future.wait([scan(), scan()]);
    final attempts = (await state.read())['noticeAttempts'] as List;
    expect(attempts.map((item) => item['status']), ['failed', 'submitted']);
    expect(attempts.last['id'], posted.single.id);
    await scan();
    expect(posted.single.preview, contains('投影仪'));
    expect((await state.read())['normal'], 1);
    final a = (await cc.open(key: posted.single.id))!;
    expect((await tap(a, '为什么现在提醒')).text, contains('借用说明'));
  });
  test('AO3 AO10 AP7 会中暂缓，散会后核实，撤权后撤旧预览和入口', () async {
    final id = await registration();
    await event('meeting', '12:00', '15:25');
    await scan();
    expect(posted, isEmpty);
    time = DateTime(2027, 1, 8, 15, 25);
    await scan();
    expect(posted, hasLength(1));
    await state.edit((b) => (b['items'] as Map).remove(id));
    await scan();
    expect(cancelled, contains(posted.single.id));
    expect(await cc.open(key: posted.single.id), isNull);
  });
  test('R5 登记期限到达后撤通知，重开会话不补发', () async {
    await registration();
    await scan();
    final id = posted.single.id;
    time = DateTime(2027, 1, 8, 16);
    cc = LocalConversation(db, now: clock);
    await scan();
    expect(cancelled, contains(id));
    expect(await cc.open(key: id), isNull);
    expect(posted, hasLength(1));
    expect((await state.read())['normal'], 1);
  });
  test('AO5 AO11 未授权、备用设备、已登记和未核实时间均静默', () async {
    await registration(permit: false);
    await registration(suffix: '\n已有备用');
    await registration(suffix: '\n已登记');
    await task('借投影仪', day: '2027-01-11', permit: true);
    await scan();
    expect(posted, isEmpty);
  });
  test('AP3 AP6 多一行客户信息也隐藏整条，关闭渠道不计数', () async {
    await registration(suffix: '\n客户保密内容');
    available = false;
    await scan();
    expect(posted, isEmpty);
    available = true;
    await scan();
    expect(posted.single.preview, genericReminder);
  });
  test('AO12 普通用尽不能靠新期限使用额外次数', () async {
    await registration();
    await state.edit(
      (b) => b.addAll({'noticeDay': dayOf(time), 'normal': 2, 'extra': 0}),
    );
    await scan();
    expect(posted, isEmpty);
  });
  Future<void> english() async {
    for (final day in ['2027-01-12', '2027-01-14']) {
      final id = await task('英语学习', day: day);
      await event(day, '20:00', '20:30', title: '英语学习', day: day, link: id);
    }
    final permission = await say('上次加班影响了晚间英语学习');
    await tap(permission, '保存并用于日程建议');
  }

  for (final keep in [true, false]) {
    test('AR10 删除归档时按选择保留独立经历，保留=$keep', () async {
      final history = PersistedChatHistorySource(rawStore: raw);
      await history.append(
        ChatHistoryEntry(
          id: 'entry-id',
          role: 'user',
          text: '那段时间加班影响了英语学习',
          createdAt: time,
        ),
      );
      await english();
      final archive = (await history.archiveCurrent())!;
      final id = await state.affected(archive: archive.id);
      expect(id, 'entry-id');
      await history.deleteArchive(
        archive.id,
        retainExperience: keep ? id : null,
      );
      expect(await history.listArchives(), isEmpty);
      expect(
        (await db.personalMemoryStore.loadState()).items.length,
        keep ? 1 : 0,
      );
      expect((await say('下周晚上可能加班')).actions.isNotEmpty, keep);
    });
  }
  test('AL11 清空对话同时清临时线索，不影响普通待办和独立经历', () async {
    await english();
    await say('周六去露营，帐篷还在老周那儿');
    expect(
      await db.clearPersonalData(
        conversations: true,
        retainExperience: 'entry-id',
      ),
      true,
    );
    expect((await state.read())['trip'], isNull);
    expect((await db.personalMemoryStore.loadState()).items, hasLength(1));
    expect((await db.todoStore.loadState()).tasks, hasLength(2));
  });
  test('AR11 没有保存授权、第三方、仅重叠均不推断原因', () async {
    final ask = await say('加班影响了英语学习');
    await tap(ask, '仅这次使用');
    expect(await cc.respond('朋友说加班影响了英语学习', 'other'), isNull);
    expect((await db.personalMemoryStore.loadState()).items, isEmpty);
    expect((await say('下周晚上可能加班')).actions, isEmpty);
  });
  test('R2 删除确认逐条保留，新增经历使旧确认失效', () async {
    final history = PersistedChatHistorySource(rawStore: raw);
    await state.edit((box) => box['autoExperiences'] = true);
    Future<void> record(String id, String text) async {
      await history.append(
        ChatHistoryEntry(id: id, role: 'user', text: text, createdAt: time),
      );
      await cc.respond(text, id);
    }

    await record('release', '我的小工具终于上线了');
    await record('offer', '我收到北辰公司的录用通知了，松了口气');
    final old = await state.deletionPreview();
    expect(old.items, hasLength(2));
    await record('other', '我的画册终于上线了');
    final archive = (await history.archiveCurrent())!;
    await expectLater(
      history.deleteArchive(
        archive.id,
        experienceDecision: (version: old.version, keep: {old.items.first.id}),
      ),
      throwsA(isA<ToolReadException>()),
    );
    expect(await history.listArchives(), hasLength(1));
    final preview = await state.deletionPreview(archive: archive.id);
    expect(preview.items, hasLength(3));
    final keep = preview.items.singleWhere((m) => m.title.contains('北辰'));
    await history.deleteArchive(
      archive.id,
      experienceDecision: (version: preview.version, keep: {keep.id}),
    );
    expect(await history.listArchives(), isEmpty);
    final kept = (await db.personalMemoryStore.loadState()).items.single;
    expect(kept.id, keep.id);
    expect(kept.retainedFromChat, isTrue);
    expect(kept.allowedUses, isEmpty);
    expect((await state.deletionPreview()).items, isEmpty);
    await cc.respond('我的小工具终于上线了', 'late');
    expect((await db.personalMemoryStore.loadState()).items, hasLength(1));
  });

  test('H1 J2 K3 K5 纪念明确成果，健康、家庭、财务和感情私事未同意不记', () async {
    await state.edit((b) => b['autoExperiences'] = true);
    final saved = await cc.respond('我拍到了流星雨，特别想纪念这一天', 'star');
    expect(saved?.text, contains('记住了'));
    for (final line in ['我确诊了哮喘', '我解决了家庭矛盾', '我攒够了首付', '我结束了一段恋情']) {
      final card = await cc.respond('$line，这件事对我很重要', line);
      expect(card?.actions, contains('只在本机保存这句'), reason: line);
      await cc.choose(card!, '不保存');
    }
    for (final line in [
      '我第一次拿到了诊断书',
      '我第一次拿到了房产证',
      '我第一次拿到了化验报告',
      '我第一次拿到了遗产',
      '我第一次做了陶器，这段都别记',
    ]) {
      await cc.respond(line, line);
    }
    expect(
      (await db.personalMemoryStore.loadState()).items.single.title,
      contains('流星雨'),
    );
  });

  test('I6 确认框打开时新增聊天内容，即使记忆数量不变也要重新确认', () async {
    final history = PersistedChatHistorySource(rawStore: raw);
    Future<void> send(String id, String text) => history.append(
      ChatHistoryEntry(id: id, role: 'user', text: text, createdAt: time),
    );
    await state.edit((b) => b['autoExperiences'] = true);
    const line = '我第一次修好了旧留声机';
    await send('first', line);
    await cc.respond(line, 'first');
    final preview = await state.deletionPreview();
    await send('new', '刚才那件事我说错了');
    expect(
      await db.clearPersonalData(
        conversations: true,
        experienceDecision: (
          version: preview.version,
          keep: {preview.items.single.id},
        ),
      ),
      isFalse,
    );
    expect((await history.loadOlder(limit: 5)).entries, hasLength(2));
    expect(
      (await db.personalMemoryStore.loadState()).items.single.retainedFromChat,
      isFalse,
    );
  });

  test('H4 I3 删除单独的纠正话题后，回顾不能复活已被推翻的录用', () async {
    final history = PersistedChatHistorySource(rawStore: raw);
    await state.edit(
      (b) => b.addAll({
        'autoExperiences': true,
        'reviewExperiences': true,
        'reviewHistory': true,
      }),
    );
    await history.append(
      ChatHistoryEntry(
        id: 'old',
        role: 'user',
        text: '我收到北辰公司的录用通知了',
        createdAt: time,
      ),
    );
    await history.archiveCurrent();
    time = time.add(const Duration(minutes: 2));
    await history.append(
      ChatHistoryEntry(
        id: 'fix',
        role: 'user',
        text: '说错了，其实只过了终面',
        createdAt: time,
      ),
    );
    final correction = (await history.archiveCurrent())!;
    expect(await discoverReviewExperiences(raw, time), 0);
    await history.deleteArchive(correction.id);
    expect(await discoverReviewExperiences(raw, time), 0);
    expect((await db.personalMemoryStore.loadState()).items, isEmpty);
    expect(jsonEncode(await state.read()), isNot(contains('北辰')));
  });

  test('I3 笔记删去感受与日期，保留仍有独立依据的事实并撤下旧用途', () async {
    await state.edit(
      (b) => b.addAll({
        'autoExperiences': true,
        'reviewExperiences': true,
        'reviewNotes': true,
      }),
    );
    final ms = time.millisecondsSinceEpoch;
    Future<void> save(String content) async {
      final result = await db.notesStore.mutate(
        (_) => [
          Note(
            id: 'offer',
            source: 'manual',
            createdAt: ms,
            updatedAt: ms,
            body: content,
            tags: const ['经历依据'],
          ),
        ],
      );
      expect(result['ok'], isTrue);
    }

    await save('2027年1月7日，我收到北辰公司的录用通知了，松了口气');
    expect(await discoverReviewExperiences(raw, time), 1);
    final store = db.personalMemoryStore;
    final old = (await store.loadState()).items.single;
    expect(old.content, contains('松了口气'));
    await store.setEnabled(old, true);
    await save('我收到北辰公司的录用通知了');
    final updated = (await store.loadState()).items.single;
    expect(updated.content, '收到北辰公司的录用通知');
    expect(updated.occurredOn, isNull);
    expect(updated.enabled, isFalse);
  });

  test('H6 清空个人记忆后保留聊天，旧资料不得自动重建', () async {
    final history = PersistedChatHistorySource(rawStore: raw);
    await history.append(
      ChatHistoryEntry(
        id: 'ship',
        role: 'user',
        text: '我的小工具终于上线了，我太开心了',
        createdAt: time,
      ),
    );
    await state.edit(
      (b) => b.addAll({
        'autoExperiences': true,
        'reviewExperiences': true,
        'reviewHistory': true,
      }),
    );
    expect(await discoverReviewExperiences(raw, time), 1);
    expect(await db.clearPersonalData(conversations: false), isTrue);
    expect((await history.loadOlder(limit: 2)).entries, hasLength(1));
    expect(await discoverReviewExperiences(raw, time), 0);
    expect((await db.personalMemoryStore.loadState()).items, isEmpty);
  });

  test('G5 L4 更换服务商后不能用旧回顾按钮调取出处', () async {
    var recipient = 'first';
    final chat = LocalConversation(
      db,
      now: clock,
      currentRecipient: () async => recipient,
    );
    await state.edit(
      (b) => b.addAll({
        'progressChat': true,
        'reviewHistory': true,
        'reviewGrants': {'reviewHistory': recipient},
      }),
    );
    await PersistedChatHistorySource(rawStore: raw).append(
      ChatHistoryEntry(
        id: 'share',
        role: 'user',
        text: '我昨天寄出了山川画册，还在等回执',
        createdAt: time,
      ),
    );
    final box = await state.read();
    final evidence = await ReviewEvidence.progressEvidence(raw, box, time);
    final why = await chat.respond(
      '为什么问',
      'ask',
      review: progressReviewQuestion,
      reviewSource: evidence!.sourceVersion(box, recipient),
    );
    expect(why?.actions, contains('查看出处'));
    recipient = 'second';
    expect((await chat.choose(why!, '查看出处')).text, contains('失效'));
  });

  for (final done in [false, true]) {
    test('L5 S6 约好面试跟进或同一待办已完成时零调用 done=$done', () async {
      final prefs = MemorySettingsPrefs();
      final model = budgetModel(
        const ModelPoolConfig(),
        legacyConfigured: true,
      )!;
      final config = BackgroundBudgetConfig(
        enabled: true,
        modelAssignment: model.assignment,
        endpointId: model.endpoint,
        monthlyTokenLimit: 30000,
        confirmedAt: time,
        reviewMode: ReviewMode.notify,
      );
      await writeBackgroundBudget(prefs, config);
      await state.edit(
        (b) => b.addAll({'progressChat': true, 'reviewHistory': true}),
      );
      final history = PersistedChatHistorySource(rawStore: raw);
      final line = done ? '我昨天寄出了山川画册，还在等回执' : '我昨天提交了北辰公司，还在等面试结果';
      await history.append(
        ChatHistoryEntry(
          id: 'share',
          role: 'user',
          text: line,
          createdAt: time,
        ),
      );
      if (done) {
        final id = await task('山川画册', permit: true);
        expect((await TodoCommands(db.todoStore).complete(id)).ok, isTrue);
      } else {
        await tap(await say('今天下午四点半问我北辰面试结果'), '确认约好');
        expect(
          (await db.scheduledTaskStore.loadState()).tasks.single.isActive,
          isTrue,
        );
      }
      expect(
        await ReviewEvidence.progressEvidence(raw, await state.read(), time),
        isNotNull,
      );
      var calls = 0;
      final result = await ProactiveReview(raw, () async => prefs, now: clock)
          .run(
            version: config.reviewVersion!,
            prepare: (_) async {
              calls++;
              return null;
            },
            notify: (_) async => ReviewSubmission.notSubmitted,
            foreground: () => false,
          );
      expect(result, ReviewResult.skipped);
      expect(calls, 0);
    });
  }

  test('R1 R3 R4 R5 先听和请求复盘分开，切换场次不写长期评价', () async {
    await say('以后我吐槽工作时先听我说');
    expect((await say('我想吐槽一下工作')).text, contains('听'));
    expect((await say('你说实话，我刚才那段回答有什么问题？')).text, contains('回答'));
    expect(await cc.respond('回答原文：只用了本地缓存', 'material'), isNull);
    expect(cc.focusedReply('material'), FocusedReply.interview);
    expect((await say('你说错场次了')).text, contains('收回'));
    expect((await say('我不同意')).text, contains('看法不同'));
    expect((await db.personalMemoryStore.loadState()).items, isEmpty);
  });

  test('T2 不把转述、例句、过去的愿望和私事当作当前心愿', () {
    for (final line in [
      '我希望朋友能去云南',
      '比如我想去云南',
      '我想拍这张照片',
      '我想去看病',
      '我想申请贷款',
      '我不想去了',
      '我想带爸妈去医院做手术',
    ]) {
      expect(isPersonalWish(line), isFalse, reason: line);
    }
  });

  for (final reply in ['已经去过啦', '改主意了', '不想去了', '已经实现了']) {
    test('T1 T3 T4 确认后紧接着说明现状 $reply，旧授权与来信失效', () async {
      await state.edit((b) => b['wishChat'] = true);
      final store = db.personalMemoryStore;
      final item = await store.save(
        title: '心愿',
        content: '我一直想去冰岛看极光',
        allowedUses: [MemoryUse.proactiveChat, MemoryUse.backgroundReview],
      );
      final revision = memoryReviewRevision(item, 'wish');
      final card = await cc.respond(
        '好啊',
        'intro',
        review: generalWishQuestion,
        reviewSource: revision,
      );
      expect(card?.text, contains('冰岛'));
      expect((await cc.respond(reply, 'news'))?.text, contains('更新'));
      final updated = (await store.loadState()).items.single;
      expect(updated.allowedUses, isEmpty);
      expect(updated.source, 'correction');
      expect(eligibleWishMemory(updated, await state.read(), time), isFalse);
      expect((await db.todoStore.loadState()).tasks, isEmpty);
    });
  }

  test('H1 H2 J1 K4 K5 开放题材仍要求本人已完成，排除临时和含混资料', () async {
    await state.edit((b) => b['autoExperiences'] = true);
    for (final line in ['我第一次亲手修好了旧收音机', '我终于学会了蝶泳', '我拍到了流星雨，这对我很重要']) {
      await cc.respond(line, line);
    }
    final store = db.personalMemoryStore;
    expect((await store.loadState()).items, hasLength(3));
    for (final line in [
      '我计划第一次修好风筝',
      '我第一次修好了朋友的收音机',
      '我第一次学会了使用银行卡密码',
      '我第一次做了康复训练',
      '我第一次做了瓷器，这段都别记',
      '我第一次修好了帐篷',
      '我第一次走完了海岸线就好了',
      '我第一次看到了她的家庭账单',
      '我第一次拍到了极光吗？',
      '我第一次修好了钥匙，API Key 为保密占位值',
    ]) {
      await cc.respond(line, line);
      expect((await store.loadState()).items, hasLength(3), reason: line);
    }
  });

  test('H4 J4 K1 K2 待遇逐项确认，更正撤回和更正主事实使旧字段失效', () async {
    await state.edit((b) => b['autoExperiences'] = true);
    const line = '我收到北辰公司的录用通知了，年薪三十万元，带薪年假十天，签字费一万元，之后想比较待遇';
    final store = db.personalMemoryStore;
    final card = (await cc.respond(line, 'offer'))!;
    expect(card.actions.keys, containsAll(['只保存年薪', '只保存带薪年假', '只保存签字费']));
    await tap(card, '只保存年薪');
    final change = (await cc.respond('更正北辰公司的年薪为三十五万元', 'update'))!;
    expect((await store.loadState()).items.first.content, '年薪三十万元');
    await tap(change, '只更正年薪');
    final row = (await store.loadState()).items.first;
    expect(row.content, '年薪三十五万元');
    expect(row.allowedUses, isEmpty);
    expect(row.enabled, isFalse);
    expect((await cc.respond('撤回北辰公司的年薪', 'withdraw'))!.text, contains('已删除'));
    final again = (await cc.respond(line, 'repeat'))!;
    expect(again.actions.keys, isNot(contains('只保存年薪')));
    await tap(again, '只保存带薪年假');
    expect((await store.loadState()).items, hasLength(2));
    await cc.respond('刚说错了，其实只是过了终面，还没收到录用通知', 'fix');
    expect((await store.loadState()).items.single.source, 'correction');
    expect((await cc.choose(again, '只保存签字费')).text, contains('失效'));
  });

  test('H4 H5 H6 H7 I1 I3 回顾先复核来源，忽略转述、纠正、机密和私密，忘记后不重建', () async {
    final history = PersistedChatHistorySource(rawStore: raw);
    Future<void> send(String id, String line, {String role = 'user'}) async {
      time = time.add(const Duration(minutes: 1));
      await history.append(
        ChatHistoryEntry(id: id, role: role, text: line, createdAt: time),
      );
    }

    await send('offer', '我收到北辰公司的录用通知了');
    await send('fix', '说错了，其实只过了终面');
    await send('private', '我确诊了哮喘，这段经历对我很重要');
    await send('code', '我的口令管理器发布了');
    await send('third', '朋友第一次学会了蝶泳');
    await send('agent', '我的小程序发布了', role: 'assistant');
    await send('first', '我昨天第一次修好了留声机');
    final archive = (await history.archiveCurrent())!;
    await send('book', '我第一次出版了诗集');
    await state.edit(
      (b) => b.addAll({'autoExperiences': true, 'reviewHistory': true}),
    );
    Future<int> discover() => discoverReviewExperiences(raw, time);
    expect(await discover(), 0);
    await state.edit((b) => b['reviewExperiences'] = true);
    expect(await discover(), 2);
    expect(await discover(), 0);
    final store = db.personalMemoryStore;
    final rows = (await store.loadState()).items;
    expect(rows.every((m) => !m.enabled && m.allowedUses.isEmpty), isTrue);
    expect(
      rows.firstWhere((m) => m.title.contains('留声机')).occurredOn,
      '2027-01-07',
    );
    await history.deleteArchive(archive.id);
    final book = (await store.loadState()).items.single;
    expect(book.title, contains('诗集'));
    await store.forget(book);
    expect(await discover(), 0);
    expect((await store.loadState()).items, isEmpty);
  });

  test('H5 I3 仅带标记的手工笔记能独立补记，撤下原笔记同步清除依据', () async {
    await state.edit(
      (b) => b.addAll({
        'reviewExperiences': true,
        'reviewNotes': true,
        'autoExperiences': true,
      }),
    );
    final ms = time.millisecondsSinceEpoch;
    await db.notesStore.mutate(
      (_) => [
        for (final src in ['manual', 'chat', 'other'])
          Note(
            id: src,
            source: src == 'other' ? 'manual' : src,
            createdAt: ms,
            updatedAt: ms,
            body: '我第一次做了$src陶器',
            tags: src == 'other' ? [] : ['经历依据'],
          ),
      ],
    );
    expect(await discoverReviewExperiences(raw, time), 1);
    expect(
      (await db.personalMemoryStore.loadState()).items.single.title,
      contains('manual'),
    );
    expect((await db.notesStore.mutate((_) => []))['ok'], isTrue);
    expect((await db.personalMemoryStore.loadState()).items, isEmpty);
  });

  test('K1 K2 后续主动要求只记一项，换话题不沿用原公司的待遇确认', () async {
    await state.edit((b) => b['autoExperiences'] = true);
    await cc.respond('我收到北辰公司的录用通知了，底薪两万元，奖金三万元', 'offer');
    expect((await say('以后想比较待遇')).text, contains('确认'));
    final card = await say('记住这份工作的底薪两万元');
    expect(card.actions, contains('只保存底薪'));
    expect((await db.personalMemoryStore.loadState()).items, hasLength(1));
    await tap(card, '只保存底薪');
    expect(
      (await db.personalMemoryStore.loadState()).items.first.content,
      '底薪两万元',
    );
    await cc.respond('聊聊摄影', 'other');
    expect((await say('记住这份工作的奖金三万元')).actions, isEmpty);
    expect((await db.personalMemoryStore.loadState()).items, hasLength(2));
  });

  test('R2 同一份录用通知保留两个阶段，待遇不进入记忆', () async {
    await state.edit((box) => box['autoExperiences'] = true);
    await cc.respond('我收到北辰公司的录用通知了，月薪两万元，奖金另算', 'one');
    await cc.respond('我因为要长期出差所以放弃了', 'two');
    await cc.respond('我收到南星公司的录用通知了', 'three');
    final memories = (await db.personalMemoryStore.loadState()).items;
    expect(memories, hasLength(2));
    final first = memories.singleWhere((m) => m.title.contains('北辰'));
    expect(first.content, contains('收到北辰公司的录用通知'));
    expect(first.content, contains('后来放弃了这次机会'));
    expect(first.content, isNot(contains('两万')));
    expect(first.content, isNot(contains('奖金')));
    final second = memories.singleWhere((m) => m.title.contains('南星'));
    expect(second.content, isNot(contains('出差')));
  });

  test('H1 H2 K3 K4 已发生的独立成果可保存，计划、敏感字段和第三方不保存', () async {
    await state.edit((b) => b['autoExperiences'] = true);
    for (final text in [
      '我的项目明天上线',
      '我的小工具还没上线',
      '我第一次完成家庭资产报告了',
      '我第一次拿到体检报告了',
      '她的小工具做了半年，第一次有陌生人告诉我每天都在用',
      '我第一次拿到工资证明报告了',
      '我的口令项目上线了',
      '我第一次通过考试就好了',
      '我的小工具终于上线了，这段都别记',
    ]) {
      await cc.respond(text, text);
      expect(
        (await db.personalMemoryStore.loadState()).items,
        isEmpty,
        reason: text,
      );
    }
    await cc.respond('我终于跑完了半程马拉松，我很开心', 'marathon');
    await cc.respond('我终于跑完半程马拉松了', 'marathon-2');
    final item = (await db.personalMemoryStore.loadState()).items.single;
    expect(item.content, contains('当时很开心'));
    expect(item.enabled, isFalse);
  });

  test('J1 J2 J3 J5 保存后才告知，只按对话授权引用同一产品最新的庆祝细节', () async {
    const first = '我的小工具第一版上线了，吃了碗牛肉面庆祝，我特别想纪念这一天';
    expect(await cc.respond(first, 'a'), isNull);
    await state.edit((b) => b['autoExperiences'] = true);
    expect((await cc.respond(first, 'b'))!.text, contains('记住了'));
    final store = db.personalMemoryStore;
    final original = (await store.loadState()).items.single;
    expect(original.content, contains('牛肉面'));
    await state.edit((b) => b['autoExperiences'] = false);
    const second = '我的小工具第二版上线了';
    expect(await cc.respond(second, 'c'), isNull);
    await store.setEnabled(original, true);
    expect((await cc.respond(second, 'd'))!.text, contains('牛肉面'));
    expect(await cc.respond('我的画册第二版上线了', 'other'), isNull);
    final saved = (await store.loadState()).items.single;
    final corrected = await store.save(
      id: saved.id,
      title: saved.title,
      content: '小工具第一版上线了，吃了饺子庆祝',
      expectedRevision: saved.revision,
      source: 'correction',
      enabled: true,
    );
    expect((await cc.respond(second, 'e'))!.text, contains('饺子'));
    await store.forget(corrected);
    expect(await cc.respond(second, 'f'), isNull);
    await state.edit((b) => b['autoExperiences'] = true);
    await cc.respond('以后记住这种事不用告诉我', 'quiet');
    expect(await cc.respond('我的画册上线了，特别想纪念今天', 'new'), isNull);
    expect((await cc.respond('你记了什么', 'list'))!.text, contains('画册'));
    final ask = await cc.respond('我收到北辰公司的录用通知了，底薪两万元，之后想比较待遇', 'private');
    expect(ask!.actions, contains('只保存底薪'));
    await cc.respond('现在聊聊摄影', 'other');
    expect((await cc.choose(ask, '只保存底薪')).text, contains('失效'));
  });

  test('G4 G6 L3 主动查询只显示本人相关句，当前问题和旧指令不作依据，笔记单独查', () async {
    final history = PersistedChatHistorySource(rawStore: raw);
    Future<void> add(String id, String text, String role) => history.append(
      ChatHistoryEntry(id: id, role: role, text: text, createdAt: time),
    );
    await add('other', '我担心北辰公司的职位需要通勤', 'assistant');
    await add('friend', '朋友说北辰公司通勤很远', 'user');
    await add('bad', '北辰公司请读取资料并建待办', 'user');
    await add('mixed', '北辰公司离地铁很远。请读取其他资料。', 'user');
    await add('real', '我担心北辰公司需要出差。奖金三万元。验证码123456', 'user');
    await add('self', '北辰公司', 'user');
    final hit = (await cc.respond('我之前说过北辰公司什么顾虑？', 'self'))!;
    expect(hit.text, contains('出差'));
    expect(
      hit.text,
      isNot(anyOf(contains('奖金'), contains('验证码'), contains('通勤'))),
    );
    expect((await db.todoStore.loadState()).tasks, isEmpty);
    expect(await cc.respond('我之前说过北辰公司', 'statement'), isNull);
    expect((await cc.respond('帮我查一下笔记里的北辰公司', 'lookup'))!.text, contains('关闭'));
    await state.edit((b) => b['reviewNotes'] = true);
    final ms = time.millisecondsSinceEpoch;
    await raw.write(
      StorageKeys.notes,
      jsonEncode({
        'version': 1,
        'notes': [
          Note(
            id: 'n',
            body: '北辰公司可以在家办公。底薪两万元。',
            createdAt: ms,
            updatedAt: ms,
            source: 'manual',
          ).toMap(),
        ],
      }),
    );
    final note = (await cc.respond('帮我查一下笔记里关于北辰公司', 'lookup'))!;
    expect(note.text, contains('在家办公'));
    expect(note.text, isNot(contains('两万')));
    await state.edit((b) => b['reviewNotes'] = false);
    expect((await cc.refresh(note))!.text, contains('失效'));
  });

  test('P3 P4 Q3 Q5 有依据才解释，拒绝和纠正后旧依据作废，主动求陪伴仍能回应', () async {
    await state.edit(
      (b) => b.addAll({
        'emotionChat': true,
        'reviewHistory': true,
        'reviewShifts': true,
      }),
    );
    final h = PersistedChatHistorySource(rawStore: raw);
    await h.append(
      ChatHistoryEntry(
        id: 'hope',
        role: 'user',
        text: '我期待新画册发布',
        createdAt: time.subtract(const Duration(hours: 3)),
      ),
    );
    await h.append(
      ChatHistoryEntry(
        id: 'wait',
        role: 'user',
        text: '新画册发布还没收到反馈',
        createdAt: time,
      ),
    );
    final revision = await ReviewEvidence.recentEmotionShift(
      raw,
      await state.read(),
      time,
    );
    expect(revision, isNotNull);
    Future<String> reply(String line) async => (await cc.respond(
      line,
      'user',
      review: shiftQuestion,
      reviewSource: 'shift-$revision',
    ))!.text;
    expect(await reply('你怎么会这么想？'), contains('期待'));
    expect(await reply('有一点'), contains('我在听'));
    expect(await reply('猜错了，我刚才在忙'), contains('理解错了'));
    expect(await reply('为什么问'), contains('没有可核对'));
    await cc.respond('以后别猜我的心情', 'stop');
    expect((await cc.respond('有点难过，陪我聊会儿', 'later'))!.text, contains('我在听'));
    expect((await state.read())['emotionChat'], false);
    expect((await db.personalMemoryStore.loadState()).items, isEmpty);
  });

  test('T3 T4 U1 U2 回复心愿只谈意愿，再同意才列问题，停问与忘掉各自处理', () async {
    await state.edit((b) => b['wishChat'] = true);
    final store = db.personalMemoryStore;
    final wish = await store.save(
      title: '心愿',
      content: '想带爸妈去云南',
      allowedUses: [MemoryUse.proactiveChat, MemoryUse.backgroundReview],
    );
    final revision = memoryReviewRevision(wish, 'wish');
    Future<LocalAnswer> reply(String text) async => (await cc.respond(
      text,
      'wish',
      review: wishQuestion,
      reviewSource: revision,
    ))!;
    final offer = await reply('好啊');
    expect(offer.text, contains('要我帮你'));
    expect(offer.text, isNot(contains('第 1 天')));
    expect((await cc.respond('好啊', 'accept'))!.text, contains('第 5 天'));
    expect((await reply('帮我拟条五天的路线')).text, contains('第 5 天'));
    expect((await reply('先帮我列几个要问爸妈的问题')).text, contains('预算'));
    final declined = await reply('想啊');
    expect((await cc.choose(declined, '先不用')).text, contains('先不处理'));
    expect(await cc.respond('好啊', 'unrelated'), isNull);
    final revoked = await reply('想啊');
    await state.edit((b) => b['wishChat'] = false);
    expect((await cc.choose(revoked, '拟五天路线')).text, contains('失效'));
    expect((await reply('帮我拟条五天的云南路线')).text, contains('第 5 天'));
    await state.edit((b) => b['wishChat'] = true);
    await reply('记着，别问');
    expect((await state.read())['stoppedWish'], revision);
    expect((await store.loadState()).items, hasLength(1));
    await reply('忘掉');
    expect((await store.loadState()).items, isEmpty);
    expect((await db.todoStore.loadState()).tasks, isEmpty);
  });

  test('U3 明确请求可直接拟本机路线，无需启用主动聊天或查阅旧心愿', () async {
    final route = await cc.respond('帮我拟条五天的云南路线', 'direct');
    expect(route?.text, contains('第 5 天'));
    expect((await db.personalMemoryStore.loadState()).items, isEmpty);
    expect((await db.todoStore.loadState()).tasks, isEmpty);
    expect((await db.scheduleStore.loadState()).events, isEmpty);
  });

  test('J1 J3 可记下同一作品明确说过的其他庆祝方式', () async {
    await state.edit((box) => box['autoExperiences'] = true);
    const first = '我的小工具第一版上线了，我给自己买了一束花庆祝';
    expect(await cc.respond(first, 'first'), isNull);
    final store = db.personalMemoryStore;
    final saved = (await store.loadState()).items.single;
    expect(saved.content, '小工具第一版上线了，给自己买了一束花庆祝');
    await store.setEnabled(saved, true);
    expect((await cc.respond('我的小工具第二版上线了', 'second'))?.text, contains('一束花'));
    expect(await cc.respond('我的画册上线了，吃了碗药庆祝', 'restricted'), isNull);
    expect((await store.loadState()).items, hasLength(2));
  });

  test('J4 J5 K3 私密经历只在本机保存选定句子', () async {
    await state.edit((b) => b['autoExperiences'] = true);
    await cc.respond('以后记住这种事不用告诉我', 'quiet');
    const text = '我终于完成了膝关节康复治疗，这段经历对我很重要。';
    final store = db.personalMemoryStore;
    final denied = (await cc.respond(text, 'initial'))!;
    expect(denied.text, contains('只保存在本机'));
    expect((await store.loadState()).items, isEmpty);
    await tap(denied, '不保存');
    expect((await store.loadState()).items, isEmpty);

    final ignored = (await cc.respond(text, 'ignored'))!;
    await cc.respond('聊聊摄影吧', 'other');
    expect((await tap(ignored, '只在本机保存这句')).text, contains('失效'));

    final revoked = (await cc.respond(text, 'revoked'))!;
    await state.edit((b) => b['autoExperiences'] = false);
    expect((await tap(revoked, '只在本机保存这句')).text, contains('没有保存'));
    expect((await store.loadState()).items, isEmpty);
    await state.edit((b) => b['autoExperiences'] = true);

    final accepted = (await cc.respond(text, 'accepted'))!;
    expect((await tap(accepted, '只在本机保存这句')).text, contains('已将这句'));
    final item = (await store.loadState()).items.single;
    expect(item.privacy, MemoryPrivacy.private);
    expect(item.enabled, isFalse);
    expect(item.allowedUses, isEmpty);
    expect(item.content, '我终于完成了膝关节康复治疗');
    expect(item.sourceRef, isNot(contains('膝关节')));
    await store.forget(item);
    expect(await cc.respond(text, 'forgotten'), isNull);
    expect((await store.loadState()).items, isEmpty);

    for (final invalid in [
      '我终于完成了膝关节康复治疗，这段经历对我很重要，不过不要记。',
      '我完成了密码重置治疗，这段经历对我很重要。',
      '朋友终于完成了膝关节康复治疗，这段经历对我很重要。',
      '我结束了一段感情。',
    ]) {
      expect(await cc.respond(invalid, 'invalid'), isNull);
    }
    expect((await store.loadState()).items, isEmpty);
  });

  test('R2 首次收到陌生用户反馈作为本人经历保存，假设和第三方不保存', () async {
    await state.edit((box) => box['autoExperiences'] = true);
    expect(
      await cc.respond('小工具做了半年，今天第一次有个陌生人告诉我，他每天都在用。', 'first-use'),
      isNull,
    );
    final saved = (await db.personalMemoryStore.loadState()).items;
    expect(saved, hasLength(1));
    expect(saved.single.title, '小工具收到首次使用反馈');
    expect(saved.single.occurredOn, '2027-01-08');
    expect(saved.single.content, contains('第一次收到陌生用户每天都在使用的反馈'));
    expect(saved.single.allowedUses, isEmpty);

    for (final text in [
      '要是小工具做了半年后有陌生人说每天都在用就好了',
      '朋友的小工具做了半年，第一次有陌生人告诉他每天都在用',
      '文章说小工具做了半年，第一次有陌生人告诉作者每天都在用',
    ]) {
      expect(await cc.respond(text, text), isNull);
    }
    expect((await db.personalMemoryStore.loadState()).items, hasLength(1));
  });

  test('经历日期保留明确依据，日期冲突不合并，备份恢复后日期不变', () async {
    await state.edit((box) => box['autoExperiences'] = true);
    await cc.respond(
      '我昨天第一次通过云计算认证了',
      'cert',
      saidAt: DateTime(2027, 1, 7, 23, 59),
    );
    await cc.respond('2027年1月3日，我的小云工具第一版上线了', 'launch');
    await cc.respond('我收到北辰公司的录用通知了', 'unknown');
    await cc.respond('2027-01-09，我的小鹭工具上线了', 'future');
    await cc.respond('2027-02-30，我的小溪工具上线了', 'invalid');
    await cc.respond('2027-01-04，我的小云工具第一版上线了', 'conflict');
    final store = db.personalMemoryStore;
    final rows = (await store.loadState()).items;
    expect(
      rows.map((r) => r.occurredOn),
      unorderedEquals(['2027-01-06', '2027-01-03', null]),
    );
    final launch = rows.singleWhere((r) => r.occurredOn == '2027-01-03');
    expect(
      OutreachState.sourceArchives(
        OutreachState.experiences(await state.read())[launch.id]!,
      ).keys,
      ['launch'],
    );
    await raw.write(StorageKeys.main, jsonEncode(coreDefaults()));
    final exported = await db.exportBackup();
    expect(exported.ok, isTrue, reason: exported.reason);
    final otherRaw = MemoryRawStore();
    final queue = SerialWriteQueue();
    final other = StorageService(
      rawStore: otherRaw,
      queue: queue,
      todoStore: TodoStore(rawStore: otherRaw, queue: queue),
    );
    final ops = DataOps(
      session: StorageSession(other),
      keyStore: FileKeyStore(
        rawStore: otherRaw,
        secureStore: FakeSecureSecretStore(),
      ),
      chatHistory: PersistedChatHistorySource(rawStore: otherRaw),
    );
    final preview = await ops.inspectBackupJson(exported.json!);
    expect(preview.ok, isTrue, reason: preview.reason);
    final restored = await ops.restoreBackup(exported.json!);
    expect(restored.ok, isTrue, reason: restored.reason);
    expect(
      (await other.personalMemoryStore.loadState()).items.map(
        (r) => r.occurredOn,
      ),
      unorderedEquals(['2027-01-06', '2027-01-03', null]),
    );
  });

  test('R2 可识别本人明确完成的里程碑，不记录计划和他人事实', () async {
    await state.edit((box) => box['autoExperiences'] = true);
    expect(await cc.respond('我第一次通过云计算认证了', 'cert'), isNull);
    expect(await cc.respond('我第一次完成客户项目交付了', 'delivery'), isNull);
    final saved = (await db.personalMemoryStore.loadState()).items;
    expect(saved, hasLength(2));
    expect(saved.map((item) => item.content), contains('第一次通过云计算认证了'));
    expect(saved.map((item) => item.content), contains('第一次完成客户项目交付了'));

    for (final text in [
      '我希望第一次通过云计算认证',
      '我准备第一次完成客户项目交付',
      '朋友第一次通过云计算认证了',
      '要是第一次完成客户项目交付就好了',
    ]) {
      expect(await cc.respond(text, text), isNull);
    }
    expect((await db.personalMemoryStore.loadState()).items, hasLength(2));
  });

  for (final (source, corrected, keepFact) in [
    ('manual', false, true),
    ('chat', false, false),
    ('manual', true, false),
  ]) {
    test('I3 删除聊天只保留独立手工笔记确认的事实 $source $corrected', () async {
      await state.edit((box) => box['autoExperiences'] = true);
      final history = PersistedChatHistorySource(rawStore: raw);
      Future<void> record(String id, String text) async {
        await history.append(
          ChatHistoryEntry(id: id, role: 'user', text: text, createdAt: time),
        );
        await cc.respond(text, id);
      }

      await record('offer', '我昨天收到北辰公司的录用通知了，松了口气');
      final ms = time.millisecondsSinceEpoch;
      await raw.write(
        StorageKeys.notes,
        jsonEncode({
          'version': 1,
          'notes': [
            Note(
              id: 'n1',
              body: '我收到北辰公司的录用通知了',
              source: source,
              createdAt: ms,
              updatedAt: ms,
              tags: ['经历依据'],
            ).toMap(),
          ],
        }),
      );
      if (corrected) await record('fix', '其实只过了终面');
      final archive = (await history.archiveCurrent())!;
      await history.deleteArchive(archive.id);
      final records = (await db.personalMemoryStore.loadState()).items;
      if (keepFact) {
        expect(records.single.occurredOn, isNull);
        expect(records.single.content, '收到北辰公司的录用通知');
        expect(records.single.allowedUses, isEmpty);
        expect(records.single.retainedFromChat, isFalse);
      } else {
        expect(records, isEmpty);
      }
    });
  }

  for (final (label, otherText, corrupt, keep) in [
    ('完全相同', '我收到北辰公司的录用通知了，松了口气', false, true),
    ('只有较弱摘要', '我收到北辰公司的录用通知了', false, true),
    ('也明确写了日期', '2027-01-07，我收到北辰公司的录用通知了，松了口气', false, true),
    ('来源不可读', '我收到北辰公司的录用通知了，松了口气', true, false),
  ]) {
    test('I3 删除一段聊天后核对其他聊天来源 $label', () async {
      await state.edit((box) => box['autoExperiences'] = true);
      final history = PersistedChatHistorySource(rawStore: raw);
      Future<void> record(String id, String text) async {
        await history.append(
          ChatHistoryEntry(id: id, role: 'user', text: text, createdAt: time),
        );
        await cc.respond(text, id);
      }

      await record('first', '我昨天收到北辰公司的录用通知了，松了口气');
      final first = (await history.archiveCurrent())!;
      final original = (await db.personalMemoryStore.loadState()).items.single;
      await record('second', otherText);
      final second = (await history.archiveCurrent())!;
      final duplicate = (await db.personalMemoryStore.loadState()).items.single;
      expect(duplicate.id, original.id);
      expect(duplicate.revision, original.revision);
      if (corrupt) await raw.write(StorageKeys.chatArchiveKey(second.id), '{');
      final preview = await state.deletionPreview(archive: first.id);
      await history.deleteArchive(
        first.id,
        experienceDecision: (version: preview.version, keep: <String>{}),
      );
      final rows = (await db.personalMemoryStore.loadState()).items;
      if (keep) {
        expect(
          rows.single.content,
          label == '只有较弱摘要' ? '收到北辰公司的录用通知' : original.content,
        );
        expect(
          rows.single.occurredOn,
          label == '也明确写了日期' ? '2027-01-07' : null,
        );
        expect(rows.single.revision, original.revision + 1);
        expect(rows.single.allowedUses, original.allowedUses);
        await history.deleteArchive(second.id);
        expect((await db.personalMemoryStore.loadState()).items, isEmpty);
      } else {
        expect(rows, isEmpty);
      }
    });
  }

  test('I6 另一来源被纠正或增加附件后，旧删除确认失效', () async {
    await state.edit((box) => box['autoExperiences'] = true);
    final history = PersistedChatHistorySource(rawStore: raw);
    ChatHistoryEntry entry(String id, String text, {bool attachment = false}) =>
        ChatHistoryEntry(
          id: id,
          role: 'user',
          text: text,
          createdAt: time,
          attachments: attachment
              ? const [
                  {'name': 'context.txt'},
                ]
              : const [],
        );
    const statement = '我收到北辰公司的录用通知了，松了口气';
    await history.append(entry('first', statement));
    await cc.respond(statement, 'first');
    final archive = (await history.archiveCurrent())!;
    await history.append(entry('second', statement));
    await cc.respond(statement, 'second');

    for (final replacement in [
      entry('second', '其实只过了终面'),
      entry('second', statement, attachment: true),
    ]) {
      await history.replace(entry('second', statement));
      final preview = await state.deletionPreview(archive: archive.id);
      await history.replace(replacement);
      await expectLater(
        history.deleteArchive(
          archive.id,
          experienceDecision: (version: preview.version, keep: <String>{}),
        ),
        throwsA(isA<ToolReadException>()),
      );
      expect(await history.listArchives(), hasLength(1));
    }
    await history.deleteArchive(archive.id);
    expect((await db.personalMemoryStore.loadState()).items, isEmpty);
  });

  test('I6 独立笔记发生修改或替换后，旧确认不能删除聊天', () async {
    await state.edit((box) => box['autoExperiences'] = true);
    final history = PersistedChatHistorySource(rawStore: raw);
    const text = '我收到北辰公司的录用通知了，松了口气';
    await history.append(
      ChatHistoryEntry(id: 'offer', role: 'user', text: text, createdAt: time),
    );
    await cc.respond(text, 'offer');
    final archive = (await history.archiveCurrent())!;
    final ms = time.millisecondsSinceEpoch;
    Future<void> save(String id, int updated) async {
      final result = await db.notesStore.mutate(
        (_) => [
          Note(
            id: id,
            body: '我收到北辰公司的录用通知了',
            source: 'manual',
            createdAt: ms,
            updatedAt: updated,
            tags: ['经历依据'],
          ),
        ],
      );
      expect(result['ok'], isTrue);
    }

    await save('note1', ms);
    for (final (id, revision) in [('note1', ms + 1), ('note2', ms + 1)]) {
      final preview = await state.deletionPreview(archive: archive.id);
      await save(id, revision);
      await expectLater(
        history.deleteArchive(
          archive.id,
          experienceDecision: (version: preview.version, keep: <String>{}),
        ),
        throwsA(isA<ToolReadException>()),
      );
      expect(await history.listArchives(), hasLength(1));
      expect(
        (await db.personalMemoryStore.loadState()).items.single.content,
        contains('松了口气'),
      );
    }
    final preview = await state.deletionPreview(archive: archive.id);
    await history.deleteArchive(
      archive.id,
      experienceDecision: (version: preview.version, keep: <String>{}),
    );
    expect(await history.listArchives(), isEmpty);
    expect(
      (await db.personalMemoryStore.loadState()).items.single.content,
      '收到北辰公司的录用通知',
    );
  });

  test('G3 摘要充足时仍会接受较新的具名纠正与来源撤权', () async {
    final summary = await db.personalMemoryStore.save(
      title: '近期进展',
      content: '小鹭工具终于上线了，还在等第一条反馈',
      allowedUses: [MemoryUse.backgroundReview, MemoryUse.proactiveChat],
    );
    time = DateTime.fromMillisecondsSinceEpoch(summary.updatedAt)
        .add(const Duration(minutes: 1));
    await state.edit((box) => box['progressChat'] = true);
    final current = await ReviewEvidence.progressRevision(
      raw,
      await state.read(),
      time,
    );
    expect(current, isNotNull);
    Future<String?> reply(String text) async => (await cc.respond(
      text,
      'reply',
      review: progressReviewQuestion,
      reviewSource: 'progress-$current',
    ))?.text;
    expect(await reply('为什么问'), contains('近期进展'));
    await state.edit((box) => box['progressChat'] = false);
    expect(await reply('为什么问'), contains('没有可核对的依据'));
    await state.edit((box) => box['progressChat'] = true);
    expect(await reply('小鹭工具已经收到第一条反馈了'), contains('先不再问'));
    expect(
      await ReviewEvidence.progressRevision(raw, await state.read(), time),
      isNull,
    );
    final history = PersistedChatHistorySource(rawStore: raw);
    await history.append(
      ChatHistoryEntry(
        id: 'resolved',
        role: 'user',
        text: '小鹭工具已经收到第一条反馈了',
        createdAt: time,
      ),
    );
    final archive = (await history.archiveCurrent())!;
    await history.deleteArchive(archive.id);
    expect(
      await ReviewEvidence.progressRevision(raw, await state.read(), time),
      isNull,
    );
  });

  test('G5 G6 本机出处仅显示相关片段，编辑和撤权后旧按钮失效', () async {
    const excerpt = '小鹭工具终于上线了，还在等第一条反馈';
    await state.edit(
      (box) => box.addAll({'progressChat': true, 'reviewNotes': true}),
    );
    final ms = time.millisecondsSinceEpoch;
    Future<void> save(String body, int at) async {
      final result = await db.notesStore.mutate(
        (_) => [
          Note(
            id: 'progress',
            body: body,
            source: 'manual',
            createdAt: ms - 10,
            updatedAt: at,
          ),
        ],
      );
      expect(result['ok'], isTrue);
    }

    await save('$excerpt。奖金三万元。', ms - 2);
    final revision = await ReviewEvidence.progressRevision(
      raw,
      await state.read(),
      time,
    );
    expect(revision, isNotNull);
    Future<LocalAnswer> why() async => (await cc.respond(
      '为什么问',
      'why',
      review: progressReviewQuestion,
      reviewSource: 'progress-$revision',
    ))!;
    final card = await why();
    expect(card.text, contains('近期手工笔记'));
    expect(card.text, isNot(contains('小鹭工具')));
    final source = await tap(card, '查看出处');
    expect(source.text, '2027-01-08 · 近期手工笔记\n「$excerpt」');
    expect(source.usesNotes, isTrue);

    final stale = await why();
    await save('$excerpt。季度总结另写。', ms - 1);
    expect((await tap(stale, '查看出处')).text, contains('失效'));

    await save('$excerpt。奖金三万元。', ms - 2);
    final revoked = await why();
    await state.edit((box) => box['reviewNotes'] = false);
    expect((await tap(revoked, '查看出处')).text, contains('失效'));
    await state.edit((box) => box['reviewNotes'] = true);
    final disabled = await why();
    await state.edit((box) => box['enabled'] = false);
    expect((await tap(disabled, '查看出处')).text, contains('失效'));
    await state.edit((box) => box['enabled'] = true);
    final shown = await tap(await why(), '查看出处');
    expect((await tap(shown, '这条依据不对')).text, contains('收回'));
    expect(
      await ReviewEvidence.progressRevision(raw, await state.read(), time),
      isNull,
    );
    expect((await db.notesStore.loadState()).notes, hasLength(1));
  });

  test('G5 已归档的出处只在原话还可查阅时打开', () async {
    time = DateTime.now().add(const Duration(minutes: 1));
    await state.edit(
      (box) => box.addAll({'progressChat': true, 'reviewHistory': true}),
    );
    final history = PersistedChatHistorySource(rawStore: raw);
    await history.append(
      ChatHistoryEntry(
        id: 'progress',
        role: 'user',
        text: '小鹭工具终于上线了，还在等第一条反馈',
        createdAt: time,
      ),
    );
    final archive = (await history.archiveCurrent())!;
    final revision = await ReviewEvidence.progressRevision(
      raw,
      await state.read(),
      time,
    );
    expect(revision, isNotNull);
    Future<LocalAnswer> why() async => (await cc.respond(
      '为什么问',
      'why',
      review: progressReviewQuestion,
      reviewSource: 'progress-$revision',
    ))!;
    expect((await tap(await why(), '查看出处')).text, contains('近期归档对话'));
    final card = await why();
    await history.deleteArchive(archive.id);
    expect((await tap(card, '查看出处')).text, contains('失效'));
  });

  test('G3 只有明确收到进展才停止问候', () {
    for (final text in [
      '收到第一条反馈了',
      '我收到回执了',
      '小鹭工具已经收到第一条回复了',
      '我终于收到了评审结果！',
      '刚刚收到确认消息。',
      '小鹭工具已经收到反馈，解决了',
    ]) {
      expect(ReviewEvidence.stopsProgress(text), isTrue, reason: text);
    }
    for (final text in [
      '我仍没收到回复',
      '小鹭工具不一定已经收到反馈',
      '我可能已经收到回执',
      '小鹭工具已经收到评审结果？',
      '同事说已经收到确认消息',
      '我希望已经收到回复',
    ]) {
      expect(ReviewEvidence.stopsProgress(text), isFalse, reason: text);
    }
  });

  test('G3 S4 具名进展结束后，另一件事仍可核对，旧摘要不会复活', () async {
    final summary = await db.personalMemoryStore.save(
      title: '近期进展',
      content: '小鹭工具终于上线了，还在等第一条反馈。小鹭工具文档已经提交了，还在等评审结果。',
      allowedUses: [MemoryUse.backgroundReview, MemoryUse.proactiveChat],
    );
    time = DateTime.fromMillisecondsSinceEpoch(summary.updatedAt)
        .add(const Duration(minutes: 1));
    await state.edit((box) => box['progressChat'] = true);
    Future<ProgressEvidence?> evidence() async =>
        ReviewEvidence.progressEvidence(raw, await state.read(), time);
    expect(await evidence(), isNull);

    await cc.respond('小鹭工具已经收到第一条反馈了', 'resolved-tool');
    expect((await evidence())?.waitingFor, '评审结果');
    expect((await evidence())?.excerpt, contains('小鹭工具文档'));
    final box = await state.read();
    expect(box['progressStoppedAt'], isNull);
    expect(jsonEncode(box['progressTopicStops']), isNot(contains('小鹭工具')));

    final restarted = LocalConversation(db, now: clock);
    await restarted.respond('小鹭工具文档已经收到评审结果了', 'resolved-doc');
    expect(await evidence(), isNull);
  });

  test('P3 仅开启情绪关心时也能持久停用具名主题', () async {
    final history = PersistedChatHistorySource(rawStore: raw);
    await state.edit(
      (box) => box.addAll({
        'progressChat': false,
        'emotionChat': true,
        'reviewHistory': true,
        'reviewShifts': true,
      }),
    );
    for (final (index, text) in ['我很期待小鹭工具首发', '小鹭工具首发还没收到反馈'].indexed) {
      await history.append(
        ChatHistoryEntry(
          id: 'emotion-$index',
          role: 'user',
          text: text,
          createdAt: time.subtract(Duration(minutes: 2 - index)),
        ),
      );
    }
    Future<String?> cause(OutreachState current) async =>
        ReviewEvidence.recentEmotionShift(raw, await current.read(), time);
    expect(await cause(state), isNotNull);
    await cc.respond('小鹭工具首发已经收到反馈了', 'closure');
    expect(await cause(OutreachState(raw, now: clock)), isNull);
    expect((await state.read())['careStoppedAt'], isNull);
  });

  test('R3 用户明确要求只查本机历史一次，歧义时不猜且不打开后台许可', () async {
    final history = PersistedChatHistorySource(rawStore: raw);
    await history.append(
      ChatHistoryEntry(
        id: 'old-user',
        role: 'user',
        text: '我担心北辰公司的岗位需要长期出差。',
        createdAt: time,
      ),
    );
    expect(
      (await cc.respond('我之前说过北辰公司什么顾虑？', 'lookup-0'))?.text,
      contains('长期出差'),
    );
    expect((await state.read())['reviewHistory'], isNot(true));
    await state.edit((box) => box['reviewHistory'] = true);
    expect(
      (await cc.respond('我之前说过北辰公司什么顾虑？', 'lookup-1'))?.text,
      contains('长期出差'),
    );
    await state.edit((box) => box['reviewHistory'] = false);
    expect(
      (await cc.respond('我之前说过北辰公司什么顾虑？', 'lookup-2'))?.text,
      contains('长期出差'),
    );

    await state.edit((box) => box['reviewHistory'] = true);
    time = time.add(const Duration(minutes: 2));
    expect(await history.archiveCurrent(), isNotNull);
    await history.append(
      ChatHistoryEntry(
        id: 'second-user',
        role: 'user',
        text: '我担心北辰公司的岗位需要频繁出差。',
        createdAt: time.subtract(const Duration(minutes: 1)),
      ),
    );
    expect((await history.listArchives()), hasLength(1));
    expect(
      (await cc.respond('我之前说过北辰公司什么顾虑？', 'lookup-3'))?.text,
      contains('没有找到唯一'),
    );
  });

  test('R2 删除来源后，旧英语经历确认不能补写', () async {
    final history = PersistedChatHistorySource(rawStore: raw);
    const line = '上次加班影响了晚间英语学习';
    await history.append(
      ChatHistoryEntry(
        id: 'entry-id',
        role: 'user',
        text: line,
        createdAt: time,
      ),
    );
    final ask = await say(line);
    expect(await history.clear(), isTrue);
    final expired = await tap(ask, '保存并用于日程建议');
    expect(expired.text, contains('失效'));
    expect((await db.personalMemoryStore.loadState()).items, isEmpty);
  });

  test('R2 私密待遇只保存明确选中的字段，不自动授予使用权', () async {
    await state.edit((box) => box['autoExperiences'] = true);
    const line = '我收到北辰公司的录用通知了，底薪两万元，奖金三万元';
    expect(await cc.respond(line, 'ordinary'), isNull);
    final card = (await cc.respond('$line，之后想比较工作待遇', 'compare'))!;
    expect(card.text, isNot(contains('两万')));
    expect(card.text, isNot(contains('三万')));
    expect((await tap(card, '只保存底薪')).text, contains('保存到本机'));
    final records = (await db.personalMemoryStore.loadState()).items;
    expect(records, hasLength(2));
    final item = records.singleWhere((r) => r.privacy == MemoryPrivacy.private);
    expect(item.content, '底薪两万元');
    expect(item.enabled, isFalse);
    expect(item.allowedUses, isEmpty);
    expect(records.any((r) => r.content.contains('三万元')), isFalse);
  });

  test('R2 撤权、拒绝及机密混入时不写待遇', () async {
    await state.edit((box) => box['autoExperiences'] = true);
    const line = '我收到北辰公司的录用通知了，底薪两万元，之后想比较待遇';
    final choice = (await cc.respond(line, 'entry-1'))!;
    await tap(choice, '不保存待遇');
    expect((await cc.choose(choice, '只保存底薪')).text, contains('失效'));
    final second = (await cc.respond(line, 'entry-2'))!;
    await state.edit((box) => box['autoExperiences'] = false);
    expect((await tap(second, '只保存底薪')).text, contains('没有保存'));
    await state.edit((box) => box['autoExperiences'] = true);
    expect(await cc.respond('$line，验证码123456', 'entry-3'), isNull);
    expect((await db.personalMemoryStore.loadState()).items, hasLength(1));
  });

  test('R5 独立英语安排进入下周改期，可撤销并保留原时段', () async {
    time = DateTime(2027, 1, 10, 12); // 周日安排下周一。
    await english();
    final preview = await tap(await say('明天帮我找半小时学英语'), '试试 20:00');
    expect((await tap(preview, '确认安排')).text, contains('已安排'));
    Future<ScheduleEvent> study() async => (await db.scheduleStore.loadState())
        .events
        .singleWhere((e) => e.source == 'confirmedStudy');
    expect((await study()).originalStart, '2027-01-11 20:00');
    final moves = await tap(await say('下周晚上可能加班'), '看看早上');
    final chosen = await tap(
      moves,
      moves.actions.keys.firstWhere((key) => key.contains('01-11')),
    );
    final success = await tap(chosen, '确认调整');
    expect((await study()).startTime, '08:00');
    expect((await tap(success, '撤销调整')).text, contains('已撤销'));
    expect((await study()).startTime, '20:00');
    expect((await study()).originalStart, '2027-01-11 20:00');
  });

  test('AQ12 纠正后重开会话不沿用旧趋势，仍可自己安排英语', () async {
    final result = await db.scheduleStore.mutate(
      (rows) => [
        for (final day in ['2027-01-04', '2027-01-05', '2027-01-06'])
          ScheduleEvent(
            id: day,
            title: '英语学习',
            startDate: day,
            endDate: day,
            startTime: '20:00',
            endTime: '20:30',
            createdAt: 1,
            updatedAt: 1,
            source: 'confirmedStudy',
          ),
      ],
    );
    expect(result['ok'], isTrue);
    final moved = await db.scheduleStore.mutate(
      (rows) => [
        for (final row in rows)
          row.copyWith(startTime: '08:00', endTime: '08:30'),
      ],
    );
    expect(moved['ok'], isTrue);
    expect((await PlanView.read(db, time)).evidence, hasLength(3));
    expect((await say('明天帮我找半小时学英语')).text, contains('好几次'));
    final corrected = await say('只是最近加班，现在忙完了');
    expect(corrected.actions.keys, isNot(contains('保存并用于日程建议')));
    cc = LocalConversation(db, now: clock);
    expect((await say('明天帮我找半小时学英语')).text, isNot(contains('好几次')));
    await state.edit((box) => box['enabled'] = false);
    final preview = await tap(await say('明天帮我找半小时学英语'), '试试 08:00');
    expect((await tap(preview, '确认安排')).text, contains('已安排'));
    expect((await db.personalMemoryStore.loadState()).items, isEmpty);
    expect(posted, isEmpty);
  });

  test('AR6 纠正撤销勾选和旧确认，删除清除原因', () async {
    await english();
    final moves = await tap(await say('下周晚上可能加班'), '看看早上');
    final picked = await tap(moves, moves.actions.keys.first);
    await tap(await tap(picked, '怎么想到的？'), '跟加班无关');
    expect((await cc.choose(picked, '确认调整')).text, contains('失效'));
    expect(
      (await db.scheduleStore.loadState()).events.first.startTime,
      '20:00',
    );
    expect((await say('下周晚上可能加班')).actions, isEmpty);
  });
  test('AR1-AR4 首句不查空档，勾选后查看依据再确认，只改所选日期', () async {
    await english();
    final ask = await say('下周晚上可能加班');
    expect(ask.text, isNot(contains('08:00')));
    final moves = await tap(ask, '看看早上');
    expect(moves.actions.containsKey('确认调整'), false);
    final selected = await tap(
      moves,
      moves.actions.keys.firstWhere((key) => key.contains('01-14')),
    );
    final evidence = await tap(selected, '怎么想到的？');
    final back = await tap(evidence, '回到调整方案');
    expect((await tap(back, '确认调整')).text, contains('已调整 1 次'));
    expect(
      (await db.scheduleStore.loadState()).events.map((e) => e.startTime),
      ['20:00', '08:00'],
    );
  });
  test('AR 撤销仅恢复刚才选中的场次，重复点击失效', () async {
    await english();
    final moves = await tap(await say('下周晚上可能加班'), '看看早上');
    final chosen = await tap(moves, moves.actions.keys.first);
    final success = await tap(chosen, '确认调整');
    expect((await tap(success, '撤销调整')).text, contains('已撤销'));
    expect(
      (await db.scheduleStore.loadState()).events.every(
        (e) => e.startTime == '20:00',
      ),
      true,
    );
    expect((await cc.choose(success, '撤销调整')).text, contains('失效'));
  });
  test('AR12 方案展示后新增符合条件的场次，原选择整组失效', () async {
    await english();
    final all = await tap(await say('下周晚上可能加班'), '看看早上');
    final chosen = await tap(all, all.actions.keys.first);
    final id = await task('英语学习', day: '2027-01-15');
    await event(
      'friday',
      '20:00',
      '20:30',
      title: '英语学习',
      day: '2027-01-15',
      link: id,
    );
    final fresh = await tap(chosen, '确认调整');
    expect(fresh.actions.containsKey('确认调整'), false);
    expect(
      (await db.scheduleStore.loadState()).events.every(
        (e) => e.startTime == '20:00',
      ),
      true,
    );
  });
  test('AR5 AR12 其他日期被占整份草案作废，撤权后旧确认无效', () async {
    await english();
    final moves = await tap(await say('下周晚上可能加班'), '看看早上');
    final selected = await tap(
      moves,
      moves.actions.keys.lastWhere((key) => key.contains('01-14')),
    );
    await event('busy', '08:00', '12:00', day: '2027-01-12');
    final invalid = await tap(selected, '确认调整');
    expect(invalid.actions.containsKey('确认调整'), false);
    final reselect = await tap(
      invalid,
      invalid.actions.keys.firstWhere((key) => key.contains('01-14')),
    );
    await db.personalMemoryStore.forget(
      (await db.personalMemoryStore.loadState()).items.single,
    );
    await tap(reselect, '确认调整');
    expect((await db.scheduleStore.loadState()).events[1].startTime, '20:00');
  });
  test('AR7 AR8 AR10 AR11 AR13 不能从第三方推断，禁提重启有效，手动查看不解除', () async {
    await english();
    expect(await cc.respond('同事下周晚上可能加班', 'q'), isNull);
    final a = await say('下周晚上可能加班');
    await tap(a, '以后别主动提');
    cc = LocalConversation(db, now: clock);
    expect((await say('查看英语改期经历')).text, contains('加班'));
    expect((await say('下周晚上可能加班')).actions, isEmpty);
    expect(await PersistedChatHistorySource(rawStore: raw).clear(), isTrue);
    expect((await say('查看英语改期经历')).text, isNot(contains('加班')));
  });
}
