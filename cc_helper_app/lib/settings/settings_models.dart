// ============================================================================
// settings/ · 设置页数据模型（**只放状态与常量**，不含控件与副作用）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/aux-ui.md §2（设置页八分组）
//       + docs/design/design-spec.md §3（设置页结构与布局）
//       + docs/android/architecture/development-plan.md §4 批 3
//
// 【口径】
//   · 设置页**不产生任何业务记录**（aux-ui §2 定位）→ 这里只有偏好与阈值；
//   · 单位切换 = **显示换算不重算**（aux-ui §2）→ 体重记录里的克数不动；
//   · 密钥**只在本机**、界面**只显示掩码**（OV-7 / AF-3 备份排除）；
//   · 读不出来就说读不出来（OV-3）→ 状态里有 [loadError]，不伪装成默认值。
//
// 【导出反馈口径（D-B7-03）】
//   · 通道结果分**三态**：成功 / **用户取消** / 调起失败（**不归并**）；
//   · **用户取消不是错误** → 中性文案 + **不走危险色**（不能说「没能调起来」）；
//   · 失败 / 无法确认 → 如实失败文案 + 危险色（OV-2 不假报成功）。
// ============================================================================

import '../storage/backup.dart';

/// 界面语言（**首期仅中文**；对话语言跟随界面语言，OQ-05）。
enum InterfaceLanguage {
  /// 简体中文。
  chinese('zh', '中文');

  const InterfaceLanguage(this.code, this.label);

  /// 语言代码（写进轻偏好）。
  final String code;

  /// 语言显示名。
  final String label;

  /// 由代码取语言（**不认识的一律回落中文**，不猜）。
  static InterfaceLanguage fromCode(String? code) {
    for (final item in InterfaceLanguage.values) {
      if (item.code == code) return item;
    }
    return InterfaceLanguage.chinese;
  }
}

/// 临期阈值的合法取值（**闭集**，照搬 storage 层的 `storageThresholdSet`）。
const List<int> kExpiryThresholdOptions = <int>[3, 7, 15, 30];

/// 临期阈值默认值（expiry PRD §7.3）。
const int kDefaultExpiryThresholdDays = 7;

/// 临期阈值**合法闭集解析**（**唯一口径**：前台 `SettingsStore.threshold` 与
/// 后台 isolate 的运行时设置共用；脏值 → 默认 7）。
///
/// ⚠️ **批 6 · C-B6-03**：后台扫描原先直读信封原始值 → 与前台的闭集校验分叉
///   （脏值会让预排档位算成 `T12` 之类）→ 现在**同一处解析**。
int resolveExpiryThreshold(Object? raw) {
  if (raw is num && kExpiryThresholdOptions.contains(raw.toInt())) {
    return raw.toInt();
  }
  return kDefaultExpiryThresholdDays;
}

/// 体重显示单位的合法取值（kg / 斤 / lb；照搬 L1 `weightUnits`）。
const List<String> kWeightUnitOptions = <String>['kg', 'jin', 'lb'];

/// 体重单位的显示名。
String weightUnitLabel(String unit) {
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

/// 免打扰时段默认值（proactive §1.2：22:00–08:00）。
const String kDefaultDndStart = '22:00';

/// 免打扰时段默认值（结束）。
const String kDefaultDndEnd = '08:00';

/// 应用版本（**与 pubspec.yaml 的 version 保持一致**；改动时两处同步）。
const String kAppVersion = '0.1.0';

/// 设置页状态（**从信封 / 偏好 / 密钥文件读出的真实值**）。
///
/// ⚠️ 本类**只描述「现在是什么」**，不描述「怎么改」——写入动作在
///   `settings_controller.dart`，落盘纪律在 `settings_store.dart`。
class SettingsState {
  /// 构造设置状态。
  const SettingsState({
    required this.loading,
    this.loadError,
    this.keyConfigured = false,
    this.keyMask,
    this.threshold = kDefaultExpiryThresholdDays,
    this.notifyEnabled = true,
    this.dndEnabled = false,
    this.dndStart = kDefaultDndStart,
    this.dndEnd = kDefaultDndEnd,
    this.briefingEnabled = true,
    this.todoSoundDefault = 'silent',
    this.weightUnit = 'kg',
    this.heightCm,
    this.targetWeightKg,
    this.targetDate,
    this.language = InterfaceLanguage.chinese,
    this.busy = false,
    this.actionError,
  });

  /// 是否仍在读取（**加载态 ≠ 空态**，ux-spec 铁律 1）。
  final bool loading;

  /// 读取失败原因（**非空 = 读不出来**，界面据此显示失败态而不是默认值）。
  final String? loadError;

  /// 是否已配置密钥。
  final bool keyConfigured;

  /// 密钥掩码（**永不回显明文**，OV-7）。
  final String? keyMask;

  /// 临期阈值（天；3/7/15/30）。
  final int threshold;

  /// 到期提醒总开关。
  final bool notifyEnabled;

  /// 免打扰开关。
  final bool dndEnabled;

  /// 免打扰开始（`HH:mm`）。
  final String dndStart;

  /// 免打扰结束（`HH:mm`）。
  final String dndEnd;

  /// 今日简报开关（默认开，AD-008）。
  final bool briefingEnabled;

  /// todo 提醒 · **全局默认提醒方式**（批 9 S5 · AD-018：`silent` / `sound`；
  ///   未设置默认静默，U12；单条配置可覆盖）。
  final String todoSoundDefault;

  /// 体重显示单位（kg / jin / lb）。
  final String weightUnit;

  /// 身高（厘米；null = 未设）。
  final double? heightCm;

  /// 目标体重（公斤；null = 未设）。
  final double? targetWeightKg;

  /// 目标日期（`YYYY-MM-DD`；null = 未设）。
  final String? targetDate;

  /// 界面语言。
  final InterfaceLanguage language;

  /// 是否正在写入（**写入期间禁用重复操作**）。
  final bool busy;

  /// 最近一次写入失败的原因（**失败不假报成功**，OV-2）。
  final String? actionError;

  /// 复制一份并替换给定字段。
  SettingsState copyWith({
    bool? loading,
    String? loadError,
    bool? keyConfigured,
    String? keyMask,
    bool clearKeyMask = false,
    int? threshold,
    bool? notifyEnabled,
    bool? dndEnabled,
    String? dndStart,
    String? dndEnd,
    bool? briefingEnabled,
    String? todoSoundDefault,
    String? weightUnit,
    double? heightCm,
    double? targetWeightKg,
    String? targetDate,
    InterfaceLanguage? language,
    bool? busy,
    String? actionError,
    bool clearLoadError = false,
    bool clearActionError = false,
    bool clearHeight = false,
    bool clearTargetWeight = false,
    bool clearTargetDate = false,
  }) {
    return SettingsState(
      loading: loading ?? this.loading,
      loadError: clearLoadError ? null : (loadError ?? this.loadError),
      keyConfigured: keyConfigured ?? this.keyConfigured,
      keyMask: clearKeyMask ? null : (keyMask ?? this.keyMask),
      threshold: threshold ?? this.threshold,
      notifyEnabled: notifyEnabled ?? this.notifyEnabled,
      dndEnabled: dndEnabled ?? this.dndEnabled,
      dndStart: dndStart ?? this.dndStart,
      dndEnd: dndEnd ?? this.dndEnd,
      briefingEnabled: briefingEnabled ?? this.briefingEnabled,
      todoSoundDefault: todoSoundDefault ?? this.todoSoundDefault,
      weightUnit: weightUnit ?? this.weightUnit,
      heightCm: clearHeight ? null : (heightCm ?? this.heightCm),
      targetWeightKg: clearTargetWeight ? null : (targetWeightKg ?? this.targetWeightKg),
      targetDate: clearTargetDate ? null : (targetDate ?? this.targetDate),
      language: language ?? this.language,
      busy: busy ?? this.busy,
      actionError: clearActionError ? null : (actionError ?? this.actionError),
    );
  }
}

/// **导出通道的呈现级反馈**（**文案 + 是否告警**；D-B7-03）。
///
/// ⚠️ **为什么要有这一层**：通道层只给「成 / 不成 + 原因码」，**界面文案**
///   是**另一层的事** → 两层分开才谈得上「用户取消」与「调起失败」**不同态**。
class ExportChannelFeedback {
  /// 构造反馈。
  const ExportChannelFeedback({required this.text, required this.danger});

  /// 反馈文案（如实；**不承诺做不到的事**）。
  final String text;

  /// 是否走危险色（**只有失败态**；OV-2 不用成功提示假装）。
  final bool danger;
}

/// 导出通道结果 → **呈现级反馈**（**三态可区分**；D-B7-03）。
///
/// ⚠️ **分享通道三态**（`share_plus` 的 `ShareResult`）：
///   · `success` → **成功**（现成功文案：含字节数、不含密钥）；
///   · `shareDismissed` → **用户主动取消**（分享面板**确实调起过**）→
///     **中性文案**「已取消分享。备份已生成，可随时再试。」+ **不走危险色**
///     （**不是错误**；说「没能调起来」与事实不符 → D-B7-03 的根因）；
///   · `shareUnavailable` → **没能确认分享结果** → 如实失败文案 + 危险色；
///   · 异常（`shareFailed` 等）→ **没能调起来** → 如实失败文案 + 危险色。
/// ⚠️ **剪贴板 / 文件通道口径不变**（失败即如实失败；文件通道的取消与
///   失败在平台侧同码，文案已如实涵盖两种 → 不改）。
ExportChannelFeedback exportChannelFeedback({
  required ExportChannel channel,
  required bool ok,
  required String? reason,
  required int byteSize,
}) {
  if (ok) {
    return ExportChannelFeedback(
      text: switch (channel) {
        ExportChannel.clipboard =>
          '已导出备份（$byteSize 字节）并复制到剪贴板；备份不含密钥。',
        ExportChannel.share =>
          '已导出备份（$byteSize 字节）并调起系统分享；备份不含密钥。',
        ExportChannel.file =>
          '已导出备份（$byteSize 字节）并存成文件；备份不含密钥。',
      },
      danger: false,
    );
  }
  switch (channel) {
    case ExportChannel.clipboard:
      return const ExportChannelFeedback(
        text: '备份已生成，但没能复制到剪贴板（换个通道再试）。',
        danger: true,
      );
    case ExportChannel.share:
      // ⚠️ **D-B7-03**：**用户取消** → 中性如实（不走危险色）。
      if (reason == 'shareDismissed') {
        return const ExportChannelFeedback(
          text: '已取消分享。备份已生成，可随时再试。',
          danger: false,
        );
      }
      // ⚠️ **没能确认结果**（平台没回报）→ 如实失败（不猜）。
      if (reason == 'shareUnavailable') {
        return const ExportChannelFeedback(
          text: '备份已生成，但没能确认分享结果（换个通道再试）。',
          danger: true,
        );
      }
      return const ExportChannelFeedback(
        text: '备份已生成，但系统分享没能调起来（换个通道再试）。',
        danger: true,
      );
    case ExportChannel.file:
      return const ExportChannelFeedback(
        text: '备份已生成，但没能存成文件（系统文件界面可能不可用；换个通道再试）。',
        danger: true,
      );
  }
}
