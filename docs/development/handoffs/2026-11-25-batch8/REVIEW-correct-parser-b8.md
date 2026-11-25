# REVIEW-correct-parser-b8 · D-B8-01 修复正确性复核（独立席）

- 审查席：parser-correct-b8（只读、独立上下文；未采信 `DELIVERY-parser-b8.md` 结论）
- 日期：2026-11-25
- 对象：`cc_helper_app/lib/ai/dio_llm_client.dart`、`lib/ai/llm_client.dart`、
  `lib/agent/serial_send_queue.dart` 的 diff，及新增 12 条用例
- **结论：通过（PASS），无阻断。** 分级计数：阻断 0 / P2 0 / P3 4 / 需补证 3。

---

## 0. 冻结校验（开始 / 结束各一次）

| 时点 | 命令 | 结果 |
|---|---|---|
| 审查开始 | `git diff -- <3 files> \| shasum -a 256` | `1584df62…f7685` ✅ 与派发一致 |
| 审查结束（写报告前） | 同上 | `1584df62…f7685` ✅ |
| 新测试 | `shasum -a 256 test/agent/tool_call_split_e2e_test.dart` | `a4e3c6618920b834…c90c523` ✅ 前缀 `a4e3c661` 一致 |

- **过程异常采样（已排除）**：审查中一次采样得 `4b249205…`，随后连续 3 次复核均回到
  `1584df62…`；三文件 mtime 为 06:04:54 / 06:05:08，呈外部写入后还原的形态。
  判定为**并席（测试有效性席）变异抽验的备份→变异→还原窗口**，非修复内容变更。
- 为保证测试证据对应冻结内容，定向测试在 **BEFORE/AFTER 双哈希夹持**下重跑，
  两次均为 `1584df62…`（见 §6）。
- 工作区：`HEAD=19cceb7`（2026-11-24），无 staged、无新提交；批 8 其他席改动属正常。

---

## 1. 根因复核

### 1.1 旧路径「name 在不带 id 的分片」→ 工具名必空：成立

旧实现（`git show HEAD:cc_helper_app/lib/ai/dio_llm_client.dart`，原 275-292 行）：
- 仅当 `callId is String && callId.isNotEmpty` 时取 `name` 并发 `ToolCallStart`；
- **不带 id 的 name 分片既不产生事件，也不记入 tracker**；
- 因此 id 分片（无 name）先到 → `ToolCallStart(toolId: '')`；name 后到 → 静默丢弃，
  队列 `traces[callId].toolId` 永远为空 → `tool_executor.dart:82-90` 按未知工具失败，
  失败卡把空名插进「」——与设备实证一致。

### 1.2 实现席声称的第二条路径（重复 id 整条替换）：真实

- 旧解析器对**每一个带 id 的 delta** 都发 `ToolCallStart`（上引旧代码）；
- 旧队列收到 `ToolCallStart` 时执行 `traces[callId] = ToolCallTrace(...)` **整条替换**；
- 若网关在首片给 name、后续分片重复 id（不带 name），后续 start 会把
  `toolId` 抹成 `''`、把已累积的 `argsDelta` 清空 → **即使 name 与 id 同片首达也会空名**。
- 修复后的合并语义（`serial_send_queue.dart:330-343`）：存在即复用同一 trace，
  `toolId` 仅在非空时更新，`argsDelta` / `ended` 原样保留 → 该路径被堵住。
- 新增队列用例「重复的 start 不抹掉工具名，也不丢已累积的参数增量」
  （`test/agent/serial_send_queue_test.dart:220-258`）可捕获旧语义。

### 1.3 两条路径是否同时堵住：成立

- 路径 1：解析器按 index 记忆 + 名称更新事件 + 队列回填（§2、§3）；
- 路径 2：队列 start 合并（§3）；
- e2e 用例同时覆盖「id 先到 name 后到」与「id 重复下发」，断言
  `ToolCallRequest.toolId == 'kit.lunar'` 且参数完整。

---

## 2. 解析器（`dio_llm_client.dart`）

- **按 index 记忆 name**：`_ToolCallTracker` 新增 `_names` / `_lastNameFragments` /
  `_emittedNames` 三张表，与 `_callIds` 一样全部按 index 键控（377-437）→
  多 tool_calls 的 index 隔离在结构上成立。
- **空 name 分片不污染**：`rememberName` 对非 String / 空串直接返回已累计值（410），
  不会把已有名字覆盖成空。
- **带 id 分片缺 name → 用记忆值**：`rememberName` 在分支前调用（301），
  `ToolCallStart` 使用累计名（308-316），正常调用不再交空串。
- **name 后到补发事件**：不带 id 且已知 callId 时，仅当名字相对上次下发有变化才发
  `ToolCallName`（317-327 + `markEmittedName` 429-437）；空名不记录、不补发。
- **name 先到 id 后到**：name 先存，id 到达时 `ToolCallStart` 直接带记忆名；
  该顺序有用例（`dio_llm_client_test.dart`「name 先到、id 后到 → start 直接带上记忆到的名字」）。
- **name 分片拼接**：续传拼接；累计式（`k`→`ki`→`kit`…）走 `startsWith` 覆盖亦可；
  整名重复下发按「与上一分片相同」忽略，不会叠成 `kit.kit.lunar`（409-427 + 对应用例）。
- **既有 name+id 同片路径不变**：仍只发 1 个 `ToolCallStart` 且带名，
  **不产生** `ToolCallName`（用例「name 与 id 同片（回归）」显式断言为 0）。
- **顺序保证**：`_mapFrame` 先处理 tool_calls 再处理 `finish_reason`（339-344），
  名称分片与结束帧同片时也不会在 End 之后才补名。

### 解析器残余风险（P3，非阻断）

- `rememberName` 的启发式（409-427）对「非单调回发较短旧前缀」会拼出垃圾名：
  例：先 `kit.lunar`，再回发 `kit.` → `kit.lunarkit.`（旧前缀不是当前值前缀 →
  走拼接）。对点分工具 id 风险低，但无用例（需补证）。
- 「与上一分片逐字相同即忽略」会把合法的重复块续传吞掉（如名字 `aa` 被拆成 `a`+`a`）。
  对现有工具 id 形态风险极低。

---

## 3. 队列与 `_buildCalls`（`serial_send_queue.dart`）

- `ToolCallName` 回填仅写非空名（344-353）；`ToolCallTrace.toolId` 改为可变（48），
  `copy()` 正常携带（57-59）。解析器在 `knownCallId != null` 时才发该事件，
  即 **Start 必先于 Name**；队列用 `putIfAbsent` 兜底建轨迹属防御性写法，
  与派发「仅当轨迹存在」措辞略有出入，但不改变修复路径的行为（P3 记录）。
- 重复 `ToolCallStart` 合并：不抹名、不清 `argsDelta`、不改 `ended`（330-343）；
  与旧「整条替换」相比是必要修复，且未改变首次 start 的创建语义。
- `_buildCalls`（404-431）：按 trace 输出 `callId` / `toolId` / 解析后 args；
  修复路径下 `toolId` 非空已由 e2e 与队列用例断言（`toolId == 'kit.lunar'`，
  `args['date']` 完整）。
- **P3：`_buildCalls` 本身不校验/不过滤空 `toolId`**。不变量依赖解析器：
  - 残留路径：若网关在 id 之前就下发 arguments，`dio_llm_client.dart:331`
    以 `knownCallId ?? ''` 发 `ToolCallArgsDelta(callId: '')`，队列建出 key `''`
    的轨迹（`toolId: ''`），Done 时 `_buildCalls` 会多产出一个空名调用 →
    仍会出现同款空名失败卡。旧代码同款（`?? ''`），**非本次回归**，
    也不属于缺陷文件要求的两/三种分片序；但新用例未覆盖（需补证）。
- **P3（既有，非本次引入）**：`lastCallId` 取最大 index（396-400），
  `finish_reason` 只对最后一个调用发 `ToolCallEnd`（339-344）→ 多调用时其余 trace
  不会 `ended`。`ended` 在 lib 内只被赋值/拷贝、无读取方，
  `_buildCalls` 也不按 `ended` 过滤 → 当前无功能影响；多 index 名称隔离本身正确，
  但**新增用例全部只用 index 0**（`grep "'index': 1"` 为 0），无专门多 index 用例（需补证）。
- `QueueToolCall` 因名称更新会多发回执，但 `chat_controller.dart:609-612`
  对该事件是 no-op → 不会产生重复卡片。

---

## 4. 契约（`llm_client.dart`）

- 仅新增一个 `sealed LlmEvent` 子类 `ToolCallName`（152-175）：两个 `final` 字段、
  `const` 构造；**既有事件字段与语义未改**，事件序列文档与版本沿革同步（16-19、285-293）。
- 消费者穷尽性：全库对 `LlmEvent` 的 `switch` 只有 `SerialSendQueue._runTurn`
  （`serial_send_queue.dart:326-376`），已补 `case ToolCallName`；
  对 `llm.chat` 的唯一消费点也是该处（322）。测试与 mocks 只用 `whereType`/脚本灌事件，
  无遗漏分支。
- `dio_llm_client.dart` 未新增 import/依赖；`pubspec.yaml` 未改。
- **P3 文档陈旧**：`dio_llm_client.dart:8` 仍写「冻结契约……**不改**」，
  与本次新增事件矛盾（仅注释问题）。

---

## 5. 禁改面

- 修复面恰好为派发指定的 3 个文件；`git diff` 冻结哈希吻合（§0）。
- `data_center` / `settings` / `storage` 的在途 diff 仅含 **D-B7** 标记与逻辑，
  不含 D-B8-01 / tool_call / LLM 事件相关改动 → 非本修复从属改动。
- kit 业务、`android/`、`pubspec` 未见本修复痕迹（pubspec / android 无改动）。
- 无 `git commit`（HEAD 仍为 2026-11-24 的 `19cceb7`），无 staged 内容。

---

## 6. 定向测试执行（只读范围）

执行（单进程，未跑全量/analyze）：

```
flutter test test/ai/dio_llm_client_test.dart test/agent/tool_call_split_e2e_test.dart
→ All tests passed! (+17)
```

- 17 = `dio_llm_client_test.dart` 14（含新增 6）+ `tool_call_split_e2e_test.dart` 3
  （第二次重跑在 BEFORE/AFTER 冻结哈希夹持下完成，均 `1584df62…`）。
- 新增 12 条分布：解析器 6（`dio_llm_client_test.dart:206-458`）、
  队列 3（`serial_send_queue_test.dart:184-259`）、e2e 3（`tool_call_split_e2e_test.dart:106-207`）。
- e2e 走的是**真实链路**：SSE 字节流 → `DioLlmClient` → `SerialSendQueue` →
  `Done` 时 `_buildCalls` → `onToolCalls` 的 `List<ToolCallRequest>`，
  断言 `toolId` / `callId` / `args`，非局部单测。
- 未执行：`test/agent/serial_send_queue_test.dart`（不在本次允许命令内，已读源码核对）、
  全量套件与 `flutter analyze`（归主理人）。

---

## 7. 分级汇总

| 级别 | 数量 | 条目 |
|---|---|---|
| 阻断 | 0 | — |
| P2 | 0 | — |
| P3 | 4 | ①`_buildCalls` 无空 toolId 兜底；②`rememberName` 非单调回发/重复块启发式；③`ToolCallName` 用 `putIfAbsent` 与派发措辞有出入；④`dio_llm_client.dart:8` 陈旧「契约不改」注释（另含既有 `ToolCallEnd` 仅末 index 的说明） |
| 需补证 | 3 | ①多 index（index 1+）无专门用例；②空 name 分片 / 非 String 污染无显式用例；③args-before-id 残留空 `callId` 轨迹无用例 |

**正确性判定：通过。** D-B8-01 的两条根因路径均被代码级堵住，既有同片路径语义不变，
契约最小侵入且消费者无遗漏，禁改面干净，定向用例可复现绿灯。

**仍待主理人收口（不属本席）：** 按缺陷文件「复核」要求重建 release，
在同一 AVD 重跑 lunar 正常/表外两句，确认无空名失败卡；并处理 §7 的需补证项。
