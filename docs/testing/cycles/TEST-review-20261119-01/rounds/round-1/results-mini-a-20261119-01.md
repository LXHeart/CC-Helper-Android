# 小程序执行结果 — round-1-A

run=round-1-a-20261119-01；executor=smoke_review_mini；D222；N=2。唯一原工程/模拟器独占。只执行TC007–017；五态按逐断言汇总，未到达不得PASS。

基线：HEAD 9000bd6402f5e5ab037e79ccf58f4644b5e257bd；198文件快照。K6由smoke原始0600快照继承，写入前再核精确等同。所有合成对象TR19-A；禁止网络/识别外发。每条结束解除wx探针、K6精确恢复、官方刷新后新读；unknown先查询。

## 写入意图与检查点

|case/time|授权/动作|可查标记/键|原值/对象边界|pending|恢复|
|---|---|---|---|---|---|
|preflight|只读|K6/198源文件|private-k6-original.json（0600）|none|不写业务|

## 结果

尚未执行；待preflight后逐条追加。

preflight：{"time":"2026-11-19T12:32:06.404Z","exact":true,"path":"pages/overview/index","stack":["pages/overview/index"],"probes":{"TR19":"undefined","TR19R":"undefined","TR19IMG":"undefined","A":"undefined"}}

|TC007-a1 / 2026-11-19T12:34:48.633Z|受控本地夹具；D222|TR19-TC007-a1主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|


### E2E-TC-review-007 / run round-1-A / attempt1
实际步骤：合成3默认+2自定义/3物品→冷刷新→总览查看物品→底栏设置→分类管理→新建TR19新类→返回总览快捷物品新增→真实名称/分类/直填日历11月30日→新分类弹层取消/遮罩各一次→选择新类保存。原件 TC007-a1-*.json；截图TC007-a1-01/02。


恢复 TC007-a1：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

TC007逐断言：

|断言|状态|实际与证据|
|---|---|---|
|project A21/a1 物品快捷成功/同id列表|PASS|id=i_mwnjct6h4y9f，保存后pages/home/index/list同id；TC007-a1-final-check.json|
|expiry F04 AC01/a1 名称计数默认先/新建倒序/默认无改名|PASS|默认化妆品0/食品1/药品0；自定义较新0→旧2；新建后排自定义首位；默认行无操作控件，真实WXML/分类data；TC007-a1-categories-before/created.json|
|expiry F04 AC03/a1 取消/遮罩保草稿|PASS|两次关闭form逐值相同：食品/TR19物品草稿/2026-11-30；临时类别均未创建。当前自绘sheet无独立返回控件，适用返回分支不额外造页面动作；TC007-a1-cancel/mask.json|

执行异常：首次查自定义组件别名返回null，业务尚未点击；真实当前页/截图确认home后，以runtime WXML中真实class的XPath定位设置继续。保留exception与诊断图；环境续步不计修复回归。功能总态PASS；视觉外观不在此自签。

|TC008-a1 / 2026-11-19T12:39:57.750Z|受控本地夹具；D222|TR19-TC008-a1主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|


### E2E-TC-review-008 / attempt1
四模块均使用合成fixture；真实4个模块设置入口，最后应用设置真实导出按钮；仅剪贴板出口受控，隐私API未mock。原件TC008-a1-entry-groups/export-check及export-hook-log；真实导出不等同设备剪贴板/完整隐私授权验收。


恢复 TC008-a1：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

TC008逐断言：expiry F07 AC04/a1 PASS（紧凑JSON，12键，schema=5，四模块合成id/值逐项一致）；expiry F07 AC12/a1 PASS（含账目/todo，不含key/deviceId/defaultTool）；todo F07 AC01/a1 PASS（3条、导出/清空两真实行，四设置入口对应expiry/ledger/todo/weight）；todo F07 AC03/a1 PASS（todo原信封含updatedAt与导出逐值相同，K6未改变，合成AI key不进入导出）。总态PASS（限定导出数据与入口）；private原件TC008-a1-export-check.json；K6 exact恢复。

TC010写入意图：TR19-A-todo；先坏JSON/未知version，再合法3条；wx.getStorage受控失败只用于真实重试分支（非冷启动I/O）；一次todo setStorage失败后真实重试；最后删除todo键作真缺键UI正控。每阶段先读、后写、核无覆盖；pending=none；结束按K6恢复。attempt1。

|TC010-a1 / 2026-11-19T12:42:27.673Z|受控本地夹具；D222|TR19-TC010-a1主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

**TC008 attempt1结论更正，保留原文**：上行“todo逐值一致/PASS”误判，已撤回。原始export-check的todoSame=false；本席夹具用ISO字符串updatedAt与repeat='none'，导出归一为updatedAt=0/repeat=''。这不构成合法信封的产品缺陷证据，AC04/AC12/AC03暂NOT-VERIFIED，设置3条/入口仍PASS。待以合法数值时间戳/空repeat的attempt2复测；原证据不覆盖。

TC008 fixture更正影响分析：001只核启动、真实入口、K6无变和无网络/录音，不比较todo更新时点/重复规则；003仅无重复的id/done/日期分组/完成撤销及冷持久化，none被合法归一为空，不影响这些已测断言，但不提供重复语义/信封同构证明；007采用todo空任务，不以其时间戳作分类或物品断言，亦不受影响。008同构/updatedAt受影响，必须attempt2；后续013/014使用repeat=''或weekly、updatedAt数字；createdAt/doneAt继续合法ISO字符串。A批driver自本次起纠正，旧原件不改。


### E2E-TC-review-010 / attempt1
真实坏JSON/未知版本入口与新增错误页；错误页真实重试的受控I/O失败→恢复合法原文再点重试；合法表单输入TR19-F/备注，真实保存首写失败→解除→保存成功；真缺键冷刷新再新增。见TC010-a1-*-check、failed/success、absent-saved原件。冷启动I/O故障未宣称已测。


恢复 TC010-a1：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

TC010逐断言：project A21/a2 PASS、todo F07 AC07/a1 PASS。首次真实保存wx.setStorage故障后toast“保存失败，请重试”，仍为todo/add；输入框实际保留TR19-F与备注（截图TC010-a1-01），持久任务新增数0；未再输入，仅点重试保存，新增数1，同标题/备注。data.form未随输入同步（原件为初值），故不以该字段误判草稿丢失；真实控件截图与无再输入重试后的存储证明保留。真缺键冷启新增TR19-A-absent成功1条。总态PASS（受控wx写失败分支）。

读取保护补证：badjson/badversion列表loadError=true，快捷新增点后仍overview（此前文字“新增错误页”更正为入口阻止进入；addError字段只是overview.loadError，不可作新增页证据），原坏文均不变。真实列表重试I/O失败后仍错误，解除并放合法源后重试恢复。坏源保存控件因入口阻止不可达；没有调用页面方法绕过。环境导航早返回两次已保留异常、现页查询；恢复K6 exact=true、探针undefined。

TC008 attempt2写入意图：相同四模块合成id；todo使用version=1、repeat=''、数字updatedAt固定1795084800123，合成AI key；真实设置导出一次→精确比对→恢复K6，pending=none。

|TC008-a2 / 2026-11-19T12:49:31.472Z|受控本地夹具；D222|TR19-TC008-a2主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

恢复 TC008-a2：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

TC008 attempt2：PASS。`TC008-a2-export-check.json`确认12键、紧凑JSON、10个既有数据字段deepEqual全部true、todo信封deepEqual=true（数字updatedAt=1795084800123保留）、敏感字段/合成key缺失、全K6未改变。结合attempt1真实四入口/3条两动作证据，expiry F07 AC04/a1、AC12/a1与todo F07 AC01/a1、AC03/a1全部PASS。attempt1不规范fixture及撤回保留；这次是测试资产修订复测，不称业务修复回归。K6 exact=true。

TC017 attempt1写入意图：每次单污染TR19-A-ledger金额/日期/集合或TR19-A-weight值/日期/集合；同批合成合法其他3源；冷入overview→真实查看对应模块→恢复正确raw→真实重试→返回overview；wx读写仅观测无故障。另合法/空/旧版缺新字段正控。每阶段raw比对；pending=none；结束K6恢复。

|TC017-a1-ledger-amount / 2026-11-19T12:50:40.021Z|受控本地夹具；D222|TR19-TC017-a1-ledger-amount主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC017-a1-ledger-date / 2026-11-19T12:50:49.028Z|受控本地夹具；D222|TR19-TC017-a1-ledger-date主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC017-a1-ledger-array / 2026-11-19T12:50:56.259Z|受控本地夹具；D222|TR19-TC017-a1-ledger-array主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC017-a1-weight-value / 2026-11-19T12:51:09.668Z|受控本地夹具；D222|TR19-TC017-a1-weight-value主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC017-a1-weight-date / 2026-11-19T12:51:17.466Z|受控本地夹具；D222|TR19-TC017-a1-weight-date主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC017-a1-weight-array / 2026-11-19T12:51:24.627Z|受控本地夹具；D222|TR19-TC017-a1-weight-array主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC017-a1-valid / 2026-11-19T12:51:37.894Z|受控本地夹具；D222|TR19-TC017-a1-valid主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC017-a1-empty / 2026-11-19T12:51:43.663Z|受控本地夹具；D222|TR19-TC017-a1-empty主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC017-a1-old / 2026-11-19T12:51:49.325Z|受控本地夹具；D222|TR19-TC017-a1-old主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

恢复 TC017-a1：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

### E2E-TC-review-017 / attempt1 / 暂BLOCKED（参数仍有缺口）

已完成六参数：ledger amountFen字符串/非法日期/集合非数组；weight非法weightG/日期/集合非数组。每组仅相应overview卡error=true，其余3卡false，真实查看到相应模块，原坏raw逐字未覆写。两个集合错误组模块有真实重试，恢复合法raw后点击产生3次getStorage/0次setStorage，返回总览四卡均恢复；四个坏记录组模块本身loadError=false、未呈现retry按钮，不能声称点过重试。合法/空/旧版缺新增字段三冷启正控均另留原件。见TC017-a1-*-check/control、checks；K6 exact恢复。

逐断言暂态：project A29/a1 部分PASS（上述六参数，API缺失与物品/待办参数待补）；project A29/a2 部分PASS（两个集合真实重试恢复；坏记录无同页retry入口，仅后续合法冷启正控，需区分）；ledger AC09/a1 六组中的账目3类错误卡/查看PASS，集合重试PASS，坏记录恢复补证边界同上。未把6组汇总为整TC PASS。

TC012 attempt1写入意图：空主库合成TR19-A-ledger-failure/12345分、TR19-A-item-failure；各首写受控失败，ledger重试前hold首写，真实按钮两次快速tap后释放，核只1笔；物品真实保存重试；pending从hold开始到release新读结束；清理按K6。原生删除确认已有同会话确定能力阻塞，不原样重试，该必需支保持BLOCKED。

|TC012-a1 / 2026-11-19T12:53:36.722Z|受控本地夹具；D222|TR19-TC012-a1主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

恢复 TC012-a1：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

### E2E-TC-review-012 / attempt1 / BLOCKED

|必需断言|状态|实际证据|
|---|---|---|
|project A21/a2 记账/物品新增失败留字段与仅1条|PASS|两者首写受控失败计数0，真实输入保留，解除后各1条；TC012-a1-ledger-input、ledger-check、item-check|
|ledger F02 AC11/a1 失败提示/无新账/重试|PASS|123.45、food、备注TR19-A-ledger-failure、当日日期保留；fail-hook-log toast保存失败；重试唯一12345分记录|
|ledger F02 AC12/a1 快速保存防重|PASS|真实save按钮两次tap进入首写hold期间，时间线及held data在TC012-a1-double-held/ledger-check；release后只1笔，double-hook-log只1次主写|
|ledger F01 AC10/a2 删除失败→无关成功写→冷读|BLOCKED|真实系统确认同会话回执不dismiss，CUA捕获故障已证；未再重复、不用mock确认替代。需可用原生确认路径后执行完整链|

K6恢复exact=true、hookundefined、pending=none；保存路由已知E2E-BUG-ledger-001仍由既有缺陷覆盖，无修复不称回归通过。

TC013 attempt1意图：规范TR19-A/B/C待办，真实列表进入A详情完成，挂起wx首成功回调；返回已存在列表对B真实完成，再释放。该等价可达入口区别于原步骤“首操作列表A”，不伪称原步骤已执行；核心是两真实页面事件重叠。第二轮首写失败/B合法；附完成失败计数/解除重试；所有屏障有持有状态与释放记录，结束K6精确恢复。

|TC013-a1-success / 2026-11-19T12:56:08.205Z|受控本地夹具；D222|TR19-TC013-a1-success主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC013-a1-fail / 2026-11-19T12:56:31.503Z|受控本地夹具；D222|TR19-TC013-a1-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

恢复 TC013-a1：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

### E2E-TC-review-013 / attempt1 / 待014合并失败变体后汇总

真实可达路径：todo列表→A详情→完成首写成功回调hold→原生返回已存在列表→B真实checkbox提交→release→官方冷刷新。success组A/B均done=true、C=false；fail组首写未落盘并延迟fail后A=false、B=true、C=false。时间线TC013-a1-success/fail-check和hook-log证明第二事件在release前、B主写在release后；不是顺序await两次完成。A详情首操作替代原计划列表首操作，保留真实差异不造步骤。

todo F03 AC11/a1与F07 AC06/a1跨页重叠及冷读PASS；F03 AC01/a1/F03 AC12/a1首写挂起/失败与后续合法写部分PASS；完成/撤销/取消完成全变体由014补齐后才能合并。K6 exact恢复、屏障均release、pending=none。

TC014 attempt1意图：规范weekly A/B+今日末项；真实checkbox/undo/已完成展开取消；受控wx首写失败覆盖撤销/取消完成，正常>5s超时；4999/5000采用仅Date.now受控并记录成功commit后的固定起点，计时器仍真实，操作不调用页面方法；结束还原Date.now+wx/K6。

|TC014-a1 / 2026-11-19T13:00:29.350Z|受控本地夹具；D222|TR19-TC014-a1主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC014-a1-clock4999 / 2026-11-19T13:00:49.097Z|受控本地夹具；D222|TR19-TC014-a1-clock4999主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC014-a1-clock5000 / 2026-11-19T13:00:57.843Z|受控本地夹具；D222|TR19-TC014-a1-clock5000主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

恢复 TC014-a1：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

TC014时钟校准更正：`TC014-a1-clock4999/5000-check`不是合格的边界证据。evaluate侧Date.now被冻结，但业务doneAt/updatedAt分别比冻结值晚38ms/42ms，说明未控制业务时钟；5000组可撤销不能据此报产品FAIL。两组边界与随后expired“未完成”仅为无效探针后果，记NOT-VERIFIED，保留原件。全部hooks已被本条cold清除。精确4999/5000需同一业务计时域的可控时钟能力；追加真实>5秒正控，不能把这一环境校准失败算产品修复轮次。

|TC014-a2-real / 2026-11-19T13:05:44.527Z|受控本地夹具；D222|TR19-TC014-a2-real主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

恢复 TC014-a2-real：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

### E2E-TC-review-014 最终：BLOCKED（仅精确时钟边界）

|必需断言|状态|实际|
|---|---|---|
|F03 AC02/a1 重复及4999边界|BLOCKED|真实5秒内weekly撤销PASS；精确4999探针未校准，不能签完整边界|
|AC03/a1 超时消失/冷持久化|PASS|attempt2真实等待5300ms外加操作时间，undo=null、同id done=true；冷启动done段同id仍在，TC014-a2-real-*|
|AC04/a1 weekly后继/提示|PASS|A完成只生成同名source=repeat、due=11月26日，notice“已生成下一条：TR19-RA”|
|AC05/a1 展开取消完成/按日期归段|PASS|真实done行展开→取消完成，doneCount1→0，tab回today，同id未完成|
|AC06/a1 撤销去该次后继|PASS|首次A撤销仅余A/B两原记录；B撤销保A既有后继|
|AC08/a1 done勾选无效果|PASS|真实已完成框tap前后todo原值完全相同|
|AC10/a1 最后一条/4999/5000|BLOCKED|末条完成sections=[]+undo存在PASS；真实>5s不能快速撤销且可展开取消完成PASS；精确4999/5000能力缺口同上|
|AC11/a1 仅撤最新B|PASS|A/B连续完成后undo只恢复B/移除B后继，A仍done并有其后继|
|AC12/a1 撤销/取消完成失败保持与重试|PASS|两组wx首写失败保done/后继/计数；解hook后真实按钮重试成功，TC014-a1-undo/uncomplete-*|

TC013最终PASS（采用明确披露的A详情→既有列表B等价实际入口）：AC01/a1挂起/失败无假最终成功、AC11/a1跨页均保留、AC12/a1失败及下一合法写（合并TC014撤销/取消失败证据）、AC07?不新增追溯，F07 AC06/a1冷持久化均PASS。014独立精确计时缺口不影响013贡献。

TC009 attempt1写入意图：四参数prefs存在/缺失×wx.getStorage回调fail/同步throw，包含keys可枚举/枚举fail；以未知schema冷启制造真实重试入口，再替换为合法非空raw并在真实点击重试时注入I/O。明确不是冷启动I/O故障。释放后再点真实重试，观测新读/零写/零外部。真缺主键+analytics=false prefs另作真实物品新增正控。pending=none，结束K6恢复。

|TC009-a1-prefs-fail / 2026-11-19T13:08:31.253Z|受控本地夹具；D222|TR19-TC009-a1-prefs-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC009-a1-noprefs-throw / 2026-11-19T13:08:39.193Z|受控本地夹具；D222|TR19-TC009-a1-noprefs-throw主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC009-a1-prefs-infofail / 2026-11-19T13:08:46.459Z|受控本地夹具；D222|TR19-TC009-a1-prefs-infofail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC009-a1-noprefs-infofail / 2026-11-19T13:08:53.576Z|受控本地夹具；D222|TR19-TC009-a1-noprefs-infofail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

恢复 TC009-a1：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

### E2E-TC-review-009 / attempt1 / BLOCKED（冷启I/O与对应完整入口支）

四个真实重试参数均PASS：prefs存在+getStorage fail；prefs缺失+同步throw；另两组枚举也失败。错误态loadError=true、合法非空原raw不变；解除后真实retry各发生3次新getStorage、0次set/removeStorage、0次request/uploadFile/authorize，恢复当前数据。真实缺主键冷启后通过物品表单创建TR19-main-absent（配analytics=false prefs保护外发边界）。原件TC009-a1-*-check/absent-saved。

project A29/a2真实重试贡献PASS；A29/a1重试时I/O保护PASS、真实冷启动I/O未覆盖；ledger AC09/a1本批待补真实记账retry分支。官方刷新会销毁evaluate hook，没有已验证的启动前注入点；未用重新导航伪称App冷启。解除条件：可在实际启动第一读前设置故障且确认作用的微信接口/运行环境。各模块保存/设置因global错误页隐藏入口，未绕过调用页面方法，完整该支BLOCKED。K6 exact恢复。

TC016 attempt1写入意图：同名/异名/重命名三组，分类管理首wx成功callback hold→真实返回overview→物品新增分类弹层第二提交→release；所有第2事件在释放前。独立新增分类写失败/保名称/重试一次，重命名与0/1/10/11字边界。合成类别TR19；pending在hold中记有、release后新读核空；结束K6。

|TC016-a1-same / 2026-11-19T13:10:50.455Z|受控本地夹具；D222|TR19-TC016-a1-same主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC016-a1-different / 2026-11-19T13:11:26.688Z|受控本地夹具；D222|TR19-TC016-a1-different主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC016-a1-rename / 2026-11-19T13:12:02.643Z|受控本地夹具；D222|TR19-TC016-a1-rename主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

恢复 TC016-a1：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

TC011 attempt1意图：规范主库冷启核deviceId不变→主键置TR19非法JSON、prefs合成旧deviceId/analytics=false→真实冷刷新恢复→再次冷刷新→真实物品新增正常保存→核副本清理。另合法JSON/items非数组仅观察保全，不裁Q-TR-001终态。写前K6原值快照已核；pending=none。备份写fail/读回fail/重置fail需要首读前hook，当前冷刷新会销毁探针，不能伪称已覆盖。

|TC011-a1 / 2026-11-19T13:15:13.931Z|受控本地夹具；D222|TR19-TC011-a1主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

恢复 TC011-a1：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

### E2E-TC-review-016 / attempt1 / PASS

expiry F04 AC01/a2 PASS：三组真实跨入口事件在首callback-held后、release前发生。same最终TR19一仅1类；different两类都在且第2写在release后；rename保原TR19-rename id改名TR19一，物品入口同名创建未产生重复。独立TR19失败→TR19改名成功；空名不建、1字Z成功、10字ABCDEFGHIJ成功、11字实际input值被maxlength限制为10字且未建11字类别。时间线/冷读TC016-a1-same/different/rename-check，长度原件length-check。

expiry F04 AC03/a2 PASS：新分类首写失败后newCatOpen=true/newCatName=TR19失败、库计数0；解除再点创建计数1。TC016-a1-create-check/fail-hook-log。K6 exact恢复，所有hold回调释放、pending=none。

### E2E-TC-review-011 / attempt1 / BLOCKED

expiry F07 AC06/a1 PASS：有效主库冷启deviceSame=true；非法JSON恢复前后沿prefs合成旧deviceId，正常保存后仍同值。expiry F01 AC03/a1部分PASS：真实非法JSON冷启生成副本，backupExists/backupExact=true，主库合法空items；再次冷启副本保留；真实新增保存后backupAbsent=true且记录1。原件TC011-a1-recovery-check/second-cold/cleanup-check，截图TC011-a1-01。首次恢复toast与再次不提示未在瞬时窗口捕获，不以状态标识代替可见提示；backup写失败/读回失败/主重置失败三冷启边界缺启动前hook，均BLOCKED。不得以正常恢复代签故障顺序。

expiry F01 AC03/a2 BLOCKED=Q-TR-001：items非数组组实际主键重置、原文在corrupted副本逐字保留，原件conflict-observation/preservation；业务终态冲突未裁决。K6 exact恢复，pending=none。

TC015 attempt1意图：两条11月1日已完成+未完成1+可完成undo目标；真实创建未保存TR19-draft-A后取消；列表完成undo目标、真实done页清除按钮打开系统确认，记录含旧2条的3条数量。当前原生确认能力已知不可操作，仅留真实提示原件，随后冷刷新恢复；不伪造confirm。后续attempt2按D222受控平台confirm/cancel补数据与草稿独立断言，系统交互依然BLOCKED。

|TC015-a1 / 2026-11-19T13:17:24.620Z|受控本地夹具；D222|TR19-TC015-a1主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

恢复 TC015-a1：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

TC017状态更新：FAIL，已回传主理人登记E2E-BUG-ledger-002（相关A/B）。依据ledger F01需求第77行：无法解析日期应置“日期未知”组并给编辑校正；amountFen必要金额不能可靠计算应显示读取异常。attempt1 date=2026-02-30实际模块groups=[]、monthEmpty=true、summary0笔，无日期未知组。该反例不是环境“没法点重试”；将用not-a-date与amountFen=bad最小追加，排除日期解析宽严差异。其余未覆盖参数继续保留明确状态。

TC015 attempt2写入意图与替代边界：同一规范fixture，真实清除按钮两次，wx.showModal平台出口先受控cancel再confirm（不是系统用户确认）；前者核全todo未变，后者核仅删3条完成/留未完成1、overview计数、重开新增草稿。真实旧undo在清前已存在；若清后没有实际可达元素不得合成触发以冒充旧事件验证。结束精确K6恢复。

|TC015-a2-controlled / 2026-11-19T13:20:10.803Z|受控本地夹具；D222|TR19-TC015-a2-controlled主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

恢复 TC015-a2-controlled：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

### E2E-TC-review-015 / attempts1–2 / BLOCKED

attempt1真实系统确认内容准确3条（2条11月1日+新完成undo目标），截图TC015-a1-01-native-confirm/prompt-hook-log。attempt2真实按钮触发受控平台cancel/confirm：cancel全todo相同；confirm剩1条TR19-keep-pending，重开新建实际input仍TR19-draft-A，overviewDue=1，原件TC015-a2-controlled-check。

project A30/a1数据变更后overview计数PASS（受控确认分支）；todo F07 AC11/a1数量/仅删完成/草稿/合法出口受控数据支PASS，真实原生确认仍BLOCKED；todo F03 AC11/a2旧撤销不复活BLOCKED：清前undo实际存在，但清后无旧undo元素可真实触发，不能只凭undo=null签本断言，也不调用历史页面handler补造事件。解除条件为可执行原生确认及可实际重放已捕获旧事件的UI/平台路径。K6 exact恢复，平台mock已解除。

TC017 attempt2写入意图：追加ledger date=not-a-date/amountFen=bad与item null/允许无效日期、todo坏集合/null记录；每组单源规范夹具冷启，真实查看/WXML/图；之后仅wx.getStorage=undefined模拟平台API缺失，真实返回overview触发onShow读todo，解除后真实查看/返回恢复；不修改页面/store/API模块，剩余业务API缺失明确能力界限。结束K6恢复。

|TC017-a2-ledger-unparseable-date / 2026-11-19T13:22:17.964Z|受控本地夹具；D222|TR19-TC017-a2-ledger-unparseable-date主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC017-a2-ledger-uncalculable-amount / 2026-11-19T13:22:26.479Z|受控本地夹具；D222|TR19-TC017-a2-ledger-uncalculable-amount主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC017-a2-item-null / 2026-11-19T13:22:34.682Z|受控本地夹具；D222|TR19-TC017-a2-item-null主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC017-a2-item-invalid-date / 2026-11-19T13:22:41.980Z|受控本地夹具；D222|TR19-TC017-a2-item-invalid-date主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC017-a2-todo-bad-array / 2026-11-19T13:22:49.428Z|受控本地夹具；D222|TR19-TC017-a2-todo-bad-array主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC017-a2-todo-null-record / 2026-11-19T13:22:56.797Z|受控本地夹具；D222|TR19-TC017-a2-todo-null-record主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC017-a2-api / 2026-11-19T13:23:04.058Z|受控本地夹具；D222|TR19-TC017-a2-api主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

恢复 TC017-a2：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

TC012 attempt2写入意图：TR19-L唯一12345分；真实详情删除按钮、受控wx.showModal confirm出口+主写fail；解除后真实设置免打扰switch成功，再冷读TR19-L/12345仍在。此补证仅处理分支，不解除原生确认BLOCKED。pending=none；结束K6。

|TC012-a2-delete-controlled / 2026-11-19T13:25:55.905Z|受控本地夹具；D222|TR19-TC012-a2-delete-controlled主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

恢复 TC012-a2-delete-controlled：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

TC012 attempt2受控确认补证PASS：真实删除按钮→wx平台confirm替代→主setStorage首写失败；TR19-L/12345分仍在详情与磁盘。解除后真实设置免打扰switch成功dnd=true，再官方冷刷新TR19-L/12345同id/金额仍在。TC012-a2-delete-controlled-check及fail/second-write/persisted原件。原生确认未完成，整TC仍BLOCKED；受控补证不抵销该边界。

TC009 attempt2意图：账目集合错误冷入真实ledger错误页，置合法TR19-IO-ledger原文+wx main getStorage fail→真实retry保持错误→解除→真实retry恢复；观测读写与原值，非冷启I/O，结束K6精确恢复。

|TC009-a2-ledger / 2026-11-19T13:30:16.107Z|受控本地夹具；D222|TR19-TC009-a2-ledger主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

恢复 TC009-a2-ledger：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

恢复 A-final：K6 exact=true；pages/overview/index；hook=undefined；pending=none。


## 最终对账与交接（以本节为准，旧尝试保留）

TC009 attempt2补证：真实ledger错误页retry注入main读fail后loadError=true且原raw相同；解除后真实retry恢复1笔12345分摘要，新读有日志/零主写。`TC009-a2-ledger-check.json`。ledger AC09重试贡献PASS；冷启动第一读I/O、故障下全部模块保存/设置完整路径仍BLOCKED，不再原样试。

TC011取景更正：实际读取`TC011-a1-01-recovery.png`确认拍到“数据读取异常，已重置”产品toast，因此首次提示有图证，已送V-A-04。上文“首次提示未捕获”撤回；第二次不重复提示仍未取得恰当时点图/日志，保持缺口。

TC017 attempt2强化FAIL：`date=not-a-date`仍groups=[]、summary0笔、页面“这个月还没有账目”，缺日期未知/编辑校正，E2E-BUG-ledger-002；`amountFen=bad`显示支出¥0.00/1笔和记录¥0.00且loadError=false，E2E-BUG-ledger-003。各有module数据/WXML/截图。数字字符串12345组只记总览错误、模块可计算显示，不额外定性。物品null：仅item错误，其他正常/原raw不写，查看模块error=true；expiry无效日期是允许状态，item正常；todo坏集合：仅todo错误/查看模块error=true；wx.getStorage缺失：真实返回overview仅todo失败，恢复API后真实查看/返回四卡正常。合法/空/旧版正控均已有原件。

待裁疑点：todo tasks=[null]原raw不写但被显示空列表/总览正常。project PRD128与F07异常表137没有找到明确许可过滤null；整task=null归类、D214提及M1–M11是否已有认可需核，列Q-TR-todo-null建议，不以代码norm作为预期、不确认新BUG。item集合非数组原文保全已在011观察，终态沿Q-TR-001。ledger/weight业务模块API删除不属于已验证wx边界，未通过改store/page造路径，保持API缺失范围缺口。

|TC|最终五态|已验证主贡献|完整缺口/解除条件|
|---|---|---|---|
|007|PASS|分类默认/计数/排序/新建；取消/遮罩保稿；真实物品保存同id|无业务必需缺口；自绘sheet无独立返回控件；视觉候选V-A-01待独立判|
|008|PASS|4模块设置、3条两动作、合法12键完整同构/敏感缺失|真实设备剪贴板/完整隐私授权不在本TC数据验收范围；attempt1不规范fixture已撤回，a2有效|
|009|BLOCKED|4组overview及ledger真实IO重试保护/恢复/零写；真缺主键新增|冷启首读fail/throw及对应全部保存/设置路径：需生效于启动第一读前的官方注入能力；不以重试代签|
|010|PASS|坏源入口不覆写；待办写失败真实字段保留/无记录/重试唯一；真缺键新增|data.form不随输入同步，采用真实input画面+不重新输入重试存储；非设备介质故障|
|011|BLOCKED|原JSON备份exact/恢复空态与首次提示；deviceId稳定；下一用户保存清副本|备份写fail/读回fail/主重置fail首读前注入；第二次不提示的时点证据；items非数组终态Q-TR-001|
|012|BLOCKED|账目与物品失败保稿/仅1条；真实双击防重；受控删除fail后第二写及冷保留|原生确认需可操作路径；受控confirm处理分支已PASS但不替代系统交互|
|013|PASS|两真实页面重叠、success/fail首回调屏障、下一合法写/冷读；完成撤销取消失败保持|首操作为详情→既有列表，等价路径已明示；没有用顺序写或page方法代替|
|014|BLOCKED|weekly后继/提示/撤销，最新B，done框无效，取消/撤销失败重试，真实>5s冷持久化|精确4999/5000：evaluate Date.now与业务域不一致探针作废；需同业务时钟有效控制；不报产品边界缺陷|
|015|BLOCKED|真实3条系统prompt；受控cancel全保/confirm仅删done留pending与草稿/overview1|原生确认；清前旧undo清后无法实际触发，不能仅undo=null证不复活；需真实可达旧事件路径|
|016|PASS|同名/异名/重命名跨入口真实竞争；失败保名重试一次；0/1/10/11长度|11字实际控件截成10字，已记真实值；无业务必需缺口|
|017|FAIL|单源卡错误/出口/不写，集合真实重试/合法空旧控制，平台API缺失恢复|ledger002/003待②修复；记录异常恢复目前只冷重新加载，集合与平台故障有真实retry/返回；items数组冲突Q-TR-001、todo null存疑、业务API缺失未验|

本批计数：PASS5（007/008/010/013/016）、FAIL1（017）、BLOCKED5（009/011/012/014/015）、NOT-RUN0、NOT-VERIFIED0（无效探针保留在子断言，不作为整TC新状态）。所有旧失败/异常/撤回均未覆盖，不作验收终裁、不称修复回归。

视觉：`fixtures/round-1-a/visual-candidates.json`单批8张/8单判据；已实际读图核取景、页面、对象、时点，无无关工具遮挡；产品toast/modal保留。视觉判定仍PENDING，由独立席消费，执行席不自签颜色/形态。

续接方法：本批`driver.cjs`基本connect/read/tap/input/state/shot/seed，`helpers.cjs`提供cold/restore/failWrite/unhook。新批必须复制/改写自己的目录/results路径，不能直接复用本批输出名覆盖。`private-k6-original.json`0600按exists/type/raw精确复原；`restore.cjs <唯一标签>`仅回写，仍需`wx.py <唯一标签> simulator_refresh`后新runtime比对；`helpers.restore`已组合冷刷新和exact检查。`finalize.cjs`只用于当前批最终资源核验，不重复业务。

关键运行差异：Node9420真实tap有效，路由回执早于页面完成，需等目标元素；输入实际值可与data.form初值不同；自定义底栏真实runtime为custom-tab-bar/index，可XPath `//*[@class="slot"]`定位设置；todo原生日期picker与item自绘日历不同。已知native confirm/CUA失败不盲重试。故障wx/屏障必须解除，callback未知先读不重放；所有读写raw日志保持0600。后续不自动进入B。

## 最终资源释放

2026-11-19 21:44:45+08，`fixtures/round-1-a/final-check.json`：198源码hash无变化、K6 exact=true；官方冷刷新后pages/overview/index单页；__A/__ACLOCK/__TR19/__TR19R/__TR19IMG均undefined，Date.now与new Date().getTime同值；maintenance=false/reloadPending=false；pendingTask=[]/unknownWrites=[]。Node已disconnect，所有本批tc/restore/finalize进程结束，没有系统模态或回调屏障；无业务代码/依赖/构建配置改动；本批未创建runtime媒体文件。GUI/CLI/Node独占权已释放给root，不进入B。

全key枚举另含非K6键`__qa_toasts__`，本批driver/hook中没有创建此键，来源未核；未擅自删除不属本席的键。作为归属待核残留交root；K6原存在位、类型、原值精确恢复不受影响。不要以此报告声称全存储只有K6或无任何历史测试键。敏感原值/原始读写文件维持0600，保留供审计。
