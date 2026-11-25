# DELIVERY-parser-b8 · 批 8 交付门缺陷修复（D-B8-01 流式 tool_calls 名称分片）

> 交付席：客户端实现席 **client-b8-parser**（`fused-android-client`）· 2026-11-25。
> 缺陷：`docs/testing/defects/D-B8-01-stream-tool-call-name-split.md`（P2 · 修复轮次 **fix-attempt-1**）。
> 基线：`19cceb7`（HEAD）+ 工作区既有未提交改动（D-B7-02/03、kit-b8、data-b8 —— **本席一行未碰**）。
> 状态：**根因复核成立** → 最小修复落地；新增 **12 条**定向用例；
> **全量 677 测试绿**（基线 665 + 本席 12）；`flutter analyze` **0**；
> 变异 **4 条逐条红 + 还原 0 残留**。
> **未做**：设备复验（简报「不碰设备」→ 由主理人执行，步骤见 §七）；
> **不签独立 QA 结论**（本席只报实现 + 自测 + 变异证据）。

---

## 一、根因复核（**成立**，且发现第二条同症状路径）

### 1.1 缺陷文件所述路径 —— **代码定位属实**

修复前 `lib/ai/dio_llm_client.dart`（`_mapFrame` 的 tool_calls 段，原 275-292 行）：

```dart
if (callId is String && callId.isNotEmpty) {      // ← 只有「带 id 的分片」才进这一支
  tracker.remember(index, callId);
  events.add(ToolCallStart(callId: callId, toolId: name is String ? name : ''));
}
```

- `name` 取自**同一片**的 `function.name`；
- 后续**不带 id** 的 name 分片（`{index:0,function:{name:"kit.lunar"}}`）→ **既不产生事件、也不被记忆**（`name` 是每片局部变量，出片即丢）；
- 于是 `ToolCallStart.toolId == ''` → 队列 `traces[callId].toolId == ''` →
  `_buildCalls` 产出的 `ToolCallRequest.toolId == ''` →
  `agent_loop.dart:60-66` 把空串当工具 id 传给执行器 →
  `tool_executor.dart:82-90` `registry.byId('')` 为 null → 失败卡
  `「」不在当前可用的工具清单里。`（**与设备实证的空名失败卡逐字吻合**）。

### 1.2 复核中发现的**第二条同症状路径**（原缺陷未列）

修复前 `lib/agent/serial_send_queue.dart:325-329` 对**每一个**带 id 的分片都
**整条替换**轨迹：`traces[callId] = ToolCallTrace(callId: callId, toolId: toolId)`。
若网关在后续分片里**重复下发 id**（OpenAI 兼容网关的常见形态），那一片的
`function.name` 为空 → 解析器交出 `toolId: ''` → **把已知名字抹成空**，
并把已累积的参数增量一并清掉（→ 参数 JSON 变残缺）。
→ **两条路径都会产出同一个「」空名失败卡**；修复必须同时堵住。

> 证据等级：1.1 与 1.2 均为**代码级复核**（读码 + 变异 M4 复现旧语义）。
> **设备实测**（哪种分片形态命中）**未做**（本席不碰设备）→ 见 §七风险。

---

## 二、修复口径（**不改协议语义、不新增依赖**）

| # | 口径 | 落点 |
| --- | --- | --- |
| 1 | **按 `index` 记忆 name**（可多次分片拼接；整名重复下发按「重复」忽略，不叠成 `kit.kit.lunar`） | `dio_llm_client.dart` `_ToolCallTracker.rememberName` |
| 2 | **带 id 的分片若缺 name → 用已记忆值**（不再交空串） | 同上 + `_mapFrame` 事件构造 |
| 3 | **后续不带 id 的 name 分片 → 补发「名称更新事件」**（不静默丢弃） | 新事件 `ToolCallName`（C-3 2026-11-25-1） |
| 4 | **队列按 callId 回填** `ToolCallTrace.toolId` | `serial_send_queue.dart` `case ToolCallName` |
| 5 | **重复的 start 改为「合并」**（不抹名、不丢参数增量） | `serial_send_queue.dart` `case ToolCallStart` |
| 6 | **正常路径（name 与 id 同片）行为不变** | 回归用例钉死：start 数 = 1、**不产生** `ToolCallName` |

### 2.1 为什么新增一个事件（**契约扩展，如实登记**）

缺陷要求「后续到达的 name 分片须产生**名称更新事件**（或等价机制），不得静默丢弃」。
- 选**新增事件**而非「复用 `ToolCallStart` 再发一次」：后者会把
  `ToolCallStart → ToolCallArgsDelta* → ToolCallEnd` 的既有帧语义变成「开始两次」，
  等于**改协议语义**；
- 契约文件 `lib/ai/llm_client.dart` 已按仓内既有做法**版本化**：
  文件头加【契约版本沿革】（15-21 行）、事件类加【契约版本 C-3 2026-11-25-1】（156-177 行）、
  `LlmClient.chat` 的事件序列注释同步（288-293 行）。
  **既有事件语义与字段一个未改**（`ToolCallStart` / `ToolCallArgsDelta` / `ToolCallEnd` 原样）；
  `ToolCallName` **只在名字后到时出现**，正常路径不出现。
- ⚠️ **需主理人补登**：`docs/android/architecture/development-plan.md` §3 C-3 的事件集与
  §6 版本表尚未记 C-3 **2026-11-25-1** —— **该文档不在本席可写范围**（简报禁改其它 docs）。

---

## 三、改动文件清单（行号级；**全部未提交**）

> 本席**不 git commit**（简报 §一），提交由主理人执行。
> **未碰**：`lib/storage/**`、`lib/settings/**`、`lib/data_center/**`、`lib/agent/tools/**`、
> `lib/core_logic/**`、`test/agent/agent_loop_test.dart`、`test/agent/kit_*`、
> `test/settings/**`、`test/data_center/**`、`android/`、`pubspec.*`、`miniprogram/`、原型、其它 docs。

### 3.1 `cc_helper_app/lib/ai/dio_llm_client.dart`（**改**）

| 位置 | 内容 |
| --- | --- |
| 23-38 | 文件头【tool_calls 口径】补 `ToolCallName` 与 **D-B8-01 修复口径**三句话 |
| 288-334 | `_mapFrame` 的 tool_calls 段：**name 按 index 记忆** → `rememberName`；id 记忆 → `remember`；`knownCallId` 统一取用；**带 id 的分片**用**记忆值**构造 `ToolCallStart`；**不带 id 的 name 分片**且该 index 已有 id → 补发 `ToolCallName`（仅在名字**真的变了**时发）；参数增量的 callId 取记忆值 |
| 377-437 | `_ToolCallTracker` 扩成「`index` → `callId` / 累计函数名 / 最近分片 / 已下发名字」四张表；新增 `rememberName`（409，拼接口径：首次→直取；与上片**逐字相同**→判重复忽略；**以累计值为前缀**→判整名后到→覆盖；其余→拼接）与 `markEmittedName`（432，空名不记录→名字后到才算「变了」） |

### 3.2 `cc_helper_app/lib/ai/llm_client.dart`（**改 · 契约扩展**）

| 位置 | 内容 |
| --- | --- |
| 15-21 | 文件头新增【契约版本沿革】（2026-11-22-1 / 2026-11-22-2 / **2026-11-25-1**） |
| 155-177 | 新增 `ToolCallName`（字段 `callId` / `toolId`）+【契约版本 C-3 2026-11-25-1】说明与「既有事件语义未改」声明 |
| 288-293 | `LlmClient.chat` 的事件序列注释：`ToolCallStart → (ToolCallName)* → ToolCallArgsDelta* → ToolCallEnd` |

### 3.3 `cc_helper_app/lib/agent/serial_send_queue.dart`（**改**）

| 位置 | 内容 |
| --- | --- |
| 31-35 | `ToolCallTrace` 帧语义注释补 `ToolCallName` |
| 41-48 | `ToolCallTrace.toolId` 由 `final` 改为**可变**（+ 注释说明为何可变：名称更新事件要按 callId **回填**） |
| 330-343 | `case ToolCallStart`：**首次**建轨迹；**重复**（网关重复下发 id）→ **合并**（不丢已累积参数增量、不把已知名字抹成空） |
| 344-353 | `case ToolCallName`（**新**）：按 callId 取/建轨迹 → **回填 `toolId`** → 出一条 `QueueToolCall` 回执 |

> `ToolCallRequest.toolId`（下游给执行器的那个）**仍是 final**，语义未变；
> `_buildCalls` 未改（读轨迹上的名字）。

### 3.4 新增 / 扩写的测试

| 文件 | 条数 | 覆盖 |
| --- | --- | --- |
| `cc_helper_app/test/ai/dio_llm_client_test.dart` | **+6** | name 与 id 同片（回归）/ id 先到 name 后到（不带 id 的 delta）/ name 先到 id 后到 / name 分片拼接 / 整名重复下发 / id 重复下发 |
| `cc_helper_app/test/agent/serial_send_queue_test.dart` | **+3** | 名称更新事件**回填**后 `_buildCalls` 的 `toolId` 非空 / 回执轨迹即时反映 / 重复 start 不抹名不丢参数 |
| `cc_helper_app/test/agent/tool_call_split_e2e_test.dart`（**新增**） | **+3** | **端到端**：真 SSE 字节流 → dio 客户端 → 队列 → agent loop 收到的 `ToolCallRequest.toolId` 非空、参数完整（id 先到 / name 先到 / id 重复下发） |

---

## 四、测试与静态检查（**实测**）

| 项 | 命令 | 结果 |
| --- | --- | --- |
| **定向**（简报指定 + 本席新增） | `flutter test test/ai/dio_llm_client_test.dart test/ai/sse_parser_test.dart test/agent/serial_send_queue_test.dart test/agent/tool_call_split_e2e_test.dart` | ✅ **36 条全绿**（14 + 8 + 11 + 3） |
| **agent loop**（简报指定） | `flutter test test/agent/agent_loop_test.dart` | ✅ **3 条全绿** |
| **静态检查** | `flutter analyze` | ✅ **No issues found!**（0） |
| **全量回归**（证明「既有 665 不削弱」） | `flutter test` | ✅ **677 条全绿**（基线 **665** + 本席 **12**） |

> 基线口径：开工时 HEAD = `19cceb7`，工作区含 D-B7-02/03 与 kit-b8 / data-b8 的未提交改动；
> kit-b8 席登记的全量基线为 **665** → 本席 +12 → **677**，与实测一致。

---

## 五、变异台账（**4 条 · 逐条红 · 还原 0 残留**）

> 执行器：`/tmp/cc_b8_mut_parser/run_mutations.py`（**临时 · 不入库**）：
> 备份 → 改一处 → 跑定向用例 → 还原 → **sha256 双校验**；每条变异只在本席自己的文件上做。
> 定向集：`test/ai/dio_llm_client_test.dart` + `test/agent/serial_send_queue_test.dart` + `test/agent/tool_call_split_e2e_test.dart`。

| # | 变异 | 改哪 | 期望 | 实测 | 红了哪条 |
| --- | --- | --- | --- | --- | --- |
| **M1** | **name 不按 index 记忆**（每片只取本片名字，不累计） | `dio_llm_client.dart:301` | 红 | **红（4 条）** | 解析器「name 先到、id 后到」「name 分片拼接」「id 重复下发」+ e2e「name 先到、id 后到」 |
| **M2** | **名字后到时不补发名称更新事件**（去掉 `ToolCallName` 分支） | `dio_llm_client.dart:319-327` | 红 | **红（3 条）** | 解析器「id 先到、name 后到」「name 分片拼接」+ e2e「id 先到、name 后到」 |
| **M3** | **队列不回填 `toolId`**（名称更新事件被吞 → 留空名） | `serial_send_queue.dart:350-352` | 红 | **红（3 条）** | 队列「id 先到、name 后到」「回执即时反映」+ e2e「id 先到、name 后到」 |
| **M4** | **队列恢复旧语义**（重复 start 整条替换 → 抹名 + 丢参数增量） | `serial_send_queue.dart:331-340` | 红 | **红（1 条）** | 队列「重复的 start 不抹掉工具名，也不丢已累积的参数增量」 |

**还原校验（0 残留）**：4 条变异逐条还原后 **sha256 与变异前一致 = True**；
还原态定向复跑 **28 条全绿**；`git status` 只含本席预期改动，**无任何变异残留**。

> M1 首轮写成「`rememberName` 直接 `return ''`」→ 触发了**编译期不可达代码**报错，
> 测试文件加载失败而红（红因不是断言）。已改为**行为变异**（每片只取本片名字），
> 红的用例全部是**断言不符**（`Expected: 'kit.lunar'`）——台账以改后的 M1 为准。

---

## 六、影响范围

| 受影响面 | 影响 |
| --- | --- |
| `lib/ai/dio_llm_client.dart` | 解析器：name 记忆 + 名称更新事件；**正常路径输出序列不变**（回归用例钉死：start 数 = 1、无 `ToolCallName`） |
| `lib/ai/llm_client.dart` | **契约扩展**：`LlmEvent` 增 `ToolCallName`（C-3 2026-11-25-1）；既有事件/字段**一个未改** |
| `lib/agent/serial_send_queue.dart` | 名称更新按 callId **回填**；重复 start 由「整条替换」改为「合并」→ **不再丢参数增量** |
| `lib/agent/agent_loop.dart` / `lib/chat/chat_controller.dart` | **零改动**（消费面未变：`ToolCallRequest.toolId` 仍是 final、字段与含义不变） |
| 工具注册表 / kit 业务 / 存储 / 设置 / 数据中心 | **零改动**（D-B7-02/03 与 kit-b8 冻结区未碰） |
| 依赖 | **零新增**（`pubspec.*` 未动） |

---

## 七、未覆盖项与风险（如实登记）

| 项 | 状态 | 说明 |
| --- | --- | --- |
| **设备复验（同一 AVD 重跑 lunar 正常/表外两句）** | **NOT-RUN** | 简报「不碰设备」→ 由主理人 / QA 执行。建议：重建 release → 装包 → 问「What is the lunar date for 2026-11-22?」与「2026-02-30」→ 确认**无「」空名失败卡** |
| **真实网关到底命中哪条分片路径** | **未验** | 无真实 key、离线不可观测。本席按**代码级**同时堵住两条路径（name 后到 / id 重复下发） |
| **name 与 id 落在**不同 `index** 的畸形分片 | **不支持（低概率）** | 映射按 `index`（OpenAI 兼容口径：同一调用的分片共用 index）。若网关把 name 放到别的 index → 仍会落空名。**需设备复验确认网关形态** |
| **名字被拆成两个逐字相同的分片**（如 `"a"`+`"a"`） | **已知启发式边界（低）** | 重复判定用「与上一分片逐字相同 → 判重复」；此极端形态会少拼一个字符。真实函数名不以逐字相同的两片出现 |
| **C-3 契约版本表未登记 2026-11-25-1** | **待主理人补登** | `docs/android/architecture/development-plan.md` §3/§6 不在本席可写范围 |
| **RESULTS.md 登记 D-B8-01** | **待登记** | `docs/testing/cycles/2026-11-25-batch8/RESULTS.md` 属测试/裁决口径，本席不代签 |
| **独立 QA 结论** | **不签** | 本席是实现席；验收由 QA / 裁决席出 |

---

## 八、产物路径

| 产物 | 路径 |
| --- | --- |
| 解析器修复 | `cc_helper_app/lib/ai/dio_llm_client.dart` |
| 契约扩展（`ToolCallName`） | `cc_helper_app/lib/ai/llm_client.dart` |
| 队列回填 / 合并 | `cc_helper_app/lib/agent/serial_send_queue.dart` |
| 解析器用例（+6） | `cc_helper_app/test/ai/dio_llm_client_test.dart` |
| 队列用例（+3） | `cc_helper_app/test/agent/serial_send_queue_test.dart` |
| 端到端用例（+3 · 新增） | `cc_helper_app/test/agent/tool_call_split_e2e_test.dart` |
| 变异执行器（临时 · 不入库） | `/tmp/cc_b8_mut_parser/run_mutations.py` + `/tmp/cc_b8_mut_parser/backup/` |
| 本报告 | `docs/development/handoffs/2026-11-25-batch8/DELIVERY-parser-b8.md` |

---

## 九、回传给主理人

1. **根因成立**，且比缺陷文件多一条同症状路径（队列整条替换轨迹）→ 两条都堵。
2. **契约有扩展**：`LlmEvent` 增 `ToolCallName`（C-3 **2026-11-25-1**）→ 请在
   `docs/android/architecture/development-plan.md` §3/§6 补登版本并通知消费者（本席不碰该文档）。
3. **测试**：全量 **677 绿**（基线 665 + 12）、`flutter analyze` **0**；变异 **4 条逐条红 + 还原 0 残留**。
4. **未做**：设备复验（NOT-RUN）、真实网关分片形态确认（未验）→ 建议由主理人/QA 重建 release 后重走 lunar 两句。
5. **未 git commit**；工作区与 kit-b8 / data-b8 / D-B7 并存，本席**只写上表 6 个文件 + 本报告**。
