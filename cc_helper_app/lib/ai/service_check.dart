import 'dart:async';
import 'dart:convert';

import 'dio_llm_client.dart';
import 'llm_client.dart';

/// 连接检查的安全错误分类，不包含服务商原文或密钥。
enum AiCheckFailure {
  /// 未提供密钥。
  noKey,

  /// 密钥无效或没有访问权限。
  auth,

  /// 网络连接失败。
  network,

  /// 检查超时。
  timeout,

  /// 服务商限制请求频率。
  rateLimited,

  /// 服务暂时不可用。
  service,

  /// 响应不完整或不符合约定。
  badResponse,

  /// 服务未返回所要求的工具调用。
  toolUnsupported,

  /// 未知错误或调用方已取消。
  unknown,
}

/// 一次合成连接检查的结果。
class AiCheckResult {
  /// 已完成连接和工具调用检查。
  const AiCheckResult.success() : failure = null;

  /// 检查失败；只保留固定错误分类。
  const AiCheckResult.failure(AiCheckFailure this.failure);

  /// 失败分类；成功时为空。
  final AiCheckFailure? failure;

  /// 本次检查是否成功。
  bool get isSuccess => failure == null;

  /// 可直接展示的固定说明，不回显远端响应或异常。
  String get message => switch (failure) {
    null => '连接正常，支持 AI 操作调用。',
    AiCheckFailure.noKey => '请先填写 API 密钥。',
    AiCheckFailure.auth => 'API 密钥无效或没有访问权限，请检查后重试。',
    AiCheckFailure.network => '无法连接服务，请检查网络后重试。',
    AiCheckFailure.timeout => '连接检查超时，请稍后重试。',
    AiCheckFailure.rateLimited => '请求过于频繁，请稍后重试。',
    AiCheckFailure.service => 'AI 服务暂时不可用，请稍后重试。',
    AiCheckFailure.badResponse => '服务返回不完整，请重试连接检查。',
    AiCheckFailure.toolUnsupported => '服务未通过操作调用检查，暂时无法确认 AI 功能可用。',
    AiCheckFailure.unknown => '连接检查未完成，请重试。',
  };
}

/// 用固定合成内容检查连接；不读取、保存或发送用户业务数据。
///
/// 只验证工具调用协议，不执行工具，不触发聊天记录或规则回退。
/// 调用方退出页面时应调用 [cancel]，并忽略已取消检查的结果。
class AiServiceChecker {
  /// [clientFactory] 可注入离线替身；[timeout] 为整次检查的总时限。
  AiServiceChecker({
    LlmClient Function(String key)? clientFactory,
    this.timeout = const Duration(seconds: 15),
  }) : _clientFactory =
           clientFactory ?? ((key) => DioLlmClient(keyProvider: () => key));

  final LlmClient Function(String key) _clientFactory;

  /// 整次检查的总时限，不因收到响应分片而延长。
  final Duration timeout;
  _CheckRun? _active;

  /// 检查候选密钥；不会保存密钥，新的检查会取消上一次检查。
  Future<AiCheckResult> check(String secret) {
    cancel();
    final key = secret.trim();
    if (key.isEmpty) {
      return Future<AiCheckResult>.value(
        const AiCheckResult.failure(AiCheckFailure.noKey),
      );
    }
    final run = _CheckRun(timeout);
    _active = run;
    try {
      run.listen(_clientFactory(key).chat(_checkRequest));
    } catch (error) {
      run.finish(_exceptionResult(error));
    }
    return run.result.whenComplete(() {
      if (identical(_active, run)) _active = null;
    });
  }

  /// 立即取消当前订阅并结束检查；取消结果不得覆盖后续检查的界面状态。
  void cancel() {
    final run = _active;
    _active = null;
    run?.finish(const AiCheckResult.failure(AiCheckFailure.unknown));
  }
}

const _toolId = 'ai_connection_check';
const _echoValue = 'cc-helper-connection-check';
const _checkRequest = LlmRequest(
  model: kLlmModel,
  messages: <ChatMessage>[
    ChatMessage(
      role: 'system',
      content:
          '这是合成连接检查。只调用一次 ai_connection_check，'
          '参数必须为 {"echo":"cc-helper-connection-check"}。'
          '不查询或修改任何用户数据，不需要文字回复。',
    ),
    ChatMessage(role: 'user', content: '请完成这次合成连接检查。'),
  ],
  tools: <ToolSchema>[
    ToolSchema(
      id: _toolId,
      description: '返回固定合成值以验证工具调用协议；不会执行任何业务操作。',
      jsonSchema: <String, Object>{
        'type': 'object',
        'properties': <String, Object>{
          'echo': <String, Object>{
            'type': 'string',
            'enum': <String>[_echoValue],
          },
        },
        'required': <String>['echo'],
        'additionalProperties': false,
      },
    ),
  ],
);

AiCheckResult _exceptionResult(Object error) => AiCheckResult.failure(
  error is TimeoutException ? AiCheckFailure.timeout : AiCheckFailure.unknown,
);

AiCheckFailure _failureFor(LlmError error) => switch (error) {
  NoKey() => AiCheckFailure.noKey,
  Auth() => AiCheckFailure.auth,
  Network() => AiCheckFailure.network,
  Timeout() => AiCheckFailure.timeout,
  BadResponse() => AiCheckFailure.badResponse,
  HttpOther(statusCode: 401 || 403) => AiCheckFailure.auth,
  HttpOther(statusCode: 408) => AiCheckFailure.timeout,
  HttpOther(statusCode: 429) => AiCheckFailure.rateLimited,
  HttpOther() => AiCheckFailure.service,
  Unknown() || OutboundBlocked() => AiCheckFailure.unknown,
};

class _CheckRun {
  _CheckRun(Duration timeout) {
    _timer = Timer(
      timeout,
      () => finish(const AiCheckResult.failure(AiCheckFailure.timeout)),
    );
  }

  final _completer = Completer<AiCheckResult>();
  final _arguments = StringBuffer();
  late final Timer _timer;
  StreamSubscription<LlmEvent>? _subscription;
  bool _finished = false;
  bool _hasText = false;
  bool _toolEnded = false;
  String? _callId;
  String _toolName = '';

  Future<AiCheckResult> get result => _completer.future;

  void listen(Stream<LlmEvent> stream) {
    final subscription = stream.listen(
      _onEvent,
      onError: (Object error) => finish(_exceptionResult(error)),
      onDone: () => _fail(AiCheckFailure.badResponse),
    );
    _subscription = subscription;
    // 自定义同步流可能在 listen 返回前已经交付终态。
    if (_finished) _cancelSubscription(subscription);
  }

  void _onEvent(LlmEvent event) {
    if (_finished) return;
    switch (event) {
      case TextDelta(:final text):
        _hasText = _hasText || text.trim().isNotEmpty;
      case ToolCallStart(:final callId, :final toolId):
        if (_callId != null || callId.trim().isEmpty) {
          _fail(AiCheckFailure.badResponse);
          return;
        }
        _callId = callId;
        _toolName = toolId;
      case ToolCallName(:final callId, :final toolId):
        if (!_acceptsPart(callId)) return;
        // 该事件提供累计后的完整名称，而不是名称后缀。
        _toolName = toolId;
      case ToolCallArgsDelta(:final callId, :final argsDelta):
        if (!_acceptsPart(callId)) return;
        if (_arguments.length + argsDelta.length > 4096) {
          _fail(AiCheckFailure.badResponse);
          return;
        }
        _arguments.write(argsDelta);
      case ToolCallEnd(:final callId):
        if (!_acceptsPart(callId)) return;
        _toolEnded = true;
        if (_toolName != _toolId) {
          _fail(AiCheckFailure.toolUnsupported);
          return;
        }
        try {
          final decoded = jsonDecode(_arguments.toString());
          if (decoded is! Map<String, dynamic> ||
              decoded.length != 1 ||
              decoded['echo'] != _echoValue) {
            _fail(AiCheckFailure.badResponse);
          }
        } on FormatException {
          _fail(AiCheckFailure.badResponse);
        }
      case Done():
        if (_callId == null) {
          _fail(
            _hasText
                ? AiCheckFailure.toolUnsupported
                : AiCheckFailure.badResponse,
          );
        } else if (!_toolEnded) {
          _fail(AiCheckFailure.badResponse);
        } else {
          finish(const AiCheckResult.success());
        }
      case Fail(:final error):
        _fail(_failureFor(error));
    }
  }

  bool _acceptsPart(String callId) {
    if (_callId == null || _callId != callId || _toolEnded) {
      _fail(AiCheckFailure.badResponse);
      return false;
    }
    return true;
  }

  void _fail(AiCheckFailure failure) => finish(AiCheckResult.failure(failure));

  void finish(AiCheckResult result) {
    if (_finished) return;
    _finished = true;
    _timer.cancel();
    final subscription = _subscription;
    if (subscription != null) _cancelSubscription(subscription);
    _completer.complete(result);
  }

  void _cancelSubscription(StreamSubscription<LlmEvent> subscription) {
    try {
      unawaited(
        subscription.cancel().catchError((Object _) {
          // 取消已发出；清理失败不得泄露远端内容或覆盖已确定的检查结果。
        }),
      );
    } catch (_) {
      // 同步清理异常同样只影响清理，检查结果保持不变。
    }
  }
}
