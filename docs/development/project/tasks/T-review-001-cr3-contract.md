# T-review-001 · CR3 三项定向修正

周期 `DEV-review-20261117-01`，作者立得住。已按派发命令复核 528 项输入，聚合 SHA-256 `f582dec19b1ffabf14a2f9ec8077f3d3bb06e6154796d61a9a3fcd589a2d69ed`，`changed_files=[]`。沿用架构 v2.1、模型 v2.0 和 D-221。mini 实施，QA 在修后基线验证，C 复核 001、005，S 复核 010。[基线](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/project/tests/DEV-review-20261117-01/cr2-recheck-baseline.json) · [首轮判据](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/project/reviews/DEV-review-20261117-01/worklist-round-1.md)

**AD001 · 读回后恢复清空前各模块的权限（IF-project-03/05/06）。** 在 `storage.finishRestored` 中，以五键补偿验等、日志确认清除、最后一次真实读取确认主库与 prefs 原文一致作为回滚完成条件。对清前已知 `ledgerEntries=invalidCollection` 的库，读回 `state=ok` 并保留同一 `moduleErrors` 就可以返回 `failed`、解除全局维护。普通整库写继续受限，独立待办可写，用户仍可重新确认清空，坏集合原文、旧计数与同进程草稿保留。健康库恢复正常写权限。读盘 IO 未知或原文不等时继续 `recoveryRequired`，保留旧视图，由 `recoverPendingClear()` 显式只读重试。[正确性复核 R-C-010](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/project/reviews/DEV-review-20261117-01/recheck-1-correct.md) · [架构 §3.4、§3.6](../architecture.md) · [模型 §3](../data-model.md)

QA 分别用健康库、已知坏集合加合法待办库，在 prefs 删除失败后验证完整回滚。健康库做一次无关写并冷读。受限库核整库写拒绝且原文不变，写独立待办后冷读成功，再由用户重新确认清空。最后一次读故障与原文不等分别核维护仍阻断，故障持续时重试仍阻断，解除后回到原权限。

**AD005 · 待办提交后发布列表和计数（IF-project-06，todo F-03）。** `onToggle/onUndo/onUncomplete` 可立即标记目标“保存中”并防止同一动作重复受理。沿用 `todoStore.mutate`，出队按最新任务和目标 ID 执行。页面在 `persist` 成功后才用已提交任务更新行、分组、计数及重复任务的下一条，并按动作切页、定位或启动五秒撤销。失败保留已提交视图并允许重试。[正确性复核 R-C-005](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/project/reviews/DEV-review-20261117-01/recheck-1-correct.md) · [F-03 第 50、52 行](../../../requirements/todo/requirements/F-03-完成与撤销.md)

QA 对三种动作分别挂起真实页面操作的存储回调，在途切换分组，核行 ID、计数、重复子项与盘上一致。分别释放成功和失败，核成功后发布一次，失败可重试。保留完成成功起 4999/5000 ms 边界、撤销时一并收回重复子项、取消完成保留子项和恢复行定位的既有断言。

**AD010 · 全清按队列内持久同意决定统计（IF-project-03，expiry F-05）。** 设置确认只发起清空。`storage.clearAll` 关闭准入、等待先前已受理写全部结算，在准备日志时从同一份已读实的旧主库取授权与件数。仅在明确持久同意且件数可确定时保留本次可报件数于调用内，零件是有效计数。用户本次清空确认提交后一次性消费它，走原 `track` 门控。关闭、缺失、解析或读取失败一律抑制统计。取消、失败、结果未知、恢复重试和冷启均不补报。授权判定与件数不另行持久化。[安全复核 R-SEC-06](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/project/reviews/DEV-review-20261117-01/recheck-1-security.md) · [使用统计规则](../../../requirements/expiry/requirements/F-05-设置.md)

QA 仅在修后用合成数据和本地计数替身。挂起前一笔写，让关闭操作排队，再确认清空。放行后核关闭先成功持久化、清空随后成功、`data_clear` 为 0。正控用已持久同意，先前排队写改变合成件数，清空成功时恰 1 次且数量等于排空后的值。取消、清空失败及授权未知均为 0，只记录顺序和合成计数。旧版该时序的判断来自安全席静态复核，实际披露未证。
