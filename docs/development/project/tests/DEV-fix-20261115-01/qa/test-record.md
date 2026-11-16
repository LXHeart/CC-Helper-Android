# DEV-fix-20261115-01 验证执行 qa-regression-R1（E2E-BUG-weight-001 修复回归）

日期/执行人：2026-11-16 / ②QA 测得全　阶段：缺陷修复回归（fix_attempt_id=DEV-fix-20261115-01-R1）
代码基线：`miniprogram/` 工作区未提交修复（stats.js/stats.wxml/stats.wxss/i18n/weight-data.js/t-weight-001-pages.test.js；git diff 实测 9 文件，HEAD=`e848f53` 基础上叠加）　需求/契约/测试版本：六模块需求 2026-11-06-3、D-215/D-210/D-213、测试资产三件套 v1.0　环境：本机 macOS（darwin 27.0.0 arm64）+ 微信开发者工具模拟器（直用 `miniprogram/` 工程，CLI skill-call 入口，SDKVersion 3.18.0 / iPhone 12/13 (Pro) 390×844 / pixelRatio 3）
Mock/模拟器/真机/真实外部链路边界：全部为**模拟器真实运行态**（wechatide CLI v0.3.11，clientName=ZCode，`check_wechatide_status` 实测 loginExpired=false / versionRelation=equal / cliTokenRequired=false）；无 Mock、无真机、无外部链路（本 AC 不涉及）；storage 种子/恢复用 `wx.setStorageSync`（经 automation_evaluate，③同款授权夹具，授权=state.authorization_ref「wx storage 写入」，已恢复基线并逐字节比对）
选取范围及依据：缺陷 E2E-BUG-weight-001（P1）修复回归——原反例主链路（趋势页缺设置入口 → F-07-AC-14/17 来源链路不可达）+ 同 diff 影响面冒烟（趋势窗口切换 / 首页→趋势 / 首页设置入口原路径）+ 六闸证据核对与 npm test 独立跑；视觉证据关联本次新增 view（stats 顶栏）
前置模块验证/视觉对照记录：双维复核（正确性+测试有效性）PASS（评审席）；修复席红/绿证据 `../red-test/`（00~05 共 10 个 log）；六闸证据 `../gate-{0..6}`

## AC / 缺陷预期回链

| AC-ID/缺陷预期 | TC-ID | 要求的方法/环境 | 实际方法/环境 | 命令或步骤、预期/实际 | 证据路径 | 结果 | 限制/解除条件 |
|---|---|---|---|---|---|---|---|
| E2E-BUG-weight-001 原反例：趋势页有常驻顶栏设置入口 | TC-weight-fix-01 | 手工/模拟器真实点击 | CLI `automation_element_action tap .stats-topbar-btn`（趋势页 90 天、已滚动 scrollTop=120 状态下） | 预期：落统一设置中心且 focus=weight；实际：`pages/settings/index?focus=weight`（pageId 21，query 可见 focus=weight） | screenshots/A-stats-scrolled-topbar.png、B-settings-focus-weight.png；step3 记录本文表下注 | PASS | 模拟器边界（真机不在本轮范围） |
| F-07-AC-14a：身高输入完整可编辑、错误不吞字（本次修复相关路径=真实 UI 输入链路可用） | TC-weight-fix-02 | 手工输入 | CLI element `input .num-input --value 175`（真实 bindinput）→ tap `.sec-btn` 保存 | 预期：heightText=175 且落盘；实际：页面 heightText="175"、storage `weightSettings.heightCm=175` | B2-weight-settings-175-jin.png | PASS | 负向越界用例为②单测既有覆盖（t-weight 套件 693 内），本轮回归聚焦原反例链路 |
| F-07-AC-14b：返回 90 天原位置且重算 | TC-weight-fix-03 | 手工/模拟器 | 种子（12 条 E2EQ-wt90-01..12 跨 2026-08-20~11-16 + 基线 3 条=15 条，heightCm 170/kg 起步）→ 冷重启 → 90 天窗口 → 滚动 120 → 顶栏设置 → 改 175/斤 → navigateBack×2（同一导航栈机制，等价用户按返回） | 预期：同实例回趋势页、rangeKey=90、scrollTop=120、数值按 175/斤重算；实际：pageId 19 不变（同实例硬证据）、rangeKey="90"、scrollTop=120、当前体重 134.6 斤（手算 67300g/500=134.6 ✔）、较上次 -1.4 斤 ✔、MA7 135.2 斤（手算 67586g/500=135.2 ✔）、区间变化(近90天) -5.4 斤（手算 -2700g/500 ✔）、BMI 22（手算 67.3/(1.75²)=21.98→22.0 ✔）、Y 轴「体重(斤)」、X 轴 8 月 20 日~11 月 16 日 | step3-return-state.json、C-stats-restored-after-settings.png（与 A 同滚动姿态对照） | PASS | BMI 显示 "22"（String(22.0) 格式）为既有格式化行为，数值正确，非本次缺陷范围 |
| F-07-AC-14c：历史记录不变 | TC-weight-fix-04 | 静态核对+读回比对 | storage 读回 weights 数组与种子快照逐字段比对 | 预期/实际：15 条逐字段 EXACT MATCH=true（基线 3 条 + E2EQ- 12 条，含 id/weightG/unit/date/note/source/edited/rawText/createdAt 全字段） | step3-storage-weights.json、seed-main-key.json | PASS | — |
| F-07-AC-17：趋势进设置中心→返回回原来源/窗口/滚动；不跳 expiry | TC-weight-fix-05 | 手工/模拟器 | 同 TC-weight-fix-03 链路；返回后读 route/rangeKey/scrollTop/页面栈 | 预期：回趋势页（非 expiry/overview）；实际：route=pages/weight/stats、rangeKey="90"、scrollTop=120、focus=weight 的设置中心在返回链路中保留（第一次 back 落 settings/index?focus=weight） | step3-return-state.json、C 截图 | PASS | — |
| 顶栏视觉（修复席请求的视觉对照点） | TC-weight-fix-06 | 手工读图 | simulator_screenshot ×4 后实际 Read 读图核验 | A：顶栏在、右上「设置」text-action 形态、不透明无透字、页面已滚动 ✔；B：设置中心瘦了么分组选中 ✔；B2：身高 175cm、斤选中 ✔；C：恢复态+顶栏仍在 ✔；D：滚动到底（scrollTop 290.5 钳制值）+顶栏仍固定 ✔ | screenshots/A、B、B2、C、D 共 5 张 png | PASS | 模拟器截图（608×1316），非真机 |
| console 零 error | TC-weight-fix-07 | 自动取证 | `get_simulator_console --command 'grep -i error'` + `grep -n .` 全量 | 预期：无 error；实际：error 过滤空、全量仅 2 行系统信息（WeChatLib 3.18.0 / Lazy code loading），与③ smoke 基线一致 | console-grep-error.txt、console-full.txt | PASS | 无匹配≠无日志，已取全量复核 |
| 同页族冒烟①：窗口切换 | TC-weight-fix-08 | 手工/模拟器真实点击 | tap `.range[data-key="30"]` / `[data-key="all"]` | 预期：窗口与统计随之变化；实际：30 天=9 次/-1.4 斤/X 轴 10-19~11-16（手算吻合）、全部=15 次/-5.4 斤/X 轴 8-20~11-16 ✔ | 本表执行记录（evaluate 读数） | PASS | — |
| 同页族冒烟②：从首页进趋势页 | TC-weight-fix-09 | 手工/模拟器真实点击 | weight/index tap `.card-more`（「查看趋势」）→ stats | 预期：到达趋势页；实际：pageId 19 / pages/weight/stats / title 趋势 ✔ | 本表执行记录 | PASS | — |
| 同页族冒烟③：首页设置入口（原路径）不回归 | TC-weight-fix-10 | 手工/模拟器真实点击 | weight/index tap `.topbar-btn`（「设置」） | 预期：落设置中心 focus=weight；实际：pages/settings/index?focus=weight、focus="weight"、showWeight=true ✔ | 本表执行记录 | PASS | — |
| 六闸证据核对（不重跑） | TC-weight-fix-11 | 静态核对 | 抽查 gate-{1,4,5} 数字与回执比对 | gate-1：tests 693/pass 693/fail 0 ✔；gate-4：✓ 检查项 188 条、守卫全部通过 ✔；gate-5：变异 661/抓到 661/漏网 0、GATE5_EXIT=0 ✔ | ../gate-1-npm-test.txt、../gate-4-minicheck.txt、../gate-5-mutation-check.txt | PASS | 静态核对（引用原证据，未重跑重闸） |
| npm test 独立跑 | TC-weight-fix-12 | 自动执行 | `npm test`（node --test，零依赖，串行） | 预期/实际：exit=0、693/693 pass、0 fail/0 skipped | qa-npm-test-independent.txt | PASS | — |

注：TC-weight-fix-01/03 中「落设置中心 focus=weight」的读取证据=automation_runtime_info currentPage（query 可见）+ evaluate 读 `data.focus="weight"`/`groups weight:on`（截图 B 同状态）。

## 改动覆盖

| 改动文件/行为（同因组） | 对应TC/方法及选取依据 | 当前版本实际结果/原始证据 | 缺口或有据N/A |
|---|---|---|---|
| stats.wxml 新增 `.stats-topbar`+`.stats-topbar-btn`（bindtap onSettings） | TC-weight-fix-01/06 手工+读图（缺陷原反例=入口缺失） | 入口可达且视觉合规：A/D 截图读图 PASS | 无 |
| stats.wxss fixed 顶栏 44px/#f5f0e8/热区 44px/`.page.stats-page` padding-top:56px | TC-weight-fix-06 读图（不透明、不透字、滚动到底仍固定） | A/C/D 读图 PASS；minicheck UX-A-05 热区断言在 gate-4 全过 | 无 |
| stats.js `onSettings()`=saveScroll+navigateTo("?focus=weight") | TC-weight-fix-03/05 手工链路（saveScroll/restoreScroll 机制③已验有效，失效点=入口） | 同实例（pageId 19 不变）、rangeKey=90、scrollTop=120 精确恢复 | 无 |
| i18n/weight-data.js `stats.settingsEntry:"设置"` | TC-weight-fix-01（text action 实测「设置」） | element text 实测="设置" | 无 |
| tests/t-weight-001-pages.test.js 新增趋势来源用例（+110 行） | TC-weight-fix-12（npm test 全量含新用例） | 693/693 pass（独立跑）；修复席红/绿证据 ../red-test/ | 无 |
| docs（README/WORKING-CONTEXT/handoff/decisions 等） | 有据 N/A：纯文档，无运行时行为 | 评估人=QA；依据=git diff 仅说明性变更 | N/A |

预期迁移：不适用（无预期翻转/断言弱化；修复席新增用例为纯新增红→绿）。

## 缺陷台账

| BUG-ID | 现象/复现依据 | 源码/测试/契约/环境归属 | 责任人 | 关联R/AD-ID | 修复基线 | 回归结果/证据 | 当前状态 |
|---|---|---|---|---|---|---|---|
| E2E-BUG-weight-001 | 趋势页缺①原型设置入口→F-07-AC-14/17 来源链路不可达（③ verdict 转交） | miniprogram/pages/weight/stats.* 源码 | ②开发席（已修） | D-215 | fix_attempt_id=DEV-fix-20261115-01-R1（工作区未提交） | TC-weight-fix-01/03/05 全 PASS（本记录） | 已修复，回归 PASS（待③按预定选集复裁） |

本轮新缺陷：无（未发现产品问题；环境问题 1 条已绕过并记录，见下）。

## 当前结论

- PASS/FAIL/BLOCKED/NOT-RUN/N/A 数量：PASS 12 / FAIL 0 / BLOCKED 0 / NOT-RUN 0 / N/A 1（纯文档组，有据）
- 修复尝试与失败归属：fix_attempt_id=DEV-fix-20261115-01-R1，回归 PASS，无有效失败；原反例（趋势页无设置入口）修复后同链路复现通过（TC-weight-fix-01），原业务场景与影响面回归通过（TC-weight-fix-03/05/08/09/10）
- 计数归属：CR 内回归计入当前轮（R1），不另计联调修复回归次数
- 本次必需验证是否满足：是——本次回归范围（缺陷原反例+AC F-07-AC-14/17+同 diff 影响面冒烟+六闸核对+独立 npm test）全部 PASS
- 待复核旧证据：无新失效；③ TEST-project-20261115-01 对 F-07-AC-14/17 的原 FAIL 保留历史事实，复裁由③按预定选集执行（本席不代③复裁结论）
- 下一步：③ fused-mp-test-team 独立复裁（用户发起；复裁预期直接转「通过」，条件=本回归 PASS 已满足）；工作区修复代码由②开发席按流程收口，本席不碰源码

## 供下游引用的原始证据定位

- run-id / 执行人 / 开始结束时间（含时区）：qa-regression-R1 / ②QA 测得全 / 2026-11-16 13:18~13:47 +08:00（本机时钟）
- 源码基线 / 实际运行构建 / 构建核查依据：源码=`miniprogram/` 工作区（未提交修复，diff 见 git status）；运行构建=模拟器编译工作区代码（simulator_refresh 冷启动 ×3：种子前/种子后/恢复后，`automation_runtime_info` 确认各次当前页）；核查依据=refresh 后实测页面数据（15 条/90 天窗口数据与独立手算一致）
- 预期来源：F-07-AC-14/17 需求原文（docs/requirements/weight/requirements/F-07-设置与工具入口.md:76/84）+ 独立手算（BMI 67.3/1.75²=21.98→22.0；MA7=473100/7=67586g；区间变化 ±2700g；窗口 9/15 条），不调用被测代码生成 expected
- 原缺陷复现：修前真实失败=③ verdict 转交（趋势页无设置入口，red-test/01-red-A-no-entry.log 为修复席红例）；修后同复现=本记录 TC-weight-fix-01（入口可达）；原业务场景回归=TC-weight-fix-03/05
- 原始证据完整性：截图 5 张（A/B/B2/C/D，608×1316，均已实际读图）；console 两份（error 过滤+全量 2 行）；storage 快照 5 份（seed 前/seed 后/返回后/恢复后/种子文件）；断言读数 2 份 JSON；全部路径见本文件同目录
- 真实交互时点（UI 适用）：入口触发=真实 tap（.card-more/.stats-topbar-btn/.row.tap/.num-input input/.sec-btn/.seg-i/.range/.topbar-btn）；无平台弹窗确认环节；设置保存后同一业务对象新读=storage weightSettings 读回（175/jin）；返回=navigateBack（与导航栏返回同一导航栈机制）；测试替身不能替代的部分=真机表现/真实微信授权（本 AC 不涉及）
- 冻结边界：本目录证据为本次运行最终段（seed→主链路→冒烟→恢复→关窗顺序执行，时间戳见各文件）；console 为活动流，已在收尾前取段，之后冷重启产生的新日志不属于本 run
- 工具边界记录（供简报复用）：①overview 页「查看体重 →」入口因两张同 class 卡（.ovcard.ovcard-sm）无法用 CLI 选择器区分（`:nth-child`/`:last-child` 不生效）且 miniprogram-automator 依赖的 9420 端口未监听 → 改用 `simulator_open_page` 直达 weight/index 作准备步骤（该段非本次 AC 待测链路；AC 关键交互全部真实点击）。②`automation_element_action` 跨页 `--wait-for-selector` 超时误报（tap stats 前等待下页 `.ranges` 超时但 tap 本身可成功）→ 采用 tap 后 sleep+currentPage 核实的等价方法。③属性选择器 `[data-key=...]` 可用且唯一，可作为多元素精确锁定手段。

## 切片交接（需要换席时先填）

不适用（本席已完成全部步骤并释放 GUI；无换席）。

- GUI/SDK/进程停止或释放回执：`close_project_window` success（winId s1）；应用进程未 quit（按任务书保留，③复裁自行开窗）；9420 无监听（实测 exit=1）
- 数据：storage 已恢复③基线并逐字节比对（三键 ALL MATCH=true，storage-full-after-restore.json）；E2EQ- 种子 12 条已清除（weights 回 3 条基线值）；冷重启后当前页=pages/overview/index（与基线冷启动一致）
