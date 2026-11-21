# DEV-review-20261117-01 / TEST15 工程门禁修复验证

run-id **TEST15-GATES-REPAIR-20261120-01**；2026-11-20，② QA `/root/qa_test15_intake`；D223，N=2含root，无后代派发。依据 `T-review-001-test15-gates-repair-dispatch.md`，两个检查点均经root消费后续行。**本次限定工程验证六项均PASS：四项当前运行、两项有据沿用；另五项实际定向变异全部被抓到。** 原首段4PASS/2FAIL及全部红例保持原样。本报告不代表C/S/T复核或③独立验收已通过。

## 输入、改动及验证边界

- 最终可执行输入469项 `qa-gates-repair-final-input-baseline.json`：**1601472312c27ee93ba7f910e9f13c6cf29426eca8700870b3c8ee630155f00c**。与第2段基线一致；所有最终命令前后exact。
- 生产35项 `mini-fields-gate-production-baseline.json`：**b6c7aa7a147f76577b5704b3c7352c11c0fc1220eb482ad6ef47ccae006e79cd**。相对原TEST15只mini将weight/list.wxss的min-width88rpx改44px；本QA未改生产。
- 正式10测试 `test15-gates-tests-baseline.json`：**d52836ab5097e6c8b0663a518512e066c4210c038d19f6e246055d8509a76d4e**；架构3文档 `arch-close-doc-baseline.json`：**31667f86d5aa219ae99b6463ac05d394c2e64306ed961787ad69380a39c02b2b**。架构v2.2、模型v2.1、任务书v1.1、IF09 v1；本QA均只读。
- QA实际改动仅 `tools/minicheck.js`十一项方法/配套opt-in夹具，及 `tools/mutation-check.js`五条from/to。工具2项manifest `qa-gates-repair-tools-baseline.json` aggregate **ef3536a86c47a150344ec4a629a81189af4a9e0c9c1ac3e0303d17fc3f54d4ff**；原字节两个 `qa-gates-repair-before-*.js.txt`，完整本段diff `qa-gates-repair-tools.patch`。既有改动保护，未stage/commit/push/reset/stash。
- root唯一维护handoff工具行数12307→12372，原件 `root-gates-minicheck-linecount.patch/json`；mutation-check行数不变。总检查数188不变，未改UX判据或业务规范。
- Node22.22.3 / npm10.9.8。运行是真实生产模块、页面handler/lifecycle、storage.load/commit/scan，外部wx IO为受控Node夹具；无浏览器/IDE/真机操作。原生环境保持既有SDK3.18.0、IDE9420上席释放状态，未cold原analytics=true库。
- selfcheck DoD77仍实际扫描整个项目符合扩展名且≤2MiB的文本（原排除目录不变）；活动记录不纳469稳定语义manifest，避免循环失效。无新扫描豁免。

## 六闸最终权威结果

时间均+08:00。每个当前执行的同名JSON记录命令、pid、起止、exit0、log SHA和输入前后exact。

| 顺序/命令 | 本次采用方式 / 实际结果 | 时间 | 原始证据 | 状态 |
|---|---|---|---|---|
| 1 npm test | **沿用**1045/1045，0fail/cancel/skip/todo；原输入B，之后与npm有关的JS/测试/配置未变 | 10:43:01.401–10:43:03.942 | qa-gates-01-npm-test-run2.log/json | PASS |
| 2 node tools/selfcheck.js | **本次执行**272/272 | 11:24:44.219–11:24:52.787 | qa-gates-repair-02-selfcheck-final1.log/json | PASS |
| 3 node tools/dod_coverage_check.js | **本次执行**无阻塞；默认非strict，保留6条info | 11:25:25.679–11:25:33.934 | qa-gates-repair-03-dod-final1.log/json | PASS |
| 4 node tools/minicheck.js | **本次执行**188/188，无MINICHECK_NO_SUBGATES等覆盖环境变量；A2实际嵌套运行node --test并通过 | 11:25:56.462–11:26:28.406 | qa-gates-repair-04-minicheck-final1.log/json | PASS |
| 5 node tools/mutation-precheck.js | **本次第2段执行后同输入沿用**661/661唯一可用，0失配/不唯一/目标缺失，无缓存读取 | 11:17:15.646–11:17:58.395 | qa-gates-repair-05-mutation-precheck-run1.log/json | PASS |
| 6 node tools/verify-optimize.js | **沿用**28/28；prototype/index.html、prototype/core.js、mini/utils/core.js及jsdom依赖未变 | 10:49:44.946–10:49:46.149 | qa-gates-06-optimize-run1.log/json | PASS |

npm本段不再单独启动一次：本段生产只改weight/list.wxss冗余min-width，正式tests未读此文件、也不import被改tools，原1045完整TAP可采信；最终minicheck的嵌套单测只输出该守卫PASS，没有另保存新的1045条TAP，不能把旧完整TAP标为新时间运行。optimize纯Node/JSDOM，不代表浏览器视觉。依赖影响表见 `qa-gates-repair-impact.json`。

DoD六条info保持事实：save间接API1、toast未直接观察2、DoD33/34/47人工或真机登记3。未将这些变成已自动验完；既有DOM stub已捕获警告和故障注入日志亦保留，不由总绿推论真实平台链。

## 方法迁移、组合闭合与反控

完整唯一逐项闭合表见 **qa-gates-repair-checkpoint1.md TGR01–TGR11**：原要求出处→新方法→原断言保留→对应反控，避免在此复制可独立漂移的第二份。对应原红来自qa-gates-blockers.md及qa-gates-04-minicheck-run1.log（176/188）。

| 改动行为 / 关联要求 | 当前方法与结果 | 原始证据 / 边界 |
|---|---|---|
| coverage邻近结构 / DoD12/13/16 | 绑定实际scan suite的完成入口、首次scanFinals返回值、真实LS_KEY读取与去重/归档落盘断言；原其他7组不变，PASS | TGR01；coverage-suite/final/disk目标红 |
| i18n子对象别名 / 原作用域键完整性 | 绑定namespace和子路径、own-key逐段检查；保函数/方法作用域重置、无原型map，PASS | TGR02；错误ns/子对象/键均红，别名未豁免 |
| scanAll同步外形 / IF09 | 实际返回非Promise且两个数组立即可length/map，另等真实完成结果，PASS | TGR03；Promise/缺数组均红 |
| 准入/完成时点 / IF05、IF09、DoD36/47/51/62 | 保initializing/ioError零写/零报；成功新读后完成结果1→0；home_view ready前0、完成render后1，PASS | TGR04/05；早报、重复报、写前预览污染等控制 |
| 三分支空态、跨页ack/restore、终局、demo / F06AC06、DoD14–18/37/42/44 | 每状态真实reader；跨页同core/storage/app；真实提交及扫描后新读所有原计数/文案/折叠/物品保留结果，PASS | TGR06–09；对应静音、恢复、重复归档、空态、demo反控 |
| 阈值返回重算 / DoD9 | 实际15和7写盘后返回onShow，扫描完成再读卡片/胶囊/列表；包含回7后当前筛选为空，PASS | TGR10；只禁止第二次返回render时旧0,0,2被抓到 |
| unread_count / §12 | 完成上报恰1、number字段，PASS | TGR11；删字段红 |

队列观察使用真实commitInternal无变更栅栏和事件循环轮次等完回调派生扫描；没有同步commit替身或render(true)跳过扫描。两组跨页显式共用模块，断言core identity，真实读取外部库；opt-in共享不改其他旧调用者。IF09只改变可观察时点：旧“连续同步预览1→0”迁为“同步预览不污染内存，两个实际完成1→0并持久归档”，恰一次业务要求不变。

`qa-gates-repair-controls-summary.json`：**25个目标负控PASS**（即故意错误产物触发预期FAIL）、4个11/11正基线。范围是临时副本check派发选择，所选检查体及真实模块调用不改；未选检查不算PASS。每个JS错误产物先解析exit0，目标命令exit1且错误匹配。保留所有原日志和脚本版本。

方法自修历史不隐藏：run1 coverage-final反控曾漏检（后续重复扫描仍满足入口存在），补首次调用及length=1检查后run3反控与188项全量再次绿；run2多行错误解析只读首行造成报告误判，实际i18n守卫已红，修报告器后重验；empty-muted不唯一/ack括号错误为注入锚未命中，均未当已执行，修具体锚后补跑。以上属测试方法/控制脚本，不新增生产失败次数。原工具run1=186/188因行数派生红，root同步后run2=188绿；coverage自修后run3=188绿；最终工具五锚加入后的final1=188绿。

## 五锚实际执行

`qa-gates-repair-checkpoint2.md`为完整第2段回链。官方命令 `MUTATION_ONLY=M191,M209,M212,M263,M280 MUTATION_PARALLEL=1 node tools/mutation-check.js`，11:18:28.745–11:21:40.834，exit0。日志实证只5/661、未变异基线先全绿、**5抓到/0漏网/0坏产物/0失配或不唯一**；未跑661全量。

`qa-gates-repair-five-export.json`来自当前runner真导出，五锚唯一且node--check均0，记录源/产物hash。M191包Promise；M209让analytics_toggle实际读取items并带item_count；M212在ready前早报；M263包含demo；M280移除完成回调render。仅from/to迁移，runner过滤/清理机制不改。

官方首红可能先落L1，因此额外用**同一导出产物**跑对应目标守卫，`qa-gates-repair-five-target-results.json`：正基线11/11、五项均精确目标红，不借语法/无关错误充数。M280的初次无render与独立“首次正常、返回不重算”反控共同覆盖渲染影响。export PIPE在Node22.22.3遇退出截断，改regular-file FD后完整661可解析，复用现有预检相同方法；边界已写checkpoint2，无新增框架。

## 源码规范问题及15BUG回链

**BUG-TEST15-GATE-01 / weight-002 / UX-A05 / TEST15-FIELDS-FIX-02：本次QA回归PASS。** 原修1有效源码失败1保留。独立exact单声明比较及四宽320/375/390/430计算见 `qa-gates-repair-css-equivalence.json`：旧min-width均小于固定88px，新44px亦小于88px，min-height44px/flex:none不变，触区/布局等效；最终正式UX-A01/05/06全PASS，规则未弱化。

QA本席实际查看原同态qa-fields-weight-list-scrolled.png；既有原生88×44测量、滚动500仍可点新增/取消返回原实例及scroll证据沿qa-fields-visual TF09采信。**本次新源码原生编译/新截图NOT-RUN**；单声明等效修正允许按影响复用，旧图不冒称新包截图。保留原型纵向位置差异及真机/多屏/读屏限制，独立testing尚未复核该适用性。

15项原BUG功能回归继续引用各自冻结记录；本段不重复原生链，也不抹除旧版本。weight-002追加上述规范修2结果。

| BUG / AC→TC | 当前QA结果 | 权威原件及影响说明 |
|---|---|---|
| todo-001 / F07错误表,A29→DATA-A01/02 | PASS（沿用） | qa-data-record；错误态同页新读，生产未变 |
| todo-002 / F07AC03/05,expiryF07AC04/12→DATA-A03 | PASS（沿用） | 同上；真实导出拒坏源，生产未变 |
| todo-003 / F01AC20/a2,IF06→DATA-A01/02/04 | PASS（沿用） | 同上；mutate拒写/失败恢复，生产未变 |
| expiry-003 / F06AC01/a3,IF09→DATA-B01–07 | PASS（沿用+本次门禁方法回归） | 同上；真实异步失败/无关写/cold原链，TGR03–10补工程方法 |
| expiry-001 / F07AC04/a3,IF01/05→DATA-C01–03 | PASS（沿用） | 同上；拒坏源/同id新读/12键，生产未变 |
| expiry-004 / F05AC04,AD010/013→DATA-C04 | PASS（沿用+隐私反控） | 同上；开关失败/重试原链，M209确实拒计数泄露 |
| ledger-001 / F02AC10,A21→TF06 | PASS（沿用） | qa-fields-record；总览原实例取消/保存返回，生产未变 |
| ledger-002 / F01AC09异常→TF03–05 | PASS（沿用） | 同上；无效日期/编辑取消/第二写cold，生产未变 |
| ledger-003 / F01AC09,A29→TF01/02 | PASS（沿用） | 同上；坏金额多消费者/新读，生产未变 |
| weight-005 / F01AC14,A29→TF07/08/12 | PASS（沿用） | 同上；坏最新/旁条保存保全，生产未变 |
| weight-002 / F02AC22→TF09,UX-A01/05/06 | PASS（功能沿用+规范修2本次） | 同上及本报告BUG-GATE-01；仅等效min-width单位修正 |
| weight-003 / F02AC17→TF10 | PASS（沿用） | 同上；save hold/disabled/唯一提交，生产未变 |
| weight-004 / F02AC19→TF11/12 | PASS（沿用） | 同上；备注边界/失败保旁账，生产未变 |
| kit-001 / F04AC01,B1/B2,IF08,AD009→TI01–03 | PASS（沿用） | qa-images-record；36实际PNG/受控权限与冷清理，生产未变 |
| kit-002 / F03AC04,B7→TI04–06 | PASS（沿用） | 同上；真实JPEG/预览/错行/重试/alpha，生产未变 |

工程方法台账QM-GATE-03/04/05现在QA验证PASS；QM-GATE-01/02及DOC-GATE-01沿原有效结论。源码唯一新增问题BUG-GATE-01由mini修2回归PASS，最终关闭/修复轮次由root及裁定按原账决定，本席不重置CR/integration或代签审C。

## 完整性、未验证范围及释放

`qa-gates-repair-final-verification.json`核最终469、生产35、正式10、架构3、工具2均exact；原首段44证据hash全部未变；三项暂存改名的diff与本段输入及整轮initial-index.patch逐字exact；git diff --check=0。8次本段门禁进程均reaped且退出码已收齐，进程表无gate/test/worker仍运行；25负控/五目标反控进程均subprocess.run结束。官方mutation临时树已由原runner清理；其余本席隔离控制副本保留供testing复核，不清理他人栈。

证据索引 `qa-gates-repair-evidence-index.json`覆盖本段qa-gates-repair-*全部落盘材料（索引自身排除，旧原件以关联hash引用）；机械结果摘要 `qa-gates-repair-results-summary.json`。稳定输入、diff、原红、新绿、控制脚本/产物补丁和范围表均齐，无活动日志需继续写。原六闸记录未覆盖。

保留NOT-RUN/既有限制：完整661实际变异；新CSS编译与新原生截图；KIT-P02/P08真实选图/系统相册权限/最终文件名/后台隐私声明；KIT-P03/P06真机大图/多设备/SDK；WT-P01/02及ledger LP01/02/03真实录音/AI/HTTPS；WT-P03及expiry OF01/02真实永久介质/配额；整项目读屏/系统键盘焦点、AD016/017、Q-TR-001/S1沿原状态。无云/服务端/schema新变更N/A沿架构评估，不扩大已验范围。

本段未连接GUI/IDE，沿 `qa-images-checkpoint2-release.json` **2026-11-20 09:57:49.863 +08**有效恢复/释放：overview单页、原库K6+extra exact、hooks清除、pending0；没有新原生采样或外部副作用。IDE9420保留供后续使用。

**本次授权必需工程验证已满足，操作权/席位交回root。** 无待跑命令、未知在途事务或本席未完写入。下一步由独立testing审查本次方法及证据，再按实际C/S/T裁定推进；③仍沿既有状态，不由②工程绿改写。用户发起的独立验收入口和发布权限不在本席执行范围。
