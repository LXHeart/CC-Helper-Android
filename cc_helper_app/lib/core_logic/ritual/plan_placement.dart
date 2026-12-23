// ============================================================================
// core_logic/ritual/plan_placement.dart —— 每日规划的时段安放（纯计算）
// ----------------------------------------------------------------------------
// 依据：开发手册 §7.2（E1 · 生成与编辑）。
//
// 【职责】只算不取数：可用窗口、已有占用、待办候选都由调用方注入；不读盘、
//   不落库、不发通知。
//
// 【口径】
//   · 占用块先裁到窗口 `[windowStart, windowEnd)`，重叠或相接的合并；
//   · 候选按传入顺序安放：游标从窗口起点走，与占用相交就跳到占用终点再试；
//     `end == 占用起点` 合法（左闭右开）；
//   · 放不下（窗口剩余不足）→ 记未安放并给出缺口分钟，游标不动；
//   · 空闲 = 窗口长度 − 合并后占用长度（与手册 §7.2 第 5 条同口径）。
// ============================================================================

/// 一段占用（左闭右开；分钟数相对当日 00:00）。
class PlanBusyBlock {
  /// 构造占用块。
  const PlanBusyBlock(this.start, this.end);

  /// 起点（含）。
  final int start;

  /// 终点（不含）。
  final int end;

  /// 本块分钟数。
  int get minutes => end > start ? end - start : 0;
}

/// 一个待安放的候选（待办 id + 展示标题 + 本次分钟的临时时长）。
class PlanCandidate {
  /// 构造候选。
  const PlanCandidate({
    required this.id,
    required this.title,
    required this.minutes,
  });

  /// 来源待办 id（保存身份的组成部分）。
  final String id;

  /// 展示标题（按当前来源重新核对，只用于显示）。
  final String title;

  /// 本次安放的分钟数（默认 30；不改待办自身预估）。
  final int minutes;
}

/// 一条已安放的行。
class PlanPlacement {
  /// 构造已安放行。
  const PlanPlacement({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
  });

  /// 来源待办 id。
  final String id;

  /// 展示标题。
  final String title;

  /// 起点（含）。
  final int start;

  /// 终点（不含）。
  final int end;

  /// 本行分钟数。
  int get minutes => end - start;
}

/// 一条没放下的行（缺口 = 所需 − 窗口剩余）。
class PlanUnplaced {
  /// 构造未安放行。
  const PlanUnplaced({
    required this.id,
    required this.title,
    required this.missingMinutes,
  });

  /// 来源待办 id。
  final String id;

  /// 展示标题。
  final String title;

  /// 还差多少分钟。
  final int missingMinutes;
}

/// 一次安放的结果。
class PlanPlacementResult {
  /// 构造结果。
  const PlanPlacementResult({
    required this.windowStart,
    required this.windowEnd,
    required this.busy,
    required this.placed,
    required this.unplaced,
  });

  /// 窗口起点。
  final int windowStart;

  /// 窗口终点。
  final int windowEnd;

  /// 合并后的占用块（已裁到窗口内）。
  final List<PlanBusyBlock> busy;

  /// 已安放行（按安放顺序）。
  final List<PlanPlacement> placed;

  /// 未安放行。
  final List<PlanUnplaced> unplaced;

  /// 合并后占用分钟数。
  int get busyMinutes {
    var total = 0;
    for (final block in busy) {
      total += block.minutes;
    }
    return total;
  }

  /// 空闲分钟数（窗口长度 − 合并后占用）。
  int get freeMinutes {
    final length = windowEnd - windowStart;
    final free = length - busyMinutes;
    return free > 0 ? free : 0;
  }
}

/// 分钟数 → `HH:mm`（越界钳到 `00:00`–`23:59`）。
String planMinutesText(int minutes) {
  final clamped = minutes < 0 ? 0 : (minutes > 1439 ? 1439 : minutes);
  final hh = (clamped ~/ 60).toString().padLeft(2, '0');
  final mm = (clamped % 60).toString().padLeft(2, '0');
  return '$hh:$mm';
}

/// 按窗口与已有占用安放候选（窗口非法 → [ArgumentError]，不猜）。
PlanPlacementResult ritualPlacePlan({
  required int windowStart,
  required int windowEnd,
  required List<PlanBusyBlock> busy,
  required List<PlanCandidate> candidates,
}) {
  if (windowStart < 0 || windowStart >= windowEnd || windowEnd > 1440) {
    throw ArgumentError('可用窗口非法：$windowStart-$windowEnd');
  }
  final clipped = <PlanBusyBlock>[];
  for (final block in busy) {
    final start = block.start < windowStart ? windowStart : block.start;
    final end = block.end > windowEnd ? windowEnd : block.end;
    if (end <= start) continue;
    clipped.add(PlanBusyBlock(start, end));
  }
  clipped.sort(
    (PlanBusyBlock a, PlanBusyBlock b) => a.start.compareTo(b.start),
  );
  final merged = <PlanBusyBlock>[];
  for (final block in clipped) {
    if (merged.isNotEmpty && block.start <= merged.last.end) {
      final last = merged.removeLast();
      merged.add(PlanBusyBlock(last.start, block.end));
    } else {
      merged.add(block);
    }
  }

  var cursor = windowStart;
  final placed = <PlanPlacement>[];
  final unplaced = <PlanUnplaced>[];
  for (final candidate in candidates) {
    if (candidate.minutes <= 0) {
      unplaced.add(
        PlanUnplaced(
          id: candidate.id,
          title: candidate.title,
          missingMinutes: 0,
        ),
      );
      continue;
    }
    for (var guard = 0; guard <= merged.length; guard++) {
      final conflict = _firstConflict(merged, cursor, cursor + candidate.minutes);
      if (conflict == null) break;
      cursor = conflict.end;
    }
    final end = cursor + candidate.minutes;
    if (end > windowEnd) {
      final remaining = windowEnd - cursor;
      unplaced.add(
        PlanUnplaced(
          id: candidate.id,
          title: candidate.title,
          missingMinutes:
              candidate.minutes - (remaining > 0 ? remaining : 0),
        ),
      );
      continue;
    }
    placed.add(
      PlanPlacement(
        id: candidate.id,
        title: candidate.title,
        start: cursor,
        end: end,
      ),
    );
    cursor = end;
  }
  return PlanPlacementResult(
    windowStart: windowStart,
    windowEnd: windowEnd,
    busy: List<PlanBusyBlock>.unmodifiable(merged),
    placed: List<PlanPlacement>.unmodifiable(placed),
    unplaced: List<PlanUnplaced>.unmodifiable(unplaced),
  );
}

/// 与 `[start, end)` 相交的第一段占用（相接不算）。
PlanBusyBlock? _firstConflict(
  List<PlanBusyBlock> merged,
  int start,
  int end,
) {
  for (final block in merged) {
    if (start < block.end && end > block.start) return block;
  }
  return null;
}

/// 手工改过开始时刻后的冲突说明（没有冲突 → null）。
///
/// 口径（手册 §7.2 第 4 条）：逐行看 `start < end`、在窗口内、不与已有占用
///   相交，再看排序后的相邻两行不重叠；冲突只说明事实，不替用户改值。
String? planRowConflictText({
  required int windowStart,
  required int windowEnd,
  required List<PlanBusyBlock> busy,
  required List<PlanPlacement> rows,
}) {
  final ordered = List<PlanPlacement>.of(rows)
    ..sort((PlanPlacement a, PlanPlacement b) => a.start.compareTo(b.start));
  for (final row in ordered) {
    if (row.end <= row.start) {
      return '「${row.title}」的结束要晚于开始。';
    }
    if (row.start < windowStart || row.end > windowEnd) {
      return '「${row.title}」超出可用时段 '
          '${planMinutesText(windowStart)}–${planMinutesText(windowEnd)}。';
    }
    for (final block in busy) {
      if (row.start < block.end && row.end > block.start) {
        return '「${row.title}」和已有日程 '
            '${planMinutesText(block.start)}–${planMinutesText(block.end)} 冲突。';
      }
    }
  }
  for (var i = 1; i < ordered.length; i++) {
    final prev = ordered[i - 1];
    final row = ordered[i];
    if (row.start < prev.end) {
      return '「${row.title}」和上一行「${prev.title}」重叠。';
    }
  }
  return null;
}
