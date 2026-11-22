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
  const ConnectivitySnapshot({required this.hasKey, required this.networkReachable});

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
