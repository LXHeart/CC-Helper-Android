# CC-Helper-Android 文档入口

本仓库当前只包含 **CC Android persona agent 应用**（agent 对话为主形态，AD-002）。小程序 UI 与微信 IDE 工程文件已清理；保留的产品需求与历史文档仅作 Android 业务规则来源和决策追溯。

## 当前方向（进行中）

- 个人代理（2026-12-16） · [落地报告](development/personal-agent-2026-12-10/REPORT.md) · [批次总账](development/personal-agent-2026-12-10/LEDGER.md) · [真机验收清单](development/personal-agent-2026-12-10/DEVICE-CHECKLIST.md) · [功能入口](android/WORKING-CONTEXT.md#个人代理功能入口) · [九章设计](android/requirements/personal-agent-design-2026-12-10.md)。从「今天」进入今日规划，从「设置」管理定时任务、话题、备份与恢复，从「记账」查看预算与订阅。PA-4A 已完成构建/工程门禁（历史基线：工具 77、备份键 24、清空槽 15、journal v9、`ModuleKey` 9、数据中心模块 8）；PA-4A 真机验收当时未执行，现按 AD-056 授权仅用 MCP 操作真实设备、禁止本机模拟器及远程云设备，当前结果逐项登记在验收清单。

- 入口导航与个性化（AD-054，+16 debug 已安装）：[交付报告](development/reports/2026-12-07-hub-personalization/REPORT.md)，[最终交互约定](design/hub-personalization-2026-12-07/design.md)。包括全部 Tab 长按排序/勾选隐藏、独立头像与图标、分享正文和录音震动。
- 唯一工作共识与恢复入口：[docs/android/WORKING-CONTEXT.md](android/WORKING-CONTEXT.md)
- Android 需求文档：`docs/android/requirements/`；当前契约见[当前产品契约](current-product-contract.md)；批 9 需求与实现状态见[需求草稿](android/requirements/batch9-draft/01-analyst-requirements.md)（历史状态已在原文标注）
- 平台可行性查证：`docs/android/research/`；批 9 增量：[本地提醒/桌面小组件/自然日研究](android/research/batch9-feasibility.md)（研究不等于构建或实测通过）
- 决定台账：[docs/android/history/decisions.md](android/history/decisions.md)（AD-001 起）
- 当前设计候选：[design-spec.md](design/design-spec.md)（2026-11-26-b9，非已确认定稿）
- Android 原型唯一入口：[index.html](design/prototypes/index.html)（2026-11-26-b9·修订4；批9需求/原型已获用户整版确认进入实现，AD-027/028落账。修订3修复O-1/O-5、修订4浮钮停靠避让，均经主理人实点验证）。已验/未验见 [WALKTHROUGH.md](design/prototypes/WALKTHROUGH.md) 与 [限定走查证据记录](design/prototypes/WALKTHROUGH-RECORD-b9.md)；[设计复核报告](design/prototypes/DESIGN-REVIEW-b9.md)视觉附录为有限样本非整体PASS。实现阶段工程入口：[batch9-engineering-design.md](android/architecture/batch9-engineering-design.md)（S1~S8切片）。134条正式AC未执行；8765预览服务已停止，地址栏缓存页面不代表服务仍运行。

## 历史与参照（小程序时期，冻结）

- 小程序工作共识（C-001~C-022 各周期）：[docs/requirements/WORKING-CONTEXT.md](requirements/WORKING-CONTEXT.md)
- 业务规则权威（Android 需求引用，不重写）：`docs/requirements/{project,expiry,kit,ledger,todo,weight}/prd.md` 及各 `requirements/F-*.md`（expiry/ledger/project/weight=2026-11-16-4，todo=2026-11-06-3，kit=2026-11-03-7 v0.11 未定稿——以各 prd 文内版本行为准）
- 术语表：`docs/requirements/GLOSSARY.md`
- Android 原型：[`design/prototypes/index.html`](design/prototypes/index.html)
- 小程序开发/测试档案：`docs/development/`、`docs/testing/`
- 旧小程序页面、Node 回归套件与微信专用工具链已从本仓移除。Android 金样本继续使用 [`cc_helper_app/tool/l1_golden/`](../cc_helper_app/tool/l1_golden/) 内保留的纯逻辑 JS 快照；其作用仅为兼容性测试，不是小程序工程。
