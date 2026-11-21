# E2E-BUG-ledger-003：不可计算金额被显示为零元并计入账目汇总

分类：产品实现；状态：ready-for-regression；②映射/状态：DEV-review-20261117-01/TEST15原ID，②已闭环；整链closed：否。
发现：TEST-review-20261119-01 / round-1-A / E2E-TC-review-017 / attempt2，执行席/root/smoke_review_mini，2026-11-19 Asia/Shanghai。

## A. 回流合规区

1. 依据：ledger需求2026-11-16-4，`docs/requirements/ledger/requirements/F-01-记账首页与账目列表.md`第77行：“金额等必要数据无法可靠计算时展示读取异常，不造0值”；F-01-AC-09“显示错误与重试，不伪空态、不清数据”；project A29总览聚合无效输入规则。
2. 预期：合成记录TR19-A-ledger的amountFen='bad'不能可靠计算，模块显示读取异常且保原值，不能渲染为零元有效账目。实际：总览ledgerError=true；真实查看到记账页loadError=false、monthEmpty=false、summary支出0.00/1笔；今天组同id的amountText='0.00'、组支出¥0.00/1笔。原始主库和todo未改。
3. 环境：原工程miniprogram/AppID wxf4ae013f03f2847c，SDK3.18.0，screen375×812/window721；官方CLI+已装Node automator9420。198生产文件冻结聚合c75f10794451…；HEAD9000bd6402f5e5ab037e79ccf58f4644b5e257bd及未提交快照。只注入本轮本地合成存储，真实总览/查看入口，无真实资金/外部请求。
4. 复现：快照K6→仅污染上述金额，日期使用有效当日、分类food，其他模块合法→冷启总览→点击记账查看→读取摘要/日期组/同id金额与原存储。截图与WXML均留，批末已按原存在位精确恢复K6。
5. 证据：`cycles/TEST-review-20261119-01/fixtures/round-1-a/TC017-a2-ledger-uncalculable-amount-{fixture,seed-read,module,wxml,check}.json`；`screenshots/round-1-a/TC017-a2-ledger-uncalculable-amount-01.png`；`rounds/round-1/results-mini-a-20261119-01.md` TC017补证。check明示mainRawSame=true/todoRawSame=true及对应零元组。截图可见文字已由独立视觉复核，原生页面数据+WXML亦提供业务反例。

6. 独立视觉复核：/root/visual_review_smoke通过原生functions.view_image读取实际像素，V-A-08=fail；原样回传 `cycles/TEST-review-20261119-01/rounds/round-1/visual-judge-a-20261119-01.jsonl`，对应图hash/作者见同名provenance。与页面数据/WXML反例一致。

## B. 管理字段

- 严重度P1：必要金额损坏被伪装为有效零元并进入账目条数/汇总，用户可能据错误金额理解账目；原始记录未被修改，不称实际资金损失。
- 处置优先级高；置信度确认；负责人②开发团，经用户转交。未获得风险接受。
- TC017保持FAIL，同时保留其他参数的独立通过及未验事实。影响009/017/025/031与记账统计相邻入口；受影响矩阵已含不可计算金额，设计席后续核映射及必要增补。②采信0/③历史有效引用0，无撤销项。
- 无新修复交接；连续/累计有效修复失败0/0。工具/夹具补证不算修复尝试。未延期/未拒绝/未关闭。


### TEST15修复接入（当前管理状态，2026-11-20T17:02:13.142247+08:00）

- 用户已转交②并提供最终修复交接；②原ID闭环，以[handoff-dev](../../development/project/handoff-dev.md)与[最终裁定](../../development/project/reviews/DEV-review-20261117-01/test15-verdict-recheck-2.md)为依据。③当前ready-for-regression，整链closed=否，尚无本次独立回归结果。
- 所在修复组最新基线attempt：TEST15-FIELDS-FIX-02（原FIX-01保留）；1255清单现场exact，冻结副本及完整目录源码在`../cycles/TEST-review-20261119-01/inputs/regression-test15-20261120/`。
- 原A/B发现事实及C建议保留为旧基线记录；其“未转交/无修复”等时点措辞由本节更新，不抹去历史。③有效修后回归失败当前0；②DATA-FIX01关联AD020、FIELDS-FIX01关联GATE01各1次源码失败保持原归属，不能逐BUG重复计数；原升级层级不重置。

### TEST15③已执行事实（待独立裁定）

- 消费时点：2026-11-20T21:36:18.042632+08:00；本轮真实模拟器/受控wx边界，基线source-baseline262及production35不变；本条仍ready-for-regression，原复现/影响是否足够由最终裁决官独立核，不由root预关。
- 已执行：017-L01/L02/L05、009-L01。单bad及mixed首页/统计/详情/分类错误且raw零改写；同页修源和IO失败后的retry产生目标main新读并恢复246.90；可靠数字字符串模块123.46与strict总览/App导出拒绝分开验证。错误态visual3-02 PASS。
- 原件：[本轮对账](../cycles/TEST-review-20261119-01/rounds/regress-test15/report.md)，段3对应results-mini与fixtures（同名参数）；视觉原样JSON及image/response摘要在同round。全段恢复已核，无真实外发/相册写；源文件及原暂存未变。
- 方法与计数：测试资产校准的早期红保留，不计产品/修复失败；本条未新增已确认修后FAIL，有效修复失败当前仍0。已有②组失败/升级沿原，不均摊或重置。所属完整TC未验边界保留到最终覆盖对账。

## C. 修复与复测建议（裁决官）

裁决官：判得明 /root/final_adjudication；2026-11-20；适用TEST-review-20261119-01设计v1.5及当前198文件冻结基线。以下建议不改变A/B事实、严重度或需求。

1. **问题摘要**：amountFen='bad'被展示为0.00并计入1笔/组汇总；必要金额无法可靠计算却伪装为有效账目。原文未改，本单不声称真实资金损失。
2. **定位**：已核TC017-a2原fixture、module及storage：同id坏金额保留，loadError=false、summary与items.amountText均0.00；具体归一化/计算根因待②定位，不能仅凭零值猜定某行代码。
3. **修法建议**：在模块金额参与展示/统计前执行当前契约允许的可计算性判断，失败显示读取异常及恢复出口并保全原文；禁止用缺省零掩盖坏输入。具体修法待②。ledger模块可可靠计算的数字字符串兼容与project聚合的整数分校验分别遵循源规则，不能机械一律拒绝或一律转零。
4. **修改目的**：恢复账目金额和条数的可信性，阻止坏数据产生正常零元结论。
5. **复测标准**：回TC017原bad金额单条及mixed合法旁账，真实总览/模块入口显示规定错误，不能出现有效0元账/误导汇总，其他卡可用、raw不变；合法整数及既有数字字符串对照按各边界正确。修复源后以真实重试核目标主库新读与同id恢复；再回009、025和031，以及影响到的新增/编辑/删除失败后第二写与冷读，确认不潜伏清洗坏条。
