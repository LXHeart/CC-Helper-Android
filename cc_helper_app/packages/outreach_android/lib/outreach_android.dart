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
