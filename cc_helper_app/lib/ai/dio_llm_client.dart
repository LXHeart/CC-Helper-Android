// ============================================================================
// ai/dio_llm_client.dart —— C-3 的**实装**：dio + SSE 自解
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-3「LLM 客户端接口」
//       + requirements/agent-chat.md §4（降级）/ §7（CHAT-F05）
//
// 【与冻结契约的关系】
//   · 冻结契约在 `llm_client.dart`（`LlmClient` / `LlmEvent` / `LlmError`）；
//     事件集合**有版本沿革**（见 llm_client.dart【契约版本沿革】）：
//     2026-11-25-1 增补 `ToolCallName`（D-B8-01 流式 tool_calls 名称分片）——
//     既有事件字段与语义未改；本文件是该契约的**实现**（接口在前、实现在后）。
//
// 【端点口径】（照搬 cc_helper_app/tool/l1_golden/source/utils/ai.js 实测注释）
//   · `POST https://api.minimaxi.com/v1/chat/completions`（国内域名、OpenAI 兼容）；
//   · `Authorization: Bearer <用户自配 key>`；
//   · 模型默认 `MiniMax-M2.7`（2026-12-05 用户指定）。
//
// 【降级纪律】
//   · **未配 key 不发请求**（DoD 98）→ 直接产出 `Fail(NoKey)`，零网络动作；
//   · HTTP 401/403 → `Auth`；超时 → `Timeout`；连不上 → `Network`；
//     其他 HTTP 码 → `HttpOther(code)`；帧结构不可解析 → `BadResponse`；
//   · **用户主动取消** → 流静默结束（不报失败）：取消不是失败，是用户的选择；
//   · `[DONE]` 或完整的 `stop` / `tool_calls` 终帧结束流；
//     两者都没有就断流 → `Network`，不把半截响应当作完成。
//
// 【tool_calls 口径】
//   本批**只解析并透传结构化**（`ToolCallStart` / `ToolCallName` /
//   `ToolCallArgsDelta` / `ToolCallEnd`），**不执行**——工具执行与结果卡片属批 2（§4 批 2 内容）。
//   ⚠️ 国内域名 SSE + tool_calls 的**组合行为**是 AF-2 保留子项，
//      真实 key 联调前**流式呈现不作承诺**（验收只认「回复完整到达」）。
//
// 【D-B8-01 修复（批 8 · 2026-11-25）：name 与 id 分片到达】
//   OpenAI 兼容网关**可能把 `function.name` 放在后续不带 `id` 的分片**
//   （`{index:0,function:{name:"kit.lunar"}}`）。旧口径只在**带 id 的那个分片**
//   取名字 → 后续分片的名字被静默丢弃 → 工具 id 为空 → 执行器按「未知工具」失败
//   （失败卡把空名原样插进「」）。
//   本文件的修法（**不改协议语义、不改既有事件语义**）：
//     ① **按 index 记忆 name**（`_ToolCallTracker`，可多次分片拼接）；
//     ② 带 id 的分片若缺 name → **用已记忆值**（不再交空串）；
//     ③ 后续不带 id 的 name 分片 → 补发 **名称更新事件**（`ToolCallName`），
//        **不静默丢弃**；队列据此按 callId 回填工具 id。
// ============================================================================

import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../settings/model_calls.dart';
import 'llm_client.dart';
import 'sse_parser.dart';

part 'review_call.dart';

/// LLM 服务商标识（批 9 S7：首次出网说明的**身份组成部分**；与端点指纹配合，
///   **不以 API key 明文作身份**）。
const String kLlmProviderId = 'minimax';

/// LLM 服务商基址（国内域名；ai.js 实测口径）。
const String kLlmBaseUrl = 'https://api.minimaxi.com/v1';

/// 默认对话模型（2026-12-05 用户指定；设置展示与连接检查使用同一值）。
const String kLlmModel = 'MiniMax-M2.7';

/// 流结束哨兵（OpenAI 兼容 SSE 口径）。
const String kSseDone = '[DONE]';

/// dio 版 LLM 客户端（SSE 流式 + tool_calls 解析）。
class DioLlmClient implements LlmClient {
  /// 构造 dio 版 LLM 客户端。
  ///
  /// [keyProvider] 每次请求时**同步**取当前密钥——密钥在设置页配置后即时生效，
  /// 且**明文只在内存**（不进日志、不回显，OV-7）。
  DioLlmClient({
    required this.keyProvider,
    this.canSend,
    this.baseUrl = kLlmBaseUrl,
    this.model = kLlmModel,
    this.protocol = 'chatCompletions',
    Dio? dio,
    this.connectTimeout = const Duration(seconds: 10),
    this.receiveTimeout = const Duration(seconds: 60),
  }) : _dio = dio ?? Dio();

  /// 密钥读取口（返回 null / 空串 = 未配置 → 不发请求）。
  final FutureOr<String?> Function() keyProvider;

  /// 读取密钥后，重新确认本轮目的地仍有效。
  final bool Function()? canSend;

  /// 服务商基址。
  final String baseUrl;

  /// 默认模型。
  final String model;

  /// Fixed wire protocol selected for this provider.
  final String protocol;

  /// 连接超时。
  final Duration connectTimeout;

  /// 接收超时。
  final Duration receiveTimeout;

  final Dio _dio;

  @override
  Stream<LlmEvent> chat(LlmRequest req) {
    final cancelToken = CancelToken();
    var cancelled = false;
    late final StreamController<LlmEvent> controller;
    controller = StreamController<LlmEvent>(
      onListen: () {
        unawaited(_run(req, controller, cancelToken, () => cancelled));
      },
      onCancel: () {
        // 用户主动取消 → 停掉底层请求；**不**产出失败事件。
        cancelled = true;
        if (!cancelToken.isCancelled) {
          cancelToken.cancel('调用方取消');
        }
      },
    );
    return controller.stream;
  }

  /// 跑一次请求并把事件灌进 [controller]。
  Future<void> _run(
    LlmRequest req,
    StreamController<LlmEvent> controller,
    CancelToken cancelToken,
    bool Function() cancelled,
  ) async {
    if (protocol == 'googleInteractions' &&
        (req.tools.isNotEmpty ||
            req.messages.any(
              (m) =>
                  m.images.isNotEmpty ||
                  m.toolCalls.isNotEmpty ||
                  m.role == 'tool',
            ))) {
      controller.add(const Fail(OutboundBlocked()));
      await controller.close();
      return;
    }
    String? key;
    try {
      key = await keyProvider();
    } on Object {
      controller.add(const Fail(LlmError.noKey));
      await controller.close();
      return;
    }
    if (cancelled() || canSend?.call() == false) {
      controller.add(const Fail(OutboundBlocked()));
      await controller.close();
      return;
    }
    if (key == null || key.trim().isEmpty) {
      // DoD 98：未配 key 不发任何请求。
      controller.add(const Fail(LlmError.noKey));
      await controller.close();
      return;
    }
    if (protocol != 'chatCompletions') {
      await _runAlternate(req, key, controller, cancelToken, cancelled);
      return;
    }

    final parser = SseParser();
    final tracker = _ToolCallTracker();
    var done = false;
    var failed = false;

    try {
      // ⚠️ dio 的 `Options` **不带** `cancelToken`（只有 `RequestOptions` 带）→
      //    要支持「用户取消 → 停掉底层请求」，必须走 `dio.fetch(RequestOptions)`。
      final response = await _dio.fetch<Object?>(
        RequestOptions(
          path: '$baseUrl/chat/completions',
          data: _buildBody(req),
          onSendProgress: modelCalls
              .timing(req.operationId)
              ?.startRequest(req.tools.length),
          method: 'POST',
          followRedirects: false,
          headers: <String, Object>{
            'Authorization': 'Bearer $key',
            'Content-Type': 'application/json',
            'Accept': 'text/event-stream',
          },
          responseType: ResponseType.stream,
          connectTimeout: connectTimeout,
          receiveTimeout: receiveTimeout,
          sendTimeout: receiveTimeout,
          cancelToken: cancelToken,
          validateStatus: (status) =>
              status != null && status >= 200 && status < 300,
        ),
      );

      final body = response.data;
      if (body is! ResponseBody) {
        controller.add(const Fail(LlmError.badResponse));
        await controller.close();
        return;
      }

      // 允许结束帧之后单独返回用量。网关只发心跳或保持长连接时也能及时结束。
      final chunks = StreamIterator(body.stream);
      final tail = Stopwatch();
      try {
        while (!done && !failed) {
          final remaining = const Duration(seconds: 2) - tail.elapsed;
          if (remaining <= Duration.zero) break;
          final next = chunks.moveNext();
          final received = tail.isRunning
              ? await next.timeout(remaining, onTimeout: () => false)
              : await next;
          if (!received) break;
          parser.addBytes(chunks.current);
          for (final frame in parser.takeFrames()) {
            for (final event in _mapFrame(frame, tracker)) {
              controller.add(event);
              if (event is Done) done = true;
              if (event is Fail) failed = true;
            }
            if (done || failed) break;
          }
          if (tracker.finished && !tail.isRunning) tail.start();
        }
      } finally {
        unawaited(chunks.cancel());
      }
      if (!done && !failed) {
        parser.flush();
        for (final frame in parser.takeFrames()) {
          for (final event in _mapFrame(frame, tracker)) {
            controller.add(event);
            if (event is Done) done = true;
            if (event is Fail) failed = true;
          }
          if (done || failed) break;
        }
      }

      // 部分网关在 finish_reason 后直接关闭连接，不另发 [DONE]。
      if (!done && !failed && tracker.finished && !cancelled()) {
        controller.add(Done(tokens: tracker.tokens, costCny: tracker.costCny));
        done = true;
      }
      if (done || failed) {
        // 已到正常终态或失败态，直接收流，不再叠加「中断」。
        await controller.close();
        return;
      }
      if (cancelled()) {
        // 主动取消 → 静默结束（不是失败）。
        await controller.close();
        return;
      }
      // 流结束却没有明确终态 → 映射到失败态。
      controller.add(const Fail(LlmError.network));
      await controller.close();
    } on SseLimitExceeded {
      if (!cancelled()) {
        cancelToken.cancel('SSE 超限');
        controller.add(const Fail(BadResponse(tooLarge: true)));
      }
      await controller.close();
    } on DioException catch (error) {
      if (cancelled()) {
        await controller.close();
        return;
      }
      controller.add(Fail(mapDioError(error)));
      await controller.close();
    } on Object catch (_) {
      // 兜底：任何未预期异常都不得把流留在「静默挂起」状态（CHAT-F05 禁止长时间静默）。
      controller.add(const Fail(LlmError.unknown));
      await controller.close();
    }
  }

  Future<void> _runAlternate(
    LlmRequest req,
    String key,
    StreamController<LlmEvent> controller,
    CancelToken cancelToken,
    bool Function() cancelled,
  ) async {
    try {
      final response = await _dio.fetch<Object?>(
        RequestOptions(
          path: _alternatePath(req.model),
          data: _alternateBody(req),
          onSendProgress: modelCalls
              .timing(req.operationId)
              ?.startRequest(req.tools.length),
          method: 'POST',
          followRedirects: false,
          headers: {
            ..._alternateHeaders(key),
            'Content-Type': 'application/json',
          },
          responseType: ResponseType.json,
          connectTimeout: connectTimeout,
          receiveTimeout: receiveTimeout,
          sendTimeout: receiveTimeout,
          cancelToken: cancelToken,
          validateStatus: (status) =>
              status != null && status >= 200 && status < 300,
        ),
      );
      if (cancelled()) {
        await controller.close();
        return;
      }
      final rawBody = response.data;
      final body = rawBody is String ? jsonDecode(rawBody) : rawBody;
      if (body is! Map) {
        controller.add(const Fail(LlmError.badResponse));
        await controller.close();
        return;
      }
      final events = _alternateEvents(body, req.messages.length);
      if (events.isEmpty) {
        controller.add(const Fail(LlmError.badResponse));
      } else {
        for (final event in events) {
          controller.add(event);
        }
        controller.add(Done(tokens: _usage(body), costCny: _costCny(body)));
      }
      await controller.close();
    } on DioException catch (error) {
      if (!cancelled()) controller.add(Fail(mapDioError(error)));
      await controller.close();
    } on Object {
      if (!cancelled()) controller.add(const Fail(LlmError.unknown));
      await controller.close();
    }
  }

  String _alternatePath(String requestModel) {
    final root = baseUrl.replaceAll(RegExp(r'/$'), '');
    return switch (protocol) {
      'anthropicMessages' => '$root/messages',
      'responses' => '$root/responses',
      'googleInteractions' => '$root/interactions',
      'googleGenerateContent' =>
        '$root/${requestModel.startsWith('models/') ? requestModel : 'models/$requestModel'}:generateContent',
      _ => '$root/chat/completions',
    };
  }

  Map<String, Object?> _alternateBody(LlmRequest req) {
    final selectedModel = req.model.isEmpty ? model : req.model;
    final lastUser = req.messages.lastIndexWhere(
      (message) => message.role == 'user',
    );
    List<String> images(int i) =>
        i == lastUser ? req.messages[i].images : const [];
    if (protocol == 'anthropicMessages') {
      final system = req.messages
          .where((message) => message.role == 'system')
          .map((message) => message.content)
          .join('\n');
      return {
        'model': selectedModel,
        'max_tokens': 4096,
        if (system.isNotEmpty) 'system': system,
        'messages': [
          for (final (i, message) in req.messages.indexed)
            if (message.role != 'system')
              if (message.role == 'tool')
                {
                  'role': 'user',
                  'content': [
                    {
                      'type': 'tool_result',
                      'tool_use_id': message.toolCallId,
                      'content': message.content,
                    },
                  ],
                }
              else
                {
                  'role': message.role == 'assistant' ? 'assistant' : 'user',
                  'content': [
                    if (message.content.isNotEmpty)
                      {'type': 'text', 'text': message.content},
                    for (final image in images(i)) _anthropicImage(image),
                    for (final call in message.toolCalls)
                      {
                        'type': 'tool_use',
                        'id': call.id,
                        'name': call.name,
                        'input': jsonDecode(call.arguments),
                      },
                  ],
                },
        ],
        if (req.tools.isNotEmpty)
          'tools': [
            for (final tool in req.tools)
              {
                'name': tool.id,
                'description': tool.description,
                'input_schema': tool.jsonSchema,
              },
          ],
      };
    }
    if (protocol == 'googleGenerateContent') {
      final system = req.messages
          .where((message) => message.role == 'system')
          .map((message) => message.content)
          .join('\n');
      return {
        if (system.isNotEmpty)
          'systemInstruction': {
            'parts': [
              {'text': system},
            ],
          },
        'contents': _googleContents(req.messages, lastUser),
        if (req.tools.isNotEmpty)
          'tools': [
            {
              'functionDeclarations': [
                for (final tool in req.tools)
                  {
                    'name': tool.id,
                    'description': tool.description,
                    'parameters': tool.jsonSchema,
                  },
              ],
            },
          ],
      };
    }
    if (protocol == 'googleInteractions') {
      return {
        'model': selectedModel,
        'input': [
          for (final message in req.messages)
            {'role': message.role, 'content': message.content},
        ],
      };
    }
    return {
      'model': selectedModel,
      'input': [
        for (final (i, message) in req.messages.indexed)
          if (message.role == 'tool')
            {
              'type': 'function_call_output',
              'call_id': message.toolCallId,
              'output': message.content,
            }
          else ...[
            {
              'type': 'message',
              'role': message.role,
              'content': [
                {
                  'type': message.role == 'assistant'
                      ? 'output_text'
                      : 'input_text',
                  'text': message.content,
                },
                for (final image in images(i))
                  {'type': 'input_image', 'image_url': image},
              ],
            },
            for (final call in message.toolCalls)
              {
                'type': 'function_call',
                'call_id': call.id,
                'name': call.name,
                'arguments': call.arguments,
              },
          ],
      ],
      if (req.tools.isNotEmpty)
        'tools': [
          for (final tool in req.tools)
            {
              'type': 'function',
              'name': tool.id,
              'description': tool.description,
              'parameters': tool.jsonSchema,
            },
        ],
    };
  }

  List<Map<String, Object>> _googleContents(
    List<ChatMessage> messages,
    int lastUser,
  ) {
    final contents = <Map<String, Object>>[];
    List<Map<String, Object>>? responses;
    for (final (index, message) in messages.indexed) {
      if (message.role == 'system') continue;
      if (message.role == 'tool') {
        // Parallel calls share one result turn. Never send the result as raw
        // user text a second time, especially when it contains personal data.
        if (responses == null) {
          responses = [];
          contents.add({'role': 'user', 'parts': responses});
        }
        responses.add({
          'functionResponse': {
            'id': message.toolCallId,
            'name': message.name,
            'response': {'result': message.content},
          },
        });
        continue;
      }
      responses = null;
      contents.add({
        'role': message.role == 'assistant' ? 'model' : 'user',
        'parts': [
          if (message.content.isNotEmpty) {'text': message.content},
          if (index == lastUser)
            for (final image in message.images) _googleInlineImage(image),
          for (final call in message.toolCalls)
            {
              'functionCall': {
                'id': call.id,
                'name': call.name,
                'args': jsonDecode(call.arguments),
              },
            },
        ],
      });
    }
    return contents;
  }

  Map<String, Object> _alternateHeaders(String key) => switch (protocol) {
    'anthropicMessages' => {
      'x-api-key': key,
      'anthropic-version': '2023-06-01',
    },
    'googleInteractions' || 'googleGenerateContent' => {'x-goog-api-key': key},
    _ => {'Authorization': 'Bearer $key'},
  };

  Map<String, Object?> _googleInlineImage(String dataUrl) {
    final separator = dataUrl.indexOf(',');
    if (separator < 0) return {'text': '[image unavailable]'};
    final header = dataUrl.substring(0, separator);
    final mime =
        RegExp(r'data:([^;]+)').firstMatch(header)?.group(1) ?? 'image/jpeg';
    return {
      'inlineData': {
        'mimeType': mime,
        'data': dataUrl.substring(separator + 1),
      },
    };
  }

  Map<String, Object?> _anthropicImage(String dataUrl) {
    final separator = dataUrl.indexOf(',');
    if (separator < 0) {
      return {'type': 'text', 'text': '[image unavailable]'};
    }
    final header = dataUrl.substring(0, separator);
    final mediaType =
        RegExp(r'data:([^;]+)').firstMatch(header)?.group(1) ?? 'image/jpeg';
    return {
      'type': 'image',
      'source': {
        'type': 'base64',
        'media_type': mediaType,
        'data': dataUrl.substring(separator + 1),
      },
    };
  }

  List<LlmEvent> _alternateEvents(Map<dynamic, dynamic> body, int round) {
    if (protocol == 'anthropicMessages') {
      final content = body['content'];
      if (content is! List) return const [];
      return [
        for (final item in content)
          if (item is Map && item['type'] == 'text' && item['text'] is String)
            TextDelta(item['text'] as String)
          else if (item is Map &&
              item['type'] == 'tool_use' &&
              item['name'] is String) ...[
            ToolCallStart(
              callId: item['id'] as String? ?? 'alt-tool',
              toolId: item['name'] as String,
            ),
            ToolCallArgsDelta(
              callId: item['id'] as String? ?? 'alt-tool',
              argsDelta: jsonEncode(item['input'] ?? {}),
            ),
            ToolCallEnd(callId: item['id'] as String? ?? 'alt-tool'),
          ],
      ];
    }
    if (protocol == 'googleGenerateContent') {
      final candidates = body['candidates'];
      if (candidates is! List ||
          candidates.isEmpty ||
          candidates.first is! Map) {
        return const [];
      }
      final content = (candidates.first as Map)['content'];
      if (content is! Map || content['parts'] is! List) return const [];
      final events = <LlmEvent>[];
      final ids = <String>{};
      for (final part in content['parts'] as List) {
        if (part is Map && part['text'] is String) {
          events.add(TextDelta(part['text'] as String));
        }
        final call = part is Map ? part['functionCall'] : null;
        if (call is Map && call['name'] is String) {
          final callId =
              call['id'] as String? ?? 'google-tool-$round-${ids.length}';
          if (callId.isEmpty || !ids.add(callId)) return const [];
          events.add(
            ToolCallStart(callId: callId, toolId: call['name'] as String),
          );
          events.add(
            ToolCallArgsDelta(
              callId: callId,
              argsDelta: jsonEncode(call['args'] ?? {}),
            ),
          );
          events.add(ToolCallEnd(callId: callId));
        }
      }
      return events;
    }
    final choices = body['choices'];
    if (choices is List && choices.isNotEmpty && choices.first is Map) {
      final message = (choices.first as Map)['message'];
      if (message is Map && message['content'] is String) {
        return [TextDelta(message['content'] as String)];
      }
    }
    final output = body['output_text'];
    if (output is String) return [TextDelta(output)];
    final responseItems = body['output'];
    if (protocol == 'responses' && responseItems is List) {
      final events = <LlmEvent>[];
      for (final item in responseItems) {
        if (item is! Map) continue;
        final content = item['content'];
        if (content is List) {
          for (final part in content) {
            if (part is Map && part['text'] is String) {
              events.add(TextDelta(part['text'] as String));
            }
          }
        }
        if (item['type'] == 'function_call' && item['name'] is String) {
          final id =
              item['call_id'] as String? ??
              item['id'] as String? ??
              'response-tool';
          events.add(ToolCallStart(callId: id, toolId: item['name'] as String));
          events.add(
            ToolCallArgsDelta(
              callId: id,
              argsDelta: item['arguments'] as String? ?? '{}',
            ),
          );
          events.add(ToolCallEnd(callId: id));
        }
      }
      return events;
    }
    final interactionOutput = body['outputs'] ?? body['output'];
    if (interactionOutput is List) {
      return [
        for (final item in interactionOutput)
          if (item is Map && item['text'] is String)
            TextDelta(item['text'] as String),
      ];
    }
    return const [];
  }

  /// 组装请求体（OpenAI 兼容）。
  ///
  /// 【附件图片】没有任何图片时请求体与增补前**完全一致**（`content` 恒为字符串）。
  /// 有图片时，只有请求里**最后一条 user 消息**（且它带了非空 images）的 `content`
  /// 序列化成 OpenAI 兼容数组：`[{type:"text",text:正文},{type:"image_url",
  /// image_url:{url:dataURL}}, …]`；更早的 user 消息即使带 images 也只发文本。
  Map<String, Object?> _buildBody(LlmRequest req) {
    var lastUserIndex = -1;
    for (var index = req.messages.length - 1; index >= 0; index -= 1) {
      if (req.messages[index].role == 'user') {
        lastUserIndex = index;
        break;
      }
    }
    final body = <String, Object?>{
      'model': req.model.isEmpty ? model : req.model,
      'messages': <Map<String, Object?>>[
        for (final (index, message) in req.messages.indexed)
          <String, Object?>{
            'role': message.role,
            'content': index == lastUserIndex && message.images.isNotEmpty
                ? <Map<String, Object?>>[
                    <String, Object?>{'type': 'text', 'text': message.content},
                    for (final image in message.images)
                      <String, Object?>{
                        'type': 'image_url',
                        'image_url': <String, Object?>{'url': image},
                      },
                  ]
                : message.content,
            if (message.toolCallId != null) 'tool_call_id': message.toolCallId,
            if (message.name != null) 'name': message.name,
            if (message.toolCalls.isNotEmpty)
              'tool_calls': <Map<String, Object?>>[
                for (final call in message.toolCalls)
                  <String, Object?>{
                    'id': call.id,
                    'type': 'function',
                    'function': <String, Object?>{
                      'name': call.name,
                      'arguments': call.arguments,
                    },
                  },
              ],
          },
      ],
      'stream': req.stream,
      // MiniMax M2.7 can embed thinking in content as <think>...</think>.
      // Request separate reasoning fields so only answer text reaches TextDelta.
      'reasoning_split': true,
    };
    if (req.tools.isNotEmpty) {
      body['tools'] = <Map<String, Object?>>[
        for (final tool in req.tools)
          <String, Object?>{
            'type': 'function',
            'function': <String, Object?>{
              'name': tool.id,
              'description': tool.description,
              'parameters': tool.jsonSchema,
            },
          },
      ];
    }
    return body;
  }

  double? _costCny(Map<Object?, Object?> body) {
    final usage = body['usage'] ?? body['usageMetadata'];
    if (usage is! Map) return null;
    final value =
        usage['cost_cny'] ??
        (usage['currency'] == 'CNY' ? usage['cost'] : null);
    return value is num && value.isFinite && value >= 0
        ? value.toDouble()
        : null;
  }

  int? _usage(Map<Object?, Object?> body) {
    final usage = body['usage'] ?? body['usageMetadata'];
    if (usage is! Map) return null;
    final total = usage['total_tokens'] ?? usage['totalTokenCount'];
    if (total is int && total >= 0) return total;
    final input =
        usage['input_tokens'] ??
        usage['prompt_tokens'] ??
        usage['promptTokenCount'];
    final output =
        usage['output_tokens'] ??
        usage['completion_tokens'] ??
        usage['candidatesTokenCount'];
    if (input is! int || input < 0 || output is! int || output < 0) return null;
    final sum = input + output;
    return sum >= 0 ? sum : null;
  }

  /// 把一条 SSE 帧映射成 0..n 个 [LlmEvent]。
  List<LlmEvent> _mapFrame(SseFrame frame, _ToolCallTracker tracker) {
    final data = frame.data.trim();
    if (data.isEmpty) return const <LlmEvent>[];
    if (data == kSseDone) {
      return [Done(tokens: tracker.tokens, costCny: tracker.costCny)];
    }

    Object? decoded;
    try {
      decoded = jsonDecode(data);
    } on Object {
      // 帧结构不可解析 → 坏结构（→ `llmDegraded`）。
      return const <LlmEvent>[Fail(LlmError.badResponse)];
    }
    if (decoded is! Map<String, Object?>) {
      return const <LlmEvent>[Fail(LlmError.badResponse)];
    }
    final tokens = _usage(decoded);
    final cost = _costCny(decoded);
    tracker.tokens = tokens ?? tracker.tokens;
    tracker.costCny = cost ?? tracker.costCny;
    // 结束原因只终止内容生成。随后仍可接收用量，但不得再执行工具或追加正文。
    if (tracker.finished) return const [];
    final choices = decoded['choices'];
    if ((choices == null || choices is List && choices.isEmpty) &&
        (tokens != null || cost != null)) {
      return const [];
    }
    if (choices is! List<Object?> || choices.isEmpty) {
      return const <LlmEvent>[Fail(LlmError.badResponse)];
    }
    final choice = choices.first;
    if (choice is! Map<String, Object?>) {
      return const <LlmEvent>[Fail(LlmError.badResponse)];
    }

    final events = <LlmEvent>[];
    final delta = choice['delta'];
    final finishReason = choice['finish_reason'];
    if (delta is Map<String, Object?>) {
      // The request separates thinking. Ignore reasoning_content and the alternate
      // reasoning_details shape; content is answer text, including literal tags.
      final content = delta['content'];
      if (content is String && content.isNotEmpty) {
        events.add(TextDelta(content));
      }
      final toolCalls = delta['tool_calls'];
      if (toolCalls is List<Object?>) {
        for (final raw in toolCalls) {
          if (raw is! Map<String, Object?>) continue;
          final index = raw['index'] is int ? raw['index']! as int : 0;
          final rawCallId = raw['id'];
          final callId = rawCallId is String && rawCallId.isNotEmpty
              ? rawCallId
              : null;
          final function = raw['function'];
          final nameFragment = function is Map<String, Object?>
              ? function['name']
              : null;
          final arguments = function is Map<String, Object?>
              ? function['arguments']
              : null;

          // ⚠️ **D-B8-01**：name **按 index 记忆**（可多次分片拼接）——
          //    网关可能把 name 放在后续**不带 id** 的分片里；记忆之后：
          //    ① 带 id 的分片缺 name → 用记忆值（不再交空串）；
          //    ② 名字后到 → 补发名称更新事件（**不静默丢弃**）。
          final name = tracker.rememberName(index, nameFragment);
          if (callId != null) {
            tracker.remember(index, callId);
          }
          // 已知 id（本次带的或之前记住的）——按 index 对上号。
          final knownCallId = tracker.callIdOf(index);

          if (callId != null) {
            // 带 id 的分片 → 工具调用开始（toolId = **记忆到的**名字）。
            tracker.markEmittedName(index, name);
            events.add(ToolCallStart(callId: callId, toolId: name));
          } else if (name.isNotEmpty && knownCallId != null) {
            // 后续**不带 id** 的 name 分片 → 名称更新事件（名字后到才发）。
            if (tracker.markEmittedName(index, name)) {
              events.add(ToolCallName(callId: knownCallId, toolId: name));
            }
          }
          if (arguments is String && arguments.isNotEmpty) {
            events.add(
              ToolCallArgsDelta(
                callId: knownCallId ?? '',
                argsDelta: arguments,
              ),
            );
          }
        }
      }
    }
    if (finishReason == 'tool_calls') {
      final callId = tracker.lastCallId;
      if (callId != null) {
        events.add(ToolCallEnd(callId: callId));
        tracker.finished = true;
      } else {
        events.add(const Fail(LlmError.badResponse));
      }
    } else if (finishReason == 'stop') {
      tracker.finished = true;
    }
    return events;
  }
}

/// dio 异常 → [LlmError] 分类映射。
LlmError mapDioError(DioException error) {
  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return const Timeout();
    case DioExceptionType.connectionError:
    case DioExceptionType.badCertificate:
      return const Network();
    case DioExceptionType.badResponse:
      final code = error.response?.statusCode ?? 0;
      if (code == 401 || code == 403) return const Auth();
      return HttpOther(code);
    case DioExceptionType.cancel:
      return const Network();
    case DioExceptionType.unknown:
      return const Unknown();
  }
}

/// tool_calls 跨帧跟踪（`index` → `callId` / 累计函数名）。
///
/// 【D-B8-01】除 `callId` 外**按 index 记忆函数名**：
///   · 网关可能把 `function.name` 放在**后续不带 id 的分片**（名字后到）；
///   · 也可能把名字**拆成多片**（分片拼接）；
///   · 也可能**整名重复下发**（重复分片按「重复」忽略，不叠加成 `kit.kit.lunar`）。
class _ToolCallTracker {
  bool finished = false;
  int? tokens;
  double? costCny;
  final Map<int, String> _callIds = <int, String>{};

  /// 累计函数名（`index` → 累计后的完整名字）。
  final Map<int, String> _names = <int, String>{};

  /// 最近一次收到的名字分片（`index` → 分片原文；用于识别「重复下发」）。
  final Map<int, String> _lastNameFragments = <int, String>{};

  /// 已下发给上层的名字（`index` → 名字；用于判断是否需要补发名称更新事件）。
  final Map<int, String> _emittedNames = <int, String>{};

  /// 记住某索引的调用 id。
  void remember(int index, String callId) => _callIds[index] = callId;

  /// 取某索引的调用 id。
  String? callIdOf(int index) => _callIds[index];

  /// 最近一次见到的调用 id。
  String? get lastCallId {
    if (_callIds.isEmpty) return null;
    final keys = _callIds.keys.toList()..sort();
    return _callIds[keys.last];
  }

  /// 记下某个名字分片，返回**累计后的完整名字**（无名字时返回已累计的值）。
  ///
  /// 归一口径：
  ///   · 首次见到分片 → 直接作为累计值；
  ///   · **与上一分片逐字相同** → 判为「整名重复下发」→ **忽略**（不叠加）；
  ///   · 新分片**以累计值为前缀** → 判为「整名后到」→ **覆盖**（取更完整者）；
  ///   · 累计值**以新分片为前缀**（更短）→ 判为「旧前缀非单调回发」→ **忽略**
  ///     （批 8 复核 P3② 加固：先 `kit.lunar` 再回发 `kit.` 不再拼出
  ///     `kit.lunarkit.` 这类垃圾名 —— 网关回发旧前缀没有新信息）；
  ///   · 其余 → 判为「分片续传」→ **拼接**。
  ///     （已知取舍：合法的「重复块续传」如 `aa` 拆 `a`+`a` 会被「逐字相同」
  ///     规则吞掉 —— 对点分工具 id 形态风险极低，批 8 复核已登记。）
  String rememberName(int index, Object? fragment) {
    if (fragment is! String || fragment.isEmpty) return _names[index] ?? '';
    final current = _names[index] ?? '';
    if (current.isEmpty) {
      _names[index] = fragment;
      _lastNameFragments[index] = fragment;
      return fragment;
    }
    final lastFragment = _lastNameFragments[index] ?? '';
    if (fragment == lastFragment) return current;
    if (fragment.startsWith(current)) {
      // 整名后到 → 覆盖（取更完整者）。
      _names[index] = fragment;
      _lastNameFragments[index] = fragment;
      return fragment;
    }
    if (current.startsWith(fragment)) {
      // 旧前缀回发（比累计值更短）→ 没有新信息 → 忽略（P3② 加固）。
      return current;
    }
    _names[index] = current + fragment;
    _lastNameFragments[index] = fragment;
    return _names[index]!;
  }

  /// 记下「已下发给上层的名字」；返回 true = 与上次不同（需要补发名称更新事件）。
  ///
  /// 空名字**不记录**（= 尚未知名字）→ 名字后到时才算「变了」。
  bool markEmittedName(int index, String name) {
    if (name.isEmpty) return false;
    if (_emittedNames[index] == name) return false;
    _emittedNames[index] = name;
    return true;
  }
}
