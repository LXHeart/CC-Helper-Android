// ============================================================================
// widgets/widget_projection_engine.dart —— 投影**引擎接线**（批 9 S6 · §5.3）
// ----------------------------------------------------------------------------
// 依据：工程设计 §5.3（写序：业务提交成功 → 计算投影 → 原子持久化 →
//       通知原生 updateAppWidget；失效事件清单；刷新预算）
//       + 需求稿 §10.3（数据同源）+ WDG-AC-10（写后尽力提交同源新快照）。
//
// 【接线面】（照 `lib/notify/reminder_engine.dart` 的既有模式：一个入口装完）
//   · `changeSignal`（**全部域**）→ 重算六域投影 → 经 gateway 提交
//     —— **消费既有变更信号，不改 lib/storage 任何实现语义**（零侵入钩子：
//     D-B7-02 的信号在写成功后同步发；投影刷新失败不反推业务失败 §2.4）；
//   · 应用启动（install 即算一次）/ 回前台（resumed）→ 重算（§5.3 额外刷新点）；
//   · 深链：native 侧 `openModule` / 冷启动 `consumeLaunchTarget` →
//     推数据中心对应列表 / 详情（复用 S5 的 `todoDeepLinkNavigatorKey`，
//     不新建导航栈；WDG-AC-08「点击进入应用对应页面」）。
//
// 【纪律】
//   · **只请求刷新，不阻塞写路径**：监听回调里 fire-and-forget + 吞错；
//   · **刷新失败不提交** → 原生侧保留上次文件，computedAt 不变（§5.3
//     「刷新失败保留上次内容且 computedAt 不变」天然成立，不伪造新鲜度）；
//   · **读侧**收敛在 `widget_projection_reader.dart`（前台 / headless 共用）；
//   · headless（DATE_CHANGED / TIMEZONE_CHANGED / BOOT receiver）入口在
//     `widget_projection_headless.dart`；30 分钟周期 = 系统周期
//     `updatePeriodMillis`（原生 appwidget-provider 配置；本文件不建
//     第二个后台任务框架，§5.1 纪律）。
// ============================================================================

import 'dart:async';
import 'dart:ui' show PluginUtilities;

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show MaterialPageRoute;

import '../agent/persisted_data.dart' show StorageSession;
import '../data_center/data_center_models.dart' show DataCenterModule;
import '../data_center/module_detail_page.dart' show ModuleDetailPage;
import '../data_center/module_list_page.dart' show ModuleListPage;
import '../notify/todo_deep_link.dart' show todoDeepLinkNavigatorKey;
import '../storage/change_signal.dart' show StorageChangeScope;
import '../theme/app_theme.dart' show AppThemeMode;
import 'widget_projection_channel.dart' show MethodChannelProjectionGateway;
import 'widget_projection_headless.dart' show widgetProjectionHeadlessEntry;
import 'widget_projection_reader.dart' show WidgetProjectionReader;

/// 投影提交网关（**抽象口**：前台走 MethodChannel；单测注入 fake）。
abstract class WidgetProjectionGateway {
  /// 提交投影（原生原子写文件 + `updateAppWidget(所有已添加 id)`）。
  ///
  /// 返回 true = 原生已受理（**≠ launcher 已显示**——请求成功与可见分记，
  /// WDG-AC-10）。
  Future<bool> commit(String projectionJson);

  /// 登记 headless 重算回调句柄（原生 receiver 启动 isolate 用）。
  Future<void> configureHeadlessHandle(int rawHandle);

  /// 取走冷启动的 widget 深链目标（原生暂存；无 → null；取后即清）。
  Future<String?> consumeLaunchTarget();

  /// 注册「运行中收到 widget 点击」的处理器（原生 `openModule` 推过来）。
  void setLaunchHandler(void Function(WidgetLaunchTarget target)? handler);
}

/// widget 深链目标（模块键；行 id 可空 = 列表页）。
class WidgetLaunchTarget {
  /// 构造深链目标。
  const WidgetLaunchTarget(this.moduleKey, {this.rowId});

  /// 模块键（`todo` / `items` / `notes` / `habits` / `ledger` / `weight`）。
  final String moduleKey;

  /// 行对象 id（可空 = 只进列表）。
  final String? rowId;

  /// 从原生串解析（`"todo"` / `"todo:t1"`）。
  static WidgetLaunchTarget? tryParse(String raw) {
    if (raw.isEmpty) return null;
    final idx = raw.indexOf(':');
    if (idx < 0) return WidgetLaunchTarget(raw);
    if (idx == 0) return null;
    return WidgetLaunchTarget(
      raw.substring(0, idx),
      rowId: raw.substring(idx + 1),
    );
  }

  /// 对应数据中心模块（未知键 → null）。
  DataCenterModule? get module => switch (moduleKey) {
    'todo' => DataCenterModule.todo,
    'items' => DataCenterModule.expiry,
    'notes' => DataCenterModule.notes,
    'habits' => DataCenterModule.habits,
    'ledger' => DataCenterModule.ledger,
    'weight' => DataCenterModule.weight,
    _ => null,
  };
}

/// 投影引擎句柄（测试可观测；生产 main 不需要读它）。
///
/// 构造是库私有的（只能由 [installWidgetProjectionEngine] 产出）。
class WidgetProjectionEngineHandle {
  const WidgetProjectionEngineHandle._(this._engine);

  final _Engine _engine;

  /// 解除接线（测试收尾用；生产生命周期 = 应用进程）。
  void dispose() => _engine.dispose();

  /// 最近一次成功提交的投影 JSON（**测试可观测**；null = 尚未成功提交）。
  String? get lastCommittedJson => _engine.lastCommittedJson;

  /// 最近一次提交是否被原生受理（**测试可观测**）。
  bool get lastCommitAccepted => _engine.lastCommitAccepted;

  /// 主动触发一次重算（**清空/恢复联动**的显式入口：`reloadFromDisk` 型的
  ///   盘上替换不发 changeSignal，恢复流程可调它补一次投影重算）。
  Future<void> refreshNow() => _engine.refreshNow(reason: 'manual');
}

/// fire-and-forget 的统一出口（同 reminder_engine 的吞错纪律）。
Future<void> _guard(Future<void> Function() run) async {
  try {
    await run();
  } on Object {
    // 如实吞掉（投影状态以原生侧上次文件为准，可查）。
  }
}

/// **启动投影引擎**（生产入口；main.dart 一行调用，fire-and-forget + 吞错）。
void startWidgetProjectionEngine({
  required StorageSession session,
  AppThemeMode Function()? themeModeOf,
}) {
  unawaited(
    _guard(
      () => installWidgetProjectionEngine(
        session: session,
        // ⚠️ 生产网关 = MethodChannel（原生原子写 + updateAppWidget + 深链）；
        //   单测直接调 installWidgetProjectionEngine 注入 fake。
        gateway: MethodChannelProjectionGateway(),
        themeModeOf: themeModeOf,
      ),
    ),
  );
}

/// **安装投影引擎**（接线 + 启动首次计算；返回句柄供测试 / 后续切片观测）。
Future<WidgetProjectionEngineHandle> installWidgetProjectionEngine({
  required StorageSession session,
  WidgetProjectionGateway? gateway,
  DateTime Function()? clock,
  AppThemeMode Function()? themeModeOf,
  bool installLifecycleObserver = true,
  bool configureHeadless = true,
}) async {
  final engine = _Engine(
    session: session,
    gateway: gateway ?? const NoopProjectionGateway(),
    clock: clock ?? DateTime.now,
    themeModeOf: themeModeOf,
    installLifecycleObserver: installLifecycleObserver,
    configureHeadless: configureHeadless,
  );
  engine.install();
  await engine.refreshNow(reason: 'appStart');
  return WidgetProjectionEngineHandle._(engine);
}

/// 无原生面时的兜底网关（纯 Dart 单测 / 平台通道不可用）。
///
/// ⚠️ 提交按「已受理」记：投影 JSON 在 `handle.lastCommittedJson` 观测
///   （单测面）；生产绑定 [MethodChannelProjectionGateway]。
class NoopProjectionGateway implements WidgetProjectionGateway {
  /// 构造。
  const NoopProjectionGateway();

  @override
  Future<bool> commit(String projectionJson) async => true;

  @override
  Future<void> configureHeadlessHandle(int rawHandle) async {}

  @override
  Future<String?> consumeLaunchTarget() async => null;

  @override
  void setLaunchHandler(void Function(WidgetLaunchTarget target)? handler) {}
}

class _Engine {
  _Engine({
    required this.session,
    required this.gateway,
    required this.clock,
    required this.installLifecycleObserver,
    required this.configureHeadless,
    AppThemeMode Function()? themeModeOf,
  }) {
    _reader = WidgetProjectionReader(
      session: session,
      themeModeOf: themeModeOf ?? () => AppThemeMode.system,
    );
  }

  final StorageSession session;

  /// 提交网关（生产 = MethodChannel；单测 = fake）。
  final WidgetProjectionGateway gateway;

  /// 计算时刻源（生产 = DateTime.now；单测注入固定值断言 computedAt）。
  final DateTime Function() clock;

  /// 是否挂生命周期观察（单测可关）。
  final bool installLifecycleObserver;

  /// 是否登记 headless 句柄（单测可关）。
  final bool configureHeadless;

  late final WidgetProjectionReader _reader;

  bool _disposed = false;
  bool _refreshing = false;
  bool _rerunAfterCurrent = false;
  int _revision = 0;
  WidgetLaunchTarget? _pendingLaunch;
  _LifecycleObserver? _observer;

  /// 最近一次成功提交的投影（测试观测面）。
  String? get lastCommittedJson => _lastCommittedJson;

  /// 最近一次提交是否被原生受理（测试观测面）。
  bool get lastCommitAccepted => _lastCommitAccepted;

  String? _lastCommittedJson;
  bool _lastCommitAccepted = false;

  void install() {
    // ⚠️ **钩子挂点（零侵入登记）**：storage 层的既有 `changeSignal`
    //   （D-B7-02）在**写成功后**发 → 这里订阅 = 写后钩子；投影刷新
    //   失败不反推业务失败（§2.4 语义），不改 storage 任何实现。
    session.service.changeSignal.addListener(_onStorageChanged);
    gateway.setLaunchHandler(_onNativeLaunch);
    if (installLifecycleObserver) {
      _observer = _LifecycleObserver(onResumed: _onResumed);
      WidgetsBinding.instance.addObserver(_observer!);
    }
    if (configureHeadless) {
      // headless 回调句柄登记（receiver 侧启动 isolate 的入口指针；
      // 同 reminder_engine 的 configure 先例）。
      final handle = PluginUtilities.getCallbackHandle(
        widgetProjectionHeadlessEntry,
      );
      if (handle != null) {
        unawaited(
          _guard(() => gateway.configureHeadlessHandle(handle.toRawHandle())),
        );
      }
    }
    // 冷启动深链：原生在 configureFlutterEngine 时暂存的目标 → 异步取走
    // 并暂存到 _pendingLaunch，等首个 resumed（导航栈就绪后）落地。
    unawaited(
      _guard(() async {
        final rawTarget = await gateway.consumeLaunchTarget();
        if (rawTarget == null || _disposed) return;
        final target = WidgetLaunchTarget.tryParse(rawTarget);
        if (target != null) {
          _pendingLaunch = target;
          _flushPendingLaunch();
        }
      }),
    );
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    session.service.changeSignal.removeListener(_onStorageChanged);
    gateway.setLaunchHandler(null);
    if (_observer != null) {
      WidgetsBinding.instance.removeObserver(_observer!);
      _observer = null;
    }
  }

  /// 变更信号消费口（**全部域**都触发整份投影重算——投影是单文件整体提交，
  ///   分域重算无意义；§5.3「单文件单次提交」）。
  void _onStorageChanged(StorageChangeScope scope) {
    if (_disposed) return;
    unawaited(_guard(() => refreshNow(reason: 'change:${scope.name}')));
  }

  void _onResumed() {
    if (_disposed) return;
    unawaited(_guard(() => refreshNow(reason: 'resumed')));
    _flushPendingLaunch();
  }

  void _onNativeLaunch(WidgetLaunchTarget target) {
    if (_disposed) return;
    _pendingLaunch = target;
    _flushPendingLaunch();
  }

  /// 深链落地（导航栈未就绪 → 暂存，首个 resumed 落地；不丢不炸）。
  void _flushPendingLaunch() {
    final target = _pendingLaunch;
    if (target == null) return;
    final module = target.module;
    if (module == null) {
      _pendingLaunch = null;
      return;
    }
    final navigator = todoDeepLinkNavigatorKey.currentState;
    if (navigator == null) return; // 冷启动早于 runApp → 等 resumed。
    _pendingLaunch = null;
    final rowId = target.rowId;
    if (rowId != null && rowId.isNotEmpty) {
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => ModuleDetailPage(module: module, id: rowId),
        ),
      );
    } else {
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => ModuleListPage(module: module)),
      );
    }
  }

  /// **重算并提交**（六域同源读取 → 纯函数计算 → gateway 提交）。
  ///
  /// ⚠️ 单飞 + 合并：刷新在途时再来的触发只置「跑完再跑一次」标志
  ///   （不丢最新触发，也不并发重算）。
  Future<void> refreshNow({String reason = 'manual'}) async {
    if (_disposed) return;
    if (_refreshing) {
      _rerunAfterCurrent = true;
      return;
    }
    _refreshing = true;
    try {
      final json = await _reader.readJson(now: clock(), revision: ++_revision);
      final accepted = await gateway.commit(json);
      _lastCommitAccepted = accepted;
      if (accepted) _lastCommittedJson = json;
      debugPrint(
        '[widget-projection] commit reason=$reason accepted=$accepted',
      );
    } on Object {
      // 重算 / 提交失败 → **不发提交**（原生保留上次文件，computedAt 不变；
      //   §5.3「刷新失败保留上次内容」——不伪造新鲜度）。
    } finally {
      _refreshing = false;
      if (_rerunAfterCurrent && !_disposed) {
        _rerunAfterCurrent = false;
        unawaited(_guard(() => refreshNow(reason: 'rerun')));
      }
    }
  }
}

class _LifecycleObserver extends WidgetsBindingObserver {
  _LifecycleObserver({required this.onResumed});

  final void Function() onResumed;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) onResumed();
  }
}
