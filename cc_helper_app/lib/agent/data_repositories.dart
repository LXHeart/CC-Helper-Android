// ============================================================================
// agent/data_repositories.dart —— 工具层数据仓储**端口**（接口在前，实现在后）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §3~§7（各模块工具的能力 / 输入 / 行为）
//       + docs/android/architecture/development-plan.md §1.1 分层纪律
//         （「ai/、agent/ 依赖注入（接口在 前、实现在后）」）
//
// 【为什么有这一层】
//   · 批 2 的 **L1 实例**（client-l1-b2）负责 `lib/core_logic/**` + `lib/storage/**`
//     的移植与真实信封实现；本席（client-tools-b2）**不写这两个目录**；
//   · 工具层只认本文件的**端口**，不直接依赖 L1 的实现 → 两席可并行；
//   · 过渡期实现见 `in_memory_data.dart`（内存态）；L1 的真实信封实现就绪后，
//     由适配器实现同一组端口，**provider 绑定换一处即可**（无工具层改动）。
//
// 【落库口径】
//   · 写侧产生 `manual` / `voice` / `chat`（AD-039①：打字对话轮=chat、
//     语音发起轮=voice、表单/数据中心=manual；来源由接线注入 ctx，
//     不在模型 schema、不可被模型自填）；
//   · 金额一律**分**存储；日期一律 `YYYY-MM-DD` 业务归属；
//   · 写盘失败必须**如实失败**（不落库、不给成功文案），由实现方抛
//     [ToolWriteException]（工具层映射为失败卡片，OV-2 / TOOL-AC-24）。
// ============================================================================

import '../storage/envelope.dart' show kNoteMaxTags;
import 'commands/habit_commands.dart';
import 'commands/command_outcome.dart';
import 'commands/ledger_budget_commands.dart';
import 'commands/notes_commands.dart';
import 'commands/schedule_commands.dart';
import 'commands/scheduled_task_commands.dart';
import 'commands/todo_commands.dart';
import 'domain_models.dart';
import 'json_utils.dart' show canonicalJson, fingerprint;

/// 写盘失败（工具层统一捕获 → 失败卡片）。
class ToolWriteException implements Exception {
  /// 构造写盘异常。
  const ToolWriteException(this.reason);

  /// 可读原因（面向用户，不含内部报文）。
  final String reason;

  @override
  String toString() => reason;
}

/// 读盘失败（工具层统一捕获 → 失败卡片）。
///
/// ⚠️ **为什么与写失败分开**：读不出来时**没有任何数据变更**，
///   说「没写进去」是**不实之词** → 单独一类，单独一句文案。
class ToolReadException implements Exception {
  /// 构造读盘异常。
  const ToolReadException(this.reason);

  /// 可读原因（面向用户，不含内部报文）。
  final String reason;

  @override
  String toString() => reason;
}

/// 记账分类（**固定 16 类**，B2.2~B2.4：不可自定义、不可删除）。
class LedgerCategoryDef {
  /// 构造分类定义。
  const LedgerCategoryDef({
    required this.id,
    required this.name,
    required this.direction,
  });

  /// 分类 id（照搬 L1 `LEDGER_CATEGORIES` 的 id）。
  final String id;

  /// 分类中文名（照搬 i18n `ledger.cat.<id>`）。
  final String name;

  /// 收支方向。
  final LedgerDirection direction;
}

/// 固定 16 类（顺序 = L1 常量表顺序；兜底类固定在最后）。
const List<LedgerCategoryDef> kLedgerCategories = <LedgerCategoryDef>[
  LedgerCategoryDef(id: 'food', name: '餐饮', direction: LedgerDirection.out),
  LedgerCategoryDef(
    id: 'transport',
    name: '交通',
    direction: LedgerDirection.out,
  ),
  LedgerCategoryDef(id: 'shopping', name: '购物', direction: LedgerDirection.out),
  LedgerCategoryDef(id: 'daily', name: '日用', direction: LedgerDirection.out),
  LedgerCategoryDef(id: 'housing', name: '居家', direction: LedgerDirection.out),
  LedgerCategoryDef(id: 'medical', name: '医疗', direction: LedgerDirection.out),
  LedgerCategoryDef(
    id: 'entertainment',
    name: '娱乐',
    direction: LedgerDirection.out,
  ),
  LedgerCategoryDef(id: 'telecom', name: '通信', direction: LedgerDirection.out),
  LedgerCategoryDef(id: 'study', name: '学习', direction: LedgerDirection.out),
  LedgerCategoryDef(id: 'social', name: '人情', direction: LedgerDirection.out),
  LedgerCategoryDef(
    id: 'otherExpense',
    name: '其他支出',
    direction: LedgerDirection.out,
  ),
  LedgerCategoryDef(
    id: 'salary',
    name: '工资',
    direction: LedgerDirection.income,
  ),
  LedgerCategoryDef(id: 'bonus', name: '奖金', direction: LedgerDirection.income),
  LedgerCategoryDef(
    id: 'parttime',
    name: '兼职',
    direction: LedgerDirection.income,
  ),
  LedgerCategoryDef(
    id: 'invest',
    name: '理财',
    direction: LedgerDirection.income,
  ),
  LedgerCategoryDef(
    id: 'otherIncome',
    name: '其他收入',
    direction: LedgerDirection.income,
  ),
];

/// 按 id 取分类定义；未登记返回 null。
LedgerCategoryDef? ledgerCategoryById(String id) {
  for (final item in kLedgerCategories) {
    if (item.id == id) return item;
  }
  return null;
}

/// 按 id 取分类名；未登记返回 null。
String? ledgerCategoryName(String id) => ledgerCategoryById(id)?.name;

/// 账目仓储（工具层端口）。
abstract class LedgerRepository {
  /// 列账目（按业务日期归属；可按月 / 日 / 方向 / 关键词过滤）。
  Future<List<LedgerRecord>> list({
    String? monthKey,
    String? dateKey,
    LedgerDirection? direction,
    String? keyword,
  });

  /// 按 id 取一条。
  Future<LedgerRecord?> find(String id);

  /// 新增一条。
  Future<LedgerRecord> add(LedgerRecord record);

  /// 更新一条（同 id 当前值）。
  Future<LedgerRecord> update(LedgerRecord record);

  /// 删除一条；成功返回 true。
  Future<bool> remove(String id);

  /// 清空账目（**仅账目**及其临时态）。
  Future<void> clear();
}

/// 支持在同一次写入中核对预览时的物品。
abstract interface class CheckedExpiryRepository {
  /// 已变更、已删除时拒绝覆盖。
  Future<ExpiryRecord> updateIfCurrent(
    ExpiryRecord record,
    ExpiryRecord expected,
  );
}

/// 保质期仓储（工具层端口）。
abstract class ExpiryRepository {
  /// 列物品（可按状态 / 分类 / 关键词 / 到期窗口过滤）。
  /// [limit] 默认限制 50 条；本地完整管理与统计可传 null 读取全部匹配项。
  Future<List<ExpiryRecord>> list({
    String? status,
    String? categoryId,
    String? keyword,
    int? withinDays,
    bool includeHandled = false,
    int? limit = 50,
  });

  /// 按 id 取一件。
  Future<ExpiryRecord?> find(String id);

  /// 按名称关键词取候选（多候选歧义阶梯用）。
  Future<List<ExpiryRecord>> findByKeyword(String keyword, {int limit = 20});

  /// 新增一件。
  Future<ExpiryRecord> add(ExpiryRecord record);

  /// 更新一件（同 id 当前值）。
  Future<ExpiryRecord> update(ExpiryRecord record);

  /// 删除一件；成功返回 true。
  Future<bool> remove(String id);

  /// 分类列表。
  Future<List<ExpiryCategory>> categories();

  /// 新增分类（1–10 字、不重名）。
  Future<ExpiryCategory> addCategory(String name);

  /// 改名分类。
  Future<ExpiryCategory> renameCategory(String id, String name);

  /// 删除分类（**有物品的分类拒绝删除**）。
  Future<bool> removeCategory(String id);

  /// 三态统计（口径同首页统计卡；已处理与日期无效不计入）。
  Future<ExpiryCounts> stats({String? categoryId});
}

/// 全部在管物品的提醒开关可以一次写入的仓储。
abstract interface class BulkExpiryReminderRepository
    implements ExpiryRepository {
  /// 传日期暂停提醒，传 null 恢复提醒。返回本次实际变更的物品 ID。
  Future<List<String>> setReminderPauseForAll(String? ackAt);
}

/// 确认时锁定来源、去向和受影响的物品。列表排序变化不影响确认。
String categoryDeletionScope({
  required String categoryId,
  required String name,
  required String? moveToCategoryId,
  required String? moveToName,
  required Iterable<String> itemIds,
}) => fingerprint([
  categoryId,
  name,
  moveToCategoryId,
  moveToName,
  itemIds.toList()..sort(),
]);

/// 持久化时将物品迁移与分类删除作为一次提交。
abstract interface class AtomicExpiryRepository {
  /// 非空分类必须指定另一分类。提交前复核确认范围，返回实际迁移件数。
  Future<CommandOutcome> deleteCategoryAtomic(
    String categoryId, {
    String? moveToCategoryId,
    String? expectedScope,
  });
}

/// 待办仓储（工具层端口）。
abstract class TodoRepository {
  /// 列待办（可按范围 / 关键词过滤；范围 = today / overdue / open / done）。
  Future<List<TodoRecord>> list({String? scope, String? keyword});

  /// 按 id 取一条。
  Future<TodoRecord?> find(String id);

  /// 新增一条。
  Future<TodoRecord> add(TodoRecord record);

  /// 更新一条（已完成不可编辑）。
  Future<TodoRecord> update(TodoRecord record);

  /// 完成一条；**重复任务同时生成下一条**（返回新任务，单条时返回 null）。
  Future<TodoRecord?> complete(String id);

  /// 撤销完成（整体回滚，含已生成的下一条）。
  Future<bool> undo(String id);

  /// 清除已完成（**全部完成记录**，含 7 天窗口外）；返回清除条数。
  Future<int> clearCompleted();
}

/// 睡眠仓储（工具层端口；P1-4）。
abstract class SleepRepository {
  /// 列记录（可按某日 / 区间过滤；**日期倒序**）。
  Future<List<SleepEntry>> list({
    String? dateKey,
    String? fromDate,
    String? toDate,
  });

  /// 按 id 取一条。
  Future<SleepEntry?> find(String id);

  /// 取最新一条（指定日期则取该日最新）。
  Future<SleepEntry?> latest({String? dateKey});

  /// 新增一条（同日多条直接新增，不询问覆盖）。
  Future<SleepEntry> add(SleepEntry entry);

  /// 更新一条（同 id 当前值）。
  Future<SleepEntry> update(SleepEntry entry);

  /// 删除一条；成功返回 true。
  Future<bool> remove(String id);
}

/// 按自然月查出的最高记录。确认时必须仍是同一条，且并列名单不变。
class WeightPeak {
  WeightPeak._(this.entry, this.tiedIds)
    : version = canonicalJson([
        entry.dateKey,
        entry.grams,
        entry.note,
        entry.createdAt,
        entry.edited,
        entry.source.name,
        entry.unit,
      ]);

  /// 仅供本机展示和写入核对。
  final WeightEntry entry;

  /// 记录内容和并列编号的快照。并列项共享同一份名单。
  final String version, tiedIds;

  /// 先在完整月份中求最大值，再返回所有并列项。
  static List<WeightPeak> select(Iterable<WeightEntry> rows, String month) {
    final hits = <WeightEntry>[];
    for (final row in rows) {
      if (!row.dateKey.startsWith('$month-')) continue;
      if (hits.isNotEmpty && row.grams < hits.first.grams) continue;
      if (hits.isNotEmpty && row.grams > hits.first.grams) hits.clear();
      hits.add(row);
    }
    final ids = canonicalJson(hits.map((v) => v.id).toList()..sort());
    return [for (final v in hits) WeightPeak._(v, ids)];
  }

  /// 在同一次删除中复核，避免确认后被并发增改的记录替换。
  void verify(Iterable<WeightEntry> rows, String id) {
    final all = rows.toList();
    final current = select(all, entry.dateKey.substring(0, 7));
    if (id != entry.id ||
        all.where((v) => v.id == id).length != 1 ||
        !current.any(
          (p) =>
              p.entry.id == id && p.version == version && p.tiedIds == tiedIds,
        )) {
      throw const ToolWriteException('体重记录或并列结果已变更，请重新查询。');
    }
  }
}

/// 支持删除时原子核对上月最高记录。
abstract interface class CheckedWeightRepository {
  /// 版本或并列名单改变时拒绝删除。
  Future<bool> removePeak(String id, WeightPeak expected);
}

/// 体重仓储（工具层端口）。
abstract class WeightRepository {
  /// 列记录（可按某日 / 区间过滤）。
  Future<List<WeightEntry>> list({
    String? dateKey,
    String? fromDate,
    String? toDate,
  });

  /// 按 id 取一条。
  Future<WeightEntry?> find(String id);

  /// 取最新一条（指定日期则取该日最新）。
  Future<WeightEntry?> latest({String? dateKey});

  /// 新增一条（同日多条直接新增，不询问覆盖）。
  Future<WeightEntry> add(WeightEntry entry);

  /// 更新一条（同 id 当前值）。
  Future<WeightEntry> update(WeightEntry entry);

  /// 删除一条；成功返回 true。
  Future<bool> remove(String id);

  /// 读体重设置。
  Future<WeightProfile> profile();

  /// 写体重设置。
  Future<WeightProfile> saveProfile(WeightProfile profile);
}

/// kit 纯计算服务（端口；**零出网、输入输出皆文本**）。
abstract class KitService {
  /// 单位换算（长度 / 重量 / 面积 / 体积 / 温度 / 存储 / 时间；**不含汇率**）。
  KitOutcome convert({
    required String from,
    required String to,
    required double value,
  });

  /// 日期间隔（自然日口径）。
  KitOutcome dateDiff({required String from, required String to});

  /// BMI 计算（与体重模块同公式同阈值口径；中性呈现）。
  KitOutcome bmi({required double weightKg, required double heightCm});

  /// 选择困难助手（同种子可复现）。
  KitOutcome randomPick({required List<String> options, int? seed});

  /// 金融计算（房贷 / 复利定投；纯公式）。
  KitOutcome finance(Map<String, Object> args);

  /// 开发者文本族（Base64 / URL / 时间戳 / 进制 / 哈希 / UUID / JSON 格式化）。
  KitOutcome text(Map<String, Object> args);
}

/// 工具层依赖包（由 provider 注入）。
class ToolServices {
  /// 构造依赖包。
  const ToolServices({
    required this.ledger,
    required this.expiry,
    required this.todo,
    required this.weight,
    required this.kit,
    this.sleep,
    this.expiryThresholdDays = 7,
    this.noteMaxTags = kNoteMaxTags,
    this.todoCommands,
    this.notesCommands,
    this.habitsCommands,
    this.scheduleCommands,
    this.ledgerBudgetCommands,
    this.scheduledTaskCommands,
  });

  /// 账目仓储。
  final LedgerRepository ledger;

  /// 保质期仓储。
  final ExpiryRepository expiry;

  /// 待办仓储。
  final TodoRepository todo;

  /// 体重仓储。
  final WeightRepository weight;

  /// 睡眠仓储（P1-4；null = 该服务包未接睡眠域 → 工具如实失败，不伪装空库）。
  final SleepRepository? sleep;

  /// kit 计算服务。
  final KitService kit;

  /// 临期阈值（天；默认 7 = expiry PRD §7.3 默认值）。
  final int expiryThresholdDays;

  /// 每条笔记标签上限（PA-0B-gap Q2：设计 2.10 Q2 拍板——用户在设置里自选，
  /// 默认 [kNoteMaxTags] 3）。对话链与界面链**同一上限口径**（设计 2.4，
  /// `_validateNote` 唯一校验）：生产绑定经 `toolServicesProvider` watch
  /// `noteMaxTagsProvider` 注入设置值；过渡期内存实现不传 → 默认 3。
  final int noteMaxTags;

  /// todo 域**权威命令层**（批 9 §2.4：时刻 / 提醒参数只经命令层落库）。
  ///
  /// ⚠️ null = 该服务包未接命令层（过渡期内存实现）→ 工具如实降级走仓储
  ///   （v1 语义，不带 v2 时刻 / 提醒）；生产绑定（persisted）必接。
  final TodoCommands? todoCommands;

  /// 笔记域**权威命令层**（批 9 新域；写路径唯一入口）。
  final NotesCommands? notesCommands;

  /// 习惯域**权威命令层**（批 9 新域；写路径唯一入口）。
  final HabitsCommands? habitsCommands;

  /// 日程域**权威命令层**（P1-1 新域；写路径唯一入口）。
  final ScheduleCommands? scheduleCommands;

  /// 记账闭环域**权威命令层**（P1-3 新域；预算 / 订阅 / 账单写路径唯一入口）。
  final LedgerBudgetCommands? ledgerBudgetCommands;

  /// 定时任务域**权威命令层**（P1-C · PA-2B；建 / 暂停 / 恢复 / 手动执行 /
  /// 删除的写路径唯一入口）。
  ///
  /// ⚠️ null = 该服务包没接定时任务域 → 5 个 `scheduled_task.*` 工具如实失败
  ///   （「数据层还没接上」），**不伪装成「没有任务」**。生产绑定
  ///   （`buildPersistedToolServices` + `chat_controller` 的
  ///   `toolServicesProvider`）必接：那里把执行引擎的延迟工厂一并注入
  ///   （暂停 / 恢复 / 手动执行的语义在引擎里，命令层只转接）。
  final ScheduledTaskCommands? scheduledTaskCommands;
}

/// 持久仓储只构造命中日期的记录，同时从同一份数据判断账本是否为空。
typedef LedgerSlice = ({bool hasAny, List<LedgerRecord> entries});

/// 支持直接筛选日期的仓储。
abstract interface class LedgerSliceReader {
  /// 读取匹配记录，同时判断全库是否有账。
  Future<LedgerSlice> readSlice({String? monthKey, Set<String>? dates});
}

/// 汇总与桌面组件共用的筛选入口。
extension LedgerQueries on LedgerRepository {
  /// 仅对不支持切片的仓储使用一次全量查询。
  Future<LedgerSlice> selectDates({
    String? monthKey,
    Set<String>? dates,
  }) async {
    final source = this;
    if (source is LedgerSliceReader) {
      return (source as LedgerSliceReader).readSlice(
        monthKey: monthKey,
        dates: dates,
      );
    }
    final all = await list();
    return (
      hasAny: all.isNotEmpty,
      entries: all
          .where(
            (e) =>
                (monthKey == null || e.dateKey.startsWith(monthKey)) &&
                (dates == null || dates.contains(e.dateKey)),
          )
          .toList(),
    );
  }
}

/// 按指定的本地日历日期判断待办范围。
bool todoInScope(TodoRecord record, String? scope, String today) {
  final open = record.completedAt == null;
  final due = record.dueDate;
  return switch (scope) {
    'today' => open && due == today,
    'overdue' => open && due != null && due.compareTo(today) < 0,
    'open' => open,
    'done' => !open,
    _ => true,
  };
}
