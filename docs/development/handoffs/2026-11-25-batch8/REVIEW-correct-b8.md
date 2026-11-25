# REVIEW-correct-b8 · 批 8 正确性审查（只读 · 独立上下文）

| 项 | 内容 |
| --- | --- |
| 席位 | fused-android-review-correct（原席位路由认证失败，由通用代理承载；**独立上下文 + 只读纪律 + 未读他审结论**） |
| 冻结基线 | `12a6591` + 未提交工作区 diff。**data-b8 四文件 diff 的 sha256 = `9f40be4f064579bf12835e973a294ba3dfca2b8e3b9727e1147681f7ceb28d37`**（与派发简报逐字一致，审查全程与收尾各校验一次均未变）；两新测试 sha256 = `90e5d1e1…` / `9cc26526…`（与审查开始时一致）。⚠ 审查期间**另一席（kit-b8）** 向工作区写入了它的文件（`l1_kit_service.dart` / `kit_tools.dart` / `tool_registry_impl.dart` / kinship 新文件 / 两条 docs / node_golden），故**全仓** `git diff` 的哈希已变为 `a2407a93…`；本席未改动这些文件，上述 data-b8 范围哈希保持原值可证 |
| 变更面 | 4 改（+297/−57）+ 1 新源（`lib/storage/change_signal.dart` sha256 `d9396855…4d48`，与派发一致）+ 2 新测试；`git status` 仅此 7 项（其余为他人未跟踪 docs） |
| 不采信 | `DELIVERY-data-b8.md` 的结论；本文每条结论均由本席独立核到文件:行或用例名 |
| 只读纪律 | 未改动任何业务源码/测试/其他 docs；未 git commit；未碰设备/AVD；未再委派；工作区保持冻结 |

## 结论摘要

- **总判定：PASS（可交主理人设备复验）**。两条缺陷的验收行为在代码层与定向测试层均成立。
- **P1 阻断：0** · **P2 需修：0** · **P3 登记：10**（见 §三；均为口径/可测性/健壮性建议，不阻断交付）。
- 定向测试（单进程串行，共 38 例）：`data_center_refresh_test` 11/11、`export_feedback_test` 7/7、
  `data_center_retry_test` 2/2、`data_center_test` 7/7、`data_group_export_test` 6/6、`data_group_clear_test` 5/5。

---

## 一、逐条必核结论（派发 §一 必核 1~7）

### 1. 信号时机与失败语义 — PASS

| 写路径 | 发信号位置 | 判定与证据 |
| --- | --- | --- |
| `StorageService.commit` | `if (ok) changeSignal.emit(changeScope)` | PASS。`ok=true` 仅当 `apply` 兑现值为 `true` 且未回滚；`save()` 在 `!canWrite`/主键写失败时返回 false（`storage_service.dart:817-836`），回滚分支返回 false（`:893-903`）→ 失败/回滚**不发**。emit 在 `await queue.submit(...)` **之后**（`:918`）→ **临界段之外** |
| `TodoStore.mutate` | `if (result['ok'] == true) onChanged?.call()` | PASS。`ok` 只在 `write(next)` 成功后为真；读失败/`fn` 抛错/`next==null`/写失败均 `ok=false`（`:378-416`）；emit 在队列任务之外（`:418`） |
| `TodoStore.clear` | `if (ok) { clearDrafts(); onChanged?.call(); }` | PASS。`ok` = `rawStore.remove(todoKey)` 返回值；删除失败不发（`:432-441`） |
| `StorageService.clearAll` | `if (result.ok) changeSignal.emit(all)` | PASS。`ok=true` 仅来自 `_finishCleared()`（清空真正提交完成）；`failed`/`recoveryRequired`/`outcomeUnknown`/`busy` 均 `ok=false`（`:1293-1305`、`:1360-1375`）→ 不发；emit 在 `queue.submit` 之外（`:1008`） |
| `clearEnvelopeCollection` | 经 `commit(changeScope: envelopeKeyScope(key))` | PASS。只有一条 emit（`commit:918`），无重复发；失败由 `commit` 回滚且不发（`:1471-1490`） |
| 取消路径 | UI 层 | PASS。强确认取消直接 return，不触达 storage（`settings_page.dart:991-1002`）；`clearCompletedTodos` 的 `removed==0` 合法空态**不写盘也不发信号**（`:1520-1530`） |

- 额外核对：不存在「同一操作双发」——`clearAll` 走 `_clearAllInQueue`（内部只做原始 IO/setDB，**不嵌套 commit**），`clearEnvelopeCollection` 走 `commit`，两路互斥。
- 极小噪声（非缺陷）：`TodoStore.mutate` 在「写成功但内容等价」时也会发信号（读侧多算一次），不影响正确性。

### 2. 信号生命周期（实例稳定性 / 泄漏 / onDispose 可达） — PASS

- **实例稳定**：`StorageSession.service` 为 `final`（`agent/persisted_data.dart:72`）；`reloadFromDisk()` 只调 `service.load()` 重读 + `setDB`，**不换 `StorageService`/不换 `changeSignal`**（`persisted_data.dart:132-160`）；`todoStore` 为 `final`（`storage_service.dart:483`），`load()` 不会重建它 → 构造器里接上的 `onChanged`（`:476`）不会失效。
- **Provider 稳定**：`storageSessionProvider` 为普通 `Provider`（**非 autoDispose**，`chat_controller.dart:121`），`main.dart:70` 根层 `overrideWithValue(boot.session)` 单实例；根 `ProviderScope` 不随主题重建（`main.dart:63-87`、`app.dart:37`）。
- **泄漏**：`DataCenterRevisionNotifier.build()` 先 `addListener`、随即登记 `ref.onDispose(removeListener)`（`data_center_controller.dart:164-165`）；riverpod 3.5.0 的 `Ref.onDispose` 在重建/销毁时执行（`riverpod-3.5.0/lib/src/core/ref.dart:568`）；`NotifierProvider` 默认 `isAutoDispose=false`（`notifier/orphan.dart:86`）→ 生命周期与容器一致，onDispose **可达**。回调另有 `if (!ref.mounted) return;` 兜底（`:158`）。
- **不订阅旧实例**：notifier 在 build 时 `ref.read(storageSessionProvider)` 取当前会话（`:153`）；生产不换会话，故无「订阅到旧实例」路径（测试内每个容器各自 override、各自退订）。
- ⚠ 可测性缺口 → P3-5：`listenerCount` 已提供但**无任何用例**，`onDispose` 可达性目前只靠代码推理，未被测试钉住。

### 3. 分域正确性 — PASS

- 映射覆盖主信封三个业务列表键：`items→expiry`、`weights→weight`、`ledgerEntries→ledger`，未知键 `default→all`（`storage_service.dart:125-137`）。
- 待办域独立键：`todoStore.onChanged → todo`（`:476`）；`clearCompletedTodos` 经 `mutate` 发 `todo`（`:1529`）。
- 模块级清空只声明自己的域（`:1478`），`clearAll` 声明 `all`（`:1008`）。
- `involves` 方向正确：`changed.involves(scope)`（`change_signal.dart:42-43`）→ `all` 覆盖任意域；域信号不误触其他域。R4（隔离）+ R2（`all`）两用例共同钉住方向。
- 清体重只清 `weights`、不动 `weightSettings` → 显示单位不变，语义正确。
- PASS 依据用例：`data_center_refresh_test.dart` R1/R2/R3/R4（已复跑，11/11 绿）。

### 4. 计数/列表一致性与 AUX-AC-10 — PASS

- 主信封坏：`dataCenterCountsProvider` 先 `ensureReadable(session)`，坏 → 顶层 `DataCenterRead.failed('数据中心读取失败')`（`data_center_controller.dart:530-535`）→ 首页失败卡（页面 `data_center_page.dart:37-46`）。R9 两例（容器级 + 页面级）已复跑通过。
- 域坏：单域计数走 `_count`，仓储的 `ensureReadable(moduleKey)` 抛 `ToolReadException`（`persisted_data.dart:232-241`）→ `ModuleCount(failed:true, count:null)`（`controller:482-491, 548-554`）→ 该域「读取失败」、其余域正常；`_moduleErrors` 不会让顶层 `ensureReadable` 抛（`controller:76-83`）。
- 四个单域 Provider 只负责各自域（`:480-524`），汇总 Provider 不再重复实现逐域读（`:527-557`），`DataCenterCounts.of(module)` 形状未变（`:459-467`）→ AUX-AC-10 口径保持。
- `weightDisplayUnitProvider` 跟 `weight` 域**语义合理**（单位在 `weightSettings`，同属主信封；单位写入走 `commit` 默认 `all`）；但该 Provider 目前**无消费者**（全仓仅定义处一处引用）→ P3-4。

### 5. 既有重试时序 — PASS（含一条 P3 观察）

- `reloadStorageAndRefreshWith` 时序未改：先 `await session.reloadFromDisk()`、后 `invalidate`（`controller:118-128`）；`data_center_retry_test.dart` 2/2 绿（坏档 → 修好磁盘 → 重试 → 显示真实计数/记录），「点重试没反应」类回归未出现。
- 机制上仍成立的原因：顶层坏档时 `dataCenterCountsProvider` 在 `ensureReadable` 处**提前返回**，四个单域计数 Provider **尚未创建**，重试后首次构建即读到修好的数据。
- P3-3（登记，非回归）：域级失败（`moduleErrors`）下单域计数 Provider 会缓存 `failed`，`reloadFromDisk` 修好后**只失效 `dataCenterCountsProvider` 不会重算子域**；今日首页对域级失败不提供重试按钮（只显示「读取失败」小字），故**无用户可达路径**，且与改动前等价（改动前 `dataCenterCountsProvider` 亦只在被 invalidate 时重读）。

### 6. D-B7-03 三态映射 — PASS

- 覆盖全部 通道×结果：成功（三通道各自文案，含字节数、不含密钥）/ 剪贴板失败 / 分享 `dismissed`→中性 / `unavailable`→如实+危险 / 其他（含 `shareFailed`、异常）→调起失败 / 文件失败（`settings_models.dart:240-289`）。
- 与缺陷要求逐字对齐：取消文案「已取消分享。备份已生成，可随时再试。」+`danger=false`（`:266-271`）；调起失败维持原文案语义 + `danger=true`（`:279-283`）。
- **未误改既有口径**：剪贴板失败、文件失败、分享失败、三条成功文案与改动前逐字一致（对比 `settings_page.dart` 删除的 `_exportDoneNote`/`_exportFailNote` 原文）。
- 删方法无残留调用：全仓 grep `_exportDoneNote|_exportFailNote` 为 0；页面调用点唯一（`settings_page.dart:888-899`）。
- 页面呈现级：`SettingsNoteText` 的 `danger` → `danger-deep` / `text-sub`（`settings_widgets.dart:282-291`）；`export_feedback_test` F3/F4/F5/F6 断的是渲染出的 `Text.style.color`（7/7 绿）。

### 7. 禁改面 — PASS

- `git status --porcelain`：仅 `data_center_controller.dart`、`settings_models.dart`、`settings_page.dart`、`storage_service.dart` 四个修改 + 3 个新增（1 源 2 测试）；`pubspec.yaml/lock`、`android/`、其他 `docs/` **均未改**（`git diff --stat` 与 `git status` 双核）。
- 未新增依赖：`change_signal.dart` 零 import（纯 Dart）。

---

## 二、复跑记录（本席亲自执行，单文件 / 单进程串行）

| 命令（cwd=`cc_helper_app/`） | 结果 |
| --- | --- |
| `flutter test test/data_center/data_center_refresh_test.dart` | **+11 All tests passed** |
| `flutter test test/settings/export_feedback_test.dart` | **+7 All tests passed** |
| `flutter test test/data_center/data_center_retry_test.dart` | **+2 All tests passed** |
| `flutter test test/data_center/data_center_test.dart` | **+7 All tests passed** |
| `flutter test test/settings/data_group_export_test.dart` | **+6 All tests passed** |
| `flutter test test/settings/data_group_clear_test.dart` | **+5 All tests passed** |

未跑全量 625（归主理人）；未跑 `flutter analyze`（交付席声称 0，本席未复核，不计入本报告结论）。

---

## 三、问题登记（P1/P2/P3）

**P1 = 0，P2 = 0。** 以下 10 条均为 P3（登记/建议），不阻断本批交付。

| # | 级别 | 位置 | 事实 | 建议 / 复核动作 |
| --- | --- | --- | --- | --- |
| 1 | P3 | `cc_helper_app/lib/settings/settings_models.dart:11` | 同批把注释锚点 **OV-7 → OV-3**（`OV-7` 才是「密钥不进导出/日志；界面只显示掩码」，见 `docs/android/requirements/overview.md:119`；`OV-3` 是「不说谎」，见 `:115`）。同文件 `:124` 仍写 OV-7 → 自相矛盾 | 还原为 `OV-7`；下一行「读不出来就说读不出来（OV-3）」保留 |
| 2 | P3 | `storage_service.dart:879` + `data_center_controller.dart:291-422` | `commit` 默认 `all`：除模块级清空外，**一切业务写（含全部工具写）都让四个域同时重算**；「分域刷新」只在模块清空路径生效。与 `change_signal.dart:12-15` 的「读侧按域订阅」表述不完全一致（正确性无影响，代价是多余重读） | 若后续要拿收益：仓储 `commit` 可传本域 `changeScope`；至少在两处文档补齐口径差异。复核：`git grep -n "changeScope"` |
| 3 | P3 | `data_center_controller.dart:480-524` + `data_center_page.dart:42-45` | 域级失败（`moduleErrors`）在 `reloadFromDisk` 修复后，单域计数 Provider 仍返回缓存的 `failed`（重试目标集只有 `dataCenterCountsProvider`）。今日域级失败无重试入口 → **不可达、非回归**；但属「点重试没反应」同族风险 | 加固二选一：①`reloadStorageAndRefreshWith` 的 targets 补四个 `*CountProvider`；②`reloadFromDisk` 成功且数据有变时发 `all`。复核：新增「模块坏 → 修盘 → reload → 计数恢复」用例 |
| 4 | P3 | `data_center_controller.dart:419-441` | `weightDisplayUnitProvider` 全仓**无消费者**（仅定义），本批给它的 `ref.watch(weightRevisionProvider)` 无实际作用；体重列表的 unit 由 `WeightListData.unit` 携带（`:411`） | 删除该 Provider，或补一个真实消费点；无论哪种，`ref.watch` 属无害接线 |
| 5 | P3 | `change_signal.dart:62` | `listenerCount` 暴露后**无人使用**：`ref.onDispose` 的去订阅可达性没有测试钉住 | 在容器 `dispose()` 后断言 `service.changeSignal.listenerCount == 0`（一处用例即可覆盖 4 个 notifier） |
| 6 | P3 | `storage_service.dart:918` / `:1008` / `:418` | `emit` 在**写已成功**的返回路径上同步调用，未做 `try/catch`：将来若加入会抛的监听者，会把「写已成功」变成调用方异常（当前唯一监听者有 `ref.mounted` 保护，风险为 0） | `emit` 内部逐监听者 `try/catch`（或文档写明「监听者不得抛」）。复核：给 `StorageChangeSignal` 加一条「监听者抛错不影响 emit 返回」单测 |
| 7 | P3 | `notify/background_scan.dart:129-146` | 后台 isolate 的 `writeAckToService` 用 `service.save(...)` **直写**（不经 `commit`）→ 不发信号；ack 会改物品的 `ackAt`（数据中心物品详情可见）。跨 isolate 本就不共享 `changeSignal`，**非本批引入** | 登记为机制边界；若将来要覆盖，可在主 isolate 前台扫描路径改走 `commit` |
| 8 | P3 | `test/data_center/` | 全仓仅 `test/agent/briefing_persisted_test.dart:73` 触及 `moduleErrors`，**没有**「域坏 → 该域 failed、其余正常」的聚合级用例（AUX-AC-10 的模块级分支） | 交测试席补一条：`moduleErrors['items']` → 首页物品「读取失败」+ 其余三域真实计数 |
| 9 | P3 | `settings_models.dart:21-22` | 新 import 后连续两个空行（无格式门禁，纯样式） | 删一个空行 |
| 10 | P3 | `settings_models.dart:218-229` vs `notification_permission.dart:41-50` | `ExportChannelFeedback` 与既有 `PermissionFeedback` 形状完全重复；且为取 `ExportChannel` 让**模型层**依赖 `storage/backup.dart`（无环、编译通过） | 归并为一个 `PresentationFeedback`，或把 `ExportChannel` 提到纯模型处；非本批必修 |

---

## 四、边界与未覆盖（如实声明）

1. 未跑全量测试 / `flutter analyze` / 两条守卫脚本（归主理人与交付席）；本报告不对「625 全绿」「analyze 0」背书。
2. **工作区冻结异常（须知会）**：审查期间 kit-b8 席向工作区写入了它的文件（见上表基线行），全仓 `git diff` 哈希已非冻结值。data-b8 的 4 改 1 新源 2 新测试哈希全程未变（收尾复核一致），故本报告结论对 data-b8 范围仍有效；但「审查期间不得改动工作区」的约束在**全仓**层面已被同批另一席打破，建议主理人确认两席改动无交叉。
2. 未做变异实验（属测试有效性席；本席未改动工作区，0 残留）。
3. 未读 `REVIEW-security-b8.md` 等其他审查结论，未读 `DELIVERY-data-b8.md` 的结论部分用于判断。
4. 设备面未验证；以下三条建议由主理人设备复验时一并确认：
   - TC-201~204/206/209：清空后「BACK→对话→数据中心」即时归零（真实 ROM 上的 provider 存活假设）。
   - 分享取消（BACK）：中性文案 + 非告警色，且不出现「没能调起来」。
   - 清空全部后**冷启动**仍 0/0/0/0（信号路径之外的落盘侧回归，防止只修了进程内表现）。

## 五、一句话结论

信号层「成功才发、域内精准、临界段之外」与读侧「按域订阅 + 失败不误刷」的实现与缺陷要求一致，D-B7-03 的取消态与失败态在模型与呈现两层都可区分且未破坏同族口径；未发现阻断项，10 条 P3 可按批后排期处理。
