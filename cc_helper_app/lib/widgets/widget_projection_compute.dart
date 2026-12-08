// ============================================================================
// widgets/widget_projection_compute.dart —— 投影**计算纯函数**（批 9 S6 · §5.2）
// ----------------------------------------------------------------------------
// 依据：工程设计 §5.2（六类只读投影 schema）+ 需求稿 §10.3 通用规则
//       「数据同源：小组件上的数字与简报 / 数据中心一致」
//       + design-spec §6.4/§6.5（固定摘要内容口径）。
//
// 【同源纪律（本文件最重要的一句话）】
//   · 本函数**不自算业务数值**：计数 / 汇总 / 换算全部消费**与数据中心、
//     今日简报同一 Store / 同一规则层**的读取结果——
//       待办计数 = `TodoRepository.list(scope: 'today' | 'overdue')` 长度
//         （F-02，简报 `_todoItem` 同一调用），本函数不按日期重判；
//       物品行 = `ExpiryRepository.list`（到期日升序在仓储内排好）+
//         `effectiveExpiryDate` / `remainingDaysOf`（数据中心列表同一规则层）；
//       记账月支出 = `LedgerRepository.list(monthKey:)` + **整数分累加**
//         （简报 `_ledgerItem` 同一口径，无浮点累加）；
//       体重 = `WeightRepository.list` + `profile()`（先整数克相减再换算，
//         显示换算沿 `weightFromGrams` 体重模块原规则：kg/斤 1 位、磅 2 位）；
//       习惯连续 / 今日状态 = `habitStreak` / `habitHasCheckedOn`
//         （core_logic/habit，习惯日历同一算法）；
//       笔记 = `NotesStore.loadState()`（读侧状态语义同一 Store）。
//   · 本函数**不读盘、不自取时钟**：输入是已读取的快照 + 注入的 now/zone，
//     输出是投影 schema（`widget_projection.dart`）⇒ 表驱动单测可打。
//
// 【三态映射】（WDG-AC-09；读失败不伪装空库）
//   · 读失败判定**沿用各 Store 的既有语义**：todo/notes/habits 用
//     `XxxStore.isReadError(state)` 同口径（五态收敛：ok/empty 之外都是失败）；
//     主信封三域由引擎层捕获仓储守卫抛出的 `ToolReadException` 后置 readError
//     （`weights` 模块错误只挂体重域、`ledgerEntries`/`items` 各自独立——
//     模块级隔离不互相牵连）。
//   · 空态 = 读成功但无条目；ledger 特别区分「账本全空」（empty）与
//     「已有账本但本月确无支出」（ok + expenseFen=0，design-spec §6.4）。
//
// 【computedAt 真实性】computedAt = 调用方注入的 now（引擎传真实计算时刻，
//   绝不伪造；测试注入固定值可断言真实性）。
//
// 【方向 C 可操作版增补（2026-12-06 §5.2）】待办行新增撤销窗口行
//   （completedAt/undoExpiresAt，`todoUndoMs` 15 秒同一边界）；习惯 /
//   待办行新增 writeError（小组件写失败如实标记，由 actions 层在
//   命令层失败后置写）；物品域新增 todayCount（标题计数同源派生）。
// ============================================================================

import '../agent/domain_models.dart'
    show ExpiryRecord, LedgerDirection, LedgerRecord, TodoRecord, WeightEntry;
import '../agent/expiry_rules.dart' show effectiveExpiryDate, remainingDaysOf;
import '../agent/date_utils.dart' show todayIso;
import '../core_logic/habit/habit.dart' show habitHasCheckedOn, habitStreak;
import '../core_logic/todo/todo.dart' show todoUndoMs;
import '../core_logic/weight/weight.dart' show weightFromGrams;
import '../storage/envelope.dart' show CheckIn, Habit, Note;
import '../settings/settings_models.dart' show kDefaultExpiryThresholdDays;
import 'widget_dashboard_projection.dart';
import 'widget_projection.dart';

/// 待投影的**六域读取快照**（引擎层从与数据中心/简报同一 Store 读取后组装）。
///
/// ⚠️ **结构上没有密钥 / 对话上下文 / 笔记正文的槽位**（§5.2 排除项的
///   第一道结构性保证；第二道是投影 schema 的字段白名单）。
class WidgetSourceSnapshot {
  /// 构造快照。
  const WidgetSourceSnapshot({
    required this.todoState,
    required this.todoOpen,
    required this.todoOverdue,
    required this.todoToday,
    required this.items,
    required this.notesState,
    required this.notes,
    required this.habitsState,
    required this.habits,
    required this.checkins,
    required this.ledgerMonth,
    required this.hasAnyLedgerEntry,
    required this.weights,
    required this.weightUnit,
    required this.monthKey,
    this.todoDone = const <TodoRecord>[],
    this.itemsReadFailed = false,
    this.ledgerReadFailed = false,
    this.weightReadFailed = false,
    this.expiryThreshold = kDefaultExpiryThresholdDays,
  });

  // ---- 待办（TodoStore 五态 + 仓储 scope 列表）----

  /// 待办读盘状态（`empty` / `ok` / `corrupted` / `badVersion` / `ioError`）。
  final String todoState;

  /// 未完成全部（仓储 `list(scope: 'open')`）。
  final List<TodoRecord> todoOpen;

  /// 已逾期（仓储 `list(scope: 'overdue')`；F-02 口径）。
  final List<TodoRecord> todoOverdue;

  /// 今日到期（仓储 `list(scope: 'today')`；F-02 口径）。
  final List<TodoRecord> todoToday;

  /// 已完成全部（仓储 `list(scope: 'done')`；撤销窗口行的来源——
  ///   方向 C 可操作版：小组件上勾选完成后 15 秒内（AD-034 `todoUndoMs`）
  ///   该行带 completedAt/undoExpiresAt 留在投影里供撤销，超窗后由
  ///   原生按 `undoExpiresAt` 置灰，下一次重算不再收进行）。
  final List<TodoRecord> todoDone;

  // ---- 物品 ----

  /// 管理中物品（`handledAt` 为空全部；含日期无效——由本函数按有效到期日滤行）。
  final List<ExpiryRecord> items;

  /// 物品域是否读失败（`items` 模块级错误 / 主信封读失败 → true）。
  final bool itemsReadFailed;

  // ---- 笔记（NotesStore 五态 + 条目）----

  /// 笔记读盘状态（五态同待办）。
  final String notesState;

  /// 笔记条目（**正文体**；只有派生标题会进投影）。
  final List<Note> notes;

  // ---- 习惯（HabitsStore 五态 + 条目 + 打卡）----

  /// 习惯读盘状态（五态同待办）。
  final String habitsState;

  /// 习惯条目。
  final List<Habit> habits;

  /// 打卡条目（与习惯同一信封读取）。
  final List<CheckIn> checkins;

  // ---- 记账 ----

  /// 本月账目（仓储 `list(monthKey: 本月)`）。
  final List<LedgerRecord> ledgerMonth;

  /// 账本里**是否还有任何条目**（区分「本月无支出」与「账本全空」）。
  final bool hasAnyLedgerEntry;

  /// 记账域是否读失败（`ledgerEntries` 模块级错误 / 主信封读失败 → true）。
  final bool ledgerReadFailed;

  // ---- 体重 ----

  /// 体重记录（仓储 `list()`：日期倒序、同日创建倒序 → first = 最新）。
  final List<WeightEntry> weights;

  /// 显示单位（`kg` / `jin` / `lb`；来自 `WeightRepository.profile()`）。
  final String weightUnit;

  /// 体重域是否读失败（`weights` 模块级错误 / 主信封读失败 → true）。
  final bool weightReadFailed;

  /// 计算时的本月（`YYYY-MM`；引擎按注入的 now 推导）。
  final String monthKey;

  /// Same persisted near-expiry threshold used by the app schedule.
  final int expiryThreshold;
}

/// 六域投影计算（**纯函数**；口径见文件头「同源纪律」）。
///
/// [now] = 真实计算时刻（computedAt 唯一时间源；引擎传时钟值、测试注入固定值）。
/// [zone] = 设备 IANA 时区（取不到传空串；原生只按 dateKey 判陈旧）。
/// [theme] = 应用三档解析出的主题令牌（§6.4 主题候选）。
/// [expiredUndoFeedbackId] 只用于本次已确认超窗失败的行反馈；取真实完成行，
/// 不延长撤销窗口、不改未完成计数，普通重算清除。
/// [revision] = 提交序号（引擎自增；可观测「同内容也提交了新投影」）。
WidgetProjection computeWidgetProjection({
  required WidgetSourceSnapshot source,
  required DateTime now,
  required String zone,
  required WidgetProjectionTheme theme,
  int revision = 0,
  String? expiredUndoFeedbackId,
  String grouping = 'module',
  bool groupingReadFailed = false,
}) {
  final dateKey = todayIso(now);
  return WidgetProjection(
    schemaVersion: kWidgetProjectionSchemaVersion,
    revision: revision,
    computedAt: _isoWithOffset(now),
    computedAtMillis: now.millisecondsSinceEpoch,
    dateKey: dateKey,
    monthKey: source.monthKey,
    zone: zone,
    theme: theme,
    todo: _computeTodo(
      source,
      dateKey,
      now.millisecondsSinceEpoch,
      expiredUndoFeedbackId,
    ),
    items: _computeItems(source, dateKey),
    notes: _computeNotes(source),
    habits: _computeHabits(source, dateKey),
    ledger: _computeLedger(source),
    weight: _computeWeight(source),
    dashboard: computeWidgetDashboard(
      source: source,
      dateKey: dateKey,
      nowMs: now.millisecondsSinceEpoch,
      grouping: grouping,
      groupingReadFailed: groupingReadFailed,
      expiredUndoFeedbackId: expiredUndoFeedbackId,
    ),
  );
}

// ============================================================================
// 六域各自的三态 + 摘要（全部私有；主入口只有 [computeWidgetProjection]）
// ============================================================================

/// 待办域（逾期 N + 今日到期 N + 少量标题；计数沿仓储 scope **同源**）。
///
/// [nowMs] = 计算时刻毫秒（`now` 同源；撤销窗口行按它判定收不收）。
TodoProjection _computeTodo(
  WidgetSourceSnapshot source,
  String dateKey,
  int nowMs,
  String? expiredUndoFeedbackId,
) {
  // 读失败：TodoStore.isReadError 同口径（五态收敛，不伪装空库）。
  final failed = !(source.todoState == 'ok' || source.todoState == 'empty');
  if (failed) {
    return const TodoProjection(
      status: WidgetDomainStatus.readError,
      overdue: 0,
      today: 0,
      openTotal: 0,
      rows: <TodoRowProjection>[],
    );
  }
  final undoRows = _undoWindowRows(
    source.todoDone,
    dateKey,
    nowMs,
    expiredUndoFeedbackId,
  );
  final empty =
      source.todoOpen.isEmpty &&
      source.todoOverdue.isEmpty &&
      source.todoToday.isEmpty &&
      undoRows.isEmpty;
  if (empty) {
    return const TodoProjection(
      status: WidgetDomainStatus.empty,
      overdue: 0,
      today: 0,
      openTotal: 0,
      rows: <TodoRowProjection>[],
    );
  }
  // ⚠️ 计数取**仓储 scope 列表长度**（与今日简报 `_todoItem` 完全同一调用），
  //    不在本函数里按日期重判（不造第二套「逾期」分组算法，§6.5）。
  //    ⚠️ openTotal 不含撤销窗口内的已完成行（尾注分母 = 未完成总数）。
  final rows = _sortedTodoRows(source.todoOpen, undoRows, dateKey);
  // 本次过期撤销失败行排首位，保证最小桌面容量也能看到真实失败原因。
  // 普通重算不传该 id，仍只保留合法撤销窗口行。
  final feedback = rows.where((row) => row.id == expiredUndoFeedbackId);
  final visibleRows = [
    ...feedback,
    ...rows.where((row) => row.id != expiredUndoFeedbackId),
  ];
  return TodoProjection(
    status: WidgetDomainStatus.ok,
    overdue: source.todoOverdue.length,
    today: source.todoToday.length,
    openTotal: source.todoOpen.length,
    rows: visibleRows.take(kWidgetProjectionMaxRows).toList(),
  );
}

/// 撤销窗口内的已完成行（widget-states 状态 A/B：完成行带勾选 + 撤销入口）。
///
/// ⚠️ 只收「能证明窗口」的行：`completedAt` 缺 / ≤0 / 超过一整个窗口的未来
///   （时钟回拨 / 伪造）不收；`now − completedAt ≥ todoUndoMs` 不收（恰 15 秒
///   整 = 已超窗，与命令层 `todoUndoMs` 窗口同一边界）。允许一个窗口内的
///   「未来」：动作路径命令先落库（completedAt=命令执行时刻）、重算时钟由
///   调用方注入（headless 在命令前取 now，差毫秒级）——按行自身
///   `undoExpiresAt` 判窗如实显示，原生重画时再按当前时刻置灰；否则勾选
///   完成的撤销窗口行会被误判丢弃（widget 显示空库，A1 契约破）。
///   `undoExpiresAt` = completedAt + 窗口。
List<TodoRowProjection> _undoWindowRows(
  List<TodoRecord> done,
  String dateKey,
  int nowMs,
  String? expiredUndoFeedbackId,
) {
  final rows = <TodoRowProjection>[];
  for (final task in done) {
    final completedAt = task.completedAt;
    if (completedAt == null ||
        completedAt <= 0 ||
        completedAt > nowMs + todoUndoMs) {
      continue;
    }
    if (nowMs - completedAt >= todoUndoMs && task.id != expiredUndoFeedbackId) {
      continue;
    }
    rows.add(
      TodoRowProjection(
        id: task.id,
        title: deriveProjectionTitle(task.title, ''),
        overdue: task.dueDate != null && task.dueDate!.compareTo(dateKey) < 0,
        dueDate: task.dueDate,
        completedAt: completedAt,
        undoExpiresAt: completedAt + todoUndoMs,
      ),
    );
  }
  // 刚完成在上（completedAt 倒序），id 打平（候选口径）。
  rows.sort((TodoRowProjection a, TodoRowProjection b) {
    final byTime = (b.completedAt ?? 0).compareTo(a.completedAt ?? 0);
    if (byTime != 0) return byTime;
    return a.id.compareTo(b.id);
  });
  return rows;
}

/// 待办标题行排序（撤销窗口行在前，其余沿 design-spec §6.5 候选：
/// 逾期在前、到期日升序、稳定 id 打平）。
List<TodoRowProjection> _sortedTodoRows(
  List<TodoRecord> open,
  List<TodoRowProjection> undoRows,
  String dateKey,
) {
  final rows = <TodoRowProjection>[
    for (final task in open)
      TodoRowProjection(
        id: task.id,
        title: deriveProjectionTitle(task.title, ''),
        overdue: task.dueDate != null && task.dueDate!.compareTo(dateKey) < 0,
        dueDate: task.dueDate,
      ),
  ];
  rows.sort((TodoRowProjection a, TodoRowProjection b) {
    if (a.overdue != b.overdue) return a.overdue ? -1 : 1;
    final aDue = a.dueDate ?? '9999-12-31';
    final bDue = b.dueDate ?? '9999-12-31';
    final byDue = aDue.compareTo(bDue);
    if (byDue != 0) return byDue;
    return a.id.compareTo(b.id);
  });
  return <TodoRowProjection>[...undoRows, ...rows];
}

/// 物品域（最近到期的管理中物品；已过期在前、到期日升序；**不伪造到期日**）。
ItemsProjection _computeItems(WidgetSourceSnapshot source, String dateKey) {
  if (source.itemsReadFailed) {
    return const ItemsProjection(
      status: WidgetDomainStatus.readError,
      total: 0,
      rows: <ItemRowProjection>[],
    );
  }
  final today = _localDay(dateKey);
  final rows = <ItemRowProjection>[];
  for (final item in source.items) {
    // ⚠️ 有效到期日 = 数据中心同一规则层（三组取 min；一组都没有 → null）。
    //    日期无效的物品：不进行、不进数——剩余天数与「0 天」是两回事
    //    （§6.5「日期无效与读取失败不伪造到期日」）。
    final effective = effectiveExpiryDate(item);
    if (effective == null) continue;
    rows.add(
      ItemRowProjection(
        id: item.id,
        name: item.name,
        dateKey: effective,
        days: remainingDaysOf(item, today),
      ),
    );
  }
  rows.sort((ItemRowProjection a, ItemRowProjection b) {
    final byDate = a.dateKey.compareTo(b.dateKey);
    if (byDate != 0) return byDate;
    return a.id.compareTo(b.id); // 到期同日 → 稳定 id 打平（候选口径）。
  });
  if (rows.isEmpty) {
    return const ItemsProjection(
      status: WidgetDomainStatus.empty,
      total: 0,
      rows: <ItemRowProjection>[],
    );
  }
  // 标题计数（今天到期 N）：全量行内剩余 0 天的条数（非截断行），
  // 同源 = 仓储 `remainingDaysOf` 同一规则层（原生不自算，方向 C 重画 §5.2）。
  final todayCount = rows
      .where((ItemRowProjection row) => row.days == 0)
      .length;
  return ItemsProjection(
    status: WidgetDomainStatus.ok,
    total: rows.length,
    todayCount: todayCount,
    rows: rows.take(kWidgetProjectionMaxRows).toList(),
  );
}

/// 笔记域（最近更新的**派生标题**；正文永不进投影）。
NotesProjection _computeNotes(WidgetSourceSnapshot source) {
  final failed = !(source.notesState == 'ok' || source.notesState == 'empty');
  if (failed) {
    return const NotesProjection(
      status: WidgetDomainStatus.readError,
      total: 0,
      rows: <NoteRowProjection>[],
    );
  }
  if (source.notes.isEmpty) {
    return const NotesProjection(
      status: WidgetDomainStatus.empty,
      total: 0,
      rows: <NoteRowProjection>[],
    );
  }
  final sorted = <Note>[...source.notes]
    ..sort((Note a, Note b) {
      final byTime = b.updatedAt.compareTo(a.updatedAt);
      if (byTime != 0) return byTime;
      return a.id.compareTo(b.id); // id 打平（候选口径）。
    });
  final rows = <NoteRowProjection>[
    for (final note in sorted.take(kWidgetProjectionMaxRows))
      NoteRowProjection(
        id: note.id,
        // ⚠️ 唯一「正文 → 投影」通道 = 派生标题（显式标题或正文首行，截断）；
        //   首行之外的正文不进任何字段（结构白名单保证）。
        title: deriveProjectionTitle(note.title ?? '', note.body),
        updatedAt: note.updatedAt,
      ),
  ];
  return NotesProjection(
    status: WidgetDomainStatus.ok,
    total: source.notes.length,
    rows: rows,
  );
}

/// 习惯域（今日状态 + 当前连续天数；`habitStreak` 同一算法）。
HabitsProjection _computeHabits(WidgetSourceSnapshot source, String dateKey) {
  final failed = !(source.habitsState == 'ok' || source.habitsState == 'empty');
  if (failed) {
    return HabitsProjection(
      status: WidgetDomainStatus.readError,
      total: 0,
      dateKey: dateKey,
      rows: const <HabitRowProjection>[],
    );
  }
  if (source.habits.isEmpty) {
    return HabitsProjection(
      status: WidgetDomainStatus.empty,
      total: 0,
      dateKey: dateKey,
      rows: const <HabitRowProjection>[],
    );
  }
  final habitMaps = <Map<String, dynamic>>[
    for (final habit in source.habits) habit.toMap(),
  ];
  final checkinMaps = <Map<String, dynamic>>[
    for (final checkin in source.checkins) checkin.toMap(),
  ];
  final rows = <HabitRowProjection>[
    for (final habit in source.habits)
      HabitRowProjection(
        id: habit.id,
        name: habit.name,
        doneToday: habitHasCheckedOn(habit.toMap(), checkinMaps, dateKey),
        streak: habitStreak(habit.toMap(), checkinMaps, dateKey),
      ),
  ];
  // design-spec §6.5 候选口径：未打在前、创建顺序（输入序）稳定打平
  //   （List.sort 不保稳 → 装饰序显式带输入下标）。
  return HabitsProjection(
    status: WidgetDomainStatus.ok,
    total: source.habits.length,
    dateKey: dateKey,
    rows: _decorateSort(
      rows,
      habitMaps,
    ).take(kWidgetProjectionMaxRows).toList(),
  );
}

/// 装饰序排序（List.sort 不保稳 → 带输入下标排序还原「创建顺序打平」）。
List<HabitRowProjection> _decorateSort(
  List<HabitRowProjection> rows,
  List<Map<String, dynamic>> habitMaps,
) {
  final inputIndex = <String, int>{
    for (var i = 0; i < habitMaps.length; i++)
      if (habitMaps[i]['id'] is String) habitMaps[i]['id']! as String: i,
  };
  final decorated =
      <(int, HabitRowProjection)>[
        for (final row in rows) (inputIndex[row.id] ?? 1 << 30, row),
      ]..sort(((int, HabitRowProjection) a, (int, HabitRowProjection) b) {
        final byDone = (a.$2.doneToday == b.$2.doneToday)
            ? 0
            : (a.$2.doneToday ? 1 : -1);
        if (byDone != 0) return byDone;
        return a.$1.compareTo(b.$1);
      });
  return <HabitRowProjection>[for (final entry in decorated) entry.$2];
}

/// 记账域（本月支出；**整数分累加**，沿 F-05 不混收入、不变成今日收支）。
LedgerProjection _computeLedger(WidgetSourceSnapshot source) {
  if (source.ledgerReadFailed) {
    return LedgerProjection(
      status: WidgetDomainStatus.readError,
      monthKey: source.monthKey,
      expenseFen: 0,
    );
  }
  var expenseFen = 0;
  for (final entry in source.ledgerMonth) {
    if (entry.direction != LedgerDirection.out) continue;
    expenseFen += entry.amountCents; // 整数分累加（简报同一口径）。
  }
  // 「账本全空」→ empty（空态文案，不伪造 ¥0）；「已有账本但本月无支出」
  // → ok + 0（原生显示 ¥0.00 + 「本月无支出」，design-spec §6.4）。
  if (!source.hasAnyLedgerEntry) {
    return LedgerProjection(
      status: WidgetDomainStatus.empty,
      monthKey: source.monthKey,
      expenseFen: 0,
    );
  }
  return LedgerProjection(
    status: WidgetDomainStatus.ok,
    monthKey: source.monthKey,
    expenseFen: expenseFen,
  );
}

/// 体重域（最新值 + 真实变化；只 1 条不造变化，无红绿好坏）。
WeightProjection _computeWeight(WidgetSourceSnapshot source) {
  if (source.weightReadFailed) {
    return WeightProjection(
      status: WidgetDomainStatus.readError,
      latestDisplay: '',
      unit: source.weightUnit,
      latestDateKey: '',
      hasDelta: false,
    );
  }
  if (source.weights.isEmpty) {
    // ⚠️ 无记录不给 0kg（空态文案由原生渲染，§6.4「空域不得用 0 伪造体重」）。
    return WeightProjection(
      status: WidgetDomainStatus.empty,
      latestDisplay: '',
      unit: source.weightUnit,
      latestDateKey: '',
      hasDelta: false,
    );
  }
  final unit = source.weightUnit;
  final latest = source.weights.first;
  final latestText = _weightText(latest.grams, unit);
  // ⚠️ **先整数克相减，再换算显示单位**（简报 `_weightItem` 同一口径）；
  //   只有 1 条 → 无变化（**不造差值**，WDG-AC-07）。
  String? deltaText;
  if (source.weights.length >= 2) {
    final deltaGrams = latest.grams - source.weights[1].grams;
    deltaText = '${deltaGrams > 0 ? '+' : ''}${_weightText(deltaGrams, unit)}';
  }
  return WeightProjection(
    status: WidgetDomainStatus.ok,
    latestDisplay: latestText,
    unit: unit,
    latestDateKey: latest.dateKey,
    hasDelta: deltaText != null,
    deltaDisplay: deltaText,
  );
}

// ============================================================================
// 小工具（纯；无 IO / 无时钟）
// ============================================================================

/// 克 → 显示数值文本（沿 `weightFromGrams` 体重模块显示规则：kg/斤 1 位、
/// 磅 2 位小数；变化量带着符号进来，负号由数值自带）。
String _weightText(int grams, String unit) {
  final value = weightFromGrams(grams, unit);
  if (value == null) return '';
  return value.toStringAsFixed(unit == 'lb' ? 2 : 1);
}

/// `dateKey` → 本地零点（物品剩余天数的「今天」参数）。
DateTime _localDay(String dateKey) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(dateKey);
  if (m == null) return DateTime(1970);
  return DateTime(
    int.parse(m.group(1)!),
    int.parse(m.group(2)!),
    int.parse(m.group(3)!),
  );
}

/// DateTime → 含本地偏移的 ISO 8601（computedAt；§6.4「更新于=真实数据计算
///   时间 computedAt（含日期/必要时区）」）。
String _isoWithOffset(DateTime now) {
  final local = now.toLocal();
  final offset = local.timeZoneOffset;
  final sign = offset.isNegative ? '-' : '+';
  String two(int v) => v.toString().padLeft(2, '0');
  final offsetText =
      '$sign${two(offset.inHours)}:${two(offset.inMinutes.remainder(60))}';
  return '${local.year.toString().padLeft(4, '0')}-${two(local.month)}-'
      '${two(local.day)}T${two(local.hour)}:${two(local.minute)}:'
      '${two(local.second)}.${local.millisecond.toString().padLeft(3, '0')}'
      '$offsetText';
}
