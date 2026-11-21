# CR3 离线独立 QA（正式测试已冻结，可跑工程闸）

`fix_attempt_id=CR3-FIX`，2026-11-18，QA 测得全。四项生产输入与 [4134c3c2 基线](cr3-mini-baseline.json) 逐字核对。按[架构判据](../../tasks/T-review-001-cr3-contract.md)，在修后隔离 wx 存储、真实队列和页面逻辑下，三项 PASS。正式新增 [10 个用例](../../../../../miniprogram/tests/review-cr3-state.test.js)，保留 CR1 原例，独立运行 10 个新例、25 个既有例、20 个作者例，共 55/55，跳过 0。[逐例 TAP](cr3-qa-offline.tap)

| AD / TC | 修前依据与修后所见 |
|---|---|
| 001 / CR3-001 | [C 修前反例](../../reviews/DEV-review-20261117-01/recheck-1-correct.md)。受限主库在 prefs 删除失败后恢复五键原文，保持整库禁写但允许独立待办写入、冷读及再次确认全清。最终读 IO 或原文不等时两次保持维护，解除才恢复。健康库同分支、独立写及冷读见本次作者例和既有 CR1 例。 |
| 005 / CR3-005 | [C 修前跨分组反例](../../reviews/DEV-review-20261117-01/recheck-1-correct.md)。完成、撤销、取消完成分别挂起持久写，三种分组的行、重复子项、计数与磁盘一致，目标行独有保存中状态。各自失败后可重试，成功后冷读仅发布应有变化。4999/5000 ms 分界复用本次实际运行的 CR1 用例。 |
| 010 / CR3-010 | [S 修前静态判据](../../reviews/DEV-review-20261117-01/recheck-1-security.md)。仅对修后合成库使用本地报告计数。观察日志准备时的持久授权及件数，排队关闭为 0 次，排队增加件数为 1 次、count=2，授权同意且零件为 1 次、count=0，未知授权为 0 次。恢复不额外上报。稳定取消、失败和恢复等用例见同批 TAP。 |

`storage.js` 对应 001/010，settings 页面对应 010，todo 的页面与模板对应 005。待办真机或模拟器实际行内渲染另计。`node --test miniprogram/tests/review-cr{1-session,3-state}.test.js docs/development/project/tests/DEV-review-20261117-01/cr3-mini-check.cjs`。评审结论由 C/S 各自签署。
