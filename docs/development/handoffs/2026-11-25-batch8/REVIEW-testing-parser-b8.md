# REVIEW-testing-parser-b8 · D-B8-01 测试有效性独立审查（只读）

- 审查席：`parser-testing-b8`（通用代理承载；linuxdo 路由认证失败已登记，独立上下文与只读纪律不变）
- 日期：2026-11-25
- 对象：D-B8-01 修复的**新增 12 条用例**、既有测试削弱情况、变异抽验
- 依据：`docs/development/handoffs/2026-11-25-batch8/DISPATCH-parser-b8.md` §二；
  缺陷 `docs/testing/defects/D-B8-01-stream-tool-call-name-split.md`
- 边界：不采信 `DELIVERY-parser-b8.md` 结论；只读实现与测试；只写本报告；
  未跑全量 / `flutter analyze`；未碰设备；未改业务/测试/其它 docs；未 git commit
- 本席未阅读同批 `REVIEW-correct-parser-b8.md`，以保持测试审查的独立判断

---

## 一、结论摘要

**结论：PASS（无阻断项）。** 新增 12 条用例真实存在、断言与缺陷症状直接对应；
台账 M1–M4 加 1 条台账外探针共 **5/5 变异全部被测试抓住（红）**，
每条变异还原后文件 sha256 与变异前**逐字节一致**，冻结 diff sha256 与测试文件 sha256 均匹配。

同时发现 **3 个非阻断覆盖缺口（P3）**，建议下一轮补测，不阻断 D-B8-01 修复验收：

| 编号 | 缺口 | 等级 | 是否阻断 |
| --- | --- | --- | --- |
| F1 | 无多 `index` 隔离用例；把全部 index 折叠为 0 的探针仍全绿 | P3 | 否 |
| F2 | e2e「id 重复下发」把参数放在重复 start **之后**，M4（旧整条替换）单独变异时 e2e 仍绿；靠队列单测兜住 | P3 | 否 |
| F3 | 「重复分片守卫」分支无用例；删除该守卫后定向测试仍全绿（与交付已登记的 a+a 启发式边界相邻） | P3 | 否 |
| F4 | 解析器「id 重复下发」用例断言 `starts.length == 2`，与当前事件粒度耦合；若未来改为去重 start 需同步改测试 | P3 | 否 |

另：交付声称的全量 **665→677** 未由本席复跑（派发禁全量）；静态核对为
`+6 +3 +3 = +12`，且 D-B8-01 相关既有文件**无断言删除、无 skip 新增**，算术自洽。

---

## 二、冻结校验（开始 / 结束各一次）

| 项 | 期望 | 开始实测 | 结束实测 | 结果 |
| --- | --- | --- | --- | --- |
| 3 文件 `git diff` sha256 | `1584df62ed1cd253a367764f8eac3eb098eba102d9f56f0910eb0117136f7685` | 同值 | 同值 | PASS |
| `test/agent/tool_call_split_e2e_test.dart` sha256 | `a4e3c661…` | `a4e3c6618920b834fb8175ac784c225f3e17529bc7cdd132d374ebc21c90c523` | 同值 | PASS |
| `lib/ai/dio_llm_client.dart` 工作区 sha256 | — | `a94440ddc32d194469c2a8ea46d962e7526312ad9bf2e759fc5e6a8a3c758964` | 同值 | PASS |
| `lib/agent/serial_send_queue.dart` 工作区 sha256 | — | `7ffe5e50254dfcbc9decde228ac511792aa17284217b873c74c9b38a3af09e30` | 同值 | PASS |
| `git status --porcelain` 行数 | 审查期间不新增 | 41 | 41 | PASS |

> 工作区另有批 8 其他未提交改动（kit / data / settings / docs 等），按派发属正常；
> 本席只触及上述 3 个实现文件做**临时变异并还原**，未写任何其他文件（本报告除外）。

---

## 三、新增 12 条用例的真实性与断言有效性

### 3.1 数量核对（静态）

| 文件 | HEAD 用例数 | 工作区用例数 | 增量 |
| --- | --- | --- | --- |
| `cc_helper_app/test/ai/dio_llm_client_test.dart` | 8 | 14 | +6 |
| `cc_helper_app/test/agent/serial_send_queue_test.dart` | 8 | 11 | +3 |
| `cc_helper_app/test/agent/tool_call_split_e2e_test.dart`（HEAD 不存在） | 0 | 3 | +3 |
| **合计** | **16** | **28** | **+12** |

与交付声称的 6 + 3 + 3 = 12 一致。12 条用例均在本次定向执行中真实运行并通过
（定向集合共 28 条：14 + 11 + 3，前后两次全绿）。

### 3.2 逐条断言有效性

「变异敏感」列取自本报告 §五/§六 的实测，不是读码推断。

#### A. 解析器（`test/ai/dio_llm_client_test.dart`，+6）

| # | 用例 | 核心断言 | 变异敏感 |
| --- | --- | --- | --- |
| P-1 | name 与 id 同片（回归） | `ToolCallStart` 恰 1 条且 `toolId == 'kit.lunar'`；`ToolCallName` 恰 **0** 条；`ToolCallEnd` 正确 | 无（回归锁；可抓住「正常路径多发名称事件」的回归） |
| P-2 | id 先到、name 后到（name 在不带 id 的分片） | 首个 start 的 `toolId == ''`（如实复现旧症状）；补发恰 1 条 `ToolCallName(call_2, kit.lunar)`；参数增量仍挂 `call_2` | **M2 红**（不补发名称更新） |
| P-3 | name 先到、id 后到 | 后到 id 的 start 直接带 `toolId == 'kit.lunar'`；不产生 `ToolCallName` | **M1 红**（不跨帧记忆 name，实际得到 `''`） |
| P-4 | name 分片拼接 | 恰 1 条 `ToolCallName`，值为完整 `kit.lunar` | **M1 / M2 / P1 均红**（分别得到 `lunar` / 0 条 / `lunar`） |
| P-5 | 整名重复下发 | start 带名；不叠加成 `kit.kit.lunar`；不重复发名称事件 | 可抓住「无条件拼接」（实际输出重复整名时红）；对单独删除重复分片守卫不敏感（见 F3） |
| P-6 | id 重复下发 | 两片 start 均带记忆到的 `kit.lunar`，不交空串 | **M1 红**（第二片得到 `''`）；断言 start 条数 2，见 F4 |

#### B. 队列（`test/agent/serial_send_queue_test.dart`，+3）

| # | 用例 | 核心断言 | 变异敏感 |
| --- | --- | --- | --- |
| Q-1 | id 先到、name 后到 → 最终 `toolId` 非空 | `QueueToolCallsReady.calls.single.toolId == 'kit.lunar'`；`callId` 正确；`args['date']` 正确 | **M3 红**（不回填，`toolId == ''`） |
| Q-2 | 名称更新即时反映到轨迹 | 最后一条 `QueueToolCall.trace.toolId == 'kit.lunar'` | **M3 红**（轨迹仍为空） |
| Q-3 | 重复 start 不抹名、不丢已累积参数 | 最终 `toolId` 保留；`args['date'] == '2026-11-22'`；`rawArgs` 逐字完整 | **M4 红**（旧整条替换后 `args['date'] == null`） |

> Q-1 的 `calls` 来自 `Done` 事件里的 `_buildCalls(traces)`（`serial_send_queue.dart:369`），
> 断言的是执行器真正拿到的 `ToolCallRequest`，不是中间轨迹。

#### C. 端到端（`test/agent/tool_call_split_e2e_test.dart`，+3）

| # | 用例 | 核心断言 | 变异敏感 |
| --- | --- | --- | --- |
| E-1 | id 先到、name 后到 | 交给 `onToolCalls` 的 `calls.length == 1`；`toolId == 'kit.lunar'`；`callId` 正确；`args['date'] == '2026-11-22'` | **M2 / M3 红** |
| E-2 | name 先到、id 后到 | 同上（`toolId` 非空、参数完整） | **M1 红** |
| E-3 | id 重复下发 | `toolId == 'kit.lunar'`；`args['date'] == '2026-11-22'` | 对 M1–M4 **单独**均不敏感（见 F2）；但对「修复前=解析器不记忆 + 队列整条替换」的组合症状会红 |

---

## 四、e2e 是否走真实「解析 → 队列 → `_buildCalls`」

**是真实路径，未用 mock 替换解析器或队列。**

`_runToolRound`（`tool_call_split_e2e_test.dart:73-103`）的实际对象图：

```text
SSE 字节（jsonEncode 的 OpenAI 兼容帧 + [DONE]）
  → Dio（仅 HttpClientAdapter 用 _FakeAdapter 回字节，模拟 HTTP 传输）
  → DioLlmClient.chat()：真实 SSE 解析、真实 _ToolCallTracker
  → SerialSendQueue._runTurn()：真实事件分支、真实 traces
  → Done 分支 _buildCalls(traces)（serial_send_queue.dart:369）
  → onToolCalls(message, request, calls)
  → 用例断言 calls.single.toolId / callId / args
```

- 只替换了 **HTTP 适配器**（避免联网），解析器、事件流、队列、`_buildCalls` 全为生产实现；
- `onToolCalls` 拿到的 `List<ToolCallRequest>` 是 `_buildCalls` 的产物，
  与 `agent_loop`/执行器实际消费的对象一致；
- 若 `_buildCalls` 输出空 `toolId`，E-1/E-2/E-3 的断言必然失败（M3 已实证 E-1 红）。

结论：**不是只测局部**，满足派发 §二.1 的 e2e 要求。

---

## 五、变异台账复验（M1–M4 · 逐条串行）

### 5.1 方法

临时执行器：`/tmp/cc_b8_test_audit/mutate.py`（仓库外，未入库）。
每条流程：内存备份原文 → 断言目标串**恰好出现 1 次** → 写入单点变异 →
`flutter test` 只跑该变异对应的定向文件（每次 1 个进程，串行）→
`finally` 写回原文 → 比对变异前/后 sha256。仓库内无 `.bak/.orig` 残留。

### 5.2 结果总表

| ID | 变异 | 文件 | 变异体 sha256 | 定向结果 | 红几条 | 还原 sha256 一致 |
| --- | --- | --- | --- | --- | --- | --- |
| M1 | name 不跨帧记忆（每片只取本片 name） | `lib/ai/dio_llm_client.dart` | `2d9cf87cca6bd8a1c2ca201d3571844fbf425b9b82e98357d87f276575a2e589` | **红** | 4 | 是（`a94440dd…`） |
| M2 | 名字后到不补发 `ToolCallName` | `lib/ai/dio_llm_client.dart` | `3bece09282e4e5bdd06b8fcf0bf4f7d161f2ea911581a75b1ac8b0b7bb154167` | **红** | 3 | 是（`a94440dd…`） |
| M3 | 队列 `ToolCallName` 不回填 `toolId` | `lib/agent/serial_send_queue.dart` | `e5a22d5ef174029ba8b9a07fa45c6a3b8b9ed9fcabf596ccd26b9783323e4245` | **红** | 3 | 是（`7ffe5e50…`） |
| M4 | 队列恢复旧语义：重复 start 整条替换 | `lib/agent/serial_send_queue.dart` | `afe671ef726335e3f622cb729f1509fdce238cd7a39bc64fcdafa564274c92cf` | **红** | 1 | 是（`7ffe5e50…`） |

**M1–M4 全部被抓住，无「删实现仍绿」。** 红的成因均为断言不符，不是编译失败：

- M1 失败 4 条：解析器 P-3（`Expected 'kit.lunar', Actual ''`）、P-4（`Actual 'lunar'`）、
  P-6（第二片 `Actual ''`）+ e2e E-2（`Actual ''`）。
- M2 失败 3 条：解析器 P-2（`ToolCallName` 数量 `Expected 1, Actual 0`）、
  P-4（同上）+ e2e E-1（`toolId` 空）。
- M3 失败 3 条：队列 Q-1（`Actual ''`）、Q-2（`Actual ''`）+ e2e E-1（`toolId` 空）。
- M4 失败 1 条：队列 Q-3（`args['date']` 为 `null`，`rawArgs` 残缺）。
- 与交付台账逐条吻合（M1 4 / M2 3 / M3 3 / M4 1），未见夸大。

### 5.3 还原 0 残留

- 每条变异执行后，目标文件 sha256 均回到变异前值（上表最后一列）；
- 4 条全部结束后再核冻结：
  `git diff -- … | shasum -a 256` = `1584df62…`；新测试 sha256 = `a4e3c661…`；
- `git status --porcelain` 仍为 41 行，与审查开始时一致；仓库内无变异临时文件；
- 还原后定向 28 条复跑 **All tests passed**。

---

## 六、台账外探针（3 条）

| ID | 探针 | 变异体 sha256 | 结果 | 说明 |
| --- | --- | --- | --- | --- |
| P1 | **name 多次分片只保留最后一段**（不做 `current + fragment`） | `1dbb67f4d83dbda55a2dbde843915fa8082f2e8fa22ef19d8eb44cc92dbd5697` | **红 1 条** | 解析器 P-4 得到 `lunar`（期望 `kit.lunar`）；满足派发「≥1 条台账外探针」 |
| P2 | 把 `rememberName` 的所有 `index` 折叠为 0（多 index 隔离失效） | `4b614251a2e8025ed2461b77fc1fdd9e667c3533e8e729eb6a7672b16017ac23` | **全绿（14/14）** | 证明**没有任何用例覆盖多 index 隔离**（F1） |
| P3 | 删除「与上一分片逐字相同 → 判重复」守卫 | `251351eaf5d78ade64c5a555f6bb5e04c02fc4f0092a38acc2bf8e2fdcda93b4` | **全绿（14/14）** | 证明该守卫分支无用例覆盖（F3；整名重复被「前缀覆盖」分支兜住，守卫只在「重复的部分分片」生效） |

P2/P3 的还原 sha256 均为 `a94440dd…`，与变异前一致。
这两条探针不是要求必须变红，而是用于量化覆盖缺口；结果是**全绿**，故按 P3 记录。

---

## 七、既有测试是否被削弱 / 665→677

### 7.1 D-B8-01 相关文件

- `test/ai/dio_llm_client_test.dart`：diff **纯新增**（+271 行），HEAD 8 条 → 14 条；
  无删除行、无 `skip`、无 timeout 放宽。
- `test/agent/serial_send_queue_test.dart`：diff **纯新增**（+85 行），HEAD 8 条 → 11 条；
  无删除行、无 `skip`。
- `test/agent/tool_call_split_e2e_test.dart`：HEAD 不存在，新增 3 条。
- 三个文件合计 **+12**；原有用例的断言与运行条件未见任何削弱。

### 7.2 工作区其他测试改动（不属 D-B8-01）

全仓测试 diff 中仅有的删除行集中在批 8 kit 注册面：

- `test/agent/agent_loop_test.dart`：`schemas.length 35 → 37`，并新增
  `kit.lunar` / `kit.kinship` 投影断言；
- `test/agent/kit_tools_test.dart`：原「kinship / lunar 不注册」的断言按批 8
  工具注册变更同步改写；
- `test/agent/tool_registry_test.dart`：kit 工具族数量断言同步。

这些是 kit-b8 的**行为变更同步**，不是 D-B8-01 修复导致的测试弱化，也不在本席审查面内；
仅登记以免与「削弱」混淆。

### 7.3 665→677

- 静态算术：`16（HEAD 三文件） + 12 = 28`，与工作区 28 条一致；
- **本席未复跑全量**（派发明确禁全量，归主理人），因此「677 全绿」不由本报告背书；
- 可独立背书的是：**D-B8-01 的 12 条新增用例真实运行且全绿，相关既有用例未被削弱**。

---

## 八、发现与建议（均 P3，非阻断）

### F1（P3）缺多 `index` 并发隔离用例

- 证据：P2 把 `_names` 的 index 全部折叠为 0，解析器 14 条测试仍全绿。
- 影响：若两个工具调用在同一轮内以 index 0 / 1 并发分片到达，名字串到另一调用上时，
  现有 12 条用例无法发现。设备实证症状是单调用空名，故不影响本缺陷的复现与验收。
- 建议：补 1 条解析器用例——index 0 与 index 1 的 name/id 交替到达，
  断言各自的 `ToolCallStart.toolId` / `ToolCallName.callId` 互不污染；同轮两个调用
  也可在 e2e 中再钉一次。

### F2（P3）e2e「id 重复下发」对 M4 单独变异不敏感

- 证据：E-3 的首片带 name，重复 start 之后才送参数；M4 整条替换后名字仍由解析器记忆值补齐，
  参数也在替换之后才累积，故 E-3 保持绿。M4 仅被队列 Q-3 抓住。
- 影响：M4 是代码复核发现的第二条路径，e2e 层没有真正覆盖「参数已累积一半时重复 start」的
  网关形态；若未来 Q-3 被误删，e2e 不会兜底。
- 建议：把 E-3 的参数拆成两段，**在重复 start 之前先送一段**（如 `{"date":`），
  重复 start 后再送 `"2026-11-22"}`，并断言最终 `rawArgs` 与 `args` 完整。
  这样 M4 在 e2e 层也会红。

### F3（P3）重复分片守卫分支无用例

- 证据：删除 `if (fragment == lastFragment) return current;` 后 14 条解析器测试仍全绿。
- 原因：整名重复会被「新分片以累计值为前缀 → 覆盖」分支吸收；只有
  「重复的部分分片」（如 `kit.` + `lun` + `lun`）才真正走守卫。
- 影响：低。交付 §七已登记「a+a 逐字相同分片会少拼一个字符」的启发式边界；
  真实函数名通常不会重复下发同一部分分片。
- 建议：若不打算支持该形态，在测试或契约注释中显式登记为已知边界即可；
  若要支持，补 1 条「重复部分分片不重复拼接」用例。非阻断。

### F4（P3）解析器重复 id 用例与事件粒度耦合

- 证据：P-6 断言 `starts.length == 2`。当前契约确实是「每个带 id 的分片都产 start」，
  但若后续把重复 start 在解析器层去重，该用例会误红。
- 建议：若事件粒度是契约的一部分，在断言旁写明；否则可改为
  「所有 start 的 toolId 均非空且等于记忆名」，不锁条数。非阻断。

### 其他观察（非缺陷）

- P-1「name+id 同片」对 M1–M4 均绿是**预期**：它是正常路径回归锁，
  用于防止修复引入额外的 `ToolCallName` 或多发 start，不应要求它对缺陷变异敏感。
- 新增 12 条用例并非每条都对每个变异敏感，但**集合层面**覆盖了：
  三种到达顺序、重复 id、name 分片拼接、整名重复、参数不丢、解析→队列→`_buildCalls` 全链路；
  5 条变异全部至少被 1 条用例抓住，满足交付门对测试有效性的要求。

---

## 九、执行范围与资源

- 定向 `flutter test` 共 **11 次进程**，全部串行、每次仅指定本审查相关文件：
  基线 1 次（3 文件，28 条全绿）→ M1/M2/M3/M4 各 1 次 → P1 1 次 →
  P2/P3 各 2 次（首轮含输出、复跑取头部证据）→ 还原后复跑 1 次（28 条全绿）。
- 未运行 `flutter test` 全量、未运行 `flutter analyze`、未启动任何服务/Docker、未碰设备/AVD。
- 变异仅改 3 个冻结实现文件的工作区副本，全部在 `finally` 还原；仓库内无临时文件。
- 临时脚本：`/tmp/cc_b8_test_audit/mutate.py`（仓库外；任务结束后可删）。
- 本席只新增本报告文件，未改其他业务/测试/docs，未 git commit。

---

## 十、交付门建议

1. **D-B8-01 修复的测试有效性可判 PASS**：12 条用例真实、断言有效，
   台账 4 条 + 台账外探针 1 条全部红，还原 0 残留，冻结校验一致。
2. **不阻断设备复验**：建议主理人按交付 §七重建 release，重跑 lunar 正常/表外两句；
   本席未碰设备，设备侧结论不在本报告范围。
3. **下一轮补测（非阻断）**：优先 F1（多 index）与 F2（e2e 覆盖 M4 的参数交错），
   两者都能各用 1 条用例低成本补齐；F3/F4 可随契约注释一并处理。
4. **全量 665→677 的最终背书**仍归主理人复跑；本席只背书静态 +12 与定向 28 条绿。

---

## 附录 · 关键原始证据摘录

### A. 基线（修复态，还原后复跑同）

```text
flutter test test/ai/dio_llm_client_test.dart \
            test/agent/serial_send_queue_test.dart \
            test/agent/tool_call_split_e2e_test.dart
00:00 +28: All tests passed!
```

### B. M1（不记忆 name）

```text
mutant_sha256=2d9cf87cca6bd8a1c2ca201d3571844fbf425b9b82e98357d87f276575a2e589
flutter_test_rc=1
failure_marker_count=4
Expected: 'kit.lunar'
  Actual: ''
after_restore_sha256=a94440ddc32d194469c2a8ea46d962e7526312ad9bf2e759fc5e6a8a3c758964
restore_identical=True
```

### C. M2（不补发名称）

```text
mutant_sha256=3bece09282e4e5bdd06b8fcf0bf4f7d161f2ea911581a75b1ac8b0b7bb154167
failure_marker_count=3
Expected: <1>
  Actual: <0>
restore_identical=True
```

### D. M3（队列不回填）

```text
mutant_sha256=e5a22d5ef174029ba8b9a07fa45c6a3b8b9ed9fcabf596ccd26b9783323e4245
failure_marker_count=3
Expected: 'kit.lunar'
  Actual: ''
restore_identical=True
```

### E. M4（旧整条替换）

```text
mutant_sha256=afe671ef726335e3f622cb729f1509fdce238cd7a39bc64fcdafa564274c92cf
failure_marker_count=1
Expected: '2026-11-22'
  Actual: <null>
restore_identical=True
```

### F. 台账外探针 P1（分片只保留最后一段）

```text
mutant_sha256=1dbb67f4d83dbda55a2dbde843915fa8082f2e8fa22ef19d8eb44cc92dbd5697
failure_marker_count=1
Expected: 'kit.lunar'
  Actual: 'lunar'
restore_identical=True
```

### G. 覆盖缺口探针 P2 / P3（均全绿）

```text
P2 collapse indices: mutant_sha256=4b614251a2e8025ed2461b77fc1fdd9e667c3533e8e729eb6a7672b16017ac23
  flutter_test_rc=0  (+14 All tests passed)  restore_identical=True
P3 drop duplicate guard: mutant_sha256=251351eaf5d78ade64c5a555f6bb5e04c02fc4f0092a38acc2bf8e2fdcda93b4
  flutter_test_rc=0  (+14 All tests passed)  restore_identical=True
```

### H. 结束冻结

```text
git diff -- lib/ai/dio_llm_client.dart lib/ai/llm_client.dart lib/agent/serial_send_queue.dart | shasum -a 256
1584df62ed1cd253a367764f8eac3eb098eba102d9f56f0910eb0117136f7685
shasum -a 256 test/agent/tool_call_split_e2e_test.dart
a4e3c6618920b834fb8175ac784c225f3e17529bc7cdd132d374ebc21c90c523
git status --porcelain | wc -l
41
```
