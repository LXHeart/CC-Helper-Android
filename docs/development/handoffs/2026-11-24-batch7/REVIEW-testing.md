# REVIEW-testing · 批 7 测试有效性独立审查（备份导出+清空+数据收口）

> 审查席：独立测试有效性审查员（承载安卓团「疑得深」审查席同版指令）· 2026-11-24。
> 对象：批 7 工作树未提交改动（DELIVERY-data.md §二.9 的 7 新 1 改测试 + 关联实现）。
> 方法：**只读审查 + 定向复跑 + 变异抽验**（备份-改写-还原，仓库 0 残留；不 commit）。
> 基线核验：8 个批 7 测试文件复跑 **67 例全绿**；既有 `storage_golden_test.dart` 绿；
> `storage_service.dart` 变异还原后 sha256 与交付态逐字一致（`d6a96fb0…`）。

---

## 一、结论摘要

**总评：测试主体有效，准予进入设备走查；有 3 项 P2 须在收口前处理（两项是台账/契约登记不实，一项是真实覆盖缺口），6 项 P3 登记。**

| 维度 | 判定 |
| --- | --- |
| 54 例断言质量 | ✅ 扎实（结果+gate+failures 记名+盘面四件套普遍齐备；仅 J3/J5 未断言盘面，但 status 断言已封住同类变异） |
| 启动恢复覆盖 | ✅ 有（J6×2 + S7，断言到 `lastRecovery`「消费 journal 不报成功」语义） |
| R2 口径变更 | ✅ 合理（与 JS `finishRestored`→`runtime.open()` 逐字对齐，理由登记充分） |
| 变异台账 11 条 | ⚠️ 抽验 4 条全真红（MUT-1/3/4/5），但台账**缺** decode 守卫等整组分支（P2-2/P3-1） |
| golden 对齐 | ⚠️ 期望值**本席复跑证实逐字无漂移**（S1~S6 6/6 MATCH），但探针不落仓库 + 「Dart 路由已就位」对共享管线**不成立**（P2-1/P3-2） |
| TEST-PLAN 可行性 | ⚠️ TC-101/TC-103 可行；TC-208 构造依据缺路径映射与 root 属主陷阱（P3-4） |
| 断言盲区 | ⚠️ 三通道失败降级仅剪贴板有渲染级断言；chat 清空失败分支无用例（P3-3）；AUX-AC-14 反向断言有 widget 级用例 ✅ |

---

## 二、发现清单

### P2-1 R5 登记不实：「Dart 侧路由已就位」对共享 golden 管线不成立

**证据**
- DELIVERY §四/§七 R5：「Dart 侧路由与期望值**已就位**（…现在就能跑、现在就能红）」。
- 实际：`test/l1_golden/storage_runner.dart:335-371` 的 `clearAll` 路由**只认两个场景开关**：
  `m['disk'] == 'seededWithExtras'`（补 aiKey/todo）与 `m['failMainRemove'] == true`（主键删失败）。
  S3（todo 删失败）/S4（journal 写失败）/S5（删 journal 失败）/S6（prior journal）所需的
  failRemove(任意键)、failWrite(undo)、priorJournal 等开关**都不存在**；未知 input 键被静默忽略
  → 向量补进 fixture 后 runner 会**跑成普通清空** → 与 Node 期望不符 → 共享 golden 变红。
- Node 侧同样未扩：`tools/node_golden/cases/storage_cases.mjs` 的 clearAll 只有 normal(#13) 与
  failMainRemove(#14) 两块，S1~S6 的 case 构造代码不存在。
- 「已就位」的只是**独立的** `storage_journal_baseline_test.dart`（手写期望值、不消费 fixture）。

**后果**：tools 席若按 R5 字面只补 fixture/向量，共享 golden 会红或被迫反向扩 runner——交接承诺与实际工作量不符（两侧工具链都要扩）。

**建议**：R5 改写为「待共享侧扩三件：cases 生成器 S1~S7 向量 + fixture 落盘 + storage_runner.dart clearAll 路由场景开关（failTodoRemove/failJournalWrite/failJournalRemove/priorJournal）」。

### P2-2 `decodeClearJournal` 守卫分支零有效覆盖（无测试、无变异、台账无条目）

**证据**
- 守卫共 6 类拒绝分支（`storage_service.dart:1055-1071`）：version / kind / operationId /
  createdAt / entries 长度 / 逐槽 slot+present 与 value 存在性一致 + 往返一致。
- 现有「非法 journal」用例只有 J6 第二例，喂的是 `'{ 这不是合法 journal'`——在 JSON.parse 步
  即返回 null，**上述守卫一行都没执行到**；baseline S6/S7 喂的都是合法 journal。
- **本席抽验（变异探针，台账外）**：把 entries 长度守卫摘掉（`length != clearSlots.length` →
  `isEmpty`，循环加界防越界）→ 8 个测试文件 **67 例仍全绿**。即：一条只有 3 条 entries 或
  `present:true` 无 `value` 的 journal 会被接受并按半份快照还原——正是 :1046 注释明令禁止的
  行为——而没有任何测试会红。
- DISPATCH §五.3 要求「journal 协议**每失败分支**…逐个变异红」：该组分支未满足。

**建议**：补 decode 拒绝矩阵用例（至少：entries 少一槽 / 槽位乱序 / present:true 缺 value /
present:false 带 value / version=2 / operationId 空）+ 对应变异各红一条，补进台账。

### P2-3 冻结契约 C-1 文档键名漂移未回写

**证据**
- `docs/android/architecture/development-plan.md:190`（C-1，冻结契约）仍写
  `shelf-life-manager-v1_ai_key`（带下划线）。
- 批 7 已把实现改为 JS 权威值 `shelf-life-manager-v1_aikey`（`envelope.dart:283`；
  与 `miniprogram/utils/ai.js:76` `KEY_STORAGE` 逐字一致；DELIVERY §2.1/R3 登记）。
- dev-plan:24 纪律「契约冻结…变更须版本化并通知消费者」——本次键名修正**实质改变了契约文档
 记载的存储键名**，未回写 C-1。

**后果**：后续席位按 C-1 文档「修回」带下划线键名 → 密钥清除（AUX-AC-06 第 5 槽）/密钥读写
再次错位，且现有测试会红但文档与代码互相矛盾。

**建议**：收口前把 C-1:190 的键名改为 `aikey` 并加一行变更注记（或版本化登记）。

### P3-1 变异台账覆盖缺口（P2-2 之外）

以下分支**无测试也无变异**（`storage_service.dart` 行号）：
| 分支 | 行号 | 说明 |
| --- | --- | --- |
| 入口 journal 读 ioError → `journalReadFailed` | :921-925 | 无用例 |
| 快照读 ioError → `snapshotReadFailed` | :935-944 | 无用例（S2~S5 都不注入读失败） |
| `written=false` 但读回 OK → 按 journal 回滚 | :994-997 | J2 只打「读回 ABSENT」路径，此 JS 同款分支无用例 |
| `_recoverNow` 的 commit 逐槽核实 → `clearUnconfirmed`/`_finishCleared` | :1178-1187 | J5 只断言 pending 结果，**不验证后续恢复语义**；`clearUnconfirmed`（槽位还在→不可确认）无用例 |
| `_unresolved=='rollback'` → `_finishRestored` | :1189-1191 | 无用例 |
| `_finishRestored` 重读失败 → `restoreReadFailed` | :1222-1225 | 无用例 |
| 公开手动恢复口 `recoverPendingClear()` | :1206-1212 | **全仓库无用例调用**（J 系全走 load() 启动恢复） |
| `noPendingClear` | :1194-1199 | 现有调用图下实际不可达（JS 对齐保留，可注明） |

### P3-2 golden 期望值「逐字抄写」当前零漂移（本席复跑证实），但复现通道不可持续

**证据**
- 本席以仓库内权威 `miniprogram/utils/storage.js` + `storage_cases.mjs` 同款 wx 桩复跑
  S1~S6：**6/6 与 baseline 测试抄写的期望值逐字一致**（含 `failures` 记名与 `remainingKeys`
  逐键）。抄写漂移=0，DELIVERY §四 的对齐表**属实**。
- 但：(a) 探针脚本只在 /tmp（易失）；(b) /tmp 遗留探针 `probe.mjs`（本席发现，未改动）的
  SRC 指向**仓库外** `/Users/LXH/claude/CC Helper/miniprogram/`（小程序原项目）。本席 diff
  证实两份 `storage.js`/`ai.js`/`todo-store.js`/`storage-runtime.js`/`weight-handoff.js`
  **逐字节一致**，今日等价；但跨仓库指针在原项目漂移即分叉，且「权威原文」应以仓库内拷贝
  为单一出处；(c) S7 在 JS 侧无对应向量（触发时机 Android 特有，已如实登记 ✅）。
- 共享 fixture 未扩的烂尾风险见 P2-1：单补 fixture 会红，须两侧同步扩。

**建议**：探针脚本落 `tools/node_golden/`（与 P2-1 的 cases/runner 扩展同批收口）；一切新
探针一律指向仓库内拷贝。

### P3-3 三通道失败降级与 chat 清空失败的渲染级断言缺口

- `data_group_export_test.dart` S3 只打剪贴板失败（`Clipboard.setData` 抛异常）→ 断言
  「无成功文案 + 『没能复制到剪贴板』在屏」。share/file 两通道的失败**只有 exporter 级**
  断言（E4），`settings_page.dart:994-1003` 的 `_exportFailNote` 后两条文案与 :886-893 的
  ok→文案映射**无 widget 级护栏**（若 share/file 分支文案或映射写反，无一用例红）。
- chat 清空失败分支（`chat_page.dart:382-384` `_showChatError` SnackBar）无用例——C6 只测
  `clear()==true` 路径；「清空失败→错误提示+历史原样保留」无渲染级验证。
- OV-2 在这两处目前靠代码评审而非测试锚定。建议各补 1 条 widget 用例（通道 stub 返回
  false/抛异常 → 断言失败文案在屏、成功文案不在）。

### P3-4 TC-208（journal 预置）可行，但计划缺两个关键构造细节

- 路径已定：`FileRawStore.fileFor(key)=<docs>/<键名>.json`（`file_raw_store.dart:36`；C-1
  :190 有 `<documents>/<键名>.json` 记载）。journal 文件=
  `<docs>/shelf-life-manager-v1_clear_undo.json`。但 TEST-PLAN:55 只引用「DELIVERY 的
  journal 落盘格式」，DELIVERY §2.2 只有 JSON 结构没有路径映射——**两处拼接才完整**，
  计划应直接写明路径。
- **release 构建陷阱**：TC-B7-002 装 release 构建 → `run-as` 不可用，须 `adb root` 直写。
  root 写入的文件属主/SELinux 上下文是 root（非 `u0_aXXX`/`app_data_file:s0:c512,…`）→
  应用进程读到 **ioError** → 启动恢复走 `journalReadFailed`/ioError 态而非自动还原 →
  TC-208 会被**误判 FAIL**。计划须补「push 后 chown+chcon（或 `ls -Z` 校验）」步骤。
- journal 合法形态五要素（version=1/kind/operationId 非空/createdAt 有限数/5 槽且
  present-value 存在性一致）DELIVERY §2.2 可推导；「删 main/prefs 槽位文件+journal 中
  main/prefs present:true 值=旧内容」构造路径成立。

### P3-5 `lastRecovery` 无消费面：「如实上报」只是测试可读字段

`lib/` 内 `lastRecovery` 零引用（仅测试断言）。设备走查无法读到该字段，TC-208 只能从数据
状态间接判定恢复发生。若 AC 语义要求「自动恢复须有如实反馈」（DISPATCH §二.B「自动恢复并
如实上报」），当前实现+测试都不覆盖 UI 面；若不要求，建议 DELIVERY 措辞降级为「内部留痕」。

### P3-6 AUX-AC-14 反向断言是精确串匹配（护栏强度观察）

C1 用例（`chat_clear_history_test.dart:132-153`）以 `find.text('清空对话历史') findsNothing`
+「数据」组在场哨兵实现 widget 级反向断言，**当前成立**（`settings_page.dart:785-842` 确无
该入口）。但若未来出现「清空对话」「清除聊天记录」等变体入口，断言不红。可考虑补
`find.textContaining('对话')` 在数据组的负向断言或注释登记此边界。

---

## 三、审查焦点逐项回答（核验记录）

**问 1（54 例断言质量）**：journal 各失败分支普遍同时断言「结果三元组 + failures 记名 +
gate 态 + 盘上状态」：J1（盘面全清+journal 删+readState+gate）、J2（failures=['journal']+
磁盘原样+journal 未落+gate 开）、J4（键名记名+主键/prefs/aiKey 还原+journal 删+gate）、
J8（盘面原样+journal 未落）为范式；J3/J5 未断言盘面，但 J3 的 status/gate.phase/canWrite
断言已使「读回不一致后继续删」类变异必红（MUT-1 抽验佐证）。failures 记名口径（删槽失败记
键名、快照读失败记槽位名）与 JS `restoreJournal(...,[target.key])` 一致并有注释锚
（storage_service.dart:1004-1006）。启动恢复：J6×2+S7 覆盖，断言到 `lastRecovery` 非空且
`ok=false`（消费 journal 不重复报成功）、主键还原、journal 消费、内存库条数。R2：旧断言
`recoveryRequired`→新「回滚成功 gate 重开」与 JS `finishRestored`→`runtime.open()`
（storage.js:689 ↔ storage_service.dart:1227）一致；改动同时补 `canWrite`+journal 已删
断言；既有 30 条金样本仍绿佐证无既有语义破坏。**判定：合理，登记充分。**

**问 2（变异台账）**：复跑抽验 4 条 + 台账外探针 1 条：
| 抽验 | 变异 | 结果 |
| --- | --- | --- |
| MUT-1 | 读回内容比对摘除（只判 present） | 🔴 J3 红（台账登记相符） |
| MUT-3 | 回滚不还原已删槽位 | 🔴 7 例红：S3/S5/S6/S7+J 侧（台账登记 S3/S5/S6/S7+J4 相符） |
| MUT-4 | 删 journal IO_ERROR 当成功 | 🔴 J5 红（相符） |
| MUT-5 | 启动恢复摘除 | 🔴 S7+J6×2 红（相符） |
| 探针（台账外） | decode entries 长度守卫摘除 | 🟢 67 例全绿 → **P2-2 缺口证实** |

还原 4 次均 diff 一致；`storage_service.dart` 终态 sha256=`d6a96fb0…` 与交付态相同；仓库
`*.bak_mut` 0 残留。**判定：已登记 11 条可信；覆盖面有 P2-2/P3-1 缺口。**

**问 3（golden 对齐）**：期望值逐字比对**通过**（S1~S6 6/6 MATCH，见 P3-2）；「探针在 /tmp
不可复现」成立但当前无漂移；R5「路由已就位」**不成立**（P2-1）——S1~S6 向量补入前共享
golden 不跑新分支是真，但**补入本身也会红**，须两侧同步扩。

**问 4（TEST-PLAN）**：TC-101 的 12 键清单（11 主信封键+todo）与 C-1（dev-plan:195-209
「备份 JSON=12 键（11+todo）」）及 J10/D4 断言一致 ✅；TC-103 SAF 拉回通道可行（AVD
Downloads + `adb pull`，无需 root；剪贴板侧靠手动粘贴对照，计划已按此口径）；TC-208 可行
但须按 P3-4 补路径与属主步骤。

**问 5（盲区）**：见 P3-3/P3-6；AUX-AC-14 widget 级反向断言**已有**（C1 第二例）。

---

## 四、收尾状态

- 本席新增仓库文件仅本报告；未改任何业务/测试代码；未 git commit。
- 变异实验 5 次（4 红 1 绿缺口探针），全部备份-改写-还原，`storage_service.dart` 终态哈希
  与交付态一致，仓库 0 `.bak_mut` 残留；本席 /tmp 实验物已清除（不触碰他人遗留
  `/tmp/b7_review_probe/probe.mjs`，其发现已录入 P3-2）。
- 交付态复验：批 7 八文件 67 例绿；既有 `storage_golden_test.dart` 绿。

## 五、给主理人的收口清单（按序）

1. P2-3：C-1:190 键名回写（5 分钟，防后续席位按文档改回）。
2. P2-1：R5 登记改写（DELIVERY §四/§七），把「路由已就位」改为三件套待办（cases+fixture+runner 路由）。
3. P2-2：补 decode 拒绝矩阵用例 + 变异红证（补进台账；可归回本席或 client-data-b7 修复轮）。
4. P3-4：TEST-PLAN TC-208 补「`<docs>/…_clear_undo.json` 路径 + root 写后 chown/chcon」两行。
5. P3-1/P3-3/P3-5/P3-6：登记进遗留或下一批（不阻塞走查）。
