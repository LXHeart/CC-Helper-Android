# 批 10 修复任务书（全项目梳理 · 输入冻结版）

- 输入冻结：`INPUT-review-report.md`（全项目梳理报告，运行 dwfrun-fde20ac2；基线 commit `72048c6`）。
- 范围：报告第三、五节全部 72 条已核实发现 + 工程基线两处红项；本文件按文件所有权切成六个工作包（S10-1~S10-6），每包文件互斥。
- 新落账用户决定（2026-11-28，见 decisions.md）：**AD-030** 待办提醒总开关补实现；**AD-031** 重复待办下一期提醒继承父代配置（显式配置原样继承，null 保持不提醒）；**AD-032** 撤销完成恢复 5 秒硬窗口（超窗拒绝且只回退本条）。B04-1 按 AD-018 既有口径修（新任务默认提醒），无需新决定。
- 明确不在范围（报告附录筛选剔除项）：chat_controller 职责拆分（C03-6）、流式增量整页重建（C03-5）、notes.update null 标题（C02-6 未复现）。不得顺手扩面。

## 全体纪律（每个实例都适用）

1. **只改本包「可写文件」清单内的文件**；共享冲突先报主理人，不抢写。测试文件跟随被测文件同包新增/修改（`cc_helper_app/test/` 下对应路径）。
2. **不得运行 flutter / dart / gradle / npm / adb / 模拟器命令**（包括 dart format、dart fix、flutter pub get）。可以 grep / 读文件 / git status。主理人在波间统一跑 `flutter analyze` 与测试门禁，失败回派你修。
3. 每条发现：先读证据位置确认现状 → 修复 → **补钉住行为的回归测试**（发现里已给用例方向的照做；没给的按最小行为断言补）。注释里旧口径文案（如 TOOL-AC-06「只取第一笔」）随行为一并修订。
4. 分层纪律不变：core_logic 纯 Dart 无 Flutter 依赖；界面层不碰存储与网络；写操作走既有命令层/写队列；不得引入新依赖。
5. 回传：改动文件清单（含新增测试）、每条发现的处置一句话（done / 部分done+原因 / 未动+原因）、自行发现的相邻问题（只登记不扩修）。整体不超过 400 字 + 文件清单。

---

## S10-1 记账·工具层权威对齐（可写：`lib/agent/tool_executor.dart`、`lib/agent/tools/ledger_tools.dart`、`lib/agent/tools/weight_tools.dart`、`lib/agent/l1_kit_service.dart`、`lib/core_logic/rule/chat_rule_engine.dart`、`lib/core_logic/weight/`（新增共享校验）、`lib/agent/outbound_guard.dart`、`lib/agent/tools/notes_tools.dart`（仅 outboundPolicy 注册参数）、对应 test）

- **B02-1 / C01-2（高）**：`tool_executor.dart:141-151` 同笔去重沿旧 O13 口径，同额两笔只落第一笔，违背 AD-017。修法：businessKey 判据改为含解析后分类、收支方向与备注（可选 schema 加 ordinal），同步更新 `ledger_tools.dart:389-398` isSameBusiness 与 `tool_executor.dart:142` 旧 TOOL-AC-06 注释；补同句同额两笔均落库的回归用例。
- **B02-3 / C02-4（高）**：`ledger_tools.dart:255-258` 浮点误判两位小数（1.15/19.99 被拒），与表单 `module_form_page.dart:429-431`（1e-9 容差）不一致；`:609-621` update 侧又无小数位校验（0.123 静默变 0.12）。修法：抽 add/update 共用「文本/数值→整数分」解析，容差口径对齐表单（或复用 core_logic ledgerParseAmount）；补 1.15 / 19.99 / 0.123 拒绝的用例。
- **B02-4（中）**：`weight_tools.dart:233-236` 一律四舍五入到 0.1kg，斤/磅存储值偏离钉死换算（148 磅应 67132g）。修法：add/update 走 core_logic weightToGrams+weightNormalizeInput（仅输入超 1 位小数才取整并出披露行，斤/磅取到克）；补跨单位换算用例。
- **C05-2（中）**：`weight_tools.dart:683-714` MA7 与「较上次」按窗口内记录算，偏离 PRD「全部记录」。修法：改读全部记录（消费 weightMa7/weightCanonicalOrder）；补跨窗口边界用例。
- **B06-1（高）**：`l1_kit_service.dart:379` to_date 硬传 `unit:'s'`，毫秒时间戳算错日期还声称成功。修法：按 L1 位数规则解析并在 note 披露单位。
- **C04-2（中）**：`l1_kit_service.dart:393-404,449-455` 进制域检查只验 2..36 而 L1 支持集更窄，报错文案误导。修法：校验改 devRadixBases 支持集；`_intArg` 解析失败返回错误不静默折缺省。
- **B06-2（高）**：`l1_kit_service.dart:178` random_pick 不去重、超 20 不裁剪不披露、「换一个」不保证换得掉。修法：走 kitPrepareCandidates（超 20 在 note 披露）；结果卡加「换一个」动作或如实披露重抽语义（照 S2 候选卡动作同排规格）。
- **C05-3（中）**：`chat_rule_engine.dart:117-120,267-269` outOfScope 词表含「基金/股票」，规则模式可记账句被误判。修法：`_matchesOutOfScope` 加让位条件——句中同时命中记账动作词与金额数字时不判范围外；补「买基金花了五百块→ledger.add」用例。
- **C01-1（高）**：`outbound_guard.dart:148` 白名单断言 `name.startsWith('notes.')` 误伤 notes 写类回填——四个写类工具（notes_tools.dart）均未传 outboundPolicy，LLM 路径记笔记在已落库后必被终止且重试同败。修法：断言①按注册面收窄到 countOnly 工具集（或仅约束 notes.query），放行 notes 写类全量回填并续跑；在 notes_tools 写类工具注册处按需补 outboundPolicy 标注；补守卫放行测试（写类回填全量通过、query 仍受约束）。
- **B07-2（中，仅创建共享函数）**：在 `lib/core_logic/weight/` 新增身高（50–250 整数厘米）与目标体重（10.0–500.0 公斤）闭集共享校验函数（含失败文案，与 `weight_tools.dart:801-826` 同源）；**设置页两个输入框的接线归 S10-6，不要碰 settings 文件**。补函数单测。

## S10-2 待办·提醒管线（可写：`lib/agent/commands/todo_commands.dart`、`lib/agent/tools/todo_tools.dart`、`lib/notify/reminder_planner.dart`、`lib/notify/reminder_commander.dart`、`lib/notify/recovery_reconciler.dart`、`lib/notify/todo_alarm_bridge.dart`、`lib/data_center/dc_writes.dart`、`lib/data_center/data_center_controller.dart`（仅 todo 取消完成相关）、对应 test）

- **B03-1（高，命令侧）**：`todo_commands.dart:140` edit 无校验，patch 合并结果可落空标题→整库判损坏。修法：edit 对合并结果补 todoValidateTask 同款校验（标题非空、重复需到期日、非法整次拒绝）。**DC 表单 todo 分支标题必填校验归 S10-4，不要碰 module_form_page.dart**。
- **B04-1（高）**：新建待办 reminder=null 被 planner 判 none 永不排程，卡片/详情却显示「跟随全局默认」。修法（按 AD-018 既有口径）：新建路径（todo_tools add / DC 表单 / 聊天命令）未显式指定提醒时，写入 AD-018 默认提醒配置（有时刻→默认提前 1 天；仅日期→默认 D−1 07:00）；迁移存量 null 保持不提醒，其标签/文案如实写「不提醒」（不再写「跟随全局默认」）。S10-6 之后再叠加「全局默认时机」偏好读取，本包先把默认值路径打通。
- **B04-2（高）**：`recovery_reconciler.dart:392-408` 补投绕过发布门免打扰。修法：republish 发布前补 isWithinDndAt 判定；落窗则保持 consumed+publishFailed 不改账，并排一条 08:05（窗尾）顺延 alarm 届时再投；补 22:00–08:00 内补投被顺延的用例。
- **B04-5 / C07-2（高）**：`reminder_commander.dart:240-255` syncTask 把窗内 scheduled/deferred 活账提前翻成终局 unplanned。修法：unplanned 分支对仍在可发布窗内的活账不降级不撤桥（迟发留给对账器）。
- **C07-1（高）**：`reminder_commander.dart:302-313` boot/强停后 sameTarget 幂等短路不重建桥。修法：恢复来源 rearm 强制重发 bridge.schedule（同 id 幂等覆盖），或短路前核对桥在位；补 boot 重排回归测试。
- **B03-2（中，AD-031）**：`todo.dart`（core_logic）spawn 不复制 reminder。修法：spawn 原样继承父代 reminder 配置（null 仍 null）；经 todo_commands 生成下一期路径核实落库字段；补「父代显式配置→子代同配置；父代 null→子代不提醒」两用例。
- **C02-1（高）**：「取消完成」实际删除已生成下一期（`dc_writes.dart:243-247` undoComplete）。修法（AD-032 配套）：TodoCommands 新增 uncomplete(taskId)（包 L1 todoUncompleteTask，仅回退本条完成状态，不动下一期、不增提醒额度）；DC「取消完成」改走 uncomplete 并修正成功文案（现文案「不回收已生成下一期」与行为相反）；undoComplete 若无剩余调用方则移除并在报告注明。聊天入口改线归 S10-5（契约：工具 id `todo.uncomplete`，payload {id}），你负责命令+注册+DC 侧。
- **B08-3（中，AD-032）**：撤销窗口恢复 5 秒硬窗口。修法：task 记录补/核实 completedAt 时间戳；uncomplete 在命令层校验「完成时刻起 5 秒内」，超窗拒绝并给明确失败文案（只回退本条语义不变）；补窗口边界用例（5 秒内成功/超窗拒绝）。UI 置灰归 S10-5。
- **C12-2（中，注释部分）**：`todo_alarm_bridge.dart:322` 注释内 `#738` 触发裸色扫描。改写注释措辞复绿（不改正则，正则归 S10-6 评估）。交付门登记归 S10-6。
- 补：`reminder_planner.dart:307-315` config==null→none 注释补「迁移零追发语义（AD-029②），新建任务已由命令层写默认配置」。

## S10-3 存储纪律（可写：`lib/agent/chat_history.dart`、`lib/storage/file_raw_store.dart`、`lib/storage/storage_service.dart`（限 clearAll/清空全部与 todo 队列写回相关段）、`lib/storage/backup.dart`、`lib/core_logic/alerts/alerts.dart`、对应 test）

- **C01-3（高）**：`chat_history.dart:208-227` append 遇坏档整份重写、静默丢弃损坏文件。修法：softFail 读到坏档时跳过本次落盘、记 lastError，不覆盖原文件；补坏档不覆盖用例。
- **C05-1（高）**：`alerts.dart:157-173` 预览趟 `_passCopy` 直接收 getDB() 真库单例并就地写 alerted/handledAt。修法：预览改在深拷贝上跑；补镜像测试（预览前后真库快照不变）。
- **C06-3（中）**：`file_raw_store.dart:74-78` `<key>.json.tmp` 残留不清理、不进备份排除（密钥明文 tmp 可被系统备份带走）。修法：密钥与 journal 的 .tmp 补进两份备份排除规则（`backup_rules.xml`/`data_extraction_rules.xml` 若需改，报主理人——android/ 下 xml 默认不归你，先列清单）；写入失败 catch 清理 tmp；remove/clearAll 时顺带清理残留。补用例。
- **C06-1（高）**：`storage_service.dart:2142-2166` clearCompletedTodos（及 complete/undo 同型）在写队列外 loadState 后整包写回，可覆盖在途写。修法：写回移进 mutate 队列内 fn，基于出队时权威读数计算 next，removed 从返回结果统计；补并发交错的丢更新回归用例。
- **C06-2（中）**：`storage_service.dart:1934` _finishCleared 把体重单位/身高/目标重置为默认，违背 AD-014。修法：保留旧库 weightSettings（对照 :1274 fresh 分支）；补 J12 断言钉住单位/身高/目标跨清空保留。

## S10-4 表单·物品域（可写：`lib/data_center/module_form_page.dart`、`lib/data_center/module_detail_page.dart`、`lib/data_center/module_list_page.dart`、`lib/agent/tools/expiry_tools.dart`、`lib/core_logic/expiry/`（statusOf 判据若需）、对应 test）

- **B01-1（高）**：`expiry_tools.dart:534-537` update 仅 cancelScheduledFor，alerted/ackAt/handledAt 残留吞提醒。修法：update 落库事务里当 effectiveExpiryDate 变化时同步清空 alerted 位与 ackAt/handledAt（复用 alert_bits 撤位口）；仓储层避免经无 alerted 字段的 ExpiryRecord 中转（`persisted_data.dart:600-638` 只读参考，改动若必须触及 persisted_data 先报主理人）。补「改期后提醒重走」用例。
- **B01-2（高）**：开封后期限单位「年」展示按年、提醒引擎按月。修法：DC 表单 openUnit（`module_form_page.dart:1181-1187`）与 expiry.add schema openLifeUnit enum 收敛为 m/d；存量 'y' 按导入容错口径（按月解释）并在详情如实标注；补存量 y 读取用例。
- **B01-3（高）**：`expiry_tools.dart:229-264,516-526` 对话录入缺 §6.4 校验：生产/开封日期可晚于今天、update 可落「半组」。修法：add/update 落库前补校验——日期晚于今天追问不落库；组不完整（有日期无期限或反之）按 TOOL-AC-07 追问缺失项；`expiry_rules statusOf` 补「到期年份 >9999 → invalid」；补用例。
- **S03-4 / C08-2（高）**：`module_form_page.dart:296-300,514-526` 到期方式切走后生产日期残留、重开误判回旧模式、直填到期日被静默清掉。修法：`_saveExpiry` 的 productionDate 处理与其他组对称对齐（统一保留或统一置空）；`_dateModeOf` 优先判 directExpiryDate；保存前如有将被清除的隐藏组给提示；补「改模式→重开表单→原样保存」测试。
- **C08-3（中）**：`module_form_page.dart:286-293` 编辑载入失败仍渲染空表单+保存条，返回必弹脏稿保护框。修法：载入失败改渲染 DataCenterErrorState（无字段、无保存条、重试重载）或失败路径先 _snapshot 固定空基线；补失败态测试。
- **B02-2 / C08-1（高）**：`module_form_page.dart:257-259,631-642` 体重编辑按记录单位回填却按显示单位保存，可静默翻倍。修法：编辑模式标签、回填、保存三处取同一单位（二选一并注释说明）；补「单位不同编辑往返克数不变」组件测试。
- **B03-1（高，表单侧）**：`module_form_page.dart:399-411` todo 分支无标题必填校验（字段却标「必填，1–50 字」）。修法：就地校验标题非空（与 expiry 分支 :368-369 同型），提示文案与字段标注一致；补空标题拒绝组件测试。
- **S03-1（中）**：`module_detail_page.dart:175-181` 物品详情仅编辑/删除两动作，无状态管理入口。修法：详情补「先别提醒/恢复提醒」「标记已处理/恢复管理」切换钮（走 PersistedExpiryRepository.update 既有 ackAt/handledAt，handle 沿对话口径带后果说明确认）；列表补「已处理」chip 与行值状态。分类管理（F-04 另立入口）如可顺带复用既有分类工具则做，否则登记未动+原因。
- 补：`module_form_page.dart:1181-1187` openUnit 选项收敛后同步字段标注与提示文案。

## S10-5 对话页·样式（可写：`lib/chat/chat_controller.dart`、`lib/chat/chat_page.dart`、`lib/chat/widgets/` 全部、`lib/agent/cards.dart`（仅候选卡 payload 结构）、对应 test）

- **B05-1 / C03-1（高）**：`chat_controller.dart:1000-1012` 候选卡「确定」对 expiry/ledger/weight 一律派发 `$module.delete`，todo/notes/habits 无响应。修法：候选卡 payload 携带发起工具 id 与原始参数（去目标字段），onSelectCandidate 按原工具重放 `originToolId + {…原参数, id: 选中项}`（删除类自然落入既有确认门）；六模块统一走此路径。需要各工具产出候选处同步带 originToolId——`lib/agent/tools/` 下工具文件**只读参考**，若必须改工具侧 payload 字段，列出文件清单报主理人批注后改（tools 文件本波归 S10-1/S10-2/S10-4，勿直接改）。
- **B05-2 / S05-5（中）**：`chat_page.dart:426-436` 降级横幅「重试」只 markRead()。修法：「重试」接控制器 retry（重发最近一条 failed 用户条目；无失败消息时隐藏按钮或触发一次轻量连通性检查，保证按钮可见即有效）。
- **B05-3 / C03-4（中）**：`chat_page.dart:440,623-675` 空流引导不按可用性分态。修法：availability==noKey 或（entries 空且无 historyError）才渲染完整引导；有 key 空态给中性欢迎句；读失败态只留错误行不叠加引导。
- **B05-6（中）**：`chat_page.dart:398` 清空对话历史仅 invalidate controller，确认登记残留可再执行。修法：清空成功后同步清空确认单登记（confirmationRegistry 清口）。
- **C03-2（中）**：`chat_controller.dart:969` 习惯撤销拼出不存在的 habits.undo。修法：undo 分支按模块映射（habits → habit.uncheck，参数用 payload id）；补点「撤销」→打卡被撤销的组件测试。
- **S05-1（中）**：`chat_page.dart:553-569,678-691` notes/habits 卡「查看」落数据中心首页。修法：_moduleOf 补 notes/habits 分支，深链直达该条详情（路由参数沿 todo 深链既有模式）。
- **S01-1（中）**：`settings_widgets.dart:565-576` showStrongConfirm 未按规格排版。⚠️ settings_widgets.dart 本波只读参考、改动归 S10-6——**你只在 chat 侧不依赖该改动的情况下完成你包内其余项，此项登记移交**。若强确认样式必须本波统一，报主理人。
- **S01-2（低）**：`chat_page.dart:328-334` 品牌字补 fontFamily:'serif' + AppFontScale.serifStack（与 SettingsPageTitle/DataCenterAppBar 同写法）；AppBar 补 bottom: PreferredSize(height:1, --line)。
- **S01-5（低）**：`result_card.dart:67,159,186,247,318-324,484-490` 圆角统一走 tokens.radius（r-xl/r-pill/r-sm/r-xs）；卡头 6dp 收敛到 r-xs。
- **S02-3（中）**：`result_card.dart:196-208` 今日简报默认只露三块。修法：改 2×2 四块默认全显（简报卡专用路径，通用 fields 卡不动）。
- **S02-4（中）**：`scroll_to_latest_fab.dart:64-84` 深色档角标白字对比度约 2.5:1。修法：改 danger-bg 底＋danger 字＋line-danger 描边（三档都核）。
- **S02-1（中，later 提前并入）**：`chat_page.dart:283-291,444` 浮钮覆盖层压卡头。修法：按原型 r4 停靠条结构（AD-028）改为消息流与 ChatComposer 之间的固定停靠带（可见时占 40+12dp，right 12→16），消除对消息流的覆盖。
- **B08-3（UI 侧，AD-032）**：聊天「撤销完成」按钮接 5 秒窗口：窗口内可点（调 S10-2 的 `todo.uncomplete`）；超窗置灰并提示「已超时，可在数据中心编辑」。窗口判定用卡片条目完成时刻。契约若 S10-2 尚未合入，先按本契约写好接线。
- **C09-4（低）**：设置页清空后整页 reload 闪加载态——⚠️ settings_page.dart 归 S10-6，**本项登记移交**。

---

## 后续波次（本文件只冻结第一波；S10-6 设置批、S10-7 kit 测试/别名/widget 原生、文档折入与验收另行派发）

- S10-6（第二波，独占 settings_*.dart + 工程门面）：AD-030 开关两行+发布门接入+「到期提醒」改标「物品到期提醒」；B07-2 设置页接 S10-1 共享校验；B07-3 隐私披露补语音/笔记/widget；B07-4/S05-8 清空全部确认补「设置与偏好」保留行；S04-6 导出说明补「不含对话历史」；C09-1 设置页失败态；C09-4 去闪加载；C12-7 提版 0.2.0+9；C12-4 README 三处；C12-2 两守卫登记回 RESULTS 门表与 cc_helper_app README；裸色正则修复评估。
- S10-7（第三波）：C11-1/B06-3 kit 六族工具级测试换挂 L1KitService+Transitional 声明；C04-1 ALIASES 24 条移植+金样本；C04-4 dev_tools 手写解码器严格化对齐权威（\u 仅按 ^[0-9a-fA-F]{4}$ 校验、devUtf8String 最短编码长度校验，从 Node 补金样本）；C10-2/C10-3/S04-4 widget 原生批（Kotlin）。
- S10-8（第二波，与 S10-6 并行、等第一波合入后开工）：S03-2 把 S4 发布门计划计算（基础点→DND 顺延→资格状态）抽成可供 UI 调用的纯读函数，待办表单在截止/提醒变化后展示同源三行预览，详情「提醒」字段下展开同源预览，文案沿 §4.7 状态表（可写：lib/notify/reminder_plan_preview 新文件或 reminder_planner 纯函数导出、module_form_page、module_detail_page——等第一波合入再动，避免与 S10-2/S10-4 冲突）。
- 文档折入（第四波，分析师）：B08-4 五份需求文档修订 pass（proactive §3/§4/PRO-AC-11、aux-ui 数据组六行、overview §3.2、agent-chat §6 笔记出网、OQ-11 改判）；B08-1 REAL-DEVICE-MATRIX §十二 承接行；AC-MATRIX AUX-AC-19 随 S10-6 更新。
- 验收（第五波）：QA 计划与执行、三审、裁决官；release+aapt2 门禁；模拟器走查（含 integration_test 三件）；真实 LLM 探针；miniprogram 前端评审+npm run check。
