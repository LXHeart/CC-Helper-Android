# 项目数据模型（本地存储）

模型版本：**v2.1**。周期：**DEV-review-20261117-01 / TEST15**。契约：`architecture.md` v2.2 §3.9（IF-project-01～09）。需求project/expiry/ledger/weight 2026-11-16-4、todo/kit 2026-11-06-3；授权D-220/D-221/D-223。业务schema5/todo1及持久键不变。TEST15 35生产文件基线 `tests/DEV-review-20261117-01/test15-20261120/test15-production-baseline.json` aggregate `24a3b80490a01103ed61b98918240e22bb82c205ac25c47cb9855952a82ca213`，包含HEAD9000bd6后的既有工作区修改。三组限定QA PASS已记录，最终工程检查和独立审查待完成；原v2.0“尚未实现”是设计时点历史。

零后端D-010，表/集合/服务鉴权/数据库索引N/A。所有路径相对项目根；独立api-contract N/A依据见architecture文首。

## 1. 持久键与权威来源

| 键 | 归属/当前形状 | 本周期变化 |
|---|---|---|
| `shelf-life-manager-v1`，storage.LS_KEY | expiry/ledger/weight，JSON字符串；schemaVersion **5**、14根字段 | 不改业务schema/字段；补读取错误与写保护 |
| `shelf-life-manager-v1_prefs`，storage.PREFS_KEY | 8标量JSON字符串影子；主库才是真相源 | 写/删纳入清空闸门，清空失败按原文恢复 |
| `shelf-life-manager-v1_corrupted`，storage.CORRUPTED_KEY | 主库损坏原值，通常原始JSON文本 | 副本读回校验成功才允许重置；保留/清理时点见§3 |
| `ai.KEY_STORAGE`（定义唯一在ai.js） | 本机识别密钥字符串，独立于主库 | 维护期间禁止修改；清空撤销日志会短暂持有内部副本 |
| `shelf-life-manager-v1_todo`，todoStore.TODO_KEY | `{version:1,tasks,updatedAt}`；兼容历史裸数组 | 信封不变，整个读改写串行；D-214已确认 |
| **`shelf-life-manager-v1_clear_undo`** | DQ-001完整撤销日志，独立 `version:1` | D-221已存在的周期恢复键，**TEST15无新增键**；临时内部恢复，绝不导出/遥测，成功/回滚完整后移除 |

业务字段里的version与日志version相互独立；新增维护键不假装业务schema迁移。无图像历史、无表单持久化；todo草稿表与weight-handoff仍仅进程内。

## 2. 结构定义

### 2.1 主库根（现行v5，D-187已落地）

14字段：`schemaVersion, threshold, notify, dnd, analytics, continuousMode, categories, items, weights, weightSettings, ledgerEntries, deviceId, lastCategory, lastShelfByCat`。不含defaultTool。正常load、合法首次创建、损坏恢复成功、全清成功后的内存根均保持同一字段集合；错误占位不等于可写数据库。

| 字段组 | 类型/约束与状态归属 |
|---|---|
| schemaVersion | 5；旧v1～v4沿既有migrate链到5，未知未来版拒绝普通写 |
| threshold / notify / dnd / analytics / continuousMode | 沿core.DEFAULTS与THRESHOLD_SET闭集；既有隐私偏好不可因未知读失败重置 |
| categories/items | 分类/物品数组；分类唯一性在commit中基于最新集合核验；items状态沿expiry原规则 |
| weights/weightSettings | 记录数组/既有normSettings设置；weightG整数克，显示unit与输入unit沿weight模型，不改业务保存格式 |
| ledgerEntries | 账目数组；amountFen整数分，type/date等沿ledger模型，失败删除不提前改此数组 |
| deviceId | 设备内去重标识；不是账号/鉴权令牌。未知读状态不得生成并写空库；既有合法缺失初始化保留 |
| lastCategory/lastShelfByCat | expiry记忆态；清空失败恢复原状，成功重置 |

旧版本**缺失**后来引入字段可补原定义默认值；**字段存在且类型错误**不等同缺失。模块读取错误单独带在load结果，不能为凑14字段把非法集合静默丢弃再保存。数组中的坏记录不被总览自动删除；聚合错误不改变持久内容。items非数组的原重置分支属于Q-TR-001未裁冲突，TEST15未改，不能据本通用约束宣称其终态已统一。

模块计算副本与原持久字段分开：ledger/weight模块可计算number或非空数字字符串（转换后为原范围内安全整数），不回写类型；总览/完整App导出继续要求原number整数。ledger模块还核id/type/createdAt，日期无效单独进入“日期未知”可修组，不入月统计；weight模块核id/date/createdAt/unit，坏最新/上一条错误。模块集合拒重复id；detail核目标。此读取资格不改变保存字段类型、schema或原数组，也不把数组内字段错误升级为全局禁止其他模块无损写。编辑出队按稳定id合并最新对象，保元字段、旁条和顺序，失败快照回滚。

### 2.2 todo信封与事务结果

`{version:1,tasks:Array,updatedAt:number}`，updatedAt为最后一次成功业务写时间戳毫秒；合法不存在的读出信封updatedAt=0。元素字段与todo现行L1保持；历史裸数组可读、不另迁移键名。

读状态 `empty|ok|corrupted|badVersion|ioError`：前两者有合法envelope，其余envelope=null；仅`!isReadError(state)`允许普通mutate。IF06 v2在decodeRaw归一化后核条数，丢整条记录（含null）即corrupted，在业务fn/write前返回readFailed；不发布过滤后的成功集合。`tasks:[]`只是错误返回占位时不能触发写入/空态。mutate输出 `{ok,reason,tasks}`，失败时tasks不得标作持久化结果。合法裸数组及dueISO null/空串保兼容；非法repeat/缺id等既有不丢条归一化继续，读取零写。清除已完成仍是普通mutate；明确清空沿IF03/07，不以错误占位执行局部清洗。无新分页或数据库索引。

### 2.3 prefs与损坏副本

prefs八项：`analytics,continuousMode,notify,dnd,threshold,everAdded,favHintOff,deviceId`；正常主键成功后写影子，影子写失败不撤销已成功主保存。维护闸门禁止单独prefs写越过清空/恢复；计数EVER_ADDED/FAV_HINT_OFF为独立内存状态，需要事务快照保护。

损坏副本按**原始值**保存；可解析片段也不得先过滤。读回校验失败不覆盖主键。重置空主库成功保留副本；下一次正常用户主保存成功可清副本，清理失败不伪报副本已不存在。全清恢复日志在成功提交前同时保有原主键及原损坏副本，两者不能互相替代。

### 2.4 导出面（形状不变）

| 面 | 现行信封 | 本批失败条件 |
|---|---|---|
| core.exportPayload | 11键：schemaVersion/exportedAt/threshold/notify/dnd/analytics/categories/items/weights/weightSettings/ledgerEntries | 由App组合入口先确认完整性；不直接拿错误占位当正常导出 |
| App组合导出IF-01 v3 | 上述11键+todo=12；todo为同构信封，updatedAt取原值 | 主队列内loadNow真实新读、publishReady后严格校验，再读独立todo；未知/不合完整出口资格/维护冲突失败json:null；零业务写 |
| todo独立导出IF-04 v2 | `{version,tasks,updatedAt,exportedAt}` | isReadError时失败；构造器遇非数组/归一化丢条抛todo_export_incomplete，不能缩短后成功；合法空仍允许 |

D-214已生效，不再挂ARCH-02待决。App组合导出顶层exportedAt为ISO时间字符串，todo独立导出exportedAt沿现行毫秒值（todo.exportTasksPayload），本批不变更已有类型；日志、密钥、deviceId及既有未导出设备状态不进三种导出面。内部撤销日志不对用户承诺导回功能。导出IF05 v2与在飞主写同队列排序，不在队列内等待公开reload/load；主库与todo各有读时点，不承诺跨物理键原子快照。settings导出本无pending guard，本批只保证每次准入请求串行与新读，不增按钮防重要求。

### 2.5 完整撤销日志（D-221）

推荐固定结构，字段语义冻结，实现名称调整须同步IF-03与本模型：

```text
{
  version: 1,
  kind: "clearAllUndo",
  operationId: <本次本地操作标识>,
  createdAt: <毫秒>,
  entries: [
    { slot: "main", present: true|false, value?: <原始值> },
    { slot: "prefs", present: true|false, value?: <原始值> },
    { slot: "aiKey", present: true|false, value?: <原始值> },
    { slot: "todo", present: true|false, value?: <原始值> },
    { slot: "corrupted", present: true|false, value?: <原始值> }
  ]
}
```

- 五个slot固定恰一条，真实键从所属模块常量映射；日志不能决定任意storage写入路径。present=false不携带伪造空值；present=true须保类型和原始内容。原始字符串逐字节等价，JSON对象按结构/类型等价，不以归一化信封代替原值。不能序列化保真时准备失败零删除。
- **一键完整写并读回验等**，禁止分片、补写半份或每删一键就删对应恢复片。日志内容保持不可变；运行时阶段不反复写进日志。仅日志存在已足以让冷启动撤销未提交动作。
- operationId只用于本地重入/诊断关联，不含用户文本/密钥；不是安全令牌。createdAt只用于诊断，不设自动过期删除规则，不因“太旧”丢恢复来源。
- **敏感字段**：entries含健康/账目/物品/待办与密钥原文，保密等级不低于原键。只在本机维护路径读写；正常导出、埋点、console、错误正文与截图不得包含value。安全审查必须核新增键清理成功和未知结果分支。
- 读取日志自身IO未知/损坏/未知version时禁止普通写与新清空，保留它供诊断；不能覆盖为新日志或静默移除。可用有效日志映射旧只读视图；没有已验证旧视图时显示读取/恢复错误，不假造业务数据。

## 3. 运行时状态与一致性

| 状态（不额外落盘） | 数据/界面 | 允许的写 |
|---|---|---|
| initializing / ioError / invalid | 未确认读资格；现有只读快照或错误态 | 无普通写；仅明确启动恢复/用户恢复 |
| ready | 主库/对应todo状态已确认，维护日志不存在 | 对应事务队列的合法业务写 |
| corruptRecovery | 原主键损坏、正在留副本/重置 | 仅本次受保护恢复原语；完成前不放普通写 |
| preparing / deleting / committing | 全清维护；旧内存视图与草稿保留 | 排空已准入写后仅本维护动作；新写拒绝保输入 |
| rollingBack / recoveryRequired | 日志仍保全，读旧状态、恢复未完 | 仅恢复与校验/日志清理；不导出伪完整数据 |
| outcomeUnknown | 最后日志删除结果未知，不能断言成功或已回滚 | 仅查明日志/目标键；确认存在走回滚，确认不存在且目标全空走成功 |

IF09的扫描预览仅为调用内深副本，不是持久状态；出队重算才修改alerted/handledAt。commitInternal失败恢复本次前DB和EVER_ADDED/FAV_HINT_OFF，不留待无关写补盘；成功完成回调给隔离的实际提示，失败空提示，页面展示资格仅进程内。没有新会话去重键/队列/状态表。analytics_toggle先白名单再决定是否读取item_count，关闭仅session_id/device_id/enabled三字段；不含业务正文/损坏原文/密钥。

全清状态流以architecture §3.4为准。**cleared**：五原键及日志确认不存在，再重置DB/计数并失效全会话；**failed**：五原键恢复确认、日志清除、同进程临时态未失效，之后合法新写可继续。可恢复中间态不是“接受部分删除”。取消不进入上述维护状态。

主库与todo仍是独立物理键；正常业务分别串行，但全清用共同维护闸门排空并独占这两队列和密钥/prefs写路径。主库快照在修改前；todo的读改写整体出队；不存在跨页面旧全量快照覆盖。仅todo清空成功使用todo作用域失效，不借用all。

## 4. 初始化、兼容、恢复与回退

**TEST15无业务数据迁移/新增键**：v5/todo1及v1～v4读时迁移规则保持。新版本启动先检查日志并完成恢复/判定，然后允许正常load和必要初始化写。读重试只读；清空“重试恢复”独立，不自动再次删除。每次恢复有界，失败保日志和可恢复状态，不循环刷盘。

**兼容窗口：** 没有日志时旧新代码识别同一组业务键；有日志或其存在性未知时不允许用不认识它的旧代码继续运行，旧代码可能把部分库当空并覆盖。代码回退前必须由新版恢复五键、移除日志、冷读验数；若无法完成，不回退业务代码，保留日志并前向修复恢复路径。成功清空后的删除由用户确认，本批不承诺撤销已完成清空。

**容量/停止：** 日志要一键装下完整五键的实际序列化值，并需要额外总空间；不以原键各自可存推算日志可存。写日志/读回任一失败就不删原键；若日志已落但无法确认，保持闸门并先查明/清理。原键恢复失败保日志，原文不得为腾空间而主动销毁；所有恢复验证通过后及时删日志。没有分片策略、外部云备份、自动清理旧日志的定时任务。

**测试备份与执行责任：** QA在授权合成测试存储内先保存五原键+日志的存在位/原始值（密钥仅合成；保护现有模拟器数据），执行T-review-001的逐失败点和中断恢复矩阵，再逐键恢复测试前状态。mini负责恢复实现；QA独立核冷启数据/失败后的第二写与实际无日志残留；主理人确认集成基线与Git。任何演练失败停止本段出门，不能以文档替代执行。

旧v4→v5迁移用例M1～M10仍可作相应历史依据，旧M11仅“failures非空”不足以证明D-221全保留，沿TC-review-DQ-001；原结果保留不改。回退到v3及更早仍无保证；defaultTool偏好被D-187移除的既有决定不重开。

历史状态：v2.0落盘时模型仅设计完成，其日志/恢复/回退当时NOT-RUN；旧v1.1原稿及原变更理由仍见 `history/DEV-review-20261117-01-before/`、`history/DEV-review-20261117-01-architecture-changes.md`。当前TEST15三组实现及限定QA结果见同目录三份qa-*-record，不据本次合稿追认未重验的旧恢复演练。

图片IF08 v2不进入业务库：work-files原唯一文件名可选加-grid-1…16，九格批内1…9；清理白名单兼容新旧自建名，在途文件释放后清理，借用源/平台tmp不强删。无命名迁移脚本或图像历史键；官方移动仅SDK3.18.0实测，真实相册最终命名未验。tile位置是页面参数，不是新增持久字段。

当前验证/作者核对范围：35生产基线未改，数据/字段/图片QA按各自测试基线限定PASS；本模型仅更新已实现字段资格/调用状态与证据映射。无新增持久迁移执行义务，既有D-221有日志时不得回退旧版的兼容窗口仍适用。最终工程门槛与C/S/T/评审官、③复裁仍待执行，Q-TR-001/S1/OBS/AD016/017不关闭。
