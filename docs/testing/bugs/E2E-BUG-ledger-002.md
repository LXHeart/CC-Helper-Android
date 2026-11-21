# E2E-BUG-ledger-002：无效日期账目未显示日期未知分组与校正入口

分类：产品实现；状态：ready-for-regression。②BUG映射/状态：DEV-review-20261117-01/TEST15原ID，②已闭环；整链closed：否。
发现：TEST-review-20261119-01 / round-1-A / attempt1；执行席/root/smoke_review_mini，2026-11-19 Asia/Shanghai；关联E2E-TC-review-017。

## A. 回流合规区

1. 已确认依据：ledger需求2026-11-16-4，`docs/requirements/ledger/requirements/F-01-记账首页与账目列表.md`第77行“日期无法解析的记录在‘日期未知’组置底，提示需编辑校正，不推断进本月，也不混入当前月汇总”；该行同时明确模块内可修复展示与project总览读取失败规则各自适用。F-01-AC-09及project A29为当前用例追溯，具体日期未知组预期来自上述详细规格。
2. 预期与实际：主库合成账目TR19-A-ledger，date=2026-02-30，amountFen=12345；总览正确显示ledgerError=true并有查看入口。真实点击查看进入pages/ledger/index后，loadError=false、empty=false、monthEmpty=true、groups=[]、summary0笔。没有“日期未知”记录分组及编辑校正入口，不能从该列表找到原记录。原坏raw保持不变；本缺陷不声称数据被删除或缺少重试本身必然违反日期降级规则。
3. 环境：原工程miniprogram，AppID wxf4ae013f03f2847c；SDK3.18.0、screen375×812/window721；官方CLI+Node automator9420；合成本地存储夹具经真实总览/查看进入模块。源码198文件`inputs/source-baseline.json`聚合c75f10794451…，HEAD9000bd6402f5e5ab037e79ccf58f4644b5e257bd加已冻结未提交修改；无网络/AI/业务源码修改。
4. 复现：快照K6→置含上述无效日期、其余模块合法的本轮合成主库→冷启动总览→实点记账卡查看→读页面控件/分组及同对象持久数据。恢复已完成K6 exact。attempt2追加date=not-a-date严格不可解析对照，仍loadError=false/groups=[]/summary0，原件不覆盖首attempt。
5. 原始证据：`cycles/TEST-review-20261119-01/fixtures/round-1-a/TC017-a1-ledger-date-fixture.json`、`-seed-read.json`、`-overview.json`、`-module.json`、`-check.json`；执行报告`rounds/round-1/results-mini-a-20261119-01.md` §E2E-TC-review-017及后续补证。module原件时间2026-11-19T12:50:56.221Z，页面栈overview→ledger；check原文未覆盖true/写0。

6. 独立视觉复核：/root/visual_review_smoke通过原生functions.view_image读取实际像素，V-A-07=fail；原样回传 `cycles/TEST-review-20261119-01/rounds/round-1/visual-judge-a-20261119-01.jsonl`，对应图hash/作者见同名provenance。与页面数据/WXML反例一致。

## B. 管理字段

- defect_severity=P2：异常日期记录原文仍在，列表缺乏需求承诺的可修复展示；正常有效账目链路不因此全部失败。
- 处置优先级：中；置信度：确认（执行席依据真实运行及独立详细规格回传）；负责人：②开发团，经用户转交。
- 风险接受：无。TC017为必需P1，任何其他子支通过不能消除此FAIL；未执行参数继续单列。
- 影响与扩测：坏字段处理/模块错误与降级展示、恢复出口/导出完整性/总览重算；原计划009/017/025/031保留，017追加严格无效日期与不可计算金额对照。②采信0/③历史有效引用0，无撤销项。若影响超出现有集，由设计席补映射，不能自行缩小既有范围。
- 修复尝试：无②新修复基线，连续/累计有效修复失败0/0；测试工具或夹具修订不计修复失败。
- 未延期、未拒绝、未关闭；A/B足以转交，不等待源码定位。


### TEST15修复接入（当前管理状态，2026-11-20T17:02:13.142247+08:00）

- 用户已转交②并提供最终修复交接；②原ID闭环，以[handoff-dev](../../development/project/handoff-dev.md)与[最终裁定](../../development/project/reviews/DEV-review-20261117-01/test15-verdict-recheck-2.md)为依据。③当前ready-for-regression，整链closed=否，尚无本次独立回归结果。
- 所在修复组最新基线attempt：TEST15-FIELDS-FIX-02（原FIX-01保留）；1255清单现场exact，冻结副本及完整目录源码在`../cycles/TEST-review-20261119-01/inputs/regression-test15-20261120/`。
- 原A/B发现事实及C建议保留为旧基线记录；其“未转交/无修复”等时点措辞由本节更新，不抹去历史。③有效修后回归失败当前0；②DATA-FIX01关联AD020、FIELDS-FIX01关联GATE01各1次源码失败保持原归属，不能逐BUG重复计数；原升级层级不重置。

### TEST15③已执行事实（待独立裁定）

- 消费时点：2026-11-20T21:36:18.042632+08:00；本轮真实模拟器/受控wx边界，基线source-baseline262及production35不变；本条仍ready-for-regression，原复现/影响是否足够由最终裁决官独立核，不由root预关。
- 已执行：017-L03/L04、043-L01/L02。not-a-date与2026-02-30均未知置底/不入当前及历史月汇总；未知组真实同id编辑空日期禁存/取消零写；今天快捷修正、首fail→DND第二写/cold→重试保元字段/旁账，月分类原pageId/type/drill返回通过。未知日期可见判据visual3-02 PASS；原生picker仍属完整TC旧缺口。
- 原件：[本轮对账](../cycles/TEST-review-20261119-01/rounds/regress-test15/report.md)，段3对应results-mini与fixtures（同名参数）；视觉原样JSON及image/response摘要在同round。全段恢复已核，无真实外发/相册写；源文件及原暂存未变。
- 方法与计数：测试资产校准的早期红保留，不计产品/修复失败；本条未新增已确认修后FAIL，有效修复失败当前仍0。已有②组失败/升级沿原，不均摊或重置。所属完整TC未验边界保留到最终覆盖对账。

## C. 修复与复测建议（裁决官）

裁决官：判得明 /root/final_adjudication；2026-11-20；适用TEST-review-20261119-01设计v1.5及当前198文件冻结基线。以下建议不改变A/B事实、严重度或需求。

1. **问题摘要**：不可解析日期账原文仍在，模块却显示月空态且缺“日期未知”组及校正入口；不是已证实的记录删除。
2. **定位**：反例位于总览查看→记账列表的坏日期分类/呈现与可修复入口；待②定位具体实现。TC017-a2的not-a-date排除了仅2026-02-30解析宽严差异，V-A-07与运行groups=[]一致。
3. **修法建议**：按ledger F01详细异常规则保留日期未知记录、置底并提供真实编辑校正路径；不推断进本月或混入当前月汇总。总览的严格无效输入错误卡另按project A29保留。具体数据建模/路由修法待②确定。
4. **修改目的**：用户能定位并修正存量坏日期，避免看似空月而无法恢复。
5. **复测标准**：回TC017两个原日期参数并加既有合法旁账，从真实查看进入模块核未知组、校正提示、原文零覆写/月汇总排除；再回TC043从该组真实编辑同id为合法日期，保存/取消、来源筛选、冷读及总览重算均正确，旁记录不变。影响回归009读取恢复、025备份拒绝及恢复、031聚合。夹具修正源只可作正控，不可替代实际校正入口。

补证索引：TC017-a2-ledger-unparseable-date-{module,wxml,check}.json与screenshots/round-1-a/TC017-a2-ledger-unparseable-date-01.png。该对照排除仅2026-02-30宽松解析争议，缺组/无校正入口结论维持。
