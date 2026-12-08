// ============================================================================
// widgets/widget_projection.dart —— 桌面小组件**投影 schema**（批 9 S6 · §5.2）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §5.2（六类只读
//       投影 schema）+ §9 Q8（投影存储载体 = 应用私有文件，原生侧原子写）
//       + docs/design/design-spec.md §6.4/§6.5（固定摘要内容口径）
//       + docs/android/history/decisions.md AD-021（六类只读固定摘要）。
//
// 【纪律】
//   · **纯 Dart、零 IO、零时钟**：本文件只有 schema 与（反）序列化；
//     业务数值全部由 `widget_projection_compute.dart` 的**纯函数**从
//     与数据中心 / 简报**同一 Store 读取**的结果派生（widget 不另算第二套
//     数字，WDG-AC-02/05/06 同源断言）。
//   · **密钥、对话上下文、完整笔记正文一律不进投影**（§5.2）：结构上是
//     **字段白名单**——schema 里根本没有能装密钥 / 正文的槽位（结构性保证，
//     不是靠文本扫描）；笔记只带「派生标题」（显式标题或正文首行，截断）。
//   · `schemaVersion` 独立于业务信封（主信封 5 / todo 1 都不动）。
//   · **computedAt 真实性**（§5.3）：= Dart 计算投影的时刻；原生渲染
//     「更新于 computedAt」，绝不用当前时间覆盖陈旧快照伪造新鲜度。
//
// 【三态口径】（WDG-AC-09 / design-spec §6.4）
//   · `ok`     —— 读到了且有条目；
//   · `empty`  —— 读到了但没有条目（**不得用 0 伪造体重 / 金额**；
//                 已有账本而本月确无支出 → ledger `ok` + `expenseFen=0`，
//                 账本全空 → `empty`，两态分开）；
//   · `readError` —— 读不出来（**不伪装空库**；原生显示「读取失败」）。
// ============================================================================

import 'dart:convert' show jsonEncode, jsonDecode;

/// 投影 schema 版本（**独立于业务信封版本**；§5.2）。
const int kWidgetProjectionSchemaVersion = 1;

/// 各列表域投影的**条数上限**（3~5 条随容量为专业候选 WDG-AC-03；
/// 投影统一带满 5 条，原生按宿主可用高度挑 3 或 5 行，§6.4）。
const int kWidgetProjectionMaxRows = 5;

/// 派生标题的最长码点（超过截断加省略号；**正文永不进投影**，只进首行派生）。
const int kWidgetProjectionTitleMaxCodeUnits = 40;

/// 域状态三态（ok / empty / readError）。
class WidgetDomainStatus {
  const WidgetDomainStatus._();

  /// 读到了且有条目。
  static const String ok = 'ok';

  /// 读到了但没有条目（空态文案由原生渲染，不伪造 0 值）。
  static const String empty = 'empty';

  /// 读不出来（**不伪装空库**；原生显示「读取失败」）。
  static const String readError = 'readError';
}

/// 投影**主题令牌**（Dart 侧按应用三档解析出的色值子集；§6.4「主题候选：
/// 继承应用三档解析结果」——三档共用同一令牌真源 `app_tokens.dart`，
/// 投影只带六个 widget 用得到的令牌，原生不自带第二套色值）。
///
/// ⚠️ 方向 C 可操作版（2026-12-06 §5.2）新增五键：`blue` / `blueD` / `faint` /
///   `block2` / `text2`——勾选圈描边、「打卡」实底、「已打卡」灰底、撤销链接、
///   置灰态的取值；缺键（旧投影文件）由原生按 C 浅色兜底，向后兼容。
class WidgetProjectionTheme {
  /// 构造主题令牌。
  const WidgetProjectionTheme({
    required this.isDark,
    required this.surface,
    required this.text,
    required this.textSub,
    required this.line,
    required this.danger,
    required this.ok,
    this.blue = '',
    this.blueD = '',
    this.faint = '',
    this.block2 = '',
    this.text2 = '',
  });

  /// 是否深色（显式浅 / 深沿用户选择；跟随系统 = 提交时解析系统深浅）。
  final bool isDark;

  /// `--surface`（容器底）。
  final String surface;

  /// `--text`（主文字）。
  final String text;

  /// `--text-sub`（次信息）。
  final String textSub;

  /// `--line`（分隔线）。
  final String line;

  /// `--danger`（逾期 / 危险态文字）。
  final String danger;

  /// `--ok`（完成 / 正常态文字）。
  final String ok;

  /// `--blue`（主色实底：勾选完成 / 打卡钮；浅深同值）。
  final String blue;

  /// `--blue-d`（动作链接文字：撤销）。
  final String blueD;

  /// `--faint`（占位 / 置灰：未完成勾选圈描边、超窗撤销）。
  final String faint;

  /// `--block2`（次级面：已打卡灰底钮）。
  final String block2;

  /// `--text-2`（强调正文：已打卡钮文字）。
  final String text2;

  /// 序列化（**白名单**：只有这十二个键）。
  Map<String, Object?> toMap() => <String, Object?>{
    'isDark': isDark,
    'surface': surface,
    'text': text,
    'textSub': textSub,
    'line': line,
    'danger': danger,
    'ok': ok,
    'blue': blue,
    'blueD': blueD,
    'faint': faint,
    'block2': block2,
    'text2': text2,
  };

  /// 反序列化（缺键 → null，调用方决定兜底）。
  static WidgetProjectionTheme? fromMap(Object? raw) {
    if (raw is! Map) return null;
    return WidgetProjectionTheme(
      isDark: raw['isDark'] == true,
      surface: _str(raw['surface']),
      text: _str(raw['text']),
      textSub: _str(raw['textSub']),
      line: _str(raw['line']),
      danger: _str(raw['danger']),
      ok: _str(raw['ok']),
      blue: _str(raw['blue']),
      blueD: _str(raw['blueD']),
      faint: _str(raw['faint']),
      block2: _str(raw['block2']),
      text2: _str(raw['text2']),
    );
  }
}

/// 待办域投影（逾期 N + 今日到期 N + 少量未完成标题；计数沿 todo F-02 同源）。
class TodoProjection {
  /// 构造待办投影。
  const TodoProjection({
    required this.status,
    required this.overdue,
    required this.today,
    required this.openTotal,
    required this.rows,
  });

  /// 域状态。
  final String status;

  /// 已逾期（未完成且到期日 < 今天；与今日简报同一 scope 口径）。
  final int overdue;

  /// 今日到期（未完成且到期日 ≤ 今天中「今天」的；同上）。
  final int today;

  /// 未完成总数（尾注「另有 N 条」的分母）。
  final int openTotal;

  /// 标题行（逾期在前、到期日升序、稳定 id 打平；≤ [kWidgetProjectionMaxRows]）。
  final List<TodoRowProjection> rows;

  /// 序列化。
  Map<String, Object?> toMap() => <String, Object?>{
    'status': status,
    'overdue': overdue,
    'today': today,
    'openTotal': openTotal,
    'rows': <Object?>[for (final row in rows) row.toMap()],
  };
}

/// 待办标题行（**只有标题与日期派生**，无备注 / 提醒配置等）。
///
/// ⚠️ 方向 C 可操作版（§5.2）行级字段：`completedAt` / `undoExpiresAt` /
///   `writeError`——
///   · `completedAt` 非空 = 该行为「撤销窗口内的已完成行」（勾选完成 +
///     撤销入口；窗口过了由原生按 `undoExpiresAt` 对当前时刻置灰，
///     周期重画只重读文件也能正确置灰）；
///   · `undoExpiresAt` = completedAt + `todoUndoMs`（15 秒硬窗口，AD-034）；
///   · `writeError` 非空 = 小组件发起的写入失败，原生如实渲染「没打上，
///     重试」并允许原按钮重试同一动作；成功后的重算天然不带此字段。
///   缺键（旧投影）→ null，向后兼容。
class TodoRowProjection {
  /// 构造待办标题行。
  const TodoRowProjection({
    required this.id,
    required this.title,
    required this.overdue,
    this.dueDate,
    this.completedAt,
    this.undoExpiresAt,
    this.writeError,
  });

  /// 稳定 id（点击深链到该条详情用）。
  final String id;

  /// 标题（截断规则同 [deriveProjectionTitle]）。
  final String title;

  /// 是否已逾期（原生据此走 `--danger` 色）。
  final bool overdue;

  /// 到期日（`YYYY-MM-DD`；可空）。
  final String? dueDate;

  /// 完成时刻（毫秒；null = 未完成行）。
  final int? completedAt;

  /// 撤销窗口截止（毫秒；null = 无撤销入口）。
  final int? undoExpiresAt;

  /// 行级写失败标记（稳定原因码；null = 无失败）。
  final String? writeError;

  /// 序列化。
  Map<String, Object?> toMap() => <String, Object?>{
    'id': id,
    'title': title,
    'overdue': overdue,
    'dueDate': dueDate,
    'completedAt': completedAt,
    'undoExpiresAt': undoExpiresAt,
    'writeError': writeError,
  };
}

/// 物品域投影（最近到期的管理中物品：名称 + 剩余天数；已过期在前、到期日升序）。
class ItemsProjection {
  /// 构造物品投影。
  const ItemsProjection({
    required this.status,
    required this.total,
    required this.rows,
    this.todayCount = 0,
  });

  /// 域状态。
  final String status;

  /// 有有效到期日的管理中物品总数（尾注分母；日期无效的物品不进行也不进数）。
  final int total;

  /// 行（≤ [kWidgetProjectionMaxRows]）。
  final List<ItemRowProjection> rows;

  /// 今天到期数（剩余 0 天的行数，全量行内统计非截断行；标题计数右上角用，
  /// 方向 C 重画 §5.2；同源 = 仓储剩余天数同一规则层，原生不自算）。
  final int todayCount;

  /// 序列化。
  Map<String, Object?> toMap() => <String, Object?>{
    'status': status,
    'total': total,
    'todayCount': todayCount,
    'rows': <Object?>[for (final row in rows) row.toMap()],
  };
}

/// 物品行（`days` < 0 = 已过期；**不伪造到期日**——日期无效的物品不进投影）。
class ItemRowProjection {
  /// 构造物品行。
  const ItemRowProjection({
    required this.id,
    required this.name,
    required this.dateKey,
    required this.days,
  });

  /// 稳定 id。
  final String id;

  /// 物品名。
  final String name;

  /// 有效到期日（`YYYY-MM-DD`，三组取 min 的派生值）。
  final String dateKey;

  /// 剩余天数（自然日；负数 = 已过期）。
  final int days;

  /// 序列化。
  Map<String, Object?> toMap() => <String, Object?>{
    'id': id,
    'name': name,
    'dateKey': dateKey,
    'days': days,
  };
}

/// 笔记域投影（最近更新的**派生标题**；**正文永不进投影**）。
class NotesProjection {
  /// 构造笔记投影。
  const NotesProjection({
    required this.status,
    required this.total,
    required this.rows,
  });

  /// 域状态。
  final String status;

  /// 笔记总数（尾注分母）。
  final int total;

  /// 行（updatedAt 倒序、id 打平；≤ [kWidgetProjectionMaxRows]）。
  final List<NoteRowProjection> rows;

  /// 序列化。
  Map<String, Object?> toMap() => <String, Object?>{
    'status': status,
    'total': total,
    'rows': <Object?>[for (final row in rows) row.toMap()],
  };
}

/// 笔记行（标题 = 显式标题或正文首行派生；**无正文字段**——结构白名单）。
class NoteRowProjection {
  /// 构造笔记行。
  const NoteRowProjection({
    required this.id,
    required this.title,
    required this.updatedAt,
  });

  /// 稳定 id。
  final String id;

  /// 派生标题（截断 ≤ [kWidgetProjectionTitleMaxCodeUnits]）。
  final String title;

  /// 最近更新时刻（毫秒；倒序依据）。
  final int updatedAt;

  /// 序列化。
  Map<String, Object?> toMap() => <String, Object?>{
    'id': id,
    'title': title,
    'updatedAt': updatedAt,
  };
}

/// 习惯域投影（今日状态 + 当前连续天数；与习惯模块同一 streak 算法）。
class HabitsProjection {
  /// 构造习惯投影。
  const HabitsProjection({
    required this.status,
    required this.total,
    required this.dateKey,
    required this.rows,
  });

  /// 域状态。
  final String status;

  /// 习惯总数（尾注分母）。
  final int total;

  /// 「今日」的本地日（旧日期快照由原生明示计算日，§6.4）。
  final String dateKey;

  /// 行（未打在前、创建顺序 / id 稳定打平；≤ [kWidgetProjectionMaxRows]）。
  final List<HabitRowProjection> rows;

  /// 序列化。
  Map<String, Object?> toMap() => <String, Object?>{
    'status': status,
    'total': total,
    'dateKey': dateKey,
    'rows': <Object?>[for (final row in rows) row.toMap()],
  };
}

/// 习惯行（今日状态 + 连续数；方向 C 可操作版：行即打卡入口——
///   `writeError` 非空 = 小组件打卡 / 撤卡写入失败，原生如实渲染
///   「没打上，重试」并允许重试同一动作；缺键（旧投影）→ null 兼容）。
class HabitRowProjection {
  /// 构造习惯行。
  const HabitRowProjection({
    required this.id,
    required this.name,
    required this.doneToday,
    required this.streak,
    this.writeError,
  });

  /// 稳定 id。
  final String id;

  /// 习惯名。
  final String name;

  /// 今天是否已打卡（`(habitId, dateKey)` 唯一 → 存在即已打）。
  final bool doneToday;

  /// 当前连续天数（`habitStreak` 候选算法同源）。
  final int streak;

  /// 行级写失败标记（稳定原因码；null = 无失败）。
  final String? writeError;

  /// 序列化。
  Map<String, Object?> toMap() => <String, Object?>{
    'id': id,
    'name': name,
    'doneToday': doneToday,
    'streak': streak,
    'writeError': writeError,
  };
}

/// 记账域投影（**设备当前本月支出** 1 组；沿 F-05 不混收入、不变成今日收支）。
class LedgerProjection {
  /// 构造记账投影。
  const LedgerProjection({
    required this.status,
    required this.monthKey,
    required this.expenseFen,
  });

  /// 域状态（`empty` = 账本全空；`ok` + `expenseFen=0` = 已有账本但本月无支出）。
  final String status;

  /// 所属月（`YYYY-MM`；跨月必须重算——重算前由原生按 computedAt/dateKey
  /// 明示「上次计算」，不只换月份标签）。
  final String monthKey;

  /// 本月支出（**整数分**；元格式化由原生按分换算，不做浮点累加）。
  final int expenseFen;

  /// 序列化。
  Map<String, Object?> toMap() => <String, Object?>{
    'status': status,
    'monthKey': monthKey,
    'expenseFen': expenseFen,
  };
}

/// 体重域投影（最新值及真实变化；只有 1 条不造变化，无红绿好坏）。
class WeightProjection {
  /// 构造体重投影。
  const WeightProjection({
    required this.status,
    required this.latestDisplay,
    required this.unit,
    required this.latestDateKey,
    required this.hasDelta,
    this.deltaDisplay,
  });

  /// 域状态。
  final String status;

  /// 最新值显示串（按显示单位换算，沿体重模块显示规则）。
  final String latestDisplay;

  /// 显示单位标识（`kg` / `jin` / `lb`）。
  final String unit;

  /// 最新记录的真实日期（`YYYY-MM-DD`；§6.5「最新体重及真实日期」）。
  final String latestDateKey;

  /// 是否有「较上次」（前一条存在才为 true；**只有 1 条不造变化**）。
  final bool hasDelta;

  /// 变化显示串（`+0.5` / `-0.3`，先整数克相减再换算；无变化 → null）。
  final String? deltaDisplay;

  /// 序列化。
  Map<String, Object?> toMap() => <String, Object?>{
    'status': status,
    'latestDisplay': latestDisplay,
    'unit': unit,
    'latestDateKey': latestDateKey,
    'hasDelta': hasDelta,
    'deltaDisplay': deltaDisplay,
  };
}

/// 六域投影根（**一个投影文件整体原子写**，§5.3 单文件单次提交）。
class WidgetProjection {
  /// 构造投影根。
  const WidgetProjection({
    required this.schemaVersion,
    required this.revision,
    required this.computedAt,
    required this.computedAtMillis,
    required this.dateKey,
    required this.monthKey,
    required this.zone,
    required this.theme,
    required this.todo,
    required this.items,
    required this.notes,
    required this.habits,
    required this.ledger,
    required this.weight,
    this.dashboard,
  });

  /// schema 版本（[kWidgetProjectionSchemaVersion]）。
  final int schemaVersion;

  /// 提交序号（引擎每次成功计算 +1；**可观测「同内容也提交了新投影」**）。
  final int revision;

  /// **计算时刻**（ISO 8601 含本地偏移；真实性的唯一时间源）。
  final String computedAt;

  /// 计算时刻毫秒（原生页脚格式化用；与 [computedAt] 同一时刻）。
  final int computedAtMillis;

  /// 计算时的设备本地日（`YYYY-MM-DD`；原生判陈旧：≠ 设备今天 → 提示）。
  final String dateKey;

  /// 计算时的本月（`YYYY-MM`）。
  final String monthKey;

  /// 计算时的设备 IANA 时区（取不到 → 空串；原生只按 dateKey 判陈旧）。
  final String zone;

  /// 主题令牌（§6.4 主题候选：继承应用三档解析结果）。
  final WidgetProjectionTheme theme;

  /// 待办域。
  final TodoProjection todo;

  /// 物品域。
  final ItemsProjection items;

  /// 笔记域。
  final NotesProjection notes;

  /// 习惯域。
  final HabitsProjection habits;

  /// 记账域。
  final LedgerProjection ledger;

  /// 体重域。
  final WeightProjection weight;

  /// Additive full-source dashboard payload; absent in older cached projections.
  final Map<String, Object?>? dashboard;

  /// 六域状态汇总（`todo/items/notes/habits/ledger/weight` → ok/empty/readError）。
  ///
  /// ⚠️ 原生**只信这一张表**渲染空 / 错态，不自行从 rows 推断（防止
  ///   「读失败但残留 rows」这类中间态被画成假空）。
  Map<String, String> get errors => <String, String>{
    'todo': todo.status,
    'items': items.status,
    'notes': notes.status,
    'habits': habits.status,
    'ledger': ledger.status,
    'weight': weight.status,
  };

  /// 序列化（**字段白名单**——这里没有的键就不会出现在文件里）。
  Map<String, Object?> toMap() => <String, Object?>{
    'schemaVersion': schemaVersion,
    'revision': revision,
    'computedAt': computedAt,
    'computedAtMillis': computedAtMillis,
    'dateKey': dateKey,
    'monthKey': monthKey,
    'zone': zone,
    'theme': theme.toMap(),
    'todo': todo.toMap(),
    'items': items.toMap(),
    'notes': notes.toMap(),
    'habits': habits.toMap(),
    'ledger': ledger.toMap(),
    'weight': weight.toMap(),
    if (dashboard != null) 'dashboard': dashboard,
    'errors': errors,
  };

  /// 编码为 JSON 文本（原生侧持久化 + 渲染的**唯一载荷**）。
  String encode() => jsonEncode(toMap());

  /// 从 JSON 文本解码（测试与原生对账用；形状不符 → null，不猜）。
  static WidgetProjection? tryDecode(String json) {
    Object? parsed;
    try {
      parsed = jsonDecode(json);
    } on Object {
      return null;
    }
    if (parsed is! Map) return null;
    final m = parsed;
    if (m['schemaVersion'] != kWidgetProjectionSchemaVersion) return null;
    final todo = m['todo'];
    final items = m['items'];
    final notes = m['notes'];
    final habits = m['habits'];
    final ledger = m['ledger'];
    final weight = m['weight'];
    final theme = WidgetProjectionTheme.fromMap(m['theme']);
    if (todo is! Map ||
        items is! Map ||
        notes is! Map ||
        habits is! Map ||
        ledger is! Map ||
        weight is! Map ||
        theme == null) {
      return null;
    }
    return WidgetProjection(
      schemaVersion: kWidgetProjectionSchemaVersion,
      revision: _int(m['revision']),
      computedAt: _str(m['computedAt']),
      computedAtMillis: _int(m['computedAtMillis']),
      dateKey: _str(m['dateKey']),
      monthKey: _str(m['monthKey']),
      zone: _str(m['zone']),
      theme: theme,
      dashboard: m['dashboard'] is Map
          ? Map<String, Object?>.from(m['dashboard'] as Map)
          : null,
      todo: TodoProjection(
        status: _str(todo['status']),
        overdue: _int(todo['overdue']),
        today: _int(todo['today']),
        openTotal: _int(todo['openTotal']),
        rows: _rows(todo['rows'], _todoRowFromMap),
      ),
      items: ItemsProjection(
        status: _str(items['status']),
        total: _int(items['total']),
        todayCount: _int(items['todayCount']),
        rows: _rows(items['rows'], _itemRowFromMap),
      ),
      notes: NotesProjection(
        status: _str(notes['status']),
        total: _int(notes['total']),
        rows: _rows(notes['rows'], _noteRowFromMap),
      ),
      habits: HabitsProjection(
        status: _str(habits['status']),
        total: _int(habits['total']),
        dateKey: _str(habits['dateKey']),
        rows: _rows(habits['rows'], _habitRowFromMap),
      ),
      ledger: LedgerProjection(
        status: _str(ledger['status']),
        monthKey: _str(ledger['monthKey']),
        expenseFen: _int(ledger['expenseFen']),
      ),
      weight: WeightProjection(
        status: _str(weight['status']),
        latestDisplay: _str(weight['latestDisplay']),
        unit: _str(weight['unit']),
        latestDateKey: _str(weight['latestDateKey']),
        hasDelta: weight['hasDelta'] == true,
        deltaDisplay: weight['deltaDisplay'] is String
            ? weight['deltaDisplay'] as String
            : null,
      ),
    );
  }
}

// ============================================================================
// 行反序列化（tryDecode 用；与 toMap 一一对应）
// ============================================================================

/// TodoRowProjection 反序列化（形状不符 → null；方向 C 行级字段缺键 → null 兼容）。
TodoRowProjection? _todoRowFromMap(Object? raw) {
  if (raw is! Map) return null;
  final id = raw['id'];
  final title = raw['title'];
  if (id is! String || title is! String) return null;
  return TodoRowProjection(
    id: id,
    title: title,
    overdue: raw['overdue'] == true,
    dueDate: raw['dueDate'] is String ? raw['dueDate'] as String : null,
    completedAt: _nullableInt(raw['completedAt']),
    undoExpiresAt: _nullableInt(raw['undoExpiresAt']),
    writeError: raw['writeError'] is String
        ? raw['writeError'] as String
        : null,
  );
}

/// ItemRowProjection 反序列化（形状不符 → null）。
ItemRowProjection? _itemRowFromMap(Object? raw) {
  if (raw is! Map) return null;
  final id = raw['id'];
  final name = raw['name'];
  final dateKey = raw['dateKey'];
  if (id is! String || name is! String || dateKey is! String) return null;
  return ItemRowProjection(
    id: id,
    name: name,
    dateKey: dateKey,
    days: _int(raw['days']),
  );
}

/// NoteRowProjection 反序列化（形状不符 → null）。
NoteRowProjection? _noteRowFromMap(Object? raw) {
  if (raw is! Map) return null;
  final id = raw['id'];
  final title = raw['title'];
  if (id is! String || title is! String) return null;
  return NoteRowProjection(
    id: id,
    title: title,
    updatedAt: _int(raw['updatedAt']),
  );
}

/// HabitRowProjection 反序列化（形状不符 → null；writeError 缺键 → null 兼容）。
HabitRowProjection? _habitRowFromMap(Object? raw) {
  if (raw is! Map) return null;
  final id = raw['id'];
  final name = raw['name'];
  if (id is! String || name is! String) return null;
  return HabitRowProjection(
    id: id,
    name: name,
    doneToday: raw['doneToday'] == true,
    streak: _int(raw['streak']),
    writeError: raw['writeError'] is String
        ? raw['writeError'] as String
        : null,
  );
}

/// 派生标题（**显式标题或正文首行**；截断到 [kWidgetProjectionTitleMaxCodeUnits]）。
///
/// ⚠️ 这是笔记域「正文 → 标题」的唯一通道：截断后的首行进投影，
///   首行之外的正文**永不**出现在任何投影字段里（NOTE 正文排除断言的
///   结构保证）。
String deriveProjectionTitle(String explicitTitle, String body) {
  var source = explicitTitle.trim();
  if (source.isEmpty) {
    for (final line in body.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isNotEmpty) {
        source = trimmed;
        break;
      }
    }
  }
  if (source.length > kWidgetProjectionTitleMaxCodeUnits) {
    return '${source.substring(0, kWidgetProjectionTitleMaxCodeUnits)}…';
  }
  return source;
}

/// 通用行解码（列表形状不符 → 空列表，不抛）。
List<R> _rows<R>(Object? raw, R? Function(Object?) parse) {
  if (raw is! List) return <R>[];
  final out = <R>[];
  for (final item in raw) {
    final row = parse(item);
    if (row != null) out.add(row);
  }
  return out;
}

String _str(Object? v) => v is String ? v : '';
int _int(Object? v) => v is num && v.isFinite ? v.toInt() : 0;

/// 可空整数（缺键 / 形状不符 → null；行级时间字段向后兼容用）。
int? _nullableInt(Object? v) => v is num && v.isFinite ? v.toInt() : null;
