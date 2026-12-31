import 'dart:async';
import 'dart:convert';

import '../agent/context_window.dart';
import '../ai/llm_client.dart';
import '../settings/model_pool.dart';
import 'planner.dart';
import 'routing.dart';

/// 单次授权分类。只传本次原话和固定指令，不开放工具、历史或附件。
class SpecialInference {
  StreamIterator<LlmEvent>? _pending;

  /// 同时终止传输及等待结果的调用方。
  void cancel() {
    final pending = _pending;
    _pending = null;
    if (pending != null) unawaited(pending.cancel());
  }

  /// 分类和偏好提取共用的文字请求。仅允许返回一个 JSON 对象。
  Future<Map<String, dynamic>> request({
    required LlmClient client,
    required ModelPoolConfig pool,
    required AiCapability capability,
    required String instruction,
    required String input,
    required String operationId,
    required bool Function() active,
  }) async {
    if (!const {
          AiCapability.preference,
          AiCapability.intent,
          AiCapability.memoryClassify,
        }.contains(capability) ||
        !pool.hasCloudModel(capability) ||
        !pool.permits(capability) ||
        refusesCloud(input) ||
        input.trim().isEmpty ||
        !active() ||
        estimateTokens(input) + estimateTokens(instruction) + 8 >
            pool.providerFor(capability)!.contextWindow) {
      throw const OutboundBlocked();
    }
    cancel();
    late final StreamIterator<LlmEvent> pending;
    void check() {
      if (!identical(_pending, pending) || !active()) {
        throw const OutboundBlocked();
      }
    }

    final request = LlmRequest(
      model: pool.modelFor(capability)!,
      capability: capability,
      pinnedPool: pool,
      operationId: operationId,
      beforeDispatch: () async => check(),
      messages: [
        ChatMessage(role: 'system', content: instruction),
        ChatMessage(role: 'user', content: input),
      ],
    );
    pending = StreamIterator(client.chat(request));
    _pending = pending;
    final output = StringBuffer();
    try {
      while (await pending.moveNext()) {
        check();
        switch (pending.current) {
          case TextDelta(:final text):
            output.write(text);
            if (output.length > 4096) throw const FormatException();
          case Done():
            return parse(output.toString());
          case Fail(:final error):
            throw error;
          default:
            throw const FormatException();
        }
      }
      throw const FormatException();
    } finally {
      if (identical(pending, _pending)) _pending = null;
      unawaited(pending.cancel());
    }
  }

  /// 不从说明文字中猜测参数，拒绝多条提议和格式错误的返回值。
  static Map<String, dynamic> parse(String output) {
    if (output.length > 4096) throw const FormatException();
    final decoded = jsonDecode(output);
    if (decoded is! Map<String, dynamic>) throw const FormatException();
    return decoded;
  }

  /// 与本机共用规则、候选过滤和操作范围约束。
  LocalPlanner planner({
    required LlmClient client,
    required AiCapability capability,
    required ModelPoolConfig pool,
    required String operationId,
    required bool Function() active,
    required void Function() onInference,
  }) => LocalPlanner.remote((input, instruction, choices) async {
    onInference();
    final result = await request(
      client: client,
      pool: pool,
      capability: capability,
      input: input,
      instruction: instruction,
      operationId: operationId,
      active: active,
    );
    final action = result['action'];
    if (result.length != 1 || action is! String || !choices.contains(action)) {
      throw const FormatException();
    }
    return action;
  });
}
