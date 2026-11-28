// ============================================================================
// core_logic/expiry/expiry_guard.dart —— 物品域录入 / 派生判据（**纯 Dart**）
// ----------------------------------------------------------------------------
// 依据：批 10 S10-4 任务书（「lib/core_logic/expiry/（statusOf 判据若需）」）
//       + docs/android/requirements/agent-tools.md §3 expiry.add 行
//         （「到期日年份 >9999 落『日期无效』口径照旧」）
//       + docs/requirements/expiry/prd.md §7.1（openUnit 行：「m 月 / d 天」）
//       + core_logic/core/core.dart（coreStatusOf 年份判据的同源简化；本文件
//         只依赖基本类型，供 agent 工具层 / data_center 界面层共用）
//
// 【口径】
//   · 到期日年份 > 9999 → invalid（agent-tools §3 与 core 移植层同源）；
//   · 开封后期限单位收敛为 m/d（PRD §7.1）；存量 'y' 按导入容错口径**按月
//     解释**（B01-2：展示层加年 vs 引擎加月的两条到期日分歧，统一取引擎口径）。
// ============================================================================

/// 到期日（`YYYY-MM-DD`）年份是否超出有效上界（>9999 → 派生口径 invalid）。
///
/// ⚠️ 与 `core_logic/core/core.dart` 的年份判据同源；agent 侧展示 / 工具层
///   经 [expiryDateYearOutOfRange] 接同一判据，避免「统计显示时间充足、
///   提醒层落 invalid」的两套口径。
///
/// ⚠️ **必须按 `-` 取整段年份**：派生到期日可能是 5 位年（如 9999 年保质期
///   加年 → `12025-01-01`）→ 用 `substring(0, 4)` 会截成 `1202` 而漏判。
bool expiryDateYearOutOfRange(String isoDate) {
  final text = isoDate.trim();
  if (text.isEmpty) return false;
  final dash = text.indexOf('-');
  final head = dash < 0 ? text : text.substring(0, dash);
  final year = int.tryParse(head);
  if (year == null) return false;
  return year > 9999;
}

/// 开封后期限单位收敛（B01-2）：只认 `m` / `d`；**存量 `'y'` 按月解释**
/// （引擎口径 `coreOpenExpiryOf` 仅认天、其余按月），null / 未知名 → 默认 `m`。
String normalizeOpenLifeUnit(String? unit) {
  if (unit == 'd') return 'd';
  return 'm';
}

/// 录入日期（`YYYY-MM-DD`）是否晚于今天（§6.4：生产 / 开封日期 ≤ 今天）。
///
/// 两参都是 `YYYY-MM-DD`（同构字符串字典序 = 时间序）。
bool isDateAfterToday(String isoDate, String todayIso) {
  return isoDate.trim().compareTo(todayIso.trim()) > 0;
}
