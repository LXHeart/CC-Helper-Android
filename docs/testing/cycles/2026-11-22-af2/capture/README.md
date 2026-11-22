# AF-2 真实 SSE 抓包与夹具复核（2026-11-22）

## 捕获方式与保真度

- **请求体**：由应用控制器真实构建（临时 flutter test 导出，与 `dio_llm_client._buildBody` 同构映射）——含 persona 系统提示、35 项工具 schema、`stream:true`、`model=MiniMax-M3.1-Flash`，即设备实发的同一形状。
- **捕获点**：宿主 `curl -N` 直连 `https://api.minimaxi.com/v1/chat/completions`（与设备同一端点/模型/载荷；key 仅经 header，未落任何文件）。
- **为何不做设备端 TLS MITM**：Flutter/Dart 不信任用户 CA，需 mitmproxy+系统证书注入+模拟器可写系统重启，成本高；行为正确性已由设备实跑背书（见 ../evidence/01-05），此处目标是**线缆帧形态**，API 边界捕获同等有效。

## 两份真实流

| 文件 | 场景 | 帧统计 | 关键形态 |
|---|---|---|---|
| `sse-frames-tool_calls.txt` | 「记一杯拿铁 28」→ ledger.add | 31 帧 / 7293B / 1.48s | 1×role 首帧 → **19×reasoning_content** → 9×tool_calls 分片 → 1×finish=tool_calls → [DONE] |
| `sse-frames-text-stop.txt` | 「用一句话介绍你自己」 | 6 帧 / 1438B / 1.48s | 2×reasoning_content → **1×content 整段** → finish=stop → [DONE] |

## 夹具口径复核结论（合成夹具假设 vs 真实线缆）

| 解析器假设（test/ai/sse_parser_test.dart 等） | 真实数据 | 判定 |
|---|---|---|
| `data: ` 前缀 + 空行分帧；`\r\n` 兼容 | 实测全 `\n\n` 分帧 | ✓ |
| `data: [DONE]` 哨兵收尾 | 两份流均以 [DONE] 收尾 | ✓ |
| 首帧 `delta.role="assistant"` | ✓（两份流首帧均为 role 帧） | ✓ |
| tool_calls：首片含 id/type/function.name/arguments=""+index，后续帧仅 arguments 分片（按 index 累积） | 帧20 实测 `{"id":"call_01a…","type":"function","function":{"name":"ledger.add","arguments":""},"index":0}`，后 8 帧纯 arguments 分片 | ✓ |
| `finish_reason`：tool_calls（工具轮）/ stop（文本轮） | 两种终值均实测 | ✓ |
| **`reasoning_content` 显式忽略**（「思维链不进气泡」，dio_llm_client.dart:269） | 真实流 19+2 帧思考增量；设备气泡全程无思考文本泄漏 | ✓ 策略正确且必要 |
| content 文本增量累积（TextDelta） | 短回复实测**单片整发**（整句一个 delta），累积逻辑天然兼容 | ✓ |

## 结论

**AF-2 保留子项（SSE+tool_calls 组合行为）实测通过**：合成夹具的全部帧形态假设与真实线缆一致，无一处需要改解析器；`reasoning_content` 忽略策略被证明必要（占真实帧量 ~63%）。流式呈现自本记录起可作为验收承诺（短回复存在单片整发形态，打字机效果取决于后续帧的时间分布，属增强而非正确性）。
