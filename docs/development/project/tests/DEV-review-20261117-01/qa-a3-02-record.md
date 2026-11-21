# DEV-review-20261117-01 · A3-02 QA 独立定向回归

2026-11-17 Asia/Shanghai，QA测得全；fix_attempt_id **DEV-review-20261117-01-A3-02**；T-review-001 / BUG-review-003 / D-220、D-221、C-019。N=2含主理人，无再委派。生产只读，只修改正式测试及qa-a3-02证据，保留他人工作、旧日志、原红例和索引。

**本次窄修复回归PASS：原2红转绿，72/72定向Node通过，3个隔离变异均被对应断言抓红，原生单位整组保护与三空格备注确认/保存均通过。本次无新的有效产品失败，A3-01有效失败1维持，A1历史失败另存。主理人可安排B独立进入。完整A3仍有先前BLOCKED/NOT-RUN，不据此宣告A3全AC、项目或全部开发完成。**

## 输入、基线与方法

- 源码为mini-a3-02-source-baseline.json的30文件，aggregate `b39a539f6e9fd9558d355c22f6551cd7d77bf5b25cad300c568cb7d99fef8e60`；进入、限流后恢复、结束均完整核验。相对A3-01仅`miniprogram/pages/weight/add.js`变化。HEAD仍9000bd6402f5e5ab037e79ccf58f4644b5e257bd，仅HEAD不代表本次未提交源码。最终测试全54文件基线及涉及依赖哈希见qa-a3-02-test-baseline.json / source-after.json。
- 架构v2.1 §3.5及history/architecture-A3-clarification.md：F02:82显式unit锁住整组，同异候选均不单填数值；F03 B9/AC19与连续操作要求note用户输入后清空/空白仍受保护。真正新表/成功会话失效重新初始化，辅助往返/失败不重置；日期只接受未手选且有效候选。此为已有需求窄澄清，无用户待决，未消耗正式架构升级。
- 原mini-a3-02回执/44+20作者自查仅作输入，不能替代本QA执行。首步在**未加强断言前**跑原2条测试原链，2/2 PASS；保留qa-a3-02-original-repro.log。之后才按v2.1加整组空值/禁保存断言及28条正式边界，不削弱旧断言。
- Node v22.22.3；真实App reader/Page/commit/handoff/onShow+ready。外部wx IO、导航、系统modal回调可控；生产函数不替换。新增备注链使用真实voice.finishSettle准备候选→voice.onConfirm作为真实handoff生产者→add.onShow消费；不是只调用apply helper。不同单位的消费边界通过真实handoff与完整生命周期输入，模拟坏/旧候选，不冒称识别服务输出。
- 原生官方`wechatide -c Codex`0.3.11、实际SDK3.18.0，项目miniprogram，逻辑375×721/图608×1316；角色既有本地登录。8个外部wx IO隔离合成map，真实六键仅内存保全，analytics=false，无真实ASR/网络/麦克风行为。GUI由主理人两次明确移交。

## AC / TC / 方法 / 结果

| AC / 风险 | TC与执行 | 原始证据 | 结果 / 限制 |
|---|---|---|---|
| F02显式unit，F03 B9，§3.5 | 原TC003-unit：显式lb+空值→kg回填→完整onShow。v2.1补空text/valueDraft、canSave=false | original-repro.log；impact.log；lifecycle测试 | PASS；原A3-01红历史保留 |
| F03显式清备注，F02:82 | 原TC003-note：note写后清空→回填含note→onShow，仍空 | original-repro.log；impact.log | Node PASS；原生精确空串仍BLOCKED |
| 三单位×同异候选 | TC003-02 unit6 | 当前单位点击即意图，实际偏好重新读后仍锁组；候选日期/备注独立可填；空值、原单位、禁保存，onSave零记录零写 | intent-first.log / impact.log | PASS6，按v2.1无同单位例外 |
| 备注清空/三空格/原有/未触碰 | TC003-02 note4 | 真实voice.onConfirm→add生命周期；打开收起不建立意图；设置读返回/再次语音；实际主库set故障保状态、真实第二保存、全新runtime冷读单条67500g/精确note/voice | impact.log | PASS4；故障hit=1确保触达，不靠禁用按钮假失败 |
| 弹层取消/新表/失效资格 | TC003-02 eligibility6 | 单位层打开关闭与备注展开不建意图；取消后新表可填；settings真实onClear→外部modal取消/失败/成功，只有完整成功经生产失效重置；成功todo清不重置weight意图 | impact.log | PASS6；modal是外部平台回调替身，不声称原生系统点击 |
| 日期 | TC003-02 date8 | 默认合法可填；缺失/坏日/未来保此前有效日期；显式今天/历史受保护；无效选择不创建意图，既有保护也不解除；其他字段仍可填 | impact.log | PASS8；原生picker取消未补 |
| 候选合法性 | TC003-02 group4 | 缺值/非法字符/9.999kg原值下限/未知单位保持空组、不获取意图；后续合法67.5kg可正常填 | impact.log | PASS4 |
| F02 AC03/04/11/22/23、F03 AC19、A17影响面 | 既有TC003/00713+旧weight31 | 双ready时序、67500g冷读、135斤手填保护、键刷新、单位确认/取消、失败重试、五来源取消/保存/编辑/新增隔离 | impact.log | PASS44；UI系统返回/焦点边界仍保留 |
| 故障敏感性 | M003-unit/note/date | 临时目录复制真实源码和测试，各仅去掉一个guard；各选定基线exit0、变异exit1，命中相应断言 | sensitivity.cjs/log和6份base/mutant.log | PASS3，不累计入72用例 |
| 原生单位保护原反例 | TC003-unit-native | 真总览快捷→真选lb→真语音入口→合成候选→真确认回填；新读空值/lb/禁保存，sets0 records0；独立备注可填 | native.log；unit-protected.png | PASS，完整确认返回链；合成候选不是ASR |
| 原生备注空白正向闭环 | TC003-note-native | 真三空格input→真确认回填，仍三空格/67.5kg，确认零写；真保存→新wx.getStorage读单条67500g/kg/voice/三空格，落体重首页 | native-continued.log；note-protected.png | PASS；精确删空不由空白替代 |
| A29/TC00838 | 有据引用A3-01 | qa-a3-independent.log中38项；生产overview/storage/ledger/weight/App及共同依赖字节不变，仅add.js变化且TC008不依赖add页面 | qa-a3-02-reused-evidence.json | 继承既有PASS，不重复计本轮72；本次未重跑大矩阵 |

计数：28新边界=6unit+4note+6资格+8日期+4非法组；加13生命周期+31旧weight=72，0fail/skip/cancel/todo。原2红的单独重跑在72中再执行，不计74。变异、原生事件与引用TC00838分别列示，不伪增自动用例数。

## 改动覆盖与测试依据

| A3-02实际差异 | QA覆盖 | 限制 |
|---|---|---|
| onLoad/invalidateSessionState初始化noteTouched | 新表、真实全清取消/失败/成功及todo作用域，初始/成功释放可填 | 系统全清确认通道沿A2边界 |
| onNoteInput标用户意图 | cleared/whitespace/existing/untouched全矩阵、设置和重试不重置、写失败后保存冷读 | 精确空串原生工具限制，Node已真实事件执行 |
| applyPendingVoice unitTouched及候选合法性 | 三单位同异、135斤、空白层取消、无效四组及后续合法正控、双ready时序 | 正式消费边界不代表ASR服务 |
| 日期validateDate | 有效/缺失/非法/未来、显式今天/历史保护，M003-date反向变异 | 原生picker取消未执行 |

正式测试仅新增`review-a3-02-intent.test.js`，加强`review-a3-lifecycle.test.js`的原unit反例三条断言，旧期望未删除/翻转。原文件快照qa-a3-02-before保留。测试新旧语法检查exit0，diff检查exit0；新文件未跟踪，另做读取级检查，版本哈希与快照可追溯。三变异证明断言敏感性，方法有效性仍交审C独立复核，本席不自称审C认可。

## 中断、恢复、原生时点和安全交接

1. 中断前已完成72项、3变异及单位原生复验。首段日志最后08:29:41只有三空格已输入、pending0/sets0/records0；没有确认，不把这段单独计备注通过。
2. 宿主出现通用429 Too Many Requests / exceeded retry limit，request a0f31489-91d6-4122-b726-749f902bf62f。配额类型/余额/重置时间不可得，不声称账户硬额度耗尽。主理人核errored/无进程后接管，08:33–08:35执行本席保存restore脚本、reLaunch总览；8IO/6键恢复及真写删0记录在root-a3-02-recovery.jsonl，检查点root-a3-02-rate-limit-checkpoint.md。主理人机械收尾没有代本席业务结论。
3. 主理人有界退避后续原席，重新明确授予GUI；本席核源码manifest及正常总览无probe后再次建立合成IO。另起native-continued.log，原日志不再追加、不覆盖。只补未完成备注场景；未重复72项/3变异/单位场景，未换席或循环探测。
4. 真实三空格input后query/新读noteTouched=true；真实语音按钮、候选准备、真实核对主按钮后回同表：note仍三个空格、67.5kg、canSave true、sets0/records0。截图保留，再真实保存，新读raw单条67500g、unit kg、source voice、note精确三个空格，去weight/index。sets2/removes1是**合成IO**记录的正常保存附带操作，绝非真实介质写；两次恢复均证明真实写删0。
5. 续段安全恢复逐引用恢复8IO、内存逐项比较真实6键存在位/值全等；pending0/probe删除，readOnly重载ok/writable true。reLaunch overview，最后loadError/reloadPending/probe均false、console error过滤空。未留下录音/modal/pendingTask/后台服务或未知副作用。GUI已消息明确释放给主理人，IDE保留；之后仅归档。
6. 两图由QA实际view_image：单位图为空值的灰0占位+磅+保存禁用，备注图为67.5公斤/展开空白备注/保存可用。qa-a3-02-visual.md只证明这些状态，不声称同状态原型像素/真机/读屏完整验收。

## BUG、计数与待验范围

| 项 | 本轮结论 | 下一责任/限制 |
|---|---|---|
| BUG-review-003/A3-note | 原精确清空Node同反例PASS；原生三空格和保存PASS | 回归已过，主理人/原维度审查消费；精确原生删空仍工具BLOCKED |
| BUG-review-003/A3-unit | 原同链与加强整组断言PASS，原生确认PASS | 回归已过，保留A3-01旧失败而非覆盖 |
| A3-02有效失败 | 0；A3-01历史1保持，未触发同因第二次失败架构升级 | A1历史独立；integration新增0 |
| 通用429 | 中断与主理人机械恢复均留痕，已完成原任务剩余段 | 非产品FAIL；再次同类限流按主理人停派规则 |
| 精确空串 | 官方CLI0.3.11 input value min1/-32602已知，未重复 | BLOCKED；需支持清空的官方交互/可靠原生键盘通道，不能setData冒充 |
| 系统返回/手势/硬键、日期picker、系统单位确认、真实焦点 | 本轮未新增证据，继承原BLOCKED/NOT-RUN | testing核方法适用与具体可执行入口；API navigateBack不替代 |
| 同状态原型配对、真机/真实ASR/物理介质 | NOT-RUN | 必需范围仍需完成，不自动改N/A |

本次**窄修复必需定向检查满足**，可交原维度复核并允许主理人安排B独立工作；完整A3因上述边界仍不能交“全部完成”。B、全量门禁本段NOT-RUN、另派，不因本轮绿跳过。开发后独立验收仍按项目选定入口由用户发起，本席未启动③或fullstack-e2e。

## 冻结与可复核入口

qa-a3-02-evidence-index.json为最终冻结索引，带本段文件哈希、源码/测试aggregate、复用原证据及主理人收尾引用；本段原始测试、失败/变异、GUI两段和截图均齐。qa-a3-02-source-after.json含生产30文件verify与原TC008依赖等价证据；测试输入53/输出54文件，只有2正式文件变化。冻结后本席停止文件写入、GUI和工具操作，下一责任主理人消费记录并安排后续。
