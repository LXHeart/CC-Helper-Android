# E2E-BUG-todo-001：损坏待办记录被静默排除并展示为正常空态

分类：产品实现；状态ready-for-regression；②映射/状态DEV-review-20261117-01/TEST15原ID，②已闭环；整链closed否。发现TEST-review-20261119-01 / round-1-A / E2E-TC-review-017 / attempt2；执行席/root/smoke_review_mini；需求核销/root/design_review_tests；2026-11-19 Asia/Shanghai。

## A. 回流合规区

1. 已确认依据：project/prd.md第128行明确记录不满足所属模块有效数据约定时，必须显示对应卡片读取失败，不能静默排除后伪称为零。todo/requirements/F-07-存储与导出.md第94–102行规定task必需对象字段，第137行规定存储损坏提示读取失败并给重试/清空出口。第66行仅允许dueISO=null或空字符串表示没定日期，不等于允许整条task=null。
2. 需求疑点核销：设计席独立核D214及旧M1–M11记录，未发现整条task=null可过滤的业务许可；D214只冻结信封键名/时间语义，M10涉及坏JSON/未知版本/缺键合法空。Q-TR-002据此由“待核”转“实现违约”；需求并无必须由用户选择的相反终态。
3. 预期/实际：本地合成合法todo信封tasks=[null]、version=1、updatedAt=数值；其余三个模块合法。应显示待办卡读取失败并保原文。实际overview todoError=false、todoDue=0、todoHint=还没有待办；实点查看进入pages/todo/index后loadError=false、empty=true、sections=[]。原始todo和主库字节均未改。本缺陷只指错误被伪装为空态，不声称磁盘数据已丢失。
4. 环境：原工程/Users/LXH/claude/CC Helper/miniprogram，AppID wxf4ae013f03f2847c，SDK3.18.0，screen375×812/window721；官方CLI与Node automator9420；源198文件冻结快照聚合c75f10794451…，HEAD9000bd6402f5e5ab037e79ccf58f4644b5e257bd及未提交快照。受控本地存储布景→真实冷启/查看入口；无真实网络/源码变更。
5. 复现：K6快照→仅将合成todo信封置tasks=[null]→官方冷刷新→读总览待办卡→实点查看待办→读取列表/同对象持久化。执行时间2026-11-19T13:22:56.797Z起，模块结果13:23:04.032Z；已K6 exact恢复。
6. 原件：cycles/TEST-review-20261119-01/fixtures/round-1-a/TC017-a2-todo-null-record-{fixture,seed-read,overview,module,wxml,check}.json；同周期rounds/round-1/results-mini-a-20261119-01.md TC017 attempt2/最终节。原执行报告“存疑”保留其当时事实，当前需求核销与BUG据设计席回传登记。JSON/WXML提供反例；没有为本项声称独立截图视觉已通过。

## B. 管理字段

- 严重度P2：损坏记录被隐藏，用户无法区分正常无待办与读取异常；目前原文保留，未证明不可逆数据丢失。处置优先级高；置信度确认（原运行反例+独立需求核销）。
- 责任②开发团，经用户转交；风险接受无。TC017仍为原有FAIL，只增加缺陷映射，不重复计算TC。
- 影响：project A29/a1、todo数据错误恢复/导出/后续写保护。原009/010/017/025及B清理分支保留，设计席按F-read/commit扩测规则核新增贡献；②采信0、③历史有效引用0，无可撤销项。
- 无新修复交接；连续/累计有效修复失败0/0。工具重试、需求核销不是修复尝试。未延期、未拒绝、未关闭。


### TEST15修复接入（当前管理状态，2026-11-20T17:02:13.142247+08:00）

- 用户已转交②并提供最终修复交接；②原ID闭环，以[handoff-dev](../../development/project/handoff-dev.md)与[最终裁定](../../development/project/reviews/DEV-review-20261117-01/test15-verdict-recheck-2.md)为依据。③当前ready-for-regression，整链closed=否，尚无本次独立回归结果。
- 所在修复组最新基线attempt：TEST15-DATA-FIX-02（原FIX-01保留）；1255清单现场exact，冻结副本及完整目录源码在`../cycles/TEST-review-20261119-01/inputs/regression-test15-20261120/`。
- 原A/B发现事实及C建议保留为旧基线记录；其“未转交/无修复”等时点措辞由本节更新，不抹去历史。③有效修后回归失败当前0；②DATA-FIX01关联AD020、FIELDS-FIX01关联GATE01各1次源码失败保持原归属，不能逐BUG重复计数；原升级层级不重置。

### TEST15③已执行事实（待独立裁定）

- 消费时点：2026-11-20T21:36:18.042632+08:00；本轮真实模拟器/受控wx边界，基线source-baseline262及production35不变；本条仍ready-for-regression，原复现/影响是否足够由最终裁决官独立核，不由root预关。
- 已执行：017-T01–T04。纯null与mixed总览/列表错误非正常空态/部分计数，raw exact；due空兼容及旧裸数组读取全部可见/零写；旧旁条缺可选doneAt仅合法写补null经v1.7设计核定。错误态独立visual1 PASS。
- 原件：[本轮对账](../cycles/TEST-review-20261119-01/rounds/regress-test15/report.md)，段1对应results-mini与fixtures（同名参数）；视觉原样JSON及image/response摘要在同round。全段恢复已核，无真实外发/相册写；源文件及原暂存未变。
- 方法与计数：测试资产校准的早期红保留，不计产品/修复失败；本条未新增已确认修后FAIL，有效修复失败当前仍0。已有②组失败/升级沿原，不均摊或重置。所属完整TC未验边界保留到最终覆盖对账。

## C. 修复与复测建议（裁决官）

裁决官：判得明 /root/final_adjudication；2026-11-20；适用TEST-review-20261119-01设计v1.5及当前198文件冻结基线。以下建议不改变A/B事实、严重度或需求。

1. **问题摘要**：合法信封中的整条task=null被静默隐藏，总览和列表呈正常空态，无法区分损坏源与合法无记录；该只读反例未修改磁盘。
2. **定位**：TC017-a2-todo-null-record的真实冷启/查看入口及原raw支持错误态缺失；Q-TR-002已由源规格核销为实现违约，不再等待业务选择。具体读取/归一化实现待②定位。
3. **修法建议**：区分整条记录无效与dueISO为空的合法兼容，按project A29及todo F07损坏源要求展示错误及可操作恢复出口，同时保全原始集合。具体修法由②决定；与todo002/003可能共用处理路径但尚不能合并已确认用户行为或假定同因。
4. **修改目的**：使用户知晓数据异常且保留后续诊断/恢复机会，避免伪零误导。
5. **复测标准**：回TC017纯null与null+合法条，核总览错误卡/列表读取失败、其余卡可用、raw不变；真空、合法dueISO=null/空串和旧字段对照不得误报。解除坏源后从真实恢复入口核目标键新读；回009/010、025和todo003各真实写入路径，分别证明显示、导出与持久化保护，不以其中一项通过代签另外两项。
