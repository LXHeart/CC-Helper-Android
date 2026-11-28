// ============================================================================
// test/notify/dnd_window_test.dart —— 免打扰窗口（默认 / 自定义 / 跨午夜 / 等值）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/proactive.md §1.2（免打扰 22:00–08:00）
//       + §1.4（时段内静默计数；解除后经**下一个扫描窗口**送达）
//       + docs/android/architecture/development-plan.md §3 C-5（`isWithinDndWindow`）
//
// 【覆盖】
//   · 解析：合法 `HH:mm` / 非法 / 缺省回落；
//   · 判定：默认窗、自定义窗、跨午夜窗、**起止相等**（= 不生效）；
//   · 编排层组合：外闸命中 → 不弹通知 + 静默挂起；**终局扫描整趟不跑**。
// ============================================================================

import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/notify/alert_orchestrator.dart';
import 'package:cc_helper_app/notify/dnd_window.dart';
import 'package:cc_helper_app/notify/notify_prefs.dart';
import 'package:cc_helper_app/notify/reminder_scheduler.dart';
import 'package:flutter_test/flutter_test.dart';

import 'notify_fakes.dart';

/// 造一条物品（**直填到期日**；`days` = 距到期天数）。
Map<String, dynamic> _item(String id, String name, int days, {String? ackAt}) {
  final today = coreToday();
  final expiry = today.add(Duration(days: days));
  return <String, dynamic>{
    'id': id,
    'name': name,
    'cat': 'c_food',
    'prod': '',
    'shelfVal': '',
    'shelfUnit': 'd',
    'openDate': '',
    'openVal': '',
    'openUnit': 'd',
    'directExpiry': coreToIso(expiry),
    'ackAt': ?ackAt,
  };
}

/// 运行时设置（**默认**：提醒开、免打扰关、阈值 7、无准点）。
NotifyRuntimeSettings _settings({
  bool notifyEnabled = true,
  bool dndEnabled = false,
  int dndStart = kDefaultDndStartMinute,
  int dndEnd = kDefaultDndEndMinute,
  bool canScheduleExact = false,
}) {
  return NotifyRuntimeSettings(
    notifyEnabled: notifyEnabled,
    dndEnabled: dndEnabled,
    dndStartMinute: dndStart,
    dndEndMinute: dndEnd,
    thresholdDays: 7,
    canScheduleExact: canScheduleExact,
  );
}

void main() {
  group('免打扰窗口 · 解析', () {
    test('合法 HH:mm → 当日零点起的分钟数', () {
      expect(parseHhMmToMinute('22:00'), 22 * 60);
      expect(parseHhMmToMinute('08:00'), 8 * 60);
      expect(parseHhMmToMinute('00:30'), 30);
    });

    test('非法写法 → null（**不猜**）', () {
      expect(parseHhMmToMinute(null), isNull);
      expect(parseHhMmToMinute(''), isNull);
      expect(parseHhMmToMinute('24:00'), isNull);
      expect(parseHhMmToMinute('22:60'), isNull);
      expect(parseHhMmToMinute('2200'), isNull);
      expect(parseHhMmToMinute('晚上十点'), isNull);
    });

    test('读不出来 → 回落默认（22:00–08:00）', () {
      expect(dndStartMinuteOf(null), kDefaultDndStartMinute);
      expect(dndEndMinuteOf('乱写'), kDefaultDndEndMinute);
    });
  });

  group('免打扰窗口 · 判定（isWithinDndWindow）', () {
    test('默认窗 22:00–08:00：22:00 含、08:00 不含', () {
      bool inDnd(int minute) => isWithinDndWindow(
        enabled: true,
        startMinute: kDefaultDndStartMinute,
        endMinute: kDefaultDndEndMinute,
        nowMinute: minute,
      );

      expect(inDnd(22 * 60), isTrue, reason: '22:00（含）→ 时段内');
      expect(inDnd(23 * 60 + 30), isTrue);
      expect(inDnd(3 * 60), isTrue, reason: '跨午夜：03:00 仍在时段内');
      expect(inDnd(8 * 60), isFalse, reason: '08:00（不含）→ 时段外');
      expect(inDnd(12 * 60), isFalse);
    });

    test('自定义窗（白天 12:00–13:00）', () {
      bool inDnd(int minute) => isWithinDndWindow(
        enabled: true,
        startMinute: 12 * 60,
        endMinute: 13 * 60,
        nowMinute: minute,
      );

      expect(inDnd(11 * 60 + 59), isFalse);
      expect(inDnd(12 * 60), isTrue);
      expect(inDnd(12 * 60 + 59), isTrue);
      expect(inDnd(13 * 60), isFalse);
    });

    test('**起止相等** → 不生效（不算时段内）', () {
      expect(
        isWithinDndWindow(
          enabled: true,
          startMinute: 600,
          endMinute: 600,
          nowMinute: 600,
        ),
        isFalse,
      );
    });

    test('开关关 → 恒不在时段内', () {
      expect(
        isWithinDndWindow(
          enabled: false,
          startMinute: kDefaultDndStartMinute,
          endMinute: kDefaultDndEndMinute,
          nowMinute: 23 * 60,
        ),
        isFalse,
      );
    });
  });

  group('编排层 · 免打扰外闸', () {
    test('时段内：不弹通知 + 静默挂起（台账有账）', () async {
      setDB(coreDefaults());
      final db = getDB()!;
      db['items'] = <dynamic>[_item('i1', '牛奶', 3)];
      final gateway = FakeNotifyGateway();
      final prefs = MemoryNotifyPrefs();
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: prefs,
        clock: () => DateTime(2026, 11, 23, 23, 30),
      );

      final outcome = await orchestrator.scan(
        settings: _settings(dndEnabled: true),
        foreground: true,
      );

      expect(gateway.shown, isEmpty, reason: '时段内不弹通知');
      expect(outcome.heldCount, 1, reason: '静默计数（挂起一条）');
      expect(outcome.inApp.length, 1, reason: '时段内**应用内可见不受限**');
      final pending = await prefs.loadPending();
      expect(pending.length, 1, reason: '挂起台账留账（下一窗口冲刷）');
      expect(pending.first.reason, PendingReason.dnd);
      expect(pending.first.itemId, 'i1');
    });

    test('时段内：**终局扫描整趟不跑**（绝不提前写 handledAt · CR-008）', () async {
      setDB(coreDefaults());
      final db = getDB()!;
      // 已 ack 且已过期 → 终局扫描会写 handledAt；时段内必须**不写**。
      db['items'] = <dynamic>[_item('i1', '牛奶', -2, ackAt: '1')];
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: FakeNotifyGateway(),
        prefs: MemoryNotifyPrefs(),
        clock: () => DateTime(2026, 11, 23, 23, 30),
      );

      final outcome = await orchestrator.scan(
        settings: _settings(dndEnabled: true),
        foreground: true,
      );

      expect(outcome.finalsScanned, isFalse, reason: '外闸命中 → 终局扫描整趟不跑');
      final items = getDB()!['items'] as List<dynamic>;
      final item = items.first as Map<String, dynamic>;
      expect(item.containsKey('handledAt'), isFalse, reason: '绝不提前写 handledAt');
    });

    test('出时段：挂起台账**冲刷投递**并清空', () async {
      setDB(coreDefaults());
      final db = getDB()!;
      db['items'] = <dynamic>[_item('i1', '牛奶', 3)];
      final gateway = FakeNotifyGateway();
      final prefs = MemoryNotifyPrefs();
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: prefs,
        clock: () => DateTime(2026, 11, 23, 23, 30),
      );
      await orchestrator.scan(
        settings: _settings(dndEnabled: true),
        foreground: true,
      );
      expect(gateway.shown, isEmpty);

      // 下一扫描窗口（已出时段）→ 冲刷投递。
      final later = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: prefs,
        clock: () => DateTime(2026, 11, 24, 8, 10),
      );
      final outcome = await later.scan(
        settings: _settings(dndEnabled: true),
        foreground: true,
      );

      expect(gateway.shown.length, 1, reason: '出时段后的扫描窗口投递');
      expect(gateway.shown.first.itemId, 'i1');
      expect(outcome.delivered.length, 1);
      final pending = await prefs.loadPending();
      expect(pending, isEmpty, reason: '冲刷后台账清空');
    });

    test('免打扰窗**按设置页可配时段**判定（不是硬编码 22:00–08:00）', () async {
      // ① 落在**自定义**窗（22:00–次日 02:00）内 → 挂起不弹。
      setDB(coreDefaults());
      (getDB()!)['items'] = <dynamic>[_item('i1', '牛奶', 3)];
      final gateway = FakeNotifyGateway();
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: MemoryNotifyPrefs(),
        clock: () => DateTime(2026, 11, 23, 23, 30),
      );
      await orchestrator.scan(
        settings: _settings(
          dndEnabled: true,
          dndStart: 22 * 60,
          dndEnd: 2 * 60,
        ),
        foreground: true,
      );
      expect(gateway.shown, isEmpty, reason: '落在自定义窗内 → 挂起');

      // ② 同样 23:30，但**自定义窗是白天 12:00–13:00** → 不在窗内 → 照常送达。
      setDB(coreDefaults());
      (getDB()!)['items'] = <dynamic>[_item('i2', '牛奶', 3)];
      final gateway2 = FakeNotifyGateway();
      final orchestrator2 = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway2,
        prefs: MemoryNotifyPrefs(),
        clock: () => DateTime(2026, 11, 23, 23, 30),
      );
      await orchestrator2.scan(
        settings: _settings(
          dndEnabled: true,
          dndStart: 12 * 60,
          dndEnd: 13 * 60,
        ),
        foreground: true,
      );
      expect(gateway2.shown.length, 1, reason: '不在自定义窗内 → 照常送达');
    });
  });
}
