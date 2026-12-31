// ============================================================================
// ai/dio_asr_client.dart —— C-2 的**实装**：dio multipart 上传
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-2（冻结契约）
//       + requirements/agent-chat.md §2.5（CHAT-AC-22~28/30）
//       + docs/android/architecture/development-plan.md §4 批 5
//       + 端点口径照搬 cc_helper_app/tool/l1_golden/source/utils/ai.js 实测注释
//
// 【与冻结契约的关系】
//   · 冻结契约在 `asr_client.dart`（`AsrClient` / `AsrRequest` / `AsrResult` /
//     `AsrError`）——**不改**；本文件是它的**实现**（接口在前、实现在后，§1.1）。
//
// 【端点口径】（C-2 冻结 + ai.js 实测；2026-11-23 补核①见交付文档）
//   · `POST https://api.minimaxi.com/v1/speech_to_text`（国内域名；ai.js 实测背书）；
//   · multipart 字段 `file`（二进制）+ `model=asr-1.0` + `language=zh` +
//     `response_format=json`（ai.js 实测口径；官方文档同口径，`model` 枚举仅
//     `asr-1.0`，传别的模型返回 400）；
//   · `Authorization: Bearer <用户自配 key>`。
//
// 【错误通道（**两条都认**）】
//   ① **业务码通道**（ai.js 实测）：HTTP 200 下用 `base_resp.status_code`
//      表达业务错误（非 0 即错误）；
//   ② **HTTP 码通道**（官方文档口径）：错误体为 OpenAI 风格
//      `{type, error:{type,message,http_code}, request_id}`，**HTTP 状态码即
//      错误码**（401 鉴权 / 400 参数 / 402 余额 / 413 体积 / 422 涉敏 /
//      429 限流 / 500 服务端）。
//   → 两条通道都映射到 [AsrError] 的十个分类之一（映射表见下）。
//
// 【边界纪律】
//   · **无 key 不发请求**（抛 [NoKey]，DoD 98）；
//   · 识别请求直接使用内存音频，回放文件由聊天服务管理；
//   · 识别文本**只用于回填输入框**（不直接发送、不落库）；
//   · `stream=true` **不用**（按住-松手-整段回填模式）。
// ============================================================================

import 'dart:convert';
import 'dart:async';

import 'package:dio/dio.dart';

import '../settings/model_calls.dart';
import 'asr_client.dart';

/// ASR 服务商基址（国内域名；ai.js 实测口径 + C-2 冻结契约）。
const String kAsrBaseUrl = 'https://api.minimaxi.com/v1';

/// ASR 模型（该端点**只接受** `asr-1.0`；传别的模型返回 `400 invalid model`）。
const String kAsrModel = 'asr-1.0';

/// 识别语种（BCP-47；`zh` = 中文）。
const String kAsrLanguage = 'zh';

/// 返回格式（`json` = 整段文本；其余 `verbose_json`/`srt`/`vtt` 本期不用）。
const String kAsrResponseFormat = 'json';

/// 单次音频**体积**上限（50 MB；官方口径，超限上游返回 HTTP 413）。
const int kAsrMaxAudioBytes = 50 * 1024 * 1024;

/// 单次音频**时长**上限（500 秒；官方口径，超限上游返回 HTTP 400）。
///
/// ⚠️ 采集侧 60s 先行收尾（AD-012 ⑫）→ 客户端**不触达**该上限
///   （C-2 注释同口径：「客户端 60s 先行截断则不触达 [AsrError.tooLong]」）。
const int kAsrMaxDurationSec = 500;

/// dio 版 ASR 客户端（multipart 上传 + 整段识别）。
///
/// [keyProvider] 每次请求时**同步**取当前密钥——密钥在设置页配置后即时生效，
/// 且**明文只在内存**（不进日志、不回显，OV-7）。
class DioAsrClient implements AsrClient {
  /// 构造 dio 版 ASR 客户端。
  DioAsrClient({
    required this.keyProvider,
    this.canSend,
    this.baseUrl = kAsrBaseUrl,
    this.model = kAsrModel,
    this.path = '/speech_to_text',
    this.language = kAsrLanguage,
    this.responseFormat = kAsrResponseFormat,
    Dio? dio,
    this.connectTimeout = const Duration(seconds: 10),
    this.receiveTimeout = const Duration(seconds: 30),
  }) : _dio = dio ?? Dio();

  /// 密钥读取口（返回 null / 空串 = 未配置 → **不发请求**）。
  final FutureOr<String?> Function() keyProvider;

  /// 密钥读取完成后，上传前再核对录音目的地。
  final bool Function()? canSend;

  /// 服务商基址。
  final String baseUrl;

  /// 模型（枚举仅 `asr-1.0`）。
  final String model;

  /// Provider-specific transcription endpoint path.
  final String path;

  /// 语种。
  final String language;

  /// 返回格式。
  final String responseFormat;

  /// 连接超时。
  final Duration connectTimeout;

  /// 接收超时（ai.js 实测口径：ASR 超时 30 秒）。
  final Duration receiveTimeout;

  final Dio _dio;

  @override
  Future<AsrResult> recognize(AsrRequest req) async {
    final key = await keyProvider();
    if (key == null ||
        key.trim().isEmpty ||
        canSend?.call() == false ||
        req.canSend?.call() == false) {
      // DoD 98：未配 key 不发任何请求（连麦克风都不申请——置灰态在 UI 层拦）。
      throw const NoKey();
    }
    if (req.audio.isEmpty) {
      // 没有可用音频（没录到 / 全静音）→「没听清」，不是「服务坏了」。
      throw const NoValidSpeech();
    }
    if (req.audio.length > kAsrMaxAudioBytes) {
      // 本地先行拦截（不发请求；上游同样会以 HTTP 413 表达）。
      throw const PayloadTooLarge();
    }

    final form = FormData.fromMap(<String, Object>{
      'file': MultipartFile.fromBytes(
        req.audio,
        filename: 'voice.${req.format}',
      ),
      'model': model,
      'language': language,
      'response_format': responseFormat,
    });

    try {
      // ⚠️ 必须用 `post<String>`：dio 在 T != String 时会把 responseType 改成
      //   `json` → 自己解 JSON（解不动就抛 dio 异常 → 归不到 BadResponse）。
      final token = CancelToken();
      unawaited(req.cancelled?.then((_) => token.cancel()));
      final response = await _dio.post<String>(
        '${baseUrl.replaceAll(RegExp(r'/$'), '')}$path',
        onSendProgress: modelCalls.timing(req.operationId)?.startRequest(0),
        data: form,
        cancelToken: token,
        options: Options(
          headers: <String, Object>{'Authorization': 'Bearer $key'},
          contentType: 'multipart/form-data',
          followRedirects: false,
          // ⚠️ **自己解 JSON**：dio 的自动解析失败会抛 dio 异常（→ Unknown），
          //   而「响应结构不可解析」应归 [BadResponse]（可读分类）。
          responseType: ResponseType.plain,
          connectTimeout: connectTimeout,
          receiveTimeout: receiveTimeout,
          sendTimeout: receiveTimeout,
          // 非 2xx → 抛 DioException（走 [mapAsrDioError] 的 HTTP 码通道）。
          validateStatus: (status) =>
              status != null && status >= 200 && status < 300,
        ),
      );
      return parseAsrResponse(response.data);
    } on DioException catch (error) {
      throw mapAsrDioError(error);
    }
  }
}

/// 解析上游响应 → [AsrResult]；失败抛 [AsrError]（**不吞异常**）。
///
/// 【通道】
///   ① `base_resp.status_code != 0` → 业务错误（ai.js 实测口径）；
///   ② 顶层 `error` 对象 → OpenAI 风格错误体（官方文档口径）；
///   ③ `text` 缺失 → 响应结构不可解析（[BadResponse]）；
///   ④ `text` 为空/纯空白 → **无有效语音**（[NoValidSpeech]；CHAT-AC-28：
///      上游成功返回但没给字 = 「没听清」，**不是**「服务坏了」）。
///
/// ⚠️ `duration` 单位 = **秒**（官方文档口径；与 C-2 的 `durationSec` 一致）。
AsrResult parseAsrResponse(Object? body) {
  var decoded = body;
  if (body is String) {
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      // 不是合法 JSON → 响应结构不可解析。
      throw const BadResponse();
    }
  }
  if (decoded is! Map) throw const BadResponse();
  final resp = Map<String, Object?>.from(decoded);

  // ① 业务码通道（HTTP 200 下的业务错误）。
  final baseResp = resp['base_resp'];
  if (baseResp is Map) {
    final code = baseResp['status_code'];
    if (code is num && code.toInt() != 0) {
      throw mapAsrBusinessCode(code.toInt());
    }
  }

  // ② OpenAI 风格错误体。
  final error = resp['error'];
  if (error is Map) {
    final httpCode = error['http_code'];
    if (httpCode is num) {
      throw mapAsrHttpError(httpCode.toInt(), body);
    }
    throw const HttpOther(400);
  }

  // ③ 结构不可解析（没有 text 字段）。
  final text = resp['text'];
  if (text is! String) throw const BadResponse();

  // ④ 空文本 = 没听清。
  final trimmed = text.trim();
  if (trimmed.isEmpty) throw const NoValidSpeech();

  final duration = resp['duration'];
  return AsrResult(
    text: trimmed,
    durationSec: duration is num ? duration.toDouble() : 0,
  );
}

/// dio 异常 → [AsrError] 分类映射。
AsrError mapAsrDioError(DioException error) {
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
      return mapAsrHttpError(
        error.response?.statusCode ?? 0,
        error.response?.data,
      );
    case DioExceptionType.cancel:
      return const Network();
    case DioExceptionType.unknown:
      return const Unknown();
  }
}

/// HTTP 状态码 → [AsrError]（官方文档口径：**HTTP 码即错误码**）。
///
/// | HTTP | 含义（官方） | 归类 |
/// | --- | --- | --- |
/// | 401 / 403 | API Key 缺失或无效 | [Auth] |
/// | 400 | 参数非法（**含音频超 500 秒**） | [TooLong]（仅当文案含时长线索）/ [HttpOther] |
/// | 402 | 余额或资源包不足 | [HttpOther]（文案层 → 余额不足） |
/// | 413 | 请求体超过 50 MB | [PayloadTooLarge] |
/// | 422 | 音频涉及敏感内容 | [HttpOther] |
/// | 429 | 触发限流 / 套餐用量到上限 | [HttpOther]（文案层 → 额度） |
/// | 500 | 服务端错误 | [HttpOther] |
///
/// ⚠️ 上游**不区分**「参数非法」与「音频超时长」（都走 400）→ 仅当错误文案含
///   时长线索时归入 [TooLong]，否则如实归为 [HttpOther]。
///   （客户端 60s 先行收尾 → 正常路径**不触达** 400 时长分支，AD-012 ⑫。）
AsrError mapAsrHttpError(int statusCode, Object? body) {
  if (statusCode == 401 || statusCode == 403) return const Auth();
  if (statusCode == 413) return const PayloadTooLarge();
  if (statusCode == 400 && _mentionsDuration(_errorMessageOf(body))) {
    return const TooLong();
  }
  return HttpOther(statusCode);
}

/// 上游业务码（`base_resp.status_code`）→ [AsrError] 分类映射。
///
/// | 业务码 | 官方含义 | 归类 |
/// | --- | --- | --- |
/// | 1004 | 未授权、Token 不匹配 | [Auth] |
/// | 2049 | API Key 无效 | [Auth] |
/// | 1001 | 请求超时 | [Timeout] |
/// | 2066 | 请求处理超时 | [Timeout] |
/// | 2160 | 语音识别服务暂时不可用 | [Network] |
/// | 1008 | 余额不足 | [HttpOther]（文案层 → 余额不足） |
/// | 2056 | 套餐用量到上限（2026-12-09 实测以 HTTP 429 + OpenAI 风格错误体返回） | [HttpOther]（文案层 → 额度） |
/// | 其它 | 见官方错误码表 | [HttpOther]（**原值透传**，便于排障） |
AsrError mapAsrBusinessCode(int code) {
  switch (code) {
    case 1004:
    case 2049:
      return const Auth();
    case 1001:
    case 2066:
      return const Timeout();
    case 2160:
      return const Network();
    default:
      // ⚠️ [HttpOther.statusCode] 承载「上游 HTTP 码或 base_resp 业务码」原值。
      return HttpOther(code);
  }
}

/// 从错误体里取可读文案（**只用于归类，不回显给用户**）。
String _errorMessageOf(Object? body) {
  var decoded = body;
  if (body is String) {
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      return '';
    }
  }
  if (decoded is! Map) return '';
  final error = decoded['error'];
  if (error is Map) {
    final message = error['message'];
    if (message is String) return message;
  }
  final baseResp = decoded['base_resp'];
  if (baseResp is Map) {
    final message = baseResp['status_msg'];
    if (message is String) return message;
  }
  return '';
}

/// 错误文案里是否含**时长/长度**线索（用于区分 400 的两类成因）。
bool _mentionsDuration(String message) {
  if (message.isEmpty) return false;
  final lower = message.toLowerCase();
  return lower.contains('duration') ||
      lower.contains('length') ||
      lower.contains('too long') ||
      lower.contains('500') ||
      message.contains('时长') ||
      message.contains('长度') ||
      message.contains('过长');
}
