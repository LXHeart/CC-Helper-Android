# PA-3A 施工工单：第一章 P0-C 自动备份与换机恢复（含 P1-J 两处备份缺口收口）

- 设计依据：`docs/android/requirements/personal-agent-design-2026-12-10.md` 第一章（84–245 行）、「总则」（10–53 行）、「基线口径表」（54–66 行）。
- 写单时点基线：main `be345bc`；备份键 20、清空槽 12、journal v6、`ModuleKey` 8 值、Agent 工具 63（基线口径表已核实）。**本批开工基线与之不同**：按 README §4 批次序，开工前 PA-0A–PA-2B 已合入，开工基线以 `docs/development/personal-agent-2026-12-10/tools/census.mjs` 实测为准（推算备份键 22 / 工具 77–78 / 清空槽 15 或 14 / journal v9 或 v8 / `ModuleKey` 9），见 §6。
- 依赖声明（按 README §4 批次序改写，工单总审意见 P1）：本批排第十三位，开工前 `p1-8-multi-session` 已由 PA-0C 合入、`p1-3-ledger-budget` 已由 PA-0D 合入、PA-2B 已落 `scheduled_tasks` 备份键——归档存储键 `StorageKeys.chatArchiveKey(id)` / `chatArchiveIndex`（原分支 `cc_helper_app/lib/storage/envelope.dart` 内 :297 / :308，本次已用 `git show` 核对）与 `ledgerBudget` 开工时都已在 main。原「段二等分支合入」的前提由批次序满足；段一 / 段二只剩本批内部的施工先后（先联动键、后归档键），无外部等待。若接续运行发现 PA-0C / PA-0D / PA-2B 有未落地者（开工 census 实测与 §6 基线对不上），步骤 14–15 停下等人，不得自行从分支取代码。
- 本工单内的 5 个「工单拍板项」是核对环节指出的欠规定处，已在此定死（见「风险与待定项」）；评审员可推翻，推翻须同步改对应步骤与测试。

## 1. 目标与范围

**目标（对应设计 1.2）：**

1. 本地自动备份：仅前台检查到期（周期每天/每周/每月，默认每周；份数 2/4/8 档，默认 4），到期弹窗确认后生成，写入应用私有目录，滚动保留；失败如实提示、不删上一份可用包。
2. 应用内恢复入口：SAF 读文件 → 校验（先校验、失败不写盘）→ 强确认 → 快照兜底逐键写盘 → 逐键结果清单。
3. 收口两处备份缺口：新增 `chat.archives`（段二）与 `crossDomainLinks`（段一）两个独立备份键。
4. 换机恢复走查一遍，结果如实填进设计文档。

**明确不做项（对应设计 1.5，越界即停）：**

- 不做云端备份 / 云同步 / 多端同步。
- 不做常驻后台定时备份服务、不新增系统定时任务（Q5 已定仅前台检查）。
- 不做小程序备份 JSON 导入（B3 另批）。
- 不做备份包加密 / 密码保护。
- 不做执行记录进备份（随 P1-E 另批）。
- 不做高于当前版本的向前兼容转换；低版本备份按 Q8「尽量恢复、无法转换的键整库拒绝」。
- 不新增 Agent 工具（本章 +0；写单时点 63，施工时以开工实测 77–78 为准，见 §6）。
- 不新增清空槽、不动 journal 版本、不动 `ModuleKey`（本章口径，见 §6）。
- 不动设置页「本机数据声明」行（`cc_helper_app/lib/settings/settings_page.dart` `localData` 行，:1822–1841，系统备份说明不背书）。
- 不动 `cc_helper_app/lib/core_logic/core/core.dart` `coreExportPayload()` 11 键源（设计 1.8 明确「不动」）。
- 恢复入口不接剪贴板粘贴整份 JSON（Q6 已定只走 SAF）。
- 联动记录页 `cc_helper_app/lib/settings/cross_domain_links_page.dart` 不新增页面、不改结构（恢复后仍在此页可查）。

## 2. 涉及文件清单

**新增：**

| 路径 | 内容（符号名） |
|---|---|
| `cc_helper_app/lib/storage/auto_backup_store.dart` | 私有目录备份包管理：`AutoBackupStore`（写包、列目录、推导上次时间、滚动删最旧）；文件名 `cc-helper-backup-YYYYMMDD-HHmmss.json` |
| `cc_helper_app/lib/storage/restore_snapshot.dart` | 恢复前整库快照与回滚（Q3）：`RestoreSnapshot`（snapshot / rollback） |
| `cc_helper_app/lib/settings/auto_backup_controller.dart` | 前台到期检查与生成编排：`AutoBackupController`（周期枚举、到期判断、确认后生成、失败如实上报） |
| `cc_helper_app/test/storage/auto_backup_store_test.dart` | 备份包落盘/保留/推导测试 |
| `cc_helper_app/test/storage/saf_read_bridge_test.dart` | SAF 读通道 Dart 桥三态测试 |
| `cc_helper_app/test/settings/data_group_auto_backup_test.dart` | 自动备份 UI/控制器测试 |
| `cc_helper_app/test/storage/restore_backup_test.dart` | 恢复整链存储层测试 |
| `cc_helper_app/test/settings/data_group_import_test.dart` | 恢复入口 UI 测试 |
| `cc_helper_app/test/agent/cross_domain_backup_test.dart` | 联动键导出/恢复测试 |
| `cc_helper_app/test/storage/chat_archives_backup_test.dart` | 归档键导出/恢复测试（段二） |

**修改：**

| 路径 | 符号（本次核对行号） | 改什么 |
|---|---|---|
| `cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/MainActivity.kt` | 通道二 `cc_helper/saf_document`（`CHANNEL_SAF_DOCUMENT` :608；`METHOD_CREATE_DOCUMENT` :611；`handleCreateDocument` :246；写 intent :261） | 新增读方法 `openDocument`（`ACTION_OPEN_DOCUMENT` + `FLAG_GRANT_READ_URI_PERMISSION` + MIME_JSON，`ContentResolver` 读 UTF-8），取消/读失败/成功三态如实返回 |
| `cc_helper_app/lib/storage/backup.dart` | 头注释「备份 JSON 当前为 20 键」（写单时点 :11；开工时该注释已随 PA-0D/PA-2B 递进，以实测键数为准）；`kSafDocumentChannel` :161；`kSafCreateDocumentMethod` :164；`saveDocumentViaSaf` :172 | 新增 `kSafOpenDocumentMethod` 常量与 `readDocumentViaSaf()`（三态结果类）；头注释键数随本批 22→23→24 递进改写 |
| `cc_helper_app/lib/storage/storage_service.dart` | `clearSlots` :154（12 槽）；`kClearJournalVersion = 6` :174；`StorageBackupResult.chatTruncated` :344；`exportBackup()` :2911（导出整体排队互斥先例 :2904–2909）；逐键读失败提前返回 `*ReadFailed` 自 :2928 起（`todoReadFailed` 在 :2932 附近，恢复侧「最严分支」口径来源）；追加 9 键 :3045–3068；import 区 :42–60 无 agent（本次核实） | `exportBackup()` 追加 `crossDomainLinks`（段一）与 `chat.archives`（段二）两键，各带 `*ReadFailed` 整体失败分支；新增恢复编排入口（**不引用 agent 类型**：收「已解析 JSON + 逐键处理器映射」，负责队列临界区→快照→逐键写→回滚→结果聚合，校验与 agent 能力经 DataOps 组装的处理器注入，见步骤 7/8） |
| `cc_helper_app/lib/settings/data_ops.dart` | `DataOps` :68；`exportBackup()` :92；原因码转写 :133–137；import 区 :32 已含 `../agent/persisted_data.dart`（本次核实，settings 层 import agent 有先例） | 新增 `inspectBackupJson()`（供强确认单摘要）与 `restoreBackup()`（组装逐键处理器、执行编排、返回逐键结果清单）；新增 `crossDomainLinksReadFailed` / `chatArchivesReadFailed` 等原因码转写 |
| `cc_helper_app/lib/settings/settings_page.dart` | 「导出数据」行 :1171（描述 :1178、`onTap` :1180）；`_exportBackup()` :1281–1337；`_clearAll()` 强确认 `scopeLines` :1515–1530；「本机数据声明」:1822–1841（不动） | 数据组新增「导入备份恢复」行、自动备份状态行与周期/份数行；:1178 描述删「当前不支持在应用内恢复」并补「联动记录已包含在内」；:1518「会被清掉」行补「联动记录」 |
| `cc_helper_app/lib/settings/settings_store.dart` | `SettingsPrefKeys` :33；`SettingsPrefs` :127；`SharedSettingsPrefs` :177 | 新增两个 SharedPreferences 键：自动备份周期、自动备份保留份数（不进备份信封、不新增清空槽） |
| `cc_helper_app/lib/agent/cross_domain.dart` | `CrossDomainLink` :115；`fromJson` :204（坏行返回 null）；`PersistedCrossDomainLinkRepository` :296（`envelopeKey` :302、`maxRecords` :305、`list()` 坏行跳过 :312–315）；状态枚举五值 :81–95 | 新增**严格校验路径**（导出/恢复用；不复用 `list()` 宽容口径）；恢复复用既有 upsert 写链 |
| `cc_helper_app/lib/storage/chat_backup.dart` | 三常量 :59/:62/:65；截断标记 :68；`emptyChatBackupEnvelope` :94；`sanitizeChatBackupEnvelope` :136；体积封顶 :163–172；`voiceDeliveryPending` 去除 :233 | 归档键逐话题复用清洗器（不改 `chat` 键既有口径；如需为归档加参数化的形态适配，新增函数不改原函数签名语义） |
| `cc_helper_app/lib/storage/envelope.dart`（段二；归档键经 PA-0C 已在 main） | `chat` 键 :303；`chatArchiveIndex`/`chatArchiveKey`（原分支 :297/:308）与「不进导出备份」注释 | 本章把「不进导出备份」注释改写为「进导出备份（`chat.archives`）」，并改写合入时自带的过期「12 键」计数注释（原分支 :285，基于旧 main `c914e58`，本次 `git show` 已核对） |
| `cc_helper_app/lib/settings/settings_page.dart`（段二；两句经 PA-0C 已在 main，施工时按原文检索定位） | 归档过渡文案两句（原分支 :1092「归档话题只读，不进备份导出。」、:1109「只读留存本机，暂不包含在备份中」，本次 `git show` 已核对） | 改写为「归档话题已包含在备份中（最近 10 个话题）」；`_clearAll()` :1523「不会被清掉」行补「归档话题」 |
| `docs/android/requirements/personal-agent-design-2026-12-10.md` | 1.7 口径表、走查记录落点 | 只做**内容性修正随批改**（工单总审意见 P8 的统一口径）：①本章 1.7 口径表按实际合入进度落定（总则口径重算规则要求每批重算，属实现记录补写）；②换机走查结果如实填入。**数字回填与全文口径对齐**（附录三最终口径表、章节一览、其他章过期数字）统一归收尾批 PA-4A，本批不动 |

**复用不改（明确列出不动的落点）：**

- `cc_helper_app/lib/core_logic/core/core.dart:1264` `coreExportPayload()` 11 键（:1266–1280）。
- `cc_helper_app/lib/agent/chat_history.dart:535` `PersistedChatHistorySource.restoreFromBackup`（:532–533 纪律：校验失败 → false、不写盘、原因留 `lastError`）——只复用；其实例来自 `cc_helper_app/lib/chat/chat_controller.dart:162`（`rawStore: session.service.rawStore`），恢复编排必须复用同一实例，不得另起实例（避免双写链与在途追加交错）。
- `cc_helper_app/pubspec.yaml`：零新增依赖（`share_plus` :90 已在；SAF 读走既有自写 MethodChannel，同导出侧「零新增 pubspec 依赖」口径）。

## 3. 分步清单（按依赖排序；段一 → 段二）

1. **SAF 读通道（原生侧）**：`MainActivity.kt` 通道二新增 `openDocument` 方法——`ACTION_OPEN_DOCUMENT` + `CATEGORY_OPENABLE` + `MIME_JSON` + `FLAG_GRANT_READ_URI_PERMISSION`，结果 `ContentResolver` 读 UTF-8 字符串返回；用户取消（`RESULT_CANCELED`）与读异常分别返回「取消 / 失败原因」，不谎报；与既有 `createDocument`（:246 起）共用 pending 单飞模式但不互斥混用（读写各自的 pending 槽）。
2. **SAF 读通道（Dart 桥）**：`backup.dart` 新增 `kSafOpenDocumentMethod` 常量与 `readDocumentViaSaf()`，返回三态结果类（用户取消 / 读失败带原因 / 成功含 JSON 文本），既有写通道 `saveDocumentViaSaf`（:172）不动。
3. **备份包落盘与保留**：新建 `auto_backup_store.dart` `AutoBackupStore`——私有目录子目录 `auto_backups/`（独立于附件缓存目录，`clearAll` 不清理它）、写 `cc-helper-backup-YYYYMMDD-HHmmss.json`、列目录按文件名时间戳推导「上次自动备份时间」（工单拍板项 C：推导方案，不新增存储键）、按 2/4/8 档（默认 4）滚动删最旧、任何删除只删自动备份目录内文件。
4. **周期/份数设置**：`settings_store.dart` 经既有 SharedPreferences 通道新增「自动备份周期（每天/每周/每月，默认每周）」「自动备份保留份数（2/4/8，默认 4）」两键。
5. **前台到期调度**：新建 `auto_backup_controller.dart`——应用回前台（设置页已有生命周期观察者，`settings_page.dart:94`/`:135` 模式）与打开设置页数据组时检查到期；到期弹强确认（复用 `showStrongConfirm` 风格），确认后经 `DataOps.exportBackup()` 生成与手动导出同一份的当前键数 JSON（开工实测 22 → 23 → 24，见 §6）→ `AutoBackupStore` 落盘 → 滚动删旧；取消则什么都不做；失败如实上报且不删上一份可用包；不引入后台服务/系统定时。
6. **设置页自动备份状态行**：数据组新增「自动备份」行——主格式「上次自动备份：YYYY-MM-DD HH:mm（本地保留 N 份）」（工单拍板项 D）+ 提醒「建议导出一份到系统分享 / 文件保存，换机时用得上」；已到期未备份时改显「已 N 天未自动备份（点按可备份）」（Q5 的相对时长落在此处）；失败时就地显示原因码转写文案（复用/扩展 `data_ops.dart:133–137` 的 `_exportReason` 映射）；截断沿用 `StorageBackupResult.chatTruncated`（`storage_service.dart:344`），文案如实写「最近 500 条、约 512KB 以内」。
7. **恢复编排（存储层）**：`storage_service.dart` 新增整库恢复编排入口，**不引用任何 agent 类型、不新增 `../agent/` import**（现 import 区 :42–60 无 agent，本次核实；`agent/chat_history.dart:26–28` 正向 import storage，反向即违设计文档 :33 分层纪律，评审意见 P1）——入口只收「已解析 JSON + 逐键处理器映射（每键 = 校验 + 写）」，自己只负责编排与 IO：**整体排进既有写队列**（`queue.submit`，快照读取、逐键写、回滚同一临界区，与 `commit` / `save` / `reloadFromDisk` / `clearAll` / `exportBackup` 互斥；导出侧先例 `storage_service.dart:2904–2909` 同口径、零新原语，评审意见 P2）→ 整库快照（新建 `restore_snapshot.dart`；快照写失败 → 拒绝开始恢复，Q3）→ 逐键串行写盘（storage 侧键走各 Store 既有写链 / `RawStore` 原子写，不另起写路径；agent 侧键走注入的处理器，见步骤 8）→ 写盘中途失败回滚快照并如实报错 → 结果聚合。编排顺序固定：① JSON 可解析且为对象；② 顶层 `schemaVersion` 可识别（高于当前 → 拒绝；低于当前 → 尽量恢复，无法转换的键整库拒绝，Q8）；③ 逐键校验（校验在各键处理器内完成，见步骤 8 组装；**任一键失败 → 整库拒绝、一个键都不写**）；④ 快照；⑤ 逐键写；⑥ 回滚；⑦ 备份缺键 → 本机数据原样保留并注明「备份中无此键，未覆盖」（Q7）；恢复不写清空 journal、不触发清空槽。**逐键损坏判定统一口径（评审意见 P5）**：对话键 = `sanitizeChatBackupEnvelope`（`chat_backup.dart` 在 storage 层内，编排可直接用）；联动键 = `CrossDomainLink.fromJson` 严格路径（agent 层，经处理器注入）；其余键统一取各域读路径**最严分支**——以 `exportBackup()` 读侧逐键检查为最低共同口径（`TodoStore.isReadError`、notes / habits / schedule / sleep 各 `isReadError`、`personalMemory` 的 `!readable`、`canWrite` → `mainReadFailed`，自 :2928 起，本次核实）：凡导出侧判整体失败的读态，恢复侧同判损坏；解析后形态（信封 `version` / 键形状）的接受/拒绝范围实现时逐键枚举并写进 `restore_backup_test` 断言（与 §8 风险 7 同机制）。
8. **DataOps 扩展（第 7 步处理器的组装方）**：`data_ops.dart` 新增 `inspectBackupJson()`（解析 `exportedAt` / 备份键数 / 各域条目摘要，供强确认单）与 `restoreBackup()`（组装逐键处理器、按第 7 步统一损坏判定执行校验、调编排入口并返回逐键结果清单）；**依赖 agent 能力的处理器在 DataOps 组装并注入**（对话键 = 构造参数注入的既有 `PersistedChatHistorySource` 实例——`chat_controller.dart:162` 同一实例——的 `restoreFromBackup`；联动键 = `PersistedCrossDomainLinkRepository` 既有 upsert 写链 + `CrossDomainLink.fromJson` 严格校验；`data_ops.dart:32` 已 import `../agent/persisted_data.dart`，settings 层 import agent 有既有先例，不违分层纪律）；storage 侧键的处理器按步骤 7 最严分支口径委托编排入口实现。
9. **恢复入口（UI）**：设置页数据组「导出数据」行旁新增「导入备份恢复」行——入口描述先写「恢复会覆盖本机对应数据，请先导出一份当前数据再操作」；点击 → SAF 读选文件 → 强确认单列 `exportedAt` / 备份键数 / 各域条目摘要 →「确认恢复」执行、取消则什么都不改 → 结果清单逐键渲染「已恢复 N 条 / 备份中无此键，未覆盖 / 失败原因」，密钥行固定写「密钥不在备份中，恢复后需重新配置」。
10. **联动备份键导出**：`storage_service.dart` `exportBackup()`（:2911）在追加键区（:3045–3068 模式）追加 `crossDomainLinks`——读主信封同名键原始数组，逐条 `CrossDomainLink.fromJson` 严格校验（工单拍板项 A：**不复用** `list()` :312–315 的坏行跳过口径），任一坏行/读失败 → `crossDomainLinksReadFailed` 整体导出失败；上限沿用 `maxRecords = 200`（:305）口径，不另设 500 条/512 KiB；`backup.dart` :11 头注释键数同步（工单拍板项 E 的重算表）。
11. **联动键恢复与文案**：第 7 步编排中联动键按 `id` upsert 幂等写入（同 id 覆盖）、非法 `rule` / `status`（:81–95 五值之外）判损坏整库拒绝；恢复不重跑联动规则、不重建待办（`targetTodoId` 指向的待办是否还在由待办键恢复结果决定）；`settings_page.dart:1178`「导出数据」描述改为删除「当前不支持在应用内恢复」、补「联动记录已包含在内」（若此时应用内恢复行已落地，此句随第 9 步一并落）。
12. **Q9 联动文案**：`settings_page.dart:1518`「会被清掉」行补「联动记录」（现状文案未点名但 `crossDomainLinks` 随主信封 `main` 槽实际会被清，Q9 已定清空全部清联动记录）。
13. **口径重算（每次合入即做，贯穿全批）**：开工先跑 `docs/development/personal-agent-2026-12-10/tools/census.mjs` 实测基线并与 README §4 批次表（:85–100）对账——按批次序应为备份键 22（PA-0D 后 21 + PA-2B `scheduled_tasks`）、工具 77–78、清空槽 15（主线）或 14（回退）、journal v9（或 v8）、`ModuleKey` 9，对不上停下等人；每落一个键立即按总则方法重数备份键（`coreExportPayload` 键 + `exportBackup()` 追加键逐个点数）与清空槽、journal、`ModuleKey`（本批预期 +0）；键数随每键递进 22 → 23（段一 `crossDomainLinks`）→ 24（段二 `chat.archives`；README §4 PA-3A 行与设计文档附录三均为 24）；同步 `backup.dart` :11 注释与设计文档 1.7（仅本章表；章节一览 / 附录三归 PA-4A，见 §2 P8 边界）。
14. **（段二；归档键经 PA-0C 已在 main）归档备份键导出 `chat.archives`**：`exportBackup()` 追加读 P1-8 归档键（`StorageKeys.chatArchiveKey(id)`）与索引键（`chatArchiveIndex`）；逐话题单独构造 `{version, entries, updatedAt}` 形态走 `sanitizeChatBackupEnvelope`（各 ≤500 条、单条 ≤50000 字、附件白名单重洗、`voiceDeliveryPending` 去除）；外层信封 `{version, archives: [{id, title, entries, updatedAt}, ...]}` 按归档时间倒序、超 10 个只留最新 10 个；**总 512 KiB 定为整个 `chat.archives` 键合计**（工单拍板项 B），超限从最旧话题开始整话题丢弃（不丢话题内单条）；任一归档读失败/损坏/部分损坏 → `chatArchivesReadFailed` 整体导出失败；备份内含归档索引副本（Q4 已定包含）；`backup.dart` 注释与 `envelope.dart` 归档键「不进导出备份」注释同步改写。
15. **（段二）归档键恢复与文案**：恢复编排对每个归档按同口径逐个校验（任一归档坏 → 整库拒绝）；恢复先按索引副本恢复、再以各归档条目为准重建 `chatArchiveIndex`（索引与条目不一致以条目为准，Q4）；`settings_page.dart` 归档两句过渡文案（施工时按原文检索重新定位行号）改写为「归档话题已包含在备份中（最近 10 个话题）」；`_clearAll()`「不会被清掉」行补「归档话题」（Q9 已定清空全部不清归档话题）。
16. **换机恢复走查**：旧机导出 → 新机导入，8 域（物品/记账/待办/体重/笔记/习惯/日程/睡眠）+ 聊天历史 + 归档话题（段二后）+ 联动记录逐项对得上；走查结果（含自动备份包实测大小，Q2 遗留「需核对」）如实填进设计文档，不编造。

## 4. 测试计划

每步都有对应测试与有效断言；既有回归测试必须继续通过。测试文件均相对 `cc_helper_app/`。

| 步骤 | 测试文件 | 断言要点 |
|---|---|---|
| 1–2 | `test/storage/saf_read_bridge_test.dart`（新建，mock MethodChannel） | ① 平台返回内容 → 成功且内容逐字一致；② 用户取消 → 结果为「取消」态而非「失败」（三态可区分，与导出侧 D-B7-03 三态纪律同源）；③ 平台读异常 → 失败态带原因、不抛裸异常；④ 既有写通道回归：`test/settings/export_channels_test.dart` 全绿不改断言 |
| 3–6 | `test/storage/auto_backup_store_test.dart`（新建） | ① 文件名时间戳格式 `cc-helper-backup-YYYYMMDD-HHmmss.json`；② 写入后列目录推导「上次自动备份时间」与文件名一致，空目录 → 「从未自动备份」；③ 保留 4 档写第 5 份删最旧（按文件名时间戳比较）；④ 2 档与 8 档边界；⑤ 写包失败（注入 IO 故障）时已有包逐一仍在 |
| 3–6 | `test/settings/data_group_auto_backup_test.dart`（新建） | ① 到期判断：无记录即到期；周期三档（每天/每周/每月）边界各一例，默认每周；② 到期弹强确认，确认后才生成、取消不生成（无文件落盘）；③ 生成的包与手动导出同一键集（断言包内顶层键集合 == 期望集合，键数用精确断言随合入更新，不许写 `≥` 弱断言）；④ 状态行主格式含「上次自动备份：YYYY-MM-DD HH:mm」与「本地保留 N 份」；⑤ 到期未备份显示「已 N 天未自动备份」；⑥ 人为把某一域数据写坏 → 生成失败，状态行显示转写后文案（如 `chatReadFailed` 对应用户文案）且旧包仍在、`chatTruncated` 为真时文案含「最近 500 条」；⑦ 周期/份数改动经 SharedPreferences 持久化（重启读回） |
| 7 | `test/storage/restore_backup_test.dart`（新建） | ① 非 JSON / 非对象 → 拒绝且本机数据逐键原样；② `schemaVersion` 高于当前 → 拒绝；低于当前 → 尽量恢复，无法转换的键整库拒绝并报原因；③ 改坏任意一键（对话键构造 `sanitizeChatBackupEnvelope` 拒绝的形态、联动键放非法 `status`、其余键放脏数据）→ 整库拒绝且**逐键核对本机数据全未动**；④ 合法备份 → 逐键写盘成功、结果清单条数与备份条目一致；⑤ 备份缺键 → 本机该键原样保留且结果注明「备份中无此键，未覆盖」（Q7）；⑥ 写盘中途注入失败 → 回滚到快照、库内数据与恢复前一致、报错如实（Q3）；⑦ 快照本身写失败 → 恢复不开始；⑧ 恢复全程断言清空 journal 未新增条目（恢复不是清空）；⑨ 对话键恢复走 `restoreFromBackup`（损坏对话键返回 false 时整库拒绝且 `lastError` 留因）；⑩ 联动键同 id 重复恢复 → 记录数不增（upsert 幂等）；⑪ 恢复排入写队列后注入一笔并发用户写（如对话追加 / 记一笔账）→ 恢复完成后该写仍在（不被快照回滚抹掉）、库内无半新半旧交错（队列互斥，`exportBackup` 先例 :2904–2909 同口径）；另按步骤 7 统一损坏判定：每键的接受/拒绝范围（导出侧读态 + 解析后形态与信封 `version`）逐键枚举写进断言 |
| 8–9 | `test/settings/data_group_import_test.dart`（新建） | ① 「导入备份恢复」行存在且与「导出数据」并列，入口描述含「请先导出一份当前数据再操作」；② 强确认单列出 `exportedAt` / 备份键数 / 各域条目摘要；③ 确认单取消 → 存储数据逐键未动；④ 结果清单逐键渲染三种结果（已恢复 N 条 / 备份中无此键，未覆盖 / 失败原因）；⑤ 密钥行固定含「密钥不在备份中，恢复后需重新配置」；⑥ :1178 导出行描述不再含「当前不支持在应用内恢复」、含「联动记录已包含在内」 |
| 10–12 | `test/agent/cross_domain_backup_test.dart`（新建） | ① 导出：主信封联动数组含一条坏行（非法 `status`）→ 整体导出失败、原因 `crossDomainLinksReadFailed`（证明未走 `list()` 坏行跳过）；② 正常 200 条内全量导出、超过 `maxRecords = 200` 口径的仓储行为不变；③ 恢复：按 `id` upsert 幂等（同 id 二次恢复不重复）；④ 非法 `rule` / `status` → 整库拒绝、本机联动记录原样；⑤ 恢复后五状态（:81–95）与导出前逐一一致；⑥ 恢复不重跑规则、不新建待办（断言待办键记录数不变、联动规则执行计数不变） |
| 13 | 键数精确断言（并入 `test/storage/auto_backup_store_test.dart` 第 ③ 条与 `restore_backup_test.dart`） | 期望键集合按本批递进维护：开工实测 22 → 段一 23（+`crossDomainLinks`）→ 段二 24（+`chat.archives`），每合入一键更新精确断言并跑通（对账 README §4 预期 24；不写 `≥` 弱断言）；工具数测试钉子（README §7：census 实测与 `expect(registry.tools.length, N)` 类钉子交叉核对）本批 +0，保持开工实测值 77–78；`test/storage/storage_export_clear_queue_test.dart`、`test/storage/chat_history_backup_test.dart`、`test/agent/cross_domain_test.dart` 回归全绿 |
| 14–15 | `test/storage/chat_archives_backup_test.dart`（新建，段二） | ① 归档 11 个话题 → 导出只含最新 10 个（外层 `archives` 长度 10、顺序按归档时间倒序）；② 话题含图片附件 → 备份条目无 `data` / `base64` / `content`，只余白名单元数据；`voiceDeliveryPending` 不在；③ 单条超 50000 字 → 截断 + 标记 `……（导出时已截断）`（`chat_backup.dart:68`）；④ 合计体积超 512 KiB → 从最旧整话题丢弃直到不超限（键合计口径，拍板项 B）；⑤ 任一归档键盘上损坏 → 整体导出失败 `chatArchivesReadFailed`；⑥ 恢复：一个归档坏 → 整库拒绝、本机归档键逐个未动；⑦ 合法恢复后 `chatArchiveIndex` 与归档条目重建一致；构造索引与条目不一致的备份 → 以条目为准（Q4）；⑧ `chat` 键上限口径不变（500 条 / 512 KiB 不被归档撑爆） |
| 16 | 人工走查（无自动化） | 走查清单逐项记录，结果填设计文档；不通过的项如实记录未通过 |

## 5. 行为与边界纪律对照清单（设计 1.4 逐条，供评审员核对）

| # | 纪律（设计原文要点） | 工单落实处 | 核对方式 |
|---|---|---|---|
| 1 | 不说谎：自动备份失败、恢复校验失败、恢复写盘失败一律如实提示原因，不静默跳过、不假报成功；上一份可用备份包在失败时保留 | 步骤 5（失败如实上报不删旧包）、步骤 6（失败原因码转写文案）、步骤 7（校验/写盘失败如实报错）、步骤 9（结果清单失败原因） | `data_group_auto_backup_test` ⑥、`restore_backup_test` ②③⑥、`data_group_import_test` ④ |
| 2 | 先校验、失败不写盘：任何一键校验失败整库拒绝、一个键都不写；与 `restoreFromBackup`「损坏 → false、不写盘」同口径；不留半份库（恢复编排整体进写队列临界区，并发用户写不被回滚抹掉） | 步骤 7（③ 整库拒绝 + 队列临界区） | `restore_backup_test` ③⑨（逐键核对本机数据全未动）；并发写互斥另见 ⑪ |
| 3 | 恢复前强确认：执行前必须有强确认单并列备份摘要；取消则什么都不改 | 步骤 9（强确认单列 `exportedAt`/键数/摘要；取消不改） | `data_group_import_test` ②③ |
| 4 | 密钥永不进备份、永不恢复：备份不含密钥（OV-7）；恢复结果清单固定写明密钥需重新配置 | 步骤 9（密钥行固定文案）；自动备份包同口径（步骤 5 复用 `exportBackup()` 产物，`backup.dart` :12「不含密钥」） | `data_group_import_test` ⑤；`auto_backup_store_test` 包内容断言不含密钥键 |
| 5 | 不静默写库：备份包生成、恢复落盘不触发联动规则重跑、不重建待办、不改动备份包之外的任何数据 | 步骤 7 ⑤（只写备份内各键）、步骤 11（恢复不重跑规则不建待办） | `cross_domain_backup_test` ⑥；`restore_backup_test` ⑧ |
| 6 | 文案如实：归档/联动键落地之前，设置页继续如实写「暂不包含在备份中」，不提前承诺；落地后才改文案 | 步骤 11（联动文案随键同批落）、步骤 15（归档文案随键同批落）；段一施工期间归档两句文案（经 PA-0C 已在 main）保持原样不动 | `data_group_import_test` ⑥；段二测试改写后断言新文案（`chat_archives_backup_test` 配套 UI 断言） |
| 7 | 系统备份不背书：应用内自动备份不依赖、不承诺系统云备份/设备迁移；设置页原有系统备份说明不动 | 「明确不做项」+ 不动 `localData` 行（`settings_page.dart:1822–1841`） | 评审核对 diff 不含该行 |

## 6. 口径变化（计算过程与前后数字；按 README §4 批次序重写，工单总审意见 P1）

**备份键（本章唯一变化的口径）：**

按批次序，本批开工前 PA-0D（P1-3）与 PA-2B（P1-C `scheduled_tasks`）已合入，开工基线以 `docs/development/personal-agent-2026-12-10/tools/census.mjs` 实测为准；README §4 批次表（:85–100）推算为 **22**。写单时点 main `be345bc` 的逐键核实仍有效作为算术起点：`core.dart:1266–1280` 恰 11 键 + `storage_service.dart:3045–3068` 恰 9 键 = 20。

| 时点 | 计算 | 备份键 |
|---|---|---|
| 本批开工实测基线（README §4 PA-2B 行之后） | 写单时点 20 + PA-0D `ledgerBudget` + PA-2B `scheduled_tasks` | **22**（开工实测对账，对不上停下等人） |
| 本批段一 `crossDomainLinks` 落地 | 22 + 1 | **23** |
| 本批段二 `chat.archives` 落地 | 23 + 1 | **24** |

- **本批最终预期 24**（README §4 PA-3A 行「备份键 24」与设计文档附录三最终口径表「备份键 24」一致）；键集合精确断言随每键合入递进 22 → 23 → 24 维护（§4 第 13 步行）。
- 每合入一键立即重数：`coreExportPayload()`（`core.dart:1264`）键 + `exportBackup()`（`storage_service.dart:2911`）追加键，逐个点数。
- `backup.dart` 头注释「当前为 N 键」（写单时点 :11）每次合入同步改写；**不要照抄任何旧数字**——P1-3 分支 `backup.dart:126` 写「16 键（原 15 键 + ledgerBudget）」、P1-8 分支 `envelope.dart:285` 写「12 键」，均为旧基点 `c914e58` 的过期计数（本次 `git show` 已核对原文），以开工实测与本批递进结果为准改写。

**其余口径（本章 +0，前值以开工实测为准，README §4 PA-2B 行推算）：**

| 口径 | 开工前实测（README §4 推算） | 本批变化 | 依据 |
|---|---|---|---|
| Agent 工具 | **77–78**（写单时点 `be345bc` 为 63；经 PA-0B `notes.attachSummary`、PA-0D P1-3、PA-0D-gap 暂停/启用、PA-2B P1-C 递进） | +0 | README §4 PA-2B 行；本章不新增工具 |
| 清空槽 | **15**（PA-2A 草稿键落槽主线）或 **14**（回退；README §14 第 4 项拍板未决） | +0（联动记录随 `main` 槽清、归档不清，均不新增槽） | README §4 PA-2B 行；写单时点 12 槽名单见 `storage_service.dart:154–167` |
| journal 版本 | **v9**（主线）或 **v8**（回退） | +0 | README §4 PA-2B 行；写单时点 v6 见 `storage_service.dart:174` |
| `ModuleKey` | **9** 值（PA-0D 起 + `ledgerBudget`） | +0 | README §4 PA-0D 行；写单时点 8 值名单见 `backup.dart:55–79` |
| SharedPreferences | — | +2 键（自动备份周期、保留份数） | `settings_store.dart` 既有通道；非备份信封键、非清空槽、不进 journal，不计入上表 |
| pubspec 依赖 | — | +0 | SAF 读走既有自写通道 `cc_helper/saf_document`（`backup.dart:161`）；`share_plus` :90 已在 |

**对账口径（总审意见 P1 改写原「上限 23」句）：** 本批键数钉子以 **24** 为最终预期、按 22 → 23 → 24 递进维护，与 README §4 对账脚本一致。若开工实测与本表推算不符（例如 PA-2B 被跳过导致基线仍是 21），停下等人重算，不得自行改预期或改测试凑数。

## 7. 验收对照（设计 1.6 逐条）

| # | 验收标准（设计原文要点） | 映射 |
|---|---|---|
| 1 | 距上次自动备份 ≥7 天后启动，私有目录生成与手动导出同口径备份包；设置页如实显示上次时间与保留份数；破坏某一域后自动备份失败、如实显示原因、上一份包仍在 | `data_group_auto_backup_test` ①③④⑥ + 真机人工走查（步骤 16 记录） |
| 2 | 手动导出回归：三通道可用；20 键（设计 1.6 原文；按批次序施工时对应开工实测 22、段一后 23、段二后 24）信封完整；任一域读失败仍整体失败 | `data_group_export_test.dart`、`export_feedback_test.dart`、`storage_export_clear_queue_test.dart` 回归全绿 + 键数精确断言（测试计划第 13 步行） |
| 3 | 恢复入口：合法备份恢复，强确认单列摘要、结果清单逐键对得上；损坏备份整库拒绝、本机数据原样；密钥行提示重新配置 | `restore_backup_test` ③④⑤ + `data_group_import_test` ②④⑤ |
| 4 | 归档键：归档 11 个话题导出只留最新 10；含图片附件元数据时备份无图片数据；设置页文案落地前后如实切换 | `chat_archives_backup_test` ①②（段二）+ 文案断言（步骤 15） |
| 5 | 联动键：200 条以上导出不超上限口径；恢复后五状态与导出前一致；不重建待办、不重跑规则 | `cross_domain_backup_test` ②⑤⑥ |
| 6 | 换机走查：旧机导出 → 新机导入 → 8 域 + 聊天历史 + 归档话题 + 联动记录逐项对得上；结果填进文档，不编造 | 步骤 16 人工走查，结果填 `docs/android/requirements/personal-agent-design-2026-12-10.md`（归档项在段二完成后补齐；未完成的项如实写「未走查」，不编造） |

## 8. 风险与待定项

**工单拍板项（核对环节指出的欠规定处，本工单已定死；评审可推翻，推翻须同步改步骤与测试）：**

- **A. 联动键读口径**：导出/恢复均用严格校验路径（逐条 `CrossDomainLink.fromJson`，坏行/非法 `rule`/`status` 判损坏、整体失败/拒绝），**不复用** `list()`（`cross_domain.dart:312–315`）坏行静默跳过的宽容口径——照搬会导出「看起来完整」的残缺备份（核对与复核均判成立）。
- **B. `chat.archives` 的 512 KiB 封顶单位**：定为**整个 `chat.archives` 键合计**（文档「总 512 KiB」的字面读法）；逐话题仍单独走 `sanitizeChatBackupEnvelope`（每话题 ≤500 条、单条 ≤50000 字、白名单重洗），超总上限从最旧话题整话题丢弃。注意 `sanitizeChatBackupEnvelope` 的 512 KiB 上限（`chat_backup.dart:62`、`chat_backup.dart:163–172`）只对单信封 `entries` 生效，键级上限需另写。
- **C. 「上次自动备份时间」持久化**：定为**从私有目录最新备份文件名推导**，不新增存储键、不与清空槽/journal 联动；目录空 = 从未自动备份。代价：用户经系统「清除数据」清掉私有目录时备份包与时间戳一起消失——如实接受（卸装/清数据本就丢私有目录），不走新键方案。
- **D. 成功文案主格式**：主格式用绝对时间「上次自动备份：YYYY-MM-DD HH:mm（本地保留 N 份）」（1.3.1 口径）；Q5 的「N 天前」落在「已到期未备份」的相对提示上，不作主显示。两格式并存但分工明确。
- **E. 键数中间态**：批次序已把中间态定死——开工实测 22 → 段一 23 → 段二 24（README §4 与设计文档附录三一致）；任何写单时点或分支旧计数（20/23、分支「16 键」「12 键」）都不得写进测试期望。

**风险：**

1. **开工基线对账（总审意见 P1）**：本批预期开工基线为备份键 22、工具 77–78、清空槽 15（或回退 14）、journal v9（或 v8）、`ModuleKey` 9；开工先跑 `docs/development/personal-agent-2026-12-10/tools/census.mjs` 实测并与 README §4 批次表对账，不符即停下等人重算，不自行改预期、不改测试凑数。
2. **归档键的批次前提**：归档存储键经 PA-0C 合入 main；若接续运行发现 PA-0C 未落地（归档键不在 main），步骤 14–15 停下等人，不得自行从 `p1-8-multi-session` 分支取代码，换机走查的「归档话题」项随之顺延。
3. **行号漂移**：`chat_history.dart` `restoreFromBackup`（写单时点 :535）经 PA-0C 大改后签名/位置须复核后再接；归档文案两句（原分支 :1092/:1109）施工时按原文检索重新定位（工单只认符号与原文）。
4. **共享函数的叠加冲突**：`exportBackup()` 追加区与 `backup.dart` 头注释已经过 PA-0D/PA-2B 两批叠加，施工时按当前 main 实况接续追加，不按写单时点行号。
5. **快照开销**：整库快照（Q3）在低内存设备上的磁盘/内存开销未实测；走查时记录实测表现，超预算则报瓶颈，不静默降级为「不回滚」。
6. **自动备份包实测大小**：Q2 注明「需核对实测大小」——走查时实测记录进设计文档，不编造。
7. **低版本备份接受范围与逐键损坏判定（Q8 + 评审意见 P5）**：文档把「接受哪些旧版本」留给实现；实现时逐键枚举 `schemaVersion` 与各信封 `version` 常量，并按步骤 7 统一损坏判定口径逐键列「什么算损坏」（导出侧读态 + 解析后形态），两者一并写进 `restore_backup_test` 断言，不在工单里预设数字。
8. **到期弹窗触发面**：回前台检查已可依托 `settings_page.dart:94`/`:135` 既有生命周期观察者；全应用任意页面弹窗需根导航器（`app.dart:70` 已有 `navigatorKey` 但系深链专用）。允许实施者在「任意页弹窗（复用/新增根导航 key）」与「回前台记录到期 + 进入设置页数据组时弹窗」之间二选一，验收口径 = 「到期后用户会被询问、确认才生成」，两种都满足。

## 9. 与先行批次的文件叠加预期（按 README §4 批次序改写，工单总审意见 P1）

按批次序，`p1-8-multi-session` 已由 PA-0C、`p1-3-ledger-budget` 已由 PA-0D 在本批之前合入 main，PA-3A 是施工批、不再与未合入分支直接冲突。下表读作「开工时 main 已有的改动（须保留）+ 本批要加什么」；各「未动」判断均有本次 `git diff --stat c914e58 <分支> -- <文件>` 输出为空的依据：

| 文件 | PA-0C 带入（p1-8） | PA-0D 带入（p1-3） | PA-2B 带入 | PA-3A 本批（新增须落、既有须保留） |
|---|---|---|---|---|
| `cc_helper_app/lib/storage/backup.dart` | 未动（diff 为空；分支文件头「15 键」是旧基点计数，未进 main） | `ModuleKey` 增 `ledgerBudget`（原分支 :70）与键数注释改写（原分支 :126 的「16 键」是旧计数；本文件 +15/-6） | `scheduled_tasks` 键数注释与键数钉子同步（PA-2B 工单） | 头注释（写单时点 :11）键数随 22→23→24 递进改写；新增 `kSafOpenDocumentMethod` 与 `readDocumentViaSaf()` |
| `cc_helper_app/lib/storage/storage_service.dart` | 未动（diff 为空） | `exportBackup()` 追加区新增 `ledgerBudget` 读 + 入 payload 与 `ledgerBudgetReadFailed` 分支（+509/-8） | 追加 `scheduled_tasks` 键；`clearSlots` 尾部追加槽、journal 递进（PA-2B 工单） | 追加 `crossDomainLinks`（段一）与 `chat.archives`（段二）及各自 `*ReadFailed`；新增恢复编排；按当前 main 实况续排，不以写单行号为准 |
| `cc_helper_app/lib/settings/settings_page.dart` | 「对话」组与归档两句文案（+133；原分支 :1092/:1109） | 第六章数据组/清空文案（+28/-3） | 施工前对照 PA-2B 工单 §2（本次未核对该文件） | 「导入备份恢复」行、自动备份状态行与周期/份数行、:1178 描述改写、`_clearAll()` `scopeLines` 补「联动记录」/「归档话题」；多批共改数据组一带，逐块手工合，不以行号为准 |
| `cc_helper_app/lib/storage/envelope.dart` | `chatArchiveIndex`（原分支 :297）/`chatArchiveKey`（原分支 :308）与「不进导出备份」注释（原分支 :285 过期「12 键」计数）（+18） | `ledgerBudget` 存储键等（+228） | `scheduledTasks` 键并解冻 chat 键「槽位表已冻结」注释（PA-2B 工单） | 归档键注释改写为「进导出备份（`chat.archives`）」并把过期「12 键」计数改为当前口径 |
| `cc_helper_app/lib/agent/chat_history.dart` | 多会话/归档大改（+416/-24）；`restoreFromBackup` 签名施工时按符号复核（写单时点 :535） | 未动（diff 为空） | 未核对（施工前以 main 实况为准） | 只复用 `restoreFromBackup`，不改其实现 |
| `cc_helper_app/lib/agent/cross_domain.dart` | 未动（diff 为空） | 未动（diff 为空） | 未核对 | 新增严格校验路径；`list()`/`upsert` 既有行为不改 |
| `cc_helper_app/lib/settings/data_ops.dart` | 未动（diff 为空） | +4/-4（以 main 实况为准） | 未核对 | 新增 `inspectBackupJson()` / `restoreBackup()` 与原因码转写扩展 |
| `cc_helper_app/android/.../MainActivity.kt` | 未动（diff 为空） | 未动（diff 为空） | 未核对 | 通道二新增 `openDocument` 读方法与读侧 pending；既有 `createDocument` 写链路逐行保留 |

**写单时点 main（`be345bc`）已有、本批施工必须保留的基线（在其之上叠加 PA-0A–PA-2B 的带入，最终以开工 census 实测为准；分支里的旧计数均未含这些，逐项对照）：**

- 备份键：写单时点 9 个追加键 `todo`、`personalMemory`、`preferences`、`weeklySummaries`、`notes`、`habits`、`chat`、`schedule`、`sleep`（`storage_service.dart:3045–3068`，基线口径表）；开工前经 PA-0D 增 `ledgerBudget`、经 PA-2B 增 `scheduled_tasks` → 开工基线 **22**。
- 清空槽：写单时点 12 槽（尤其 `personalMemory`、`schedule`、`preferences`、`weeklySummaries`；`storage_service.dart:154–167`）；开工前经 PA-0D 增 P1-3 槽、经 PA-2B 增 `scheduled_tasks` 槽、经 PA-2A（拍板后）增草稿键槽 → 开工基线 **15 或 14**。
- journal：写单时点 v6（`storage_service.dart:174`）→ 开工基线 **v9 或 v8**（随槽表递进）。
- `ModuleKey`：写单时点 8 值（`backup.dart:55–79`，含 P1-1 的 `schedule` 与 P1-4 的 `sleep`）→ PA-0D 起 **9 值**。
- Agent 工具：写单时点 63（基线口径表分布；分支内旧注释如 `tool_registry_impl.dart` 头注释「todo 6 项」是滞后的，以代码 7 项为准）→ 开工基线 **77–78**。
- `StorageKeys.chat = 'shelf-life-manager-v1_chat'`（`envelope.dart:303`）——归档键的前缀来源，键名一字不改。

**口径重算表（每次合入后按此表重数，不确定写「需核对」，不编数字；按 README §4 批次序先行批次在前，工单总审意见 P1）：**

| 时点 | 备份键 | 清空槽 | journal | ModuleKey | 工具 |
|---|---|---|---|---|---|
| 写单时点 main `be345bc` | 20 | 12 | v6 | 8 | 63 |
| PA-0D（P1-3）合入后（README §4） | 21 | 13 | v7 | 9 | 71 |
| PA-2B（P1-C）合入后 = 本批开工基线（README §4；开工实测对账） | **22** | **15**（主线）或 **14**（回退，README §14 第 4 项拍板） | **v9**（主线）或 **v8**（回退） | 9 | **77–78** |
| 本批段一 `crossDomainLinks` 落地后 | **23** | 不变 | 不变 | 不变 | 不变 |
| 本批段二 `chat.archives` 落地后 = 本批最终（README §4 PA-3A 行、设计文档附录三） | **24** | 不变 | 不变 | 不变 | 不变 |

（中间批 PA-0A/0A-gap/0B/0B-gap/0C/0C-gap/0D-gap/1A/1B/2A 的口径见 README §4 批次表，此处只列对本批对账有影响的行；槽/journal 的主线与回退由 PA-2A 草稿键拍板决定，开工实测为准。附录三的最终口径对齐归 PA-4A（工单总审 P8 统一口径），本批只对账、不回填附录三。）

## 10. 实际交付与验收边界（2026-12-15）

本批从 `1f87f11b` 开工。代码 `88c32067`、总账 `8e0f3197` 已推送至 main。§1–9 保留写单时的计划，以下按提交结果补记。步骤 1–15 已实现，步骤 16 按用户决定暂缓实机操作，已在[设计文档](../../../android/requirements/personal-agent-design-2026-12-10.md) §1.10 登记待测项。

### 10.1 实际行为

- **步骤 1–6**　应用在前台检查到期，设置页「数据」组进入视口后才询问。默认每周、保留 4 份，确认后才写入 `auto_backups/`。调低保留数在下一次成功写入新包后生效。应用内清空全部保留这些文件，旧包可能仍含个人数据。卸载或系统清除应用数据会丢失私有目录，换机需另行导出。
- **步骤 7–9**　通过系统文件选择器读取 JSON，区分取消、失败与成功。先预检并展示摘要，确认后在写队列与目录事务内保存快照。缺键保留本机值。快照失败拒绝开始，写入失败按实际写集逆序回滚。启动时发现未提交快照先尝试恢复，状态无法确认时阻止业务读写。密钥和本机提醒投递凭据不进备份。
- **步骤 10–13**　联动记录严格校验，按 ID 合并。包内重复 ID、坏行或非法规则和状态导致整包拒绝。合并超过 200 条时拒绝并回滚，避免淘汰本机记录。恢复不重跑联动规则。清空全部随 `main` 清联动记录，保留归档。实测备份顶层键 22 → 23 → 24，依次加入 `crossDomainLinks`、`chat.archives`。核心 11 键不变。工具 77、清空槽 15、journal v9、`ModuleKey` 9、数据中心模块 8 均未增减。
- **步骤 14–15**　先校验全部归档，再按新到旧保留至多 10 个。整个 `chat.archives` 连同索引副本共用 512 KiB，最新话题放不下时可能一个也未入包。恢复时同 ID 使用包内正文，本机独有话题保留，按正文重建并最后写入索引。

询问出现的位置、缩减份数生效的时机、联动超限处理和归档合并方式由主会话按工单确定，见 [README §14](../README.md)。

### 10.2 文件范围与调整原因

应用共改动 54 个文件（Android 1、`lib/` 28、`test/` 25）。§2 列出的 20 个应用文件中有两处需要说明。C3 的修复经主会话同意修改 `lib/agent/chat_history.dart`，让共享历史源的独占写入覆盖快照、恢复与回滚，防止追加或归档交错。T3 还修改了 `lib/agent/cross_domain.dart` 的普通仓储满额处理，按最早创建时间淘汰已决记录，同刻取首项。恢复路径另有上限检查。原 SAF 保存方法、设置页「本机数据声明」、`coreExportPayload()`、依赖清单和金样本数据保持原样。

下表补列 §2 之外的 34 个应用文件，路径均相对 `cc_helper_app/`。

| 用途 | 实际文件 |
|---|---|
| 联动纯模型和严格解析移到存储层，写队列内读取已装载数据，归档页同步备份说明 | `lib/storage/cross_domain_link.dart`、`lib/agent/persisted_data.dart`、`lib/chat/chat_archives_page.dart` |
| 目录互斥与持锁者退出处理，按提交域通知订阅者，冷启动只补写新设备标识 | `lib/storage/file_raw_store.dart`、`lib/storage/change_signal.dart`、`lib/bootstrap.dart` |
| 后台物品提醒只合并未变化的目标，避免旧回执覆盖恢复结果 | `lib/notify/alert_storage_adapter.dart`、`lib/notify/background_scan.dart` |
| 待办改期、同目标重挂、恢复对账与跨引擎投递去重 | `lib/agent/commands/todo_commands.dart`、`lib/notify/reminder_commander.dart`、`lib/notify/reminder_engine.dart`、`lib/notify/recovery_reconciler.dart`、`lib/notify/publish_gate.dart` |
| 日程认领和顺延排程，定时任务按已消费时间防止普通扫描重复执行 | `lib/agent/commands/schedule_commands.dart`、`lib/notify/schedule_reminder.dart`、`lib/notify/scheduled_task_engine.dart` |
| 偏好持久化、导出通道及设置页清空范围 | `test/settings/auto_backup_preferences_test.dart`、`test/settings/data_group_export_test.dart`、`test/settings/export_channels_test.dart`、`test/settings/settings_b_layout_test.dart` |
| 24 键、独立存储域和清空隔离回归 | `test/memory/personal_memory_store_test.dart`、`test/storage/chat_history_backup_test.dart`、`test/storage/clear_journal_test.dart`、`test/storage/daily_plan_store_test.dart`、`test/storage/data_clear_module_test.dart`、`test/storage/sleep_store_test.dart`、`test/storage/storage_export_clear_queue_test.dart` |
| 历史损坏文件读取顺序、多会话与同目标提醒改期回归 | `test/chat/chat_history_append_bad_file_test.dart`、`test/chat/chat_multi_session_test.dart`、`test/notify/reminder_commander_test.dart` |
| 完整检查暴露的清空入口滚动、日期样本与小组件异步等待问题 | `test/chat/chat_clear_history_test.dart`、`test/chat/notes_sentinel_test.dart`、`test/widgets/widget_launch_target_test.dart` |
| 对照 JS 金样本时排除 Android 新增的两个域，另由备份测试逐域核验 | `test/l1_golden/storage_runner.dart` |

### 10.3 验证证据

- [评审留痕](../reviews/PA-3A.md)保留四次收尾核对。按编号取最后一次有证据的判定，C1–C37、T1–T19 共 56 条关闭。第二次收尾原编号 T1 与早期意见重名，该条日程回调意见记作 T18。
- C37 复现了连续改期后提醒时刻相同、库内截止版本已到 3 而排程载荷仍为 2 的问题。修复后用实际排程载荷回放，旧版本被拒，新版本只投递一次。T18 改用日程排程返回的载荷，临时将技术代由 0 改成 1 时用例失败。
- T19 原用例漏检了写盘失败前提前登记的错误。补强后，正常与免打扰两组均能分别检出提前登记和提前清理旧重试请求。还原生产代码后两条通过。另对冷启动透传和三条联动规则分别做反向对照，均命中断言。真实规则触发时可观测，导出、预检与重复恢复时三条规则均未触发。
- 23 键中间检查通过 6 文件 99 条。正式静态检查补齐 6 处跨行 `if` 花括号后通过，定向 24 文件 612 条通过，`npm run check` 通过 4,143 条 Flutter 测试及样式检查。三组测试有重叠。早期另起的一次完整检查已中止，不计入通过结果。口径对账和两次提交前守卫均通过。
- Android `:app:compileDebugKotlin` 离线首次缺 `checker-qual:3.41.0`，通过工程依赖源补齐后编译成功，产物含 SAF 读写通道。主机跨进程互斥测试使用 Python 3 与 `fcntl.flock`，应用没有新增运行依赖。

### 10.4 留给实机验收的项目

按设计 §1.10 用隔离样本核对系统选文件、手动导出和换机导入、八个业务域、活动对话、归档、联动与定时任务。另测完整自动备份包字节数、低内存快照开销、Android 文件锁与引擎退出接管、恢复中断后重启回滚、多引擎通知和真实系统调度。本批未构建发行包，未装机或走查。

日程回归覆盖了较早的同步晚于新一轮结束时，应保留已顺延的提醒。普通同步若在原提醒时刻过后才启动，既有过点规则可能撤掉此前顺延的提醒。后一场景仅做过静态核对，仍待验证。
