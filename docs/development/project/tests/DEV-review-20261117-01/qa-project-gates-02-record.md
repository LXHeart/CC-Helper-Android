# DEV-review-20261117-01 · 最终六项工程门槛

`fix_attempt_id=PROJECT-GATES-02`；2026-11-18。主理人串行执行下列命令并冻结原件，QA 测得全核对命令、时间、退出码、实际断言和当前文件。**6 PASS / 0 FAIL / 0 BLOCKED**；无须更改数字或重跑。环境 macOS，Node 22.22.3、npm 10.9.8，HEAD `9000bd6402f5e5ab037e79ccf58f4644b5e257bd`，采用未提交工作区实际字节。

证据目录 `qa-project-gates-02/`：每项有同前缀 `.time`（命令、起止、exit）和 `.log`（合并输出）。下表时间为 2026-11-18 +08:00。

| TC / 门槛 | 原命令、时间 | QA判读与范围 | 原件 | 结果 |
|---|---|---|---|---|
| TC-G02-01 单测 | `npm test` 18:54:36–18:54:39 | 959/959；fail/cancelled/skipped/todo 均 0 | `01-npm` | PASS / exit 0 |
| TC-G02-02 自检 | `node tools/selfcheck.js` 18:54:39–18:54:47 | 272 成功标记、0 失败标记，DoD 运行时登记通过 | `02-self` | PASS / exit 0 |
| TC-G02-03 DoD 对账 | `node tools/dod_coverage_check.js` 18:54:47–18:54:55 | 122 条 DoD、267 断言块、运行时 272/272；无阻塞。33/34/47 登记为人工或真机，不算本段已验 | `03-dod` | PASS / exit 0 |
| TC-G02-04 小程序守卫 | `node tools/minicheck.js` 18:54:55–18:55:32 | 188 成功标记、0 失败；含修正的副本删除、UX-A-04/21 和文档计数 | `04-mini` | PASS / exit 0 |
| TC-G02-05 变异锚预检 | `node tools/mutation-precheck.js` 18:55:32–18:56:21 | 661/661 可用，失配/不唯一/缺文件均 0。13 项变体的真实失败另见 `qa-anchors-record.md` | `05-pre` | PASS / exit 0 |
| TC-G02-06 专项 | `node tools/verify-optimize.js` 18:56:21–18:56:22 | 28/28；包括其自身 VM 初始化与事件断言，不能充当真实浏览器 | `06-opt` | PASS / exit 0 |

**基线。** `paths.json`、`baseline.json` 与数字段 `qa-gate-migration-n-executable-baseline.json` 的 436 个路径逐项同序，只有本轮 `tools/minicheck.js`、`tools/mutation-check.js` 两文件 SHA 不同。执行后 `verify-after.json` 为 ok=true、changed_files=[]；QA 再按实际文件逐个校验 436 个 SHA，0 差异，聚合 `3ad611708c3130a5df3ee2e81e750fae473e6b5cf91747d3cd370376896f6c2b`。原生测试只写模拟器自有素材和 QA 证据，不改这 436 个文件。

**初红及修正回链。** 旧失败仍见 `qa-project-classification.md`、`qa-project-minicheck-run1.stdout`、`qa-project-precheck-run2.stdout`。18 个读盘前置对应 `qa-gate-migration-f-record.md`；静态误判、真正负控及错误/恢复路径见 `qa-gate-migration-s-record.md`、`qa-gate-migration-sb-record.md`；登记数字和实测口径见 `qa-gate-migration-n-record.md`；13 锚及 DoD63 假绿修正见 `qa-anchors-record.md`。BUG017/018 的当前原生证据另见 `qa-ux-record.md`。

**判读限制。** selfcheck 及其嵌套运行保留既有原型 VM 的 `querySelectorAll` / `bar.remove` 诊断；测试故障注入还会输出保存失败与读取坏 JSON。未把它们计作目标断言失败，也未把脚本 exit 0 解释为真实浏览器无异常。DoD 守卫仍给出 1 条 save 间接调用、2 条 toast 未直接观测的提示，均非该脚本的阻塞；不据此扩大体验覆盖。全量变异、正式平台和独立验收本段 NOT-RUN。本段必需工程门槛完成，无新增有效修复失败或在途命令；供原维度审查员/评审官复核。
