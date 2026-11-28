// ============================================================================
// test/notify/notify_payload_test.dart —— 载荷编解码 / 通知 id / 档位映射
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-5（点击落点 / 动作按钮）
//       + docs/android/requirements/proactive.md §1.2（通知点击 → 进对话定位卡片）
//
// 【覆盖】
//   · 载荷编解码往返；**不认识 / 残缺**的载荷 → null（不猜、不抛）；
//   · 动作按钮只需物品 id；
//   · 通知 id **稳定**（跨进程一致 → 预排能被精确取消）；
//   · 档位 ↔ L1 去重位映射（`T{N}` 随阈值现读）。
// ============================================================================

import 'package:cc_helper_app/notify/alert_payload_codec.dart';
import 'package:cc_helper_app/notify/reminder_scheduler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('通知载荷 · 编解码', () {
    test('往返：物品 id + 到期日 + 档位不丢', () {
      const payload = AlertPayload(
        itemId: 'it_123',
        dateKey: '2026-11-26',
        title: '牛奶 · 还剩 3 天到期',
        body: '食品 · 到期日 2026-11-26。',
        bucket: AlertBucket.three,
      );
      final decoded = AlertPayloadCodec.decode(
        AlertPayloadCodec.encode(payload),
      );
      expect(decoded, isNotNull);
      expect(decoded!.itemId, 'it_123');
      expect(decoded.dateKey, '2026-11-26');
      expect(decoded.bucket, AlertBucket.three);
    });

    test('不认识 / 残缺的载荷 → null（**不猜、不抛**）', () {
      expect(AlertPayloadCodec.decode(null), isNull);
      expect(AlertPayloadCodec.decode(''), isNull);
      expect(AlertPayloadCodec.decode('别的东西'), isNull);
      expect(
        AlertPayloadCodec.decode('expiry-alert|it_1'),
        isNull,
        reason: '字段不足',
      );
      expect(
        AlertPayloadCodec.decode('expiry-alert||2026-11-26|three'),
        isNull,
        reason: '物品 id 为空',
      );
      expect(
        AlertPayloadCodec.decode('expiry-alert|it_1|2026-11-26|unknown'),
        isNull,
        reason: '档位不认识',
      );
    });

    test('动作按钮路径：只要物品 id', () {
      final raw = AlertPayloadCodec.encode(
        const AlertPayload(
          itemId: 'it_9',
          dateKey: '2026-11-26',
          title: '',
          body: '',
          bucket: AlertBucket.one,
        ),
      );
      expect(AlertPayloadCodec.itemIdOf(raw), 'it_9');
      expect(AlertPayloadCodec.itemIdOf('乱七八糟'), isNull);
      expect(AlertPayloadCodec.itemIdOf(null), isNull);
    });
  });

  group('通知 id · 稳定性', () {
    test('同一物品 + 同一档位 → 同一 id（跨进程一致）', () {
      final first = notificationIdFor('it_1', AlertBucket.three);
      final second = notificationIdFor('it_1', AlertBucket.three);
      expect(first, second);
      expect(first, greaterThanOrEqualTo(0), reason: 'Android 通知 id 必须非负');
      expect(first, lessThan(2147483648), reason: '落在 32 位正整数范围');
    });

    test('不同物品 / 不同档位 → 不同 id', () {
      expect(
        notificationIdFor('it_1', AlertBucket.three),
        isNot(notificationIdFor('it_2', AlertBucket.three)),
      );
      expect(
        notificationIdFor('it_1', AlertBucket.three),
        isNot(notificationIdFor('it_1', AlertBucket.one)),
      );
    });

    test('某物品的全部档位 id 互不相同（取消时可逐个撤）', () {
      final ids = notificationIdsFor('it_1');
      expect(ids.length, AlertBucket.values.length);
      expect(ids.toSet().length, ids.length);
    });
  });

  group('档位 ↔ L1 去重位', () {
    test('`T{N}` 随**阈值**现读（3/7/15/30）', () {
      expect(alertBucketBit(AlertBucket.t, 7), 'T7');
      expect(alertBucketBit(AlertBucket.t, 15), 'T15');
      expect(alertBucketFromBit('T7', 7), AlertBucket.t);
      expect(alertBucketFromBit('T7', 15), isNull, reason: '阈值不同 → 不认');
    });

    test('其余档位固定（3 / 1 / 0 / E）', () {
      expect(alertBucketBit(AlertBucket.three, 7), '3');
      expect(alertBucketBit(AlertBucket.one, 7), '1');
      expect(alertBucketBit(AlertBucket.zero, 7), '0');
      expect(alertBucketBit(AlertBucket.expired, 7), 'E');
      expect(alertBucketFromBit('3', 7), AlertBucket.three);
      expect(alertBucketFromBit('E', 7), AlertBucket.expired);
      expect(alertBucketFromBit('X', 7), isNull);
    });

    test('档位 → 触发天数（T{N} = 阈值天）', () {
      expect(alertBucketDays(AlertBucket.t, 7), 7);
      expect(alertBucketDays(AlertBucket.three, 7), 3);
      expect(alertBucketDays(AlertBucket.one, 7), 1);
      expect(alertBucketDays(AlertBucket.zero, 7), 0);
      expect(alertBucketDays(AlertBucket.expired, 7), -1);
    });
  });
}
