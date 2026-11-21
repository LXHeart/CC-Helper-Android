# E2E-BUG-weight-003：体重保存中按钮未禁用

分类：产品实现；状态：ready-for-regression。②BUG映射/状态：DEV-review-20261117-01/TEST15原ID，②已闭环；整链closed：否。
发现：TEST-review-20261119-01 / round-1-C / TC029-a4-hold-disabled；执行席/root/round1_c_mini，2026-11-20 Asia/Shanghai；关联E2E-TC-review-029。

## A. 回流合规区

1. 已确认依据：weight需求2026-11-16-4，`docs/requirements/weight/requirements/F-02-手动记一次体重.md`第132行及第155行F-02-AC-17要求快速连点只产生一条记录，且“保存中按钮禁用”。当前coverage的weight/F-02-AC-17/a1同时保留这两个必需断言，不以数据防重代替按钮禁用。
2. 预期与实际：真实输入135斤并点击保存；受控wx.setStorage暂缓回调，使真实写入仍在途。页面saving=true、文字“保存中”，实际元素property('disabled')及attribute均为字符串`false`，完整节点`<button class="btn-primary save-btn" disabled="false">保存中</button>`；按钮没有进入要求的禁用状态。连续点击期间仅一个pending写，解除回调后仅一条67500g记录，数据防重成立；本缺陷不声称重复记录或写入丢失。
3. 环境：原工程`/Users/LXH/claude/CC Helper/miniprogram`，AppID wxf4ae013f03f2847c；SDK3.18.0，screen375×812/windowHeight721，官方CLI0.3.11及Node automator0.13.0原9420。198生产文件基线`inputs/source-baseline.json`聚合c75f10794451b964d4c6bed4c968d425560d3fbea7bce2058a883d908720be90；HEAD9000bd6402f5e5ab037e79ccf58f4644b5e257bd及接入冻结修改。
4. 复现：精确快照K6与extra→本地合成空记录源→真实进入体重新增/填135斤→仅在wx存储边界hold首次写入→真实保存→新读实际按钮property/attribute/WXML及saving状态→再次tap→检查一个pending写→释放→读取唯一67500g记录→恢复及cold新读。受控边界只延长真实保存中的观察窗口，不直接修改页面data/调用页面业务方法。
5. 原证据：`cycles/TEST-review-20261119-01/fixtures/round-1-c/TC029-a4-hold-disabled-property.json`、同前缀holding/double-boundary/check/restoration；执行报告`rounds/round-1/results-mini-c-20261119-01.md`的029及a4记录；截图同前缀01-saving.png由C-V04独立判定“保存中”文字PASS，原样回传visual-judge-c-20261120-01.jsonl。禁用状态依据实际元素属性，截图只补“保存中”等可见内容，不替代交互与持久化证据。TC042-a1-empty-control以同SDK实际读取空值保存按钮disabled字符串`true`作正控，与保存中字符串`false`对照，未把字符串类型误判为布尔值。

## B. 管理字段

- defect_severity=P2：明确交互状态偏离需求，当前已验证内部防重有效，未见重复或丢失记录。
- 处置优先级：中；置信度：确认（真实在途写、元素属性、对应源AC）；负责人②开发团，经用户转交。
- 风险接受：无。029为P1必需用例，必须保留此失败及其他依赖缺口。
- 影响与扩测：体重新建/共用编辑表单的在途保存状态及防重；029现有四可达新增来源、编辑失败/hold重试、同id冷读与042可操作布局继续保留。其他模块的禁用要求按各自AC，不将本问题泛化为全局防重失效。②采信0/③历史有效引用0，无撤销项。
- 修复尝试：无②新修复基线，连续/累计有效修复失败0/0；wx受控测试与资产修订不计修复尝试。
- 未延期、未拒绝、未关闭；A/B足以转交。


### TEST15修复接入（当前管理状态，2026-11-20T17:02:13.142247+08:00）

- 用户已转交②并提供最终修复交接；②原ID闭环，以[handoff-dev](../../development/project/handoff-dev.md)与[最终裁定](../../development/project/reviews/DEV-review-20261117-01/test15-verdict-recheck-2.md)为依据。③当前ready-for-regression，整链closed=否，尚无本次独立回归结果。
- 所在修复组最新基线attempt：TEST15-FIELDS-FIX-02（原FIX-01保留）；1255清单现场exact，冻结副本及完整目录源码在`../cycles/TEST-review-20261119-01/inputs/regression-test15-20261120/`。
- 原A/B发现事实及C建议保留为旧基线记录；其“未转交/无修复”等时点措辞由本节更新，不抹去历史。③有效修后回归失败当前0；②DATA-FIX01关联AD020、FIELDS-FIX01关联GATE01各1次源码失败保持原归属，不能逐BUG重复计数；原升级层级不重置。

### TEST15③已执行事实（待独立裁定）

- 消费时点：2026-11-20T21:36:18.042632+08:00；本轮真实模拟器/受控wx边界，基线source-baseline262及production35不变；本条仍ready-for-regression，原复现/影响是否足够由最终裁决官独立核，不由root预关。
- 已执行：029-W01/W02、042-W01。新增及编辑首fail同页重试hold，真实disabled为string true、第二tap仅一写；release唯一新id或同id更新/元字段/旁账/cold通过；空值disabled实际tap零写作正控。visual3-03两个保存中文字与按钮可见PASS，不以像素替禁用属性证。
- 原件：[本轮对账](../cycles/TEST-review-20261119-01/rounds/regress-test15/report.md)，段3对应results-mini与fixtures（同名参数）；视觉原样JSON及image/response摘要在同round。全段恢复已核，无真实外发/相册写；源文件及原暂存未变。
- 方法与计数：测试资产校准的早期红保留，不计产品/修复失败；本条未新增已确认修后FAIL，有效修复失败当前仍0。已有②组失败/升级沿原，不均摊或重置。所属完整TC未验边界保留到最终覆盖对账。

## C. 修复与复测建议（裁决官）

裁决官：判得明 /root/final_adjudication；2026-11-20；适用TEST-review-20261119-01设计v1.5及当前198文件冻结基线。以下建议不改变A/B事实、严重度或需求。

1. **问题摘要**：真实保存中saving=true、按钮文字“保存中”，但元素disabled为false；当前内部防重只落一条的正证保留。
2. **定位**：已核TC029-a4-hold-disabled-property的property/attribute/WXML，结合TC042空值disabled=true正控；不是仅凭按钮颜色推断可点。按钮状态绑定具体根因待②定位。
3. **修法建议**：保存进行中使控件进入真正禁用态，同时保留已有提交防重及成功/失败后的正确恢复；具体实现待②确定，不能只改文案或颜色。
4. **修改目的**：兑现weight F02-AC17的交互反馈和防重复操作双重要求。
5. **复测标准**：回TC029原真实输入/保存，在wx写回调hold期间核saving/实际disabled为真、第二次真实操作无额外提交，释放后仅一条67500g；失败后字段/来源保留且按钮可重试，重试唯一。覆盖共用编辑表单同id保护和四可达来源；回TC042不滚动可见/可操作。图像只证文字外观，禁用与持久化仍须元素及运行证据。
