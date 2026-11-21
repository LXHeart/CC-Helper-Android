# CR1 前置 QA · AD013 / AD009

2026-11-18，QA 测得全。`fix_attempt_id=CR1-intake`。已验证冻结输入 525 项，聚合 `9fc2300292b0a463db56c0b012f495c8193564a075de732120ea471d736e07ab`。Node 测试使用 `cr1-before-location.txt` 指向的副本。另核对 settings、ledger、storage、track 和共用测试夹具，五个输入与当前工作区逐字节相同。

| 判据 | 方法与实际结果 | 状态 |
|---|---|---|
| AD013 / expiry F-05 / DoD 36、57、60：授权仅在开启写入成功后生效 | 合成存储从持久关闭启动。设置页发起开启，主库写入返回失败时，实际 `track.analyticsOn()` 已为 true，外部存储仍为 false。失败回滚后，两者恢复为 false。最终一致性断言 `true !== false`，Node 退出 1。 | **FAIL，授权状态早于持久化** |
| AD013 / 普通事件对照 | 真实记账首页经过真实 track，外部 `wx.reportEvent` 用只计事件名的本地替身接收。持久关闭及失败回滚后，普通事件均为 0。成功持久化后依序出现 `analytics_toggle` 和 1 次 `ledger_home_view`，两次接收时的持久值均为 true。 | **PASS，稳态正负控** |
| AD013 / 在途实际发送 | 失败写入时只观测了授权状态，未在此期间从普通页面触发外发。实际调用次数未知，当前证据不能认定已泄出，也不能据此关闭 R-SEC-05。 | **NOT-RUN** |
| AD009 / F-02-AC-05 / 平台单文件实验 | SDK 3.18.0 的官方模拟器中，创建 53×37 的离屏 Canvas，导出一张 223 B PNG。目标路径事先确认不存在。官方 `FileSystemManager.saveFile` 成功返回所指定的 `USER_DATA_PATH` 路径，原 tmp 的 `accessSync` 明确返回 `no such file or directory`，新路径 `accessSync` 成功、`statSync` 为 223 B。`unlink` 成功后，新路径也明确不存在。 | **PASS，模拟器上移动与删除可行** |

AD013 的普通事件观察和授权断言分别保存在 `cr1-qa-intake-consent.log`、`cr1-qa-intake-consent-red.log`。早期观察的 exit 0 表示对照执行成功，增加授权断言后同一输入稳定返回 exit 1。复现命令为 `node docs/development/project/tests/DEV-review-20261117-01/cr1-qa-intake-consent.cjs`。研发可将统计授权维持在最近一次成功持久化的值，开启写入成功后才发布新授权。当前为修复前证据，未结算修复失败次数。

AD009 依据 `T-review-001-cr1-contract.md` 的“原 AC-05 的有界探针”。`cr1-qa-intake-ide.jsonl` 保存 6 次 CLI 的命令、时间、退出码、成功/失败回调与确切路径。`cr1-qa-intake-move.js` 是实际执行的探针。目标读取证据为可访问性和字节数，未逐字节比较图像。试验只使用这一件无人消费的合成产物。生产两批导出、相册回调期间的文件寿命和真机行为仍待修复后复核。

官方 CLI 0.3.11 登录有效，19:57:11（+08:00）最后复查总览单页、无加载错误、无探针、无在途页面操作。测试目标和原 tmp 均已核实不存在，模拟器操作权已释放。生产文件、业务测试和用户数据均未改动。
