# recheck-1-testing · 测试有效性复核（E2E-BUG-weight-001 修复轮）

- 审查维度：测试有效性（审查席「疑得深」· ②fused-mp-dev-team）
- cycle-id：DEV-fix-20261115-01；fix_attempt_id：DEV-fix-20261115-01-R1
- 测试基线：修复前 690/690 → 修复后 693/693（净增 3 条用例，无既有用例删改/预期翻转）
- 复核性质：技术复核（非盲审；已获知修复席测试侧改动清单，独立核验）
- 日期：2026-11-16
- 复核对象：`miniprogram/tests/t-weight-001-pages.test.js`（工作区未提交 diff：新增 3 用例 + wx 桩 scrollOffset 修复）、`docs/development/project/tests/DEV-fix-20261115-01/`（red-test.sh + red-test/ 11 日志 + gate-0~6 七闸证据）

## 结论：**PASS**（对新增测试与六闸证据整体）

3 条新增用例能抓住本缺陷原始形态与四类关键同类回归（入口缺失/URL 改错/保存丢失/恢复丢失，均有红例实证）；期望值独立推导、清空前置真实排除了「onSettings 那次保存顶过去」的假绿；wx 桩修复贴近真机语义且对既有 31 条用例无假绿/假红；六闸证据数字与回执声明全部对上。未发现阻塞项。4 条💭提示见问题清单。

## 逐项核验表

### a. 断言有效性 — PASS

**缺陷原始形态（入口整体缺失）哪条转红**：
- 用例①「趋势页有设置入口且常驻」：`assert(/bindtap="onSettings"/.test(wxml))` 在入口整体缺失时**直接转红**——红例 A 实证（`01-red-A-no-entry.log`：`not ok 20 - …趋势页有**「设置」入口**…`，`# fail 1`）。
- 用例②「趋势→设置来源链路」：原始缺陷态 stats.js 亦无 `onSettings`（本轮 git diff 新增），`page.onSettings()` 将 TypeError 转红（推演；红例 A 只破坏 wxml 侧故仅用例①红，日志显示恰好 fail 1、其余 30 绿，与「用例③独立于 stats」吻合）。
- 用例③「落点分组 focus=weight」直接 openPage 设置中心，职责是落点页契约，不依赖 stats 侧——不转红是正确行为，非缺口。

**同类回归转红路径逐条推演**：
1. URL 改错/丢 focus → 用例② `navs[0].url === "/pages/settings/index?focus=weight"` 逐字断言转红。红例 B 实证（`02-red-B-wrong-url.log` not ok 21）。
2. 保存丢失（onHide 不调 saveScroll）→ 用例② `savedScrollTop === 120` 转红。红例 C 实证（`03-red-C-no-save.log` not ok 21）。
3. 恢复丢失（onShow 不调 restoreScroll）→ 用例② `pending.scrolls.length === 1` 转红。红例 D 实证（`04-red-D-no-restore.log` not ok 21）。
4. 入口被挪进状态分支（wx:if loading / wx:elif loadError / empty 之内）→ 用例① `entryAt < loadingAt` 转红（静态推演覆盖；红例未对此场景单独实证，见 R-T-004）。
5. 绑错函数名（如 `bindtap="onSetting"`）→ 用例①正则转红；页面无 `onSettings` 方法 → 用例①第④断言（typeof function）转红。
6. onSettings 空函数/未导航 → 用例② `navs.length === 1` 转红；改 `redirectTo`/`reLaunch` → `navs[0].type === "navigateTo"` 转红（navigateTo 压栈保活是「返回回原实例」的前提，断言方向正确）。
7. saveScroll 回调 `.bind(this)` 丢失 → savedScrollTop 不被赋值 → undefined ≠ 120 转红；restoreScroll 恢复错值 → `scrolls[0].scrollTop === 120` 转红；rangeKey 被重置 → `rangeKey === "90"` 转红。

实跑复核：`node --test miniprogram/tests/t-weight-001-pages.test.js` → `# tests 31 / # pass 31 / # fail 0`（本机 2026-11-16，137ms）。

### b. 期望值独立性 — PASS

- `120`：是测试**注入**给桩的视口滚动值（`opts.scrollTop: 120`），断言构成「注入→onHide 保存→onShow 恢复」的同值闭环，来源是测试自设输入而非实现输出（与缺陷单真机实测 120 为巧合同值，无抄袭链）。
- `90`：测试输入 `dataset.key="90"`，断言的是**状态保持**（页面实例状态不随跳转丢），非重算值。
- URL 逐字 `/pages/settings/index?focus=weight`：来自已确认规则——AC F-07-AC-14/17 + D-210「设置只此一份」+ 缺陷单 C 区落点约定，且与本文件既有首页用例（`navs[1].url` 同款断言）同源；不是照抄 stats.js。
- **清空前置真实排除假绿**：测试在 `onSettings()`（其内部也调 saveScroll，会把 savedScrollTop 存成 120）之后、`onHide()` 之前执行 `page.savedScrollTop = undefined`。红例 C 是关键实证：C 只破坏 onHide 的保存、**不破坏 onSettings 内的保存**——若没有清空前置，savedScrollTop 仍是 onSettings 存的 120，用例②该断言将假绿；实测 C 转红，证明前置确实让断言只信任 onHide 自己那次保存。设计严密有效。

### c. 红例证据真实性 — PASS（未复跑脚本，静态核验 + 旁证）

- 日志与 SUMMARY 吻合：4 个 red 日志分别为 `not ok 20`（A→用例①）与 `not ok 21`×3（B/C/D→用例②），各 `# fail 1`；4 个 green 日志与 00-baseline/05-final 均 `# pass 31 / # fail 0`；SUMMARY.txt 逐行与日志一致，终态 cmp 校验「逐字节一致」+ 终态全绿。
- 破坏点与转红用例的对应关系正确：A 删 wxml 顶栏（含 bindtap）→ 仅用例①红；B/C/D 均 stats.js 侧 → 仅用例②红；每份日志恰好 fail 1、其余 30 全绿，无连带误伤。
- 脚本还原逻辑核验（静态）：先 `cp` 备份 wxml/js 到 `red-test/.backup` → python 破坏 → 跑测试 → `cp` 还原 → 复跑 → 终态 `cmp` 双文件校验；破坏 A 的锚点字符串（`  <!-- ⚠️ **顶栏常驻**` 与 `  <!-- 加载态（**不是空态**） -->`）在当前 stats.wxml 第 4/17 行确实存在，python `index` 可命中。
- 旁证：当前工作区 stats.wxml/stats.js 完好（实跑 31/31 全绿即证明），未被红例实验污染。
- 未复跑原因：脚本会临时改工作区源文件（虽有备份/还原/cmp 三重保险），静态核验已足够且避免无谓风险——列为审查限制，不影响判定（日志链自洽 + 旁证充分）。

### d. wx 桩修复影响面 — PASS

- **新语义贴近真机**：真机 `createSelectorQuery().in(page).selectViewport().scrollOffset(cb).exec()` 在 exec 时以 `{scrollTop,…}` 回调；新桩登记 `q._scrollCb` 并在 `exec()` 时兑现（`exec` 无参也兑现——真机语义），`opts.scrollTop` 注入视口位置。真机回调为异步、桩同步兑现，但页面 `saveScroll` 回调内只做赋值、不依赖时序，语义等价（与本文件 helpers「ready 同步兑现桩」的既定惯例一致）。
- **旧桩盲区确认**：旧桩 `scrollOffset(){ return this; }` 丢回调且 `exec(cb)` 在 cb 为 undefined 时抛 TypeError（被页面 try/catch 吞）→ saveScroll 在单测下永远拿不到位置——与修复席注释描述一致，此前的确测不到保存链路。
- **既有用例无假绿/假红**：
  - 缺省 `opts.scrollTop=0` 时：新桩下 saveScroll 会写 `savedScrollTop=0`、restoreScroll 因 `top<=0` 不动作（无 pageScrollTo）；旧桩下 savedScrollTop 恒 undefined、restoreScroll 同样不动作——净效果等价，无既有断言依赖两者差异（全文件仅新用例② 使用 `pending.scrolls`）。
  - `drawChart` 链 `.in(this).select("#statCv").fields({...}).exec(cb)`：新桩先查 `_scrollCb`（该链未调 scrollOffset → undefined → 跳过）再 `cb(res)`，res 形状与旧桩一致——趋势图用例（moves/strokes/strokeLog）实跑全绿证实。
  - 本文件 31/31 全绿（实跑 + gate-1 693/693）。
  - **其他测试文件不受影响**：`git grep` 确认 `t-todo-001-pages` / `t-ledger-001-pages` / `t-expiry-001-continuity` 各自定义独立的选择器桩（未改动），本次只改 t-weight-001 文件内 wxStub。

### e. 六闸证据抽查 — PASS（数字与回执全部一致）

| 闸 | 声明 | 日志实证 |
|---|---|---|
| gate-0 修复前 | 690/690 | `# tests 690 / # pass 690 / # fail 0` ✓ |
| gate-1 修复后 | 693/693 fail 0 | `# tests 693 / # pass 693 / # fail 0`；三条新用例在实际运行中 `ok 536/537/538 - E2E-BUG-weight-001 …` ✓ |
| gate-2 selfcheck | 272 项 | `✅ 全部自检通过`；✓ 计数 273（= 272 断言 + 1 行「脚本加载无异常」前置检查），与 gate-3 引用的 `运行时断言 272 条（✓272 / ✗0）` 互洽 ✓ |
| gate-3 dod | 122 条阻塞 0 | `DoD 122 条 … ✅ 无阻塞问题` ✓ |
| gate-4 minicheck | 188 项未变 | ✓ 计数恰 188、✗/❌ 计数 0、`✅ 小程序守卫全部通过`（注：日志中 `[D-188]` 是 DoD 编号非项数，未混淆）✓ |
| gate-5 mutation | 661 抓到/漏网 0/失配 0 | `变异 661 条 | 抓到 661 条 | 漏网 0 条`、`坏了 0 条`、`失配/不唯一 0 条`、`✓ 基线自检全绿（未变异）` ✓ |
| gate-6 verify-optimize | 28 | `✅ 专项验证全部通过（28 项）` ✓ |

### f. 源码文本索引断言的稳健性 — 评估（💭 不阻塞）

用例① 的 `indexOf('bindtap="onSettings"')` / `indexOf('wx:if="{{loading}}"')` 等取**首个出现位置**。当前 stats.wxml 顶栏注释（第 4~12 行）不含这些字面量，索引无歧义；且 `errAt > loadingAt && emptyAt > errAt` 分支顺序断言同时锁定了结构，降低误判面。风险：未来 wxml 改版若在**注释**中引用 `bindtap="onSettings"` 或 `wx:if="{{loading}}"` 字样，entryAt/loadingAt 可能指向注释位置 → 脆断（false red）而非漏放；与首页 D-204 既有「设置入口常驻」用例（t-weight-001 166-178 行）同款纪律、风格统一。守卫型断言宁可脆断不可漏放，可接受——见 R-T-004。

## 问题清单

### 🔴 阻塞

无。

### 🟡 建议

无。

### 💬 提示

- **R-T-001**（c 项 · red-test.sh 措辞与锚点脆弱性）
  - 位置：`docs/development/project/tests/DEV-fix-20261115-01/red-test.sh:7`（注释「破坏只发生在**副本**里」）与 :59-63（python `s.index` 注释锚点）。
  - 现象：①实际机制是**直接改工作区源文件**、靠 `.backup` 备份 + `cp` 还原 + `cmp` 校验（非「副本」上运行），措辞有误导；②无 `set -e`，若 wxml 改版后注释锚点消失，python 抛 ValueError 但脚本继续、以**未破坏**的文件跑 run_case → check_red 会误报「假绿」；中途打断（Ctrl-C）会留下被破坏的工作区文件。
  - 依据：脚本全文静态审读；破坏锚点字符串在当前 wxml 第 4/17 行存在（本轮可命中）。
  - 影响：不影响本轮证据有效性（日志自洽 + 终态 cmp + 当前全绿旁证）；仅影响复用/改版后的可靠性。
  - 补测/改进方向：下次复用时把破坏改到临时目录副本或加 `set -e` + trap 还原；注释改为如实描述「改工作区文件→还原→cmp」。
- **R-T-002**（d 项 · 同款保存链路盲区在其他测试文件仍存在）
  - 位置：`miniprogram/tests/t-todo-001-pages.test.js:72-76`（桩仍丢 scrollOffset 回调）、:425（`page.savedScrollTop = 480` 手工塞值绕过保存链路）；`t-ledger-001-pages.test.js:67-69`、`t-expiry-001-continuity.test.js:37-40` 同丢回调；`pages/weight/list.js:248-260`（与 stats 同款 saveScroll/restoreScroll，本文件亦无用例覆盖其保存恢复链）。
  - 现象：todo 页保存链路仍是「手工塞 savedScrollTop」模式——正是本次修复注释里点名的假绿形态；本次只修了 t-weight-001 一个文件的桩。
  - 依据：git grep scrollOffset/savedScrollTop 实测。
  - 影响：属**既有**盲区、非本次引入、不在本缺陷 AC 范围（F-07-AC-14/17 趋势来源已有效覆盖）；但同类「保存链路测不到」风险在 todo/list 等页延续。
  - 验证限制/去向：不阻塞本单；建议后续维护轮把本次的回调式桩做法推广到其余三文件并补对应页面保存恢复用例（经评审官路由 QA/修复席，非本单义务）。
- **R-T-003**（e 项 · 闸 5 的两点边界）
  - 位置：gate-5-mutation-check.txt（头部时间戳 2026-11-16 03:34:37，早于 gate-1 的 13:05）。
  - 现象：①闸 5 与闸 1「同一代码态」仅有 EVIDENCE-INDEX 声明（其间仅增证据文件/doc 数字同步），未逐字节比对；②661 条变异是**守卫锚点/规格变异**（对检查器自身区分力的自检），不含本次新增入口代码的专属变异锚点。
  - 影响：新增代码的区分力已由 red-test 四点破坏实验独立证明，闸 5 结论不受影响；代码态同一性属流程可信度问题，非测试有效性缺口。
  - 验证限制：我未复跑全量六闸（按派发简报禁止），以上为日志抽查结论。
- **R-T-004**（a/f 项 · 两个未实证的小场景）
  - ①「入口被挪进状态分支」场景：断言 `entryAt < loadingAt` 静态覆盖明确，但红例 A 只实证了「整块删除」，未对「挪进分支」单独做转红实验；②用例① 的 indexOf 文本索引在 wxml 大改版（注释引用关键字符串）时可能脆断。
  - 影响：均为低概率回归路径/维护性问题，断言逻辑直白、误放风险低。
  - 方向：后续红例实验可加一个「挪进 wx:else 分支」破坏点；文本索引可考虑改用逐节点匹配（收益有限，不强求）。

## 审查限制声明（未复核项如实列）

1. **未复跑 red-test.sh**：静态核验脚本还原逻辑（备份→破坏→还原→cmp）+ 当前工作区完好且实跑全绿为旁证；「终态逐字节一致」采信日志 cmp 输出，未亲手重放。
2. **未跑全量六闸**：按派发简报仅允许串行跑单文件 `node --test miniprogram/tests/t-weight-001-pages.test.js`（已跑，31/31 绿）；gate-0~6 为日志抽查，未重放。
3. **闸 5 代码态同一性**（03:34 vs 13:05）未逐字节验证，依 EVIDENCE-INDEX 声明采信（见 R-T-003）。
4. **git 工作区其他改动**（`docs/requirements/WORKING-CONTEXT.md`、`decisions.md`、③测试周期工件、coverage/test-cases/test-plan 归档重命名等）不在本维度判定范围，未审；EVIDENCE-INDEX 已自曝 README/handoff 数字同步 2 文件超出简报可写范围并请主理人复核，该事项属实（git status 可见），归主理人处置。
5. 隔离纪律遵守：未读 `recheck-1-correct.md` 及 reviews/ 下其他周期报告；源码/测试只读，未改任何源文件（唯一写入 = 本报告）。
