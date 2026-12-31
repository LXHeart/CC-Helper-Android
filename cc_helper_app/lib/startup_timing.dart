import 'dart:async';

import 'package:flutter/widgets.dart';

/// 只记录固定阶段名和本地耗时。
class StartupTiming {
  final _total = Stopwatch()..start();

  void _log(String phase, Stopwatch elapsed) {
    debugPrint('[startup] $phase ${elapsed.elapsedMilliseconds}ms');
  }

  /// 失败路径也保留耗时，不记录错误对象。
  Future<T> time<T>(String phase, Future<T> Function() run) async {
    final elapsed = Stopwatch()..start();
    try {
      return await run();
    } finally {
      _log(phase, elapsed);
    }
  }

  /// 超时后仍接收迟到的冷启动落点，不重复初始化。
  void afterFirstFrame(Future<bool> Function() initialize, VoidCallback start) {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _log('firstFrame', _total);
      final elapsed = Stopwatch()..start();
      final timeout = Timer(const Duration(seconds: 3), () {
        _log('notificationTimeout', elapsed);
      });
      final ready = Future.sync(initialize);
      start();
      try {
        _log(await ready ? 'notificationReady' : 'notificationFailed', elapsed);
      } on Object {
        _log('notificationFailed', elapsed);
      } finally {
        timeout.cancel();
      }
    });
  }
}
