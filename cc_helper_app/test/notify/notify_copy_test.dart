// ============================================================================
// test/notify/notify_copy_test.dart —— 通知文案口径（**期望值手写**，不从实现导出）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/proactive.md §1.2（通知内容含物品名 +
//       「还剩 N 天」口径；两档口径 AF-1）
//       + docs/android/architecture/development-plan.md §3 C-5
//         （通知标题口径「{物品名} · 还剩 N 天到期」）
//       + 测试审 P1-2：口径文案在逻辑层**无钉子**（变异不红）→ 本文件补钉
//
// 【纪律】
//   · 期望值**照需求手写**（不从实现导出）→ 口径改写必红。
// ============================================================================

import 'package:cc_helper_app/notify/notify_copy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('通知标题 · 三分支（PRO-AC-01 口径）', () {
    test('还剩 N 天 → 「{物品名} · 还剩 N 天到期」', () {
      expect(NotifyCopy.titleForDays('牛奶', 3), '牛奶 · 还剩 3 天到期');
      expect(NotifyCopy.titleForDays('牛奶', 1), '牛奶 · 还剩 1 天到期');
      expect(NotifyCopy.titleForDays('纯牛奶', 15), '纯牛奶 · 还剩 15 天到期');
    });

    test('今天到期 → 「{物品名} · 今天到期」', () {
      expect(NotifyCopy.titleForDays('牛奶', 0), '牛奶 · 今天到期');
    });

    test('已过期 → 「{物品名} · 已过期 N 天」', () {
      expect(NotifyCopy.titleForDays('牛奶', -1), '牛奶 · 已过期 1 天');
      expect(NotifyCopy.titleForDays('牛奶', -7), '牛奶 · 已过期 7 天');
    });
  });

  group('通知正文 · 口径', () {
    test('普通档：含分类、到期日与动作提示', () {
      final body = NotifyCopy.bodyFor(
        categoryName: '食品',
        expiryIso: '2026-11-26',
      );
      expect(body, contains('食品'));
      expect(body, contains('2026-11-26'));
      expect(body, contains('知道了'), reason: '正文提示了动作按钮');
    });

    test('终局档：含已过期天数', () {
      final body = NotifyCopy.finalBodyFor(
        categoryName: '食品',
        expiryIso: '2026-11-20',
        expiredDays: 3,
      );
      expect(body, contains('2026-11-20'));
      expect(body, contains('已过期 3 天'));
    });
  });

  group('补报引导句 · 中性化（S-B6-04）', () {
    test('不写「昨天」（当日失败场景也成立）', () {
      final text = NotifyCopy.catchUpGuidance(2);
      expect(text, contains('2 件'));
      expect(text, contains('补告诉你'));
      expect(text, isNot(contains('昨天')), reason: '需求例句泛化 → 中性化');
    });
  });

  group('应用内提醒卡 · 文案', () {
    test('摘要随件数变化', () {
      expect(NotifyCopy.inAppSummary(2), contains('2 件'));
      expect(NotifyCopy.inAppSummary(0), contains('没有'));
    });
  });
}
