# DELIVERY-prefs-b8 · 批 8 交付门缺陷修复（D-B8-02 清空全部后冷启动重置存储偏好）

> 交付席：客户端实现席 **client-b8-prefs**（`fused-android-client`）· 2026-11-25。
> 缺陷：`docs/testing/defects/D-B8-02-clearall-prefs-reset-on-restart.md`（P2 · 修复轮次 **fix-attempt-1**）。
> 基线：HEAD `19cceb7` + 工作区既有未提交改动（D-B7-02 的 `change_signal` 等 —— **本席未碰**）。
> 状态：**根因复核成立**（代码 + 运行时双证）→ 最小修复落地；
> 新增 **3 条**定向用例（跨重启 2 + 写失败分支 1）+ **5 处跨层期望同步**；
> **全量 680 测试绿**（基线 677 + 本席 3）；`flutter analyze` **0**；
> 变异 **3 条逐条红 + 还原 0 残留**（含测试有效性席 M4「写失败谎报」**由存活转红**）。
> **未做**：设备复验（简报「不碰设备」→ 由主理人执行，步骤见 §七）；
> **不签独立 QA 结论**（本席只报实现 + 自测 + 变异证据）。
>
> ⚠️ **第二轮（测试有效性席复核后 · 只改测试）**：见 **§十 附记**。
> **已登记遗留风险**：影子**写失败**时重载会回落默认（AC 该子句**不满足**）→ §十.4。

---

## 一、根因复核（**成立**，与缺陷文件所述完全一致）

### 1.1 代码定位（逐条核对）

| 缺陷文件所述 | 实际代码 | 结论 |
| --- | --- | --- |
| `clearSlots` 含 `ClearSlot('prefs', prefsShadow)`（:111） | `storage_service.dart:111` `ClearSlot('prefs', StorageKeys.prefsShadow)` | ✅ 属实 |
| 清空删除影子文件 | `_clearAllInQueue` 第 ⑤ 步（:1102-1109）**逐槽删除** `clearSlots` 全部 5 槽 → `prefs` 影子**被删** | ✅ 属实 |
| `_finishCleared()`（:1341-1381）只把偏好从内存 db 拷进新库、**未重写影子** | 修复前 `_finishCleared`：`setDB(cleared)` + `everAdded=0` + `favHintOff=false` + `gate.remember(...)` → **全程无 `_writePrefs()`** | ✅ 属实 |
| 冷启动 `_loadNow()` 在 main/prefs 均 absent 时走 `fresh` 分支（:720-740）→ 偏好回落默认 | `_loadNow` 第 ③ 分支判定 `parsed is Map && parsed['items'] is List` 不成立 → 落到 `fresh` 分支：`threshold: _validThreshold(prefs['threshold'])`（null → **7**）、`notify/dnd/analytics/continuousMode` 全部取默认、`deviceId: coreTruthy(prefs['deviceId']) ? … : _newDeviceId()` → **重生** | ✅ 属实 |
| J12 只断言清空后**内存**值 → 假绿 | J12 原用例只 `expect(getDB()![...])`，**没有任何「落盘 → 重载」断言** | ✅ 属实 |

### 1.2 运行时实证（修复前，探针实测）

修复前用临时探针（已删除）跑「阈值 30 / notify=false / dnd=true / analytics=false /
continuousMode=false / deviceId=`d-b8-seed` → `clearAll()` → **新建 service 对同一
`FakeRawStore` `load()`**」：

```
PROBE clear.ok=true diskAfterClear=[]
PROBE reloaded threshold=7 notify=true dnd=false analytics=true continuousMode=true deviceId=d-f0e9b20e
```

- `diskAfterClear=[]` → **主键与偏好影子都被删净**（磁盘全空）；
- 重载后**六项偏好全部回落默认**、`deviceId` 由 `d-b8-seed` 重生为 `d-f0e9b20e`
  → 与设备走查记录（阈值 30→7、deviceId 重生）**逐项吻合**。
- 新增用例在修复前实测**红**：`Expected: <30> Actual: <7>`（阈值先红）。

> 证据等级：**代码级 + 运行时**（自动化夹具 `FakeRawStore`，非真机）。
> **真机复验 NOT-RUN**（简报「不碰设备」）→ 见 §七。

---

## 二、修复口径（**最小改动 · 不改协议 · 不新增依赖**）

| # | 口径 | 落点 |
| --- | --- | --- |
| 1 | **清空成功后在同一写队列临界体内把保留的偏好重写为 prefs 影子** → 落盘与内存一致 | `storage_service.dart` `_finishCleared()` |
| 2 | 重写内容 = `threshold / notify / dnd / analytics / continuousMode / deviceId`（**按 AD-014 保留**）+ `everAdded=0 / favHintOff=false`（**临时态清零**） | 复用**唯一一处**影子形状构造 `_writePrefs()`（不另抄一份 → 不引入第二真相源） |
| 3 | **不改 `CLEAR_SLOTS` 槽位协议**：`clearSlots` 仍删 `prefs`（数据确实清掉）；journal 快照 / 回滚 / 恢复路径**一行未改** | `clearSlots` 与 `_buildClearJournal` / `_restoreClearJournal` 原样 |
| 4 | **不改清空失败语义**：影子写失败**不谎报清空失败**（数据确实清掉了）→ 只按 `save()` 同款口径留痕 `lastWarn`；清空结果仍 `ok=true / status='cleared'` | `_finishCleared()` 失败分支 |
| 5 | **零新增依赖**（`pubspec.*` 未动）、**零新原语**（复用既有 `rawStore.write` + 既有写队列） | — |

### 2.1 为什么重写放在 `_finishCleared()` 里（而不是 `clearAll()` 外层）

- `_finishCleared()` 由 `_clearAllInQueue`（`queue.submit(_clearAllInQueue)`）调用
  → **整个临界段在同一写队列内**（队列纪律 ⑤：临界体内只做原始 IO 与 `setDB`，
  **不再排新任务** → 不死锁）；
- `_finishCleared()` 也是**启动恢复**路径（`_recoverNow` 的 `_unresolved=='commit'` 分支）
  的收口点 → 恢复后同样保证「偏好不丢」；
- 放在此处可让**重写用的库对象就是刚 `setDB` 的 `cleared`**（内存与落盘**同一份值**）。

### 2.2 `_writePrefs()` 返回值改造（**必要的最小配套**）

原签名 `Future<void>`（写成功与否不可见）→ 改为 `Future<bool>`（**返回影子是否真落盘**），
供 `_finishCleared()` 判成败并留痕。两个既有调用点（`save()` / `_recoverCorrupted()`）
**只 `await` 不取值 → 行为零变化**（`save()` 仍是「主键成功即算成功」的既有语义，未改）。

---

## 三、改动文件清单（行号级；**全部未提交**）

> 本席**不 git commit**（简报 §一），提交由主理人执行。
> **未碰**：`lib/ai/*`、`lib/agent/**`、`lib/settings/**`、`lib/data_center/**`、
> `lib/core_logic/**`、`android/`、`pubspec.*`、`miniprogram/`、`tools/node_golden/fixtures/**`、
> `docs/`（除本报告）、`test/agent/**`、`test/ai/**`、`test/data_center/**`。

### 3.1 `cc_helper_app/lib/storage/storage_service.dart`（**改**）

> ⚠️ 该文件开工前**已含他席未提交改动**（D-B7-02 `change_signal`）→ 下表**只列本席的两处**。

| 位置 | 内容 |
| --- | --- |
| 856-869 | `_writePrefs()`：返回类型 `Future<void>` → **`Future<bool>`**（返回影子是否真落盘）+ 注释补「D-B8-02：清空后重写影子要判成败」 |
| 1338-1348 | `_finishCleared()` 文档注释补一段 **AD-014 与 JS 的有意差异**（JS `finishCleared` 重置偏好为默认；Android 保留偏好 → 必须重写影子） |
| 1380-1403 | `_finishCleared()` **新增偏好影子重写**：`final prefsWritten = await _writePrefs();`（同一写队列临界体内）→ 成功则把 gate 的**已确认读视图**从 `absent` 改成 `present`（回读盘面为准）；失败则 `lastWarn = '保存失败: storageWriteFailed'`（**不谎报清空失败**） |

> 重写顺序：`setDB(cleared)` → `everAdded=0 / favHintOff=false` → **重写影子** →
> `gate.open()`。影子内容取自 `getDB()`（= 刚 `setDB` 的 `cleared`）→ **落盘与内存一致**。

### 3.2 测试（**新增 1 条 + 跨层期望同步 5 处**；第二轮再加 2 条 + 改写 1 条 → 见 §十）

| 文件 | 性质 | 内容 |
| --- | --- | --- |
| `cc_helper_app/test/storage/clear_journal_test.dart` | **新增 1 条**（J12 组，第一轮 :639-680；**第二轮改写加强 + 新增 2 条 → :645-864**，见 §十） | `D-B8-02 · 清空后冷启动重载仍保留偏好`：清空前设**非默认** threshold=30 / notify=false / dnd=true / analytics=false / continuousMode=false + `deviceId='d-b8-seed'`（+ 预置密钥槽）→ `clearAll()` → **新建 service 对同一 `FakeRawStore` `load()`** → 逐值断言：阈值 30、四个布尔、deviceId 不变；items/weights/ledgerEntries 仍空；`everAdded=0` / `favHintOff=false`；**密钥槽不存在**；主键不存在 |
| `cc_helper_app/test/storage/clear_journal_test.dart` | **期望同步**（J1，:202-227） | 原断言「盘上什么都不剩」→ 改为：主键/待办/密钥/损坏副本/**journal** 全部不存在（逐键断言）+ **唯一剩下的是偏好影子**（只含偏好、**不含数据**、保留 deviceId） |
| `cc_helper_app/test/l1_golden/storage_runner.dart` | **期望同步**（:118-146 新增 `_remainingKeys`；:393 / :458 改用；:424 注释） | `clearAll` / `clearJournal` 两条路由的 `remainingKeys`：**只在「清空成功」这一条路径上**豁免 `prefs` 影子键（AD-014 与 JS 的**有意差异**：Android 成功后保留偏好影子；JS 不保留）。**失败/回滚路径仍与 Node 基线逐值对照**（不削弱覆盖面）。**共享 fixture `tools/node_golden/fixtures/storage.json` 未动**（tools 席单写） |
| `cc_helper_app/test/l1_golden/storage_journal_baseline_test.dart` | **期望同步 + 补强**（:136-156 `_shape`；:172-203 S1；:28-41 文件头） | `_shape` 同款条件豁免；S1 由「盘上什么都不剩」改为「**数据键**都不剩（只剩偏好影子）」，并**补 6 条 Dart 侧断言**（主键/密钥/待办/损坏副本/journal 不存在 + 影子存在且保留阈值与 deviceId、不含 items） |
| `cc_helper_app/test/settings/data_group_clear_test.dart` | **期望同步**（:191-218） | D4 原断言「偏好键被清空」→ 改为：主键/待办/密钥/损坏副本/journal 不存在 + **偏好影子存在**（只含偏好、**临时态归零** `everAdded=0` / `favHintOff=false`、不含 items） |
| `cc_helper_app/test/storage/storage_export_clear_queue_test.dart` | **期望同步**（:454-479） | 同款：`prefs` 键由「不存在」改为「**存在**（只含偏好、临时态归零、不含数据）」 |

> ⚠️ **为什么必须同步这 5 处**：本修复让「成功清空后的盘面」多了一个**只含偏好的影子键**
> ——凡是断言「清空后盘面」的层都会变红（quality.md：同一行为口径变更时，
> 覆盖该场景的各层测试**同步修订**，否则产出假红/假绿）。
> **断言强度未被削弱**：5 处全部从「整键不存在」细化为「**数据键逐个不存在** +
> **影子键存在且只含偏好（临时态归零、不含数据）**」。

---

## 四、测试与静态检查（**实测**）

| 项 | 命令 | 结果 |
| --- | --- | --- |
| **定向**（简报指定 + 相关层） | `flutter test test/storage/clear_journal_test.dart test/l1_golden/storage_journal_baseline_test.dart test/l1_golden/storage_golden_test.dart` | ✅ **32 条全绿** |
| **定向**（清空相关全量） | `flutter test test/storage/clear_journal_test.dart test/storage/storage_export_clear_queue_test.dart test/settings/data_group_clear_test.dart test/l1_golden/storage_golden_test.dart test/l1_golden/storage_journal_baseline_test.dart` | ✅ **50 条全绿** |
| **静态检查** | `flutter analyze` | ✅ **No issues found!**（0） |
| **全量回归**（证明「既有 677 不削弱」） | `flutter test` | ✅ **678 条全绿**（基线 **677** + 本席 **1**） |

> ⚠️ **本表为第一轮口径**；测试有效性席复核后的补测轮（用例 +2、全量 **680**、变异 3 条）
> 见 **§十 附记**。

> 简报里提到的 `test/storage/clear_all_test.dart` **本仓不存在**（`test/storage/` 实有
> `clear_journal_decode_test.dart` / `clear_journal_test.dart` / `data_clear_module_test.dart` /
> `queue_exclusive_test.dart` / `storage_export_clear_queue_test.dart` / `storage_reload_test.dart`）
> → 已用**等价覆盖**的 `clear_journal_test.dart`（含 J1~J13 全协议分支）替代。

---

## 五、变异台账（**1 条 · 红 · 还原 0 残留**）

| # | 变异 | 改哪 | 期望 | 实测 | 红了哪条 |
| --- | --- | --- | --- | --- | --- |
| **M1** | **删掉偏好影子重写调用**（`final prefsWritten = await _writePrefs();` → `final prefsWritten = false;`） | `storage_service.dart:1389` | 红 | **红（2 条）** | ① `J12 · D-B8-02 · 清空后冷启动重载仍保留偏好`（`Expected: <30> Actual: <7>`）② `J1 正常清空（删 journal = 提交）`（盘面少了偏好影子） |

**还原校验（0 残留）**：

| 项 | 还原前（变异态） | 还原后 | 结论 |
| --- | --- | --- | --- |
| `sha256(lib/storage/storage_service.dart)` | 与下表不同 | `f8b812d19f04b15083d1c533b54374045b038c09824761efc4fa6d0bc56f4907` | ✅ **与变异前逐字一致** |
| `diff` vs 变异前备份 | — | **0 行差异**（`diff` 退出码 0） | ✅ **0 残留** |
| 变异标记残留 | `MUTATION-D-B8-02` 注释 | `grep MUTATION` → **无命中** | ✅ **0 残留** |
| 还原态复跑 | — | 定向 50 条 **全绿**；`flutter analyze` **0**；全量 **678 绿** | ✅ |

---

## 六、影响范围

| 受影响面 | 影响 |
| --- | --- |
| `lib/storage/storage_service.dart` `_finishCleared()` | **成功清空后**多写一个 prefs 影子键（内容 = 保留的偏好 + 清零的临时态）；清空结果语义、槽位协议、journal 协议、失败/回滚/恢复路径**均未变** |
| `_writePrefs()` 返回类型 | `Future<void>` → `Future<bool>`；两个既有调用点**行为零变化** |
| `lib/settings/**` / `lib/data_center/**` / `lib/agent/**` / `lib/ai/**` / `lib/core_logic/**` | **零改动** |
| 依赖 | **零新增**（`pubspec.*` 未动） |
| 设备/模拟器 | **未碰**（未启动、未安装、未 force-stop） |
| Git | **未 commit**（工作区与 data-b8 / kit-b8 / parser-b8 / D-B7 并存） |

---

## 七、未覆盖项与风险（如实登记）

| 项 | 状态 | 说明 |
| --- | --- | --- |
| **真机复验「30 → 清空 → force-stop 冷启动 → 仍 30」** | **NOT-RUN** | 简报「不碰设备」→ 由主理人 / QA 执行。建议：重建 → 装包 → 设置里阈值改 30 → 清空全部 → 确认 → force-stop → 冷启动 → 阈值仍 30 且 `deviceId` 未变、`_prefs.json` 仍在 |
| **`_prefs.json` 的**真机**落盘时序**（影子写与主键删的先后） | **未验（仅夹具级）** | `FakeRawStore` 不模拟真机文件系统的原子性；真机 `RawStore.write` 为 temp+rename（既有实现，本席未改） |
| **影子写失败**（磁盘满 / 权限）时的用户可见语义 | **已实现但未端到端验** | 失败 → 清空仍报成功（数据确实清掉了）+ `lastWarn` 留痕；**偏好会在下次成功保存时补写**（`_writePrefs` 在 `save()` 成功路径也会调）。未做「写失败后重启」的端到端用例（夹具级可注入，本席**未新增**该分支用例 → **缺口**） |
| **Node 金样本对齐** | **有意差异（已登记）** | Android 成功清空后**保留偏好影子键**，JS 不保留 → `remainingKeys` 在**成功清空这一条路径上**豁免 `prefs` 键；失败/回滚路径**仍逐值对照**。**共享 fixture 未改**（tools 席单写）；若 tools 席要新增 `remainingKeys` 口径，请在 fixture 侧对齐同一豁免 |
| **`docs/testing/cycles/2026-11-25-batch8/RESULTS.md` 登记 D-B8-02** | **待登记** | 属测试/裁决口径，本席不代签 |
| **AD-014 决策行是否要补记「影子键重写」** | **待主理人裁定** | `docs/android/history/decisions.md` 的 AD-014 行描述的是「保留用户偏好」语义，未提「落盘重写」；该文档**不在本席可写范围**（简报禁改其它 docs） |
| **独立 QA 结论** | **不签** | 本席是实现席；验收由 QA / 裁决席出 |

---

## 八、产物路径

| 产物 | 路径 |
| --- | --- |
| **修复**（偏好影子重写） | `/Users/LXH/claude/CC-Helper-Android/cc_helper_app/lib/storage/storage_service.dart`（`_writePrefs` :856-869；`_finishCleared` :1338-1348 注释、:1380-1403 重写） |
| **新增用例**（D-B8-02 冷启动重载 · **第二轮已扩为 3 条**） | `/Users/LXH/claude/CC-Helper-Android/cc_helper_app/test/storage/clear_journal_test.dart`（第一轮 :639-680；**第二轮 :645-864**） |
| **期望同步**（J1） | `/Users/LXH/claude/CC-Helper-Android/cc_helper_app/test/storage/clear_journal_test.dart`（:202-227） |
| **期望同步**（金样本路由） | `/Users/LXH/claude/CC-Helper-Android/cc_helper_app/test/l1_golden/storage_runner.dart`（:118-146 / :393 / :424 / :458） |
| **期望同步 + 补强**（journal 基线） | `/Users/LXH/claude/CC-Helper-Android/cc_helper_app/test/l1_golden/storage_journal_baseline_test.dart`（:28-41 / :136-156 / :172-203） |
| **期望同步**（设置页数据组） | `/Users/LXH/claude/CC-Helper-Android/cc_helper_app/test/settings/data_group_clear_test.dart`（:191-218） |
| **期望同步**（导出/清空队列） | `/Users/LXH/claude/CC-Helper-Android/cc_helper_app/test/storage/storage_export_clear_queue_test.dart`（:454-479） |
| 变异备份（临时 · 不入库） | `/tmp/dbb802_storage_service.fixed.dart` + `/tmp/dbb802_lib_fixed.dart`（sha256 `f8b812d…f4907`）、`/tmp/dbb802_test_fixed.dart` |
| 本报告 | `/Users/LXH/claude/CC-Helper-Android/docs/development/handoffs/2026-11-25-batch8/DELIVERY-prefs-b8.md` |

---

## 九、回传给主理人

1. **根因成立**（代码 + 运行时双证，探针实测：清空后盘全空 → 冷启动六项偏好全回落默认、
   `deviceId` 重生），与缺陷文件所述逐条吻合。
2. **最小修复**：成功清空后**在同一写队列临界体内**把保留的偏好（+ 清零的临时态）
   **重写回 prefs 影子** → 落盘与内存一致；**槽位协议 / 清空失败语义 / 依赖均未动**。
3. **测试**：新增 1 条（D-B8-02 冷启动重载：阈值 30 + deviceId 不变 + 四布尔 + 数据仍空 +
   密钥槽不存在）；**另同步 5 处跨层期望**（J1 / 金样本路由 / journal 基线 / 设置页数据组 /
   导出队列）——凡断言「清空后盘面」的层都要跟着改，**共享 fixture 未动**。
4. **全量 678 绿**（基线 677 + 1）、`flutter analyze` 0；变异 1 条（删重写调用）**红 2 条**，
   还原后 **sha256 一致 + diff 0 残留**。
5. **未做**：真机复验（NOT-RUN，简报不碰设备）→ 建议主理人/QA 重建后走
   「30 → 清空 → force-stop 冷启动 → 仍 30 且 deviceId 未变」。
6. **待登记**：RESULTS.md 的 D-B8-02 条目（测试/裁决口径，本席不代签）；
   AD-014 行是否补记「偏好影子重写」（该文档不在本席可写范围）。
7. **第二轮（测试有效性席复核后 · 只改测试）**：补 2 条 + 改写 1 条 →
   ① 影子**存在**→删→重写（预置非默认影子 + 断言「删/重写」两步可见 + 临时态**非零前置**）；
   ② 影子**缺失**→重写即新建；③ **影子写失败**分支（`ok=true`/`cleared`/留痕/数据键清空）。
   **全量 680 绿**（基线 677 + 本席 3）、`flutter analyze` 0；变异 3 条
   （M1 红 3、**M4 由存活转红**、M5 红 2）→ 还原 0 残留。
   ⚠️ **已登记遗留风险**：影子写失败时重载会回落默认（AC 该子句**不满足**，不声称通过）→ §十.5。

---

## 十、附记 · 测试有效性席复核后的补测轮（**第二轮 · 只改测试 · lib 未动**）

- 触发：`REVIEW-testing-prefs-b8.md`（测试有效性席 **prefs-testing-b8**）结论：
  **正常路径 PASS**，但要求补 **两处测试保真缺口** + 一项可证伪性整改。
- 本轮**只改** `cc_helper_app/test/storage/clear_journal_test.dart`（**唯一改动文件**）；
  **lib 一行未动**（`storage_service.dart` sha256 仍为 `f8b812d1…f4907`，与第一轮一致）；
  **共享夹具 `test/support/fake_raw_store.dart` 未动**（直接用其既有 `failWriteKeys` 夹具）；
  **未 commit**。

### 10.1 复核要求 → 本轮处置（逐条对照）

| # | 复核要求 | 本轮处置 | 落点 |
| --- | --- | --- | --- |
| 1 | **J12 预置 prefs 影子**（非默认 threshold=30 等）→ 覆盖「**影子存在 → 删 → 重写**」，而非仅「缺失 → 删(no-op) → 重写」 | **已做**：主用例预置**非默认影子**（threshold=30 / notify=false / dnd=true / analytics=false / continuousMode=false / deviceId=`d-b8-seed` / everAdded=7 / favHintOff=true）；并**断言「删」与「重写」两步都可见**（`removeLog` 含影子键 + `writeLog` 在清空后含影子键）→ 「删了没重写」无法蒙混 | `clear_journal_test.dart:645-747`（J12① 主用例；断言见 701-704） |
| 2 | **新增 1 条影子写失败分支**用例（`failWriteKeys` 注入）→ `ok=true / status='cleared'` / 数据键不存在 / `lastWarn` 含 `storageWriteFailed`；**注释写明「写失败时重载会回落默认，属已登记残余限制，不在本用例断言为成功」** | **已做**：用既有 `FakeRawStore.failWriteKeys`（**未派生夹具、未改共享夹具**）注入；断言清空语义 + 留痕 + **影子确实没写成**（失败分支被真实触发、不是空跑）+ 5 个数据键不存在；用例内**显式注释**该残余限制，并**只断言「重载不崩」**，**不把「回落默认」断言为成功** | `clear_journal_test.dart:797-864`（J12③；断言见 835-863） |
| 3 | **「临时态归零」改成可证伪**（能造非零前置就造） | **已做（可证伪）**：影子预置 `everAdded=7` / `favHintOff=true` → 装载后 `service.everAdded==7` / `favHintOff==true`（**前置断言**）→ 清空后必须为 `0` / `false`（内存 + **影子内容**两处各断言一次）。另补：**主键体重/账目各 1 条** → 「数据照清」由**空断言**变**非空断言** | 前置 `689-692`；内存归零 `707-709`；影子内容 `712-722`；非空数据断言 `736-739` |
| 4 | 只改 `clear_journal_test.dart`；不改 lib；不 commit | **已守**：本轮唯一改动文件 = `cc_helper_app/test/storage/clear_journal_test.dart`；lib sha256 未变；未 commit | — |
| 5 | 跑定向 + 全量 + analyze；更新本交付的测试节；回传新测试数与命令结果 | **已做**：见 §十.2 / §十.3 | — |

> 附：复核 §7.2 另建议「J12 放 1 条 weight / 1 条 ledger 使数据断言非空」→ **一并采纳**（见上表第 3 行）。
> 复核 §7.3（`gate.remember` 读回视图在 `gate.open()` 前被清 → 该声明不可观测）属**实现观察**，
> 归正确性席；本轮**未改 lib**，故不动。

### 10.2 本轮用例清单（`test/storage/clear_journal_test.dart` · J12 组）

| 用例 | 覆盖 | 前置 → 断言要点 |
| --- | --- | --- |
| **① D-B8-02 · 清空后冷启动重载仍保留偏好**（**改写**，:645-747） | **影子存在 → 删 → 重写**；临时态归零**可证伪**；数据照清**非空** | 预置非默认影子（everAdded=7 / favHintOff=true）+ 体重/账目各 1 条 → 断言前置（30 / 7 / true）→ 清空 → 断言**删+重写都发生** → 临时态归零（内存 + 影子内容）→ **新建 service 冷启动重载** → 六项偏好逐值保留（threshold=30、deviceId 不变）+ 三域归零 + 密钥槽/主键不存在 |
| **② D-B8-02 · 盘上没有偏好影子时清空**（**新增**，:749-795） | **影子缺失 → 删(no-op) → 重写（新建）**（与①互补，不丢原覆盖面） | 不预置影子 → 清空 → 冷启动重载 → 六项偏好逐值保留 + deviceId 不变 + 数据归零 + 密钥槽/主键不存在 |
| **③ D-B8-02 · 偏好影子写失败**（**新增**，:797-864） | **写失败分支**（此前零覆盖 → 复核 M4 变异的存活点） | `failWriteKeys.add('shelf-life-manager-v1_prefs')` → 断言 `ok=true` / `status='cleared'` / `mainDeleted=true` / `lastWarn` 含 `storageWriteFailed` / **影子确实不存在** / 5 个数据键不存在 / 内存偏好照旧 → **只断言「重载不崩」**（`state=='empty'`）；⚠️ 注释写明**写失败时重载会回落默认**（阈值 30→7、deviceId 重生），属**已登记残余限制**，**不在本用例断言为成功** |

### 10.3 变异台账（**第二轮 · 3 条 · 逐条红 · 还原 0 残留**）

> 执行方式：备份 → 改一处 → 跑 `test/storage/clear_journal_test.dart` → `cp` 还原 →
> **sha256 + `diff -q` + `grep MUTATION` 三重校验**（还原后 lib sha256 恒为
> `f8b812d19f04b15083d1c533b54374045b038c09824761efc4fa6d0bc56f4907`）。

| # | 变异 | 改哪 | 期望 | 实测 | 红了哪条 |
| --- | --- | --- | --- | --- | --- |
| **M1** | **删掉偏好影子重写调用**（`await _writePrefs()` → `false`） | `storage_service.dart:1389` | 红 | **红（3 条）** | J1、J12①（影子存在）、J12②（影子缺失） |
| **M4**（复核台账外 · **原先存活**） | **写失败分支谎报清空失败 + 不留痕**（失败分支直接 `return StorageClearResult(ok:false, status:'failed', reason:'prefsRewriteFailed')`） | `storage_service.dart:1399-1403` | 红 | **红（1 条）**（复核时为 **全绿存活**） | **J12③ 写失败分支**（`Expected: true Actual: <false>`）→ **复核 §7.1 的阻断缺口已闭合** |
| **M5** | **临时态不归零**（删 `everAdded = 0; favHintOff = false;` → 影子带清空前值落盘） | `storage_service.dart:1373-1374` | 红 | **红（2 条）** | J12①、J12③（均 `Expected: <0> Actual: <7>`）→ **「临时态归零」由空断言变可证伪**（复核 §二 的空断言项已闭合） |

**还原校验（0 残留）**：3 条逐条还原后 sha256 均 = `f8b812d1…f4907`、`diff -q` 退出码 0、
`grep MUTATION` **0 命中**；还原态定向 **25 条全绿**、`flutter analyze` **0**、全量 **680 绿**。

### 10.4 本轮测试与静态检查（**实测**）

| 项 | 命令 | 结果 |
| --- | --- | --- |
| **定向**（本轮唯一改动文件） | `flutter test test/storage/clear_journal_test.dart` | ✅ **25 条全绿**（第一轮 23 + 本轮 2） |
| **静态检查** | `flutter analyze` | ✅ **No issues found!**（0） |
| **全量回归** | `flutter test` | ✅ **680 条全绿**（基线 **677** + 本席 **3**） |

> **新测试数**：全量 **678 → 680**（本轮 +2 条用例：J12②、J12③；J12① 为改写加强，不计增量）。
> `clear_journal_test.dart` 声明数 **23 → 25**。

### 10.5 已登记遗留风险（**不得声称 AC 全满足**）

| 项 | 状态 | 说明 |
| --- | --- | --- |
| **影子写失败 → 重载回落默认** | **已接受遗留风险（待主理人/裁决登记）** | 缺陷 AC 第 1 条含「失败不得谎报清空失败，但**重载后不得丢偏好**」。当前实现：写失败 → **不谎报**（`ok=true`/`status='cleared'`）+ **留痕**（`lastWarn`），但影子已被删且未重写 → **重载必然回落默认**（阈值 30→7、deviceId 重生）→ **AC 的「重载后不得丢偏好」在写失败这一分支不满足**。<br>本轮按复核 §7.1 方案 1 补了用例（断言前半 + 显式记录该限制），**未把该限制断言为通过**；<br>若后续要满足 AC 字面要求 → 需改实现（保险副本 / 失败重试）+ 再补「失败→重载仍保留」用例。 |
| **真机复验** | **NOT-RUN** | 同 §七（本席不碰设备） |
| **RESULTS.md 登记 D-B8-02 + 本遗留风险** | **待登记** | 属测试/裁决口径，本席不代签 |
