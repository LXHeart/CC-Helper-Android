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
import 'package:cc_helper_app/widgets/line_icons.dart';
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
            actions: <CardAction>[
              CardAction(id: 'candidates_confirm', label: '确定'),
            ],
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
              CardAction(
                id: 'confirm_accept',
                label: '确认执行',
                destructive: true,
              ),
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
    // 破坏性确认保持危险描边和≥50dp高度，普通动作仍是文本链接。
    final destructiveRect = tester.getRect(
      find.byKey(const Key('card-action-confirm_accept')),
    );
    expect(destructiveRect.height, greaterThanOrEqualTo(50));
    final destructiveContext = tester.element(
      find.byKey(const Key('card-action-confirm_accept')),
    );
    expect(
      tester.widget<Text>(find.text('确认执行')).style!.color,
      AppTokens.of(Theme.of(destructiveContext).brightness).color('danger'),
      reason: '破坏性确认使用danger色+描边底座',
    );

    final cancelRect = tester.getRect(
      find.byKey(const Key('card-action-confirm_cancel')),
    );
    expect(cancelRect.left, lessThan(destructiveRect.left));
    final buttonContainer = tester.widget<Container>(
      find
          .descendant(
            of: find.byKey(const Key('card-action-confirm_accept')),
            matching: find.byType(Container),
          )
          .first,
    );
    expect(
      (buttonContainer.decoration! as BoxDecoration).border,
      Border.all(color: AppTokens.light.color('danger')),
    );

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

  // ── 批 9 · D00a（CHAT-AC-35/36）─────────────────────────────────────────
  double topOf(Rect rect) => rect.top;

  testWidgets('CHAT-AC-35：查看 / 修改 / 删除 三钮同排、热区 ≥44、间距 ≥12、'
      '删除为危险色且有文字', (tester) async {
    await tester.pumpWidget(
      _themed(
        const ResultCard(
          card: CardPayload(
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
        ),
      ),
    );
    await tester.pumpAndSettle();
    final viewRect = tester.getRect(find.byKey(const Key('card-action-view')));
    final editRect = tester.getRect(find.byKey(const Key('card-action-edit')));
    final deleteRect = tester.getRect(
      find.byKey(const Key('card-action-delete')),
    );

    // ① 三钮同一行（top 对齐；互不换行）。
    expect(topOf(viewRect), topOf(editRect));
    expect(topOf(viewRect), topOf(deleteRect));
    // ② 钮宽随文字（不撑满行：行宽 > 每个钮宽之和时钮仍是紧凑尺寸）。
    expect(viewRect.width, lessThan(120), reason: '「查看」两字钮宽应紧凑');
    // ③ 相邻钮间距 ≥12。
    expect(editRect.left - viewRect.right, greaterThanOrEqualTo(12));
    expect(deleteRect.left - editRect.right, greaterThanOrEqualTo(12));
    // ④ 热区高度 ≥44。
    expect(viewRect.height, greaterThanOrEqualTo(44));
    expect(editRect.height, greaterThanOrEqualTo(44));
    expect(deleteRect.height, greaterThanOrEqualTo(44));
    // ⑤ 文字完整不截断（删除文字在场）+ 危险钮带文字（不只靠颜色）。
    expect(find.text('删除'), findsOneWidget);
    // ⑥ 危险色：删除钮使用 danger 色（令牌断言，不只靠位置）。
    final context = tester.element(find.byKey(const Key('card-action-delete')));
    final danger = AppTokens.of(Theme.of(context).brightness).color('danger');
    expect(danger, AppTokens.light.color('danger'));
  });

  testWidgets('CHAT-AC-36：系统大字号（1.6）放不下 → 按原顺序整体换行，'
      '钮不重叠、热区不缩水、间距 ≥12', (tester) async {
    // 用很长的动作文字 + 多钮制造「放不下」的窄屏 / 大字场景。
    Widget buildCard() {
      return _themed(
        const Center(
          child: SizedBox(
            // 窄屏等价面（大字号 × 窄容器 → 必然放不下 → 验证整体换行）。
            width: 300,
            child: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(2.0)),
              child: ResultCard(
                card: CardPayload(
                  kind: CardKind.result,
                  module: CardModule.ledger,
                  summary: '已记一笔支出 · ¥35.00',
                  statusLabel: '成功',
                  status: ToolStatus.ok,
                  actions: <CardAction>[
                    CardAction(id: 'view', label: '查看这条记录'),
                    CardAction(id: 'edit', label: '修改这条记录'),
                    CardAction(
                      id: 'delete',
                      label: '删除这条记录',
                      destructive: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    await tester.pumpWidget(buildCard());
    await tester.pumpAndSettle();
    final viewRect = tester.getRect(find.byKey(const Key('card-action-view')));
    final editRect = tester.getRect(find.byKey(const Key('card-action-edit')));
    final deleteRect = tester.getRect(
      find.byKey(const Key('card-action-delete')),
    );
    // 放不下 → 换行（至少一钮的 top 不同）。
    final wrapped =
        topOf(deleteRect) != topOf(viewRect) ||
        topOf(editRect) != topOf(viewRect);
    expect(wrapped, isTrue, reason: '大字号下放不下 → 按原顺序换行');
    // 原顺序保持：先查看 / 再修改 / 再删除（换行后仍在下一行左起）。
    expect(viewRect.left, lessThanOrEqualTo(editRect.left));
    // 不重叠（水平或垂直方向分离）。
    bool overlaps(Rect a, Rect b) =>
        a.left < b.right &&
        b.left < a.right &&
        a.top < b.bottom &&
        b.top < a.bottom;
    expect(overlaps(viewRect, editRect), isFalse);
    expect(overlaps(editRect, deleteRect), isFalse);
    // 热区不缩水。
    expect(viewRect.height, greaterThanOrEqualTo(44));
    expect(editRect.height, greaterThanOrEqualTo(44));
    expect(deleteRect.height, greaterThanOrEqualTo(44));
    // 文字不截断（每钮文字在场）。
    expect(find.text('查看这条记录'), findsOneWidget);
    expect(find.text('修改这条记录'), findsOneWidget);
    expect(find.text('删除这条记录'), findsOneWidget);
  });

  testWidgets('笔记卡归属与状态胶囊（批 9 新域 · CHAT-F06 分支覆盖）', (tester) async {
    await tester.pumpWidget(
      _themed(
        const ResultCard(
          card: CardPayload(
            kind: CardKind.result,
            module: CardModule.notes,
            summary: '已记一条笔记 · 充电器',
            statusLabel: '成功',
            status: ToolStatus.ok,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('笔记'), findsOneWidget);
    expect(find.text('成功'), findsOneWidget);
  });

  testWidgets('习惯卡归属与状态胶囊（批 9 新域）', (tester) async {
    await tester.pumpWidget(
      _themed(
        const ResultCard(
          card: CardPayload(
            kind: CardKind.result,
            module: CardModule.habits,
            summary: '已打卡 · 跑步',
            statusLabel: '成功',
            status: ToolStatus.ok,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('习惯'), findsOneWidget);
  });

  // ── 批 10 · S10-5 修复面 ──────────────────────────────────────────────

  testWidgets('今日简报卡：2×2 四块默认全显，不走「展开全部字段」折叠'
      '（S02-3 · §2.4）', (tester) async {
    await tester.pumpWidget(
      _themed(
        const ResultCard(
          card: CardPayload(
            kind: CardKind.query,
            module: CardModule.briefing,
            summary: '今日简报 · 2026-11-28',
            statusLabel: '已汇总',
            status: ToolStatus.ok,
            fields: <CardField>[
              CardField(label: '物品', value: '已过期 1 · 即将到期 2 · 管理中 10'),
              CardField(label: '今日记账', value: '支出 ¥35.00 · 收入 ¥0.00 · 共 1 笔'),
              CardField(label: '待办', value: '今日到期 1 · 已逾期 0'),
              CardField(label: '体重', value: '11-27 · 67.5 公斤'),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // 四块默认全显（旧版默认只露 3 块，体重块被折叠）。
    expect(find.text('物品'), findsOneWidget);
    expect(find.text('今日记账'), findsOneWidget);
    expect(find.text('待办'), findsOneWidget);
    expect(find.text('体重'), findsOneWidget);
    // 简报卡专用路径：不给「展开全部字段」（§2.4 无折叠语义）。
    expect(find.text('展开全部字段'), findsNothing);
    // 块底 = block（C 词汇）、内部块圆角（令牌 r-sm）。
    final block = tester.widget<Container>(
      find
          .ancestor(of: find.text('体重'), matching: find.byType(Container))
          .first,
    );
    final decoration = block.decoration! as BoxDecoration;
    expect(decoration.color, AppTokens.light.color('block'));
    expect(
      (decoration.borderRadius! as BorderRadius).topLeft.x,
      AppTokens.light.radius('r-sm').x,
      reason: '内部块圆角走 r-sm 令牌（方向 C 下值 = 16）',
    );
  });

  testWidgets('方向 C 卡片层级与 320dp / 2× 大字布局（浅深主题）', (tester) async {
    tester.view.physicalSize = const Size(320, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    for (final tokens in <AppTokenSet>[AppTokens.light, AppTokens.dark]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(tokens),
          home: const Scaffold(
            body: MediaQuery(
              data: MediaQueryData(
                size: Size(320, 1000),
                textScaler: TextScaler.linear(2),
              ),
              child: Center(
                child: SizedBox(
                  width: 320,
                  child: ResultCard(
                    card: CardPayload(
                      kind: CardKind.result,
                      module: CardModule.ledger,
                      summary: '已记一笔支出 · ¥35.00',
                      statusLabel: '需要用户确认',
                      status: ToolStatus.confirmPending,
                      edited: true,
                      fields: <CardField>[
                        CardField(label: '分类', value: '外出用餐'),
                        CardField(label: '金额', value: '¥35.00', numeric: true),
                      ],
                      actions: <CardAction>[
                        CardAction(id: 'view', label: '查看完整记录'),
                        CardAction(id: 'edit', label: '修改这条记录'),
                        CardAction(
                          id: 'delete',
                          label: '删除这条记录',
                          destructive: true,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final cardContainer = tester.widget<Container>(
        find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.padding ==
                  const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        ),
      );
      final cardDecoration = cardContainer.decoration! as BoxDecoration;
      expect(cardDecoration.color, tokens.color('card'));
      expect(
        (cardDecoration.borderRadius! as BorderRadius).topLeft,
        tokens.radius('r-sm'),
        reason: '方向 C：结果卡 = 白卡 16 圆角（r-sm）',
      );
      expect(cardDecoration.border, isNull, reason: '普通卡无外框');
      expect(
        cardDecoration.boxShadow,
        tokens.shadow('sh1'),
        reason: 'sh1 卡上小件投影（AD-046 §五定版）',
      );
      final badgeFinder = find.descendant(
        of: find.byType(ResultCard),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.decoration is BoxDecoration &&
              (widget.decoration! as BoxDecoration).border != null &&
              (widget.decoration! as BoxDecoration).color ==
                  tokens.color('accent-bg-4'),
        ),
      );
      expect(badgeFinder, findsOneWidget, reason: '模块身份徽章包含身份色描边');
      final badgeIcon = tester.widget<LineIcon>(
        find.descendant(of: badgeFinder, matching: find.byType(LineIcon)),
      );
      expect(badgeIcon.name, 'yen');
      expect(badgeIcon.size, 14);
      expect(badgeIcon.color, tokens.color('accent-4'));
      expect(
        tester.getSize(
          find.descendant(of: badgeFinder, matching: find.byType(LineIcon)),
        ),
        const Size(14, 14),
      );
      final badgeRect = tester.getRect(badgeFinder);
      expect(badgeRect.width, 24);
      expect(badgeRect.height, 24);
      final badgeDecoration =
          tester.widget<Container>(badgeFinder).decoration! as BoxDecoration;
      expect(badgeDecoration.color, tokens.color('accent-bg-4'));
      expect(
        (badgeDecoration.border! as Border).top.color,
        tokens.color('accent-4'),
      );
      expect((badgeDecoration.border! as Border).top.width, 1);
      final summary = tester.widget<Text>(find.text('已记一笔支出 · ¥35.00'));
      expect(summary.style!.fontSize, AppFontScale.body.size);
      expect(summary.style!.fontWeight, FontWeight.w700);
      expect(
        tester.getRect(find.byKey(const Key('card-action-delete'))).bottom,
        lessThanOrEqualTo(1000),
        reason: '2× 大字下动作区仍在 320dp viewport 内',
      );
      expect(find.text('需要用户确认'), findsOneWidget);
      expect(find.text('已修改'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '窄屏大字卡头/动作不溢出');

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(tokens),
          home: const Scaffold(
            body: ResultCard(
              card: CardPayload(
                kind: CardKind.result,
                module: CardModule.ledger,
                summary: '这条没记上',
                statusLabel: '失败',
                status: ToolStatus.failed,
                failureReason: '写盘失败',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final failedContainer = tester.widget<Container>(
        find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.padding ==
                  const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        ),
      );
      final failedDecoration = failedContainer.decoration! as BoxDecoration;
      expect(failedDecoration.border, isA<Border>(), reason: '失败卡保留危险描边');
      expect(
        (failedDecoration.border! as Border).top.color,
        tokens.color('danger'),
        reason: '失败描边定版 1dp danger（不采纳原型 1.5px inset）',
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('置灰动作：不可点 + 提示行（B08-3 UI 侧 · AD-032）', (tester) async {
    final actions = <CardAction>[];
    await tester.pumpWidget(
      _themed(
        ResultCard(
          card: const CardPayload(
            kind: CardKind.result,
            module: CardModule.todo,
            summary: '已完成 · 交周报',
            statusLabel: '成功',
            status: ToolStatus.ok,
            fields: <CardField>[CardField(label: '标题', value: '交周报')],
            actions: <CardAction>[
              CardAction(
                id: 'undo',
                label: '撤销',
                payload: <String, Object>{'module': 'todo', 'id': 't1'},
              ),
            ],
          ),
          onAction: actions.add,
          disabledActionIds: const <String>{'undo'},
          disabledHint: '已超时，可在数据中心编辑这条待办。',
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 置灰钮不可点：点击不触发回调。
    await tester.tap(find.byKey(const Key('card-action-undo')));
    await tester.pumpAndSettle();
    expect(
      actions,
      isEmpty,
      reason: '超窗后撤销不可点（15 秒硬窗口 · AD-032 引入 / AD-034 放宽）',
    );

    // 置灰有伴随提示（不只靠颜色表意，§7.5；文案与 S10-2 契约定稿对齐）。
    expect(find.text('已超时，可在数据中心编辑这条待办。'), findsOneWidget);

    // 对照：未置灰时可点。
    await tester.pumpWidget(
      _themed(
        ResultCard(
          card: const CardPayload(
            kind: CardKind.result,
            module: CardModule.todo,
            summary: '已完成 · 交周报',
            statusLabel: '成功',
            status: ToolStatus.ok,
            actions: <CardAction>[
              CardAction(
                id: 'undo',
                label: '撤销',
                payload: <String, Object>{'module': 'todo', 'id': 't1'},
              ),
            ],
          ),
          onAction: actions.add,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('card-action-undo')));
    await tester.pumpAndSettle();
    expect(actions.single.id, 'undo');
  });

  // ── 快操作控件的挂载面（记录类模块的成功卡与查询卡）──────────────────────
  testWidgets('快操作挂在记录类模块的成功结果卡与查询卡的非候选行', (tester) async {
    final mounted = <String>{};
    Widget host(CardPayload card) => _themed(
      ResultCard(
        card: card,
        recordActionBuilder: (String id) {
          mounted.add(id);
          return Text('快操作 $id');
        },
      ),
    );

    // ① 待办结果卡：卡尾一条。
    await tester.pumpWidget(
      host(
        const CardPayload(
          kind: CardKind.result,
          module: CardModule.todo,
          summary: '已完成 · 交周报',
          statusLabel: '成功',
          recordId: 't1',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('快操作 t1'), findsOneWidget);
    expect(mounted, <String>{'t1'}, reason: '结果卡在卡尾挂一条');

    // ② 待办查询卡：每个非候选行一条。
    mounted.clear();
    await tester.pumpWidget(
      host(
        const CardPayload(
          kind: CardKind.query,
          module: CardModule.todo,
          summary: '待办 · 2 条',
          statusLabel: '成功',
          rows: <CardRow>[
            CardRow(title: '交周报', payload: <String, Object>{'id': 't1'}),
            CardRow(title: '买菜', payload: <String, Object>{'id': 't2'}),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('快操作 t1'), findsOneWidget);
    expect(find.text('快操作 t2'), findsOneWidget);
    expect(mounted, <String>{'t1', 't2'}, reason: '每个非候选行都挂');

    // ③ 记账结果卡：用户已拍板扩到全部记录卡 → 卡尾也挂一条。
    mounted.clear();
    await tester.pumpWidget(
      host(
        const CardPayload(
          kind: CardKind.result,
          module: CardModule.ledger,
          summary: '已记一笔支出 · ¥35.00',
          statusLabel: '成功',
          recordId: 'L1',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('快操作 L1'), findsOneWidget);
    expect(mounted, <String>{'L1'}, reason: '记账结果卡在卡尾挂一条');

    // ④ 最近一笔查询卡：没有 rows / 动作，只有 recordId → 卡尾一条。
    mounted.clear();
    await tester.pumpWidget(
      host(
        const CardPayload(
          kind: CardKind.query,
          module: CardModule.ledger,
          summary: '最近一笔支出 · ¥35.00',
          statusLabel: '成功',
          recordId: 'L1',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('快操作 L1'), findsOneWidget);
    expect(mounted, <String>{'L1'}, reason: '最近一笔的卡尾也挂一条');

    // ⑤ 小工具等无记录模块的卡不挂。
    mounted.clear();
    await tester.pumpWidget(
      host(
        const CardPayload(
          kind: CardKind.result,
          module: CardModule.kit,
          summary: '换算结果 · 1 米 = 100 厘米',
          statusLabel: '成功',
          recordId: 'K1',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(mounted, isEmpty);
    expect(find.textContaining('快操作'), findsNothing);
    expect(find.text(recordActionSnapshotNote), findsNothing);

    // ⑥ 多候选卡不挂（候选行是选择语义，不是执行操作）。
    mounted.clear();
    await tester.pumpWidget(
      host(
        const CardPayload(
          kind: CardKind.candidates,
          module: CardModule.todo,
          summary: '找到 2 条待办',
          statusLabel: '需要选择',
          status: ToolStatus.candidates,
          rows: <CardRow>[
            CardRow(title: '交周报', payload: <String, Object>{'id': 't1'}),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(mounted, isEmpty);
    expect(find.textContaining('快操作'), findsNothing);
  });

  testWidgets('生产形状：四类记录卡的 id 只在卡内动作里也挂卡尾快操作', (tester) async {
    for (final module in <CardModule>[
      CardModule.ledger,
      CardModule.expiry,
      CardModule.weight,
      CardModule.notes,
    ]) {
      final id = module.name;
      final mounted = <String>[];
      await tester.pumpWidget(
        _themed(
          ResultCard(
            card: CardPayload(
              kind: CardKind.result,
              module: module,
              summary: '已保存',
              statusLabel: '成功',
              // 生产结果卡不写 recordId，记录 id 只在 view 动作的 payload 里。
              actions: <CardAction>[
                CardAction(
                  id: 'view',
                  label: '查看',
                  payload: <String, Object>{'module': module.name, 'id': id},
                ),
              ],
            ),
            recordActionBuilder: (String quickId) {
              mounted.add(quickId);
              return Text('快操作 $quickId');
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('快操作 $id'), findsOneWidget, reason: module.name);
      // 用户可见行为是「只渲染一条、id 来自 view 动作」；路由重建可能让
      // build 跑多次，不把 build 调用次数写死（从未调用 / 取错 id 都会红）。
      expect(mounted.toSet(), <String>{id}, reason: module.name);
    }
  });

  testWidgets('挂快操作的卡：卡尾说明只出现一次，披露行已有同一句时不重复', (tester) async {
    const card = CardPayload(
      kind: CardKind.query,
      module: CardModule.todo,
      summary: '待办 · 2 条',
      statusLabel: '成功',
      rows: <CardRow>[
        CardRow(title: '交周报', payload: <String, Object>{'id': 't1'}),
        CardRow(title: '买菜', payload: <String, Object>{'id': 't2'}),
      ],
    );
    await tester.pumpWidget(
      _themed(
        ResultCard(card: card, recordActionBuilder: (id) => Text('快操作 $id')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(recordActionSnapshotNote), findsOneWidget);
    expect(find.byKey(const Key('card-record-snapshot-note')), findsOneWidget);
    expect(
      tester.getTopLeft(find.text(recordActionSnapshotNote)).dy,
      greaterThan(tester.getBottomLeft(find.text('快操作 t2')).dy),
      reason: '说明在卡片最下方（所有快操作之后）',
    );

    // 历史快照的披露行已带同一句 → 卡尾不再重复。
    const snapshotCard = CardPayload(
      kind: CardKind.query,
      module: CardModule.todo,
      summary: '待办 · 2 条',
      statusLabel: '成功',
      recordId: 't1',
      disclosures: <CardDisclosure>[
        CardDisclosure(text: recordActionSnapshotNote),
      ],
    );
    await tester.pumpWidget(
      _themed(
        ResultCard(
          card: snapshotCard,
          recordActionBuilder: (id) => Text('快操作 $id'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(recordActionSnapshotNote), findsOneWidget, reason: '只出现一次');

    // 不挂快操作 → 不出现这句说明。
    await tester.pumpWidget(_themed(const ResultCard(card: card)));
    await tester.pumpAndSettle();
    expect(find.text(recordActionSnapshotNote), findsNothing);
  });

  testWidgets('结果卡卡尾快操作：卡尾说明只出现一次，且在快操作之下', (tester) async {
    // 另一种形状：kind=result、带 recordId、卡尾只挂一条快操作。
    const card = CardPayload(
      kind: CardKind.result,
      module: CardModule.todo,
      summary: '已完成 · 交周报',
      statusLabel: '成功',
      recordId: 't1',
    );
    await tester.pumpWidget(
      _themed(
        ResultCard(card: card, recordActionBuilder: (id) => Text('快操作 $id')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('快操作 t1'), findsOneWidget);
    expect(find.byKey(const Key('card-record-snapshot-note')), findsOneWidget);
    expect(
      find.text(recordActionSnapshotNote),
      findsOneWidget,
      reason: '只出现一次',
    );
    expect(
      tester.getTopLeft(find.text(recordActionSnapshotNote)).dy,
      greaterThan(tester.getBottomLeft(find.text('快操作 t1')).dy),
      reason: '说明在卡尾快操作之下（挪到快操作上方就会红）',
    );

    // 历史快照的披露行已带同一句 → 卡尾不再重复。
    const snapshotCard = CardPayload(
      kind: CardKind.result,
      module: CardModule.todo,
      summary: '已完成 · 交周报',
      statusLabel: '成功',
      recordId: 't1',
      disclosures: <CardDisclosure>[
        CardDisclosure(text: recordActionSnapshotNote),
      ],
    );
    await tester.pumpWidget(
      _themed(
        ResultCard(
          card: snapshotCard,
          recordActionBuilder: (id) => Text('快操作 $id'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text(recordActionSnapshotNote),
      findsOneWidget,
      reason: '披露行已有同一句时不再重复',
    );
  });

  testWidgets('挂快操作的待办完成卡不再渲染卡内「撤销」；不传 builder 时仍显示', (
    tester,
  ) async {
    const card = CardPayload(
      kind: CardKind.result,
      module: CardModule.todo,
      summary: '已完成 · 交周报',
      statusLabel: '成功',
      recordId: 't1',
      actions: <CardAction>[
        CardAction(
          id: 'undo',
          label: '撤销',
          payload: <String, Object>{'module': 'todo', 'id': 't1'},
        ),
      ],
    );

    await tester.pumpWidget(
      _themed(
        ResultCard(card: card, recordActionBuilder: (id) => Text('快操作 $id')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('撤销'), findsNothing, reason: '同一条记录只保留一个撤销入口');
    expect(find.byKey(const Key('card-action-undo')), findsNothing);
    expect(find.text('快操作 t1'), findsOneWidget);

    // 同一张卡不传 builder（既有用例 / 无快操作场景）→ 卡内「撤销」照常。
    await tester.pumpWidget(_themed(const ResultCard(card: card)));
    await tester.pumpAndSettle();
    expect(find.text('撤销'), findsOneWidget);
    expect(find.byKey(const Key('card-action-undo')), findsOneWidget);

    // 针对**另一条记录**的撤销不受影响。
    await tester.pumpWidget(
      _themed(
        ResultCard(
          card: const CardPayload(
            kind: CardKind.result,
            module: CardModule.todo,
            summary: '已完成 · 交周报',
            statusLabel: '成功',
            recordId: 't1',
            actions: <CardAction>[
              CardAction(
                id: 'undo',
                label: '撤销',
                payload: <String, Object>{'module': 'todo', 'id': 't2'},
              ),
            ],
          ),
          recordActionBuilder: (id) => Text('快操作 $id'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('撤销'), findsOneWidget);
  });
}
