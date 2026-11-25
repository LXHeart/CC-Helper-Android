# DISPATCH-parser-b8 · D-B8-01 修复两席复核（只读 · 独立上下文）

- 派发：主理人 · 2026-11-25。对象：流式 tool_calls 名称分片缺陷（P2）。
- 缺陷：`docs/testing/defects/D-B8-01-stream-tool-call-name-split.md`
- 实现交付：`docs/development/handoffs/2026-11-25-batch8/DELIVERY-parser-b8.md`（**不采信其结论**）
- 冻结：3 个修改文件（`lib/ai/dio_llm_client.dart`、`lib/ai/llm_client.dart`、`lib/agent/serial_send_queue.dart`）
  的 `git diff` sha256 = **`1584df62ed1cd253a367764f8eac3eb098eba102d9f56f0910eb0117136f7685`**；
  新测试 `test/agent/tool_call_split_e2e_test.dart` sha256 = **`a4e3c661…`**。审查开始/结束各核一次。
- 工作区另有批 8 其他未提交改动（kit/data/settings/docs），**属正常**；只审上述修复面。

## 一、正确性（通用代理承载 · 报告 REVIEW-correct-parser-b8.md）

1. 根因复核：id 与 name 分片到达时旧路径是否必空；实现席声称的第二条路径（重复 id 整条替换轨迹会抹名/清参数）是否真实；修复是否同时堵住两条。
2. 解析器：按 index 记忆/拼接 name、缺名回退、name 后到补发事件；多 tool_calls 并发 index 隔离；空 name 分片不得污染；既有 name+id 同片行为不变。
3. 队列：`ToolCallName` 回填仅当轨迹存在/名非空；重复 start 合并语义（不抹名、不丢已累积 args、ended 状态）；`_buildCalls` 输出 toolId 非空。
4. 契约：`llm_client.dart` 新事件是否最小侵入；是否有消费者遗漏（switch 穷尽）；无新依赖。
5. 禁改面：不得动 data_center/settings/storage 的 D-B7 修复、kit 业务、android、pubspec；不得 git commit。
6. 定向复核可跑 `flutter test test/ai/dio_llm_client_test.dart test/agent/tool_call_split_e2e_test.dart`（≤1 进程）；不跑全量（归主理人）。

## 二、测试有效性（fused-android-review-testing · 报告 REVIEW-testing-parser-b8.md）

1. 新增 12 条用例的断言是否真能捕获缺陷：三种分片顺序（同片/id先/name先）、重复 id、多 index、参数不丢；e2e 是否走真实解析→队列→`_buildCalls` 而非只测局部。
2. 变异抽验 ≥3 条（备份→变异→定向红→还原→sha256/diff 0 残留）：重点 M1 不记忆 name、M2 不补发名称、M3 队列不回填、M4 旧整条替换语义；另做 ≥1 条台账外探针（如 name 分片拼接只保留最后一段）。
3. 既有测试是否被削弱（665 基线→677）；新用例是否“删实现仍绿”。
4. 只跑定向单文件（≤1 进程），不跑全量；不碰设备；不改业务源码。

## 三、回传

报告路径 + ≤200 字摘要（结论/问题分级/阻断项）。发现阻断立即回传。
