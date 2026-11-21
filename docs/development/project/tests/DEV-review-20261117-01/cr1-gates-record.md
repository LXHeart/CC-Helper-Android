# CR1-FIX-01 修后工程检查

主理人串行执行，同轮六条命令退出码均为 0。442 个输入在运行前后逐项相同。QA 的离线业务判据和平台结果另见本周期报告。

| 检查 | 命令 | 结果 | 原件 |
|---|---|---|---|
| 全量单测 | `npm test` | 992/992，零跳过 | [输出](cr1-gates-02/01-npm.log) · [起止/退出码](cr1-gates-02/01-npm.time) |
| 工程自检 | `node tools/selfcheck.js` | 272/272 | [输出](cr1-gates-02/02-self.log) · [起止/退出码](cr1-gates-02/02-self.time) |
| DoD 对账 | `node tools/dod_coverage_check.js` | 122 条，无阻塞 | [输出](cr1-gates-02/03-dod.log) · [起止/退出码](cr1-gates-02/03-dod.time) |
| 小程序守卫 | `node tools/minicheck.js` | 188/188 | [输出](cr1-gates-02/04-mini.log) · [起止/退出码](cr1-gates-02/04-mini.time) |
| 变异锚预检 | `node tools/mutation-precheck.js` | 661/661 可定位 | [输出](cr1-gates-02/05-pre.log) · [起止/退出码](cr1-gates-02/05-pre.time) |
| 专项检查 | `node tools/verify-optimize.js` | 28/28 | [输出](cr1-gates-02/06-opt.log) · [起止/退出码](cr1-gates-02/06-opt.time) |

[执行清单](cr1-gates-02/baseline.json) · [核验结果](cr1-gates-02/verify-after.json)。修后首次实跑因两份文档仍登记旧测试数，自检、小程序守卫及 M338 预检报错。[最初输出](cr1-gates-01)及[项目同步器的实际修改](cr1-docnums.patch)已保留。更新 README 和需求交接中的 11 个实测值后通过。全量 661 项变异本轮未运行。
