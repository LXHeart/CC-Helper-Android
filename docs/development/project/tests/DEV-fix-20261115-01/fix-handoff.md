# ②修复交接 · E2E-BUG-weight-001（DEV-fix-20261115-01-R1 → ③复裁）

- 周期：② DEV-fix-20261115-01（缺陷修复轮 R1）；fix_attempt_id=**DEV-fix-20261115-01-R1**
- 日期：2026-11-16（Asia/Shanghai）；授权 D-215；轻量路径（原维度技术复核+QA 回归，沿 BUG-ID 闭环，免评审官）
- 代码基线：修复前=HEAD `e848f53`（=③裁决基线、②交接 8e2ab07 同链）；修复后=本周期②提交（哈希由主理人提交后在 WORKING-CONTEXT C-017 回填并向用户报告；③核对 diff 用 `git diff e848f53..HEAD -- <文件清单>`）
- 消费方：③ TEST-project-20261115-01 复裁（verdict-20261115.md「复裁条件」节；回归选集=weight-007 原路径+weight-002/004+冒烟 weight-001+project-014）

## 一、改动文件（7 个，全部属本修复）

| 文件 | 改动 | 性质 |
|---|---|---|
| `miniprogram/pages/weight/stats.wxml` | 状态分支（loading/loadError/empty）之外补**常驻固定顶栏**：`<view class="stats-topbar"><view class="stats-topbar-btn" bindtap="onSettings">{{L.stats.settingsEntry}}</view></view>`；根容器类加 `stats-page` | UI 入口新增（缺陷本体） |
| `miniprogram/pages/weight/stats.js` | 新增 `onSettings()`：`this.saveScroll()` → `wx.navigateTo({url:"/pages/settings/index?focus=weight"})`（与首页 `index.js:337`、todo `onGoSettings` 同款先例） | 导航接线 |
| `miniprogram/pages/weight/stats.wxss` | `.stats-topbar`（fixed/top:0/z-index:20/44px/不透明 #f5f0e8）+`.stats-topbar-btn`（44px px 热区/#3d2537/28rpx/600）+`.page.stats-page{padding-top:56px}`（复合选择器压过 app.wxss `.page`） | 样式 |
| `miniprogram/i18n/weight-data.js` | `stats` ns 新增 `settingsEntry:"设置"`（按页各存一份惯例，与 home.retry/stats.retry 同构） | i18n |
| `miniprogram/tests/t-weight-001-pages.test.js` | 新增 3 用例（入口常驻/趋势→设置来源链路含 onHide 保存+onShow 恢复/落点 focus=weight）+**修 wx 桩**：`scrollOffset(cb)` 原丢回调→按真机语义回调+支持注入 scrollTop | 测试（补③登记的②盲区） |
| `README.md`、`docs/requirements/handoff.md` | 各 2 处 690→**693** 数字同步（DoD 103「文档声称值==实测值」守卫驱动；`tools/sync_docnums.js --check` 确认全仓仅此 4 处；仅数字未动散文） | 文档数字同步 |

**未动**：恢复机制本体（saveScroll stats.js:484/restoreScroll stats.js:493/onHide:199/onShow:190）、重算逻辑、设置中心（`?focus=weight` 复用 IF-project-02）、③/用户未提交文档（docs/testing/**、WORKING-CONTEXT.md、conversations/2026-11-15-test-cycle-start.md、decisions.md 的 D-215 hunk 除外）。

## 二、影响面自评

- **行为面**：仅 weight 趋势页新增入口与顶栏渲染；页面级滚动结构未变（无 scroll-view；saveScroll=selectViewport().scrollOffset、restore=wx.pageScrollTo，与文档流布局无关）；画布测量（select #statCv fields size）不受影响（顶栏只下移 44px 不改宽高）。
- **顶栏选型依据**：fixed 而非 sticky（PRD §14.4 明令禁 sticky；fixed+padding-top 为其推荐做法）；fixed 保证 AC F-07-AC-14「已滚动→设置」前置成立（行内顶栏会随内容滚走）。顶栏在加载/错误/空/有数据全状态渲染→离页前后布局一致→同一 scrollTop 对应同一屏内容。
- **关联问题排查结论（正确性复核）**：weight 趋势页是全仓唯一「原型定义设置入口但生产缺失」的页——ledger stats 无入口是 F-06:21/24 需求明令、todo index.wxml:14 有入口、expiry 走 custom-tab-bar focus=expiry、kit 原型本无。修复后全仓对齐，无同因扩测面。
- **测试基建连带修复**：wx 桩 scrollOffset 回调洞为既有测试基建缺陷（此前「保存链路」在单测里测不到）；新桩缺省 scrollTop=0 时与旧桩净效果等价，同文件 31 条全绿、其余 3 个测试文件桩独立未受影响。

## 三、关联②TC（改动→用例→结果）

| 改动 | TC（t-weight-001-pages.test.js） | 结果 |
|---|---|---|
| stats.wxml 入口+stats.js onSettings | 「E2E-BUG-weight-001 · 趋势页有设置入口且常驻」 | PASS（gate-1 ok 536） |
| onSettings 导航+onHide/onShow 链路 | 「E2E-BUG-weight-001 · 趋势→设置来源链路」（90 天/scrollTop 120 保存恢复/URL 逐字） | PASS（ok 537） |
| 设置中心 focus=weight 落点 | 「E2E-BUG-weight-001 · 落点分组正确」 | PASS（ok 538） |

## 四、验证证据（`docs/development/project/tests/DEV-fix-20261115-01/`）

- **六闸**（席位1 实跑）：gate-0 修复前 npm test 690/690 → gate-1 **693/693**（+3）→ gate-2 selfcheck 272 → gate-3 DoD 122 阻塞 0 → gate-4 minicheck **188 未弱化** → gate-5 变异 **661/661 抓到/漏网 0/失配 0** → gate-6 verify-optimize 28。EVIDENCE-INDEX.txt 索引。
- **转红实验**：red-test.sh+red-test/ 11 日志（A 删顶栏/B 改 URL/C 断 onHide 保存/D 断 onShow 恢复→4 条全转红再转绿，终态 cmp 逐字节一致）。
- **双维复核**：`docs/development/project/reviews/DEV-fix-20261115-01/recheck-1-correct.md`=**PASS**（0 阻塞/0 建议/3 💭：R-C-001 防重入全仓同款、R-C-002 §14.4 锚在历史快照、R-C-003 git 级复核归主理人）；`recheck-1-testing.md`=**PASS**（0 阻塞/0 建议/4 💭：R-T-001 red-test.sh 措辞/set -e、R-T-002 其余测试文件同款桩盲区、R-T-003 闸 5 时间戳、R-T-004 状态分支场景未单独红例）。
- **QA 回归**：`qa/`——**PASS**（2026-11-16 模拟器真实点击回归 12/12 TC PASS、0 FAIL/0 BLOCKED）：原反例复现通过（顶栏新入口 tap→focus=weight）；返回同实例（pageId 19 不变）+rangeKey 90 保持+scrollTop 120 精确恢复+数值按 175/斤重算（与独立手算吻合）+15 条历史逐字段 EXACT MATCH+console 零 error+同页族冒烟（30 天/全部/首页原路径不回归）；视觉 5 截图实读全过（顶栏不透明无透字、滚动到底仍固定）；独立实跑 npm test 693/693；storage 三键写回③基线逐字节 ALL MATCH、E2EQ- 种子已清、窗口已关（应用保留）、GUI 已释放（9420 无监听实测）。证据：qa/test-record.md + screenshots/×5 + 断言读数/storage 快照/console/qa-npm-test-independent.txt。

## 五、非阻塞提示项（💭，移交下一周期清单，不阻③复裁）

R-C-001（onSettings 无防重入，全仓 navigateTo 先例同款）；R-C-002（§14.4 注释锚在 expiry 历史 PRD 快照）；R-T-001（red-test.sh 注释措辞与 set -e）；**R-T-002（t-todo 手工塞 savedScrollTop、t-ledger/t-expiry 桩仍丢回调——同款保存链路既有盲区，建议下周期推广回调式桩）**；R-T-003（闸 5 时间戳早于闸 1，代码态同一性依声明）；R-T-004（「挪进状态分支」未单独红例+indexOf 脆断性）。

## 六、③复裁对照提示

- ③回归 weight-007 断言 A「原位置」判据以**新入口**（趋势页顶栏右上「设置」）实测；③种子法注意 T-38（storage 写盘后 simulator_refresh 冷重启才生效）。
- ③侧缺陷状态链 open→handed-off→fixing→ready-for-regression→regressed 由③更新；本交接即「fixing→ready-for-regression」的②侧输入。
- 修复不改变③已验事实（恢复机制/重算③ run04 实测有效），③可按原断言口径直接回归。

## 七、③复裁结果与②行政关单（2026-11-16，主理人登记；只追加不改上文）

- **③回归**：run **20261116-01**（regress-1 轮）回归选集 5 TC 全 PASS（weight-007 A~D 4/4〔A 的「原位置」判据以新顶栏入口实测：同实例 pageId=13 不变、rangeKey 90 保持、scrollTop 120 逐像素恢复、重算与独立手算逐项吻合、历史 12 条 EXACT MATCH〕+ weight-002/004 + 冒烟 weight-001 + project-014）、必需断言 24/24、零新增缺陷、console 0 error；证据 `docs/testing/cycles/TEST-project-20261115-01/rounds/regress-1/results-mini-20261116-01.md`。
- **③周期复裁**：verdict=**通过**（`verdict-20261116-reverdict.md`：66 TC=PASS 66/FAIL 0、AC 104/104、P0 21/21、P1 32/32、未解决产品缺陷 0；本缺陷 regressed 不再构成验收门禁阻塞）。
- **②关单核对（主理人）**：自家记录与③档案逐项一致——fix_attempt_id=DEV-fix-20261115-01-R1 ✔；提交 `f58189c`=当前 HEAD（49 文件：7 个修复文件+六闸证据+双维复核+QA 回归全套在库）✔；§一~§四 声明与③ diff 核对记载相符 ✔；③ bug 档 `E2E-BUG-weight-001.md` 状态=regressed、整链 closed=否（待②回执后由③登记）✔。
- **结论：DEV-fix-20261115-01 周期②侧 CLOSED（行政关单完成，授权 D-215 全链闭环）**。回执已交用户；③侧唯一待办=登记整链 closed（③文件②不代改）。💭 7 条与 OBS-R1-04 已随关单并入 `handoff-dev.md` §四下一周期清单。
