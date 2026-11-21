# CR3-FIX 小程序开发回执

周期 `DEV-review-20261117-01`，任务 `T-review-001`。AD001、AD005、AD010 三项实现完成。作者定向自查 IS_PASS，交独立 QA 回归、正确性 C 复核 AD001/005、安全 S 复核 AD010。[架构任务书](../../tasks/T-review-001-cr3-contract.md) · [修前正确性证据](../../reviews/DEV-review-20261117-01/recheck-1-correct.md) · [修前安全证据](../../reviews/DEV-review-20261117-01/recheck-1-security.md)

修前对 CR2 冻结清单的 528 项执行 `baseline_manifest.py --verify`，结果 `changed_files=[]`，聚合 `f582dec19b1ffabf14a2f9ec8077f3d3bb06e6154796d61a9a3fcd589a2d69ed`。四个生产文件的修前聚合为 `6a97704870fe627ac2018d4ee94500acc5e0f3318d3f462bab813d7fa73b18b2`，修后为 `4134c3c24bda4f40f28187d1148164c63b270dd0e3e3ed4ebcab946b6ad1eb19`。修后清单已重新验等。[修前全清单](cr2-recheck-baseline.json) · [修后四文件大小及逐文件 SHA-256](cr3-mini-baseline.json)

| 变更路径 | 实际行为 |
| --- | --- |
| `miniprogram/utils/storage.js` | 补偿恢复后再次读取并核对主库、偏好原文。已知坏集合仍限制普通整库写，独立待办与再次确认清空恢复可用。用户主动清空时从排队写已结算的同一主库快照读取明确授权与件数，仅在此次成功结果中附上可报件数。 |
| `miniprogram/pages/settings/index.js` | 确认按钮启动清空，仅在本次成功结果附有整数件数时调用既有 `track` 门控，接受件数为 0 的情况。 |
| `miniprogram/pages/todo/index.js` | 完成、撤销、取消完成按目标 ID 防重，出队时核最新任务。写入成功后发布已提交行和计数，生成或移除实际的重复子项，按需切页定位，完成成功时启动五秒撤销。 |
| `miniprogram/pages/todo/index.wxml` | 在实际列表行显示“保存中”。等待写回时，用户仍可切换分组，查看已提交条目。 |

作者使用 Node v22.22.3，通过真实页面方法、存储队列及 `wx` 内存替身执行了以下检查。所有统计检查均针对修后代码，使用合成件数与本地计数替身。[作者断言](cr3-mini-check.cjs) · [20 项实际输出](cr3-mini-check.log)

| AD | 已观察结果 |
| --- | --- |
| AD001 | 健康库、已知记账坏集合分别经历 prefs 删除失败及完整回滚。五键原文、旧件数和同实例草稿均保留。健康库恢复无关写并冷读成功。受限库保持 `invalidCollection`、拒绝整库写且原文相等，独立待办写入并冷读成功，可重新确认清空。附加的最终读 IO 故障和原文不相等各在两类库执行，故障及持续重试均保持维护，解除后恢复各自权限。 |
| AD005 | 三种动作分别挂起真实外部写回，期间再次点同一目标被阻止。切换今天、以后、已完成时，行 ID、已完成计数及重复子项与盘一致。释放失败后可重试，释放成功后按动作更新，撤销一并收回生成子项，取消完成保留子项。既有套件还覆盖跨午夜定位、4999 ms 可撤和 5000 ms 到期。 |
| AD010 | 串行写入中排队关闭统计，再确认清空。在日志准备时已读到关闭值，清空成功，`data_clear` 调用 0 次。正控中排队写将合成件数从 1 改为 2，清空成功后仅 1 次，`count=2`。已持久同意且 0 件时仅 1 次，`count=0`。缺授权、非布尔授权、件数未知、解析失败、快照读取失败、取消、清空失败、结果未知后恢复，均 0 次。 |

从仓库根执行 `node --test docs/development/project/tests/DEV-review-20261117-01/cr3-mini-check.cjs` 得 20/20。执行 `node --test miniprogram/tests/{review-cr1-session,review-a1-pages,review-a2-protocol,clear-results,t-todo-001-pages,storage-queue}.test.js` 得 164/164。`npm test` 得 992/992，`node tools/minicheck.js` 通过。[定向套件](cr3-mini-node.log) · [全量测试](cr3-mini-npm.log) · [小程序守卫](cr3-mini-guard.log)

本轮按派发使用受控存储回调，未占用模拟器。新增行内提示的原生对照截图、真机介质故障及线上统计接收均未实测。任务新增字段只存在于直接清空调用成功后的内存结果，授权判断没有新增持久键、网络依赖或权限申请。无待裁决契约问题。
