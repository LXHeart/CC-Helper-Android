# PA-1B 施工工单：P1-D 记忆可见性补齐（「关于你」页 + 可信度/过期 + 不记模式 + 候选偏好）

- 批次：**PA-1B**
- 设计依据：`docs/android/requirements/personal-agent-2026-12-10.md` 第五章 P1-D（该文件 :690-868）、总则（:10-52）、基线口径表（:54-65）
- 分支状态：本章**无现成分支**，全部属新设计；在当前工作分支 `feat/personal-agent-2026-12` 上施工
- 行号适用范围（总审 P7 修订）：本文 `memory/` 各文件与 `agent/personal_memory_context.dart` 的行号在设计基线 be345bc 与写单时点 HEAD 之间零差异（核对实证），可直接使用；**chat 链文件（`chat_controller.dart`、`chat_page.dart`、`chat_composer.dart`）与 `storage_service.dart` 的行号只代表写单时点**——前置合并批 PA-0B/PA-0C/PA-0D 等合入后必然漂移，施工一律按工单给出的**符号定位**（方法名/常量名/grep 关键式）落点，行号仅作写单时点参考，不得按行号对码
- 口径基线（总审 P2 修订）：本批**增量 0**（不新增工具/键/槽/枚举模块），但绝对值按批次顺序已非基线 be345bc 的 63/20/12/v6/8——PA-1B 开工前 PA-0B（64/20/12/v6/8）、PA-0D（71/21/13/v7/9）、PA-0D-gap（72–73/21/13/v7/9）均已合入（README.md:89-96 批次表），**施工时开工先实测记录 census（工具/备份键/清空槽/journal/ModuleKey 五项），本文所有口径断言引用该实测值**
- 核对员与独立复核的 9 条矛盾 + 评审补充登记的设计文档 2 处内部矛盾（裁决 10）：**全部在本工单 §2 拍板**，施工者按拍板后的口径施工，不再回读设计原文冲突表述
- 本机纪律：分析、测试、格式化、构建由流程统一串行执行；施工会话不运行 flutter/dart/gradle

---

## 1. 目标与范围

### 1.1 目标（设计 1.2，逐条）

1. 用户在一屏里看得到 agent「知道我什么」：事实 + 偏好 + 本周摘要拼成可编辑的一页，每条带来源与生效时间，可逐条删。
2. 偏好带可信度与过期时间：低可信度偏好先不进上下文，只进候选；过期偏好自动停用、不静默删除。
3. 某次对话可一键不记模式：不存记忆、不进历史、不进备份。
4. 偏好沉淀入口延伸到对话里：对话里检测到候选偏好 → 生成一条待确认提议；仍是用户确认才生效，不自动写库。

### 1.2 明确不做项（越界即停，先报告再动）

来自设计 1.5，逐条生效：

| 不做 | 理由 / 归属 |
|---|---|
| 自动抽取偏好并写库 | 与「用户确认才生效」纪律冲突；本章只做到「检测到候选 → 待确认提议」 |
| 云端记忆 / 跨设备记忆同步 | 本地单机定位冲突 |
| Project 级分域隔离 | 偏好五档分类够用；另立项再议 |
| 记忆导出为独立文件 | 记忆三层已在备份信封内；归 P0-C 备份/导出批次 |
| 定时任务中心 | P1-C 另章 |
| 候选偏好的自动过期删除 | 过期只停用、不删除；删库动作永远由用户点 |

工单追加的边界（同等效力）：

1. **不改事实层模型**：`cc_helper_app/lib/memory/personal_memory.dart` 不加字段（设计 1.7 明确「事实层不加可信度/过期字段」）。
2. **不动 `storage_service.dart`**：`exportBackup` / `clearSlots` 列表 / `kClearJournalVersion` 常量（写单时点 :154-167、:174，前置批合入后行号会漂移，以符号定位）全部不碰；备份键、清空槽、journal 版本本章增量必须为 0。
3. **不新增 agent 注册表工具**：不往任何 `*_tools.dart` 的 `specs()` 加条目、不动 `ToolRegistry`（候选提议走命令层 + 请求级内部 schema，见 §2 裁决 2）；`specs()` 总数保持开工实测值。
4. **不做全局默认不记开关**（Q5 已定：只做按次开关）。
5. **不新建也不重组设置分组**：「对话」组已由 PA-0C 建立、PA-0C-gap 补至五行，本章三行只是**组内加行**（落点见 §2 裁决 6）；不动组内既有五行与组的位置。
6. **不改记忆页现有确认卡文案**：`personal_memory_page.dart:291`「确认生效」/`:304`「不用此条」保持原样；只有对话内**新增**的候选卡用「确认生效 / 不用记」（§2 裁决 9）。
7. **不动 `weekly_summary.dart` / `weekly_summary_store.dart`** 的聚合与排序逻辑；摘要页只读引用最新一条。
8. **不设后台定时清理**：过期判断读侧现算，不加 Timer / 定时任务。
9. **不动 `tool_executor.dart` 与 `tool_registry*.dart`**：内部提议 schema 在控制器分发处拦截（见步骤 11），执行器不加分支。
10. 不改「个人记忆」页标题（`personal_memory_page.dart:38`「个人记忆」）、不改偏好行现有来源文案（:263-266）的既有部分，只做追加。

---

## 2. 口径裁决（核对员与复核的 9 条矛盾 + 评审补登记的 2 条设计矛盾，工单拍板如下；施工与验收均以此为准）

### 裁决 1：7 天拒绝冷却的存放 —— 持久化进 `preferences` 信封内新增字段

- `PreferenceRead`（`cc_helper_app/lib/memory/preference_store.dart:12`）新增可选字段 `rejectedCandidates`：`List<RejectedCandidate>`，元素为 `{category: String(存储值), content: String(归一化后), rejectedAt: int(毫秒)}`。
- `PreferenceRead.toJson`（preference_store.dart:33-37）序列化该字段；`loadState` 读侧对**缺失该字段的旧信封补空列表**，不判损坏；信封 `version` **保持 1 不变**（:85 校验不动）。回滚兼容：旧代码解析新信封会忽略多余键。
- `reject`（preference_store.dart:195-201）在删除提议的同一事务内写入一条冷却记录；写入前先滤掉已过 7 天冷却期的旧记录，再追加；硬上限 50 条（与 `maxItems`（:69）同值），超限淘汰 `rejectedAt` 最旧的。
- 冷却判断读侧现算：提议前查同指纹（归一化 `(category, content)`，见裁决 5）且 `rejectedAt` 距今 < 7 天 → 本轮不提议（静默丢弃，两路检测同口径）；满 7 天可再提议。
- **口径影响：无**。冷却记录在 `preferences` 键信封内，不加存储键、不加备份键、不加清空槽、不动 journal——五项口径与开工实测值保持一致（绝对值见文件头口径基线与 §7）。

### 裁决 2：LLM 提议路的承载通道 —— 请求级内部 schema + 控制器拦截（不进注册表、不计口径）

- 现状：模型唯一结构化通道是工具 `tool_calls`（`LlmEvent` 只有 `TextDelta`（llm_client.dart:178）与 `ToolCall*`（:187 起），无 response_format/json mode；`LlmRequest` 仅 model/messages/tools/stream/personalMemorySnapshot 五字段（:142-170））。
- 拍板：组装首条 `LlmRequest` 时（符号定位：chat_controller.dart 中构造 `LlmRequest` 且 `tools:` 传 `AgentLoop.toolSchemas(registry)` 的那一处；该函数另在 agent_loop.dart:446 定义），在列表尾部**追加一个内部 `ToolSchema`**，工具 id 固定 `preference.candidate`，jsonSchema 含 `category`（五档枚举）/`title`（≤40 字）/`content`（≤500 字）/`sourceDetail`（≤200 字，可选）。续聊请求经 `withCurrentPersonalMemory` 重建时保留 `request.tools`（personal_memory_context.dart:159-163，`tools: request.tools`），内部 schema 自动继承，无需二次附加。
- 该 schema **不进任何 `*_tools.dart` 的 `specs()`、不进 `ToolRegistry`** —— 「工具数不变」（本批增量 0，`specs()` 总数保持开工实测值，见文件头口径基线）与「不暴露为工具」的实质口径是：不在注册表、不出现工具结果卡失败分支、不进工具台账。用户可见面上它只是一条待确认候选提议。
- 拦截点（评审 P1 修订）：模型 tool_call 的唯一执行路径是控制器 `_onToolCalls`（chat_controller.dart:1775）收到 calls 后调 `AgentLoop.runToolRound`（:1792），循环体在 agent_loop.dart:143-152 直接 `executor.execute`——**不经过控制器自己的 `.execute(` 调用点**（实测 chat_controller.dart 共四处：:2039 卡片动作、:2074 确认单、:2155/:2178 本地规则，全是非 LLM 路径）。拦截做在 **`_onToolCalls` 内、把 calls 交给 `runToolRound` 之前**：先把 `toolId == 'preference.candidate'`（`ToolCallRequest.toolId`）的调用从 calls 里摘出，按内部 schema 校验参数（复用 tool_executor.dart:127 处调用的同一 `validateAgainstSchema`），通过后走 §2 裁决 3/5 的提议流程；**其余 calls 照常传给 runToolRound**（agent_loop.dart 续跑请求构造保留 `tools: request.tools`，内部 schema 自动继承）。这样模型调用**不落** tool_executor.dart:114-125 的 `byId == null` 失败卡分支（「不在当前可用的工具清单里」）；`agent_loop.dart` 本身不改（见 §3.3）。
- 模型提示词：`ai/prompts.dart` 的 `AppPrompts`（:20）内追加一段说明 `preference.candidate` 的用途（只提议、不执行、每轮至多一条、与正文分离）。
- 风险回归：`OutboundGuard.verify` 在请求组装后立即执行（符号定位：chat_controller.dart 请求构造函数内 `outboundGuardProvider` 的 `verify` 调用；写单时点 :1245-1250 一带）——合入前跑 `test/agent/outbound_guard_test.dart` 确认附加内部 schema 不触发误拦。

### 裁决 3：候选提议的 `source` —— 固定 `'correction'`

- decode 只认 `'manual'` / `'correction'`（user_preference.dart:193），不加第三值。
- 规则路与 LLM 路的候选提议都来自对话，**入库 `source` 一律 `'correction'`**；`sourceDetail` 写一句可读来源（规则路如「对话中检测到纠错句式」，LLM 路如「模型在对话中提议」）。
- 确认后按来源重算（设计 1.3.2 表 correction 行）：`confidence = 0.7`、`expiresAt = null`。`confirm`（preference_store.dart:181-192）现状经 `_replace` 保持 `source`（:258），与此一致——`source` 在提议时定死，确认时按它重算两个字段。
- 记忆页手动记录（`propose` 默认 `source='manual'`，preference_store.dart:133）默认值不变：`1.0` / `null`。
- **接线缺口（评审 P3① 补）**：`PreferenceController.propose` 现在没有 `source` 参数（preference_controller.dart:22-32 只透传 category/title/content/sourceDetail），「候选一律 correction」必须由步骤 5 承接——controller.propose 增加 `source` 参数，对话检测路显式传 `'correction'`，记忆页手动路径维持缺省 `'manual'` 不变。

### 裁决 4：去重追加来源说明与 200 字上限 —— 追加句按入口定长、必要时截断原文尾部

- 命中去重（归一化 `(category, content)` 与已有 `pending` / `active` 相同）时不新增条目，改为在原条目 `sourceDetail`（硬校验 ≤200：user_preference.dart:224-225、propose 入参校验 preference_store.dart:277-285）后追加一句**按入口区分的固定文案**（评审 C3 补：手动记录不能被写成「对话中再次提到」，追加句随入口二选一）：
  - 对话检测路（`source == 'correction'`，规则 / LLM 两路）：「对话中再次提到，未新增重复条目」（正文 14 字 + 分隔符）；
  - 记忆页手动记录（缺省 `source == 'manual'`）：「再次记录，未新增重复条目」（正文 11 字 + 分隔符）。
  - 两个常量见 `PreferenceStore.duplicateDetailNote`（preference_store.dart:172）与 `PreferenceStore.duplicateDetailNoteManual`（:176），合并处按 `source` 择一（:319-324）。
- 追加规则：`原 sourceDetail`、`；`、追加句拼接后总长 > 200 时，**截断原 sourceDetail 尾部**以容纳完整追加句；原文为空时直接写追加句、不加分隔符；追加句本身永不截断（两种入口的固定短句正文均 ≤14 字，不会触顶）。不判损坏、不拒绝、不新增条目（实现见 `_detailWithDuplicateNote`）。
- `propose` 返回值从 `void` 改为枚举 `PreferenceProposeResult { created, merged }`：新建提议返回 `created`，命中去重返回 `merged`——控制器据此决定是否在对话内出候选卡（`merged` 不出卡、不提示，保持 1.3.6「不重复生成」的静默语义）。

### 裁决 5：归一化与已有 pending 时不同内容候选 —— 静默丢弃

- 归一化口径：去首尾空白、折叠连续空白（设计 1.3.6 原文），实现为 `preference_candidate_rules.dart` 导出的纯函数，store 去重与冷却共用同一实现。
- 已有 pending 提议时检测到**不同内容**的新候选：**静默丢弃，不提示、不覆盖、不排队**。理由：文档 1.3.6「多条候选只留第一条，其余丢弃不提示」的同口径延伸；`pendingExists` 硬约束（preference_store.dart:148-149）保持不变，避免异常打断对话。
- **检测路对 store 其余异常码同口径（评审 P4 补）**：检测路运行在发送流程内，调用 `propose` 遇 `duplicateTitle`（preference_store.dart:151-152，标题与任意状态条目相同即抛——LLM 路标题由模型生成，「同标题、不同内容」时按内容的去重不命中、会直达此异常）、`limit`（:154-155，50 条上限）、`invalidInput`（:139-146）时**一律静默丢弃**：不提示、不排队、不抛出，本轮对话照常完成；用户主动操作（记忆页）的异常提示路径不受影响。
- 每轮至多 1 条的实现顺序：**规则路先跑**；规则路命中（含 `merged`）即结束本轮检测；未命中才接受 LLM 路的 `preference.candidate` 调用。两路产出相同内容时同样走去重/冷却。

### 裁决 6：设置落点 —— 落 PA-0C 已建的「对话」组（与设计 1.3.5 原文一致），轻偏好存储

- 修订说明（总审 P7）：写单时曾按「PA-0C 未合入」把三行放「智能助手」组并许诺「第九章建组后迁移」；按批次顺序 PA-0C（建「对话」组四行，PA-0C.md:16，组插在「数据」与「隐私与关于」之间，PA-0C.md:139）与 PA-0C-gap（组内加「上下文窗口」行至**五行**，PA-0C-gap.md:40,81）都先于本批，**PA-1B 施工时「对话」组已存在**——三行直接落该组，与设计 1.3.5「设置页『对话』组如实写明不记模式的范围」原文一致；「由第九章工单负责迁移」的许诺作废（该前提在批次顺序下永不发生）。
- 本章在设置页「对话」组（符号定位：settings_page.dart 的 `_chatGroup`，PA-0C 合入后应已存在）内**追加三行**（组内 5 行 → 8 行）：
  1. 「偏好可信度阈值」：三档 `0.3 / 0.5 / 0.7`，默认 `0.5`（Q1/Q7 已定）；
  2. 「候选提议过期时长」：三档 `30 / 90 / 180` 天，默认 `90`（Q2 已定「可在设置里改」，档位文档未给，工单拍板此三档）；该值只在**生成候选提议时**读取使用，已生成条目不变；
  3. 「不记模式说明」（纯说明行，如实写明范围）：「开启后该次对话不存记忆、不进历史、不进备份；你确认过的业务操作（记账、建待办等）照常生效并计入周摘要。」
- **连带责任（本批认领）**：PA-0C-gap 的 W1 断言把「对话」组钉在恰五行（`test/chat/chat_multi_session_test.dart` W1 组，PA-0C-gap.md:40「W1 组四行断言更新为五行」）；本批加三行后该断言需**连带更新为八行**，更新时注明「PA-1B 追加偏好阈值 / 过期时长 / 不记模式说明三行」，不许删断言。`settings_widget_gallery_entry_test.dart` 的「加行不加组」逻辑（PA-0C-gap.md:41,81）本批同样适用：组数、组清单、`groups[6]` 均不受影响，预期零改动，实测受影响时按事实修正期望值并注明原因。
- 存储：走 `SettingsPrefKeys`（settings_store.dart:33-124）新增两个键（`cc_helper.pref_confidence_threshold`、`cc_helper.pref_candidate_ttl_days`），经 `settingsPrefsProvider`（settings_store.dart:211）存 `shared_preferences`；`SettingsState`（settings_models.dart:140-166）加对应字段、`settings_controller.dart` 加读写方法。
- **对话侧读取通道（评审 P3② 补）**：`chat_controller` 生成候选提议时读取阈值与 TTL 档位，**照 PA-0C-gap 窗口档位同款通道**——经 Riverpod 读轻偏好（`settingsPrefsProvider`）+ 专用档位解析函数（PA-0C-gap.md:36 同款写法：解析函数三档原样返回、其余回退默认档），**不得反向依赖 `settings_controller`**（settings_store.dart:206-210 文件头注释明示依赖方向约束，反向会成环）。
- **口径影响：无**。轻偏好键不在 `coreExportPayload()` 也不在 `exportBackup` 追加键里，不进备份；不在 `clearSlots` 各槽内；不动 journal。

### 裁决 7（不阻塞，表述修正）：落盘形态按「首次写即全量落盘」验收

- 设计 1.3.2「写侧下次改动该条时才落盘新字段」与实现形态不符：偏好信封是整表重写（`_mutate`，preference_store.dart:270-287，信封 version 恒 1，:33-37）。
- 施工口径：**不做 toJson 默认值省略**；读侧 `decode` 补默认值后，新代码首次写任意一条偏好即把全部条目的新字段一起落盘。工程上无害（读侧兼容由 decode 补默认承担），验收按「首次写即全量落盘」核对，不按设计原句验收。

### 裁决 8（不阻塞）：`confidence < 0.5 且 active` 是防御性判断

- 按本章规则该状态不可达（迁移只给 1.0/0.7、确认重算 0.7/1.0、阈值最高档 0.7），设计 1.4 括号里「旧数据迁移或阈值调整导致」的归因不成立。
- 施工口径：过滤逻辑照写（见步骤 4 的 `sendablePreferences`），注释标明「防御性：正常路径不可达」；测试直接构造该状态验证过滤函数本身。

### 裁决 9：候选卡动作文案 —— 对话内新卡用「确认生效 / 不用记」，记忆页现有卡不动

- 对话内候选确认卡两个动作：「确认生效」「不用记」（设计 1.3.6 原文）。
- 记忆页现有确认卡（personal_memory_page.dart:291「确认生效」/:304「不用此条」）**不改**，避免无关文案变动与测试回归面扩大。

### 裁决 10（评审 P5 补登记）：设计文档自身两处矛盾的处理口径

- **矛盾①（过期触发表述互斥）**：设计 1.3.4（:767「**仅低可信度偏好（confidence < 0.5）**默认 90 天过期」）与 1.3.2 表（:746「候选提议 0.5 / 生成时起 90 天后」）及 1.6 验收（:825「候选提议默认 0.5 / 90 天过期」）互斥——0.5 不满足 `< 0.5`，照 1.3.4 则候选永不过期、过期时长设置沦为死键。**拍板：按 1.3.2 表 / 1.6 / 1.3.6 口径执行**——候选提议（confidence=0.5）默认 90 天过期，时长取「候选提议过期时长」设置档位（裁决 6 的 30/90/180，默认 90）；1.3.4 的「仅 `< 0.5` 才 90 天」一句不采用。
- **矛盾②（候选可信度是否随阈值）**：设计 1.3.2（:746「可信度取阈值本身」）与 1.3.6（:792-793 两路检测表固定「可信度初值 0.5」）未定义阈值改档（0.3/0.7）时候选初值是否跟随。**拍板：固定 0.5，不随阈值档位变**（1.3.6 原文口径；阈值只决定「进上下文的过滤线」，不反过来决定新提议的可信度）。本工单裁决 3/4/6 与测试 3①、11② 均按此执行。
- 两处矛盾属设计文档内部不一致，施工不受阻（工单口径自洽且与 1.6 验收一致），**须列入总账「设计文档问题与待定事项」**，由收尾批按裁决回填设计文档表述。

### 裁决 11（评审 C1 回修，2026-12-13）：「已过期」读侧归一 —— 过期候选同样算过期

- **事实核对（可达性）**：`confirm` 按来源重算并**清空** `expiresAt`（裁决 3 / 设计 1.3.2 表「过期时间随之清为 null」），手动记录默认不过期 → 正常操作下 `active` 条目不会带过期时刻；真实可到期的是对话检测生成的 `pending` 候选（`expiresAt = 生成时刻 + 档位`）。因此步骤 8 原文「读侧现算 `active && expiresAt <= now`」在真实数据上不可达：设置页的「候选提议过期时长」档位在生成候选时确实生效（测试 13⑦ 已钉），但到期后记忆页的「已过期」分组与恢复入口收不到任何条目、用户看不到变化。
- **回修口径（读侧归一，不改 `confirm` 的重算规则）**：「已过期」= `expiresAt != null && expiresAt <= now` 且状态**不是** `disabled`——`active` 与 `pending` 都归入「已过期」分组；`disabled` 条目仍按「已停用」留在常规列表，两个分组不混淆。
- **恢复入口**：过期 `pending` 在分组里给「**确认生效**」（走命令层 `confirm`，用户明确确认后才生效，不自动升级），不给「恢复生效」文案（它从未生效过，谈不上恢复）；过期 `active` 的「恢复生效」（`reconfirm`）+「忘记」（现有确认门）保留——正常流不可达，仅作旧数据 / 外部写入的防御。
- **拒绝口（评审 C8）**：过期 `pending` 同时保留「**不用此条**」（`reject`，删除并写 7 天冷却）——`pendingExists` 仍把过期候选计入待确认名额（store 不看过期）；不提供 reject 口就无法写冷却，同内容会立刻再被提议。确认 / 拒绝两个口保证 `pendingExists` 提示里的「请先确认或放弃它」在过期组里可执行；`pendingExists` 文案同步指出「到期后会显示在「已过期」分组」。
- **摘要页**：不列过期条目（含过期 `pending`）；`sendablePreferences` 的过期过滤不变（`pending` 本来就不发送）。
- **测试口径（覆盖 §5 步骤 8 的 ②③）**：主链改为 `PreferenceStore.propose(... expiresAt = 过去时刻)` 真实写盘 → 打开记忆页 → 断言进入「已过期」；`active + expiresAt <= now` 用例保留，但注明「旧数据防御，正常流不可达」。
- **影响面**：§5 步骤 8② 的断言口径扩为「非 `disabled` 且已过期」；验收 4 的「可一键恢复」对过期 `active`（旧数据，`reconfirm`）与过期 `pending`（「确认生效」= `confirm`；「不用此条」= `reject` 写冷却）都成立。
- **遗留（不阻塞）**：`active` 偏好是否会带过期，属设计 1.3.2「确认即清空」与 1.3.4「过期自动停用」的口径叠加问题，按裁决 10 同款列入总账「设计文档问题与待定事项」，由收尾批回填设计表述。

---

## 3. 涉及文件清单

### 3.1 新增

| 文件 | 内容 |
|---|---|
| `cc_helper_app/lib/core_logic/memory/preference_candidate_rules.dart` | 纯 Dart 零 Flutter 依赖：候选句式规则表（「以后别…」「我不吃…」「记住，我…」「下次提醒我…」等）、归一化函数、指纹（归一化 `(category.storageValue, content)`）、每轮至多 1 条的判定入口（输入用户文本 → 0/1 条候选草稿 `(category, title, content, sourceDetail)`） |
| `cc_helper_app/lib/storage/storage_session.dart` | 评审 C5 回修：`StorageSession`（原 `agent/persisted_data.dart`）与应用级默认后端 `storageSessionProvider`（原 `chat/chat_controller.dart`）一起下沉到 storage 层，只直接依赖 `StorageService` / `RawStore` / `WriteQueue` 与 `core_logic` 全局库对象；历史 import 经两侧 re-export 兼容 |
| `cc_helper_app/test/core_logic/memory/preference_candidate_rules_test.dart` | 句式命中/不命中、归一化、每轮至多 1 条 |
| `cc_helper_app/test/chat/chat_incognito_test.dart` | 不记模式：历史键不写、候选检测跳过、业务写不受影响、关闭后不补记 |
| `cc_helper_app/test/chat/chat_preference_candidate_test.dart` | 规则路生成/去重/冷却、LLM 内部工具拦截不进执行链、候选卡动作接线 |
| `cc_helper_app/test/settings/settings_memory_preference_options_test.dart` | 阈值三档、过期时长三档、不记模式说明行文案与持久化 |

### 3.2 修改

| 文件 | 改动（符号级） |
|---|---|
| `cc_helper_app/lib/memory/user_preference.dart` | `UserPreference` 加 `confidence`（double，0–1，两位小数）/`expiresAt`（int? 毫秒）字段；`toJson`（:143）带出两字段；`decode`（:163）严格校验（键存在但非 0–1 数字 / 非正整数时间戳 → 返回 null），键缺失按来源补默认（`manual`→1.0/null、`correction`→0.7/null） |
| `cc_helper_app/lib/memory/preference_store.dart` | `PreferenceRead` 加 `rejectedCandidates`（裁决 1）；`propose`（:129）加 `confidence`/`expiresAt` 可选参数（缺省按 source 默认）与去重合并路径（裁决 4/5，返回 `PreferenceProposeResult`）；`confirm`（:181）按来源重算两字段；`reject`（:195）写冷却记录；新增 `reconfirm`（已过期一键恢复：置 `active`、`confirmedAt` 更新、`expiresAt=null`、`confidence` 按来源默认、`revision+1`） |
| `cc_helper_app/lib/memory/preference_controller.dart` | `propose`（:22）**增加 `source` 参数**（现无此参数，评审 P3①；对话检测路传 'correction'、记忆页路径维持缺省 'manual'）并透传 `confidence`/`expiresAt` 与返回值；`reject`（:38）/`confirm`（:35）语义不变；`preferenceError`（:70-84）按需补错误码文案；评审 C5：`storageSessionProvider` 改从 `storage/storage_session.dart` 取，不再 import `chat/chat_controller.dart` |
| `cc_helper_app/lib/agent/persisted_data.dart` | 评审 C5：`StorageSession` 类移出到 `storage/storage_session.dart`，本文件 import + `export ... show StorageSession` 兼容旧引用；`PersistedRepositoryBase` 与各仓储实现不动 |
| `cc_helper_app/lib/agent/personal_memory_context.dart` | 新增纯函数 `sendablePreferences(preferences, now, threshold)`：过滤 `confidence < threshold` 与已过期（`expiresAt != null && expiresAt <= now`，防御性含 active 低可信，裁决 8）；`relevantPreferences`（:92-133）消费过滤后的列表；`memoryLayersSnapshot`（:69-85）与 `withCurrentPersonalMemory`（:141）的现有语义不动 |
| `cc_helper_app/lib/memory/personal_memory_page.dart` | 顶部加「关于你」摘要屏（Tab 或顶部切换，与现有列表并列）：事实区块（仅 `enabled=true`，`enabled` 默认 false 见 personal_memory.dart:10）、偏好区块（仅 `active` 按五档 `PreferenceCategory` 分组，带来源/提议时间/`confirmedAt`）、本周摘要区块（最新一条 `WeeklySummary(weekStart/lines/generatedAt)`，weekly_summary.dart:51-66，读失败如实标）；逐条删除复用现有确认门（`_forget` :576-591 / `_forgetPreference` :593-608 的 `showStrongConfirm` 形态）、逐条停用复用 `setEnabled`；删除/停用后经现有 provider 失效机制即时刷新；列表侧：偏好行加可信度标注（中可信度行尾小字「可信度 0.7」式，紧跟 :263-266 现有文案之后）、新增「已过期」分组（读侧现算 `expiresAt <= now` 且非 `disabled`，**含 `pending` 候选，评审 C1 回修见裁决 11**；与「已停用」并列：过期 `active` 可 `reconfirm`，过期 `pending` 可 `confirm` / `reject`，删除走现有确认门，摘要页不列） |
| `cc_helper_app/lib/chat/chat_controller.dart` | 不记模式状态（进程内字段，默认 false，setter 供 UI）；首条 `LlmRequest` 组装处（`tools:` 传 `AgentLoop.toolSchemas(registry)` 的请求构造）附加内部 `preference.candidate` schema（裁决 2）；`_onToolCalls` 内、calls 交给 `runToolRound` 前摘出拦截（评审 P1）；`_historyAppend` 方法入口 + `_persistVoiceEntry` append 分支双闸口短路（评审 P2）；每轮检测接线（规则路 + LLM 路，见步骤 9/10）。评审 C5：`storageSessionProvider` 定义移到 `storage/storage_session.dart`，本文件 re-export 兼容旧引用。行号以符号定位为准（PA-0C 合入后漂移） |
| `cc_helper_app/lib/chat/chat_page.dart` | 输入区附近不记模式开关按钮；开启时输入区上方常驻提示行（形态参照现有输入超限提示行，符号定位：`ChatComposer` 组件使用处上方的条件 Padding；PA-0C 的裁剪提示行也在该区域，注意共存不重叠）；开/关即时状态反馈文案 |
| `cc_helper_app/lib/chat/widgets/chat_composer.dart` | 仅当布局需要把开关钮放进输入栏内部时才改（`ChatComposer` 类在 :37）；**禁止**为此重构输入栏 |
| `cc_helper_app/lib/agent/cards.dart` | `CardModule`（:73）新增 `preferenceCandidate` 值（注释 :91-92 已写明：新增枚举值必须同步 result_card 三处 switch）；新增候选卡 `CardPayload`（:265）构造与 `CardAction`（:179）两动作（确认生效 / 不用记）。⚠️ 本批合入后 `CardModule` 值数 **+1**（写单时点 10 值 → 11），后续批次（如 PA-2A 再加 `ritual`）引用该枚举前值时**以开工实测为准**，不得照抄本表数字 |
| `cc_helper_app/lib/chat/widgets/result_card.dart` | 三处 `switch` 补新分支（符号定位：`_accentOf` / `_moduleName` / `_moduleIcon` 三个方法内的 `switch (module)`；写单时点 :802/:835/:864；行号只随实际触碰本文件的批次漂移——PA-0D 未动这两个文件，施工按符号定位） |
| `cc_helper_app/lib/ai/prompts.dart` | `AppPrompts`（:20）追加 `preference.candidate` 用途说明（只提议、不执行、每轮至多一条、不混在正文） |
| `cc_helper_app/lib/settings/settings_store.dart` | `SettingsPrefKeys`（:33-124）加两键（裁决 6） |
| `cc_helper_app/lib/settings/settings_models.dart` | `SettingsState`（:140-166）加 `prefConfidenceThreshold`（默认 '0.5'）/`candidateTtlDays`（默认 90） |
| `cc_helper_app/lib/settings/settings_controller.dart` | 加两设置的读写方法（行号以符号为准，本工单未逐行核对该文件） |
| `cc_helper_app/lib/settings/settings_page.dart` | 「对话」组（`_chatGroup`，PA-0C 建、PA-0C-gap 补至五行）内追加三行（裁决 6） |
| `cc_helper_app/test/chat/chat_multi_session_test.dart` | 仅连带更新 W1 组的「对话」组行数断言：五行 → 八行，注明「PA-1B 追加偏好阈值 / 过期时长 / 不记模式说明三行」；U1–U10 与 W2–W7 不动 |

### 3.3 明确不动

`personal_memory.dart`、`weekly_summary.dart`、`weekly_summary_store.dart`、`storage_service.dart`、`storage/backup.dart`（`ModuleKey` :55-79）、`data_center/data_center_models.dart`（`DataCenterModule` :19）、`agent/tool_executor.dart`、`agent/tool_registry*.dart`、各 `*_tools.dart`、**`agent/agent_loop.dart`**（评审 P1：模型 tool_call 拦截做在控制器 `_onToolCalls` 摘出，`runToolRound` 循环体（agent_loop.dart:143-152 直接 `executor.execute`）与该文件其余部分一律不改）。

---

## 4. 分步清单（按依赖排序；每步做完先跑该步对应测试再进下一步）

1. **偏好模型加字段**：改 `user_preference.dart` —— `UserPreference` 加 `confidence`/`expiresAt`，`toJson` 带出，`decode` 对存在的键严格校验（非 0–1 数字、非正整数毫秒时间戳 → 返回 null）、对缺失的键按 `source` 补默认（manual→1.0/null、correction→0.7/null，不判损坏）。
2. **冷却记录进信封**：改 `preference_store.dart` —— `PreferenceRead` 加 `rejectedCandidates` 字段与 `RejectedCandidate` 值类型，`toJson`/`loadState` 序列化与读侧补空表（信封 version 保持 1）。
3. **store 命令层扩展**：改 `preference_store.dart` —— `propose` 加 `confidence`/`expiresAt` 初值参数（缺省按 source 默认）并实现去重合并（归一化指纹比对 pending/active → 追加 sourceDetail：**追加句按入口区分**——`correction` 用「对话中再次提到，未新增重复条目」、`manual` 用「再次记录，未新增重复条目」，再按裁决 4 的截断口径处理，返回 `created/merged`）；`reject` 同事务写冷却记录（先清过期再追加，上限 50）；`confirm` 按 `current.source` 重算两字段（correction→0.7/null、manual→1.0/null）；新增 `reconfirm`；`pendingExists`/`duplicateTitle`/`limit`（:338-344）口径不动。
4. **发送侧过滤纯函数**：改 `personal_memory_context.dart` —— 新增 `sendablePreferences`（阈值与过期过滤，裁决 8），`relevantPreferences` 改为消费过滤后列表；阈值经参数传入，不在此层读设置。
5. **controller 透传**：改 `preference_controller.dart` —— `propose` **增加 `source` 参数**（评审 P3①：现无此参数，缺省 'manual' 不变）并透传 `confidence`/`expiresAt` 与 `PreferenceProposeResult`，必要时 `preferenceError` 补文案。
6. **候选规则纯函数**：新增 `core_logic/memory/preference_candidate_rules.dart` —— 句式表、归一化、指纹、`detectPreferenceCandidate(userText)`（0/1 条草稿）。
7. **「关于你」摘要屏**：改 `personal_memory_page.dart` —— 三区块（事实仅 `enabled` / 偏好仅 `active` 五档分组 / 最新一条 `WeeklySummary` 只读带 `weekStart`/`generatedAt`，读失败如实标），逐条删除复用现有确认门、停用复用 `setEnabled`、操作后即时刷新；过期条目不入摘要页。
8. **记忆页列表改造**：改 `personal_memory_page.dart` —— 偏好行可信度标注（中可信度行尾小字）、新增「已过期」分组（读侧现算，**评审 C1/C8 回修见裁决 11：`expiresAt <= now` 且非 `disabled`，含过期 `pending` 候选；过期 `pending` 给「确认生效」`confirm` 与「不用此条」`reject`（删除+7 天冷却），过期 `active` 给「恢复生效」`reconfirm` 与「忘记」（现有确认门）**）。
9. **不记模式状态与 UI**：改 `chat_controller.dart`（进程内状态 + setter，不持久化）与 `chat_page.dart`（输入区附近开关钮 + 输入区上方常驻提示行 + 开/关状态反馈文案）；必要时最小改动 `chat_composer.dart`。
10. **不记模式生效闸口（评审 P2 扩为双写口）**：改 `chat_controller.dart` —— 开启期间：① `_historyAppend` 方法入口直接返回（文本/卡片路径，`StorageKeys.chat` 不写）；② **语音路径同样短路**——`_persistVoiceEntry`（chat_controller.dart:834-855）在 `append: true` 分支（:851 直接 `ChatHistoryWriter.append`，调用点为 sendVoice 的语音提交持久化 :633，**先于** `_historyAppend` 文本路径 :602，绕过方法入口闸）不落盘；replace 分支（:853）经核对**不会**把未落盘条目新写成条目（chat_history.dart:336-339 对不存在 id 直接 return），无需额外处理；③ 跳过规则路与 LLM 路候选检测（含内部 schema 附加，见步骤 11）；④ `personalMemory`/`preferences`/`weeklySummaries` 三层无对话写路径可触发；⑤ 业务写（toolExecutor 链）不受任何影响。
11. **LLM 提议路**：改 `chat_controller.dart`（首条 `LlmRequest` 组装处附加内部 `preference.candidate` schema；拦截点在 `_onToolCalls` 内、calls 交给 `AgentLoop.runToolRound` **之前**摘出 `preference.candidate` 调用 → schema 校验 → 走提议流程，其余 calls 照常进循环；详见 §2 裁决 2——控制器自身的四处 `.execute(` 调用点是非 LLM 路径，不在本拦截范围）与 `prompts.dart`（用途说明）。
12. **候选检测接线与候选卡**：改 `chat_controller.dart`（每轮发送后跑规则路，裁决 5 顺序与丢弃口径；提议成功后在对话内追加一条「要不要记下……？」形态的 agent 消息携带候选卡）、`cards.dart`（`CardModule.preferenceCandidate` + 候选卡构造 + 两动作）、`result_card.dart`（`_accentOf`/`_moduleName`/`_moduleIcon` 三处 switch 补分支）；卡片动作经现有卡片动作路由接 `PreferenceController.confirm`/`reject`；未确认不进上下文（pending 天然不进，`relevantPreferences` 已只认 active）。
13. **设置项**：改 `settings_store.dart`（两键）、`settings_models.dart`（两字段）、`settings_controller.dart`（读写）、`settings_page.dart`（「对话」组内追加三行，含不记模式范围说明文案）并连带更新 `chat_multi_session_test.dart` W1 组行数断言（5→8，注明原因）；**阈值与过期时长两档的读取接入**步骤 12 的生成链——`chat_controller` 生成候选提议时经 `settingsPrefsProvider` 读两键（PA-0C-gap 同款通道，不经 `settings_controller`，裁决 6），`candidateTtlDays` 档位换算为 `expiresAt`（now + N 天），阈值接入步骤 4 的过滤函数调用处。
14. **口径复核与全量验证（流程串行执行）**：开工时先记录五项口径 census 实测值，合入后重算确认**本批增量为 0**（工具/备份键/清空槽/journal/ModuleKey 与开工实测值一致）；`flutter analyze` 干净；全量测试通过（东八区；除 4 个已知时区失败外全过）。

---

## 5. 测试计划（每步都有有效断言；不许出现无断言测试）

| 步骤 | 测试文件（相对 `cc_helper_app/`） | 断言要点 |
|---|---|---|
| 1 | `test/memory/preference_store_test.dart` | ① 新字段序列化 round-trip（toJson→decode 相等）；② `confidence=1.5` / 负数 / 非数字 → decode 返回 null（判损坏）；③ `expiresAt=0`、负数、非整数 → null；④ 旧形态 JSON（无两键）decode 成功且 manual→(1.0, null)、correction→(0.7, null)；⑤ `expiresAt=null` 合法（不过期） |
| 2 | `test/memory/preference_store_test.dart` | ① 新信封含 `rejectedCandidates`，读回相等；② 旧信封（无该字段）loadState 为 ok 且冷却表为空（不判损坏）；③ 信封 `version` 仍为 1，写旧版本值仍 badVersion；④ 冷却表写入超 50 条时淘汰最旧、保留最新 |
| 3 | `test/memory/preference_store_test.dart` | ① 候选提议（source='correction'，显式传 0.5 + 90 天后时间戳）落盘值正确；② `confirm` 后 confidence=0.7、expiresAt=null、confirmedAt 更新、source 不变；③ manual 记录 confirm 后 1.0/null；④ reject 后条目删除且冷却表新增一条（归一化 content + rejectedAt）；⑤ 同指纹 7 天内再 propose 返回路径不产生新条目（断言条目数不变）；⑥ 满 7 天后可再提议；⑦ 去重合并：与 active 同内容 propose 返回 merged，原条目 sourceDetail 追加固定句且总长 ≤200；原 detail 长 195 字时截断原文尾部、追加句完整；⑧ `reconfirm`：过期条目恢复 active、expiresAt=null、confidence=来源默认、revision+1；非过期条目调 `reconfirm` 抛固定错误码；⑨ `pendingExists`/`duplicateTitle`/`limit` 错误码与 P1-2 行为完全不变 |
| 4 | `test/agent/personal_memory_context_test.dart` | ① `sendablePreferences`：confidence=0.4 且 active（防御性构造，裁决 8）被过滤；confidence=0.5 恰在阈值（≥ 通过，< 过滤）；② `expiresAt <= now` 被过滤、`expiresAt > now` 通过、null 通过；③ `relevantPreferences` 接入后：低可信/过期条目即使标题命中也不进匹配结果；④ 阈值 0.3/0.7 档位切换时过滤线随之移动 |
| 5 | （无独立文件，行为由 3/4 与页面测试覆盖）controller 是薄透传 | — |
| 6 | `test/core_logic/memory/preference_candidate_rules_test.dart` | ① 四类句式各至少一条命中并产出正确 `(category, title, content)` 草稿；② 无关文本返回 0 条；③ 归一化：首尾空白/连续空白折叠后指纹相同；④ 多候选同轮只出第一条；⑤ 纯 Dart：文件不 import Flutter（评审人抽查 import 区） |
| 7 | `test/memory/personal_memory_page_test.dart` | ① 三区块齐全：仅 `enabled=true` 事实入摘要、`disabled` 事实不入；仅 `active` 偏好入摘要、`pending` 不入且仍在原列表；② 每条带来源与时间（「你手动记录」「对话纠错」「提议于」「生效于」）；③ 本周摘要区块渲染 `weekStart`/`lines`/`generatedAt`，读失败态显示「读取失败」类文案而非 0/空行；④ 删除一条后该条从摘要消失、他条仍在（只删本条）；⑤ 删除走强确认弹窗（沿用现有确认门 Key/文案断言）；⑥ 过期条目不出现在摘要页 |
| 8 | `test/memory/personal_memory_page_test.dart` | ① 中可信度（0.7）行尾出现「可信度 0.7」小字，1.0 行无标注；② 已过期条目（**评审 C1 回修见裁决 11：`expiresAt <= now` 且非 `disabled`，含 `pending` 候选；主链用真实 propose 写盘**）归入「已过期」分组且不与「已停用」混淆；③ 分组内恢复/确认：过期 `active` 走 `reconfirm`、过期 `pending` 走「确认生效」`confirm`，成功后条目回到 active 分组且 expiresAt 标注消失；过期 `pending` 的「不用此条」`reject` 删除条目并写冷却（评审 C8）；④ 分组内删除（过期 `active` 的「忘记」）走确认门后条目消失 |
| 9 | `test/chat/chat_incognito_test.dart` | ① 开关默认关；开启后提示行出现（按 Key 查找），文案含「不记模式」；关闭后提示行消失且出现状态反馈；② 状态不持久化：重建 controller 后回到默认关 |
| 10 | `test/chat/chat_incognito_test.dart` | ① 开启期间发送一轮（fake LLM）：`StorageKeys.chat` 键保持 absent/不变（杀进程重进无痕的存储侧等价断言）；② 规则路与 LLM 路均不产生候选提议、`preferences` 键无新条目；③ 开启期间用户确认的业务写（fake 工具链）照常落库；④ 关闭后新一轮正常写历史，且**之前不记的轮次不补记**（历史条数只含新轮）；⑤ 全程无「你刚才在不记模式下说了…」类残留文案（对输出文本做断言）；⑥ **语音路径（评审 P2）**：开启不记模式发语音 → 转写与发送照常、`StorageKeys.chat` 无新条目（`_persistVoiceEntry` append 分支被闸）；关闭后发语音正常落盘 |
| 11 | `test/chat/chat_preference_candidate_test.dart` + `test/agent/tool_registry_test.dart` | ① 首请求 `tools` 尾部含 id `preference.candidate`；注册表 `byId('preference.candidate')` 为 null（本批实质口径）；注册表 `specs()` 总数**等于开工 census 实测值**（开工时先跑并写进测试常量/注释，按批次序应为 72–73，总审 P2——不得写死 63）；② fake LLM 返回对该内部工具的 tool_call：经 `_onToolCalls` 摘出走提议流程（**不进** `runToolRound` 的 executor，业务键台账无记录、无失败卡），同轮其余 tool_call 照常执行；参数合法时 produce 一条 pending 提议（source='correction'、0.5、90 天）；③ 参数非法（title>40 等）时丢弃且不崩、无失败卡；④ `test/agent/outbound_guard_test.dart` 既有用例全绿（附加内部 schema 不触发误拦） |
| 12 | `test/chat/chat_preference_candidate_test.dart` | ① 规则路：发送「以后别在我睡觉时打电话」类文本 → 对话内出现候选卡与「要不要记下」类文案（不得出现「已记住」「我记下了」），且提议落库 `source='correction'`；② 同轮模型再发 `preference.candidate` → 只保留规则路一条（裁决 5 顺序）；③ 已有 pending 时不同内容候选被静默丢弃（条目数不变、无卡）；④ 去重：与 active 同内容 → merged、无卡、sourceDetail 追加；⑤ 7 天冷却内同内容不再提议；⑥ 卡片两动作文案恰为「确认生效」「不用记」；点确认 → pending→active、卡消失/状态更新；点不用记 → 条目删除且冷却生效；⑦ 未确认提议不出现在发送上下文（fake LLM 请求断言 memory snapshot/偏好段不含该条）；⑧ `CardModule.preferenceCandidate` 渲染：`result_card.dart` 三处 switch 分支（accent/名称/图标）各出正确值；⑨ **异常码静默（评审 P4）**：候选与既有条目**同标题、不同内容**（LLM 路模型生成标题触发 `duplicateTitle`）→ 条目数不变、无卡、本轮对话正常完成；50 条上限（`limit`）触发时同样静默丢弃不打断 |
| 13 | `test/settings/settings_memory_preference_options_test.dart` + `test/chat/chat_multi_session_test.dart`（W1 连带） | ① 三行出现在设置页「对话」组（`_chatGroup`）内、既有五行之后（Key 定位）；② 阈值三档单选，默认 0.5，改动后经 `SettingsPrefKeys` 键持久化并重读一致；③ 过期时长三档 30/90/180，默认 90，同样持久化；④ 说明行文案含「不存记忆」「不进历史」「不进备份」与「业务操作照常」语义（对文案字符串断言）；⑤ 两新键值非法（手改脏值）时回退默认档，不崩；⑥ W1 组「对话」组行数断言更新为八行并注明「PA-1B 追加三行」，组位置与既有五行文案断言不动；⑦ **档位真实生效（评审 P3③）**：切到 30 天档后经完整检测链（对话检测路）生成的提议 `expiresAt ≈ now + 30 天`（±容差），切回 180 天档同理——防「设置只写不读、实现硬编码 90 天」；阈值档位同法验证过滤线随档移动 |
| 14 | 全量（流程串行） | `flutter analyze` 零问题；全量测试通过（东八区；除 4 个已知时区失败外全过）；合入后重算五项口径（含 `CardModule` 值数）并与开工 census 实测值对账，本批增量必须为 0（§7） |

补充既有测试回归（合入前必须全绿，不新增断言、防回归）：
`test/chat/personal_memory_flow_test.dart`、`test/chat/card_action_routing_test.dart`、`test/chat/result_card_test.dart`、`test/memory/personal_memory_store_test.dart`、`test/agent/personal_memory_multitool_test.dart`、`test/settings/settings_widget_gallery_entry_test.dart`（「对话」组加行不加组：组数、清单、`groups[6]` 预期零改动，实测受影响按事实修正并注明原因，PA-0C-gap.md:41 同款逻辑）、`test/storage/` 下备份相关既有用例（`preferences` 信封新增字段不破坏备份 round-trip）。

---

## 6. 行为与边界纪律对照清单（设计 1.4 逐条抄录，供评审员逐条核对）

| # | 纪律（设计原文） | 落点与核对方法 |
|---|---|---|
| 1 | **不自动写库**：候选提议、摘要拼装、低可信度过滤、过期停用，任一步都不替用户写记忆；唯一写记忆的动作是用户点的「确认 / 手动记录 / 删除」 | 核对：规则/LLM 检测只产出 pending；摘要页纯只读拼装；过滤/过期不产生写路径（`_mutate` 调用点清单里新增的只有 propose/confirm/reject/reconfirm 四类用户动作）；测试 12①⑥、7④ |
| 2 | **不声称已记住**：对话里不得出现「已记住」「我记下了」，除非该条偏好当时已是 active；候选提议未确认前只能说「要不要记下……？」 | 核对：候选卡与伴随文案只含问句与「确认生效/不用记」；测试 12① 对 agent 文本断言不含「已记住」「我记下了」 |
| 3 | **低可信度不进上下文**：`confidence < 0.5` 的偏好即使 active（防御性状态）也不随请求发送；发送前可见的口径不变 | 核对：`sendablePreferences` 过滤 + 匹配仍走 `relevantPreferences`（标题/关键词命中才发送）；测试 4①④ |
| 4 | **过期如实呈现**：过期偏好在记忆页标「已过期」，不伪装成仍在生效；摘要页不列过期偏好，不谎报 | 核对：读侧现算 `expiresAt <= now` 且非 `disabled`（含 `pending` 候选，见裁决 11）归「已过期」组；摘要区块过滤；测试 8②、7⑥ |
| 5 | **不记模式不留痕**：不进历史、不进备份、不参与候选检测；不在任何 UI 留「你刚才在不记模式下说了……」的残留提示 | 核对：`_historyAppend` 短路 → `StorageKeys.chat` 不写 → 备份只读该键（`exportBackup` 内 `StorageKeys.chat` 读取，写单时点 storage_service.dart:2992）天然不进备份；无残留提示断言；测试 10①②④⑤ |

纪律之外本章自加的两条硬边界（同样逐条核对）：

| # | 边界 | 核对方法 |
|---|---|---|
| A | 信封/键/槽/journal 不变：不加存储键、不加备份键、不加清空槽、journal 版本保持开工实测值、`ModuleKey`/`DataCenterModule` 值数保持开工实测值 | §7 口径重算；`git diff` 检查 `storage_service.dart`、`storage/backup.dart`、`data_center_models.dart` 零改动 |
| B | 工具注册表不增：`specs()` 实例总数保持开工 census 实测值（按批次序 72–73，总审 P2），`preference.candidate` 不在注册表 | 测试 11①；重算方法见 §7 |

---

## 7. 口径变化（总审 P2 修订：全部改「开工实测 + 本批增量 0」口径；合入后按总则逐项重算并记录）

**本批对五项口径的增量全部为 0**；绝对值按批次顺序已非基线 be345bc 的 63/20/12/v6/8——开工前 PA-0B（64/20/12/v6/8）、PA-0D（71/21/13/v7/9）、PA-0D-gap（72–73/21/13/v7/9）已合入（README.md:89-96）。**开工时先实测记录 census，合入后五项必须与开工实测值逐一相等**：

| 口径 | 开工预期（批次序推算，仅供参考） | 本批增量 | 合入后判定 |
|---|---|---|---|
| Agent 工具 | 72–73（PA-0D-gap 区间；写单时点基线 63 已过时） | **0** | `specs()` 总数 == 开工 census 实测值 |
| 备份键 | 21（20 + PA-0D 的 `ledgerBudget`） | **0** | 键集合 == 开工实测集合 |
| 清空槽 | 13（12 + PA-0D 槽） | **0** | `clearSlots` 逐个点数 == 开工实测 |
| Journal | v7 | **0** | `kClearJournalVersion` == 开工实测值 |
| ModuleKey | 9（PA-0D 后）；`DataCenterModule` 与 `ModuleKey` 分开点数，各以开工实测为准 | **0** | 两枚举值数 == 开工实测 |

计算过程（为什么增量是 0）：
- 工具：不新增任何 `*_tools.dart` 的 `specs()` 条目；`preference.candidate` 是请求级内部 `ToolSchema`，不进注册表。重算方法：逐个数各 `*_tools.dart` 中 `specs()` 返回的实例数并用工具 id 交叉核对；**禁止用 `grep "id: '"` 代替**——`todo_tools.dart`、`sleep_tools.dart` 内 schema 示例位也有 `id: ''`，会多算（核对员实证）。分域分布本章不改变任何域的工具数，写单时点的分布值（notes 5、ledger 6 等）已因 PA-0B/PA-0D 过时，**一律以开工实测为准，不列具体值**。
- 备份键：`coreExportPayload()` 键 + `exportBackup()` 追加键逐个点数（写单时点三记忆键写入处 storage_service.dart:3048-3050，行号随前置批漂移）。本章改动全在 `preferences` **键内**（条目新字段 + 信封 `rejectedCandidates`），不加键；不记模式对话不写 `chat` 键（备份读该键，符号定位：`exportBackup` 内对 `StorageKeys.chat` 的读取；写单时点 :2992），天然不进备份。新增两个设置轻偏好键（`cc_helper.pref_confidence_threshold`/`cc_helper.pref_candidate_ttl_days`）走 `shared_preferences`，不在上述任何键内，不计入口径。
- 清空槽：`clearSlots` 列表逐个点数（符号定位：storage_service.dart 的 `clearSlots` 常量；写单时点 :154-167 十二槽，PA-0D 后十三槽）。过期偏好与冷却记录随 `preferences` 槽清。
- Journal：`kClearJournalVersion` 常量（写单时点 :174 = 6；PA-0D 后 = 7）。槽位表不动则版本不动。
- 模块：`ModuleKey`（storage/backup.dart:55-79 起的枚举）与 `DataCenterModule`（data_center_models.dart:19）各自单独点数，本章不碰。
- 另列（非五项 census 口径）：`CardModule` 枚举本批 **+1**（新增 `preferenceCandidate`；写单时点 10 值 → 11）。后续批次引用其前值时以开工实测为准（总审 P10 已对 PA-2A 提同类要求）。

落盘形态说明（裁决 7）：读侧补默认值上线后，任意一次偏好写（`_mutate` 整表重写）会把**全部**条目的 `confidence`/`expiresAt` 与信封 `rejectedCandidates` 一起落盘；这是预期行为，验收按此口径，备份恢复链读旧/新信封均兼容（decode 补默认 + 信封字段可选）。

---

## 8. 验收对照（设计 1.6 逐条映射）

| # | 验收标准（设计原文） | 映射 |
|---|---|---|
| 1 | 「关于你」页三区块齐全：事实（仅 enabled）、偏好（仅 active，带来源与生效时间）、本周摘要（只读，带生成时间）；逐条删除后摘要页即时刷新，删除只影响本条 | 步骤 7；测试 7①-④ |
| 2 | 偏好新增 confidence/expiresAt：手动记录默认 1.0/不过期；纠错沉淀默认 0.7/不过期；候选提议默认 0.5/90 天过期；旧数据读侧补默认值、不判损坏 | 步骤 1/3；测试 1④、3①③ |
| 3 | 低可信度（<0.5）偏好不进上下文、不随请求发送，只在候选区可见 | 步骤 4；测试 4①、12⑦；「候选区可见」= 记忆页 pending 列表（复用现有区，设计 1.7） |
| 4 | 过期偏好自动停用、保留在本机、「已过期」分组可见、可一键恢复或删除；摘要页不列过期偏好（评审 C1/C8 回修：过期 `pending` 可「确认生效」或「不用此条」[删除并写 7 天冷却]；过期 `active` 可「恢复生效」或走现有确认门「忘记」；见裁决 11） | 步骤 8；测试 8②③④、7⑥ |
| 5 | 不记模式开启后，该次对话不产生候选提议、不写聊天历史键、不进备份；关闭后不补记 | 步骤 9/10；测试 10①②④（「不进备份」由「不写 chat 键 + 备份只读该键（`exportBackup` 内 `StorageKeys.chat` 读取，写单时点 storage_service.dart:2992）」保证） |
| 6 | 对话里检测到候选偏好只生成待确认提议：每轮最多 1 条；去重与 7 天拒绝冷却生效；不确认不进上下文 | 步骤 11/12；测试 12①③④⑤⑦ |
| 7 | 全量测试通过（东八区；除 4 个已知时区失败外全过）；flutter analyze 干净 | 步骤 14（流程串行执行，施工会话不自行运行） |

人工检查项（无自动化断言，评审走查）：
- 「关于你」摘要页文案只呈现事实（「你说过…」「你确认过…」），无评价、无建议；偏好内容原样呈现不改写（设计 1.3.1 文案纪律）。
- 不记模式提示行文案与设置页说明行文案一致表述「不存记忆、不进历史、不进备份」范围（1.3.5）。

---

## 9. 风险与待定项

### 9.1 风险

1. **与前序/后续批次的同文件冲突**（核对员 overlapFiles 实证 + 总审 P7 修订）：`settings_page.dart`（本批落「对话」组三行，须连带更新 PA-0C-gap 的 W1 断言；后续第九章相关批不再有「迁移」动作）、`chat_page.dart` / `chat_composer.dart`（PA-0C 的裁剪提示行与本批不记模式提示行同在输入区上方，注意共存不重叠）、`chat_controller.dart`（PA-0C 改发送组装与历史路径、本批改闸口与检测，改动点交错）、`cards.dart` / `result_card.dart`（本批候选卡要动 `CardModule` 与三处 switch；PA-0D 的 7 个订阅工具未动这两个文件——订阅工具复用既有模块卡，跨章评审意见 P6 更正）、`storage_service.dart`（第一/四/六章改备份键与清空槽）、`preference_store.dart`（信封 version 恒 1 的兼容假设：他章若动备份恢复链需同步确认）。**口径免责面（总审 P2 扩展）**：本批声明「增量 0」的五项口径及 `CardModule` 值数，在他章合入后都会变——后续任何批次引用本批写下的数字都必须按其开工实测重算，不得照抄；本批自己的断言一律引用开工 census 实测值。先后进入同一区域时，保留本章语义、合并对方改动，冲突先报告不硬冲。
2. **LLM 提议稳定性**：模型可能不调用 `preference.candidate`、或带非法参数；行为兜底为「丢弃、不崩、无失败卡」（测试 11③）。该路漏检不阻塞验收（规则路独立成立）。
3. **流式事件顺序**：内部工具的 `ToolCall*` 事件与正文 `TextDelta` 混排时，控制器现有分发逻辑需保持「正文先上屏、工具调用后处理」的既有语义；回归 `test/chat/tool_flow_test.dart` 与 `test/agent/tool_call_split_e2e_test.dart`。
4. **历史写盘有双写口（评审 P2 扩）**：不记模式的「不进历史」闸必须盖两个口——① 文本/卡片路径 `_historyAppend`（调用点很多，写单时点实测 11 处：chat_controller.dart:602、:1469、:1753、:1887、:1938、:2289、:2547、:2595、:2743、:2762、:2806；PA-0C 合入后会增减，以 grep `_historyAppend` 实测为准，闸在方法入口统一短路，不得散布判断）；② **语音路径 `_persistVoiceEntry` 的 append 分支**（chat_controller.dart:851，调用点 sendVoice 的 :633 持久化，先于文本路径、绕过 `_historyAppend`——只闸 ① 会让「不进历史、不进备份」承诺被语音消息击穿，备份读的正是同一个键）。replace 分支经核对无害（chat_history.dart:336-339 对不存在 id 直接 return）。
5. **OutboundGuard 误拦**（裁决 2 末）：附加内部 schema 后须回归 `test/agent/outbound_guard_test.dart`。
6. **`propose` 签名变更是 API 破坏性改动（评审 P3① 后扩大）**：返回值改枚举 + 新增 `source`/`confidence`/`expiresAt` 参数。现有生产调用方仅两处——记忆页编辑器（personal_memory_page.dart:879 `controller.propose(...)`，入口 `_propose` 在 :610）与 controller 透传（preference_controller.dart:27）；本次已全仓检索 `.propose(` 确认无第三处，改签名前施工者须复检一遍。

### 9.2 待定项（已按工单拍板施工，用户如有异议可推翻后重开小批）

| # | 事项 | 工单拍板 | 备选（未采用） |
|---|---|---|---|
| 1 | 冷却记录存放 | `preferences` 信封内 `rejectedCandidates` 字段（裁决 1） | 独立存储键（破坏备份键 20 口径，弃）；内存冷却（杀进程失效，口径落空，弃） |
| 2 | LLM 提议承载 | 请求级内部 schema + 控制器 `_onToolCalls` 内摘出拦截（裁决 2，评审 P1 修订定位） | 正文尾部标记协议（流式上屏会闪现标记、剥离复杂，弃）；暂缓 LLM 路（Q6 已定启用，弃）；在 `agent_loop.dart` 循环体内拦（须改该文件且把业务分支下沉到 agent 层，弃） |
| 3 | 候选提议 source | 固定 'correction'（裁决 3） | 新增第三 source 值（decode 兼容破坏，弃） |
| 4 | 追加超 200 字 | 固定句 + 截断原文尾部（裁决 4） | 拒绝追加 / 整条判损坏（文档未定义且伤害用户，弃） |
| 5 | 已有 pending 时新候选 | 静默丢弃（裁决 5） | 覆盖旧 pending（替用户做决定，弃）；排队（违背「一次只一条」硬约束，弃） |
| 6 | 设置落点 | 「对话」组（PA-0C 建、PA-0C-gap 补至五行）内追加三行 + 轻偏好两键；连带更新 `chat_multi_session_test.dart` W1 断言 5→8（裁决 6，总审 P7 修订） | 曾拍板「智能助手」组 + 「第九章建组后迁移」（前提在批次顺序下永不发生，总审 P7 推翻，弃） |
| 7 | 过期时长档位 | 30/90/180 天，默认 90（裁决 6） | 自由输入（校验成本高、误填风险，弃） |
| 8 | 候选卡文案 | 对话内「确认生效 / 不用记」；记忆页现有卡不动（裁决 9） | 全局统一为「不用此条」（扩大无关回归面，弃） |
| 9 | 设计文档两处内部矛盾的执行口径（裁决 10，评审 P5 补登记） | 候选提议一律 confidence=0.5 + 过期时长按设置档位（与设计 1.3.2 表/1.6/1.3.6 一致）；1.3.4「仅 `< 0.5` 才 90 天过期」与 1.3.2「可信度取阈值本身」两句不采用；**列入总账「设计文档问题与待定事项」，由收尾批回填设计文档表述** | 按 1.3.4 原句执行（候选永不过期、过期时长设置沦为死键，与 1.6 验收冲突，弃）；候选可信度随阈值档位变（1.3.2「取阈值本身」字面口径，阈值改档后分档语义漂移，弃） |
| 10 | 分层：`storageSessionProvider` / `StorageSession` 下沉（评审 C5，已回修） | **已下沉**：新增 `storage/storage_session.dart` 容纳 `StorageSession`（原 `agent/persisted_data.dart`）与 `storageSessionProvider`（原 `chat/chat_controller.dart`）；`memory/preference_controller.dart`、`memory/personal_memory_controller.dart`、`today/today_page.dart` 改从 storage 层取 provider，`memory/weekly_summary_controller.dart` 的 provider 也改从 storage 层（`toolServicesProvider` 仍来自 chat）；`agent/persisted_data.dart` 与 `chat/chat_controller.dart` 各自 re-export 兼容旧引用（含单测 override）。chat→memory→chat 的 import 环断开；`storage_service.dart` 未改 | 单开分层批次（第三方复核两次拒绝延迟，弃）；只删 `preference_controller.dart` 对 chat 的 import（provider 仍留在 chat，反向依赖面未收敛，未采用） |

### 9.3 执行前提

- **开工先做口径 census**：实测记录工具数 / 备份键集合 / `clearSlots` 槽数 / `kClearJournalVersion` / `ModuleKey` 与 `DataCenterModule` 值数（预期 72–73 / 21 / 13 / v7 / 9 / 8，README.md:89-96 批次序推算），写入测试常量或提交说明；本批全部口径断言引用实测值，预期值仅供参考（总审 P2）。
- 施工前 `git status` 确认工作树干净。
- 分析/测试/构建由流程串行执行；施工会话不运行 flutter/dart/gradle（本机资源约束）。
