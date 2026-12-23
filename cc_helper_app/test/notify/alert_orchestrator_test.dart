// ============================================================================
// test/notify/alert_orchestrator_test.dart —— 编排层（幂等 / 去重 / 预排 / 降级）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/proactive.md §1.1（档位去重 · 跨档不补发）
//       + §1.2（两档送达 / 免打扰 / 拒权降级 / 强停边界）
//       + §1.4（诚实降级：不谎称已通知 / 总开关关闭）
//       + 2026-11-23 批 6 派发简报 §三·1/§三·4/§三·5/§三·7/§三·8
//
// 【覆盖】
//   · 扫描**幂等**：重扫不重发（`alerted` 去重位置盘）；
//   · **预排即置位**：预排后到达当天**不双发**；
//   · 提醒总开关关闭：通知不发、**补报也不发**，但档位照常置位（不补发历史）；
//   · 拒权：全渠道静默 + 应用内补报 + **一次性**引导（再次不索权）；
//   · 落盘失败：**不投递**（不谎称已通知）。
// ============================================================================

import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/notify/alert_orchestrator.dart';
import 'package:cc_helper_app/notify/notify_prefs.dart';
import 'package:cc_helper_app/notify/reminder_scheduler.dart';
import 'package:cc_helper_app/settings/notification_permission.dart';
import 'package:flutter_test/flutter_test.dart';

import 'notify_fakes.dart';

/// 造一条物品（**直填到期日**；`days` = 距到期天数）。
Map<String, dynamic> _item(
  String id,
  String name,
  int days, {
  bool acked = false,
}) {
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
    if (acked) 'ackAt': 1,
  };
}

/// 建一份只含一件物品的库。
void _seedDb(List<Map<String, dynamic>> items) {
  final db = coreDefaults();
  db['items'] = items;
  setDB(db);
}

/// 把库里某件物品的到期日推进到「距今 N 天」（**保留 alerted 位**）。
void _setDays(String id, int days) {
  final items = getDB()!['items'] as List<dynamic>;
  final expiry = coreToday().add(Duration(days: days));
  for (final raw in items) {
    final item = raw as Map<String, dynamic>;
    if (item['id'] == id) item['directExpiry'] = coreToIso(expiry);
  }
}

/// 运行时设置（**默认**：提醒开、免打扰关、阈值 7、无准点）。
NotifyRuntimeSettings _settings({
  bool notifyEnabled = true,
  bool dndEnabled = false,
  int dndEnd = 8 * 60,
  bool canScheduleExact = false,
  int thresholdDays = 7,
}) {
  return NotifyRuntimeSettings(
    notifyEnabled: notifyEnabled,
    dndEnabled: dndEnabled,
    dndStartMinute: 22 * 60,
    dndEndMinute: dndEnd,
    thresholdDays: thresholdDays,
    canScheduleExact: canScheduleExact,
  );
}

/// 取物品的 `alerted` 位串。
String _alertedOf(String id) {
  final items = getDB()!['items'] as List<dynamic>;
  for (final raw in items) {
    final item = raw as Map<String, dynamic>;
    if (item['id'] == id) return '${item['alerted'] ?? ''}';
  }
  return '';
}

void main() {
  // ⚠️ **会话内兜底是进程级全局** → 每例重置（否则跨用例串味，变异不红）。
  tearDown(NotifySessionMemory.reset);

  group('扫描幂等 · alerted 去重', () {
    test('同一物品重扫**不重发**（alerted 去重位置盘）', () async {
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 3)]);
      final gateway = FakeNotifyGateway();
      final prefs = MemoryNotifyPrefs();
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: prefs,
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );

      final first = await orchestrator.scan(
        settings: _settings(),
        foreground: true,
      );
      expect(gateway.shown.length, 1, reason: '首次扫描发一条');
      expect(first.delivered.length, 1);
      expect(_alertedOf('i1'), contains('3'), reason: '档位已置位');

      final second = await orchestrator.scan(
        settings: _settings(),
        foreground: true,
      );
      expect(gateway.shown.length, 1, reason: '重扫**不重发**（PRO-AC-02）');
      expect(second.delivered, isEmpty);
    });

    test('跨档：一次扫描只发一条（最紧迫档），越过的档位一并置位', () async {
      // 剩 1 天 → 到达 0/1/T7 三档 → 只发最紧迫的「1 天档」。
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 1)]);
      final gateway = FakeNotifyGateway();
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: MemoryNotifyPrefs(),
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );

      await orchestrator.scan(settings: _settings(), foreground: true);
      expect(gateway.shown.length, 1, reason: '一次扫描只发一条');
      final bits = _alertedOf('i1');
      expect(bits, contains('1'), reason: '最紧迫档（1 天档）');
      expect(bits, contains('3'));
      expect(bits, contains('T7'), reason: '越过的档位一并置位（不补发）');
      expect(bits, isNot(contains('0')), reason: '0 档（今天到期）尚未到达');
    });
  });

  group('准点档 · 预排即置位', () {
    test('有准点权限：未来档位被**预排**且**置位**（到达当天不双发）', () async {
      // 剩 10 天（阈值 7）→ 下一个未来档位是 T7（3 天后到达）。
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 10)]);
      final gateway = FakeNotifyGateway(exactAllowed: true);
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: MemoryNotifyPrefs(),
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );

      final outcome = await orchestrator.scan(
        settings: _settings(canScheduleExact: true),
        foreground: true,
      );
      expect(gateway.scheduled.length, 1, reason: '预排一条准点提醒');
      expect(gateway.shown, isEmpty, reason: '还没到档 → 不即时发');
      expect(outcome.scheduledExact, 1);
      expect(_alertedOf('i1'), contains('T7'), reason: '预排即置位（去重位语义=已安排）');
      final at = gateway.scheduled.first.at;
      expect(at.day, 26, reason: '到达日 = 3 天后');
      expect(at.hour, 8, reason: '定时点常量 08:00');

      // 到达当天（剩 7 天）→ 扫描**不再即时补发**（系统那条负责送达）。
      // ⚠️ **同一份库推进到期日**（保留预排时置好的 alerted 位）。
      _setDays('i1', 7);
      final gateway2 = FakeNotifyGateway(exactAllowed: true);
      final later = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway2,
        prefs: MemoryNotifyPrefs(),
        clock: () => DateTime(2026, 11, 26, 8, 5),
      );
      await later.scan(
        settings: _settings(canScheduleExact: true),
        foreground: true,
      );
      expect(gateway2.shown, isEmpty, reason: '预排即置位 → 到达当天不双发');
    });

    test('无准点权限：**不预排**（回落扫描驱动，不报错 · PRO-AC-13）', () async {
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 10)]);
      final gateway = FakeNotifyGateway(exactAllowed: false);
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: MemoryNotifyPrefs(),
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );
      final outcome = await orchestrator.scan(
        settings: _settings(canScheduleExact: false),
        foreground: true,
      );
      expect(gateway.scheduled, isEmpty);
      expect(outcome.scheduledExact, 0);
    });

    test('阈值 7 天：刚好到阈值立即提醒，超过一天排到次日 08:00', () async {
      final today = coreToday();
      DateTime atDay(int days) =>
          DateTime(today.year, today.month, today.day + days, 8);
      _seedDb(<Map<String, dynamic>>[
        _item('exact', '刚好七天的牛奶', 7),
        _item('over', '还有八天的果汁', 8),
      ]);
      final gateway = FakeNotifyGateway(exactAllowed: true);
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: MemoryNotifyPrefs(),
        clock: () => DateTime(today.year, today.month, today.day, 10),
      );

      final outcome = await orchestrator.scan(
        settings: _settings(canScheduleExact: true, thresholdDays: 7),
        foreground: true,
      );

      expect(gateway.shown.map((payload) => payload.itemId), <String>['exact']);
      expect(gateway.shown.single.bucket, AlertBucket.t);
      expect(outcome.scheduledExact, 2);
      final next = <String, DateTime>{
        for (final entry in gateway.scheduled) entry.payload.itemId: entry.at,
      };
      expect(next['exact'], atDay(4), reason: 'T7 后下一档是第 3 天');
      expect(next['over'], atDay(1), reason: '第 8 天等次日进入 T7');
      expect(_alertedOf('exact'), contains('T7'));
      expect(_alertedOf('over'), contains('T7'));
    });

    test('取消预排：物品被 ack → 撤掉预排并撤掉**未到达**的去重位', () async {
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 10)]);
      final gateway = FakeNotifyGateway(exactAllowed: true);
      final prefs = MemoryNotifyPrefs();
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: prefs,
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );
      await orchestrator.scan(
        settings: _settings(canScheduleExact: true),
        foreground: true,
      );
      expect(_alertedOf('i1'), contains('T7'));

      await orchestrator.cancelScheduledFor('i1');
      expect(gateway.cancelled.length, 1, reason: '撤掉该物品已登记的预排通知 id');
      expect(_alertedOf('i1'), isNot(contains('T7')), reason: '未到达的档位 → 撤掉去重位');
      expect(await prefs.loadScheduled(), isEmpty, reason: '预排台账清空');
    });
  });

  group('降级 · 总开关 / 拒权 / 落盘失败', () {
    test('提醒总开关关闭：通知不发、**补报也不发**，档位照常置位', () async {
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 3)]);
      final gateway = FakeNotifyGateway();
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: MemoryNotifyPrefs(),
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );

      final outcome = await orchestrator.scan(
        settings: _settings(notifyEnabled: false),
        foreground: true,
      );
      expect(gateway.shown, isEmpty, reason: '总开关关 → 通知不发');
      expect(outcome.inApp, isEmpty, reason: '总开关关 → **补报也不发**');
      expect(outcome.catchUp, isEmpty);
      expect(_alertedOf('i1'), contains('3'), reason: '档位照常置位（重开不补发历史）');
    });

    test('拒权：全渠道静默 + 应用内补报 + **一次性**引导', () async {
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 3)]);
      final gateway = FakeNotifyGateway(
        permission: NotificationPermissionState.denied,
      );
      final prefs = MemoryNotifyPrefs();
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: prefs,
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );

      final outcome = await orchestrator.scan(
        settings: _settings(),
        foreground: true,
      );
      expect(gateway.shown, isEmpty, reason: '拒权 → 全渠道静默');
      expect(outcome.permissionDenied, isTrue);
      expect(outcome.catchUp.length, 1, reason: '应用内补报（不谎称已通知）');
      expect(outcome.inApp.length, 1);
      expect(outcome.permissionGuideNeeded, isTrue, reason: '一次性引导');
      expect(gateway.permissionRequests, 1, reason: '首次需要时请求一次');

      // 再扫一次 → **不再索权**、不再重复引导。
      final again = await orchestrator.scan(
        settings: _settings(),
        foreground: true,
      );
      expect(gateway.permissionRequests, 1, reason: '再次被拒不反复索权');
      expect(again.permissionGuideNeeded, isFalse, reason: '一次性引导');
    });

    test('后台扫描（拒权）→ 台账留账 → 前台扫描补报', () async {
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 3)]);
      final gateway = FakeNotifyGateway(
        permission: NotificationPermissionState.denied,
      );
      final prefs = MemoryNotifyPrefs();
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: prefs,
        clock: () => DateTime(2026, 11, 23, 3, 0),
      );

      await orchestrator.scan(settings: _settings(), foreground: false);
      final pending = await prefs.loadPending();
      expect(pending.length, 1, reason: '后台发不出去 → 台账留账');
      expect(pending.first.reason, PendingReason.undelivered);

      // 前台扫描 → 补报（并在对话里呈现）。
      final outcome = await orchestrator.scan(
        settings: _settings(),
        foreground: true,
      );
      expect(outcome.catchUp.length, 1, reason: '下次打开应用补报');
      expect(outcome.catchUp.first.itemId, 'i1');
      expect(await prefs.loadPending(), isEmpty, reason: '补报后台账清空');
    });

    test('落盘失败：**不投递**（不谎称已通知）', () async {
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 3)]);
      final gateway = FakeNotifyGateway();
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(writable: false),
        gateway: gateway,
        prefs: MemoryNotifyPrefs(),
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );

      final outcome = await orchestrator.scan(
        settings: _settings(),
        foreground: true,
      );
      expect(gateway.shown, isEmpty, reason: '位没落盘 → 不投递');
      expect(outcome.delivered, isEmpty);
    });

    test('通知发不出去（平台失败）→ 如实转补报', () async {
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 3)]);
      final gateway = FakeNotifyGateway(showSucceeds: false);
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: MemoryNotifyPrefs(),
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );

      final outcome = await orchestrator.scan(
        settings: _settings(),
        foreground: true,
      );
      expect(gateway.shown, isEmpty);
      expect(outcome.catchUp.length, 1, reason: '没发出去 → 应用内补报');
    });
  });

  group('准点档 · 预排时刻快照与自愈对账（批 6 主理人补充裁定）', () {
    test('定时点落在**自定义免打扰窗内** → 预排后移到窗后', () async {
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 10)]);
      final gateway = FakeNotifyGateway(exactAllowed: true);
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: MemoryNotifyPrefs(),
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );

      await orchestrator.scan(
        settings: _settings(
          canScheduleExact: true,
          dndEnabled: true,
          dndEnd: 10 * 60,
        ),
        foreground: true,
      );

      expect(gateway.scheduled.length, 1);
      final at = gateway.scheduled.first.at;
      expect(at.hour, 10, reason: '定时点 08:00 落在 06:00–10:00 窗内 → 后移到 10:00');
      expect(at.minute, 0);
    });

    test('免打扰窗**变更**后 → 下一扫描**对账重排**（cancel + reschedule）', () async {
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 10)]);
      final gateway = FakeNotifyGateway(exactAllowed: true);
      final prefs = MemoryNotifyPrefs();
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: prefs,
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );
      await orchestrator.scan(
        settings: _settings(
          canScheduleExact: true,
          dndEnabled: true,
          dndEnd: 10 * 60,
        ),
        foreground: true,
      );
      expect(gateway.scheduled.length, 1);
      expect(gateway.scheduled.first.at.hour, 10);

      // 窗改成默认 22:00–08:00 → 目标时刻回到 08:00 → 对账重排。
      await orchestrator.scan(
        settings: _settings(
          canScheduleExact: true,
          dndEnabled: true,
          dndEnd: 8 * 60,
        ),
        foreground: true,
      );

      expect(gateway.cancelled.length, 1, reason: '旧的那条先撤');
      expect(gateway.scheduled.length, 2, reason: '按新快照重排一条');
      expect(gateway.scheduled.last.at.hour, 8, reason: '新时刻 = 定时点 08:00');
      expect(gateway.shown, isEmpty, reason: '对账**只改投递时刻** → 不产生双发');
    });

    test('对账**不改档位账**（alerted 不动）', () async {
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 10)]);
      final gateway = FakeNotifyGateway(exactAllowed: true);
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: MemoryNotifyPrefs(),
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );
      await orchestrator.scan(
        settings: _settings(
          canScheduleExact: true,
          dndEnabled: true,
          dndEnd: 10 * 60,
        ),
        foreground: true,
      );
      final before = _alertedOf('i1');
      await orchestrator.scan(
        settings: _settings(
          canScheduleExact: true,
          dndEnabled: true,
          dndEnd: 8 * 60,
        ),
        foreground: true,
      );
      expect(_alertedOf('i1'), before, reason: '对账只改投递时刻，不改档位账');
    });

    test('插件 pending **读不出来** → 对账整体跳过（不误撤）', () async {
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 10)]);
      final gateway = FakeNotifyGateway(exactAllowed: true);
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: MemoryNotifyPrefs(),
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );
      await orchestrator.scan(
        settings: _settings(
          canScheduleExact: true,
          dndEnabled: true,
          dndEnd: 10 * 60,
        ),
        foreground: true,
      );
      final cancelsBefore = gateway.cancelled.length;

      gateway.pendingReadable = false;
      await orchestrator.scan(
        settings: _settings(
          canScheduleExact: true,
          dndEnabled: true,
          dndEnd: 8 * 60,
        ),
        foreground: true,
      );
      expect(gateway.cancelled.length, cancelsBefore, reason: '读不到 → 不动');
      expect(gateway.scheduled.length, 1, reason: '读不到 → 不重排');
    });

    test('插件里有、台账里没有的**失效项** → 取消（物品已删）', () async {
      _seedDb(<Map<String, dynamic>>[]);
      final gateway = FakeNotifyGateway(exactAllowed: true);
      gateway.seedPending(
        const AlertPayload(
          itemId: 'gone',
          dateKey: '2026-11-30',
          title: '旧牛奶 · 还剩 3 天到期',
          body: '',
          bucket: AlertBucket.three,
        ),
      );
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: MemoryNotifyPrefs(),
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );

      await orchestrator.scan(
        settings: _settings(canScheduleExact: true),
        foreground: true,
      );

      expect(gateway.cancelled.length, 1, reason: '物品已不存在 → 撤掉这条预排');
      expect(gateway.shown, isEmpty);
    });
  });

  group('缺陷修复回归 · D-B6-02（权限三态：unknown ≠ denied）', () {
    test('unknown（读不出来）→ **保持挂起**，不降级为 undelivered（后台）', () async {
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 3)]);
      final gateway = FakeNotifyGateway(
        permission: NotificationPermissionState.unknown,
      );
      final prefs = MemoryNotifyPrefs();
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: prefs,
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );

      final outcome = await orchestrator.scan(
        settings: _settings(),
        foreground: false,
      );
      expect(gateway.shown, isEmpty, reason: 'unknown → 不发（读不出权限）');
      expect(outcome.permissionDenied, isFalse, reason: 'unknown ≠ 拒权');
      expect(outcome.permissionUnknown, isTrue);
      final pending = await prefs.loadPending();
      expect(pending.length, 1);
      expect(
        pending.first.reason,
        PendingReason.dnd,
        reason: '**保持挂起**（下个窗口再试），**不降级**为 undelivered',
      );
    });

    test('unknown（读不出来）→ 前台也**保持挂起**（应用内可见，不谎称拒权）', () async {
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 3)]);
      final gateway = FakeNotifyGateway(
        permission: NotificationPermissionState.unknown,
      );
      final prefs = MemoryNotifyPrefs();
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: prefs,
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );

      final outcome = await orchestrator.scan(
        settings: _settings(),
        foreground: true,
      );
      expect(gateway.shown, isEmpty);
      expect(outcome.catchUp, isEmpty, reason: 'unknown → 不算「补报」（没确定没发出去）');
      expect(outcome.inApp.length, 1, reason: '应用内照常可见（打开即见）');
      final pending = await prefs.loadPending();
      expect(pending.first.reason, PendingReason.dnd);
    });

    test('unknown → **不烧掉一次性引导标志**（S-B6-02）', () async {
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 3)]);
      final gateway = FakeNotifyGateway(
        permission: NotificationPermissionState.unknown,
      );
      final prefs = MemoryNotifyPrefs();
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: prefs,
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );

      final outcome = await orchestrator.scan(
        settings: _settings(),
        foreground: true,
      );
      expect(outcome.permissionGuideNeeded, isFalse, reason: 'unknown → 不展示引导');
      expect(
        await prefs.hasShownPermissionGuide(),
        isFalse,
        reason: 'unknown → **不置**引导标志（留待真拒权时用）',
      );
    });
  });

  group('缺陷修复回归 · D-B6-03（对账重排不永久丢提醒）', () {
    test('窗变更 + **新时刻已过** → **不动旧排程**（不先撤后重排）', () async {
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 10)]);
      final gateway = FakeNotifyGateway(exactAllowed: true);
      final prefs = MemoryNotifyPrefs();
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: prefs,
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );
      await orchestrator.scan(
        settings: _settings(
          canScheduleExact: true,
          dndEnabled: true,
          dndEnd: 10 * 60,
        ),
        foreground: true,
      );
      expect(gateway.scheduled.length, 1);

      // 扫描时刻已过新快照时刻（12:00 > 08:00）→ 不动旧排程。
      final later = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: prefs,
        clock: () => DateTime(2026, 11, 26, 12, 0),
      );
      await later.scan(
        settings: _settings(
          canScheduleExact: true,
          dndEnabled: true,
          dndEnd: 8 * 60,
        ),
        foreground: true,
      );

      expect(gateway.cancelled, isEmpty, reason: '新时刻已过 → **不撤**旧排程');
      expect(gateway.scheduled.length, 1, reason: '不重排（等扫描路径兜底）');
    });

    test('撤旧后**重排失败** → 恢复旧时刻；仍失败 → **撤掉 alerted 位**（不永久丢提醒）', () async {
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 10)]);
      final gateway = FakeNotifyGateway(exactAllowed: true);
      final prefs = MemoryNotifyPrefs();
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: prefs,
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );
      await orchestrator.scan(
        settings: _settings(
          canScheduleExact: true,
          dndEnabled: true,
          dndEnd: 10 * 60,
        ),
        foreground: true,
      );
      expect(_alertedOf('i1'), contains('T7'), reason: '预排即置位');
      final scheduledBefore = gateway.scheduled.length;

      // 让**后续**所有预排失败（模拟排程抛异常 / 平台失败）。
      gateway.scheduleSucceeds = false;
      final later = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: prefs,
        clock: () => DateTime(2026, 11, 24, 9, 0),
      );
      await later.scan(
        settings: _settings(
          canScheduleExact: true,
          dndEnabled: true,
          dndEnd: 8 * 60,
        ),
        foreground: true,
      );

      expect(gateway.scheduled.length, scheduledBefore, reason: '重排与恢复都没排上');
      expect(
        _alertedOf('i1'),
        isNot(contains('T7')),
        reason: '**撤掉 alerted 位** → 下一扫描走 fresh 路径如实补报（不永久丢提醒）',
      );
    });
  });

  group('缺陷修复回归 · P1-1（编排层拒权闸自己有钉子）', () {
    test('fake 拆掉自己的权限闸后，**编排层仍拦住拒权**（不发出）', () async {
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 3)]);
      final gateway = FakeNotifyGateway(
        permission: NotificationPermissionState.denied,
      )..permissionAgnostic = true; // 拆掉 fake 的闸 → 只剩编排层的闸
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: MemoryNotifyPrefs(),
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );

      final outcome = await orchestrator.scan(
        settings: _settings(),
        foreground: true,
      );
      expect(gateway.shown, isEmpty, reason: '编排层自己拦住拒权（**全渠道静默**）');
      expect(outcome.permissionDenied, isTrue);
      expect(outcome.catchUp.length, 1, reason: '拒权 → 应用内如实补报');
    });

    test('拒权 × 免打扰挂起 → 出窗冲刷（**前台**：当场补报）', () async {
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 3)]);
      final gateway = FakeNotifyGateway(
        permission: NotificationPermissionState.denied,
      );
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
      expect(gateway.shown, isEmpty, reason: '时段内不弹');
      expect((await prefs.loadPending()).first.reason, PendingReason.dnd);

      // 出时段 → 冲刷时仍拒权 → 前台当场补报。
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
      expect(gateway.shown, isEmpty);
      expect(outcome.catchUp.length, 1, reason: '出窗冲刷遇拒权 → 当场补报');
      expect(
        await prefs.loadPending(),
        isEmpty,
        reason: '前台当场补报 → 台账条目**已消费**（不重复补报）',
      );
    });

    test('拒权 × 免打扰挂起 → 出窗冲刷（**后台**：转未送达，等前台补报）', () async {
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 3)]);
      final gateway = FakeNotifyGateway(
        permission: NotificationPermissionState.denied,
      );
      final prefs = MemoryNotifyPrefs();
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: prefs,
        clock: () => DateTime(2026, 11, 23, 23, 30),
      );
      await orchestrator.scan(
        settings: _settings(dndEnabled: true),
        foreground: false,
      );

      final later = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: prefs,
        clock: () => DateTime(2026, 11, 24, 8, 10),
      );
      final outcome = await later.scan(
        settings: _settings(dndEnabled: true),
        foreground: false,
      );
      expect(gateway.shown, isEmpty);
      expect(outcome.catchUp, isEmpty, reason: '后台无处呈现 → 不补报');
      final pending = await prefs.loadPending();
      expect(pending.first.reason, PendingReason.undelivered, reason: '转「未送达」');
    });
  });

  group('补测 · P2-2（正向终局一次：ack 物品到期）', () {
    test('ack 物品过期 → 出窗扫描 → **恰一条**终局提示 + 写 handledAt + 重扫零新增', () async {
      // 已 ack 且已过期 → 终局扫描写 handledAt 并产出**一条**终局提示。
      _seedDb(<Map<String, dynamic>>[_item('i1', '过期牛奶', -2, acked: true)]);
      final gateway = FakeNotifyGateway();
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: MemoryNotifyPrefs(),
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );

      final outcome = await orchestrator.scan(
        settings: _settings(),
        foreground: true,
      );
      expect(outcome.finalsScanned, isTrue);
      expect(gateway.shown.length, 1, reason: '**恰一条**终局提示');
      expect(gateway.shown.first.title, contains('过期牛奶'), reason: '含物品名');
      final items = getDB()!['items'] as List<dynamic>;
      final item = items.first as Map<String, dynamic>;
      expect(item.containsKey('handledAt'), isTrue, reason: '终局归档已写');

      // 重扫 → 零新增（不重复终局提示）。
      final again = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: MemoryNotifyPrefs(),
        clock: () => DateTime(2026, 11, 23, 10, 5),
      );
      final second = await again.scan(settings: _settings(), foreground: true);
      expect(gateway.shown.length, 1, reason: '重扫**零新增**');
      expect(second.delivered, isEmpty);
    });
  });

  group('缺陷修复回归 · C-B6-04（收养分支校验档位一致性）', () {
    test('插件有、台账无，且**档位与当前物品数据不一致** → 按失效取消', () async {
      // 物品剩 5 天 → 下一个未来档位是「3 档」；插件里挂着的是「T 档」→ 旧档位。
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 5)]);
      final gateway = FakeNotifyGateway(exactAllowed: true);
      gateway.seedPending(
        const AlertPayload(
          itemId: 'i1',
          dateKey: '2026-11-28',
          title: '牛奶 · 还剩 5 天到期',
          body: '',
          bucket: AlertBucket.t,
        ),
      );
      final prefs = MemoryNotifyPrefs();
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: prefs,
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );

      await orchestrator.scan(
        settings: _settings(canScheduleExact: true),
        foreground: true,
      );

      expect(
        gateway.cancelled.length,
        1,
        reason: '档位不一致（改期后的旧通知）→ **取消**，不得合法化弹过期内容',
      );
      final scheduled = await prefs.loadScheduled();
      expect(
        scheduled.map((ScheduledAlert item) => item.bucket).toList(),
        <AlertBucket>[AlertBucket.three],
        reason: '只留**本趟自己排的**那一档；旧档位**不收养**',
      );
    });

    test('插件有、台账无，且**档位一致** → 收养进台账（继续按新快照排程）', () async {
      // 物品剩 5 天 → 下一个未来档位是「3 档」→ 与插件里的档位一致 → 收养。
      _seedDb(<Map<String, dynamic>>[_item('i1', '牛奶', 5)]);
      final gateway = FakeNotifyGateway(exactAllowed: true);
      gateway.seedPending(
        const AlertPayload(
          itemId: 'i1',
          dateKey: '2026-11-28',
          title: '牛奶 · 还剩 5 天到期',
          body: '',
          bucket: AlertBucket.three,
        ),
      );
      final prefs = MemoryNotifyPrefs();
      final orchestrator = AlertOrchestrator(
        storage: FakeAlertStorage(),
        gateway: gateway,
        prefs: prefs,
        clock: () => DateTime(2026, 11, 23, 10, 0),
      );

      await orchestrator.scan(
        settings: _settings(canScheduleExact: true),
        foreground: true,
      );

      expect(gateway.cancelled, isEmpty, reason: '档位一致 → 不取消');
      final scheduled = await prefs.loadScheduled();
      expect(scheduled.length, 1, reason: '收养进台账');
      expect(scheduled.first.bucket, AlertBucket.three);
    });
  });
}
