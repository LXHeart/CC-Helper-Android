# 批 10 修复 · 安全定向审查（席位 fused-android-review-security）

- 审查对象：commit `1cea69d9`（批 10 修复 72 条）中**新增/改动的安全面**。
- 基线对照：`72048c6d`（批 9 落盘）；决定依据 AD-014 / AD-024 / AD-030~032。
- 方法：只读源码 + xml + 交叉 grep（未运行 flutter/dart/gradle；未参与本批修复）。
- 结论分级：**安全** / **有风险**（当前实现与口径不符，需修） / **需补证**（判据不足或依赖未验证面）。

---

## 0. 总览

| # | 审查项 | 结论 | 严重度 |
|---|---|---|---|
| 1 | OutboundGuard 收窄（C01-1）是否漏笔记正文 | **有风险**（已存标题/首行经写类回填出网） | P2 |
| 2 | 笔记出网门（AD-024）可绕过性 / 首次说明 | **部分有风险**（检索路径完好；写类路径旁通；说明真弹出） | P2（与 #1 同源） |
| 3 | 隐私披露「不自动上传/不做云同步」（B07-3） | **有风险**（与 allowBackup 实况矛盾，本批扩面后更明显） | P2 |
| 4 | 备份排除 `.tmp`（C06-3）覆盖完整性 | **有风险**（旧名密钥 tmp 未排除） | P3 |
| 5 | 清空全部保留偏好（C06-2/AD-014） | **安全**（另附 2 条残留登记） | — |
| 6 | widget 投影 / 深链越权（S10-7） | **安全**（另附 1 条低危建议） | — |
| 7 | AD-030 总开关关闭后的抑制完整性 | **安全**（投递面完整）；**有风险**（排程面仍重排） | P3 |

---

## 1. OutboundGuard 收窄（C01-1）—— **有风险（P2）**

### 收窄本身
- `cc_helper_app/lib/agent/outbound_guard.dart:111-116` 构造默认集改为 `{kCountOnlyQueryToolName}`（= `notes.query`），断言①`_checkToolBackfillWhitelist`（`:166-186`）判据由 `name.startsWith('notes.')` 变为 `countOnlyToolNames.contains(name)`（`:170`）。
- 生产注册面确认：`notes_tools.dart` 五个工具中只有 `notes.query` 标 `kOutboundPolicyCountOnly`（`:433,:465,:494`），写类四个标 `kOutboundPolicyFull`（`:273,:355,:511,:584`）。**收窄与注册面一致，C01-1 的死锁确实修掉了**（`test/agent/outbound_guard_test.dart:190-228` 有集成回归）。

### 但收窄**开了口子**：写类回填携带**已存笔记内容**
断言①不再约束写类，而写类回填是 `encodeToolResult` 的**全量 payload**（`lib/agent/agent_loop.dart:213-259`），其中：

1. **结果卡 summary / fields 带派生标题**：`notes.append` 成功卡 summary `'已补写笔记 · ${updated.displayTitle}'`、`notes.update` 同型、`notes.delete` `'已删除笔记 · ${note.displayTitle}'`（`notes_tools.dart:404,555,633`）；`displayTitle` 在标题为空时 = **正文首行**（`notes_tools.dart:222-223` + `notesFirstLineOf:233-238`）。
2. **候选卡整排带标题 + 正文首行**：`notes.append/update/delete` 多命中时 `CardRow(title: note.displayTitle, tag: note.firstLine)`（`notes_tools.dart:142-153`），而 `CandidatesFollowUp` 会被序列化进回填（`agent_loop.dart:246-259`）→ **一次请求可带走多条已存笔记的标题与正文首行**。
3. 上述内容发生在**未授权轮**：`notesAuthorized=false`（意图门 `notes_intent.dart:59-95` 只认「根据笔记回答/总结/笔记里记了…」），断言②③不触发（`outbound_guard.dart:189-212`），断言①被收窄放行。
4. 单测**把这个行为钉成了预期**：`test/agent/outbound_guard_test.dart:129-144`「notes 写类回填夹带 rows 等富字段 → 照常放行」。

### 影响
- 设计口径明文否定了这一点：`docs/android/architecture/batch9-engineering-design.md:381`「记/存/改/删笔记 → 工具回填**不含已存标题/正文**」；同理 §6.2「卡片 summary/fields/rows 是本机 UI，不进回填」。AD-024 的「普通检索尽量本地完成 / 仅明确请求才出网」在写类路径上被绕过。
- 攻击面性质：用户说「给体检那条补一句…」「删掉充电器那条」时，**模型本可以用参数定位**，无需回带标题；当前实现把已存笔记的首行发给服务商，且**首次出网说明不会弹**（说明只在 `notesAuthorized && matchSet.items.isNotEmpty` 分支，`chat_controller.dart:664-688`）。NOTE-AC-12 的 `notesDerived` 裁剪也盖不到这条（它不是 assistant 回复）。

### 建议
- 写类 `ToolResult` 的 `summary` 不拼 `displayTitle`（改恒定文案 + `data` 只带 `{module,id}`）；`notes.*` 候选卡的 `title/tag` 不参与回填——在 `encodeToolResult` 加「notes 写类 → 候选卡只回 `{id}` 计数」的最小化分支，比收窄守卫更贴近 §6.2（回填白名单应约束**内容来源**，不是**工具 id 前缀**）。
- 若保留现方案的放行，至少把候选卡的 `tag: firstLine` 从回填剔除（它是正文原文，非派生 UI 文案）。
- 回归用例：`notes.append` 多候选轮 + 未授权，抓取层断言请求体不含已存标题/首行（现有 `test/chat/notes_sentinel_test.dart` 哨兵可直接复用）。

### 附：守卫集与注册面的耦合（需补证，P3）
`outboundGuardProvider` 用无参构造（`lib/chat/chat_controller.dart:191`），countOnly 集是**硬编码字面量**，不从注册表推导。将来新增 countOnly 工具但忘了改守卫 → 静默不约束（注册表侧单测 `test/agent/tool_registry_test.dart:194-205` 不会发现）。建议 provider 按 `registry.tools.where(policy==countOnly)` 生成集合并加一致性断言。

---

## 2. 笔记出网门（AD-024）—— **检索路径安全；说明真弹出；写类路径见 §1**

- 意图门 `lib/agent/notes_intent.dart:59-95`：两条保守白名单正则，`denied` 为默认；「根据笔记找一下」这类检索动词不在生成类动词集（`:53-54`）→ 不授权。**普通检索无法绕过**（`notes.query` 恒 `countOnly`，`:494`）。
- 首次说明**确实弹出并阻塞**：`chat_controller.dart:664-688` → `_requestNotesEgressConsent`（`:736-768`）追加说明卡并 `await completer.future`；允许/拒绝接在 `:1064-1071`，`chat_page.dart:697` 把非 view/candidates 动作统一交控制器。同端点不重复（`notes_egress_prefs.dart:51-62`）；在途说明重复请求 → 保守 `deny`（`:741-744`），放弃消息 → `superseded` 终止组装（`:672-675`）。
- 说明身份不含密钥（`notes_egress.dart:47-59` 用 FNV 指纹）——与「不以 API key 明文作身份」一致。
- **旁路**：写类回填（§1）在**不触发说明**的情况下把已存标题/首行送出。这是本项唯一的绕过点。
- 缓存残留（低）：`_notesAuthorizedTurns`（`chat_controller.dart:347`）只增不减，长会话内存缓慢增长；无安全后果。

---

## 3. 隐私披露「不自动上传 / 不做云同步」（B07-3 改动）—— **有风险（P2）**

- 设置页「本机数据声明」写死：`'物品、记账、待办、体重、笔记、习惯等业务数据只存在这台设备上，不自动上传、不做云同步。'`（`lib/settings/settings_page.dart:1404-1413`；本批 B07-3 把六类点全了，但后半句承袭旧口径）。
- 实际：`AndroidManifest.xml:44-46` `allowBackup="true"` + `fullBackupContent` / `dataExtractionRules`；排除清单**只排密钥**，`main` / `todo` / `notes` / `habits` / `chat` 六类业务键（含**全部笔记正文**与**全部对话原文**）均在系统云备份与设备迁移范围内。设计侧是有意不排除（`docs/android/architecture/batch9-engineering-design.md:160`「笔记/习惯键不排除」；`development-plan.md:76` 只排密钥），但**页面文案与之相反**。
- 影响：OV-3 / OV-6 意义上的不实披露；用户会认为数据永不上云，而系统备份默认开启。AD-020 亦把「备份连带扩展须在整稿明确」列为未闭口项。
- 建议（只登记 + 建议，不在本席处置）：文案改「应用自身不上传、不做云同步；系统备份是否包含这些数据取决于你的系统备份设置」；或在系统备份里也排除 notes/habits/chat（属 AD 级裁定，需用户决定）。

---

## 4. 备份排除规则（C06-3）—— **有风险（P3）**

### 已覆盖
- `android/app/src/main/res/xml/backup_rules.xml:37-46`：① 当前密钥 ② 旧名密钥 ③ clear_undo journal ④ 密钥 `.tmp` ⑤ journal `.tmp`。
- `data_extraction_rules.xml:37-45`（cloud-backup）与 `:51-58`（device-transfer）同口径五条齐全。
- 敏感键全集核对（`lib/storage/envelope.dart:270-324`）：main / todo / chat / **aiKey** / **aiKeyLegacy** / prefsShadow / corrupted / **clearUndo** / notes / habits——含明文的只有 aiKey、aiKeyLegacy、clearUndo 三名，正文已全覆盖。

### 缺口：旧名密钥的 `.tmp` 未排除
- `FileRawStore.write` 的临时名是 `<key>.json.tmp`（`lib/storage/file_raw_store.dart:81`）。规则里补了 `shelf-life-manager-v1_aikey.json.tmp` 与 `shelf-life-manager-v1_clear_undo.json.tmp`，**漏了 `shelf-life-manager-v1_ai_key.json.tmp`**。
- 可达性：现今无代码写旧名键（`_migrateLegacyAiKey` 只读旧名、写新名，`storage_service.dart:1159-1181`），但**批 3~6 期间**若在写旧名密钥时崩在 rename 前，升级设备上就留着 `*_ai_key.json.tmp` 明文残留——正是 C06-3 要堵的那一类，且与 ② 的「升级设备残留」双保险逻辑同源（规则注释 :19-27 自己承认旧名文件可能仍在）。
- 影响：该文件随云备份 / 设备迁移被带走 = 明文 AI key 外泄（AF-3 / OV-7 破）。概率低（需老版本崩溃残留 + 未跑迁移）。
- 建议：两文件补第 6 条 `<exclude domain="root" path="app_flutter/shelf-life-manager-v1_ai_key.json.tmp" />`（cloud-backup 与 device-transfer 各一份，共 3 处）；并加「敏感名清单 ⊆ xml 排除清单」的守卫测试（现只有 `test/storage/file_raw_store_tmp_test.dart` 的行为测试，无 xml 覆盖断言）。
- 另：tmp 清理（`file_raw_store.dart:91,110-125`）只覆盖**本类写路径**；`todo_complete_action.dart:124-130` 的完成 journal 自带 `.tmp`（文件名 `todo_complete_journal.json.tmp`，不含 AiKey，**非敏感**），不需要进排除清单——已核对无遗漏。

---

## 5. 清空全部保留偏好（C06-2 / AD-014）—— **安全**

- `_finishCleared`（`lib/storage/storage_service.dart:2061-2117`）保留：threshold / notify / dnd / analytics / continuousMode / deviceId / categories / **weightSettings**（`:2086`）；清掉 items / weights / ledgerEntries，并把**临时态**复位（`lastCategory=null`、`lastShelfByCat={}`、`everAdded=0`、`favHintOff=false`，`:2070-2072,:2092-2094`）。与 AD-014「清数据不清偏好」一致，且**没有意外保留业务数据**（体重记录照清、临时态照清）。
- `fresh` 分支（`:1346-1352`）与 `_finishCleared` 口径对齐（都从影子读回 `weightSettings`）→ 清空后冷启动不再回落公斤，修法成立。
- 导入/导出面：`coreExportPayload`（`lib/core_logic/core/core.dart:1248-1266`）11 键**不含** `prefsShadow`；`exportBackup`（`storage_service.dart:2220-2250`）只拼 todo/notes/habits → `_writePrefs` 新增 `weightSettings`（`:1483-1503`）**不会**泄露到应用内导出。系统备份面见 §3 披露问题（weightSettings 非机密）。
- 残留登记（P3，均非本批引入）：
  1. 两次 `_writePrefs` 都失败 → 冷启动回落默认（已登记 P3，注释 `:2106-2116` 自述）。
  2. **`shared_preferences` 全表不被清空全部触碰**：`cc_helper.notes_egress_explained`（`settings_store.dart:90`）保留 → 用户清空全部（含密钥与全部笔记）后，同端点（provider|baseUrl|model 指纹，与 key 无关）**不会再弹首次出网说明**。建议清空全部时一并重置该键（或清空确认文案点名「出网说明记录」）；`todo_notify_children` / `pending_alerts` / `scheduled_alerts` 同理残留 todoId+标题，靠 `clearAll→changeSignal(all)→reconcileVisible` 收敛（`reminder_engine.dart:96-99`、`todo_reminder_publisher.dart:584-626`），可接受。

---

## 6. widget 投影 / 深链（S10-7 改动）—— **安全**

- `CcWidgetProvider.onDisabled`（`android/.../widget/CcWidgetProvider.kt:84-106`）：只查 `CcWidgetProviders.all` 六个自有 provider 的 `getAppWidgetIds`，全空才 `invalidate`，否则只 `updateAllWidgets`。**无跨应用读取、无外部 Intent 解析**。
- 深链（`:338-354`）：`Intent(context, MainActivity::class.java)` 显式组件 + `FLAG_IMMUTABLE`；`data` uri 由 `targetKey`（子类常量）与 `rowId`（取自自有投影 JSON）拼成，**无用户可控字符串** → 无路径穿越（投影文件路径另为固定常量 `WidgetProjectionNative.kt:51,75-77`）。
- `MainActivity` 侧（`MainActivity.kt:248-294`）：`stashWidgetTargetFromIntent` / `consumeWidgetTargetFromIntent` 都只从**本 Activity 的 intent** 取 `cc_helper_widget_target`，取完 `removeExtra` → 幂等，**不读其他 app 的 extra**。
- 低危建议（P3，非本批引入）：`MainActivity` 是 `exported="true"`（`AndroidManifest.xml:50`，LAUNCHER 必需）且两条路径都**无条件**接受该 extra（未校验 `action == ACTION_WIDGET_OPEN`）。第三方 app 可构造 intent 把 `cc_helper_widget_target` 注入 → 只能触发**深链跳转**（模块列表/详情，未知 id 走详情页错误态），**读不到也改不了数据**。建议取值前加 `intent?.action == CcWidgetProvider.ACTION_WIDGET_OPEN` 判定即闭环。
- 投影内容白名单核对：`_computeNotes`（`lib/widgets/widget_projection_compute.dart:285-325`）只投影 `deriveProjectionTitle`（≤40 码元，`widget_projection.dart:663-676`）+ id + updatedAt，**正文不进投影**；页面披露「小组件内容只在本机生成，不含模型密钥与笔记正文」（`settings_page.dart:1384-1394`）与实现一致。

---

## 7. AD-030 总开关关闭时的抑制完整性

### 投递面 —— **安全**
- 全仓只有两个 `publisher.publish(` 调用点：
  - 门 8 `publish_gate.dart:382`（其前必有门 0 `:149-151` 拦截，`reminderSwitchOn` 由 `_switchReader()` 现取 `:277`）；
  - 对账补投 `recovery_reconciler.dart:476`，其前有显式开关守卫 `:446`（`if (!await _switchReader()) break;`）且**在记账重试位之前**（`:448` 才登记 `_republishAttempted`）——注释口径「不烧掉唯一补投额度」实现正确。
- `latePublish` 走门（`:427-437` → `_gate.handleCallback`），已被门 0 覆盖；`todo_complete_action.dart` 只做 `retireChild`（撤通知），无发布入口。
- 无测试/调试直发入口（全仓无 `sendTest`/`publishNow` 之类）。
- 结论：**关闭后无投递绕过**（drop 分支不写账、不认领，`_apply` `:292-295`），「候下次开启」成立。

### 排程面 —— **有风险（P3，行为非泄漏）**
- 对账 `rearm`/`defer` 分支（`recovery_reconciler.dart:393-401`）**不查总开关**即 `commander.syncTask(..., forceRearmBridge: true)`，而 `ReminderCommander.syncTask` 自身也无开关判定（`reminder_commander.dart` 全文件仅 `switch(plan.state)`，无 prefs 读取）。
- 后果链：用户关闭开关 → `settings_controller._convergeTodoAlarms(false)` 撤掉全部 alarm（`settings_controller.dart:268-287`）→ 但下一次 boot / TIME_SET / 回前台对账会把 alarm **重新排上** → 到点触发 → 门 0 丢弃、不改账（**不推通知**）→ headless 引擎白起一次（9 秒守卫内退出）。
- 影响：无通知泄漏、无账污染；但「关了还一直排闹钟 / 唤醒设备」与设置文案「关闭后不再推送待办提醒」的用户预期有落差，且违背 `publish_gate.dart:148` 注释「重新开启后按当前计划重新排程」（隐含关闭期间不该有排程）。
- 建议：`ReminderCommander.syncTask` 头部加开关短路（关 → `bridge.cancel` + 返回 `disabled`），或对账 `rearm/defer` 分支前置开关判定；补「关开关 → 重启对账 → 无 alarm 排程」用例。

---

## 附：本批相邻安全面复核（结论：安全）

| 面 | 证据 | 结论 |
|---|---|---|
| 守卫缓存重试复用 | `outbound_guard.dart:129-157`、`serial_send_queue.dart:288-308` | 违规请求不进缓存、重试重新判定；缓存容量有界 |
| 异常文案不夹带内容 | `outbound_guard.dart:78-96`、`kOutboundBlockedNotice:1747-1748` | 固定短语白名单，无笔记内容 |
| 密钥字段不进偏好库 | `settings_store.dart` 全表 grep 无 key 键；`_writePrefs` 只写非机密字段 | 安全 |
| 清空 journal 明文 | `storage_service.dart:1723,1940-1955` | 已在两份 xml 排除（含 tmp 主路径） |
| 确认门绕过（D-B8-04） | `tool_executor.dart:60-70`、`confirmations.dart:78-84` | 同工具同参数才绑定确认单，未放松 |
| 候选重放来源校验 | `chat_controller.dart:1077-1104` | 无 `originToolId` 的旧形态不代删，不猜 |
