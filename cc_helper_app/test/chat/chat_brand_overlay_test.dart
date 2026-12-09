// ============================================================================
// test/chat/chat_brand_overlay_test.dart —— 对话页**品牌浮层图标**（品牌改版）
// ----------------------------------------------------------------------------
// 依据：docs/design/brand-2026-12-07/proposal.md §1~§3（用户 2026-12-07 裁决）
//
// 【钉住的裁决】
//   ① 浮层**一直挂在顶部正中**，**不避让遮挡**（首条消息照常从顶部开始，
//      头像直接压在消息上）；
//   ② 图标是**整卡圆角方**（不是圆形头像）；
//   ③ 图标**下面没有文字**；
//   ④ 点图标进入口页（/hub）。
// ============================================================================

import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/brand/brand_card.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/widgets/brand_mascot_overlay.dart';
import 'package:cc_helper_app/chat/widgets/degradation_banner.dart';
import 'package:cc_helper_app/hub/hub_page.dart';
import 'package:cc_helper_app/hub/hub_preferences.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/today/today_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cc_helper_app/widgets/line_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_secure_secret_store.dart';
import '../support/mocks.dart';

/// 整个应用（对话页为根路由）。
///
/// [llm] 可编排脚本 → 决定降级态：
///   · 正常返回（TextDelta + Done）→ 降级横幅不在场；
///   · 网络失败（Fail）→ 降级横幅在场 → 浮层让位横幅。
Widget _app({FakeKeyStore? keyStore, ScriptedLlmClient? llm}) {
  return ProviderScope(
    overrides: <Override>[
      llmClientProvider.overrideWithValue(llm ?? ScriptedLlmClient()),
      keyStoreProvider.overrideWithValue(keyStore ?? FakeKeyStore('sk-test')),
      // P0-1：设置页经 fileKeyStoreProvider 读加密槽口 → 单测用内存替身。
      secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
    ],
    child: const CcHelperApp(),
  );
}

/// 正常回应的脚本客户端（不触发降级）。
ScriptedLlmClient _okLlm() => ScriptedLlmClient(
  responses: <List<LlmEvent>>[
    <LlmEvent>[const TextDelta('好的'), const Done()],
  ],
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  group('对话页 · 品牌浮层图标', () {
    testWidgets('非空态：浮层图标在顶部正中、无文字、点击进入口页', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      // 发一条消息 → 进入非空态（此时才挂顶部浮层）。
      await tester.enterText(find.byKey(const Key('chat-input')), '你好');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();

      // ① 浮层在场。
      final mascot = find.byKey(const Key('chat-brand-mascot'));
      expect(mascot, findsOneWidget, reason: '非空态浮层图标常驻');

      // ② 整卡圆角方（BrandCard 组件在场，不是圆形头像）。
      expect(
        find.byType(BrandMascotOverlay),
        findsOneWidget,
        reason: '浮层用统一浮层组件',
      );
      final card = tester.widget<BrandCard>(mascot);
      expect(card.size, 84, reason: '84px 整卡');
      expect(card.circle, isFalse, reason: '浮层图标是圆角方，不是圆形');

      // ③ 图标下面**没有文字**（无名牌、无标题、无标签）→ 断言浮层组件
      //   子树里**一个 Text 都没有**（名牌若存在必然是它的后代）。
      expect(
        find.descendant(
          of: find.byType(BrandMascotOverlay),
          matching: find.byType(Text),
        ),
        findsNothing,
        reason: '浮层图标不含任何文字（裁决 ③）',
      );

      // ④ 点图标 → 入口页（/hub）。
      await tester.tap(mascot);
      await tester.pumpAndSettle();
      expect(find.byType(HubPage), findsOneWidget, reason: '点图标进入口页');
    });

    testWidgets('正常态：浮层固定在顶部正中、不占布局（不把首条消息往下推）', (tester) async {
      tester.view.physicalSize = const Size(800, 1280);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      tester.view.padding = const FakeViewPadding(top: 44, bottom: 24);
      tester.view.viewPadding = const FakeViewPadding(top: 44, bottom: 24);
      await tester.pumpWidget(_app(llm: _okLlm()));
      await tester.pumpAndSettle();
      // 进入非空态（此时才挂顶部浮层）。
      await tester.enterText(find.byKey(const Key('chat-input')), '你好');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();

      final rect = tester.getRect(find.byKey(const Key('chat-brand-mascot')));
      expect(rect.top, 44, reason: '浮层顶部 = 安全区下沿（正常态不挪位）');
      expect(rect.center.dx, closeTo(400, 1), reason: '水平居中（屏幕 800 宽 / DPR 1）');
      // 不占布局：消息流的顶部内边距**不含**浮层高度（只含安全区 44 + 12）。
      final list = tester.widget<ListView>(
        find.byKey(const Key('chat-message-list')),
      );
      expect(
        list.padding,
        const EdgeInsets.fromLTRB(16, 56, 16, 12),
        reason: '浮层是覆盖层，不把首条消息往下推（裁决 ①）',
      );
    });

    testWidgets('降级态：浮层让位降级横幅（不被盖住、不被吃掉点击）', (tester) async {
      tester.view.physicalSize = const Size(800, 1280);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      tester.view.padding = const FakeViewPadding(top: 44, bottom: 24);
      tester.view.viewPadding = const FakeViewPadding(top: 44, bottom: 24);
      await tester.pumpWidget(
        _app(
          llm: ScriptedLlmClient(
            responses: <List<LlmEvent>>[
              <LlmEvent>[const Fail(LlmError.network)],
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('chat-input')), '你好');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();

      // 降级横幅在场。
      expect(find.byType(DegradationBanner), findsOneWidget, reason: '降级态有横幅');
      final rect = tester.getRect(find.byKey(const Key('chat-brand-mascot')));
      expect(rect.top, 44 + 72, reason: '降级态浮层落到横幅之下（横幅约 60 高 + 余量）');
      // 让位之后图标仍然可点（不能变成点不动的死控件）。
      await tester.tap(find.byKey(const Key('chat-brand-mascot')));
      await tester.pumpAndSettle();
      expect(find.byType(HubPage), findsOneWidget, reason: '降级态点图标仍进入口页');
    });

    testWidgets('浮层图标与空态 hero 品牌卡**不同时出现**', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();

      // 空态 → hero 里是品牌整卡（替换旧蓝色 spark logo）。
      expect(
        find.byKey(const Key('chat-empty-logo')),
        findsOneWidget,
        reason: '空态 hero 用品牌整卡',
      );
      expect(
        find.byType(BrandMascotOverlay),
        findsNothing,
        reason: '空态不再额外挂浮层（同屏不出现两个品牌图标）',
      );
      // 空态的入口图标就是这张卡 → 可点进入口页。
      await tester.tap(find.byKey(const Key('chat-empty-logo')));
      await tester.pumpAndSettle();
      expect(find.byType(HubPage), findsOneWidget, reason: '点空态品牌卡进入口页');
    });
  });

  group('入口页 · 图标栏与共享元素', () {
    testWidgets('入口页顶部挂大头像（Hero 共享元素），与浮层同 tag', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-empty-logo')));
      await tester.pumpAndSettle();

      final hero = tester.widget<Hero>(
        find.byWidgetPredicate(
          (widget) => widget is Hero && widget.tag == kCcBrandHeroTag,
        ),
      );
      expect(hero.tag, kCcBrandHeroTag, reason: '大头像用共享元素 tag');
    });

    testWidgets('九项独立 Tab，默认日程，设置随同一条导航滚动', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-empty-logo')));
      await tester.pumpAndSettle();
      expect(find.byType(TodayPage), findsOneWidget);
      expect(find.byKey(const Key('hub-tab-data')), findsNothing);
      final strip = tester.widget<ReorderableListView>(
        find.byKey(const Key('hub-tab-strip')),
      );
      expect(strip.scrollDirection, Axis.horizontal);
      for (final tab in HubTab.values) {
        expect(find.byKey(Key('hub-tab-${tab.name}')), findsOneWidget);
      }
      expect(
        find.descendant(
          of: find.byKey(const Key('hub-tab-strip')),
          matching: find.byKey(const Key('hub-tab-settings')),
        ),
        findsOneWidget,
      );
    });

    testWidgets('聊天头像进入 Hub 后从默认日程切到待办不移动标签栏', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-empty-logo')));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HubPage)),
      );
      expect(find.byType(TodayPage), findsOneWidget);
      expect(
        container.read(hubPreferencesProvider).requireValue.selected,
        HubTab.schedule,
      );

      final todoTab = find.byKey(const Key('hub-tab-todo'));
      await tester.ensureVisible(todoTab);
      await tester.pumpAndSettle();
      final scrollable = find.descendant(
        of: find.byKey(const Key('hub-tab-strip')),
        matching: find.byType(Scrollable),
      );
      final todoBefore = tester.getRect(todoTab);
      final offsetBefore = tester
          .state<ScrollableState>(scrollable)
          .position
          .pixels;
      await tester.tap(todoTab);
      await tester.pumpAndSettle();

      expect(
        container.read(hubPreferencesProvider).requireValue.selected,
        HubTab.todo,
      );
      expect(find.byType(ModuleListPage), findsOneWidget);
      expect(
        tester.widget<ModuleListPage>(find.byType(ModuleListPage)).module,
        DataCenterModule.todo,
      );
      expect(
        tester.state<ScrollableState>(scrollable).position.pixels,
        closeTo(offsetBefore, 0.001),
      );
      expect(tester.getRect(todoTab), todoBefore);
    });

    testWidgets('Tab 直接显示业务列表与设置，不再展示数据中心入口清单', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-empty-logo')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('hub-tab-ledger')));
      await tester.pumpAndSettle();
      expect(find.byType(ModuleListPage), findsOneWidget);
      expect(
        tester.widget<ModuleListPage>(find.byType(ModuleListPage)).embedded,
        isTrue,
      );
      await tester.tap(find.byKey(const Key('hub-tab-settings')));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPage), findsOneWidget);
      expect(find.text('头像与图标'), findsOneWidget);
      expect(find.text('模块管理'), findsOneWidget);
      expect(find.text('语音震动'), findsOneWidget);
    });

    testWidgets('顶栏：X 关闭 / 大头像带铅笔角标 / 分享钮', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-empty-logo')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('hub-close')), findsOneWidget);
      expect(find.byKey(const Key('hub-share')), findsOneWidget);
      expect(find.byKey(const Key('hub-name')), findsOneWidget);
      expect(find.text('CC'), findsOneWidget, reason: '身份区名字是 CC');
      // 铅笔角标是装饰（线性 edit 图标，非按钮）。
      expect(find.byType(LineIcon), findsWidgets);
    });
  });
}
