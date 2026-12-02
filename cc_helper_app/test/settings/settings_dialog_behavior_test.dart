import 'package:cc_helper_app/settings/settings_widgets.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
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

  testWidgets('共享强确认保留取消 / 确认返回值与触发焦点', (tester) async {
    final entryFocus = FocusNode(debugLabel: 'confirm-entry');
    addTearDown(entryFocus.dispose);
    bool? result;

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
                  result = await showStrongConfirm(
                    context,
                    title: '确认清空吗？',
                    scopeLines: const <String>['会清空明确指定的数据。', '此操作不可撤销。'],
                    confirmLabel: '清空测试数据',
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
    expect(entryFocus.hasFocus, isTrue);
    await tester.tap(find.text('打开强确认'));
    await tester.pumpAndSettle();
    expect(find.text('此操作不可撤销。'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(result, isFalse, reason: '取消路径仍返回 false');
    expect(entryFocus.hasFocus, isTrue, reason: '取消后焦点还给触发入口');

    await tester.tap(find.text('打开强确认'));
    await tester.pumpAndSettle();
    expect(find.text('此操作不可撤销。'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, '清空测试数据'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(result, isTrue, reason: '明确确认仍返回 true');
    expect(entryFocus.hasFocus, isTrue, reason: '确认后焦点还给触发入口');
  });
}
