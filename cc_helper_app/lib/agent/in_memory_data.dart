// ============================================================================
// agent/in_memory_data.dart —— 工具层数据仓储的**过渡期实现**（内存态）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.1（依赖注入：接口在前、
//       实现在后）+ §4 批 2（落库链路经 C-1 信封契约写存储）
//
// 【过渡期声明（重要）】
//   批 2 的 **L1 实例**（client-l1-b2）负责 `lib/core_logic/**` + `lib/storage/**`
//   （L1 移植 + C-1 信封真实实现 + 写队列 / 迁移 / journal）。本文件是
//   **过渡期内存实现**，用于本席的工具层开发与测试：
//     · 工具层只依赖 `data_repositories.dart` 的**端口** → L1 就绪后
//       **只需换 provider 绑定**，工具层零改动；
//     · 本实现**不写盘**（因此**不产生**写盘失败分支）；写盘失败分支
//       由「仓储实现抛 [ToolWriteException]」承载，工具层与卡片逻辑已就位
//       （TOOL-AC-24 / CHAT-AC-13 的失败态路径可被 fake 仓储触发）。
//
// 【口径继承】
//   · 三态判定（已过期 / 即将到期 / 时间充足）→ `expiry_rules.dart`；
//   · 固定 16 类 → `data_repositories.dart` 的 `kLedgerCategories`；
//   · 重复待办 → 完成时生成下一条；撤销 → 整体回滚（含已生成的下一条）。
// ============================================================================

import '../core_logic/core/core.dart' show coreNow;
import '../storage/memory_raw_store.dart';
import '../storage/queue.dart';
import '../storage/storage_service.dart';
import 'commands/habit_commands.dart';
import 'commands/ledger_budget_commands.dart';
import 'commands/notes_commands.dart';
import 'commands/schedule_commands.dart';
import 'date_utils.dart';
import 'data_repositories.dart';
import 'domain_models.dart';
import 'expiry_rules.dart';
import 'kit_service.dart';

/// 时钟（测试可注入固定时间）。
typedef Clock = DateTime Function();

/// 默认时钟（设备本地当前时刻）。
DateTime _systemClock() => DateTime.now();

/// id 生成器（内存态自增）。
class _IdGen {
  int _seq = 0;

  /// 取下一个 id。
  String next(String prefix) {
    _seq += 1;
    return '$prefix$_seq';
  }
}

/// 内存账目仓储。
class InMemoryLedgerRepository implements LedgerRepository {
  /// 构造仓储。
  InMemoryLedgerRepository({List<LedgerRecord>? seed}) {
    if (seed != null) {
      for (final record in seed) {
        _records.add(record);
      }
    }
  }

  final List<LedgerRecord> _records = <LedgerRecord>[];
  final _IdGen _ids = _IdGen();

  @override
  Future<List<LedgerRecord>> list({
    String? monthKey,
    String? dateKey,
    LedgerDirection? direction,
    String? keyword,
  }) async {
    final result = _records.where((record) {
      if (monthKey != null && !record.dateKey.startsWith(monthKey)) {
        return false;
      }
      if (dateKey != null && record.dateKey != dateKey) return false;
      if (direction != null && record.direction != direction) return false;
      if (keyword != null && keyword.isNotEmpty) {
        final hit =
            record.categoryName.contains(keyword) ||
            record.note.contains(keyword) ||
            record.dateKey.contains(keyword);
        if (!hit) return false;
      }
      return true;
    }).toList();
    result.sort((a, b) {
      final byDate = b.dateKey.compareTo(a.dateKey);
      return byDate != 0 ? byDate : a.id.compareTo(b.id);
    });
    return result;
  }

  @override
  Future<LedgerRecord?> find(String id) async {
    for (final record in _records) {
      if (record.id == id) return record;
    }
    return null;
  }

  @override
  Future<LedgerRecord> add(LedgerRecord record) async {
    if (record.id.isNotEmpty) {
      for (final existing in _records) {
        if (existing.id == record.id) return existing;
      }
    }
    final created = record.id.isEmpty
        ? LedgerRecord(
            id: _ids.next('L'),
            amountCents: record.amountCents,
            direction: record.direction,
            categoryId: record.categoryId,
            categoryName: record.categoryName,
            dateKey: record.dateKey,
            note: record.note,
            source: record.source,
            edited: record.edited,
          )
        : record;
    _records.add(created);
    return created;
  }

  @override
  Future<LedgerRecord> update(LedgerRecord record) async {
    final index = _records.indexWhere((item) => item.id == record.id);
    if (index < 0) {
      throw const ToolWriteException('这笔记账已经不在了，修改没落上。');
    }
    _records[index] = record;
    return record;
  }

  @override
  Future<bool> remove(String id) async {
    final before = _records.length;
    _records.removeWhere((record) => record.id == id);
    return _records.length != before;
  }

  @override
  Future<void> clear() async {
    _records.clear();
  }
}

/// 内存保质期仓储。
class InMemoryExpiryRepository
    implements ExpiryRepository, CheckedExpiryRepository {
  /// 构造仓储。
  InMemoryExpiryRepository({
    List<ExpiryRecord>? items,
    List<ExpiryCategory>? categories,
    Clock? clock,
  }) : _clock = clock ?? _systemClock {
    if (items != null) _items.addAll(items);
    if (categories != null) {
      _categories.addAll(categories);
    } else {
      _categories.add(const ExpiryCategory(id: 'c_food', name: '食品'));
      _categories.add(const ExpiryCategory(id: 'c_daily', name: '日用'));
      _categories.add(const ExpiryCategory(id: 'c_other', name: '其他'));
    }
  }

  final Clock _clock;
  final List<ExpiryRecord> _items = <ExpiryRecord>[];
  final List<ExpiryCategory> _categories = <ExpiryCategory>[];
  final _IdGen _ids = _IdGen();

  @override
  Future<List<ExpiryRecord>> list({
    String? status,
    String? categoryId,
    String? keyword,
    int? withinDays,
    bool includeHandled = false,
    int? limit = 50,
  }) async {
    final today = _clock();
    final result = _items.where((item) {
      if (!includeHandled && item.handledAt != null) return false;
      if (categoryId != null && item.categoryId != categoryId) return false;
      if (keyword != null &&
          keyword.isNotEmpty &&
          !item.name.contains(keyword)) {
        return false;
      }
      if (status != null) {
        final label = expiryStatusLabel(statusOf(item, today, 7));
        if (label != status) return false;
      }
      if (withinDays != null) {
        final days = remainingDaysOf(item, today);
        if (days < 0 || days > withinDays) return false;
      }
      return true;
    }).toList();
    result.sort((a, b) {
      final aDate = effectiveExpiryDate(a) ?? '9999-12-31';
      final bDate = effectiveExpiryDate(b) ?? '9999-12-31';
      final byDate = aDate.compareTo(bDate);
      return byDate != 0 ? byDate : a.id.compareTo(b.id);
    });
    return limit == null ? result : result.take(limit).toList();
  }

  @override
  Future<ExpiryRecord?> find(String id) async {
    for (final item in _items) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<List<ExpiryRecord>> findByKeyword(
    String keyword, {
    int limit = 20,
  }) async {
    final hits = _items.where((item) => item.name.contains(keyword)).toList();
    return hits.take(limit).toList();
  }

  @override
  Future<ExpiryRecord> add(ExpiryRecord record) async {
    final created = record.id.isEmpty
        ? ExpiryRecord(
            id: _ids.next('E'),
            name: record.name,
            categoryId: record.categoryId,
            categoryName: record.categoryName,
            productionDate: record.productionDate,
            shelfLifeValue: record.shelfLifeValue,
            shelfLifeUnit: record.shelfLifeUnit,
            openDate: record.openDate,
            openLifeValue: record.openLifeValue,
            openLifeUnit: record.openLifeUnit,
            directExpiryDate: record.directExpiryDate,
            ackAt: record.ackAt,
            handledAt: record.handledAt,
            createdAt: record.createdAt.isEmpty
                ? todayIso(_clock())
                : record.createdAt,
          )
        : record;
    _items.add(created);
    return created;
  }

  @override
  Future<ExpiryRecord> updateIfCurrent(
    ExpiryRecord record,
    ExpiryRecord expected,
  ) async {
    final live = _items.where((e) => e.id == record.id).firstOrNull;
    if (live == null || !live.sameVersion(expected)) {
      throw const ToolWriteException('物品已变更，请重新核对。');
    }
    return update(record);
  }

  @override
  Future<ExpiryRecord> update(ExpiryRecord record) async {
    final index = _items.indexWhere((item) => item.id == record.id);
    if (index < 0) {
      throw const ToolWriteException('这件物品已经不在了，修改没落上。');
    }
    _items[index] = record;
    return record;
  }

  @override
  Future<bool> remove(String id) async {
    final before = _items.length;
    _items.removeWhere((item) => item.id == id);
    return _items.length != before;
  }

  @override
  Future<List<ExpiryCategory>> categories() async =>
      List<ExpiryCategory>.of(_categories);

  @override
  Future<ExpiryCategory> addCategory(String name) async {
    for (final item in _categories) {
      if (item.name == name) {
        throw const ToolWriteException('已经有同名的分类了。');
      }
    }
    final created = ExpiryCategory(id: _ids.next('C'), name: name);
    _categories.add(created);
    return created;
  }

  @override
  Future<ExpiryCategory> renameCategory(String id, String name) async {
    final index = _categories.indexWhere((item) => item.id == id);
    if (index < 0) {
      throw const ToolWriteException('这个分类已经不在了。');
    }
    for (final item in _categories) {
      if (item.id != id && item.name == name) {
        throw const ToolWriteException('已经有同名的分类了。');
      }
    }
    final updated = ExpiryCategory(id: id, name: name);
    _categories[index] = updated;
    return updated;
  }

  @override
  Future<bool> removeCategory(String id) async {
    final used = _items.where((item) => item.categoryId == id).length;
    if (used > 0) {
      throw ToolWriteException('这个分类下还有 $used 件物品，先处理掉才能删。');
    }
    final before = _categories.length;
    _categories.removeWhere((item) => item.id == id);
    return _categories.length != before;
  }

  @override
  Future<ExpiryCounts> stats({String? categoryId}) async {
    final today = _clock();
    var expired = 0;
    var expiring = 0;
    var managed = 0;
    var invalid = 0;
    for (final item in _items) {
      if (item.handledAt != null) continue;
      if (categoryId != null && item.categoryId != categoryId) continue;
      switch (statusOf(item, today, 7)) {
        case ExpiryStatus.expired:
          expired += 1;
        case ExpiryStatus.expiring:
          expiring += 1;
        case ExpiryStatus.normal:
          managed += 1;
        case ExpiryStatus.invalid:
          invalid += 1;
      }
    }
    return ExpiryCounts(
      expired: expired,
      expiring: expiring,
      managed: managed,
      invalid: invalid,
    );
  }
}

/// 内存待办仓储。
class InMemoryTodoRepository implements TodoRepository {
  /// 构造仓储。
  InMemoryTodoRepository({List<TodoRecord>? seed, Clock? clock})
    : _clock = clock ?? _systemClock {
    if (seed != null) _tasks.addAll(seed);
  }

  final Clock _clock;
  final List<TodoRecord> _tasks = <TodoRecord>[];
  final _IdGen _ids = _IdGen();
  final Map<String, String> _generatedBy = <String, String>{};

  @override
  Future<List<TodoRecord>> list({String? scope, String? keyword}) async {
    final today = todayIso(_clock());
    final result = _tasks.where((task) {
      if (keyword != null &&
          keyword.isNotEmpty &&
          !task.title.contains(keyword)) {
        return false;
      }
      switch (scope) {
        case 'today':
          return task.completedAt == null && task.dueDate == today;
        case 'overdue':
          final due = task.dueDate;
          return task.completedAt == null &&
              due != null &&
              due.compareTo(today) < 0;
        case 'open':
          return task.completedAt == null;
        case 'done':
          return task.completedAt != null;
        default:
          return true;
      }
    }).toList();
    result.sort((a, b) {
      final aDue = a.dueDate ?? '9999-12-31';
      final bDue = b.dueDate ?? '9999-12-31';
      final byDue = aDue.compareTo(bDue);
      return byDue != 0 ? byDue : b.createdAt.compareTo(a.createdAt);
    });
    return result;
  }

  @override
  Future<TodoRecord?> find(String id) async {
    for (final task in _tasks) {
      if (task.id == id) return task;
    }
    return null;
  }

  @override
  Future<TodoRecord> add(TodoRecord record) async {
    final created = record.id.isEmpty
        ? TodoRecord(
            id: _ids.next('T'),
            title: record.title,
            note: record.note,
            dueDate: record.dueDate,
            repeat: record.repeat,
            source: record.source,
            createdAt: record.createdAt == 0
                ? _clock().millisecondsSinceEpoch
                : record.createdAt,
            dueTime: record.dueTime,
            reminder: record.reminder,
            // ⚠️ PA-1A · C6：补 id 的重建必须保形——新字段漏拷会让内存
            //   仓储路径（工具测试 / 过渡期服务包）静默吞掉已填时长。
            estimatedMinutes: record.estimatedMinutes,
          )
        : record;
    _tasks.add(created);
    return created;
  }

  @override
  Future<TodoRecord> update(TodoRecord record) async {
    final index = _tasks.indexWhere((task) => task.id == record.id);
    if (index < 0) {
      throw const ToolWriteException('这条待办已经不在了，修改没落上。');
    }
    _tasks[index] = record;
    return record;
  }

  @override
  Future<TodoRecord?> complete(String id) async {
    final index = _tasks.indexWhere((task) => task.id == id);
    if (index < 0) {
      throw const ToolWriteException('这条待办已经不在了。');
    }
    final task = _tasks[index];
    if (task.completedAt != null) return null;
    final completed = task.copyWith(
      completedAt: _clock().millisecondsSinceEpoch,
    );
    _tasks[index] = completed;
    final repeat = task.repeat;
    if (repeat == null || repeat == 'none') return null;
    final next = _nextOf(task, repeat);
    if (next == null) return null;
    final created = await add(next);
    _generatedBy[task.id] = created.id;
    return created;
  }

  @override
  Future<bool> undo(String id) async {
    final index = _tasks.indexWhere((task) => task.id == id);
    if (index < 0) return false;
    final task = _tasks[index];
    if (task.completedAt == null) return false;
    _tasks[index] = task.copyWith(clearCompletedAt: true);
    final generatedId = _generatedBy.remove(id);
    if (generatedId != null) {
      _tasks.removeWhere((item) => item.id == generatedId);
    }
    return true;
  }

  @override
  Future<int> clearCompleted() async {
    final before = _tasks.length;
    _tasks.removeWhere((task) => task.completedAt != null);
    return before - _tasks.length;
  }

  /// 下一条重复任务（按重复规则推进到期日）。
  TodoRecord? _nextOf(TodoRecord task, String repeat) {
    final due = task.dueDate;
    if (due == null) return null;
    final base = parseIsoDate(due);
    if (base == null) return null;
    DateTime nextDate;
    switch (repeat) {
      case 'daily':
        nextDate = addDays(base, 1);
      case 'weekly':
        nextDate = addDays(base, 7);
      case 'monthly':
        nextDate = addMonths(base, 1);
      case 'yearly':
        nextDate = addYears(base, 1);
      default:
        return null;
    }
    return TodoRecord(
      id: '',
      title: task.title,
      note: task.note,
      dueDate: formatIsoDate(nextDate),
      repeat: repeat,
      // ⚠️ C9 / T12：内存 `TodoRecord.source` 是录入通道枚举
      //   （manual / voice / chat），没有持久化层 `source = 'repeat'` 这一档；
      //   这里沿用父代通道，避免为内存替身伪造一个不存在的枚举值。
      source: task.source,
      createdAt: _clock().millisecondsSinceEpoch,
      // ⚠️ C9 / T12：下一期与生产 spawn / 命令层同口径，继承父代
      //   dueTime（AD-035）与 reminder（AD-031）；缺值保持 null。
      dueTime: task.dueTime,
      reminder: task.reminder,
      // ⚠️ PA-1A · C4（内存路径同口径）：下一期保留父代已填时长。
      estimatedMinutes: task.estimatedMinutes,
    );
  }
}

/// 内存体重仓储。
class InMemoryWeightRepository
    implements WeightRepository, CheckedWeightRepository {
  /// 构造仓储。
  InMemoryWeightRepository({List<WeightEntry>? seed, WeightProfile? profile})
    : _profile = profile ?? const WeightProfile() {
    if (seed != null) _entries.addAll(seed);
  }

  final List<WeightEntry> _entries = <WeightEntry>[];
  final _IdGen _ids = _IdGen();
  WeightProfile _profile;

  @override
  Future<List<WeightEntry>> list({
    String? dateKey,
    String? fromDate,
    String? toDate,
  }) async {
    final result = _entries.where((entry) {
      if (dateKey != null && entry.dateKey != dateKey) return false;
      if (fromDate != null && entry.dateKey.compareTo(fromDate) < 0) {
        return false;
      }
      if (toDate != null && entry.dateKey.compareTo(toDate) > 0) return false;
      return true;
    }).toList();
    result.sort((a, b) {
      final byDate = b.dateKey.compareTo(a.dateKey);
      if (byDate != 0) return byDate;
      final byTime = b.createdAt.compareTo(a.createdAt);
      return byTime != 0 ? byTime : b.id.compareTo(a.id);
    });
    return result;
  }

  @override
  Future<WeightEntry?> find(String id) async {
    for (final entry in _entries) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  @override
  Future<WeightEntry?> latest({String? dateKey}) async {
    final items = await list(dateKey: dateKey);
    return items.isEmpty ? null : items.first;
  }

  @override
  Future<WeightEntry> add(WeightEntry entry) async {
    final created = entry.copyWith(
      id: entry.id.isEmpty ? _ids.next('W') : entry.id,
      createdAt: entry.createdAt == 0
          ? coreNow().millisecondsSinceEpoch
          : entry.createdAt,
    );
    _entries.add(created);
    return created;
  }

  @override
  Future<WeightEntry> update(WeightEntry entry) async {
    final index = _entries.indexWhere((item) => item.id == entry.id);
    if (index < 0) {
      throw const ToolWriteException('这条体重记录已经不在了，修改没落上。');
    }
    final updated = entry.copyWith(createdAt: _entries[index].createdAt);
    _entries[index] = updated;
    return updated;
  }

  @override
  Future<bool> remove(String id) async {
    final before = _entries.length;
    _entries.removeWhere((entry) => entry.id == id);
    return _entries.length != before;
  }

  @override
  Future<bool> removePeak(String id, WeightPeak expected) async {
    expected.verify(_entries, id);
    return remove(id);
  }

  @override
  Future<WeightProfile> profile() async => _profile;

  @override
  Future<WeightProfile> saveProfile(WeightProfile profile) async {
    _profile = profile;
    return profile;
  }
}

/// 内存睡眠仓储（P1-4；与 [InMemoryWeightRepository] 同款纪律：只存取、不校验，
/// 校验由工具层 + core_logic/sleep 纯函数负责）。
class InMemorySleepRepository implements SleepRepository {
  /// 构造仓储。
  InMemorySleepRepository({List<SleepEntry>? seed}) {
    if (seed != null) _entries.addAll(seed);
  }

  final List<SleepEntry> _entries = <SleepEntry>[];
  final _IdGen _ids = _IdGen();

  @override
  Future<List<SleepEntry>> list({
    String? dateKey,
    String? fromDate,
    String? toDate,
  }) async {
    final result = _entries.where((entry) {
      if (dateKey != null && entry.dateKey != dateKey) return false;
      if (fromDate != null && entry.dateKey.compareTo(fromDate) < 0) {
        return false;
      }
      if (toDate != null && entry.dateKey.compareTo(toDate) > 0) return false;
      return true;
    }).toList();
    result.sort((a, b) {
      final byDate = b.dateKey.compareTo(a.dateKey);
      if (byDate != 0) return byDate;
      final byCreated = b.createdAt.compareTo(a.createdAt);
      return byCreated != 0 ? byCreated : b.id.compareTo(a.id);
    });
    return result;
  }

  @override
  Future<SleepEntry?> find(String id) async {
    for (final entry in _entries) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  @override
  Future<SleepEntry?> latest({String? dateKey}) async {
    final items = await list(dateKey: dateKey);
    return items.isEmpty ? null : items.first;
  }

  @override
  Future<SleepEntry> add(SleepEntry entry) async {
    final created = entry.id.isEmpty
        ? SleepEntry(
            id: _ids.next('S'),
            dateKey: entry.dateKey,
            bedtime: entry.bedtime,
            wakeTime: entry.wakeTime,
            minutes: entry.minutes,
            note: entry.note,
            edited: entry.edited,
            createdAt: entry.createdAt,
          )
        : entry;
    _entries.add(created);
    return created;
  }

  @override
  Future<SleepEntry> update(SleepEntry entry) async {
    final index = _entries.indexWhere((item) => item.id == entry.id);
    if (index < 0) {
      throw const ToolWriteException('这条睡眠记录已经不在了，修改没落上。');
    }
    _entries[index] = entry;
    return entry;
  }

  @override
  Future<bool> remove(String id) async {
    final before = _entries.length;
    _entries.removeWhere((entry) => entry.id == id);
    return _entries.length != before;
  }
}

/// 默认工具层服务包（**过渡期内存实现**）。
///
/// L1 实例的真实信封实现就绪后，**只换这一处绑定**即可，工具层零改动。
///
/// ⚠️ 批 9：笔记 / 习惯没有「内存仓储」——它们的唯一写入口就是命令层，
///   这里直接在进程内 `MemoryRawStore` 上挂真实命令层（与生产同一条代码
///   路径，只是后端是内存；单测因此能覆盖 S1 命令签名）。
ToolServices buildDefaultToolServices({Clock? clock}) {
  final memory = MemoryRawStore();
  final queue = SerialWriteQueue();
  return ToolServices(
    ledger: InMemoryLedgerRepository(),
    expiry: InMemoryExpiryRepository(clock: clock),
    todo: InMemoryTodoRepository(clock: clock),
    weight: InMemoryWeightRepository(),
    sleep: InMemorySleepRepository(),
    kit: const TransitionalKitService(),
    notesCommands: NotesCommands(NotesStore(rawStore: memory, queue: queue)),
    habitsCommands: HabitsCommands(HabitsStore(rawStore: memory, queue: queue)),
    scheduleCommands: ScheduleCommands(
      ScheduleStore(rawStore: memory, queue: queue),
    ),
    ledgerBudgetCommands: LedgerBudgetCommands(
      LedgerBudgetStore(rawStore: memory, queue: queue),
    ),
  );
}
