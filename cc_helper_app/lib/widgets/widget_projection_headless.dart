// ============================================================================
// widgets/widget_projection_headless.dart —— 投影**headless 重算入口**
// （批 9 S6 · §5.3 日期/时区/开机事件 → 真重算）
// ----------------------------------------------------------------------------
// 依据：工程设计 §5.3（失效事件：DATE_CHANGED / TIMEZONE_CHANGED 等 →
//       重算投影；跨月/跨日的「本月支出」「今日状态」由日期事件与周期覆盖）
//       + §5.1（不为 widget 引入第二个后台任务框架——headless 只在
//       系统日期/时区/开机事件时短暂起来，非常驻框架）。
//
// 【触发面】android/.../widget/WidgetProjectionReceiver.kt 监听
//   DATE_CHANGED / TIMEZONE_CHANGED / BOOT_COMPLETED → 按 callback handle
//   启动 headless isolate 跑本入口（复用 S4 TodoAlarmNative 的 headless
//   模式：先登记 `run` 处理器再回 ready，载荷后送——不丢消息）。
//
// 【纪律】
//   · **自举存储**（bootstrapStorage，同 background_scan 的后台 isolate
//     纪律：不引用主 isolate 单例，算完即弃）；
//   · 重算体 = `WidgetProjectionReader`（前台引擎同一读取器）→ 前台 /
//     headless 算出的投影**同一口径**；
//   · 投影文件由**原生侧**统一原子写（JSON 经 bg 通道送回原生）→ 全 app
//     只有一个投影文件写入者（§5.3 单文件原子提交）；
//   · headless ~10 秒边界（Q4 同款）：超时由原生侧收尾，本轮放弃——
//     周期重画按陈旧标注如实显示，下次任意前台触发再补真算。
//
// 【方向 C 可操作版（2026-12-06 §5.2）】`run` 载荷扩展为
//   `{action: String?, id: String?}`（逐字契约见
//   widget_projection_actions.dart）：action 缺省 = 纯重算（日期 / 时区 /
//   开机事件）；带 action = 小组件写动作（命令层执行后重算 + 失败行
//   writeError 置写）。
// ============================================================================

import 'dart:async';

import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException;
import 'package:flutter/widgets.dart';

import '../bootstrap.dart';
import 'widget_projection_actions.dart'
    show runWidgetActionAndRecompute, kWidgetActions;
import 'widget_projection_reader.dart';

/// 后台投影通道（与原生 `WidgetProjectionNative.CHANNEL_BG` 一致）。
const MethodChannel kWidgetProjectionBackgroundChannel = MethodChannel(
  'cc_helper/widget_bg',
);

/// headless 回调入口（原生 receiver 按 callback handle 启动的 isolate）。
///
/// ⚠️ headless isolate **没有引擎默认绑定** → 必须先 `ensureInitialized`
///   （否则 setMethodCallHandler 断言炸掉，载荷永远收不到）。
/// ⚠️ 只登记 `run` 处理器并回一声 ready；重活等原生把载荷送进来再跑
///   （先送后登记的消息会静默丢——与 todo_alarm_bridge 同款纪律）。
@pragma('vm:entry-point')
Future<void> widgetProjectionHeadlessEntry() async {
  WidgetsFlutterBinding.ensureInitialized();
  kWidgetProjectionBackgroundChannel.setMethodCallHandler((call) async {
    if (call.method != 'run') {
      throw MissingPluginException(
        'widget-projection bg: unknown method ${call.method}',
      );
    }
    // 载荷 {action: String?, id: String?}（缺 / 形状不符 → 纯重算，不炸）。
    final args = call.arguments;
    final map = args is Map ? args : null;
    final action = map?['action'];
    final id = map?['id'];
    return runWidgetProjectionHeadless(
      action: action is String && kWidgetActions.contains(action)
          ? action
          : null,
      id: id is String ? id : null,
    );
  });
  // 告知原生：处理器已就位，可以送载荷了（不 await——native 侧等这条调用回）。
  unawaited(
    kWidgetProjectionBackgroundChannel
        .invokeMethod('ready')
        .catchError((Object _) {}),
  );
}

/// headless 重算 / 写动作体（自举存储 → 命令层 + 同源读取 → 经 bg 通道
///   交原生原子写）。
///
/// 返回报告 Map（`ok` / `reason` / `action` / `id`）——原生侧只用于日志；
/// 投影以原生文件为准。
Future<Map<String, Object?>> runWidgetProjectionHeadless({
  String? action,
  String? id,
  WidgetProjectionReader? projectionReader,
}) async {
  try {
    // The optional reader exercises this commit path against isolated storage;
    // production always bootstraps the real store and reloads saved preferences.
    var reader = projectionReader;
    if (reader == null) {
      final session = (await bootstrapStorage()).backgroundSession;
      if (session == null) {
        return {
          'ok': false,
          'reason': 'storageUnavailable',
          'action': action,
          'id': id,
        };
      }
      reader = WidgetProjectionReader(session: session);
    }
    final report = await runWidgetActionAndRecompute(
      reader: reader,
      services: reader.services,
      action: action,
      id: id,
      now: DateTime.now(),
    );
    final accepted = await kWidgetProjectionBackgroundChannel
        .invokeMethod<bool>('commit', <String, Object?>{
          'json': report.projectionJson,
        });
    return <String, Object?>{
      'ok': accepted == true && report.ok,
      'reason': accepted == true
          ? report.reason
          : (report.ok ? 'nativeRejected' : report.reason),
      'action': action,
      'id': id,
    };
  } on Object catch (error) {
    // 后台任何异常 → 如实回 false（不假报已刷新；原生保留上次投影文件）。
    return <String, Object?>{
      'ok': false,
      'reason': 'headless_failed: $error',
      'action': action,
      'id': id,
    };
  }
}
