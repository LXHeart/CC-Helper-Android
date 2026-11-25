# REVIEW-testing-prefs-b8 · D-B8-02 测试有效性独立复核

- 席位：测试有效性审查（fused-android-review-testing）· 任务名 **prefs-testing-b8** · 2026-11-25。
- 输入基线（**复核轮次 1**）：6 文件冻结 diff sha256 = `8a8718ffe80b2a641d55ff31da590e983a0388fc3a59ab784df9673acde3c722`（当时开工/收尾一致）；实现文件 `storage_service.dart` sha256 = `f8b812d19f04b15083d1c533b54374045b038c09824761efc4fa6d0bc56f4907`。
- 输入基线（**复核轮次 2 · 最新**）：实现席补测**只改测试文件、lib 未动** → `storage_service.dart` sha 仍 `f8b812d…f4907`；`clear_journal_test.dart` sha = `283c0627b1327ccf67fbbdd9ced4b563a57699a7becafc8d16670286e327a5e9`（22→25 条）；6 文件冻结 diff sha256 = `eec0b4c7ee3a26f07dcb1057e173695a0cdc6604fa337dbfbb429642087ec96d`（收尾一致）。轮次 1 的 `8a8718…c722` 已被本次测试新增取代，**实现未变**。
- 不采信 DELIVERY/实现席结论；只审测试完整去向、断言强度、变异有效性、证据与实际版本适用性。
- 未改业务/测试（变异临时改后逐条还原）、未改其他 docs、未 commit、未碰设备、未跑全量/analyze（轮次 2 只跑定向单文件）。

## 结论（分级 · 复核轮次 2 最新）

| 项 | 结论 |
| --- | --- |
| D-B8-02 **正常路径**（用户偏好写成功）测试有效性 | **PASS**（维持）：主 J12 预置**非默认影子** + `removeLog`/`writeLog` 双证「删→重写」+ 重载逐值；M1 探针在写日志断言处即红 |
| **影子重写失败分支**（清空成功但 prefs 写失败） | **行为已钉住**：`ok=true/status='cleared'/mainDeleted=true/lastWarn`/影子不存在/数据键清/内存偏好照旧；重载仅断言不崩（`state='empty'`），**未把回落默认写成通过** |
| AC 字面「重载后不得丢偏好」（写失败分支） | **仍不满足** → 主理人裁定接受为 **P3 遗留风险**（清空成功语义优先、本地写失败不可保证持久化、后续 `save()` 补写；不改 `CLEAR_SLOTS`）；已登记，不计 PASS 覆盖 |
| 轮次 1 阻断项 | **关闭**（写失败分支从「零覆盖」变为「行为已钉住」；残余限制转为已接受风险） |
| 真机 force-stop 冷启动 | **NOT-RUN**（简报不碰设备；未由本席补证） |
| 5 处跨层期望是否「为过测放宽」 | 4/5 仍能捕获旧缺陷（轮次 1 M1 实测全红）；1/5（Node 金样本路由）成功路径豁免 prefs 且无替代断言（有意差异，已被其余 4 层补偿） |
| 共享 fixture `tools/node_golden/fixtures/storage.json` | **未动**（`git status`/`git diff` 均干净） |
| 基线计数 | 冻结测试文件 22→**25（+3）**、无删测/无 skip；本席定向 **25/25 绿**。实现席自测「全量 680、analyze 0」**未由本席重跑** |

> 以下 §一~§九 为**复核轮次 1（补测前）**的历史记录（行号/条数为当时值）；M4「存活」等旧结论已被 §十（轮次 2）取代，最新结论以上表与 §十为准。


## 一、J12 重载用例是否真跨「清空→落盘→新建 service.load()」

**是，成立。** 用例：`cc_helper_app/test/storage/clear_journal_test.dart:639-685`。

- 前置：主信封写非默认 `threshold=30 / notify=false / dnd=true / analytics=false / continuousMode=false / deviceId='d-b8-seed'`，并预置密钥槽；`service.load()` 后先断言 `getDB()['threshold']==30`（证明装载确实生效，排除空跑）。
- 清空：`service.clearAll()` 成功。
- 重启面：**新建** `_newService(store)` 对**同一 `FakeRawStore`** 调 `load()`，而非复用旧 service 内存。
- 代码级确认重载是真读盘：`StorageService.load()`（`lib/storage/storage_service.dart:543-566`）→ `_loadNow()`（:623-766）每次都 `rawStore.read(main/prefs)` 并 `setDB(...)`；新实例 `_readState='initializing'`，无「已装载短路」；`load()` 不写 prefs（`_writePrefs` 仅 save/recover/finishCleared 调用）→ 不会在重载时把缺失的影子补写回来，故不存在掩盖。
- 行为验证：删掉修复（M1）后该用例在 `:669` 红 `Expected: <30> Actual: <7>`，与设备走查缺陷签名一致；恢复后绿。说明它测的是落盘面，不是内存面。

**保真度缺口（建议，非阻断）**：真实设备上清空前 `_prefs.json` **存在**（含 threshold 30）；新用例未预置 prefs 影子，覆盖的是「影子缺失→删（no-op）→重写」，而非「影子存在→删→重写」。旧缺陷仍被捕获（影子有无都能红），但建议在 J12 预置影子（见 §七.2），同时可把「临时态归零」变成可证伪断言。

## 二、逐值断言与断言强度

新 J12 的六项偏好**全部为非默认值**，真值逐值断言（`clear_journal_test.dart:669-674`）：`30 / false / true / false / false / 'd-b8-seed'`。任何一项回落默认或 deviceId 重生都会红。数据面：`items` 非空→0（有意义）；`ledgerEntries/weights` 清空前为空→断言为空（**空断言**，但这两域由 `storage_export_clear_queue_test.dart` 的 weights 非空前置与 D4 主键删除覆盖，非整体漏洞）。密钥槽与主键不存在断言成立。

**空断言（建议，非阻断）**：
- 「临时态归零」在三处（J12 `:679-680`、D4 `:215-216`、export `:477-478`）的前置都是 0/false → 0/false，不可证伪；若把重写移到 `everAdded=0/favHintOff=false` 之前，现套件不会红。
- 新 J12 只断言 `cleared.ok`，未断言 `status=='cleared'`/`mainDeleted`（J1 已覆盖，弱重复收益低）。

**组合断言**：J1（`clear_journal_test.dart:202-223`）把「盘面什么都不剩」改为**逐键不存在 + 剩余键集合精确等于 {prefs}** + 影子不含 `items` + deviceId 保留 → 比原断言更强，且旧缺陷（无重写 → 盘面空）必红。S1（`l1_golden/storage_journal_baseline_test.dart:169-200`）追加 6 条 Dart 侧断言（5 数据键不存在、影子存在、threshold/deviceId 保留、不含 items），补偿了 `_shape` 的豁免。

## 三、变异台账（4 条 + 1 条跨层重跑；全部备份→变异→定向红/存活→还原）

备份：`/tmp/prefs_b8_testing/storage_service.dart.bak`（sha256 `f8b812d…f4907`）。每条还原后均校验：文件 sha256 一致、`diff -q` 退出码 0、`grep MUTATION` 0 命中、冻结 diff sha256 仍为 `8a8718ff…c722`。

| # | 性质 | 变异点 | 结果 | 变红的用例 |
| --- | --- | --- | --- | --- |
| M1 | 台账内（复现交付声称） | `:1389` `final prefsWritten = await _writePrefs();` → `false`（删重写） | **红 2** | J1、J12 新用例（`Expected: <30> Actual: <7>`） |
| M1R | M1 跨层抽查 | 同上 | **4 层红 / 金样本绿** | baseline S1（prefs 不存在）、D4 设置页（`true` vs `false`）、export 清空（`true` vs `false`）；`storage_golden_test` **仍绿**（成功路径豁免所致） |
| M2 | **台账外**（用默认值重写） | `:1389` 改为直接写 `threshold:7 / notify true / dnd false / analytics true / continuousMode true / deviceId 'mutant-default-device'` | **红** | clear_journal：J1（deviceId 被改写）、J12（阈值 7）；baseline S1（15 vs 7）；**D4 与 export 仍绿**（其种子偏好恰为默认值，只能测存在性） |
| M3 | **台账外**（漏写 deviceId） | `_writePrefs` 删掉 `'deviceId': db['deviceId']`（`:868`） | **红 2** | J1（`null`）、J12（deviceId 重生为 `d-0f445593`） |
| M4 | **台账外**（写失败路径） | `:1399-1403` 失败分支改为「谎报清空失败 + 不留痕」：直接 `return StorageClearResult(ok:false, status:'failed', reason:'prefsRewriteFailed')` | **全绿（存活）** | `clear_journal_test` 23/23 全绿 |

M4 存活 + 全仓扫描（无任何 `failWriteKeys.add('shelf-life-manager-v1_prefs')`；`grep lastWarn` 仅 save 路由有断言）证明：**《清空成功、影子重写失败》分支零覆盖**。交付 §七 自认该缺口，本席实测确认。

## 四、5 处跨层期望逐一评估

| 位置 | 改动 | 是否仍能捕获旧缺陷/回归 | 判定 |
| --- | --- | --- | --- |
| J1 `clear_journal_test.dart:202-223` | 空盘 → 逐键不存在 + **剩余键集合精确 = {prefs}** + 影子 deviceId | M1 实测红；比原断言更强 | 未放宽 |
| S1 `storage_journal_baseline_test.dart:136-156,169-200` | `_shape` 成功清空时从 `remainingKeys` 移除 prefs；补 6 条 Dart 断言 | M1 实测红（prefs 不存在）；M2 实测红（15 vs 7） | 金样本面豁免、Dart 面补强，综合未放宽 |
| D4 `data_group_clear_test.dart:191-218` | prefs 由「不存在」改为「存在 + 临时态归零 + 不含 items」 | M1 实测红；M2 **绿**（种子全默认，不校验值） | 存在性未放宽、取值面弱 |
| export `storage_export_clear_queue_test.dart:452-482` | 同上 | M1 实测红；M2 绿（同上） | 同上 |
| runner `storage_runner.dart:118-146,393,458` | 成功清空时 `remainingKeys` 剔除 prefs；**无替代断言** | M1 下 `storage_golden_test` **仍绿** | **该层确实放宽**；属登记过的 Android/JS 有意差异，且被 4 层 Dart 断言补偿，不构成整套假绿 |

补充：失败/回滚路径不豁免（`r.ok && r.status=='cleared'` 才剔除）。金样本失败用例的 `remainingKeys` 仍含 prefs（`storage.json` 中 `clearAll#14`、`clearJournal#2~#6`），M1 下这些路径仍与 Node 基线逐值对照 → 失败面覆盖面未削弱。

`tools/node_golden/fixtures/storage.json`：工作区无改动（不在 `git status`；`git diff --quiet` 通过），36 条用例下 `storage_golden_test` 100% 通过。runner/README/export 的改动不在本席裁定范围。

## 五、678 基线是否削弱

- 冻结测试文件 HEAD↔工作区测试声明数：`clear_journal_test` 22→**23（+1）**；`data_group_clear_test` 5→5；`storage_export_clear_queue_test` 13→13；`storage_journal_baseline_test` 7→7；`storage_runner` 无测试声明。**无删测、无新增 skip/only**（diff 扫描）。
- 定向实测（每次单文件、单进程）：`clear_journal_test` 23、`storage_journal_baseline_test` 7、`data_group_clear_test` 5、`storage_export_clear_queue_test` 13、`storage_golden_test` 2（覆盖 36 条 fixture）→ **合计 50 全绿**，与 DELIVERY 的「50 条」一致。
- 「删实现是否仍绿」：**否**。M1 使 J1/J12/S1/D4/export 共 5 个用例红；金样本层单独仍绿（见 §四）。
- **全量 678 未由本席执行**（按简报归主理人）→ 677+1=678 的整仓计数仅能作静态一致性判断，不由本席签 PASS。

## 六、Mock 边界与证据适用性

- 重启语义用「同一 `FakeRawStore` + 新 `StorageService` + `load()`」模拟，适用于服务层的落盘/重载断言；**不覆盖**真机 temp+rename 原子性、force-stop 时序、进程被杀时写一半的窗口（DELIVERY 已声明；真机复验 NOT-RUN）。
- 新用例的「密钥槽不存在」等断言有效；todo/corrupted/journal 未在该用例预置，故「不存在」属空断言，但这三槽由 J1/baseline/export 的既有前置覆盖。
- 本席所有结论绑定上述冻结 sha；未采信 DELIVERY 的全量/analyze 结论。

## 七、闭合补测要求

### 7.1 阻断（需主理人/裁决先裁定语义）· 写失败分支

> **复核轮次 2 更新（2026-11-25）：本项已关闭。** 实现席按第 1 方案补测（写失败分支用例 + 主 J12 预置影子/双证/非零临时态），主理人裁定接受残余限制 P3；详见 §十。

缺陷 AC 第 1 条含「失败不得谎报清空失败，但**重载后不得丢偏好**」。当前实现：`_writePrefs()` 失败 → `lastWarn` 留痕、仍返回 `ok=true/status='cleared'`，但影子已被清空槽删除且未重写 → **重载必然回落默认（阈值 7、deviceId 重生）**。该分支无任何用例，M4 变异（改为谎报失败）全套存活，说明「不谎报 + 留痕」与「重载不丢偏好」两半均未验证。

闭合要求（二选一，先裁定再补测，不追加其他门槛）：
1. **若接受现状**：在 `clear_journal_test.dart` J12 组新增 1 条（可用 `store.failWriteKeys.add('shelf-life-manager-v1_prefs')` 注入）：断言 `cleared.ok==true / status=='cleared' / mainDeleted==true`、`service.lastWarn=='保存失败: storageWriteFailed'`、磁盘 prefs 不存在；再用新 service `load()` **显式记录当前回落默认**，并在缺陷/RESULTS 中把「写失败后未再保存即重启会丢偏好」登记为已接受遗留风险（不得声称 AC 全满足）。
2. **若按 AC 字面要求**：实现需保证写失败后重载不丢偏好（例如保留可回写的保险副本或失败重试），同时补「失败→重载仍保留」用例；此时本席需对该新实现再做一次定向复核。
- 未裁定前：正常路径 PASS 有效，该 AC 子句记 **NOT-VERIFIED**，不得计入完整 PASS。

### 7.2 建议（非门槛，与 §一/§二 空断言对应）· 轮次 2 已落实

- J12 预置 prefs 影子：`{'deviceId':'d-b8-seed','threshold':30,'notify':false,'dnd':true,'analytics':false,'continuousMode':false,'everAdded':7,'favHintOff':true}`，再走清空→重载；这样同时覆盖「影子存在→删→重写」真实前置，并使 `everAdded=0/favHintOff=false` 成为可证伪断言。
- 可在 J12 的 `db` 中放 1 条 weight/1 条 ledger，使「数据照清」非空断言（当前由 export/D4 覆盖，非必须）。

### 7.3 观察（转正确性席，非测试门槛）

- `_finishCleared` 在 `:1392-1398` 回读并 `gate.remember(prefs, present)`，但紧接着 `:1407` `gate.open()` 会 `_views.clear()`（`maintenance_gate.dart:130-133`）→ 该「读视图 absent→present」在返回前即被清掉，DELIVERY 的这条声明不可观测；无测试可依赖。属既有 remember/open 模式，建议正确性席确认是否删这段无效读取（不影响测试有效性结论）。

## 八、实际执行与证据

| 项 | 命令/范围 | 结果 |
| --- | --- | --- |
| 冻结基线 | `git diff -- <6 文件> \| shasum -a 256` | 开工/收尾均 `8a8718ff…c722` |
| 实现哈希 | `shasum -a 256 lib/storage/storage_service.dart` | `f8b812d…f4907`（与交付一致） |
| 基线定向 | 5 个文件分别单进程 `flutter test <file>` | 23/7/5/13/2 = **50 全绿** |
| 变异 M1/M1R/M2/M3/M4 | 备份→Edit→定向跑→`cp` 还原→sha256+`diff -q`+`grep MUTATION`+冻结 diff | M1/M1R/M2/M3 红；M4 存活；每条 **0 残留** |
| 全量/analyze | 按简报未跑 | NOT-RUN（归主理人） |
| 设备 | 未碰 | NOT-RUN |

## 九、回传摘要（复核轮次 1 · 历史）

- 正常路径测试有效：J12 新用例真跨「清空→落盘→新 service.load()」，六项偏好逐值且全非默认，删实现实测 `30→7` 红。
- 变异 4 条（1 条台账内复现 + 3 条台账外：默认值重写/漏 deviceId/写失败谎报）+ 1 条跨层重跑；全部备份→变异→定向→还原，sha256/冻结 diff/0 残留均核。
- 5 处期望：4 处仍能捕获旧缺陷（M1 实测红），金样本路由成功路径豁免 prefs 且 M1 下仍绿（有意差异，已被 4 层补偿）；fixture 未动。
- 677+1=678 整仓计数未由本席执行；冻结测试文件 +1、无删测/无 skip，定向 50 绿。
- **1 项阻断（限定范围）**：清空成功但 prefs 重写失败的分支零覆盖（M4 存活），且按 AC 字面「重载后不得丢偏好」当前实现不满足 → 需裁定接受遗留风险或改实现；未裁定前该子句 NOT-VERIFIED，正常路径可 PASS。

## 十、复核轮次 2（2026-11-25 · 补测后定向复核 · 最新结论）

### 10.1 输入与执行

- 实现席**只改测试**：`storage_service.dart` sha 仍 `f8b812d…f4907`（lib 未动）；`clear_journal_test.dart` sha `283c062…a5e9`（22→25，+3）；其余 5 个冻结文件 diffstat 与轮次 1 相同（35/25/12/10 行，lib 125 行）。
- 冻结 diff（6 文件）sha `eec0b4c7ee3a26f07dcb1057e173695a0cdc6604fa337dbfbb429642087ec96d`（开工/收尾一致）；`storage.json` 仍未动。
- 定向基线：`flutter test test/storage/clear_journal_test.dart` → **25/25 绿**（单文件单进程）。实现席声称全量 680/analyze 0 **未采信、本席未重跑**（按指示只定向）。

### 10.2 三条新增/修改断言核验（只读）

1. **主 J12「影子存在→删→重写→重载」**（`clear_journal_test.dart:645-747`）：
   - 预置影子非默认六项 + `everAdded:7`/`favHintOff:true`；主信封同值 + weights/ledger 各 1 条 → 轮次 1 指出的「无影子前置 / 临时态 0→0 / 数据空→空」三项失去问题。
   - `removeLog` 含 prefs（删除，`:701`）+ 清空后 `writeLog` 含 prefs（重写，`:703`）→ **双证**；M1 探针在该行**先红**（`Expected: contains 'shelf-life-manager-v1_prefs' / Actual: ['shelf-life-manager-v1_clear_undo']`，即只剩 journal 写），不依赖重载才暴露「没重写」。
   - 影子内容逐值（六项 + 临时态 0/false + 无 items）；重载六项逐值 + items/ledger/weights 0（非空前置）+ 临时态 0/false；主键/密钥不存在。**覆盖真实设备清空前的影子形态**。
2. **影子缺失 J12**（`:749-795`）：保留「缺失→删(no-op)→重写即新建」路径，重载逐值。与主 J12 前置不同，互补而非重复计覆盖。
3. **写失败分支**（`:797-864`）：
   - `load()` 后注入 `failWriteKeys.add('shelf-life-manager-v1_prefs')`（`:832`，只打影子写、不影响主键/journal/删除）；断言 `ok=true / status='cleared' / mainDeleted=true / lastWarn contains storageWriteFailed`（`:835-839`）/ 影子不存在（`:840`）→ 失败分支真实触发（`lastWarn` 仅该分支产生）。
   - 数据键：main/aiKey/journal 为真实前置，断言有效；todo/corrupted 未预置，其「不存在」为弱断言（不影响本缺陷结论）。内存侧 threshold 30 + 临时态 0/false（`:852-854`）。
   - 重载只断言 `state=='empty'`（`:862`，不崩），**未**断言阈值 30/deviceId 被保留，也未把 7/重生写成通过；标题与注释明确残余限制 → **没有把残余限制写成通过**。
   - 弱观察（非门槛）：未断言 `writeLog` 含 prefs，故「尝试写但失败」与「根本不尝试、只留痕」在该用例内不可区分；成功主 J12 会拦住 skip 回归，不构成假绿。可选加 1 行 `expect(writeLog, contains(prefs))`。

### 10.3 M4 / M5 / M1 探针（定向单文件，全部还原 0 残留）

备份 `/tmp/prefs_b8_recheck/storage_service.dart.bak`（sha `f8b812d…f4907`）。每条还原校验：lib sha `f8b812d…`、test sha `283c062…`、冻结 diff `eec0b4c7…`、`diff -q` 0、`grep MUTATION` 0。

| # | 变异 | 结果 | 红在哪 |
| --- | --- | --- | --- |
| M4 | `:1399-1403` 失败分支改为谎报 `ok=false/status='failed'/reason='prefsRewriteFailed'` 且不留痕 | **红 1（必红）** | 写失败用例（`Expected: true / Actual: false`） |
| M5 | `:1372-1374` 删 `everAdded=0; favHintOff=false;`（临时态不归零） | **红 2（必红）** | 主 J12（`0` vs `7`）、写失败用例（`0` vs `7`） |
| M1 | `:1389` 删重写调用 → `false`（复核新双证断言） | **红 3** | J1 `:221`（剩余集合空）、主 J12 `:703`（writeLog 无 prefs）、影子缺失 J12 `:779`（30 vs 7） |

结论：M4/M5 均必红，非空跑；M1 覆盖「影子存在 / 缺失 / 写失败」三条路径。

### 10.4 裁定与结论更新

- 主理人裁定（经回传消息，2026-11-25）：接受「影子写失败时重载回落默认」为 **P3 遗留风险**；理由：清空成功语义优先、本地写失败不可保证持久化、后续 `save()` 补写；**不为此改 `CLEAR_SLOTS` 协议**。
- 据此：轮次 1 阻断**关闭**；正常路径 **PASS** 维持；写失败分支由 NOT-VERIFIED 改为「**行为已钉住 · AC 字面仍不满足（P3 已接受残余风险）**」。该接受只覆盖写失败分支，不改变真机 force-stop 冷启动仍 **NOT-RUN** 的事实。
- 其他遗留（非阻断）：D4/export 仍不校验偏好取值（M2 下绿），由 J1/S1/J12 覆盖；金样本层成功路径豁免（有意差异）；失败用例 `writeLog` 弱观察（见 10.2.3）。
- 全量 680 与 analyze 0 为实现席自测，本席未重跑、不签该两项。

### 10.5 更新回传摘要

- 正常路径 PASS 维持；轮次 1 阻断（写失败零覆盖）**关闭**。
- 新增/修改 3 条均已核：主 J12 真覆盖「影子存在→删→重写→重载」（removeLog/writeLog 双证）；影子缺失用例保留；失败用例只钉「不谎报+留痕+影子确实未写」，未把回落默认写成通过。
- 变异 M4 红 1、M5 红 2、M1 红 3；定向 25 绿；全部还原，lib sha / 冻结 diff `eec0b4c7…` / 0 残留均核。
- 残余：AC 字面「重载后不得丢偏好」（写失败分支）仍不满足，按主理人裁定作 P3 已接受风险登记；真机冷启动仍 NOT-RUN；全量 680/analyze 0 未由本席重跑。
