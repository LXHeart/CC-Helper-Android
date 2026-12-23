// ============================================================================
// test/settings/settings_theme_row_test.dart —— 主题行 + **D-B3-05 跨组提示回归**
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/aux-ui.md §2.1（深色三档 · 显示组「主题」行）
//       + §7（AUX-AC-15/16）+ docs/design/design-spec.md §3.3（主题行单选）
//       + docs/testing/cycles/2026-11-22-batch3/README.md（D-B3-05 缺陷背景）
//
// 【缺陷背景（D-B3-05 · P3）】
//   批 3 设备走查：设置页的成功提示**固定渲染在通知组末尾** → 跨组操作
//   （显示单位 / 主题 / 语言…）的反馈落在视口上方，**看不见**；走查 DOM 判过
//   系 a11y 树含离屏节点，「就地提示」在像素层不成立。
//   修复：提示**锚定到触发操作的那一行**（组构建器传入行锚点）→ 反馈与操作
//   在**同一视口**，不滚动也能看见。
//
// 【覆盖】
//   · 主题行：值随档位联动；单选**选中即生效并关闭**；档位落偏好；
//   · 主题行的提示贴在**主题行所在组**（同路径一并修）；
//   · 取消保留三档原值且不写偏好；写入失败 / 超时保持即时界面且可再切档；
//   · 真实 CcHelperApp 路由联动 MaterialApp；system 跟随 / 显式档固定双向亮度；
//   · D-B3-05 回归：**远组**操作（瘦了么组「显示单位」）后的提示
//     ① 在操作行所在组、② 在操作行下方、③ 视口内可见（不滚动）。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/widgets/voice_hold_surface.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/theme/theme_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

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

/// 把目标行滚到视口靠上位置（**下方留出提示行的空间** → 断言稳定）。
Future<void> _scrollRowIntoUpperArea(WidgetTester tester, Finder row) async {
  final scrollable = find.byType(Scrollable).first;
  // 列表是惰性构建的 → 先滚到该行被构建出来。
  await tester.scrollUntilVisible(row, 200, scrollable: scrollable);
  await tester.pumpAndSettle();
  final position = tester.state<ScrollableState>(scrollable).position;
  final viewportTop = tester.getRect(scrollable).top;
  final rowTop = tester.getRect(row).top;
  final contentOffset = position.pixels + (rowTop - viewportTop);
  final target = (contentOffset - 120)
      .clamp(position.minScrollExtent, position.maxScrollExtent)
      .toDouble();
  position.jumpTo(target);
  await tester.pumpAndSettle();
}

/// 某行所在的分组卡（**提示必须与操作行同组**；D-B3-05）。
///
/// ⚠️ 比 **Element** 不比 Widget：反馈插入会让该组**重建**（新的 Widget 实例），
///   但 Element 位置不变 → 用 Element 判定「同一个组」。
Element? _groupOf(WidgetTester tester, Finder row) {
  final groups = find
      .ancestor(of: row, matching: find.byType(SettingsGroup))
      .evaluate()
      .toList();
  return groups.isEmpty ? null : groups.first;
}

/// 写入可暂停并注入异常；成功前保留旧偏好，避免把界面生效当成落盘成功。
class _PendingThemePrefs extends MemoryThemePrefs {
  _PendingThemePrefs(AppThemeMode mode)
    : super(<String, Object>{ThemePrefKeys.themeMode: mode.name});

  final write = Completer<void>();
  int writeCount = 0;

  @override
  Future<void> setString(String key, String value) async {
    writeCount++;
    await write.future;
    await super.setString(key, value);
  }
}

/// 使用真实根应用与 /settings 路由，验证设置页到 MaterialApp 的生产接线。
Future<ProviderContainer> _pumpAppSettings(
  WidgetTester tester, {
  required ThemePrefs prefs,
  AppThemeMode initialMode = AppThemeMode.system,
  bool openSettings = true,
}) async {
  tester.view.physicalSize = const Size(900, 3400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  setDB(null);
  addTearDown(() => setDB(null));
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final session = await _buildSession(FakeRawStore());

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        themePrefsProvider.overrideWith((ref) async => prefs),
        appThemeModeProvider.overrideWith(
          () => AppThemeModeNotifier(initialMode: initialMode),
        ),
      ],
      child: const CcHelperApp(),
    ),
  );
  await tester.pumpAndSettle();
  if (openSettings) {
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    unawaited(navigator.pushNamed<void>('/settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('显示与语言'));
    await tester.tap(find.text('显示与语言'));
    await tester.pumpAndSettle();
  }
  return ProviderScope.containerOf(tester.element(find.byType(CcHelperApp)));
}

Future<void> _chooseTheme(WidgetTester tester, String label) async {
  await tester.tap(find.text('主题'));
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(of: find.byType(AlertDialog), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}

void _expectAppTheme(
  WidgetTester tester,
  AppThemeMode mode,
  Brightness brightness,
) {
  final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
  expect(app.themeMode, mode.themeMode);
  expect(app.theme!.brightness, Brightness.light);
  expect(app.darkTheme!.brightness, Brightness.dark);
  expect(
    Theme.of(tester.element(find.byType(SettingsPage))).brightness,
    brightness,
  );
  expect(tester.takeException(), isNull);
}

void _noop() {}

void main() {
  testWidgets('VoiceHoldSurface 未按下时 dispose 不注销未注册的全局路由', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: VoiceHoldSurface(
          onTap: _noop,
          onHold: _noop,
          onRelease: _noop,
          onCancel: _noop,
          child: SizedBox.shrink(),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  for (final mode in AppThemeMode.values) {
    testWidgets('主题弹层取消：保留 ${mode.name} 档且不写偏好', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final prefs = _PendingThemePrefs(mode);
      final container = await _pumpAppSettings(
        tester,
        prefs: prefs,
        initialMode: mode,
      );

      await tester.tap(find.text('主题'));
      await tester.pumpAndSettle();
      final dialog = find.byType(AlertDialog);
      for (final label in <String>['浅色', '深色', '跟随系统']) {
        expect(
          find.descendant(of: dialog, matching: find.text(label)),
          findsOneWidget,
        );
      }
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      expect(dialog, findsNothing);
      expect(container.read(appThemeModeProvider), mode);
      expect(prefs.getString(ThemePrefKeys.themeMode), mode.name);
      expect(prefs.writeCount, 0);
      expect(find.textContaining('主题已切到'), findsNothing);
      _expectAppTheme(
        tester,
        mode,
        mode == AppThemeMode.dark ? Brightness.dark : Brightness.light,
      );
    });
  }

  for (final failure in <Object>[
    StateError('主题偏好写入失败'),
    TimeoutException('主题偏好写入超时'),
  ]) {
    testWidgets('主题写入 ${failure.runtimeType}：界面保持新档且不崩溃', (tester) async {
      final prefs = _PendingThemePrefs(AppThemeMode.system);
      final container = await _pumpAppSettings(tester, prefs: prefs);

      await _chooseTheme(tester, '深色');
      expect(find.byType(AlertDialog), findsNothing);
      expect(container.read(appThemeModeProvider), AppThemeMode.dark);
      expect(prefs.writeCount, 1);
      expect(prefs.getString(ThemePrefKeys.themeMode), 'system');
      _expectAppTheme(tester, AppThemeMode.dark, Brightness.dark);

      // 运行期没有自动写入时限；等待超过冷启动时限也应保持已生效界面。
      await tester.pump(kThemeBootstrapTimeout + const Duration(seconds: 1));
      _expectAppTheme(tester, AppThemeMode.dark, Brightness.dark);
      prefs.write.completeError(failure);
      await tester.pumpAndSettle();

      expect(container.read(appThemeModeProvider), AppThemeMode.dark);
      expect(prefs.getString(ThemePrefKeys.themeMode), 'system');
      expect(find.text('深色'), findsOneWidget);
      expect(find.text('主题已切到深色。'), findsOneWidget);
      _expectAppTheme(tester, AppThemeMode.dark, Brightness.dark);

      await _chooseTheme(tester, '浅色');
      expect(container.read(appThemeModeProvider), AppThemeMode.light);
      expect(prefs.writeCount, 2);
      _expectAppTheme(tester, AppThemeMode.light, Brightness.light);
    });
  }

  testWidgets('设置页选档联动真实 MaterialApp，反馈紧贴主题行下方', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final prefs = MemoryThemePrefs();
    final container = await _pumpAppSettings(tester, prefs: prefs);
    final pageState = tester.state(find.byType(SettingsPage));
    _expectAppTheme(tester, AppThemeMode.system, Brightness.light);

    for (final entry in <AppThemeMode, String>{
      AppThemeMode.dark: '深色',
      AppThemeMode.light: '浅色',
      AppThemeMode.system: '跟随系统',
    }.entries) {
      await _chooseTheme(tester, entry.value);
      expect(container.read(appThemeModeProvider), entry.key);
      expect(prefs.getString(ThemePrefKeys.themeMode), entry.key.name);
      expect(tester.state(find.byType(SettingsPage)), same(pageState));
      _expectAppTheme(
        tester,
        entry.key,
        entry.key == AppThemeMode.dark ? Brightness.dark : Brightness.light,
      );
      final row = find.ancestor(
        of: find.text('主题'),
        matching: find.byType(SettingsRow),
      );
      final note = find.text('主题已切到${entry.value}。');
      expect(note, findsOneWidget);
      expect(_groupOf(tester, note), same(_groupOf(tester, row)));
      expect(
        tester.getRect(note).top,
        greaterThanOrEqualTo(tester.getRect(row).bottom),
      );
    }
  });

  testWidgets('三档切换并核对可用语言后，返回对话草稿仍在', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final prefs = MemoryThemePrefs();
    final container = await _pumpAppSettings(
      tester,
      prefs: prefs,
      initialMode: AppThemeMode.dark,
      openSettings: false,
    );

    await tester.enterText(find.byKey(const Key('chat-input')), '切换主题后还要继续写');
    await tester.pumpAndSettle();
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    unawaited(navigator.pushNamed<void>('/settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('显示与语言'));
    await tester.tap(find.text('显示与语言'));
    await tester.pumpAndSettle();

    for (final entry in <AppThemeMode, String>{
      AppThemeMode.system: '跟随系统',
      AppThemeMode.light: '浅色',
      AppThemeMode.dark: '深色',
    }.entries) {
      await _chooseTheme(tester, entry.value);
      expect(container.read(appThemeModeProvider), entry.key);
      expect(prefs.getString(ThemePrefKeys.themeMode), entry.key.name);
    }

    await tester.tap(find.text('界面语言'));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    expect(
      find.descendant(of: dialog, matching: find.text('中文')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.textContaining('English')),
      findsNothing,
    );
    await tester.tap(find.descendant(of: dialog, matching: find.text('取消')));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chat-input')), findsOneWidget);
    final editable = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const Key('chat-input')),
        matching: find.byType(EditableText),
      ),
    );
    expect(editable.controller.text, '切换主题后还要继续写');
  });

  testWidgets('跟随系统：平台亮度双向切换后渲染同步，档位与偏好保持 system', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final prefs = MemoryThemePrefs();
    final container = await _pumpAppSettings(
      tester,
      prefs: prefs,
      initialMode: AppThemeMode.dark,
    );
    await _chooseTheme(tester, '跟随系统');

    for (final brightness in <Brightness>[
      Brightness.light,
      Brightness.dark,
      Brightness.light,
    ]) {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      await tester.pumpAndSettle();
      expect(container.read(appThemeModeProvider), AppThemeMode.system);
      expect(prefs.getString(ThemePrefKeys.themeMode), 'system');
      expect(find.text('跟随系统'), findsOneWidget);
      _expectAppTheme(tester, AppThemeMode.system, brightness);
    }
  });

  for (final entry in <AppThemeMode, String>{
    AppThemeMode.dark: '深色',
    AppThemeMode.light: '浅色',
  }.entries) {
    testWidgets('显式 ${entry.key.name} 档：不随平台亮度双向切换', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final prefs = MemoryThemePrefs();
      final container = await _pumpAppSettings(tester, prefs: prefs);
      await _chooseTheme(tester, entry.value);

      for (final brightness in <Brightness>[
        Brightness.light,
        Brightness.dark,
        Brightness.light,
      ]) {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        await tester.pumpAndSettle();
        expect(container.read(appThemeModeProvider), entry.key);
        expect(prefs.getString(ThemePrefKeys.themeMode), entry.key.name);
        _expectAppTheme(
          tester,
          entry.key,
          entry.key == AppThemeMode.dark ? Brightness.dark : Brightness.light,
        );
      }
    });
  }

  testWidgets('主题行：值随档位联动；选中即生效并关闭对话框', (tester) async {
    // 高视口：八分组一次全渲染（默认 800×600 只露头两组）。
    tester.view.physicalSize = const Size(900, 3400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = MemoryThemePrefs();
    final session = await _buildSession(FakeRawStore());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          themePrefsProvider.overrideWith((ref) async => prefs),
        ],
        child: const MaterialApp(home: SettingsPage()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    // 主题行的值 = 当前档（默认跟随系统，AUX-AC-15）。
    expect(find.text('跟随系统'), findsOneWidget);

    await tester.tap(find.text('主题'));
    await tester.pumpAndSettle();
    expect(find.text('浅色'), findsOneWidget, reason: '三档单选已开');
    expect(find.text('深色'), findsOneWidget);

    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();

    // 选中即生效并关闭，无需再点「确定」（design-spec §3.3）。
    expect(find.text('浅色'), findsNothing, reason: '对话框已关闭');
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SettingsPage)),
    );
    expect(
      container.read(appThemeModeProvider),
      AppThemeMode.dark,
      reason: '选中即生效（AUX-AC-16）',
    );
    expect(
      prefs.getString(ThemePrefKeys.themeMode),
      'dark',
      reason: '档位落轻偏好独立键（重启保持，AUX-AC-18）',
    );
    expect(find.text('深色'), findsOneWidget, reason: '值行回显所选档');

    // 主题行的提示贴在**主题行所在组**（D-B3-05 同路径一并修）。
    const note = '主题已切到深色。';
    expect(find.text(note), findsOneWidget);
    expect(
      _groupOf(tester, find.text(note)),
      same(_groupOf(tester, find.text('主题'))),
      reason: '主题行的提示必须贴在主题行所在组，不落到别的组去',
    );
  });

  testWidgets('D-B3-05 回归：远组操作的提示贴在操作行下方（同一视口可见）', (tester) async {
    // 常规视口（不是「全都露出来」的大屏）→ 可见性断言才有意义。
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = MemoryThemePrefs();
    final session = await _buildSession(FakeRawStore());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          themePrefsProvider.overrideWith((ref) async => prefs),
        ],
        child: const MaterialApp(home: SettingsPage()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    // 「显示单位」在**瘦了么组**（离通知组很远）→ 老实现把提示落在通知组末尾。
    await _scrollRowIntoUpperArea(tester, find.text('显示单位'));
    final rowGroup = _groupOf(tester, find.text('显示单位'));
    final rowRect = tester.getRect(find.text('显示单位'));

    await tester.tap(find.text('显示单位'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('斤'));
    await tester.pumpAndSettle();

    const note = '显示单位已切换为斤（历史记录未重算）。';
    expect(find.text(note), findsOneWidget, reason: '操作后有事实提示');

    // ① 提示落在**操作行所在的组**（不是通知组末尾）。
    expect(
      _groupOf(tester, find.text(note)),
      same(rowGroup),
      reason: '跨组操作的提示必须贴在触发操作的那一行所在组（D-B3-05）',
    );
    expect(find.text('显示单位已切换为斤（历史记录未重算）。'), findsOneWidget);

    // ② 提示在**操作行下方**（紧邻，不是页面别处）。
    final noteRect = tester.getRect(find.text(note));
    expect(
      noteRect.top,
      greaterThanOrEqualTo(rowRect.bottom - 1),
      reason: '提示紧跟操作行',
    );

    // ③ 提示**在视口内可见**（不滚动）；边界取设置列表自己的 viewport，
    //    不以包含 AppBar / SafeArea 的整屏高度代替。
    final viewportRect = tester.getRect(find.byType(Scrollable).first);
    expect(noteRect.top, greaterThanOrEqualTo(viewportRect.top));
    expect(
      noteRect.bottom,
      lessThanOrEqualTo(viewportRect.bottom),
      reason: '提示必须在操作行所在视口内可见（D-B3-05）',
    );
  });
}
