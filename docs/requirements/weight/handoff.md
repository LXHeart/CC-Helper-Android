# 瘦了么 · 当前交接

- 当前需求：**2026-11-16-4**（2026-11-16 备案编辑/新建表单单位口径，OBS-R1-03，不立项）；原型：**2026-11-06-4（修订1）**，C-014 / D-205～D-211。制作、作者检查和离线导出已完成，**制作与独立定向复审已完成**；初审六项问题全部关闭，总评NOT-VERIFIED仅保留真实入口/视觉及既有平台缺证。
- 当前需求共 **131 条AC**（project采用A编号）；原编号保留。范围：F-07设置入口；F-01/F-02/F-04/F-05/F-06仅设置往返影响。

## 当前入口

| 字段 | 入口 |
|---|---|
| requirements_path | [主PRD](prd.md)及[功能文档](requirements/) |
| requirements_handoff_path | 本文件 |
| prototype_path | [整合原型](../../../prototype/index.html)，15154行；从总览模块抽屉进入 |
| 离线分发 | [自包含HTML](../../../prototype/dist/保质期管家-原型.html)，浏览器打开；本轮仅纯文件导出 |
| design_direction_path | [当前方向](prototypes/design-direction.md) |
| design_tokens_path | [当前令牌](prototypes/design-tokens.md) |
| platform_risks_path | [平台底账](platform-risks.md)，现有证据与缺证按条保留 |
| development_handoff_path | `docs/development/project/architecture.md`（② 交接总入口 DEV-project-20261113-01；任务书 `docs/development/project/tasks/`、证据 `docs/development/project/tests/DEV-project-20261113-01/`） |
| contract_path | N/A，无新增后端 |

## 本轮改进

- 设置入口定位应用中心瘦了么组，单位/身高/目标等保留为业务设置子页。
- 中心及子页单返回，恢复来源记录页、趋势窗口或表单状态。
- 识别密钥、隐私与组合备份集中维护；全量清空使旧目标/记录引用失效。
- 沿用D-182业务基线及上一轮数值修复，本轮不改变备注输入方式。

## 依据、就绪与验证

- D-205/206/207是用户明确修改要求；D-210/211是D-208/209授权内团队方案。来源见[C-014](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/requirements/history/conversations/2026-11-06-navigation-settings-expiry.md)、[决定台账](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/requirements/history/decisions.md)。
- 书面规则已更新；本轮相关功能因实际入口和画面缺证，完整展示就绪仍受阻。旧版PASS不自动适用于本版。
- 作者Node VM/jsdom连续序列17/17，三条针对性负例3/3被捕获；这些是隔离逻辑和判据证据，不能替代真实点击/目视。
- 需求：PASS（本轮范围）；原型行为：NOT-VERIFIED（六项隔离问题关闭）；真实入口/视觉：NOT-VERIFIED；平台新增条件未引入，既有真机/配置缺证保留。
- D-182确认基线继续有效；平台配置、真机权限和生产备份/清空证据仍缺。

## 限制与下一步

- 历史file:访问安全拒绝来源[C-010](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/requirements/history/conversations/2026-11-05-home-redesign.md)，未重试或绕过。本版无截图、真实点击、触控/软键盘与真机证据；L3由用户执行。
- ledger/todo/weight为内存演示，expiry沿既有H5本地存储；语音/图片为模拟。本轮不改生产或共享core，不提交/推送/部署。
- [独立复审round2](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/requirements/expiry/history/reviews/2026-11-06-navigation-settings-expiry-round-2.md)已完成：R-NSE-01～06在源码/隔离逻辑层关闭，原14/14及独立影响10/10通过；R07/08仍缺证。初审1、自动修订1/2、定向复审1；无新实证阻塞，无需修订2。

[集中需求分析](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/requirements/expiry/history/2026-11-06-navigation-settings-analysis.md) · [设计依据](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/requirements/expiry/history/2026-11-06-navigation-settings-design.md) · [作者证据](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/requirements/expiry/history/walkthroughs/2026-11-06-navigation-settings-author.md) · [主理人检查](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/requirements/expiry/history/walkthroughs/2026-11-06-navigation-settings-chief-checks.md)

[本轮前交接快照](history/snapshots/2026-11-06-before-navigation-settings-handoff.md)保留之前的完整状态与生产差距；当前恢复以[WORKING-CONTEXT](../WORKING-CONTEXT.md)为准。

当前无需继续制作、修复或书面复审；后续在允许能力下补同版真实操作与375×812/390×844（补375×667）画面，再复核R07/08。所有成员已停写，未提交部署。
