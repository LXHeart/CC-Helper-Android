import 'package:cc_helper_app/agent/cards.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/starter_scenarios.dart';
import 'package:cc_helper_app/chat/widgets/degradation_banner.dart';
import 'package:cc_helper_app/chat/widgets/result_card.dart';
import 'package:cc_helper_app/chat/widgets/starter_scenarios.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/widgets/line_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(AppTokenSet tokens, Widget child, {double scale = 1}) =>
    MaterialApp(
      theme: buildTheme(tokens),
      home: Scaffold(
        body: SingleChildScrollView(
          child: SizedBox(
            width: 320,
            child: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: child,
            ),
          ),
        ),
      ),
    );

void main() {
  for (final tokens in [AppTokens.light, AppTokens.dark]) {
    final name = tokens == AppTokens.light ? '浅色' : '深色';
    testWidgets('$name：小工具使用松绿线性徽章，次动作/披露/禁用说明可读', (tester) async {
      await tester.pumpWidget(
        _host(
          tokens,
          const ResultCard(
            card: CardPayload(
              kind: CardKind.kit,
              module: CardModule.kit,
              summary: '计算结果',
              statusLabel: '成功',
              edited: true,
              disclosures: [CardDisclosure(text: '仅供参考')],
              actions: [
                CardAction(id: 'view', label: '查看'),
                CardAction(id: 'edit', label: '修改'),
                CardAction(id: 'undo', label: '撤销'),
              ],
            ),
            disabledActionIds: {'undo'},
            disabledHint: '已超时，请查看详情',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final badge = tester.widget<LineIcon>(
        find.byWidgetPredicate((w) => w is LineIcon && w.name == 'widgets'),
      );
      final pine = tokens.id == 'light' ? PineTokens.light : PineTokens.dark;
      expect(badge.color, pine.color('green'));
      expect(
        tester.widget<Text>(find.text('查看')).style!.color,
        pine.color('blue-d'),
      );
      expect(
        tester.widget<Text>(find.text('修改')).style!.color,
        pine.color('sub'),
      );
      expect(
        tester.widget<Text>(find.text('修改')).style!.fontWeight,
        FontWeight.w500,
      );
      expect(
        tester.widget<Text>(find.text('仅供参考')).style!.color,
        pine.color('sub'),
      );
      expect(
        tester.widget<Text>(find.text('已超时，请查看详情')).style!.color,
        pine.color('sub'),
      );
      expect(
        tester.widget<Text>(find.text('已修改')).style!.color,
        pine.color('text-2'),
      );
      expect(
        tester.widget<InkWell>(find.byKey(const Key('card-action-undo'))).onTap,
        isNull,
      );
    });

    testWidgets('$name：例句卡使用曜石灵岛圆角与字阶；横幅16圆角强正文', (tester) async {
      await tester.pumpWidget(
        _host(
          tokens,
          Column(
            children: [
              StarterScenarios(
                scenarios: const [StarterScenario('one', '记一笔花销', '记一笔午餐 35')],
                onSelected: (_) {},
              ),
              const DegradationBanner(availability: AgentAvailability.offline),
            ],
          ),
        ),
      );
      final title = tester.widget<Text>(find.text('记一笔花销'));
      expect(title.style!.fontSize, AppFontScale.action.size);
      expect(title.style!.fontWeight, AppFontScale.action.weight);
      expect(
        tester.widget<Text>(find.text('选一个例句，改成自己的内容再发送。')).textAlign,
        TextAlign.center,
      );
      final shell = tester.widget<Container>(
        find
            .ancestor(
              of: find.byKey(const Key('starter-one')),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(
        (shell.decoration! as BoxDecoration).borderRadius,
        BorderRadius.all(tokens.radius('r-scenario')),
      );
      final banner = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(DegradationBanner),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(
        (banner.decoration! as BoxDecoration).borderRadius,
        BorderRadius.all(tokens.radius('r-sm')),
      );
      final text = tester.widget<Text>(find.textContaining('连接不上服务').first);
      expect(text.style!.color, tokens.color('text-2'));
    });
  }

  testWidgets('320dp与2倍字号：确认取消先于执行，长执行对象完整换行且payload保持', (tester) async {
    final actions = <CardAction>[];
    const label = '删除这条有很长名称的测试物品';
    await tester.pumpWidget(
      _host(
        AppTokens.light,
        ResultCard(
          card: const CardPayload(
            kind: CardKind.confirm,
            module: CardModule.expiry,
            summary: '',
            statusLabel: '待确认',
            status: ToolStatus.confirmPending,
            confirm: ConfirmInfo(
              confirmationId: 'stable-id',
              question: '删除吗？',
              scope: '仅此一条',
              irreversible: '不可撤销',
            ),
            actions: [
              CardAction(
                id: 'confirm_accept',
                label: label,
                destructive: true,
                payload: {'confirmationId': 'stable-id'},
              ),
              CardAction(
                id: 'confirm_cancel',
                label: '取消',
                payload: {'confirmationId': 'stable-id'},
              ),
            ],
          ),
          onAction: actions.add,
        ),
        scale: 2,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final cancel = tester.getRect(
      find.byKey(const Key('card-action-confirm_cancel')),
    );
    final accept = tester.getRect(
      find.byKey(const Key('card-action-confirm_accept')),
    );
    expect(cancel.top, lessThan(accept.top));
    expect(accept.height, greaterThanOrEqualTo(50));
    expect(accept.right, lessThanOrEqualTo(320));
    expect(tester.widget<Text>(find.text(label)).maxLines, isNull);
    await tester.tap(find.byKey(const Key('card-action-confirm_accept')));
    expect(actions.single.payload, {'confirmationId': 'stable-id'});
  });
}
