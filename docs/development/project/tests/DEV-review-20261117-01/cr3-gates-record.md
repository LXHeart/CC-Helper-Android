# CR3-FIX 修后工程验证

主理人核对 2026-11-18 22:45:30 至 22:46:54（Asia/Shanghai）的串行运行原件。六项退出码均为 0。[443 个输入](cr3-gates-01/baseline.json)在执行后[逐文件核对一致](cr3-gates-01/verify-after.json)。

| 检查 | 命令及退出码 | 原始输出 |
|---|---|---|
| 单测 1002/1002，跳过 0 | [npm test](cr3-gates-01/01-npm.time) | [日志](cr3-gates-01/01-npm.log) |
| 自检 272/272 | [node tools/selfcheck.js](cr3-gates-01/02-self.time) | [日志](cr3-gates-01/02-self.log) |
| DoD 122 条，无阻塞 | [node tools/dod_coverage_check.js](cr3-gates-01/03-dod.time) | [日志](cr3-gates-01/03-dod.log) |
| 小程序守卫 188/188 | [node tools/minicheck.js](cr3-gates-01/04-mini.time) | [日志](cr3-gates-01/04-mini.log) |
| 变异锚点可定位 661/661 | [node tools/mutation-precheck.js](cr3-gates-01/05-pre.time) | [日志](cr3-gates-01/05-pre.log) |
| 专项 28/28 | [node tools/verify-optimize.js](cr3-gates-01/06-opt.time) | [日志](cr3-gates-01/06-opt.log) |

独立 QA 新增 10 个用例，已按登记表同步 README 和需求交接中的实测数字。本次仅运行锚点预检，全量 661 个变异未运行。
