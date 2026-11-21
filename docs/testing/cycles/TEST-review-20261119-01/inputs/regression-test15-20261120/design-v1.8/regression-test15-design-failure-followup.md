# TEST15段2失败影响定向复核（待root正式唤醒）

你是原设计席，定向复核而非fresh盲审。N2唯一子席，禁止再委派/GUI。项目与包根/授权沿既有卡。你不是独自在工作区，不回退他人改动。只可写plan/cases/coverage/selection及本派发卡专业回传，原results/root state/BUG A-B/C只读。暂不全量终核所有未执行段。

当前v1.7 48TC/95AC/140行、30选中/88包+3检查、7历史候选未批准；原138预期/映射保持。段1完成20P1F+6业务视觉P。段2完成后root会给结果及恢复正式交接；原件fixtures/regress-test15-segment2及results-mini-segment2-20261120.md。

定向任务：
1. R15-024-T03原清理交错fail/success两个离散成员均漏analytics_toggle，root已重新打开expiry004，其他T01/T02/T04和I024三检查均P。核已有选集中共享同意/维护依赖影响、7历史候选是否受影响、最小扩测是否已齐。不要为同一已确认事件0重跑；不扩21清理故障完整矩阵。唯一本次尝试DATA-FIX02③失败一次，旧组失败不均摊。
2. R15-047-E08 notify首写fail1后真实控件attribute="false"/property=false而raw/data=true，293910ms后同page fresh两次查询仍false，pending/holds0。root新登记expiry005（PRD680明确要求回滚）；独立视觉待判不影响实际控件状态反例。核shared settings开关notify/dnd/continuousMode/analytics源依赖及已有正控，准确列最小受影响成员（先看现有原件和输入，不机械全量）。若已选047不足，只补相关参数/断言；新增正式源义务才加分母。给root必须执行的最小差额/前提/预期/停止条件，现有值成功或pageData不能代真实控件。
3. 完成段2两个已说明方法口径：013-T01/014-T02错误保护使A后C隐藏，独立预开C拒写/cold与044-T01的已核原则是否足够包；013-T02同页重叠P不冒称双页P。018a4走既证列表→新增取同会话草稿P（未cold），三表单/原raw/cold另各有证，不以早取overview false判丢草稿。旧native/精确4999ms等缺口保留。
4. 给段3/4继续独立放行的有据说明，只有必要变更才升v1.8并保持原88成员/原140义务及失败历史。不要替裁决官签verdict，也不为待图重做已完成逻辑。

回传影响表/必须最小补测（或明确无需新增及依赖证据）/候选有效性；完成后停止写并释放。全量覆盖终核仍用另final-reconcile卡。

执行席补充E08同run边界（现成原件，不是新增动作）：原notify成员fail1→真实阈值15成功（pre-cold-boundary第一候选notify=false/7失败，第二notify=true/15成功）→cold exact/原物品位→cold后的settings真实关闭→home记位无提示→重新开启→home不补旧提示均P；未做失败原控件原地立即再点。a2独立seed仅补控件值和293910ms稳定图，后恢复，未做a2第二写/cold/retry。不得把cold后关闭当同控件即时retry。T02失败提示截图未捕目标，保视觉缺口；原checked/raw/event逻辑P不变，是否需要在新最小设置补测中顺带有效捕图由源可见断言判定，不重做整个统计矩阵。


## 虑得周定向专业回传 v1.8（2026-11-20）

本席仅核源、原件与依赖，未执行GUI或改results/BUG/state。段2原账28包13P/13B/2F、额外3P及10图待判保留；root的262/index exact与恢复交接已读。v1.7原件已冻结在 `../inputs/regression-test15-20261120/design-v1.7/`。root已认可下述1包/1源条款/1断言增量及段3优先顺序；终裁仍交裁决官。

### 失败影响与最小差额

|发现/依赖|已核事实与源义务|本次必要动作与边界|
|---|---|---|
|024-T03 / expiry004重新打开|fail/success两个清理交错成员关闭主写成功后都缺analytics_toggle；源F05AC04/a1、PRD§12与TEST15§5要求成功关闭恰1。T01无交错mixed、T02首fail/hold/retry、T04 report边界throw、I024三检查均有各自逻辑正证；T03的普通事件0/数据保全也保留。|原选集已覆盖该失败的两个清理终态及独立正负控，**不新增清理参数、不重跑事件0或21故障矩阵**。T02只补既有失败提示可见证据。DATA-FIX02③有效失败仅1次，两个成员不拆计，旧②组失败不均摊。|
|047-E08 / expiry005|PRD§6.5第680行对全部用户可见写要求控件与落盘一致、再点一次是重试。a2 fresh attribute字符串false/property布尔false而raw/data true，293910ms后同页仍如此；无需等待视觉才能确认这个控件值反例。原链已有失败后阈值15成功/cold保护，但随后关闭来自cold后，未证明失败原控件立即retry。|新增E09的notify-retry成员只为缺少的原地再点证据；须重新准备一次fail作为前置，**不把重复已知回滚FAIL当新发现或新修复轮次**。不可先阈值写/换组/返回/cold把控件重渲染后冒称即时重试。|
|settings原生开关共享路径|只读依赖：settings/index.wxml:47/63/75三个原生switch分别bind notify/dnd/continuous；index.js:320–347共享setFlag/commit，失败不走该方法成功render。源期望独立来自PRD680及F05:21/23/29，源码只用来定影响。|同包另测dnd-retry与continuous-retry各1方向，覆盖尚无失败控件证据的两个同源消费者；不新增连续录入保存/分类建议全矩阵或夜间归档全矩阵。已有E08 DND成功/时间窗只能证明业务作用，不能代失败控件回滚。|
|analytics独立分支|settings/index.js:350–363走独立commit、失败render；T02-fail-check已证fail1/raw exact/实际checked true/event0，后续hold/retry/第二写/cold具正证。|不把setFlag偏差自动外推到analytics，不重测开/关全矩阵。T02既有a2明确失败提示可见要求未拍到，纳一次同源最小取图补录；不新增参数包或源行。|

两个BUG分别保持已登记身份：expiry004是原修复回归失败，expiry005是新发现、尚无修复尝试；本席不定源码根因、不改BUG管理字段。

### 段3先行执行卡：R15-047-E09（新包，3必需离散成员）

**映射/分母**：新增真实源条款 `expiry/PRD-6.5-写盘失败/a1→TC047`，直接定位①expiry/prd.md第680行及F05设置第21/23/29行。它是**PRD源条款键，不是伪造AC编号**。现为95个编号AC + 1个PRD源条款 = **96个源验收项（94适用/2工程N/A）**；141断言（139适用/2N/A）、48TC；本轮30唯一TC/89包+原3检查。原140预期/原TC映射及原88参数全部保留。主去向97新测（69编号AC+1PRD条款）、7历史候选、35未选、2N/A。新增源行与E08原notify失败可交叉说明，但E09未跑仍NOT-RUN，不重复计FAIL或声称其已跑。

**优先级/风险/角色**：P1、必需、非冒烟、高风险直接影响；本机同一测试用户，合成K6+extra，原值存在位/类型精确0600快照；合法空或少量稳定物品、analytics=false、阈值7，禁止真实外发、handler/setData模拟操作。每成员单独准备；成员内部失败→即时再点→后续写→cold不可seed/load/换组/隐藏控件后重建。任意poll只读且短时有终态，不重演294秒等待。

|稳定成员|初始/第一次真实动作|首次fail后必需观察|原地一次retry与后续保全|
|---|---|---|---|
|notify-retry|同设置保质期组，notify=true；fresh真实switch查询确认true；一次主写fail；tap欲关闭|故障hit1、同page/pending0、raw仍true、无成功提示；fresh attribute按string解析/property布尔应true。既有回滚FAIL不需再长期确认|解除一次故障后只在**同一未被重渲染原控件再tap一次**，预期提交notify=false（原关闭意图），actual checked/raw false；若错误地写回true，记录retry FAIL，不第三次点击纠正。记录实际已确定提交后阈值7→15成功，再cold：notify应保持最后确认值、旁字段/物品/prefs不夹带失败改变。|
|dnd-retry|同组dnd=false；一次主写fail；tap欲开启|raw应false、实际控件恢复false、唯一失败提示、零成功；其他开关/对象不变|原地只再tap一次应成功dnd=true、actual checked/raw一致；若仅回false则retry FAIL。随后阈值15正常写/cold，目标与旁对象按已确定写保全；无需进入home或改设备时间证明已完成的夜间行为。|
|continuous-retry|同组continuousMode=true；一次主写fail；tap欲关闭|raw应true、实际控件恢复true、失败提示且无成功；旁记录/设置保持|原地只再tap一次应成功continuousMode=false、actual checked/raw一致；若仅回true则retry FAIL。随后阈值15正常写/cold保全；不执行新增物品/分类建议，避免把局部开关影响扩成全功能。|

每成员先记真实控件label/selector/rect、pageId及初始attribute/property类型，再记write-start/fail/toast顺序与fresh两类控件值；不能仅用pageData、旧句柄、成功后的最终值替代失败时控件。合法失败的业务raw/旁对象必须exact，成功重试仅允许目标flag及既有更新时间变更；第二阈值写仅允许阈值及既有合法提交字段。无需为了count一次更多测试事件而开启analytics。

如首次fail后实际控件错误但写结果已知且数据安全，可继续一次必要retry，以确定“重试非撤销”后果；三消费者均需各自证据，首个红不取消剩下两个。同一成员若write结果未知/pending无法释放、旁库或恢复数据损失，先查对象并暂停依赖写链报root；不盲重放。若同控件已卸载/无法唯一定位，记该成员BLOCKED，不能换页伪造即时retry。若第二tap不产生提交，记录无写/控件/提示事实，不追加第三tap。每成员及批末精确恢复，原analytics=true恢复仍按既定受控report+readOnly，合成cold单列。

失败图按每图单判据送独立视觉：优先每个失败后实际switch是否与原态一致，位置已预先滚入视口；属性与持久值仍是业务主证，视觉不能倒推写成功。最多3个新控件图+下述1个T02提示图，一批不超8；若已有同状态有效图可复用，不强加同图重复判定。

### R15-024-T02 / failure-visible-supp（原包补录，非新参数包）

此缺口在原a2“控件恢复开启/失败提示”，不是新视觉偏好。合法analytics=true合成源，真实打开通用组并把目标开关/提示区域提前滚入视口，使用本轮原生截图可达路径；主库首写fail1后**立即取一张实际失败提示画面**并保时间戳、对应fail/toast/raw/checked证据，单判据“显示保存失败，请重试”。不得拿一张没目标/提示已消失的图送判或用hook正文替像素。已有T02 hold/retry/时序/普通event0/cold不重跑；截图后解除故障、核pending/原文并按公共协议恢复。若首次取图错过，保BLOCKED并报root，不同一路径循环制造失败；这次最多一个有效首fail动作。E09的notify失败提示不能替analytics源a2。本补录不是重新验证expiry004清理交错。

### 段2方法核定（原执行记录保留）

|包|原件核定|当前专业状态/仍缺边界|
|---|---|---|
|013-T01|A-reject-check与A-cold raw exact/zeroWrites；独立合法预开C换坏源后C-reject/C-cold同样；repair仅A改变/Cexact。契约§2.1要求普通坏源动作拒写，A拒写后错误列表隐藏C不要求仍可点。|按v1.7对044-T01同一原则，A/C两个可达成员足够本包，**包PASS**。撤销额外“同一错误页连续A→C”限制，保原BLOCKED历史；坏源零写不冒称合法fail回滚。|
|014-T02|取消完成A与独立C拒写/cold各raw exact，修合法源仅A恢复/Cexact/count正确。|同原则**包PASS**；不声称连续A→C已执行，旧精确4999/5000与其他撤销参数不受此核定豁免。|
|013-T02|same-page-supp的hold1/write1/pending1→Afalse/Btrue/count2/fail1/success1→cold exact→retry both，证明同页两行重叠。原page2-loading无第二页B控件。|**包仍BLOCKED（双真实页未证）**；不将同页与原跨页断言等同，也不删除原并发独立页义务。024-Q01的单A已准入hold有自身完整证据，准入与清理交错可用，不依赖这个双页缺口。|
|018-T01 a4|list-cancel/list-fail检查rawClearExact/realForm/value/explicit/noCold均true，先核清理原文，之后受控同id修源使列表可读，再真实列表新增续同稿；全程未cold保会话。三表单回栈顶、原raw、cold为其他成员独立证据。|a4逻辑有效；不把早取overview false判丢稿，也不称该快捷路线正常。**包仍BLOCKED（native+待图）**；不让修源后的存储样本替代清理原文保全或冷后草稿。|

核定后段2逻辑/方法层包账从13P/13B/2F变为 **15P/11B/2F**（10图仍待独立判，T02提示补录未齐）。原final-summary及所有attempt不改。本次不全面消费其他当前coverage行，不推算完整TC通过数；024/047明确FAIL、003既有FAIL保持。

### 历史候选与段3/4放行

**7候选仍未批准，不新增撤销理由**：H01/H02只核冷启/根页返回/快捷零写，无维护中关闭事件或设置原生switch失败；v1.7因todo004暂停后重提的身份保持。H03/H04是分类显示/弹层取消；H05/H06是分类竞争/失败保名；H07是analytics=false的分类fail→真实阈值成功→cold→retry，不调用notify/dnd/continuous开关也无全清/同意窗口。settings普通阈值是独立onTapThreshold，不用setFlag，段2多条阈值第二写/cold及I024有正证，不能因为同文件就判H07无效。若E09出现底层commit/旁数据保全失败、阈值也失效或新版本修改共有层，再立即暂停相关H05–H07重新核影响；无需当前提前批准它们。

**段3可以先做E09三成员与T02补图，再继续原27包**：ledger/weight原入口/持久化由段1 S-main/S-weight及段2主队列数据保护正证支持；本次失败限于关闭事件交错与原生设置开关失败展示，未见主库失败状态污染第二写或原库恢复异常。段3若需独立第二写，使用现有阈值成功路径或明确列出的控件，实际值/持久值现场核；不依赖notify失败后控件外观作为前提。原012等DND成功第二写可继续，需以真实提交为准，不把E08关闭外观当源已关闭。028/029/031等源子层/日期旧缺口保持。

**段4仍须自己通过S-image**：035/039真实产物最短链后按原依赖放036/037/038；本批设置fail render和analytics维护交错不触图片文件/引用/保存出口，段2恢复报告亦无未决维护。不能把尚未执行的12包计通过。若进入这些独立路径触发失败设置/维护数据不一致，按实际新关联暂停，而非预先全停。

原S-todo、024/047与整周期不签通过；放行只允许独立执行。全量覆盖终核留后续final-reconcile，新增E09及T02补录都未执行。交稿后本席停止写入并释放N2子席。
