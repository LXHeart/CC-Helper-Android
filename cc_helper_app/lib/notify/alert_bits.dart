// ============================================================================
// notify/alert_bits.dart —— 档位去重位的**撤销**（共享口）
// ----------------------------------------------------------------------------
// 依据：2026-11-23 批 6 fix-attempt-1 · **D-B6-04**（安全审 S-B6-01）
//       （动作按钮「知道了」的后台 ack 写失败 → 用户以为已处理、实际没写进去
//         → 撤掉去重位 → 下一前台扫描走 fresh 路径**如实补报**）
//       + **D-B6-03**（对账重排失败 → 撤位回落扫描驱动，绝不停在
//         「已撤 + 已置位 + 无排程」态）
//
// 【归属】批 6（client-notify-b6）。
//
// 【纪律】
//   · **共享口**：编排层的取消钩子与后台 ack 补偿**共用同一撤销语义**；
//   · 撤掉全部位后，L1 仍按「一次扫描只发最紧迫档 + 越过档位一并置位」→
//     **不轰炸**（跨档不补发的既有语义不受影响）。
// ============================================================================

import '../core_logic/alerts/alerts.dart';
import '../core_logic/core/core.dart';
import 'reminder_scheduler.dart';

/// 撤掉某物品的**全部**档位去重位（`item.alerted`）。
///
/// 返回 true = 已撤并落盘。
Future<bool> revokeAllBucketBits(AlertStorage storage, String itemId) async {
  if (itemId.isEmpty) return false;
  return storage.commitInternal(() async {
    final db = getDB();
    if (db == null) return false;
    final items = db['items'];
    if (items is! List) return false;
    for (final raw in items) {
      if (raw is! Map) continue;
      if ('${raw['id'] ?? ''}' != itemId) continue;
      raw.remove('alerted');
      return true;
    }
    return false;
  });
}

/// 撤掉某物品**某档位**的去重位（`T{N}` / 3 / 1 / 0 / E）。
///
/// ⚠️ `T{N}` 档按**前缀**撤（阈值可能变过 → `T7` / `T15` 都撤掉）。
/// 返回 true = 已撤并落盘。
Future<bool> revokeBucketBit(
  AlertStorage storage,
  String itemId,
  AlertBucket bucket,
) async {
  if (itemId.isEmpty) return false;
  return storage.commitInternal(() async {
    final db = getDB();
    if (db == null) return false;
    final items = db['items'];
    if (items is! List) return false;
    for (final raw in items) {
      if (raw is! Map) continue;
      if ('${raw['id'] ?? ''}' != itemId) continue;
      final bits = raw['alerted'];
      final text = bits is String
          ? bits
          : (bits == null ? '' : bits.toString());
      if (text.isEmpty) return true;
      final kept = <String>[];
      for (final part in text.split('|')) {
        if (part.isEmpty) continue;
        final isThresholdBit =
            part.startsWith('T') && int.tryParse(part.substring(1)) != null;
        if (bucket == AlertBucket.t ? isThresholdBit : part == _bitOf(bucket)) {
          continue;
        }
        kept.add(part);
      }
      if (kept.isEmpty) {
        raw.remove('alerted');
      } else {
        raw['alerted'] = kept.join('|');
      }
      return true;
    }
    return false;
  });
}

/// 档位 → L1 去重位（**阈值无关**的部分）。
String _bitOf(AlertBucket bucket) {
  switch (bucket) {
    case AlertBucket.t:
      return 'T';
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
