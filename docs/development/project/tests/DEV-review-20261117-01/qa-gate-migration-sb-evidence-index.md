# PROJECT-GATES-02-S9b 稳定证据索引

执行/专业判读：QA测得全，2026-11-17。五项原检查最终PASS，28有效负控被目标检查拒绝，28项定向影响PASS。整门禁与独立验收未执行。下列链接相对本目录，统一前缀 `qa-gate-migration-sb-`。

| 入口 | 用途 |
|---|---|
| [record.md](qa-gate-migration-sb-record.md) | 需求/契约、预期迁移、改动覆盖、方法边界、自查过程与未验范围 |
| [results.json](qa-gate-migration-sb-results.json) | 五项完整原名、分类序号、原/新日志定位、最终影响 |
| [controls-final.json](qa-gate-migration-sb-controls-final.json) | 专业采信的28有效控制，逐项原始证据前缀/版本/实际失败/加载记录 |
| [selection.json](qa-gate-migration-sb-selection.json) / [cases.json](qa-gate-migration-sb-cases.json) / [selected.cjs](qa-gate-migration-sb-selected.cjs) | 当前有限复现；没有修改正式门禁选择逻辑 |
| [cases-run1.json](qa-gate-migration-sb-cases-run1.json) / [selected-run1.cjs](qa-gate-migration-sb-selected-run1.cjs) | 保留方法修正前控制定义与runner |
| [original-five.stdout](qa-gate-migration-sb-original-five.stdout) | S9a版本五项旧形状全部真实FAIL（附JSON真实exit/time和stderr） |
| [current-five.stdout](qa-gate-migration-sb-current-five.stdout) / [method-error.json](qa-gate-migration-sb-method-error.json) | 14非法夹具造成4绿1红原件；不是生产缺陷 |
| [method-error-02.json](qa-gate-migration-sb-method-error-02.json) / [clear-success-no-offstack.stdout](qa-gate-migration-sb-clear-success-no-offstack.stdout) | 栈外负控原存活PASS，保留实际变体加载证据 |
| [method-error-03.json](qa-gate-migration-sb-method-error-03.json) | 三控制提前失败的专业判读及同case修正 |
| [run2-current-five-verified.stdout](qa-gate-migration-sb-run2-current-five-verified.stdout) | 最终原五项5PASS/exit0/excluded183 |
| [run2-impact-f18-s9a-s9b.stdout](qa-gate-migration-sb-run2-impact-f18-s9a-s9b.stdout) | 最终F18+S9a+S9b共28PASS/exit0/excluded160 |
| [controls-run1.json](qa-gate-migration-sb-controls-run1.json) / [controls-run2.json](qa-gate-migration-sb-controls-run2.json) / [controls-run3.json](qa-gate-migration-sb-controls-run3.json) | 不覆盖历史机械结果，专业有效性以controls-final和record为准 |
| [before-minicheck.js](qa-gate-migration-sb-before-minicheck.js) / [run1-minicheck.js](qa-gate-migration-sb-run1-minicheck.js) / [controls-run1-minicheck.js](qa-gate-migration-sb-controls-run1-minicheck.js) / [output-minicheck.js](qa-gate-migration-sb-output-minicheck.js) | 输入、14误差版本、漏栈外场景版本、最终源码快照 |
| [incremental.patch](qa-gate-migration-sb-incremental.patch) / [run1-to-final.patch](qa-gate-migration-sb-run1-to-final.patch) / [preservation.json](qa-gate-migration-sb-preservation.json) | 263+/30-；5原检查变化，183完整检查体保留；run1→final仅第五检查8行 |
| [input.json](qa-gate-migration-sb-input.json) / [input-baseline.json](qa-gate-migration-sb-input-baseline.json) / [output-baseline.json](qa-gate-migration-sb-output-baseline.json) | 开工状态及441扩展版本清单 |
| [executable-baseline.json](qa-gate-migration-sb-executable-baseline.json) / [release.json](qa-gate-migration-sb-release.json) | 436可执行基线、HEAD/index和进程/GUI/副作用释放 |
| [evidence-manifest.json](qa-gate-migration-sb-evidence-manifest.json) | 本目录qa-gate-migration-sb-*稳定文件逐SHA256，排除manifest自身 |

原项目红例、F18/S9a证据不覆盖。root-s9b-interruption-*仅机械保全，不等于本席或独立审查结论。全体逐case的 `.json/.stdout/.stderr` 均保留。

## 最终控制采信

| case | 采用运行 | 实际exit/目标FAIL | 日志 |
|---|---|---|---|
| `quiet-warning-removed` | run1 | 1 / 1 | [qa-gate-migration-sb-quiet-warning-removed.stdout](qa-gate-migration-sb-quiet-warning-removed.stdout) |
| `quiet-warning-only-loud` | run1 | 1 / 1 | [qa-gate-migration-sb-quiet-warning-only-loud.stdout](qa-gate-migration-sb-quiet-warning-only-loud.stdout) |
| `quiet-toast-leak` | run1 | 1 / 1 | [qa-gate-migration-sb-quiet-toast-leak.stdout](qa-gate-migration-sb-quiet-toast-leak.stdout) |
| `quiet-error-detail-leak` | run1 | 1 / 1 | [qa-gate-migration-sb-quiet-error-detail-leak.stdout](qa-gate-migration-sb-quiet-error-detail-leak.stdout) |
| `quiet-production-call-removed` | run1 | 1 / 1 | [qa-gate-migration-sb-quiet-production-call-removed.stdout](qa-gate-migration-sb-quiet-production-call-removed.stdout) |
| `secret-load-extra-field` | run1 | 1 / 1 | [qa-gate-migration-sb-secret-load-extra-field.stdout](qa-gate-migration-sb-secret-load-extra-field.stdout) |
| `secret-core-export-leak` | run1 | 1 / 1 | [qa-gate-migration-sb-secret-core-export-leak.stdout](qa-gate-migration-sb-secret-core-export-leak.stdout) |
| `secret-backup-export-leak` | run3 | 1 / 1 | [qa-gate-migration-sb-run3-secret-backup-export-leak.stdout](qa-gate-migration-sb-run3-secret-backup-export-leak.stdout) |
| `secret-telemetry-leak` | run1 | 1 / 1 | [qa-gate-migration-sb-secret-telemetry-leak.stdout](qa-gate-migration-sb-secret-telemetry-leak.stdout) |
| `secret-clear-slot-omitted` | run1 | 1 / 1 | [qa-gate-migration-sb-secret-clear-slot-omitted.stdout](qa-gate-migration-sb-secret-clear-slot-omitted.stdout) |
| `secret-rollback-key-not-restored` | run1 | 1 / 1 | [qa-gate-migration-sb-secret-rollback-key-not-restored.stdout](qa-gate-migration-sb-secret-rollback-key-not-restored.stdout) |
| `app-no-real-load` | run1 | 1 / 1 | [qa-gate-migration-sb-app-no-real-load.stdout](qa-gate-migration-sb-app-no-real-load.stdout) |
| `app-reuses-completed-ready` | run1 | 1 / 1 | [qa-gate-migration-sb-app-reuses-completed-ready.stdout](qa-gate-migration-sb-app-reuses-completed-ready.stdout) |
| `app-does-not-coalesce` | run1 | 1 / 1 | [qa-gate-migration-sb-app-does-not-coalesce.stdout](qa-gate-migration-sb-app-does-not-coalesce.stdout) |
| `app-swallow-io-error-flag` | run1 | 1 / 1 | [qa-gate-migration-sb-app-swallow-io-error-flag.stdout](qa-gate-migration-sb-app-swallow-io-error-flag.stdout) |
| `app-catch-removed` | run3 | 1 / 1 | [qa-gate-migration-sb-run3-app-catch-removed.stdout](qa-gate-migration-sb-run3-app-catch-removed.stdout) |
| `app-catch-fakes-empty` | run1 | 1 / 1 | [qa-gate-migration-sb-app-catch-fakes-empty.stdout](qa-gate-migration-sb-app-catch-fakes-empty.stdout) |
| `ledger-no-new-read` | run1 | 1 / 1 | [qa-gate-migration-sb-ledger-no-new-read.stdout](qa-gate-migration-sb-ledger-no-new-read.stdout) |
| `ledger-retry-writes` | run1 | 1 / 1 | [qa-gate-migration-sb-ledger-retry-writes.stdout](qa-gate-migration-sb-ledger-retry-writes.stdout) |
| `ledger-error-shown-empty` | run1 | 1 / 1 | [qa-gate-migration-sb-ledger-error-shown-empty.stdout](qa-gate-migration-sb-ledger-error-shown-empty.stdout) |
| `ledger-broken-predicate-false` | run1 | 1 / 1 | [qa-gate-migration-sb-ledger-broken-predicate-false.stdout](qa-gate-migration-sb-ledger-broken-predicate-false.stdout) |
| `ledger-retry-catch-removed` | run3 | 1 / 1 | [qa-gate-migration-sb-run3-ledger-retry-catch-removed.stdout](qa-gate-migration-sb-run3-ledger-retry-catch-removed.stdout) |
| `clear-invalidates-before-confirm` | run2 | 1 / 1 | [qa-gate-migration-sb-run2-clear-invalidates-before-confirm.stdout](qa-gate-migration-sb-run2-clear-invalidates-before-confirm.stdout) |
| `clear-ignores-cancel` | run2 | 1 / 1 | [qa-gate-migration-sb-run2-clear-ignores-cancel.stdout](qa-gate-migration-sb-run2-clear-ignores-cancel.stdout) |
| `clear-invalidates-on-entry` | run2 | 1 / 1 | [qa-gate-migration-sb-run2-clear-invalidates-on-entry.stdout](qa-gate-migration-sb-run2-clear-invalidates-on-entry.stdout) |
| `clear-invalidates-before-commit` | run2 | 1 / 1 | [qa-gate-migration-sb-run2-clear-invalidates-before-commit.stdout](qa-gate-migration-sb-run2-clear-invalidates-before-commit.stdout) |
| `clear-success-no-invalidation` | run2 | 1 / 1 | [qa-gate-migration-sb-run2-clear-success-no-invalidation.stdout](qa-gate-migration-sb-run2-clear-success-no-invalidation.stdout) |
| `clear-success-no-offstack` | run2 | 1 / 1 | [qa-gate-migration-sb-run2-clear-success-no-offstack.stdout](qa-gate-migration-sb-run2-clear-success-no-offstack.stdout) |

28控制均是预期坏代码被检查拒绝，不应把FAIL列改成业务PASS。`quiet-warning-removed`是静态捕获，其余有实际变体模块加载。run3的app去catch同时记录已知secondary unhandled；目标原检查已独立FAIL。删除故障产生安全键名warn，stderr并非全空。

复现当前case：`node docs/development/project/tests/DEV-review-20261117-01/qa-gate-migration-sb-selected.cjs <case-id>`。原五项 `original-five`、当前五项 `current-five-verified`、影响组 `impact-f18-s9a-s9b`。当前runner使用最终源码/当前case定义；历史失败应对照保留源码及cases-run1，不把当前重跑当历史结果。
