# F18 分段冻结证据索引

cycle DEV-review-20261117-01；fix_attempt_id PROJECT-GATES-02-F18；QA测得全。

- 专业记录：qa-gate-migration-f-record.md。
- 原18完整名称/原失败行/前置映射：qa-gate-migration-f-mapping.json；逐18首轮+最终结果行：qa-gate-migration-f-results.json。
- 原188检查主体保留审计：qa-gate-migration-f-preservation.json（18完整业务主体逆向归一相同，113 assert调用点保留；170非目标主体字节一致）。
- 代码：qa-gate-migration-f-before-minicheck.js / run1-minicheck.js / output-minicheck.js；首轮incremental-run1.patch与最终incremental.patch。
- 完整整闸首轮：qa-gate-migration-f-minicheck-run1.json/.stdout/.stderr（188=176/12，18全部PASS，exit1）。
- 最终原18实际重跑：qa-gate-migration-f-selected-final.json/.stdout/.stderr（18PASS，170显式排除，exit0；不能代替整闸）；选择脚本selected.cjs只改内存副本。
- 异步辅助原红→修正：qa-gate-migration-f-runner-probe-red及-green各三件、runner-probe.cjs。空值reject原红保留，最终5探针2预期成功/3预期失败。
- 最终语法/差异检查：qa-gate-migration-f-syntax-final与diff-check-final各三件。
- 运行封装：qa-gate-migration-f-run.py；每条命令child真实exit、起止时间、代码hash独立留存。
- 输入440：qa-gate-migration-f-input-baseline.json；输出440：output-baseline.json。root持续活动记录排除，原输入不覆盖。
- 兼容既有执行436：qa-gate-migration-f-executable-baseline.json；仅minicheck变，生产36未变：baseline-verification.json。
- 自有进程已退/无GUI服务：qa-gate-migration-f-release.json。

原工程首轮qa-project-*及mini-ux-*冻结不覆写；本段最终F18 PASS，全工程仍有未处理FAIL。正式审C/UX独立验证/余下门禁迁移未由本段代办。

本索引与全部F18文件由qa-gate-migration-f-evidence-files.json / evidence-baseline.json冻结，manifest自身不自引用。
