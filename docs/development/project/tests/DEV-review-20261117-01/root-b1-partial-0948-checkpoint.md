# B1 限流中断与主理人机械检查点

状态 PARTIAL/BLOCKED。原 mini 已落盘三个文件但无自查或交付回执；不代表实现通过，也不记已送验失败。

- 原 mini 服务错误：429 Too Many Requests / exceeded retry limit，request `ca4c94f5-9278-47ce-8f20-1ae8c80eb23e`。余额/重置未知，停止派发。
- 当前 B1 差异：`miniprogram/pages/kit/img.js`、`img.wxml`、`miniprogram/i18n/index.js`；相对 mini-b1-input-baseline.json 验证明确只有三文件变化。root 未改生产源码。
- 已保留 mini-b1-before、作者输入源码/测试清单；root 另冻 434 文件 `root-b1-partial-0948-input-baseline.json`，aggregate `de0c26aa0c9cee89f1c944b5eacc82dce8f36176b660ead68f6a4c0ecbc07fa4`。既有 A3-02 manifest 因 i18n 改动不再全量一致，不伪称当前仍是旧基线。
- 主理人机械执行既定 `npm test`：2026-11-17 09:49:23–09:49:26 Asia/Shanghai，exit 1；907 tests = 891 pass / 16 fail / 0 cancelled / 0 skipped。原始日志、run metadata 与原失败段落提取见同前缀 npm.log/npm-run.json/failures.json。
- 16 个失败涉及 cr005-save-reentry（6）、cr011-date-clear-locate（2）、cr013-form-mode（1）、r001-recorder-listeners（1）、review-a1-storage（1）、t-expiry-001-continuity（5）。这些旧文件名里的 CR 编号不自动映射本轮同号 CR。QA 尚未诊断，不能称 16 个产品缺陷，也不能按夹具问题忽略；下一 QA 需给各条独立依据/原红与修复结果。
- 机械静态检查：img.js/i18n node --check 通过、miniprogram/project.config git diff --check 通过；npm 前后434文件manifest一致，初始index字节一致。未启动其余工程闸门或全量变异；本次是部分基线诊断，不是正式 QA/终态门禁。
- GUI 只读检查：overview 正常、probeNames 空、loadError/reloadPending false；无本任务在途进程/活动子席。原窗口保留，无测试数据改写。

恢复：沿原周期与 N=2，原 mini 先核当前三文件半成品并补作者验证/真实产物；QA 处理上述16失败及B1回归，生产问题转mini、夹具有据迁移归QA。B2尚未实施，后续真实canvas、最终门禁、三审/裁定仍必需。A组历史通过范围与原生证据边界保留。不得丢弃当前代码、重置失败计数或以未完成代码宣告通过。
