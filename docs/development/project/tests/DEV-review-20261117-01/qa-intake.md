# DEV-review-20261117-01 QA 缺陷入口与验证路由

日期/执行人：2026-11-17（Asia/Shanghai），QA「测得全」`/root/qa_review_intake`。阶段：缺陷接入，尚未送修复版本。`run-id=qa-intake-20261117-01`；`fix_attempt_id=未分配（修前复现）`。

本段已完成：原探针 **20/20 REPRODUCED**，覆盖 **15 项确认问题及 1 项既有契约冲突**。脚本 exit 0 表示旧错误被捕获，不能作为产品 PASS。15 项 CR 在本段覆盖断言上均为 FAIL；所有修复回归、原生界面与成品验证均为 NOT-RUN。DQ-001 的现行契约与旧架构/实现不一致，交架构确认可恢复方案，不能按“接受部分删除”改判。

## 1. 输入、执行与证据边界

| 字段 | 本次事实 |
|---|---|
| 项目 / 唯一恢复入口 | `/Users/LXH/claude/CC Helper`；`docs/requirements/WORKING-CONTEXT.md` 顶部 C-019 |
| 用户授权 / 沟通 | D-220；`docs/requirements/history/conversations/2026-11-17-review-optimization.md` |
| 需求输入 | project / expiry / ledger / weight = 2026-11-16-4；todo / kit = 2026-11-06-3；具体 F 文件按现稿条款读取 |
| 缺陷输入 | `.e2e/reviews/2026-11-17-full-project-review.md` 及相邻 `.evidence/`；原件只读 |
| 代码与测试 | HEAD `9000bd6402f5e5ab037e79ccf58f4644b5e257bd`；[初始清单](initial-baseline.json) 中 **457 个 miniprogram/tools 文件**本次逐文件 SHA-256 均一致；无新构建包，本次直接加载磁盘生产 JS 与现有 `_page-helpers.js` |
| 基线核验 | 包工具 `baseline_manifest.py --root <项目根> --verify <initial-baseline.json>` exit 1，唯一变化为 WORKING-CONTEXT.md（主理人活动更新）；不隐藏该非零退出，不误报代码漂移。详见 [核验输出](qa-intake-baseline-verify.log) |
| 规范 | 实读 testing.md、documents.md、runtime.md、test-record.md；磁盘 package-manifest 版本 `2026-11-16-channel-boundaries-v4`；角色实际加载版本 unknown。N=2 含主会话，仅本席一个子代理，无再委派 |
| 环境 | macOS 本地 Node **v22.22.3**；隔离 wx 内存存储、Page 调用与 Canvas 调用记录；真实业务时钟在子进程冻结为 `2026-11-17T12:00:00+08:00` |
| 执行时点 | `2026-11-17T05:05:22.704910+08:00` 至 `05:05:23.335242+08:00`；完整命令/运行环境/源码及脚本摘要见 [运行记录](qa-intake-run.json) |
| 能证明的边界 | 使用生产模块/页面方法的隔离运行，可观察目标数据/状态/参数错误；没有 WXML 原生事件、实际授权、真实图像、相册落地、外网识别、真机证据 |
| GUI | 本席未取得或操作 GUI。主理人 05:05 已核 CLI 0.3.11 / Codex，loginExpired=false、versionRelation=equal、cliTokenRequired=false；真正 IDE 项目为 `<项目>/miniprogram`，currentPage=`pages/overview/index`、pageId=7。仅作为后续就绪线索，本席未复核；交接后须核当前运行版本和数据 |

执行原 `run-probes.cjs` 前发现其会覆盖旧 `probes*.log`。本次通过父 Node 进程的 `fs.writeFileSync` 白名单转存，仅把五个既定日志写到本周期 `qa-intake-*.log`；生产模块、子脚本、断言、冻结时钟均未更改。完整 Node `-e` 包装命令已存入 qa-intake-run.json 的 `command`。原 `.evidence/` 全部文件执行前后哈希一致，包含旧日志；不存在复制改写旧结果的问题。

没有 HTTP/云函数接口执行；本次接口为本地 JS 调用及 wx 异步回调。现有 `architecture.md:7` 已说明内部契约由该文件 §3.9 承载，不将独立 api-contract.md 缺失直接判为缺陷。

## 2. CR → AC → 最小正确预期 → 修复责任 → 必需方法

本周期新增 `TC-review-001`～`015` 为待实现用例组，子用例沿 `-a/-b` 后缀拆分；它们不宣称已全部执行。缺陷台账以 `BUG-review-001`～`015` 对应原 CR 同号，旧报告与 R 探针编号保留。以下 AC 均带模块限定，避免同名 F/AC 混淆。表内“当前结果”仅指已跑原反例的错误观察。

| CR / BUG / 级别 → TC | AC / 最小正确预期（独立于当前实现） | 修复责任及边界 | 必需测试方法 / 目标环境 | 原反例证据与当前结果 |
|---|---|---|---|---|
| CR-001 / BUG-review-001 / P1 → TC-review-001 | todo F-07 异常表、AC-07/10；ledger F-01-AC-09；expiry F-07-AC-13。区分不存在、IO 失败、内容损坏；未知读结果不准 seed/覆盖旧键；remove fail + 复查 IO fail 不得当删除成功 | 架构定主库/待办读状态与写入阻断契约；mini 修 `storage.js`、`todo-store.js`、app 及受影响调用者；QA 测试 | Node 注入三类读取结果；主库有/无 prefs、待办原数据；故障后普通写与冷读；删除失败/复查失败/真实不存在正控制。原生错误态入口另验 | R1 四场景：[初轮](qa-intake-probes.log)、[存储补充](qa-intake-probes-storage-extra.log)。主库三集合清零、旧 todo 被 new 替换、有 prefs 后第二次写覆盖、删失败误报成功；**FAIL** |
| CR-002 / BUG-review-002 / P1 → TC-review-002 | ledger F-01-AC-10、状态表“删除失败保留详情和原记录”（该文件:73）。失败后内存和持久层保持原账；下一次无关成功写不能提交此前失败删除 | mini 修 `pages/ledger/detail.js` 事务边界；架构确认 commit 使用纪律；QA 必测第二次写 | 详情真实方法→明确确认→只拒主键一次写→断言内存/盘→成功改免打扰→清缓存新 load；原生详情确认/失败出口另验 | [R15](qa-intake-probes-ledger.log)：失败后内存0/盘1，无关保存后盘0；**FAIL** |
| CR-003 / BUG-review-003 / P1 → TC-review-003 | weight F-02-AC-03/04/11/22、进入与连续操作表；F-03-B9/AC-19。67.5kg 与 135斤均为 **67500g**；数值与单位成组，手填/显式选择不被 onShow 偏好覆盖 | mini 修 `weight/add.js` 生命周期与回填接线；QA 保留 helper 用例并补整链 | Native Promise ready + onLoad/onShow/ready 微任务；jin 偏好+kg回填、135斤手填+语音/设置/后台返回、编辑路径；保存后冷读克数。模拟器同页面往返 | [R5](qa-intake-probes-extra.log)：回填67.5变jin，入库33750g；**FAIL** |
| CR-004 / BUG-review-004 / P1 → TC-review-004 | todo F-03-AC-01/02/05/06/11/12，F-07-AC-06。两个合法完成均成功则 A/B 都完成；撤销只退最新目标及其生成条，失败不丢其他成功变化 | 架构明确读→校验→改→写串行边界；mini 修 todo-store 与 list/detail/add 等写入口，不能只修通用 helper 后保留页面全量旧快照写 | 两个独立页面实际动作，暂停 A 的 wx 写回调，确认 B 已进入竞争路径，再释放；记录顺序、最终状态和新 load。扩完成/撤销、编辑/清空及失败后下一写 | [R4](qa-intake-probes.log)：真实页面方法在受控异步交错下 A=false/B=true；**FAIL** |
| CR-005 / BUG-review-005 / P1 → TC-review-005 | expiry PRD §11 稳定性（:1264）与 F-07 损坏副本约定。保副本是破坏性重置前置；副本写失败，原损坏字节必须仍在，不得靠后续普通保存覆盖 | 架构定恢复/可写状态；mini 修 app 损坏分支与 storage 写约束；QA 检查副本与主键各失败点 | 副本 fail/主键 success；副本 success/主键 fail；两者 success 正控制；失败后普通写+冷启动；逐字节比较原主键/副本，错误反馈不得声称已完成重置 | [R16](qa-intake-probes-storage-extra.log)：副本不存在、主库空数组，原文丢失；**FAIL** |
| CR-006 / BUG-review-006 / P2 → TC-review-006 | todo F-07-AC-04/10、模块清空规则。成功仅清 todo 数据/草稿/识别/撤销；其他模块草稿、数据与密钥不变；失败/取消全保留 | 架构定会话归属；mini 修 settings 清理范围与消费者挂接；QA 不把全量清理当模块清理 | Node 多模块草稿/待办撤销前置，cancel/fail/success；模拟器“记账已填→设置todo组→确认清空→返回同表单”并核同对象 | [R2](qa-intake-probes.log)：记账123.45变空；**FAIL** |
| CR-007 / BUG-review-007 / P2 → TC-review-007 | project A17；weight F-02 来源表、AC-22。总览取消回原总览位置/快捷焦点，未新增；子层先关闭。保存仍依来源表去首页 | mini 分离保存/取消导航；QA 修现有错误断言并保留原红例；审C独立复核预期翻转 | 保留真实来源栈，空表/已填/日期或单位子层，cancel/back/save 各测；模拟器保存总览实例/pageId/滚动与新读记录数 | [R6](qa-intake-probes-extra.log)：redirectTo weight 首页；**FAIL** |
| CR-008 / BUG-review-008 / P2 → TC-review-008 | project F-01 单卡失败表、A29；ledger F-01-AC-09。非法记录字段显示该卡读取失败+查看出口，其他卡可用；合法空与旧版本缺省数组仍合法 | mini 修 overview 聚合边界，必要 validator 由架构定；QA 逐字段异常与合法正控制 | 生产 reader→卡片渲染，amountFen/weightG 非法；有效整数/空数组/迁移缺字段对照；冷读损坏数据及不篡改原数据；恢复后重算 | [R7](qa-intake-probes-extra.log)：ledger无错且¥0.00、weight无错且null；**FAIL** |
| CR-009 / BUG-review-009 / P2 → TC-review-009 | expiry PRD §6.4 分类名称不可重名（:621）；F-04-AC-01/03及关键例子。相同合法名称竞争只产生1类；拒绝/写失败留输入，可重试 | mini 修 category 与 add 分类创建入口；架构确认事务内唯一性 | 双击本页及 category/add 两实例竞争，延迟首写并记录两个动作进入；同名只1条、不同名各1条、首写失败后重试1条；冷读分类集合 | [R8](qa-intake-probes-extra.log)：同名custom两条；**FAIL** |
| CR-010 / BUG-review-010 / P2 → TC-review-010 | project A29及只读重试规则（:78）；关联 ledger F-01-AC-09。解除故障后重试发起新读，清错误、展示原数据，不 seed、不发识别/授权/业务写 | 架构定重载入口和 ready/state 更新；mini 修 app/overview 及受影响消费者 | 实际 app 初始化→一次失败→解除→页面重试；读取调用增量必须>0、原记录可见且盘未写；复用ready页面影响回归 | R9两场景：[页面](qa-intake-probes-extra.log)、[真实app初始化](qa-intake-probes-storage-extra.log)。重试新读0、loadError仍true；**FAIL** |
| CR-011 / BUG-review-011 / P2 → TC-review-011 | kit F-03/AC-01/02、F03-B2/B3/B8；F-02/AC-03。提示对应实际测量产物且保存同一路径；换图/目标后不得保存过期产物；测量失败不能按0KB达标 | mini 修 img.js 产物状态/保存链；QA 检查调用与真实产物 | Node受控大小：0.9/0.75=600KB、0.6=180KB、目标200KB，保存必须为测量路径；最多5次/计数/读取fail/换图换目标；真实图片导出文件字节数与页面提示核对 | [R10](qa-intake-probes-kit.log)：测q0.6，存q0.9，显示tries0；**FAIL**（读取失败/换图分支尚未执行） |
| CR-012 / BUG-review-012 / P2 → TC-review-012 | kit F-04/AC-03、F04-B4；选图列表支持删除。缩略图、预览、导出使用相同顺序/集合 | mini 修 collage 有序图片源；QA 用带A/B/C与四角标的图作独立判据 | 页面选图/上下移/删除事件→生产计划→draw/export；移动并删除后顺序/数量一致；实际成品目视，不能仅看data.imgs | [R11](qa-intake-probes-kit.log)：UI B/A，画A/B；UI只A仍画A/B；**FAIL** |
| CR-013 / BUG-review-013 / P2 → TC-review-013 | kit F-04 长图交互参数0/10/20/40px、F04-B8、AC-05。两张高100px，gap40时第二张top=**140**，总高=240 | mini 对齐 collage.plan 与 kit.stitchPlan 参数；QA 页面到helper接线 | 使用真实页面输入与真实helper，gap0/10/20/40逐个算；导出缩放下间距按同一比例；实际成品核间距 | [R12](qa-intake-probes-kit.log)：gap40但top100；**FAIL**；旧探针共用R11状态，新回归须单独fixture |
| CR-014 / BUG-review-014 / P2 → TC-review-014 | kit F04-B5等比、不裁切、不变形，AC-05；F04-B6/AC-04高度上限。宽高/位置使用一致缩放，四角不丢 | mini 修 collage.exportStitch；QA 同时检查逻辑尺寸与真实图 | 统一宽1000、画布640时全部坐标/宽高同乘0.64（或等价context scale）；小宽、非方图、高度边界；棋盘格/四角成品尺寸与比例 | [R13](qa-intake-probes-kit.log)：canvas640、draw宽1000/高640；**FAIL**；旧探针共用前态，新回归须隔离 |
| CR-015 / BUG-review-015 / P2 → TC-review-015 | kit F-04/AC-02、F04-B3；F-02/AC-04权限拒绝。普通系统保存第3张失败仍尝试其余，9次完成后准确汇总8成功1失败及原因 | mini 修 collage.exportGrid 批量结果；权限统一沿kit内核，QA核分类 | Node第1/3张fail、全成、全fail，9次结果与汇总相等；权限拒绝单列按内核引导，不循环授权；模拟器/真机实际产物与相册核对 | [R14](qa-intake-probes-kit.log)：应9次仅3次；**FAIL**；全成错误提示仅静态发现，尚无本段运行结果 |

上述源文件归属均为生产小程序开发，QA 只修测试与证据。尚无 AD-ID/本轮 R-ID，待后续正式审查分配；不得把报告里的 R1/R15 与其他历史 CR 同号当成同一问题。

## 3. P1 先行断言与反例有效性

1. **读失败的二次写**（TC-review-001）：主库分别预置1条物品/账目/体重、todo预置existing；未知IO失败后主动保存设置/新增todo。故障未解除不得破坏旧键，解除后重新读取再执行合法新业务，existing与new应并存。验证失败返回/UI、写调用、原始字节和清缓存后的新读取；不能只看toast。真实不存在是必须通过的新建正控制。
2. **失败删除后的无关提交**（TC-review-002）：A=12300分，删除确认后只失败一次setStorage；确认失败完成后A在内存和盘均存在。随后成功改dnd，再清模块缓存/重建runtime冷读A，金额/id不变；另测真正删除成功后A确实消失。原R15已验证“失败→第二次写”，但其盘读来自wx替身map，尚未通过生产load冷启动，因此冷读是修复回归必补项。
3. **单位与生命周期**（TC-review-003）：jin偏好、空表确认回填67.5kg后，必须执行onShow以及ready后的异步刷新再保存，结果67500g。手填135斤+手选日期/备注后经过语音/设置/后台返回，仍为135斤/原日期/备注。另测编辑与新建初始化，避免用“不再刷新任何东西”破坏新建默认单位或密钥状态更新。测试不能替换applyPendingVoice/reloadUnit来绕开故障点。
4. **真实竞争点**（TC-review-004/009）：两个有业务资格的独立动作分别有成功正控制；记录首请求进入写/事务且回调未完成、第二请求进入队列/读改写路径的事实，再依次释放。不能用顺序await两次、仅Promise.all却无屏障、或让第二动作在早期校验被拒来证明并发安全。修复若串行队列使第二次读取延后，须观察其等待与随后读取最新状态。todo列表完成不能继续绕过事务全量save旧副本。分类同名冲突才可拒第二次；不同名两次合法新建应都成功。
5. **恢复副本门槛**（TC-review-005）：原始坏JSON含`recoverable-fragment`。备份fail时比较原主键逐字节不变，随后普通写仍不覆盖；故障解除、恢复成功后才允许正常写。副本success但主键fail也保留原文的可恢复副本。两者成功按既有“保副本重置”规则断言，后续副本清理时点由架构明确。不能只断言 `corrupted=true`。

当前探针方法有效地捕获了对应错误，但不是完整正确行为用例：

- `_page-helpers.js:44` 的 showModal 自动回 confirm=true，取消分支不在本段证据内；原生执行需实际接受/取消弹窗后等待请求完成，再读同对象。
- R5从handoff合成字段开始，没有真实语音核对页点击/外部识别；R6记录导航调用，没有验证原生来源栈/滚动/焦点；Canvas只是调用记录，没有实际图像像素。
- R4明确hold首写回调后调用第二页面，足以证实旧读改写交错；R8只覆盖同页连续确认，未覆盖跨入口竞争。
- R1删除误报成功的运行场景只覆盖todo；主库同因代码 `storage.keyStillExists` 的fail→false为静态核对，修复后主库也须实际注入。
- R12/R13使用同一collage实例并继承R11状态；原错误观察成立，但修复R11后可能让后续探针因数组变化提前失败。应拆独立正确行为回归，不能把旧汇总脚本第一个不再REPRODUCED的assert当所有问题已修复。
- R9-startup-retry的同步throw用于证明恢复入口是否重新读，不主张真实wx故障发生频率；修复回归同时覆盖官方回调式fail。后续用真实wx异常分类须按架构核定，不照抄合成errMsg当唯一平台契约。

## 4. DQ-001 契约缺口（交架构，不代选部分删除）

| 项 | 当前事实与后续要求 |
|---|---|
| 既有来源 | 审查DQ-001；旧 `reviews/DEV-project-20261113-01/wf3-correct.md` R-3（SUGGEST）及 `handoff-dev.md` 残留；保留历史分类，不伪称本次全新缺陷 |
| 权威正确预期 | expiry **F-05-AC-11**：取消/失败后所有数据和临时态保留；**F-07-AC-13**：所有模块、密钥、草稿、识别结果、详情引用保持且不显示已清空。只有成功的F-05-AC-12/F-07-AC-14才失效旧草稿与回调 |
| 契约冲突 | `architecture.md:183` IF-project-03保留“先删主库、再删附属键/待办”；`data-model.md:73`明确无跨键事务。生产 `storage.js:572`与settings部分失败分支符合旧架构，却不足以满足上述失败全保留AC。该静态比对为 **FAIL** |
| 本段运行 | [R3](qa-intake-probes.log)重现密钥删除失败、clearFailures可见、草稿456.78保留、随后保存后账目数1。**初始主库没有业务记录**；这不能证明四模块旧数据被删除或全部可恢复。保留原记录，不把证据扩大 |
| 不能采取的验收捷径 | 仅在部分失败时全局清草稿，会直接违反“失败保草稿”；仅要求R3旧草稿不能再保存也错误：若失败全保留实现正确，用户在失败后合法继续保存本来允许，应断言旧数据仍在且无意外重复/丢失。不能将 `mainDeleted=true` 定义成成功来避开失败AC |
| 待架构明确 | 失败/取消/成功的线性化点；主库、todo、prefs、副本、密钥的恢复范围；补偿写本身失败/配额不足/进程中止时如何保有可恢复原文与禁止不安全新写；读重试与全量清空/其他写的竞争顺序；成功后会话失效与迟到回调策略。不能把原始密钥写进日志/证据 |
| 待执行组 | `TC-review-DQ-001`：四模块各1条+prefs+合成密钥+损坏副本+各模块草稿/识别/详情/撤销；先取消，再逐个键删除失败，按架构方案加补偿失败与重启恢复；失败完成后逐键新读/冷启应保留原状态，随后合法无关写不能丢旧记录；全部成功后所有适用键清空、旧回调不复活，重试幂等 |
| 当前状态 / 责任 | 现行契约静态不一致 **FAIL**；完整四模块故障回归 **NOT-RUN**；恢复方案 **BLOCKED（待架构决定技术契约）**。架构负责方案，mini负责实现，QA负责回归；仅确需改变用户业务承诺时由主理人请求需求裁定 |

## 5. 测试预期迁移与覆盖维护

| 改动文件/行为 | 当前依据与原红例 | 后续测试要求 / 当前状态 |
|---|---|---|
| 本段生产代码 | 本席零修改，457个初始清单内代码/工具文件一致；不进行无关npm/mutation重跑 | 修改覆盖以修复diff补齐；当前表为计划，所有修复验证NOT-RUN |
| 原复现执行的日志位置 | 原脚本会写旧证据；仅父进程转存五个log，脚本/断言/子进程均未改。20场景输出完整、原目录哈希一致 | 方法调整仅证据位置，无正确行为预期翻转；审C可据run.json重核 |
| `tests/t-weight-001-pages.test.js:260`取消断言 | 原预期=总览取消redirectTo体重首页；正确预期=回原总览。依据weight来源表/F-02-AC-22与project A17；R6为原错误红例 | QA后续改该断言并记录原→新、需求版本/范围，不能把保存行为同步改错；审C独立复核。本段未修改 |
| `tests/t-weight-001-pages.test.js:357`回填测试 | 仅直接applyPendingVoice，遗漏onShow→ready.then→reloadUnit；R5暴露错误 | 保留已有局部保护断言，新增完整生命周期与落盘新读，不用删除局部断言换绿。本段未修改 |
| 历史全清与读状态守卫 | 旧架构IF-project-03、数据模型四态与失败仅核failures可能需要迁移 | 先取得新契约依据再改测试/门禁，记录原红例。断言变动要有定向反例证明能抓住错误；不按实现倒推预期 |

## 6. AC/平台风险回链与原生边界

| AC / P-ID | TC | 要求的方法 / 环境 | 本段实际方法 | 当前结果 / 解除条件 |
|---|---|---|---|---|
| 本文15项CR关联AC | TC-review-001～015 | 表2所列隔离故障/生命周期/竞争+必要原生入口+产物 | Node生产方法合成输入；见逐项日志 | 对原错误断言FAIL；每条完整AC及修复回归NOT-RUN，不按组数给整条AC PASS |
| DQ失败全保留；IF-project-03 | TC-review-DQ-001 | 架构明确恢复方案；逐键失败、冷启、并发、会话 | 静态契约比对+受限R3 | 契约FAIL；完整运行NOT-RUN；方案BLOCKED |
| expiry OF-01/02（历史异步写/容量依据），weight WT-P03；L63/L64读取保护 | TC-review-001/002/005/DQ-001 | fail回调故障注入+实际页面错误/恢复；迁移受影响时加对应冷启动 | 合成Node；未联网重核平台口径 | 本段不新增平台事实；原生NOT-RUN，架构/安全需核本次适用项，不把旧“已闭环”继承为PASS |
| KIT-P01 / 压缩实测 | TC-review-011 | 真实图片、实测文件字节数、保存路径一致 | Canvas/fileInfo替身 | NOT-RUN真实产物；Node夹具不是实测JPEG曲线 |
| KIT-P02、KIT-P08 / 相册拒绝与声明 | TC-review-015及011～014影响面 | 原生保存/拒绝/去设置，保预览；适用真机与平台前提经架构/安全核 | 无原生操作 | NOT-RUN；声明未核项保留待核，不因本段没使用就填N/A |
| KIT-P03、KIT-P06中本次拼图/压缩部分 | TC-review-011～015 | 真实Canvas成品、比例/边缘/间距/尺寸、适用大图边界；必要真机 | 调用记录 | NOT-RUN；不扩大到二维码/拼豆/全部11族，也不宣称全部真机已验 |
| WT-P01/02真实语音、todo TP-02/03 | TC-review-003关联边界 | 真实识别/授权另沿既有L3；本次先验“已确认回填→保存”的客户端链 | 合成handoff结果 | 本段无外网/API，真实识别NOT-RUN；已知边界保留，修复回归不得以mock声称识别通过 |

后续原生验证先由主理人/集成负责人确认版本、项目路径、角色与合成测试数据；共享模拟器现有数据需要保护及回写核对。先取得GUI移交回执，再查询元素、input/tap、实际确认/取消、等待完成、读取同对象。界面变化要用同状态原型/截图做视觉核对；本段无截图，视觉NOT-RUN。

## 7. 分段续跑与退出条件

| 段 | 输入与执行范围 | 自然检查点 / 退出 | 受阻时可继续 |
|---|---|---|---|
| I：本段入口 | 旧版本、15CR、DQ；原探针20场景 | **已完成**原反例确认与路由，日志冻结后停止，不提前构建所有新测试 | 无剩余执行；转架构 |
| A0：契约 | 架构消费本文，明确读状态、写队列、损坏保护与DQ恢复；给mini任务/新基线 | 有可验证正确预期与故障/重试边界；DQ未决不改AC。QA不代设计 | 独立的weight来源/生命周期、图片接线可准备 |
| A1：持久化核心 | 修复基线/fix_attempt_id；TC001/002/004/005，DQ就绪才并入 | 原反例正确行为通过→失败后第二写/冷读→竞争与恢复；任一FAIL归对应BUG并停同因扩跑 | 单独生命周期用例；材料落盘后由主理人续派，不一次resume承包所有受阻项 |
| A2：生命周期及相关入口 | TC003/006/007/008/009/010；同基线相关共享层 | 新增/编辑/取消/辅助往返、恢复/分类竞争；Node通过后首条真实入口闭环+关键异常恢复 | 原生未就绪可先做独立Node回归，不给原生PASS |
| B1：图片链 | TC011～015；真实本地图与受控IO；需读取视觉规范与设计/原型定位 | 先页面→helper→Canvas→导出参数；再实际选图、调序、间距、保存/部分失败、成品字节/像素/相册结果 | 权限/真机受阻时保留BLOCKED，能做的实际成品/Node断言继续 |
| C：影响面与必需工程门槛 | 开发实际diff、以上证据、项目门禁清单、适用平台评估 | 按“原反例→同因影响面→项目必需全量”串行执行。新增断言/门禁改变须有独立预期与定向识错证据；全量mutation仅按后续明确适用门槛安排，本段不跑 | 无关文档补录不重跑已有效套件；同源码/依赖重型任务保持单负责人 |
| D：复核与交接 | QA全AC/P-ID回链、原始日志、真实基线；三维审查/评审官 | 修复回归与审查共同满足才关闭BUG；必需FAIL/BLOCKED/NOT-RUN不称开发完成 | 独立验收由用户发起既定入口；不得推迟当前必需AC后宣称全部通过 |

## 8. 排除项、计数与最小交接

| 保留事项 | 原映射 | 本周期处理 |
|---|---|---|
| OBS-1空态FAB | C-018；expiry F-01-AC-14 | 独立需求实施事项，未计入15CR，不扩本次修复 |
| OBS-2详情环心副标题 | C-018；expiry F-03-AC-07、DoD25、相应原型/门禁重锚 | 保留另周期待实施映射；不拿新口径责难当前原反例，不在本段改锚 |
| S-1剪贴板隐私落档 | C-018/D-217；kit既有平台查证待用户选择 | 保留原待决状态，本段不代选、不扩修复范围 |
| 报告§4过期当前值/退役编译入口 | C-019沟通记录已纳入维护 | 架构/主理人文档、mini配置；QA后续按实际diff作定点静态/编译入口核对，无新增本段产品FAIL编号 |

- 产品结果计数：15个CR相关原反例FAIL；DQ为独立契约缺口（静态FAIL、完整验证NOT-RUN、方案BLOCKED），不挤入“16个新缺陷”。原脚本20个REPRODUCED是证据数量，不能合计为20个产品PASS。PASS=0（产品验收）；N/A=0（本段没有用不适用豁免必需AC）。
- 原因归属：15项实现既有失败；CR-007并含测试预期错误，CR-003含生命周期覆盖不足；DQ是既有契约/架构不一致；本段无环境导致的原探针失败。转存旧日志属于执行证据位置调整，不是弱化断言。
- 计数：development_attempt=0、integration_attempt=0、已结束CR轮次=0；修前红例不消耗修复尝试。后续需由主理人提供fix_attempt_id及修复基线，复用本BUG/TC映射。
- 运行/副作用：五组子进程已退出，未留后台进程；测试数据只在子进程wx内存map中，未访问真实小程序存储/密钥/相册，无在途写或未知业务结果。本席无GUI/SDK操作权，无需关闭主理人使用的IDE/服务。
- 本段可供定位与架构决策，不能作为修复关闭材料。下一责任为架构师；QA后续由主理人按上述分段续派。
- 材料已写完并冻结：本文件、[运行记录](qa-intake-run.json)、[基线核验](qa-intake-baseline-verify.log)、[20场景汇总](qa-intake-reproduction-summary.log)、[初轮5项](qa-intake-probes.log)、[生命周期/总览/分类5项](qa-intake-probes-extra.log)、[图片5项](qa-intake-probes-kit.log)、[记账1项](qa-intake-probes-ledger.log)、[存储补充4项](qa-intake-probes-storage-extra.log)。原始输出未截断，注入错误产生的stderr完整保留。
- **本席在本段回传后停止写入。** 没有新增业务源码、正式回归测试、GUI操作或全量mutation；下一段须以新run-id保存新增执行，不覆盖本段红例。
