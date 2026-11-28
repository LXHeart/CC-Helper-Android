# 批 10 修复 · 正确性定向审查（席位 fused-android-review-correct）

- 审查对象：commit `1cea69d9`（批 10 修复 72 条）相对基线 `3c2df2fa` 的**业务改动**。
- 重点：**修复引入的新缺陷**（不含格式化 diff）。
- 方法：只读源码 + 交叉 grep 调用点（未运行 flutter/dart/gradle；未参与本批修复）。
- 结论分级：**正确** / **有问题**（实现与口径不符，需修） / **需补证**（判据不足或依赖未验证面）。

---

## 0. 总览

| # | 审查项 | 结论 | 严重度 |
|---|---|---|---|
| 1 | 候选卡重放（B05-1/C03-1）载荷剥除 | **有问题**（update 类丢失数据字段 → 假成功/假失败） | P2 |
| 2 | AD-032 五秒窗口是否可绕过（`todo.undo` 在册） | **有问题**（无窗口 + 删下一期） | P2 |
| 3 | 记账 businessKey 纳入备注（B02-1/C01-2） | **有问题**（跨路径去重回归） | P2 |
| 4 | AD-030 三处一致性（门 0 / 补投 / 设置收敛） | **正确**（另 1 条需补证、1 条残留） | P3 |
| 5 | AD-030 补投守卫与 `_republishAttempted` 顺序 | **有问题**（DND 分支仍烧额度） | P3 |
| 6 | AD-031 三路径继承 | **正确**（另一路径无关；但 dueTime 未继承） | P3 |
| 7 | 提醒预览同源（S10-8） | **正确**（判据同源；状态链复制一份） | P4 |
| 8 | 存储纪律（mutate 队列内写回 / alerts 深拷贝） | **正确**（无死锁；深拷贝有效） | — |
| 9 | expiry 撤位（B01-1）+ 未来日期校验（B01-3） | **基本正确**（2 个边界洞） | P3 |

---

## 1. 候选卡重放载荷剥除 —— **有问题（P2）**

### 1.1 剥除表把「数据字段」当「定位字段」清掉

`kCandidateTargetArgKeys = {id, keyword, name, title, date}`（`lib/agent/tool_executor.dart:49-55`）被
`originArgsOf`（`:58-61`）与聊天侧兜底清（`lib/chat/chat_controller.dart:1693-1698`）**双重**应用。
问题是这五个键里有三个在多个工具里是**写入载荷**，不是选择器：

| 工具 | 被剥字段 | 该字段的真实语义 | 重放后果 |
|---|---|---|---|
| `notes.update` | `title` | 新标题（`notes_tools.dart:519-523`；body 同 payload） | 只剩 `{id}` → 工具判「缺要改的内容」→ **失败卡** |
| `todo.update` | `title` | 新标题（`todo_tools.dart:623`） | 只剩 `{id}` → 无字段变更 → **OK 卡「已修改」**（假成功） |
| `ledger.update` | `date` | 新日期（`ledger_tools.dart:695-698`） | 改期请求丢失 → 其余字段照改 → **部分生效当全生效** |
| `weight.update` | `date` | 新日期（`weight_tools.dart:521-524`） | 同上 |
| `expiry.update` | `name` | 新名称（`expiry_tools.dart:575`） | 无字段变更 → **OK 卡「已修改」**（假成功） |

「假成功」链条已核实：`todo.update` 收尾无条件 `final saved = await services.todo.update(updated);`
后直接返回 OK 卡（`todo_tools.dart:798-810`），`ledger.update`（`ledger_tools.dart:794`）、
`weight.update`（`weight_tools.dart:608`）、`expiry.update`（`expiry_tools.dart:704`）同型，
**都不判「本次是否真的改了东西」**。

### 1.2 `expiry.update` 的 `name` 冲突是**两边互相抵消**

工具侧**故意**保留 `name`：`expiry_tools.dart:110-113` 明写「`name` 是数据字段（新名称）不是目标定位字段，
保留以便重放改名」，其私有剥除表只去 `id/keyword`（`:145-152`）。但控制器兜底清又把它删了
（`chat_controller.dart:1695`）→ **工具侧的设计被聊天侧一行 `remove('name')` 抹平**。
这是本批两处改动（S10-4 保留 / S10-5 剥除）各写一份口径造成的直接冲突。

### 1.3 上一版行为对照（为何算「新引入」）

基线 `3c2df2fa` 的候选「确定」一律派发 `$module.delete`（`git show 3c2df2fa:...chat_controller.dart`）
——错，但**从不假成功**。本批改为按原工具重放后，update 类开始产出「成功但没改」的卡，
比旧行为更危险（旧行为至少是显式错误动作、且删除有确认门）。

### 1.4 删除类**正确**落确认门（该项通过）

五个 delete 工具全部以 `ctx.confirmationId` 为唯一凭证（`expiry_tools.dart:817-819`、
`ledger_tools.dart:865-867`、`notes_tools.dart:602-603`、`weight_tools.dart:684-685`、
`habit_tools.dart:711-712`）。重放走 `_runTool` 的新 ctx（无 confirmationId）→ 返回
`confirmPending` → `_onToolResult` 追加确认卡（`chat_controller.dart:985-1002`）。
**没有直删路径**，该项符合要求。

### 1.5 建议
- 剥除表拆两张：**定位键** `{id, keyword}`（永远剥）与**少数工具的选择器键**（`name` 仅在
  habit.* / notes 检索类算选择器；`title` 在 notes.update / todo.update 算数据）。
  最小改法：由工具侧自己调 `originArgsOf` 并显式传「本工具的定位键集合」，聊天侧
  `candidateReplayOf` **不再做第二次剥除**（只回填 `id`）。
- 四个 update 工具补「无实际变更 → 如实说明没改」分支，堵住假成功的兜底面。
- 回归：`notes.update` / `todo.update` / `expiry.update` 经候选重放必须真改到字段
  （现有 `test/agent/candidate_origin_payload_test.dart:12-14` 把 notes.update 的失败
  **登记为已知口径**——方向错，应改判为待修缺陷）。

---

## 2. AD-032 五秒硬窗口 —— 命令层**正确**，但 **`todo.undo` 构成绕过（P2）**

### 2.1 命令层窗口判定正确

`TodoCommands.uncomplete`（`lib/agent/commands/todo_commands.dart:328-381`）：
- `doneAt` 用 L1 时间戳解析（`:348`），落库形态是 `toUtc().toIso8601String()`
  （`todo.dart:201-204`）→ `DateTime.tryParse` 可吃（含 6 位微秒），**精度无截断**；
- 判定 `ts <= 0 || atMs < ts || atMs - ts >= todoUndoMs`（`:351`）→ 缺/坏 `doneAt`、
  时钟回拨（负 elapsed）、恰 5 秒整 **一律拒绝**，与注释口径一致；
- `todoUndoMs = 5000`（`todo.dart:68`），UI 同阈值（`chat_page.dart:42,881,896`）→ 两边不漂。
- 只回退本条（走 `todoUncompleteTask`，`todo.dart:935-945`），不动下一期 ✔。

### 2.2 但 `todo.undo` 仍在工具面，且**无窗口、会删下一期**

- 注册面：`TodoUndoTool()` 在 `todo_tools.dart:119`；LLM 工具清单来自
  `registry.tools`（`agent_loop.dart:275`）→ **模型可直接调 `todo.undo`**。
- 语义：`todo_tools.dart:912-978` → `services.todo.undo` → `PersistedTodoRepository.undo`
  （`persisted_data.dart:1091-1119`）→ `todoUndoComplete(tasks, id, generatedId)`（`:1102`）
  → **删除已生成的下一期**（`todo.dart:916-923` 按 id 过滤掉）。
- 无任何时间校验（全文件无 `todoUndoMs` / `doneAt` 判据）。

结论：AD-032「5 秒内才可撤销，超窗拒绝且只回退本条」在**聊天工具面被完全绕过**，
且回退范围比 AD-032 允许的更大（连下一期一起删）。三处已知不一致：
`undoToolIdFor('todo')` 已指向 `todo.uncomplete`（`chat_controller.dart:1669-1675`），
DC 已改线（`dc_writes.dart:216-234`），**只剩工具注册面没退役**。
`dc_writes.dart:213-215` 自己记着「留待文档波定夺」——但代码先合入了，属实现早于裁定。

附带（低）：`todo_tools.dart:962` `await services.todo.undo(record.id);` **丢弃 bool 返回**，
失败（完成后已非 done、写盘失败等）仍返回「已撤销」OK 卡。

### 2.3 建议
从 `TodoTools.specs()` 摘掉 `TodoUndoTool`（或让它内部转调 `commands.uncomplete` 走同窗），
并保留 `todoUndoComplete` 只作 core_logic 金样本；同时补 `todo.undo` 不再出现在工具面的注册断言。

---

## 3. 记账 businessKey 纳入备注 —— **有问题（P2，去重回归）**

### 3.1 「同额两笔都落库」✔
`businessKey` 现含 `date/direction/cents/category/note`（`ledger_tools.dart:427-436`），
`isSameBusiness` 同样五项全等（`:445-461`）。同句同额不同分类/方向/备注 →
判据不命中 → 逐笔落库（AD-017 口径达成）。

### 3.2 「同一笔重试仍被去重」**只在参数完全相同时成立**（口径退化）

双写消解的真实场景是「LLM 失败 → 规则兜底先落库 → 用户重试、LLM 成功 → 命中标记不重复落库」
（`chat_controller.dart:866-880` 的 `_handleRuleMessage(degradedKind:)` + `retry` 共用同一消息 id，
`test/` 与 `tool_registry.dart:24-26` 都以此为前提）。关键事实：
**规则路径的 `ledger.add` 参数里没有 `note`**——`chat_rule_engine.dart:166-179` 的 args 只有
`amount/amountFen/category/categoryId/title/date/source/direction`。
于是同一句话两条路径得到的 note 分别是 `''` 与 `'午饭'`：

- 精确命中（`tool_executor.dart:167-172`，按 `businessKey`）→ **不命中**；
- 宽松判据（`:180-188`，走 `isSameBusiness`）→ **也不命中**（note 不等，`:456-459`）。

→ **同一笔账落两条**。修复前 businessKey 不含 note，此场景能去重；本批把它纳入后失效。
这不否定「同额两笔都要落库」的目标，而是说明**备注不能无条件进判据**——
规则路径根本不产出备注，两条路径必然分叉。

### 3.3 建议
`isSameBusiness` 与 `businessKey` 对 note 采用「**一方为空则不参与比较**」的弱比较
（`aNote.isEmpty || bNote.isEmpty || aNote == bNote`），既保住同额不同备注两笔，又保住跨路径去重；
补「规则句 + 同句 LLM 带备注 → 只落一笔」用例。

---

## 4. AD-030 待办总开关三处一致性 —— **正确**（另 2 条登记）

### 4.1 三处都在，且语义一致 ✔

| 面 | 位置 | 行为 |
|---|---|---|
| 门 0 | `publish_gate.dart:149-151`（`GateFacts.reminderSwitchOn` :140，`readTodoReminderSwitch` :61-64） | 关 → `drop(reminderSwitchOff)`，**优先于**门 1~8；不认领、不改账 |
| 补投守卫 | `recovery_reconciler.dart:446` | `if (!await _switchReader()) break;` → 不投、不改账，保持 `consumed+publishFailed` |
| 设置切换收敛 | `settings_controller.dart:247-287` | 关 → 逐条 `bridge.cancel`；开 → `syncTask(forceRearmBridge:true)` 逐条重建 |

- 补投分支是**唯一**不过发布门的投递面（仅 `recovery_reconciler.dart:476` 与
  `publish_gate.dart:382` 两处 `publisher.publish`，已 grep 全量）→ 守卫位置正确。
- **读失败默认开**（`publish_gate.dart:63` `?? true`，`:59-60` 明写理由）→ 安全方向正确。
- **`_republishAttempted` 不被守卫提前消耗** ✔：守卫在 `:446`，`add` 在 `:448`，
  顺序正确；`test/notify/todo_switch_gate_test.dart:232-247` 钉住「关 → 重开仍能补投一次」。

### 4.2 需补证（P2 潜在）：headless 侧读开关可能恒为「开」

`readTodoReminderSwitch` 依赖 `SharedPreferences`（`todo_alarm_bridge.dart:276-282`
`loadTodoSettingsPrefs`，失败 → null → `?? true`）。而 headless 引擎由
`TodoAlarmNative.startHeadless` 用裸 `FlutterEngine(appContext)` 创建
（`android/app/src/main/kotlin/com/cchelper/app/notify/TodoAlarmNative.kt`，全文未见
`GeneratedPluginRegistrant` / `registerWith`），只挂了自建 MethodChannel。
若该引擎不自动注册插件，则 **headless 里开关永远读成 true** → 关闭总开关后到点的 alarm
在后台仍会投递（前台门读得到关，后台读不到）。

这是**继承自既有**的 `loadTodoSettingsPrefs` 用法（DND 时段同一函数），但 AD-030 把
「用户显式关掉就不许再响」压在它上面 → 风险等级被抬高。**需真机验证一次**：关总开关 →
写一条待办（会让 `syncAll` 重排 alarm）→ 等点到点看是否弹。若确认，需给 headless 侧换
一条不依赖插件通道的读数路径（如经自建通道读 native SharedPreferences）。

### 4.3 残留（低）
- 关开关**不撤回已在通知栏的**子通知/组摘要：`reconcileVisible`（`todo_reminder_publisher.dart:584-632`）
  的摘账判据只有「任务不在 / 已完成 / 不在栏」，**不看开关**。与「关闭后不再推送」不冲突
  （不构成新投递），如实登记。
- 关开关后 `ReminderCommander.syncAll`（业务写触发）仍会重建 alarm（指挥器不读开关），
  到点由门丢弃 = 空跑；在产品语义上无害，但设置页文案「关闭后不再推送」与「仍在排程」并存，
  排障时易误判。

---

## 5. 补投 DND 分支仍会烧掉一次性重试额度 —— **有问题（P3）**

`recovery_reconciler.dart` 的 republish 分支顺序是：

```
:446  if (!await _switchReader()) break;        // 开关守卫：不烧额度（正确）
:448  _republishAttempted.add('$todoId|$revision');  // ← 先记
:449  canNotify() 失败 → break（已记）
:457  isWithinDndAt(...) → 排顺延 alarm 后 break（已记）  // ← 后判 DND
```

本批为 B04-2 新加的 DND 分支位于 `add` **之后** → **落窗一次即烧掉唯一重试额度**，
与同一分支里开关守卫的注释（`:443-445`「否则会把同周期唯一的投递重试额度烧掉」）自相矛盾。

影响面取决于 reconciler 实例寿命：
- headless / 扫描 / alarm 入口**每次新建**（`background_scan.dart:200`、
  `todo_alarm_bridge.dart:392`）→ 额度随之复位，顺延 alarm 到点还能补投（
  `test/notify/recovery_reconciler_test.dart:678-684` 的注释正是据此写的）；
- **前台引擎是长驻实例**（`reminder_engine.dart:191` 在 `installReminderEngine` 里建一次，
  `_onResumed`（`:101-106`）一直复用）→ 若一次 resume 落在 DND 内，之后同一进程内
  `republishAlreadyAttempted` 永真 → 该周期**不再补投**，直到进程重启或超窗标 skipped。

建议：把 `_republishAttempted.add` 移到 DND 判定与 `publish` 调用之后（只在「真的尝试投递」
时记），与开关守卫同一口径；补「长驻实例 + 先落窗后出窗 → 仍能补投」用例。

---

## 6. AD-031 三路径继承 —— **正确**（含旁路排查）

### 6.1 三处都用 `todoNormalizeReminder` 原样继承，null 保持 null ✔

| 路径 | 位置 | 判据 |
|---|---|---|
| 命令层 | `todo_commands.dart:287-293` | `list[idx]['reminder'] = todoNormalizeReminder(list[parentIdx]['reminder'])` |
| 仓储层 | `persisted_data.dart:1049-1063` | 同上（父不存在 → `null`，`:1060-1062`） |
| 通知旁路 | `todo_complete_action.dart:375-387` | 同上（注释明写三路径同源） |

`todoNormalizeReminder(null) == null`（`todo.dart:303-304`）→ 父 null 子 null ✔；
父显式 → 逐字段保形（mode/offset/customAt/sound/occurrence）✔。

### 6.2 第四条生成路径排查
- `todoCompleteTask` 的调用点共 **3** 处（`todo_commands.dart:268`、`persisted_data.dart:1036`、
  `todo_complete_action.dart:350`）→ 已全覆盖；
- `todoSpawnRepeatTask` 只在 `todoCompleteTask` 内部调用（`todo.dart:900`）→ 无第四处；
- `todoMigrateTaskToV2` 的其他调用点（`persisted_data.dart:1055`、`todo_commands.dart:286`、
  `todo_complete_action.dart:374`、`todo.dart:421,459`）都是**形状归一**，不产新任务；
- `InMemoryTodoRepository.complete` / `_nextOf`（`in_memory_data.dart:423-499`）**不继承**
  reminder，但该层只服务单测/过渡（生产 `chat_controller.dart:158` 走
  `buildPersistedToolServices`）→ 不构成生产遗漏；建议顺手补注释或让单测也继承，
  避免将来把内存层当基线。

### 6.3 相邻缺口（P3，AD-031 语义打折）
`todoSpawnRepeatTask`（`todo.dart:864-880`）用 `todoMakeTask` 重建，**未复制 `dueTime`**
（`todoMakeTask` 只吃 title/dueISO/repeat/note/source，`todo.dart:495-523`），
而三处补丁都**只补了 `reminder`**。后果：带截止时刻的重复任务，父代 `19:00 + offset 1h`
→ 基础点 18:00；子代 `dueTime=null` → 截止按 23:59 算、offset 1h → 基础点 22:59。
「原样继承的配置」算出**不同的提醒点**，与本批 AD-031 的意图（下一期沿用父代提醒安排）偏离。
建议同批把 `dueTime` 一并继承（或在 AD 里写明只继承配置、时刻另议）。

---

## 7. 提醒预览同源（S10-8）—— **正确**（P4 登记一处复制）

- `buildReminderPreview` **确实**只调一次 `planTodoReminder`（`reminder_preview.dart:190-195`），
  基础点/顺延目标/状态全部取自该 `plan`；不重写规则 ✔。
- 输入映射委托 `reminderTaskSpecOf`（`:384-395`），与门/指挥器/对账器同一份（`reminder_commander.dart:47-73`）✔。
- 运行期输入走 `buildTodoReminderSettings` + `readTodoReminderSwitch`（`:420-428`），与门同一读取路径 ✔。
- 关键不冲突验证：`liveWithinWindow` 判据（`:207-210`：`plan.state=='unplanned' &&
  ledger ∈ {scheduled,deferred} && plan.isPublishableAt`）与指挥器 B04-5 保护
  （`reminder_commander.dart:273-283`）**逐条同形**，预览不会抢先宣布「不补发」✔。
- `_deferredText` 对 `scheduled` 写「不落免打扰，无需顺延」（`:367-368`）：planner 在落窗时
  会返回 `deferred`（`reminder_planner.dart:481-500`），因此该文案只在真的不落窗时出现 ✔。
- **P4**：状态判定链（`:212-300`）是发布门优先级链的**第二份实现**（门见 `publish_gate.dart:144-217`）。
  当前两处一致，但将来改门的关口顺序不会自动同步预览 → 建议加一条「同一 task 的 preview.statusKind
  与 evaluatePublishGate 裁决同向」的表驱动断言（少数几组即可）。
- 唯一实质差异（可接受、非缺陷）：预览不判通知权限（`blockedPermission`），因此
  「系统已接受安排」可能出现在权限被拒时——门是投递面事实，预览是计划面事实，语义不同层。

---

## 8. 存储纪律 —— **正确**

### 8.1 mutate 队列内写回，无嵌套 submit 死锁
- `clearCompletedTodos`（`storage_service.dart:2316-2335`）整段在 `todoStore.mutate` 的 fn 内
  用**出队时权威读数**算 next，`removed` 经闭包带出；外层不再 loadState 后整包写回 ✔。
- `PersistedTodoRepository.clearCompleted`（`persisted_data.dart:1122-1146`）、`complete`
  （`:1028-1072`）、`undo`（`:1094-1108`）同型改造 ✔。
- 死锁排查：`mutate`（`storage_service.dart:431-486`）→ `queue.submit` → 临界段内调
  `loadState`（走 `rawStore`，不 submit）与 `write`（走 `rawStore.write`，不 submit）；
  fn 内三个仓储改造点也都不调 `mutate`/`commit` → **无队列内重排队**。
  另：`SerialWriteQueue.submit` 的逃生口按 Zone 判定（`queue.dart:105-135`），
  即便将来有嵌套也只放行**本任务**，不会插队。

### 8.2 alerts 深拷贝有效，且没有漏掉的写路径
- 预览趟改在 `_deepCopyDb(getDB())` 上跑（`alerts.dart:183`，实现 `:224-226` JSON 往返）；
  落盘趟在 `commitInternal` 内对真库重跑（`:186-192`）→ 置位/归档仍只发生在成功事务里 ✔。
- 深拷贝前提核实：库对象只含 `String/num/bool/List/Map`（写入口 `persisted_data.dart:282,455,1419`、
  `storage_service.dart:2280`、`migrate.dart` 全为字面量），无 `DateTime`/自定义对象 → JSON 往返无损 ✔。
- `alerted` 的全部写点：`alerts.dart:93`（已改走拷贝）、`alert_orchestrator.dart:768`
  `_setBucketBit`（本就走 `commitInternal` 快照事务，非预览）、`alert_bits.dart:35,78`
  （撤位，事务内）、`persisted_data.dart:650`（改期撤位，事务内）、`migrate.dart:135`（迁移）
  → **没有第三处「预览期写真库」的路径** ✔。
- **P4**：每次扫描多一次整库 JSON 编解码（items 多时有可感知 CPU），属可接受的正确性代价，
  如后续有性能反馈可换成结构化深拷贝。

---

## 9. expiry 撤位（B01-1）与未来日期校验（B01-3）—— **基本正确**（2 个边界洞）

### 9.1 撤位覆盖两条 update 路径 ✔
- 仓储层 `PersistedExpiryRepository.update`：`dateBefore` 在**覆盖字段之前**用**旧记录**算
  （`persisted_data.dart:621`），`dateAfter` 用新记录算（`:648`），变化即
  `item.remove('alerted'/'ackAt'/'handledAt')`（`:649-653`）→ 覆盖对话工具与 DC 表单两条入口 ✔。
- 工具层 `expiry.update` 另在 record 上清 ack/handled 并出披露（`expiry_tools.dart:698-707`）✔
  （两处幂等，重叠无害）。
- 判据要求「两边都非 null」（`:649` / `:701`）：编辑成「日期无效」不撤位，与注释口径一致 ✔。

### 9.2 边界洞 1（P3）：`null → 新日期` 不撤位
顺序操作可复现：物品有到期日 → 提醒已置 `alerted` → 用户清空三组（dateAfter=null，不撤位，
`alerted` 残留）→ 再填新到期日（dateBefore=null，**仍不撤位**）→ 新日期被旧 `alerted` 位吞掉。
建议：撤位判据改为「`dateAfter != null && dateBefore != dateAfter`」（含 from-null），
或清空组时一并撤位。

### 9.3 边界洞 2（P3）：半组校验会挡住存量半组物品的**改名**
B01-3 在**合并结果**上判半组（`expiry_tools.dart:687-692`），而非「本次是否制造了半组」。
存量若存在半组（历史导入 / 旧版本绕过 `add` 的成对校验），则任何 `expiry.update`
（哪怕只改名）都会被强制追问「保质期是多久？」而**无法只改名**。
建议：只在「本次 patch 触及该组字段」时才判半组，或对存量半组放行并给「补齐」提示。

### 9.4 未来日期校验不误伤「今天」✔
`isDateAfterToday` = `iso.compareTo(today) > 0`（`expiry_guard.dart:45-47`）→ 同日 = 0，放行 ✔。
`expiry.add` 校验 production/open（`expiry_tools.dart:351-356`）、`update` 校验 production
（`:649-658`）；表单侧同口径（`module_form_page.dart:659-678`）✔。`directExpiryDate` 不校验未来——正确
（到期日本来就在未来）。

---

## 10. 复现要点（给修复方）

1. `notes.update`：造两条同名笔记 → `notes.update {keyword, title:'新'}` → 候选卡「确定」
   → 期望真改名，实际「缺要改的内容」失败（`chat_controller.dart:1695` + `notes_tools.dart:519-523`）。
2. `expiry.update` 假成功：同名前缀两件物品 → `expiry.update {keyword, name:'新名'}` → 候选「确定」
   → 返回「已修改」但名称未变（`chat_controller.dart:1695` 抹掉 `expiry_tools.dart:145-152` 的保留）。
3. `todo.undo` 绕过窗口：完成一条重复任务 → 等 10 秒 → 调 `todo.undo {id}` → 成功回退**且下一期消失**
   （`todo_tools.dart:119,912` + `persisted_data.dart:1102`）。
4. 记账重复：断网发「记一笔午餐 35」→ 规则路径落库（无 note）→ 恢复网络点重试、LLM 带 note 成功
   → 两条记录（`ledger_tools.dart:427-436,445-461` vs `chat_rule_engine.dart:166-179`）。
5. 补投额度：前台长驻 reconciler 在 DND 窗内 resume 一次 → 出窗后 resume → 不再补投
   （`recovery_reconciler.dart:448` 早于 `:457`）。

---

## 11. 结论

- **正确的修复**（无需回退）：AD-030 门 0/补投/设置三面 + 读失败默认开 + 额度不被守卫消耗；
  AD-031 三条生产路径 + 无第四路径；AD-032 命令层窗口与 UI 同阈；存储纪律（队列内写回无死锁、
  alerts 深拷贝有效）；提醒预览真同源；expiry 撤位两条 update 全盖。
- **需修**：候选卡剥除表（P2）、`todo.undo` 退役或改窗（P2）、记账 note 判据弱比较（P2）、
  补投 DND 分支额度顺序（P3）、expiry 两个边界（P3）。
- **需补证**：AD-030 headless 侧开关读数（真机；潜在 P2）。
