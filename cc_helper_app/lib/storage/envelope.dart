// ============================================================================
// C-1 · 六模块存储信封 Dart schema
// ----------------------------------------------------------------------------
// 冻结基线：docs/android/architecture/development-plan.md §3 C-1（2026-11-22-1）
// 本批（批 0）只落**签名级 stub**：字段名与版本口径照搬，不写实现。
//
// 【口径要点】
//   · **不新造第二套字段名**（沿用小程序信封；需求 overview §5「wx.setStorage 替换」行）。
//   · `schemaVersion` 当前值 **5**（迁移链 4→5，由 storage/migrate.dart 承担）。
//   · 待办信封 `version` 当前值 **1**（TODO_SCHEMA_VERSION）。
//   · `exportedAt` **仅导出副本带**；`TodoEnvelope.updatedAt` 是**存储原值**、非导出时刻。
//   · source 枚举三值共用（manual / voice / image）；
//     **读侧容忍全枚举，写侧首期仅产生 manual / voice**（无图片入口，AD-009）；
//     **不新增 `chat` 值**（agent-tools §8）。
//   · 备份 JSON = **12 键**（11 键源 + todo）；todo 读取失败则**整体导出失败**
//     （不得以空数组冒充）。
// ============================================================================

/// 三模块共用的来源枚举（ledger / todo / weight 各自常量族照搬）。
///
/// 写侧纪律：首期只产生 [manual] 与 [voice]；[image] 仅读侧容忍。
enum EntrySource {
  /// 手动录入。
  manual,

  /// 语音录入（ASR 回填后落库；语音发起通道判定由输入区状态机供给）。
  voice,

  /// 图片识别录入（首期无入口，仅读侧容忍历史数据）。
  image,
}

/// 免打扰窗口（22:00–08:00，应用内判定，不依赖系统 DND）。
class DndWindow {
  /// 构造免打扰窗口。
  const DndWindow({required this.enabled, required this.startMinute, required this.endMinute});

  /// 是否启用免打扰。
  final bool enabled;

  /// 起始时刻（自 00:00 起的分钟数）。
  final int startMinute;

  /// 结束时刻（自 00:00 起的分钟数）。
  final int endMinute;
}

/// 保质期分类。
class Category {
  /// 构造分类。
  const Category({required this.id, required this.name});

  /// 分类 id。
  final String id;

  /// 分类名。
  final String name;
}

/// 保质期物品（F-01/F-04 口径）。
class Item {
  /// 构造物品。
  const Item({
    required this.id,
    required this.name,
    required this.categoryId,
    required this.dateKey,
    this.handledAt,
  });

  /// 物品 id。
  final String id;

  /// 物品名。
  final String name;

  /// 所属分类 id。
  final String categoryId;

  /// 到期日（`YYYY-MM-DD`）。
  final String dateKey;

  /// 已处理时刻（未处理为 null）。
  final String? handledAt;
}

/// 账目条目（金额**分**存储、date 业务归属）。
class LedgerEntry {
  /// 构造账目条目。
  const LedgerEntry({
    required this.id,
    required this.amountCents,
    required this.type,
    required this.categoryId,
    required this.dateKey,
    required this.source,
  });

  /// 条目 id。
  final String id;

  /// 金额（**分**为单位的整数，避免浮点误差）。
  final int amountCents;

  /// 收支类型标识（照搬 ledger.js 常量族）。
  final String type;

  /// 分类 id。
  final String categoryId;

  /// 业务归属日期（`YYYY-MM-DD`）。
  final String dateKey;

  /// 来源枚举。
  final EntrySource source;
}

/// 体重记录（单位与精度口径照搬 weight.js）。
class WeightRecord {
  /// 构造体重记录。
  const WeightRecord({
    required this.id,
    required this.grams,
    required this.dateKey,
    required this.source,
  });

  /// 记录 id。
  final String id;

  /// 体重（克存储）。
  final int grams;

  /// 记录日期（`YYYY-MM-DD`）。
  final String dateKey;

  /// 来源枚举。
  final EntrySource source;
}

/// 体重模块设置（单位与舍入口径）。
class WeightSettings {
  /// 构造体重设置。
  const WeightSettings({required this.unit, required this.precision});

  /// 显示单位标识（照搬 weight.js 常量族）。
  final String unit;

  /// 小数位精度。
  final int precision;
}

/// 主信封（12 键备份的 11 键源；与 core.exportPayload 同构）。
class MainEnvelope {
  /// 构造主信封。
  const MainEnvelope({
    required this.schemaVersion,
    required this.threshold,
    required this.notify,
    required this.dnd,
    required this.analytics,
    required this.categories,
    required this.items,
    required this.ledgerEntries,
    required this.weights,
    required this.weightSettings,
    this.exportedAt,
  });

  /// 信封结构版本（当前 **5**；低于当前值 → 跑迁移链）。
  final int schemaVersion;

  /// 导出时刻 ISO 串（**仅导出副本带**，存储态为 null）。
  final String? exportedAt;

  /// 到期提醒阈值（天数）。
  final int threshold;

  /// 是否开启到期提醒。
  final bool notify;

  /// 免打扰窗口。
  final DndWindow dnd;

  /// 是否开启匿名统计。
  final bool analytics;

  /// 分类列表。
  final List<Category> categories;

  /// 物品列表。
  final List<Item> items;

  /// 账目列表。
  final List<LedgerEntry> ledgerEntries;

  /// 体重记录列表。
  final List<WeightRecord> weights;

  /// 体重模块设置。
  final WeightSettings weightSettings;
}

/// 待办信封（存储键 `shelf-life-manager-v1_todo`）。
class TodoEnvelope {
  /// 构造待办信封。
  const TodoEnvelope({required this.version, required this.tasks, required this.updatedAt});

  /// 信封结构版本（当前 **1**）。
  final int version;

  /// 任务列表。
  final List<Task> tasks;

  /// 存储写入时刻（**存储原值**，非导出时刻）。
  final int updatedAt;
}

/// 待办任务（枚举常量族照搬 todo.js：TODO_SOURCE_MANUAL / VOICE / REPEAT）。
class Task {
  /// 构造待办任务。
  const Task({
    required this.id,
    required this.title,
    required this.source,
    required this.createdAt,
    this.dueDate,
    this.repeat,
    this.completedAt,
  });

  /// 任务 id。
  final String id;

  /// 任务标题。
  final String title;

  /// 来源（手动 / 语音 / 重复生成）。
  final String source;

  /// 创建时刻。
  final int createdAt;

  /// 到期日期（`YYYY-MM-DD`；可空）。
  final String? dueDate;

  /// 重复规则标识（可空）。
  final String? repeat;

  /// 完成时刻（未完成为 null）。
  final int? completedAt;
}

/// 存储键常量（与小程序信封一致，不新造）。
///
/// 键名与版本口径照搬（development-plan.md §3 C-1 实点表）。
class StorageKeys {
  const StorageKeys._();

  /// 主信封键（schemaVersion = 5）。
  static const String main = 'shelf-life-manager-v1';

  /// 待办信封键（version = 1）。
  static const String todo = 'shelf-life-manager-v1_todo';

  /// **会话历史键**（批 2 收尾新增；**独立键**，不属六模块信封）。
  ///
  /// ⚠️ **不进导出备份**：`exportBackup` 只导出 12 键（11 键源 + todo），
  ///   本键**不在其中** → 导出的备份里**不含对话内容**。
  /// ⚠️ **不归 `StorageService.clearAll` 管**（清空全部的槽位表已冻结；
  ///   「清空对话」是批 7 的 CHAT-AC-08/09 独立动作）。
  /// ⚠️ **主信封不新增 chat 值**（本键是**独立存储键**，不是信封字段）。
  static const String chat = 'shelf-life-manager-v1_chat';

  /// 密钥键（**排除系统自动备份**，AF-3）。
  ///
  /// ⚠️ **批 7 · D-B7-01 键名归一（逐槽核对的结果）**：本键原先与
  ///   `storage.js` 的 `ai.KEY_STORAGE` **差一个下划线** → 密钥写到 A 键、
  ///   `clearAll` 的 `aiKey` 槽位删的是 B 键 → **密钥没被清掉**
  ///   （AUX-AC-06「清空全部 → 密钥清除」不成立）。
  ///   现与 JS 权威键**逐字一致** → 清空全部的 `aiKey` 槽位删的就是本键。
  ///   ⚠️ 键名本身不是机密（**值**才是）；此处只对齐**键名**。
  static const String aiKey = 'shelf-life-manager-v1_aikey';

  /// **旧键名**的密钥键（**批 3~6 期间落盘用的名字**）。
  ///
  /// ⚠️ **批 7 · F3（一次性迁移）**：键名归一（D-B7-01）后，升级设备上
  ///   **旧名文件仍在**（存着用户已配的密钥明文）。
  ///   → 启动时把旧名文件**改名迁移**到新名（**保住用户已配密钥**，优于删除）；
  ///     迁移后旧名不再存在（→ 两个备份排除规则里旧名那条是**双保险**）。
  /// ⚠️ **只用于迁移与残留清理**；**不再作为活键使用**。
  static const String aiKeyLegacy = 'shelf-life-manager-v1_ai_key';

  /// 影子偏好键（快速恢复用）。
  static const String prefsShadow = 'shelf-life-manager-v1_prefs';

  /// 损坏副本键（检测到主键损坏时留一份供事后诊断）。
  ///
  /// ⚠️ **清空全部时必须一起删**（隐私承诺；`clearAll` 的第 5 槽）。
  static const String corrupted = 'shelf-life-manager-v1_corrupted';

  /// 清空 undo journal 键。
  static const String clearUndo = 'shelf-life-manager-v1_clear_undo';
}
