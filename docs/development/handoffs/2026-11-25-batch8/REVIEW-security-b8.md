# REVIEW-security-b8 · 批 8 安全审查（独立上下文 · 只读）

> 任务名：**review-security-b8** · 角色：fused-android-review-security · 2026-11-25
> 派发：`docs/development/handoffs/2026-11-25-batch8/DISPATCH-review-b8.md` §二
> 基线：HEAD `19cceb7` + 未提交工作区 diff（`git diff | shasum -a 256` =
> `9f40be4f…28d37`，审查开始与结束各核一次，均一致）。
> 新增源文件 `change_signal.dart` sha256 = `d9396855…4d48`（与简报一致）。
> 审查方式：**仅只读静态审查**（源码 / XML / 台账逐行）。**未执行任何测试或设备验证**
> （定向 `flutter test` 虽被允许，但测试有效性席可能正在跑变异实验，按本机单重型任务
> 约束不并跑；安全结论不依赖执行）。除本报告外未写任何文件，未 `git commit`。

## 结论

- **无 S1 阻断、无 S2 同批必修**。本批变更未引入新的数据出口、权限、依赖、组件暴露
  或敏感数据记录；分享/备份内容构造未被改动；密钥与备份排除口径未被触碰。
- 登记：**S4 × 1**（既有注释把备份排除口径写错，属未来回归诱因）、
  **S5 × 2**（旧键名密钥不在 clearAll 槽位表的既有已接受缺口；models 新增通道包依赖，
  非安全问题）。
- 阻断项：**0**。可以放行（本席安全面无阻断）。

## 一、逐项核查（派发 §二 必核 1~5）

### 1. 是否引入新的数据出口/权限/依赖 —— PASS（无）

- `git diff -- cc_helper_app/pubspec.yaml cc_helper_app/pubspec.lock` 输出 **0 字节**；
  `git diff -- cc_helper_app/android` 输出 **0 字节**（Manifest 与两份备份规则均未动，
  sha256：Manifest `42fddeb7…c04d`、`backup_rules.xml` `364c6a15…1f05`、
  `data_extraction_rules.xml` `1ae595df…74bc`）。
- 分享通道仍只分享**导出信封**：`lib/storage/backup.dart` 整文件未修改
  （sha256 `73f79e78…2f37`，`git status` 未列出）；`toShare` 仍只把 `json` 交给
  `SharePlus.instance.share`（backup.dart:212-231）；剪贴板/SAF 同（191-201 / 235-247）。
- 导出内容构造未被改：`StorageService.exportBackup`（storage_service.dart:1412-1447）
  不在本批 diff 内；payload = `coreExportPayload()` 11 键
  （core.dart:1215-1227：schemaVersion/exportedAt/threshold/notify/dnd/analytics/
  categories/items/weights/weightSettings/ledgerEntries）+ `todo`
  （todo.dart:646-664，仅 version/updatedAt/tasks）＝ 12 键，**无 aiKey、无 chat**。
- 设置页导出链仍把同一个 `json` 交给通道（settings_page.dart:855-887）；本批 diff
  只替换了「结果 → 反馈」的构造（888-899），未碰 `ops.exportBackup()` 与
  `ops.exporter.run(channel, json)`。
- 本批新增 import 仅 3 行（`git diff | grep '^+import'`）：`change_signal.dart` ×2、
  `storage/backup.dart` ×1。无新 SDK、无新权限、无新网络调用
  （新增行全文无 dio/http/socket）。

### 2. 变更信号是否携带/记录业务数据或密钥 —— PASS（只带枚举）

- `StorageChangeScope` 仅 5 个枚举值（change_signal.dart:25-37）；
  `StorageChangeSignal` 只保存 `void Function(StorageChangeScope)`
  （change_signal.dart:47-72），**无任何字符串/Map/密钥字段**；`emit` 拷贝后同步调用
  （67-72）。
- 读侧监听者只做 `state = state + 1`（data_center_controller.dart:156-162），
  带 `ref.mounted` 守护（159）与 `ref.onDispose` 退订（165）。
- 新增行日志扫描：`git diff | grep '^+'` 无 `print`/`debugPrint`/`storageTrace`/
  `key`/`secret`/`token`。既有 `storageTrace` 只输出**条数长度与
  identityHashCode**（storage_service.dart:54-56；data_center_controller.dart:539-545），
  本批**未新增调用**。
- 订阅源为应用级单例：`storageSessionProvider` 是普通 `Provider`（chat_controller.dart:121-131），
  生产由根层覆盖为已装载会话（main.dart:69-70）；`reloadFromDisk` 只复排
  `service.queue` 并 `service.load()`（agent/persisted_data.dart:132-172），
  **不换 StorageService 实例** → 信号源稳定，监听者不持有业务数据、不跨实例残留。

### 3. 清空/分享失败路径是否泄露密钥或明文备份 —— PASS（无新增泄露面）

- `commit` 只在队列返回 `ok == true` 后发信号（storage_service.dart:916-919）；
  失败/异常/回滚返回 false 且不发（885-914）。
- `TodoStore.mutate` 只在 `result['ok'] == true` 发（storage_service.dart:415-419）；
  readFailed / notFound / saveFailed 均返回 `ok:false`（383-413）。
  `TodoStore.clear` 只在删除成功时发（433-440）。
- `clearAll` 只在 `result.ok` 发（1007-1010）；`recoveryRequired` /
  `outcomeUnknown` / `failed` 不发 → 读侧保持原值，不把失败误刷成空态/失败态。
- 导出反馈只用 `ok` / `reason` / `byteSize`：`reason` 仅做字符串等值比较，
  **从不回显**（settings_models.dart:240-290）；字节数由
  `exportJsonLength(json)` 计算（settings_page.dart:892；data_ops.dart:175），
  只暴露长度。成功/取消/失败文案与 D-B7-03 要求逐条对应（取消
  `danger=false`，267-272；无法确认 `danger=true`，274-279）。
- 敏感明文仍只在既有三处：备份 JSON（内存/分享/剪贴板/SAF，用户主动选择）、
  clear undo journal（含 aiKey 槽明文，已排除系统备份）、密钥文件；本批**未新增**
  第四处落点，新源文件仅内存枚举与监听表。

### 4. 备份排除清单是否受影响 —— PASS（未动，且三行与键常量/落盘路径逐字对齐）

- 两 XML 未修改（见 §一.1 sha256）。排除三行：`…_aikey.json`、
  `…_ai_key.json`（旧名）、`…_clear_undo.json`（backup_rules.xml:33-37；
  data_extraction_rules.xml:37-41 云备份、47-51 设备迁移）。
- 键常量：`StorageKeys.aiKey = 'shelf-life-manager-v1_aikey'`、
  `aiKeyLegacy = '[REDACTED_SECRET]'`、
  `clearUndo = '{{SECRET_p5s2wm8q}}'`（envelope.dart:283 / 292 / 303）。
- 落盘路径：`FileRawStore.fileFor` = `${directory.path}/$key.json`
  （file_raw_store.dart:36），directory = `getApplicationDocumentsDirectory()`
  （bootstrap.dart:66,73）= `<dataDir>/app_flutter`，`domain="root"` 即 `<dataDir>`
  → 排除路径与真实文件名一一匹配。
- journal 是 5 槽明文快照且含 aiKey 槽（storage_service.dart:109-115），所以
  第 ③ 行排除为实质防护，仍然完整；本批未引入新的明文密钥落点。

### 5. 是否越界改动 —— PASS（无）

- `git status --porcelain -uall`：仅 4 个 `lib/` 修改 + 1 个新源文件 + 2 个新测试
  文件 + `docs/development/handoffs/2026-11-25-batch8/` 与
  `docs/testing/cycles/2026-11-25-batch8/` 未跟踪文件；
  `git diff -- docs/` 为空（既有 docs 未被改）。
- `pubspec.yaml` / `pubspec.lock` / `android/` / 其他源码均无 diff。
- 结尾复核 `git diff | shasum -a 256` 仍为 `9f40be4f…28d37`（写本报告前后一致；
  报告为新增未跟踪文件，不改变已跟踪工作区 diff）。

## 二、不适用项（本批无变更，不另设门槛）

| 面 | 判定 | 依据 |
|---|---|---|
| 后端授权 | N/A | AD-013 无自有后端；本批无网络调用、无 Token/会话逻辑变化 |
| 组件暴露 / 深链 / WebView | N/A（未变） | Manifest 未动；无新增 intent-filter/deeplink/WebView；MainActivity 既有 `exported=true`+LAUNCHER 属批 0 基线 |
| 第三方 SDK 权限 | N/A（未变） | 无依赖变更；share_plus / 自写 SAF 通道为批 7 既有 |
| 跨用户/服务端数据隔离 | N/A | 单用户本地存储，无服务端 |
| 本地多域隔离 | PASS | 模块级清空写入范围未改（仅新增刷新域映射）；`envelopeKeyScope` 未知键 → `all` 保守（storage_service.dart:125-136），不会漏刷其它域 |
| 日志 / trace | PASS | 新增代码零日志；既有 trace 编译期门控（`kStorageTrace`）且只输出长度/对象 id |

## 三、登记项（不阻断本批）

### S4-1（登记 · 文档级，未来回归诱因）：密钥文件备份排除口径的注释仍写错

- 证据：`lib/settings/key_store.dart:25-29` 注释称排除规则是
  `app_flutter/keys/` 目录，并称「路径口径待核 … 需由 Android 侧把排除路径改成
  实际密钥文件名（已回报主理人）」；但实际规则早已按**三个真实文件名**排除
  （批 3 修正 + 批 7 F1/F2），本批未改该文件。
- 影响：当前运行时**无影响**（规则正确）。若后续维护者按该注释「修正」XML 回
  `keys/` 目录，明文密钥会重新进入云备份/设备迁移（AF-3 / OV-7 破）。
- 修正要求：仅改注释（删除「待核」段、写明三个文件名排除与旧名双保险），
  由文件属主/主理人排期；本席只读边界内不写。

### S5-1（登记 · 既有已接受缺口）：旧键名密钥文件不在 clearAll 槽位表

- 证据：`clearSlots` 仅 main / prefs / aiKey（新名）/ todo / corrupted
  （storage_service.dart:109-115）；旧名仅在 `_migrateLegacyAiKey`
  「新名已在」或迁移写成功后删除（565-605），新名写失败则**旧名保留**。此时
  「清空全部数据（含密钥）」成功也不会删旧名。
- 真实风险：低。残留文件位于应用私有目录，已由两份 XML 排除（不进云备份/迁移），
  且应用只读新名（settings/key_store.dart:82-98），残留值是已不再使用的旧密钥；
  无远程可达路径。批 7 已在代码注释中明示该取舍（storage_service.dart:566-572）。
- 修正要求：不建议在本 UI 缺陷修复批顺手改（改槽位表会牵动 JS 对齐与 journal 形状，
  需架构裁定）。若产品要求「清空 = 盘上零密钥」，另立条目。

### S5-2（登记 · 分层建议，非安全问题）：models 层新增通道包依赖

- 证据：`lib/settings/settings_models.dart:20` 新增 `import '../storage/backup.dart'`，
  使 models 及其导入者（含后台 isolate `notify/background_scan.dart:27`）传递依赖
  share_plus。无权限、无运行时通道调用、无出口变化（只引用 `ExportChannel` 枚举）。
- 建议（非本批阻塞）：后续把 `exportChannelFeedback` 移到
  `settings/export_feedback.dart` 之类独立文件，保持 models 依赖轻量。

## 四、边界外观察（不构成安全结论，交正确性/测试席判级）

1. `StorageChangeSignal.emit` 未隔离监听者异常（change_signal.dart:67-72）；
   `commit` 在**写入已成功之后**调用 emit（storage_service.dart:918），若监听者抛错
   会冒到调用方，可能把一次成功写入误报为失败。当前唯一监听者只做自增且带
   `ref.mounted` 守护，实际触发面很小；请正确性席判断是否加 try/catch。
2. `exportChannelFeedback` 依赖 reason 字符串字面量 `shareDismissed` /
   `shareUnavailable`（settings_models.dart:267、274）与 `backup.dart` 的原因码耦合；
   原因码改名会**静默降级**为失败文案（不会假报成功，安全上可接受），请测试席
   判断是否需要常量收敛。

## 五、复核动作与残余风险

- 建议主理人在合入前复跑：`git diff -- cc_helper_app/pubspec.yaml cc_helper_app/pubspec.lock cc_helper_app/android | wc -c` == 0；
  并复核 `change_signal.dart` sha256 仍为 `d9396855…4d48`（本次已核一致）。
- 设备面（本席不执行）：清空全部后检查应用私有目录不残留 `…_ai_key.json`
  （即 S5-1 情形）；分享取消/失败三态的文案与颜色按 D-B7-03 复验（测试席/QA 已有用例）。
- 残余风险：仅 S4-1 的维护回归诱因与 S5-1 的本地残留（均非本批引入、均无远程可达）。
