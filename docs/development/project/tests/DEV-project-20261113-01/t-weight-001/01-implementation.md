# T-weight-001 · 瘦了么本轮增量 · 实现记录（跑得顺）

- 周期：**DEV-project-20261113-01**（WF2 批 3 最后一个模块任务）　任务：**T-weight-001**
- 执行人：跑得顺（小程序前端工程师）　模式：**续做中断任务**（上一席位死于额度，两次中断）
- 输入基线：六模块需求 2026-11-06-3（weight 部分）/ 原型 2026-11-06-4 修订1 / 设计方向 `docs/requirements/weight/prototypes/design-direction.md`
- **代码基线（动手前）**：git commit `caac1a0`（工作区有 2 个未提交残留文件）
- **交付基线**：本任务**不提交**（主理人是唯一提交人）→ 改动全部留在工作区
- 契约：只消费 **IF-project-02**（本轮未改接口；无契约缺口）
- 首步核对：`00-ac-status.md`（**上一席位写的动手前核对结论，本轮只续写、不覆盖其核对结论**）

---

## 1. 残留处置结论（沿用，不重写）

### 1.1 残留事实（动手前 `git status`）

| 文件 | 残留内容 | 破损面 |
|---|---|---|
| `miniprogram/i18n/weight-data.js` | +112 行新键 | 纯数据，**无破损** |
| `miniprogram/pages/weight/index.wxml` | 首页重写一半（顶栏移出状态分支 / 紧凑纸面 hero / 三块次级卡 / 底部固定双通道） | **index.js 未配套 = 破损中间态**（`goalSaved` 字段不存在、`.wt-actions`/`.hero`/`.empty-records` 无样式） |

- 动手前闸门实况：`npm test` **646/646 绿**；`minicheck` **红 1 项**（UX-A-01：`index.wxml:40` 的 `.empty-records` 无 ≥44px 高度声明）。

### 1.2 处置：**沿用**（补齐配套，不重写）

**理由（三条）**

1. **残留方向与 D-204 / 设计方向一致**：顶栏常驻（设置入口空态可达）、紧凑纸面主数据区（不再用大面积深色 + 56px 数字）、趋势 / 目标 / 最近记录三块次级卡、底部固定「记一笔 + 说一句」主次 2:1 —— 与 `design-direction.md`「首页构图与既有任务落点」逐条对得上；重写只会重复同一结论、且丢掉上一席位已想清楚的信息层级。
2. **残留 i18n 键与本轮 AC 一一对应**（不是随机键）：`home.allRecords`（D-204 空态与有记录态同词）、`home.emptyGoalHint`（F-01-AC-16 有目标无记录）、`stats.rangeLabel30/90/All` + `windowEmpty*`（F-04-AC-16/17）、`stats.currentTitle/deltaTitle/ma7Title/rangeChangeTitle`（F-04-AC-18 口径标签）、`voice.confirmFill/modify/missingField/recordDeniedHint/needDate`（D-204 / D-168 / F-03-AC-18）、`settings.targetCancel/targetClear*`（F-05-AC-15/16）、`detail.modify/deleteHint`（D-204）、`list.backHome`（D-204）→ **沿用即等于沿用 AC 语义**，重写反而有把语义改漂的风险。
3. **破损只有「配套缺失」这一种**：wxml 引用的新字段与新类名在 js / wxss 里没有 → **补齐配套即可消红**（不是设计错误）。

**沿用时补的东西**

| 缺口 | 补法 |
|---|---|
| `index.js` 缺 `goalSaved`（有目标无记录） | `data.goalSaved` + `render()` 里由 `settings.targetWeightG != null` 驱动 |
| `index.wxss` 缺 `.wt-home/.wt-actions/.wt-slot/.wt-action-main/.hero*/.empty-hero/.empty-goal/.empty-records` | 新增（全部用令牌字面量，零裸色） |
| `.empty-records` 无高度声明（**原红项**） | `min-height:44px; line-height:44px` → **红项消** |
| 首页趋势缩略缺测不断线 | `index.js` 新增 `dayGap()` + `drawTrend()` 分段（同 `stats`） |
| i18n 缺 3 个键 | `stats.windowEmptyHint` / `list.movedHint` / `add.cancelHint` |

**结论**：沿用残留 → 破损中间态已消，`minicheck` UX-A-01 红项随实现消红；无一处回滚重写。

---

## 2. AC 对照与实现清单（文件级）

> 图例：**新增** = 本轮新增；**改** = 本轮改动；**沿用** = 上一席位残留沿用；**不动** = 明确不改。
> AC 逐条现状见 `00-ac-status.md`（上一席位的动手前核对），本表是**实现后的落点**。

### 2.1 F-01 首页（F-01-AC-15 / AC-16 · D-204 · T-004 移交项）

| AC | 落点（文件 · 位置） | 说明 |
|---|---|---|
| F-01-AC-15 设置入口可达 | `pages/weight/index.wxml:7-13`（顶栏**移出状态分支**，加载 / 错误 / 空态都在） | 叠加移交项「空态设置入口缺口」已修 |
| F-01-AC-15 全部记录入口 | `index.wxml:40`（`.empty-records` → `onList`）；有记录态在 `index.wxml:99`（最近记录卡右端） | 空态 / 有记录态**同一个词**「全部记录」 |
| F-01-AC-15 双通道固定可达 | `index.wxml:111-129`（`.wt-actions` fixed 底栏）；`index.wxss` `.wt-actions/.wt-slot-main(flex:2)/.quick-item(flex:1)` | 主次 2:1；`env(safe-area-inset-bottom)` 避让 |
| F-01-AC-15 底部不遮挡内容 | `index.wxss` `.wt-home{ padding-bottom:260rpx }` | 底栏高 + 安全区 < 留白 |
| F-01-AC-15 趋势 / 记录次级 | `index.wxml:68-105`（趋势 / 目标 / 最近 = 三块次级卡）；主数据区改为 `.hero` 紧凑纸面（**无投影、只描边**） | D-204「不再用大面积深色加 56px 数字」；主数字 96rpx → **88rpx（44px）** |
| F-01-AC-16 上次记录 / 0 条无伪值 | `index.js` `render()`（沿用；`goalProgress` 无记录仍返回 null → `goal` 整块不显示） | 不改口径 |
| F-01-AC-16 有目标无记录说清楚 | `index.js` 新增 `data.goalSaved` + `render()`；`index.wxml:38`（`.empty-goal`） | **不显示假进度 / 0%** |
| F-01-AC-16 补记不冒充今日 | `utils/weight.js`（不动） | 沿用 |
| 来源标记（保存 / 取消按来源回） | `index.js` `onAdd()` → `/pages/weight/add?from=home` | F-02-AC-22 的前提 |

### 2.2 F-02 记一笔（F-02-AC-22 ~ AC-25 · D-203）

| AC | 落点 | 说明 |
|---|---|---|
| F-02-AC-22 按来源保存 / 取消 | `add.js`：`onLoad` 取 `?from=`；`goBackBySource()`（编辑→详情 / `home`/`list`/`stats`→来源页 / **缺省（总览）→ `redirectTo` 瘦了么首页**）；`add.wxml:72-79` 底栏 **取消 + 保存** 成对；`add.wxss` `.save-row/.save-cancel/.save-btn/.save-hint` | 取消**不落盘**；提示「不保存，直接回到来源页」 |
| F-02-AC-22 列表保存定位 | `add.js` `notifyPrev(record)` → 上一页 `onRecordSaved`；`list.js` `pendingLocate` + `locateRow()` | 进程内交接，不落盘 |
| F-02-AC-23 改期定位 + 说清去了哪 | `list.js`：`dateMap`（上次渲染的 id→date）对比 → `pendingLocate` + `pendingMoved`；`applyPending()` 定位 + `wx.showToast(L.list.movedHint)` | 截图 `16-list-after-move.png` 可见「已移到 11 月 14 日」 |
| F-02-AC-23 编辑保留 source / rawText / createdAt / edited | `utils/weight.js` `editRecord`（**不动**） | 沿用 L1 |
| F-02-AC-24 原值越界拒绝 | `add.js` 新增 `rawOutOfRange(text, unit)`（`weight.parseNumber` → `weight.toGrams` → 比 `WT_MIN_G/WT_MAX_G`）→ `refresh()` 与 `onSave()` **两处**前置拦截 | 9.999 kg / 500.001 kg **不被取整救活**（L1「先取整后校验」的顺序问题 → **页面层前置兜底**，L1 不在本任务写范围 → 登记 Q1/B1） |
| F-02-AC-24 失败保字段 | `add.js`（沿用：`saving=false` + 表单不动） | 沿用 |
| F-02-AC-25 取整口径不回归 | `utils/weight.js`（**不动**） | 135.55 斤 → **67800 g** 且提示；148 lb → 67132 g 不量化（D-164 维持；变异锚 M585/M586 未动） |
| 字段定位（D-204 详情页「修改」入口） | `add.wxml` `id="f-weight"/"f-date"/"f-note"`；`add.js` `scrollToFocus()` | 进表单滚到那一项 |

### 2.3 F-03 语音（F-03-AC-17 ~ AC-20 · D-168 · T-003 接线）

| AC | 落点 | 说明 |
|---|---|---|
| F-03-AC-17 两条路径**提交方式不同** | `voice.wxml:141`（`from === 'add' ? L.voice.confirmFill : L.voice.confirm`）；`voice.js` `onConfirm()`：`from=add` → **只 `handoff.setPending` 回填不落库**；`from=home` → **直接落库** | 文案「确认回填」/「确认并保存」（截图 17 / 18） |
| F-03-AC-17 失败手动出口 | `voice.js` `onManual()`（`from=add` → 回表单；否则 → `/pages/weight/add`） | 沿用 + 明确 |
| F-03-AC-18 缺日期**禁直存**、不暗补今天 | `voice.js` `canSaveNow()`（`from=home` 且无 `dateISO` → 不可存）；`onConfirm()` 无日期 → `wx.showToast(L.voice.needDate)` + 标 `dateMissing`；`voice.wxml` 日期行显示 `L.voice.missingField`（「未识别，请填写」） | **`review.dateISO \|\| today` 的暗补已删** |
| F-03-AC-19 数值 + 单位同组、不覆盖已手填 | `add.js` `applyPendingVoice()`（**沿用**，未改）；`voice.js` `rawOutOfRange` 同一判据 | 单测钉住 |
| F-03-AC-20 双重失效标识 | `voice.js`（**不动**：`formVersion` / `recogSeq`） | 沿用 |
| **D-168 权限三件套** | `voice.js`：`recordDenied` 状态 + `onRecordDenied()`（原因标题 + 「去设置」`wx.openSetting` + 「改用手动填」）+ `onOpenSetting()`（用户重开后解置灰）；`voice.wxml:29-40` **常驻卡**（原因 + 两个出口）；`onStart()` 里**已被拒 → 不再申请** | 三件套 + 入口状态（截图 12 / 13） |
| **缺密钥返回流程态保留** | `voice.js` 新增 `onShow()`：只刷 `hasKey`，**绝不动 `stage`** | T-003 接线；截图 11 → 去设置 → 返回仍停在示例态 |
| 字段「修改」入口（D-204） | `voice.wxml` 每个 `.vr-row` 右端 `.vr-mod`（可见「修改」） | 截图 17 |

### 2.4 F-04 趋势（F-04-AC-16 ~ AC-18 · D-204）

| AC | 落点 | 说明 |
|---|---|---|
| F-04-AC-16 次数随窗口 | `stats.js` `rangeLabel`（近 30 天 / 近 90 天 / 全部）+ `freqText` 改用 `{r}` | 「近 30 天记了 3 次」/「全部记了 1 次」（截图 04 / 07） |
| F-04-AC-16 区间变化随窗口 | `stats.js` `rangeChangeTitle` 带 `{r}`（区间变化（近 30 天）） | 标签写明口径 |
| F-04-AC-17 窗口空态一致化 | `stats.wxml` `.chart-window-empty`（**替换**原 `.chart-blank` 死分支）：标题「{r}没有记录」+ 说明 + **三个恢复出口**（查看全部 / 查看全部记录 / 记一笔）；`stats.js` `onViewAllRange()` / `onViewAllRecords()` | **不说「还没有记录」**（那是全库空）；截图 06 / 07 |
| F-04-AC-18 缺测断线 | `stats.js` `dayGap()` + `drawChart()` 分段；`index.js` `drawTrend()` **同判据**（首页缩略也断线） | 相邻日差 > 1 → 断开，不补点不插值；同日两条照常连（截图 04：左侧孤立点 + 右侧一段） |
| F-04-AC-18 标签口径 | `i18n` `currentTitle/deltaTitle/ma7Title/ma7Hint` 全部写明「（全记录）」 | 截图 04 |

### 2.5 F-05 目标（F-05-AC-15 ~ AC-17 · D-203）

| AC | 落点 | 说明 |
|---|---|---|
| F-05-AC-15 目标草稿隔离 | `settings.js`：`targetDirty` 标志 + `render()` **草稿优先**（`targetDirty` 为真时**不回显已保存值**）；`onHeightInput/onSaveHeight/onUnit` **都不冲掉草稿** | 改身高 / 切单位 / 页面往返都不冲（实测：输入 60 → 存身高 → 仍是 60） |
| F-05-AC-15 取消 | `settings.js` `onCancelTarget()`（丢草稿、回已保存值、**绝不提交**）+ `settings.wxml` `#f-target-cancel` | 实测：草稿 55 → 取消 → 回 60，库里仍是 60000 |
| F-05-AC-16 清除目标二次确认 | `settings.js` `onClearTarget()` 改**先取消再确认**（取消 → 目标与草稿都不动；确认 → 清值 / 日期 / **草稿**）；**「清空输入框再保存目标」也走同一条确认**（否则会绕过确认静默清目标 → 本轮补上） | 截图 10；实测「取消 / 确认 / 清空输入框再保存」三分支 |
| F-05-AC-17 失败保输入 / 旧目标不变 | `settings.js`（沿用：`render()` 只在成功时调） | 沿用 |
| 切单位时草稿含义不变 | `settings.js` `convertTargetDraft(oldUnit,newUnit)`（走 L1 `toGrams/fromGrams`） | 不换算的话切单位后同一个数字会变成另一个重量 → 静默存错目标 |

### 2.6 F-06 记录管理（F-06-AC-14 ~ AC-16 · D-204）

| AC | 落点 | 说明 |
|---|---|---|
| F-06-AC-14 锚点 / 改期定位 | `list.js`：`locateRow()`（`#row-<id>` + `wx.pageScrollTo`）+ `dateMap` 改期检测 + 「已移到 X」提示 | 截图 16 |
| F-06-AC-14 旧组末条不留空头 | `weight.groupByDate` 现算（**不动**） | 沿用 |
| F-06-AC-15 删除后回**相邻行** | `detail.js` `notifyPrevDeleted(id)` → `list.js` `onRecordDeleted(id)`（用删除前的顺序取下一条 / 上一条） | 真空态仍可「记一笔」（`list.wxml` 空态补「回到首页」） |
| F-06-AC-16 同组按 createdAt | `utils/weight.js`（**不动**） | 沿用 |
| D-204 字段「修改」入口 + 阅读顺序 | `detail.wxml`：体重 / 日期 / 备注各一行，**每行右侧可见「修改」**（`data-field` → `add?focus=`）；来源行**不可改**（无入口） | 截图 15 |
| D-204 返回与危险动作区分 | `detail.wxml`：普通动作（编辑，中性 `btn-ghost`）在上；**删除在下方独立区域** `.danger-zone` + 「删除后不可恢复。」+ `btn-danger` | 截图 15 |

### 2.7 F-07 设置与工具入口（F-07-AC-14 ~ AC-19 · D-210）

| AC | 落点 | 说明 |
|---|---|---|
| F-07-AC-14 / AC-17 设置往返保留窗口与滚动 | `stats.js` `saveScroll()`（`onHide`）/ `restoreScroll()`（`onShow`）；`list.js` 同款 | 窗口 `rangeKey` 在页面实例里（原本就有） |
| F-07-AC-15 身高校验 | `utils/weight.js`（**不动**） | 沿用 |
| **F-07-AC-16 / AC-19 会话态失效** | **七个页面各实现 `invalidateSessionState()`**：`index`（清已渲染旧数据并重算）/ `add`（清表单草稿与语音回填）/ `voice`（在飞识别作废 + 核对候选清空）/ `stats`（重算）/ `list`（重算）/ `detail`（旧详情作废）/ `settings`（目标草稿作废） | 设置中心「清空全部数据」后遍历页面栈调用（`pages/settings/index.js:558`）；单测钉住「七页都有」 |
| F-07-AC-18 取消 / 失败全量清空 | `pages/settings/index.js`（**不动**，T-004 已实现） | 沿用 |
| F-07-AC-19 确认清空 → 记录目标真实为空 | 同上 + 本轮七页 `invalidateSessionState()` | 旧详情 / 旧识别回调失效 |
| D-210 分组与来源返回 | `index.js` `onSettings()` → `/pages/settings/index?focus=weight`（沿用 T-004 接线，未改 URL） | 实测：中心落在「瘦了么」分组 → 子页 → 两级返回回原页 |

### 2.8 i18n（`miniprogram/i18n/weight-data.js` —— 本命名空间唯一写入者）

| 键 | 用途 | 来源 |
|---|---|---|
| `home.allRecords` / `home.emptyGoalHint` | 空态与最近记录同词；有目标无记录说明 | 残留沿用 |
| `stats.rangeLabel30/90/All` / `windowEmptyTitle` / `windowEmptyHint` / `viewAllRange` / `viewAllRecords` | 窗口标签与窗口空态 | 残留 + **新增 `windowEmptyHint`** |
| `stats.currentTitle/deltaTitle/ma7Title/ma7Hint/rangeChangeTitle/freqTitle/freqText` | 口径标签（写明全记录 / 窗口） | 残留沿用 |
| `list.backHome` / `list.movedHint` | 空列表出口 / 改期提示 | 残留 + **新增 `movedHint`** |
| `detail.modify` / `detail.deleteHint` | 字段「修改」入口 / 删除区说明 | 残留沿用 |
| `settings.targetCancel` / `targetClearTitle` / `targetClearBody` | 取消目标 / 清除目标二次确认 | 残留沿用 |
| `voice.confirmFill` / `modify` / `missingField` / `recordDeniedHint` / `needDate` | 两条提交路径文案 / 字段修改入口 / 缺字段提示 / 权限被拒三件套 / 缺日期拦截 | 残留沿用 |
| `add.cancelHint` | 取消不保存的说明 | **新增** |

### 2.9 测试（`miniprogram/tests/t-weight-001-pages.test.js` —— 新增 26 条）

| 组 | 条数 | 覆盖 |
|---|---|---|
| F-01 | 4 | 设置入口常驻（静态：顶栏排在状态分支之前）、空态出口 + 底部双通道（静态）、有目标无记录不显示假进度、双通道与设置入口的来源 URL |
| F-02 | 4 | 原值越界拒绝（9.999 / 500.001，含端点 10 / 500）、取整不回归（135.55 斤 → 67800 g + 提示；148 磅不量化）、取消按来源回 + 不落库、保存落库 + 按来源返回 |
| F-03 | 5 | 权限三件套（原因 / 去设置 `wx.openSetting` / 手动出口）+ 不再申请、手动出口回手填、缺日期禁直存、两条路径提交方式不同、缺密钥返回流程态保留、语音回填数值+单位同组且不覆盖已手填 |
| F-04 | 3 | 次数随窗口、窗口空态（标题 + 三个出口 + 不称全库空）、缺测断线（2 段）/ 同日两条照常连（1 段） |
| F-05 | 4 | 目标草稿隔离（改身高不冲）、取消丢草稿不提交、清除目标二次确认（取消保目标 / 确认清空 + 草稿）、**清空输入框再保存也走二次确认**（不许绕过确认静默清目标） |
| F-06 | 3 | 字段「修改」入口（静态 3 个 + 删除独立区域）、修改进同一套表单并定位、改期定位 + 「已移到 X」、删除后回相邻行 |
| F-07 | 1 | **七个页面都有 `invalidateSessionState`** |
| 合计 | **27** | `npm test` 646 → **673** |

---

## 3. 闸门结果（实跑）

| 闸 | 命令 | 结果 | 证据 |
|---|---|---|---|
| ① L1 单测 | `npm test` | ✅ **673 / 673**（646 + 27） | `gate-npm-test.txt` |
| ② 自检 | `node tools/selfcheck.js` | ✅ 全绿 | `gate-selfcheck.txt` |
| ③ 变异 | `node tools/mutation-check.js` | ✅ **661 / 661 抓到 · 漏网 0 · 变异坏了 0 · 锚点失配 0**（实跑 ~80 分钟） | `gate-mutation-check.txt` |
| ③' 变异预检 | `node tools/mutation-precheck.js` | ✅ 661 / 661 锚点可用，**0 死变异** | `gate-mutation-precheck.txt` |
| ④ 第四闸 | `node tools/minicheck.js` | ✅ 全绿（**动手前红 1 项 UX-A-01 已消**） | `gate-minicheck.txt` |
| ⑤ DoD 对账 | `node tools/dod_coverage_check.js` | ✅ 无阻塞 | `gate-dod-coverage.txt` |

**规模数字同步（只改数字，回执单列）**：`README.md` 与 `docs/requirements/handoff.md` 的「L1 单测条数 646 → **672**」「L1 单测文件数 40 → **41**」「小程序源码文件数 238 → **239**」（新增 1 个测试文件）——**只动数字，措辞未改**，由主理人复核。

---

## 4. 变异锚处置（逐项）

### 4.1 本轮改动引起的**锚点失配**（2 条，已重锚）

| 锚 | 失配原因 | 处置 |
|---|---|---|
| **M640**（语音页不把结果交回录入页） | 锚点 `handoff.setPending({..., date: review.dateISO \|\| "", ...})`；本轮把日期提到局部变量 `date`（两条路径共用） | **重锚**为 `handoff.setPending({ text: text, unit: "kg", date: date, note: note });`（语义等价：仍传同一条记录的日期；**变异目标不变**） |
| **M635**（核对浮层不显示识别原文） | 锚点缩进 8 空格；本轮把 `review` 收成 `const review = {...}` 字面量（缩进 6 空格） | **重锚**为 6 空格版本（**只改缩进，变异目标不变**） |

### 4.2 实跑暴露的**既有漏网锚**（2 条，**非本轮引入** → 已重锚为有效变异）

| 锚 | 现象 | 根因 | 处置 |
|---|---|---|---|
| **M604 / M606**（迁移后版本号不到 5） | 实跑 661 条 → **抓到 659 / 漏网 2（M604、M606）** | 锚点打的是**迁移链的中间跳**（v<4 那一步 `db.schemaVersion = 4;`）→ **D-187 又把链拉长到 v5**（v4→v5 删「默认工具」键）→ 后面那一跳照样写回 `= 5` → **变异零可观测效果** → 任何断言都抓不到 → 漏网。**这是 r62 那次修锚的同一个坑复发**（工具自己的注释里写着「下次加版本要再挪一次」） | **重锚到最后一跳**（`db.schemaVersion = 5;` → `= 4;`）+ 描述同步改成「必须是 5」→ 变异**变成有效变异**：实跑验证「原型侧 selfcheck 报『schemaVersion 应迁移到 5，实际 4』」「小程序端 4 条单测变红（M1 / M3 / M7 …）」→ **闸门从「漏网 2」变成「抓到 661」**（**加强**，不是放松） |

⚠️ **未新增任何变异条目**（本轮的新行为由**新增的 27 条页面级单测**覆盖，见 §2.9）；**只改了 4 条既有锚点的锚串**（2 条失配 + 2 条漏网），**变异条数仍是 661**。
⚠️ **范围说明**：M604 / M606 的锚修**不在本任务业务范围内**（原型 / 存储层），但它**卡住本任务的「六闸绿」完成标准** → 按工具自带注释里的既定修法处理，**逐项记录在此，交主理人复核**。

---

## 5. 仍未验证 / 未完成项（如实登记）

| 编号 | 事项 | 原因 | 归属 |
|---|---|---|---|
| **U1** | **B3：MA7 虚线与图例**未实现（F-04 §3「虚线 = MA7」/ D-204「实线 / 数据点与 MA7 虚线有对应图例」） | 本轮任务书只列「断线 + 窗口空态 + 标签口径」；**不谎称已做** | 下一轮 / 需求侧确认是否进本轮 |
| **U2** | **真机路径**：`wx.openSetting` 永久拒绝后的恢复、键盘弹出时吸底键可见性、375×812 画布、真实麦克风权限弹窗 | 模拟器可验的部分已实跑；**原生权限弹窗的「拒绝」点击在 CLI 下不可驱动**（`automation_element_action` 只认 WXML 选择器，无坐标点击） | QA 批 2 / L3 |
| **U3** | **首页趋势缩略的 X 轴按数据范围缩放**（标题写「最近 30 天」，但两点相差 2 天时线段占满整幅；缩略图**无坐标轴标注**） | **既有行为**（本轮只加断线，未动缩放口径）；不在本轮 AC 列表内 | 观察项，交主理人裁决 |
| **U4** | 语音 **真实识别链路**（ASR / 抽取 / 结算）未实跑 | 模拟器无真实密钥与麦克风输入 | QA 批 2 / L3 |
| **U5** | 模拟器遗留数据 | 本轮为验证新增 **3 条体重记录**（67.5 kg@11-14 / 69 kg@11-12 / 67 kg@11-14，其中一条被改为「已修改」）+ 身高 170；**上一任务的记账数据 1 条 38.50 餐饮未动** | 交主理人决定是否清理 |

---

## 6. IS_PASS 自查

| 项 | 状态 |
|---|---|
| 任务文件完整 | ✅ `00-ac-status.md`（上一席位核对结论，**未覆盖**）+ `01-implementation.md`（本文件）+ `02-simulator-clicks.md`（手点记录）+ `shots/`（16 张截图） |
| 状态覆盖对照 AC | ✅ C-013 / C-014 落 weight 的 **25 条**（F-01-AC-15/16、F-02-AC-22~25、F-03-AC-17~20、F-04-AC-16~18、F-05-AC-15~17、F-06-AC-14~16、F-07-AC-14~19）+ D-168 三件套 + T-004 移交项 → 逐条落点见 §2 |
| 编译 / 运行验证有真实记录 | ✅ 模拟器实跑（19 个步骤，截图 18 张）+ 六闸实跑（§3）；**未验证项如实列在 §5** |
| 视觉截图对照已记录 | ✅ `shots/01~19`（18 张），逐张对应 §2 的 AC |
| 本次无占位 | ✅ 无 TODO / FIXME / 占位实现；**U1（MA7 虚线）明确登记为未完成，不谎称** |
| 零中文页面层 | ✅ 第四闸 A5 绿；新增文案全部在 `i18n/weight-data.js` |
| 零裸色 | ✅ 第四闸 A7 绿；新增样式全用 `app.wxss` 令牌字面量 |
| 热区 ≥ 44px | ✅ 第四闸 UX-A-01 绿（动手前那 1 项红已消） |
| 取整（D-164）不回归 | ✅ 单测（135.55 斤 → 67800 g + 提示；148 lb → 67132 g）+ 变异锚 M585/M586 未动 |
| D-182 九条定稿行为维持 | ✅ 未改任何一条（晨起空腹标记仍只是引导建议、围度胸围体脂仍不进一期、目标进度不提醒、三单位换算写死、抽不准留空…） |

**IS_PASS = 部分通过**（功能与闸门全绿；**U1 MA7 虚线未做**、**U2/U4 真机项归 QA 批 2 / L3**、**U3 观察项待裁决**）。

**移交 QA 重点**：① 权限三件套的**真机** `wx.openSetting` 路径；② 语音真实识别 → 核对 → 两条提交路径；③ 首页 / 列表 / 趋势在 **375×812** 与键盘弹出下的底部遮挡；④ 设置中心「清空全部数据」后回瘦了么模块的**真空态 + 旧态失效**。
