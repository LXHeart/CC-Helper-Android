import 'package:cc_helper_app/settings/model_calls.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const pool = ModelPoolConfig(
    providers: [
      PoolProvider(
        id: 'demo',
        name: '示例服务',
        baseUrl: 'https://private.invalid',
        protocol: AiProtocol.chatCompletions,
        models: [
          PoolModel(id: 'demo-chat'),
          PoolModel(id: 'sk-excluded'),
        ],
      ),
    ],
    assignments: {
      AiCapability.text: 'demo::demo-chat',
      AiCapability.asr: 'local::asr',
      AiCapability.polish: 'demo::sk-excluded',
    },
  );
  late ModelCallHistory history;
  setUp(() {
    history = ModelCallHistory();
    addTearDown(history.dispose);
  });

  test('记录仅保留模型来源与当次结果，隐藏端点和疑似密钥', () {
    history.record(
      pool,
      AiCapability.text,
      ModelCallStatus.success,
      tokens: 82,
    );
    history.record(pool, AiCapability.asr, ModelCallStatus.success);
    history.record(
      pool,
      AiCapability.polish,
      ModelCallStatus.failed,
      tokens: -2,
    );
    history.record(
      pool,
      AiCapability.text,
      ModelCallStatus.blocked,
      tokens: 17,
    );
    expect(history.value.map((e) => e.model), [
      null,
      '云端 · 已隐藏 · 示例服务',
      '本机 · Qwen3-ASR-0.6B',
      '云端 · demo-chat · 示例服务',
    ]);
    expect(history.value.map((e) => e.tokens), [null, null, null, 82]);
    expect(history.value.toString(), isNot(contains('sk-excluded')));
    expect(history.value.toString(), isNot(contains('private.invalid')));
  });

  test('只留最近一百条，已跳过的步骤不冒充模型调用，清空时通知观察者', () {
    var updates = 0;
    history.addListener(() => updates++);
    history.record(pool, AiCapability.text, ModelCallStatus.success);
    for (var i = 0; i < 100; i++) {
      history.record(
        pool,
        AiCapability.polish,
        ModelCallStatus.completeCommand,
      );
    }
    expect(history.value, hasLength(100));
    expect(history.value.map((e) => e.model), everyElement(isNull));
    expect(history.value.clear, throwsUnsupportedError);
    history.clear();
    expect(history.value, isEmpty);
    expect(updates, 102);
  });
}
