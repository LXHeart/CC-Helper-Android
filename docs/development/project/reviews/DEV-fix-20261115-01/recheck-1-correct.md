# recheck-1 · 正确性维度技术复核（E2E-BUG-weight-001）

- 审查维度：源码行为正确性（正确性审查员「挑得细」，②开发专家团）
- cycle-id：DEV-fix-20261115-01；fix_attempt_id：DEV-fix-20261115-01-R1
- 代码基线：HEAD `e848f53` + 工作区未提交 diff（修复内容：`miniprogram/pages/weight/stats.wxml` 常驻顶栏、`stats.js` `onSettings()`、`stats.wxss` 顶栏样式与留白、`miniprogram/i18n/weight-data.js` `stats.settingsEntry`；README.md 与 docs/requirements/handoff.md 数字 690→693 同步）
- 复核性质：技术复核（非盲审；只核本缺陷修复归属本维度的问题项及修复引入的新问题）
- 日期：2026-11-16
- 隔离声明：未读取 `recheck-1-testing.md` 及 reviews/ 下任何其他报告；源码只读；唯一写入=本文件

## 结论：**PASS**（E2E-BUG-weight-001 修复整体）

阻塞项 0、建议项 0、提示项 3（均不阻塞）。AC F-07-AC-14/17 的「趋势来源」链路修复后静态走查可达且行为正确；修复席 6 条设计声明逐条核验全部属实；关联模块排查（ledger/todo/expiry/kit）未发现同类「原型有设置入口、生产缺失」缺口。

## 逐项核验表（a~f）

### a. AC F-07-AC-14/17 链路可达性与行为 —— PASS（静态走查）

| 环节 | 证据 | 判定 |
|---|---|---|
| AC 文本 | `docs/requirements/weight/requirements/F-07-设置与工具入口.md:76`（AC-14：趋势 90 天已滚动→设置→改身高/单位→返回 90 天原位置且重算、历史不变）、`:84`（AC-17：从体重首页/趋势进设置中心→返回回原来源、趋势窗口和滚动） | 修复目标与 AC 逐字对齐 |
| 原型锚 | `prototype/index.html:12384`：趋势视图顶栏 `<span class="title">趋势</span><button class="text-action" onclick="__M_WEIGHT__.openSettings()">设置</button>` | 入口形态（右侧 text-action「设置」）与原型一致 |
| 入口补齐 | `stats.wxml:13-15`（`.stats-topbar-btn bindtap="onSettings"`）→ `stats.js:487-490`（`onSettings(){ this.saveScroll(); wx.navigateTo({url:"/pages/settings/index?focus=weight"}) }`） | 可达 |
| 压栈保活 | navigateTo 设置页压栈、本页 onHide（`stats.js:199`）`saveScroll()`；`rangeKey` 存页面实例 data（`stats.js:112`，`onRange`/`onViewAllRange` 就地改） | 同实例往返窗口不丢 |
| 设置页落点 | `pages/settings/index.js:125-128`：`onLoad(query)` → `this.focus = normalizeGroup(query && query.focus)`（`?focus=` 直达 · IF-project-02，未知值落默认组不报错）；与首页 `pages/weight/index.js:337` 同参数同落点（D-210） | 复用未改 |
| 返回恢复+重算 | onShow（`stats.js:182-194`）→ `render()`（`stats.js:210` `normSettings`、`:298` BMI 按新 heightCm、单位换算全量现算）→ `restoreScroll()`（`:190` → `:506-514` `wx.pageScrollTo({scrollTop, duration:0})`） | 重算与恢复时序正确：render 的 setData 与画布 nextTick（`:353`）先于恢复滚动的 nextTick（`:513`）注册，画布 `fields({size})` 取布局尺寸与滚动无关 |
| 机制本体有效性 | 缺陷单 A.2 附：③实测同实例往返 scrollTop=100 原样恢复、rangeKey 保持、重算正常——失效点=入口缺失（`docs/testing/bugs/E2E-BUG-weight-001.md:13/33`） | 修复只补入口、未动机制，与缺陷定位吻合 |

限制：真实导航/模拟器点击回归属③按预定选集复测（缺陷单 C.5），本复核为静态走查+既有实测证据采信，未重跑（依派发简报）。

### b. 修复席 6 条设计声明逐条核验 —— 全部属实

1. **入口在状态分支之外常驻** ✔：`stats.wxml:13-15` 顶栏位于 `wx:if="{{loading}}"`（:18）/`wx:elif="{{loadError}}"`（:25）/`wx:elif="{{empty}}"`（:32）/`wx:else`（:37）全部分支之前；加载态、读盘失败态、空态下均渲染且可点（`onSettings` 无状态前置条件）。分支顺序 loadError→empty 未变（r39 纪律保持）。
2. **fixed 不用 sticky** ✔：出处核实——`docs/requirements/expiry/history/snapshots/r24-20261023-0339/docs/PRD.md:2526`「### 14.4 从本原型迁移到小程序的硬约束清单」，其对照表 `:2636`（`position: sticky` 行）与 `:2639`（「内嵌滚动容器 + sticky 顶栏…做法：顶栏改 `position: fixed`（或用原生 navigationBar）并给内容加 `padding-top`」）明令；`stats.wxss:11-17` fixed + `:28` `.page.stats-page{padding-top:56px}` 正是 §14.4 推荐做法。留白优先级：`.page.stats-page` 特异性 (0,2,0) > `app.wxss:113` `.page` (0,1,0)，不依赖加载顺序 ✔；56px = 44px 顶栏 + 12px 原留白，与 `app.wxss:113` 上留白 24rpx（375px 屏 = 12px）吻合，数学自洽。「与 `pages/weight/add.wxss` 同款」引用属实（`add.wxss:83` `.save-bar` fixed + `:7` `.add-page` 留白，底部栏版）。
3. **页面级滚动与测量不受顶栏影响** ✔：`stats.js:497-503` `selectViewport().scrollOffset()` 测视口滚动、`:506-514` `wx.pageScrollTo()` 恢复——fixed 顶栏不占文档流，不改变 scrollTop 语义与文档总高的相对关系（保存/恢复同为绝对值）；画布 `stats.js:364` `select("#statCv").fields({node,size})` 取布局尺寸，与滚动无关。页面无 scroll-view、无 `overflow:auto` 造层（§14.4 2639 行同禁）。
4. **todo onGoSettings 先例真实且同款** ✔：`pages/todo/index.js:495-498` `onGoSettings(){ this.saveScroll(); wx.navigateTo({ url: "/pages/settings/index?focus=todo" }); }`——先例存在，形态同款（显式 saveScroll + navigateTo）。显式保存与 navigateTo 后 onHide（`stats.js:199`）自动保存为**冗余无害**：两次保存取同一时刻滚动位置、写同一 `this.savedScrollTop`，值相同；selectorQuery 异步回调在页面隐藏（未销毁）后仍可执行；显式调用提供兜底（navigateTo 失败/未来 onHide 路径变化时不丢位置），与先例一致、注释如实。
5. **对比度 12.2:1 复算成立** ✔：按 WCAG 相对亮度公式复算 #3d2537（R61 G37 B55）L≈0.0259、#f5f0e8（R245 G240 B232）L≈0.8757 → (0.8757+0.05)/(0.0259+0.05) ≈ **12.20:1**，远超 4.5:1 门槛。
6. **settings focus=weight 复用未改** ✔：`pages/settings/index.js:125-131` onLoad 解析 `query.focus`（:127-128），实现未随本次修复改动（本席 diff 级核验受限，见限制声明；功能面与首页 `weight/index.js:337` 同一落点在用、③project-014 已测 focus 链路）。
7. **z-index:20 层级冲突排查（派发附加必查）** ✔ 无冲突：全仓 fixed 底栏均为 z-index:20（`weight/add.wxss:84`、`todo/index.wxss:190`、`ledger/add.wxss:120`、`weight/index.wxss:130`）、弹层 mask/sheet 30~41、`add/index.wxss:88` mask 200、`custom-tab-bar` 100、overview 200/201——顶栏 20 与各页弹层（30+）关系正确（弹层应盖顶栏）；stats 页自身无更高层元素（本页 `.chart-bubble` 为图表容器内 absolute、无 z-index）；原生 toast/modal 层级永远最高不受影响；z-index 作用域为各自页面层叠上下文，跨页无串扰。

### c. i18n 键归属 —— PASS

`miniprogram/i18n/weight-data.js:182` `stats.settingsEntry: "设置"` 位于 `stats` 命名空间，`:178-181` 注释明示「按页各存一份（与本文件既有惯例同构：home.retry / stats.retry / list.retry）」——与既有 ns 惯例一致；该文件为单语中文纯数据字典（`i18n/index.js` 的 DICT.weight 数据源），无双语缺失问题。键完整性由第四闸「WXML 里每个 `{{L.xxx}}` 必须存在于该页面的 L 命名空间」断言守住，gate-4 通过（`gate-4-minicheck.txt:328`），且该守卫有效性有变异 M271 佐证（`gate-5-mutation-check.txt:1376-1377`）。

### d. README/handoff 数字同步 —— PASS（数字一致性已证；「仅数字」为旁证级）

- grep 实况：`README.md:50/105` = 693 条断言、`:60/102` = 188 项；`docs/requirements/handoff.md:103/447/450` = 693、`:112` = 661 条变异、`:113/185` = 188 项——与六闸实测一致（gate-1 `# tests 693 / # pass 693 / # fail 0`〔`gate-1-npm-test.txt:4181-4186`〕；gate-4「✅ 小程序守卫全部通过」〔`gate-4-minicheck.txt:328`〕；gate-5「变异 661 条 | 抓到 661 条 | 漏网 0 条」〔`gate-5-mutation-check.txt:2159-2160`〕）；两文档**无 690 残留**。
- 第四闸 r31 断言「文档里的实测规模数字必须与实测一致（含第四闸自己的断言数）【DoD 103】」在 gate-4 实跑通过（`gate-4-minicheck.txt:325`）→「数字与实测一致」已被守卫验证。
- 「仅数字未动散文」无法 diff 级确证（本席无 Bash，见限制声明）；旁证：主理人核验记录同结论（`docs/requirements/WORKING-CONTEXT.md:8`「越权改动 2 处…仅数字未动散文，裁定采纳」）。以「未验证（diff 级）+ 旁证一致」登记。

### e. 关联问题排查（其他模块统计/次级页同类缺口）—— 已查，无同类缺口

| 模块 | 原型定义 | 生产现状 | 判定 |
|---|---|---|---|
| ledger | 统计页顶栏**无**设置按钮（`prototype/index.html:10069` appbar=返回+标题+44px 占位；设置经模块 tabbar，`:10549` tab=settings→enter("ledger")）；需求明确「统计/设置子页**只保留来源返回**」（`docs/requirements/ledger/requirements/F-06-工具入口与设置.md:21/24`），设置入口归模块首页 | `ledger/stats.wxml` 无设置入口=**符合 ledger 需求**；首页有入口（`ledger/index.js:309` focus=ledger） | 无缺口（若给 ledger/stats 加设置入口反而违背其 F-06） |
| todo | 列表页 appbar 右侧「设置」（`prototype/index.html:11449` `__M_TODO__.openSettings()`） | `todo/index.wxml:14` `topbar-btn bindtap="onGoSettings"` + `todo/index.js:495` | 无缺口 |
| expiry | settings 入口=模块 tabbar settings tab（`prototype/index.html:3124`）+ 添加页「识别与录入设置」（`:3868`） | `custom-tab-bar/index.js:46` `navigateTo settings?focus=expiry`（自绘底栏，app.json 无 tabBar 块〔gate-4 A1 断言〕） | 无缺口 |
| kit | 原型**无** kit 设置入口（全文件 `__MODULE_SETTINGS__.enter('kit')` 0 命中；kit 无模块设置组） | `kit/index.wxml` 无设置入口 | 与原型一致，无缺口 |
| weight | 首页（`:12597`）+ 趋势（`:12384`）两处顶栏设置 | 首页 `weight/index.wxml:12` + 趋势（本次修复） | 修复后无缺口 |

结论：weight 趋势页是全仓唯一「原型顶栏定义了设置入口而生产缺失」的实例（因 weight 独有 AC-14/17 强制「趋势来源」链路），本次修复后全仓对齐。

### f. 工作区③文档未被修复席触碰 —— 旁证一致，diff 级未验证

- 本席无 Bash，无法执行 `git status`/`git diff` 做逐一对照（见限制声明）。
- 间接证据：`docs/testing/**/*.md` 修改时间序列中最新一组为③测试周期自身产物（`TEST-project-20261115-01/state.md`、`verdict-20261115.md`、round-2 结果、缺陷单），无修复轮新增③文档迹象；`docs/requirements/WORKING-CONTEXT.md` 含②修复周期状态（:5-8），但其中记录的是主理人派发/核验行为（含本席派发记录「席位2/3 复核派发运行中」），属主理人更新而非修复席越权；缺陷单 `E2E-BUG-weight-001.md` 的 B 区「②BUG映射及状态：未转交（待用户）」仍为待转交态，与「修复席不碰③文档」相容。
- 该项按「未验证（git 级）+ 旁证无异常」登记，不据此单独放行。

## 六闸证据抽查（数字一致性）

| 闸 | 声明 | 证据 | 判定 |
|---|---|---|---|
| gate-1 npm test | 693/693 | `gate-1-npm-test.txt:4181-4186`：`# tests 693 / # pass 693 / # fail 0 / # cancelled 0 / # skipped 0` | ✔ |
| gate-2 selfcheck | 全部自检通过 | `gate-2-selfcheck.txt:365`「✅ 全部自检通过」 | ✔ |
| gate-4 minicheck | 188 项、未弱化 | `gate-4-minicheck.txt:328`「✅ 小程序守卫全部通过」+ `:325` r31〔DoD 103〕断言在列 | ✔ |
| gate-5 mutation | 661/661 抓到 | `gate-5-mutation-check.txt:6`「变异 661 条」+ `:2159-2160`「抓到 661 条 \| 漏网 0 条」 | ✔ |
| gate-0/3/6 | — | 未逐行抽查（派发要求抽查数字一致性即可；以 1/2/4/5 为主证） | 未验证（非缺陷） |

## 问题清单

**🔴 阻塞：无。🟡 建议：无。**

- 💭 **R-C-001**｜位置：`miniprogram/pages/weight/stats.js:487-490`（`onSettings`）｜现象：`wx.navigateTo` 无防重入/节流，极快速双击理论上可压两层设置页（后到者报错或栈+2）｜依据：与全仓既有 navigateTo 入口先例一致（`todo/index.js:495` `onGoSettings`、`stats.js:470/477` `onViewAllRecords`/`onAdd` 等均无防重入），**非本次修复引入的新问题类别**，且③实测与模拟器回归未复现｜影响：极低频体验边缘，页面栈上限 10 有兜底｜建议：如后续统一加防重入，全仓一并处理，不单独改本页。
- 💭 **R-C-002**｜位置：`stats.wxml:11`、`stats.wxss:9` 注释锚「§14.4」｜现象：该锚的实际权威文本在 expiry 历史 PRD 快照（`docs/requirements/expiry/history/snapshots/r24-20261023-0339/docs/PRD.md:2526` §14.4 清单，`:2636/:2639` 即 sticky→fixed+padding-top 条目），当前生效需求树（六模块分册）无 PRD.md｜依据：引用**内容属实**（我已核到原文行），且全仓注释同款引用是既有惯例（`app.js:117`、`app.wxss:4`、`pages/add/index.js` 多处；第四/五闸守卫亦以 §14.4 为锚）｜影响：仅注释可追溯性，不影响行为；history 快照若清理则锚悬空｜建议：无（维持全仓惯例；如未来统一重锚，随工程文档任务处理）。
- 💭 **R-C-003**｜（验证限制登记，非缺陷）｜d 项「仅数字未动散文」与 f 项「③文档未触碰」均需 git diff/status 级证据，本席无 Bash 工具无法执行；现有静态旁证（数字一致+无 690 残留+r31 守卫实跑通过+主理人核验记录）方向一致，但不冒充 diff 级确证｜建议：主理人在提交流程中以 `git diff --stat`/`git status` 复核一次即可闭环。

## 审查限制声明（未验证范围）

1. 未运行微信开发者工具/模拟器/真机：AC-14/17 的「同实例返回、rangeKey 仍 90、scrollTop 恢复、数值重算」动态行为采信③run20261115-04 对恢复机制本体的实测（缺陷单 A.2 附）+ 本次静态走查链路完整性；新入口的真实点击回归属③预定选集（weight-007 原路径等），尚未执行。
2. 未执行 git 命令（本席无 Bash）：工作区 diff 范围、未跟踪文件、③文档触碰均未做 git 级核验，见 R-C-003 与 f 项。
3. 六闸中 gate-0/3/6 未逐行抽查；「settings/index.js 未改」为功能面+调用面推断，无 diff 级证明。
4. 本报告为静态代码走查+文档对照+既有实测/闸门证据采信的复核结论，不等于运行验证通过。

—— 正确性审查员「挑得细」 · 2026-11-16
