# DEV-review-20261117-01 / TEST15 AD020、AD021 验证记录

2026-11-20，② QA `/root/qa_test15_intake`；fix_attempt_id **TEST15-DATA-FIX-02**；D223，N=2含root，无再委派。依 `T-review-001-test15-telemetry-qa-dispatch.md`，第1检查点已由root消费，工程段及M209/M263实际子集获明确续行授权。

**本次授权QA验证PASS：修后目标16/16、影响回归206/206、新完整npm1051/1051；同方法旧track隔离复现7PASS/9FAIL，9红均命中普通事件缺公共item_count；六工程门禁五项本次执行、一项有据复用；两项实际变异全部抓到。AD021文字勘误完成。** 这不是C/S/T复核或③独立验收结论，AD020关闭由原维度复核及评审官裁定。

## 版本、范围和实际方法

输入来源为PRD expiry §12公共字段与toggle唯一例外、:1362排除demo规则，架构v2.3、任务契约v1.2、数据模型v2.1；具体阅读锚、逐TC组合闭合及数据明细只维护于 `qa-telemetry-checkpoint1.md`。Node22.22.3 / npm10.9.8，生产settings、storage、queue、track真实执行；外部wx IO受控异步，reportEvent为本地收集替身。没有真实遥测外发、账号/GUI/IDE/真机操作。

| 当前冻结对象 | 文件 / 项数 | aggregate SHA256 |
|---|---|---|
| 生产送验源 | qa-telemetry-current-production-baseline.json / 35 | 0f6f6a3c99b564a6c215d6a4214040ac06d6397cb818c9ed615aeeecdc299b06 |
| 专项正式测试 | qa-telemetry-current-tests-baseline.json / 11 | c5c884fc56879d16b85b296087f26849a033b3e06df789161893353fb0681332 |
| 工具 | qa-telemetry-current-tools-baseline.json / 2 | 5a5744853591710264998d19352b136ca67f33a243573698978ba24305a23b34 |
| 架构/模型/契约 | qa-telemetry-current-contracts-baseline.json / 3 | 2bb6bf972b73ca41bd4a8aa7ca7cf696b582ebe07b8e8e7e50b316f4d99c1ca3 |
| 稳定工程执行输入 | qa-telemetry-engineering-input-run3-baseline.json / 470 | 6c46a42e074c90473cd888857ab38ae29632773e8fcfbb5253801d4f8bc339f3 |
| 原1155集合加新测试 | qa-telemetry-engineering-full-run3-baseline.json / 1156 | fe2f9fc0297c280ef5e5382c341a9cf60c151e1e04c9d9ce2731dcdfaa98f75b |

原1155 manifest、阶段1 manifest均未覆盖。`qa-telemetry-current-input-delta.json`列相对mini送验1155的7个变动文件及1个新增测试：QA改3旧测试、增1测试、M209工具锚、AD021说明；root改README及requirements handoff数字。全部35生产文件未变，track SHA仍 **f856adecaba8e1737f30e548e050decc2b09c7d9ff62734b5674b006837a0ae5**。minicheck整个文件未改。

新增6个正式test，当前正式测试58文件；项目规模守卫的countMiniFiles包含测试，因此目录树口径为260。既有脏改动及三项暂存改名保留，未stage/commit/push/reset/stash/装依赖。

## 改动覆盖及原反例

| 改动/要求 | TC及方法 / 本次结果 | 原始证据及边界 |
|---|---|---|
| 普通事件公共item_count；真实阈值handler成功时点 | TELEMETRY-T01三夹具：1真+demo、demo-only、空库；异步写前0事件，成功新读from/to及公共1/0/0，3PASS | review-test15-telemetry.test.js；target-current / target-before；旧三例均undefined不等于手写1/0/0 |
| 49普通登记事件公共字段；业务白名单与枚举保留 | TELEMETRY-T02/T03：49×3×2共294调用，含home_view和无业务props事件；恶意公共字段不覆盖、非法业务值丢弃，PASS | 独立手写预期，注册表仅枚举事件名；旧在首个遗漏处停止，不把294调用全称旧版已跑 |
| toggle唯一例外，先于items求值 | TELEMETRY-T04 / DATA-C04：开关两方向×4 options，抛错getter访问次数0，唯一三字段；原hold/fail/成功/reportEvent抛错/UI/cold保证保留，PASS | 新T04及review-test15-data增强；精确增量qa-telemetry-tests.diff，原断言不删 |
| 原AD013同意门控及AD010清空语义 | 同一ledger普通事件0/0/1，件数1与entry_count0分列；清空后公共item_count0与清前业务count2/0分列，PASS | review-cr1-session / review-cr3-state；原取消、失败、unknown、禁用、恢复不补报保留 |
| M209从旧条件锚迁到新toggle唯一例外条件 | 只改from/to：`name !== analytics_toggle`改为恒真，令toggle实际读取并附带件数；唯一锚、JS解析0、正控2PASS、M209精确隐私红、M263精确示例计数红 | qa-telemetry-tools.diff / before-mutation-check.js / two-export.json / two-target-results.json；没有改guard或runner过滤逻辑 |
| AD021 TF11/TF12旧红归因 | 文本静态校正，原件保全，5PASS/13FAIL与原TAP不改 | qa-telemetry-ad021-erratum.md、ad021.diff、ad021-preservation.json；原TF11测试/GUI不改 |
| root数字派生维护 | 1051完整npm实际TAP；58测试/260目录文件由原守卫复核PASS | root-telemetry-doc-counts / source-counts / test-table-count diff/json；没有弱化规模断言 |

实际运行序列：目标16PASS（13:14:32.892–33.194 +08）→相同测试旧track隔离7PASS/9FAIL（13:14:55.069–55.351）→12文件影响回归206PASS（13:19:03.916–05.202）→本段工程。所有TAP失败/跳过/取消均按原件保存；当前绿TAP的fail/skip/cancel/todo均0。9个旧版红实际命中AD020公共件数遗漏，没有以返回值、编译或缺模块提前失败充数。隔离源及hash见 `qa-telemetry-before-isolation.json`，保留供独立复核。

AD021准确归因：TF11 before新建/编辑均在n=0时返回undefined不等于空串处停止，没有到51/60边界；原截断症状红来自③真实60字输入（qa-intake:35所指原件）。TF12的60字稿未进入预期写入0不等于1独立列示。原报告全文已存 `qa-telemetry-before-fields-migration.md`。旧索引如引用该报告旧hash，须按此勘误映射处理，不能宣称旧证据索引整体仍exact。

## 当前六闸权威表

机器可消费权威索引为 **qa-telemetry-current-gate-authority.json**。以下时间均2026-11-20 +08；JSON含实际命令、pid、开始结束、退出码、log SHA及输入。工程runner移除MUTATION/MINICHECK覆盖变量，只有实际两项变异设置限定子集及PARALLEL=1。

| 门禁 | 采用方式 / 结果 | 时间 | 原始证据 |
|---|---|---|---|
| npm test | 本次完整执行1051PASS，0fail/cancel/skip/todo | 13:23:27.996–13:23:30.524 | qa-telemetry-npm-full.tap/json |
| node tools/selfcheck.js | 本次run3，272PASS/0FAIL | 13:33:33.700–13:33:42.222 | qa-telemetry-02-selfcheck-run3.log/json |
| node tools/dod_coverage_check.js | 本次无阻塞，保留6条info，默认非strict | 13:34:34.601–13:34:43.664 | qa-telemetry-03-dod-run1.log/json |
| node tools/minicheck.js | 本次188PASS/0FAIL，原嵌套门禁完整启用 | 13:35:09.417–13:35:44.652 | qa-telemetry-04-minicheck-run1.log/json |
| node tools/mutation-precheck.js | 本次661可用，失配/不唯一/缺文件均0 | 13:36:23.264–13:37:10.770 | qa-telemetry-05-mutation-precheck-run1.log/json |
| node tools/verify-optimize.js | 有据沿用28PASS/0FAIL | 10:49:44.947–10:49:46.149 | qa-gates-06-optimize-run1.log/json；qa-telemetry-optimize-reuse.json |

npm跑后只变工具锚与文档数字；其全部262相关文件（mini全目录及package/lock）与运行输入逐字一致，`qa-telemetry-npm-input-equivalence.json`证明不需重复。optimize读取的prototype/index.html、prototype/core.js、mini/utils/core.js及工具/package/lock均与原运行exact，jsdom26.1.0未换依赖；旧manifest未快照整个node_modules，明确不宣称该目录有历史全字节证明。此项是Node/JSDOM验证，不冒称浏览器视觉。其余4项稳定470输入前后exact。

DoD六条info继续保留：间接save1、未直接观察toast2、DoD33/34/47人工或真机登记3。没有由总绿推论这些真实平台链已验。

## 两项实际变异与三项有据复用

正式命令 **MUTATION_ONLY=M209,M263 MUTATION_PARALLEL=1 node tools/mutation-check.js**，13:37:53.379–13:39:29.627 +08，`qa-telemetry-07-targeted-mutation-run1.log/json`。原runner先未变异基线全绿，然后**2/661实际执行，抓到2、漏网0、坏产物0、锚点失配/不唯一0**，exit0、输入前后exact。完整661实际变异NOT-RUN，预检不能替代实际。

正式runner显示首红落在L1。为证明目标区分力，已用同一导出的错误产物实际执行未改的目标守卫：`qa-telemetry-two-target-results.json`中正控2/2，M209触发toggle带item_count，M263期望1实得3；JS解析均0，目标负控exit1并命中指定断言。选择器仅限临时副本检查派发，所选检查体不改；未选检查不计PASS。

`qa-telemetry-three-reuse.json`证明M191/M212/M280的变异定义、源文件alerts.js/home/index.js及整个minicheck均与先前5实际输入逐字一致。此次track增加普通公共count不改变scanAll同步外形、home ready时点和完成回调render；新完整188正向门禁已再次通过。因此沿用 `qa-gates-repair-07-targeted-mutation-run1`及 `qa-gates-repair-five-target-results.json` 三项实际及对应目标红，不把它们标成本次新跑。M209/M263因track变化本次实际重验。原五项完整日志保留。

## 红项、方法归因与缺陷台账

| ID / 关联 | 现象与归属 | 处置及本次结果 | 计数口径 |
|---|---|---|---|
| expiry-004 / AD020 / TEST15-DATA-FIX-02 | DATA-FIX01已确认的普通事件公共件数遗漏；源变更由mini负责 | 原反例9红→当前16目标全绿，消费者206及完整1051全绿；QA PASS，原维度待复核 | 原有效实现失败1保留；不新增失败次数或重置预算 |
| AD021 | TF11旧自动红归因超出实际断言时点；报告文字问题 | 原文/原TAP保全，校正与逐项映射完成 | 不重构TF11或新增生产修复轮次 |
| QM-TELEMETRY-01 / DoD91/103 | QA最初把源码目录规模误报259，实际包含新测试为260；root首批同步另漏基线表58 | selfcheck run1/run2红原样留存；root分三次精确数字diff，run3全绿 | 报告派生红，非生产实现失败 |
| QM-TELEMETRY-02 / DoD77 | QA把全部661导出写入仓内JSON，其中M111既有故意假密钥负控to字符串触发扫描 | 定位仅M111；全导出原字节/hash移临时路径，选中M209/M263留E，原红保留；scanner、豁免规则和原负控未改，run3绿 | 证据安置错误，非真实凭据泄露、非生产失败 |

全导出读取首尝试直接json.loads遇官方前缀格式失败，未执行变异；随后按现有precheck相同前缀规则解析661条，原输出无重写。regular-file FD避免先前Node导出PIPE截断边界。`qa-telemetry-export-preservation.json`绑定旧项目路径、临时保全路径、字节/hash与红日志。当前所有命令退出码已收齐；没有隐藏失败或删除原红日志。

## 完整性、平台边界和释放

`qa-telemetry-current-verification.json`：统一baseline工具verify全部6份当前manifest通过；阶段1冻结22证据全部exact；暂存diff SHA **ac21981b4ae32af921415e1f5607a58e0f8560c6265b597591f0130b8fe7ed08**与原三改名一致，git diff --check=0。本段和阶段1合计11个命令runner记录均reaped；两目标正负控及parse采用subprocess.run结束。终态进程表无本席gate/test/worker，正式变异临时树已由原runner移除。原复现/目标控件副本及完整导出保留供复核，位置见各JSON，不清理他人栈。

最终稳定证据索引 **qa-telemetry-evidence-index-run2.json**覆盖本次qa-telemetry原件、root数字修改证据及被采用旧门禁原件；索引自身排除，外部原导出通过保全映射及hash引用。新增工程证据不塞入原1156可执行输入集合，避免循环hash；原送验1155不覆盖。没有活动日志待继续写。

本次P/平台范围为埋点数据最小化与同意门控，使用真实业务模块+外部IO替身验证，见T04/DATA-C04/AD013；真实微信reportEvent传输及设备后台未验证，不由本地collector PASS扩张。无UI/视觉变化，QA评估本段新增GUI用例N/A；此前图片/字段真实链继续沿各自冻结记录，不重复或升级其结论。无云/服务端/schema变化，迁移及部署不适用沿架构范围。

保留NOT-RUN/既有限制：完整661实际变异；新包IDE/真机编译和真实遥测；既有KIT-P02/P08、KIT-P03/P06、WT-P01/02、LP01/02/03、WT-P03/OF01/02真实外链/介质边界；AD016/017、Q-TR-001/S1与③原状态均不由本次工程绿改写。原生操作权仍沿 **qa-images-checkpoint2-release.json，2026-11-20 09:57:49.863 +08，IDE9420**，本席未重新接管、没有业务写或未知在途副作用，IDE保留。

**本次已授权必需QA验证满足，材料与操作权交回root；C/S/T定向复核及裁定待主理人按当前基线安排。** 不自称审C已认可，不代发③独立验收，不进行发布。独立验收入口仍按项目既定fused-mp-test-team由用户发起。
