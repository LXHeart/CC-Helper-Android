import 'package:dio/dio.dart';

import 'model_pool.dart';

class ModelPoolService {
  ModelPoolService({Dio? dio}) : _dio = dio ?? Dio();
  final Dio _dio;

  Future<List<String>> fetchModels({
    required String baseUrl,
    required AiProtocol protocol,
    required String key,
  }) async {
    final url = switch (protocol) {
      AiProtocol.chatCompletions ||
      AiProtocol.responses => '${baseUrl.trimRight()}/models',
      AiProtocol.anthropicMessages => '${baseUrl.trimRight()}/models',
      AiProtocol.googleInteractions ||
      AiProtocol.googleGenerateContent => '${baseUrl.trimRight()}/models',
    };
    final response = await _dio.get<Object?>(
      url,
      options: Options(headers: _headers(protocol, key)),
    );
    final body = response.data;
    final rows = body is Map ? body['data'] ?? body['models'] : null;
    if (rows is! List) throw const FormatException('模型列表格式不正确');
    final models = <String>[];
    for (final row in rows) {
      if (row is! Map) continue;
      final id = row['id'] ?? row['name'];
      if (id is String && id.isNotEmpty) models.add(id);
    }
    if (models.isEmpty) throw const FormatException('服务没有返回可用模型');
    return models;
  }

  Future<bool> testModel({
    required String baseUrl,
    required AiProtocol protocol,
    required String key,
    required String model,
  }) async {
    final root = baseUrl.trimRight();
    final response = switch (protocol) {
      AiProtocol.chatCompletions => await _dio.post<Object?>(
        '$root/chat/completions',
        data: {
          'model': model,
          'messages': [
            {'role': 'user', 'content': 'Reply with OK.'},
          ],
          'max_tokens': 4,
        },
        options: Options(headers: _headers(protocol, key)),
      ),
      AiProtocol.anthropicMessages => await _dio.post<Object?>(
        '$root/messages',
        data: {
          'model': model,
          'max_tokens': 4,
          'messages': [
            {'role': 'user', 'content': 'Reply with OK.'},
          ],
        },
        options: Options(headers: _headers(protocol, key)),
      ),
      AiProtocol.responses => await _dio.post<Object?>(
        '$root/responses',
        data: {
          'model': model,
          'input': 'Reply with OK.',
          'max_output_tokens': 4,
        },
        options: Options(headers: _headers(protocol, key)),
      ),
      AiProtocol.googleInteractions => await _dio.post<Object?>(
        '$root/interactions',
        data: {'model': model, 'input': 'Reply with OK.'},
        options: Options(headers: _headers(protocol, key)),
      ),
      AiProtocol.googleGenerateContent => await _dio.post<Object?>(
        '$root/${model.startsWith('models/') ? model : 'models/$model'}:generateContent',
        data: {
          'contents': [
            {
              'parts': [
                {'text': 'Reply with OK.'},
              ],
            },
          ],
          'generationConfig': {'maxOutputTokens': 4},
        },
        options: Options(headers: _headers(protocol, key)),
      ),
    };
    return response.statusCode != null &&
        response.statusCode! >= 200 &&
        response.statusCode! < 300;
  }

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
