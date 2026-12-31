// ============================================================================
// agent/notes_egress.dart —— 首次出网说明的**端点身份**与「已说明」记录
// （批 9 S7 · AD-024 / 工程设计 §6.3）
// ----------------------------------------------------------------------------
// 依据：工程设计 §6.3
//       · 首次向某服务商 / 自定义端点发送命中内容前，明确说明「已存笔记内容
//         将发往当前配置的模型服务商」，取消则不发；
//       · 说明身份 = **服务商标识 + 端点指纹**（**不以 API key 明文作身份**）；
//       · 同目标不重复、设置页可重置、换服务商 / 端点重新说明。
//
// 【候选层标注】说明的**确认 / 记忆细则**是专业候选（NOTE-AC-14，Q6 未逐项
//   批准）：本文件按候选口径落码——推荐「发送前明确目标并等待确认、取消不
//   发送、同目标不重复、设置可重置、换端点重新说明」。验收单列候选层，
//   不冒称用户逐项已选；首次说明本身（U8）是已定项。
//
// 【身份口径】
//   指纹 = 服务商 id + 基址 + 协议 + 模型的 FNV-1a 64 位摘要（十六进制）。
//   ⚠️ **密钥不参与指纹**（需求稿 §6.7「不记录 API key 明文作为说明身份」）；
//   换 key 不触发重新说明，换服务商 / 端点 / 模型触发。
// ============================================================================

import 'dart:convert';

/// 端点身份（说明身份 = 服务商 + 端点；不含密钥）。
class NotesEgressEndpoint {
  /// 构造端点身份。
  const NotesEgressEndpoint({
    required this.providerId,
    required this.baseUrl,
    required this.model,
    this.protocol = 'chatCompletions',
  });

  /// 服务商标识（如 `minimax`）。
  final String providerId;

  /// 服务商基址。
  final String baseUrl;

  /// 模型标识（换模型 = 换端点身份，重新说明）。
  final String model;

  /// 不同协议对应不同的发送路径。
  final String protocol;

  /// 端点指纹（**不含密钥**；FNV-1a 64 位十六进制摘要）。
  String get fingerprint =>
      fnv1a64Hex(jsonEncode([providerId, baseUrl, protocol, model]));

  /// 面向用户的端点摘要（说明卡用；不含密钥、不含完整基址查询参数）。
  String get label =>
      '$providerId · ${Uri.tryParse(baseUrl)?.host ?? '未知地址'} · $model · $protocol';

  @override
  bool operator ==(Object other) =>
      other is NotesEgressEndpoint &&
      other.providerId == providerId &&
      other.baseUrl == baseUrl &&
      other.model == model &&
      other.protocol == protocol;

  @override
  int get hashCode => Object.hash(providerId, baseUrl, model, protocol);
}

/// FNV-1a 64 位摘要（十六进制；仅作**身份标记**，非安全摘要）。
///
/// ⚠️ 依赖 Dart VM int 的 64 位补码溢出回绕（移动端目标平台均为 VM）。
String fnv1a64Hex(String input) {
  var hash = 0xcbf29ce484222325;
  for (final byte in utf8.encode(input)) {
    hash ^= byte & 0xFF;
    hash = hash * 0x100000001b3; // 64 位回绕（VM int 语义）
  }
  return hash.toRadixString(16).padLeft(16, '0');
}

/// 「已说明」记录口（端点指纹 → 是否已说明）。
///
/// 实现方必须**不记录任何密钥 / 笔记内容**——只存端点指纹集合（NOTE-AC-13
/// 日志纪律：存储面同样不夹带内容）。
abstract class NotesEgressConsentStore {
  /// 构造。
  const NotesEgressConsentStore();

  /// 该端点是否已说明过（未记录 = false → 需要说明）。
  Future<bool> isExplained(String fingerprint);

  /// 记录一次说明（同端点幂等）。
  Future<void> markExplained(String fingerprint);

  /// 重置全部说明记录（设置页「笔记出网说明重置」行；重置后换 / 同端点都
  /// 会重新说明）。
  Future<void> resetAll();

  /// 已记录的端点数（设置行如实展示用）。
  Future<int> explainedCount();
}

/// 内存实现（单测 / 未接偏好层场景）。
class MemoryNotesEgressConsentStore extends NotesEgressConsentStore {
  /// 构造内存实现。
  MemoryNotesEgressConsentStore();

  final Set<String> _explained = <String>{};

  @override
  Future<bool> isExplained(String fingerprint) async =>
      _explained.contains(fingerprint);

  @override
  Future<void> markExplained(String fingerprint) async {
    _explained.add(fingerprint);
  }

  @override
  Future<void> resetAll() async {
    _explained.clear();
  }

  @override
  Future<int> explainedCount() async => _explained.length;
}

/// 注入段用的可读时刻（月-日 时:分；与卡片口径一致的独立轻实现，避免 agent
/// 层反向依赖工具层）。
String formatStampForContext(int ms) {
  final t = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.month}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
}
