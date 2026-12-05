// ============================================================================
// test/widgets/round_icon_button_test.dart —— 40px 圆形卡底钮（sh1）契约
// ----------------------------------------------------------------------------
// 钉住真源 §7 / AD-046：视觉 40 / 热区 44、底 card、投影 sh1、无边框、
// 语义标签必达；禁用态内容走 faint 且不响应点击。
// ============================================================================

import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/widgets/line_icons.dart';
import 'package:cc_helper_app/widgets/round_icon_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child) => MaterialApp(
  theme: buildTheme(AppTokens.light),
  home: Scaffold(body: Center(child: child)),
);

/// LineIcon 外层那个 40 视觉容器。
Container _visualContainer(WidgetTester tester) =>
    tester.firstWidget<Container>(
      find.ancestor(
        of: find.byType(LineIcon),
        matching: find.byType(Container),
      ),
    );

void main() {
  testWidgets('视觉 40 / 热区 44；底 card、sh1 投影、无边框', (tester) async {
    await tester.pumpWidget(
      _host(
        RoundIconButton(icon: 'back', semanticLabel: '返回', onPressed: () {}),
      ),
    );

    final Size hit = tester.getSize(find.byType(InkWell));
    expect(hit.width, 44, reason: '热区 ≥44（O-2 口径）');
    expect(hit.height, 44);

    final Container visual = _visualContainer(tester);
    expect(visual.constraints?.maxWidth, 40, reason: '视觉 40');
    expect(visual.constraints?.maxHeight, 40);
    final BoxDecoration decoration = visual.decoration! as BoxDecoration;
    final tokens = AppTokens.light;
    expect(decoration.color, tokens.color('card'));
    expect(decoration.shape, BoxShape.circle);
    expect(decoration.border, isNull, reason: 'C 卡底圆钮无边框');
    expect(decoration.boxShadow, tokens.shadow('sh1'), reason: '唯一带投影常驻控件');
  });

  testWidgets('默认图标 back 22px；点击回调触发；语义标签在场', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    addTearDown(semantics.dispose);
    var taps = 0;
    await tester.pumpWidget(
      _host(
        RoundIconButton(
          icon: 'back',
          semanticLabel: '返回',
          onPressed: () => taps += 1,
        ),
      ),
    );
    final LineIcon line = tester.widget<LineIcon>(find.byType(LineIcon));
    expect(line.name, 'back');
    expect(line.size, 22, reason: '与原型 .backbtn 的 ic(back,22) 一致');

    await tester.tap(find.byType(InkWell));
    expect(taps, 1);

    expect(find.bySemanticsLabel('返回'), findsOneWidget, reason: '按钮无文字，语义标签必达');
  });

  testWidgets('禁用态：不响应点击，内容走置灰图形通道 faint', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      _host(RoundIconButton(icon: 'refresh', semanticLabel: '刷新')),
    );
    await tester.tap(find.byType(InkWell));
    expect(taps, 0, reason: 'onPressed 为 null 即禁用');

    final LineIcon line = tester.widget<LineIcon>(find.byType(LineIcon));
    expect(line.color, AppTokens.light.color('faint'));
  });

  testWidgets('child 槽位盖过 icon（供徽章 / 多元素内容）', (tester) async {
    await tester.pumpWidget(
      _host(
        RoundIconButton(
          icon: 'back',
          semanticLabel: '占位',
          onPressed: () {},
          child: const SizedBox(key: ValueKey<String>('custom'), width: 8),
        ),
      ),
    );
    expect(find.byType(LineIcon), findsNothing);
    expect(find.byKey(const ValueKey<String>('custom')), findsOneWidget);
  });
}
