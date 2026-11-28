// ============================================================================
// core_logic/habit/ —— 习惯统计纯函数（批 9 新域 · 工程设计 §2.5）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §2.5
//       + docs/android/requirements/batch9-draft/01-analyst-requirements.md
//         §15.2「当前连续算法 / 跨日 / 历史键」（**候选未逐项批准**，实现按
//         候选口径落码、验收分层登记 HABIT-AC-09~12）
//
// 【移植纪律】（同 core_logic/todo）
//   · 本包**纯 Dart、零 Flutter 依赖**，且**不碰存储与网络**（习惯 / 打卡的
//     存储信封由 storage 层负责；本包只吃**裸 Map 形态**——与 `TodoTask`
//     同款纪律，逐值一致的前提）；
//   · **无 JS 权威**（笔记 / 习惯是 Android 新域）→ 自建金样本钉住（§8.1）。
//
// 【日期运算纪律（§2.5 强制）】
//   · 一切按**日历日序**运算：`YYYY-MM-DD` → **UTC 日序数**
//     （`DateTime.utc(y,m,d)` 整除一天毫秒）——UTC 日恒为 24 小时，
//     序数差 = 日历日差，**与夏令时无关**；
//   · **禁止** `DateTime.difference().inDays` 判相邻日
//     （本地时刻在 DST 日是 23/25 小时 → 差值会错）；
//   · **禁止** 本地时刻 +24h 迭代（同一坑）；
//   · 历史 `dateKey` **冻结**（不因时区改变挪日，HABIT-AC-12）；
//     「今天」由调用方传入（= 提交时设备本地日），本包不自取时钟。
// ============================================================================

/// 一条习惯（**裸 Map 形态**；字段见 storage 层 `Habit`）。
typedef HabitRecord = Map<String, dynamic>;

/// 一条打卡（**裸 Map 形态**；字段见 storage 层 `CheckIn`）。
typedef HabitCheckin = Map<String, dynamic>;

/// `YYYY-MM-DD` → **UTC 日序数**（自 1970-01-01 起的日历日数；不合法 → null）。
int? habitDayOrdinal(Object? dateKey) {
  if (dateKey is! String) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(dateKey.trim());
  if (m == null) return null;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!);
  if (mo < 1 || mo > 12 || d < 1) return null;
  const dim = <int>[31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  final isLeap = (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;
  final dimOk = d <= (mo == 2 ? (isLeap ? 29 : 28) : dim[mo - 1]);
  if (!dimOk) return null;
  // ⚠️ 用 `DateTime.utc` 的毫秒整除 —— 只取**日历日**，与任何本地时区无关。
  return DateTime.utc(y, mo, d).millisecondsSinceEpoch ~/ 86400000;
}

/// UTC 日序数 → `YYYY-MM-DD`。
String habitOrdinalToDateKey(int ordinal) {
  final t = DateTime.utc(1970, 1, 1).add(Duration(days: ordinal));
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)}';
}

/// 某习惯的打卡日序数集合（**只取该习惯**；非法键跳过——惰性噪声不炸整库）。
Set<int> _habitCheckinOrdinals(String habitId, List<HabitCheckin> checkins) {
  final out = <int>{};
  for (final c in checkins) {
    if (c['habitId'] != habitId) continue;
    final ord = habitDayOrdinal(c['dateKey']);
    if (ord != null) out.add(ord);
  }
  return out;
}

/// 当前连续天数（**派生值不落盘**，查询时现算；§15.2 候选算法）。
///
/// 算法（HABIT-AC-09/10 候选口径）：
///   · **今天已打** → 从今天向前逐日计；
///   · **今天未打且昨日已打** → 从昨日向前计（今天未结束，不断今天）；
///   · 昨日也缺 → **0**；
///   · **下界 = 保存的创建本地日**（创建日冻结；创建前噪声不进连续）；
///   · **不计未来键**（今天之后的打卡键是噪声，不参与计数）；
///   · 撤销今天的打卡后按同算法重算（不落盘 → 自然重算）。
int habitStreak(HabitRecord habit, List<HabitCheckin> checkins, String today) {
  final todayOrd = habitDayOrdinal(today);
  final creationOrd = habitDayOrdinal(habit['createdAtLocalDay']);
  if (todayOrd == null) return 0; // 「今天」不合法 → 不猜（0）
  if (creationOrd == null) return 0; // 创建日损坏 → 不猜
  final id = habit['id'];
  if (id is! String || id.isEmpty) return 0;
  final days = _habitCheckinOrdinals(id, checkins);
  var start = -1;
  if (days.contains(todayOrd)) {
    start = todayOrd;
  } else if (days.contains(todayOrd - 1)) {
    start = todayOrd - 1;
  } else {
    return 0;
  }
  // ⚠️ 下界：起点本身早于创建日 → **不计**（创建前噪声 / 回拨不虚增连续）。
  if (start < creationOrd) return 0;
  var count = 0;
  var cur = start;
  while (cur >= creationOrd && days.contains(cur)) {
    count++;
    cur--;
  }
  return count;
}

/// 某习惯某一天是否已打卡（`(habitId, dateKey)` 唯一 → 存在即已打）。
bool habitHasCheckedOn(
  HabitRecord habit,
  List<HabitCheckin> checkins,
  String dateKey,
) {
  final id = habit['id'];
  if (id is! String) return false;
  for (final c in checkins) {
    if (c['habitId'] == id && c['dateKey'] == dateKey) return true;
  }
  return false;
}

/// 某习惯在 `YYYY-MM` 月内的**已打卡日列表**（升序 `YYYY-MM-DD`；历史只读）。
///
/// ⚠️ 只回**真实打卡的日子**（未打卡日如实缺席——负面标签由呈现层负责，
///   HABIT-AC-04）；月参数不合法 → 空列表（不猜）。
List<String> habitCheckedDaysInMonth(
  HabitRecord habit,
  List<HabitCheckin> checkins,
  String month,
) {
  final m = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(month.trim());
  if (m == null) return const <String>[];
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  if (mo < 1 || mo > 12) return const <String>[];
  final firstOrd = habitDayOrdinal('$y-${m.group(2)}-01');
  if (firstOrd == null) return const <String>[];
  // 月长按真实日历（闰年）——不做 +24h 迭代，直接枚举序数区间。
  const dim = <int>[31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  final isLeap = (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;
  final len = mo == 2 ? (isLeap ? 29 : 28) : dim[mo - 1];
  final id = habit['id'];
  if (id is! String || id.isEmpty) return const <String>[];
  final days = _habitCheckinOrdinals(id, checkins);
  final out = <String>[];
  for (var i = 0; i < len; i++) {
    final ord = firstOrd + i;
    if (days.contains(ord)) out.add(habitOrdinalToDateKey(ord));
  }
  return out;
}
