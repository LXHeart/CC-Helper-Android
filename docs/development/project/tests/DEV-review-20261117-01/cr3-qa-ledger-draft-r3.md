# DEV-review-20261117-01 · AD016 新增记账草稿补验 R3

QA，2026-11-19（Asia/Shanghai）。`fix_attempt_id=CR3-FIX`，`TC-review-006 / TC016-记账草稿`。预期以 [任务书](../../tasks/T-review-001.md)及 [原测试审查](../../reviews/DEV-review-20261117-01/recheck-3-testing.md)为准。启动阶段旧窗受阻时运行基线待核；新窗补验的基线、执行和证据状态见 [R3 执行记录](cr3-qa-ledger-draft-r3-execution.md)。

## 启动记录

`wechatide 0.3.11` 通过原 Codex 授权打开临时副本 `/private/tmp/cc-helper-ad016-r3-10_kehja`。开窗回执 `newopen / s2`，之后新路径返回 `overview(8)` 和基础库 `3.18.0`。生产源码比对及四处隔离差异已冻结在 [持久化审计](cr3-qa-ledger-draft-r3-storage-audit.md)。

2026-11-19 10:08:29 +0800，启动后短暂仍能单窗截取旧窗 `6526`，截图为设置页。随后辅助功能的旧窗精确标题查询失败，两次 `automation_runtime_info` 针对旧路径查询返回 `cant find runtimeid by projectpath`。10:12 之后的 CoreGraphics 全部窗口和 AX 列表均缺旧标题及旧窗口号，均可识别新窗 `8501`。旧合成 `123.45` 草稿当前不可观察，原因和能否恢复均未核实。开窗到停止时仅做读取并采图，未发送针对旧窗的导航、刷新、关闭或写入命令。 [旧窗截图](cr3-qa-ledger-draft-r3-old-window-preserved.png)

主理人确认旧金额是本任务的合成草稿，授权在新窗 `8501` 单独继续。此时尚未准备夹具、记录六键快照或执行三个分支。旧记录保留原样。

## 新窗补验检查点（2026-11-19）

- R3 已在隔离副本 /private/tmp/cc-helper-ad016-r3-10_kehja、窗口 8501 / s2 完成未保存记账新增页草稿路径。基线为 cr3-recheck-baseline.json（530 项，aggregate SHA-256 3c1390ec034bcdbdbe73c7b2529c290ca7685d47569c42827caeaeea6fb46aca）；本轮 198 个生产文件仅有 4 处预期隔离差异。运行环境为官方 wechatide CLI skill-call 0.3.11、基础库 3.18.0。
- 从总览真实进入 ledger/add，输入未保存 123.45，转到设置待办组；实际执行系统弹窗取消、确认后受控删除失败、再次确认成功。三个分支均回到同一页实例且保留草稿；只有成功分支删除待办，原账目保持 980 分。六键快照恢复后逐项复读一致，探针已释放，刷新后回到可写总览。详细 AC/TC、证据和边界见 [R3 执行记录](cr3-qa-ledger-draft-r3-execution.md)。
- 冻结运行日志 54 行均按记录类型解析；首行为本地快照记录，其余 53 次 CLI 调用中有 1 次释放读取超时，后续页状态与释放复读成功。8 张功能截图另有 1 张旧窗观察图，二者分开计数。
- 本检查点范围 PASS，AD016 整体尚未关闭：R3 未重测非空 AI key、weight/expiry 并存草稿、其他 AD016 分支、真机或全量工程门禁；旧窗口 6526 中的合成草稿状态仍未知。方法有效性待原 testing 维度独立复核，之后由主理人裁定。窗口操作权已交还主理人；隔离项目保留供 AD017 后续使用。
- 原始证据摘要：[R3 SHA-256 清单](cr3-qa-ledger-draft-r3-artifact-sha256.txt)，16/16 项复算通过；清单 SHA-256 为 15a3d0de4c935d3891f20765c883c76a681b7c2514e4514fc38cdc7cd65b9cd8。冻结运行日志 SHA-256 为 bacda08ae1a73ebdcc0e701e8c8df9ef75be79ee56a59becc0534a5b19d54c97。
