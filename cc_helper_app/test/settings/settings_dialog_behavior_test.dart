import 'package:cc_helper_app/settings/settings_widgets.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('共享单选对话框返回所选项并把焦点还给触发入口', (tester) async {
    final entryFocus = FocusNode(debugLabel: 'choice-entry');
    addTearDown(entryFocus.dispose);
    String? result;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(AppTokens.light),
        darkTheme: buildTheme(AppTokens.dark),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                focusNode: entryFocus,
                onPressed: () async {
                  result = await showSettingsChoice<String>(
                    context,
                    title: '主题',
                    options: const <String>['light', 'dark'],
                    selected: 'light',
                    labelOf: (option) => option == 'dark' ? '深色' : '浅色',
                  );
                },
                child: const Text('打开主题选项'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    entryFocus.requestFocus();
    await tester.pump();
    expect(entryFocus.hasFocus, isTrue);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, '打开主题选项'))
          .autofocus,
      isFalse,
      reason: '调用入口不是隐式自动抢焦点的选择项',
    );

    await tester.tap(find.text('打开主题选项'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();

    expect(result, 'dark', reason: '单选返回值仍绑定用户选中的选项');
    expect(find.byType(AlertDialog), findsNothing);
    expect(entryFocus.hasFocus, isTrue, reason: '选择后焦点还给触发入口');
  });

  Future<({FocusNode entryFocus, bool? Function() result})> pumpStrongConfirm(
    WidgetTester tester, {
    required Key confirmButtonKey,
    bool enableEscapeShortcut = false,
  }) async {
    final entryFocus = FocusNode(debugLabel: 'confirm-entry');
    addTearDown(entryFocus.dispose);
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        shortcuts: enableEscapeShortcut ? WidgetsApp.defaultShortcuts : null,
        theme: buildTheme(AppTokens.light),
        darkTheme: buildTheme(AppTokens.dark),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                focusNode: entryFocus,
                onPressed: () async {
                  result = await showStrongConfirm(
                    context,
                    title: '确认清空吗？',
                    scopeLines: const <String>['会清空明确指定的数据。', '此操作不可撤销。'],
                    confirmLabel: '清空测试数据',
                    confirmButtonKey: confirmButtonKey,
                  );
                },
                child: const Text('打开强确认'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    entryFocus.requestFocus();
    await tester.pump();
    await tester.tap(find.text('打开强确认'));
    await tester.pumpAndSettle();
    return (entryFocus: entryFocus, result: () => result);
  }

  testWidgets('共享强确认打开先聚焦取消；危险执行不自动聚焦，Tab 顺序与读屏顺序一致', (tester) async {
    final semanticsHandle = tester.ensureSemantics();
    const confirmKey = Key('confirm-test-button');
    final state = await pumpStrongConfirm(tester, confirmButtonKey: confirmKey);
    final cancel = tester.widget<TextButton>(
      find.byKey(const Key('strong-confirm-cancel')),
    );
    final confirm = tester.widget<OutlinedButton>(find.byKey(confirmKey));
    expect(tester.binding.focusManager.primaryFocus, cancel.focusNode);
    expect(cancel.focusNode!.hasPrimaryFocus, isTrue);
    expect(confirm.autofocus, isFalse);
    expect(confirm.focusNode?.hasFocus ?? false, isFalse);

    expect(
      tester.semantics.simulatedAccessibilityTraversal(),
      containsAllInOrder(<Matcher>[
        isSemantics(label: '取消'),
        isSemantics(label: '清空测试数据'),
      ]),
      reason: '读屏顺序从取消开始，再到危险执行',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(confirm.focusNode?.hasPrimaryFocus, isTrue, reason: 'Tab 从取消移向执行');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    await tester.pump();
    expect(
      cancel.focusNode!.hasPrimaryFocus,
      isTrue,
      reason: 'Shift+Tab 从执行返回取消',
    );

    await tester.tap(find.widgetWithText(OutlinedButton, '清空测试数据'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(state.result(), isTrue, reason: '明确确认仍返回 true');
    expect(state.entryFocus.hasFocus, isTrue, reason: '确认后焦点还给触发入口');
    semanticsHandle.dispose();
  });

  testWidgets('Escape 关闭强确认作为取消，焦点归还入口且不确认', (tester) async {
    final state = await pumpStrongConfirm(
      tester,
      confirmButtonKey: const Key('escape-confirm-button'),
      enableEscapeShortcut: true,
    );
    final beforePrimaryFocus = tester.binding.focusManager.primaryFocus;
    final cancelButton = tester.widget<TextButton>(
      find.byKey(const Key('strong-confirm-cancel')),
    );
    cancelButton.focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(state.result(), isFalse, reason: 'Escape 返回 false');
    expect(beforePrimaryFocus, isNot(state.entryFocus));
    expect(state.entryFocus.hasFocus, isTrue, reason: 'Escape 后焦点还给触发入口');
  });

  testWidgets('点击遮罩关闭强确认作为取消，焦点归还入口且不确认', (tester) async {
    final state = await pumpStrongConfirm(
      tester,
      confirmButtonKey: const Key('barrier-confirm-button'),
    );
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(state.result(), isFalse, reason: '点击遮罩关闭强确认返回 false');
    expect(state.entryFocus.hasFocus, isTrue, reason: '点遮罩关闭后焦点还给触发入口');
  });

  testWidgets('Android 系统返回（handlePopRoute）关闭强确认作为取消，焦点归还入口且不确认', (tester) async {
    final state = await pumpStrongConfirm(
      tester,
      confirmButtonKey: const Key('poproute-confirm-button'),
    );
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(state.result(), isFalse, reason: '系统返回关闭强确认返回 false');
    expect(state.entryFocus.hasFocus, isTrue, reason: '系统返回后焦点还给触发入口');
  });

  testWidgets('连续点危险执行只关闭并返回一次，不连带弹出底层页面', (tester) async {
    var completed = 0;
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  result = await showStrongConfirm(
                    context,
                    title: '确认清空吗？',
                    scopeLines: const <String>['会清空明确指定的数据。'],
                    confirmLabel: '清空测试数据',
                  );
                  completed += 1;
                },
                child: const Text('进入确认'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('进入确认'));
    await tester.pumpAndSettle();

    final confirm = find.widgetWithText(OutlinedButton, '清空测试数据');
    final button = tester.widget<OutlinedButton>(confirm);
    button.onPressed!();
    button.onPressed!();
    await tester.pumpAndSettle();

    expect(result, isTrue);
    expect(completed, 1);
    expect(find.text('进入确认'), findsOneWidget, reason: '底层入口页仍在，没有多弹一次');
  });
}
