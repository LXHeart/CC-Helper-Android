part of 'chat_controller.dart';

const _extractPreference =
    '只提取本句中用户本人明确的长期偏好，不做其他操作。没有明确信息时返回 {}。'
    '只返回一个 JSON 对象，字段为 category（schedule、diet、spending、places 或 other）、'
    'title（不超过40字）、content（直接引用原话中的偏好，最多500字）。';

extension _SpecialModels on ChatController {
  void _cancelSpecial() => _special.cancel();

  // 复用本机操作的规则、确认卡和取消逻辑。只允许分类步骤访问所选的云端模型。
  Future<void> _runSpecialModel(
    ChatEntry entry,
    ModelPoolConfig pool,
    AiCapability capability,
    int generation,
  ) async {
    final models = await _deviceRef.read(activeModelsProvider.future);
    if (_turnCancelled(entry.id, generation: generation)) return;
    if (!pool.sameTargets(_deviceRef.read(modelPoolProvider), [capability])) {
      abandon(entry.id);
      _displayLocal(const LocalAnswer(_changedTarget));
      return;
    }
    await _deviceChat(entry, models, generation, null, capability: capability);
  }

  Future<void> _extractCandidate(
    ChatEntry entry,
    ModelPoolConfig pool,
    int generation,
    bool Function() active,
  ) async {
    const cap = AiCapability.preference;
    final words = ChatController._wordsOf(entry);
    final Map<String, dynamic> result;
    if (pool.localFor(cap) == 'vl') {
      final response = await _deviceRef
          .read(localRuntimeProvider)
          .generate(
            '<|im_start|>system\n$_extractPreference<|im_end|>\n<|im_start|>user\n${_safePrompt(words)}<|im_end|>\n<|im_start|>assistant\n',
            [],
            (_) {},
          );
      if (!active()) return;
      result = SpecialInference.parse(response);
    } else {
      result = await _special.request(
        client: _deviceRef.read(llmClientProvider),
        pool: pool,
        capability: cap,
        input: words,
        operationId: entry.id,
        instruction: _extractPreference,
        active: active,
      );
    }
    if (!active()) return;
    if (result.isEmpty) {
      _displayLocal(const LocalAnswer('没有识别到明确的长期偏好。'));
      return;
    }
    if (result.length != 3 ||
        result.values.any((value) => value is! String) ||
        !validateAgainstSchema(
          kPreferenceCandidateSchema.jsonSchema,
          result.cast<String, Object>(),
        ).isValid ||
        !words.contains((result['content'] as String).trim()) ||
        result.values.any((value) => (value as String).trim().isEmpty)) {
      throw const FormatException();
    }
    final candidate = await _tryProposePreferenceCandidate(
      ToolCallRequest(
        callId: entry.id,
        toolId: kPreferenceCandidateToolId,
        args: result.cast<String, Object>(),
        rawArgs: jsonEncode(result),
      ),
      entry.id,
      generation,
    );
    if (!active()) return;
    if (candidate == null) {
      _displayLocal(const LocalAnswer('没有新增待确认的偏好，请在偏好管理中核对。'));
    } else {
      _appendPreferenceCandidateCard(candidate);
    }
  }
}
