# DISPATCH-data-b8 · 批 8 缺陷修复派发（client-data-b8）

> 派发：主理人 · 2026-11-25。基线：`12a6591`（批 7 收口；全套 607 绿 / analyze 0 / 守卫双绿；
> 恢复指针提交 19cceb7 之后工作区干净）。
> 依据：`docs/testing/defects/D-B7-02-datacenter-stale-counts.md`、
> `docs/testing/defects/D-B7-03-share-cancel-copy.md`；批 7 走查
> `docs/testing/cycles/2026-11-24-batch7/RESULTS.md`。
> 业务结果：**两个已立案缺陷关闭**（P2 数据中心清空后计数陈旧；P3 分享取消文案不实），
> 附测试与变异证据，交主理人设备复验。

## 一、角色与边界

- 角色ID：`fused-android-client` · 唯一实例任务名：**client-data-b8** · 交付对象：本目录 `DELIVERY-data-b8.md`。
- 项目根 `/Users/LXH/claude/CC-Helper-Android`；包根 `cc_helper_app/`。
- 唯一工作共识：`docs/android/WORKING-CONTEXT.md`；需求锚：`docs/android/requirements/aux-ui.md` §2 数据组。
- **允许写**：`cc_helper_app/lib/`（仅本任务涉及的 settings/data_center/storage 文件）、
  `cc_helper_app/test/`（扩展/新增测试）、本席报告 `DELIVERY-data-b8.md`。
- **禁止改**：`android/`、`pubspec.yaml`/`pubspec.lock`（**禁新增依赖**）、`docs/` 其他文件、
  `miniprogram/`、原型；**不 git commit**（提交由主理人执行）。
- 不碰设备/AVD/MCP（设备复验由主理人执行）。不自行再委派。
- BUG 计数：D-B7-02 = fix-attempt-1；D-B7-03 = fix-attempt-1。同根因多处只算一次。

## 二、缺陷 A · D-B7-02（P2）数据中心进程内清空后计数陈旧

**已证事实**（批 7 走查，release `4121c9f0`）：
- 模块级清空（账目/物品/体重/已完成待办）或清空全部后，磁盘已空；
  但「BACK → 对话 → 数据中心」显示**清空前计数**（2/203/2/2）；冷重启后归零如实。
- 现有代码：`data_center_controller.dart` 的 `dataCenterCountsProvider` 与四个列表
  `FutureProvider` 是 **keepAlive**（riverpod 3.5.0 默认非 autoDispose）；
  清空成功路径只调 `settingsProvider.notifier.reload()`（settings_page.dart `_clearModule`/`_clearAll`），
  **没有让数据中心读侧失效**。
- 同类风险（一并核）：用户在数据中心**访问过之后**，对话里新增/删除业务数据，再回到数据中心
  也会看到陈旧值（同一缓存根因）。本次修复应覆盖这一同类路径，或在报告中给出明确证据说明为何不覆盖。

**验收行为（必须逐条成立）**：
1. 模块级清空成功 → 不重启应用，进入数据中心：**被清模块计数=0/列表空/空态如实**，其余模块与密钥、对话不受影响（AUX-AC-14 不回退）。
2. 清空全部成功 → 不重启应用，数据中心四域**全部 0/空态**（AUX-AC-06）。
3. 清空失败/取消 → 数据中心数值**保持原值**（不得误刷新成空/失败态）。
4. 读完数据中心 → 对话新增一条业务数据 → 返回数据中心：计数/列表**反映新值**（同类陈旧路径）。
5. 读盘失败/损坏态仍按 AUX-AC-10 如实显示「读取失败」，不得因为刷新机制变成假空态（不得回退批 3 的 G-02/D-B3-04 成果）。
6. 刷新机制遵守既有「先 reloadFromDisk 完成再 invalidate」时序纪律（`reloadStorageAndRefresh*` 注释），不得引入「点重试没反应」类回归。

**测试要求（缺一不可）**：
- 容器级：同一 `ProviderContainer` 上先读计数（建立缓存）→ 执行模块清空 → 再读计数为新值（覆盖「缓存已存在」的前提）。
- 页面级：数据中心页读一次 → 退出 → 清空 → 再进入 → 显示 0/空态（widget test）。
- 模块隔离：清账目只账目归零，其余三域原值。
- 清空全部：四域全零。
- 普通写入路径回归：新增数据后计数/列表增加（证明刷新机制不只对清空生效、且无反向回归）。
- 失败/取消路径：数值不变。

## 三、缺陷 B · D-B7-03（P3）分享取消文案不实

**已证事实**：系统分享面板成功调起后用户 BACK 取消 → 设置页反馈
「备份已生成，但系统分享没能调起来（换个通道再试）。」+ 告警色（`_feedbackDanger=true`）。
根因：`backup.dart` 已区分 `shareDismissed`/`shareUnavailable`/`shareFailed`，
但 `settings_page.dart` `_exportFailNote(channel)` **丢弃 reason**，三态归并为「调起失败」。

**验收行为**：
1. 分享 **完成**（`success`）→ 现成功文案（含字节数、不含密钥），普通样式。
2. 分享 **用户取消**（`dismissed`）→ **中性文案**（明确「已取消分享」+「备份已生成，可随时再试」类），
   **不得**出现「没能调起来」；`_feedbackDanger=false`。
3. 分享 **调起失败/无法确认**（异常、`unavailable`）→ 如实失败/无法确认文案，告警样式保留。
4. 剪贴板/文件通道文案与样式口径一致（文件通道取消现文案如实，如无必要不改；若改须同步测试）。
5. 同族核对：`_openNotificationSettings`/`openExactAlarmSettings` 返回 false 的文案语义
   （D-B6-07 已修口径）**不得被本次改动破坏**。

**测试要求**：
- 通道层：`shareDismissed`/`shareUnavailable`/异常三码保持可区分（现有测试若已覆盖则引用行号）。
- 页面/模型级：三态各自断言的**呈现级**反馈文案与告警标志（不许只断模型字段）。
- 反向断言：取消路径**不得**出现「没能调起来」字样。

## 四、完成与证据

- 命令（在 `cc_helper_app/`）：`flutter analyze`（0）、`flutter test`（全绿，记录用例总数）、
  `dart run tool/check_tokens.dart`、`dart run tool/scan_bare_colors.dart`（守卫双绿）。
- **变异台账**：至少 4 条——①移除数据中心刷新 → 刷新用例红；②刷新范围过宽（清一项刷新全部模块）→ 隔离用例红；
  ③取消映射回「调起失败」→ 取消文案用例红；④取消路径置 danger → 样式断言红。逐条备份/变异/跑红/还原/diff 校验，0 残留。
- 报告 `DELIVERY-data-b8.md` 必含：改动文件清单（行号级）、两缺陷修复机制说明、
  AC/断言映射、定向+全量测试输出、守卫输出、变异台账、风险与未覆盖、设备复验步骤建议。
- 回传：报告路径 + ≤200 字摘要（结论/产物/证据/未完成/下一步）。

## 五、停止条件

- 两个缺陷的验收行为全部成立且有测试钉住 → 可交付；任一不成立继续修到成立（同根因两次失败按质量规范停手回传）。
- 若发现修复必须动 `pubspec`/平台工程或超出上述文件边界 → 停止并回传，由主理人裁定。
- 环境类失败（Flutter/Gradle）先诊断，不原样重试；如实记录命令与原文。
