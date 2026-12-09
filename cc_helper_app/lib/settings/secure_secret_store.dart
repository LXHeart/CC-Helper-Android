// ============================================================================
// settings/secure_secret_store.dart —— 加密密钥槽口（**Android Keystore 加密**）
// ----------------------------------------------------------------------------
// 依据：审阅报告 P0-1（密钥 at-rest 加密）+ `flutter_secure_storage` 11.2.0
// （pub.dev latest，2026-12-09 核证；要求 Dart ≥3.8 / Flutter ≥3.19 /
// minSdk 24 / compileSdk 37，本工程 Flutter 3.50.1 / Dart ^3.14.0 /
// minSdk 26 / compileSdk 37 均满足）。
//
//
// · Android 默认密码器 = RSA OAEP（Keystore 里的 RSA 密钥包 AES 密钥）
// + AES-GCM（存值加密），密钥不出 Keystore；
// · Jetpack EncryptedSharedPreferences 已废弃，v11 已移除 —— 不再是可选项；
// · 本工程是纯 Android 应用，不用生物识别（`AndroidOptions()` 默认构造，
// 无需 `USE_BIOMETRIC` 权限、无弹窗打扰）。
//
//
// · 本文件只定义「加密槽口」最小接口 + 真实实现 + Riverpod 注入点；
// **密钥业务语义**（迁移 / 清除 / 轮换 / 掩码）仍在 `key_store.dart`
// 的 `FileKeyStore` 里 —— 实现换后端不动调用方；
// · 槽名 `kSecureApiKey` 与明文文件键 `StorageKeys.aiKey` **不同名**，
// 避免与旧文件口径混淆；值 = LLM/ASR 共用 key（**只出明文给内存**）；
// · 平台通道异常一律以**抛错**上报（`read` 缺席 = null，不抛错），
// 由调用方按「读失败可重试、写失败不假报成功」处理（OV-2）。
//
//
// 插件文档要求把它的 SharedPreferences 排除出自动备份（否则恢复到新设备
// 时 Keystore 密钥对不上 → `InvalidKeyException: Failed to unwrap key`），
// 见 `android/app/src/main/res/xml/backup_rules.xml` 与
// `data_extraction_rules.xml` 的 `FlutterSecureStorage.xml` 条目。
// 注意：排除的是**密文**（值本身已加密），备份排除是防「恢复后读不出来」
// 而非防泄漏；密钥换机后需用户重新配置（设置页文案已说明恢复后密钥不在）。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 加密存储里的密钥槽名（LLM/ASR 共用 key）。
///
/// ⚠️ **与明文文件键不同名**：旧文件键是 `StorageKeys.aiKey`
/// （`shelf-life-manager-v1_aikey`），加密槽另起名，避免迁移期两边混淆。
const String kSecureApiKey = 'cc_helper_api_key';

/// 加密密钥槽口（**只认键、只做读 / 写 / 删**）。
///
/// 抽象层让单测可以用内存替身，不碰平台通道；生产实现见
/// [FlutterSecureStorageSecretStore]。
abstract class SecureSecretStore {
  /// 读一个槽；缺席 = null；平台通道失败 = 抛错。
  Future<String?> read(String key);

  /// 写一个槽；失败 = 抛错（调用方不得假报成功）。
  Future<void> write(String key, String value);

  /// 删一个槽；失败 = 抛错。
  Future<void> delete(String key);
}

/// `flutter_secure_storage` 的真实实现（Android Keystore 加密）。
class FlutterSecureStorageSecretStore implements SecureSecretStore {
  /// 构造真实实现（不传则用默认构造 = `AndroidOptions()` 默认密码器）。
  FlutterSecureStorageSecretStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// 加密密钥槽口 Provider（生产 = 真实实现；单测 override 成内存替身）。
final Provider<SecureSecretStore> secureSecretStoreProvider =
    Provider<SecureSecretStore>((ref) => FlutterSecureStorageSecretStore());
