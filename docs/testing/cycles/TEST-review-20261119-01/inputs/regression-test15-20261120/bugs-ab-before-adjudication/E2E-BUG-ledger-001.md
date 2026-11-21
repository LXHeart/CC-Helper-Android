# E2E-BUG-ledger-001：总览快捷新增账目保存后回总览，未进入记账首页

分类：产品实现；状态：ready-for-regression。②BUG映射/状态：DEV-review-20261117-01/TEST15原ID，②已闭环；整链closed：否。
发现：TEST-review-20261119-01 / smoke / run20261119-01 / attempt1，小程序执行席 /root/smoke_review_mini，2026-11-19 Asia/Shanghai。关联E2E-TC-review-002；共享影响project A21与四模块新增来源。

## A. 回流合规区（主理人依据实际回传）

1. 依据：现行ledger F-02《手动记一笔》§保存与返回第28行、F-02-AC-10：“新增保存成功返回记账首页”；project F-01-A21要求各新增成功按模块规则返回。需求ledger/project=2026-11-16-4。未保存取消回原来源是另一分支，不代替成功保存规则。
2. 预期：总览“记一笔”→输入合法本月账目→保存成功进入本月记账首页，可找到该记录。实际：金额123.45已存为amountFen=12345，1条；850ms后与独立后续查询均为pages/overview/index、单页栈。
3. 环境：本机原生微信模拟器，项目miniprogram；SDK3.18.0、375×812/window721；官方cli auto同工程9420+现成miniprogram-automator0.13.0；实际真实tap/input/保存，无网络识别。源码inputs/source-baseline.json 198文件c75f10794451…，HEAD9000bd6402f5e5ab037e79ccf58f4644b5e257bd加未提交改动；设计v1.0。本机合成测试用户/对象，不是真实资金。
4. 复现：冷起总览→点击.q-ledger→真实输入123.45、分类食品、备注TR19-L-002→保存→稳定读取当前页/栈及同对象存储。对象id led_1795086518105_1；后续独立查仍回总览。
5. 证据：cycles/TEST-review-20261119-01/rounds/smoke/results-mini-20261119-01.md §E2E-TC-review-002；fixtures/smoke-01/002-saved.json、002-after-save-settled.json；screenshots/smoke中的002-a1-01-saved.png（确切路径以results为索引）。截图尚待视觉席，但导航/持久化断言已有运行数据，不以截图替代交互。

## B. 管理字段

- defect_severity=P2：保存内容正确，可手动打开记账模块找到记录，成功后的业务去向违反已确认需求。
- 独立处置优先级：中；置信度：确认；负责人：②开发团（经用户转交）。
- 风险接受：未获接受；用例为本轮必需P1，不能因缺陷P2就豁免其FAIL。
- 影响：同一总览快捷来源/保存返回规则；计划003/004与028/029/031是相关复验集合，其他本地行为可经真实模块入口继续。②采信/③历史引用本轮为0，无可撤销采信；原42条分母不变。
- 修复索引：无，本轮未有修复交接。连续/累计有效修复失败0/0；本次测试发现不算修复失败。后续新基线核diff，回归原002及来源影响用例/必要冒烟。
- 未延期/未拒绝/未关单；待用户转交②。


### TEST15修复接入（当前管理状态，2026-11-20T17:02:13.142247+08:00）

- 用户已转交②并提供最终修复交接；②原ID闭环，以[handoff-dev](../../development/project/handoff-dev.md)与[最终裁定](../../development/project/reviews/DEV-review-20261117-01/test15-verdict-recheck-2.md)为依据。③当前ready-for-regression，整链closed=否，尚无本次独立回归结果。
- 所在修复组最新基线attempt：TEST15-FIELDS-FIX-02（原FIX-01保留）；1255清单现场exact，冻结副本及完整目录源码在`../cycles/TEST-review-20261119-01/inputs/regression-test15-20261120/`。
- 原A/B发现事实及C建议保留为旧基线记录；其“未转交/无修复”等时点措辞由本节更新，不抹去历史。③有效修后回归失败当前0；②DATA-FIX01关联AD020、FIELDS-FIX01关联GATE01各1次源码失败保持原归属，不能逐BUG重复计数；原升级层级不重置。

### TEST15③已执行事实（待独立裁定）

- 消费时点：2026-11-20T21:36:18.042632+08:00；本轮真实模拟器/受控wx边界，基线source-baseline262及production35不变；本条仍ready-for-regression，原复现/影响是否足够由最终裁决官独立核，不由root预关。
- 已执行：002-L01。总览记一笔真实保存唯一12345分后回ledger首页与正确日期组，回总览新算；取消回原page/scroll零写。
- 原件：[本轮对账](../cycles/TEST-review-20261119-01/rounds/regress-test15/report.md)，段1对应results-mini与fixtures（同名参数）；视觉原样JSON及image/response摘要在同round。全段恢复已核，无真实外发/相册写；源文件及原暂存未变。
- 方法与计数：测试资产校准的早期红保留，不计产品/修复失败；本条未新增已确认修后FAIL，有效修复失败当前仍0。已有②组失败/升级沿原，不均摊或重置。所属完整TC未验边界保留到最终覆盖对账。

