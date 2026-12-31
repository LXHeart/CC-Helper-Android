import '../core_logic/sleep/device_timing.dart';
import '../core_logic/record_image_names.dart';

// ============================================================================
// C-1 · 主信封与独立存储键的 Dart schema
// 2026-12-05：另加个人记忆独立键，备份扩为 15 键，主信封版本保持不变。
// 2026-12-09：P0-5 对话历史独立键加入备份（16 键），主信封版本保持不变。
// 2026-12-10：P1-1 日程独立键加入备份（17 键）；P1-2 再加偏好与周摘要
//   两键（19 键），主信封版本保持不变。
// 2026-12-10（P1-3）：另加记账预算与订阅独立键，备份 20 键 → 21 键，主信封版本保持不变。
// 2026-12-14（P1-C · PA-2B）：另加定时任务独立键（`scheduledTasks`），备份
//   21 键 → 22 键（仅导出侧），主信封版本保持不变。
// ----------------------------------------------------------------------------
// 冻结基线：docs/android/architecture/development-plan.md §3 C-1（2026-11-22-1）
// 本批（批 0）只落**签名级 stub**：字段名与版本口径照搬，不写实现。
//
// 【口径要点】
//   · **不新造第二套字段名**（沿用小程序信封；需求 overview §5「wx.setStorage 替换」行）。
//   · `schemaVersion` 当前值 **5**（迁移链 4→5，由 storage/migrate.dart 承担）。
//   · 待办信封当前为 v4（`todoSchemaVersion`），与主信封和清空 journal 分开演进。
//   · `exportedAt` **仅导出副本带**；`TodoEnvelope.updatedAt` 是**存储原值**、非导出时刻。
//   · source 枚举三值共用（manual / voice / image）；
//     **读侧容忍全枚举**（无图片入口，AD-009）；
//     ⚠️ **AD-039① 修订 agent-tools §8**：写侧另产生 `chat`（对话轮来源，
//     L1 侧以来源串承载，`EntrySource` 枚举本批不扩）。
//   · PA-3A 加入联动记录与归档话题，备份 JSON 共 **24 键**（11 键源 + 13 个
//     追加键）。任一域读取失败则整体导出失败。主信封版本保持不变。
//   · **批 9（AD-020 / 工程设计 §2.1）**：新增笔记、习惯两个**独立键信封**
//     （`shelf-life-manager-v1_notes` / `shelf-life-manager-v1_habits`，版本 1）；
//     主信封 schemaVersion **5 冻结不动**；备份 12 键 → **14 键**（§2.6）。
//   · **P1-4**：新增睡眠**独立键信封**（`shelf-life-manager-v1_sleep`，版本 1）；
//     备份 19 键 → **20 键**（+ `sleep`）。
// ============================================================================

/// 三模块共用的来源枚举（ledger / todo / weight 各自常量族照搬）。
///
/// 写侧纪律：首期只产生 [manual] 与 [voice]；[image] 仅读侧容忍；
/// `chat`（AD-039①）以 L1 来源串承载，**不经本枚举**。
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
  const DndWindow({
    required this.enabled,
    required this.startMinute,
    required this.endMinute,
  });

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

/// 主信封（24 键备份的 11 键源，与 core.exportPayload 同构）。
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
  const TodoEnvelope({
    required this.version,
    required this.tasks,
    required this.updatedAt,
  });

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

  /// 待办信封键（版本由 `todoSchemaVersion` 定义）。
  static const String todo = 'shelf-life-manager-v1_todo';

  /// User-authored personal memories; included in explicit backup and clear-all.
  static const String personalMemory = 'shelf-life-manager-v1_personal_memory';

  /// P1-2 偏好层：结构化偏好（待确认 → 已生效 → 已停用）；进备份与清空全部。
  static const String preferences = 'shelf-life-manager-v1_preferences';

  /// P1-2 摘要层：每周本地摘要（最近 8 周）；进备份与清空全部。
  static const String weeklySummaries =
      'shelf-life-manager-v1_weekly_summaries';

  /// **会话历史键**（批 2 收尾新增，独立于 `ModuleKey` 的九项模块级清空操作）。
  ///
  /// ⚠️ **进导出备份**（P0-5）：`exportBackup` 第 16 键 `chat`（去图片数据、
  ///   去密钥，最多 500 条 / 512 KiB，口径见 `storage/chat_backup.dart`）；
  ///   恢复由 `PersistedChatHistorySource.restoreFromBackup` 承接。
  /// ⚠️ **不归 `StorageService.clearAll` 管**（「清空对话」是批 7 的
  ///   CHAT-AC-08/09 独立动作，不是漏项）。
  ///   **槽位表已解冻（PA-2B · P1-C，2026-12-14）**：原注释写「清空全部的槽位表
  ///   已冻结」—— 该句自 P1-1 / P1-3 / PA-2A 起已不成立（这三批各在
  ///   `clearSlots` 尾部追加过新槽），本批清空槽再 +1 后一并改写：
  ///   **槽位表随独立键新增而解冻**，新槽一律追加尾部、顺序即语义（旧槽下标
  ///   与顺序不动，在途 journal 按自身槽位名表还原）。chat 键仍不入该表 ——
  ///   本批新增的是 `scheduledTasks` 槽，不是 chat。
  /// ⚠️ **主信封不新增 chat 值**（本键是**独立存储键**，不是信封字段）。
  static const String chat = 'shelf-life-manager-v1_chat';

  /// **已归档话题的索引键**（P1-8 · 多会话）。
  ///
  /// · 内容 = `{version: 1, sessions: [ChatSessionSummary, ...]}`（最新在前）；
  /// · 索引本身**只含摘要**（标题 / 条数 / 时间），条目正文在各归档键里；
  /// · **进导出备份**（`chat.archives` 的 `index` 副本，随归档话题一起裁剪）。
  static const String chatArchiveIndex = 'shelf-life-manager-v1_chat_archives';

  /// 某次归档的存储键（`id` 由归档时生成，见 `ChatSessionSummary`）。
  ///
  /// **进导出备份**（`chat.archives`）。按索引顺序取最新 10 个话题，
  /// 每个话题用与 [chat] 相同的清洗规则保留最新 500 条。含索引副本合计
  /// 512 KiB，超限先丢最旧的整话题。[chat] 自身的条数和体积上限独立计算。
  /// 归档及索引均由归档页单独管理，不进清空全部的槽位表。
  static String chatArchiveKey(String id) => '$chat.archive.$id';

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

  /// 笔记独立键（**批 9 S1 新增**；照搬 todo 独立键先例）。
  ///
  /// ⚠️ **不进主信封**（schemaVersion 5 冻结不动，迁移链零风险）；
  ///   批 9 将备份从 12 键扩至 14 键（增加 `notes` 与 `habits`，§2.6 / AUX-AC-23）。
  static const String notes = 'shelf-life-manager-v1_notes';

  /// 习惯独立键（**批 9 S1 新增**；打卡与习惯**同信封** → 删除习惯连带
  ///   打卡在同一提交内原子完成，§2.1）。
  static const String habits = 'shelf-life-manager-v1_habits';

  /// 日程独立键（**P1-1 新增**；照搬 notes/habits 独立键先例）。
  ///
  /// ⚠️ **不进主信封**（schemaVersion 5 冻结不动，迁移链零风险）；
  ///   备份 16 键 → **17 键**（+ `schedule`）。
  /// ⚠️ 第一期**不做系统日历同步**（Android Calendar Provider 是第二期）；
  ///   本键只存手动录入 + 对话创建的事件。
  static const String schedule = 'shelf-life-manager-v1_schedule';

  /// 睡眠独立键（**P1-4 新增**；照搬 habits 独立键先例）。
  ///
  /// ⚠️ **不进主信封**（schemaVersion 5 冻结不动，迁移链零风险）；
  ///   备份 19 键 → **20 键**（+ `sleep`）。
  static const String sleep = 'shelf-life-manager-v1_sleep';

  /// 记账闭环独立键（**P1-3 新增**；预算（自然月 / 自定义周期）+ 订阅 /
  ///   固定支出 + 待确认账单**同信封**，版本 1）。
  ///
  /// ⚠️ **不进主信封**（schemaVersion 5 冻结不动，迁移链零风险）；
  ///   备份 20 键 → **21 键**（+ `ledgerBudget`）。
  /// P1-3 裁决 A 将预算与订阅登记作为例外纳入，仍排除消费评价与消费建议
  /// （见主设计文档第六章 §2.0）。
  static const String ledgerBudget = 'shelf-life-manager-v1_ledger_budget';

  /// 每日规划草稿键（P1-A · PA-2A 新增，独立于 `ModuleKey` 的九项模块级清空操作）。
  ///
  /// · 内容 = 当日草稿（晨间推荐 3 件 + 用户勾选 + 晚间复盘数），信封与
  ///   当日失效口径见 `storage/daily_plan_store.dart`。
  /// ⚠️ **不进导出备份**（A7 已定：仅当日有效、可随时重算；`exportBackup`
  ///   的追加键列表不读本键 → 备份键数不变）。
  /// ⚠️ **归 `StorageService.clearAll` 管**（2026-12-11 开工确认拍板「新增
  ///   清空槽」：草稿含当日计划事实 → 清空全部时整键删除；槽位在
  ///   `clearSlots` 尾部，槽位名 `dailyPlan`）。与 [chat] 键「不归清空全部
  ///   管」相反 —— 两者是各自拍板的结果，不是遗漏。
  /// ⚠️ **主信封不新增 dailyPlan 值**（本键是**独立存储键**，不是信封字段）。
  static const String dailyPlan = 'shelf-life-manager-v1_daily_plan';

  /// 定时任务中心独立键（**PA-2B · P1-C 新增**；照搬 notes / habits /
  ///   schedule / sleep 独立键先例）。
  ///
  /// · 内容 = `{version: 1, tasks: [ScheduledTaskRecord, ...], updatedAt}`；
  ///   信封、归一与读写分态见 `storage/scheduled_task_store.dart`，模型见
  ///   `core_logic/scheduled_task/scheduled_task.dart`。
  /// · 任务表与待办 / 记忆**分表**（设计 §2 :540-545）：本键只存用户确认后的
  ///   定时任务，不存会话草稿（草稿进程内内存、不落盘）。
  /// ⚠️ **不进主信封**（schemaVersion 5 冻结不动，迁移链零风险）。
  /// ⚠️ **进导出备份**：`exportBackup` 追加 `scheduledTasks` 负载键（**驼峰**，
  ///   见工单「命名口径」；本键字符串值仍是
  ///   `shelf-life-manager-v1_scheduled_tasks`）。PA-3A 已接入应用内恢复。
  /// ⚠️ **归 `StorageService.clearAll` 管**：`clearSlots` 尾部追加
  ///   `scheduledTasks` 槽（槽位名驼峰），**只清任务表本身**，不碰待办 /
  ///   日程 / 提醒历史。
  /// ⚠️ **`nextRunAt` 不落盘**：下次执行时间是读侧投影（按触发规则现算），
  ///   本键的信封里没有这个字段。
  /// ⚠️ **主信封不新增 scheduledTasks 值**（本键是**独立存储键**，不是信封字段）。
  static const String scheduledTasks = 'shelf-life-manager-v1_scheduled_tasks';
}

/// 笔记信封（独立键 [StorageKeys.notes]；版本 1，§2.1）。
class NotesEnvelope {
  /// 构造笔记信封。
  const NotesEnvelope({
    required this.version,
    required this.notes,
    required this.updatedAt,
  });

  /// 信封结构版本（当前 **1**）。
  final int version;

  /// 笔记列表。
  final List<Note> notes;

  /// 存储写入时刻（**存储原值**，非导出时刻；同 [TodoEnvelope.updatedAt] 口径）。
  final int updatedAt;
}

/// 单条笔记标签上限（P1-6；**默认值**——运行时上限以设置项为准：
/// Q2 拍板「上限由用户在设置里自选」，写侧校验与错误文案读设置值）。
const int kNoteMaxTags = 3;

/// 标签名码点上限（P1-6：复用物品分类 1–10 字口径）。
const int kNoteTagMaxCodePoints = 10;

/// 附件摘要码点上限（P1-6：附件文字回填只追加为摘要，不进正文）。
const int kNoteAttachmentSummaryMaxCodePoints = 2000;

/// 标签列表归一化（脏数据收敛；读侧用）。
///
/// 口径：非字符串 / 空白 / 超 10 字 / 含换行 → 丢弃该标签；重名去重；
/// 个数不截断（Q2 拍板上限由用户在设置里自选后，读侧不再按固定个数
/// 截断——避免「设 5 存 5、一刷新被读侧截回 3」的静默丢失；上限调小后
/// 存量多出的标签原样保留，再次整组替换时由写侧按新上限拒绝）。
/// 身份字段不受影响（标签非法 ≠ 条目损坏）。
List<String> normalizeNoteTags(Object? raw) {
  if (raw is! List) return const <String>[];
  final out = <String>[];
  for (final item in raw) {
    if (item is! String) continue;
    final tag = item.trim();
    if (tag.isEmpty) continue;
    if (tag.runes.length > kNoteTagMaxCodePoints) continue;
    if (tag.contains('\n') || tag.contains('\r')) continue;
    if (out.contains(tag)) continue;
    out.add(tag);
  }
  return out;
}

/// 附件摘要是否超长（Q1 方案 A 检测函数；读侧截断前判超长、记脏数据提示用）。
///
/// 口径：非字符串 → false（归一化侧非字符串本就收敛为 null，无截断可言）；
/// 字符串 `trim()` 后码点数（`runes.length`）超
/// [kNoteAttachmentSummaryMaxCodePoints] → true。
/// 只判超长、不判损坏（身份字段不受影响），
/// 与 [normalizeNoteAttachmentSummary] 的截断分支同一口径。
bool noteAttachmentSummaryExceedsLimit(Object? raw) {
  if (raw is! String) return false;
  return raw.trim().runes.length > kNoteAttachmentSummaryMaxCodePoints;
}

/// 附件摘要归一化（脏数据收敛；读侧用）。
///
/// 口径：非字符串 / 空白 → null；超 2000 码点 → 截断到 2000 码点
/// （只丢超出的尾巴，不判整库损坏）。超长判定复用
/// [noteAttachmentSummaryExceedsLimit]（截断行为不变）。
String? normalizeNoteAttachmentSummary(Object? raw) {
  if (raw is! String) return null;
  final text = raw.trim();
  if (text.isEmpty) return null;
  if (!noteAttachmentSummaryExceedsLimit(text)) return text;
  return String.fromCharCodes(
    text.runes.take(kNoteAttachmentSummaryMaxCodePoints),
  );
}

/// 一条笔记（§2.1 建议草案；NOTE-AC-16 数值上限为**专业候选**）。
class Note {
  /// 构造笔记。
  const Note({
    required this.id,
    required this.body,
    required this.createdAt,
    required this.updatedAt,
    required this.source,
    this.title,
    this.tags = const <String>[],
    this.attachmentSummary,
  });

  /// 笔记 id。
  final String id;

  /// 显式标题（**可空**；null/空 = 派生标题「正文首行」，**派生不落库**）。
  final String? title;

  /// 正文（**必填纯文本**；上限 5000 码点为候选 NOTE-AC-16，校验在命令层）。
  final String body;

  /// 创建时刻。
  final int createdAt;

  /// 最近更新时刻（列表按此**倒序**）。
  final int updatedAt;

  /// 来源（manual / voice / chat；`chat` = AD-039① 对话轮来源，自由 String
  /// 由命令层 `_normSource` 白名单收敛，**不扩** [EntrySource] 枚举）。
  final String source;

  /// 标签（P1-6：轻量；每条上限**默认 3 个、运行时以设置项为准**（Q2），
  /// 每个 1–10 字；空 = 未打标签）。
  final List<String> tags;

  /// 附件摘要（P1-6：附件图片 / PDF 的文字回填后追加于此，**只追加摘要**，
  /// 不进正文、不放宽出网口径；上限 2000 码点）。
  final String? attachmentSummary;

  /// 派生标题（正文首行；与 `notes_tools.notesFirstLineOf` 同口径，不落库）。
  String get firstLine {
    final text = body.trim();
    final idx = text.indexOf('\n');
    final line = (idx < 0 ? text : text.substring(0, idx)).trim();
    return line.isEmpty ? '（空笔记）' : line;
  }

  /// 展示标题（显式标题优先，否则派生首行）。
  String get displayTitle =>
      (title == null || title!.isEmpty) ? firstLine : title!;

  /// 单个关键词是否命中（显式标题 / 派生首行 / 正文 / 标签 / 附件摘要
  /// 都参与；对话 `notes.query` 与列表页检索**同一口径**，P1-6）。
  bool matchesKeyword(String keyword) {
    if (keyword.isEmpty) return true;
    if ((title ?? '').contains(keyword)) return true;
    if (firstLine.contains(keyword)) return true;
    if (body.contains(keyword)) return true;
    for (final tag in tags) {
      if (tag.contains(keyword)) return true;
    }
    if ((attachmentSummary ?? '').contains(keyword)) return true;
    return false;
  }

  /// 全文检索（按空白分词，**全部词都命中**才算命中；空检索 = 全量）。
  ///
  /// 每个词可在不同字段命中（如「牛奶 冰箱」可分别命中正文与标签）。
  bool matchesQuery(String query) {
    final tokens = query
        .split(RegExp(r'\s+'))
        .where((String token) => token.isNotEmpty)
        .toList();
    if (tokens.isEmpty) return true;
    for (final token in tokens) {
      if (!matchesKeyword(token)) return false;
    }
    return true;
  }

  /// 存储形态（与信封 JSON 同构）。
  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'title': title,
    'body': body,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    // 仅独立笔记可以作为删除对话后仍保留个人记忆的依据。
    if (source == 'manual') 'independentNote': true,
    'tags': tags,
    'attachmentSummary': attachmentSummary,
  };

  /// 存储形态 → 模型（**形状校验在 Store 层**：缺 id / 空正文的条目按损坏算，
  ///   「静默丢条目 = 损坏」纪律同 [TodoStore]）。
  static Note fromMap(Map<String, dynamic> map) => Note(
    id: map['id'] as String? ?? '',
    title: map['title'] is String && (map['title'] as String).isNotEmpty
        ? map['title'] as String
        : null,
    body: map['body'] as String? ?? '',
    createdAt: map['createdAt'] is num ? (map['createdAt']! as num).toInt() : 0,
    updatedAt: map['updatedAt'] is num ? (map['updatedAt']! as num).toInt() : 0,
    source:
        map['source'] as String? ??
        (map['independentNote'] == true ? 'manual' : 'derived'),
    tags: normalizeNoteTags(map['tags']),
    attachmentSummary: normalizeNoteAttachmentSummary(map['attachmentSummary']),
  );
}

/// 笔记修改历史的一条：**改之前那一版**的快照（只读，不参与检索与出网）。
///
/// ⚠️ 只存**显式标题**（`title` 可空）；正文首行派生标题在展示时现算，
///   不把派生标题反写成用户填过的标题。
/// ⚠️ 附件摘要按原字段独立保存（与正文分开），历史里也不改正文。
/// ⚠️ 与当前笔记分集合存（信封 `history` 键）；删除笔记连带清它的历史。
class NoteHistoryEntry {
  /// 构造一条历史快照。
  const NoteHistoryEntry({
    required this.noteId,
    required this.savedAt,
    required this.body,
    this.title,
    this.tags = const <String>[],
    this.attachmentSummary,
  });

  /// 原记录 ID（删除笔记时据此连带清理）。
  final String noteId;

  /// 这次修改的时刻（快照被推入的时间）。
  final int savedAt;

  /// 修改前的显式标题（可空 = 当时走派生标题）。
  final String? title;

  /// 修改前的完整正文。
  final String body;

  /// 修改前的标签副本。
  final List<String> tags;

  /// 修改前的附件摘要（可空）。
  final String? attachmentSummary;

  /// 展示标题（显式标题优先，否则按当时正文首行现算）。
  String get displayTitle {
    final explicit = title;
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final text = body.trim();
    final idx = text.indexOf('\n');
    final line = (idx < 0 ? text : text.substring(0, idx)).trim();
    return line.isEmpty ? '（空笔记）' : line;
  }

  /// 存储形态（空值不写，旧读侧忽略未知字段即可）。
  Map<String, dynamic> toMap() => <String, dynamic>{
    'noteId': noteId,
    'savedAt': savedAt,
    'title': title,
    'body': body,
    'tags': tags,
    'attachmentSummary': attachmentSummary,
  };
}

/// 单篇笔记默认保留的修改记录条数（F2；运行时以设置项 1–1000 为准）。
const int kNoteHistoryDefaultLimit = 10;

/// 修改记录保留条数的下限（含）。
const int kNoteHistoryMinLimit = 1;

/// 修改记录保留条数的上限（含）。
const int kNoteHistoryMaxLimit = 1000;

/// 历史条目归一化（脏数据收敛；身份字段不合法 → null = 丢弃该条）。
///
/// 历史是辅助数据：单条坏掉只丢这一条，不把整篇笔记判成损坏（与笔记
/// 条目「静默丢 = 损坏」的口径不同，这里丢的是快照、不是现值）。
NoteHistoryEntry? normalizeNoteHistoryEntry(Object? raw) {
  if (raw is! Map) return null;
  final noteId = raw['noteId'];
  final body = raw['body'];
  if (noteId is! String || noteId.isEmpty) return null;
  if (body is! String || body.isEmpty) return null;
  final savedAt = raw['savedAt'];
  if (savedAt is! num || !savedAt.isFinite) return null;
  final title = raw['title'];
  return NoteHistoryEntry(
    noteId: noteId,
    savedAt: savedAt.toInt(),
    title: title is String && title.isNotEmpty ? title : null,
    body: body,
    tags: normalizeNoteTags(raw['tags']),
    attachmentSummary: normalizeNoteAttachmentSummary(raw['attachmentSummary']),
  );
}

/// 习惯信封（独立键 [StorageKeys.habits]；版本 1，§2.1）。
///
/// ⚠️ **两数组同信封**：删除习惯连带打卡在**同一提交**内原子完成
///   （不存在「习惯删了、打卡还在」的中间态）。
class HabitsEnvelope {
  /// 构造习惯信封。
  const HabitsEnvelope({
    required this.version,
    required this.habits,
    required this.checkins,
    required this.updatedAt,
  });

  /// 信封结构版本（当前 **1**）。
  final int version;

  /// 习惯列表。
  final List<Habit> habits;

  /// 打卡记录列表（`(habitId, dateKey)` 唯一）。
  final List<CheckIn> checkins;

  /// 存储写入时刻。
  final int updatedAt;
}

/// 一个习惯（每日目标；§2.1）。
class Habit {
  /// 构造习惯。
  const Habit({
    required this.id,
    required this.name,
    required this.createdAtLocalDay,
    this.reminderMinute,
    this.kind,
  });

  /// 习惯 id。
  final String id;

  /// 习惯名（必填单行；1~30 码点为候选 HABIT-AC-14，校验在命令层）。
  final String name;

  /// 创建时的**设备本地日**（`YYYY-MM-DD`；**创建日冻结**，HABIT-AC-10/12）。
  final String createdAtLocalDay;

  /// 每日提醒距本地零点的分钟数，为空时关闭提醒。
  final int? reminderMinute;

  /// 老记录缺少设置时默认关闭。
  static int? readReminder(Object? raw) =>
      raw is int && raw >= 0 && raw < 1440 ? raw : null;

  /// 内置健康习惯标识（P1-4）：`water` = 喝水 / `exercise` = 运动；
  /// null = 用户自建习惯。**只用于定位内置习惯**（改名、删除行为不变）。
  final String? kind;

  /// 存储形态。
  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'name': name,
    'createdAtLocalDay': createdAtLocalDay,
    'reminderMinute': ?reminderMinute,
    if (kind != null) 'kind': kind,
  };

  /// 存储形态 → 模型。
  static Habit fromMap(Map<String, dynamic> map) => Habit(
    id: map['id'] as String? ?? '',
    name: map['name'] as String? ?? '',
    createdAtLocalDay: map['createdAtLocalDay'] as String? ?? '',
    reminderMinute: readReminder(map['reminderMinute']),
    kind: map['kind'] is String && (map['kind'] as String).isNotEmpty
        ? map['kind'] as String
        : null,
  );
}

/// 一次打卡（`(habitId, dateKey)` 唯一；dateKey = 提交时设备本地日，§2.1）。
///
/// P1-4：可选**量**字段（向后兼容；旧打卡读为 null = 只有「打过卡」这个事实）：
///   · `amount` —— 喝水 = 当天累计**毫升**；运动 = 当天累计**分钟**；
///   · `count` —— 运动 = 当天累计**次数**；喝水不用（杯数 = 毫升 ÷ 250 派生）。
class CheckIn {
  /// 构造打卡记录。
  const CheckIn({
    required this.habitId,
    required this.dateKey,
    required this.updatedAt,
    this.amount,
    this.count,
  });

  /// 习惯 id。
  final String habitId;

  /// 打卡的本地日（`YYYY-MM-DD`；**历史键冻结**，不因时区改变挪日）。
  final String dateKey;

  /// 打卡写入时刻（幂等核对与排序用）。
  final int updatedAt;

  /// 当天累计量（毫升 / 分钟，见类注；null = 未记量）。
  final int? amount;

  /// 当天累计次数（运动用；null = 未记次数）。
  final int? count;

  /// 存储形态。
  Map<String, dynamic> toMap() => <String, dynamic>{
    'habitId': habitId,
    'dateKey': dateKey,
    'updatedAt': updatedAt,
    if (amount != null) 'amount': amount,
    if (count != null) 'count': count,
  };

  /// 存储形态 → 模型。
  static CheckIn fromMap(Map<String, dynamic> map) => CheckIn(
    habitId: map['habitId'] as String? ?? '',
    dateKey: map['dateKey'] as String? ?? '',
    updatedAt: map['updatedAt'] is num ? (map['updatedAt']! as num).toInt() : 0,
    amount: map['amount'] is num ? (map['amount']! as num).toInt() : null,
    count: map['count'] is num ? (map['count']! as num).toInt() : null,
  );
}

/// 睡眠信封（独立键 [StorageKeys.sleep]；版本 1，P1-4）。
///
/// ⚠️ **不进主信封**（schemaVersion 5 冻结）；备份 19 键 → **20 键**（+ `sleep`）。
class SleepEnvelope {
  /// 构造睡眠信封。
  const SleepEnvelope({
    required this.version,
    required this.records,
    required this.updatedAt,
  });

  /// 信封结构版本（当前 **1**）。
  final int version;

  /// 睡眠记录列表。
  final List<SleepRecord> records;

  /// 存储写入时刻。
  final int updatedAt;
}

/// 一条睡眠记录（P1-4；字段与 core_logic/sleep 的记录形态同构）。
///
/// · `date` = **起床日期**（`YYYY-MM-DD`）；入睡时刻可落在前一天；
/// · `bedtime` / `wakeTime` = `HH:mm`；`minutes` = 跨午夜换算后的时长（分钟）。
class SleepRecord {
  /// 构造睡眠记录。
  const SleepRecord({
    required this.id,
    required this.date,
    required this.bedtime,
    required this.wakeTime,
    required this.minutes,
    required this.createdAt,
    this.note = '',
    this.source = 'manual',
    this.edited = false,
    this.deviceTiming,
  });

  /// 设备睡眠的原始时间和来源。旧档和手工输入没有该字段。
  final DeviceSleepTiming? deviceTiming;

  /// 记录 id。
  final String id;

  /// 起床日期（`YYYY-MM-DD`）。
  final String date;

  /// 入睡时刻（`HH:mm`）。
  final String bedtime;

  /// 起床时刻（`HH:mm`）。
  final String wakeTime;

  /// 睡眠时长（分钟；30 ~ 960）。
  final int minutes;

  /// 备注（≤ 50 字）。
  final String note;

  /// 来源（manual / voice / chat / health_connect）。
  final String source;

  /// 是否被编辑过。
  final bool edited;

  /// 创建时刻（毫秒）。
  final int createdAt;

  /// 存储形态（与信封 JSON 同构）。
  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'date': date,
    'bedtime': bedtime,
    'wakeTime': wakeTime,
    'minutes': minutes,
    'note': note,
    if (!const {'voice', 'chat', 'manual', 'image', 'text'}.contains(source))
      'source': source,

    if (edited) 'edited': true,
    if (deviceTiming != null) 'deviceTiming': deviceTiming!.toMap(),
    'createdAt': createdAt,
  };

  /// 存储形态 → 模型（**形状校验在 Store 层**）。
  static SleepRecord fromMap(Map<String, dynamic> map) => SleepRecord(
    id: map['id'] as String? ?? '',
    date: map['date'] as String? ?? '',
    bedtime: map['bedtime'] as String? ?? '',
    wakeTime: map['wakeTime'] as String? ?? '',
    minutes: map['minutes'] is num ? (map['minutes']! as num).toInt() : 0,
    note: map['note'] as String? ?? '',
    source: map['source'] as String? ?? 'manual',
    edited: map['edited'] == true,
    deviceTiming: DeviceSleepTiming.parse(map['deviceTiming']),
    createdAt: map['createdAt'] is num ? (map['createdAt']! as num).toInt() : 0,
  );
}

/// 日程信封（独立键 [StorageKeys.schedule]；版本 1，P1-1）。
class ScheduleEnvelope {
  /// 构造日程信封。
  const ScheduleEnvelope({
    required this.version,
    required this.events,
    required this.updatedAt,
  });

  /// 信封结构版本（当前 **1**）。
  final int version;

  /// 事件列表。
  final List<ScheduleEvent> events;

  /// 存储写入时刻。
  final int updatedAt;
}

/// 一场日程事件（P1-1 第一期：手动录入 + 对话创建，不做系统日历同步）。
///
/// · 时间：`startDate`（`YYYY-MM-DD`）+ `startTime`（`HH:mm`，可空 = 全天）；
///   `endDate` / `endTime` 可空（空 = 无明确结束；跨天事件用 `endDate` 表达）；
/// · `repeat`：`none` / `daily` / `weekly` / `monthly` / `yearly`（与待办
///   同闭集）；重复的**发生展开只在读侧投影**（今天页 / 查询），不另存多份；
/// · `reminder`：与待办同一形状（`{mode, offset, customAt{dateKey,time},
///   sound}`，见 `todoNormalizeReminder`）；null = 未配置 → 不提醒；
///   新建未显式指定时命令层落默认 `{mode:'atDeadline'}`（开始时刻准点提醒）；
/// · `linkedTodoId` / `linkedExpiryId`：关联待办 / 物品（互链；事件转待办
///   后回填，删除任一方不级联删另一方）；
/// · `lastRemindedAtMs`：发布门认领标记（= 已发布那次计划的 basePoint；
///   与待办提醒账的 `consumed` 同义，防闹钟重投重复发布）；
/// · `estimatedMinutes`：预估时长（分钟；null = 未填，**不伪装默认值**）。
///   有起止时间时只作展示与空闲计算的备用口径，**不覆盖**
///   `endTime − startTime` 的实际时长；只有开始时间、无结束时间时时间块为
///   `[startTime, startTime + estimatedMinutes]`；全天事件不参与冲突检测
///   （PA-1A · 设计第三章 §3.2）。
class ScheduleEvent {
  /// 构造日程事件。
  const ScheduleEvent({
    this.originalStart,
    required this.id,
    required this.title,
    required this.startDate,
    this.startTime,
    this.endDate,
    this.endTime,
    this.location,
    this.note = '',
    this.repeat,
    this.reminder,
    this.linkedTodoId,
    this.linkedExpiryId,
    required this.createdAt,
    required this.updatedAt,
    this.source = 'manual',
    this.lastRemindedAtMs,
    this.estimatedMinutes,
    this.images = const <String>[],
  });

  /// 获得历史分析许可后创建的单场计划，首次排定的日期和时刻。
  final String? originalStart;

  /// 事件 id。
  final String id;

  /// 标题（必填单行；1~50 码点，校验在命令层）。
  final String title;

  /// 开始日期（`YYYY-MM-DD`；必填）。
  final String startDate;

  /// 开始时刻（`HH:mm`；null = 全天事件）。
  final String? startTime;

  /// 结束日期（`YYYY-MM-DD`；可空；空 = 当天结束）。
  final String? endDate;

  /// 结束时刻（`HH:mm`；可空）。
  final String? endTime;

  /// 地点（可空；≤100 码点）。
  final String? location;

  /// 备注（≤200 码点）。
  final String note;

  /// 重复规则（`none` / `daily` / `weekly` / `monthly` / `yearly`；
  /// null = 不重复）。
  final String? repeat;

  /// 提醒配置（待办同形；null = 未配置 → 不提醒）。
  final Map<String, dynamic>? reminder;

  /// 关联待办 id（可空；事件转待办后回填）。
  final String? linkedTodoId;

  /// 关联物品 id（可空）。
  final String? linkedExpiryId;

  /// 创建时刻（毫秒）。
  final int createdAt;

  /// 最近更新时刻（毫秒；提醒排程的 revision 口径）。
  final int updatedAt;

  /// 来源（manual / voice / chat；写侧只产生这三值）。
  final String source;

  /// 最近一次已发布提醒的计划 basePoint（毫秒；null = 未发布过）。
  final int? lastRemindedAtMs;

  /// 预估时长（分钟；`5`–`480`、步进 `5`，写侧校验在命令层）。
  ///
  /// **`null` = 未填**——不伪装默认值（不写 0 / 30 之类占位）。
  /// 有起止时间时**不覆盖**实际时长（只作展示 / 空闲计算备用口径）；
  /// 只有开始时间时时间块为 `[startTime, startTime + estimatedMinutes]`
  /// （PA-1A · 设计第三章 §3.2）。
  final int? estimatedMinutes;

  /// 本机记录图片引用（最多三张；只存应用私有文件名）。
  final List<String> images;

  /// 存储形态。
  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'title': title,
    'startDate': startDate,
    if (originalStart != null) 'originalStart': originalStart,
    'startTime': startTime,
    'endDate': endDate,
    'endTime': endTime,
    'location': location,
    'note': note,
    'repeat': repeat,
    'reminder': reminder,
    'linkedTodoId': linkedTodoId,
    'linkedExpiryId': linkedExpiryId,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    if (!const {'voice', 'chat', 'manual', 'image', 'text'}.contains(source))
      'source': source,
    'lastRemindedAtMs': lastRemindedAtMs,
    'estimatedMinutes': estimatedMinutes,
    if (images.isNotEmpty) 'images': images,
  };

  /// 存储形态 → 模型（**形状校验在 Store 层**：缺 id / 空标题 / 非法开始日
  ///   的条目按损坏算，「静默丢条目 = 损坏」纪律同 [TodoStore]）。
  static ScheduleEvent fromMap(Map<String, dynamic> map) => ScheduleEvent(
    originalStart: map['originalStart'] as String?,
    id: map['id'] as String? ?? '',
    title: map['title'] as String? ?? '',
    startDate: map['startDate'] as String? ?? '',
    startTime: map['startTime'] as String?,
    endDate: map['endDate'] as String?,
    endTime: map['endTime'] as String?,
    location: map['location'] as String?,
    note: map['note'] as String? ?? '',
    repeat: map['repeat'] as String?,
    reminder: map['reminder'] is Map
        ? Map<String, dynamic>.from(map['reminder']! as Map)
        : null,
    linkedTodoId: map['linkedTodoId'] as String?,
    linkedExpiryId: map['linkedExpiryId'] as String?,
    createdAt: map['createdAt'] is num ? (map['createdAt']! as num).toInt() : 0,
    updatedAt: map['updatedAt'] is num ? (map['updatedAt']! as num).toInt() : 0,
    source: map['source'] as String? ?? 'manual',
    lastRemindedAtMs: map['lastRemindedAtMs'] is num
        ? (map['lastRemindedAtMs']! as num).toInt()
        : null,
    estimatedMinutes: map['estimatedMinutes'] is num
        ? (map['estimatedMinutes']! as num).toInt()
        : null,
    images: normalizeRecordImageNames(map['images']),
  );

  /// 复制一份并替换给定字段。
  ScheduleEvent copyWith({
    String? originalStart,
    bool clearOriginal = false,
    String? title,
    String? startDate,
    String? startTime,
    bool clearStartTime = false,
    String? endDate,
    bool clearEndDate = false,
    String? endTime,
    bool clearEndTime = false,
    String? location,
    bool clearLocation = false,
    String? note,
    String? repeat,
    bool clearRepeat = false,
    Map<String, dynamic>? reminder,
    bool clearReminder = false,
    String? linkedTodoId,
    bool clearLinkedTodoId = false,
    String? linkedExpiryId,
    bool clearLinkedExpiryId = false,
    int? updatedAt,
    int? lastRemindedAtMs,
    bool clearLastRemindedAtMs = false,
    int? estimatedMinutes,
    bool clearEstimatedMinutes = false,
    List<String>? images,
  }) {
    return ScheduleEvent(
      originalStart: clearOriginal ? null : originalStart ?? this.originalStart,
      id: id,
      title: title ?? this.title,
      startDate: startDate ?? this.startDate,
      startTime: clearStartTime ? null : (startTime ?? this.startTime),
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
      endTime: clearEndTime ? null : (endTime ?? this.endTime),
      location: clearLocation ? null : (location ?? this.location),
      note: note ?? this.note,
      repeat: clearRepeat ? null : (repeat ?? this.repeat),
      reminder: clearReminder ? null : (reminder ?? this.reminder),
      linkedTodoId: clearLinkedTodoId
          ? null
          : (linkedTodoId ?? this.linkedTodoId),
      linkedExpiryId: clearLinkedExpiryId
          ? null
          : (linkedExpiryId ?? this.linkedExpiryId),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      source: source,
      lastRemindedAtMs: clearLastRemindedAtMs
          ? null
          : (lastRemindedAtMs ?? this.lastRemindedAtMs),
      estimatedMinutes: clearEstimatedMinutes
          ? null
          : (estimatedMinutes ?? this.estimatedMinutes),
      images: images ?? this.images,
    );
  }
}

// ============================================================================
// P1-3 · 记账闭环模型（独立键 [StorageKeys.ledgerBudget]；版本 1）
// ----------------------------------------------------------------------------
// · 预算（自然月 / 自定义周期）+ 订阅/固定支出 + 待确认账单**同信封** →
//   删除订阅连带其待确认账单在**同一提交**内原子完成；
// · **中性呈现、不评价消费**：预算只存金额，不存任何评价/建议文案；
// · **PRD 排除项松动点（已裁决：选 A，2026-12-10）**：仍排除消费评价与
//   消费建议（见主设计文档第六章 §2.0）。
// ============================================================================

/// 一条预算（金额**分**存储；唯一键是 [monthKey]，即「周期键」）。
///
/// · 自然月（[periodType] = `month`，缺省）：[monthKey] = `YYYY-MM`；
/// · 自定义周期（[periodType] = `custom`）：[monthKey] = `起..止`
///   （由 [periodStart] / [periodEnd] 拼成，口径见
///   `core_logic/ledger/budget.dart` 的 `budgetCustomPeriodKey`）。
///
/// ⚠️ 读侧兼容：旧信封没有周期字段 → `periodType` 按 `month` 读，
///   起止为空串（信封版本保持 **1**，不迁移）。
class MonthlyBudget {
  /// 构造预算。
  const MonthlyBudget({
    required this.monthKey,
    required this.amountCents,
    this.periodType = 'month',
    this.periodStart = '',
    this.periodEnd = '',
  });

  /// 周期键（自然月 = 月份 `YYYY-MM`；自定义周期 = `起..止`）。
  final String monthKey;

  /// 预算金额（分；> 0）。
  final int amountCents;

  /// 周期类型：`month` 自然月 / `custom` 自定义起止。
  final String periodType;

  /// 自定义周期的开始日期（`YYYY-MM-DD`；自然月时为空串）。
  final String periodStart;

  /// 自定义周期的结束日期（`YYYY-MM-DD`；自然月时为空串）。
  final String periodEnd;

  /// 存储形态。
  Map<String, dynamic> toMap() => <String, dynamic>{
    'monthKey': monthKey,
    'amountCents': amountCents,
    'periodType': periodType,
    if (periodStart.isNotEmpty) 'periodStart': periodStart,
    if (periodEnd.isNotEmpty) 'periodEnd': periodEnd,
  };

  /// 存储形态 → 模型（**缺周期字段 → 按自然月读**，向后兼容）。
  static MonthlyBudget fromMap(Map<String, dynamic> map) {
    final periodType = map['periodType'];
    final periodStart = map['periodStart'];
    final periodEnd = map['periodEnd'];
    return MonthlyBudget(
      monthKey: map['monthKey'] as String? ?? '',
      amountCents: map['amountCents'] is num
          ? (map['amountCents']! as num).toInt()
          : 0,
      periodType: periodType is String ? periodType : 'month',
      periodStart: periodStart is String ? periodStart : '',
      periodEnd: periodEnd is String ? periodEnd : '',
    );
  }
}

/// 一版扣款规则。起始日包含当天，空串表示沿用首次扣款锚点。
class SubscriptionRule {
  /// 构造规则快照。
  const SubscriptionRule({
    required this.name,
    required this.amountCents,
    required this.categoryId,
    required this.period,
    required this.dayOfMonth,
    required this.startMonthKey,
    this.effectiveFrom = '',
    this.firstDueDate = '',
  });

  /// 复制规则字段，避免把整条订阅及其历史嵌套写入。
  SubscriptionRule.snapshot(SubscriptionRule rule)
    : name = rule.name,
      amountCents = rule.amountCents,
      categoryId = rule.categoryId,
      period = rule.period,
      dayOfMonth = rule.dayOfMonth,
      startMonthKey = rule.startMonthKey,
      effectiveFrom = rule.effectiveFrom,
      firstDueDate = rule.firstDueDate;

  /// 本版扣款规则的生效日期。
  final String effectiveFrom;

  /// 名称（1~30 码点，单行；校验在命令层）。
  final String name;

  /// 每期金额（分；> 0）。
  final int amountCents;

  /// 入账分类 id（**固定 16 类中的支出类**；默认 `otherExpense`）。
  final String categoryId;

  /// 周期：`monthly` / `quarterly` / `yearly` / `weekly`。
  final String period;

  /// 每周订阅的首期到期日（`YYYY-MM-DD`；其余周期为空串）。
  ///
  /// 周订阅按它 + 7 天枚举到期点；`startMonthKey` / `dayOfMonth` 由它派生，
  /// 只为旧读侧兼容保留。
  final String firstDueDate;

  /// 每期扣款日（1~31；超当月天数按月末钳制，见 budget.dart）。
  final int dayOfMonth;

  /// 首次扣款月（`YYYY-MM`；登记时由用户指定，是周期锚点——
  /// 扣款月按它算，不取登记月）。
  final String startMonthKey;

  /// 单独保存规则，不嵌套旧版本。
  Map<String, dynamic> toMap() => <String, dynamic>{
    if (effectiveFrom.isNotEmpty) 'effectiveFrom': effectiveFrom,
    'name': name,
    'amountCents': amountCents,
    'categoryId': categoryId,
    'period': period,
    'dayOfMonth': dayOfMonth,
    'startMonthKey': startMonthKey,
    if (firstDueDate.isNotEmpty) 'firstDueDate': firstDueDate,
  };

  /// 从已校验的存储数据读取规则。
  static SubscriptionRule fromMap(Map<String, dynamic> map) => SubscriptionRule(
    effectiveFrom: map['effectiveFrom'] as String? ?? '',
    name: map['name'] as String? ?? '',
    amountCents: (map['amountCents'] as num?)?.toInt() ?? 0,
    categoryId: map['categoryId'] as String? ?? '',
    period: map['period'] as String? ?? '',
    dayOfMonth: (map['dayOfMonth'] as num?)?.toInt() ?? 0,
    startMonthKey: map['startMonthKey'] as String? ?? '',
    firstDueDate: map['firstDueDate'] as String? ?? '',
  );
}

/// 订阅登记。最新规则仍平铺保存，旧数据缺少历史时无需迁移。
class Subscription extends SubscriptionRule {
  /// 构造订阅登记。
  const Subscription({
    required this.id,
    required super.name,
    required super.amountCents,
    required super.categoryId,
    required super.period,
    required super.dayOfMonth,
    required super.startMonthKey,
    required this.active,
    required this.createdAt,
    super.effectiveFrom,
    super.firstDueDate,
    this.history = const [],
  });

  /// 将规则和订阅身份合并。
  Subscription.withRule({
    required this.id,
    required this.active,
    required this.createdAt,
    required this.history,
    required SubscriptionRule rule,
  }) : super.snapshot(rule);

  /// 订阅 id。
  final String id;

  /// 旧规则按生效日升序排列。
  final List<SubscriptionRule> history;

  /// 暂停时不生成账单。
  final bool active;

  /// 创建时刻（毫秒）。
  final int createdAt;

  /// 取扣款当日的规则，历史缺失时保留旧版的生效日限制。
  SubscriptionRule? ruleOn(String date) {
    if (date.compareTo(effectiveFrom) >= 0) return this;
    for (final rule in history.reversed) {
      if (date.compareTo(rule.effectiveFrom) >= 0) return rule;
    }
    return null;
  }

  /// 替换本日仍未生效的编辑，只为已经生效的规则留一份快照。
  Subscription revised(SubscriptionRule next) => Subscription.withRule(
    id: id,
    active: active,
    createdAt: createdAt,
    rule: next,
    history: [
      for (final rule in history)
        if (rule.effectiveFrom.compareTo(next.effectiveFrom) < 0) rule,
      if (effectiveFrom.compareTo(next.effectiveFrom) < 0)
        SubscriptionRule.snapshot(this),
    ],
  );

  @override
  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    ...super.toMap(),
    if (history.isNotEmpty) 'history': history.map((r) => r.toMap()).toList(),
    'active': active,
    'createdAt': createdAt,
  };

  /// 存储形态 → 模型。
  static Subscription fromMap(Map<String, dynamic> map) =>
      Subscription.withRule(
        rule: SubscriptionRule.fromMap(map),
        history: [
          for (final item in map['history'] as List<dynamic>? ?? const [])
            SubscriptionRule.fromMap(item as Map<String, dynamic>),
        ],
        id: map['id'] as String? ?? '',
        active: map['active'] == true,
        createdAt: (map['createdAt'] as num?)?.toInt() ?? 0,
      );
}

/// 一条待确认账单（订阅每月生成一条；**用户确认才入账**，绝不静默记账）。
class PendingBill {
  /// 构造待确认账单。
  const PendingBill({
    required this.id,
    required this.subscriptionId,
    required this.monthKey,
    required this.dueDateKey,
    required this.amountCents,
    required this.status,
    required this.createdAt,
    this.subscriptionName = '',
    this.subscriptionStartMonth = '',
    this.categoryId = '',
    this.ledgerEntryId,
    this.confirmedAt,
  });

  /// 账单 id（确定性：`bill_<订阅 id>_<月份>` → 每月只生成一条）。
  final String id;

  /// 出账时的分类，旧账单为空。
  final String categoryId;

  /// 出账时的订阅名，旧账单为空。
  final String subscriptionName;

  /// 出账规则的首次扣款月，旧账单为未知。
  final String subscriptionStartMonth;

  /// 所属订阅 id。
  final String subscriptionId;

  /// 账单月份（`YYYY-MM`）。
  final String monthKey;

  /// 扣款日（`YYYY-MM-DD`；只在该日到达后才生成）。
  final String dueDateKey;

  /// 金额（分；生成时抄订阅当时的金额）。
  final int amountCents;

  /// 状态：`pending` 待确认 / `deferred` 已延后 / `confirmed` 已确认入账 /
  /// `dismissed` 已忽略。
  final String status;

  /// 生成时刻（毫秒）。
  final int createdAt;

  /// 确认入账后对应的账目 id（未确认时为 null；重试时凭它防重记）。
  final String? ledgerEntryId;

  /// 确认时刻（毫秒；未确认时为 null）。
  final int? confirmedAt;

  /// 按实际扣款日归属。旧版跨月周账单的原始月份保留在 [monthKey]。
  String get dueMonth =>
      dueDateKey.length >= 7 ? dueDateKey.substring(0, 7) : monthKey;

  /// 是否待确认。
  bool get isPending => status == 'pending';

  /// 是否已确认入账。
  bool get isConfirmed => status == 'confirmed';

  /// 是否已延后（用户点了稍后处理；仍在账单里，可手动恢复）。
  bool get isDeferred => status == 'deferred';

  /// 存储形态。
  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    if (categoryId.isNotEmpty) 'categoryId': categoryId,
    if (subscriptionName.isNotEmpty) 'subscriptionName': subscriptionName,
    if (subscriptionStartMonth.isNotEmpty)
      'subscriptionStartMonth': subscriptionStartMonth,
    'subscriptionId': subscriptionId,
    'monthKey': monthKey,
    'dueDateKey': dueDateKey,
    'amountCents': amountCents,
    'status': status,
    'createdAt': createdAt,
    if (ledgerEntryId != null) 'ledgerEntryId': ledgerEntryId,
    if (confirmedAt != null) 'confirmedAt': confirmedAt,
  };

  /// 存储形态 → 模型。
  static PendingBill fromMap(Map<String, dynamic> map) => PendingBill(
    subscriptionName: map['subscriptionName'] as String? ?? '',
    subscriptionStartMonth: map['subscriptionStartMonth'] as String? ?? '',
    categoryId: map['categoryId'] as String? ?? '',
    id: map['id'] as String? ?? '',
    subscriptionId: map['subscriptionId'] as String? ?? '',
    monthKey: map['monthKey'] as String? ?? '',
    dueDateKey: map['dueDateKey'] as String? ?? '',
    amountCents: map['amountCents'] is num
        ? (map['amountCents']! as num).toInt()
        : 0,
    status: map['status'] as String? ?? '',
    createdAt: map['createdAt'] is num ? (map['createdAt']! as num).toInt() : 0,
    ledgerEntryId: map['ledgerEntryId'] is String
        ? map['ledgerEntryId'] as String
        : null,
    confirmedAt: map['confirmedAt'] is num
        ? (map['confirmedAt']! as num).toInt()
        : null,
  );
}

/// 记账闭环信封（独立键 [StorageKeys.ledgerBudget]；版本 1）。
class LedgerBudgetEnvelope {
  /// 构造记账闭环信封。
  const LedgerBudgetEnvelope({
    required this.version,
    required this.budgets,
    required this.subscriptions,
    required this.bills,
    required this.updatedAt,
  });

  /// 信封结构版本（当前 **1**）。
  final int version;

  /// 预算列表（`monthKey` = 周期键唯一；自然月 `YYYY-MM` / 自定义 `起..止`）。
  final List<MonthlyBudget> budgets;

  /// 订阅登记列表。
  final List<Subscription> subscriptions;

  /// 待确认账单列表（`id` 唯一；`(subscriptionId, monthKey)` 唯一）。
  final List<PendingBill> bills;

  /// 存储写入时刻。
  final int updatedAt;
}
