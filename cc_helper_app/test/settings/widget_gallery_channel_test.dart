// ============================================================================
// test/settings/widget_gallery_channel_test.dart —— 画廊钉选通道单测
// ----------------------------------------------------------------------------
// 依据：proposal-c.md §5.3（一键添加=发起系统钉选请求，不能静默添加）
//       + MainActivity.kt「通道四」处理器（同名同方法契约）。
//
// 【覆盖】
//   · 通道名 / 方法名 / 参数名与 **Kotlin 侧 handler** 同名（防两侧漂移）；
//   · providerClass 白名单 = 六类注册 provider（与画廊条目一致，不新增第七类）；
//   · 平台 true → 如实上报；false / 抛异常 / 通道未实现 → 如实 false / 0
//     （不谎报已发起、不编个数）。
// ============================================================================

import 'package:cc_helper_app/settings/widget_gallery_channel.dart';
import 'package:cc_helper_app/settings/widget_gallery_page.dart'
    show kWidgetGalleryItems;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(kWidgetGalleryChannel);
  const impl = MethodChannelWidgetGalleryChannel();

  void install(Future<Object?> Function(MethodCall call) mock) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, mock);
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('通道名 / 方法名与 Kotlin 侧一致（cc_helper/widget_gallery）', () async {
    MethodCall? received;
    install((MethodCall call) async {
      received = call;
      return true;
    });

    expect(await impl.isPinSupported(), isTrue);
    expect(received!.method, 'isPinSupported');
    expect(received!.arguments, isNull, reason: 'isPinSupported 无参');
  });

  test('pinWidget 以 providerClass 传参并如实转发结果', () async {
    final received = <MethodCall>[];
    install((MethodCall call) async {
      received.add(call);
      return true;
    });

    final todoClass = kWidgetProviderClasses.first;
    expect(await impl.pinWidget(todoClass), isTrue);
    expect(received.single.method, 'pinWidget');
    final args = received.single.arguments! as Map<Object?, Object?>;
    expect(args, containsPair('providerClass', todoClass));
    expect(args, containsPair('style', 'paper'));
    for (final style in WidgetStyle.values) {
      expect(await impl.pinWidget(todoClass, style: style), isTrue);
      expect(received.last.arguments, {
        'providerClass': todoClass,
        'style': style.name,
      });
    }

    install((MethodCall call) async => false);
    expect(await impl.pinWidget(todoClass), isFalse, reason: '请求被拒 → 如实 false');
  });

  test('addedWidgetCount 以 providerClass 传参并如实转发个数', () async {
    MethodCall? received;
    install((MethodCall call) async {
      received = call;
      return 2;
    });

    final itemsClass = kWidgetProviderClasses[1];
    expect(await impl.addedWidgetCount(itemsClass), 2);
    expect(received!.method, 'addedWidgetCount');
    final args = received!.arguments! as Map<Object?, Object?>;
    expect(args['providerClass'], itemsClass);
  });

  test('addedWidgetCount 异常值（null / 负数）如实当 0（不编个数）', () async {
    install((MethodCall call) async => null);
    expect(await impl.addedWidgetCount(kWidgetProviderClasses.last), 0);
    install((MethodCall call) async => -1);
    expect(await impl.addedWidgetCount(kWidgetProviderClasses.last), 0);
  });

  test('平台抛异常 → isPinSupported / pinWidget / addedWidgetCount 如实降级', () async {
    install((MethodCall call) async {
      throw PlatformException(code: 'boom');
    });
    expect(await impl.isPinSupported(), isFalse);
    expect(await impl.pinWidget(kWidgetProviderClasses.first), isFalse);
    expect(await impl.addedWidgetCount(kWidgetProviderClasses.first), 0);
  });

  test('通道未实现（Kotlin 侧缺失）→ 如实 false / 0（不崩）', () async {
    // 不装 handler → invokeMethod 抛 MissingPluginException → 封装层降级。
    expect(await impl.isPinSupported(), isFalse);
    expect(await impl.pinWidget(kWidgetProviderClasses.first), isFalse);
    expect(await impl.addedWidgetCount(kWidgetProviderClasses.first), 0);
  });

  test('providerClass 白名单涵盖11类（与 AndroidManifest 注册一致）', () {
    expect(kWidgetProviderClasses, hasLength(11));
    expect(
      kWidgetProviderClasses,
      everyElement(startsWith('com.cchelper.app.widget.')),
    );
    expect(kWidgetProviderClasses, <String>[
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
    ], reason: '「所有的小部件」严格=注册的六类，逐字一致');
  });

  test('画廊11条目名称 / providerClass 与白名单一一对应', () {
    expect(kWidgetGalleryItems, hasLength(11));
    // 名称与 res/values/widget_strings.xml 的 widget_title_* 逐字一致。
    expect(kWidgetGalleryItems.map((item) => item.name).toList(), <String>[
      '待办',
      '物品',
      '笔记',
      '习惯',
      '本月支出',
      '体重',
      '日常安排',
      '单习惯',
      '支出',
      '日常概览',
      '快捷操作',
    ]);
    for (var i = 0; i < kWidgetGalleryItems.length; i++) {
      expect(kWidgetGalleryItems[i].providerClass, kWidgetProviderClasses[i]);
    }
  });
}
