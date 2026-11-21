# E2E-BUG-expiry-001：App备份失败后同页重试不重新读取已恢复的数据

分类：产品实现；状态：ready-for-regression。②BUG映射/状态：DEV-review-20261117-01/TEST15原ID，②已闭环；整链closed：否。
发现：TEST-review-20261119-01 / round-1-E1 / TC025-e1-a2-amount、date；执行席/root/round1_e1_mini，2026-11-20 Asia/Shanghai。关联E2E-TC-review-025。

## A. 回流合规区

1. 依据：expiry需求2026-11-16-4，`requirements/F-07-数据持久化.md:176`要求读取损坏不得冒充完整备份，并提示失败/重试。设计v1.2/v1.3的`expiry/F-07-AC-04/a3`在执行前明确同页原导出按钮应重新读取，源恢复后可完整导出；不要求另设名为“重试”的按钮。页面为`pages/settings/index`的App组合备份出口。
2. 预期与实际：坏账目源首次拒绝后，再点原导出按钮应执行新读取；同id源已恢复合法后，留在同页再次导出应恢复。实际坏金额和坏日期两组都连续三次提示“导出失败，请重试”，没有剪贴板产物。第三次前磁盘已修正为合法金额12345分和当前合法日期，目标id及合法旁账B保留；无生效故障规则。追踪wx.getStorage及wx.getStorageSync后三时点累计读取均为3/3/3，三次导出点击没有新增读取。同一合法源冷启动后经真实入口导出各成功一次，ledgerEntries与磁盘源完全相同。
3. 环境与基线：原工程`/Users/LXH/claude/CC Helper/miniprogram`，AppID wxf4ae013f03f2847c，SDK3.18.0，官方CLI0.3.11/Codex、automator0.13.0/9420。198生产文件基线`inputs/source-baseline.json`，HEAD9000bd6402f5e5ab037e79ccf58f4644b5e257bd及接入时未提交快照；E1预检198无漂移，K6+extra与前席恢复值一致。
4. 复现：精确快照→合成坏金额或坏日期账A+合法旁账B→真实入口至设置通用组→点击“导出数据”两次→在D222授权夹具边界修正磁盘同id源，不刷新/离开设置页→第三次真实点击→新读源值、读取调用时间线、无产物和失败提示→同一合法源冷启动后从真实入口再导出作正控。夹具修正只模拟底层源恢复，不冒称用户已通过坏日期校正入口，后者归ledger-002/TC043。
5. 证据：`cycles/TEST-review-20261119-01/fixtures/round-1-e1/TC025-e1-a2-{amount,date}-{check,after,three-boundary,positive-check,positive-boundary}.json`，各参数恢复文件；执行报告`rounds/round-1/results-mini-e1-20261119-01.md#E2E-TC-review-025`。check记录samePage=true、clipboard=[0,0,0]及三次失败提示；positive-check记录clipboard=1、ledgerExact=true。实际控件点击日志、全读跟踪与磁盘值保留于同组原件。
6. 正向事实与限制：坏源未被导出为假完整，也未被自动覆盖；冷启动后可导出，不是永久数据丢失。合法三条todo独立复制已保持信封/updatedAt同构。真实剪贴板外发未执行，产物在受控客户端出口捕获。原a1缺完整同步读取跟踪保留，以a2为有效确认；纯null独立出口无copy按钮不是本缺陷的导出产物证据。

## B. 管理字段

- defect_severity=P2：提示用户重试，但同页操作不能恢复读取；冷启动可恢复，未见本反例导致数据物理丢失。
- 处置优先级：中；置信度：确认（两个坏源参数、合法源同页/冷启动正反控）；负责人②开发团，经用户转交。
- 风险接受：无；TC025为必需用例，原todo-002失败保留，本项新增AC04/a3失败贡献，不增加TC分母。
- 影响与扩测：已完成坏金额/坏日期两参数、同页重复点击、同id修正后重试及合法冷启动正控。009/017既有真实重试与E2剩余坏源恢复按原选集继续，不能用备份冷启动成功抵销其他页面恢复出口。②采信0、③历史有效0，无可撤销项；不扩成无依据的全部模块组合。
- 修复尝试：尚无②新修复基线，连续/累计有效修复失败0/0；测试资产补同步读跟踪不计修复尝试。
- 未延期、未拒绝、未关闭；A/B可直接转交，根因由②定位。


### TEST15修复接入（当前管理状态，2026-11-20T17:02:13.142247+08:00）

- 用户已转交②并提供最终修复交接；②原ID闭环，以[handoff-dev](../../development/project/handoff-dev.md)与[最终裁定](../../development/project/reviews/DEV-review-20261117-01/test15-verdict-recheck-2.md)为依据。③当前ready-for-regression，整链closed=否，尚无本次独立回归结果。
- 所在修复组最新基线attempt：TEST15-DATA-FIX-02（原FIX-01保留）；1255清单现场exact，冻结副本及完整目录源码在`../cycles/TEST-review-20261119-01/inputs/regression-test15-20261120/`。
- 原A/B发现事实及C建议保留为旧基线记录；其“未转交/无修复”等时点措辞由本节更新，不抹去历史。③有效修后回归失败当前0；②DATA-FIX01关联AD020、FIELDS-FIX01关联GATE01各1次源码失败保持原归属，不能逐BUG重复计数；原升级层级不重置。

### TEST15③已执行事实（待独立裁定）

- 消费时点：2026-11-20T21:36:18.042632+08:00；本轮真实模拟器/受控wx边界，基线source-baseline262及production35不变；本条仍ready-for-regression，原复现/影响是否足够由最终裁决官独立核，不由root预关。
- 已执行：025-L01/L02。坏金额及坏日期首次拒绝/重复拒绝后只修同id磁盘源，原页真实再次导出新读main并完整12键，旁账及原文零业务写；cold仅对照。
- 原件：[本轮对账](../cycles/TEST-review-20261119-01/rounds/regress-test15/report.md)，段1对应results-mini与fixtures（同名参数）；视觉原样JSON及image/response摘要在同round。全段恢复已核，无真实外发/相册写；源文件及原暂存未变。
- 方法与计数：测试资产校准的早期红保留，不计产品/修复失败；本条未新增已确认修后FAIL，有效修复失败当前仍0。已有②组失败/升级沿原，不均摊或重置。所属完整TC未验边界保留到最终覆盖对账。

