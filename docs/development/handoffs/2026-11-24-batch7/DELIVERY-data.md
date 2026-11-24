# DELIVERY-data · 批 7 交付（client-data-b7）

> 交付席：客户端实现席 **client-data-b7**（`fused-android-client`）· 2026-11-24。
> 基线：`bc7c92b`（批 6 收口）· **未提交**（本席不 git commit）。
> 范围：`docs/development/handoffs/2026-11-24-batch7/DISPATCH-data.md` §二 四块（A/B/C/D）。
> 状态：**实现完成 · 定向测试全绿 · 守卫双绿 · analyze 0 · 变异逐条红**；
> **设备走查未做**（按简报 §六 由主理人执行）。

---

## 一、已完成范围与四块对照

| 简报块 | 状态 | 落点 |
| --- | --- | --- |
| **A 导出三通道** | ✅ 实装 | `lib/storage/backup.dart`（C-8 `BackupExporter` 三通道 + SAF 通道）+ `lib/settings/settings_page.dart`（通道选择 sheet）+ `android/.../MainActivity.kt`（SAF `ACTION_CREATE_DOCUMENT`） |
| **B clearAll 持久 undo journal** | ✅ 实装（D-221 逐条移植 + 启动恢复） | `lib/storage/storage_service.dart` |
| **C `clearModule` 下沉 storage 层 + 消除双枚举** | ✅ 实装 | `lib/storage/storage_service.dart`（模块级事务）+ `lib/storage/backup.dart`（C-8 `DataClear` 适配器）+ `lib/settings/data_ops.dart`（**`ClearScope` 已删**） |
| **D 清空对话历史** | ✅ 实装 | `lib/chat/chat_page.dart`（顶栏溢出菜单）+ `lib/agent/chat_history.dart`（clear 能力） |

**AC 对照（验收锚 → 证据）**

| AC | 断言 | 证据（用例） |
| --- | --- | --- |
| AUX-AC-05 | 12 键信封含四模块+偏好、**不含密钥**；todo 读失败=整体失败 | `clear_journal_test.dart` J10（逐键核对冻结清单）、`export_channels_test.dart` E5、`data_group_export_test.dart` S2 |
| AUX-AC-06 | 清空全部：四模块+密钥+临时态；各域空态如实 | `data_group_clear_test.dart` D4（主键/偏好/待办/密钥/损坏副本/journal 六项全清） |
| AUX-AC-07 | **取消=无任何变更** | `data_group_clear_test.dart` D2（清空全部→取消→磁盘逐键原样）、D3（模块级→取消→原样） |
| AUX-AC-14 | 模块级只清自己域；**设置页无**「清空对话历史」 | `data_clear_module_test.dart` M1（逐模块 · 密钥/对话/待办/其余模块不受影响）、`chat_clear_history_test.dart` C1（设置页反向断言） |
| CHAT-AC-08 | 清空对话：对话清空、业务数据完全不受影响 | `chat_clear_history_test.dart` C3（对话键删 · 业务键在 · items 还在） |
| CHAT-AC-09 | 取消=历史保留不变 | `chat_clear_history_test.dart` C3/C4（条数基线前后一致 · 可见流不变） |
| OV-2 | 失败不假报成功 | 三通道降级 `export_channels_test.dart` E4 + `data_group_export_test.dart` S3（**无成功文案**） |
| OV-7 | 密钥不进导出 | `clear_journal_test.dart` J10 · `export_channels_test.dart` E5 |

---

## 二、改动文件清单（行号级）

> 全部改动**未提交**（工作区 diff）；`git status` 见 §七。

### 2.1 `cc_helper_app/lib/storage/envelope.dart`（键名归一 · D-B7-01）

| 行号 | 改动 | 理由 |
| --- | --- | --- |
| 283 | `StorageKeys.aiKey` **改为与 JS `ai.KEY_STORAGE` 逐字一致**（原值差一个下划线） | **逐槽核对时发现真漂移**：密钥写到 A 键、`clearAll` 的 `aiKey` 槽位删 B 键 → **密钥没被清掉**（AUX-AC-06 破）。已用哈希比对确认三方（`envelope.dart` / `storage_service.dart` / `miniprogram/utils/ai.js`）现**完全一致**。键名本身不是机密（值才是） |
| 291 | 新增 `StorageKeys.corrupted`（损坏副本键） | 清空全部的第 5 槽需要**唯一键名出处**（原先只在 `StorageKeys2` 里抄了一份） |
| 286 / 294 | `prefsShadow` / `clearUndo` 保持不变 | 已核对：`clearUndo` == JS `LS_KEY + "_clear_undo"`（脚本逐字比对 ✅） |

### 2.2 `cc_helper_app/lib/storage/storage_service.dart`（B + C 的 storage 层实装）

| 行号 | 改动 | 说明 |
| --- | --- | --- |
| 59-88 | `StorageKeys2` **改为全部引用 `StorageKeys`** | 消掉「两份键名字面量」的漂移源（保留类名只为不破坏既有调用方） |
| 95-104 | 新增 `class ClearSlot`（slot 名 + 键名） |
| 107-114 | 新增 `const List<ClearSlot> clearSlots`（5 槽 · 与 JS `CLEAR_SLOTS` 同序） | 槽位表**只此一处**；`aiKey` 槽用 `StorageKeys.aiKey`（已归一） |
| 498-521 | `load()` 增加**启动恢复前置**（`_recoverPendingOnInit()`） | D-221：恢复优先于一切用户操作；无 journal 时**完全 no-op** |
| 523-536 | `_recoverPendingOnInit()` | 有 journal → `_recoverNow()`；结果存 `lastRecovery` **如实上报**；失败 → 如实进 `ioError` 态（不假装空库） |
| 897-915 | `clearAll()` 文档补 D-221 协议六条 | 队列纪律不变（整段在**同一个队列临界体**、临界体内不排队 → 不死锁） |
| 918-1024 | `_clearAllInQueue()` **重写为 D-221 协议** | ① 入口先读 journal → prior 存在 → `_recoverNow()`（:928）② 快照 5 槽（:937-948）③ 构造 journal + 序列化往返校验（:951-969，失败 → `snapshotUnsupported`）④ **写 journal → 读回验证**（:972-996：读回 ABSENT → `journalWriteFailed`；读回不一致 → pending `recoveryRequired/journalVerifyFailed`；写失败 → 按 journal 回滚）⑤ **先删主键后删附属**，任一失败 → 按 journal 回滚（:1000-1007）⑥ **删 journal = 提交**（:1010-1023：IO_ERROR → pending `outcomeUnknown/commitUnconfirmed`；仍在 → 按 journal 回滚） |
| 1027-1044 | `_buildClearJournal()` / `_journalNonce()` | journal 结构 `{version:1, kind:"clearAllUndo", operationId, createdAt, entries}`，**不可变完整** |
| 1047-1080 | `decodeClearJournal()`（静态） | 照搬 JS `decodeJournal`：版本/形态/operationId/createdAt/entries 长度/逐槽 slot/`present` 与 `value` 存在性一致 + **JSON 往返一致**；不合格一律 null（不按半份快照还原） |
| 1082-1097 | `_rememberClearJournal()` | 登记「已确认读视图」到 gate（JS `rememberJournal`） |
| 1099-1105 | `_matchesClearEntry()` | 读回等价判定（JS `matchesEntry`） |
| 1107-1114 | `_removeForClear()` | 用 `RawStore.removeState` 取**三态**（absent/present/ioError）——与 JS `removeRawState` 同款 |
| 1116-1159 | `_restoreClearJournal()` | 照搬 JS `restoreJournal`：逐槽读回核对 → 不一致则重写（**「报失败的写」也可能真落盘 → 只由读回决定**）→ 再不一致 → pending `recoveryRequired/restoreFailed`；最后**删 journal**（删不掉 → `journalCleanupFailed`） |
| 1161-1194 | `_recoverNow()` | 照搬 JS `recoverNow`：journal 读不出来 → `outcomeUnknown`/`recoveryRequired`；journal 非法 → `journalInvalid`；journal 在 → 按 journal 还原；`_unresolved=='commit'` → **逐槽核实**（`clearUnconfirmed`）；`rollback` → 还原完成；否则 → `noPendingClear` |
| 1206-1212 | `recoverPendingClear()`（公开） | 手动恢复口（无 journal 时 no-op） |
| 1215 | 新增 `lastRecovery` | 启动恢复结果**如实上报**（界面/走查可读） |
| 1218-1236 | `_finishRestored()` | 还原后**真实重读盘**（不靠内存猜）；读不出来 → pending `recoveryRequired/restoreReadFailed`；成功 → gate 重新开放 |
| 1238-1277 | `_finishCleared()` | 换库 + 归零临时态（`everAdded`/`favHintOff`）+ 记 5 槽 absent + gate 开放（**保留批 3~5 既有语义**：阈值等偏好沿用，不改既有正常路径） |
| 1279-1291 | `_pending()` | 待恢复结果统一构造（`recoveryRequired:true`） |
| 1355-1392 | **新增** `clearEnvelopeCollection(String key)` | **模块级清空下沉 storage 层**：只把 `db[key]` 置空 → 其余模块原样；走 `commit`（快照式回滚）；**不写 clearAll 的 journal**；返回如实条数 |
| 1395-1436 | **新增** `clearCompletedTodos()` | 只清**已完成**的待办（独立键）；读不出来 → **不写**（不拿空数组冒充「已清空」） |

### 2.3 `cc_helper_app/lib/storage/backup.dart`（C-8 契约实装）

| 行号 | 改动 | 说明 |
| --- | --- | --- |
| 1-30 | 头注释 | 补「冻结纪律」：**抽象签名一律不改**，本批只补实现 |
| 51-61 | **新增** `enum ExportChannel {clipboard, share, file}` | 通道选择用（**不是**第二套清空域枚举） |
| 102-126 | `BackupExporter` / `DataClear` / 三个结果类 / `ModuleKey` | **签名逐字未改**（契约冻结） |
| 128-136 | 新增 `kSafDocumentChannel` / `kSafCreateDocumentMethod` | 与 Kotlin 侧**同名**（`cc_helper/saf_document` / `createDocument`） |
| 139-159 | 新增 `saveDocumentViaSaf()` | 通道未实现 / 抛错 / 用户取消 → **一律 false**（不谎报已保存） |
| 161-170 | 新增 `defaultBackupFileName()` | 带时刻 → 多次导出不互相覆盖 |
| 172-251 | **新增** `class StorageBackupExporter implements BackupExporter` | ① `exportJson()` → `StorageService.exportBackup()`（12 键口径**不动**）② `toClipboard` ③ `toShare`（`share_plus`）④ `toFile`（SAF）；+ `run(channel, json)` 统一入口。**失败一律 `ok:false` + 原因码** |
| 253-292 | **新增** `class StorageDataClear implements DataClear` | C-8 `DataClear` 的 storage 层实装：`clearModule(ModuleKey)` → `clearEnvelopeCollection`/`clearCompletedTodos`；`clearAll()` → `StorageService.clearAll()`（持久 journal） |

### 2.4 `cc_helper_app/lib/settings/data_ops.dart`（C：设置层改为调 storage 层）

| 行号 | 改动 | 说明 |
| --- | --- | --- |
| 11-34 | 头注释 | 补批 7 归属说明 + **枚举归一**说明 |
| — | **删除** `enum ClearScope` | **消除双枚举**（`ClearScope` 与 `ModuleKey` 同义 → 迟早漂移） |
| 68-90 | `DataOps` | 新增 `exporter`（:82，`StorageBackupExporter`）与 `clearer`（:85，`StorageDataClear`） |
| 88-95 | `exportBackup()` | 不变（12 键本体） |
| 97-110 | `clearAll()` | 不变（storage 清 + 密钥内存缓存同步） |
| 112-133 | `clearModule(ModuleKey)` **重写** | 批 3 走**工具层仓储端口**；现**直接调 storage 层**（`clearEnvelopeCollection` / `clearCompletedTodos`）→ 事务/回滚纪律**只有一处实现**；返回如实条数 |
| 135-176 | 失败原因文案 | 新增 `_moduleClearReason`（可读中文 · 不谎报完成）；`_clearReason` 补 `outcomeUnknown` 分支 |
| — | 移除 import | `../agent/data_repositories.dart`（不再走工具层仓储） |

### 2.5 `cc_helper_app/lib/settings/settings_page.dart`（A 接线 + C 枚举迁移）

| 行号 | 改动 | 说明 |
| --- | --- | --- |
| 35 | 新增 import `../storage/backup.dart` | `ModuleKey` / `ExportChannel` |
| 29 | 移除 import `package:flutter/services.dart` | 剪贴板改由 `BackupExporter` 通道承担 → 不再需要（analyze 要求） |
| 785-841 | `_dataGroup()` | 四行模块清空改用 `ModuleKey.*`（:804/812/820/828）；**未新增任何「清空对话历史」入口**（AUX-AC-14 反向断言） |
| 849-895 | `_exportBackup()` **重写** | 生成 12 键 → **弹通道选择**（:872）→ 执行该通道；**取消选通道 → 什么都不改**；通道失败 → 就地失败提示（**无成功文案**） |
| 897-955 | **新增** `_pickExportChannel()` | **底部 sheet**（`showModalBottomSheet` + 既有令牌组件）；三个通道各带**如实**说明文案 |
| 957-1004 | **新增** `_exportChannelTitle` / `_exportChannelHint` / `_exportDoneNote` / `_exportFailNote` | 文案**如实**（说清去了哪儿 / 没成是什么样子） |
| 1006-1035 | `_clearModule(ModuleKey)` | 参数类型迁移；提示锚点与文案沿用 |
| 1068-1152 | `_clearScopeId/_clearTitle/_clearConfirmLabel/_clearScopeLines/_clearDoneNote` | 全部改吃 `ModuleKey`（switch 分支同步迁移） |

### 2.6 `cc_helper_app/lib/chat/chat_page.dart`（D 入口）

| 行号 | 改动 | 说明 |
| --- | --- | --- |
| 20 | 新增 import `../agent/chat_history.dart` | `ChatHistoryClearer` |
| 24 | 新增 import `../settings/settings_widgets.dart` | 复用 `showStrongConfirm`（简报要求） |
| 50 | **新增** `const String _menuClearHistory = 'clearChatHistory'` | 溢出菜单项 id |
| 312-356 | `_buildAppBar()` | 顶栏加 `PopupMenuButton`（:338）→ 菜单项「清空对话历史」（:348） |
| 364-394 | **新增** `_clearChatHistory()` | 强确认（写清「只清对话记录」+ 不影响物品/账目/待办/体重与密钥 + 不可撤销）→ 清 `StorageKeys.chat` 独立键 → **内存流同步重置**；**失败如实报错**（:383） |
| 396-414 | **新增** `_showChatError()` | 失败提示（令牌色 `danger-bg`/`danger-deep`；**零裸色**） |

### 2.7 `cc_helper_app/lib/agent/chat_history.dart`（D clear 能力）

| 行号 | 改动 | 说明 |
| --- | --- | --- |
| 88-98 | **新增** `abstract class ChatHistoryClearer` | 清空口与读口/写口**分开**（生命周期不同）；失败返回 false（不假报成功） |
| 104-123 | `InMemoryChatHistorySource` 实现 `ChatHistoryClearer` | 内存表整体作废 |
| 158 | `PersistedChatHistorySource` 实现 `ChatHistoryClearer` | — |
| 292-311 | **新增** `clear()` | **走 RawStore 原子写通道**（删文件 = 原子替换）；**与追加串行**（同一条写链）→ 不会「删完又被在途消息写回来」；失败原因留 `lastError` |

### 2.8 `cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/MainActivity.kt`（SAF 插件 · 零新依赖）

| 行号 | 改动 | 说明 |
| --- | --- | --- |
| 1-40 | 头注释 | 补第二个职责（SAF 文档保存）的通道口径与边界 |
| 43-49 | 新增字段 | `pendingDocumentContent` / `pendingDocumentResult`（发起 SAF 时暂存） |
| 63-71 | **新增** `MethodChannel(CHANNEL_SAF_DOCUMENT)` handler | 通道名/方法名与 Dart 侧**同名**；未知方法 → `notImplemented()` |
| 96-132 | **新增** `handleCreateDocument()` | `ACTION_CREATE_DOCUMENT`（`application/json` + `EXTRA_TITLE` + `FLAG_GRANT_WRITE_URI_PERMISSION`）；**不排队**（已有在途 → 如实 false）；系统 UI 起不来 → 如实 false |
| 134-158 | **新增** `onActivityResult()` 覆写 | **先 `super`**（插件结果分发）；用户取消 → false；取不到 `Uri` → false；否则写文件并回 true |
| 160-174 | **新增** `writeDocument()` | `ContentResolver.openOutputStream` + UTF-8 字节 + flush；失败 → false |
| 176-189 | **新增** `onDestroy()` 覆写 | 把**悬空的待回复调用**结掉（不让 Dart 侧一直等） |
| 196-207 | 常量 | `CHANNEL_SAF_DOCUMENT` / `METHOD_CREATE_DOCUMENT` / `REQUEST_CREATE_DOCUMENT`(0x5AF1，避开插件请求码区间) / `MIME_JSON` / `DEFAULT_DOCUMENT_NAME` |

> ⚠️ **未改**：AndroidManifest（SAF **无需权限**，`ACTION_CREATE_DOCUMENT` 自带授权）、minSdk/target、Gradle 配置、pubspec 依赖（**零新增**）。

### 2.9 测试文件（新增 7 个 / 改 1 个）

| 文件 | 用例数 | 覆盖 |
| --- | --- | --- |
| `test/storage/clear_journal_test.dart`（新） | 12 | J1~J10：journal 写失败 / 读回不一致 / 删槽失败回滚 / 删 journal IO_ERROR / **启动恢复** / journal 非法 / snapshotUnsupported / 入口 prior 优先 / 槽位归属（journal 键不属槽位表 · chat 键不入 clearAll）+ 12 键不变量 |
| `test/storage/data_clear_module_test.dart`（新） | 9 | M1~M4：逐模块隔离 · 不写 journal · 失败原样保留 · C-8 适配器 + `ModuleKey` 唯一性 |
| `test/l1_golden/storage_journal_baseline_test.dart`（新） | 7 | **S1~S7：期望值 = Node 基线实跑输出**（逐字对齐，见 §四） |
| `test/settings/export_channels_test.dart`（新） | 10 | E1~E5：三通道内容正确 + **各通道失败降级** + 空载荷拒收 + 12 键/不含密钥 |
| `test/settings/data_group_export_test.dart`（新） | 4 | S1~S4：通道选择 sheet + 成功提示 + **失败不假报成功** + 取消不改 |
| `test/settings/data_group_clear_test.dart`（新） | 4 | D1~D4：数据组六行 + **取消=无变更**(AUX-AC-07) + 确认后全清(AUX-AC-06) |
| `test/chat/chat_clear_history_test.dart`（新） | 8 | C1~C6：入口在顶栏溢出菜单 · **设置页无入口** · 强确认文案 · 取消保留 · 确认清空 · 内存流重置 · 历史层 clear |
| `test/storage/storage_export_clear_queue_test.dart`（改） | — | 2 处：① 「附属键删失败」断言由 `recoveryRequired` 改为 **JS 口径**（回滚成功 → gate 重新开放）；② 故障注入打在**盘上真实存在**的待办键（JS `removeRawState` 三态语义）。**见 §六·R2** |

---

## 三、定向测试输出（实际执行）

> 本席**只跑定向测试**；全套由主理人串行跑（简报 §五.5）。

```
$ flutter test test/storage/ test/settings/ test/chat/ test/l1_golden/ \
             test/agent/ test/core_logic/ test/notify/ test/data_center/ test/theme/
00:26 +494: All tests passed!
```

**新增用例逐文件计数（各自单跑）**

| 文件 | 结果 |
| --- | --- |
| `test/storage/clear_journal_test.dart` | **12 绿** |
| `test/storage/data_clear_module_test.dart` | **9 绿** |
| `test/l1_golden/storage_journal_baseline_test.dart` | **7 绿** |
| `test/settings/export_channels_test.dart` | **10 绿** |
| `test/settings/data_group_export_test.dart` | **4 绿** |
| `test/settings/data_group_clear_test.dart` | **4 绿** |
| `test/chat/chat_clear_history_test.dart` | **8 绿** |
| 合计新增 | **54 绿** |

**既有金样本（Node 基线）仍绿**：`test/l1_golden/storage_golden_test.dart` 30 条（含 `clearAll#13/#14`、`exportBackup#15~17`）**未受影响** → D-221 移植**没有改动既有可观察语义**（除 §六·R2 那条**主动**对齐）。

**Kotlin 编译自证**（新插件的唯一可自动化验证手段）

```
$ cd android && ./gradlew :app:compileDebugKotlin --offline --rerun-tasks
EXIT=0
BUILD SUCCESSFUL in 22s
$ javap -p -classpath build/app/tmp/kotlin-classes/debug com.cchelper.app.MainActivity
  public void configureFlutterEngine(io.flutter.embedding.engine.FlutterEngine);
  private final void handleCreateDocument(MethodCall, MethodChannel$Result);
  protected void onActivityResult(int, int, Intent);
  private final boolean writeDocument(Uri, String);
  protected void onDestroy();
```
（`--rerun-tasks` 强制重编 → **排除 UP-TO-DATE 假绿**。）

---

## 四、golden 对齐（journal 协议 · 与 Node 基线逐字一致）

**做法**：用**小程序权威实现** `miniprogram/utils/storage.js`（D-221 原版）实跑各失败分支，
`wx` 桩与 `tools/node_golden/cases/storage_cases.mjs` **同款**（缺键走 fail → 枚举证明缺席；
`setStorage` 异步；`removeStorage` 删除；`getStorageInfo` 给键枚举；每次用例清 require 缓存），
逐分支打印 `{ok, mainDeleted, status, reason, failures, recoveryRequired, remainingKeys}`。
**探针跑在仓库外（`/tmp`），未落仓库**；实跑输出**逐字抄进** Dart 期望值。

| 向量 | Node 基线实跑 | Dart 侧 | 对齐 |
| --- | --- | --- | --- |
| S1 正常清空 | `ok:true, status:'cleared', failures:[], remainingKeys:[]` | 同 | ✅ |
| S2 删主键失败 | `ok:false, status:'failed', reason:'deleteFailed', failures:[LS_KEY], remainingKeys:[LS,PREFS]` | 同 | ✅ |
| S3 删附属失败 | `ok:false, status:'failed', reason:'deleteFailed', failures:[TODO_KEY], remainingKeys:[LS,AI,PREFS,TODO]` | 同 | ✅ |
| S4 journal 写失败 | `ok:false, status:'failed', reason:'journalWriteFailed', failures:['journal'], remainingKeys:[LS,PREFS]` | 同 | ✅ |
| S5 删 journal 失败 | `ok:false, status:'recoveryRequired', reason:'journalCleanupFailed', failures:['journal'], remainingKeys:[LS,AI,UNDO,PREFS]` | 同 | ✅ |
| S6 入口 prior 存在 | `ok:false, status:'failed', reason:'restored', failures:[], remainingKeys:[LS,PREFS]` | 同 | ✅ |
| S7 冷启动恢复 | 数据被还原 + journal 被消费 | 同（**触发时机 Android 特有**，见下） | ✅ |

**Android 特有分支（如实登记）**
- **启动恢复的触发时机**：JS 侧只有显式的 `recoverPendingClear()`；Dart 侧按简报 §二.B
  「恢复时机：StorageService 初始化（或首次维护操作 gate 前）」→ **在 `load()` 时自动消费 journal**。
  ⇒ 差异只在**触发时机**（Dart 更早），**终态语义与 JS 一致**（journal 被消费 + 数据被还原）。
- **回滚成功后 gate 的开合**：JS `finishRestored` → `runtime.open()` → gate **重新开放**；
  Dart 同款（见 §六·R2 的口径变更登记）。
- 其余分支（含 `reason` 与 `failures` 的**取值**）**与 JS 逐字一致**。

**共享 fixture 未动的登记**：⚠️ `tools/node_golden/fixtures/storage.json` 是 **tools 实例的共享文件**
（单写者纪律）→ **本席没有改它**。
→ **待共享侧动作（主理人 / tools 负责人）**：把 S1~S6 六条向量补进该 fixture；
Dart 侧路由与期望值**已就位**（`test/l1_golden/storage_journal_baseline_test.dart` 现在就能跑、现在就能红）。

---

## 五、变异台账（逐条红 · 备份-改写-还原 · 0 残留）

> 手法：改前 `cp <file> <file>.bak_mut` → 施加单点变异 → 跑定向测试 → **必须红** →
> `cp <file>.bak_mut <file>` 还原 → `diff` 校验还原一致 → 删 `.bak_mut`。
> 执行脚本跑在仓库外（`/tmp/run_mutations.sh`）。

| # | 变异点 | 变红用例（节选） | 结果 |
| --- | --- | --- | --- |
| MUT-1 | journal **读回内容比对**去掉（只判 present） | `clear_journal_test.dart` J3 读回不一致 → recoveryRequired | 🔴 红 |
| MUT-2 | journal 写失败分支由 `failed` 改 `recoveryRequired` | J2 + baseline S4 | 🔴 红 |
| MUT-3 | 回滚时**不还原**已删槽位 | baseline S3/S5/S6/S7 + J4 | 🔴 红 |
| MUT-4 | 删 journal 的 IO_ERROR 分支**当成功** | J5 | 🔴 红 |
| MUT-5 | **启动恢复**被摘掉（`load()` 不查 journal） | J6 + baseline S7 | 🔴 红 |
| MUT-6 | **入口 prior 优先**被摘掉 | J7 + baseline S6 | 🔴 红 |
| MUT-7 | `clearModule` **清整库**（破坏隔离性） | `data_clear_module_test.dart` M1×3 + M4 | 🔴 红 |
| MUT-8 | 槽位表**少一个槽**（aiKey 不清） | J1/J9 + baseline S1/S6/S7 | 🔴 红 |
| MUT-9 | 剪贴板通道**失败当成功** | `export_channels_test.dart` E4 + `data_group_export_test.dart` S3 | 🔴 红 |
| MUT-10 | SAF 通道**失败当成功** | `export_channels_test.dart` E4×2 | 🔴 红 |
| MUT-11 | 清空对话历史**连带清主键** | `chat_clear_history_test.dart` C3/C6 | 🔴 红 |

**收尾核对**：`find . -name "*.bak_mut" | wc -l` → **0**；11 次还原后 `diff` 全部「还原一致」。

---

## 六、守卫与静态检查自证

```
$ flutter analyze
Analyzing cc_helper_app...
No issues found! (ran in 3.5s)

$ dart run tool/scan_bare_colors.dart
结果：✅ 0 违规（lib/ 内无令牌表外的十六进制色值字面量）

$ dart run tool/check_tokens.dart
  源文档：浅色 71 项 / 深色 71 项
  工程侧：浅色 71 项 / 深色 71 项
  结果：✅ 71×2 = 142 项逐名逐值一致
```

**全局一致性自查（跨文件调用 / 枚举统一 / 断言对齐）**

| 查项 | 结果 |
| --- | --- |
| 跨文件调用一致性（19 项锚点脚本核对） | ✅ 全通（`StorageBackupExporter`/`StorageDataClear`/`clearEnvelopeCollection`/`clearCompletedTodos`/`saveDocumentViaSaf`/`ChatHistoryClearer`/journal 键/SAF 通道名与方法名 **Dart↔Kotlin 一致**） |
| 枚举统一 | ✅ `ClearScope` **已删**（仅存于注释说明）；清空域**只余 `ModuleKey`** 一套；`ExportChannel` 是通道枚举（非清空域） |
| 键名单一出处 | ✅ `StorageKeys2` 改为引用 `StorageKeys`；`aiKey`/`corrupted`/`clearUndo` 三方（envelope / storage_service / 小程序 JS）**逐字一致**（脚本比对） |
| 测试断言对齐简报 AC | ✅ AUX-AC-05/06/07/14、CHAT-AC-08/09、OV-2/OV-7 **逐条有证据用例**（见 §一） |
| 禁改项 | ✅ `pubspec.yaml`/`pubspec.lock` **零变更**；`lib/notify/**` 未动；`lib/agent/cards.dart` 未动；未 git commit；未碰 AVD |

---

## 七、遗留与风险登记

| # | 项 | 级别 | 事实与出口 |
| --- | --- | --- | --- |
| **R1** | **SAF 通道在 AVD 上的系统文件 UI 可用性未知** | 中（风险有出口） | 简报 §七已预告。代码侧：起不来 / 用户取消 / 写失败 **一律 false → 界面如实报「没能存成文件」**（不假报成功），并保留**剪贴板 + 系统分享**两条通道。**设备实测由主理人走查**（简报 §六） |
| **R2** | 「附属键删失败 → gate 进 `recoveryRequired`」旧断言**已改** | 中（**主动**口径变更） | 批 3~5 的**内存快照**回滚口径把 gate 留在 `recoveryRequired`；D-221 的 **journal 回滚**在**回滚成功**（槽位逐个读回核对通过）后按 JS `finishRestored` → `runtime.open()` **重新开放 gate**。不改会让用户**再也写不进东西**（无手动恢复入口）。`recoveryRequired` 现在只在**回滚本身失败**时出现（`restoreFailed`/`journalCleanupFailed`，有用例覆盖）。既有测试 `storage_export_clear_queue_test.dart` 已按新口径改并注明理由 |
| **R3** | **键名归一带来的旧数据孤儿** | 低 | `StorageKeys.aiKey` 与 JS 权威键对齐后，**批 3~6 期间**用旧键名写入的密钥**不再被读取**（用户在旧构建上配的密钥需重配）。首期无导入通道、无已发布版本 → 影响面为零。**已在 `envelope.dart:283` 留注释** |
| **R4** | **清空对话历史会丢弃在途 LLM 回复** | 低 | 内存流重置用 `ref.invalidate(chatControllerProvider)`（控制器重建 → 发送队列 dispose → 在途回复作废）。对「清空对话」语义而言这是**期望行为**（回复不该再冒出来）。**未发出去的草稿已保留**（重置前记住、重置后还原） |
| **R5** | 共享 Node fixture **未扩**（**首轮登记 · 已于 §九.7 消解**） | — | 首轮：属 tools 实例 → 未动。**§九.7 已按主理人授权补齐**：共享 fixture 30 → **36 条**（既有 30 条 id 与内容**逐字未变**）+ Node 用例生成器加故障注入旋钮 + 六条 `clearJournal` 向量，两侧**逐字对照通过**；「S3~S6 静默跑成普通清空」的隐患已消除 |
| **R6** | `load()` 的启动恢复**每次冷启动多一次读盘** | 低 | 仅在**有 journal 时**才动（无 journal → 一次读 + 直接返回）。可忽略 |
| **R7** | SAF 通道的 `Activity` 结果回调用**传统 `startActivityForResult`** | 低 | `FlutterActivity extends Activity`（非 `ComponentActivity`）→ 拿不到 `registerForActivityResult`。清单已声明 `configChanges` → 旋转不重建 Activity；进程被杀则 Dart 侧调用随进程一起消失（不留悬空） |
| **R8** | **设备走查未做** | — | 按简报 §六：三通道实测 / AF-5 长 JSON 剪贴板 / 强确认 / journal 中断恢复 **由主理人走查执行**。本席只做可自动化的部分（单测 + 编译 + 守卫） |

---

## 八、交付状态

- **实现**：四块（A/B/C/D）**全部完成**，落在简报允许写的文件内；
- **静态检查**：`flutter analyze` **0**；裸色守卫 **0 违规**；令牌守卫 **71×2 一致**；
- **真实执行**：定向测试 **494 绿**（新增 54）；Kotlin **强制重编通过**；journal 协议 **与 Node 基线逐字对齐**；
- **变异**：11 条**逐条红**，全部还原，**0 残留**；
- **未做**（按分工）：设备走查 / 全套测试 / git commit / AVD / 依赖变更。

> ⚠️ 本席**未跑全套测试**（简报 §五.5：全套由主理人串行跑）。
> ⚠️ 本席**未提交**任何 git commit（简报 §四禁项）。

---

# §九 统一修复回流（2026-11-24 · 三审回传后一次做完）

> 本节是批 7 首轮交付（§一~§八）之后的**统一修复回流**记录。
> 输入：三审回传的 F1~F11（两审独立互证 + 主理人裁定）。
> 纪律同首轮：**未 commit · 未碰 AVD · 只跑定向测试**（全套由主理人重跑）。

## 9.0 回流总账

| # | 优先级 | 类别 | 状态 | 落点 |
| --- | --- | --- | --- | --- |
| **F1** | P1 · 合入阻断 | 安全 S1 | ✅ 修 | `android/app/src/main/res/xml/backup_rules.xml` + `data_extraction_rules.xml`（三行排除齐全） |
| **F2** | P2 | 安全 S2 | ✅ 修（并入 F1） | 同上（③ journal 行） |
| **F3** | P2 | 安全 S3 | ✅ 修 | `lib/storage/envelope.dart`（`aiKeyLegacy`）+ `lib/storage/storage_service.dart`（`_migrateLegacyAiKey`） |
| **F4** | P2 | 正确性 P2 | ✅ 修（主理人已裁定） | `docs/android/history/decisions.md`（**AD-014**）+ `storage_service.dart`（`_finishCleared` 保留偏好）+ golden 字段豁免 + 钉住用例 |
| **F5** | P2 | 测试 T-P2-1 | ✅ 修（**已获授权写共享 fixture**） | `tools/node_golden/cases/storage_cases.mjs`（桩加故障注入旋钮 + 六条用例）+ `tools/node_golden/fixtures/storage.json`（+6 条）+ `cc_helper_app/test/l1_golden/storage_runner.dart`（`clearJournal` 路由） |
| **F6** | P2 | 测试 T-P2-2 | ✅ 修 | 新增 `cc_helper_app/test/storage/clear_journal_decode_test.dart`（29 例 · 14 类守卫逐条打） |
| **F7** | P2 | 测试 T-P2-3 | ✅ 修 | `docs/android/architecture/development-plan.md` §3 C-1 键表 **一行** + §5 变更记录 **一行** + 头部版本号 |
| **F8** | P3 | 安全 S4 | ✅ 修 | `lib/settings/settings_page.dart`（清空全部确认文案补「对话历史不会被清掉」） |
| **F9** | P3 | 安全 S5 | ✅ 修 | `lib/storage/backup.dart`（`StorageDataClear.onCleared` 回调）+ `lib/settings/data_ops.dart`（注入 `keyStore.clear`；`clearAll` 走适配器） |
| **F10** | P3 | 正确性 P3 组 | ✅ 修（6 子项） | 死代码 / switch 收敛 / 分享取消语义 / SAF 后台写 / `Random.secure`（详见 §9.4） |
| **F11** | P3 | 测试 P3 组 | ✅ 修 | 分支直接用例 / 渲染级降级断言 / SnackBar 失败分支 / 反向断言放宽（详见 §9.5） |

## 9.1 F1/F2 · 安全 P1：备份排除规则同步（三行排除齐全）

### 9.1.1 事实

D-B7-01 键名归一后，密钥的**落盘文件名**随之改变（`FileRawStore` 平铺 `<key>.json`），
而两份排除规则仍只排除**旧名** → **云备份 / 设备迁移会带走明文密钥**（AF-3 / OV-7 破）。
另：journal 文件是 **5 槽明文快照、含 `aiKey` 槽** → 同样是明文密钥载体，**原先完全没排除**。

### 9.1.2 修复（两份规则各扩到 3 行；`cloud-backup` 与 `device-transfer` **同口径**）

**排除清单（安全席复核用）**

| 序 | 排除路径 | 是什么 | 为什么必须排 |
| --- | --- | --- | --- |
| ① | `app_flutter/shelf-life-manager-v1_aikey.json` | **当前**密钥文件（`StorageKeys.aiKey` 新名） | 密钥本体（明文） |
| ② | `app_flutter/shelf-life-manager-v1_ai_key.json` | **旧键名**的密钥文件（批 3~6 落盘残留） | 升级设备上旧文件仍在 → 不排 = 旧密钥被带走；F3 迁移未跑到 / 失败时仍在 → **双保险** |
| ③ | `app_flutter/shelf-life-manager-v1_clear_undo.json` | **清空 undo journal** | 5 槽明文快照，**含 aiKey 槽**（F2） |

**脚本核对（本次实跑）**

```
backup_rules.xml            → 排除条目 3
  shelf-life-manager-v1_aikey.json              | 新密钥名
  shelf-life-manager-v1_ai_key.json              | 旧密钥名(残留)
  shelf-life-manager-v1_clear_undo.json   | journal(含 aiKey 槽)
  三名齐全: True
data_extraction_rules.xml   → 排除条目 6（cloud-backup 3 + device-transfer 3）
  cloud-backup:    3 条 · 三名齐全=True
  device-transfer: 3 条 · 三名齐全=True
```

### 9.1.3 两份 XML 的 diff 原文（安全席复核用）

```diff
diff --git a/cc_helper_app/android/app/src/main/res/xml/backup_rules.xml b/cc_helper_app/android/app/src/main/res/xml/backup_rules.xml
index e93f3cb..139f9f3 100644
--- a/cc_helper_app/android/app/src/main/res/xml/backup_rules.xml
+++ b/cc_helper_app/android/app/src/main/res/xml/backup_rules.xml
@@ -6,15 +6,33 @@
   （AF-3 已核口径：allowBackup 保留，**排除密钥文件**）
 
   ⚠️ 与 res/xml/data_extraction_rules.xml 保持同口径（API 31+ 走后者、≤30 走本文件）：
-    - 密钥文件 = <documents>/shelf-life-manager-v1_ai_key.json
-      = <dataDir>/app_flutter/shelf-life-manager-v1_ai_key.json
-      （键名 = C-1 StorageKeys.aiKey 冻结值；FileRawStore 平铺 <key>.json 命名）
     - domain="root" 对应 Context.getDataDir()，故路径相对于 <dataDir>
     - 【批 3 修正（client-aux-b3 复核发现）】旧规则排除 keys/ 子目录与实际
       落盘路径不符（密钥与信封同目录平铺）——按真实文件名排除。
+
+  ⚠️ **批 7 · D-B7-01 键名归一后必须同步（F1/F2 · 安全 P1）**：
+    密钥键名已与小程序 JS 权威键（ai.KEY_STORAGE）**逐字对齐** → 落盘文件名随之改变。
+    本规则若不同步 → **云备份 / 设备迁移会带走明文密钥**（AF-3 / OV-7 破）。
+    → 现在**三个**敏感文件全部排除：
+
+      ① shelf-life-manager-v1_aikey.json
+         = 当前密钥文件（键名 = StorageKeys.aiKey · 新名）。
+      ② shelf-life-manager-v1_ai_key.json
+         = **旧键名**的密钥文件（批 3~6 期间落盘的残留）。
+         ⚠️ **必须继续排除**：升级设备上旧文件仍在 → 不排除 = 旧密钥被云备份带走。
+         （另见批 7 · F3：启动时把旧名文件**改名迁移**到新名 → 迁移后旧名不再存在；
+           但迁移未跑到 / 失败的设备上旧名仍可能存在 → 排除规则**双保险**。）
+      ③ shelf-life-manager-v1_clear_undo.json
+         = **清空 undo journal**（批 7 · D-221）。
+         ⚠️ **journal 是 5 槽明文快照，含 aiKey 槽** → 同样是明文密钥载体
+         → **必须排除**（F2）。
   ============================================================================
 -->
 <full-backup-content>
-    <!-- 排除密钥文件（AI key 单文件），业务信封数据保留备份 -->
+    <!-- ① 排除密钥文件（当前键名 · AI key 单文件），业务信封数据保留备份 -->
+    <exclude domain="root" path="app_flutter/shelf-life-manager-v1_aikey.json" />
+    <!-- ② 排除旧键名的密钥文件（升级设备残留；批 7 · F3 迁移前仍可能存在） -->
     <exclude domain="root" path="app_flutter/shelf-life-manager-v1_ai_key.json" />
+    <!-- ③ 排除清空 undo journal（5 槽明文快照 · 含 aiKey 槽） -->
+    <exclude domain="root" path="app_flutter/shelf-life-manager-v1_clear_undo.json" />
 </full-backup-content>
diff --git a/cc_helper_app/android/app/src/main/res/xml/data_extraction_rules.xml b/cc_helper_app/android/app/src/main/res/xml/data_extraction_rules.xml
index 1d32d35..d84e5f2 100644
--- a/cc_helper_app/android/app/src/main/res/xml/data_extraction_rules.xml
+++ b/cc_helper_app/android/app/src/main/res/xml/data_extraction_rules.xml
@@ -8,21 +8,46 @@
   ⚠️ 路径口径（与 lib/storage/ 契约冻结同步，batch 2 实现时不得偏离）：
     - 应用文档目录 = path_provider.getApplicationDocumentsPath()
       = Context.getDir("flutter", MODE_PRIVATE) = <dataDir>/app_flutter
-    - 密钥文件 = <documents>/shelf-life-manager-v1_ai_key.json
-      （键名 = C-1 StorageKeys.aiKey 冻结值；FileRawStore 平铺 <key>.json 命名）
     - domain="root" 对应 Context.getDataDir()，故路径相对于 <dataDir>
     - 【批 3 修正（client-aux-b3 复核发现）】旧规则排除 keys/ 子目录与实际
       落盘路径不符（密钥与信封同目录平铺）——按真实文件名排除。
+
+  ⚠️ **批 7 · D-B7-01 键名归一后必须同步（F1/F2 · 安全 P1）**：
+    密钥键名已与小程序 JS 权威键（ai.KEY_STORAGE）**逐字对齐** → 落盘文件名随之改变。
+    本规则若不同步 → **云备份 / 设备到设备迁移会带走明文密钥**（AF-3 / OV-7 破）。
+    → 现在**三个**敏感文件全部排除（**云备份与设备迁移两段同口径**）：
+
+      ① shelf-life-manager-v1_aikey.json
+         = 当前密钥文件（键名 = StorageKeys.aiKey · 新名）。
+      ② shelf-life-manager-v1_ai_key.json
+         = **旧键名**的密钥文件（批 3~6 期间落盘的残留）。
+         ⚠️ **必须继续排除**：升级设备上旧文件仍在 → 不排除 = 旧密钥被迁移/备份带走。
+         （另见批 7 · F3：启动时把旧名文件**改名迁移**到新名 → 迁移后旧名不再存在；
+           但迁移未跑到 / 失败的设备上旧名仍可能存在 → 排除规则**双保险**。）
+      ③ shelf-life-manager-v1_clear_undo.json
+         = **清空 undo journal**（批 7 · D-221）。
+         ⚠️ **journal 是 5 槽明文快照，含 aiKey 槽** → 同样是明文密钥载体
+         → **必须排除**（F2）。
   ============================================================================
 -->
 <data-extraction-rules>
-    <!-- 云备份：排除密钥文件（AI key 单文件），业务信封数据保留备份 -->
+    <!-- 云备份：排除三个敏感文件（密钥 · 旧名密钥残留 · 清空 journal），业务信封数据保留备份 -->
     <cloud-backup>
+        <!-- ① 当前键名的密钥文件（AI key 单文件） -->
+        <exclude domain="root" path="app_flutter/shelf-life-manager-v1_aikey.json" />
+        <!-- ② 旧键名的密钥文件（升级设备残留；批 7 · F3 迁移前仍可能存在） -->
         <exclude domain="root" path="app_flutter/shelf-life-manager-v1_ai_key.json" />
+        <!-- ③ 清空 undo journal（5 槽明文快照 · 含 aiKey 槽） -->
+        <exclude domain="root" path="app_flutter/shelf-life-manager-v1_clear_undo.json" />
     </cloud-backup>
 
-    <!-- 设备到设备迁移：同上口径，排除密钥 -->
+    <!-- 设备到设备迁移：同口径（三名齐全），排除三个敏感文件 -->
     <device-transfer>
+        <!-- ① 当前键名的密钥文件 -->
+        <exclude domain="root" path="app_flutter/shelf-life-manager-v1_aikey.json" />
+        <!-- ② 旧键名的密钥文件（升级设备残留） -->
         <exclude domain="root" path="app_flutter/shelf-life-manager-v1_ai_key.json" />
+        <!-- ③ 清空 undo journal（5 槽明文快照 · 含 aiKey 槽） -->
+        <exclude domain="root" path="app_flutter/shelf-life-manager-v1_clear_undo.json" />
     </device-transfer>
 </data-extraction-rules>
```

## 9.2 F3 · 安全 S3：旧键名密钥文件的**一次性迁移**（保住用户已配密钥）

**落点**：`lib/storage/envelope.dart`（新增 `StorageKeys.aiKeyLegacy` = 旧名）+ `lib/storage/storage_service.dart`（`load()` 前置 `_migrateLegacyAiKey()`）。

**语义**（不是删除，是**改名迁移**）：

| 盘面 | 动作 |
| --- | --- |
| 旧名在 · 新名不在 | **写新名（原子）→ 删旧名** → 用户已配的密钥**保住** |
| 旧名在 · 新名也在 | **保留新名**（当前真相）→ **删旧名残留** |
| 只有新名 | **不动**（幂等 no-op） |
| 写新名失败 | **旧名原样保留**（宁可多留一份，**绝不丢用户密钥**） |

**数据安全（等价于原子改名）**：新名**先**原子落盘（`RawStore.write` = temp + rename）→ 旧名**后**删；
中途崩溃 → **两名都在** → 下次启动走「新名已在」分支 → **只删旧名** → 收敛成一份。
**用户密钥任何时刻都不会丢。**

**防御纵深**：`clearAll` 成功（`_finishCleared`）时**顺带删旧名残留** → 「清空全部 = 密钥真的没了」。
（槽位表**仍是 5 槽** —— 与 JS `CLEAR_SLOTS` 逐字一致，不因清理而扩表。）

**用例**（`test/storage/clear_journal_test.dart` J13，4 条）：迁移 / 新旧都在 / 幂等 / 写失败保留。

## 9.3 F4 · 正确性 P2：清空全部**保留用户偏好**（AD-014 · Android 有意语义）

**主理人裁定**：`_finishCleared` **保留偏好 = Android 有意语义**（清空数据 ≠ 恢复出厂设置；
阈值 / 免打扰 / 到期提醒开关 / 匿名统计 / 连续模式 等**用户配置**不应被静默重置）。

### 9.3.1 AD-014 原文（`docs/android/history/decisions.md` 新增行）

```text
| AD-014 | 2026-11-24 | **清空全部 = 清数据，但**保留**用户偏好**（Android 有意语义 · AD-013 之后的语义裁定）：`clearAll` 清掉四模块数据（物品 / 账目 / 待办 / 体重）、模型密钥与临时态，但**保留**到期提醒阈值、免打扰时段、到期提醒开关、匿名统计、连续模式、今日简报开关等**用户配置**（清空数据 ≠ 恢复出厂设置）。小程序 JS `finishCleared` 会把这些偏好重置为默认值 —— Android **有意不同**：偏好是用户配置而非业务数据，静默重置等于「替用户改了设置」。→ 对应 **golden 字段豁免**（偏好字段不进逐值对照，见 `cc_helper_app/test/l1_golden/storage_runner.dart` 的 `clearJournal` 路由注释），并由 Dart 侧用例**钉住**该行为（`test/storage/clear_journal_test.dart` · J11） | 批 7 · D-B7-01 键名归一后的三审回传（2026-11-24）；**主理人裁定**：「保留偏好 = Android 有意语义」（F4 · 正确性 P2）；依据 OV-6（不可逆操作须写清范围）与 aux-ui §2「数据」组语义 |
```

### 9.3.2 golden **字段豁免**与依据

小程序 JS `finishCleared` 会把偏好重置为默认值，Android **有意不重置** →
两者在**偏好字段**上**有意不同** → 该字段**不进逐值对照**。

- **豁免字段**：主信封的偏好字段（`threshold` / `notify` / `dnd` / `analytics` / `continuousMode`）。
- **依据**：AD-014（2026-11-24 主理人裁定）＋ OV-6（不可逆操作须写清范围：清的是**数据**）。
- **落地位置**：
  - Node 侧：`tools/node_golden/cases/storage_cases.mjs` 的 `clearJournal` 段头注释（「偏好字段不进对照（AD-014）」）；
  - Dart 侧：`cc_helper_app/test/l1_golden/storage_runner.dart` 的 `clearJournal` 路由注释（同款）；
  - 两侧**输出形状一致**（`ok / mainDeleted / status / reason / failures / recoveryRequired / remainingKeys`）→ **逐字可比**。
- **行为由 Dart 侧用例钉住**（不靠豁免蒙混）：`test/storage/clear_journal_test.dart` **J12**
  （阈值 / 提醒开关 / 免打扰 / 匿名统计 全部保留；数据与临时态照清）。
- **变异证据**：把 `threshold` 改回默认值 → **J12 变红**（§9.6 台账 F4 行）。

## 9.4 F10 · 正确性 P3 组（6 子项）

| 子项 | 处理 |
| --- | --- |
| 删死代码 `recoverPendingClear` | ✅ 删除（`load()` 已管启动恢复；`reloadFromDisk()` 兼作运行期恢复口） |
| `DataOps.clearModule` 与 C-8 适配器**重复 switch** | ✅ 收敛为一处：新增 `dispatchModuleClear(service, module)`（`lib/storage/backup.dart`）→ 适配器与设置层**共用**（禁两套漂移） |
| share 通道核 `ShareResult` 取消语义 | ✅ `success`→成功；**`dismissed`→`shareDismissed`（失败）**；`unavailable`→`shareUnavailable`（失败，不猜）。与 SAF 的「取消 = 没成」**同口径** |
| SAF 主线程同步写 → 后台 | ✅ `MainActivity.onActivityResult` 里 `Thread { … }.start()` 写盘 → `runOnUiThread` 回结果（长 JSON 不卡帧）；Kotlin **强制重编通过** |
| `operationId` 弱随机 | ✅ 改 `Random.secure()`（进程级单例）→ 跨进程不撞、不可预测（形状仍照搬 JS 十六进制串；该字段不参与逐值对照） |
| （附带）`DataOps.clearAll` 与适配器重复路径 | ✅ 改为走 `clearer.clearAllDetailed()`（**带完整状态**给可读文案）+ `onCleared` 同步密钥缓存（F9） |

## 9.5 F11 · 测试 P3 组（5 子项）

| 子项 | 落点 |
| --- | --- |
| journal 分支直接用例 | `clear_journal_test.dart` **J11**：快照读失败 `snapshotReadFailed` / 入口读失败 `journalReadFailed` / 回滚写不回 `restoreFailed` / **写失败但读回 OK → 按 journal 回滚** / 提交未确认 `clearUnconfirmed` |
| share / file 通道降级**渲染级**断言 | `data_group_export_test.dart` **S4b**（分享失败、SAF 失败 → **无成功文案** + 就地报错） |
| chat 清空失败 SnackBar 分支 | `chat_clear_history_test.dart` **C5b**（对话键删不掉 → 弹失败提示 + 历史原样保留 + 可见流不变） |
| AUX-AC-14 反向断言放宽 | `chat_clear_history_test.dart` C1：精确串 → **`find.textContaining('对话历史')` 变体不敏感** |
| （附带）F4 偏好钉住 | `clear_journal_test.dart` **J12** |
| （附带）F3 迁移用例 | `clear_journal_test.dart` **J13** |

## 9.6 变异台账（统一修复回流 · 逐条红 · 0 残留）

> 手法同首轮：备份 → 单点变异 → 跑定向测试 → **必须红** → 还原 → `diff` 校验 → 删 `.bak_mut`。

| # | 变异点 | 变红用例 | 结果 |
| --- | --- | --- | --- |
| F6-G1 | `version` 守卫摘掉 | `clear_journal_decode_test.dart` G1 | 🔴 红 |
| F6-G2 | `kind` 守卫摘掉 | G2 | 🔴 红 |
| F6-G3 | `operationId` 守卫摘掉 | G3 | 🔴 红 |
| F6-G4 | `createdAt` 守卫摘掉 | G4 | 🔴 红 |
| F6-G5 | `entries` 非 List 守卫摘掉 | G5 | 🔴 红 |
| F6-G6 | `entries` **长度**守卫摘掉 | G6（4 槽 / 6 槽） | 🔴 红 |
| F6-G7 | `entry` 非 Map 守卫摘掉 | G7 | 🔴 红 |
| F6-G8 | `entry.slot` **名 + 序**守卫摘掉 | G8（名写错 / 顺序错位） | 🔴 红 |
| F6-G10 | `present` **类型**守卫摘掉 | — | 🟡 **绿（不可观测）**，见 §9.6.1 |
| F6-G11/G12 | `value` 存在性守卫摘掉 | G11 / G12 | 🔴 红 |
| F6-G13 | 序列化**往返一致**守卫摘掉 | G13 | 🔴 红 |
| F11-1 | 快照读失败分支（reason 改写） | J11 快照读失败 | 🔴 红 |
| F11-2 | 回滚失败 `restoreFailed` 分支 | J11 回滚写不回 | 🔴 红 |
| F11-3 | 写失败但读回 OK → 回滚分支 | J11 写失败读回 OK | 🔴 红 |
| F11-4 | `clearUnconfirmed` 分支 | J11 提交未确认 | 🔴 红 |
| F11-5 | 入口 journal 读失败分支 | J11 入口读失败 | 🔴 红 |
| F4 | 偏好被重置（违 AD-014） | J12 偏好保留 | 🔴 红 |
| F3-1 | 迁移不删旧名残留 | J13 迁移 | 🔴 红 |
| F3-2 | 迁移不写新名（丢用户密钥） | J13 迁移 ×2 | 🔴 红 |
| F5 | golden `clearJournal` 路由返回错值 | `storage_golden_test.dart`（36 条逐值） | 🔴 红 |
| F9 | 清空全部不同步密钥缓存 | `data_group_clear_test.dart` 密钥缓存 | 🔴 红 |
| F10-c | 分享「取消」当成功 | `export_channels_test.dart` 分享取消 | 🔴 红 |

**收尾**：`find . -name "*.bak_mut" | wc -l` → **0**；24 次还原后 `diff` 全部「还原一致」。

### 9.6.1 F6-G10 的**如实登记**（唯一一条单独变异不可观测的守卫）

`present` 的**类型**守卫（`present is! bool`）与「`value` 存在性」守卫
（`entry.containsKey('value') != present`）在 Dart 里**后者严格覆盖前者**：
`present` 非布尔时，`bool != 非布尔` 恒为真 → **另一条守卫必然先拦下** →
**单独摘掉 `present is! bool` 时，用例仍全绿**（小程序 JS 的两条守卫存在同样的覆盖关系）。

**该用例本身是有鉴别力的**（已实证）：**同时**摘掉 G10 + G11/G12 两条守卫 →
`G10 present 的类型` 两条用例**立刻变红**（实测输出见下）→ 说明用例确实在打这条语义，
只是被兄弟守卫**先拦**了。

```
# 同时摘掉 G10 + G11/G12（实证 G10 用例有鉴别力）
G10 present 的类型 present 是字符串 "true" → null          [E]   ← 变红
G10 present 的类型 present 缺失 → null                     [E]   ← 变红
G11/G12 present 与 value 的一致性 present=false 却带 value → null [E] ← 变红
G11/G12 present 与 value 的一致性 present=true 却没有 value → null [E] ← 变红
```

**处置**：**保留** G10 守卫（与 JS `decodeJournal` 逐条同构；显式优于隐式），
在用例注释与本节登记其**覆盖关系**（不假装「逐条独立可观测」）。

## 9.7 F5 · 共享 golden 扩展（**两侧跑通逐字对照**）

### 9.7.1 共享侧（**本席获授权写**）

- `tools/node_golden/cases/storage_cases.mjs`
  - `wx` 桩加**故障注入旋钮**（`failWriteKeys` / `failRemoveKeys`；**默认全关** → 既有 30 条用例行为**逐字不变**）；
  - 新增 `clearJournal` 路由的**六条用例**（S1~S6）；
  - `clearJournal` 用**独立序号**（`#1..#6`）→ **既有 30 条用例的 id 一字不改**（不给全局计数器重新编号）。
- `tools/node_golden/fixtures/storage.json`：**30 → 36 条**（既有 30 条 **id 与内容逐字未变**，实测核对通过）。
- `cc_helper_app/test/l1_golden/storage_runner.dart`：新增 `map['clearJournal']`（同款开关族 + 同款输出形状）。

### 9.7.2 六条向量的两侧逐字对照（fixture 实跑输出）

| 向量 | 输入 | 期望输出（JS 实跑 = fixture） | Dart 侧 | 对齐 |
| --- | --- | --- | --- | --- |
| `clearJournal#1` | `normal` | `cleared` / `failures:[]` / `remainingKeys:[]` | 同 | ✅ |
| `clearJournal#2` | `mainRemoveFail` | `failed` / `deleteFailed` / `failures:[LS]` | 同 | ✅ |
| `clearJournal#3` | `attachedRemoveFail` | `failed` / `deleteFailed` / `failures:[TODO]` | 同 | ✅ |
| `clearJournal#4` | `journalWriteFail` | `failed` / `journalWriteFailed` / `failures:['journal']` | 同 | ✅ |
| `clearJournal#5` | `journalRemoveFail` | `recoveryRequired` / `journalCleanupFailed` / `failures:['journal']` | 同 | ✅ |
| `clearJournal#6` | `priorJournal` | `failed` / `restored` / `failures:[]` | 同 | ✅ |

### 9.7.3 「S3~S6 静默跑成普通清空」的隐患已消除

首轮 R5 登记**不实**：共享 runner 原先只有 `seededWithExtras` / `failMainRemove` 两个开关，
S3~S6 若直接补进 fixture 会**静默跑成普通清空**（两边都「通过」但没打到分支）。
→ 现在**开关族两侧一一对应**（`scenario` 六值），且每条向量的 `status` / `reason` /
`failures` **各不相同** → **不可能静默跑成普通清空**（变异 `F5` 行已实测：路由返回错值 → 整份 golden 变红）。

## 9.8 F7 · 契约文档版本化回写（文档一行为本）

- **§3 C-1 键表**：密钥键 `shelf-life-manager-v1_ai_key` → `shelf-life-manager-v1_aikey`（**一行**），
  并在该行注明「随 D-B7-01 键名归一回写 + 两份排除规则三名齐全」。
- **§5 变更记录**：新增 **2026-11-24-1** 一行（说明键名回写 + 排除清单 1→3 + AD-014）。
- **头部版本号**：`2026-11-22-1` → `2026-11-24-1`。
- 依据：development-plan.md §3「冻结清单」+「变更契约必须通知消费者并版本化」。

## 9.9 门禁自证（统一修复回流后）

```
$ flutter analyze
No issues found! (ran in 2.5s)

$ dart run tool/scan_bare_colors.dart
结果：✅ 0 违规

$ dart run tool/check_tokens.dart
结果：✅ 71×2 = 142 项逐名逐值一致

$ flutter test test/storage/ test/settings/ test/chat/ test/l1_golden/ \
             test/agent/ test/core_logic/ test/notify/ test/data_center/ test/theme/
00:26 +539: All tests passed!

$ cd android && ./gradlew :app:compileDebugKotlin --offline --rerun-tasks
EXIT=0 · BUILD SUCCESSFUL in 10s
```

- **定向测试**：539 绿（首轮 494 → 本轮 **+45**：decode 守卫 29 + journal 分支 5 + 偏好 1 + 迁移 4
  + 分享语义 2 + 密钥缓存 1 + 渲染级降级 2 + SnackBar 1）。
- **共享 golden**：36 条逐值一致（Node ↔ Dart）。
- **变异**：24 条，**23 条红** + 1 条**如实登记**（F6-G10 · 覆盖关系，见 §9.6.1）；0 残留。

## 9.10 本轮遗留与风险登记（更新）

| # | 项 | 级别 | 事实与出口 |
| --- | --- | --- | --- |
| **R9** | F3 迁移的**写失败**路径下旧名文件仍在 | 低 | 已由**排除规则②**兜底（不备份）+ 下次启动重试迁移；用户密钥**不丢** |
| **R10** | F6-G10 守卫**单独变异不可观测** | 低（已证） | 被 G11/G12 覆盖（§9.6.1）；保留守卫以与 JS 同构；用例有鉴别力已实证 |
| **R11** | 分享通道 `unavailable` 一律报失败 | 低 | 部分平台不回报分享结果 → 界面提示「没能确认分享结果」；**不假报成功**（口径与 SAF 一致）。真机表现由走查确认 |
| **R12** | SAF 后台写线程在 Activity 销毁时可能不回调 | 低 | 进程随之结束 → Dart 调用随进程消失（不留悬空 pending）；正常路径无感 |
| **R13** | `clearUnconfirmed` 在 Dart 需经 `gate.open()` 才能复现 | 低（测试侧） | JS 靠 `recoverPendingClear` 这类**显式恢复口**重试；Dart 的对应口是 `reloadFromDisk()`（设置页「重试」）→ 已如实登记，**不假装**有同等公开 API |
| **R14** | 共享 fixture 已由本席写入 | 低 | **主理人已授权**（F5）；既有 30 条 id 与内容逐字未变（脚本核对）；Node 侧用例生成器同步扩展 |

## 9.11 本轮交付状态

- **F1~F11 全部处理完毕**（含 1 条如实登记的不可观测守卫）；
- **静态检查**：analyze **0**；裸色守卫 **0 违规**；令牌守卫 **71×2 一致**；
- **真实执行**：定向测试 **539 绿**；共享 golden **36 条逐字一致**；Kotlin **强制重编通过**；
- **变异**：24 条（23 红 + 1 登记）；**0 残留**；
- **未做**（同首轮）：设备走查 / 全套测试 / git commit / AVD / 依赖变更。
