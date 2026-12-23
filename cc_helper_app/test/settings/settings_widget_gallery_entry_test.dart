// ============================================================================
// test/settings/settings_widget_gallery_entry_test.dart —— 设置中的小组件入口
// ----------------------------------------------------------------------------
// 依据：proposal-c.md §5.3（「临期阈值」组后新增独立分组「桌面小组件 · 11 个」
//       → 画廊页；shots-settings.js:26-27）。
//
// 【覆盖】
//   · 入口行位于「临期阈值」组之后（分组顺序：保质期 → 桌面小组件 → 显示）；
//   · 行值「11 个」对应画廊的十一种小组件。
//   · 点行打开画廊页。
//   · 与隐私口径行「桌面小组件与通知可见性」并存不互替。
// ============================================================================

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart';
import 'package:cc_helper_app/settings/widget_gallery_page.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/theme/theme_preferences.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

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

void main() {
  testWidgets('临期阈值组后有「桌面小组件 · 11 个」独立入口且可进画廊', (tester) async {
    // 500 宽 = 既有设置页整页测试口径（ai_service_page_test 500×1800）：
    // 392 宽下 SettingsRow 值区上限 48%×328≈157px，勿扰「22:00–07:00」在
    // 测试方字字体（每字=字号方块）下 187px 溢出 30px（真机数字窄字形不触发）。
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final session = await _buildSession();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          themePrefsProvider.overrideWith((ref) async => MemoryThemePrefs()),
        ],
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const SettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 分组顺序（原型 shots-settings.js:26-28）：保质期 → 桌面小组件（无
    // 标题独立卡）→ 显示；新增「我的 CC」与「跨域联动」（P1-5），P1-8 再加
    // 「对话」组，PA-2B（P1-C）在「智能助手」之后加「定时任务」组，健康设置
    // 单列一组 → 共十四组。
    // 经 ListView 子委托断言（不经滚动，不受视口懒加载影响）。
    final delegate =
        tester.widget<ListView>(find.byType(ListView).first).childrenDelegate
            as SliverChildListDelegate;
    final groups = delegate.children.whereType<SettingsGroup>().toList();
    expect(groups, hasLength(14), reason: '个性化入口、定时任务、跨域联动、健康与对话组并入原有九分组');
    expect(groups.map((group) => group.title).toList(), <String?>[
      '智能助手',
      '我的 CC',
      '定时任务',
      '通知',
      '跨域联动',
      '瘦了么',
      '健康',
      '保质期',
      null, // 「桌面小组件」：原型 .grp 无标题单行独立卡。
      '显示',
      '语言',
      '数据',
      '对话',
      '隐私与关于',
    ], reason: '入口组位于临期阈值组之后、显示组之前（定时任务紧随我的 CC）');

    // 入口行用 SettingsRow 显示「桌面小组件」和注册数量「11 个」。
    final entryRow = groups[8].children.whereType<SettingsRow>().single;
    expect(entryRow.title, '桌面小组件');
    expect(entryRow.valueText, '11 个');
    expect(entryRow.icon, 'widgets');

    // 与隐私口径行并存不互替（行集检查）。
    final aboutRows = groups.last.children
        .whereType<SettingsRow>()
        .map((row) => row.title)
        .toList();
    expect(aboutRows, contains('桌面小组件与通知可见性'));

    // 点入口行 → 画廊页（通道未挂 mock → 如实走手动引导分支）。
    await tester.scrollUntilVisible(
      find.text('桌面小组件'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('桌面小组件'));
    await tester.pumpAndSettle();
    expect(find.byType(WidgetGalleryPage), findsOneWidget);
    expect(find.text('预览示意，格数与实际大小由桌面决定。点桌面卡片的 ⋮ 可单独换样式。'), findsOneWidget);
    expect(find.byKey(const Key('widget-gallery-item-todo')), findsOneWidget);
  });
}
