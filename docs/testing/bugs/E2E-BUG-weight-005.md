# E2E-BUG-weight-005：坏体重与合法记录并存时首页显示null斤

分类：产品实现；③状态：regressed。②BUG映射/状态：DEV-review-20261117-01/TEST15原ID，②状态closed；整链closed：是。
发现：TEST-review-20261119-01 / round-1-E2 / TC017混合源；执行席/root/round1_e2_mini，2026-11-20 Asia/Shanghai。

## A. 回流合规区

1. 依据：weight需求2026-11-16-4，`docs/requirements/weight/requirements/F-01-体重首页与快速记录.md:31,60,116`规定变化量为最近一条减上一条、以数值和单位呈现；99/118规定读取失败错误态与重试。项目PRD:128要求无效字段不能作为正常汇总结果。设计v1.4已正式映射weight/F-01-AC-14/a1→TC009/017：首页读错与重试，不扩TC分母或全首页重验。
2. 预期与实际：同源包含合法67500g与无法计算的坏weightG，实际总览仅weightError=true，其他三卡正常；真实进入体重首页却loadError=false/empty=false，卡片、变化量和最近记录显示`null 斤`，变化量为`较上次 null 斤`。无效数值未按失败处理，用户不能得到有效变化量。此前坏值在上一条时亦出现变化量null，最小确认中坏值为最新一条，保留两种事实。
3. 环境与基线：原工程`/Users/LXH/claude/CC Helper/miniprogram`，AppID wxf4ae013f03f2847c、SDK3.18.0、CLI0.3.11/Codex、automator0.13.0/9420。198源码冻结件`inputs/source-baseline.json`、HEAD9000bd6402f5e5ab037e79ccf58f4644b5e257bd及接入未提交快照；E2 preflight核源/暂存不变。
4. 复现与正控：D222精确快照→合成合法67500g与同日坏G两条独立id→真实总览/模块入口→读取状态、运行树及原截图→授权测试夹具仅将坏记录同id修为65000g→真实离页重入，主库目标键读取0，仍旧null显示→同源冷启动后卡片130斤、变化量-5斤、旁67500g exact。源修正是测试正控，不是用户业务修复；没有用夹具代签实际编辑链路。
5. 证据：`cycles/TEST-review-20261119-01/fixtures/round-1-e2/TC017-e2-recovery-weight-{fixture,overview,initial,tree,check,reopened,cold-positive-read,before-repair-boundary,after-reopen-boundary}.json`；同前缀`shot-context.json`、截图`TC017-e2-recovery-weight-V01-null.png`与`V02-legal.png`位于screenshots/round-1-e2。check记录targetReads=0、coldMainExact/coldTodoTasksExact/zeroBusinessWrites/repairStorageExact=true。原先汇总newReadCount包含todo读，不作为主库恢复成功证据；更正见TC017-recovery-audit.json。
6. 边界：本条确认的是坏值进入正常体重显示；仅记录重入后旧显示及冷正控，不据“没有重试按钮”另造独立恢复缺陷。原数据无业务写回或丢失。独立视觉017/weight-delta-null已实际读图FAIL，清晰显示“较上次 null 斤”；合法冷正控-5斤辅助PASS。原样与provenance见rounds/round-1/visual-judge-e2-20261120-01*。

## B. 管理字段

- defect_severity=P2：坏数据的数值展示与错误态违约；当前无非法值新增落盘或原记录丢失证据。
- 处置优先级：已结案；置信度：确认（混合源与最小同id正控、实际页面状态/控件树）；修前独立视觉已复核FAIL，当前版本回归证据见C区。
- 负责人②开发团，经用户转交；风险接受无；当前③状态regressed、②状态closed、整链closed。weight/F-01-AC-14/a1当前满足；既有TC017修前FAIL保留为历史，不冲抵其他FAIL。
- 影响与扩测：既有017 badG/合法混合、同id源修正及冷正控已补；C026/031及E1 048坏源单位写/删除保全证据按自身贡献保留。未声称任意weight坏字段均同样显示null。②采信/③历史有效引用0，无撤销项。
- 修复尝试：TEST15-FIELDS-FIX-02修复基线已由③完成回归；有效修后失败0，连续/累计有效修复失败0/0。原测试资产更正不计修复尝试；既有②组失败与升级层级不重置。
- 未延期、未拒绝；②关闭且③适用回归通过，整链closed。历史A/B发现事实保留，当前状态以本次裁决为准。


### TEST15修复接入（当前管理状态，2026-11-20T17:02:13.142247+08:00）

- 用户已转交②并提供最终修复交接；②原ID闭环，以[handoff-dev](../../development/project/handoff-dev.md)与[最终裁定](../../development/project/reviews/DEV-review-20261117-01/test15-verdict-recheck-2.md)为依据。③当前ready-for-regression，整链closed=否，尚无本次独立回归结果。
- 所在修复组最新基线attempt：TEST15-FIELDS-FIX-02（原FIX-01保留）；1255清单现场exact，冻结副本及完整目录源码在`../cycles/TEST-review-20261119-01/inputs/regression-test15-20261120/`。
- 原A/B发现事实及C建议保留为旧基线记录；其“未转交/无修复”等时点措辞由本节更新，不抹去历史。③有效修后回归失败当前0；②DATA-FIX01关联AD020、FIELDS-FIX01关联GATE01各1次源码失败保持原归属，不能逐BUG重复计数；原升级层级不重置。

### TEST15③已执行事实（待独立裁定）

- 消费时点：2026-11-20T21:36:18.042632+08:00；本轮真实模拟器/受控wx边界，基线source-baseline262及production35不变；本条仍ready-for-regression，原复现/影响是否足够由最终裁决官独立核，不由root预关。
- 已执行：017-W01–W03、009-W01。最新或上一条badG均错误，不正常展示null；列表/趋势/坏目标详情按计算边界错误且raw/旁条保持；同页修同id后真实main新读130斤/-5斤、IO fail解除同页retry及cold对照通过。可靠字符串模块可算/严格总览导出拒绝另核；visual3-02错误与两个恢复数值/差值全PASS。
- 原件：[本轮对账](../cycles/TEST-review-20261119-01/rounds/regress-test15/report.md)，段3对应results-mini与fixtures（同名参数）；视觉原样JSON及image/response摘要在同round。全段恢复已核，无真实外发/相册写；源文件及原暂存未变。
- 方法与计数：测试资产校准的早期红保留，不计产品/修复失败；本条未新增已确认修后FAIL，有效修复失败当前仍0。已有②组失败/升级沿原，不均摊或重置。所属完整TC未验边界保留到最终覆盖对账。

## C. 修复与复测建议（裁决官）

裁决官：判得明 /root/test15_adjudication；2026-11-21；适用 TEST-review-20261119-01 设计v1.9终核、262目录文件/198生产口径/35项生产变化基线。A/B既有发现与管理事实不变。

1. **问题摘要与裁决**：修前 E2 在合法与坏体重混合时曾于首页显示 `null 斤`，违反 weight/F-01-AC-14/a1。当前基线的 R15-017-W01/W02 在同一类输入下呈读取失败态，保留原文与旁记录；R15-009-W01 在同页解除坏源后重新读取并显示130斤、较上次-5斤。错误态与恢复链均有逻辑证据及独立图像判定。故当前AC断言满足，weight-005本轮判③ **regressed**；不将历史失败抹除。
2. **定位与版本差异**：E2修前冻结基线的 `miniprogram/pages/weight/index.js` SHA-256为`fa0bd59c63ed34a56a76924304257d3e5d6513c9799bdd3633e6ef87a8063626`；当前TEST15 `source-baseline.json`中的同文件SHA-256为`ae4616a4e629118f5318e1531a51dcdaa638bf4ba0587daafac8009e7f90eb2b`。`source-change-summary.json`逐项记录此文件前后哈希，证明两组证据对应变更前后版本，不能按同版本冲突处理。当前结论来自TEST15受控wx/真实模拟器交互及当前基线运行；不推断源码根因或具体修法。
3. **修法建议**：现有②修复交接与当前有效③回归证据已支持修复完成；本席不追加代码修改建议，也不根据行为结果猜测实现根因。后续若该路径再失败，由②结合当时源码diff与故障注入定位。
4. **修改目的**：维持可计算性异常的明确错误反馈和可操作重试；故障解除后在原页进行新读，恢复有效数值及变化量，避免把不可计算值当作正常体重呈现。
5. **复测标准与结果**：以需求weight 2026-11-16-4、当前TEST15 262/198基线为准。R15-017-W01/W02核最新/上一条坏G时错误态、raw及旁记录保全并零业务写；视觉段3-02的错误文案判PASS。R15-009-W01核同页修正坏记录后的真实重试、新main读、130斤及-5斤，视觉四项数值/差值判PASS；单独IO首读失败后的同页重试也读回当前值。以上满足原AC，不以cold对照代替同页重试。原件见[段3结果](../cycles/TEST-review-20261119-01/rounds/regress-test15/results-mini-segment3-20261120.md)、[视觉判定](../cycles/TEST-review-20261119-01/rounds/regress-test15/visual-judge-segment3-02-index.json)、[源变更对照](../cycles/TEST-review-20261119-01/inputs/regression-test15-20261120/source-change-summary.json)、[当前源基线](../cycles/TEST-review-20261119-01/inputs/regression-test15-20261120/source-baseline.json)及[修前基线](../cycles/TEST-review-20261119-01/inputs/source-baseline.json)。②状态`closed`、③状态`regressed`及整链`closed`均已由主理人登记，weight/F-01-AC-14/a1满足。
