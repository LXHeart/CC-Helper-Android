import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/chat/starter_scenarios.dart';
import 'package:cc_helper_app/core_logic/rule/chat_rule_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('three offline examples parse and save complete records', () async {
    final scenarios = starterScenarios(
      fullConversation: false,
      today: DateTime(2026, 12, 5),
    );
    final ledger = InMemoryLedgerRepository();
    final expiry = InMemoryExpiryRepository();
    final weight = InMemoryWeightRepository();
    final executor = ToolExecutor(
      registry: buildDefaultToolRegistry(),
      ledger: ExecutionLedger(),
    );
    final services = ToolServices(
      ledger: ledger,
      expiry: expiry,
      weight: weight,
      todo: InMemoryTodoRepository(),
      kit: const TransitionalKitService(),
    );
    expect(scenarios, hasLength(3));
    for (final scenario in scenarios) {
      final outcome = const ChatRuleEngine(todayIso: '2026-12-05')
          .respond(scenario.draft);
      expect(outcome, isA<RuleToolCall>(), reason: scenario.draft);
      final parsed = (outcome as RuleToolCall).result;
      final result = await executor.execute(
        ToolInvocation(
          toolId: parsed.toolId,
          args: parsed.args,
          ctx: ToolContext(services: services, today: '2026-12-05'),
          scope: ExecutionScope.message(scenario.id),
        ),
      );
      expect(result.status, ToolStatus.ok, reason: scenario.draft);
    }
    final expense = (await ledger.list()).single;
    expect(expense.amountCents, 3500);
    expect(expense.categoryName, '餐饮');
    expect(expense.dateKey, '2026-12-05');
    expect((await weight.list()).single.grams, 67500);
    final milk = (await expiry.list()).single;
    expect(milk.name, '牛奶');
    expect(milk.productionDate, '2026-12-05');
    expect(milk.shelfLifeValue, 7);
    expect(milk.shelfLifeUnit, 'd');
  });

  test('model mode offers a todo; offline mode offers only local writes', () {
    final today = DateTime(2027, 1, 2);
    final online = starterScenarios(fullConversation: true, today: today);
    final offline = starterScenarios(fullConversation: false, today: today);
    expect(online.map((s) => s.id), <String>['ledger', 'todo', 'expiry']);
    expect(offline.map((s) => s.id), <String>['ledger', 'weight', 'expiry']);
    expect(offline.last.draft, '牛奶生产日期2027年1月2日保质期7天');
  });
}
