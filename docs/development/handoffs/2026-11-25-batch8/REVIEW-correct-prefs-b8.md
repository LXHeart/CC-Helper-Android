# REVIEW-correct-prefs-b8 · D-B8-02 正确性复核（独立席）

> 席位：一条龙·批 8 交付门 · 正确性审查（只读 · 独立上下文 · **不采信** `DELIVERY-prefs-b8.md` 结论）。
> 对象：D-B8-02「清空全部后冷启动重置存储偏好（AD-014 跨重启失效）」（P2 · fix-attempt-1）。
> 基线：`HEAD 19cceb7` + 工作区未提交改动（批 8 多席并存；`storage_service.dart` 的 diff 含 D-B7-02 `changeScope` hunk，仅作上下文）。
> **结论：通过（0 阻断）**。修复落点、临界区、顺序、失败语义、不变量与禁改面均成立；5 处跨层期望调整**必要**，其中 4 处**加强**、1 处（golden runner）本身不再捕获旧缺陷但由 J1/J12/S1 承载，总覆盖面未降。另有 3 条观察 + 1 项需补证（真机复验，非本席范围）。

## 0. 冻结核对（开始 / 结束各一次）

```
git diff -- <6 文件> | shasum -a 256
8a8718ffe80b2a641d55ff31da590e983a0388fc3a59ab784df9673acde3c722  -
```

- 开始（本席复核前）：✅ 与派发值一致。
- **结束核对期间命中两次并发变异（非本席所为；同一测试有效性席按派发 §二.2 的变异抽验在用）**：
  1. 08:50 —— `final prefsWritten = await _writePrefs();` 被临时替换为
     `final prefsWritten = false; // MUTATION-D-B8-TEST-M1R`（「删重写调用」）；08:50:48 还原。
  2. 08:52 —— 同一行被临时替换为「**用默认值重写**」的内联 `rawStore.write`（阈值 7、
     `deviceId: 'mutant-default-device'`，标记 `MUTATION-D-B8-TEST-M2R`）；本席轮询约 20 秒后确认还原。
  两次窗口内文件仅该行不同，其余逐字一致；**本席未参与变异、未在窗口内跑测试**。
- **最终核对（还原态）**：✅ `sha256(storage_service.dart) = f8b812d1…f4907`，与
  `DELIVERY-prefs-b8.md §五` 的变异前备份 `/tmp/dbb802_storage_service.fixed.dart` **逐字一致**
  （`cmp` 无差异、`grep MUTATION` 无命中）→ 6 文件 `git diff` 哈希**恢复为 `8a8718ff…c722`**。
  （该变异属测试有效性席的取证物；其「变异→红→还原」结论由该席登记，本席只核冻结面。）
- **本席未改任何业务/测试文件**；定向 23/23 绿是在未变异内容上取得的（变异态下 J1/J12 必然红）。
- 本席只写本报告；未 `git commit`；未碰设备/模拟器；未再委派。

## 1. 根因复核（**成立**，逐点对上行号）

| 缺陷/派发所述 | 代码事实 | 结论 |
| --- | --- | --- |
| `clearSlots` 含 `ClearSlot('prefs', prefsShadow)`（:111） | `storage_service.dart:111` `ClearSlot('prefs', StorageKeys.prefsShadow)`；第 ⑤ 步逐槽删除 `:1104-1112` 确实把它删掉 | ✅ |
| `_finishCleared` 未重写影子 | 修复前函数体只有 `setDB` / 临时态归零 / `gate.remember` 5 槽 / 删旧键名密钥 / `gate.open`，**无 `_writePrefs`**（`git show HEAD:...` 核对） | ✅ |
| 冷启动 `fresh` 回落默认 | `_loadNow`：`:627` 读 prefs；主键 absent → `fresh` 分支 `:724-748`；`threshold: _validThreshold(prefs['threshold'])`（`:732`；null→7，`:1581-1584`）；`deviceId: coreTruthy(prefs['deviceId']) ? … : _newDeviceId()`（`:740`） | ✅ 主键与 prefs 均 absent 时 → 7 + 新 deviceId，与设备现象逐项吻合 |
| J12 只断言内存 → 假绿 | 修复前 J12 仅 `expect(getDB()![...])`，无「落盘 → 重载」断言 | ✅ |

> 注：缺陷文件写的 `:720-740` 是修复前语境行号；当前文件为 `:724-748`，内容一致。

## 2. 修复正确性

### 2.1 `_writePrefs()` 改 `Future<bool>`（`:858-871`）

- `:860` 直接 `return await rawStore.write(StorageKeys2.prefs, …)`；除返回值外**逐字等价**（未改写入内容、未改调用时机、未加 try/catch）。
- 全仓 grep：调用点仅 3 处，其中 2 处为既有 —— `:779`（`_recoverCorrupted`）、`:839`（`save()`），形式均为 `await _writePrefs();` **丢弃返回值** → **语义零变化**；`save()` 仍「主键成功即算成功」（未改，属既有语义，非本修复引入）。第 3 处即新增 `:1389`。
- 私有方法，无 override / 接口面；`unnecessary_await_in_return` 未在本仓 lint 集合启用（`analysis_options.yaml` + `flutter_lints 6.0.0`），不产生静态问题。

### 2.2 临界区 / 顺序（`:1372-1407`）

- **同一写队列临界区内**：`_finishCleared` 仅由 `_clearAllInQueue`（`:1127`，入队于 `:1008` `queue.submit`）与 `_recoverNow`（`:1300`）调用；后者的两个入口 `:1032`（在 `_clearAllInQueue` 内）与 `:613`（启动期，受 `_unresolved=='commit'` 前置，进程内重试才可达）。生产路径 `bootstrap.dart:74-81`、`chat_controller.dart:122-127` 均让 `TodoStore` 与 `StorageService` **共用同一条 `SerialWriteQueue`** → 重写不会与在途写交错。
- **在 `setDB(cleared)` 之后**（`:1372`）、临时态清零之后（`:1373-1374`）→ `_writePrefs` 读到的 `getDB()` 就是刚换的 cleared 库，落盘与内存同源（不另抄影子形状）。
- 临界体内只做**原始 IO**（`rawStore.write/read`），**未嵌套 `queue.submit`** → 不触发队列纪律 ⑤ 的死锁面。
- 顺序：5 槽删除 + journal 删除（提交）→ 重写影子（`:1389`）→ 删旧键名密钥（`:1406`）→ `gate.open()`（`:1407`）→ 返回 `ok:true`。即「数据确实清掉」先成立，偏好恢复随后补齐，符合 AD-014「清数据 ≠ 恢复出厂」。

### 2.3 gate 语义 / 失败语义

- **gate**：重写发生在 `committing` 阶段内，写完才 `gate.open()`；失败分支同样走到 `:1407` 开闸 → 不出现「清空成功后 gate 卡死」。
- **写失败**（`prefsWritten == false`，`:1399-1403`）：**仍返回 `ok:true / status:'cleared'`**（`:1408-1413` 未改），只 `lastWarn = '保存失败: storageWriteFailed'` —— 与 `save()` 的 quiet 失败同口径（`:832`），**不谎报清空失败**，成立。
- **异常面**：`_writePrefs` 无 try/catch；`FileRawStore.write` 内部 catch 全部异常并返回 false（`file_raw_store.dart:68-83`），`FakeRawStore` 同 → **不存在吞异常/抛出逃逸**的实际通道。
- **留痕偏弱（观察 O2）**：`lastWarn` 生产代码无消费者（仅 `test/l1_golden/storage_runner.dart:270` 探针读取），用户不可见；失败时盘上 prefs 缺席 → 下次冷启动偏好仍回落默认，即缺陷要求 #1 的「重载后不得丢偏好」在**写失败分支**并不成立（只能靠后续成功 `save()` 补写）。本派发 §一.2 的问法（「清空仍成功但不谎报」）成立；硬保证需重试或把影子写入前置到提交前（代价是把清空成败绑到偏好写入）→ 需主理人裁量，标**需补证**。

## 3. 不变量

- **CLEAR_SLOTS 槽位协议未动**：`:109-115` 逐字未改，仍删 `prefs`（数据确实清掉），journal 的 5 槽顺序/契约不变。
- **journal 快照/回滚/恢复未动**：`_buildClearJournal` / `decodeClearJournal` / `_rememberClearJournal` / `_matchesClearEntry` / `_restoreClearJournal` / `_recoverNow` **零 hunk**（`git diff -U0` 的 hunk 只落在 D-B7-02 与偏好重写两簇）。`_removeForClear` 的失败三态与 `failures` 取值均原样。
- **清空失败语义未动**：`_pending`、`_finishRestored`、所有 `ok:false` 分支无改动；`ok:true` 仍只在真正提交完成后返回。
- **无新依赖/新原语**：`pubspec.yaml` 未动（`git status` 无 pubspec / android 目录改动）；复用既有 `rawStore.write` 与既有写队列。`change_signal.dart` 的新 import 属 D-B7-02，非本修复。
- **不复活数据**：影子只写 8 个偏好/临时态字段（`:860-870`），**不含 items/weights/ledger**；J1/J12/S1 均断言影子里无 `items`。

## 4. 5 处跨层期望调整（必要性与强度，逐处）

判定口径（派发 §一.4）：成功清空后盘面 = **数据键不存在 + prefs 影子存在且只含偏好**（`everAdded=0` / `favHintOff=false` / 无数据）。

1. `test/storage/clear_journal_test.dart:207-220`（用例 **J1 正常清空（删 journal = 提交） 5 槽全清…**）
   原「`store.disk.keys` 为空」→ 5 个数据键逐个 `absent` + **精确剩余集合 `{shelf-life-manager-v1_prefs}`** + 影子无 `items` + `deviceId` 保留。
   **必要**（否则必红）；**加强**（旧断言只有「空」，新断言多了键集合、内容与 deviceId）；**能捕获旧缺陷**（未重写时集合为空 → 红）。
2. `test/settings/data_group_clear_test.dart:203-217`（D4 widget 用例）
   `prefs` 由 `isFalse` → `isTrue` + `everAdded=0` + `favHintOff=false` + 无 `items`。
   **必要**；断言从「键不存在」迁移到「键存在且内容正确」，**未降低意图**；可捕获「不重写」与「临时态未归零」。该用例种子阈值为默认 7（`_envelope` :44），本就不具备区分「用默认值重写」的能力 → 由 J12/S1 补位（见 O1 之外的覆盖说明）。
3. `test/storage/storage_export_clear_queue_test.dart:469-481`（用例 **清空后 readState=empty + 内存库换库 + 主键已删**）
   同上（`prefs isTrue` + 临时态归零 + 无 items），另保留 main/todo absent 与内存空断言。**必要且未削弱**。
4. `test/l1_golden/storage_journal_baseline_test.dart:147-163`（`_shape`）+ `:172-200`（**S1 正常清空 → cleared；数据键都不剩（只剩偏好影子 · AD-014）**）
   `_shape` **只在 `r.ok && r.status=='cleared'`** 时把 `prefs` 从 `remainingKeys` 移除（失败/回滚仍逐值对照 Node 基线）；S1 同步补 6 条 Dart 侧断言：main/aiKey/todo/corrupted/journal absent、prefs present、`threshold=15`、`deviceId=d-nodebase01`、无 `items`。
   **必要**（否则 S1 的 `remainingKeys: []` 必红）；**整体加强**；**能捕获旧缺陷**（prefs absent → S1 红）。
5. `test/l1_golden/storage_runner.dart:134-141`（`_remainingKeys`），调用点 `:393`（`clearAll` 路由）与 `:458`（`clearJournal` 路由）
   同一豁免条件；失败/回滚场景 `remainingKeys` 仍含 `prefs`，与 fixture 逐值一致（`tools/node_golden/fixtures/storage.json`：`storage/clearJournal#1` 成功 `remainingKeys: []`；`#2/#3/#4` 失败含 `shelf-life-manager-v1_prefs`；`storage/clearAll#13` 成功 `[]`、`#14` 失败含 `prefs`）。
   **必要**（否则金样本对照必红）；**但这一层自身不再能捕获旧缺陷**（prefs 缺席也会被豁免成 `[]` 而与 fixture 匹配）。总覆盖面由 J1/J12/S1 三层承载，故**不构成削弱**；建议在 `_remainingKeys` 注释里显式写明「prefs 存在性由 S1/J12 守」，避免后人误当覆盖。
   **共享 fixture `tools/node_golden/fixtures/storage.json` 未动** ✅（`git status` 的 `tools/node_golden/` 改动只有 README、`export_golden.mjs` 与 kinship 新文件，属他席）。

**断言未降低的总体判定**：5 处全部由「整键不存在」细化为「数据键逐个不存在 + 影子存在且只含偏好」；J1/S1/runner 的键集合断言仍能抓到「多出/少掉任何键」。

## 5. 禁改面

冻结 diff 仅 6 文件；偏好两簇 hunk（`:855-870`、`:1344-1403`）**未触碰** `lib/ai/*`、`lib/agent/serial_send_queue.dart`、kit、`lib/data_center/**`、`lib/settings/**` 业务代码、`pubspec.*`、`android/`。
（工作区其他批 8 改动属他席，不在本席判定范围；`docs/android/**` 的改动亦非本席。）

## 6. 定向测试（已跑 · 单进程）

```
cd cc_helper_app && flutter test test/storage/clear_journal_test.dart --reporter expanded
→ 00:00 +23: All tests passed!   （J1…J13，含新 J12 重载用例）
```

- 新用例名：`J12 · F4 清空全部保留用户偏好（AD-014 · Android 有意语义） > D-B8-02 · 清空后冷启动重载仍保留偏好（落盘面 · 非默认阈值 + deviceId 不变）`（`clear_journal_test.dart:639`）。
- 其跨重启语义成立：**新 `StorageService` 对同一 `FakeRawStore` 调 `load()`**（`:665-666`），真实读盘而非内存；逐值断言 threshold=30 / notify=false / dnd=true / analytics=false / continuousMode=false / deviceId=`d-b8-seed`（`:669-674`），并断言 items/ledger/weights 空、临时态归零、密钥槽与主键不存在（`:676-684`）。静态推演：删掉 `:1389` 的重写后该用例必红（`_loadNow` 走 `fresh` → 7/新 deviceId）。
- 未跑全量 / `analyze` / golden / mutation（按派发归主理人与测试有效性席）；未碰设备。

## 7. 发现清单

| # | 级别 | 内容 | 位置 |
| --- | --- | --- | --- |
| O1 | 观察（非阻断） | 成功分支的回读 + `gate.remember` **实际无效**：`gate.open()` 会 `_views.clear()`（`maintenance_gate.dart:130-133`），且 `gate.view` 生产无消费者（只有 `test/core_logic/storage_layer_test.dart:123`）→ 回读结果不参与任何判定；若 write 报成功而回读 absent 也不留痕。注释「已确认读视图」易误读。失败判定仍以 write 返回值，**不影响正确性**；建议删掉该回读或改成真正的校验留痕。 | `storage_service.dart:1390-1398` |
| O2 | 残余风险（需补证 / 主理人裁量） | 影子重写失败时清空仍 `ok:true`，盘上 prefs 缺席 → 下次冷启动偏好回落默认；「重载后不得丢偏好」在该分支不成立（仅能靠后续成功 `save()` 补写）。与「不谎报清空失败」口径相容，但硬保证需重试或前置提交顺序；且该分支**无专门用例**（DELIVERY §七亦自认缺口）。 | `storage_service.dart:1399-1403` |
| O3 | 文档口径（非阻断） | DELIVERY §2.1 称 `_finishCleared` 也是「启动恢复路径」的收口点：实际启动期 `_recoverNow` 到 `_finishCleared` 要求内存 `_unresolved=='commit'`（`:1116`/`:1291`），新进程 `_unresolved=''`（`:1429`）**不可达**，仅进程内重试可达。本修复在该路径上仍正确（内存库已存在），只是描述过宽。 | `storage_service.dart:1300` / `:1429` |
| C1 | 需补证（范围外） | 真机「阈值 30 → 清空 → force-stop 冷启动 → 仍 30 且 deviceId 不变、`_prefs.json` 仍在」未复跑（本席不碰设备，派发明确归主理人）。夹具级跨重启已由 J12 覆盖。 | `docs/testing/defects/D-B8-02-…md:20` |

无阻断项。无「为过测而放宽」的证据：唯一放宽点（golden `remainingKeys` 豁免）被 S1 的 6 条硬断言与 J12 的重载断言对冲。

## 8. 结论

D-B8-02 的修复**成立且最小**：根因行号复核一致；`_writePrefs` 返回值改造对两个既有调用点语义零影响；影子重写在**同一写队列临界区内、`setDB` 之后、`gate.open` 之前**完成，失败不谎报清空失败；CLEAR_SLOTS / journal / 失败语义 / 依赖均未动；5 处跨层期望调整均必要且未降低总覆盖面；禁改面守住；定向 `clear_journal_test.dart` **23/23 绿**；冻结 sha256 开始与最终核对均为 `8a8718ff…c722`（中途一次并发测试席的变异注入 `MUTATION-D-B8-TEST-M1R` 已还原，见 §0）。
**放行**到设备复验与合入门；O1 可随手清理，O2 建议主理人明确取舍（是否要为「影子写失败」补一条分支用例 / 重试）。
