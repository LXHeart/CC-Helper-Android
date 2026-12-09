// ============================================================================
// test/notify/notify_prefs_guide_test.dart —— 一次性引导标志 / 未送达已读确认
// （批 P0-3 · 提醒必达）
// ----------------------------------------------------------------------------
// 依据：`lib/notify/notify_prefs.dart`（`NotifyPrefs` 抽象 + `MemoryNotifyPrefs`
// 内存实现 + `NotifySessionMemory` 会话兜底）+ `lib/settings/settings_store.dart`
// （`SettingsPrefKeys`）。
//
//
// · 引导标志：电池白名单 / 准点提醒两面旗默认 false → 标记后 true，互不串味；
// · 已读确认：`saveMissedAcks` / `loadMissedAcks` 往返、空串过滤、整体重写；
// · 会话兜底：`NotifySessionMemory.reset()` 清掉两面旗（避免跨用例串味）。
// ============================================================================

import 'package:cc_helper_app/notify/notify_prefs.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MemoryNotifyPrefs · 一次性引导标志', () {
    test('电池白名单引导默认 false，标记后 true', () async {
      final prefs = MemoryNotifyPrefs();
      expect(await prefs.hasShownBatteryGuide(), isFalse);
      await prefs.markBatteryGuideShown();
      expect(await prefs.hasShownBatteryGuide(), isTrue);
    });

    test('准点提醒引导默认 false，标记后 true', () async {
      final prefs = MemoryNotifyPrefs();
      expect(await prefs.hasShownExactAlarmGuide(), isFalse);
      await prefs.markExactAlarmGuideShown();
      expect(await prefs.hasShownExactAlarmGuide(), isTrue);
    });

    test('两面旗互不串味', () async {
      final prefs = MemoryNotifyPrefs();
      await prefs.markBatteryGuideShown();
      expect(await prefs.hasShownExactAlarmGuide(), isFalse);
      await prefs.markExactAlarmGuideShown();
      expect(await prefs.hasShownBatteryGuide(), isTrue);
    });
  });

  group('MemoryNotifyPrefs · 未送达已读确认', () {
    test('空 → 空集合', () async {
      expect(await MemoryNotifyPrefs().loadMissedAcks(), isEmpty);
    });

    test('保存 / 读取往返（排序后整体重写）', () async {
      final prefs = MemoryNotifyPrefs();
      await prefs.saveMissedAcks(<String>{'t2|1', 't1|3'});
      expect(await prefs.loadMissedAcks(), <String>{'t1|3', 't2|1'});
      await prefs.saveMissedAcks(<String>{'t1|3'});
      expect(await prefs.loadMissedAcks(), <String>{'t1|3'});
    });

    test('空串不入库', () async {
      final prefs = MemoryNotifyPrefs();
      await prefs.saveMissedAcks(<String>{'t1|1', ''});
      expect(await prefs.loadMissedAcks(), <String>{'t1|1'});
    });
  });

  group('NotifySessionMemory · reset', () {
    test('清掉两面引导旗', () {
      NotifySessionMemory.batteryGuideShown = true;
      NotifySessionMemory.exactAlarmGuideShown = true;
      NotifySessionMemory.reset();
      expect(NotifySessionMemory.batteryGuideShown, isFalse);
      expect(NotifySessionMemory.exactAlarmGuideShown, isFalse);
    });
  });
}
