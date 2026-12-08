// ============================================================================
// test/ai/dio_asr_client_test.dart —— dio ASR 客户端单测
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-2（冻结契约）
//       + requirements/agent-chat.md §2.5（CHAT-AC-28 识别失败路径）
//
// 【方法】
//   用**假 HttpClientAdapter** 替换 dio 的网络层（不联网、可控回包），覆盖：
//   未配 key 零请求 / multipart 字段与端点 / 空音频 / 体积超限 /
//   **十个错误分类全枚举**（含 base_resp 业务码通道与 OpenAI 风格错误体）。
// ============================================================================

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cc_helper_app/ai/asr_client.dart';
import 'package:cc_helper_app/ai/dio_asr_client.dart';
import 'package:cc_helper_app/chat/prompts.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;

/// 假适配器（回固定字节 / 固定状态码 / 直接抛 dio 异常）。
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter({this.body, this.statusCode = 200, this.error});

  /// 回包体（**字符串** → 按 JSON 回；null → 空体）。
  final String? body;
  final int statusCode;
  final DioException? error;

  /// 调用次数（断言「零请求」用）。
  int callCount = 0;

  /// 最后一次请求（断言端点 / 头 / 表单用）。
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
    return ResponseBody.fromBytes(
      body == null ? const <int>[] : utf8.encode(body!),
      statusCode,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>['application/json; charset=utf-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// 造一个客户端（[key] 为 null = 未配置）。
DioAsrClient _client(_FakeAdapter adapter, {String? key = 'sk-test'}) {
  final dio = Dio()..httpClientAdapter = adapter;
  return DioAsrClient(keyProvider: () => key, dio: dio);
}

/// 一段音频字节。
Uint8List _audio([int length = 8]) =>
    Uint8List.fromList(List<int>.generate(length, (int i) => i));

/// 正常识别请求。
AsrRequest _request([Uint8List? audio]) =>
    AsrRequest(audio: audio ?? _audio(), format: 'aac');

void main() {
  group('DioAsrClient · 请求口径', () {
    test('未配 key：零请求，直接抛 NoKey（DoD 98）', () async {
      final adapter = _FakeAdapter(body: '{"text":"你好"}');
      final client = _client(adapter, key: null);
      await expectLater(client.recognize(_request()), throwsA(isA<NoKey>()));
      expect(adapter.callCount, 0, reason: 'DoD 98：未配 key 不发任何请求');
    });

    test('空音频：不发请求，按「没听清」处理', () async {
      final adapter = _FakeAdapter(body: '{"text":"你好"}');
      final client = _client(adapter);
      await expectLater(
        client.recognize(_request(Uint8List(0))),
        throwsA(isA<NoValidSpeech>()),
      );
      expect(adapter.callCount, 0);
    });

    test('超过 50MB：本地先行拦截（不发请求）', () async {
      final adapter = _FakeAdapter(body: '{"text":"你好"}');
      final client = _client(adapter);
      final huge = Uint8List(kAsrMaxAudioBytes + 1);
      await expectLater(
        client.recognize(_request(huge)),
        throwsA(isA<PayloadTooLarge>()),
      );
      expect(adapter.callCount, 0);
    });

    test('端点 / 鉴权头 / multipart 字段符合口径', () async {
      final adapter = _FakeAdapter(body: '{"text":"记一笔午餐 35","duration":3.5}');
      final client = _client(adapter);
      final result = await client.recognize(_request());
      expect(result.text, '记一笔午餐 35');
      expect(result.durationSec, 3.5, reason: 'duration 单位 = 秒（官方口径）');

      final options = adapter.lastOptions!;
      expect(options.uri.toString(), '$kAsrBaseUrl/speech_to_text');
      expect(options.headers['Authorization'], 'Bearer sk-test');

      final form = options.data as FormData;
      expect(
        form.fields.map((MapEntry<String, String> e) => e.key),
        containsAll(<String>['model', 'language', 'response_format']),
      );
      final fields = <String, String>{
        for (final entry in form.fields) entry.key: entry.value,
      };
      expect(fields['model'], 'asr-1.0');
      expect(fields['language'], 'zh');
      expect(fields['response_format'], 'json');
      expect(form.files.length, 1);
      expect(form.files.first.key, 'file');
      expect(form.files.first.value.filename, 'voice.aac');
    });
  });

  group('DioAsrClient · 响应解析', () {
    test('空文本 → NoValidSpeech（没听清，不是服务坏了）', () async {
      final adapter = _FakeAdapter(body: '{"text":"   "}');
      final client = _client(adapter);
      await expectLater(
        client.recognize(_request()),
        throwsA(isA<NoValidSpeech>()),
      );
    });

    test('缺 text 字段 → BadResponse（结构不可解析）', () async {
      final adapter = _FakeAdapter(body: '{"duration":1}');
      final client = _client(adapter);
      await expectLater(
        client.recognize(_request()),
        throwsA(isA<BadResponse>()),
      );
    });

    test('非对象响应 → BadResponse', () async {
      final adapter = _FakeAdapter(body: 'not-json');
      final client = _client(adapter);
      await expectLater(
        client.recognize(_request()),
        throwsA(isA<BadResponse>()),
      );
    });

    test('base_resp.status_code = 0 → 正常放行', () async {
      final adapter = _FakeAdapter(
        body: '{"text":"你好","base_resp":{"status_code":0,"status_msg":"success"}}',
      );
      final client = _client(adapter);
      final result = await client.recognize(_request());
      expect(result.text, '你好');
    });
  });

  group('DioAsrClient · 错误映射全枚举', () {
    /// 跑一个「HTTP 200 + base_resp 业务码」的请求，返回归类结果。
    Future<AsrError> businessCase(int code) async {
      final adapter = _FakeAdapter(
        body: '{"base_resp":{"status_code":$code,"status_msg":"x"}}',
      );
      final client = _client(adapter);
      try {
        await client.recognize(_request());
      } on AsrError catch (error) {
        return error;
      }
      fail('应当抛出 AsrError');
    }

    /// 跑一个「HTTP 错误码」的请求，返回归类结果。
    Future<AsrError> httpCase(int status, {String body = '{}'}) async {
      final adapter = _FakeAdapter(body: body, statusCode: status);
      final client = _client(adapter);
      try {
        await client.recognize(_request());
      } on AsrError catch (error) {
        return error;
      }
      fail('应当抛出 AsrError');
    }

    test('业务码 1004（未授权）→ Auth', () async {
      expect(await businessCase(1004), isA<Auth>());
    });

    test('业务码 2049（API Key 无效）→ Auth', () async {
      expect(await businessCase(2049), isA<Auth>());
    });

    test('业务码 1001（请求超时）→ Timeout', () async {
      expect(await businessCase(1001), isA<Timeout>());
    });

    test('业务码 2066（处理超时）→ Timeout', () async {
      expect(await businessCase(2066), isA<Timeout>());
    });

    test('业务码 2160（识别服务不可用）→ Network', () async {
      expect(await businessCase(2160), isA<Network>());
    });

    test('业务码 1008（余额不足）→ HttpOther（原值透传）', () async {
      final error = await businessCase(1008);
      expect(error, isA<HttpOther>());
      expect((error as HttpOther).statusCode, 1008);
    });

    test('业务码 2013（参数错误）→ HttpOther（原值透传）', () async {
      final error = await businessCase(2013);
      expect(error, isA<HttpOther>());
      expect((error as HttpOther).statusCode, 2013);
    });

    test('HTTP 401 → Auth', () async {
      expect(await httpCase(401), isA<Auth>());
    });

    test('HTTP 403 → Auth', () async {
      expect(await httpCase(403), isA<Auth>());
    });

    test('HTTP 413（超 50MB）→ PayloadTooLarge', () async {
      expect(await httpCase(413), isA<PayloadTooLarge>());
    });

    test('HTTP 400 + 时长线索 → TooLong', () async {
      final error = await httpCase(
        400,
        body: '{"error":{"message":"audio duration exceeds 500 seconds"}}',
      );
      expect(error, isA<TooLong>());
    });

    test('HTTP 400（普通参数错）→ HttpOther(400)', () async {
      final error = await httpCase(
        400,
        body: '{"error":{"message":"bad param"}}',
      );
      expect(error, isA<HttpOther>());
      expect((error as HttpOther).statusCode, 400);
    });

    test('HTTP 429（限流）→ HttpOther(429)', () async {
      final error = await httpCase(429);
      expect(error, isA<HttpOther>());
      expect((error as HttpOther).statusCode, 429);
    });

    test('HTTP 429 + Token Plan 用量到上限的真实回包 → 额度文案', () async {
      // 2026-12-09 真机排障实测的回包形状（OpenAI 风格错误体，业务码写在 message 里）：
      // 归不到 BadResponse / Unknown，且文案层如实说「额度」而不是劝用户重说。
      final error = await httpCase(
        429,
        body:
            '{"type":"error","error":{"type":"rate_limit_error","message":'
            '"已达到 Token Plan 用量上限：请升级 Token Plan 套餐或购买积分补充用量。 (2056)",'
            '"http_code":"429"},"request_id":"trace-x"}',
      );
      expect(error, isA<HttpOther>());
      expect((error as HttpOther).statusCode, 429);
      expect(ChatCopy.voiceFailureCopy(error), ChatCopy.voiceRateLimited);
      // 不回显上游报文：文案里不得出现上游的原话或业务码。
      expect(ChatCopy.voiceFailureCopy(error), isNot(contains('Token Plan')));
      expect(ChatCopy.voiceFailureCopy(error), isNot(contains('2056')));
    });

    test('业务码 2056（Token Plan 用量到上限）→ 额度文案', () async {
      final error = await businessCase(2056);
      expect((error as HttpOther).statusCode, 2056);
      expect(ChatCopy.voiceFailureCopy(error), ChatCopy.voiceRateLimited);
    });

    test('HTTP 402 / 业务码 1008（余额不足）→ 余额文案', () async {
      expect(
        ChatCopy.voiceFailureCopy(await httpCase(402)),
        ChatCopy.voiceBalanceFailed,
      );
      expect(
        ChatCopy.voiceFailureCopy(await businessCase(1008)),
        ChatCopy.voiceBalanceFailed,
      );
    });

    test('HTTP 500（服务端错误）→ HttpOther(500)', () async {
      final error = await httpCase(500);
      expect(error, isA<HttpOther>());
      expect((error as HttpOther).statusCode, 500);
    });

    test('HTTP 200 + OpenAI 风格错误体（http_code=401）→ Auth', () async {
      final adapter = _FakeAdapter(
        body: '{"type":"error","error":{"type":"authorized_error","http_code":401}}',
      );
      final client = _client(adapter);
      await expectLater(client.recognize(_request()), throwsA(isA<Auth>()));
    });

    test('连接错误 → Network', () async {
      final adapter = _FakeAdapter(
        error: DioException(
          requestOptions: RequestOptions(path: '/v1/speech_to_text'),
          type: DioExceptionType.connectionError,
        ),
      );
      final client = _client(adapter);
      await expectLater(client.recognize(_request()), throwsA(isA<Network>()));
    });

    test('接收超时 → Timeout', () async {
      final adapter = _FakeAdapter(
        error: DioException(
          requestOptions: RequestOptions(path: '/v1/speech_to_text'),
          type: DioExceptionType.receiveTimeout,
        ),
      );
      final client = _client(adapter);
      await expectLater(client.recognize(_request()), throwsA(isA<Timeout>()));
    });

    test('dio cancel → Network（取消在本仓当前不可达；映射先钉住）', () async {
      final adapter = _FakeAdapter(
        error: DioException(
          requestOptions: RequestOptions(path: '/v1/speech_to_text'),
          type: DioExceptionType.cancel,
        ),
      );
      final client = _client(adapter);
      await expectLater(client.recognize(_request()), throwsA(isA<Network>()));
    });

    test('dio sendTimeout → Timeout', () async {
      final adapter = _FakeAdapter(
        error: DioException(
          requestOptions: RequestOptions(path: '/v1/speech_to_text'),
          type: DioExceptionType.sendTimeout,
        ),
      );
      final client = _client(adapter);
      await expectLater(client.recognize(_request()), throwsA(isA<Timeout>()));
    });

    test('dio badCertificate → Network', () async {
      final adapter = _FakeAdapter(
        error: DioException(
          requestOptions: RequestOptions(path: '/v1/speech_to_text'),
          type: DioExceptionType.badCertificate,
        ),
      );
      final client = _client(adapter);
      await expectLater(client.recognize(_request()), throwsA(isA<Network>()));
    });

    test('未知 dio 异常 → Unknown', () async {
      final adapter = _FakeAdapter(
        error: DioException(
          requestOptions: RequestOptions(path: '/v1/speech_to_text'),
          type: DioExceptionType.unknown,
        ),
      );
      final client = _client(adapter);
      await expectLater(client.recognize(_request()), throwsA(isA<Unknown>()));
    });
  });

  group('映射函数的纯函数口径', () {
    test('mapAsrBusinessCode 覆盖鉴权 / 超时 / 服务不可用 / 其它', () {
      expect(mapAsrBusinessCode(1004), isA<Auth>());
      expect(mapAsrBusinessCode(2049), isA<Auth>());
      expect(mapAsrBusinessCode(1001), isA<Timeout>());
      expect(mapAsrBusinessCode(2160), isA<Network>());
      expect(mapAsrBusinessCode(9999), isA<HttpOther>());
    });

    test('mapAsrHttpError 覆盖 401/403/413/400/402/422/其它', () {
      expect(mapAsrHttpError(402, null), isA<HttpOther>());
      expect(mapAsrHttpError(422, null), isA<HttpOther>());
      expect((mapAsrHttpError(402, null) as HttpOther).statusCode, 402);
      expect((mapAsrHttpError(422, null) as HttpOther).statusCode, 422);
      expect(mapAsrHttpError(401, null), isA<Auth>());
      expect(mapAsrHttpError(403, null), isA<Auth>());
      expect(mapAsrHttpError(413, null), isA<PayloadTooLarge>());
      expect(mapAsrHttpError(400, null), isA<HttpOther>());
      expect(mapAsrHttpError(200, null), isA<HttpOther>());
    });
  });
}
