# CC Helper 全项目审查

审查日期：2026-11-17（Asia/Shanghai）。结论：**需修复**。

发现 **15 项确认问题：P1 5 项、P2 10 项**；另有 1 项既有清空行为与需求契约冲突。P1 涉及旧数据覆盖、失败删除污染内存、体重错误入库、并发丢失更新和损坏数据备份失败后的原文丢失。未确认 P0。

本次调用生产模块和页面函数，在隔离的 Node / wx / Canvas 替身环境中复现了相关状态与参数错误。它们不是仅凭注释猜测，但也**不是微信模拟器、真机、真实网络识别或真实图片成品验收**。

## 1. 基线与范围

- 工作目录：`/Users/LXH/claude/CC Helper`。
- Git HEAD：`9000bd6402f5e5ab037e79ccf58f4644b5e257bd`。与上一代码修复 `f58189c` 相比，`miniprogram/`、`tools/` 没有变化；本报告不主张问题由该修复引入。
- 需求以当前工作区为准：project / expiry / ledger / weight 为 `2026-11-16-4` 周期基线；todo / kit 仍沿 `2026-11-06-3`；具体 F 文档有自己的修订标识。
- 开始时已有需求文档修改、测试档案暂存重命名和未跟踪测试资产，详见[工作区记录](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/workspace-status.txt>)。全部保留。本次只新增本报告和相邻证据目录，没有修改业务代码、原需求、测试状态或技能包。
- [基线清单](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/baseline.json>)记录源文件 SHA-256 与检查退出码；被收录哈希不代表该文件已经逐行审查。

| 范围 | 本次实际覆盖 | 边界 |
|---|---|---|
| 文档 | 当前 WORKING-CONTEXT、六模块当前 PRD/F 文档的主路径与风险规则、架构/数据模型、开发交接、WF3 审查、最近测试复裁和 L3 清单 | 历史文档只按疑点追溯，没有逐页重审全部快照 |
| 公共层 | app 初始化；主库/待办存储；迁移、提交、导出、清空；AI 请求封装、临时回填、埋点；总览和设置 | 没有真实服务调用，没有检测设备实际密钥 |
| 保质期 | 首页/添加/详情/分类/提醒及校验、保存、识别与会话失效链 | 视觉和布局按定点代码审查，没有重新跑所有尺寸 |
| 记账、待办、体重 | 页面 JS 的主要流程：新建/编辑/删除/完成/撤销/筛选/统计/设置/识别回填/返回；相关纯逻辑和现有测试 | 复杂算法按场景抽查，没有声称形式化穷举 |
| 百宝箱 | 目录、图片、拼图、证件照、拼豆、二维码、计算、开发工具、亲戚称谓和农历页面；重点追踪画布到导出路径 | 大体量纯算法按风险抽查，真实图像质量/内存/权限仍需平台验证 |
| 服务端/管理端 | 当前交付是原生小程序、本地存储与设备直连识别，未发现配套服务端或管理端 | 不虚构账号、后台权限问题 |

## 2. 优先问题总表

所有下列条目均为**已复现（隔离替身环境）**、当前版本既有问题、处理状态“未处理”。证据只包含合成数据。

| 编号 | 优先级 | 问题 | 直接影响 |
|---|---|---|---|
| CR-001 | P1 | 将读盘系统异常当作“没有数据” | 后续保存覆盖旧数据；删除复查也可能误报清空成功 |
| CR-002 | P1 | 记账删除在事务快照前修改内存 | 删除提示失败，下一次无关保存仍永久删除该账目 |
| CR-003 | P1 | 体重 onShow 重置已填写的单位 | 67.5 kg 可被存成 33.75 kg |
| CR-004 | P1 | 待办只排队写入，没有串行化读取和修改 | 跨页面快速操作丢失前一次完成状态 |
| CR-005 | P1 | 损坏副本保存失败仍重置主库 | 原始损坏内容和可恢复片段一并丢失 |
| CR-006 | P2 | 清空待办调用全模块会话清理 | 清掉其他模块未保存草稿 |
| CR-007 | P2 | 总览来源体重录入取消跳错页面 | 应回总览，实际跳体重首页；测试反而要求错误行为 |
| CR-008 | P2 | 总览未识别记录字段损坏 | 错误显示 ¥0.00 或字符串 null |
| CR-009 | P2 | 分类重名校验在排队前执行 | 连点创建两个同名分类 |
| CR-010 | P2 | 总览“重试”复用已结束的初始化结果 | 故障解除后仍不重新读取 |
| CR-011 | P2 | 压缩保存未使用已测量的文件 | 提示压到目标，实际保存另一质量档文件 |
| CR-012 | P2 | 拼图列表与实际绘制使用两份数组 | 调序、移除不作用于实际图片 |
| CR-013 | P2 | 拼图间距参数名不匹配 | 选择 40px，实际间距 0 |
| CR-014 | P2 | 拼图导出只缩放高度 | 宽图裁切、比例错误 |
| CR-015 | P2 | 切图任一保存失败中断整批 | 9 张仅尝试 3 张，无最终成功/失败汇总 |

## 3. 确认发现

### CR-001 [P1] 普通读取故障被降级为新空库，后续写入覆盖旧数据

**位置**：[storage.readMain](</Users/LXH/claude/CC Helper/miniprogram/utils/storage.js:92>)、[空库分支](</Users/LXH/claude/CC Helper/miniprogram/utils/storage.js:179>)、[启动自动保存](</Users/LXH/claude/CC Helper/miniprogram/app.js:79>)、[todo-store.readRaw/loadState](</Users/LXH/claude/CC Helper/miniprogram/utils/todo-store.js:147>)。

触发：磁盘已有记录，某次 `wx.getStorage` 返回系统错误。主库丢弃错误原因，返回 `ok:false`，随后生成空库且 `corrupted=false`；待办同样返回 `READ_EMPTY`。调用者认为可以正常写入。

实测两种主库情形：没有 prefs 设备标识时，启动自动保存直接把物品、账目、体重清零；有 prefs 时，原盘数据暂留，但内存已为空，随后一次普通设置保存将原有 1 条物品覆盖成 0。待办已有 `existing`，读失败后新增 `new`，落盘仅剩 `new`。

同一错误分类还用于[主库删除复查](</Users/LXH/claude/CC Helper/miniprogram/utils/storage.js:349>)和[待办删除复查](</Users/LXH/claude/CC Helper/miniprogram/utils/todo-store.js:353>)：删除失败、复查也因系统错误失败时，`clear()` 返回成功，但记录仍在。合成复现为 `reportedSuccess=true / remainingTasks=1`。

依据：todo F-07“读取损坏不静默清空、设备存储满不丢旧数据”，以及读失败不能被证明为不存在这一数据完整性要求。主库既有“损坏后保副本重置”约定也不能为吞掉未知 IO 错误提供保护。

证据：`R1-*`，见[初轮复现](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/probes.log>)和[存储补充复现](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/probes-storage-extra.log>)。

建议：明确区分“不存在 / 读取失败 / 内容损坏”；未知读取状态禁止普通写入，不自动 seed 或重置；删除仅在确认键不存在时认定成功。回归应覆盖“存在数据+一次 fail+下一次保存”和“remove fail+get fail”，不能只测 JSON 解析失败。

### CR-002 [P1] 删除失败后内存已丢账目，无关保存会永久提交删除

**位置**：[ledger/detail.js](</Users/LXH/claude/CC Helper/miniprogram/pages/ledger/detail.js:166>)、[commit 快照/回滚](</Users/LXH/claude/CC Helper/miniprogram/utils/storage.js:493>)。

触发：账目详情删除，`setStorage` 失败。详情页先执行 `db.ledgerEntries=next`，才调用 `storage.commit`，因此快照已经不包含被删账目。现有 commit 回滚机制存在，但无法回到删除前。

实测：提示“保存失败，请重试”时，内存 0 条、磁盘 1 条；再进行一次免打扰设置保存，磁盘也变成 0 条。用户无需再次确认删除。

依据：写入失败保留原记录，不能由无关操作提交失败动作。证据：[R15-ledger-failed-delete](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/probes-ledger.log>)。

建议：在 commit 回调内部重新查找目标并修改列表；失败后内存与磁盘都保留。回归必须在删除失败后执行第二个无关写入，并冷读核对原账目仍在，不能只断言 toast 或没有跳转。

### CR-003 [P1] 体重页面返回时只换单位，不转换或保留数值

**位置**：[weight/add.onShow](</Users/LXH/claude/CC Helper/miniprogram/pages/weight/add.js:157>)、[reloadUnit](</Users/LXH/claude/CC Helper/miniprogram/pages/weight/add.js:325>)、[语音回填](</Users/LXH/claude/CC Helper/miniprogram/pages/weight/voice.js:725>)。

触发：显示偏好为斤，空录入表单通过语音确认 `67.5 kg`。`onShow` 先回填数值+kg，再在 `ready.then` 中将单位改成偏好 jin，数值仍为 67.5。手填单位不同于偏好、经设置/语音/后台返回也受同类影响。

实测：`filled={text:"67.5",unit:"jin"}`，实际保存 `weightG=33750`，而语音核对的是 67500g。

依据：[weight F-02 进入与连续操作](</Users/LXH/claude/CC Helper/docs/requirements/weight/requirements/F-02-手动记一次体重.md:74>)要求数值和单位为同一输入组、显式选择受保护；F-03-AC-19/F03-B9。证据：[R5-voice-unit-overwrite](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/probes-extra.log>)。

现有测试直接调用 `applyPendingVoice()`，没有继续执行真实 `onShow→ready.then→reloadUnit`，因此漏掉覆盖。见[测试](</Users/LXH/claude/CC Helper/miniprogram/tests/t-weight-001-pages.test.js:357>)。

建议：偏好仅用于新建初始化；保留在编辑的单位，变更要与数值一起处理。补“斤偏好+kg语音回填+onShow+保存”和“已手填135斤+页面往返”的完整生命周期回归。

### CR-004 [P1] 待办读改写不在同一事务队列，跨页丢更新

**位置**：[todo-store.mutate](</Users/LXH/claude/CC Helper/miniprogram/utils/todo-store.js:275>)、[save](</Users/LXH/claude/CC Helper/miniprogram/utils/todo-store.js:300>)、[列表完成](</Users/LXH/claude/CC Helper/miniprogram/pages/todo/index.js:549>)。

触发：列表完成 A，异步写盘尚未返回，此时打开 B 详情并完成 B。第二个页面读到旧磁盘 A/B，计算出自己的完整列表；排队仅保证两次写的顺序，无法消除第二份旧快照。

实测：两次操作后 `A.done=false / B.done=true`，第一次完成状态被第二次写回覆盖。页面存在的防重入和写队列都不足以保护跨页面读改写。

依据：todo 完成/撤销状态持久化与不丢已成功操作的数据一致性。证据：[R4-todo-stale-rmw](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/probes.log>)。

建议：统一基于最新状态的“读取→校验→修改→写入”串行事务，列表也不能绕开事务保存旧全量快照。用可控延迟写盘执行“列表完成A→详情完成B→依次释放回调”，最终两者均应完成；另测完成/撤销、编辑/清空交错。

### CR-005 [P1] 损坏副本保存失败后仍覆盖原始库

**位置**：[启动损坏分支](</Users/LXH/claude/CC Helper/miniprogram/app.js:58>)、[writeCorruptedCopy](</Users/LXH/claude/CC Helper/miniprogram/utils/storage.js:218>)。

触发：主键是损坏 JSON，保存 `_corrupted` 因配额等原因失败。`writeCorruptedCopy` 以 `false` 正常 resolve，但启动 `.then` 不检查该值，继续保存空主库。

实测：原始数据含可辨识的 `recoverable-fragment`，备份写失败后 `_corrupted` 不存在、主库 `items=[]`。两个存储位置都不再保留原文。

依据：[expiry PRD 稳定性要求](</Users/LXH/claude/CC Helper/docs/requirements/expiry/prd.md:1264>)明确重置须保留损坏副本。现有写队列和 `keepCorrupted:true` 仅管顺序/清理，不能保证备份写成功。

证据：[R16-backup-fails-raw-overwritten](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/probes-storage-extra.log>)。建议：备份失败时停止破坏性重置，保留原键并展示可恢复错误；回归分别控制副本和主键写入结果。

### CR-006 [P2] 清空待办误清其他模块未保存草稿

**位置**：[onClearTodo](</Users/LXH/claude/CC Helper/miniprogram/pages/settings/index.js:275>)、[全局失效函数](</Users/LXH/claude/CC Helper/miniprogram/pages/settings/index.js:573>)、[记账表单失效](</Users/LXH/claude/CC Helper/miniprogram/pages/ledger/add.js:507>)。

触发：记账新增已填 `123.45`，去应用设置配置识别，切待办分组清空待办，再返回记账。成功分支调用全局 `invalidateSessionState()`，遍历所有页面并清理多个模块回填。

实测：待办清掉，同时账目草稿金额从 `123.45` 变为空。依据：[todo F-07-AC-10](</Users/LXH/claude/CC Helper/docs/requirements/todo/requirements/F-07-存储与导出.md:159>)要求其他模块/密钥不变。证据：[R2-todo-clear-cross-module](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/probes.log>)。

建议：按模块清理待办草稿、识别和撤销，只有全量清空才失效所有模块。回归以其他模块存在草稿为前置，并核对内容保留。

### CR-007 [P2] 总览来源“记体重”的取消去向错误，测试预期也写反

**位置**：[weight/add.goBackBySource/onCancel](</Users/LXH/claude/CC Helper/miniprogram/pages/weight/add.js:544>)、[错误测试预期](</Users/LXH/claude/CC Helper/miniprogram/tests/t-weight-001-pages.test.js:260>)。

总览快捷新建没有 `from`，取消与保存共用导航函数，实际 `redirectTo('/pages/weight/index')`。但[weight F-02 来源表](</Users/LXH/claude/CC Helper/docs/requirements/weight/requirements/F-02-手动记一次体重.md:76>)和[project A17](</Users/LXH/claude/CC Helper/docs/requirements/project/requirements/F-01-原型优化-暖纸调性与今日总览.md:245>)要求取消回发起总览、保存才按模块规则去首页。

现有测试以“总览保存回首页”为理由，断言“取消应 redirectTo 瘦了么首页”，把保存规则误用到取消。这是可定位的判据错误。

证据：[R6-overview-cancel](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/probes-extra.log>)。建议分开成功/取消策略，补真实来源栈、滚动、子层先关闭和无新增记录的断言。

### CR-008 [P2] 总览把无效记录字段显示为零或 null

**位置**：[ledgerCard](</Users/LXH/claude/CC Helper/miniprogram/pages/overview/index.js:357>)、[weightCard](</Users/LXH/claude/CC Helper/miniprogram/pages/overview/index.js:409>)。

触发：持久化记录存在非法金额/体重字段（例如损坏/旧数据中的 `amountFen:"broken"`、`weightG:"broken"`）。当前只识别数组等粗粒度异常，没有在展示前保留记录校验故障。

实测：记账卡 `ledgerError=false`、支出 `¥0.00`、条数“今日1笔”；体重卡 `weightError=false`、数值为字符串 `null`。

依据：[project F-01 单卡失败](</Users/LXH/claude/CC Helper/docs/requirements/project/requirements/F-01-原型优化-暖纸调性与今日总览.md:76>)、A29：无效记录字段应显示对应卡读取失败，不能假0。证据：[R7-corrupt-card](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/probes-extra.log>)。

建议：在读取/聚合边界进行记录字段校验，将损坏作为模块错误传到 UI，保留其他卡可用。注意旧迁移约定允许缺失新字段默认空数组，本条不把正常迁移的缺省行为当作缺陷。完整备份也需另行确认不会把损坏内容静默省略成正常空数据。

### CR-009 [P2] 双击新建分类可绕过重名校验

**位置**：[category.onConfirm](</Users/LXH/claude/CC Helper/miniprogram/pages/category/index.js:115>)，[添加页同类创建逻辑](</Users/LXH/claude/CC Helper/miniprogram/pages/add/index.js:1144>)。

两次确认在第一次 commit 出队前都通过重名检查；回调中只追加，不重新检查，也没有提交中锁。实测同名 `custom` 生成 2 条。

依据：[expiry PRD 分类约束](</Users/LXH/claude/CC Helper/docs/requirements/expiry/prd.md:621>)名称不可重名；现有唯一性检查存在但时机不对。证据：[R8-category-double-submit](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/probes-extra.log>)。

建议：确认提交中锁+事务内以最新列表查重；回归连续确认、不同入口同名创建，确认只产生一类。

### CR-010 [P2] 初始化失败后，总览“重试”不发起新读取

**位置**：[overview.onRetry](</Users/LXH/claude/CC Helper/miniprogram/pages/overview/index.js:207>)、[app.ready 故障结果](</Users/LXH/claude/CC Helper/miniprogram/app.js:87>)。

`ready` 初始化结束后是固定 Promise；失败结果含 `loadError:true`。重试只是重新 `.then` 相同 Promise，没有重新 `storage.load` 或替换 ready。

实测从实际 App 初始化注入一次 IO 抛错，随后解除故障，磁盘仍有1条；点重试额外读取调用数为0，页面仍为 loadError。这个探针验证恢复逻辑，不代表断言某种微信异常的发生频率。

证据：[R9-startup-retry](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/probes-storage-extra.log>)。建议提供真正的重载入口并统一更新错误状态；解除故障后应有新的读调用并展示原数据。其他复用 ready 的页面一并排查。

### CR-011 [P2] 压缩结果与保存文件不一致

**位置**：[压缩迭代](</Users/LXH/claude/CC Helper/miniprogram/pages/kit/img.js:203>)、[onSave](</Users/LXH/claude/CC Helper/miniprogram/pages/kit/img.js:304>)。

迭代将通过体积检查的文件保存在 `lastPath`；保存按钮却重新以 quality=0.9 导出 Canvas，未保存该文件。

受控文件信息：0.9/0.75 档600KB、0.6档180KB、目标200KB。界面提示180KB达标，最终送相册路径却为0.9档。数值是替身夹具，证明文件选择错误，不是实测JPEG压缩率。

依据：kit F03-B2/B3 与 AC-01/02 的实测值承诺。证据：[R10-compress-wrong-file](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/probes-kit.log>)。同链另见 `this.tries` 未初始化导致显示0次，`fileSize` 读取失败返回0会形成错误成功判据。

建议直接保存被测的产物；换图/换目标令产物失效，计数重置，体积读取失败显示失败。回归核对保存路径与测量路径一致，并在真实平台复核成品字节数。

### CR-012 [P2] 拼图调序/删除仅改缩略图列表

**位置**：[onMove/onRemove](</Users/LXH/claude/CC Helper/miniprogram/pages/kit/collage.js:190>)、[plan/drawStitch](</Users/LXH/claude/CC Helper/miniprogram/pages/kit/collage.js:215>)。

UI 使用 `data.imgs`，绘图与导出使用 `this.imgs`。移动/删除只改前者。实测UI从A/B变B/A，绘制仍A/B；再删除B，UI只有A，实际仍画A/B。

依据：kit F04-B4、AC-03。证据：[R11-stitch-reorder-delete](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/probes-kit.log>)。建议统一有序图片源（可按路径关联解码对象），用含明显A/B标识的图片验证缩略图、预览、导出三者一致。

### CR-013 [P2] 拼图间距参数传错名称

**位置**：[collage.plan](</Users/LXH/claude/CC Helper/miniprogram/pages/kit/collage.js:217>)、[kit.stitchPlan](</Users/LXH/claude/CC Helper/miniprogram/utils/kit.js:557>)。

页面传 `{gapPx:40}`，算法读取 `opts.gap`，始终取0。两张100px高图片选择40px间距，第二张 top 实际100，应140。符合 kit F-04 长图拼接入口参数与 F04-B8 的可调整间距约定。

证据：[R12-stitch-gap](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/probes-kit.log>)。建议对齐接口参数，并补页面调用到 helper 的集成断言；单独测试 helper 不会暴露此问题。

### CR-014 [P2] 宽图拼接导出只缩放高度导致裁切和变形

**位置**：[exportStitch](</Users/LXH/claude/CC Helper/miniprogram/pages/kit/collage.js:302>)。

统一宽1000px时，导出 canvas 被限制为640px；y和h乘scale，绘制宽 `p.w` 却仍1000。合成读数：画布宽640，绘制宽1000，高按640缩放，横向超出画布且纵横比例失配。

依据：kit F04-B5 要求等比、不裁切、不变形。证据：[R13-stitch-export-ratio](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/probes-kit.log>)。建议所有绘制维度一致缩放或统一 context.scale；另用棋盘格/带四角标识图片核对成品边界与比例。

### CR-015 [P2] 切图遇一张失败立即中断，成功完成提示也不正确

**位置**：[exportGrid](</Users/LXH/claude/CC Helper/miniprogram/pages/kit/collage.js:265>)。

递归下一张只在 success 分支；catch 提示后结束。实测9张第3张失败，只尝试保存3张，后6张不执行。正常终止分支还提示“没有可导出的内容”，没有结果汇总。

依据：kit F04-B3、AC-02 明确“某张失败不阻断其余，结束汇总成功X/失败Y”。证据：[R14-grid-aborts-on-failure](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/probes-kit.log>)。

建议逐张记录结果并继续，最后统一汇总；权限被拒的处理需遵循既有引导规则，不循环弹授权。回归分别测第3张失败、第1张失败、全部成功和权限被拒，核对尝试数与汇总数。

## 4. 既有冲突、已登记事项与待验证范围

### DQ-001：全量清空“部分失败”契约冲突，不能只改会话清理

[storage.clearAll](</Users/LXH/claude/CC Helper/miniprogram/utils/storage.js:572>)先删主库、再删附属键/待办；附属键失败时主库已经删掉。[settings 部分失败分支](</Users/LXH/claude/CC Helper/miniprogram/pages/settings/index.js:531>)保留会话草稿，只有全部成功才全局失效。

本次复现：只有密钥删除失败时，主库账目已清零、记账草稿456.78仍在，回旧表单保存后又出现1条账目。证据为初轮日志 `R3-partial-clear-stale-draft`。

这不是本次首次发现的风险：[WF3 R-3](</Users/LXH/claude/CC Helper/docs/development/project/reviews/DEV-project-20261113-01/wf3-correct.md:61>)和[开发交接](</Users/LXH/claude/CC Helper/docs/development/project/handoff-dev.md:45>)已以 SUGGEST 记录。但当前 [expiry F-05-AC-11](</Users/LXH/claude/CC Helper/docs/requirements/expiry/requirements/F-05-设置.md:76>)、[F-07-AC-13](</Users/LXH/claude/CC Helper/docs/requirements/expiry/requirements/F-07-数据持久化.md:167>)写的是“失败后所有模块、密钥和草稿都保留”。实现的可部分删除与该契约冲突。

需先定统一口径：若坚持失败全保留，跨键操作要设计可恢复的事务/补偿；若接受部分删除，应写明可观测结果、重试规则与已删除范围的会话失效。不能只在部分失败时全局清草稿，否则仍违反当前“失败全保留”规则。本报告不擅自替用户接受部分删除风险，也不把既有建议假写成新发现。

### 已登记的新需求不能拿来指责旧版本漏验

[WORKING-CONTEXT C-018](</Users/LXH/claude/CC Helper/docs/requirements/WORKING-CONTEXT.md:3>)已记录：expiry 空态 FAB 避让（F-01-AC-14）、详情环心副标题 `MM-DD 到期`（F-03-AC-07/DoD25）及原型/断言重锚属于下一开发周期。当前实现尚未跟进是已明示的交接状态，未计入本次15项缺陷。

kit 剪贴板隐私 S-1、真机权限恢复和输入法遮挡等已有平台/测试记录，本次没有新的外部证据推翻其状态。当前 `project.config.json` 仍为 touristappid、开发态关闭域名校验，意味着此次检查没有验证正式 AppID、域名配置及真实识别链路；不单凭开发配置登记安全缺陷。

### 文档中有少量过期“当前值”，易误导接手

[WORKING-CONTEXT](</Users/LXH/claude/CC Helper/docs/requirements/WORKING-CONTEXT.md:9>)仍有“HEAD=f58189c/当前HEAD”的文字，现场实际 HEAD 为9000bd6（源码未变）；[expiry 数据持久化](</Users/LXH/claude/CC Helper/docs/requirements/expiry/requirements/F-07-数据持久化.md:31>)仍写“schemaVersion 当前4、将升5”，当前生产已是5。`project.config.json` 自定义编译入口仍指向退役的 `pages/tools/index`。建议归档历史基线语句，当前状态明确写代码/需求/原型三个版本；删除或更新失效开发入口。这些维护项未凑入确认业务缺陷数量。

## 5. 对整体工程与三个团队衔接的判断

已有基础值得保留：业务核心与页面大体分层、金额使用整数分、体重有明确单位转换、主库存在写队列/快照回滚、识别有迟到回调校验、需求和交接保留版本与证据边界。当前问题的重点是这些机制没有覆盖完整业务链，而不是需要推倒重做架构。

1. **状态写入边界不统一。** 主库有 commit，部分页面却先改共享对象；待办有写队列，但读取/修改仍在队列外。建议给页面收敛成少量业务动作接口，动作内部完成校验、最新状态读取、修改与持久化。以 CR-001/002/004/005 的故障场景验收，避免只抽一个通用 helper 后宣称解决。
2. **会话状态缺少明确归属。** 全量清理函数被模块清空调用，数据与单位在返回时分别覆盖，Canvas元数据与UI列表各维护一份。按清空范围、当前表单、实际导出产物定义单一事实来源，分别解决 CR-003/006/011/012。
3. **部分测试把实现细节当判据。** CR-007 的测试直接把“保存”规则用于“取消”；CR-003只测子函数，未测生命周期；拼图参数和导出错误说明纯算法正确不代表页面接线正确。新增测试应从 F/AC 写出独立预期，再串起入口、动作、持久化、返回、重新读取。
4. **更多静态/变异计数不能替代缺失场景。** 此次693条全绿与15项问题可以同时成立，因为很多错误发生在没有被断言的调用关系、时序和失败后的第二次操作。全量变异只衡量已有断言，不会自动发现错误判据或未建模流程。
5. **团队交接应携带“证据适用范围”。** 需求团负责消除 DQ-001 这类契约冲突；开发团对5项P1和相关存储/生命周期链修复并补有区分力的回归；测试团独立验证完整路径及成品，继续保留真实平台项的未验证状态。这里是基于项目产物的改进建议，本次没有修改三个技能包，也没有审计其每次 ZCode 调度过程。

最近[测试复裁](</Users/LXH/claude/CC Helper/docs/testing/cycles/TEST-project-20261115-01/verdict-20261116-reverdict.md:14>)的66个TC通过、104个AC满足，绑定的是 f58189c、需求2026-11-06-3及该周期所选场景，报告也列出 N/A 和边界。它不能扩展为“当前全项目所有功能都已正确”，但本次新发现也不意味着可以无证据否定此前每条实际执行记录。应新增缺陷/场景、按修复版本复核。

## 6. 本次验证记录

| 检查 | 实际结果 | 证据与解释 |
|---|---|---|
| `npm test` | 693通过、0失败，exit 0 | [日志](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/npm-test.log>) |
| `node tools/selfcheck.js` | 脚本报告全部通过，exit 0 | [日志](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/selfcheck.log>) |
| `node tools/minicheck.js` | 脚本报告全部通过，exit 0 | [日志](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/minicheck.log>) |
| `node tools/dod_coverage_check.js` | 无阻塞问题，exit 0 | [日志](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/dod.log>) |
| `node tools/verify-optimize.js` | 28项通过，exit 0 | [日志](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/optimize.log>) |
| 5组定点复现脚本 | 20个合成场景按断言复现，exit 0 | [汇总](</Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/reproduction-summary.log>)：覆盖15项问题与1项已知契约冲突，多个场景属于同一根因 |

selfcheck/minicheck 日志还包含最小 DOM 替身中的 `document.querySelectorAll is not a function`、`bar.remove is not a function` 等初始化诊断，最终门禁仍绿。不能凭这些异常直接认定真浏览器出错，也不能把该次执行宣称为完整页面初始化或真实交互通过。

未运行：全量 mutation（本次没有修改业务/门禁，无需为确认已有缺陷再付出全量成本）；微信开发者工具实际点击；真机；真实识别 API；相册、麦克风、文件分享等原生系统交互；全量视觉/可访问性、全部历史文档与算法穷举。既有 L3 项继续见[L3真机清单](</Users/LXH/claude/CC Helper/docs/testing/L3真机验收清单.md>)。

可重跑复现：

```sh
node '/Users/LXH/claude/CC Helper/.e2e/reviews/2026-11-17-full-project-review.evidence/run-probes.cjs'
```

脚本仅使用合成内存 wx 存储、Canvas 调用记录和本地模块，日期冻结为2026-11-17，不访问真实小程序数据、不调用外网。输出 `REPRODUCED` 表示**旧错误行为已观察到**，不是产品验收 PASS；修复后对应断言理应不再满足，需改为独立的正确行为回归。跨目录运行可设置 `CC_REVIEW_ROOT` 指向项目根。

## 7. 修复顺序与 E2E 交接

先处理 CR-001/002/004/005 的持久化与失败保护，及 CR-003 的体重错误入库；再修范围清理、来源导航和总览错误状态；图片工具按压缩、拼接、切图三条完整链回归。不要只修触发样例，相关入口应共用修正后的边界。

| 审查项 | 需求/既有AC | 前置与操作 | 必须核对的结果 | 方式/依赖 |
|---|---|---|---|---|
| CR-001/005 | todo F-07；expiry PRD§6.5 | 有旧数据；读故障/损坏副本写失败；再普通保存 | 原盘不被覆盖；错误可辨；副本失败保原文；清空不假成功 | 隔离故障注入+重载回读 |
| CR-002 | 记账删除/失败保留契约 | 删除写盘失败，再改无关设置 | 原账内存/磁盘都还在 | 页面动作+冷读 |
| CR-003 | weight F02-B、F03-B9/F-03-AC-19 | 斤偏好、语音67.5kg；另测已手填135斤；跨页返回保存 | 单位和值成组；67500g不变；手填不覆盖 | 生命周期+实际小程序回归；识别本身另测 |
| CR-004 | todo F-03/F-07 | 延迟完成A写盘，打开B详情并完成B | 两条都完成；撤销/重入也不丢其他更新 | 可控延迟回调+页面场景 |
| CR-006 | todo F-07-AC-10 | 其他模块有草稿，清空待办 | 只清待办范围 | 设置真实入口 |
| CR-007 | project A17；weight F-02 来源表 | 总览空表/已填新建，取消；子层打开时返回 | 先关子层，再回总览原位置；无新增 | 模拟器/真机 |
| CR-008/010 | project A29 | 非法字段与一次初始化错误，解除后重试 | 单卡错误不假0；重试确实读新状态 | 故障注入+恢复 |
| CR-009 | expiry F-04；PRD§6.4 | 连点新建同名分类 | 仅一类；失败仍能重试 | 延迟写盘+页面操作 |
| CR-011 | kit F03-B2/B3/AC-01/02 | 多档压缩达标后保存；换目标/读大小失败 | 保存被测文件，实测体积与提示一致 | 替身断言+真实图片 |
| CR-012/013/014 | kit F04-B4/B5、AC-03 | A/B/C调序删图、40px间距、宽1000px | 顺序、间距、比例、四角都正确 | Canvas断言+成品视觉 |
| CR-015 | kit F04-B3、AC-02 | 9张中第3张失败 | 其余仍尝试、准确汇总8成功1失败 | IO故障注入+相册核对 |
| DQ-001 | expiry F-05-AC-11 / F-07-AC-13 | 主库已删但附属键失败，返回旧表单 | 按澄清后的统一契约断言；不能沿矛盾口径给PASS | 需求先澄清 |

修复版本：尚无。新增正式 TC/缺陷单应由后续开发/测试周期分配，本报告未伪造编号或将隔离复现代记为正式 E2E 结果。
