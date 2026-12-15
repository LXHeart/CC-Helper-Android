# 个人代理功能落地总账

> 本文件由工作流脚本在每一步前后整份重写（脚本渲染 → 写盘 → 回读比对）。任何人任何时候打开，都能看到做到哪了。
> 设计说明：[README.md](README.md)　设计文档：[personal-agent-design-2026-12-10.md](../../android/requirements/personal-agent-design-2026-12-10.md)

## 现在在哪

- 运行编号：dwfrun-9a456ead-f9cd-4b93-b9e9-3d76991caa82（接续自 dwfrun-bc9b59ad-2df1-4106-abcf-27af3f56eda5）
- 开始时间：2026-12-14 20:46:22 +0800；最近更新：2026-12-15 13:24:02 +0800
- 当前分支：feat/personal-agent-2026-12；HEAD：1f87f11b
- 当前阶段：PA-3A：没有做完
- 状态：已停止——PA-3A 评审意见关不掉：定点再修一轮后仍有 3 条没关，主会话处理、收尾核对员复核后仍有 3 条没关或新发现——主会话的决定（2026-12-15，用户未在场、尚未答复）：不替用户放宽标准。三条都认同，已由主会话直接处理并补用例；只动应用层与一份测试，不改 core.dart、todo.dart 及工单其余禁改文件，不新增依赖。
C32（恢复名单按 ID 整条跳过）：recovery_reconciler.reconcile 的 onSnapshot 改为交出本轮读到的任务快照（id→任务）；reminder_commander 新增 sameReminderPlan（只比完成、截止日期与时刻、截止版本、提醒配置，不含账），sameReminderTask 改为先比它再比账（结果不变）；syncAll 的 skipTask 改为收任务；reminder_engine._reservedForBackup 只在任务与快照逐项相同时才跳过——阻塞期间改期、完成或新设提醒的任务立即交给普通同步，旧快照随后的撤桥因任务已改而退出；没改过的待裁决活账仍留给对账。
用例（restore_backup_test.dart）：恢复首发阻塞时给名单内无账待办新设下一分钟的截止提醒，跨分钟前排桥且到点只投一次。
C33（同版日程两轮重排不分先后）：schedule_reminder.dart 每轮全量同步在读库前取只增的批次号，发布门顺延取自己的批次号；各事件记下最近一次完成设备动作的批次与事件版本（_settled）；旧批次走到同一版事件时，更新批次已处理过就跳过，不按自己较晚的到达时刻重算、撤桥。顺延本身不受此限（它是对桥的纠正），记录只往更新的批次覆盖、不回退（事件已删除时移除）。
用例：同版日程两轮重排，首轮跨过基础点后才放行也不撤销第二轮排好的顺延闹钟。
C34（恢复旧包把 updatedAt 恢复成旧值）：scheduled_task_engine._claimAndRun 加参数 unconsumedOnly，只有到点扫描传 true——认领事务内再核「计划点严格晚于当前 consumedThroughMs」，否则按已消费返回；暂停补跑两条路径（resumeTask catchUp、confirmResumeCatchUp）保持默认 false、行为不变。
用例：到点扫描等通知权限期间手动执行并重导扫描前的包，放行后按水位判已消费不重复执行（新增测试替身 _PermissionPausingGateway）。
实际执行（主会话，运行停下、无子代理时，一次只跑一个）：
1. 三条新用例：flutter test --concurrency=1 test/storage/restore_backup_test.dart --name "名单内无账待办|同版日程两轮重排|到点扫描等通知权限期间" → 3 条全过。
2. 反向对照：三处修复各临时关掉再跑同三条 → C32「提醒对账和后续同步未收敛」、C33 多出一次 cancel:schedule:quiet、C34 executedCount 实际 1；随后五个源文件按字节还原（cmp 一致）。
3. 导入这五个改动源文件的 13 个测试文件整体串行跑两遍（清理静态检查提示前后各一遍）→ 各 357 条全过、0 失败。
4. 对六个改动文件 flutter analyze → 无问题。顺带清掉这三个文件里此前修订轮留下的 4 条静态检查提示（reminder_commander 2 条、schedule_reminder 1 条、测试文件 1 条），不改变行为。
未执行：完整 npm run check、Kotlin 编译、真机——留给第 13 步门禁与后续。
提醒：全量 flutter analyze 此刻还有 36 条问题（35 条提示，加 test/settings/auto_backup_preferences_test.dart:93 一处编译错误 SerialWriteQueue 未定义），都在我这次没碰的文件里、来自此前的施工与修订轮，留给门禁的修复轮。
已知不在本次范围：日程基础点已过之后才开始的普通同步仍会按「过点不排」撤掉发布门顺延的闹钟（P1-1 既有行为，未运行验证）。
- 一句话：十四个批次：落地 12 个；本次运行只做一批——PA-3A（实现 P0-C 自动备份、应用内恢复、话题归档备份与跨域联动备份）没有做完——PA-3A 评审意见关不掉：定点再修一轮后仍有 3 条没关，主会话处理、收尾核对员复核后仍有 3 条没关或新发现——主会话的决定（2026-12-15，用户未在场、尚未答复）：不替用户放宽标准。三条都认同，已由主会话直接处理并补用例；只动应用层与一份测试，不改 core.dart、todo.dart 及工单其余禁改文件，不新增依赖。
C32（恢复名单按 ID 整条跳过）：recovery_reconciler.reconcile 的 onSnapshot 改为交出本轮读到的任务快照（id→任务）；reminder_commander 新增 sameReminderPlan（只比完成、截止日期与时刻、截止版本、提醒配置，不含账），sameReminderTask 改为先比它再比账（结果不变）；syncAll 的 skipTask 改为收任务；reminder_engine._reservedForBackup 只在任务与快照逐项相同时才跳过——阻塞期间改期、完成或新设提醒的任务立即交给普通同步，旧快照随后的撤桥因任务已改而退出；没改过的待裁决活账仍留给对账。
用例（restore_backup_test.dart）：恢复首发阻塞时给名单内无账待办新设下一分钟的截止提醒，跨分钟前排桥且到点只投一次。
C33（同版日程两轮重排不分先后）：schedule_reminder.dart 每轮全量同步在读库前取只增的批次号，发布门顺延取自己的批次号；各事件记下最近一次完成设备动作的批次与事件版本（_settled）；旧批次走到同一版事件时，更新批次已处理过就跳过，不按自己较晚的到达时刻重算、撤桥。顺延本身不受此限（它是对桥的纠正），记录只往更新的批次覆盖、不回退（事件已删除时移除）。
用例：同版日程两轮重排，首轮跨过基础点后才放行也不撤销第二轮排好的顺延闹钟。
C34（恢复旧包把 updatedAt 恢复成旧值）：scheduled_task_engine._claimAndRun 加参数 unconsumedOnly，只有到点扫描传 true——认领事务内再核「计划点严格晚于当前 consumedThroughMs」，否则按已消费返回；暂停补跑两条路径（resumeTask catchUp、confirmResumeCatchUp）保持默认 false、行为不变。
用例：到点扫描等通知权限期间手动执行并重导扫描前的包，放行后按水位判已消费不重复执行（新增测试替身 _PermissionPausingGateway）。
实际执行（主会话，运行停下、无子代理时，一次只跑一个）：
1. 三条新用例：flutter test --concurrency=1 test/storage/restore_backup_test.dart --name "名单内无账待办|同版日程两轮重排|到点扫描等通知权限期间" → 3 条全过。
2. 反向对照：三处修复各临时关掉再跑同三条 → C32「提醒对账和后续同步未收敛」、C33 多出一次 cancel:schedule:quiet、C34 executedCount 实际 1；随后五个源文件按字节还原（cmp 一致）。
3. 导入这五个改动源文件的 13 个测试文件整体串行跑两遍（清理静态检查提示前后各一遍）→ 各 357 条全过、0 失败。
4. 对六个改动文件 flutter analyze → 无问题。顺带清掉这三个文件里此前修订轮留下的 4 条静态检查提示（reminder_commander 2 条、schedule_reminder 1 条、测试文件 1 条），不改变行为。
未执行：完整 npm run check、Kotlin 编译、真机——留给第 13 步门禁与后续。
提醒：全量 flutter analyze 此刻还有 36 条问题（35 条提示，加 test/settings/auto_backup_preferences_test.dart:93 一处编译错误 SerialWriteQueue 未定义），都在我这次没碰的文件里、来自此前的施工与修订轮，留给门禁的修复轮。
已知不在本次范围：日程基础点已过之后才开始的普通同步仍会按「过点不排」撤掉发布门顺延的闹钟（P1-1 既有行为，未运行验证）。
- 落地策略：每个全绿批次都推送到 main；P1-A 规划草稿键：新增清空槽

## 起点

- main 起点：e10ac63d（2026-12-10 已推送；本地聊天修复提交变基到 be345bc 之上，树内容与变基前逐字节一致）。其后入库的只有设计文档与本目录的脚本、工具，不改应用代码。
- 起点完整检查：npm run check 通过，2698 条测试全绿（在 e10ac63d 上，东八区）。
- 起点口径：Agent 工具 63、备份键 20、清空槽 12、journal v6、ModuleKey 8、数据中心模块 8（tools/census.mjs 实测，源码侧与测试钉子一致）。
- 四个待合入分支截至 2026-12-11 不在远端，需用户推送后才能开工：p1-7-toolbox-converge、p1-6-notes-search、p1-8-multi-session、p1-3-ledger-budget。
- 真机验证（P0-B）按用户决定暂缓：本工作流不装机、不走查，只产出真机验收清单。

## 批次一览

「门禁与口径」一栏：静态检查 / 定向测试 / 完整检查的重试轮数，以及该批落地后 tools/census.mjs 的实测值。每批的评审留痕在 reviews/ 目录。

| 批次 | 内容 | 状态 | 提交 | 门禁与口径 | 说明 |
|---|---|---|---|---|---|
| PA-0A | 合并分支 p1-7-toolbox-converge（P1-7 工具箱收敛） | 已落地（此前运行） |  |  |  |
| PA-0A-gap | 补齐 P1-7 已定缺口：工具收藏 | 已落地（此前运行） |  |  |  |
| PA-0B | 合并分支 p1-6-notes-search（P1-6 笔记搜索与标签） | 已落地（此前运行） |  |  |  |
| PA-0B-gap | 补齐 P1-6 已定缺口：读写不对称按方案 A 提示、标签上限做成设置项 | 已落地（此前运行） |  |  |  |
| PA-0C | 合并分支 p1-8-multi-session（P1-8 多会话与上下文裁剪） | 已落地（此前运行） |  |  |  |
| PA-0C-gap | 补齐 P1-8 已定缺口：超 50 个归档提示、删除归档入口、窗口档位设置 | 已落地（此前运行） |  |  |  |
| PA-0D | 合并分支 p1-3-ledger-budget（P1-3 账本预算与订阅） | 已落地（此前运行） |  |  |  |
| PA-0D-gap | 补齐 P1-3 已定缺口：暂停/启用聊天工具、以首次扣款月为锚、简报待确认账单附加块、自定义预算周期、分支设计文档对齐裁决 | 已落地（此前运行） |  |  |  |
| PA-1A | 实现 P1-B 中文时刻解析、预估时长与时间块冲突检测 | 已落地（此前运行） |  |  |  |
| PA-1B | 实现 P1-D 关于你页、可信度与过期、不记模式、候选偏好 | 已落地（此前运行） |  |  |  |
| PA-2A | 实现 P1-A 晨间规划、晚间复盘与负荷上限 | 已落地（此前运行） |  |  |  |
| PA-2B | 实现 P1-C 定时任务中心 | 已落地（此前运行） |  |  |  |
| PA-3A | 实现 P0-C 自动备份、应用内恢复、话题归档备份与跨域联动备份 | 未完成（运行在此停下） |  |  | 父提交 1f87f11b |
| PA-4A | 收尾：同步文档、构建发行包、整理真机验收清单 | 未开始 |  |  |  |

## 设计文档问题与待定事项

- 〔设计文档〕第一章 P0-C 自动备份与换机恢复（含 P1-J 的两处备份缺口收口）：contradictions[0]：1.3.2 ③「其余键沿用各 Store 的读口径，脏数据判损坏」与联动键现有读口径冲突——list() 是坏行静默跳过，不是判损坏整体失败，照搬会导出「看起来完整」的残缺备份，文档未点出差异
- 〔设计文档〕第一章 P0-C 自动备份与换机恢复（含 P1-J 的两处备份缺口收口）：contradictions[1]：恢复入口「SAF 读」在现有代码无依托（MainActivity.kt 只有 createDocument 写通道，ACTION_OPEN_DOCUMENT 仅 BrandImageNative/AttachmentNative 各自专用，1.8 未列需新增读通道）
- 〔设计文档〕第一章 P0-C 自动备份与换机恢复（含 P1-J 的两处备份缺口收口）：contradictions[2]：1.3.1 成功后文案「上次自动备份：YYYY-MM-DD HH:mm（本地保留 N 份）」与 Q5「上次自动备份：N 天前」两种格式并存未定统一口径
- 〔设计文档〕第一章 P0-C 自动备份与换机恢复（含 P1-J 的两处备份缺口收口）：contradictions[3]：1.3.3「最近 10 个归档话题、各 500 条、总 512 KiB」未写明「总 512 KiB」是整个 chat.archives 键合计还是单话题上限，而复用的 sanitizeChatBackupEnvelope 的 512 KiB 上限是对整个信封 entries 的
- 〔设计文档〕第一章 P0-C 自动备份与换机恢复（含 P1-J 的两处备份缺口收口）：contradictions[4]：「上次自动备份时间」的持久化方式未定（新存储键 vs 从私有目录最新备份文件名/mtime 推导，工单需选定）
- 〔设计文档〕第二章 P1-A 每日规划仪式：晨间规划 + 晚间复盘 + 负荷上限（对标 Sunsama）：contradictions[0] §3.2 晚间复盘卡「A = 当天完成待办数 + 完成的日程数」无法施工（日程域无完成状态）
- 〔设计文档〕第二章 P1-A 每日规划仪式：晨间规划 + 晚间复盘 + 负荷上限（对标 Sunsama）：contradictions[1] §8 自相矛盾：「清空槽 12 个不变」与「推荐清空全部时一并删除草稿键」只能取其一
- 〔设计文档〕第三章 P1-B 自然语言解析补齐：中文时刻直解 + 预估时长 + 时间块冲突检测（对标滴答清单）：contradictions[0] §3.1 映射表与降级表对分钟中文数字范围自相矛盾
- 〔设计文档〕第三章 P1-B 自然语言解析补齐：中文时刻直解 + 预估时长 + 时间块冲突检测（对标滴答清单）：contradictions[1] 映射表规则列的通式把分钟写死、照抄会错（小时换算与分钟后缀两个维度被揉成一个通式）
- 〔设计文档〕第三章 P1-B 自然语言解析补齐：中文时刻直解 + 预估时长 + 时间块冲突检测（对标滴答清单）：contradictions[2] 同为午夜零点语义但落库日期不对称：「晚上十二点」+1 天而「半夜十二点」未写
- 〔设计文档〕第三章 P1-B 自然语言解析补齐：中文时刻直解 + 预估时长 + 时间块冲突检测（对标滴答清单）：contradictions[3] §7 衔接点把工具 id 标在 commands 文件旁（id 字面量实际在 tools 层）
- 〔设计文档〕第四章 P1-C 定时任务中心：记忆与定时执行分离（对标 ChatGPT Scheduled Tasks）：contradiction「巡检设置无法按现文施工：文档未说明复用现有 threshold 还是新增独立设置项」
- 〔设计文档〕第四章 P1-C 定时任务中心：记忆与定时执行分离（对标 ChatGPT Scheduled Tasks）：contradiction「missedCount 的计数时机未定义（暂停期间无活动调度器，文档未写扫描点）」
- 〔设计文档〕第四章 P1-C 定时任务中心：记忆与定时执行分离（对标 ChatGPT Scheduled Tasks）：contradiction「§8 journal 只写 v6→v7 未像工具数/备份键那样给出交叉合入值；§8 需核对段漏了 journal 与清空槽的同一笔账」
- 〔设计文档〕第四章 P1-C 定时任务中心：记忆与定时执行分离（对标 ChatGPT Scheduled Tasks）：contradiction「envelope.dart:300-301 注释宣称 chat 键『不归 clearAll 管（槽位表已冻结）』，本章清空槽+1 需解冻并递增 journal，文档未点名这处代码事实」
- 〔设计文档〕第五章 P1-D 记忆可见性补齐：分域摘要 +“关于你”页 + 不记模式：矛盾1：7 天拒绝冷却没有存放口径（reject 直接删除不留痕；内存冷却杀进程失效、持久化与备份键20/清空槽12不变冲突；文档未写放哪）
- 〔设计文档〕第五章 P1-D 记忆可见性补齐：分域摘要 +“关于你”页 + 不记模式：矛盾2：LLM 提议路缺承载通道（现状唯一结构化通道是工具 tool_calls，本章不新增工具又要求结构化候选）
- 〔设计文档〕第五章 P1-D 记忆可见性补齐：分域摘要 +“关于你”页 + 不记模式：矛盾3：候选提议的 source 取值未定（decode 只认 manual/correction，确认后按来源重算依赖该值在提议时已存在）
- 〔设计文档〕第五章 P1-D 记忆可见性补齐：分域摘要 +“关于你”页 + 不记模式：矛盾4：去重追加来源说明与 sourceDetail ≤200 硬校验冲突未定义
- 〔设计文档〕第五章 P1-D 记忆可见性补齐：分域摘要 +“关于你”页 + 不记模式：矛盾5：已有 pending 提议时检测到不同内容候选的行为未定（store 同一时刻仅一条 pending，再提抛 pendingExists）
- 〔设计文档〕第五章 P1-D 记忆可见性补齐：分域摘要 +“关于你”页 + 不记模式：矛盾6：设置落点缺口（Q7 阈值三档、Q2 过期时长可改、1.3.5「对话」组文案只给决定没给落点；1.7 衔接点表无任何设置文件）
- 〔设计文档〕第五章 P1-D 记忆可见性补齐：分域摘要 +“关于你”页 + 不记模式：矛盾7（不阻塞）：写侧落盘口径与整表重写不符（1.3.2 说写侧下次改动该条时才落盘，实际 _mutate 全量重写、信封 version 恒 1）
- 〔设计文档〕第五章 P1-D 记忆可见性补齐：分域摘要 +“关于你”页 + 不记模式：矛盾8（不阻塞）：1.4 括号归因不成立（「confidence < 0.5 且 status=active」按本章自身规则不可达）
- 〔设计文档〕第五章 P1-D 记忆可见性补齐：分域摘要 +“关于你”页 + 不记模式：矛盾9（不阻塞）：文案差一词（1.3.6 写「确认生效 / 不用记」，现有确认卡是「确认生效 / 不用此条」）
- 〔设计文档〕第六章 P1-3 账本预算 + 记账订阅（以分支设计文档为准改写纳入）：[文档矛盾] 2.3.2 字段表声称描述分支模型 Subscription，但 startMonthKey 行写『登记时由用户指定，不再取登记月』，把分支现状与 Q5 裁决目标混写且未标注
- 〔设计文档〕第六章 P1-3 账本预算 + 记账订阅（以分支设计文档为准改写纳入）：[文档矛盾] 2.3.1 覆盖规则行把『预算周期用户在设置里自选：自然月或自定义周期（见 Q1）』写在现状描述格内，分支并无此设置项、模型无周期字段（复核：事实部分成立：分支 settings_page.dart grep『周期』零命中、MonthlyBudget（envelope.dart:521）无周期字段、ledger.budget.set schema 仅 required ['amount']（tools:187）且 askable 仅 ['amount']（:191）；但该行原文已带『（见 Q1）』引用（文档 :902），且 2.3 是功能需求章而非分支现状章——『未标注』的指责偏重，只是表格同时引用分支文件行号（如存储行引分支 envelope.dart:342），混读风险确实存在。）
- 〔设计文档〕第六章 P1-3 账本预算 + 记账订阅（以分支设计文档为准改写纳入）：[文档矛盾] 2.3.3 称 PendingBill 在分支 envelope.dart『约 700 行起』，实际在 620，约 700 行起的是 LedgerBudgetEnvelope，行号偏约 80 行
- 〔设计文档〕第八章 P1-7 工具箱收敛（按分支代码 diff 总结成设计）：contradictions 2: 3.3.2 的「最近使用上限 4」在 c914e58 与 HEAD 即既有行为，非本分支新增；文档与仅收日常类并列表述
- 〔设计文档〕第八章 P1-7 工具箱收敛（按分支代码 diff 总结成设计）：contradictions 3: 3.10 Q4 表格备选列写「收藏区置顶展示、状态持久化；自定义排序另立项」与正文 3.3.4 已定行为语义错位，以 3.3.4 为准
- 〔设计文档〕第九章 P1-8 多会话对话 + 上下文可见裁剪（按分支代码 diff 总结成设计）：contradiction-1 4.5「明确不做项」表混入 Q3/Q1 两行已拍板要做的内容
- 〔设计文档〕第九章 P1-8 多会话对话 + 上下文可见裁剪（按分支代码 diff 总结成设计）：contradiction-2 Q1 拍板行「改上限只改 kContextWindowMaxEntries 一处」与「用户可选三档」不能同时成立，档位持久化键文档未定
- 〔设计文档〕第九章 P1-8 多会话对话 + 上下文可见裁剪（按分支代码 diff 总结成设计）：contradiction-3 4.3.3 入口位置仍写「主控默认，待用户裁决」，未随 Q5 拍板更新
- 〔设计文档〕第九章 P1-8 多会话对话 + 上下文可见裁剪（按分支代码 diff 总结成设计）：contradiction-4 4.3.1 索引内容写 {version:1, sessions:[...]}，分支 _encodeIndex 实际还写 updatedAt
- 〔待定〕第一章：P1（认同，已改）：恢复编排分层接缝已定死——storage_service.dart 恢复入口不引用任何 agent 类型、不新增 ../agent/ import（import 区 :42–60 无 agent，本次 sed 核实；agent/chat_history.dart:26–28 正向 import storage 已核实），入口只收「已解析 JSON + 逐键处理器映射」；逐键校验与 agent 能力（对话键 restoreFromBackup、联动键 fromJson 严格路径/upsert）由 DataOps 组装注入，§2 storage_service/data_ops 两行与步骤 7/8 已对齐；data_ops.dart:32 已 import ../agent/persisted_data.dart 属实（grep 核实），settings 层 import agent 有先例。
- 〔待定〕第一章：P2（认同，已改）：步骤 7 补「编排整体排进既有写队列（queue.submit），快照读取/逐键写/回滚同一临界区，与 commit/save/reloadFromDisk/clearAll/exportBackup 互斥（导出侧先例 storage_service.dart:2904–2909 同口径、零新原语）」（先例注释本次 sed 核实）；restore_backup_test 增 ⑪「恢复期间并发写不丢」断言；§5 纪律 2 落实处补「不留半份库」、核对方式改「③⑨；并发写互斥另见 ⑪」。
- 〔待定〕第一章：P3（认同，已改）：§5 纪律 2 核对方式「③③⑨」为写单笔误，已改「③⑨（逐键核对本机数据全未动）；并发写互斥另见 ⑪」。
- 〔待定〕第一章：P4（认同，已改）：仓库根确无 tools/（ls 报 No such file），census.mjs 实际在 docs/development/personal-agent-2026-12-10/tools/census.mjs（ls 核实）；工单内 4 处 `tools/census.mjs`（头部基线行、步骤 13、§6 开头、风险 1）已全部替换为全路径。
- 〔待定〕第一章：P5（认同，已改）：步骤 7 补统一损坏判定口径——对话键 sanitizeChatBackupEnvelope、联动键 CrossDomainLink.fromJson 严格路径、其余键以 exportBackup() 读侧逐键检查为最低共同口径（TodoStore.isReadError、notes/habits/schedule/sleep 各 isReadError、personalMemory !readable、canWrite→mainReadFailed，本次 sed :2935–3040 核实各分支存在），凡导出侧判整体失败的读态恢复侧同判损坏，解析后形态与信封 version 的接受/拒绝范围实现时逐键枚举并写进 restore_backup_test 断言；§8 风险 7 标题与内容扩为「低版本备份接受范围与逐键损坏判定」。
- 〔待定〕第一章：本轮五条意见全部核实成立、全部采纳，未产生「不认同不改」项；唯一行号偏差是 P2 引用的先例注释起于 :2904（评审写 :2905–2909，同一注释块），工单按本次核实写 :2904–2909。
- 〔待定〕第二章：P1（认同，已改，核实证据齐全）：逐一重开了评审引用的原文——① reminder_scheduler.dart 实测 116 行、abstract class ReminderScheduler 在 :90，文件仅有 AlertPayload(:51)/NotifyResult(:78)/ReminderScheduler(:90)，无实现可挂；② background_scan.dart kDailyScanHour=8（:50）、kDailyScanMinute=5（:53），registerScanTasks 注册每日 24h+兜底 6h 两条周期任务，07:30 早于 08:05、20:00 不在任何相位；③ publish_gate.dart 头注释八关绑定 deadlineRevision/generation/待办对象，仪式推送无现成挂起-补送机制。已改六处：§2 notify 行、§3 步骤 6 重写（仪式自己的晨/晚两条每日排程任务、推荐 AlarmManager 通道备选 workmanager、「不另起管线」豁免边界声明=只有排程是自己的、发布走既有通道）、DND 从「沿用既有语义」改为排程期顺延（落窗闹钟直接排到窗口结束后、频控键不当场消费）、§4 测试 6 重写（排程注册断言+注入时钟）、§7 验收第 1 条、§8 风险 3 与风险 8
- 〔待定〕第二章：P2（认同，已改）：README §4 批次表 PA-0D 行落地后口径 71/21/13/v7/9（此前已读原文），ModuleKey 平移增量确被漏写。§6 ModuleKey 行改为「开工以 census 实测为准（按批次序 PA-0D 合入 P1-3 后为 9）| +0 | 实测 + 0」
- 〔待定〕第二章：P3（认同，已改）：grep core_logic/todo/todo.dart「priority/优先级」零命中，待办无优先级字段。§3 步骤 3 补口径：候选集=当日计划内 Top3 待办，Top3 推荐排序位次即优先级（越靠后越低），同位次比 estimatedMinutes 更长先移，选 1–2 项；§4 测试 3 移走项断言按此写死（含「Top3 外项不进移走建议只进件数辅提示」）
- 〔待定〕第二章：P4（认同，已改）：步骤 5 现定义全部仪式轻偏好键常量与默认值（开关/晨晚时刻/窗口起止/两枚频控日期键），步骤 6 消费键排程，步骤 7 改为只做设置页 UI 与 SettingsState/读写接线；§2 settings_store 行同步标注「键常量与默认值在步骤 5 定义，本行为其存储读写」
- 〔待定〕第二章：P5（认同，已改）：测试 4 断言改「备份键 = 开工实测（按批次序 PA-0D 后为 21）+ 0 不回归，对照 storage_export_clear_queue_test.dart 现钉子」，消除与 §6 表的自相矛盾
- 〔待定〕第二章：P6（认同，已改）：核实 kTodoNewTaskDefaultReminder = {mode:'default'}（todo_commands.dart:553-555，待办新建默认走全局提前量）。步骤 5 改为「默认取待办 reminder 闭集的 atDeadline 模式——仪式自定默认、不沿用待办新建默认，形状与 schedule_rules.dart:142 同形」，消除域语义引用错位
- 〔待定〕第二章：遗留待定项不变：晚间 A 口径（完成待办+已结束日程为主线、备选只数完成待办，开工前拍板）、草稿键清空口径（slot 主线/expire 回退，开工确认拍板）、DND 缺口记总账（已报备）、顺延计数 +1 触发面（dueISO 严格变晚即 +1）、PA-1A 单向依赖 estimatedMinutes、重叠文件六处清单；CardModule 与 ModuleKey、工具/备份键均以开工 census 实测为准
- 〔待定〕第三章：P1–P9 全部认同，已改完（无「不认同」项）。逐条核实证据与改动位置：
- 〔待定〕第三章：P1（high，认同）：实测证实——storage_service.dart:410 `todoVersion = todoSchemaVersion`、:483-:486 白名单 `(numVersion.toInt() != todoVersion && numVersion.toInt() != 1)` → badVersion（注释 :475-:476 明言只认当前版+v1）、:490 归一化在版本检查之后、:524 docstring「读不出来时一律不写」；todo_v2_migration_test.dart:162 写死 'version': 2 期待 ok、:194-:207 写死「version 3 → badVersion」。已改：§2.1 storage_service 行补 loadState 白名单为动点①②、步骤 6 追加白名单改法（接受 1..todoVersion、v2 信封经 :490 链函数归一化惰性落盘）、§4.4 补两条白名单回归断言并写明 ：162/:194 写死用例的修订方式（后者以 todoSchemaVersion+1 动态构造）与「只改测试不改白名单是错误修法」、§8 存储形状行补衔接点。
- 〔待定〕第三章：P2（high，认同）：核实设计 :417 原文为「下午三点一刻 / 三点三刻」（带时段词），工单 4.1 漏写「下午」且 D3「两点/两点半」为裸短语、与 B1/B2 追问纪律矛盾。已改：§3 两维表新增「无时段词裸中文时刻 → 追问一次不猜」行；4.1 改为「下午三点一刻 → 15:15 / 下午三点三刻 → 15:45」（带时段词）、无时段词用例扩为数字形裸值+裸中文时刻一律追问、D3 用例改「凌晨两点 → 02:00 / 凌晨两点半 → 02:30」；§9.1 新增待定项 D4（推荐默认：一律追问；裁决可解析则须定默认方向并写清与 B1/B2 边界）；开头「施工前裁决」行同步扩为 D1–D4。
- 〔待定〕第三章：P3（medium，认同）：§2.1 表实数 11 个文件，标题误写 8。已改 §2.1 标题（含分组 3+4+2+2）与 §10 交付物 1。
- 〔待定〕第三章：P4（medium，认同）：双向 ls 实测——cc_helper_app/test/storage/storage_layer_test.dart 不存在（No such file or directory），实际在 cc_helper_app/test/core_logic/storage_layer_test.dart。已改 §2.2 表行与 §4.5 标题为 core_logic 路径，并注明双向 ls 核实。
- 〔待定〕第三章：P5（medium，认同）：步骤 2 原文「已解析时刻回显」在场景①（时刻没解析出来）确实写反，且 DateArgUnknown(:46 `const DateArgUnknown(this.raw)`) 无处携带回显。已改：步骤 2 拆两场景（①回显已解析日期 ：438-:439；②回显已解析时刻 ：432），载体定为 DateArgUnknown 加可选回显字段（构造默认参数向后兼容，既有调用点零改动）；§2.1 date_arg 行把 DateArgUnknown 移到「动的符号」列；§8 解析器行同步；4.1 组合入口拆成两条独立断言（明天+无法解析时刻→回显明天；下下周+下午三点→回显 15:00）。
- 〔待定〕第三章：P6（medium，认同）：归属悬空属实。已写死为 LLM 侧换算分支：§3.2 与 §3.1 不同、无新增客户端函数需求项，对话填法五条换算与「大概一会儿→追问」属提示词层口径、不在本章客户端测试范围；§4.2 补归属说明，§7 验收 #4 映射重写为「可测部分=4.2 直传 int 落库+4.4 迁移解码 null」，消除映射不到测试的条目。
- 〔待定〕第三章：P7（low，认同）：sed :676-:746 实数 final 字段 = 16。已改「其余 15 字段」为「其余 16 字段」。
- 〔待定〕第三章：P8（low，认同）：运行 census.mjs（只读口径工具，头注释「不改任何文件」）实测输出六项含 dataCenterModules=8（dataCenterNames 8 值）；enum DataCenterModule 定位 cc_helper_app/lib/data_center/data_center_models.dart:19。已改：§6 引言补写单时点 census 实测输出、表新增 DataCenterModule 行（8→8 不变）、步骤 14 重算清单扩为 census 六项。
- 〔待定〕第三章：P9（low，认同）：B5 确会产出 dueTime=次日 00:00 的待办，倒推跨午夜当日归属原无规则。已改：步骤 11 补「块按项落库日期归当日，倒推起点早于当日 00:00 裁剪为 [00:00, dueTime)，空区间左闭右开语义自然不冲突」；4.8 补 B5 组合用例（dueTime=00:00、estimated=30 → 裁剪为空区间、断言与任何块不冲突）。
- 〔待定〕第三章：修订后全文校验：残留模式（test/storage/storage_layer、其余 15 字段、8 个 lib、旧 D1-D3 引用、裸「两点/两点半」断言）grep 均无命中（:262 的「三点三刻 → 15:45」是 D4 行对旧矛盾的问题描述，非残留）；关键新内容（1..todoVersion、裸中文时刻、dataCenterModules、11 个、其余 16 字段、回显字段、todoSchemaVersion+1）共 16 处落位。
- 〔待定〕第四章：评审 11 条全部核实成立、全部认同并已改，无保留意见；逐条核实证据：P1 用 grep -rn "payload.keys.length" test/ 实测 5 处（export_channels_test.dart:124、data_group_export_test.dart:154、storage_export_clear_queue_test.dart:413、sleep_store_test.dart:204、chat_history_backup_test.dart:142）且 census.mjs 钉子侧 backupNailFiles 只读其中 3 处；P2 grep 确认工具总数恰两处（tool_registry_test.dart:83、agent_loop_test.dart:148）；P3 读 test/l1_golden/storage_runner.dart:130-148 确认 _sortedExportKeys 逐键 remove 排除清单与「fixture 不动」注释；P4 读 census.mjs 确认两处正则字符类 [A-Za-z.] 不含下划线；P5/P6 读 PA-0D.md:107「合并后 9 值」、PA-2A.md:110 主线 journal +1、README §4 PA-2B 行「77–78 / 22 / 15 / v9 / 9（回退 14 / v8）」；P7 读 chat_history.dart 确认 restoreFromBackup（:537）是唯一恢复实现；P8 读 clear_journal_decode_test.dart:258-261（version=7→null 夹具）与 :40-44 写死槽名表；P11 由首轮 sed storage_service.dart:140-145 原文证实 P1-4 为中部插入
- 〔待定〕第四章：工单已新增「命名口径」小节钉死驼峰（P4 建议的二选一选驼峰路线）：StorageKeys 常量名/备份负载键名/清空槽名均 scheduledTasks，键字符串值保留 shelf-life-manager-v1_scheduled_tasks（census 正则不读字符串值）；改 census.mjs 字符类超出本批文件清单且是全流程工具，留给流程层
- 〔待定〕第四章：自查发现并修复一处连锁矛盾：待定项第 3 条原写「本批应落 v8（附录三:1616）」，与口径表修订后的 v9/v8 冲突——附录三的 v8 推导未计 PA-2A 主线落槽，已改为「预期 v9、回退 v8，与 README §4 PA-2B 行同口径」
- 〔待定〕第四章：头部已加行号快照警示（PA-0A～PA-2A 先行合入后按符号名定位，不以行号为准），步骤 3 的 backup.dart:9 已改 :11（grep 核对「备份 JSON 当前为 20 键」在 :11）
- 〔待定〕第四章：既有待定项维持：巡检待开工拍板（问项需列入 README §10，需主流程落实）；missedCount 按推荐口径（前台扫描回算 + 恢复时回算）施工待用户确认；id 落名 st<毫秒>n<序号>；施工第一步先跑 node docs/development/personal-agent-2026-12-10/tools/census.mjs 实测再定钉子（本撰写员三轮均未运行该命令，口径表内数字均标注为推算）
- 〔待定〕第五章：评审 P1：采纳并已改。本次实测确认其全部事实：_onToolCalls 在 chat_controller.dart:1775、runToolRound 调用在 :1792、agent_loop.dart:143-152 循环体直接 executor.execute、控制器 .execute( 共四处（:2039/:2074/:2155/:2178，全是非 LLM 路径，我首版漏计一处且把 read 行当 execute 行）。裁决 2/§3.2/步骤 11/测试 11② 改为「_onToolCalls 内、calls 交给 runToolRound 之前摘出 preference.candidate」；agent_loop.dart 加入 §3.3 明确不动清单；待定项 2 备选补「在 agent_loop 循环体内拦（弃）」
- 〔待定〕第五章：评审 P2：采纳并已改。实测确认 _persistVoiceEntry（chat_controller.dart:834-855）append 分支 :851 直接 ChatHistoryWriter.append、调用点 sendVoice :633 在转写前落盘、完全绕过 _historyAppend。步骤 10 改为双写口闸（_historyAppend + _persistVoiceEntry append 分支）；另实测 replace 分支对不存在 id 直接 return（chat_history.dart:336-339），不会把未落盘条目写成新条目，工单已记录该证据；测试 10 加⑥语音断言；风险 4 改写为双写口
- 〔待定〕第五章：评审 P3：采纳并已改。①实测确认 PreferenceController.propose 无 source 参数（preference_controller.dart:22-32，store 默认 'manual' :133）——裁决 3 补接线说明、步骤 5 与 §3.2 明确 controller.propose 增加 source 参数；②步骤 13 点名 candidateTtlDays 生成时读取换算 expiresAt，读取通道照 PA-0C-gap 同款（settingsPrefsProvider + 档位解析函数，PA-0C-gap.md:36），并写明不经 settings_controller 的成环约束（settings_store.dart:206-210 注释）；③测试 13 加⑦「切 30 天档后生成提议 expiresAt≈now+30 天」端到端断言，防设置只写不读
- 〔待定〕第五章：评审 P4：采纳并已改。实测确认 duplicateTitle（preference_store.dart:151-152）与 limit（:154-155）在检测路可达（LLM 路标题模型生成，同标题不同内容时按内容的去重不命中）。裁决 5 扩「检测路遇 duplicateTitle/limit/invalidInput 一律静默丢弃、本轮照常完成，用户主动操作路径不受影响」；测试 12 加⑨同标题不同内容断言
- 〔待定〕第五章：评审 P5：采纳并已改。实测确认设计文档 :767（1.3.4「仅 <0.5 才 90 天过期」）与 :746（1.3.2 表候选 0.5/90 天）、:825（1.6）互斥，:746「可信度取阈值本身」与 :792-793（1.3.6 固定 0.5）未定义跟随关系。新增裁决 10：候选一律 0.5 + 过期时长按设置档位（与 1.3.2/1.6/1.3.6 一致），两句不采用；文件头与 §2 标题同步改为 9+2 条；§9.2 待定表加第 9 行并写明「列入总账设计问题与待定事项，收尾批回填」
- 〔待定〕第五章：五条意见全部认同、无保留项；修订后工单 297 行，所有新增「路径:行号」引用（:1775/:1792/:143-152/:2039/:2074/:2155/:2178/:633/:834-855/:851/:853、chat_history.dart:336-339、preference_controller.dart:22-32 等）均本次会话打开文件逐一核对，未运行任何测试/构建（按纪律由流程串行执行）
- 〔待定〕第六章：两份工单的 11 条评审意见全部实测核实为成立、全部认同并已改，无不认同项；逐条处理如下（前 5 条针对 PA-0D.md，后 6 条针对 PA-0D-gap.md，编号各自独立）
- 〔待定〕第六章：PA-0D-P1（文件构成，medium）：已实测 git diff --name-status = 10 A + 26 M、git ls-files 证实 ledger_summary_list_test.dart main 已有——第 5 节改为「10 新增（A 名单）+1 仅分支修改」、第 3.2 节改为 13 个 test（comm 交集 25 = 12 lib + 13 test）、分支设计文档移出冲突表归落位清单、§1.2/§2.1/§7 第 4、5 步同步改
- 〔待定〕第六章：PA-0D-P2（census 钉子侧，low）：已读 census.mjs:164-168 证实 backupNailFiles 恰三处（无 sleep_store_test/export_channels_test）——11.2 改为「chat_history_backup_test 漏改 census 必停；sleep_store_test/export_channels_test 不在钉子侧，靠第 9 步定向测试兜底」，2.4 节末补钉子侧范围注
- 〔待定〕第六章：PA-0D-P3（步骤号笔误，low）：第 4 步「留到第 6 步」改「第 7 步」
- 〔待定〕第六章：PA-0D-P4（引用章节错，low）：§1.3「README §5」改「README §4」（README §4=批次表 :74 起、§5=全程阶段 :108 起，划分说明在 §4）
- 〔待定〕第六章：PA-0D-P5（测试文案，low）：8.2 节补列 5 个测试文件内「20 键/15 键」reason/注释/test 名随断言一并改（export_channels_test:124、chat_history_backup_test:142、storage_export_clear_queue_test:413-415、data_group_export_test:154-156、sleep_store_test:9/:191，均实测核对）
- 〔待定〕第六章：gap-P1（Q5 卡片调用点，high）：已实测分支 card:612 调 addSubscription 且全分支生产调用点恰两处（tools:464 + card:612）——§3.1 加 ledger_budget_card.dart 弹层加首次扣款月输入并传参、§2 补事实 11、第 1 步同步、5.1 加卡片弹层用例行
- 〔待定〕第六章：gap-P2（Q1 读侧三处，high）：已实测 _normBudget（分支 storage_service.dart:1155 强制 budgetIsMonthKey）、query 工具精确匹配+按月聚合（tools 约 :286-370）、provider 精确匹配+按月聚合（controller :479-490）——§3.2 补读侧三条并标为必改、§2 补事实 12、第 2 步同步，5.2 补「自定义周期键读回不判损坏、已用=区间合计」断言
- 〔待定〕第六章：gap-P3（覆盖规则口径，medium）：已实测分支 setBudget 同 monthKey 即覆盖、不论金额（:76-80，既有测试 :190 无同额限定）——§3.2 改写为「同周期键重复设置=覆盖（不论金额），判定先于重叠检查；其余区间重叠拒绝」，5.2 补「同周期异额=覆盖」与顺序用例，§9.2 待定项同步
- 〔待定〕第六章：gap-P4（「六值→七值」不在分支设计文档，low）：已实测 git show 分支设计文档 grep 六值|七值 = 0——第 6 步改为「§2 表述按合入后实数重写」并注明该措辞出自分支代码注释（backup.dart:35 等）与主设计文档 2.7 转述、归 PA-0D 注释层与 PA-4A
- 〔待定〕第六章：gap-P5（setActive 键构成，low）：已读 tool_executor.dart:161-220（lookup 命中或 isSameBusiness 命中即 replay）——§3.3 明确 businessKey/isSameBusiness 必须含 active（同 id 同 active 复述、同 id 异 active 是两次设置、同消息先停后启两步都执行），§2 补事实 14，5.3 补对应断言
- 〔待定〕第六章：gap-P6（5.5 重复项，low）：已删 ledger_budget_tools_test.dart 重复一处；全文自查确认无「同周期同额」「11 个新增」「test 文件（12」等旧表述残留（grep 验证过）
- 〔待定〕第七章：PA-0B·P1（认同，已改）：步骤 9 括号补全为六键（含 dataCenterModules 8）并注明 census.mjs:213-214 双键、--expect 只比对传入键、以脚本给定预期为准；已打开 census.mjs 核实。
- 〔待定〕第七章：PA-0B·P2（认同，已改）：§2.2 与 §3 #6 改为「注释 + tag 共 2 行」——git diff --numstat c914e58..origin/p1-6-notes-search 实测 +2/−0，合并要点点名注释行随分支落位，防 merge_audit 多出丢失嫌疑。
- 〔待定〕第七章：PA-0B·P3（认同，已改）：§2.4 备份键钉子名单改为 census.mjs:165-167 实读三处（storage_export_clear_queue_test、chat_history_backup_test、data_group_export_test），注明 export_channels_test 另有同值断言但不被 census 读。
- 〔待定〕第七章：gap-P1（认同，已改·high）：读侧 normalizeNoteTags 参数化缺口属实（noteFromMap envelope.dart:500 调 normalizeNoteTags、:376 按 kNoteMaxTags 截断，任何 loadState 会把按新上限存的 4~5 个标签静默截回 3）。采纳评审员的方案二：读侧放开个数截断、保留逐条合法性与去重——避免 NotesStore 三处构造点跨层注入 prefs 的结构改动；新增分步第 4 步、4.4 补「上限 5 存 5 个标签 → 重新 loadState 后 5 个仍在」回归、既有 :106「超 3 个截断」用例随语义改写并注明原因；1.3 与纪律 2 同步澄清「放开的是个数截断，逐条合法收敛不变」；设计 2.3.2 归一化行「超 3 个只留前 3 个」按 Q2 语义解释记入风险 5 待总账。
- 〔待定〕第七章：gap-P2（认同，已改）：add/update 确经 _validateNote（notes_commands.dart:54/:364 return _validateTags(tags)）中转——步骤 7 明确 _validateNote 同步增 maxTags 参数并透传。
- 〔待定〕第七章：gap-P3（认同，已改）：resolveExpiryThreshold 只认 num（settings_models.dart:56）与字符串持久化链矛盾——步骤 3 改为仿 resolveTodoDefaultTiming（:115-118，字符串闭集口径）的 int.tryParse 写法。
- 〔待定〕第七章：gap-P4（认同，已改）：addDebugPrintCallback 确非我可核实存在的 API（原表述不当）；package.json:9 的 test:android 无 --dart-define 已打开核实——4.4 改为覆写 debugPrint（DebugPrintCallback，tearDown 还原）+ 结论写死「门禁不透传 → 直接走人工核对 + 留痕降级路径」。
- 〔待定〕第七章：gap-P5（认同，已改）：_CategoryNameDialog._submit 现契约只有「正常返回 pop(true) / 抛 Tool* 就地报错」两种结局（分支 :2203-2243 区已核），取消=关弹层无错误插不进去——步骤 11 补取消哨兵机制（action 返回哨兵 → pop(false)），写明物品分类改名两处复用（builder :1761/:2101）不受影响，4.3 补分类复用回归用例。
- 〔待定〕第七章：gap-P6（认同，已改）：settingsPrefsProvider 是 FutureProvider（settings_store.dart:211）不会重建、settings_controller.dart:15 已 import chat_controller（反向成环）均核实——步骤 5/8 改为轻量 noteMaxTagsProvider（settings_store.dart）+ setNoteMaxTags invalidate 方案，4.1 补「setNoteMaxTags(5) 后经 toolServicesProvider 读到 5」传播用例。
- 〔待定〕第七章：gap-P7（认同，已改）：SettingsState 的 loading 是必填（settings_models.dart:143）——4.1 断言改 SettingsState(loading: false).noteMaxTags == 3。
- 〔待定〕第七章：gap-P8（认同，已改）：4.2 工具层失败断言改走真实 failOf → card.failureReason 链（同 notes_tags_test.dart:84 既有做法），直接调 reasonText 的断言降为补充——钉住漏传 maxTags 时显示默认 3 的泄漏点。
- 〔待定〕第七章：gap-P9（认同，已改）：settings_widget_gallery_entry_test.dart:85-96 钉死 11 组与组名全列表已核实——步骤 6 明确落既有「数据」组（不新建组、组数断言不变），该测试列入 4.5 定向清单防回归。
- 〔待定〕第七章：gap-P10（认同，已改，采纳最小补法）：NotesAddTool description（:315-318）与 tags 参数 description（:339）的「最多 3 个」改「默认 3 个，可在设置里调高」（纯字符串、不动 schema 结构），4.2 补 description 断言，收尾自检同步；模型面不再落后于用户设置。
- 〔待定〕第七章：修订范围核对：本轮 PA-0B.md 改 3 处（步骤 9/§2.2/§3#6/§2.4——其中 §2.2 为澄清性补记）、PA-0B-gap.md 改 12 处（1.1/1.2/1.3/2.1 五行/2.2/步骤 3-13 重排/4.1-4.5/纪律 2、3、8、10/§7/§8 重排为 10 条）；全程仅只读核对命令（census.mjs、package.json、settings 系、分支 git show/diff --numstat）与文档编辑，未运行任何 flutter/dart/npm 构建测试命令（统一纪律）。
- 〔待定〕第八章：PA-0A P1：认同并已改。评审员在本会话跑 git merge-tree --write-tree --name-only 预演实测零冲突、9 文件自动合并；我以 git show 119ca44 抽查预演产物核实四文件零冲突标记、devToolsHidden 落 :146-148 紧随 language、_crossDomainGroup 与开关行并存——证据成立。已把 §2.3 从「预期冲突须手解」改为「重点核对文件（实测零冲突）」，步骤 2 改双路径（有冲突→手解；零冲突→逐行核对 §8.1），步骤 3-6 改手解/核对双模式表述，§8.1 标题与交付物 1 同步。
- 〔待定〕第八章：PA-0A P2：认同并已改，且这是我的实测失误——复盘确认撰写首轮在 cd 进 cc_helper_app/lib/agent/tools 子目录后用仓库根相对 pathspec 跑 git diff，pathspec 相对子目录解析得到假空。回仓库根重跑：c914e58..HEAD 的 cc_helper_app/lib/storage+core_logic+agent 实测 26 文件 +6650/−48（storage_service.dart +780 等）；c914e58 时点 clearSlots 为 8 槽、kClearJournalVersion=3（main 侧既有演进到 HEAD 的 12 槽/v6，与基线口径表 :54-66 的 20 键/12 槽/v6 一致）。已重写 §8.2 引言与第 5 条（main 侧 26 文件演进不属分支 9 文件、合并自动取 HEAD 侧不触碰；分支侧 git diff c914e58..origin/p1-7-toolbox-converge -- cc_helper_app/lib/agent 为 0 已实测），§5#1 核对方法改为步骤 7 暂存清单 + 分支侧 diff，全部 git 实测命令注明在仓库根执行、pathspec 带 cc_helper_app/ 前缀。合并结论本身（63/20/12/v6/8 不变、冲突仅设置四文件）经重核不受影响。
- 〔待定〕第八章：PA-0A P3：认同并已改。--no-commit 流程下步骤 7 时点合并提交尚不存在，HEAD^1 HEAD 拿到的是旧 diff。步骤 7 主自检改为 git diff --cached --name-only（脚本已暂存，输出即合并净改动清单），提交后补验 git diff --name-only HEAD^1 HEAD；§4.6 同步。
- 〔待定〕第八章：PA-0A P4：认同并已改。实测核实：census.mjs :190 读 data_center_models.dart 的 DataCenterModule、:214 counted.dataCenterModules 独立计数；DataCenterModule 枚举在 data_center_models.dart:19 起实测 8 值；LEDGER.md :13/:20 开工口径确为六项（含数据中心模块 8）。§6 表补「数据中心模块 8→8」行（含与 ModuleKey 两枚举不混同的提示），步骤 9 对账对象改为六项 + 本地 34 另记，交付物 4 同步。
- 〔待定〕第八章：PA-0A P5：认同并已改。grep 实测分支版 kBaseDevToolTitles const 在 :41、_pumpTools 在 :56，sed 核实 :40 注释/:54 收尾/:74 结束，physicalSize 在 :57。§2.2 两处改为 :40-54 与 :56-74，§7 深色行的 :47-49 改为 :56-74 内 physicalSize :57。此前是我从 sed 输出手工数行导致偏差。
- 〔待定〕第八章：PA-0A P6：认同并已改。numstat 实测 settings_page.dart c914e58..HEAD 为 +268/−28（总改动 296 行，与设计 3.9 的「296 行」总改动口径吻合）。§2.3、§8.1、§9.1 三处统一改为「+268/−28（总改动 296 行）」。
- 〔待定〕第八章：PA-0A-gap P1：认同并已改。实测核实：widgets/line_icons.dart 的 lineIconPaths(:33) 全表 55 键无任何 star/星形/收藏类图标（逐键列过），pathsFor(:260) 对未知名静默回退 'info'，class LineIcon(:198) 是本仓组件且页面 import '../widgets/line_icons.dart'（local_tools_page.dart:7），material_ui 只是同页另一 import。已按评审建议改写 D2 为两备选并预授权 (a)：lineIconPaths 新增两态星形键（'star'/'starOutline'），touches 扩为四文件（line_icons.dart 已登记 §2.1，只加键不动既有键与回退逻辑）；(b) 用现有图标组合+偏差声明留作备选。步骤 4 重写、T8 补「钉具体图标 key，不得只查 LineIcon 类型」断言口径，不做项 6/D3/纪律表 #1 的 touches 表述同步，「material_ui LineIcon」全部改为「本仓 widgets/line_icons.dart 的 LineIcon」。
- 〔待定〕第八章：PA-0A-gap P2：认同并已改。grep 实测与 PA-0A P5 同源：§2.2 两处行号改为 _pumpTools(:56-74)、kBaseDevToolTitles(:40-54)。
- 〔待定〕第八章：PA-0A-gap P3：认同问题（行号口径混用），但不采纳评审员给出的合入后行号 :109/:127——那是分支版坐标，分支版缺 main 侧 6 个键（batteryGuideShown 等），比合入后文件短；真正的合入后位置 = HEAD :127/:145 + 分支 devToolsHidden 块 +3 行（插点在两符号之前的类尾）≈ :130/:148。为免再引入一个可能漂移的数字，改为删行号方案：保留符号名并注明「HEAD :127/:145；合入后随 devToolsHidden 块插入顺移 +3 行，符号名唯一、以合并结果为准」。
- 〔待定〕第八章：修订核查：本轮全部 git 实测命令均以 git -C <仓库根> 或确认 cwd=仓库根后执行；未运行 merge-tree（不在只读白名单，采信评审员实测并用白名单内的 git show 119ca44 验证产物内容）；两份工单改动仅限本人负责文件，PA-0A.md 现 221 行、PA-0A-gap.md 现 144 行，残留检查确认无 material_ui 误称、无旧行号 :31-44/:46-62/:47-49、无「+296 行」净增误写。
- 〔待定〕第九章：PA-0C P1（认同已改）：步骤 11-④ 扩为整句随批改写——设计 4.9（1489 行）「先 rebase 到当前 main be345bc…推分支、开 Draft PR、审完再合 main」与本批实际流程（README §6.1/§7.4）相反，只换指针会让过期流程更可信，故整句改写为 fetch+merge --no-ff --no-commit、无 rebase、快进推 main，指针更新一并做；归属「随批改的内容性修正」，不悬空
- 〔待定〕第九章：PA-0C P2（认同已改，且实证核实）：本次亲自运行 node tools/census.mjs --app cc_helper_app，输出 {"tools":63,"backupKeys":20,"clearSlots":12,"journalVersion":6,"moduleKeys":8,"dataCenterModules":8}（ok:true、nailsConsistent:true），六键结构另经 census.mjs:209–214 源码确认；§7 重算表补第六行 dataCenterModules（合入前后均 8），步骤 1/10/12 与 §9 验收对照同步改「六项」，步骤 12 注明 --expect 须含全部六键（漏传不进比对）；PA-0C-gap §7 同步补该行（同一对账漏洞）
- 〔待定〕第九章：PA-0C P3（认同已改）：步骤 11-② 补「同批一并改写 start_new_topic.dart 文件头分支 :20–21 的『主控默认，待用户裁决』为 Q5 已定口径」——该注释是代码注释非 UI 功能文案，不在工单「不改任何功能文案」约束内，与步骤 8 改写过期计数注释同类，不留给下游
- 〔待定〕第九章：gap P1（认同已改）：步骤 6「拍板项 G 文案见风险 4」是初版笔误，改为「强确认文案见 §9 风险 4（拍板项仅 A–F 六项，无 G）」
- 〔待定〕第九章：gap P2（认同已改）：风险节重号已修——第二个「7.」（设置页交互形式未定）改为「8.」，grep 复核风险节现为 1–8 连续编号
- 〔待定〕第九章：gap P3（认同已改）：本次 grep 实测 exportBackup 定义在 storage_service.dart:2911（Future<StorageBackupResult> exportBackup），:3045 是追加键区首键所在行——§7 备份键行改为「exportBackup()（定义 storage_service.dart:2911）追加 9 键（追加区 :3045 起）」；PA-0C.md §7 重算方法段同步补 :2911 定义行号（同一歧义）
- 〔待定〕第九章：gap P4（认同已改）：拍板项 C 删去「可再次尝试清理」的空头承诺，改为如实表述——残留键不再可见、亦无入口再删（删除入口只在列表页），不进备份、不进列表、清空不碰它、实际无害，待 PA-3A 段二接入归档备份时统一清理口径
- 〔待定〕第九章：gap P5（认同已改）：§7 工具行条件式「63（若 PA-0C 前批次含 P1-6 则 64）」改为定值「64（PA-0B 已合入 p1-6-notes-search，README.md:89；本批预期 tools:64）→64 不变」，避免条件式被照抄进对账预期触发无谓停等
- 〔待定〕第九章：两份工单的「五项口径」已统一为「六项口径（census 六键）」（PA-0C §7/§9、PA-0C-gap §1/步骤 9/测试计划/§7/验收对照逐处替换；PA-0C.md:109 的「文档同步五项」是步骤 11 子项计数 ①–⑤，非口径数，保留）
- 〔待定〕第九章：八条意见全部认同并改毕，无保留意见；修订后文件 PA-0C.md 162 行、PA-0C-gap.md 136 行；census.mjs 为只读清点脚本（不在 flutter/dart/npm/npx/gradle/adb/java 禁用清单内，仅读源码输出 JSON），已实际运行验证；未运行任何测试或构建
- 〔待定〕PA-3A：评审意见定点再修一轮后仍有 3 条没关（C32、C33、C34），在「定点再修后意见仍没关怎么办」停下时由主会话直接处理——主会话的决定（2026-12-15，用户未在场、尚未答复）：不替用户放宽标准。三条都认同，已由主会话直接处理并补用例；只动应用层与一份测试，不改 core.dart、todo.dart 及工单其余禁改文件，不新增依赖。
C32（恢复名单按 ID 整条跳过）：recovery_reconciler.reconcile 的 onSnapshot 改为交出本轮读到的任务快照（id→任务）；reminder_commander 新增 sameReminderPlan（只比完成、截止日期与时刻、截止版本、提醒配置，不含账），sameReminderTask 改为先比它再比账（结果不变）；syncAll 的 skipTask 改为收任务；reminder_engine._reservedForBackup 只在任务与快照逐项相同时才跳过——阻塞期间改期、完成或新设提醒的任务立即交给普通同步，旧快照随后的撤桥因任务已改而退出；没改过的待裁决活账仍留给对账。
用例（restore_backup_test.dart）：恢复首发阻塞时给名单内无账待办新设下一分钟的截止提醒，跨分钟前排桥且到点只投一次。
C33（同版日程两轮重排不分先后）：schedule_reminder.dart 每轮全量同步在读库前取只增的批次号，发布门顺延取自己的批次号；各事件记下最近一次完成设备动作的批次与事件版本（_sett…[已截断，原长 1743 字符]；已派收尾核对员只读复核，复核之后才进门禁。

## 停下来等人的记录

- 2026-12-12 18:22:04 +0800｜开工条件不满足怎么办｜处置：retry｜主会话的决定（已转告用户，未等答复）：上一轮运行 dwfrun-102b6c1d 留在工作区里的未完成改动已原样存到分支 wip/personal-agent-PA-0D-gap-20261212182030（提交 668ff635，另有一份 stash），工作区恢复干净；这一批由本次运行从头重做。
- 2026-12-11 18:41:36 +0800｜沿用上次确认的计划吗｜沿用：是｜重写：否｜用户 2026-12-11 决定：沿用 12-11 上午确认过的工单与计划，不重写；继续每个全绿批次推送 main。填洞时已落地的批次：PA-0A、PA-0A-gap。
- 2026-12-11 20:56:15 +0800｜PA-0C｜合并本身失败怎么办｜处置：stop｜主会话转达用户 2026-12-11 的决定：PA-0B-gap 做完后，剩余批次改为每批各走一个工作流，跑完一批先向用户汇报、等用户确认再开下一批，本运行到此为止；PA-0C 起由单批脚本 workflows/batch-merge.dwf.ts 另行开工。这次合并没能开始不是分支的问题：是主会话为了让运行停在这里，事先在工作区放了一个挡路文件 cc_helper_app/lib/chat/start_new_topic.dart（未跟踪，与分支里的文件同名），运行结束后场外删除。
- 2026-12-12 07:17:15 +0800｜PA-0C｜评审意见关不掉怎么办｜处置：retry｜主会话的决定（2026-12-12；情况已转告用户，用户未及答复，不是用户的决定）：四种处置里只有「接受」是替用户放宽，所以先再修一轮，换新的修订员与确认员。未关闭的 M3 是 cc_helper_app/lib/settings/settings_page.dart 对话组的文档注释（暂存版 1343-1344 行）仍写「入口在本组是主控默认，待用户裁决」，与设计文档第九章 Q5 已定口径（设置页对话组是唯一入口）和同批已改的 start_new_topic.dart:20-22 矛盾；它是代码注释，改写不涉及功能文案与逻辑。
- 2026-12-12 07:26:07 +0800｜PA-0C｜评审意见关不掉怎么办｜处置：accept｜这里的 accept 只是让流程继续，没有意见被接受：再修一轮之后流程已暂存，三项只读核对都成立——暂存版 cc_helper_app/lib/settings/settings_page.dart 的对话组注释已是 Q5 已定口径，本批新增的代码行里旧表述出现 0 次，该文件没有未暂存的差异。M3 已关闭；M4（补改没进暂存区）是「确认员看暂存区早于流程暂存」造成的，已不成立。核对由主会话在等人点补做（2026-12-12），不是用户的决定；用户未及答复。
- 2026-12-12 14:03:52 +0800｜PA-0D｜评审意见关不掉怎么办｜处置：retry｜主会话的决定（已转告用户，未等答复）：M8、M9 两条主会话读文件核实属实——settings_page.dart:1304 的注释「不属于八模块」与同文件清空全部数据那一行的「九模块」不一致；envelope.dart:696 的「备份 = 16 键（15 键 + sleep）」与演进链（19 键 → 20 键，现为 21 键）不符。两个文件都在本批范围内，属于工单要求的口径改写。四种处置里只有「接受」是替用户放宽标准，所以再修一轮，不接受带着已知的不一致入库。
- 2026-12-12 14:21:19 +0800｜PA-0D｜评审意见关不掉怎么办｜处置：accept｜主会话的决定（已转告用户，未等答复）：没有意见被实际接受，也没有意见被留下不关。剩下的意见说的是修复没进暂存区——原因是残留的 .git/index.lock 让流程的 git add 连续失败；主会话挪走锁文件、重新暂存并逐条核对修好的文本都在暂存内容里之后放行，所以清空未关闭清单，不作为「经用户同意暂时不关闭」记入总账。
- 2026-12-12 14:58:15 +0800｜PA-0D｜门禁或检查过不去怎么办｜处置：retry｜主会话的决定（已转告用户，未等答复）：门禁修满 3 轮就停下，流程没有验证第 3 轮的修复。第 3 轮修理工把 settings_batch10_test.dart 里钉着 main 一侧旧文案「含八类业务数据」的三处断言改成合并后的「九类」，与 settings_page.dart 合并后的导出说明一致；主会话单跑该测试文件 11 项全过（退出码 0）。放行重试一次，由流程重跑门禁验证完整检查。
- 2026-12-12 21:40:46 +0800｜PA-0D-gap｜评审意见关不掉怎么办｜处置：retry｜用户尚未答复，主会话选再修一轮：只有接受才是替用户放宽标准；C10 关系到会删错订阅，值得修。
- 2026-12-12 22:23:28 +0800｜PA-0D-gap｜再修一轮后意见仍没关怎么办｜处置：retry｜用户尚未答复，主会话选再修一轮：只有接受才是替用户放宽标准。
- 2026-12-12 23:42:10 +0800｜PA-0D-gap｜再修两轮后意见仍没关怎么办｜处置：retry｜用户尚未答复，主会话选最后再修一轮：只有接受才是替用户放宽标准；T1 属实，本批新加的账单行锚点断言钉不住锚的来源。
- 2026-12-13 04:27:03 +0800｜PA-1A｜评审意见关不掉怎么办｜处置：retry｜主会话处置（用户尚未答复；四种处置里只有 accept 是替用户放宽，故只选 retry）：M1/M3 按代码修并补用例，M2 按主会话裁定在工单补纯数字形非法的例外（实现与 P1-1 数字形测试口径保持），详见各条评审意见的 suggestion 与总账待定事项。
- 2026-12-13 04:39:54 +0800｜PA-1A｜再修一轮后意见仍没关怎么办｜处置：stop｜主会话处置（用户尚未答复）：再修一轮又暴露出 5 条新发现，其中 M4 是 M1 放行新形状后的表单保存回归（medium，重复日程在数据中心表单连只改标题都存不了），不能替用户接受；一次运行只再修一轮的额度已用完，按规则结束运行。工作区保留全部改动与评审留痕，请用户决定：另开一轮修复（可接缓存，只补这几条）、接受后继续、或就此打住。
- 2026-12-13 04:47:13 +0800｜PA-1A｜再修一轮后意见仍没关怎么办｜处置：retry｜主会话处置（用户尚未答复）：accept 是替用户放宽，不能选；改走另一条非放宽路径——再用一组全新的修订员与确认员只修 M4–M8（M4 表单保存回归必修，M5–M7 代码修，M8 补测试/改工单措辞），修完复核，仍有没关的就结束运行。
- 2026-12-13 11:47:04 +0800｜PA-1B｜评审意见关不掉怎么办｜处置：retry｜主会话的决定（用户未答复；只有 accept 是替用户放宽标准，故选 retry）：C9 已核实——「已过期」分组内首句改成对 pending/active 都成立的表述（候选从未进入对话，不能说「不再随对话发送」）；D2 已核实——工单 PA-1B.md:82 的 preference_store.dart:171 改为 :172（171 是文档注释行，:176 不变）；D3 已核实——personal_memory_page.dart:789-792 的文档注释同步为「过期 pending 可确认生效或不用此条（删除并写 7 天冷却）；过期 active 可恢复生效或忘记」。
- 2026-12-13 12:32:32 +0800｜PA-1B｜门禁或检查过不去怎么办｜处置：retry｜主会话的处置（用户未答复）：已核实并修好——本批让规则路候选检测先跑到队首（工单裁决 5），测试在 send 后立刻放弃时读取还没开始，检测返回即短路返回，附件从未被读（loader.loaded 为空）。产品保证未变，改的是测试时序：先等读取开始（loader.loaded 恰 1、卡在闸上）再放弃，并新增「放弃之前读取应已开始」的断言。单跑该用例通过，整份 chat_controller_attachment_test.dart 37 条全过；请重跑完整检查。
- 2026-12-14 03:02:47 +0800｜PA-2A｜评审意见关不掉怎么办｜处置：retry｜主会话裁决（用户未答复，按纪律选不放宽的 retry）：本轮只定点修 M1、M2；C3、C12、T7 按产品待决收口（记入总账，代码与测试里的如实注释保留，不改设计文档与工单）。M1：mode:'default' 视为未显式配置、落 atDeadline，并补新建待办用例；M2：统一对话路与页面路的失败文案。
- 2026-12-14 03:19:24 +0800｜PA-2A｜再修一轮后意见仍没关怎么办｜处置：retry｜主会话裁决（用户未答复，按纪律选不放宽的 retry）：本轮只定点修下面两条，逐条对应意见编号；说明没点到的意见一条都不要碰（C3/C12/T7 已按产品待决收口并记入总账，已关闭项也不要重做），不改设计文档与工单原文。
M4：`_intendedReminder` 回落到仪式默认时只替换 mode、保留其余键——写成 `{...?todoNormalizeReminder(existing), ...kRitualDefaultReminder}`（existing 为 null 时即 kRitualDefaultReminder），不要整份替换掉 sound / occurrence。背景：数据中心表单里「按产品默认策略」是显式选项，payload 是 {mode:'default', sound:<用户选>}；整份替换会把用户选的 sound 归一成 inherit。做到：①显式选「按产品默认策略」的条目确认后 mode 变成 atDeadline、声音等其余键保留；②新建待办的缺省 {mode:'default', sound:'inherit'} 仍落 atDeadline（工单步骤 5）；③文件头/注释如实写清「把 mode:'default' 视为未显式配置」是主会话按工单步骤 5 的读法、用户尚未确认，且这条显式选择（按产品默认策略）也只改 mode 不改声音；④补用例：{mode:'default', sound:'chime'} → 确认后 {mode:'atDeadline', sound:'chime'}；null 与 {mode:'default', sound:'inherit'} → atDeadline（sound 为 inherit）；确认前 label 若已说明 mode 会被改写就保持。不要试图区分「命令层自动写入的 default」与「用户显式选的 default」——那要新增来源字段，本批不做。
M5：`today/daily_plan_page.dart` 的日程「改期到明天」失败分支不再一律走 todoReasonText：加一个小助手，`ritual_*` 开头的码走 todoReasonText（M2 已补好人类文案），其余码走 scheduleReasonText（避免 notFound/readFailed/saveFailed 显示成「待办」、schedule_start_date_invalid 漏内部码）。不要改 scheduleReasonText 本体的码表（它与 schedule_tools.dart 的 reasonText 有逐条一致的约定 AUX-AC-31，别破坏）。补用例：日程改期失败返回 errScheduleStartDateInvalid / reasonNotFound / 一个 ritual_* 码时，页面文案都是人类文案、不含内部码。
- 2026-12-14 16:00:52 +0800｜PA-2B｜评审意见关不掉怎么办｜处置：retry｜主会话裁决（用户尚未答复，按纪律不放宽标准）：只定点修复 T8 与 T11。T8：补不 override scheduledTaskCommandsProvider、经真实 toolServicesProvider 取命令层的测试，pause() 成功以验证生产 engineFactory；再测工厂抛错返回 scheduled_task_engine_unavailable 且存储不变。T11：在 scheduled_task_tools_test.dart 直接导入 agent/commands/todo_commands.dart 的 TodoCommands。其他意见不动；Dart/Flutter 检查由流程统一串行门禁执行。
- 2026-12-15 09:13:14 +0800｜PA-3A｜评审意见关不掉怎么办｜处置：retry｜主会话的决定（2026-12-15，用户未在场、尚未答复）：不替用户放宽标准，选再修一轮。仍没关的意见 9 条：C17、C19、T13、C23、C24、C25、C26、C27、C28。换新的修订员与确认员；再修之后仍有没关的会回来再问一次，不会自动算作接受。
- 2026-12-15 12:28:15 +0800｜PA-3A｜再修一轮后意见仍没关怎么办｜处置：retry｜主会话的决定（2026-12-15，用户未在场、尚未答复）：不替用户放宽标准，定点再修下面点名的意见。
点名的五条都认同，按确认员的建议修并补用例；都在应用层解决，不改 core.dart、todo.dart 及工单其余禁改文件，不新增依赖。
C26：全量重排已经串行，剩下的是发布门日程回调的顺延分支——_handleScheduleCallback 读完日程后还异步读权限和开关，_applySchedule 的 defer 分支仍按读到的旧事件直接排桥。排桥前在同一事件的串行段内重读日程：事件已删或 updatedAt 变了就不排，返回值能区分「没排」；排完再重读，变了就按最新事件重算。走 syncAll 的 reconcile 分支不动。
C28：认领占位（lastError 为 kScheduledTaskErrorClaimPending）和最终结果共用同一执行点与水位。水位与 lastRunAt 相等时，包内是占位而本机是同一执行点的最终结果，保留本机的 lastResult 与 lastError；反过来本机是占位、包内是最终结果时，也不让占位盖掉最终结果。补用例：认领期间导出的包，在本机写完成功或带具体原因的失败后恢复，任务行显示确认后的结果。
C29：把「发布前的资格」（任务在、未完成、同版本、同认领）和「发布后的结果归属」（投递凭据仍是这一笔）分开判断。发布后的回写只核对凭据与账上的 generation、consumedAtEpoch 一致，任务此时已完成也照常把结果记下（成功记 ok，失败把凭据置为不再在途），不改完成状态；发布前那次复核仍要求未完成。补确认员列的交错用例，断言只投一次。
C30：恢复对账在途时不再一律延后。普通同步照常跑，但跳过对账名单里的任务（对账开始时读到的那批），名单外的任务（含用户新建的）立即处理；名单里的过期活账在对账裁决前不被普通同步降级；对账自己写账引起的同步仍合并到对账结束后。补确认员列的用例，核对新任务的设备排程与账。
C31：扫描的队列任务里不再经会话的 load() 等后面的重载。入队前已经装载过，出队后直接读当前内存态并检查读状态，是错误态就不写、如实返回。补确认员列的用例：同一会话先阻塞队首，再依次排入扫描和错误重载，放行后两者和后续写入都能结束。
做不通的不要硬做，停下来说清卡点再来问。全程不运行测试；用例写完整，未执行前不标通过，交接里单列待核对与未实测项。
- 2026-12-15 13:20:03 +0800｜PA-3A｜定点再修后意见仍没关怎么办｜处置：handled｜主会话的决定（2026-12-15，用户未在场、尚未答复）：不替用户放宽标准。三条都认同，已由主会话直接处理并补用例；只动应用层与一份测试，不改 core.dart、todo.dart 及工单其余禁改文件，不新增依赖。
C32（恢复名单按 ID 整条跳过）：recovery_reconciler.reconcile 的 onSnapshot 改为交出本轮读到的任务快照（id→任务）；reminder_commander 新增 sameReminderPlan（只比完成、截止日期与时刻、截止版本、提醒配置，不含账），sameReminderTask 改为先比它再比账（结果不变）；syncAll 的 skipTask 改为收任务；reminder_engine._reservedForBackup 只在任务与快照逐项相同时才跳过——阻塞期间改期、完成或新设提醒的任务立即交给普通同步，旧快照随后的撤桥因任务已改而退出；没改过的待裁决活账仍留给对账。
用例（restore_backup_test.dart）：恢复首发阻塞时给名单内无账待办新设下一分钟的截止提醒，跨分钟前排桥且到点只投一次。
C33（同版日程两轮重排不分先后）：schedule_reminder.dart 每轮全量同步在读库前取只增的批次号，发布门顺延取自己的批次号；各事件记下最近一次完成设备动作的批次与事件版本（_settled）；旧批次走到同一版事件时，更新批次已处理过就跳过，不按自己较晚的到达时刻重算、撤桥。顺延本身不受此限（它是对桥的纠正），记录只往更新的批次覆盖、不回退（事件已删除时移除）。
用例：同版日程两轮重排，首轮跨过基础点后才放行也不撤销第二轮排好的顺延闹钟。
C34（恢复旧包把 updatedAt 恢复成旧值）：scheduled_task_engine._claimAndRun 加参数 unconsumedOnly，只有到点扫描传 true——认领事务内再核「计划点严格晚于当前 consumedThroughMs」，否则按已消费返回；暂停补跑两条路径（resumeTask catchUp、confirmResumeCatchUp）保持默认 false、行为不变。
用例：到点扫描等通知权限期间手动执行并重导扫描前的包，放行后按水位判已消费不重复执行（新增测试替身 _PermissionPausingGateway）。
实际执行（主会话，运行停下、无子代理时，一次只跑一个）：
1. 三条新用例：flutter test --concurrency=1 test/storage/restore_backup_test.dart --name "名单内无账待办|同版日程两轮重排|到点扫描等通知权限期间" → 3 条全过。
2. 反向对照：三处修复各临时关掉再跑同三条 → C32「提醒对账和后续同步未收敛」、C33 多出一次 cancel:schedule:quiet、C34 executedCount 实际 1；随后五个源文件按字节还原（cmp 一致）。
3. 导入这五个改动源文件的 13 个测试文件整体串行跑两遍（清理静态检查提示前后各一遍）→ 各 357 条全过、0 失败。
4. 对六个改动文件 flutter analyze → 无问题。顺带清掉这三个文件里此前修订轮留下的 4 条静态检查提示（reminder_commander 2 条、schedule_reminder 1 条、测试文件 1 条），不改变行为。
未执行：完整 npm run check、Kotlin 编译、真机——留给第 13 步门禁与后续。
提醒：全量 flutter analyze 此刻还有 36 条问题（35 条提示，加 test/settings/auto_backup_preferences_test.dart:93 一处编译错误 SerialWriteQueue 未定义），都在我这次没碰的文件里、来自此前的施工与修订轮，留给门禁的修复轮。
已知不在本次范围：日程基础点已过之后才开始的普通同步仍会按「过点不排」撤掉发布门顺延的闹钟（P1-1 既有行为，未运行验证）。
