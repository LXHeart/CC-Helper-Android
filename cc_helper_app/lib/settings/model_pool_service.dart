import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ai/dio_asr_client.dart' show kAsrLanguage, kAsrResponseFormat;
import '../ai/dio_llm_client.dart';
import '../ai/llm_client.dart';
import '../ai/voice_recorder.dart' show pcmToWav;
import 'model_pool.dart';

/// 同一表单复用连接，离开表单后关闭。
final Provider<ModelPoolService> modelPoolServiceProvider =
    Provider.autoDispose<ModelPoolService>((ref) {
      final dio = Dio();
      ref.onDispose(() => dio.close(force: true));
      return ModelPoolService(dio: dio);
    });

/// 响应结构合法，但供应商没有返回任何模型。
class EmptyModelList extends FormatException {
  /// 将空列表与协议不兼容分开提示。
  const EmptyModelList() : super('服务没有返回可用模型');
}

/// 供应商模型发现与非流式连接测试。
class ModelPoolService {
  /// [operationTimeout] 对整次操作生效，包括所有分页。
  ModelPoolService({
    Dio? dio,
    this.operationTimeout = const Duration(seconds: 40),
  }) : _dio = dio ?? Dio();

  final Dio _dio;

  /// 获取或测试一次的总时限。
  final Duration operationTimeout;

  Future<T> _bounded<T>(
    CancelToken? cancel,
    Future<T> Function(CancelToken) run,
  ) {
    final token = cancel ?? CancelToken();
    return run(token).timeout(
      operationTimeout,
      onTimeout: () {
        token.cancel();
        throw TimeoutException('连接超时');
      },
    );
  }

  Options _options(AiProtocol protocol, String key) => Options(
    headers: _headers(protocol, key),
    connectTimeout: const Duration(seconds: 8),
    sendTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 20),
    followRedirects: false,
  );

  /// 按协议读取到最后一页。中断或失败时不会返回半份列表。
  Future<List<String>> fetchModels({
    required String baseUrl,
    required AiProtocol protocol,
    required String key,
    CancelToken? cancelToken,
  }) => _bounded(cancelToken, (token) async {
    final root = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    final google =
        protocol == AiProtocol.googleInteractions ||
        protocol == AiProtocol.googleGenerateContent;
    final models = <String>{};
    final cursors = <String>{};
    String? cursor;
    do {
      if (token.isCancelled) throw token.cancelError!;
      final response = await _dio.get<Object?>(
        '$root/models',
        queryParameters: {(google ? 'pageToken' : 'after_id'): ?cursor},
        options: _options(protocol, key),
        cancelToken: token,
      );
      final body = response.data;
      if (body is! Map || body['error'] != null) {
        throw const FormatException('模型列表格式不正确');
      }
      final rows = body['data'] ?? body['models'];
      if (rows is! List) throw const FormatException('模型列表格式不正确');
      var validRow = false;
      for (final row in rows) {
        if (row is! Map) continue;
        final raw = row['id'] ?? row['name'];
        if (raw is! String) continue;
        final id = raw.trim();
        if (id.isEmpty || id == 'models/') continue;
        validRow = true;
        models.add(google && id.startsWith('models/') ? id.substring(7) : id);
      }
      if (rows.isNotEmpty && !validRow) {
        throw const FormatException('模型列表格式不正确');
      }
      cursor = null;
      if (google &&
          body['nextPageToken'] != null &&
          body['nextPageToken'] != '') {
        cursor = body['nextPageToken'] as String;
      } else if (protocol == AiProtocol.anthropicMessages &&
          body['has_more'] == true) {
        cursor = body['last_id'] as String? ?? '';
      }
      if (cursor != null && (cursor.trim().isEmpty || !cursors.add(cursor))) {
        throw const FormatException('供应商返回了无效的下一页标记');
      }
    } while (cursor != null);
    if (models.isEmpty) throw const EmptyModelList();
    return models.toList();
  });

  /// 使用一秒合成静音验证转写端点，不访问麦克风或用户录音。
  Future<bool> testAsrModel({
    required String baseUrl,
    required AsrAdapter adapter,
    required String key,
    required String model,
    CancelToken? cancelToken,
  }) => _bounded(cancelToken, (token) async {
    final root = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    final response = await _dio.post<Object?>(
      '$root${adapter.path}',
      data: FormData.fromMap({
        'file': MultipartFile.fromBytes(
          pcmToWav(Uint8List(32000), 16000),
          filename: 'silence.wav',
        ),
        'model': model,
        'language': kAsrLanguage,
        'response_format': kAsrResponseFormat,
      }),
      options: _options(AiProtocol.chatCompletions, key),
      cancelToken: token,
    );
    final body = response.data;
    if (body is! Map || body['text'] is! String || body['error'] != null) {
      return false;
    }
    final base = body['base_resp'];
    return base == null || (base is Map && base['status_code'] == 0);
  });

  /// 仅在对应协议确实返回非空文本时通过。
  Future<bool> testModel({
    required String baseUrl,
    required AiProtocol protocol,
    required String key,
    required String model,
    CancelToken? cancelToken,
  }) => _bounded(cancelToken, (token) async {
    final root = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    const prompt = 'Reply with OK.';
    final path = switch (protocol) {
      AiProtocol.chatCompletions => 'chat/completions',
      AiProtocol.anthropicMessages => 'messages',
      AiProtocol.responses => 'responses',
      AiProtocol.googleInteractions => 'interactions',
      AiProtocol.googleGenerateContent =>
        '${model.startsWith('models/') ? model : 'models/$model'}:generateContent',
    };
    final data = switch (protocol) {
      AiProtocol.chatCompletions || AiProtocol.anthropicMessages => {
        'model': model,
        'messages': [
          {'role': 'user', 'content': prompt},
        ],
        'max_tokens': 16,
      },
      AiProtocol.responses => {
        'model': model,
        'input': prompt,
        'max_output_tokens': 16,
      },
      AiProtocol.googleInteractions => {'model': model, 'input': prompt},
      AiProtocol.googleGenerateContent => {
        'contents': [
          {
            'parts': [
              {'text': prompt},
            ],
          },
        ],
        'generationConfig': {'maxOutputTokens': 16},
      },
    };
    final response = await _dio.post<Object?>(
      '$root/$path',
      data: data,
      options: _options(protocol, key),
      cancelToken: token,
    );
    final body = response.data;
    final status = response.statusCode ?? 0;
    if (status < 200 ||
        status >= 300 ||
        body is! Map ||
        body['error'] != null ||
        (body['status'] != null && body['status'] != 'completed')) {
      return false;
    }
    bool text(Object? value) => value is String && value.trim().isNotEmpty;
    bool parts(Object? items, String? type) =>
        items is List &&
        items.any(
          (item) =>
              item is Map &&
              (type == null || item['type'] == type) &&
              item['thought'] != true &&
              item['error'] == null &&
              item['role'] != 'user' &&
              text(item['text']),
        );
    bool validReply(Map<Object?, Object?> item, String role) =>
        (item['role'] == null || item['role'] == role) &&
        item['error'] == null &&
        (item['status'] == null || item['status'] == 'completed');
    bool chatMessage(Object? message) =>
        message is Map &&
        message['role'] == 'assistant' &&
        validReply(message, 'assistant') &&
        text(message['content']);
    bool googleContent(Object? content) =>
        content is Map &&
        validReply(content, 'model') &&
        parts(content['parts'], null);
    const chatEnds = [null, 'stop', 'length'];
    const messageEnds = [null, 'end_turn', 'max_tokens', 'stop_sequence'];
    const googleEnds = [null, 'STOP', 'MAX_TOKENS'];
    return switch (protocol) {
      AiProtocol.chatCompletions => switch (body['choices']) {
        [final Map<Object?, Object?> choice, ...] =>
          choice['error'] == null &&
              chatEnds.contains(choice['finish_reason']) &&
              chatMessage(choice['message']),
        _ => false,
      },
      AiProtocol.anthropicMessages =>
        validReply(body, 'assistant') &&
            messageEnds.contains(body['stop_reason']) &&
            parts(body['content'], 'text'),
      AiProtocol.responses => switch (body['output']) {
        final List<Object?> output => output.any(
          (item) =>
              item is Map &&
              item['type'] == 'message' &&
              validReply(item, 'assistant') &&
              parts(item['content'], 'output_text'),
        ),
        _ => false,
      },
      AiProtocol.googleInteractions => parts(
        body['outputs'] ?? body['output'],
        'text',
      ),
      AiProtocol.googleGenerateContent => switch (body['candidates']) {
        [final Map<Object?, Object?> candidate, ...] =>
          candidate['error'] == null &&
              googleEnds.contains(candidate['finishReason']) &&
              googleContent(candidate['content']),
        _ => false,
      },
    };
  });

  Map<String, Object> _headers(AiProtocol protocol, String key) =>
      switch (protocol) {
        AiProtocol.anthropicMessages => {
          'x-api-key': key,
          'anthropic-version': '2023-06-01',
        },
        AiProtocol.googleInteractions ||
        AiProtocol.googleGenerateContent => {'x-goog-api-key': key},
        AiProtocol.chatCompletions ||
        AiProtocol.responses => {'Authorization': 'Bearer $key'},
      };
}

/// 在用户确认后，用固定样本测试当前应用实际会采用的请求格式。
extension ModelDiagnostics on ModelPoolService {
  /// 探测只返回能力状态，不保存响应正文。超时、拒绝访问与限流保持未知。
  Future<({Set<ModelFeature> verified, Set<ModelFeature> unsupported})> detect({
    required PoolProvider provider,
    required String model,
    required String key,
    required CancelToken cancelToken,
  }) => _bounded(cancelToken, (token) async {
    final verified = <ModelFeature>{};
    final unsupported = <ModelFeature>{};
    void mark(ModelFeature feature, bool passed) {
      (passed ? verified : unsupported).add(feature);
    }

    void check() {
      if (token.isCancelled) throw token.cancelError!;
    }

    check();
    final client = DioLlmClient(
      baseUrl: provider.baseUrl.replaceFirst(RegExp(r'/+$'), ''),
      protocol: provider.protocol.name,
      model: model,
      dio: _dio,
      keyProvider: () => token.isCancelled ? null : key,
      canSend: () => !token.isCancelled,
      receiveTimeout: const Duration(seconds: 12),
    );
    const prompt = 'Reply with OK.';
    try {
      final reply = await client.reviewOnce(prompt, 64, cancelToken: token);
      final text = reply.text?.trim().isNotEmpty == true;
      mark(ModelFeature.text, text);
      mark(
        ModelFeature.usage,
        text && reply.input != null && reply.output != null,
      );
    } on DioException catch (e) {
      if (const {401, 403, 429}.contains(e.response?.statusCode)) rethrow;
      check();
    } on Object {
      check();
    }
    for (final feature in [
      ModelFeature.streaming,
      ModelFeature.vision,
      ModelFeature.tools,
    ]) {
      if (!provider.allows(feature)) continue;
      check();
      final vision = feature == ModelFeature.vision;
      final tools = feature == ModelFeature.tools;
      final request = LlmRequest(
        model: model,
        messages: [
          ChatMessage(
            role: 'user',
            content: vision
                ? 'Which solid color is shown? Answer with one English color word.'
                : tools
                ? 'Call cc_probe once with value 7.'
                : prompt,
            images: vision ? const [_fixtureImage] : const [],
          ),
        ],
        tools: tools ? const [_fixtureTool] : const [],
      );
      final ok = await _probeChat(client, request, feature, token);
      if (ok != null) mark(feature, ok);
    }
    check();
    if (provider.allows(ModelFeature.asr)) {
      try {
        mark(
          ModelFeature.asr,
          await testAsrModel(
            baseUrl: provider.baseUrl,
            adapter: provider.asrAdapter,
            key: key,
            model: model,
            cancelToken: token,
          ),
        );
      } on DioException catch (e) {
        if (const {400, 404, 405, 415, 422}.contains(e.response?.statusCode)) {
          mark(ModelFeature.asr, false);
        }
      }
    }
    check();
    return (verified: verified, unsupported: unsupported);
  });

  // 64×64 纯蓝 PNG。问题中不透露正确答案。
  static const _fixtureImage =
      'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAIAAAAlC+aJAAAAb0lEQVR4nO3PAQkAAAyEwO9feoshgnABdNvJ8QUNyPEFDcjxBQ3I8QUNyPEFDcjxBQ3I8QUNyPEFDcjxBQ3I8QUNyPEFDcjxBQ3I8QUNyPEFDcjxBQ3I8QUNyPEFDcjxBQ3I8QUNyPEFDcjxBQ2oPcf88OIhvJ6vAAAAAElFTkSuQmCC';
  static const _fixtureTool = ToolSchema(
    id: 'cc_probe',
    description: 'Return the number.',
    jsonSchema: {
      'type': 'object',
      'properties': {
        'value': {'type': 'integer'},
      },
      'required': ['value'],
    },
  );

  Future<bool?> _probeChat(
    DioLlmClient client,
    LlmRequest request,
    ModelFeature feature,
    CancelToken token,
  ) async {
    final stream = StreamIterator(client.chat(request));
    unawaited(token.whenCancel.then((_) => stream.cancel()));
    final text = StringBuffer();
    final args = StringBuffer();
    String? id;
    String? name;
    var ended = false;
    try {
      while (await stream.moveNext()) {
        switch (stream.current) {
          case TextDelta(text: final delta):
            if (text.length + delta.length > 4096) return false;
            text.write(delta);
          case ToolCallStart(:final callId, :final toolId):
            if (id != null) return false;
            id = callId;
            name = toolId;
          case ToolCallName(:final callId, :final toolId):
            if (callId != id) return false;
            name = toolId;
          case ToolCallArgsDelta(:final callId, :final argsDelta):
            if (callId != id || args.length + argsDelta.length > 256) {
              return false;
            }
            args.write(argsDelta);
          case ToolCallEnd(:final callId):
            ended = id == callId;
          case Fail(:final error):
            return error is BadResponse ||
                    error is HttpOther &&
                        const {
                          400,
                          404,
                          405,
                          415,
                          422,
                        }.contains(error.statusCode)
                ? false
                : null;
          case Done():
            if (feature == ModelFeature.tools) {
              if (!ended || name != _fixtureTool.id) return false;
              try {
                return switch (jsonDecode(args.toString())) {
                  {'value': 7} => true,
                  _ => false,
                };
              } on FormatException {
                return false;
              }
            }
            if (id != null) return false;
            final answer = text.toString().trim().toLowerCase();
            return feature == ModelFeature.vision
                ? RegExp(r'^blue[.!]?$').hasMatch(answer)
                : answer.isNotEmpty;
        }
      }
      return null;
    } finally {
      unawaited(stream.cancel());
    }
  }
}
