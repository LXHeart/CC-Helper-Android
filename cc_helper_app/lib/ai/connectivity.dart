// ============================================================================
// ai/connectivity.dart —— 降级状态机（网络/依赖可用性）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-3「降级状态机」。
//
// 【状态与转移】（CHAT-F05）
//   noKey --配置key--> normal
//   normal --网络失败--> offline（规则兜底接管可覆盖指令）--> 恢复--> normal
//   normal --LLM坏结构/不可达--> llmDegraded（合并规则兜底，主路径优先）
//   noKey / offline 下**语音入口同置灰**（AD-011 ③）；
//   规则模式 = 事实本地路径，**不设独立开关**。
//
// ⚠️ 批 0 只落**签名级 stub**（批 1 落转移实现）。
// ============================================================================

import 'llm_client.dart';

/// 依赖可用性快照（驱动 [AgentAvailability]）。
class ConnectivitySnapshot {
  /// 构造可用性快照。
  const ConnectivitySnapshot({
    required this.hasKey,
    required this.networkReachable,
  });

  /// 是否已配 key。
  final bool hasKey;

  /// 网络是否可达。
  final bool networkReachable;
}

/// 降级状态机（按快照解析当前可用性）。
abstract class ConnectivityStateMachine {
  /// 当前可用性。
  AgentAvailability get availability;

  /// 依据新快照更新可用性。
  void update(ConnectivitySnapshot snapshot);

  /// 语音入口是否置灰（noKey / offline 时置灰，AD-011 ③）。
  bool get voiceInputEnabled;
}

/// 降级状态机的**实装**（批 1）。
///
/// 【转移表】（C-3 冻结口径，CHAT-F05）
/// ```text
///   noKey ──配置 key──▶ normal
///   normal ──网络失败──▶ offline ──恢复──▶ normal
///   normal ──LLM 坏结构/不可达──▶ llmDegraded ──恢复──▶ normal
/// ```
/// · `noKey` 与 `offline` → **语音入口置灰**（AD-011 ③ / AD-012 ⑩）；
/// · `llmDegraded`（有 key、网络可达但模型返回坏结构）→ 语音入口**保持可用**
///   （依赖口径=「已配 key + 网络可用」，AD-011 ③）；
/// · 规则模式**不设独立开关**（= 事实本地路径）。
class AppConnectivityStateMachine implements ConnectivityStateMachine {
  /// 构造降级状态机（初始按 [hasKey] 判定）。
  AppConnectivityStateMachine({bool hasKey = false})
    : _availability = hasKey
          ? AgentAvailability.normal
          : AgentAvailability.noKey;

  AgentAvailability _availability;

  @override
  AgentAvailability get availability => _availability;

  @override
  bool get voiceInputEnabled =>
      _availability != AgentAvailability.noKey &&
      _availability != AgentAvailability.offline;

  @override
  void update(ConnectivitySnapshot snapshot) {
    if (!snapshot.hasKey) {
      _availability = AgentAvailability.noKey;
      return;
    }
    if (!snapshot.networkReachable) {
      _availability = AgentAvailability.offline;
      return;
    }
    _availability = AgentAvailability.normal;
  }

  /// 报告**网络失败**（有 key 但连不上）→ `offline`。
  void reportNetworkFailure() {
    if (_availability == AgentAvailability.noKey) return;
    _availability = AgentAvailability.offline;
  }

  /// 报告**LLM 坏结构 / 不可达** → `llmDegraded`（合并规则兜底，主路径优先）。
  void reportLlmDegraded() {
    if (_availability == AgentAvailability.noKey) return;
    _availability = AgentAvailability.llmDegraded;
  }

  /// 报告**恢复**（一次成功请求）→ `normal`（横幅自动消失）。
  ///
  /// ⚠️ `noKey` **不**因一次成功而变成 `normal`：没配 key 就没有正常路径。
  void reportRecovered() {
    if (_availability == AgentAvailability.noKey) return;
    _availability = AgentAvailability.normal;
  }

  /// 配置了 key（`noKey → normal`）。
  void reportKeyConfigured() {
    _availability = AgentAvailability.normal;
  }
}
