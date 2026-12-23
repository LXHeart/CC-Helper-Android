/// P1-2 记忆升级 · 摘要层（第三层）：每周本地摘要。
///
/// **不调 LLM**：纯规则聚合本周四类事实——新增待办 / 完成待办 / 消费 / 打卡，
/// 供今日简报与对话引用。生成频率为每周一次（周一为周起始），同一周重复
/// 生成只覆盖同一条记录，不产生重复摘要。
///
/// 文案纪律与简报一致：只呈现中性事实，不评价、不催办；某个域读不出来时
/// 如实标「读取失败」，不伪装为 0。
library;

/// 一周的聚合输入（由 [WeeklySummaryCollector] 从各域现算而来）。
class WeeklyStats {
  /// 构造一周统计；为 null 的域 = 该域读失败（不是 0）。
  const WeeklyStats({
    required this.weekStart,
    this.todosAdded,
    this.todosCompleted,
    this.expenseFen,
    this.incomeFen,
    this.ledgerCount,
    this.habitCheckIns,
    this.habitsAvailable = true,
  });

  /// 周起始（周一，`YYYY-MM-DD`）。
  final String weekStart;

  /// 本周新增待办数。
  final int? todosAdded;

  /// 本周完成待办数。
  final int? todosCompleted;

  /// 本周支出（分，整数累加）。
  final int? expenseFen;

  /// 本周收入（分，整数累加）。
  final int? incomeFen;

  /// 本周记账笔数。
  final int? ledgerCount;

  /// 本周打卡次数。
  final int? habitCheckIns;

  /// 是否接了习惯域（未接时摘要里不出现打卡行，而不是谎报失败）。
  final bool habitsAvailable;

  /// Whether any available domain has activity in this week.
  ///
  /// A failed read is not an empty week: the summary still needs to show the
  /// failure instead of claiming there was nothing to record.
  bool get hasActivity =>
      (todosAdded ?? 0) > 0 ||
      (todosCompleted ?? 0) > 0 ||
      (ledgerCount ?? 0) > 0 ||
      (habitsAvailable && (habitCheckIns ?? 0) > 0);

  /// Whether an available domain failed to read.
  bool get hasReadFailure =>
      todosAdded == null ||
      todosCompleted == null ||
      expenseFen == null ||
      incomeFen == null ||
      ledgerCount == null ||
      (habitsAvailable && habitCheckIns == null);

  /// A genuine empty week with every available domain read successfully.
  bool get isEmptyWeek => !hasReadFailure && !hasActivity;
}

/// 一条周摘要（本地生成、可引用）。
class WeeklySummary {
  /// 构造周摘要。
  const WeeklySummary({
    required this.weekStart,
    required this.lines,
    required this.generatedAt,
  });

  /// 周起始（周一，`YYYY-MM-DD`）。
  final String weekStart;

  /// 摘要行（中性事实，每行 ≤200 字）。
  final List<String> lines;

  /// 生成时刻（毫秒）。
  final int generatedAt;

  /// 供简报 / 对话引用的纯文本（行与行之间换行）。
  String toText() => lines.join('\n');

  /// 存储形态。
  Map<String, Object> toJson() => <String, Object>{
    'weekStart': weekStart,
    'lines': lines,
    'generatedAt': generatedAt,
  };

  /// 严格解码；畸形返回 null（不静默丢弃，由读侧按损坏处理）。
  static WeeklySummary? decode(Object? raw) {
    if (raw is! Map) return null;
    final weekStart = raw['weekStart'];
    final lines = raw['lines'];
    final generatedAt = raw['generatedAt'];
    if (weekStart is! String ||
        !isRealDateKey(weekStart) ||
        lines is! List ||
        lines.isEmpty ||
        lines.length > 8 ||
        lines.any(
          (line) => line is! String || line.isEmpty || line.length > 200,
        ) ||
        generatedAt is! int ||
        generatedAt < 0) {
      return null;
    }
    return WeeklySummary(
      weekStart: weekStart,
      lines: lines.map((line) => line as String).toList(growable: false),
      generatedAt: generatedAt,
    );
  }
}

/// `YYYY-MM-DD` 是否为真实日历日（不猜、不补）。
bool isRealDateKey(String value) {
  final parts = value.split('-');
  if (parts.length != 3) return false;
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  final day = int.tryParse(parts[2]);
  if (year == null || month == null || day == null) return false;
  if (parts[0].length != 4 || parts[1].length != 2 || parts[2].length != 2) {
    return false;
  }
  try {
    final date = DateTime(year, month, day);
    return date.year == year && date.month == month && date.day == day;
  } on Object {
    return false;
  }
}

/// 给定日期所在周的周一（`YYYY-MM-DD`，本地日）。
String mondayKeyOf(DateTime day) {
  final monday = DateTime(
    day.year,
    day.month,
    day.day,
  ).subtract(Duration(days: day.weekday - DateTime.monday));
  String two(int value) => value.toString().padLeft(2, '0');
  return '${monday.year}-${two(monday.month)}-${two(monday.day)}';
}

/// 周起始向后推 [days] 天的日期键（本地日）。
String addDaysKey(String weekStart, int days) {
  final parts = weekStart.split('-');
  final start = DateTime(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
  ).add(Duration(days: days));
  String two(int value) => value.toString().padLeft(2, '0');
  return '${start.year}-${two(start.month)}-${two(start.day)}';
}

/// 纯规则聚合：统计 → 摘要行（零网络请求、零 LLM 调用）。
class WeeklySummaryBuilder {
  /// 构造聚合器（可注入时钟，便于测试）。
  WeeklySummaryBuilder({DateTime Function()? now}) : now = now ?? DateTime.now;

  /// 生成时刻的时钟。
  final DateTime Function() now;

  /// 聚合一次周摘要。
  WeeklySummary build(WeeklyStats stats) {
    final lines = <String>[];
    if (stats.todosAdded == null || stats.todosCompleted == null) {
      lines.add('待办：读取失败');
    } else {
      lines.add('新增待办 ${stats.todosAdded} 项 · 完成 ${stats.todosCompleted} 项');
    }
    if (stats.expenseFen == null ||
        stats.incomeFen == null ||
        stats.ledgerCount == null) {
      lines.add('记账：读取失败');
    } else {
      lines.add(
        '记账 ${stats.ledgerCount} 笔 · 支出 ${_yuan(stats.expenseFen!)} · '
        '收入 ${_yuan(stats.incomeFen!)}',
      );
    }
    if (stats.habitsAvailable) {
      if (stats.habitCheckIns == null) {
        lines.add('打卡：读取失败');
      } else {
        lines.add('习惯打卡 ${stats.habitCheckIns} 次');
      }
    }
    return WeeklySummary(
      weekStart: stats.weekStart,
      lines: lines,
      generatedAt: now().millisecondsSinceEpoch,
    );
  }

  /// 分 → 元（两位小数；整数分格式化，与简报同口径）。
  static String _yuan(int fen) {
    final negative = fen < 0;
    final abs = negative ? -fen : fen;
    final text = '${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
    return negative ? '-$text' : text;
  }
}
