# DEV-review-20261117-01 / TEST15 六项工程门禁执行记录

run-id TEST15-GATES-20261120-01；2026-11-20，② QA /root/qa_test15_intake；D223/N=2含root，未再委派。派发 `docs/development/project/tasks/T-review-001-test15-gates-dispatch.md`，顺序依据 `T-review-001.md:50`。**当前工程门禁未通过：4 PASS、2 FAIL；minicheck和mutation-precheck待修复回归。** 所有本段进程已结束，原生/视觉历史有效证据按范围引用，③不通过及C/S/T未裁定状态不改。

## 运行输入、版本与范围

- 生产35项 `test15-production-baseline.json`：`24a3b80490a01103ed61b98918240e22bb82c205ac25c47cb9855952a82ca213`；原测试9项 `test15-tests-baseline.json`：`4b3bb2c5aba33907f85f5db5f618e7187e3b0f82f7232d3bc8f160802e9e165b`。本段未改这些项。
- 架构3文档 `arch-close-doc-baseline.json`：`31667f86d5aa219ae99b6463ac05d394c2e64306ed961787ad69380a39c02b2b`，architecture v2.2/data-model v2.1/TEST15契约v1.1。本段只读。
- 本段补迁移2个旧提醒用例后，完整本批10测试送审快照为 `test15-gates-tests-baseline.json`：`d52836ab5097e6c8b0663a518512e066c4210c038d19f6e246055d8509a76d4e`。root维护该manifest及 `test15-gates-tests-initial-to-current.patch`，不属于生产变更。
- 真正可执行稳定输入共469文件：小程序源码/测试、tools、prototype、包/配置模板、门禁直接读取的需求/规范及3份当前契约。清单 `qa-gates-input-files.json`，目录计数输入 `qa-gates-directory-inputs.json`。本机Node v22.22.3/npm10.9.8。
- 基线A（初跑）`qa-gates-input-baseline.json`=`f18e27fbfcf3150a524895e06314c8a671bc73e9581ffcb824e2701cf83b8609`；基线B（迁移提醒+root初次计数）`qa-gates-input-run2-baseline.json`=`2edeb5adb2844efe0378fc0e03e1a995432c716ee3ff48cf422c896ca509260d`；基线C（真实npm绿后handoff末行数字）`qa-gates-input-run3-baseline.json`=`78d838633393587f823440025d0d1e64786b3b6e1da2815b23b7d3f36bfabc35`。A→B仅README、requirements handoff和两提醒例文件；B→C仅handoff计数一句，npm实际源码/测试输入不变，故不重复npm。
- selfcheck DoD77会递归扫描项目全树符合扩展名且≤2MiB的文本，排除.git/node_modules/__pycache__/miniprogram_npm；本段按原门禁执行，无豁免。活动工作共识/证据/索引不纳稳定语义manifest，以免形成循环失效；该全树扫描边界已报root并获消费。历史QA脚本修正单独绑定hash/diff，私密实际配置不输出值。

## 六闸终态权威表（本段最终结果）

时间均Asia/Shanghai +08:00；日志与同名JSON含完整命令、PID、起止、退出码、SHA256及逐次输入验证，表中使用最后有效运行。没有用npm check，未执行完整mutation。

| 顺序/命令 | 本段最终起止 | 实际范围/结果 | 输入 | 原始日志 / 元数据 | 终态 |
|---|---|---|---|---|---|
| 1 `npm test` | 10:43:01.401–10:43:03.942 | 1045tests，1045PASS/0FAIL/0cancelled/0skipped/0todo，exit0 | B；后续C仅文档计数 | `qa-gates-01-npm-test-run2.log` / `.json` | PASS |
| 2 `node tools/selfcheck.js` | 10:44:46.087–10:44:54.854 | 272运行检查全部PASS，exit0；全树DoD77实际执行 | C | `qa-gates-02-selfcheck-run2.log` / `.json` | PASS |
| 3 `node tools/dod_coverage_check.js` | 10:45:20.096–10:45:28.925 | A断言客观检查/B映射/B2有效性/C强规范关联均无阻塞，exit0；保留6项信息提示 | C | `qa-gates-03-dod-run1.log` / `.json` | PASS（工具默认非strict口径） |
| 4 `node tools/minicheck.js` | 10:46:28.087–10:47:02.669 | 188检查，176PASS/12FAIL，exit1；无跳过/取消机制 | C | `qa-gates-04-minicheck-run1.log` / `.json` | FAIL |
| 5 `node tools/mutation-precheck.js` | 10:48:24.236–10:49:08.741 | 661锚，656可用/5失配/0不唯一/0目标缺失，exit1；未做变异杀死验证 | C | `qa-gates-05-mutation-precheck-run1.log` / `.json` | FAIL |
| 6 `node tools/verify-optimize.js` | 10:49:44.946–10:49:46.149 | 28检查全部PASS，exit0；Node/JSDOM专项，不代表浏览器真实点击/视觉 | C | `qa-gates-06-optimize-run1.log` / `.json` | PASS |

DoD六条信息提示：save间接API观察1条、toast未直接观察2条；DoD33/34/47登记人工/真机3条。本段不把这些信息改成已自动验证。selfcheck/预检日志还保留其极简DOM stub在todo/kit初始化的已捕获警告，以及故障注入预期日志；最终工具通过只代表其已执行断言范围，不是原型全模块运行/真实界面认可。

失败历史未覆盖：npm run1在10:38:11.408–10:38:14.000 exit1，1043PASS/2FAIL/0skip/cancel/todo；selfcheck run1在10:39:30.042–10:39:38.854 exit1，268PASS/4FAIL。原日志同名run1，基线A。两提醒方法迁移与synthetic脚本/文档计数处理后，按受影响项得到上述run2；未丢弃原红。规范初跑已授权先收集，再修提醒后重新按npm→规范→守卫→预检→专项顺序执行。

## 新问题、责任与失败计数

逐项完整清单、实际检查名/位置、独立依据、等价判据建议及5条锚失配在 `qa-gates-blockers.md`；机器摘录 `qa-gates-minicheck-run1-failures.json`。以下分类不把测试方法失效混计为源码失败。

| ID / 类型 | 现象与责任 | 证据/处置 | 当前结果 |
|---|---|---|---|
| BUG-TEST15-GATE-01 / 源码规范阻塞 | weight/list.wxss:45 `.list-add min-width:88rpx`；关联weight-002/F02-AC22、UX-A-05/R-0，mini负责 | minicheck UX-A-05真实红；已有width88px使此前模拟器尺寸通过，但不能取消禁rpx规则 | FAIL；保持TEST15-FIELDS-FIX-01已送验源码有效失败事实，root计次裁定；待mini修后回归 |
| QM-GATE-01 / 两提醒旧测试时点 | t-expiry-001-continuity.test.js两F06-AC06例未等IF09完成，QA负责 | root授权后实际reader→onShow→等待回调；7原断言不改；2目标绿，3隔离错误反控均红；npm1045绿 | PASS，待独立测试有效性复核 |
| QM-GATE-02 / 历史脚本合成键表达 | cr3-qa-ledger-draft.py合成标记触发全树DoD77；QA获权唯一维护 | 仅拆等价字符串构造，原hash/脱敏diff保留，语法/值等价通过；历史GUI未重跑，扫描不加豁免 | PASS（selfcheck复验） |
| DOC-GATE-01 / 规模数字漂移 | README/requirements handoff，root维护 | 源文件259/测试文件57/用例1045；“1045全绿”在实际绿后更新；root原件/diff/责任记录保留 | PASS（selfcheck/DoD复验） |
| QM-GATE-03 / 10项IF09旧门禁方法与结构 | minicheck旧4000字符邻近/直接return字面量及8项ready即读/同步预览/旧存储桩 | 源契约有明确新时点；详blockers 1、3–11；未修改tools，拟改法及反控待root后续授权 | FAIL（门禁未有效迁移） |
| QM-GATE-04 / i18n子路径别名解析 | `messages=i18n.ns("todo").toast`误当根命名空间；实际键存在toast下 | blockers第2项；禁止豁免messages，须保持作用域/子路径缺键反控 | FAIL（门禁方法） |
| QM-GATE-05 / 5个变异锚漂移 | M191/M209/M212/M263/M280旧源码锚不存在 | 预检5失配；禁止报告为杀死/漏网，未来迁移保原反例语义及可解析性 | FAIL（锚维护未执行） |

本段属于TEST15开发工程验证；BUG-TEST15-GATE-01是新增有效源码规范失败，原`qa-fields-record.md`当时功能/实测视觉PASS作为历史事实保留，但不足以签当前工程完成。其他失败按方法/文档归属，不与该源码问题合计成12次修复失败。没有新integration_attempt或CR重置，轮次由root按原账结算。

## 15BUG/AC→三段QA索引与真实边界

下列PASS均引用此前完成的功能回归，不表示本轮两失败工程闸已放行；本段仅契约文档合稿/测试方法及计数维护，不重复有效原生链。

| BUG | AC/关键TC | 权威QA记录与此前结果 | 方法/真实边界 |
|---|---|---|---|
| todo-001 | todoF07错误表/projectA29；DATA-A01/02 | `qa-data-record.md`，PASS | Node非法/兼容边界，IDE纯坏/混坏总览和列表错误、同页新读恢复 |
| todo-002 | F07-AC03/05、expiryF07-AC04/12；DATA-A03 | 同上，PASS | App/独立真实导出入口拒绝坏源，同页修源再导出；实际剪贴板受控 |
| todo-003 | F01-AC20/a2、IF06；DATA-A01/02/04 | 同上，PASS | 公共mutate拒写与raw保留；真实旧行拒写、合法失败重试/完成/cold |
| expiry-003 | F06-AC01/a3、IF09；DATA-B01–07 | 同上，PASS；本段另补两提醒旧方法迁移 | 实际扫描外部异步写fail→无关第二写→cold，回调/队列/迟到/维护Node影响；真机介质未验 |
| expiry-001 | F07-AC04/a3、IF01/05；DATA-C01–03 | 同上，PASS | 两坏字段同page拒绝→修同id新读成功，12键、零业务写、旁账exact |
| expiry-004 | F05-AC04/DoD57/AD010/013；DATA-C04 | 同上，PASS | 真开关fail→重试、允许事件载荷/本地throw恢复；不证明平台后台收到 |
| ledger-001 | F02-AC10/A21；TF06 | `qa-fields-record.md`，PASS | 总览原实例/scroll取消零写；实际新增保存回ledger，原生回退与实际持久 |
| ledger-002 | F01-AC09异常；TF03–05 | 同上，PASS | 无效日期可达/编辑取消/失败后第二写cold/同条修日保存，队列merge影响Node |
| ledger-003 | F01-AC09/A29；TF01/02 | 同上，PASS | 坏金额多消费者错误、同页retry真实新读恢复；原类型兼容与严格出口分开 |
| weight-005 | F01-AC14/A29；TF07/08/12 | 同上，PASS | 最新/上一条错误、同页新读130斤/-5斤，坏旁条保存失败保全 |
| weight-002 | F02-AC22；TF09 | 同上功能PASS；新增UX-A-05关联BUG-TEST15-GATE-01 FAIL | 非空24条scroll500→新增/单位取消/辅助回填/取消原list/保存定位已有原生证据；新增按钮源码单位待修 |
| weight-003 | F02-AC17；TF10 | 同上，PASS | 真实save hold、button disabled、第二tap唯一提交；失败保稿重试/cold |
| weight-004 | F02-AC19；TF11/12 | 同上，PASS | 0/50/51/60原生input/toast/截断与编辑清空；失败第二写保旁账 |
| kit-001 | F04-AC01/B1/B2、IF08/AD009；TI01–03 | `qa-images-record.md`，PASS | 连续四批真实path格号1–9、36实际PNG像素/尺寸；失败/权限受控、官方move/hold/冷清理 |
| kit-002 | F03-AC04/B7；TI04–06 | 同上，PASS | 真实目录/输入/tile操作、真实JPEG与预览/错行、失败改参重试/单点/alpha，实际读图 |

各段独立视觉记录为 `qa-data-visual.md`、`qa-fields-visual.md`、`qa-images-visual.md`；精确源码/测试/原日志及组合分支在原记录和相应evidence-index，工程绿不能替代这些方法边界。此前三段自动集合256、254、180分别为各自影响范围，彼此可能重合，不能与本次1045相加当唯一用例总数。

保留未验证：KIT-P02/P08真实选图/系统相册权限/最终文件名/后台隐私声明，KIT-P03/P06真机大图/多设备/SDK，WT-P01/02及ledger LP01/02/03真实录音/AI/HTTPS，WT-P03/expiry OF01/02真实永久介质/配额，整项目多屏/读屏/系统键盘焦点、AD016/017、Q-TR-001/S1沿原状态。无云/服务端/schema新变更N/A沿架构评估，不扩大已验范围。

## 本段改动、完整性和交接

QA仅改2个既有文件：正式提醒测试文件与历史QA合成标记脚本，精确归属见 `qa-gates-migration.md`。测试完整diff在 `qa-gates-tests-diff.patch`；历史脚本值不外露，以原hash/等值检查/脱敏diff绑定。2项QA变更manifest `qa-gates-changed-baseline.json`=`9bd265625f75da8f5cbba4740ab268e337616711204dfad86c81527931da6411`。root文档改动另见 `root-gates-counts.patch`、`root-gates-counts-record.json`与before目录。

`qa-gates-final-verification.json`：生产35、原测试9、送审10测试、架构3、稳定469共5份manifest当前均PASS；原暂存索引与本段/整轮initial-index字节相同，git diff --check=0。各命令8份运行元数据均process_reaped=true；进程表无本席gate/test/worker仍运行。没有源码/契约/tools变更，没有新增依赖/lockfile，没有暂存/commit/stash/reset。索引 `qa-gates-evidence-index.json` 提供本段材料hash及关联原件。

本段无GUI义务且未接IDE；恢复状态引用 `qa-images-checkpoint2-release.json` 的2026-11-20 09:57:49.863 +08有效回执：overview单页、原库K6+extra exact、hooks清除、pending0、工作目录/QA源为空。未冷启原analytics=true库，未新增相册/网络/业务副作用。系统临时目录仅预检锚值缓存及隔离反控副本，副本保留供独立复核，未清理他人栈。

**操作权/席位交回root。** 全部本席命令已结束，无待完成执行/未知进程；minicheck和mutation锚未修，必需工程验证尚未完成。root先派mini修真实rpx规范冲突，再按明确范围唤QA维护门禁与受影响回归；后续新基线追加运行事实，保留本记录首段失败，不提前称开发完成或独立③通过。
