# REVIEW-security · 批 7（备份导出 + 清空 + 数据收口）安全维独立审查

> 审查席：独立安全审查员（承载「守得严」同版指令；只读审查、定向测试佐证、不改业务代码、未 git commit）。
> 日期：2026-11-24。对象：批 7 工作树未提交改动（基线 `bc7c92b`，9 文件改动 + 8 新测试文件）。
> 必读均已核：DISPATCH-data.md / DELIVERY-data.md / requirements/overview.md（OV-2/6/7）。
> 方法：逐行 diff 走读 + 全部 `storageTrace` 调用点核录 + /tmp 假键探针实验（`sk-PROBE-FAKE-KEY-000`，全程无真实密钥）+ 定向测试复跑。

---

## 〇、结论总览

**总体：应用内链路（导出信封 / journal 协议本体 / 清空范围 / SAF 插件 / trace 面）合格；但「密钥不出设备」的 OS 侧承诺被批 7 改动打破 —— 1 项 P1 必须在合入前修复。**

| # | 级别 | 一句话 | 判定 |
| --- | --- | --- | --- |
| S1 | **P1** | 键名归一后，密钥文件不再被自动备份/设备迁移排除 → API 密钥会随系统备份上传云端 | **合入前必须修** |
| S2 | **P2** | clearAll 的 undo journal 文件含**全部 5 槽明文快照（含密钥）**，且未排除自动备份 → 中断窗口/失败滞留期可被云备份带走 | 与 S1 同批修 |
| S3 | P3 | 旧键名密钥文件在升级设备上永久残留，「清空全部（含密钥）」对旧设备不成立；且 S1 的修复若只换新名会使旧文件**失去**排除 | 登记修复 |
| S4 | P3 | 「清空全部」确认文案未写「对话历史不会被清掉」（OV-6 范围如实性缺口） | 文案补一行 |
| S5 | P3 | C-8 `StorageDataClear.clearAll()` 适配器不同步 `FileKeyStore` 内存缓存（当前无其他调用方，属埋雷） | 归位或注明 |

**六项审查焦点核过情况**：焦点 1/4/5/6 **通过**；焦点 2/3 **各发现上述问题**（问题都出在应用边界之外/升级残留，应用内实现本身与 D-221 协议相符）。

---

## 一、S1（P1）：密钥文件的自动备份排除失效（D-B7-01 键名归一的连带回归）

### 事实链
1. 批 7 把 `StorageKeys.aiKey` 由 `shelf-life-manager-v1_ai_key` 改为 `shelf-life-manager-v1_aikey`（`cc_helper_app/lib/storage/envelope.dart:283`，与 `miniprogram/utils/ai.js:76` `KEY_STORAGE` 对齐——归一本身正确且必要）。
2. 落盘路径 = `FileRawStore.fileFor` 平铺 `<documents>/<键名>.json`（`lib/storage/file_raw_store.dart:36`）→ 真实密钥文件现为 **`app_flutter/shelf-life-manager-v1_aikey.json`**。
3. 自动备份排除规则**仍指向旧文件名**，本批未改（两文件均不在 `git status` 改动清单中）：
   - `android/app/src/main/res/xml/backup_rules.xml:19`（API ≤30 full-backup-content）
   - `android/app/src/main/res/xml/data_extraction_rules.xml:21`（cloud-backup）、`:26`（device-transfer）
4. 探针比对（/tmp，纯字符串）：排除路径与真实新文件名 **不相等**（False），与 journal 文件名也不相等（False）。

### 后果
`android:allowBackup="true"` 保持（清单未动）→ 配过密钥的设备在满足系统云备份条件（充电+闲置+24h 窗口等）时，**API 密钥明文随自动备份上传 Google 云端**；设备迁移（换机拷贝）同理。这直接违背 AF-3「密钥排除系统自动备份」（development-plan §1.2 + overview.md §6），并掏空 OV-1「业务数据只存本机」对密钥的承诺。批 3 修正过一次排除路径（xml 注释有案），批 7 键名归一时**没有同步**——属改动连带面漏项，非实现席主观违规（简报 §四 允许写区 `android/app/src/main/` 本可覆盖 res/xml）。

### 修复建议（合入前，2 文件 3 处）
把三处 exclude 的 path 换成（或追加）`app_flutter/shelf-life-manager-v1_aikey.json`；注释里的路径口径同步改。**注意必须与 S3 联动**：旧文件名排除在迁移清理落地前要**保留**（见 S3）。同时更新 `lib/settings/key_store.dart:26` 注释中的旧路径记载，避免下一轮核对再被带偏。

---

## 二、S2（P2）：undo journal 文件含密钥明文快照、未排除自动备份

### 事实链（协议本体照搬 JS，应用内实现合格；问题在 OS 备份面）
1. journal 条目按槽存**原始值**：`{slot, present, value}`（`lib/storage/storage_service.dart:945-947`）——aiKey 槽的 `value` 就是密钥文件原文；整份 JSON 序列化后写入 `StorageKeys.clearUndo`（`:975`）。
2. 落盘文件 = `<documents>/shelf-life-manager-v1_clear_undo.json`（同 S1 路径口径），**三份备份规则均未排除**。
3. **探针实证**（/tmp，假键 `sk-PROBE-FAKE-KEY-000`，用真实 `FileRawStore` + `StorageService.clearAll`）：
   - 构造「journal 写成功 → 读回被篡改」→ `recoveryRequired/journalVerifyFailed`（与协议一致）；
   - 此时磁盘上 `shelf-life-manager-v1_clear_undo.json` **存在且内容包含假键明文**（712 字节，`contains(fakeKey) == true`）。
4. 明文落盘的存续窗口：
   - 常态：写 journal → 删 journal，秒级（J1 证明提交后盘上无残留）；
   - **异常态（协议要求滞留，正确但叠加了备份面）**：`journalVerifyFailed` / `commitUnconfirmed` / `journalCleanupFailed` / `restoreFailed` / `journalInvalid` → journal 跨进程滞留，直到下次启动被 `_recoverPendingOnInit`（`storage_service.dart:523-529`）消费。滞留期间系统云备份随时可能把它带走。

### 已核过（应用内无泄露）
- journal 键不属 `clearSlots`（`storage_service.dart:107-113` 五槽：main/prefs/aiKey/todo/corrupted）→ clearAll 提交必删 journal（J1：`store.disk.keys` 全空）；回滚后也删（J4）；入口 prior 先恢复（J9）；冷启动自动恢复（J6）。
- **trace/上报面干净**：本批全部 `storageTrace` 调用点逐条核录（`storage_service.dart:625/666/688/861/1110/1259`、`data_center_controller.dart:329/430`、`module_list_page.dart:609`）——只输出条数/日期/id/identityHash/三态名，**无 journal value、无密钥 value**；`storageTrace` 默认编译期关闭（`:47`）。`lastRecovery` 仅存于 service（`:1215`），无任何 UI/日志消费点。
- journal 文件在应用私有目录（`app_flutter`），权限为应用私有，无 world-readable 面。

### 修复建议（与 S1 同一 PR）
三份规则的 `<cloud-backup>` / `<device-transfer>` / `<full-backup-content>` 各追加一行：
`<exclude domain="root" path="app_flutter/shelf-life-manager-v1_clear_undo.json" />`。
（密钥「只在本机」的承诺以 OS 备份面为准绳；journal 是密钥的第二落盘形态，必须同口径。）

---

## 三、S3（P3）：旧键名密钥文件残留（R3 的安全面补记）

### 事实链（探针实证）
- /tmp 探针 1：模拟升级设备——盘上同时有旧名文件（内容=假键 `sk-PROBE-LEGACY-OLD-NAME`）与新名文件 → `clearAll` 返回 `cleared/ok=true` → **旧名文件仍在盘上、内容原样**。
- 机制：`clearSlots` 只删新名（`storage_service.dart:110`），旧名文件从此**无任何代码路径会删它**（卸载/系统级清除除外）。
- 影响面：批 3~6 构建的设备（DELIVERY R3 自述「无已发布版本」→ 目前仅开发/测试设备）。旧文件恰是现行规则排除的那个名字，故暂不出设备；但**一旦按 S1 把排除换成新名而不同时保留旧名，旧密钥反而开始进云备份**——这是 S1 修复的强制联动项。
- 语义缺口：`settings_page.dart:1057`「已清空全部数据（含密钥）。」对残留旧文件不成立。

### 建议
加一次性静默迁移清理（建议落 `FileKeyStore.load()`：读新名 absent 且旧名 present → 删旧名文件，**不导入旧值**，与 R3「需重配」口径一致）；迁移随首个发布版落地后，旧名排除行方可撤。清理落地前，「含密钥」文案在该场景的失真可随 S4 一并措辞。

---

## 四、S4（P3）：「清空全部」确认文案的 OV-6 范围缺口

`lib/settings/settings_page.dart:1039-1043`：
```
'会被清掉：物品、账目、待办、体重记录、模型密钥与临时状态。',
'不会被清掉：应用本身。',
```
对话键按冻结口径**不入 clearAll**（`chat_history.dart:90-93` 注释 + clearSlots 五槽核对无误）→ **对话历史清空全部后仍留在本机**，但确认文案的「不会被清掉」只写了「应用本身」。做了隐私动机清空的用户会合理误以为对话也清了，而对话内容可能含敏感信息。行为符合规格，文案与 OV-6「写清范围」有差距。**建议**：补 `'不会被清掉：应用本身与对话历史（清对话请用对话页菜单）。'` 一行。模块级四行文案（`_clearScopeLines`）已如实，无需动。

---

## 五、S5（P3）：C-8 `clearAll` 适配器绕过密钥内存缓存同步

`lib/settings/data_ops.dart:97-105`：`storage.clearAll()` 成功后调 `keyStore.clear()` 同步 `FileKeyStore` 内存（`_key=null`）——**这条链路正确**（探针旁证：remove 对 absent 键返回 true，缓存同步不会误报失败）。
但 `lib/storage/backup.dart:282-288` 的 C-8 适配器 `StorageDataClear.clearAll()` 直调 `service.clearAll()`，**不含缓存同步**。当前全仓无第二调用方（grep 核实），属埋雷：未来任何走 C-8 口的调用都会出现「文件已删、内存掩码还在」。**建议**：缓存同步下沉进适配器或 service 收口处，或在适配器注释里明示「调用方须自行同步 FileKeyStore」。

---

## 六、焦点核过项（无发现，证据存档）

### 焦点 1 · OV-7 导出信封不含密钥——三通道全链 ✅
- 信封本体：`coreExportPayload()` 顶层 11 键（`lib/core_logic/core/core.dart:1213-1227`：schemaVersion/exportedAt/threshold/notify/dnd/analytics/categories/items/weights/weightSettings/ledgerEntries）+ `todo`（`storage_service.dart:1330-1337`）= 12 键；**无 aiKey、无 chat、无 corrupted、无 clearUndo**。todo 读失败=整体失败（`:1321-1329`）。
- 三通道传的是同一份 JSON（`backup.dart:189-233`）；SAF 通道在 Kotlin 侧原样写字节（`MainActivity.kt:160-171`），无加工、无旁路。
- 反馈/日志不回显：成功文案只报字节数与去向（`settings_page.dart` `_exportDoneNote`，`exportJsonLength` = utf8 长度）；失败文案为可读中文/原因码（`data_ops.dart:131-174`），无内部报文、无密钥。
- 测试佐证：J11/E5 用假键 `sk-secret` 断言导出内容 `contains == false`；定向复跑 31 绿（clear_journal + export_channels + data_clear_module）。

### 焦点 4 · SAF 插件面（MainActivity.kt）✅
- **URI 不持久化**：仅 `FLAG_GRANT_WRITE_URI_PERMISSION`（`:115`），无 `takePersistableUriPermission` → 用完即失，无持久授权残留。
- **零日志**：整个文件无 `Log`/`println`，URI/路径/内容不落任何输出。
- **写通道**：`openOutputStream` null→false；`stream.use{}` 成功/异常路径都关流（`:162-166`）；异常一律 false。观察项（非缺陷）：部分写入后失败会在用户所选位置留截断文件，Dart 侧如实报 `fileSaveFailed`（OV-2 成立）。
- 入参干净：EXTRA_TITLE=带时刻文件名、MIME=application/json、CATEGORY_OPENABLE；在途保护（`:106-110`）、取消/无 URI/onDestroy 悬空调用全部如实回 false（`:134-153`、`:176-188`）。
- 通道名/方法名 Dart↔Kotlin 同名核过（`backup.dart:128-131` ↔ `MainActivity.kt:198-201`）。

### 焦点 5 · 清空对话历史 ✅
- 只删 `StorageKeys.chat`：`chat_history.dart:292-311`（`rawStore.remove(key)`，key 默认 `StorageKeys.chat`，`:162`）；与追加同一条 `_writeChain` 串行，无「删完被在途写回」窗口。
- 强确认文案如实（`chat_page.dart:364-372`：「只清对话记录…不影响物品、账目、待办、体重记录与模型密钥…不可撤销」）；取消=不变；失败如实报错且明示「历史原样保留」（`:383`）。
- 设置页无该入口（`_dataGroup` 六行逐一核对 + 测试 C1 反向断言）。

### 焦点 6 · 依赖零新增 / 无网络新通道 ✅
- `git diff pubspec.yaml pubspec.lock` 为空；`share_plus: 13.3.1` 系批前已锁（pubspec.yaml:81）。
- 新增面只有：MethodChannel（本机）、ACTION_CREATE_DOCUMENT（系统文件 UI）、share sheet（系统分享）——均为本机 OS 面；MainActivity 无任何网络调用；清单无新权限。

---

## 七、审查动作记录（可复现）

- 定向测试复跑：`flutter test test/storage/clear_journal_test.dart test/settings/export_channels_test.dart test/storage/data_clear_module_test.dart` → **31 绿**（未跑全套，按分工归主理人）。
- 探针实验：临时测试文件置于 `test/` 内运行（flutter test 无法解析仓库外路径），**跑完即删**；产物只写 `/tmp/b7_sec_probe`，实验后已删除。`git status` 核对：探针零残留（`_tmp_b7_sec_probe*` / `b7_sec_probe` 计数 0）。探针全程使用假键值（`sk-PROBE-FAKE-KEY-000` / `sk-PROBE-LEGACY-OLD-NAME`），真实密钥从未进入本审查。
- 本席未改任何业务代码、未 commit；审查产物仅本文件。

## 八、判定

- **S1 为合入阻断项**：修复为 3 行 exclude + 注释，落在简报允许写的 `android/app/src/main/` 区内，建议退回实现席或由主理人补丁后由本席复核。
- S2 与 S1 同 PR 修复（同一文件同型改动）。
- S3/S4/S5 登记，不阻断；S3 的迁移清理建议排批 8 前落地。
- 修复落地后请回传：两 xml 的 diff + `backup_rules` 注释路径更新；本席将复核「新名+旧名+journal」三行排除齐全性。

*审查状态：实际验证范围=9 文件 diff 全量走读 + 3 个定向测试文件复跑（31 绿）+ 2 个 /tmp 假键探针（动态实证）+ 全部 trace 调用点核录；未跑全套测试（主理人集成点执行）；本审查结束后无任何残留进程/临时文件。*

---

## 九、复核记录（F1/F2/F3 修复回流 · 2026-11-24 第二轮）

> 复核方式：**不采信 DELIVERY §九 自述**——独立解析两份 XML 原文 + 逐行读迁移实现 + 用例核对。
> 结论：**PASS（三点全过 + 关闭证据齐全）**。

### ① 排除三行齐全性 ✅（独立脚本实跑，非引用交付席输出）
- `backup_rules.xml`（full-backup-content · API ≤30）：3 条，三名齐全=True，无多余/缺失。
- `data_extraction_rules.xml`：cloud-backup 3 条 + device-transfer 3 条，各自三名齐全=True。
- 三名与键常量逐一比对：`envelope.dart:283` aiKey=`…-v1_aikey`、`:292` aiKeyLegacy=`…-v1_ai_key`、`:303` clearUndo=`…-v1_clear_undo` → 各自 `app_flutter/<键名>.json` **全部命中排除集**。

### ② 路径前缀匹配 ✅
`domain="root"` = `getDataDir()`；`FileRawStore.fileFor` = `<documents>/<键名>.json`（file_raw_store.dart:36），documents=`getDir("flutter")`=`<dataDir>/app_flutter` → 排除路径 `app_flutter/<键名>.json` 前缀/文件名**逐一匹配**（与批 3 已核口径同源，注释保留）。

### ③ F3 迁移语义复核（storage_service.dart:538-560）✅ + 双保险合理性意见
- 四分支与 §9.2 表逐条相符：旧在/新不在→写新名（temp+rename 原子）后删旧名；旧在/新在→**不覆盖新名**只删旧名；仅新名→no-op；写新名失败→旧名保留。崩溃窗口（写新名后删旧名前）→ 两名并存 → 下次启动走「新名已在」分支收敛，密钥不丢。trace 只输出分支描述无值。
- 顺序核验：迁移在 `load()` 最前（:503，先于 journal 恢复）→ journal 回滚会以**清空前快照**覆盖迁移值（权威态胜出），无冲突；`_finishCleared` 顺带删旧名残留（:1316，best-effort 注释明确，槽位表仍是 5 槽，golden 未动）。
- **双保险（②行）复核意见：合理，建议永不撤。** 迁移并不能使旧名「必然不存在」，仍有三个真实存续窗口：
  1. **更新后未启动**：迁移只在首次 `load()` 跑；系统云备份**不要求应用运行**（闲置+充电即可触发）→ 未启动窗口内旧文件可被备份带走，②是唯一防线；
  2. **迁移写失败**（按设计旧名保留，宁留不丢）：旧文件无限期滞留直到某次成功迁移或 clearAll；
  3. **写新名→删旧名之间崩溃**：两步非单原子 rename，崩溃后旧名存续到下次启动。
  加之「所有设备已完成迁移」在野外不可证明、删除该行收益为零 → **保留②为常设防线**（旧名是冻结历史常量，一行排除无维护成本）。这与交付席「迁移未跑到/失败仍可能存在 → 双保险」的自述一致，复核认可。
- 观察项（非缺陷，不阻断）：迁移不校验旧名内容合法性，垃圾内容会原样迁到新名——`FileKeyStore._decode` 对非标量 JSON 判「未配置」，无害；落点文件受 ① 行排除。

### S2/S4/S5 关闭证据 ✅
- **S2（F2）**：journal 行（③）在 full-backup-content / cloud-backup / device-transfer 三处齐全（见①）。首轮探针结论（journal 中断态含密钥明文）+ 本次排除 = 窗口封死。
- **S4（F8）**：`settings_page.dart:1045` 现为「不会被清掉：应用本身与对话历史（对话历史要单独在对话顶栏的菜单里清）。」——范围如实且给出清对话位置，关闭。
- **S5（F9）**：同步职责收进适配器本体——`StorageDataClear` 增 `onCleared` 回调，`clearAllDetailed()` 仅在 `result.ok` 时调用（backup.dart）；`data_ops.dart:88-89` 注入 `keyStore.clear`、`clearAll` 改走 `clearer.clearAllDetailed()`（:105）→ 任何走 C-8 口的调用方都自动获得缓存同步，埋雷已除。测试 J13 四分支齐备（clear_journal_test.dart:628+，假键值）。

**复核判定：F1/F2/F3 + S4/S5 全部 PASS，无新增缺口。S1/S2（P1/P2）解除合入阻断。**
