# 执行记录：TEST-review-20261119-01/smoke/mini/20261119-01

作者：③小程序执行席 /root/smoke_review_mini。范围001–006；其他本轮未选。D222本机可逆授权；N2，GUI/CLI独占，禁止再委派。源码 inputs/source-baseline.json (198) 与开发清单一致已由主理人核验。运行构建待现场确认。未使用②采信。

## 预检与资源

工程 `/Users/LXH/claude/CC Helper/miniprogram`；AppID wxf4ae013f03f2847c；CLI clientName Codex；官方skill0.3.11。继承本轮登录有效/equal/cliTokenRequired=false；初始无runtime、无pendingTask。原始输出只写 fixtures/smoke-01。不会修改业务源码。

## 写操作台账

|TC/时间/环境|意图/授权|对象|原值/计划|提交状态/pending|清理|
|---|---|---|---|---|---|
|预检 / 本机IDE|打开交接原工程窗口；D222|唯一原工程|无业务写入意图；先快照K6|待开窗 / none|窗口按交接保留|

## 逐次事实

001–006：NOT-RUN（执行中）。截图需独立视觉席判定。

|001 / 2026-11-19T10:58:03.951Z|受控本地夹具；D222|TR19-001主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

环境检查点：2026-11-19 18:59 Asia/Shanghai，skill-call currentPage 2次超时，已停原路径。官方cli auto原工程/9420成功；Node automator0.13.0当前页/元素可读。001 attempt1点击add后160ms取样仍旧页，随即navigateBack失败；之后只读确认实际已到add，属于时机问题，未判产品FAIL。采用850ms完成后新读取attempt2。入口快照及错误见001-error/after-error；首次截图001-a1-01保留。

## E2E-TC-review-001 / test attempt2

真实冷刷新到总览；4快捷及5模块根入口完成，具体页栈/原始数据见 `fixtures/smoke-01/001-trace.json`、001-start/end。录音/识别探针已解除。逐断言和最终状态待核。


|TC/断言|执行与证据|五态|边界|
|---|---|---|---|
|001 / project F-01-A1/a1|冷刷新固定overview；五模块根页返回overview；可访问标题实读今日总览；app.json无tabBar与总览元素无全局设置；001-trace/preflight|PASS|截图仅辅助，未声称原型视觉一致|
|001 / project F-01-A16/a1|四快捷真实tap直接add/ledger/add/todo/add/weight/add，取消后K6 exact=true，request/upload 0；getRecorderManager初始化2次不等于录音，补录音start=0|PASS|探针透传，已解除|

**001唯一TC最新结果：PASS**。attempt1工具时机失败保留，attempt2+补证业务完成。截图001-a2-01-overview供页面取景参考。


001收尾：K6冷刷新后exact=true，probe均undefined，maintenance=false；fixtures/smoke-01/001-restored-cold.json。

|002 / 2026-11-19T11:08:12.530Z|受控本地夹具；D222|TR19-002主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|


002执行中异常：save assertion；已完成保存见002-saved，删除分支待核，不把工具失败判产品失败。


## E2E-TC-review-002 / attempt1 已确认FAIL

project/F-01-A21/a1贡献及ledger/F-02-AC-10/a1：真实总览快捷保存后预期本月记账首页，实际返回overview。独立后续查询仍overview单页栈；002-saved、002-after-save-settled、002-a1-01-saved.png。金额12345/1条正确。错误非工具失败，上一“待核”已查明。继续独立删除分支。


ledger/F-01-AC-10/a1删除分支：FAIL；native.cancelModal/confirmModal真实系统按钮，原id取消保留、确认后空，002-canceled/deleted。**002唯一TC最新FAIL**（保存落点失败独立保留）。

更正002删除分支：脚本native两命令均返回但实际原生弹窗未消失，002-native-after截图确认；取消/确认均未证实生效。先前“确认后空”是报告模板文字错误，真实002-deleted为1笔仍在detail，删除断言应BLOCKED（非产品FAIL）。CUA AX取消一次仍无状态变化，桌面截图仅局部白屏不可坐标定位；不继续盲试。整体002依保存落点独立FAIL。结束原生弹窗用授权冷刷新丢弃未确认UI，业务对象按K6精确恢复。


002恢复冷读K6 exact=true；未确认的原生模态随冷刷新消失，无在途业务写。

|003 / 2026-11-19T11:19:28.686Z|受控本地夹具；D222|TR19-003主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|


## E2E-TC-review-003 / attempt1

总览加待办→标题真实input TR19-B→真实tap日期picker；003-picker-open/003-a1-01-picker。系统日期确认若无可执行入口，本新建今日支BLOCKED；独立完成/撤销按同fixture继续。


003真实日期picker未打开可操作选层；当前工具路径日期输入BLOCKED，未调用页面处理器/改data伪造真实新增。为继续独立完成/撤销/聚合，授权补齐TR19-B今日夹具（此准备不证明新增）。

|003-independent / 2026-11-19T11:25:25.090Z|受控本地夹具；D222|TR19-003-independent主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|004 / 2026-11-19T11:39:18.259Z|受控本地夹具；D222|TR19-004主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|


### 003最终对账（恢复后消费原件）

|断言|事实与证据|五态|
|---|---|---|
|project A21新增贡献|真实输入标题；系统日期picker无可操作选层，未真实完成今日新建|BLOCKED|
|project A26贡献|003-overview-initial今日2/逾期1，完成后1，撤销后2|PASS|
|todo F03 AC01/02/07贡献|checkbox一步完成同id done=true/撤销条存在；1675ms后真实撤销done=false，分组/计数还原，无确认弹窗|PASS|
|todo F07 AC06贡献|原003-cold-persist文件未落盘，冷刷新持久化证据不足；不从restore003推定业务持久化|BLOCKED|

**003唯一TC最新BLOCKED**。恢复后K6 exact=true/probe undefined/maintenance false见resume-after-003.json。


## E2E-TC-review-004 / attempt1

两次独立真实总览记体重→单位控件→kg数字键67.5 / jin数字键135→保存；无识别。004-fresh/input/saved-0/1与截图留证；逐断言状态下步对账。


### 004最终对账

|断言|事实/证据|五态|
|---|---|---|
|weight F02 AC01贡献|两次全新表text空、日期2026-11-19、jin、canSave=false；004-fresh-0/1|PASS|
|weight F02 AC03/04贡献|真实67.5kg/135jin各保存weightG67500；004-saved-0/1|PASS|
|project A21；weight F02 AC15贡献|各次回pages/weight/index，weights长度依次1/2，同id首页可见|PASS|

**004唯一TC最新PASS**。未使用识别/外部服务。


004恢复K6冷读exact=true。005/006预登记IMG：本fixtures中TR19-large/A/B/C/wide.png，images-manifest含尺寸/bytes/hash；真实选择器读取这些合成文件，canvas产物只存本轮目录，出口saveImageToPhotosAlbum受控不调用真相册，结束解除。


## E2E-TC-review-005 / attempt1 真实选择器BLOCKED，attempt2受控文件选择

真实chooseMedia挂起，CUA -3811无法观察；冷刷新取消未完成选择，无文件写入。主理人明确授权受控chooseMedia前置：仅返回本轮合成文件；不记原生选图通过。原API保存于__TR19IMG，结束恢复并冷读；saveImageToPhotosAlbum只捕获path返回受控成功。



005 attempt2异常：timeout waiting for automator response；已写状态查询后处理，不重放未知生成。


## E2E-TC-review-005 / attempt1 真实选择器BLOCKED，attempt2受控文件选择

真实chooseMedia挂起，CUA -3811无法观察；冷刷新取消未完成选择，无文件写入。主理人明确授权受控chooseMedia前置：仅返回本轮合成文件；不记原生选图通过。原API保存于__TR19IMG，结束恢复并冷读；saveImageToPhotosAlbum只捕获path返回受控成功。



005 attempt2异常：Uncaught Cannot read properties of undefined (reading 'size')；已写状态查询后处理，不重放未知生成。


005受控边界实测：原图4000×3000成功解码/真实canvas生成；产物4000×3000 / 73268 bytes，显示实测：71.6 KB / 目标 200 KB（按KB一位小数），出口同path=true。原始005-generated-read、005-product-meta、005-save-boundary及005-product.jpg；005-a2-01-result待视觉。**005最新BLOCKED**：原生选图未证、必需预览/数值文字待独立视觉；以上功能子事实有效。


## E2E-TC-review-006 / attempt1 受控选择前置

沿005已登记文件/选择Mock；真实总览→百宝箱→长图拼接，参数/调序/删除/导出全部真实元素tap/input。系统文件选择贡献仍BLOCKED，不以受控返回伪称。


006执行异常：missing pages/kit/index .btn-primary；未知产物先查saved路径，不重放。


## E2E-TC-review-006 / attempt1 受控选择前置

沿005已登记文件/选择Mock；真实总览→百宝箱→长图拼接，参数/调序/删除/导出全部真实元素tap/input。系统文件选择贡献仍BLOCKED，不以受控返回伪称。


006执行异常：Uncaught Error: readFileSync:fail http://usr/cc-helper-work/work-1795089795065-2-4em42i7rkkq.png not found；未知产物先查saved路径，不重放。


## E2E-TC-review-006 / attempt1 受控选择前置

沿005已登记文件/选择Mock；真实总览→百宝箱→长图拼接，参数/调序/删除/导出全部真实元素tap/input。系统文件选择贡献仍BLOCKED，不以受控返回伪称。


006功能文件测量：gap40=100×240；gap0=100×200；gap10=100×210；gap20=100×220；非方1000×600→640×384。006-summary及每产物-meta/state可追溯；预览/字母顺序/四角待独立视觉。**006最新BLOCKED**：原生选择器贡献未证及视觉待判；尺寸/交互独立事实保留。


### 006最终对账

|断言|事实/证据|五态|
|---|---|---|
|kit F04 AC03/a1|真实拼图页调序C/A/B后删A=C/B，gap40/0/10/20产物分别100×240/200/210/220；006-summary、每gap-meta；文件同一受控保存出口捕获|PASS|
|kit F04 AC03/a2|1000×600非方图真实宽640生成640×384，006-wide640-meta，等比尺寸事实|PASS|
|真实选择器/视觉|系统chooseMedia未可观测且原图字母/四角图内容待视觉席读图|BLOCKED|

**006唯一TC最新BLOCKED**（功能尺寸/交互子断言PASS；原生选择和视觉未完成）。首次工作文件not-found为页面cleanup读取错误，未作为产品失败。


005/006收尾：精确清理runtime-image-paths列出的5个TR19源文件，006-cleanup逐path remains=false；冷刷新后__TR19IMG undefined/API恢复，K6 exact=true，006-restored-cold。本机fixtures产物保留为证据。

### 003 attempt2 补持久化
只补普通完成→冷刷新→同id新读，不重跑已完成分支。

|003-a2 / 2026-11-19T12:12:01.556Z|受控本地夹具；D222|TR19-003-a2主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|


003 attempt2补证完成：真实checkbox完成TR19-003-A2，等待提交后官方冷刷新，003-a2-cold-read新runtime同id done=true；真实再进列表已完成tab可见同id，003-a2-done-list。todo F07 AC06普通完成持久化贡献 **PASS**；003整体仍BLOCKED（真实今日新建日期支）。


## 最终资源交接

最终逐键恢复：`restore-final.json`提交后官方冷刷新；`final-cold-restoration.json`新runtime验证K6存在位/类型/原值exact=true，所有探针undefined、maintenance=false、reloadPending=false；精确TR19源图片残留0。初始页面overview/单页栈，结束同。产品生成工作文件已自行清理；本地fixtures/images/screenshots是本次证据保留。无pendingTask、无待确认写入、无Mock/未决系统模态；GUI/CLI交还root，原工程窗口保留。

## 最终五态总表（本批唯一当前结论）

以下覆盖早期“执行中”临时文字与已显式更正模板错误，不删除原attempt。所有证据短路径相对本周期根 `docs/testing/cycles/TEST-review-20261119-01/`；执行时间原件ISO为UTC，报告解读时+08:00。

| TC | 最新状态 | 已执行/有效事实 | 未完成或失败 | 稳定证据锚 |
|---|---|---|---|---|
| E2E-TC-review-001 | PASS | 冷启动总览；四快捷一次新增/取消；五模块根返回；四库集合及K6不增；录音start0/识别0 | 不声称原型视觉全量一致 | 001-trace / 001-final-check / 001-restored-cold |
| E2E-TC-review-002 | FAIL | 真实123.45保存amountFen12345；同id可经模块首页查得 | 保存错误返回overview（主理人关联E2E-BUG-ledger-001）；原生删除取消/确认无可靠交互证据，子断言BLOCKED | 002-saved / 002-after-save-settled / 002-a1-01-saved；002-restored-cold |
| E2E-TC-review-003 | BLOCKED | 六类夹具总览2/逾期1；真实完成1/撤销2；1675ms内撤销同id；attempt2完成→冷刷新→done新读PASS | 真实新增今日日期选择未完成，不能由补齐B夹具证明新增 | 003-overview-* / 003-complete / 003-undone / 003-a2-cold-read / 003-a2-done-list |
| E2E-TC-review-004 | PASS | 两新表空值/今日/jin/保存禁用；真实67.5kg与135jin分别67500g；各回体重首页/count1→2 | 无 | 004-fresh/input/saved-0/1；004-restored-cold |
| E2E-TC-review-005 | BLOCKED | 受控选图后真实4000×3000 canvas压缩：73268 bytes、71.6KB/200KB；同path保存出口 | 原生选择器未验证；预览/数值可见待视觉。真实相册不在本批 | 005-generated-read / 005-product-meta / 005-save-boundary / 005-product.jpg |
| E2E-TC-review-006 | BLOCKED | 真实C/A/B调序→删A=C/B；gap0/10/20/40实物100×200/210/220/240；第二图top140；宽1000×600→640×384 | 原生选择器未验证；图中顺序/四角内容待独立视觉 | 006-reordered-CAB / 006-removed-CB / 006-summary / 006-pixel-measurements |

批次唯一TC计数：PASS2 / FAIL1 / BLOCKED3 / NOT-RUN0 / N/A0，分母6；子断言不与TC混计。仅本批执行完成，周期verdict仍pending。无业务修复发生，不称修复回归；工具/环境恢复不计修复次数。未选其余36条仍由主理人安排。

桥接：wechatide skill-call开窗/刷新/console可用，currentPage两次超时停用；官方cli auto确认原工程AppID/9420后现有miniprogram-automator0.13.0真实元素tap/input可用。系统native确认命令回执不可靠、日期picker未出现可操作状态；CUA -3811/局部截屏失败单列环境障碍。未修改业务代码/依赖/构建配置，198源文件终段复核零漂移（source-recheck.json）。原生工程直接编译同原始路径，实际SDK/page/新旧数据行为已核；无独立后端/部署版本。

夹具所有写入结果由seed-read/state/restore文件确认；K6原值快照0600可解析且存在位/原类型保存，真实ai键符号已从模块解析，无明文值进报告。最终恢复时间2026-11-19 20:15:05+08:00，`final-cold-restoration.json` exact=true，overview单页栈，三个probe undefined，maintenance/reloadPending=false，TR19运行目录源文件0。最终console仅SDK/lazy两项；最终network摘要为微信SDK遥测（final-network-redacted.json），不把它说成业务识别或“网络全空”。无pendingTask/未决业务写，GUI/CLI已释放给root；原工程窗口保留。

## 待独立视觉候选（6张；执行侧仅核取景）

候选机器可读清单 `fixtures/smoke-01/visual-candidates.json`。005结果截图已确认稳定产物/数值区在画面；006两截图保留产品自身保存toast，目标字母/四角可见；实际文件直接送判无需重拍。未将执行侧自检当视觉PASS。

- `005-number` — [screenshots/smoke/005-a2-01-result.png](../../screenshots/smoke/005-a2-01-result.png)：实测71.6 KB/目标200 KB文字可见；依据005-product-meta 73268 bytes/1024 round1；另判预览可见，不判断相册真实性
- `006-CB-preview` — [screenshots/smoke/006-a1-01-CB-gap40.png](../../screenshots/smoke/006-a1-01-CB-gap40.png)：预览与两个缩略图字母顺序均C上B下；图中产品保存toast保留，不影响目标预览/缩略图
- `006-CB-product` — [fixtures/smoke-01/006-gap40.png](../../fixtures/smoke-01/006-gap40.png)：实际成品字母C上B下且只有两块；gap及高度另由006-pixel-measurements证明
- `006-wide-original` — [fixtures/smoke-01/TR19-wide.png](../../fixtures/smoke-01/TR19-wide.png)：非方原图，四角标记基准：左上红/右上绿/左下蓝/右下白；与006-wide640成品配对
- `006-wide-product` — [fixtures/smoke-01/006-wide640.png](../../fixtures/smoke-01/006-wide640.png)：与TR19-wide.png配对，四角内容保留且无裁切；等比尺寸1000x600→640x384已文件实测
- `006-wide-preview` — [screenshots/smoke/006-a1-02-wide640.png](../../screenshots/smoke/006-a1-02-wide640.png)：页面预览显示完整四角；图中产品toast保留。

交主理人：消费上述表与6图清单；确认002保存落点缺陷并安排依赖范围；003新建日期及002原生确认需可靠系统交互通道/用户代执行证据，005/006需真实选图补证并独立视觉判定。下一席可沿原工程单栈，无本席资源/Mock/夹具残留。

## 独立视觉结果采纳（A批开场追加）
rounds/smoke/visual-judge-20261119-01.jsonl中6张业务实图/8条业务判据PASS；另2条为判定通道校验，不计业务。005/006图片排列、画布几何和色块视觉条件已获独立判定；真实系统选图仍BLOCKED，原失败/边界保留。
