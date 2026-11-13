# project 模块原型 / 设计系统变更史（prototype-changes.md）

- 建立：2026-11-02（文档迁移批 C · #49，视觉设计师席位）。最新在上。
- 范围：项目级视觉系统三份当前稿——[`../prototypes/design-tokens.md`](../prototypes/design-tokens.md)、[`../prototypes/design-direction.md`](../prototypes/design-direction.md)、[`../prototypes/ux-spec.md`](../prototypes/ux-spec.md)——的修订原因、剥离原文与源文件互相矛盾时的取舍。需求侧剥离物在 [`requirements-changes.md`](requirements-changes.md)（#50 建）。
- 合并前原文全文快照（只读，第 1 行为归档横幅，其余逐字节等于迁移前文件）：
  - [`snapshots/2026-10-29-视觉定稿规范-合并前原文.md`](snapshots/2026-10-29-视觉定稿规范-合并前原文.md)（原 `docs/design/03-视觉定稿规范.md`，下文记作 **V**，行号 = 原文件行号）
  - [`snapshots/2026-10-31-设计系统-暖纸调性-合并前原文.md`](snapshots/2026-10-31-设计系统-暖纸调性-合并前原文.md)（原 `docs/requirements/optimize/设计系统-暖纸调性.md`，下文记作 **S**）
  - 批 A 已归档的施工期文件：[`snapshots/2026-10-29-施工地图.md`](snapshots/2026-10-29-施工地图.md)（§0.1 / §0.2 / §4.2 记 r66 范围与拍板转述 → D-048 / D-050 / D-051）、[`snapshots/2026-10-29-B2-施工规格.md`](snapshots/2026-10-29-B2-施工规格.md)（§3.2.1 / §7 → D-056 / D-064）、[`snapshots/2026-10-28-视觉方向提案.md`](snapshots/2026-10-28-视觉方向提案.md)（三方向 A / B / C，核心结论被 D-022 推翻）。
- 原 `docs/design/03-体验规范.md`（→ ux-spec.md）**没有**另存全文快照：它是整文件 `mv` 后就地改写，被替换的 23 段原文逐段收在本文 §A。

---

## 2026-11-06 · 导航、设置与保质期连续操作 · 版本 2026-11-06-3

- 依据 C-014、D-205–D-211。单返回、记账50字备注弹窗、待办底部按钮居中约束、统一应用设置中心及业务子页来源返回；保质期新建/辅助/编辑/删除/筛选/分类/提醒连续流程修正；全量导出与清空覆盖当前记账模拟态。
- 当前入口 `prototype/index.html`，离线单文件 `prototype/dist/保质期管家-原型.html`。17项作者隔离序列通过、3项临时副本负例捕获；纯文件导出完成，生产/core指纹无变化。
- 真实交互与视觉均 NOT-VERIFIED，无同版截图；保持既有安全拒绝边界，不运行浏览器或全量mutation。当前源/导出指纹、完整F/AC/view映射、工具变更及限制见 expiry/history/walkthroughs/2026-11-06-navigation-settings-author.md。

## CHG-P-010 / 2026-11-04 / round-7 修复轮：四模块 API 导出修复 + 旧 IA 残留清理 + 总览如实口径 + expiry 表单判定统一（R7-P-01~07 · 原型师）

**依据**：round-7 主理人浏览器实操走查 [`2026-11-04-round7-click-through.md`](2026-11-04-round7-click-through.md)（真实点击/表单/导航，7 项发现）。改动主载体 `prototype/index.html`，**行数 15305 → 15201**；版本注释 → **`2026-11-04-2`**；四模块分登记见各模块 `history/prototype-changes.md` 同号 CHG-P-010。

### 原型侧（prototype/index.html）

- **R7-P-01〔P0〕四处导出去壳**：`window["__M_{LEDGER,TODO,WEIGHT,KIT}__"]` 由 `{get:function(){return {…getter 映射…}}}` 外壳改为**直挂 getter 映射**（getter 内容一字不改）→ `__M_TODO__.go` 等内联直调复活（todo 35+ / weight 47+ 处受灾面）。**kit 段连带补修**：原导出语句落在 kit 页面层 IIFE **之外**（作用域断链被未求值的外壳掩盖，去壳后访问 `__M_KIT__.nav` 即 `ReferenceError`）→ 导出 try/catch 移入 IIFE 内（`render();` 之后）。
- **R7-P-02〔P1〕ledger 默认落点 home + 旧「工具箱入口」演示页删除**：`S.page` 初始 `"toolbox"` → `"home"`；`renderToolbox()`（`mp-toolbox-entry`，含「设为默认后…」「当前默认」「⏳ 开发中」「完整工具箱页以 prototype/index.html 为准」违规文案与死按钮）整体删除；连带 render 分支、走查面板「工具箱入口」按钮（VIEWS）、ACTS `open-tool`/`set-default` 死动作、导出 getter、shot 钩子分支（兜底落 home）。
- **R7-P-03〔P1〕todo/weight 旧「工具箱」视图删除**：todo `S.view` 初始 `"toolbox"` → `"list"`；todo/weight 两处 `viewToolbox()`（`mp-toolbox`）整体删除（连带 render 分支、导出 getter、shot 兜底 list/home、走查面板「工具箱」按钮、文档头视图 ID 表前缀）。weight 落点本就 home（未动）。
- **R7-P-04〔P1〕总览「本月收支」空态去假话**：「还没记过账 / 记一笔，月底就知道钱都去哪了」→「**演示账目在记账模块里 / 总览聚合读真实记账数据，随 ② 实现落地。**」（不声称用户没记账；不用 DoD 95 禁词「台账」——首版文案踩中，快照基线 selfcheck 抓出后改「记账数据」）。
- **R7-P-05〔P2〕「今天要做的事」去重**：删正文行 gt（sechead hint 保留 → 与姊妹卡「本月收支」同构；verify-optimize「今天要做的事」正锚由 hint 满足）。
- **R7-P-06〔P2〕expiry 添加表单**：分类标题加 `*` 必选标记；分类未选 / 名称未填时行内常显原因提示（`catErr`/`nameErr`）；保存键判定统一 `${f.cat&&(f.name||"").trim()?"":"disabled"}`（原只判分类 → 保存成功重置表单后〔分类按 DoD 49 预填、名称空〕保存键反而可点）；`nameInput` input 事件**轻量同步**按钮态与提示（不整页 render，防焦点丢失）。
- **R7-P-07〔建议〕杂项**：`<title>` 与文档头 h1 →「CC Helper · 整合原型」（sub 补稿次 2026-11-04-2）；说明⑧ 与导览注释去「右上角」方位词（走查实测返回键在顶栏标题左侧，取「去掉方位词」选项）；今日指数 `<span class="unit">/ 100</span>` → ` / 100`（渲染「100 / 100」）。

### tools/ 闸门重锚（逐条）

| # | 文件 | 改动 | 验证 |
|---|---|---|---|
| 1 | `tools/verify-optimize.js` A8 | 「还没记过账」正锚 → 新文案正锚「演示账目在记账模块里」+ 旧假话**负锚**（R7-P-04） | 断言输入在真浏览器实测成立（newLedgerCopy=true / oldFakeCopyGone=true） |
| 2 | `tools/selfcheck.js` DoD 76 | 场景 `name:""` → `name:"我写的"`（R7-P-06 判定含名称后原场景会假红）；断言文字补「且已填名称」 | 快照基线 selfcheck 全绿（272 项） |
| 3 | `tools/selfcheck.js` §5.2 F2.1 | ② 场景补 `name:"已填名称"` + 新增第三态断言（名称空 → 置灰 + `nameErr` 行内提示；分类空态补 `catErr` 断言） | 同上 |
| 4 | `tools/mutation-check.js` M320 | from 锚更新为新按钮行（判定含名称），to 不变（整个置灰判定被去掉） | **副本杀死验证**：from 唯一命中 1 次 → 应用 to → 快照 selfcheck 恰 1 项红 =「未选分类时保存按钮置灰」（归属与 M320 注释一致） |
| 5 | `docs/requirements/handoff.md` + `README.md` | 行数锚 15305 → 15201（§3.1 / §3.3 基线表 / README §3.1）；selfcheck 9445→9460、mutation-check 6374→6376 随 sync 一并 | `node tools/sync_docnums.js` 两轮收敛；快照基线 DoD 91/103 全绿 |

**验证方式**（快照副本，非主工作区跑闸）：`/tmp/r7-kill/` 最小快照（排除 .git/node_modules/snapshots）→ 基线 `node tools/selfcheck.js` **全绿** → M320 to 变异副本 → 恰 1 项红（杀死）→ 快照已删。`node tools/mutation-precheck.js`（秒级静态锚校验）：**661/661 锚点可用，0 死变异**。浏览器实测（127.0.0.1:8899 + 真点）：四模块导出直调全通、todo 任务卡/weight「记一笔」CTA/数字键盘复活、三模块落点 = home/list/home、旧 IA 文案可见文本 0 残留、表单三态判定 + 保存成功重置恢复禁用、「100 / 100」、`__MERGE_MODULE_ERRORS__` 空。**未跑**：全量 mutation-check（数小时级，按指令留主理人）；六闸统一跑由脚本随后执行。

### 评审与 REVISE 处置（round-7-fix 评审 · 主理人执行，2026-11-05）

- **评审结论**：评审官 round-7-fix（[`reviews/2026-11-04-overall-review-round-7-fix.md`](reviews/2026-11-04-overall-review-round-7-fix.md)）——**42 项核验通过**（原型 7 + 文档 25 + 收口 3 份 + 六闸本席实跑〔selfcheck 272 / minicheck 184 / verify-optimize 20 / 预检 661〕+ 锚重锚逐条 + M320 杀死独立复现）；**REVISE 1〔HIGH〕+ LOW 2**。
- **RV-01〔HIGH〕已修（主理人）**：R7-P-03 删 `viewToolbox()` 时漏清三处顶栏返回键内联引用 `__M_TODO__.go('toolbox')`（:11045 列表 / :11061 空态 / :11179 设置）——点击后 render() 无 `toolbox` 分支 → `V.innerHTML=""` **整屏空白**，且正落修复后的默认落点视图（姊妹模块 ledger/weight 返回走 `data-act="back"` → home，todo 为孤例残留）。修法：列表/空态（落点视图）`‹` → `__MERGE_NAV__.exit()` 退总览（与「‹ 总览」浮标同路径，补 `aria-label="返回今日总览"`）；设置页 `‹` → `go('list')` 回模块首页（对齐姊妹模块子页 back→home 语义）。原位替换、**行数 15201 不变**。
- **RV-01 防复发负锚**：`tools/verify-optimize.js` **A9 增⑦**——index.html 全文不得出现 `go('toolbox')` 字面量（单/双引号两式；内联 onclick 死引用不进 `__MERGE_MODULE_ERRORS__`，grep 断言与截图走查此前对此全盲）；A9 原位扩展、**项数守恒 20**；verify-optimize.js 541→546 行（该文件行数无文档锚）。**杀死验证**：临时回滚一处死引用 → A9 红（失败信息点名 RV-01）→ 还原 → 20 项复绿。
- **修后复验（主理人实跑）**：六闸串行全 exit 0；浏览器真点回归——冷启动落总览、待办卡进 `mp-todo-list`、列表 `‹` 退总览（mod-open 移除）、空态 `‹` 退总览、设置页 `‹` 回 `mp-todo-list`（干净态 12 条种子与空任务态两变体均验）、`__MERGE_MODULE_ERRORS__` 空 / `__LAST_ERROR__` null。
- **RV-02〔LOW〕**：SK-01 跳过理由技术细节更正——`tools/dom_probe.js`（`npm run check:dom`）dump 全 body DOM，模块段旧 toolbox 视图**在其探测路径内**（原「不在探测路径」说法不成立）；但探针断言自 D-186 起已整体失真（`?shot=tools` 目标页退役）系既有债非本轮新增——重锚/退役登记 WORKING-CONTEXT 未决表 **DOM-PROBE**。
- **RV-03〔LOW·已裁定关闭〕**：工作流内「U+FFFD 复扫余 1 处」在项目文件不可复现（评审官 + 主理人各两轮全仓扫描均 0 命中）——判定为闸门修复手末次写盘与脚本复扫的**时序差**（修复落在复扫 grep 之后）；项目交付物现状 0，关闭。

## CHG-P-009 / 2026-11-04 / 四模块原型并入整合原型（D-188 · 单一整合原型 · 原型师）

**改动**（`prototype/index.html`，**行数 3427 → 15305**、字节 133319 → 893456；版本注释 `2026-11-03-7` → **`2026-11-04-1`**）

D-188 用户裁决：把**四份模块原型**（记账 / 待办 / 瘦了么 / 百宝箱）**合并进** `prototype/index.html`，产出**单一整合原型**；今日总览五入口**真导航**到并入的模块页面；「该工具仅在小程序端提供」类徽标 / toast / 文案**全清零**。

### 做法：脚本化机械变换 + 定点语义补丁（两层都可重复执行）

| 层 | 文件 | 职责 |
|---|---|---|
| 结构层 | `/tmp/merge5_gen.js` | 提取四模块的 `<style>` / phone 内层 / 走查面板 / 内联脚本 → **加作用域**（每条选择器加 `#pg-{m} ` 前缀，`:root` 改挂 `#pg-{m}`）→ **id 改名** → **包 IIFE** → 拼装进主原型（CSS 进既有 `<style>` 尾部；模块 IIFE 进**唯一内联 script 末尾**、`window.__APP__` 之后） |
| 语义层 | `/tmp/merge5_patch.js` | 导航接线（`__MERGE_NAV__`）、五卡真导航、文案改写（块⑥⑦ / 徽标 / aria-label）、走查钩子适配（`?shot=` 前缀）—— 共 **19 处定点替换**，每处断言「命中恰好 1 次」 |

### 四个模块容器与导航机制

- 容器：`<div id="pg-ledger|todo|weight|kit" class="pgroup" data-module="…" hidden>`，**置于主原型 `.screen` 内**（`#viewport` 之后），叠在总览之上（`position:absolute; top:52px; bottom:0; z-index:45`）。
- 进模块：`handleAction("open-module")` / `quick-ledger|todo|weight` → `__MERGE_NAV__.show(id)` → 隐藏其余 pgroup、显示目标、给 `#screen` 加 `.mod-open`（→ 总览的 `#viewport` / `#tabbar-slot` 隐藏，**DOM 不销毁** → 返回时状态原样恢复）。
- 出模块：模块内「‹ 总览」入口（`data-mnav`，优先挂进模块自己的 `.appbar`/`.nav`/`.navbar` 末位，模块没有顶栏时退化为右上角浮标）→ 主原型点击分发 → `__MERGE_NAV__.exit()`。
- 事件隔离：主原型的 `data-act` 分发**跳过 `.pgroup` 内的目标**；四模块各自的 `document` 级监听器加了 `closest("#pg-{m}, #pg-{m}-rev")` 守卫 → 两边不串流。
- 模块的 `localStorage` 键与 `data-view` / view-id **一律不改**（模块自己的命名空间）。

### id / keyframes 改名落实表

| 模块 | 原 id | 新 id | 依据 |
|---|---|---|---|
| ledger | `recTm` / `scnNav` / `scnNav2` / `viewNav` / `walkNote` | `m-ledger-*` | 与主原型无冲突，但**统一前缀**便于并入段自洽 |
| todo | `viewport` / `scen` / `btn-clear` / `btn-reset` | `mtd-viewport` / `mtd-scen` / `mtd-btn-clear` / `mtd-btn-reset` | `viewport` 与主原型撞车 |
| weight | `viewport` / `scen` / `btn-clear` / `btn-reset` / `btn-fault` | `mwl-viewport` / `mwl-scen` / `mwl-btn-clear` / `mwl-btn-reset` / `mwl-btn-fault` | `viewport` 与主原型撞车；`scen` / `btn-*` 与 todo 撞车 |
| kit | `VP` / `TOAST` | `mkt-VP` / `mkt-TOAST` | 与 ledger 的 `VP` / `TOAST` 撞车 |
| ledger | `@keyframes wv` | `@keyframes m-ledger-wv` | 与主原型的 `wv` 撞车（引用同步改） |
| todo / weight / ledger | L1 同名成员 `addDays` / `addMonths` / `fromISO` / `toISO` / `today` / `pad` / `blankForm` | `m_*`（模块内改名） | 主原型 L1（`prototype/core.js`）成员不得在 `index.html` 里再定义一份（DoD 88） |

### 「仅在小程序端」清零

- 入口卡徽标（`m.mini ? '<span class="toolbadge">仅小程序端</span>'`）**删除**（模块已能进去 → 留着 = 界面说谎）。
- 快速开始三格的 `aria-label`（「（该工具仅在小程序端提供）」）**改写**；`toast("该工具仅在小程序端提供")` / `toast("百宝箱目录在小程序端打开")` **两条提示删除**（改为真导航）。
- 总览块⑥「待办」/ 块⑦「本月收支」→ 改为**真入口按钮**（`quick-todo` / `quick-ledger`），**仍不渲染任何金额/件数**（原型没有账目数据源 → 假数据红线不动）。
- **全文件 `仅在小程序端` / `仅小程序端` 命中 = 0**（含注释、aria-label、徽标、toast 文案）。

### `tools/` 改动逐条

| 文件:位置 | 改因（依据） | 处置 |
|---|---|---|
| `tools/selfcheck.js:8698` | D-188 预授权：百宝箱页面层并入后，断言对象从模块原型文件改指整合原型 | `docs/requirements/kit/prototypes/prototype.html` → `prototype/index.html`（该文件随后被 `git rm`） |
| `tools/selfcheck.js:8859` | 同上 | 同上 |
| `tools/selfcheck.js`（L1 边界检查） | 并入段内联了百宝箱自己的 L1（`core.js` 全文）→ 不是「主原型抄了一份 L1」 | 判据只取**并入段之前**的主原型脚本（按 `D-188-MODULE-SECTION-START` 切分） |
| `tools/selfcheck.js`（44px 热区检查） | 四模块按各自设计令牌与走查记录交付，D-188 **不改其设计** | 判据**排除 `#pg-*` 模块作用域**（含内联 `cursor:pointer` 的模块类名） |
| `tools/selfcheck.js`（r62 诚实性检查） | 「点入口 → 如实告知在小程序端」的口径**随 D-188 翻面**（现在点进去**真有页面**） | 改写为「可点 + **真进模块** + 不得再标「只在小程序端提供」+ 不得弹那条提示」 |
| `tools/verify-optimize.js`（A8 / A9 / A10⑥ / B4） | 同上（预授权重写，**保留断言意图**：无死链、无假数据、焦点与 aria-label 口径） | 改写为新行为断言 |
| `tools/mutation-check.js`（M99） | 入口表行文本已变（`mini` 字段删除） | 锚点更新（守「入口表 id 防漂移」不变） |
| `tools/mutation-check.js`（M653） | 原锚点「仅小程序端徽标」已随 D-188 退役 | **换守**等价新行为：模块容器 id 被改坏 → 点进去进不去 = 界面说谎 |
| `tools/mutation-check.js`（M63 / M107） | 四模块的 `:root` 令牌也进了本文件 → 短锚点（`--line-input:#917d6d;` / `--primary:#4d3045;`）**不再唯一**（7 / 9 处）→ 死变异 = 零区分力 | **重锚**到主原型 `:root` 的整行（M63）与「主色（梅子紫）」注释 + 整行（M107） |
| `tools/export_prototype.js`（零外链守卫） | 正则把 `data-src="voice"` 误判成外部资源；运行期模板值 `${…}`（百宝箱 `URL.createObjectURL`）也不是外链 | 加否定后顾 `(?<![-\w])` + 放行 `${…}` |
| `tools/shot_prototype.js` | D-188 预授权：追加模块走查项 | 清单追加 4 条模块走查项（`ledger:home` / `todo:list` / `weight:home` / `kit:home`）+ 1 条「模块 → 返回今日总览」（用**原型副本**注入一次真实点击，**源原型不改**） |
| `docs/requirements/handoff.md` | 实测基线数字漂移（DoD 91① / DoD 103） | `index.html` 行数 3427 → **15305**；`selfcheck.js` 行数 9365 → **9397** |

### 退役清单（`git rm`）

| 文件 | 处置 |
|---|---|
| `docs/requirements/ledger/prototypes/prototype.html` | **已 git rm**（页面层并入 `prototype/index.html`） |
| `docs/requirements/todo/prototypes/prototype.html` | **已 git rm** |
| `docs/requirements/weight/prototypes/prototype.html` | **已 git rm** |
| `docs/requirements/kit/prototypes/prototype.html` | **已 git rm** |
| `docs/requirements/kit/prototypes/core.js` | **保留原位不动**（第四闸 `minicheck` 从该路径 `require`；其全文已**内联**进整合原型以保持自包含） |
| 各模块 `design-tokens.md` / `design-direction.md` | **保留不动** |

### 闸门实测（六闸）

| 闸 | 结果 |
|---|---|
| ① `node tools/selfcheck.js` | **EXIT=0** |
| ② `node tools/minicheck.js` | **EXIT=0** |
| ③ `node tools/dod_coverage_check.js` | **EXIT=0** |
| ④ `node tools/mutation-check.js` | **EXIT=0** —— 变异 **661 条 → 抓到 661 条 / 漏网 0 条 / 变异坏了 0 条 / 锚点失配或不唯一 0 条**（`mutation-precheck.js` 亦 EXIT=0：661 条锚点全部可用）。⚠️ 因四模块的 `:root` 令牌也进了本文件 → **M63 / M107 的短锚点不再唯一**（死变异 = 零区分力）→ 已**重锚**到主原型 `:root` 的整行（M63）与「主色（梅子紫）」注释 + 整行（M107） |
| ⑤ `node tools/verify-optimize.js` | **EXIT=0**（20 项） |
| ⑥ `node tools/export_prototype.js` | **EXIT=0**（自包含 ✅ · 渲染验证 ✅） |

### 视觉走查（headless Chrome，9 张）

`/tmp/shots-2026-11-04-merge/`：`01-coldstart-overview` / `02-overview-scroll` / `03-entry-closeup` / `04-tool-header-back-overview` / `05-module-ledger-home` / `06-module-todo-list` / `07-module-weight-home` / `08-module-kit-home` / `09-module-back-to-overview`。逐张目视：四模块各自的设计语言在手机壳内**未被主原型样式污染**（作用域前缀 + 特异度压制生效），五入口卡**无徽标**，总览块⑥⑦**只有入口没有假数据**。

### 未验证 / 模拟限制（交主理人裁决）

1. **模块侧热区（44px）未按 DoD 39 复核** —— 四模块按各自设计令牌与走查记录交付，D-188 不改其设计；模块内若干控件 < 44px（如百宝箱 `.mini` 28px、`.navback` 30px）→ **需在各自模块需求目录里单独走查**。
2. **模块的走查记录仍是空的** —— 记账模块的 `walkNote` 原文即「（走查后由实现方回填）」；并入只做了**结构与视觉**的走查，**未做业务逐条走查**。
3. **`?shot=` 前缀钩子**：主原型走查钩子对带 `:` 的值**直接返回**（否则会把 `UI.page` 设成不存在的页面名）→ 模块走查项由**模块段自己**处理。
4. **原型副本走查项**：`09-module-back-to-overview` 用的是**原型副本 + 一次真实点击**（Chrome CLI 无法点按钮）→ **源原型未被改动**。
5. **模块的 `localStorage` 数据**在并入后与独立原型一致（键名未改）→ 同一台机器上两种入口看到同一份数据。


---

## CHG-P-008 / 2026-11-03 / 变异闸 13 条死变异修锚（D-186 重构的最后一处闸门收尾 · 原型师）

**改动**（`tools/mutation-check.js`，**行数 6368 → 6368 不变**、变异条数 **661 → 661 不变**）

IA 重构把工具箱页与「设为默认工具」整体退役后，变异清单里 **13 条**的锚点指向了**已不存在的代码/已改写的规格文字** → 变异打不上 = **零区分力**（闸门把「变异没打上」误报成「漏网」）。逐条处置：**守的行为仍在 → 重锚**；**行为已退役 → 换守等价新行为**（编号保留）。

| 变异 | 目标文件 | 处置 | 新锚点（现文） |
|---|---|---|---|
| M39 | prototype/index.html | **重锚**（白名单合并仍在） | `const db = {` …（14 键版整块）→ `to` 改为 `Object.assign({}, DEFAULTS, parsed, {` |
| M90 | expiry/prd.md | **重锚**（数字随 D-186/D-187 变） | `⚠️ **实测是 21 处，不是「两处」**…` |
| M98 | prototype/index.html | **换守**（落点分流已退役 → 守「固定落今日总览」） | `UI.page = "overview";` → `to` 改成 `"home"` |
| M99 | prototype/index.html | **换守**（占位工具已退役 → 守「入口表 id 防漂移」） | `{ id:"todo",   name:"待办", … }` → `to` 改成 `id:"todoX"` |
| M101 | prototype/index.html | **重锚**（返回层级仍在，目标改了） | `else if (UI.page === "home") go("overview");` |
| M102 | prototype/index.html | **换守**（`defaultTool` 字段已删 → 守「老盘残留必须被丢弃」） | `lastShelfByCat: (parsed.lastShelfByCat …` → `to` 追加 `defaultTool:` 一行 |
| M124 | expiry/prd.md | **重锚**（21 处） | `原型 \`save(DB)\` 共 **21** 个调用点` → `to` 写回旧数 23 |
| M125 | expiry/prd.md | **重锚**（23 处） | `\| \`escapeHTML\`（23 处调用）（D-186 前 24…） \|` → `to` 写回 24 |
| M126 | expiry/prd.md | **重锚**（键名表去掉 `defaultTool`） | `\`{schemaVersion, …, lastShelfByCat, weights, weightSettings, ledgerEntries}\`…` → `to` 去掉 `weights` |
| M127 | expiry/prd.md | **重锚**（14 键） | `根对象键集合必须恒为 14 键` → `to` 写回 13 |
| M164 | prototype/index.html | **换守**（引导文案已删 → 守「百宝箱一行合并卡」） | `const cls = m.id === "kit" ? "toolcard clickable kitstrip" : …` → `to` 去掉 kitstrip |
| M602 | expiry/prd.md | **重锚**（键名表） | 同 M126 的锚 → `to` 去掉 `weightSettings` |
| M653 | prototype/index.html | **换守**（「仅小程序端」判定仍在 → 守徽标不丢） | `const badge = m.mini ? \`<span class="toolbadge">仅小程序端</span>\` : "";` → `to` 置空 |

**「杀死」验证（不止锚点可用，还要真的被断言抓住）**：在仓库副本（`/tmp/mut-kill`）上逐条施加变异并跑 `tools/selfcheck.js`，**基线 2 红 → 每条变异都让失败数上升**（2 → 4~11），新增失败行即该变异的守点（如 M164 → 「百宝箱必须渲染为**一条**一行合并入口卡（.kitstrip），实得 0 处」；M98 → 「首启冷启动应落在今日总览，实际：home」；M102 → 「根对象键集合应恰好是 §7.5 的 14 键，实际 15（多了 defaultTool）」）。

**顺带**：`tools/selfcheck.js` 的 DoD 87 覆盖度登记表（`MIGRATION_ROWS`）里 `escapeHTML` 行的行名同步为 PRD 现文（`（23 处调用）（D-186 前 24…）`），并把行名比对放宽为「**精确优先、精确找不到时退到剥掉尾部括注**」（规格里开始出现「（原行随 D-186/D-187 重写）」这类说明性括注 → 逐字精确比对会把它当成行名的一部分 → 规格加一句注记就假红；**实质不变**：行名本体仍必须在 §14.4 里真实存在）。

**顺带修一处历史乱码**：`tools/mutation-check.js` :4168 注释里有 **2 个 U+FFFD**（HEAD 既有，非本轮引入）→ 修为「其实是变异坏了」；本轮所有改动文件 **U+FFFD = 0**。

**闸门实测**：`node tools/mutation-precheck.js` → **✓ 全部 661 条变异的锚点均可用（无死变异）**（exit 0）；`node tools/selfcheck.js` → 余 2 红，**全部是文档侧数字未落**（`docs/requirements/handoff.md` 的「§3.1 selfcheck.js 行数 = 9349」→ 实测 **9365**）+ 其派生；`tools/verify-optimize.js` ✅ 20/20；`tools/dod_coverage_check.js` ✅ 无阻塞；`tools/minicheck.js` ❌ 2 项（均由 selfcheck 红派生）。

---

## CHG-P-007 / 2026-11-03 / 三份 tools/ 闸门脚本的旧 IA 断言改写（CHG-P-006 的收尾 · 原型师）

**改动**（只改不增删：`tools/` main-only 文件数 **180 → 180**，未跟踪新文件 0）

1. **`tools/selfcheck.js`**（9292 → 9349 行）：冷启动落点断言「工具箱页」→「今日总览」；DoD 66 改「今日总览列出五模块入口 + 百宝箱为一行合并卡 + 无占位卡」；DoD 67 翻成**对账式**（「设为默认」入口 / 存储键 / 导出键 / 冷启动分流四路查无此物）；DoD 68 改「冷启动固定落总览 + 老盘 `defaultTool` 残留被白名单丢弃」；DoD 69 改「工具首页返回回今日总览 + 总览是栈底无返回按钮」；DoD 70 改「`defaultTool` 字段已移除」；DoD 94 口径**反转**为「无『设为默认』引导文案」；DoD 95 渲染层守卫的载体 `renderTools` → `renderOverview`；r62 DoD 121/122 改「入口卡可点 + 标『仅小程序端』+ 点击如实告知」；**根对象键数一律改为从 PRD §7.5 解析**（D-187：15 键 → 14 键，写死数字 = 规格改键那轮集体假红）；DoD 87 覆盖度登记行**原位换名**为「今日总览架构：冷启动落总览 + 模块入口直达（§4.4 / §5.9 / D-186）」（条数不变）；页面层成员清单 `renderTools` → `renderOverview`。
2. **`tools/verify-optimize.js`**（509 → 529 行）：A2 翻成「『设为默认』功能已移除」；A9 反转为「今日总览**五入口**可达、无死链」（expiry 真进 / 其余四张如实 toast 且不跳页 / 总览是栈底返回不跳走）；B1–B5/B7 按新 IA 重写（评分卡 + 模块入口区 / 五入口可见 + 百宝箱一行合并卡 / 入口表 id 防漂移 / 无占位卡 + 无设默认 + 每卡可点 / 无引导文案 / 底部导航新口径）——**20 项总数不变**；收尾恢复**不得复活** `defaultTool` 键。
3. **`tools/shot_prototype.js`**（73 → 89 行）：`01-tools`（工具箱页，已失效）换成**今日总览四图**（`ia` 冷启动落地 / `ia-scroll` 下滚 / `ia-entry` 入口区特写 / `home` 工具内页头返回箭头），**条目数守恒 4 → 4**；空态图（`home-empty`）本轮未保留 → 空态视觉覆盖暂缺。
4. **`tools/dod_coverage_check.js`**（647 → 647 行，只换字符串）：`MAP` 的 8 条断言名（DoD 58/66/67/68/70/94/121/122）随第 1 项的标题改名同步 —— 否则「DoD → 断言」对账报「映射的断言不存在」。

**闸门实测**：改前 `selfcheck` ✅ 全绿 / `verify-optimize` 20/20 ✅ / `minicheck` ✅ → 改后 `verify-optimize` **✅ 20/20 全通过**、`dod_coverage_check` ✅ 无阻塞、`selfcheck` ❌ **4 项**、`minicheck` ❌ **2 项** —— 余下**全部是文档侧数字未落**（PRD DoD 60「23 处 `save(DB)`」→ 实测 **21** 处；`docs/requirements/handoff.md` 的「`save(DB)` 调用点数 = 23」→ 21、「§3.1 selfcheck.js 行数 = 9292」→ **9349**），**非闸门逻辑缺陷**（规格↔实现的漂移由规格侧修，闸门只负责把它喊出来）。

---

## CHG-P-006 / 2026-11-03 / 主原型 IA 重构（2026-11-03-7）：今日总览 = 冷启动第一页 · 工具箱页退役 · 五模块入口区（D-186 + D-185 + D-187）

**改动**（`prototype/index.html`，原型版本 **2026-11-03-7**；行数为改后实测，改前行数 3550）

1. **D-186 · IA 重构**：冷启动落点由「工具箱页」改为**今日总览**（`applyLanding()` 恒返回 `overview`），工具箱视图与其渲染分支（`renderTools()` / `TOOL_GROUPS` / `UI.page === "tools"`）**整块删除**；工具首页（保质期管家）页头返回箭头改为「**返回今日总览**」（`aria-label` 同步），原「返回工具箱」文案零残留。
2. **D-186 · 今日总览新增「模块入口」区**：五张入口卡（保质期管家 / 记账 / 待办 / 瘦了么 / 百宝箱），**复用既有工具卡语言**（身份色浅底 + 1px 身份色描边 + 名称 + 描述 + 徽标），**未引入任何新身份色、未改 design-tokens**；入口表 `MODULE_ENTRIES` 写在页面层（L1 注册表零改动）。
3. **D-186 · 百宝箱 = 一行合并入口卡（横条）**：次级底色 + 40px 图标位 + 右侧「目录 →」指引，与四个单一模块卡区分；主原型**无百宝箱目录视图** → 点击如实 toast「百宝箱目录在小程序端打开」，**不画假的目录页**。
4. **D-185 · 移除「倒计时」占位工具**：入口表注册行、`ICON.hourglass`、`toolIcon()` 分支、`TOOL_ACCENT_BG` 映射、`.toolcard[data-accent="countdown"]` 描边规则、「6 张卡 / core.TOOLS 只有 4 个工具」类注释**全部删除**；⚠️ expiry 的「物品倒计时 / 开封后倒计时 / 保质期倒计时」**属保质期功能措辞，一字未动**。
5. **D-187 · 全量移除「设为默认工具」**：工具卡「设为默认 / 当前默认 / 取消默认」chip 与其 CSS（`.tooldf` / `.toolclear`）、`defaultTool` 状态（读盘白名单与损坏重置均不再带出）、`uiDefaultTool` 观察位、`set-default` / `clear-default` 动作处理器**全部删除**；冷启动分流随之取消（恒落今日总览）。
6. **`../prototypes/ux-spec.md`**：**仅在文件头加一段注记** + **§1.1 层级图 L0 一行（:64）行内追加注记**；**其余任何字符未动**（§6.1 UX-A 表、§2.1 / §3.2 / §3.3 / §3.6 / §4.2 等 `tools/minicheck.js` 运行时解析段落逐字未改）——详细改写随 ② 后统一轮。

**原因与来源**：C-006（用户 2026-11-03 三项拍板）→ 台账 **D-185**（去掉倒计时模块）、**D-186**（今日总览设为第一页、退役工具箱页、百宝箱也放到今日总览）、**D-187**（一并移除「设为默认」功能）。

**入口区位置取舍（自判并说明）**：入口区置于**评分卡之下、「快速开始」之上** —— 冷启动第一页按序回答「今天怎么样」（评分卡 = 现状，深底大卡保持视觉主角）→「我能去哪」（入口区 = 出路）；「快速开始」是「动作」，属第三层。放评分卡之上会把评分卡推出首屏、顺序反了。

**影响**：令牌值**零改动**（71 个值不动）；四模块原型（ledger / todo / weight / kit）**零改动**；`prototype/core.js` **零改动**（A2 闸门：两端逐字节相同）→ 「倒计时」注册行与 `defaultTool` 字段的**生产端移除交 ②**（D-185 / D-187）。

**已知遗留（交下一轮 / ②，本轮未擅改）**：① `tools/selfcheck.js` 中与工具箱页 / 默认工具相关的断言（`:2332`、`:3454–3534`、`:3555–3557` 等）与 `tools/shot_prototype.js` 的 `01-tools` 条目**已失效**（`tools/` 本轮按约束零改动）；② `miniprogram/pages/tools` 路由删除与 `app.js` 落点分流**交 ②**（D-186 / D-187）。

**闸门实测（2026-11-03-7 · 同一台机串行跑；改前基线 = `git archive HEAD` 的干净副本）**：`tools/selfcheck.js` 改前 ✅ 全绿 → 改后 ❌ **18 项**（根因 5 类：① `tools/selfcheck.js` 仍按旧 IA 断言（`g.renderTools is not a function` 等 6 处）；② PRD §7.5「根对象恒为 **15** 键」→ 实测 **14** 键（D-187 删 `defaultTool`）→ 分析师改 PRD；③ PRD §14.4「`save(DB)` 共 **23** 处」→ 实测 **21** 处（D-187 删掉 2 处 `save`）→ 分析师改 PRD；④ PRD §14.4「工具箱架构」行与官方口径台账 OF-05 指向失配（D-186 后果）→ 分析师改 PRD；⑤ `docs/requirements/handoff.md`「index.html 行数 = 3550」→ 实测 **3427** → 行数锚同步归主理人）。`tools/minicheck.js` 改前 ✅ → 改后 ❌ **2 项**（① 上条 selfcheck 红；② 同一个行数漂移）；**⚠️ ux-spec 的解析类断言（§6.1 / §2.4 / 85vh）全部通过 → 本轮 ux-spec 注记未破闸门锚**。`tools/verify-optimize.js` 改前 20/20 ✅ → 改后 13/20（7 项均为**已退役的工具箱页**断言 B1/B2/B3/B4/B5/B7）。`tools/dod_coverage_check.js` ✅ 无阻塞问题。`tools/mutation-check.js` **未跑**（按设计「基线自检红 → 变异检查无意义」主动拒绝执行）。

---

## CHG-P-005 / 2026-11-03 / design-tokens §2.5 末注（:262）删除线留档迁移（round-3 观察项 · 主理人代执行）

**改动**：`../prototypes/design-tokens.md` :262 的行内删除线留档段移出当前稿（正文改纯当前句 + 指针到本条），被替换原文一字不改引用如下：

> ~~⏳ 已知未对齐（2026-11-02 实测）：原型 `prototype/index.html:543`（`.fab`）与 `:654`（`.btn-primary`）的 `box-shadow` 仍是 plum 基色 `rgba(77,48,69,.42)` / `rgba(77,48,69,.28)`，与本节「整串、全暖棕」不符（应取 `--shadow-e3` / `--shadow-fab` 整串）；原型实现归原型师，本文只登记。（2026-11-03 D-179② 已拍板随 D-176 轮改暖棕，执行归原型师。）~~

**原因与来源**：project round-3 评审（`../history/reviews/2026-11-03-overall-review-round-3.md` 任务三）——documents.md 不建议当前稿含删除线；同行「已对齐」与「已知未对齐」共存读感矛盾；历史留档职责归本文件（CHG-P-003/D-179② + 台账 D-179② 已有承载，D-175 首条「原文一字不改引用」先例）。**执行归属说明**：纯机械迁移、非视觉判断，主理人代执行（设计师席领域的一行迁移，C-005 记录）。

**影响**：零令牌值改动；行数不变（原位单行替换）。

---

## CHG-P-004 / 2026-11-03 / round-2 注记回扫：未决项 ①–⑤ 收口标注 + §2.5 / §5.5 / §10 状态行按执行后事实更新（PJ-RV-05）

**改动**

1. `../prototypes/design-direction.md` 未决 6 项重写为「①–⑤ 已收口并引 D-ID，仅余 ⑥」：① 模块头部条 → D-175 维持现状（默认导航栏）、B2 未实施 · 留档（H7 / Q-A23 关闭）；③ 收入色 → D-177 已决默认 `#436d54`、终值 ⏳ round-3（设计席建议已正式登记于 ledger design-tokens「五」）；④ 工具名字体 → D-179① + `prototype/index.html:267-269` 已执行（2026-11-03-4 本席实读复核），唯一余项 `app.wxss:99` 交 ②；⑤ 主原型 plum 阴影 → D-179② + `:543` / `:654` 已换（实读复核）；**②（kit 原型 r51 绿系）一并标收口**——此条超出 PJ-RV-05「留 ②⑥ 开放」的字面枚举，但 ② 描述的事实已被 D-176 执行推翻（kit 已补绘、kit round-2 评审可见区目视通过），不标收口等于保留一条已失真的未决项；余 kit 壳取值登记与 R-26 重截两小项如实保留。仅 ⑥（D-022 选择状态待关联）不动。画面规则两处随文一致性微调（:20 D-175 搁置措辞、:19 工具名移出衬线表述）。
2. `../prototypes/design-tokens.md`（**未改任何令牌值**）：`:4` 版本行加「2026-11-03-4 round-2 注记回扫」注；§2.5 末注（:262）⏳ plum 阴影 → ✅ 已对齐（`prototype/index.html:543`（`.fab`）= `var(--shadow-e3)`、`:654`（`.btn-primary`）= `var(--shadow-fab)`，plum 基色 0 残留；旧 ⏳ 文字删除线留档）；§5.5 末注（:929）随轮待办① → 已执行（`:267-269` 现为无衬线 / 18px / `var(--text)`）、② `app.wxss:99` 标「现为唯一开放项」；§10 头部状态行（:1354）→ ✅ D-175 维持现状，§10.3 第 1/2/4 行（:1396 等）与 §10.5 标题（:1456）加「留档 · 未实施 / 搁置 · D-175」，原 ⚠️ 段保留为 2026-11-02 留档注；§6.2 裁决注（:1097）补「设计席建议维持 `#436d54`，已登记于 ledger design-tokens「五」（2026-11-03-4）」。

**原因与来源**：PJ-RV-05（project round-2 评审「新发现」：未决项与状态行未随 D-175 / D-176 / D-179 执行更新）+ 主理人 round-2 注记回扫指令（版本 2026-11-03-4）。四模块同批注记见各自 `../../{kit,ledger,todo,weight}/history/prototype-changes.md`「round-2 注记回扫」条。

**影响**：无令牌值改动（§2 两端 71 令牌对账锚不受影响）；`miniprogram/app.wxss:99` 归 ②；R-26 重截归原型席；kit / ledger handoff view-id 对照归分析师（R-25 / R-27）。

**验证与同步**：`prototype/index.html:267-269` / `:543` / `:654` 本席实读复核（2026-11-03-4）；本文件与 project 两文档回读无 U+FFFD；闸门未跑（主理人统一复跑）。

---

## CHG-P-003 / 2026-11-03 / PRJ-HIST01 附录移归 + design-tokens 权威关系句随 TERM-01 同步

**改动**

1. 本文件末尾新增「附录：关键事实索引（PRJ-HIST01 移归 · 2026-11-03，原文未改）」节：接收自 [`requirements-changes.md`](requirements-changes.md)「四、附录」（原《附录：关键事实索引（供下游核对）》表格，2026-10-29 时点数字，原 #50 剥离物）的全文移归——**原文一字未改**，原位置留指针（D-180 · PRJ-HIST01：原型 / 实现侧时点数字与原型变更史同册）。
2. `../prototypes/design-tokens.md` 文首「权威关系」第二条：原句「PRD §8.1 表头自称『令牌的唯一规格来源』——那是闸门对账语义」随 expiry/prd.md §8.1 改「design-tokens = 设计源 / 本节 = 闸门对账锚」口径（TERM-01 · D-180）同步为「PRD §8.1 文首已明示『design-tokens = 设计源、本节 = 闸门对账锚』」。**§2 令牌值与两端 71 令牌对账锚零改动。**

**原因与来源**：D-180（PRJ-HIST01 移归 + TERM-01 措辞统一，用户 2026-11-03 授权）。

**影响**：requirements-changes「四、附录」变指针；PRD §8.1 新句见 expiry 模块日志（同日条目）。

**验证与同步**：未跑闸门（主理人统一复跑）；改动段回读无 U+FFFD。

---

## CHG-P-002 / 2026-11-03 / D-179① 工具名字体按实现收口 + D-177 §6.2 目标板降级留档

**改动**

1. `design-tokens.md` §5.5「工具名」行：衬线 700 / 17px → **无衬线 700 / 18px（36rpx）/ `--text`**（按实现 `miniprogram/pages/tools/index.wxss:177`：`font-size:36rpx; font-weight:700; color:#29251f`，未声明 `font-family` → 落 `page{}` 全局无衬线栈）；§5.5 末补「已收口（D-179①）」注，含两件随轮待办（仓库根原型 `prototype/index.html:267-269` 工具名仍衬线 17px，由原型师随 D-176 轮改；实现端 `app.wxss:99` 衬线标题选择器组仍含 `.tool-name`，`miniprogram/` 本轮不动、交 ② 处理）。§4.1 层级表 H2 行用途、§4.2 小程序端标题选择器注释、§4.3 衬线范围表同步改——**只动工具名一项，其余排版行不动**。
2. `design-tokens.md` §6.2 节首加「**状态：未采用 · 留档**（D-177，2026-11-03；生产色板权威 → [`../../ledger/prototypes/design-tokens.md`](../../ledger/prototypes/design-tokens.md)「四」）」标注，节末补 D-177 裁决注（收入色默认 `#436d54`、终值 ⏳ 视觉走查轮）。**表格与正文保留不删。**

**原因与来源**：D-179①（2026-11-03 用户明确选择；理由「衬线栈低端机退化」）；D-177（统计色板以生产为准回写）。**§2 核心令牌表未改任何色值**——「两端 71 令牌 equal」对账锚不受影响；身份色 12 冻结未动（D-022）。

**影响**：仓库根原型工具名字体（随 D-176 轮，原型师）；`miniprogram/app.wxss:99`（交 ②）；ledger 原型统计色板（见 ledger 模块「补绘映射」，本文件不重复）。

**验证与同步**
- 已完成：`tools/index.wxss:177` 实读核对（36rpx / 700 / `#29251f` / 无 font-family）；§2 令牌值零改动自查（§2.1 / §2.2 代码块未动）。
- 未完成：**视觉未渲染、未目视（NOT-VERIFIED）**；两件随轮待办未执行（归属见上）。

---

## CHG-P-001 / 2026-11-02 / 项目视觉系统文档迁移（T03 / T20 · 迁移方案 #47–#49）

**改动**

1. `docs/design/03-体验规范.md` → `docs/requirements/project/prototypes/ux-spec.md`（`mv`，源为未跟踪文件）。新增文首「当前状态 / 闸门解析警告」；23 处精确替换（r35 施工口吻 → 当前落地状态；路径改新位置；§6.3 编号说明；UX-A-24 / 25 落地判绿）。**被 minicheck 运行时逐字解析的段落（`data-mode` 规则句、`85vh`、UX-A-22 空态主图形的 3 个码位区间、E-07 首次出现后的「理由」表行）一字未动**，替换前后由 `/tmp/batchC-designer/scripts/ux_anchor_check.js` 比对一致。
2. 设计系统-暖纸调性（S）+ 视觉定稿规范（V）合并为 `prototypes/design-tokens.md`：节号沿用 S；V 的身份色规范并为 §10；V 的令牌构成、语义、尺度常量、实现约束、7 日条三重线索分别并入 §2 / §5.4；「2.1 原型端」「2.2 小程序端」两段令牌代码块与 S 逐字一致（71 + 71 个，与 `prototype/index.html :root{}`、`miniprogram/app.wxss page{}` 逐名逐值 0 差异）。**未改任何令牌值。**
3. 新建 `prototypes/design-direction.md`（S §0–§1 的当前结论 + 方向判断；选择状态写「授权决定（待关联）」，视觉验证 NOT-VERIFIED）。
4. S、V 原文件 `mv` 为两份快照（各加 1 行横幅）；空目录 `docs/design/`、`docs/requirements/optimize/` 已删除。

**原因与来源**：迁移方案 T03（体验规范进模块 prototypes）、T20（设计系统两份合一、权威关系收敛为「design-tokens = 设计源 / PRD §8.1·§8.2 = 闸门对账锚」）、T21（剥离不丢、原文进 history）。内容依据 D-022 / D-048 / D-050 / D-051 / D-056 / D-061 / D-062 / D-064 / D-066 / D-070。

**影响**：ux-spec / design-tokens / design-direction 三份当前稿；被它们替换的旧路径引用见 §迁移后待同步。F-01（`../requirements/F-01-原型优化-暖纸调性与今日总览.md`）、`../platform-risks.md` 引用的节号经核仍有效。

**验证与同步**
- 已完成：令牌逐名逐值对账（`tok_check.js`，2.1 / 2.2 vs 原文 / `:root` / `page{}` 全 0 差异）；ux-spec 解析锚点比对（一致）；归档复算器的切分标题「### 2.1 原型端」「### 2.2 小程序端」在 design-tokens 中各只出现一次；快照 `tail -n +2` 与原文件逐字节一致；四份文件 U+FFFD 计数 0。
- **未完成**：selfcheck / minicheck 未运行（其读取路径仍指向旧位置，待批 E 改读路径后再跑）；mutation-check 按约定不运行；**视觉未渲染、未目视（NOT-VERIFIED）**。
- 迁移后待同步（不归本席，交批 E / 分析师）：`tools/minicheck.js` 读 ux-spec / 设计系统的 4 处路径及 :8141 / :9042 / :9773 / :10156 / :10324 / :10365 注释；`tools/make_tool_icons.js:8` / `:76`、`tools/recolor_icon.js:13`（「视觉定稿 §2.3」→ design-tokens §10.3）；`tokenize.py:140`（V §1.6 → 快照）；`verify-optimize.js:10`（→ F-01）；`docs/requirements/expiry/prd.md:3210` 仍链 `docs/design/03-体验规范.md`；kit / todo / weight / ledger 设计文档中的「设计系统」旧路径。

---

### 去向表（源段落 → 当前位置）

| 源 | 段落 | 去向 |
|---|---|---|
| S | §0 文档定位 / §0.1 依据 / §0.2 版本说明 | 当前结论 → design-direction.md 文首；原文 → S 快照；版本修正记录摘录见本文 §C |
| S | §1.1 五套候选系统比较、§1.2 采用方向、§1.3 差距清单 | 采用结论 → design-direction.md「项目判断」；候选比较与差距清单原文 → S 快照 |
| S | §2.1 / §2.2 令牌代码块 | design-tokens §2.1 / §2.2（逐字） |
| S | §2.3 换值对照表（旧值 → 新值） | 不再是当前规则 → S 快照；design-tokens §2.3 改为由 V §1.2 生成的语义表（不带值） |
| S | §2.4–§2.6 | design-tokens §2.4–§2.6 |
| S | §3.1 / §3.2 | design-tokens §3.1 / §3.2 |
| S | §3.3 / §3.3.1 与摘要 D-1 的比对、历轮修正 | 摘录见本文 §C；全文 → S 快照；design-tokens §3.3 改为通用口径 |
| S | §3.4 交叉矩阵第一版表（S511–S524、S538–S546） | S 快照；当前矩阵 = design-tokens §3.5（S527–S537 + S548–S552） |
| S | §3.6 sand 方案候选（S557–S567） | S 快照；当前裁决（D-056 方案 A）= design-tokens §3.6 |
| S | §4 | design-tokens §4（原文） |
| S | §5 | design-tokens §5（有修正，见下「矛盾与取舍」③⑤） |
| S | §6（含 §6.2 S1072–S1083、S1128–S1130 的求解过程记录） | 当前色板 → design-tokens §6；求解过程 → S 快照 |
| S | §7 | design-tokens §7（V5 修正，见④） |
| S | §8 下游必须同步修改的清单 | 本文 §D（全文） |
| S | §9 #7–#9 / #15 / #20 / #21 / #23 / #24 / #27（施工期一次性项）及 #12 原文 | 本文 §F；其余为不变量 → design-tokens §9 |
| S | 附录 A | design-tokens 附录 A |
| S | 附录 B 与摘要 D-1 的差异清单 | 本文 §E（全文） |
| V | §0、§1.4、§1.6 / §1.6.0 / §1.6.2、§3.2 / §3.4–§3.8、§4、§5.1–§5.5、§6.1、§6.3、§7、§8 | V 快照（施工清单 / 拟写入 PRD 的表 / 页面要点 / 已被 S 取代的字阶）；修订链摘录见本文 §B |
| V | §1.1 构成、§1.2 语义列、§1.3 用途、§1.6.1、§1.7、§1.8、§6.2、§7.3 | design-tokens §2 / §2.3 / §2.4 / §2.7 / §2.8 |
| V | §2 身份色规范 | design-tokens §10.2–§10.7 |
| V | §3.1 / §3.3 | design-tokens §3 / §3.7（数值复算后改写，见②） |
| V | §5.4.1 / §5.4.2 | design-tokens §10.8 / §5.4 |
| U（体验规范） | 23 段 r35 施工口吻、旧路径、待同步提示 | ux-spec 就地改写；原文见本文 §A |

### 矛盾与取舍（S / V / 实现三方不一致时本次的处理）

> 以下取舍均为迁移中的**文档整理决定**（不改任何令牌值或代码），新决定已登记到 `docs/requirements/history/conversations/2026-11-01-doc-migration.md` 本席段「待追加台账条目」，待批 A 后续并入决定台账。

1. **`--text-disabled` 对比度**：V §3.2 的 12 底值有误（如 surface 上写 4.57）；复算 5.83，与 S §3.1 一致 → 采用 S §3.1 数值。
2. **TabBar 合成对比度**：V §3.3 写 3.30 / 3.23；复算 `#8f8a82` 3.38、`#8d867e` 3.17 → design-tokens §3.7 用复算值并附公式（附录 A）。
3. **物品列表卡圆角**：S §5.6 写 20px；PRD §8.2 与两端实现均为 22px → 采用 22px。
4. **阴影基色**：S §7 V5 允许 plum 基色 `(77,48,69)` 阴影；与「阴影全暖棕」（S §2.5、§9 #24）冲突 → V5 改为仅暖棕。原型 `.fab` / `.btn-primary`（`prototype/index.html:543`、`:654`）现仍为 plum 阴影，登记为 design-direction 未决项 5。
5. **工具卡规格**：V §2.6 / §5.4 写卡 22px、名 18px；S §5.5 写卡 20px、名衬线 17px，原型 `prototype/index.html:267-269` 与 S 一致 → 采用 S §5.5。小程序 `miniprogram/pages/tools/index.wxss:177` 为 36rpx 且未声明衬线栈，标 ⏳（design-direction 未决项 4）。
6. **占位工具（倒计时）图标描边**：V §5.4.1（V1024）写 `#7d756b`；实现 `miniprogram/pages/tools/index.wxss:164` 为 `#6a635b`（`--text-disabled`；同文件 :160 注释记 `#7d756b` 不在令牌表、A7 判红、2026-10-29 已改）→ 以实现值为准（design-tokens §10.8）。
7. **字阶**：V §6.1 字阶表与 S §4.1 不一致 → 采用 S §4.1（V §6.1 只留快照）。
8. **`--r-chip`**：V §1.8 的值与 S §2.1 / §2.2 不一致 → 以令牌代码块（= 两端实现）为准。
9. **`--text-2` 对比度**：V 写 10.28，与 S §3.1 不同 → 语义表不带数值，数值只在 §3.1 一处。
10. **`--shadow-none`**：V 列出，但不在 71 令牌内 → 不并入。
11. **图表文字色**：V 称 `--chart-art` 与 `--chart-text` 同值，已过时（r70 后 `--chart-text` = `#FFFFFF`）→ 不并入。
12. **S 内悬空引用**：S 指向「§5.9」（不存在）→ 改指 design-tokens §10.4。
13. **ux-spec 编号**：S2 行的 L65 编号与 §6.3 的 L3 编号说明有误 → 已在 ux-spec 就地更正（本文 §A 的 H / I 段）。
14. **S §9 #12**：写「小程序端 tabular-nums 当前 0 处」，现实测 4 个文件已有 → design-tokens §9 #12 改为不变量写法，原文见本文 §F。
15. **PRD §8.1「唯一规格来源」措辞**：与 T20 权威模型（design-tokens 为设计源）字面冲突 → design-tokens 文首解释为闸门对账语义，PRD 原文未改（PRD 归分析师）。
16. **ux-spec §6.3 的 L3 真机项**：L3-23~30 中只有 L3-28 进入 `docs/L3真机验收清单.md`（#16 / L65-1~3），其余 7 项未收录 → ux-spec 如实写明，未补进清单（清单不归本席）。
17. **收入色板**：ledger 生产色板与 S §6 色板三套并存、无裁决 → design-tokens §6.2 标 ⏳，随 ledger F05-Q2 收敛。
18. 另核实（无矛盾）：`core.js` 两端 SHA1 仍为 `8a03bf81…`；miniprogram 未见 `navigationStyle:"custom"`（模块头部条未落地，D-070 ⏳）。

---

## 剥离原文（CHG-P-001 附件）

> 以下各节为**原文逐字摘录**（由脚本从迁移前文件按行号切出，非手抄），用 `~~~markdown` 围栏包住以免其中的标题干扰本文结构。原文中的路径、行号、「待办」均为原时点语义，不是当前规则。

### A. ux-spec 剥离记录（原 `docs/design/03-体验规范.md`，原文逐段）

> 行号 = 原文件（2026-10-29 版，sha256 `8557914b…`）行号。每段先列原文，再列当前稿替换为的文字。ux-spec 没有另存全文快照，**本节即被替换原文的唯一留档**（另有迁移前备份 `.zcode/doc-migration/backup-2026-11-01/worktree/docs/design/03-体验规范.md`，不入库）。

#### A-01 · A §3.5.1 r35 落地补充

原文：

<!-- ux-spec 原文 A-01 -->
~~~markdown
> **⚠️ r35 落地补充（判据口径的收窄 —— 读这一条再改代码）**：
>
> R-0 的**字面表述**（「所有可点类的尺寸属性一律 px」）在落地时**过宽**：
> - 它把**布局尺寸**也一起禁掉了（`.rec{width:260rpx}` 推荐卡宽、`.area{height:320rpx}` 多行输入框、`.num-in{width:160rpx}`）。
> - 这些在 320pt 窄屏上仍有 **110pt / 136pt / 68pt** → **根本不是热区缺陷**；
>   折成 px 反而让它们**在宽屏上不再等比缩放**（视觉回归）。
>
> → **落地口径（第四闸 UX-A-05 / UX-A-06 已按此实现）**：
> **只有「在 320pt 最窄屏上会跌破 44pt」的 rpx 尺寸，才是热区缺陷，才必须 px 化。**
>
> | 类别 | 320pt 屏上的实际 pt | 处理 |
> | --- | --- | --- |
> | 热区尺寸（`.btn-primary` 112rpx、`.chip` 88rpx、`.iconbtn` 88rpx …） | 37.5 ~ 47.8pt | **折半改 px**（88rpx→44px / 112rpx→56px / 100rpx→50px / 116rpx→58px）；折半后仍 <44px 的（72rpx）**抬到 44px** |
> | 布局尺寸（`.rec` 260rpx、`.area` 320rpx、`.num-in` 160rpx …） | 68 ~ 136pt | **保留 rpx**（视觉尺寸随屏宽等比缩放才对） |
>
> → **换算基准**：`750rpx = 375px`（设计稿基准屏）→ `1px = 2rpx`。
> → **与原型侧逐值吻合**：原型本来就是 px（`.chip{min-height:44px}` / `.btn-primary{56px}` / `.fab{58px}` / 危险按钮 `50px`）→ 折半后**两端一致**，不产生跨端视觉漂移。
> → **`line-height` 必须同步**：同块内 `line-height` 的 rpx 值 == 被改的 `height` 值 → 一并改，否则按钮文字垂直偏移。
> → **落地脚本**：`tools/fix_hotzone_units.js`（`--dry` 干跑；口径与第四闸一致）。
> → **实测结果**：**146 处**热区尺寸声明改 px，覆盖 **31 个** wxss 文件；`.cselect` / `.chip` 两处因声明前有注释而漏改 → 已手工补齐。
~~~

当前稿：

<!-- ux-spec 现文 A-01 -->
~~~markdown
> **R-0 的落地判据口径（收窄版 · 第四闸 UX-A-05 / UX-A-06 按此实现）**：
> **只有「在 320pt 最窄屏上会跌破 44pt」的 rpx 尺寸，才是热区缺陷，才必须 px 化**；布局尺寸不受 R-0 约束。
>
> | 类别 | 320pt 屏上的实际 pt | 处理 |
> | --- | --- | --- |
> | 热区尺寸（`.btn-primary` 112rpx、`.chip` 88rpx、`.iconbtn` 88rpx …） | 37.5 ~ 47.8pt | **折半改 px**（88rpx→44px / 112rpx→56px / 100rpx→50px / 116rpx→58px）；折半后仍 <44px 的（72rpx）**抬到 44px** |
> | 布局尺寸（`.rec` 260rpx、`.area` 320rpx、`.num-in` 160rpx …） | 68 ~ 136pt | **保留 rpx**（视觉尺寸随屏宽等比缩放才对；折成 px 会让它们在宽屏上不再等比缩放） |
>
> → **换算基准**：`750rpx = 375px`（设计稿基准屏）→ `1px = 2rpx`。
> → **与原型侧逐值吻合**：原型本来就是 px（`.chip{min-height:44px}` / `.btn-primary{56px}` / `.fab{58px}` / 危险按钮 `50px`）→ 两端一致，不产生跨端视觉漂移。
> → **`line-height` 必须同步**：同块内 `line-height` 的 rpx 值 == 被改的 `height` 值 → 一并改，否则按钮文字垂直偏移。
> → **落地脚本**：`tools/fix_hotzone_units.js`（`--dry` 干跑；口径与第四闸一致）。
~~~

#### A-02 · B §3.5.1 规格同步待办

原文：

<!-- ux-spec 原文 A-02 -->
~~~markdown
> ⚠️ **规格同步**：PRD §14.5 的「44×44（88rpx）」表述**必须改为**「44×44（用 `px`；在 320pt 窄屏上实测不低于 44pt）」。
> ⚠️ **原型侧**：H5 原型本来就是 px → **只有小程序端需要改**，两端仍然一致。
~~~

当前稿：

<!-- ux-spec 现文 A-02 -->
~~~markdown
> ✅ **PRD 侧口径**：热区「44×44」用 `px`，在 320pt 窄屏上实测不低于 44pt（PRD 已按此改写，见其「原表述写『88rpx』」一段）。
> ⚠️ **原型侧**：H5 原型本来就是 px → 只有小程序端受 R-0 约束，两端一致。
~~~

#### A-03 · C1 §4.2.1

原文：

<!-- ux-spec 原文 A-03 -->
~~~markdown
✅ **已合规**（`.fab` / `.fab-up` / `.undo-bar` · r35 落地）
~~~

当前稿：

<!-- ux-spec 现文 A-03 -->
~~~markdown
✅ **已合规**（`.fab` / `.fab-up` / `.undo-bar`）
~~~

#### A-04 · C2 §4.2.1

原文：

<!-- ux-spec 原文 A-04 -->
~~~markdown
（6 个浮层全部 `max-height:78vh` · r35 落地）
~~~

当前稿：

<!-- ux-spec 现文 A-04 -->
~~~markdown
（6 个浮层全部 `max-height:78vh`）
~~~

#### A-05 · D1 §4.2.2 标题

原文：

<!-- ux-spec 原文 A-05 -->
~~~markdown
#### 4.2.2 逐条落地（**6 个浮层同一条规则** · r35 已全部落地）
~~~

当前稿：

<!-- ux-spec 现文 A-05 -->
~~~markdown
#### 4.2.2 逐条落地（**6 个浮层同一条规则**）
~~~

#### A-06 · D2 §4.2.2 模板注释

原文：

<!-- ux-spec 原文 A-06 -->
~~~markdown
/* ← r35 追加：flex 三段式 */
~~~

当前稿：

<!-- ux-spec 现文 A-06 -->
~~~markdown
/* ← flex 三段式 */
~~~

#### A-07 · D3 §4.2.2 表头

原文：

<!-- ux-spec 原文 A-07 -->
~~~markdown
| # | 文件 | 选择器 | r35 落地结果 |
~~~

当前稿：

<!-- ux-spec 现文 A-07 -->
~~~markdown
| # | 文件 | 选择器 | 落地状态 |
~~~

#### A-08 · D4 SA-08

原文：

<!-- ux-spec 原文 A-08 -->
~~~markdown
✅ **r37 主理人落地**：`position:absolute` → `fixed`；`86vh` → `78vh`；删 `.sheet.voice{ overflow-y:auto; }`；flex 三段式 + `.sheet-body`
~~~

当前稿：

<!-- ux-spec 现文 A-08 -->
~~~markdown
✅ `position:fixed` + `max-height:78vh` + flex 三段式 + `.sheet-body`；不含 `.sheet.voice{ overflow-y:auto; }`
~~~

#### A-09 · D5 §4.2.2 注记（r35/r37 补记）

原文：

<!-- ux-spec 原文 A-09 -->
~~~markdown
> ✅ **`max-height` 已统一为 `78vh`**（r35）：6 个浮层（5 个 + `add/index`）全部一致。
> ✅ **`z-index` 已统一为 `31`**；`add/index` 的 `.sheet` 从 `position:absolute` 改为 `position:fixed`（否则在 `position:fixed` 的 `.mask` 里定位会错）。
> ⚠️ **r35 追加：浮层必须做 flex 三段式**（`display:flex;flex-direction:column` + 内容区 `flex:1;min-height:0;min-width:0` + 底部按钮 `flex:0 0 auto`）
> → 否则内容一多就把底部按钮顶出屏幕（§4.3「底部按钮必须始终可见」）。
> ⚠️ **`.fab-up` 这类「覆盖型修饰类」也要自己叠加 `env()`** —— 覆写 `bottom` 的类不会继承被覆写类的 `bottom` 值。
>
> ⚠️ **r37 补记（SA-08 的连带坑）**：`add/index` 的 `.sheet` **一个类名对应 6 个浮层实例**
> → 「改了一个浮层」≠「这页改完了」→ 必须按**实例数**核对，不能按**选择器数**核对。
> 主理人实测：该页 WXML 里 `.sheet` 共出现 **6 次**（`cal` ×1 / `voice` ×5），
> 其中**语音结果**与**图片识别结果**两个浮层内容最长（原文 + 6 行核对清单 + 2 个按钮）→ **每个都要包 `.sheet-body`**。
~~~

当前稿：

<!-- ux-spec 现文 A-09 -->
~~~markdown
> ✅ **`max-height` 统一为 `78vh`**：6 个浮层（5 个 + `add/index`）全部一致。
> ✅ **`z-index` 统一为 `31`**；`add/index` 的 `.sheet` 必须是 `position:fixed`（`position:absolute` 在 `position:fixed` 的 `.mask` 里定位会错）。
> ⚠️ **浮层必须做 flex 三段式**（`display:flex;flex-direction:column` + 内容区 `flex:1;min-height:0;min-width:0` + 底部按钮 `flex:0 0 auto`）
> → 否则内容一多就把底部按钮顶出屏幕（§4.3「底部按钮必须始终可见」）。
> ⚠️ **`.fab-up` 这类「覆盖型修饰类」也要自己叠加 `env()`** —— 覆写 `bottom` 的类不会继承被覆写类的 `bottom` 值。
>
> ⚠️ **按实例数核对，不按选择器数**：`add/index` 的 `.sheet` **一个类名对应 6 个浮层实例**（WXML 里 `cal` ×1 / `voice` ×5）
> → 「改了一个浮层」≠「这页改完了」；其中**语音结果**与**图片识别结果**两个浮层内容最长（原文 + 6 行核对清单 + 2 个按钮）→ **每个都要包 `.sheet-body`**。
~~~

#### A-10 · E §4.3 r35 落地结果与残留

原文：

<!-- ux-spec 原文 A-10 -->
~~~markdown
##### ✅ r35 落地结果（6 个浮层全部完成）

| 项 | 落地情况 |
| --- | --- |
| **`max-height:78vh`** | ✅ 6/6（`.td-sheet` / `.cap-sheet` / `.sheet`×2 / `.voice-sheet` / `add/index` 的 `.sheet`） |
| **`padding-bottom` 叠加 `env()`** | ✅ 6/6 |
| **flex 三段式** | ✅ 6/6（浮层 `display:flex;flex-direction:column` + 内容区 `flex:1;min-height:0;min-width:0;overflow:hidden` + 底部按钮 `flex:0 0 auto`） |
| **WXML 包内容层** | ✅ 6/6（新增 `.td-sheet-body` / `.cap-sheet-body` / `.sheet-body`×2 / `.voice-sheet-body` / `add/index` 的内容层） |
| **禁 `overflow:auto`** | ✅ 全工程 0 处（`add/index` 的 `.sheet.voice{overflow-y:auto}` 已删） |

> ⚠️ **r35 残留项（未闭环）**：浮层内容在 iPhone SE（568pt）上若**仍然过长**（超过 ≈8 行核对清单），
> `overflow:hidden` 只会**裁切**内容 → 用户看不到下半部分 → §4.3 方案③「分页 / 折叠」尚未落地。
> → 已登记进 **L3 真机验收清单**（长浮层可达性），需在真机上按「6~8 行清单」逐页核对。
> → **不要**用「加 `overflow-y:auto`」来掩盖这个问题（那正是 PRD §14.4 禁止的）。
~~~

当前稿：

<!-- ux-spec 现文 A-10 -->
~~~markdown
##### 落地状态与已知未闭环

> 6 个底部浮层的 `max-height:78vh`、`env()` 安全区、flex 三段式、内容层包裹与「禁 `overflow:auto`」均已落地（逐项落地明细见 [`../history/prototype-changes.md`](../history/prototype-changes.md)「ux-spec 剥离记录」）；闸门侧由 §6.1 的 UX-A-19 / UX-A-24 / UX-A-25 守着。
>
> ⚠️ **已知未闭环**：浮层内容在 iPhone SE（568pt）上若**仍然过长**（超过 ≈8 行核对清单），`overflow:hidden` 只会**裁切**内容 → 用户看不到下半部分 → 本节方案③「分页 / 折叠」**尚未落地**。
> → 真机验收项：[`docs/testing/L3真机验收清单.md`](../../../testing/L3真机验收清单.md) 基线表 #16 与 §20 的 **L65-1 ~ L65-3**（长浮层可达性 + 安全区）。
> → **不要**用「加 `overflow-y:auto`」来掩盖这个问题（那正是 PRD §14.4 禁止的）。
~~~

#### A-11 · F1 UX-A-24 结果列

原文：

<!-- ux-spec 原文 A-11 -->
~~~markdown
✅ **r38 已落地并判绿**（主理人直接落地）：6 个底部浮层
~~~

当前稿：

<!-- ux-spec 现文 A-11 -->
~~~markdown
🟢 **现状判绿**：6 个底部浮层
~~~

#### A-12 · F2 UX-A-25 结果列

原文：

<!-- ux-spec 原文 A-12 -->
~~~markdown
✅ **r38 已落地并判绿**（主理人直接落地）：全工程 **37 个 WXSS、0 处**
~~~

当前稿：

<!-- ux-spec 现文 A-12 -->
~~~markdown
🟢 **现状判绿**：全工程 **37 个 WXSS、0 处**
~~~

#### A-13 · H S2 行落地状态与编号

原文：

<!-- ux-spec 原文 A-13 -->
~~~markdown
<br>✅ **r35 代码已落地**：SA-01~SA-07（7 项 / 6 个文件）全绿；SA-08（`add/index`）在 visual-lead 手里<br>⏳ **断言未落地**：UX-A-19 / A-24 / A-25 三条断言**规格已给** ux-auditor → 落地后这 3 条应直接判绿<br>⚠️ **残留**：§4.3 方案③「分页 / 折叠」未落地 → 浮层内容过长仍会被裁切 → 已登记进 L3 清单 **L65-1 ~ L65-3**
~~~

当前稿：

<!-- ux-spec 现文 A-13 -->
~~~markdown
<br>⚠️ **已知残留**：§4.3 方案③「分页 / 折叠」未落地 → 浮层内容过长仍会被裁切 → 真机项 = L3 清单基线表 #16 与 §20 的 **L65-1 ~ L65-3**（即 §6.3 L3-28 在 L3 清单中的实际编号）
~~~

#### A-14 · I1 §6.3 标题路径

原文：

<!-- ux-spec 原文 A-14 -->
~~~markdown
### 6.3 需要补进 `docs/L3真机验收清单.md` 的项（**静态不可验**）
~~~

当前稿：

<!-- ux-spec 现文 A-14 -->
~~~markdown
### 6.3 需要补进 L3 真机验收清单（`docs/testing/L3真机验收清单.md`）的项（**静态不可验**）
~~~

#### A-15 · I2 §6.3 编号对照

原文：

<!-- ux-spec 原文 A-15 -->
~~~markdown
> **新增编号 L3-23 ~ L3-30**（接在体检报告建议的 L3-16~L3-22 之后）。
~~~

当前稿：

<!-- ux-spec 现文 A-15 -->
~~~markdown
> **新增编号 L3-23 ~ L3-30**（接在体检报告建议的 L3-16~L3-22 之后）。
>
> ⚠️ **编号对照（2026-11-02 核对 L3 清单现稿）**：L3-23 ~ L3-30 是本规范提出时的**建议编号**，L3 清单未采用这套编号。其中 L3-28（长浮层可达性）已收录为 L3 清单基线表 **#16** 与 **§20 的 L65-1 ~ L65-3**（另含安全区两项）；其余 7 项（L3-23 ~ L3-27、L3-29、L3-30）在 L3 清单中**未见收录**（关键词「彩色 / 读屏 / VoiceOver / 无障碍访问模式 / 聚焦隔离 / 身份色」均 0 命中）——是否补录由 L3 清单责任方定，本规范不代改。
~~~

#### A-16 · I3 L3-29 路径

原文：

<!-- ux-spec 原文 A-16 -->
~~~markdown
登记进 `docs/现状梳理.md` §3.4） | §3.7.3 |
~~~

当前稿：

<!-- ux-spec 现文 A-16 -->
~~~markdown
登记进 `docs/requirements/handoff.md`〔原 `docs/现状梳理.md`〕§3.4） | §3.7.3 |
~~~

#### A-17 · J1 B-01 路径

原文：

<!-- ux-spec 原文 A-17 -->
~~~markdown
（`docs/现状梳理.md` §3.4 第 1 条，第四闸钉住）
~~~

当前稿：

<!-- ux-spec 现文 A-17 -->
~~~markdown
（`docs/requirements/handoff.md`〔原 `docs/现状梳理.md`〕§3.4 第 1 条，第四闸钉住）
~~~

#### A-18 · J2 §3.4.6 PRD 路径

原文：

<!-- ux-spec 原文 A-18 -->
~~~markdown
**必须同步**：`docs/PRD.md` §8.1 令牌表
~~~

当前稿：

<!-- ux-spec 现文 A-18 -->
~~~markdown
**必须同步**：PRD §8.1 令牌表（与 [`design-tokens.md`](../prototypes/design-tokens.md) §2 同步）
~~~

#### A-19 · J3 §5 身份色指针

原文：

<!-- ux-spec 原文 A-19 -->
~~~markdown
> **色值不在本文件**：6 个身份色的具体值与令牌名见 `03-视觉定稿规范.md`。
~~~

当前稿：

<!-- ux-spec 现文 A-19 -->
~~~markdown
> **色值不在本文件**：身份色的具体值与令牌名见 [`design-tokens.md`](../prototypes/design-tokens.md) §10（身份色规范）。
~~~

#### A-20 · J4 §8.3 关系表路径

原文：

<!-- ux-spec 原文 A-20 -->
~~~markdown
| `docs/PRD.md` | **唯一事实源**。本规范与 PRD 冲突 → 以 PRD 为准，并**同步修 PRD**（本轮需改规格的点：§14.5 热区单位、§8.1 令牌表新增行、DoD 59 受管矩阵扩充底色） |
| `docs/design/02-体验体检报告.md` | 本规范的**来源**（问题清单与论证）；本文件是它的**施工化转化** → **不重复论证** |
| `docs/design/03-视觉定稿规范.md` | **视觉侧**（令牌值 / 色值表 / 字阶 / 间距 / 圆角 / 阴影 / 组件视觉）→ 本文件凡涉及颜色只写**语义**（「用哪个令牌」），具体值以视觉定稿为准 |
| `docs/design/00-施工地图.md` | 令牌化（B1）的执行地图 → 本规范 S0 步引用 |
| `docs/L3真机验收清单.md` | §6.3 的 8 条需补进该文件 |
| `docs/现状梳理.md` | §3.7.3 与 §2.4 A-07 的「已知限制 / 有意分歧」需登记进 §3.4 |
~~~

当前稿：

<!-- ux-spec 现文 A-20 -->
~~~markdown
| `docs/requirements/expiry/prd.md`（原 `docs/PRD.md`） | **唯一事实源**。本规范与 PRD 冲突 → 以 PRD 为准，并**同步修 PRD**（本规范涉及的 PRD 落点：§14.5 热区单位、§8.1 令牌表、DoD 59 受管矩阵） |
| [`../history/reviews/2026-10-28-体验体检报告.md`](../history/reviews/2026-10-28-体验体检报告.md)（原 `docs/design/02-体验体检报告.md`） | 本规范的**来源**（问题清单与论证）；本文件是它的**施工化转化** → **不重复论证** |
| [`design-tokens.md`](../prototypes/design-tokens.md)（合并自原 `docs/design/03-视觉定稿规范.md` 与 `docs/requirements/optimize/设计系统-暖纸调性.md`） | **视觉侧**（令牌值 / 色值表 / 字阶 / 间距 / 圆角 / 阴影 / 组件视觉）→ 本文件凡涉及颜色只写**语义**（「用哪个令牌」），具体值以 design-tokens 为准 |
| [`../history/snapshots/2026-10-29-施工地图.md`](../history/snapshots/2026-10-29-施工地图.md)（原 `docs/design/00-施工地图.md`，历史快照） | 令牌化（B1）的执行地图 → 本规范 S0 步引用 |
| `docs/testing/L3真机验收清单.md`（原 `docs/L3真机验收清单.md`） | §6.3 的 8 条建议项需补进该文件（实际收录情况见 §6.3「编号对照」） |
| `docs/requirements/handoff.md`（原 `docs/现状梳理.md`） | §3.7.3 与 §2.4 A-07 的「已知限制 / 有意分歧」需登记进 §3.4 |
~~~

#### A-21 · J5 §8.4 视觉归属

原文：

<!-- ux-spec 原文 A-21 -->
~~~markdown
| 令牌值、色值表、字阶、间距、圆角、阴影、组件视觉 | `03-视觉定稿规范.md`（visual-lead） |
~~~

当前稿：

<!-- ux-spec 现文 A-21 -->
~~~markdown
| 令牌值、色值表、字阶、间距、圆角、阴影、组件视觉 | [`design-tokens.md`](../prototypes/design-tokens.md) |
~~~

#### A-22 · J6 §8.4 B1 归属

原文：

<!-- ux-spec 原文 A-22 -->
~~~markdown
| 令牌化（B1）的执行脚本与映射表 | `docs/design/00-施工地图.md` + `tools/tokenize.py` |
~~~

当前稿：

<!-- ux-spec 现文 A-22 -->
~~~markdown
| 令牌化（B1）的执行脚本与映射表 | `../history/snapshots/2026-10-29-施工地图.md`（历史快照）+ `tools/tokenize.py` |
~~~

#### A-23 · J7 §9 交付物与编写期只读声明

原文：

<!-- ux-spec 原文 A-23 -->
~~~markdown
| **交付物** | `docs/design/03-体验规范.md`（本文件，唯一） |
| **未修改的文件** | `miniprogram/**`、`prototype/**`、`docs/PRD.md`、`tools/**` —— **全程只读** |
~~~

当前稿：

<!-- ux-spec 现文 A-23 -->
~~~markdown
| **交付物** | `docs/requirements/project/prototypes/ux-spec.md`（本文件，唯一；原 `docs/design/03-体验规范.md`） |
~~~

### B. 视觉定稿规范的修订链（r32 / r37 / r65 / r66 标注行，原文摘录）

> 自动摘录原文件中含 `r32` / `r37` / `r65` / `r66` 的行（相邻 ≤2 行合并为一段），行号 = 原文件行号；上下文全文见 [`snapshots/2026-10-29-视觉定稿规范-合并前原文.md`](snapshots/2026-10-29-视觉定稿规范-合并前原文.md)（快照第 1 行为归档横幅，正文行号 = 本节行号 + 1）。

**V13–V13**

<!-- 视觉定稿 V13-V13 -->
~~~markdown
1. 🔴 **主色系与状态色已整体换调（r65 · 暖纸调性）** —— 原裁决「一个都不动」**已被实测推翻**：
~~~

**V21–V23**

<!-- 视觉定稿 V21-V23 -->
~~~markdown
   依据：PRD §8.1（令牌唯一规格来源）· §16.2 #13（已决 · r65 修订）· DoD 71（断言已重锚新值）。
2. **令牌表从 27 个扩到 71 个**，全部落在 `app.wxss` 的 `page{}`；866 处硬编码色值按 §1.5 的 55 个唯一值逐个归位，**0 个裸值遗留**（⚠️ **r32 实测**：B1 落地后 A7 守卫仍判红 **49 处** → 全部属「§1.6 归属表里列了但本批次未替换」的旧值，按 §4.2 批次边界由 B2/B3 消账）。
   🔴 **r65 修正**：换色后是 **71 个**（唯一新增 = `--danger-deep #8f3d33`），不是 70 —— 见 §1.1 的构成表。
~~~

**V30–V30**

<!-- 视觉定稿 V30-V30 -->
~~~markdown
| **账① 令牌化** | 866 处硬编码色值 → `var(--x)` | 37 个 WXSS + 原型 1 个 CSS | minicheck L639 令牌数断言 `27 → 写死` → **改成两端动态对账**（⚠️ **r32 已改**：不再写死个数） |
~~~

**V51–V51**

<!-- 视觉定稿 V51-V51 -->
~~~markdown
| **B1.5** | 扩 §8.1 令牌表 + 同步 `app.wxss` 的 `page{}` + 改 minicheck 令牌数断言 | PRD §8.1 = **35 行聚合表**（覆盖 71 个令牌）；`page{}` = **71 个**（🔴 r65 实测） | 无 |
~~~

**V68–V69**

<!-- 视觉定稿 V68-V69 -->
~~~markdown
> 🔴 **r65 实测修正**：本表原写「PRD §8.1 表行数 = **80**（= 71 + 9 尺度常量）」——
> 那是 **r32 时期「一行一个令牌」的旧结构**留下的估算值。
~~~

**V76–V76**

<!-- 视觉定稿 V76-V76 -->
~~~markdown
**71 个的构成**（⚠️ **r32 实测修正**：本节原写「64 个 = 52 颜色 + 6 圆角 + 5 阴影 + 1 渐变」，
~~~

**V80–V80**

<!-- 视觉定稿 V80-V80 -->
~~~markdown
🔴 **r65 实测再修正：70 → 71**（暖纸调性换色时新增了 `--danger-deep`（`#8f3d33`）——
~~~

**V97–V99**

<!-- 视觉定稿 V97-V99 -->
~~~markdown
>   **r65 暖纸调性**又新增 `--danger-deep` → **71**。
>   **口径**：以 `tools/docnums.js` 的 `countTokens`（动态解析 `app.wxss` 的 `page{}`）为准。
>   🔴 **实测值（r65）= 71**，且**两端逐名逐值一致**（原型 `:root{}` ↔ 小程序 `page{}`，
~~~

**V104–V104**

<!-- 视觉定稿 V104-V104 -->
~~~markdown
> 🔴 **r65 · 暖纸调性：本表整表已从「参考图绿调」换成「暖纸调性（梅子紫主色 + 暖棕中性色）」。**
~~~

**V167–V167**

<!-- 视觉定稿 V167-V167 -->
~~~markdown
> ⚠️ **`--danger-deep` 是 r65 新增的第 53 个颜色令牌** —— 用途只有一个：`.err-h`（错误详情说明文案）。
~~~

**V219–V221**

<!-- 视觉定稿 V219-V221 -->
~~~markdown
> 🔴 **r65 · 暖纸调性：本表是「绿调时代」的 B1 施工单，历史留痕，判定口径仍有效。**
> - 「**现状色值**」列 = B1 令牌化**之前**代码里硬编码的值（绿调）→ **不要当成当前值**。
> - 「**新值**」列 = B1 落地时的值（绿调）→ **r65 换色后已全部换成暖纸调性**（对照表见 §1.6.3）。
~~~

**V284–V286**

<!-- 视觉定稿 V284-V286 -->
~~~markdown
#### 1.6.0 半透明 rgba 归属（⚠️ **r32 实测补漏**）

> ⚠️ **本小节是 r32 补的** —— 原 §1.6 的「55 个唯一色值」表**只统计了 hex**，
~~~

**V306–V306**

<!-- 视觉定稿 V306-V306 -->
~~~markdown
>   而非 63 + 7；**r65 换色后**又新增 `--danger-deep` → 71。）
~~~

**V310–V313**

<!-- 视觉定稿 V310-V313 -->
~~~markdown
- 🔴 **r65 换色后再改值 24 个**（本表「新值」列已全部换成暖纸 v2）→ **当前权威值看 §1.2**
- **新增令牌 22 个**（承接 34 个无归属值中的 22 个）
- **归位/拆分 25 个**（值不变）
- ⚠️ **r32 修正**：上表「55 个唯一色值」**只覆盖 hex**；完整口径 = **55 hex + 8 rgba = 63 个唯一色值**（见 §1.6.0）
~~~

**V367–V370**

<!-- 视觉定稿 V367-V370 -->
~~~markdown
| `--r-card` | `--r-xl` | **r65 换色**：20px → **22px** | **零**（4 个闸门脚本里只出现在注释与历史 patch 中） |
| `--r-chip` | `--r-md` | 值不变（12px） | 零 |
| `--shadow` | `--shadow-e1` | **值改**：`0 4px 18px rgba(31,58,45,.06)` → `0 1px 2px rgba(63,48,36,.05)`（r65 换色：阴影基色绿 → 暖棕） | 零（无断言引用 `--shadow`） |
| `--shadow-lg` | `--shadow-e4` | **r65 换色**：`0 18px 44px rgba(24,48,38,.16)` → `0 16px 40px rgba(63,48,36,.10)` | 零 |
~~~

**V529–V529**

<!-- 视觉定稿 V529-V529 -->
~~~markdown
### 2.7 ⚠️ 小程序端图标位图的**身份色落地路径**（r37 实测补充）
~~~

**V552–V552**

<!-- 视觉定稿 V552-V552 -->
~~~markdown
#### 2.7.3 落地资产与工具（r37 已生成）
~~~

**V600–V600**

<!-- 视觉定稿 V600-V600 -->
~~~markdown
> 🔴 **r65 · 暖纸调性：本小节的「新值 / 新实测」两列已被换色整体替换。**
~~~

**V726–V726**

<!-- 视觉定稿 V726-V726 -->
~~~markdown
> 🔴 **r65 实测**：最终落在 **71**（见 §1.1）。
~~~

**V756–V756**

<!-- 视觉定稿 V756-V756 -->
~~~markdown
### 3.8 §3.5 修正后的令牌总数（⚠️ **r32 实测修正：65 → 70 · r65 再修正：70 → 71**）
~~~

**V761–V761**

<!-- 视觉定稿 V761-V761 -->
~~~markdown
| PRD §8.1 令牌表行数 | **35** | **聚合结构**：一行可含多个同族令牌 → 35 行覆盖 71 个令牌（🔴 r65 实测；以 §1.1 为准） |
~~~

**V765–V767**

<!-- 视觉定稿 V765-V767 -->
~~~markdown
> ⚠️ **r32 修正**：本节原写「65 = 52 + 6 + 5 + 1 + 1」—— 那是**设计阶段**的估算值，
> **落地时**补进了 2 遮罩 + 3 阴影 + 1 渐变 → 实测 **70**。
> 🔴 **r65 修正**：暖纸调性换色时**新增 `--danger-deep`（`#8f3d33`）** → 实测 **71**。
~~~

**V817–V819**

<!-- 视觉定稿 V817-V819 -->
~~~markdown
### 4.1 与现有 §8.2 的差异（**r65 后：3 行的值发生变化**）

| §8.2 行 | B1 时的现状 | B1 定稿（绿调） | **r65 现在的定稿** | 是否会变红 |
~~~

**V828–V831**

<!-- 视觉定稿 V828-V831 -->
~~~markdown
> **净效果**：§8.2 的 **6 行**的值在 r65 后与 B1 定稿不同（3 行尺寸 + 3 行颜色字段）。
> §8.2 的期望值仍从 PRD 抽（不写死在代码里）→ **换表即换期望，两端实现跟上就绿**。
> ⚠️ **颜色类断言（DoD 71 / PAIRS / 环色 / `.tag` / 危险按钮）不是「零改动」** ——
> 那是绿调时代的结论；r65 换色后这 9 类断言**全部要重锚新值**（见 §7.1）。
~~~

**V874–V874**

<!-- 视觉定稿 V874-V874 -->
~~~markdown
| 模块头部条 | 高 56px、底 `--accent-1 #3F8265`、白字（🔴 **身份色冻结，r65 未改**） | 112rpx |
~~~

**V961–V961**

<!-- 视觉定稿 V961-V961 -->
~~~markdown
5. 🔴 **r65 换色**：环色三态（`--ok #436d54` / `--warn #7e5e34` / `--danger #a5463d`）**三态各有文字标签**（DoD 38）→ 状态不只靠颜色表意。
~~~

**V1004–V1006**

<!-- 视觉定稿 V1004-V1006 -->
~~~markdown
5. ⚠️ **r66 · 视觉走查补**：工具图标底**必须加 1px 身份色描边** —— 见下方 §5.4.1。

### 5.4.1 ⚠️ r66 · 工具图标底的**身份色描边**（视觉走查新增 · 必读）
~~~

**V1030–V1032**

<!-- 视觉定稿 V1030-V1032 -->
~~~markdown
### 5.4.2 ⚠️ r66 · 7 日日历条的三重非颜色线索（视觉走查新增 · 必读）

> **为什么重写**：r66 第一版给过去 / 未来日期**都**画了虚线描边 → **两者形状完全一样**
~~~

**V1128–V1128**

<!-- 视觉定稿 V1128-V1128 -->
~~~markdown
> 🔴 **r65 换色**：所有阴影的 rgba 基色由绿调 `(31,58,45)` / `(47,115,80)` / `(24,48,38)` **统一换成暖棕 `(63,48,36)`** —— plum 是 R>B>G 的紫调，用绿基色阴影会显脏。
~~~

**V1136–V1136**

<!-- 视觉定稿 V1136-V1136 -->
~~~markdown
> 🔴 **r65 · 暖纸调性：下表的「断言内容」一列已按新值重锚，「受本定稿影响？」一列已全部更新。**
~~~

**V1142–V1142**

<!-- 视觉定稿 V1142-V1142 -->
~~~markdown
| 闸门文件 | 位置 | 断言内容（**r65 后**） | 受本定稿影响？ |
~~~

**V1202–V1202**

<!-- 视觉定稿 V1202-V1202 -->
~~~markdown
> 🔴 **r65 · 暖纸调性修正（这段结论已被换色推翻）**：
~~~

**V1210–V1213**

<!-- 视觉定稿 V1210-V1213 -->
~~~markdown
> 🔴 **r65 · 暖纸调性：下表的字面量已随换色整体替换**（判定口径不变，**只换值**）。
> 这些声明被 §8.2 三方对账核对（`R34_SPEC`），WXSS 侧 `vars={}` → 写 `var(--x)` 会解析为空 → **必红**。

| # | 声明（**r65 后**） | 所在文件 | 属于哪一行 | 旧值（已作废） |
~~~

**V1226–V1226**

<!-- 视觉定稿 V1226-V1226 -->
~~~markdown
> ⚠️ **r65 实测备注**：
~~~

**V1270–V1270**

<!-- 视觉定稿 V1270-V1270 -->
~~~markdown
> 🔴 **r65 · 暖纸调性修订（下面这段是「绿调时代」的总结，已被换色推翻）**：
~~~

**V1274–V1274**

<!-- 视觉定稿 V1274-V1274 -->
~~~markdown
> → **当前总结（r65）**：
~~~

**V1282–V1282**

<!-- 视觉定稿 V1282-V1282 -->
~~~markdown
> ⚠️ **r32 实测补记**：B1 落地时该条断言改为**从原型 `:root{}` 动态抽令牌表并逐名逐值对账**
~~~

### C. 设计系统-暖纸调性的修正记录（「第一版 / 二轮 / 两轮 / 本文修正 / 拍板推翻 / r66 / r70」标注行，原文摘录）

> 同上规则自动摘录；上下文全文见 [`snapshots/2026-10-31-设计系统-暖纸调性-合并前原文.md`](snapshots/2026-10-31-设计系统-暖纸调性-合并前原文.md)。

**S41–S41**

<!-- 设计系统 S41-S41 -->
~~~markdown
| **1** | **选型定案：内置 71 套里没有「暖纸 + 衬线标题 + 生活工具箱」的现成系统** → 采用 **`Default (Neutral Modern)` 作为结构骨架 + 样例的暖纸色板做定制覆盖**，视觉方向定位为 **`Editorial Monocle` × `Soft Warm` 混合**（Editorial 负责「衬线标题 + 细线 + 小型大写字母」，Soft Warm 负责「暖纸底 + 大圆角 + 柔和阴影」） | 记入 `docs/design/01-视觉方向提案.md` 与 `03-视觉定稿规范.md` §0.1（**原文「主色系与状态色一个都不动」已被本次用户拍板推翻**） |
~~~

**S102–S102**

<!-- 设计系统 S102-S102 -->
~~~markdown
   「**主色系与状态色一个都不动**」**已被用户拍板推翻** → 该文档 §1 令牌表必须同步改写为暖纸值（验收项 D10）。
~~~

**S245–S250**

<!-- 设计系统 S245-S250 -->
~~~markdown
| **`--danger`** | `#b44d43` | **`#a5463d`** | ⚠️ **修正（两轮）**：① 摘要值 on `--danger-bg` 仅 4.00:1 → 压深；② 本文第一版 `#a7473e` on `--tag-bg`（plum 浅底）仍 4.46:1 **< 4.5** → **再压深一档**。最终 on `--danger-bg` 4.61:1 / on `--tag-bg` 4.55:1。 |
| `--danger-bg` | `#f3dfd6` | `#f3dfd6` | — |
| `--danger-deep` | `#8f3d33` | `#8f3d33` | on `--danger-bg` 5.67:1 ✅ |
| **`--warn`** | `#a57c45` | **`#7e5e34`** | ⚠️ **修正（两轮）**：① 摘要值 on `--warn-bg`(`#eee2ce`) 仅 **2.95:1**、on `--surface` 3.71:1 → 压深；② 本文第一版 `#846337` 在 4 个暖底上仍 < 4.5（`--tag-bg` 4.22 / `--danger-bg` 4.28 / `--ok-bg` 4.38 / `--track-bg` 4.48）→ **再压深一档**。最终 4.56–5.85:1。 |
| **`--warn-bg`** | `#eee2ce` | **`#f7ecdb`** | ⚠️ **修正**：与 `--surface-note` / `--label-bg` 拆开（见上）。 |
| **`--ok`** | `#477358` | **`#436d54`** | ⚠️ **修正（两轮）**：① 摘要值 on `--ok-bg` 仅 4.34:1 → 压深；② 本文第一版 `#457056` on `--tag-bg` 4.35:1 / on `--danger-bg` 4.41:1 仍 < 4.5 → **再压深一档**。最终 on `--ok-bg` 4.71:1 / on `--tag-bg` 4.53:1。 |
~~~

**S254–S254**

<!-- 设计系统 S254-S254 -->
~~~markdown
| **`--line-input`** | `#a8988a` | **`#917d6d`** | ⚠️ **修正（两轮）**：① 摘要值 on 白底仅 2.79:1、on `--bg` 2.46:1 → 不达 3:1；② 本文第一版 `#988575` 在 6 个暖底上仍 2.71–2.94:1 **< 3** → **再压深**。最终在**全部 12 个暖底**上 3.01–3.53:1。 |
~~~

**S258–S258**

<!-- 设计系统 S258-S258 -->
~~~markdown
| **`--line-danger`** | `#c88b7e` | **`#b96c5c`** | ⚠️ **修正（两轮）**：① 摘要值 on 白底 2.82:1 → 不达标；② 本文第一版 `#c27e70` on `--bg` 2.84:1 / on `--surface-sunken` 2.75:1 **< 3** → 再压深。最终在**全部 12 个暖底**上 ≥3.01:1。 |
~~~

**S264–S264**

<!-- 设计系统 S264-S264 -->
~~~markdown
| `--chart-text` | `#cdc2b4` | **`#FFFFFF`** | 🔴 **本文修正**：PRD 语义是「深底气泡次文字」→ 白字。**与摘要 D-1 的 `#cdc2b4` 不同**，原因见 §5.1.4（J1/J2 白名单制 + A7 令牌表承载）。on plum **11.51:1** ✅；且使 `#FFFFFF` 留在令牌表 → A7 的 83 处 `#FFFFFF` 免于判红 |
~~~

**S374–S374**

<!-- 设计系统 S374-S374 -->
~~~markdown
| `--danger` | `--tag-bg` | **4.55:1** | ✅（🔴 二轮修正项，见 §3.5） |
~~~

**S382–S382**

<!-- 设计系统 S382-S382 -->
~~~markdown
| `--warn` | `--tag-bg` | **4.56:1** | ✅（🔴 二轮修正项，见 §3.5） |
~~~

**S387–S387**

<!-- 设计系统 S387-S387 -->
~~~markdown
| `--ok` | `--tag-bg` | **4.53:1** | ✅（🔴 二轮修正项，见 §3.5） |
~~~

**S441–S441**

<!-- 设计系统 S441-S441 -->
~~~markdown
### 3.3 ⚠️ 摘要 D-1 建议值的实测结果（**这是本文修正摘要的依据**）
~~~

**S511–S513**

<!-- 设计系统 S511-S513 -->
~~~markdown
**实测结果：本文第一版令牌表在两两交叉下暴露 9 处不达标**（单看配对表全绿）：

| 组合 | 第一版值 | 实测 | 阈值 | 判定 |
~~~

**S525–S525**

<!-- 设计系统 S525-S525 -->
~~~markdown
**二轮修正后的最终矩阵（本文交付值 · 脚本复算）**：
~~~

**S538–S540**

<!-- 设计系统 S538-S540 -->
~~~markdown
**二轮修正的 5 个令牌**（沿色相/饱和度**只压暗 L**，色相零漂移）：

| 令牌 | 第一版 | **最终值** | 修正后的最差组合 |
~~~

**S904–S904**

<!-- 设计系统 S904-S904 -->
~~~markdown
| 件数 | **10px**（20rpx）/ 400 / `--text-sub`（on `#faf7f2` = **5.54:1** ✅）—— ✅ **两端已对齐**：原型端 `10px`（r66 视觉走查把 9px 提到 10px）、小程序端 `20rpx`（= 10px）<br>**优先显示件数**（`N 件`），**无件数时才用状态词占位**：过去「已过」/ 今天「今天」/ 未来「—」 |
~~~

**S966–S966**

<!-- 设计系统 S966-S966 -->
~~~markdown
- ✅ **闸门 J3 的口径（r70 修正）**：身份色作 `background:` **且该规则真的声明了非白的 `color:`**（= 真的有文字要显示）→ 才要求它必须是白字。
~~~

**S1072–S1075**

<!-- 设计系统 S1072-S1075 -->
~~~markdown
> 🔴 **本文修正了 3 个色**（第一版色板用**旧状态色**（`#b44d43` / `#a57c45` / `#477358`）算 ΔE，
> 换成本文最终状态色后有 3 个色跌破了约束 2）：
>
> | # | 第一版 | **本文最终值** | 违反原因 → 修正方式 |
~~~

**S1128–S1128**

<!-- 设计系统 S1128-S1128 -->
~~~markdown
> 🔴 **本文整表重解**（第一版 5 色有 3 处违规）：
~~~

**S1420–S1420**

<!-- 设计系统 S1420-S1420 -->
~~~markdown
> **本文二轮修正（5 个令牌再压深）不引入新的 A7 判红** —— 实测这 5 个旧值
~~~

**S1737–S1737**

<!-- 设计系统 S1737-S1737 -->
~~~markdown
> - 摘要 §0.2 原始说法「16 处」是**第一版口径**（只数对比度修正 + `--chart-text`）→ **本文修正为 22 处**。
~~~

### D. 设计系统 §8「下游必须同步修改的清单」（原文全文，S1373–S1628）

> 施工期一次性清单，r66–r71 已全部落地（迁移方案 #48、盘点 design.md §3-A7）；不再是当前待办。§8 中的旧路径与行号为原时点语义。

<!-- 设计系统 §8 原文 -->
~~~markdown
## §8 下游必须同步修改的清单（🔴 本次最大的隐藏工作量）

> ⚠️ **只改令牌表 = 闸门必红。** 以下三组必须**同一次提交**完成。

### 8.1 🔴 变异闸锚点（**实测 10 条**含旧色值 → 换色后必须同步改锚点）

`tools/mutation-check.js` 的变异里，有 **10 条**的 `from:` 锚点**硬编码了旧的令牌字面量**。
令牌一改 → 锚点失配 → **「锚点失配/不唯一」必须为 0**（r45 规则）→ `exit(1)`。

> **本文实测方式**（脚本复算，非估算）：
> 解析 `tools/mutation-check.js` 全部 **629 条**变异的 `from:` 锚点，
> 与「换色前的旧色值集合」（17 个值）求交集 → **精确得到 10 条**。
> 📌 **实测于当前仓库状态：这 10 条**全部已经失配**（锚点里的旧色值在目标文件里已找不到）
> → 说明**令牌表与部分 WXSS 字面量已经被下游换掉了**，但 **mutation-check 的锚点还没同步**。
> ⚠️ **这 10 条目前就在判红** → 属于「本次换调性**新增**的失败项** → **必须同一次提交修掉**。

| 变异 ID | 文件 | 旧锚点里的旧色值 | 新锚点（本文最终值） | 当前状态 |
|---|---|---|---|---|
| **M63** | `prototype/index.html` | `#789686` | `#917d6d` | 🔴 **已失配** |
| **M107** | `prototype/index.html` | `#3F8265` | `#4d3045` | 🔴 **已失配** |
| **M200** | `miniprogram/app.wxss` | `#5E6E65` | `#6a635a` | 🔴 **已失配** |
| **M349** | `miniprogram/app.wxss` | `#D4786B`（+ `#FFFFFF`） | `#b96c5c`（+ `#fffdfa`） | 🔴 **已失配** |
| **M351** | `miniprogram/pages/home/index.wxss` | `#FFFFFF`（+ `#E6ECE8`） | `#fffdfa`（+ `#e8dfd1`） | 🔴 **已失配** |
| **M352** | `miniprogram/pages/settings/index.wxss` | `#789686` | `#917d6d` | 🔴 **已失配** |
| **M391** | `miniprogram/pages/kit/photo.wxss` | `#1F2D26` | `#29251f` | 🔴 **已失配** |
| **M410** | `miniprogram/pages/kit/beads.wxss` | `#1F2D26` | `#29251f` | 🔴 **已失配** |
| **M440** | `miniprogram/pages/kit/devtool.wxss` | `#1F2D26` | `#29251f` | 🔴 **已失配** |
| **M461** | `miniprogram/pages/kit/qrcode.wxss` | `#1F2D26` | `#29251f` | 🔴 **已失配** |

> ⚠️ **必须同步改这 10 条锚点**，否则 mutation-check 直接 `exit(1)`。
> 📌 **锚点改动原则**：只把锚点里的**旧色值字面量**换成新值，
> **其余上下文（缩进 / 属性顺序 / 换行 / `\n` 转义）一个字都不许动** ——
> 锚点必须与目标文件里的实际文本**逐字节一致**。
> 🔴 **特别提醒 M440**：它的锚点里含 `\n` 转义（多行 CSS 片段）→
> 换色时**极易漏掉换行符** → 改完务必用脚本验证「命中数 = 1 且唯一」。
> → **闸门管不到的地方最容易漏**。
> ⚠️ **换字面量时必须同步改锚点** —— 这是「锚点硬编码旧值」的通病：
> 锚点与被测文本**必须同一次提交一起改**，否则中间的 commit 是红的。

### 8.2 🔴 A7 守卫（**从零开始换** = 659 处判红 · 36 个 WXSS 文件）

> **⚠️ 重要时序说明（实测于当前仓库状态 · 已更新）**：
> 下游**已经把令牌表换成了暖纸值**（`app.wxss` 与 `prototype/index.html` 两端逐名逐值一致 ✅），
> **并且已经开始批量替换 WXSS 字面量** —— 实测 A7 当前**只剩 1 处裸色值**
> （`miniprogram/pages/tools/index.wxss`）→ **A7 已基本收口**。
> → **下表仍是有价值的完整清单**（下游按它逐项核对，确保没有漏网的旧色值）。
>
> **本文二轮修正（5 个令牌再压深）不引入新的 A7 判红** —— 实测这 5 个旧值
> （`#a7473e` / `#846337` / `#457056` / `#988575` / `#c27e70`）在 WXSS 里**一次都没出现**
> → **先改令牌表、再替换字面量**，顺序对了就不会有额外红灯。
>
> **实测数据**：当前基线 A7 = **1 违规**（绿转黄）。
> 若**从旧令牌表直接换成本文最终值**（即不经中间态）：**31 个旧 hex + 6 个旧 rgba()** 从令牌表消失
> → WXSS 里对应的 **659 处字面量**变成「裸色值」→ A7 判红。
>
> 📌 **本文把 `--chart-text` 改为 `#FFFFFF`（§3.3.1）后，A7 判红数从 742 降到 659** ——
> 因为 `#FFFFFF` 重新留在令牌表里 → **WXSS 里 83 处 `#FFFFFF` 全部免于判红**（省下 83 处）。
> 若下游不采纳 `--chart-text` 的修正 → 判红数**回到 742 处**。
>
> 📌 **实测当前残留**：旧色值里只剩 `#3F8265`（36 处，**身份色值 → 合法，不判红**）、
> `#FFFFFF`（19 处，其中 **14 处 `color:#FFFFFF` 深底白字 → 应保持**）、
> `#F1F5F2`（2 处，`--accent-planned-bg` 的值 → 合法）。

**必须替换的 31 个 hex（含出现次数）**

| 旧值 | 次数 | 新值 | 旧值 | 次数 | 新值 |
|---|---|---|---|---|---|
| `#5E6E65` | 157 | `#6a635a` | `#F4F8F5` | 4 | `#f5f0e8` |
| `#1F2D26` | 151 | `#29251f` | `#FAFCFB` | 4 | `#faf7f2` |
| `#2F7350` | 60 | `#3d2537` | `#DCE5E0` | 4 | `#d5c8b6` |
| `#3E5148` | 51 | `#4a443c` | `#E8F3EC` | 4 | `#dfe8df` |
| `#789686` | 34 | `#917d6d` | `#FDEBE8` | 4 | `#f3dfd6` |
| `#EEF2EF` | 32 | `#ded5c8` | `#FDF2E2` | 4 | `#f7ecdb` |
| `#E6ECE8` | 27 | `#e8dfd1` | `#D4786B` | 3 | `#b96c5c` |
| `#627167` | 19 | `#6a635b` | `#C6D2CB` | 2 | `#cdc2b4` |
| `#96601C` | 15 | `#7e5e34` | `#4C7561` | 2 | `#6b5a48` |
| `#C0392B` | 15 | `#a5463d` | `#F2F6F3` | 2 | `#f2ece3` |
| `#EFF3F0` | 11 | `#efe9e0` | `#C7BFB2` | 1 | `#c3b8a8` |
| `#2E6B4E` | 9 | `#436d54` | `#FAF8F4` | 1 | `#f3e9d8` |
| `#7D9B8B` | 8 | `#917d6d` | `#EFDCBE` | 1 | `#dcc9a8` |
| `#F7FAF8` | 7 | `#f2ece3` | `#E8EEEA` | 1 | `#e5dccf` |
| `#4E5F57` | 7 | `#6b6157` | `#CBD8D1` | 1 | `#c2b19b` |
| | | | `#B7C8BF` | 1 | `#a8997f` |

> ✅ **`#FFFFFF`（83 处）已从本清单移除** —— `--chart-text` 改 `#FFFFFF` 后它仍合法（§3.3.1）。
> ⚠️ 但**这 83 处的语义要逐处判断**：其中 **14 处是 `color:#FFFFFF`**（深底白字 → **保持不变**）、
> **72 处是 `background:#FFFFFF`**（卡片面 → **应改为 `#fffdfa`**，否则暖纸底上出现纯白卡片，与 V3 冲突）。
> ⚠️ 另有 **4 处是 `border` 用的 `#FFFFFF`**（`pages/todo/index.wxss` 的对勾与胶囊描边）→ **保持不变**。
> → **A7 不会提醒你这 72 处**，但视觉上必须改（属于「闸门管不到的漂移」）。

**必须替换的 6 个 rgba()**

| 旧值 | 次数 | 新值 |
|---|---|---|
| `rgba(0,0,0,.35)` | 5 | `rgba(41,37,31,.35)` |
| `rgba(31,58,45,.06)` | 4 | `rgba(63,48,36,.06)` |
| `rgba(31,58,45,.08)` | 3 | `rgba(63,48,36,.08)` |
| `rgba(47,115,80,.28)` | 1 | `rgba(63,48,36,.28)` |
| `rgba(24,48,38,.42)` | 1 | `rgba(41,37,31,.42)` |
| `rgba(24,48,38,.22)` | 1 | `rgba(63,48,36,.22)` |

> ⚠️ 阴影是**整串**替换（如 `0 4px 16px rgba(31,58,45,.08)` → `0 4px 16px rgba(63,48,36,.08)`），
> **不能只换 rgba 部分**（PRD §8.1 ③「令牌值必须是单值；渐变与多值阴影必须标注为整串展开」）。
> ⚠️ `rgba(24,48,38,.16)`（旧 `--shadow-e4`）与 `rgba(31,58,45,.05)`（旧 `--shadow-e1`）实测**在 WXSS 里 0 次** → 不用改。

> ⚠️ **`#3F8265` / `#E8F2EC` / `#C6D2CB` / `#F1F5F2` 例外**：
> 这 4 个值**同时是冻结身份色的值** → 仍留在令牌表 → **A7 不会判红**，
> **但视觉会漂**（旧的绿底绿字残留在页面上）。→ **仍然要替换**，只是闸门不会提醒你。
>
> ⚠️ **`#C6D3CB`（旧 `--chart-art` / `--chart-text`）**：
> 旧值在令牌表里有**两个持有者**（`--chart-art` 与 `--chart-text`）。
> 本文把 `--chart-text` 改成 `#FFFFFF` → **`#C6D3CB` 只剩 `--chart-art` 一个持有者** → 仍留在令牌表 → A7 不判红，
> 但 WXSS 里 4 处 `#C6D3CB` 仍应替换为 `#cdc2b4`（视觉漂移，闸门不提醒）。

**替换顺序（重要）**
1. 先改 `app.wxss` 的 `page{}` 令牌表（**71 个，逐名逐值**）；
2. 再改 `prototype/index.html` 的 `:root{}`（**逐名逐值，必须与第 1 步一致**）；
3. 再批量替换 36 个 WXSS 文件里的 659 处字面量（**外加 72 处 `background:#FFFFFF` → `#fffdfa`**）；
4. 再替换原型里的字面量（实测原型 CSS 有 **~150 处**旧色值字面量 + 4 处内联 style）；
5. 最后改 `app.json` 的 4 处硬编码颜色（见 §8.4）；
6. 再改 6 条变异锚点（§8.1）；
7. 再改 PRD §8.1 的令牌表 + 实测值表（§8.3）；
8. 再改 `docs/design/03-视觉定稿规范.md` 的令牌表 + §3 实测值列。

### 8.3 🔴 r34 三方对账（6 个颜色字段必须同步改 PRD §8.2）

`tools/selfcheck.js` 的 `R34_SPEC` 会从 **PRD §8.2** 抽出期望值，与**原型 CSS + 小程序 WXSS** 逐条比。
PRD §8.2 里含旧色值的 6 行：

| §8.2 行 | 字段 | 旧值 | 新值（必须三处同步） | 新值实测 |
|---|---|---|---|---|
| 次级按钮 | 描边 / 文字 | `#7D9B8B` / `#2F7350` | `#917d6d` / `#3d2537` | 描边白底 **3.92:1** ✅（≥3）／字白底 **13.83:1** ✅（≥4.5） |
| 危险按钮 | 描边 / 文字 | `#D4786B` / `#C0392B` | `#b96c5c` / `#a5463d` | 描边白底 **3.92:1** ✅／字白底 **5.93:1** ✅ |
| 分类标签 | 底 / 字 | `#EFF3F0` / `#4E5F57` | `#efe9e0` / `#6b6157` | 字/底 **5.01:1** ✅（≥4.5） |
| 表单行 | 分割线 / 值色 | `#789686` / `#5E6E65` | `#917d6d` / `#6a635a` | 分割线白底 **3.92:1** ✅（≥3）／值白底 **5.92:1** ✅（≥4.5） |
| 输入框（主表单） | 下划线 | `#7D9B8B` | `#917d6d` | 白底 **3.92:1** ✅（≥3） |
| 输入框（弹窗） | 描边 | `#7D9B8B` | `#917d6d` | 白底 **3.92:1** ✅（≥3） |

> 📌 **PRD 里的比值文案也要一起改**（原文写着「白底 3.03:1」「3.14:1」）→
> 全部改成 **3.92:1**（描边类）与 **5.93:1 / 13.83:1 / 5.92:1 / 5.01:1**（文字类）。
> ⚠️ PRD 里那两处比值不是断言目标（r34 只核「值」），但**留着旧比值等于给下游留一份错误数据** → 必须同步。

> ⚠️ **同一次还要核圆角**（`--r-xl` 20px → 22px）：
> PRD §8.2「物品卡 圆角 20px」→ 改成 **22px**；
> 「统计卡 圆角 18px」**保持 18px**（这是独立值，不随 `--r-xl` 变）。
> → PRD §8.2 / 原型 CSS / 小程序 WXSS **三处圆角都要写同一个字面量**（C10：不得写 `var(--x)`）。

### 8.4 🔴 `app.json` 的 5 处硬编码颜色（闸门管不到）

**实测（`miniprogram/app.json` 逐键解析）**：

| 键 | 现值 | 新值 | 说明 |
|---|---|---|---|
| `window.navigationBarBackgroundColor` | `#F4F8F5` | `#f5f0e8` | 导航栏底 = 纸底 |
| `window.backgroundColor` | `#F4F8F5` | `#f5f0e8` | 下拉背景 = 纸底 |
| `tabBar.color` | `#5E6E65` | `#6a635a` | 未选中标签字 = `--text-sub` |
| `tabBar.selectedColor` | `#3F8265` | `#4d3045` | 选中标签字 = `--primary`（plum） |
| `tabBar.backgroundColor` | `#FFFFFF` | `#fffdfa` | ⚠️ **原为纯白** → 暖纸底上 tabBar 会浮成一块白条（V3）→ 改纸白 |

> ⚠️ 这 5 处**不在令牌表里** → A7 管不到 → **必须手工改**（摘要 §五 R9 已列）。
> ⚠️ `tabBar.selectedColor` = `#3F8265` 同时是冻结身份色 `--accent-1` 的值 → **改它不影响 A7**（A7 只扫 WXSS，不扫 JSON），
> 但**改了之后 `--accent-1` 的绿仍然存在于 `--accent-bg-1` 附近** → 工具箱里「保质期管家」的身份色仍是绿。
> → **这是有意的**：身份色 12 个值是硬约束，不得动（§2.3）。

### 8.5 🔴 minicheck 的 8 项对比度对账（硬编码了旧实测值）

`tools/minicheck.js` 的「小程序端令牌对比度 ≥ 4.5:1」这条断言，**既算阈值、也对账 PRD §8.1 表里的实测值**（第 4 列）。
换色后必须同步更新这 8 个期望值：

| 组合 | 旧期望 | **新实测（本文 §3.1）** | 判定 |
|---|---|---|---|
| 主文字 on 卡片 | 14.37 | **15.00** | ✅ |
| 次文字 on 卡片 | 5.39 | **5.83** | ✅ |
| 提示 on 卡片 | 5.22 | **6.50** | ✅ |
| 分类标签 字/底 | 6.05 | **5.01** | ✅ |
| 统计卡 已到期 | 4.72 | **4.61** | ✅ |
| 统计卡 即将到期 | 4.76 | **5.08** | ✅ |
| 统计卡 时间充足 | 5.55 | **4.71** | ✅ |
| 白字 on 主色按钮 | 4.57 | **11.51** | ✅ |

> 🔴 **8 项全部要改**（旧期望值与新实测差值均 > 0.02 → minicheck 的第 4 列对账断言会直接判红）。
> ⚠️ **注意 minicheck 第 1836 行的标签是「提示绿 on 卡片」** —— 新调性下 `--hint` 已是**暖棕**（`#6b5a48`），
> 标签文案「提示绿」应一并改成「**提示 on 卡片**」（纯文案，不影响断言逻辑，但避免误导后续维护者）。

> ⚠️ **这 8 个值在 `tools/minicheck.js` 与 `docs/PRD.md` §8.1 各存一份** → **两处都要改**，
> 且 **PRD §8.1 表里的值必须与 minicheck 里的期望值一致**（断言第 4 列就是 PRD 对账）。

### 8.6 🟡 文档同步（验收 D10）

| 文档 | 改什么 | 实测定位 |
|---|---|---|
| `docs/PRD.md` §8.1 设计令牌 | 令牌表 71 个值整表替换 + 实测值列 + 字体行（加衬线栈） | 标题行 `### 8.1 设计令牌`（offset 86393） |
| `docs/PRD.md` §8.2 组件规格 | **6 个颜色字段 + 6 处比值文案**（见 §8.3）+ 物品卡圆角 20→22 | 标题行 `### 8.2 组件规格`（offset 92530） |
| `docs/PRD.md` §5.8 F8.2 | 顺手修正工具清单（摘要 R10） | 标题行 `### 5.8 F8 工具箱（P7）— P0`（第 1282 行） |
| `docs/design/03-视觉定稿规范.md` §0.1 | **「主色系与状态色一个都不动」已被本轮推翻** → 改写为暖纸调性 | `## 0. 施工总览` → `### 0.1 三句话`（第 11 行） |
| `docs/design/03-视觉定稿规范.md` §1.2 / §1.6 | 颜色令牌表（52 个）+ 「55 个唯一色值 → 令牌归属」映射表 | `### 1.2 颜色令牌（52 个）`（第 84 行）／`### 1.6 55 个唯一色值`（第 190 行） |
| `docs/design/01-视觉方向提案.md` §0.3 | **补「Editorial Monocle × Soft Warm 混合」定案**（本文 §1.2） | `### 0.3 推荐`（第 31 行）—— 原稿是三选一，改成混合定案 |
| `docs/design/01-视觉方向提案.md` §2 | 方向 A/B/C 三套旧令牌表全部作废 → 加一行指向本文 | `## 2. 方向 A · 秩序精密化`（第 187 行）起 |
| `docs/现状梳理.md` §3.4 | 登记小程序端差异（Toast 用原生 `wx.showToast`） | 需按实际章节定位 |

> 📌 **这 7 份文档是「闸门管不到」的地带** → 换色只改代码不改文档，会留下
> 「代码是暖纸、文档还是绿」的分裂状态 → 验收 D10 必挂。
> ⚠️ `docs/design/03-视觉定稿规范.md` 尤其关键：它 §2.4 写死了
> **「身份色不进任何文字通道」** 这条**本次仍然成立**（身份色 12 个值未动），
> 但 §1.2 / §2.2 的色值表**全部要换成暖纸值** —— 不要连带把 §2.4 的红线也改了。

### 8.7 🔴 JS 里的色值（A7 **只扫 `.wxss`** → 这一层闸门完全不管）

> **实测**：小程序端 JS（排除 `core.js` 与 `tests/`）里有 **31 处**运行时色值，
> **全部不在 A7 管辖范围内**（A7 只扫 `.wxss`）→ 换色时**必须手工同步**，否则画布上的颜色还是旧的绿。

| 文件 | 行 | 旧值 | 新值 | 用途 |
|---|---|---|---|---|
| `pages/detail/index.js` | 34 | `#3F8265` | `#4d3045` | `ringColor`（正常态环色） |
| `pages/detail/index.js` | 108 | `#96601C` | `#7e5e34` | 即将到期环色 |
| `pages/detail/index.js` | 156 | `#EEF2EF` | `#ded5c8` | 环轨道底 |
| `pages/detail/index.js` | 182 | `#C0392B` | `#a5463d` | `confirmColor` |
| `pages/weight/index.js` | 282 / 290 | `#3F8265` | `#4d3045` | 体重折线 / 面积填充 |
| `pages/weight/stats.js` | 315 | `#EEF2EF` | `#ded5c8` | 网格线 |
| `pages/weight/stats.js` | 326 / 336 | `#3F8265` | `#4d3045` | 均线 / 端点 |
| `pages/weight/detail.js` | 139 | `#C0392B` | `#a5463d` | `confirmColor` |
| `pages/ledger/stats.js` | 39 | `#C7BFB2` | `#c3b8a8` | `MERGED_COLOR`（合并桶色） |
| `pages/settings/index.js` | 317 | `#C0392B` | `#a5463d` | `confirmColor` |
| `pages/category/index.js` | 166 | `#C0392B` | `#a5463d` | `confirmColor` |
| `pages/todo/index.js` | 202 | `#C0392B` | `#a5463d` | `confirmColor` |
| `pages/todo/detail.js` | 230 | `#C0392B` | `#a5463d` | `confirmColor` |
| `pages/todo/export.js` | 237 | `#C0392B` | `#a5463d` | `confirmColor` |
| `pages/kit/qrcode.js` | 139 / 154 | `#FFFFFF` | **保持** | 二维码白底（功能性） |
| `pages/kit/qrcode.js` | 156 | `#000000` | **保持** | 二维码黑模块（功能性） |
| `pages/kit/collage.js` | 232 / 309 | `#FFFFFF` | **保持** | 拼图白底（功能性） |
| `pages/kit/img.js` | 161 / 179 | `#FFFFFF` | **保持** | 图片白底（功能性） |
| `pages/kit/photo.js` | 249 | `#FFFFFF` | **保持** | 照片白底（功能性） |
| `pages/kit/beads.js` | 212 / 314 | `#FFFFFF` | **保持** | 串珠白底（功能性） |
| `pages/kit/beads.js` | 328 / 340 | `#1F2D26` | `#29251f` | 串珠上的深色文字（**暖纸化**） |

> 📌 **判定原则**：**功能性白/黑**（二维码、拼图、图片底）**保持不变** —— 它们不是「品牌色」，
> 是「内容载体」→ 换成暖纸色反而会让二维码扫不出来。
> **装饰/语义色**（环色、折线、确认按钮）**必须同步换暖纸值**。

### 8.8 🔴 原型端 JS 里的色值（同理，A7 只扫 WXSS）

原型端没有 A7 守卫，但原型 CSS 里有 **~150 处旧色值字面量 + 4 处内联 style**，
其中**内联 style 的 4 处**在 HTML 属性里，**替换脚本容易漏**：

| 用途 | 旧值 | 新值 |
|---|---|---|
| 详情页环色（expired） | `#C0392B` | `#a5463d` |
| 详情页环色（expiring） | `#96601C` | `#7e5e34` |
| 详情页环色（normal） | `#2E6B4E` | `#436d54` |
| 详情页环轨道 | `#EDF1EE` | `#ded5c8` |

> ⚠️ 原型详情页的 SVG 环写死在模板字符串里：
> `stroke="${col}"` + `stroke-dasharray="${C}" stroke-dashoffset="${C*(1-pct)}"`（`R=76`、`stroke-width=13`）
> → **这就是本方案评分卡进度环的范式**（§5.1.3 直接沿用同一套几何算法）。

---
~~~

### E. 设计系统附录 B「与摘要 D-1 的完整差异清单」（原文全文，S1701–S1747）

<!-- 设计系统附录 B 原文 -->
~~~markdown
## 附录 B · 本文档与摘要 D-1 的完整差异清单（便于逐条复核）

**值相同的（44 个）**：`--bg` `--bg2` `--bg-grad` `--surface` `--surface-2` `--surface-sunken`
`--primary` `--primary-deep` `--primary-grad` `--tag-bg` `--label-fg` `--text` `--text-2`
`--hint` `--danger-bg` `--danger-deep` `--line` `--line-2` `--line-warn` `--line-disabled`
`--line-mark-warn` `--track-bg` `--chart-art` `--mask` `--mask-strong`
`--r-xs` `--r-sm` `--r-md` `--r-lg` `--r-pill`
`--shadow-e1` `--shadow-e2` `--shadow-e4` `--shadow-seg` `--shadow-card-legacy`
`--shadow-float` + 12 个身份色 + `--band-1..5`（摘要未给具体值，本文给定）

**值不同的（21 个令牌 · 22 处差异点）**：

| # | 令牌 | 摘要 D-1 | 本文最终值 | 差异原因 |
|---|---|---|---|---|
| 1 | `--text-sub` | `#746d63` | `#6a635a` | 对比度：摘要值 on `--surface-sunken` 4.35:1 / on `--tag-bg` 3.92:1 **< 4.5** |
| 2 | `--text-disabled` | `#7d756b` | `#6a635b` | 对比度：摘要值 on `--label-bg` 3.54:1 / on `--bg` 4.00:1 **< 4.5**（on 本文最终底为 3.76:1，仍 FAIL） |
| 3 | `--danger` | `#b44d43` | `#a5463d` | 对比度：摘要值 on `--danger-bg` 4.00:1 **< 4.5** |
| 4 | `--warn` | `#a57c45` | `#7e5e34` | 对比度：摘要值 on `--warn-bg` 2.95:1 / on `--surface` 3.71:1 **< 4.5**（on 本文最终底为 3.23:1，仍 FAIL） |
| 5 | `--ok` | `#477358` | `#436d54` | 对比度：摘要值 on `--ok-bg` 4.34:1 **< 4.5** |
| 6 | `--line-input` | `#a8988a` | `#917d6d` | 受管描边：摘要值 on 白底 2.79:1 **< 3** |
| 7 | `--line-check` | `#a8988a` | `#917d6d` | 同上 |
| 8 | `--line-btn` | `#a8988a` | `#917d6d` | 同上 |
| 9 | `--line-mark` | `#a8988a` | `#917d6d` | 同上 |
| 10 | `--line-danger` | `#c88b7e` | `#b96c5c` | 受管描边：摘要值 on 白底 2.82:1 **< 3** |
| 11 | `--surface-note` | `#eee2ce` | `#f3e9d8` | 语义拆分：摘要让三个浅底共用同值（ΔE≤0.0161） |
| 12 | `--label-bg` | `#eee2ce` | `#efe9e0` | 同上 |
| 13 | `--warn-bg` | `#eee2ce` | `#f7ecdb` | 同上 |
| 14 | **`--chart-text`** | `#cdc2b4` | **`#FFFFFF`** | 🔴 **闸门修正**：J1/J2 白名单制 + A7 令牌表承载（详见 §3.3.1） |
| 15 | `--r-xl` | 20px | 22px | 圆角层级：卡片圆角需 > 内部元素圆角（§2.6） |
| 16 | `--shadow-e3` | `rgba(47,115,80,.28)` | `rgba(63,48,36,.24)` | 阴影基色**全暖棕**（摘要 D-1 的 plum 基色违反此硬约束 → 已改） |
| 17 | `--shadow-fab` | `rgba(47,115,80,.28)` | `rgba(63,48,36,.28)` | 同上 |

> 📌 **计数口径（三处一致，勿混用）**：
> - **对比度不达标项 = 15 处**（§3.3 表逐条实测）
> - **值改了的令牌 = 21 个**（上表 17 条 + `--band-1..5` 5 档是摘要未给值、本文新定 + `--r-xl`）
> - **「与摘要 D-1 不同」的差异点 = 22 处**
> - 摘要 §0.2 原始说法「16 处」是**第一版口径**（只数对比度修正 + `--chart-text`）→ **本文修正为 22 处**。
>
> 📌 `--surface-note` / `--label-bg` / `--warn-bg` 三项虽同为 `#eee2ce`，
> 但**摘要里是「三个语义共用一个值」**（问题在分工，不在取值）→ 本文拆成三个值。
>
> 📌 **`--band-1..5` 单独说明**：摘要 D-1 只写「暖中性 5 档」没给具体值 → **不算「与摘要不同」**，
> 但本文补齐了 5 个可实测的值 → 附录 A / §2.4 给了亮度与对比度。

**令牌个数变化**：**0** ✅
**新增别名令牌**：**0** ✅
**身份色 12 个值变化**：**0** ✅
~~~

### F. 设计系统 §9 中移出的施工期检查项（原文行，S1632–S1661 中 #7/#8/#9/#12 原文/#15/#20/#21/#23/#24/#27）

<!-- 设计系统 §9 移出行 -->
~~~markdown
| # | 检查项 | 判据 | 本文依据 |
|---|---|---|---|
| 7 | 变异锚点失配 = 0（**10 条要改**） | mutation-check 汇总行 | §8.1 |
| 8 | r34 三方对账通过 | selfcheck | §8.3 |
| 9 | 对比度对账 8 项通过 | minicheck | §8.5 |
| 12 | 数字 tabular-nums | 人工（**小程序端当前 0 处 → 需补**） | §4.4 |
| 15 | 文档已同步为暖纸调性 | 人工 | §8.6 |
| 20 | **JS 里的 31 处运行时色值已同步** | 人工逐条核对 | §8.7 |
| 21 | **`app.json` 5 处硬编码色已改** | 人工逐条核对 | §8.4 |
| 23 | **72 处 `background:#FFFFFF` 已改 `#fffdfa`** | 人工抽查（**A7 不提醒**） | §8.2 |
| 24 | **阴影 8 串的 rgba 基色全是暖棕 `(63,48,36)`** | 逐串比对（**注意：`--shadow-e3` / `--shadow-fab` 的摘要原值是 plum `(77,48,69)`，是紫调 → 必须改**） | §2.5 / 附录 B |
| 27 | **3 个修正色已落地** | `#5d5341`→`#494a2c`／`#765664`→`#815078`／`#555b6d`→`#59586f` | §6.2 |
~~~

---

## 附录：关键事实索引（PRJ-HIST01 移归 · 2026-11-03，原文未改）

> **移归说明**：本节接收自 [`requirements-changes.md`](requirements-changes.md)「四、附录：关键事实索引（2026-10-29 时点数字，已随文档迁移漂移）」（原《附录：关键事实索引（供下游核对）》，#50 剥离物；D-180 · PRJ-HIST01）。以下为原文，一字未改；数字为 2026-10-29 时点值，不随迁移后实测更新。

## 附录：关键事实索引（供下游核对）

| 事实 | 值 | 出处 |
|---|---|---|
| 原型 L1 导出成员 | 61 = 51 函数 + 8 常量 + 2 存取器 | `prototype/core.js` 尾部 `module.exports` |
| 原型 `:root` 令牌数 | 71 | `prototype/index.html` `:root{}` |
| 小程序 `page{}` 令牌数 | 71 | `miniprogram/app.wxss` |
| 两端 core.js SHA1 | `8a03bf8133ff5a98b216939f9bdeb596ea54f326`（相同） | `shasum` 实测 |
| 小程序路由页数 | 35 | `miniprogram/app.json` `pages` |
| PRD DoD 编号 | 1–122（独立 96 条） | `docs/PRD.md` §13 |
| PRD 行数 | 4474 | 实测 |
| 原型页面数 | 7（tools/home/add/detail/settings/categories/alerts） | `render()` 的 if-else 链 L1896–1904 |
| 原型 `TOOL_PAGE` | `{ expiry:"home" }` —— 只有 1 个工具有落点 | `prototype/index.html` L603 |
| 原型 localStorage 键 | `LS_KEY` + `LS_KEY + "_prefs"` | 实测 |
| 待办存储键 | `shelf-life-manager-v1_todo` | `miniprogram/utils/todo-store.js` |
| 主库 schemaVersion | 4 | `core.js` DEFAULTS |
| 「待买清单 / 购物清单」在本仓库 | **零命中**（PRD §16.2 #2 明确 v2.0+） | `grep -rn` 实测 |
| 「预算 / budget」在小程序端 | **零命中** → 无预算功能 | 实测 |
| 样例视图数 | 8（dashboard/money/habits/fitness/planner/home/media/archive） | 实测 |
| 样例侧边栏分组 | 「今日总览」/「生活模块」/「数据」三组 | 实测 |
| 样例图表实现 | SVG 多圆 `stroke-dasharray`（`renderMoneyPie`）+ 7 列 `grid` | 实测 |

## 2026-11-05-2 · D-191~D-193 首页与模块入口重构

本轮按主理人简报将首页职责收敛为真实物品状态与直接记录：删除今日指数/评分环、四模块平铺入口、待办/收支未聚合占位；新增物品概况三指标、同纸面四项快捷按钮、待处理物品列表、7 日条与全部物品出口。五模块入口收进 `mp-overview-modules` 右侧抽屉，五行顺序固定为 expiry → ledger → todo → weight → kit；kit 目录真实落点为 `mp-kit-home`。

交互实现保留现有模块状态机和内存数据模型：抽屉打开与关闭不写业务数据，遮罩/关闭/ESC/Tab 循环/背景 inert 与 aria-hidden 均在页面层处理；四快捷打开对应录入表单，取消返回总览并恢复来源焦点与滚动，保存沿模块既有路径执行。当前为本地模拟原型，未连接生产接口。

本轮仅完成静态源码与 Node VM + jsdom 事件验证，未使用浏览器截图或真实微信环境；视觉状态待主理人安排安全预览后由设计师/评审官目视核验。

第 1 轮独立评审修订（R-HOME-01/02）：首页待处理溢出出口使用全局未处理列表、尾部全部物品出口含已处理，均在点击时清除残留分类/状态并保留总览来源与滚动；仅查看总览仍不改模块筛选。记物品日期子层的首次返回只关日历并保留草稿，再次返回取消且不保存；待处理空态增加就近记录入口。jsdom 26.1.0 下专项 21 项通过，新增反例覆盖上述出口与日期返回；未新增浏览器视觉结论。

## 2026-11-05-3 · C-011 / D-194～D-198 程序级总览

按本轮团队简报制作左侧五模块抽屉、独立四快捷与四模块概览：物品三指标整宽，今日记账支出/收入/笔数整宽，待办今日到期/已逾期与瘦了么今日最新或历史记录并排。百宝箱仅保留导航。ledger/todo/weight读取既有会话演示状态并标来源；按本次本地今日重算，严格校验日历日期，单卡缺接口、坏数组/记录或已有故障均独立显示失败且保留查看出口，不seed或伪造0。

总览不显示expiry专属TabBar、物品长列表、7日条或独立全部区。7日条仍在expiry home统计下、列表上，保持仅今天可进列表/过去未来提示规则；新增模块内全部物品入口。四查看管理落点与四快捷新增分离；来源返回恢复各自按钮和滚动，C-010日期子层返回保留。

原型主稿15222行，SHA-256 `df4bc6ce9ed4fbe9754c98e7a703cfa965e76b600d94e01dfe380bfa014c606d`；Node VM + jsdom专项27/27，含真实模块保存/完成/撤销后重读。八个临时副本反例均捕获且恢复后复绿，非661条全量变异。纯文件导出970466字节；本轮无截图与目视，行为/视觉边界详见本轮walkthrough，独立评审由主理人另行组织。

自动修订1（R-APP-01，版本仍2026-11-05-3）：只收紧总览reader的聚合字段有效性：ledger整数1～999999999分、weight整数10000～500000克与kg/jin/lb单位、二者有效且非未来的业务日期、weight有效ISO/毫秒createdAt；todo明确仅null/空串为无日期，合法未来日期保留。复用weight范围函数，不改模块保存或生产逻辑，不扩大校验至完整schema；原误导D-193注释同步改为当前D-198四模块只读语义。非法源只使对应卡失败、数组不变，合法空恢复不seed。

修订1冻结源15227行，SHA-256 `f7068e88220884cc79d8a4298b5cb256bf51676d24f9d835d5612c586f847a31`。新增A17先红后绿，当前专项28/28；原8条负例重跑并补7条边界负例共15/15捕获，解析均通过，恢复28/28。离线稿仅经`--no-render`重建为971047字节；未做浏览器/视觉验证，独立复审结论另记，完整证据见当前walkthrough修订1节。
