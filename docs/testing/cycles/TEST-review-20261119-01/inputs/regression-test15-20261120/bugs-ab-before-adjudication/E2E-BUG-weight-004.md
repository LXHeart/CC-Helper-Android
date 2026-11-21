# E2E-BUG-weight-004：备注超长时未按要求截断到50字

分类：产品实现；状态：ready-for-regression。②BUG映射/状态：DEV-review-20261117-01/TEST15原ID，②已闭环；整链closed：否。
发现：TEST-review-20261119-01 / round-1-C探索EXP-C-12-note-51；最小确认EXP-C-note60-confirm。执行席/root/round1_c_mini，2026-11-20 Asia/Shanghai。当前48TC/90AC/132断言尚未含本源AC，待设计席正式补映射；保留探索原件，不伪称既定TC已经验收。

## A. 回流合规区

1. 依据：weight需求2026-11-16-4，`docs/requirements/weight/requirements/F-02-手动记一次体重.md`第66行F02-B8“上限50字，超出截断并提示”；第157行F-02-AC-19“输入60字，输入停在第50字并提示上限”。主PRD仅规定≤50字，无将此交互改成拒绝保存的覆盖决定。实现注释不作为改变已确认预期的依据。
2. 预期与实际：在合法67.5kg新表单展开备注，真实输入60个汉字。输入控件value及form.note均完整60字，错误为“备注最多50字”，canSave=false、disabled字符串true。实际maxlength=140，排除自动化绕过maxlength50造成的假反例。产品提示上限并保护了落库，但没有将输入停在第50字，用户需自行删减才能继续。
3. 环境：原工程`/Users/LXH/claude/CC Helper/miniprogram`，AppID wxf4ae013f03f2847c，SDK3.18.0，screen375×812/windowHeight721，CLI0.3.11/Node automator0.13.0同9420。198生产文件快照`inputs/source-baseline.json`聚合c75f10794451b964d4c6bed4c968d425560d3fbea7bce2058a883d908720be90；HEAD9000bd6402f5e5ab037e79ccf58f4644b5e257bd及接入冻结修改。
4. 复现：K6/extra精确快照→合成空记录→真实进入体重新增、输入合法体重、展开备注→输入60汉字→读取同一控件value/maxlength、表单及保存按钮属性→新读记录仍空→精确恢复和cold读。51字探索先见相同偏差；50字探索正控可保存。没有调用页面handler/setData替代用户输入，也未尝试写入超长记录。
5. 证据：`cycles/TEST-review-20261119-01/fixtures/round-1-c/EXP-C-note60-confirm-check.json`及同前缀state/restoration；`EXP-C-11-note-50-after.json`、`EXP-C-12-note-51-after.json`；执行报告`rounds/round-1/results-mini-c-20261119-01.md`的探索与最小确认段。原数据未修改，未发生落库或数据损坏；不强行增加视觉终判条件，长度与控件边界由实际属性及运行状态证明。

## B. 管理字段

- defect_severity=P2：输入边界交互偏离明确AC，保存保护仍有效；无数据丢失或非法长备注落盘。
- 处置优先级：中；置信度：确认（51字探索与60字正式样例复现，maxlength140排除控件模拟争议）。负责人②开发团，经用户转交。
- 风险接受：无；当前为探索确认缺陷，须由设计纳本周期映射。root预留TC049供设计采用或最小映射，不提前改变分母。
- 影响：手动新增备注的50/51/60字边界及用户修正恢复；共用编辑/语音候选备注是否相同由设计据需求定最小补测，不凭共享实现推断。原有单位/日期/备注保护证据保留。②采信/③历史有效引用0，无撤销项。
- 修复尝试：无②新修复交接，连续/累计有效修复失败0/0；本次最小确认不是修复回归。
- 未延期、未拒绝、未关闭；A/B已可转交。


主理人v1.3映射追加：设计已正式将weight/F-02-AC-19/a1（截断失败）与a2（用户删改恢复/持久化）纳既有TC029，新增1源AC/2断言，当前48TC/91AC/134行；049未使用。C探索证据不伪称事前已设计TC；50字实际保存/冷读与编辑边界待E最小补测，原FAIL不因局部禁保存正证抵销。

E1完成后追加：TC029 AC19/a2已完成真实50字和删空0字保存/cold、同id编辑60字取消及不同50字合法保存，元字段与旁记录exact；执行席最终记录`cycles/TEST-review-20261119-01/rounds/round-1/results-mini-e1-20261119-01.md`与对应TC029-e1原件。原有备注显示辅助视觉PASS，不作为截断通过依据。上述“待E”是历史检查点；当前a2正证齐，a1未按50字截断仍FAIL，未修复、未关闭。


### TEST15修复接入（当前管理状态，2026-11-20T17:02:13.142247+08:00）

- 用户已转交②并提供最终修复交接；②原ID闭环，以[handoff-dev](../../development/project/handoff-dev.md)与[最终裁定](../../development/project/reviews/DEV-review-20261117-01/test15-verdict-recheck-2.md)为依据。③当前ready-for-regression，整链closed=否，尚无本次独立回归结果。
- 所在修复组最新基线attempt：TEST15-FIELDS-FIX-02（原FIX-01保留）；1255清单现场exact，冻结副本及完整目录源码在`../cycles/TEST-review-20261119-01/inputs/regression-test15-20261120/`。
- 原A/B发现事实及C建议保留为旧基线记录；其“未转交/无修复”等时点措辞由本节更新，不抹去历史。③有效修后回归失败当前0；②DATA-FIX01关联AD020、FIELDS-FIX01关联GATE01各1次源码失败保持原归属，不能逐BUG重复计数；原升级层级不重置。

### TEST15③已执行事实（待独立裁定）

- 消费时点：2026-11-20T21:36:18.042632+08:00；本轮真实模拟器/受控wx边界，基线source-baseline262及production35不变；本条仍ready-for-regression，原复现/影响是否足够由最终裁决官独立核，不由root预关。
- 已执行：029-W03–W06。新增50/51/60实控输入、51/60截50并提示，50保存/cold；编辑51/60各截50/cancel零写、50首fail同表单retry/cold、清空0保存及元字段/旁记录保持。实控值和持久值证明，非只读maxlength。
- 原件：[本轮对账](../cycles/TEST-review-20261119-01/rounds/regress-test15/report.md)，段3对应results-mini与fixtures（同名参数）；视觉原样JSON及image/response摘要在同round。全段恢复已核，无真实外发/相册写；源文件及原暂存未变。
- 方法与计数：测试资产校准的早期红保留，不计产品/修复失败；本条未新增已确认修后FAIL，有效修复失败当前仍0。已有②组失败/升级沿原，不均摊或重置。所属完整TC未验边界保留到最终覆盖对账。

