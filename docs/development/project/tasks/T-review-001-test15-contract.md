# T-review-001-TEST15 有限技术契约补充（mini-frontend）

周期：**DEV-review-20261117-01 / TEST15**；日期：2026-11-20；初稿作者：架构师 `/root/arch_test15_contract`；本次语义修订：`/root/arch_test15_telemetry`。本稿 **v1.2，AD020公共统计字段契约更正**，当前映射architecture v2.3/data-model v2.1；本次仅更正§5普通事件公共字段与toggle唯一例外的关系，源码尚未修正，待原C定向判断及后续实现/QA。v1.1精确前字节及修订依据见 `tests/DEV-review-20261117-01/test15-20261120/arch-telemetry-before/`、`arch-telemetry-receipt.md`；v1.0原字节仍在`arch-close-before/`。§9为v1.1历史合稿结果，不是本次AD020通过证据；不重开正式 ARCHITECT 升级或独立验收。

授权/恢复入口：D-223、`docs/requirements/WORKING-CONTEXT.md` 顶部 C-021；接入：`tests/DEV-review-20261117-01/test15-20261120/qa-intake.md`（尤其 §5/6）及`tasks/T-review-001-test15-telemetry-dispatch.md`。需求 project/expiry/ledger/weight `2026-11-16-4`、todo/kit `2026-11-06-3`；原v1.0增量已合入architecture §3.9，v2.3未改IF01～09。主理人同步mini、QA、C/S/T；本次按源PRD更正§5而非改源规则，旧普通事件符合性结论须按AD020定向复核，其余已有效证据依影响范围引用。

v1.0初始代码基线（以下为当时核验历史，当前35生产基线见§9）：HEAD `9000bd6402f5e5ab037e79ccf58f4644b5e257bd` + 已有脏工作区；本次 264 项 `initial-baseline.json` verify PASS，aggregate `4dca28aeb4fba9c1e9070bbb1d7b5b3f6f88a8fbdb0ab79f176bbbe3a8f024fa`，`changed_files=[]`。原字节在同目录 `before/`。不是只按 HEAD 标版本。包磁盘 `2026-11-19-evidence-closure-v1`，角色热加载版本 unknown；实际已读 arch-grill、coding、documents、runtime、delivery 和 task-brief 模板。N=2 含 root，本席未再委派；v1.0仅本文件可写，v1.1按arch-close-dispatch只写三份架构文档及arch-close证据；生产/测试只读，无 GUI/CLI、提交或进程操作。

## 1. 选定方案与范围

**沿现有本地存储、主库队列、todo 队列、维护闸门和读取状态完成；不新增依赖、持久键、后台进程、状态库或通用验证框架。** D-010 零后端、既有原生小程序与 D-214 信封继续适用，无需新选型 grill。HTTP、服务身份、管理端、数据库迁移均 N/A；本机操作资格仍由读取状态和维护闸门确定，不以 UI disabled 代替。

本稿直接覆盖 G1 todo001/002/003，G2 expiry003，G3 ledger002/003、weight005、expiry001，G6 expiry004；其余6项按 qa-intake 的已定 AC 直接修复，不由本稿重定业务。必须保留 G4/G5 后续工作，不因本稿完成宣称15BUG已修复。

有限文件族：

| 实施段 | 唯一源码写入者与文件族 | 可直接观察的结果/依赖 |
|---|---|---|
| T-TEST15-G1 | mini：`utils/todo-store.js`；必要的 `utils/todo.js` 文档/导出防丢条检查；`pages/todo/{index,add,detail,export}.js` 实际错误消费者；`pages/overview/index.js`、settings 待办入口仅按接线差异调整 | mixed-null 不再伪空、普通写不丢条、双导出拒绝；合法源新增/完成仍成功。依赖本稿 IF06 v2/IF04 v2 |
| T-TEST15-G2 | mini：`utils/alerts.js`、`utils/storage.js` 的 commitInternal；`pages/home/index.js`、`pages/alert/index.js` 两个扫描消费者 | 扫描首写失败→不再次扫描→阈值成功→冷读，没有失败置位；普通/终局两支。依赖本稿 IF09 v1 |
| T-TEST15-G3 | mini：`utils/{ledger,weight,storage}.js`；`pages/ledger/{index,detail,add,stats}.js` 及必要模板；`pages/weight/{index,list,detail,stats}.js`；`app.js` 仅确有发布接线差异时改；settings 导出调用方 | 坏日期真实校正；坏金额/体重错误与主库重试；同页备份源修正后成功。依赖G1双导出边界与G2共享storage稳定 |
| T-TEST15-G6 | mini：`utils/track.js`、`pages/settings/index.js` | mixed items 成功关闭→白名单唯一事件→UI关闭；依赖主库提交链 |

公共 JS/类型/i18n/配置统一由同一 mini 写；i18n 只加必要错误/日期未知文案。QA 独占测试/断言/证据写入，root 负责集成、资源交接和 Git；本批不改依赖或 lockfile。N=2 下段内可成批修改，不能另派并行写共享 storage。

## 2. 损坏记录：分别定义读取、显示与写回资格

### 2.1 IF-project-06 v2 / IF-project-04 v2：todo 整条丢失必须失败

源规则：todo F07 错误表/AC03/05/07、F01-AC20/a2、project A29，data-model §2.2；原反例与位置见 qa-intake todo001–003。`normTask` 当前对整条 null/非对象/无有效标题返回 null，`normTasks` 丢条；`decodeRaw` 却无条件 READ_OK，是三种用户结果的共同入口根因。

选定**拒绝受损源普通写与正常导出**，不建立坏数据局部更新协议：

1. 在 `decodeRaw` 已确认数组/版本之后、发布 READ_OK 之前，判断本次归一化是否会丢掉任何一条原数组记录。最小实现可对一次 `normTasks(list)` 比较条数；若存在被丢条，返回既有 `READ_CORRUPTED / tasks:[] / envelope:null`。不能先返回过滤后的有效子集。不得把 `tasks:[]` 当真空。
2. `mutate` 每次出队 `loadStateNow`，沿唯一 `isReadError` 判据立即 `{ok:false,reason:'readFailed',tasks:[]}`，**不调用业务 fn，不发 setStorage**。新增、编辑、完成、撤销、取消完成、清除已完成全部遵守；清除已完成是普通 mutate，不是损坏恢复出口。
3. App/独立导出都从 `loadState` 检查状态，不调用宽容 `load()`。错误不给 JSON/文件/剪贴板或成功提示。`exportTasksPayload` 仍是合法信封构造器，不能承担修复损坏源的职责；若直接调用它可能丢条，须拒绝而非输出缩短的成功产物（沿调用方已有错误捕获，不新加第二套错误状态）。
4. **合法兼容保持**：真缺键与合法空数组可创建；旧裸数组可读；对象内 `dueISO:null` 或 `''` 仍是未定日期，不是整条损坏。非法 repeat、可归一化标题/备注、缺 id/createdAt、非法 dueISO→未定日期等既有不丢条归一化继续按 L1 执行；本稿不把所有旧字段改为严格 schema 拒绝。读取不回写原文，兼容态依旧可生成现有规范视图。
5. 明确用户确认的**清空待办/全清**沿 IF03/07，可处理错误源；取消/失败原文与会话保留。成功清理后才失效草稿与撤销。坏源普通动作被拒后，不能让旧撤销回调绕过 mutate。
6. 同页重试每次真正重新读取 TODO_KEY；源恢复合法后再次操作成功。App 导出还须满足 §4 的主库新读，不能将 todo 读数充当 main 读数。

选择拒写是因为坏记录已经没有可安全定位/合并的业务对象，现有接口是全量 tasks 替换；原 AC 没有规定跳过坏条仍可修改其余条目的无损补丁协议。新增 raw/normalized 双份状态、版本合并和坏条索引会扩大本批成本，不采用。保留纯函数 normTasks 的容错能力不等于允许存储入口静默删条。

### 2.2 ledger：可修日期与不可计算金额分别处理

源规则直接位于 `docs/requirements/ledger/requirements/F-01-记账首页与账目列表.md:71,77`，F01-AC09；坏日期可编辑校正的要求已存在，不需用户重新选择。architecture §3.6 的“本批不做修复UI”是旧批范围说明，本次 ledger002 明确要求接回**既有编辑页**，不是新增导入/修复产品。

- **模块金额读取资格**：只接受 number 或非空数字字符串，转换结果必须是安全整数分且在已有 MIN/MAX 范围。拒绝 null/空串/布尔/对象、NaN/Infinity、非整数/超范围与 `'bad'`；不得使用 `Number(x)||0` 或 Math.round 将损坏值造为有效金额。可靠数字字符串沿既有模块计算兼容，但不回写为 number。类型/id 等本次定位与计算必需字段无效时同样不得假造记录。
- **金额不可计算**：对应账目视图错误/重试，无伪0金额、正常汇总、正常笔数；整组输入不能先过滤坏条再展示“正常部分总计”。index/stat/category/detail 等实际消费者使用同一模块资格规则或明确传播错误，不只改金额标签。未触及的 note/source 等字段不另加严格规则。
- **日期不可解析**：在金额等必需字段可用前提下，将严格无效日（含 `not-a-date`、`2026-02-30`）放入独立“日期未知”底组；不按字符串前7位纳入任何月份。该组在选月后仍可达，不以当前月0笔隐藏它；月摘要/分类分摊/图表/按月计数只用有效日期集合，未知组自身可列条数但不冒充本月笔数。未知分类照旧显示相应“其他”与异常标记，不改原记录。
- 编辑按稳定 id 从完整原数组取对象；原日期不得被默认今天后静默保存。进入既有编辑页要求用户给合法日期，取消零写；保存在 commit 回调内重新定位最新 id，只替换目标字段并保 createdAt/source/rawText、其余记录和数组顺序。成功返回来源/定位按现有编辑契约，非法日期未修前不能报成功。
- **总览/完整App导出继续用既有 `ledger.isValidSummaryEntry` 严格整数字段规则**：可靠数字字符串可被模块读，但仍使总览该卡/完整导出失败；这两种读取用途在源规则明确区分，不把总览 validator 反向套到修复列表。
- 主库 loader 已原样保留数组元素；数组内坏字段不提升为全局 `moduleErrors` 禁止所有写，否则会阻断已要求的日期校正及其他正常模块。普通 commit 只改目标并保旁坏条；失败快照回滚，第二无关写/cold 必须保留旁坏条。集合不是数组的既有保护仍保持。

### 2.3 weight：错误覆盖计算真正使用的记录

源规则：weight F01-AC14（读取失败错误+重试）、变化量规则与project A29；`fromGrams` 返回 null 不等于正常展示文本。

- 首页对最新、上一条及趋势所使用记录的 `weightG`、排序日期/createdAt、单位等必需输入先核可计算；坏当前值或坏上一条都必须错误，不能只验最新并把变化量写成 null。list/stats/detail 按实际计算字段执行同一错误传播，不过滤坏记录当正常样本。
- 模块已有可可靠换算的数值输入兼容保留：只在 number/非空数字字符串且转换为范围内安全整数克时计算；不借 `Number(null)`/空串/布尔造0，不改写原类型。总览/完整导出仍用 `weight.isValidSummaryRecord` 原严格持久记录规则。id/日期/排序字段按已有规则，不加无关字段全 schema 校验。
- 错误页 `onRetry` 必须经过现有 `app.reloadData({readOnly:true})` 再 render，显示错误直到新读合法；不能只 render 缓存。现已有该入口，重点接回坏字段错误分支，不另建加载器。
- 原始数组保留且不全局禁止其他模块正常写。编辑/删除仍在 commit 内按 id 更新；失败→第二无关写→cold 保留原坏条/旁条。斤/kg仅显示换算，不重算/改写历史克数。

## 3. IF-project-09 v1：同步扫描外形与内部提交结果分离

源规则：expiry F06-AC01/a3、project A29/a4、expiry PRD失败内存回滚，architecture §3.2。现 `alerts.js:67–76/115–124` 在排队前写共享 DB；`storage.js:553–554` 明确允许失败位随下一任何写补盘，这个策略应撤回。仅给 commitInternal 加“出队快照”不足：快照早已含同步污染。

**选定局部副本同步预览 + 现有主队列重算/回滚 + 可选完成回调。无新增全局会话去重表。** 维护成本限定 alerts/storage 和两个页面消费者；不用新事件总线、调度器或持久状态。

调用约定保持现有外形：`scanAlerts(onSettled?) -> Array`、`scanFinals(onSettled?) -> Array`、`scanAll(onSettled?) -> {alerts:Array,finals:Array}`。同步返回是该时刻的局部计算结果，仍可直接读 `.length/.map`，**不改成 Promise**；可选回调接收 `{ok, alerts, finals}`，属于新增完成通知。返回的同步预览与回调结果均不共享可变持久对象。

实施顺序：

1. 准入不允许时同步空结果，并给调用方一个失败完成结果（不写、不提示成功）。允许时复制本次扫描所需 DB/items 为局部对象；`passAlerts/passFinals` 仅改局部副本生成同步预览，绝不写 `core.getDB()`。同步预览不是持久化成功，不用于归档列表、统计/提示去重承诺。
2. 扫描请求按调用顺序进入现有 `commitInternal`。**出队时重新取当前 DB 与计数快照，再执行真正 pass**；不把预览对象或时间窗口中的用户中间态复制回主库。真实产生的 alerts/finals 留在本次闭包；如果已经无变化，成功返回空新提示，不无谓写盘。`scanAll` 推荐在同一内部事务中按现有先普通后终局顺序完成两遍 pass，再至多 save 一次；独立两个扫描入口复用同一局部过程，不互相嵌套队列。
3. `commitInternal(apply)` 保持 `Promise<boolean>`；false/throw/reject 一律恢复**修改前** DB、EVER_ADDED、FAV_HINT_OFF，释放队列且 quiet 无 toast，仅安全错误标记。成功保本事务修改。快照机制与 commit 同义，但不机械调用会弹用户失败toast的 commit。
4. `save` 必须在 commitInternal 的同步 apply 调用栈发起，沿现有 `inSyncNest` 只包同步栈的机制；不能在 await 后再从同一事务调用公开排队 save。不要把 inSyncNest 延长到整个异步在飞窗口。
5. 提交完成后触发一次 onSettled；成功返回**出队时重算实际新增**的提示，失败返回空提示并确保共享内存已回滚。回调异常不能反转已经确定的写结果，也不能卡队列。没有新增变化也回调一次，以便页面完成刷新。
6. `home/index.onShow` 仍调用同步 scanAll，但渲染归档/角标与 showScanTips 使用完成回调的确定结果；可先渲染当前已确认数据，不能将预览位灌回DB。`alert/index.render` 现会自行扫描，须拆开最小调用层：扫描完成回调只调用现有 `render(true)` 只读分支，再按完成结果提示，避免 render→扫描→render 循环。按已有页面卸载/当前展示资格保护迟到提示；不要新增全应用生命周期框架。
7. 同步重复调用可得到相同预览，但页面不以预览发成功/终局提示；队列第一个成功置位后，后一个出队重算得到空新提示，所以实际提示恰一次，无需新全局 pending map。扫描失败后下一次真实扫描可重试；无关阈值/设置保存不能补提交失败位。

**必须保留的旧正控**：用户A阈值写先在飞→调用扫描同步返回数组→A失败回滚→扫描出队基于回滚后的阈值重算→扫描写成功→去重位持久→再次扫描无新提示。旧 `storage-queue.test.js:435`“同步共享DB乐观置位”断言应迁移为“同步返回外形/局部预览且共享DB无扫描预写”；:446–456 的成功持久、失败阈值未落、后续不重复仍保留。这是撤回不安全实现断言，不删除原业务正控。

同理覆盖用户A成功→扫描成功、扫描本身fail→用户B成功、扫描throw/reject→下一正常写、notify off仅记档位不提示、dnd终局不归档、ack/restore/all与维护拒写。不要对混合null items盲目新增扫描业务政策；该路径若被现有入口挡住，单列不可达保护与合法items的真故障链，故障hit0不能签扫描回滚PASS。expiry004允许独立mixed关闭不要求先扫描。

## 4. IF-project-01 v3 / IF-project-05 v2：每次导出主库新读

源规则：expiry F07-AC04/12、todo F07-AC03/05、IF05。现 exportBackup 在主队列内只验缓存DB；坏源被外部校正后同页仍失败。`app.reloadData` 的 load 还会入主队列，不能在 export 队列任务 await 它。

选定 `storage.exportBackup(now)` **自己在既有主队列内调用不再排队的 `loadNow()`**，沿已有受保护内部原语，使用 `recoverCorrupted:false` 等价行为；保留原返回结构和 reason 系列：

1. 入队前/出队时检查维护资格；维护中返回 busy/recovery类失败。**不能先用旧 canWrite()/readState 拒绝导出重试**，因为旧 readError 正是本次需要新读恢复的状态。只读任务取得准入后先真实读 LS_KEY（及现有必要prefs），读错误再判失败。
2. loadNow 完成后统一发布该次读取结果：复用/精简现有 `publishReady(res)` 对 globalData.ready/loadError/corrupted/maintenance 与 `_dataVersion` 的发布纪律，避免页面继续握旧失败 Promise。导出不调用 app 启动路径，不seed、不写deviceId、不保副本重置、不清损坏副本、不触发扫描/遥测；内存沿既有迁移/归一化读取规则，业务键零写。
3. 在同一主队列事务内，用该次新读DB进行既有严格 ledger/weight完整性校验，再读取 todo（独立todo队列，不回调主库队列）。todo失败整次失败；成功使用已有 core 11键信封+todo共12键，todo updatedAt 取原值，顶层 exportedAt ISO、独立todo exportedAt毫秒继续不变。密钥/撤销日志/deviceId等仍排除。
4. 主队列占用到 payload 完成。顺序为“前序用户写完成或回滚→本次新读/组装→后序用户写”，绝不先读取一半再释放主队列给另一写覆盖。todo读有自己的线性化点，本契约不承诺两物理键跨库原子快照，不为此引入双库锁。
5. 若维护在异步读期间申请，沿现有准入/排空机制处理：该已准入任务须完成/失败并释放，维护才删键；若后续todo读不再准入，整次导出busy，不用维护影子当正常完整备份。组装前再次检查维护状态，不发跨维护窗口产物。不得等待一个正等主队列排空的维护任务。
6. 同页每次已准入导出请求均由主库队列串行并触发新LS_KEY读。**v1.1勘误：settings onExport/copyExport原本没有pending guard；v1.0“按现有pending防重”是现状假设错误，本批未新增也不要求新增该按钮功能。**失败后再修正源，第三次同页可成功；读取失败不能在失败路径写旧缓存“恢复”。外部改源仅用于测试证明新读，真实坏日期仍须从既有编辑入口校正。

导出只读失败→后续正常业务写→冷读同样检查保全。旧导出缓存成功测试须按新读前置设置真实存储，不再只 `core.setDB` 伪装读取成功。不新建通用loader、第三队列或缓存版本库。

## 5. expiry004 / AD020：公共字段与关闭事件唯一例外（v1.2）

源规则 expiry PRD §12:1296/1362/1393–1396、F05-AC04 / DoD51/57已明确：所有已登记普通事件统一附带由track生成的 `session_id/device_id/item_count`；合法items的件数按当前数组中 `demo !== true` 的记录计，零件必须为数字0。逐事件 `core.TRACK_ALLOWED` / `TRACK_ENUMS` 控制调用方业务字段与枚举，不以普通事件行未列item_count撤销公共字段（表中同样未列session_id/device_id）。home_view重复列item_count不授予调用方覆盖权。既有50个事件中，49个普通事件均适用；不新增事件，也不把item_count改成体重笔数/待办数/账目数。

`analytics_toggle`是唯一不带item_count的事件，开/关均适用。成功关闭恰一次，对外payload仅 `session_id/device_id/enabled='false'`；本地EVENT_LOG的name/ts不属于对外payload。track先校验原读取资格、同意、deviceId与事件名，再按事件身份确定公共字段：**普通事件计算件数；analytics_toggle在任何items求值前排除件数，完全不读items，不能算完再删。** 既有`omitItemCount`保留为toggle调用标记，不允许调用方通过该选项制造另一个普通事件例外；data也不能覆盖session_id/device_id/item_count。不得给48个业务字段表逐项补公共字段来掩盖共有层混淆，亦不在单一threshold handler补字段。

原隐私保证保持：`force`仅为toggle旁路同意开关，不旁路读取资格/deviceId/事件名及业务字段白名单；开启持久化前普通事件0、失败/hold0、成功后原正控1，再关闭后普通事件0；toggle只在持久化成功后上报，reportEvent抛错不阻render。AD010的清前持久同意与`data_clear.count`取值时点保持；它与清后当前库的公共item_count是两个字段，不合并或重算清前count。本次只恢复合法普通事件既有公共件数，不新增损坏普通事件的过滤/伪零策略。

最小增量验证：真实settings阈值成功保存后事件含正确1/0非demo件数（含demo-only为0），普通事件保留字段不可覆盖；共享入口覆盖现有49普通事件及1个toggle例外，普通事件期望独立来自上述源规则，不能由被测ALLOWED是否含item_count倒推出期望。复用原关闭fail/hold/成功三字段、禁止items getter、reportEvent抛错与AD010/013用例作受影响回归；无需真实外发、全GUI重跑或661全量变异。详细事件/调用点及原证据适用边界见`arch-telemetry-events.json`和`arch-telemetry-receipt.md`。架构解释不代C/S独立判断，修复轮次由root沿原账结算。

## 6. 最小验证、先交可运行结果与退出条件

QA拥有测试写入权；沿既有 `miniprogram/tests` 与 package scripts 定向执行，不加通用新工具。由QA记录原断言→源AC/本IF→新断言；原红例/旧有效正控保留。测试代码变更必须单独纳新manifest。下面是本稿必需集，不替代 qa-intake 每BUG影响集。

| 组 | 最小负控（真实故障必须hit） | 最小正控/第二写与冷读 | 首段可运行闭合标准 |
|---|---|---|---|
| G1 | pure null、mixed null：总览/列表错误，App与独立导出零成功产物；普通mutate回readFailed、回调与写调用均0；clear-done不可绕过 | 真缺键/空/裸数组、dueISO null/空串、既有不丢条归一化；合法源首写fail→独立第二动作成功→cold。损坏源两次普通动作均拒绝且raw exact；全清取消/失败保留，成功按scope失效 | **TC017+025+044代表链**在实际页面可达：mixed错误→导出拒绝→普通写拒绝→冷读原文；另合法源新增/完成成功。坏源拒写与合法源命中写故障分别证明，禁拿hit0当fail回滚。随后才交完整003/010/013/014/015/019/024影响集 |
| G2 | TC047普通/终局各一次主写fail→不再进home/不再扫描→阈值成功→overview cold，alerted/ackAt/handledAt原值；另throw/reject/维护拒写 | 用户写fail+扫描写success旧正控；用户写success+扫描success；重复扫描实际提示一次；notify/dnd/ack/restore/all正常 | **两原支+旧反向交错正控**形成同一修复基线：shared DB在扫描排队前无变化，失败后第二写不夹带，成功后内存/磁盘一致、页面刷新/提示符合实际结果。只有静态队列测试不算首段原生闭合 |
| G3 | bad金额单/mixed无伪0；坏最新/上一体重无null正常态；坏日期2参数未知组不入月；App连续两拒后同页第三读不再用缓存 | 金额可靠数字字符串模块可算而总览严格失败；整数正常。未知日期同id真实编辑/取消/失败重试、旁条exact；weight恢复130斤/-5斤新LS_KEY读；App完整12键/updatedAt/隐私排除/零业务写；在飞写前后及维护交错 | TC017/009/025/043/031相关结果齐全；恢复不靠cold掩盖同页失败。所有触及写链有失败→第二无关写→cold保全 |
| G6 | mixed items关闭成功不触件数；首写fail/hold事件0；payload外来字段不能注入；事件throw仍render | 合法关闭恰1；mixed关闭恰1且UI/raw/cold false；fail同页重试；第二无关写仍false；原同意开启/清理交错保留 | TC024的实际switch、主写回调、report边界与最终状态一致；不声称远端后台收到 |

G1初段和G2初段各自形成可运行结果就交QA，不等G3/G4/G5/G6全部改完。开发自查通过只是允许送验；共享storage后续变化使早先受影响证据待复核，由QA按diff补最小回归，不重复跑无影响全量测试。每段记录实际命令、执行人、代码/测试基线、故障命中、原始输出、同键第二写与冷读；首个必需项FAIL/BLOCKED即暂停依赖出门。

完整退出须同时满足：

- 本稿IF所有受影响入口已接入，无本次占位；源规则兼容正控保持，Q-TR-001分支未改；旧有效正控按业务意义保留。
- 各组原反例、表列正负控制、qa-intake最小同因消费者与必要工程检查有实际证据。测试/编译/真实页面三类结果分别写，不相互替代。
- G3日期未知/错误态，G2成功/失败扫描后的列表/角标，G6开关状态按现有设计方向/令牌与 `prototype/index.html` 同状态核图；视图含 project-overview、mp-app-settings、mp-todo-export、ledger列表/编辑、mp-weight-home、home/alert。不改既定风格，新增文案走i18n；本席未读图，不签视觉PASS。
- 数据保护与同意/导出高风险必须 C/S/T 独立复核+QA，评审官沿原问题核证；root提供实际 fix_attempt_id、新manifest和影响说明后交③，作者设计或自查不能关闭BUG。
- QA在授权合成数据环境保存主库/todo/prefs/损坏副本/恢复日志等本次涉及键的存在位与原值，故障链中不得seed覆盖证据；段末解除hook、恢复原快照并冷读确认，无未决维护/未知写结果再交资源。没有数据迁移/schema变化；代码回退不能覆盖用户数据或回退到不认识未完成清理日志的版本，恢复失败保现行恢复能力前向修复。

## 7. 平台适用性与旧升级归属

风险文件均存在，本次直接核相关编号/源段；风险台账的旧schema/配额描述不是本次重新验证的平台事实。安全席须复核适用性。

| 范围 | 本次适用/所需证据 | 不适用或保持未验的理由 |
|---|---|---|
| expiry OF01/02、weight WT-P03 本地存储 | 适用：异步失败/配额等写失败不能污染后续写，队列交错与冷读必须验 | 无新持久键/日志协议/迁移，不新增容量设施；真机介质永久故障不由Node/IDE代签 |
| project P7/R-0/HZ/CT/SA/LAY | 错误/日期未知/重试/开关和页面刷新沿现有i18n、热区、安全区及同状态视觉 | 非本次UI的全项目视觉不重验；旧焦点/窄屏未验保持 |
| todo导出/expiry F05统计隐私 | 零密钥/恢复日志泄露，授权前置、拒绝/抛错零复制，关闭白名单与时序必验 | 受控clipboard/report边界不证明真机剪贴板写入或远端接收；S1落档待决不代答 |
| todo TP02/03、weight WT01/02、ledger LP01/02/03 | 旧识别晚回调/清理会话影响按diff回归 | 本稿不改录音/联网/识别协议，无真实AI调用；其原平台待验不标PASS，也不扩大成此技术方案阻塞 |
| 云开发/服务器鉴权/支付/订阅消息/插件/相册 | 此技术补充 N/A | 沿已确认零后端本地方案，未触这些能力；G5图片相册由其独立任务按原风险验证，不以本稿N/A免除 |

**计数与根因精确归属：**

- todo三项同normTasks丢条链，但分别是错误显示、删减导出、普通写丢条；不是AD005发布时点/撤销窗旧反例再次失败。触及队列/导出后回归AD005/006/011/012，不重置其历史计数。
- ledger/weight是AD004集合错误的**数组内字段新参数**，原闭环范围保留；expiry001是IF05的导出消费者漏接，不据共享storage称AD001再次失败。
- expiry003直接关联早期CR002的乐观重放策略，代码注释确有失败后补盘承诺；正式CR3原三项AD001/005/010没有此“扫描本身fail→无关写”的反例。本文撤回该具体策略，是本次有限技术解释；若原维度/评审官证实属于已经升级处理的同一阻塞，沿已用层转USER-DECISION，不能另给两轮或重进ARCHITECT。
- expiry004是关闭成功后payload构造触null的新反例；与AD010清理同意、AD013开启发布时点关联回归，不能自动判为旧时序重败或清零旧升级。

**唯一已知真实业务冲突仍为 Q-TR-001：**合法JSON的 items 非数组到底保副本后重置还是保原文单模块错误，expiry PRD DoD20 与 project A29/IF05存在不同终态。保持当前分支，交①/用户裁定，不阻本次15项已确认反例。没有其他新选型/常规实现审批问题。

## 8. v1.0 初始架构回执（历史时点）

本次只完成离线源规则/源码核对与可实现设计，生产、测试、③证据未改。当前必需业务结果均 **NOT-RUN**。已解决的技术选择是：todo丢条源拒写/拒导出；ledger日期可修与金额错误、weight计算错误分开；扫描局部预览+事务回滚+两消费者完成接线；导出在同主队列内真实只读重载；关闭事件先白名单再按需计数。

下一步：root同步本稿IF版本并派mini按G1→G2→G3（G6可随共享段）实施，达到各首段闭合标准即交QA；G4/G5按qa-intake并入总15BUG闭环。本稿不分配未知development_bug_id、不自造fix_attempt_id、不改变旧CR/升级账、不改③结论。

## 9. v1.1 合稿回执（2026-11-20历史时点）

15BUG已实施：数据8文件、字段21文件、图片6文件；35生产整体manifest aggregate `24a3b80490a01103ed61b98918240e22bb82c205ac25c47cb9855952a82ca213`。三组独立QA记录分别为 `qa-data-record.md`（6BUG、256自动测试限定PASS）、`qa-fields-record.md`（7BUG、254自动测试限定PASS）、`qa-images-record.md`（2BUG、180影响PASS；最后仅4目标重跑PASS，未再次运行其余176）。各组原生方法/受控边界/视觉范围见原记录，不相加为全仓通过，不据本稿关闭③BUG。

实现映射已合入architecture v2.2与data-model v2.1：IF01 v3、IF04/05/06 v2、IF09 v1保持v1.0语义；IF08升v2登记实际图片可选gridIndex→唯一前缀后-grid-N与新旧自建名清理、tile 30°/隔行半步/预览导出同参。九格每批1–9，工作参数兼容1–16；保持官方saveFile移动/在途引用/借用源边界。原型缺tile/错行按已确认kit源AC实现，原型不改，真机相册最终名不在已验证范围。

模块实际资格另明确：ledger/weight集合核唯一id与必要排序createdAt；详情核目标；module数值字符串兼容与总览/完整导出的原number整数谓词分开。ledger未知日期保已有编辑通路，weight MA7数值累加；不升级全局moduleErrors、不加通用schema。统计关闭先白名单且完全不读items。§4条6是文字纠错，不能转成未报告的新按钮需求。

架构作者核对三组回执、准确diff和QA限定结果，未发现所合IF的新增实现冲突；该结论不是独立审查。原测试预期迁移/方法失败/修前反例保留；本次无schema/键/依赖变化，无业务源码/测试修改，不使已有效限定QA无条件失效。详细改动与输入哈希见 `tests/DEV-review-20261117-01/test15-20261120/arch-close-receipt.md`。下一步root安排六工程QA、独立C/S/T与裁定；Q-TR-001/S1/OBS/AD016/017保持，原CR/ARCHITECT计数不重置。
