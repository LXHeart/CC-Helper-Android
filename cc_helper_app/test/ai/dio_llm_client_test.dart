// ============================================================================
// test/ai/dio_llm_client_test.dart —— dio LLM 客户端单测（SSE → LlmEvent）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-3
//
// 【方法】
//   用**假 HttpClientAdapter** 替换 dio 的网络层（不联网、可控字节流），
//   覆盖：未配 key 不发请求 / 增量文本 / tool_calls 三段 / [DONE] /
//   HTTP 401 → 鉴权 / HTTP 500 → 其它码 / 坏帧 → 坏结构 /
//   流中断 → 网络 / 连接超时 → 超时。
//
// 【D-B8-01 增补】
//   tool_calls 的 **name 与 id 分片到达**（网关把 `function.name` 放在后续
//   **不带 id** 的分片里）：name 与 id 同片（回归）/ id 先到 name 后到 /
//   name 先到 id 后到 / name 分片拼接 / 整名重复下发 / id 重复下发。
// ============================================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cc_helper_app/ai/dio_llm_client.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/ai/service_check.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;

/// 假适配器（按字节流回包，或直接抛 dio 异常）。
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter({
    this.chunks,
    this.bytes,
    this.statusCode = 200,
    this.error,
    this.oneByteChunks = false,
  });

  final List<int>? bytes;
  final Stream<Uint8List>? chunks;
  final int statusCode;
  final DioException? error;
  final bool oneByteChunks;
  int callCount = 0;
  RequestOptions? lastOptions;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    callCount += 1;
    lastOptions = options;
    final failure = error;
    if (failure != null) throw failure;
    if (chunks != null) return ResponseBody(chunks!, statusCode);
    if (oneByteChunks) {
      return ResponseBody(
        Stream<Uint8List>.fromIterable([
          for (final byte in bytes ?? const <int>[]) Uint8List.fromList([byte]),
        ]),
        statusCode,
      );
    }
    return ResponseBody.fromBytes(bytes ?? const <int>[], statusCode);
  }

  @override
  void close({bool force = false}) {}
}

/// 造一个客户端。
DioLlmClient _client(_FakeAdapter adapter, {String? key = 'sk-test'}) {
  final dio = Dio()..httpClientAdapter = adapter;
  return DioLlmClient(keyProvider: () => key, dio: dio);
}

/// 一条请求。
LlmRequest _request([String content = '记一笔午餐 35']) {
  return LlmRequest(
    model: kLlmModel,
    messages: <ChatMessage>[ChatMessage(role: 'user', content: content)],
  );
}

/// 夹具字节流。
List<int> _fixtureBytes() =>
    File('test/fixtures/sse_openai_compatible_sample.txt').readAsBytesSync();

/// 造一条 SSE 字节流（每条一帧，末尾附 `[DONE]`）。
List<int> _sseBytes(List<Map<String, Object?>> chunks, {bool withDone = true}) {
  final buffer = StringBuffer();
  for (final chunk in chunks) {
    buffer.write('data: ${jsonEncode(chunk)}\n\n');
  }
  if (withDone) buffer.write('data: [DONE]\n\n');
  return utf8.encode(buffer.toString());
}

/// 造一个 `tool_calls` 分片帧（`finishReason` 非空即工具轮结束）。
Map<String, Object?> _toolChunk(
  List<Map<String, Object?>> toolCalls, {
  Object? finishReason,
}) {
  return <String, Object?>{
    'choices': <Object?>[
      <String, Object?>{
        'delta': <String, Object?>{'tool_calls': toolCalls},
        'finish_reason': finishReason,
      },
    ],
  };
}

void main() {
  group('DioLlmClient', () {
    test('CC-0068 未闭合大帧终止请求，同一原始输入可立即重试', () async {
      final adapter = _FakeAdapter(
        bytes: utf8.encode('data:${'x' * (1 << 20)}'),
      );
      final request = _request();
      final result = await _client(adapter).chat(request).toList();
      expect(((result.single as Fail).error as BadResponse).tooLarge, isTrue);
      expect(adapter.lastOptions!.cancelToken!.isCancelled, isTrue);
      final retry = _FakeAdapter(bytes: _fixtureBytes());
      final events = await _client(retry).chat(request).toList();
      expect(events.last, isA<Done>());
      expect(retry.lastOptions!.data, adapter.lastOptions!.data);
    });
    test('未配 key：零请求，直接产出 NoKey 失败', () async {
      final adapter = _FakeAdapter(bytes: _fixtureBytes());
      final client = _client(adapter, key: null);
      final events = await client.chat(_request()).toList();
      expect(adapter.callCount, 0, reason: 'DoD 98：未配 key 不发任何请求');
      expect(events.length, 1);
      expect(events.single, isA<Fail>());
      expect((events.single as Fail).error, isA<NoKey>());
    });

    test('SSE 流：增量文本 + tool_calls 三段 + Done', () async {
      final adapter = _FakeAdapter(bytes: _fixtureBytes());
      final client = _client(adapter);
      final events = await client.chat(_request()).toList();

      final deltas = events.whereType<TextDelta>().map((e) => e.text).toList();
      expect(deltas.join(''), '记好了：午餐支出 ¥35.00，分类餐饮，记在今天。');

      final starts = events.whereType<ToolCallStart>().toList();
      expect(starts.length, 1);
      expect(starts.single.callId, 'call_fixture_1');
      expect(starts.single.toolId, 'ledger.add');

      final args = events.whereType<ToolCallArgsDelta>().toList();
      expect(args.length, 1);
      expect(args.single.argsDelta, contains('"amount":35'));

      expect(events.whereType<ToolCallEnd>().length, 1);
      expect(events.last, isA<Done>());
    });

    test('HTTP 401 → 鉴权失败', () async {
      final adapter = _FakeAdapter(bytes: const <int>[], statusCode: 401);
      final client = _client(adapter);
      final events = await client.chat(_request()).toList();
      expect(events.length, 1);
      expect((events.single as Fail).error, isA<Auth>());
    });

    test('HTTP 429 → 保留限流状态码，不依赖响应体 schema', () async {
      final adapter = _FakeAdapter(
        bytes: utf8.encode('{"provider":"unverified","message":"opaque"}'),
        statusCode: 429,
      );
      final client = _client(adapter);
      final events = await client.chat(_request()).toList();
      expect(events.length, 1);
      final error = (events.single as Fail).error;
      expect(error, isA<HttpOther>());
      expect((error as HttpOther).statusCode, 429);
    });

    test('HTTP 500 → 其它 HTTP 码失败', () async {
      final adapter = _FakeAdapter(bytes: const <int>[], statusCode: 500);
      final client = _client(adapter);
      final events = await client.chat(_request()).toList();
      final error = (events.single as Fail).error;
      expect(error, isA<HttpOther>());
      expect((error as HttpOther).statusCode, 500);
    });

    test('坏帧（不可解析的 JSON）→ 坏结构失败', () async {
      final adapter = _FakeAdapter(bytes: utf8.encode('data: {不是 JSON}\n\n'));
      final client = _client(adapter);
      final events = await client.chat(_request()).toList();
      expect(events.length, 1);
      expect((events.single as Fail).error, isA<BadResponse>());
    });

    test('流中断（没有终帧或 [DONE] 就结束）→ 网络失败', () async {
      final adapter = _FakeAdapter(
        bytes: utf8.encode(
          'data: {"choices":[{"delta":{"content":"半句"}}]}\n\n',
        ),
      );
      final client = _client(adapter);
      final events = await client.chat(_request()).toList();
      expect(events.whereType<TextDelta>().length, 1, reason: '中断前已到的增量先给出来');
      final last = events.last;
      expect(last, isA<Fail>());
      expect((last as Fail).error, isA<Network>());
    });

    test('连接超时 → 超时失败', () async {
      final dio = Dio();
      final adapter = _FakeAdapter(
        error: DioException.connectionTimeout(
          timeout: const Duration(seconds: 1),
          requestOptions: RequestOptions(path: '/v1/chat/completions'),
        ),
      );
      dio.httpClientAdapter = adapter;
      final client = DioLlmClient(keyProvider: () => 'sk-test', dio: dio);
      final events = await client.chat(_request()).toList();
      expect(events.length, 1);
      expect((events.single as Fail).error, isA<Timeout>());
    });

    test('请求序列化忽略待办卡本地指纹，不把标题或记录 ID 发给模型', () async {
      const titleSentinel = 'PRIVATE-TODO-TITLE-771';
      const idSentinel = 'PRIVATE-TODO-ID-993';
      final adapter = _FakeAdapter(bytes: _fixtureBytes());
      final client = _client(adapter);
      const request = LlmRequest(
        model: 'm',
        messages: <ChatMessage>[
          ChatMessage(role: 'user', content: '查询待办'),
          ChatMessage(
            role: 'tool',
            name: 'todo.query',
            toolCallId: 'q1',
            content: '{"status":"ok","matchedCount":1}',
            localDisplayDedupeKey:
                '{"title":"$titleSentinel","id":"$idSentinel"}',
          ),
        ],
      );
      await client.chat(request).toList();
      final body = jsonEncode(adapter.lastOptions!.data);
      expect(body, isNot(contains(titleSentinel)));
      expect(body, isNot(contains(idSentinel)));
      expect(body, isNot(contains('localDisplayDedupeKey')));
      expect(body, contains('matchedCount'));
    });

    test('请求体：model / messages / stream 正确，Bearer 头带上 key', () async {
      final adapter = _FakeAdapter(bytes: _fixtureBytes());
      final client = _client(adapter);
      await client.chat(_request()).toList();
      final options = adapter.lastOptions!;
      expect(options.method, 'POST');
      expect(options.path, endsWith('/chat/completions'));
      final headers = options.headers;
      expect(headers['Authorization'], 'Bearer sk-test');
      final body = options.data! as Map<String, Object?>;
      expect(body['model'], 'MiniMax-M2.7');
      expect(body['stream'], true);
      final messages = body['messages']! as List<Object?>;
      expect((messages.first! as Map<String, Object?>)['role'], 'user');
    });

    test('Anthropic Messages 映射文本和工具调用，并使用专用认证头', () async {
      final adapter = _FakeAdapter(
        bytes: utf8.encode(
          jsonEncode({
            'content': [
              {'type': 'text', 'text': '完成'},
              {
                'type': 'tool_use',
                'id': 'tool-1',
                'name': 'ledger.add',
                'input': {'amount': 35},
              },
            ],
          }),
        ),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      final client = DioLlmClient(
        keyProvider: () => 'sk-test',
        baseUrl: 'https://api.example/v1',
        protocol: 'anthropicMessages',
        dio: dio,
      );

      final events = await client
          .chat(
            const LlmRequest(
              model: 'claude-test',
              messages: [
                ChatMessage(
                  role: 'user',
                  content: '看一下',
                  images: ['data:image/png;base64,QUJD'],
                ),
              ],
            ),
          )
          .toList();

      expect(adapter.lastOptions!.path, endsWith('/v1/messages'));
      expect(adapter.lastOptions!.headers['x-api-key'], 'sk-test');
      expect(adapter.lastOptions!.headers['anthropic-version'], '2023-06-01');
      final input = adapter.lastOptions!.data! as Map<String, Object?>;
      final messages = input['messages']! as List<Object?>;
      final content =
          (messages.single! as Map<String, Object?>)['content']!
              as List<Object?>;
      expect(content.last, {
        'type': 'image',
        'source': {'type': 'base64', 'media_type': 'image/png', 'data': 'QUJD'},
      });
      expect(
        events.whereType<Fail>(),
        isEmpty,
        reason: events
            .whereType<Fail>()
            .map((event) => event.error)
            .toList()
            .toString(),
      );
      expect(events.whereType<TextDelta>().single.text, '完成');
      expect(events.whereType<ToolCallStart>().single.toolId, 'ledger.add');
      expect(events.last, isA<Done>());
    });

    test('Responses API 解析 function_call 输出', () async {
      final adapter = _FakeAdapter(
        bytes: utf8.encode(
          jsonEncode({
            'output': [
              {
                'type': 'function_call',
                'call_id': 'call-r1',
                'name': 'ledger.add',
                'arguments': '{"amount":35}',
              },
            ],
          }),
        ),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      final client = DioLlmClient(
        keyProvider: () => 'sk-test',
        baseUrl: 'https://api.example/v1',
        protocol: 'responses',
        dio: dio,
      );

      final events = await client.chat(_request()).toList();

      expect(adapter.lastOptions!.path, endsWith('/v1/responses'));
      expect(events.whereType<Fail>(), isEmpty, reason: '$events');
      final body = adapter.lastOptions!.data! as Map<String, Object?>;
      final input = body['input']! as List<Object?>;
      expect((input.single! as Map<String, Object?>)['type'], 'message');
      expect(events.whereType<ToolCallStart>().single.callId, 'call-r1');
      expect(events.whereType<ToolCallStart>().single.toolId, 'ledger.add');
      expect(
        events.whereType<ToolCallArgsDelta>().single.argsDelta,
        '{"amount":35}',
      );
      expect(events.last, isA<Done>());
    });

    test('不支持图像与工具的 Interactions 在读取密钥前拒发', () async {
      final adapter = _FakeAdapter();
      var reads = 0;
      final client = DioLlmClient(
        keyProvider: () {
          reads++;
          return 'fixture';
        },
        protocol: 'googleInteractions',
        dio: Dio()..httpClientAdapter = adapter,
      );
      for (final req in const [
        LlmRequest(
          model: 'selected',
          messages: [
            ChatMessage(
              role: 'user',
              content: '图片',
              images: ['data:image/png;base64,YQ=='],
            ),
          ],
        ),
        LlmRequest(
          model: 'selected',
          messages: [ChatMessage(role: 'user', content: '工具')],
          tools: [ToolSchema(id: 'query', description: '查', jsonSchema: {})],
        ),
      ]) {
        final event = await client.chat(req).single;
        expect((event as Fail).error, isA<OutboundBlocked>());
      }
      expect(adapter.callCount, 0);
      expect(reads, 0);
    });

    test('Google 并行工具调用逐个回填，工具结果与上传图片各出现一次', () async {
      final adapter = _FakeAdapter(
        bytes: utf8.encode(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    for (var i = 0; i < 3; i++)
                      {
                        'functionCall': {
                          'name': 'query',
                          if (i == 0) 'id': 'remote',
                          'args': {'n': i},
                        },
                      },
                  ],
                },
              },
            ],
            'usageMetadata': {'totalTokenCount': 45},
          }),
        ),
      );
      final client = DioLlmClient(
        keyProvider: () => 'fixture',
        protocol: 'googleGenerateContent',
        dio: Dio()..httpClientAdapter = adapter,
      );
      final events = await client.chat(_request()).toList();
      final ids = events
          .whereType<ToolCallStart>()
          .map((event) => event.callId)
          .toList();
      expect(ids.first, 'remote');
      expect(ids.toSet(), hasLength(3));
      expect(events.whereType<ToolCallEnd>().map((e) => e.callId), ids);
      expect(events.whereType<Done>().single.tokens, 45);
      final args = events
          .whereType<ToolCallArgsDelta>()
          .map((e) => e.argsDelta)
          .toList();
      expect(args, ['{"n":0}', '{"n":1}', '{"n":2}']);
      await client
          .chat(
            LlmRequest(
              model: 'selected',
              messages: [
                const ChatMessage(
                  role: 'user',
                  content: '旧问题',
                  images: ['data:image/png;base64,b2xk'],
                ),
                const ChatMessage(
                  role: 'user',
                  content: '本轮问题',
                  images: ['data:image/png;base64,bmV3'],
                ),
                ChatMessage(
                  role: 'assistant',
                  content: '',
                  toolCalls: [
                    for (final (i, id) in ids.indexed)
                      ChatToolCall(id: id, name: 'query', arguments: args[i]),
                  ],
                ),
                for (final (i, id) in ids.indexed)
                  ChatMessage(
                    role: 'tool',
                    name: 'query',
                    toolCallId: id,
                    content: 'result-$i',
                  ),
              ],
            ),
          )
          .drain<void>();
      final options = adapter.lastOptions!;
      expect(options.followRedirects, isFalse);
      final data = options.data! as Map<String, Object?>;
      final rows = data['contents']! as List<Object?>;
      final wire = jsonEncode(rows);
      expect(wire, isNot(contains('b2xk')));
      expect('bmV3'.allMatches(wire), hasLength(1));
      expect(rows, hasLength(4));
      expect(rows.last, {
        'role': 'user',
        'parts': [
          for (final (i, id) in ids.indexed)
            {
              'functionResponse': {
                'name': 'query',
                'id': id,
                'response': {'result': 'result-$i'},
              },
            },
        ],
      });
      for (var i = 0; i < 3; i++) {
        expect('result-$i'.allMatches(wire), hasLength(1));
      }
    });

    test('重复工具编号不执行，结构异常返回失败', () async {
      final adapter = _FakeAdapter(
        bytes: utf8.encode(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    for (final name in ['query', 'add'])
                      {
                        'functionCall': {'name': name, 'id': 'same'},
                      },
                  ],
                },
              },
            ],
          }),
        ),
      );
      final client = DioLlmClient(
        keyProvider: () => 'fixture',
        protocol: 'googleGenerateContent',
        dio: Dio()..httpClientAdapter = adapter,
      );
      expect(await client.chat(_request()).single, isA<Fail>());
    });

    for (final finish in ['stop', 'tool_calls']) {
      for (final sentinel in [true, false]) {
        test('结束后单独返回用量 $finish，带结束哨兵 $sentinel', () async {
          final adapter = _FakeAdapter(
            oneByteChunks: true,
            bytes: _sseBytes([
              if (finish == 'tool_calls')
                _toolChunk([
                  {
                    'index': 0,
                    'id': 'id',
                    'function': {'name': 'demo'},
                  },
                ], finishReason: finish)
              else
                {
                  'choices': [
                    {
                      'delta': {'content': 'ok'},
                      'finish_reason': finish,
                    },
                  ],
                },
              {
                'choices': [],
                'usage': {
                  'input_tokens': 12,
                  'output_tokens': 7,
                  'cost_cny': 0.01,
                },
              },
              {
                'choices': [
                  {
                    'delta': {'content': '不应追加'},
                  },
                ],
              },
            ], withDone: sentinel),
          );
          final events = await _client(adapter).chat(_request()).toList();
          expect(events.whereType<Done>().single.tokens, 19);
          expect(events.whereType<Done>().single.costCny, 0.01);
          expect(
            events.whereType<TextDelta>().map((e) => e.text),
            isNot(contains('不应追加')),
          );
          expect(events.whereType<Fail>(), isEmpty);
        });
      }
    }
    for (final (usage, expected) in [
      ({'total_tokens': 19}, 19),
      ({'input_tokens': 12, 'output_tokens': 7}, 19),
      ({'prompt_tokens': 0, 'completion_tokens': 0}, 0),
      ({'input_tokens': 12}, null),
      ({'input_tokens': -1, 'output_tokens': 7}, null),
    ]) {
      test('用量汇总 $usage', () async {
        final events = await _client(
          _FakeAdapter(
            bytes: _sseBytes([
              {
                'choices': [
                  {'finish_reason': 'stop'},
                ],
                'usage': usage,
              },
            ]),
          ),
        ).chat(_request()).toList();
        expect(events.whereType<Done>().single.tokens, expected);
      });
    }

    for (final (usage, expected) in [
      ({'cost': 0.02, 'currency': 'CNY'}, 0.02),
      ({'cost': 0.01, 'currency': 'USD'}, null),
      ({'cost': 1}, null),
      ({'cost_cny': -1}, null),
      ({'cost_cny': 0}, 0.0),
    ]) {
      test('人民币费用只取明确的非负回执 $usage', () async {
        final events = await _client(
          _FakeAdapter(
            bytes: _sseBytes([
              {
                'choices': [
                  {'finish_reason': 'stop'},
                ],
                'usage': usage,
              },
            ]),
          ),
        ).chat(_request()).toList();
        expect(events.whereType<Done>().single.costCny, expected);
      });
    }

    test('只返回结束原因且不关闭连接时，及时完成并释放流', () async {
      final chunks = StreamController<Uint8List>();
      addTearDown(chunks.close);
      chunks.add(
        Uint8List.fromList(
          _sseBytes([
            {
              'choices': [
                {'finish_reason': 'stop'},
              ],
            },
          ], withDone: false),
        ),
      );
      final events = await _client(_FakeAdapter(chunks: chunks.stream))
          .chat(_request())
          .toList()
          .timeout(const Duration(seconds: 6));
      expect(events.whereType<Done>().single.tokens, isNull);
      expect(events.whereType<Fail>(), isEmpty);
      // Dio 在取消令牌的 whenComplete 中释放底层连接。
      await Future<void>.delayed(Duration.zero);
      expect(chunks.hasListener, isFalse);
    });

    test('流式请求禁止重定向，记录服务端返回的总用量', () async {
      final adapter = _FakeAdapter(
        bytes: _sseBytes([
          {
            'choices': [
              {
                'delta': {'content': 'ok'},
              },
            ],
          },
          {
            'choices': [],
            'usage': {'total_tokens': 9},
          },
        ]),
      );
      final events = await _client(adapter).chat(_request()).toList();
      expect(adapter.lastOptions!.followRedirects, isFalse);
      expect(events.whereType<Done>().single.tokens, 9);
    });

    test('Google generateContent 解析函数调用', () async {
      final adapter = _FakeAdapter(
        bytes: utf8.encode(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {
                      'functionCall': {
                        'name': 'ledger.add',
                        'args': {'amount': 35},
                      },
                    },
                  ],
                },
              },
            ],
          }),
        ),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      final client = DioLlmClient(
        keyProvider: () => 'sk-test',
        baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
        protocol: 'googleGenerateContent',
        dio: dio,
      );

      final events = await client.chat(_request()).toList();

      expect(
        adapter.lastOptions!.path,
        endsWith('/v1beta/models/MiniMax-M2.7:generateContent'),
      );
      expect(adapter.lastOptions!.headers['x-goog-api-key'], 'sk-test');
      expect(events.whereType<Fail>(), isEmpty, reason: '$events');
      expect(events.whereType<ToolCallStart>().single.toolId, 'ledger.add');
      expect(events.last, isA<Done>());
    });
  });

  group('MiniMax 思考内容与答案分离', () {
    Map<String, Object?> textFrame(
      Map<String, Object?> delta, {
      String? finish,
    }) => {
      'choices': <Object?>[
        {'delta': delta, 'finish_reason': finish},
      ],
    };

    test('请求显式拆分思考；逐字节 SSE 只输出完整答案', () async {
      final adapter = _FakeAdapter(
        oneByteChunks: true,
        bytes: _sseBytes([
          textFrame({'role': 'assistant', 'content': null}),
          textFrame({'reasoning_content': 'THOUGHT-ONLY'}),
          textFrame({'reasoning_content': 'THOUGHT-NULL', 'content': null}),
          textFrame({'reasoning_content': 'THOUGHT-EMPTY', 'content': ''}),
          textFrame({
            'reasoning_details': <Object?>[
              {'type': 'reasoning.text', 'text': 'THOUGHT-DETAILS'},
            ],
            'content': null,
          }),
          textFrame({'content': '记住了，'}),
          textFrame({
            'reasoning_content': 'THOUGHT-MIXED',
            'content': '出门带雨衣。',
          }, finish: 'stop'),
        ], withDone: false),
      );
      final events = await _client(adapter).chat(_request()).toList();
      expect(
        (adapter.lastOptions!.data! as Map<String, Object?>)['reasoning_split'],
        isTrue,
        reason: 'MiniMax must put thinking in reasoning_content, not content',
      );
      expect(events.whereType<TextDelta>().map((event) => event.text), <String>[
        '记住了，',
        '出门带雨衣。',
      ]);
      expect(events.whereType<Done>(), hasLength(1));
      expect(events.whereType<Fail>(), isEmpty);
    });

    test('正常答案中的标签示例按原文保留，不用正则吞掉正文', () async {
      const answer = '示例：<think>这是一段标签说明</think>，正文仍应完整。';
      final adapter = _FakeAdapter(
        bytes: _sseBytes([
          textFrame({'reasoning_content': 'THOUGHT-ONLY'}),
          textFrame({'content': answer}, finish: 'stop'),
        ]),
      );
      final events = await _client(adapter).chat(_request('解释标签格式')).toList();
      expect(events.whereType<TextDelta>().single.text, answer);
      expect(events.whereType<Done>(), hasLength(1));
      expect(events.whereType<Fail>(), isEmpty);
    });

    test('同帧思考不遮挡工具参数或正常文字，工具终帧照常结束', () async {
      final adapter = _FakeAdapter(
        bytes: _sseBytes([
          textFrame({
            'reasoning_content': 'THOUGHT-BEFORE-TOOL',
            'content': '我先查询。',
            'tool_calls': <Object?>[
              {
                'index': 0,
                'id': 'call_reasoning',
                'function': {'name': 'ledger.query', 'arguments': '{'},
              },
            ],
          }),
          textFrame({
            'reasoning_content': 'THOUGHT-DURING-TOOL',
            'content': null,
            'tool_calls': <Object?>[
              {
                'index': 0,
                'function': {'arguments': '"date":"2026-12-05"}'},
              },
            ],
          }, finish: 'tool_calls'),
        ], withDone: false),
      );
      final events = await _client(adapter).chat(_request()).toList();
      expect(events.whereType<TextDelta>().single.text, '我先查询。');
      expect(events.whereType<ToolCallStart>().single.toolId, 'ledger.query');
      expect(
        events
            .whereType<ToolCallArgsDelta>()
            .map((event) => event.argsDelta)
            .join(),
        '{"date":"2026-12-05"}',
      );
      expect(events.whereType<ToolCallEnd>().single.callId, 'call_reasoning');
      expect(events.whereType<Done>(), hasLength(1));
      expect(events.whereType<Fail>(), isEmpty);
    });
  });

  group('MiniMax M2.7 终帧兼容', () {
    List<Map<String, Object?>> checkFrames({String? finish = 'tool_calls'}) => [
      _toolChunk([
        {
          'index': 0,
          'id': 'call_check',
          'function': {'name': 'ai_connection_check', 'arguments': ''},
        },
      ]),
      _toolChunk([
        {
          'index': 0,
          'function': {'arguments': '{"echo":"cc-helper-'},
        },
      ]),
      _toolChunk([
        {
          'index': 0,
          'function': {'arguments': 'connection-check"}'},
        },
      ]),
      if (finish != null) _toolChunk([], finishReason: finish),
    ];

    for (final withDone in [false, true]) {
      test('完整工具终帧只发一次完成（追加哨兵：$withDone）', () async {
        final adapter = _FakeAdapter(
          bytes: _sseBytes(checkFrames(), withDone: withDone),
        );
        final events = await _client(adapter).chat(_request()).toList();
        expect(events.whereType<ToolCallEnd>().single.callId, 'call_check');
        expect(events.whereType<Done>(), hasLength(1));
        expect(events.whereType<Fail>(), isEmpty);
        expect(events[events.length - 2], isA<ToolCallEnd>());
        expect(events.last, isA<Done>());
      });
    }

    test('真实客户端到连接检查器：无哨兵的合成调用通过', () async {
      final adapter = _FakeAdapter(
        bytes: _sseBytes(checkFrames(), withDone: false),
      );
      final checker = AiServiceChecker(
        clientFactory: (key) => _client(adapter, key: key),
      );
      final result = await checker.check('test-candidate-key');
      expect(result.isSuccess, isTrue);
      expect(adapter.callCount, 1);
      final body = adapter.lastOptions!.data! as Map<String, Object?>;
      expect(body['model'], 'MiniMax-M2.7');
      expect(body['tools'], hasLength(1));
    });

    test('普通文字 stop 终帧无哨兵且末尾无空行仍完成', () async {
      final adapter = _FakeAdapter(
        bytes: utf8.encode(
          'data: {"choices":[{"delta":{"content":"检查完成"},'
          '"finish_reason":"stop"}]}',
        ),
      );
      final events = await _client(adapter).chat(_request()).toList();
      expect(events.whereType<TextDelta>().single.text, '检查完成');
      expect(events.whereType<Done>(), hasLength(1));
      expect(events.whereType<Fail>(), isEmpty);
    });

    for (final finish in [null, 'length', 'content_filter', 'unknown']) {
      test('工具参数已到但没有成功终帧仍失败：$finish', () async {
        final adapter = _FakeAdapter(
          bytes: _sseBytes(checkFrames(finish: finish), withDone: false),
        );
        final events = await _client(adapter).chat(_request()).toList();
        expect(events.whereType<Done>(), isEmpty);
        expect(events.whereType<ToolCallEnd>(), isEmpty);
        expect(events.whereType<Fail>().single.error, isA<Network>());
      });
    }

    test('tool_calls 终帧没有实际调用不能通过', () async {
      final adapter = _FakeAdapter(
        bytes: _sseBytes([
          _toolChunk([], finishReason: 'tool_calls'),
        ], withDone: false),
      );
      final events = await _client(adapter).chat(_request()).toList();
      expect(events.whereType<Done>(), isEmpty);
      expect(events.whereType<Fail>().single.error, isA<BadResponse>());
    });

    test('stop 不能代替工具结束，检查器仍拒绝缺失工具终态', () async {
      final adapter = _FakeAdapter(
        bytes: _sseBytes(checkFrames(finish: 'stop'), withDone: false),
      );
      final checker = AiServiceChecker(
        clientFactory: (key) => _client(adapter, key: key),
      );
      final result = await checker.check('test-candidate-key');
      expect(result.isSuccess, isFalse);
      expect(result.failure, AiCheckFailure.badResponse);
    });
  });

  // ==========================================================================
  // D-B8-01：网关把 function.name 与 id 拆到不同分片时，工具名不能丢。
  // ==========================================================================
  group('DioLlmClient · tool_calls 分片到达（D-B8-01）', () {
    test('name 与 id 同片（回归）：start 带名字，且不产生名称更新事件', () async {
      final adapter = _FakeAdapter(
        bytes: _sseBytes(<Map<String, Object?>>[
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'id': 'call_1',
              'type': 'function',
              'function': <String, Object?>{
                'name': 'kit.lunar',
                'arguments': '',
              },
            },
          ]),
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'function': <String, Object?>{
                'arguments': '{"date":"2026-11-22"}',
              },
            },
          ]),
          _toolChunk(<Map<String, Object?>>[], finishReason: 'tool_calls'),
        ]),
      );
      final client = _client(adapter);
      final events = await client.chat(_request()).toList();

      final starts = events.whereType<ToolCallStart>().toList();
      expect(starts.length, 1);
      expect(starts.single.callId, 'call_1');
      expect(starts.single.toolId, 'kit.lunar');
      expect(
        events.whereType<ToolCallName>().length,
        0,
        reason: '正常路径（name 与 id 同片）不产生名称更新事件',
      );
      expect(events.whereType<ToolCallEnd>().single.callId, 'call_1');
    });

    test('id 先到、name 后到（name 在不带 id 的分片）→ 补发名称更新事件', () async {
      final adapter = _FakeAdapter(
        bytes: _sseBytes(<Map<String, Object?>>[
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'id': 'call_2',
              'type': 'function',
              'function': <String, Object?>{'arguments': ''},
            },
          ]),
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'function': <String, Object?>{'name': 'kit.lunar'},
            },
          ]),
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'function': <String, Object?>{
                'arguments': '{"date":"2026-11-22"}',
              },
            },
          ]),
          _toolChunk(<Map<String, Object?>>[], finishReason: 'tool_calls'),
        ]),
      );
      final client = _client(adapter);
      final events = await client.chat(_request()).toList();

      final starts = events.whereType<ToolCallStart>().toList();
      expect(starts.length, 1);
      expect(starts.single.callId, 'call_2');
      expect(starts.single.toolId, '', reason: '带 id 的那一片本来就没有 name');

      final names = events.whereType<ToolCallName>().toList();
      expect(names.length, 1, reason: '名字后到 → 必须补发名称更新事件');
      expect(names.single.callId, 'call_2');
      expect(names.single.toolId, 'kit.lunar');

      expect(
        events.whereType<ToolCallArgsDelta>().single.callId,
        'call_2',
        reason: '参数增量仍挂在同一个调用上',
      );
    });

    test('name 先到、id 后到 → start 直接带上记忆到的名字', () async {
      final adapter = _FakeAdapter(
        bytes: _sseBytes(<Map<String, Object?>>[
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'function': <String, Object?>{'name': 'kit.lunar'},
            },
          ]),
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'id': 'call_3',
              'type': 'function',
              'function': <String, Object?>{
                'arguments': '{"date":"2026-11-22"}',
              },
            },
          ]),
          _toolChunk(<Map<String, Object?>>[], finishReason: 'tool_calls'),
        ]),
      );
      final client = _client(adapter);
      final events = await client.chat(_request()).toList();

      final starts = events.whereType<ToolCallStart>().toList();
      expect(starts.length, 1);
      expect(starts.single.callId, 'call_3');
      expect(
        starts.single.toolId,
        'kit.lunar',
        reason: '名字先到 → 按 index 记住，后到的 id 配上前面的名字',
      );
      expect(
        events.whereType<ToolCallName>().length,
        0,
        reason: '名字已随 start 给出，不需要再补发',
      );
    });

    test('name 分片拼接 → 累计成完整名字后补发', () async {
      final adapter = _FakeAdapter(
        bytes: _sseBytes(<Map<String, Object?>>[
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'id': 'call_4',
              'type': 'function',
              'function': <String, Object?>{'name': 'kit.'},
            },
          ]),
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'function': <String, Object?>{'name': 'lunar'},
            },
          ]),
          _toolChunk(<Map<String, Object?>>[], finishReason: 'tool_calls'),
        ]),
      );
      final client = _client(adapter);
      final events = await client.chat(_request()).toList();

      final names = events.whereType<ToolCallName>().toList();
      expect(names.length, 1);
      expect(names.single.callId, 'call_4');
      expect(names.single.toolId, 'kit.lunar', reason: '分片要拼成完整名字');
    });

    test('整名重复下发 → 不叠加、不重复发更新事件', () async {
      final adapter = _FakeAdapter(
        bytes: _sseBytes(<Map<String, Object?>>[
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'id': 'call_5',
              'type': 'function',
              'function': <String, Object?>{
                'name': 'kit.lunar',
                'arguments': '',
              },
            },
          ]),
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'function': <String, Object?>{'name': 'kit.lunar'},
            },
          ]),
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'function': <String, Object?>{
                'arguments': '{"date":"2026-11-22"}',
              },
            },
          ]),
          _toolChunk(<Map<String, Object?>>[], finishReason: 'tool_calls'),
        ]),
      );
      final client = _client(adapter);
      final events = await client.chat(_request()).toList();

      expect(events.whereType<ToolCallStart>().single.toolId, 'kit.lunar');
      expect(
        events.whereType<ToolCallName>().length,
        0,
        reason: '重复下发的整名不算「名字变了」',
      );
    });

    test('id 重复下发 → 每一片的 start 都带记忆到的名字（不交空串）', () async {
      final adapter = _FakeAdapter(
        bytes: _sseBytes(<Map<String, Object?>>[
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'id': 'call_6',
              'type': 'function',
              'function': <String, Object?>{
                'name': 'kit.lunar',
                'arguments': '',
              },
            },
          ]),
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'id': 'call_6',
              'type': 'function',
              'function': <String, Object?>{
                'arguments': '{"date":"2026-11-22"}',
              },
            },
          ]),
          _toolChunk(<Map<String, Object?>>[], finishReason: 'tool_calls'),
        ]),
      );
      final client = _client(adapter);
      final events = await client.chat(_request()).toList();

      final starts = events.whereType<ToolCallStart>().toList();
      expect(starts.length, 2);
      for (final start in starts) {
        expect(
          start.toolId,
          'kit.lunar',
          reason: '重复 id 的分片缺 name 时要用已记忆值，不能交空串',
        );
      }
    });

    // ── 批 8 复核 P3② 加固补测：非单调回发旧前缀 / 脏分片 ────────────────
    test('旧前缀回发（先 kit.lunar 再回发 kit.）→ 不拼垃圾名（P3②）', () async {
      final adapter = _FakeAdapter(
        bytes: _sseBytes(<Map<String, Object?>>[
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'id': 'call_9',
              'function': <String, Object?>{
                'name': 'kit.lunar',
                'arguments': '',
              },
            },
          ]),
          // 网关非单调回发一个「旧前缀」（比累计值短）→ 没有新信息。
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'function': <String, Object?>{'name': 'kit.', 'arguments': ''},
            },
          ]),
          _toolChunk(<Map<String, Object?>>[], finishReason: 'tool_calls'),
        ]),
      );
      final client = _client(adapter);
      final events = await client.chat(_request()).toList();
      final names = events
          .whereType<ToolCallName>()
          .map((e) => e.toolId)
          .toList();
      for (final name in names) {
        expect(name, 'kit.lunar', reason: '不出现 kit.lunarkit. 之类的垃圾名（旧前缀回发被忽略）');
      }
    });

    test('name 分片非 String 污染 → 忽略（不影响累计名）', () async {
      final adapter = _FakeAdapter(
        bytes: _sseBytes(<Map<String, Object?>>[
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'id': 'call_10',
              'function': <String, Object?>{
                'name': 'kit.lunar',
                'arguments': '',
              },
            },
          ]),
          // 脏帧：name 是数字（不是 String）→ 解析器按非 String 分片忽略。
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'function': <String, Object?>{'name': 42, 'arguments': ''},
            },
          ]),
          _toolChunk(<Map<String, Object?>>[], finishReason: 'tool_calls'),
        ]),
      );
      final client = _client(adapter);
      final events = await client.chat(_request()).toList();
      final starts = events.whereType<ToolCallStart>().toList();
      expect(starts.single.toolId, 'kit.lunar', reason: '脏分片不改写累计名');
      final updates = events
          .whereType<ToolCallName>()
          .map((e) => e.toolId)
          .toList();
      expect(updates, everyElement('kit.lunar'), reason: '名称更新事件只出现真实名字，不含 42');
    });

    test('空 name 分片 → 不产生名称更新（名字未知就保持未知）', () async {
      final adapter = _FakeAdapter(
        bytes: _sseBytes(<Map<String, Object?>>[
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'id': 'call_11',
              'function': <String, Object?>{'arguments': '{"a":1}'},
            },
          ]),
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'function': <String, Object?>{'arguments': '{"a":2}'},
            },
          ]),
          _toolChunk(<Map<String, Object?>>[], finishReason: 'tool_calls'),
        ]),
      );
      final client = _client(adapter);
      final events = await client.chat(_request()).toList();
      // 名字始终未到 → start 带空名（队列层 P3① 会丢弃该空名轨迹），
      // 且不产生任何名称更新事件。
      expect(events.whereType<ToolCallStart>().single.toolId, '');
      expect(events.whereType<ToolCallName>(), isEmpty);
    });
  });
}
