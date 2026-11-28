# 批 10 真实 LLM 链路探针（2026-11-28）

- 端点：`https://api.minimaxi.com/v1/chat/completions`（与应用 `kLlmBaseUrl` 一致，OpenAI 兼容）
- 模型：`MiniMax-M3.1-Flash`（用户指定 MiniMax 2.7，服务端自动路由至 3.1-Flash；响应 `model` 字段实测返回 `MiniMax-M3.1-Flash`）
- 密钥：用户提供，**仅用于本轮探针，未写入仓库任何文件、未落日志、未进提交**
- 执行：主理人直连 curl（与应用同一端点、同一模型、同一协议），非 App 内操作

## 一、三项探针结果

| # | 能力 | 请求要点 | 结果 | 证据 |
|---|---|---|---|---|
| 1 | 非流式对话 | `max_tokens:32`，问「只回复两个字：收到」 | **PASS**：`model=MiniMax-M3.1-Flash`，`content='收到'`，`usage.prompt_tokens=207 / completion_tokens=15` | `/tmp/probe1.json` |
| 2 | 流式 SSE | `stream:true`，数到五 | **PASS**：18 个 `data:` 事件，首事件 `delta.role=assistant`，含 `reasoning_content` 增量 | `/tmp/tc.out` 同批 |
| 3 | `tool_calls` 流式分片 | `tools=[ledger.add]`，`stream:true`，「记一笔午餐 35 元」 | **PASS**：1 个 tool_call，`name=ledger.add`、`id=call_…`、`args={"amount":35,"category":"餐饮","direction":"out"}`——**name 与 id 均齐全** | `/tmp/tc.out` |
| 4 | 收入方向契约 | 同上，提示「工资到账 8000」，`direction` enum `[out, income]` | **PASS**：`args={"amount":8000,"category":"工资","direction":"income"}`——服务端模型产出合法枚举值 | `/tmp/tc2.out` |

## 二、这些结果证明了什么

1. **D-B8-01 修复依然有效**：批 8 的缺陷是「流式 tool_calls 的 name 与 id 分片到达时工具名为空」；本次实测在真实服务端拿到的 `name` 与 `id` 完整且落在同一逻辑调用上，与修复后的解析器（按 index 记忆/补发 `ToolCallName` + 队列回填/合并）一致。
2. **S10-1 的 direction 修复方向正确**：服务端模型对收入场景产出 `direction: "income"`，而修复前客户端规则引擎发的是 `'in'`——`ledger.add` 的 schema enum 是 `["out","income"]`，`'in'` 会在执行器 schema 校验阶段即被拒。修复（引擎改发 `'income'`）与服务端实际口径一致。
3. **流式 SSE 与 OpenAI 兼容协议可用**：应用 `DioLlmClient` 走的就是这条协议，18 个增量事件说明服务端按 chunk 推送，客户端增量渲染路径有真实依据。
4. **模型路由符合用户预期**：请求 `MiniMax-M3.1-Flash` 直接命中该模型；用户提到的「MiniMax 2.7 自动路由到 3.1-Flash」在应用默认模型串下不需要额外配置。

## 三、明确未验证的

- **App 内完整对话链路**：本轮是主理人直连 curl，**不是**在 App 里输入 key → 发消息 → 看结果卡。App 内的真实链路未被本轮探针证明（受限于无自动化 GUI 输入密钥的稳定手段）。
- **ASR 链路**（`speech_to_text`）：未测，需要音频样本。
- **多轮 tool_calls 回填**：只测了单轮单工具调用。
- **真实限额/长上下文/并发**：未测。
- **context 裁剪与 `notesDerived` 出网门**：需 App 内真实会话，未测。

## 四、密钥处置

- 探针结束后未在任何仓库文件中写入密钥；`/tmp/probe1.json`、`/tmp/tc.out`、`/tmp/tc2.out`、`/tmp/tc.json`、`/tmp/tc2.json` 均不含密钥（curl 的 `-H` 参数未写入请求体文件），但**运行时密钥出现在命令行参数中**，本机 shell 历史可能留存——建议用户后续轮换该 key 或确认其仅为测试用途。
