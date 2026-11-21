# E2E-BUG-weight-001：体重「趋势」页缺设置入口——AC 来源返回链路不可达、往返后趋势窗口/滚动丢失

分类：产品实现；状态：regressed（③状态链 open→handed-off→fixing→ready-for-regression→**regressed**，2026-11-16 ③回归 PASS；整链 closed 待②关单核对）
②BUG映射及状态：已转交并修复（② DEV-fix-20261115-01-R1，提交 f58189c，2026-11-16 修复交接=docs/development/project/tests/DEV-fix-20261115-01/fix-handoff.md）；③回归=**PASS**（run 20261116-01，weight-007 A~D 4/4：同实例 pageId 13 不变/rangeKey 90/scrollTop 120 精确恢复/重算与手算逐项吻合/历史 12 条 EXACT MATCH；回归选集 5 TC 全 PASS、必需断言 24/24、零新增缺陷）；整链closed：否（待②关单核对后主理人登记）
发现于：TEST-project-20261115-01 / round-1 / run 20261115-04 / attempt-1 / 小程序执行席「摸得着」/ 2026-11-15 13:3x-14:0x +08:00；关联TC：E2E-TC-weight-007（P1 必测，A~D 中 A 不成立，3/4）；CR线索：无（② t-weight-001 4.1~4.4 未覆盖趋势来源=证据边界，非 CR 遗留）

## A. 回流合规区（主理人据执行事实登记）

1. **依据**：①weight 需求 AC **F-07-AC-14/17**（「从体重首页/**趋势**进入设置中心 → 返回回原来源、趋势窗口和滚动」）+ ①批准原型 `prototype/index.html:12384`（趋势视图顶栏含 `<span class="title">趋势</span><button class="text-action" onclick="__M_WEIGHT__.openSettings()">设置</button>`，2026-11-06-4 修订1）；需求版本=六模块需求 2026-11-06-3。
2. **预期 vs 实际**：
   - 预期：趋势页（90 天窗口、已滚动）→ 经设置（改身高/单位）→ 返回回趋势页**同实例原位置**（窗口仍 90 天、scrollTop 保持）且数值按新设置重算。
   - 实际：`pages/weight/stats.wxml` **全文无设置入口/无顶栏**（渲染 wxml「设置」0 命中）→ AC 前提路径不可达；绕行路径（趋势→回首页→设置→返回→再进趋势）下趋势页为**新建实例**：`rangeKey` 90→**30**、scrollTop 120→**0**（窗口与滚动丢失）。
   - 附：重算本身正常（unit 斤/BMI 22.2/当前 136 斤/MA7 137.8 斤全按新身高重算 ✔）；恢复机制本身有效（同实例往返实测 scrollTop=100 原样恢复、rangeKey 保持 ✔）→ **缺陷定位=趋势页缺①原型已定义的入口（实现遗漏），非恢复逻辑失效**。
3. **环境**：源码 git HEAD e848f53（②交接基线 8e2ab07 同链）；微信开发者工具模拟器（SDKVersion 3.18.0、iPhone 12/13 390×844、9420）；测试资产=三件套 v1.0；种子=组 WT-H（12 条跨 90 天+heightCm 170）与 WT-I，E2ET- 前缀、已清理恢复基线；无 mock（真实导航/输入）。
4. **复现步骤与证据**：①进体重趋势页选 90 天窗口并滚动（scrollTop=120 实测）；②返回首页→点「设置」→设置中心 focus=weight→改身高 175→切单位斤→返回；③再进趋势页→实测 rangeKey=30、scrollTop=0（预期 90/原位置）。证据：`docs/testing/cycles/TEST-project-20261115-01/rounds/round-1/results-mini-20261115-04.md`（weight-007 行，A~D 逐断言）；截图 `screenshots/round-1/weight-007/attempt-1/`：`02-trends-after-settings-roundtrip.png`（往返后窗口回 30 天）、`03-trends-page-no-settings-entry.png`（趋势页无设置入口直接证据）；①原型对照 `prototype/index.html:12384`。已脱敏（无密钥/无个人数据）。

## B. 管理字段（主理人）

严重度 defect_severity：**P1**（功能不可用：①已定义入口缺失 → AC F-07-AC-14/17 趋势来源链路整体不可达；有替代绕过=首页可进设置，但该 AC 子路径无绕过可满足「返回回趋势窗口与滚动」）
独立处置优先级：高；置信度：**确认**（可稳定复现；实现/原型/AC 三方比对在案）；负责人：②（经用户转交）
延期/拒绝：无
风险接受：未获接受（P1 FAIL 阻塞验收门禁，延期也不改变）
回归：**已完成（2026-11-16 run=20261116-01，regress-01 小程序席执行）**：回归选集 5 TC 全 PASS——weight-007（A~D 4/4，A 以趋势页新顶栏入口实测）+weight-002（3/3）+weight-004（6/6）+冒烟 weight-001（6/6）+project-014（5/5）；必需断言 24/24、零新增缺陷、基线逐键 SHA 全等恢复；results=rounds/regress-1/results-mini-20261116-01.md
修复索引：fix_attempt_id=DEV-fix-20261115-01-R1（attempt_record_ref=docs/development/project/tests/DEV-fix-20261115-01/fix-handoff.md）；主理人 2026-11-16 核 diff e848f53..f58189c：代码 7 文件与交接声明一致（stats.wxml 常驻顶栏入口/stats.js onSettings=saveScroll+navigateTo ?focus=weight/stats.wxss fixed 顶栏/i18n settingsEntry/t-weight-001 +3 用例+wx 桩修复/README+handoff 数字同步 690→693），另有②证据目录、decisions.md D-215 hunk（+3，交接已声明）与②周期记录，与「未动」声明相符
升级：无（首次发现，state 升级计数表已登记）
扩测核查（主理人）：weight 模块采信候选 weight-006（目标草稿，t-weight-001 单测）断言不涉趋势入口，**不撤销**；kit 采信候选不涉；无共同依赖失效——②t-weight-001 的盲区仅「趋势来源」路径，其余证据面不受影响（依据=该单测证据范围与缺陷路径不相交）

## C. 修复与复测建议（裁决官「判得明」补，2026-11-15；建议与事实严格区分，A/B 已充分可转交）

**以下为事实判定（均有原证据锚，可复核）**

1. **问题摘要**：趋势页（`pages/weight/stats`）缺①批准原型 `prototype/index.html:12384` 已定义的顶栏「设置」入口，使 weight F-07-AC-14/17「从趋势进设置→返回回趋势页原窗口与原滚动」的来源路径整体不可达；绕行往返（趋势→回首页→设置→再进趋势）为新建实例，实测 `rangeKey` 90→30、scrollTop 120→0（run=20261115-04 weight-007 行 A~D 逐断言，截图 02/03）。
2. **定位事实**（有据）：① `pages/weight/stats.wxml` 无任何「设置」入口/无顶栏（run04 渲染 wxml「设置」0 命中；裁决官 2026-11-15 静态复核该文件仅第 91 行 BMI 注释出现「设置」二字，无按钮节点）；② 恢复机制本体存在且有效——`pages/weight/stats.js:484` `saveScroll()` / `stats.js:493` `restoreScroll()`（`onHide`〔stats.js:199〕保存、onShow 链路〔stats.js:190〕恢复），run04 同实例往返实测 scrollTop=100 原样恢复、rangeKey 保持；③ 身高/单位变更后的数值重算本身正常（BMI 22.2 等全按新设置重算）。即失效点是「入口缺失」（实现遗漏①原型已定义元素），**非恢复逻辑或重算逻辑失效**。根因的最终认定归②，③不代下结论。

**以下为建议（供②参考，不构成修复指令；②负责根因分析与修复设计，不受③推断约束）**

3. **修法建议（待②确定修法）**：沿用执行席事实性提示——①原型该入口绑定 `__M_WEIGHT__.openSettings()`，生产对应物即既有 saveScroll/restoreScroll 机制；若②按①原型形态在趋势页补顶栏「设置」入口并接入设置中心 `?focus=weight` 的返回链，既有机制**预计无需改动即生效**（此为推断，须②源码走查确认后落地，含顶栏引入对页面布局/滚动测量的影响自评）。建议②修复时同步补 `t-weight-001` 的「趋势→设置」来源用例（本缺陷即②用例盲区，见 `credit-audit-20261115.md` 第三节）。
4. **修改目的**：使 weight F-07-AC-14/17 的趋势来源路径可达并满足「返回回原来源、趋势窗口和滚动」的已确认 AC；不改变恢复机制与数值重算的既有正确行为。
5. **回到已确认 AC 的复测方法与标准（③复裁口径）**：
   - 流程：用户将本缺陷转交②→②修复并交接（改动文件/影响面自评/关联②TC/新基线 fix_attempt_id）→③核对基线 diff 后按下述选集回归。
   - 回归选集（=B 区预定，维持）：weight-007 原路径（趋势页选 90 天窗口并滚动→**经趋势页新入口**进设置→改身高/单位→返回→断言：同实例返回、`rangeKey` 仍 90、scrollTop 恢复原位置、数值按新设置重算、历史记录逐字不变）+ weight-002/004（同页族 `pages/weight/*`）+ 冒烟 weight-001 + project-014（focus=weight 关联）。
   - 通过标准：weight-007 A~D 全部必需断言 PASS（尤其 A 的「原位置」判据以新入口实测）；回归零新增缺陷；本缺陷 ③状态链 open→handed-off→fixing→ready-for-regression→**regressed**，②关单核对后主理人登记整链 closed。
   - 复裁：上述完成后裁决官复裁周期三态。当前周期唯一阻塞即本缺陷（65/66 PASS、102/104 AC，其余门槛均满足），回归 PASS 且无新增阻塞项时，复裁预期转「通过」（复裁条件详见 `docs/testing/cycles/TEST-project-20261115-01/verdict-20261115.md`「复裁条件」节）。

### C.6 复裁判定（裁决官「判得明」，2026-11-16；只追加，不改上文与 A/B 区）

1. **C 区预定标准逐条兑现核验**：①weight-007 A~D 全 PASS——A 的「原位置」判据**确以新入口实测**（真实点击趋势页顶栏「设置」；同实例 pageId 13 不变、`rangeKey="90"`、scrollTop 120 逐像素恢复、重算与独立手算逐项吻合、历史 12 条逐字段 EXACT MATCH；run=20261116-01/attempt-1）；②回归零新增缺陷（5 TC、必需断言 24/24、产品缺陷 0、console 0 error）；③状态链已按预定登记 **regressed**（2026-11-16）。②修复与上文的预判路径一致（补顶栏入口接入 `?focus=weight`，恢复机制与重算未动——②交接「未动」声明与主理人 diff 核对相符）。
2. **锚点抽验**（本席回原文件，均命中）：②`gate-1-npm-test.txt:3231/3237/3243` 三条新用例 ok 536/537/538（含「趋势→设置」来源链路用例=上文建议 3 的盲区补测已落实）；`red-test/SUMMARY.txt` 4 破坏全红全绿+终态逐字节一致；③`seed-R1-WT-H.json`/`handcalc-reference.json`（BMI 22.4、MA7 137.8 斤、-3.4 斤、Y 轴 136/138/140/142 与 results 读数逐项吻合，本席独立复算通过）；修复后源码 `stats.wxml:13-15` 顶栏位于四个状态分支之前（常驻成立）、`stats.js:487-490` onSettings 先 saveScroll 再 navigateTo `?focus=weight`。
3. **门禁裁定**：本缺陷已有适用③回归证据，按缺陷规范与证据规范口径**不再构成未解决产品缺陷、不阻塞验收门禁**；整链 closed 维持「否」，仅余②行政关单核对（交接待办，非技术缺口）。周期三态复裁结论=**通过**（详见 `docs/testing/cycles/TEST-project-20261115-01/verdict-20261116-reverdict.md`；AC 102→104/104、五态 FAIL 清零）。原 e848f53 上的失败事实（run04）保留于 A 区与本文件历史，不因回归通过而抹除。
