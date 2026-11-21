# E2E-BUG-kit-002：水印页缺少平铺选项

分类：产品实现；状态：ready-for-regression。②BUG映射/状态：DEV-review-20261117-01/TEST15原ID，②已闭环；整链closed：否。
发现：TEST-review-20261119-01 / round-1-D / TC039-a2及EXP-D首个水印变体；执行席/root/round1_d_mini，2026-11-20 Asia/Shanghai。关联E2E-TC-review-039。

## A. 回流合规区

1. 已确认依据：kit需求2026-11-06-3，`docs/requirements/kit/requirements/F-03-图片工具集.md:19`明确单点或平铺水印；第39行要求位置包括九宫格单点及平铺，第51行F03-B7要求平铺每行固定偏移，第70行AC04要求导出水印错位。当前决定台账未发现取消此要求的决定，coverage的kit/F-03-AC-04/a1已选入TC039。
2. 预期与实际：真实百宝箱“加水印”页面应可选平铺并生成逐行错位水印。实际完整`.page`运行控件树只有`tl/tc/tr/ml/mc/mr/bl/bc/br`九个位置，均为可点非button节点；没有平铺模式或切换入口，页面自身仍显示“位置选「平铺」时会错位排布，不呆板对齐”。用户无法开始平铺水印流程。单点水印实际导出成功，不把整个水印功能说成不可用。
3. 环境与基线：原工程`/Users/LXH/claude/CC Helper/miniprogram`，AppID wxf4ae013f03f2847c，SDK3.18.0，screen375×812/window721；官方CLI0.3.11/Codex、既有automator0.13.0/9420。198生产文件基线`inputs/source-baseline.json`聚合c75f10794451b964d4c6bed4c968d425560d3fbea7bce2058a883d908720be90、HEAD9000bd6402f5e5ab037e79ccf58f4644b5e257bd及接入冻结修改。未改业务代码，无真实相册写入或网络外发。
4. 复现：快照K6及extra→真实总览/百宝箱/加水印→受控chooseMedia仅返回本轮合成图→真实输入TR19并检查全部位置控件→实际选择单点并保存，读取真实800×600/6382bytes产物与保存参数→冷恢复。D探索首个变体再次从真实目录进入同页，保存完整运行`.page`WXML及页面身份，排除平铺藏于非button控件的情况。
5. 证据：`cycles/TEST-review-20261119-01/fixtures/round-1-d/TC039-full-runtime.wxml`及`TC039-full-runtime-identity.json`（18:34:31.246Z）；`TC039-watermark-controls.json`、`TC039-a2-before-save.json`、`TC039-summary.json`、`TC039-a2-watermark-01.jpg`及meta；截图`screenshots/round-1-d/TC039-a1-02-watermark-positions.png`已由D-V15独立确认可见九选项/无平铺文案事实，只作对应可见事实；功能缺入口由完整运行控件树与实际入口证明。执行报告TC039-a2及D探索原件均保留。
6. 方法更正及正证：a1的rect查询发生两种工具异常，随后保存未进入canvas；先只读核无新增对象，再精确恢复/冷刷新，a2不使用该取证路径后真实导出成功。该异常不作为产品保存缺陷，不计修复尝试。JPEG转换的3439bytes实际产物及单点水印共用出口另有正证；D-V12–14独立视觉确认JPEG填白、无黑边及提示；D-V16确认单点成品未达到平铺预期，V17只作单点预览/导出一致性辅助正证。见本轮visual-judge-d-20261120-04.jsonl，不声称运行过平铺生成。

## B. 管理字段

- defect_severity=P2：已确认平铺功能不可达，用户仍可选单点水印，未发现本反例导致源图片损坏或外发。
- 处置优先级：中；置信度：确认（当前明确AC、真实入口、完整运行树）；负责人②开发团，经用户转交。
- 风险接受：无；TC039为P1必需，F03AC04失败；其他图像断言独立保留。
- 影响与扩测：平铺入口→预览→错位产物→共享保存出口是依赖链，修复后必须回完整链；当前D038共用出口及零网络、037清理、039单点/JPEG实际产物、D换参数探索仍执行。不存在可走入口时不注入业务状态制造平铺PASS，不扩大到无需求依据的全部工具重测。②采信0/③历史有效0，无撤销项。
- 修复尝试：无②新修复基线，连续/累计有效修复失败0/0；取证工具更正不计。
- 未延期、未拒绝、未关闭；A/B可转交，根因待②定位。


### TEST15修复接入（当前管理状态，2026-11-20T17:02:13.142247+08:00）

- 用户已转交②并提供最终修复交接；②原ID闭环，以[handoff-dev](../../development/project/handoff-dev.md)与[最终裁定](../../development/project/reviews/DEV-review-20261117-01/test15-verdict-recheck-2.md)为依据。③当前ready-for-regression，整链closed=否，尚无本次独立回归结果。
- 所在修复组最新基线attempt：TEST15-IMAGES-FIX-01；1255清单现场exact，冻结副本及完整目录源码在`../cycles/TEST-review-20261119-01/inputs/regression-test15-20261120/`。
- 原A/B发现事实及C建议保留为旧基线记录；其“未转交/无修复”等时点措辞由本节更新，不抹去历史。③有效修后回归失败当前0；②DATA-FIX01关联AD020、FIELDS-FIX01关联GATE01各1次源码失败保持原归属，不能逐BUG重复计数；原升级层级不重置。

### TEST15③已执行事实（待独立裁定）

- 消费时点：2026-11-20T22:48:09.354313+08:00；段4真实模拟器/真实canvas与文件，chooseMedia/save出口受控；262目录基线和原暂存不变。本条仍ready-for-regression，最终原复现/影响/视觉适用性由裁决官核。
- 已执行：039-I01真实目录→平铺tile→TR19/35%/5%→800×600 JPEG，同实际path保存出口；真实绘制rotate=-π/6与隔行半列错位，预览与成品分别留原件。I02普通保存fail保参数→原页改TR19-R2重试hash变化→tr单点仅一处；I03透明300×200 PNG两用途JPEG，多点白底与无黑周边有数据证据。独立平铺/预览一致/改参/单点/白底可见判据正在送判，原生选图和相册另留周期缺口。
- 原件：[段4results](../cycles/TEST-review-20261119-01/rounds/regress-test15/results-mini-segment4-20261120.md)、[93离散成员](../cycles/TEST-review-20261119-01/fixtures/regress-test15-segment4/parameter-summary.json)，实际产物/path及字节hash在同fixtures。独立视觉将按冻结visual4清单与原样JSON消费。
- 恢复边界：fresh K6+extra/user-work/source精确恢复，47业务canvas tmp不存在；2观察preview tmp删除被明确permission denied，原错误及第二次回读保留，属于测试取证资产环境残留，不称产品work寿命失败或无任何残留。controller-release-3已断开、IDE保留。
- 计数：TEST15-IMAGES-FIX-01本轮未新增已确认产品FAIL，③有效修复失败0；方法/清理错误不计修复失败。未提前关闭BUG，完整TC旧原生/外部边界保持。

- 独立视觉补充：visual4四批17判据全部PASS，九格四批内容/序号与失败汇总、平铺错位/预览一致/失败保留/改参单点/两用途白底与提示均有原生读图原样JSON；本条仍待最终裁决核适用回归，root不预关。

## C. 修复与复测建议（裁决官）

裁决官：判得明 /root/final_adjudication；2026-11-20；适用TEST-review-20261119-01设计v1.5及当前198文件冻结基线。以下建议不改变A/B事实、严重度或需求。

1. **问题摘要**：水印完整运行页面只提供九个单点位置，缺需求规定的平铺入口，无法生成逐行错位平铺；单点实际导出成功。
2. **定位**：D039-full-runtime.wxml、页面身份与真实入口支持功能不可达，D-V15只证可见选项、D-V16只证当前单点成品不满足平铺。具体入口/参数/绘制连接根因待②定位；a1取证污染不是已确认保存缺陷。
3. **修法建议**：按kit F03规定使平铺可选并驱动同一预览/导出参数，生成逐行错位水印；②确定具体修法，不通过隐式设置页面数据绕过用户入口。
4. **修改目的**：让用户能从公开操作完成平铺水印并获得与预览一致的文件。
5. **复测标准**：回TC039真实目录→加水印→平铺→输入TR19→真实生成，完整控件与独立视觉证入口/多行错位，实读产物及相册出口同path；切回单点/改参数后正确更新。回归透明PNG转JPEG填白/无黑边、038零业务网络及共享出口、037文件清理；原生选图与真实相册边界按005/040补齐，不能以平铺功能修复消除这些缺口。
