import 'dart:convert';
import 'dart:math' show min;

import '../agent/schedule_rules.dart';
import '../core_logic/scheduled_task/next_scheduled_run.dart';
import '../core_logic/scheduled_task/scheduled_task.dart';
import '../notify/dnd_window.dart';
import '../notify/reminder_planner.dart';
import '../notify/schedule_reminder.dart';
import '../notify/reminder_scheduler.dart';
import '../settings/settings_store.dart';
import '../storage/envelope.dart';
import '../storage/outreach_state.dart';
import '../storage/scheduled_task_store.dart';
import '../storage/storage_service.dart';
import 'planning.dart';

/// 一次经过授权的事务建议。通知系统只接触 preview 和不透明编号。
typedef Suggestion = ({
  String id,
  String preview,
  String detail,
  String reason,
  int until,
  bool important,
  bool push,
  String? conflict,
});

/// 私密、混合或无法判断时一律隐藏整句。
const genericReminder = '你有一条新提醒。';

/// 只有明确授权、同一事项的新增说明才是依据，不能从使用日倒推。
final _requirement = RegExp(
  r'^借用说明[：:]\s*(\d{4}-\d\d-\d\d) (\d\d:\d\d)\s*前(?:必须)?登记[，,]逾期无法借用(，本人必须到场协调)?[。]?$',
  multiLine: true,
);

/// 只记登记要求的时间，不保存原文。改名、换行或补充备注不会制造新期限。
String? registrationVersion(String note) {
  final match = _requirement.firstMatch(note);
  return match == null ? null : stamp([match[1], match[2]]);
}

/// 只避让尚未消费的实际场次。两端都包含，跨日按同一时间轴计算。
bool nearExplicitReminder(ScheduledTaskRecord task, DateTime now) {
  if (!task.isActive || task.actionKind != scheduledTaskActionRemind) {
    return false;
  }
  final minute = now.millisecondsSinceEpoch ~/ 60000 * 60000;
  final start = minute - 15 * 60000 - 1;
  final runs = scheduledRunsBetween(
    trigger: task.trigger,
    anchorMs: task.createdAt,
    afterMs: task.consumedThroughMs > start ? task.consumedThroughMs : start,
    untilMs: minute + 15 * 60000,
    zone: const DeviceLocalTaskZone(),
  );
  return runs.count > 0;
}

/// 待办用实际排程，日程沿用排程器的提前量和免打扰顺延规则。
bool _nearPlannedReminder(PlanView view, ReminderGlobalSettings settings) {
  final time = view.now;
  final minute = time.millisecondsSinceEpoch ~/ 60000;
  bool near(Object? value) =>
      value is int && (value ~/ 60000 - minute).abs() <= 15;
  for (final task in view.tasks.values) {
    final ledger = task['ledger'];
    if (ledger is Map &&
        task['reminder'] != null &&
        (ledger['state'] == 'scheduled' || ledger['state'] == 'deferred') &&
        near(ledger['deferredToEpoch'] ?? ledger['plannedAtEpoch'])) {
      return true;
    }
  }
  final zone = FixedOffsetZone(offsetMinutes: time.timeZoneOffset.inMinutes);
  final start = (minute - 15) * 60000 - 1;
  final firstDay = DateTime.fromMillisecondsSinceEpoch(start);
  for (final event in view.events) {
    if (event.reminder == null) continue;
    for (var i = 0; i <= 8; i++) {
      final plan = planScheduleReminder(
        event: event,
        settings: settings,
        zone: zone,
        nowMs: start,
        occurrenceDate: dayOf(plusDays(firstDay, i)),
      );
      if (near(plan.deferredToEpoch ?? plan.basePointEpoch)) return true;
      if (plan.state != 'unplanned' ||
          plan.mode == 'custom' ||
          event.repeat == null ||
          event.repeat == 'none') {
        break;
      }
    }
  }
  return false;
}

// 前两个自然日每天至少两次实际提交，暂缓可等的普通建议。
// 每条合并通知只计一次。旧版本没有回执时按已发分组兼容。
bool _recentlyBusy(Map<String, dynamic> box, DateTime time) {
  final days = {
    for (final offset in [-1, -2]) dayOf(plusDays(time, offset)): <String>{},
  };
  final start = plusDays(time, -2).millisecondsSinceEpoch;
  final end = plusDays(time, 0).millisecondsSinceEpoch;
  final recorded = <String>{};
  for (final attempt in box['noticeAttempts'] as List? ?? const []) {
    if (attempt is! Map) continue;
    final id = attempt['id'], at = attempt['at'];
    if (id is! String || at is! int) continue;
    recorded.add(id);
    if (attempt['status'] == 'submitted' && at >= start && at < end) {
      days[dayOf(DateTime.fromMillisecondsSinceEpoch(at))]?.add(id);
    }
  }
  final groups = box['groups'] as Map?;
  (box['sentDays'] as Map?)?.forEach((id, date) {
    final group = groups?[id] ?? id;
    if (group is String && !recorded.contains(group)) days[date]?.add(group);
  });
  return days.values.every((ids) => ids.length >= 2);
}

/// 前台、后台、通知落点共用同一个检查器。
class NoticeEngine {
  /// 仅依赖当前会话与时钟。
  NoticeEngine(this.db, {this.now = DateTime.now})
    : state = OutreachState(db.rawStore, now: now);

  /// 权威业务库。
  final StorageService db;

  /// 本地时钟。
  final DateTime Function() now;

  /// 共享本机账本。
  final OutreachState state;

  /// 先核来源，再决定能否展示。已授权卡片与后台使用相同的身份。
  Future<List<Suggestion>> candidates(
    PlanView view, {
    bool forNotification = false,
  }) async {
    if (!view.allowed) return [];
    final t = view.now, day = dayOf(t), minute = t.hour * 60 + t.minute;
    final result = <Suggestion>[];
    final permissions = view.box['items'] as Map? ?? {};
    final scheduled = await db.scheduledTaskStore.loadState();
    if (ScheduledTaskStore.isReadError(scheduled.state)) return [];
    for (final task in view.tasks.values) {
      final permission = permissions[task['id']];
      if (permission is! Map ||
          permission['created'] != task['createdAt'] ||
          permission['notify'] != true) {
        continue;
      }
      final title = task['title'] as String;
      final note = task['note'] as String? ?? '';
      final matches = _requirement.allMatches(note).toList();
      if (matches.length != 1 ||
          permission['baseline'] == registrationVersion(note) ||
          permission['zone'] != null &&
              permission['zone'] != t.timeZoneOffset.inMinutes ||
          RegExp(r'已登记|已办理|已有备用|有备用|取消借用|无需登记|不用登记|不确定|听说|别提醒')
              .hasMatch(note)) {
        continue;
      }
      final match = matches.single;
      final deadline = scheduleMinuteOfDay(match[2]);
      final use = task['dueISO'] as String? ?? '';
      if (match[1] != day ||
          deadline == null ||
          deadline - minute < 5 ||
          use.compareTo(day) <= 0 ||
          !title.startsWith('借')) {
        continue;
      }
      final reminder = task['reminder'];
      if (reminder is Map &&
          reminder['mode'] == 'custom' &&
          (reminder['customAt'] as Map?)?['dateKey'] == day) {
        continue;
      }
      final item = title.replaceFirst(RegExp(r'^借(?:用)?'), '');
      if (item.isEmpty ||
          scheduled.tasks.any(
            (s) =>
                s.isActive &&
                s.trigger.onceDate == day &&
                s.title.contains(item) &&
                s.title.contains('登记'),
          )) {
        continue;
      }
      final id = stamp([
        'registration',
        task['id'],
        task['createdAt'],
        use,
        day,
        deadline,
      ]);
      final detail = '$use 要用的$item，今天 ${match[2]} 前得登记。';
      final ordinary =
          permission['ordinary'] == true &&
          note.trim() == match[0] &&
          RegExp(r'^(投影仪|相机|音箱|幕布|会议室|话筒|白板|支架|电脑|麦克风)$').hasMatch(item);
      result.add((
        id: id,
        preview: ordinary ? detail : genericReminder,
        detail: detail,
        reason: '这条待办的借用说明新增了登记期限，错过可能借不到。\n${match[0]}',
        until: deadline,
        important: match[3] != null && permission['critical'] == true,
        push: true,
        conflict: null,
      ));
    }
    for (final c in view.conflicts) {
      final movable = c.plan;
      if (movable != null && view.memoryUnavailable) continue;
      final sources = c.members;
      final move = movable == null
          ? null
          : view.propose(movable, conflictId: c.id);
      // 空档消失后仍可在应用内查看冲突，但不再保留改期通知及其入口。
      if (forNotification && movable != null && move == null) continue;
      final meetings = movable == null && sources.every(needsCoordination);
      final nextReminder = c.reminderMinutes.firstWhere(
        (start) => start - minute >= 15 && start - minute <= 120,
        orElse: () => c.minute,
      );
      final lead = nextReminder - minute;
      result.add((
        id: c.id,
        preview: genericReminder,
        detail: sources.length == 2
            ? '${c.first.title}和${c.second.title}的时间重叠了。'
            : '${sources.length} 项安排的时间重叠了。',
        reason:
            movable == null || sources.length == 2
            ? '${sources.length == 2 ? '两' : sources.length}项安排在 ${c.day} 重叠 ${c.overlap} 分钟。'
            : '${movable.title}在 ${c.day} 与 ${sources.length - 1} 项安排分别重叠。',
        // 投递资格仍按首场时间判断，暂缓和通知失效则不能晚于最后可用空档。
        until: move == null ? c.minute : min(nextReminder, move.latestStart),
        important: meetings,
        push:
            c.notificationEnabled &&
            (meetings || move != null && lead >= 15 && lead <= 120),
        conflict: c.id,
      ));
    }
    result.sort((a, b) => a.until.compareTo(b.until));
    return result;
  }

  /// 只在实际展示或明确处理后写入，折叠的小事不记已读。
  Future<void> mark(String id, {bool dismissed = false}) =>
      state.locked((box, save) async {
        final key = dismissed ? 'dismissed' : 'seen';
        final items = (box[key] ??= <String, dynamic>{}) as Map;
        if (items[id] != null) return;
        items[id] = dayOf(now());
        await save();
      }, withClues: false);

  /// 合并投递时逐条复核。同组中失效的事项不能通过别的入口还原。
  Future<List<Suggestion>> resolveGroup(String id) async {
    final view = await PlanView.read(db, now(), forNotices: true);
    final b = view.box;
    if (!view.allowed || b['notifications'] == false || b['calendar'] != true) {
      return [];
    }
    final group = b['groups'] as Map?;
    return (await candidates(view, forNotification: true))
        .where(
          (s) =>
              (group?[s.id] ?? s.id) == id &&
              (b['sent'] as Map?)?[s.id] != null &&
              (b['retired'] as Map?)?[s.id] == null &&
              (b['dismissed'] as Map?)?[s.id] == null,
        )
        .toList();
  }

  /// 校验旧入口。只保留仍可处理的同一条，绝不从载荷还原详情。
  Future<Suggestion?> resolve(String id, {bool requireSent = true}) async {
    final view = await PlanView.read(db, now(), forNotices: true);
    if ((view.box['dismissed'] as Map?)?[id] != null) return null;
    if (requireSent &&
        (view.box['notifications'] == false ||
            view.box['calendar'] != true ||
            (view.box['sent'] as Map?)?[id] == null ||
            (view.box['retired'] as Map?)?[id] != null)) {
      return null;
    }
    return (await candidates(
      view,
      forNotification: requireSent,
    )).where((s) => s.id == id).firstOrNull;
  }

  // 仅清理建议的投递记录。仍在通知栏的分组及用户明确约定的跟进有独立生命周期。
  bool _pruneNotices(Map<String, dynamic> box, DateTime time, Set<String> live) {
    final cutoff = plusDays(time, -2);
    final oldest = dayOf(cutoff);
    final sent = box['sent'] as Map;
    final dates = box['sentDays'] as Map?;
    final groups = box['groups'] as Map?;
    var changed = false;
    void prune(Map<dynamic, dynamic>? rows, bool Function(dynamic, dynamic) expired) {
      if (rows == null) return;
      final before = rows.length;
      rows.removeWhere(expired);
      changed |= before != rows.length;
    }
    prune(sent, (id, _) => !live.contains(groups?[id] ?? id) &&
        (dates?[id] as String? ?? '').compareTo(oldest) < 0);
    for (final rows in [dates, groups, box['retired'] as Map?]) {
      prune(rows, (id, _) => !sent.containsKey(id));
    }
    for (final key in ['seen', 'dismissed']) {
      prune(box[key] as Map?, (id, date) => date is String &&
          date.compareTo(oldest) < 0 && !sent.containsKey(id));
    }
    final attempts = box['noticeAttempts'] as List?;
    if (attempts != null) {
      final before = attempts.length;
      attempts.removeWhere((a) => a is Map && a['at'] is int &&
          (a['at'] as int) < cutoff.millisecondsSinceEpoch && !live.contains(a['id']));
      changed |= attempts.length != before;
    }
    return changed;
  }

  /// 在目录锁内决定、认领、投递。崩溃或不确定回执保留认领，禁止自动重投。
  Future<void> scan({
    required SettingsPrefs prefs,
    required Future<bool> Function() available,
    required Future<bool> Function(Suggestion, int) post,
    required Future<void> Function(String) cancel,
    bool reconcileOnly = false,
  }) => state.locked((box, save) async {
    final time = now();
    final day = dayOf(time), minute = time.hour * 60 + time.minute;
    final sent = (box['sent'] ??= <String, dynamic>{}) as Map;
    final disabled = box['calendar'] != true ||
        box['notifications'] == false ||
        !OutreachState.suggestions(box, time);
    if (sent.isEmpty && (reconcileOnly || disabled)) {
      if (_pruneNotices(box, time, const {})) await save();
      return;
    }
    final view = disabled ? null : await PlanView.read(db, time, forNotices: true);
    final all = view == null
        ? const <Suggestion>[]
        : await candidates(view, forNotification: true);
    final retired = (box['retired'] ??= <String, dynamic>{}) as Map;
    final dates = (box['sentDays'] ??= <String, dynamic>{}) as Map;
    final groups = (box['groups'] ??= <String, dynamic>{}) as Map;
    final retiring = <String>{};
    final liveGroups = <String>{};
    for (final id in sent.keys.toList().cast<String>()) {
      if (retired[id] != null) continue;
      final current = all.where((v) => v.id == id).firstOrNull;
      if (current == null ||
          stamp(current.preview) != sent[id] ||
          (box['dismissed'] as Map?)?[id] != null ||
          (box['seen'] as Map?)?[id] != null) {
        retiring.add(groups[id] as String? ?? id);
        retired[id] = day;
      } else {
        liveGroups.add(groups[id] as String? ?? id);
      }
    }
    // 合并通知只显示通用文案，点击时重新读取有效成员。最后一项失效才撤下。
    for (final group in retiring.difference(liveGroups)) {
      await cancel(group);
    }
    if (_pruneNotices(box, time, liveGroups) || retiring.isNotEmpty) await save();
    if (reconcileOnly || view == null || !view.allowed) {
      return;
    }
    final raw = await db.rawStore.read(StorageKeys.main);
    if (raw.value is! String) return;
    final settings = jsonDecode(raw.value as String) as Map;
    if (minute < kDefaultDndEndMinute ||
        minute >= kDefaultDndStartMinute ||
        settings['notify'] != true ||
        isWithinDndWindow(
          enabled: settings['dnd'] == true,
          startMinute: dndStartMinuteOf(
            prefs.getString(SettingsPrefKeys.dndStart),
          ),
          endMinute: dndEndMinuteOf(prefs.getString(SettingsPrefKeys.dndEnd)),
          nowMinute: minute,
        )) {
      return;
    }
    if (view.events.any(
      (e) => blocks(e, day).any((b) => minute >= b.start && minute < b.end),
    )) {
      return;
    }
    final newDay = box['noticeDay'] != day;
    if (newDay && (box['noticeDay'] as String? ?? '').compareTo(day) > 0) {
      return;
    }
    if (newDay) {
      box.addAll({'noticeDay': day, 'normal': 0, 'extra': 0});
      await save();
    }
    final scheduled = await db.scheduledTaskStore.loadState();
    if (ScheduledTaskStore.isReadError(scheduled.state) ||
        scheduled.tasks.any((s) => nearExplicitReminder(s, time)) ||
        _nearPlannedReminder(
          view,
          ReminderGlobalSettings(
            dndEnabled: settings['dnd'] == true,
            dndStartMinute: dndStartMinuteOf(
              prefs.getString(SettingsPrefKeys.dndStart),
            ),
            dndEndMinute: dndEndMinuteOf(
              prefs.getString(SettingsPrefKeys.dndEnd),
            ),
          ),
        )) {
      return;
    }
    final inbox = await db.rawStore.read('cc.proactive.inbox.v1');
    if (inbox.value is String) {
      final lastChat =
          (jsonDecode(inbox.value as String) as Map)['last'] as int? ?? 0;
      if (time.millisecondsSinceEpoch - lastChat <
          const Duration(minutes: 15).inMilliseconds) {
        return;
      }
    }
    final last = box['lastNotice'] as int? ?? 0;
    final elapsed = time.millisecondsSinceEpoch - last;
    if (elapsed < 0) return;
    final busy = _recentlyBusy(box, time);
    for (final candidate in all) {
      final id = candidate.id;
      if (!candidate.push ||
          sent.containsKey(id) ||
          (box['seen'] as Map?)?[id] != null ||
          (box['dismissed'] as Map?)?[id] != null) {
        continue;
      }
      // 临近处理窗口仍可提醒，不预扣次数，也不改变应用内候选。
      if (busy && !candidate.important && candidate.until - minute > 30) {
        continue;
      }
      final counter = (box['normal'] as int) < 2 ? 'normal' : 'extra';
      if (counter == 'extra' &&
          (!candidate.important || (box['extra'] as int) >= 2)) {
        continue;
      }
      if (elapsed + Duration(minutes: candidate.until - minute).inMilliseconds >
              const Duration(hours: 3).inMilliseconds &&
          elapsed < const Duration(hours: 3).inMilliseconds) {
        continue;
      }
      if (!await available()) return;
      final cutoff = DateTime(
        time.year,
        time.month,
        time.day,
        0,
        candidate.until,
      );
      if (now().minute != time.minute ||
          now().difference(time).inSeconds.abs() > 10 ||
          now().timeZoneOffset != time.timeZoneOffset ||
          !now().isBefore(cutoff)) {
        return;
      }
      final bundle = [
        candidate,
        if (candidate.important)
          ...all.where(
            (s) =>
                s.id != id &&
                s.push &&
                s.important &&
                !sent.containsKey(s.id) &&
                (box['seen'] as Map?)?[s.id] == null &&
                (box['dismissed'] as Map?)?[s.id] == null,
          ),
      ];
      for (final item in bundle) {
        sent[item.id] = stamp(item.preview);
        dates[item.id] = day;
        groups[item.id] = id;
      }
      box[counter] = (box[counter] as int) + 1;
      box['lastNotice'] = time.millisecondsSinceEpoch;
      // 以合并通知为单位，保留最近 20 次提交的诊断。不可将认领视为系统成功。
      final attempts = (box['noticeAttempts'] ??= <dynamic>[]) as List;
      final attempt = <String, Object>{
        'id': id,
        'at': time.millisecondsSinceEpoch,
        'status': 'claimed',
      };
      attempts.add(attempt);
      if (attempts.length > 20) attempts.removeRange(0, attempts.length - 20);
      await save();
      final until = bundle.map((s) => s.until).reduce((a, b) => a > b ? a : b);
      final expires = DateTime(time.year, time.month, time.day, 0, until);
      final notification = bundle.length == 1
          ? candidate
          : (
              id: id,
              detail: genericReminder,
              preview: genericReminder,
              reason: '多项事务需要协调',
              until: until,
              important: true,
              push: true,
              conflict: null,
            );
      final bool submitted;
      try {
        submitted = await post(
          notification,
          expires.difference(now()).inMilliseconds,
        );
      } on Object {
        // 系统可能已接收，保留频控和落点。回执写入失败时，之前的认领仍有效。
        attempt['status'] = 'unknown';
        await save();
        rethrow;
      }
      attempt['status'] = submitted ? 'submitted' : 'failed';
      if (!submitted) {
        for (final item in bundle) {
          sent.remove(item.id);
          groups.remove(item.id);
          dates.remove(item.id);
        }
        box[counter] = (box[counter] as int) - 1;
        box['lastNotice'] = last;
      }
      await save();
      return;
    }
  }, withClues: false);
}
