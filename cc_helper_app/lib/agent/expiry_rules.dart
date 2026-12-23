// ============================================================================
// agent/expiry_rules.dart —— 保质期状态判定（派生值实时算，不落库）
// ----------------------------------------------------------------------------
// 依据：docs/requirements/expiry/prd.md §7.1（派生字段表）
//       + cc_helper_app/tool/l1_golden/source/utils/core.js `statusOf`（口径照搬：days<0 → expired，
//         days<=threshold → expiring，否则 normal）
//
// 【口径】
//   · `effectiveExpiryDate` = 对**已填各组**取 min（生产组到期日 / 开封后可用至 /
//     直填到期日）；一组都没有 → null（`invalid` 态，不计入统计卡）；
//   · `remainingDays` = effectiveExpiryDate − today（**自然日**）；
//   · `status` = remainingDays 与阈值比较（阈值默认 7 天）；
//   · `handled`（已处理终局归档）→ 不计入任何统计卡、不进提醒中心。
//
// ⚠️ **过渡期声明**：L1 实例的 `core_logic/core/core.dart`（`core.js` 移植 +
//   金样本对照）就绪后，本文件由其替换；口径以金样本为准，不一致即移植缺陷。
//
// 【批 10 收尾 · 判据同源（S10-4 发现）】
//   · 开封组单位**不再按录入原值加年**：存量 `openUnit:'y'` 按「月」解释
//     （与引擎 `coreOpenExpiryOf` 同源，见 `core_logic/expiry/expiry_guard.dart`）；
//   · `statusOf` 补**年份上界**：到期日年份 >9999 → `invalid`（同源判据）——
//     此前只有工具层 `guardedStatusOf` 判，统计 / 列表走本层 → 两套口径。
// ============================================================================

import '../core_logic/expiry/expiry_guard.dart';
import 'date_utils.dart';
import 'domain_models.dart';

/// 物品状态。
enum ExpiryStatus {
  /// 已过期。
  expired,

  /// 即将到期（0 ≤ 剩余 ≤ 阈值）。
  expiring,

  /// 时间充足。
  normal,

  /// 日期无效（三组皆空）。
  invalid,
}

/// 有效到期日（三组取 min；一组都没有 → null）。
String? effectiveExpiryDate(ExpiryRecord record) {
  final candidates = <DateTime>[];
  if (record.productionDate != null && record.shelfLifeValue != null) {
    final base = parseIsoDate(record.productionDate);
    if (base != null) {
      candidates.add(
        addShelfLife(base, record.shelfLifeValue!, record.shelfLifeUnit ?? 'd'),
      );
    }
  }
  if (record.openDate != null && record.openLifeValue != null) {
    final base = parseIsoDate(record.openDate);
    if (base != null) {
      // ⚠️ 批 10 收尾：开封组单位走**同源收敛**（存量 'y' 按月，引擎口径）。
      candidates.add(
        addShelfLife(
          base,
          record.openLifeValue!,
          normalizeOpenLifeUnit(record.openLifeUnit),
        ),
      );
    }
  }
  final direct = parseIsoDate(record.directExpiryDate);
  if (direct != null) candidates.add(direct);
  if (candidates.isEmpty) return null;
  candidates.sort();
  return formatIsoDate(candidates.first);
}

/// 到期日来源（`shelf` / `open` / `direct`；多组时取最早的那组）。
String? expirySource(ExpiryRecord record) {
  final shelf = _shelfDate(record);
  final open = _openDate(record);
  final direct = parseIsoDate(record.directExpiryDate);
  DateTime? best;
  String? source;
  if (shelf != null) {
    best = shelf;
    source = 'shelf';
  }
  if (open != null && (best == null || open.isBefore(best))) {
    best = open;
    source = 'open';
  }
  if (direct != null && (best == null || direct.isBefore(best))) {
    best = direct;
    source = 'direct';
  }
  return source;
}

/// 生产组到期日。
DateTime? _shelfDate(ExpiryRecord record) {
  if (record.productionDate == null || record.shelfLifeValue == null) {
    return null;
  }
  final base = parseIsoDate(record.productionDate);
  if (base == null) return null;
  return addShelfLife(
    base,
    record.shelfLifeValue!,
    record.shelfLifeUnit ?? 'd',
  );
}

/// 开封组到期日。
DateTime? _openDate(ExpiryRecord record) {
  if (record.openDate == null || record.openLifeValue == null) return null;
  final base = parseIsoDate(record.openDate);
  if (base == null) return null;
  // ⚠️ 批 10 收尾：单位走同源收敛（存量 'y' 按月解释，与 `effectiveExpiryDate` 一致）。
  return addShelfLife(
    base,
    record.openLifeValue!,
    normalizeOpenLifeUnit(record.openLifeUnit),
  );
}

/// 剩余天数（无有效到期日 → 0）。
int remainingDaysOf(ExpiryRecord record, DateTime today) {
  final target = effectiveExpiryDate(record);
  if (target == null) return 0;
  final date = parseIsoDate(target);
  if (date == null) return 0;
  return daysBetween(today, date);
}

/// 状态判定（阈值来自设置）。
///
/// ⚠️ 批 10 收尾：**年份上界判据同源**——到期日年份 >9999 → `invalid`
///   （agent-tools §3 / `core_logic/expiry/expiry_guard.dart`）。此前只有
///   工具层 `guardedStatusOf` 判，列表 / 统计走本层 → 同一条记录两套口径。
ExpiryStatus statusOf(ExpiryRecord record, DateTime today, int thresholdDays) {
  return expiryDateStatus(effectiveExpiryDate(record), today, thresholdDays);
}

/// 列表已有有效到期日时，直接复用日期，避免重复计算生产和开封期限。
ExpiryStatus expiryDateStatus(
  String? expiryDate,
  DateTime today,
  int thresholdDays,
) {
  if (expiryDate == null || expiryDateYearOutOfRange(expiryDate)) {
    return ExpiryStatus.invalid;
  }
  final date = parseIsoDate(expiryDate);
  if (date == null) return ExpiryStatus.invalid;
  final days = daysBetween(today, date);
  if (days < 0) return ExpiryStatus.expired;
  if (days <= thresholdDays) return ExpiryStatus.expiring;
  return ExpiryStatus.normal;
}

/// 状态中文标签。
String expiryStatusLabel(ExpiryStatus status) {
  switch (status) {
    case ExpiryStatus.expired:
      return '已过期';
    case ExpiryStatus.expiring:
      return '即将到期';
    case ExpiryStatus.normal:
      return '时间充足';
    case ExpiryStatus.invalid:
      return '日期无效';
  }
}

/// 剩余天数的中文描述。
String remainingDaysLabel(int days) {
  if (days < 0) return '已过期 ${-days} 天';
  if (days == 0) return '今天到期';
  return '还剩 $days 天';
}
