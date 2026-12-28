// ============================================================================
// notify/todo_reminder_publisher.dart —— 发布门第 8 关的**发布口**（批 9 S5）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §3.5（第 8 关：
//       NotificationService.show；成功 → publishState=ok；失败 → publishFailed）
//       + §3.5 补偿序（权限拒绝**不认领**——受阻如实记录，保留提醒资格，
//       PRO-AC-29）+ §4.1（三渠道 + 分条分组 + 摘要静默）+ §4.2（动作与
//       深链载荷）+ AD-018（单条显式声音，未指定默认静默状态栏）+
//       AD-025（分条通知系统分组、通知直接完成、无稍后提醒）。
//
// 【S5 交付面】（替换 S4 的最小静默实现；端口 [TodoReminderPublishPort] 不变，
//   门与账不动——S4 交付面的「单点替换位」就此兑现）
//   · 三渠道：`todo_reminder_silent`（Importance.low 无声）/ `todo_reminder_sound`
//     （Importance.default 默认声）/ `todo_group_summary`（永远静默）；
//   · 渠道路由：单条显式(sound/silent)；缺省静默（U12；PRO-AC-24 / PRO-AC-61）；
//   · 分条入组：每条待办独立通知（id = `todoNotificationIdFor(todoId)` 稳定，
//     与 expiry `notificationIdFor` 命名空间隔离），统一 `groupKey`，子通知
//     `groupAlertBehavior=children`（发声资格全部来自子通知自身渠道）；
//   · 组摘要：`setAsGroupSummary` + 静默摘要渠道；创建/更新/增减成员**不额外
//     响铃、不占消费、不重发旧子项**（PRO-AC-62）；末条移除后撤销空摘要；
//   · 动作「完成」：`showsUserInterface:false` + `cancelNotification:false`
//     ——**提交成功才撤通知**（PRO-AC-51/52：通知消失不等于成功；失败时通知
//     保留在栏上，可重试），后台事务在 `todo_complete_action.dart`；
//   · 正文点击 → 深链本地详情（payload `todo-reminder|id|rev|gen`，S4 同款）。
//
// 【可见通知台账（registry）】
//   · 组摘要的计数来源 = 本台账（SharedPreferences JSON；**仅呈现态**，不承载
//     业务事实——权威永远在 todo 信封）；
//   · 台账读写失败 → 摘要按尽力而为降级（不阻断子通知发布；不假报计数准确）。
// ============================================================================

import 'dart:convert';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../core_logic/core/core.dart' show coreNow;
import '../core_logic/todo/todo.dart' show todoNormalizeDeadlineRevision;
import '../settings/settings_store.dart';
import '../storage/storage_service.dart' show TodoStore;
import 'notification_service.dart';
import 'notify_copy.dart';
import 'schedule_reminder.dart' show isScheduleAlarmId;
import 'todo_alarm_bridge.dart'
    show
        kTodoAlarmChannel,
        todoAlarmRequestCode,
        loadTodoSettingsPrefs,
        todoGroupSummaryNotificationId,
        todoNotificationIdFor;

/// todo 通知的**统一组键**（§4.1：分条入同一系统分组）。
const String kTodoNotifyGroupKey = 'cc_helper.todo_reminders';

/// 有声渠道 id（§4.1：Importance.default、默认声音）。
const String kTodoSoundChannelId = 'todo_reminder_sound';

/// 组摘要专用渠道 id（§4.1：Importance.low、无声——摘要**永远静默**）。
const String kTodoSummaryChannelId = 'todo_group_summary';

/// shade 核账的**发布宽限期**（毫秒）：刚登记的子通知允许短暂滞后于系统栏
///   快照（publish 与对账并发交叠的窗口）；宽限内不做「不在栏 → 摘账」判定。
const int kShadeReconcileGraceMs = 10000;

/// 一条 todo 提醒的**发布请求**（载荷最小化：身份 + 呈现文案；无业务状态）。
class TodoReminderPublishRequest {
  /// 构造发布请求。
  const TodoReminderPublishRequest({
    required this.todoId,
    required this.deadlineRevision,
    required this.generation,
    required this.title,
    this.body = '',
    this.sound = 'silent',
    this.ringing = false,
  });

  /// 待办 id。
  final String todoId;

  /// 业务截止版本（随载荷回传，深链/完成动作要核版本）。
  final int deadlineRevision;

  /// 技术代（诚实态反馈要核对 generation，PRO-AC-54）。
  final int generation;

  /// 通知标题（触发时**重读库**取的当前标题，不信任旧载荷）。
  final String title;

  /// 通知正文（截止文案）。
  final String body;

  /// 单条声音覆盖（`inherit` / `silent` / `sound`；渠道路由用）。
  final String sound;

  /// 由应用内闹钟服务独占响铃，不进入普通通知组。
  final bool ringing;
}

/// todo 提醒发布口（发布门第 8 关的唯一出口）。
abstract class TodoReminderPublishPort {
  /// 初始化（建渠道等；**失败不抛**，返回 false = 本会话发布不可用）。
  Future<bool> ensureReady();

  /// 通知权限是否允许（**受阻 → 门不认领**，PRO-AC-29）。
  Future<bool> canNotify();

  /// 发布一条提醒。返回 false = 没发出去（门记 `publishFailed`）。
  Future<bool> publish(TodoReminderPublishRequest request);
}

// ---------------------------------------------------------------------------
// 渠道路由（单条显式 sound/silent；缺省静默 U12）
// ---------------------------------------------------------------------------

/// 解析**有效渠道**：单条 `sound` → 有声渠道；其余（`silent` / 缺省 / 脏值）
/// → 静默渠道（不再有全局默认声音可跟随）。
///
/// ⚠️ 纯函数；闭集外的脏值一律回落静默（不猜）。
String todoChannelIdFor({required String sound}) {
  return sound == 'sound' ? kTodoSoundChannelId : kTodoSilentChannelId;
}

/// 静默渠道 id（§4.1：Importance.low、无声、无震动；状态栏仍在）。
const String kTodoSilentChannelId = 'todo_reminder_silent';

// ---------------------------------------------------------------------------
// 可见通知子项台账（组摘要计数的唯一来源；仅呈现态）
// ---------------------------------------------------------------------------

/// 台账里的一条**可见子通知**。
class TodoNotifyChildEntry {
  /// 构造条目。
  const TodoNotifyChildEntry({
    required this.todoId,
    required this.notificationId,
    required this.title,
    this.deadlineRevision,
    this.atMs = 0,
  });

  /// 待办 id。
  final String todoId;

  /// 系统通知 id（`todoNotificationIdFor(todoId)`）。
  final int notificationId;

  /// 发布时的标题（摘要只计数不展开；标题仅日志用途）。
  final String title;

  /// 发布时的截止版本。旧台账没有此字段，不能据此判断改期。
  final int? deadlineRevision;

  /// 本次登记时刻（毫秒；S5b shade 核账宽限期用。0 = 旧版本条目，无宽限）。
  final int atMs;

  /// 同一待办改期后复用通知 ID，需同时核对截止版本和登记时间。
  bool samePublication(TodoNotifyChildEntry other) =>
      todoId == other.todoId &&
      notificationId == other.notificationId &&
      deadlineRevision == other.deadlineRevision &&
      atMs == other.atMs;

  /// 解码一条（形状不对 → null，不猜）。
  static TodoNotifyChildEntry? tryDecode(Object? raw) {
    if (raw is! Map) return null;
    final todoId = raw['todoId'];
    final notificationId = raw['notificationId'];
    if (todoId is! String || todoId.isEmpty) return null;
    if (notificationId is! num || !notificationId.isFinite) return null;
    final at = raw['atMs'];
    final revision = raw['deadlineRevision'];
    return TodoNotifyChildEntry(
      todoId: todoId,
      notificationId: notificationId.toInt(),
      title: raw['title'] is String ? raw['title']! as String : '',
      deadlineRevision: revision is int && revision > 0 ? revision : null,
      atMs: at is num && at.isFinite && at >= 0 ? at.toInt() : 0,
    );
  }

  /// 编码。
  Map<String, Object?> encode() => <String, Object?>{
    'todoId': todoId,
    'notificationId': notificationId,
    'title': title,
    if (deadlineRevision != null) 'deadlineRevision': deadlineRevision,
    'atMs': atMs,
  };
}

/// 可见通知子项台账（SharedPreferences JSON；**读改写以重读为准**，跨 isolate
///   最后一写者胜——台账只影响摘要计数，写坏不伤业务事实，AD-029 同款收敛）。
class TodoNotifyChildRegistry {
  /// 构造（prefs 可空 = 不可读 → 空台账降级）。
  const TodoNotifyChildRegistry(this._prefs);

  final SettingsPrefs? _prefs;

  /// 读前刷新底层偏好缓存（**批 9 S5b · D-B9-01 设备复验修正**）。
  ///
  /// ⚠️ `shared_preferences` 的值缓存是 **isolate 级**的：闹钟到点的发布跑在
  ///   headless isolate（独立缓存，落盘后进程退出），常驻主 isolate 的缓存
  ///   **不会**因此更新——台账读到的会是陈旧快照（设备实证：headless 刚登记
  ///   的子项被划掉后，主 isolate 对账读到空账 → 不摘除）。故任何读台账的
  ///   路径先 reload 从平台重取；reload 失败 → 按原缓存继续（尽力而为面，
  ///   不阻断；MemorySettingsPrefs 测试替身无此语义，跳过）。
  Future<void> _refreshFromDisk(SettingsPrefs prefs) async {
    if (prefs is! SharedSettingsPrefs) return;
    try {
      await prefs.prefs.reload();
    } on Object {
      // 刷新失败不阻断：按当前缓存尽力而为（与台账整体降级纪律一致）。
    }
  }

  List<TodoNotifyChildEntry> _decode(String? raw) {
    if (raw == null || raw.isEmpty) return const <TodoNotifyChildEntry>[];
    try {
      final decoded = jsonDecodeList(raw);
      return decoded
          .map(TodoNotifyChildEntry.tryDecode)
          .whereType<TodoNotifyChildEntry>()
          .toList();
    } on Object {
      return const <TodoNotifyChildEntry>[];
    }
  }

  /// 读全部（读不出来 → 空台账，不抛；**读前先刷新跨 isolate 缓存**，见
  ///   [_refreshFromDisk] 的 D-B9-01 设备复验修正说明）。
  Future<List<TodoNotifyChildEntry>> read() async {
    final prefs = _prefs;
    if (prefs == null) return const <TodoNotifyChildEntry>[];
    await _refreshFromDisk(prefs);
    try {
      return _decode(prefs.getString(SettingsPrefKeys.todoNotifyChildren));
    } on Object {
      return const <TodoNotifyChildEntry>[];
    }
  }

  /// 写回（**先读后写**的公共尾；失败如实返回 false）。
  Future<bool> _write(List<TodoNotifyChildEntry> entries) async {
    final prefs = _prefs;
    if (prefs == null) return false;
    try {
      final current = _decode(
        prefs.getString(SettingsPrefKeys.todoNotifyChildren),
      );
      if (_sameEntries(current, entries)) return true;
      await prefs.setString(
        SettingsPrefKeys.todoNotifyChildren,
        jsonEncodeList(
          entries.map((TodoNotifyChildEntry e) => e.encode()).toList(),
        ),
      );
      return true;
    } on Object {
      return false;
    }
  }

  bool _sameEntries(
    List<TodoNotifyChildEntry> a,
    List<TodoNotifyChildEntry> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!a[i].samePublication(b[i]) || a[i].title != b[i].title) {
        return false;
      }
    }
    return true;
  }

  /// 登记一条子通知（同 todoId 覆盖并刷新登记时刻；返回最新台账）。
  Future<List<TodoNotifyChildEntry>> upsert(TodoNotifyChildEntry entry) async {
    final current = await read();
    final stamped = entry.atMs <= 0
        ? TodoNotifyChildEntry(
            todoId: entry.todoId,
            notificationId: entry.notificationId,
            title: entry.title,
            deadlineRevision: entry.deadlineRevision,
            atMs: coreNow().millisecondsSinceEpoch,
          )
        : entry;
    final next = <TodoNotifyChildEntry>[
      for (final e in current)
        if (e.todoId != stamped.todoId) e,
      stamped,
    ];
    await _write(next);
    return next;
  }

  /// 按 todoId 移除（返回移除后的台账）。
  Future<List<TodoNotifyChildEntry>> removeByTodoId(String todoId) async {
    final current = await read();
    final next = <TodoNotifyChildEntry>[
      for (final e in current)
        if (e.todoId != todoId) e,
    ];
    await _write(next);
    return next;
  }

  /// 按系统通知 id 移除（划掉路径；返回移除后的台账）。
  Future<List<TodoNotifyChildEntry>> removeByNotificationId(
    int notificationId,
  ) async {
    final current = await read();
    final next = <TodoNotifyChildEntry>[
      for (final e in current)
        if (e.notificationId != notificationId) e,
    ];
    await _write(next);
    return next;
  }

  /// 只移除本轮核对过的通知，保留期间新发布的条目。
  Future<List<TodoNotifyChildEntry>> removePublications(
    List<TodoNotifyChildEntry> retired,
  ) async {
    final current = await read();
    final next = <TodoNotifyChildEntry>[
      for (final e in current)
        if (!retired.any(e.samePublication)) e,
    ];
    await _write(next);
    return next;
  }
}

/// 台账 JSON 的**列表解码**（顶层不是数组 → 空表，不抛）。
List<Object?> jsonDecodeList(String raw) {
  final decoded = const JsonDecoder().convert(raw);
  return decoded is List ? decoded : const <Object?>[];
}

/// 台账 JSON 的**列表编码**。
String jsonEncodeList(List<Object?> entries) =>
    const JsonEncoder().convert(entries);

// ---------------------------------------------------------------------------
// 生产实现（三渠道 + 分组 + 摘要维护）
// ---------------------------------------------------------------------------

/// 分组三渠道生产实现（S5 替换 S4 最小实现；端口不变）。
class GroupedTodoReminderPublisher implements TodoReminderPublishPort {
  /// 构造（plugin / prefs 可注入供单测；globalDefault 读设置页 todo 行）。
  GroupedTodoReminderPublisher({
    FlutterLocalNotificationsPlugin? plugin,
    SettingsPrefs? prefs,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
       _registry = TodoNotifyChildRegistry(prefs);

  final FlutterLocalNotificationsPlugin _plugin;

  /// 可见子项台账（摘要计数来源）。
  final TodoNotifyChildRegistry _registry;

  bool _ready = false;

  /// 静默渠道名（系统设置里可见；创建后不可改名）。
  static const String silentChannelName = '待办提醒（静默）';

  /// 有声渠道名。
  static const String soundChannelName = '待办提醒（有声）';

  /// 摘要渠道名。
  static const String summaryChannelName = '待办提醒（组摘要）';

  @override
  Future<bool> ensureReady() async {
    if (_ready) return true;
    try {
      // ⚠️ **回调与 expiry 链共享同一组函数**（notification_service.dart 的
      //   共享注册口）——两个初始化点谁后到都注册同一组回调 → 行为一致，
      //   不互相吞掉对方的动作（PRO-AC-40：expiry 链不被 todo 代码改写）。
      final ok = await initializeNotificationPlugin(_plugin);
      if (ok != true) return false;
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          kTodoSilentChannelId,
          silentChannelName,
          description: '默认静默的待办到期提醒；状态栏可见，不出声。',
          importance: Importance.low,
          playSound: false,
          enableVibration: false,
        ),
      );
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          kTodoSoundChannelId,
          soundChannelName,
          description: '单条选了「有声」的待办到期提醒。',
          importance: Importance.defaultImportance,
        ),
      );
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          kTodoSummaryChannelId,
          summaryChannelName,
          description: '待办提醒分组的组摘要；本身永远静默。',
          importance: Importance.low,
          playSound: false,
          enableVibration: false,
        ),
      );
      _ready = true;
      return true;
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> canNotify() async {
    if (!await ensureReady()) return false;
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final enabled = await android?.areNotificationsEnabled();
      return enabled == true;
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> publish(TodoReminderPublishRequest request) async {
    if (!await ensureReady()) return false;
    try {
      if (request.ringing) {
        return await kTodoAlarmChannel.invokeMethod<bool>('ring', {
              'id': todoAlarmRequestCode(request.todoId),
              'title': request.title,
              'body': request.body,
              'revision': request.deadlineRevision,
              'schedule': isScheduleAlarmId(request.todoId),
            }) ??
            false;
      }
      final channelId = todoChannelIdFor(sound: request.sound);
      // ⚠️ **先登记台账再发**：发不出去会回滚（下同），反过来「先发后登记」
      //   中间崩溃会留下摘要计数与可见条目不一致的窗口。
      final entries = await _registry.upsert(
        TodoNotifyChildEntry(
          todoId: request.todoId,
          notificationId: todoNotificationIdFor(request.todoId),
          title: request.title,
          deadlineRevision: request.deadlineRevision,
        ),
      );
      await _plugin.show(
        id: todoNotificationIdFor(request.todoId),
        title: request.title.isEmpty
            ? NotifyCopy.todoReminderTitle
            : request.title,
        body: request.body,
        notificationDetails: NotificationDetails(
          android: _childDetails(channelId),
        ),
        payload:
            'todo-reminder|${request.todoId}|${request.deadlineRevision}|${request.generation}',
      );
      // 摘要尽力而为（失败不影响子通知已送达的事实，不假报计数准确）。
      await _refreshSummary(entries);
      return true;
    } on Object {
      // 发布失败 → 回滚台账（摘要不计未发出的子项）。
      await _registry.removeByTodoId(request.todoId);
      return false;
    }
  }

  /// 子通知详情（渠道按路由结果；**分条入组** + 「完成」动作）。
  AndroidNotificationDetails _childDetails(String channelId) {
    final silent = channelId == kTodoSilentChannelId;
    return AndroidNotificationDetails(
      channelId,
      silent ? silentChannelName : soundChannelName,
      channelDescription: silent
          ? '默认静默的待办到期提醒；状态栏可见，不出声。'
          : '单条选了「有声」的待办到期提醒。',
      importance: silent ? Importance.low : Importance.defaultImportance,
      priority: Priority.defaultPriority,
      icon: 'ic_notification',
      category: AndroidNotificationCategory.reminder,
      playSound: !silent,
      enableVibration: !silent,
      groupKey: kTodoNotifyGroupKey,
      // 发声资格全部来自子通知自身渠道（PRO-AC-61：同组不因摘要或他条改声）。
      // ⚠️ 插件语义：`children` = 摘要静默、子通知按自身渠道响——组内**统一**
      //   用这一档（Android 要求组内行为一致，混用未定义）。
      groupAlertBehavior: GroupAlertBehavior.children,
      // ⚠️ **批 9 S5b（D-B9-01 根因处置）：不挂 deleteIntent（dismissIsolate
      //   保持 null）**。插件 23.0.3 的划掉回调链在设备上**不可靠**：
      //   · `background` 模式：deleteIntent → 插件 ActionBroadcastReceiver，
      //     其**静态 FlutterEngine 守卫**（`Engine is already initialised`）
      //     会在「引擎已建但 Dart 监听未挂」时把事件永久滞留在静态 sink 里
      //     ——S5 走查实证首划未落台账、后续被拦；时序依赖不可在应用侧修复
      //     （pub cache 只读）。
      //   · `main` 模式也不取：插件静态 `liveChannel` 会被任何后台引擎
      //     （完成动作必然启动一个）覆盖，之后主划掉全部落空。
      //   → 划掉摘账改走**自有对账收敛**：`reconcileVisible` 对系统活跃通知
      //     核账（前台生命周期内收敛轮询 + resume/变更信号触发；本文件）。
      //     摘要子项计数以对账为准，仍然尽力而为（不承载业务事实）。
      //   残余（如实登记）：旧版本应用发布的在栏子通知（≤72h 超时）仍带旧
      //     deleteIntent → 走插件链，事件仍可能滞留；对账链兜底。
      actions: const <AndroidNotificationAction>[
        AndroidNotificationAction(
          NotifyCopy.todoCompleteActionId,
          NotifyCopy.todoCompleteActionLabel,
          // ⚠️ **不打开应用**（后台完成事务 §3.6）；**不随动作即撤**——
          //   提交成功才撤通知（PRO-AC-51/52：通知消失不等于成功）。
          showsUserInterface: false,
          cancelNotification: false,
        ),
      ],
    );
  }

  /// 按台账重建组摘要（**空台账 → 撤摘要**；§4.1 末条移除后撤销空摘要）。
  Future<void> _refreshSummary(List<TodoNotifyChildEntry> entries) async {
    try {
      if (entries.isEmpty) {
        await _plugin.cancel(id: todoGroupSummaryNotificationId());
        return;
      }
      await _plugin.show(
        id: todoGroupSummaryNotificationId(),
        title: NotifyCopy.todoGroupSummaryTitle,
        body: NotifyCopy.todoGroupSummaryBody(entries.length),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            kTodoSummaryChannelId,
            summaryChannelName,
            channelDescription: '待办提醒分组的组摘要；本身永远静默。',
            importance: Importance.low,
            priority: Priority.low,
            icon: 'ic_notification',
            category: AndroidNotificationCategory.reminder,
            playSound: false,
            enableVibration: false,
            groupKey: kTodoNotifyGroupKey,
            setAsGroupSummary: true,
            groupAlertBehavior: GroupAlertBehavior.children,
          ),
        ),
      );
    } on Object {
      // 摘要失败 → 尽力而为（子通知已发出；下次发布/对账会再重建）。
    }
  }

  // ── 完成事务 / 划掉 / 对账共用的**可见面维护** ──────────────────────────

  /// 完成成功后的可见面收尾（撤销子通知 + 台账移除 + 摘要重绘；§3.6）。
  Future<void> retireChild(String todoId) async {
    try {
      await _plugin.cancel(id: todoNotificationIdFor(todoId));
    } on Object {
      // 撤不掉 → 台账仍移除（对账会再清理；不假报已撤）。
    }
    final entries = await _registry.removeByTodoId(todoId);
    await _refreshSummary(entries);
  }

  /// 子通知被划掉（仅移除显示；PRO-AC-60：不完成、不重排、不动其它条）。
  Future<void> handleDismissed(int notificationId) async {
    if (notificationId == todoGroupSummaryNotificationId()) {
      return; // 摘要自身被划 → 子通知不动（各条仍可见）。
    }
    final entries = await _registry.removeByNotificationId(notificationId);
    await _refreshSummary(entries);
  }

  /// **可见通知对账**（todo 变更信号 / resume / 前台收敛轮询后跑）：
  ///   · 待办已删除、已完成或已改期 → 撤通知 + 移除台账；
  ///   · 台账里的子项若**已不在系统栏**（用户划掉 / 系统清除；D-B9-01 的
  ///     收敛通道）→ 移除台账（通知本就不在，无需再撤）；
  ///   · 其余不动；末条移除后撤销空摘要（§4.1）。
  ///
  /// ⚠️ 与 [ReminderEngineHandle] 的变更消费口衔接（应用内完成 / 删除 /
  ///   清空的可见面收尾都走这里，覆盖非通知动作路径的完成）。
  /// ⚠️ 活跃通知读不出来（平台异常）→ 跳过 shade 核账、只做库态核账
  ///   （尽力而为面；不因读不到就误撤——与 scheduled snapshot 同款纪律）。
  Future<void> reconcileVisible(TodoStore store) async {
    if (!await ensureReady()) return;
    final entries = await _registry.read();
    if (entries.isEmpty) return;
    final read = await store.loadState();
    if (TodoStore.isReadError(read.state)) return;
    final tasks = {for (final task in read.tasks) task['id']: task};
    final activeIds = await _activeNotificationIds();
    final nowMs = coreNow().millisecondsSinceEpoch;
    final retired = <TodoNotifyChildEntry>[];
    for (final entry in entries) {
      final task = tasks[entry.todoId];
      // 日程也使用本发布器，不能用待办库判定日程已删除。
      final obsoleteTodo =
          !isScheduleAlarmId(entry.todoId) &&
          (task == null ||
              task['done'] == true ||
              (entry.deadlineRevision != null &&
                  entry.deadlineRevision !=
                      todoNormalizeDeadlineRevision(task['deadlineRevision'])));
      // ⚠️ 宽限期内的子通知不判「不在栏」（publish→系统栏可见存在并发交叠
      //   窗口，避免把刚登记的子项误摘——摘要会持续少计）。
      final withinGrace =
          entry.atMs > 0 && nowMs - entry.atMs < kShadeReconcileGraceMs;
      final goneFromShade =
          activeIds != null &&
          !withinGrace &&
          !activeIds.contains(entry.notificationId);
      if (obsoleteTodo || goneFromShade) {
        if (!goneFromShade) {
          // 改期前后的通知共用系统 ID，核对期间可能已发布了新版。
          if (!(await _registry.read()).any(entry.samePublication)) continue;
          await _plugin.cancel(id: entry.notificationId);
        }
        retired.add(entry);
      }
    }
    if (retired.isNotEmpty) {
      final next = await _registry.removePublications(retired);
      await _refreshSummary(next);
    }
    // ⚠️ 无变化时**不重发**摘要（S5b：前台收敛轮询每 15s 跑一次本方法，
    //   无谓重发会让系统栏摘要反复置顶刷新；摘要数错时由下次真实变更修复）。
  }

  /// 当前**系统栏活跃**的本应用通知 id 集合（D-B9-01 划掉核账依据）。
  ///
  /// 返回 null = 读不出来（平台异常 / 未初始化）→ 调用方跳过 shade 核账。
  Future<Set<int>?> _activeNotificationIds() async {
    try {
      final active = await _plugin.getActiveNotifications();
      return <int>{
        for (final ActiveNotification n in active)
          if (n.id != null) n.id!,
      };
    } on Object {
      return null;
    }
  }
}

// ---------------------------------------------------------------------------
// 共享可见面维护实例（进程级单例；完成事务 / 划掉 / 变更对账共用）
// ---------------------------------------------------------------------------

GroupedTodoReminderPublisher? _sharedMaintenance;

/// 共享可见面维护实例（**懒建**：通知与台账都是进程/OS 全局面，统一用同一
///   份插件实例与台账，避免多处各建各的计数漂移）。
Future<GroupedTodoReminderPublisher> sharedTodoNotifyMaintenance() async {
  return _sharedMaintenance ??= GroupedTodoReminderPublisher(
    prefs: await loadTodoSettingsPrefs(),
  );
}

/// 重置共享维护实例（**仅测试用**：轻偏好 mock 逐用例重建，单例必须随之
///   丢弃，否则上个用例的空台账会粘到下个用例；生产永不调用）。
void resetSharedTodoNotifyMaintenanceForTest() {
  _sharedMaintenance = null;
}
