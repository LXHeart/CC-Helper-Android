part of 'dio_llm_client.dart';

/// 回顾不走对话流，也不向模型开放工具。没有可信回执时用量保留为未知。
typedef ReviewReply = ({String? text, int? input, int? output});

/// 密钥读取或预算复核没有通过，网络请求尚未开始。
class ReviewNotSent implements Exception {
  /// 只有能够确定未发出请求时，才允许释放预留。
  const ReviewNotSent();
}

/// 使用所选后台模型的协议、地址和请求头，显式限制输出，单次请求不重试。
extension BackgroundReviewCall on DioLlmClient {
  /// 收到非文本或工具请求时只核算用量，不展示。
  Future<ReviewReply> reviewOnce(
    String prompt,
    int maxOutput, {
    CancelToken? cancelToken,
  }) async {
    final secret = await keyProvider();
    if (secret == null || secret.isEmpty) throw const ReviewNotSent();
    final request = LlmRequest(
      model: model,
      stream: false,
      messages: [ChatMessage(role: 'user', content: prompt)],
    );
    final data = protocol == 'chatCompletions'
        ? _buildBody(request)
        : _alternateBody(request);
    switch (protocol) {
      case 'chatCompletions':
      case 'anthropicMessages':
        data['max_tokens'] = maxOutput;
      case 'responses':
        data['max_output_tokens'] = maxOutput;
        data['store'] = false;
      case 'googleGenerateContent':
        data['generationConfig'] = {'maxOutputTokens': maxOutput};
      case 'googleInteractions':
        data['store'] = false;
        data['generation_config'] = {'max_output_tokens': maxOutput};
      default:
        throw StateError('无法限制输出');
    }
    final cancel = cancelToken ?? CancelToken();
    final timer = Timer(const Duration(seconds: 40), () => cancel.cancel());
    try {
      final response = await _dio.fetch<Object?>(
        RequestOptions(
          method: 'POST',
          path: _alternatePath(model),
          data: data,
          headers: {
            ..._alternateHeaders(secret),
            'Content-Type': 'application/json',
          },
          responseType: ResponseType.json,
          followRedirects: false,
          connectTimeout: connectTimeout,
          receiveTimeout: receiveTimeout,
          sendTimeout: receiveTimeout,
          cancelToken: cancel,
        ),
      );
      final raw = response.data;
      final body = (raw is String ? jsonDecode(raw) : raw) as Map;
      final usage = body['usage'] ?? body['usageMetadata'];
      final counts = usage is Map ? usage : const <String, Object?>{};
      final input =
          counts['prompt_tokens'] ??
          counts['input_tokens'] ??
          counts['promptTokenCount'] ??
          counts['total_input_tokens'];
      final output =
          counts['completion_tokens'] ??
          counts['output_tokens'] ??
          counts['total_output_tokens'];
      final total = counts['totalTokenCount'] ?? counts['total_tokens'];
      final extra = counts['cache_creation_input_tokens'] ?? 0;
      final cached = counts['cache_read_input_tokens'] ?? 0;
      // 只有输入输出可核对时才释放预留。总量还可能包含推理用量。
      final validInput = input is int && input > 0 && extra == 0 && cached == 0;
      final validOutput = output == null || (output is int && output >= 0);
      final validTotal =
          total == null ||
          (total is int &&
              validInput &&
              validOutput &&
              total >= input + (output as int? ?? 0));
      final measured =
          validInput && validOutput && validTotal && (total ?? output) != null;
      return (
        text: _reviewText(body),
        input: measured ? input : null,
        output: !measured
            ? null
            : total is int
            ? total - input
            : output as int,
      );
    } finally {
      timer.cancel();
    }
  }

  // 普通对话解析器允许工具、流式增量和多条候选。后台只接受一条完整的纯文本。
  String? _reviewText(Map<dynamic, dynamic> body) {
    if (body['error'] != null ||
        (body['status'] != null && body['status'] != 'completed')) {
      return null;
    }
    switch (protocol) {
      case 'chatCompletions':
        if (body['choices'] case [
          {
            'finish_reason': 'stop',
            'message': final Map<dynamic, dynamic> message,
          },
        ]) {
          if (message['tool_calls'] == null &&
              message['function_call'] == null &&
              message['refusal'] == null &&
              message['content'] is String) {
            return message['content'] as String;
          }
        }
      case 'anthropicMessages':
        if (body case {
          'stop_reason': 'end_turn',
          'content': [{'type': 'text', 'text': final String text}],
        }) {
          return text;
        }
      case 'responses':
        if (body['output'] case final List<Object?> items) {
          final messages = items
              .where((item) => item is! Map || item['type'] != 'reasoning')
              .toList();
          if (messages case [
            {
              'type': 'message',
              'content': [{'type': 'output_text', 'text': final String text}],
            },
          ]) {
            return text;
          }
        }
      case 'googleGenerateContent':
        if (body['candidates'] case [
          {
            'finishReason': 'STOP',
            'content': {'parts': [final Map<dynamic, dynamic> part]},
          },
        ]) {
          if (part['thought'] != true &&
              part['functionCall'] == null &&
              part['text'] is String) {
            return part['text'] as String;
          }
        }
      case 'googleInteractions':
        if ((body['outputs'] ?? body['output']) case [
          {'type': 'text', 'text': final String text},
        ]) {
          return text;
        }
    }
    return null;
  }
}
