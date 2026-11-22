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
// ============================================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cc_helper_app/ai/dio_llm_client.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;

/// 假适配器（按字节流回包，或直接抛 dio 异常）。
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter({this.bytes, this.statusCode = 200, this.error});

  final List<int>? bytes;
  final int statusCode;
  final DioException? error;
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
    return ResponseBody.fromBytes(bytes ?? const <int>[], statusCode);
  }

  @override
  void close({bool force = false}) {}
}

/// 造一个客户端。
DioLlmClient _client(_FakeAdapter adapter, {String? key = 'sk-test'}) {
  final dio = Dio()..httpClientAdapter = adapter;
  return DioLlmClient(
    keyProvider: () => key,
    dio: dio,
  );
}

/// 一条请求。
LlmRequest _request([String content = '记一笔午餐 35']) {
  return LlmRequest(
    model: 'MiniMax-M3.1-Flash',
    messages: <ChatMessage>[ChatMessage(role: 'user', content: content)],
  );
}

/// 夹具字节流。
List<int> _fixtureBytes() =>
    File('test/fixtures/sse_openai_compatible_sample.txt').readAsBytesSync();

void main() {
  group('DioLlmClient', () {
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

    test('流中断（没有 [DONE] 就结束）→ 网络失败', () async {
      final adapter = _FakeAdapter(
        bytes: utf8.encode('data: {"choices":[{"delta":{"content":"半句"}}]}\n\n'),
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
      expect(body['model'], 'MiniMax-M3.1-Flash');
      expect(body['stream'], true);
      final messages = body['messages']! as List<Object?>;
      expect((messages.first! as Map<String, Object?>)['role'], 'user');
    });
  });
}
