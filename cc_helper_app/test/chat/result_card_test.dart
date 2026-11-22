// ============================================================================
// test/chat/result_card_test.dart —— 结果卡片组件（5 种卡片）
// ----------------------------------------------------------------------------
// 依据：docs/design/design-spec.md §2.3（结果卡解剖 + 三种变体）/ §2.5（确认流卡）
//       + requirements/agent-chat.md §5（CHAT-F06 五要素）
//       + requirements/agent-tools.md §9（TOOL-AC-01~25）
//
// 【覆盖】
//   · 结果卡：卡头（模块归属 + 状态胶囊）/ 摘要行 / 字段区 / 动作行；
//   · 失败态：失败胶囊 + 原因行 + 危险描边 + **无成功文案**；
//   · 查询卡：条目行 + 分页提示；
//   · 多候选卡：候选行可选 + 「确定」动作；
//   · 待确认卡：问句 + 范围 + 不可逆提示 + 同意 / 取消；
//   · kit 卡：结果 + 复制动作；
//   · 字段 >3 → 「展开全部字段」（CHAT-AC-18）。
// ============================================================================

import 'package:cc_helper_app/agent/cards.dart';
import 'package:cc_helper_app/chat/widgets/result_card.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 包一层主题。
Widget _themed(Widget child) {
  return MaterialApp(
    theme: buildTheme(AppTokens.light),
    home: Scaffold(body: child),
  );
}

void main() {
  testWidgets('结果卡：卡头 + 摘要 + 字段 + 动作（CHAT-AC-10）', (tester) async {
    final actions = <CardAction>[];
    await tester.pumpWidget(
      _themed(
        ResultCard(
          card: const CardPayload(
            kind: CardKind.result,
            module: CardModule.ledger,
            summary: '已记一笔支出 · ¥35.00',
            statusLabel: '成功',
            status: ToolStatus.ok,
            fields: <CardField>[
              CardField(label: '收支', value: '支出'),
              CardField(label: '分类', value: '餐饮'),
              CardField(label: '金额', value: '¥35.00', numeric: true),
            ],
            actions: <CardAction>[
              CardAction(id: 'view', label: '查看'),
              CardAction(id: 'edit', label: '修改'),
              CardAction(id: 'delete', label: '删除', destructive: true),
            ],
          ),
          onAction: actions.add,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('记账'), findsOneWidget, reason: '模块归属标记');
    expect(find.text('成功'), findsOneWidget, reason: '状态胶囊带文字（不只靠颜色）');
    expect(find.text('已记一笔支出 · ¥35.00'), findsOneWidget);
    expect(find.text('分类'), findsOneWidget);
    expect(find.text('餐饮'), findsOneWidget);
    expect(find.text('查看'), findsOneWidget);
    expect(find.text('修改'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);

    await tester.tap(find.byKey(const Key('card-action-view')));
    await tester.pumpAndSettle();
    expect(actions.single.id, 'view');
  });

  testWidgets('失败态：失败胶囊 + 原因行 + 无成功文案（TOOL-AC-24）', (tester) async {
    await tester.pumpWidget(
      _themed(
        const ResultCard(
          card: CardPayload(
            kind: CardKind.result,
            module: CardModule.ledger,
            summary: '这条没记上',
            statusLabel: '失败',
            status: ToolStatus.failed,
            failureReason: '写盘失败（数据没写进去，可以再试一次）',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('失败'), findsOneWidget);
    expect(find.textContaining('写盘失败'), findsOneWidget);
    expect(find.textContaining('已记一笔'), findsNothing, reason: '失败态无成功文案');
  });

  testWidgets('字段超过 3 行 → 展开全部字段（CHAT-AC-18）', (tester) async {
    await tester.pumpWidget(
      _themed(
        const ResultCard(
          card: CardPayload(
            kind: CardKind.result,
            module: CardModule.weight,
            summary: '已记一次体重',
            statusLabel: '成功',
            fields: <CardField>[
              CardField(label: '体重', value: '67.5 公斤'),
              CardField(label: '单位', value: '公斤'),
              CardField(label: '日期', value: '2026-11-22'),
              CardField(label: '备注', value: '早上空腹'),
              CardField(label: '来源', value: '键盘录入'),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('备注'), findsNothing, reason: '默认只显示 3 行');
    expect(find.text('展开全部字段'), findsOneWidget);
    await tester.tap(find.byKey(const Key('card-expand-fields')));
    await tester.pumpAndSettle();
    expect(find.text('备注'), findsOneWidget);
    expect(find.text('来源'), findsOneWidget);
  });

  testWidgets('查询卡：条目行 + 分页提示', (tester) async {
    await tester.pumpWidget(
      _themed(
        const ResultCard(
          card: CardPayload(
            kind: CardKind.query,
            module: CardModule.expiry,
            summary: '找到 2 件物品',
            statusLabel: '成功',
            rows: <CardRow>[
              CardRow(title: '牛奶', tag: '食品', value: '还剩 3 天'),
              CardRow(title: '酸奶', tag: '食品', value: '还剩 5 天'),
            ],
            pageHint: '还有更多，可以说「继续」看下一页。',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('找到 2 件物品'), findsOneWidget);
    expect(find.text('牛奶'), findsOneWidget);
    expect(find.text('还剩 3 天'), findsOneWidget);
    expect(find.textContaining('还有更多'), findsOneWidget);
  });

  testWidgets('多候选卡：候选行可点 + 有「确定」动作（TOOL-AC-01）', (tester) async {
    var selected = -1;
    await tester.pumpWidget(
      _themed(
        ResultCard(
          card: const CardPayload(
            kind: CardKind.candidates,
            module: CardModule.expiry,
            summary: '找到 3 件叫「牛奶」的物品',
            statusLabel: '待选择',
            status: ToolStatus.candidates,
            rows: <CardRow>[
              CardRow(title: '牛奶', tag: '食品', value: '还剩 3 天'),
              CardRow(title: '牛奶', tag: '日用', value: '还剩 9 天'),
              CardRow(title: '牛奶', tag: '其他', value: '还剩 20 天'),
            ],
            actions: <CardAction>[CardAction(id: 'candidates_confirm', label: '确定')],
          ),
          onSelectRow: (index) => selected = index,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('待选择'), findsOneWidget);
    expect(find.text('确定'), findsOneWidget);
    await tester.tap(find.byKey(const Key('card-row-1')));
    await tester.pumpAndSettle();
    expect(selected, 1);
  });

  testWidgets('待确认卡：问句 + 范围 + 不可逆提示 + 同意/取消（CHAT-AC-11）', (tester) async {
    final actions = <CardAction>[];
    await tester.pumpWidget(
      _themed(
        ResultCard(
          card: const CardPayload(
            kind: CardKind.confirm,
            module: CardModule.expiry,
            summary: '要删除「牛奶」这件物品吗？',
            statusLabel: '待确认',
            status: ToolStatus.confirmPending,
            confirm: ConfirmInfo(
              confirmationId: 'c1',
              question: '要删除「牛奶」这件物品吗？',
              scope: '删除后不再出现在任何统计和提醒里，其他物品不受影响。',
              irreversible: '此操作不可撤销。',
            ),
            actions: <CardAction>[
              CardAction(id: 'confirm_accept', label: '确认执行', destructive: true),
              CardAction(id: 'confirm_cancel', label: '取消'),
            ],
          ),
          onAction: actions.add,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('待确认'), findsOneWidget);
    expect(find.text('要删除「牛奶」这件物品吗？'), findsOneWidget);
    expect(find.textContaining('不再出现在任何统计'), findsOneWidget);
    expect(find.text('此操作不可撤销。'), findsOneWidget);
    expect(find.text('确认执行'), findsOneWidget);
    expect(find.text('取消'), findsOneWidget);

    await tester.tap(find.byKey(const Key('card-action-confirm_accept')));
    await tester.pumpAndSettle();
    expect(actions.single.id, 'confirm_accept');
  });

  testWidgets('kit 卡：结果 + 复制动作', (tester) async {
    final actions = <CardAction>[];
    await tester.pumpWidget(
      _themed(
        ResultCard(
          card: const CardPayload(
            kind: CardKind.kit,
            module: CardModule.kit,
            summary: 'BMI 22.5',
            statusLabel: '成功',
            fields: <CardField>[CardField(label: '结果', value: 'BMI 22.5')],
            actions: <CardAction>[CardAction(id: 'copy', label: '复制')],
          ),
          onAction: actions.add,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('小工具'), findsOneWidget);
    expect(find.text('BMI 22.5'), findsAtLeastNWidgets(1));
    await tester.tap(find.byKey(const Key('card-action-copy')));
    await tester.pumpAndSettle();
    expect(actions.single.id, 'copy');
  });
}
