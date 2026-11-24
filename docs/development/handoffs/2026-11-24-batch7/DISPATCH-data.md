# DISPATCH-data · 批 7 派发简报（client-data-b7）

> 派发：主理人 · 2026-11-24。基线：`bc7c92b`（批 6 收口；全套 508 绿/analyze 0/守卫双绿）。
> 依据：`docs/android/architecture/development-plan.md` §4 批 7 + §3 C-8 契约（**签名冻结**）；
> AC：AUX-AC-05/06/07/14（aux-ui.md:98-107）+ CHAT-AC-08/09（agent-chat.md:140-141）；
> OV-2/6/7；AF-5 子项。交付对象：本目录 `DELIVERY-data.md`。

## 一、任务定位

数据带走与清空全链。批 3 已落设置页数据组**最小实现**（导出仅剪贴板、物品/体重清空在设置层、
clearAll 队列化但**无持久 journal**）；批 5 已把 exportBackup/clearAll 串行入队（D-B4-01）。
批 7 补齐 C-8 契约的**storage 层实装**与**清空对话历史**独立动作。

## 二、范围（四块）与现状差距

### A. 导出三通道（C-8 `BackupExporter` 实装）
- 现状：仅剪贴板（settings_page.dart `_exportBackup`→`_copyToClipboard`）；`backup.dart`
  仍是批 0 签名 stub；`share_plus: 13.3.1` 已锁（pubspec.yaml:81）。
- 要做：`BackupExporter` 实装三通道——①剪贴板（已有，接线）②`share_plus` 系统分享
  ③SAF 文件保存。**SAF 通道主理人裁定：自写 MethodChannel + `ACTION_CREATE_DOCUMENT`
  插件（零新依赖；批 5 Kotlin 跳转 handler 同型先例）。禁新增 pubspec 依赖**；若 AVD 上
  ACTION_CREATE_DOCUMENT 不可行，回落 share_plus 兜底+如实登记，不得擅自加包。
- 入口 UX：导出行点开**通道选择**（底部 sheet 或等价组件，用既有令牌组件；文案如实）。
  通道失败如实降级提示（OV-2），不假报成功。
- 12 键口径不变：`coreExportPayload()`+todo 信封（storage_service.dart:951 已队列化实装，
  **导出本体不动**，只做通道层）。

### B. clearAll 持久 undo journal（D-221 协议移植）
- 权威原文：小程序 `miniprogram/utils/storage.js` **clearAll()（:753-832）+ decodeJournal
  （:587-601）+ restoreJournal（:692+）**。Dart 现状 `_clearAllInQueue`
  （storage_service.dart:836-944）只有**内存**快照回滚，无持久 journal。
- 移植要点（逐条照搬 JS 语义）：
  1. 入口先读 journal 键（`StorageKeys.clearUndo`，已定义于 storage_service.dart:72-73，
     **未使用**）→ prior 存在 → `recoverNow()`（恢复优先于一切用户操作）；
  2. 快照 5 槽（CLEAR_SLOTS = main/prefs/aiKey/todo/corrupted，JS :561-564——与 Dart
     现有 5 槽一致，逐槽核对键名）；
  3. journal 结构 `{version:1, kind:"clearAllUndo", operationId, createdAt, entries}`，
     **不可变完整**；序列化往返校验失败 → `snapshotUnsupported`；
  4. **写 journal → 读回验证**（写失败=restoreJournal；读回 ABSENT=journalWriteFailed；
     读回不一致=pending `recoveryRequired/journalVerifyFailed`）；
  5. 先删主键后删附属（已有）；任一失败 → restoreJournal 回滚（已有内存版须改为基于
     journal）；
  6. **删 journal = 提交**；journal 删除 IO_ERROR → pending `outcomeUnknown/
     commitUnconfirmed`；journal 仍在 → restoreJournal；
  7. **journal 键不属 CLEAR_SLOTS、chat 键不入 clearAll**（chat_history.dart:18 冻结口径）。
- **恢复时机**：StorageService 初始化（或首次维护操作 gate 前）检查 prior journal →
  自动恢复并如实上报（恢复是消费 journal，不重复弹确认）。落点实现席定，语义按 JS。
- 全程保持批 5 队列纪律：协议整体在同一队列临界体内，**临界体内不排队**（不死锁⑤）。

### C. `DataClear.clearModule` 下沉 storage 层
- 现状：物品/体重走设置层 `_clearEnvelopeList`（data_ops.dart:137-147，批 3 先行实现，
  注明「storage 层补齐前先行」）；账目/已完成待办走工具层仓储端口。
- 要做：C-8 `DataClear` 实装于 storage 层（复用事务/journal/回滚纪律；**模块级清空不写
  clearAll 的 journal**——JS 无模块级 journal，作用域=单键，失败即原样保留+如实报错）；
  设置层改为调用 storage 层；**消除 `ClearScope` 与 `ModuleKey` 双枚举**（统一一处，
  禁两套漂移）。隔离性：只清自己域（AUX-AC-14），密钥/其余模块/chat 不受影响。

### D. 清空对话历史（全新；CHAT-AC-08/09 + AD-010③/AD-012④）
- 入口=**对话顶栏溢出菜单**（现有顶栏只有数据中心+设置两钮，chat_page.dart）；**设置页
  不得出现该入口**（AUX-AC-14 反向断言，走查会验）。
- 行为：强确认（复用 `showStrongConfirm`，文案写清「只清对话记录，不影响物品/账目/待办/
  体重与密钥」）→ 清 `StorageKeys.chat` 独立键 + 内存流同步重置（分页游标/空态如实）；
  取消=不变。业务数据/密钥/信封**完全不受影响**。
- 落点：`lib/chat/chat_page.dart`（顶栏）、`lib/agent/chat_history.dart`（clear 能力，
  走 RawStore 原子写通道）。

## 三、AC 对照（验收锚）

| AC | 断言 | 现状 |
| --- | --- | --- |
| AUX-AC-05 | 12 键信封含四模块+偏好、**不含密钥**（OV-7）；todo 读失败=整体失败 | 导出本体已有；**三通道缺 2** |
| AUX-AC-06 | 清空全部：四模块+密钥+临时态；各域空态如实；取消全保留 | 清空已有；**持久 journal 缺** |
| AUX-AC-07 | 取消=无任何变更 | 已有（强确认前不动） |
| AUX-AC-14 | 模块级只清自己域；设置页**无**「清空对话历史」入口 | 设置层实现须下沉；反向断言靠 D 落位后成立 |
| CHAT-AC-08 | 清空对话：对话清空、业务数据完全不受影响 | **全新** |
| CHAT-AC-09 | 取消=历史保留不变 | **全新** |

## 四、源码归属与单写者纪律

- 本批**单写者=你（client-data-b7）**，允许写：`lib/storage/backup.dart`、
  `lib/storage/storage_service.dart`（journal+clearModule 下沉）、`lib/storage/envelope.dart`
  （如需键常量，**不新增第三套键类**，键名归属先盘点现有 `StorageKeys`/`StorageKeys2`）、
  `lib/settings/data_ops.dart`、`lib/settings/settings_page.dart`（数据组接线）、
  `lib/chat/chat_page.dart`（顶栏溢出）、`lib/agent/chat_history.dart`（clear）、
  `android/app/src/main/`（SAF MethodChannel 插件，Kotlin）。
- **禁**：pubspec 依赖变更、lib/notify/**（批 6 域）、lib/agent/cards.dart、git commit。
- AndroidManifest 若需（SAF 无需权限——ACTION_CREATE_DOCUMENT 自带）；不改 minSdk/target。

## 五、测试要求（门禁）

1. 单测：12 键不变量（导出键集=冻结清单）、清空范围隔离（逐模块+chat+密钥不受影响）、
   取消全保留、journal 全分支（写失败/读回不一致/删槽失败回滚/删 journal IO_ERROR
   pending/启动恢复 recoverNow/snapshotUnsupported）。
2. golden：`test/l1_golden/storage_runner.dart` 已有 exportBackup 差分通道（:373）——
   journal 协议新增向量须与 Node 基线对齐（或如实登记 Android 特有分支与理由）。
3. 变异：journal 协议每失败分支、clearModule 隔离性、三通道失败降级——逐个变异红，
   备份-改写-还原，收尾 `*.bak_mut` 0 残留。
4. 守卫：`dart run tool/scan_bare_colors.dart` 0 违规 + `dart run tool/check_tokens.dart`
   71×2 一致；`flutter analyze` 0。
5. 定向测试你席自跑（flutter test 定向路径）；**全套由主理人串行跑**。

## 六、交付物（DELIVERY-data.md）

改动文件清单（含行号级说明）+ 定向测试输出 + 变异台账 + 自证（守卫/analyze）+ 遗留登记。
**不碰 AVD、不 git commit、不跑全套**（主理人集成点执行）。设备走查（三通道实测/AF-5
长 JSON 剪贴板/强确认/journal 中断恢复）由主理人走查执行。

## 七、风险与登记项

- AF-5：长 JSON 剪贴板 AVD 表现=走查实测，真机归批 8；已并文件通道，风险有出口。
- SAF 通道在 AVD 的系统文件 UI 可用性未知——不可行即按 §二.A 回落登记，不阻塞。
- `ClearScope`/`ModuleKey` 双枚举消除属重构，回归面=settings 数据组全部用例，须全绿。
