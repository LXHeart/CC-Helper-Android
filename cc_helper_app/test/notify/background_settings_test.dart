// ============================================================================
// test/notify/background_settings_test.dart —— 后台 isolate 的运行时设置（C-B6-03）
// ----------------------------------------------------------------------------
// 依据：批 6 fix-attempt-1 · **C-B6-03**（正确审发现的后台 / 前台阈值口径分叉）
//       + docs/requirements/expiry/prd.md §7.3（阈值闭集 3/7/15/30，默认 7）
//
// 【覆盖】
//   · 阈值走**与前台 `SettingsStore` 同一闭集校验**（脏值 → 默认 7）；
//   · 免打扰时段按设置页可配值解析（非法 → 默认窗）；
//   · 提醒总开关 / 免打扰开关按信封真值。
// ============================================================================

import 'package:cc_helper_app/notify/background_scan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('后台 isolate · 运行时设置', () {
    test('阈值：合法闭集原样取用', () {
      for (final days in <int>[3, 7, 15, 30]) {
        final settings = buildBackgroundRuntimeSettings(
          db: <String, dynamic>{'threshold': days},
          dndStart: null,
          dndEnd: null,
          canScheduleExact: false,
        );
        expect(settings.thresholdDays, days);
      }
    });

    test('阈值：**脏值回落默认 7**（与前台 `SettingsStore` 同一口径）', () {
      for (final dirty in <Object?>[12, 0, -1, 'seven', null]) {
        final settings = buildBackgroundRuntimeSettings(
          db: <String, dynamic>{'threshold': dirty},
          dndStart: null,
          dndEnd: null,
          canScheduleExact: false,
        );
        expect(settings.thresholdDays, 7, reason: '脏值 $dirty → 默认 7');
      }
    });

    test('提醒总开关 / 免打扰开关按信封真值', () {
      final on = buildBackgroundRuntimeSettings(
        db: <String, dynamic>{'notify': true, 'dnd': true},
        dndStart: null,
        dndEnd: null,
        canScheduleExact: false,
      );
      expect(on.notifyEnabled, isTrue);
      expect(on.dndEnabled, isTrue);

      final off = buildBackgroundRuntimeSettings(
        db: <String, dynamic>{'notify': false, 'dnd': false},
        dndStart: null,
        dndEnd: null,
        canScheduleExact: false,
      );
      expect(off.notifyEnabled, isFalse);
      expect(off.dndEnabled, isFalse);
    });

    test('免打扰时段：可配值原样取用；非法 → 默认窗（22:00–08:00）', () {
      final custom = buildBackgroundRuntimeSettings(
        db: <String, dynamic>{},
        dndStart: '06:30',
        dndEnd: '10:15',
        canScheduleExact: false,
      );
      expect(custom.dndStartMinute, 6 * 60 + 30);
      expect(custom.dndEndMinute, 10 * 60 + 15);

      final fallback = buildBackgroundRuntimeSettings(
        db: <String, dynamic>{},
        dndStart: '乱写',
        dndEnd: null,
        canScheduleExact: false,
      );
      expect(fallback.dndStartMinute, 22 * 60);
      expect(fallback.dndEndMinute, 8 * 60);
    });
  });
}
