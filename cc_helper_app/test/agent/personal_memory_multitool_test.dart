import 'dart:async';

import 'package:cc_helper_app/agent/date_utils.dart' show todayIso;

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mocks.dart';
import '../support/scripted_chat_models.dart';

/// Hold the first real executor call so the user can revoke memory between
/// two tools in the same model response. The ledger's normal writes still run.
class _DelayedLedger extends InMemoryLedgerRepository {
  final started = Completer<void>();
  final release = Completer<void>();
  int attempts = 0;

  @override
  Future<LedgerRecord> add(LedgerRecord record) async {
    attempts += 1;
    if (attempts == 1) {
      started.complete();
      await release.future;
    }
    return super.add(record);
  }
}

Future<void> _settle(ProviderContainer container) async {
  for (var attempt = 0; attempt < 200; attempt += 1) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    if (!container.read(chatControllerProvider).processing) return;
  }
  fail('The multi-tool turn did not settle');
}

void main() {
  for (final revoke in <bool>[true, false]) {
    test(
      revoke
          ? 'revocation between tools preserves the first write and stops the second'
          : 'unchanged memory allows both tools and the model continuation',
      () async {
        final llm = ScriptedLlmClient(
          responses: <List<LlmEvent>>[
            <LlmEvent>[
              ...toolCallEvents('first', 'ledger.add', <String, Object>{
                'amount': 35.0,
                'category': '餐饮',
                'direction': 'out',
                'date': todayIso(),
              }).where((event) => event is! Done),
              ...toolCallEvents('second', 'ledger.add', <String, Object>{
                'amount': 6.0,
                'category': '交通',
                'direction': 'out',
                'date': todayIso(),
              }),
            ],
            const <LlmEvent>[TextDelta('记好了'), Done()],
          ],
        );
        final ledger = _DelayedLedger();
        final container = ProviderContainer(
          overrides: [
            llmClientProvider.overrideWithValue(llm),
            scriptedChatModels,
            keyStoreProvider.overrideWithValue(FakeKeyStore('test-only')),
            toolServicesProvider.overrideWithValue(
              ToolServices(
                ledger: ledger,
                expiry: InMemoryExpiryRepository(),
                todo: InMemoryTodoRepository(),
                weight: InMemoryWeightRepository(),
                kit: const TransitionalKitService(),
              ),
            ),
          ],
        );
        addTearDown(() {
          if (!ledger.release.isCompleted) ledger.release.complete();
          container.dispose();
        });
        final session = container.read(storageSessionProvider);
        await session.load();
        final store = session.service.personalMemoryStore;
        await store.save(title: '回复偏好', content: '简短回复', enabled: true);
        final memory = (await store.readEnabled()).single;

        container
            .read(chatControllerProvider.notifier)
            .send('记一笔午餐 35，再记一笔打车 6');
        await ledger.started.future.timeout(const Duration(seconds: 4));
        expect(
          llm.requests.single.messages.any(
            (item) => item.personalMemoryContext,
          ),
          isTrue,
        );
        if (revoke) await store.setEnabled(memory, false);
        ledger.release.complete();
        await _settle(container);

        final records = await ledger.list();
        expect(ledger.attempts, revoke ? 1 : 2);
        expect(
          records.map((record) => record.amountCents),
          revoke ? <int>[3500] : <int>[3500, 600],
        );
        expect(llm.callCount, revoke ? 1 : 2);
        final entries = container.read(chatControllerProvider).entries;
        expect(
          entries.where((entry) => entry.card?.summary == '已记一笔支出 · ¥35.00'),
          hasLength(1),
          reason: 'The already-started write remains visible and is not undone',
        );
        expect(entries.any((entry) => entry.text.contains('后续处理已停止')), revoke);
      },
    );
  }
}
