# DEV-review-20261117-01 工程门禁首轮

执行人 QA 测得全 `/root/qa_review_intake`；2026-11-17 Asia/Shanghai；阶段为全项目工程验证首轮，fix_attempt_id=`PROJECT-GATES-01`。**结论 FAIL：六门槛3 PASS / 3 FAIL；当前不能交为开发完成。** 本段完成原始运行与失败分类，按主理人要求停在检查点，不在本段迁移整个守卫体系。

环境：`/Users/LXH/claude/CC Helper`，Node v22.22.3，npm10.9.8。本段无GUI/服务启停，无生产源码、正式tests、tools、README或需求数字编辑；只写本目录 `qa-project-*` 证据和诊断脚本。无提交/push/reset/stash。

代码基线：生产35文件 `0298b237c81c3736d2af906bba84706c9cf52a520a99e8c018ddb2a5edbb114c`；执行代码/测试/工具436文件 `bb5eaf8dc2f347ef873c05ebe6c39137735b49838f36302b2813e0ca40279777`，收尾均逐文件一致。最初976文件 `qa-project-input-baseline.json` 聚合 `0cd0bebe9254bba1aa2e5f95cf3625565acb5bef56ae3b1ccf294f30dad0f71c`，它包含活动history，收尾有1文件追加，详见下文；不能声称976文件全程不变。

预期与选取依据：`dispatch-qa-project-gates.md`、T-review-001 §3、architecture v2.1、IF01/03 v2及IF05/07/08 v1、UX-A04/A21/A29。B-02原反例/168项及原生影响已冻结在qa-b-02-record.md，本次没有重复无变化组件或把工程全绿等同逐AC覆盖。

## 六门槛实际结果

所有时刻为2026-11-17 +08:00；完整命令/cwd/版本/PID/起止时间/真实退出码在同名json，未截断stdout/stderr分文件保存。下表采用的run明确排除无效precheck-run1。

| AC/P与TC | 命令 / run | 起止时间 | 实际结果与完整证据前缀 | 状态 / 限制 |
|---|---|---|---|---|
| T-review-001工程门槛 / TC-PG-01 | `npm test` / npm-run1 | 13:06:49–13:06:52 | exit0；959 tests /959 pass /0 fail /0 cancelled /0 skipped；qa-project-npm-run1 | PASS；Node测试，不代表原生/外部链路 |
| DoD91/103等 / TC-PG-02 | `node tools/selfcheck.js` / selfcheck-run1 | 13:07:03–13:07:12 | exit1；272项=269 PASS/3 FAIL；qa-project-selfcheck-run1 | FAIL；数字漂移2项、DoD103成功覆盖依赖1项 |
| DoD覆盖 / TC-PG-03 | `node tools/dod_coverage_check.js` / dod-run1 | 13:07:44–13:07:53 | exit0；122 DoD、267断言块、272运行时；无阻塞；qa-project-dod-run1 | PASS仅覆盖对账；内部明确selfcheck exit1/3红，R3/R8及DoD33/34/47人工项不能作已验 |
| 小程序守卫 / TC-PG-04 | `node tools/minicheck.js` / minicheck-run1 | 13:08:11–13:08:51 | exit1；188项=157 PASS/31 FAIL；qa-project-minicheck-run1 | FAIL；31项逐条见classification，不统称业务bug或无害误报 |
| 变异锚有效性 / TC-PG-05 | `node tools/mutation-precheck.js` / precheck-run2 | 13:09:17–13:10:07 | exit1；661总数/648可用/13失配/0不唯一/0缺文件；qa-project-precheck-run2 | FAIL；离线锚预检，不是变异杀死率 |
| 原型优化专项 / TC-PG-06 | `node tools/verify-optimize.js` / optimize-run1 | 13:13:09–13:13:11 | exit0；28/28；qa-project-optimize-run1 | PASS；VM专项，不是浏览器原生点击/视觉 |

**执行方法错误如实保留：** precheck-run1 在 minicheck-run1 退出确认前错误并发约17秒。仅终止较新的自有precheck子树，child exit=-15（wrapper shell241），原minicheck正常exit1；无文件输入变化。原件 `qa-project-precheck-run1.{json,stdout,stderr}` 和 `qa-project-precheck-run1-invalid.json` 保留。此run为方法无效，不计产品失败或有效门槛；在minicheck实际退出后重跑precheck-run2，确认退出后才执行optimize。不能宣称整个首轮从未并发。未执行全量 `mutation-check.js`；precheck内部清单导出/占位符subgate属于其原实现。

## 分类、改动覆盖与回链

| 范围 / TC | 方法、真实结果 | 证据 / 缺口 |
|---|---|---|
| 18项旧前置 / TC-PG-D01，IF05+读写闸 | Node生产模块+内存wx IO：仅setDB时50类事件0、终局0；真实load后50/50、终局1且重复0。diagnostic exit0。 | qa-project-prerequisite-probe.*；原minicheck每分支仍FAIL待迁移重跑，不能由探针代替回填/载荷/页面闭环 |
| 9项静态形状 / TC-PG-D02 | 逐条追调用/作用域；ready scanner116文件32链均有catch、0违规；假密钥读取/导出负向探针无泄漏。 | qa-project-classification.md / source-excerpts.txt / prerequisite-probe.stdout；尚无新守卫或新变异有效性结论 |
| 2项数字/依赖及selfcheck3红 / TC-PG-D03 | 已核docnums口径；独立Python枚举253工程文件/52 test.js；完整原TAP959。 | qa-project-independent-counts.json含清单；未执行sync_docnums，未改成绿 |
| UX-A04 / TC-PG-UX01 | 静态FAIL：成功结果图无名称，真实成功状态可由B-02现有证据定位。 | BUG017；本次未重跑GUI/读屏 |
| UX-A21 / TC-PG-UX02 | 静态FAIL：collage两组局部禁用线索缺失；overview有同容器明确文字/loading，解析器误报。 | BUG018与工具任务拆开；不能通过改正确overview UI消除误报 |
| 13变异锚 / TC-PG-05 | 实际离线预检FAIL，逐ID迁移意图已列。 | classification.md；下一段需锚有效+对应反例区分力，当前无全量变异PASS |

本段新增执行代码仅 `qa-project-prerequisite-probe.cjs`（诊断），正常/未就绪/重复三类断言真实执行；wrapper把退出码直接写metadata，后置读取不覆盖。未修改既有测试预期，未增加通过数掩盖原红。正式测试/工具迁移在下一段保留原→新→独立依据和负控，须审C独立复核，当前未获其认可。

## 缺陷与计数归属

| BUG-ID | 归属 / 责任 | 修复与回归 |
|---|---|---|
| BUG-review-017 | 生产结果图可访问名称 / mini；UX-A04 | 首次FAIL；修复基线未提供、回归NOT-RUN |
| BUG-review-018 | 生产拼图两组禁用局部线索 / mini；UX-A21 | 首次FAIL；修复基线未提供、回归NOT-RUN |

详见qa-project-bugs.md。两者不是BUG016导出裁切的同因；BUG016 B-01有效失败1历史保留，B-02原反例已PASS，不机械增加成B-02第二次同根失败。本段31/13是工程检查失败数量，不等于31/13个生产缺陷，也不等于修复轮次；结算交主理人。

## 输入漂移与冻结

`qa-project-final-verification.json` 保留首次收尾核验：生产35/执行436一致，完整976仅 `docs/requirements/history/conversations/2026-11-17-review-optimization.md` 漂移。主理人确认是其授权活动记录追加（本段13:11、13:20等进度/归因摘要），未改需求AC或原型。初始manifest不覆盖；`qa-project-history-drift.json`保存旧/新hash、大小、是否严格追加及差异，当前内容保存独立snapshot，结束976另存 `qa-project-end-input-baseline.json`。

按工具源码读取点核查，npm只跑test glob；DoD/optimize读指定PRD/源文件；selfcheck/minicheck/docnums读指定需求/注册表与源目录，precheck读锚点目标/指定计数字段。未发现上述活动history内容作为本轮判据读取点；这属于静态影响核对，并非OS级文件访问追踪。追加无需求/代码改变且检查结果均已完成，按主理人指示不为此重跑。后续正式盲审输入应排除持续活动记录，仅纳入需要的冻结规范。

冻结本段文件清单/逐文件SHA在 `qa-project-evidence-baseline.json`，含原始无效run和全部有效run。首次最小probe、source快照、失败marker、独立计数均在索引内。既有B-02证据保留原身份，不覆写。

## 退出与未验证

自有门禁根/子PID及旧终止子树均确认退出；无running metadata，无在途写、GUI操作权或新服务。`qa-project-release.json`为结束回执。生产原件、用户已有修改、共享服务保持；没有相册/网络/真实设备副作用。本段没有前台页面，沿用此前B-02释放现场。

当前必需门禁未满足：mini修BUG017/018；QA下一段有限迁移F夹具、静态规则及13锚、核准docnums，再按影响重验与必要统一门槛。只保留3个实际PASS，不宣称全项目完成。本段未启动③独立验收；真实系统授权/相册、真机内存时序、完整视觉等旧NOT-RUN边界继续保留。
