import 'package:flutter/services.dart';

/// 当前系统是否允许主动打扰。未知时保守处理。
Future<bool> outreachAvailable({bool checkUnlock = false}) async {
  try {
    return await const MethodChannel('cc_helper/outreach')
            .invokeMethod<bool>(checkUnlock ? 'unlocked' : 'available') ==
        true;
  } on Object {
    return false;
  }
}

/// 只执行一次本机文字回顾，后台引擎无法通过此入口切换模型、下载文件或调用工具。
Future<String?> localReview(String prompt, int outputLimit) =>
    const MethodChannel('cc_helper/outreach').invokeMethod<String>(
      'localReview',
      {'prompt': prompt, 'limit': outputLimit},
    );

/// 混合分配允许离线唤醒，离线时跳过云端分支，不做费用预留。
Future<bool> reviewNetworkAvailable() async =>
    await const MethodChannel('cc_helper/outreach')
        .invokeMethod<bool>('online') ==
    true;
