// ============================================================================
// agent/cards.dart —— 结果卡片 payload 模型
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-6（唯一卡片模型）
//       + §4 末共享文件表（**唯一写入者 = client-tools-b2**，chat/data_center 双消费者）。
//
// 【纪律】
//   · 本文件是**唯一**卡片模型；chat 与 data_center 均消费它，**不得各写一份**；
//   · 状态**不得只靠颜色**表意（DoD 38）→ 每张卡必须带状态文字；
//   · 禁用态换色**不用 opacity**（V10）；深底纯白字写字面量 `#FFFFFF`（V22）。
//
// ⚠️ 批 0 只落**签名级 stub**（批 2 由 client-tools-b2 实现）。
// ============================================================================

export 'tool_registry.dart' show CardAction, CardDisclosure, CardPayload, ToolStatus;
