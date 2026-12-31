// ============================================================================
// data_center/data_center_controller.dart —— 只读数据中心的**读取通道**
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/aux-ui.md §3（只读数据中心）
//       + docs/android/architecture/development-plan.md §4 批 3
//       + docs/design/design-spec.md §4
//
// 【读侧口径】
//   · 数据一律走**批 2 的真实仓**（`lib/agent/persisted_data.dart` 的
//     `Persisted*Repository`）→ 与对话里的工具**同一份数据**；
//   · **只读**：本页**不提供任何编辑 / 删除 / 新增**（AUX-AC-09）；
//   · **读不出来就说读不出来**（AUX-AC-10）：主信封损坏 / 版本不认识 /
//     IO 错误 → 该域显示「读取失败」，**不伪装空库**；其他域照常。
//
// 【读侧刷新（D-B7-02 · 进程内清空后计数陈旧）】
//   · 根因：读侧是 **keepAlive 的 FutureProvider**（riverpod 3 默认非
//     autoDispose）→ 导航往返不重建 → 缓存一直留到冷启动；
//   · 修法：**存储层一处发变更信号**（`storage/change_signal.dart`）→
//     **读侧按域订阅**（`DataCenterRevisionNotifier`）→ 数据一变，
//     **对应域**的读侧重算（清一个模块只重算那一个模块）；
//   · **失败 / 取消不发信号** → 读侧保持原值（不误刷成空态或失败态）。
//
// 【单位口径】
//   体重列表与详情按**当前显示单位换算**（`weightSettings.unit`），
//   **历史克数不重算**（B1.2/B1.7 / AUX-AC-04）。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:material_ui/material_ui.dart';

import '../agent/commands/habit_commands.dart';
import '../agent/commands/ledger_budget_commands.dart';
import '../agent/commands/notes_commands.dart';
import '../agent/commands/schedule_commands.dart';
import '../agent/commands/todo_commands.dart';
import '../agent/data_repositories.dart';
import '../agent/domain_models.dart';
import '../agent/expiry_rules.dart';
import '../agent/habit_progress.dart';
import '../agent/ledger_budget_billing.dart' show subscriptionEntryId;
import '../agent/schedule_rules.dart'
    show scheduleDisplayTime, scheduleRepeatLabel;
import '../agent/persisted_data.dart';
import '../agent/tools/ledger_tools.dart';
import '../chat/chat_controller.dart';
import '../core_logic/core/core.dart';
import '../core_logic/habit/habit.dart' as habit_fn;
import '../core_logic/todo/todo.dart';
import '../core_logic/ledger/budget.dart'
    show
        budgetPeriodTypeMonth,
        budgetRangeContainsDate,
        budgetRangeContainsMonth,
        budgetRangeOf,
        budgetRangeOfKey,
        budgetSumSpentInRange;
import '../core_logic/sleep/sleep.dart' show sleepFormatDuration;
import '../core_logic/weight/weight.dart';
import '../settings/settings_models.dart';
import '../settings/settings_store.dart' show noteHistoryLimitProvider;
import '../storage/change_signal.dart';
import '../storage/envelope.dart';
import '../storage/storage_service.dart';
import 'data_center_models.dart';

/// 存储层追踪探针（**转出给列表页用**；门控开关见 `storage_service.dart`）。
export '../storage/storage_service.dart'
    show kStorageTraceEnabled, storageTrace;

/// 账目仓储 Provider（**真实仓**）。
final ledgerRepositoryProvider = Provider<LedgerRepository>((ref) {
  return PersistedLedgerRepository(session: ref.read(storageSessionProvider));
});

/// 物品仓储 Provider（**真实仓**）。
final expiryRepositoryProvider = Provider<ExpiryRepository>((ref) {
  return PersistedExpiryRepository(session: ref.read(storageSessionProvider));
});

/// 待办仓储 Provider（**真实仓**）。
final todoRepositoryProvider = Provider<TodoRepository>((ref) {
  return PersistedTodoRepository(session: ref.read(storageSessionProvider));
});

/// 体重仓储 Provider（**真实仓**）。
final weightRepositoryProvider = Provider<WeightRepository>((ref) {
  return PersistedWeightRepository(session: ref.read(storageSessionProvider));
});

/// 睡眠仓储 Provider（**真实仓**；P1-4）。
final sleepRepositoryProvider = Provider<SleepRepository>((ref) {
  return PersistedSleepRepository(session: ref.read(storageSessionProvider));
});

/// 读盘状态守卫（**损坏 / 版本不认识 / IO 错误 → 如实报错，不伪装空库**）。
///
/// ⚠️ AUX-AC-10：主信封坏了时仓储会读到**空库**（`getDB()` 回落默认值）→
///   这里**先判读盘状态**，把「读不出来」与「真的没有」分开。
Future<void> ensureReadable(StorageSession session) async {
  await session.ensureLoaded();
  final state = session.service.readState;
  if (state == 'corrupted' || state == 'badVersion' || state == 'ioError') {
    throw ToolReadException('数据读不出来（$state）。');
  }
  // ⚠️ **过渡态不穿透**（裁定 §1.2 可选双保险）：会话内出现 `initializing`
  //   只可能是**守卫式重载在途** → 如实报「读取中」，**不许拿旧库伪装成功**。
  if (state == 'initializing') {
    throw const ToolReadException('数据读取中，请稍候重试。');
  }
}

/// 守卫式重读盘 + 失效重算（**共享助手**；D-B3-01，架构裁定 §1.2）。
///
/// ⚠️ **时序纪律（硬性）**：必须**先 `await reloadFromDisk()` 完成、后 `invalidate`**。
///   反过来会在重载在途时触发 provider 重算 → `ensureLoaded` 读到旧缓存（仍失败）
///   → 之后不再重算 → 表现为「点重试没反应」（裁定 R1）。
///   → 用**共享助手**把这条时序固化，失败卡的 `onRetry` 统一走它。
Future<void> reloadStorageAndRefresh(
  WidgetRef ref,
  List<ProviderOrFamily> targets,
) async {
  await reloadStorageAndRefreshWith(
    session: ref.read(storageSessionProvider),
    targets: targets,
    invalidate: ref.invalidate,
  );
}

/// 同款助手（**控制器侧**；`Ref` 与 `WidgetRef` 不是同一个类型 → 各给一个入口）。
Future<void> reloadStorageAndRefreshWithRef(
  Ref ref,
  List<ProviderOrFamily> targets,
) async {
  await reloadStorageAndRefreshWith(
    session: ref.read(storageSessionProvider),
    targets: targets,
    invalidate: ref.invalidate,
  );
}

/// 助手核心（**时序固化在这里**；两个入口都走它 → 不会写反）。
Future<void> reloadStorageAndRefreshWith({
  required StorageSession session,
  required List<ProviderOrFamily> targets,
  required void Function(ProviderOrFamily provider) invalidate,
}) async {
  // ① 先等重载终态（**好档时是纯 no-op** → 不读盘、不换库）。
  await session.reloadFromDisk();
  // ② 再失效重算（provider 重算 → 重读 → 拿到新库）。
  for (final provider in targets) {
    invalidate(provider);
  }
}

/// 读盘状态守卫（**模块级结构损坏 → 该域失败，其他域正常**）。
void ensureModuleReadable(StorageSession session, String moduleKey) {
  final errors = session.service.moduleErrors;
  if (errors.containsKey(moduleKey)) {
    throw ToolReadException('这块数据读不出来（${errors[moduleKey]}）。');
  }
}

/// **数据中心读侧的域版本**（**每域一个**；D-B7-02）。
///
/// ⚠️ **为什么分域**：清一个模块只让**那一个域**的读侧重算 → 其余域的
///   缓存保持有效（不做无谓重算，也不把别的域刷成失败态）。
/// ⚠️ **订阅源在 storage 层**：业务数据的一切写入都从那里过 → **一处发
///   信号**（漏通知一处 = 又一次陈旧计数）。
class DataCenterRevisionNotifier extends Notifier<int> {
  /// 构造（**绑定一个域**）。
  DataCenterRevisionNotifier(this.scope);

  /// 本 notifier 负责的域。
  final StorageChangeScope scope;

  @override
  int build() {
    final session = ref.read(storageSessionProvider);
    final signal = session.service.changeSignal;
    void listener(StorageChangeScope changed) {
      // ⚠️ **不涉及本域 → 不动**（分域刷新；其余域的缓存保持有效）。
      if (!changed.involves(scope)) return;
      if (!ref.mounted) return;
      // ⚠️ **信号是同步发的**：此刻内存库已是新值 → 读侧重算即拿到新值。
      state = state + 1;
    }

    signal.addListener(listener);
    ref.onDispose(() => signal.removeListener(listener));
    return 0;
  }
}

/// 聊天命令和任务中心共享定时任务变更。
final NotifierProvider<DataCenterRevisionNotifier, int>
scheduledTaskRevisionProvider =
    NotifierProvider<DataCenterRevisionNotifier, int>(
      () => DataCenterRevisionNotifier(StorageChangeScope.scheduledTasks),
    );

/// 物品域的读侧版本（D-B7-02）。
final NotifierProvider<DataCenterRevisionNotifier, int> expiryRevisionProvider =
    NotifierProvider<DataCenterRevisionNotifier, int>(
      () => DataCenterRevisionNotifier(StorageChangeScope.expiry),
    );

/// 账目域的读侧版本（D-B7-02）。
final NotifierProvider<DataCenterRevisionNotifier, int> ledgerRevisionProvider =
    NotifierProvider<DataCenterRevisionNotifier, int>(
      () => DataCenterRevisionNotifier(StorageChangeScope.ledger),
    );

/// 待办域的读侧版本（D-B7-02）。
final NotifierProvider<DataCenterRevisionNotifier, int> todoRevisionProvider =
    NotifierProvider<DataCenterRevisionNotifier, int>(
      () => DataCenterRevisionNotifier(StorageChangeScope.todo),
    );

/// 体重域的读侧版本（D-B7-02）。
final NotifierProvider<DataCenterRevisionNotifier, int> weightRevisionProvider =
    NotifierProvider<DataCenterRevisionNotifier, int>(
      () => DataCenterRevisionNotifier(StorageChangeScope.weight),
    );

/// 笔记域的读侧版本（批 9 · S3；独立键，写成功由 storage 层发信号）。
final NotifierProvider<DataCenterRevisionNotifier, int> notesRevisionProvider =
    NotifierProvider<DataCenterRevisionNotifier, int>(
      () => DataCenterRevisionNotifier(StorageChangeScope.notes),
    );

/// 习惯域的读侧版本（批 9 · S3；独立键含打卡，写成功由 storage 层发信号）。
final NotifierProvider<DataCenterRevisionNotifier, int> habitsRevisionProvider =
    NotifierProvider<DataCenterRevisionNotifier, int>(
      () => DataCenterRevisionNotifier(StorageChangeScope.habits),
    );

/// 日程域的读侧版本（P1-1；独立键，写成功由 storage 层发信号）。
final NotifierProvider<DataCenterRevisionNotifier, int>
scheduleRevisionProvider = NotifierProvider<DataCenterRevisionNotifier, int>(
  () => DataCenterRevisionNotifier(StorageChangeScope.schedule),
);

/// 睡眠域的读侧版本（P1-4；独立键，写成功由 storage 层发信号）。
final NotifierProvider<DataCenterRevisionNotifier, int> sleepRevisionProvider =
    NotifierProvider<DataCenterRevisionNotifier, int>(
      () => DataCenterRevisionNotifier(StorageChangeScope.sleep),
    );

/// 记账闭环域的读侧版本（P1-3；独立键，写成功由 storage 层发信号）。
final NotifierProvider<DataCenterRevisionNotifier, int>
ledgerBudgetRevisionProvider =
    NotifierProvider<DataCenterRevisionNotifier, int>(
      () => DataCenterRevisionNotifier(StorageChangeScope.ledgerBudget),
    );

// ── 批 9 · S3 权威写入口（§2.4：数据中心与对话工具只调命令层） ──────────────

/// 笔记域命令层 Provider（与对话工具同一条命令层、同一套校验）。
///
/// ⚠️ F2：修改记录保留条数随 `noteHistoryLimitProvider` 重建——设置页一改，
///   写侧裁剪口径同帧换值（与 `noteMaxTagsProvider` 同款轻信号源）。
final Provider<NotesCommands> notesCommandsProvider = Provider<NotesCommands>((
  Ref ref,
) {
  return NotesCommands(
    ref.read(storageSessionProvider).service.notesStore,
    historyLimit: ref.watch(noteHistoryLimitProvider),
  );
});

/// 习惯域命令层 Provider。
final Provider<HabitsCommands> habitsCommandsProvider =
    Provider<HabitsCommands>((Ref ref) {
      return HabitsCommands(
        ref.read(storageSessionProvider).service.habitsStore,
      );
    });

/// 日程域命令层 Provider（P1-1；转待办走同一条 [TodoCommands]）。
final Provider<ScheduleCommands> scheduleCommandsProvider =
    Provider<ScheduleCommands>((Ref ref) {
      return ScheduleCommands(
        ref.read(storageSessionProvider).service.scheduleStore,
        todoCommands: ref.read(todoCommandsProvider),
      );
    });

/// 记账闭环域命令层 Provider（P1-3；与对话工具同一条命令层、同一套校验）。
final Provider<LedgerBudgetCommands> ledgerBudgetCommandsProvider =
    Provider<LedgerBudgetCommands>((Ref ref) {
      return LedgerBudgetCommands(
        ref.read(storageSessionProvider).service.ledgerBudgetStore,
      );
    });

/// todo 域命令层 Provider（新增 / 编辑 / 完成 / 撤销 / 删除统一走这里；
/// S2 移交裁量：complete / undo 也走 [TodoCommands]，与聊天路径同因失败）。
final Provider<TodoCommands> todoCommandsProvider = Provider<TodoCommands>((
  Ref ref,
) {
  return TodoCommands(ref.read(storageSessionProvider).service.todoStore);
});

/// 物品筛选条件。
class ExpiryFilter {
  /// 构造筛选条件。
  const ExpiryFilter({this.status, this.categoryId = '', this.keyword = ''});

  /// 状态筛选（已过期 / 即将到期 / 时间充足；null = 全部）。
  final String? status;

  /// 分类筛选（空 = 全部）。
  final String categoryId;

  /// 关键词（空 = 不筛）。
  final String keyword;

  @override
  bool operator ==(Object other) =>
      other is ExpiryFilter &&
      other.status == status &&
      other.categoryId == categoryId &&
      other.keyword == keyword;

  @override
  int get hashCode => Object.hash(status, categoryId, keyword);
}

/// 账目筛选条件。
class LedgerFilter {
  /// 构造筛选条件。
  const LedgerFilter({
    this.monthKey = '',
    this.dateKey = '',
    this.direction,
    this.categoryId = '',
  });

  /// 月份（`YYYY-MM`；空 = 全部）。
  final String monthKey;

  /// Exact local day from a desktop summary; empty means no day restriction.
  final String dateKey;

  /// 收支方向（null = 全部）。
  final LedgerDirection? direction;

  /// 分类筛选（空 = 全部）。
  final String categoryId;

  @override
  bool operator ==(Object other) =>
      other is LedgerFilter &&
      other.monthKey == monthKey &&
      other.dateKey == dateKey &&
      other.direction == direction &&
      other.categoryId == categoryId;

  @override
  int get hashCode => Object.hash(monthKey, dateKey, direction, categoryId);
}

/// 待办筛选条件（三段：今天 / 以后 / 已完成）。
class TodoFilter {
  /// 构造筛选条件。
  const TodoFilter({this.segment = 'today'});

  /// 分段：`today` / `later` / `done`。
  final String segment;

  @override
  bool operator ==(Object other) =>
      other is TodoFilter && other.segment == segment;

  @override
  int get hashCode => segment.hashCode;
}

/// 体重筛选条件（**无筛选**；日期倒序分组）。
class WeightFilter {
  /// 构造筛选条件。
  const WeightFilter();

  @override
  bool operator ==(Object other) => other is WeightFilter;

  @override
  int get hashCode => 0;
}

/// 物品列表结果（**记录 + 状态判定用的阈值**）。
class ExpiryListData {
  /// 构造物品列表结果。
  const ExpiryListData({required this.records, required this.threshold});

  /// 物品记录（**全量**；筛选在视图层做 → 筛选切换零等待）。
  final List<ExpiryRecord> records;

  /// 临期阈值（**取信封里的设置**，与设置页同一份）。
  final int threshold;
}

/// 物品列表（**含已处理件**；AUX-AC-09 要求详情能看到 ack / handled 标记）。
///
/// ⚠️ **一次读全量、视图层筛选**：本机数据量小，这样筛选/搜索零延迟，
///   也避免 Riverpod 3 未公开导出 family 类型（`FutureProviderFamily` 不在
///   公开 API 里 → 无法写显式类型标注）。
final FutureProvider<DataCenterRead<ExpiryListData>> expiryListProvider =
    FutureProvider<DataCenterRead<ExpiryListData>>((Ref ref) async {
      // ⚠️ **D-B7-02**：域版本变了 → 本列表重算（物品域变了才重算）。
      ref.watch(expiryRevisionProvider);
      final session = ref.read(storageSessionProvider);
      try {
        await ensureReadable(session);
        final repo = ref.watch(expiryRepositoryProvider);
        final records = await repo.list(includeHandled: true, limit: null);
        final raw = getDB()?['threshold'];
        final threshold = raw is num
            ? raw.toInt()
            : kDefaultExpiryThresholdDays;
        return DataCenterRead<ExpiryListData>.data(
          ExpiryListData(records: records, threshold: threshold),
        );
      } on Object {
        return const DataCenterRead<ExpiryListData>.failed('物品读取失败');
      }
    });

/// 物品分类列表（筛选区用）。
final FutureProvider<DataCenterRead<List<ExpiryCategory>>>
expiryCategoriesProvider = FutureProvider<DataCenterRead<List<ExpiryCategory>>>(
  (Ref ref) async {
    // ⚠️ **D-B7-02**：域版本变了 → 分类列表重算（与物品列表同域）。
    ref.watch(expiryRevisionProvider);
    final session = ref.read(storageSessionProvider);
    try {
      await ensureReadable(session);
      return DataCenterRead<List<ExpiryCategory>>.data(
        await ref.watch(expiryRepositoryProvider).categories(),
      );
    } on Object {
      return const DataCenterRead<List<ExpiryCategory>>.failed('分类读取失败');
    }
  },
);

/// 账目列表结果（**记录 + 可选月份**）。
class LedgerListData {
  /// 构造账目列表结果。
  const LedgerListData({required this.records, required this.months});

  /// 账目记录（**全量**）。
  final List<LedgerRecord> records;

  /// 有数据的月份（`YYYY-MM`，倒序）。
  final List<String> months;
}

/// 账目列表（**一次读全量，筛选在视图层做**）。
final FutureProvider<DataCenterRead<LedgerListData>> ledgerListProvider =
    FutureProvider<DataCenterRead<LedgerListData>>((Ref ref) async {
      // ⚠️ **D-B7-02**：域版本变了 → 本列表重算（账目域变了才重算）。
      ref.watch(ledgerRevisionProvider);
      final session = ref.read(storageSessionProvider);
      try {
        await ensureReadable(session);
        ensureModuleReadable(session, 'ledgerEntries');
        final all = await ref.watch(ledgerRepositoryProvider).list();
        final months = <String>{};
        for (final record in all) {
          if (record.dateKey.length >= 7) {
            months.add(record.dateKey.substring(0, 7));
          }
        }
        final sortedMonths = months.toList()
          ..sort((String a, String b) => b.compareTo(a));
        return DataCenterRead<LedgerListData>.data(
          LedgerListData(records: all, months: sortedMonths),
        );
      } on Object {
        return const DataCenterRead<LedgerListData>.failed('记账读取失败');
      }
    });

/// 记账闭环读侧结果（当期预算 + 对应区间已支出 + 订阅 + 当月待确认账单）。
class LedgerBudgetView {
  /// 构造记账闭环读侧结果。
  const LedgerBudgetView({
    required this.monthKey,
    required this.todayKey,
    required this.budgetCents,
    required this.spentCents,
    required this.subscriptions,
    required this.pendingBills,
    this.missingEntryBills = const <PendingBill>[],
    this.deferredBills = const <PendingBill>[],
    this.postedEntries = const <String, String>{},
    this.budgetPeriodType = budgetPeriodTypeMonth,
    this.budgetPeriodStart = '',
    this.budgetPeriodEnd = '',
    this.monthPeriods = const [],
  });

  /// 当前月份（`YYYY-MM`）。
  final String monthKey;

  /// 设备本地今天（`YYYY-MM-DD`）。
  final String todayKey;

  /// 当期预算（分；未设置 → null）。
  final int? budgetCents;

  /// 当期已支出（分；只计支出方向；有预算时按**周期区间**聚合，否则按当月）。
  final int spentCents;

  /// 当期预算的周期类型（`month` 自然月 / `custom` 自定义起止）。
  final String budgetPeriodType;

  /// 当期预算周期的开始日期（`YYYY-MM-DD`；自然月或未设预算时为空串）。
  final String budgetPeriodStart;

  /// 当期预算周期的结束日期（`YYYY-MM-DD`；自然月或未设预算时为空串）。
  final String budgetPeriodEnd;

  /// 与本月相交的自定义预算及各自区间支出，按开始日期排序。
  final List<({MonthlyBudget budget, int spentCents})> monthPeriods;

  /// 订阅登记（全部，含已暂停）。
  final List<Subscription> subscriptions;

  /// 当月待确认账单。
  final List<PendingBill> pendingBills;

  /// 已确认但找不到关联支出的账单，包括以前月份的缺失关联。
  final List<PendingBill> missingEntryBills;

  /// 当月已延后账单（用户点过稍后处理，可手动恢复）。
  final List<PendingBill> deferredBills;

  /// 有支出但确认尚未完成的账单 ID → 对应账目 ID。
  final Map<String, String> postedEntries;
}

/// 记账闭环（当期预算 + 已支出 + 订阅 + 待确认账单）。
///
/// ⚠️ 读时按需生成当月待确认账单（幂等；生成本身不产生任何账目，与对话
///   工具的查询口径一致）。预算按周期区间找当期适用条目、按区间聚合已支出
///   （自然月 = 整月，自定义周期 = 起止；与工具查询同一口径）。主信封读不
///   出来 → 整体失败（已支出算不出来，不伪装数字）。
final FutureProvider<DataCenterRead<LedgerBudgetView>> ledgerBudgetProvider =
    FutureProvider.autoDispose<DataCenterRead<LedgerBudgetView>>((
      Ref ref,
    ) async {
      // ⚠️ **D-B7-02**：记账闭环域或账目域变了 → 本卡重算。
      ref.watch(ledgerBudgetRevisionProvider);
      ref.watch(ledgerRevisionProvider);
      final session = ref.read(storageSessionProvider);
      try {
        await ensureReadable(session);
        final commands = ref.watch(ledgerBudgetCommandsProvider);
        final now = coreNow();
        final monthKey = '${now.year}-${now.month.toString().padLeft(2, '0')}';
        final todayKey = '$monthKey-${now.day.toString().padLeft(2, '0')}';
        final scanned = await commands.ensureBillsForMonth(
          monthKey: monthKey,
          todayIso: todayKey,
        );
        if (!scanned.ok) {
          return const DataCenterRead<LedgerBudgetView>.failed('预算与订阅读取失败');
        }
        final state = await commands.store.loadState();
        if (LedgerBudgetStore.isReadError(state.state)) {
          return const DataCenterRead<LedgerBudgetView>.failed('预算与订阅读取失败');
        }
        final entries = await ref.watch(ledgerRepositoryProvider).list();
        final entryIds = entries.map((entry) => entry.id).toSet();
        int spentIn(({String start, String end}) range) =>
            budgetSumSpentInRange(
              entries: entries.map(
                (LedgerRecord record) => (
                  dateKey: record.dateKey,
                  isExpense: record.direction == LedgerDirection.out,
                  amountCents: record.amountCents,
                ),
              ),
              periodStart: range.start,
              periodEnd: range.end,
            );

        // 主行只取包含今天的预算。其他区间保留在本月明细中。
        MonthlyBudget? budget;
        int? spent;
        final periods = <({MonthlyBudget budget, int spentCents})>[];
        for (final candidate in state.budgets) {
          final range = budgetRangeOf(
            periodType: candidate.periodType,
            monthKey: candidate.monthKey,
            periodStart: candidate.periodStart,
            periodEnd: candidate.periodEnd,
          );
          if (range == null ||
              !budgetRangeContainsMonth(
                periodStart: range.start,
                periodEnd: range.end,
                monthKey: monthKey,
              )) {
            continue;
          }
          final amount = spentIn(range);
          if (candidate.periodType != budgetPeriodTypeMonth) {
            periods.add((budget: candidate, spentCents: amount));
          }
          if (budgetRangeContainsDate(
            periodStart: range.start,
            periodEnd: range.end,
            dateKey: todayKey,
          )) {
            budget = candidate;
            spent = amount;
          }
        }
        periods.sort(
          (a, b) => a.budget.periodStart.compareTo(b.budget.periodStart),
        );
        final spentCents = spent ?? spentIn(budgetRangeOfKey(monthKey)!);
        final pendingBills = state.bills
            .where(
              (PendingBill b) =>
                  b.dueDateKey.compareTo(todayKey) <= 0 && b.isPending,
            )
            .toList();
        final deferredBills = state.bills
            .where(
              (PendingBill b) =>
                  b.dueDateKey.compareTo(todayKey) <= 0 && b.isDeferred,
            )
            .toList();
        return DataCenterRead<LedgerBudgetView>.data(
          LedgerBudgetView(
            monthKey: monthKey,
            todayKey: todayKey,
            budgetCents: budget?.amountCents,
            monthPeriods: periods,
            spentCents: spentCents,
            budgetPeriodType: budget?.periodType ?? budgetPeriodTypeMonth,
            budgetPeriodStart: budget?.periodStart ?? '',
            budgetPeriodEnd: budget?.periodEnd ?? '',
            subscriptions: state.subscriptions,
            pendingBills: pendingBills,
            missingEntryBills: state.bills.where(
              (bill) => bill.isConfirmed && !entryIds.contains(bill.ledgerEntryId),
            ).toList(),
            deferredBills: deferredBills,
            postedEntries: {
              for (final bill in pendingBills.followedBy(deferredBills))
                if (entryIds.contains(subscriptionEntryId(bill.id)))
                  bill.id: subscriptionEntryId(bill.id),
            },
          ),
        );
      } on Object {
        return const DataCenterRead<LedgerBudgetView>.failed('预算与订阅读取失败');
      }
    });

/// 待办列表（**全量**；分段在视图层做）。
final FutureProvider<DataCenterRead<List<TodoRecord>>> todoListProvider =
    FutureProvider<DataCenterRead<List<TodoRecord>>>((Ref ref) async {
      // ⚠️ **D-B7-02**：域版本变了 → 本列表重算（待办域变了才重算）。
      ref.watch(todoRevisionProvider);
      final session = ref.read(storageSessionProvider);
      try {
        await ensureReadable(session);
        return DataCenterRead<List<TodoRecord>>.data(
          await ref.watch(todoRepositoryProvider).list(),
        );
      } on Object {
        return const DataCenterRead<List<TodoRecord>>.failed('待办读取失败');
      }
    });

/// 体重列表结果（**记录 + 当前显示单位**）。
class WeightListData {
  /// 构造体重列表结果。
  const WeightListData({
    required this.entries,
    required this.unit,
    this.targetGrams,
  });

  /// 记录（日期倒序）。
  final List<WeightEntry> entries;

  /// 当前显示单位（kg / jin / lb）。
  final String unit;

  /// 目标体重（克；未设置时为 null）。
  final int? targetGrams;
}

/// 体重列表。
final FutureProvider<DataCenterRead<WeightListData>>
weightListProvider = FutureProvider<DataCenterRead<WeightListData>>((
  Ref ref,
) async {
  // ⚠️ **D-B7-02**：域版本变了 → 本列表重算（体重域变了才重算）。
  ref.watch(weightRevisionProvider);
  final session = ref.read(storageSessionProvider);
  try {
    await ensureReadable(session);
    ensureModuleReadable(session, 'weights');
    final repo = ref.watch(weightRepositoryProvider);
    final entries = await repo.list();
    final profile = await repo.profile();
    // ⚠️ **探针 P2**（D-B3-04 归因；门控 `--dart-define=kStorageTrace=true`）：
    //   列表口到底读出几条、首末条是谁、单位是什么。
    storageTrace(
      'P2',
      'weightList entries=${entries.length} '
          'first=${entries.isEmpty ? '-' : '${entries.first.dateKey}/${entries.first.id}'} '
          'last=${entries.isEmpty ? '-' : '${entries.last.dateKey}/${entries.last.id}'} '
          'unit=${profile.unit}',
    );
    final targetKg = profile.targetWeightKg;
    return DataCenterRead<WeightListData>.data(
      WeightListData(
        entries: entries,
        unit: profile.unit,
        targetGrams: targetKg == null ? null : (targetKg * 1000).round(),
      ),
    );
  } on Object {
    return const DataCenterRead<WeightListData>.failed('体重记录读取失败');
  }
});

/// 当前体重显示单位（**只影响显示，不重算历史**；AUX-AC-04）。
final FutureProvider<DataCenterRead<String>> weightDisplayUnitProvider =
    FutureProvider<DataCenterRead<String>>((Ref ref) async {
      // ⚠️ **D-B7-02**：域版本变了 → 显示单位重读（单位存在信封里 → 同域）。
      ref.watch(weightRevisionProvider);
      final session = ref.read(storageSessionProvider);
      try {
        await ensureReadable(session);
        final profile = await ref.watch(weightRepositoryProvider).profile();
        return DataCenterRead<String>.data(profile.unit);
      } on Object {
        return const DataCenterRead<String>.failed('体重设置读取失败');
      }
    });

// ── 批 9 · S3：笔记 / 习惯读侧（独立键；**失败不伪装空库**） ────────────────

/// 笔记修改历史（F2：**全部笔记**的记录，按新到旧；只读、不参与检索与出网）。
///
/// 与 [notesListProvider] 同一读侧口径：读失败 → 失败态（不伪装空库）。
/// 消费方：笔记详情页「修改前的笔记内容」卡、操作记录页、设置页淘汰条数预告。
final FutureProvider<DataCenterRead<List<NoteHistoryEntry>>>
notesHistoryProvider = FutureProvider<DataCenterRead<List<NoteHistoryEntry>>>((
  Ref ref,
) async {
  ref.watch(notesRevisionProvider);
  final session = ref.read(storageSessionProvider);
  await session.ensureLoaded();
  try {
    final state = await ref.watch(notesCommandsProvider).store.loadState();
    if (NotesStore.isReadError(state.state)) {
      return const DataCenterRead<List<NoteHistoryEntry>>.failed('修改记录读取失败');
    }
    return DataCenterRead<List<NoteHistoryEntry>>.data(state.history);
  } on Object {
    return const DataCenterRead<List<NoteHistoryEntry>>.failed('修改记录读取失败');
  }
});

/// 笔记列表（更新时间倒序、id 稳定打平；§4.5 / 需求稿 §6.4 候选口径）。
///
/// ⚠️ **不调 [ensureReadable]**：笔记是独立键，主信封损坏不影响它
///   （独立键隔离是批 9 的设计目的）；读侧失败以 [NotesStore.loadState]
///   的五态为准（NOTE-AC-05：损坏 → 失败态，不伪装空库）。
final FutureProvider<DataCenterRead<List<Note>>> notesListProvider =
    FutureProvider<DataCenterRead<List<Note>>>((Ref ref) async {
      ref.watch(notesRevisionProvider);
      final session = ref.read(storageSessionProvider);
      await session.ensureLoaded();
      try {
        final state = await ref.watch(notesCommandsProvider).store.loadState();
        if (NotesStore.isReadError(state.state)) {
          return const DataCenterRead<List<Note>>.failed('笔记读取失败');
        }
        final notes = List<Note>.of(state.notes)
          ..sort((Note a, Note b) {
            final byTime = b.updatedAt.compareTo(a.updatedAt);
            if (byTime != 0) return byTime;
            return a.id.compareTo(b.id);
          });
        return DataCenterRead<List<Note>>.data(notes);
      } on Object {
        return const DataCenterRead<List<Note>>.failed('笔记读取失败');
      }
    });

/// 习惯读侧结果（习惯 + 打卡 + 今天键；连续 / 日历在视图层用纯函数现算）。
class HabitsListData {
  /// 构造习惯读侧结果。
  const HabitsListData({
    required this.habits,
    required this.checkins,
    required this.todayKey,
  });

  /// 习惯列表（创建顺序）。
  final List<Habit> habits;

  /// 全部打卡记录。
  final List<CheckIn> checkins;

  /// 设备本地今天（`YYYY-MM-DD`；打卡 / 连续的唯一「今天」）。
  final String todayKey;
}

/// 习惯列表（含打卡；HABIT-AC-06：损坏 → 失败态，不伪装空库）。
final FutureProvider<DataCenterRead<HabitsListData>> habitsListProvider =
    FutureProvider<DataCenterRead<HabitsListData>>((Ref ref) async {
      ref.watch(habitsRevisionProvider);
      final session = ref.read(storageSessionProvider);
      await session.ensureLoaded();
      try {
        final state = await ref.watch(habitsCommandsProvider).store.loadState();
        if (HabitsStore.isReadError(state.state)) {
          return const DataCenterRead<HabitsListData>.failed('习惯读取失败');
        }
        return DataCenterRead<HabitsListData>.data(
          HabitsListData(
            habits: state.habits,
            checkins: state.checkins,
            todayKey: habitTodayKey(),
          ),
        );
      } on Object {
        return const DataCenterRead<HabitsListData>.failed('习惯读取失败');
      }
    });

/// 路由重新打开时，可能复用前一天的打卡日历缓存。
void refreshHabitDateIfStale(WidgetRef ref) {
  final day = ref.read(habitsListProvider).value?.value?.todayKey;
  if (day != null && day != habitTodayKey()) {
    ref.invalidate(habitsListProvider);
  }
}

/// 日程列表（开始日期/时刻升序、id 稳定打平；P1-1）。
///
/// ⚠️ **不调 [ensureReadable]**：日程是独立键，主信封损坏不影响它
///   （独立键隔离是批 9 的设计目的）；读侧失败以 [ScheduleStore.loadState]
///   的五态为准（损坏 → 失败态，不伪装空库）。
final FutureProvider<DataCenterRead<List<ScheduleEvent>>> scheduleListProvider =
    FutureProvider<DataCenterRead<List<ScheduleEvent>>>((Ref ref) async {
      ref.watch(scheduleRevisionProvider);
      final session = ref.read(storageSessionProvider);
      await session.ensureLoaded();
      try {
        final state = await ref
            .watch(scheduleCommandsProvider)
            .store
            .loadState();
        if (ScheduleStore.isReadError(state.state)) {
          return const DataCenterRead<List<ScheduleEvent>>.failed('日程读取失败');
        }
        final events = List<ScheduleEvent>.of(state.events)
          ..sort((ScheduleEvent a, ScheduleEvent b) {
            final byDate = a.startDate.compareTo(b.startDate);
            if (byDate != 0) return byDate;
            final byTime = (a.startTime ?? '24:00').compareTo(
              b.startTime ?? '24:00',
            );
            return byTime != 0 ? byTime : a.id.compareTo(b.id);
          });
        return DataCenterRead<List<ScheduleEvent>>.data(events);
      } on Object {
        return const DataCenterRead<List<ScheduleEvent>>.failed('日程读取失败');
      }
    });

/// 日程列表行（开始时间 + 地点 / 重复；关联待办在副行明示）。
DataCenterRow scheduleRow(ScheduleEvent event) {
  final when =
      event.endDate != null &&
          event.endDate!.isNotEmpty &&
          event.endDate != event.startDate
      ? '${event.startDate}–${event.endDate} ${scheduleDisplayTime(event)}'
      : '${event.startDate} ${scheduleDisplayTime(event)}';
  final bits = <String>[when];
  if (event.location != null && event.location!.isNotEmpty) {
    bits.add(event.location!);
  }
  if (event.linkedTodoId != null && event.linkedTodoId!.isNotEmpty) {
    bits.add('已转待办');
  }
  return DataCenterRow(
    thumbnail: event.images.firstOrNull,
    id: event.id,
    title: event.title,
    subtitle: bits.join(' · '),
    value: scheduleRepeatLabel(event.repeat),
  );
}

/// 睡眠列表结果（**记录**；P1-4）。
class SleepListData {
  /// 构造睡眠列表结果。
  const SleepListData({required this.entries});

  /// 记录（日期倒序）。
  final List<SleepEntry> entries;
}

/// 睡眠列表（损坏 → 失败态，不伪装空库；口径同 habitsListProvider）。
final FutureProvider<DataCenterRead<SleepListData>> sleepListProvider =
    FutureProvider<DataCenterRead<SleepListData>>((Ref ref) async {
      ref.watch(sleepRevisionProvider);
      final session = ref.read(storageSessionProvider);
      await session.ensureLoaded();
      try {
        final state = await session.service.sleepStore.loadState();
        if (SleepStore.isReadError(state.state)) {
          return const DataCenterRead<SleepListData>.failed('睡眠读取失败');
        }
        final entries =
            <SleepEntry>[
              for (final record in state.records)
                SleepEntry(
                  id: record.id,
                  dateKey: record.date,
                  bedtime: record.bedtime,
                  wakeTime: record.wakeTime,
                  minutes: record.minutes,
                  note: record.note,
                  source: record.source == 'voice'
                      ? RecordSource.voice
                      : record.source == 'chat'
                      ? RecordSource.chat
                      : record.source == 'health_connect'
                      ? RecordSource.device
                      : RecordSource.manual,
                  edited: record.edited,
                  createdAt: record.createdAt,
                ),
            ]..sort((a, b) {
              final byDate = b.dateKey.compareTo(a.dateKey);
              if (byDate != 0) return byDate;
              final byCreated = b.createdAt.compareTo(a.createdAt);
              return byCreated != 0 ? byCreated : b.id.compareTo(a.id);
            });
        return DataCenterRead<SleepListData>.data(
          SleepListData(entries: entries),
        );
      } on Object {
        return const DataCenterRead<SleepListData>.failed('睡眠读取失败');
      }
    });

/// 睡眠列表行（时长 + 起止时刻 + 日期；中性呈现）。
DataCenterRow sleepRow(SleepEntry entry) {
  return DataCenterRow(
    id: entry.id,
    title: sleepFormatDuration(entry.minutes),
    subtitle:
        '${entry.bedtime}–${entry.wakeTime} · ${entry.dateKey}'
        '${entry.note.isEmpty ? '' : ' · ${entry.note}'}',
    value: entry.dateKey,
    groupLabel: null,
  );
}

/// 笔记的展示标题（**空显式标题 → 派生 = 正文首行**，不落库；U3 / NOTE-AC-06）。
String noteDisplayTitle(Note note) {
  final title = note.title;
  if (title != null && title.trim().isNotEmpty) return title;
  final body = note.body;
  final firstLine = body.isEmpty ? '' : body.split('\n').first;
  final trimmed = firstLine.trim();
  return trimmed.isEmpty ? '（无标题）' : trimmed;
}

/// 笔记列表行。
///
DataCenterRow noteRow(Note note) {
  return DataCenterRow(
    id: note.id,
    title: noteDisplayTitle(note),
    subtitle: '创建于 ${_millisLabel(note.createdAt)}',
    tag: note.tags.isEmpty ? null : note.tags.join(' · '),
  );
}

/// 为 `core_logic/habit` 纯函数构造打卡投影，供同一列表快照的各行复用。
List<Map<String, dynamic>> habitCheckinMaps(List<CheckIn> checkins) => [
  for (final c in checkins)
    <String, dynamic>{'habitId': c.habitId, 'dateKey': c.dateKey},
];

/// 习惯列表行（今天状态 + 当前连续；复用 `habit.dart` 纯函数，不另算第二套）。
///
/// P1-4：内置健康习惯今天已打卡且记了量时，副行追加量（喝水：毫升/杯；
/// 运动：次数/分钟）；只呈现事实，不评价。
/// 列表传入共享的 [progress]，旧调用方仍可指定 [rawCheckins]。
DataCenterRow habitRow(
  Habit habit,
  List<CheckIn> checkins,
  String todayKey, {
  List<Map<String, dynamic>>? rawCheckins,
  HabitProgress? progress,
}) {
  final index = progress ?? HabitProgress(checkins, todayKey);
  final today = index.todayFor(habit.id);
  final checkedToday = rawCheckins == null
      ? today != null
      : habit_fn.habitHasCheckedOn(habit.toMap(), rawCheckins, todayKey);
  final streak = rawCheckins == null
      ? index.streak(habit)
      : habit_fn.habitStreak(habit.toMap(), rawCheckins, todayKey);
  final amountLabel = checkedToday ? habitAmountLabel(habit, today) : '';
  return DataCenterRow(
    id: habit.id,
    title: habit.name,
    subtitle:
        '${checkedToday ? '今天已打卡' : '今天未打卡'}$amountLabel'
        ' · 当前连续 $streak 天',
    value: checkedToday ? '已打卡' : '未打卡',
    checkDone: checkedToday,
    streak: streak,
    groupLabel: null,
  );
}

/// 毫秒 → `YYYY-MM-DD HH:mm`（列表 / 详情共用）。
String _millisLabel(int millis) {
  final at = DateTime.fromMillisecondsSinceEpoch(millis);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${at.year.toString().padLeft(4, '0')}-'
      '${two(at.month)}-${two(at.day)} ${two(at.hour)}:${two(at.minute)}';
}

/// 待办的提醒配置 → 可读标签（**null ≠ off 分开**；U16 / design-spec §4.7）。
///
/// ⚠️ `null` = 未配置（迁移存量）→ planner 判 none **永不排程**（AD-029②
///   零追发）→ 如实写「不提醒」。旧 `default` / `inherit` 经
///   [todoNormalizeReminder] 归一成明确配置，这里兼容直接吃原始 Map 的调用方。
String reminderLabel(Map<String, dynamic>? reminder) {
  final normalized = todoNormalizeReminder(reminder);
  if (normalized == null) return '不提醒（未配置）';
  final mode = normalized['mode'];
  final offset = normalized['offset'];
  final customAt = normalized['customAt'];
  switch (mode) {
    case 'off':
      return '已关闭';
    case 'offset':
      switch (offset) {
        case '10m':
          return '提前 10 分钟';
        case '1h':
          return '提前 1 小时';
        case '1d':
          return '提前 1 天';
        case '7d':
          return '提前 7 天';
        default:
          return '提前提醒';
      }
    case 'atDeadline':
      return '截止时提醒';
    case 'custom':
      if (customAt is Map) {
        return '自定义 ${customAt['dateKey']} ${customAt['time']}';
      }
      return '自定义提醒';
    default:
      return '提醒配置未识别';
  }
}

/// 提醒方式 → 可读标签（通知 / 闹钟）。
String reminderChannelLabel(Map<String, dynamic>? reminder) {
  final normalized = todoNormalizeReminder(reminder);
  if (normalized == null || normalized['mode'] == 'off') return '关闭提醒';
  return normalized['channel'] == 'alarm' ? '闹钟' : '通知';
}

/// 某个模块的计数（**读取失败时 count 为 null**，界面显示「读取失败」，不造数）。
class ModuleCount {
  /// 构造计数。
  const ModuleCount({required this.count, this.failed = false});

  /// 条数（null = 读不出来）。
  final int? count;

  /// 是否读取失败。
  final bool failed;
}

/// 首页八模块计数（批 9 · AD-019 扩自四模块；P1-1 补日程，P1-4 再加睡眠）。
class DataCenterCounts {
  /// 构造计数集合。
  const DataCenterCounts({
    required this.expiry,
    required this.ledger,
    required this.todo,
    required this.weight,
    required this.notes,
    required this.habits,
    required this.schedule,
    required this.sleep,
  });

  /// 物品计数。
  final ModuleCount expiry;

  /// 账目计数。
  final ModuleCount ledger;

  /// 待办计数。
  final ModuleCount todo;

  /// 体重计数。
  final ModuleCount weight;

  /// 笔记计数（批 9 · S3）。
  final ModuleCount notes;

  /// 习惯计数（批 9 · S3）。
  final ModuleCount habits;

  /// 日程计数（P1-1 · S3）。
  final ModuleCount schedule;

  /// 睡眠计数（P1-4）。
  final ModuleCount sleep;

  /// 取某个模块的计数。
  ModuleCount of(DataCenterModule module) => switch (module) {
    DataCenterModule.expiry => expiry,
    DataCenterModule.ledger => ledger,
    DataCenterModule.todo => todo,
    DataCenterModule.weight => weight,
    DataCenterModule.notes => notes,
    DataCenterModule.habits => habits,
    DataCenterModule.schedule => schedule,
    DataCenterModule.sleep => sleep,
  };
}

/// **单域计数**（**失败 → null**，不造数；AUX-AC-10 一个域坏了不牵连别的域）。
///
/// ⚠️ **D-B7-02 · 分域**：每个域一个计数 Provider → **清一个模块只重算
///   那一个域**（其余域的计数继续用缓存 → 不做无谓重读）。
final FutureProvider<ModuleCount> expiryCountProvider =
    FutureProvider<ModuleCount>((Ref ref) async {
      // ⚠️ **域版本变了 → 本域计数重算**（其余域不动）。
      ref.watch(expiryRevisionProvider);
      return _count(() async {
        final list = await ref
            .watch(expiryRepositoryProvider)
            .list(includeHandled: true, limit: null);
        return list.length;
      });
    });

/// 账目域计数（**分域**；D-B7-02）。
final FutureProvider<ModuleCount> ledgerCountProvider =
    FutureProvider<ModuleCount>((Ref ref) async {
      ref.watch(ledgerRevisionProvider);
      return _count(() async {
        final list = await ref.watch(ledgerRepositoryProvider).list();
        return list.length;
      });
    });

/// 待办域计数（**分域**；D-B7-02）。
final FutureProvider<ModuleCount> todoCountProvider =
    FutureProvider<ModuleCount>((Ref ref) async {
      ref.watch(todoRevisionProvider);
      return _count(() async {
        final list = await ref.watch(todoRepositoryProvider).list();
        return list.length;
      });
    });

/// 体重域计数（**分域**；D-B7-02）。
final FutureProvider<ModuleCount> weightCountProvider =
    FutureProvider<ModuleCount>((Ref ref) async {
      ref.watch(weightRevisionProvider);
      return _count(() async {
        final list = await ref.watch(weightRepositoryProvider).list();
        return list.length;
      });
    });

/// 笔记域计数（批 9 · S3；独立键读侧失败 → 该域「读取失败」，不牵连他域）。
final FutureProvider<ModuleCount> notesCountProvider =
    FutureProvider<ModuleCount>((Ref ref) async {
      ref.watch(notesRevisionProvider);
      return _count(() async {
        final session = ref.read(storageSessionProvider);
        await session.ensureLoaded();
        final state = await ref.watch(notesCommandsProvider).store.loadState();
        if (NotesStore.isReadError(state.state)) {
          throw const ToolReadException('笔记数据读不出来');
        }
        return state.notes.length;
      });
    });

/// 习惯域计数（批 9 · S3；同上）。
final FutureProvider<ModuleCount> habitsCountProvider =
    FutureProvider<ModuleCount>((Ref ref) async {
      ref.watch(habitsRevisionProvider);
      return _count(() async {
        final session = ref.read(storageSessionProvider);
        await session.ensureLoaded();
        final state = await ref.watch(habitsCommandsProvider).store.loadState();
        if (HabitsStore.isReadError(state.state)) {
          throw const ToolReadException('习惯数据读不出来');
        }
        return state.habits.length;
      });
    });

/// 日程域计数（P1-1 · S3；同上）。
final FutureProvider<ModuleCount> scheduleCountProvider =
    FutureProvider<ModuleCount>((Ref ref) async {
      ref.watch(scheduleRevisionProvider);
      return _count(() async {
        final session = ref.read(storageSessionProvider);
        await session.ensureLoaded();
        final state = await ref
            .watch(scheduleCommandsProvider)
            .store
            .loadState();
        if (ScheduleStore.isReadError(state.state)) {
          throw const ToolReadException('日程数据读不出来');
        }
        return state.events.length;
      });
    });

/// 睡眠域计数（P1-4；同上）。
final FutureProvider<ModuleCount> sleepCountProvider =
    FutureProvider<ModuleCount>((Ref ref) async {
      ref.watch(sleepRevisionProvider);
      return _count(() async {
        final session = ref.read(storageSessionProvider);
        await session.ensureLoaded();
        final state = await session.service.sleepStore.loadState();
        if (SleepStore.isReadError(state.state)) {
          throw const ToolReadException('睡眠数据读不出来');
        }
        return state.records.length;
      });
    });

/// 首页计数 Provider（**逐模块独立读**：一个域坏了不影响其他域）。
///
/// ⚠️ **D-B7-02**：本 Provider **只做汇总** → 四个域各自算（各自缓存）→
///   清一个模块时**只重算那一个域**（其余域的计数继续用缓存）。
final FutureProvider<DataCenterRead<DataCenterCounts>>
dataCenterCountsProvider = FutureProvider<DataCenterRead<DataCenterCounts>>((
  Ref ref,
) async {
  final session = ref.read(storageSessionProvider);
  try {
    await ensureReadable(session);
  } on Object {
    return const DataCenterRead<DataCenterCounts>.failed('数据中心读取失败');
  }
  final expiry = await ref.watch(expiryCountProvider.future);
  final ledger = await ref.watch(ledgerCountProvider.future);
  final todo = await ref.watch(todoCountProvider.future);
  final weight = await ref.watch(weightCountProvider.future);
  final notes = await ref.watch(notesCountProvider.future);
  final habits = await ref.watch(habitsCountProvider.future);
  final schedule = await ref.watch(scheduleCountProvider.future);
  final sleep = await ref.watch(sleepCountProvider.future);
  // ⚠️ **探针 P3**（D-B3-04 归因；门控 `--dart-define=kStorageTrace=true`）：
  //   计数口读出多少条 + **当时内存库对象是谁**（与 P1 的换库日志对照）。
  storageTrace(
    'P3',
    'counts expiry=${expiry.count} ledger=${ledger.count} todo=${todo.count} '
        'weight=${weight.count} notes=${notes.count} habits=${habits.count} '
        'schedule=${schedule.count} '
        'sleep=${sleep.count} '
        'dbId=${identityHashCode(getDB())}',
  );
  return DataCenterRead<DataCenterCounts>.data(
    DataCenterCounts(
      expiry: expiry,
      ledger: ledger,
      todo: todo,
      weight: weight,
      notes: notes,
      habits: habits,
      schedule: schedule,
      sleep: sleep,
    ),
  );
});

/// 单模块计数（**失败 → null**，不造数）。
Future<ModuleCount> _count(Future<int> Function() read) async {
  try {
    return ModuleCount(count: await read());
  } on Object {
    return const ModuleCount(count: null, failed: true);
  }
}

/// 设备本地今天（`YYYY-MM-DD`）。
String todayIso() {
  final now = coreToday();
  return '${now.year.toString().padLeft(4, '0')}-'
      '${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')}';
}

/// 物品筛选（**视图层做**；口径与仓储的筛选一致）。
List<ExpiryRecord> filterExpiry(
  List<ExpiryRecord> records,
  ExpiryFilter filter,
  DateTime today,
  int threshold,
) {
  return records.where((ExpiryRecord record) {
    if (filter.status == '未定期') {
      if (effectiveExpiryDate(record) != null) return false;
    } else if (filter.status != null &&
        expiryStatusLabel(statusOf(record, today, threshold)) !=
            filter.status) {
      return false;
    }
    if (filter.categoryId.isNotEmpty &&
        record.categoryId != filter.categoryId) {
      return false;
    }
    if (filter.keyword.isNotEmpty && !record.name.contains(filter.keyword)) {
      return false;
    }
    return true;
  }).toList();
}

/// 账目筛选（**视图层做**）。
List<LedgerRecord> filterLedger(
  List<LedgerRecord> records,
  LedgerFilter filter,
) {
  return records.where((LedgerRecord record) {
    if (filter.dateKey.isNotEmpty && record.dateKey != filter.dateKey) {
      return false;
    }
    if (filter.monthKey.isNotEmpty &&
        !record.dateKey.startsWith(filter.monthKey)) {
      return false;
    }
    if (filter.direction != null && record.direction != filter.direction) {
      return false;
    }
    if (filter.categoryId.isNotEmpty &&
        record.categoryId != filter.categoryId) {
      return false;
    }
    return true;
  }).toList();
}

/// 未来七天包括今天；逾期与未定日期各有入口。
({List<TodoRecord> records, int today, int week, int done}) filterTodo(
  List<TodoRecord> records,
  TodoFilter filter, {
  DateTime? now,
}) {
  final day = now ?? coreToday();
  final today = coreToIso(day);
  final end = coreToIso(coreAddDays(day, 7));
  final matches = <TodoRecord>[];
  var todayCount = 0;
  var weekCount = 0;
  var doneCount = 0;
  for (final task in records) {
    final date = task.dueDate;
    final done = task.completedAt != null;
    final dated = date != null && date.isNotEmpty;
    final isToday = !done && date == today;
    final inWeek =
        !done && dated && date.compareTo(today) >= 0 && date.compareTo(end) < 0;
    if (isToday) todayCount++;
    if (inWeek) weekCount++;
    if (done) doneCount++;
    final include = switch (filter.segment) {
      'done' => done,
      'undated' => !done && !dated,
      'week' => inWeek,
      'later' => !done && dated && date.compareTo(today) > 0,
      'overdue' => !done && dated && date.compareTo(today) < 0,
      _ => isToday,
    };
    if (include) matches.add(task);
  }
  return (
    records: matches,
    today: todayCount,
    week: weekCount,
    done: doneCount,
  );
}

/// 物品状态 → 底色胶囊（dc-list-items：warn/danger/ok/neutral）。
DataCenterPillData expiryStatusPill(ExpiryStatus status) => switch (status) {
  ExpiryStatus.expired => const DataCenterPillData(
    '已过期',
    kind: DataCenterPillKind.danger,
  ),
  ExpiryStatus.expiring => const DataCenterPillData(
    '即将到期',
    kind: DataCenterPillKind.warn,
  ),
  ExpiryStatus.normal => const DataCenterPillData(
    '时间充足',
    kind: DataCenterPillKind.ok,
  ),
  ExpiryStatus.invalid => const DataCenterPillData(
    '日期无效',
    kind: DataCenterPillKind.warn,
  ),
};

/// 物品 → 列表行。
///
/// ⚠️ dc-list-items 镜头排布：副行 =「分类 · 到期 日期」、右侧值 = 天数
///   （「还剩 N 天 / 已过期 N 天」）、状态改标题旁底色胶囊（V9 仍有文字）。
DataCenterRow expiryRow(ExpiryRecord record, DateTime today, int threshold) {
  final expiryDate = effectiveExpiryDate(record);
  final status = expiryDateStatus(expiryDate, today, threshold);
  final days = remainingExpiryDays(expiryDate, today);
  return DataCenterRow(
    thumbnail: record.images.firstOrNull,
    id: record.id,
    title: record.name,
    subtitle: '${record.categoryName} · 到期 ${expiryDate ?? '未填到期日'}',
    value: remainingDaysLabel(days),
    pill: expiryStatusPill(status),
    danger: status == ExpiryStatus.expired,
  );
}

/// 账目行右侧的**带符号金额**（dc-list-ledger：`-28.00` / `+8,500.00`；
/// 千位分隔沿 [formatMoney] 同一份格式，去掉 ¥ 前缀、以符号表达方向）。
String ledgerSignedAmount(LedgerRecord record) {
  final money = formatMoney(record.amountCents).replaceFirst('¥', '');
  return record.direction == LedgerDirection.out ? '-$money' : '+$money';
}

/// 账目 → 列表行。
///
/// ⚠️ dc-list-ledger 镜头排布：标题 = 条目名（备注优先，空则用分类名）、
///   副行 =「MM-dd · 分类 · 支出/收入」、右值 = 带符号金额；
///   时不再重复进副行（信息不丢）。
DataCenterRow ledgerRow(LedgerRecord record) {
  final dateKey = record.dateKey;
  final shortDate = dateKey.length >= 10 ? dateKey.substring(5) : dateKey;
  final direction = directionLabel(record.direction);
  final note = record.note.trim();
  final title = note.isEmpty ? record.categoryName : note;
  final subtitle = note.isEmpty
      ? '$shortDate · ${record.categoryName} · $direction'
      : '$shortDate · ${record.categoryName} · $direction · $note';
  return DataCenterRow(
    thumbnail: record.images.firstOrNull,
    id: record.id,
    title: title,
    subtitle: subtitle,
    value: ledgerSignedAmount(record),
  );
}

/// 待办提醒配置 → 副行短标签（dc-list-todo：「提醒：提前 30 分钟」/「无提醒」）。
String _todoReminderShort(Map<String, dynamic>? reminder) {
  final normalized = todoNormalizeReminder(reminder);
  if (normalized == null) return '无提醒';
  switch (normalized['mode']) {
    case 'off':
      return '不提醒';
    default:
      final channel = normalized['channel'] == 'alarm' ? ' · 闹钟' : '';
      return '提醒：${reminderLabel(normalized)}$channel';
  }
}

/// 待办 → 列表行。
///
/// ⚠️ dc-list-todo 镜头排布：副行 = 时刻 / 提醒信息（「今天 15:00 · 提醒：
///   提前 30 分钟」），状态（今天到期 / 已逾期）改标题旁底色胶囊；
///   [checkDone] 供行首勾选圈（完成走命令层，列表不提供撤销）。
DataCenterRow todoRow(TodoRecord record, String today) {
  final due = record.dueDate;
  final done = record.completedAt != null;
  final dueTime = record.dueTime;
  final datePart = due == null
      ? '未定日期'
      : '${due == today ? '今天' : due}'
            '${dueTime == null || dueTime.isEmpty ? '' : ' $dueTime'}';
  final tail = done ? '已完成' : _todoReminderShort(record.reminder);
  DataCenterPillData? pill;
  if (!done && due != null) {
    if (due.compareTo(today) < 0) {
      pill = const DataCenterPillData('已逾期', kind: DataCenterPillKind.danger);
    } else if (due == today) {
      pill = const DataCenterPillData('今天到期', kind: DataCenterPillKind.warn);
    }
  }
  return DataCenterRow(
    thumbnail: record.images.firstOrNull,
    id: record.id,
    title: record.title,
    subtitle: '$datePart · $tail',
    value: record.repeat == null ? null : _repeatLabel(record.repeat!),
    pill: pill,
    checkDone: done,
    danger: !done && due != null && due.compareTo(today) < 0,
  );
}

/// 体重 → 列表行（**按当前显示单位换算**，历史不重算）。
DataCenterRow weightRow(WeightEntry entry, String unit) {
  final value = weightFromGrams(entry.grams, unit);
  final recorded = '录入单位：${_unitLabel(entry.unit)}';
  return DataCenterRow(
    id: entry.id,
    title: value == null
        ? '—'
        : '${value.toStringAsFixed(unit == 'lb' ? 2 : 1)} ${_unitLabel(unit)}',
    subtitle: entry.note.isEmpty ? recorded : '$recorded · ${entry.note}',
    groupLabel: entry.dateKey,
  );
}

/// 回对话并把草稿填上（**只填输入框，不自动发送**；design-spec §4.3）。
///
/// ⚠️ 修改语义由用户确认——这里**只起草稿**。
void backToChatWithDraft(BuildContext context, WidgetRef ref, String draft) {
  ref.read(chatControllerProvider.notifier).setDraft(draft);
  Navigator.of(context).popUntil((Route<void> route) => route.isFirst);
}

/// 重复规则的显示名。
String _repeatLabel(String repeat) {
  switch (repeat) {
    case 'daily':
      return '每天';
    case 'weekly':
      return '每周';
    case 'monthly':
      return '每月';
    case 'yearly':
      return '每年';
    default:
      return '重复';
  }
}

/// 体重单位显示名。
String _unitLabel(String unit) {
  switch (unit) {
    case 'kg':
      return '公斤';
    case 'jin':
      return '斤';
    case 'lb':
      return '磅';
    default:
      return unit;
  }
}
