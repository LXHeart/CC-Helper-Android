// ============================================================================
// core_logic/todo/ —— L1 移植层：L1 `todo.js`（831 行 / 41 导出）→ Dart
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.2「模块映射表」
//       + §2.3「测试护栏迁移方案」。
//
// 【移植纪律】（§2.1 定夺：移植 Dart，不嵌 QuickJS）
//   · 本包**纯 Dart、零 Flutter 依赖** → 可被 `flutter test` 与纯 Dart test 双跑；
//   · 本包**不碰存储与网络**（待办的存储信封由 storage 层负责）；
//   · 原 JS 实现是**权威**：Dart 输出必须与金样本**逐值一致**，
//     不一致即移植缺陷（**不是改 fixture 凑绿**，quality 纪律）。
//
// 【映射来源】miniprogram/utils/todo.js
// 【护栏】tools/node_golden/fixtures/todo.json ⇄ test/l1_golden/
//
// 【口径要点】
//   · 日期加减**按 UTC 日历算**（不受夏令时影响）；**今天以设备本地日期为准**；
//   · **重复规则必须有到期日**才生效（否则清空）；
//   · 重复的下一条**每次都从原到期日重算**（日号不漂移）；
//   · 撤销窗口 **5 秒**（`TODO_UNDO_MS`）；已完成只留 **最近 7 天**。
// ============================================================================

/// 一条待办条目。
typedef TodoTask = Map<String, dynamic>;

/// 重复规则：不重复。
const String todoRepeatNone = '';

/// 重复规则：每天。
const String todoRepeatDaily = 'daily';

/// 重复规则：每周。
const String todoRepeatWeekly = 'weekly';

/// 重复规则：每月。
const String todoRepeatMonthly = 'monthly';

/// 重复规则：每年。
const String todoRepeatYearly = 'yearly';

/// 四档重复规则（闭集）。
const List<String> todoRepeats = <String>[
  todoRepeatDaily,
  todoRepeatWeekly,
  todoRepeatMonthly,
  todoRepeatYearly,
];

/// 来源：手动。
const String todoSourceManual = 'manual';

/// 来源：语音。
const String todoSourceVoice = 'voice';

/// 来源：重复自动生成。
const String todoSourceRepeat = 'repeat';

/// 标题长度上限。
const int todoTitleMax = 50;

/// 备注长度上限。
const int todoNoteMax = 200;

/// 已完成条目的保留天数。
const int todoDoneKeepDays = 7;

/// 撤销窗口（毫秒）。
const int todoUndoMs = 5000;

/// 待办信封结构版本（`{version, tasks, updatedAt}`）。
const int todoSchemaVersion = 1;

/// 错误码（**键名逐字照抄契约 §5.2**）。
const Map<String, String> todoErr = <String, String>{
  'titleEmpty': 'title_empty',
  'titleTooLong': 'title_too_long',
  'repeatNeedDue': 'repeat_need_due',
  'dateInvalid': 'date_invalid',
};

/// 抽取 / 兜底结果的「留空原因」码（**不是** [todoErr]）。
const Map<String, String> todoReason = <String, String>{
  'titleEmpty': 'title_empty',
  'titleTooLong': 'title_too_long',
  'dateInvalid': 'date_invalid',
  'dateUnresolved': 'date_unresolved',
  'repeatInvalid': 'repeat_invalid',
  'noteTooLong': 'note_too_long',
  'parseFailed': 'parse_failed',
};

/// 一天的毫秒数。
const int todoMsPerDay = 86400000;

/// 解析 `YYYY-MM-DD` 的三段数字（**不做日历合法性判断**）。
Map<String, int>? todoParseIsoParts(Object? iso) {
  if (iso is! String) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(iso);
  if (m == null) return null;
  return <String, int>{
    'y': int.parse(m.group(1)!),
    'm': int.parse(m.group(2)!),
    'd': int.parse(m.group(3)!),
  };
}

/// 某年某月的天数（**闰年规则**：4 年一闰、百年不闰、四百年再闰）。
int todoDaysInMonth(int y, int m) {
  if (m == 2) {
    final leap = (y % 4 == 0 && y % 100 != 0) || (y % 400 == 0);
    return leap ? 29 : 28;
  }
  const dim = <int>[31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  return m - 1 >= 0 && m - 1 < dim.length ? dim[m - 1] : 0;
}

/// 三段数字 → `YYYY-MM-DD`。
String todoFmtIso(int y, int m, int d) =>
    '$y-${m < 10 ? '0' : ''}$m-${d < 10 ? '0' : ''}$d';

/// `YYYY-MM-DD` 是否是**真实日历日**。
bool todoIsRealDate(Object? iso) {
  final p = todoParseIsoParts(iso);
  if (p == null) return false;
  if (p['m']! < 1 || p['m']! > 12) return false;
  if (p['d']! < 1) return false;
  return p['d']! <= todoDaysInMonth(p['y']!, p['m']!);
}

/// 任意时间输入 → 本地 DateTime（**设备本地**）。
///
/// ⚠️ 裸日期串 `YYYY-MM-DD` 按**本地**解析（不是 UTC）—— 否则 UTC+8 以外时区会差一天。
DateTime? todoToDate(Object? now) {
  if (now is DateTime) return now;
  if (now is num) {
    if (!now.isFinite) return null;
    return DateTime.fromMillisecondsSinceEpoch(now.toInt());
  }
  if (now is String && now.isNotEmpty) {
    final p = todoParseIsoParts(now);
    // ⚠️ JS 的 `new Date(y, m - 1, d)` 是 **0 基月**；Dart 的 `DateTime` 是 **1 基月**
    //   → Dart 侧必须**原样传 `p['m']`**（减一 = 整体差一个月 → 移植缺陷）。
    if (p != null) return DateTime(p['y']!, p['m']!, p['d']!);
    return DateTime.tryParse(now);
  }
  return null;
}

/// 设备本地日期 → `YYYY-MM-DD`（**今天以设备本地日期为准**）。
String todoTodayIso([Object? now]) {
  final d = todoToDate(now);
  if (d == null) return '';
  return todoFmtIso(d.year, d.month, d.day);
}

/// 任意时间输入 → ISO 时间戳串（`2026-10-25T08:00:00.000Z`）。
String todoToTimestamp(Object? v) {
  final d = todoToDate(v);
  return d == null ? '' : d.toUtc().toIso8601String();
}

/// 任意时间输入 → 毫秒数（无法解析 → 0）。
int todoToMillis(Object? v) {
  final d = todoToDate(v);
  return d == null ? 0 : d.millisecondsSinceEpoch;
}

/// 日期加减天（**按 UTC 日历算**，不受夏令时影响）。
String todoAddDaysIso(Object? iso, int n) {
  final p = todoParseIsoParts(iso);
  if (p == null) return '';
  // ⚠️ 同上：Dart 的 `DateTime.utc` 是 **1 基月** → 原样传 `p['m']`。
  final dt = DateTime.utc(p['y']!, p['m']!, p['d']!);
  final shifted = DateTime.utc(dt.year, dt.month, dt.day + n);
  return todoFmtIso(shifted.year, shifted.month, shifted.day);
}

/// 日期加减月（**月末对齐**：目标月没有对应日 → 取该月最后一天）。
String todoAddMonthsIso(Object? iso, int n) {
  final p = todoParseIsoParts(iso);
  if (p == null) return '';
  final total = p['y']! * 12 + (p['m']! - 1) + n;
  final y = (total / 12).floor();
  final m = total - y * 12 + 1;
  final d = p['d']! < todoDaysInMonth(y, m) ? p['d']! : todoDaysInMonth(y, m);
  return todoFmtIso(y, m, d);
}

/// 两个 `YYYY-MM-DD` 相差几天（b − a）。
int todoDayDiffIso(Object? a, Object? b) {
  final pa = todoParseIsoParts(a);
  final pb = todoParseIsoParts(b);
  if (pa == null || pb == null) return 0;
  final ta = DateTime.utc(pa['y']!, pa['m']!, pa['d']!);
  final tb = DateTime.utc(pb['y']!, pb['m']!, pb['d']!);
  return todoJsRound((tb.difference(ta).inMilliseconds / todoMsPerDay).toDouble());
}

/// JS `Math.round` 语义（**半值朝 +∞**）。
int todoJsRound(num x) => (x + 0.5).floor();

/// 时间戳 → **本地日期** `YYYY-MM-DD`。
String todoLocalDateOf(Object? v) {
  final d = todoToDate(v);
  if (d == null) return '';
  return todoFmtIso(d.year, d.month, d.day);
}

/// 重复规则归一化（**集外 → 不重复**；`none` 与 `""` 同义）。
String todoNormalizeRepeat(Object? r) {
  if (r == null) return todoRepeatNone;
  final s = r.toString().trim().toLowerCase();
  if (s.isEmpty || s == 'none') return todoRepeatNone;
  return todoRepeats.contains(s) ? s : todoRepeatNone;
}

/// 来源归一化（**集外 → 手动**）。
String todoNormalizeSource(Object? s) {
  final v = s == null ? '' : s.toString().trim().toLowerCase();
  if (v == todoSourceVoice || v == todoSourceRepeat) return v;
  return todoSourceManual;
}

/// 去首尾空白 + 折叠内部连续空白。
String todoTidyText(Object? s) {
  if (s == null) return '';
  return s.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// 裁剪到上限（**按字符数**）。
String todoClip(Object? s, int max) {
  final v = s == null ? '' : s.toString();
  return v.length > max ? v.substring(0, max) : v;
}

/// 重复规则 → i18n 键后缀（**空串 = 不重复**）。
String todoRepeatLabelKey(Object? repeat) => todoNormalizeRepeat(repeat);

/// 同毫秒内建多条也不会撞号的自增序号（**只影响 id**）。
int _seq = 0;

/// 校验录入 / 编辑输入（**只给错误码，不给中文**）。
///
/// ⚠️ 检查顺序固定：标题空 → 标题超长 → 到期日非法 → 重复缺到期日。
Map<String, dynamic> todoValidateTask(Map<String, dynamic>? input) {
  final o = input ?? <String, dynamic>{};
  final title = todoTidyText(o['title']);
  if (title.isEmpty) return <String, dynamic>{'ok': false, 'err': todoErr['titleEmpty']};
  if (title.length > todoTitleMax) {
    return <String, dynamic>{'ok': false, 'err': todoErr['titleTooLong']};
  }
  final dueRaw = o['dueISO'];
  final dueIso = dueRaw == null || dueRaw == '' ? '' : dueRaw.toString();
  if (dueIso.isNotEmpty && !todoIsRealDate(dueIso)) {
    return <String, dynamic>{'ok': false, 'err': todoErr['dateInvalid']};
  }
  final repeat = todoNormalizeRepeat(o['repeat']);
  if (repeat != todoRepeatNone && dueIso.isEmpty) {
    return <String, dynamic>{'ok': false, 'err': todoErr['repeatNeedDue']};
  }
  return <String, dynamic>{'ok': true};
}

/// 建一条待办（**不做校验**；校验用 [todoValidateTask]）。
///
/// ⚠️ **重复规则必须有到期日**才生效：没有到期日 → 重复规则被**清空**。
TodoTask todoMakeTask(Map<String, dynamic>? input) {
  final o = input ?? <String, dynamic>{};
  final title = todoClip(todoTidyText(o['title']), todoTitleMax);
  final dueRaw = o['dueISO'];
  var dueIso = (dueRaw == null || dueRaw == '') ? '' : dueRaw.toString();
  if (!todoIsRealDate(dueIso)) dueIso = '';
  final repeat = todoNormalizeRepeat(o['repeat']);
  final note = todoClip(todoTidyText(o['note']), todoNoteMax);
  final createdAt = todoToTimestamp(o['now']);
  final idRaw = o['id'];
  final task = <String, dynamic>{
    'id': (idRaw != null && idRaw != '')
        ? idRaw.toString()
        : 't${todoToMillis(o['now'])}n${_seq++}',
    'title': title,
    'dueISO': dueIso,
    'repeat': (repeat != todoRepeatNone && dueIso.isEmpty) ? todoRepeatNone : repeat,
    'note': note,
    'source': todoNormalizeSource(o['source']),
    'done': false,
    'doneAt': null,
    'createdAt': createdAt,
  };
  final rawText = o['rawText'];
  if (rawText is String && rawText.isNotEmpty) task['rawText'] = rawText;
  return task;
}

/// 改一条待办（**id / createdAt 不变**；未提及的字段保持原样）。
TodoTask todoEditTask(Object? task, Map<String, dynamic>? patch) {
  final t = todoNormTask(task) ??
      <String, dynamic>{
        'id': (task is Map && task['id'] != null) ? task['id'].toString() : '',
        'title': '',
        'dueISO': '',
        'repeat': todoRepeatNone,
        'note': '',
        'source': todoSourceManual,
        'done': false,
        'doneAt': null,
        'createdAt': '',
      };
  final p = patch ?? <String, dynamic>{};
  final next = <String, dynamic>{
    'id': t['id'],
    'title': !p.containsKey('title')
        ? t['title']
        : todoClip(todoTidyText(p['title']), todoTitleMax),
    'dueISO': !p.containsKey('dueISO')
        ? t['dueISO']
        : (todoIsRealDate(p['dueISO']) ? p['dueISO'].toString() : ''),
    'repeat': !p.containsKey('repeat') ? t['repeat'] : todoNormalizeRepeat(p['repeat']),
    'note': !p.containsKey('note')
        ? t['note']
        : todoClip(todoTidyText(p['note']), todoNoteMax),
    'source': t['source'],
    'done': !p.containsKey('done') ? t['done'] : p['done'] == true,
    'doneAt': !p.containsKey('doneAt')
        ? t['doneAt']
        : (p['doneAt'] == null || p['doneAt'] == false
            ? null
            : todoToTimestamp(p['doneAt'])),
    'createdAt': t['createdAt'],
  };
  final rawText = t['rawText'];
  if (rawText != null && (rawText as String).isNotEmpty) next['rawText'] = rawText;
  final nextRepeat = next['repeat'] as String;
  if (nextRepeat != todoRepeatNone && (next['dueISO'] as String).isEmpty) {
    next['repeat'] = todoRepeatNone;
  }
  return next;
}

/// 单条归一化（**脏数据收敛**；非法条目 → null）。
TodoTask? todoNormTask(Object? raw, [int? seq, Object? now]) {
  if (raw is! Map) return null;
  final title = todoClip(todoTidyText(raw['title']), todoTitleMax);
  if (title.isEmpty) return null;
  final dueRaw = raw['dueISO'];
  var dueIso = (dueRaw == null || dueRaw == '') ? '' : dueRaw.toString();
  if (!todoIsRealDate(dueIso)) dueIso = '';
  final repeat = todoNormalizeRepeat(raw['repeat']);
  final done = raw['done'] == true;
  final createdAtRaw = raw['createdAt'];
  final createdAt = createdAtRaw != null && createdAtRaw != ''
      ? todoToTimestamp(createdAtRaw)
      : todoToTimestamp(now);
  final idRaw = raw['id'];
  final task = <String, dynamic>{
    'id': (idRaw != null && idRaw != '')
        ? idRaw.toString()
        : 't_auto_${seq ?? 0}',
    'title': title,
    'dueISO': dueIso,
    'repeat': (repeat != todoRepeatNone && dueIso.isEmpty) ? todoRepeatNone : repeat,
    'note': todoClip(todoTidyText(raw['note']), todoNoteMax),
    'source': todoNormalizeSource(raw['source']),
    'done': done,
    'doneAt': done
        ? (raw['doneAt'] != null && raw['doneAt'] != ''
            ? todoToTimestamp(raw['doneAt'])
            : null)
        : null,
    'createdAt': createdAt,
  };
  final rawText = raw['rawText'];
  if (rawText is String && rawText.isNotEmpty) task['rawText'] = rawText;
  return task;
}

/// 脏数据归一化（**读盘的入口**；id 冲突自动加后缀）。
List<TodoTask> todoNormTasks(Object? arr, [Object? now]) {
  final out = <TodoTask>[];
  if (arr is! List) return out;
  final used = <String>{};
  for (final raw in arr) {
    final t = todoNormTask(raw, out.length, now);
    if (t == null) continue;
    var id = t['id'] as String;
    while (used.contains(id)) {
      id = '${id}_';
    }
    used.add(id);
    t['id'] = id;
    out.add(t);
  }
  return out;
}

/// 只留下「能看」的条目（**不改写**条目本身）。
List<TodoTask> todoUsableTasks(Object? tasks) {
  final out = <TodoTask>[];
  if (tasks is! List) return out;
  for (final t in tasks) {
    if (t is! Map) continue;
    if (todoTidyText(t['title']).isEmpty) continue;
    out.add(Map<String, dynamic>.from(t));
  }
  return out;
}

/// 录入顺序比较（createdAt 升序 → 数组下标升序）。
int _byCreatedAt(Map<String, dynamic> a, Map<String, dynamic> b, int ia, int ib) {
  final ta = todoToMillis(a['createdAt']);
  final tb = todoToMillis(b['createdAt']);
  if (ta != tb) return ta - tb;
  return ia - ib;
}

/// 到期日升序 + 录入顺序。
int _byDueThenCreated(
  Map<String, dynamic> a,
  Map<String, dynamic> b,
  int ia,
  int ib,
) {
  final da = (a['dueISO'] ?? '').toString();
  final db = (b['dueISO'] ?? '').toString();
  if (da != db) return da.compareTo(db) < 0 ? -1 : 1;
  return _byCreatedAt(a, b, ia, ib);
}

/// 到期状态（`overdue` / `today` / `later` / `none`）。
Map<String, dynamic> todoDueStatus(Object? iso, Object? todayIso) {
  if (!todoIsRealDate(iso)) return <String, dynamic>{'status': 'none', 'days': 0};
  if (!todoIsRealDate(todayIso)) return <String, dynamic>{'status': 'later', 'days': 0};
  final diff = todoDayDiffIso(todayIso, iso);
  if (diff < 0) return <String, dynamic>{'status': 'overdue', 'days': -diff};
  if (diff == 0) return <String, dynamic>{'status': 'today', 'days': 0};
  return <String, dynamic>{'status': 'later', 'days': diff};
}

/// 分组（**唯一的分组真相**）。
Map<String, List<TodoTask>> todoGroupTasks(Object? tasks, Object? todayIso) {
  final list = todoUsableTasks(tasks);
  final out = <String, List<Map<String, dynamic>>>{
    'overdue': <Map<String, dynamic>>[],
    'today': <Map<String, dynamic>>[],
    'someday': <Map<String, dynamic>>[],
    'later': <Map<String, dynamic>>[],
    'done': <Map<String, dynamic>>[],
  };
  final today = todoIsRealDate(todayIso) ? todayIso.toString() : '';
  final keepFrom = today.isNotEmpty ? todoAddDaysIso(today, -todoDoneKeepDays) : '';
  final indexed = <Map<String, dynamic>>[];
  for (var i = 0; i < list.length; i++) {
    indexed.add(<String, dynamic>{'t': list[i], 'i': i});
  }
  for (final x in indexed) {
    final t = x['t'] as Map<String, dynamic>;
    if (t['done'] == true) {
      final d = todoLocalDateOf(t['doneAt']);
      if (keepFrom.isEmpty || d.isEmpty || d.compareTo(keepFrom) >= 0) {
        out['done']!.add(x);
      }
      continue;
    }
    final dueRaw = t['dueISO'];
    final due = (dueRaw == null || dueRaw == '') ? '' : dueRaw.toString();
    if (due.isEmpty) {
      out['someday']!.add(x);
    } else if (today.isEmpty || due.compareTo(today) < 0) {
      out['overdue']!.add(x);
    } else if (due == today) {
      out['today']!.add(x);
    } else {
      out['later']!.add(x);
    }
  }
  out['overdue']!.sort((Map<String, dynamic> a, Map<String, dynamic> b) =>
      _byDueThenCreated(a['t'] as Map<String, dynamic>, b['t'] as Map<String, dynamic>,
          (a['i'] as num).toInt(), (b['i'] as num).toInt()));
  out['later']!.sort((Map<String, dynamic> a, Map<String, dynamic> b) =>
      _byDueThenCreated(a['t'] as Map<String, dynamic>, b['t'] as Map<String, dynamic>,
          (a['i'] as num).toInt(), (b['i'] as num).toInt()));
  out['today']!.sort((Map<String, dynamic> a, Map<String, dynamic> b) =>
      _byCreatedAt(a['t'] as Map<String, dynamic>, b['t'] as Map<String, dynamic>,
          (a['i'] as num).toInt(), (b['i'] as num).toInt()));
  out['someday']!.sort((Map<String, dynamic> a, Map<String, dynamic> b) =>
      _byCreatedAt(a['t'] as Map<String, dynamic>, b['t'] as Map<String, dynamic>,
          (a['i'] as num).toInt(), (b['i'] as num).toInt()));
  out['done']!.sort((Map<String, dynamic> a, Map<String, dynamic> b) {
    final ta = todoToMillis((a['t'] as Map<String, dynamic>)['doneAt']);
    final tb = todoToMillis((b['t'] as Map<String, dynamic>)['doneAt']);
    if (ta != tb) return tb - ta; // 完成时间倒序
    return _byCreatedAt(a['t'] as Map<String, dynamic>, b['t'] as Map<String, dynamic>,
        (a['i'] as num).toInt(), (b['i'] as num).toInt());
  });
  return <String, List<TodoTask>>{
    'overdue': out['overdue']!.map((Map<String, dynamic> x) => x['t'] as TodoTask).toList(),
    'today': out['today']!.map((Map<String, dynamic> x) => x['t'] as TodoTask).toList(),
    'someday': out['someday']!.map((Map<String, dynamic> x) => x['t'] as TodoTask).toList(),
    'later': out['later']!.map((Map<String, dynamic> x) => x['t'] as TodoTask).toList(),
    'done': out['done']!.map((Map<String, dynamic> x) => x['t'] as TodoTask).toList(),
  };
}

/// 未完成条数。
int todoPendingCount(Object? tasks) {
  var n = 0;
  for (final t in todoUsableTasks(tasks)) {
    if (t['done'] != true) n++;
  }
  return n;
}

/// 到期或逾期的未完成条数。
int todoDueSoonCount(Object? tasks, Object? todayIso) {
  final g = todoGroupTasks(tasks, todayIso);
  return g['overdue']!.length + g['today']!.length;
}

/// 候选日 = `原到期日 + k × 周期`（**每次都从原到期日重算**）。
String _stepDue(String iso, String repeat, int k) {
  if (repeat == todoRepeatDaily) return todoAddDaysIso(iso, k);
  if (repeat == todoRepeatWeekly) return todoAddDaysIso(iso, 7 * k);
  if (repeat == todoRepeatMonthly) return todoAddMonthsIso(iso, k);
  if (repeat == todoRepeatYearly) return todoAddMonthsIso(iso, 12 * k);
  return '';
}

/// 下一条的到期日（**基于原到期日推算**）。
String todoNextDue(Object? iso, Object? repeat, Object? todayIso) {
  if (!todoIsRealDate(iso)) return '';
  final r = todoNormalizeRepeat(repeat);
  if (r == todoRepeatNone) return iso.toString(); // 不重复 → 原样返回（不生成）
  final today = todoIsRealDate(todayIso) ? todayIso.toString() : '';
  var k = 1;
  var cand = _stepDue(iso.toString(), r, k);
  var guard = 0;
  // ⚠️ 顺延：**始终基于原到期日**推进 → 日号不漂移。
  while (cand.isNotEmpty &&
      today.isNotEmpty &&
      cand.compareTo(today) < 0 &&
      guard < 20000) {
    k++;
    cand = _stepDue(iso.toString(), r, k);
    guard++;
  }
  return cand;
}

/// 重复任务的**下一条**（自动生成用）。
TodoTask? todoSpawnRepeatTask(Object? task, Object? todayIso, [Object? now]) {
  if (task is! Map) return null;
  final repeat = todoNormalizeRepeat(task['repeat']);
  if (repeat == todoRepeatNone) return null;
  final due = todoNextDue(task['dueISO'], repeat, todayIso);
  if (due.isEmpty) return null;
  final next = todoMakeTask(<String, dynamic>{
    'title': task['title'],
    'dueISO': due,
    'repeat': repeat,
    'note': task['note'],
    'source': todoSourceRepeat,
    'now': now,
  });
  next['source'] = todoSourceRepeat;
  return next;
}

/// 完成一条待办（**1 步、无确认弹窗**；重复任务自动生成下一条）。
Map<String, dynamic> todoCompleteTask(
  Object? tasks,
  String taskId,
  Object? todayIso, [
  Object? now,
]) {
  final list = todoUsableTasks(tasks);
  final idx = list.indexWhere((TodoTask t) => t['id'] == taskId);
  if (idx < 0) return <String, dynamic>{'ok': false, 'err': 'not_found'};
  if (list[idx]['done'] == true) {
    return <String, dynamic>{'ok': false, 'err': 'already_done'};
  }
  final done = todoEditTask(list[idx], <String, dynamic>{
    'done': true,
    'doneAt': todoToTimestamp(now),
  });
  list[idx] = done;
  final generated = todoSpawnRepeatTask(list[idx], todayIso, now);
  if (generated != null) list.add(generated);
  return <String, dynamic>{
    'ok': true,
    'tasks': list,
    'task': done,
    'generated': generated,
  };
}

/// 撤销完成（**5 秒窗口内**；自动生成的下一条一并撤销）。
Map<String, dynamic> todoUndoComplete(
  Object? tasks,
  String taskId, [
  String? generatedId,
]) {
  final list = todoUsableTasks(tasks).where((TodoTask t) {
    if (generatedId != null && generatedId.isNotEmpty && t['id'] == generatedId) return false;
    return true;
  }).toList();
  final idx = list.indexWhere((TodoTask t) => t['id'] == taskId);
  if (idx < 0) return <String, dynamic>{'ok': false, 'err': 'not_found'};
  final back = todoEditTask(list[idx], <String, dynamic>{'done': false, 'doneAt': null});
  list[idx] = back;
  return <String, dynamic>{'ok': true, 'tasks': list, 'task': back};
}

/// 取消完成（已完成段 → 回到未完成段，**按其 dueISO 归段**）。
Map<String, dynamic> todoUncompleteTask(Object? tasks, String taskId) {
  final list = todoUsableTasks(tasks);
  final idx = list.indexWhere((TodoTask t) => t['id'] == taskId);
  if (idx < 0) return <String, dynamic>{'ok': false, 'err': 'not_found'};
  final back = todoEditTask(list[idx], <String, dynamic>{'done': false, 'doneAt': null});
  list[idx] = back;
  return <String, dynamic>{'ok': true, 'tasks': list, 'task': back};
}

/// 清除已完成（**只删已完成**；未完成条目不受影响）。
List<TodoTask> todoClearDone(Object? tasks) => todoUsableTasks(tasks)
    .where((TodoTask t) => t['done'] != true)
    .toList();

/// 撤销条是否还有效（**5 秒窗口**）。
bool todoUndoActive(Object? state, [Object? now]) {
  if (state is! Map) return false;
  final ts = state['ts'];
  if (ts is! num) return false;
  final t = todoToMillis(now);
  if (t == 0) return false;
  return (t - ts.toInt()) < todoUndoMs;
}

/// **待办信封构造（唯一一份）**。
///
/// ⚠️ **两个时间字段各归其位**：
///   · `updatedAt` = **数据最后更新时间**（取存储信封原值）；
///   · `exportedAt` = **导出时刻**（**只给独立导出**）。
///
/// ⚠️ 条目数与传入不一致 → **抛错**（`todo_export_incomplete`）——
///   「导出的待办不完整」必须失败退出，**不得**以空数组冒充完整备份。
Map<String, dynamic> todoExportTasksPayload(Object? tasks, [Map<String, dynamic>? opts]) {
  final o = opts ?? <String, dynamic>{};
  final nowOpt = o.containsKey('now') && o['now'] != null ? o['now'] : o['updatedAt'];
  final normalized = todoNormTasks(tasks, nowOpt);
  if (tasks is! List || normalized.length != tasks.length) {
    throw StateError('todo_export_incomplete');
  }
  final payload = <String, dynamic>{
    'version': todoSchemaVersion,
    'updatedAt': o.containsKey('updatedAt') && o['updatedAt'] != null
        ? todoToMillis(o['updatedAt'])
        : null,
    'tasks': normalized,
  };
  if (o.containsKey('exportedAt') && o['exportedAt'] != null) {
    payload['exportedAt'] = todoToMillis(o['exportedAt']);
  }
  return payload;
}

/// 导出 JSON 字符串（**字段名与本地存储同构**）。
///
/// ⚠️ **数字形状（过渡兼容）**：视为「导出时刻」→ 落到 `exportedAt`，`updatedAt` 留 `null`。
String todoExportTasksJson(Object? tasks, [Object? opts]) {
  final legacy = opts is num;
  final o = (opts is Map) ? Map<String, dynamic>.from(opts) : <String, dynamic>{};
  final payload = todoExportTasksPayload(tasks, <String, dynamic>{
    'updatedAt': legacy ? null : o['updatedAt'],
    'exportedAt': legacy ? opts : o['exportedAt'],
    'now': legacy ? opts : o['now'],
  });
  return _todoPrettyJson(payload);
}

/// 缩进 2 空格的 JSON（与 JS `JSON.stringify(v, null, 2)` 同形）。
String _todoPrettyJson(Object? value) {
  final buffer = StringBuffer();
  _todoWriteJson(buffer, value, 0);
  return buffer.toString();
}

void _todoWriteJson(StringBuffer out, Object? value, int depth) {
  final pad = '  ' * depth;
  final padInner = '  ' * (depth + 1);
  if (value == null) {
    out.write('null');
    return;
  }
  if (value is String) {
    out.write(_todoJsonQuote(value));
    return;
  }
  if (value is bool) {
    out.write(value ? 'true' : 'false');
    return;
  }
  if (value is num) {
    if (value is int) {
      out.write(value.toString());
    } else if (value.isNaN || value.isInfinite) {
      out.write('null');
    } else if (value == value.roundToDouble() && value.abs() < 1e21) {
      out.write(value.toInt().toString());
    } else {
      out.write(value.toString());
    }
    return;
  }
  if (value is List) {
    if (value.isEmpty) {
      out.write('[]');
      return;
    }
    out.write('[\n');
    for (var i = 0; i < value.length; i++) {
      out.write(padInner);
      _todoWriteJson(out, value[i], depth + 1);
      out.write(i == value.length - 1 ? '\n' : ',\n');
    }
    out.write('$pad]');
    return;
  }
  if (value is Map) {
    if (value.isEmpty) {
      out.write('{}');
      return;
    }
    final keys = value.keys.map((Object? k) => k.toString()).toList();
    out.write('{\n');
    for (var i = 0; i < keys.length; i++) {
      out.write('$padInner${_todoJsonQuote(keys[i])}: ');
      _todoWriteJson(out, value[keys[i]], depth + 1);
      out.write(i == keys.length - 1 ? '\n' : ',\n');
    }
    out.write('$pad}');
    return;
  }
  out.write(_todoJsonQuote(value.toString()));
}

String _todoJsonQuote(String s) {
  final out = StringBuffer('"');
  for (final ch in s.split('')) {
    switch (ch) {
      case '"':
        out.write(r'\"');
      case r'\':
        out.write(r'\\');
      case '\n':
        out.write(r'\n');
      case '\r':
        out.write(r'\r');
      case '\t':
        out.write(r'\t');
      case '\b':
        out.write(r'\b');
      case '\f':
        out.write(r'\f');
      default:
        final code = ch.codeUnitAt(0);
        if (code < 0x20) {
          out.write('\\u${code.toRadixString(16).padLeft(4, '0')}');
        } else {
          out.write(ch);
        }
    }
  }
  out.write('"');
  return out.toString();
}
