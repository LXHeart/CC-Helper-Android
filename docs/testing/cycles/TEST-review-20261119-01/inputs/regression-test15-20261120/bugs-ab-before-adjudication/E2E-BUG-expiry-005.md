# E2E-BUG-expiry-005：设置开关写失败后控件未回滚，原地再点未重试原切换意图

分类：产品实现；状态：open。②BUG映射：待用户转交；整链closed：否。
发现：TEST-review-20261119-01 / regress-test15段2 / R15-047-E08；执行席/root/test15_regression_segment2，2026-11-20 Asia/Shanghai。

## A. 回流合规区

1. 依据：`docs/requirements/expiry/prd.md:680`（当前2026-11-16-4）明确写盘失败只提示保存失败，内存回滚，界面开关/列表须与落盘一致，再点一次是重试而非撤销；适用全部开关。`docs/requirements/expiry/requirements/F-05-设置.md:21`定义即将到期提醒开关。当前selection v1.7 R15-047-E08、F06AC04/a1→TC047要求首写失败回滚。
2. 预期与实际：notify=true的合法合成源，真实点击提醒开关关闭且主写第一次受控失败命中1；落盘notify及pageData仍true，但同页重新查询控件attribute为字符串false、property为布尔false。293910ms后同pageId6336再两次只读查询仍一致false，pending/holds0；不是只读取旧控件句柄或误用布尔/字符串造成。执行侧实读截图见灰轨左钮；独立视觉待判，主要确认依据为真实控件值与存储值冲突。
3. 复现：D222/D224 fresh0600原值快照→合法合成notify=true/analytics=false→真实进入设置保质期分组→受控目标主库一次写失败→点击真实notify switch→记录失败提示、raw/data/官方控件attribute+property→不再点击、不seed、不cold，等待后同页两次fresh查询与截图→批末精确恢复。受控本地故障无真实外发，无page handler或setData造状态。
4. 当前证据：`../cycles/TEST-review-20261119-01/rounds/regress-test15/results-mini-segment2-20261120.md` E08；`../cycles/TEST-review-20261119-01/fixtures/regress-test15-segment2/R15-047-E08-notify-a2-attribute-check.json`、`R15-047-E08-notify-a2-stable-control.json`（11:13:09Z）；截图前缀`R15-047-E08-notify-a2` V01/V02见执行清单。原第一次布尔oracle误判保留为方法历史，a2已校准真实类型。
5. 基线：原工程miniprogram/AppID wxf4ae013f03f2847c；SDK3.18.0、automator0.13.0、IDE20224/9420。当前262目录快照、198生产范围35变化，production35摘要0f6f6a3c99b564a6c215d6a4214040ac06d6397cb818c9ed615aeeecdc299b06，契约v1.2；非首次引入时点结论。

## B. 管理字段

- 严重度P2；优先级中；置信度确认（真实控件值与落盘状态不一致，稳定只读复核）。视觉像素独立判据待判，不代裁决官结论。
- 用户会看到关闭而实际提醒仍开启；本轮未发现notify值丢失，不声称隐私外发或所有开关均有错。
- 状态open、负责人②，经用户转交；不是原15BUG的修复失败，尚无修复交接，有效修复连续/累计失败0/0。
- 与expiry003扫描标记被第二写带出、expiry004关闭统计事件漏报不同，分别登记。TC047此参数FAIL；其他scan/停止/恢复/DND正证保留。
- 影响集由设计席核实际settings开关依赖和既有T02正控，候选7均尚未批准；不自行把全部设置重跑或宣布无影响。无延期/风险接受。

- 后续数据保护正证：原E08同run首写fail→真实阈值15写成功→cold exact/原物品标记；cold后关闭和重新开启的提示规则通过。该链没有失败原控件原地立即再点，a2稳定补证也未做第二写/cold/retry；不将跨cold动作当即时重试。原件pre-cold-boundary与results保留，最小影响审核待设计席。

- 独立视觉已完成：`../cycles/TEST-review-20261119-01/rounds/regress-test15/visual-judge-segment2-02-20261120.jsonl`两条047E08均FAIL；首次图同时可见保存失败提示，稳定图仍灰轨左钮。原生view_image实际读像素及image/response摘要见同前缀index/provenance；视觉和控件/raw互相支持，未计两个缺陷。

### v1.8 E09直接影响补测（2026-11-20 19:48–19:49+08）

- 新增两个同源消费者与必要即时retry已真实执行。notify/continuousMode原true，欲关闭首写fail1后raw true而控件false；dnd原false，欲开启首写fail1后raw false而控件true。三成员同page、pending0、rawExact、唯一失败提示/零成功提示；无page方法/render/seed/换组穿插。
- 各自原控件再点**仅一次**，均产生一次成功写但写回原值（notify true、dnd false、continuous true），`expectedIntent=false`；未第三次点击纠正。违反PRD680“再点一次是重试而不是撤销”的明文义务，风险由展示不一致进一步确认为即时重试不兑现原意图。
- 三条同run后续阈值15写及cold exact/旁物品和体重保全PASS。即时retry实际提交值与期望意图分开记录，不把cold保存实际值的PASS抵销错误意图FAIL。每成员精确原值恢复，最后批末资源以段3交接为准。
- 原件：`../cycles/TEST-review-20261119-01/rounds/regress-test15/results-mini-segment3-20261120.md` E09九行；`../cycles/TEST-review-20261119-01/fixtures/regress-test15-segment3/R15-047-E09-{notify,dnd,continuous}-retry-{fail,retry,cold}-check.json`逐成员，截图清单visual-manifest-01独立待判。源条款`expiry/PRD-6.5-写盘失败/a1→047`为真实PRD引用，不是新造AC编号。
- 状态仍同一expiry005 P2/open、尚无修复尝试0；不是新增三个BUG，也不是TEST15原15的三次失败。analytics独立分支本轮首fail控件/raw均true/事件0，T02补图已取待判，不能将本问题泛化到全部开关。

- 段3独立视觉完成：visual-judge-segment3-01-20261120.jsonl三条E09均FAIL，实际notify/continuous灰轨左钮、dnd紫轨右钮，与各原持久值相反；受控保存失败提示同时可见。T02独立失败提示图PASS。三个失败仍同一BUG，原图/响应摘要见同前缀index/provenance。

