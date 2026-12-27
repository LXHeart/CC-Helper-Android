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
// 【映射来源】tool/l1_golden/source/utils/todo.js（历史业务规则兼容快照）
// 【护栏】tool/l1_golden/fixtures/todo.json ⇄ test/l1_golden/
//
// 【口径要点】
//   · 日期加减**按 UTC 日历算**（不受夏令时影响）；**今天以设备本地日期为准**；
//   · **重复规则必须有到期日**才生效（否则清空）；
//   · 重复的下一条**每次都从原到期日重算**（日号不漂移）；
//   · 撤销窗口 **15 秒**（`TODO_UNDO_MS`；AD-034 修订 AD-032 的 5 秒——
//     真机实测聊天路径多轮工具调用物理耗时 9~20s，5s 窗下撤销卡出现即超时）；
//     已完成只留 **最近 7 天**。
// ============================================================================

import '../record_image_names.dart';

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

/// 来源：对话轮（AD-039①：聊天里打字创建的待办）。
const String todoSourceChat = 'chat';

/// 来源：重复自动生成。
const String todoSourceRepeat = 'repeat';

/// 标题长度上限。
const int todoTitleMax = 50;

/// 备注长度上限。
const int todoNoteMax = 200;

/// 已完成条目的保留天数。
const int todoDoneKeepDays = 7;

/// 撤销窗口（毫秒）。
///
/// ⚠️ **AD-034 修订 AD-032**：5000 → **15000**（三入口同口径：数据中心 /
/// 通知 / 聊天）。超窗拒绝、只回退本条、不动已生成下一期的语义不变；
/// 超窗文案不变。JS 权威金样本仍按 5000 判（fixture 不动，路由层做有意
/// 修订映射并留档，手法同 AD-014 豁免）。
const int todoUndoMs = 15000;

/// 待办信封结构版本（`{version, tasks, updatedAt}`）。
///
/// ⚠️ **批 9 · version 1 → 2（AD-018 已授权修订「todo version 1 冻结」契约）**：
///   v2 新增四字段（全部可空 / 有默认）：`dueTime` / `reminder` /
///   `deadlineRevision` / `ledger`（工程设计 §2.2）。
///   ⚠️ **迁移链 1 → 2，零追发**：存量 v1 任务补 `dueTime=null`、`reminder=null`、
///     `deadlineRevision=1`、`ledger=null` —— **不产生任何排程、不产生任何消费账**
///     （AD-029②：存量迁移默认无提醒，与「新建过点不补发」同原则）。
///   ⚠️ **JS 权威仍为 version 1**：金样本 fixture **不动**（`test/l1_golden/`
///     路由层对 version 字段做**有意修订映射**并留档，手法同 AD-014 豁免）。
///
/// ⚠️ **PA-1A · version 2 → 3**（设计第三章 §3.2 :442-:450）：
///   v3 新增可选字段 `estimatedMinutes`（`int?`，分钟；**null = 未填**，
///   不伪装默认值）——加在既有 `todo` 键信封的任务内，**不新增独立键**。
///   ⚠️ **迁移链 1 → 2 → 3，零追发**：存量任务补 `estimatedMinutes=null`
///     （合法历史值原样保留；5–480、步进 5 之外的历史值读侧收敛 null，
///     不判损坏、不静默丢条目）。v1 → v2 环节（四字段补齐）原样保留，
///     v3 只在其后追加一字段，不改变任何 v2 语义。
///   ⚠️ **读侧白名单必须同步**：`TodoStore.loadState` 接受 `1..todoSchemaVersion`
///     全部历史版本 —— 否则盘上 v2 存量信封在 v3 发布后全判坏版本，
///     按「读不出来一律不写」纪律待办域读写全断。
///
/// ⚠️ **PA-2A · version 3 → 4**（设计第二章 §3.4「顺延记录」/ §9 A8）：
///   v4 新增字段 `postponeCount`（**连续顺延天数**；非负 int、**缺省 0**）——
///   加在既有 `todo` 键信封的任务内，**不新增独立键**。
///   ⚠️ **迁移链 1 → 2 → 3 → 4，零追发**：存量任务补 `postponeCount=0`
///     （= 从未顺延；合法历史值原样保留，负数 / 非 int 读侧收敛 0，
///     不判损坏、不静默丢条目）。v1 → v2、v2 → v3 环节**原样保留**，
///     v4 只在其后追加一字段，不改变任何 v2 / v3 语义 —— **不排程、不建账**。
///   ⚠️ **读侧白名单 `1..todoSchemaVersion` 取的是本常量**：递版后盘上
///     version 1 / 2 / 3 存量信封照旧可读，无需另改上界。
///   ⚠️ **JS 权威仍为 version 1**：金样本 fixture **不动**（路由层对 version
///     字段做有意修订映射：`== todoSchemaVersion` 即映射回 1，递版后自然跟随）。
const int todoSchemaVersion = 4;

/// 提醒模式闭集（§2.2）。
///
///   · `offset`   —— 显式提前量，附 [todoReminderOffsets] 之一的 `offset`；
///   · `atDeadline` —— 截止时（[S,E) 分钟槽）；
///   · `custom`   —— 自定义实际日期+时刻，附 `customAt: {dateKey, time}`；
///   · `off`      —— 用户**显式关闭**（与 `reminder=null`「未配置」区分保存：U16）。
///
/// ⚠️ 不再有 `default`（跟随全局）和 `inherit`：旧数据在 [todoNormalizeReminder]
///   读侧直接落成明确的 `offset: 10m`，不留隐藏的全局依赖。
const List<String> todoReminderModes = <String>[
  'offset',
  'atDeadline',
  'custom',
  'off',
];

/// 显式提前量闭集（`10m`/`1h` 按实际时长；`1d`/`7d` 按日历日回退；§2.3）。
const List<String> todoReminderOffsets = <String>['10m', '1h', '1d', '7d'];

/// 单条声音闭集（`silent` 静默 / `sound` 有声）。
///
/// ⚠️ 不再有 `inherit`：默认取第一项 `silent`，与迁移前「未指定默认静默」一致。
const List<String> todoReminderSounds = <String>['silent', 'sound'];

/// 提醒方式闭集（`notification` 通知栏 / `alarm` 系统时钟闹钟）。
const List<String> todoReminderChannels = <String>['notification', 'alarm'];

/// 提醒账状态闭集（§2.2）。
const List<String> todoLedgerStates = <String>[
  'unplanned',
  'scheduled',
  'deferred',
  'timeNeedsConfirmation',
  'consumed',
  'skipped',
  'canceled',
];

/// 发布结果闭集（§3.5 补偿序：`ok` / `publishFailed`）。
const List<String> todoPublishStates = <String>['ok', 'publishFailed'];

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
  return todoJsRound(
    (tb.difference(ta).inMilliseconds / todoMsPerDay).toDouble(),
  );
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

/// 来源归一化（**集外 → 手动**；白名单含 `chat` = AD-039① 对话轮来源）。
String todoNormalizeSource(Object? s) {
  final v = s == null ? '' : s.toString().trim().toLowerCase();
  if (v == todoSourceVoice || v == todoSourceChat || v == todoSourceRepeat) {
    return v;
  }
  return todoSourceManual;
}

/// 去首尾空白 + 折叠内部连续空白。
String todoTidyText(Object? s) {
  if (s == null) return '';
  return s.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

// 备注保留逐行追加的边界；标题仍然折叠全部空白。
String _tidyNote(Object? value) => (value?.toString() ?? '')
    .split(RegExp(r'\r?\n'))
    .map(todoTidyText)
    .where((line) => line.isNotEmpty)
    .join('\n');

/// 裁剪到上限（**按字符数**）。
String todoClip(Object? s, int max) {
  final v = s == null ? '' : s.toString();
  return v.length > max ? v.substring(0, max) : v;
}

// ---------------------------------------------------------------------------
// v2 提醒字段的归一化（批 9 · 工程设计 §2.2；**脏数据收敛、不猜**）
// ---------------------------------------------------------------------------

/// `HH:mm` 时刻归一化（**严格**两段两位；不认识 → null = 仅日期任务）。
///
/// ⚠️ `null` ≠ 当日 00:00 截止（§2.2：null = 仅日期任务）。
String? todoNormalizeDueTime(Object? raw) {
  if (raw == null) return null;
  final m = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(raw.toString().trim());
  if (m == null) return null;
  final h = int.parse(m.group(1)!);
  final min = int.parse(m.group(2)!);
  if (h > 23 || min > 59) return null;
  return '${m.group(1)}:${m.group(2)}';
}

/// 提醒配置归一化（**形状不合法 → null = 未配置**；迁移记录永不因此激活）。
///
/// ⚠️ `null`（未配置）与 `mode:'off'`（用户显式关闭）**区分保存**（U16）：
///   两者都不排程，但编辑回填不同（未配置 → 显示表单默认的提前 10 分钟）。
Map<String, dynamic>? todoNormalizeReminder(
  Object? raw, {
  String legacyDefaultMode = 'offset',
}) {
  if (raw is! Map) return null;
  final mode = raw['mode'];
  var modeStr = mode is String ? mode : '';
  // 旧版 default / inherit 不再保留：待办落提前 10 分钟，日程落开始时。
  if (modeStr == 'default' || modeStr == 'inherit') {
    modeStr = legacyDefaultMode;
  }
  if (!todoReminderModes.contains(modeStr)) return null;
  final sound = raw['sound'];
  var soundStr = sound is String ? sound : '';
  if (soundStr == 'inherit' || soundStr.isEmpty) soundStr = 'silent';
  if (!todoReminderSounds.contains(soundStr)) soundStr = 'silent';
  var channelStr = raw['channel'] is String ? raw['channel']! as String : '';
  if (channelStr.isEmpty || !todoReminderChannels.contains(channelStr)) {
    channelStr = 'notification';
  }
  final out = <String, dynamic>{
    'mode': modeStr,
    'sound': soundStr,
    'channel': channelStr,
  };
  if (modeStr == 'offset') {
    final offset = raw['offset'];
    final offsetStr = offset is String ? offset : '';
    if (offsetStr.isEmpty) {
      // 旧版 default 没有具体偏移 → 统一提前 10 分钟。
      out['offset'] = '10m';
    } else if (todoReminderOffsets.contains(offsetStr)) {
      out['offset'] = offsetStr;
    } else {
      return null;
    }
  }
  if (modeStr == 'custom') {
    final customAt = raw['customAt'];
    if (customAt is! Map) return null;
    final dateKey = customAt['dateKey'];
    final time = todoNormalizeDueTime(customAt['time']);
    if (!todoIsRealDate(dateKey) || time == null) return null;
    out['customAt'] = <String, dynamic>{
      'dateKey': dateKey.toString(),
      'time': time,
    };
  }
  final occurrence = raw['occurrence'];
  if (occurrence is num && (occurrence == 1 || occurrence == 2)) {
    out['occurrence'] = occurrence.toInt();
  }
  // ⚠️ `occurrence` 缺失 → 不补（null = 未选；D23/U22 → timeNeedsConfirmation 挂起，
  //   归 [ReminderPlanner] / S4 门，这里只忠实保存）。
  return out;
}

/// 截止版本号归一化（**正整数**；缺 / 坏 → 1）。
int todoNormalizeDeadlineRevision(Object? raw) {
  if (raw is num && raw.isFinite && raw >= 1) return raw.toInt();
  return 1;
}

/// 提醒账归一化（**形状不合法 → null = 无账**；不伪造排程状态）。
Map<String, dynamic>? todoNormalizeLedger(Object? raw) {
  if (raw is! Map) return null;
  final state = raw['state'];
  final stateStr = state is String ? state : '';
  if (!todoLedgerStates.contains(stateStr)) return null;
  final generation = raw['generation'];
  var gen = 0;
  if (generation is num && generation.isFinite && generation >= 0) {
    gen = generation.toInt();
  }
  int? epochOf(Object? v) => v is num && v.isFinite ? v.toInt() : null;
  String? stringOf(Object? v) => v is String && v.isNotEmpty ? v : null;
  final out = <String, dynamic>{'generation': gen, 'state': stateStr};
  final plannedAtEpoch = epochOf(raw['plannedAtEpoch']);
  final plannedAtZone = stringOf(raw['plannedAtZone']);
  // ⚠️ 基础点 **epoch + IANA zone 双存**（防单库漂移，§2.2）：一半缺失 → 不补另一半。
  if (plannedAtEpoch != null && plannedAtZone != null) {
    out['plannedAtEpoch'] = plannedAtEpoch;
    out['plannedAtZone'] = plannedAtZone;
  }
  final deferredToEpoch = epochOf(raw['deferredToEpoch']);
  final deferralReason = stringOf(raw['deferralReason']);
  if (deferredToEpoch != null && deferralReason != null) {
    out['deferredToEpoch'] = deferredToEpoch;
    out['deferralReason'] = deferralReason;
  }
  final consumedAtEpoch = epochOf(raw['consumedAtEpoch']);
  if (consumedAtEpoch != null) out['consumedAtEpoch'] = consumedAtEpoch;
  final publishState = raw['publishState'];
  if (todoPublishStates.contains(publishState is String ? publishState : '')) {
    out['publishState'] = publishState as String;
  }
  return out;
}

// ---------------------------------------------------------------------------
// v3 预估时长的归一化（PA-1A · 设计第三章 §3.2 :442-:450）
// ---------------------------------------------------------------------------

/// 预估时长下限（分钟；5–480、步进 5 —— B6 拍板）。
const int todoEstimatedMinutesMin = 5;

/// 预估时长上限（分钟）。
const int todoEstimatedMinutesMax = 480;

/// 预估时长步进（分钟）。
const int todoEstimatedMinutesStep = 5;

/// 预估时长归一化（**合法才返回原值，其余一律 `null` = 未填**）。
///
/// 合法 = `int` 且 `5–480` 且 `5` 的倍数（B6：写侧超范围整次拒绝，
/// 读侧收敛 `null`；**不截断、不钳制、不伪装默认值**）。
/// ⚠️ 缺字段 / 非 int / 越界 / 非 5 步进 → `null`（**不判损坏、不丢条目**，
///   与坏 `dueTime` / 坏 `reminder` 的收敛先例同口径）。
int? todoNormalizeEstimatedMinutes(Object? raw) {
  if (raw is! int) return null;
  if (raw < todoEstimatedMinutesMin || raw > todoEstimatedMinutesMax) {
    return null;
  }
  if (raw % todoEstimatedMinutesStep != 0) return null;
  return raw;
}

/// 任务是否带 **v3 `estimatedMinutes` 键**（「在场才携带」口径）。
bool _todoHasEstimatedField(Object? raw) =>
    raw is Map && raw.containsKey('estimatedMinutes');

/// 任务是否带 **v2 字段**（任一出现即按 v2 形状收敛输出，§2.2）。
bool todoHasV2ReminderFields(Object? raw) {
  if (raw is! Map) return false;
  return raw.containsKey('dueTime') ||
      raw.containsKey('reminder') ||
      raw.containsKey('deadlineRevision') ||
      raw.containsKey('ledger');
}

// ---------------------------------------------------------------------------
// v4 顺延计数的归一化（PA-2A · 设计第二章 §3.4「顺延记录」/ §9 A8）
// ---------------------------------------------------------------------------

/// 顺延计数归一化（**非负整数**；缺 / 坏 → 0 = 从未顺延）。
///
/// 合法 = `int` 且 ≥ 0（**只认 int**，与 [todoNormalizeEstimatedMinutes] 同口径）。
/// ⚠️ 缺字段 / null / 非 int / 负数 → 0（**不判损坏、不丢条目**，与坏
///   `dueTime` / 坏 `reminder` 的收敛先例同口径）。
/// ⚠️ 计数天然有零点：「缺省」与「从未顺延」同为 0 —— **不是伪装默认值**
///   （`estimatedMinutes` 的「缺 = null = 未填」是另一种口径，不适用于计数）。
/// ⚠️ **读侧取值一律过本函数**：还没经过迁移链的任务（命令层刚新建、尚未
///   读盘的条目）可能缺键，`task['postponeCount']` 为 null，不能直接当 int 用。
/// ⚠️ 本函数**只归一化形状**；「何时 +1 / 何时清零」是命令层职责
///   （`dueISO` 落库值严格变晚 +1、完成清零，`agent/commands/todo_commands.dart`）。
int todoNormalizePostponeCount(Object? raw) {
  if (raw is! int) return 0;
  return raw < 0 ? 0 : raw;
}

/// 任务是否带 **v4 `postponeCount` 键**（「在场才携带」口径）。
bool _todoHasPostponeField(Object? raw) =>
    raw is Map && raw.containsKey('postponeCount');

// ---------------------------------------------------------------------------
// 迁移（**纯函数**；信封 1 → 2 → 3 → 4：v2 零追发 AD-029②、v3 预估时长
// PA-1A、v4 顺延计数 PA-2A）
// ---------------------------------------------------------------------------

/// 单条任务迁移到 v2 形状（**幂等**；v1 补四字段、v2 只归一化形状）。
///
/// ⚠️ **v1 任务补**：`dueTime=null`、`reminder=null`、`deadlineRevision=1`、
///   `ledger=null` —— **不排程、不建账、不追发**（存量迁移默认无提醒）。
/// ⚠️ 已带 v2 字段的任务 → **只归一化形状**（坏 reminder/ledger 收敛为 null），
///   **不改值**（迁移不重置已排程 / 已消费状态）。
/// ⚠️ 输入带 v3 `estimatedMinutes` 键时按「在场才携带」保留（不添缺省）——
///   完整 v3 形状（缺字段补 `null`）走 [todoMigrateTaskToV3]。
/// ⚠️ 输入带 v4 `postponeCount` 键时同理（在场才携带、不添缺省）——
///   完整 v4 形状（缺字段补 `0`）走 [todoMigrateTaskToV4]。
TodoTask? todoMigrateTaskToV2(Object? raw, [int? seq, Object? now]) {
  final base = todoNormTask(raw, seq, now);
  if (base == null) return null;
  base['dueTime'] = todoNormalizeDueTime(raw is Map ? raw['dueTime'] : null);
  base['reminder'] = todoNormalizeReminder(raw is Map ? raw['reminder'] : null);
  base['deadlineRevision'] = todoNormalizeDeadlineRevision(
    raw is Map ? raw['deadlineRevision'] : null,
  );
  base['ledger'] = todoNormalizeLedger(raw is Map ? raw['ledger'] : null);
  return base;
}

/// 任务列表迁移（**id 冲突加后缀**，与 [todoNormTasks] 同款；**幂等**）。
///
/// ⚠️ 归一化丢条目由调用方按「静默丢条目 = 损坏」判定
///   （`TodoStore.loadState`：迁移前后条数必须一致）。
List<TodoTask> todoMigrateTasksToV2(Object? arr, [Object? now]) {
  final out = <TodoTask>[];
  if (arr is! List) return out;
  final used = <String>{};
  for (final raw in arr) {
    final t = todoMigrateTaskToV2(raw, out.length, now);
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

/// 信封迁移 1 → 2（**幂等**；`{version, tasks, updatedAt}` 原样保留 `updatedAt`）。
///
/// ⚠️ 输入不是 Map / `tasks` 不是数组 → 返回 null（调用方按损坏处理）。
Map<String, dynamic>? todoMigrateEnvelopeToV2(Object? raw, [Object? now]) {
  if (raw is! Map) return null;
  final tasks = raw['tasks'];
  if (tasks is! List) return null;
  final migrated = todoMigrateTasksToV2(tasks, now);
  if (migrated.length != tasks.length) return null;
  return <String, dynamic>{
    'version': todoSchemaVersion,
    'tasks': migrated,
    'updatedAt': raw['updatedAt'] is num
        ? (raw['updatedAt']! as num).toInt()
        : 0,
  };
}

/// 单条任务迁移到 v3 形状（**幂等**；v2 四字段原样，只补 `estimatedMinutes`）。
///
/// ⚠️ **v1 → v3 = 链式单入口**：先走 [todoMigrateTaskToV2]（补
///   `dueTime/reminder/deadlineRevision/ledger`，**零追发**不变），再补
///   `estimatedMinutes` —— v2 迁移函数**原样保留**、不复制其逻辑。
/// ⚠️ v2 → v3 **只归一化形状、不改值**：缺字段 → `null`（**不伪装默认值**）；
///   合法历史值原样保留；5–480、步进 5 之外的历史值读侧收敛 `null`
///   （不判损坏、不静默丢条目）。已排程 / 已消费状态不受影响。
TodoTask? todoMigrateTaskToV3(Object? raw, [int? seq, Object? now]) {
  final base = todoMigrateTaskToV2(raw, seq, now);
  if (base == null) return null;
  base['estimatedMinutes'] = todoNormalizeEstimatedMinutes(
    raw is Map ? raw['estimatedMinutes'] : null,
  );
  return base;
}

/// 任务列表迁移到 v3（**id 冲突加后缀**，与 [todoMigrateTasksToV2] 同款；
/// **幂等**）。
///
/// ⚠️ 归一化丢条目由调用方按「静默丢条目 = 损坏」判定
///   （`TodoStore.loadState`：迁移前后条数必须一致）。
List<TodoTask> todoMigrateTasksToV3(Object? arr, [Object? now]) {
  final out = <TodoTask>[];
  if (arr is! List) return out;
  final used = <String>{};
  for (final raw in arr) {
    final t = todoMigrateTaskToV3(raw, out.length, now);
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

/// 信封迁移到 v3（**幂等**；`{version, tasks, updatedAt}` 原样保留 `updatedAt`）。
///
/// ⚠️ 输入不是 Map / `tasks` 不是数组 → 返回 null（调用方按损坏处理）。
Map<String, dynamic>? todoMigrateEnvelopeToV3(Object? raw, [Object? now]) {
  if (raw is! Map) return null;
  final tasks = raw['tasks'];
  if (tasks is! List) return null;
  final migrated = todoMigrateTasksToV3(tasks, now);
  if (migrated.length != tasks.length) return null;
  return <String, dynamic>{
    'version': todoSchemaVersion,
    'tasks': migrated,
    'updatedAt': raw['updatedAt'] is num
        ? (raw['updatedAt']! as num).toInt()
        : 0,
  };
}

/// 单条任务迁移到 v4 形状（**幂等**；v2 四字段与 v3 `estimatedMinutes` 原样，
/// 只补 `postponeCount`）。
///
/// ⚠️ **v1 / v2 / v3 → v4 = 链式单入口**：先走 [todoMigrateTaskToV3]（其内再走
///   [todoMigrateTaskToV2]：补 `dueTime/reminder/deadlineRevision/ledger`，
///   **零追发**不变），再补 `postponeCount` —— v2 / v3 迁移函数**原样保留**、
///   不复制其逻辑。
/// ⚠️ 仿 **1 → 2 先例补默认值**（不是 v3 的「补 null」）：缺字段 → `0`
///   （= 从未顺延）；合法历史值原样保留；负数 / 非 int 读侧收敛 0
///   （不判损坏、不静默丢条目）。已排程 / 已消费状态不受影响，
///   **不排程、不建账、不追发**。
TodoTask? todoMigrateTaskToV4(Object? raw, [int? seq, Object? now]) {
  final base = todoMigrateTaskToV3(raw, seq, now);
  if (base == null) return null;
  base['postponeCount'] = todoNormalizePostponeCount(
    raw is Map ? raw['postponeCount'] : null,
  );
  return base;
}

/// 任务列表迁移到 v4（**id 冲突加后缀**，与 [todoMigrateTasksToV2] 同款；
/// **幂等**）。
///
/// ⚠️ 归一化丢条目由调用方按「静默丢条目 = 损坏」判定
///   （`TodoStore.loadState`：迁移前后条数必须一致）。
List<TodoTask> todoMigrateTasksToV4(Object? arr, [Object? now]) {
  final out = <TodoTask>[];
  if (arr is! List) return out;
  final used = <String>{};
  for (final raw in arr) {
    final t = todoMigrateTaskToV4(raw, out.length, now);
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

/// 信封迁移到 v4（**幂等**；`{version, tasks, updatedAt}` 原样保留 `updatedAt`）。
///
/// ⚠️ 输入不是 Map / `tasks` 不是数组 → 返回 null（调用方按损坏处理）。
Map<String, dynamic>? todoMigrateEnvelopeToV4(Object? raw, [Object? now]) {
  if (raw is! Map) return null;
  final tasks = raw['tasks'];
  if (tasks is! List) return null;
  final migrated = todoMigrateTasksToV4(tasks, now);
  if (migrated.length != tasks.length) return null;
  return <String, dynamic>{
    'version': todoSchemaVersion,
    'tasks': migrated,
    'updatedAt': raw['updatedAt'] is num
        ? (raw['updatedAt']! as num).toInt()
        : 0,
  };
}

/// 新建任务并落成 **v2 形状**（命令层入口；deadlineRevision 初始 1、无账）。
///
/// ⚠️ **v3 / v4 字段不在这里补**：`estimatedMinutes` 由命令层写入；v4
///   `postponeCount` 缺键 = 缺省 0（读侧过 [todoNormalizePostponeCount]），
///   完整 v4 形状由读盘迁移链 [todoMigrateTaskToV4] 补齐。
///
/// ⚠️ [todoMakeTask] 本身**保持 v1 输出形状**（金样本 `keys` 断言钉住）；
///   v2 字段由本包装统一补齐 —— 新任务从创建起就是 v2 形状，且
///   **默认无提醒账**（是否排程由命令层按基础点资格决定，§3.3）。
TodoTask todoMakeTaskV2(Map<String, dynamic>? input) {
  final task = todoMigrateTaskToV2(todoMakeTask(input))!;
  // Series identity is a v2 concern; keep the v1 constructor byte-for-byte
  // compatible with the L1 golden shape.
  final repeat = todoNormalizeRepeat(task['repeat']);
  if (repeat != todoRepeatNone &&
      task['dueISO'] is String &&
      (task['dueISO'] as String).isNotEmpty) {
    final raw = input ?? <String, dynamic>{};
    final series = raw['seriesId'];
    final occurrence = raw['occurrenceId'];
    task['seriesId'] = series is String && series.isNotEmpty
        ? series
        : task['id'];
    task['occurrenceId'] = occurrence is String && occurrence.isNotEmpty
        ? occurrence
        : task['dueISO'];
  }
  return task;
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
  if (title.isEmpty) {
    return <String, dynamic>{'ok': false, 'err': todoErr['titleEmpty']};
  }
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
  final note = todoClip(_tidyNote(o['note']), todoNoteMax);
  final createdAt = todoToTimestamp(o['now']);
  final idRaw = o['id'];
  final task = <String, dynamic>{
    'id': (idRaw != null && idRaw != '')
        ? idRaw.toString()
        : 't${todoToMillis(o['now'])}n${_seq++}',
    'title': title,
    'dueISO': dueIso,
    'repeat': (repeat != todoRepeatNone && dueIso.isEmpty)
        ? todoRepeatNone
        : repeat,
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
  final t =
      todoNormTask(task) ??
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
    'repeat': !p.containsKey('repeat')
        ? t['repeat']
        : todoNormalizeRepeat(p['repeat']),
    'note': !p.containsKey('note')
        ? t['note']
        : todoClip(_tidyNote(p['note']), todoNoteMax),
    'source': t['source'],
    'done': !p.containsKey('done') ? t['done'] : p['done'] == true,
    'doneAt': !p.containsKey('doneAt')
        ? t['doneAt']
        : (p['doneAt'] == null || p['doneAt'] == false
              ? null
              : todoToTimestamp(p['doneAt'])),
    'createdAt': t['createdAt'],
  };
  // Repeating identity and generation markers are persisted across edits and
  // completion toggles; they are not user-editable fields.
  for (final key in <String>[
    'seriesId',
    'occurrenceId',
    'nextOccurrenceId',
    'nextTaskId',
  ]) {
    if (t.containsKey(key)) next[key] = t[key];
  }
  // ⚠️ **v2 提醒字段**（批 9）：patch 提到才改（归一化收敛）；
  //   未提到 → 原样保留（**完成 / 撤销完成不得扰动提醒配置与账**，PRO-AC-42）。
  //   ⚠️ **deadlineRevision 不在这里动**：仅当用户**显式修改 dueDate / dueTime**
  //     时 +1（§2.2），判断「是否显式修改」属命令层职责（编辑资格语义）。
  // ⚠️ **v3 预估时长**（PA-1A）：同款「提到才改、未提到原样保留」——
  //   普通编辑 / 完成切换**不丢已填时长**；patch 显式给 null = 清空为未填；
  //   非法值收敛 null（读侧不判损坏）。
  final hasV2 =
      todoHasV2ReminderFields(t) ||
      t.containsKey('estimatedMinutes') ||
      p.containsKey('dueTime') ||
      p.containsKey('reminder') ||
      p.containsKey('estimatedMinutes');
  if (hasV2) {
    final merged = <String, dynamic>{...t};
    if (p.containsKey('dueTime')) merged['dueTime'] = p['dueTime'];
    if (p.containsKey('reminder')) merged['reminder'] = p['reminder'];
    if (p.containsKey('estimatedMinutes')) {
      merged['estimatedMinutes'] = p['estimatedMinutes'];
    }
    next['dueTime'] = todoNormalizeDueTime(merged['dueTime']);
    next['reminder'] = todoNormalizeReminder(merged['reminder']);
    next['deadlineRevision'] = todoNormalizeDeadlineRevision(
      merged['deadlineRevision'],
    );
    next['ledger'] = todoNormalizeLedger(merged['ledger']);
    next['estimatedMinutes'] = todoNormalizeEstimatedMinutes(
      merged['estimatedMinutes'],
    );
  }
  // ⚠️ **v4 顺延计数**（PA-2A）：与 `deadlineRevision` 同款 —— **不在这里动**。
  //   「`dueISO` 落库值严格变晚 +1 / 完成清零」是命令层职责（命令层算好后
  //   直接写 next 的这个键）；本函数只做两件事：
  //   · **未提到 → 原样保留**（归一化收敛）：普通编辑 / 完成切换 / 撤销完成
  //     都**不丢计数**；
  //   · patch 提到 `postponeCount` → **不采信**（不许直改，仿 `deadlineRevision`）。
  //   ⚠️ 两侧都不在场 → **不添键**（v1–v3 形状输入输出逐键不变，金样本安全）；
  //     缺键 = 缺省 0，读侧过 [todoNormalizePostponeCount] 取值。
  if (t.containsKey('postponeCount')) {
    next['postponeCount'] = todoNormalizePostponeCount(t['postponeCount']);
  }
  final rawText = t['rawText'];
  if (rawText != null && (rawText as String).isNotEmpty) {
    next['rawText'] = rawText;
  }
  if (p.containsKey('images') && recordImagesWritable(p['images'])) {
    next['images'] = List<String>.from(
      (p['images']! as List).whereType<String>(),
    );
  } else if (t.containsKey('images')) {
    final images = normalizeRecordImageNames(t['images']);
    if (images.isNotEmpty) next['images'] = images;
  }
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
    'repeat': (repeat != todoRepeatNone && dueIso.isEmpty)
        ? todoRepeatNone
        : repeat,
    'note': todoClip(_tidyNote(raw['note']), todoNoteMax),
    'source': todoNormalizeSource(raw['source']),
    'done': done,
    'doneAt': done
        ? (raw['doneAt'] != null && raw['doneAt'] != ''
              ? todoToTimestamp(raw['doneAt'])
              : null)
        : null,
    'createdAt': createdAt,
  };
  for (final key in <String>[
    'seriesId',
    'occurrenceId',
    'nextOccurrenceId',
    'nextTaskId',
  ]) {
    final value = raw[key];
    if (value is String && value.isNotEmpty) task[key] = value;
  }
  final rawText = raw['rawText'];
  if (rawText is String && rawText.isNotEmpty) task['rawText'] = rawText;
  final images = normalizeRecordImageNames(raw['images']);
  if (images.isNotEmpty) task['images'] = images;
  // ⚠️ **v2 提醒字段 / v3 预估时长按「在场才携带」**（批 9 · 金样本安全）：
  //   v1 形状输入 → 输出**逐键一致**（`makeTask` / `exportTasksJSON` 的
  //   `keys` / `taskKeys` 断言不受扰动）；带 v2 字段的输入 → **四字段齐全**
  //   归一化收敛（坏 reminder / ledger → null = 未配置 / 无账，不猜）。
  //   `estimatedMinutes` 同理：**缺键不添键**（v1 / v2 形状不变），在场则
  //   归一化（合法原值、非法 / null → null —— 导出 / 编辑往返不丢已填时长）。
  //   ⚠️ 完整的 v2 / v3 缺省补齐走 [todoMigrateTaskToV2] /
  //   [todoMigrateTaskToV3]（读盘迁移链；新建入口 [todoMakeTaskV2] 仍只补
  //   v2 四字段，v3 字段由命令层写入或下次读盘补 null）。
  //   v4 `postponeCount` 同理「在场才携带」：**缺键不添键**（v1 / v2 / v3 形状
  //   不变），在场则归一化（合法原值、负数 / 非 int → 0）—— 导出 / 编辑往返
  //   **不丢顺延计数**；完整的 v4 缺省补 0 走 [todoMigrateTaskToV4]。
  if (todoHasV2ReminderFields(raw) || _todoHasEstimatedField(raw)) {
    task['dueTime'] = todoNormalizeDueTime(raw['dueTime']);
    task['reminder'] = todoNormalizeReminder(raw['reminder']);
    task['deadlineRevision'] = todoNormalizeDeadlineRevision(
      raw['deadlineRevision'],
    );
    task['ledger'] = todoNormalizeLedger(raw['ledger']);
    if (raw.containsKey('estimatedMinutes')) {
      task['estimatedMinutes'] = todoNormalizeEstimatedMinutes(
        raw['estimatedMinutes'],
      );
    }
  }
  if (_todoHasPostponeField(raw)) {
    task['postponeCount'] = todoNormalizePostponeCount(raw['postponeCount']);
  }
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
int _byCreatedAt(
  Map<String, dynamic> a,
  Map<String, dynamic> b,
  int ia,
  int ib,
) {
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
  if (!todoIsRealDate(iso)) {
    return <String, dynamic>{'status': 'none', 'days': 0};
  }
  if (!todoIsRealDate(todayIso)) {
    return <String, dynamic>{'status': 'later', 'days': 0};
  }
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
  final keepFrom = today.isNotEmpty
      ? todoAddDaysIso(today, -todoDoneKeepDays)
      : '';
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
  out['overdue']!.sort(
    (Map<String, dynamic> a, Map<String, dynamic> b) => _byDueThenCreated(
      a['t'] as Map<String, dynamic>,
      b['t'] as Map<String, dynamic>,
      (a['i'] as num).toInt(),
      (b['i'] as num).toInt(),
    ),
  );
  out['later']!.sort(
    (Map<String, dynamic> a, Map<String, dynamic> b) => _byDueThenCreated(
      a['t'] as Map<String, dynamic>,
      b['t'] as Map<String, dynamic>,
      (a['i'] as num).toInt(),
      (b['i'] as num).toInt(),
    ),
  );
  out['today']!.sort(
    (Map<String, dynamic> a, Map<String, dynamic> b) => _byCreatedAt(
      a['t'] as Map<String, dynamic>,
      b['t'] as Map<String, dynamic>,
      (a['i'] as num).toInt(),
      (b['i'] as num).toInt(),
    ),
  );
  out['someday']!.sort(
    (Map<String, dynamic> a, Map<String, dynamic> b) => _byCreatedAt(
      a['t'] as Map<String, dynamic>,
      b['t'] as Map<String, dynamic>,
      (a['i'] as num).toInt(),
      (b['i'] as num).toInt(),
    ),
  );
  out['done']!.sort((Map<String, dynamic> a, Map<String, dynamic> b) {
    final ta = todoToMillis((a['t'] as Map<String, dynamic>)['doneAt']);
    final tb = todoToMillis((b['t'] as Map<String, dynamic>)['doneAt']);
    if (ta != tb) return tb - ta; // 完成时间倒序
    return _byCreatedAt(
      a['t'] as Map<String, dynamic>,
      b['t'] as Map<String, dynamic>,
      (a['i'] as num).toInt(),
      (b['i'] as num).toInt(),
    );
  });
  return <String, List<TodoTask>>{
    'overdue': out['overdue']!
        .map((Map<String, dynamic> x) => x['t'] as TodoTask)
        .toList(),
    'today': out['today']!
        .map((Map<String, dynamic> x) => x['t'] as TodoTask)
        .toList(),
    'someday': out['someday']!
        .map((Map<String, dynamic> x) => x['t'] as TodoTask)
        .toList(),
    'later': out['later']!
        .map((Map<String, dynamic> x) => x['t'] as TodoTask)
        .toList(),
    'done': out['done']!
        .map((Map<String, dynamic> x) => x['t'] as TodoTask)
        .toList(),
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
  // Identity fields are attached by the v2/command persistence boundary,
  // not by this v1-compatible constructor.
  // ⚠️ **AD-035 下一期同推截止时刻**：父代带合法 `dueTime` → 下一期**原样
  //   保留**（时刻不再漂移）。日期仍由 [todoNextDue] 按重复规则从原到期日
  //   推进——daily 即 +1 天、weekly/monthly 照旧 +7 天 / 顺月，**日号不漂移**
  //   的既有口径不动；本处只补时刻。父代仅日期（`dueTime` 缺失 / 非法归一
  //   为 null，含 v1 迁移存量与 v2 显式 null）→ 下一期维持仅日期、**不添加
  //   键**（输出保持 v1 形状，金样本 `keys` 断言与存量 spawn 行为不受扰动）。
  //   ⚠️ reminder 继承（AD-031）归命令层落库点（`TodoCommands.complete`），
  //     这里**不复制** reminder；下一期 = 新 task、revision 1、无账不变。
  final dueTime = todoNormalizeDueTime(task['dueTime']);
  if (dueTime != null) next['dueTime'] = dueTime;
  // ⚠️ PA-1A · C4：`estimatedMinutes` 与 AD-035 的 `dueTime` 同口径——父代
  //   已填（合法 5–480、步进 5）→ 下一期原样继承；父代缺字段 / null / 脏值
  //   → **不添键、不伪装默认值**（v1 输出形状不受扰动；读盘迁移链补 null）。
  final estimatedMinutes = todoNormalizeEstimatedMinutes(
    task['estimatedMinutes'],
  );
  if (estimatedMinutes != null) next['estimatedMinutes'] = estimatedMinutes;
  final images = normalizeRecordImageNames(task['images']);
  if (images.isNotEmpty) next['images'] = images;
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
  TodoTask? generated;
  final parent = list[idx];
  final repeat = todoNormalizeRepeat(parent['repeat']);
  if (repeat != todoRepeatNone) {
    final due = todoNextDue(parent['dueISO'], repeat, todayIso);
    final existingNextId = parent['nextTaskId'];
    if (existingNextId is String && existingNextId.isNotEmpty) {
      // Reuse a claim only when it still points at this series/occurrence and
      // the target is actionable. Stale, cross-occurrence, completed, or
      // cancelled claims fall through to matching or spawning below.
      final existingIndex = list.indexWhere((t) => t['id'] == existingNextId);
      if (existingIndex >= 0) {
        final candidate = list[existingIndex];
        final cancelled =
            candidate['cancelled'] == true ||
            candidate['canceled'] == true ||
            candidate['status'] == 'cancelled' ||
            candidate['status'] == 'canceled';
        if (candidate['seriesId'] == parent['seriesId'] &&
            candidate['occurrenceId'] == due &&
            candidate['done'] != true &&
            !cancelled) {
          generated = candidate;
        }
      }
    }
    if (generated == null) {
      for (final candidate in list) {
        if (candidate['seriesId'] == parent['seriesId'] &&
            candidate['occurrenceId'] == due &&
            candidate['done'] != true &&
            candidate['cancelled'] != true &&
            candidate['canceled'] != true &&
            candidate['status'] != 'cancelled' &&
            candidate['status'] != 'canceled') {
          generated = candidate;
          break;
        }
      }
      generated ??= todoSpawnRepeatTask(parent, todayIso, now);
      final generatedId = generated?['id'];
      if (generated != null && !list.any((t) => t['id'] == generatedId)) {
        list.add(generated);
      }
    }
    parent['nextTaskId'] = generated?['id'];
    parent['nextOccurrenceId'] = due;
  }
  return <String, dynamic>{
    'ok': true,
    'tasks': list,
    'task': done,
    'generated': generated,
  };
}

/// 撤销完成（**15 秒窗口内**，AD-034 修订 AD-032 的 5 秒；自动生成的下一条一并撤销）。
///
/// ⚠️ 本体不带窗口判定（金样本钉住语义）；硬窗口在命令层
///   `TodoCommands.uncomplete` 强制（`todoUndoMs`）。
Map<String, dynamic> todoUndoComplete(
  Object? tasks,
  String taskId, [
  String? generatedId,
]) {
  final list = todoUsableTasks(tasks).where((TodoTask t) {
    if (generatedId != null &&
        generatedId.isNotEmpty &&
        t['id'] == generatedId) {
      return false;
    }
    return true;
  }).toList();
  final idx = list.indexWhere((TodoTask t) => t['id'] == taskId);
  if (idx < 0) return <String, dynamic>{'ok': false, 'err': 'not_found'};
  final back = todoEditTask(list[idx], <String, dynamic>{
    'done': false,
    'doneAt': null,
  });
  // Undoing an auto-generated occurrence also releases the parent claim.  Only
  // remove identity keys that were present, preserving the v1 output shape.
  if (generatedId != null && generatedId.isNotEmpty) {
    if (back['nextTaskId'] == generatedId) back.remove('nextTaskId');
    if (back['nextOccurrenceId'] != null) back.remove('nextOccurrenceId');
  }
  list[idx] = back;
  return <String, dynamic>{'ok': true, 'tasks': list, 'task': back};
}

/// 取消完成（已完成段 → 回到未完成段，**按其 dueISO 归段**）。
Map<String, dynamic> todoUncompleteTask(Object? tasks, String taskId) {
  final list = todoUsableTasks(tasks);
  final idx = list.indexWhere((TodoTask t) => t['id'] == taskId);
  if (idx < 0) return <String, dynamic>{'ok': false, 'err': 'not_found'};
  final back = todoEditTask(list[idx], <String, dynamic>{
    'done': false,
    'doneAt': null,
  });
  list[idx] = back;
  return <String, dynamic>{'ok': true, 'tasks': list, 'task': back};
}

/// 清除已完成（**只删已完成**；未完成条目不受影响）。
List<TodoTask> todoClearDone(Object? tasks) =>
    todoUsableTasks(tasks).where((TodoTask t) => t['done'] != true).toList();

/// 撤销条是否还有效（**15 秒窗口**，AD-034 修订 AD-032 的 5 秒）。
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
Map<String, dynamic> todoExportTasksPayload(
  Object? tasks, [
  Map<String, dynamic>? opts,
]) {
  final o = opts ?? <String, dynamic>{};
  final nowOpt = o.containsKey('now') && o['now'] != null
      ? o['now']
      : o['updatedAt'];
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
  final o = (opts is Map)
      ? Map<String, dynamic>.from(opts)
      : <String, dynamic>{};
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
