// ============================================================================
// test/tools/toolbox_converge_test.dart —— P1-7 工具箱收敛
// ----------------------------------------------------------------------------
// 依据：审阅报告 P1-7（工具目录分两组——“日常”默认展开，“开发文本”
// 默认折叠并支持在设置中隐藏；首屏工具全部与日常相关；开发类工具
// 仍可搜到、可用，只是不占首屏）。
//
//
// · 分组纯函数：日常 19 项 / 开发文本 15 项（基础 12 + 扩展 3），
// 总数仍为 34 项、id 唯一、一个工具不少（不删工具）；
// · 浏览态：日常默认展开、开发默认折叠（点分组头展开 / 收起）；
// · 设置隐藏后：开发文本工具从分组和搜索中隐藏；
// · 设置开关：控制器默认显示、写入落轻偏好、设置页有对应行且可切换。
// ============================================================================

import 'dart:async';
import 'dart:convert';

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_controller.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart' show SettingsRow;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/tools/kit_dev_tools_page.dart';
import 'package:cc_helper_app/tools/local_tool_registry.dart';
import 'package:cc_helper_app/tools/local_tools_page.dart';
import 'package:cc_helper_app/widgets/line_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

/// 十二项基础开发 / 文本类工具（审阅报告 P1-7 点名）。
const List<String> kBaseDevToolTitles = <String>[
  'JSON 格式化',
  'Base64 编解码',
  'URL 编解码',
  '时间戳转换',
  'Cron 表达式解析',
  '颜色格式转换',
  '哈希摘要',
  'UUID 生成器',
  '进制转换',
  '全角半角转换',
  '文本去重与排序',
  '字数与字符统计',
];

Future<void> _pumpTools(WidgetTester tester, {SettingsPrefs? prefs}) async {
  tester.view.physicalSize = const Size(320, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsPrefsProvider.overrideWith(
          (Ref ref) async => prefs ?? MemorySettingsPrefs(),
        ),
      ],
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: const LocalToolsPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// 构造一个**内存后端**的存储会话（不碰真实文件）。
Future<StorageSession> _buildSession(FakeRawStore store) async {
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

/// `setString` 必抛的假偏好（T8：写失败不假报成功；工单 §2.2——继承
/// `MemorySettingsPrefs` 只覆写写路径，读路径保持内存行为）。
class _FailingWritePrefs extends MemorySettingsPrefs {
  @override
  Future<void> setString(String key, String value) async {
    throw StateError('模拟收藏落盘失败（T8）');
  }
}

class _RejectedWritePrefs extends MemorySettingsPrefs {
  _RejectedWritePrefs()
    : super({SettingsPrefKeys.toolFavorites: '["convert"]'});

  bool reject = true;

  @override
  Future<bool> trySetString(String key, String value) async {
    // 模拟平台先更新进程缓存，落盘与重新加载均失败。
    await setString(key, value);
    return !reject;
  }
}

/// 写盘挂起可人为放行的假偏好（T12：连点串行化 · 评审 C1）。`setString`
/// 立即登记一个未完成的 Future、值在放行后才写进内存——模拟真实
/// shared_preferences 平台通道挂起期（平台调用返回前，读回的仍是旧值）。
class _DelayedWritePrefs extends MemorySettingsPrefs {
  /// 已发出、尚未放行的写（按发出顺序排列）。
  final List<Completer<void>> pendingWrites = <Completer<void>>[];

  @override
  Future<void> setString(String key, String value) {
    final completer = Completer<void>();
    pendingWrites.add(completer);
    unawaited(completer.future.then((_) => super.setString(key, value)));
    return completer.future;
  }
}

/// 钉「某行工具」行尾星标的图标 key：断言 `LineIcon.name` 逐字等于
/// [iconKey]，**不只查 `LineIcon` 类型**——`pathsFor`（widgets/line_icons.dart）
/// 对未知名静默回退 `info`，只查类型会把画错图标当通过（工单 §4 T8 ⚠️）。
Finder _starIconInRow(String title, String iconKey) => find.descendant(
  of: find.ancestor(of: find.text(title), matching: find.byType(ListTile)),
  matching: find.byWidgetPredicate(
    (Widget widget) => widget is LineIcon && widget.name == iconKey,
  ),
);

/// 「某行工具」行尾的收藏星标按钮（IconButton 的 tooltip 随两态切换：
/// 空心 = 「收藏」、点亮 = 「取消收藏」）。
Finder _starButtonInRow(String title, {required bool favorited}) =>
    find.descendant(
      of: find.ancestor(of: find.text(title), matching: find.byType(ListTile)),
      matching: find.byTooltip(favorited ? '取消收藏' : '收藏'),
    );

void main() {
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('分组纯函数（不删工具、不改工具逻辑）', () {
    test('常规目录返回独立可变列表，额外项追加且不污染内置清单', () {
      final base = registerLocalTools();
      expect(base, hasLength(34));
      final next = registerLocalTools();
      expect(identical(next, base), isFalse);
      next.add(next.first);
      expect(next, hasLength(35));
      expect(registerLocalTools(), hasLength(34));

      final probe = LocalToolItem(
        id: 'extra_probe',
        title: '探针',
        subtitle: '测试额外项注入',
        keywords: const <String>[],
        category: LocalToolCategory.dev,
        icon: 'info',
        builder: (_) => const SizedBox.shrink(),
      );
      localToolItems.add(probe);
      try {
        expect(
          registerLocalTools().any((item) => identical(item, probe)),
          isTrue,
        );
      } finally {
        localToolItems.remove(probe);
      }

      final withExtra = registerLocalTools(extra: <LocalToolItem>[probe]);
      expect(withExtra, hasLength(base.length + 1));
      expect(withExtra.take(base.length), orderedEquals(base));
      expect(identical(withExtra.last, probe), isTrue);
      expect(registerLocalTools(), hasLength(34));
      expect(registerLocalTools().any((item) => item.id == probe.id), isFalse);
    });

    test('日常 19 项 / 开发文本 15 项，总数仍为 34 项、id 唯一', () {
      final all = registerLocalTools();
      expect(all, hasLength(34));
      expect(all.map((item) => item.id).toSet(), hasLength(34));
      final daily = dailyTools(all);
      final dev = devTools(all);
      expect(daily, hasLength(19));
      expect(dev, hasLength(15));
      expect(daily.every((item) => item.category.isDaily), isTrue);
      expect(dev.every((item) => item.category.isDev), isTrue);
      expect({
        ...daily.map((item) => item.id),
        ...dev.map((item) => item.id),
      }, all.map((item) => item.id).toSet());
    });

    test('开发文本组含审阅点名的 12 项基础工具 + 3 项扩展', () {
      final devTitles = devTools(registerLocalTools())
          .map((item) => item.title)
          .toSet();
      expect(devTitles, containsAll(kBaseDevToolTitles));
      expect(devTitles, containsAll(const <String>['文本差异对比', '盘古之白', '摩斯电码']));
    });

    test('浏览态隐藏开发组后只留日常组；显示时全部都在', () {
      final all = registerLocalTools();
      expect(
        browseTools(all, showDevTools: false).map((item) => item.id),
        dailyTools(all).map((item) => item.id),
      );
      expect(browseTools(all, showDevTools: true), hasLength(34));
    });
  });

  group('工具箱浏览态', () {
    testWidgets('首屏只有日常工具；开发组默认折叠，点一下展开/收起', (tester) async {
      await _pumpTools(tester);
      expect(find.text('计算换算').last, findsOneWidget);
      expect(find.text('单位换算'), findsOneWidget);
      expect(find.text('JSON 格式化'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('开发文本 · 15 项'),
        300,
        scrollable: find.byWidgetPredicate(
          (Widget widget) =>
              widget is Scrollable && widget.axis == Axis.vertical,
        ),
      );
      expect(find.text('JSON 格式化'), findsNothing);
      await tester.tap(find.text('开发文本 · 15 项'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('JSON 格式化'),
        300,
        scrollable: find.byWidgetPredicate(
          (Widget widget) =>
              widget is Scrollable && widget.axis == Axis.vertical,
        ),
      );
      await tester.ensureVisible(find.text('JSON 格式化'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('JSON 格式化'));
      await tester.pumpAndSettle();
      expect(find.byType(KitDevToolPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('隐藏后目录与搜索同步隐藏开发工具', (tester) async {
      await _pumpTools(
        tester,
        prefs: MemorySettingsPrefs({SettingsPrefKeys.devToolsHidden: true}),
      );
      expect(find.text('单位换算'), findsOneWidget);
      expect(find.textContaining('开发文本 · '), findsNothing);
      await tester.tap(find.byKey(const Key('tool-search-toggle')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'JSON');
      await tester.pumpAndSettle();
      expect(find.text('JSON 格式化'), findsNothing);
      expect(find.text('没有匹配的工具'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('设置开关（控制器 + 设置页行）', () {
    test('默认显示；写入落轻偏好，可再打开', () async {
      final store = FakeRawStore();
      final session = await _buildSession(store);
      final prefs = MemorySettingsPrefs();
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
        ],
      );
      addTearDown(container.dispose);
      final initial = await container.read(settingsProvider.future);
      expect(initial.devToolsHidden, isFalse);
      await container.read(settingsProvider.notifier).setDevToolsHidden(true);
      expect(container.read(settingsProvider).value?.devToolsHidden, isTrue);
      expect(prefs.getBool(SettingsPrefKeys.devToolsHidden), isTrue);
      await container.read(settingsProvider.notifier).setDevToolsHidden(false);
      expect(container.read(settingsProvider).value?.devToolsHidden, isFalse);
      expect(prefs.getBool(SettingsPrefKeys.devToolsHidden), isFalse);
    });

    testWidgets('设置页「我的 CC」组有开关行，关掉即落偏好', (tester) async {
      final store = FakeRawStore();
      final session = await _buildSession(store);
      final prefs = MemorySettingsPrefs();
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(session),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
            settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
          ],
          child: MaterialApp(
            theme: buildTheme(AppTokens.light),
            home: const SettingsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final row = find.widgetWithText(SettingsRow, '显示开发文本工具');
      expect(row, findsOneWidget);
      final toggle = find.descendant(of: row, matching: find.byType(Switch));
      expect(tester.widget<Switch>(toggle).value, isTrue);
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(prefs.getBool(SettingsPrefKeys.devToolsHidden), isTrue);
      expect(tester.widget<Switch>(toggle).value, isFalse);
      expect(tester.takeException(), isNull);
    });
  });

  // ---------------------------------------------------------------------------
  // 收藏（设计 3.3.4 / Q4 · PA-0A-gap 步骤 6；断言口径 = 工单 §4 T1-T8。
  // 评审修订补充：T9/T10 = 评审「T1」意见——工单步骤 2 / §8.2 风险 1 的
  // 「非法 JSON / 非字符串数组 → 按空收藏」边界用例；T11 = 工单步骤 3 的
  // 「偏好 provider 错误态不假报」路径（评审 T1 建议顺带）；T12 = 评审
  // 「C1」意见的连点串行化回归；T7 断言口径按评审「T2」改为与用例执行
  // 顺序无关）
  // ---------------------------------------------------------------------------
  group('收藏（设计 3.3.4 / Q4 · PA-0A-gap T1-T8 + 评审补充 T9-T12）', () {
    testWidgets('T1 默认无收藏：浏览态不渲染「收藏」区', (tester) async {
      await _pumpTools(tester);
      expect(find.text('收藏'), findsNothing);
      // 正向 sanity：「空区不展示」≠ 页面空白，日常组照常在。
      expect(find.text('计算换算').last, findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('T2 预置收藏键：重启（重 pump）仍在，且置顶在日常组之上', (tester) async {
      // jsonfmt =「JSON 格式化」工具 id（local_tool_registry.dart 实际值，
      // 工单 §8.2 风险 3 的核对要求）。
      final prefs = MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.toolFavorites: '["jsonfmt"]',
      });
      await _pumpTools(tester, prefs: prefs);
      expect(find.text('收藏'), findsOneWidget);
      expect(find.text('JSON 格式化'), findsOneWidget);
      // 位置断言（:1270 置顶日常组之上）：收藏区标题 < 工具行 < 「日常工具」。
      final favoriteTop = tester.getTopLeft(find.text('收藏')).dy;
      final rowTop = tester.getTopLeft(find.text('JSON 格式化')).dy;
      final dailyTop = tester.getTopLeft(find.text('计算换算').last).dy;
      expect(rowTop, greaterThan(favoriteTop));
      expect(rowTop, lessThan(dailyTop));
      // 换整棵 widget 树重 pump、同一偏好实例 = 重启后从盘上读回（:1271）。
      await _pumpTools(tester, prefs: prefs);
      expect(find.text('收藏'), findsOneWidget);
      expect(find.text('JSON 格式化'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('T3 点星收藏：区由无到有、区内置顶、偏好落盘', (tester) async {
      final prefs = MemorySettingsPrefs();
      await _pumpTools(tester, prefs: prefs);
      expect(find.text('收藏'), findsNothing);
      // 初始空心态：钉 starOutline 图标 key，不只查 LineIcon 类型。
      expect(_starIconInRow('单位换算', 'starOutline'), findsOneWidget);
      expect(_starIconInRow('单位换算', 'star'), findsNothing);
      await tester.tap(_starButtonInRow('单位换算', favorited: false));
      await tester.pumpAndSettle();
      expect(find.text('收藏'), findsOneWidget);
      // 「单位换算」两份 = 收藏区 + 日常组各一份；第一份（收藏区那份）钉在
      // 收藏标题之下、「日常工具」标题之上（收藏区按注册表全量序，convert 第一）。
      expect(find.text('单位换算'), findsNWidgets(2));
      final favoriteTop = tester.getTopLeft(find.text('收藏')).dy;
      final dailyTop = tester.getTopLeft(find.text('计算换算').last).dy;
      final firstRowTop = tester.getTopLeft(find.text('单位换算').first).dy;
      expect(firstRowTop, greaterThan(favoriteTop));
      expect(firstRowTop, lessThan(dailyTop));
      // 两行星标都点亮，且无空心残留。
      expect(_starIconInRow('单位换算', 'star'), findsNWidgets(2));
      expect(_starIconInRow('单位换算', 'starOutline'), findsNothing);
      // 落盘断言：键内容解码后含该工具 id。
      final stored = prefs.getString(SettingsPrefKeys.toolFavorites);
      expect(stored, isNotNull);
      expect(jsonDecode(stored!), contains('convert'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('T4 再点星取消：区随空消失、偏好同步移除', (tester) async {
      final prefs = MemorySettingsPrefs();
      await _pumpTools(tester, prefs: prefs);
      await tester.tap(_starButtonInRow('单位换算', favorited: false));
      await tester.pumpAndSettle();
      expect(find.text('收藏'), findsOneWidget);
      // 此时「单位换算」两行都点亮，tap 第一处（收藏区行）取消。
      await tester.tap(_starButtonInRow('单位换算', favorited: true).first);
      await tester.pumpAndSettle();
      expect(find.text('收藏'), findsNothing);
      expect(find.text('单位换算'), findsOneWidget);
      expect(_starIconInRow('单位换算', 'starOutline'), findsOneWidget);
      expect(_starIconInRow('单位换算', 'star'), findsNothing);
      final stored = prefs.getString(SettingsPrefKeys.toolFavorites);
      expect(stored, isNotNull);
      expect(jsonDecode(stored!), isNot(contains('convert')));
      expect(tester.takeException(), isNull);
    });

    testWidgets('T5 开发类可收藏：收藏区可含「开发文本」类工具', (tester) async {
      final prefs = MemorySettingsPrefs();
      await _pumpTools(tester, prefs: prefs);
      final scrollable = find.byWidgetPredicate(
        (Widget widget) => widget is Scrollable && widget.axis == Axis.vertical,
      );
      // 展开开发组（复用既有用例的通道），点开发类工具的星标。
      await tester.scrollUntilVisible(
        find.text('开发文本 · 15 项'),
        300,
        scrollable: scrollable,
      );
      await tester.tap(find.text('开发文本 · 15 项'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('JSON 格式化'),
        300,
        scrollable: scrollable,
      );
      expect(find.text('JSON 格式化'), findsOneWidget);
      // dragUntilVisible 只滚到「可见」即停：目标行常停在视口底缘，行内星标
      // 按钮中心仍在视口外（实测 Offset(244, 954) > 900 视口高），tap 只打
      // 警告不命中、写盘未发生，getString 断 null（T5 假红根因）。先
      // ensureVisible 把星标按钮整行滚进视口再点。
      await tester.ensureVisible(
        _starButtonInRow('JSON 格式化', favorited: false),
      );
      await tester.pumpAndSettle();
      await tester.tap(_starButtonInRow('JSON 格式化', favorited: false));
      await tester.pumpAndSettle();
      expect(
        jsonDecode(prefs.getString(SettingsPrefKeys.toolFavorites)!),
        contains('jsonfmt'),
      );
      // 收起开发组、滚回首屏：JSON 格式化只剩收藏区一份（开发类进了收藏区）。
      await tester.scrollUntilVisible(
        find.text('开发文本 · 15 项'),
        -300,
        scrollable: scrollable,
      );
      // 同上：向上滚回的分组头也可能停在视口边缘半可见，先确保整行入视口
      // 再点收起（组没收起时下方 findsOneWidget 会命中两份而假红）。
      await tester.ensureVisible(find.text('开发文本 · 15 项'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('开发文本 · 15 项'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('收藏'),
        -300,
        scrollable: scrollable,
      );
      expect(find.text('收藏'), findsOneWidget);
      expect(find.text('JSON 格式化'), findsOneWidget);
      expect(_starIconInRow('JSON 格式化', 'star'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('T6 搜索与分类 chip 不受收藏影响：两态均无收藏区、结果集不变', (tester) async {
      await _pumpTools(
        tester,
        prefs: MemorySettingsPrefs(<String, Object>{
          SettingsPrefKeys.toolFavorites: '["jsonfmt"]',
        }),
      );
      expect(find.text('收藏'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tool-search-toggle')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'JSON');
      await tester.pumpAndSettle();
      // 搜索态：显式意图走平铺全量，收藏区不渲染、结果集不变（:1272）。
      expect(find.text('收藏'), findsNothing);
      expect(find.text('JSON 格式化'), findsOneWidget);
      // 分类 chip 同口径：清词后点「开发文本」chip，开发类全量平铺
      //（非收藏条目「文本差异对比」也在），收藏不参与过滤。
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('开发文本'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('开发文本'));
      await tester.pumpAndSettle();
      expect(find.text('收藏'), findsNothing);
      expect(find.text('JSON 格式化'), findsOneWidget);
      // 平铺 15 项里「文本差异对比」排第 13 位（基础 dev 12 项之后），首屏
      // 之外且 ListView 懒构建、视口外条目不在 widget 树，find.text 直接查
      // 会 Found 0（T6 假红根因）。先滚进视口再断言；口径不变（仍
      // findsOneWidget），只是补上滚动步骤让「开发类全量平铺」可被验证。
      final scrollable = find.byWidgetPredicate(
        (Widget widget) => widget is Scrollable && widget.axis == Axis.vertical,
      );
      await tester.scrollUntilVisible(
        find.text('文本差异对比'),
        300,
        scrollable: scrollable,
      );
      expect(find.text('文本差异对比'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('T7 与最近使用并列互不干扰：开发类进收藏区、不进最近使用', (tester) async {
      await _pumpTools(
        tester,
        prefs: MemorySettingsPrefs(<String, Object>{
          SettingsPrefKeys.toolFavorites: '["jsonfmt"]',
        }),
      );
      // 搜索态打开「JSON 格式化」（开发类）。
      await tester.tap(find.byKey(const Key('tool-search-toggle')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'JSON');
      await tester.pumpAndSettle();
      await tester.tap(find.text('JSON 格式化'));
      await tester.pumpAndSettle();
      expect(find.byType(KitDevToolPage), findsOneWidget);
      // 系统返回，
      // 清掉搜索词回浏览态。
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      // 开发类不进最近使用（:1272 / 纪律 3）。⚠️ 页面级 static `_recentIds`
      // （local_tools_page.dart 的 _LocalToolsPageState）跨 testWidgets 共享、
      // 测试框架不重置：「工具箱浏览态」组两个用例 tap 过「JSON 格式化」
      // （打开工具页），而当前没有任何用例 tap 过日常类工具——旧断言
      // 「find.text('最近使用') findsNothing」正建立在「_recentIds 恰好只含
      // 被日常类过滤掉的开发类条目」这一执行顺序巧合上：前序用例一旦 tap 过
      // 日常类工具，最近使用区会因残留条目而渲染 → 本用例假红（评审 T2）。
      // 改用与顺序无关的口径：浏览态 + 开发组默认折叠时，「JSON 格式化」
      // 全页恰好一份（收藏区行）——若「仅日常类」过滤回归、开发类条目进入
      // 最近使用区，这里变 findsNWidgets(2) 红；--plain-name 单跑本用例时
      // `_recentIds` 为空，同一口径同样成立。
      expect(find.text('JSON 格式化'), findsOneWidget);
      // 收藏区仍含它（上断言的唯一一份即收藏区行）：两区并列、互不干扰。
      expect(find.text('收藏'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('CC-0057 收藏返回 false 保留原收藏，行内提示且重试后清除', (tester) async {
      final prefs = _RejectedWritePrefs();
      await _pumpTools(tester, prefs: prefs);
      final remove = _starButtonInRow('单位换算', favorited: true).first;
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(find.text('收藏'), findsOneWidget);
      expect(remove, findsOneWidget);
      expect(find.textContaining('收藏保存失败'), findsWidgets);
      prefs.reject = false;
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(find.textContaining('收藏保存失败'), findsNothing);
      expect(find.text('收藏'), findsNothing);
      expect(prefs.getString(SettingsPrefKeys.toolFavorites), '[]');
    });

    testWidgets('CC-0057 收藏写入和缓存重载均失败，重新进入仍保留原收藏', (tester) async {
      final prefs = _RejectedWritePrefs();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [settingsPrefsProvider.overrideWith((_) async => prefs)],
          child: MaterialApp(
            theme: buildTheme(AppTokens.light),
            home: const Scaffold(body: Text('首页')),
          ),
        ),
      );
      final navigator = Navigator.of(tester.element(find.text('首页')));
      Future<void> openTools() async {
        unawaited(
          navigator.push<void>(
            MaterialPageRoute(builder: (_) => const LocalToolsPage()),
          ),
        );
        await tester.pumpAndSettle();
      }

      await openTools();
      final remove = _starButtonInRow('单位换算', favorited: true).first;
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(find.textContaining('收藏保存失败'), findsWidgets);
      navigator.pop();
      await tester.pumpAndSettle();
      await openTools();
      expect(remove, findsOneWidget);
      expect(find.textContaining('收藏保存失败'), findsWidgets);
      prefs.reject = false;
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(find.text('收藏'), findsNothing);
      expect(find.textContaining('收藏保存失败'), findsNothing);
      expect(prefs.getString(SettingsPrefKeys.toolFavorites), '[]');
    });

    testWidgets('T8 写失败不假报：星标保持空心态、区不出现、键未落盘', (tester) async {
      final prefs = _FailingWritePrefs();
      await _pumpTools(tester, prefs: prefs);
      expect(find.text('收藏'), findsNothing);
      await tester.tap(_starButtonInRow('单位换算', favorited: false));
      await tester.pumpAndSettle();
      // ⚠️ 两态断言钉具体图标 key（不只查 LineIcon 类型）：pathsFor 对
      // 未知名静默回退 info，只查类型会把画错图标当通过（工单 §4 T8 ⚠️）。
      expect(_starIconInRow('单位换算', 'starOutline'), findsOneWidget);
      expect(_starIconInRow('单位换算', 'star'), findsNothing);
      expect(find.text('收藏'), findsNothing);
      expect(prefs.getString(SettingsPrefKeys.toolFavorites), isNull);
      expect(find.textContaining('收藏保存失败'), findsOneWidget);
      // on Object 已捕获写失败 → 无未捕获异常（不假报也不炸测试）。
      expect(tester.takeException(), isNull);
    });

    testWidgets('T9 非法 JSON 收藏值：按空收藏如实呈现、页面不崩、可重新点星重建', (tester) async {
      final prefs = MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.toolFavorites: 'not-json',
      });
      await _pumpTools(tester, prefs: prefs);
      // 坏值按空收藏（工单步骤 2 / §8.2 风险 1）：区不渲染、日常组照常、
      // 无异常。守卫（try/on Object）若被删，jsonDecode 的 FormatException
      // 会在 build 期抛出，本用例红（页面白屏在测试里即构建异常）。
      expect(find.text('收藏'), findsNothing);
      expect(find.text('计算换算').last, findsOneWidget);
      expect(tester.takeException(), isNull);
      // 「可由用户重新点星重建」（§8.2 风险 1）：坏值不阻塞写路径。
      await tester.tap(_starButtonInRow('单位换算', favorited: false));
      await tester.pumpAndSettle();
      expect(find.text('收藏'), findsOneWidget);
      expect(find.text('单位换算'), findsNWidgets(2));
      final stored = prefs.getString(SettingsPrefKeys.toolFavorites);
      expect(stored, isNotNull);
      expect(jsonDecode(stored!), contains('convert'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('T10 非字符串数组收藏值（混型 ["a",1]）：同样按空收藏处理', (tester) async {
      await _pumpTools(
        tester,
        prefs: MemorySettingsPrefs(<String, Object>{
          SettingsPrefKeys.toolFavorites: '["a", 1]',
        }),
      );
      // 钉行为要求（工单步骤 2 / §8.2 风险 1）：混型数组按空收藏如实呈现、
      // 页面不崩。⚠️ 不作「守卫被删本用例即红」的变异声称（评审 M1）：集合
      // 展开在 try 块内，只删 every 保留 try 时 cast 的 TypeError 仍被
      // on Object 吞掉、行为不变，该变异黑盒不可杀；T9 对「删 try」的变异
      // 声称不受影响（FormatException 无捕获、会逃逸出 build）。
      expect(find.text('收藏'), findsNothing);
      expect(find.text('计算换算').last, findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('T11 偏好 provider 错误态：页面照常呈现空收藏、点星不假报', (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsPrefsProvider.overrideWith(
              (Ref ref) async => throw StateError('模拟偏好未就绪（T11）'),
            ),
          ],
          child: MaterialApp(
            theme: buildTheme(AppTokens.light),
            home: const LocalToolsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // 错误态 AsyncValue.value = null（riverpod 3.5.0 async_value.dart:562，
      // AsyncError 持 null _value）：`_devHidden` / `_favoriteIds` 走默认值
      // 通道 → 页面照常、空收藏、不判损坏（工单步骤 2 / 步骤 3 前半）。
      expect(find.text('计算换算').last, findsOneWidget);
      expect(find.text('收藏'), findsNothing);
      await tester.tap(_starButtonInRow('单位换算', favorited: false));
      await tester.pumpAndSettle();
      // `_toggleFavorite` 的 `.future` 抛错被 on Object 捕获（工单步骤 3）：
      // 星标保持空心态、区不出现、无未捕获异常。
      expect(_starIconInRow('单位换算', 'starOutline'), findsOneWidget);
      expect(_starIconInRow('单位换算', 'star'), findsNothing);
      expect(find.text('收藏'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('T12 连点串行化：写盘挂起期双击 = 两次切换、回到初始态', (tester) async {
      final prefs = _DelayedWritePrefs();
      await _pumpTools(tester, prefs: prefs);
      expect(find.text('收藏'), findsNothing);
      // 第一次点击：切换已发出写、挂起在「平台通道未返回」上（值尚未可见）。
      await tester.tap(_starButtonInRow('单位换算', favorited: false));
      await tester.pump();
      expect(prefs.pendingWrites, hasLength(1));
      expect(prefs.getString(SettingsPrefKeys.toolFavorites), isNull);
      // 第二次点击（写挂起期间 = 评审 C1 的竞态窗口）：必须排队等第一次写
      // 结束，再基于最新落盘集合反向切换。若无串行化，本次点击会从同一旧
      // 集合再次 toggle、立即发出第二次写（pendingWrites 变 2）且终值不回
      // 初始态——两个信号任一出现本用例即红。
      await tester.tap(_starButtonInRow('单位换算', favorited: false));
      await tester.pump();
      expect(prefs.pendingWrites, hasLength(1));
      // 第一次写放行：值落盘、UI 刷新 → 第二次点击这才发出自己的写。
      prefs.pendingWrites[0].complete();
      await tester.pump();
      expect(prefs.pendingWrites, hasLength(2));
      expect(prefs.getString(SettingsPrefKeys.toolFavorites), '["convert"]');
      // 第二次写放行：两次点击 = 两次切换 → 回到初始态（空收藏、空心星）。
      prefs.pendingWrites[1].complete();
      await tester.pumpAndSettle();
      expect(find.text('收藏'), findsNothing);
      expect(find.text('单位换算'), findsOneWidget);
      expect(_starIconInRow('单位换算', 'starOutline'), findsOneWidget);
      expect(_starIconInRow('单位换算', 'star'), findsNothing);
      expect(
        jsonDecode(prefs.getString(SettingsPrefKeys.toolFavorites)!),
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
