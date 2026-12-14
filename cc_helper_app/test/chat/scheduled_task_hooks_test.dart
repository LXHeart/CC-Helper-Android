// ============================================================================
// test/chat/scheduled_task_hooks_test.dart —— 回前台钩子与生产引擎装配的接线级测试
// ----------------------------------------------------------------------------
// 依据：
//   · 工单 docs/development/personal-agent-2026-12-10/workorders/PA-2B.md
//     §3 步骤 5（到点检查挂接）、步骤 9（到期巡检挂接）、§4 测试行 5 / 9；
//   · 评审 PA-2B T3 / T8：`onAppResumed()` 里对 `runScheduledTaskDueCheck()` 与
//     `runExpiryCheckIfDue()` 的两处调用在 test/ 零引用（删掉两行没有测试会红）；
//     `runExpiryCheckIfDue` 的提前天数 / 免打扰 / 频控日也没有接线级覆盖；
//     生产 `toolServicesProvider` 的引擎工厂（`engineOrNull` 真实路径）零覆盖。
//
// 【覆盖】（照 test/chat/daily_ritual_chat_test.dart 的测试台先例）
//   ① 盘上有一条已到点的定时任务 → `onAppResumed()` → 通知网关恰收到 1 条
//      该任务的通知，执行结果写回盘上（不是只有方法没人调）；
//   ② 同一天再调一次 → 不重复发（水位已越过那个执行点）；
//   ③ 到期巡检：有 1 天内到期的物品 → 恰 1 条汇总提醒、频控日写成今天；
//      同日再调不重发；
//   ③b 经 `onAppResumed()` 跑到期巡检（注入时钟、物品到期日按同一固定
//      「今天」算）：盘上有到期物品 → 恰 1 条汇总、频控日写今天；同日再次回前台
//      不重复发（评审 T3：删掉 `onAppResumed` 里的挂接会红）；
//   ④ 提前天数从轻偏好读（1 天 → 3 天后到期的不提；7 天 → 提）；
//   ⑤ 免打扰窗口内 → 不发、不写频控日（窗口结束后再查）；
//   ⑥ 生产装配的 `toolServicesProvider.scheduledTaskCommands` 能用真实引擎工厂
//      暂停任务（不是只有「引擎没接上」的降级路径）。
//
// ⚠️ 本文件不运行测试（流程串行执行）；断言照实现逐条推演。
// ============================================================================

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/domain_models.dart' show ExpiryRecord;
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow;
import 'package:cc_helper_app/core_logic/scheduled_task/scheduled_task.dart';
import 'package:cc_helper_app/notify/expiry_check.dart'
    show kExpiryCheckAlertItemId;
import 'package:cc_helper_app/notify/notify_prefs.dart';
import 'package:cc_helper_app/notify/scheduled_task_engine.dart'
    show scheduledTaskAlertItemId;
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/storage/storage_session.dart' show StorageSession;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../notify/notify_fakes.dart';
import '../support/fake_raw_store.dart';
import '../support/mocks.dart';

/// 造一份独立的内存存储会话（每用例一份）。
Future<StorageSession> _buildSession() async {
  final store = FakeRawStore();
  final queue = SerialWriteQueue();
  final service = StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
  final session = StorageSession(service);
  await session.load();
  return session;
}

/// 测试台：真实对话控制器 + 真实存储 + 假通知网关。
class _HooksRig {
  /// 构造测试台。
  _HooksRig({
    required this.container,
    required this.session,
    required this.gateway,
    required this.prefs,
  });

  /// Riverpod 容器（用例结束 dispose）。
  final ProviderContainer container;

  /// 真实存储会话（可查库）。
  final StorageSession session;

  /// 假通知网关（记录发过什么）。
  final FakeNotifyGateway gateway;

  /// 轻偏好（设置 + 频控键，同一份）。
  final MemorySettingsPrefs prefs;

  /// 对话控制器。
  ChatController get controller =>
      container.read(chatControllerProvider.notifier);

  /// 已发通知里属于某条定时任务的那些（按合成 itemId 过滤）。
  List<Object> scheduledTaskPushes(String taskId) => gateway.shown
      .where((payload) => payload.itemId == scheduledTaskAlertItemId(taskId))
      .toList();

  /// 已发的到期巡检汇总（按合成 itemId 过滤）。
  List<Object> expiryCheckPushes() => gateway.shown
      .where((payload) => payload.itemId == kExpiryCheckAlertItemId)
      .toList();
}

Future<_HooksRig> _buildRig({Map<String, Object>? prefs}) async {
  final session = await _buildSession();
  final settingsPrefs = MemorySettingsPrefs(prefs);
  final gateway = FakeNotifyGateway();
  final container = ProviderContainer(
    overrides: [
      storageSessionProvider.overrideWithValue(session),
      keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
      llmClientProvider.overrideWithValue(ScriptedLlmClient()),
      chatHistoryProvider.overrideWithValue(_EmptyHistory()),
      notifyGatewayProvider.overrideWithValue(gateway),
      notifyPrefsProvider.overrideWith((ref) async => MemoryNotifyPrefs()),
      settingsPrefsProvider.overrideWith((ref) async => settingsPrefs),
    ],
  );
  addTearDown(container.dispose);
  return _HooksRig(
    container: container,
    session: session,
    gateway: gateway,
    prefs: settingsPrefs,
  );
}

class _EmptyHistory implements ChatHistorySource {
  @override
  Future<ChatHistoryPage> loadOlder({String? beforeId, int limit = 50}) async =>
      ChatHistoryPage.empty;
}

/// 固定「现在」= 设备本地 2026-12-14 08:00（周一）。
DateTime _fixedNow() => DateTime(2026, 12, 14, 8, 0);

/// 把 `coreNow` 固定到 [_fixedNow]，用例结束还原（同今日页测试的硬件守则）。
void _pinClock() {
  coreNow = _fixedNow;
  addTearDown(() => coreNow = DateTime.now);
}

/// 造一条**已到点**的定时任务：每天 07:59、建立于 07:58，「现在」08:00
/// → 今天 07:59 那一次到点且落在扫描窗口里。
Future<void> _seedDueTask(
  StorageSession session, {
  String id = 'st_hook',
}) async {
  final createdAt = DateTime(2026, 12, 14, 7, 58).millisecondsSinceEpoch;
  final written = await session.service.scheduledTaskStore.mutate(
    (List<ScheduledTaskRecord> tasks) => <ScheduledTaskRecord>[
      ...tasks,
      ScheduledTaskRecord(
        id: id,
        title: '交物业费',
        trigger: const ScheduledTaskTrigger(
          repeat: scheduledTaskRepeatDaily,
          time: '07:59',
        ),
        actionKind: scheduledTaskActionRemind,
        action: const <String, dynamic>{},
        status: scheduledTaskStatusActive,
        createdAt: createdAt,
        updatedAt: createdAt,
      ),
    ],
  );
  expect(written['ok'], isTrue, reason: '造数：定时任务写盘失败（${written['reason']}）');
}

ScheduledTaskRecord _taskById(List<ScheduledTaskRecord> tasks, String id) =>
    tasks.singleWhere((ScheduledTaskRecord task) => task.id == id);

Future<List<ScheduledTaskRecord>> _tasksOf(StorageSession session) async =>
    (await session.service.scheduledTaskStore.loadState()).tasks;

/// 造一件 [day] 当天到期的物品（`YYYY-MM-DD` 直填到期日）。
Future<void> _seedExpiryItemOn(_HooksRig rig, DateTime day) async {
  final created = await rig.container
      .read(toolServicesProvider)
      .expiry
      .add(
        ExpiryRecord(
          id: 'ex1',
          name: '牛奶',
          categoryId: 'cat_food',
          categoryName: '食品',
          directExpiryDate: _isoDate(day),
        ),
      );
  expect(created.id, 'ex1');
}

/// 今天 = 2026-12-14，造一件 [daysAhead] 天后到期的物品。
Future<void> _seedExpiryItem(_HooksRig rig, {required int daysAhead}) =>
    _seedExpiryItemOn(
      rig,
      DateTime(2026, 12, 14).add(Duration(days: daysAhead)),
    );

/// 设备本地 `YYYY-MM-DD`（与 `todayIso` 同形；测试只用来断言频控日）。
String _isoDate(DateTime day) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${day.year.toString().padLeft(4, '0')}-${two(day.month)}-'
      '${two(day.day)}';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('回前台：已到点的定时任务恰发一条通知，执行结果写回盘上（T3）', () async {
    _pinClock();
    final rig = await _buildRig();
    await _seedDueTask(rig.session);

    await rig.controller.onAppResumed();

    expect(
      rig.scheduledTaskPushes('st_hook'),
      hasLength(1),
      reason: 'onAppResumed 里确实挂着 runScheduledTaskDueCheck（删掉那行这条会红）',
    );
    final task = _taskById(await _tasksOf(rig.session), 'st_hook');
    expect(task.lastResult, scheduledTaskResultSuccess, reason: '执行结果写回');
    expect(
      task.lastRunAt,
      DateTime(2026, 12, 14, 7, 59).millisecondsSinceEpoch,
      reason: '执行点 = 今天 07:59 那一次',
    );
  });

  test('回前台：同一天再调一次不重复发（水位已越过那个执行点）', () async {
    _pinClock();
    final rig = await _buildRig();
    await _seedDueTask(rig.session);

    await rig.controller.onAppResumed();
    await rig.controller.onAppResumed();

    expect(rig.scheduledTaskPushes('st_hook'), hasLength(1));
  });

  test('到期巡检：进入前台恰发一条汇总、频控日写今天；同日再调不重发（T3）', () async {
    _pinClock();
    final rig = await _buildRig();
    await _seedExpiryItem(rig, daysAhead: 1);

    await rig.controller.runExpiryCheckIfDue(
      clock: () => DateTime(2026, 12, 14, 9, 0),
    );

    expect(rig.expiryCheckPushes(), hasLength(1), reason: '1 天内到期的物品 → 一条汇总');
    expect(
      rig.prefs.getString(SettingsPrefKeys.expiryCheckSentDate),
      '2026-12-14',
      reason: '巡检跑到「有候选」时频控日写今天',
    );

    await rig.controller.runExpiryCheckIfDue(
      clock: () => DateTime(2026, 12, 14, 10, 0),
    );
    expect(rig.expiryCheckPushes(), hasLength(1), reason: '同日不重发');
  });

  test('回前台链路：临期物品只汇总一次，并按受控日期频控（T3）', () async {
    _pinClock();
    final rig = await _buildRig();
    final today = _fixedNow();
    await _seedExpiryItemOn(rig, today);

    await rig.controller.onAppResumed(clock: _fixedNow);

    expect(
      rig.expiryCheckPushes(),
      hasLength(1),
      reason:
          '删掉 chat_controller 里 onAppResumed 的 runExpiryCheckIfDue() 那行 → 这条会红',
    );
    expect(
      rig.prefs.getString(SettingsPrefKeys.expiryCheckSentDate),
      _isoDate(today),
      reason: '经回前台链路也把频控日写成注入的今天',
    );

    await rig.controller.onAppResumed(clock: _fixedNow);

    expect(rig.expiryCheckPushes(), hasLength(1), reason: '同日再次回前台不重复汇总');
    expect(
      rig.prefs.getString(SettingsPrefKeys.expiryCheckSentDate),
      _isoDate(today),
      reason: '同日防重不改变已消费的频控日',
    );
  });

  test('到期巡检：提前天数按轻偏好读（1 天不提醒、7 天提醒）', () async {
    _pinClock();
    final narrow = await _buildRig(
      prefs: <String, Object>{SettingsPrefKeys.expiryCheckAheadDays: '1'},
    );
    await _seedExpiryItem(narrow, daysAhead: 3);
    await narrow.controller.runExpiryCheckIfDue(
      clock: () => DateTime(2026, 12, 14, 9, 0),
    );
    expect(
      narrow.expiryCheckPushes(),
      isEmpty,
      reason: '提前 1 天 → 3 天后到期的不在巡检范围（设置值真的被读进来）',
    );

    final wide = await _buildRig(
      prefs: <String, Object>{SettingsPrefKeys.expiryCheckAheadDays: '7'},
    );
    await _seedExpiryItem(wide, daysAhead: 3);
    await wide.controller.runExpiryCheckIfDue(
      clock: () => DateTime(2026, 12, 14, 9, 0),
    );
    expect(
      wide.expiryCheckPushes(),
      hasLength(1),
      reason: '提前 7 天 → 3 天后到期的提醒',
    );
  });

  test('到期巡检：免打扰窗口内不发、不写频控日（窗口结束后再查）', () async {
    _pinClock();
    final rig = await _buildRig(
      prefs: <String, Object>{
        SettingsPrefKeys.dndStart: '08:00',
        SettingsPrefKeys.dndEnd: '10:00',
      },
    );
    final settings = SettingsStore(session: rig.session);
    expect(await settings.saveDndEnabled(true), isTrue, reason: '造数：打开免打扰');
    await _seedExpiryItem(rig, daysAhead: 1);

    // 09:00 落在 08:00–10:00 窗口内（开始 / 结束分钟数没对调）。
    await rig.controller.runExpiryCheckIfDue(
      clock: () => DateTime(2026, 12, 14, 9, 0),
    );
    expect(rig.expiryCheckPushes(), isEmpty, reason: '免打扰窗口内不发');
    expect(
      rig.prefs.getString(SettingsPrefKeys.expiryCheckSentDate),
      isNull,
      reason: '免打扰不消费今天（窗口结束后再查）',
    );

    // 窗口外（11:00）→ 正常发、写频控日。
    await rig.controller.runExpiryCheckIfDue(
      clock: () => DateTime(2026, 12, 14, 11, 0),
    );
    expect(rig.expiryCheckPushes(), hasLength(1), reason: '窗口外补发');
    expect(
      rig.prefs.getString(SettingsPrefKeys.expiryCheckSentDate),
      '2026-12-14',
    );
  });

  test('生产装配：toolServicesProvider 的定时任务命令层用真实引擎工厂（T8）', () async {
    _pinClock();
    final rig = await _buildRig();
    await _seedDueTask(rig.session, id: 'st_prod');

    final commands = rig.container
        .read(toolServicesProvider)
        .scheduledTaskCommands;
    expect(commands, isNotNull, reason: '生产装配必接定时任务命令层');
    final change = await commands!.pause('st_prod');
    expect(change.ok, isTrue, reason: '引擎工厂真的建出了可用引擎（不是「没接上」降级）');
    final task = _taskById(await _tasksOf(rig.session), 'st_prod');
    expect(task.status, scheduledTaskStatusPaused, reason: '暂停真落盘');
  });
}
