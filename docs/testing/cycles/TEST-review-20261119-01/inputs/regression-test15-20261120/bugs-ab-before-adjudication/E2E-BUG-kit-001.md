# E2E-BUG-kit-001：九宫格导出文件未按每批1至9序号命名

分类：产品实现；状态：ready-for-regression。②BUG映射/状态：DEV-review-20261117-01/TEST15原ID，②已闭环；整链closed：否。
发现：TEST-review-20261119-01 / round-1-D / TC035-a1；执行席/root/round1_d_mini，2026-11-20 Asia/Shanghai。关联E2E-TC-review-035。

## A. 回流合规区

1. 已确认依据：kit需求2026-11-06-3，`docs/requirements/kit/requirements/F-04-拼图工具集.md:44` F04-B1要求切图导出按序命名（1至9）；第65行AC01要求导出文件名顺序与预览序号一致。本期coverage的kit/F-04-AC-01/a1归TC035。
2. 预期与实际：同一页面真实导出3×3九格，每批文件名应对应当前1至9格。实际产品生成并交相册出口的首批首格路径为`http://usr/cc-helper-work/work-1795112571721-1-8vpvi4k1af.png`；第二批首格变为`work-1795112572328-10-cpcez6qy27j.png`，第三批首格工作序号继续为19。文件名采用跨批递增工作序号及随机后缀，未按每批1至9序号命名。此处证明本地真实导出文件及相册调用参数的命名偏差，不声称已经观测真实设备相册的最终命名。
3. 环境与基线：原工程`/Users/LXH/claude/CC Helper/miniprogram`，AppID wxf4ae013f03f2847c，SDK3.18.0，screen375×812/window721；官方CLI0.3.11/Codex及既有automator0.13.0/9420。198生产文件基线`inputs/source-baseline.json`聚合c75f10794451b964d4c6bed4c968d425560d3fbea7bce2058a883d908720be90，HEAD9000bd6402f5e5ab037e79ccf58f4644b5e257bd及接入冻结修改；D预检198无漂移。
4. 复现：快照K6及extra→真实总览/百宝箱/九宫格入口→受控chooseMedia返回本轮503×307合成源→真实预览及“导出全部”→真实canvas输出9文件→在受控相册回调前读取实际路径与字节→同页重复导出，分别全成、第1普通失败、第3普通失败、全败→核每批首格的实际remote basename。未注入文件改名或替代页面业务事件；相册回调仅控制成功/失败，未真实写相册。
5. 证据：`cycles/TEST-review-20261119-01/fixtures/round-1-d/TC035-summary.json`逐批files[].remote/meta及calls/results；`TC035-success-01.png`至09和各失败组为实际产物字节留存，证据本地文件名不充作产品原名；对应`TC035-a1-restoration.json`证明K6+extra cold exact、探针undefined、IMG精确清理。执行报告`rounds/round-1/results-mini-d-20261119-01.md`的TC035；D-V07–09已独立原生读图PASS，见本轮visual-judge-d-20261120-02/03.jsonl：预览小号叠加序号与九成品内容均正确，命名偏差仍成立。
6. 正向事实与限制：全成9次调用且9成0败；第1或第3普通失败均继续9次调用并8成1败；全败0成9败。实际格宽168/168/167、高103/102/102分配合计503×307。命名FAIL不抵消这些有效事实，也不自动证明视觉内容或真实相册落地。

## B. 管理字段

- defect_severity=P2：导出文件名不能稳定对应预览格号，重复导出后序号越出1至9；未发现本反例导致内容丢失或保存调用顺序错乱。
- 处置优先级：中；置信度：确认（真实产品文件路径、重复批次、明确F/AC）；负责人②开发团，经用户转交。
- 风险接受：无；TC035为P1必需，用例保FAIL，视觉/真机缺口另列。
- 影响与扩测：当前已执行全成/首格普通失败/第三格普通失败/全败四批，覆盖连续导出命名；037本次产物精确清理、038公共导出静态契约、039其他共享出口真实产物仍在原选集继续。若后续实物发现其他公共出口偏差，再按原F-image触发规则追加；不泛化尚未观测的文件命名要求。②采信0/③历史有效0，无撤销项。
- 修复尝试：尚无②新修复基线，连续/累计有效修复失败0/0。测试资产取证修正、受控故障矩阵不计产品修复尝试。
- 未延期、未拒绝、未关闭；A/B证据可转交，不等待根因定位。


### TEST15修复接入（当前管理状态，2026-11-20T17:02:13.142247+08:00）

- 用户已转交②并提供最终修复交接；②原ID闭环，以[handoff-dev](../../development/project/handoff-dev.md)与[最终裁定](../../development/project/reviews/DEV-review-20261117-01/test15-verdict-recheck-2.md)为依据。③当前ready-for-regression，整链closed=否，尚无本次独立回归结果。
- 所在修复组最新基线attempt：TEST15-IMAGES-FIX-01；1255清单现场exact，冻结副本及完整目录源码在`../cycles/TEST-review-20261119-01/inputs/regression-test15-20261120/`。
- 原A/B发现事实及C建议保留为旧基线记录；其“未转交/无修复”等时点措辞由本节更新，不抹去历史。③有效修后回归失败当前0；②DATA-FIX01关联AD020、FIELDS-FIX01关联GATE01各1次源码失败保持原归属，不能逐BUG重复计数；原升级层级不重置。

### TEST15③已执行事实（待独立裁定）

- 消费时点：2026-11-20T22:48:09.354313+08:00；段4真实模拟器/真实canvas与文件，chooseMedia/save出口受控；262目录基线和原暂存不变。本条仍ready-for-regression，最终原复现/影响/视觉适用性由裁决官核。
- 已执行：035-I01–I04同503×307源四批各9个真实出口文件，产品basename每批含grid-1至9，36路径唯一，独立源逐像素裁切exact/列168、168、167与行103、102、102；结果9/0、8/1、8/1、0/9。036权限拒绝1失败8未尝试，037在途离页/冷残件与普通compress/stitch代表输出寿命、038零网络闭包均有实际证据。独立内容及汇总图正在visual4送判，真实相册最终命名仍未验证。
- 原件：[段4results](../cycles/TEST-review-20261119-01/rounds/regress-test15/results-mini-segment4-20261120.md)、[93离散成员](../cycles/TEST-review-20261119-01/fixtures/regress-test15-segment4/parameter-summary.json)，实际产物/path及字节hash在同fixtures。独立视觉将按冻结visual4清单与原样JSON消费。
- 恢复边界：fresh K6+extra/user-work/source精确恢复，47业务canvas tmp不存在；2观察preview tmp删除被明确permission denied，原错误及第二次回读保留，属于测试取证资产环境残留，不称产品work寿命失败或无任何残留。controller-release-3已断开、IDE保留。
- 计数：TEST15-IMAGES-FIX-01本轮未新增已确认产品FAIL，③有效修复失败0；方法/清理错误不计修复失败。未提前关闭BUG，完整TC旧原生/外部边界保持。

- 独立视觉补充：visual4四批17判据全部PASS，九格四批内容/序号与失败汇总、平铺错位/预览一致/失败保留/改参单点/两用途白底与提示均有原生读图原样JSON；本条仍待最终裁决核适用回归，root不预关。

