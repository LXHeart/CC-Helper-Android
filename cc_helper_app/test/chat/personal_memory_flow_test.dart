import 'dart:convert';

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/ai/dio_llm_client.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/memory/personal_memory_store.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';
import '../support/mocks.dart';
import '../support/scripted_chat_models.dart';
import 'notes_sentinel_test.dart' show CapturingSseAdapter, sseText, settle;

Future<StorageSession> sessionFor(FakeRawStore raw) async {
  final queue = SerialWriteQueue();
  final session = StorageSession(
    StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw, queue: queue),
      queue: queue,
    ),
  );
  await session.load();
  return session;
}

ProviderContainer harness(StorageSession session, LlmClient client) =>
    ProviderContainer(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        llmClientProvider.overrideWithValue(client),
        scriptedChatModels,
        keyStoreProvider.overrideWithValue(FakeKeyStore('test-only')),
      ],
    );

Future<void> seed(PersonalMemoryStore store, {bool enabled = true}) =>
    store.save(title: '鞋码', content: '42-MEMORY-SENTINEL', enabled: enabled);

void main() {
  test('real request body respects opt-in, relevance and cold-start history revocation', () async {
    final raw = FakeRawStore();
    final session = await sessionFor(raw);
    final store = session.service.personalMemoryStore;
    await seed(store);
    await store.save(title: '饮食偏好', content: 'FOOD-SENTINEL', enabled: true);
    await store.save(title: '鞋款', content: 'LOCAL-SENTINEL');
    final adapter = CapturingSseAdapter(<List<int>?>[
      sseText('你保存的鞋码是42-MEMORY-SENTINEL'),
      sseText('收到'),
    ]);
    final client = DioLlmClient(
      keyProvider: () => 'test-only',
      dio: Dio()..httpClientAdapter = adapter,
    );
    final first = harness(session, client);
    final controller = first.read(chatControllerProvider.notifier);
    controller.send('我的鞋码是多少');
    await settle();
    expect(adapter.bodies.length, 1);
    final body = adapter.bodyJson(0);
    expect(body, contains('42-MEMORY-SENTINEL'));
    expect(body, isNot(contains('FOOD-SENTINEL')));
    expect(body, isNot(contains('LOCAL-SENTINEL')));
    expect(body, isNot(contains('personalMemorySnapshot')));
    final history = await first.read(chatHistoryProvider).loadOlder();
    expect(history.entries.where((e) => e.memoryDerived).length, 1);
    await store.forget(
      (await store.readEnabled()).firstWhere((e) => e.title == '鞋码'),
    );
    first.dispose();

    final second = harness(await sessionFor(raw), client);
    addTearDown(second.dispose);
    await second.read(chatControllerProvider.notifier).initHistory();
    expect(
      second
          .read(chatControllerProvider)
          .entries
          .any((e) => e.text.contains('42-MEMORY-SENTINEL')),
      isTrue,
    );
    second.read(chatControllerProvider.notifier).send('我的鞋码是多少');
    await settle();
    expect(adapter.bodies.length, 2);
    expect(adapter.bodyJson(1), isNot(contains('42-MEMORY-SENTINEL')));
    expect(adapter.bodyJson(1), contains('以当前允许使用的记忆为准'));
  });

  test('cached failed request reads current memory before retry', () async {
    final session = await sessionFor(FakeRawStore());
    final store = session.service.personalMemoryStore;
    await seed(store);
    final adapter = CapturingSseAdapter(<List<int>?>[null, sseText('收到')]);
    final container = harness(
      session,
      DioLlmClient(
        keyProvider: () => 'test-only',
        dio: Dio()..httpClientAdapter = adapter,
      ),
    );
    addTearDown(container.dispose);
    final controller = container.read(chatControllerProvider.notifier);
    controller.send('我的鞋码是多少');
    await settle();
    expect(adapter.bodyJson(0), contains('42-MEMORY-SENTINEL'));
    await store.setEnabled((await store.readEnabled()).single, false);
    final id = container
        .read(chatControllerProvider)
        .entries
        .firstWhere((e) => e.role == ChatRole.user)
        .id;
    controller.retry(id);
    await settle();
    expect(adapter.bodies.length, 2);
    expect(adapter.bodyJson(1), isNot(contains('42-MEMORY-SENTINEL')));
  });

  test(
    'revocation during a model turn prevents stale tool execution',
    () async {
      final session = await sessionFor(FakeRawStore());
      await seed(session.service.personalMemoryStore);
      final llm = ScriptedLlmClient(autoClose: false);
      final container = harness(session, llm);
      addTearDown(container.dispose);
      final controller = container.read(chatControllerProvider.notifier);
      controller.send('按我的鞋码新增一个买鞋待办');
      await settle();
      expect(llm.callCount, 1);
      await session.service.personalMemoryStore.forget(
        (await session.service.personalMemoryStore.readEnabled()).single,
      );
      for (final event in toolCallEvents('t1', 'todo.add', <String, Object>{
        'title': '买42码鞋',
      })) {
        llm.controllers.single.add(event);
      }
      await settle();
      expect(await container.read(toolServicesProvider).todo.list(), isEmpty);
      expect(llm.callCount, 1);
      expect(
        container
            .read(chatControllerProvider)
            .entries
            .any((e) => e.text.contains('后续处理已停止')),
        isTrue,
      );
    },
  );

  test(
    'clearing memory removes partial text and drops late completion',
    () async {
      final session = await sessionFor(FakeRawStore());
      final store = session.service.personalMemoryStore;
      await seed(store);
      final llm = ScriptedLlmClient(autoClose: false);
      final container = harness(session, llm);
      addTearDown(container.dispose);
      container.read(chatControllerProvider.notifier).send('我的鞋码是多少');
      await settle();
      expect(llm.requests.single.messages.any((m) => m.personalMemoryContext), isTrue);
      final stream = llm.controllers.single;
      stream.add(const TextDelta('旧回复第一段'));
      await settle();
      String visible() => container.read(chatControllerProvider).entries.map((e) => e.text).join();
      expect(visible(), contains('旧回复第一段'));
      await store.forget((await store.readEnabled()).single);
      stream.add(const TextDelta('旧回复尾部'));
      stream.add(const Done());
      await stream.close();
      await settle();
      expect(visible(), isNot(contains('旧回复')));
      expect(visible(), contains('后续处理已停止'));
      expect(visible(), contains('已发出的请求无法撤回'));
      final history = await container.read(chatHistoryProvider).loadOlder();
      expect(history.entries.any((e) => e.text.contains('旧回复')), isFalse);
    },
  );

  test(
    'broken memory fails locally and does not trigger rule-mode writes',
    () async {
      final raw = FakeRawStore();
      final session = await sessionFor(raw);
      raw.seed(
        StorageKeys.personalMemory,
        jsonEncode(<String, Object>{'version': 99}),
      );
      final llm = ScriptedLlmClient();
      final container = harness(session, llm);
      addTearDown(container.dispose);
      container.read(chatControllerProvider.notifier).send('记一笔午餐 35');
      await settle();
      expect(llm.callCount, 0);
      expect(await container.read(toolServicesProvider).ledger.list(), isEmpty);
      expect(
        container
            .read(chatControllerProvider)
            .entries
            .firstWhere((e) => e.role == ChatRole.user)
            .reason,
        contains('个人记忆读取失败'),
      );
    },
  );
}
