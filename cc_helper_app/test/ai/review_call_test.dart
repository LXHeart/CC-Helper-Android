import 'dart:convert';

import 'package:cc_helper_app/ai/dio_llm_client.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

const _answer = '如果只拍一种颜色，你会选什么？';
const _prompt = '星期六，上午。可聊的兴趣是摄影。';
const _usage = {'input_tokens': 13, 'output_tokens': 7};

void main() {
  late List<RequestOptions> requests;
  setUp(() => requests = []);
  Future<ReviewReply> send(String protocol, Map<String, Object?> result) {
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          handler.resolve(
            Response<Object?>(
              requestOptions: options,
              statusCode: 200,
              data: jsonEncode(result),
            ),
          );
        },
      ),
    );
    return DioLlmClient(
      baseUrl: 'https://example.test/v1',
      keyProvider: () => 'fixture',
      model: 'chosen',
      protocol: protocol,
      dio: dio,
    ).reviewOnce(_prompt, 89);
  }

  const cases = <String, Map<String, Object?>>{
    'chatCompletions': {
      'choices': [
        {
          'message': {'content': _answer, 'reasoning_content': '内部过程'},
          'finish_reason': 'stop',
        },
      ],
      'usage': {
        'prompt_tokens': 13,
        'completion_tokens': 7,
        'total_tokens': 20,
      },
    },
    'responses': {
      'status': 'completed',
      'output': [
        {'type': 'reasoning'},
        {
          'type': 'message',
          'content': [
            {'type': 'output_text', 'text': _answer},
          ],
        },
      ],
      'usage': _usage,
    },
    'anthropicMessages': {
      'stop_reason': 'end_turn',
      'content': [
        {'type': 'text', 'text': _answer},
      ],
      'usage': _usage,
    },
    'googleGenerateContent': {
      'candidates': [
        {
          'finishReason': 'STOP',
          'content': {
            'parts': [
              {'text': _answer},
            ],
          },
        },
      ],
      'usageMetadata': {
        'promptTokenCount': 13,
        'candidatesTokenCount': 5,
        'thoughtsTokenCount': 2,
        'totalTokenCount': 20,
      },
    },
    'googleInteractions': {
      'outputs': [
        {'type': 'text', 'text': _answer},
      ],
      'usage': {
        'total_input_tokens': 13,
        'total_output_tokens': 7,
        'total_tokens': 20,
      },
    },
  };
  for (final entry in cases.entries) {
    test('${entry.key} 仅发一次受限文字请求，不带工具、历史或模型推理', () async {
      final reply = await send(entry.key, entry.value);
      expect(reply, (text: _answer, input: 13, output: 7));
      final request = requests.single;
      expect(request.method, 'POST');
      expect(request.followRedirects, isFalse);
      expect(request.uri.host, 'example.test');
      final body = request.data as Map<String, Object?>;
      expect(body['tools'], isNull);
      expect(body['stream'], isNot(true));
      final payload = jsonEncode(body);
      expect(_prompt.allMatches(payload), hasLength(1));
      expect(payload, isNot(contains('fixture')));
      expect(payload, isNot(contains('内部过程')));
      expect(payload, contains('89'));
      if (entry.key == 'googleGenerateContent') {
        expect(request.uri.path, endsWith('/models/chosen:generateContent'));
      } else {
        expect(body['model'], 'chosen');
      }
    });
  }

  test('多候选、工具、截断和失败响应不展示，仍核对用量', () async {
    final bad = <String, Map<String, Object?>>{
      'chatCompletions': {
        'choices': [
          {
            'finish_reason': 'stop',
            'message': {
              'content': _answer,
              'tool_calls': [{}],
            },
          },
        ],
      },
      'anthropicMessages': {
        'content': [
          {'type': 'text', 'text': _answer},
        ],
        'stop_reason': 'max_tokens',
      },
      'responses': {
        'output_text': _answer,
        'output': [
          {'type': 'function_call'},
        ],
      },
      'googleGenerateContent': {
        'candidates': [
          {
            'finishReason': 'MAX_TOKENS',
            'content': {
              'parts': [
                {'text': _answer},
              ],
            },
          },
        ],
      },
      'googleInteractions': {
        'outputs': [
          {'type': 'text', 'text': _answer},
          {'type': 'function_call'},
        ],
      },
    };
    for (final entry in bad.entries) {
      final reply = await send(entry.key, {...entry.value, 'usage': _usage});
      expect(reply, (text: null, input: 13, output: 7));
    }
    final response = await send('responses', {
      ...cases['responses']!,
      'status': 'failed',
    });
    expect(response.text, isNull);
    expect(requests, hasLength(6));
  });

  test('未知、矛盾或无法核算的用量不能当作免费', () async {
    for (final usage in [
      null,
      {},
      {'input_tokens': 3, 'output_tokens': 9, 'total_tokens': 5},
      {'input_tokens': 0, 'output_tokens': 0},
      {'input_tokens': 1, 'output_tokens': -1},
      {..._usage, 'cache_read_input_tokens': 100},
    ]) {
      final reply = await send('anthropicMessages', {
        ...cases['anthropicMessages']!,
        'usage': usage,
      });
      expect(reply.input, isNull);
      expect(reply.output, isNull);
    }
  });
}
