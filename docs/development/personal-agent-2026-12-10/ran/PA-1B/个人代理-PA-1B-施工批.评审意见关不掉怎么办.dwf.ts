// 主会话的决定（用户未答复；四种处置里只有 accept 是替用户放宽标准，故选 retry）。三条都已在代码里核实属实，改法明确。
return {
  action: "retry",
  note:
    "主会话的决定（用户未答复；只有 accept 是替用户放宽标准，故选 retry）：C9 已核实——「已过期」分组内首句改成对 pending/active 都成立的表述（候选从未进入对话，不能说「不再随对话发送」）；D2 已核实——工单 PA-1B.md:82 的 preference_store.dart:171 改为 :172（171 是文档注释行，:176 不变）；D3 已核实——personal_memory_page.dart:789-792 的文档注释同步为「过期 pending 可确认生效或不用此条（删除并写 7 天冷却）；过期 active 可恢复生效或忘记」。",
};