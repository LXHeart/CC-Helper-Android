# PROJECT-GATES-02-S9a 稳定证据索引

执行/判读：QA 测得全，2026-11-17。仅 S9a 五项静态迁移；S9b 尚未执行。以下均相对本目录，文件前缀统一 `qa-gate-migration-s-`。

| 入口 | 内容 |
|---|---|
| [record.md](qa-gate-migration-s-record.md) | 期望来源、覆盖/方法判断、实际结果、限制、未验范围与释放 |
| [results.json](qa-gate-migration-s-results.json) | 五项完整名称、原序号、原/新日志行、关联控制 |
| [selection.json](qa-gate-migration-s-selection.json) / [selected.cjs](qa-gate-migration-s-selected.cjs) / [cases.json](qa-gate-migration-s-cases.json) | 有限选取与精确内存变更；实际可复现 runner |
| [original-five.stdout](qa-gate-migration-s-original-five.stdout) / [current-five.stdout](qa-gate-migration-s-current-five.stdout) | 原五项 FAIL、当前五项 PASS；各配同名 JSON（时点/exit）和 stderr |
| [controls-run1.json](qa-gate-migration-s-controls-run1.json) | 22 控制明细；逐 case 同名 stdout/stderr/JSON 全部保留 |
| [before-minicheck.js](qa-gate-migration-s-before-minicheck.js) / [output-minicheck.js](qa-gate-migration-s-output-minicheck.js) | 本段原/新工具稳定副本 |
| [incremental.patch](qa-gate-migration-s-incremental.patch) / [preservation.json](qa-gate-migration-s-preservation.json) | 仅 F18→S9a 145+/12-；5 检查变化，183 检查体逐字一致 |
| [input.json](qa-gate-migration-s-input.json) / [input-baseline.json](qa-gate-migration-s-input-baseline.json) | 事前执行输入与441扩展重建输入（明确派发演进/事后补列规范边界） |
| [output-baseline.json](qa-gate-migration-s-output-baseline.json) / [executable-baseline.json](qa-gate-migration-s-executable-baseline.json) | 441 输出 + 436 可执行文件；未纳入 root 活动文档 |
| [release.json](qa-gate-migration-s-release.json) | HEAD/index、写范围、无进程/GUI/服务副作用、剩余 S9b |
| [evidence-manifest.json](qa-gate-migration-s-evidence-manifest.json) | 本段 qa-gate-migration-s-* 稳定证据逐文件SHA256（排除清单自身） |

原项目红例仍在 `qa-project-minicheck-run1.stdout`、分类在 `qa-project-classification.md`。F18 源与结果不覆盖。中断机械保全见 `root-s9a-interruption.json` 及两个 root baseline；不作为独立方法批准。

## 有限控制结果

| Case ID | 原检查实际结果/exit | 专业判读 |
|---|---|---|
| `css-js-gap-valid` | PASS / 0；执行 1、排除 187 | 合法形态通过 |
| `css-wxss-gap-invalid` | FAIL / 1；执行 1、排除 187 | 预期坏代码被目标原检查拒绝 |
| `css-inline-gap-invalid` | FAIL / 1；执行 1、排除 187 | 预期坏代码被目标原检查拒绝 |
| `i18n-missing-leaf` | FAIL / 1；执行 1、排除 187 | 预期坏代码被目标原检查拒绝 |
| `i18n-wrong-namespace-leaf` | FAIL / 1；执行 1、排除 187 | 预期坏代码被目标原检查拒绝 |
| `i18n-wrong-subnamespace` | FAIL / 1；执行 1、排除 187 | 预期坏代码被目标原检查拒绝 |
| `fmt-missing-field-even-with-other-call` | FAIL / 1；执行 1、排除 187 | 预期坏代码被目标原检查拒绝 |
| `fmt-misspelled-field` | FAIL / 1；执行 1、排除 187 | 预期坏代码被目标原检查拒绝 |
| `fmt-dynamic-object` | FAIL / 1；执行 1、排除 187 | 预期坏代码被目标原检查拒绝 |
| `fmt-out-of-scope-object` | FAIL / 1；执行 1、排除 187 | 预期坏代码被目标原检查拒绝 |
| `ready-missing-catch` | FAIL / 1；执行 1、排除 187 | 预期坏代码被目标原检查拒绝 |
| `ready-scanner-omits-record` | FAIL / 1；执行 1、排除 187 | 预期坏代码被目标原检查拒绝 |
| `ready-extra-unhandled-chain` | FAIL / 1；执行 1、排除 187 | 预期坏代码被目标原检查拒绝 |
| `overview-known-R-only` | PASS / 0；执行 1、排除 187 | 合法形态通过 |
| `overview-known-choice-only` | PASS / 0；执行 1、排除 187 | 合法形态通过 |
| `overview-hints-removed` | FAIL / 1；执行 1、排除 187 | 预期坏代码被目标原检查拒绝 |
| `overview-unknown-runtime-hints` | FAIL / 1；执行 1、排除 187 | 预期坏代码被目标原检查拒绝 |
| `overview-wrong-namespace` | FAIL / 1；执行 1、排除 187 | 预期坏代码被目标原检查拒绝 |
| `overview-unpublished-alias` | FAIL / 1；执行 1、排除 187 | 预期坏代码被目标原检查拒绝 |
| `overview-choice-missing-leaf` | FAIL / 1；执行 1、排除 187 | 预期坏代码被目标原检查拒绝 |
| `overview-choice-runtime-leaf` | FAIL / 1；执行 1、排除 187 | 预期坏代码被目标原检查拒绝 |
| `impact-adjacent` | PASS / 0；执行 4、排除 184 | 邻接4项通过 |

复现任一 case：`node docs/development/project/tests/DEV-review-20261117-01/qa-gate-migration-s-selected.cjs <case-id>`。原五项 case 为 `original-five`，当前为 `current-five`。上述 expected FAIL 是有效负控，不是业务通过；未执行整门禁。
