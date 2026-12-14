log("⏸ 第三方确认后仍有 T8、T11 未关闭。用户尚未答复，本次由主会话按纪律选不放宽标准的 retry。");
for (const one of open) {
  if (one.id === "T8") {
    one.suggestion = "T8 定点修复：在 scheduled_task_tools_test.dart 补通过真实 toolServicesProvider 装配取得命令层且不 override scheduledTaskCommandsProvider 的测试，调用 pause() 成功以验证生产 engineFactory 能构建引擎；另测 engineFactory 抛错时 pause() 返回 scheduled_task_engine_unavailable 且任务存储不变。不要只用直连 engine 的测试替代生产装配覆盖。由流程后续统一串行门禁验证，不自行运行 Dart/Flutter 命令。";
  }
  if (one.id === "T11") {
    one.suggestion = "T11 定点修复：在 test/agent/scheduled_task_tools_test.dart 直接导入 package:cc_helper_app/agent/commands/todo_commands.dart（可 show TodoCommands），不能依赖其他库的内部 import 转出符号。由流程后续统一串行门禁验证，不自行运行 Dart/Flutter 命令。";
  }
}
trail(batch).push(
  "## 主会话在「评审意见关不掉」时的裁决",
  "- 用户收到 T8、T11 未关闭的通知后尚未答复；按纪律主会话选择 retry，不放宽标准。只定点处理 T8 生产 engineFactory 装配覆盖与 T11 TodoCommands 显式导入，其他意见不动。",
  "- 处置决定来自主会话，不是用户授权；如下一轮仍未关闭，按后续等人点再次报告，不自动 accept。",
  "",
);
return { action: "retry", note: "主会话裁决（用户尚未答复，按纪律不放宽标准）：只定点修复 T8 与 T11。T8：补不 override scheduledTaskCommandsProvider、经真实 toolServicesProvider 取命令层的测试，pause() 成功以验证生产 engineFactory；再测工厂抛错返回 scheduled_task_engine_unavailable 且存储不变。T11：在 scheduled_task_tools_test.dart 直接导入 agent/commands/todo_commands.dart 的 TodoCommands。其他意见不动；Dart/Flutter 检查由流程统一串行门禁执行。" };