# DEV-review-20261117-01 / TEST15 DATA-FIX-02 测试有效性增量技术复核

2026-11-20（Asia/Shanghai），疑得深 `/root/testing_test15`。D-223，N=2含root，本席未再委派。按 `T-review-001-test15-telemetry-recheck-dispatch.md` 复核已知 AD020/expiry-004 的修复与测试增量，**不是新的盲审**。本席独立判断：**AD020 的本次必需验证方法、断言及实际证据 PASS；expiry-004 原关闭保证、AD010/013 受影响验证 PASS；没有新增测试有效性阻塞或缺件。** 是否关闭 AD020 及15项限定开发修复，由评审官汇合原C/S/T和QA结论裁定。本报告不签③独立验收或原受阻项关闭。

E=`docs/development/project/tests/DEV-review-20261117-01/test15-20261120`；R=`docs/development/project/reviews/DEV-review-20261117-01`。除另注外，证据简名均在E。本席只新增本报告和同前缀核证文件，未改源码、正式测试、工具、契约、QA原件、③或他人文件。

## 1. 输入、独立核证与基线

读取派发、自己原 `test15-round-1-testing.md`、架构/mini回执及准确差异、原 `test15-ad020-correct-intake.md` 的必要已知条件、QA record/checkpoint1/current-gate-authority/current-verification及run2索引；直接核源 expiry PRD §12:1296–1321、1358–1396，TEST15契约v1.2 §5、architecture v2.3，data-model v2.1不变。没有读取本次C/S增量报告或与其他成员直连。

源规则要求49普通登记事件均有session/device/当前非demo物品件数；业务字段表不能取消公共字段；toggle开关为唯一件数例外，必须在items求值之前排除。故新测试的预期有确认规则依据，而非由修后实现或ALLOWED的字段列表倒推。原DATA-FIX-01遗漏公共字段的有效FAIL保留，本次FIX-02不重置失败历史或产生新额度。自己原报告“未发现新增阻塞”不能覆盖后来已证的AD020；此次仅以修后增量证据复核该已知问题。

| 冻结对象 | 文件数 | aggregate SHA256 |
|---|---:|---|
| 共同 `test15-telemetry-recheck-baseline.json` | 1255 | `4203f60e16eab1f7e77d07776570766fe8375a720f7a8249cf302067adc9cbf5` |
| 当前生产 `qa-telemetry-current-production-baseline.json` | 35 | `0f6f6a3c99b564a6c215d6a4214040ac06d6397cb818c9ed615aeeecdc299b06` |
| 当前专项正式测试 `qa-telemetry-current-tests-baseline.json` | 11 | `c5c884fc56879d16b85b296087f26849a033b3e06df789161893353fb0681332` |
| 当前工具 `qa-telemetry-current-tools-baseline.json` | 2 | `5a5744853591710264998d19352b136ca67f33a243573698978ba24305a23b34` |
| 当前契约 `qa-telemetry-current-contracts-baseline.json` | 3 | `2bb6bf972b73ca41bd4a8aa7ca7cf696b582ebe07b8e8e7e50b316f4d99c1ca3` |
| 工程稳定输入 `qa-telemetry-engineering-input-run3-baseline.json` | 470 | `6c46a42e074c90473cd888857ab38ae29632773e8fcfbb5253801d4f8bc339f3` |

共同manifest首验exit0、changed_files=[]；另用统一工具复验QA六份当前manifest均一致。本席独立原件解析保存于 `R/test15-recheck-2-testing-evidence-audit.json`：108份run2索引原件逐hash/size一致；13份运行元数据与原log哈希一致；测试/track/工具差异可由保存前字节精确重建；9条before红的实际错误逐条提取；当前两变异的导出/补丁/产物及旧三项复用条件逐项核对。核证没有重跑业务测试或门禁，不把只读解析称为QA执行。

磁盘包版本沿 `2026-11-19-evidence-closure-v1`，角色实际热加载版本unknown。本次适用review/testing/baseline/runtime与coding/visual/delivery规则。1255为完整性池，不声称逐份通读全项目。

## 2. AC / AD → TC → 方法与实际证据

QA执行环境Node22.22.3/npm10.9.8。页面、storage队列、读取资格、track均为生产模块，wx IO/reportEvent为本地受控边界；没有真实遥测外发。此方法符合v1.2及原C明确的最小要求，不新增远端凭据或49条GUI要求。

| 对象与原要求 | TC / 实际方法及可观察断言 | 证据 / 判定 |
|---|---|---|
| AD020，PRD§12公共字段；原settings反例 | TELEMETRY-T01三例。真实`onTapThreshold`→commit/save→track；wx get/getInfo/set/remove以setImmediate延迟。保存前事件0，排空后新读持久threshold15、items保持、UI15、恰1事件from/to7/15及公共件数1/0/0。随后真实关闭成功、toggle三字段、普通事件0 | 新正式文件:44–70；target-current三PASS；target-before对应三红均undefined≠1/0/0。**PASS** |
| 49普通事件公共字段不能由omit取消；保留字段不可覆盖 | TELEMETRY-T02。登记表只枚举名称；三夹具×两种omit选项×49名，当前294次到本地reportEvent，手写计数1/0/0、独立公共字段集合；恶意999/session/device/note不能改变公共值或加入字段。包括home_view和无业务参数voice_example_view | 新正式文件:73–93；当前执行到底且49名齐。旧版在首个公共字段遗漏处停止，未把294次全计为before执行。**PASS** |
| 业务白名单/枚举仍有效 | TELEMETRY-T03。非法filter_type丢弃、合法cat保留；note剔除；notify布尔转字符；home_view业务正常数与公共件数分别核查 | 新正式文件:95–109；当前PASS、旧在公共件数断言红。**PASS** |
| toggle开关在items求值前排除 | TELEMETRY-T04，两方向×四选项。抛错getter额外计数，8次均items访问0，事件仅device/enabled/session；不依赖omit，不只检查捕获异常后的返回值 | 新正式文件:111–131；before/current均PASS。**PASS** |
| expiry-004，F05-AC04/DoD51/57原关闭保证 | DATA-C04真实settings：mixed/null源，写hold和fail期间事件0、磁盘/UI仍true；重试成功唯一三字段、磁盘false、items保持；显式getter访问0；reportEvent抛错后开关UI继续完成，下一阈值保存及cold仍false | 增强`review-test15-data.test.js:123`；target和206影响回归均实际PASS。旧断言仅增getter计数，无删除。**PASS（本地平台边界）** |
| AD013原同意发布时序 | 同一ledger页，在开启写hold、fail、成功后分别onShow；普通0/0/1，成功事件另核item_count1、entry_count0，随后关闭三字段、普通0 | `review-cr1-session.test.js:127`。外部普通IO为原同步适配器，但关键开启写通过真实hold停留并分别释放fail/success，确实跨越持久边界；非串行成功桩冒充hold。target/current与impact PASS。**PASS** |
| AD010排空后清前持久授权及业务count | CR1四模式、CR3四模式。原取消/失败/无同意/unknown/恢复不补报均保留；关闭或新增先入队、清空等待受控写屏障，journal时新读已持久快照。业务count1或2/0保持；成功清后公共item_count独立为0 | 两旧文件精确增量仅增强payload断言及AD013夹具；current对应8例PASS。before committed/add items/zero三红缺公共count，其余原判据通过。**PASS** |

新测试共6个test（T01参数化3个，T02/T03/T04各1个）；增强3个旧文件中的10个相关test。独立预期为明确夹具1/0/0、固定字段集合和既有清空count，未调用被测计数函数生成expected。事件注册表的使用限于名称枚举，另断言50总名/49普通名；没有从“业务表是否列item_count”推导期望。

`qa-telemetry-before-isolation.json`的保留目录实际核对：当前小程序目录与隔离副本仅`utils/track.js`字节不同，58份正式测试一致；旧track与`mini-telemetry-before-track.js`一致，SHA `adae7e5d61b6bd48e869b5492d3f93a770de4a89c538ef2ef9171ea52c9bd796`。当前track SHA `f856adecaba8e1737f30e548e050decc2b09c7d9ff62734b5674b006837a0ae5`。实际before **7PASS/9FAIL**：CR1 committed、AD013、CR3 add-items/zero、T01三组、T02、T03九条均命中缺失item_count；不是缺模块、语法、handler返回值或未触及业务断言的早红。current **16/16**、12文件影响 **206/206**、完整npm **1051/1051** 原TAP均包含新增6和增强10，fail/cancel/skip/todo均0。

T01直接调用真实handler可证明此次共享payload修复与持久顺序，不等于原生tap。此次没有模板/路由/可见UI改动，settings既有入口绑定保持；原生关闭接线及原14BUG有限证据沿原报告适用范围采信。没有将本地collector当成微信后台接收验证。

## 3. 工程门槛及变异方法

| 门禁 | 当前采用证据及方法判断 | 状态 |
|---|---|---|
| npm test | `qa-telemetry-npm-full.tap/json`，13:23:27–30 +08，完整1051。之后262相关mini/package输入逐字与运行manifest一致；工具锚和文档数字改动不被npm测试读取 | **PASS，本次完整执行** |
| selfcheck | `qa-telemetry-02-selfcheck-run3.log/json`，13:33:33–42，272条实际✓、0✗，470输入 | **PASS，本次执行** |
| DoD | `qa-telemetry-03-dod-run1.log/json`，13:34:34–43，无阻塞，默认非strict；6条info原样保留 | **PASS于既定闸门口径** |
| minicheck | `qa-telemetry-04-minicheck-run1.log/json`，13:35:09–44，188条实际✓、0✗；runner移除绕过变量，实际包含node --test、selfcheck与DoD子闸 | **PASS，本次执行** |
| mutation-precheck | `qa-telemetry-05-mutation-precheck-run1.log/json`，13:36:23–37:10，661锚可用，失配/不唯一/缺文件0 | **PASS，仅预检** |
| optimize | `qa-gates-06-optimize-run1.log/json`，10:49:44–46，28条✓；6个直接输入/工具/package文件与历史manifest及当前逐字一致，实际verify-optimize读入范围已核 | **PASS，有据复用** |

时间均2026-11-20 +08，完整时间/命令/退出码绑定`qa-telemetry-current-gate-authority.json`。npm不沿旧1045凑当前结果；优化是Node/JSDOM方法，未重新执行，也未假称浏览器视觉或历史node_modules全字节快照。DoD日志保留原型todo/kit简化DOM初始化告警及6项info，均不作为真实页面/平台行为已验。

selfcheck run1/run2红保留：实际目录含新增测试后为260、测试文件58，根文档数字分段更正；全部导出含原M111故意坏密钥负控字符串导致DoD77扫描红，原导出251669字节按hash移至临时证据路径，scanner/豁免规则未改。本席核原红日志及原导出hash一致，没有把移出扫描范围解释为生产缺陷修复，也没有删除这些失败历史。

**M209同语义维护成立。** 精确工具diff只改M209的from/to，从旧许可条件移到`name !== "analytics_toggle"`，错误产物改为恒真：合法普通事件本来就计数，新增错误仍唯一是toggle也计算/带item_count。描述、所选目标守卫、runner/过滤逻辑未变。M263仍将非demo过滤改成全计入。

- 正式`MUTATION_ONLY=M209,M263 MUTATION_PARALLEL=1 node tools/mutation-check.js`实际2/661：未变异基线全绿，2捕获、0漏网/坏产物/失配/不唯一，13:37:53–39:29，exit0。该正式日志首红在L1，单凭它不足以证明目标守卫。
- QA另对**同一次导出的同一错误产物**执行目标守卫：正控2✓、M209红“toggle带item_count”、M263红“期望1实得3”，两产物parse均0。独立从当前源套用唯一from→to重算，与export及target记录的mutant SHA均一致。保留临时目录470输入中只有minicheck调度选择器被插入；独立逐字核其余文件及全部检查体不改，未选检查不计通过。原log哈希均一致。故目标区分力 **PASS**。
- M191/M212/M280沿用此前实际5子集中的三项：本席从完整661导出核三个定义与旧导出exact，alerts/home源和整个minicheck与旧实际manifest exact，旧目标红日志及hash一致。track本次只恢复普通字段，不改变扫描同步返回、home ready时点、完成render；相关当前206/1051/188正向结果已再次覆盖。因此三项旧actual及目标负控可复用，不改写为本次新跑。
- **完整661实际变异仍NOT-RUN。** 本次2实际加3有据复用也不等于661实际通过；没有重新启动全量变异或无关GUI。

## 4. 关闭条件、沿用与未验证项

| AD/对象 | 本维结论 | 范围及剩余条件 |
|---|---|---|
| AD020 / R-TEST15-S-001 | **PASS** | 原规则、实际settings反例、49普通名、保留字段/枚举、异步边界、负向/正向及当前工程证据闭合；本维无缺件或新增阻塞，交评审官汇合原维度 |
| expiry-004关联保证、AD010/013 | **PASS（原限定义务与本次影响）** | 保关闭getter0/三字段、hold/fail0、reportEvent抛错不阻UI及清前业务count/清后公共count；不是远端遥测或完整旧项目重新验收 |
| AD021 / R-TEST15-T-001 | **PASS于已批准的文字勘误条件** | root已机械核对且通知：仅修TF11/TF12旧红归因，TF11/TAP/5绿13红保持。本席沿自己原判据接受此收口路径；不是新增专业补测，未要求TF11重构或GUI重跑 |
| 原14BUG、GATE01，以及AD009/014/015/018/019 | **原有限PASS按无影响范围沿用** | 原生/视觉/持久化各自范围不扩大；新增工程采用本报告当前权威索引，不把旧1045当新1051 |
| AD016 | **BLOCKED** | 原组合cancel/fail/success后逐个返回ledger/add并完成生命周期后新读、成功清后旧实际撤销、原指定识别/迟到回填链仍未完成；已有部分PASS保留。本次无新增关闭条件 |
| AD017 | **BLOCKED** | 原“记体重”快捷控件可区分焦点仍未观测；同页/滚动/截图不能替代；本次不扩大要求 |

本次新增必需遗漏、无效方法或环境缺件：**无**；新增R-ID：**无**。完整661实际变异、真实wx.reportEvent传输/后台接收、新包IDE/真机编译均NOT-RUN，前两者与本次限定闭合边界分列。新增视觉截图N/A：唯一生产改动为track条件及注释，没有布局/组件变化；迁移/恢复演练N/A于本次增量：没有schema、持久键或迁移逻辑变动，既有清空/存储保证已有适用回归，未借N/A跳过。Q-TR-001/S1/OBS、原平台介质/权限/AI边界及③状态均保持。

## 5. 结束核验与释放

首末统一核验命令：

```sh
python3 /Users/LXH/.codex/skills/fused-mp-dev-team/scripts/baseline_manifest.py --root '/Users/LXH/claude/CC Helper' --verify docs/development/project/tests/DEV-review-20261117-01/test15-20261120/test15-telemetry-recheck-baseline.json
```

末验原件为 `R/test15-recheck-2-testing-baseline-end.json`：**exit0、ok=true、changed_files=[]**，aggregate仍为`4203f60e16eab1f7e77d07776570766fe8375a720f7a8249cf302067adc9cbf5`，与首验一致。本席未启动GUI/CLI/SDK、正式测试、变异、服务或后台进程；只有已结束的只读解析/短校验命令及自有报告写入。无业务写、未决弹窗或未知副作用，未操作IDE/9420或他人资源。完成后释放本席；root汇交评审官定向裁定AD020/expiry-004及AD021映射，不据本席结论改写AD016/017或③。
