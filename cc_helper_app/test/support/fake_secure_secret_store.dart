// ============================================================================
// test/support/fake_secure_secret_store.dart —— SecureSecretStore 的**内存实现**
// ----------------------------------------------------------------------------
// 用途：P0-1 密钥 Keystore 加密的单测替身。`FileKeyStore` 的加密槽口在生产
// 是 `flutter_secure_storage`（平台通道），单测里用本替身，不碰通道。
//
//
// · **只在 test/ 内使用**，不进 lib/；
// · 行为显式可编排：可注入「读抛错 / 写抛错 / 删抛错」，覆盖
// 「加密存储暂时不可用」的失败分支；
// · 读写删三动作记日志，供断言「确实只写了加密槽、没碰明文文件」。
// ============================================================================

import 'package:cc_helper_app/settings/secure_secret_store.dart';

/// 内存版 [SecureSecretStore]（可编排故障）。
class FakeSecureSecretStore implements SecureSecretStore {
  /// 构造内存实现（可预置槽值）。
  FakeSecureSecretStore([Map<String, String>? initial]) {
    if (initial != null) _vault.addAll(initial);
  }

  final Map<String, String> _vault = <String, String>{};

  /// 读操作抛错（读取时抛 [StateError]，模拟平台通道失败）。
  bool failRead = false;

  /// 写操作抛错。
  bool failWrite = false;

  /// 删操作抛错。
  bool failDelete = false;

  /// 已发生的读操作（键序列表）。
  final List<String> readLog = <String>[];

  /// 已发生的写操作（键序列表）。
  final List<String> writeLog = <String>[];

  /// 已发生的删除操作（键序列表）。
  final List<String> deleteLog = <String>[];

  /// 直接看槽（只读视图；**拷贝**）。
  Map<String, String> get vault => Map<String, String>.from(_vault);

  /// 直接塞值（绕过故障注入；用于构造前置状态）。
  void seed(String key, String value) {
    _vault[key] = value;
  }

  @override
  Future<String?> read(String key) async {
    readLog.add(key);
    if (failRead) throw StateError('secure read failed: $key');
    return _vault[key];
  }

  @override
  Future<void> write(String key, String value) async {
    writeLog.add(key);
    if (failWrite) throw StateError('secure write failed: $key');
    _vault[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    deleteLog.add(key);
    if (failDelete) throw StateError('secure delete failed: $key');
    _vault.remove(key);
  }
}
