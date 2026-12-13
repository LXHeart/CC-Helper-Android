log("⏸ 评审意见关不掉：主会话裁决 retry——本轮只定点修 M1、M2；C3/C12/T7 按产品待决记入总账。");
// 三条产品待决项：本批不修，如实记成「未确认」的发现进总账与最终报告；不替用户接受成「已关闭」。
const deferredIds = ["C3", "C12", "T7"];
const deferred = open.filter((one) => deferredIds.includes(one.id));
for (const one of deferred) {
  recordFinding(
    one.severity,
    `${batch.id} ${one.where}`,
    `评审意见未关闭（本批按产品待决收口）：${one.problem}`,
    `建议：${one.suggestion}；处置：主会话裁决本批不修、记为产品待决（用户尚未确认）；代码与测试里的如实注释保留，设计文档与工单原文不改。`,
    false,
  );
}
if (deferred.length > 0) {
  trail(batch).push(
    "## 主会话在「评审意见关不掉」时的裁决",
    ...deferred.map((one) => `- ${one.id}：本批不修，记为产品待决（用户尚未确认）——${one.problem}`),
    "- M1、M2：本轮定点修（M1 把 mode:'default' 当「未显式配置」；M2 统一对话路的失败文案）",
    "",
  );
}
open.splice(0, open.length, ...open.filter((one) => !deferredIds.includes(one.id)));
for (const one of open) {
  if (one.id === "M1") {
    one.suggestion =
      "把 reminder 为 null 或 mode == 'default' 都视为「未显式配置」，确认时落 kRitualDefaultReminder（atDeadline）；其余任何合法 reminder 原样保留。按工单步骤 5「默认取 atDeadline、不沿用 kTodoNewTaskDefaultReminder」执行，不改设计文档与工单。补一条用例：新建待办（TodoCommands.add 缺省 mode:'default'）确认后提醒为 atDeadline；并断言显式配置的 reminder 仍被保留。";
  }
  if (one.id === "M2") {
    one.suggestion =
      "给对话路补上 ritual_unavailable / ritual_item_invalid / ritual_too_many_items 三个原因码的人类文案（加进 todoReasonText，或抽一处共用映射让对话与页面两条路都用它），不得把内部码展示给用户；补一条对话路确认失败文案的用例。";
  }
}
return {
  action: "retry",
  note: "主会话裁决（用户未答复，按纪律选不放宽的 retry）：本轮只定点修 M1、M2；C3、C12、T7 按产品待决收口（记入总账，代码与测试里的如实注释保留，不改设计文档与工单）。M1：mode:'default' 视为未显式配置、落 atDeadline，并补新建待办用例；M2：统一对话路与页面路的失败文案。",
};