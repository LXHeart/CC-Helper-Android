# E2E-BUG-expiry-004：坏物品并存时关闭统计已落盘但关闭事件缺失

分类：产品实现；状态：reopened。②BUG映射/状态：DEV-review-20261117-01/TEST15原ID，②已闭环；整链closed：否。
发现：TEST-review-20261119-01 / round-1-E2 / TC024统计坏源参数；执行席/root/round1_e2_mini，2026-11-20 Asia/Shanghai。

## A. 回流合规区

1. 依据：expiry需求2026-11-16-4，`docs/requirements/expiry/requirements/F-05-设置.md:30`明确关闭动作`analytics_toggle`必须在落盘成功后照发，附带设备/业务上下文仅device_id且不含item_count（§12定义的enabled动作字段保留）；对应F-05-AC-04/DoD57（该文64行）。设计v1.4正式映射F-05-AC-04/a1→TC024；不能把关闭后不再产生普通事件解释成关闭事件也应缺失。
2. 预期与实际：同源items含null及合法物品，原analytics/raw与UI都true，无清理交错、维护前后都false。真实点击使用数据开关一次后主库写成功，toast“已关闭使用数据统计”，新读analytics=false，但650ms后reportEvent事件计数仍0，页面data.analytics仍true。原物品集合精确保留。此处界面事实为运行状态，不冒称独立像素已判；主要确认偏差是规定的关闭事件未产生。
3. 环境与基线：原工程`/Users/LXH/claude/CC Helper/miniprogram`，AppID wxf4ae013f03f2847c、SDK3.18.0、CLI0.3.11/Codex、automator0.13.0/9420。198源码`inputs/source-baseline.json`、HEAD9000bd6402f5e5ab037e79ccf58f4644b5e257bd及冻结未提交内容；E2预检源码/暂存不变。
4. 复现：D222精确快照→合成坏/合法物品混合且analytics=true→预置本地wx.reportEvent/request监测边界（均不真实外发）→真实进入设置/通用→读取raw与UI true→点击真实switch→新读取主库、页面、事件及维护状态→等待观测窗口后再取原件→精确恢复。无页面handler/setData业务绕行。
5. 独立正控：相同边界、合法物品源，真实true→false开关操作后raw/UI均false，`reportEvent`收到恰1次analytics_toggle、outbound=false，request0，原记录exact。已排除监测通道盲区。混合源清理交错两参数同样未观测关闭事件，初期BLOCKED解释保留；无交错最小确认后撤回该“仅缺证据”的暂定结论。
6. 证据：`cycles/TEST-review-20261119-01/fixtures/round-1-e2/TC024-e2-analytics-mixed-isolated-check.json`及同前缀before/after/boundary/恢复原件；`TC024-e2-analytics-legal-control-check.json`为正控。mixed check记录before/afterMaintenance=false、beforeRawAnalytics=true/after=false、afterRenderedAnalytics=true、events=[]、requestCount=0、recordsExact=true及setStorage/toast实际调用。官方console检索结果空，不据此推断从未异常；静态item_count线索不作为确认根因。

## B. 管理字段

- defect_severity=P2：明确的关闭事件和设置状态更新义务未兑现，后台无法区分设备退出统计。未发现关闭后泄露数据或真实上报；本轮所有出网均被受控阻断。
- 处置优先级：中；置信度：确认（真实落盘/事件观测、同边界合法正控、无交错隔离）；负责人②开发团，经用户转交。
- TC024保持FAIL，增加本统计贡献；原todo003队列坏记录丢失是不同已确认问题，不能合并根因。v1.4源AC04/a1已映射此FAIL，a2/a3另待最小补证，不增加用例分母。
- 影响与扩测：原024混合统计fail/success交错及同一隔离正控已完成；其余普通关闭后无新事件保护、main/todo队列和key阻断按自身证据保留。不据此推断所有坏源或所有统计事件均失败。
- ②采信/③历史有效引用0；无修复交接，连续/累计有效修复失败0/0；未延期、未拒绝、未关闭，风险接受无。


### TEST15修复接入（当前管理状态，2026-11-20T17:02:13.142247+08:00）

- 用户已转交②并提供最终修复交接；②原ID闭环，以[handoff-dev](../../development/project/handoff-dev.md)与[最终裁定](../../development/project/reviews/DEV-review-20261117-01/test15-verdict-recheck-2.md)为依据。③当前ready-for-regression，整链closed=否，尚无本次独立回归结果。
- 所在修复组最新基线attempt：TEST15-DATA-FIX-02（原FIX-01保留）；1255清单现场exact，冻结副本及完整目录源码在`../cycles/TEST-review-20261119-01/inputs/regression-test15-20261120/`。
- 原A/B发现事实及C建议保留为旧基线记录；其“未转交/无修复”等时点措辞由本节更新，不抹去历史。③有效修后回归失败当前0；②DATA-FIX01关联AD020、FIELDS-FIX01关联GATE01各1次源码失败保持原归属，不能逐BUG重复计数；原升级层级不重置。

### TEST15当前回归失败（2026-11-20T19:12:28.686021+08:00）

- ③对TEST15-DATA-FIX-02实际回归：R15-024-T01无交错mixed关闭、T02首写失败/同页retry/hold时序、T04上报边界throw均通过；原有清理交错范围R15-024-T03的fail与success两个成员仍FAIL，故本BUG重新打开，整链closed=否。不是新BUG，也不把已修正无交错分支重新称失败。
- A区当前复现增量：合成mixed物品、真实analytics关闭写hold→真实全清确认（平台确认受控）→释放关闭写成功→分别全清首删失败补偿/全清成功。两分支关闭落盘成功后均有“已关闭使用数据统计”toast，但reportEvent总计0，必需analytics_toggle缺失；普通事件0、pending0/holds0/outbound0、数据保护成员通过。success分支关闭提交及清理journal快照analytics=false，随后全清成功主库被删除；不声称清空后仍存在false主库。
- 原始证据：`../cycles/TEST-review-20261119-01/rounds/regress-test15/results-mini-segment2-20261120.md`中R15-024-T03；`../cycles/TEST-review-20261119-01/fixtures/regress-test15-segment2/R15-024-T03-fail-check.json`与`R15-024-T03-success-check.json`、各after-boundary原件。fail时序关闭success seq3→关闭toast7→已关闭快照journal20→首删除fail24/25→补偿toast44，事件0；success同关闭success3/toast7/journal20→删除24起→清理成功toast36，事件0。T01/T02同受控通道正控排除监测盲区。
- 基线：本轮冻结262目录文件、198生产范围、35改动，production35 aggregate=0f6f6a3c99b564a6c215d6a4214040ac06d6397cb818c9ed615aeeecdc299b06；TEST15契约v1.2，设计v1.7。实际操作时点19:05 Asia/Shanghai，执行席/root/test15_regression_segment2。
- B区当前：P2/确认/负责人②，经用户转交；TC024当前统计贡献FAIL。此次唯一有效修复尝试TEST15-DATA-FIX-02计③修后连续/累计失败1/1，两个交错成员不重复计次；②原DATA-FIX01组失败和已用AD020升级保持原归属，不均摊到每BUG，不重置或自动重复升级。新无交错正控和普通字段检查不抵销原交错失败。C区待本轮裁决官独立更新，root不定源码根因。

## C. 修复与复测建议（裁决官）

裁决官：判得明 /root/final_adjudication；2026-11-20；适用TEST-review-20261119-01设计v1.5及当前198文件冻结基线。以下建议不改变A/B事实、严重度或需求。

1. **问题摘要**：mixed items含null时，真实关闭统计已成功落盘且有关闭toast，但受控reportEvent没有关闭事件；同边界合法源恰1次。独立隔离无清理/维护，已排除仅清理交错和监测盲区。
2. **定位**：E2 mixed-isolated的before/after/boundary与legal-control支持关闭提交后事件处理差异，页面data仍true只作运行辅助事实；console无匹配不证明未抛异常，具体根因待②定位，不依据静态item_count线索直接定修法。
3. **修法建议**：②使关闭成功后按完整白名单发送恰一次analytics_toggle，不能因旁存坏记录跳过必要事件，不能临时打开analytics凑上报。PRD1319/1393/1395规定enabled为字符串false，统一session_id/device_id保留，排除item_count/内容/密钥；具体修法由②确定。
4. **修改目的**：兑现关闭动作本身的事件契约与持续关闭状态，保持隐私承诺。
5. **复测标准**：回TC024原无交错mixed及合法正控，核真实switch、raw/实际checked=false、事件恰1且发生于成功落盘之后、旁记录exact；首关闭写失败必须raw/控件true且事件0，解除后同页真实重试。重复最后补证的hold0事件→成功回调→唯一事件时序、完整payload、普通阈值动作事件0及cold关闭；再回原fail/success清理交错。a2/a3在当前合法源已PASS不是本缺陷修复，mixed a1仍FAIL。仅受控客户端证据，不外推后台收取。
