# 工单 PA-0D-gap：补齐 P1-3 已定缺口（暂停/启用聊天工具、首次扣款月锚、简报附加块、自定义预算周期、分支设计文档对齐裁决）

- 批次：**PA-0D-gap**（施工批次，紧随 PA-0D 合并批，单独提交、单独评审）
- 前置：PA-0D 已完成——分支代码已在 main（独立键 `shelf-life-manager-v1_ledger_budget`、7 项工具、命令层 / 确认流 / 卡片 / 备份清空接线），分支设计文档 `docs/android/requirements/ledger/p1-3-budget-subscription.md` 已在仓库
- 设计依据：`docs/android/requirements/personal-agent-design-2026-12-10.md` 第六章 2.3（功能需求）、2.5（明确不做项）、2.9（开放问题 Q1–Q5，**全部已由用户于 2026-12-10 拍板**）+「总则」
- 流程依据：README §6.2 施工批次固定流程（每步一名新施工员、两位评审员分头挑毛病、修订复核、门禁、口径对账、提交前守卫、提交）
- 行号说明：本单「路径:行号」为写单方 2026-12-11 核对值（PA-0D 合并后部分行号会漂移，**施工以符号名定位**）。标注「分支 `文件:行`」的指 `git show origin/p1-3-ledger-budget:<路径>` 的分支侧行号；其余为 main 侧当前值。

---

## 1. 目标与范围

### 1.1 目标（一句话）

把设计文档第六章 2.9 已裁决的四个缺口（Q5 改锚、Q1 周期自选、Q4 聊天工具暴露、Q3 简报附加块）实现掉，并把分支设计文档按已定裁决与合入后实数改写对齐；完成后口径为 **72–73 / 21 / 13 / v7 / 9**（README §5 预期区间）。

### 1.2 做什么（对应五项）

1. **Q5**：订阅扣款月锚从「登记月」改为「首次扣款月」，登记时由用户指定。
2. **Q1**：预算周期自然月 / 自定义周期自选（设置里选），自定义周期键按周期起止生成。
3. **Q4**：暴露订阅暂停 / 启用聊天工具（1–2 个，口径定数后重算工具总数并同步最终口径）。
4. **Q3**：简报「待确认账单」联动附加块（只提醒、不自动入账）。
5. **分支设计文档改写**：§0/§2/口径数字全部按已定裁决与当前 main 实数重写。

### 1.3 明确不做项（防止顺手扩范围）

- **不做分类预算、预算超支提醒、订阅价格变动提醒**（设计文档 2.5；涉及评价口径，需另立项先过 PRD 裁决——冻结纪律）。
- **不做订阅修改工具**（删了重登即可，2.3.5）。
- **不做恢复（import）入口**（2.5，随第一章 P0-C 另批）。
- **简报只提醒、不自动入账**：附加块绝不调 `ledger.add`、绝不改账单状态（不确认、不忽略）。
- **不改预算 / 订阅以外的任何域**；不动清空槽表、备份键集合、journal 版本、`ModuleKey` 枚举（本批不新增键 / 槽 / 模块）。
- **不改主设计文档** `docs/android/requirements/personal-agent-design-2026-12-10.md`。边界含义（工单总审 P8 统一口径：「内容性修正随批改、数字回填归 PA-4A」）：「不改」指本批不做**数字回填与全文口径对齐**——第六章 2.7 的按旧基线推算的过期数字、附录三最终口径表、2.3.1/2.3.2 的「现状描述与裁决目标混写」行文，统一归收尾批 PA-4A；「随批改的内容性修正」三类（已拍板做项移出不做项表、实现记录补写、走查结果填入）第六章均无，故本批对主设计文档零改动。分支设计文档 `p1-3-budget-subscription.md` 的改写不受此条约束——它是本批交付物（见第 6 步）。
- **不动主信封 `schemaVersion`**；预算周期字段在既有独立键信封内扩展（见 3.1 Q1 的版本说明）。
- 除本单清单文件外不改任何文件；确需动清单外文件先停下说明。

---

## 2. 前置事实（写单方已核对，施工按此起步）

| # | 事实 | 依据 |
|---|---|---|
| 1 | **纯函数层已按 `startMonthKey` 锚实现**：`budgetIsDueMonth` 签名含 `startMonthKey`，注释即「以 startMonthKey 为锚：间隔月数的整数倍才扣」，早于起始月返回 false、起始月是第 0 个扣款月 | 分支 `cc_helper_app/lib/core_logic/ledger/budget.dart:66–79`（写单方逐行读过）；**Q5 不需要改纯函数签名** |
| 2 | 命令层 `addSubscription` 无 `startMonthKey` 形参，`startMonthKey` 取登记月兜底 | 分支 `ledger_budget_commands.dart:94`（形参表）与 :116（`${now.year}-…`） |
| 3 | 工具层 `ledger.subscription.add` schema 无 `startMonthKey`：required `['name','amount']`（:414）、askable `['name','amount','dayOfMonth']`（:418）、properties 仅 name/amount/period/dayOfMonth/category；:627 的 `startMonthKey: ''` 只是 Subscription 构造 fallback | 分支 `ledger_budget_tools.dart` |
| 4 | 模型 `MonthlyBudget` 仅 `monthKey`+`amountCents`；`setBudget` 仅收 `monthKey`+`amountCents`（同月覆盖）；`ledger.budget.set` required / askable 仅 `['amount']`；设置页无周期自选（分支 grep「周期」零命中） | 分支 `envelope.dart:521`、`ledger_budget_commands.dart:61`、`ledger_budget_tools.dart:191` |
| 5 | 分支恰 7 个工具 id，无暂停 / 启用；卡片启用开关走命令层 `setSubscriptionActive`（命令层已备好） | 分支 `ledger_budget_tools.dart:167/267/380/545/857/963/1136`；`ledger_budget_card.dart:282`→`:327`；`ledger_budget_commands.dart:151` |
| 6 | 简报 `extrasProvider` 机制在 main 已备：构造参数（`briefing.dart:254`）、字段（:271）、`_extras`（:531–541，无提供方 → 空、抛错 → 如实标「读取失败」）；构造点在 `chat_controller.dart:2483`（:2494 调 `engine.briefingExtras`，定义在 `cross_domain.dart:607`）；既有测试先例 `cross_domain_test.dart:317`（接线）与 :338（读失败） | main 侧逐处核对 |
| 7 | 分支 `ledgerBudgetProvider` 读口径 = 幂等 `ensureBillsForMonth` + store 读侧；provider 注释明示「读时按需生成当月待确认账单（幂等；生成本身不产生任何账目）」，且 watch ledgerBudget 与 ledger 两个 revision | 分支 `data_center_controller.dart:462–470`（provider 定义于 :467） |
| 8 | 分支设计文档待改写处：:7/:9 §0「需用户裁决」；:42-43「15 键 → 16 键、8 槽 → 9 槽、journal v3 → v4」；:48「以登记月为锚」；:74「注册表 51 → 58 项」（全 114 行） | `git show` 分支该文件 |
| 9 | PA-0D 后口径基线：工具 71、备份键 21、清空槽 13、journal v7、`ModuleKey` 9（README §5 预期；以 PA-0D 实际对账结果为准） | README §5 批次表 + `tools/census.mjs` |
| 10 | 命令层既有可复用校验：`budgetIsMonthKey`（月份格式）、`budgetPeriodMonths`（周期 → 月数） | 分支 `budget.dart`（`budgetIsDueMonth` 内调用，:70–76） |
| 11 | 命令层 `addSubscription` 的生产调用点**恰两处**（`git grep` 分支 lib 实测）：工具层 `ledger_budget_tools.dart:464` 与数据中心卡片「登记订阅」弹层 `ledger_budget_card.dart:612`——后者现只传 name / amountCents / period / dayOfMonth，**无 startMonthKey**；Q5 改必填后卡片不加输入即编译失败 | 分支两文件 `git grep` 实测 |
| 12 | 读侧三处都按自然月精确匹配，自定义周期键读回即坏 / 查不到：①store `_normBudget`（`storage_service.dart` `LedgerBudgetStore` 内 :1155）强制 `budgetIsMonthKey(monthKey)` 才收、否则按损坏丢条目；②`ledger.budget.query`（`LedgerBudgetQueryTool.execute`，`ledger_budget_tools.dart` 约 :286–370）按 `candidate.monthKey == 月份` 找预算、已用按 `services.ledger.list(monthKey:)` 按月聚合；③`ledgerBudgetProvider`（`data_center_controller.dart:479–490`）同款精确匹配 + 按月聚合 | 分支三文件逐一读过 |
| 13 | 命令层覆盖现规则 = **同 `monthKey` 即覆盖、与金额无关**：`setBudget`（分支 :61–84）按 `monthKey` 过滤旧条目后新增；既有测试「设预算：同月重复设置 = 覆盖，不新增」（`ledger_budget_store_test.dart:190`）无同额限定 | 分支 `git show` 实测 |
| 14 | 执行器写类去重按 `businessKey` / `isSameBusiness`：同作用域同工具命中即复述既有结果、第二次不执行（`tool_executor.dart:161–220`）——setActive 的键构成若只按订阅 id，同消息「先停后启」会被误去重 | main `cc_helper_app/lib/agent/tool_executor.dart` 读过 |

---

## 3. 涉及文件清单

### 3.1 Q5：以首次扣款月为锚

- **修改** `cc_helper_app/lib/agent/commands/ledger_budget_commands.dart`：`addSubscription` 增加必填命名参数 `startMonthKey`（`YYYY-MM`），用既有 `budgetIsMonthKey` 校验格式，非法 / 缺失返回稳定原因码交工具层追问；**删除登记月兜底**（分支 :116）。
- **修改** `cc_helper_app/lib/agent/tools/ledger_budget_tools.dart`：`ledger.subscription.add` 的 `properties` / `required` / `askableFields` 各加 `startMonthKey`（描述写明「首次扣款月，如 2026-02」）；缺失时按歧义阶梯**追问一次，不猜**。
- **修改** `cc_helper_app/lib/data_center/ledger_budget_card.dart`：「登记订阅」弹层增加「首次扣款月（`YYYY-MM`）」输入并传给 `addSubscription`——卡片是命令层的另一处生产调用点（分支 :612，事实 11），`startMonthKey` 改必填后不加输入卡片编译必失败，且不满足「登记时由用户指定」语义。
- **修改（可选，仅注释）** `cc_helper_app/lib/storage/envelope.dart`：`Subscription.startMonthKey` 字段注释语义改为「首次扣款月（登记时用户指定）」；字段本身已存在，模型与序列化不动。
- **不修改** `cc_helper_app/lib/core_logic/ledger/budget.dart`（事实 1：锚逻辑已在）。
- **修改测试**：`test/storage/ledger_budget_store_test.dart`、`test/agent/ledger_budget_tools_test.dart`、`test/core_logic/ledger_budget_test.dart`、`test/data_center/ledger_budget_card_test.dart`（用例见第 5 节）。

### 3.2 Q1：自定义预算周期

- **修改** `cc_helper_app/lib/storage/envelope.dart`：`MonthlyBudget` 增加字段 `periodType`（`'month'` | `'custom'`）、`periodStart` / `periodEnd`（`YYYY-MM-DD`，仅 custom 必填）；唯一键沿用 `monthKey` 字段——自然月 = `YYYY-MM`（与现状一致），自定义周期 = 按起止生成的周期键（推荐 `'$periodStart..$periodEnd'`）。`toMap`/`fromMap` 同步；**读侧对缺字段给默认 `month`（向后兼容）；信封版本保持 1**——P1-3 尚未发布过任何用户设备，无存量数据。
- **修改** `cc_helper_app/lib/core_logic/ledger/budget.dart`：新增纯函数——周期键生成（自然月 / 起止拼接）、区间判断（某日 / 某月是否落在周期内）、区间已用聚合辅助（零 Flutter 依赖，可被纯 Dart 单测消费）。
- **修改** `cc_helper_app/lib/agent/commands/ledger_budget_commands.dart`：`setBudget` 增加 `periodType` / `periodStart` / `periodEnd` 可选参数（缺省 = 自然月，现行为不变）；校验：custom 时起止格式合法、`start <= end`；覆盖与重叠的判定顺序固定——**同周期键重复设置 = 覆盖（不论金额，沿用分支现规则：`setBudget` 按 `monthKey` 过滤旧条目后新增，分支 :76–80、事实 13），该判定先于重叠检查**；其余与现有预算周期日期区间重叠 → 拒绝并给稳定原因码（同一时刻至多一条生效，推荐口径，见待定项 2）。
- **修改（读侧①）** `cc_helper_app/lib/storage/storage_service.dart`：store 读侧 `_normBudget`（`LedgerBudgetStore` 内，分支 :1155）现强制 `budgetIsMonthKey(monthKey)` 才收、否则按损坏丢条目（事实 12①）——周期键扩为两种格式（自然月 `YYYY-MM` / 自定义起止键）后同步兼容；「预算同月重复 = 损坏」的唯一性校验同步改为同周期键重复。
- **修改（读侧②）** `cc_helper_app/lib/agent/tools/ledger_budget_tools.dart`：`ledger.budget.query` 现按 `candidate.monthKey == 月份` 精确匹配、已用按 `services.ledger.list(monthKey:)` 按月聚合（`LedgerBudgetQueryTool.execute`，分支约 :286–370，事实 12②）——改为按周期区间找当期适用预算 + 按区间聚合已用（消费上条 budget.dart 的区间辅助）；本条与 `ledger.budget.set` 加参数是同文件两处改动，都要做。
- **修改（读侧③）** `cc_helper_app/lib/data_center/data_center_controller.dart`：`ledgerBudgetProvider` 同款精确匹配 `budget.monthKey == monthKey` + 按月聚合已用（分支 :479–490，事实 12③）——同步改按周期区间，卡片「预算行对自定义周期如实显示周期起止」才可实现。
- **修改** `cc_helper_app/lib/agent/tools/ledger_budget_tools.dart`：`ledger.budget.set` properties 加 `periodType`（可选，默认 `month`）与 custom 起止两参数；askable 相应增加（custom 起止缺失追问一次，不猜）。
- **修改** `cc_helper_app/lib/data_center/ledger_budget_card.dart`：「设置预算」弹层加「自然月 / 自定义周期」选择与起止日期输入；预算行对自定义周期如实显示周期起止。
- **修改（按需）** `cc_helper_app/lib/settings/settings_page.dart`：仅当周期自选需要设置页入口或「清空预算与订阅」文案需同步时改；默认不动。
- **修改测试**：`test/core_logic/ledger_budget_test.dart`、`test/storage/ledger_budget_store_test.dart`、`test/agent/ledger_budget_tools_test.dart`、`test/data_center/ledger_budget_card_test.dart`。

### 3.3 Q4：暴露订阅暂停 / 启用聊天工具

- **修改** `cc_helper_app/lib/agent/tools/ledger_budget_tools.dart`：新增写工具（**推荐方案 A：1 个 `ledger.subscription.setActive`**，参数 `id` 必填 + `active` 布尔必填（缺失追问「停用还是恢复？」），直接调命令层 `setSubscriptionActive`；**`businessKey` / `isSameBusiness` 键构成必须含 `active`**（推荐键 = `id + active`）：同 id 同 active 重复设置 = 同笔业务、复述既有结果，同 id 异 active 是两次不同设置——若只按订阅 id 做键，执行器会把同一条消息里「先停用 X 再恢复 X」按同笔业务去重、第二次不执行（`tool_executor.dart:161–220`：`lookup` 命中或 `isSameBusiness` 命中即 replay，事实 14）；**同消息先停后启 = 两步都执行**；备选方案 B：2 个 `ledger.subscription.pause` / `ledger.subscription.resume`（id 天然不可变，无需含状态的键构成），其余同构）。两案都符合设计文档 Q4「1–2 个」；**不走确认门**（暂停 / 启用可逆，非删除）；返回值只含状态事实、无评价文案。
- **修改** `cc_helper_app/lib/agent/tools/tool_registry_impl.dart`：注册新工具、头注释计数改定数（72 或 73，写明构成）。
- **修改测试**：`test/agent/ledger_budget_tools_test.dart`、`test/agent/tool_registry_test.dart`。

### 3.4 Q3：简报待确认账单附加块

- **新增** `cc_helper_app/lib/agent/ledger_budget_briefing.dart`：`ledgerBudgetBriefingExtras`（纯 Dart 函数，经 `ToolServices.ledgerBudgetCommands` 取读侧，**不依赖 Flutter provider**）——按与 `ledgerBudgetProvider` 相同口径读当月待确认账单（幂等 `ensureBillsForMonth` + store 读侧，见事实 7）；有待确认账单 → 返回**恰好 1 条**中性提醒（条数 + 金额合计 + 引导「到数据中心 → 预算与订阅确认入账」）；无 → 空列表；读失败 → 返回 1 条如实标「读取失败」的条目（文案模式沿用 `briefing.dart:531–541` `_extras` 口径）。
- **修改** `cc_helper_app/lib/agent/briefing.dart`：`LocalBriefingBuilder` 增加可选参数 `ledgerBudgetExtrasProvider`（构造 :254 / 字段 :271 对称加）；`_extras`（:531–541）改为**两来源顺序拼接、各自 try/catch 如实标失败**；无第二个 provider 时行为与现状完全一致（保持原六 / 七块，注释 :248「无值时保持原六块」语义不变）。
- **修改** `cc_helper_app/lib/chat/chat_controller.dart`：构造点（:2483，:2494 一带）传入新 extras 函数。
- **新增测试** `cc_helper_app/test/agent/ledger_budget_briefing_extras_test.dart`；**回归** `test/agent/briefing_test.dart`（含 :153「无摘要时保持原六块」既有用例）。
- 说明：本项未把 `data_center/data_center_controller.dart` 列入必改清单——简报附加块走 agent 侧 `ToolServices` 读侧，不经 Flutter provider（与核对员 workItems 的 touches 略有出入，已在待定项 6 说明理由）。

### 3.5 分支设计文档改写

- **修改** `docs/android/requirements/ledger/p1-3-budget-subscription.md`（全 114 行按需重写，改写点见第 7 步）。

### 3.6 清单外必要同步（施工中申报补记，评审 C4）

- **修改** `cc_helper_app/test/agent/agent_loop_test.dart`（不在本单清单内）：其「工具 schema 投影到 LLM 请求」用例的**工具数钉子** `expect(schemas.length, 72)` 必须与本批新工具数同步（Q4 定方案 A → 71 + 1 = 72）——与 `tool_registry_test.dart` 的钉子同性质，不改则全批测试红、与 census 侧失配。改动只此一行钉子与相邻注释，无其它内容（2026-12-12 修订批核对）。后续同类工具数钉子出现处可直接列入清单。

---

## 4. 分步清单（每步一句话，按依赖排序）

1. **Q5 改锚**：`addSubscription` 加必填 `startMonthKey` 形参（`budgetIsMonthKey` 校验、删登记月兜底），`ledger.subscription.add` 的 properties / required / askable 同步加 `startMonthKey`（缺失追问一次），卡片「登记订阅」弹层同步加「首次扣款月」输入并传参（分支 :612 调用点，事实 11），并按第 5.1 节补 / 改测试——纯函数层不动。
2. **Q1 周期（写侧 + 读侧三处）**：`MonthlyBudget` 加周期字段（读侧兼容、信封版本保持 1），`budget.dart` 加周期键 / 区间纯函数，`setBudget` 命令与 `ledger.budget.set` 工具加周期参数（同周期键覆盖先于重叠判定、重叠拒绝、缺起止追问），读侧三处同步改周期区间（`_normBudget` 兼容两种键、`ledger.budget.query` 区间查找与区间已用、`ledgerBudgetProvider` 同步，事实 12），预算弹层加自然月 / 自定义选择，并按第 5.2 节补测试。
3. **Q4 工具**：新增暂停 / 启用写工具（推荐 `ledger.subscription.setActive`，`businessKey`/`isSameBusiness` 含 `active`、同消息先停后启两步都执行；若评审定方案 B 则为 pause / resume 两个），注册进 `tool_registry_impl.dart`，并按第 5.3 节补测试。
4. **口径重算**：`tool_registry_impl.dart` 头注释与 `test/agent/tool_registry_test.dart` 工具数钉子改定数后实数（72 或 73，写明构成 71 + N），跑 `node tools/census.mjs --expect <脚本给定预期>`；确认备份键 21 / 清空槽 13 / journal v7 / `ModuleKey` 9 不变（本批不新增键 / 槽 / 模块）。
5. **Q3 附加块**：新增 `ledger_budget_briefing.dart` 只读 extras 函数，`LocalBriefingBuilder` 加可选 provider 参数并在 `chat_controller.dart:2483` 构造点接线（两来源各自 try/catch 如实标失败），并按第 5.4 节补三态测试与简报回归。
6. **分支设计文档改写**：§0「需用户裁决」改「已裁决选 A（2026-12-10）」；扣款锚改「以首次扣款月为锚（登记时用户指定 `startMonthKey`）」；补 Q1 周期自选、Q3 简报附加块、Q4 聊天工具暴露三节实现口径；§2 备份键 / 清空槽 / journal / `ModuleKey` 表述按合入后实数（21 键 / 13 槽 / journal v7 / **9 值**）重写（分支设计文档原文并无「六值 → 七值」字样——该措辞出自分支代码注释 `backup.dart:35` 等处与主设计文档 2.7 的转述：代码注释订正归 PA-0D 合并批注释层，主设计文档转述归 PA-4A）。**主设计文档零改动**（边界含义见 1.3：数字回填与全文口径对齐归 PA-4A；第六章无随批改的内容性修正项）。

---

## 5. 测试计划（不许出现没有有效断言的测试）

### 5.1 Q5（对应第 1 步）

| 测试文件 | 断言要点 |
|---|---|
| `test/core_logic/ledger_budget_test.dart` | **新增**：`budgetIsDueMonth` 以 2 月为锚的季度订阅 → 扣款月恰为 2/5/8/11 月；早于锚的月份返回 false；锚月本身即扣款月（既有用例全部回归，证明纯函数未被破坏） |
| `test/storage/ledger_budget_store_test.dart` | **新增**：`addSubscription` 传 `startMonthKey: '2026-02'` 落库后 `Subscription.startMonthKey == '2026-02'`；格式非法（`'2026-13'` / 空串）→ 稳定原因码不落库；**改既有用例**：原「登记 → 当月生成账单」用例显式传 `startMonthKey = 登记当月`（否则按新锚语义当月非扣款月、不生成——这是预期的行为变化，不是回归） |
| `test/agent/ledger_budget_tools_test.dart` | **新增**：schema required 含 `startMonthKey`；缺 `startMonthKey` → 追问一次且不落库；对话流程「2 月首次扣款的季度订阅」查询时在 2/5/8/11 月各生成恰一条账单 |
| `test/data_center/ledger_budget_card_test.dart` | **新增**：登记订阅弹层有「首次扣款月（`YYYY-MM`）」输入且提交时传给 `addSubscription`；缺该输入提交 → 与工具层同口径追问 / 必填校验拦截，不落库 |

### 5.2 Q1（对应第 2 步）

| 测试文件 | 断言要点 |
|---|---|
| `test/core_logic/ledger_budget_test.dart` | **新增**：周期键生成（自然月 `YYYY-MM`；自定义起止拼接且同起止同键）；区间判断（起止边界含端点）；区间已用聚合只计 `dateKey` 在区间内的支出；`budgetUsedPermille` 既有语义不变（null / 不截断用例回归） |
| `test/storage/ledger_budget_store_test.dart` | **新增**：`MonthlyBudget` 带 `periodType: 'custom'` 序列化 roundtrip 保真；**旧格式（无周期字段）读回默认自然月**（兼容性断言）；同周期键重复设置 = 覆盖不新增（**含同周期异额**，对齐分支现规则与「同月重复设置 = 覆盖」既有用例 :190）；与现有周期**重叠** → 稳定原因码拒绝不落库（含「同周期先覆盖、其余才判重叠」的顺序用例） |
| `test/agent/ledger_budget_tools_test.dart` | **新增**：`ledger.budget.set` 传 `periodType: 'month'` 行为与现状一致；custom 缺起止 → 追问一次；自定义预算查询返回「预算 / 已支出 / 已用 X%」且**文案仍不含评价词**（沿用既有超支钉住口径）；自定义周期键能被 `ledger.budget.query` 与 store 读侧收回（不判损坏），已用 = 区间内支出合计；未设预算仍如实说 |
| `test/data_center/ledger_budget_card_test.dart` | **新增**：设置预算弹层有「自然月 / 自定义周期」选项；选自定义时起止输入必填；卡片预算行对自定义周期显示周期起止（provider 区间读侧生效）；**回归**：既有卡片渲染 / 刷新用例全过 |

### 5.3 Q4（对应第 3–4 步）

| 测试文件 | 断言要点 |
|---|---|
| `test/agent/ledger_budget_tools_test.dart` | **新增**：`ledger.subscription.setActive`（或 pause / resume）成功返回订阅新状态事实字段；缺 `id` 失败；缺 `active` 追问一次；停用后再查询不生成新账单（对齐 store 层「暂停的订阅不生成新账单」既有断言）；恢复后恢复生成；`businessKey` 覆写——同一订阅同 active 重复 setActive 不产生第二条记录；**同一条消息先停用再恢复 → 两步都执行**（键含 `active`，不被同订阅身份去重，对齐事实 14 的执行器口径）；返回值无评价文案 |
| `test/agent/tool_registry_test.dart` | **改钉子**：`registry.tools.length` = 72（方案 A）或 73（方案 B）；新工具 id 在注册枚举内；与 `node tools/census.mjs --expect` 三边一致 |

### 5.4 Q3（对应第 5 步）

| 测试文件 | 断言要点 |
|---|---|
| `test/agent/ledger_budget_briefing_extras_test.dart`（新增） | **三态**：①有 2 笔待确认账单 → extras 返回**恰 1 条**，文案含条数与金额合计、含「确认入账」引导、不含评价词，且**断言账目仓储零新增**（只提醒不入账）、账单状态仍是 pending；②无待确认账单 → 返回空列表；③读侧抛错 → 返回恰 1 条如实标「读取失败」的条目（对齐 `cross_domain_test.dart:338` 先例） |
| `test/agent/briefing_test.dart` | **回归**：不传新 provider 时块数与现状逐块一致（基础 6 块 / 有本周摘要 7 块）；传新 provider 且无待确认账单时同样保持原块数（附加块机制零侵入） |

### 5.5 全批回归

`test/core_logic/ledger_budget_test.dart`、`test/storage/ledger_budget_store_test.dart`、`test/agent/ledger_budget_tools_test.dart`、`test/data_center/ledger_budget_card_test.dart` 全量 + `test/agent/tool_registry_test.dart` + 简报三件（`briefing_test.dart` / `briefing_health_test.dart` / `briefing_persisted_test.dart`）+ `test/storage/data_clear_module_test.dart`；最后 `node tools/census.mjs --expect <脚本给定预期>`。

---

## 6. 行为与边界纪律对照清单（评审员逐条核对）

抄自设计文档 2.4「行为与边界纪律」+ 总则相关纪律，每条给核对手段：

| # | 纪律（原文要点） | 本批核对手段 |
|---|---|---|
| 1 | **不做消费评价**：预算只存金额、不存评价 / 建议文案；超 100% 只呈现数字；分类预算、超支提醒、价格变动提醒不在本批 | `test/agent/ledger_budget_tools_test.dart` 评价文案钉住用例（含 Q1 / Q4 新路径）；grep 本批 diff 无「超支 / 建议 / 省」措辞、无价格变动检测逻辑 |
| 2 | **绝不静默记账**：生成账单不产生账目；只有用户确认才入账；Q3 附加块只提醒不自动入账 | `ledger_budget_briefing_extras_test.dart` 三态①断言账目仓储零新增；Q4 新工具只改 `active` 不触账目；确认流 `confirmSubscriptionBill` 本批零改动（diff 核对） |
| 3 | **指纹防重复**：确认先指纹找回，重复确认返回已记账目 id | Q5 / Q1 改动后重跑 confirm 组用例（5.5 回归）；`ledger_budget_billing.dart` 零改动（diff 核对） |
| 4 | **未设预算不伪装 0%**：`budgetUsedPermille` 未设返回 null，呈现「未设置预算」 | `test/core_logic/ledger_budget_test.dart` null 用例回归 + Q1 周期下查询用例断言 null 路径 |
| 5 | **扣款日钳制不挪月**：31 日订阅 2 月按 28/29 日算（Q2：账单归属扣款当月） | `budgetDueDateKey` 用例回归（Q5 改锚后仍成立——锚只影响「哪个月扣」，不影响钳制）；5.5 回归 |
| 6 | **删除与清空隔离**：删订阅不碰已入账账目；`ModuleKey.ledgerBudget` 只清预算 / 订阅 / 账单；「清空记账」不碰预算与订阅 | 本批不动删除 / 清空逻辑（diff 核对）；`test/storage/data_clear_module_test.dart` 回归 |
| 7 | **歧义阶梯**（总则）：缺字段追问一次、不猜值 | Q5 缺 `startMonthKey` 追问用例；Q1 custom 缺起止追问用例；Q4 缺 `active` 追问用例 |
| 8 | **写操作幂等 / businessKey**（总则） | Q4 setActive 覆写断言；Q1 同周期覆盖断言 |
| 9 | **文案如实 / 不说谎**（总则）：Q3 读失败如实标「读取失败」；简报文案不写做不到的承诺 | `ledger_budget_briefing_extras_test.dart` 三态③；文案走查（中性事实、无承诺句式） |
| 10 | **层级纪律**（总则）：`core_logic/` 零 Flutter 依赖；UI 只消费卡片 / tokens；写操作走命令层 | Q1 纯函数落在 `budget.dart`（无 Flutter import）；Q4 工具直调命令层 `setSubscriptionActive`；Q3 extras 为纯 Dart 函数经 `ToolServices` |
| 11 | **口径如实**（总则）：注释 / 钉子 / 源码 / census 四边一致 | 第 4 步产物 + `tools/census.mjs` 通过 |
| 12 | **设计文档冻结**（README）：主设计文档运行期不改 | diff 核对 `personal-agent-design-2026-12-10.md` 零改动；分支设计文档改写后与已裁决口径、合入后实数逐处一致（第 6 步人工核对） |

---

## 7. 验收对照

| 验收项 | 来源 | 验证手段 |
|---|---|---|
| 预算超支只提示事实（120% 三事实字段、无评价文案、120000/100000 → 1200） | 2.6 第 1 条 | 5.2 表工具层钉住用例 + `test/core_logic/ledger_budget_test.dart` 回归（5.5） |
| 每月只生成一条待确认账单 | 2.6 第 2 条 | 5.5 全量回归 + Q5 新用例（2 月锚季度订阅 2/5/8/11 各恰一条） |
| 确认幂等与指纹找回 | 2.6 第 3 条 | 5.5 confirm 组回归（实现零改动，改锚不得破坏） |
| 扣款日钳制不挪月 | 2.6 第 4 条 | 5.5 钳制用例回归 |
| 清空隔离 | 2.6 第 5 条 | 5.5 `data_clear_module_test` 回归 |
| 暂停 / 启用：聊天可停可恢复；停用不生成新账单；数据中心开关与聊天工具同走命令层 `setSubscriptionActive` | 2.3.2 + Q4 | 5.3 表用例 + 卡片既有用例回归 |
| 首次扣款月：登记时用户指定；`quarterly`/`yearly` 锚定非登记月 | Q5 裁决 | 5.1 表用例 |
| 预算周期自选：自然月 / 自定义；自定义周期键按起止生成；同周期覆盖、重叠拒绝 | Q1 裁决 | 5.2 表用例 |
| 简报附加块：有待确认账单时出现一条提醒；无账单保持原六 / 七块；失败如实标；不自动入账 | Q3 裁决 | 5.4 表三态 + 简报回归 |
| 分支设计文档：§0 不再是「需用户裁决」；不再是「以登记月为锚」；口径数字与合入后实数一致 | 第六章 2.0/2.7 + 复核结论 | 第 6 步人工逐处核对（对照 :7/:9/:42-43/:48/:74 旧位置）+ 工单总审 |
| 最终口径：工具 72–73 / 备份 21 / 槽 13 / journal v7 / `ModuleKey` 9 | README §5 | 第 4 步 `tools/census.mjs` 三边一致 |

---

## 8. 口径变化（计算过程与前后数字）

| 口径 | PA-0D 后（本批开始） | 本批后 | 计算过程 |
|---|---|---|---|
| Agent 工具 | 71（63 基线 + 1 P1-6 + 7 P1-3） | **72–73** | 71 + Q4 暂停 / 启用工具：方案 A 1 个（`ledger.subscription.setActive`）→ 72；方案 B 2 个（pause / resume）→ 73。Q5 / Q1 / Q3 均不加工具。README §5 预期区间 72–73 两端即此两案；定数后改 `tool_registry_impl.dart` 头注释与 `tool_registry_test.dart` 钉子，`census.mjs` 三边对账 |
| 备份键 | 21 | **21（不变）** | 本批不加键（预算周期字段在既有 `ledgerBudget` 独立键信封内） |
| 清空槽 | 13 | **13（不变）** | 本批不加槽 |
| journal | v7 | **v7（不变）** | 槽表未变不递进 |
| `ModuleKey` | 9 | **9（不变）** | 不加模块 |
| 模块数 | 8 | **8（不变）** | — |
| 独立键信封版本 | 1 | **1（不变）** | P1-3 未发布、无存量数据；Q1 新字段读侧缺省兼容（`periodType` 默认 `'month'`），无需升版本 |
| 简报块数 | 基础 6（+本周回顾 1 + 联动附加） | 基础 6（不变）+ 新增待确认账单附加块来源（0 或 1 条） | 附加块机制不变，只多一个来源；无账单时块数与现状完全一致 |

---

## 9. 风险与待定项

1. **Q4 工具数 1 个还是 2 个（待定）**：推荐方案 A（1 个 `ledger.subscription.setActive`，与命令层 `setSubscriptionActive` 一一对应、active 布尔天然覆盖停 / 启）；备选方案 B（2 个 pause / resume，对话更直白但多 1 个工具）。设计文档 Q4 只定「1–2 个」，README 预期区间 72–73 两案都兼容；**开工前由评审 / 用户定数**，定数后按第 4 步同步注释与钉子。
2. **Q1 自定义周期的两个口径细节（待定，已给推荐默认）**：①已用统计 = 周期起止区间内支出合计（推荐；备选「仍按自然月已用」但周期语义不完整）；②同周期键重复 = 覆盖先于重叠判定，其余日期区间重叠拒绝（推荐；同一时刻至多一条生效）。实现按推荐做，评审可改。
3. **Q5 的 required 变化是行为变化**：`startMonthKey` 进 required / askable 后，老对话流程登记订阅会多一次追问（缺字段追问一次的代价）；这是设计文档「登记时由用户指定，不再取登记月」的直接后果，不是缺陷。既有用例按 5.1 表显式传参更新。
4. **Q3 读路径会幂等生成当月待确认账单（待定，已给推荐默认）**：推荐与 `ledgerBudgetProvider` 同口径（幂等 `ensureBillsForMonth`，生成本身不产生任何账目、不入账——provider 注释即此语义）；备选「完全只读已生成账单」，但那样多数用户永远看不到提醒块（账单只在查询 / 卡片时生成）。实现按推荐做，评审可改。
5. **`briefing.dart` 是第二 / 五章共用面**：改动限于新增可选参数与来源拼接，不改基础六块口径与 `_extras` 既有失败文案；`test/agent/briefing_test.dart` 全量回归是硬门。
6. **与核对员 workItems 的 touches 对照（已按评审更新）**：`data_center/data_center_controller.dart` 现已列入 **Q1** 必改文件（`ledgerBudgetProvider` 的预算查找与已用聚合按周期区间，事实 12③；评审意见 gap-P2）；Q3 的 extras 仍走 agent 侧 `ToolServices` 纯 Dart 路径、不经 Flutter provider（构造点在 `chat_controller.dart:2483`）——该文件因 Q3 不改、只因 Q1 改。
7. **行号漂移**：PA-0D 合并与本批前序步骤都会移动行号；所有步骤按符号名 / 用例名定位，禁止按本单行号盲改。
