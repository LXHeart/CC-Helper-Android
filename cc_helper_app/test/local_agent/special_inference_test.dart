import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/local_agent/local_assistant_page.dart';
import 'package:cc_helper_app/local_agent/planner.dart';
import 'package:cc_helper_app/local_agent/special_inference.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';
import '../support/mocks.dart';

void main() {
  const cap = AiCapability.memoryClassify;
  const words = '我希望以后能去看极光';
  const base = ModelPoolConfig(
    providers: [
      PoolProvider(
        id: 'p',
        name: '测试',
        baseUrl: 'https://example.invalid',
        protocol: AiProtocol.chatCompletions,
        models: [
          PoolModel(id: 'memory'),
          PoolModel(id: 'intent'),
        ],
      ),
    ],
    assignments: {cap: 'p::memory', AiCapability.intent: 'p::intent'},
  );
  final configured = base.withPermission(cap, true);
  late SpecialInference inference;
  setUp(() => inference = SpecialInference());
  tearDown(() => inference.cancel());

  LocalPlanner planner(LlmClient client, ModelPoolConfig pool) =>
      inference.planner(
        client: client,
        pool: pool,
        capability: cap,
        operationId: 'classification-1',
        active: () => true,
        onInference: () {},
      );
  test('识别体验遵守独立授权、拒绝外发及明确撤回，均不生成请求', () async {
    final client = ScriptedLlmClient();
    await expectLater(
      planner(client, base).memory(words),
      throwsA(isA<OutboundBlocked>()),
    );
    await expectLater(
      planner(client, configured).memory('仅在我的手机上处理，$words'),
      throwsA(isA<OutboundBlocked>()),
    );
    expect(
      await planner(client, configured).memory('不要记录这句话'),
      MemoryIntent.stop,
    );
    expect(client.requests, isEmpty);
  });
  for (final invalid in [
    '{"action":"delete"}',
    '{"action":"wish","args":{}}',
    '正文',
    '[]',
  ]) {
    test('不接受非枚举输出及额外参数 $invalid', () async {
      final client = ScriptedLlmClient(
        responses: [
          [TextDelta(invalid), const Done()],
        ],
      );
      await expectLater(
        planner(client, configured).memory(words),
        throwsFormatException,
      );
    });
  }
  test('取消终止流，失效回调无法放行', () async {
    final client = ScriptedLlmClient(autoClose: false);
    final operation = planner(client, configured).memory(words);
    await pumpEventQueue();
    final request = client.requests.single;
    final completed = expectLater(
      operation,
      throwsA(anyOf(isA<FormatException>(), isA<OutboundBlocked>())),
    );
    inference.cancel();
    await completed.timeout(const Duration(seconds: 1));
    expect(client.controllers.single.hasListener, isFalse);
    await expectLater(
      request.beforeDispatch!(),
      throwsA(isA<OutboundBlocked>()),
    );
  });
  testWidgets('本机助手的识别体验与办事情分别调用已授权的文字模型', (tester) async {
    final raw = FakeRawStore();
    final queue = SerialWriteQueue();
    final session = StorageSession(
      StorageService(
        rawStore: raw,
        queue: queue,
        todoStore: TodoStore(rawStore: raw, queue: queue),
      ),
    );
    await session.load();
    final prefs = MemorySettingsPrefs({
      kModelPoolPref: configured
          .withPermission(AiCapability.intent, true)
          .encode(),
    });
    final client = ScriptedLlmClient(
      responses: const [
        [TextDelta('{"action":"wish"}'), Done()],
        [TextDelta('{"action":"none"}'), Done()],
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          settingsPrefsProvider.overrideWith((_) async => prefs),
          llmClientProvider.overrideWithValue(client),
        ],
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: LocalAssistantPage(openSource: (_) async {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final (tab, text, model) in [
      ('识别体验', words, 'memory'),
      ('办事情', '帮我找一下钥匙', 'intent'),
    ]) {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
      expect(find.textContaining('云端模型 $model'), findsOneWidget);
      await tester.enterText(find.byType(TextField), text);
      await tester.pump();
      await tester.tap(find.text('试着识别'));
      await tester.pumpAndSettle();
      expect(client.requests.last.model, model);
      expect(client.requests.last.messages.last.content, text);
      expect(client.requests.last.messages, hasLength(2));
      expect(client.requests.last.tools, isEmpty);
      if (tab == '识别体验') expect(find.textContaining('心愿。仅显示'), findsOneWidget);
    }
    expect(client.requests, hasLength(2));
  });
}
