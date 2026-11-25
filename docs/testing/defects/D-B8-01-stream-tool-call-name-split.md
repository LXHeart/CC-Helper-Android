# D-B8-01 · 流式 tool_calls 名称与 id 分片到达时工具名为空（P2）

- 发现：批 8 设备走查（2026-11-25，release `fbcab9d610f2eeff687c5bb65a30ddcc4f663c4da3292d087601c15789d9b8b8`，emulator-5554，TC kit / TOOL-AC-20）。
- 现象：同一句「What is the lunar date for 2026-11-22?」在 05:41 两次成功（成功卡逐值正确），
  05:47 与 05:51 再问同一句连续出现失败卡：
  `小工具 / 失败 / 这个操作暂时用不了 / 「」不在当前可用的工具清单里。`
  （工具名为空；一轮内可重复多张）。同期问 2026-02-30 也先出现 4 张同款空名失败卡，
  下一轮才由模型改用正确工具得到「公历里没有…」的失败结论。
- 根因（代码定位，待实现席复核）：`lib/ai/dio_llm_client.dart:275-292` 只在**同时带
  `id` 的那个 delta** 里取 `function.name` 作为 `ToolCallStart.toolId`；OpenAI 兼容网关
  可能把 `name` 放在**后续不带 id 的 delta**（`{index:0,function:{name:"kit.lunar"}}`）。
  解析器对不带 id 的 name 分片不产生任何事件、也不记忆，队列 `traces[callId].toolId`
  永远为空 → `ToolExecutor.execute` 按未知工具失败（`tool_executor.dart:82-90`），
  失败卡把空 toolId 原样插入「」。
- 影响：P2。**核心工具链间歇性不可用**（kit 与既有工具同路径），取决于网关分片方式；
  与批 8 改动无关，属既有路径缺陷，但阻塞 TOOL-AC-20 的稳定设备复验与交付门。
- 修复要求：
  1. 解析器按 `index` 记忆 name（可多次分片拼接），带 id 的分片若缺 name，用已记忆值；
     后续到达的 name 分片须产生**名称更新事件**（或等价机制），不得静默丢弃。
  2. 队列按 callId 回填 `ToolCallTrace.toolId`；`_buildCalls` 产出的 `ToolCallRequest.toolId`
     必须为非空（正常调用）。
  3. 回归：name 与 id 同片（现状）、id 先到 name 后到、name 先到 id 后到（若可行）三种分片
     顺序均有断言；既有 665 测试不削弱；`flutter analyze` 0。
- 复核：实现席定向测试 + 测试有效性席抽验（含变异）+ 正确性席复核；重建 release 后在
  同一 AVD 重跑 lunar 正常/表外两句，确认无空名失败卡。
- 登记：`docs/testing/cycles/2026-11-25-batch8/RESULTS.md` D-B8-01；修复轮次 fix-attempt-1。
