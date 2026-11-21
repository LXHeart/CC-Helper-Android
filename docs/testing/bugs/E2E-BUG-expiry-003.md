# E2E-BUG-expiry-003：提醒扫描写失败后，后续阈值设置写入了失败的提醒标记和归档状态

分类：产品实现；状态：ready-for-regression。②BUG映射/状态：DEV-review-20261117-01/TEST15原ID，②已闭环；整链closed：否。
发现：TEST-review-20261119-01 / round-1-E1 / TC047-e1-scan、TC047-e1-finals；执行席/root/round1_e1_mini，2026-11-20 Asia/Shanghai。关联E2E-TC-review-047。

## A. 回流合规区

1. 依据：expiry需求2026-11-16-4，`prd.md:680`要求写失败回滚内存、保持界面与磁盘一致；`requirements/F-06-提醒.md:23`规定onShow扫描及持久化去重位，54–57规定到期终局提示后写handledAt并从提醒与统计中归档。冻结设计v1.2/v1.3的`expiry/F-06-AC-01/a3`明确：真实首页内部写失败不能潜伏改变alerted/ackAt/handledAt，下一合法设置写及冷读须保全业务对象。关联`project/F-01-A29/a4`的内部写保护贡献。
2. 预期与实际：第一次提醒内部写失败后，下一次只改阈值的设置写不能同时提交失败的提醒状态。scan组失败后磁盘A.alerted仍为空；第二次真实阈值15写入将A.alerted变为`3|T7`，overview冷读仍为该值。只有其后真实重入home才追加T15。finals组失败后磁盘C.handledAt仍为null；第二次阈值写入却将其设为失败扫描时的时间戳，冷读保持。两组第二写均仅有这一项业务物品字段差异，其余物品字段/旁记录未变；没有夹具重置或重播失败操作。
3. 环境与基线：原工程`/Users/LXH/claude/CC Helper/miniprogram`，AppID wxf4ae013f03f2847c，SDK3.18.0，官方CLI0.3.11/Codex、automator0.13.0/9420。198生产文件基线`inputs/source-baseline.json`，HEAD9000bd6402f5e5ab037e79ccf58f4644b5e257bd及接入时未提交快照；E1预检源码无漂移。设备日期2026-11-20，本机合成对象，真实外发为0。
4. 复现：精确快照→准备合法临期A且alerted空，或已停止提醒且到期的C、handledAt空→真实进入home触发扫描，定点wx.setStorage首主写fail→新读确认磁盘物品未变→不重入home，经overview→todo→设置真实选择阈值15→新读→官方冷刷新至overview再新读→最后真实进入home作同链重试对照。每组故障命中1次、其他故障为空；第二次主写正常、pending为空。
5. 原件：`cycles/TEST-review-20261119-01/fixtures/round-1-e1/TC047-internal-confirmation.json`；`TC047-e1-{scan,finals}-{fixture,failed,second-threshold,cold-read,retry,failure-boundary,cold-before-cold-boundary,restoration}.json`。执行报告`rounds/round-1/results-mini-e1-20261119-01.md`的“TC047 最终结果更正”。scan时间线UTC19:52:30失败新读→19:52:39阈值第二写新读→19:52:45冷读→19:52:46重新进入home，原真实事件日志和调用顺序俱在。
6. 正证与限制：单件停止、单件恢复、全部停止的首写失败及第二写链保全正证保留；本缺陷定位于真实onShow内部扫描两分支，不泛化为所有提醒按钮。未观察到物品实体删除；handledAt属于持久化业务状态，按需求会影响默认列表、提醒及统计。坏旁null组因首页读取保护未触发内部写，故障命中0，仍是具体BLOCKED，不算本反例的成功执行。各参数K6+extra精确恢复，hook解除；本单不声称真实设备通知或外部消息已测试。

## B. 管理字段

- defect_severity=P1：失败状态被下一无关写入持久化；终局归档分支可改变物品可见性和提醒统计，属于业务状态完整性缺陷，未声称物品物理删除。
- 处置优先级：高；置信度：确认（两个独立内部写分支、故障命中与同链第二写/冷读对照）；负责人②开发团，经用户转交。
- 风险接受：无；TC047保持FAIL，其余未验证分支与视觉缺口另列，不抵销失败。
- 影响与扩测：scan的alerted及finals的handledAt两分支均已确认；对应手动ack/restore/all及开关的独立保护证据保留。024的坏源设置/队列参数仍由E2完成，不能用本项替代。②采信0、③历史有效引用0，无可撤销项；不生成无依据的组合或重复TC。
- 修复尝试：无②新修复交接，连续/累计有效修复失败0/0；本轮故障注入和测试资产复核不是修复尝试。
- 未延期、未拒绝、未关闭；A/B可直接转交。编号expiry002仅预留于另一日历样本适用性复核，与本缺陷无关。


### TEST15修复接入（当前管理状态，2026-11-20T17:02:13.142247+08:00）

- 用户已转交②并提供最终修复交接；②原ID闭环，以[handoff-dev](../../development/project/handoff-dev.md)与[最终裁定](../../development/project/reviews/DEV-review-20261117-01/test15-verdict-recheck-2.md)为依据。③当前ready-for-regression，整链closed=否，尚无本次独立回归结果。
- 所在修复组最新基线attempt：TEST15-DATA-FIX-02（原FIX-01保留）；1255清单现场exact，冻结副本及完整目录源码在`../cycles/TEST-review-20261119-01/inputs/regression-test15-20261120/`。
- 原A/B发现事实及C建议保留为旧基线记录；其“未转交/无修复”等时点措辞由本节更新，不抹去历史。③有效修后回归失败当前0；②DATA-FIX01关联AD020、FIELDS-FIX01关联GATE01各1次源码失败保持原归属，不能逐BUG重复计数；原升级层级不重置。

### TEST15③已执行事实（待独立裁定）

- 消费时点：2026-11-20T21:36:18.042632+08:00；本轮真实模拟器/受控wx边界，基线source-baseline262及production35不变；本条仍ready-for-regression，原复现/影响是否足够由最终裁决官独立核，不由root预关。
- 已执行：047-E01–E07。普通/终局扫描首fail与同步throw→不重进home先阈值第二写→cold原alerted/ack/handled保全→再重入成功且不重复；阈值排队失败/成功、离页hold、ack/restore/all同因链与全停统计通过。E08/E09另有新expiry005，不归本缺陷修复失败。
- 原件：[本轮对账](../cycles/TEST-review-20261119-01/rounds/regress-test15/report.md)，段2对应results-mini与fixtures（同名参数）；视觉原样JSON及image/response摘要在同round。全段恢复已核，无真实外发/相册写；源文件及原暂存未变。
- 方法与计数：测试资产校准的早期红保留，不计产品/修复失败；本条未新增已确认修后FAIL，有效修复失败当前仍0。已有②组失败/升级沿原，不均摊或重置。所属完整TC未验边界保留到最终覆盖对账。

## C. 修复与复测建议（裁决官）

裁决官：判得明 /root/final_adjudication；2026-11-20；适用TEST-review-20261119-01设计v1.5及当前198文件冻结基线。以下建议不改变A/B事实、严重度或需求。

1. **问题摘要**：真实home内部scan/finals首写失败后，下一正常阈值写将失败alerted或handledAt带入磁盘并冷持久化；手动ack/restore/all保护通过不能覆盖此失败。
2. **定位**：已独立比对两组fixture→failed→second-threshold→cold-read：失败时items exact，第二写的items内差异分别A.alerted=''→3|T7、C.handledAt=null→失败时刻；故障各1/其他0，阈值15之后cold先于再次home。具体内存事务/回滚根因待②定位，不据字段现象猜定源码行。
3. **修法建议**：②确保内部扫描的业务状态只随成功提交生效，失败后当前内存/磁盘一致且下一无关写不能带出失败状态；保持正常去重、终局归档与重试语义。具体修法由②设计并说明共享影响。
4. **修改目的**：避免一次失败导致潜伏吞提醒或提前归档，使操作失败的反馈可信。
5. **复测标准**：回TC047 scan/finals原对象和真实onShow首写故障→不重入home的真实阈值第二写→overview冷读，alerted/ackAt/handledAt应维持原值，仅阈值允许变化；随后真实原动作重试才提交规则允许字段，旁物品exact。回手动ack/restore/all、开关、全局/分类统计、TC024队列清理互斥和031聚合。mixed null导致内部scan未触发的参数仍需可达条件与真实故障命中，hit0不能作保护通过。
