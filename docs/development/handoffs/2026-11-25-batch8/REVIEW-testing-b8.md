# REVIEW-testing-b8 · 批 8 测试有效性独立审查（D-B7-02 数据中心刷新 / D-B7-03 分享三态）

> 审查席：`fused-android-review-testing` · 实例任务名 **review-testing-b8** · 2026-11-25。
> 对象：批 8 未提交工作区（基线 `12a6591` + diff，含 4 改 + 1 新源文件 + 2 新测试文件）；
> 交付件 `DELIVERY-data-b8.md`（其结论**不采信**，逐条独立核）。
> 方法：**只读审查 + 定向复跑 + 变异抽验**（备份→变异→跑定向→还原→sha256/diff 双校验；
> 变更加密集中在 `cc_helper_app/lib/` 的 2 个文件，仓库 0 残留，不 commit，不碰设备）。
> 报告路径：`docs/development/handoffs/2026-11-25-batch8/REVIEW-testing-b8.md`（本席唯一写入文件）。

---

## 一、结论摘要

**总评：两个缺陷的核心机制都有行为级/呈现级断言，抽样变异全部可复现（台账 5 条全量抽验全红），
契约与 Mock 边界正确；无 P1。有 1 项 P2 须在收口前补测（四行模块清空只有账目一行被自动化钉住，
错映射探针全套绿），另有 7 项 P3 登记。结论：REVISE（补 P2 的 2~4 条用例后收口），
设备复验仍必须（分享取消的真实平台码与四行 UI 全链）。**

| 维度 | 判定 |
| --- | --- |
| R1~R9（D-B7-02 · 11 例） | ✅ 断言是**容器级/页面级行为断言**（值 + 列表 + 重算次数组合）；M1/M2/M3 抽验全红 |
| F1~F7（D-B7-03 · 7 例） | ✅ 页面级取**实际渲染的 `Text.style.color`** 与文案；M4/M5 抽验全红，色调断言可证伪 |
| AC 去向（D-B7-02 六条） | ⚠️ 六条均有落点，但「模块级清空四行」只自动钉住**账目**一行（P2-1） |
| AC 去向（D-B7-03 五条） | ✅ 五条均有落点；F7 属重复覆盖（P3-4），非页面接线证据 |
| 变异台账（5 条） | ✅ **5/5 全量抽验**逐条真红、红点与台账一致；台账外探针 2 条（1 绿=盲区，1 红=追加保护） |
| 既有 607 条 | ✅ 基线时无既有测试文件改动、无 `skip`/放宽；新增 18 例与 625−607 相符（全量未由本席复跑） |
| 假绿/注入态 | ⚠️ R6b 不能证伪「误刷新」（P3-6）；R1/R5 列表断言无前置缓存（P3-1）；F7 不触达页面（P3-4） |
| 证据适用性 | ✅ 本席复跑与变异均针对交付态（data 子集 diff sha 与派发件一致）；全量/analyze/守卫/设备未由本席执行 |

---

## 二、基线与证据适用性（本席实测）

### 2.1 冻结基线核验

- 开工时整体 `git diff` sha256 = `9f40be4f064579bf12835e973a294ba3dfca2b8e3b9727e1147681f7ceb28d37`
  —— 与派发简报一致；`change_signal.dart` sha256 = `d9396855…4d48`，与派发记录一致。
- 抽验全程按文件备份到 **`/tmp/cc_b8_review_backup/`（仓库外，可删）**；最终 7 个受审文件
  逐个 sha256 与备份一致（表 2.2），**仓库内 0 变异残留**；四个实现文件的
  `git diff` **子集** sha256 仍 = `9f40be4f…28d37`（即交付态逐字未变）。

| 文件 | sha256（受审交付态 = 还原终态） |
| --- | --- |
| `lib/storage/change_signal.dart` | `d9396855f3df303f56c9fd906ce40c74a6a1d611ec919132dc01d5b2fbf24d48` |
| `lib/storage/storage_service.dart` | `27fb6ec804f72642a7d36fcf5057089d0bcac3072b5c04e5f66d5f882451df4b` |
| `lib/data_center/data_center_controller.dart` | `61466298f027b81cad9ad00368c583ef1c5bd71f69931ac9a66929a40f8b0704` |
| `lib/settings/settings_models.dart` | `4b1c6840790aeaa59ddebf07ec0a118024e0f9839cb28d5054ea4e14113c27fd` |
| `lib/settings/settings_page.dart` | `e006850eba8486880028b87c77463dc5fe40bbd3b89d156c697f80733f6a6166` |
| `test/data_center/data_center_refresh_test.dart` | `90e5d1e192fb62ac20915e66474a83dbee471b8e19c85c5fad9e653edc21d978` |
| `test/settings/export_feedback_test.dart` | `9cc2652694f8a0100d017e127a3f8ac18d8b7e45c6dd080e188a36f612f5f825` |

### 2.2 平行漂移（非本席写入，如实登记）

审查期间工作区出现**其他席位的在飞改动**：`client-kit-b8` 新增/修改
`lib/core_logic/kit/{kinship,kinship_data}.dart`、`lib/agent/{l1_kit_service, tools/kit_tools, tools/tool_registry_impl}.dart`、
`lib/chat/chat_controller.dart`、`test/agent/{tool_registry,kit_tools,kit_lunar_kinship_tools,agent_loop}_test.dart`、
`test/core_logic/kinship_data_test.dart`、`test/l1_golden/kinship_*`、`tools/node_golden/*`；主会话更新
`docs/android/{WORKING-CONTEXT,history/decisions}.md`（该名单在审查期间持续增长，以实际 `git status` 为准）。
→ 整体 diff sha 因此变化；**本席受审的 7 个文件未受影响**（表 2.2），本报告结论只适用于
**data-b8 的 7 文件交付态**。测试进程可能在编译期带入 kit 改动（`persisted_data.dart` 传递导入），
但两个新测试文件不执行 kit 路径；最终复跑（在并发改动已出现后执行）仍全绿（§六）。

### 2.3 本席实际命令（全部串行、单进程）

```
cd cc_helper_app
flutter test test/data_center/data_center_refresh_test.dart      # +11 全绿
flutter test test/settings/export_feedback_test.dart             # +7  全绿
flutter test test/data_center/data_center_retry_test.dart        # +2  全绿（既有 D-B3-01 回归）
flutter test test/storage/data_clear_module_test.dart            # +9  全绿（探针 A 下）
```

环境：Flutter 3.50.1 / Dart stable（本机）。未执行全量 `flutter test`、`flutter analyze`、
守卫脚本、设备/AVD —— 按派发归主理人/QA。

---

## 三、断言有效性核对（逐用例）

### 3.1 `data_center_refresh_test.dart`（11 例）

| 用例 | 断言性质 | 独立核验与备注 |
| --- | --- | --- |
| R1 清空账目（:178-208） | **容器级行为**：先读建缓存 → 清空 → 账目 0 / 其余 2/2/1；`ledgerList` 空 | 有效；M1 红。**列表断言无前置缓存**（清空后才首次读列表）→ 不构成列表陈旧性证明（P3-1） |
| R2 清空全部（:210-233） | 四域全 0 | 有效；M1 下仍绿（clearAll 独立发信号），探针 B（摘 clearAll emit）红 → 该路径确被钉住 |
| R4 分域刷新（:237-279） | `container.listen` 计四域重算次数 | **组合断言有效**；M2（映射一律 all）唯一红点。M1 下亦红（账目域不重算） |
| R5 新增账目（:282-313） | 计数 3→4 + 列表 4 条 | 有效（走 `PersistedLedgerRepository.add`，与工具层同一仓储/写入通道）；列表无前置缓存（P3-1） |
| R6 写失败（:316-355） | 值保持 3/2 + **四域重算次数不变** | **组合断言有效**；M3（无条件 emit）唯一红点。失败注入为 `failWriteKeys`（合理故障注入，非冒充用户态） |
| R6b 取消（:359-425） | 页面级：进数据中心看到 3 → 设置强确认取消 → 再进仍 3 | 证明「取消不清数据」（AUX-AC-14）；**不能证伪“误刷新”**（取消本就无写；即使误发信号值也为 3）→ 不得当作刷新守卫（P3-6） |
| R7-1 页面级清空（:429-487） | 页面：3 → 退出 → 清空 → 再进 0，2×2 不变 | 有效；M1 红。清空由**测试按钮直调 `DataOps`**，未走设置页确认（P3-5） |
| R7-2 列表页陈旧（:489-540） | **先看列表** → 退出 → 清空 → 再进 → 记录消失 + 空态 | **唯一真正的列表陈旧性用例**；M1 红 |
| R8 新增待办（:544-569） | 待办计数 2→3 | 有效；走 `PersistedTodoRepository.add` → `TodoStore.mutate` → `onChanged`（storage_service:418/476）→ 钉住待办信号接线。M1 下绿（待办不走 commit）符合预期 |
| R9-1/R9-2 坏档（:573-602） | 容器 failed + 页面失败卡 | 有效（主信封损坏→顶层 failed，不伪装空库）。**域级损坏“其余域正常”不在 R9 内**（P3-2） |

### 3.2 `export_feedback_test.dart`（7 例）

| 用例 | 断言性质 | 独立核验与备注 |
| --- | --- | --- |
| F1 三态模型（:134-178） | 文案 + `danger`；取消态反向断言 `isNot(contains('没能调起来'/'没能确认'))` | 有效；「F2」不是独立用例，是 F1 内的反向断言（P3-3） |
| F1b 剪贴板/文件（:180-197） | 失败文案 + `danger=true` | 有效；与既有 `data_group_export_test.dart` S3/S4b 的页面级文案互补 |
| F3 取消（:201-218） | **页面级**：真点导出→系统分享，取 `SettingsNoteText` 的 `text` 与实际渲染 `Text.style.color`；断言 `text-sub` 且非 `danger-deep` + 反向文案 | **最强的一条**；M4（文案回退）与 M5（仅 danger 翻转）均红 → 色调断言可证伪，非装饰 |
| F4 成功（:220-233） | 页面级：成功文案 + `text-sub` | 有效；字节数只在 F1 断言（`128 字节`），页面级未断（可接受） |
| F5 调起失败（:235-248） | 页面级：失败文案 + `danger-deep` | 有效；注意：若 share 通道根本不可达（插件缺失）同样落到 `shareFailed`，F5 单独不能证明“调起过再失败”——F4 的可达性断言补上了这一环 |
| F6 无法确认（:250-262） | 页面级：`没能确认分享结果` + `danger-deep` | 有效 |
| F7 同族核对（:266-289） | 只调用 `NotificationPermission.exactAlarmFeedback` 三态断言；**未点击设置页两行、未断言页面渲染** | **重复计覆盖**：与 `exact_alarm_feedback_test.dart:96-135` 同义，且不能反向钉住页面接线（P3-4） |

**Mock 边界核验（✅）**：F3~F6 的 Mock 在 **share_plus 方法通道**（`dev.fluttercommunity.plus/share`），
不是 Mock 应用映射函数；`exportChannelFeedback` 与 `StorageBackupExporter.toShare` 均为真实现。
核对 share_plus 13.3.1：`_statusFromResult` 为 `''→dismissed`、`'…/unavailable'→unavailable`、其余→success；
Android `ShareSuccessManager` 在取消时回调空串 → 测试用 ``''``/`'…/unavailable'`/`'success'` 是**忠实桩**。
数据面用 `FakeRawStore`（存储原语边界），计数/仓储/清空事务全为真实现 —— 未见“注入 provider 状态冒充用户操作”。

---

## 四、AC / 断言去向（逐条）

### 4.1 D-B7-02（派发 §二 验收行为 1~6）

| # | 验收行为 | 落点 | 判定 |
| --- | --- | --- | --- |
| 1 | 模块清空成功 → 不重启 → 被清域 0/空、其余与密钥/对话不变 | R1（账目，容器级）+ R7-1/7-2（账目，页面级）；既有 `data_group_clear_test.dart` D3（物品**取消**）/D4（清空全部）、`data_clear_module_test.dart`（四行**盘面**） | ⚠️ **部分**：账目有自动化钉住；**物品/体重/已完成待办清空后的数据中心刷新无任何断言**（P2-1；探针 A 实证） |
| 2 | 清空全部 → 四域全 0 | R2（容器级） | ✅（页面级未单列，设备 TC-B8-102 覆盖） |
| 3 | 清空失败/取消 → 数值保持原值、不误刷新 | R6（失败 + 重算次数，容器级）+ R6b（取消，页面级） | ✅（R6 是“不误刷”的唯一守卫；R6b 只证明取消不清，见 P3-6） |
| 4 | 读完数据中心 → 对话新增 → 返回反映新值 | R5（账目计数+列表）、R8（待办计数） | ✅ 容器级；页面级“返回后再进入”仅对清空（R7）有，对“新增”无（可接受，设备 TC 覆盖） |
| 5 | 读盘失败/损坏仍如实“读取失败”，不变假空态 | R9-1/R9-2 + 既有 `data_center_test.dart:233`、`data_center_retry_test.dart:105/148`（本席复跑 2/2 绿） | ✅ 主信封损坏；**域级损坏“其他域正常”无数据中心层用例**（P3-2） |
| 6 | 遵守“先 reloadFromDisk 完成后 invalidate” | 代码路径未改（`data_center_controller.dart:118-129`）；既有 retry 两例复跑绿 | ✅ 本批刷新无重载窗口；未发现“点重试没反应”回归（见 §九 说明） |

### 4.2 D-B7-03（派发 §三 验收行为 1~5）

| # | 验收行为 | 落点 | 判定 |
| --- | --- | --- | --- |
| 1 | 分享完成 → 现成功文案（字节数、无密钥）+ 普通样式 | F1 + F4（页面文案/颜色）+ 既有 S2 | ✅ |
| 2 | 用户取消 → 中性文案、无“没能调起来”、`danger=false` | F1（文案/danger/反向）+ F3（页面文案/渲染色） | ✅（M4/M5 双红证伪） |
| 3 | 调起失败/无法确认 → 如实失败、告警样式 | F1 + F5 + F6 | ✅ |
| 4 | 剪贴板/文件通道口径一致（如无必要不改） | F1b + 既有 S3/S4b；实现文案与旧 `_exportFailNote` 逐字一致 | ✅（danger 的页面色只在 F1 模型级；由 `SettingsNoteText`（`settings_widgets.dart:282-292`）单一映射保证） |
| 5 | 同族：`_openNotificationSettings`/`openExactAlarmSettings` 口径不被破坏 | F7 + 既有 `exact_alarm_feedback_test.dart`（页面级，本批未改、基线绿） | ⚠️ F7 本身不触达页面接线（P3-4）；实际保护来自“该两处代码未改 + 既有页面级用例” |

---

## 五、问题清单

### P1（阻断）
无。

### P2-1 四行模块清空只有“账目”一行被自动化钉住；错映射探针全套绿

**证据**
- 新用例只清账目：`data_center_refresh_test.dart:195`（`ops.clearModule(ModuleKey.ledger)`）、R6/R7 同。
  `items`/`weights`/`completedTodos` 的**成功清空 + 数据中心刷新**无任何用例。
- 既有“证据”不覆盖刷新：`data_group_clear_test.dart:172-188` 是**取消**（item），`:190-236` 是清空全部；
  `data_clear_module_test.dart:165-285` 只断盘面/返回码，不读数据中心 provider。
- **本席台账外探针 A**：把 `storage_service.dart:127-128` 的 `'items' → expiry` 改成
  `'items' → ledger`（清物品时只刷账目、物品计数保持陈旧）→ `data_center_refresh_test.dart` **11/11 全绿**、
  `data_clear_module_test.dart` **9/9 全绿** → 该用户可见复发**无测试会红**。
- 对照：同族的待办 `onChanged` 接线被 R8 钉住（R8 走 `TodoStore.mutate`），所以 `completedTodos`
  的主要风险较低；物品/体重依赖 `envelopeKeyScope` 的**两个未测分支**。

**影响**：D-B7-02 的修复要求写明“模块级清空（账目/物品/体重/已完成待办）同修”；交付报告 §一/§四
“两个缺陷的验收行为全部成立并有测试钉住”对这三行不成立。若后续有人改坏映射，P2 缺陷会在这两行复发且无红灯。
设备计划 TC-B8-101/I（四行逐个、先建缓存）能兜底，因此**不判阻断**，但自动化回归缺口须在本轮闭。

**闭合补测要求（只此一组，不再追加）**——`test/data_center/data_center_refresh_test.dart`：
1. 容器级：`清空物品`（`ModuleKey.items`）→ `expiryCount=0`，ledger/todo/weight 原值；可选加
   R4 式监听断言“只有 expiry 域重算”。
2. 容器级：`清空体重记录`（`ModuleKey.weights`）→ `weightCount=0`，其余原值。
3. 建议同组补一条：预置 1 条已完成 + 1 条未完成 → `清除已完成待办` → `todoCount=1`（钉住
   `clearCompletedTodos → mutate → onChanged` 的接线；R8 已间接钉住 hook，本条为定向 smoke）。
4. 台账同步补两条变异（`items→ledger`、`weights→expiry` 或 `weights→ledger`），要求**新增用例必红**；
   已用探针 A 证明“当前套件在该变异下全绿”。
5. 复跑：`flutter test test/data_center/data_center_refresh_test.dart`。

### P3-1 非账目域的**列表/单位**刷新 watcher 未被钉住

- 新加 watch：`expiryListProvider`(:291)、`expiryCategoriesProvider`(:314)、`todoListProvider`(:365)、
  `weightListProvider`(:393)、`weightDisplayUnitProvider`(:422)；**只有账目列表被 R7-2 钉住**。
- R1(:206)/R5(:310) 的列表断言在清空/新增**之后**才首次读列表 → 无缓存前提，删掉 watch 仍绿。
- 建议：至少补一条物品列表陈旧性（先看 `ModuleListPage(items)` → 清空物品 → 再进 → 空态）
  与一条显示单位刷新（改斤 → 数据中心体重列表/详情显示斤，不重启；AUX-AC-04 的数据中心腿）。
  登记即可，不阻断本轮（列表口径已由 R7-2 的同类机制间接证明）。

### P3-2 AUX-AC-10「某模块损坏 → 该域失败、其余域正常」无数据中心层用例

- R9 只注入**主信封整体损坏**（顶层 failed）；`moduleErrors`（如 `items` 非数组）路径的
  数据中心计数/页面（该域 `failed=true`、其余正常）无用例；该路径的既有断言只在简报侧
  （`briefing_persisted_test.dart:66-95`）。
- 本次把四域计数拆成独立 Provider，正是“一域坏不牵连”的代码落点，建议补一条
  （seed `'items': 'oops'` → `expiryCount.failed=true`，其余三域正常；页面仅物品行显示“读取失败”）。

### P3-3 台账/映射的用例标签折叠，交付表述过宽

- `R3`（隔离）不是独立用例（折在 R1 内），台账却按 R1~R9 列表；
  `F2` 不是独立用例（折在 F1 内），M4/M5 台账写“红了 F1/F2”，实际红点只有 F1/F3。
- 交付 §四 把 AUX-AC-14 的自动化证据指向 D3/D4，但 D3 是取消、D4 是清空全部，**不覆盖模块清空刷新**（见 P2-1）。
- 建议：修报告表述，不修代码；台账只列**独立用例名**。

### P3-4 F7 属重复计覆盖，且不能反向钉住设置页接线

- F7 只调用 `NotificationPermission.exactAlarmFeedback` 三态，与 `exact_alarm_feedback_test.dart:96-135`
  同义；它 pump 了 `SettingsPage` 但**未点击**“通知权限/准时提醒”两行，也不断页面呈现。
- `_openNotificationSettings`/`openExactAlarmSettings` 若被改坏（如丢弃 feedback），F7 仍绿。
- 建议：删除 F7 并引用既有页面级用例，或改成页面级（点行 → 断言 `SettingsNoteText` 文案/颜色），
  参照 `exact_alarm_feedback_test.dart:147-230`。

### P3-5 “页面级”清空成功链未走设置页 UI

- R7-1/R7-2 的“清空”由测试按钮直调 `DataOps.clearModule`；R6b 只覆盖**取消**；
  设置页“清空账目 → 强确认确认 → 反馈 → 回数据中心”的完整用户链无 widget 用例
  （D-B7-02 正是在该链上被设备走查发现）。设备 TC 可兜底，建议补 1 条端到端 widget 用例。

### P3-6 R6b 不能证伪“误刷新”，不得作为刷新守卫计入

- 取消路径不产生写；即使实现错误地在取消时 emit，计数仍为 3。R6b 的价值是“取消不清数据”
  （AUX-AC-14），不是“失败/取消不误刷”。后者只有 R6 的重算次数断言（M3 已证其有效）。
  台账/映射里不要把 R6b 计入“不误刷”证据。

### P3-7 变更信号的生命周期/退订无测试

- `StorageChangeSignal.listenerCount`（`change_signal.dart:62`）注释为“测试可观测”，但**全仓库无任何测试使用**；
  无用例验证 container dispose 后监听器被移除、或 `emit` 对已销毁 notifier 不抛（`ref.mounted` 守卫）。
- 建议：补一条 `ProviderContainer` 级用例：读计数（建监听）→ `dispose` → `emit` 不抛且
  `service.changeSignal.listenerCount` 归零。

---

## 六、变异台账抽验与台账外探针（实测）

> 每条：sha 校验交付态 → 改单文件 → 跑定向 → 记录红点 → `cp` 还原 → sha256 + `diff -q` 校验。
> 全部通过；受审 7 文件终态与备份逐字一致（§2.2）。

| # | 来源 | 变异 | 定向文件 | 实测 | 红点 |
| --- | --- | --- | --- | --- | --- |
| S1 | 台账 M1 | `storage_service.dart:918` 摘掉 `if (ok) changeSignal.emit(...)` | refresh | ✅ 红 `+6 -5` | R1、R4、R5、R7-1、R7-2（与台账一致） |
| S2 | 台账 M2 | `envelopeKeyScope` 一律 `all`（:126-135） | refresh | ✅ 红 `+10 -1` | R4（唯一，与台账一致） |
| S3 | 台账 M3 | `commit` 无条件 `emit`（:918） | refresh | ✅ 红 `+10 -1` | R6（唯一，与台账一致） |
| S4 | 台账 M4 | `settings_models.dart:269` 取消文案改为“没能调起来”（danger 保持 false） | export | ✅ 红 `+5 -2` | F1（含“F2”反向断言）、F3（页面文案） |
| S5 | 台账 M5 | 同上，仅 `danger: true`（文案保持中性） | export | ✅ 红 `+5 -2` | F1（danger）、F3（**渲染色断言**）→ 证明呈现级断言非装饰 |
| P-A | **台账外探针** | `envelopeKeyScope('items') → ledger`（错映射） | refresh + data_clear_module | ⚠️ **全绿 11/11 + 9/9** | 无 → **盲区成立**（P2-1） |
| P-B | **台账外探针** | `clearAll` 摘掉 `if (result.ok) changeSignal.emit(all)`（:1008） | refresh | ✅ 红 `+10 -1` | R2 → 清空全部路径有独立守卫（台账未列但确被钉） |

- 还原后最终复跑：refresh **+11 全绿**、export **+7 全绿**；四个实现文件 `git diff` 子集 sha
  仍 = `9f40be4f…28d37`（= 派发基线）。
- 结论：台账 5 条**全量抽验可复现**，未发现“声称红而实际不红”；但台账**未登记** P-A 类盲区，
  也未登记 P-B 这条真实保护（两方向都应补记）。

---

## 七、既有 607 条完整性（基线快照）

- 开工时 `git status`：仅 4 个实现文件 `M` + `change_signal.dart`、两个新测试文件、两个 docs 目录 `??`；
  **无既有测试文件被修改/删除**，`grep` 全 `test/` 无 `skip:`/`@Skip`/`solo:` 命中 → 不存在本批放宽或跳过。
- 两个新文件的用例声明数：**11 + 7 = 18**，与 DELIVERY“625 = 607 + 18”的增量相符；
  静态全库声明数因并发 kit-b8 新测试而变动，**625 全量未由本席复跑**（按派发归主理人门禁），
  本席只确认增量与“既有测试零改动”。

---

## 八、盲区与设备面必须补的断言（交主理人/QA 执行）

D-B7-02（设备）：
1. **四行逐个**（账目/物品/体重/已完成待办）：每行前**先进数据中心建立缓存** → 设置清空 → 强确认 →
   BACK → 数据中心不重启，断言被清域 0/空态、其余三域与密钥/对话不变（AUX-AC-14）。
2. 清空全部（先建缓存）→ 四域 0；**取消**（模块行与清空全部各一次）→ 数值原样。
3. 对话新增一条账目/待办 → 数据中心计数/列表 +1（不重启）；建议再抽物品/体重各一条。
4. 主信封写坏 → 数据中心失败卡（非空态）→ 修好后点“重试” → 真实数据；再补一次**域级**损坏
   （如 `items` 结构非法）→ 仅该域“读取失败”、其余正常。
5. 冷重启复核四域（磁盘 ground truth 与 UI 一致）。

D-B7-03（设备，L1 取证）：
6. 分享面板成功调起 → BACK 取消 → 反馈为“已取消分享。备份已生成，可随时再试。”且为**中性色**
   （截图/目验），**不得**出现“没能调起来”。
7. 真分享到**会回报结果的接收方** → 成功文案（含字节数、不含密钥）；无可用接收方时记
   “成功文案未取证”，不得用取消分支代替。
8. 无可分享目标/平台异常 → “没能调起来”+告警色；`unavailable` 文案如可构造则一并取证。
9. 文件通道取消/失败现文案（“没能存成文件”）与样式不变（同族核对）。
- **残余风险（登记）**：Android `share_plus` 的“取消”判定依赖接收方广播；分享给不支持回报的应用时，
  平台也可能回空串 → 界面会显示“已取消分享”而用户实际已分享。单测 Mock 无法区分，设备取证时
  应至少验证一个**会回报**的接收方；若环境不具备，按“文案在部分接收方下可能不精确”登记，
  不以 Mock 绿灯替代设备结论。

---

## 九、对派发必核项的逐条回答

1. **断言层级**：R1~R9 为容器级值/列表/重算次数断言；R6b/R7/R9-2 为真实页面交互；
   F3~F6 取**渲染出的 `Text.style.color`** 与文案（M5 证伪性通过）；未见“只断返回码”“只断模型字段”作为唯一证据。
2. **覆盖缺口**：见 P2-1（四行只钉一行）、P3-1/P3-2/P3-5。失败/取消/损坏/分域隔离**均有**用例，
   但“域级损坏其余域正常”和“失败不误刷”的证据只有一部分（R6/R9）。
3. **变异抽验**：台账 5 条**全量**复跑全红、红点与台账一致；台账外 2 条探针（P-A 盲区 / P-B 追加保护）；
   0 残留（sha256 + diff 双校验）。
4. **既有 607**：无改动/无跳过；新增 18 例；全量 625 未由本席复跑。
5. **盲区与设备断言**：见 §八；其中分享取消的真实平台语义、四行 UI 全链、域级损坏是必修项。

---

## 十、未执行与限制 / 边界声明

- 未执行：全量 `flutter test`、`flutter analyze`、`tools/check_tokens.dart`、`tools/scan_bare_colors.dart`、
  设备/AVD/MCP、git commit —— 按派发归主理人/QA；本席未采信作者自测为结论，只采信本席复跑与代码/测试原文。
- 未由本席复跑 DELIVERY 的“625 全绿 / analyze 0 / 守卫双绿”；其适用性以本席的定向复跑（11+7+2）、
  变异还原与 data 子集 diff sha 为限。
- 资源：审查期间系统负载偏高（load ≈ 7），全部测试串行、单进程；未启动任何服务/模拟器。
- 写入边界：仅本报告；业务源码/测试终态与交付态逐字一致（§2.2）；未提交；未委派。
- 备份目录 `/tmp/cc_b8_review_backup/` 保留作审计（仓库外，可随时删除）。

---

## 十一、给裁决官的移交要点

| 问题 | 建议处置 | 依据 |
| --- | --- | --- |
| P2-1 四行只钉一行 | **接受**：要求本轮补 2 条（+1 条建议）容器级用例与 2 条映射变异，红证后关闭；设备四行并行取证 | 探针 A 实证；D-B7-02 修复要求；AUX-AC-14 |
| P3-1 列表/单位 watcher | 登记；可并入 P2-1 的补测批（物品列表 + 显示单位各 1 条） | controller:291/314/365/393/422 |
| P3-2 域级损坏 | 登记；建议 1 条（items 非数组 → 仅该域失败） | AUX-AC-10；R9 仅顶层 |
| P3-3 台账标签折叠 | 要求修报告表述（R3/F2 不独立；AUX-AC-14 映射不实） | 台账/§四原文 |
| P3-4 F7 重复 | 登记；删除或改页面级 | exact_alarm_feedback_test:96-135/147-230 |
| P3-5 成功链未走 UI | 登记；建议 1 条 widget 端到端（设备已有 TC） | R7 测试按钮直调 DataOps |
| P3-6 R6b 不可证伪 | 要求台账更正归因（不得计入“不误刷”） | R6 才是守卫（M3 红证） |
| P3-7 信号生命周期 | 登记；建议 1 条 dispose/退订用例（`listenerCount` 已备但未用） | change_signal.dart:62 |

**结论**：核心断言有效、变异可复现、契约与 Mock 边界正确；**P2-1 未闭前不建议宣布“全部验收行为有测试钉住”**。
设备复验仍按 §八 执行，Mock 绿灯不替代设备结论。

---

## 十二、定向复核记录（实现席 P2-1 补测后 · 2026-11-25）

> 范围：**只核 4 项**——① R10/R11/R12 是否真覆盖三条清空口且断言不可伪造；② R13/R14 是否如实；
> ③ P2-1 可否关闭；④ P3-3/P3-6 更正是否生效。**不重开全审**。
> 边界：只写本报告；变异只改 `storage_service.dart` / `data_center_controller.dart`，
> 逐条备份→变异→跑定向→还原→sha256+diff 校验；不改测试源码；不碰设备；不 commit。
> 本记录**覆盖 §十一 中 P2-1 的待办状态**（原文保留作审计轨迹）。

### 12.1 复核基线与并发快照

| 文件 | 复核基线 sha256 |
| --- | --- |
| `test/data_center/data_center_refresh_test.dart`（现 16 例 / 818 行） | `8ac002ec09844332d63b37ea9d6d144419be39583bba485dd389d898f616bb7e` |
| `lib/storage/storage_service.dart` | `27fb6ec804f72642a7d36fcf5057089d0bcac3072b5c04e5f66d5f882451df4b`（与首轮一致） |
| `lib/data_center/data_center_controller.dart` | `61466298f027b81cad9ad00368c583ef1c5bd71f69931ac9a66929a40f8b0704`（与首轮一致） |
| `lib/settings/settings_models.dart` | `e92df1b47669568f212522583d4b9b9e9108097aaece1ab1853b7d29e52e0993`（仅 OV-3→OV-7 注释 + 空行，行为未变） |
| `test/settings/export_feedback_test.dart` | `1efe668fab3a56191c90417ab03f86fe6d4d7205ef4c959e112296801216fa68`（仅测试名加 F1/F2、F1b 标签，断言未变） |
| `lib/settings/settings_page.dart` | `e006850eba8486880028b87c77463dc5fe40bbd3b89d156c697f80733f6a6166`（未变） |
| `lib/storage/change_signal.dart` | `d9396855f3df303f56c9fd906ce40c74a6a1d611ec919132dc01d5b2fbf24d48`（未变） |

- **并发事实（如实登记）**：复核开始时实现席的变异执行器**刚结束**
  （`/tmp/cc_b8_mut/*.log` 时间 04:50–04:51；`ps` 无运行中 `run_mutations`/`flutter test`）。
  04:51:20 本席备份 `settings_models.dart` 时**抓到一处变异态**
  （`// MUTATION: 取消路径置危险色` + `danger: true`）→ 该拷贝已改名
  `/tmp/cc_b8_review2_backup/lib/settings/settings_models.dart.MUTATION-capture-0451`，
  **未用于还原**；当前文件干净（`e92df1b…`，`grep MUTATION` = 0）。本席所有复跑均在该执行器结束后串行执行。
- 数据面 `git diff` 子集 sha 因 `settings_models/key_store` 的**注释**变化而变为 `8a535955…`；
  D-B7-02 的两个实现文件 sha 与首轮**逐字一致**，故首轮对刷新机制的结论仍适用。

### 12.2 复跑与抽验（本席实测，全部串行）

| 步骤 | 操作 | 结果 |
| --- | --- | --- |
| B0 | `flutter test test/data_center/data_center_refresh_test.dart` | **+16 全绿**（R1/R2/R4/R6/R6b/R7×2/R8/R9×2/R10/R11/R12/R13/R14） |
| B1 | `flutter test test/settings/export_feedback_test.dart` | **+7 全绿**（仅标签改名；F1+F2 同条） |
| S-M6 | `envelopeKeyScope('items') → ledger` | ✅ **红 +15 -1**，唯一红点 **R10**（物品域不刷新 + 账目域被误刷）→ 还原 sha ✅ |
| S-M7 | `envelopeKeyScope('weights') → todo` | ✅ **红 +15 -1**，唯一红点 **R12**（体重域不刷新 + 待办域被误刷）→ 还原 sha ✅ |
| S-M8 | `todoStore.onChanged` 发 `ledger`（storage_service:476） | ✅ **红 +14 -2**，红点 **R11 + R8** → 还原 sha ✅ |
| S-M2 | `envelopeKeyScope` 一律 `all` | ✅ **红 +13 -3**，红点 **R4 + R10 + R12**（与 §六 补注一致）→ 还原 sha ✅ |
| P-U（台账外探针） | 删除 `weightDisplayUnitProvider` 内的 `ref.watch(weightRevisionProvider)`（controller:422） | ⚠️ **16/16 全绿** → R12 的“显示单位刷新”子断言**不可证伪（假绿）** |

**0 残留校验**：`storage_service.dart` 终态 `27fb6ec…`、`data_center_controller.dart` 终态 `614662…`、
测试文件 `8ac002ec…`，均与复核基线逐字一致；还原后复跑 **16/16 全绿**。

### 12.3 逐项结论

1. **R10/R11/R12（P2-1 补测）——覆盖成立，但有一条子断言假绿。**
   - R10：`ModuleKey.items` → `clearEnvelopeCollection('items')` → `items→expiry` 映射被 M6 唯一红钉住；
     断言是“被清域计数/列表归零 + 其余三域值不变 + 重算次数=0”的**组合断言**，不可用“删实现”蒙混。
   - R11：`ModuleKey.completedTodos` → `clearCompletedTodos` → `TodoStore.mutate → onChanged` 被 M8 钉住
     （R11 + R8 双红）；`removed==1` + 列表 `completedAt==null` 证明“已完成清空、进行中保留”。
   - R12：`weights` 映射被 M7 唯一红钉住，计数/隔离断言有效；**但 `unitRecomputes > 0` 不成立**：
     该 provider 在 `container.listen` 时**从未初始化**，监听器捕获的是异步 provider 的
     **初始 loading→data 落定**，与清空无关（P-U 实证：摘掉 watch 仍全绿）。
     → 交付 §十.1 “含显示单位提供者刷新（已断言）”**表述过强**；需改为“计数刷新已断言；显示单位刷新待钉”
     或按下述修法加严。
   - 三条用例的**列表**断言均为清空后**首次读**（无前置缓存），不构成列表陈旧性证明（首轮 P3-1 仍在）。
2. **R13/R14——如实，无凑绿改口径。** 代码事实核对：
   `storage_service.dart:665-671` 的 `structurallyBad` 把 `items` 非数组判**整档损坏**（`corrupted`）；
   `:674-678` 的模块级错误循环**只含** `weights`/`ledgerEntries`。故 R14 的“`moduleErrors['items']` 不可达、
   items 坏=整档坏”成立；R13 的 `weights` 非数组→`moduleErrors['weights']`→体重域
   `failed=true/count=null`、其余三域正常，与 `PersistedWeightRepository` 的 `ensureReadable('weights')`
   （persisted_data.dart:1129-1139）一致。R13 的非空洞性：若摘掉该守卫，体重计数会变成 0 而非 failed → 必红。
   `ledgerEntries` 是另一条**可达**的模块级分支（当前未在数据中心层单列），但其仓储级行为已由
   `briefing_persisted_test.dart:66-95` 覆盖；仅登记，不作新门槛。
3. **P2-1 —— `closed`（计数/映射层面）。** 四条模块清空口（账目 R1/R4、物品 R10、已完成待办 R11、体重 R12）
   均有“先建缓存→清空→新值+分域重算”的组合断言；三条错映射变异（M6/M7/M8）逐条真红。
   关闭范围**仅指计数/分域刷新**；列表陈旧性与显示单位子断言归 P3-1 残余，不随 P2-1 关闭。
4. **P3-3 —— 基本生效，有残留。** `R1/R2` 组名已改、`F1+F2` 已注明同条、`§四.1` 不再把 D3/D4 列为
   AUX-AC-14 的刷新证据——均已核。残留（建议修，不影响覆盖）：
   ① 测试文件头注释仍写 “R3. 模块隔离”（`data_center_refresh_test.dart:11`），且未列 R10~R14；
   ② §六 M4/M5 行仍写 “F1/F2” 折叠标签；
   ③ §六 **M2 行仍是旧算术**（`+10 -1` / 仅 R4），与补注“R4+R10+R12”及本席实测 `+13 -3` 矛盾；
   ④ §六 **M8 行写 `+15 -2`**，实测 `+14 -2`（16 例下 2 红）。
5. **P3-6 —— 已生效。** `§四.1` 第 3 行与 `§十.5` 已明确“不误刷守卫 = R6；R6b 只证明取消不清”，
   与 M3 唯一红 R6 一致；不再把 R6b 计入“不误刷”证据。
6. **全量 657**：仍属作者证据，本席未复跑；算术自洽（607 + 23（18+5）= 630；另 27 条为 kit 在飞）。

### 12.4 复核结论

**P2-1 = closed（计数/映射层面，证据：R10/R11/R12 + M6/M7/M8/M2 本席抽验）**；
**不阻断收口**。遗留**非阻断**项：
- P3-1 残余（新证据）：R12 的 `weightDisplayUnitProvider` 刷新子断言**假绿**——修法：在
  `container.listen(weightDisplayUnitProvider, …)` 前先 `await container.read(weightDisplayUnitProvider.future)`，
  再取 `unitBase`（此时摘 watch 必红）；列表陈旧性如需钉，按首轮 P3-1 补一条“先看列表→清空→再看”。
- P3-3 残留：测试头注释 R3/R10~R14、§六 M4/M5 标签、M2/M8 两行算术（建议实现席一次性改齐）。
- P3-4/P3-5/P3-7 维持首轮登记，未变化。
- 设备复验仍按 §八 执行（四行逐个、取消/失败、域级损坏 items vs weights、分享取消真实码）。
- 本席复核 0 残留；未改测试/业务源码终态；未 commit；未碰设备。

---

## 十三、末次定向核验（R12 假绿修正 + 列表缓存补钉 · 2026-11-25）

> 范围：① R12 值级证据是否真钉（删 watch → 必红）；② R10/R11 列表缓存前置抽验；
> ③ 测试头注释与 DELIVERY §六 M2/M8 数字；④ 有无新问题。**不重开全审**。
> 边界：只写本报告；变异仅改 `data_center_controller.dart`，备份→变异→跑定向→还原→sha256+diff；
> 不碰设备；不 commit。

### 13.1 基线

- `test/data_center/data_center_refresh_test.dart` sha256 = **`52656e85df0e27dac4cb7239824a71aa87bafd9a719c3dad33e9544aa5c9866a`**（16 例）；
  `data_center_controller.dart` = `614662…`、`storage_service.dart` = `27fb6ec…`（均与 §十二 一致，未再改）。
- 基线复跑：**+16 全绿**。
- 头注释：**“共 16 条”**、显式“**没有 R3**”（并指向 §十.4），列举 R1/R2/R4/R5/R6/R6b/R7×2/R8/R9×2/R10/R11/R12/R13/R14 → **已更正**。
- DELIVERY §六：**M2 = `+13 -3` / R4+R10+R12**、**M8 = `+14 -2` / R11+R8** → **数字已按实测更正**（M4/M5 仍用 F1/F2 折叠标签，属已知 cosmetic 残留，非数字问题）。

### 13.2 变异核验（本席实测）

| # | 变异 | 结果 | 红点 | 还原校验 |
| --- | --- | --- | --- | --- |
| U1 | 删掉 `weightDisplayUnitProvider` 内的 `ref.watch(weightRevisionProvider)`（controller:422） | ✅ **红 +15 -1** | **R12**（值级 `'jin'` 断言失败 → 假绿已闭） | sha `614662…` + diff 空 ✅ |
| U2 | 删掉 `expiryListProvider` 内的 `ref.watch(expiryRevisionProvider)`（controller:291） | ✅ **红 +15 -1** | **R10**（清空前缓存 2 条 → 清空后仍读到 2 条） | sha `614662…` + diff 空 ✅ |

- 还原后终态复跑：**16/16 全绿**；`data_center_controller.dart` / 测试文件哈希与基线逐字一致 → **0 残留**。
- R11 的列表前置按同一模式补（先读 3 条待办 → 清空后断言 2 条 + `completedAt==null`）；按“抽验其一”只对 R10 做了变异，R11 由同型断言 + M8（R11 红）间接覆盖。

### 13.3 结论（仅四项）

1. **R12 假绿：已闭。** 新证据是值级证据（先读 `'kg'` → 经 `StorageService.commit` 改 `weightSettings.unit='jin'` → 再读必须 `'jin'`）；
   删 watch 后 R12 必红（U1 实测），「重算次数>0」仅作辅证。未发现新问题：该单位写入的 `commit` 用默认
   `all` 作用域，但位于“其余三域不重算”断言**之后**，不影响隔离断言。
2. **列表缓存：真钉（R10 实证；R11 同型）。** R10 清空前先读 2 条、清空后断言空（U2 红证）；
   不再是“清空后首读为空”的伪证据。
3. **头注释 / M2 / M8：已更正**（见 13.1）。残留仅：R12 的 `weightListProvider` 仍是清空后**首读**
   （体重**列表**陈旧性未单钉，计数/单位已钉）→ P3-1 的极窄残余；M4/M5 的 F1/F2 标签不变。
4. **有无新问题：无。** P2-1 维持 closed；§十二 的 P3-4/P3-5/P3-7 与设备复验要求不变。
   本轮 0 残留、未 commit、未碰设备。
