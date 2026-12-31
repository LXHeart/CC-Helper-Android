// ============================================================================
// widgets/widget_projection_channel.dart —— 投影**前台 MethodChannel 网关**
// （批 9 S6 · §5.3）
// ----------------------------------------------------------------------------
// 依据：工程设计 §5.1（Kotlin RemoteViews + 小型 MethodChannel；不引
//       home_widget）+ §5.3（经 MethodChannel 通知原生侧 updateAppWidget）。
//
// 【通道纪律】（沿本仓既有命名：`cc_helper/saf_document` 等先例）
//   · 通道名：`cc_helper/widget`（前台）；后台重算走
//     `cc_helper/widget_bg`（见 widget_projection_headless.dart）；
//   · Dart → 原生方法：
//       `commit`   {json}    → 原子写投影文件 + updateAppWidget(所有 id)
//                              → true = 原生已受理（≠ launcher 已显示）
//       `configureHeadless` {handle} → 登记 headless 回调句柄
//       `consumeLaunchTarget` → 取走冷启动 widget 深链目标（String?）
//   · 原生 → Dart 推送：`openModule` {target}（运行中 widget 点击深链）。
//   · 失败如实回 false / null（不谎报已受理）。
// ============================================================================

import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException;

import 'widget_projection_engine.dart'
    show WidgetInstanceGateway, WidgetLaunchTarget, WidgetProjectionGateway;

/// 前台投影网关（MethodChannel 实现）。
class MethodChannelProjectionGateway
    implements WidgetProjectionGateway, WidgetInstanceGateway {
  /// 构造网关（通道名与原生 `WidgetProjectionNative.CHANNEL_MAIN` 一致）。
  MethodChannelProjectionGateway([this._channel = _defaultChannel]);

  final MethodChannel _channel;

  static const MethodChannel _defaultChannel = MethodChannel(
    'cc_helper/widget',
  );

  Future<void> Function()? _refresh;

  @override
  void setRefreshHandler(Future<void> Function()? handler) =>
      _refresh = handler;

  @override
  Future<bool> hasInstances() async {
    try {
      return await _channel.invokeMethod<bool>('hasInstances') ?? true;
    } on Object {
      return true; // 旧版通道或系统查询失败时保留刷新。
    }
  }

  @override
  Future<bool> commit(String projectionJson) async {
    try {
      final accepted = await _channel.invokeMethod<bool>(
        'commit',
        <String, Object?>{'json': projectionJson},
      );
      return accepted == true;
    } on Object {
      // 通道不通（引擎未挂处理器 / 引擎故障）→ 如实失败（不假报已提交）。
      return false;
    }
  }

  @override
  Future<void> configureHeadlessHandle(int rawHandle) async {
    try {
      await _channel.invokeMethod<void>('configureHeadless', <String, Object?>{
        'handle': rawHandle,
      });
    } on Object {
      // 登记失败 → headless 重算不可用（周期重画与前台触发兜底；不炸）。
    }
  }

  @override
  Future<String?> consumeLaunchTarget() async {
    try {
      final raw = await _channel.invokeMethod<String>('consumeLaunchTarget');
      return raw;
    } on Object {
      return null;
    }
  }

  @override
  void setLaunchHandler(void Function(WidgetLaunchTarget target)? handler) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'widgetAdded') {
        final refresh = _refresh;
        if (refresh == null) return false;
        await refresh();
        return true;
      }
      if (call.method == 'openModule') {
        final args = call.arguments;
        final raw = args is Map ? args['target'] : null;
        final target = WidgetLaunchTarget.tryParse(raw is String ? raw : '');
        if (target != null && handler != null) {
          handler(target);
        }
        return null;
      }
      throw MissingPluginException('cc_helper/widget: unknown ${call.method}');
    });
    if (handler == null) {
      _channel.setMethodCallHandler(null);
    }
  }
}
