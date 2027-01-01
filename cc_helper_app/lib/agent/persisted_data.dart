// ============================================================================
// agent/persisted_data.dart —— 工具层数据仓储的**真实存储实现**（批 2 收尾）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §3~§8（各模块能力 / 写入口径）
//       + docs/android/architecture/development-plan.md §1.1（分层纪律）+ §3 C-1
//
// 【本文件是什么】
//   `data_repositories.dart` 的**端口**（LedgerRepository / ExpiryRepository /
//   TodoRepository / WeightRepository）的**存储实装**：
//     · 账目 / 物品 / 分类 / 体重 → `StorageService` 的**主信封**（`getDB()`）；
//     · 待办 → `StorageService.todoStore` 的**待办信封**（独立键）；
//     · 纯计算（kit）→ `l1_kit_service.dart`（包 `core_logic/kit/`，零出网）。
//   过渡期的内存实现在 `in_memory_data.dart`（**保留给单测**，不删）。
//
// 【落库纪律（不可绕过）】
//   ① **唯一落库入口 = `ToolExecutor`**（`chat/chat_controller.dart`）：
//      本文件是它调用的**数据适配层**，**不另开写路径**；
//   ② 一切写走 `StorageService.commit(apply)`：apply 改内存库 → `save()` 落盘
//      → 兑现值为假 → **快照式回滚**（照搬 `storage.js` 的 commit 契约）；
//   ③ 写盘失败 → **抛 `ToolWriteException`**（工具层映射成失败卡片，
//      **不落库、不给成功文案**；TOOL-AC-24 / CHAT-AC-13）；
//   ④ 读盘**五态**（主库）/ **四态**（待办）由 storage 层承担；本层只读已装载的库。
//
// 【映射口径（工具层模型 ↔ L1 信封字段；字段名照搬 C-1，不新造第二套）】
//   账目：`id/type/amountFen/categoryId/date/note/source/edited`
//     ↔ LedgerRecord：`id/方向/分/固定 16 类 id/YYYY-MM-DD/备注/来源/是否编辑`
//   物品：`id/name/cat/prod/shelfVal/shelfUnit/openDate/openVal/openUnit/
//          directExpiry/ackAt/handledAt/createdAt`
//     ↔ ExpiryRecord：`id/名称/分类 id/生产日/期限值/期限单位/开封日/开封期限值/
//          开封期限单位/直填到期日/静默时刻/终局时刻/创建日`
//   体重：`id/weightG/unit/date/note/source/edited`
//     ↔ WeightEntry：`id/克/录入单位/日期/备注/来源/是否编辑`
//   待办：`id/title/dueISO/repeat/note/source/done/doneAt/createdAt`
//     ↔ TodoRecord：`id/标题/到期日/重复规则/备注/来源/完成时刻/创建时刻`
//   ⚠️ **两处口径差异（如实登记，不掩盖）**：
//     · `ackAt` / `handledAt` / `createdAt`：L1 存**毫秒数**，工具层存
//       **YYYY-MM-DD** → 本层做**日粒度换算**（两向都按本地日）；
//     · `WeightProfile.precision`：L1 的 `weightSettings` **没有这一项**
//       → **不落盘**（读回固定用默认 1 位小数），不新增信封字段。
// ============================================================================

import '../core_logic/core/core.dart';
import '../core_logic/record_image_names.dart';
import '../core_logic/ledger/ledger.dart';
import '../core_logic/sleep/sleep.dart' as sleep_fn;
import '../core_logic/todo/todo.dart';
import '../core_logic/weight/weight.dart';
import '../storage/envelope.dart';
import '../storage/storage_service.dart';
import '../storage/storage_session.dart';
import 'commands/command_outcome.dart';
import 'commands/habit_commands.dart';
import 'commands/ledger_budget_commands.dart';
import 'commands/notes_commands.dart';
import 'commands/schedule_commands.dart';
import 'commands/scheduled_task_commands.dart';
import 'commands/todo_commands.dart';
import 'data_repositories.dart';
import 'domain_models.dart';
import 'expiry_rules.dart';
import 'l1_kit_service.dart';

// 兼容旧引用：`StorageSession` 已下沉到 storage 层（评审 C5），历史 import
//   `agent/persisted_data.dart` 拿 `StorageSession` 的地方继续可用。
export '../storage/storage_session.dart' show StorageSession;

/// 仓储适配层的公共底座（**读盘就绪 + 落库通道**）。
///
/// ⚠️ **纪律**
///   · **读**只读 `getDB()`（`StorageService.load()` 装载的**全局库对象**）；
///   · **写**只走 [commit]（`StorageService.commit` → 快照回滚 + 原子落盘）；
///   · 本层**不碰 RawStore**（文件 IO 只在 `storage/` 内发生）。
abstract class PersistedRepositoryBase {
  /// 构造仓储。
  PersistedRepositoryBase({required this.session});

  /// 存储会话（**装载只发生一次**）。
  final StorageSession session;

  /// 存储编排层（便捷引用）。
  StorageService get storage => session.service;

  /// 确保存储**已装载**（只装一次）。
  Future<void> ensureReady() => session.ensureLoaded();

  /// **读盘守卫**（批 6 / client-notify-b6 · D-B6-01）。
  ///
  /// ⚠️ **读不出来 → 如实抛 [ToolReadException]，不伪装成空库**
  ///   （PRO-AC-10「损坏块如实标读取失败」/ F9.5「数字不伪装为 0」）。
  ///   口径与**待办仓储的既有做法**一致（`todo` 走 `TodoStore.isReadError`）。
  ///
  /// 两条守卫：
  /// · **信封整体降级态**（`readState` 非 `ok`/`empty`：损坏 / 版本不认识 / 读失败）
  ///   → 一律抛；
  /// · **模块级错误**（`storage.moduleErrors` 的**对应模块键**非空）→ 抛
  ///   （别的模块坏了**不牵连**本模块）。
  void ensureReadable(String moduleKey) {
    final state = storage.readState;
    if (state != 'ok' && state != 'empty') {
      throw ToolReadException('数据读不出来（$state）。');
    }
    final reason = storage.moduleErrors[moduleKey];
    if (reason != null && reason.isNotEmpty) {
      throw ToolReadException('数据读不出来（$moduleKey：$reason）。');
    }
  }

  /// 落库通道（**唯一**）：改内存库 → `save()` → 失败**快照回滚**。
  ///
  /// ⚠️ 兑现值为假（写盘失败 / 库未装载）→ **抛 `ToolWriteException`**
  ///   → 工具层出失败卡片（**不谎报成功**）。
  Future<void> commit(void Function(Map<String, dynamic> db) apply) async {
    ToolWriteException? rejected;
    final ok = await storage.commit(() async {
      final db = getDB();
      if (db == null) return false;
      // 交给存储层回滚，同时保留业务拒绝原因，避免被替换为通用保存失败。
      try {
        apply(db);
      } on ToolWriteException catch (error) {
        rejected = error;
        return false;
      }
      return storage.save(db, quiet: true);
    });
    if (!ok) {
      throw rejected ?? const ToolWriteException('保存失败，这条没能记上。');
    }
  }

  /// 主信封里的某个列表（**缺字段 → 空列表**；不猜）。
  List<Map<String, dynamic>> listOf(String key) {
    final raw = getDB()?[key];
    if (raw is! List) return <Map<String, dynamic>>[];
    final out = <Map<String, dynamic>>[];
    for (final item in raw) {
      if (item is Map) out.add(Map<String, dynamic>.from(item));
    }
    return out;
  }

  /// 只复原被删行，保留原始时间、来源、图片和未知字段。
  Future<bool> Function() captureRow(String key, String id) {
    final rows = listOf(key);
    final index = rows.indexWhere((row) => row['id'] == id);
    if (index < 0) throw const ToolReadException('找不到要删除的记录。');
    final record = rows[index];
    return () async {
      await commit((db) {
        final current = mutableListOf(db, key);
        if (current.any((row) => row['id'] == id)) {
          throw const ToolWriteException('记录已存在。');
        }
        current.insert(index.clamp(0, current.length), record);
      });
      return true;
    };
  }

  /// 主信封里某个列表的**可写引用**（缺字段 → 建一个）。
  List<dynamic> mutableListOf(Map<String, dynamic> db, String key) {
    final raw = db[key];
    if (raw is List) return raw;
    final created = <dynamic>[];
    db[key] = created;
    return created;
  }
}

/// 整数取值（脏值 → 0）。
int _intOf(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim()) ?? 0;
  return 0;
}

/// 字符串取值（null → 空串）。
String _strOf(Object? value) => value == null ? '' : value.toString();

/// 布尔取值。
bool _boolOf(Object? value) => value == true;

/// 来源映射（工具层 `RecordSource` ↔ L1 来源串）。
///
/// ⚠️ **AD-039①**：`chat` 与 `voice` / `manual` 一样**原样落库**；
///   旧备份（只含 manual / voice）照常读入；新导出 → 再导入**往返无损**。
String _sourceName(RecordSource source) => switch (source) {
  RecordSource.voice => 'voice',
  RecordSource.chat => 'chat',
  RecordSource.device => 'health_connect',
  RecordSource.manual => 'manual',
};

/// 来源映射（L1 来源串 → 工具层 `RecordSource`）。
///
/// ⚠️ 旧数据无 `chat` → manual / voice 照旧；不认识的串收敛 manual
///   （**存量数据不迁移**，历史 chat 产物保持 manual 如实展示）。
RecordSource _sourceOf(Object? value) => switch (_strOf(value)) {
  'voice' => RecordSource.voice,
  'chat' => RecordSource.chat,
  'health_connect' => RecordSource.device,
  _ => RecordSource.manual,
};

/// 「YYYY-MM-DD」→ **本地零点**毫秒（L1 的 `ackAt` / `handledAt` 口径）。
int _dayMillis(String iso) {
  final parts = iso.split('-');
  if (parts.length != 3) return 0;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return 0;
  return DateTime(y, m, d).millisecondsSinceEpoch;
}

/// 毫秒 → 「YYYY-MM-DD」（**本地日**；非法 → null）。
String? _dayOf(Object? millis) {
  if (millis is! num) return null;
  final d = DateTime.fromMillisecondsSinceEpoch(millis.toInt());
  return '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

// ============================================================================
// 账目
// ============================================================================

/// 真实账目仓储（落主信封的 `ledgerEntries`）。
class PersistedLedgerRepository extends PersistedRepositoryBase
    implements LedgerRepository, LedgerSliceReader {
  /// 构造仓储。
  PersistedLedgerRepository({required super.session});

  /// **模块键**（读盘守卫用；与信封里的列表键同名 · D-B6-01）。
  static const String _moduleKey = 'ledgerEntries';

  @override
  Future<List<LedgerRecord>> list({
    String? monthKey,
    String? dateKey,
    LedgerDirection? direction,
    String? keyword,
  }) async {
    await ensureReady();
    return _select(
      monthKey: monthKey,
      dates: dateKey == null ? null : {dateKey},
      direction: direction,
      keyword: keyword,
    ).entries;
  }

  @override
  Future<LedgerSlice> readSlice({String? monthKey, Set<String>? dates}) async {
    await ensureReady();
    return _select(monthKey: monthKey, dates: dates);
  }

  LedgerSlice _select({
    String? monthKey,
    Set<String>? dates,
    LedgerDirection? direction,
    String? keyword,
  }) {
    ensureReadable(_moduleKey);
    final raw = getDB()?[_moduleKey];
    final matches = <Map<String, dynamic>>[];
    var hasAny = false;
    if (raw is List) {
      for (final entry in raw) {
        if (entry is! Map) continue;
        hasAny = true;
        final date = _strOf(entry['date']);
        if (monthKey != null && !date.startsWith(monthKey)) continue;
        if (dates != null && !dates.contains(date)) continue;
        if (direction != null &&
            (_strOf(entry['type']) == ledgerTypeIncome) !=
                (direction == LedgerDirection.income)) {
          continue;
        }
        matches.add(
          entry is Map<String, dynamic>
              ? entry
              : Map<String, dynamic>.from(entry),
        );
      }
    }
    final out = <LedgerRecord>[];
    for (final entry in ledgerEntryListOrder(matches)) {
      final record = _toRecord(entry);
      if (keyword != null && keyword.isNotEmpty) {
        final hit =
            record.categoryName.contains(keyword) ||
            record.note.contains(keyword) ||
            record.dateKey.contains(keyword);
        if (!hit) continue;
      }
      out.add(record);
    }
    return (hasAny: hasAny, entries: out);
  }

  @override
  Future<LedgerRecord?> find(String id) async {
    await ensureReady();
    return findLoaded(id);
  }

  /// 账单核对已在共享队列内，不能等待排在后面的重载。
  LedgerRecord? findLoaded(String id) {
    // ⚠️ **批 6 / client-notify-b6 · D-B6-01**：读不出来 → 如实抛。
    ensureReadable(_moduleKey);
    for (final entry in listOf('ledgerEntries')) {
      if (_strOf(entry['id']) == id) return _toRecord(entry);
    }
    return null;
  }

  @override
  Future<LedgerRecord> add(LedgerRecord record) async {
    await ensureReady();
    return addLoaded(record);
  }

  /// 已装载的账单核对与普通入账共用相同的写入校验。
  Future<LedgerRecord> addLoaded(LedgerRecord record) async {
    ensureReadable(_moduleKey);
    if (!recordImagesWritable(record.images)) {
      throw const ToolWriteException('记录图片最多三张，请重新选择。');
    }
    final entry = ledgerMakeEntry(<String, dynamic>{
      if (record.id.isNotEmpty) 'id': record.id,
      'type': record.direction == LedgerDirection.income
          ? ledgerTypeIncome
          : ledgerTypeExpense,
      'amountFen': record.amountCents,
      'categoryId': record.categoryId,
      'date': record.dateKey,
      'note': record.note,
      'source': _sourceName(record.source),
      'images': record.images,
    });
    if (entry == null) {
      throw const ToolWriteException('这条记账的内容没通过校验，没能记上。');
    }
    await commit((db) {
      final entries = mutableListOf(db, 'ledgerEntries');
      if (record.id.isNotEmpty && entries.any((e) => e['id'] == record.id)) {
        return;
      }
      entries.add(entry);
    });
    return _toRecord(entry);
  }

  @override
  Future<LedgerRecord> update(LedgerRecord record) async {
    await ensureReady();
    if (!recordImagesWritable(record.images)) {
      throw const ToolWriteException('记录图片最多三张，请重新选择。');
    }
    final current = await find(record.id);
    if (current == null) {
      throw const ToolWriteException('这笔记账已经不在了，修改没落上。');
    }
    // ⚠️ `ledgerEditEntry` 保留 `source` / `createdAt`、把 `edited` 置真；
    //   **不合法的新值保留原值**（宁可不改，也不写脏值）。
    final patched = ledgerEditEntry(_toEntry(current), <String, dynamic>{
      'type': record.direction == LedgerDirection.income
          ? ledgerTypeIncome
          : ledgerTypeExpense,
      'amountFen': record.amountCents,
      'categoryId': record.categoryId,
      'date': record.dateKey,
      'note': record.note,
      'images': record.images,
    });
    await commit((db) {
      final list = mutableListOf(db, 'ledgerEntries');
      for (var i = 0; i < list.length; i++) {
        final item = list[i];
        if (item is Map && _strOf(item['id']) == record.id) {
          list[i] = patched;
          return;
        }
      }
    });
    return _toRecord(patched);
  }

  @override
  Future<bool> remove(String id) async {
    await ensureReady();
    var removed = false;
    await commit((db) {
      final list = mutableListOf(db, 'ledgerEntries');
      for (var i = list.length - 1; i >= 0; i--) {
        final item = list[i];
        if (item is Map && _strOf(item['id']) == id) {
          list.removeAt(i);
          removed = true;
        }
      }
    });
    return removed;
  }

  @override
  Future<void> clear() async {
    await ensureReady();
    await commit((db) {
      db['ledgerEntries'] = <dynamic>[];
    });
  }

  /// L1 条目 → 工具层模型。
  LedgerRecord _toRecord(Map<String, dynamic> entry) {
    final categoryId = _strOf(entry['categoryId']);
    return LedgerRecord(
      id: _strOf(entry['id']),
      amountCents: _intOf(entry['amountFen']),
      direction: _strOf(entry['type']) == ledgerTypeIncome
          ? LedgerDirection.income
          : LedgerDirection.out,
      categoryId: categoryId,
      // ⚠️ 分类名取**固定 16 类**表（分类不可自定义）→ 与工具层口径一致。
      categoryName: ledgerCategoryName(categoryId) ?? categoryId,
      dateKey: _strOf(entry['date']),
      note: _strOf(entry['note']),
      source: _sourceOf(entry['source']),
      edited: _boolOf(entry['edited']),
      images: normalizeRecordImageNames(entry['images']),
    );
  }

  /// 工具层模型 → L1 条目（写回用；字段名照搬 L1）。
  Map<String, dynamic> _toEntry(LedgerRecord record) => <String, dynamic>{
    'id': record.id,
    'type': record.direction == LedgerDirection.income
        ? ledgerTypeIncome
        : ledgerTypeExpense,
    'amountFen': record.amountCents,
    'categoryId': record.categoryId,
    'date': record.dateKey,
    'note': record.note,
    'source': _sourceName(record.source),
    'edited': record.edited,
    if (record.images.isNotEmpty) 'images': record.images,
    'createdAt': 0,
  };
}

// ============================================================================
// 保质期（物品 + 分类）
// ============================================================================

/// 真实保质期仓储（物品落主信封的 `items`；分类落 `categories`）。
///
/// ⚠️ **AD-041③ 单一提交边界**：分类删除实现 [AtomicExpiryRepository]，
///   物品迁移与分类删除在**同一次 `commit`（同一次 save）**内完成——
///   要么全提交、要么全不提交，失败如实抛，不留部分改动。
class PersistedExpiryRepository extends PersistedRepositoryBase
    implements
        BulkExpiryReminderRepository,
        AtomicExpiryRepository,
        CheckedExpiryRepository {
  /// 构造仓储。
  PersistedExpiryRepository({required super.session});

  /// **模块键**（读盘守卫用；与信封里的列表键同名 · D-B6-01）。
  static const String _moduleKey = 'items';

  /// 物品 id 自增序号（**同毫秒连建多条也不撞号**）。
  static int _itemSeq = 0;

  @override
  Future<List<ExpiryRecord>> list({
    String? status,
    String? categoryId,
    String? keyword,
    int? withinDays,
    bool includeHandled = false,
    int? limit = 50,
  }) async {
    await ensureReady();
    return listLoaded(
      status: status,
      categoryId: categoryId,
      keyword: keyword,
      withinDays: withinDays,
      includeHandled: includeHandled,
      limit: limit,
    );
  }

  /// 已完成装载的写队列任务直接读当前内存态，不等待排在本任务后面的重载。
  List<ExpiryRecord> listLoaded({
    String? status,
    String? categoryId,
    String? keyword,
    int? withinDays,
    bool includeHandled = false,
    int? limit = 50,
  }) {
    // ⚠️ **批 6 / client-notify-b6 · D-B6-01**：读不出来 → 如实抛（不伪装空物品库）。
    ensureReadable(_moduleKey);
    final today = coreToday();
    final threshold = _threshold;
    final out = <(ExpiryRecord, String)>[];
    for (final record in _records()) {
      if (!includeHandled && record.handledAt != null) continue;
      if (categoryId != null && record.categoryId != categoryId) continue;
      if (keyword != null &&
          keyword.isNotEmpty &&
          !record.name.contains(keyword)) {
        continue;
      }
      final date = effectiveExpiryDate(record);
      if (status != null &&
          expiryStatusLabel(expiryDateStatus(date, today, threshold)) !=
              status) {
        continue;
      }
      if (withinDays != null) {
        final days = remainingExpiryDays(date, today);
        if (days < 0 || days > withinDays) continue;
      }
      out.add((record, date ?? '9999-12-31'));
    }
    out.sort((a, b) {
      final byDate = a.$2.compareTo(b.$2);
      return byDate != 0 ? byDate : a.$1.id.compareTo(b.$1.id);
    });
    final matches = limit == null ? out : out.take(limit);
    return matches.map((row) => row.$1).toList();
  }

  @override
  Future<List<String>> setReminderPauseForAll(String? ackAt) async {
    await ensureReady();
    ensureReadable(_moduleKey);
    final changed = <String>[];
    await commit((db) {
      final items = mutableListOf(db, 'items');
      for (var i = 0; i < items.length; i++) {
        final row = Map<String, dynamic>.from(items[i] as Map);
        if (_dayOf(row['handledAt']) != null) continue;
        final paused = _dayOf(row['ackAt']) != null;
        if (paused == (ackAt != null)) continue;
        if (ackAt == null) {
          row.remove('ackAt');
        } else {
          row['ackAt'] = _dayMillis(ackAt);
        }
        items[i] = row;
        changed.add(_strOf(row['id']));
      }
    });
    return changed;
  }

  @override
  Future<ExpiryRecord?> find(String id) async {
    await ensureReady();
    // ⚠️ **批 6 / client-notify-b6 · D-B6-01**：读不出来 → 如实抛。
    ensureReadable(_moduleKey);
    for (final item in listOf('items')) {
      if (_strOf(item['id']) == id) return _toRecord(item);
    }
    return null;
  }

  @override
  Future<List<ExpiryRecord>> findByKeyword(
    String keyword, {
    int limit = 20,
  }) async {
    await ensureReady();
    // ⚠️ **批 6 / client-notify-b6 · D-B6-01**：读不出来 → 如实抛。
    ensureReadable(_moduleKey);
    final out = <ExpiryRecord>[];
    for (final record in _records()) {
      if (!record.name.contains(keyword)) continue;
      out.add(record);
      if (out.length >= limit) break;
    }
    return out;
  }

  @override
  Future<ExpiryRecord> add(ExpiryRecord record) async {
    await ensureReady();
    if (!recordImagesWritable(record.images)) {
      throw const ToolWriteException('记录图片最多三张，请重新选择。');
    }
    final item = <String, dynamic>{
      'id': record.id.isEmpty ? _newItemId() : record.id,
      'name': record.name,
      'cat': record.categoryId,
      'prod': record.productionDate ?? '',
      'shelfVal': record.shelfLifeValue ?? '',
      'shelfUnit': record.shelfLifeUnit ?? 'm',
      'openDate': record.openDate ?? '',
      'openVal': record.openLifeValue ?? '',
      'openUnit': record.openLifeUnit ?? 'm',
      'directExpiry': record.directExpiryDate ?? '',
      'note': '',
      'demo': false,
      'createdAt': coreNow().millisecondsSinceEpoch,
      if (record.images.isNotEmpty)
        'images': normalizeRecordImageNames(record.images),
    };
    if (record.ackAt != null) item['ackAt'] = _dayMillis(record.ackAt!);
    if (record.handledAt != null) {
      item['handledAt'] = _dayMillis(record.handledAt!);
    }
    await commit((db) {
      _requireCategory(record.categoryId);
      mutableListOf(db, 'items').add(item);
    });
    return _toRecord(item);
  }

  @override
  Future<ExpiryRecord> update(ExpiryRecord record) => _updateItem(record, null);

  @override
  Future<ExpiryRecord> updateIfCurrent(
    ExpiryRecord record,
    ExpiryRecord expected,
  ) => _updateItem(record, expected);

  Future<ExpiryRecord> _updateItem(
    ExpiryRecord record,
    ExpiryRecord? expected,
  ) async {
    await ensureReady();
    if (!recordImagesWritable(record.images)) {
      throw const ToolWriteException('记录图片最多三张，请重新选择。');
    }
    ensureReadable(_moduleKey);
    late Map<String, dynamic> item;
    await commit((db) {
      final list = mutableListOf(db, 'items');
      final index = list.indexWhere(
        (row) => row is Map && _strOf(row['id']) == record.id,
      );
      if (index < 0) {
        throw const ToolWriteException('这件物品已经不在了，修改没落上。');
      }
      final before = Map<String, dynamic>.from(list[index] as Map);
      if (expected != null && !_toRecord(before).sameVersion(expected)) {
        throw const ToolWriteException('物品已变更，请重新核对。');
      }
      // 历史记录可能保留孤立编号。切换提醒等无关操作允许保留原值，
      // 只有新增或改变归属才检查分类，不补建、不覆盖刚迁移的归属。
      if (_strOf(before['cat']) != record.categoryId) {
        _requireCategory(record.categoryId);
      }
      item = _updatedItem(before, record);
      list[index] = item;
    });
    return _toRecord(item);
  }

  Map<String, dynamic> _updatedItem(
    Map<String, dynamic> item,
    ExpiryRecord record,
  ) {
    // 从出队时的原始行计算到期日，保留未知字段和提醒状态。
    final dateBefore = effectiveExpiryDate(_toRecord(item));
    item
      ..['name'] = record.name
      ..['cat'] = record.categoryId
      ..['prod'] = record.productionDate ?? ''
      ..['shelfVal'] = record.shelfLifeValue ?? ''
      ..['shelfUnit'] = record.shelfLifeUnit ?? 'm'
      ..['openDate'] = record.openDate ?? ''
      ..['openVal'] = record.openLifeValue ?? ''
      ..['openUnit'] = record.openLifeUnit ?? 'm'
      ..['directExpiry'] = record.directExpiryDate ?? '';
    if (record.images.isEmpty) {
      item.remove('images');
    } else {
      item['images'] = normalizeRecordImageNames(record.images);
    }
    if (record.ackAt != null) {
      item['ackAt'] = _dayMillis(record.ackAt!);
    } else {
      item.remove('ackAt');
    }
    if (record.handledAt != null) {
      item['handledAt'] = _dayMillis(record.handledAt!);
    } else {
      item.remove('handledAt');
    }
    // ⚠️ **PRD §7.4「到期日变了 → 提醒档位与状态都要重走」**：有效到期日真的
    //   变了（两边都非 null 且不等）→ **就地撤位**：档位去重位 `alerted` 与
    //   `ackAt` / `handledAt` 一并清掉。覆盖**两条** update 入口（对话工具与
    //   数据中心表单都经本方法），不依赖调用方记得先清。
    //   ⚠️ 编辑成「日期无效」（新值为 null）**不撤位**：与工具层既有判据同形
    //      （`dateBefore != null && dateAfter != null`），避免清空组时误清。
    final dateAfter = effectiveExpiryDate(record);
    if (dateBefore != null && dateAfter != null && dateBefore != dateAfter) {
      item.remove('alerted');
      item.remove('ackAt');
      item.remove('handledAt');
    }
    return item;
  }

  @override
  Future<bool> remove(String id) async {
    await ensureReady();
    var removed = false;
    await commit((db) {
      final list = mutableListOf(db, 'items');
      for (var i = list.length - 1; i >= 0; i--) {
        final item = list[i];
        if (item is Map && _strOf(item['id']) == id) {
          list.removeAt(i);
          removed = true;
        }
      }
    });
    return removed;
  }

  @override
  Future<List<ExpiryCategory>> categories() async {
    await ensureReady();
    final out = <ExpiryCategory>[];
    for (final raw in listOf('categories')) {
      out.add(ExpiryCategory(id: _strOf(raw['id']), name: _strOf(raw['name'])));
    }
    return out;
  }

  @override
  Future<ExpiryCategory> addCategory(String name) async {
    await ensureReady();
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > 10) {
      throw const ToolWriteException('分类名要是 1 到 10 个字。');
    }
    late ExpiryCategory created;
    await commit((db) {
      final list = mutableListOf(db, 'categories');
      final names = _categoryNames();
      if (names.containsValue(trimmed)) {
        throw const ToolWriteException('已经有同名的分类了。');
      }
      // 不用列表长度派号，删除后再新增也不能复用旧表单持有的编号。
      String id;
      do {
        id = 'c_tool_${coreNow().microsecondsSinceEpoch}_${++_categorySeq}';
      } while (names.containsKey(id));
      created = ExpiryCategory(id: id, name: trimmed);
      list.add(<String, dynamic>{
        'id': created.id,
        'name': created.name,
        'def': false,
        'order': list.length + 1,
      });
    });
    return created;
  }

  @override
  Future<ExpiryCategory> renameCategory(String id, String name) async {
    await ensureReady();
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > 10) {
      throw const ToolWriteException('分类名要是 1 到 10 个字。');
    }
    await commit((db) {
      final list = mutableListOf(db, 'categories');
      final names = _categoryNames()..remove(id);
      if (names.containsValue(trimmed)) {
        throw const ToolWriteException('已经有同名的分类了。');
      }
      for (var i = 0; i < list.length; i++) {
        final raw = list[i];
        if (raw is Map && _strOf(raw['id']) == id) {
          list[i] = <String, dynamic>{
            ...Map<String, dynamic>.from(raw),
            'name': trimmed,
          };
          return;
        }
      }
      throw const ToolWriteException('这个分类已经不在了。');
    });
    return ExpiryCategory(id: id, name: trimmed);
  }

  @override
  Future<bool> removeCategory(String id) async {
    await ensureReady();
    var removed = false;
    await commit((db) {
      final check = coreCanDeleteCategory(id);
      if (check['ok'] != true) {
        throw ToolWriteException(_strOf(check['reason']));
      }
      final list = mutableListOf(db, 'categories');
      for (var i = list.length - 1; i >= 0; i--) {
        final raw = list[i];
        if (raw is Map && _strOf(raw['id']) == id) {
          list.removeAt(i);
          removed = true;
        }
      }
    });
    return removed;
  }

  /// 分类删除与全部物品迁移在同一次提交中完成，写入前复核用户看到的范围。
  @override
  Future<CommandOutcome> deleteCategoryAtomic(
    String categoryId, {
    String? moveToCategoryId,
    String? expectedScope,
  }) async {
    await ensureReady();
    ensureReadable(_moduleKey);
    if (categoryId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    if (coreCategoryIsDefault(categoryId)) {
      throw const ToolWriteException('默认分类不可删除');
    }
    if (moveToCategoryId == categoryId || moveToCategoryId == '') {
      return CommandOutcome.failOf(CommandOutcome.reasonInvalidInput);
    }
    final names = _categoryNames();
    if (!names.containsKey(categoryId) ||
        moveToCategoryId != null && !names.containsKey(moveToCategoryId)) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    if (moveToCategoryId == null &&
        listOf('items').any((item) => item['cat'] == categoryId)) {
      return CommandOutcome.failOf(CommandOutcome.reasonInvalidInput);
    }
    var cleared = 0;
    await commit((db) {
      final items = mutableListOf(db, 'items');
      final current = _categoryNames();
      final affected = [
        for (var i = 0; i < items.length; i++)
          if (items[i] is Map && items[i]['cat'] == categoryId) i,
      ];
      if (affected.isNotEmpty && moveToCategoryId == null) {
        throw const ToolWriteException('分类下已有物品，请重新选择迁入分类。');
      }
      if (coreCategoryIsDefault(categoryId) ||
          current[categoryId] != names[categoryId] ||
          current[moveToCategoryId] != names[moveToCategoryId] ||
          expectedScope != null &&
              expectedScope !=
                  categoryDeletionScope(
                    categoryId: categoryId,
                    name: current[categoryId]!,
                    moveToCategoryId: moveToCategoryId,
                    moveToName: current[moveToCategoryId],
                    itemIds: affected.map((i) => _strOf(items[i]['id'])),
                  )) {
        throw const ToolWriteException('分类或物品已变化，请重新确认。');
      }
      for (final i in affected) {
        final raw = items[i] as Map;
        // 只改归类字段，其余（名称 / 期限 / ackAt / handledAt …）原样保留。
        items[i] = <String, dynamic>{
          ...Map<String, dynamic>.from(raw),
          'cat': moveToCategoryId!,
        };
        cleared += 1;
      }
      final categories = mutableListOf(db, 'categories');
      for (var i = categories.length - 1; i >= 0; i--) {
        final raw = categories[i];
        if (raw is Map && _strOf(raw['id']) == categoryId) {
          categories.removeAt(i);
        }
      }
    });
    return CommandOutcome.okOf(<String, Object>{'clearedCount': cleared});
  }

  @override
  Future<ExpiryCounts> stats({String? categoryId}) async {
    await ensureReady();
    // ⚠️ **批 6 / client-notify-b6 · D-B6-01**：读不出来 → 如实抛（**不伪装为 0**）。
    ensureReadable(_moduleKey);
    final today = coreToday();
    final threshold = _threshold;
    var expired = 0;
    var expiring = 0;
    var managed = 0;
    var invalid = 0;
    for (final record in _records()) {
      if (record.handledAt != null) continue;
      if (categoryId != null && record.categoryId != categoryId) continue;
      switch (statusOf(record, today, threshold)) {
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

  /// 临期阈值（**取主信封的设置**；缺省 7）。
  int get _threshold {
    final raw = getDB()?['threshold'];
    return raw is num ? raw.toInt() : 7;
  }

  /// 新物品 id（`it_` + 毫秒 + 自增序号；**同毫秒不撞号**）。
  static String _newItemId() {
    _itemSeq += 1;
    return 'it_${coreNow().millisecondsSinceEpoch}_$_itemSeq';
  }

  static int _categorySeq = 0;

  void _requireCategory(String id) {
    if (id.isNotEmpty && !coreCategoryExists(id)) {
      throw const ToolWriteException('所选分类已不存在，请重新选择分类。');
    }
  }

  // 仅在本次遍历中复用分类，重名 id 仍取首条，下一次读取反映分类修改。
  Iterable<ExpiryRecord> _records() {
    final names = _categoryNames();
    return listOf('items').map((item) => _toRecord(item, names));
  }

  Map<String, String> _categoryNames() {
    final names = <String, String>{};
    for (final raw in listOf('categories')) {
      names[_strOf(raw['id'])] ??= _strOf(raw['name']);
    }
    return names;
  }

  /// L1 物品 → 工具层模型。
  ExpiryRecord _toRecord(
    Map<String, dynamic> item, [
    Map<String, String>? names,
  ]) {
    final categoryId = _strOf(item['cat']);
    return ExpiryRecord(
      id: _strOf(item['id']),
      name: _strOf(item['name']),
      categoryId: categoryId,
      categoryName: (names ?? _categoryNames())[categoryId] ?? '未分类',
      productionDate: _emptyToNull(_strOf(item['prod'])),
      shelfLifeValue: _numToInt(item['shelfVal']),
      shelfLifeUnit: _emptyToNull(_strOf(item['shelfUnit'])),
      openDate: _emptyToNull(_strOf(item['openDate'])),
      openLifeValue: _numToInt(item['openVal']),
      openLifeUnit: _emptyToNull(_strOf(item['openUnit'])),
      directExpiryDate: _emptyToNull(_strOf(item['directExpiry'])),
      ackAt: _dayOf(item['ackAt']),
      handledAt: _dayOf(item['handledAt']),
      createdAt: _dayOf(item['createdAt']) ?? '',
      images: normalizeRecordImageNames(item['images']),
    );
  }
}

/// 空串 → null。
String? _emptyToNull(String value) => value.isEmpty ? null : value;

/// 数值 → 整数（脏值 → null）。
int? _numToInt(Object? value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) {
    final text = value.trim();
    if (text.isEmpty) return null;
    return int.tryParse(text) ?? double.tryParse(text)?.toInt();
  }
  return null;
}

// ============================================================================
// 待办（独立键 · 待办信封）
// ============================================================================

/// 真实待办仓储（落 `TodoStore` 的待办信封；**独立键**）。
class PersistedTodoRepository extends PersistedRepositoryBase
    implements TodoRepository {
  /// 构造仓储。
  PersistedTodoRepository({required super.session});

  /// todo 权威命令层（批 9 §2.4：add/update 走命令层 = 与数据中心表单同源）。
  late final TodoCommands commands = TodoCommands(storage.todoStore);

  /// 「完成时生成的下一条」id 记录（**撤销完成要一并回滚**）。
  final Map<String, String> _generatedBy = <String, String>{};

  @override
  Future<List<TodoRecord>> list({String? scope, String? keyword}) async {
    await ensureReady();
    final tasks = await _readTasks();
    final today = _todayIso();
    final out = <TodoRecord>[];
    for (final task in tasks) {
      final record = _toRecord(task);
      if (keyword != null &&
          keyword.isNotEmpty &&
          !record.title.contains(keyword)) {
        continue;
      }
      if (!todoInScope(record, scope, today)) continue;
      out.add(record);
    }
    out.sort((TodoRecord a, TodoRecord b) {
      final aDue = a.dueDate ?? '9999-12-31';
      final bDue = b.dueDate ?? '9999-12-31';
      final byDue = aDue.compareTo(bDue);
      if (byDue != 0) return byDue;
      return b.createdAt.compareTo(a.createdAt);
    });
    return out;
  }

  @override
  Future<TodoRecord?> find(String id) async {
    await ensureReady();
    for (final task in await _readTasks()) {
      if (_strOf(task['id']) == id) return _toRecord(task);
    }
    return null;
  }

  @override
  Future<TodoRecord> add(TodoRecord record) async {
    await ensureReady();
    // ⚠️ 批 9 §2.4「两入口同源」：新增走**命令层**（v2 时刻 / 提醒字段随
    //   同一份校验落库；S3 数据中心表单消费同一命令）。
    final outcome = await commands.add(
      title: record.title,
      dueISO: record.dueDate ?? '',
      repeat: record.repeat ?? '',
      note: record.note,
      source: _sourceName(record.source),
      dueTime: record.dueTime,
      reminder: record.reminder,
      // ⚠️ PA-1A · 工单漏项（经主会话授权补入）：预估时长随新增转发到命令层
      //   （范围 / 步进校验在命令层，这里**不截断、不钳制**）。
      estimatedMinutes: record.estimatedMinutes,
      images: record.images,
    );
    if (!outcome.ok) {
      throw ToolWriteException('待办没能写进去（${outcome.reason}）。');
    }
    final task = (outcome.data! as Map<String, dynamic>)['task']! as TodoTask;
    return _toRecord(task);
  }

  @override
  Future<TodoRecord> update(TodoRecord record) async {
    await ensureReady();
    final tasks = await _readTasks();
    final current = _findTask(tasks, record.id);
    if (current == null) {
      throw const ToolWriteException('这条待办已经不在了，修改没落上。');
    }
    // ⚠️ deadlineRevision 只在「显式改 dueDate / dueTime」时由命令层 +1
    //   （PRO-AC-49：相同截止的普通编辑不新增次数）。
    final patch = <String, dynamic>{
      'title': record.title,
      'dueISO': record.dueDate ?? '',
      'repeat': record.repeat ?? '',
      'note': record.note,
      if (record.dueTime != current['dueTime']) 'dueTime': record.dueTime,
      if (_reminderChanged(current['reminder'], record.reminder))
        'reminder': record.reminder,
      // ⚠️ PA-1A · 工单漏项（经主会话授权补入）：只在真的变了才进 patch
      //   （比较基准 = 读侧归一化口径）；显式 null = 清空为未填，非法值交
      //   命令层整次拒绝——这里**不预先截断、不钳制**。
      if (record.estimatedMinutes !=
          todoNormalizeEstimatedMinutes(current['estimatedMinutes']))
        'estimatedMinutes': record.estimatedMinutes,
      if (record.images.toString() !=
          normalizeRecordImageNames(current['images']).toString())
        'images': record.images,
    };
    final outcome = await commands.edit(record.id, patch);
    if (!outcome.ok) {
      final code = outcome.reason;
      if (code == CommandOutcome.reasonNotFound) {
        throw const ToolWriteException('这条待办已经不在了，修改没落上。');
      }
      throw ToolWriteException('待办没能改上（$code）。');
    }
    final task = (outcome.data! as Map<String, dynamic>)['task']! as TodoTask;
    return _toRecord(task);
  }

  /// 提醒配置是否变化（null 与 null = 没变；形状以命令层归一化为准）。
  static bool _reminderChanged(Object? before, Map<String, dynamic>? after) {
    final beforeNorm = before == null ? null : todoNormalizeReminder(before);
    if (beforeNorm == null && after == null) return false;
    if (beforeNorm == null || after == null) return true;
    return beforeNorm.toString() != after.toString();
  }

  @override
  Future<TodoRecord?> complete(String id) async {
    await ensureReady();
    Map<String, dynamic>? generated;
    String? rejected;
    final result = await storage.todoStore.mutate((List<TodoTask> tasks) {
      // ⚠️ **队列纪律（批 10 收尾 · 发现自 S10-3）**：**读权威读数 → 算 next**
      //   必须整体发生在**出队时**（queue.dart 纪律②「任务出队时才基于当时
      //   状态计算下一状态」）。旧写法在 mutate **之外**读盘、再把整包 next
      //   写回 → 「A 队列外读之后、写回之前 B 插入一次写」时 B 的写被覆盖
      //   （丢更新）。今日 / 时钟也在队列内取（跨零点不裂）。
      final today = _todayIso();
      final now = coreNow().millisecondsSinceEpoch;
      final outcome = todoCompleteTask(tasks, id, today, now);
      if (outcome['ok'] != true) {
        rejected = _strOf(outcome['err']);
        return null;
      }
      final next = List<TodoTask>.from(outcome['tasks'] as List<TodoTask>);
      // ⚠️ **PA-2A：完成清零顺延计数**（设计第二章 §3.4 / §9 A8）——三条
      //   完成入口同源（命令层 `TodoCommands.complete` / 本仓储 / 通知旁路
      //   `TodoCompleteTransaction`），写法与清零范围保持一致：只清**被完成
      //   的这一条**；下一期（生成或复用）的计数归它自己，不动。
      final completedIdx = next.indexWhere(
        (TodoTask t) => _strOf(t['id']) == id,
      );
      if (completedIdx >= 0) {
        next[completedIdx]['postponeCount'] = 0;
      }
      final spawned = outcome['generated'];
      if (spawned is Map) {
        final gid = _strOf(spawned['id']);
        final gidx = gid.isEmpty
            ? -1
            : next.indexWhere((TodoTask t) => _strOf(t['id']) == gid);
        if (gidx >= 0) {
          // ⚠️ **AD-031**：下一期**原样继承父代提醒配置**（父代 null → 子代
          //   null，不另配默认；与「迁移不赋予新提醒资格」AD-029② 一致）。
          //   core_logic 的 spawn 不复制该字段 → 在**落库点**补齐（命令层
          //   `TodoCommands.complete` 同一修法；本仓储是**另一条入口**，
          //   数据中心 / 通知走命令层，聊天工具走本层）。
          final migrated =
              todoMigrateTaskToV2(next[gidx]) ??
              Map<String, dynamic>.from(next[gidx]);
          final parentIdx = next.indexWhere(
            (TodoTask t) => _strOf(t['id']) == id,
          );
          migrated['reminder'] = parentIdx < 0
              ? null
              : todoNormalizeReminder(next[parentIdx]['reminder']);
          next[gidx] = migrated;
          generated = migrated;
        } else {
          // ⚠️ 防御分支：spawn 的条目不在返回列表里（形状异常）→ 仍把生成结果
          //   交回调用方（旧契约：生成了就返回它，不谎报「没生成」）。
          generated = Map<String, dynamic>.from(spawned);
        }
      }
      return next;
    });
    if (result['ok'] != true) {
      // 队列内读不出来 → 如实抛（不伪装成「这条待办不在了」）。
      if (rejected == null && _strOf(result['reason']) == 'readFailed') {
        throw await _readFailedException();
      }
      if (rejected == 'already_done') return null;
      if (rejected != null) {
        throw const ToolWriteException('这条待办已经不在了。');
      }
      throw ToolWriteException('待办没能写进去（${_strOf(result['reason'])}）。');
    }
    final created = generated;
    if (created == null) return null;
    _generatedBy[id] = _strOf(created['id']);
    return _toRecord(created);
  }

  @override
  Future<bool> undo(String id) async {
    await ensureReady();
    var rejected = false;
    final result = await storage.todoStore.mutate((List<TodoTask> tasks) {
      // ⚠️ **队列纪律（同上）**：定位 / 反查下一期 / 算 next 全在**出队时**做。
      final current = _findTask(tasks, id);
      if (current == null || current['done'] != true) {
        rejected = true;
        return null;
      }
      final generatedId = _generatedBy[id] ?? _findGeneratedId(tasks, current);
      final outcome = todoUndoComplete(tasks, id, generatedId);
      if (outcome['ok'] != true) {
        rejected = true;
        return null;
      }
      return List<TodoTask>.from(outcome['tasks'] as List<TodoTask>);
    });
    if (result['ok'] != true) {
      if (rejected) return false;
      if (_strOf(result['reason']) == 'readFailed') {
        throw await _readFailedException();
      }
      throw ToolWriteException('待办没能写进去（${_strOf(result['reason'])}）。');
    }
    // ⚠️ 只有**真写成功**才丢弃「下一期 id」记录（写失败保留，便于下次重试反查）。
    _generatedBy.remove(id);
    return true;
  }

  @override
  Future<int> clearCompleted() async {
    await ensureReady();
    var removed = 0;
    var rejected = false;
    final result = await storage.todoStore.mutate((List<TodoTask> tasks) {
      // ⚠️ **队列纪律（同上）**：清空条数从**队列内权威读数**统计（旧写法在
      //   队列外读完再整包写回 → 可覆盖在途新增）。
      final before = tasks.length;
      final next = todoClearDone(tasks);
      removed = before - next.length;
      if (removed == 0) {
        rejected = true; // 没有已完成 = 合法空态（不写盘）
        return null;
      }
      return next;
    });
    if (result['ok'] != true) {
      if (rejected) return 0;
      if (_strOf(result['reason']) == 'readFailed') {
        throw await _readFailedException();
      }
      throw ToolWriteException('待办没能写进去（${_strOf(result['reason'])}）。');
    }
    return removed;
  }

  /// 队列内读失败 → 构造**带具体状态**的 [ToolReadException]（调用方 `throw`）。
  ///
  /// ⚠️ `mutate` 在读失败时**不进 fn、不写盘**，外层只拿得到
  ///   `reason = readFailed`；这里再读一次只为复用 [_readTasks] 的同一句
  ///   带状态文案（读已恢复 → 兜底仍按读失败报，不伪装成功）。
  Future<ToolReadException> _readFailedException() async {
    try {
      await _readTasks();
    } on ToolReadException catch (error) {
      return error;
    }
    return const ToolReadException('待办数据读不出来。');
  }

  /// 读待办（**读不出来 → 如实报错**，不伪装成「没有待办」）。
  Future<List<TodoTask>> _readTasks() async {
    final res = await storage.todoStore.loadState();
    if (TodoStore.isReadError(res.state)) {
      throw ToolReadException('待办数据读不出来（${res.state}）。');
    }
    return res.tasks;
  }

  /// 找一条任务。
  TodoTask? _findTask(List<TodoTask> tasks, String id) {
    for (final task in tasks) {
      if (_strOf(task['id']) == id) return task;
    }
    return null;
  }

  /// 「完成时生成的下一条」id（**重启后按规则反查**）。
  ///
  /// ⚠️ 重复任务的下一条由 `todoSpawnRepeatTask` 生成：**标题 / 备注同源、
  ///   来源 = `repeat`、到期日 = 原到期日顺推** → 可**确定性反查**。
  String? _findGeneratedId(List<TodoTask> tasks, TodoTask origin) {
    final due = todoNextDue(origin['dueISO'], origin['repeat'], _todayIso());
    if (due.isEmpty) return null;
    final title = _strOf(origin['title']);
    for (final task in tasks) {
      if (_strOf(task['id']) == _strOf(origin['id'])) continue;
      if (_strOf(task['source']) != 'repeat') continue;
      if (_strOf(task['title']) != title) continue;
      if (_strOf(task['dueISO']) != due) continue;
      if (task['done'] == true) continue;
      return _strOf(task['id']);
    }
    return null;
  }

  /// 设备本地今天（`YYYY-MM-DD`）。
  String _todayIso() {
    final now = coreToday();
    return '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }

  /// L1 任务 → 工具层模型。
  TodoRecord _toRecord(TodoTask task) {
    final repeat = _strOf(task['repeat']);
    final done = task['done'] == true;
    final reminder = task['reminder'];
    return TodoRecord(
      id: _strOf(task['id']),
      title: _strOf(task['title']),
      note: _strOf(task['note']),
      dueDate: _emptyToNull(_strOf(task['dueISO'])),
      repeat: repeat.isEmpty ? null : repeat,
      source: _sourceOf(task['source']),
      createdAt: todoToMillis(task['createdAt']),
      completedAt: done ? todoToMillis(task['doneAt']) : null,
      // ⚠️ 批 9 v2 字段（§2.2）：null = 仅日期任务 / 未配置提醒（迁移零追发）。
      dueTime: todoNormalizeDueTime(task['dueTime']),
      reminder: reminder is Map ? todoNormalizeReminder(reminder) : null,
      // ⚠️ PA-1A · 工单漏项（经主会话授权补入）：v3 预估时长读侧按既有口径
      //   收敛（非 int / 越界 / 非 5 步进 → null），**不判损坏、不丢条目**
      //   （与日程侧 `ScheduleStore._normEvent` 同一纪律）。
      estimatedMinutes: todoNormalizeEstimatedMinutes(task['estimatedMinutes']),
      images: normalizeRecordImageNames(task['images']),
    );
  }
}

// ============================================================================
// 体重
// ============================================================================

/// 真实体重仓储（记录落主信封的 `weights`；设置落 `weightSettings`）。
class PersistedWeightRepository extends PersistedRepositoryBase
    implements WeightRepository, CheckedWeightRepository {
  /// 构造仓储。
  PersistedWeightRepository({required super.session});

  /// **模块键**（读盘守卫用；与信封里的列表键同名 · D-B6-01）。
  static const String _moduleKey = 'weights';

  /// 体重设置里**没有**的小数位精度（**不新增信封字段**；固定 1 位）。
  static const int defaultPrecision = 1;

  /// 体重记录 id 的自增序号（同毫秒不撞号）。
  static int _weightIdSeq = 0;

  /// 新体重记录 id（`wt_` + 毫秒 + 自增序号；与物品的 `it_…` 同一套）。
  ///
  /// ⚠️ 2026-12-08 真机走查抓出的真实缺陷：`weightMakeRecord` 与 L1 一样**不生成 id**，
  ///   内存仓库自己补了 `W1`，持久化仓库却把空 id 原样存下并返回——卡上的「查看 /
  ///   修改 / 删除」和对话卡的快捷操作全都指向空 id（真机上删除会落到别的记录）。
  static String _newWeightId() {
    _weightIdSeq += 1;
    return 'wt_${coreNow().millisecondsSinceEpoch}_$_weightIdSeq';
  }

  @override
  Future<List<WeightEntry>> list({
    String? dateKey,
    String? fromDate,
    String? toDate,
  }) async {
    await ensureReady();
    // ⚠️ **批 6 / client-notify-b6 · D-B6-01**：读不出来 → 如实抛（不伪装 0 条）。
    ensureReadable(_moduleKey);
    // 日期、创建时刻、编号均倒序，与趋势的时间正序互为逆序。
    // 老数据回填：历史记录可能带着空 id（见 [_newWeightId] 的说明）。要在**库里的原对象**上补，
    // `listOf` 返回的是副本，改副本写不回盘；补完落一次盘，列表行的编辑 / 删除才有稳定目标。
    // 回填写不进去不挡读（本次会话内存里 id 已可用，下次启动会再补一次）。
    final liveDb = getDB();
    var backfilled = false;
    if (liveDb != null) {
      for (final item in mutableListOf(liveDb, 'weights')) {
        if (item is Map && _strOf(item['id']).isEmpty) {
          item['id'] = _newWeightId();
          backfilled = true;
        }
      }
    }
    if (backfilled) {
      try {
        await commit((db) {});
      } on Object {
        // 落盘失败：不挡读。
      }
    }
    final raw = listOf('weights');
    raw.sort((Map<String, dynamic> a, Map<String, dynamic> b) {
      final byDate = _strOf(b['date']).compareTo(_strOf(a['date']));
      if (byDate != 0) return byDate;
      final time = _intOf(b['createdAt']).compareTo(_intOf(a['createdAt']));
      return time != 0 ? time : _strOf(b['id']).compareTo(_strOf(a['id']));
    });
    final out = <WeightEntry>[];
    for (final item in raw) {
      final entry = _toRecord(item);
      if (dateKey != null && entry.dateKey != dateKey) continue;
      if (fromDate != null && entry.dateKey.compareTo(fromDate) < 0) continue;
      if (toDate != null && entry.dateKey.compareTo(toDate) > 0) continue;
      out.add(entry);
    }
    return out;
  }

  @override
  Future<WeightEntry?> find(String id) async {
    await ensureReady();
    // ⚠️ **批 6 / client-notify-b6 · D-B6-01**：读不出来 → 如实抛。
    ensureReadable(_moduleKey);
    for (final raw in listOf('weights')) {
      if (_strOf(raw['id']) == id) return _toRecord(raw);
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
    await ensureReady();
    final made = weightMakeRecord(<String, dynamic>{
      if (entry.id.isNotEmpty) 'id': entry.id,
      'text': _gramsText(entry.grams, entry.unit),
      'unit': entry.unit,
      'date': entry.dateKey,
      'today': _todayIso(),
      'note': entry.note,
      'source': _sourceName(entry.source),
      'createdAt': coreNow().millisecondsSinceEpoch,
    });
    if (made['ok'] != true) {
      throw ToolWriteException(_weightError(_strOf(made['code'])));
    }
    final record = Map<String, dynamic>.from(made['record'] as Map);
    // ⚠️ 以工具层给定的**整数克**为准（L1 的换算只用于校验）。
    record['weightG'] = entry.grams;
    record['unit'] = entry.unit;
    // 新记录必须有 id：调用方（对话工具 / 数据中心表单）传的都是空 id，L1 层不生成。
    if (_strOf(record['id']).isEmpty) record['id'] = _newWeightId();
    await commit((db) {
      mutableListOf(db, 'weights').add(record);
    });
    return _toRecord(record);
  }

  @override
  Future<WeightEntry> update(WeightEntry entry) async {
    await ensureReady();
    final current = await find(entry.id);
    if (current == null) {
      throw const ToolWriteException('这条体重记录已经不在了，修改没落上。');
    }
    final raw = <String, dynamic>{};
    for (final item in listOf('weights')) {
      if (_strOf(item['id']) == entry.id) {
        raw.addAll(item);
        break;
      }
    }
    final edited = weightEditRecord(raw, <String, dynamic>{
      'text': _gramsText(entry.grams, entry.unit),
      'unit': entry.unit,
      'date': entry.dateKey,
      'note': entry.note,
    });
    if (edited['ok'] != true) {
      throw ToolWriteException(_weightError(_strOf(edited['code'])));
    }
    final record = Map<String, dynamic>.from(edited['record'] as Map);
    record['weightG'] = entry.grams;
    record['unit'] = entry.unit;
    await commit((db) {
      final list = mutableListOf(db, 'weights');
      for (var i = 0; i < list.length; i++) {
        final item = list[i];
        if (item is Map && _strOf(item['id']) == entry.id) {
          list[i] = record;
          return;
        }
      }
    });
    return _toRecord(record);
  }

  @override
  Future<bool> remove(String id) => _removeWeight(id, null);

  @override
  Future<bool> removePeak(String id, WeightPeak expected) =>
      _removeWeight(id, expected);

  Future<bool> _removeWeight(String id, WeightPeak? expected) async {
    await ensureReady();
    ensureReadable(_moduleKey);
    var removed = false;
    await commit((db) {
      final list = mutableListOf(db, 'weights');
      expected?.verify(
        list.whereType<Map<Object?, Object?>>().map(
          (e) => _toRecord(Map<String, dynamic>.from(e)),
        ),
        id,
      );
      for (var i = list.length - 1; i >= 0; i--) {
        final item = list[i];
        if (item is Map && _strOf(item['id']) == id) {
          list.removeAt(i);
          removed = true;
        }
      }
    });
    return removed;
  }

  @override
  Future<WeightProfile> profile() async {
    await ensureReady();
    final raw = getDB()?['weightSettings'];
    final settings = weightNormSettings(raw);
    final height = settings['heightCm'];
    final target = settings['targetWeightG'];
    final targetDate = _strOf(settings['targetDate']);
    return WeightProfile(
      unit: _strOf(settings['unit']),
      precision: defaultPrecision,
      heightCm: height is num ? height.toDouble() : null,
      targetWeightKg: target is num ? target.toDouble() / 1000 : null,
      targetDate: targetDate.isEmpty ? null : targetDate,
    );
  }

  @override
  Future<WeightProfile> saveProfile(WeightProfile profile) async {
    await ensureReady();
    final settings = weightNormSettings(<String, dynamic>{
      'unit': profile.unit,
      'heightCm': profile.heightCm,
      'targetWeightG': profile.targetWeightKg == null
          ? null
          : (profile.targetWeightKg! * 1000).round(),
      'targetDate': profile.targetDate ?? '',
      'onboarded': true,
    });
    await commit((db) {
      db['weightSettings'] = settings;
    });
    return profile;
  }

  /// L1 记录 → 工具层模型。
  WeightEntry _toRecord(Map<String, dynamic> raw) {
    return WeightEntry(
      id: _strOf(raw['id']),
      grams: _intOf(raw['weightG']),
      createdAt: _intOf(raw['createdAt']),
      dateKey: _strOf(raw['date']),
      note: _strOf(raw['note']),
      unit: _strOf(raw['unit']).isEmpty ? 'kg' : _strOf(raw['unit']),
      source: _sourceOf(raw['source']),
      edited: _boolOf(raw['edited']),
    );
  }

  /// 整数克 → 该录入单位下的数值文本（给 L1 校验用）。
  String _gramsText(int grams, String unit) {
    final value = weightFromGrams(grams, unit);
    if (value == null) return grams.toString();
    return value.toString();
  }

  /// 设备本地今天（`YYYY-MM-DD`）。
  String _todayIso() {
    final now = coreToday();
    return '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }
}

/// 真实睡眠仓储（记录落独立键 `sleep`；经 [SleepStore] 的串行写队列）。
///
/// ⚠️ 校验走 core_logic/sleep 纯函数（与工具层 / 表单同源）；读失败 → 如实抛
///   [ToolReadException]（不伪装空库，与体重仓储同口径）。
class PersistedSleepRepository extends PersistedRepositoryBase
    implements SleepRepository {
  /// 构造仓储。
  PersistedSleepRepository({required super.session});

  /// 睡眠记录 id 的自增序号（同毫秒不撞号）。
  static int _sleepIdSeq = 0;

  /// 新睡眠记录 id（`sl_` + 毫秒 + 自增序号）。
  static String _newSleepId() {
    _sleepIdSeq += 1;
    return 'sl_${coreNow().millisecondsSinceEpoch}_$_sleepIdSeq';
  }

  /// 设备本地今天（`YYYY-MM-DD`）。
  String _todayIso() {
    final now = coreToday();
    return '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }

  SleepEntry _toEntry(SleepRecord record) => SleepEntry(
    id: record.id,
    dateKey: record.date,
    bedtime: record.bedtime,
    wakeTime: record.wakeTime,
    minutes: record.minutes,
    deviceTiming: record.deviceTiming,
    note: record.note,
    source: record.id.startsWith('hc_')
        ? RecordSource.device
        : _sourceOf(record.source),
    edited: record.edited,
    createdAt: record.createdAt,
  );

  Future<List<SleepRecord>> _readAll() async {
    await ensureReady();
    final state = await storage.sleepStore.loadState();
    if (SleepStore.isReadError(state.state)) {
      throw const ToolReadException('睡眠数据读不出来（存储可能损坏）。');
    }
    return state.records;
  }

  @override
  Future<List<SleepEntry>> list({
    String? dateKey,
    String? fromDate,
    String? toDate,
  }) async {
    final records = await _readAll();
    final rows = sleep_fn.sleepListOrder(<Map<String, dynamic>>[
      for (final r in records) r.toMap(),
    ]);
    final out = <SleepEntry>[];
    for (final row in rows) {
      final entry = _toEntry(
        SleepRecord.fromMap(Map<String, dynamic>.from(row)),
      );
      if (dateKey != null && entry.dateKey != dateKey) continue;
      if (fromDate != null && entry.dateKey.compareTo(fromDate) < 0) continue;
      if (toDate != null && entry.dateKey.compareTo(toDate) > 0) continue;
      out.add(entry);
    }
    return out;
  }

  @override
  Future<SleepEntry?> find(String id) async {
    final records = await _readAll();
    for (final record in records) {
      if (record.id == id) return _toEntry(record);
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
    await ensureReady();
    final made = sleep_fn.sleepMakeRecord(<String, dynamic>{
      'date': entry.dateKey,
      'bedtime': entry.bedtime,
      'wakeTime': entry.wakeTime,
      'note': entry.note,
      'source': _sourceName(entry.source),
      'today': _todayIso(),
      'createdAt': coreNow().millisecondsSinceEpoch,
    });
    if (made['ok'] != true) {
      throw ToolWriteException(_sleepError(_strOf(made['code'])));
    }
    final recordMap = Map<String, dynamic>.from(made['record'] as Map);
    final id = entry.id.isEmpty ? _newSleepId() : entry.id;
    recordMap['id'] = id;
    final record = SleepRecord.fromMap(recordMap);
    final result = await storage.sleepStore.mutate(
      (List<SleepRecord> records) => <SleepRecord>[...records, record],
    );
    if (result['ok'] != true) {
      throw const ToolWriteException('睡眠记录没能写进去，可以再试一次。');
    }
    return _toEntry(record);
  }

  @override
  Future<SleepEntry> update(SleepEntry entry) async {
    await ensureReady();
    final date = sleep_fn.sleepValidateDate(entry.dateKey, _todayIso());
    final note = sleep_fn.sleepValidateNote(entry.note);
    for (final check in [date, note]) {
      if (check['ok'] != true) {
        throw ToolWriteException(_sleepError(_strOf(check['code'])));
      }
    }
    late SleepRecord record;
    String? validationError;
    final result = await storage.sleepStore.mutate((List<SleepRecord> records) {
      final index = records.indexWhere((r) => r.id == entry.id);
      if (index < 0) return null;
      final edited = sleep_fn.sleepEditRecord(records[index].toMap(), {
        'date': entry.dateKey,
        'bedtime': entry.bedtime,
        'wakeTime': entry.wakeTime,
        'note': entry.note,
      });
      if (edited['ok'] != true) {
        validationError = _sleepError(_strOf(edited['code']));
        return null;
      }
      record = SleepRecord.fromMap(edited['record'] as Map<String, dynamic>);
      return <SleepRecord>[
        ...records.sublist(0, index),
        record,
        ...records.sublist(index + 1),
      ];
    });
    if (result['ok'] != true) {
      if (validationError != null) throw ToolWriteException(validationError!);
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        throw const ToolWriteException('这条睡眠记录已经不在了，修改没落上。');
      }
      throw const ToolWriteException('睡眠记录没能写进去，可以再试一次。');
    }
    return _toEntry(record);
  }

  @override
  Future<bool> remove(String id) async {
    await ensureReady();
    var removed = false;
    final result = await storage.sleepStore.mutate((List<SleepRecord> records) {
      if (!records.any((r) => r.id == id)) return null;
      removed = true;
      return records.where((r) => r.id != id).toList();
    });
    if (result['ok'] != true) return false;
    return removed;
  }
}

/// 睡眠错误码 → 中文原因（**如实说明，不猜**）。
String _sleepError(String code) {
  switch (code) {
    case 'E_SLEEP_TIME':
      return '时刻写法不对，要 HH:mm 这样的 24 小时制时刻。';
    case 'E_SLEEP_DURATION':
      return '睡眠时长要在 30 分钟到 16 小时之间。';
    case 'E_SLEEP_DATE':
      return '日期写法不对，要 YYYY-MM-DD 这样的真实日期。';
    case 'E_SLEEP_FUTURE':
      return '不能记录未来的睡眠。';
    case 'E_SLEEP_NOTE':
      return '备注太长了。';
    default:
      return '这条睡眠记录没通过校验。';
  }
}

/// L1 体重错误码 → 中文原因（**如实说明，不猜**）。
String _weightError(String code) {
  switch (code) {
    case 'E_WT_DATE':
      return '日期不合法。';
    case 'E_WT_FUTURE':
      return '不能记未来的日期。';
    case 'E_WT_RANGE':
      return '这个体重超出可记录的范围。';
    case 'E_WT_NOTE':
      return '备注太长了。';
    case 'E_WT_UNIT':
      return '单位不对。';
    case 'E_WT_EMPTY':
    case 'E_WT_CHARS':
      return '体重得写成一个数字。';
    default:
      return '这条体重记录没通过校验。';
  }
}

// ============================================================================
// 组装
// ============================================================================

/// 组装**真实**的工具层依赖包（**落库经 `StorageService`**）。
///
/// ⚠️ **kit 走 L1**（`core_logic/kit/`）→ 换算表 / BMI / 金融 / 文本族的数学
///   与数据表**不另造第二套**（与金样本同源）。
///
/// ⚠️ **临期阈值**：默认 7 天（expiry PRD §7.3）；落库的物品状态判定用的是
///   **主信封里的 `threshold`**（用户设置）——两处口径一致（设置默认也是 7）。
///
/// ⚠️ **每条笔记标签上限**（PA-0B-gap Q2）：默认 [kNoteMaxTags] 3；生产绑定
///   经 `chat_controller.dart` `toolServicesProvider` watch
///   `noteMaxTagsProvider` 注入用户设置值（对话链与界面链同一上限口径，
///   设计 2.4）。不随备份迁移（上限存轻偏好键，工单 §1.3）。
///
/// ⚠️ **每篇笔记修改记录保留条数**（F2）：默认 [kNoteHistoryDefaultLimit] 10；
///   同样经 `toolServicesProvider` watch `noteHistoryLimitProvider` 注入
///   （对话链与界面链同一裁剪口径）。
ToolServices buildPersistedToolServices({
  required StorageSession session,
  int expiryThresholdDays = 7,
  int noteMaxTags = kNoteMaxTags,
  int noteHistoryLimit = kNoteHistoryDefaultLimit,
  ScheduledTaskCommands? scheduledTaskCommands,
}) {
  final todoRepo = PersistedTodoRepository(session: session);
  return ToolServices(
    ledger: PersistedLedgerRepository(session: session),
    expiry: PersistedExpiryRepository(session: session),
    todo: todoRepo,
    weight: PersistedWeightRepository(session: session),
    sleep: PersistedSleepRepository(session: session),
    kit: const L1KitService(),
    expiryThresholdDays: expiryThresholdDays,
    noteMaxTags: noteMaxTags,
    // ⚠️ 批 9 §2.4：八域权威命令层接线（笔记 / 习惯 / 日程只经命令层；todo 的
    //   v2 时刻 / 提醒字段经命令层校验）。提醒重排钩子归 S4（命令层未注入
    //   ReminderPlanning → plan=none，业务写入不受影响）。
    todoCommands: todoRepo.commands,
    notesCommands: NotesCommands(
      session.service.notesStore,
      historyLimit: noteHistoryLimit,
    ),
    habitsCommands: HabitsCommands(session.service.habitsStore),
    scheduleCommands: ScheduleCommands(
      session.service.scheduleStore,
      todoCommands: todoRepo.commands,
    ),
    ledgerBudgetCommands: LedgerBudgetCommands(
      session.service.ledgerBudgetStore,
    ),
    // ⚠️ P1-C（PA-2B 步骤 7）：定时任务命令层**由调用方注入**——它要连带执行
    //   引擎（通知通道 `NotifyGateway` + 提醒设置 + 真实时区）一起接，那些
    //   依赖只有界面层的 provider 拿得到（见 `chat_controller.dart` 的
    //   `toolServicesProvider`）。不传 → 5 个定时任务工具如实失败，不伪装。
    scheduledTaskCommands: scheduledTaskCommands,
  );
}
