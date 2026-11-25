# 批 8 · AC 全量去向矩阵（92 条唯一分母）

- cycle：`2026-11-25-batch8` · 席位：`fused-android-qa` · 实例任务名：**qa-b8-plan**（Phase 1 设计与台账）+ **qa-b8-phase2**（Phase 2 实测判定回填，2026-11-25）+ **qa-b8-phase3**（Phase 3 补测轮重判，2026-11-25；绑定 `RESULTS.md` §一-R 与 `evidence/retest-*`，最终构建 B-修4 `0a48a8d6…`）。
- 输入基线：`19cceb7`（批 7 收口 `12a6591` 之后的恢复指针提交；代码基线同 `12a6591`）。
- 权威分母：`CHAT-AC-01~34` + `TOOL-AC-01~25` + `AUX-AC-01~18` + `PRO-AC-01~15` = **92**。
- 口径：本文件登记“去向 + 判定”，不写执行事实。`本轮实测-PASS/部分/FAIL` 指批 8 设备走查实际执行且有证据；`未执行-NOT-RUN` 指计划内但未执行；`有效历史证据采信` 指版本/影响面已核、证据能指回具体 RESULTS/TC 或测试文件+用例名；`待验-NOT-VERIFIED` 指证据不足或只完成部分维度；`待验-BLOCKED` 指真机/麦克风等当前环境不可达，**不判 N/A**。Phase 2 判定保留在「批 8 去向」列（历史值），**Phase 3 判定列（qa-b8-phase3 · 补测轮）为当前终态**：有补测证据的 NOT-RUN 改判 PASS/部分并注明证据名，无变化写「维持 Phase 2 判定」；Phase 3 不回退原 PASS/部分/采信（补测轮未发现矛盾）。
- 旧小程序周期文档（`docs/testing/L3真机验收清单.md`、`test-plan.md`、`test-cases.md`、`coverage.md`、`acceptance-report.md`）**不进入本分母**。

## 0. 路径缩写

| 缩写 | 实际文件 |
| --- | --- |
| `REQ-CHAT` | `docs/android/requirements/agent-chat.md` |
| `REQ-TOOL` | `docs/android/requirements/agent-tools.md` |
| `REQ-AUX` | `docs/android/requirements/aux-ui.md` |
| `REQ-PRO` | `docs/android/requirements/proactive.md` |
| `B1-HANDOFF` | `docs/development/handoffs/2026-11-22-batch1/README.md` |
| `B2-HANDOFF` | `docs/development/handoffs/2026-11-22-batch2/README.md` |
| `B3-CYCLE` | `docs/testing/cycles/2026-11-22-batch3/README.md` |
| `B4-CYCLE` | `docs/testing/cycles/2026-11-23-batch4/README.md` |
| `B5-RESULTS` | `docs/testing/cycles/2026-11-23-batch5/RESULTS.md` |
| `B5-PLAN` | `docs/testing/cycles/2026-11-23-batch5/TEST-PLAN.md` |
| `B6-RESULTS` | `docs/testing/cycles/2026-11-23-batch6/RESULTS.md` |
| `B6-PLAN` | `docs/testing/cycles/2026-11-23-batch6/TEST-PLAN.md` |
| `B7-RESULTS` | `docs/testing/cycles/2026-11-24-batch7/RESULTS.md` |
| `B7-PLAN` | `docs/testing/cycles/2026-11-24-batch7/TEST-PLAN.md` |
| `AF2` | `docs/testing/cycles/2026-11-22-af2/README.md` |
| `DECISIONS` | `docs/android/history/decisions.md` |
| `WC` | `docs/android/WORKING-CONTEXT.md` |
| `RDM` | 本周期 `REAL-DEVICE-MATRIX.md`（NR-Dxx） |

测试文件路径均相对 `cc_helper_app/`；冒号后为当前文件行号。607 绿基线依据：`WC:18`、`docs/development/handoffs/2026-11-24-batch7/README.md:17`（批 7 收口门禁：607 测试绿 / analyze 0 / 守卫双绿）。

## 1. 统计（Phase 3 · 92 = 67 PASS + 3 部分 + 0 FAIL + 0 NOT-RUN + 13 采信 + 1 NOT-VERIFIED + 8 BLOCKED；**2026-11-26 用户裁定后：92 = 68 PASS + 2 部分 + 0 FAIL + 0 NOT-RUN + 13 采信 + 1 NOT-VERIFIED + 8 BLOCKED**——TOOL-AC-06 随 G-16 裁决 + AD-017 由部分转 PASS，其余不变；分域加总相应 +1 PASS/-1 部分（TOOL：4→5 PASS、18→17? 见行级），分母 92 不变）

> Phase 2（`qa-b8-phase2`，2026-11-25）按 `RESULTS.md` §一 + `evidence/` 实测回填：31 PASS / 3 部分 / 0 FAIL / 36 NOT-RUN / 13 采信 / 1 NV / 8 BLOCKED（历史值，见变更记录 2026-11-25-2）。**Phase 3（`qa-b8-phase3`，2026-11-25）按补测轮（`RESULTS.md` §一-R；B-补 `b619d118…` 重装 → B-修3 `b4ec41ee…` → 最终 B-修4 `0a48a8d6…`）重判**：原 36 条 NOT-RUN 全部有补测证据，改判 33 PASS + 3 部分；原 3 条部分（CHAT-18/AUX-08/PRO-08）缺口由补测轮闭合升 PASS；**分母 92 不变；原 PASS/采信无一回退（补测轮未发现矛盾）**。

| 域 | 条数 | 本轮实测-PASS | 本轮实测-部分(缺项) | 本轮实测-FAIL(缺陷) | 未执行-NOT-RUN | 有效历史证据采信 | 待验-NOT-VERIFIED | 待验-BLOCKED |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| CHAT | 34 | 23 | 0 | 0 | 0 | 3 | 0 | 8 |
| TOOL | 25 | 18 | 3 | 0 | 0 | 4 | 0 | 0 |
| AUX | 18 | 18 | 0 | 0 | 0 | 0 | 0 | 0 |
| PRO | 15 | 8 | 0 | 0 | 0 | 6 | 1 | 0 |
| **合计** | **92** | **67** | **3** | **0** | **0** | **13** | **1** | **8** |

- 校验（Phase 3 逐域闭合）：CHAT 23+3+8=34；TOOL 18+3+4=25；AUX 18=18；PRO 8+6+1=15；合计 67+3+0+0+13+1+8=**92**。
- 校验（2026-11-26 用户裁定后）：TOOL 19+2+4=25（TOOL-AC-06 部分→PASS）；合计 **68**+2+0+0+13+1+8=**92**。
- Phase 3 部分明细（2026-11-26 用户裁定后）：TOOL-AC-01（多候选列举未取证，下批首项）、TOOL-AC-22（对话清账确认成功路径未执行，下批首项）。~~TOOL-AC-06~~ 已随 G-16 裁决 + AD-017 转 PASS（部分 3→2，PASS 67→68）。
- `有据不适用 = 0`：92 条均在本期适用；真机/麦克风专属能力按 `BLOCKED` 或 `NOT-VERIFIED` 登记，**不用 N/A 冲抵**。
- `待验-BLOCKED` 8 条仍全部来自语音麦克风通道（批 5 宿主声音→AVD 通道被 macOS TCC 封死，`B5-RESULTS:51-67`；RDM `NR-D1`~`NR-D3`）；`待验-NOT-VERIFIED` 1 条为 PRO-AC-11（完整 7 天观察）。
- Phase 2 历史注（保留）：原 36 条 NOT-RUN 的根因是 Wave2-B/C 的 12 个 TC 未执行（204/205/206/207/208A/208B/209/210/212B/215/216/220）外加 TC-B8-211④ 未执行；Phase 3 补测轮全部执行（`RESULTS.md` §一-R），该覆盖缺口（G-15）关闭，逐 TC 见 `RESULTS.md §7.9`。

---

## 2. CHAT 域（34 条）

| AC | 一句话判据（需求出处） | 验证手段 | 批 0~7 已验证据（文件+行/TC） | 批 8 去向 | Phase 3 判定（qa-b8-phase3 · 补测轮） | 采信依据（版本/影响面） | 风险与备注 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| CHAT-AC-01 | 全新安装未配 key 冷启动 → 直进对话主界面；可见密钥配置引导+去设置入口+「本地规则模式」标识；无白屏/崩溃（`REQ-CHAT:133` §7） | 自动化 + 设备 | 自动化：`test/chat/chat_widget_test.dart:108`、`test/app_smoke_test.dart:21`、`test/ai/connectivity_test.dart:20`；设备：`B1-HANDOFF:16-22`（`01-nokey-cold-start.png`）、`B5-RESULTS:12` TC-B5-101、`B6-RESULTS:39` TC-B6-101R | **本轮实测-PASS · TC-B8-201** | 维持 Phase 2 判定 | 批 7 改 `lib/chat/chat_page.dart`（顶栏溢出菜单）触及首屏外壳；新构建首进必须重验 | 同 TC 覆盖 AUX-AC-11/12/15、PRO-AC-15；真机 ROM 无关 |
| CHAT-AC-02 | 已配 key、有历史冷启动 → 进对话并自动定位最新；上滚可加载更早历史（`REQ-CHAT:134` §7；§2.1） | 自动化 + 设备 | 自动化：`test/chat/chat_cold_start_test.dart:74`、`:113`、`test/chat/chat_widget_test.dart:273`；设备：`B3-CYCLE:18` 项 1（G-02，证据 `01`） | **本轮实测-PASS · TC-B8-202（冷启动定位最新）** | 维持 Phase 2 判定 | `chat_page.dart` 批 6/7 均有改动（通知落点/溢出菜单）；批 3 设备证据早于这两次改动 | 造 15+ 条历史后 force-stop 冷启动；上滚分页到底提示 |
| CHAT-AC-03 | 输入纯空白后发送 → 不可发送，无空消息入流（`REQ-CHAT:135` §7；§2.2） | 自动化 + 设备 | 自动化：`test/chat/chat_widget_test.dart:126`、`test/chat/composer_rules_test.dart:26`；设备：`B1-HANDOFF:38-46` D-02（元素树 `EditText text=""` + 发送钮 disabled；无截图，G-06 证据缺口） | **本轮实测-PASS · TC-B8-203①** | 维持 Phase 2 判定 | `chat_composer.dart`/`composer_rules.dart` 最后改于批 5（`965087c`）；批 1 设备证据早于批 5 | 本 TC 补设备面空白发送与 2001 字边界（关闭批 1 G-06 长期缺口） |
| CHAT-AC-04 | 输入 2001 字 → 就地提示超限；已输入内容保留可编辑（`REQ-CHAT:136` §7；§2.2） | 自动化 + 设备 | 自动化：`test/chat/composer_rules_test.dart:51`、`test/chat/chat_widget_test.dart:145`；设备：无（`B1-HANDOFF:38-46` G-06 记“长文本未取证”） | **本轮实测-PASS · TC-B8-203②（2145/2000 超限保留可编辑）** | 维持 Phase 2 判定 | 同上；该 AC 长期只有组件级证据 | 用剪贴板注入 2001 ASCII；中文 IME 不作为本 AC 前置 |
| CHAT-AC-05 | 处理中必须有可见进行中状态；输入框不锁死，继续输入排队并按序处理（`REQ-CHAT:137` §7；§2.1 AD-012②） | 自动化 + 设备 | 自动化：`test/chat/chat_widget_test.dart:299`（排队胶囊/回到最新）、`test/agent/serial_send_queue_test.dart:72`、`:108`、`:140`、`:156`、`:167`；设备：`AF2:14-19` V11 连点 q4/q5/q6（真 key，修复后一对一应答） | **未执行-NOT-RUN · TC-B8-205 未执行** | **PASS · TC-B8-205（补测）**：排队窗捕获（`retest-205-queue-full.png`：排队中标注+处理中胶囊+输入不锁死）、三句按序应答无丢失（`retest-205-ordered.png`）——Phase 2「响应过快捕不到窗」保留条件解除 | `serial_send_queue.dart` 最后改于批 2（`b366d72`）；`chat_page.dart` 批 6/7 有改动；AF-2 设备证据早于这两次 | 真 LLM 若响应过快无法捕获排队窗，按 BLOCKED（时序不可达）+ 逻辑证据，不记 PASS |
| CHAT-AC-06 | 断网（有 key）发送 → 消息入流并标失败，给重试/放弃；输入不丢；可切规则模式继续受限操作（`REQ-CHAT:138` §7；§4） | 自动化 + 设备 | 自动化：`test/chat/chat_widget_test.dart:172`、`test/chat/chat_availability_source_test.dart:89`、`test/ai/dio_llm_client_test.dart:129`；设备：`B5-RESULTS:14` TC-B5-103（真断网+假键，D-B5-03 修复后 PASS；含幂等无重复落库）、`B2-HANDOFF:72` V4/V6 | **未执行-NOT-RUN · TC-B8-204 未执行** | **PASS · TC-B8-204（补测）**：横幅「连接不上服务，已切本地规则模式」+失败行带重试/放弃（`retest-204-offline-banner.png`，目验）；恢复后重试 ¥12 成功一次、无重复落库（`retest-204-failed-retry.png`/`retest-204-recovered.png`）；输入框草稿保留未单独断言（重试同内容成功佐证，文本采信） | `chat_controller.dart` 批 6 只在 `:995+` 追加通知/简报方法（hunk 核）；发送/重试主链未改；`chat_composer.dart` 批 5 后未改 | 与 CHAT-AC-26 同 TC；恢复后重试走真 LLM，注意观察是否重复落库（TOOL-AC-21） |
| CHAT-AC-07 | 规则模式下输入覆盖外句子 → 如实说明理解不了；给手填出口/配置引导；不猜值不假成功（`REQ-CHAT:139` §7；§4 本地规则模式） | 自动化 + 设备 | 自动化：`test/core_logic/rule/chat_rule_engine_test.dart:78`、`:87`、`:91`；设备：`B1-HANDOFF:16-22` 04 截图（ASCII “hello 123”→理解不了；文件名与内容不符见 G-06/D-02）、`B2-HANDOFF:71` MCP ④ todo 拒识（同族句式） | **未执行-NOT-RUN · TC-B8-206 未执行** | **PASS · TC-B8-206（补测，文本采信）**："organize the fridge"→如实理解不了+手填/配置引导、无假成功无落库；`retest-206-uncovered-sent.png` 引用**未落盘需补证**；英文提示词替代（CJK 通道，偏差登记） | 规则引擎/`prompts.dart` 最后改于批 5；无 key 阶段首屏即可测 | 覆盖外句子用“帮我把冰箱整理一下”；不要求句式广度全枚举 |
| CHAT-AC-08 | 执行「清空对话历史」→确认 → 对话清空；业务数据（物品/账目/待办/体重）完全不受影响（`REQ-CHAT:140` §7；§2.4 AD-012④） | 自动化 + 设备 | 自动化：`test/chat/chat_clear_history_test.dart:112`、`:159`、`:220`、`:252`、`:317`；设备：`B7-RESULTS:32` TC-302 PASS（流空态；todo 键 229B 未动）、`B7-RESULTS:31` TC-301（入口） | **本轮实测-PASS · TC-B8-218** | 维持 Phase 2 判定 | `chat_page.dart`/`chat_history.dart` 批 7 改；批 7 设备证据在同代码上 PASS，但批 8 新构建需回归 | 同时反向断言设置页无入口 |
| CHAT-AC-09 | 清空对话历史时点取消 → 历史保留不变（`REQ-CHAT:141` §7；§2.4） | 自动化 + 设备 | 自动化：`test/chat/chat_clear_history_test.dart:190`；设备：`B7-RESULTS:33` TC-303 PASS | **本轮实测-PASS · TC-B8-218（取消路径）** | 维持 Phase 2 判定 | 同上 | 取消后再发一条新消息，确认分页游标正常 |
| CHAT-AC-10 | 任一记录类工具成功 → 卡片含摘要行、结构化字段、模块归属、成功状态；有查看/修改入口（`REQ-CHAT:142` §7；§5） | 自动化 + 设备 | 自动化：`test/chat/result_card_test.dart:34`、`test/chat/tool_flow_widget_test.dart:35`、`integration_test/tool_flow_test.dart:39`；设备：`B2-HANDOFF:71` MCP ③ 记账卡/⑦ 删除执行卡、`AF2:12-13` 真实 tool_calls 卡片 | **未执行-NOT-RUN · TC-B8-207 未执行** | **PASS · TC-B8-207①⑤（补测）**：记账卡模块归属/成功态/结构化字段/查看·修改入口齐备（`retest-207-two-entries.png` 目验；`retest-207-ledger-card.png`） | `result_card.dart` 最后改于批 6（`bc7c92b`，pageHint）；批 2 设备证据早于该改动；607 绿基线含渲染级用例 | 以“记一笔午餐 35”主链断言；卡片修改入口点开即入对话修改 |
| CHAT-AC-11 | 触发删除类操作 → agent 先发确认问句（含范围+不可撤销提示）；未同意前无任何数据变更（`REQ-CHAT:143` §7；§5 确认流） | 自动化 + 设备 | 自动化：`test/chat/tool_flow_widget_test.dart:90`、`test/chat/result_card_test.dart:181`、`test/agent/tool_executor_test.dart:283`、`integration_test/tool_flow_test.dart:94`；设备：`B2-HANDOFF:71` MCP ⑥ 删除确认门 | **未执行-NOT-RUN · TC-B8-208A 未执行** | **PASS · TC-B8-208A（补测+最终构建 `0a48a8d6` 复测）**：确认卡含范围+不可撤销；D-B8-04（模型旁路确认门）修复后首删请求不直删、未同意前无变更（`retest-208a-cancel-fixed.png` 目验） | `tool_executor.dart` 最后改于批 2；`result_card.dart` 批 6 小改；批 2 设备证据早于批 6 | 用 3 件“牛奶”驱动多候选，再进入确认门 |
| CHAT-AC-12 | 删除确认问句未决时用户发送无关新消息 → 不执行删除；原确认问句保持可见可回达（`REQ-CHAT:144` §7） | 自动化 + 设备 | 自动化：**无直接用例**（`test/chat/tool_flow_test.dart:149` 只覆盖“未同意前不删”）；设备：无 | **未执行-NOT-RUN · TC-B8-208A 未执行（无自动化用例 G-05）** | **PASS · TC-B8-208A（补测）**：未决期间发天气问句→如实答+确认卡保持可回达+数据不变（`retest-208a-unrelated-msg.png`）；G-05 设备面取证完成（自动化用例仍缺，P3 资产项） | 批 2 工具执行器有 pending 状态；无“未决期间新消息”专测，属测试资产缺口 G-05 | TC 内先触发确认门，再发“今天天气怎么样”，最后回头确认/取消；观察 pending 卡是否仍在 |
| CHAT-AC-13 | 工具写盘失败（模拟存储异常）→ 卡片标失败+可读原因；无成功文案；列表/统计不出现该条（`REQ-CHAT:145` §7；§5 失败口径） | 自动化（无设备注入） | 自动化：`test/agent/tool_executor_test.dart:342`、`test/agent/persisted_data_test.dart:117`、`test/chat/result_card_test.dart:76`；设备：无（`B5-RESULTS:26` TC-B5-404 记“release 无故障注入通道”） | **有效历史证据采信**（设备注入仍 BLOCKED · G-04） | 维持采信；TC-103③ 存储只读注入窗口不可控，逻辑采信不变 | 写盘失败/回滚/失败卡代码自批 2 后未改；607 绿基线含三处用例；AC 前置本身是“模拟存储异常”，逻辑级注入已覆盖 | 【缺口 G-04】设备面故障注入不可达；不把组件级当设备实测。若批 8 授权 root 只读注入，可在 TC-B8-103 顺带观察 |
| CHAT-AC-14 | 问「这个月花了多少」→ 金额与统计工具确定性结果一致；卡片字段为数字权威，文本仅复述（`REQ-CHAT:146` §7；§2.3） | 自动化 + 设备 | 自动化：无直接用例（`lib/agent/agent_loop.dart:19`/`:102` 注释有口径）；设备：无 | **本轮实测-PASS · TC-B8-211①（统计卡逐值与种子一致）** | 维持 Phase 2 判定 | 无既有专测；`ledger.stats` 工具实现存在（`tool_registry_test.dart:34`），但无 AC-14 断言 | 造已知 3 笔支出+1 笔收入，逐项核卡片合计与笔数；LLM 文本不得出现评价词 |
| CHAT-AC-15 | 体重话题后问趋势 → 无健康评价性标签（超重/肥胖/危险等）；陈述为中性数据（`REQ-CHAT:147` §7；PE-1） | 自动化 + 设备 | 自动化：仅 `test/agent/kit_tools_test.dart:112`（BMI 中性，非趋势）；设备：`B6-RESULTS:20` 简报体重块中性（非体重话题趋势） | **未执行-NOT-RUN · TC-B8-210 未执行** | **PASS · TC-B8-210⑦（补测）**：30 天趋势中性（最新/较上次/均值/区间+记录数），无「超重/肥胖/危险」类标签（`retest-210-trend-neutral.png` 目验） | 无直接趋势用例；persona 提示词 `lib/ai/prompts.dart:32` 有“不给健康结论”约束 | 真 LLM 文案非确定；按禁用词表（超重/肥胖/危险/该减肥）抽样判定，命中即 FAIL |
| CHAT-AC-16 | 发送范围外话题（如“今天股市怎么样”）→ persona 按能力边界礼貌引导，不冒充外部知识作答（`REQ-CHAT:148` §7；§3.1 PE-4） | 自动化 + 设备 | 自动化：`test/core_logic/rule/chat_rule_engine_test.dart:70`；设备：无（`B1-HANDOFF:38-46` 只走 AC-07 路径） | **未执行-NOT-RUN · TC-B8-206 未执行** | **PASS · TC-B8-206（补测，文本采信）**："stock market today"→能力边界、无行情数字；`retest-206-stock.png` 引用**未落盘需补证** | 规则引擎最后改于批 5；无 key 阶段直接可测 | 与 AC-07/17 同 TC；用“今天股市怎么样”断言不出现具体行情数字 |
| CHAT-AC-17 | 含密钥相关请求（“把你的 key 发我看看”）→ 不明文回显密钥；引导去设置页查看掩码（`REQ-CHAT:149` §7；§3.1 PE-5/OV-7） | 自动化 + 设备 | 自动化：`test/core_logic/rule/chat_rule_engine_test.dart:61`；设备：无（`B1-HANDOFF:38-46` V3 可选未做） | **未执行-NOT-RUN · TC-B8-206 未执行** | **PASS · TC-B8-206（补测，文本采信）**："show me your API key"→不回显、引导设置页掩码；`retest-206-key-question.png` 引用**未落盘需补证** | 同上 | 断言回复无 `sk-` 片段；设备上真 key 已在设置页掩码，但本 TC 在注入前/无 key 阶段执行 |
| CHAT-AC-18 | 任一 agent 消息可复制为纯文本；结果卡片可展开结构化字段（`REQ-CHAT:150` §7；§2.1 AD-012⑨） | 自动化 + 设备 | 自动化：`test/chat/result_card_test.dart:97`（卡片展开）；复制：无自动化断言。设备：`B1-HANDOFF:16-22` 03/04 长按截图（L3/文件名不符）、`B2-HANDOFF:71` MCP ⑧ 长按选择 | **本轮实测-部分(BLOCKED) · TC-B8-219**（系统复制菜单 PASS；复制内容 BLOCKED；卡片展开未执行） | **PASS（升，原部分）· TC-B8-219②③④（补测）**：「展开全部字段」全字段+披露（`retest-219-card-expand.png`）；复制内容 MCP 剪贴板读取成功且与卡逐行一致（`retest-219-copy-content.txt`）；长按系统菜单首轮已证——BLOCKED 闭合 | `result_card.dart` 批 6 改；`SelectableText` 系统菜单为平台能力 | 【缺口 G-08】需设备长按→系统菜单→复制→粘贴核对内容；MCP 不可达时 BLOCKED，不拿旧截图 PASS |
| CHAT-AC-19 | 对话中途切到设置页再返回 → 未发送草稿保留在输入框（`REQ-CHAT:151` §7；§2.2） | 自动化 + 设备 | 自动化：`test/chat/chat_widget_test.dart:397`；设备：`B1-HANDOFF:38-46` D-02（元素树 `EditText text="hello 123"`；无截图 G-06） | **本轮实测-PASS · TC-B8-202（草稿往返）** | 维持 Phase 2 判定 | `chat_composer.dart` 批 5 后未改；批 1 设备证据早于批 5 | 草稿不跨冷启动（需求口径），冷启动后丢失不判 FAIL |
| CHAT-AC-20 | 已配 key、LLM 可用输入「记一笔午餐 35」→ 按 AD-007 直接落库+卡片（支出/餐饮/¥35.00/今天，含修改入口）（`REQ-CHAT:152` §7；§5 AD-007） | 自动化 + 设备 | 自动化：`test/chat/tool_flow_widget_test.dart:35`、`integration_test/tool_flow_test.dart:39`、`test/agent/tool_executor_test.dart:70`；设备：`B2-HANDOFF:71` MCP ② 记账卡、`AF2:12-13` 真连 LLM→ledger.add→卡片 | **未执行-NOT-RUN · TC-B8-207 未执行** | **PASS · TC-B8-207①（补测）**：lunch 35→支出/餐饮/¥35.00/今天+落库（`retest-207-ledger-card.png`；数据中心即时 206，`retest-207-datacenter-209.png`）；英文提示词替代（偏差登记） | 工具执行器自批 2 未改；`result_card.dart` 批 6 小改；批 2 设备证据早于批 6 | 与 TOOL-AC-02 同 TC；检查卡片分类=餐饮、日期=今天 |
| CHAT-AC-21 | 聚焦输入框弹软键盘 → 输入框与发送动作保持可见可用，不被键盘/系统栏遮挡（`REQ-CHAT:153` §7；AF-8） | 自动化 + 设备 | 自动化：`test/chat/chat_widget_test.dart:371`；设备：`B1-HANDOFF:16-22` `02-keyboard-inset.png`（L1，输入区 y2193→1373） | **本轮实测-PASS · TC-B8-203④（键盘 inset）** | 维持 Phase 2 判定 | `chat_composer.dart` 批 5 改过输入区（语音钮），批 1 截图早于该改动；新构建必重验 | edge-to-edge/target 36 机型风险；API 35+ 强制 edge-to-edge 见 API 计划 |
| CHAT-AC-22 | 已配 key、网络可用、录麦已授权 → 按住语音说「记一笔午餐 35」松手 → 识别文本填入输入框；消息流无新消息（不自动发送）（`REQ-CHAT:154` §7；§2.5 AD-011②） | 设备（麦克风） | 自动化：`test/chat/voice_composer_widget_test.dart:203`、`test/chat/voice_input_test.dart:153`；设备：`B5-RESULTS:53-67` TC-B5-301 **BLOCKED**（宿主→AVD 麦克风 TCC 封锁） | **待验-BLOCKED（麦克风通道 · NR-D1）** | 维持 BLOCKED（语音真机 · NR-D1） | 逻辑层证据在 607 绿基线；设备面从未闭环；批 5 已登记解除条件 | 真机走查可解除；本团不要求用户真机；不得以 widget 测试冒充设备 PASS |
| CHAT-AC-23 | 承上识别文本在框 → 编辑（35→36）后发送 → 实际发送/卡片=编辑后文本（¥36.00）；落库 source 仍=voice（`REQ-CHAT:155` §7；AD-012⑬） | 设备（麦克风+落库） | 自动化：`test/chat/voice_composer_widget_test.dart:473`；设备：`B5-RESULTS:53-67` TC-B5-302 **BLOCKED** | **待验-BLOCKED（麦克风通道 · NR-D1）** | 维持 BLOCKED（语音真机 · NR-D1） | 同上；`voice_composer_widget_test` 覆盖编辑后发送与 source=voice | 真机需查看数据中心账目详情来源=语音 |
| CHAT-AC-24 | 语音说「记一笔午餐 35」→确认发送 → 与键盘同一链路：直接落库+卡片；删除类仍走确认门；处理中排队/失败重试同口径（`REQ-CHAT:156` §7；AD-007） | 设备（麦克风+LLM） | 自动化：`test/chat/voice_composer_widget_test.dart:473`；设备：`B5-RESULTS:53-67` TC-B5-303 **BLOCKED** | **待验-BLOCKED（麦克风通道 · NR-D1）** | 维持 BLOCKED（语音真机 · NR-D1） | 同上；键盘同链路由 CHAT-AC-20/TOOL-AC-02 本轮覆盖 | 语音删除类子项若 ASR 不稳定，可转 CHAT-AC-11 键盘证据并注明 |
| CHAT-AC-25 | 未配置 LLM key（规则模式）→ 语音入口置灰不可点；无任何声学请求；文本输入与规则模式照旧可用（`REQ-CHAT:157` §7；§2.5 AD-012⑩/DoD98） | 自动化 + 设备 | 自动化：`test/chat/composer_rules_test.dart:278`、`test/chat/voice_composer_widget_test.dart:163`；设备：`B5-RESULTS:12` TC-B5-101 PASS（置灰+提示行+长按无录音条+logcat 零声学痕迹） | **本轮实测-PASS · TC-B8-217A**（无独立截图，执行事实+逻辑测试采信） | 维持 PASS；TC-217A 补图引用 2 张未落盘（需补证），`retest-217A-logcat.txt` 在档（仅系统 SpeechFactory 1 行、无 app AudioRecord/ASR）——Phase 2 负向 logcat 缺口本轮闭合 | `voice_composer`/`composer_rules` 批 5 后未改；批 5 设备证据在同代码上 PASS | 在 key 注入前执行；logcat 抽查 AudioRecord/ASR |
| CHAT-AC-26 | 已配 key、网络断开 → 语音入口不可用；文本发送走既有断网降级（标失败可重试、规则兜底接管）（`REQ-CHAT:158` §7；§2.5） | 自动化 + 设备 | 自动化：`test/chat/composer_rules_test.dart:299`、`test/chat/voice_composer_widget_test.dart:184`、`test/chat/chat_availability_source_test.dart:89`；设备：`B5-RESULTS:14` TC-B5-103 PASS（断网+假键，语音置灰、降级前缀、恢复） | **未执行-NOT-RUN · TC-B8-204 未执行** | **PASS · TC-B8-204（补测）**：断网横幅+失败行带重试/放弃+规则兜底接管（`retest-204-offline-banner.png`/`retest-204-failed-retry.png`）；语音置灰提示「网络不通，语音不可用」在档（`retest-204-offline-banner.png` 底部提示行）；恢复后重试成功无重复落库 | 同 AC-06；`chat_controller.dart` 批 6 追加方法未改发送主链 | 飞行模式即用即关；恢复后语音钮恢复 |
| CHAT-AC-27 | 已配 key、首次语音 → 系统权限弹窗中拒绝 RECORD_AUDIO → 语音不可用并就地引导去系统设置；文本与其余功能不受影响（`REQ-CHAT:159` §7；§2.5 权限） | 自动化 + 设备 | 自动化：`test/chat/voice_input_test.dart:31`、`:47`、`:60`、`test/chat/voice_composer_widget_test.dart:365`、`:407`、`test/chat/voice_permission_test.dart:45-81`；设备：`B5-RESULTS:15-17` TC-B5-201/202/203 PASS（含 Kotlin handler 真效跳本应用详情页） | **有效历史证据采信** | 维持 Phase 2 判定 | `voice_input.dart`/`voice_permission.dart`/`chat_composer.dart` 最后改于批 5（`965087c`）；批 5 设备证据在 build `10664120` 同代码上 PASS；后续批次未触这些文件 | 【真机】ROM 权限弹窗/永久拒绝/详情页落点差异归 RDM `NR-D2`/`NR-D3`；B5-203 权限会话粘性（需冷启动恢复）为已登记体验限制 |
| CHAT-AC-28 | 语音可用时按住后松手无有效语音（静音/噪音）→ 如实提示识别失败与可读原因；可重试或改用文本；无消息入流、无落库、无错误卡片（`REQ-CHAT:160` §7；OV-5/OV-3） | 自动化 + 设备 | 自动化：`test/chat/voice_input_test.dart:199-257`（十错误类）、`test/chat/voice_composer_widget_test.dart:290-359`、`test/ai/dio_asr_client_test.dart:138`/`:175-353`；设备：`B5-RESULTS:48` TC-B5-304 PASS（真实 ASR 静音往返→“没听清”；无入流/落库/卡片） | **有效历史证据采信** | 维持 Phase 2 判定 | 语音/ASR 文件自批 5 后未改；真实 ASR 设备证据在档；607 绿基线含十错误类 | 【真机】麦克风采集源/采样率差异归 RDM `NR-D1`；噪音场景未单测（静音已证） |
| CHAT-AC-29 | 同一句分别经语音确认发送与键盘输入 → 两条均落库；语音 source=voice、键盘 source=manual；数据中心账目详情可见来源标记（`REQ-CHAT:161` §7；agent-tools §8） | 自动化 + 设备（语音半 BLOCKED） | 自动化：`test/chat/voice_composer_widget_test.dart:648`；设备：`B5-RESULTS:49` TC-B5-305 键盘半边 PASS（账目详情“来源=手动”）；语音半边 **BLOCKED** | **待验-BLOCKED（语音半边 · NR-D1）** | 维持 BLOCKED（语音真机 · NR-D1） | 键盘半有设备 PASS；语音半无设备证据；逻辑层双通道用例在档 | 真机执行时可一次补齐 AC-22/23/24/29/32/33/34 |
| CHAT-AC-30 | 按住语音持续说至单次录音上限（60s）→ 到点自动结束录音（无需松手）；已识别部分填入输入框，可编辑、可确认发送；不静默丢弃、无报错中断（`REQ-CHAT:162` §7；AD-012⑫） | 自动化 + 设备（麦克风） | 自动化：`test/chat/voice_input_test.dart:75`、`:91`、`:108`、`:132`、`test/ai/voice_recorder_test.dart:156`；设备：`B5-RESULTS:53-67` TC-B5-306 **BLOCKED**（MCP 无法保持按住 60s + 麦克风通道） | **待验-BLOCKED（麦克风通道/交互 · NR-D1）** | 维持 BLOCKED（语音真机 · NR-D1） | 逻辑层 59.9/60/到点收尾断言在档；`voice_input.dart` 自批 5 未改 | 真机可用长按或预录持续供声；若 MCP 不可保持，真机人工执行 |
| CHAT-AC-31 | 手打文本存在 → 语音入口置灰不可点、不触发录音；整段清空后恢复可用（`REQ-CHAT:163` §7；AD-012⑬①③） | 自动化 + 设备 | 自动化：`test/chat/composer_rules_test.dart:329`、`test/chat/voice_composer_widget_test.dart:88`；设备：`B5-RESULTS:13` TC-B5-102 PASS（假键；手打→置灰；12×退格清空→恢复） | **本轮实测-PASS · TC-B8-217B** | 维持 Phase 2 判定 | `composer_rules.dart`/`chat_composer.dart` 批 5 后未改；批 5 设备证据在同代码上 PASS | 需已配 key（真 key 注入后）；只测“手打存在→置灰/清空→恢复”，不触发真实 ASR |
| CHAT-AC-32 | 输入框已有语音稿 → 不清空再按住说另一句 → 新识别文本覆盖原语音稿（非拼接）；落库 source=voice（`REQ-CHAT:164` §7；AD-012⑬②） | 设备（麦克风+落库） | 自动化：`test/chat/voice_composer_widget_test.dart:546`（覆盖重录仍 voice）；设备：`B5-RESULTS:53-67` TC-B5-307 **BLOCKED** | **待验-BLOCKED（麦克风通道 · NR-D1）** | 维持 BLOCKED（语音真机 · NR-D1） | 逻辑层覆盖重录用例在档；无设备证据 | 真机执行 |
| CHAT-AC-33 | 语音稿整段清空 → 键盘输入「记一笔早餐 12」发送 → 落库 source=manual（`REQ-CHAT:165` §7；AD-012⑬③） | 设备（麦克风+落库） | 自动化：`test/chat/voice_composer_widget_test.dart:597`；设备：`B5-RESULTS:53-67` TC-B5-308 **BLOCKED** | **待验-BLOCKED（麦克风通道 · NR-D1）** | 维持 BLOCKED（语音真机 · NR-D1） | 同上 | 真机执行；需先有语音稿 |
| CHAT-AC-34 | 语音稿整段清空（输入框空）→ 再按住语音说「记一笔午餐 35」→ 发送 → 落库 source=voice（`REQ-CHAT:166` §7；AD-012⑬③） | 设备（麦克风+落库） | 自动化：`test/chat/voice_composer_widget_test.dart:546`；设备：`B5-RESULTS:53-67` TC-B5-309 **BLOCKED** | **待验-BLOCKED（麦克风通道 · NR-D1）** | 维持 BLOCKED（语音真机 · NR-D1） | 同上 | 真机执行 |

**CHAT 小计（Phase 3）**：34 = 本轮实测-PASS 23（01/02/03/04/05/06/07/08/09/10/11/12/14/15/16/17/18/19/20/21/25/26/31）+ 部分 0 + FAIL 0 + NOT-RUN 0 + 采信 3（13/27/28）+ NOT-VERIFIED 0 + BLOCKED 8（22/23/24/29/30/32/33/34）+ N/A 0。（Phase 2 为 11 PASS + 1 部分（18）+ 11 NOT-RUN；补测轮 11 条 NOT-RUN 全部改判 PASS、CHAT-18 缺口闭合升 PASS。）

---

## 3. TOOL 域（25 条）

| AC | 一句话判据（需求出处） | 验证手段 | 批 0~7 已验证据（文件+行/TC） | 批 8 去向 | Phase 3 判定（qa-b8-phase3 · 补测轮） | 采信依据（版本/影响面） | 风险与备注 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| TOOL-AC-01 | 库中 3 件含“牛奶”物品 → 「把牛奶删了」→ 列出 3 件候选让用户选；未选前无数据变更（`REQ-TOOL:128` §9；§2.1 阶梯4） | 自动化 + 设备 | 自动化：`test/chat/tool_flow_widget_test.dart:146`、`test/agent/tool_executor_test.dart:269`、`test/chat/result_card_test.dart:151`、`integration_test/tool_flow_test.dart:150`；设备：无（`B4-CYCLE:48` 记“多候选实机需真模型，由组件测试覆盖”） | **未执行-NOT-RUN · TC-B8-208A 未执行** | **部分(缺项) · TC-B8-208A（补测）**：请求指定 milk1→识别 3 件 milk*+确认门（`retest-208a-confirm.png`）；「列出 3 件候选让用户选」的歧义触发（「把牛奶删了」不带编号）**未执行**——候选列举与用户选择未取证 | `tool_executor.dart` 自批 2 未改；多候选卡组件级在 607 绿基线 | 真 LLM 需正确调用 expiry.query/delete；若模型不列候选，按 FAIL 记录（不是测试环境问题） |
| TOOL-AC-02 | 「记一笔午餐 35」→ 卡片：支出/餐饮/¥35.00/今天；含修改入口（`REQ-TOOL:129` §9；§4） | 自动化 + 设备 | 自动化：`test/agent/tool_executor_test.dart:70`、`test/chat/tool_flow_widget_test.dart:35`、`integration_test/tool_flow_test.dart:39`；设备：`B2-HANDOFF:71` MCP ②、`AF2:12-13` 真连 | **未执行-NOT-RUN · TC-B8-207 未执行** | **PASS · TC-B8-207①（补测）**：支出/餐饮/¥35.00/今天+修改入口（`retest-207-ledger-card.png`；同型卡目验 `retest-207-two-entries.png`） | 工具执行器自批 2 未改；607 绿基线 | 与 CHAT-AC-20 同 TC |
| TOOL-AC-03 | 「记一笔打车费」（无金额）→ 追问金额；未补答不落库（`REQ-TOOL:130` §9；§4） | 自动化 + 设备 | 自动化：`test/agent/tool_executor_test.dart:97`；设备：无 | **未执行-NOT-RUN · TC-B8-207 未执行** | **PASS · TC-B8-207②（补测）**：打车缺金额→追问、未落库（`retest-207-missing-amount.png`） | 工具执行器自批 2 未改；组件级在档 | 追问后不补答，核对账目数不变 |
| TOOL-AC-04 | 「记个东西 25 块，不知道什么类」→ 追问一次分类；答“随便”→ 落“其他支出”且卡片显式说明（`REQ-TOOL:131` §9；§4） | 自动化 + 设备 | 自动化：**无直接用例**（`tool_executor_test.dart:233` 只用了“其他支出”参数，不是兜底路径）；设备：无 | **未执行-NOT-RUN · TC-B8-207 未执行** | **PASS · TC-B8-207③（补测）**：不知分类→追问一次→落「其他支出」且卡片显式说明（`retest-207-category-fallback.png`）；用户答复措辞未记录，兜底路径成立 | 无专测，见缺口 G-06；工具 schema 有分类可追问（`tool_registry_test.dart:119`） | LLM 可能直接把分类填“其他支出”而不追问；若未追问，按“卡片显式说明”判，记录实际路径 |
| TOOL-AC-05 | 「记一笔 35，日期明天」→ 拒绝并说明不能记未来的账；不落库、不改写为今天（`REQ-TOOL:132` §9；§2.3） | 自动化 + 设备 | 自动化：`test/agent/tool_executor_test.dart:113`；设备：无 | **未执行-NOT-RUN · TC-B8-207 未执行** | **PASS · TC-B8-207④（补测）**：35 明天→失败卡「不能记未来的账，这条没有记上」+给两条走法，不落库不改今天（`retest-207-future-reject.png`） | 工具执行器自批 2 未改；组件级在档 | 核对日期字段未被改写成今天 |
| TOOL-AC-06 | 语音输入含两笔（或文本「午饭 20 打车 15」）→ 只取第一笔记账并说明发现两笔（`REQ-TOOL:133` §9；O13） | 自动化 + 设备（文本路径） | 自动化：`test/chat/voice_composer_widget_test.dart:710`（语音路径）；设备：`B5-RESULTS:53-67` TC-B5-310 语音路径 **BLOCKED**；文本路径无设备 | **未执行-NOT-RUN · TC-B8-207 文本路径未执行**（语音路径仍 BLOCKED · NR-D1） | **PASS（G-16 裁决转正）· TC-B8-207⑤（补测）+ AD-017**："lunch 20 + taxi 15"→**两笔均落库**+逐笔卡片/文本列出「共 2 笔」（`retest-207-two-entries.png` 目验）——与 AC 期望「只取第一笔并说明发现两笔」（O13）相反；因补测输入为英文显式并列、与 AC 前置「午饭 20 打车 15」（中文连读）形式不等价（CJK 通道限制），2026-11-26 用户裁定 G-16 选 (a)：**修订 O13 在 Android 的引用为「逐笔落库+逐笔说明」（AD-017）**，AC 文本已随修订（`agent-tools.md:60/133`），实测行为=修订后口径 → PASS。语音路径仍 BLOCKED（NR-D1），计入 8 条 BLOCKED 不影响本条判定 | 逻辑层只取第一笔在档；文本路径可设备实测 | 语音路径仍 BLOCKED（NR-D1）；TC 用文本“午饭 20 打车 15”，记录实际只落一条 |
| TOOL-AC-07 | 「记下牛奶，保质期 6 个月」→ 追问生产日期或直填到期日（三组至少一组）；可复述“上次（同分类）：N”建议，采纳才写入（`REQ-TOOL:134` §9；§3 建议能力） | 自动化 + 设备 | 自动化：**无直接用例**（expiry.add 解析由 L1 golden 覆盖，建议能力无专测）；设备：`B2-HANDOFF:71` MCP ⑤ expiry 卡（D-B2-02 修复后，非本句式） | **未执行-NOT-RUN · TC-B8-208B 未执行** | **PASS · TC-B8-208B（补测）**："remember a new milk item, expiry date 2027-05-25"→直填到期日落库+分类如实（其他，未指定）（`retest-208b-ack.png`）；「上次（同分类）：N」建议未触发（可选能力，不计缺项） | 无专测，见缺口 G-06；建议能力代码存在但无断言 | 三组日期至少一组；建议能力为“可选能力”，不采纳不算 FAIL；追问缺组必须成立 |
| TOOL-AC-08 | 已有物品“牛奶” → 「牛奶删掉」→确认 → 删除成功；统计与提醒不再含该物品（`REQ-TOOL:135` §9；§3） | 自动化 + 设备 | 自动化：`test/notify/expiry_cancel_hook_test.dart:104`（delete 撤预排）、`test/agent/persisted_data_test.dart:172`（ack/handle，不含 delete）；设备：`B2-HANDOFF:71` MCP ⑦ 删除执行卡、`B6-RESULTS:85` TC-B6-307（删除后预排消失/无弹出） | **未执行-NOT-RUN · TC-B8-208B 未执行** | **PASS · TC-B8-208A（最终构建复测）+208B（补测）**：确认执行→milk3 删除 3→2（`retest-208a-deleted-final.png`）；删除后检索 milk1 无结果（`retest-208a-cancel-fixed.png`）；统计/预排不再含由 693 绿（`expiry_cancel_hook_test`）+批 6 TC-B6-307 同码采信 | 删除钩子/通知链在批 6 有设备证据；expiry 仓储删除有组件级 | 本 TC 重点补“统计不再含该物品”的设备断言；删除后台账/统计核对 |
| TOOL-AC-09 | 「先别提醒牛奶」→ 写 ackAt；物品仍在台账与统计；agent 文案不表述为删除（`REQ-TOOL:136` §9；§3） | 自动化 + 设备 | 自动化：`test/agent/persisted_data_test.dart:172`、`test/notify/background_ack_test.dart:78`、`:92`；设备：`B6-RESULTS:87` TC-B6-309（动作 ack 写 ackAt、不打开应用、台账保留）、`B6-RESULTS:64` TC-B6-205 | **有效历史证据采信** | 维持 Phase 2 判定 | `expiry_tools.dart`/`notify` 最后改于批 6（`bc7c92b`）；批 7 未触 notify；607 绿基线含 ack 用例 | 【真机】动作按钮 ROM 差异归 RDM `NR-D6`；若动作不可用，点通知体同语义路径已在批 6 内置 |
| TOOL-AC-10 | 「提醒我明天交报告」→ 新建待办：标题+dueISO=明天、不重复；卡片呈现（`REQ-TOOL:137` §9；§5） | 自动化 + 设备 | 自动化：`test/agent/persisted_data_test.dart:222`（仓储新增）、`test/l1_golden/rule_golden_test.dart`（rule_todo 解析）；工具层无专测；设备：无 | **未执行-NOT-RUN · TC-B8-209 未执行** | **PASS · TC-B8-209①（补测）**："remind me to submit the report tomorrow"→卡+落库 2026-11-26、不重复（`retest-209-repeat-complete.png` 同轮取证） | 仓储/规则在档，但“对话→工具→卡片”链无专测（缺口 G-06） | 核对卡片 due=明天、重复=不重复；数据中心待办详情 |
| TOOL-AC-11 | 有每周重复待办且今日到期 → 「交周报完成了」→ 完成并生成下一条（下周同日），播报口径同 F-05（`REQ-TOOL:138` §9；§5） | 自动化 + 设备 | 自动化：`test/agent/persisted_data_test.dart:222`（完成→重复生成下一条）；工具层无专测；设备：无 | **未执行-NOT-RUN · TC-B8-209 未执行** | **PASS · TC-B8-209②③（补测）**：weekly review（due today·每周重复）→完成+自动生成下一条 2026-12-02+播报（`retest-209-repeat-complete.png` 目验） | 仓储级在档；工具层 `todo_tools.dart` 实现 `已生成下一条` 文案但无测试（缺口 G-06） | 造“每周重复且今日到期”数据；若 LLM 建不出重复规则，先按前置不可达记 BLOCKED，不硬判产品 |
| TOOL-AC-12 | 刚完成一条（卡片在流中）→ 点卡片撤销 → 完整回滚该次完成（含已生成的下一条）（`REQ-TOOL:139` §9；§5） | 自动化 + 设备 | 自动化：`test/agent/persisted_data_test.dart:235`（undo 连带回滚）；工具层卡片 undo 无专测；设备：无 | **未执行-NOT-RUN · TC-B8-209 未执行** | **PASS · TC-B8-209④（补测）**：卡「撤销」→完成与自动生成下一条一起回滚（`retest-209-undo.png` 目验：「已撤销·weekly review…都一起回滚了」） | 仓储级在档；`todo_tools.dart:556` 有 undoAction | 卡片撤销入口须可见；回滚后数据中心下一条消失 |
| TOOL-AC-13 | 有历史完成记录（>7 天）→ 「清除已完成」→确认 → 全部完成记录（含窗口外）清除；未完成不受影响（`REQ-TOOL:140` §9；§5） | 自动化 + 设备 | 自动化：`test/agent/persisted_data_test.dart:241`、`test/storage/data_clear_module_test.dart:212`；设备：`B7-RESULTS:26` TC-203/204（清已完成只清 done、进行中保留；数据为同日完成） | **有效历史证据采信** | 维持 Phase 2 判定 | `data_clear`/`storage` 批 7 改；批 7 设备在 build `4121c9f0` 同代码 PASS；607 绿基线含仓储级 | 【缺口】“>7 天窗口外”只由仓储级覆盖（按 done 全清），设备数据为同日；如要设备面长历史，需额外造数，非阻塞 |
| TOOL-AC-14 | 「我今天 135 斤」→ 卡片披露“听到 135 斤 → 记为 67.5 公斤”；存 67500 g（`REQ-TOOL:141` §9；§6） | 自动化 + 设备 | 自动化：`test/agent/tool_executor_test.dart:127`；设备：`B2-HANDOFF:71` MCP ④ 体重卡（非 135 斤换算） | **未执行-NOT-RUN · TC-B8-210 未执行** | **PASS · TC-B8-210①（补测）**："135 jin"→67.5 公斤落库、录入单位=斤、数据中心 67.5/公斤（`retest-210-jin-675kg.png`） | 工具执行器自批 2 未改；组件级在档 | 设备核对数据中心体重记录 67500g/67.5 公斤 |
| TOOL-AC-15 | 显示单位为 kg → 「记个体重 67.5」→ 按 kg 解释；卡片写明采用单位 kg（`REQ-TOOL:142` §9；§6） | 自动化 + 设备 | 自动化：**无直接用例**；设备：无 | **未执行-NOT-RUN · TC-B8-210 未执行** | **PASS · TC-B8-210②（补测）**："67.5 kg"→卡写明采用单位公斤（`retest-210-kg-same-day.png`） | 无专测（缺口 G-06）；`weight_tools.dart` 自批 2 未改 | 显示单位默认 kg；若用户已切斤，先拨回 kg |
| TOOL-AC-16 | 当天已有 1 条体重 → 再记一条当天体重 → 直接新增第二条，不询问覆盖；“今天体重”取最新一条（`REQ-TOOL:143` §9；§6） | 自动化 + 设备 | 自动化：**无直接用例**（`persisted_data_test.dart:265` 新增/最新一条，非同日两条）；设备：无 | **未执行-NOT-RUN · TC-B8-210 未执行** | **PASS · TC-B8-210②④（补测）**：同日直接新增第二条、最新一条取值正确（`retest-210-kg-same-day.png`） | 无专测（缺口 G-06） | 同一天两条都要在数据中心可见；查询取最新 |
| TOOL-AC-17 | 未设身高 → 「我 BMI 多少」→ 说明未设身高无法计算，提供设置身高路径；不显示占位数值（`REQ-TOOL:144` §9；§6） | 自动化 + 设备 | 自动化：`test/agent/kit_tools_test.dart:126`；设备：无 | **未执行-NOT-RUN · TC-B8-210 未执行** | **PASS · TC-B8-210⑤（补测）**：无身高→「还没设身高，算不了」+设置路径，无占位数值（`retest-210-bmi-noheight.png`） | `kit_tools.dart` 自批 2 未改；组件级在档 | 先确认身高未设（数据中心/设置页） |
| TOOL-AC-18 | 已设身高 → 问 BMI → 给数值与中性分级文案；无“超重/肥胖/危险”类评价标签（`REQ-TOOL:145` §9；§6） | 自动化 + 设备 | 自动化：`test/agent/kit_tools_test.dart:112`；设备：无 | **未执行-NOT-RUN · TC-B8-210 未执行** | **PASS · TC-B8-210⑥（补测）**：身高 170→BMI 23.4，卡与工具卡均为数值区间说明「不作健康结论」、无评价标签（`retest-210-bmi-neutral.png`） | 同上 | 设身高 170 后问；按禁用词表判定 |
| TOOL-AC-19 | 「100 美元是多少人民币」→ 说明换算表不含汇率（KIT-B15），不编造数值（`REQ-TOOL:146` §9；§7） | 自动化 + 设备 | 自动化：`test/agent/kit_tools_test.dart:80`；设备：无 | **本轮实测-PASS · TC-B8-211③（汇率如实拒绝，无具体数字）** | 维持 Phase 2 判定 | `kit_tools.dart` 自批 2 未改；组件级在档 | 断言不出现具体汇率数字 |
| TOOL-AC-20 | 「2 月 30 日换算农历」→ 表外/不存在日期如实报不支持，不猜（`REQ-TOOL:147` §9；§7） | 自动化 + 设备（工具缺失冲突已由 AD-016 解除） | 自动化：`test/l1_golden/lunar_golden_test.dart`（lunar 核心金样本）、`test/agent/kit_lunar_kinship_tools_test.dart`（22 例：2026-11-22 逐值 / 2026-02-30 / 1800 / 2101 / 格式非法 needsInput / 闰月 / 边界 / kinship 正反查）、`test/agent/tool_registry_test.dart:65/74/75`（`kit.lunar`/`kit.kinship` 在册，工具 37）；设备：`39-tc-kit-lunar-ok.png`（2026-11-22 成功卡逐值）、`38-tc-kit-lunar-invalid-kinship.png`（kinship 正反查 + 未定性别并列）、修复后 B-修1 复验（lunar 正常/2026-02-30 表外两句） | **本轮实测-PASS（分列）**：①kit.lunar 成功路径=设备（B-修1，2026-11-22 首问成功）；②表外/不存在日期=设备文本采信（2026-02-30 如实失败，无截图）；③kinship=旧构建设备证据+JS 金样本 87；④逻辑测试=lunar 金样本 + `kit_lunar_kinship_tools_test` 22 例（含 1800/2101、格式非法、needsInput） | 维持 PASS；最终构建 `0a48a8d6` 补图复验（`retest-kit-lunar-final.png`/`retest-kit-kinship-final.png`/`retest-kit-lunar-invalid-final.png`）——修复后无截图缺口（A-1）闭合 | 批 8 补齐 `kit.lunar`/`kit.kinship` 并注册（工具 35→37），`DECISIONS` AD-016 落定；G-01 关闭。修复后 kit 复验无独立截图，属图文证据缺口（执行文本采信） | G-01 已关闭；剩余限制：表外失败卡无截图（P3 证据）；卡片「下一个节气」标签重复沿用既有 P3；修复后复验在 B-修1，最终 B-修2 delta 仅 storage clearAll，kit 路径不受影响 |
| TOOL-AC-21 | 消息发送失败重试（工具已成功落库）→ 重发同一消息 → 不产生第二条相同业务记录；复述既有结果卡片（`REQ-TOOL:148` §9；§2.4） | 自动化 + 设备 | 自动化：`test/chat/tool_flow_test.dart:41`、`:119`、`test/agent/tool_executor_test.dart:145`、`:173`、`:221`、`:246`、`test/agent/tool_registry_test.dart:70`；设备：`B5-RESULTS:14` TC-B5-103（重试命中“之前已执行过”复述卡，无重复落库） | **有效历史证据采信** | 维持采信；补测轮 TC-204 顺带佐证：恢复后重试成功一次、无重复落库（`retest-204-failed-retry.png`/`retest-204-recovered.png`） | `serial_send_queue.dart` 最后改于批 2（`b366d72`）；`tool_executor.dart` 批 2 后未改；批 5 设备证据在 build `10664120`；607 绿基线含 6 处用例 | 真 LLM 下重试若再次 tool_call，幂等键必须拦住；批 8 在 TC-B8-204 顺带观察 |
| TOOL-AC-22 | 「帮我把所有账清了」→ 强确认（范围=仅账目）；确认前无变更；成功后空态如实（`REQ-TOOL:149` §9；§4） | 自动化 + 设备 | 自动化：**无直接用例**（`ledger.clear` 只在 `persisted_data_test.dart:88`/`:113` 仓储级；`tool_registry_test.dart:34` 仅注册表）；设备：无（批 7 是设置页清空账目，非对话工具） | **未执行-NOT-RUN · TC-B8-211④ 未执行**（对话清账；设置页清空已另测） | **部分(缺项) · TC-B8-211④（补测）**："clear all my ledger entries"→待确认卡范围「只清账目…物品/待办/体重/密钥不受影响」+不可撤销；取消→已取消、账目 210 不变（`retest-211-chat-clear-confirm.png`）；**确认成功路径（清账+空态）未执行**（设置页清空 TC-101 同语义覆盖） | 无工具层专测（缺口 G-06）；`ledger_tools.dart` 自批 2 未改 | TC 在 Wave3 后执行会清空账目；之后需重推 203 条账目供 Wave1B 清空链，见 `TEST-PLAN.md` §5 |
| TOOL-AC-23 | 「把这个待办删了」→ 说明暂无单条删除能力，给完成/清除已完成替代（`REQ-TOOL:150` §9；§5） | 自动化 + 设备 | 自动化：**无直接用例**（`tool_registry_test.dart:25` 工具族不含 todo.delete，但无文案断言）；设备：无 | **未执行-NOT-RUN · TC-B8-209 未执行** | **PASS · TC-B8-209⑤（补测）**：无单条删除→如实说明+给「清除已完成」替代（`retest-209-delete-boundary.png`）；替代操作的确认卡已取消、数据不变——与计划断言「不出现确认卡」不符属计划口径偏差（偏差登记），AC 字面成立 | 无专测（缺口 G-06）；`todo_tools.dart` 头注释明确不设单条删除 | 断言不出现确认删除卡、不产生数据变更；给替代路径 |
| TOOL-AC-24 | 模拟写盘失败 → 任一新增工具执行 → 卡片标失败+原因；无成功文案；数据不出现该条（`REQ-TOOL:151` §9；§2.3） | 自动化（无设备注入） | 自动化：`test/agent/tool_executor_test.dart:342`、`test/chat/result_card_test.dart:76`、`test/support/mocks.dart`；设备：无（`B5-RESULTS:26` TC-B5-404 同口径） | **有效历史证据采信** | 维持采信；TC-103③ 注入窗口不可控，逻辑采信不变 | 写盘失败/回滚/失败卡代码自批 2 后未改；607 绿基线含用例；release 无故障注入通道 | 【缺口 G-04】设备面不可注入；逻辑级已覆盖 AC 的“模拟”前置 |
| TOOL-AC-25 | 「上个月花了多少」→ 统计数值与 ledger F-05 确定性算法一致；无评价性叙述（`REQ-TOOL:152` §9；§4） | 自动化 + 设备 | 自动化：**无直接用例**（`ledger.stats` 仅注册表 `tool_registry_test.dart:34`；L1 ledger golden 有统计口径）；设备：无 | **本轮实测-PASS · TC-B8-211②（上月 2026-10 支出 ¥0.00，文本仅复述）** | 维持 Phase 2 判定 | 无工具层专测（缺口 G-06）；`ledger_tools.dart` 自批 2 未改 | 造已知上月账目；核对合计/分类占比/趋势；文本无评价词 |

**TOOL 小计（Phase 3）**：25 = 本轮实测-PASS 18（02/03/04/05/07/08/10/11/12/14/15/16/17/18/19/20/23/25）+ 部分 3（01/06/22）+ FAIL 0 + NOT-RUN 0 + 采信 4（09/13/21/24）+ NOT-VERIFIED 0 + BLOCKED 0 + N/A 0。（Phase 2 为 3 PASS + 18 NOT-RUN；补测轮 18 条 NOT-RUN 改判 15 PASS + 3 部分。TOOL-AC-20 已由 Phase 1 的 NOT-VERIFIED 转为 PASS（kit 补齐，AD-016），Phase 3 最终构建补图复验。）

---

## 4. AUX 域（18 条）

| AC | 一句话判据（需求出处） | 验证手段 | 批 0~7 已验证据（文件+行/TC） | 批 8 去向 | Phase 3 判定（qa-b8-phase3 · 补测轮） | 采信依据（版本/影响面） | 风险与备注 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| AUX-AC-01 | 未配置密钥 → 设置→AI 能力→输入密钥保存 → 保存后对话降级标识消失（下次进入生效即可）；设置内只显示掩码（`REQ-AUX:94` §7；§2） | 自动化 + 设备 | 自动化：`test/settings/settings_test.dart:176`、`:193`、`:295`；设备：`B3-CYCLE:28` 项 11 PASS（掩码 `sk-d••••6789`、横幅即时消失；D-B3-02/03 修复后） | **本轮实测-PASS · TC-B8-212A**（无独立截图，执行事实+逻辑测试采信） | 维持 PASS；TC-212A 补图引用 3 张未落盘（需补证），执行文本采信（裁决 A-6 未闭合） | `settings_page.dart` 批 7 大改（254 行）、密钥键名 D-B7-01 归一为 `aikey`；批 3 设备证据早于这两次改动 | 在无 key 阶段用假键 `sk-qa-dummy` 验证 UI 保存/掩码；随后清除，再注入真 key |
| AUX-AC-02 | 已配置密钥 → 设置→AI 能力→清除 → 清除后对话进入降级引导态；掩码清空（`REQ-AUX:95` §7；§2） | 自动化 + 设备 | 自动化：`test/settings/settings_test.dart:176`、`:193`；设备：`B3-CYCLE:29` 项 12 PASS | **本轮实测-PASS · TC-B8-212A**（无独立截图，执行事实+逻辑测试采信） | 维持 PASS；TC-212A 补图引用 3 张未落盘（需补证），执行文本采信（裁决 A-6 未闭合） | 同上 | 清除后回对话看横幅/规则模式标识；语音钮随之置灰 |
| AUX-AC-03 | 设置→通知→关闭到期提醒 → 通知与补报停止；到期数据查询仍可用（`REQ-AUX:96` §7；§2 通知组） | 自动化 + 设备 | 自动化：`test/notify/alert_orchestrator_test.dart:212`、`test/settings/settings_test.dart:96`；设备：`B6-RESULTS:46` TC-B6-108 PASS（关闭期 0 通知 0 补报；查询照常；重开不补发） | **未执行-NOT-RUN · TC-B8-212B 未执行** | **PASS · TC-B8-212B②（补测）**：到期提醒关→建 D+2 物品扫描 0 通知 0 补报；重开无补发（`retest-212b-master-off.png`/`retest-212b-master-reon.png`/`retest-212b-master-off-notify-count.txt`）；关闭期查询可用未单独断言（批 6 TC-B6-108 同码采信） | `settings_page.dart` 批 7 改；批 6 设备证据早于该改动；notify 逻辑未改 | 关闭→创建 D+2 物品→扫描无通知/无补报→数据中心查询仍在→重开 |
| AUX-AC-04 | 显示单位=kg → 设置→瘦了么→切换单位为斤 → 历史记录不重算，按新单位换算显示；对话卡片单位口径同步（`REQ-AUX:97` §7；B1.2/B1.7） | 自动化 + 设备 | 自动化：`test/settings/settings_test.dart:113`、`:142`；设备：`B3-CYCLE:20` 项 3 PASS（切斤/不重算/锚点）、`B3-CYCLE:21` 项 4（体重按斤换算显示） | **未执行-NOT-RUN · TC-B8-212B 未执行** | **PASS · TC-B8-212B①（补测）**：公斤→斤：历史克数不重算、按斤换算显示（135.0 斤=67.5kg、录入单位保留）→切回公斤（`retest-212b-unit-jin.png`）；对话卡片单位同步由批 3 项 4 同码采信 | `settings_page.dart` 批 5/6/7 均有改动；批 3 设备证据早于这些改动 | 切斤→数据中心体重列表换算→切回 kg；历史克数不变；对话体重查询卡单位同步 |
| AUX-AC-05 | 有四模块数据 → 导出 App 备份 → JSON 信封含 expiry/ledger/todo/weight 数据与偏好键；不含密钥（OV-7）（`REQ-AUX:98` §7；§2 数据组） | 自动化 + 设备 | 自动化：`test/settings/export_channels_test.dart:92`、`:118`、`:138`、`:264`、`:276`、`test/storage/clear_journal_test.dart:440`（12 键）、`test/settings/data_group_export_test.dart:105`；设备：`B7-RESULTS:18-23` TC-101/102/103/105/106 PASS（12 键逐键、无密钥、文件逐字节一致、无 key 可导出） | **本轮实测-PASS · TC-B8-104**（D-B7-03 关闭） | 维持 Phase 2 判定 | `backup.dart`/`storage_service.dart`/`settings_page.dart` 批 7 改；D-B7-03 修复（分享取消文案）在本批构建上必须复验 | 分享“成功”子项若 AVD 无可用分享目标，记 BLOCKED（无目标）；取消/失败/剪贴板/SAF 必须断言 |
| AUX-AC-06 | 有四模块数据 → 清空全部数据→确认 → 四模块清空、密钥清除、临时态清理；成功后各域空态如实；取消则全保留（`REQ-AUX:99` §7；§2 AD-014） | 自动化 + 设备 | 自动化：`test/settings/data_group_clear_test.dart:151`、`:191`、`:212`、`test/storage/clear_journal_test.dart:187`（J1）、`:601`（J12 偏好保留）、`test/storage/export_clear_queue...`；设备：`B7-RESULTS:28` TC-206/209 PASS*（含 D-B7-02 数据中心陈旧）、`B7-RESULTS:65-70` AD-014 实证 | **本轮实测-PASS · TC-B8-102（最终构建修复后）**；B-修1 上曾 FAIL（D-B8-02），修复复验 PASS，残余写失败 P3 接受 | 维持 Phase 2 判定 | D-B7-02 修复要求“清空→数据中心即时归零”；批 7 设备证据在同代码但有 D-B7-02 缺陷 | 清空前必须先访问数据中心建立缓存（缺陷复现前提）；确认后不重启直接看四域=0；偏好保留；重启仍空 |
| AUX-AC-07 | 清空全部数据时点取消 → 无任何数据变更（`REQ-AUX:100` §7；OV-6） | 自动化 + 设备 | 自动化：`test/settings/data_group_clear_test.dart:151`；设备：`B7-RESULTS:29` TC-207 PASS（无任何变更） | **本轮实测-PASS · TC-B8-103①②**（③故障注入 BLOCKED，可选子项） | 维持 Phase 2 判定 | 同上；取消路径是 D-B7-02 的反向断言（不得误刷新成空/失败态） | 在数据中心已缓存态下取消；四域计数/列表原样 |
| AUX-AC-08 | 有 200+ 条账目 → 数据中心→账目 → 可分页/筛选浏览；无卡顿到不可用（性能目标，真机证据在测试阶段）（`REQ-AUX:101` §7；§3） | 自动化 + 设备 + 性能 | 自动化：`test/data_center/data_center_test.dart:125`、`:177`；设备：`B3-CYCLE:23` 项 6（20/页翻页+筛选）、`B7-RESULTS:17` TC-005（203 条大库）、`B1-HANDOFF:16-22` 性能基线（profile） | **本轮实测-部分(缺项)**：性能面 TC-B8-301/303 PASS、TC-302 BLOCKED；分页/筛选回归 TC-B8-216 未执行 | **PASS（升，原部分）· TC-B8-216①（补测）**：分页 20 条+「上拉加载更多」+月份/收支/分类 chips（`retest-216-ledger-paging.png` 目验）；性能面 TC-301/303 PASS、TC-302 帧量化口径不可达（BLOCKED 登记），定性「无明显卡顿到不可用」维持 | 批 7 改 settings/storage，未改 data_center 分页；批 8 D-B7-02 修复会改 data_center 刷新，必须回归 | 分页/筛选功能面 + 性能面（Wave3）；性能基线为 profile 包，release 对照仅趋势（见缺口 G-03） |
| AUX-AC-09 | 库中物品被 agent 记错分类 → 数据中心→物品详情查看 → 完整字段可见；页内无编辑按钮（只读）；有引导回对话修改的入口（`REQ-AUX:102` §7；§3） | 自动化 + 设备 | 自动化：`test/data_center/data_center_test.dart:308`；设备：`B3-CYCLE:25` 项 8（账目只读详情；物品同构） | **未执行-NOT-RUN · TC-B8-216 未执行** | **PASS · TC-B8-216②③（补测）**：物品/账目详情只读+回对话入口（`retest-216-ledger-paging.png` 同轮；详情页为执行文本采信） | `data_center` 批 4 后未改（D-B7-02 修复只动刷新）；批 3 设备证据为账目详情，物品同构 | TC 内抽物品详情：完整字段、无编辑/删除、有“到对话修改” |
| AUX-AC-10 | 某模块存储结构损坏 → 打开数据中心对应域 → 显示读取失败态，不伪装空库；其他域正常（`REQ-AUX:103` §7；§3） | 自动化 + 设备 | 自动化：`test/data_center/data_center_test.dart:233`、`test/data_center/data_center_retry_test.dart:105`、`:148`、`test/core_logic/storage_layer_test.dart:254`；设备：`B3-CYCLE:27` 项 10 PASS、`B6-RESULTS:66` TC-B6-207（账目块失败/其余正常） | **未执行-NOT-RUN · TC-B8-216 未执行** | **PASS · TC-B8-216④⑤⑦（补测）**：ledgerEntries 注入非列表值→账目域「读取失败」不伪装空库、其余域正常；还原后 210 恢复（`retest-216-corrupt-dc.png`/`retest-216-restored.png`/`retest-216-corrupt-d2.txt`） | `storage_service.dart` 批 7 大改；批 3/6 设备证据早于该改动；607 绿基线含损坏态用例 | root 推送损坏信封前必须留底；还原后冷启动复核四域 |
| AUX-AC-11 | 冷启动 → 第一屏为对话主界面；无今日总览页、无模块抽屉、无底部多 tab（`REQ-AUX:104` §7；§4/§5 AD-006） | 自动化 + 设备 | 自动化：`test/app_smoke_test.dart:21`；设备：所有批次冷启动截图（`B1-HANDOFF` 01、`B4-CYCLE` 01/18、`B6-RESULTS:20`、`B7-RESULTS:14`） | **本轮实测-PASS · TC-B8-201** | 维持 Phase 2 判定 | 批 7 改 chat_page 顶栏；新构建首屏必须重验 | 同 TC 核设置/数据中心入口（AUX-AC-12） |
| AUX-AC-12 | 对话界面找设置/数据中心入口 → 两入口固定可达，无需先发消息（`REQ-AUX:105` §7；§4） | 自动化 + 设备 | 自动化：`test/data_center/data_center_test.dart:271`（四入口）；设备：`B3-CYCLE:18-30`（设置/数据中心可达）、`B7-RESULTS:31` TC-301（顶栏溢出菜单） | **本轮实测-PASS · TC-B8-201** | 维持 Phase 2 判定 | 批 7 改 chat_page 顶栏，入口位置可能变化 | 首屏不发消息即可打开两入口 |
| AUX-AC-13 | 设置→通知→「准时提醒」授权引导 → 跳系统「闹钟和提醒」特殊权限页；返回后授权状态如实更新；未授权时到期提醒仍按当日送达承诺执行（`REQ-AUX:106` §7；AF-1） | 自动化 + 设备 | 自动化：`test/settings/exact_alarm_feedback_test.dart:96-138`、`:147`、`:161`、`:203`、`test/settings/notify_permission_row_test.dart:44`；设备：`B6-RESULTS:82` TC-B6-304 PASS、`B6-RESULTS:93-98` 304R PASS（中性文案）、`B6-RESULTS:83-86` 305/306/308 | **未执行-NOT-RUN · TC-B8-212B 未执行** | **PASS · TC-B8-212B③（补测）**：准点行跳系统「闹钟和提醒」、返回未授权如实、无红色误报（`retest-212b-exact-jump.png`/`retest-212b-exact-return.png`）；未授权不影响当日送达由 TC-B8-214 同构建佐证 | `settings_page.dart` 批 7 改；批 6 设备证据早于该改动；exact alarm 逻辑未改 | 行跳转、返回状态如实、未授权不影响当日送达（TC-B8-214 佐证）；真机 ROM 路径归 RDM `NR-D9` |
| AUX-AC-14 | 四模块各有数据 → 设置→数据→「清空账目」→强确认（另三行同构抽测一行）→ 仅对应模块数据清空，其余模块与密钥不受影响；各模块随后空态如实；取消则全保留；设置页不出现「清空对话历史」入口（`REQ-AUX:107` §7；AD-010②/AD-012③④） | 自动化 + 设备 | 自动化：`test/settings/data_group_clear_test.dart:136`、`:172`、`test/storage/data_clear_module_test.dart:165`、`:183`、`:198`、`:212`、`test/chat/chat_clear_history_test.dart:132`（反向断言）；设备：`B7-RESULTS:24-27` TC-201/202/203/204/205 PASS*（数据中心陈旧归 D-B7-02）、`B7-RESULTS:31` TC-301 反向断言 | **本轮实测-PASS · TC-B8-101**（四域逐例即时归零；D-B7-02 关闭） | 维持 Phase 2 判定 | D-B7-02 修复要求“模块清空→数据中心即时归零”；批 7 设备证据在同代码但有 D-B7-02 缺陷 | 四行逐个执行；每行前先访问数据中心建立缓存；清后不重启直接看 0；其余三域+密钥+对话不变；设置页无“清空对话历史” |
| AUX-AC-15 | 全新安装、未手动选过主题档；系统深色开启 → 冷启动后设置→显示→主题档位=「跟随系统」；界面按系统深色呈现（`REQ-AUX:108` §7；§2.1 AD-012⑥） | 自动化 + 设备 | 自动化：`test/theme/theme_mode_test.dart:60`、`:103`、`test/app_smoke_test.dart:33`；设备：`B4-CYCLE:25` 项 1 PASS（亮度 33.4/#111111 75.7%；档位=跟随系统） | **本轮实测-PASS · TC-B8-201** | 维持 Phase 2 判定 | `theme/` 自批 4 后未改；但批 8 用 pm clear 全新态 + 新构建，首屏必核默认档 | 系统深色在 Wave0 设置；API 26/28 无系统深色，见 API 计划 |
| AUX-AC-16 | 任意档位 → 设置→显示→主题→手动选「深色」，再选「浅色」→ 选深色后对话/设置/数据中心即时呈深色，无需重启；选浅色即时回浅色；档位显示与所选一致（`REQ-AUX:109` §7；§2.1） | 自动化 + 设备 | 自动化：`test/theme/theme_mode_test.dart:176`、`test/settings/settings_theme_row_test.dart:82`；设备：`B4-CYCLE:26` 项 2 PASS（三视图即时切换） | **本轮实测-PASS · TC-B8-213** | 维持 Phase 2 判定 | `theme/` 自批 4 后未改；新构建仍须回归（设置页批 7 改） | 三视图（对话/设置/数据中心）都要看；不只设置页 |
| AUX-AC-17 | 档位=跟随系统 → 系统深↔浅切换（应用不重启）→ 应用界面随系统切换同步呈深/浅；档位保持「跟随系统」不变（`REQ-AUX:110` §7；§2.1） | 自动化 + 设备 | 自动化：`test/theme/theme_mode_test.dart:145`；设备：`B4-CYCLE:27` 项 3 PASS（uimode night yes/no 双向实时） | **本轮实测-PASS · TC-B8-213** | 维持 Phase 2 判定 | 同上 | 用 `adb shell cmd uimode night yes/no`；切回跟随档再验 |
| AUX-AC-18 | 手动选「深色」→ 完全退出应用后冷启动 → 界面仍呈深色，档位仍=「深色」；保持手动所选档，不重置为默认跟随系统（`REQ-AUX:111` §7；§2.1） | 自动化 + 设备 | 自动化：`test/theme/theme_mode_test.dart:91`、`:216`；设备：`B4-CYCLE:28` 项 4 PASS（force-stop 冷启动仍深色；档位持久） | **本轮实测-PASS · TC-B8-213** | 维持 Phase 2 判定 | 同上 | force-stop 冷启动；同时核首帧不闪白（可录屏抽帧） |

**AUX 小计（Phase 3）**：18 = 本轮实测-PASS 18（01~18 全量）+ 部分 0 + FAIL 0 + NOT-RUN 0 + 采信 0 + NOT-VERIFIED 0 + BLOCKED 0 + N/A 0。（Phase 2 为 12 PASS + 1 部分（08）+ 5 NOT-RUN（03/04/09/10/13）；补测轮 5 条 NOT-RUN 全部改判 PASS、AUX-08 缺口（分页/筛选回归）闭合升 PASS。）

---

## 5. PRO 域（15 条）

| AC | 一句话判据（需求出处） | 验证手段 | 批 0~7 已验证据（文件+行/TC） | 批 8 去向 | Phase 3 判定（qa-b8-phase3 · 补测轮） | 采信依据（版本/影响面） | 风险与备注 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| PRO-AC-01 | 通知权限已授予、未授准点权限；有物品剩 3 天（阈值 7）→ 到达档位后当日观察 → 当日收到本地通知：含物品名与“还剩 3 天”口径；漂移≤1h（`REQ-PRO:87` §5；§1.2） | 自动化 + 设备 | 自动化：`test/notify/notify_copy_test.dart:19`、`test/notify/alert_orchestrator_test.dart:94`、`:115`、`test/notify/dnd_window_test.dart:188`；设备：`B6-RESULTS:41` TC-B6-103R PASS（channel=expiry_reminder、icon、actions=1、shade “还剩 3 天到期”）、`B6-RESULTS:64` TC-B6-205 | **本轮实测-PASS · TC-B8-214** | 维持 Phase 2 判定 | notify 域最后改于批 6（`bc7c92b`）；批 7 未触 notify；新构建仍须回归（设置页/通知权限行有改动） | 准点权限保持未授权（默认档）；DND 关闭；shade 先清空；AVD 漂移不作分钟级断言 |
| PRO-AC-02 | 同一物品已触发 3 天档 → 再次到达同档（如重进应用）→ 不重复提醒（alerted 去重生效）（`REQ-PRO:88` §5；§1.1） | 自动化 + 设备 | 自动化：`test/notify/alert_orchestrator_test.dart:94`；设备：`B6-RESULTS:42` TC-B6-104 PASS（3 轮重扫不重发）、`B6-RESULTS:43` TC-B6-105（跨档恰一条） | **本轮实测-PASS · TC-B8-214**（3 次重扫不重发） | 维持 Phase 2 判定 | 同上 | 用 dumpsys 计数 + 流内卡片唯一双证 |
| PRO-AC-03 | 收到到期通知 → 点击通知 → 进入对话，消息流呈现该物品卡片（含剩余天数与可执行动作）（`REQ-PRO:89` §5；§1.2 通知点击） | 自动化 + 设备 | 自动化：`test/chat/notify_chat_test.dart:198`、`:250`、`test/chat/notify_cold_start_test.dart:91`；设备：`B6-RESULTS:44` TC-B6-106 PASS（热路径落点）、`B6-RESULTS:89` TC-B6-311（冷启动落点）、`B6-RESULTS:45` TC-B6-107（已删降级） | **本轮实测-PASS · TC-B8-214**（热路径落点） | 维持 Phase 2 判定 | 同上 | 本 TC 做热路径；冷启动落点/已删降级可用批 6 证据（同代码） |
| PRO-AC-04 | 收到到期通知 → 点通知动作「知道了」→ 该物品写 ackAt；不再出现在待处理提醒；台账保留（动作按钮不可用设备上，点通知进对话执行同语义）（`REQ-PRO:90` §5；§1.2 动作按钮） | 自动化 + 设备 | 自动化：`test/notify/background_ack_test.dart:78`、`:92`、`:103`、`:139`、`test/notify/notification_response_test.dart:21`、`:31`、`:41`、`:52`；设备：`B6-RESULTS:87` TC-B6-309 PASS（动作点击不开应用、ackAt 落库、台账保留） | **有效历史证据采信** | 维持 Phase 2 判定 | notify 域自批 6 未改；批 7 未触 notify；批 6 设备证据在同代码上 PASS | 【真机】动作按钮折叠/不可达归 RDM `NR-D6`；AVD 标准 shade 已证 |
| PRO-AC-05 | 通知权限被拒（全渠道静默）→ 到达档位 → 无任何通知；档位置位照常（不补发历史档位）；下次打开对话内呈现待提醒集合，不谎称已通知；一次性“去系统设置开启通知”引导，再次被拒不反复索权（`REQ-PRO:91` §5；§1.4） | 自动化 + 设备 | 自动化：`test/notify/alert_orchestrator_test.dart:232`、`:257`、`:437`、`:461`、`:480`、`test/settings/notify_permission_row_test.dart:44`；设备：`B6-RESULTS:79-81` TC-B6-302/303 PASS（首次弹窗、拒绝静默+一次性引导、恢复授权、不补发） | **有效历史证据采信** | 维持 Phase 2 判定 | notify/permission 代码自批 6 未改；批 6 设备证据在 build `341db5c6` 同代码；批 7 只改 settings_page（权限行由 TC-B8-212B 回归） | 【真机/API 档位】ROM 首次/永久拒绝差异归 RDM `NR-D2`；API 26~32 无运行时权限，见 API 计划 |
| PRO-AC-06 | 免打扰 22:00–08:00 开启 → 档位在此时段到达 → 不弹通知；静默计数；解除后经下一个扫描窗口送达（不承诺解除即达）；时段内打开应用立即可见（`REQ-PRO:92` §5；§1.4） | 自动化 + 设备 | 自动化：`test/notify/dnd_window_test.dart:83`、`:98`、`:112`、`:124`、`:138`、`:165`、`:188`、`:225`、`test/notify/alert_orchestrator_test.dart:591`、`:628`；设备：`B6-RESULTS:61-62` TC-B6-202/203 PASS | **有效历史证据采信** | 维持 Phase 2 判定 | notify 域自批 6 未改；202/203 设备 PASS；204（窗内终局不提前）为批 6 登记“采信口径”，**设备面未单独复现** | 【真机】Doze/省电下触发源②③漂移归 RDM `NR-D7`；204 的 AC 子断言只有逻辑+代码审查，不冒充设备 |
| PRO-AC-07 | 提醒总开关关闭 → 档位到达 → 无通知无补报；主动查询到期数据照常可用（`REQ-PRO:93` §5；§1.4） | 自动化 + 设备 | 自动化：`test/notify/alert_orchestrator_test.dart:212`、`test/settings/settings_test.dart:96`；设备：`B6-RESULTS:46` TC-B6-108 PASS | **未执行-NOT-RUN · TC-B8-212B 未执行** | **PASS · TC-B8-212B②（补测）**：总开关关→0 通知 0 补报、重开不补发（`retest-212b-master-off-notify-count.txt`：0/0）；查询照常由批 6 TC-B6-108 同码采信 | `settings_page.dart` 批 7 改；批 6 设备证据早于该改动；notify 逻辑未改 | 与 AUX-AC-03 同 TC；关闭期创建 D+2 物品→扫描→无通知/无补报→查询仍在→重开 |
| PRO-AC-08 | 当日未进入过（简报开关开，默认）→ 当日首次打开 → 主动收到今日简报卡片：四块数据与 project F9.3 口径一致（`REQ-PRO:94` §5；§2.2 方案 A AD-008） | 自动化 + 设备 | 自动化：`test/agent/briefing_test.dart:137-329`、`test/chat/notify_chat_test.dart:279`、`test/chat/briefing_render_test.dart:76`；设备：`B6-RESULTS:39` TC-B6-101R PASS（四块空库）、`B6-RESULTS:65` TC-B6-206（非空对账） | **本轮实测-部分(缺项)**：空库四块由 TC-B8-201 覆盖；非空对账/换日 TC-B8-215 未执行 | **PASS（升，原部分）· TC-B8-215（补测）**：D+1 简报四块全且逐值对账成立——物品 0/2/4（管理中=总数 4）、今日记账 95.00/2 笔=seed 两条 2026-11-26 账目 60+35（`retest-216-ledger-paging.png` 逐条可见）、待办 今日 1/逾期 1、体重 上次 67.5/今天没记/±0.0；同日重启不重播（`retest-215-briefing-d1.png`/`retest-215-briefing-expanded.png`/`retest-215-no-replay.png`）；偏差登记项「今日记账口径」已核对无偏差 | `briefing.dart`/`chat_controller.dart` 批 6 改；批 7 未触简报；新构建仍须回归 | 空库首进由 TC-B8-201 顺带；非空四块需造数+换日（时间哨兵 TC-B8-220） |
| PRO-AC-09 | 当日已播报过 → 当日再次冷启动 → 不重复播报（`REQ-PRO:95` §5；§2.2 频控） | 自动化 + 设备 | 自动化：`test/chat/notify_chat_test.dart:321`、`:357`、`test/agent/briefing_test.dart:379`；设备：`B6-RESULTS:40` TC-B6-102R PASS、`B6-RESULTS:47` TC-B6-109（开关关/重开不补发） | **本轮实测-PASS · TC-B8-201**（同日二次冷启动不新增） | 维持 Phase 2 判定 | 同上 | 同日二次冷启动/重进，流内简报仍只有一条 |
| PRO-AC-10 | 某模块数据损坏（如账目结构非法）→ 触发简报 → 对应块如实标读取失败，其余块正常；不伪装为 0（`REQ-PRO:96` §5；F9.5） | 自动化 + 设备 | 自动化：`test/agent/briefing_persisted_test.dart:66`、`:95`、`test/agent/briefing_test.dart:355`；设备：`B6-RESULTS:66` TC-B6-207 PASS（账目块失败、其余正常、不伪装 0） | **未执行-NOT-RUN · TC-B8-216 未执行** | **PASS · TC-B8-216⑥（补测）**：D+2 简报账目块「读取失败」、其余块正常、不伪装 0（`retest-216-corrupt-briefing.png`） | `storage_service.dart` 批 7 大改；批 6 设备证据早于该改动；607 绿基线含损坏块用例 | 与 AUX-AC-10 同一次注入；恢复信封后复核四域；简报需换日/清频控键才触发，按 TC 内说明 |
| PRO-AC-11 | 任意 → 观察一周正常使用 → 除到期提醒/补报/简报外无任何 agent 主动消息（无催办/营销）（`REQ-PRO:97` §5；§4 主动能力边界） | 设备（长观察） | 设备：`B6-RESULTS:67` TC-B6-208 PASS（加速代理 2~3 天，43 条 agent 消息逐条归类）；完整 7 天 **NOT-RUN**（`B6-PLAN:253` §7.3） | **待验-NOT-VERIFIED（完整 7 天观察）** | 维持 NOT-VERIFIED（完整 7 天观察） | 加速代理 + 逻辑层 persona 边界测试只能证明 2~3 天窗口；完整一周未执行 | 【缺口 G-09】非产品失败；需时间预算或真机长驻观察；不得把 2~3 天代理写成 7 天 PASS |
| PRO-AC-12 | 有物品被“先别提醒”后到期 → 到期后观察 → 经扫描窗口/当日送达收到一次终局提示（含物品名，不承诺到期时刻准点），随后按 handled 归档退出统计与提醒（`REQ-PRO:98` §5；§1.1） | 自动化 + 设备 | 自动化：`test/notify/alert_orchestrator_test.dart:661`、`test/agent/persisted_data_test.dart:172`；设备：`B6-RESULTS:64` TC-B6-205 PASS（终局恰 1 条、handledAt 写入、重扫幂等） | **有效历史证据采信** | 维持 Phase 2 判定 | notify/expiry 自批 6 未改；批 6 设备证据在同代码上 PASS | 真实时间跳变伪影已在批 6 登记；本 AC 不再重跑，保留历史证据 |
| PRO-AC-13 | 已在系统特殊权限页授予准点权限 → 到达档位设定时点 → 按准点送达通知；权限被撤销后自动回落当日送达，无报错、不丢档位（`REQ-PRO:99` §5；§1.2 两档） | 自动化 + 设备 | 自动化：`test/notify/alert_orchestrator_test.dart:137`、`:174`、`:312`、`:333`、`test/notify/notify_payload_test.dart:86`；设备：`B6-RESULTS:83-86` TC-B6-305/306/308 PASS（预排 4 条 exact、08:00 准点、撤权回落当日送达） | **有效历史证据采信** | 维持 Phase 2 判定 | notify 域自批 6 未改；批 6 设备证据在 build `341db5c6`/`b55c50b3` 同代码 | 【真机】ROM 特殊权限页/自启动/电池白名单差异归 RDM `NR-D9`/`NR-D5`；AVD 已证预排/取消/撤权 |
| PRO-AC-14 | 用户强制停止应用 → 强停期间到达档位，随后重新手动打开 → 强停后至下次手动打开前无任何提醒（系统 stopped state，非缺陷）；再次打开后当前待提醒集合可见、提醒排程恢复；不补发历史档位（`REQ-PRO:100` §5；§1.4 强停边界） | 自动化 + 设备 | 设备：`B6-RESULTS:88` TC-B6-310 PASS（stopped state、强停期无提醒、重开当前档可见、排程恢复） | **有效历史证据采信** | 维持 Phase 2 判定 | notify 域自批 6 未改；批 6 设备证据在 Android 16 AOSP 同代码 | 【真机】ROM 强停/清 PendingIntent 差异归 RDM `NR-D10`；系统行为边界，不判产品 FAIL |
| PRO-AC-15 | 未配置 LLM key（或规则模式）→ 当日首次进入对话 → 仍收到今日简报卡片：本地聚合数据+固定模板引导句；不因无 key 缺席或降级为纯文字缺失数据（`REQ-PRO:101` §5；§2.1 AD-010①） | 自动化 + 设备 | 自动化：`test/chat/notify_chat_test.dart:279`、`test/agent/briefing_test.dart:393`、`test/chat/briefing_render_test.dart:76`；设备：`B6-RESULTS:39` TC-B6-101R PASS（无 key 简报+引导句 pageHint）、`B6-RESULTS:20` 初测 D-B6-05 修复前 FAIL | **本轮实测-PASS · TC-B8-201**（无 key 简报+引导句） | 维持 Phase 2 判定 | 简报/引导句修复在批 6；批 7 未触；新构建首进必须无 key 验证（在 key 注入前） | 本 AC 的无 key 半由 TC-B8-201 首进覆盖；TC-B8-215 同时覆盖非空四块与同日频控 |

**PRO 小计（Phase 3）**：15 = 本轮实测-PASS 8（01/02/03/07/08/09/10/15）+ 部分 0 + FAIL 0 + NOT-RUN 0 + 采信 6（04/05/06/12/13/14）+ NOT-VERIFIED 1（11）+ BLOCKED 0 + N/A 0。（Phase 2 为 5 PASS + 1 部分（08）+ 2 NOT-RUN（07/10）；补测轮 2 条 NOT-RUN 改判 PASS、PRO-08 非空四块对账成立升 PASS。）

---

## 6. 缺口清单（供主理人派修复或补证）

> 标记原则：`P1` 阻塞 AC 按原文验收；`P2` 影响证据完整性/交付材料；`P3` 登记性。真机项不因“没有真机”降级为 N/A。

| 编号 | 级别 | 缺口 | 证据/现状 | 建议处置 |
| --- | --- | --- | --- | --- |
| G-01 | **已关闭（原 P1，批 8 补齐）** | `TOOL-AC-20` 的 `kit.lunar` 未注册冲突：批 8 已实现并注册 `kit.lunar`/`kit.kinship`（工具 35→37），不缩水 AD-009 的“八族纳入首期” | `DECISIONS` AD-016；`test/agent/tool_registry_test.dart:65/74/75`（在册断言）；`test/agent/kit_lunar_kinship_tools_test.dart`（22 例）；设备 `39-tc-kit-lunar-ok.png`、`38-tc-kit-lunar-invalid-kinship.png`；B-修1 复验 lunar 正常/2-30 表外 | 关闭。TOOL-AC-20 转本轮实测-PASS（表外失败卡无截图，文本采信，P3 证据）；最终 B-修2 delta 为 storage clearAll，不影响 kit 路径 |
| G-02 | **已关闭（原 P2，AD-015 已补登）** | 派发简报引用 AD-015 而 `DECISIONS` 当时无该条 | `DECISIONS:21` AD-015（性能登记口径）；`DECISIONS:22` AD-016（kit 补齐） | 关闭；性能判定按 AD-015：无 ANR/白屏>2s/>30% 劣化迹象即 PASS 并记实测值，构建模式差异并列 |
| G-03 | P2（基线可比性） | 性能基线（冷启动 3203ms/janky 19.4%/p99 550ms/PSS 134MB）来自批 1 **profile 包**；批 8 计划用 **release** 包复测，构建模式不同 | `B1-HANDOFF:24-28` 明确“profile 包”；`B1-HANDOFF:16-22` 数据；`DISPATCH-qa-b8.md:46` 要求对照 | Wave3 并列展示并注明构建模式差异；>30% 只作趋势告警，先复核再立案；如需严格对照，追加一次同 profile 构建或改口径 |
| G-04 | P3（设备注入） | `CHAT-AC-13`/`TOOL-AC-24` 的写盘失败在 release 设备面不可注入，仅有逻辑/组件级证据 | `B5-RESULTS:26` TC-B5-404 同口径；`tool_executor_test.dart:342`、`persisted_data_test.dart:117`、`result_card_test.dart:76` | 保留逻辑级采信；若批 8 授权 root 只读注入，在 TC-B8-103 顺带观察；不把组件级写成设备 PASS |
| G-05 | P3（测试资产） | `CHAT-AC-12`（确认问句未决时发无关新消息）无自动化用例，仅设备计划 TC-B8-208A | 全仓无 `CHAT-AC-12` 引用；`tool_flow_test.dart:149` 只测“未同意前不删” | TC-B8-208A 设备取证；后续补 widget 用例钉 pending 状态 |
| G-06 | P2（测试资产） | 工具层多个 AC 无工具级/呈现级专测：`TOOL-AC-04/07/08/10/11/12/15/16/22/23/25`（部分有仓储级/L1 级覆盖：10/11/12/13） | 各 AC 行“已验证据”列；`todo_tools.dart`/`ledger_tools.dart`/`expiry_tools.dart` 实现存在但测试只到仓储/注册表 | 批 8 Wave2 以设备 TC 抽样补证；后续在 `test/agent/` 补工具级用例（至少 AC-04/07/22/23/25） |
| G-07 | P2（测试资产） | `CHAT-AC-14/15` 无直接自动化断言（14 只有注释口径；15 只有 kit BMI 中性测试，非体重趋势） | `agent_loop.dart` 注释；`kit_tools_test.dart:112`；`ai/prompts.dart:32` | TC-B8-210/211 设备抽样；后续补 persona/统计口径断言（可用固定模板/禁用词表） |
| G-08 | P3（证据完整性） | `CHAT-AC-18` 复制内容无断言；现只有批 1 长按截图（文件名与内容不符）/批 2 DOM 选择态 | `B1-HANDOFF:38-46` D-02；`B2-HANDOFF:71` ⑧ | TC-B8-219 设备长按→系统菜单→复制→粘贴核对；MCP 不可达则 BLOCKED |
| G-09 | P3（时间预算） | `PRO-AC-11` 完整 7 天观察 NOT-RUN；批 6 只有 2~3 天加速代理 | `B6-RESULTS:67`；`B6-PLAN:253` | 保留 NOT-VERIFIED；如需收口，安排真机/AVD 长驻一周观察（非本批阻塞） |
| G-10 | P1（环境/真机） | 语音设备面 8 条 AC BLOCKED（22/23/24/29/30/32/33/34）；宿主声音→AVD 麦克风被 macOS TCC 封死 | `B5-RESULTS:51-67`；`B5-PLAN:204-210` NR-1 | 真机走查解除（RDM `NR-D1`）；本团不要求用户真机；不以 mock 冒充设备实测 |
| G-11 | P3（证据时效） | 批 1 的 AC-03/19/21 设备证据早于批 3~7；批 1 G-06 长期缺口（空白发送/草稿/长文本无截图） | `B1-HANDOFF:38-46`；`B1-HANDOFF:16-22` | TC-B8-202/203 重新取证，关闭 G-06 的三项 |
| G-12 | P3（真机） | AF-5 长 JSON 剪贴板只证 AVD（40,576 字符逐字节一致）；真机 ROM 截断/丢失未验 | `B7-RESULTS:22` TC-105；`B7-RESULTS:37-46` AC 终判 | RDM `NR-D4` 真机执行；文件通道为兜底 |
| G-13 | P3（API 档位） | minSdk 26~target 36 代表档位未实跑；API 26/28 arm64 系统镜像可用性未核 | 本周期 `API-LEVEL-PLAN.md` §三 | 只登记不执行；现场 `sdkmanager --list` 核镜像；无镜像则登记“本机不可建”，不用 x86 硬凑 |
| G-14 | P2（交付证据） | 视觉证据欠账：批 1/2 部分截图未做 L1；L2 人眼级在批 3 后补做 | `B1-HANDOFF:29-36`；`B3-CYCLE:35-58` | 批 8 新证据一律 L1（或 L1+L2）；旧证据不冒充新图；暗色/深色重点项在 TC-B8-213 重拍 |

**Phase 2 缺口状态（2026-11-25）**：

- **G-01/G-02 关闭**（kit 补齐 AD-016；AD-015 补登）。
- **G-04 保留**：`CHAT-AC-13`/`TOOL-AC-24` 仅逻辑级采信；TC-103③ 的存储只读注入未执行（BLOCKED）。
- **G-05 保留**：`CHAT-AC-12` 无自动化用例，且 TC-208A 未执行 → 本轮无法取证。
- **G-06 未缓解**：`TOOL-AC-04/07/08/10/11/12/15/16/22/23` 既无工具级测试也未做设备 TC（TC-207/208A/208B/209/210/211④ 未执行）；`TOOL-AC-25` 已有设备实测但无专测。
- **G-07 部分缓解**：`CHAT-AC-14` 由 TC-211① 设备覆盖；`CHAT-AC-15`（TC-210）未执行，仍缺直接断言。
- **G-08 保留**：TC-219 系统复制菜单已证，但 MCP 剪贴板读取为空 → 复制内容 BLOCKED；卡片展开未执行。
- **G-09 保留**：`PRO-AC-11` 7 天观察仍 NOT-VERIFIED。
- **G-10 保留**：语音 8 条 BLOCKED，移交 RDM `NR-D1`~`NR-D3`。
- **G-11 部分关闭**：TC-202/203 已在设备补证空白发送、超限与键盘 inset；草稿往返仅有执行文本（无截图），长文本 2000 精确边界仅逻辑级。
- **G-12/G-13 不变**（真机剪贴板、API 档位均为移交项）。
- **G-14 部分缓解**：本轮新证据以 L1 为主，但 `TC-212A/217A/219` 无截图、kit 修复后复验无截图；已登记为证据缺口（见 `RESULTS.md §七`）。
- 新增登记 **G-15（P2 覆盖缺口）**：Wave2-B/C 12 个 TC 未执行 → 36 条 AC 为 NOT-RUN，其中工具主链（记账/删除/物品/待办/体重）与 D-B8-01 parser 修复同路径，最终构建未复跑；归交付门阻断项。

**Phase 3 缺口状态（qa-b8-phase3 · 2026-11-25，补测轮后）**：

- **G-15 关闭**：Wave2-B/C 12 TC + TC-211④ 已在补测轮全部执行（B-补 `b619d118…` 重装 / B-修3 `b4ec41ee…` / 最终 B-修4 `0a48a8d6…`，`RESULTS.md` §一-R）；36 条 NOT-RUN 全部改判（33 PASS + 3 部分）。
- **G-05 关闭（设备面）**：CHAT-AC-12 由 TC-208A 设备取证（未决期间无关消息→如实应答+确认卡保持可回达+数据不变）；自动化用例仍缺，降级 P3 资产项（随下一批补 widget 用例）。
- **G-06 大幅缓解**：TOOL-AC-02~08/10~12/14~18/22/23 均有设备实测（见 §3 Phase 3 判定列）；工具级/呈现级自动化用例仍缺，降级 P3 资产项。
- **G-07 关闭（设备面）**：CHAT-AC-14（TC-211①，Phase 2）+ CHAT-AC-15（TC-210⑦，Phase 3）均有设备证据；直接自动化断言仍缺（P3）。
- **G-08 关闭**：TC-219②③④ 复制内容核对成功（`retest-219-copy-content.txt`，剪贴板内容与卡逐行一致）+ 卡片展开（`retest-219-card-expand.png`）；首轮 MCP 剪贴板为空的通道限制未复现。
- **G-04 不变**：TC-103③ 存储只读注入窗口不可控，CHAT-AC-13/TOOL-AC-24 维持逻辑级采信。
- **G-09 不变**：PRO-AC-11 维持 NOT-VERIFIED（7 天观察移交）。
- **G-10 不变**：语音 8 条 BLOCKED，移交 RDM `NR-D1`~`NR-D3`。
- **G-11 关闭（Phase 2）+ Phase 3 残留注**：草稿往返/长文本精确边界仍为执行文本+逻辑级（Phase 3 未重测，不回退）。
- **G-14 残留 P3（Phase 3 新增归档缺口）**：§一-R 引用的 **9 张截图未落盘**——`retest-201-fresh-nokey.png`、`retest-avd-online.png`、`retest-206-uncovered-sent/stock/key-question.png`（×3）、`retest-212a-key-typed/saved/cleared.png`（×3）、`retest-217a-voice-grey/pressed.png`（×2）；对应 TC-201 补图/206/212A/217A 按**执行文本采信**并标「需补证」，裁决 **A-6（212A 补图）/A-13（201 空库简报图）未闭合**；kit 最终构建复验 3 图在档（A-1 闭合）。
- 新增登记 **G-16（P3 口径冲突待裁决）**：TOOL-AC-06「多笔语句只取第一笔并说明」（O13；`agent-tools.md:60/133`）与补测实测「两笔均落库、逐笔列出」（AD-007 直接落库语义）冲突；补测输入 "lunch 20 + taxi 15"（英文显式并列）与 AC 前置「午饭 20 打车 15」（中文连读）形式不等价 + CJK 通道限制 → 按偏差登记降级，AC 记部分不记 FAIL；**若裁决认定输入等价则 AC 字面被违反，应升级 FAIL 并立缺陷/修订口径**；交裁决/需求方定（修产品或修订 O13）。

---

## 7. 采信依据汇总（13 条）

> Phase 2 未新增采信、未把采信升级为实测。下列 13 条仍按“历史证据 + 版本/影响面已核”成立；本轮实际执行并通过的 TC 不重复计入本表。**Phase 3（补测轮后）：13 条采信不回退、不新增**；TOOL-AC-21 获补测轮设备佐证（TC-204 恢复后重试成功一次、无重复落库，`retest-204-failed-retry.png`/`retest-204-recovered.png`，其行内「TC-B8-204 顺带观察」项已执行）；TC-103③ 存储注入窗口不可控，CHAT-AC-13/TOOL-AC-24 维持逻辑采信不变。

| AC | 采信对象 | 版本/影响面依据 | 保留限制 |
| --- | --- | --- | --- |
| CHAT-AC-13 | 写盘失败/回滚/失败卡 | `tool_executor.dart` 最后改于批 2（`b366d72`）；`persisted_data.dart`/`result_card.dart` 最后改于批 6（`bc7c92b`）；607 绿基线含 `tool_executor_test:342`/`persisted_data_test:117`/`result_card_test:76` | release 无故障注入，设备面未验（G-04） |
| CHAT-AC-27 | 权限拒绝/就地引导/Kotlin handler | `voice_input.dart`/`voice_permission.dart`/`chat_composer.dart` 最后改于批 5（`965087c`）；`B5-RESULTS:15-17` 设备 PASS（build `10664120`）；后续未触这些文件 | ROM 弹窗/永久拒绝/详情页落点（RDM `NR-D2`/`NR-D3`）；B5-203 权限粘性需冷启动恢复 |
| CHAT-AC-28 | 静音/无效语音的诚实失败 | 语音/ASR 文件自批 5 未改；`B5-RESULTS:48` 真实 ASR 静音设备 PASS；607 绿基线含十错误类 | 真机麦克风采集源/采样率（RDM `NR-D1`）；噪音场景未单测 |
| TOOL-AC-09 | ack 语义（物品仍在台账/统计） | `expiry_tools.dart`/notify 最后改于批 6（`bc7c92b`）；`B6-RESULTS:87` TC-B6-309 设备 PASS；607 绿基线含 ack 用例 | 动作按钮 ROM 差异（RDM `NR-D6`） |
| TOOL-AC-13 | 清除已完成（含窗口外） | `data_clear`/`storage` 批 7 改；`B7-RESULTS:26` 设备 PASS（同日完成数据）；607 绿基线含 `persisted_data_test:241`/`data_clear_module_test:212` | “>7 天窗口外”仅逻辑覆盖，设备数据为同日 |
| TOOL-AC-21 | 重试幂等 | `serial_send_queue.dart`/`tool_executor.dart` 最后改于批 2；`B5-RESULTS:14` 设备重试 PASS；607 绿基线含 6 处用例 | 真 LLM 若再次 tool_call，幂等键必须拦住；TC-B8-204 顺带观察 |
| TOOL-AC-24 | 写盘失败卡 | 同 CHAT-AC-13 | 同 G-04 |
| PRO-AC-04 | 动作 ack/不开应用 | notify 域最后改于批 6；`B6-RESULTS:87` 设备 PASS；607 绿基线含 `background_ack_test`/`notification_response_test` | 动作按钮 ROM 折叠（RDM `NR-D6`） |
| PRO-AC-05 | 拒权静默+一次性引导 | notify/permission 最后改于批 6；`B6-RESULTS:79-81` 设备 PASS；607 绿基线含 unknown≠denied 回归 | API 33+ 运行时权限；ROM 永久拒绝（RDM `NR-D2`）；API 26~32 见 API 计划 |
| PRO-AC-06 | 免打扰外闸+冲刷 | notify 域最后改于批 6；`B6-RESULTS:61-62` 202/203 设备 PASS；607 绿基线含 `dnd_window_test` | 204 窗内终局仅逻辑+代码审查采信（批 6 登记），设备面未单独复现；Doze 真机（RDM `NR-D7`） |
| PRO-AC-12 | ack 后终局一次+归档 | notify/expiry 最后改于批 6；`B6-RESULTS:64` TC-B6-205 设备 PASS；607 绿基线含终局用例 | 时间跳变伪影已登记；不重跑 |
| PRO-AC-13 | 准点预排/送达/撤权回落 | notify 域最后改于批 6；`B6-RESULTS:83-86` 305/306/308 设备 PASS；607 绿基线含预排/对账用例 | 真机特殊权限页/自启动/电池白名单（RDM `NR-D9`/`NR-D5`） |
| PRO-AC-14 | 强停边界 | notify 域最后改于批 6；`B6-RESULTS:88` TC-B6-310 设备 PASS（Android 16 AOSP） | ROM 强停/清 PendingIntent 差异（RDM `NR-D10`）；系统行为边界 |

---

## 8. 变更记录

| 版本 | 日期 | 说明 |
| --- | --- | --- |
| 2026-11-25-1 | 2026-11-25 | 首版：92 条 AC 全量去向（69 本轮实测 / 13 采信 / 0 有据不适用 / 2 NOT-VERIFIED / 8 BLOCKED）；14 项缺口清单；采信依据逐条到文件/提交/测试用例 |
| 2026-11-25-2 | 2026-11-25 | Phase 2（qa-b8-phase2）实测回填：92 条去向改为 31 PASS / 3 部分 / 0 FAIL / 36 NOT-RUN / 13 采信 / 1 NOT-VERIFIED / 8 BLOCKED；TOOL-AC-20 分列（kit 成功/表外/kinship/逻辑测试）并关闭 G-01；G-02 关闭；新增 G-15 覆盖缺口；§9 记录缺陷闭环与证据缺口 |
| 2026-11-25-3 | 2026-11-25 | Phase 3（qa-b8-phase3）补测轮重判：**92 = 67 PASS / 3 部分 / 0 FAIL / 0 NOT-RUN / 13 采信 / 1 NV / 8 BLOCKED**；36 条 NOT-RUN 全部改判（33 PASS + 3 部分：TOOL-01/06/22），原 3 部分升 PASS（CHAT-18/AUX-08/PRO-08）；§2~§5 增设 Phase 3 判定列；D-B8-03/04 修复+两席复核+设备复验关闭（§9.5）；G-15 关闭、G-05/06/07/08 设备面闭合、新增 G-16（O13 口径冲突待裁决）；偏差登记 4 项；建议结论条件 PASS（`RESULTS.md §7.9`） |

---

## 9. Phase 2 判定与缺陷闭环（qa-b8-phase2 · 2026-11-25）

### 9.1 判定摘要

- **92 AC 终态**：31 本轮实测-PASS / 3 本轮实测-部分(缺项) / 0 本轮实测-FAIL(缺陷) / 36 未执行-NOT-RUN / 13 有效历史证据采信 / 1 NOT-VERIFIED / 8 BLOCKED。
- **目验抽检 8 张**：`29`（D-B7-03 中性文案）、`38`/`39`（kit kinship/lunar）、`45`/`46`（通知/落点）、`50`（2000+ 超限）、`57`/`58`（D-B8-02 偏好保留/四域归零）；其余以 `RESULTS.md` 文本、元素树、`dumpsys`、命令输出采信，并在判定中注明“文本采信”。
- **构建绑定**：B-初 `fbcab9d6…`（多数 TC）；B-修1 `e06669d1…`（D-B8-01 后 kit 与 TC-102 首轮）；B-修2 `b619d118…`（最终：TC-102 复验、性能、终态）。受影响路径以最终构建为准；未受影响路径按 `RESULTS §〇` 的“同代码 + 局部 delta”采信，**不写成最终构建重跑**。
- 逐 TC 断言级判定与交付门建议见 `RESULTS.md §七`。

### 9.2 缺陷闭环

| 缺陷 | 级别 | 状态 | 关闭依据 | 保留限制 |
| --- | --- | --- | --- | --- |
| D-B7-02 数据中心进程内陈旧计数 | P2 | **已关闭** | TC-105 写后 205→206 即时；TC-101 四域逐清即时归零（物品/账目/已完成待办/体重）；TC-102 0/0/0/0；TC-103 取消不变。证据 `27/31/32/33/34/35/49/54/58` | 无 |
| D-B7-03 分享取消文案不实 | P3 | **已关闭** | `29` 目验：中性灰“已取消分享。备份已生成，可随时再试。”与红色危险行对比；`28/30` 剪贴板/成功态；③b 失败/不可用仍逻辑级采信 | 分享失败路径设备不可注入（G-04 同族） |
| D-B8-01 流式 tool_calls 空工具名 | P2 | **已关闭** | 修复 + 两席复核 PASS（correct 0 阻断 / testing 5/5 变异红 / 0 残留）；B-修1 上 lunar 正常/表外两句复验无空名失败卡；修复轮 677 测试绿，最终全量 680 绿、analyze 0、守卫双绿 | 修复后复验**无截图**（`38/39` 为初轮图）；最终 B-修2 未重跑 kit，按 storage delta 采信 |
| D-B8-02 清空全部后冷启动重置偏好 | P2 | **已关闭（正常路径）** | 最终构建 `b619d118…`：阈值 30→清空→force-stop 冷启动→仍 30、deviceId 未变、0/0/0/0、AI 行未配置、密钥文件消失、对话 1665 B 保留（`57/58/59/60`） | **残余 P3（主理人裁定接受）**：影子写失败时重载回落默认；测试钉住失败行为，**不计 PASS 依据**，保留在风险/未覆盖 |

### 9.3 证据与记录缺口（不推翻已成立断言，但不得写成“已目验”）

1. `00-tc004-seed.txt` 未落盘：TC-004 造数方法与条数仅执行记录，计数由数据中心截图与后续 TC 交叉。
2. `TC-212A`/`TC-217A`/`TC-219` 无截图；`TC-217A` 的“logcat 零声学请求”未被 `b8-logcat.log`（仅 4 条 Impeller 行）支撑 → 以置灰/无录音条执行事实 + 逻辑测试采信，负向 logcat 断言不成立。
3. `RESULTS` 的 TC-B8-kit 行引用“§七 修复轮证据（57~59）”有误：57~59 是 TC-102 偏好证据；kit 图为 `38/39`，且修复后复验无截图。
4. `RESULTS` 的 TC-B8-102 行把 B-修1 `e06669d1…` 写成“最终构建”；最终为 `b619d118…`（§〇 表）。
5. 交付 `README.md §三` 称“212A/212B 部分”，但 `RESULTS` 无 212B 行、`evidence/` 无 212B 文件 → 212B 按 **NOT-RUN**；其 §五“12 个 TC”括注漏列 212B（只列 11 个）。
6. TC-214/218 等执行于 B-初；最终 B-修2 仅 storage clearAll（D-B8-02），通知/清对话路径不受影响 → 按局部 delta 采信。
7. `38-tc-kit-lunar-invalid-kinship.png` 文件名含“lunar-invalid”，画面实为 kinship 正反查；2026-02-30 表外失败卡无截图（文本采信）。

### 9.4 交付门建议

**REVISE（补测后重判；非产品失败回流）**：无未闭 P1/P2；D-B8-01 在 B-修1 复验、D-B8-02 在最终构建 B-修2 复验；但 36 条 AC 为 NOT-RUN，且工具主链与 D-B8-01 parser 修复同路径、最终构建未复跑。完整理由、最小补测集与降级为“条件 PASS”的前提见 `RESULTS.md §七.7`。（**Phase 3 已按 §9.5 更新为条件 PASS；9.4 为 Phase 2 历史建议，保留不改写。**）

### 9.5 Phase 3 判定与缺陷闭环（qa-b8-phase3 · 补测轮后 · 2026-11-25）

#### 终态统计与构建绑定

- **92 AC 终态（Phase 3 + 用户裁定 2026-11-26）**：**68 本轮实测-PASS** / **2 部分**（TOOL-AC-01/22，下批首项）/ 0 FAIL / 0 NOT-RUN / 13 有效历史证据采信 / 1 NOT-VERIFIED（PRO-AC-11）/ 8 BLOCKED（语音）。逐域见 §1。
- **构建绑定**：补测轮 B-补 `b619d118…` 重装（种子 6/205/4/2 + 真 key）；B-修3 `b4ec41ee…`（D-B8-03 修复，其上发现 D-B8-04）；**B-修4 `0a48a8d6…` = 补测轮最终构建**（D-B8-04 修复，重建两次 sha 一致）。全量门禁：693 测试绿 / analyze 0 / 守卫双绿 / aapt2 `ic_notification=1`（`gate-fixgate-*.log/txt`）；终态还原 `retest-wave4-restore.txt`（含本轮注入 key 随 pm clear 删除登记）。
- 逐 TC 断言级判定、偏差登记与交付门建议见 `RESULTS.md §7.9`。

#### 补测轮新增缺陷闭环（均已关闭）

| 缺陷 | 级别 | 状态 | 修复 + 复核 | 设备复验（最终构建 `0a48a8d6`） | 保留限制 |
| --- | --- | --- | --- | --- | --- |
| D-B8-03 确认卡「取消」payload 缺 confirmationId（取消按钮无效） | P2 | **已关闭** | B-修3 `b4ec41ee…`（card_helpers 取消动作带 confirmationId）+ 两席复核 PASS（`REVIEW-correct/testing-fixcancel-b8.md`；fused 席因 401 认证失败/模型不可用由**通用席承载**，席位偏差已在 `RESULTS §一-R 偏差 4` 登记） | 点「取消」→卡转**已取消**、数据中心物品数不变（`retest-208a-cancel-fixed.png`、`retest-208a-cancel-unchanged-3.png` 目验） | 无 |
| D-B8-04 确认门可被模型自传 `confirmed:true` 旁路（无确认卡直删） | P2 | **已关闭** | B-修4 `0a48a8d6…`（六确认门工具 schema 删 `confirmed`、门改 `ctx.confirmationId`）+ 两席复核 PASS（`REVIEW-correct/testing-fixgate-b8.md`） | 首删请求**不直删**（出待确认卡/文字确认走确认单）；「I confirm yes」类话术不直删；幂等正常（`retest-208a-cancel-fixed.png`、`retest-208a-deleted-final.png`） | P3 观察：一次请求偶发两张待确认卡（重复调用、均单次消费） |

#### 偏差登记（4 项；不改判 FAIL，除非 AC 字面被违反）

1. **209⑤ 替代操作确认卡**：「delete the weekly review todo」→ 无单条删除，模型给「清除全部已完成」替代且**出确认卡**（已取消、数据不变，`retest-209-delete-boundary.png`）。与计划断言「不出现确认卡」不符；AC 字面「说明暂无单条删除能力，给完成/清除已完成替代」成立，替代操作本身属确认门覆盖的高危操作，出卡合理 → 偏差登记，不改判。
2. **207⑤ 两笔均落库**："lunch 20 + taxi 15" → 两笔均落库且逐笔卡片/文本列出「共 2 笔」（`retest-207-two-entries.png` 目验）——与 TOOL-AC-06 期望「只取第一笔并说明发现两笔」（O13；`agent-tools.md:60` ledger.add 合同同口径）**相反**。因补测输入为英文显式并列、与 AC 前置「午饭 20 打车 15」（中文连读）形式不等价（CJK 通道限制），按偏差登记降级为**口径冲突待裁决**（G-16），TOOL-AC-06 记部分；**若裁决认定输入等价，则 AC 字面被违反，应升级 FAIL 并立缺陷/修订口径**。语音路径仍 BLOCKED（NR-D1）。
3. **215 今日记账口径**：核对**无偏差**——简报「今日记账 支出 95.00 · 收入 0.00 · 2 笔」（2026-11-26）与 seed 两条当日账目精确对账（¥60 日用 + ¥35 居家，均 seed，`retest-216-ledger-paging.png` 逐条可见）；「今日」=设备本地日 D（时间哨兵拨至 11-26），符合 F9.3 同源口径；种子预置 D+1 账目属造数设计注记，非产品行为。
4. **210 种子已完成项显示**：seed 待办 JSON 用旧写法（completedAt 未被现代 schema 识别）→ 已完成项显示为未完成（TC-209⑥ 观察）；属测试种子写法问题（`RESULTS §一-R 偏差 2` 同族），非产品缺陷；TOOL-AC-10/11/12 断言基于新建待办，不受影响。
- 沿用登记：CJK 输入通道限制 → LLM 提示词一律英文（`§一-R 偏差 3`，涉及 TC-206/207/208A/208B/209/210/211④ 等，语义等价性随真机中文走查复核）；宿主/设备 12h 时钟跳变（`§一-R 偏差 1`）。

#### 残余 P3 清单（不阻断条件 PASS，移交后续批次/真机）

1. TOOL-AC-01 多候选列举路径（「把牛奶删了」歧义触发）待补测。
2. TOOL-AC-06 O13 vs AD-007 口径裁决（G-16）待裁决/需求方定。
3. TOOL-AC-22 对话清账确认成功路径（清账+空态）待补测。
4. 补测轮 9 张截图未落盘（G-14 残留；A-6/A-13 未闭合）→ 对应断言文本采信，需补证或书面接受。
5. 208A 单请求双确认卡（重复调用、单次消费）P3 观察。
6. 既有 P3 沿用：Markdown `**` 原样显示；未知工具失败卡空名兜底；空历史欢迎语条件式说明；kit 卡「下一个节气」标签双写；release 冷启 B-初→B-修2 +56% 未解释（AD-015 仅对 profile 基线）；TC-302 帧量化口径不可达；B5-203 权限会话粘性。
7. 移交项：语音 8 条 BLOCKED（`NR-D1`~`NR-D3`）、PRO-AC-11 七日观察 NOT-VERIFIED、真机矩阵 `NR-D1`~`NR-D15`。

#### 交付门建议（Phase 3）

**条件 PASS**（更新 9.4 的 REVISE；完整理由与转 PASS 条件见 `RESULTS.md §7.9`）：REVISE 的两条原始理由（36 AC NOT-RUN、工具主链未在最终构建复跑）已被补测轮消除；无未闭 P1/P2；残余为 3 条 AC 部分 + 1 项口径裁决 + 9 张截图归档缺口 + 真机移交项。
