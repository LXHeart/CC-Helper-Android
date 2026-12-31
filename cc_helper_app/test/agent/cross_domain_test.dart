// ============================================================================
// test/agent/cross_domain_test.dart —— P1-5 跨域联动
// ----------------------------------------------------------------------------
// 依据：research_notes/cc-helper-review-20261209/report.md P1-5 + 任务派发。
//
//
// · 纯规则：物品候选窗口（3 天内 / 已过期 / 已处理 / 已「先别提醒」）；
// 逾期判定（昨日进、今日与已完成不进）；习惯中断（满 3 天进、2 天不进、
// 从未打卡不进；文案只陈述事实、不评价）；
// · 引擎：扫描只记联动记录**不写待办**、重复扫描不产生重复记录；
// 确认 → 待办经命令层落库 + 记录置已确认；一键撤销 → 待办删除 +
// 记录置已撤销；忽略 → 同一到期日不再重复建议；开关全关 → 三条全停；
// · 简报：逾期块置顶在第一位、习惯中断块中性呈现、附加块读失败不炸简报；
// · 持久：联动记录跨仓储实例可查（主信封）、同 id 保存是 upsert；
// · 开关：默认全开、显式关被尊重。
// ============================================================================

import 'package:cc_helper_app/agent/briefing.dart';
import 'package:cc_helper_app/agent/cross_domain.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/envelope.dart'
    show CheckIn, Habit, StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

String _day(int offset) {
  final date = DateTime.now().add(Duration(days: offset));
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}

Future<StorageSession> _session(FakeRawStore store) async {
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

ExpiryRecord _item({
  required String id,
  required String name,
  String? directExpiryDate,
  String? handledAt,
  String? ackAt,
}) {
  return ExpiryRecord(
    id: id,
    name: name,
    categoryId: 'c_food',
    categoryName: '食品',
    directExpiryDate: directExpiryDate,
    handledAt: handledAt,
    ackAt: ackAt,
  );
}

CrossDomainEngine _engine(
  ToolServices services,
  CrossDomainLinkStore links, {
  CrossDomainSettings settings = const CrossDomainSettings(),
}) {
  return CrossDomainEngine(
    services: services,
    links: links,
    settings: settings,
  );
}

void main() {
  setUp(() {
    setDB(null);
  });

  group('纯规则 · 物品候选（3 天内到期）', () {
    test('2 天后到期进、4 天后不进、已过期不进', () {
      final today = DateTime.now();
      final items = <ExpiryRecord>[
        _item(id: 'a', name: '牛奶', directExpiryDate: _day(2)),
        _item(id: 'b', name: '面包', directExpiryDate: _day(4)),
        _item(id: 'c', name: '酸奶', directExpiryDate: _day(-1)),
        _item(id: 'd', name: '鸡蛋', directExpiryDate: _day(0)),
        _item(id: 'e', name: '无日期'),
      ];
      final found = expiryTodoCandidates(items, today);
      expect(found.map((item) => item.id), <String>[
        'd',
        'a',
      ], reason: '今天到期与 2 天后到期进候选，按剩余天数升序');
    });

    test('已处理与已「先别提醒」的不进候选', () {
      final today = DateTime.now();
      final items = <ExpiryRecord>[
        _item(
          id: 'a',
          name: '牛奶',
          directExpiryDate: _day(1),
          handledAt: '2026-01-01',
        ),
        _item(
          id: 'b',
          name: '面包',
          directExpiryDate: _day(1),
          ackAt: '2026-01-01',
        ),
      ];
      expect(expiryTodoCandidates(items, today), isEmpty);
    });
  });

  group('纯规则 · 逾期与习惯中断', () {
    test('逾期：昨日进、今日不进、已完成不进', () {
      final today = _day(0);
      final todos = <TodoRecord>[
        TodoRecord(id: 't1', title: '旧任务', dueDate: _day(-1)),
        TodoRecord(id: 't2', title: '今天的', dueDate: today),
        TodoRecord(id: 't3', title: '已完成', dueDate: _day(-2), completedAt: 1),
        const TodoRecord(id: 't4', title: '没定日期'),
      ];
      expect(overdueTodos(todos, today).map((todo) => todo.id), <String>['t1']);
    });

    test('习惯中断：满 3 天进、2 天不进、从未打卡不进', () {
      final today = _day(0);
      final habits = <Habit>[
        const Habit(id: 'h1', name: '晨跑', createdAtLocalDay: '2026-01-01'),
        const Habit(id: 'h2', name: '阅读', createdAtLocalDay: '2026-01-01'),
        const Habit(id: 'h3', name: '冥想', createdAtLocalDay: '2026-01-01'),
      ];
      final checkins = <CheckIn>[
        CheckIn(habitId: 'h1', dateKey: _day(-4), updatedAt: 1),
        CheckIn(habitId: 'h2', dateKey: _day(-3), updatedAt: 1),
      ];
      expect(
        habitBreakCandidates(habits, checkins, today).map((h) => h.id),
        <String>['h1'],
        reason: 'h1 缺了 3 天（-3/-2/-1），h2 只缺 2 天，h3 从未打卡不是中断',
      );
    });

    test('习惯中断文案只陈述事实，不评价、不催促', () {
      final today = _day(0);
      const habit = Habit(
        id: 'h1',
        name: '晨跑',
        createdAtLocalDay: '2026-01-01',
      );
      final checkins = <CheckIn>[
        CheckIn(habitId: 'h1', dateKey: _day(-4), updatedAt: 1),
      ];
      final detail = habitBreakDetail(habit, checkins, today);
      expect(detail, contains('最近一次打卡是 ${_day(-4)}'));
      expect(detail, contains('3 天没有打卡记录'));
      for (final word in <String>['坚持', '懈怠', '加油', '别偷懒', '退步']) {
        expect(detail.contains(word), isFalse, reason: '中性事实提示不含评价词「$word」');
      }
    });
  });

  group('引擎 · 规则 ① 建议 + 确认 + 撤销', () {
    test('扫描只记联动记录、不写待办；重复扫描不重复记', () async {
      final session = await _session(FakeRawStore());
      addTearDown(() => setDB(null));
      final services = buildPersistedToolServices(session: session);
      await services.expiry.add(
        _item(id: 'milk', name: '牛奶', directExpiryDate: _day(2)),
      );
      final links = MemoryCrossDomainLinkStore();
      final engine = _engine(services, links);

      final first = await engine.scanExpirySuggestions();
      expect(first, hasLength(1));
      expect(first.single.status, CrossDomainLinkStatus.suggested);
      expect(first.single.sourceName, '牛奶');
      // ⚠️ 建议本身不写待办。
      expect(await services.todo.list(), isEmpty);

      final second = await engine.scanExpirySuggestions();
      expect(second, hasLength(1));
      expect((await links.list()), hasLength(1), reason: '重复扫描是 upsert，不产生第二条');
    });

    test('确认 → 待办经命令层落库；撤销 → 待办删除、记录置已撤销', () async {
      final session = await _session(FakeRawStore());
      addTearDown(() => setDB(null));
      final services = buildPersistedToolServices(session: session);
      await services.expiry.add(
        _item(id: 'milk', name: '牛奶', directExpiryDate: _day(2)),
      );
      final links = MemoryCrossDomainLinkStore();
      final engine = _engine(services, links);
      final suggestion = (await engine.scanExpirySuggestions()).single;

      final confirmed = await engine.confirm(suggestion.id);
      expect(confirmed.ok, isTrue);
      expect(confirmed.link?.status, CrossDomainLinkStatus.confirmed);
      final todos = await services.todo.list();
      expect(todos, hasLength(1));
      expect(todos.single.title, '处理即将到期：牛奶');
      expect(todos.single.dueDate, _day(2));
      expect(confirmed.targetTodoId, todos.single.id);

      final undone = await engine.undo(suggestion.id);
      expect(undone.ok, isTrue);
      expect(undone.link?.status, CrossDomainLinkStatus.undone);
      expect(await services.todo.list(), isEmpty, reason: '一键撤销删掉生成的待办');
      // 再次撤销应如实拒绝（已是 undone）。
      expect((await engine.undo(suggestion.id)).ok, isFalse);
    });

    test('CC-0178 两个引擎重叠确认同一联动只生成一个待办', () async {
      final session = await _session(FakeRawStore());
      addTearDown(() => setDB(null));
      final services = buildPersistedToolServices(session: session);
      await services.expiry.add(_item(id: 'milk', name: '牛奶', directExpiryDate: _day(1)));
      final links = PersistedCrossDomainLinkRepository(session: session);
      final engine = _engine(services, links);
      final id = (await engine.scanExpirySuggestions()).single.id;
      final results = await Future.wait([
        engine.confirm(id),
        _engine(services, PersistedCrossDomainLinkRepository(session: session)).confirm(id),
      ]);
      final target = (await services.todo.list()).single.id;
      expect(results.where((r) => r.ok).single.targetTodoId, target);
      expect(results.where((r) => !r.ok).single.message, contains('不用重复确认'));
      expect((await links.find(id))!.targetTodoId, target);
    });

    for (final field in ['title', 'dueISO', 'note', 'done']) {
      test('CC-0180 修改 $field 后取消撤销保留待办，确认期间再改也不会删除', () async {
        final session = await _session(FakeRawStore());
        addTearDown(() => setDB(null));
        final services = buildPersistedToolServices(session: session);
        await services.expiry.add(_item(id: 'milk', name: '牛奶', directExpiryDate: _day(1)));
        final links = PersistedCrossDomainLinkRepository(session: session);
        final engine = _engine(services, links);
        final id = (await engine.scanExpirySuggestions()).single.id;
        final target = (await engine.confirm(id)).targetTodoId!;
        final commands = services.todoCommands!;
        final change = field == 'done' ? await commands.complete(target)
            : await commands.edit(target, {field: field == 'dueISO' ? _day(3) : '已修改'});
        expect(change.ok, isTrue);
        final before = await commands.store.load();
        var prompts = 0;
        expect((await engine.undo(id, confirmChanged: (lines) async {
          prompts++;
          expect(lines, hasLength(1));
          return false;
        })).ok, isFalse);
        expect(prompts, 1);
        expect(await commands.store.load(), before);
        expect((await links.find(id))!.status, CrossDomainLinkStatus.confirmed);
        final raced = await engine.undo(id, confirmChanged: (lines) async {
          if (field == 'done') {
            expect((await commands.uncomplete(target)).ok, isTrue);
          }
          expect((await commands.edit(target, {'note': '再次修改'})).ok, isTrue);
          return true;
        });
        expect(raced.ok, isFalse);
        expect((await commands.store.load()).single['note'], '再次修改');
        expect((await engine.undo(id, confirmChanged: (_) async => true)).ok, isTrue);
        expect(await commands.store.load(), isEmpty);
      });
    }

    test('CC-0178 联动写入失败后重新确认，只关联原待办，撤销不会误删同名待办', () async {
      final raw = FakeRawStore();
      final session = await _session(raw);
      addTearDown(() => setDB(null));
      final services = buildPersistedToolServices(session: session);
      await services.expiry.add(
        _item(id: 'milk', name: '牛奶', directExpiryDate: _day(1)),
      );
      await services.todoCommands!.add(
        title: expiryTodoTitle('牛奶'),
        dueISO: _day(1),
      );
      final manualId = (await services.todo.list()).single.id;
      final links = PersistedCrossDomainLinkRepository(session: session);
      final engine = _engine(services, links);
      final suggestion = (await engine.scanExpirySuggestions()).single;
      raw.failWriteKeys.add(StorageKeys.main);
      final failed = await engine.confirm(suggestion.id);
      expect(failed.ok, isFalse);
      expect(failed.message, contains('待办已保存'));
      raw.failWriteKeys.clear();
      final written = await services.todo.list();
      expect(written, hasLength(2));
      final linkedId = written.singleWhere((t) => t.id != manualId).id;
      final retried = await engine.confirm(suggestion.id);
      expect(retried.ok, isTrue);
      expect(retried.targetTodoId, linkedId);
      expect(await services.todo.list(), hasLength(2));
      expect((await engine.undo(suggestion.id)).ok, isTrue);
      expect((await services.todo.list()).single.id, manualId);
    });

    test('忽略后同一到期日不再重复建议', () async {
      final session = await _session(FakeRawStore());
      addTearDown(() => setDB(null));
      final services = buildPersistedToolServices(session: session);
      await services.expiry.add(
        _item(id: 'milk', name: '牛奶', directExpiryDate: _day(1)),
      );
      final links = MemoryCrossDomainLinkStore();
      final engine = _engine(services, links);
      final suggestion = (await engine.scanExpirySuggestions()).single;
      expect((await engine.dismiss(suggestion.id)).ok, isTrue);
      expect(await engine.scanExpirySuggestions(), isEmpty);
      expect(await services.todo.list(), isEmpty);
    });

    for (final operation in ['删除', '处理', '暂停', '改期', '更名']) {
      test('来源物品$operation后旧联动不能新增待办', () async {
        final session = await _session(FakeRawStore());
        addTearDown(() => setDB(null));
        final services = buildPersistedToolServices(session: session);
        final item = await services.expiry.add(
          _item(id: 'milk', name: '牛奶', directExpiryDate: _day(2)),
        );
        final links = PersistedCrossDomainLinkRepository(session: session);
        final engine = _engine(services, links);
        final old = (await engine.scanExpirySuggestions()).single;
        if (operation == '删除') {
          await services.expiry.remove(item.id);
        } else {
          await services.expiry.update(switch (operation) {
            '处理' => item.copyWith(handledAt: _day(0)),
            '暂停' => item.copyWith(ackAt: _day(0)),
            '改期' => item.copyWith(directExpiryDate: _day(3)),
            _ => item.copyWith(name: '酸奶'),
          });
        }
        final result = await engine.confirm(
          old.id,
          expectedName: old.sourceName,
        );
        expect(result.ok, isFalse);
        expect(await services.todo.list(), isEmpty);
        expect(
          (await engine.confirm(old.id, expectedName: old.sourceName)).ok,
          isFalse,
        );
        expect(await services.todo.list(), isEmpty);
        final pending = (await links.list()).where(
          (l) => l.status == CrossDomainLinkStatus.suggested,
        );
        if (operation == '更名' || operation == '改期') {
          final fresh = pending.single;
          expect(fresh.sourceDate, operation == '改期' ? _day(3) : _day(2));
          expect(fresh.sourceName, operation == '更名' ? '酸奶' : '牛奶');
          expect(
            (await engine.confirm(fresh.id, expectedName: fresh.sourceName)).ok,
            isTrue,
          );
          final todo = (await services.todo.list()).single;
          expect(todo.title, expiryTodoTitle(fresh.sourceName));
          expect(todo.dueDate, fresh.sourceDate);
        } else {
          expect(pending, isEmpty);
        }
      });
    }

    test('确认不存在的建议如实失败，不写待办', () async {
      final session = await _session(FakeRawStore());
      addTearDown(() => setDB(null));
      final services = buildPersistedToolServices(session: session);
      final engine = _engine(services, MemoryCrossDomainLinkStore());
      expect((await engine.confirm('cd-nope')).ok, isFalse);
      expect(await services.todo.list(), isEmpty);
    });
  });

  group('引擎 · 开关', () {
    test('三开关全关 → 扫描与简报附加块全停', () async {
      final session = await _session(FakeRawStore());
      addTearDown(() => setDB(null));
      final services = buildPersistedToolServices(session: session);
      await services.expiry.add(
        _item(id: 'milk', name: '牛奶', directExpiryDate: _day(1)),
      );
      await services.todo.add(
        TodoRecord(id: '', title: '旧任务', dueDate: _day(-1)),
      );
      const off = CrossDomainSettings(
        expiryTodo: false,
        overdueBriefing: false,
        habitBreak: false,
      );
      final engine = _engine(
        services,
        MemoryCrossDomainLinkStore(),
        settings: off,
      );
      expect(await engine.scanExpirySuggestions(), isEmpty);
      expect(await engine.briefingExtras(_day(0)), isEmpty);
    });

    test('开关默认全开；偏好显式关被尊重', () {
      expect(const CrossDomainSettings().expiryTodo, isTrue);
      expect(const CrossDomainSettings().overdueBriefing, isTrue);
      expect(const CrossDomainSettings().habitBreak, isTrue);
      final prefs = MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.linkExpiryTodo: false,
      });
      final settings = CrossDomainSettings.fromPrefs(prefs);
      expect(settings.expiryTodo, isFalse);
      expect(settings.overdueBriefing, isTrue, reason: '未设置的开关默认开');
      expect(SettingsPrefKeys.linkExpiryTodo, 'cc_helper.link_expiry_todo');
      expect(
        SettingsPrefKeys.linkOverdueBriefing,
        'cc_helper.link_overdue_briefing',
      );
      expect(SettingsPrefKeys.linkHabitBreak, 'cc_helper.link_habit_break');
    });
  });

  group('引擎 · 简报附加块（规则 ②③）', () {
    test('逾期块置顶在第一位；习惯中断块中性呈现', () async {
      final session = await _session(FakeRawStore());
      addTearDown(() => setDB(null));
      final services = buildPersistedToolServices(session: session);
      await services.todo.add(
        TodoRecord(id: '', title: '交水电费', dueDate: _day(-1)),
      );
      await session.service.habitsStore.mutate((habits, checkins) {
        return (
          habits: <Habit>[
            ...habits,
            const Habit(id: 'h1', name: '晨跑', createdAtLocalDay: '2026-01-01'),
          ],
          checkins: <CheckIn>[
            ...checkins,
            CheckIn(habitId: 'h1', dateKey: _day(-4), updatedAt: 1),
          ],
        );
      });
      final links = MemoryCrossDomainLinkStore();
      final engine = _engine(services, links);
      final builder = LocalBriefingBuilder(
        services: services,
        frequency: _NeverSentFrequency(),
        extrasProvider: engine.briefingExtras,
      );
      final briefing = await builder.build();
      expect(briefing.items.first.title, '待办逾期提醒');
      expect(briefing.items.first.detail, contains('已逾期 1 项'));
      expect(briefing.items.first.pinned, isTrue);
      final habitItem = briefing.items.firstWhere(
        // ⚠️ P1-4 运动块也是 route 'habits'，按标题区分联动习惯中断块。
        (item) => item.title == '习惯打卡',
      );
      expect(habitItem.detail, contains('最近一次打卡是'));
      expect(briefing.items.length, 8, reason: '六块标准 + 逾期置顶 + 习惯提示');
    });

    test('附加块读失败 → 简报如实标「读取失败」，其余六块照常', () async {
      final session = await _session(FakeRawStore());
      addTearDown(() => setDB(null));
      final services = buildPersistedToolServices(session: session);
      final builder = LocalBriefingBuilder(
        services: services,
        frequency: _NeverSentFrequency(),
        extrasProvider: (_) async => throw StateError('读失败'),
      );
      final briefing = await builder.build();
      expect(briefing.items.length, 7, reason: '六块标准 + 1 块读失败');
      expect(briefing.items.last.title, '联动提醒');
      expect(briefing.items.last.detail, BriefingCopy.readFailed);
      expect(briefing.items.last.state, BriefingBlockState.failed);
    });

    test('习惯读取失败仍展示逾期待办，只为成功项记录联动', () async {
      final raw = FakeRawStore();
      final session = await _session(raw);
      addTearDown(() => setDB(null));
      final services = buildPersistedToolServices(session: session);
      await services.todo.add(
        TodoRecord(id: '', title: '交水电费', dueDate: _day(-1)),
      );
      raw.failReadKeys.add(StorageKeys.habits);
      final links = MemoryCrossDomainLinkStore();
      final engine = _engine(services, links);
      final extras = await engine.briefingExtras(_day(0));
      expect(extras.first.pinned, isTrue);
      expect(extras.first.detail, contains('交水电费'));
      expect(extras.last.title, '习惯打卡');
      expect(extras.last.detail, BriefingCopy.readFailed);
      expect(extras.last.state, BriefingBlockState.failed);
      await engine.recordBriefingLinks(_day(0), extras);
      expect((await links.list()).single.rule, CrossDomainRule.overdueBriefing);
    });

    test('recordBriefingLinks 记 noted 记录，重复记不翻倍', () async {
      final session = await _session(FakeRawStore());
      addTearDown(() => setDB(null));
      final services = buildPersistedToolServices(session: session);
      await services.todo.add(
        TodoRecord(id: '', title: '交水电费', dueDate: _day(-1)),
      );
      final links = MemoryCrossDomainLinkStore();
      final engine = _engine(services, links);
      final today = _day(0);
      final extras = await engine.briefingExtras(today);
      await engine.recordBriefingLinks(today, extras);
      await engine.recordBriefingLinks(today, extras);
      final recorded = await links.list();
      expect(recorded, hasLength(1));
      expect(recorded.single.status, CrossDomainLinkStatus.noted);
      expect(recorded.single.rule, CrossDomainRule.overdueBriefing);
    });
  });

  group('持久联动记录仓储', () {
    test('跨仓储实例可查；同 id 保存是 upsert', () async {
      final session = await _session(FakeRawStore());
      addTearDown(() => setDB(null));
      final repo = PersistedCrossDomainLinkRepository(session: session);
      final link = CrossDomainLink(
        id: 'cd-expiry_todo-milk-2030-01-01',
        rule: CrossDomainRule.expiryTodo,
        status: CrossDomainLinkStatus.suggested,
        sourceId: 'milk',
        sourceName: '牛奶',
        detail: '「牛奶」2030-01-01 到期，还剩 2 天。',
        dateKey: _day(0),
        createdAtMs: 1,
        sourceDate: '2030-01-01',
      );
      await repo.save(link);
      await repo.save(link.copyWith(status: CrossDomainLinkStatus.dismissed));
      // 新实例、同一会话 → 仍查得到（主信封落盘）。
      final again = PersistedCrossDomainLinkRepository(session: session);
      final found = await again.list();
      expect(found, hasLength(1), reason: '同 id 两次保存是 upsert');
      expect(found.single.status, CrossDomainLinkStatus.dismissed);
      expect(await again.find(link.id), isNotNull);
    });

    test('脏记录跳过不炸整表；JSON 往返无损', () {
      const link = CrossDomainLink(
        id: 'cd-x',
        rule: CrossDomainRule.habitBreak,
        status: CrossDomainLinkStatus.noted,
        sourceId: 'h1',
        sourceName: '晨跑',
        detail: '「晨跑」最近一次打卡是 2026-01-01，之后 3 天没有打卡记录。',
        dateKey: '2026-01-05',
        createdAtMs: 7,
        sourceDate: '2026-01-05',
      );
      expect(CrossDomainLink.fromJson(link.toJson())?.id, link.id);
      expect(
        CrossDomainLink.fromJson(<String, Object>{'rule': 'nope'}),
        isNull,
      );
      expect(CrossDomainLink.fromJson('not-a-map'), isNull);
    });
  });

  group('标题与卡片', () {
    test('建议待办标题总长 ≤ 50 字（超长物品名截断）', () {
      final longName = '超长物品名' * 20;
      expect(expiryTodoTitle(longName).length, lessThanOrEqualTo(50));
      expect(expiryTodoTitle('牛奶'), '处理即将到期：牛奶');
    });

    test('建议卡带确认 / 忽略两个动作，确认成功卡带撤销动作', () {
      final link = CrossDomainLink(
        id: 'cd-expiry_todo-milk-2030-01-01',
        rule: CrossDomainRule.expiryTodo,
        status: CrossDomainLinkStatus.suggested,
        sourceId: 'milk',
        sourceName: '牛奶',
        detail: '「牛奶」2030-01-01 到期，还剩 2 天。',
        dateKey: _day(0),
        createdAtMs: 1,
        sourceDate: '2030-01-01',
      );
      final card = crossDomainSuggestionCard(link);
      expect(card.actions.map((action) => action.id), <String>[
        'link_confirm',
        'link_dismiss',
      ]);
      expect(card.actions.first.payload['linkId'], link.id);
      final confirmed = crossDomainConfirmedCard(
        link.copyWith(status: CrossDomainLinkStatus.confirmed),
      );
      expect(confirmed.actions.map((action) => action.id), <String>[
        'link_undo',
      ]);
    });
  });
}

/// 从不标记已发的频控（单测用）。
class _NeverSentFrequency implements BriefingFrequency {
  @override
  Future<bool> alreadySent(String dateKey) async => false;

  @override
  Future<void> markSent(String dateKey) async {}
}
