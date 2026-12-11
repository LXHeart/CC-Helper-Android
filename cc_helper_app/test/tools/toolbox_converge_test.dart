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
// · 设置隐藏后：浏览态不再出现开发文本分组，但搜索仍可找到并打开；
// · 设置开关：控制器默认显示、写入落轻偏好、设置页有对应行且可切换。
// ============================================================================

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

void main() {
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('分组纯函数（不删工具、不改工具逻辑）', () {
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
      expect(find.text('日常工具'), findsOneWidget);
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

    testWidgets('隐藏后浏览态无开发分组，但搜索仍可找到并打开', (tester) async {
      await _pumpTools(
        tester,
        prefs: MemorySettingsPrefs({SettingsPrefKeys.devToolsHidden: true}),
      );
      expect(find.text('单位换算'), findsOneWidget);
      expect(find.textContaining('开发文本 · '), findsNothing);
      await tester.enterText(find.byType(TextField), 'JSON');
      await tester.pumpAndSettle();
      expect(find.text('JSON 格式化'), findsOneWidget);
      await tester.tap(find.text('JSON 格式化'));
      await tester.pumpAndSettle();
      expect(find.byType(KitDevToolPage), findsOneWidget);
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
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(prefs.getBool(SettingsPrefKeys.devToolsHidden), isTrue);
      expect(tester.widget<Switch>(toggle).value, isFalse);
      expect(tester.takeException(), isNull);
    });
  });
}
