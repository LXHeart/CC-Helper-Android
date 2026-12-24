# 项目外壳（project）架构设计

当前版本：**v2.3**。周期：**DEV-review-20261117-01 / TEST15**。本次仅更正§3.8统计公共字段解释：AD020源码尚未修正，待原C定向判断及后续实现/QA，不代C/S或③验收。原v2.2三组独立QA限定PASS及合稿事实保留，不能作为AD020通过证据。恢复入口：`docs/requirements/WORKING-CONTEXT.md` 顶 C-021；沿D-220/D-221/D-223及旧CR/ARCHITECT计数，不开新升级轮。架构作者「立得住」；本次前字节/差异/依据见 `tests/DEV-review-20261117-01/test15-20261120/arch-telemetry-receipt.md`；原合稿与A3历史分别保留在`arch-close-receipt.md`和 [A3澄清记录](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/project/history/architecture-A3-clarification.md)。

输入：project/expiry/ledger/weight需求2026-11-16-4、todo/kit2026-11-06-3；原型 `prototype/index.html` 2026-11-06-4修订1。TEST15输入为同证据目录的 `qa-intake.md`、三份 `mini-{data,fields,images}-receipt.md` 及准确分段diff、三份 `qa-{data,fields,images}-record.md`。35生产文件整体基线 `test15-production-baseline.json` aggregate `24a3b80490a01103ed61b98918240e22bb82c205ac25c47cb9855952a82ca213`；HEAD `9000bd6402f5e5ab037e79ccf58f4644b5e257bd` 加既有脏工作区，不能只用HEAD代替。此前20反例/15CR+DQ初始输入仍属历史，不覆写为本次通过。

独立 **api-contract.md 为 N/A**：沿 D-010 零后端、零云函数、零账号决定，本次没有新增对接 API。既有设备直连识别由 `ai.js` 承接，本次不改其网络协议；不能把“本次无后端契约”说成全项目无网络请求。实际本地 JS / wx 回调契约以 §3.9 的 IF-ID 版本为准。模型见 `data-model.md` v2.1（其所引v2.2 §3.9与本版相同，模型无需改版）；TEST15任务入口为 `tasks/T-review-001-test15-contract.md` v1.2，原任务 `tasks/T-review-001.md` 保留周期回链。旧 11 份任务属于已结束周期，不再作为本次排队清单。

## 1. 端组合、当前基线与范围

仅原生微信小程序；无管理端、服务端或云函数。`app.json` 当前 35 页，`pages[0]=pages/overview/index`，五模块由总览抽屉进入；`pages/tools`、平台 tabBar 和 custom-tab-bar 已退役（D-213），不再有 AS-1 待选。默认原生导航栏沿 D-175；本次不变 IA。

主库由 `utils/storage.js` 管理 expiry / ledger / weight 及偏好；todo 保留独立键与 `todo-store.js`；密钥由 `ai.js` 持有独立键。主库 **schemaVersion=5、14 根字段**；todo **version=1**；D-214 待办信封决定已生效。页面持有的列表/表单只负责展示或未提交输入，不能充当下一次整库写入的权威快照。

原周期A为CR-001～010+DQ-001，B为CR-011～015；TEST15在该周期内修复15个③确认BUG，依次为数据6项、账目/体重字段与表单7项、图片2项。Q-TR-001、S1、OBS1/2及AD016/017原未决/证据缺口仍按C-021和原记录保留，不能由本次限定PASS关闭。

## 2. 技术选型与最小增量

| 维度 | 本次沿用/决定 | 边界与依据 |
|---|---|---|
| 小程序 | 原生 WXML/WXSS/JS | 既有项目；不改 Taro/uni-app |
| 后端/管理端/账号 | 均无 | D-010 / D-019 / D-172；不新增服务、账户、JWT 或运维成本 |
| 存储 | wx 本地异步主库 + todo 独立键；密钥维持独立 | D-187 / D-214；业务 schema 不 bump |
| 导航 | 总览栈底 + 原生返回，无 tabBar | D-213 已裁；旧方案 B 的逐页来源快照不采用 |
| 清空恢复 | **单个完整撤销日志键，最后移除它才提交清空** | D-221；仅为现有失败全保留 AC 补齐技术实现，详 §3.4 |
| 部署与依赖 | 既有开发者工具项目；无新依赖/后台进程 | 发布/提审仍由用户执行；本批 Git 保留未提交 |

不采用仅内存快照补偿：删除后进程退出会丢补偿依据，且补偿写也会失败。不采用分片恢复日志：逐片删除途中失败会使已删片失去回滚来源。不迁移为所有业务+密钥的单信封：会牵动 todo 独立存储和密钥隔离，超出本批必要范围。普通“再换删除顺序”不能修复跨键失败。

已用 `utils/storage-runtime.js` 统一原始读状态、维护闸门与排空能力，主库和todo保持各自队列。TEST15复用这些设施，无新增持久键、schema、依赖、后台进程或状态库；§3.4撤销日志是D-221已存在的周期设施，不是本次新方案。扫描仅增加调用内局部副本/结果与两页面展示资格；图片复用既有work-files，均不构成第二套持久状态。

## 3. 系统设计

### 3.1 原始读取分类与可写资格（CR-001/005）

原始读取只返回 `PRESENT(raw)` / `ABSENT` / `IO_ERROR(code)`，再做 JSON/结构/版本校验。成功回调的 `null`、空串或非预期类型是“读到内容但不合法”，不能据此判键不存在。保留已有明确旧格式兼容（todo 裸数组、主库旧版缺失的新字段），不扩大宽容默认值。

`getStorage` fail/同步异常不等于不存在。最小可靠判法：失败后调用异步 `wx.getStorageInfo`，仅其成功返回的 `keys` 明确不含目标键时判 `ABSENT`；包含目标键或枚举也失败均为 `IO_ERROR`。读取、枚举与写入在对应队列/维护闸门内排序。未核实的 errMsg 文案不得作为唯一不存在判据；原回调内容不直接入日志。`removeStorage` success 可作为本次删除成功证据；fail 后仍须上述存在性复查，复查未知返回失败/待确认，不能返回成功。

主库可写资格与页面占位分开维护：初始化未完成、IO_ERROR、未知版本、损坏恢复未完成或清空恢复中，均禁止 `save/commit/commitInternal/savePrefsQuiet` 产生普通写，禁止设备标识 seed 与损坏副本清理。失败占位库只能用于安全渲染，不能因 `core.getDB()` 返回对象就获得写资格；阻断要发生在修改共享内存之前。读取错误不清原主键、不重置计数、不触发上报。

`storage.load()` 携带读状态、可写资格与模块错误信息；未知读取不发布为空库。todo 新增 `READ_IO_ERROR`，原 `isReadError` 仍是唯一消费判据；`empty` 是合法首次新建，`corrupted/badVersion/ioError` 均拒写。组合导出必须同时检查主库与 todo 的读取完整性，错误不给“完整导出”产物。

### 3.2 主库提交、todo 事务和重试（CR-002/004/009/010）

- 主库继续以 `commit` 出队时的 `core.getDB()` 和模块计数为快照；页面必须在回调内重新定位业务 id、校验、修改、保存。`ledger/detail.onDelete` 不得在 commit 前删数组；同因核对所有 `storage.commit` 调用，不重构无关业务算法。拒绝/异常/写失败均保留前态，Promise reject 也必须完成回滚并释放队列。
- 分类新增与重命名的最终重名检查都在事务内，按最新分类集合判断，两个入口同一规则；页面提交中锁只阻止同实例重入，不代替事务内唯一性。冲突保留输入、不给“已创建”，不同名称的合法竞争都能成功。
- todo `decodeRaw` 在一次normTasks后比较原数组条数；会丢整条记录（含null、非对象、无有效标题）即 `corrupted/tasks:[]/envelope:null`，原文不回写。真缺键/空数组、合法裸数组、dueISO null/空串及既有不丢条字段归一化仍兼容；不把纯函数容错等同存储可写资格。
- todo `mutate(fn)` **整个读→状态校验→fn→写→结果发布** 入同一队列。内部使用不再次排队的读写原语，避免等待自身；失败后队列继续可用。`clear` 与 mutate 同序。列表完成/撤销/取消完成/清除已完成必须提交动作和目标 id，不能再把 `this.tasks` 全量 `save`。add/detail 的既有 mutate 消费一起验证。损坏源在业务fn和write之前返回readFailed，清除已完成同属普通mutate；明确清空按IF03/07处理。页面显示可乐观反馈，但失败撤回自己动作并重读；5 秒撤销语义不改，成功埋点不能先于持久化确认。
- todo页侧公开全量 `save(tasks)` 已退役，底层内部写由mutate持有；生产页面不再调用。没有基准版本的全量替换接口不能用于业务更新；测试夹具不构成保留危险生产入口的理由。
- 页面主库重载由应用入口 `app.reloadData({readOnly:true})` 持有新的 Promise。每次前次请求已结束后的“重试”必须重新读盘；同一在途重试可合并。读取与在飞主库提交串行，成功后统一发布 `core.DB`、`globalData.ready/loadError/corrupted`，失败维持错误。overview 与 ledger 的直接重读统一消费，避免一页恢复、其他页仍挂旧失败 Promise。
- 总览普通重试只读，不做 seed、损坏重置、恢复写、识别或授权；清空的“重试恢复”是另一项显式维护动作。启动先执行必要恢复再读库；重新读取和旧异步结果不能越过清空闸门发布过期库。
- **提醒IF09**：`scanAlerts(onSettled?)`/`scanFinals(onSettled?)`同步返回数组，`scanAll(onSettled?)`同步返回`{alerts,finals}`；该结果只在深副本计算，是预览而非已提交提示。真实pass在commitInternal出队时按当前DB重算；scanAll普通→终局同一事务、至多一次主写，无变化不写。内部false/throw/reject恢复修改前DB/EVER_ADDED/FAV_HINT_OFF，quiet仅安全日志、不toast；失败位不得被下一无关写提交。同步apply内发起save，不能await后嵌套同队列或延长inSyncNest到在飞窗口。
- 完成回调一次接收`{ok,alerts,finals}`，成功给实际新增提示的隔离副本，失败给空提示；回调异常不改变提交结果。home/alert以完成结果刷新/提示，hide/unload或新一轮展示抑制迟到回调，alert完成后仅render(true)，不递归扫描。前序用户写失败后后序扫描仍可独立成功；重复扫描出队复核避免重复实际提示。无需新会话去重表。
- **导出IF01/05**：`exportBackup(now)`在原主队列内直接调用不排队的`loadNow()`真实读LS_KEY及prefs，再`publishReady`发布结果；不得先凭旧readError拒绝恢复，也不得队列内await app.reloadData。只读、不seed/保副本重置/清损坏副本/写设备标识。校验新DB后经独立todo队列取信封并组装，主队列保持到payload完成；顺序是前写完成/回滚→导出新读→后写。维护入场/中途冲突拒产物，不等正在等自己排空的维护操作。两物理键各有读取时点，不承诺跨键原子快照。
- settings onExport/copyExport没有pending guard；本批未新增该按钮功能。每次已准入导出请求由主队列串行并新读，同页源纠正后下一次请求应恢复。失败不给JSON/成功提示，不用冷启替代同页新读义务。

### 3.3 损坏副本与恢复（CR-005）

只有成功读到原文且确认内容损坏才进入原有“保副本重置”流程。按一个受保护的恢复操作串行执行：保存原始损坏值到 `_corrupted` → 读回校验完整一致 → 写重置主库并保留副本 → 才发布可写库/完成提示。副本保存或校验失败，零主库覆盖；主库重置失败，副本和原主键均保留，进入可重试错误态，普通保存仍被挡住。

副本是原文（字符串逐字节相等；旧对象保持类型和结构），不能先 parse/normalize 再作为“原始副本”。恢复重置不清副本；下一次**用户普通主库保存成功**才沿既有契约尝试清副本，清理失败保留并可在下次成功保存重试，不能反转主保存成功。损坏恢复与清空互斥，不允许刚清空成功后迟到副本写再次出现。todo 的损坏/未知版本继续错误态+重试/明确清空，不套用主库自动重置规则。

### 3.4 全量清空的可恢复协议（DQ-001，D-221）

权威 AC：expiry F-05-AC-11/12、F-07-AC-13/14。失败/取消全保留；只有成功才失效四模块草稿、详情和回调。旧 `mainDeleted=true` 的部分删除分支退役，不能作为业务结果。

**范围与入口。** 目标为主库、todo、prefs、损坏副本、`ai.KEY_STORAGE` 五键；原始值和存在位全部保全，不使用已归一化 DB 代替原文。撤销日志键 `shelf-life-manager-v1_clear_undo` 只用于本动作，模型见 data-model §2.5。只有用户确认清空才启动；取消零写零清会话。

**共享闸门。** 在第一个 await 前关闭新操作准入；排空已准入的主库和 todo 操作，再读取五键快照。清空期间新业务写、内部提醒写、prefs 写、密钥 `setKey/clearKey`、todo 清空均拒绝并保留输入；不能静默排在清空后继续提交旧草稿。已准入事务的内部写使用原事务资格，不能被新闸门错误打断或嵌套排队死锁。只读业务使用旧已确认视图（含维护期间密钥的只读获取），不能暴露中途删了一半的物理库。`alerts.scanAlerts/scanFinals/scanAll` 在局部预览及内部事务准入时检查写资格；同步阶段不改共享DB，维护中返回空预览/失败完成结果，不只挡最终save。密钥同步接口保留形状，通过共享闸门返回 busy/recovery 原因，原有读取失败也不得冒充“已清密钥”。

**阶段与线性化点：**

1. `PREPARING`：先查有无旧日志；有则先恢复，禁止覆盖它。五键任一读取未知，终止且零删除。把全部原值写入**一个完整日志键**并异步读回逐项相等校验；未成功不得删任何原键。日志写失败但结果未知时保留闸门直到能判定日志有无并清理/恢复，不把它当“没写进去”。
2. `DELETING`：在闸门内逐键删除主库、prefs、密钥、todo，**损坏副本最后删**；每步以真实完成/确认不存在为准，不能先重置共享内存。任一步失败就停止删除，转回滚。原 `todoStore.clear()` 的公开排队路径不能从已独占事务内递归调用；复用其受保护内部删除原语。
3. `COMMITTING`：五键均确认不存在后，删除日志。**日志确认不存在是清空成功的唯一提交点**。随后在释放闸门前同步重置内存/计数、发布 ready 成功状态并执行全模块会话失效，再展示完成。若最后删除 fail 且复查 IO_ERROR，进入 `OUTCOME_UNKNOWN`，不给成功或“失败已恢复”的结论；保留会话旧视图及禁写，重试先判日志存在性：仍在则回滚；明确不存在且五键仍为空则完成成功。不能根据未知结果盲目补写或继续删。
4. `ROLLING_BACK`：从日志恢复五键的原值/原本不存在状态，并逐项读回验等；同进程 DB/计数/草稿/详情/识别状态保持清空前有效态。所有原键恢复确认后清日志；日志清理也必须确认完成才放开普通写，避免下次启动回放旧快照覆盖新写。返回 `failed` 表示完整失败终态，所有原键与临时态保留。
5. `RECOVERY_REQUIRED`：回滚写或校验/日志清理失败，保留完整日志和内存旧视图，禁止普通写、再次清空和正常导出，显示“数据恢复未完成/重试恢复”，不显示空态/已清空/部分清空。本次有界尝试即返回维护状态，后续由启动一次恢复或用户重试驱动，不后台轮询。恢复成功清日志、重新读库后再放行；随后合法无关保存必须保留原记录。

**重启。** 启动在 seed、core 发布、提醒扫描及其他写前检查日志。有效日志存在一律按撤销恢复（包括刚保存日志就退出、删任一原键后退出、五键已删但日志未删）；日志未知/损坏/版本不认识时保持只读错误、保留日志，不清空不猜。日志不存在按正常读取；若上一进程已完成最终日志删除，原键空即成功清空后的新启动。会话草稿本来仅在进程内，不能承诺操作系统终止后重建未持久化表单；**本实现不得在失败分支主动清这些临时态**。这不是新增草稿持久化需求。

**必要性/成本/退出。** 撤销日志是已删原键的重启恢复来源；没有它，内存补偿不足。日志含完整五键，可能超过单键或总配额；准备失败必须安全保留全部原值，不拆分、不先删除腾空间。容量按实际序列化/平台结果验证，不能把各键单独可存误当合计日志可存。恢复中的密钥副本仅同设备内部使用，不进导出、埋点、异常正文、日志或截图；成功/完整回滚后尽快删除。永久介质故障、系统清理本地存储等平台外部破坏无法保证立即可读/恢复，本实现只能不主动销毁仍存的原文；不得借此省略可注入的普通IO/配额/回调失败用例。

退出只有两类：所有目标及日志确认为空且成功失效会话；或所有原键恢复等价且日志清除，正常业务可继续。恢复未完是明确未闭环状态，不以“已有方案”或“已登记风险”报完成。

### 3.5 模块会话与页面生命周期（CR-003/006/007）

会话失效按 `scope=todo|ledger|all` 分派。todo 成功清空只清 todo 草稿表、todoVoiceFill/todoLocate、撤销和 todo 页面回填/详情引用；保留 ledger/expiry/weight 的草稿与密钥。全量成功才调用 all。复用现有页面 `invalidateSessionState`、识别 `recogSeq/formVersion` 与 `weight-handoff`，按路由/模块明确归属，不另建全应用状态框架。失败/取消不调用任何成功失效钩子；迟到识别结果必须经过既有版本检查，成功清空后不能填回；提交期间抵达的旧业务写按闸门拒绝，不能事后重放。

weight/add 的数值与单位是一组草稿：新表首次初始化采用偏好；已有输入、显式选单位、待回填或编辑态不因 onShow 改单位。空且未选单位的新表可刷新默认值。**语音只可向数值为空且单位未被显式选择的组，一次回填 text+unit；数值非空或用户已选单位时整组保留，即使候选单位相同也不单填数值。** 点击当前单位也算显式选择；切换单位的确认取消不新建选择意图。保留组时不新增自动换算或覆盖确认，候选编辑不解除原表单保护，其他合格的独立字段仍可回填。

备注只向**未被用户编辑的空值**回填。用户输入过或主动删空后，保留其最终值；以本表单会话的意图标志记住空值保护，不以当前空字符串代替“未触碰”。日期只在未被用户确认选择且候选日期有效时回填；显式选今天也受保护，打开后取消不算选择，候选缺日期或日期无效不清原值。备注的用户编辑标志随真正新表单/成功会话失效初始化，辅助页往返、onShow、识别重试和保存失败均不重置；备注初始化或候选备注回填不计作用户编辑。沿用 F-02 的连续操作规则及 F-03-B9/AC-19，不新增跨会话草稿持久化。

设置往返仍刷新密钥可用性。保存/取消导航分开：总览来源取消 navigateBack 保留原实例/滚动，保存沿现有规则进体重首页；home/list/stats 和编辑来源仍按来源表。日期/单位子层打开时先关闭，不新增保存。

### 3.6 模块读取与总览/完整导出资格（CR-008 / TEST15）

读取资格按用途区分，不能用一个严格validator替换所有模块。新保存仍是整数分/整数克；历史number或非空数字字符串只要转换为范围内安全整数，可在相应模块计算，不改写原值或类型。null/空串/布尔/对象、NaN/Infinity、小数和越界不可靠，不能Number(x)||0或取整造正常值。

- ledger模块`isReadableEntry`核对象、稳定非空id、收支type、非负安全整数createdAt和可计算amountFen；集合还核id唯一。index/stats检查完整模块集合，detail检查目标记录；坏金额/排序字段显示读取错误与真实主库重试，无假0或过滤坏条后的正常总计。未知分类保持“其他/分类异常”。
- ledger坏日期在其他必需字段可用时可修：`not-a-date`/无效日历日进入“日期未知”底组，当前月/历史月仍可达；不纳任何月计数、汇总、分类或图表。detail显示未知，既有edit日期为空且禁存，用户明确选合法日才能保存。commit出队按id重新找最新对象合并，保source/rawText/createdAt、旁条和顺序；目标已消失则失败，取消零写。此为TEST15 ledger002接回已有编辑流程，替代旧批“无效记录修复UI不在本批”的范围限制；无导入新功能。
- weight模块`isReadableRecord`核id、有效日期、非负安全整数createdAt、可计算范围内整数克和已有unit；集合另核id唯一。index/list/stats检查集合，detail检查目标；坏最新或上一条均为错误，不能显示正常null或丢坏样本。MA7先数值转换再累加，斤/kg只显示换算；重试经app.reloadData只读新读。
- 总览与完整App导出保持原`ledger.isValidSummaryEntry`/`weight.isValidSummaryRecord`：原字段必须严格有效（含原本是number的整数分/克）；ledger日期必须合法，weight日期/createdAt/unit必须合法。模块兼容数字字符串不放宽这两个出口；总览单卡错误不影响其他卡。严格谓词与模块资格字段集合并不完全相同，不把谓词名视为全schema验证。
- 数组内坏记录原样保留，不能过滤后回写；不提升为全局moduleErrors而阻断可修日期与其他模块无损普通写。写事务只改目标，失败回滚、第二无关写/cold仍保旁坏条。集合类型错误的原保护保持；**items非数组是Q-TR-001未裁冲突**，当前loader分支未改，不能拿通用表述宣称该终态已统一。非法JSON原恢复协议不变。

### 3.7 图像产物（B 组）

- CR-011：压缩结果绑定当前图片/目标的本地 generation 和 `{path,bytes,width,height,quality,tries}`。开始压缩、换图、改目标、卸载使旧结果失效；异步结果仅在 generation 匹配时发布。`getFileInfo` 失败/非正有限字节数是失败，不能算0KB。每次最多5档、计数从0开始；显示达标/未达标值都来自成功测量的产物，保存直接使用该 path；不再次以0.9导出。路径失效则保留预览并要求重新生成。尺寸/水印沿既有管线，必要影响冒烟即可。
- CR-012：保留一个有序图片源（稳定 id/path + 解码对象映射）；UI缩略图、plan、draw、export 同源。调序/删除同步影响预览与成品，解码迟到不复活已移除图片。
- CR-013/014：页面传 `stitchPlan({gap,width})`，gap 像素为设计坐标；预览/导出统一缩放所有 x/y/w/h 与间距，不能只缩高度。沿现有导出最大宽度和8000px总高判据，不改用户尺寸选项；明确 canvas物理尺寸/显示尺寸/导出 destWidth/Height，避免设备像素比引入隐式二次缩放。两张高100、gap40时 top2=140，总高240；宽1000缩到640时所有绘制坐标和尺寸乘0.64，四角完整。
- CR-015：切图批次使用固定图片/格子快照、一个进行中锁、串行 canvas 导出，记录每格 `saved|failed` 及原因。普通第3张失败仍完成其余9次尝试，最终只汇总一次。权限拒绝用既有内核分类，停止重复授权弹窗，将其余未尝试格子明确计为因权限未保存，给一次去设置出口；不把它们称已调用失败或成功。保留预览和逐格结果，不自动重复保存成功格子。

- **TEST15 IF08 v2**：collage将实际格号传给`exportWorkCanvas(canvas,format,quality,gridIndex?)`→`workFiles.reserve(extension,gridIndex?)`，保原唯一前缀并追加`-grid-N`；九格每批1–9，参数接受1–16以兼容既有2×2/4×4。其他调用无后缀。cold清理白名单同时识别新旧自建名，不删借用源/平台tmp；在途引用释放后才删自建文件。既有canvas→官方fs.saveFile移动→同path相册→release协议未改，官方移动实测限SDK3.18.0；不承诺系统相册最终文件名。
- 水印位置新增`tile`，沿同一drawWatermark供预览/导出：旋转-π/6（30°倾斜），stepX=文字宽+2字号、stepY=3字号，相邻行偏移stepX/2，在旋转坐标覆盖画面；单点九位置、透明度、字号与JPEG透明区域填白保持。原型缺tile入口/错行与源AC不一致，本次依kit F03-AC04/B7实现，保留差异记录、不修改原型。

### 3.8 共享约定

业务日期继续本地 `YYYY-MM-DD`；存储时间戳毫秒；App组合导出顶层 `exportedAt` 为 ISO 8601、todo独立导出的 `exportedAt` 沿现行毫秒值；金额整数分、体重整数克。内部错误码使用枚举，i18n负责用户文案；原始 error/body、用户业务数据、密钥不入遥测。无分页/服务鉴权，业务写入准入由读取状态和维护闸门判断，不能信任按钮disabled。清空失败后重试首先恢复旧状态，不能把恢复重试解释为再次授权删除。

统计公共字段沿expiry PRD §12:1362/1393–1396：所有已登记普通事件统一由track生成session_id/device_id/item_count，件数为当前合法items中非demo记录数，零件为0；逐事件TRACK_ALLOWED/TRACK_ENUMS约束业务字段/枚举，不因某行未列item_count取消公共字段。调用方data不得覆盖三项保留字段，omitItemCount不得成为普通事件的新例外。保持原50事件集与同意/读取资格，不增加敏感业务字段、持久状态或网络接口。

`analytics_toggle`是唯一件数例外，开/关都不带item_count，且在任何items求值前分支排除、完全不读items。成功关闭恰一次，对外payload仅session_id/device_id/enabled（关闭为字符串false）；force只旁路同意开关，仍保读取资格/deviceId/事件名及业务字段白名单。hold/失败不上报，开启持久化前普通事件不发，reportEvent抛错不阻render；本地日志name/ts不混入对外payload。AD010清前同意及data_clear.count语义、AD013持久化后发布开启状态保持，详见TEST15任务契约§5 v1.2。

### 3.9 本地接口契约表

| IF-ID / 版本 | 入口、调用方 | 输入/输出与约束 |
|---|---|---|
| IF-project-01 **v3** | `storage.exportBackup(now)`；设置导出 | 主队列内loadNow真实只读刷新并发布ready，再严格校验/读todo；仍11键core+todo=12键、todo原updatedAt。返回`{ok,reason,json,todoState}`，失败json:null，reason含mainReadFailed/todoReadFailed/exportFailed及维护原因；零业务写，不嵌套同主队列、不承诺双键原子快照；隐私排除不变 |
| IF-project-02 v1 | 设置路由 | `?focus=expiry|ledger|todo|weight|common`；未知/缺省用默认；原生栈保来源 |
| IF-project-03 **v2** | `storage.clearAll()` / `recoverPendingClear()`；设置/启动 | 清空返回 `{ok,status,reason,failures,recoveryRequired}`；status=`cleared|failed|recoveryRequired|outcomeUnknown|busy`。仅cleared为ok:true；failed代表原态恢复且可继续。failures仅安全键标签/原因。`mainDeleted`退出消费者判据，可在兼容期留诊断但不得驱动会话/空态。恢复入口只撤销/判定未完成动作，不新启删除 |
| IF-project-04 **v2** | todo信封构造/双导出 | D-214形状与version不变；非数组或normTasks丢条时exportTasksPayload抛todo_export_incomplete，调用方失败退出；读取错误不给产物，保不丢条兼容与原updatedAt；独立导出增毫秒exportedAt |
| IF-project-05 **v2** | storage加载、app启动/只读重试及导出 | 原始PRESENT/ABSENT/IO_ERROR与业务ok/empty/corrupted/badVersion/ioError不变，带writable/moduleErrors。app.reloadData用于页面新读；export在已持有队列内loadNow+publishReady更新ready/loadError/corrupted/maintenance及版本，普通重试/导出零写，维护另列 |
| IF-project-06 **v2** | `todoStore.mutate(fn)`，所有todo业务写 | 整个读改写同队列；归一化丢条为corrupted，在fn/write前readFailed；保空态/裸数组/dueISO及不丢条兼容。仍`{ok,reason,tasks}`，reason含readFailed/notFound/saveFailed/busy/recoveryRequired；失败tasks非持久结果，clear同队列，生产全量save退役 |
| IF-project-07 **v1** | 模块/全量清理成功回调 | scope todo/ledger/all；只在真实成功点失效对应草稿/识别/详情/撤销；失败取消零失效 |
| IF-project-08 **v2** | img/collage→kit-img→work-files→wx | 保压缩已测path/拼接同源坐标/逐格结果；可选gridIndex追加本批格号，唯一前缀及官方移动/在途/新旧自建名清理不变；水印tile预览导出同参数。无HTTP/持久图像历史，权限拒绝与系统失败分开，系统相册最终名不在已验证范围 |
| IF-project-09 **v1** | alerts扫描→commitInternal；home/alert | 同步局部预览外形保持；可选完成回调`{ok,alerts,finals}`取实际提交结果，失败空提示并回滚DB/计数；scanAll同事务至多一写，下一无关写不得补盘失败位；两页面抑制迟到提示 |

本次IF01/04/05/06/09已按TEST15 v1.0实施并经数据组QA限定验证；IF08 v2是对图片最终实现的版本化登记，未改变已确认AC。旧同步共享置位/缓存导出测试预期已由QA迁移并保留业务正控。此次文档合并不改变代码/测试输入，不使三组有效证据无条件失效；后续实际源码/契约行为变更仍按diff重验。原IF03、旧AD各自验证范围及计数不重写。

## 4. 本次平台风险适用评估

六模块 `platform-risks.md` 均存在，非缺失/N/A。下表保留原周期适用范围，TEST15实际新增证据与未验边界见表后段落；不是声称本次重跑全部平台风险。安全席独立复核，不修改需求侧台账历史状态。

| 路径/风险 | 本次处理与必需证据 | 明确边界 |
|---|---|---|
| expiry OF-01/02；weight WT-P03 | 读写回调、配额、日志容量直接适用。故障注入覆盖读/写/删/补偿/未知结果，开发者工具核真实空键、非空键、重启恢复和错误入口 | Node替身不证明真机介质行为；永久IO不得伪造可恢复承诺 |
| project P7、R-0/HZ、CT、SA、LAY | 新错误/恢复提示及按钮沿i18n/令牌/44px热区；受影响页面同状态截图核对 | 不重做全项目视觉；旧L3窄屏/输入法未验不改PASS |
| kit KIT-P01 | 当前实际压缩是canvas JPEG quality迭代。真实生成文件读字节、保存路径相同，达标/未达标均有据 | 必需真实成品可先在IDE取得；不能用600/180KB夹具声称真实压缩率 |
| kit KIT-P02/P08 | 原生相册授权仅保存时触发，拒绝→保预览+去设置。开发期验实际绑定/可操作错误出口 | 真机授权、真实系统相册落地与后台声明仍需真实设备/配置证据；模拟器代替不了 |
| kit KIT-P03/P06（本次图片/拼图部分） | 真实canvas预览/导出核顺序、间距、尺寸、四角；本次4000×3000及8000高边界按对应AC验证 | 真机大图内存/时序仍为未验边界；不扩大到二维码、拼豆与所有11族 |
| weight WT-P01/02；todo TP-02/03；ledger LP-01/02/03 | 本次验证已有确认回填、清空后旧回调失效和密钥保护；合成输入可验客户端链 | 真实录音、网络识别、域名/隐私后台未验沿旧L3。未触碰识别协议，不把它们纳成本次全链新验收 |
| KIT-P04/05/07、TP-01/04 | 无随机源/扫码/BMI/订阅或插件变化 | 本批N/A有明确无影响依据；其历史风险仍存在，不称已通过 |

2026-11-17 本席直接读取微信官方 API 正文，核对 `wx.getStorage`、`wx.getStorageInfo`、`wx.setStorage`、`wx.canvasToTempFilePath`、`wx.saveImageToPhotosAlbum`；来源定位与具体结论见本次 history 修订说明。官方 getStorage 页未给可依赖的“缺键”错误枚举，因此选 keys枚举确认。官方参数核对不代替真实项目权限/实际图片验证；平台风险台账中的旧 AppID/版本描述不作为当前IDE配置事实，当前入口以主理人C-021与实际执行席交接为准。

TEST15新增适用证据：存储异步故障/第二写与cold、关闭白名单、同页重试已由数据/字段QA在合成数据和受控wx边界验证；图片503×307九格、800×600水印与300×200透明源有真实canvas/文件产物和实际读图。KIT-P02/P08真实系统选图/相册授权/后台声明、P03真机大图与P06其他设备/SDK仍未验，不能以这次局部PASS关闭。三份QA视觉记录只覆盖本次状态/入口，原型差异保留。

## 5. 部署、任务和责任

开发/测试环境为 `/Users/LXH/claude/CC Helper/miniprogram` 的既有微信开发者工具项目；不使用根目录tourist配置推断真实IDE不可用。CLI入口与GUI独占权由主理人移交，本架构席没有GUI权限。没有服务部署或新进程。

生产共享文件（storage/todo-store/ai/app、必要新协调模块、根项目配置、i18n）由 mini 席唯一写入；测试、断言和门禁由 QA 写；架构本次只写本文件/模型/TEST15任务书与arch-close证据；主理人写决定/恢复入口/交接并唯一管理Git，当前不提交。无依赖变化；若确需变更先回主理人核范围。

原A1/A2/A3/B1/B2任务回链保留。TEST15三组数据→字段→图片均已由mini实现、独立QA完成限定回归；当前退出转root安排最终六工程QA及C/S/T/评审官。单组PASS不能替代全周期完成或用户转③复裁。本次架构仅改三份文档及arch-close证据，生产/正式测试只读。

业务 schema维持5/todo1；D-221既有恢复日志的兼容、备份、停止与回退见 data-model §4。没有日志时新旧业务键兼容；**日志未完成期间不得回退到不认识日志的旧代码**。代码回退前须新版本完成恢复/日志清除并冷读验数；失败保留新版恢复能力继续前向修复。

视觉输入：`docs/requirements/project/prototypes/{design-direction,design-tokens}.md`、weight与kit同路径、`prototype/index.html`。本批视图为 `project-overview*`、`mp-app-settings`、`mp-todo-export`、weight add及kit `mp-kit-img/mp-kit-collage`（后两者运行时注入锚）；页面层只修必要错误/进行态和接线，不另定风格。

## 6. 初始设计决定与验证状态（v2.0 时点）

AS-1 已由 D-213 收口；ARCH-02 已由 D-214 收口。AS-review-01 为 **D-221 授权内团队技术决定**，不存在待用户选择的技术项。当前阻塞为实现和必要验证尚未执行，不是缺审批。修复次数0；本次是常规设计，不消耗失败升级轮次。

本席只完成架构/模型/任务设计与源代码核对。源码/测试未改，所有本周期修复结果、迁移/恢复演练、原生入口和图像成品均 **NOT-RUN**；历史L3未验继续保持。旧稿原样保存在 `history/DEV-review-20261117-01-before/`；本次修订理由/官方读取与证据影响见 `history/DEV-review-20261117-01-architecture-changes.md`。

## 7. TEST15 当前合稿与验证状态（v2.2）

§6是v2.0设计时点历史，不代表当前未实现。当前35生产基线在合稿前后均由manifest核验，三组QA结果按各自版本保留：数据6BUG/256自动测试及三组原生链限定PASS；字段7BUG/254自动测试与6组原生链限定PASS；图片2BUG/180影响测试PASS，随后仅4目标重跑PASS（其余176未再次运行），6验证组及实际产物限定PASS。分组有交叉不相加成全仓测试总数；QA方法失败/原反例原件未抹去。具体输入测试manifest及限制见三份qa-*-record与arch-close-receipt。

本次是架构作者一致性核对，未发现所合IF的新增实现冲突，不是独立C/S/T或QA签字。最终工程门槛、独立审查/裁定、③复裁仍待后续；Q-TR-001只阻items非数组终态，S1/OBS/AD016/017保持。根因与旧升级关联按qa-intake §5/TEST15任务书§7，不按共享文件归同因，也不重置原CR/ARCHITECT额度。
