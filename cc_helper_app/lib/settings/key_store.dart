// ============================================================================
// settings/key_store.dart —— 本机密钥实现（**只出明文给内存，不回显**）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/aux-ui.md §2「AI 能力」行
//       + docs/android/architecture/development-plan.md §3 C-1（密钥单独文件 +
//         排除系统备份，AF-3）
//       + requirements/overview.md OV-7（密钥不进导出 / 埋点 / 日志；界面只显示
//         掩码，可一键清除）
//
// 【为什么落在 settings/】
//   `ai/key_store.dart` 只定义了**读取口**（`KeyStore` 抽象，批 1 落），
//   批 1 的默认实现恒为「未配置」（只有 `--dart-define` 联调通道）。
//   批 3（设置页）接入真实文件实现 → 用 `Provider` 覆盖默认实现即可
//   （`ai/key_store.dart` 的注释就写明了这条例外路径）。
//
// 【存储口径】
//   · 键 = `StorageKeys.aiKey`（C-1 冻结的密钥键；**与 `clearAll` 的槽位表
//     一致** → 清空全部数据时密钥随之清除，AUX-AC-06）；
//   · 值 = 明文字符串（**只在本机**；不进导出备份、不进日志）；
//   · 通道 = `RawStore`（**文件 IO 只在 storage 层发生**）。
//
// 【备份排除（AF-3）】
//   Android 侧排除规则见 `android/app/src/main/res/xml/data_extraction_rules.xml`
//   与 `backup_rules.xml`（API 31+ 走前者、≤30 走后者；**两份同口径**）。
//   ⚠️ **按真实文件名排除**（密钥与信封**同目录平铺**，不落在 `keys/` 子目录）：
//     ① **当前键名**的密钥文件（`StorageKeys.aiKey`）——本实现写出的那个；
//     ② **旧键名**的密钥文件（`StorageKeys.aiKeyLegacy`）——批 3~6 期间落盘的
//        残留，**必须继续排除**（**双保险**：批 7 · F3 启动时把旧名文件改名
//        迁移到新名，但**迁移未跑到 / 失败的设备上旧名仍可能存在**）；
//     ③ **清空 undo journal**（`StorageKeys.clearUndo`）——5 槽明文快照，
//        **含 aiKey 槽** → 同样是明文密钥载体 → 一并排除。
//   → 三名齐全 → 云备份与设备到设备迁移**都不带走明文密钥**（AF-3 / OV-7）。
// ============================================================================

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ai/key_store.dart';
import '../chat/chat_controller.dart';
import '../storage/envelope.dart';
import '../storage/queue.dart';
import '../storage/raw_store.dart';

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
/// 读取失败不缓存成“未配置”，调用方可显示失败并重新读取。
class FileKeyStore extends KeyStore {
  /// 构造密钥实现。
  FileKeyStore({required this.rawStore, WriteQueue? queue})
    : _queue = queue ?? SerialWriteQueue();

  /// 底层原始存储（**文件 IO 只在 storage 层发生**）。
  final RawStore rawStore;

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
    final raw = await rawStore.read(StorageKeys.aiKey);
    if (raw.state == RawReadState.ioError) {
      _loaded = false;
      _key = null;
      return false;
    }
    if (raw.state == RawReadState.absent) {
      _loaded = true;
      _key = null;
      return true;
    }
    _loaded = true;
    _key = _decode(raw.value);
    return true;
  }

  /// 写入密钥（**空串 = 清除**）。
  ///
  /// ⚠️ **写成功才算配置好**（OV-2：写入以落盘成功为成功）。
  Future<bool> save(String secret) async {
    final value = secret.trim();
    if (value.isEmpty) return clear();
    return _queue.submit(() async {
      final ok = await rawStore.write(StorageKeys.aiKey, value);
      if (!ok) return false;
      _key = value;
      _loaded = true;
      return true;
    });
  }

  /// 清除密钥（AUX-AC-02）。
  Future<bool> clear() => _queue.submit(() async {
    final ok = await rawStore.remove(StorageKeys.aiKey);
    if (!ok) return false;
    _key = null;
    _loaded = true;
    return true;
  });

  /// 解码存盘值（**兼容「JSON 字符串」与「裸字符串」两种落法**）。
  ///
  /// ⚠️ 文件后端写的是 `jsonEncode(明文)`；内存后端存的是裸字符串 →
  ///   两种都要认。结构不是标量（JSON 对象 / 数组）→ **当作未配置**
  ///   （不把一段坏内容当成密钥）。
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
/// 默认「未配置」实现）。
final Provider<FileKeyStore> fileKeyStoreProvider = Provider<FileKeyStore>((
  Ref ref,
) {
  final service = ref.read(storageSessionProvider).service;
  return FileKeyStore(rawStore: service.rawStore, queue: service.queue);
});
