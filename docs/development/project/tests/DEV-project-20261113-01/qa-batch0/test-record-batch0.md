# DEV-project-20261113-01 验证执行 qa-batch0（批0 独立复验）

日期/执行人：2026-11-14 / QA「测得全」（由主理人派发）　阶段：模块增量（批0 存储层与导出信封 · 独立复验）
代码基线：**git commit `917e43f`**（T-001 + T-002 已提交产物）；降级边界对照基线 **`1a00e72`**（v4 代码）
需求/契约/测试版本：data-model.md v1.1 §5；expiry F-07 2026-11-06-3；todo F-07 2026-11-06-3；开发测试 = 基线内随提交版本
环境：macOS darwin 27.0.0 arm64 · node v22.22.3 · **隔离副本** `/tmp/qa-batch0-917e43f`（git archive 917e43f 解包）与 `/tmp/qa-batch0-1a00e72`；项目工作区只读，未在其中运行任何测试
Mock/模拟器/真机/真实外部链路边界：**wx API 用 Node 桩模拟**（真机同构语义：getStorage fail=键不存在、setStorage 异步 success/fail 双回调、removeStorage 失败可注入；主键/待办键内容为 JSON 文本/对象，与真机写入形状一致）。能证明存储层逻辑行为；**不能证明真机平台行为**（配额、进程中断、微信开发者工具冷启动）。本批无 UI、无模拟器（任务约束：纯逻辑）。
选取范围及依据：data-model §5.4「QA 独立复跑 §5.3 全部用例 + 真实 v4 快照端到端读取」；主理人任务书 1~4 项。M1~M11 对应 data-model §5.3。
前置模块验证/视觉对照记录：开发自查证据 `docs/development/project/tests/DEV-project-20261113-01/green-M1-M8.txt`、`green-M9-M11.txt`、`green-npm-test-T002.txt`、`red-M1-M8-baseline.txt`、`red-M9-M11-baseline.txt`（本批引用其红绿顺序作为「先红后绿」依据，未复制其结论）。

## TC/AC 回链总表

| AC-ID/P-ID | TC-ID | 要求的方法/环境 | 实际方法/环境 | 命令或步骤、预期/实际 | 证据路径 | 结果 | 限制/解除条件 |
|---|---|---|---|---|---|---|---|
| data-model §5.3 M1~M8 | TC-project-112 | node --test 独立复跑（隔离副本） | 自动执行 · node v22.22.3 · /tmp/qa-batch0-917e43f | `node --test miniprogram/tests/schema-v5-migration.test.js miniprogram/tests/export-backup.test.js` → M1~M8 共 8 条（ok 10~17）全绿，与开发 8 用例一一对应 | qa-batch0/qa-rerun-M1-M11.txt | PASS | — |
| data-model §5.3 M9~M11 | TC-project-112 | 同上 | 自动执行 · 同上 | 同一命令 → M9(1)+M10(3)+M11(2)+辅助 3 条（ok 1~9）全绿：12 键信封/错误态退出/空态/清待办/失败分支/时间字段语义/同一构造函数 | qa-batch0/qa-rerun-M1-M11.txt | PASS | — |
| 全量门槛 585/585 | TC-project-113 | npm test 独立复跑 | 自动执行 · 同上 | `npm test` → `# tests 585 / pass 585 / fail 0`，exit=0 | qa-batch0/qa-rerun-full-npm-test.txt | PASS | — |
| expiry F-07-AC-01（DoD 27 · 迁移 bump+规则） | TC-project-101/102/103 | 存储层逻辑 + 真实 v4 快照读取 | 自动执行（QA 自写脚本，期望值手写） | 业务完备 v4 快照（15 键，items 4 条含 expired/invalid、categories 4、ledger 2、weights 2）经 load() → schemaVersion=5、无 defaultTool、恰 14 键、13 业务键逐一无损；零写盘；二次 load 幂等 | qa-batch0/qa-run-v4-e2e-run4.txt（脚本 qa-verify-v4-e2e.js） | PASS | 模拟器冷启动端到端（data-model §5.4 的微信开发者工具部分）本批不跑（任务约束），归后续批次，见 NOT-RUN 行 |
| expiry F-07-AC-02（DoD 22 · 导出与存储同构） | TC-project-106/107 | 导出产物与存储同构（存储侧） | 自动执行 · 同上 | load 后 exportBackup → 12 键 JSON 可解析；todo 信封 3 键与存储同构；items/weights/ledgerEntries 完整带出 | 同上 + qa-batch0/qa-run-export-contract.txt | PASS | 「剪贴板导出真机」归真机批次（DoD 21/22 真机验收场景）；项目无导入入口，同构为可验范围 |
| expiry F-07-AC-03（DoD 43 · analytics 必须导出） | TC-project-107 | analytics=false 进备份 | 自动执行 | 快照 analytics:false → 备份 JSON `analytics:false` 保留（脚本断言 12 键含 analytics 且值不变） | qa-batch0/qa-run-export-contract.txt | PASS | — |
| expiry F-07-AC-04（DoD 21 · 备份字段齐全含 ledger） | TC-project-106/107 | 备份含 ledgerEntries/weights/weightSettings | 自动执行 | 备份 JSON 含 ledgerEntries(2)/weights(2)/weightSettings 完整 | qa-run-v4-e2e-run4.txt / qa-run-export-contract.txt | PASS | 真机剪贴板动作 NOT-RUN（本批无 UI） |
| expiry F-07-AC-05（DoD 98 · 密钥不进导出） | TC-project-107 | 密钥真实存在时零泄漏 | 自动执行 | 桩内预置密钥值 → 备份 JSON 全文不含密钥字段名与密钥值，且 exportBackup 未读取密钥键（读键清单断言） | qa-batch0/qa-run-export-contract.txt | PASS | — |
| expiry F-07-AC-12（App 备份含 todo，不含 aiKey/deviceId/defaultTool） | TC-project-106/107 | 导出内容核对（存储侧） | 自动执行 | 12 键恰含 todo；JSON 无 defaultTool/aiKey；deviceId 不在信封 | 同上 | PASS | 设置页入口接线归 T-project-004 |
| expiry F-07-AC-13（清空取消/失败 → 数据保持） | TC-project-111 | 失败分支存储侧 | 自动执行 | 待办键删除失败注入 → ok:false、failures 含待办键、待办键仍在、主键已删（不谎报清空） | qa-batch0/qa-run-export-contract.txt | PASS | 「不显示已清空」UI 断言 NOT-RUN（无 UI，归 T-project-004/独立验收） |
| expiry F-07-AC-14（清空成功 → 全空 + 副本删除） | TC-project-110 | 存储侧 | 自动执行 | clearAll → 主库/prefs/损坏副本/密钥/待办键全删；内存重置恰 14 键（含 ledgerEntries、无 defaultTool）；deviceId 保留；ok:true | 同上 | PASS | 「旧回调不复活」「模块真实空态」UI 断言归后续批次 |
| todo F-07-AC-03（App 备份含 todo 键同构、不含密钥） | TC-project-107 | 导出内容核对 | 自动执行 | todo 恰 3 键 {version,tasks,updatedAt}、tasks 与存储逐条深度相等、updatedAt 取存储原值；JSON 无密钥 | 同上 | PASS | — |
| todo F-07-AC-05（导出 JSON 与存储同构，无第二套字段名） | TC-project-107 + TC-112（独立导出时间字段用例） | 存储侧 exportTasksPayload | 自动执行 | 独立导出 updatedAt=数据更新时间、exportedAt=导出时刻（TC-112 ok 8）；todo/独立导出共用同一构造函数（ok 9）；tasks 字段与存储同构（TC-107） | qa-rerun-M1-M11.txt / qa-run-export-contract.txt | PASS | 导出执行页（pages/todo/export）入口归 T-todo-001；本批验的是构造函数与契约，不是页面 |
| todo F-07-AC-08（两类导出均不含密钥/默认工具/其他工具数据） | TC-project-107 + TC-112 | 导出内容核对 | 自动执行 | 备份与独立导出（同构造函数）均无密钥字段、无 defaultTool（代码基线已全量移除，D-187）、无其他工具数据 | 同上 | PASS | — |
| todo F-07-AC-13（App 备份含 todo；局部清空不混入全量清空） | TC-project-107/110/111 | 导出内容 + 清空范围 | 自动执行 | 备份含 todo；模块级「清空待办」（todoStore.clear）与 App 级 clearAll（含密钥）是两个函数两条路径；clearAll 范围=主库+prefs+副本+密钥+待办键 | 同上 | PASS | 设置页两动作的 UI 区分文案归 T-project-004/T-todo-001 |
| data-model §5.4 模拟器端到端（启动→数据在→保存→重启仍在） | TC-project-114 | 微信开发者工具真实 v4 快照 | — | 本批未执行（任务约束：不用微信模拟器） | — | NOT-RUN | 解除条件：T-project-003/004 页面可运行后由模拟器执行，或独立验收 |
| DoD 21/22 真机剪贴板导出、真机行为 | TC-project-115 | 真机 | — | 本批未执行（纯逻辑批） | — | NOT-RUN | 归真机/独立验收批次 |

## 改动覆盖

| 改动文件/行为（917e43f diff） | 对应TC/方法及选取依据 | 当前版本实际结果/原始证据 | 缺口或有据N/A |
|---|---|---|---|
| utils/storage.js：exportBackup 新增（12 键信封/错误态退出/todoState） | TC-107/108/109（黑盒直调隔离副本 utils）+ TC-112 复跑 | 5/5 绿 + M9/M10 绿；成功/损坏/版本不认/空态四态契约逐一命中 | 无 |
| utils/storage.js：clearAll 扩展清待办键 + 失败汇总 | TC-110/111 + TC-112（M11 复跑） | 待办键随全量清空删除；失败分支 failures 如实、ok=false | 无 |
| utils/storage.js：load 白名单收窄 14 键 + migrate v<5 段（T-001，随 bf2bd3a 进入本基线） | TC-101/102/103/105 + TC-112（M1~M8 复跑） | v4 快照 → v5 语义无损；迁移零写盘；幂等；降级边界安全 | 无 |
| utils/todo.js：exportTasksPayload（updatedAt 存储原值/exportedAt 导出时刻） | TC-107 + TC-112（ok 8/9） | 时间字段各归其位；组合备份与独立导出同一构造函数 | 无 |
| utils/todo-store.js：loadState envelope/isReadError 消费 | TC-108/109 | 错误态失败退出、空态正常导出 | 无 |
| tests/export-backup.test.js（M9~M11 测试自身，先红后绿） | TC-112 独立复跑；红例证据引用开发 red-M9-M11-baseline.txt | 17/17 绿复现 | 红例为本批引用（未在 1a00e72 上重演红）；红绿顺序依据 = 开发留档 + 本批绿态复现 |
| tests/todo.test.js（随 T-002 调整） | TC-113 全量复跑覆盖 | 全量 585/585 含该文件 | — |
| tools/mutation-check.js（M655 重锚） | — | 本批不跑 mutation（任务约束） | 有据 N/A：属第六闸静态区分力检查，开发已留档 gate-*-T002；不影响本批行为断言 |
| README/docs/WORKING-CONTEXT | — | 纯文档 | 有据 N/A（纯注释/文档） |

预期迁移：本批无预期翻转；M1/M3/M4/M8 在基线 1a00e72 的红例由开发 `red-M1-M8-baseline.txt`/`red-M9-M11-baseline.txt` 留档，本批独立复跑确认绿态（原预期→新预期 = data-model §5.3 表，D-187 已确认）。

## 缺陷台账

| BUG-ID | 现象/复现依据 | 源码/测试/契约/环境归属 | 责任人 | 关联R/AD-ID | 修复基线 | 回归结果/证据 | 当前状态 |
|---|---|---|---|---|---|---|---|
| 无 | 独立复验未发现源码缺陷。执行中的 3 次 FAIL 均为 QA 脚本自身问题（run1 缺 core.setDB 真实接线 app.js:50-52；run2/run3 fixture 用了需求示意形状 repeat:"none"/rawText:null/毫秒 createdAt，非生产落盘形状——normTask/TODO_REPEAT_NONE=""/toISOString 已核），更正后全绿，原输出保留 | 测试方法（QA 自修，需求依据：todo F-07「业务接口归一」与 data-model §2.2「生产实际字段名」） | QA 测得全 | — | — | run4 6/6 绿（qa-run-v4-e2e-run4.txt） | 关闭（方法更正留痕） |

## 当前结论

- PASS/FAIL/BLOCKED/NOT-RUN/N/A 数量：PASS 14、NOT-RUN 2（模拟器端到端、真机剪贴板——均有归属与解除条件）、N/A 2（mutation、纯文档）；FAIL 0、BLOCKED 0。N/A 与 NOT-RUN 不计通过数。
- 修复尝试与失败归属：无实现失败；3 次执行失败均为 QA 脚本方法问题（测试自修，原红例 qa-run-v4-e2e-output/run2/run3.txt 保留），不构成有效失败轮次。
- 本次必需验证是否满足：是（任务书 1~4 项全部完成且 PASS；data-model §5.4 的模拟器部分按任务约束留 NOT-RUN，已有归属）。
- 待复核旧证据：无（本批全部新执行；引用开发红例仅作先红后绿顺序依据）。
- 下一步：主理人可据此判定批0 独立复验通过；模拟器端到端与真机项随 T-project-003/004 或独立验收执行。

## 供下游引用的原始证据定位

- run-id / 执行人 / 开始结束时间（含时区）：qa-batch0 · QA 测得全 · 2026-11-14 02:53~03:05（GMT+8）
- 源码基线 / 实际运行构建 / 构建核查依据：源码 = git 917e43f（`git archive` 解包至 /tmp/qa-batch0-917e43f，与提交物逐文件同源）；实际运行 = 该副本的 miniprogram/utils/*.js（Node 直跑，无构建步骤）；降级对照 = git 1a00e72 解包（其 core.DEFAULTS.schemaVersion=4 已实测确认）
- 预期来源：data-model §5.1~§5.3（M1~M11、14 键闭集、幂等/零写盘/回退边界）；expiry F-07 v4→v5 迁移规则；todo F-07-AC-03/05/08/13 + TODO-IF-01 处置（ARCH-02/D-214 方案 a）。期望值全部为脚本内手写字面量，未调用被测函数生成 expected
- 原缺陷复现：不适用（无源码缺陷）
- 原始证据完整性：qa-rerun-M1-M11.txt（17 条 ok 明细全量）、qa-rerun-full-npm-test.txt（585 条全量，未截断）、qa-run-v4-e2e-*.txt（run1~run4 四次原始输出全保留）、qa-run-export-contract.txt、两个 QA 脚本源码；U+FFFD 自查全部为 0
- 真实交互时点：不适用（无 UI；wx API 为桩模拟，边界见文首）
- 冻结边界：/tmp 两个隔离副本为只读冻结输入；证据目录本批写入 9 个文件，此后不再改动
