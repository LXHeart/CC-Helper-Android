import 'dart:async';

import 'package:cc_helper_app/ai/service_check.dart';

/// 设置流程专用的离线替身；协议检查另由 service_check_test 覆盖。
class FakeAiServiceChecker extends AiServiceChecker {
  /// 构造零网络检查器。
  FakeAiServiceChecker();

  /// 下一次检查结果。
  AiCheckResult result = const AiCheckResult.success();

  /// 为竞态用例延迟交付结果。
  Completer<AiCheckResult>? pending;

  /// 调用次数，证明页面打开不会发送请求。
  int calls = 0;

  /// 取消次数。
  int cancellations = 0;

  @override
  Future<AiCheckResult> check(String secret) async {
    calls++;
    return pending == null ? result : pending!.future;
  }

  @override
  void cancel() {
    cancellations++;
    // 有意允许迟到成功，用来证明上层 generation 守卫确实生效。
  }
}
