# TEST15 mini 数据组六项修复作者回执

- cycle-id：DEV-review-20261117-01 / TEST15；作者 `/root/mini_test15_data`，2026-11-20 07:17–07:49 +08:00。
- 授权：D-223，主理人六BUG有限派发；N=2含root，无再委派、无commit/push/暂存、未改正式tests/tools/依赖/lockfile/③证据。新增作者脚本与记录均为本目录 `mini-data-*`。
- 输入：`tasks/T-review-001-test15-contract.md` v1.0（IF06v2/IF04v2/IF09v1/IF01v3/IF05v2）；本目录qa-intake对应六行与§6；C-021；architecture v2.1/data-model v2.0。包磁盘`2026-11-19-evidence-closure-v1`，角色热加载版本unknown。实读coding/testing/visual/wechatide及documents/runtime/delivery适用规则；项目/todo设计方向和令牌2026-11-06-3、prototype精确view段、适用平台风险。
- 输入代码：HEAD9000bd6402f5e5ab037e79ccf58f4644b5e257bd加已有脏工作区；264项 initial aggregate `4dca28aeb4fba9c1e9070bbb1d7b5b3f6f88a8fbdb0ab79f176bbbe3a8f024fa`，原字节`before/`。
- 最终代码：仅下列8文件改变；8文件aggregate `a46292b979949a0dd014f435dd050c509efe4b25a04c953fdc413a1049d4e560`（mini-data-code-baseline.json）；264项aggregate `ecfd61349d828c7fecf1439d6f7691554bd6edf013a336e61888cf2edc1366d2`（mini-data-current-264-baseline.json）。精确本批diff为 `mini-data-initial-to-current.patch`，逐项列表 `mini-data-code-files.json`。`mini-data-baseline-verify-final.log`只报告这8项预期差异，未将已有全部Git diff充作本批修改。

## 文件与任务实现

| 文件 | 本批变化 |
|---|---|
| miniprogram/utils/todo-store.js | decodeRaw一次归一化若丢条，发布corrupted/tasks空/envelope null。mutate既有唯一错误判据出队阻止回调和写；修正过时导出/全清注释。 |
| miniprogram/utils/todo.js | exportTasksPayload拒绝非数组或归一化丢条，不能制造缩短成功产物；合法归一化继续。 |
| miniprogram/pages/todo/index.js | 普通mutate返回readFailed时用读取失败文案；既有重读错误态接线保持。 |
| miniprogram/utils/alerts.js | 同步只在深副本计算预览；每次扫描进commitInternal后重算，scanAll一事务至多一主写；完成通知只给已提交实际提示，失败空结果；回调异常隔离。 |
| miniprogram/utils/storage.js | 内部事务false/throw/reject恢复DB/EVER_ADDED/FAV_HINT_OFF；导出在原主队列内直接loadNow只读新读与publishReady，严格主库校验后读独立todo，维护期间拒产物。 |
| miniprogram/pages/home/index.js | onShow只消费扫描完成结果更新归档/角标/提示，隐藏/换次展示抑制迟到回调；完成render异常走loadError。 |
| miniprogram/pages/alert/index.js | onShow单次扫描；完成只调render(true)避免递归；终局内容/提示按已提交结果；卸载/隐藏抑制迟到回调、render异常走loadError。 |
| miniprogram/utils/track.js | 先构造session/device，再仅当事件白名单允许且未omit时读取items计数；analytics_toggle完全不访问items。 |

未改app.js、settings.js、overview.js、WXML/i18n：已有loadState、导出、统计成功后render接线可以接收修复结果；未新增持久状态、依赖、通用验证框架。ledger/weight字段、导航体重表单、图片后续批不在本次改动中；Q-TR-001 items非数组分支未改。

| BUG / T | 根因 | 实现与作者状态 |
|---|---|---|
| todo001 / G1 | normTasks丢null后仍READ_OK导致伪空 | 已实现；原生mixed总览与列表错误可见，pure/mixed/非对象/空标题离线拒读；错误恢复实点已验。 |
| todo002 / G1 | 同一过滤链和导出构造器允许缩短 | 已实现；真实App与独立按钮拒绝mixed，恢复源后各同页成功；实际clipboard JSON为受控边界，零真实剪贴板外发。 |
| todo003 / G1 | mutate用过滤副本全量回写 | 已实现；坏源两动作callback/write均0原文exact；原生缓存行完成动作遇坏源零写；合法新增/完成/合成库冷读成立。 |
| expiry003 / G2 | 预写共享DB，内部提交失败不回滚，下次无关写补落失败位 | 已实现；两原扫描fail真实hit1→真实阈值15→cold保全→真实home重试置位；两消费者源码已接，alert页原生接线仍NOT-VERIFIED，不能整体PASS。 |
| expiry001 / G3导出子段 | 导出只校验缓存，不新读主键 | 已实现；设置同page三按钮main读3，前两拒绝，源改合法第三成功，payload旁账exact，导出零业务写。 |
| expiry004 / G6 | omit之前先items.filter，mixed null抛错丢事件/render | 已实现；真实switch首fail→事件0/raw与UI true，第二成功→唯一3字段关闭事件/raw与UI false/items exact。 |

AD关联和修复计数沿qa-intake §5，由root/原维度审查员裁定。本席不关闭BUG、不重置历史次数、不自造attempt-ID。本次没有已确认产品有效修复失败；工具脚本错误、旧测试假设冲突分别保留，最终次数以QA独立判读为准。

## 模块验证及原始记录

环境Node v22.22.3；异步自查均用setImmediate/value copy与实际模块公开入口，wx为受控外部边界。以下是作者范围，不是QA独立结果。

| 命令/步骤 | 原始记录 | 实际结果与限制 |
|---|---|---|
| node --test miniprogram/tests/todo-store.test.js miniprogram/tests/todo.test.js | mini-data-g1-existing.log | 84/84 PASS。 |
| node mini-data-g1-check.cjs（从项目根使用本目录完整路径） | mini-data-g1-check.log | PASS：5损坏源/4合法兼容、坏源两次普通动作零业务回调/写；缺键新增、首写fail→独立第二写→新读保全。 |
| node --test miniprogram/tests/storage-queue.test.js miniprogram/tests/track.test.js | mini-data-g2-existing.log | 实际runner执行19条storage队列，8PASS/1FAIL/10cancelled；不存在独立track文件，不能称track测试已覆盖。第9条同步共享置位旧断言首先失败，后续hold未释放造成取消。 |
| node --test miniprogram/tests/storage-queue.test.js miniprogram/tests/export-backup.test.js miniprogram/tests/alerts.test.js miniprogram/tests/alerts-muted-dnd.test.js miniprogram/tests/cr007-cr008-alerts-persist.test.js | mini-data-g2-existing-run2.log | 51条：24PASS/17FAIL/10cancelled，exit1；不是全量通过。正式文件未修改。 |
| node mini-data-g2-check.cjs | mini-data-g2-check-run3.log | PASS：两扫描fail后第二写/冷读、前序用户成败与扫描交错、内部false/throw/reject计数回滚、导出逐次main新读/零业务写/错误恢复、mixed统计白名单。 |
| node --test miniprogram/tests/review-cr1-session.test.js miniprogram/tests/review-a1-storage.test.js | mini-data-shared-regression.log | 46/46 PASS，覆盖关联会话/授权窗口与存储回归。 |
| node --check逐个8生产文件；git diff --check -- 八文件 | mini-data-syntax.json；mini-data-diff-check.log | 全部exit0。 |
| node mini-data-callback-check.cjs | mini-data-callback-final.log | 最终home/alert完成回调异常→错误态与隐藏回调抑制PASS。明确是隔离方法级验证（scan回调替身），不是原生入口证明。 |

旧测试名逐项初分位于 `mini-data-old-test-classification.json`（27行含10取消）。16个提醒/队列失败主要依赖调用同步立即改共享DB、保存尚未settle即断言或直接把预览送提示；应由QA按IF09迁移观察时点，保留前序用户失败而扫描成功的业务正控。export-backup“L1导出异常”先core.setDB(null)，但真实存储健康，新契约重读恢复故旧失败预期不成立；需从实际读取/构造边界重新设计异常例。页fixture与异步回调差异仍需QA独立判断，不能把17红全当已证明“只改断言即可”。

作者辅助错误原件完整保留：G2临时脚本首轮语法错误、第二轮item字段误用shelf而非shelfVal导致未到提醒（故障未命中），修辅助后run3 PASS；G1原生首轮把wx对象当JSON字符串读，原链已进行到合法新增，安全恢复后修读取脚本run2完成；这些是工具/fixture错误，不签产品FAIL。

## 实际运行、接线与证据版本

官方工具发现无MCP后使用wechatide CLI skill-call v0.3.11 / Codex；status与current原件 `mini-data-cli-{status,current}.stdout/.stderr`。本次equal/loginExpired=false，无pendingTask。actual project `/Users/LXH/claude/CC Helper/miniprogram`，AppID wxf4ae013f03f2847c、SDK3.18.0、automator0.13.0、9420原IDE，viewport历史375×812，本次截图608×1317像素（导出缩放，未切机型）。模拟器真实元素tap/input，数据合成、wx故障/隐私成功/clipboard/reportEvent/request/uploadFile边界受控，无真实AI/相册/外发。

1. `mini-data-native-g1-run2.log` / `mini-data-native-g1-result.json`：实际总览→待办mixed错误；设置App导出坏源拒绝→同settings page5244恢复后成功；独立导出page5245坏源拒绝→同页成功；源变坏后原行完成按钮零写→错误态；源恢复→重试→实际新增→完成→合成库cold新读。各动作状态与边界 `mini-data-g1-*`，首轮完整保存在 `mini-data-native-g1-run1/`。
2. `mini-data-native-g2-run1/`：两支扫描fail→第二阈值写→cold→home重试的逐步原件成立。更正摘要 `mini-data-native-scan-corrected-summary.json`确认两个failHit=1、failed/second/cold items exact、threshold=15。首轮 `homeAndAlertConsumers:true` 是过强声明，**撤回alert部分**：点铃铛后仍pages/home/index，不证明提醒中心接线。run2等待后另一导航到settings未命中，原件在 `mini-data-native-g2-run2/`；无可靠目标页时停止，不再反复重放。
3. `mini-data-native-settings.log` / `mini-data-native-settings-result.json`：独立准备settings页（不冒充来源导航）后真实按钮三点击读3/复制1/零业务写；mixed开关fail0事件→success唯一关闭事件/UI false，完整边界 `mini-data-export-three-clicks-boundary.json`、`mini-data-toggle-{failed,success}-boundary.json`。
4. `mini-data-runtime.jsonl`按动作追加；刷新CLI stdout/stderr原件保留；`mini-data-g2-scan-runtime-code.json`等读取了实际home.onShow含完成回调的运行代码。G1/G2/设置自查时源码已包含主要数据修复。**运行结束后仅home/alert增加完成render异常catch**：8文件最终baseline已更新，该最后差异只完成syntax/方法级验证，不声称旧原生证据覆盖最终两页完整运行包；QA需对最终源码编译复核这两个消费者。

## 视觉自查（实际读图，部分未验证）

依据project/todo设计方向和令牌2026-11-06-3，prototype/index.html精确`viewList`11054附近、overview 3338附近、settings 3938/3965附近。无WXML/CSS改动，复用既有错误/关闭状态。

已实际读取实现图 `mini-data-g1-todo-error.png`、`mini-data-g1-overview-error.png`、`mini-data-analytics-off.png`：错误文案和重试/清空出口可见、不伪空；总览单卡错误，旁卡正常；统计开关灰色关闭、成功toast可见，文字未横向截断。不是全页面视觉验收。

原型只读源的本目录临时渲染副本 `mini-data-prototype-error.html`，仅注入同一合法旁task与readFailure/清理演示undo，并将手机内容375×812对齐；Chrome原生截图 `mini-data-prototype-error-clean.png`已实际读取。初版截图误带原型shot自带undo条，保留`mini-data-prototype-error.png`，不用于最终比较。实现与原型同错误语义但存在**既有差异**：原型保留tabs/底部新增，错误卡为纸白且只给重试；实现用红色错误卡、重试+清空，不显示tabs/FAB。源需求明确错误+重试/清空，当前有限修复未改已确认模板，差异留QA核对；**视觉还原不签PASS**。overview/analytics没有同态原型配图，不以单图替代。

## 平台、恢复与资源交接

- OF01异步wx失败回调：实际注入hit与离线异步值隔离已验；内部quiet失败无用户保存失败toast，失败位回滚。OF02配额边界未做真机容量测试。
- todo TP01：仍为应用内能力，无新增订阅消息。TP02/03录音与真实AI不在本段，无新增权限/网络链。导出原隐私按钮保留，原生隐私UI/真实剪贴板未验。
- 统计白名单与同意窗口：mixed关闭真实页面+受控reportEvent验证；关联46条通过，不代表平台后台收到。无额外持久键、无外部服务/云开发/支付变更。
- `mini-data-private-original.json`权限0600，运行前新读K6+extra（extra仅__qa_toasts__），不使用旧快照覆盖当前原值。每段恢复均新读核验。
- 最后 `mini-data-restoration.json`：K6 exact=true、extra exact=true、overview单栈、hook undefined、maintenance null；恢复前`mini-data-restore-boundary.json` pending=0，无未决写结果；automator已disconnect。原始analytics=true，为避免真实外发，恢复原字节后在受控边界下readOnly reload+逐键新读，再去hook；**原库未cold启动**。合成analytics=false库已cold验证。
- GUI/CLI操作权已明确释放给root/后续QA，保留原IDE/9420，不关闭窗口、不清理未知进程，无新后台服务。本席后续未再操作GUI。

## 契约疑问、IS_PASS与下一步

唯一文字偏差：任务书§4条6“已在飞按钮按现有pending防重”与settings现有onExport/copyExport无pending guard不符。root明确本批不增加未报告按钮行为，保留队列串行，交架构修正文案。无自创接口或业务政策；Q-TR-001仍待原渠道裁定。

**IS_PASS=否（源码切片可交QA，作者自查部分通过）**：8文件完整、无本批占位、六BUG实现已落盘；代表数据链/部分真实入口通过。必需缺口：alert原生实际入口与最终home/alert运行包、正式旧测迁移及全量闸门、完整原用例分支（清理/撤销/维护交错等）与独立C/S/T复核、完整同态视觉。缺口不是BUG已关闭，也不把作者PASS换成QA PASS。

下一席QA从最终manifest核验，先最终编译+真实home/alert回调与六BUG代表链，再按任务书必要旧正控/维护/导出串行/权限/撤销影响集迁移正式测试；后续9BUG继续root总任务。此次不承担ledger/weight坏字段、导航/表单、图片修复，不改③当前不通过裁决。
