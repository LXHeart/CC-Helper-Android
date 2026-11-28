# 批 10 AC 台账承接（AC-MATRIX · 2026-11-28）

> **性质**：本文件**不重开 134 条分母**，只登记「批 10 修复后的口径变化与承接去向」。基线 = [批 9 AC 矩阵](../2026-11-27-batch9/AC-MATRIX.md)（134 = 122 独立 + 12 专业候选，闭合 D 26 + C 107 + R 1 + N/A 0 + U 0）。
> **分母与构成均不变**：AUX-AC-19 仍按原编号登记为专业候选，本批只把它的状态从「候选口径待验」改为「**已按候选口径实装、设备待验**」——用户 2026-11-28 只裁定「补实现」，**未逐项复核该候选条款本身**。
> 输入：批 9 AC 矩阵 + [全项目梳理报告](../../../development/handoffs/2026-11-28-batch10/INPUT-review-report.md)（72 条核实发现）+ [修复任务书](../../../development/handoffs/2026-11-28-batch10/FINDINGS-DIGEST.md) + [decisions.md](../../../android/history/decisions.md) AD-030~032。
> 纪律：**组件层通过 ≠ 设备通过**；本批新增口径不增加 AC 分母，只在原编号行内改判；新加的可验收断言以子项标注（如 TOOL-AC-12 的 5 秒窗）。
> 所有「已实现」均指**代码与组件层测试已落地**（批 10 实测数字以 `RESULTS.md` 为准，未回填处不冒称通过）。

## 一、本批口径变更总览（3 类）

| 类 | 说明 | 涉及 AC |
| --- | --- | --- |
| **A. 用户新答复（AD-030/031/032）** | 2026-11-28 三项新决定，改判原候选或未定格口径 | AUX-AC-19、TOOL-AC-11、TOOL-AC-12、PRO-AC-28 |
| **B. 实现已跟随既有 AD（AD-014/017/018/019/020/024）** | 需求文档此前载旧口径、批 10 才折入；**不是新用户决定** | AUX-AC-05/06/09/14/22、TOOL-AC-06/10/23、PRO-AC-11、CHAT §6（NOTE-AC-07~15 辅） |
| **C. 缺陷修复（无 AD 变更，只按既有 AC 与规格纠偏）** | 72 条发现中的实现缺陷 / 一致性问题 | B01-x、B02-x、B03-1、B04-x、B05-x、B06-x、B07-x、C0x、S0x 对应行（见 §三） |

## 二、受影响 AC 行（逐行改判）

### 2.1 AUX（数据中心与设置）

| 编号 | 批 9 状态 | 批 10 后状态 | 本批新增 / 修订口径 | 证据锚点 |
| --- | --- | --- | --- | --- |
| **AUX-AC-19** | C · **★候选口径** | **C · 已实现待验（候选性收敛）** | **AD-030（2026-11-28 用户答复）**：裁定「补实现」——「待办到期提醒」总开关 + 「待办默认提醒时机」行已实装，「到期提醒」行改标「物品到期提醒」；关闭 = 不投递不补投 + **既有 alarm 收敛**，重开按当时计划重建（不追发、不增额度）；两链互不影响。**来源标注**：用户裁的是「补实现」这一项；「默认开」与排除范围沿批 9 候选建议值与 PRO-AC-22 语义落地，**不是**用户逐字新确认。设备面仍待真机（**NR-W4**） | `settings_page.dart`（通知组四行）、`settings_models/store/controller`（`todoReminderEnabled` / `todoDefaultTiming`）、`publish_gate.dart` 门 0、`todo_alarm_bridge.dart:304-320`；测试 `settings/todo_reminder_switch_test.dart`、`notify/todo_switch_gate_test.dart`、`settings/todo_switch_alarm_convergence_test.dart` |
| **AUX-AC-05** | C | **C（口径扩六类）** | 备份信封由四模块扩为**六类**（notes/habits）+ **不含密钥与对话历史**；读取失败整体失败不以空数组冒充 | `settings_page.dart:900-912`（导出说明）、`test/settings/export_channels_test.dart`、S04-6 |
| **AUX-AC-06** | C | **C（口径更严）** | 六类清 + 密钥 + 临时态；**用户偏好保留（AD-014）**，本批修 C06-2 使体重单位 / 身高 / 目标也跨清空保留 | `storage_service.dart:1948-1955`、`test/storage/clear_journal_test.dart` J12 |
| **AUX-AC-09** | C（★旧「只读、页内无编辑按钮」） | **C（口径改判：可写）** | **AD-019**（2026-11-26 用户决定）：物品详情可编辑 / 删除 / **先别提醒 / 恢复提醒** / **标记已处理 / 恢复管理**；列表补「已处理」chip；「到对话中修改」保留为可选 | `module_detail_page.dart:233-247,794,847`、`module_list_page.dart:225-227,575-583,746`；测试 `data_center/module_state_actions_test.dart`、`data_center/data_center_test.dart:331` |
| **AUX-AC-14** | C | **C（行数四→六）** | **AD-019**：清空六行（+ 清空笔记 / 清空习惯）；「另三行同构抽测」扩为「另五行」 | `settings_page.dart:888-975`、`test/settings/data_group_clear_test.dart` |
| **AUX-AC-22** | C | C（不变）+ **补真机承接行** | 六类清空全部此前仅组件层证据（B08-1）；本批在真机矩阵补 **NR-W8**（清空全部 → 冷启动 → 六类清空 + 偏好保留 + widget 诚实占位） | `test/storage/clear_journal_test.dart`、`REAL-DEVICE-MATRIX.md` §十二 |
| **AUX-AC-24** | D | D（不变） | 无批 10 口径变化；「重启后数据仍在」子项仍列真机承接（**NR-W8** 顺带） | 批 9 `.walkthrough-s8b/08/09/17/22` |
| **AUX-AC-27** | C | C（不变，实现补强） | 待办数据中心新增 / 编辑 / 完成 / **取消完成改走 uncomplete（AD-032）**；撤销子项的超窗语义随之变为「5 秒内可撤、超窗拒绝」 | `dc_writes.dart:218-240`、`module_detail_page.dart:289,947`、`test/data_center/module_state_actions_test.dart` |
| AUX-AC-25/26/28/29/30/31/33/34 | C | C（不变） | 本批在底层补校验（B01-3 物品 §6.4、B03-1 待办标题、B02-2 体重单位）后，同因失败口径更牢，不改变 AC 文本 | 见 §三对应发现 |

### 2.2 TOOL（工具层）

| 编号 | 批 9 状态 | 批 10 后状态 | 本批新增 / 修订口径 | 证据锚点 |
| --- | --- | --- | --- | --- |
| **TOOL-AC-06** | C（AD-017 已修订） | **C（判据补强）** | AD-017 逐笔落库在实现层此前仍有同额重复去重（B02-1/C01-2）；本批 businessKey 纳入**解析后分类 + 收支方向 + 备注**，同句同额两笔均落库 | `tool_executor.dart:163-167,248`、`ledger_tools.dart:424-460`；测试 `agent/ledger_tools_amount_test.dart`、`agent/candidate_payload_replay_test.dart` |
| **TOOL-AC-10** | C | **C（口径补提醒）** | 新建待办未显式指定提醒 → 落 **AD-018 新任务默认配置**（有时刻→提前 1 天；仅日期→D−1 07:00），卡片写「到期 + 提醒」；文案不再说「跟随全局默认」而实际不排（B04-1） | `todo_commands.dart:94,122,465`、`todo_tools.dart:321`；测试 `agent/todo_tools_v2_test.dart`、`agent/commands/commands_test.dart` |
| **TOOL-AC-11** | C | **C（口径明确：继承）** | **AD-031（2026-11-28 用户答复）**：下一期提醒**原样继承父代**——父代显式配置则同配置重排；父代 null（含迁移存量）则下一期不提醒且文案如实；不按「新任务默认」另配 | `todo_commands.dart:243-270`、`persisted_data.dart:1038-1050`、`todo_complete_action.dart:351`；测试 `agent/persisted_data_s10_tail_test.dart`、`agent/commands/commands_test.dart` |
| **TOOL-AC-12** | C | **C · 重大改判：5 秒硬窗口 + 只回退本条** | **AD-032（2026-11-28 用户答复）**：撤销仅**完成起 5 秒内**有效；超窗拒绝且**只回退本条**（不动已生成下一期、不增额度）；新增工具 `todo.uncomplete`（payload `{id}`）；`todo.undo` 保留在册但非 UI 入口。旧「卡片存活期可撤」口径作废 | `core_logic/todo/todo.dart:68,876-882`（`todoUndoMs=5000`）、`todo_commands.dart:289-340`（命令层窗口）、`todo_tools.dart:958-1060`、`chat_page.dart:40-45,821-880`（UI 置灰）、`chat_controller.dart:1593-1600`（路由）；测试 `agent/todo_tools_uncomplete_test.dart`、`chat/card_action_routing_test.dart` |
| **TOOL-AC-23** | C | **C（口径补数据入口）** | **AD-019**：聊天工具仍不设单条删除，但**数据中心手动删除是 Android 增量**（强确认）；agent 可指引 | `todo_tools.dart`（无删除工具）、`dc_writes.dart` delete、`module_detail_page.dart` |
| **TOOL 工具数** | 文档未给数（批 9 注册 49） | **50（实测）** | 批 9 49 + 批 10 `todo.uncomplete` = **50**；`tool_registry_test.dart` 期望值 50 已核对 | `cc_helper_app/test/agent/tool_registry_test.dart:62-64` |
| TOOL-AC-13/21/22/24/25 | C | C（不变） | 本批在底层补队列内写回（C06-1）、金额解析（B02-3）后更牢，AC 文本不变 | 见 §三 |

### 2.3 PRO / CHAT / WDG

| 编号 | 批 9 状态 | 批 10 后状态 | 本批新增 / 修订口径 | 证据锚点 |
| --- | --- | --- | --- | --- |
| **PRO-AC-11** | C | **C（口径补 todo）** | 主动消息范围**加 todo 到期提醒**（AD-018）；「除物品提醒/补报/简报外」改「除物品提醒 + todo 提醒 + 简报外」 | 需求 `proactive.md` §4/PRO-AC-11 已折入；`test/agent/briefing_test.dart` 入口覆盖 |
| **PRO-AC-28** | C（「继承策略未定」措辞） | **C（口径已定）** | **AD-031**：下一期独立重算资格，但**提醒配置原样继承父代**；原文「不把继承策略未定写成必然通知」改为「继承父代配置，父代 null → 不提醒」 | `todo_complete_action.dart:351`、`test/notify/todo_complete_action_test.dart:194`（revision 1 断言）+ 继承断言在 `commands_test` |
| **PRO-AC-33** | C | **C（状态面扩总开关）** | 卡片 / 详情 / 设置三处状态说明需含**总开关关闭**这一态（AD-030：关闭时如实说不会提醒） | `settings_page.dart:340-353`、`test/settings/todo_reminder_switch_test.dart` |
| PRO-AC-16~27/29~32/34~72 | C/D | **不变** | 本批修 B04-2（补投过 DND）、B04-5/C07-2（窗内活账不降级）、C07-1（rearm 重建桥）、B01-1（改期撤提醒位）属**让实现回到这些 AC 已有语义**，不改 AC 文本 | 见 §三 |
| **CHAT 域** | — | — | §6 隐私口径**新增笔记出网条款（AD-024）**；§5 新增**撤销 5 秒窗口（AD-032）**；PE-4 由五模块改六类（AD-019/020）。B05-x/C03-x 缺陷修复不新增 AC | `agent-chat.md` §5/§6/PE-4 |
| **WDG 域** | D×11 + C×1 | **不变（本批补原生侧两点）** | C10-2（冷启动深链只暂存等 Dart 取）、C10-3（onDisabled 查六 provider 全空才 invalidate）、S04-4（页脚含日期）——**均不新增 AC**，回归 WDG-AC-08（点击进入）/WDG-AC-01（移除一类不误伤）/WDG-AC-10（更新于时间） | `MainActivity.kt:60-80,227-275`、`CcWidgetProvider.kt:68-105,300-320`；测试 `test/widgets/widget_projection_test.dart` |

### 2.4 NOTE / HABIT（无口径变更，但有实现补强）

| 编号 | 批 9 状态 | 批 10 后状态 | 说明 |
| --- | --- | --- | --- |
| NOTE-AC-01~13、15（14 条独立中的 13 条） | C | **C（不变）** | AD-024 已在需求侧补为正式口径；实现侧本批修 **C01-1**（OutboundGuard 不再误伤 notes 写类回填），使「记笔记」的 LLM 路径可用——**这是让 NOTE-AC-01 真正成立**的关键修复；真实 LLM 出网仍归 NR-5 |
| NOTE-AC-14/16/17 | C（候选） | **C（候选维持）** | 仍为候选口径；坐标未变 |
| HABIT-AC-01~08 | C | **C（不变）** | C03-2（`habits.undo` → `habit.uncheck`）修复使 HABIT 卡「撤销」可用 |
| HABIT-AC-09~14 | C（候选） | **C（候选维持）** | 候选口径不变 |

## 三、按 72 条发现索引的承接（→ AC / 组件锚点）

> 每条给「处置 → 归到哪条 AC 或哪类证据」。**本索引不声明设备通过**；组件层证据以测试文件为准，门禁数字见 `RESULTS.md`。

### 业务（B0x）

| 发现 | 处置 | 承接 AC / 证据 |
| --- | --- | --- |
| B01-1 编辑物品不清 alerted/ackAt/handledAt | 已修：有效到期日变化时同事务撤位 | PRO-AC-22/26 语义面；`persisted_data.dart:630-640`、`expiry_tools.dart:563,630`、`test/agent/persisted_data_s10_tail_test.dart` |
| B01-2 开封期限「年」展示/引擎不一 | 已修：表单与 schema 收敛 m/d，存量 'y' 按 m 解释并在详情标注 | AUX-AC-25；`module_form_page.dart:1541-1548`、`expiry_tools.dart:254-298,536`、`module_detail_page.dart:1036-1041` |
| B01-3 对话录入缺 §6.4 校验 | 已修：未来日期追问、半组追问、年份 >9999 → invalid | TOOL-AC-07/08、AUX-AC-25；`expiry_tools.dart:208,320,592`、`core_logic/expiry/`、`test/agent/expiry_tools_s10_4_test.dart`、`test/core_logic/expiry/expiry_rules_guard_test.dart` |
| B02-1 同额多笔去重 | 已修（判据含分类/方向/备注） | TOOL-AC-06；见 §2.2 |
| B02-2 体重编辑单位错位 | 已修：标签 / 回填 / 保存同取记录单位 | AUX-AC-28；`module_form_page.dart:98,483,986,1677`、`test/data_center/module_form_s10_4_test.dart` |
| B02-3 金额两位小数误判 | 已修：走 `ledgerParseAmount` 整数运算，add/update 同口径 | TOOL-AC-02/05、AUX-AC-31；`ledger_tools.dart:76-90`、`test/agent/ledger_tools_amount_test.dart` |
| B02-4 体重斤/磅存储偏离 | 已修：走 `weightToGrams`/`weightNormalizeInput` | TOOL-AC-14；`weight_tools.dart:50,253,384,526`、`test/agent/weight_tools_test.dart` |
| B03-1 编辑待办可落空标题 | 已修（命令层 + 表单侧双校验） | AUX-AC-31；`todo_commands.dart:149-205`、`module_form_page.dart:649` |
| B03-2 重复下一期不带提醒 | 已修 **AD-031** | TOOL-AC-11、PRO-AC-28 |
| B04-1 新建待办默认不排程 | 已修（写默认配置，文案对齐） | TOOL-AC-10、PRO-AC-33 |
| B04-2 补投绕过免打扰 | 已修：republish 过 DND 门 + 窗尾顺延 | PRO-AC-32/44；`recovery_reconciler.dart:418` |
| B04-3 AUX-AC-19 未实现 | **已修 AD-030** | AUX-AC-19（§2.1） |
| B04-5 任意写入降级活账 | 已修：窗内活账不降级不撤桥 | PRO-AC-38/42/50；`reminder_commander.dart:252` |
| B05-1/C03-1 候选卡「确定」一律删除 | 已修：按 `originToolId` 重放，旧形态返回 null 不代删 | CHAT-AC-10/11；`chat_controller.dart:1016-1030,1601-1620`、`test/agent/candidate_origin_payload_test.dart`、`test/agent/candidate_payload_replay_test.dart`、`test/chat/card_action_routing_test.dart` |
| B05-2/S05-5 降级「重试」死按钮 | 已修：真实重发最近失败条目，无失败则隐藏 | CHAT-AC-06；`degradation_banner.dart:40-43`、`chat_page.dart` retry |
| B05-3/C03-4 有 key 仍显示配置密钥引导 | 已修：按可用性与读取态分态 | CHAT-AC-01；`chat_page.dart:47-54,477-486,724-730`、`test/chat/chat_widget_test.dart` |
| B05-6 清空历史后可执行残留确认 | 已修：同步清确认单登记 | CHAT-AC-08/09；`chat_page.dart:419`、`test/chat/chat_clear_history_test.dart` |
| B06-1 时间戳按秒解析 | 已修：按位数规则解析并披露单位 | TOOL-AC 面（kit.text）；`l1_kit_service.dart:397` |
| B06-2 random_pick 未接 L1 管线 | 已修：去重/裁剪披露/重抽语义如实 | TOOL-AC 面（kit）；`l1_kit_service.dart:178-220` |
| B06-3/C11-1 kit 测试挂过渡实现 | 已修：测试换挂 `L1KitService` + 过渡实现头注禁用于新测试 | 工程卫生；`test/agent/kit_tools_test.dart:16,228-234`、`test/agent/kit_lunar_kinship_tools_test.dart:19-22,54`、`kit_service.dart:131-140` |
| B07-2 身高/目标校验不同源 | 已修：共享校验函数 + 设置页接线 | AUX-AC-04 面；`core_logic/weight/weight_settings_rules.dart`、`settings_page.dart`、`test/core_logic/weight/weight_settings_rules_test.dart`、`test/settings/settings_batch10_test.dart:71-185` |
| B07-3 隐私组缺语音/笔记/widget 披露 | 已修：新增三行出网口径 + 本机数据点名六类 | CHAT §6、AD-024；`settings_page.dart:1333-1387`、`test/settings/settings_batch10_test.dart:186-215` |
| B07-4/S05-8 清空全部未写保留偏好 | 已修：确认框补「设置与偏好」保留行 | AUX-AC-06（AD-014）；`settings_page.dart:1163`、`test/settings/settings_batch10_test.dart:216-239` |
| B08-1 附因项无真机承接行 | **已登记**：`REAL-DEVICE-MATRIX.md` §十二 新增承接行 | 见该文件 §十二 |
| B08-3 撤销窗无上界 | **已修 AD-032** | TOOL-AC-12（§2.2） |
| B08-4 五份需求域旧口径 | **已修（本批文档折入）** | `proactive.md`/`aux-ui.md`/`overview.md`/`agent-chat.md`/`agent-tools.md`/`open-questions.md` 六份已改（任务书列五份，另含 open-questions） |

### 代码（C0x）

| 发现 | 处置 | 承接 / 证据 |
| --- | --- | --- |
| C01-1 OutboundGuard 误伤 notes 写类 | 已修：约束面收窄到 countOnly 工具集 | NOTE-AC-01/07~15；`outbound_guard.dart:120-175`、`test/agent/outbound_guard_test.dart` |
| C01-2 同额两笔被吞 | 已修（同 B02-1） | TOOL-AC-06 |
| C01-3 对话历史坏档被整份重写 | 已修：跳过落盘 + 记 lastError，不覆盖原文件 | CHAT-AC-02 面；`chat_history.dart:166,216,258`、`test/chat/chat_history_append_bad_file_test.dart` |
| C02-1「取消完成」删下一期 | 已修：新增 `uncomplete`，只回退本条；`undoComplete` 已删 | TOOL-AC-12、AUX-AC-27 |
| C02-4 金额 update 侧无小数校验 | 已修（同 B02-3） | TOOL-AC-02 |
| C03-2 `habits.undo` 不存在 | 已修：按模块映射 `habit.uncheck` | HABIT-AC-02 面；`chat_controller.dart:1587-1600`、`test/chat/card_action_routing_test.dart` |
| C03-4 空流引导不分态 | 已修（同 B05-3） | CHAT-AC-01 |
| C04-1 kinship ALIASES 未接入 | 已修：25 键逐条移植 + 金样本守卫 | TOOL-AC-20 面；`core_logic/kit/kinship_data.dart:163-190`、`test/core_logic/kinship_aliases_test.dart` |
| C04-2 进制域检查与 L1 不一 | 已修：对齐 `devRadixBases`，解析失败不折默认 | TOOL-AC 面（kit.text）；`l1_kit_service.dart:417` |
| C04-4 手写解码器过宽 | 已修：`\u` 严格 4 位、UTF-8 最短编码校验 | TOOL-AC 面（kit.text）；`dev_tools.dart:33,288,561`、`test/core_logic/dev_tools_strict_decode_test.dart` |
| C05-1 alerts 预览污染真库 | 已修：预览走深拷贝 + 镜像断言 | PRO-AC 面（提醒档位）；`alerts.dart:160,212`、`test/core_logic/alerts/alerts_preview_mirror_test.dart` |
| C05-2 MA7/较上次按窗口算 | 已修：改读全部记录 | TOOL-AC 面（weight.stats）；`weight_tools.dart:718` |
| C05-3 「基金/股票」误判范围外 | 已修：记账动作词 + 金额让位 | CHAT-AC-07 面；`chat_rule_engine.dart:178,272`、`test/core_logic/rule/chat_rule_engine_test.dart` |
| C06-1 队列外整包写回丢更新 | 已修：写回移入 mutate 队列内 | TOOL-AC-13、PRO-AC 面；`storage_service.dart:2163`、`test/storage/clear_completed_queue_test.dart`、`test/agent/persisted_todo_queue_test.dart` |
| C06-2 清空重置体重偏好 | 已修：保留 `weightSettings` + J12 断言 | AUX-AC-06（AD-014）；`storage_service.dart:1948-1955`、`test/storage/clear_journal_test.dart` |
| C06-3 密钥/journal `.tmp` 未排除备份 | 已修：两份备份规则排除 + 写失败清理 + remove 清残留 | CHAT §6/OV-7；`backup_rules.xml:30-46`、`data_extraction_rules.xml:34-45`、`file_raw_store.dart:79-120`、`test/storage/file_raw_store_tmp_test.dart` |
| C07-1 boot 后桥不重排 | 已修：恢复来源强制 rearm | PRO-AC-22/30；`reminder_commander.dart:195,334`、`recovery_reconciler.dart:369` |
| C07-2 syncTask 提前翻 unplanned | 已修（同 B04-5） | PRO-AC-38/50 |
| C08-1 体重编辑单位错位 | 已修（同 B02-2） | AUX-AC-28 |
| C08-2 表单保存静默清非当前模式组 | 已修：mode 判定优先 directExpiryDate + 清除前提示 | AUX-AC-25；`module_form_page.dart:539-543,738,776` |
| C08-3 载入失败仍渲染空表单 | 已修：失败态组件、无字段无保存条 | AUX-AC-10/33；`module_form_page.dart:93,516,1068` |
| C09-1 设置页失败态不可达 | 已修：`_load` 返回带 `loadError` 的 data + 失败页 | AUX-AC-10、`test/settings/settings_batch10_test.dart:264` |
| C09-4 清空后整页闪加载 | 已修：`refreshSilently` 不置 loading | AUX-AC-06 面；`settings_page.dart:1146,1189` |
| C10-2 冷启动 widget 深链失效 | 已修：冷启动只暂存等 Dart 取 | WDG-AC-08；`MainActivity.kt:60-80,227-275`；真机 NR-W1 |
| C10-3 onDisabled 误删共享投影 | 已修：查六 provider 全空才 invalidate | WDG-AC-01；`CcWidgetProvider.kt:68-105`；真机 NR-W2 |
| C11-1 同 B06-3 | 已修 | 同 B06-3 |
| C12-2 裸色守卫误报红 | 已修：3/4 位须含 a–f；两守卫登记 README | 工程守卫；`tool/scan_bare_colors.dart:32-45`、`test/tool/scan_bare_colors_test.dart`、`cc_helper_app/README.md:31-32`、根 `README.md:14` |
| C12-4 仓库门面缺主线 | 已修：根 README 增「当前主线」段、package.json description、工程 README 现状表 | 工程门面；`README.md:5-19`、`package.json:5`、`cc_helper_app/README.md:6-14` |
| C12-7 版本号停留 0.1.0+1 | 已修：`0.2.0+9` | 发布门；`pubspec.yaml:12`、`settings_models.dart:125-128`；badging 待 release 构建回填 |

### 样式（S0x）

| 发现 | 处置 | 承接 / 证据 |
| --- | --- | --- |
| S01-1 强确认未按 §2.5 | 已修：17/700 标题、13 正文、不可逆行 danger | AUX 全清空 / 删除类 AC 的呈现面；`settings_widgets.dart:550-620`、`test/settings/settings_batch10_test.dart:283-345` |
| S01-2 顶栏品牌字 + 下缘线 | 已修：serif 栈 + `--line` | CHAT 外观；`chat_page.dart:336` |
| S01-5 result_card 圆角裸数字 | 已修：统一走 `tokens.radius` | CHAT-AC-10 呈现面；`result_card.dart:82,175,203,249`、`test/chat/result_card_test.dart` |
| S02-1 浮钮覆盖卡头 | 已修：改固定停靠带（AD-028） | CHAT 外观；`chat_page.dart:303,627`、`scroll_to_latest_fab.dart:9`、`test/chat/chat_widget_test.dart` |
| S02-3 简报只露三块 | 已修：2×2 四块默认全显 | PRO-AC-08 呈现面；`result_card.dart:215`、`test/chat/result_card_test.dart` |
| S02-4 深色未读角标对比度 | 已修：danger-bg 底 + danger 字 + line-danger 描边 | CHAT 外观；`scroll_to_latest_fab.dart:11,87` |
| S03-1 物品状态操作与筛选 | 已修（状态操作 + 已处理 chip）；**分类管理未实装（登记未覆盖）** | AUX-AC-09/24；见 §2.1 与 aux-ui §3 注 |
| S03-2 待办表单/详情缺提醒预览 | 已修：新增 `reminder_preview` 同源三行 | PRO-AC-33 面；`reminder_preview.dart`、`module_form_page.dart:1662`、`test/notify/reminder_preview_test.dart`、`test/data_center/todo_reminder_preview_test.dart` |
| S03-4/C08-2 到期方式切换残留 | 已修（同 C08-2） | AUX-AC-25 |
| S04-1/S05-4 通知组缺待办总开关 | **已修 AD-030** | AUX-AC-19（§2.1） |
| S04-4 widget 页脚只给时刻 | 已修：日期 + 时刻按 locale 拼接 | WDG-AC-10；`CcWidgetProvider.kt:300-320`；真机 NR-W3 |
| S04-6 导出说明漏「不含对话历史」 | 已修：行描述 + 通道 sheet 同口径 | AUX-AC-05；`settings_page.dart:905-912,1061`、`test/settings/settings_batch10_test.dart:240` |
| S05-1 notes/habits「查看」落首页 | 已修：深链直达该条详情 | CHAT-AC-10/12 面；`chat_page.dart:786` |
| S05-5 同 B05-2 | 已修 | CHAT-AC-06 |
| S05-8 同 B07-4 | 已修 | AUX-AC-06 |

## 四、闭合声明

1. **分母与构成均不变**：134 条（122 独立 + 12 专业候选）。本文件只改判、不新增编号（TOOL-AC-12b 作为**子项**挂在 TOOL-AC-12 下，不分母）。批 8 的 92 条体系不混入。
2. **候选状态**：12 条专业候选（AUX-19/21、NOTE-14/16/17、HABIT-09~14、WDG-03）**全部仍为候选**，不因本批修复而被视为用户逐项确认。AUX-AC-19 的例外仅在于——用户 2026-11-28 裁定了「补实现」（AD-030），故其**实现已存在、验收口径可执行**，但条款本身仍是候选建议值（「默认开」等细项未经逐字确认）。
3. **状态不冒称**：本批所有「已修」= 代码 + 组件回归测试落地；**设备层证据 0 条**——文档折入时点尚未执行模拟器 / 真机走查（归第五波验收）。设备面承接见 `REAL-DEVICE-MATRIX.md` §十二。
4. **未实装项**：物品分类管理入口（F-04）登记未覆盖；真实 LLM 轮次（NR-5）、release+aapt2、dart format、integration_test 均留后续（`RESULTS.md` §四）。
