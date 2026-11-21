# DEV-review-20261117-01 · TEST15-20261120 修复前 QA 接入

日期/执行人：2026-11-20 06:57–07:08 +08:00，②QA `/root/qa_test15_intake`。阶段：缺陷离线接入、责任及必需回归路由。用户授权 D-223；N=2，本席无再委派。

**结论：15/15 BUG 的 A/B/C、源规则及最小原件足以进入修复；4 P1 优先。本文不是修后通过或③复裁。** 15 项仍保留③确认的 FAIL，②修后回归全部 NOT-RUN。本段没有业务写、GUI/CLI、单测或门禁执行，没有修改③状态。Q-TR-001 只阻合法 JSON 的 items 非数组终态；不阻本次 15 项的已确认反例。

## 1. 基线、方法与完整性

- project_root：`/Users/LXH/claude/CC Helper`；package_root：`/Users/LXH/.codex/skills/fused-mp-dev-team`。恢复入口仅 C-021；旧修改单按任务授权定点核读。
- 包：磁盘 `2026-11-19-evidence-closure-v1`，角色实际热加载版本 unknown；已读 testing、handoff-contract、documents、runtime 的 QA/资源边界及 template/test-record，升级适用段另读 orchestration。本文按模板适配为接入记录。
- 代码：HEAD `9000bd6402f5e5ab037e79ccf58f4644b5e257bd` + 既有脏工作区，不能只以 HEAD 代表版本。首次核验 `initial-baseline.json`（264项，schema `fused-file-baseline-v1`）PASS：`changed_files=[]`，aggregate `4dca28aeb4fba9c1e9070bbb1d7b5b3f6f88a8fbdb0ab79f176bbbe3a8f024fa`。命令：`python3 /Users/LXH/.codex/skills/fused-mp-dev-team/scripts/baseline_manifest.py --root '/Users/LXH/claude/CC Helper' --verify docs/development/project/tests/DEV-review-20261117-01/test15-20261120/initial-baseline.json`。
- root 回传机械核验：③198源码与当前内容一致、原 index 不变；初始源副本 `before/` 可作后续红例基线。本席未以历史③运行证明任何新构建已通过。
- 需求：project/expiry/ledger/weight `2026-11-16-4`；todo/kit `2026-11-06-3`；架构 v2.1、模型 v2.0；本地 IF 在 architecture §3.9，无新增 HTTP 契约。③设计 v1.5、source-baseline 198文件 aggregate `c75f10794451b964d4c6bed4c968d425560d3fbea7bce2058a883d908720be90`。
- 原运行环境仅引用③事实：SDK3.18.0、CLI0.3.11/Codex、automator0.13.0、9420、375×812；真实页面事件 + 合成本地数据 + wx边界受控故障/输出，图片有真实 canvas 产物；不是真机相册/真实付费 AI。root 06:58新读当前 overview/pageId5213、登录未过期后已释放，本席未接 GUI。
- 本次方法是静态源规则/代码核对和离线读取既有 JSON/WXML/存储快照。未重新目视图片，视觉结论只引用③独立视觉原件；不签新的视觉 PASS。P1第二写链另独立解析原 fixture/failed/second/cold 存储，避免只采信 check 文件。
- 原件根以下缩写：`T=docs/testing/cycles/TEST-review-20261119-01`；`F=T/fixtures`；`R=docs/requirements`；`D=docs/development/project`；源码路径相对 `miniprogram/`。所有 BUG 原件为 `docs/testing/bugs/E2E-BUG-{下表ID}.md`，A/B/C均实读，③report也已读。详细 results 按 BUG 索引引用，未通扫长 state/history。

## 2. 逐 BUG：预期、证据充分性、责任、最小回归

以下 TC 沿③ `E2E-TC-review-NNN`；②后续执行可保留该映射另加 run-id，不增加③TC分母。每项“充分”只指修复前反例成立，所有修后结果均 **NOT-RUN**。

| BUG / 级别 / 源AC | 已核预期与最小原始事实 | 责任及代码定位（静态） | 必需回归（原反例 → 同因消费者 → 第二写/冷读） |
|---|---|---|---|
| ledger-001 / P2 / ledger F02-AC10，project A21 | `R/ledger/requirements/F-02-手动记一笔.md:28,125`：新增成功回当前月记账首页，取消回原来源。`F/smoke-01/002-saved.json` 同id `led_1795086518105_1` 为12345分仅一条；`002-after-save-settled.json` 仍overview单栈。充分，非保存失败。 | mini：`pages/ledger/add.js:803–827` 成功统一 `backHome()`，有栈直接 navigateBack，未区分成功/取消及overview来源。注意编辑应回原详情。 | TC002总览123.45保存→稳定ledger首页/日期组/计数/唯一id；取消回原overview实例位置。TC012首写fail保稿→第二次真实保存唯一→cold；TC031聚合。home新建、历史月、编辑回详情/原筛选按导航diff回归；003/004/007仅共享导航受影响时纳入。 |
| ledger-002 / P2 / ledger F01-AC09 + 详细异常规则 | `F-01-记账首页与账目列表.md:71,77,98`：坏日期置底“日期未知”、可编辑校正、不混月汇总。`F/round-1-a/TC017-a2-ledger-unparseable-date-{module,check}.json` 严格not-a-date仍groups=[]/0笔，rawSame；a1 2026-02-30为另一参数。充分，不是已证删除。 | mini：`pages/ledger/index.js:189–228` 仅集合错误防护、全部列表先monthEntries；`utils/ledger.js:515` 按字符串月份筛选，未知组没有接入。详情/编辑来源及 stats 是影响消费者。 | TC017两个日期+合法旁账，从真实总览查看：未知组/提示、raw零改写、月汇总排除。TC043从未知条真实编辑同id→合法日期保存/取消/来源返回，cold及旁账exact；009新读恢复、025导出拒绝/恢复、031。校正首写fail后独立第二写不能清洗未知条或潜伏修改；不能用fixture修日期代签用户编辑。 |
| ledger-003 / **P1** / ledger F01-AC09，project A29 | 同上:77明确“金额无法可靠计算展示异常，不造0”。`F/round-1-a/TC017-a2-ledger-uncalculable-amount-{fixture,module,check}.json`：amountFen='bad'，同id显示0.00、组及汇总1笔，loadError=false，raw不改。充分；无实际资金损失证据。 | mini：`pages/ledger/index.js:96` Number(...)\|\|0、189只看集合；`utils/ledger.js:531–544` 坏数参与月汇总，另stats/category分摊同函数族。不能仅修金额标签。 | TC017 bad单条/mixed真实错误态、零伪0/误导计数、其他卡可用/raw不变；可靠数字字符串与整数的模块兼容、总览整数分严格规则各自正控。TC009原页重试必须主库新读；TC025完整备份及031。新增/编辑/删除失败→下一无关写→cold保原坏条及旁账，按触及消费者回归。 |
| todo-001 / P2 / project A29，todo F07错误规则 | `R/project/prd.md:128`；todo F07:94–102,137：整task=null不是dueISO=null兼容，应错误/重试/清空出口。`F/round-1-a/TC017-a2-todo-null-record-{fixture,overview,module,check}.json`：tasks=[null]，todoError=false，列表empty=true/loadError=false，rawSame。充分；Q-TR-002已核销。 | mini公共存储：`utils/todo-store.js:185–226` decodeRaw对数组直接normTasks并READ_OK；`utils/todo.js:371–419` 丢null。与002/003同读取变换链，但三种用户结果分别验。 | TC017 pure null/mixed：错误卡/列表错误及恢复入口、raw不变。真空、dueISO=null/空串、已准许裸数组/旧格式正控；009/010真实重试读目标键。其后普通写/导出必须分别回todo003/002，不以显示修好代签。 |
| todo-002 / **P1** / expiry F07-AC04/12，todo F07-AC03/05 | expiry F07:94,176及todo F07:50–66：全量/同构，不完整不得报成功。已读 `F/round-1-b/TC025-a1-todo-null[-mixed]-boundary.json`：App输出0/1条无null并成功toast；`TC025-a4-todo-export-mixed-boundary.json` 独立出口实际payload仅合法1条，privacy success→clipboard→成功toast。原main/todo不变。充分；a2无产物不采信。 | mini：同todo读取链；`utils/todo.js:727` exportTasksPayload再次normTasks；`utils/storage.js:845–880` App组合；`pages/todo/export.js` 独立出口、settings入口。 | TC025 App pure null/mixed + 独立mixed实际按钮捕获待复制JSON/提示，坏源明确拒绝（或契约确认无损方式）且原文exact。恢复源后**同页**重试新读成功。TC008合法12键、独立3条同构/updatedAt及密钥/恢复日志排除；授权缺失/拒绝/抛错零复制及分享替代。导出本身零业务写；随后普通第二写/cold归todo003，不能丢旁记录。 |
| todo-003 / **P1** / todo F01-AC20/a2，project A29，IF06 | architecture:95（实际在§3.6，BUG A1误写§3.5不影响规则）：坏条不得过滤回写。独立解析 `F/round-1-e1/TC044-e1-mixed-{fixture,failed,second-complete,cold-read}.json`：3条含null→首次fail仍3条exact→C完成后2条→cold2条；B无改动，C仅done/doneAt变。充分，失败编辑未潜伏。 | mini公共存储：decodeRaw→normTasks删null→mutate `res.tasks`→saveNow；实际普通写完整替换已过滤集合。覆盖todo所有mutate消费者与清完成，不能只修页面显示或一个动作。 | TC003/010新增、044编辑、013完成、014撤销/取消完成、015清完成、019清理取消/失败后的有效旧撤销、024已准入写→清理失败队列。每支首故障真实命中→第二合法动作→同键/同id/后继/旁null冷读；链中禁seed重置。清完成仅删done=true；明确全清success按明示范围删除。合法源并发/唯一写正控；原生确认、4999/5000和成功清后旧事件缺口另列。 |
| expiry-003 / **P1** / expiry F06-AC01/a3，project A29/a4 | `R/expiry/prd.md:680`失败内存回滚；F06:23,54–57去重与终局归档。独立解析 `F/round-1-e1/TC047-e1-{scan,finals}-{fixture,failed,second-threshold,cold-read}.json`：fail items exact；阈值15后仅A.alerted ''→3\|T7、C.handledAt null→1795117979001；cold=second，先于再进home。`TC047-internal-confirmation.json`各hit1/其他0。充分。 | **架构先澄清技术契约，mini实现**：`utils/alerts.js:67–76,115–124`同步先改共享DB；`storage.js:559` commitInternal不回滚，前注释明确允许失败置位随任何下次写补盘。与失败保全要求冲突，不能只在出队后拍已污染快照。 | TC047两原支真实home/onShow→首主写fail→**不重入home**真实阈值写→overview cold，alerted/ackAt/handledAt维持原值，仅阈值变；原扫描真实重试才按规则提交。正控手动ack/restore/all、notify/dnd、统计/列表归档、031；交错用户事务成功/失败与扫描，024维护拒写。mixed null若扫描不可达需先定允许观察面，hit0不能算保护PASS。 |
| expiry-001 / P2 / expiry F07-AC04/a3，IF01/05 | F07:176重试义务；③执行前设计a3明确同页重新读。`F/round-1-e1/TC025-e1-a2-{amount,date}-{check,three-boundary,positive-check}.json`两组三点击samePage、读数3/3/3、clipboard0/0/0；修正同id合法源仍失败，cold各clipboard1/ledgerExact。充分，非永久丢失。 | mini：settings `onExport`→storage.exportBackup使用缓存core DB；845–853检查失败就返回，不经app.reloadData。需要架构确认导出只读刷新放在哪层，避免在同一队列嵌套重读死锁。 | TC025原bad金额/date初拒→再拒→同id源修正后同页第三次成功，记录**主库目标键**新读、完整payload/旁账、零业务覆写；cold作对照。008、todo002、009/017及独立todo导出；校正入口另回TC043。刷新与在飞业务写串行，失败后下一正常业务写/cold不恢复旧快照。 |
| expiry-004 / P2 / expiry F05-AC04/DoD57 | F05:30、PRD:1319/1393/1395：成功持久后恰一次关闭事件，enabled='false'，session_id/device_id，无item_count。`F/round-1-e2/TC024-e2-analytics-mixed-isolated-{before,after,boundary,check}.json` mixed成功落盘false、事件0/UI data仍true，maintenance=false/raw items exact；legal-control事件恰1。充分；不声称真实外发或后台收取。 | mini：`utils/track.js:78–86`先对items.filter(x=>x.demo)取件数再omit，null可抛错；settings:359–362 track在render前，解释UI滞留。静态候选与反例相符，修后须实际分支证。 | TC024 mixed隔离/合法：真实switch→成功回调后唯一事件/checked false/raw false/cold关闭；首写fail事件0/仍true→同页重试。hold时0事件→释放后1；完整payload白名单/普通阈值事件0；原清理fail/success交错及AD010/013授权窗口影响回归。其他数据/密钥exact，第二无关写不恢复analytics true。 |
| weight-002 / P2 / weight F02-AC22 | weight F02:77,160长列表新建/滚动/定位规则。`F/round-1-c/TC028-a4-populated-list-{list,controls}.json` 24条非空列表，真实滚动500，完整控件树只有行/末尾、buttons=[]；不只凭截图。充分。 | mini：`pages/weight/list.wxml`只有empty分支onAdd；`list.js:274`已有from=list handler。新增可见入口需沿原型/令牌。 | TC028真实非空滚动500→新增→135斤→受控辅助返回同表单→取消回原实例/滚动；重开空值/今日/偏好单位。TC029该来源fail保稿→第二保存唯一67500g、回列表定位新id/cold；home/空list/stats/overview/edit来源及031按影响回归。真实AI归041，不与受控回填混算。 |
| weight-003 / P2 / weight F02-AC17 | F02:132,155同时要求防重和按钮禁用。`F/round-1-c/TC029-a4-hold-disabled-{holding,property,double-boundary,check}.json` saving=true、canSave=true、disabled='false'；唯一写/67500g正证保留。充分，字符串true正控见TC042。 | mini：`pages/weight/add.wxml:82` disabled仅!canSave未含saving；新增/编辑共用。 | TC029真实input/save，wx写hold期间真实disabled=true、再次操作无新提交；释放仅一条。fail后保字段/来源，按钮恢复可重试→第二写/cold唯一；编辑同id及相关来源。TC042不滚动可操作与原型同状态截图，不能仅查颜色。 |
| weight-004 / P2 / weight F02-AC19 | F02:66,157截断50并提示。`F/round-1-c/EXP-C-note60-confirm-check.json`真实输入60、控件maxlength140/form60、禁存；50合法及E1删空/合法50保存正证不抵消。充分，映射已由③v1.3纳TC029；不用049。 | mini：`pages/weight/add.js:432–435`原样存input值；WXML:57无maxlength50，refresh仅报长度错误。新增/编辑同表单。 | TC029 0/50/51/60汉字真实输入：控件/表单停50且提示，体重/单位/日期不变；编辑取消零写、合法50/清空后同id保存、首写fail→第二保存/cold/旁记录元字段exact。不自行另定emoji计字新规则。 |
| weight-005 / P2 / weight F01-AC14，project A29 | F01:99/118错误态重试，:116变化量数值；`F/round-1-e2/TC017-e2-recovery-weight-{initial,check,reopened,cold-positive-read}.json`混合67500/bad，首页loadError=false/card null/变化量null；同id65000修正后重入main读0，cold130斤/-5斤。充分；不把重入当恢复成功。 | mini：`pages/weight/index.js:185–215`仅集合判断，fromGrams返回null后String；同weights消费者list/stats/detail与utils/weight计算需影响评估。 | TC009/017 bad最新/上一条两参数：错误/无正常null，raw/旁条保留；原页恢复入口main新读后130/-5，cold单列。合法0/1/多条与斤/kg、031、026/048单位写/删除；首写fail→第二无关写/cold保旁坏条，不按过滤坏条“修正”显示。 |
| kit-001 / P2 / kit F04-AC01 | F04:44,65本批1–9文件名对应预览。`F/round-1-d/TC035-summary.json`四批各9真实path，首序号1/10/19/28，结果9/0、8/1、8/1、0/9；实际尺寸168/168/167×103/102/102。充分，未证明真机系统最终名。 | mini：`pages/kit/collage.js:217`未传格号；`utils/kit-img.js:196–207`workFiles.reserve通用名；`work-files.js:9–15`全局serial。涉及旧AD009官方移动/清理路径，不能改名后漏清理。 | TC035同503×307连续四批，逐格产品path显式批次格号1–9、互不覆盖、字节/内容顺序/余数尺寸，四批结果保持；036权限拒绝停止/未尝试、037只清自建本批且在途可读、038共享出口。图片无业务库第二写，替代义务是第二批与冷重建残件清理；TC040真机系统命名单列。 |
| kit-002 / P2 / kit F03-AC04 | F03:19,39,51,70平铺/30°/逐行偏移。已读`F/round-1-d/TC039-full-runtime.wxml`：九个位置seg，只有“选平铺”说明无入口；TC039 a2单点真实产物成功。充分；a1取证污染不算产品失败。 | mini：`pages/kit/img.js:48,66`positions仅9项；drawWatermark同页画布管线，`img.wxml:98`枚举控件。需补真实入口及预览/导出相同参数，不只加标签。 | TC039目录→加水印→平铺→TR19→真实生成，预览/实际产物多行30°错位、同path到出口；切回单点/改参正确更新。JPEG填白无黑边、038零网络/共享保存、037精确清理；保存fail→改参/第二导出可继续、cold清自建残件。005/040原生选图/真机相册仍独立。 |

## 3. 原件充分性与边界补充

- P1原件复核不是运行重放。todo003从四份原存储独立解析，`failed.tasks==fixture.tasks`、3→2条、B exact、C仅done/doneAt、second==cold均成立；expiry003两支独立解析得到上述唯一items差异且second整库==cold。原 check 的结论与底层值一致。
- todo003扩展受控分支已读 `F/round-1-e2/todo-state-confirmation.json`：complete/undo/uncomplete各目标首故障一次，失败tasks exact，后续C仅done/doneAt，nullColdMissing；`TC024-todo-confirmation.json`严格序为hold准入→清理确认→释放完成写→清理删除失败。null是在已准入完成写中丢失，不能改写成清理fail删null。其余003/010/015/019分支沿BUG原件指针，实施后按本表逐分支重新执行。
- App/独立导出读取的是boundary中的实际clipboard JSON，未用证据本地重命名/伪造payload。九格是产品remote原名，不把本地`TC035-success-01.png`当产品命名。
- UI缺入口以实际页面树+源码绑定定点核对；未新看图片不签视觉通过。后续新增入口、状态、未知日期组及平铺均需同状态原型对照和QA实际读图。
- 本次读取助手的一次JSON摘录脚本错误地对TC035顶层list调用items，退出1，仅离线摘要工具错误；随即按list读取四批原件，未修改任何原件/业务数据，不计产品失败或修复尝试。长输出中的i18n未读部分没有用于结论，后续通过排除L/R的定点字段补读了涉及的状态与差异。

## 4. 有限分组、首个可验证业务结果与顺序

| 顺序/组 | BUG范围 | 先决及最早实际业务结果 | 风险与验证出口 |
|---|---|---|---|
| G1 待办原文与完整导出 | todo001/002/003（2 P1） | 架构确认损坏任务读状态/拒写或无损更新的单一契约后，mini先交公开待办入口：mixed源错误明确，普通动作不删null，两个导出出口不再删减成功；合法源仍可新增。 | 数据丢失/导出完整性，高风险C/S/T+评审官；先TC017/025/044代表链，再原状态/清理/竞争分支，不等全部UI修完才第一次运行。 |
| G2 提醒内部事务 | expiry003（P1） | 架构先定同步提示与失败去重内存边界；首可验=真实home扫描fail后阈值写/cold不夹带alerted/handledAt，两支均完成。 | 主库失败回滚/队列，高风险C/S/T；先原两支再用户事务交错/维护与正常提醒消费。 |
| G3 坏字段可读/恢复与备份 | ledger003（P1）、ledger002、weight005、expiry001 | 明确金额可靠计算、日期可修展示与总览严格验证分别执行；先bad金额错误态及同页新读，再未知日期真实校正/体重错误恢复/同页备份恢复。 | 账目可信性+共享主库，中高风险C/T，导出与隐私字段由S核；原017/025→009/043/031→失败第二写/cold。与G2共享storage，N=2串行、一个源码维护人。 |
| G4 来源及体重表单 | ledger001、weight002/003/004 | 源AC已明确，可直接实施；首可验=总览记账保存落点正确，长列表可新增并回来源，保存中真禁用/60字停50。 | UI/导航与共用保存，C/T+QA视觉；失败重试/唯一持久化影响必须验，真实AI只保所需独立边界。 |
| G5 图片输出 | kit001/002 | 源AC明确，可直接实施；首可验=连续两批每批1–9原path，平铺可从目录入口生成同参实物。 | 图片命名/文件所有权/纯本地，C/T+QA真实产物/视觉；触及work-files增加S对明文副本清理复核，沿AD009官方路径，不另造临时文件协议。 |
| G6 关闭统计 | expiry004 | 事件字段契约已明确，不需新业务选择；首可验=mixed下成功关闭后唯一合规事件且UI false、第二动作仍关闭。可随G2/G3共用storage影响段做，但BUG独立结算。 | 同意状态/遥测高风险S/C/T；hold/失败/第二写/cold及原AD010/013交错正反控。 |

实施和验证按完整业务组交接，不能每个helper另开周期。优先G1/G2/G3的P1；G4/G5在本地资源受阻时可继续独立离线工作。每组修改后先原反例与同因影响，再按项目适用必需门禁；本次不授权或启动全量重跑。确切diff形成后QA补“改动文件/行为→TC/实际方法/结果”表，当前没有TEST15修复diff可签覆盖完成。

## 5. 旧 AD、修复尝试与升级归属

权威仍是 `D/reviews/DEV-review-20261117-01/worklist-round-1.md` 原轮次/送验/CR3闭环段及 `D/tasks/T-review-001-cr3-contract.md`，本表不重写旧记录。保留 C-021 的“旧CR1/CR2有效失败、ARCHITECT已用”周期事实；不能将③每个BUG B区“本轮0/0”解读成整个②周期0/0。旧修改单具体记载 CR1-FIX-01 的 AD018及001/005/010有效失败；CR-FIX-02是AD018修复且其QA通过；001/005/010三项失败归原CR1同次修复、不重复扣次，CR3由架构收敛。不能仅按文件名推断“CR-FIX-02每项都失败”。

`fix_attempt_id`：本批尚无实际修复，**未分配**；`development_bug_id`未分配填unknown，不造占位号；本次是③新发现/扩测，不增加②有效失败。新送验由root将每个BUG挂实际attempt/基线与原记录，回归不另造第二份次数账。

| 新BUG | 与既有问题的精确关系 | 路由/计数建议 |
|---|---|---|
| ledger002/003、weight005 | AD004原反例为**集合类型错误**从总览进入五处消费者伪空，本次为**数组内记录日期/金额/weightG坏字段**；共用错误消费边界，但不是已证明旧集合反例再次失败。 | 作为AD004关联扩展/新参数回流交C/T核；保留原闭环的有效范围。不能仅因同文件宣称正式架构方案失败；须核是否触及其既有关闭承诺再由评审官关联AD。 |
| todo001/002/003 | 三项当前可定位同normTasks过滤链；与IF06、CR002/004事务相关。AD005/006原问题是成功发布时点/撤销窗/定位，不是null归一化；AD011原为授权前置，AD012为分享文件生命周期。 | 本批为独立数据完整性反例/共同根因组，分别保显示/导出/写回BUG。不把它们直接记为AD005架构修正失败。修复触及共同队列时回原AD005/006/011/012；需要契约解释是常规定向，不再开启同一问题ARCHITECT额度。 |
| expiry003 | 与早期CR002内部扫描/普通写交错策略直接相关；现源码注释主动允许失败置位后续补写，原架构§3.2失败保前态与本源AC冲突。正式CR3三项单的AD001恢复权限、005发布时点、010清理同意未包含这个内部fail持久化反例。 | 必需有限架构解释+关联旧CR002设计来源；当前不能据“共享storage”判为AD001的正式架构重败。若架构/原维度查明是已经升级处理的同一/关联阻塞未解，应沿已用层到USER-DECISION，不另给两轮/重进ARCHITECT。 |
| expiry001 | IF05真实重读的**导出消费者**漏接；原AD004模块错误恢复、AD001清理回滚后权限有邻接影响。 | 新消费者反例，沿原契约修接线/协调；不等于AD001再次未恢复。旧主库重载/队列及维护要回归。 |
| expiry004 | AD010原为全清捕获同意时序，AD013为开启持久化前上报；新反例为**关闭成功后payload构造触及null而丢事件/render**。 | 独立反例，S负责同意/字段旧义务回归；不将已用AD010升级归零，也不自动把新null路径判为原时序失败。 |
| ledger001、weight002/003/004 | 来源出口/缺入口/控件禁用/输入截断；与旧AD003/017/018共用表单影响，但其原日期重置/焦点/单位键盘反例不同。 | 新独立UI/导航缺陷；按源AC修复，旧AD016/017证据缺口不被新UI通过关闭。 |
| kit001/002 | 001命名使用AD009引入的工作文件链，有关联回归；AD009原问题是平台tmp所有权/物理清理。002是已有平铺需求未接入，非AD007解码或AD008宽度失败。 | 001与AD009关联而非同名即同因；002独立遗漏。保留AD009仅SDK3.18.0官方移动路径的已验范围；如新命名破坏清理则是该修复关联阻塞，不能当无关新号规避。 |

当前充分证据支持“多个独立遗漏/新增反例 + 少数旧设计边界回流”，不支持“15项均为旧架构失败”，也不支持“全都可重置成新周期”。正式升级最终归属由root/评审官消费有限架构说明与原维度证据，不由QA凭共享模块结算。D-223修复授权不是代替真实业务取舍的决定。

## 6. 架构最小事项、Q-TR-001及测试迁移

只需先收敛三个有限技术事项，不重做整套架构：

1. **损坏记录的读取资格与原文边界（G1/G3）**：todo整条null应判损坏已明确。确认在现有 `READ_* / isReadError / IF06` 下拒绝受损源普通写，或提供确有契约依据的无损更新；显示可修复、用于计算的副本及原始持久对象必须分离。保留已经明确的裸数组、dueISO null/空串兼容；不要无依据把全部旧字段归一化都改为硬拒绝。ledger坏日期可修分组、不可计算金额错误、总览整数验证不同，不能共用严格validator一刀切损坏全部模块。
2. **内部扫描失败（G2）**：同步返回提醒的既有页面契约与持久化失败回滚怎么同时满足；失败不可由下一无关设置提交，任何临时去重只可是明确非持久会话状态。覆盖前序用户写回滚与后序扫描的确定交错，不能“出队才拍快照”仍包含同步污染。此项是实现技术决定，不请求用户批准违反失败保全的新行为。
3. **导出刷新与队列（G3）**：原导出按钮如何取得主库新读、与在飞写/维护串行，避免exportBackup队列内再等待同队列reload。保持只读/不seed/不损坏恢复写与12键信封。G6关闭事件白名单已由源规则明确，不需另定业务政策。

**Q-TR-001冲突已核实但未裁**：`R/expiry/prd.md:675,1496–1499`（DoD20）要求items非数组保副本后重置；`D/architecture.md:93–95/IF05`与project A29要求集合类型错误保原文、单模块错误、禁普通整库写。③TC011/a2观察到重置并保副本，不能据原文保留就签终态PASS。只待①/用户确认该参数终态及适用优先依据；本席不代选。独立可继续：合法JSON数组内null/bad字段、非法JSON原有恢复协议、健康库/未知IO禁写、全部15已确认入口反例。修复不借机改变items非数组分支。

**测试预期迁移风险**：`miniprogram/tests/todo-store.test.js:143–154,222`及`todo.test.js:541–567`存在脏数据归一化/直接对拍normTasks旧断言；`storage-queue.test.js:415`有用户写失败不得抹扫描位的反向交错（其扫描写成功正证应保留）。新修复不能删这些测试凑绿：QA逐条区分纯函数归一化、存储入口/导出无损约束、用户失败而扫描成功、扫描自身失败四种模式，记录原预期→源AC/契约→新适用模式→原红与新验证，交T独立复核。本段未修改或执行测试。

## 7. 平台风险与后续运行就绪条件

| 平台风险/来源 | 关联TC/组与最低方法 | 当前结果与边界 |
|---|---|---|
| expiry platform-risks OF-01/02；weight WT-P03；architecture §4 | G1/G2/G3：真实异步wx失败/hold与值隔离；同对象第二写/cold；必要队列交错有明确屏障和故障命中。 | 旧③反例充分；修后NOT-RUN。永久介质/真机容量不是本次模拟器可签范围；不因暂时只有模拟器就填N/A。 |
| project P7/R-0/HZ/CT/SA/LAY；对应设计令牌/原型 | G3/G4/G5：真实入口、同实例返回/生命周期后新读；新增入口/错误态/保存中/未知日期组/平铺实际截图与原型对照，44px及安全区适用。 | 本次未操作/未读新图。焦点旧AD017仍BLOCKED；已有完整页面截图不能代控件焦点。 |
| kit KIT-P02/P08、P03/P06；AD009官方移动契约 | G5 TC035–040：实物字节/尺寸/path；受控普通失败与权限拒绝、真实去设置接线；文件分类/在途/冷清理。 | IDE真实成品可验；原生选图、真实相册落地/最终系统命名、后台隐私声明/真机大图仍按实际前提保留。不得改写平台tmp去强删。 |
| todo TP02/03、weight WT01/02、ledger LP01/02/03 | G4及旧AD016关联：受控候选可验回填/晚回调；真机录音/真实AI按原必需断言单列。 | 未授权真实AI调用；输入/回调证据不能称服务通过，也不把所有受控客户端回归升级为真实服务。 |
| expiry F05/PRD§12统计隐私；IF01导出 | G6及G1/G3：合成reportEvent/clipboard边界校验时序与完整白名单，真实页面入口。 | 无真实外发；受控客户端可证本契约，不证明后台收到或真实剪贴板/相册已写入。 |

运行前由指定集成/GUI负责人按 delivery 核源码/运行构建、角色、合成数据及恢复快照；继承root最新CLI连接前仍需新读实际页。原生系统确认须确认动作真正完成后才断言，同页恢复必须读目标键，不统计todo读代替main读。坏源导致旧动作不可达时，先按架构允许行为拆“拒写保全”和“可达动作故障”两层，不拿hit0或预先修复夹具冒充原链通过。

## 8. 交接与本段结果

- 本段接入核对：15项证据充分、0项需退回③补齐才可开始定位；不是15项修复PASS。原确认15 FAIL（4 P1/11 P2）；本批修后15 NOT-RUN；Q-TR-001独立BLOCKED，未改③统计。
- 本段产物仅本文件；未创建不必要重放脚本。原始数据已足以定位，后续QA按实际修复diff写最小红→绿用例。原件及原失败保留。
- 07:07:34 +08结束核验：同一264项initial-baseline再次PASS，`changed_files=[]`、aggregate仍`4dca28ae…`；本文UTF-8严格解码成功、无U+FFFD，逐BUG表15行且15个唯一ID。此为文件保护/报告完整性检查，不是业务回归。
- 下一席：有限架构解释上述3项及与旧升级的关系，mini唯一维护共享代码，随后按G1/G2/G3首个可运行业务切片交QA；G4/G5/G6独立路径在其依赖满足时继续。高风险组C/S/T与评审官仍须齐，不以本接入代替。
- 资源：未取得/操作GUI，无SDK控制器、在途写、待确认弹窗或未知业务副作用，无测试进程要交接；原IDE服务保留。停写本文件后本席结束释放名额。后续仍归原DEV周期与③TEST-review-20261119-01，不自动新开独立验收或改旧AD状态。
