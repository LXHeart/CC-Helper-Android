# 批 9 AC 分层去向矩阵（AC-MATRIX · qa-b9-s8 · 2026-11-27）

> 输入：需求稿 `requirements/batch9-draft/01-analyst-requirements.md` §16（134 条 = 122 独立 + 12 专业候选，分母不变，重跑不加分母）；
> 设计 `architecture/batch9-engineering-design.md` §8/§8.2 分层口径；各切片检查点（`docs/android/WORKING-CONTEXT.md` 批 9 段）；
> 组件锚点 = 本轮对 `cc_helper_app/test/` 全量 grep AC 编号所得（266 处文件引用，格式 `域-AC-号 @ 测试文件`）。
> **纪律：组件层 PASS ≠ 设备 PASS。** 主层取该 AC 当前已达到的最高证据层；辅层如实并列。不把组件层折算成正式设备验收。

## 一、五态口径（本表闭合定义）

| 态 | 含义 | 计数规则 |
| --- | --- | --- |
| D 设备走查覆盖 | 切片模拟器走查或 S8b 冒烟有设备证据（模拟器先验；OEM 差异另入真机矩阵） | 每 AC 计 1 主层 |
| C 组件层覆盖 | 确定性单测 / 组件测试有锚点断言，且本轮全量 1092/1092 绿复跑通过 | 每 AC 计 1 主层 |
| R 真机移交 | 模拟器不可证或 OEM 差异（§8.2 清单），已入 `REAL-DEVICE-MATRIX.md`，本轮 NOT-RUN 附因 | 每 AC 计 1 主层 |
| N/A 构造不适用 | 本轮环境无法构造（附因） | 本轮主层 0 条 |
| U 未覆盖 | 无任何层证据 | 本轮 0 条 |

**闭合：D 26 + C 107 + R 1 + N/A 0 + U 0 = 134 ✓**（辅层不计入分母，只在行内并列）。

设备证据路径：`.walkthrough/`（S5 走查，17 件）、`.walkthrough-s5b/`（S5b 复验，15 件）、`.walkthrough-s6/`（S6 走查，56 件）、`.walkthrough-s8b/`（S8b 跨片冒烟，23 件，含 00-RESTORE-NOTE）。S4 真通道冒烟证据以检查点记录为准（`WORKING-CONTEXT.md` S4 条：exact 到点→headless→门→发布、inexact 迟到 skip、BOOT/TIME_SET/TIMEZONE_CHANGED 对账、真实 tzdata 双模型）。

组件锚点缩写：`planner`=notify/reminder_planner_test、`gate`=notify/publish_gate_test、`commander`=notify/reminder_commander_test、`engine`=notify/reminder_engine_test、`recovery`=notify/recovery_reconciler_test、`publisher`=notify/todo_reminder_publisher_test、`action`=notify/todo_complete_action_test、`dispatch`=notify/todo_background_dispatch_test、`deeplink`=notify/todo_deep_link_test、`tz`=notify/reminder_zone_tz_test、`dnd`=notify/dnd_window_test、`bridge`=notify/todo_alarm_bridge_test、`copy`=notify/notify_copy_test、`dcw`=data_center/data_center_writes_test、`dct`=data_center/data_center_test、`pending`=data_center/todo_detail_pending_test、`proj`=widgets/widget_projection_test、`sentinel`=chat/notes_sentinel_test、`guard`=agent/outbound_guard_test、`egress`=agent/notes_egress_test、`ntools`=agent/notes_tools_test、`htools`=agent/habit_tools_test、`streak`=core_logic/habit_streak_test、`todo2`=agent/todo_tools_v2_test、`prompts`=ai/prompts_rules_test、`stats`=agent/ledger_stats_d00d_test、`chart`=chat/trend_line_chart_test、`card`=chat/result_card_test、`rule`=core_logic/rule/chat_rule_engine_test、`cmds`=agent/commands/commands_test、`store`=storage/notes_habits_store_test、`clear`=settings/data_group_clear_test、`export`=settings/export_channels_test、`settings`=settings/settings_test、`bgs`=notify/background_settings_test、`reset`=settings/notes_egress_reset_row_test、`ac16`=agent/notes_candidate_ac16_test。
带 `‖R` = 另有子断言按 §8.2 归真机（声音观察 / OEM / Doze 强停 / 真实 LLM / 真实时区边缘），移交项见 `REAL-DEVICE-MATRIX.md` 行号 NR-*。

## 二、CHAT（11 独立）

| 编号 | 主层 | 覆盖层锚点与判定说明 |
| --- | --- | --- |
| CHAT-AC-35 | C | `card`（三钮同排/热区≥44/间距12/换行/危险色带文字，S2 D00a Row 根因修复后钉住）。设备大字档实观未走查（附因子项，归 NR-6 顺带） |
| CHAT-AC-36 | C | `card`（最大字缩放按原序整体换行断言，组件层字体缩放注入）。真机字体档实观未走查（附因子项） |
| CHAT-AC-37 | C | kit lunar 全字段卡组件层（agent/kit_tools_test、agent/kit_lunar_kinship_tools_test）+ 批 8 设备同工具链路证据（lunar 2026-11-22 逐值正确，批 8 RESULTS `retest-kit-lunar-final.png`，该链路批 9 无改动）。「明天」对话路由需真实 LLM → 子项归 NR-5 |
| CHAT-AC-38 | C | `prompts`（追问一次具体日期/未答复不落库提示词锚）+ `todo2`（相对日期不猜）。真实模型轮次 → 子项归 NR-5 |
| CHAT-AC-39 | **R** | 本轮 NOT-RUN 附因：无用户 key、应用端点为编译期常量（`lib/ai/dio_llm_client.dart:72`），真实轮次无法构造；不修代码不代配 key。组件层辅注：D00b 相对日期换算断言（`todo2`）。按 §16.1 本条设备证据只能真实设备/真实 LLM 出示，归 NR-5，不折算 |
| CHAT-AC-41 | C | `todo2`（到期=D+2、19:00、默认提醒 D+1 19:00 的解析与计划面）+ `prompts`。真实对话轮次 → 子项归 NR-5 |
| CHAT-AC-42 | C | `todo2`+`commander`（提前量重算建立 / 关闭撤旧排程；计算点已过不新排）。真实对话轮次 → 子项归 NR-5 |
| CHAT-AC-43 | C | `prompts`（早七/晚七追问一次、未答不落库，S2 落点）。真实模型分支 → 子项归 NR-5（§8.2 同族） |
| CHAT-AC-44 | **D** | 本轮 S8b 冒烟实证（`.walkthrough-s8b/03-offline-honest-guidance.png`）：无 key 发「提醒我明天15:00交报告」→ 诚实降级（怕记错不乱猜 + 引导数据中心/配密钥）、无落库、无猜测到期日；组件层 `rule`（降级句式）。数据中心离线手动新增可用另由 AUX-AC-24 佐证 |
| CHAT-AC-45 | C | `sentinel`（普通检索回填不含已存内容、明确请求仅发命中——假 dio 捕获**实际请求体**，S7 全过）‖R（真实 LLM 请求，NR-5） |
| CHAT-AC-46 | C | `prompts`（明确习惯/明确重复待办/单说每天吃药三组路由，S2 落点）+ `htools`/`todo2`。真实模型分支 → 子项归 NR-5 |

## 三、TOOL（7 独立）

| 编号 | 主层 | 覆盖层锚点与判定说明 |
| --- | --- | --- |
| TOOL-AC-26 | C | `todo2`+`prompts`（①D+1②D-1③D+2 相对日期换算与落库字段，S2 D00b/D00c 落点）。真实对话序列 → 子项归 NR-5 |
| TOOL-AC-27 | C | `stats`（2026-04~2026-09 六位置/末位=所选月，S2 D00d 三偏差修复钉住）。真实对话路由 → 子项归 NR-5 |
| TOOL-AC-28 | C | `stats`（无支出月可读说明、120000 分→1.2k、完整金额、无评价语） |
| TOOL-AC-29 | C | `stats`+`chart`（六点升序连线、逐月金额文字等价物、零月画法 Q7 交付） |
| TOOL-AC-30 | C | `stats`（direction 汇总/趋势/标签隔离、无效值拒绝；不新增 D13 控件） |
| TOOL-AC-31 | C | `stats`（F05-B7 尾差分配与并列余数，AD-017 修订后与基线一致） |
| TOOL-AC-32 | C | `prompts`（提示词不再只取首笔——AD-017 静态断言）+ 构造执行器逐笔/失败口径（agent/tool_executor_test 族）‖R（真实 LLM 多笔序列，NR-5；§16.1 静态/构造与真实设备分开登记） |

## 四、PRO 待办提醒（57 独立）

| 编号 | 主层 | 覆盖层锚点与判定说明 |
| --- | --- | --- |
| PRO-AC-16 | C | `planner`+`todo2`（D-1 07:00 顺延 08:05；07:00 不发布不消费）。辅 D：S4 真通道冒烟语义核对（检查点 S4 条） |
| PRO-AC-17 | C | `planner`（默认基础点 D-1 19:00、单次发布请求组）。设备条件观察未专项（§16.0 分记口径维持） |
| PRO-AC-18 | C | `planner`（10 分钟/1 小时/7 天/自定义四模式各自一次额度） |
| PRO-AC-19 | C | `commander`+`engine`（关闭取消旧周期、旧回调过滤、UI 关闭） |
| PRO-AC-20 | C | `planner`（历史基础点不新排不追发；新截止仅资格建立） |
| PRO-AC-21 | C | `planner`+`cmds`+`commander`（今天 07:00 已过不建立、卡片说明给改点操作；S1 检查点明确 deferred(08:05) 为正确语义） |
| PRO-AC-22 | C | `recovery`+`commander`（重扫/重启/撤权再授权/普通编辑不二次发布；generation 不重置消费账）。辅 D：S4 BOOT 对账走查 |
| PRO-AC-23 | C | `planner`（全局改 1 小时只影响新建；显式 10 分钟不变） |
| PRO-AC-24 | **D** | S5 走查 dumpsys 渠道/路由 + 本轮 `.walkthrough-s8b/12`（默认路由=todo_reminder_silent importance=2、expiry 不变）；配置与请求层设备证据。**声音是否可听归 NR-1 真机**（§8.2） |
| PRO-AC-25 | C | `gate`+`recovery`+`commander`（提前完成取消旧排程、无发布请求；竞态另测子项组件层） |
| PRO-AC-26 | C | `commander`+`engine`（改截止取消旧版/新版本资格建立；文件级锚点 replan 组） |
| PRO-AC-27 | **D** | `deeplink`（组件）+ S5 走查深链落详情 + 本轮 `.walkthrough-s8b/22`（离线点正文→当前本地详情、编辑完成纯本地、常规冷启动首页不变由 01 号佐证） |
| PRO-AC-28 | C | `action`+`todo2`（本期不重复、下一条独立资格；继承策略未定不写成必通知） |
| PRO-AC-29 | C | `gate`（权限拒/渠道关如实受阻不认领、不以 API true 代替可见）。设备权限面未专项（子项附因） |
| PRO-AC-30 | C | `recovery`（强停/超窗/已消费恢复规则；仅截止时按 U21 窗）‖R（stopped state/OEM 杀进程，NR-3） |
| PRO-AC-31 | C | `gate`+`publisher`（计算/门/发布不依赖网络与 LLM——fakes 无网组件证据）。设备离线发布未专项（本轮 14:50 发布时未断网，附因如实） |
| PRO-AC-32 | C | `dnd`（22:00–08:00 挂起不消费、08:05 目标/超窗跳过、截止时窗不因 DND 延长） |
| PRO-AC-33 | C | `copy`（三文案闭集）+ `pending`（详情行）+ 表单诚实说明（本轮 `.walkthrough-s8b/06`：「待办已保存」≠「提醒已安排」在案） |
| PRO-AC-34 | C | `agent/briefing_test`+`agent/briefing_persisted_test`（主动入口仅物品提醒/todo 提醒/简报；无悄加习惯催促）。7 天留存观察沿批 8 PRO-AC-11 NOT-VERIFIED 沿用，不折算 |
| PRO-AC-35 | C | `bridge`（exact/inexact 通道与降级文案；S4 检查点 inexact 迟到 skip 账如实为设备辅证）‖R（Android 14+ 默认拒 exact 真机授权路径，NR-2） |
| PRO-AC-36 | C | `commander`（新截止持久化后新周期独立额度、旧消费保留；文件级锚点） |
| PRO-AC-37 | C | `planner`+`commander`（自定义替换旧目标、原 07:00 失效） |
| PRO-AC-38 | C | `cmds`+`planner`（编辑为过去基础点不建历史排程不追发） |
| PRO-AC-39 | C | `recovery`+`engine`（两版本并发/重复恢复过滤、generation 不增次数） |
| PRO-AC-40 | C | `dispatch`（todo 不改写 expiry 渠道/id/声音/设置；升级重启面组件层）+ S4 检查点（与插件 expiry receiver 并存 Q9 实测无冲突） |
| PRO-AC-41 | C | `dcw`（手动删除确认/取消范围、成功后取消排程滤旧回调；不新增归档） |
| PRO-AC-42 | C | `cmds`+`todo2`（已消费版本改设置不生成新额度；未消费按资格重算） |
| PRO-AC-43 | C | `todo2`+`prompts`（明晚七点解析 19:00；歧义追问未答不写、不删时刻降级；离线不承诺） |
| PRO-AC-44 | C | `recovery`（延迟触发早于截止可发/等于晚于不发；截止时不泛化）。辅 D：S4 inexact 迟到设备证据 |
| PRO-AC-45 | C | `planner`（五模式基础点表驱动：07:00/23:49/22:59/23:59/自定义） |
| PRO-AC-46 | C | `planner`+`tz`（当地日历日 vs 实际时长、gap/overlap 按提示确认不库归一化）。辅 D：S4 真实 tzdata 双模型验证；真实时区/DST 边缘归 NR-4 |
| PRO-AC-47 | C | `planner`（07:00 过点不建、不借顺延追发） |
| PRO-AC-48 | C | `planner`（18:30 建 19:00：默认/1 小时不排、10 分钟可排） |
| PRO-AC-49 | C | `cmds`（旧消费后改今天 19:00+18:50 仍可新版本排程；相同截止普通编辑不增次数） |
| PRO-AC-50 | C | `recovery`（解锁可读后有效迟发/陈旧过滤/超窗跳过；不靠插件 boot 绕门）‖R（重启解锁时序/Doze，NR-3） |
| PRO-AC-51 | **D** | `action`+`publisher`（处理中不假报/持久成功才反馈/无稍后提醒）+ S5 走查 + S5b run-as 注入复验（`.walkthrough-s5b/`）+ 本轮离线完成持久（`.walkthrough-s8b/16`/`17`：已完成页交报告在档） |
| PRO-AC-52 | **D** | `action`（明确失败不伪造/不明核对持久态）+ S5b 设备复验（失败文案闭集+「再试一次」可点行恰一次落库） |
| PRO-AC-53 | **D** | `action`（连点/并发/重放至多一次）+ S5 走查（断网连点两次恰一次完成无重复下一期，`.walkthrough/`） |
| PRO-AC-54 | **D** | `gate`+`action`（旧 generation 拒写）+ S5 走查（编辑后旧通知点完成两次均不写、journal intent 残留观察在档） |
| PRO-AC-55 | **D** | `action`+`pending`（已完成后重复动作如实反馈不重写）+ S5/S5b 设备复验链 |
| PRO-AC-56 | C | `cmds`+`action`（删除后完成动作无复活/无旁路/组内其余不变；组件层失败注入）。设备专项未走查（附因子项） |
| PRO-AC-57 | C | `action`（每周重复只产生一条正确下一期、重试/重放不多生） |
| PRO-AC-58 | **D** | `action`（无网无 key 不发 LLM 走本地持久化）+ 本轮 S8b 冒烟（飞行模式 radio POWER_OFF 下点完成→恰一次落库、子条移除，`.walkthrough-s8b/16`） |
| PRO-AC-59 | **D** | `deeplink`（失效对象诚实态/不跳对话/失效页不可提交）+ S5 走查失效诚实态（`.walkthrough/09`、`12`、`14`） |
| PRO-AC-60 | **D** | `dispatch`+`publisher`（分组交互/划掉只移除显示）+ S5b 设备复验（单条划掉台账摘除/整组划掉全摘/任务面不动，`.walkthrough-s5b/`）+ 本轮组内独立完成只影响其任务（`16`） |
| PRO-AC-61 | C | `publisher`（单条静默/有声配置路由互不串组）‖R（真实声音观察/OEM 通知实现，NR-1） |
| PRO-AC-62 | **D** | `publisher`（摘要不消费/不重置额度/不额外响铃——配置与请求层）+ S5 走查摘要静默 dumpsys（`.walkthrough/06`、`07`、`dumpsys-*`）+ 本轮 `12`（todo_group_summary GROUP_SUMMARY）。可听观察归 NR-1 |
| PRO-AC-63 | C | `gate`+`planner`（14:59:59.999/15:00:00/15:00:20/15:00:59.999/15:01:00/15:01:00.001 六边界表驱动，[S,E) 不重发） |
| PRO-AC-64 | C | `gate`+`planner`（提前量/自定义等于截止不享一分钟例外） |
| PRO-AC-65 | C | `gate`（07:00 截止时窗内 DND 挂起不消费、08:05 已超窗跳过、拒绝不妨碍本地完成） |
| PRO-AC-66 | C | `recovery`（窗内重复回调/重启恢复至多一次、超窗跳过、基础点已过新建不追发） |
| PRO-AC-67 | C | `tz`+`commander`（gap 输入提示选有效时间、不自动 03:30、未改选不假报已安排）。辅 D：S4 tzdata 双模型 |
| PRO-AC-68 | C | `planner`+`tz`+`cmds`（overlap 未选不默认创建、两次供选、选定只采用该 occurrence） |
| PRO-AC-69 | C | `recovery`（重算变无效仅受影响条挂起标「时间需确认」、同库正常任务不受牵连） |
| PRO-AC-70 | C | `recovery`（确认恢复重过五门、确认不添额度、陈旧回调无效） |
| PRO-AC-71 | C | `gate`+`planner`（overlap 两次同名分钟只认所选 occurrence [S,E)） |
| PRO-AC-72 | C | `planner`+`tz`（派生墙钟 gap/overlap 挂起消歧、分钟/小时按实际时长回退）‖R（Dart timezone vs 设备 java.time 双库真机实测，§8.3 专项/NR-4） |

## 五、AUX 数据中心与设置（14 独立 + 2 候选）

| 编号 | 主层 | 候选 | 覆盖层锚点与判定说明 |
| --- | --- | --- | --- |
| AUX-AC-19 | C | ★候选 | `bgs`+`agent/alert_orchestrator_test`+`settings`（todo 总开关阻止发布、expiry 不变、恢复按已建规则不追发）。候选口径验收 |
| AUX-AC-20 | **D** |  | `dct`（组件）+ 本轮 `.walkthrough-s8b/01`/`04`（冷启动首屏=对话、六入口全可达） |
| AUX-AC-21 | C | ★候选 | `clear`（清空笔记/习惯强确认范围、仅该模块清空；S8a 后行为钉住）。候选口径验收 |
| AUX-AC-22 | C |  | `clear`+`settings/storage/storage_export_clear_queue_test`+`storage/clear_journal_test`+J12 四用例（D-B8-02 收口）。辅 D：批 8 设备 TC-102/103（同链路；批 9 新增笔记/习惯槽位设备重测未做，附因子项，不冒称六类设备全验） |
| AUX-AC-23 | C |  | `export`+`storage/clear_journal_test`（备份含笔记/习惯、不含密钥、读取失败整体失败不以空数组冒充；14 键 S1 落点） |
| AUX-AC-24 | **D** |  | `dcw`（六类离线 CRUD 组件）+ 本轮离线链（飞行模式下手动新增 3 条、编辑、完成均落库：`08`/`09`/`17`/`22`）。「重启后数据仍在」子项本轮未冷启动重测（进程冻结+headless 写盘链路在档），采信组件层持久化断言，附因如实 |
| AUX-AC-25 | C |  | `dcw`（物品直填到期日/名称超 30 字就地失败不落库；表单校验组） |
| AUX-AC-26 | C |  | `dcw`（账目 35 元可记/未来日期拒绝，同 ledger F-02 口径） |
| AUX-AC-27 | C |  | `dcw`+`cmds`（待办新增带时刻设提醒/编辑/完成/撤销、提醒随之重算）。辅 D：本轮新增/编辑/完成走查在档（撤销子项未走查，附因） |
| AUX-AC-28 | C |  | `dcw`（体重 67.5 可记/600 拒绝，10.0–500.0 kg 口径） |
| AUX-AC-29 | C |  | `dcw`（笔记首行标题跟随/删除强确认） |
| AUX-AC-30 | C |  | `dcw`+`htools`（习惯新建/打卡/历史/删除；过去未来不可写；今日撤销细则归 HABIT-AC-13 候选不冒称已定） |
| AUX-AC-31 | C |  | `cmds`+`dcw`+`action`（表单与对话同输入同失败同文案口径；S3 越片修复测试写死时钟翻日隐患仅测试侧注入） |
| AUX-AC-32 | **D** |  | `dct`（空态组件）+ 本轮 `.walkthrough-s8b/05`（待办空态+新增入口）及记账空态截图（04 号流程顺带在档） |
| AUX-AC-33 | C |  | `dcw`（写盘失败就地报错/数据不出现/已填不丢——组件失败注入） |
| AUX-AC-34 | C |  | `dct`（模块适用操作矩阵/删除对象范围确认/取消无改动；todo 无归档、不扩聊天单删） |

## 六、NOTE 笔记（14 独立 + 3 候选）

> S7 落点：NOTE-AC-07~15 组件级全过=假 dio adapter 捕获**实际请求体**（非仅 mock 声明）；候选 NOTE-AC-14/16/17 标注候选层。真实 LLM 出网链路统一归 NR-5。

| 编号 | 主层 | 候选 | 覆盖层锚点与判定说明 |
| --- | --- | --- | --- |
| NOTE-AC-01 | C |  | `ntools`（直接落库+结果卡归属笔记；S2 12 工具注册、写路径只经 S1 命令层） |
| NOTE-AC-02 | C |  | `ntools`（写盘失败卡标失败可读原因、无成功文案） |
| NOTE-AC-03 | C |  | `ntools`（删除先确认卡含范围不可撤销、同意前无变更） |
| NOTE-AC-04 | C |  | `ntools`（多候选列举未选无变更） |
| NOTE-AC-05 | C |  | `ntools`+`store`（损坏读取失败态不伪装空库） |
| NOTE-AC-06 | C |  | `ntools`+`dcw`（首行标题跟随，S3 落点） |
| NOTE-AC-07 | C |  | `ntools`+`sentinel`（命中本地展示、回填与模型请求无已存哨兵——实际请求体捕获）‖R（NR-5） |
| NOTE-AC-08 | C |  | `sentinel`（记一笔/问待办两轮请求与工具结果均无笔记内容）‖R（NR-5） |
| NOTE-AC-09 | C |  | `sentinel`（明确请求仅发 3 条命中、不含无关 2 条）‖R（NR-5） |
| NOTE-AC-10 | C |  | `sentinel`（首次说明在发送之前、说明发往当前配置服务商、仅发命中）‖R（NR-5） |
| NOTE-AC-11 | C |  | `sentinel`（重启重载历史后标题/正文/派生摘要不通过后续文本或工具回填泄漏；Q3 占位替换裁剪、派生零回带）‖R（NR-5） |
| NOTE-AC-12 | C |  | `sentinel`（前轮授权快照不绕过当前明确请求、序列化 fallback 不泄漏）‖R（NR-5） |
| NOTE-AC-13 | C |  | `sentinel`+`reset`（注入读写/网络/解析/编码异常：日志/异常/遥测无哨兵、重试不扩大命中、失败默认不出网）‖R（NR-5） |
| NOTE-AC-14 | C | ★候选 | `egress`+`sentinel`+`reset`（说明确认/取消不发、同目标不重复、设置可重置、换目标重新说明——端点指纹 FNV-1a 不含 key）。候选口径验收 ‖R（NR-5 真实交互） |
| NOTE-AC-15 | C |  | `guard`+`sentinel`（仅当前明确请求命中范围出网、模型自发索取不算意图、普通轮不自动续发）‖R（NR-5） |
| NOTE-AC-16 | C | ★候选 | `ac16`+`dcw`（标题 0/50/51、正文空白/5000/5001、非 BMP、空标题首行超 50 不偷裁；S7 落点）。候选口径验收 |
| NOTE-AC-17 | C | ★候选 | `guard`+`sentinel`（命中集 ≤20 条/≤20000 码点、更新时间倒序+id 稳定、末条部分取用如实披露）。候选口径验收 ‖R（NR-5） |

## 七、HABIT 习惯（8 独立 + 6 候选）

| 编号 | 主层 | 候选 | 覆盖层锚点与判定说明 |
| --- | --- | --- | --- |
| HABIT-AC-01 | C |  | `htools`（直接落库+结果卡归属习惯） |
| HABIT-AC-02 | C |  | `htools`+`cmds`+`dcw`（今日只记 1 次、第二次如实回复） |
| HABIT-AC-03 | C |  | `htools`（昨天/明天打卡拒绝不补记） |
| HABIT-AC-04 | C |  | `htools`+`streak`（无失败/断签/落后负面标签、未打卡如实为空） |
| HABIT-AC-05 | C |  | `htools`+`dcw`+`clear`（删除确认含全部打卡记录不可撤销、同意前无变更） |
| HABIT-AC-06 | C |  | `store`（习惯损坏读取失败态不伪装空库） |
| HABIT-AC-07 | C |  | `htools`+`streak`（连续 5 天与数据中心一致、agent 不另算） |
| HABIT-AC-08 | C |  | `dcw`（历史月历真实只读、无过去未来写入） |
| HABIT-AC-09 | C | ★候选 | `streak`（今天未打仍显示 5 不提前归零、打后 6；受控时钟）。候选口径验收 |
| HABIT-AC-10 | C | ★候选 | `streak`+`htools`（今天创建未打 0/打 1、创建前噪声不计入）。候选口径验收 |
| HABIT-AC-11 | C | ★候选 | `streak`（23:59:59 发起跨日提交闸门：旧日期不提交不静默记新今天）。候选口径验收 |
| HABIT-AC-12 | C | ★候选 | `streak`（跨时区/DST 历史 dateKey 不漂移不重映射、同 dateKey 唯一）。候选口径验收；真实时区边缘归 NR-4 |
| HABIT-AC-13 | C | ★候选 | `htools`+`dcw`（今日撤销仅当天、重复幂等、跨日不删昨日、撤销重算连续）。候选口径验收 |
| HABIT-AC-14 | C | ★候选 | `htools`+`dcw`（名称 trim 后 1~30 码点单行、超限不截断偷存、同名独立 id）。候选口径验收 |

## 八、WDG 小组件（11 独立 + 1 候选）

| 编号 | 主层 | 候选 | 覆盖层锚点与判定说明 |
| --- | --- | --- | --- |
| WDG-AC-01 | **D** |  | S6 走查六类各自可添加（`.walkthrough-s6/`，7 widget id 系统通知全达）‖R（不同 launcher 渲染，NR-7） |
| WDG-AC-02 | **D** |  | `proj`（同源计数组件）+ S6 走查六类与数据中心同源对照 + 本轮 `.walkthrough-s8b/11`/`18`（逾期 0·今天 0→今天 2 与数据中心逐值一致） |
| WDG-AC-03 | C | ★候选 | `proj`（物品行名称+剩余天数、已过期在前升序；S6 落点复用 fmtDays）。候选口径验收 |
| WDG-AC-04 | **D** |  | `proj`（笔记更新时间倒序）+ S6 走查同源对照 |
| WDG-AC-05 | **D** |  | `proj`（习惯今日状态/连续数同源）+ S6 走查 |
| WDG-AC-06 | **D** |  | `proj`（记账本月支出与统计一致）+ S6 走查 |
| WDG-AC-07 | **D** |  | `proj`（体重最新值与较上次变化、单条不显示变化）+ S6 走查 |
| WDG-AC-08 | **D** |  | `proj`（无写控件+点击深链解析契约）+ S6 走查行/标题双深链（标题深链坐标命中精度有限——遗留登记，行深链证据已足）+ 本轮 `22`（正文深链） |
| WDG-AC-09 | **D** |  | `proj`（空态文案不显示 0 假数据、损坏「读取失败」）+ S6 走查清空后诚实占位 + readError 隔离不伪装空库 |
| WDG-AC-10 | **D** |  | `proj`（尽力提交同源快照/合并刷新/单飞）+ S6 走查写后刷新 + 本轮完成→widget 更新于 2:51 PM（请求成功与系统实际绘制分记）‖R（不同 launcher 刷新周期表现，NR-7） |
| WDG-AC-11 | **D** |  | S6 走查离线缓存投影（断网照常显示本地数据） |
| WDG-AC-12 | **D** |  | `proj`（values-night 深色令牌）+ S6 走查跟随系统深色 ‖R（不同 launcher 深色渲染，NR-7） |

## 九、统计闭合

| 域 | 条数 | D 设备走查 | C 组件层 | R 真机移交（主层） | N/A | U | 候选小计（均 C） |
| --- | --- | --- | --- | --- | --- | --- | --- |
| CHAT | 11 | 1（44） | 9 | 1（39） | 0 | 0 | 0 |
| TOOL | 7 | 0 | 7 | 0 | 0 | 0 | 0 |
| PRO | 57 | 11（24/27/51/52/53/54/55/58/59/60/62） | 46 | 0 | 0 | 0 | 0 |
| AUX | 16 | 3（20/24/32） | 13 | 0 | 0 | 0 | 2（19/21） |
| NOTE | 17 | 0 | 17 | 0 | 0 | 0 | 3（14/16/17） |
| HABIT | 14 | 0 | 14 | 0 | 0 | 0 | 6（09~14） |
| WDG | 12 | 11 | 1（03） | 0 | 0 | 0 | 1（03） |
| **合计** | **134** | **26** | **107** | **1** | **0** | **0** | **12** |

闭合校验：26+107+1+0+0 = 134 ✓。候选 12 全部按候选口径落在组件层（实现按候选口径落码、验收分层登记，整版确认 AD-027 不等于逐项复核）。

**辅层（不计分母）汇总**：
- NR 归并指针（行内以 ‖R 或「归 NR-*」注明，均入 `REAL-DEVICE-MATRIX.md`，不折算主层）：CHAT-35/36（NR-6 附因）、CHAT-37/38/41/42/43/45/46（NR-5）、TOOL-26/27/32（NR-5）、PRO-24*/30/35/46/50/61*/62*/72（NR-1/2/3/4）、NOTE-07~15/17（NR-5）、HABIT-12（NR-4）、WDG-01/10/12（NR-7）。（*号 PRO-24/61/62 主层已为 D，可听观察子断言仍归 NR-1）
- D 辅注（S4/S5/S6 切片走查或本轮冒烟补充证据）：PRO-16/22/27/44/46/67、AUX-22/27、WDG-02/08/10。
- 附因子项（未执行的子断言，不改主层）：CHAT-35 大字档、CHAT-37 明天路由、AUX-22 六类设备重测、AUX-24 重启仍在、AUX-27 撤销、PRO-17 条件设备观察、PRO-29 权限面、PRO-31 离线发布设备、PRO-56 删除动作设备、PRO-34 7 天留存（沿批 8 NOT-VERIFIED）。

## 十、如实声明

1. 本矩阵是**分层去向账**，不是 134 条全验声明：D 层=模拟器证据（OEM 差异归真机），C 层=组件证据，R=未验移交。
2. 组件锚点格式为 `AC 号 @ 测试文件`（本轮 grep 实证 266 处引用）；行内「文件级锚点」指该 AC 断言落在该文件的对应测试组内，AC 编号注释即为断言锚。未逐一复述断言名，复核入口=test/ 目录。
3. 12 条专业候选不因其出现在本表而视为用户逐项确认。
4. 本轮 S8b 冒烟**未发现新缺陷**（全链路一次通过）；两条遗留尝试（S7 遗留 1/2）如实 BLOCKED，见 `RESULTS.md` §五。
