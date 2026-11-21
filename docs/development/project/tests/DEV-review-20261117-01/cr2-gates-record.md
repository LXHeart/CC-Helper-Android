# CR-FIX-02 修后工程验证

主理人核对 2026-11-18 21:18:52 至 21:20:20（Asia/Shanghai）的串行运行原件。六项退出码均为 0。[442 个输入](cr2-gates-02/baseline.json)在执行后[逐文件核对一致](cr2-gates-02/verify-after.json)。

| 检查 | 命令及退出码 | 原始输出 |
|---|---|---|
| 单测 992/992，跳过 0 | [npm test](cr2-gates-02/01-npm.time) | [日志](cr2-gates-02/01-npm.log) |
| 自检 272/272 | [node tools/selfcheck.js](cr2-gates-02/02-self.time) | [日志](cr2-gates-02/02-self.log) |
| DoD 122 条，无阻塞 | [node tools/dod_coverage_check.js](cr2-gates-02/03-dod.time) | [日志](cr2-gates-02/03-dod.log) |
| 小程序守卫 188/188 | [node tools/minicheck.js](cr2-gates-02/04-mini.time) | [日志](cr2-gates-02/04-mini.log) |
| 变异锚点可定位 661/661 | [node tools/mutation-precheck.js](cr2-gates-02/05-pre.time) | [日志](cr2-gates-02/05-pre.log) |
| 专项 28/28 | [node tools/verify-optimize.js](cr2-gates-02/06-opt.time) | [日志](cr2-gates-02/06-opt.log) |

前轮守卫三项未过（CSS gap、色值、禁用态提示），已在本版修正。[首次守卫日志](cr2-gates-01/04-mini.log)

本次运行的是锚点预检。全量 661 个变异未运行。独立业务回归和最终裁定另见本周期评审记录。
