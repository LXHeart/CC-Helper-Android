# REVIEW-correct · 批 7 独立正确性审查（client-data-b7 交付 · D-221/导出/清空/数据收口）

> 审查席：独立正确性审查员（承载安卓团「挑得细」审查席指令；只读审查 · 不改业务代码 · 不 git commit）。
> 审对象：基线 `bc7c92b` 之上工作树未提交改动（10 文件 + 7 新测试 + 本目录文档）。
> 依据：DISPATCH-data.md（范围/AC）+ DELIVERY-data.md（交付自述，含 R1~R8 登记）
> + development-plan.md §3 C-8（契约冻结）+ JS 权威 `miniprogram/utils/storage.js`
> （clearAll :753-832 · decodeJournal :587-601 · restoreJournal :692+ · CLEAR_SLOTS :561 · finishRestored/finishCleared/recoverNow）。
> 佐证：本席复跑定向测试 **67 用例全绿**、`flutter analyze` **0**；
> 并在 `/tmp/b7_review_probe/` 用**同一 wx 桩纪律独立复跑 JS 权威**（S1~S6 六向量），
> 与 `test/l1_golden/storage_journal_baseline_test.dart` 的期望值**逐值核对命中**
> （status/reason/failures/recoveryRequired/remainingKeys 全部一致 → 期望值确系 JS 实跑输出，非从 Dart 反推）。

**结论：FIX_REQUIRED**（P1×1；P2×1 需主理人裁定；其余为 P3/建议。批 7 四块主体实现质量高，
D-221 协议逐分支保真成立、无「回滚失败仍开放 gate」事故路径；唯键名归一漏了 Android 备份排除规则的联动。）

---

## 一、发现清单

### P1-1 · AF-3 备份排除规则未随 ai 键名归一同步 → 密钥文件将进系统备份（必须修）

- **事实链**：
  1. 批 7 键名归一（D-B7-01）把真实密钥键改为 `shelf-life-manager-v1_aikey`
     （`cc_helper_app/lib/storage/envelope.dart:283`，与 JS `utils/ai.js:76` 逐字一致——归一本身正确）；
  2. 密钥经 `FileKeyStore.save` → `rawStore.write(StorageKeys.aiKey, …)` 落盘
     （`lib/settings/key_store.dart:105`）；`FileRawStore` 键→文件名映射为 `<documents>/<键名>.json`
     （`lib/storage/file_raw_store.dart:36`），生产目录=应用文档目录（`lib/bootstrap.dart:78`）；
  3. 但 Android 备份排除规则**没有改**：`android/app/src/main/res/xml/backup_rules.xml:19`、
     `data_extraction_rules.xml:21/:26` 仍排除旧文件名 `app_flutter/shelf-life-manager-v1_ai_key.json`。
- **后果**：排除规则不再命中真实文件 → `shelf-life-manager-v1_aikey.json` 会被
  cloud-backup（API 31+）/ device-transfer / Android ≤30 full-backup **原样带走（明文）**。
  OV-7/AF-3「密钥不入系统自动备份」承诺在发布构建上落空（设置页说明文案亦按此承诺书写）。
- **定性**：键名归一是本批核心改动，这是它的**直接回归**；DELIVERY §七 R3 只登记了
  「旧键孤儿需重配密钥」，**漏登**这条。修复动作小且全部在派发 §四授权写域内
  （`android/app/src/main/**`）：
  - 两份 XML 的 `exclude path` 改为 `app_flutter/shelf-life-manager-v1_aikey.json`（含头注释 3 处口径行）；
  - `docs/android/architecture/development-plan.md:190` 键表行同步（顺带补 `chat` 键一行，见 P3-7）。

### P2-1 · `_finishCleared` 保留偏好 vs JS 重置默认 —— 已声明但未裁定入册、无护栏看见（需主理人裁定）

- **事实**：Dart 清空完成后**沿用**当前库的 `threshold/notify/dnd/analytics/continuousMode`
  （`lib/storage/storage_service.dart:1241-1247`）；JS `finishCleared` 全部重置为
  `core.DEFAULTS.*`、只保留 `deviceId`（`miniprogram/utils/storage.js` finishCleared，
  core.js:191-197 默认值表）。且 Android 下一次 `save()` 会把保留值**重新落盘持久化**
  （JS 侧重启后也是默认值）→ **双端可观察分歧**：同一次「清空全部」，小程序端阈值回 7、
  Android 端沿用旧阈值。
- **护栏缺口**：Node fixture `clearAll#13` 与 Dart 基线测试 S1 都**不断言**这些字段
  → 该分歧目前不被任何金样本/单测看见（两边都测不到 = 将来无声漂移）。
- **定性**：DELIVERY §2.2 已**主动声明**（「保留批 3~5 既有语义：阈值等偏好沿用」），不算隐瞒；
  但派发 §二.B 要求「移植要点（逐条照搬 JS 语义）」，finishCleared 是协议尾部可观察行为。
  要求主理人二选一并落册：①改齐 JS（清空后偏好回默认）；②作为 **AD 登记**的 Android
  有意扩展写进 development-plan（目前只在交付自述里），并按所选口径补一条断言用例。

### P3-1 · `recoverPendingClear()` 公开手动恢复口无 gate/queue 纪律（当前是死代码，接线即隐患）

- JS 同名入口走 `maintenanceRun("rollingBack", recoverNow)`：**busy 守卫 + gate close**；
  Dart 版（`storage_service.dart:1206-1212`）直跑 `_recoverNow()`——不关 gate、无 busy 守卫、
  在写队列**外**执行，且可走到 `_finishRestored` → `_loadNow()` **换库**（:1218-1220）。
  这正是批 5 D-B4-01 修掉的那类「队列外换库」撕裂模式。
- 当前生产**零调用方**（grep 全库仅测试注释提及；启动恢复走的是 `load()` →
  `_recoverPendingOnInit`，启动期无在途写，等价安全）。建议：补 maintenanceRun 同款纪律
  （busy 守卫 + `gate.close` + 排进既有队列）后才能暴露给 UI，或先注释为非公开。

### P3-2 · journal 协议部分失败分支无直接用例（回归网有洞；派发最低要求已满足）

- 已测（本席复跑全绿）：journalWriteFailed(ABSENT) J2/S4、journalVerifyFailed J3、
  deleteFailed 回滚 J4/S2/S3、journalCleanupFailed S5、journalInvalid J6b、
  snapshotUnsupported J8、启动恢复 J6/S7、入口 prior J7/S6。
- **未测**：`snapshotReadFailed`（快照槽位读 IO_ERROR，:935-943）、`journalReadFailed`
  （入口读 journal IO_ERROR，:921-924）、`clearUnconfirmed`（outcomeUnknown 槽位核实失败，
  :1178-1186）、`restoreFailed`（回滚写失败/读回仍不一致，:1146-1149）、
  `restoreReadFailed`（finishRestored 重读失败，:1222-1224）、`journalDeleteFailed`
  （removeState=PRESENT，:1019-1021）、**`written=false 但读回在`**（journalWriteFailed→
  restoreJournal 分支，:994-996；J2 的注入让读回也 ABSENT，走的是另一条）。
- 建议：每分支一个注入桩即可（手法照 J3/J5 的派生 FakeRawStore）。变异台账 11 条红
  证明实现分支存在，但没有用例钉住的分支将来改坏不会红。

### P3-3 · `DataOps.clearModule` 与 `StorageDataClear.clearModule` 两份相同 switch（刚消掉双枚举，别再养出双映射）

- `lib/settings/data_ops.dart:114-123` 与 `lib/storage/backup.dart:264-273` 各自维护
  `ModuleKey → 键名/动作` 映射；生产走 DataOps 那份，C-8 适配器那份只有测试消费（M4）。
  两份映射迟早漂移（与本批 D-B7-03 消双枚举的动机同构）。建议 DataOps.clearModule
  直接 `return clearer.clearModule(module)` 一行转发。

### P3-4 · share 通道忽略 `ShareResult`，取消语义与 SAF 通道不一致

- `lib/storage/backup.dart:210-213`：只要未抛异常即 `ok:true`——用户在系统分享面板点
  「取消」也报成功。成功文案「已导出…并**调起**系统分享」（settings_page.dart `_exportDoneNote`）
  字面属实（说的是调起不是送达），OV-2 不算破；但**同一界面**里 SAF 取消=失败提示
  （「没能存成文件」）、share 取消=成功提示，两种取消两种口径。建议读
  `ShareResult.status`（`dismissed` → 如实提示）或统一文案口径。

### P3-5 · SAF 写文件在主线程同步执行

- `MainActivity.kt` `onActivityResult` → `writeDocument`（openOutputStream+write+flush）
  全在 UI 线程。AF-5 长 JSON（几百 KB 级）在低端机可能卡帧/ANR。建议移 worker 线程，
  写完再 `result.success`（注意与 `onDestroy` 的悬空调用结账逻辑保持互斥）。

### P3-6 · `_journalNonce` 弱随机（建议）

- `storage_service.dart:1039-1042`：`microseconds ^ identityHashCode(this)`，不如 JS 的
  `Math.random()`。operationId 仅诊断用途、无唯一性消费逻辑 → 不构成正确性问题；
  建议 `Random.secure()` 对齐随机语义。

### P3-7 · development-plan.md 键表 stale（与 P1-1 一并修）

- `docs/android/architecture/development-plan.md:190` 仍写旧键名 `shelf-life-manager-v1_ai_key`
  且注明「批 3 已按真实路径修正 backup/data_extraction 两规则」——键名归一后两处皆失真；
  键表也缺 `shelf-life-manager-v1_chat` 一行。

---

## 二、核对通过项（正面记录 · 逐条有证据）

| # | 审查焦点 | 结论与证据 |
| --- | --- | --- |
| 1 | **D-221 协议逐分支保真** | ✅ 六步顺序（写 journal→读回验证→先删主键后删附属→删 journal=提交）与 JS 一致（storage_service.dart:918-1024 ↔ storage.js clearAll）；`_unresolved` 四态（''/prepare/commit/rollback）转移一致；`decodeClearJournal`（:1047-1079）与 JS `decodeJournal` 校验集逐项一致（version/kind/operationId/createdAt/entries 长度/逐槽 slot/present↔value 存在性/JSON 往返不合格一律 null）；`_restoreClearJournal`「报失败的写也可能真落盘→只由读回决定」语义照搬（:1136-1145）；`_recoverNow`（:1161-1200）四分支与 JS recoverNow 一致。**独立佐证**：/tmp 探针复跑 JS 权威 S1~S6 与 Dart 基线测试期望逐值命中 |
| 2 | **回滚后 gate 开合（R2 口径变更）** | ✅ 与 JS `finishRestored` 真一致：回滚**成功**（槽位逐个读回核对通过+journal 删掉）→ `_loadNow` 重读合格 → `gate.open()`（:1218-1235）；回滚**本身失败**（restoreFailed/journalCleanupFailed/restoreReadFailed）→ `setPhase(recoveryRequired)` gate **保持关闭**、数据不可写（:1146-1156, :1222-1224）。**未发现「回滚失败仍开放」事故路径**；批 3~5 旧断言（回滚成功也锁 gate）才是与 JS 相反的口径，改得对 |
| 3 | **D-B7-01 键名归一** | ✅ 修正本身正确：JS `ai.js:76 KEY_STORAGE="shelf-life-manager-v1_aikey"`，旧值 `ai_key` 确实差一个下划线（原 AUX-AC-06 破：密钥清不掉）；`corrupted`(:290-293)/`clearUndo` 键与 JS 一致；`StorageKeys2` 六常量全部改为引用 `StorageKeys`（storage_service.dart:68-88）→ 键名单一真相；全局 grep `ai_key` 仅剩文档与 XML（→ P1-1/P3-7），无代码残留 |
| 4 | **队列纪律⑤（临界体内不排队、不死锁）** | ✅ `clearAll` 全程单队列临界体（:897-924 入队前 gate.close 挡新写 → `queue.submit(_clearAllInQueue)`）；临界体内只做原始 IO 与 setDB、零次 `queue.submit`；`SerialWriteQueue` 另有 Zone 逃生口（queue.dart:96-101）双保险；`exportBackup` 与 clearAll 同队列互斥且入口/临界体内双查 gate（:1308-1319）；未发现死锁路径 |
| 5 | **clearModule 下沉与隔离性** | ✅ `clearEnvelopeCollection`（:1355-1389）只置 `db[key]=[]` 走 `commit` 快照回滚，不写 journal（M2 验证）；`clearCompletedTodos`（:1395-1435）只清 done（`todoClearDone` 唯一实现 todo.dart:624-626）、读失败**不写**（不拿空数组冒充）；M1 四模块逐个隔离验证（密钥/对话/待办未完成项/其余模块不受影响）；`ClearScope` 已删（仅注释与 M4 守卫测试提及） |
| 6 | **C-8 契约签名冻结** | ✅ `BackupExporter/DataClear/BackupResult/ChannelResult/ClearResult/ModuleKey`（backup.dart:36-125）与 development-plan §3 C-8 逐字对照无签名改动；`ExportChannel` 是通道枚举非第二套清空域 |
| 7 | **SAF MethodChannel 结果码如实性** | ✅ 取消(`resultCode!=RESULT_OK`)→false、取不到 Uri→false、写失败→false、系统 UI 起不来→false、在途未完成再调用→false（不排队）、通道未实现→`notImplemented`→Dart MissingPluginException→false；成功（写+flush 成功）→true；`onActivityResult` 先 `super`（插件分发不受影响）且只认 `0x5AF1`；`onDestroy` 结掉悬空 `pendingDocumentResult`；通道/方法名 Dart↔Kotlin 同名（backup.dart:128-131 ↔ MainActivity.kt companion） |
| 8 | **导出本体未破坏** | ✅ `exportBackup` 12 键口径未动（storage_service.dart:1307-1342；J10 键集=冻结清单、`sk-secret` 不出现、chat 键不在 payload；golden exportBackup#15~17 仍绿）；todo 读失败=整体失败（E5/J10b）；三通道内容同一份 JSON（E1~E3 平台通道打桩逐字核对） |
| 9 | **清空对话历史** | ✅ 只删 `StorageKeys.chat` 独立键（chat_history.dart:292-305），与 append 同一条 `_writeChain` 串行 → 在途消息不会把历史写回来；chat_page 先 `await clearer.clear()` 再 `invalidate(chatControllerProvider)`（顺序正确：新控制器读盘为空）→ 分页游标/可见流归零、空态如实；**草稿保留**（重置前读、重置后还原）；`chatHistoryProvider` 非 autoDispose 单例 → 源存活、控制器重建安全；控制器 dispose 取消在途回复订阅（chat_controller.dart:317-319）→ R4 口径成立；设置页**无**该入口（diff 逐行核对 + C1 反向断言）；clearAll 的 5 槽不含 chat 键（J9 + chat_history.dart:18 冻结口径） |
| 10 | **取消=无任何变更** | ✅ 导出：取消选通道→只提示、不落任何通道（settings_page `_exportBackup`）；模块级/清空全部：`showStrongConfirm` 在前，取消即 return（D2/D3 磁盘逐键原样）；CHAT-AC-09 C4 |
| 11 | **失败不假报成功（OV-2）** | ✅ 全链核对：导出通道失败原因码+就地失败文案（无成功字样）、模块清空失败文案含「数据原样保留」、clearAll journalWriteFailed/journalVerifyFailed/commitUnconfirmed 全部如实 pending/failed；`_pending` 恒 `recoveryRequired:true` |
| 12 | **禁改项** | ✅ pubspec.yaml/lock、lib/notify/**、lib/agent/cards.dart 零改动；未 git commit；未碰 AVD |
| 13 | **本席复跑** | ✅ `flutter test`（8 个批 7 相关测试文件）**67 用例全绿**；`flutter analyze` **0** |

---

## 三、给主理人的收口清单（按序）

1. **修 P1-1**：两份 XML exclude 路径 + 头注释口径行 → `shelf-life-manager-v1_aikey.json`；
   同步 development-plan.md:190 键表（顺带补 chat 键行）。改动小，建议本批一并收口后再跑走查
   （走查项本就该含「系统备份不含密钥」的实证）。
2. **裁定 P2-1**：清空后偏好=沿用（现状）或=JS 默认重置；裁定结果落 AD/development-plan，
   并补对应用例钉住所选口径。
3. **P3-1**：`recoverPendingClear` 在暴露给 UI 前补 maintenanceRun 同款纪律，或先标注非公开。
4. **P3-2/P3-3**：补缺分支用例；合并两份 ModuleKey 映射。
5. P3-4~P3-6 随批 8 或走查反馈处理（SAF 主线程写入建议在真机走查时实测长 JSON 表现）。

> 审查过程可复现：`/tmp/b7_review_probe/probe.mjs`（JS 权威六向量探针，仓库外）；
> 定向测试命令：`flutter test test/storage/clear_journal_test.dart test/storage/data_clear_module_test.dart
> test/l1_golden/storage_journal_baseline_test.dart test/settings/export_channels_test.dart
> test/settings/data_group_export_test.dart test/settings/data_group_clear_test.dart
> test/chat/chat_clear_history_test.dart test/storage/storage_export_clear_queue_test.dart`。
