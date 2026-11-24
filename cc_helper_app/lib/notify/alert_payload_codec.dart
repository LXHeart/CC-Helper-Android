// ============================================================================
// notify/alert_payload_codec.dart —— 提醒档位映射 / 通知载荷编解码 / 通知 id
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-5（通知契约）
//       + docs/requirements/expiry/requirements/F-06-提醒.md（档位矩阵权威）
//
// 【归属】批 6（client-notify-b6）。
//
// 【纪律】
//   · **纯 Dart、零 Flutter 依赖** → 可被 `flutter test` 直接跑；
//   · 档位 ↔ L1 去重位（`item.alerted`）的映射**只有这一处**；
//   · 通知 id **稳定**：同一物品 + 同一档位 → 同一 id（跨进程一致）
//     → 预排的取消（物品变更 / 删除）能按 id 精确撤掉。
// ============================================================================

import 'reminder_scheduler.dart';

/// 提醒档位 → L1 去重位（`item.alerted` 的位串）。
///
/// ⚠️ `T{N}` 里的 N 是**用户设置里的阈值**（3/7/15/30）→ 必须现读，不得写死。
String alertBucketBit(AlertBucket bucket, int threshold) {
  switch (bucket) {
    case AlertBucket.t:
      return 'T$threshold';
    case AlertBucket.three:
      return '3';
    case AlertBucket.one:
      return '1';
    case AlertBucket.zero:
      return '0';
    case AlertBucket.expired:
      return 'E';
  }
}

/// L1 去重位 → 提醒档位（不认识的一律 null；**不猜**）。
AlertBucket? alertBucketFromBit(String bit, int threshold) {
  if (bit.isEmpty) return null;
  if (bit == 'T$threshold') return AlertBucket.t;
  switch (bit) {
    case '3':
      return AlertBucket.three;
    case '1':
      return AlertBucket.one;
    case '0':
      return AlertBucket.zero;
    case 'E':
      return AlertBucket.expired;
    default:
      return null;
  }
}

/// 档位 → **到期日对应的天数**（`T{N}` 档 = 阈值天；其余 = 3/1/0）。
///
/// 用途：推算「未来可确定到档日」（准点档预排，§三·1）。
int alertBucketDays(AlertBucket bucket, int threshold) {
  switch (bucket) {
    case AlertBucket.t:
      return threshold;
    case AlertBucket.three:
      return 3;
    case AlertBucket.one:
      return 1;
    case AlertBucket.zero:
      return 0;
    case AlertBucket.expired:
      return -1;
  }
}

/// 通知 id（**稳定哈希**：FNV-1a → 31 位正整数）。
///
/// ⚠️ 不能用 `String.hashCode`（**不保证跨进程/跨平台稳定**）→ 取消预排会找不到 id。
int notificationIdFor(String itemId, AlertBucket bucket) {
  var hash = 0x811c9dc5;
  for (final unit in '$itemId#${bucket.name}'.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0x7fffffff;
  }
  return hash;
}

/// 某物品的全部通知 id（取消该物品的预排时逐个撤）。
List<int> notificationIdsFor(String itemId) {
  return <int>[
    for (final bucket in AlertBucket.values) notificationIdFor(itemId, bucket),
  ];
}

/// 通知载荷编解码（**点击落点**与**动作按钮**共用同一格式）。
///
/// 载荷串：`expiry-alert|{itemId}|{dateKey}|{bucket}`
/// —— 只带**定位所需的最小信息**（物品 id + 到期日 + 档位）；
/// 标题 / 正文**不塞进载荷**（避免载荷过长被系统截断，且文案可能随设置变化）。
class AlertPayloadCodec {
  const AlertPayloadCodec._();

  /// 载荷前缀（**识别用**；不认识的前缀一律当作无效载荷）。
  static const String prefix = 'expiry-alert';

  /// 编码一条载荷。
  static String encode(AlertPayload payload) =>
      '$prefix|${payload.itemId}|${payload.dateKey}|${payload.bucket.name}';

  /// 解码一条载荷（**不认识 / 残缺 → null**；不猜、不抛）。
  static AlertPayload? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final parts = raw.split('|');
    if (parts.length != 4) return null;
    if (parts[0] != prefix) return null;
    final itemId = parts[1];
    if (itemId.isEmpty) return null;
    final bucket = _bucketFromName(parts[3]);
    if (bucket == null) return null;
    return AlertPayload(
      itemId: itemId,
      dateKey: parts[2],
      title: '',
      body: '',
      bucket: bucket,
    );
  }

  /// 只取物品 id（**动作按钮**路径用：ack 只需知道是哪一件）。
  static String? itemIdOf(String? raw) => decode(raw)?.itemId;

  /// 档位名 → 档位（不认识 → null）。
  static AlertBucket? _bucketFromName(String name) {
    for (final bucket in AlertBucket.values) {
      if (bucket.name == name) return bucket;
    }
    return null;
  }
}
