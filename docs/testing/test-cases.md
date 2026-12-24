# 测试用例集：TEST-review-20261119-01（唯一当前稿）


## v1.9 TEST15终核执行索引（2026-11-21）

本索引把最终 parameter/package 事实映射回唯一 TC；包成员和视觉判据仍以 results、fixtures、rounds 原件为准。聚合规则：同一 TC 任一必需包 FAIL→FAIL；无 FAIL 但有 BLOCKED→BLOCKED；其余包均 PASS 才为 PASS。

|唯一 TC|当前五态|本轮参数包|关键边界/证据|
|---|---|---|---|
|002|PASS|R15-002-L01|合法账目保存与同 ID 新读；仅局部包通过，不替代未选旧义务|
|003|FAIL|R15-003-T01 FAIL；R15-003-T02 PASS|总览快捷保存仍停留 overview，todo004；列表/空态补测本身 PASS|
|004|PASS|R15-004-W01|kg 保存链局部 PASS|
|008|PASS|R15-008-E01|导出 12 键与零业务写局部 PASS|
|009|PASS|R15-009-L01/W01/T01|读取错误/恢复成员 PASS|
|010|PASS|R15-010-T01/T02/T03|失败、第二写、cold 与 retry 成员 PASS；不外推更强中间读断言|
|012|BLOCKED|R15-012-L01 PASS；R15-012-L02 BLOCKED|原生/跨边界缺口保留|
|013|BLOCKED|T01 PASS；T02 BLOCKED|同页补证不能代双页面重叠；dual-a2/a3 均未形成有效双页业务结果|
|014|BLOCKED|T01/T02/T04/T05 PASS；T03 BLOCKED|精确 4999/5000ms 仍未证|
|015|BLOCKED|R15-015-T01|原生确认/成功清后旧 undo 缺口|
|017|PASS|T01/T02/T03/T04、L01–L05、W01–W03|逻辑与视觉判据已核，局部包聚合 PASS|
|018|BLOCKED|R15-018-T01|native 确认及部分入口边界未证|
|019|BLOCKED|R15-019-T01|原生确认边界未证|
|021|BLOCKED|R15-021-E01|原生确认边界未证|
|024|FAIL|Q01/Q02/T01/T02/T04 PASS；T03 FAIL|清理交错关闭缺 analytics_toggle；expiry004 reopened|
|025|PASS|T01–T04/L01/L02/Q01–Q03|参数包全 PASS，仍不替代全周期外部边界|
|026|BLOCKED|R15-026-W01|单位二次确认原生边界未证|
|028|BLOCKED|T01 PASS；W01 BLOCKED|跨来源取消 PASS；焦点/原生边界未证|
|029|PASS|R15-029-W01–W07|备注、来源、保存和恢复成员 PASS|
|031|BLOCKED|R15-031-M01|业务 oracle PASS，原生全清确认缺口|
|035|PASS|R15-035-I01–I04|真实受控成品及视觉判据 PASS；真实相册边界保留|
|036|PASS|R15-036-I01|受控权限分支 PASS；系统去设置仍未实测|
|037|PASS|R15-037-I01–I03|临时文件与普通出口清理 PASS|
|038|PASS|R15-038-I01|共同保存出口/静态闭包局部 PASS|
|039|PASS|R15-039-I01–I03|平铺、重试、JPEG/水印视觉 PASS|
|042|PASS|R15-042-W01|375×812 保存按钮逻辑/视觉 PASS|
|043|PASS|R15-043-L01/L02|ledger 来源/字段局部 PASS|
|044|PASS|R15-044-T01/T02|坏源拒写、列表 C、cold/retry 分拆证据 PASS|
|047|FAIL|E01–E07 PASS；E08/E09 FAIL|expiry005：开关失败后控件未回滚，E09 三消费者即时 retry 均失败|
|048|BLOCKED|R15-048-W01|原生确认边界未证|

30 个选中 TC 聚合为 16 PASS/3 FAIL/11 BLOCKED；18 个未选 TC 仍保留周期义务，不计本轮 N。

版本 **v1.9**，作者③测试设计席「虑得周」，2026-11-21 Asia/Shanghai。v1.8内容以下仅作历史快照。关联DEV-review-20261117-01；编号由主理人派发E2E-TC-review-001起，001–048已使用、049仅预留未使用，停用不复用。需求/原型/契约与计划同基线；源条款与每条必需断言在[coverage.md](coverage.md)逐项展开。

全部48条为本周期③必测；6条冒烟只包含可本地真实执行或明确受控外部出口。真实相册/AI/控件焦点拆独立用例，不阻塞基础冒烟；整周期仍保留其必需缺口。未填执行结果不能视为通过。

v1.5修前历史：消费smoke+A/B/C/D/E1/E2最终原件及TC024-final最小补证，原48必需TC **14PASS/16FAIL/18BLOCKED/0NOT-RUN/0N/A**。分母维持48TC/93源AC/138行；断言**67PASS/23FAIL/46BLOCKED/0NOT-RUN/2N/A**，源AC**15满足/20不满足/56待验证/2N/A**。原134行ID/预期/TC映射稳定，新增4行中仅F05AC04/a3按完整源补清session_id公共上下文；全部138行ID/TC映射不变。v1.4-before-supplement保留原文字/待补状态；以下v1.5门槛均属修前历史，当前范围以v1.7执行口径/增量注及selection为准；各TC原v1.6首注只保留执行前起点。024两行PASS不抵销原混合源FAIL，已接入TEST15新修复基线，段一后专业增量见下，本稿不签最终验收。

## v1.9 TEST15限定回归执行口径

[逐参数选集](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)当前30唯一TC/89参数包+TC024原3检查。95编号AC及原140断言保持；v1.8新增真实PRD源条款 `expiry/PRD-6.5-写盘失败/a1→047`，共96源验收项/141断言，不伪造AC编号。原88包成员保留，新增E09三成员及原T02失败提示补录均段3先做、NOT-RUN。

段一20P/1F沿root消费；段2原28包13P/13B/2F保历史，013-T01/014-T02方法核定后15P/11B/2F，10图仍待独立判；原3额外检查P。段3/4共40包未跑。003/024/047有明确FAIL，其余整TC留各段/终核按所有贡献消费；禁止用参数包P外推整TC。

源需求/原型同旧，arch2.3/data-model2.1/TEST15契约1.2；262目录文件完整快照/198生产口径35变化。原步骤参数为完整周期义务，本次只执行本条首注R15包；D-222/D-224、N2、角色与K6/IMG协议继续。原analytics=true恢复时受控reportEvent+readOnly新读，合成false cold分记；旧currentPage/原生确认/日期picker/焦点/真实相册/AI障碍不原路重试。

普通事件item_count来自expiry PRD§12，TC024额外3项必测影响检查不增96源项/141断言分母，不扩大解释原a1含49事件；失败仍阻回归闭环。③历史候选7断言/4AC/3TC待终裁（H01/H02暂停后仅重提），②采信0。冒烟003因todo004 FAIL；独立“查看待办→列表”及状态持久化正证仍有效，017/010相关待判视觉过后按selection放独立todo状态/清理，非全绿；025-Q03在②024-Q01之后补，004先最短S-weight。

四项定向判据与源依据见[专业回执](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-design-followup.md)：017旁未完成B仅缺doneAt→null兼容；010允许公开返回自然读取而禁测试侧load/seed；044坏源编辑/C拒写拆真实可达成员；044冷读保全与同页无重输重试拆开。原强BLOCKED/方法失败记录保留，不扩成无读缓存或冷后草稿承诺。新增两包均在段2，28包+3检查；3/4段27/12包不变。

v1.8定向范围：[段2专业回传](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-design-failure-followup.md)为E09单包三成员完整执行卡及T02有效取图卡。expiry004的fail/success清理交错原件已足，不重跑；expiry005共享notify/dnd/continuous失败展示/原地retry影响纳E09，analytics独立失败回滚有T02正证，仅缺提示有效图。H01–07维持未批准候选，本次未发现其断言依赖被这两个偏差击中。

## 执行协议（每条用例均继承，属于用例前置/数据与清理）

同AC跨TC时下列“必需贡献”只定义本TC实际证明的子场景，完整AC由coverage所列TC组合共同核销；一条TC PASS不得替代其他TC。

- 身份：本机同一个微信小程序安装实例内的用户；无登录账号、后台、跨租户模型。对象按TR19前缀+本轮run-id+TC编号隔离；同角色跨对象靠A/B/不同业务id验证。不能假造多租户需求。
- K6：写前快照 `shelf-life-manager-v1`、`shelf-life-manager-v1_prefs`、`shelf-life-manager-v1_todo`、`shelf-life-manager-v1_corrupted`、`ai.KEY_STORAGE`（只解析键名，不打印值）、`shelf-life-manager-v1_clear_undo` 的存在位、原类型与原值；私有快照0600。真实原密钥不进入日志/聊天/截图，注入只用合成标记且网络禁出。业务原值不得归一化后备份。
- 每条用例写前在results登记对象/意图、准备键、原值快照位置与pending；结束等待所有写/确认/回调已知终态→解除wx故障/屏障→逐键按原存在位和原值恢复→新runtime冷读逐键exact及无probe/pending/maintenance。副作用未知先查明，不重放；恢复失败保留快照与证据并暂停有依赖后续。
- IMG：只用本轮合成测试图片；源文件/生成文件均按run-id目录登记路径、宽高、字节数、摘要；恢复只删除本轮标记产物，不动他人文件或真实相册。生成内容可文字绘图作为测试夹具，不需AI图片工具。
- 每条真实入口由总览→实际模块/快捷/设置控件进入。可用automation_navigate布景，但不把布景调用计成待测导航；禁止用页面处理函数/内部store函数代替业务点击。wx存储/网络/录音/相册的受控注入是故障或外部替代边界，须在results逐断言写明，绝非单测或真实外部服务证明。
- 用例证据统一记录方法（手工/自动化/静态）、操作者、时间+Asia/Shanghai、工程/实际构建标识、源码快照、基础库、Mock边界、真实入口步骤、同对象新读和截图。无持久化要求的纯视觉断言不强加存储检查。
- 失败/阻塞：保留首个失败与attempt，记录实际和独立预期及关联断言；依赖失败暂停该支，独立用例继续；按计划扩测，不把选集移出分母。不修业务代码、不重跑②门禁。
- 结果由执行席写 `cycles/TEST-review-20261119-01/rounds/{smoke|round-1}/results-mini-{run-id}.md`，每TC稳定标题；截图在同周期screenshots对应TC/attempt。本稿由设计席按执行原件与独立视觉维护当前状态；原始结果由执行席保存，不从设计推定PASS。

## E2E-TC-review-001：冷启动与四快捷零写入

- **v1.6执行前基线：本轮未选；v1.5整TC=PASS仅历史事实**。未选依据/扩测/原BLOCKED去向见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)，不作N/A或新PASS。

- 追溯：project/F-01-A1；project/F-01-A16；适用P/IF：P7/SA/LAY；IF-project-02/05/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=是；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：运行工程与源码身份预检。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6基线；四库各保1条标记数据；记录总览pageId/scrollTop。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：由已核验工程冷启动→总览；逐个点击添加物品/记一笔/加待办/记体重，观察真实路由后取消；再经模块抽屉到根页并返回。各步保留存储新读与请求计数。
- 独立预期与断言：
  - **project/F-01-A1/a1（必需）**：冷启动与模块根页返回固定总览；标题可访问，无旧物品TabBar或新增全局设置。
  - **project/F-01-A16/a1（必需）**：四快捷各一次到对应新增，未先去首页/列表，未自动录音，四模块记录均不增加。
- 证据方法/环境：模拟器真实入口、页面栈/标题可访问名称、前后四库摘要、录音/识别零调用。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：PASS**。冷启/四快捷/五模块根返回与零业务写均有新读；S/001 attempt2。 来源：[S最终表](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/smoke/results-mini-20261119-01.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**PASS**；原执行事实及其具体缺口继续有效。
- **v1.2历史门槛：PASS**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- **v1.3历史门槛：PASS**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：PASS**。既有有效实测与具体边界保留，D/E未新增替代本TC独立义务；当前断言见coverage。
- **v1.5修前历史门槛：PASS**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-002：记账新增及单笔删除取消/成功

- **v1.6执行前基线：选中；整TC=BLOCKED（旧独立必需边界保留）；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-002-L01。原v1.5整TC=FAIL留历史；未列参数保原义务，不自动重跑。

- 追溯：ledger/F-01-AC-10；ledger/F-02-AC-10；project/F-01-A21；适用P/IF：LP-01/02/03；IF-project-05/07；P7/SA/LAY；IF-project-02/05/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=是；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-001。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；仅1笔测试账id前缀TR19-L；金额123.45/备注TR19。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：总览记一笔→输入123.45、当日本月、测试备注→保存→在日期组定位同id；进入详情删除先取消、再确认成功；每次返回列表与存储新读。
- 独立预期与断言：
  - **project/F-01-A21/a1（必需贡献）**：记账快捷新增成功回本月首页且同id可见。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **ledger/F-01-AC-10/a1（必需）**：全库1笔删除取消原账仍在；成功回全空态。
  - **ledger/F-02-AC-10/a1（必需）**：本月合法新增回本月首页，计数+1且正确日期组可见，排序不乱。
- 证据方法/环境：原生确认按钮实点、列表/详情截图、id/amountFen=12345新读；只证明IDE本地记录。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：FAIL**。S/002保存落点overview违背本月记账首页，ledger-001；原生删除取消/确认另BLOCKED，早期模板错误已撤回。 来源：[S最终表](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/smoke/results-mini-20261119-01.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**FAIL**；原执行事实见上方S/A及coverage；新增参数不得由原PASS代签。
- **v1.2历史门槛：FAIL**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **project/F-01-A21/a3（必需贡献）**：四模块坏源下不以新增偷偷覆盖原库；解除读故障后仅新增1条；新增首写失败后下一合法写与冷读保其他对象原值 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
  - **ledger/F-01-AC-10/a3（必需贡献）**：坏记录与合法账并存时删除合法目标取消/失败不改任何原文，下一设置写仍保坏条与目标；确认成功仅删除目标 v1.2行状态=BLOCKED；先跑受控处理分支；真实确认另补，旧FAIL与受控正证均保留。
- **v1.3历史门槛：FAIL**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：FAIL**。既有有效实测与具体边界保留，D/E未新增替代本TC独立义务；当前断言见coverage。
- **v1.5修前历史门槛：FAIL**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-003：待办完成撤销及重启持久化

- **v1.7当前增量：整TC FAIL（todo004）**。R15-003-T01保存后留overview已确认，其他成员正证保留；新增必需P1高风险R15-003-T02/list-save、empty-save（NOT-RUN），源todo/F-01-AC-01/a1与第84行。从合法非空以后tab滚动列表/独立空列表的可见新增入口分别手填无日期保存，自动关表单到今天没定日期并使唯一新id实际可见、旁记录保全；不重复总览FAIL或旧picker。新增是失败影响扩测，完整成员/数据/证据/清理见selection及专业回执。

- **v1.6执行前基线：选中；整TC=BLOCKED（旧独立必需边界保留）；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-003-T01。原v1.5整TC=FAIL留历史；未列参数保原义务，不自动重跑。

- 追溯：project/F-01-A21；project/F-01-A26；todo/F-03-AC-01；todo/F-03-AC-02；todo/F-03-AC-07；todo/F-07-AC-06；适用P/IF：P7/SA/LAY；IF-project-02/05/07；TP-02/03；IF-project-04/06/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=是；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-001。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；先置今日未完成TR19-A、逾期TR19-O、无日TR19-N、未来TR19-F、已完成今日TR19-Done；随后真实新增今日TR19-B，形成今日未完成2/逾期1/无日1/未来1/已完成今日1；dueISO按执行本地日D计算。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：总览加待办→真实输入TR19-B与今日到期→保存→列表定位新增同id，回总览核今日2/逾期1；再总览查看待办→勾选A→观察撤销条并在5秒内点击→新读A并真实返回总览核今日由完成后的1回到2（为观察完成后的1，可用同fixture独立一次完成/返回/撤销后再重置进行时限撤销）；再完成A，待提交完成后执行模拟器冷刷新→重开列表查看已完成与总览数。
- 独立预期与断言：
  - **todo/F-01-AC-01/a1（v1.7新增、必需）**：空列表手填无日期保存后表单关闭、今天没定日期段出现唯一新条；按同源第84行扩非空列表新增，自动归属tab并定位新id、旁记录保全。
  - **project/F-01-A21/a1（必需贡献）**：待办快捷新增成功返回列表且同id可见。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **project/F-01-A26/a1（必需贡献）**：完整六类fixture下总览初始今日2/逾期1，真实完成A后今日1、撤销后2。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **todo/F-03-AC-01/a1（必需贡献）**：普通成功完成后原分段消失、计数+1、撤销条出现。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **todo/F-03-AC-02/a1（必需贡献）**：普通任务5秒内真实撤销，同id/分组/计数还原。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **todo/F-03-AC-07/a1（必需）**：勾选完成为一步，无确认弹窗。
  - **todo/F-07-AC-06/a1（必需贡献）**：普通完成后新runtime仍已完成。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
- 证据方法/环境：真实checkbox/撤销控件、提交完成时间、同id done前后、新runtime读数；无确认弹窗。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：BLOCKED**。真实完成/1675ms撤销及attempt2冷持久化PASS；新增今日日期picker未完成，夹具B不是UI新增证据。 来源：[S最终表](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/smoke/results-mini-20261119-01.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**BLOCKED**；原执行事实见上方S/A及coverage；新增参数不得由原PASS代签。
- **v1.2历史门槛：BLOCKED**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **project/F-01-A21/a3（必需贡献）**：四模块坏源下不以新增偷偷覆盖原库；解除读故障后仅新增1条；新增首写失败后下一合法写与冷读保其他对象原值 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
- **v1.3历史门槛：BLOCKED**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：FAIL**。E2 TC010新增坏源贡献过滤null/cold缺，A21/a3 FAIL（todo003）；原完成撤销正证保留，今日picker仍BLOCKED。
- **v1.5修前历史门槛：FAIL**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-004：体重公斤/斤手填最短闭环

- **v1.6执行前基线：选中；整TC=NOT-RUN；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-004-W01。原v1.5整TC=PASS留历史；未列参数保原义务，不自动重跑。

- 追溯：project/F-01-A21；weight/F-02-AC-01；weight/F-02-AC-03；weight/F-02-AC-04；weight/F-02-AC-15；适用P/IF：P7/SA/LAY；IF-project-02/05/07；WT-P01/02/03；IF-project-05/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=是；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-001。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；偏好jin；两个独立新表会话，TR19-W备注。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：总览记体重→核新表→选择公斤输入67.5→保存至首页→读67500g；再新建按斤输入135并保存→读67500g；记录每次新增数量。
- 独立预期与断言：
  - **project/F-01-A21/a1（必需贡献）**：体重快捷新增成功回体重首页且克值正确。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **weight/F-02-AC-01/a1（必需贡献）**：全新表数值空/今日/偏好单位且保存禁用。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **weight/F-02-AC-03/a1（必需贡献）**：普通手填67.5kg保存为67500g。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **weight/F-02-AC-04/a1（必需贡献）**：普通135斤保存为67500g。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **weight/F-02-AC-15/a1（必需贡献）**：首页来源普通新增回首页且新记录可见、计数+1。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
- 证据方法/环境：真实单位/数字键/保存动作，首页可见值及主库同id weightG；不使用网络识别。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：PASS**。两新表kg/jin分别67500g并回体重首页；S/004。 来源：[S最终表](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/smoke/results-mini-20261119-01.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**PASS**；C证据贡献及边界见下。
- **v1.2历史门槛：NOT-RUN**。原PASS仅覆盖旧参数；下列新增参数未跑。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **project/F-01-A21/a3（必需贡献）**：四模块坏源下不以新增偷偷覆盖原库；解除读故障后仅新增1条；新增首写失败后下一合法写与冷读保其他对象原值 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
- **v1.3历史门槛：PASS**。新增A21/a3体重份额由C029-a5/a6真实run核销：坏集合拒覆写、修正后唯一新增；mixed-null首写失败/下一单位写/重试/cold保原null与旁对象。结合S004 kg/jin闭环，当前PASS；这是同周期跨TC断言贡献，不声称004重跑或②采信。
- **v1.4历史门槛：PASS**。既有有效实测与具体边界保留，D/E未新增替代本TC独立义务；当前断言见coverage。
- **v1.5修前历史门槛：PASS**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-005：压缩真实4000×3000图片并测量产物

- **v1.6执行前基线：本轮未选；v1.5整TC=BLOCKED仅历史事实**。未选依据/扩测/原BLOCKED去向见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)，不作N/A或新PASS。

- 追溯：kit/F-02-AC-02；kit/F-03-AC-01；适用P/IF：KIT-P01/02/03/06/08；IF-project-08（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P0；必需验收=是；风险：高：压缩显示与交付文件不一致；P0图片内核。
- 冒烟=是；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-001。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：IMG：合成4000×3000图含四角标；目标200KB；仅本机测试文件。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：总览模块→百宝箱→图片压缩→真实选择器选合成图→输入200→生成→读实际临时文件字节/尺寸与界面值；保存动作只在可拦截的相册API出口记录path并返回受控成功，不调用真实系统相册。
- 独立预期与断言：
  - **kit/F-02-AC-02/a1（必需）**：真实4000×3000图片在当前IDE成功解码处理，有预览和实际文件，不白屏/崩溃。
  - **kit/F-03-AC-01/a1（必需贡献）**：真实样图压缩的显示字节数与实际已测产物一致，保存出口同path。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
- 证据方法/环境：实际canvas文件、文件摘要/尺寸/bytes、预览与结果截图；wx.saveImageToPhotosAlbum出口为受控边界，不能证明相册保存。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：BLOCKED**。受控选图后真实4000×3000/73268bytes、71.6KB/200KB及同path；SV两判据PASS；原生选择器仍缺。 来源：[S最终表](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/smoke/results-mini-20261119-01.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**BLOCKED**；原执行事实及其具体缺口继续有效。
- **v1.2历史门槛：BLOCKED**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- **v1.3历史门槛：BLOCKED**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：BLOCKED**。既有有效实测与具体边界保留，D/E未新增替代本TC独立义务；当前断言见coverage。
- **v1.5修前历史门槛：BLOCKED**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-006：长图调序删除间距与真实成品

- **v1.6执行前基线：本轮未选；v1.5整TC=BLOCKED仅历史事实**。未选依据/扩测/原BLOCKED去向见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)，不作N/A或新PASS。

- 追溯：kit/F-04-AC-03；适用P/IF：KIT-P01/02/03/06/08；IF-project-08（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：高：导出对象/顺序/比例与用户选择不符。
- 冒烟=是；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-001。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：IMG：A/B/C各100×100不同色及字母/四角标；另1000宽非方图。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：总览模块→百宝箱→长图拼接→选A/B/C→真实上移下移成C/A/B→删除A成C/B→选gap40并生成；实际文件核C/B及高度240、第二图top140；复做gap0/10/20；非方图宽1000→640复核四角。
- 独立预期与断言：
  - **kit/F-04-AC-03/a1（必需）**：3图真实调序/删除后缩略图、预览及实际文件同一顺序/数量；gap0/10/20/40均入产物。
  - **kit/F-04-AC-03/a2（必需贡献）**：普通及宽1000→640非方图真实产物等比、四角不裁切。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
- 证据方法/环境：真实图片文件/像素定位及尺寸；截图仅判顺序/四角内容，几何需文件测量；相册出口受控，不声称落地。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：BLOCKED**。真实调序删图、四gap实物与1000×600→640×384，SV六判据PASS；原生选择器仍缺。 来源：[S最终表](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/smoke/results-mini-20261119-01.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**BLOCKED**；原执行事实及其具体缺口继续有效。
- **v1.2历史门槛：BLOCKED**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- **v1.3历史门槛：BLOCKED**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：BLOCKED**。既有有效实测与具体边界保留，D/E未新增替代本TC独立义务；当前断言见coverage。
- **v1.5修前历史门槛：BLOCKED**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-007：分类入口基础及物品保存正控

- **v1.6执行前基线：本轮未选；v1.5整TC=PASS仅历史事实**。未选依据/扩测/原BLOCKED去向见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)，不作N/A或新PASS。

- 追溯：expiry/F-04-AC-01；expiry/F-04-AC-03；project/F-01-A21；适用P/IF：OF-01/02；IF-project-01/03/05/07；P7/SA/LAY；IF-project-02/05/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-001。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；默认3类、自定义TR19旧/新类及不同物品计数；TR19物品草稿。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：总览查看物品→分类管理，核全部名称/计数/排序及默认不可改名；点新建创建TR19新类；总览添加物品输入名称/有效直填日期→分类弹层输入临时名后分别取消/遮罩/适用返回，原输入不变；选新类保存并回物品列表核同id。
- 独立预期与断言：
  - **project/F-01-A21/a1（必需贡献）**：物品快捷新增成功且列表同id可见。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **expiry/F-04-AC-01/a1（必需）**：分类全列表/每类物品数、默认三类固定在前且不可改名、自定义新建入口与创建时间倒序正确。
  - **expiry/F-04-AC-03/a1（必需）**：来源物品表单的分类弹层取消/遮罩/适用返回均保草稿及原分类，不创建分类。
- 证据方法/环境：真实入口、分类/表单截图、全库新读；取消无分类新增；本机无账号/租户。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：PASS**。分类名单/计数/顺序与取消/遮罩、物品保存均PASS；AV01 PASS，无独立返回控件不伪造步骤。 来源：[A最终对账](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/results-mini-a-20261119-01.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**PASS**；原执行事实见上方S/A及coverage；新增参数不得由原PASS代签。
- **v1.2历史门槛：NOT-RUN**。原PASS仅覆盖旧参数；下列新增参数未跑。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **project/F-01-A21/a3（必需贡献）**：四模块坏源下不以新增偷偷覆盖原库；解除读故障后仅新增1条；新增首写失败后下一合法写与冷读保其他对象原值 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
- **v1.3历史门槛：NOT-RUN**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：PASS**。E2 add/direct-mixed保null/旁物品，首fail→第二偏好写→cold exact，合法解除和坏源直接新增均唯一回home；A类别原贡献齐。
- **v1.5修前历史门槛：PASS**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-008：App备份完整性与设置待办数量

- **v1.6执行前基线：选中；整TC=NOT-RUN；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-008-E01。原v1.5整TC=PASS留历史；未列参数保原义务，不自动重跑。

- 追溯：expiry/F-07-AC-04；expiry/F-07-AC-12；todo/F-07-AC-01；todo/F-07-AC-03；适用P/IF：OF-01/02；IF-project-01/03/05/07；TP-02/03；IF-project-04/06/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-002、E2E-TC-review-003、E2E-TC-review-004、E2E-TC-review-007。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；四模块各1+数据、todo3条、合成key占位；analytics=false。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：各模块设置入口→对应分组；待办组核3及两动作；在应用设置真实点击导出，捕获准备交剪贴板的完整JSON（受控剪贴板出口，不外发），核12键、每个id/值、todo形状/updatedAt及敏感字段缺失。
- 独立预期与断言：
  - **expiry/F-07-AC-04/a1（必需）**：App备份为紧凑JSON，既有11键加todo共12键，schema与当前库一致，四模块当前数据完整。
  - **expiry/F-07-AC-12/a1（必需贡献）**：合法App备份含账目/同构todo且不含key/deviceId/defaultTool。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **todo/F-07-AC-01/a1（必需）**：本机3条时设置待办分组显示3条与导出/清空两动作。
  - **todo/F-07-AC-03/a1（必需）**：App备份todo与存储同构且updatedAt不重写，不含识别密钥。
- 证据方法/环境：真实导出入口、JSON键名/合成数据脱敏副本、原存储新读对账；不等同真实隐私授权/剪贴板验收。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：PASS**。a2合法数字updatedAt信封及12键同构PASS，AV02 PASS；a1不规范fixture误判撤回；剪贴板出口受控。 来源：[A最终对账](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/results-mini-a-20261119-01.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**PASS**；原执行事实及其具体缺口继续有效。
- **v1.2历史门槛：PASS**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- **v1.3历史门槛：PASS**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：PASS**。既有有效实测与具体边界保留，D/E未新增替代本TC独立义务；当前断言见coverage。
- **v1.5修前历史门槛：PASS**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-009：主库读IO异常保护与真重试

- **v1.6执行前基线：选中；整TC=BLOCKED（旧独立必需边界保留）；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-009-L01、R15-009-W01、R15-009-T01。原v1.5整TC=BLOCKED留历史；未列参数保原义务，不自动重跑。

- 追溯：weight/F-01-AC-14；ledger/F-01-AC-09；project/F-01-A29；适用P/IF：LP-01/02/03；IF-project-05/07；P7/SA/LAY；IF-project-02/05/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P0；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-001。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；主库非空+prefs有/无两组；一次性wx.getStorage fail/同步throw、keys含键/枚举失败。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：先真实重启加载一次故障→总览/记账错误态→尝试各模块保存与设置修改→核原键无覆盖；解除故障后点真实重试→核新getStorage发生且零业务写；另独立清除测试键确认真正缺键可从UI新建。
- 独立预期与断言：
  - **project/F-01-A29/a1（必需贡献）**：主库IO故障时总览/记账显示错误而非空态，原键不覆写。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **project/F-01-A29/a2（必需贡献）**：解除主库IO故障后点击重试产生新的读盘，零业务写/seed/识别/授权。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **ledger/F-01-AC-09/a1（必需贡献）**：主库IO故障真实记账入口/重试的错误态与新读取恢复。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
- 证据方法/环境：受控wx存储边界的调用日志、错误卡截图、原始字节摘要、解除后的新读与成功正控；不模拟页面处理函数。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：BLOCKED**。真实overview四组及ledger IO重试/恢复/零写有效；启动第一读故障与错误下各模块保存/设置路径尚缺。 来源：[A最终对账](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/results-mini-a-20261119-01.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**BLOCKED**；原执行事实见上方S/A及coverage；新增参数不得由原PASS代签。
- **v1.2历史门槛：BLOCKED**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **project/F-01-A29/a3（必需贡献）**：四模块各1坏+1合法记录时不静默删坏条伪零；真空/合法旧字段/合法dueISO空值对照不误伤；同页恢复新读、原文不被只读覆盖 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
- **v1.3历史门槛：BLOCKED**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：BLOCKED**。A四IO retry+E2混合只读保护有效；首读前IO/逐模块API缺失边界仍缺。新增weightF01AC14只承担原IO错误/重试份额，017承担坏字段反例。

- **weight/F-01-AC-14/a1（v1.4必需贡献）**：既有主库IO错误/真实重试新读恢复；不代替017的坏字段首页展示，首读前故障仍缺。 原角色/K6/真实入口、故障边界及恢复协议适用；不新增全首页其他需求或TC。
- **v1.5修前历史门槛：BLOCKED**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-010：待办读取保护及新增失败恢复

- **v1.7专业核定**：R15-010-T02真实首fail→公开返回onShow读→C正常写→cold/重试有效，局部逻辑PASS、包仍待独立失败可见图；无测试侧load/seed。撤销no-intermediate-read附加限制，原记录保留；不签无读缓存工程断言，整TC待视觉/完整贡献消费。

- **v1.6执行前基线：选中；整TC=NOT-RUN；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-010-T01、R15-010-T02、R15-010-T03。原v1.5整TC=FAIL留历史；未列参数保原义务，不自动重跑。

- 追溯：project/F-01-A21；todo/F-07-AC-07；适用P/IF：P7/SA/LAY；IF-project-02/05/07；TP-02/03；IF-project-04/06/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-003。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；todo非空、坏JSON/未知版本/IOfail参数组；另确实缺键正控。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：真实待办入口读各错误组→尝试新增并保存，核不得覆盖；恢复合法todo后新增TR19-F，注入一次setStorage失败→确认列表无新增且表单仍在→解除后重试；真缺键新建正控另跑。
- 独立预期与断言：
  - **project/F-01-A21/a2（必需贡献）**：待办新增写失败留字段，无假成功/新增，解除后只1条。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **todo/F-07-AC-07/a1（必需）**：新增写失败提示保存失败并保字段，列表无该条，故障解除后可保存。
- 证据方法/环境：wx边界故障表、真实表单/错误提示、todo原键摘要及新读，write fail不等于实际设备介质故障。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：PASS**。真实输入首写失败保字段、无新条，未重输入重试只1条；AV03 PASS；坏源入口受阻，不称实际add错误页。 来源：[A最终对账](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/results-mini-a-20261119-01.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**PASS**；原执行事实见上方S/A及coverage；新增参数不得由原PASS代签。
- **v1.2历史门槛：NOT-RUN**。原PASS仅覆盖旧参数；下列新增参数未跑。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **project/F-01-A21/a3（必需贡献）**：四模块坏源下不以新增偷偷覆盖原库；解除读故障后仅新增1条；新增首写失败后下一合法写与冷读保其他对象原值 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
  - **todo/F-01-AC-20/a1（必需贡献）**：新建及编辑保存失败保输入无成功，重试唯一/原id；编辑对象消失给提示与可操作列表，不偷偷新建 v1.2行状态=NOT-RUN；010只贡献新建，044贡献编辑失败/消失；完整AC须两者及扩参完成。
- **v1.3历史门槛：NOT-RUN**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：FAIL**。E2首新增fail保原文，第二C正常完成/取消完成或直接mixed新增过滤null/cold缺（todo003）；失败新增未潜伏、合法恢复唯一正证保留。
- **v1.5修前历史门槛：FAIL**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-011：损坏原文保全与设备标识稳定

- **v1.6执行前基线：本轮未选；v1.5整TC=BLOCKED仅历史事实**。未选依据/扩测/原BLOCKED去向见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)，不作N/A或新PASS。

- 追溯：expiry/F-01-AC-03；expiry/F-07-AC-06；适用P/IF：OF-01/02；IF-project-01/03/05/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P0；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-001。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；非法JSON原文TR19；prefs旧deviceId；副本写fail/读回fail/主重置fail；另items非数组冲突组。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：已快照后置非法JSON→从真实冷启触发恢复，分支逐个注入；核副本未验等前主键不覆盖；解除后恢复→再次启动→正常用户新增保存；核deviceId、原副本及清理时点。items非数组单独观察，不签终态PASS。
- 独立预期与断言：
  - **expiry/F-01-AC-03/a1（必需）**：非法JSON原文先保全且读回一致，成功恢复显示提示/空态，再次启动不重复提示。
  - **expiry/F-01-AC-03/a2（必需）**：合法JSON但items非数组的旧DoD20“保副本并重置”与当前A29/IF-05“模块错误不覆盖”存在基准冲突；原文必须保留，业务终态待主理人确认适用规则。
  - **expiry/F-07-AC-06/a1（必需）**：有效主库冷启deviceId保持；损坏恢复沿用prefs的旧deviceId，恢复前后相同。
- 证据方法/环境：每阶段主键/副本存在位与原文摘要、UI提示、deviceId只报相等布尔；基准冲突组保存观察证据。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：BLOCKED：expiry DoD20的items非数组重置与project A29/IF-05错误卡不覆盖有语义冲突，需主理人核已确认优先依据；独立JSON损坏组可跑。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：BLOCKED**。副本exact/正常恢复、AV04首次提示与deviceId稳定有效；第二次提示、三恢复失败注入及Q-TR-001未完。 来源：[A最终对账](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/results-mini-a-20261119-01.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**BLOCKED**；原执行事实及其具体缺口继续有效。
- **v1.2历史门槛：BLOCKED**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- **v1.3历史门槛：BLOCKED**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：BLOCKED**。既有有效实测与具体边界保留，D/E未新增替代本TC独立义务；当前断言见coverage。
- **v1.5修前历史门槛：BLOCKED**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-012：账目失败删除/新增与第二次写不潜伏

- **v1.6执行前基线：选中；整TC=BLOCKED（旧独立必需边界保留）；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-012-L01、R15-012-L02。原v1.5整TC=BLOCKED留历史；未列参数保原义务，不自动重跑。

- 追溯：ledger/F-01-AC-10；ledger/F-02-AC-11；ledger/F-02-AC-12；project/F-01-A21；适用P/IF：LP-01/02/03；IF-project-05/07；P7/SA/LAY；IF-project-02/05/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P0；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-002。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；唯一TR19-L；一次主库setStorage失败；设置免打扰为独立第二写。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：详情删除真实确认但首写失败→核原账还在→设置更改免打扰成功→冷刷新再读同id/12345分；然后新增表单首写失败保全字段→解除后快速双击保存，核只新增1笔；expiry新增失败同法核原草稿/计数。
- 独立预期与断言：
  - **project/F-01-A21/a2（必需贡献）**：记账及物品新增写失败留各自字段，无假成功/新增，解除后各只1条。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **ledger/F-01-AC-10/a2（必需）**：删除写失败原账仍在；下一次无关设置成功及冷读仍保同id/金额。
  - **ledger/F-02-AC-11/a1（必需）**：保存写失败提示重试、全部字段保留且无新账；解除后重试仅保存一笔。
  - **ledger/F-02-AC-12/a1（必需）**：快速连点保存仅写1条，保存中不可重复提交。
- 证据方法/环境：原生删除确认、失败提示、无关成功写、新runtime存储对账；含before/after对象集合。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：BLOCKED**。ledger/expiry失败保稿、连点唯一与受控confirm删除fail后第二写/冷保留有效；原生确认尚缺。 来源：[A最终对账](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/results-mini-a-20261119-01.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**BLOCKED**；原执行事实见上方S/A及coverage；新增参数不得由原PASS代签。
- **v1.2历史门槛：BLOCKED**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **project/F-01-A21/a3（必需贡献）**：四模块坏源下不以新增偷偷覆盖原库；解除读故障后仅新增1条；新增首写失败后下一合法写与冷读保其他对象原值 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
  - **project/F-01-A29/a4（必需贡献）**：坏记录存在时真实设置/单位/内部提醒写不得顺带把坏条过滤落盘；解除后只提交该动作允许字段，其余业务对象原文保全 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
  - **ledger/F-01-AC-10/a3（必需贡献）**：坏记录与合法账并存时删除合法目标取消/失败不改任何原文，下一设置写仍保坏条与目标；确认成功仅删除目标 v1.2行状态=BLOCKED；先跑受控处理分支；真实确认另补，旧FAIL与受控正证均保留。
- **v1.3历史门槛：BLOCKED**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：BLOCKED**。E2账坏源新增、secondDND/cold及delete-mixed-a2受控三支完成，旁账exact、成功仅删目标；原生确认仍缺。a1错误selector撤回，不算业务FAIL。
- **v1.5修前历史门槛：BLOCKED**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-013：待办跨页事务竞争与失败回滚

- **v1.8：T01坏源A拒写/cold与独立预开C拒写/cold、修源仅A正控已核，参数PASS，原连续A→C BLOCKED记录保留。T02同页两行重叠/第二写/cold/retryP，但双真实页面未达仍BLOCKED，不能替代原独立页并发义务。**

- **v1.6执行前基线：选中；整TC=NOT-RUN；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-013-T01、R15-013-T02。原v1.5整TC=FAIL留历史；未列参数保原义务，不自动重跑。

- 追溯：todo/F-03-AC-01；todo/F-03-AC-11；todo/F-03-AC-12；todo/F-07-AC-06；适用P/IF：TP-02/03；IF-project-04/06/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P0；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-003。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；TR19-A/B及可编辑C；仅hold首个wx写回调的受控屏障。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：真实列表完成A，hold持久化回调；另一已存在页面对B完成/编辑后实际进入提交，再释放；冷读两修改都在。改为首写失败后第二合法写仍成功；分别覆盖完成/取消完成/撤销失败，核分组/计数。
- 独立预期与断言：
  - **todo/F-03-AC-01/a1（必需贡献）**：持久写挂起/失败不得形成最终完成计数或假成功，恢复后与提交一致。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **todo/F-03-AC-11/a1（必需贡献）**：跨页面重叠提交A/B修改均保留，不用旧全量状态覆盖。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **todo/F-03-AC-12/a1（必需贡献）**：完成及交错修改失败不改变持久任务/计数，下一合法写可用。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **todo/F-07-AC-06/a1（必需贡献）**：跨页合法重叠修改后冷读两项均保留。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
- 证据方法/环境：有时间线的动作进入与回调释放记录，不能顺序await当竞争；页面真实事件+冷读；屏障撤销后确认无pending。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：PASS**。A详情首事件→既有列表B、hold/release真实重叠并冷读有效；等价入口差异披露，完成失败与下一合法写成立。 来源：[A最终对账](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/results-mini-a-20261119-01.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**PASS**；原执行事实见上方S/A及coverage；新增参数不得由原PASS代签。
- **v1.2历史门槛：NOT-RUN**。原PASS仅覆盖旧参数；下列新增参数未跑。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **project/F-01-A30/a2（必需贡献）**：坏源恢复后完成/撤销/取消完成/清除已完成，四卡与当前同id新读一致，不潜伏丢其他对象 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
  - **todo/F-03-AC-12/a2（必需贡献）**：todo null+合法任务混合参数下完成/撤销/取消完成首次写失败及下一合法写不丢未操作对象、后继与计数不假变 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
- **v1.3历史门槛：NOT-RUN**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：FAIL**。E2 complete首fail保护原任务，第二正常C写滤null/cold缺todo003；原跨页竞争/合法字段保护正证保留。
- **v1.5修前历史门槛：FAIL**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-014：重复待办撤销窗口与最新操作归属

- **v1.8：T02坏源取消完成A与独立C拒写/cold证据有效，参数PASS，不冒称错误页连续点击C；其余T03精确4999/5000ms原缺口不变，原包/断言不删。**

- **v1.6执行前基线：选中；整TC=BLOCKED（旧独立必需边界保留）；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-014-T01、R15-014-T02、R15-014-T03、R15-014-T04、R15-014-T05。原v1.5整TC=FAIL留历史；未列参数保原义务，不自动重跑。

- 追溯：todo/F-03-AC-02；todo/F-03-AC-03；todo/F-03-AC-04；todo/F-03-AC-05；todo/F-03-AC-06；todo/F-03-AC-08；todo/F-03-AC-10；todo/F-03-AC-11；todo/F-03-AC-12；适用P/IF：TP-02/03；IF-project-04/06/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-003。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；TR19-A/B weekly重复、一个今日最后任务；时钟只对撤销边界受控。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：列表完成A→核后继→5秒撤销；再连续完成A/B撤销最新B；再测试已完成勾选无效果/展开取消完成；以实际提交完成时点核4999ms/5000ms及超时持久化；分别注入撤销/取消完成写失败后重试。
- 独立预期与断言：
  - **todo/F-03-AC-02/a1（必需贡献）**：重复任务与4999ms边界撤销，后继/计数/撤销条一致。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **todo/F-03-AC-03/a1（必需）**：超过5秒撤销条消失，任务仍在已完成段，重启不回滚。
  - **todo/F-03-AC-04/a1（必需）**：每周重复任务完成生成一条同名source=repeat后继，并提示已生成下一条。
  - **todo/F-03-AC-05/a1（必需）**：已完成展开取消完成后，按dueISO回未完成段，计数减1。
  - **todo/F-03-AC-06/a1（必需）**：重复任务5秒内撤销同时移除该次生成的后继，其他记录不变。
  - **todo/F-03-AC-08/a1（必需）**：已完成勾选框操作无效果；长期恢复须走取消完成。
  - **todo/F-03-AC-10/a1（必需）**：当前tab最后一条完成后显示筛选空态及撤销；4999ms可回、5000ms不再快速撤销但可取消完成。
  - **todo/F-03-AC-11/a1（必需贡献）**：连续完成A/B只撤销最新B及其生成条，A保持完成。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **todo/F-03-AC-12/a1（必需贡献）**：撤销/取消完成失败保原状态与后继，重试可用。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
- 证据方法/环境：真实控件与同id/生成id/计数新读，受控计时明确标记；超时正控记录实际计时，不靠截图推断。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：BLOCKED**。weekly后继、撤销、取消完成、最新B、done框、失败重试及真实>5秒PASS；4999/5000探针域未校准作废，不是产品FAIL。 来源：[A最终对账](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/results-mini-a-20261119-01.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**BLOCKED**；原执行事实见上方S/A及coverage；新增参数不得由原PASS代签。
- **v1.2历史门槛：BLOCKED**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **project/F-01-A30/a2（必需贡献）**：坏源恢复后完成/撤销/取消完成/清除已完成，四卡与当前同id新读一致，不潜伏丢其他对象 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
  - **todo/F-03-AC-12/a2（必需贡献）**：todo null+合法任务混合参数下完成/撤销/取消完成首次写失败及下一合法写不丢未操作对象、后继与计数不假变 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
- **v1.3历史门槛：BLOCKED**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：FAIL**。E2 undo/uncomplete各首fail→第二正常C写滤null/cold缺todo003；原后继/普通撤销有效，精确4999/5000同业务时钟仍缺。
- **v1.5修前历史门槛：FAIL**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-015：清除已完成不伤未完成或新草稿

- **v1.6执行前基线：选中；整TC=BLOCKED（旧独立必需边界保留）；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-015-T01。原v1.5整TC=FAIL留历史；未列参数保原义务，不自动重跑。

- 追溯：project/F-01-A30；todo/F-03-AC-11；todo/F-07-AC-11；适用P/IF：P7/SA/LAY；IF-project-02/05/07；TP-02/03；IF-project-04/06/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-003。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；更早完成2、未完成1、未存草稿A、可用旧撤销引用。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：列表进入清除已完成→核确认数量含早于7日2条→确认→回列表/重开新增；触发清前已捕获且可达的撤销引用并新读目标；返回总览核计数。
- 独立预期与断言：
  - **project/F-01-A30/a1（必需贡献）**：清除已完成后总览待办计数为当前数据。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **todo/F-03-AC-11/a2（必需贡献）**：清除已完成后旧撤销不复活被删目标/后继。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **todo/F-07-AC-11/a1（必需）**：清除已完成确认准确含早于7天的2条；仅删完成，保未完成1及新建草稿A，留合法出口。
- 证据方法/环境：原生确认、todo三个集合与草稿新读；旧引用若无现实可达路径，分清受控竞态补证与UI事实，不能凭undo=null签通过。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：BLOCKED**。原生3条prompt AV05 PASS；受控cancel/confirm保未完成/草稿有效；真实确认与清后旧undo可达触发未证。 来源：[A最终对账](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/results-mini-a-20261119-01.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**BLOCKED**；原执行事实见上方S/A及coverage；新增参数不得由原PASS代签。
- **v1.2历史门槛：BLOCKED**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **project/F-01-A30/a2（必需贡献）**：坏源恢复后完成/撤销/取消完成/清除已完成，四卡与当前同id新读一致，不潜伏丢其他对象 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
- **v1.3历史门槛：BLOCKED**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：FAIL**。E2 mixed cancel/fail exact，success清完成保合法未完成/独立草稿但过滤null；todo003。原生确认/成功清后旧undo仍缺。
- **v1.5修前历史门槛：FAIL**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-016：分类同名竞争/重命名与失败保输入

- **v1.6执行前基线：本轮未选；v1.5整TC=PASS仅历史事实**。未选依据/扩测/原BLOCKED去向见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)，不作N/A或新PASS。

- 追溯：expiry/F-04-AC-01；expiry/F-04-AC-03；适用P/IF：OF-01/02；IF-project-01/03/05/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-007。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；TR19同名与不同名；名称0/1/10/11字；一次写失败/hold回调。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：分类管理与物品表单分类入口分别发起同名新建，首写hold、第二提交实际进入后释放；同名只1条，不同名各成功；自定义重命名竞争重复核；失败保名称并重试；跑长度边界。
- 独立预期与断言：
  - **expiry/F-04-AC-01/a2（必需）**：自定义重命名可用；PRD§6.4名称1–10字且同名不得产生重复，跨入口竞争也保持唯一。
  - **expiry/F-04-AC-03/a2（必需）**：创建写失败留分类名称可重试，失败没有新增；重试只建一条。
- 证据方法/环境：真实两个入口和输入，受控wx队列屏障，原库/分类id与名字新读；默认三类不改名。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：PASS**。同名/异名/重命名跨入口竞争、失败重试、长度0/1/10/11有效；11实际被maxlength截10。 来源：[A最终对账](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/results-mini-a-20261119-01.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**PASS**；原执行事实见上方S/A及coverage；新增参数不得由原PASS代签。
- **v1.2历史门槛：NOT-RUN**。原PASS仅覆盖旧参数；下列新增参数未跑。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **expiry/F-04-AC-03/a3（必需贡献）**：物品含坏记录时分类创建失败/重试与第二合法写不潜伏过滤物品，名称/同名约束及分类唯一性保持 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
- **v1.3历史门槛：NOT-RUN**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：PASS**。E2真实新增表单分类sheet首fail保名、第二阈值写/cold保坏items、retry唯一/同名不增；合法源管理改名同id；坏源管理页读错无入口如实披露。
- **v1.5修前历史门槛：PASS**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-017：总览单卡坏字段及只读恢复

- **v1.7专业核定**：R15-017-T04读取raw exact/零写，合法编辑后未完成旁B只补原缺可选doneAt:null且已有字段/成员不变，参数包PASS；不能外推允许覆盖已有值/丢条或只读回写。原字节相等强BLOCKED保留为口径更正历史。017其他todo图及ledger/weight差额仍待，不升整TC PASS。

- **v1.6执行前基线：选中；整TC=NOT-RUN；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-017-T01、R15-017-T02、R15-017-T03、R15-017-T04、R15-017-L01、R15-017-L02、R15-017-L03、R15-017-L04、R15-017-L05、R15-017-W01、R15-017-W02、R15-017-W03。原v1.5整TC=FAIL留历史；未列参数保原义务，不自动重跑。

- 追溯：weight/F-01-AC-14；ledger/F-01-AC-09；project/F-01-A29；适用P/IF：LP-01/02/03；IF-project-05/07；P7/SA/LAY；IF-project-02/05/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-001。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；逐模块单一坏集合/坏记录：amountFen字符串、weightG非法、必要日期坏；有效/合法空/旧版缺新增字段正控。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：每次只污染一个受控测试源→真实返回总览→核该卡错误/查看出口及其余3卡；点击查看可达模块；恢复正确原值后真实重试；核原坏文从未被总览覆盖。
- 独立预期与断言：
  - **project/F-01-A29/a1（必需贡献）**：逐模块API缺失/坏集合/坏记录字段时仅相应卡失败且有查看出口，其余卡可用。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **project/F-01-A29/a2（必需贡献）**：解除单模块数据/API故障后重新渲染恢复现算，原坏文此前未被覆盖。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **ledger/F-01-AC-09/a1（必需贡献）**：记账坏金额/日期/数组场景的错误卡及查看出口，解除后现算。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
- 证据方法/环境：四卡同屏图、原始数据新读/哈希、重试IO计数及零写；实际状态读数只支撑对应断言。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：FAIL**。ledger-002日期伪空/003金额伪0，AV07/08 FAIL；todo-001整条null伪空经Q-TR-002核销。其他单卡/集合retry正证保留；业务API/坏记录同页恢复/Q-TR-001仍缺。 来源：[A最终对账](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/results-mini-a-20261119-01.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**FAIL**；原执行事实见上方S/A及coverage；新增参数不得由原PASS代签。
- **v1.2历史门槛：FAIL**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **project/F-01-A29/a3（必需贡献）**：四模块各1坏+1合法记录时不静默删坏条伪零；真空/合法旧字段/合法dueISO空值对照不误伤；同页恢复新读、原文不被只读覆盖 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
- **v1.3历史门槛：FAIL**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：FAIL**。E2八mixed/三正控及恢复审计完成；已有ledger002/003/todo001、weight005首页null斤新增源AC14。数字字符串模块可算、总览整数校验不新增FAIL。item同页main1/todo重入2恢复，ledger/weight重入main0旧值；cold不当同页恢复。

- **weight/F-01-AC-14/a1（v1.4必需贡献）**：坏G+67500g真实体重首页应错误+重试且不显示正常null；修同id65000后目标键新读恢复。E2坏首页null斤已确认FAIL/weight005，重入main0、cold130斤/-5斤另正控，raw零写。 原角色/K6/真实入口、故障边界及恢复协议适用；不新增全首页其他需求或TC。
- **v1.5修前历史门槛：FAIL**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-018：仅清待办三分支及其他模块草稿真实返回

- **v1.8：a4取消/失败后通过真实列表→新增同会话续稿为有效逻辑证据；先核原raw，再同id修可读源，未cold。三原表单/持久原文/cold分别取证；不把早取overview false判丢稿，亦不签快捷路线正常。原生确认与可见判据仍BLOCKED。**

- **v1.6执行前基线：选中；整TC=BLOCKED（旧独立必需边界保留）；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-018-T01。原v1.5整TC=BLOCKED留历史；未列参数保原义务，不自动重跑。

- 追溯：project/F-01-A30；project/F-01-A35；todo/F-07-AC-04；todo/F-07-AC-10；适用P/IF：P7/SA/LAY；IF-project-02/05/07；TP-02/03；IF-project-04/06/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P0；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-002、E2E-TC-review-003、E2E-TC-review-004、E2E-TC-review-007。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；同会话expiry名称、weight67.5kg、ledger123.45未保存；todo栈外草稿/有效撤销；合成key。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：从真实各入口填未保存草稿并记录pageId；经设置待办组，分别取消、一次受控删除失败、成功清空；每支后逐页返回到栈顶真实显示并新读该表单（不要在设置页只看旧page对象）；再从真实todo入口新增，核失败/取消恢复草稿、成功空表；再回总览核todo卡为空、其他三卡仍与各自未变存储一致。
- 独立预期与断言：
  - **project/F-01-A30/a1（必需贡献）**：仅清todo后总览待办为空，其他三卡和模块状态不变。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **project/F-01-A35/a1（必需贡献）**：由清理测试的设置入口进入待办分组并返回真实原表单。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **todo/F-07-AC-04/a1（必需）**：清空待办成功只移除todo；其他三模块数据、草稿、识别密钥保持。
  - **todo/F-07-AC-10/a1（必需贡献）**：局部清空取消/失败保记录/草稿/撤销，成功仅清todo且保其他三表单与密钥。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **todo/F-07-AC-10/a2（必需）**：成功后真实返回各原表单、重开todo空新增；草稿不复活。
- 证据方法/环境：三分支原生按钮、三表单栈顶截图/页面ID/可见字段新读、todo和其余5键差分。布景导航可用于准备，不冒充待测入口。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**BLOCKED**；B a3三分支、三表单逐页回真实栈顶及其他5键保留；BV01/02 PASS。原生确认仍缺。
- **v1.2历史门槛：BLOCKED**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **project/F-01-A30/a3（必需贡献）**：含坏记录源的局部/全清取消失败精确保全；成功只清明示范围，恢复未知不伪成功；其他模块无静默清洗 v1.2行状态=BLOCKED；原生确认仍缺；可继续受控客户端混合源，结果另行记录。
- **v1.3历史门槛：BLOCKED**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：BLOCKED**。E2局部mixed cancel/fail K6/草稿exact，success只清todo、其他五键exact，三支cold exact；B三其他表单实际返回有效。仅原生确认缺。
- **v1.5修前历史门槛：BLOCKED**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-019：局部/全清后旧撤销不能复活

- **v1.6执行前基线：选中；整TC=BLOCKED（旧独立必需边界保留）；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-019-T01。原v1.5整TC=FAIL留历史；未列参数保原义务，不自动重跑。

- 追溯：expiry/F-05-AC-12；expiry/F-07-AC-14；todo/F-03-AC-11；todo/F-07-AC-10；todo/F-07-AC-14；适用P/IF：OF-01/02；IF-project-01/03/05/07；TP-02/03；IF-project-04/06/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P0；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-003、E2E-TC-review-018。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；TR19-U及重复后继；清前真实完成产生有效撤销。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：先真实完成→真实撤销正控→再次完成并保存可触发的旧事件；分别局部清todo/全清成功后触发旧事件一次→以同id新读；另取消/失败支在5秒内旧撤销仍有效。
- 独立预期与断言：
  - **expiry/F-05-AC-12/a2（必需贡献）**：全清后旧撤销事件不能复活目标/后继。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **expiry/F-07-AC-14/a1（必需贡献）**：全清后旧撤销不复活。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **todo/F-03-AC-11/a2（必需贡献）**：局部清空/全清后旧撤销不复活目标/后继。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **todo/F-07-AC-10/a3（必需贡献）**：清后触发旧撤销，目标/后继不复活。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **todo/F-07-AC-14/a1（必需贡献）**：全清后旧撤销引用无效。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
- 证据方法/环境：真实完成/确认，受控排队旧UI事件（如需）明确模拟边界与可达理由；不能直接调内部store或仅看undo消失算通过。无法保有合法旧事件则该断言BLOCKED。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**BLOCKED**；B a2取消/失败后370/340ms有效undo；成功清后旧合法事件仍不可触发；a1过期tap作废。
- **v1.2历史门槛：BLOCKED**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **project/F-01-A30/a2（必需贡献）**：坏源恢复后完成/撤销/取消完成/清除已完成，四卡与当前同id新读一致，不潜伏丢其他对象 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
- **v1.3历史门槛：BLOCKED**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：FAIL**。E2取消/失败清理原文exact，随后真实undo普通<5秒恢复A/删后继/保B却滤null→todo003；123/120ms只是release到控件查询，实际完成到撤销后快照448/442ms，不是4999/5000证据。成功清后旧合法undo仍不可达。
- **v1.5修前历史门槛：FAIL**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-020：清理与迟到识别客户端边界

- **v1.6执行前基线：本轮未选；v1.5整TC=PASS仅历史事实**。未选依据/扩测/原BLOCKED去向见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)，不作N/A或新PASS。

- 追溯：expiry/F-05-AC-12；expiry/F-07-AC-14；todo/F-07-AC-10；todo/F-07-AC-14；weight/F-03-AC-20；适用P/IF：OF-01/02；IF-project-01/03/05/07；TP-02/03；IF-project-04/06/07；WT-P01/02/03；IF-project-05/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：③独有（跨模块闭环，受控外部边界）；case_priority=P0；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-018、E2E-TC-review-021。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；四模块候选合成值，pending响应hold；明确禁止真实网络；合成key仅供受控路径。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：真实录入页进入语音/识图核对流程；在wx录音/网络边界送合成候选并hold返回；分别清理取消/失败/成功后放行；只清todo不得伤其他候选；全清四模块均拒旧回填；新会话可正常接受新候选。
- 独立预期与断言：
  - **expiry/F-05-AC-12/a2（必需贡献）**：全清后受控迟到识别回调不填回任何旧会话。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **expiry/F-07-AC-14/a1（必需贡献）**：全清后受控旧识别回调不复活。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **todo/F-07-AC-10/a1（必需贡献）**：局部清理对pending识别会话按取消/失败/成功正确保留/失效，不影响其他模块识别。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **todo/F-07-AC-10/a3（必需贡献）**：清后放行受控迟到识别，临时结果不复活。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **todo/F-07-AC-14/a1（必需贡献）**：全清后受控旧临时识别无效。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **weight/F-03-AC-20/a1（必需贡献）**：清空/取消/另开会话后受控旧回调失效，不复活旧核对。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
- 证据方法/环境：真实页面入口与核对确认、wx替代边界逐项记录、同表单可见新读/业务库零新增；只证明客户端生命周期，不证明真实AI。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**PASS**；B 24清理组合+4新会话+4真实核对确认回填，BV06 PASS、零外发；明示受控客户端范围完整，不替代041。
- **v1.2历史门槛：PASS**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- **v1.3历史门槛：PASS**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：PASS**。既有有效实测与具体边界保留，D/E未新增替代本TC独立义务；当前断言见coverage。
- **v1.5修前历史门槛：PASS**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-021：全部清空取消与成功六键终态

- **v1.6执行前基线：选中；整TC=BLOCKED（旧独立必需边界保留）；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-021-E01。原v1.5整TC=BLOCKED留历史；未列参数保原义务，不自动重跑。

- 追溯：expiry/F-05-AC-11；expiry/F-05-AC-12；expiry/F-07-AC-10；expiry/F-07-AC-13；expiry/F-07-AC-14；project/F-01-A30；todo/F-07-AC-14；适用P/IF：OF-01/02；IF-project-01/03/05/07；P7/SA/LAY；IF-project-02/05/07；TP-02/03；IF-project-04/06/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P0；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-001、E2E-TC-review-008。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6全存在：四模块各1、prefs、合成key、损坏原文；详情/草稿及旧回调；journal初始不存在。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：应用设置全清→读确认文案→取消并逐键/临时态核对；重新确认成功→设置完成→返回四模块与详情/新建/总览→逐键新读主/todo/prefs/key/corrupted/journal及默认状态。
- 独立预期与断言：
  - **project/F-01-A30/a1（必需贡献）**：全清成功后四卡真实空态且不复活旧数字。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **expiry/F-05-AC-11/a1（必需）**：全清确认明示四模块、共享密钥及不可恢复；取消零写且所有已存数据/临时态保留。
  - **expiry/F-05-AC-12/a1（必需）**：全清成功留设置完成，四模块为空、仅默认分类、weight默认设置、共享密钥及损坏副本清除。
  - **expiry/F-05-AC-12/a2（必需贡献）**：全清后旧详情与草稿不能重新编辑/提交，四模块新建为空。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **expiry/F-07-AC-10/a1（必需贡献）**：全清成功后损坏副本确实不存在。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **expiry/F-07-AC-13/a1（必需贡献）**：全清取消保全部模块/密钥/临时态及详情，不报清空。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **expiry/F-07-AC-14/a1（必需贡献）**：成功空态及旧详情/草稿失效。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **todo/F-07-AC-14/a1（必需贡献）**：全清后todo真实空态与旧草稿无效。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
- 证据方法/环境：原生确认、真实页面与所有存在位；成功点须六键确认不存在，正常初始默认展示与自动种子区分；旧会话另由19/20补完。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**BLOCKED**；B六键空/默认分类与体重默认设置、12组四模块旧详情返回均有效，BV03 PASS；原生确认仍缺。
- **v1.2历史门槛：BLOCKED**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **project/F-01-A30/a3（必需贡献）**：含坏记录源的局部/全清取消失败精确保全；成功只清明示范围，恢复未知不伪成功；其他模块无静默清洗 v1.2行状态=BLOCKED；原生确认仍缺；可继续受控客户端混合源，结果另行记录。
- **v1.3历史门槛：BLOCKED**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：BLOCKED**。E2 mixed三支完成；成功即时六键无、cold正常bootstrap空main/prefs且无旧业务，取消/失败cold exact。E2完成说明独立PASS，原生确认缺。
- **v1.5修前历史门槛：BLOCKED**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-022：全清各失败点补偿保全

- **v1.6执行前基线：本轮未选；v1.5整TC=BLOCKED仅历史事实**。未选依据/扩测/原BLOCKED去向见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)，不作N/A或新PASS。

- 追溯：expiry/F-05-AC-11；expiry/F-07-AC-10；expiry/F-07-AC-13；适用P/IF：OF-01/02；IF-project-01/03/05/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P0；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-021。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；详计划F-clear故障矩阵：准备写/读回/容量，各5原键删除，各5恢复写/校验，最后日志删除/复查。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：每参数组从精确基线重新开始→真实设置全清确认→在指定wx边界一次失败→记录提示和状态→解除故障按真实恢复入口完成→新读所有原值、返回草稿/详情→合法第二写后冷读。
- 独立预期与断言：
  - **expiry/F-05-AC-11/a2（必需贡献）**：逐失败点补偿后五原键/草稿/详情完整保留，无清空成功文案。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **expiry/F-07-AC-10/a1（必需贡献）**：任一失败支恢复后损坏副本原文仍在且未提前丢失。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **expiry/F-07-AC-13/a1（必需贡献）**：全清可补偿失败恢复后保全部原数据和同进程临时态。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
- 证据方法/环境：wx故障标签/时间线、原始键摘要相等、journal存在位与安全状态；恢复未完保日志、禁业务写/导出；不记录日志value。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**BLOCKED**；B21有效故障标签、第二合法写和unknown查明再恢复均有效，BV04/05 PASS；a1错位用a2补正，原生确认仍缺。
- **v1.2历史门槛：BLOCKED**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **project/F-01-A30/a3（必需贡献）**：含坏记录源的局部/全清取消失败精确保全；成功只清明示范围，恢复未知不伪成功；其他模块无静默清洗 v1.2行状态=BLOCKED；原生确认仍缺；可继续受控客户端混合源，结果另行记录。
- **v1.3历史门槛：BLOCKED**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：BLOCKED**。E2单mixed×21唯一故障标签全命中，19保留支五键/第二写/cold exact、2落盘支即时空/cold无旧业务，unknown真retry；E2未知提示PASS。原生确认缺。
- **v1.5修前历史门槛：BLOCKED**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-023：未完成全清重启恢复与未知结果

- **v1.6执行前基线：本轮未选；v1.5整TC=BLOCKED仅历史事实**。未选依据/扩测/原BLOCKED去向见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)，不作N/A或新PASS。

- 追溯：expiry/F-05-AC-11；expiry/F-07-AC-13；expiry/F-07-AC-14；适用P/IF：OF-01/02；IF-project-01/03/05/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P0；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-021。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；完整有效journal；prepare/delete/rollback/final-delete阶段受控暂停，另损坏/未知版本日志。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：通过真实全清进入阶段后安全中断runtime（仅模拟器）；重开实际工程→核先恢复/判定后允许普通写；最后删除回调fail+复查unknown分别验证；坏日志保留并阻断新清空；解除故障后真实重试恢复。
- 独立预期与断言：
  - **expiry/F-05-AC-11/a2（必需贡献）**：中断/未知/坏日志时保恢复依据并阻断普通写，不伪成功。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **expiry/F-07-AC-13/a1（必需贡献）**：恢复未完/结果未知保全依据和原可读状态，不冒称已清空或已恢复。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **expiry/F-07-AC-14/a1（必需贡献）**：恢复未知期间不报成功或已恢复；查明后按实际终态展示。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
- 证据方法/环境：重启前后同operationId安全标签、存在位/摘要、冷读与UI状态；不承诺进程被杀的未持久草稿恢复；无日志完整依据不得伪造failed。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**BLOCKED**；B四中断阶段及坏/未知日志真实冷启恢复；首prepare未持久日志更正保留；原生确认仍缺，无新增视觉要求。
- **v1.2历史门槛：BLOCKED**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **project/F-01-A30/a3（必需贡献）**：含坏记录源的局部/全清取消失败精确保全；成功只清明示范围，恢复未知不伪成功；其他模块无静默清洗 v1.2行状态=BLOCKED；原生确认仍缺；可继续受控客户端混合源，结果另行记录。
- **v1.3历史门槛：BLOCKED**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：BLOCKED**。E2六中断/日志参数全部有效：prepare无持久journal，其他阶段真实journal冷恢复；坏/未知日志保全阻写、实际retry。原生确认缺，无额外外观义务。
- **v1.5修前历史门槛：BLOCKED**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-024：清空与在途写/统计/密钥互斥

- **v1.8：T03 fail/success清理交错必需analytics_toggle均0，原expiry004 reopened，TC有FAIL；数据保护/普通事件0与T01/T02/T04正证不抵销。T02/failure-visible-supp只补一次合法首fail后的有效失败提示图，原a2及包不增分母；原hold/retry/cold矩阵不重跑，取图错过保BLOCKED不循环。**

- **v1.6执行前基线：选中；整TC=BLOCKED（旧独立必需边界保留）；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-024-Q01、R15-024-Q02、R15-024-T01、R15-024-T02、R15-024-T03、R15-024-T04。原v1.5整TC=FAIL留历史；未列参数保原义务，不自动重跑。
- I-024-01～03额外影响检查均必测，单列结果，失败阻本回归闭环。

- 追溯：expiry/F-05-AC-04；expiry/F-05-AC-11；适用P/IF：OF-01/02；IF-project-01/03/05/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P0；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-013、E2E-TC-review-021。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；主库与todo各在途写；合成key；analytics开/关两个组；内部提醒测试标记。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：hold已准入业务写→真实全清确认→再从真实页面尝试新写/改key/提醒相关返回；排空后继续清空，分别失败恢复及成功；在途关闭统计动作与清理交错，核关闭后无新统计事件。
- 独立预期与断言：
  - **expiry/F-05-AC-11/a2（必需贡献）**：清空与在途写交错的失败支保全部合法已准入记录和输入。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
- 证据方法/环境：GUI事件与wx边界安全计数；已准入写被快照包含，新写拒绝保输入不在清后复活；密钥只核存在位/相等；无真实外发。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**BLOCKED**；B两队列、统计及提醒内部写失败/成功矩阵有效；main-fail以a3为准，原生确认仍缺。
- **v1.2历史门槛：BLOCKED**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **project/F-01-A29/a4（必需贡献）**：坏记录存在时真实设置/单位/内部提醒写不得顺带把坏条过滤落盘；解除后只提交该动作允许字段，其余业务对象原文保全 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
- **v1.3历史门槛：BLOCKED**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：FAIL**。E2 todo准入正常完成先滤null→清理fail补偿/cold仍缺（todo003）；mixed隔离关闭统计raw已false/事件0、合法正控1（expiry004），两个问题不合并根因。其他队列/数据保护正证保留、原生确认/坏源scan仍缺。新增F05AC04/a2/a3可执行待两项最小补证，当前FAIL优先。

- v1.4源义务最小补齐（沿原P0/高风险/必需，IF-project-03/05/07、view=mp-app-settings；不是新增TC）：
  - **expiry/F-05-AC-04/a1（必需）**：关闭成功后仍发送唯一analytics_toggle并保持关闭、以后普通事件停发；坏物品并存不吞关闭事件。E2 mixed-isolated事件0/rawfalse、合法正控1，当前FAIL/expiry004。
  - **expiry/F-05-AC-04/a2（必需）**：关闭的首次写失败→0事件/rawtrue/控件回开启及失败提示；解除后真重试才提交。v1.4当时NOT-RUN，v1.5由TC024-final首次toggle写失败实测核销PASS；既有清理fail不作替代。
  - **expiry/F-05-AC-04/a3（必需）**：成功落盘回调先于唯一事件；payload动作字段enabled为字符串false，公共上下文含session_id与合成device_id，无item_count/内容/key，状态不临时翻回true。v1.4当时NOT-RUN，v1.5由TC024-final有序回调与完整payload核销PASS；旧日志原缺证据保持历史。
- 最小补测真实步骤/数据：K6原值快照；合法旁物品与合成device_id、analytics=true；真实设置switch关闭，定向仅首主库setStorage一次失败，等终态核raw/UI/提示/事件0及旁exact；移除故障后同页实点重试，记录write-start→success-callback→reportEvent有序标签、字段与类型（session_id、合成device_id、enabled字符串false），随后一次原有普通使用动作无新统计。无需全清或重跑矩阵；wx事件受控拦截，零真实外发。字段日志仅合成值、不含真实key/device标识。
- 清理/依赖：E2原执行席最小补证已完成，两行核销PASS，原FAIL保留。等回调/写终态→解除注入→原存在位/类型/值恢复→cold exact及pending/unknown0，按公共协议归档原run。不得用清理失败、静态实现或已有事件名日志替代两项证据。

- v1.5补证事实：TC024-final首次关闭故障1，samePage、K6Exact、raw/UI checked=true，失败toast、该阶段event0；解除后真重试hold rawtrue/event0，write-success enter15/exit17→event19且唯一，回调与事件处rawfalse。payload实际含session_id/合成device_id/enabled字符串false，无item_count/业务内容/key；随后真实阈值7→15事件0，cold关闭且K6与动作结束状态一致。
- a3源文字更正：expiry PRD1393统一session_id、device_id，1395只豁免item_count；v1.4“仅device_id”缩窄错误保存在inputs/design-v1.4-before-supplement，本稿按完整源纠正，不加新FAIL/TC。受控reportEvent仅证客户端出口，非平台后台投递。
- 最小补证收尾：analytics-final-supplement-restoration 05:28:39+08，K6/extra精确、198源码/index不变、全部hooks解除、overview单栈、pending/unknown0；05:30 handoff控制器0/GUI释放。无新视觉门槛或真实外发。
- **v1.5修前历史门槛：FAIL**。a2/a3均PASS，原todo003及expiry004反例未修复，整TC仍FAIL；其余原生确认/坏源scan具体缺口保留。

## E2E-TC-review-025：读取/维护错误时禁止不完整备份

- **v1.6执行前基线：选中；整TC=NOT-RUN；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-025-T01、R15-025-T02、R15-025-T03、R15-025-T04、R15-025-L01、R15-025-L02、R15-025-Q01、R15-025-Q02、R15-025-Q03。原v1.5整TC=FAIL留历史；未列参数保原义务，不自动重跑。

- 追溯：expiry/F-07-AC-04；expiry/F-07-AC-12；适用P/IF：OF-01/02；IF-project-01/03/05/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P0；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-008、E2E-TC-review-009、E2E-TC-review-010、E2E-TC-review-023。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；主库/todo各坏/IO/恢复未完成；合成key与journal标记。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：各错误态经真实设置导出入口，核错误提示/重试且无可分享JSON；解除后备份新读完整；扫准备交付JSON及可分享日志中敏感字段，内部journal不得导出。
- 独立预期与断言：
  - **expiry/F-07-AC-04/a2（必需）**：读库错误/恢复未完拒绝假空备份，显示可恢复出口。
  - **expiry/F-07-AC-12/a1（必需贡献）**：维护日志与恢复原文不进导出，错误态不给假完整备份。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
- 证据方法/环境：真实导出入口、剪贴板/分享调用0或受控参数、前后数据及错误码；无外发。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**FAIL**；B App null/mixed及a4独立mixed过滤后成功，todo002/BV07 FAIL；ledger仅首次拒绝有效，恢复出口最小补证和合法独立导出未跑。
- **v1.2历史门槛：FAIL**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **todo/F-07-AC-03/a2（必需贡献）**：App备份遇整条null或null+合法任务不得过滤后成功；保全原数据或明确拒绝不完整导出 v1.2行状态=FAIL；旧a1合法导出由008证明；本次坏源反例独立保留。
  - **todo/F-07-AC-02/a1（必需贡献）**：本机合法3条经设置→独立导出页→真实复制，捕获JSON含全部3条与同id字段，不含识别密钥 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
  - **todo/F-07-AC-05/a1（必需贡献）**：独立合法JSON为存储同构version/tasks/updatedAt另加exportedAt，不重写数据时间或掉存量字段 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
  - **todo/F-07-AC-05/a2（必需贡献）**：独立JSON遇null/混合坏条不能输出删减数据还提示复制成功；原本地数据不改 v1.2行状态=FAIL；a2无payload不追认；纯null独立出口和合法3条仍补测，既有FAIL不抹除。
  - **expiry/F-07-AC-04/a3（必需贡献）**：ledger坏金额/日期拒导出后同页原导出按钮可再触发真实新读；源恢复合法后再点导出得到完整备份，无自动覆写 v1.2行状态=NOT-RUN；E批最小补证原按钮两次点击与同id源修正；不要求新增专名retry控件，不重复报ledger002。
- **v1.3历史门槛：FAIL**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：FAIL**。E1合法3条独立导出同构PASS；两ledger同页原按钮三次无动作新读，合法源修正仍拒、cold成功，expiry001；B坏源假完整todo002保留，纯null无copy不制造产物。
- **v1.5修前历史门槛：FAIL**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-026：体重单位意图与onShow往返

- **v1.6执行前基线：选中；整TC=BLOCKED（旧独立必需边界保留）；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-026-W01。原v1.5整TC=BLOCKED留历史；未列参数保原义务，不自动重跑。

- 追溯：project/F-01-A17；weight/F-02-AC-01；weight/F-02-AC-03；weight/F-02-AC-04；weight/F-02-AC-11；weight/F-03-AC-03；适用P/IF：P7/SA/LAY；IF-project-02/05/07；WT-P01/02/03；IF-project-05/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-004。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6偏好jin；新空、135斤、显式点kg、单位层取消；无key。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：真实体重新增逐组操作单位→日期/设置辅助往返触发onShow；输入135斤改公斤先取消再确认；核新表可用偏好而旧组不重置；135斤取消组、67.5kg辅助往返组各保存一次并新读67500g；无key点击说一句核灰态与零录音/请求。
- 独立预期与断言：
  - **project/F-01-A17/a2（必需贡献）**：体重单位子层取消先回原表单，原值不变。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **weight/F-02-AC-01/a1（必需贡献）**：真正新空表可刷新默认偏好，已有值/显式单位不被onShow重置。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **weight/F-02-AC-03/a1（必需贡献）**：67.5kg经onShow辅助往返数值单位成组保持，保存仍67500g。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **weight/F-02-AC-04/a1（必需贡献）**：135斤经单位取消/onShow往返后保存仍67500g且只1条。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **weight/F-02-AC-11/a1（必需）**：135斤改公斤弹二次确认并说明135将表示135公斤；取消数值/单位均保留。
  - **weight/F-03-AC-03/a1（必需）**：无key语音入口灰态并标需密钥；点击不申请麦克风、不发识别请求。
- 证据方法/环境：控件实际动作、数值/单位成组前后读数、确认文案与存储新读；无真实识别。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**BLOCKED**；C证据贡献及边界见下。
- **v1.2历史门槛：NOT-RUN**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **project/F-01-A29/a4（必需贡献）**：坏记录存在时真实设置/单位/内部提醒写不得顺带把坏条过滤落盘；解除后只提交该动作允许字段，其余业务对象原文保全 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
- **v1.3历史门槛：BLOCKED**。C026受控取消后135斤、已有67.5kg辅助往返各唯一67500g；显式空jin保持、未碰空表采用新偏好；真实单位sheet取消/选中、CV01原生文案/CV02无key灰态/CV06选中均已证，record/request=0。a6坏源真实单位写/cold保全完成；a5测试资产错选择器/createdAt类型已撤回。实际原生二次确认取消/确认仍缺。
- **v1.4历史门槛：BLOCKED**。既有有效实测与具体边界保留，D/E未新增替代本TC独立义务；当前断言见coverage。
- **v1.5修前历史门槛：BLOCKED**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-027：识别回填保护数值单位日期备注

- **v1.6执行前基线：本轮未选；v1.5整TC=PASS仅历史事实**。未选依据/扩测/原BLOCKED去向见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)，不作N/A或新PASS。

- 追溯：weight/F-02-AC-03；weight/F-03-AC-19；weight/F-03-AC-20；适用P/IF：WT-P01/02/03；IF-project-05/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-004、E2E-TC-review-026。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；135斤/昨天/手备注；空数值但显式点当前单位；备注主动删空；合成67.5kg今天另备注候选。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：真实表单→语音核对页（wx录音/响应受控）→编辑候选→确认回填→onShow/设置往返→保存读克。逐组核未触碰空字段可补，已有/显式组整组保留；备注删空、显式今天、取消选择正反控；模拟from=home核对直接保存失败留候选及来源→重试只1条；另from=add表单保存失败再回填/重试，保输入意图。
- 独立预期与断言：
  - **weight/F-02-AC-03/a1（必需贡献）**：67.5kg受控候选回填经onShow后保存为67500g；已有135斤不被候选覆盖。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **weight/F-03-AC-19/a1（必需）**：已有135斤、手选昨天及备注，确认67.5公斤/今天/另备注候选后整组原值保留；未触碰空字段可补。
  - **weight/F-03-AC-19/a2（必需）**：显式点当前单位、手动删空备注、显式选今天均保意图；取消选择不产生意图；保存失败/重试/onShow不解除保护。
  - **weight/F-03-AC-20/a1（必需贡献）**：直接保存失败留核对候选/来源，重试成功仅1条。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
- 证据方法/环境：真实核对确认与原表单可见值、单位/日期意图记录及同id克值；受控候选不冒充AI成功。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**PASS**；C证据贡献及边界见下。
- **v1.2历史门槛：NOT-RUN**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- **v1.3历史门槛：PASS**。C027九变体真实输入/核对/确认/保存，wx录音/响应受控且0外发：已有组、未触碰、显式当前jin、删空备注、显式今天、单位sheet取消、from=add失败后再回填、from=home失败留review/来源并唯一重试、取消在途旧回调均完成；B020补新会话/清理边界。任意系统picker不属于该已证取消选择。
- **v1.4历史门槛：PASS**。既有有效实测与具体边界保留，D/E未新增替代本TC独立义务；当前断言见coverage。
- **v1.5修前历史门槛：PASS**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-028：四新增取消及体重多来源连续操作

- **v1.7当前增量**：新增P1/必需/高风险/非冒烟R15-028-T01（NOT-RUN），映射原project/F-01-A17/a1及新增todo/F-01-AC-15/a1。cross-source-cancel按无草稿总览输入取消→以后tab滚动列表再入/明示继续同稿/取消→总览再入同稿完整三段；empty-cancel为独立空态手填输入取消/重开。均核来源pageId/tab/scroll、真实input.value、继续草稿提示、零业务写/不新增；会话链不seed/删草稿。继承K6恢复，焦点仍030旧缺口。

- **v1.6执行前基线：选中；整TC=BLOCKED（旧独立必需边界保留）；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-028-W01。原v1.5整TC=FAIL留历史；未列参数保原义务，不自动重跑。

- 追溯：project/F-01-A17；project/F-01-A35；weight/F-02-AC-22；适用P/IF：P7/SA/LAY；IF-project-02/05/07；WT-P01/02/03；IF-project-05/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-001、E2E-TC-review-004。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；总览scrollTop已记；四新增空/填两态；weight home/list/stats/edit来源、todo栈外草稿。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：四快捷逐个空/填取消；日期/单位/识别子层先返回再退出；重开todo核草稿。体重从首页/滚动列表/统计/详情编辑分别进新增或编辑，辅助返回后取消；新建核空/今日/偏好；另逐个由待办/记账/体重页面点击设置，核对应分组后真实返回，tab/滚动/草稿保持；保存来源按对应规则另交29。
- 独立预期与断言：
  - **todo/F-01-AC-15/a1（v1.7新增、必需）**：总览填后取消、列表再入取消、总览再入均明确继续同一会话草稿、回来源tab/原滚动、不新增；按第84–85行核空态手填取消返回并恢复同稿。
  - **project/F-01-A17/a1（必需）**：四快捷空表/已填未保存取消均回原总览实例及滚动；无业务写入；todo草稿可重开。
  - **project/F-01-A17/a2（必需贡献）**：四模块日期/单位/识别子层先关，再次返回才取消表单。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **project/F-01-A35/a1（必需贡献）**：逐个待办/记账/体重设置进入其分组并返回原tab/滚动/草稿，不跳expiry。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **weight/F-02-AC-22/a1（必需）**：列表滚动→新增→语音辅助返回同表单保输入，取消回来源；再新增为空/今日/偏好单位。
- 证据方法/环境：真实导航/原生返回、pageId与scrollTop、四库零增；焦点另交30，不能用页面返回替代焦点。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**FAIL**；C证据贡献及边界见下。
- **v1.2历史门槛：NOT-RUN**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- **v1.3历史门槛：FAIL**。C028八组四快捷空/填取消保原pageId/scroll及零写、三设置组返回、三模块识别层与weight语音/单位层、home/空list/stats可达链均正证。非空24条list滚动500无新增入口由完整控件树+实际路由证明（weight-002，CV03只判画面）；日期picker子层仍BLOCKED，焦点另030。
- **v1.4历史门槛：FAIL**。既有有效实测与具体边界保留，D/E未新增替代本TC独立义务；当前断言见coverage。
- **v1.5修前历史门槛：FAIL**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-029：体重编辑/失败/连点与来源落库

- **v1.6执行前基线：选中；整TC=NOT-RUN；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-029-W01、R15-029-W02、R15-029-W03、R15-029-W04、R15-029-W05、R15-029-W06、R15-029-W07。原v1.5整TC=FAIL留历史；未列参数保原义务，不自动重跑。

- 追溯：project/F-01-A21；project/F-01-A27；project/F-01-A30；weight/F-02-AC-01；weight/F-02-AC-16；weight/F-02-AC-17；weight/F-02-AC-19；weight/F-02-AC-22；weight/F-02-AC-23；适用P/IF：P7/SA/LAY；IF-project-02/05/07；WT-P01/02/03；IF-project-05/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-004、E2E-TC-review-028。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；voice来源原记录含rawText/createdAt；历史日与今日；一次写失败。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：详情编辑改日期/数值先取消；再编辑首写失败保字段→解除后双击保存→详情/列表定位；核同id/source/rawText/createdAt和edited；再新建无残留。home/list/stats/overview来源分别保存合法记录并核返回规则与总览更新。
- 独立预期与断言：
  - **project/F-01-A21/a2（必需贡献）**：体重新增写失败留字段与来源，无假成功/新增，解除后只1条。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **project/F-01-A27/a2（必需贡献）**：体重编辑成功后返回总览，新克值和业务日期已经更新。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **project/F-01-A30/a1（必需贡献）**：体重编辑后总览读取新数值/日期且不改单位。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **weight/F-02-AC-01/a1（必需贡献）**：编辑退出后再新建不带旧编辑值/日期/单位。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **weight/F-02-AC-16/a1（必需）**：落盘失败留全部已填内容和来源，提示重试；再次保存仅1条。
  - **weight/F-02-AC-17/a1（必需）**：连点保存仅1条，保存中禁用。
  - **weight/F-02-AC-22/a2（必需）**：列表来源保存定位新记录；总览来源保存按规则回体重首页。
  - **weight/F-02-AC-23/a1（必需）**：语音记录编辑取消零提交；再编辑保存只改该id，source/rawText/createdAt保留且edited=true。
  - **weight/F-02-AC-23/a2（必需）**：编辑后按新日期定位，详情按来源返回；新建不残留编辑。
- 证据方法/环境：真实表单/详情/列表+同id新读，rawText仅合成；每组新增/修改集合对账。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**FAIL**；C证据贡献及边界见下。
- **v1.2历史门槛：NOT-RUN**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **project/F-01-A21/a3（必需贡献）**：四模块坏源下不以新增偷偷覆盖原库；解除读故障后仅新增1条；新增首写失败后下一合法写与冷读保其他对象原值 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
- **v1.3历史门槛：FAIL**。C029-a1/a2/a7合法语音记录编辑取消零写、真改昨天→今天及数值、失败→下次单位写→重试保id/source/rawText/createdAt/edited/旁记录、冷新表无残留；四可达来源失败留稿/唯一保存及落点正确。a4 saving=true但disabled=false为weight-003，连点仍一pending/一记录，不报重复写。a5/a6体重新增坏源扩参完成，可核销004；mixed-null编辑因home loadError无目标入口仍BLOCKED，非空list新增待weight-002修复。

- v1.3正式纳入C探索备注边界（原P1/必需/非冒烟，高风险依据为同表单字段保护及唯一持久化；不是新增TC，049未使用）：
  - **weight/F-02-AC-19/a1（必需）**：新增50字可接受；51/60字应停50并提示且数值/单位/日期不变；编辑同表单也守上限。当前FAIL：EXP-C-11/12及EXP-C-note60-confirm-check证明50可保存、51/60保超长并禁保存；weight-004。零落库/无丢失正证保留；未实际保存超长，不称已尝试无效保存。
  - **weight/F-02-AC-19/a2（必需）**：用户删空/改至50字后错误消除、可保存；新增唯一且冷读备注一致；编辑保存仅改同id备注、其他字段保留，取消零提交。当前NOT-RUN；输入可保存不等于实际落库。
- E最小续测前置/数据：继承K6与本机对象归属；合法67.5kg/今日；中文“测”组成50/51/60字，编辑合法替换用“新”组成50字以与原值区分（UTF-16无歧义）；一条TR19-E-029-note目标和一条合法旁记录，留原id/source/rawText/createdAt/日期/克值基线。真实总览/详情入口，wx存储新读，零外部识别。
- E真实步骤及预期：①新表填50字→保存一次→真实首页/冷读同一67500g记录note精确50字且仅增一条；②独立新表依次51/60字核截断/提示与其他字段不变（当前反例保留，修复后回原复现），用户删空核错误消失/可保存→保存→冷读note为空且唯一；③从①同id详情编辑输入60字核同上限→取消核零提交；再编辑超长后用户替换为“新”组成的合法50字→保存→冷读只改目标备注、旁记录及元字段保持。记录每次真实控件值/提示/disabled与原文对账，不直接setData或调用handler；无需新增语音组合或重跑全部C。
- E依赖/清理：a1既有FAIL不因合法保存而改PASS；编辑边界与a2独立合法操作可先行。按公共协议等待写终态、解除注入、恢复K6原存在位/原值并冷读exact；若同范围新反例扩大到共用新增/编辑保护字段，向root报新证据再调整样本，不自行扩TC。
- **v1.4历史门槛：FAIL**。E1 AC19/a2已完成50/删空0唯一保存cold、同id60取消/不同50合法保存保元字段与旁记录；a1不截断及saving未禁用仍FAIL。非空list/mixed编辑原入口缺口继续。
- **v1.5修前历史门槛：FAIL**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-030：总览快捷返回控件级焦点

- **v1.6执行前基线：本轮未选；v1.5整TC=BLOCKED仅历史事实**。未选依据/扩测/原BLOCKED去向见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)，不作N/A或新PASS。

- 追溯：project/F-01-A17；适用P/IF：P7/SA/LAY；IF-project-02/05/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测（AD017）；case_priority=P1；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-028。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6只读；四快捷分别获得可读控件焦点；总览有滚动。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：用经校准的读屏/可访问树定位发起快捷→打开新增→空/填取消（子层先关）→在任何新点击前读取当前控件名/焦点；四快捷独立记录。
- 独立预期与断言：
  - **project/F-01-A17/a3（必需）**：返回后焦点回对应发起快捷，须控件级可观察证据。
- 证据方法/环境：真实可访问控件级焦点读数/播报+原入口，AXWebArea或页面ID不能证明按钮焦点。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：BLOCKED：现场工具尚无已校准控件焦点证据；执行席探测可读性，仍不可得转用户设备/读屏协助。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：BLOCKED**。保持控件级焦点证据缺口；尚未执行新的可读性校准。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**BLOCKED**；C证据贡献及边界见下。
- **v1.2历史门槛：BLOCKED**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- **v1.3历史门槛：BLOCKED**。C030四快捷返回后下次点击前实际校准过，工具只得控件属性/名称而无可验证焦点；不以页面ID或AXWebArea代签。
- **v1.4历史门槛：BLOCKED**。既有有效实测与具体边界保留，D/E未新增替代本TC独立义务；当前断言见coverage。
- **v1.5修前历史门槛：BLOCKED**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-031：四卡独立计算与状态变化回总览

- **v1.6执行前基线：选中；整TC=BLOCKED（旧独立必需边界保留）；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-031-M01。原v1.5整TC=BLOCKED留历史；未列参数保原义务，不自动重跑。

- 追溯：project/F-01-A21；project/F-01-A25；project/F-01-A26；project/F-01-A27；project/F-01-A30；weight/F-02-AC-15；适用P/IF：P7/SA/LAY；IF-project-02/05/07；WT-P01/02/03；IF-project-05/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-002、E2E-TC-review-003、E2E-TC-review-004、E2E-TC-review-007。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：K6；账10/20/10000分、昨日50分；todo2今日/1逾期/1无日/1未来/1完成；体重0/1/多条含历史晚补记。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：经真实入口切历史月/单位/筛选→回总览核独立预期；完成/撤销、编辑/删除、清除已完成、局部/全清、重置演示后逐次返回；每次用存储新读计算对照，不沿用截图固定数。
- 独立预期与断言：
  - **project/F-01-A21/a1（必需贡献）**：四模块已提交状态经真实返回总览后均显示当前数据。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **project/F-01-A25/a1（必需）**：今日10分+20分支出、10000分收入显示¥0.30/¥100.00及3笔；昨天及月筛选不影响。
  - **project/F-01-A26/a1（必需贡献）**：日期/状态分组独立重算：无日、未来、已完成不入今日未完成数与逾期数。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **project/F-01-A27/a1（必需）**：按业务date与同日createdAt取最近两条；历史晚补记不冒充最新；0条无0体重，1条无差值。
  - **project/F-01-A27/a2（必需贡献）**：克先相减再转kg/jin；切单位及删除后总览立即与新数据一致。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **project/F-01-A30/a1（必需贡献）**：补足删除、完成/取消完成、重置演示与四卡刷新；总览不反写筛选/单位/记录。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **weight/F-02-AC-15/a1（必需贡献）**：历史补记按业务日期，不冒充今日体重。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
- 证据方法/环境：同一业务日D、同id全量数据与四卡截图；独立算式：支出(10+20)/100、kg差(67300-67500)/1000=-0.2；斤=-0.4。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**BLOCKED**；C证据贡献及边界见下。
- **v1.2历史门槛：NOT-RUN**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- v1.2新增必需贡献（完整组合见coverage；每行本TC只执行其所属模块/动作，不冒称替代其他TC）：
  - **project/F-01-A30/a2（必需贡献）**：坏源恢复后完成/撤销/取消完成/清除已完成，四卡与当前同id新读一致，不潜伏丢其他对象 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
  - **project/F-01-A29/a4（必需贡献）**：坏记录存在时真实设置/单位/内部提醒写不得顺带把坏条过滤落盘；解除后只提交该动作允许字段，其余业务对象原文保全 v1.2行状态=NOT-RUN；按对应TC真实入口执行；不以旧PASS代签。
- **v1.3历史门槛：BLOCKED**。C031-reconciled-checks 21时点全匹配（20个031+029-a7），按原PRD日历计算；原6处物品active oracle错误保留为测试资产更正。完成/撤销/取消完成、受控删除/局部全清/演示48项加载移除、坏todo修正后聚合、坏weight单位写及修正冷恢复、历史120斤不替今日67300g均正证。删除/清除/清理确认仍受控，原生链未证；a2相关其他TC参数不被本TC代签。
- **v1.4历史门槛：BLOCKED**。C21+E2另21实际overview时点按独立规则可用卡匹配，E1各动作贡献保留；误名home排除，坏todo错误态归017而非用归一数抵销。原生确认缺，不代签各数据保全FAIL。
- **v1.5修前历史门槛：BLOCKED**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-032：压缩不达标/非法目标/测量失败

- **v1.6执行前基线：本轮未选；v1.5整TC=PASS仅历史事实**。未选依据/扩测/原BLOCKED去向见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)，不作N/A或新PASS。

- 追溯：kit/F-02-AC-03；kit/F-03-AC-01；kit/F-03-AC-02；适用P/IF：KIT-P01/02/03/06/08；IF-project-08（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P0；必需验收=是；风险：高：假达标/保存错误文件；P0图片内核。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-005。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：IMG；真实不可压到200KB样图；目标9/10/200/5000/5001/小数/非数；受控quality测量600/600/180KB。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：真实压缩页各目标操作；真实难压图最多5次仍不达标；受控测量组0.9/0.75=600KB、0.6=180KB目标200；另fileInfo fail/0/NaN；检查实测值、建议与保存可用性。
- 独立预期与断言：
  - **kit/F-02-AC-03/a1（必需）**：压不到200KB时显示实测最接近值及建议，不显示已压到200KB；最多5次。
  - **kit/F-03-AC-01/a1（必需贡献）**：达标/未达标两类均显示实测值；受控计数分支和真实难压分支分别留证。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **kit/F-03-AC-02/a1（必需）**：压不到目标含实测值与下一步建议，不含已压到字样；失败测量不当0KB成功。
- 证据方法/环境：真实产物组与受控测量组分行，次数及path/bytes；模拟600/180不能证明真实压缩率，非法目标必须就地提示。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**NOT-RUN**；原执行事实及其具体缺口继续有效。
- **v1.2历史门槛：NOT-RUN**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- **v1.3历史门槛：NOT-RUN**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：PASS**。D真实难压5次2136053bytes/2086KB、受控600/600/180三次、非法目标/测量fail0NaN均完成，DV01–03 PASS。005原生选择器与040相册独立。
- **v1.5修前历史门槛：PASS**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-033：压缩换图/改目标/迟到与失效文件

- **v1.6执行前基线：本轮未选；v1.5整TC=PASS仅历史事实**。未选依据/扩测/原BLOCKED去向见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)，不作N/A或新PASS。

- 追溯：kit/F-03-AC-01；适用P/IF：KIT-P01/02/03/06/08；IF-project-08（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P0；必需验收=是；风险：高：迟到结果错配用户对象。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-005。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：IMG A/B；旧测量回调hold；已测产物path；保存前删除仅本次产物。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：生成A时hold结果→换B/改目标→释放旧回调；离页后放旧回调；新结果显示后点击保存捕获参数，再令该path失效点击保存；核不保存旧产物/假达标且预览保留提示重新生成。
- 独立预期与断言：
  - **kit/F-03-AC-01/a1（必需贡献）**：换图/目标/迟到/失效path不显示或保存错误旧产物。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
- 证据方法/环境：真实控件、受控异步边界与真实path存在位；保存出口受控；不得重导出未测另一path后当成功。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**NOT-RUN**；原执行事实及其具体缺口继续有效。
- **v1.2历史门槛：NOT-RUN**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- **v1.3历史门槛：NOT-RUN**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：PASS**。D真实canvas后的受控测量hold，换目标/图/离页旧回调无效且旧文件删除；同path保存，删产物后拒存并提示再压，PASS仅客户端边界。
- **v1.5修前历史门槛：PASS**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-034：拼图数量总高与比例边界

- **v1.6执行前基线：本轮未选；v1.5整TC=PASS仅历史事实**。未选依据/扩测/原BLOCKED去向见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)，不作N/A或新PASS。

- 追溯：kit/F-04-AC-03；kit/F-04-AC-04；适用P/IF：KIT-P01/02/03/06/08；IF-project-08（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：中：规模边界/坐标缩放导致裁切或白屏。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-006。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：IMG 20图；宽1000→640的四角标；小宽非方；合成高度8000/8001规划。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：真实逐次添图至20核禁添加→尝试再添；1张允许且提示；选组合使总高8000再8001核保存状态；输出可行组读取文件尺寸/四角比例；源路径失效另测保页面可恢复。
- 独立预期与断言：
  - **kit/F-04-AC-03/a2（必需贡献）**：小宽/非方及8000高边界实际产物统一比例、无裁切。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
  - **kit/F-04-AC-04/a1（必需）**：20张禁继续添加；总高8000可处理，8001拦截且保存不可用、给分批说明。
- 证据方法/环境：真实预览/文件、按钮点击与无保存调用；rect/图像像素测尺寸，不仅看canvas调用参数。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**NOT-RUN**；原执行事实及其具体缺口继续有效。
- **v1.2历史门槛：NOT-RUN**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- **v1.3历史门槛：NOT-RUN**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：PASS**。D1→10→20禁添，真100×8000/47758bytes、8001禁存分批提示，小宽32×19/大640×384和失效源恢复；DV04–06+文件几何完整。
- **v1.5修前历史门槛：PASS**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-035：九格真实文件与逐格失败继续

- **v1.6执行前基线：选中；整TC=NOT-RUN；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-035-I01、R15-035-I02、R15-035-I03、R15-035-I04。原v1.5整TC=FAIL留历史；未列参数保原义务，不自动重跑。

- 追溯：kit/F-04-AC-01；kit/F-04-AC-02；适用P/IF：KIT-P01/02/03/06/08；IF-project-08（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：中：单失败截断整批、汇总说谎。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-006。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：IMG带1–9和四角标的非整除尺寸图；相册API受控成功/第1或3失败/全败。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：真实九宫格3×3→看序号→导出全部；wx相册保存出口按场景返回普通系统失败；核每次仍9调用、文件按行优先内容/命名、8/1或0/9准确汇总；全成9/0不能说无可保存；保留预览。
- 独立预期与断言：
  - **kit/F-04-AC-01/a1（必需）**：3×3切图预览可见1–9行优先序号，真实导出文件顺序/命名对应，比例/余数不变形。
  - **kit/F-04-AC-02/a1（必需）**：9张第3张受控系统失败仍尝试余下，汇总8成1败并说明原因；全成/全败也准确。
- 证据方法/环境：真实canvas9文件、文件名/像素边界、受控保存回调与实际汇总；不声称设备相册落地。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**NOT-RUN**；原执行事实及其具体缺口继续有效。
- **v1.2历史门槛：NOT-RUN**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- **v1.3历史门槛：NOT-RUN**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：FAIL**。D九格实际本地参数名跨批work序号，不按1–9→kit001；九文件内容/小标号DV07–09与尺寸余数通过，四失败组合9调用/汇总正确；真相册另040。
- **v1.5修前历史门槛：FAIL**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-036：相册拒绝客户端出口与权限请求时点

- **v1.6执行前基线：选中；整TC=BLOCKED（旧独立必需边界保留）；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-036-I01。原v1.5整TC=BLOCKED留历史；未列参数保原义务，不自动重跑。

- 追溯：kit/F-02-AC-04；适用P/IF：KIT-P01/02/03/06/08；IF-project-08（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：高：权限处理与用户图片保存结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-005、E2E-TC-review-035。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：IMG；wx.saveImageToPhotosAlbum受控permissionDenied，另system fail；openSetting spy透传需可安全调用。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：真实入图片/拼图页与选图生成，核未保存前零写相册授权；保存触发拒绝→核文案/预览→真实去设置按钮只触发一次；系统失败另组文案不同；切图拒绝时已尝试/未尝试数如实。
- 独立预期与断言：
  - **kit/F-02-AC-04/a1（必需）**：受控权限拒绝显示独立文案+去设置且保预览，系统失败不同；实际点击去设置仅调一次入口。
- 证据方法/环境：真实按钮、受控错误边界、设置入口调用与预览截图；不会证明系统授权本身。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**NOT-RUN**；原执行事实及其具体缺口继续有效。
- **v1.2历史门槛：NOT-RUN**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- **v1.3历史门槛：NOT-RUN**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：BLOCKED**。D受控拒绝/普通失败文案、预览及1失败8未尝试已证，DV10/11 PASS；showModal回调重放只证openSetting1，真实原生去设置点击仍缺。
- **v1.5修前历史门槛：BLOCKED**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-037：图片临时文件精确清理

- **v1.6执行前基线：选中；整TC=NOT-RUN；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-037-I01、R15-037-I02、R15-037-I03。原v1.5整TC=PASS留历史；未列参数保原义务，不自动重跑。

- 追溯：kit/F-02-AC-05；适用P/IF：KIT-P01/02/03/06/08；IF-project-08（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：中：共享清理误删/残留图片。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-005、E2E-TC-review-006、E2E-TC-review-035。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：IMG；页面前临时目录路径清单；只标记本次产物。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：真实图片/长图/九格各生成→重复导出→离页；从文件系统读取本次产物存在位和目录差额，核清理差额等于本次创建数量，原合成源与其他文件保留。
- 独立预期与断言：
  - **kit/F-02-AC-05/a1（必需）**：离页与连续再导出只清理本次临时文件；临时目录新增差额归零，原文件不删。
- 证据方法/环境：文件清单/摘要与真实离页时间线；不得对整个临时目录做粗暴清空。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**NOT-RUN**；原执行事实及其具体缺口继续有效。
- **v1.2历史门槛：NOT-RUN**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- **v1.3历史门槛：NOT-RUN**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：PASS**。D三工具各两次导出离页共44路径不存在、usr14/work0/tmp99原清单exact，判定先于席位手工清理，合成源保留。
- **v1.5修前历史门槛：PASS**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-038：图片本地处理与公共导出契约静态核销

- **v1.6执行前基线：选中；整TC=NOT-RUN；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-038-I01。原v1.5整TC=PASS留历史；未列参数保原义务，不自动重跑。

- 追溯：kit/F-02-AC-01；kit/F-03-AC-05；适用P/IF：KIT-P01/02/03/06/08；IF-project-08（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：高：图片隐私/公共出口；静态约束可直接核验。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-005、E2E-TC-review-006。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：源码冻结清单；运行network只读观察；无写。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：定向核img/collage/kit-img实际传递与依赖链：wx.request/uploadFile/ai调用为零；尺寸格式/水印真实导出记录同saveToAlbum出口。静态扫描逐文件给命令/行；与5/6/39网络观察互证。
- 独立预期与断言：
  - **kit/F-02-AC-01/a1（必需）**：压缩/拼图及共用图片链路源码零wx.request/uploadFile/识别调用；运行不触发这些网络动作。
  - **kit/F-03-AC-05/a1（必需贡献）**：静态核三工具实际调用链共用saveToAlbum，压缩运行出口与005互证。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
- 证据方法/环境：静态约束专用源码证据+当前快照；不跑npm/构建/单测/变异门禁，不把静态核对当相册PASS。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**NOT-RUN**；原执行事实及其具体缺口继续有效。
- **v1.2历史门槛：NOT-RUN**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- **v1.3历史门槛：NOT-RUN**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：PASS**。D限定13文件静态闭包无业务网络/AI调用，当前运行零外发、共同saveToAlbum与真实产物path互证；不外推相册落地。
- **v1.5修前历史门槛：PASS**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-039：共享图片管线尺寸格式与水印影响冒烟

- **v1.6执行前基线：选中；整TC=NOT-RUN；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-039-I01、R15-039-I02、R15-039-I03。原v1.5整TC=FAIL留历史；未列参数保原义务，不自动重跑。

- 追溯：kit/F-03-AC-03；kit/F-03-AC-04；kit/F-03-AC-05；适用P/IF：KIT-P01/02/03/06/08；IF-project-08（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：中：kit-img公共导出改动影响两个同管线工具。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-005。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：IMG透明PNG四角图、平铺文本TR19不超过20字。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：百宝箱尺寸格式→选透明PNG→转JPEG生成→读实际白背景/界面填白提示；水印→平铺TR19→生成→读逐行错位；分别保存至受控相册出口核参数来自该实际产物。
- 独立预期与断言：
  - **kit/F-03-AC-03/a1（必需）**：透明PNG转JPEG真实产物背景白且无黑边，界面显示填白提示。
  - **kit/F-03-AC-04/a1（必需）**：水印平铺真实产物有逐行错位，保持预览与导出一致。
  - **kit/F-03-AC-05/a1（必需贡献）**：尺寸格式/水印运行保存出口确实传入刚生成的产物path。本TC仅证明此子场景；完整断言须coverage所列组合TC全部满足。
- 证据方法/环境：真实文件与单判据图片读取：白底/无黑边、逐行错位分开判；截图+文件像素；无相册落地。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**NOT-RUN**；原执行事实及其具体缺口继续有效。
- **v1.2历史门槛：NOT-RUN**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- **v1.3历史门槛：NOT-RUN**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：FAIL**。D完整运行控件仅9单点无平铺→kit002；DV15只证缺入口画面、DV16现单点不达错位FAIL，未声称平铺生成。JPEG白底/黑边/提示DV12–14 PASS，a1取证污染后a2有效单点导出。
- **v1.5修前历史门槛：FAIL**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-040：真实设备相册拒绝授权及图片落地

- **v1.6执行前基线：本轮未选；v1.5整TC=BLOCKED仅历史事实**。未选依据/扩测/原BLOCKED去向见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)，不作N/A或新PASS。

- 追溯：kit/F-02-AC-04；kit/F-04-AC-02；适用P/IF：KIT-P01/02/03/06/08；IF-project-08（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：③独有（真实系统边界）；case_priority=P1；必需验收=是；风险：高：相册授权与成品交付必需真实证据。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-005、E2E-TC-review-006、E2E-TC-review-035、E2E-TC-review-036。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：用户授权测试设备/测试相册；仅合成图片；9格结果；保存次数按一次9格+单图/长图各1上限11。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：设备实际打开同版本→图片生成→拒绝相册权限→去设置授权→再保存核系统相册同图片；九格逐张系统回调及相册文件对账，普通失败可受控复核但真实成功落地必须现场证据；收尾仅删除本轮11张测试图。
- 独立预期与断言：
  - **kit/F-02-AC-04/a2（必需）**：真实设备拒绝/去设置/再授权后保存，系统权限及实际相册行为符合承诺。
  - **kit/F-04-AC-02/a2（必需）**：真实系统相册按序落地；真实普通失败/权限拒绝的结果与汇总一致，未尝试量如实。
- 证据方法/环境：设备/系统/基础库/构建身份、权限弹窗与去设置操作、相册实际文件/尺寸/顺序；必须合法设备授权。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：BLOCKED：本轮尚无实际设备/真实相册操作授权；由用户侧提供受控设备执行或完整版本化记录，不能改N/A。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：BLOCKED**。保持真实设备相册授权/操作证据缺口。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**BLOCKED**；原执行事实及其具体缺口继续有效。
- **v1.2历史门槛：BLOCKED**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- **v1.3历史门槛：BLOCKED**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：BLOCKED**。D仅前提登记；缺真实设备/版本/相册明确授权，TC040-device-checklist待回收，建议11图不是授权事实。
- **v1.5修前历史门槛：BLOCKED**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-041：真实识别与清理后回填外部补证

- **v1.6执行前基线：本轮未选；v1.5整TC=BLOCKED仅历史事实**。未选依据/扩测/原BLOCKED去向见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)，不作N/A或新PASS。

- 追溯：expiry/F-07-AC-14；todo/F-07-AC-10；适用P/IF：OF-01/02；IF-project-01/03/05/07；TP-02/03；IF-project-04/06/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：③独有（真实服务边界）；case_priority=P1；必需验收=是；风险：高：持久数据/旧会话错误可导致静默丢失或错误业务结果。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-020、E2E-TC-review-027。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：合法授权AI key与真实网络/录音设备；仅合成短语，不记录凭据；每模块成功/迟到各1次最多8请求。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：在授权设备从四模块实际入口发起识别→保留一次正常回填正控→另次在途清理后响应→核原表单无旧回填、业务不增；体重67.5kg/135斤的确认保存需新读克。
- 独立预期与断言：
  - **todo/F-07-AC-10/a4（必需）**：真实服务在途识别于局部清空后不可回填（AD016真实边界）；失败/取消仍保该会话有效性。
  - **expiry/F-07-AC-14/a2（必需）**：真实服务迟到结果于全清成功后不可回填四模块（AD016真实边界）。
- 证据方法/环境：真实服务请求/结果及回调时间、原入口/表单新读；脱敏密钥/录音原文，流程门槛不虚构识别率。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：BLOCKED：AI key不存在且付费请求/真实录音尚未授权；本条作为AD016真实边界必需补证保留，受控20/27不替代。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：BLOCKED**。保持合法真实识别凭据及授权边界缺口；受控客户端不替代。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**BLOCKED**；C证据贡献及边界见下。
- **v1.2历史门槛：BLOCKED**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- **v1.3历史门槛：BLOCKED**。C041仅核真实环境无key、无合法录音/真实识别/付费预算前提，record/request=0；建议最多8请求并非授权或完整预算。客户端模拟通过不代真实服务。
- **v1.4历史门槛：BLOCKED**。既有有效实测与具体边界保留，D/E未新增替代本TC独立义务；当前断言见coverage。
- **v1.5修前历史门槛：BLOCKED**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-042：体重保存按钮可见几何与可操作

- **v1.6执行前基线：选中；整TC=NOT-RUN；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-042-W01。原v1.5整TC=PASS留历史；未列参数保原义务，不自动重跑。

- 追溯：weight/F-02-AC-20；适用P/IF：WT-P01/02/03；IF-project-05/07（具体风险适用范围见计划，非全部平台风险均已验证）。view取对应源AC与实际步骤；相册无业务页面view不另造。
- 重验档：全量补测；case_priority=P1；必需验收=是；风险：中：受影响数字键/单位标识/吸底布局可能挡住主操作。
- 冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）；依赖：E2E-TC-review-004。依赖仅约束对应业务支路，独立步骤可继续。
- 角色/前置/数据：375×812视口；合法数值；原型mp-weight-add同状态；K6。对象归属本机测试用户；K6/IMG准备和清理按公共执行协议逐项执行。
- 真实步骤：真实体重新增填合法值→不滚动截屏并取保存按钮与视口rect→点击一次核实际保存；子判据只判按钮可见位置，功能写入由4/29交叉支持。
- 独立预期与断言：
  - **weight/F-02-AC-20/a1（必需）**：375×812视口保存按钮可见；无需先滚动即可点击合法保存。
- 证据方法/环境：截图交视觉席只判保存按钮外观可见；几何由rect复核，交互真实点击与新读；不能凭图片判可点击。
- 视觉基准：`prototype/index.html` 2026-11-06-4修订1的同入口同状态；各模块prototypes/design-direction.md、design-tokens.md。颜色/图片/形态实际读图；遮挡/截断先待几何复核，rect与交互分开；详计划视觉单判据表。
- ②追溯：开发T-review-001相关CR/DQ与handoff索引；仅风险/数据路径参考，**本条采信候选=无**，本轮必须新执行。开发AD016/017未闭合按实际边界补证。
- 初始状态：NOT-RUN：设计完成，待执行席新run。异常处理/精确恢复/结果路径按公共执行协议；不能以②PASS替代。
- **v1.1历史检查点：NOT-RUN**。本检查点尚未执行，原必需参数和依赖全部保留。 来源：[coverage](coverage.md)；逐断言状态以coverage为准。
- 截至v1.3原范围执行状态：**PASS**；C证据贡献及边界见下。
- **v1.2历史门槛：NOT-RUN**。按全部必需贡献核销，具体可执行段与阻塞段分开。
- **v1.3历史门槛：PASS**。C042 scroll0下rect(131,598)-(359,654)在window721内，375×812界面真点后唯一67500g；CV05-R1原图独立PASS。原CV05因卡写135斤但画面/运行67.5kg而inconclusive，纠正卡复用同图，不作新截图/新TC。
- **v1.4历史门槛：PASS**。既有有效实测与具体边界保留，D/E未新增替代本TC独立义务；当前断言见coverage。
- **v1.5修前历史门槛：PASS**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-043：记账详情编辑、坏日期修正及失败后写

- **v1.6执行前基线：选中；整TC=NOT-RUN；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-043-L01、R15-043-L02。原v1.5整TC=BLOCKED留历史；未列参数保原义务，不自动重跑。

- 追溯：ledger/F-01-AC-09；ledger/F-02-AC-11；ledger/F-02-AC-13；ledger/F-02-AC-20；project/F-01-A30；P/view/IF：LP-01/02/03；IF-project-05/07；mp-ledger-home / mp-ledger-stats / mp-ledger-add / mp-ledger-entry-detail。源版本与v1.2计划一致，expiry写失败公共依据prd§6.5:680；不从实现倒推预期。
- 重验档：全量补测；case_priority=P1；必需验收=是；冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）。风险及依据：P1高风险：编辑失败若先改内存会在下一设置写中静默落盘；日期伪空使坏记录不可修复。
- 角色/归属：同一本机安装实例用户，TR19-E-043-A/B不同业务id，禁止跨对象误修改；无账号/租户。前置先核198源码与原运行工程、K6/历史键精确快照和无pending。
- 数据：账A为语音source、固定id/rawText/createdAt、12345分；账B为不同id合法旁记录；当前月及上一月/分类来源各一组；另A.date=not-a-date或2026-02-30坏日期与合法B。analytics=false、真实网络出口禁出。
- 真实步骤（每个独立故障参数重新准备并登记，连续操作链中不重置）：
  1. 总览→记账首页→A详情（另一组从历史月/分类统计→A详情），记录来源筛选/滚动与A/B原文；点编辑改金额，真实取消→同id详情→来源，核原账完全不变。
  2. 再编辑A；设置一次主库wx.setStorage fail，实点保存；核可见失败/字段保留与磁盘A/B、prefs原值。解除故障，另从真实设置修改免打扰后冷读，失败编辑不能随第二写落盘；重新进入编辑并真实重试，只更新A。
  3. 正常保存语音账金额及日期/分类，核id/source/rawText/createdAt保留、edited=true、无第二条、详情与来源筛选正确；可见“已修改”及筛选变空出口另取证。
  4. 坏日期组从真实列表查日期未知/修正入口；若仍缺，记录ledger002依赖BLOCKED，不绕页handler或改data。修复基线具备入口后按同id修正，再回来源与总览核日期/月聚合与B。
- 独立可观察断言（多TC组合只贡献本条实际模块/动作）：
  - **ledger/F-01-AC-09/a2（必需贡献）**：不可解析日期账可在日期未知组找到并经编辑修正；同id恢复合法日期后当前月/历史月聚合正确，不丢合法旁记录。
  - **ledger/F-02-AC-11/a2（必需贡献）**：编辑首写失败留字段与来源，原账/旁记录/偏好不改；下一无关合法设置写及冷读不提交失败编辑，真实重试只更新原id。
  - **ledger/F-02-AC-13/a1（必需贡献）**：语音账改金额保存保id/source/rawText/createdAt、edited=true，回同id详情与原列表并显示已修改。
  - **ledger/F-02-AC-20/a1（必需贡献）**：当前月与历史月/分类来源编辑取消回原详情不改账，保存回同id详情，返回恢复原筛选并重算，筛选变空仍有出口。
  - **project/F-01-A30/a4（必需贡献）**：扩测编辑/删除之后返回总览，同id及旁记录聚合与当前库一致，不残留失败编辑或删除；来源筛选/单位保持。
- 依赖与分支：043坏日期修正仅因既有ledger002阻塞；正常合法编辑/失败重试尚未跑、可独立。无需等待未授权真实AI；语音来源用已登记合成记录，不发识别。
- 证据方法×环境×边界：原工程IDE真实控件/页面栈、同id前后主库与prefs原值、失败命中/第二写/冷读时间线；wx故障或确认替代逐条明示。截图各取一个可见判据（失败提示、来源标题、空态/修正入口），独立视觉判定；颜色不由data替代。无真实平台交互不得声称该边界通过。
- 清理：按公共K6协议先待全部写/回调终态，再解除故障/屏障，按存在位/类型/原值恢复并冷读exact；未知先查不重放。只保本轮合成证据，权限0600，无外发。
- ②采信/③历史有效引用：均0。旧A/B只作具体前置证据，不替代本TC新执行；编号不复用。
- **v1.2历史门槛：BLOCKED**；新用例未执行，已知依赖仅约束上述对应参数，可执行段仍NOT-RUN。
- **v1.3历史门槛：BLOCKED**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：BLOCKED**。E1 current/history合法编辑取消、首fail→DND→cold→retry只改原id元字段，E1V已修改/历史空态PASS；坏日期真实修正依ledger002仍缺。
- **v1.5修前历史门槛：BLOCKED**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-044：待办详情编辑、独立草稿和坏源后写保护

- **v1.7专业核定**：T01按坏源编辑拒写/同页修源仅B与合法预开列表换坏源C拒写/cold两个成员计包PASS，不冒称同一连续编辑→C；T02拆fail→C→cold保原B及同表单不重输retry，已有各成员包PASS，不承诺冷后草稿。原两个强BLOCKED历史保留；真实日期picker/改期后新tab仍缺，整TC维持该独立BLOCKED。

- **v1.6执行前基线：选中；整TC=BLOCKED（旧独立必需边界保留）；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-044-T01、R15-044-T02。原v1.5整TC=FAIL留历史；未列参数保原义务，不自动重跑。

- 追溯：project/F-01-A30；todo/F-01-AC-17；todo/F-01-AC-20；P/view/IF：TP-02/03；IF-project-04/06/07；mp-todo-detail / mp-todo-add / mp-todo-list。源版本与v1.2计划一致，expiry写失败公共依据prd§6.5:680；不从实现倒推预期。
- 重验档：全量补测；case_priority=P1；必需验收=是；冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）。风险及依据：P1高风险：编辑副本串新草稿、丢id或null记录被下一写过滤。
- 角色/归属：同一本机安装实例用户，TR19-E-044-A/B不同业务id，禁止跨对象误修改；无账号/租户。前置先核198源码与原运行工程、K6/历史键精确快照和无pending。
- 数据：新建草稿A由真实输入后取消产生；未完成B与旁任务C合法，B含固定id/source/rawText/createdAt/doneAt；B原今天，目标明日按执行本地日生成。另tasks=[null,B,C]及合法空dueISO对照；各组K6精确复原。
- 真实步骤（每个独立故障参数重新准备并登记，连续操作链中不重置）：
  1. 列表真实新增输入草稿A→返回，进未完成B详情→编辑标题→取消；核B不改、回同id详情，再新增仍恢复A。
  2. 再编辑B标题/备注，首todo写fail，核输入保留/无成功；解除后对另一任务C真实完成作为第二合法写，冷读B仍旧、C仅按完成变化；重试B编辑只更新B，来源/出身字段保留。
  3. 改期今天→明日并保存，须真实原生picker；核回同id详情、返回新归属tab及说明。picker仍不可操作时只阻塞改期支，标题/备注支继续。
  4. 进入B编辑后以授权夹具模拟同id已被移除，实点保存/返回应提示不存在并回可操作列表，不新造B。另混合null+B+C：从真实可达入口尝试编辑B，记录是否被阻止；任何下一写不得静默删null；恢复为明确合法源后再编辑B核只改目标。
- 独立可观察断言（多TC组合只贡献本条实际模块/动作）：
  - **todo/F-01-AC-17/a1（必需贡献）**：独立新草稿A与未完成B隔离；改标题取消不改B，改期保存仅改B且保出身字段，回详情/新tab；新增仍恢复A。
  - **todo/F-01-AC-20/a1（必需贡献）**：新建及编辑保存失败保输入无成功，重试唯一/原id；编辑对象消失给提示与可操作列表，不偷偷新建。
  - **todo/F-01-AC-20/a2（必需贡献）**：null+合法待办时编辑合法B不得把null静默丢弃落盘；首次写失败/第二合法写均保原文，恢复合法源后只改B。
  - **project/F-01-A30/a4（必需贡献）**：扩测编辑/删除之后返回总览，同id及旁记录聚合与当前库一致，不残留失败编辑或删除；来源筛选/单位保持。
- 依赖与分支：044改期支沿003原生picker缺口BLOCKED；标题取消/失败、对象消失与混合源安全可独立。新增失败贡献由010，编辑贡献由044；无单条删除需求，不新增此动作。
- 证据方法×环境×边界：原工程IDE真实控件/页面栈、同id前后主库与prefs原值、失败命中/第二写/冷读时间线；wx故障或确认替代逐条明示。截图各取一个可见判据（失败提示、来源标题、空态/修正入口），独立视觉判定；颜色不由data替代。无真实平台交互不得声称该边界通过。
- 清理：按公共K6协议先待全部写/回调终态，再解除故障/屏障，按存在位/类型/原值恢复并冷读exact；未知先查不重放。只保本轮合成证据，权限0600，无外发。
- ②采信/③历史有效引用：均0。旧A/B只作具体前置证据，不替代本TC新执行；编号不复用。
- **v1.2历史门槛：BLOCKED**；新用例未执行，已知依赖仅约束上述对应参数，可执行段仍NOT-RUN。
- **v1.3历史门槛：BLOCKED**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：FAIL**。E1首编辑fail保护、第二C正常完成滤null/cold缺todo003；实际input保最新值、无重输重试、消失对象不重建及可回列表已证，E1V两判PASS。原生明日picker仍缺。
- **v1.5修前历史门槛：FAIL**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-045：物品详情编辑、来源返回与无效日期修正

- **v1.6执行前基线：本轮未选；v1.5整TC=PASS仅历史事实**。未选依据/扩测/原BLOCKED去向见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)，不作N/A或新PASS。

- 追溯：expiry/F-03-AC-03；expiry/F-03-AC-06；project/F-01-A30；P/view/IF：OF-01/02；IF-project-01/03/05/07；detail / add / home / alerts。源版本与v1.2计划一致，expiry写失败公共依据prd§6.5:680；不从实现倒推预期。
- 重验档：全量补测；case_priority=P1；必需验收=是；冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）。风险及依据：P1高风险：编辑失败后潜伏落盘、返回错误来源或无效日期不可修复。
- 角色/归属：同一本机安装实例用户，TR19-E-045-A/B不同业务id，禁止跨对象误修改；无账号/租户。前置先核198源码与原运行工程、K6/历史键精确快照和无pending。
- 数据：A合法物品、B旁物品，默认/自定义分类与首页筛选、提醒中心待处理分区；另A三日期组均无效但对象字段合法；不用items非数组争议终态。日期按当前D，使用自绘日历。
- 真实步骤（每个独立故障参数重新准备并登记，连续操作链中不重置）：
  1. 分别由首页带筛选滚动与提醒中心带分区滚动进A详情→编辑名称/日期→取消；回同id详情再回原来源，A/B与来源保持。
  2. 编辑A有效字段后一次主写fail；核只失败提示、仍在编辑且字段保留、A/B/prefs原值；解除故障另从真实设置改阈值作第二写，冷读失败编辑未潜伏；重新真实保存同idA仅改预期字段。
  3. 从列表进入日期无效A详情，核“日期无效”与编辑补全、无虚构倒计时和详情恢复提醒；实际自绘日历修正日期→保存回同id详情→原来源与总览重新计算。
  4. 另一组保留一坏记录+合法A/B，若读保护阻止编辑则记录可达边界；不得通过编辑合法A把其他坏记录静默删除，坏源解除后合法编辑独立完成。
- 独立可观察断言（多TC组合只贡献本条实际模块/动作）：
  - **expiry/F-03-AC-03/a1（必需贡献）**：首页筛选与提醒中心来源编辑取消/保存先回同id详情，再返回原来源/筛选/滚动并重算。
  - **expiry/F-03-AC-03/a2（必需贡献）**：物品编辑写失败保全部输入/原id/来源，偏好影子键不改；下一无关合法写不提交失败编辑，重试仅改目标。
  - **expiry/F-03-AC-06/a1（必需贡献）**：日期无效物品详情显示日期无效及编辑补全入口，无虚构倒计时/详情恢复提醒；真实修正后同id数据正确。
  - **project/F-01-A30/a4（必需贡献）**：扩测编辑/删除之后返回总览，同id及旁记录聚合与当前库一致，不残留失败编辑或删除；来源筛选/单位保持。
- 依赖与分支：新TC各支NOT-RUN；自绘日历与todo原生picker不同，不能泛化BLOCKED。Q-TR-001仅items非数组终态单列，不污染此合法对象/无效日期样本。
- 证据方法×环境×边界：原工程IDE真实控件/页面栈、同id前后主库与prefs原值、失败命中/第二写/冷读时间线；wx故障或确认替代逐条明示。截图各取一个可见判据（失败提示、来源标题、空态/修正入口），独立视觉判定；颜色不由data替代。无真实平台交互不得声称该边界通过。
- 清理：按公共K6协议先待全部写/回调终态，再解除故障/屏障，按存在位/类型/原值恢复并冷读exact；未知先查不重放。只保本轮合成证据，权限0600，无外发。
- ②采信/③历史有效引用：均0。旧A/B只作具体前置证据，不替代本TC新执行；编号不复用。
- **v1.2历史门槛：NOT-RUN**；新用例未执行，已知依赖仅约束上述对应参数，可执行段仍NOT-RUN。
- **v1.3历史门槛：NOT-RUN**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：PASS**。E1规范全日期空invalid真日历修正11-23→同id/来源/overview/cold，三个独立规范视觉PASS；home/alerts scroll250→250。bad污染NaN只观察、expiry002未确认，不作规范AC06 FAIL。
- **v1.5修前历史门槛：PASS**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-046：物品删除取消、失败后写与来源重算

- **v1.6执行前基线：本轮未选；v1.5整TC=BLOCKED仅历史事实**。未选依据/扩测/原BLOCKED去向见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)，不作N/A或新PASS。

- 追溯：expiry/F-03-AC-04；expiry/F-03-AC-05；project/F-01-A30；P/view/IF：OF-01/02；IF-project-01/03/05/07；detail / home / alerts。源版本与v1.2计划一致，expiry写失败公共依据prd§6.5:680；不从实现倒推预期。
- 重验档：全量补测；case_priority=P1；必需验收=是；冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）。风险及依据：P1高风险：删除失败先改内存导致下一写丢物品，或删除回错来源。
- 角色/归属：同一本机安装实例用户，TR19-E-046-A/B不同业务id，禁止跨对象误修改；无账号/租户。前置先核198源码与原运行工程、K6/历史键精确快照和无pending。
- 数据：A为目标、B为旁记录；首页分类末条/全库末条以及提醒中心目标各组；记录主库/prefs、角标/筛选、旧详情id；另坏记录与合法目标混合。
- 真实步骤（每个独立故障参数重新准备并登记，连续操作链中不重置）：
  1. 分别从首页筛选/提醒中心进A详情→真实删除按钮→读取原生确认文案；取消核详情/数据/来源不变。原生能力仍缺时完整链BLOCKED，另用明确wx.showModal受控cancel/confirm测客户端。
  2. 确认处理后主写一次fail，核无已删除提示、详情A仍可见、A/B/prefs原文不变；解除故障到设置改阈值成功，再冷读A/B保留，不重放未知写。
  3. 真实或受控确认重试成功，核仅删A并回实际来源，筛选/提醒角标按当前数据重算；末条真空态仍能返回或新增，B不变。
  4. 混合坏源下重复取消/失败/第二写，不能以删除合法A静默洗掉旁坏记录；解除坏源后成功只按明示删除目标；返回总览新读聚合。
- 独立可观察断言（多TC组合只贡献本条实际模块/动作）：
  - **expiry/F-03-AC-04/a1（必需贡献）**：两来源物品删除取消/失败留详情原数据/上下文，无已删除提示；失败后第二合法写与冷读仍保目标/旁记录/偏好。
  - **expiry/F-03-AC-05/a1（必需贡献）**：物品删除成功仅删目标并回原列表/提醒中心；筛选/角标重算，删末条有真实空态和继续入口。
  - **project/F-01-A30/a4（必需贡献）**：扩测编辑/删除之后返回总览，同id及旁记录聚合与当前库一致，不残留失败编辑或删除；来源筛选/单位保持。
- 依赖与分支：原生确认已知BLOCKED，受控处理/二次写/聚合可独立NOT-RUN；不以受控confirm签原生通过。
- 证据方法×环境×边界：原工程IDE真实控件/页面栈、同id前后主库与prefs原值、失败命中/第二写/冷读时间线；wx故障或确认替代逐条明示。截图各取一个可见判据（失败提示、来源标题、空态/修正入口），独立视觉判定；颜色不由data替代。无真实平台交互不得声称该边界通过。
- 清理：按公共K6协议先待全部写/回调终态，再解除故障/屏障，按存在位/类型/原值恢复并冷读exact；未知先查不重放。只保本轮合成证据，权限0600，无外发。
- ②采信/③历史有效引用：均0。旧A/B只作具体前置证据，不替代本TC新执行；编号不复用。
- **v1.2历史门槛：BLOCKED**；新用例未执行，已知依赖仅约束上述对应参数，可执行段仍NOT-RUN。
- **v1.3历史门槛：BLOCKED**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：BLOCKED**。E1 home/alerts/last受控cancel、fail→阈值第二写/cold→retry只删A/旁B保全；mixed读保护合法解除后同id删除完成，来源/空态视觉PASS；仅原生确认缺。
- **v1.5修前历史门槛：BLOCKED**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-047：提醒动作与内部写失败、重试及对象保全

- **v1.8：E08 notify实际控件未回滚为FAIL（expiry005），原第二阈值写/cold与cold后关闭业务P不代原地retry。新增E09为P1/必需/高风险/非冒烟，3成员见下；TC仍FAIL，新增包NOT-RUN。**

- **v1.6执行前基线：选中；整TC=BLOCKED（旧独立必需边界保留）；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-047-E01、R15-047-E02、R15-047-E03、R15-047-E04、R15-047-E05、R15-047-E06、R15-047-E07、R15-047-E08。原v1.5整TC=FAIL留历史；未列参数保原义务，不自动重跑。

- 追溯：expiry/F-06-AC-01；expiry/F-06-AC-04；expiry/F-06-AC-05；expiry/F-06-AC-06；expiry/F-06-AC-07；project/F-01-A29；P/view/IF：OF-01/02；IF-project-01/03/05/07；alerts / detail / home / settings。源版本与v1.2计划一致，expiry写失败公共依据prd§6.5:680；不从实现倒推预期。
- 重验档：全量补测；case_priority=P1；必需验收=是；冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）。风险及依据：P1高风险：ackAt/alerted/handledAt先变更会把失败动作带入下一写并吞提醒；全局队列与分类统计不能混算。
- 角色/归属：同一本机安装实例用户，TR19-E-047-A/B不同业务id，禁止跨对象误修改；无账号/租户。前置先核198源码与原运行工程、K6/历史键精确快照和无pending。
- 数据：D=执行本地日；A食品临期未ack、B药品临期未ack、C食品临期已ack且未handled，G=3/Ack=1；另日期无效及已handled对照不进统计队列。全部/食品/药品/空分类四筛选；合成analytics=false，提醒开，DND按实际时段记录且抑制toast与队列分开。
- 真实步骤（每个独立故障参数重新准备并登记，连续操作链中不重置）：
  1. 真实首页→铃铛→提醒中心；核全局队列/角标=2、全部统计=3，换食品统计2/药品1/空类0时全局仍2（覆盖大于/小于/等于），从详情返回原分区滚动。
  2. 先别提醒A、已停止分区恢复A、全部停止三动作各独立first-write fail→读主库/prefs/各物品alerted/ackAt/handledAt/列表/角标→解除→另一合法阈值写→冷读→原动作重试；失败只提示失败、第二写不提交失败状态，成功才改目标ack且不删任何物品。
  3. 全已停止时核已停止数量与无待处理原因，不称所有物品有效；已停止物品详情无恢复入口，实际由提醒中心行恢复，其他物品不变。
  4. 设置真实关提醒→返回首页/中心：角标0、已关闭空态，统计不变。关闭期通过真实onShow扫描合成到档物品并记录alerted；再真实开启不补发历史提示。开关首写失败另核回滚。
  5. 独立准备未扫描/已ack过期等合成对象，实际回首页onShow触发内部写，wx主写定点fail须命中日志；核失败未潜伏改alerted/ackAt/handledAt，再阈值合法写/冷读仍保业务对象，解除后真实重入按规则更新。触发写若未命中则NOT-RUN，不用直接内部调用补造。
  6. 混合坏记录旁存时重复真实提醒/设置入口安全观察，不得顺手过滤坏记录落盘；合法源恢复后按目标id重新操作。
- 独立可观察断言（多TC组合只贡献本条实际模块/动作）：
  - **project/F-01-A29/a4（必需贡献）**：坏记录存在时真实设置/单位/内部提醒写不得顺带把坏条过滤落盘；解除后只提交该动作允许字段，其余业务对象原文保全。
  - **expiry/F-06-AC-01/a1（必需贡献）**：提醒开时铃铛=全局未ack且未handled队列；统计全部=队列+A；换分类不改全局，先别提醒一件角标/队列-1但全部统计不变。
  - **expiry/F-06-AC-01/a2（必需贡献）**：先别提醒/恢复/全部停止分别首次写失败：ackAt/handledAt/列表/角标/偏好回原值，只有失败提示；第二合法写不潜伏，原动作重试才提交且不删物品。
  - **expiry/F-06-AC-04/a1（必需贡献）**：关闭提醒总开关角标0与已关闭空态，统计仍有临期/过期；真实onShow记录档位，重新开启不补发历史提示；切换写失败回滚。
  - **expiry/F-06-AC-05/a1（必需贡献）**：提醒中心滚动→详情→返回保持分区/滚动；编辑或提醒操作后依当前数据重算角标与队列。
  - **expiry/F-06-AC-06/a1（必需贡献）**：全已停止提醒时明确当前无待处理及停止数量，不称所有物品有效；恢复后数量/出口一致。
  - **expiry/F-06-AC-07/a1（必需贡献）**：已停止物品详情无恢复提醒入口；仅提醒中心对应行恢复且不改其他物品。
  - **expiry/F-06-AC-01/a3（必需贡献）**：真实首页onShow触发提醒内部写失败后不得潜伏改变alerted/ackAt/handledAt；下一合法设置写与冷读保业务对象，解除后真实重入只按规则更新。
- 依赖与分支：047行内提醒动作与首页onShow可独立NOT-RUN；若全部停止出现原生确认只单列该参数边界。免打扰期间不以无toast判提示缺陷；本例不测试真实通知/订阅、不外发。
- 证据方法×环境×边界：原工程IDE真实控件/页面栈、同id前后主库与prefs原值、失败命中/第二写/冷读时间线；wx故障或确认替代逐条明示。截图各取一个可见判据（失败提示、来源标题、空态/修正入口），独立视觉判定；颜色不由data替代。无真实平台交互不得声称该边界通过。
- 清理：按公共K6协议先待全部写/回调终态，再解除故障/屏障，按存在位/类型/原值恢复并冷读exact；未知先查不重放。只保本轮合成证据，权限0600，无外发。
- ②采信/③历史有效引用：均0。旧A/B只作具体前置证据，不替代本TC新执行；编号不复用。
- **v1.2历史门槛：NOT-RUN**；新用例未执行，已知依赖仅约束上述对应参数，可执行段仍NOT-RUN。
- **v1.3历史门槛：NOT-RUN**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：FAIL**。E1 scan/finals首write fail后第二阈值写分别潜伏alerted/handledAt/cold→expiry003；手动ack/restore/all、notify失败/关闭重启、scroll800→800与单目标恢复均有正证/视觉。坏null内部scan hit0仍BLOCKED。
- **v1.5修前历史门槛：FAIL**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

## E2E-TC-review-048：体重删除失败后写、末条与目标保留

- **v1.6执行前基线：选中；整TC=BLOCKED（旧独立必需边界保留）；新差额全部NOT-RUN**。步骤/数据/断言/依赖/清理见[selection](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)：R15-048-W01。原v1.5整TC=BLOCKED留历史；未列参数保原义务，不自动重跑。

- 追溯：project/F-01-A30；weight/F-06-AC-15；P/view/IF：WT-P01/02/03；IF-project-05/07；mp-weight-entry-detail / mp-weight-list / mp-weight-home。源版本与v1.2计划一致，expiry写失败公共依据prd§6.5:680；不从实现倒推预期。
- 重验档：全量补测；case_priority=P1；必需验收=是；冒烟=否；原完整周期选中=是（本次以本条v1.6首注为准）。风险及依据：P1高风险：失败删除潜伏提交、末条误清目标或首页伪零。
- 角色/归属：同一本机安装实例用户，TR19-E-048-A/B不同业务id，禁止跨对象误修改；无账号/租户。前置先核198源码与原运行工程、K6/历史键精确快照和无pending。
- 数据：A目标67500g、B旁记录；同组末条/全库末条各组，已存目标与单位，来源为首页最近记录或滚动后的列表；另坏字段旁记录混合。
- 真实步骤（每个独立故障参数重新准备并登记，连续操作链中不重置）：
  1. 从首页/列表真实进入A详情→删除，核原生确认日期/体重/不可恢复；取消留A与来源。原生路径仍不可靠则该支BLOCKED，明确受控确认仅补处理。
  2. 确认处理后主写fail，详情/同id克值/目标/prefs均不变；解除后在设置改变显示单位为第二合法写，冷读A仍67500g且未潜伏删除，目标不变。
  3. 重试成功仅删A，回同组下一条/相邻组或真空态；首页与趋势同步重算，无伪0体重/伪进度；目标仍在设置可修改/清除，仍有记一笔出口。
  4. 混合坏记录时合法A删除失败/第二写不能静默清洗旁坏条；解除源后成功删除A，真实返回总览并核剩余对象/目标。
- 独立可观察断言（多TC组合只贡献本条实际模块/动作）：
  - **project/F-01-A30/a4（必需贡献）**：扩测编辑/删除之后返回总览，同id及旁记录聚合与当前库一致，不残留失败编辑或删除；来源筛选/单位保持。
  - **weight/F-06-AC-15/a1（必需贡献）**：分组末条/全库末条删除取消或失败留详情及同id克值/来源；下一合法设置写与冷读不潜伏删除，目标设置保持。
  - **weight/F-06-AC-15/a2（必需贡献）**：删除成功回来源相邻行/相邻组或真空态，仍可记一笔；首页/趋势重算，无0体重/伪进度，已存目标仍可管理。
- 依赖与分支：原生确认支BLOCKED；受控处理、第二写与目标/聚合可独立NOT-RUN。仅合成目标记录，不修改用户真实目标。
- 证据方法×环境×边界：原工程IDE真实控件/页面栈、同id前后主库与prefs原值、失败命中/第二写/冷读时间线；wx故障或确认替代逐条明示。截图各取一个可见判据（失败提示、来源标题、空态/修正入口），独立视觉判定；颜色不由data替代。无真实平台交互不得声称该边界通过。
- 清理：按公共K6协议先待全部写/回调终态，再解除故障/屏障，按存在位/类型/原值恢复并冷读exact；未知先查不重放。只保本轮合成证据，权限0600，无外发。
- ②采信/③历史有效引用：均0。旧A/B只作具体前置证据，不替代本TC新执行；编号不复用。
- **v1.2历史门槛：BLOCKED**；新用例未执行，已知依赖仅约束上述对应参数，可执行段仍NOT-RUN。

## v1.2扩测执行与原参数分工

coverage的新增35行是全部增量，原97行/原TC步骤保持；每TC新增“必需贡献”只负责其实际模块动作。例如A21/a3：002/012记账，003/010待办，004/029体重，007物品；A30/a2：013/014状态事务、015清除完成、019旧撤销、031聚合；A29/a4：012免打扰、024统计/在途写、026单位、031读回聚合、047提醒；A30/a3：018局部、021全清、022补偿、023恢复。新正控不得自动抹去既有FAIL或未解参数。

025本轮已有反例仍FAIL；E补合法3条独立复制/同构与ledger同页原导出重试（首坏源再点→授权布景修正同id合法源→不刷新再点→新读完整payload）。布景修正只是测试前置，用户坏日期实际修正由043覆盖；不把hasRetry=false单独报BUG。复制/分享出口维持受控不外发，平台自然授权事实与受控出口分开。B020继续仅明示受控客户端PASS，041不受影响。
- **v1.3历史门槛：BLOCKED**。既有执行事实与未完成参数保留；C未代签本TC独立义务，逐断言以coverage为准。
- **v1.4历史门槛：BLOCKED**。E1 home/list/last/mixed坏G受控三支/单位第二写/cold保克值与目标、仅删A；独立首页/分组/空态视觉齐，空库真记一笔及目标修改/清除可用。仅原生确认缺，空趋势无入口不伪造。
- **v1.5修前历史门槛：BLOCKED**。沿已核v1.4执行事实与缺口；本次统计最小补证不替代本TC独立义务。

