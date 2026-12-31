// ============================================================================
// test/chat/confirm_cancel_action_test.dart —— 确认门「取消」按钮通道（D-B8-03）
// ----------------------------------------------------------------------------
// 依据：docs/testing/defects/D-B8-03-confirm-cancel-button-noop.md
//       + requirements/agent-chat.md §5（CHAT-F06 确认流）/ §7（CHAT-AC-11/12）
//       + requirements/agent-tools.md §9（TOOL-AC-01 破坏性操作的确认门）
//
// 【缺陷根因（一句话）】
//   `agent/card_helpers.dart` 的确认卡「取消」动作 **payload 为空** →
//   `chat_controller.dart` `case 'confirm_cancel'` 读 `payload['confirmationId']`
//   得**空串** → `_cancelConfirmation('')` 无单可消、卡片不迁移
//   → **点「取消」静默无效**（确认单悬着、卡片仍是「待确认」）。
//
// 【本文件覆盖（3 条）】
//   ① 构造层：`confirmCard()` 的「取消」动作**必须**带 confirmationId（根因直锁）；
//   ② widget 层：待确认卡点「取消」→ 卡片转「已取消」+ 确认单被消费 + **无数据变更**
//      （D-B8-03 / CHAT-AC-12 的**按钮通道**；文字「取消」意图路径不在此文件范围）；
//   ③ widget 层：待确认卡点「确认执行」→ 原工具**只执行一次**
//      （确认通道回归不回退 / CHAT-AC-11）。
//
// 【为什么既有逻辑测试没抓到】
//   规则 / 降级路径的**文字**「取消」意图（`_handleRuleMessage` ②）走的是另一条
//   通道（`_latestPending()` 取单）→ 逻辑测试（规则路径）假绿；
//   只有**按钮通道**（payload 取单）才会空 → 设备 UI 走查才暴露（D-B8-03）。
// ============================================================================

import 'package:cc_helper_app/agent/card_helpers.dart';
import 'package:cc_helper_app/agent/cards.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart'
    show expiryRepositoryProvider;
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mocks.dart';
import '../support/scripted_chat_models.dart';

/// 计数仓储：记 `remove` 调用次数（= 破坏性原工具**实际执行**的次数）。
///
/// 用「执行次数」而不是「列表长度」断言「只执行一次」——
/// 列表长度看不出「删了又加回来」这类假绿。
class _CountingExpiryRepository extends InMemoryExpiryRepository {
  /// 构造计数仓储。
  _CountingExpiryRepository({super.items});

  /// `remove` 被调用的次数。
  int removeCount = 0;

  @override
  Future<bool> remove(String id) {
    removeCount += 1;
    return super.remove(id);
  }
}

/// 脚本化 LLM：第 1 轮发删除工具调用（→ 确认门），第 2 轮给文字（收尾，**防脚本重放循环**）。
ScriptedLlmClient _scriptedLlm() {
  return ScriptedLlmClient(
    responses: <List<LlmEvent>>[
      toolCallEvents('c1', 'expiry.delete', <String, Object>{'id': 'E1'}),
      <LlmEvent>[const TextDelta('请确认'), const Done()],
    ],
  );
}

/// 工具层依赖包（内存仓储）。
ToolServices _services(_CountingExpiryRepository expiry) {
  return ToolServices(
    ledger: InMemoryLedgerRepository(),
    expiry: expiry,
    todo: InMemoryTodoRepository(),
    weight: InMemoryWeightRepository(),
    kit: const TransitionalKitService(),
  );
}

/// 造一条待删物品。
List<ExpiryRecord> _milkItems() {
  return <ExpiryRecord>[
    const ExpiryRecord(
      id: 'E1',
      name: '牛奶',
      categoryId: 'c_food',
      categoryName: '食品',
    ),
  ];
}

void main() {
  test('确认卡「取消」动作必须带 confirmationId（D-B8-03 · 根因直锁）', () {
    final card = confirmCard(
      module: CardModule.expiry,
      confirm: const ConfirmInfo(
        confirmationId: 'expiry.delete:E1',
        question: '要删除「牛奶」这件物品吗？',
        scope: '删除后不再出现在任何统计和提醒里，其他物品不受影响。',
        irreversible: '此操作不可撤销。',
      ),
    );

    final cancel = card.actions.firstWhere(
      (CardAction a) => a.id == 'confirm_cancel',
    );
    expect(
      cancel.payload['confirmationId'],
      'expiry.delete:E1',
      reason: 'payload 为空 → 控制器读不到确认单 id → 取消按钮静默无效',
    );
    final accept = card.actions.firstWhere(
      (CardAction a) => a.id == 'confirm_accept',
    );
    expect(
      accept.payload['confirmationId'],
      'expiry.delete:E1',
      reason: '两个动作的 payload 形状必须一致（同款写法）',
    );
  });

  testWidgets('待确认卡点「取消」→ 卡片转「已取消」+ 确认单被消费 + 无数据变更（D-B8-03 / CHAT-AC-12）', (
    tester,
  ) async {
    final llm = _scriptedLlm();
    final expiry = _CountingExpiryRepository(items: _milkItems());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          llmClientProvider.overrideWithValue(llm),
          scriptedChatModels,
          keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          toolServicesProvider.overrideWithValue(_services(expiry)),
          expiryRepositoryProvider.overrideWithValue(expiry),
        ],
        child: const CcHelperApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('chat-input')), '把牛奶删掉');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ChatPage)),
    );
    final registry = container.read(confirmationRegistryProvider);

    // ① 待确认卡 + 确认单已登记。
    expect(find.text('待确认'), findsOneWidget);
    expect(find.text('底部提示消失后不可撤销。'), findsOneWidget);
    expect(registry.pending.length, 1, reason: '确认门已登记一张待确认单');
    final confirmationId = registry.pending.single.confirmationId;

    // ② 根因直锁（运行时）：取消动作 payload 必须带确认单 id。
    final card = container
        .read(chatControllerProvider)
        .entries
        .where((ChatEntry entry) => entry.card != null)
        .single
        .card!;
    final cancelAction = card.actions.firstWhere(
      (CardAction a) => a.id == 'confirm_cancel',
    );
    expect(
      cancelAction.payload['confirmationId'],
      confirmationId,
      reason: '取消动作必须带确认单 id（修复前为空 → 点了没反应）',
    );

    // ③ 点「取消」→ 卡片**原地迁移**为「已取消」。
    await tester.ensureVisible(
      find.byKey(const Key('card-action-confirm_cancel')),
    );
    await tester.tap(find.byKey(const Key('card-action-confirm_cancel')));
    await tester.pumpAndSettle();

    expect(find.text('已取消'), findsOneWidget, reason: '取消后卡片状态转「已取消」');
    expect(find.text('待确认'), findsNothing, reason: '同一张卡原地迁移，不另发一条');
    expect(
      find.byKey(const Key('card-action-confirm_cancel')),
      findsNothing,
      reason: '已取消 → 动作行清空（不再能点）',
    );
    expect(find.text('底部提示消失后不可撤销。'), findsNothing, reason: '确认区随取消一并撤下');

    final cancelled = container
        .read(chatControllerProvider)
        .entries
        .where((ChatEntry entry) => entry.card != null)
        .single
        .card!;
    expect(cancelled.status, ToolStatus.cancelled);
    expect(cancelled.statusLabel, '已取消');
    expect(cancelled.confirm, isNull, reason: '确认信息随取消撤下');

    // ④ 确认单被消费。
    expect(registry.byId(confirmationId), isNull, reason: '取消后确认单被消费');

    // ⑤ 无任何数据变更（删除没执行）。
    expect(expiry.removeCount, 0, reason: '取消不执行原工具');
    expect((await expiry.list()).length, 1, reason: '未决 / 取消期间物品保持原样');
    final log = await container.read(toolExecutorProvider).activity!.list();
    expect(log.first['status'], ToolStatus.cancelled.name);
    expect(log.first['confirmed'], isFalse);
  });

  testWidgets('待确认卡点「确认执行」→ 原工具只执行一次（确认通道回归不回退 / CHAT-AC-11）', (tester) async {
    final llm = _scriptedLlm();
    final expiry = _CountingExpiryRepository(items: _milkItems());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          llmClientProvider.overrideWithValue(llm),
          scriptedChatModels,
          keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          toolServicesProvider.overrideWithValue(_services(expiry)),
          expiryRepositoryProvider.overrideWithValue(expiry),
        ],
        child: const CcHelperApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('chat-input')), '把牛奶删掉');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ChatPage)),
    );
    final registry = container.read(confirmationRegistryProvider);
    expect(find.text('待确认'), findsOneWidget);
    expect(registry.pending.length, 1);
    final confirmationId = registry.pending.single.confirmationId;
    expect(expiry.removeCount, 0, reason: '未同意前不执行');

    // 点「确认执行」→ 原地迁移为结果卡 + 原工具执行**一次**。
    await tester.ensureVisible(
      find.byKey(const Key('card-action-confirm_accept')),
    );
    await tester.tap(find.byKey(const Key('card-action-confirm_accept')));
    await tester.pumpAndSettle();

    expect(find.text('已删除一件物品 · 牛奶'), findsOneWidget);
    expect(find.text('待确认'), findsNothing, reason: '确认卡原地迁移，不另发一条');
    expect(expiry.removeCount, 1, reason: '确认后原工具**只执行一次**');
    expect((await expiry.list()).length, 0, reason: '确认后才删');
    expect(registry.byId(confirmationId), isNull, reason: '确认单被消费');
    final log = await container.read(toolExecutorProvider).activity!.list();
    expect(log.first['status'], ToolStatus.ok.name);
    expect(log.first['confirmed'], isTrue);
  });
}
