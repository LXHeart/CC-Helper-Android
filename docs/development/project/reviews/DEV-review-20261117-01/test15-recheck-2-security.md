# TEST15 DATA-FIX-02 安全技术复核

2026-11-20，安全合规审查员「守得牢」`/root/security_test15`；cycle-id `DEV-review-20261117-01`，fix_attempt_id `TEST15-DATA-FIX-02`。**AD020 / R-TEST15-S-001 来源安全复核PASS；关联expiry-004的关闭事件保护及原AD010/013影响复核PASS；新增安全阻塞0、新R-ID 0。** 本席提供原维度技术判断，AD020及expiry-004整体关闭仍由评审官结合C/T、作者及QA材料核定，不代签③独立验收。

## 1. 范围、基线与隔离

- 本次是已知问题修后定向技术复核，不是新盲审。沿用本席原发现上下文；按 `docs/development/project/tasks/T-review-001-test15-telemetry-recheck-dispatch.md`，读取本席原报告、mini修复回执/精确diff、架构解释及已明确允许的原C反例接入 `test15-ad020-correct-intake.md`。**未读本次C/T增量报告或其他审查结果**，未直连开发、未再委派。
- 用户授权D-223，N=2含root，本席为唯一活动子席。项目根 `/Users/LXH/claude/CC Helper`；包根 `/Users/LXH/.codex/skills/fused-mp-dev-team`；磁盘规范版本沿 `2026-11-19-evidence-closure-v1`，角色实际热加载版本unknown。沿用前轮已读review/testing/runtime/baseline等规则；权限只覆盖本报告及同前缀隔离证据，其他源码/测试/工具/需求/契约/QA/③均只读。
- `E` = `docs/development/project/tests/DEV-review-20261117-01/test15-20261120`，`R` = 本报告目录。共同清单/manifest为 `E/test15-telemetry-recheck-baseline.json`，1255项，aggregate **`4203f60e16eab1f7e77d07776570766fe8375a720f7a8249cf302067adc9cbf5`**。首末verify均PASS、`changed_files=[]`，末验原件 `R/test15-recheck-2-security-baseline-end.json`；1255为完整性池，不宣称全部通读。
- 当前architecture v2.3、TEST15契约v1.2，data-model v2.1未变。源PRD普通公共字段与toggle唯一例外仍是本席最初发现的独立依据：`docs/requirements/expiry/prd.md:1393`、`:1395`、`:1362`；契约§5澄清符合该原要求，没有把当前实现当需求或另加真实外发门槛。
- 本次唯一生产改动为 `E/mini-telemetry-track.diff`：`miniprogram/utils/track.js:82`注释及`:83`条件两行。track SHA256 **`f856adecaba8e1737f30e548e050decc2b09c7d9ff62734b5674b006837a0ae5`**；35生产aggregate **`0f6f6a3c99b564a6c215d6a4214040ac06d6397cb818c9ed615aeeecdc299b06`**。本席直接比较保存的before与当前字节，除指定两行外完全相同；读资格、同意门控、deviceId/事件登记、业务字段/枚举过滤、保留字段及reportEvent异常处理代码exact。结果在 `R/test15-recheck-2-security-input-check.json`。
- 当前正式11测试aggregate `c5c884fc56879d16b85b296087f26849a033b3e06df789161893353fb0681332`；2工具 `5a5744853591710264998d19352b136ca67f33a243573698978ba24305a23b34`；3契约 `2bb6bf972b73ca41bd4a8aa7ca7cf696b582ebe07b8e8e7e50b316f4d99c1ca3`。这些均来自当前QA manifest并受共同冻结校验，不沿用旧TEST15基线冒充本次版本。

统一核验命令（cwd为项目根）：

```sh
python3 /Users/LXH/.codex/skills/fused-mp-dev-team/scripts/baseline_manifest.py --root '/Users/LXH/claude/CC Helper' --verify docs/development/project/tests/DEV-review-20261117-01/test15-20261120/test15-telemetry-recheck-baseline.json
```

## 2. 原条件与逐项技术结论

| AD/BUG/条件 | 当前代码、实际证据与判断 | 状态 |
|---|---|---|
| AD020 / R-TEST15-S-001：原settings可达缺字段反例 | `track.js:83`改为按事件身份排除analytics_toggle。真实settings阈值handler→真实commit/save→本地reportEvent链在持久完成前0事件，完成后恰1条threshold_change，1真+demo、demo-only、空库独立预期分别1/0/0，from/to=7/15，库items保持，UI/新读阈值15。原S缺字段反例已消除。 | **PASS** |
| 同因49普通事件：公共字段完整且最小收集边界不扩大 | TELEMETRY-T02以登记表仅枚举49个名字，期望从手写夹具1/0/0及源PRD来；49×3×2选项实际294次共享入口调用均含合法公共字段。普通omit不能取消件数；恶意data的session/device/item_count和note被过滤，只有公共数值件数恢复，无体重/金额/标题/备注/原文/密钥新增外发字段。不是49条GUI或61调用点全执行。 | **PASS** |
| 业务props与公共字段分离 | `track.js:88`起字段过滤未变；TELEMETRY-T03非法业务枚举丢弃、合法cat保留、字符布尔、home_view业务字段和公共count分别成立。登记事件检查与原source字段过滤没有被两行修复绕过。 | **PASS** |
| expiry-004：toggle唯一例外，不能先算后删 | `name === analytics_toggle`时在items访问前跳过分支。T04开/关两方向×4 options（含无omit和false）实际getter访问0，对外恰session_id/device_id/enabled三字段；DATA-C04 mixed/null源关闭hold0、首写fail0、成功恰1三字段，原items保留，reportEvent抛错仍完成UI/持久更新、第二写/cold维持false。 | **PASS** |
| AD013 / R-SEC-05：持久同意前普通事件0 | `storage.save`的grantAnalytics成功发布和settings调用时点无源码变化；同一ledger页面开启held/失败/成功的普通事件分别0/0/1，再关闭后0。成功事件公共item_count=1、模块entry_count=0分列；不因修复公共字段改变原同意时序。 | **PASS，维持原关闭边界** |
| AD010 / R-SEC-06：清前持久同意、清前业务count、清后公共count | CR1 absentConsent/committed/cancel/failure四支及CR3 disable/add items/zero/unknown四支当前实际执行。排空后持久关闭或未知不报，合法清空成功一次；业务count保清前1/2/0，公共item_count清后0，取消/失败/恢复不补报。两个计数取值时点没有混为一谈。 | **PASS，维持原关闭边界** |
| 其他14BUG、AD011/012、GATE01及无关存储/图片 | 本次生产只改公共事件count条件。没有改导出、文件系统、页面模板、存储日志/迁移、输入/导航或其他业务处理；对受影响埋点使用上述共享层与206影响证据。其他旧结论仅按原版本及无影响范围沿用，不宣称本次重跑它们的全部原生链。 | **N/A（本次新增复核义务以外）** |

新增问题：**无**。没有新增安全R-ID或必需证据缺口。R-TEST15-S-001沿用原编号对应AD020，技术状态从原反例待修转为本次PASS；旧DATA-FIX-01有效源码失败1、原首裁和CR/ARCHITECT历史保留，本报告不重置轮次，也不把原失败改绿。

## 3. 本席实际运行与QA证据核对

本席于 **2026-11-20 13:54:58 +08**，Node **v22.22.3**，实际运行：

```sh
node --test --test-name-pattern='TELEMETRY-|DATA-C04 / expiry004|CR1 AD013 ordinary ledger onShow|CR3 AD010 counts from durable consent|CR1 AD010 pre-clear consent' miniprogram/tests/review-test15-telemetry.test.js miniprogram/tests/review-test15-data.test.js miniprogram/tests/review-cr1-session.test.js miniprogram/tests/review-cr3-state.test.js
```

结果 **16/16 PASS，exit0，fail/cancel/skip/todo均0**。包含6个新增正式test、1个DATA-C04、1个AD013及8个AD010分支。原输出 `R/test15-recheck-2-security-target.tap`，命令/时间/源码hash `R/test15-recheck-2-security-target.json`，stderr原件同前缀 `.stderr.log`。真实页面handler、storage队列及track执行，wx IO为异步受控替身、reportEvent为本地collector；没有GUI点击、真实网络或后台接收。

本席阅读新增测试及三旧文件完整增量，确认原hold/fail/成功、关闭无items、同意/清理负向断言保留；增强的件数期望为独立常量，不由被测字段表生成。共享入口的294次只证明共同track行为，未夸大为全部页面接线。正式测试方法的全量专业签认归T，本席只签上述安全判断所依赖断言。

QA证据采用 `E/qa-telemetry-record.md`、`qa-telemetry-current-gate-authority.json`、`qa-telemetry-current-verification.json` 与 `qa-telemetry-evidence-index-run2.json`。本席按索引逐件SHA256校验 **108/108 exact**，结果写入input-check；不是仅信root机械核验。并读取以下原始结果：

- `qa-telemetry-target-before.tap`：16例中7PASS/9FAIL，九个红均为普通公共item_count缺失，包含原settings三个样本、共享入口、props及AD010/013成功分支新件数断言；无编译/缺模块替代目标故障。原7绿与9红全部保留。本席未再运行旧track隔离副本。
- `qa-telemetry-target-current.tap`：16PASS；`qa-telemetry-impact.tap`：206PASS；`qa-telemetry-npm-full.tap`：1051PASS，当前三者fail/cancel/skip均0。后二者为QA当前执行原件采信，本席不将它们称本席重跑。
- 当前六工程结果为**5项本次执行+optimize 1项有据复用**，不是旧1045全量结果。完整661实际变异仍NOT-RUN；预检661可用不等于661实际通过。
- M209精确diff仅将新条件变为恒真以重现toggle带件数；其目标原始日志明确命中“analytics_toggle带了item_count”。M263目标日志命中“期望1，实得3”。已核 `qa-telemetry-two-target-results.json` 与两个目标原日志；当前实际M209/M263 2项抓到，M191/M212/M280 3项按定义/源码/守卫exact及无影响依据复用，不能称5项全新执行。没有重跑无必要全门禁或全mutation。
- QA工程run1/run2派生计数红及M111假密钥负控导出安置问题，仍保留原日志/保全映射；其存在不被当前绿态抹去。本次未读取或输出任何真实凭据，未修改扫描豁免。

## 4. 原报告AD016/017措辞机械勘误映射

本席原报告 `R/test15-round-1-security.md` §5（AD016/017行）把“受控相册与本地文件”“真实AI、系统相册/授权”等边界混入两项旧AD的剩余条件，表述不准确。**原报告原字节保留，本节为权威勘误映射；不修改原关闭标准，不新增补测要求，也不将两项关闭。**

| 原文/关联表述 | 正确归属与本次勘误 | 状态影响 |
|---|---|---|
| 原§5 AD016/017同格“本批只证明字段辅助返回/受控相册与本地文件部分；未取得旧项真实AI、系统相册/授权等剩余证据” | 系统相册/授权及本地文件属于KIT平台/文件生命周期边界，不是AD016/017新增关闭条件；“真实AI”不能作为两项统一剩余条件，更不能据该措辞强加整套真实服务重跑。 | 删除这条混合表述作为AD016/017判据的效力，保留其他平台风险自身未验状态。 |
| AD016应有边界 | 仍按原组合义务：cancel/fail/success逐一返回原ledger/add实例并新读、成功清后旧实际撤销、指定识别/迟到回填等完整要求；各断言原允许的方法和已有有效证据保留。 | **整体仍BLOCKED**，本次公共件数修复未补齐或重验这些剩余条件。 |
| AD017应有边界 | 仍是对应“记体重”快捷控件的**可区分焦点观测**，不涉及相册或普通AI链。 | **仍BLOCKED**，本次无GUI观测，不能关闭。 |
| 原§6“AD016/017不升级”与先前本席简要回传若被理解为两项依赖真实AI/系统相册 | 只保留“不改变旧状态/不扩大标准”的意思；具体要求以本节上述逐AD映射及原有效条件为准。 | 纯措辞归属更正，无新业务或测试门槛。 |

本次依派发只做该已指定勘误，不通扫其他维度报告或另开旧GUI任务。Q-TR-001、S1/OBS和既有平台边界也不因本次修复消失。

## 5. 验证限制与资源释放

- 本次证明本地payload、持久同意时序与受控异常分支；**真实微信reportEvent外发、后台收件、新包IDE/真机运行NOT-RUN**。无UI变化且明确禁GUI，本项不依赖这些前提，不新增其为闭环门槛。
- 恢复的是源PRD已要求的普通公共数字件数，不新增事件/端点/凭据/schema/存储键。普通损坏items的过滤/伪零策略未新定；不能从toggle坏源保障外推所有普通坏源事件的容错承诺。
- 原AD010/013 PASS仍限原本地API边界；历史实际外发未验证不由当前正负控反推。AD016/017按§4正确边界继续BLOCKED；真实相册/隐私后台声明等只在各自平台风险项保留。
- 所有本席命令均前台完成、退出值已收齐，无新后台进程、挂钩、业务存储写入或未知副作用；未占GUI/CLI/SDK，也未操作IDE/9420或他人任务。源码、正式测试、工具、契约、QA及原报告均未由本席修改。
- 末次共同manifest复验PASS、changed_files=[]后结束；仅交本报告与同前缀证据，停止写入并释放本席。后续由root集中交评审官核AD020/expiry004闭环，本席不常驻等待其他维度。
