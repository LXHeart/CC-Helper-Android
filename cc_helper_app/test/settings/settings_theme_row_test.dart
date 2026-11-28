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
//   · D-B3-05 回归：**远组**操作（瘦了么组「显示单位」）后的提示
//     ① 在操作行所在组、② 在操作行下方、③ 视口内可见（不滚动）。
// ============================================================================

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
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

void main() {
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

    // 选中即生效并关闭（无「确定/取消」；design-spec §3.3）。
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

    // ③ 提示**在视口内可见**（不滚动）。
    final viewportHeight =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    expect(noteRect.top, greaterThanOrEqualTo(0));
    expect(
      noteRect.bottom,
      lessThanOrEqualTo(viewportHeight),
      reason: '提示必须在操作行所在视口内可见（D-B3-05）',
    );
  });
}
