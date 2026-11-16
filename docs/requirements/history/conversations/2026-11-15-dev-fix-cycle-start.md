# C-017 · ②缺陷修复周期启动：DEV-fix-20261115-01（2026-11-15，Asia/Shanghai）

## 用户原话与授权

- 用户 2026-11-15 发起 `/fused-mp-dev-team 修复测试发现的问题`。
- 授权内容=执行③ TEST-project-20261115-01 裁决报告「转交清单」第①项：**E2E-BUG-weight-001 → ②修复**，修复后交接③按预定选集回归复裁（verdict-20261115.md「复裁条件」节）。
- 登记决定 **D-215**（启动②缺陷修复周期，cycle-id `DEV-fix-20261115-01`）。
- 并发预算：**已答 N=6**（用户 2026-11-16 于续接会话 sess_01178381-dd43-466d-bda9-6d0d33c64cfd 答复「并发设置为6」）；子代理上限 5；任务树根=DEV-fix-20261115-01；2026-11-16 续跑资源复核=HEAD e848f53 未变/9420 无监听/无遗留 node 进程/开发者工具应用在跑。

## 输入核验（主理人，2026-11-15）

- 缺陷单：`docs/testing/bugs/E2E-BUG-weight-001.md`（A/B/C 区齐备，③主理人+裁决官署名）——预期/实际/环境/复现四要素+截图+原型行号锚齐备，满足缺陷入口最小输入。
- 预期依据：①weight 需求 AC **F-07-AC-14/17** + ①批准原型 `prototype/index.html:12384`（趋势视图顶栏 `<span class="title">趋势</span><button class="text-action" onclick="__M_WEIGHT__.openSettings()">设置</button>`，2026-11-06-4 修订1）；需求=六模块需求 2026-11-06-3。
- ③裁决：verdict=不通过（窄口径），唯一原因=本缺陷；复裁条件=②修复交接（改动文件/影响面/关联②TC/新基线 fix_attempt_id）→ ③按预定选集回归（weight-007 原路径+weight-002/004+冒烟 weight-001+project-014）PASS → 复裁预期通过。

## 源码预定位（主理人只读核验，2026-11-15）

- `miniprogram/pages/weight/stats.wxml` 全文（109 行）无任何设置入口/无顶栏——缺陷属实（③ run04 渲染 wxml「设置」0 命中一致）。
- 恢复机制在且有效：`stats.js:484` `saveScroll()` / `stats.js:493` `restoreScroll()`（onHide stats.js:199 保存、onShow stats.js:190 恢复）；③实测同实例往返 scrollTop 原样恢复。身高/单位重算正常（onShow → render 重读 settings）。
- 生产先例（修复可循模式）：模块首页 topbar——`pages/weight/index.wxml:12` `<view class="topbar-btn" bindtap="onSettings">` → `index.js:337` `wx.navigateTo({url:"/pages/settings/index?focus=weight"})`；设置中心 `pages/settings/index.js:128` 支持 `?focus=weight`（IF-project-02，未知值落默认组不报错）。
- ②单测盲区确认：`miniprogram/tests/t-weight-001-pages.test.js` 头注「F-07-AC-14/16/17/19：设置往返保留滚动」仅覆盖首页来源；趋势来源用例缺失（与 credit-audit-20261115.md 第三节登记一致）→ 修复时补「趋势→设置」来源用例。
- i18n：`weight-data.js` `home.settingsEntry="设置"` 已存在（可评估复用或按 ns 惯例新增 stats/list 级键）；todo 首页用 `L.list.settingsEntry`（todo-data.js:122）——键位归属由执行席按 ns 惯例定，主理人不预设。

## 风险路由（主理人预判，待开发影响分析确认）

- **轻量**：局部 UI 入口+导航接线（stats 页 wxml/js/wxss ± i18n 一键）+ 单测补例；无数据/鉴权/资金/契约/共享层改动；行为边界清楚（③已验恢复机制与重算本体有效）。
- 轻量路径：对应原维度审查员技术复核（源码行为=正确性「挑得细」）+ 新增用例测试有效性复核（「疑得深」）+ ②QA 回归；**省评审官**，沿 BUG-ID 记录闭环（review.md「低风险变更与缺陷轻量路径」）。执行中发现更高风险立即升标准路径，同 cycle 续用。

## 资源盘点（2026-11-15 定点，主理人）

- Docker：daemon 未运行（`docker ps` 连接失败）；本项目零后端（D-010），验证链路=npm 单测+开发者工具模拟器，Docker 不适用。
- 微信开发者工具：应用进程在跑（未 quit）；项目窗口已关；**9420 当前无监听**（lsof 实测；与 C-016 收口时点「9420 LISTEN」不同——开窗后重核再交接给 QA）。
- `wechatide` CLI：`/usr/local/bin/wechatide` 存在；clientName=ZCode、loginExpired=false、cliTokenRequired=false（C-016 登记，派 QA 时沿用并现场复核）。
- node 构建/测试进程：无遗留。
- Git：HEAD `e848f53`；工作区含③测试文档未提交改动（`docs/testing/**` 新建+重命名、`docs/requirements/WORKING-CONTEXT.md` M、`conversations/2026-11-15-test-cycle-start.md`）——属③/用户，**②提交逐文件避开**。
- 包版本：fused-mp-dev-team SKILL.md 无版本字段（2026-11-15 自包根直读；本会话已读 orchestration/concurrency/runtime/review/testing/delivery/wechatide/dispatch-brief）。

## 派发简报底稿（并发答复后即派，届时按答复更新并发字段）

- 席位1 mini-frontend「跑得顺」（fused-mp-dev-mini-frontend）：修复 E2E-BUG-weight-001——stats 页补「设置」入口（形态对齐①原型趋势顶栏 text-action 与生产 topbar 先例，具体布局自评）→ `onSettings` 接 `/pages/settings/index?focus=weight`；同批补 `t-weight-001-pages.test.js`「趋势→设置」来源用例（断言入口在、导航 URL 对、onHide/onShow 链路挂接）；自查 minicheck 锚点是否需重锚（**重锚不弱化**，副本杀死验证）+ 六闸实跑留证（npm test / selfcheck / dod_coverage / minicheck / mutation-precheck / verify-optimize）；回执含 IS_PASS、diff 清单、锚点处置、证据路径。可写：`miniprogram/pages/weight/stats.*`、`miniprogram/i18n/weight-data.js`（如需）、`miniprogram/tests/t-weight-001-pages.test.js`、`docs/development/project/tests/DEV-fix-20261115-01/`（证据）、`tools/`（仅锚点重锚需要时）；源码其余只读。
- 席位2 正确性审查员「挑得细」：对修复 diff 技术复核（AC F-07-AC-14/17 对照、①原型形态、导航接线正确性、无关联问题）；报告落 `docs/development/project/reviews/DEV-fix-20261115-01/recheck-1-correct.md`。
- 席位3 测试有效性审查员「疑得深」：新用例有效性复核（断言是否真能抓住「入口缺失」类回归、期望值独立手算、红例验证）；报告落同目录 `recheck-1-testing.md`。
- 席位4 QA「测得全」：模拟器真实点击回归——开项目窗口（重核 9420）→ 趋势页选 90 天窗口+滚动 → 经**新入口**进设置（focus=weight）→ 改身高/单位 → 返回 → 断言同实例/rangeKey 仍 90/scrollTop 恢复/数值重算/历史记录逐字不变 + console 零 error；核六闸证据与 npm test 全量；证据落 `docs/development/project/tests/DEV-fix-20261115-01/qa/`。GUI 单席独占，用毕交回主理人（窗口保留关闭与否按③复裁需要定）。
- 主理人：核验 diff+U+FFFD 扫描（子代理写盘后必扫）→ 提交（唯一提交人，仅②文件，不 push）→ 更新 WORKING-CONTEXT/台账 → 写②修复交接（改动文件/影响面/关联②TC/新基线 fix_attempt_id=DEV-fix-20261115-01-R1）→ 报告用户转③复裁。

## 待答与可恢复位置

- 待答：并发预算 N（问题已发）。答复后从「席位1 派发」起跑。
- 可恢复位置：本文件 + WORKING-CONTEXT C-017 节；③侧状态链（open→handed-off 等）由③在复裁时更新，②不代改。

## 执行记录（2026-11-16 续跑会话，并发 N=6 已答）

1. **席位1 mini-frontend（跑得顺）完成**：IS_PASS=是。改动=stats.wxml（状态分支外常驻 fixed 顶栏+`stats-topbar-btn`）+stats.js（`onSettings()`=saveScroll+navigateTo `?focus=weight`）+stats.wxss（44px px 热区/不透明/.page.stats-page padding-top:56px）+weight-data.js（`stats.settingsEntry`，按页各存一份惯例）+t-weight-001-pages.test.js（+3 用例+修 wx 桩 scrollOffset 回调洞+4 转红实验留证）。六闸绿：npm test 693/693（+3）、selfcheck 272、dod 阻塞 0、minicheck 188（未弱化）、变异 661/661 抓到/漏网 0/失配 0、verify-optimize 28。证据 `docs/development/project/tests/DEV-fix-20261115-01/`（gate-0~6+red-test 11 日志+EVIDENCE-INDEX）。
2. **越权改动 2 处裁定采纳**：README.md 与 docs/requirements/handoff.md 各 2 处 690→693 数字同步（DoD 103 守卫驱动、`tools/sync_docnums.js --check` 确认仅此 4 处、仅数字未动散文；上周期 8e2ab07 同模式）。主理人 git diff 逐行核对属实。
3. **主理人核验**：diff 与回执一致；U+FFFD 扫描 7 文件 0 命中+Python 严格解码全过（iconv 报错=macOS ioctl 怪癖非内容问题）。
4. **席位2 正确性复核（挑得细）PASS**：0 阻塞/0 建议/3 💭（R-C-001 onSettings 无防重入=全仓先例同款不阻塞；R-C-002 §14.4 锚在 expiry 历史 PRD 快照=可追溯性提示；R-C-003 git 级复核归主理人=提交前 diff --stat 终核）。6 条设计声明全核实（todo onGoSettings 先例真实同款、对比度复算 12.20:1、z-index 20 无冲突、ledger stats 无入口是 F-06:21/24 需求明令→**weight 趋势页为全仓唯一该类缺口，修复后全仓对齐**）。报告 `reviews/DEV-fix-20261115-01/recheck-1-correct.md`。
5. **席位3 测试有效性复核（疑得深）PASS**：0 阻塞/0 建议/4 💭（R-T-001 red-test.sh 注释措辞+无 set -e；R-T-002 t-todo 手工塞 savedScrollTop/t-ledger/t-expiry 桩仍丢回调=同款既有盲区非本次引入；R-T-003 闸 5 时间戳早于闸 1、661 为守卫锚点变异无新增代码专属锚；R-T-004「挪进状态分支」未单独红例+indexOf 脆断性）。实跑单文件 31/31 绿；六闸数字抽查全对上。报告 `reviews/DEV-fix-20261115-01/recheck-1-testing.md`。
6. **席位4 QA（测得全）派发运行中**：模拟器真实点击回归（90 天窗口+滚动→新入口→改身高/单位→返回恢复断言+4 截图读图视觉对照+console 零 error+同页族冒烟+npm test 独立跑+数据恢复③基线+关窗）。GUI 单席独占。
7. 待办：QA 回传 → 主理人 git diff --stat 终核（R-C-003）→ 提交（仅②文件：miniprogram 5 文件+README+handoff.md+tests/+reviews/DEV-fix-20261115-01/+本会话记录；WORKING-CONTEXT C-017 节如可块级拆分则部分暂存，否则留未提交说明）→ ②修复交接 → 报告用户转③复裁。
8. **席位4 QA（测得全）PASS**（2026-11-16）：模拟器真实点击回归 12/12 TC、0 FAIL/0 BLOCKED——原反例复现通过（90 天+scrollTop 120 状态 tap 新入口→focus=weight）；返回同实例（pageId 19 不变）、rangeKey 90 保持、scrollTop 120 精确恢复、数值按 175/斤重算与独立手算吻合、15 条历史逐字段 EXACT MATCH、console 零 error、同页族冒烟不回归；视觉 5 截图实读全过；独立 npm test 693/693；storage 三键写回③基线逐字节 ALL MATCH、E2EQ- 种子清除、窗口已关（应用保留）GUI 已释放。证据 tests/DEV-fix-20261115-01/qa/。工具边界 3 条入测试记录（overview 双卡选择器不可区分→simulator_open_page 替代；--wait-for-selector 跨页超时误报→sleep+查页；[data-key=...] 可用唯一）。
9. **主理人收口**（2026-11-16）：QA/review 产物 U+FFFD 扫描 0 命中+严格解码过；修复交接 fix-handoff.md 定稿（QA 结果回填）；提交=pathspec 限定②文件（miniprogram 5 文件+README+handoff.md+decisions.md〔D-215〕+conversations/2026-11-15-dev-fix-cycle-start.md+tests/+reviews/DEV-fix-20261115-01/），**避开**③暂存重命名（docs/testing R 条目）与 WORKING-CONTEXT（混含③ C-016/产物表改动，留工作区随③批次由用户提交）；不 push。提交哈希回填 WORKING-CONTEXT C-017。
10. **周期终态**：轻量路径四环闭合（修复→双维复核 PASS→QA 回归 PASS→提交），E2E-BUG-weight-001 ②侧闭环；💭提示项 7 条（R-C-001~003/R-T-001~004）移交下一周期清单（重点 R-T-002：其余测试文件同款桩盲区）。**待用户：转③复裁。**
11. **③回归+复裁通过 → ②行政关单完成（2026-11-16，用户经③转交单发起）**：③回归 run 20261116-01（regress-1 轮，results-mini-20261116-01.md）回归选集 5 TC 全 PASS/必需断言 24/24/零新增缺陷——weight-007 A~D 以新顶栏入口实测（同实例 pageId 13 不变/rangeKey 90 保持/scrollTop 120 逐像素恢复/重算与独立手算逐项吻合/历史 12 条 EXACT MATCH/console 0 error）；③周期复裁 verdict=通过（verdict-20261116-reverdict.md：66 TC=PASS 66/FAIL 0、AC 104/104、P0 21/21、P1 32/32、未解决产品缺陷 0）。**②关单核对（主理人）**：自家记录（fix_attempt_id=DEV-fix-20261115-01-R1/提交 f58189c=HEAD 49 文件实核/六闸+双维复核+QA 回归证据在库）与③档案（E2E-BUG-weight-001.md 状态=regressed、整链 closed=否待②回执）逐项一致 → **周期 CLOSED（D-215 全链闭环）**；回执已交用户，③侧唯一待办=登记整链 closed（③文件②不代改）。随关单收口三件：① `*-final.txt` 勘误=tests/DEV-project-20261113-01/README.md 机械加注（wf3-verdict SUGGEST-4 勘误裁决+③ credit-audit §三.1 同指；注：③转交单把目录笔写为 DEV-fix-20261115-01，实为其 credit-audit 所指 DEV-project-20261113-01）；② 观察项 OBS-1（待①口径）/OBS-2 确认/OBS-13/OBS-14+OBS-R1-04+💭7 条并入 handoff-dev §四；③ fix-handoff.md 补 §七 关单记录。提交=docs(②) 关单 commit（仅②文件；WORKING-CONTEXT 留工作区随③批次由用户提交）。
