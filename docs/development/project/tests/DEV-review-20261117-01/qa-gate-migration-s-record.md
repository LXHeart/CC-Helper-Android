# DEV-review-20261117-01 验证执行 PROJECT-GATES-02-S9a

日期/执行人：2026-11-17，QA「测得全」。阶段：既有静态守卫有限迁移与本段收尾。fix_attempt_id：PROJECT-GATES-02-S9，切片 S9a；与后续 S9b 同属原任务，初红、恢复和材料收尾不另计业务实现失败。独立 testing 审查尚未执行。

**本段五项原检查实际重跑 5 PASS；原版本五项 5 FAIL 保留。22 组控制全部匹配预期：3 个正控、18 个目标负控、1 组邻接影响面（4 检查 PASS）。仅完成 S9a；S9b 五项、整门禁与独立 UX 验证仍为 NOT-RUN。**

授权：`dispatch-qa-project-migration.md` 段 2，及主理人批准先五项 S9a、后五项 S9b 的消息。N=2，无再委派、无 GUI、无服务操作。写源码仅 `tools/minicheck.js`，其余为 `qa-gate-migration-s-*` 证据。未改生产、正式测试、数字文档、13 个变异锚、HEAD 或 index。

## 基线、环境和执行边界

- Node v22.22.3 / npm 10.9.8；macOS 本地 Node 静态扫描。无微信模拟器、真机、真实外部 IO 或业务交互运行。
- 输入 minicheck SHA256：`24887cf8781f51f887df1a4d4e573fabb867d576d8b7386909cabd0344e67201`；输出：`9c925f28044e5fac35916908f2c7f7681399f2051fc4f98937fcd377e06d9b8c`。
- 输入执行 436 文件沿 F18，聚合 `622eff1a53375dc18db5f2f1a650b28c55cea7c818854c07dbfeb4c1540b8cdb`，S9 开工前逐文件核实。输出 `qa-gate-migration-s-executable-baseline.json` 436 文件，聚合 `a3956a9cd43245a6c64fab0aab4bad24d987b97e5ec96ac9282890dc87c1077b`，只有 minicheck 变化。
- 生产 36 沿 `mini-ux-source-baseline.json`，聚合 `0abc14af62bdfb494562d37f642a04a7b6c86cde2c0e911e72940b25c85936b8`。所有生产文件也在上述 436 清单中，保持一致。
- 扩展输入/输出清单 441 文件包含架构、数据模型、UX 规格、派发和 expiry PRD。`input-baseline.json` 明示收尾重建方法：436 执行输入有事前冻结；四份既有规范重核时，派发文件已从 F18 的 `5e1384e3…` 演进为当前 `e87e7d63…`，其余三份一致；PRD 是收尾补列的已读期望来源，不能冒称事前已冻结。现行段 2 与本段收到的授权一致。
- 差异为 145 行增加 / 12 行删除，`qa-gate-migration-s-incremental.patch` 仅对 F18→S9a。五个完整检查名与次序保留，其他 183 个检查体逐字一致（含 F18 18 项）；见 `preservation.json`。本段没有重跑不受影响的 F18 或全量 npm。

## 原检查、预期迁移与覆盖

所有日志/JSON/runner 下列均以 `qa-gate-migration-s-` 为前缀。每项完整名称、原日志行与新日志行在 `results.json`，不通过截断“→”取得名称。

| AC/P-ID / TC-ID | 原预期 → 新识别方法；独立依据 | 原红 / 当前实际结果 | 正负控与范围 |
|---|---|---|---|
| expiry §14.4 / TC-S9A-01，初红 2 | 全源文本禁 `gap:` → 在 WXSS 与 WXML 内联 style 的 CSS 声明禁 `gap`，保留其余迁移行。PRD §14.4 约束 CSS，architecture v2.1 §3.7（CR013/014、IF08）明确允许 `stitchPlan({gap,width})`。 | `original-five` FAIL（合法 JS 参数误报）；`current-five` PASS。 | `css-js-gap-valid` PASS；`css-wxss-gap-invalid`、`css-inline-gap-invalid` 均由原迁移检查 FAIL，含 `gap :` 空格形式。 |
| expiry §11 国际化 / TC-S9A-02，初红 3 | 顶层 namespace+首段键 → 对明确 `L=this.data.L.collage` 按页面 `L:i18n.ns("kit")` 解析完整 `kit.collage` 路径；方法边界重置，非明确绑定沿用既有检查。字典统一管理要求未变。 | 原 FAIL（`L.imageInvalid`）；当前 PASS。 | 缺叶子、借用别的 namespace 已存在叶子、错误子 namespace 三个反例均由原覆盖检查 FAIL；未使用“任意叶子存在”豁免。 |
| expiry §11 / 拼接汇总 IF08 / TC-S9A-03，初红 4 | fmt 仅认第二参字面量 → 同方法明确对象别名可识别，且对应模板逐字段验证。原字典占位符拼写漂移检查保留。 | 原 FAIL（`{saved}`）；当前 PASS。 | `saved` 缺失（即使别处同模板传了 saved）、`failed` 拼错、任意动态对象、别的方法同名对象四个反例均由原 fmt 检查 FAIL。 |
| UX-A-29 / TC-S9A-04，初红 23 | 历史硬阈值 ≥35 → 从实际 JS 文件逐 token 枚举链位置，与 scanner 的文件数、链数、位置多重集对账。规格要求每条链有错误处理，无固定 35 的业务要求；原 ≥90 文件、分类总数和违规判据保留。 | 原 FAIL（32<35）；当前 PASS，116 文件 / 32 链。 | 原 add 页移除 catch、增加未处理链均定位到具体原文件行；scanner 漏一条记录由覆盖对账 FAIL。内嵌自检直接编译同一 scanner：catch/二参正例与无 catch 反例，注释和字符串不计数。app 源头行为另属 S9b。 |
| UX-A-21 / TC-S9A-05，初红 29 的 overview 子项 | 仅认 L 插值 → A21 可额外识别方法内 i18n namespace 经 setData 发布的直接别名，以及三条已知字典叶子的两层条件表达式。UX §6.1 要求同父容器内可见非颜色线索，未取消。 | 原 FAIL（overview 第14行）；当前 PASS。 | 分别仅保留 `R.clearRecoveryTitle`、仅保留 `maintenanceText` 均 PASS；全部移除、未知运行时表达式、错 namespace、未发布别名、条件分支缺键/任意运行时值共六个反例均由原 A21 FAIL。 |

改动文件与方法覆盖：上述五行覆盖五个变化检查体；`miniLiteralDataNamespace` / `miniLocalLNamespace` 的新增有限识别由 TC02/03 反例覆盖；ready 内存 fs probe 由 TC04 的正常链、错误链与漏记录覆盖；`uxA21KnownBindings` 及 `uxVisibleFragments` 可选参数由 TC05 覆盖。共享 `uxVisibleFragments` 原三参数调用保持；`impact-adjacent` 实际运行 i18n 作用域、WXML namespace、UX-A03、UX-A16 四项，均 PASS。

本段检查是静态口径迁移，适用性来自上述规格及授权，不替代原生业务结果。CSS 仅识别实际样式源/内联声明，未证明任意运行时拼接 style；i18n/fmt/overview 是针对明确绑定的有限识别，未实现任意 JavaScript 控制流、对象别名或重新赋值分析。ready 的独立枚举独立于 scanner 的链分类/计数，但复用其注释字符串剥离器，内嵌正负控只证明列出的语法形态，不能声称完整 JS 语法证明。这些边界未用来把未知文案判绿。

## 真实执行和证据有效性

命令：`node docs/development/project/tests/DEV-review-20261117-01/qa-gate-migration-s-selected.cjs <case-id>`。`cases.json` 列出全部 24 个 case：修前、修后、22 组控制。runner 在独立 Node 子进程中编译同一完整 minicheck 源，仅对内存副本按完整名称选择检查；正式门禁无 selector。每次验证执行数与排除数总和为 188，未选择项明确 excluded，不报整闸通过。

修前：2026-11-17 15:13:01.178817–15:13:01.722869 +08:00，5 FAIL，exit 1；修后：15:13:01.723047–15:13:02.455440 +08:00，5 PASS，exit 0。22 组控制：15:14:25.483825–15:14:29.369034 +08:00，逐组串行退出；时点与真实 exit 均有对应 `.json`，完整 `.stdout/.stderr` 保留。

反例只拦截该子进程的 `fs.readFileSync`，生产磁盘文件无改动。替换必须精确命中一次，否则 runner 抛错。18 个负控均有恰好一条目标原检查 FAIL、完整选择结束标记及 exit 1；stderr 全空；未将编译错误、找不到替换或进程异常当作“杀死”。3 个正控 exit 0，邻接影响面四项 exit 0。`controls-run1.json` 与逐 case JSON 逐项一致，专业收尾核对了原始失败原因与路径。

15:17 的服务 429 发生在结果落盘后。主理人的 `root-s9a-interruption.json` 仅机械保全，不作为 QA 方法批准。恢复后重新核实该冻结的 436 执行文件和 85 份证据零漂移；源码未再改，未重跑已完整检查，现补本记录和稳定清单。一次收尾 manifest 生成因派发文档相对 F18 已更新而中止，已按上述派发演进记录，未涉及源码或运行结果改写。

## 缺陷与剩余工作

本段五项为 `qa-project-classification.md` 已登记的测试识别问题，自修结果待独立 testing 复核；未发现新生产缺陷。BUG-review-017/018 的生产 UX 修改在本段输入中，A21 当前扫描通过不等于 QA 已完成独立原生/视觉验收，二者不由本段正式关闭。

S9b 五项仍 NOT-RUN、未迁移，旧红保持：quiet 失败告警与无 toast；识别密钥 DB/备份导出/埋点及真实清空；app reload 的真实读取/拒绝兜底；ledger 重试新读与零写；清空取消/失败保草稿及成功提交点失效。尚需数字同步、13 变异锚局部验证、独立 UX QA、最终六门槛串行运行和独立审查/裁决。本段不能宣称工程门槛或开发整体完成。

## 冻结与释放

入口 `qa-gate-migration-s-evidence-index.md`，源码 before/output 副本、增量 patch、逐项结果、输入/输出/执行清单及证据 manifest 齐。`release.json` 记录 HEAD/index 不变、无在途门禁、GUI 未使用、未启动/停止服务、未遗留业务写操作。源码已停写；本段交回主理人消费，S9b 依实际续派执行。
