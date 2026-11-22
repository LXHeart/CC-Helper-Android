// ============================================================================
// test/support/mocks.dart —— 测试替身（mock LLM / mock 密钥源）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.4 测试三层 ②
//       （integration_test 用 mock LlmClient / AsrClient / RawStore 的端到端）
//
// 【纪律】
//   · mock 只在 `test/` 与 `integration_test/` 内使用，**不进 lib/**；
//   · mock 的行为必须**显式可编排**（按次返回脚本化事件），避免
//     「测了一坨自己造的假实现」。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/ai/key_store.dart';
import 'package:cc_helper_app/ai/llm_client.dart';

/// 脚本化 LLM 客户端（按调用次序返回预置事件序列）。
class ScriptedLlmClient implements LlmClient {
  /// 构造脚本化客户端。
  ///
  /// [responses] 按调用次序取用；用尽后重复最后一段。
  /// [autoClose] 为 false 时，事件灌完后**不关闭**流（用于观察「处理中」态）。
  ScriptedLlmClient({
    this.responses = const <List<LlmEvent>>[],
    this.autoClose = true,
  });

  /// 预置响应（每次调用一段）。
  final List<List<LlmEvent>> responses;

  /// 是否在灌完事件后关闭流。
  final bool autoClose;

  /// 已调用次数。
  int callCount = 0;

  /// 收到的用户输入（按次序）。
  final List<String> received = <String>[];

  /// 手动控制器（autoClose = false 时用于手动收尾）。
  final List<StreamController<LlmEvent>> controllers = <StreamController<LlmEvent>>[];

  @override
  Stream<LlmEvent> chat(LlmRequest req) {
    final userText = req.messages
        .where((message) => message.role == 'user')
        .map((message) => message.content)
        .toList();
    if (userText.isNotEmpty) received.add(userText.last);
    final index = callCount < responses.length ? callCount : responses.length - 1;
    callCount += 1;
    final controller = StreamController<LlmEvent>();
    controllers.add(controller);
    if (index >= 0) {
      scheduleMicrotask(() {
        for (final event in responses[index]) {
          controller.add(event);
        }
        if (autoClose) {
          unawaited(controller.close());
        }
      });
    } else if (autoClose) {
      // 无脚本且允许自动结束 → 立即收流（= 服务端立刻断流）。
      scheduleMicrotask(() => unawaited(controller.close()));
    }
    // 无脚本且 autoClose = false → **保持打开**（测试手动灌事件，模拟「处理中」）。
    return controller.stream;
  }
}

/// 测试用密钥源。
class FakeKeyStore extends KeyStore {
  /// 构造测试密钥源。
  FakeKeyStore(this.key);

  /// 当前密钥。
  final String? key;

  @override
  String? get currentKey => key;
}
