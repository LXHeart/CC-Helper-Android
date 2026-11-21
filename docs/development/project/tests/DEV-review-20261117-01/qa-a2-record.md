# DEV-review-20261117-01 · A2-01 QA 执行记录

日期/执行人：2026-11-17，Asia/Shanghai，QA「测得全」。阶段：A2清空恢复/模块作用域独立验证。fix_attempt_id：**DEV-review-20261117-01-A2-01**。D-220/D-221、dispatch-qa/C-019；N=2含主理人，未再委派。生产只读，QA只改正式测试与qa-a2-*证据；原工作区/索引/其他周期记录保留，未改业务源码、依赖、Git或已冻结A1证据。

**结论：协议与作用域的定向Node验证PASS；原生恢复入口及恢复前后草稿回流PASS。A3开发所需恢复/作用域接口基础已满足。A2完整验收仍有BLOCKED/NOT-RUN，不能据此宣告A2全部AC或全项目开发完成。** 系统清空确认/取消与成功清空完整原生流仍受既有通道阻塞；真实介质恢复/真机与原型同状态配对未执行。方法适用性交独立testing审查员，不自称审C已认可。

## 输入、版本与环境

- 项目根 `/Users/LXH/claude/CC Helper`；包根 `/Users/LXH/.codex/skills/fused-mp-dev-team`，磁盘manifest版本2026-11-16-channel-boundaries-v4；实际热加载版本unknown。已读testing/documents/runtime/delivery/wechatide/visual和test-record模板，按A2边界读实现差异与模型；未整读超长PRD/i18n/原型。
- HEAD `9000bd6402f5e5ab037e79ccf58f4644b5e257bd`。完整26生产文件基线：mini-a2-source-baseline.json，聚合 **721e4be1a3dd0cbcae93d9f2747cf940e650d32631469fb8fc2114238790998b**。11项A2增量见mini-a2-incremental.diff；作者回执只作输入，39场景/66/27作者结果未计入QA通过数。
- QA前后逐文件SHA核对：qa-a2-source-before.log（07:05:35+08:00）、qa-a2-source-after.log（07:20:20+08:00），均changed_files=[]、ok=true。
- 需求：expiry F05 AC11/12、F07 AC13/14；todo F07 AC04/10/14及IF01/04关联导出；T-review-001 A2/TC-review-DQ-001、TC-review-006；architecture/data-model v2.0 §3.4/§3.5/§3.9及模型§2.5/§3/§4；IF-project-03 v2、IF07 v1、D221。按已确认契约推导期望，未按作者输出翻转业务规则。
- Node v22.22.3/macOS。正式测试/辅助15文件基线 qa-a2-test-baseline.json：**f67c7b29d757e1daf9b6e101773af29221721fd094a666b06b069902e070409a**。新增3文件（A2 helper/protocol/pages），修改6个旧测试；精确QA增量qa-a2-tests.diff；旧文件快照qa-a2-test-before/。
- Node新用例只替换wx IO、网络与确认回调，页面方法/队列/恢复/失效调用为生产代码；可控屏障确保并发实际抵达挂起点。旧cr006保留其已有ai.extract替身，断言只作历史识别生命周期影响回归，不把该层Mock称完整网络验证；新增A2迟到识别用wx.request外部边界走真实ai.extract。
- 原生：`/usr/local/bin/wechatide -c Codex`，skill0.3.11，status equal、loginExpired=false、cliTokenRequired=false；实际项目 `/Users/LXH/claude/CC Helper/miniprogram`，SDK3.18.0，375×721，截图608×1316。首次currentPage/受控只读确认新onRecoverClear方法，运行中行为对应送验源码，未需要再次refresh。无独立bundle哈希接口，运行构建由当前IDE路径/方法/实际行为与源码前后manifest关联。

## 实际命令、时间与结果

最终定向命令（项目根）：

```sh
node --test miniprogram/tests/review-a2-protocol.test.js miniprogram/tests/review-a2-pages.test.js miniprogram/tests/review-a1-storage.test.js miniprogram/tests/clear-results.test.js miniprogram/tests/storage-queue.test.js miniprogram/tests/review-a1-pages.test.js miniprogram/tests/review-a1-02-retry.test.js miniprogram/tests/t-todo-001-pages.test.js miniprogram/tests/fix-wf3-session-invalidate.test.js miniprogram/tests/export-backup.test.js miniprogram/tests/ai-errors.test.js miniprogram/tests/cr006-stale-recognition.test.js
```

- `qa-a2-impact-02.log`：**222/222 PASS，0 FAIL/cancelled/skipped，exit0**；2026-11-17 07:12:58–07:12:59+08:00，duration934.46ms。其中新增正式协议56、页面17，共73；参数化用例实际各自执行，非作者场景组计数。
- 新增协议首次：qa-a2-protocol-first.log，52/52；页面首次qa-a2-pages-first.log，15=11pass/4fail（QA写错onCheck方法名，详下）；更正后qa-a2-pages-corrected.log15/15。后加6项（旧日志、旧只读视图、原缺键恢复、成功后冷启、导出迟到读、ready迟到发布）纳入最终222，未只写不跑。
- 旧三套原跑：qa-a2-legacy-original.log，50=17pass/4fail/29cancel，exit1；迁移后qa-a2-legacy-migrated-first.log50/50。影响组初跑qa-a2-impact-first.log216=209pass/7fail，无取消；另三套迁移后qa-a2-consumer-migrated.log27/27。
- 反向敏感性：`python3 .../qa-a2-sensitivity.py`，3个隔离临时源码副本：跳过密钥恢复/跳过journal验证/todo调用all失效，均被正式断言ERR_ASSERTION抓红、0cancel，退出1；三个原始log及qa-a2-sensitivity.json。临时副本自动删除，生产未动。不是全量mutation或审C结论。
- 新测试node --check、六旧测试git diff --check均exit0，工具回执07:20+08:00。未跑npm test、全量变异/其他项目门禁；A3/B与终局门禁另派。
- 原生完整命令/非敏感合成脚本/原始stdout/stderr/exit及逐步时间：qa-a2-native.log（07:14–07:19+08:00），驱动qa-a2-native.py；最终来源只引用本冻结日志，后续不得追加。

## AC、TC与方法回链

| AC/P-ID | TC/断言组 | 要求/实际方法及版本 | 实际结果与证据 | 状态及限制 |
|---|---|---|---|---|
| expiry F05 AC11、F07 AC13；D221/IF03 | TC-review-DQ-001 / 完整准备 | 新协议实际生产链、合成IO：五slot原类型/原文/存在位，日志一次写并读回；逐5键snapshot fault；单键/总容量不足、throw、写已落但fail、验读未知/错值；undefined/NaN/Infinity/-0/BigInt/Date/含undefined拒绝 | protocol测试对应`DQ snapshot...`、`DQ journal prepare...`、`DQ non-JSON...`；失败未删任何原键；异常日志留闸门后显式恢复。qa-a2-impact-02.log | Node PASS；实际平台容量阈值/介质故障未据此通过 |
| 同上 | DQ001 / 删除、回滚失败矩阵 | 五原键依次delete fault；5×restoreWrite/Verify；原缺键补偿remove fault；回滚journal cleanup fail | 原文逐键相等、完整日志保持；受阻时新主写/todo/prefs/key/再次清空/导出拒绝；显式恢复后第二合法写、重建runtime新读保持旧账目12345分/体重67500克/物品/待办。原删除失败停止在目标键 | Node PASS |
| 同上；IF03状态 | DQ001 / outcomeUnknown | 最后journal delete fail且存在性未知，分别模拟实际已删/未删；随后恢复查询 | 未知阶段旧core/计数/会话保留、不报cleared；存在则回滚、缺失且五键空才cleared | Node PASS；真实未知回调/介质NOT-RUN |
| D221 / 模型§4、OF01/02、WT-P03 | DQ001 / 冷恢复 | 生产操作生成journal+0～5原键删除后的真实合成快照，重新加载模块/App；成功marker已删后另测冷启；坏JSON/version/slot/value/日志IO未知 | 7阶段冷runtime恢复/正常空态；有效日志在load/seed前恢复，坏/未知不覆盖日志；新写无复活。`DQ cold...`、`existing valid journal...` | Node PASS；IDE进程退出/真实物理键回放NOT-RUN |
| IF03/05/06；D221共享闸门 | DQ001 / 并发准入 | 两生产队列各有一个setStorage barrier，清空真实等待；新写在第一await前被拒绝；alerts无乐观置位；旧读视图 | 两barrier确实各命中；只放行主写仍无journal，放行todo后snapshot包含已准入两次写；key/prefs/todo clear/main新回调均不执行；物理删完前读仍旧key/todo/main | Node PASS；此例并发点/正控制实际命中 |
| expiry F05 AC11/F07 AC13 | DQ001 / 页面取消、失败、恢复 | 实际页面input方法+modal success回调；失败保4模块草稿/识别/撤销/栈外表、计数 | `TC006 all cancel/fail...`、撤销fail及迟到网络fail；settings/overview明确恢复入口，不将“重试恢复”当新清空；原ai输入保留 | Node PASS；原生取消/确认部分BLOCKED，整条AC不标全部PASS |
| expiry F05 AC12/F07 AC14；todo F07 AC14；IF07 | DQ001 / 全清成功失效 | 全部六键不存在后、闸门开启前调用生产all失效；当前四模块表单、栈外todo、undo、交接、真实网络迟到回调 | 空库及计数、ready一致；旧undo零写/迟到回调不复活；新合法空态导出 | Node PASS；系统确认→成功全清→原页返回原生完整流BLOCKED |
| todo F07 AC04/10；BUG-review-006；IF07 | TC-review-006 / todo作用域 | settings实际onClearTodo+modal取消/确认，失败IO、成功删除；原ledger实例onShow返回 | todo取消/失败全保留；成功只删todo及自身会话；ledger金额123.45、weight67.5、expiry草稿/ledgerFill/weight handoff/key保持；off-stack与undo失效 | Node PASS；原生系统确认及todo清空整条回流BLOCKED |
| IF01/04、todo F07导出 | DQ001 / 维护与迟到导出 | 实际exportBackup/buildExport；实际慢load和维护期ready回调 | 维护期拒绝导出，恢复后12键App+todo信封不含密钥/journal/损坏raw；clear成功后旧count/ready不重现 | Node PASS |
| A29 / 新恢复入口、DQ001 | TC-review-DQ-001-N1/N2 | 官方模拟器真实input/tap；外部8IO合成map，故障配置为环境准备 | settings与overview均tap失败保日志，解除故障再tap恢复5原值且无journal；同实例ledger失败返回和恢复成功返回均123.45。qa-a2-native.log及5图 | 原生恢复与草稿回流PASS；不是全清确认或物理冷进程恢复 |
| P7/R0-HZ/CT/SA/LAY / 新恢复卡 | DQ001-V | 设计方向/令牌/原型相关段静态；5张截图实际view_image | 恢复卡文案/按钮清晰、正文换行，非假空态，沿既有错误卡；qa-a2-visual.md | 局部可读性PASS；无同状态原型图/未测热区、窄屏、输入法，NOT-RUN |
| WT-P01/02、TP02/03、LP01/02/03 | 识别/敏感回调关联 | 合成请求和既有stamp链；正常导出排除敏感值 | 新测试实际ai.extract→wx.request，成功清空后迟到结果作废，失败后仍有效；恢复日志只本地合成存储 | 本次客户端断言PASS；录音/真域名/授权/真实网络NOT-RUN且不扩大声明 |
| KIT-P01/02/03/06/08等图片风险 | B组 | 当前A2无图片代码变化 | 留给既定B批次；未执行本次范围外用例 | 本A2 N/A（QA依据T-review-001 A/B边界与架构风险表）；不注销B风险 |

结果不按表行重复相加。222是自动用例数；2入口、2同实例返回及5图片是各自原生证据，不混计为额外自动通过。整体AC存在方法缺口时仍保留BLOCKED/NOT-RUN。

## 实际改动覆盖与预期迁移

| A2生产改动（11文件） | 本次覆盖 | 证据/结果 |
|---|---|---|
| storage-runtime.js：共同闸门/准入资格/旧视图/删除三态 | 两队列实际交错、所有业务入口拒绝、旧读视图、未知删除、成功失效前关闸 | protocol56及legacy队列，PASS |
| storage.js：五键journal、准备/提交/回滚/冷恢复/会话scope | 全阶段和每目标失败点，真实第二写/冷读，原不存在/对象/空串/null、坏日志、敏感导出 | protocol、pages、clear-results/M11，PASS |
| todo-store.js、ai.js：模块清空、同步key准入与确认不存在 | todo范围/撤销/新写拒绝；key维持旧读、被拒写清、精确安全日志 | TC006、ai-errors与A1-02安全日志影响面，PASS |
| app.js：先恢复再load/seed，发布版本 | 冷runtime7阶段；final-delete callback中旧reload不得覆盖新ready | protocol/pages，PASS；实际冷进程NOT-RUN |
| settings JS/WXML、i18n | 退役mainDeleted分支；维护/恢复/完成状态；AI草稿 | 正式Page用例、native settings真实恢复tap、实际截图，已测范围PASS |
| overview JS/WXML | 显式恢复入口、维护卡阻断空态 | Node+native overview恢复tap，PASS；A3聚合未在此扩验 |
| todo/export.js | 维护期禁导出，清空失效与晚读不重现 | pages两导出/慢load；既有todo页面回归，PASS |

本批测试迁移必须保留原预期与独立依据：

1. `clear-results.test.js`、`export-backup.test.js` M11：旧“主键已删且附属残留、mainDeleted=true/提示部分已清”→ **D221/IF03v2/expiry AC失败全保留**：status failed、mainDeleted=false仅诊断、全原值相等/无journal；首错即停，failures只有真正触达的失败键。UI失败文案改“原有数据与草稿已保留”，事件仍成功才上报。旧输出不删。
2. `storage-queue.test.js`：旧remove-only驱动无法推进新增journal set，原29取消非产品FAIL；驱动外部写/删仍保留真实队列。旧“clear期间新save排队并成功”→ D221在第一个await前拒绝、回调不执行；清空后另发合法新请求正控制仍成功。
3. `review-a1-storage.test.js`：全局keys未知首先涉及journal未知，按D221/IF06从readFailed→recoveryRequired；显式恢复确认日志缺失后才能开放todo clear。未删除读失败保护断言。
4. `clear-results`清单独key失败场景补初始render：真实用户点击前已渲染配置，失败回调保持原状态/输入；不再把未render的页面对象当已显示UI。
5. `cr006-stale-recognition.test.js`、`fix-wf3-session-invalidate.test.js`：内存core.setDB不代表IF05写资格，改外部存储seed+真实loadStoredDB；wxNotFound补成功keys枚举，不能仅凭getStorage错误串当缺键。保持原金额/失效/事件数量断言，27/27通过。
6. 新pages首跑4个方法名错误`onCheck`→真实WXML绑定`onToggle`，恢复4条撤销用例实际执行；原qa-a2-pages-first.log仍留。这是QA自身方法错误，不计开发失败。

全部原旧测试保存在qa-a2-test-before/，预期变更逐项由上述独立AC/契约约束支持；当前实现与作者说明不充当期望来源。审C需复核这些迁移和新断言，QA不代审。

## 原生执行、数据与安全收尾

1. 接手前mini已停止GUI且回传8IO/6键恢复，QA取得独占。现场currentPage为总览、无probe/pending/loadError，新恢复方法存在。没有调用CUA，既有`server -10005 / ScreenCaptureKit SCStreamErrorDomain -3811`未在相同条件重试。
2. 前置环境：六个真实键（含新增journal）的存在位/原值只存运行中内存；真实journal必须不存在。8个wx存储函数隔离到合成map，analytics=false，无真实网络/识别请求。原值不输出、不入仓库、日志或截图。
3. 原生input金额123.45→query/tap`.quick-note-go`进入设置；真实input合成AI草稿。环境准备以完整journal+空五键模拟中断，main恢复写失败；调用生产startup reload只是故障现场准备。真实query/tap`.retry-btn`后set尝试1→2、journal仍在/无pending，ledger同实例/金额、AI草稿保留。
4. 解除合成故障，真实tap重试；set累积7、remove1，五原值逐一相等、journal缺失、maintenance/loadError=false；CLI navigateBack返回原ledger实例，金额123.45。返回动作使用官方导航API，未声称系统返回按钮tap。
5. 回总览，再布置同恢复现场；实际query/tap失败后set9/remove1；解除后tap恢复set14/remove2、五键等价/日志缺失。此时旧ledger已卸载，日志中的ledgerSame=false/keyDraftUnchanged=false是overview不具备这些页面字段，不是草稿失败。
6. 另一次真实input/去设置，恢复未完成就CLI navigateBack，原ledger实例仍123.45，失败草稿回流实际可见。安全收尾才用恢复脚本完成合成journal恢复。
7. 收尾脚本逐引用恢复8个IO函数，真实6键存在位/原值内存比较全部相同，realWritesForwarded=0/realRemovesForwarded=0，pending=0，probe删除；生产只读重载state ok/writable true/loadError false。reLaunch总览，最后无probe/_reloadPending/弹窗、console error过滤空；未关闭IDE，无新增服务/长进程/遗留taskId。**GUI于本段结束已释放主理人，之后只写本报告。**

原生日志与图片只证明上述合成存储上的真实事件/视觉。没有改写真实业务存储；没有实际系统确认、实际进程杀停/重启、物理配额故障或真机回调。代码恢复能力与这些平台层未验项分列。

## 缺陷、计数与交接

| BUG/问题 | 归属/本次结果 | 状态 |
|---|---|---|
| DQ-001 五键失败全保留 | A2-01生产协议对应Node与原生恢复已过；未发现产品FAIL | 核心通过，完整平台/确认方法缺口未闭合，不独自关闭总缺陷 |
| BUG-review-006 todo清空误清其他模块草稿 | 正式真实页面input/取消失败成功矩阵PASS；反向todo→all变异抓红 | Node回归PASS；原生确认完整流BLOCKED |
| QA夹具/方法失败 | 原三套4fail/29cancel、影响组7fail及新方法名4fail：均有独立契约/触达依据迁移，保原红例 | 已更正，最终222/222；不是开发有效失败 |
| 既有GUI系统确认通道 | 未同条件重试；没有用模拟回调伪称实际确认 | BLOCKED；解除需通道新前提或testing认可等价方法的正式结论 |

本A2 fix_attempt有效产品失败 **0**；历史A1-01有效失败 **1**维持；integration新增0、CR新增0。不得以此抹掉A1失败，也不把测试夹具错/环境缺口算开发修复失败。

下一责任：主理人可安排A3实现，接口基础就绪；系统清空确认/取消/完整返回原生流、实际介质/重启及原型配对保留未验，由testing审查方法适用性并在同周期继续闭合。A3/B/全量门禁本次未执行。开发交付后的独立验收入口沿项目选择，由用户发起；本席未启动③或fullstack-e2e，不将当前必需缺口转称独立验收已通过。

供下游复核的唯一索引：qa-a2-evidence-index.json（本席全部写完后生成）。稳定证据含原测试快照、完整红/绿输出、3反向变异、5已查看截图、原生全命令/数据恢复、前后源码verify和正式测试基线。本席正式回传后停止文件写入和GUI操作。
