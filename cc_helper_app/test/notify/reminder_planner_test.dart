// ============================================================================
// test/notify/reminder_planner_test.dart —— ReminderPlanner **表驱动**（批 9 S1）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §2.3 / §3.7
//       + PRO-AC-16 / 18 / 21 / 45 / 47 / 48 / 63 / 64 / 72（**确定性层**断言；
//         按 §16.0 分层：受控时钟 / zone 注入，**不顶替**设备系统证据）
//
// 【表驱动纪律】
//   · 一切经 [FixedOffsetZone]（UTC+8，无 DST）→ 期望值都是**确定的墙钟**；
//   · DST 的 gap / overlap 用**注入的假 zone** 钉住挂起分支（真实 tzdata 解析
//     与双库一致性属 S4 / §8.3 实测 —— 本文件只钉**纯函数侧**的状态机）；
//   · 「发布门」的时间窗判定（[isPublishableAt]）钉 PRO-AC-63/64 的六个边界；
//     存在性 / 版本 / 消费 / DND 关归 S4 的门（本层 state 字段已给出确定性输入）。
// ============================================================================

import 'package:cc_helper_app/notify/reminder_planner.dart';
import 'package:flutter_test/flutter_test.dart';

/// UTC+8 固定偏移（无 DST）。
const FixedOffsetZone zone = FixedOffsetZone(offsetMinutes: 8 * 60);

/// 本地墙钟 → epoch（UTC+8）。
int local(int y, int m, int d, int hh, int mm, [int ss = 0, int ms = 0]) {
  final utc = DateTime.utc(y, m, d, hh, mm, ss, ms);
  return utc.millisecondsSinceEpoch - 8 * 60 * 60000;
}

/// 无免打扰的全局设置（DND 用例单独开）。
const ReminderGlobalSettings noDnd = ReminderGlobalSettings(dndEnabled: false);

/// 免打扰 22:00–08:00（产品默认窗）。
const ReminderGlobalSettings dndOn = ReminderGlobalSettings(dndEnabled: true);

ReminderPlan plan({
  required String dueDate,
  String? dueTime,
  required ReminderConfigSpec reminder,
  ReminderGlobalSettings settings = noDnd,
  required int now,
  ReminderZone? inZone,
  int? occurrence,
}) {
  return planTodoReminder(
    task: ReminderTaskSpec(
      dueDate: dueDate,
      dueTime: dueTime,
      reminder: reminder,
      occurrence: occurrence,
    ),
    settings: settings,
    zone: inZone ?? zone,
    nowMs: now,
  );
}

void main() {
  group('PRO-AC-45 · 日期-only due=D 的五档基础点（模式区分）', () {
    const due = '2030-06-20';
    final now = local(2030, 6, 10, 12, 0); // 各基础点之前

    test('表：默认 / 10m / 1h / 截止时 / 自定义 → 五个确定基础点', () {
      final cases = <String, ReminderPlan>{
        'default': plan(
          dueDate: due,
          reminder: const ReminderConfigSpec(mode: 'default'),
          now: now,
        ),
        '10m': plan(
          dueDate: due,
          reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
          now: now,
        ),
        '1h': plan(
          dueDate: due,
          reminder: const ReminderConfigSpec(mode: 'offset', offset: '1h'),
          now: now,
        ),
        'atDeadline': plan(
          dueDate: due,
          reminder: const ReminderConfigSpec(mode: 'atDeadline'),
          now: now,
        ),
        'custom': plan(
          dueDate: due,
          reminder: const ReminderConfigSpec(
            mode: 'custom',
            customDateKey: '2030-06-15',
            customTime: '09:30',
          ),
          now: now,
        ),
      };
      // ⚠️ **日期-only + 显式偏移以 D 23:59 为隐含截止**（U16）：
      //   10m → D 23:49；1h → D 22:59；截止时 → D 23:59（[S,E) = 三分钟槽）。
      final expected = <String, (int, int)>{
        'default': (
          local(2030, 6, 19, 7, 0),
          local(2030, 6, 20, 23, 59),
        ), // D-1 07:00，不由 23:59 推导
        '10m': (local(2030, 6, 20, 23, 49), local(2030, 6, 20, 23, 59)),
        '1h': (local(2030, 6, 20, 22, 59), local(2030, 6, 20, 23, 59)),
        'atDeadline': (local(2030, 6, 20, 23, 59), local(2030, 6, 20, 23, 59)),
        'custom': (local(2030, 6, 15, 9, 30), local(2030, 6, 20, 23, 59)),
      };
      expected.forEach((String mode, (int, int) times) {
        final p = cases[mode]!;
        expect(p.state, 'scheduled', reason: 'mode=$mode 基础点均未来');
        expect(p.basePointEpoch, times.$1, reason: 'mode=$mode 基础点');
        expect(p.deadlineEpoch, times.$2, reason: 'mode=$mode 隐含截止 / 截止');
      });
      // 截止时的 [S,E) 分钟槽：E = S + 180 秒。
      expect(
        cases['atDeadline']!.windowEndEpoch,
        local(2030, 6, 20, 23, 59) + 180 * 1000,
        reason: '截止时模式 = [S, S+180s)（AD-033 修订 AD-026①）',
      );
      // 其它模式**没有**分钟槽（严格截止，不套三分钟例外）。
      expect(cases['1h']!.windowStartEpoch, isNull);
      expect(cases['1h']!.windowEndEpoch, isNull);
    });
  });

  group('PRO-AC-16 · 免打扰顺延（日期-only 默认 D-1 07:00 → 08:05）', () {
    const due = '2030-06-20';
    final now = local(2030, 6, 18, 12, 0); // 基础点（D-1 07:00）之前

    test('基础点 07:00 落窗 → deferred；顺延目标 = D-1 08:05', () {
      final p = plan(
        dueDate: due,
        reminder: const ReminderConfigSpec(mode: 'default'),
        settings: dndOn,
        now: now,
      );
      expect(p.state, 'deferred');
      expect(
        p.basePointEpoch,
        local(2030, 6, 19, 7, 0),
        reason: '基础点 = D-1 07:00',
      );
      expect(
        p.deferredToEpoch,
        local(2030, 6, 19, 8, 5),
        reason: '顺延目标 = **随后 08:05**',
      );
      expect(p.deferralReason, 'dnd');
      // 08:05 执行时仍在所属模式有效窗（now < D 23:59）→ 可发布（**非必达**断言）。
      expect(p.isPublishableAt(local(2030, 6, 19, 8, 5)), isTrue);
    });

    test('不落窗的基础点 → scheduled（不挂起）；落窗日期-only 基础点照常挂起', () {
      // ⚠️ 日期-only 的基础点（07:00 / 22:59 / 23:49 / 23:59）**全部**落
      //   22:00–08:00 窗内 → 都 deferred；「不落窗」用有时刻任务的 18:50。
      final evening = plan(
        dueDate: due,
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
        settings: dndOn,
        now: local(2030, 6, 18, 12, 0),
      );
      expect(
        evening.state,
        'deferred',
        reason: 'D 23:49 在 22:00–08:00 内（跨午夜窗）',
      );
      final daytime = plan(
        dueDate: '2030-06-20',
        dueTime: '19:00',
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
        settings: dndOn,
        now: local(2030, 6, 18, 12, 0),
      );
      expect(daytime.state, 'scheduled', reason: 'D 18:50 不在 22:00–08:00 内');
      expect(daytime.deferredToEpoch, isNull);
    });

    test('更严窗（结束晚于 08:05）→ 顺延目标 = **窗结束时刻**（合取规则）', () {
      const strict = ReminderGlobalSettings(
        dndEnabled: true,
        dndStartMinute: 1 * 60,
        dndEndMinute: 9 * 60 + 30,
      );
      final p = plan(
        dueDate: due,
        reminder: const ReminderConfigSpec(mode: 'default'),
        settings: strict,
        now: now,
      );
      expect(p.state, 'deferred');
      expect(
        p.deferredToEpoch,
        local(2030, 6, 19, 9, 30),
        reason: '窗结束 09:30 晚于 08:05 → 目标 = 窗结束（不可绕免打扰 ∧ 随后 08:05 的合取）',
      );
    });
  });

  group('PRO-AC-18 · 有时刻 due=D 19:00 的四档提前量 + 默认', () {
    const due = '2030-06-20';
    const time = '19:00';
    final now = local(2030, 6, 1, 12, 0); // 全部基础点之前（含 D-7）

    test('表：default / 10m / 1h / 7d / 自定义 → 五个确定基础点', () {
      final cases = <String, ReminderPlan>{
        'default': plan(
          dueDate: due,
          dueTime: time,
          reminder: const ReminderConfigSpec(mode: 'default'),
          now: now,
        ),
        '10m': plan(
          dueDate: due,
          dueTime: time,
          reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
          now: now,
        ),
        '1h': plan(
          dueDate: due,
          dueTime: time,
          reminder: const ReminderConfigSpec(mode: 'offset', offset: '1h'),
          now: now,
        ),
        '7d': plan(
          dueDate: due,
          dueTime: time,
          reminder: const ReminderConfigSpec(mode: 'offset', offset: '7d'),
          now: now,
        ),
        'custom': plan(
          dueDate: due,
          dueTime: time,
          reminder: const ReminderConfigSpec(
            mode: 'custom',
            customDateKey: '2030-06-17',
            customTime: '19:00',
          ),
          now: now,
        ),
      };
      final expected = <String, int>{
        // ⚠️ 默认提前 1 天（AD-018）：**日历日回退**，同一 HH:mm。
        'default': local(2030, 6, 19, 19, 0),
        // ⚠️ 10m / 1h：**实际时长回退**（从已解析截止瞬间减）。
        '10m': local(2030, 6, 20, 18, 50),
        '1h': local(2030, 6, 20, 18, 0),
        // ⚠️ 7d：日历日回退 7 天。
        '7d': local(2030, 6, 13, 19, 0),
        // 自定义实际日期+时刻。
        'custom': local(2030, 6, 17, 19, 0),
      };
      expected.forEach((String mode, int epoch) {
        expect(cases[mode]!.state, 'scheduled', reason: 'mode=$mode');
        expect(cases[mode]!.basePointEpoch, epoch, reason: 'mode=$mode 基础点');
        // 严格截止窗（now < D）；截止时以外的模式无分钟槽。
        expect(cases[mode]!.windowStartEpoch, isNull);
      });
    });

    test('全局默认改 1h → default 展开 1h；显式 10m 不受影响（PRO-AC-23）', () {
      final defaultPlan = plan(
        dueDate: due,
        dueTime: time,
        reminder: const ReminderConfigSpec(mode: 'default'),
        settings: const ReminderGlobalSettings(
          defaultLead: '1h',
          dndEnabled: false,
        ),
        now: now,
      );
      expect(
        defaultPlan.basePointEpoch,
        local(2030, 6, 20, 18, 0),
        reason: '新建按全局默认 1h 现算',
      );
      final explicitPlan = plan(
        dueDate: due,
        dueTime: time,
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '10m'),
        settings: const ReminderGlobalSettings(
          defaultLead: '1h',
          dndEnabled: false,
        ),
        now: now,
      );
      expect(
        explicitPlan.basePointEpoch,
        local(2030, 6, 20, 18, 50),
        reason: '**显式 10m 不被全局默认改写**',
      );
    });

    test('日期-only 的默认**恒为 D-1 07:00**（不由全局提前量 / 23:59 推导）', () {
      final p = plan(
        dueDate: due,
        reminder: const ReminderConfigSpec(mode: 'default'),
        settings: const ReminderGlobalSettings(
          defaultLead: '1h',
          dndEnabled: false,
        ),
        now: now,
      );
      expect(
        p.basePointEpoch,
        local(2030, 6, 19, 7, 0),
        reason: 'AD-018：仅日期任务默认 D-1 07:00（产品固定）',
      );
    });
  });

  group('PRO-AC-21 / 47 / 48 / 20 · 过点不排（顺延救不了）', () {
    test('PRO-AC-21：现在 10:00，新建明天日期-only（默认）→ 基础点今天 07:00 已过 → unplanned', () {
      final p = plan(
        dueDate: '2030-06-11',
        reminder: const ReminderConfigSpec(mode: 'default'),
        settings: dndOn,
        now: local(2030, 6, 10, 10, 0),
      );
      expect(p.state, 'unplanned');
      expect(
        p.basePointEpoch,
        local(2030, 6, 10, 7, 0),
        reason: '基础点算得出，但**不建立排程**',
      );
      expect(p.deferredToEpoch, isNull, reason: '**挂起不产生**（已过点连挂起资格都没有）');
    });

    test('PRO-AC-47：现在 07:30（08:05 未到）→ **不得借顺延追发**：仍 unplanned', () {
      final p = plan(
        dueDate: '2030-06-11',
        reminder: const ReminderConfigSpec(mode: 'default'),
        settings: dndOn,
        now: local(2030, 6, 10, 7, 30),
      );
      expect(
        p.state,
        'unplanned',
        reason: '基础点 07:00 已过 → 顺延目标 08:05 未到**也救不了**',
      );
    });

    test('PRO-AC-48：现在 18:30，截止今天 19:00 → default/1h 过点不排；10m 可排', () {
      const now = 0;
      ReminderPlan mk(ReminderConfigSpec r) => plan(
        dueDate: '2030-06-10',
        dueTime: '19:00',
        reminder: r,
        settings: const ReminderGlobalSettings(dndEnabled: false),
        now: local(2030, 6, 10, 18, 30),
      );
      expect(
        mk(const ReminderConfigSpec(mode: 'default')).state,
        'unplanned',
        reason: '基础点 D-1 19:00 已过',
      );
      expect(
        mk(const ReminderConfigSpec(mode: 'offset', offset: '1h')).state,
        'unplanned',
        reason: '基础点 18:00 已过',
      );
      final ten = mk(const ReminderConfigSpec(mode: 'offset', offset: '10m'));
      expect(ten.state, 'scheduled', reason: '基础点 18:50 未来 → 可排');
      expect(ten.basePointEpoch, local(2030, 6, 10, 18, 50));
      expect(now, 0, reason: '（占位，忽略）');
    });

    test('PRO-AC-20：显式选**已过去**的自定义点 → 历史基础点不新排、不追发', () {
      final p = plan(
        dueDate: '2030-06-30',
        dueTime: '19:00',
        reminder: const ReminderConfigSpec(
          mode: 'custom',
          customDateKey: '2030-06-10',
          customTime: '09:00',
        ),
        now: local(2030, 6, 10, 10, 0),
      );
      expect(p.state, 'unplanned');
      expect(p.basePointEpoch, local(2030, 6, 10, 9, 0));
    });
  });

  group('PRO-AC-63 · 截止时 [S,E) 边界（三分钟槽，AD-033 修订 AD-026①；isPublishableAt）', () {
    final p = plan(
      dueDate: '2030-06-20',
      dueTime: '15:00',
      reminder: const ReminderConfigSpec(mode: 'atDeadline'),
      now: local(2030, 6, 1, 12, 0),
    );
    final s = local(2030, 6, 20, 15, 0);

    test('表：14:59:59.999 / 15:00:00 / 15:00:20 / 15:01:00 / 15:02:59（S+179s）/ 15:02:59.999 / 15:03:00（S+180s）/ 15:03:00.001', () {
      final expected = <int, bool>{
        local(2030, 6, 20, 14, 59, 59, 999): false, // **不提前**
        local(2030, 6, 20, 15, 0, 0, 0): true, // S 含
        local(2030, 6, 20, 15, 0, 20, 0): true,
        local(2030, 6, 20, 15, 1, 0, 0): true, // 旧 60s 槽外、180s 槽内（AD-033 放宽）
        local(2030, 6, 20, 15, 2, 59, 0): true, // S+179s 仍槽内（AD-033 边界内）
        local(2030, 6, 20, 15, 2, 59, 999): true,
        local(2030, 6, 20, 15, 3, 0, 0): false, // E = S+180s 起跳过（排除上界）
        local(2030, 6, 20, 15, 3, 0, 1): false,
      };
      expected.forEach((int t, bool ok) {
        expect(p.isPublishableAt(t), ok, reason: 't=$t（相对 S 的毫秒 ${t - s}）');
      });
    });
  });

  group('PRO-AC-64 · 提前量 / 自定义模式严格截止（无三分钟例外）', () {
    final offsetPlan = plan(
      dueDate: '2030-06-20',
      dueTime: '15:00',
      reminder: const ReminderConfigSpec(mode: 'offset', offset: '1h'),
      now: local(2030, 6, 1, 12, 0),
    );
    final customPlan = plan(
      dueDate: '2030-06-20',
      dueTime: '15:00',
      reminder: const ReminderConfigSpec(
        mode: 'custom',
        customDateKey: '2030-06-20',
        customTime: '15:00', // ⚠️ 自定义值**恰等于截止**
      ),
      now: local(2030, 6, 1, 12, 0),
    );

    test('表：14:59:59.999 / 15:00:00 / 15:00:20 → 仅截止前可发布', () {
      final expected = <int, bool>{
        local(2030, 6, 20, 14, 59, 59, 999): true, // 计划已到且仍早于截止 → 可发布
        local(2030, 6, 20, 15, 0, 0, 0): false, // **等于截止不发**
        local(2030, 6, 20, 15, 0, 20, 0): false,
      };
      expected.forEach((int t, bool ok) {
        expect(offsetPlan.isPublishableAt(t), ok, reason: 'offset 模式 t=$t');
        expect(customPlan.isPublishableAt(t), ok, reason: 'custom（=截止）模式 t=$t');
      });
    });

    test('自定义值等于截止**不自动变成截止时模式**（无 [S,E) 槽）', () {
      expect(customPlan.windowStartEpoch, isNull);
      expect(customPlan.windowEndEpoch, isNull);
      expect(customPlan.basePointEpoch, local(2030, 6, 20, 15, 0));
    });
  });

  group('无提醒 / 显式关闭 / 非法输入', () {
    test('reminder = null（迁移记录）→ none：**零追发**的确定性层', () {
      final p = planTodoReminder(
        task: const ReminderTaskSpec(dueDate: '2030-06-20', reminder: null),
        settings: noDnd,
        zone: zone,
        nowMs: 0,
      );
      expect(p.state, 'none');
      expect(p.basePointEpoch, isNull);
    });

    test('mode = off（用户显式关闭）→ none（与未配置区分保存，U16）', () {
      final p = plan(
        dueDate: '2030-06-20',
        dueTime: '19:00',
        reminder: const ReminderConfigSpec(mode: 'off'),
        now: 0,
      );
      expect(p.state, 'none');
      expect(p.mode, 'off');
    });

    test('无截止 → none + invalidInput（提醒挂在截止上）', () {
      final p = plan(
        dueDate: '',
        reminder: const ReminderConfigSpec(mode: 'offset', offset: '1h'),
        now: 0,
      );
      expect(p.state, 'none');
      expect(p.unresolvedReason, 'invalidInput');
    });
  });

  group('DST 挂起分支（**注入假 zone**；真实 tzdata 属 S4 / §8.3）', () {
    /// 假 zone：deadline 墙钟有效，但 **1d 回退产物落在 gap**（PRO-AC-72）。
    final derivedGapZone = _ScriptedZone({
      ('2030-06-20', '19:00'): const ReminderWallClockValid(
        epochMs: 1000,
        offsetMinutes: 0,
      ),
      ('2030-06-19', '19:00'): const ReminderWallClockGap(
        dateKey: '2030-06-19',
        time: '19:00',
      ),
    });

    test('PRO-AC-72：派生墙钟 gap → **挂起该条**（不静默平移 02:30→03:30）', () {
      final p = planTodoReminder(
        task: const ReminderTaskSpec(
          dueDate: '2030-06-20',
          dueTime: '19:00',
          reminder: ReminderConfigSpec(mode: 'offset', offset: '1d'),
        ),
        settings: noDnd,
        zone: derivedGapZone,
        nowMs: 0,
      );
      expect(p.state, 'timeNeedsConfirmation');
      expect(p.unresolvedReason, 'gap');
      expect(p.basePointEpoch, isNull, reason: '不提交无效排程');
    });

    /// 假 zone：deadline 自身 overlap、未消歧（PRO-AC-68）。
    ///   两次候选 = 完整瞬间（epoch + 各自偏移），**按发生先后排列**
    ///   （第一次 = 较早瞬间：偏移 -240；第二次 = 偏移 -300）。
    final ambiguousZone = _ScriptedZone({
      ('2030-06-20', '19:00'): ReminderWallClockAmbiguous(
        candidates: <ReminderWallClockValid>[
          ReminderWallClockValid(
            epochMs:
                DateTime.utc(2030, 6, 20, 19, 0).millisecondsSinceEpoch +
                240 * 60000,
            offsetMinutes: -240,
          ),
          ReminderWallClockValid(
            epochMs:
                DateTime.utc(2030, 6, 20, 19, 0).millisecondsSinceEpoch +
                300 * 60000,
            offsetMinutes: -300,
          ),
        ],
      ),
    });

    test('PRO-AC-68：overlap 未选 → 挂起（**不暗用库默认**）', () {
      final p = planTodoReminder(
        task: const ReminderTaskSpec(
          dueDate: '2030-06-20',
          dueTime: '19:00',
          reminder: ReminderConfigSpec(mode: 'default'),
        ),
        settings: noDnd,
        zone: ambiguousZone,
        nowMs: 0,
      );
      expect(p.state, 'timeNeedsConfirmation');
      expect(p.unresolvedReason, 'ambiguous');
    });

    test('PRO-AC-68/71：overlap **选定第二次** → 采用该 occurrence（不转到另一次）', () {
      final p = planTodoReminder(
        task: const ReminderTaskSpec(
          dueDate: '2030-06-20',
          dueTime: '19:00',
          reminder: ReminderConfigSpec(mode: 'atDeadline'),
          occurrence: 2,
        ),
        settings: noDnd,
        zone: ambiguousZone,
        nowMs: 0,
      );
      // 第二次 = 偏移 -300 的那次出现 → S = 该候选的瞬间。
      final second =
          DateTime.utc(2030, 6, 20, 19, 0).millisecondsSinceEpoch + 300 * 60000;
      expect(p.state, 'scheduled');
      expect(p.windowStartEpoch, second, reason: '只按**已选 occurrence** 的瞬间区间');
      expect(p.windowEndEpoch, second + 180 * 1000, reason: '槽宽 180 秒（AD-033）');
      // 第一次的那一瞬**不提前发**（错过已选窗不转到另一次，PRO-AC-71）。
      final first =
          DateTime.utc(2030, 6, 20, 19, 0).millisecondsSinceEpoch + 240 * 60000;
      expect(first, lessThan(second));
      expect(
        p.isPublishableAt(first + 30 * 1000),
        isFalse,
        reason: '第一次同名分钟的窗内时刻不属已选 [S,E) → 不发',
      );
    });
  });
}

/// 脚本化假 zone（查表；查不到 → gap）。
class _ScriptedZone extends ReminderZone {
  /// 构造脚本化 zone。
  _ScriptedZone(this.table);

  /// 查表（(dateKey, time) → 解析结果）。
  final Map<(String, String), ReminderWallClock> table;

  @override
  ReminderWallClock resolve(String dateKey, String time, {int? occurrence}) {
    return table[(dateKey, time)] ??
        ReminderWallClockGap(dateKey: dateKey, time: time);
  }

  @override
  ({String dateKey, int minuteOfDay}) decompose(int epochMs) {
    final t = DateTime.fromMillisecondsSinceEpoch(epochMs, isUtc: true);
    String two(int v) => v.toString().padLeft(2, '0');
    return (
      dateKey: '${t.year}-${two(t.month)}-${two(t.day)}',
      minuteOfDay: t.hour * 60 + t.minute,
    );
  }
}
