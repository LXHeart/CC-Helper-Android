import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/theme/theme_preferences.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/widgets/line_icons.dart';
import 'package:flutter/services.dart';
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
  for (final brightness in Brightness.values) {
    testWidgets('B 设置页布局遵循 ${brightness.name} 令牌并保持行文案可见', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      setDB(null);
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final tokens = AppTokens.of(brightness);
      final session = await _buildSession();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(session),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
            themePrefsProvider.overrideWith((ref) async => MemoryThemePrefs()),
          ],
          child: MaterialApp(
            theme: buildTheme(AppTokens.light),
            darkTheme: buildTheme(AppTokens.dark),
            themeMode: brightness == Brightness.dark
                ? ThemeMode.dark
                : ThemeMode.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: const SettingsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        Theme.of(tester.element(find.byType(SettingsPage))).brightness,
        brightness,
      );
      final pageTitle = tester.widget<Text>(find.text('设置'));
      expect(pageTitle.style!.fontSize, AppFontScale.h1.size);
      expect(pageTitle.style!.fontWeight, AppFontScale.h1.weight);
      expect(pageTitle.style!.fontFamily, isNot('serif'));
      expect(pageTitle.style!.fontFamilyFallback, AppFontScale.sansStack);

      await tester.scrollUntilVisible(
        find.text('AI 服务'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      final groupTitle = tester.widget<Text>(find.text('智能助手'));
      expect(groupTitle.style!.fontSize, AppFontScale.bodySmall.size);
      expect(groupTitle.style!.fontWeight, FontWeight.w600);
      expect(groupTitle.style!.color, tokens.color('sub'));
      final card = tester.widget<Container>(
        find.byKey(const ValueKey<String>('settings-group-card-智能助手')),
      );
      final decoration = card.decoration! as BoxDecoration;
      expect(decoration.color, tokens.color('card'));
      expect(
        decoration.border,
        isNull,
        reason: '分组卡为无外框 surface 色阶卡（r-xl=22px）',
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('settings-group-card-智能助手')),
          matching: find.text('智能助手'),
        ),
        findsOneWidget,
        reason: '方向 C 组标题弱化为卡内首行（原型 .grp 无外置标题）',
      );

      final title = tester.widget<Text>(find.text('AI 服务'));
      expect(title.style!.fontSize, AppFontScale.rowTitle.size);
      expect(title.style!.fontWeight, FontWeight.w500);
      expect(title.style!.color, tokens.color('text'));
      expect(title.style!.fontFamilyFallback, AppFontScale.sansStack);
      final description = tester.widget<Text>(find.text('配置 MiniMax，开启 AI 对话'));
      expect(description.style!.fontSize, AppFontScale.bodySmall.size);
      expect(description.style!.color, tokens.color('sub'));
      final value = tester.widget<Text>(find.text('未配置'));
      expect(value.style!.fontSize, 15);
      expect(
        value.style!.color,
        tokens.color('sub'),
        reason: '方向 C 设置行右值用 15px 次文字色（原型 .row .rv）',
      );
      final chevron = tester.widget<LineIcon>(
        find
            .byWidgetPredicate(
              (widget) => widget is LineIcon && widget.name == 'chev',
            )
            .first,
      );
      expect(chevron.size, 18);
      expect(
        chevron.color,
        tokens.color('faint'),
        reason: '方向 C chevron 用 faint',
      );
      final row = find.ancestor(
        of: find.text('AI 服务'),
        matching: find.byType(SettingsRow),
      );
      expect(
        tester.getSize(row).height,
        greaterThanOrEqualTo(58),
        reason: '方向 C 设置行最小高 58dp',
      );
      expect(tester.takeException(), isNull, reason: '320dp 与 2.0 倍字号首屏不溢出');

      final scrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('待办到期提醒'),
        120,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      final reminderDescription = find.text('关闭后不再推送待办提醒；重新开启后按当时计划再排');
      expect(reminderDescription, findsOneWidget);
      final reminderSwitch = find.descendant(
        of: find.ancestor(
          of: find.text('待办到期提醒'),
          matching: find.byType(SettingsRow),
        ),
        matching: find.byType(Switch),
      );
      final control = tester.widget<Switch>(reminderSwitch);
      final outline =
          control.trackOutlineColor ??
          SwitchTheme.of(tester.element(reminderSwitch)).trackOutlineColor;
      for (final states in <Set<WidgetState>>[
        <WidgetState>{},
        <WidgetState>{WidgetState.selected},
      ]) {
        expect(
          outline!.resolve(states),
          Colors.transparent,
          reason: '设置开关开态与关态均继承方向 C 的无描边主题',
        );
      }
      expect(tester.getRect(reminderDescription).right, lessThanOrEqualTo(320));
      expect(tester.getRect(reminderDescription).left, greaterThanOrEqualTo(0));
      expect(tester.takeException(), isNull, reason: '通知组 320dp 与 2.0 倍字号不溢出');
    });

    testWidgets('B 强确认在 ${brightness.name} 窄屏大字号下可滚动且取消先于执行', (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      setDB(null);
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final session = await _buildSession();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(session),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
            themePrefsProvider.overrideWith((ref) async => MemoryThemePrefs()),
          ],
          child: MaterialApp(
            theme: buildTheme(AppTokens.light),
            darkTheme: buildTheme(AppTokens.dark),
            themeMode: brightness == Brightness.dark
                ? ThemeMode.dark
                : ThemeMode.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: const SettingsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final clearAllRow = find.ancestor(
        of: find.text('清空全部数据'),
        matching: find.byType(SettingsRow),
      );
      // ⚠️ P1-5：设置页新增「跨域联动」组后整页更长，「清空全部数据」行在
      //   2.0 倍字号下落到 50 步 × 140px = 7000px 滚动预算之外 → 预算放宽到
      //   100 步；断言的仍是「可滚动 + 取消先于执行」，不放宽断言本身。
      await tester.scrollUntilVisible(
        clearAllRow,
        140,
        maxScrolls: 100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(clearAllRow);
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        find.text(
          '会被清掉：物品、记账、待办、体重记录、笔记、习惯（含全部打卡）、日程、睡眠、预算与订阅、个人记忆、联动记录、模型密钥、临时状态与附件缓存文件。',
        ),
        findsOneWidget,
      );
      final cancel = tester.getRect(find.widgetWithText(TextButton, '取消'));
      final confirm = tester.getRect(
        find.widgetWithText(OutlinedButton, '清空全部数据'),
      );
      expect(cancel.top, lessThan(confirm.top), reason: '窄屏大字号按钮顺序为取消后执行');
      expect(cancel.left, greaterThanOrEqualTo(0));
      expect(cancel.right, lessThanOrEqualTo(320));
      expect(cancel.width, greaterThanOrEqualTo(44));
      expect(cancel.height, greaterThanOrEqualTo(44));
      expect(confirm.left, greaterThanOrEqualTo(0));
      expect(confirm.right, lessThanOrEqualTo(320));
      expect(confirm.width, greaterThanOrEqualTo(120));
      expect(confirm.height, greaterThanOrEqualTo(50));
      final cancelButton = tester.widget<TextButton>(
        find.byKey(const Key('strong-confirm-cancel')),
      );
      final confirmButton = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, '清空全部数据'),
      );
      expect(tester.binding.focusManager.primaryFocus, cancelButton.focusNode);
      expect(cancelButton.focusNode!.hasPrimaryFocus, isTrue);
      expect(confirmButton.autofocus, isFalse);
      expect(confirmButton.focusNode?.hasFocus ?? false, isFalse);
      expect(
        tester.semantics.simulatedAccessibilityTraversal(),
        containsAllInOrder(<Matcher>[
          isSemantics(label: '取消'),
          isSemantics(label: '清空全部数据'),
        ]),
        reason: '读屏顺序从取消开始，再到危险执行',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(confirmButton.focusNode?.hasPrimaryFocus, isTrue);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.pump();
      expect(cancelButton.focusNode!.hasPrimaryFocus, isTrue);
      await tester.tap(find.widgetWithText(TextButton, '取消'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.takeException(), isNull, reason: '取消路径关闭对话框且不崩溃');
      semanticsHandle.dispose();
    });
  }

  testWidgets('标准手机宽度下 SettingsRow 右侧控件与值+箭头贴右对齐（不落到中线）', (tester) async {
    tester.view.physicalSize = const Size(392, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sp4),
            child: SettingsGroup(
              title: '显示',
              children: <Widget>[
                SettingsRow(
                  key: const Key('align-switch-row'),
                  title: '今日简报',
                  description: '每个自然日的首次进入给一份本地汇总',
                  trailing: Switch(value: true, onChanged: (_) {}),
                ),
                SettingsRow(
                  key: const Key('align-value-row'),
                  title: '主题',
                  description: '跟随系统时随系统深浅色自动切换',
                  valueText: '跟随系统',
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final switchRowRect = tester.getRect(
      find.byKey(const Key('align-switch-row')),
    );
    final switchRect = tester.getRect(find.byType(Switch));
    expect(
      switchRowRect.right - switchRect.right,
      lessThanOrEqualTo(AppSpacing.sp4 + 4),
      reason: 'Switch 应贴近设置行右内边距而非停在中线',
    );

    final valueRowRect = tester.getRect(
      find.byKey(const Key('align-value-row')),
    );
    final chevronRect = tester.getRect(
      find.byWidgetPredicate(
        (widget) => widget is LineIcon && widget.name == 'chev',
      ),
    );
    expect(
      valueRowRect.right - chevronRect.right,
      lessThanOrEqualTo(AppSpacing.sp4 + 4),
      reason: '右侧值与箭头应贴近设置行右内边距而非停在中线',
    );
  });
}
