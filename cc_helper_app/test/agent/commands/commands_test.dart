// ============================================================================
// test/agent/commands/commands_test.dart —— 权威命令层（批 9 S1 · §2.4）
// ----------------------------------------------------------------------------
// 依据：工程设计 §2.4（统一权威写入口）+ 需求稿 §9.3「同源落库」+ AUX-AC-31
//       （两入口**同因失败**：校验只在命令层一份）+ §7 S1「六域命令层校验单测」。
//
// 【覆盖】
//   T1  todo add / edit 校验（L1 错误码沿用）+ v2 形状落库（revision 初始 1）；
//   T2  edit 的 **revision bump 只在显式改期**（dueDate / dueTime 真变了）；
//   T3  complete 幂等（already_done 不重写不再生）+ undoComplete 回滚下一期；
//   T4  setReminder 不 bump revision；resolveReminderAmbiguity 写 occurrence；
//   T5  notes add / append / update / delete 校验（码点上限 / 不偷裁 / 同因失败）；
//   H1  habit create / rename 校验（trim 1~30 码点单行）+ checkIn 唯一性 / 幂等 +
//       uncheckToday / delete 连带打卡（原子）；
//   P1  ReminderPlanning 注入 → 命令结果附带确定性计划（过点 → unplanned）。
//
// 【同因失败断言（AUX-AC-31）】两入口 = 同一命令对象 → 码表逐值一致。
// ============================================================================

import 'package:cc_helper_app/agent/commands/command_outcome.dart';
import 'package:cc_helper_app/agent/commands/habit_commands.dart';
import 'package:cc_helper_app/agent/commands/notes_commands.dart';
import 'package:cc_helper_app/agent/commands/todo_commands.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_raw_store.dart';

/// 受控时钟（2026-11-26 02:00 UTC = 本地 10:00，UTC+8）。
DateTime _fixedNow() => DateTime.utc(2026, 11, 26, 2, 0);

/// 测试注入的提醒规划（固定设置 + 固定偏移 zone）。
class _FixedPlanning implements ReminderPlanning {
  @override
  ReminderGlobalSettings settings() =>
      const ReminderGlobalSettings(defaultLead: '1d', dndEnabled: false);

  @override
  ReminderZone zone() => const FixedOffsetZone(offsetMinutes: 8 * 60);
}

TodoCommands _todoCommands(TodoStore store, {ReminderPlanning? planning}) {
  coreNow = _fixedNow;
  return TodoCommands(store, reminderPlanning: planning);
}

/// 取库里第一条任务的 id（断言辅助）。
Future<String?> _findId(TodoCommands commands) async {
  final r = await commands.store.loadState();
  return r.tasks.isEmpty ? null : r.tasks.first['id'] as String;
}

/// 取命令结果里任务的 deadlineRevision（断言辅助）。
int _revisionOf(CommandOutcome r) =>
    ((r.data! as Map<String, dynamic>)['task']! as Map<String, dynamic>)['deadlineRevision']!
        as int;

void main() {
  setUp(() {
    setDB(null);
    coreNow = DateTime.now;
  });

  group('T1 todo add / edit 校验 + v2 形状', () {
    test('标题空 → title_empty（L1 错误码沿用；不落库）', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      final r = await commands.add(title: '   ');
      expect(r.ok, isFalse);
      expect(r.reason, 'title_empty');
      expect(store.has('shelf-life-manager-v1_todo'), isFalse, reason: '校验失败不写盘');
    });

    test('dueTime 形状非法 → due_time_invalid；合法 → v2 四字段齐全', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      final bad = await commands.add(title: '买菜', dueTime: '25:99');
      expect(bad.ok, isFalse);
      expect(bad.reason, 'due_time_invalid');

      final good = await commands.add(
        title: '买菜',
        dueISO: '2030-06-20',
        dueTime: '19:00',
        reminder: <String, dynamic>{'mode': 'offset', 'offset': '1h', 'sound': 'inherit'},
      );
      expect(good.ok, isTrue);
      final task = (good.data! as Map<String, dynamic>)['task']! as Map<String, dynamic>;
      expect(task['dueTime'], '19:00');
      expect(task['deadlineRevision'], 1, reason: '新建 revision 初始 1');
      expect((task['reminder']! as Map<String, dynamic>)['mode'], 'offset');
      expect(task['ledger'], isNull, reason: 'S1 不建账（账归 S4 排程生命周期）');
    });

    test('reminder 形状非法 → reminder_invalid（集外 mode / offset）', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      final badMode = await commands.add(
        title: '买菜',
        reminder: <String, dynamic>{'mode': '每小时'},
      );
      expect(badMode.reason, 'reminder_invalid');
      final badOffset = await commands.add(
        title: '买菜',
        reminder: <String, dynamic>{'mode': 'offset', 'offset': '3d'},
      );
      expect(badOffset.reason, 'reminder_invalid');
    });
  });

  group('T2 revision bump（**仅显式改期**；PRO-AC-42）', () {
    Future<TodoCommands> withSeededTask(FakeRawStore store) async {
      final commands = _todoCommands(TodoStore(rawStore: store));
      await commands.add(title: '买菜', dueISO: '2030-06-20', dueTime: '19:00');
      return commands;
    }

    test('改 dueISO → +1；改 dueTime → +1；只改标题 → 不变', () async {
      final store = FakeRawStore();
      final commands = await withSeededTask(store);

      final rename = await commands.edit(
        (await _findId(commands))!,
        <String, dynamic>{'title': '买菜 x2'},
      );
      expect(rename.ok, isTrue);
      expect(_revisionOf(rename), 1, reason: '**只改标题不 bump**');

      final reschedule = await commands.edit(
        (await _findId(commands))!,
        <String, dynamic>{'dueISO': '2030-07-01'},
      );
      expect(reschedule.ok, isTrue);
      expect(_revisionOf(reschedule), 2, reason: '**显式改 dueDate → +1**');

      final retime = await commands.edit(
        (await _findId(commands))!,
        <String, dynamic>{'dueTime': '20:30'},
      );
      expect(retime.ok, isTrue);
      expect(_revisionOf(retime), 3, reason: '**显式改 dueTime → +1**');
    });

    test('写**相同的** dueISO → 不 bump（值没变 = 非显式改期）', () async {
      final store = FakeRawStore();
      final commands = await withSeededTask(store);
      final id = (await _findId(commands))!;
      final same = await commands.edit(id, <String, dynamic>{'dueISO': '2030-06-20'});
      expect(same.ok, isTrue);
      expect(_revisionOf(same), 1, reason: '相同截止的普通编辑不新增次数（PRO-AC-49 尾句）');
    });

    test('deadlineRevision / ledger 不许经 patch 直改（唯一入口是改期语义）', () async {
      final store = FakeRawStore();
      final commands = await withSeededTask(store);
      final r = await commands.edit(
        (await _findId(commands))!,
        <String, dynamic>{'deadlineRevision': 99, 'ledger': <String, dynamic>{'state': 'consumed'}},
      );
      expect(r.ok, isTrue);
      expect(_revisionOf(r), 1, reason: '直改被剥除');
      expect((r.data! as Map<String, dynamic>)['task']['ledger'], isNull);
    });

  });

  group('T3 complete 幂等 / undoComplete', () {
    test('重复任务完成生成**唯一一条**下一期；重放完成已删对象 → not_found', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      final created = await commands.add(title: '跑步', dueISO: '2030-06-20', repeat: 'weekly');
      final id = ((created.data! as Map<String, dynamic>)['task']
          as Map<String, dynamic>)['id']! as String;

      final done = await commands.complete(id);
      expect(done.ok, isTrue);
      final generatedId =
          (done.data! as Map<String, dynamic>)['generatedId'] as String?;
      expect(generatedId, isNotNull, reason: '每周任务 → 生成下一期');

      // 下一期独立账：revision 1、无 ledger。
      final state = await commands.store.loadState();
      final next = state.tasks.firstWhere((t) => t['id'] == generatedId);
      expect(next['deadlineRevision'], 1);

      // 重放完成（同一 id，已完成）→ already_done（幂等，不重写、不再生）。
      final replay = await commands.complete(id);
      expect(replay.ok, isFalse);
      expect(replay.reason, 'already_done');
      final after = await commands.store.loadState();
      expect(after.tasks.where((t) => t['repeat'] == 'weekly').length, 2,
          reason: '**不多生**（本期 + 唯一一条下一期）');

      // 删除后重放 → not_found（PRO-AC-56：无对象复活）。
      await commands.delete(id);
      final gone = await commands.complete(id);
      expect(gone.ok, isFalse);
      expect(gone.reason, CommandOutcome.reasonNotFound);
    });

    test('undoComplete：连同下一期一并撤销', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      final created = await commands.add(title: '跑步', dueISO: '2030-06-20', repeat: 'weekly');
      final id = ((created.data! as Map<String, dynamic>)['task']
          as Map<String, dynamic>)['id']! as String;
      final done = await commands.complete(id);
      final generatedId = (done.data! as Map<String, dynamic>)['generatedId'] as String?;

      final undo = await commands.undoComplete(id, generatedId: generatedId);
      expect(undo.ok, isTrue);
      final state = await commands.store.loadState();
      expect(state.tasks.where((t) => t['id'] == generatedId).length, 0,
          reason: '下一期一并撤销');
      final restored = state.tasks.firstWhere((t) => t['id'] == id);
      expect(restored['done'], isFalse);
    });
  });

  group('T4 setReminder / resolveReminderAmbiguity', () {
    test('setReminder 不 bump revision（PRO-AC-42）；显式 off 与未配置区分', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      final created = await commands.add(title: '买菜', dueISO: '2030-06-20', dueTime: '19:00');
      final id = ((created.data! as Map<String, dynamic>)['task']
          as Map<String, dynamic>)['id']! as String;

      final set = await commands.setReminder(
        id,
        <String, dynamic>{'mode': 'offset', 'offset': '10m', 'sound': 'silent'},
      );
      expect(set.ok, isTrue);
      final task = (set.data! as Map<String, dynamic>)['task'] as Map<String, dynamic>;
      expect(task['deadlineRevision'], 1, reason: '**只改提醒配置 → 不 +1**');
      expect((task['reminder']! as Map<String, dynamic>)['sound'], 'silent');

      final off = await commands.setReminder(id, <String, dynamic>{'mode': 'off'});
      final offTask = (off.data! as Map<String, dynamic>)['task'] as Map<String, dynamic>;
      expect((offTask['reminder']! as Map<String, dynamic>)['mode'], 'off',
          reason: '**显式关闭**照保存');

      final unset = await commands.setReminder(id, null);
      final unsetTask = (unset.data! as Map<String, dynamic>)['task'] as Map<String, dynamic>;
      expect(unsetTask['reminder'], isNull, reason: '**未配置**（与 off 区分，U16）');
    });

    test('resolveReminderAmbiguity：occurrence 必须 1|2；未配置 → reminder_not_configured',
        () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store));
      final created = await commands.add(title: '买菜', dueISO: '2030-06-20', dueTime: '19:00');
      final id = ((created.data! as Map<String, dynamic>)['task']
          as Map<String, dynamic>)['id']! as String;

      final bad = await commands.resolveReminderAmbiguity(id, 3);
      expect(bad.reason, 'occurrence_invalid');

      final notConfigured = await commands.resolveReminderAmbiguity(id, 1);
      expect(notConfigured.ok, isFalse);
      expect(notConfigured.reason, 'reminder_not_configured');

      await commands.setReminder(
        id,
        <String, dynamic>{'mode': 'atDeadline', 'sound': 'inherit'},
      );
      final ok = await commands.resolveReminderAmbiguity(id, 2);
      expect(ok.ok, isTrue);
      final task = (ok.data! as Map<String, dynamic>)['task'] as Map<String, dynamic>;
      expect((task['reminder']! as Map<String, dynamic>)['occurrence'], 2,
          reason: '消歧结果持久化（PRO-AC-68 的保存面）');
    });
  });

  group('T5 notes 命令（码点上限 / 同因失败）', () {
    test('正文空白 → note_body_empty；正文 5001 码点 → note_body_too_long（不偷裁）',
        () async {
      final store = FakeRawStore();
      final commands = NotesCommands(NotesStore(rawStore: store));

      final empty = await commands.add(body: '   ');
      expect(empty.reason, 'note_body_empty');

      final long = 'A' * 5001;
      final tooLong = await commands.add(body: long);
      expect(tooLong.reason, 'note_body_too_long');
      expect(store.has('shelf-life-manager-v1_notes'), isFalse, reason: '**不偷裁落库**');
    });

    test('5000 码点整好可存（含非 BMP 码点计数）', () async {
      final store = FakeRawStore();
      final commands = NotesCommands(NotesStore(rawStore: store));
      const emoji = '🈯'; // 1 个码点 = 2 个 UTF-16 代码单元
      final body = emoji * 2500; // 2500 码点
      final ok = await commands.add(body: body);
      expect(ok.ok, isTrue);
      final note = (ok.data! as Map<String, dynamic>)['note'] as Map<String, dynamic>;
      expect(note['body'].toString().runes.length, 2500);

      final boundary = 'A' * 5000;
      final exact = await commands.add(body: boundary);
      expect(exact.ok, isTrue, reason: '5000 码点整好 = 合法（≤）');
    });

    test('显式标题 51 码点 → note_title_too_long；空标题 = 派生路径', () async {
      final store = FakeRawStore();
      final commands = NotesCommands(NotesStore(rawStore: store));
      final tooLong = await commands.add(title: 'T' * 51, body: '正文');
      expect(tooLong.reason, 'note_title_too_long');

      final derived = await commands.add(title: null, body: '首行即标题');
      final note = (derived.data! as Map<String, dynamic>)['note'] as Map<String, dynamic>;
      expect(note['title'], isNull, reason: '**派生标题不落库**（§2.1）');
    });

    test('append：合并超限整次拒绝（原文不动）；同因失败码一致（AUX-AC-31）', () async {
      final store = FakeRawStore();
      final commands = NotesCommands(NotesStore(rawStore: store));
      final created = await commands.add(body: 'A' * 4990);
      final id = ((created.data! as Map<String, dynamic>)['note']
          as Map<String, dynamic>)['id']! as String;

      final merged = await commands.append(id, text: 'B' * 11);
      expect(merged.ok, isFalse);
      expect(merged.reason, 'note_body_too_long', reason: '与 add 同因同码');
      final state = await commands.store.loadState();
      expect(state.notes.first.body.length, 4990, reason: '**原文不动**');

      final ghost = await commands.append('n-ghost', text: 'x');
      expect(ghost.reason, CommandOutcome.reasonNotFound);
    });

    test('update：空标题 = 回派生路径；删除后对象消失', () async {
      final store = FakeRawStore();
      final commands = NotesCommands(NotesStore(rawStore: store));
      final created = await commands.add(title: '标题', body: '正文');
      final id = ((created.data! as Map<String, dynamic>)['note']
          as Map<String, dynamic>)['id']! as String;

      final cleared = await commands.update(id, title: '');
      final note = (cleared.data! as Map<String, dynamic>)['note'] as Map<String, dynamic>;
      expect(note['title'], isNull, reason: '清空显式标题 → 派生路径');

      final deleted = await commands.delete(id);
      expect(deleted.ok, isTrue);
      final again = await commands.delete(id);
      expect(again.ok, isFalse);
      expect(again.reason, CommandOutcome.reasonNotFound);
    });
  });

  group('H1 habit 命令（校验 / 唯一性 / 原子删除）', () {
    test('名称校验：空白 → habit_name_empty；换行 → habit_name_multiline；31 码点 → too_long',
        () async {
      final store = FakeRawStore();
      final commands = HabitsCommands(HabitsStore(rawStore: store));
      expect((await commands.create(name: '  ')).reason, 'habit_name_empty');
      expect((await commands.create(name: '跑\n步')).reason, 'habit_name_multiline');
      expect((await commands.create(name: '跑' * 31)).reason, 'habit_name_too_long');
      expect(store.has('shelf-life-manager-v1_habits'), isFalse, reason: '校验失败不落库');
    });

    test('创建（创建日 = 提交时本地日）+ 今日打卡幂等（HABIT-AC-02）', () async {
      // ⚠️ **受控时钟**：habitTodayKey 走 `coreNow`（2026-11-26 冻结）——
      //   S2 时漏注入、真实日历翻天后暴露（2026-11-27 复跑发现，S3 修复）。
      coreNow = _fixedNow;
      final store = FakeRawStore();
      final commands = HabitsCommands(HabitsStore(rawStore: store));
      final created = await commands.create(name: ' 跑步 ');
      final habit = (created.data! as Map<String, dynamic>)['habit'] as Map<String, dynamic>;
      expect(habit['name'], '跑步', reason: 'trim 后落库');
      expect(habit['createdAtLocalDay'], '2026-11-26', reason: '**受控时钟的本地日**（冻结）');

      final first = await commands.checkIn(habit['id']! as String);
      expect(first.ok, isTrue);
      expect((first.data! as Map<String, dynamic>)['alreadyChecked'], isFalse);

      final second = await commands.checkIn(habit['id']! as String);
      expect(second.ok, isTrue);
      expect((second.data! as Map<String, dynamic>)['alreadyChecked'], isTrue,
          reason: '第二次如实「今天已打过卡」；数据不变');

      final state = await commands.store.loadState();
      expect(state.checkins.where((c) => c.habitId == habit['id']).length, 1,
          reason: '**(habitId, dateKey) 唯一**（队列内存在性检查）');
    });

    test('uncheckToday：撤销 / 重复撤销幂等 / 未打如实（§15.2 候选口径）', () async {
      final store = FakeRawStore();
      final commands = HabitsCommands(HabitsStore(rawStore: store));
      final created = await commands.create(name: '跑步');
      final id = (created.data! as Map<String, dynamic>)['habit']['id']! as String;

      final uncheckBefore = await commands.uncheckToday(id);
      expect((uncheckBefore.data! as Map<String, dynamic>)['wasChecked'], isFalse,
          reason: '**未打如实**（数据不变）');

      await commands.checkIn(id);
      final uncheck = await commands.uncheckToday(id);
      expect((uncheck.data! as Map<String, dynamic>)['wasChecked'], isTrue);
      final uncheckAgain = await commands.uncheckToday(id);
      expect((uncheckAgain.data! as Map<String, dynamic>)['wasChecked'], isFalse,
          reason: '重复撤销幂等');
    });

    test('delete 连带全部打卡（同一提交；范围如实回报）', () async {
      final store = FakeRawStore();
      final commands = HabitsCommands(HabitsStore(rawStore: store));
      final created = await commands.create(name: '跑步');
      final id = (created.data! as Map<String, dynamic>)['habit']['id']! as String;
      await commands.checkIn(id);

      // 手工补一条历史打卡（模拟多日记录）→ 删除必须连带。
      final seeded = await commands.store.mutate(
        (List<Habit> habits, List<CheckIn> checkins) => (
          habits: habits,
          checkins: <CheckIn>[
            ...checkins,
            CheckIn(habitId: id, dateKey: '2026-11-20', updatedAt: 1),
          ],
        ),
      );
      expect(seeded['ok'], isTrue);

      final deleted = await commands.delete(id);
      expect(deleted.ok, isTrue);
      expect((deleted.data! as Map<String, dynamic>)['removedCheckins'], 2,
          reason: '**范围如实**（今日 + 历史 = 2 条）');
      final state = await commands.store.loadState();
      expect(state.habits.where((h) => h.id == id).length, 0);
      expect(state.checkins.where((c) => c.habitId == id).length, 0,
          reason: '**同信封同提交 → 无孤儿**');
    });
  });

  group('P1 ReminderPlanning 注入（确定性层贯通命令层）', () {
    test('命令结果附带计划：过点 → unplanned；未来 → scheduled（无 DND）', () async {
      final store = FakeRawStore();
      final commands = _todoCommands(TodoStore(rawStore: store), planning: _FixedPlanning());

      // 现在 = 本地 2026-11-26 10:00；明天日期-only 默认 → 基础点今天 07:00 已过。
      final past = await commands.add(title: '买菜', dueISO: '2026-11-27');
      final pastTask = (past.data! as Map<String, dynamic>)['task'] as Map<String, dynamic>;
      expect(pastTask['reminder'], isNull, reason: '未配置 → 无计划');
      expect((past.data! as Map<String, dynamic>)['plan'], isNotNull);
      final pastPlan = (past.data! as Map<String, dynamic>)['plan']! as ReminderPlan;
      expect(pastPlan.state, 'none', reason: 'reminder=null → none（**零追发**贯通命令层）');

      // 配置默认提醒后重算（setReminder 附带计划）→ 基础点已过 → unplanned。
      final configured = await commands.setReminder(
        pastTask['id']! as String,
        <String, dynamic>{'mode': 'default', 'sound': 'inherit'},
      );
      final configuredPlan = (configured.data! as Map<String, dynamic>)['plan']! as ReminderPlan;
      expect(configuredPlan.state, 'unplanned', reason: '**过点不排**（PRO-AC-21 命令层贯通）');
      expect(configuredPlan.basePointEpoch,
          DateTime.utc(2026, 11, 25, 23, 0).millisecondsSinceEpoch,
          reason: '基础点 = 今天 07:00 本地（UTC+8）→ 前一日 23:00 UTC');

      // 未来截止 + 默认 → scheduled（计划点未来）。
      final future = await commands.add(
        title: '交报告',
        dueISO: '2027-01-20',
        reminder: <String, dynamic>{'mode': 'default', 'sound': 'inherit'},
      );
      final futurePlan = (future.data! as Map<String, dynamic>)['plan']! as ReminderPlan;
      expect(futurePlan.state, 'scheduled');
    });
  });
}
