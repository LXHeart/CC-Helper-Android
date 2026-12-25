// ============================================================================
// settings/widget_gallery_channel.dart —— **桌面小组件画廊的原生通道封装**
// ----------------------------------------------------------------------------
// 依据：docs/design/redesign-2026-12-06/proposal-c.md §5.3（设置入口、画廊页
//       与一键添加）+ 方向 C 波次实施要点（通道四）。
//
// 【通道纪律】（沿本仓既有命名：`cc_helper/app_settings` / `cc_helper/saf_document`
//   / `cc_helper/alarm_clock` / `cc_helper/attachment` 先例）
//   · 通道名：`cc_helper/widget_gallery`（处理器内联在 `MainActivity.kt`，
//     头注「通道四」；不在 `widget/` 下另起文件）；
//   · Dart → 原生方法：
//       `isPinSupported`    （无参）→ bool（启动器支持一键钉选）
//       `pinWidget`         {providerClass, style} → bool（true = **已发起**系统钉选
//                             请求；用户必须在启动器确认，**不能静默添加**）
//       `addedWidgetCount`  {providerClass} → int（已添加到桌面的个数，0 = 未添加）
//   · providerClass 白名单严格 = AndroidManifest 注册的11 个 provider
//     （[kWidgetProviderClasses]）；未知类名原生侧一律如实回 `false` / `0`。
//   · 失败如实回 false / 0（不谎报已发起 / 已添加；OV-2/OV-3 同口径）。
// ============================================================================

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 通道名（与 Kotlin 侧 `MainActivity.CHANNEL_WIDGET_GALLERY` 同名）。
const String kWidgetGalleryChannel = 'cc_helper/widget_gallery';

/// 方法名：启动器是否支持一键钉选（无参）。
const String kWidgetGalleryIsPinSupportedMethod = 'isPinSupported';

/// 方法名：发起系统钉选请求（参数 `providerClass`）。
const String kWidgetGalleryPinWidgetMethod = 'pinWidget';

/// 方法名：已添加到桌面的小组件个数（参数 `providerClass`）。
const String kWidgetGalleryAddedCountMethod = 'addedWidgetCount';

/// 通道参数名（与 Kotlin 侧 `call.argument("providerClass")` 同名）。
const String kWidgetGalleryProviderClassArg = 'providerClass';

/// 已注册小组件的 provider 全限定名（**白名单**；与 AndroidManifest 注册顺序
/// 一致，与 Kotlin 侧白名单逐字一致；列表包含独立卡片和综合概览）。
const List<String> kWidgetProviderClasses = <String>[
  'com.cchelper.app.widget.TodoWidgetProvider',
  'com.cchelper.app.widget.ItemsWidgetProvider',
  'com.cchelper.app.widget.NotesWidgetProvider',
  'com.cchelper.app.widget.HabitsWidgetProvider',
  'com.cchelper.app.widget.LedgerWidgetProvider',
  'com.cchelper.app.widget.WeightWidgetProvider',
  'com.cchelper.app.widget.ScheduleWidgetProvider',
  'com.cchelper.app.widget.SingleHabitWidgetProvider',
  'com.cchelper.app.widget.SpendWidgetProvider',
  'com.cchelper.app.widget.OverviewWidgetProvider',
  'com.cchelper.app.widget.QuickActionsWidgetProvider',
];

/// 与 Android 每张桌面卡片存储的样式键对应。
enum WidgetStyle {
  /// 纸色背景和松绿操作。
  paper('松绿手帐'),

  /// 分区色块。
  mosaic('彩色拼图'),

  /// 暮色山景和深色底。
  dusk('暮色山湖');

  const WidgetStyle(this.label);

  /// 画廊中的名称。
  final String label;
}

/// 桌面小组件画廊通道（可注入抽象；页面只认这个接口，测试注入假实现）。
abstract class WidgetGalleryChannel {
  /// 启动器是否支持一键钉选；读不到如实回 `false`。
  Future<bool> isPinSupported();

  /// 发起某类小组件的系统钉选请求。
  ///
  /// 返回 `true` 只表示**请求已发起**（启动器随即弹确认框，用户须在桌面
  /// 确认）；`false` = 不支持 / 请求失败（如实，不谎报已发起）。
  Future<bool> pinWidget(
    String providerClass, {
    WidgetStyle style = WidgetStyle.paper,
  });

  /// 某类小组件已添加到桌面的个数（0 = 未添加；读失败如实回 0）。
  Future<int> addedWidgetCount(String providerClass);

  /// 打开当前系统桌面，返回是否成功发起跳转。
  Future<bool> openHome();
}

/// `MethodChannel` 实装（默认；生产用）。
class MethodChannelWidgetGalleryChannel implements WidgetGalleryChannel {
  /// 构造实装；[methodChannel] 缺省为契约通道（测试可注入 mock）。
  const MethodChannelWidgetGalleryChannel({MethodChannel? methodChannel})
    : _methodChannel =
          methodChannel ?? const MethodChannel(kWidgetGalleryChannel);

  final MethodChannel _methodChannel;

  @override
  Future<bool> openHome() async {
    try {
      return await _methodChannel.invokeMethod<bool>('openHome') == true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<bool> isPinSupported() async {
    try {
      return await _methodChannel.invokeMethod<bool>(
            kWidgetGalleryIsPinSupportedMethod,
          ) ==
          true;
    } on Object {
      // 通道不通（引擎未挂处理器 / 引擎故障）→ 如实回 false（走手动引导）。
      return false;
    }
  }

  @override
  Future<bool> pinWidget(
    String providerClass, {
    WidgetStyle style = WidgetStyle.paper,
  }) async {
    try {
      final initiated = await _methodChannel.invokeMethod<bool>(
        kWidgetGalleryPinWidgetMethod,
        <String, Object?>{
          kWidgetGalleryProviderClassArg: providerClass,
          'style': style.name,
        },
      );
      return initiated == true;
    } on Object {
      // 请求没发出去 → 如实回 false（不谎报已发起）。
      return false;
    }
  }

  @override
  Future<int> addedWidgetCount(String providerClass) async {
    try {
      final count = await _methodChannel.invokeMethod<int>(
        kWidgetGalleryAddedCountMethod,
        <String, Object?>{kWidgetGalleryProviderClassArg: providerClass},
      );
      // 异常负值也是「没读到」→ 如实当 0（不编个数）。
      final value = count ?? 0;
      return value > 0 ? value : 0;
    } on Object {
      return 0;
    }
  }
}

/// 画廊通道（默认 = [MethodChannelWidgetGalleryChannel]；测试用 override 注入）。
final widgetGalleryChannelProvider = Provider<WidgetGalleryChannel>((ref) {
  return const MethodChannelWidgetGalleryChannel();
});
