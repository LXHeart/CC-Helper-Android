# DEV-review-20261117-01 A1 QA 执行与修复交接

日期/执行人：2026-11-17 Asia/Shanghai，QA「测得全」`/root/qa_review_intake`；阶段 A1 独立工程验证。`fix_attempt_id=DEV-review-20261117-01-A1-01`。**终态 FAIL：BUG-review-004 / todo F-03-AC-12 的撤销失败重试入口未保留。** 主理人已结算 development 有效失败 1 次，下次 A1-02 沿同 BUG 修复。不能交为 A1 完成；A2 journal、A3、B 未实现/未验，不由本记录关单。

## 1. 最小有效反例与下一动作

- 用合成外部存储建立每周重复待办 A、普通 B，经真实 `app.onLaunch` → todo 列表生命周期 → `onToggle(A)` 完成；成功产生子条，共 3 条、doneCount=1。
- 只令下一次 TODO_KEY 写回调失败，再调用真实 `onUndo()`。失败回调确实命中，返回 false；生产 `todoStore.loadState()` 与页面都仍是原 A/子条/B、计数不变，无成功埋点，失败 toast 正确。
- **实际：`undoState=null`、`data.undo=null`，同一次撤销没有可用重试入口。** `onUndo` 在落盘前清掉上下文，失败回读只恢复 tasks。长期“取消完成”会保留生成子条，不能等价替代此次撤销。
- 独立预期：`docs/requirements/todo/requirements/F-03-完成与撤销.md:98` F-03-AC-12 要求完成/撤销/取消完成写失败后原条、下一条、计数不变且可重试；AC-06 要求撤销同时删除生成下一条。测试先核数据/计数/事件，再核同对象可重试，未更改生产实现。
- 正控制：同批 `uncomplete` 注入一次失败后，恢复真实写，再执行同动作成功；该例 PASS。

```sh
node --test --test-name-pattern=F03-AC12 miniprogram/tests/review-a1-pages.test.js
```

原始输出 [qa-a1-todo-failure-retry.log](qa-a1-todo-failure-retry.log)：2 项，1 PASS / 1 FAIL，exit 1，0 skipped/cancelled。正式断言位于 `review-a1-pages.test.js:97`；生产定位 `pages/todo/index.js:585` 与 `persist` 失败分支。**下一责任 mini：保留失败撤销的同对象重试能力及生成条关联，避免延后动作覆盖较新撤销；QA 先回归此红例，再有据选影响面，不重复全部旧有效证据。**

## 2. 冻结基线、运行与原始日志

- 输入 HEAD：`9000bd6402f5e5ab037e79ccf58f4644b5e257bd`。实跑生产为作者 A1 21 文件未提交工作区基线 [mini-a1-source-baseline.json](mini-a1-source-baseline.json)，聚合 SHA-256 `b5b7fb4d236f6c3b5d995d6634c9f627a96caaf5cec50f3b90129e98ccfe9884`。开始/中途/结束均核验无源码漂移；最终 [qa-a1-source-close-verify.log](qa-a1-source-close-verify.log) exit 0。
- 预期来源：architecture/data-model v2.0；T-review-001 v1.0 / A1；IF-project-01 v2、05/06 v1；D-220/D-221；[qa-intake.md](qa-intake.md) TC-review-001/002/004/005/009/010；本次补读实际 todo AC、ledger F-01-AC-09/10、expiry F-04-AC-01/03 与 PRD §6.4 分类唯一。
- macOS / Node v22.22.3；Node 只在外部 wx IO、平台壳及既有时间夹具处替身，真实 app/storage/todo/页面代码运行。新夹具读写深拷贝，模拟存储序列化；队列交错在首写回调屏障，断言第二动作已进入但读取尚未发生。冷读清相关模块缓存后走生产 reader。
- [qa-a1-final-focused.log](qa-a1-final-focused.log)：15 个套件、211 项，**208 PASS / 3 FAIL，exit 1，0 skipped/cancelled**。完整命令、时区起止、17 个测试/辅助文件哈希见 [qa-a1-test-baseline.json](qa-a1-test-baseline.json)。这是追加 AC12 两例之前的冻结运行，不能改写为终态 PASS。
- 追加 AC12 运行仅 2 项 1/1，不重跑全量。收尾 [qa-a1-test-close-baseline.json](qa-a1-test-close-baseline.json) 证明仅 `review-a1-pages.test.js` 追加两例，原文件前缀逐字哈希等于此前运行版本；其余测试哈希未变。当前测试聚合 `85df777eaf58b92b31dbae4046906fb8f880e3c9260fd67ba36bb6cf1fb9ebcb`。**分段共 213 个不同用例：209 PASS、4 FAIL；不是单条 213 项运行。**
- 全部本席变更见 [qa-a1-tests.diff](qa-a1-tests.diff)：13 个既有文件迁移，新增 2 正式测试文件和 1 小夹具。未改生产/依赖/git index。`git diff --check -- miniprogram/tests` exit 0；`.e2e` 原证据哈希仍等于 intake 冻结值。

## 3. AC / 风险 → TC → 方法 → 证据 → 实际结果

以下 PASS 只针对写出的子范围，不升级整条模块 AC 或未执行的真机边界。

| AC / IF / P-ID | TC / 实际方法 | 当前实际结果与证据 | 状态 / 限制 |
|---|---|---|---|
| todo F07异常/AC07；ledger F01-AC09；expiry F07-AC13；IF05 | TC-review-001：主库 fail/throw × prefs有无；枚举缺失/fail/坏结构；null/空串/数字；todo IO；主/todo删失败+未知复查；缺键新建 | `review-a1-storage.test.js` 目标断言；主/items/ledger/weights旧值、禁写、解除后合法二次写与冷读、缺键正控制通过；final-focused | PASS（Node）；模拟器真实缺键 fail+keys成功确认亦 PASS，native.log 末段 |
| ledger F01-AC10；IF05 | TC-review-002：真实删除方法+确认回调，首次主写失败→无关成功保存→冷读账 A/id/12300分；成功删除正控制；Promise reject回滚计数 | formal pages/storage 与 final-focused；失败删除不潜伏到下一写 | PASS（Node）。原生已到系统确认框，未确认，后续 BLOCKED，不能计原生删除成功 |
| todo F03-AC01/02/05/06/11；F07-AC06/07；IF06 | TC-review-004：独立 list A/detail B；首写成功/失败；pending完成→撤销；取消完成→清已完成；编辑→清空及反向；新增失败留输入 | Node 有受控屏障/第二动作进入/失败后成功与冷读，final-focused；原生 list 完成A生成子条、完成B→5秒内实际tap撤销B，A/子条保留 | PASS（对应子范围）；原生外部IO是合成map，非真机磁盘/并发证明 |
| todo F03-AC12/06；IF06 | TC-review-004-negative-undo / negative-uncomplete：各一次写失败→同对象读→重试 | todo-failure-retry.log；undo重试控件丢失；uncomplete可重试 | **FAIL / PASS**；BUG-review-004，A1-01有效实现失败 |
| expiry PRD稳定性/损坏副本；IF05 | TC-review-005：副本写fail/读回fail/不等/主重置fail；raw对象类型；ready屏障；quiet保副本/用户普通写清副本 | 新正式21项storage组、迁移storage/device-id/schema/queue，final-focused | PASS（Node）；真实介质损坏/真机恢复 NOT-RUN |
| expiry F04-AC01/03、PRD §6.4；主库commit | TC-review-009：category/add 同名/不同名；本页双击；失败留输入再成功；两个已有类同时重命名 | 正式pages受控屏障+冷读；native新增QA分类成功，再同名保留输入且仍1类/无第二写 | PASS（对应子范围）；原生跨页并发未另做，Node覆盖 |
| project A29、ledger F01-AC09；IF05 | TC-review-010：12页真实方法error→retry；主写与重读屏障；仅在途合并；alerts/track写保护 | 12页全部新读并清共享错误/零写；export未知态拒绝；final-focused。native总览 `.retry-btn` 实点：reads 2→5、writes/removes=0 | PASS（Node+总览原生）；其余11页WXML未逐页原生点击，不据方法调用称全部原生通过 |
| 旧全清附属键安全日志兼容；IF03下一段 | TC-log-prefs/corrupted/aikey：删失败且原键仍在 | clear-results 原断言保留，final-focused 3红；返回failures/键保留正确但无安全warn | **FAIL**，BUG-review-A1-LOG-001；主理人纳下一mini同批修复。无A1数据损坏实证 |
| expiry OF01/02、weight WT-P03 | 三态IO/配额/删/新读/cold | 上述Node+真实空键/非空键读 | 当前A1子范围PASS；A2 journal/容量/退出恢复、真机物理故障 NOT-RUN |
| project P7/R-0/HZ/CT/SA/LAY | 错误/恢复、分类与待办实现截图实际目视 | [qa-a1-visual.md](qa-a1-visual.md) | 实现局部可见性PASS；同状态原型成对图、窄屏/键盘/完整无障碍 NOT-RUN |
| A2/DQ、A3、B、真机外部服务 | 不在本次被派实施范围 | 本次未运行；未把旧全清部分成功断言当D-221验收 | NOT-RUN，继续按T-review-001指定段实施 |

## 4. 夹具 / 预期迁移与测试有效性

| 迁移 | 独立依据与原红例 | 本次处理与结果 |
|---|---|---|
| `_page-helpers`、storage/todo-store、category refs、ledger pages | IF05要求真实load建立写资格，fail不能当缺键；作者14失败独立再现 | `loadStoredDB`走外部合成盘+production load；resetModules仍不授写。`qa-a1-existing-before.log` 90项76/14 → `qa-a1-migrated.log`90/90；保留引用清理/导航/失败toast原断言 |
| todo公开save→mutate | IF06退役危险全表替换；不是按实现删断言 | 信封、写失败原断言改由真实mutate触发并断言写分支命中；新竞态用例补整体读改写证据 |
| 只读损坏load→保护恢复；schema根形状；deviceId与隐私偏好 | architecture §3.3 / data-model §2.3；读不可擅自重置 | 先断言只读坏态/零写，再恢复并核副本/重置库/原deviceId。旧schema用res.db可能拿到历史健康视图，现改核受保护恢复产物，避免假绿 |
| alerts/alerts-muted-dnd/cr007-cr008 | 真实load后使用返回实体，不再断言过时原fixture对象；受影响页面getApp补平台壳 | getStorageInfo/真实盘读写，异步quiet队列排空后再撤wx；提醒/静音/免打扰/跨日/计数/落盘原断言保留。alerts-track-before 8项3/5（命令误带不存在track.test.js，未把它称track测试）；formal-second 54/54 |
| storage-queue | 同IF05；quiet内部写应保损坏副本，仅普通用户成功写清理 | 存在键删除仍人工gate；不存在键立即平台fail后真实枚举，解决缺键清理回调悬挂。原27项11pass/13fail/3cancel → 夹具第一次9pass/18cancel → second27/27。无削弱有值删除交错屏障 |
| clear-results/export-backup/device-id共享消费者 | IF01/05；原全清测试只保留当前阶段影响面，不作为A2目标 | consumers-before40项10/30 → after35/5（其中2为getApp缺桩）→ second37/3；3安全日志断言未翻转/未跳过。final-focused仍3红 |
| quiet测试场景命名与实际参数不符 | v2明确quiet保副本，“用户正常保存”必须非quiet | device-id和queue对应正常用户保存参数true→false；仍断言副本最终清除；不改变quiet失败不toast但warn的要求 |
| 新ledger正控制延时导航 | 生产成功后600ms导航；测试生命周期必须覆盖该副作用 | pages-first 25断言通过但后续异步wx.reLaunch缺桩导致进程红，归夹具；加平台reLaunch与等待650ms后，formal-second/final-focused正常。未判产品失败 |

新正式用例48项（21 storage +27 pages），均独立于作者11组探针。`qa-a1-sensitivity.json` 与同名前缀日志保留7个隔离反向变异，全部由正式断言抓红：错误读当缺键、越过副本前置、移除todo串行、reject不回滚、移除分类唯一、复用完成ready、事务前删除。首个删除变异让目标写未到达，被“故障必须命中”断言抓到；另存 `qa-a1-sensitivity-delete-before-snapshot-precise.log` 精确复原旧时序，写fail实际命中后账目数0≠1抓红。敏感性批次早于重命名夹具由setData改为真实onStartRename/onInput及AC12两例追加；目标断言未改，当前版本运行另由final-focused/AC12日志绑定，不伪称变异重新覆盖了新增两例。临时副本已自动清理，未改实际源码。**未跑全量mutation，测试有效性仍待审C独立复核，不自称获审C认可。**

## 5. 日志兼容缺陷的影响清单

`runtime.readRaw/writeRaw/removeRaw` 本身不记录原始参数/值/errMsg。A1 差异中：

- 主库删除由旧 `removeKeyReliably` 的“删除 + 键名 + 原error正文”变为 `runtime.removeRaw`；三条旧安全键名留痕断言实跑红。返回false与failures仍正确，副本原值仍在。
- todo `clear`、todo写失败、损坏副本写失败、主库JSON解析失败原来含错误正文的warn也被移除（静态diff确认，不扩大为新增实跑FAIL）。
- 普通主库写失败仍有固定 `storageWriteFailed`；普通用户保存时副本清理失败仍有固定 `storageRemoveFailed`，对应旧队列用例PASS。
- 新runtime不输出原始业务值/密钥；旧errMsg/message可能携上游内容。下一实现应恢复必要的**安全键标签/枚举**，不得恢复原error正文。原有 commit同步异常等仍见e.message，交安全席按既有范围复核，不在本QA段擅改生产。

## 6. 原生 / 视觉与资源交接

[qa-a1-native.log](qa-a1-native.log) 已冻结，不再追加。工具为官方 CLI skill-call `/usr/local/bin/wechatide -c Codex`，根skill0.3.11；IDE工程 `/Users/LXH/claude/CC Helper/miniprogram`，SDK3.18.0，逻辑375×721，截图608×1316。交接检查版本equal、loginExpired=false、cliTokenRequired=false；身份字段不入本记录。生产源码始终作者冻结基线，未另refresh；运行时新版reloadData及故障/新读/保护行为实证关联，未声称取得正式构建包/二进制摘要。

真实读重试阶段先在进程内保留4个业务键原值，只返回比较布尔，不输出原数据/密钥；写/删保护实际计数均0。原生写入口阶段只用外部wx IO合成map，analytics=false，不向真实存储写入。实际输入与tap仍走页面WXML事件；未用setData/callMethod代替业务入口。分类重名留输入截图、todo完成/撤销后新读与截图已独立查看。

账目 `.lg-act-del` 查询命中并实tap后出现系统二次确认框（`qa-a1-native-ledger-modal.png`）。官方CLI动作枚举无该系统按钮入口；仅该能力缺口尝试CUA：显示名返回Invalid app，按实际app路径补读返回 **server -10005 / ScreenCaptureKit SCStreamErrorDomain -3811：音频/视频捕捉失败，无法开始流播放**。未确认、未触发删除写，记BLOCKED，不能用Node自动confirm充原生完成。未重复探测、未请求用户授权；解除条件是可用的系统弹窗操控通道或授权人工实际确认/取消后复读同对象。独立开发存储逻辑证据不因此失效。

收尾 `qa-a1-native-restore.js` 实跑证明7个wx IO函数逐引用恢复，4键原始存在位/值全相等；合成map和app._qaA1删除，readonly reload=ok/writable；真实写/删计数仍0。官方reLaunch关闭未确认框，`qa-a1-native-restored.png` 已目视总览无弹窗。最终evaluate：app/page loadError=false、reloadPending=false、临时probe=false，并真实核缺键读fail后keys枚举确认absent。末条额外runtime_info发生 automator timeout，该进程已exit1、无taskId；其前evaluate和已读取恢复截图仍有效，未把超时包装成功。console error过滤为空仅说明无命中。

**GUI已向主理人释放，IDE窗口保留；无待确认框、无本席未决taskId、无临时Mock、无本席服务或长跑进程。** 最后已确认页面为总览；超时之后未进一步操作GUI。本席只留下Node测试和冻结证据。A1-02先修BUG-review-004及日志兼容，再定向回归；目前不宣称A1完成/A2已验/全项目门禁通过。
