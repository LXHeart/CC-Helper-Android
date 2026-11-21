# E2E-BUG-todo-002：App备份与独立导出过滤损坏待办记录后仍提示成功

分类：产品实现；状态ready-for-regression；②映射/状态DEV-review-20261117-01/TEST15原ID，②已闭环；整链closed否。发现TEST-review-20261119-01 / round-1-B / E2E-TC-review-025 / attempt1；执行席/root/round1_b_mini；2026-11-19 Asia/Shanghai。

## A. 回流合规区

1. 已确认依据：expiry/requirements/F-07-数据持久化.md第176行明确“读取损坏不能伪造空数组冒充完整备份，应提示失败/重试”，对应原TC025的expiry F07 AC04/a2与AC12/a1；第94行全量备份不得遗漏待办库。todo/requirements/F-07-存储与导出.md第51–53行及AC03/05要求导出与本机存储同构、App备份包含待办业务数据；第62行失败不能提示已复制/已分享，须有重试与可行替代出口；第66行禁止为对齐文案静默丢弃存量字段。project/prd.md第128行禁止损坏记录被排除后假零。Q-TR-002已有设计席核销，整条task=null不属于dueISO空值兼容。
2. 预期/实际：合成todo信封tasks=[null]或[null,合法待办]时，备份应完整保全可恢复原文，或明确拒绝不完整导出并给恢复出口。实际经设置页App备份真实入口触发wx.setClipboardData，前者输出tasks=[]，后者仅剩合法待办；两者均提示“已复制到剪贴板”。allTodoPreserved=false；原main/todo键未改，不能据此声称本地物理数据已丢失。
3. 环境/基线：原工程/Users/LXH/claude/CC Helper/miniprogram，AppID wxf4ae013f03f2847c，SDK3.18.0，screen375×812/window721；官方CLI与Node automator9420；198生产文件冻结快照聚合c75f10794451b964d4c6bed4c968d425560d3fbea7bce2058a883d908720be90；HEAD9000bd6402f5e5ab037e79ccf58f4644b5e257bd及接入未提交快照。无源码变更、无网络外发。
4. 复现：按D222精确快照K6→布景合法信封及上述两组tasks→官方刷新→真实进入设置并点击App备份导出→仅在wx剪贴板边界截获合成payload并返回成功→核对输出与原存储→逐键恢复/冷读。受控剪贴板用于防止真实外发，不替代页面导出计算；同一备份含正常ledger/items/weights对照。
5. 原件：cycles/TEST-review-20261119-01/fixtures/round-1-b/TC025-a1-todo-null-{check,after,boundary}.json及TC025-a1-todo-null-mixed-{check,after,boundary}.json；同周期rounds/round-1/results-mini-b-20261119-01.md TC025参数节。2026-11-19T15:25:14.137Z与15:25:34.908Z起；两组K6 exact恢复。root已核check及boundary中输出/成功toast，不根据文件名推断。
6. 证据边界：当前证实App备份；独立待办导出null只见假空数量且无复制入口，mixed虽有入口却未捕获剪贴板调用或toast，不能将其输出内容纳入本缺陷，保待补证。损坏ledger金额/日期及混合记录在相同入口拒绝导出，不能将其拒绝行为误计为本缺陷。主库坏JSON已经执行席核对为规范损坏副本精确保留/空库恢复，不能按allLedgerPreserved=false误报同一缺陷。
7. 2026-11-20 00:01+08补证更新：独立待办导出attempt4已有效。经真实pages/todo/export“复制”入口，平台requirePrivacyAuthorize自然success，随后wx剪贴板受控捕获1份产物并出现“已复制到剪贴板”。输入tasks=[null,合法TR19-B-todo]，输出tasksCount=1、无null、仅原合法id。root已读取boundary中的实际payload核对；原件同目录TC025-a4-todo-export-mixed-{boundary,check,after,seed-read}.json；该组已精确恢复。第6点记录的是此前证据范围，当前新增有效证据把本缺陷扩大至独立JSON出口；不删除或追认a2无产物的尝试。App成功提示补图a5已由独立视觉BV07判fail（visual-judge-b-20261120-01.jsonl及provenance），确认截图显示违约成功toast；payload反例由JSON另证。

## B. 管理字段

- 严重度P1：用户得到被静默删减却提示成功的备份，损害数据导出完整性及用户对备份的判断；未证明本地原文被删除。处置优先级高；置信度确认（两组真实入口运行反例）。
- 责任②开发团，经用户转交；风险接受无。TC025整体FAIL，仅计一次；与todo-001显示假空分别报告用户可观察行为，根因是否共用待②定位。
- 映射/影响：expiry F07 AC04/a2、AC12/a1，todo F07 AC03/05及读取异常恢复、App备份/独立导出、后续合法写保护。原TC008合法备份的既有正证保留，不能覆盖本次坏记录反例；TC010/017/025、预留044及原F-read/commit扩测仍需核清。②采信0、③历史有效引用0，无待撤销采信。
- 无新修复交接；连续/累计有效修复失败0/0。测试资产修正和同版本扩测不计修复尝试。未延期、未拒绝、未关闭。


### TEST15修复接入（当前管理状态，2026-11-20T17:02:13.142247+08:00）

- 用户已转交②并提供最终修复交接；②原ID闭环，以[handoff-dev](../../development/project/handoff-dev.md)与[最终裁定](../../development/project/reviews/DEV-review-20261117-01/test15-verdict-recheck-2.md)为依据。③当前ready-for-regression，整链closed=否，尚无本次独立回归结果。
- 所在修复组最新基线attempt：TEST15-DATA-FIX-02（原FIX-01保留）；1255清单现场exact，冻结副本及完整目录源码在`../cycles/TEST-review-20261119-01/inputs/regression-test15-20261120/`。
- 原A/B发现事实及C建议保留为旧基线记录；其“未转交/无修复”等时点措辞由本节更新，不抹去历史。③有效修后回归失败当前0；②DATA-FIX01关联AD020、FIELDS-FIX01关联GATE01各1次源码失败保持原归属，不能逐BUG重复计数；原升级层级不重置。

### TEST15③已执行事实（待独立裁定）

- 消费时点：2026-11-20T21:36:18.042632+08:00；本轮真实模拟器/受控wx边界，基线source-baseline262及production35不变；本条仍ready-for-regression，原复现/影响是否足够由最终裁决官独立核，不由root预关。
- 已执行：025-T01–T04、025-Q01–Q03。App与独立待办坏源拒绝不完整产物，修源原页retry新读取完整；合法三条同构、exportedAt另增、受控隐私拒绝/throw零复制与恢复正控、在途读写跨维护无伪完整。visual1 PASS；无真实剪贴板外发。
- 原件：[本轮对账](../cycles/TEST-review-20261119-01/rounds/regress-test15/report.md)，段1、2对应results-mini与fixtures（同名参数）；视觉原样JSON及image/response摘要在同round。全段恢复已核，无真实外发/相册写；源文件及原暂存未变。
- 方法与计数：测试资产校准的早期红保留，不计产品/修复失败；本条未新增已确认修后FAIL，有效修复失败当前仍0。已有②组失败/升级沿原，不均摊或重置。所属完整TC未验边界保留到最终覆盖对账。

## C. 修复与复测建议（裁决官）

裁决官：判得明 /root/final_adjudication；2026-11-20；适用TEST-review-20261119-01设计v1.5及当前198文件冻结基线。以下建议不改变A/B事实、严重度或需求。

1. **问题摘要**：App备份及独立待办导出在mixed坏源下过滤null，输出删减内容仍提示复制成功；原存储未改，不是本地删除的证据。
2. **定位**：已核B批App两参数和独立a4的原boundary.clipboard及成功toast；独立a2无产物不作证据。偏差位于导出完整性/成功判定，具体源码根因待②定位。
3. **修法建议**：两个出口统一按已确认同构/完整性规则校验来源，遇不可完整导出的坏记录明确失败并给恢复出口，或采用已确认的无损保全方式；不得过滤后冒称完整成功。具体修法待②，保持隐私字段排除与原文零改动。
4. **修改目的**：避免用户将删减备份当作可完整恢复的副本。
5. **复测标准**：回TC025 App纯null/mixed及独立mixed原入口，截获实际待复制JSON与提示，核不再出现删减后成功；原main/todo exact、没有真实外发。合法3条独立导出、TC008全量12键信封/updatedAt同构及密钥/内部日志排除继续通过；坏源解除后的同页真实重试也须有效。纯null独立页当前无copy，不能用不存在的payload制造通过；显示错误回归todo001，后续写保护回归todo003。
