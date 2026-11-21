# E2E-BUG-weight-005：坏体重与合法记录并存时首页显示null斤

分类：产品实现；状态：open。②BUG映射/状态：未转交；整链closed：否。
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

## C. 修复与复测建议（裁决官）

裁决官：判得明 /root/final_adjudication；2026-11-20；适用TEST-review-20261119-01设计v1.5及当前198文件冻结基线。以下建议不改变A/B事实、严重度或需求。

1. **问题摘要**：坏weightG与合法67500g并存时，体重首页呈正常卡片及“null斤/较上次null斤”，违反F01-AC14错误态要求；总览错误卡正确，原文没有业务写回。
2. **定位**：E2 recovery-weight原状态与独立017/weight-delta-null视觉FAIL支持首页坏值展示。修同id65000后的重入main读取0、cold正控130斤/-5斤应分别解释；具体读取/呈现根因待②定位，不另凭无retry按钮猜定一项新缺陷。
3. **修法建议**：在首页值及变化量计算前遵循所需字段有效性规则，错误时给可操作恢复入口并保原文；恢复须真实重读目标主库。具体修法由②确定，不以过滤坏条或强制0替代错误态。
4. **修改目的**：使首页数值与数据状态可信，源恢复后能通过规定操作回到正确结果。
5. **复测标准**：回009/017同混合对象，分别坏值在最新/上一条核页面错误及无正常null值，旁对象和raw保持；同id修65000后从原页真实恢复入口记录main新读并显示130斤/-5斤，cold另作持久正控。回归合法0/1/多条、单位变换、TC031最近两条计算及026/048坏旁条单位写/删除保护，不能把冷启动正常当作同页恢复通过。
