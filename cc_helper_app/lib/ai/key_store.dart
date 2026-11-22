// ============================================================================
// ai/key_store.dart —— 密钥读取口（**只出明文给内存，不回显**）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-1（密钥单独文件 +
//       排除系统备份）与 requirements/agent-chat.md §3.1 PE-5 / §6（OV-7）
//
// 【纪律】
//   · 密钥**只在设备本地**，不进对话回显、不进导出、不进日志（PE-5 / OV-7）；
//   · 未配置 key → **不发任何请求**（DoD 98）；
//   · 本文件只定义**读取口**；真实文件实现属 `storage/`（批 2/批 3 落），
//     批 1 提供**未配置**实现（对齐 CHAT-AC-01「全新安装、未配 key」）。
// ============================================================================

/// 密钥读取口。
///
/// 实现方在启动时把密钥读进内存并缓存；[currentKey] 只返回**明文**给
/// LLM/ASR 客户端拼请求头，**不得**写日志或进 UI 文案。
abstract class KeyStore {
  /// 构造密钥读取口。
  const KeyStore();

  /// 当前密钥（未配置 = null）。
  String? get currentKey;

  /// 是否已配置 key。
  bool get hasKey => (currentKey ?? '').trim().isNotEmpty;

  /// 确保密钥已装载（**D-B3-03**：文件型实现首次调用时读一次盘）。
  ///
  /// 默认空实现：同步缓存型（如 [UnconfiguredKeyStore]）无需装载；
  /// 调用方（降级状态机）据此消除「启动时密钥文件未预载 → 横幅误报无 key」。
  Future<void> ensureLoaded() async {}
}

/// 联调用的**临时** key 注入通道（`--dart-define`）。
///
/// ⚠️ **只用于本地联调**（AF-2 子项：真实 MiniMax 国内域名联调）：
///   · 用法：`flutter run --dart-define=CC_HELPER_LLM_KEY=sk-xxxx -d <device>`；
///   · **密钥只出现在本机命令行与构建产物里，绝不入库、绝不写进源码**；
///   · 批 3（设置页）接入真实「设置 → AI 能力」输入后，本通道**作废**，
///     届时删掉本常量与 [UnconfiguredKeyStore] 的回退分支。
const String kDartDefineLlmKey = String.fromEnvironment('CC_HELPER_LLM_KEY');

/// 恒为「未配置」的密钥实现（批 1 默认）。
///
/// ⚠️ 若构建时带了 `--dart-define=CC_HELPER_LLM_KEY=...`，本实现会回退到该值
///    （**仅联调**）；否则恒为未配置 → 走本地规则模式（CHAT-AC-01）。
///
/// 批 3（设置页）接入真实文件实现后，用 `Provider` 覆盖本实现即可。
class UnconfiguredKeyStore extends KeyStore {
  /// 构造未配置实现。
  const UnconfiguredKeyStore();

  @override
  String? get currentKey {
    if (kDartDefineLlmKey.isEmpty) return null;
    return kDartDefineLlmKey;
  }
}
