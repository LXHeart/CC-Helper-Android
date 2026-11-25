// ============================================================================
// test/agent/tool_call_split_e2e_test.dart —— 流式 tool_calls 分片 → 工具名不空（D-B8-01）
// ----------------------------------------------------------------------------
// 依据：docs/testing/defects/D-B8-01-stream-tool-call-name-split.md
//
// 【为什么要有这一条】
//   设备实证（批 8 走查）：失败卡「」空名 → 根因是**网关把 `function.name`
//   放在后续不带 id 的分片**，解析器丢弃 → 队列里的工具 id 为空 →
//   执行器按「未知工具」失败。解析器与队列各自有单测，但**两端接起来**
//   才是设备上真实走的那条路 → 这里用真 SSE 字节流走一遍。
//
// 【覆盖】
//   SSE 字节流 → dio LLM 客户端 → 串行发送队列 → agent loop 收到的工具调用列表：
//   **toolId 必须非空**、参数必须完整。
// ============================================================================

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cc_helper_app/agent/send_queue.dart';
import 'package:cc_helper_app/agent/serial_send_queue.dart';
import 'package:cc_helper_app/ai/dio_llm_client.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;

/// 假适配器（按字节流回包；不联网）。
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter({required this.bytes});

  final List<int> bytes;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromBytes(bytes, 200);
  }

  @override
  void close({bool force = false}) {}
}

/// 造一条 SSE 字节流（每条一帧，末尾附 `[DONE]`）。
List<int> _sseBytes(List<Map<String, Object?>> chunks) {
  final buffer = StringBuffer();
  for (final chunk in chunks) {
    buffer.write('data: ${jsonEncode(chunk)}\n\n');
  }
  buffer.write('data: [DONE]\n\n');
  return utf8.encode(buffer.toString());
}

/// 造一个 `tool_calls` 分片帧。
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

/// 跑一轮：SSE 字节流 → 队列 → 交给 agent loop 的工具调用列表。
Future<List<ToolCallRequest>> _runToolRound(List<int> bytes) async {
  final dio = Dio()..httpClientAdapter = _FakeAdapter(bytes: bytes);
  final client = DioLlmClient(keyProvider: () => 'sk-test', dio: dio);

  final captured = Completer<List<ToolCallRequest>>();
  final queue = SerialSendQueue(
    llm: client,
    requestBuilder: (message) => LlmRequest(
      model: 'test',
      messages: <ChatMessage>[
        ChatMessage(role: 'user', content: message.content),
      ],
    ),
    onToolCalls: (message, request, calls) {
      if (!captured.isCompleted) captured.complete(calls);
      return null; // 本轮到此为止（工具结果已直接出卡）。
    },
  );

  final settled = Completer<void>();
  queue.events.listen((event) {
    if ((event is Succeeded || event is Failed) && !settled.isCompleted) {
      settled.complete();
    }
  });

  queue.enqueue(const ChatMessage(role: 'user', content: '今天农历是什么'));
  await settled.future.timeout(const Duration(seconds: 10));
  await queue.dispose();
  return captured.future;
}

void main() {
  group('tool_calls 分片到达 · 端到端（D-B8-01）', () {
    test('id 先到、name 后到 → 交给 agent loop 的 toolId 非空', () async {
      final calls = await _runToolRound(
        _sseBytes(<Map<String, Object?>>[
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'id': 'call_e2e_1',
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

      expect(calls.length, 1);
      expect(
        calls.single.toolId,
        'kit.lunar',
        reason: '名字分片后到也必须落到工具 id 上（否则执行器按未知工具失败）',
      );
      expect(calls.single.callId, 'call_e2e_1');
      expect(calls.single.args['date'], '2026-11-22');
    });

    test('name 先到、id 后到 → 交给 agent loop 的 toolId 非空', () async {
      final calls = await _runToolRound(
        _sseBytes(<Map<String, Object?>>[
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'function': <String, Object?>{'name': 'kit.lunar'},
            },
          ]),
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'id': 'call_e2e_2',
              'type': 'function',
              'function': <String, Object?>{
                'arguments': '{"date":"2026-11-22"}',
              },
            },
          ]),
          _toolChunk(<Map<String, Object?>>[], finishReason: 'tool_calls'),
        ]),
      );

      expect(calls.length, 1);
      expect(calls.single.toolId, 'kit.lunar');
      expect(calls.single.args['date'], '2026-11-22');
    });

    test('id 重复下发 → 工具 id 与参数都不丢', () async {
      final calls = await _runToolRound(
        _sseBytes(<Map<String, Object?>>[
          _toolChunk(<Map<String, Object?>>[
            <String, Object?>{
              'index': 0,
              'id': 'call_e2e_3',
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
              'id': 'call_e2e_3',
              'type': 'function',
              'function': <String, Object?>{
                'arguments': '{"date":"2026-11-22"}',
              },
            },
          ]),
          _toolChunk(<Map<String, Object?>>[], finishReason: 'tool_calls'),
        ]),
      );

      expect(calls.length, 1);
      expect(calls.single.toolId, 'kit.lunar');
      expect(calls.single.args['date'], '2026-11-22');
    });
  });
}
