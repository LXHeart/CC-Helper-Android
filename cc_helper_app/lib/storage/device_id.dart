// ============================================================================
// storage/device_id.dart —— 设备标识生成（**随机 + 去重**；全工程唯一一份）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.2（`storage.js` 的
//       `newDeviceId()` → 随机 8 位十六进制）+ §3 C-1（`deviceId` 字段口径）
//
// 【为什么单独成文件】
//   批 2 收尾前，`StorageService._newDeviceId()`（随机 + 去重）与
//   `EnvelopeMigratorImpl._defaultDeviceId()`（**时钟派生**）是两套实现：
//     · 时钟派生 → **同一毫秒内两次生成会撞成同一个标识**，
//       两台设备同一毫秒冷启动也会撞标识；
//     · 两套口径 → 同一个库里可能出现两种形态的 `deviceId`。
//   → 统一到本文件：**随机生成 + 进程内去重**（每次生成都是新标识）。
//
// 【口径（照搬 `storage.js`，勿改）】
//   · 形态 = `d-` + **8 位随机十六进制**；
//   · **不用时钟派生**（JS 侧旧缺陷探针「两次空存储加载生成不同 deviceId」
//     依赖的正是这条语义）；
//   · **撞号就重发** → 「每次生成都是新标识」是**确定保证**（不引入随机抖动）。
// ============================================================================

import 'dart:math' as math;

/// 已发放过的设备标识（**进程内**；保证「每次生成都是新标识」）。
final Set<String> _issuedDeviceIds = <String>{};

/// 新设备标识（`d-` + 8 位随机十六进制；**每次调用都是新标识**）。
String newDeviceId() {
  final random = math.Random();
  var id = _mintDeviceId(random);
  while (!_issuedDeviceIds.add(id)) {
    id = _mintDeviceId(random);
  }
  return id;
}

/// 铸一个候选标识（`d-` + 8 位随机十六进制）。
String _mintDeviceId(math.Random random) {
  final buffer = StringBuffer('d-');
  for (var i = 0; i < 8; i++) {
    buffer.write(random.nextInt(16).toRadixString(16));
  }
  return buffer.toString();
}
