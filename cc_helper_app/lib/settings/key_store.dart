// ============================================================================
// settings/key_store.dart —— 本机密钥实现（**只出明文给内存，不回显**）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/aux-ui.md §2「AI 能力」行
// + docs/android/architecture/development-plan.md §3 C-1（密钥单独文件 +
// 排除系统备份，AF-3）
// + requirements/overview.md OV-7（密钥不进导出 / 埋点 / 日志；界面只显示
// 掩码，可一键清除）
// + 审阅报告 P0-1（密钥 at-rest 加密，2026-12-09）。
//
//
// `ai/key_store.dart` 只定义了**读取口**（`KeyStore` 抽象，批 1 落），
// 批 1 的默认实现恒为「未配置」（只有 `--dart-define` 联调通道）。
// 批 3（设置页）接入真实文件实现 → 用 `Provider` 覆盖默认实现即可
// （`ai/key_store.dart` 的注释就写明了这条例外路径）。
//
//
// · 密钥的**家** = 加密存储（`SecureSecretStore`，槽名 `kSecureApiKey`；
// 生产实现是 `flutter_secure_storage`，Android Keystore 加密：
// 默认 RSA OAEP 包 AES-GCM，密钥不出 Keystore）；
// · 旧明文文件（键 = `StorageKeys.aiKey` / `StorageKeys.aiKeyLegacy`）
// **只作迁移期兼容读**：首次读到旧文件 → 一次性迁进加密存储 →
// 删旧文件（新名 + 旧名都删）→ 清空 undo journal 里的 aiKey 槽；
// **新密钥只写加密存储，永不写回明文文件**；
// · 值 = 明文字符串（**只在本机**；不进导出备份、不进日志）；
// · 通道 = `SecureSecretStore`（加密槽口）+ `RawStore`（仅迁移期读 /
// 删旧文件与 journal）。
//
//
// Android 侧排除规则见 `android/app/src/main/res/xml/data_extraction_rules.xml`
// 与 `backup_rules.xml`（API 31+ 走前者、≤30 走后者；**两份同口径**）。
// ⚠️ **按真实文件名排除**（密钥与信封**同目录平铺**，不落在 `keys/` 子目录）：
// ① **当前键名**的密钥文件（`StorageKeys.aiKey`）——旧实现写出的那个；
// 迁移后已不存在，规则保留作**双保险**（升级设备上迁移未跑到的残留）；
// ② **旧键名**的密钥文件（`StorageKeys.aiKeyLegacy`）——批 3~6 期间落盘的
// 残留，**必须继续排除**（**双保险**：批 7 · F3 启动时把旧名文件改名
// 迁移到新名，但**迁移未跑到 / 失败的设备上旧名仍可能存在**）；
// ③ **清空 undo journal**（`StorageKeys.clearUndo`）——5 槽明文快照，
// **含 aiKey 槽** → 同样是明文密钥载体 → 一并排除；
// ④ **加密存储的 SharedPreferences**（`FlutterSecureStorage.xml`）——
// 插件文档要求排除（否则恢复到新设备时 Keystore 密钥对不上 →
// `InvalidKeyException: Failed to unwrap key`）；里面是**密文**，
// 排除是防「恢复后读不出来」而非防泄漏。
// → 四名齐全 → 云备份与设备到设备迁移**都不带走明文密钥**（AF-3 / OV-7）。
// ============================================================================

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ai/key_store.dart';
import '../chat/chat_controller.dart';
import '../storage/envelope.dart';
import '../storage/queue.dart';
import '../storage/raw_store.dart';
import '../storage/storage_service.dart';
import 'secure_secret_store.dart';

/// 密钥掩码（**永不回显明文**；OV-7）。
///
/// 规则（design-spec §3.3）：前 4 位 + `••••` + 后 4 位；
/// 长度不足 8 位时**整条打码**（不露头尾）。
String maskSecret(String? secret) {
  final value = (secret ?? '').trim();
  if (value.isEmpty) return '';
  if (value.length <= 8) return '•' * value.length;
  return '${value.substring(0, 4)}••••${value.substring(value.length - 4)}';
}

/// 本机密钥实现（**明文只留在内存**，界面只拿掩码）。
///
/// P0-1 起：密钥的家是 **Android Keystore 加密存储**
/// （`SecureSecretStore`），旧明文文件只在迁移期兼容读一次；
/// 新密钥只写加密存储，永不写回明文文件。
///
/// 读取失败不缓存成“未配置”，调用方可显示失败并重新读取。
class FileKeyStore extends KeyStore {
  /// 构造密钥实现。
  ///
  /// ⚠️ [secureStore] 是**必传**的依赖注入口（生产 = 真实加密存储，
  /// 单测 = 内存替身；见 `secureSecretStoreProvider`）—— 不在实现里
  /// 偷偷 `new` 一个真实存储，否则单测会碰平台通道。
  FileKeyStore({
    required this.rawStore,
    required this.secureStore,
    WriteQueue? queue,
  }) : _queue = queue ?? SerialWriteQueue();

  /// 底层原始存储（**迁移期读 / 删旧文件与 journal 只用它**；日常读写
  /// 不再碰文件）。
  final RawStore rawStore;

  /// 加密密钥槽口（**密钥唯一的家**；P0-1）。
  final SecureSecretStore secureStore;

  final WriteQueue _queue;

  String? _key;
  bool _loaded = false;

  /// 当前密钥（未配置 = null）。
  @override
  String? get currentKey => _key;

  /// 是否已成功装载；暂时的 IO 失败允许后续重试。
  bool get loaded => _loaded;

  /// 确保已装载（**D-B3-03**：降级状态机启动时据此补读密钥文件）。
  @override
  Future<void> ensureLoaded() async {
    await load();
  }

  /// 读取与保存/清除串行，迟到的旧读取不能覆盖新的缓存状态。
  Future<bool> load() => _queue.submit(_load);

  Future<bool> _load() async {
    if (_loaded) return true;
    // ① **加密存储优先**（密钥的家；P0-1）。
    String? secured;
    try {
      secured = await secureStore.read(kSecureApiKey);
    } on Object {
      // ⚠️ 加密槽读失败 = 本次装载失败（不缓存成“未配置”，调用方可重试；
      // 旧文件不作回退 —— 加密存储坏了时读旧文件会把迁移走反方向）。
      _loaded = false;
      _key = null;
      return false;
    }
    final securedValue = (secured ?? '').trim();
    if (securedValue.isNotEmpty) {
      _key = securedValue;
      _loaded = true;
      // 加密存储已有 → 旧明文残留只是垃圾，尽力清掉（失败不影响本次装载；
      // 下次装载再试）。
      await _removeLegacyKeyFiles();
      await _scrubClearJournalKeySlot();
      return true;
    }
    // ② **旧明文文件（迁移期兼容读）**：新名 → 旧名。
    // 旧名由批 7 · F3 的启动迁移（`StorageService._migrateLegacyAiKey`）
    // 负责挪到新名；这里再看一眼旧名，是防「启动迁移还没跑到就先读密钥」。
    final raw = await rawStore.read(StorageKeys.aiKey);
    if (raw.state == RawReadState.ioError) {
      _loaded = false;
      _key = null;
      return false;
    }
    String? legacy;
    if (raw.state == RawReadState.present) {
      legacy = _decode(raw.value);
    } else {
      final legacyRead = await rawStore.read(StorageKeys.aiKeyLegacy);
      if (legacyRead.state == RawReadState.ioError) {
        _loaded = false;
        _key = null;
        return false;
      }
      if (legacyRead.state == RawReadState.present) {
        legacy = _decode(legacyRead.value);
      }
    }
    final value = (legacy ?? '').trim();
    if (value.isEmpty) {
      _loaded = true;
      _key = null;
      return true;
    }
    // ③ **一次性迁移**：先写加密存储，写成了再删明文文件 + 清 journal 槽。
    try {
      await secureStore.write(kSecureApiKey, value);
    } on Object {
      // ⚠️ 加密存储写失败 → **明文文件原样保留**（不丢密钥），内存里先用着，
      // 下次装载再试迁移；本次装载算成功（密钥可用）。
      _key = value;
      _loaded = true;
      return true;
    }
    _key = value;
    _loaded = true;
    await _removeLegacyKeyFiles();
    await _scrubClearJournalKeySlot();
    return true;
  }

  /// 写入密钥（**空串 = 清除**）。
  ///
  /// ⚠️ **写成功才算配置好**（OV-2：写入以落盘成功为成功）。
  /// ⚠️ **只写加密存储**（P0-1）：写成后把旧明文文件当残留删掉；
  /// 删残留失败不翻供（密钥已安全落盘，下次装载会再删）。
  Future<bool> save(String secret) async {
    final value = secret.trim();
    if (value.isEmpty) return clear();
    return _queue.submit(() async {
      try {
        await secureStore.write(kSecureApiKey, value);
      } on Object {
        return false;
      }
      _key = value;
      _loaded = true;
      await _removeLegacyKeyFiles();
      await _scrubClearJournalKeySlot();
      return true;
    });
  }

  /// 清除密钥（AUX-AC-02）。
  ///
  /// ⚠️ 顺序即语义：**先删明文残留、后删加密槽**。明文删失败 → 直接报失败，
  /// 加密槽与缓存都不动（否则「清掉了，重启又从明文文件迁回来」）；
  /// 加密槽删失败 → 同样报失败、缓存保留（不假报已清除）。
  Future<bool> clear() => _queue.submit(() async {
    if (!await _removeLegacyKeyFiles()) return false;
    try {
      await secureStore.delete(kSecureApiKey);
    } on Object {
      return false;
    }
    _key = null;
    _loaded = true;
    await _scrubClearJournalKeySlot();
    return true;
  });

  /// 删掉两个明文密钥文件（新名 + 旧名残留）。
  ///
  /// 返回 false 仅当某次删除明确失败（`RawStore.remove` 对「本来就没有」
  /// 的键也返回 true，故 false 一定是真失败；调用方据此决定是否翻供）。
  /// 本方法不抛错（`RawStore.remove` 的实现方约定是返回 bool 而非抛错，
  /// 这里仍防一手）。
  Future<bool> _removeLegacyKeyFiles() async {
    var ok = true;
    for (final key in <String>[StorageKeys.aiKey, StorageKeys.aiKeyLegacy]) {
      try {
        if (!await rawStore.remove(key)) ok = false;
      } on Object {
        ok = false;
      }
    }
    return ok;
  }

  /// 把清空 undo journal 里的 aiKey 槽清掉（**不含明文 key**）。
  ///
  /// journal 是旧版 `clearAll` 在清空前写的明文快照（v1 五槽 / v2 七槽 /
  /// v3 八槽）；升级设备上它可能还躺着旧密钥明文。迁移后密钥已进加密存储
  /// → journal 里的 aiKey 槽改为「不存在」（`present: false`、去掉 `value`），
  /// 其余槽原样保留 → 之后若 journal 被恢复，aiKey 槽只会删文件，
  /// 不会把明文密钥写回盘上。
  ///
  /// ⚠️ best-effort：journal 不在 / 读不出来 / 解码不合格 / 写失败 → 不动，
  /// 返回 false；**绝不因 journal 影响本次装载 / 保存 / 清除的结论**。
  /// ⚠️ 本方法只在**写队列临界段内**调用（`_load` / `save` / `clear` 都经
  /// `_queue.submit`）→ 与 `StorageService.clearAll` 的 journal 协议互斥，
  /// 不会改写正在写 journal 的清空流程。
  Future<bool> _scrubClearJournalKeySlot() async {
    try {
      final log = await rawStore.read(StorageKeys.clearUndo);
      if (log.state != RawReadState.present) return false;
      final journal = StorageService.decodeClearJournal(log.value);
      if (journal == null) return false;
      final entries = journal['entries'];
      if (entries is! List) return false;
      var scrubbed = false;
      for (final entry in entries) {
        if (entry is! Map) continue;
        if (entry['slot'] != 'aiKey') continue;
        if (entry['present'] == false && !entry.containsKey('value')) {
          continue;
        }
        entry['present'] = false;
        entry.remove('value');
        scrubbed = true;
      }
      if (!scrubbed) return false;
      final serialized = jsonEncode(journal);
      // ⚠️ 写回前再校验一次（改完的 journal 必须仍是合法 journal，
      // 否则宁可不动 —— 坏 journal 由启动恢复按 `journalInvalid` 处理）。
      if (StorageService.decodeClearJournal(serialized) == null) {
        return false;
      }
      final written = await rawStore.write(StorageKeys.clearUndo, serialized);
      return written;
    } on Object {
      return false;
    }
  }

  /// 解码存盘值（**兼容「JSON 字符串」与「裸字符串」两种落法**）。
  ///
  /// ⚠️ 文件后端写的是 `jsonEncode(明文)`；内存后端存的是裸字符串 →
  /// 两种都要认。结构不是标量（JSON 对象 / 数组）→ **当作未配置**
  /// （不把一段坏内容当成密钥）。
  static String? _decode(Object? value) {
    if (value == null) return null;
    if (value is! String) return null;
    final text = value.trim();
    if (text.isEmpty) return null;
    try {
      final decoded = jsonDecode(text);
      if (decoded is String) {
        final trimmed = decoded.trim();
        return trimmed.isEmpty ? null : trimmed;
      }
      if (decoded == null) return null;
      return null;
    } on FormatException {
      // 裸字符串（内存后端 / 手写文件）→ 原样取用。
      return text;
    }
  }
}

/// 密钥实现 Provider（**批 3 接入真实文件实现**；覆盖 `ai/key_store.dart` 的
/// 默认「未配置」实现；P0-1 起密钥的家是加密存储，见 [FileKeyStore]）。
final Provider<FileKeyStore> fileKeyStoreProvider = Provider<FileKeyStore>((
  Ref ref,
) {
  final service = ref.read(storageSessionProvider).service;
  return FileKeyStore(
    rawStore: service.rawStore,
    secureStore: ref.read(secureSecretStoreProvider),
    queue: service.queue,
  );
});
