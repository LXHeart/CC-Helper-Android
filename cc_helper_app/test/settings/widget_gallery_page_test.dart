// ============================================================================
// test/settings/widget_gallery_page_test.dart —— 桌面小组件画廊页 widget 测试
// ----------------------------------------------------------------------------
// 依据：proposal-c.md §5.3 + 原型 shots-widgets.js（widget-gallery / -pick /
//       -done / -manual 四镜头）。
//
// 【覆盖】
//   · 六类预览卡 + 卡下名称 + 示意说明（画廊定版 = Flutter 重绘 mock）；
//   · 选中 → 底栏「已选 X · a×b 格」+「添加到桌面」（pick 镜头）；
//   · 钉选请求**发起**（pinWidget 以正确 providerClass 调用；发起后给
//     「请在桌面确认」说明，不谎报已添加）；
//   · 不支持 → 四步手动引导（manual 镜头；初始不支持与请求被拒两条路径）；
//   · 「已添加态」（addedWidgetCount>0 →「已添加到桌面…」+ 完成）；
//   · 支出 / 体重按 widget_*.xml 实值显示「4×2 格」。
// ============================================================================

import 'package:cc_helper_app/settings/widget_gallery_channel.dart';
import 'package:cc_helper_app/settings/widget_gallery_page.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 假画廊通道（记录调用；按用例给返回值）。
class _FakeGalleryChannel implements WidgetGalleryChannel {
  _FakeGalleryChannel({
    this.pinSupported = true,
    this.pinResult = true,
    this.addedCount = 0,
  });

  final bool pinSupported;
  final bool pinResult;
  final int addedCount;

  /// pinWidget / addedWidgetCount 收到的 providerClass（按调用顺序）。
  final List<String> pinCalls = <String>[];
  final List<String> countCalls = <String>[];

  @override
  Future<bool> isPinSupported() async => pinSupported;

  @override
  Future<bool> pinWidget(String providerClass) async {
    pinCalls.add(providerClass);
    return pinResult;
  }

  @override
  Future<int> addedWidgetCount(String providerClass) async {
    countCalls.add(providerClass);
    return addedCount;
  }
}

Future<void> _pumpGallery(
  WidgetTester tester,
  _FakeGalleryChannel channel,
) async {
  tester.view.physicalSize = const Size(392, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [widgetGalleryChannelProvider.overrideWithValue(channel)],
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: const WidgetGalleryPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('画廊页呈现六类预览卡、卡下名称与示意说明', (tester) async {
    await _pumpGallery(tester, _FakeGalleryChannel());

    // 名称与 widget_title_* 六串逐字一致。
    for (final name in <String>['待办', '物品', '笔记', '习惯', '本月支出', '体重']) {
      expect(find.text(name), findsWidgets, reason: '卡下名称 $name');
    }
    expect(
      find.text('共 6 个小组件。点选一个，再点「添加到桌面」。'),
      findsOneWidget,
    );
    expect(
      find.text('预览示意，实际以桌面渲染为准。'),
      findsOneWidget,
      reason: '预览为 Flutter mock，必须注明示意口径',
    );
    // mock 示意数据（虚构，提案 §4）。
    expect(find.text('取快递'), findsOneWidget);
    expect(find.text('1,286.50'), findsOneWidget);
    // 未选时不显示底栏。
    expect(find.byKey(const Key('widget-gallery-bar')), findsNothing);
    expect(tester.takeException(), isNull, reason: '首屏不溢出');
  });

  testWidgets('选中待办 → 底栏「已选 待办 · 4×4 格」+「添加到桌面」', (tester) async {
    final channel = _FakeGalleryChannel();
    await _pumpGallery(tester, channel);

    await tester.tap(find.byKey(const Key('widget-gallery-item-todo')));
    await tester.pumpAndSettle();

    expect(find.text('已选 待办 · 4×4 格'), findsOneWidget);
    expect(find.byKey(const Key('widget-gallery-pin-button')), findsOneWidget);
    // 选中即读「已添加态」。
    expect(
      channel.countCalls,
      ['com.cchelper.app.widget.TodoWidgetProvider'],
    );
  });

  testWidgets('支出 / 体重按 widget_*.xml 实值显示 4×2 格', (tester) async {
    await _pumpGallery(tester, _FakeGalleryChannel());

    // 支出 / 体重两卡在 392×800 首屏之外（卡 5 起 y>800，直接 tap 落空）：
    // 先滚到可点再选中（与 settings_widget_gallery_entry_test 同款滚动口径）。
    await tester.scrollUntilVisible(
      find.byKey(const Key('widget-gallery-item-ledger')),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('widget-gallery-item-ledger')));
    await tester.pumpAndSettle();
    expect(find.text('已选 本月支出 · 4×2 格'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const Key('widget-gallery-item-weight')),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('widget-gallery-item-weight')));
    await tester.pumpAndSettle();
    expect(find.text('已选 体重 · 4×2 格'), findsOneWidget);
  });

  testWidgets('点「添加到桌面」→ 以正确 providerClass 发起钉选请求', (tester) async {
    final channel = _FakeGalleryChannel();
    await _pumpGallery(tester, channel);

    await tester.tap(find.byKey(const Key('widget-gallery-item-todo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('widget-gallery-pin-button')));
    await tester.pumpAndSettle();

    expect(
      channel.pinCalls,
      ['com.cchelper.app.widget.TodoWidgetProvider'],
    );
    // 发起 ≠ 已添加：如实给「请在桌面确认」说明（用户须在启动器确认）。
    expect(
      find.text('已发起添加请求，请在桌面弹出的确认框里确认。'),
      findsOneWidget,
    );
    expect(
      find.text('已添加到桌面，可在桌面长按调整大小'),
      findsNothing,
      reason: '未确认不谎报已添加',
    );
  });

  testWidgets('发起后个数已涨（用户已确认）→ 直接进「已添加态」+ 完成', (tester) async {
    final channel = _FakeGalleryChannel(addedCount: 1);
    await _pumpGallery(tester, channel);

    await tester.tap(find.byKey(const Key('widget-gallery-item-todo')));
    await tester.pumpAndSettle();

    expect(find.text('已添加到桌面，可在桌面长按调整大小'), findsOneWidget);
    expect(find.byKey(const Key('widget-gallery-done-button')), findsOneWidget);
    expect(find.byKey(const Key('widget-gallery-pin-button')), findsNothing);
  });

  testWidgets('初始不支持一键添加 → 四步手动引导（manual 镜头）', (tester) async {
    await _pumpGallery(tester, _FakeGalleryChannel(pinSupported: false));

    expect(
      find.text('当前桌面不支持一键添加，按下面四步手动添加。'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('widget-gallery-manual')), findsOneWidget);
    for (final step in <String>[
      '长按桌面空白处',
      '在菜单里选「小组件」',
      '找到 CC Helper',
      '把要用的那个拖到桌面',
    ]) {
      expect(find.text(step), findsOneWidget, reason: '手动步骤 $step');
    }
    // 手动模式无底栏（原型 manual 镜头无「添加到桌面」）。
    expect(find.byKey(const Key('widget-gallery-bar')), findsNothing);
  });

  testWidgets('请求被拒（pinWidget false）→ 转手动引导，不谎报已发起', (tester) async {
    final channel = _FakeGalleryChannel(pinResult: false);
    await _pumpGallery(tester, channel);

    await tester.tap(find.byKey(const Key('widget-gallery-item-todo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('widget-gallery-pin-button')));
    await tester.pumpAndSettle();

    expect(channel.pinCalls, hasLength(1));
    expect(find.text('已发起添加请求，请在桌面弹出的确认框里确认。'), findsNothing);
    expect(find.byKey(const Key('widget-gallery-manual')), findsOneWidget);
    expect(find.text('长按桌面空白处'), findsOneWidget);
    // 底栏随手动模式一起收起。
    expect(find.byKey(const Key('widget-gallery-bar')), findsNothing);
  });

  testWidgets('「完成」返回设置页', (tester) async {
    final channel = _FakeGalleryChannel(addedCount: 1);
    tester.view.physicalSize = const Size(392, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [widgetGalleryChannelProvider.overrideWithValue(channel)],
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const Scaffold(body: Center(child: Text('设置根'))),
        ),
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(MaterialPageRoute<void>(builder: (_) => const WidgetGalleryPage()));
    await tester.pumpAndSettle();

    // 选中（个数 >0 → 已添加态底栏）→ 点「完成」。
    await tester.tap(find.byKey(const Key('widget-gallery-item-todo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('widget-gallery-done-button')));
    await tester.pumpAndSettle();

    expect(find.text('设置根'), findsOneWidget, reason: '完成 = 返回上一页');
    expect(find.byType(WidgetGalleryPage), findsNothing);
  });
}
