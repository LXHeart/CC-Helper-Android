# TEST15 终核设计交接（2026-11-21）

职责：③测试设计席「虑得周」。本稿只更新 test-plan/test-cases/coverage 和本终核交接，不签 acceptance verdict，不改 results、state、BUG 或业务源码。终核依据 D-224 限定回归、D-222 本机可逆授权，以及四段最终 results、参数/成员原件、恢复与独立视觉索引。

## 当前范围与口径

- 唯一选中 TC：30；本轮未选：18；选中并集回原周期 48 个 TC。
- 参数包：89 个唯一包；TC024 额外公共字段检查 I-024-01/02/03 单列，不并入 TC/AC 主分母。
- 源分母：95 个编号 AC + 1 条真实 PRD 源条款 = 96 个源验收项；141 条断言，其中 139 适用、2 个工程 N/A。主行去向为 97 新测差额、7 条③历史候选、35 条未选保留、2 条工程 N/A。
- 版本/环境：需求 project/expiry/ledger/weight 2026-11-16-4，todo/kit 2026-11-06-3；原型 2026-11-06-4 修订1；architecture 2.3、data-model 2.1、TEST15 契约 1.2；262 目录完整快照、198 生产口径变化35；SDK 3.18.0、官方 CLI 0.3.11、automator 0.13.0。

## 最终执行事实

| 层级 | 当前事实 | 证据入口 |
|---|---|---|
| 参数包 | 74 PASS / 4 FAIL / 11 BLOCKED / 0 NOT-RUN | [round report](../rounds/regress-test15/report.md)、四段 results 与 fixtures parameter-summary/member-index |
| 分段 | 段1 20P/1F；段2 20P/6B/2F；段3 22P/5B/1F；段4 12P | [round report](../rounds/regress-test15/report.md) |
| 唯一 TC 聚合 | 16 PASS / 3 FAIL / 11 BLOCKED；FAIL=003、024、047 | [test-cases v1.9](../../../test-cases.md) 与本周期 report 参数映射 |
| 业务视觉 | 48 判据：43 PASS / 5 FAIL；另1条通道自检 FAIL，不入业务分母 | [visual indexes](../rounds/regress-test15/visual-judge-segment1-index.json) 及 segment2/3/4 indexes |
| I-024 | I-024-01/02/03 全部 PASS | segment2 results/final-summary |
| ②采信 | 0 条断言，批准0 | [history-candidate-audit](../inputs/regression-test15-20261120/history-candidate-audit.json) |
| ③历史候选 | H01–H07 共7条断言/4AC/3TC，全部未批准 | 同上；H03–H07 受共享存储文件变更影响待复核 |

参数 PASS 只表示该包的离散成员满足；不能抬升含 FAIL/BLOCKED 成员的整 TC、AC 或周期结论。视觉判据只证明对应可见事实，不替代持久化、原生系统、真实相册、真实识别或整 TC 门槛。

## FAIL、BLOCKED 与方法边界

1. **TC003 / todo004**：R15-003-T01 总览快捷保存后停留 overview，主动进入待办列表后才看到对象；R15-003-T02 列表/空态保存成员 PASS。保存落点 FAIL 保留，不能由列表补测抵销。
2. **TC024 / expiry004**：R15-024-T03 清理交错两个成员均缺唯一 analytics_toggle，普通事件0与数据保护仍有正证；原 BUG 已重开，DATA-FIX02 ③有效失败计1次。
3. **TC047 / expiry005**：R15-047-E08 notify 首次失败后实际开关回到关闭外观而 raw/data 仍为 true；R15-047-E09 notify、dnd、continuous 三消费者首失败后的原地一次 retry 均未完成原意图。该源条款当前不满足，不能用 analytics 的独立正控代替。
4. **TC013-T02**：同页 overlap 补证 PASS 仅覆盖同页队列。dual-a2（attempt2）记录 B-commits-while-A-pending assertion failed，且恢复校验异常；dual-a3（attempt3）在 B 入队前因 MCP socket hang up/APPID_ERROR 截图失败，finally 释放 A 并完成恢复校验 PASS；未执行 B 入队后的 A 失败、B 成功、cold 或 A retry。两次均未形成双页业务断言，TC013 仍 BLOCKED。不得把同页证据、旧周期通过或恢复 PASS当作双页 PASS。
5. **其他 BLOCKED**：原生确认、日期 picker、精确 4999/5000ms、控件焦点、真实相册/系统去设置、真实 AI/服务边界等继续按原用例保留；局部逻辑或受控 wx 回调不替代这些外部前提。

## 013-T02 后续最小路线（仅供主理人调度）

当前 root 已确认不连接模拟器、不操作共享 GUI；本席不启动补测。若后续重新授权并由唯一 GUI 持有人执行，只保留一个最小双页路线：

1. 记录当前列表 pageId/stack 与 A/B 对象，建立写前意图和精确恢复快照。
2. 从仍存活的列表打开 A 详情，命中 A 首写 hold；返回同一仍存活列表，不重新加载或重建页面。
3. 在该列表点击 B，确认 B 写入已入队；释放 A 故障一次。
4. 观察 A 失败、B 成功、pending=0，再做同对象新读/cold 与 A 一次真实 retry；逐断言记录 A hold → B enqueue → A fail → B success → cold → A retry。
5. 任一控件不可达、结果 unknown 或恢复校验失败即停止，不重放同一参数；保留 BLOCKED 与解除条件。

这条路线只针对双真实页面断言，不能扩成全量 todo 并发矩阵；同页补证仍作为补充证据单列。

## 必测、采信与剩余缺口

- 本轮③必测：30 个选中 TC 的全部必需参数包；P0/P1 与高风险均已纳入，未选18仍是周期义务。
- ②采信：0。H01–H07 只保留候选审核，未批准不计满足；H03–H07 的 shared storage 变更影响未解除。
- 必须交裁决官：003、024、047 的 FAIL；013-T02 及 012/014/015/018/019/021/026/028/031/048 的 BLOCKED；141 条断言逐行当前主去向与 4 项不满足源义务。
- 恢复残留：四段源码/缓存/GUI 控制恢复已核对；两枚 preview tmp 因 unlink 权限拒绝保留在证据目录，已说明责任与解除方式，不判业务 FAIL。后续若 root/IDE 用户或平台回收残留，应按路径重新读取确认。

## 产物版本与链接

- [test-plan.md v1.9](../../../test-plan.md)
- [test-cases.md v1.9](../../../test-cases.md)
- [coverage.md v1.9](../../../coverage.md)
- [TEST15 round report](../rounds/regress-test15/report.md)
- [TEST15 selection](regression-test15-selection.md)
- [segment2 results（含013-T02 dual-a2/a3追加）](../rounds/regress-test15/results-mini-segment2-20261120.md)
- [segment3 results（E09）](../rounds/regress-test15/results-mini-segment3-20261120.md)
- [visual segment3-01 index](../rounds/regress-test15/visual-judge-segment3-01-index.json)

## 调度与并发依赖

用户请求并发 N=10；当前宿主容量4（含主会话），实际最多3个子席同时活动。GUI/模拟器仍需单一持有人；本席不派发、不启动并行 GUI。若并发配置改变，主理人应在恢复入口更新 N、宿主容量、生效上限与活动席位，不以“10”覆盖真实容量。

设计席状态：完成。下一责任：主理人消费本交接并更新 state/BUG；裁决官基于本交接和逐行 coverage 形成独立 verdict。
