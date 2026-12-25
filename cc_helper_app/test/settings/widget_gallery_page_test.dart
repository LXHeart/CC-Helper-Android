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

import 'dart:async';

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
  int addedCount;
  int openHomeCalls = 0;

  @override
  Future<bool> openHome() async {
    openHomeCalls++;
    return true;
  }

  /// pinWidget / addedWidgetCount 收到的 providerClass（按调用顺序）。
  final styles = <WidgetStyle>[];
  final List<String> pinCalls = <String>[];
  final List<String> countCalls = <String>[];

  @override
  Future<bool> isPinSupported() async => pinSupported;

  @override
  Future<bool> pinWidget(
    String providerClass, {
    WidgetStyle style = WidgetStyle.paper,
  }) async {
    styles.add(style);
    pinCalls.add(providerClass);
    return pinResult;
  }

  @override
  Future<int> addedWidgetCount(String providerClass) async {
    countCalls.add(providerClass);
    return addedCount;
  }
}

/// 延迟回包由测试逐个释放，验证真实异步顺序，而非固定同步计数。
class _ControlledGalleryChannel implements WidgetGalleryChannel {
  final countRequests = <({String provider, Completer<int> result})>[];
  final pinRequests = <({String provider, Completer<bool> result})>[];

  @override
  Future<bool> openHome() async => true;

  @override
  Future<bool> isPinSupported() async => true;

  @override
  Future<bool> pinWidget(
    String providerClass, {
    WidgetStyle style = WidgetStyle.paper,
  }) {
    final result = Completer<bool>();
    pinRequests.add((provider: providerClass, result: result));
    return result.future;
  }

  @override
  Future<int> addedWidgetCount(String providerClass) {
    final result = Completer<int>();
    countRequests.add((provider: providerClass, result: result));
    return result.future;
  }
}

Future<void> _pumpGallery(
  WidgetTester tester,
  WidgetGalleryChannel channel, {
  double width = 392,
  double textScale = 1,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [widgetGalleryChannelProvider.overrideWithValue(channel)],
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const WidgetGalleryPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final width in <double>[320, 392]) {
    for (final textScale in <double>[1, 2]) {
      testWidgets('$width dp / $textScale 倍文字：画廊首两卡同排双列', (tester) async {
        await _pumpGallery(
          tester,
          _FakeGalleryChannel(),
          width: width,
          textScale: textScale,
        );
        final todo = tester.getRect(
          find.byKey(const Key('widget-gallery-item-todo')),
        );
        final items = tester.getRect(
          find.byKey(const Key('widget-gallery-item-items')),
        );
        expect(todo.top, closeTo(items.top, 0.01), reason: '不能无溢出却退化成一列');
        expect(items.left, greaterThan(todo.right));
        expect(todo.left, greaterThanOrEqualTo(0));
        expect(items.right, lessThanOrEqualTo(width));
        await tester.ensureVisible(
          find.byKey(const Key('widget-gallery-item-todo')),
        );
        await tester.tap(find.byKey(const Key('widget-gallery-item-todo')));
        await tester.pumpAndSettle();
        expect(find.text('已选 待办 · 4×4 格'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '文字放大后网格与选中底栏仍可布局');
      });
    }
  }

  testWidgets('A→B→A 逆序返回时，旧 A 读数不能盖过最新 A', (tester) async {
    final channel = _ControlledGalleryChannel();
    await _pumpGallery(tester, channel);
    for (final item in <String>['todo', 'items', 'todo']) {
      await tester.tap(find.byKey(Key('widget-gallery-item-$item')));
      await tester.pump();
    }
    expect(channel.countRequests.map((request) => request.provider), <String>[
      kWidgetProviderClasses[0],
      kWidgetProviderClasses[1],
      kWidgetProviderClasses[0],
    ]);
    channel.countRequests[2].result.complete(1);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('widget-gallery-done-button')), findsOneWidget);
    channel.countRequests[1].result.complete(0);
    channel.countRequests[0].result.complete(0);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('widget-gallery-done-button')), findsOneWidget);
    expect(find.byKey(const Key('widget-gallery-pin-button')), findsNothing);
  });

  testWidgets('钉选期间不改选；恢复前台的新读数不被钉选旧回包覆盖', (tester) async {
    final channel = _ControlledGalleryChannel();
    await _pumpGallery(tester, channel);
    await tester.tap(find.byKey(const Key('widget-gallery-item-todo')));
    await tester.pump();
    channel.countRequests[0].result.complete(0);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('widget-gallery-pin-button')));
    await tester.pump();
    expect(channel.pinRequests.single.provider, kWidgetProviderClasses[0]);
    expect(
      tester
          .widget<InkWell>(find.byKey(const Key('widget-gallery-item-items')))
          .onTap,
      isNull,
      reason: '原生请求在途不能把所选项换成另一个 provider',
    );
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const Key('widget-gallery-pin-button')),
          )
          .onPressed,
      isNull,
    );
    channel.pinRequests.single.result.complete(true);
    await tester.pump();
    expect(channel.countRequests, hasLength(2));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(channel.countRequests, hasLength(3));
    channel.countRequests[2].result.complete(1);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('widget-gallery-done-button')), findsOneWidget);
    channel.countRequests[1].result.complete(0);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('widget-gallery-done-button')), findsOneWidget);
    expect(
      tester
          .widget<InkWell>(find.byKey(const Key('widget-gallery-item-items')))
          .onTap,
      isNotNull,
      reason: '旧读取被忽略后仍须解除 busy',
    );
  });

  testWidgets('钉选确认取消后回前台仍是未添加，离页后的读数不更新页面', (tester) async {
    final channel = _ControlledGalleryChannel();
    await _pumpGallery(tester, channel);
    await tester.tap(find.byKey(const Key('widget-gallery-item-todo')));
    await tester.pump();
    channel.countRequests[0].result.complete(0);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('widget-gallery-pin-button')));
    await tester.pump();
    channel.pinRequests.single.result.complete(true);
    await tester.pump();
    channel.countRequests[1].result.complete(0);
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    channel.countRequests[2].result.complete(0);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('widget-gallery-pin-button')), findsOneWidget);
    expect(find.byKey(const Key('widget-gallery-done-button')), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(channel.countRequests, hasLength(4));
    await tester.pumpWidget(const SizedBox());
    channel.countRequests[3].result.complete(1);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(channel.countRequests, hasLength(4), reason: 'dispose 必须移除生命周期观察者');
    expect(tester.takeException(), isNull);
  });

  testWidgets('画廊页呈现六类预览卡、卡下名称与示意说明', (tester) async {
    await _pumpGallery(tester, _FakeGalleryChannel());

    // 名称与 widget_title_* 六串逐字一致。
    for (final name in <String>['待办', '物品', '笔记', '习惯', '本月支出', '体重']) {
      expect(find.text(name), findsWidgets, reason: '卡下名称 $name');
    }
    expect(find.text('共 11 个小组件。点选一个，再点「添加到桌面」。'), findsOneWidget);
    expect(
      find.text('预览示意，格数与实际大小由桌面决定。点桌面卡片的 ⋮ 可单独换样式。'),
      findsOneWidget,
      reason: '预览为 Flutter mock，必须注明示意口径',
    );
    // mock 示意数据（虚构，提案 §4）。
    expect(find.text('取快递'), findsWidgets);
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
    expect(channel.countCalls, ['com.cchelper.app.widget.TodoWidgetProvider']);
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
    final ledger = find.byKey(const Key('widget-gallery-item-ledger'));
    final ink = tester.widget<InkWell>(ledger);
    expect(ink.splashFactory, NoSplash.splashFactory);
    expect(ink.highlightColor, Colors.transparent);
    await tester.tap(ledger);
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

  testWidgets('11 类预览均可切换三款样式，已有实例可另加不同款', (tester) async {
    final channel = _FakeGalleryChannel(addedCount: 1);
    await _pumpGallery(tester, channel, width: 320);
    await tester.tap(find.byKey(const Key('widget-gallery-item-todo')));
    await tester.pumpAndSettle();
    for (final style in WidgetStyle.values) {
      await tester.tap(find.text(style.label));
      await tester.pumpAndSettle();
      for (final item in kWidgetGalleryItems) {
        expect(
          find.byKey(Key('preview-${item.key}-${style.name}')),
          findsOneWidget,
        );
      }
      await tester.tap(find.byKey(const Key('widget-gallery-add-another')));
      await tester.pumpAndSettle();
      channel.addedCount++;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    expect(channel.styles, WidgetStyle.values);
  });

  testWidgets('点「添加到桌面」→ 以正确 providerClass 发起钉选请求', (tester) async {
    final channel = _FakeGalleryChannel();
    await _pumpGallery(tester, channel);

    await tester.tap(find.byKey(const Key('widget-gallery-item-todo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('widget-gallery-pin-button')));
    await tester.pumpAndSettle();

    expect(channel.pinCalls, ['com.cchelper.app.widget.TodoWidgetProvider']);
    // 发起 ≠ 已添加：如实给「请在桌面确认」说明（用户须在启动器确认）。
    expect(find.text('已发起添加请求，请在桌面弹出的确认框里确认。'), findsOneWidget);
    expect(find.text('已添加到桌面，可在桌面长按调整大小'), findsNothing, reason: '未确认不谎报已添加');
  });

  testWidgets('再次添加须等数量增长，确认后可查看桌面', (tester) async {
    final channel = _FakeGalleryChannel(addedCount: 1);
    await _pumpGallery(tester, channel);
    await tester.tap(find.byKey(const Key('widget-gallery-item-todo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('widget-gallery-add-another')));
    await tester.pumpAndSettle();
    expect(find.text('已发起添加请求，请在桌面弹出的确认框里确认。'), findsOneWidget);
    expect(find.text('查看桌面'), findsNothing);

    channel.addedCount = 2;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看桌面'));
    await tester.pumpAndSettle();
    expect(channel.openHomeCalls, 1);
  });

  testWidgets('选择已有卡片显示已添加状态和完成按钮', (tester) async {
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

    expect(find.text('当前桌面不支持一键添加，按下面四步手动添加。'), findsOneWidget);
    expect(find.byKey(const Key('widget-gallery-manual')), findsOneWidget);
    for (final step in <String>[
      '长按桌面空白处',
      '在菜单里选「小组件」',
      '找到 CC；小米桌面可从「全部应用」进入「安卓小部件」',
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
        .push(
          MaterialPageRoute<void>(builder: (_) => const WidgetGalleryPage()),
        );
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
