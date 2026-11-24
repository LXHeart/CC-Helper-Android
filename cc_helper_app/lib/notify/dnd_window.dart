// ============================================================================
// notify/dnd_window.dart —— 免打扰窗口的**解析与默认值**
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/proactive.md §1.2（免打扰 22:00–08:00）
//       + docs/android/requirements/aux-ui.md §2（通知组：免打扰时段可改）
//
// 【归属】批 6（client-notify-b6）。
//
// 【纪律】
//   · 窗口口径 = **设置页可配置的时段**（`dndStart` / `dndEnd` 轻偏好）；
//   · 判定用 C-5 已有的 `isWithinDndWindow`（**跨午夜窗口**已覆盖）；
//   · **L1 内层闸（`coreInDnd` 22:00–08:00 硬编码）保留不动** → 只会更严。
// ============================================================================

/// 默认免打扰开始（22:00）。
const int kDefaultDndStartMinute = 22 * 60;

/// 默认免打扰结束（08:00）。
const int kDefaultDndEndMinute = 8 * 60;

/// 「HH:mm」→ 当日零点起的分钟数（**不认识 → null**；不猜、不抛）。
int? parseHhMmToMinute(String? value) {
  if (value == null) return null;
  final text = value.trim();
  final parts = text.split(':');
  if (parts.length != 2) return null;
  final hour = int.tryParse(parts[0].trim());
  final minute = int.tryParse(parts[1].trim());
  if (hour == null || minute == null) return null;
  if (hour < 0 || hour > 23) return null;
  if (minute < 0 || minute > 59) return null;
  return hour * 60 + minute;
}

/// 免打扰开始（**读不出来 → 默认 22:00**）。
int dndStartMinuteOf(String? value) =>
    parseHhMmToMinute(value) ?? kDefaultDndStartMinute;

/// 免打扰结束（**读不出来 → 默认 08:00**）。
int dndEndMinuteOf(String? value) =>
    parseHhMmToMinute(value) ?? kDefaultDndEndMinute;
