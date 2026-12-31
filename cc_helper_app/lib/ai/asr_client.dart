// ============================================================================
// C-2 · ASR 客户端接口（云端 MiniMax `asr-1.0`）
// ----------------------------------------------------------------------------
// 冻结基线：docs/android/architecture/development-plan.md §3 C-2（2026-11-22-1）
// 本批（批 0）只落**签名级 stub**，不写实现。
//
// 【端点口径】（照搬 cc_helper_app/tool/l1_golden/source/utils/ai.js 实测注释）
//   · `POST https://api.minimaxi.com/v1/speech_to_text`（国内域名）；
//   · multipart 字段名 `file`，Bearer 用户 key；
//   · formData：`model=asr-1.0` & `language=zh` & `response_format=json`；
//   · HTTP 200 下业务错误经 `base_resp.status_code` 表达（照搬）。
//
// 【边界纪律】
//   · **无 key 不发请求**（抛 [AsrError.noKey]，DoD 98）；
//   · `stream=true` **不用**（按住-松手-整段回填模式）；
//   · 音频**不落业务库、不进导出**；识别文本**只用于回填输入框**；
//   · 采集侧 ≤60s 截断（AD-012 ⑫），文件 ≤50MB；客户端 60s 先行截断则不触达 [AsrError.tooLong]。
// ============================================================================

import 'dart:typed_data';

/// ASR 请求。
class AsrRequest {
  /// 构造 ASR 请求。
  const AsrRequest({
    required this.audio,
    required this.format,
    this.operationId,
    this.canSend,
    this.cancelled,
  });

  /// 只在本机关联本次对话的计时。
  final String? operationId;

  /// 仅在取消时完成，用于中断仍在传输的录音。
  final Future<void>? cancelled;

  /// 临近上传时再次确认本次录音未取消、仍允许发送。
  final bool Function()? canSend;

  /// 带容器的音频字节。
  final Uint8List audio;

  /// 音频格式，例如 wav 或 aac。
  final String format;
}

/// ASR 识别结果。
class AsrResult {
  /// 构造识别结果。
  const AsrResult({required this.text, required this.durationSec});

  /// 识别文本（只用于回填输入框，不直接落库）。
  final String text;

  /// 音频时长（秒）。
  final double durationSec;
}

/// ASR 错误分类（需求四分类 + 代码级细分；ai.js 实测通道照搬）。
sealed class AsrError {
  const AsrError();

  /// 「鉴权」类：未配 key → **不发请求**（DoD 98）。
  ///
  /// 也涵盖上游鉴权码失败。
  static const NoKey noKey = NoKey();

  /// 「网络」类：网络不可达。
  static const Network network = Network();

  /// 「网络」类：超时。
  static const Timeout timeout = Timeout();

  /// 「鉴权」类：401 / 403 / 上游鉴权码。
  static const Auth auth = Auth();

  /// 「无有效语音」类：空文本 / 静音（CHAT-AC-28）。
  static const NoValidSpeech noValidSpeech = NoValidSpeech();

  /// 「超限」类：时长超上限（>500s；客户端 60s 先行截断则不触达）。
  static const TooLong tooLong = TooLong();

  /// 「超限」类：体积超限。
  static const PayloadTooLarge payloadTooLarge = PayloadTooLarge();

  /// 「网络」类：其他 HTTP 错误码。
  static const HttpOther httpOther = HttpOther(0);

  /// 「网络」类：响应结构不可解析。
  static const BadResponse badResponse = BadResponse();

  /// 未知错误。
  static const Unknown unknown = Unknown();
}

/// 未配 key（**不发请求**）。
class NoKey extends AsrError {
  /// 构造未配 key 错误。
  const NoKey();
}

/// 网络不可达。
class Network extends AsrError {
  /// 构造网络错误。
  const Network();
}

/// 请求超时。
class Timeout extends AsrError {
  /// 构造超时错误。
  const Timeout();
}

/// 鉴权失败（401 / 403 / 上游鉴权码）。
class Auth extends AsrError {
  /// 构造鉴权错误。
  const Auth();
}

/// 无有效语音（空文本 / 静音）。
class NoValidSpeech extends AsrError {
  /// 构造无有效语音错误。
  const NoValidSpeech();
}

/// 时长超上限。
class TooLong extends AsrError {
  /// 构造超长错误。
  const TooLong();
}

/// 体积超上限。
class PayloadTooLarge extends AsrError {
  /// 构造超体积错误。
  const PayloadTooLarge();
}

/// 其他 HTTP 错误码。
class HttpOther extends AsrError {
  /// 构造其他 HTTP 错误。
  const HttpOther(this.statusCode);

  /// HTTP 状态码。
  final int statusCode;
}

/// 响应结构不可解析。
class BadResponse extends AsrError {
  /// 构造坏响应错误。
  const BadResponse();
}

/// 未知错误。
class Unknown extends AsrError {
  /// 构造未知错误。
  const Unknown();
}

/// ASR 客户端接口（云端 MiniMax）。
abstract class AsrClient {
  /// 识别一段音频。
  ///
  /// 前置：已配 key（未配 → 抛 [AsrError.noKey]，**绝不发请求**，DoD 98）。
  /// 失败一律抛 [AsrError] 的某个子类。
  Future<AsrResult> recognize(AsrRequest req);
}

/// 录音控制器用来判断按下与松手间接收方是否发生变更。
abstract interface class RoutedAsrClient implements AsrClient {
  /// 仅作当前分配的身份比较，不保存密钥。
  Object get destination;
}
