# E2E-BUG-weight-002：非空体重记录列表缺少新增入口

分类：产品实现；状态：ready-for-regression。②BUG映射/状态：DEV-review-20261117-01/TEST15原ID，②已闭环；整链closed：否。
发现：TEST-review-20261119-01 / round-1-C / TC028-a4-populated-list；执行席/root/round1_c_mini，2026-11-20 Asia/Shanghai。关联E2E-TC-review-028及029的列表新增来源。weight-001为前周期历史编号，不复用。

## A. 回流合规区

1. 已确认依据：weight需求2026-11-16-4，`docs/requirements/weight/requirements/F-02-手动记一次体重.md`第77行要求记录列表新建保来源滚动/锚点，保存回列表定位新条，取消回原列表位置；第160行F-02-AC-22明确“记录列表已滚动→新增→语音辅助返回”。PRD第63行说明记录管理入口在空态和长列表都可达。预期非空列表也能发起新增。
2. 实际：布置24条合法体重记录后，真实从总览进入体重首页→全部记录→滚动500；运行页`pages/weight/list`的button集合为空，完整`.page`控件树只有日期分组、记录行及“没有更多了”，无新增入口，无法开始需求所列长列表新增/语音辅助链。执行席补核非button节点仅记录详情、usingComponents={}、无自定义底栏，原生导航只有返回及微信菜单；并非仅凭button为空判定。限定为该非空列表场景；空列表、新建首页及趋势入口独立验证，不声称所有来源均不可新增。
3. 环境：原工程`/Users/LXH/claude/CC Helper/miniprogram`，AppID wxf4ae013f03f2847c，SDK3.18.0、screen375×812/windowHeight721，官方CLI0.3.11、Node automator0.13.0连接原9420。198生产文件基线`inputs/source-baseline.json`聚合c75f10794451b964d4c6bed4c968d425560d3fbea7bce2058a883d908720be90；HEAD9000bd6402f5e5ab037e79ccf58f4644b5e257bd及接入冻结修改。合成本机数据，无真实网络/AI、无业务代码修改。
4. 复现：精确快照K6及既存额外键→布置TR19-C-028-0至23合法记录→官方冷刷新→真实总览/体重首页/全部记录→滚动500→读取页面、完整控件树和按钮集合。页面原件时间2026-11-19T17:01:00.639Z（本地11月20日01:01）；栈overview→weight/index→weight/list。该组结束K6及extra精确恢复、cold新读、hook解除、pending=none。
5. 原证据：`cycles/TEST-review-20261119-01/fixtures/round-1-c/TC028-a4-populated-list-list.json`、`TC028-a4-populated-list-controls.json`及对应restoration；截图`cycles/TEST-review-20261119-01/screenshots/round-1-c/TC028-a4-populated-list-01-list.png`；执行事实见`rounds/round-1/results-mini-c-20261119-01.md`的028逐组台账及最终核销。C-V03独立原生读图FAIL：该滚动画面内未见新增入口（原样回传visual-judge-c-20261120-01.jsonl）；整页功能偏差仍依据实际入口及完整控件树，不把单图扩大为整页证明。

## B. 管理字段

- defect_severity=P2：长列表用户无法按要求直接新增并保列表来源，仍有首页等独立新建入口；未发现本缺陷导致记录覆写或丢失。
- 处置优先级：中；置信度：确认（执行席真实运行控件及明确AC）；负责人②开发团，经用户转交。
- 风险接受：无。TC028为P1必需用例，其他入口通过不能消除此失败。
- 影响与扩测：F-02-AC-22的列表新增→语音辅助→取消/保存定位；保留028非空/空态对照、029来源保存定位与C十分钟来源/辅助探索。已有选集覆盖影响面，不减少任何用例；②采信与③历史有效引用均0，无撤销项。源未修前非空列表新增后续链为依赖阻塞，独立home/stats/edit继续。
- 修复尝试：尚无②新修复基线，连续/累计有效修复失败0/0；工具或测试夹具更正不计。
- 未延期、未拒绝、未关闭；A/B足以转交，不等待源码定位。


### TEST15修复接入（当前管理状态，2026-11-20T17:02:13.142247+08:00）

- 用户已转交②并提供最终修复交接；②原ID闭环，以[handoff-dev](../../development/project/handoff-dev.md)与[最终裁定](../../development/project/reviews/DEV-review-20261117-01/test15-verdict-recheck-2.md)为依据。③当前ready-for-regression，整链closed=否，尚无本次独立回归结果。
- 所在修复组最新基线attempt：TEST15-FIELDS-FIX-02（原FIX-01保留）；1255清单现场exact，冻结副本及完整目录源码在`../cycles/TEST-review-20261119-01/inputs/regression-test15-20261120/`。
- 原A/B发现事实及C建议保留为旧基线记录；其“未转交/无修复”等时点措辞由本节更新，不抹去历史。③有效修后回归失败当前0；②DATA-FIX01关联AD020、FIELDS-FIX01关联GATE01各1次源码失败保持原归属，不能逐BUG重复计数；原升级层级不重置。

### TEST15③已执行事实（待独立裁定）

- 消费时点：2026-11-20T21:36:18.042632+08:00；本轮真实模拟器/受控wx边界，基线source-baseline262及production35不变；本条仍ready-for-regression，原复现/影响是否足够由最终裁决官独立核，不由root预关。
- 已执行：028-W01、029-W01/W07。24条非空列表scroll500新增热区实测≥44×44可见可tap；受控语音回同表单保135斤，取消回同list/scroll500，重开空值今日偏好；列表保存唯一67500g、原page新id row top96/bottom141/window721、旁24 exact；四来源保存返程通过。visual3-03入口可见PASS；native/真实AI旧边界保持。
- 原件：[本轮对账](../cycles/TEST-review-20261119-01/rounds/regress-test15/report.md)，段3对应results-mini与fixtures（同名参数）；视觉原样JSON及image/response摘要在同round。全段恢复已核，无真实外发/相册写；源文件及原暂存未变。
- 方法与计数：测试资产校准的早期红保留，不计产品/修复失败；本条未新增已确认修后FAIL，有效修复失败当前仍0。已有②组失败/升级沿原，不均摊或重置。所属完整TC未验边界保留到最终覆盖对账。

## C. 修复与复测建议（裁决官）

裁决官：判得明 /root/final_adjudication；2026-11-20；适用TEST-review-20261119-01设计v1.5及当前198文件冻结基线。以下建议不改变A/B事实、严重度或需求。

1. **问题摘要**：24条非空记录列表滚动后没有可达新增入口，阻断AC22要求的“列表→新增→语音辅助→返回/保存定位”链；首页和空列表入口可用。
2. **定位**：C028-a4的真实页面身份、完整运行控件树/非button核查及C-V03共同支持入口缺失；截图仅证当前画面。具体页面/组件根因待②定位。
3. **修法建议**：按weight F02-AC22及来源规则恢复长列表可达的新建入口，携带原列表滚动/锚点；保存定位新条、取消回原位。入口形式和具体修法由②按既有原型确定。
4. **修改目的**：使长列表用户能完成已承诺的来源连续操作。
5. **复测标准**：回TC028原24条列表、真实滚动500后从可见入口新增→填135斤→受控语音辅助返回原表单→取消，核原page/滚动/值与零提交；重开为新空表/今日/偏好单位。回TC029同来源首写失败保稿/重试唯一、成功回列表定位新id，并回归home/空list/stats/overview与详情编辑来源、TC031聚合。真实服务仍属041，不能用受控候选代签。
