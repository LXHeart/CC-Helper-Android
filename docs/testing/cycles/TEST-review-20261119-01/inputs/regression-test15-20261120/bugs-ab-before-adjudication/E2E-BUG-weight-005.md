# E2E-BUG-weight-005：坏体重与合法记录并存时首页显示null斤

分类：产品实现；状态：ready-for-regression。②BUG映射/状态：DEV-review-20261117-01/TEST15原ID，②已闭环；整链closed：否。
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
- 处置优先级：中；置信度：确认（混合源与最小同id正控、实际页面状态/控件树）；独立视觉已复核FAIL。
- 负责人②开发团，经用户转交；风险接受无，状态open；TC017既有FAIL增加本贡献，不新增TC或冲抵其他FAIL。
- 影响与扩测：既有017 badG/合法混合、同id源修正及冷正控已补；C026/031及E1 048坏源单位写/删除保全证据按自身贡献保留。未声称任意weight坏字段均同样显示null。②采信/③历史有效引用0，无撤销项。
- 修复尝试：无②新修复基线，连续/累计有效修复失败0/0；最小确认及测试资产更正不是修复回归。
- 未延期、未拒绝、未关闭；A/B可转交，根因待②定位。


### TEST15修复接入（当前管理状态，2026-11-20T17:02:13.142247+08:00）

- 用户已转交②并提供最终修复交接；②原ID闭环，以[handoff-dev](../../development/project/handoff-dev.md)与[最终裁定](../../development/project/reviews/DEV-review-20261117-01/test15-verdict-recheck-2.md)为依据。③当前ready-for-regression，整链closed=否，尚无本次独立回归结果。
- 所在修复组最新基线attempt：TEST15-FIELDS-FIX-02（原FIX-01保留）；1255清单现场exact，冻结副本及完整目录源码在`../cycles/TEST-review-20261119-01/inputs/regression-test15-20261120/`。
- 原A/B发现事实及C建议保留为旧基线记录；其“未转交/无修复”等时点措辞由本节更新，不抹去历史。③有效修后回归失败当前0；②DATA-FIX01关联AD020、FIELDS-FIX01关联GATE01各1次源码失败保持原归属，不能逐BUG重复计数；原升级层级不重置。

### TEST15③已执行事实（待独立裁定）

- 消费时点：2026-11-20T21:36:18.042632+08:00；本轮真实模拟器/受控wx边界，基线source-baseline262及production35不变；本条仍ready-for-regression，原复现/影响是否足够由最终裁决官独立核，不由root预关。
- 已执行：017-W01–W03、009-W01。最新或上一条badG均错误，不正常展示null；列表/趋势/坏目标详情按计算边界错误且raw/旁条保持；同页修同id后真实main新读130斤/-5斤、IO fail解除同页retry及cold对照通过。可靠字符串模块可算/严格总览导出拒绝另核；visual3-02错误与两个恢复数值/差值全PASS。
- 原件：[本轮对账](../cycles/TEST-review-20261119-01/rounds/regress-test15/report.md)，段3对应results-mini与fixtures（同名参数）；视觉原样JSON及image/response摘要在同round。全段恢复已核，无真实外发/相册写；源文件及原暂存未变。
- 方法与计数：测试资产校准的早期红保留，不计产品/修复失败；本条未新增已确认修后FAIL，有效修复失败当前仍0。已有②组失败/升级沿原，不均摊或重置。所属完整TC未验边界保留到最终覆盖对账。

