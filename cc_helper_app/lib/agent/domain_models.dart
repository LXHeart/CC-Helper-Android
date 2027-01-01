import '../core_logic/sleep/device_timing.dart';

// ============================================================================
// agent/domain_models.dart —— 工具层领域模型
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §3~§7（各模块字段 / 校验 / 状态迁移）
//       + docs/android/architecture/development-plan.md §3 C-1（信封契约口径）
//
// 【与 C-1 信封的关系】
//   本文件是**工具层**的领域模型（工具只认这一层），与 `lib/storage/` 的
//   C-1 信封 DTO **解耦**：批 2 过渡期由 `in_memory_data.dart` 提供实现，
//   L1 实例的真实信封实现就绪后，由适配器把本层模型映射到 C-1 字段
//   （字段名与版本口径照搬 C-1，不新造第二套字段名）。
//   映射口径登记：
//     · 录入来源 [RecordSource.manual] → C-1 `EntrySource.manual`；
//     · 录入来源 [RecordSource.voice]  → C-1 `EntrySource.voice`；
//     · 录入来源 [RecordSource.chat]   → L1 来源串 `'chat'`（AD-039①：打字
//       对话轮产物；C-1 `EntrySource` 枚举首期未扩，落库为来源串）；
//     · 金额一律**分**存储（`amountCents`），日期一律 `YYYY-MM-DD` 业务归属；
//     · `image` 仅读侧容忍，**写侧首期不产生**（agent-tools §8）。
//
// 【纪律】
//   · 纯 Dart、零 Flutter 依赖（可被纯 Dart 单测消费）；
//   · 数值口径取确定性算法，工具层**不自算统计叙述**（agent-tools §8）。
// ============================================================================

/// 录入来源。
///
/// ⚠️ **AD-039①** 修订 agent-tools §8「写侧首期仅 `manual` / `voice`」：
///   增加第三值 `chat`——打字对话轮产生的业务数据落库 `source=chat`；
///   语音发起轮仍记 `voice`（AD-011 / AD-012 口径不变）；
///   表单 / 数据中心录入仍 `manual`。存量数据不迁移。
enum RecordSource {
  /// 键盘文本录入（表单 / 数据中心等**非对话**入口；对话轮打字记 [chat]）。
  manual,

  /// 语音发起录入（语音稿经输入框编辑后仍记 voice；整段清空后按新通道重判）。
  voice,

  /// 对话轮录入（AD-039①：聊天里打字发送 → 工具写侧落库为「对话」）。
  chat,

  /// 通过 Android Health Connect 同步的设备记录。
  device,
}

/// 收支方向。
enum LedgerDirection {
  /// 支出。
  out,

  /// 收入。
  income,
}

/// 记账条目（金额**分**存储；`dateKey` 为业务归属日期）。
class LedgerRecord {
  /// 构造记账条目。
  const LedgerRecord({
    required this.id,
    required this.amountCents,
    required this.direction,
    required this.categoryId,
    required this.categoryName,
    required this.dateKey,
    this.note = '',
    this.source = RecordSource.manual,
    this.edited = false,
    this.images = const <String>[],
  });

  /// 条目 id。
  final String id;

  /// 金额（分）。
  final int amountCents;

  /// 收支方向。
  final LedgerDirection direction;

  /// 分类 id（固定 16 类，不可自定义）。
  final String categoryId;

  /// 分类名（展示用）。
  final String categoryName;

  /// 业务归属日期（`YYYY-MM-DD`）。
  final String dateKey;

  /// 备注。
  final String note;

  /// 录入来源。
  final RecordSource source;

  /// 是否被编辑过（编辑保留 source，置 `edited=true`）。
  final bool edited;

  /// 本机记录图片引用（最多三张；只存应用私有文件名）。
  final List<String> images;

  /// 复制一份并替换给定字段。
  LedgerRecord copyWith({
    int? amountCents,
    LedgerDirection? direction,
    String? categoryId,
    String? categoryName,
    String? dateKey,
    String? note,
    RecordSource? source,
    bool? edited,
    List<String>? images,
  }) {
    return LedgerRecord(
      id: id,
      amountCents: amountCents ?? this.amountCents,
      direction: direction ?? this.direction,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      dateKey: dateKey ?? this.dateKey,
      note: note ?? this.note,
      source: source ?? this.source,
      edited: edited ?? this.edited,
      images: images ?? this.images,
    );
  }
}

/// 保质期分类。
class ExpiryCategory {
  /// 构造分类。
  const ExpiryCategory({required this.id, required this.name});

  /// 分类 id。
  final String id;

  /// 分类名（1–10 字，唯一）。
  final String name;
}

/// 保质期物品（三组日期：生产+保质期 / 开封+开封后期限 / 直填到期日）。
class ExpiryRecord {
  /// 构造物品。
  const ExpiryRecord({
    required this.id,
    required this.name,
    required this.categoryId,
    required this.categoryName,
    this.productionDate,
    this.shelfLifeValue,
    this.shelfLifeUnit,
    this.openDate,
    this.openLifeValue,
    this.openLifeUnit,
    this.directExpiryDate,
    this.ackAt,
    this.handledAt,
    this.createdAt = '',
    this.images = const <String>[],
  });

  /// 物品 id。
  final String id;

  /// 物品名（1–30 字）。
  final String name;

  /// 分类 id。
  final String categoryId;

  /// 分类名。
  final String categoryName;

  /// 生产日期（`YYYY-MM-DD`）。
  final String? productionDate;

  /// 保质期数值。
  final int? shelfLifeValue;

  /// 保质期单位（`y` / `m` / `d`）。
  final String? shelfLifeUnit;

  /// 开封日期。
  final String? openDate;

  /// 开封后期限数值。
  final int? openLifeValue;

  /// 开封后期限单位。
  final String? openLifeUnit;

  /// 直填到期日。
  final String? directExpiryDate;

  /// 「先别提醒」的置位时刻（非空 = 已静默）。
  final String? ackAt;

  /// 「已处理」时刻（非空 = 终局归档，退出统计与提醒）。
  final String? handledAt;

  /// 创建时刻。
  final String createdAt;

  /// 本机记录图片引用（最多三张；只存应用私有文件名）。
  final List<String> images;

  /// 对照用户选择时的物品版本，日期、归属、处理状态或图片变化均须重新核对。
  bool sameVersion(ExpiryRecord other) =>
      id == other.id &&
      name == other.name &&
      categoryId == other.categoryId &&
      categoryName == other.categoryName &&
      productionDate == other.productionDate &&
      shelfLifeValue == other.shelfLifeValue &&
      shelfLifeUnit == other.shelfLifeUnit &&
      openDate == other.openDate &&
      openLifeValue == other.openLifeValue &&
      openLifeUnit == other.openLifeUnit &&
      directExpiryDate == other.directExpiryDate &&
      ackAt == other.ackAt &&
      handledAt == other.handledAt &&
      createdAt == other.createdAt &&
      images.length == other.images.length &&
      images.asMap().entries.every(
        (entry) => other.images[entry.key] == entry.value,
      );

  /// 复制一份并替换给定字段。
  ExpiryRecord copyWith({
    String? name,
    String? categoryId,
    String? categoryName,
    String? productionDate,
    int? shelfLifeValue,
    String? shelfLifeUnit,
    String? openDate,
    int? openLifeValue,
    String? openLifeUnit,
    String? directExpiryDate,
    String? ackAt,
    String? handledAt,
    bool clearAckAt = false,
    bool clearHandledAt = false,
    List<String>? images,
  }) {
    return ExpiryRecord(
      id: id,
      name: name ?? this.name,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      productionDate: productionDate ?? this.productionDate,
      shelfLifeValue: shelfLifeValue ?? this.shelfLifeValue,
      shelfLifeUnit: shelfLifeUnit ?? this.shelfLifeUnit,
      openDate: openDate ?? this.openDate,
      openLifeValue: openLifeValue ?? this.openLifeValue,
      openLifeUnit: openLifeUnit ?? this.openLifeUnit,
      directExpiryDate: directExpiryDate ?? this.directExpiryDate,
      ackAt: clearAckAt ? null : (ackAt ?? this.ackAt),
      handledAt: clearHandledAt ? null : (handledAt ?? this.handledAt),
      createdAt: createdAt,
      images: images ?? this.images,
    );
  }
}

/// 物品三态统计（口径同首页统计卡）。
class ExpiryCounts {
  /// 构造三态计数。
  const ExpiryCounts({
    required this.expired,
    required this.expiring,
    required this.managed,
    required this.invalid,
  });

  /// 已过期数。
  final int expired;

  /// 即将到期数（0 ≤ 剩余 ≤ 阈值）。
  final int expiring;

  /// 时间充足数。
  final int managed;

  /// 日期无效数（三组皆空 → `invalid`，不计入统计卡）。
  final int invalid;
}

/// 待办任务。
class TodoRecord {
  /// 构造待办任务。
  const TodoRecord({
    required this.id,
    required this.title,
    this.note = '',
    this.dueDate,
    this.repeat,
    this.source = RecordSource.manual,
    this.createdAt = 0,
    this.completedAt,
    this.dueTime,
    this.reminder,
    this.estimatedMinutes,
    this.images = const <String>[],
  });

  /// 任务 id。
  final String id;

  /// 标题（1–50 字）。
  final String title;

  /// 备注（≤200 字）。
  final String note;

  /// 到期日（`YYYY-MM-DD`；可空 = 没定日期）。
  final String? dueDate;

  /// 重复规则（`none` / `daily` / `weekly` / `monthly` / `yearly`；可空 = 不重复）。
  final String? repeat;

  /// 录入来源。
  final RecordSource source;

  /// 创建时刻（毫秒）。
  final int createdAt;

  /// 完成时刻（毫秒；未完成为 null）。
  final int? completedAt;

  /// 截止时刻（批 9 v2 · `HH:mm`；null = 仅日期任务，≠ 当日 00:00 截止）。
  final String? dueTime;

  /// 提醒配置（批 9 v2；null = 未配置（迁移语义，不激活）；显式关闭存
  /// `{mode:'off'}` —— 与 null 区分保存，U16）。形状见 `todoNormalizeReminder`。
  final Map<String, dynamic>? reminder;

  /// 预估时长（分钟；`5`–`480`、步进 `5`，写侧校验）。
  ///
  /// **`null` = 未填**——不伪装默认值（不用 0 / 30 之类占位）。
  /// 有 [dueTime] 时待办占据 `[dueTime − estimatedMinutes, dueTime]`；
  /// 无 [dueTime] 时只参与空闲合计，不参与冲突检测（设计 §3.2 / B7）。
  final int? estimatedMinutes;

  /// 本机记录图片引用（最多三张；只存应用私有文件名）。
  final List<String> images;

  /// 复制一份并替换给定字段。
  TodoRecord copyWith({
    String? title,
    String? note,
    String? dueDate,
    String? repeat,
    RecordSource? source,
    int? completedAt,
    bool clearCompletedAt = false,
    String? dueTime,
    bool clearDueTime = false,
    Map<String, dynamic>? reminder,
    bool clearReminder = false,
    int? estimatedMinutes,
    bool clearEstimatedMinutes = false,
    List<String>? images,
  }) {
    return TodoRecord(
      id: id,
      title: title ?? this.title,
      note: note ?? this.note,
      dueDate: dueDate ?? this.dueDate,
      repeat: repeat ?? this.repeat,
      source: source ?? this.source,
      createdAt: createdAt,
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
      dueTime: clearDueTime ? null : (dueTime ?? this.dueTime),
      reminder: clearReminder ? null : (reminder ?? this.reminder),
      estimatedMinutes: clearEstimatedMinutes
          ? null
          : (estimatedMinutes ?? this.estimatedMinutes),
      images: images ?? this.images,
    );
  }
}

/// 体重记录（克存储；`unit` 为该记录自身的录入单位，编辑口径 B1.7）。
class WeightEntry {
  /// 构造体重记录。
  const WeightEntry({
    required this.id,
    required this.grams,
    required this.dateKey,
    this.note = '',
    this.unit = 'kg',
    this.source = RecordSource.manual,
    this.edited = false,
    this.createdAt = 0,
  });

  /// 记录 id。
  final String id;

  /// 创建时间，旧记录缺省为 0。
  final int createdAt;

  /// 体重（克）。
  final int grams;

  /// 记录日期（`YYYY-MM-DD`）。
  final String dateKey;

  /// 备注。
  final String note;

  /// 录入单位（`kg` / `jin` / `lb`）。
  final String unit;

  /// 录入来源。
  final RecordSource source;

  /// 是否被编辑过。
  final bool edited;

  /// 复制一份并替换给定字段。
  WeightEntry copyWith({
    String? id,
    int? createdAt,
    int? grams,
    String? dateKey,
    String? note,
    String? unit,
    RecordSource? source,
    bool? edited,
  }) {
    return WeightEntry(
      id: id ?? this.id,
      grams: grams ?? this.grams,
      createdAt: createdAt ?? this.createdAt,
      dateKey: dateKey ?? this.dateKey,
      note: note ?? this.note,
      unit: unit ?? this.unit,
      source: source ?? this.source,
      edited: edited ?? this.edited,
    );
  }
}

/// 睡眠记录（P1-4；`date` = **起床日期**；时长分钟由起止时刻跨午夜换算）。
class SleepEntry {
  /// 构造睡眠记录。
  const SleepEntry({
    required this.id,
    required this.dateKey,
    required this.bedtime,
    required this.wakeTime,
    required this.minutes,
    this.note = '',
    this.source = RecordSource.manual,
    this.edited = false,
    this.createdAt = 0,
    this.deviceTiming,
  });

  /// 记录 id。
  final String id;

  /// 设备记录的时间来源。
  final DeviceSleepTiming? deviceTiming;

  /// 起床日期（`YYYY-MM-DD`）。
  final String dateKey;

  /// 入睡时刻（`HH:mm`）。
  final String bedtime;

  /// 起床时刻（`HH:mm`）。
  final String wakeTime;

  /// 睡眠时长（分钟；30 ~ 960）。
  final int minutes;

  /// 备注。
  final String note;

  /// 录入来源。
  final RecordSource source;

  /// 是否被编辑过。
  final bool edited;

  /// 创建时刻（毫秒）。
  final int createdAt;

  /// 复制一份并替换给定字段。
  SleepEntry copyWith({
    String? dateKey,
    String? bedtime,
    String? wakeTime,
    int? minutes,
    String? note,
    RecordSource? source,
    bool? edited,
    int? createdAt,
  }) {
    return SleepEntry(
      id: id,
      dateKey: dateKey ?? this.dateKey,
      bedtime: bedtime ?? this.bedtime,
      wakeTime: wakeTime ?? this.wakeTime,
      minutes: minutes ?? this.minutes,
      note: note ?? this.note,
      source: source ?? this.source,
      edited: edited ?? this.edited,
      createdAt: createdAt ?? this.createdAt,
      deviceTiming: deviceTiming,
    );
  }
}

/// 体重模块设置（身高 / 目标体重 / 显示单位）。
class WeightProfile {
  /// 构造体重设置。
  const WeightProfile({
    this.unit = 'kg',
    this.precision = 1,
    this.heightCm,
    this.targetWeightKg,
    this.targetDate,
  });

  /// 显示单位（`kg` / `jin` / `lb`）。
  final String unit;

  /// 小数位精度。
  final int precision;

  /// 身高（厘米；null = 未设 → BMI 无法计算，TOOL-AC-17）。
  final double? heightCm;

  /// 目标体重（公斤）。
  final double? targetWeightKg;

  /// 目标日期。
  final String? targetDate;

  /// 复制一份并替换给定字段。
  WeightProfile copyWith({
    String? unit,
    int? precision,
    double? heightCm,
    double? targetWeightKg,
    String? targetDate,
    bool clearHeight = false,
    bool clearTargetWeight = false,
    bool clearTargetDate = false,
  }) {
    return WeightProfile(
      unit: unit ?? this.unit,
      precision: precision ?? this.precision,
      heightCm: clearHeight ? null : (heightCm ?? this.heightCm),
      targetWeightKg: clearTargetWeight
          ? null
          : (targetWeightKg ?? this.targetWeightKg),
      targetDate: clearTargetDate ? null : (targetDate ?? this.targetDate),
    );
  }
}

/// kit 计算结果（纯计算输出；文本进出）。
class KitOutcome {
  /// 构造计算结果。
  const KitOutcome({
    required this.ok,
    required this.value,
    this.note,
    this.error,
  });

  /// 是否成功。
  final bool ok;

  /// 结果文本（成功时）。
  final String value;

  /// 补充说明（口径 / 换算披露）。
  final String? note;

  /// 失败原因（失败时）。
  final String? error;
}

/// 日程事件（工具层领域模型；P1-1）。
///
/// 与 `storage.ScheduleEvent` 同构、字段同名：工具层只认这一层，
/// 由 [ScheduleRepository] 的实现方做映射（与 todo 的领域模型 / 信封
/// DTO 解耦口径一致）。提醒形状与待办同一份（`todoNormalizeReminder`）。
class ScheduleRecord {
  /// 构造日程事件。
  const ScheduleRecord({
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
    this.source = RecordSource.manual,
    this.createdAt = 0,
    this.updatedAt = 0,
    this.estimatedMinutes,
    this.images = const <String>[],
  });

  /// 事件 id。
  final String id;

  /// 标题（1–50 字）。
  final String title;

  /// 开始日期（`YYYY-MM-DD`）。
  final String startDate;

  /// 开始时刻（`HH:mm`；null = 全天事件）。
  final String? startTime;

  /// 结束日期（`YYYY-MM-DD`；可空）。
  final String? endDate;

  /// 结束时刻（`HH:mm`；可空）。
  final String? endTime;

  /// 地点（可空）。
  final String? location;

  /// 备注（≤200 字）。
  final String note;

  /// 重复规则（`none` / `daily` / `weekly` / `monthly` / `yearly`；可空）。
  final String? repeat;

  /// 提醒配置（待办同形；null = 未配置 → 不提醒）。
  final Map<String, dynamic>? reminder;

  /// 关联待办 id（可空）。
  final String? linkedTodoId;

  /// 关联物品 id（可空）。
  final String? linkedExpiryId;

  /// 录入来源。
  final RecordSource source;

  /// 创建时刻（毫秒）。
  final int createdAt;

  /// 最近更新时刻（毫秒）。
  final int updatedAt;

  /// 预估时长（分钟；null = 未填）。
  final int? estimatedMinutes;

  /// 本机记录图片引用（最多三张；只存应用私有文件名）。
  final List<String> images;

  /// 复制一份并替换给定字段。
  ScheduleRecord copyWith({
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
    RecordSource? source,
    int? updatedAt,
    int? estimatedMinutes,
    bool clearEstimatedMinutes = false,
    List<String>? images,
  }) {
    return ScheduleRecord(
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
      source: source ?? this.source,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      estimatedMinutes: clearEstimatedMinutes
          ? null
          : (estimatedMinutes ?? this.estimatedMinutes),
      images: images ?? this.images,
    );
  }
}
