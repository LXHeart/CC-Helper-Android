# DELIVERY-data-b8 · 批 8 缺陷修复交付（client-data-b8）

> 交付席：客户端实现席 **client-data-b8**（`fused-android-client`）· 2026-11-25。
> 基线：`12a6591`（批 7 收口）· **未提交**（本席不 git commit；提交由主理人执行）。
> 范围：`docs/development/handoffs/2026-11-25-batch8/DISPATCH-data-b8.md` §二 / §三
> （**只** D-B7-02 数据中心陈旧计数 + **只** D-B7-03 分享取消文案；含测试与变异台账）。
> 状态：**两个缺陷的实现 + 验收行为全部成立并有测试钉住**；定向测试全绿；
> `flutter analyze` **0**；守卫**双绿**；变异 **8 条逐条红 + 还原 0 残留**。
> 测试数：**本席贡献 630**（基线 607 + 本席新增 **23**：11→16 条数据中心刷新 + 7 条导出反馈）；
> **当前工作区全量 657 绿**（含 client-kit-b8 在飞的 27 条，非本席产物）。
> **设备复验未做**（按简报 §一由主理人执行；复验步骤见 §八）。
>
> ⚠️ **本文档含一次审查回传修订**（批 8 测试有效性审查 REVISE → 补测完成）：
> 见 **§十 审查回传修订**（P2-1 补测 R10/R11/R12 + R13/R14、P3-2 事实澄清、
> P3-3 台账标签更正、P3-6 归因更正、S4-1 注释更正、变异台账 M6~M8）。

---

## 一、已完成范围与缺陷对照

| 缺陷 | 状态 | 落点 |
| --- | --- | --- |
| **D-B7-02（P2）数据中心进程内清空后计数陈旧** | ✅ 修复 + **16** 条用例钉住（R1/R2/R4/R6/R6b/R7×2/R8/R9×2/R10/R11/R12/R13/R14） | 新增 `lib/storage/change_signal.dart`（**变更信号 · 分域**）＋ `lib/storage/storage_service.dart`（**一处发信号**）＋ `lib/data_center/data_center_controller.dart`（**读侧按域订阅**） |
| **D-B7-03（P3）分享取消文案不实** | ✅ 修复 + **7** 条用例钉住（F1/F2·F1b·F3~F7） | `lib/settings/settings_models.dart`（**呈现级三态映射**）＋ `lib/settings/settings_page.dart`（页面改用该映射） |

**根因与修法（一句话）**

- D-B7-02：读侧是 **keepAlive 的 FutureProvider**（riverpod 3.5.0 默认非 autoDispose）→
  导航往返不重建 → 缓存留到冷启动；而**清空动作没有通知读侧**。
  → 修法：**存储层一处发「业务数据变更信号」（带作用域）**，**读侧按域订阅**；
  数据一变，**对应域**的读侧重算（清一个模块只重算那一个模块）。
- D-B7-03：`settings_page._exportFailNote(channel)` **丢弃 reason** →
  `shareDismissed` / `shareUnavailable` / 异常三态被归并成「没能调起来」。
  → 修法：**呈现级映射**（`exportChannelFeedback`）按 reason 分三态；
  **用户取消 = 中性文案 + 不走危险色**（不是错误）。

---

## 二、改动文件清单（行号级）

> 全部改动**未提交**（工作区 diff）；`git status` 见 §九。

### 2.1 `cc_helper_app/lib/storage/change_signal.dart`（**新增 · 74 行**）

| 行号 | 改动 | 理由 |
| --- | --- | --- |
| 25-43 | **新增** `enum StorageChangeScope {expiry, ledger, todo, weight, all}` + `involves(domain)` | **分域刷新**的唯一口径：`all` 涉及所有域；其余只涉及自己 |
| 47-73 | **新增** `class StorageChangeSignal`（`addListener` / `removeListener` / `emit` / `listenerCount`） | **一处发信号、读侧按域订阅**；`emit` **同步**（此刻内存库已是新值 → 读侧重算即拿到新值）；遍历前**拷贝一份**（监听者可能在回调里退订） |

### 2.2 `cc_helper_app/lib/storage/storage_service.dart`（**信号发出侧**）

| 行号 | 改动 | 说明 |
| --- | --- | --- |
| 37 | `import 'change_signal.dart';` | 依赖方向：`storage → storage`（无环） |
| 120-135 | **新增** `StorageChangeScope envelopeKeyScope(String key)` | **只有一处映射**：主信封列表键 → 域（`items→expiry` / `weights→weight` / `ledgerEntries→ledger`；**不认识的键 → 保守 `all`**，宁可多刷不可漏刷） |
| 283-289 | `TodoStore` **新增** `void Function()? onChanged` | 待办写入走 `TodoStore`（**不经 `commit`**）→ 需要独立出口；**可空**（独立使用 `TodoStore` 时无人订阅 → 不误伤） |
| 378-419 | `TodoStore.mutate()`：**信号移到队列临界段之外**发（`if (result['ok'] == true) onChanged?.call();`，第 418 行） | **真写成功才发**（失败 → 不发 → 读侧保持原值）；**临界段外发**（与 `commit` 同款纪律 → 不与在途写交错） |
| 433-440 | `TodoStore.clear()`：删键成功后发信号（第 438 行） | 同上 |
| 473-476 | `StorageService` 构造体：`todoStore.onChanged = () => changeSignal.emit(StorageChangeScope.todo);` | 待办域的变更信号**由 storage 层接上**（读侧不必挨个写路径去通知） |
| 494-497 | **新增** `final StorageChangeSignal changeSignal = StorageChangeSignal();` | 唯一的信号出口 |
| 869-919 | `commit()`：**新增** `StorageChangeScope changeScope = StorageChangeScope.all` 形参；**写成功后** `changeSignal.emit(changeScope)`（第 918 行） | ① **成功才发**（失败/回滚 → 不发 → 数值保持原值）；② 作用域可覆盖 → 模块级清空传**自己那一个域**（分域刷新）；③ 默认 `all` = 对话侧写入（`ledger.add` 等）保守全刷 → **同类陈旧路径一并修好** |
| 993-1009 | `clearAll()`：改为 `await queue.submit(...)` 后判 `result.ok` 再 `emit(all)`（第 1008 行） | 清空全部 = **四域全变** → 全域信号；**失败/待恢复 → 不发** |
| 1460-1487 | `clearEnvelopeCollection(key)`：`commit(..., changeScope: envelopeKeyScope(key))`（第 1481 行） | **分域刷新**的关键落点：清一项 → **只重算那一项** |

### 2.3 `cc_helper_app/lib/data_center/data_center_controller.dart`（**读侧订阅**）

| 行号 | 改动 | 说明 |
| --- | --- | --- |
| 15-22 | 文件头补「读侧刷新（D-B7-02）」口径段 | 根因 / 修法 / 失败不发信号三条纪律写进代码注释 |
| 41 | `import '../storage/change_signal.dart';` | 依赖方向：`data_center → storage`（**不反向**，storage 不依赖 UI 层） |
| 139-193 | **新增** `class DataCenterRevisionNotifier extends Notifier<int>`（145）+ **四个域版本 Provider**（`expiryRevisionProvider` 171 / `ledgerRevisionProvider` 177 / `todoRevisionProvider` 183 / `weightRevisionProvider` 189） | 每个域一个版本号 → **清一个模块只让那一个域重算**；`build()` 里订阅 `session.service.changeSignal`，`ref.onDispose` 退订；**变更不涉及本域 → 不动** |
| 291 / 314 | `expiryListProvider` / `expiryCategoriesProvider` 加 `ref.watch(expiryRevisionProvider)` | 列表侧与计数侧**同域同源** |
| 342 / 365 / 393 / 422 | `ledgerListProvider` / `todoListProvider` / `weightListProvider` / `weightDisplayUnitProvider` 各加对应域的 `ref.watch` | 同上（显示单位也存在信封里 → 跟体重域） |
| 476-524 | **新增** 四个**单域计数** Provider：`expiryCountProvider`(480) / `ledgerCountProvider`(494) / `todoCountProvider`(504) / `weightCountProvider`(514) | **分域的关键**：原先四域计数在**一个** Provider 里 → 清一项就得重算四域；拆开后**其余三域继续用缓存** |
| 527-548 | `dataCenterCountsProvider` 改为**只做汇总**：`ensureReadable` 守卫后 `await ref.watch(<各域计数>.future)` | ① **AUX-AC-10 口径不变**：主信封坏了 → 顶层 `failed('数据中心读取失败')`（域级坏了 → 该域 `count=null, failed=true`，其余域正常）；② 汇总只读各域缓存 → **不触发无谓重读** |

### 2.4 `cc_helper_app/lib/settings/settings_models.dart`（**呈现级三态**）

| 行号 | 改动 | 说明 |
| --- | --- | --- |
| 13-24 | 文件头补「导出反馈口径（D-B7-03）」段 + `import '../storage/backup.dart';` | 通道枚举的出处只有一处（`ExportChannel`） |
| 213-230 | **新增** `class ExportChannelFeedback {text, danger}` | **文案 + 是否告警**两件事绑在一起 → 界面不会只改一半 |
| 232-291 | **新增** `exportChannelFeedback({channel, ok, reason, byteSize})` | **三态可区分**：<br>· 成功 → 现成功文案（含字节数、不含密钥）+ 非告警；<br>· `shareDismissed` → **「已取消分享。备份已生成，可随时再试。」+ `danger=false`**（第 267-272 行）；<br>· `shareUnavailable` → 「没能确认分享结果」+ 告警（第 274-279 行）；<br>· 异常/其它 → 「系统分享没能调起来」+ 告警；<br>· 剪贴板 / 文件通道口径**原样保留**（文件通道取消现文案如实 → 不改） |

### 2.5 `cc_helper_app/lib/settings/settings_page.dart`（**页面接线**）

| 行号 | 改动 | 说明 |
| --- | --- | --- |
| 886-897 | `_exportBackup()`：改调 `exportChannelFeedback(channel, ok, reason, byteSize)`，把 `feedback.danger` / `feedback.text` 写进 `_feedbackDanger` / `_feedbackText` | **不再丢 reason** → 三态在页面上真正分开 |
| 980-1004（**原文件行号 · 已删除**） | **删除** `_exportDoneNote(channel, json)` 与 `_exportFailNote(channel)` 两个私有方法（25 行） | **只有一处口径**（避免两套文案漂移）；原成功/失败文案**逐字保留**在模型函数里 |

> ⚠️ **未改**：`settings_page` 的 `_openNotificationSettings` / `_openExactAlarmSettings`
> （D-B6-07 已修口径）**一行未动** → 由 §四 F7 用例反向钉住。

### 2.6 新增测试

| 文件 | 行数 | 用例 |
| --- | --- | --- |
| `cc_helper_app/test/data_center/data_center_refresh_test.dart` | 818 | **共 16 条**（D-B7-02）：R1 / R2 / R4 / R6 / R6b / R7×2 / R8 / R9×2 / **R10 / R11 / R12**（审查补测）/ **R13 / R14**（模块级损坏分支） |
| `cc_helper_app/test/settings/export_feedback_test.dart` | 291 | **共 7 条**（D-B7-03）：F1+F2（同一条）/ F1b / F3 / F4 / F5 / F6 / F7 |

---

## 三、两缺陷的修复机制（实现说明）

### 3.1 D-B7-02 · 数据中心读侧刷新（**信号在 storage，读侧按域订阅**）

```
写路径（唯一落库通道）                 信号（storage 层 · 一处）           读侧（data_center 层）
──────────────────────────────────      ──────────────────────────      ──────────────────────────────
对话工具写入                            ┌───────────────────────┐        expiryRevisionProvider ┐
  PersistedDataService.commit ────────▶ │ StorageService        │ ──────▶ ledgerRevisionProvider ┼─▶ 各域
    → StorageService.commit             │   .changeSignal       │        todoRevisionProvider  ┤   列表/计数
模块级清空 clearEnvelopeCollection ────▶ │   .emit(scope)        │        weightRevisionProvider ┘   Provider
    → commit(changeScope: 那一域)       └───────────────────────┘              （域版本 +1 → 该域重算）
待办写入 TodoStore.mutate ────────────▶   emit(todo)
清空全部 clearAll ────────────────────▶   emit(all)
```

**四条纪律（都有测试钉住）**

1. **成功才发信号** → 失败 / 回滚 / 取消 → **不发** → 读侧**保持原值**（不误刷成空态或失败态）。
2. **分域**：模块级清空只发**自己那一个域** → 其余三域**不重算**（缓存保持有效）。
3. **信号在队列临界段之外发**（`commit` / `mutate` / `clearAll` 一致）→ 不与在途写交错。
4. **同一份数据**：读侧仍走 `Persisted*Repository`（与对话工具**同一份数据**）→ 不新增第二套口径。

**关于 AC「先 reloadFromDisk 完成再 invalidate」的时序纪律**

- 既有纪律针对的是**坏档恢复**路径（`reloadStorageAndRefresh*`：必须**先重读盘完成、后失效**，
  否则会在重载在途时读到旧缓存 → 表现为「点重试没反应」）。
- 本次刷新**不需要重读盘**：写入成功时**内存库已是新值**（`commit` 先改内存库再落盘，
  `clearAll` 换库并置 `_readState='empty'`）→ 读侧重算直接读到新值；
  **不存在「重载在途」的窗口** → 不引入顺序风险。
- **既有恢复路径一行未改** → 「点重试没反应」类回归不可能被引入：
  `test/data_center/data_center_retry_test.dart` 两条用例（坏档 → 点重试 → 显示修好的数据）
  在本席**全量套件里原样通过**。

### 3.2 D-B7-03 · 分享通道的三态反馈

| 通道结果（`reason`） | 事实 | 呈现文案 | 样式 |
| --- | --- | --- | --- |
| `null`（`ok=true`） | 分享完成 | 已导出备份（N 字节）并调起系统分享；备份不含密钥。 | 普通 |
| `shareDismissed` | 面板**调起过**，用户**主动取消** | **已取消分享。备份已生成，可随时再试。** | **普通（`danger=false`）** |
| `shareUnavailable` | 平台**没回报结果**（无法确认） | 备份已生成，但没能确认分享结果（换个通道再试）。 | 告警 |
| `shareFailed` / 异常 | **没调起** | 备份已生成，但系统分享没能调起来（换个通道再试）。 | 告警 |

- 剪贴板 / 文件通道口径**原样**（文件通道的取消与失败在平台侧同码 → 现文案已如实涵盖 → 不改）。
- **反向断言**：取消路径**不得**出现「没能调起来」/「没能确认」字样（F2）。

---

## 四、AC / 断言映射（**每条验收行为 → 钉它的用例**）

### 4.1 D-B7-02（简报 §二 验收行为 1~6）

| # | 验收行为 | 用例（`test/data_center/data_center_refresh_test.dart`） |
| --- | --- | --- |
| 1 | 模块级清空成功 → 不重启 → 被清模块 0/空，其余模块与密钥、对话不受影响 | **R1**（容器级 · 账目：先读建缓存 → 清账目 → 账目 0、物品/待办/体重原值；列表也归零）+ **R10**（物品）/ **R11**（已完成待办）/ **R12**（体重）——**四个模块清空口逐个钉住**（每条都断言「被清域归零 + 其余三域值不变且**重算次数 = 0**」）+ **R6b**（取消路径）。⚠️ **不再把批 7 的 `data_group_clear_test.dart` D3/D4 列为本次 AUX-AC-14 的证据**（那两条断言的是**磁盘是否原样**，不是「数据中心读侧刷新」） |
| 2 | 清空全部成功 → 不重启 → 四域全 0 | **R2**（容器级：四域全零） |
| 3 | 清空失败 / 取消 → 数值保持原值（不误刷） | **「不误刷」守卫 = R6**（写失败 → 数值原值 **且四个域的重算次数不变** → 证明**失败不发信号**）；**R6b 只覆盖「取消 → 数值不变」**（取消本就不写盘，**不能区分「误刷」** → **不计入「不误刷」证据**） |
| 4 | 读完数据中心 → 对话新增一条业务数据 → 返回数据中心反映新值（**同类陈旧路径**） | **R5**（新增账目 → 计数 3→4、列表 4 条，走**对话同一条落库通道** `PersistedLedgerRepository.add`）+ **R8**（新增待办 → 2→3，走 `PersistedTodoRepository.add`）+ **R7**（页面级：退出→清空→再进入 → 0/空态） |
| 5 | 读盘失败 / 损坏态仍如实显示「读取失败」（**不回退批 3 的 G-02/D-B3-04**） | **R9**（容器级 `failed=true` + 页面级失败卡）；既有 `data_center_retry_test.dart`（坏档 → 点重试 → 显示修好的数据）**原样通过** |
| 6 | 遵守「先 reloadFromDisk 完成再 invalidate」时序纪律 | §三末段说明 + 既有 `data_center_retry_test.dart` 两条原样通过；新增刷新**无重载窗口**（写成功即内存已是新值） |

**分域刷新（简报要求的「隔离」证据）**：**R4** —— 清账目 → **只有账目域的计数 Provider 重算**，
物品 / 待办 / 体重三域**重算次数 = 0**（`container.listen` 计数）。

### 4.2 D-B7-03（简报 §三 验收行为 1~5）

| # | 验收行为 | 用例（`test/settings/export_feedback_test.dart`） |
| --- | --- | --- |
| 1 | 分享完成 → 现成功文案（含字节数、不含密钥）、普通样式 | **F1**（模型级）+ **F4**（页面级呈现：文案 + 颜色 = `text-sub`） |
| 2 | 分享用户取消 → **中性文案**、**不得**出现「没能调起来」、`_feedbackDanger=false` | **F1+F2 是同一条用例**（模型级：F1 三态文案/告警标志各不相同；**F2 = 该用例内的反向断言**：取消路径 `isNot(contains('没能调起来'))` 且 `isNot(contains('没能确认'))`）+ **F3**（页面级：渲染出的 `Text` 颜色 = `text-sub` ≠ `danger-deep`） |
| 3 | 调起失败 / 无法确认 → 如实失败文案、告警样式保留 | **F1**（三态文案各不相同）+ **F5**（失败 → `danger-deep`）+ **F6**（`shareUnavailable` → 「没能确认分享结果」+ 危险色） |
| 4 | 剪贴板 / 文件通道文案与样式口径一致 | **F1** 第二个用例（剪贴板 / 文件失败文案 + `danger=true`）；既有 `data_group_export_test.dart` S3/S4b **原样通过** |
| 5 | 同族核对：`_openNotificationSettings` / `openExactAlarmSettings` 口径不被破坏 | **F7**（`exactAlarmFeedback` 三态：granted 非告警 / returnedWithoutGrant **非告警** / failed 告警）+ 该两处代码**一行未改**；既有 `exact_alarm_feedback_test.dart` **原样通过** |

**通道层三码可区分（简报要求引用行号）**：`test/settings/export_channels_test.dart`
- 第 **191** 行 `shareFailed`（异常）、第 **221** 行 `shareDismissed`（取消）、第 **235** 行 `shareUnavailable`（平台没回报）
—— 本席**未改该文件**（三码仍各自可区分）。

---

## 五、验证输出（**实际执行**）

### 5.1 定向测试（**审查补测后**）

```
$ flutter test test/data_center/data_center_refresh_test.dart
00:01 +16: All tests passed!      # 16 条（R1/R2/R4/R6/R6b/R7×2/R8/R9×2/R10/R11/R12/R13/R14）

$ flutter test test/settings/export_feedback_test.dart
00:01 +7: All tests passed!       # 7 条（F1+F2 同条 / F1b / F3 / F4 / F5 / F6 / F7）
```

### 5.2 全量测试

```
$ flutter test
00:52 +657: All tests passed!
```

- **本席贡献 630** = 批 7 基线 **607** + 本席新增 **23**（16 + 7）；
- **当前工作区 657** = 630 + **client-kit-b8 在飞的 27 条**（ kinship / 农历工具等，
  **非本席产物**；本席**未读写、未改动**那些文件）；
- **既有 607 条全部原样通过**（含 `data_center_test.dart` / `data_center_retry_test.dart` /
  `data_group_clear_test.dart` / `data_group_export_test.dart` / `export_channels_test.dart` /
  `exact_alarm_feedback_test.dart` / `clear_journal_test.dart` / `persisted_data_test.dart` 等）。

### 5.3 静态检查

```
$ flutter analyze
Analyzing cc_helper_app...
No issues found! (ran in 3.4s)
```

### 5.4 守卫（双绿）

```
$ dart run tool/check_tokens.dart
  结果：✅ 71×2 = 142 项逐名逐值一致            （exit 0）

$ dart run tool/scan_bare_colors.dart
  结果：✅ 0 违规（lib/ 内无令牌表外的十六进制色值字面量）  （exit 0）
```

---

## 六、变异台账（**8 条 · 逐条红 · 还原 0 残留**）

> 执行器：`/tmp/cc_b8_mut/run_mutations.py`（**备份 → 变异 → 跑定向用例 → 还原 → sha256 + diff 双校验**）。
> 每条变异都**只在工作区临时改**、跑完立即还原；日志留在 `/tmp/cc_b8_mut/M*.log`。

| # | 变异 | 改哪 | 期望 | 实测 | 红了哪条用例 |
| --- | --- | --- | --- | --- | --- |
| **M1** | **移除数据中心刷新**（`commit` 不再 `emit`） | `lib/storage/storage_service.dart:918` | 红 | ✅ 红（`+6 -5`，退出码 1） | R1、R4、R5、R7×2（**陈旧计数复现**） |
| **M2** | **刷新范围过宽**（`envelopeKeyScope` 一律 `all`） | `lib/storage/storage_service.dart:125-135` | 红 | ✅ 红（**`+13 -3`**，退出码 1） | **R4 + R10 + R12**（其余三域被重算 → 分域隔离破） |
| **M3** | **失败路径也发信号**（`commit` 无条件 `emit`） | `lib/storage/storage_service.dart:918` | 红 | ✅ 红（`+10 -1`，退出码 1） | **R6**（失败后发生误刷新 → 违反「不得误刷新」） |
| **M4** | **取消映射回「调起失败」**（`shareDismissed` → 失败文案 + 告警） | `lib/settings/settings_models.dart:267-272` | 红 | ✅ 红（退出码 1） | F1/F2（模型级）+ **F3**（页面级文案断言） |
| **M5** | **取消路径置 danger**（文案对、样式错） | `lib/settings/settings_models.dart:267-272` | 红 | ✅ 红（退出码 1） | F1/F2（`danger` 断言）+ **F3**（**渲染颜色**断言） |
| **M6** | **错映射：`items` → `ledger`**（审查回传要求） | `lib/storage/storage_service.dart:127-129` | 红 | ✅ 红（`+15 -1`，退出码 1） | **R10**（物品域不刷新 + 账目域被误刷，双向失配） |
| **M7** | **错映射：`weights` → `todo`**（审查回传要求） | `lib/storage/storage_service.dart:130-131` | 红 | ✅ 红（`+15 -1`，退出码 1） | **R12**（体重域不刷新 + 待办域被误刷，双向失配） |
| **M8** | **错映射：待办域 → 账目域**（补测后自加，覆盖 R11 那条清空口） | `lib/storage/storage_service.dart:476` | 红 | ✅ 红（**`+14 -2`**，退出码 1） | **R11** + R8（待办域不刷新 / 账目域被误刷） |

**还原校验（0 残留）**：每条变异还原后 `sha256` 与变异前一致、`diff -u 备份 原文件` 为空；
8 条跑完后本席四个 `lib/` 文件与「基线实现补丁」**逐字一致**（`diff` 无输出）。

> ⚠️ **M2 的红例随补测变多**（审查前只红 R4；补测 R10/R11/R12 后 → **R4 + R10 + R12 三条红**，
> 实测 `+13 -3`）→ **分域刷新从「只钉住账目一行」变成「四个模块清空口逐个钉住」**。
> ⚠️ **M8 实测 `+14 -2`**（R11 + R8）——数字以**实测日志**为准（`/tmp/cc_b8_mut/M*.log`）。

---

## 七、风险与未覆盖（如实留档）

| 项 | 说明 |
| --- | --- |
| **设备复验未做** | 按简报 §一「不碰设备/AVD/MCP」→ 本席只做代码层与测试层验证；真机路径见 §八 |
| **同域写入按 `all` 刷** | 对话侧业务写入（`commit` 默认作用域 `all`）→ **四域都会重算**（值正确、只是多做几次读）。**模块级清空是分域的**（M2 已钉）。若后续要更细，可把 `commit` 的作用域按「改了哪个集合」细分（**本次不做**：需要改 `lib/agent/` 写入侧，超出本席可写边界） |
| **对话写入的「域判定」不可知** | `StorageService.commit(apply)` 拿不到「这次改了哪个集合」→ 保守 `all`；**宁可多刷不可漏刷**（漏刷 = 陈旧计数 = 本次要修的缺陷） |
| **未新增依赖 / 未改平台工程** | `pubspec.yaml`、`pubspec.lock`、`android/` **一行未动**；未引入任何新包 |
| **既有正常路径保留** | `commit` / `clearAll` / `clearEnvelopeCollection` / `TodoStore.mutate` 的**事务、回滚、journal、队列纪律**全部原样；只多了「成功后发信号」这一步 |
| **未覆盖的边角** | ① 外部进程改盘（另一实例写同一文件）→ 本应用无此场景；② 磁盘被外部修好后**不点重试**→ 计数仍旧（**既有语义**：恢复通道 = 重试按钮，未改） |
| **`moduleErrors['items']` 不可达**（审查 P3-2 核实） | storage 层的模块级错误**只登记 `weights` / `ledgerEntries`**；`items` 结构损坏 → **整档判损坏**（顶层「数据中心读取失败」）→ **不存在**「只坏物品域」的真实读盘路径。已由 **R13 / R14** 两条用例把**可达的**模块级分支与 `items` 的真实行为分别钉住（见 §十.3）。**未改业务逻辑** |

---

## 八、设备复验步骤建议（**交主理人执行**）

> 复验前请先 `git add -A && git commit`（**由主理人提交**）。

**D-B7-02（数据中心计数）**

1. 设置 → 数据 → **清空账目** → 强确认 → 确认。
2. **不重启应用** → BACK → 对话 → 数据中心 → 断言：账目计数 **0**（或空态），物品 / 待办 / 体重**原值不变**。
3. 设置 → 数据 → **清空全部数据** → 确认 → **不重启** → 数据中心 → 断言：四域**全部 0**。
4. 设置 → 数据 → 清空账目 → **取消** → 数据中心 → 断言：数值**原样**。
5. **对话里新增一条账目** → 回数据中心 → 断言：账目计数 **+1**（不再陈旧）。
6. **失败态抽查**：把主信封写坏（或用损坏副本）→ 数据中心 → 断言：显示**「读取失败」**（不是空态）；点「重试」→ 修好磁盘后应显示真实数据。

**D-B7-03（分享取消文案）**

7. 设置 → 数据 → **导出 App 备份** → **系统分享** → 系统面板**成功调起** → 按 **BACK 取消**。
   → 断言：设置页反馈为 **「已取消分享。备份已生成，可随时再试。」**（**中性色**），
   **不得**出现「系统分享没能调起来」。
8. 同样流程但**真正分享出去** → 断言：成功文案（含字节数、不含密钥）。
9. 分享面板**起不来**（如无可分享目标）→ 断言：失败文案 + **告警色**。

---

## 九、边界遵守声明

| 边界 | 遵守情况 |
| --- | --- |
| 可写范围 | ✅ 只写 `cc_helper_app/lib/storage/`（`change_signal.dart` 新增 + `storage_service.dart`）、`cc_helper_app/lib/data_center/data_center_controller.dart`、`cc_helper_app/lib/settings/`（`settings_models.dart` + `settings_page.dart` + `key_store.dart` **仅注释**）、`cc_helper_app/test/`（两个新文件）、本报告 |
| 禁改 | ✅ `android/`（含 `res/xml/*.xml` 备份排除清单）、`pubspec.yaml`/`pubspec.lock`、其他 `docs/`、`miniprogram/`、原型 —— **一行未动** |
| 不碰 kit 相关新文件 | ✅ `lib/core_logic/kit/kinship*.dart`、`lib/agent/l1_kit_service.dart` 等 **client-kit-b8 在飞**的文件**本席未读写、未改动**（其 27 条用例计入全量 657 的数字，但**不是本席产物**） |
| 不 git commit | ✅ 未提交（工作区 diff；提交由主理人执行） |
| 不碰设备 / AVD / MCP | ✅ 本席**未**启动模拟器、未执行任何 adb / MCP 操作 |
| 不自行再委派 | ✅ 未派任何子代理 |
| 不写独立 QA 结论 | ✅ 只报「实现 + 自测 + 变异」证据；**设备复验交主理人** |
| 未覆盖/受阻 | 无受阻项；设备复验待主理人执行 |

**工作区状态（`git status --short` · 2026-11-25 修订时刻）**

**本席产物（7 项）**

```
 M cc_helper_app/lib/data_center/data_center_controller.dart   # 读侧按域订阅 + 单域计数 Provider
 M cc_helper_app/lib/settings/settings_models.dart             # 呈现级三态映射（+ OV-7 注释更正）
 M cc_helper_app/lib/settings/settings_page.dart               # 页面改用该映射
 M cc_helper_app/lib/settings/key_store.dart                   # 仅注释：备份排除三条 + 旧名双保险（S4-1）
 M cc_helper_app/lib/storage/storage_service.dart               # 一处发信号（commit / clearAll / TodoStore）
?? cc_helper_app/lib/storage/change_signal.dart                # 新增：变更信号 + 分域作用域
?? cc_helper_app/test/data_center/data_center_refresh_test.dart # 新增：16 条（D-B7-02）
?? cc_helper_app/test/settings/export_feedback_test.dart        # 新增：7 条（D-B7-03）
```

**非本席产物（**在飞 / 他席**；本席未读写、未改动）**

```
 M cc_helper_app/lib/agent/l1_kit_service.dart   M cc_helper_app/lib/agent/tools/kit_tools.dart
 M cc_helper_app/lib/agent/tools/tool_registry_impl.dart
 M cc_helper_app/lib/chat/chat_controller.dart
 M cc_helper_app/test/agent/{agent_loop,kit_tools,tool_registry}_test.dart
?? cc_helper_app/lib/core_logic/kit/{kinship,kinship_data}.dart
?? cc_helper_app/test/agent/kit_lunar_kinship_tools_test.dart
?? cc_helper_app/test/core_logic/kinship_data_test.dart
?? cc_helper_app/test/l1_golden/{kinship_golden_test,kinship_runner}.dart
 M docs/android/WORKING-CONTEXT.md   M docs/android/history/decisions.md
 M tools/node_golden/{README.md,export_golden.mjs}
?? tools/node_golden/cases/kinship_cases.mjs   ?? tools/node_golden/fixtures/kinship.json
?? docs/testing/cycles/2026-11-25-batch8/      # AC-MATRIX.md（他席）
```

> ⚠️ **并发说明**：`client-kit-b8` 在本席修订期间**同时在写** `lib/agent/**`、`lib/core_logic/kit/**`、
> `test/agent/**`、`test/l1_golden/**`、`tools/node_golden/**` 与 `docs/android/**`；
> 本席**一行未动**那些文件（`git diff` 复核：本席 4 个 `lib/` 文件的改动**只含本席内容**）。
> 全量测试的 **657** 条里含他席 **27** 条；本席口径是 **630**（607 基线 + 23 新增）。

---

## 十、审查回传修订（批 8 测试有效性审查 · REVISE → 补测完成）

> 审查意见：**核心机制断言有效、5 条变异全红**，但 **P2-1 必须补测后才能收口**
> （只有账目一行模块清空被自动化钉住；错映射探针全套绿）。
> 本节逐条记录处置；**业务逻辑一行未改**（只补测试 + 改注释 + 改台账标签）。

### 10.1 P2-1（必做）· 三个其余模块清空口的分域刷新补测

| 项 | 内容 |
| --- | --- |
| **补了什么** | `test/data_center/data_center_refresh_test.dart` 新增 **R10 / R11 / R12** 三条**容器级**用例（沿用 R4 的 `container.listen` 重算计数手法） |
| **R10** | `clearEnvelopeCollection('items')`（`ModuleKey.items`）→ **物品域**计数/列表归零；**账目 / 待办 / 体重三域重算次数 = 0** 且值不变（3 / 2 / 1） |
| **R11** | `clearCompletedTodos`（`ModuleKey.completedTodos`）→ **待办域**刷新（3 条 → 2 条：**已完成清空、进行中保留**；列表逐条断言 `completedAt == null`）；**其余三域重算次数 = 0** 且值不变 |
| **R12** | `clearEnvelopeCollection('weights')`（`ModuleKey.weights`）→ **体重域**计数/列表刷新；**其余三域重算次数 = 0** 且值不变；**体重显示单位提供者**（`weightDisplayUnitProvider`）与体重同域 → 一并刷新（**值级断言**：改单位 kg→jin → 必须读到新值；**不靠监听器计数**） |
| **夹具调整** | `_seededStore()` 增加可选参数 `doneTodos`（默认 0）→ **既有用例的计数不变**；R11 用 `doneTodos: 1`（2 条进行中 + 1 条已完成） |
| **顺带修** | 待办种子字段 `dueDate` → **`dueISO`**（仓储 `_toRecord` 读的是 `dueISO`；原先写错字段 → 到期日读成空。**只影响夹具真值，不改业务**） |
| **结果** | 三条**全绿**；`flutter test test/data_center/data_center_refresh_test.dart` → **+16 全绿** |

### 10.2 变异台账补 2 条（+ 自加 1 条）· 逐条红 + 还原 0 残留

| # | 变异 | 红了哪条 | 还原校验 |
| --- | --- | --- | --- |
| **M6** | `envelopeKeyScope('items') → ledger` | **R10**（物品域不刷新 + 账目域被误刷，**双向失配**；实测 `+15 -1`） | sha256 一致 + `diff` 空 ✅ |
| **M7** | `envelopeKeyScope('weights') → todo` | **R12**（体重域不刷新 + 待办域被误刷，**双向失配**；实测 `+15 -1`） | sha256 一致 + `diff` 空 ✅ |
| **M8**（自加） | 待办域信号错映射到账目域（`todoStore.onChanged` 改 `ledger`） | **R11** + R8（实测 `+14 -2`） | sha256 一致 + `diff` 空 ✅ |

> **审查提的「错映射探针全套绿」已闭环**：M6/M7 证明**键 → 域的映射**被逐键钉住；
> M8 补上**第三条清空口**（待办走 `TodoStore.onChanged`，不经过 `envelopeKeyScope`）。
> **台账总数 5 → 8**；**M2（范围过宽）** 随补测由「红 R4」变为「**红 R4 + R10 + R12**」。

### 10.3 P3-2（建议）· 模块级损坏分支 —— **含一条事实澄清**

| 项 | 内容 |
| --- | --- |
| **审查要求** | `moduleErrors['items']` 场景下物品域计数 failed、其余三域正常 |
| **事实澄清（实现席核实）** | **`moduleErrors['items']` 在真实读盘路径上不可达**：storage 层的模块级错误**只登记 `weights` / `ledgerEntries`**（`storage_service.dart:677` 的循环只含这两个键）；而 `items` 不是数组 → 走 `structurallyBad` → **整档判损坏**（`corrupted`）→ 顶层「数据中心读取失败」 |
| **因此补了两条** | **R13**（**可达**的模块级分支）：`weights` 集合结构损坏 → **体重域**计数 `failed=true` / `count=null`（**不造数**），**其余三域正常**（物品 1 / 账目 1 / 待办正常）→ 对齐 AUX-AC-10「其他域正常」；<br>**R14**（**审查所问 `items` 的真实行为**）：`items` 结构损坏 → **整档判损坏** → 顶层 `failed` + 「数据中心读取失败」（**不伪装空库**），并断言 `moduleErrors` **不含** `items` |
| **是否改业务** | ❌ **未改**（只加测试 + 写清事实） |

### 10.4 P3-3 · 台账标签更正

| 原表述 | 更正后 | 原因 |
| --- | --- | --- |
| §四.1 第 1 行写「**R3**（隔离，R1 内）」 | **删除 R3 这个独立标签**；用例组名由 `R1/R2/R3` 改为 **`R1/R2`** | **R3 从来不是独立用例**（只是组名沿用），R1 那条用例内部已含「其余三域原值」的隔离断言 |
| §四.1 第 1 行把批 7 的 `data_group_clear_test.dart` **D3/D4** 列为本次 AUX-AC-14 的证据 | **不再指向 D3/D4**；改指 **R1 / R10 / R11 / R12**（+ R6b） | D3/D4 断言的是**磁盘是否原样**（批 7 的清空事务语义），**与本次「数据中心读侧刷新」不是同一断言面** |
| §四.2 第 2 行把 **F1/F2** 当两条 | 改写为「**F1+F2 是同一条用例**」（F2 = 该用例内的**反向断言**） | **F2 不是独立用例**（与 F1 同体） |

### 10.5 P3-6 · 归因更正（「不误刷」守卫是谁）

| 原表述 | 更正后 |
| --- | --- |
| §四.1 第 3 行把 **R6b**（取消路径）与 R6 并列为「不误刷」证据 | **「不误刷」守卫 = R6**（写失败 → 数值原值 **且四个域重算次数不变** → 证明**失败不发信号**）；**R6b 只覆盖「取消 → 数值不变」**（取消本就不写盘，**区分不出「误刷」** → **不计入「不误刷」证据**）。变异 **M3**（失败也发信号）**只红 R6** → 归因与证据一致 |

### 10.6 S4-1 · 注释更正（**只改注释，不改行为**）

| 文件 | 改了什么 |
| --- | --- |
| `lib/settings/key_store.dart:22-33` | 删除「**路径口径待核** / 需由 Android 侧把排除路径改成实际密钥文件名（已回报主理人）」整段；改为写明**两份 XML 已按三个真实文件名排除**：① 当前键名的密钥文件（`StorageKeys.aiKey`）② **旧键名**密钥文件（`StorageKeys.aiKeyLegacy`）——**双保险**（批 7 · F3 启动改名迁移，但**迁移未跑到/失败的设备上旧名仍可能存在**）③ **清空 undo journal**（`StorageKeys.clearUndo`，5 槽明文快照含 aiKey 槽）；并注明两份规则**同口径**（API 31+ 走 `data_extraction_rules.xml`、≤30 走 `backup_rules.xml`） |
| `lib/settings/settings_models.dart:11` | 密钥行的锚点注释 **OV-3 → 改回 OV-7**（与同文件 :124 的「掩码（**永不回显明文**；OV-7）」一致，消除自相矛盾）；并删除 :21-22 的多余空行 |

> ⚠️ `android/app/src/main/res/xml/*.xml` **一行未动**（本席禁改平台工程）。

### 10.7 修订后的验证结果（**实际执行**）

| 命令 | 结果 |
| --- | --- |
| `flutter test test/data_center/data_center_refresh_test.dart` | **+16 全绿**（R1/R2/R4/R6/R6b/R7×2/R8/R9×2/**R10/R11/R12/R13/R14**） |
| `flutter test test/settings/export_feedback_test.dart` | **+7 全绿**（F1+F2 / F1b / F3 / F4 / F5 / F6 / F7） |
| `flutter test`（全量） | **+657 全绿**（本席贡献 630 = 607 基线 + 23 新增；另 27 条属 client-kit-b8 在飞产物） |
| `flutter analyze` | **No issues found!** |
| `dart run tool/check_tokens.dart` | ✅ 71×2 = 142 项逐名逐值一致（exit 0） |
| `dart run tool/scan_bare_colors.dart` | ✅ 0 违规（exit 0） |
| 变异台账 | **8 条逐条红**（M1/M2/M3/M6/M7/M8 → 数据中心刷新用例；M4/M5 → 导出反馈用例）· **还原 0 残留**（sha256 + `diff` 双校验） |


### 10.8 定向复核（第二轮）· R12 假绿修正 + 台账数字更正 + 列表陈旧性补钉

> 复核结论：**P2-1 closed**（R10/R11/R12 + M6/M7/M8 实测成立）；
> 但复核发现 **3 项残余** → 本轮**只改测试 / 报告，不改业务逻辑**。

| # | 复核残余 | 处置 | 证据 |
| --- | --- | --- | --- |
| **①** | **R12 的 `weightDisplayUnitProvider` 子断言是假绿**：复核席摘掉 `ref.watch(weightRevisionProvider)` 后仍 16/16 全绿 —— 原因：**监听器捕获的是 provider 初始落定**（`container.listen` 后基线 `unitBase` 在**初始异步落定之前**就被取走 → 初始落定的回调被算进 delta → 断言恒绿） | **改为「先读建缓存 + 值级断言」**：<br>① `await container.read(weightDisplayUnitProvider.future)` **先让它落定**（拿到 'kg'）；<br>② 再 `container.listen` + `await Future.delayed(Duration.zero)` 让订阅后的初始落定走完 → **基线才准**；<br>③ **值级证据（核心）**：改显示单位（kg → jin，走 `StorageService.commit` → 体重域变更信号）→ **必须读到 'jin'**；<br>④ 保留「重算次数 > 0」作为**辅证**。<br>**为什么这条不再假绿**：无信号时该 provider 返回**陈旧缓存值**（已用**临时探针**实测：不发信号改内存库 → 仍读到 'kg'）→ 值级断言对陈旧**必然敏感**；探针文件跑完**已删除**（不留在套件里） | R12 绿；探针实测「无信号 → 读到陈旧 'kg'」→ 断言具备判别力 |
| **②** | 台账数字错：M2 写 `+10 -1`（实为 **`+13 -3`**，红 **R4+R10+R12**）；M8 写 `+15 -2`（实为 **`+14 -2`**） | §六 表格**按实测日志更正**（M2 `+13 -3` / M8 `+14 -2`；M6 / M7 `+15 -1` 也一并写实） | 日志 `/tmp/cc_b8_mut/M*.log`（**以日志为准**） |
| **③** | 测试文件头注释仍列 R3、未列 R10~R14 | 头部「【覆盖 · 共 16 条】」改为**实际 16 条清单**（R1/R2/R4/R6/R6b/R7×2/R8/R9×2/R5/R10/R11/R12/R13/R14），并显式注明「**没有 R3**（从来不是独立用例）」 | `test/data_center/data_center_refresh_test.dart:8-30` |
| **④** | 残余 P3：**列表陈旧性未钉住**（R10 里「清空后列表为空」原是**首读为空**，钉不住陈旧） | **成本低 → 已补钉**：R10 清空前**先读物品列表建缓存**（断言 2 条）→ 清空 → 再读 → **必须为空**；R11 同样**先读待办列表建缓存**（3 条）→ 清空已完成 → 再读 → 2 条 | R10 / R11 各多一条**缓存前置**断言（**列表陈旧性已被钉住**，不再作为残余登记） |

> ⚠️ **本轮未跑变异实验**（按复核要求：避免与复核席并发）；台账 8 条的数字**取自上一轮实测日志**，
> 本轮**只改测试断言与报告**（M2/M8 数字按日志更正，非重跑）。

---
