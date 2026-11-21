# Android 改造工作共识（唯一恢复入口）

## A-C01 周期启动 · Android persona agent 改造（2026-11-21 发起；进行中）

- 当前任务：把本仓（原小程序 CC Helper 副本）改造为 **Android persona agent 应用**。用户指定流程：**需求梳理 → 原型调整 → 技术选型 → 开发改造与测试**，由 fused-android-team 主理（本会话=主理人）。
- 用户决定见 [decisions.md](history/decisions.md) AD-001~AD-004。要点：**产品形态=agent 对话为主**（推翻上次「模块为主+agent 入口」默认）；**首期=分层推进**；**技术选型第三阶段拍板**（不沿用 uni-app 默认）。
- 基线：commit `0526acc`（原仓 C-015~C-022 终态工作区整体落盘，18231 文件，含 166 条改动+66 组未跟踪证据目录；`sk-e2et0000TESTKEY0000abcd` 为测试夹具假键已核）。
- 上次会话（sess_4be2a601）已设计暂缓的完整方案存档：[2026-11-21-deferred-plan-archive.md](history/2026-11-21-deferred-plan-archive.md)。其摸底事实仍然有效（L1 五件套 357 导出零宿主依赖 / storage-runtime.js 4 个 raw IO 唯一适配点 / MiniMax 支持 OpenAI 兼容 tool_calls / alerts.js 纯函数 / 35 页中 27 易迁 4 难迁 kit canvas），但**架构与批次按 AD-002 对话为主形态重新组织，不照搬**。
- 业务规则权威=小程序六模块 PRD（引用不重写），见 [docs/README.md](../README.md) 历史区。

### 阶段状态

| 阶段 | 状态 | 产物 |
|---|---|---|
| 1 需求梳理 | 需求稿 2026-11-21-1 核验通过；OQ 全部收口（AD-005~009）；**平台查证已交付**（六项可行无阻断，docs/android/research/platform-feasibility.md）；分析师升版 v2 进行中（AF 回填+AD-010 澄清折入）；完整需求确认与原型走查合并做阶段门 | `docs/android/requirements/`、`docs/android/research/`（已交付） |
| 2 原型调整 | **设计规范已交付**（2026-11-21-1，令牌全沿用+对比度实算达标）；原型师制作可点击原型进行中；落地后主理人浏览器实走+截图→设计席复核→用户走查（阶段门，含深色/横屏两项建议确认） | `docs/design/design-spec.md`（已交付）、`docs/design/prototypes/`（在途） |
| 3 技术选型 | 未开始（架构师出对比方案，用户拍板） | 选型报告+AD 登记 |
| 4 开发改造与测试 | 未开始（批次在选型定栈后分解） | 源码+测试证据 |

### 并发与资源

- 并发预算：主会话+并行成员按需，当前 2 席（分析师+架构师前置查证），均为文档/查证任务，无重型进程。
- Android SDK/AVD/MCP 预检：按 P0 规则在实际 Android 任务（原型走查用浏览器、开发/测试用模拟器）开始前核验，当前阶段不启动。
- 本机资源约束遵守全局 AGENTS.md：单栈、重型任务串行。

### 恢复指针

| 字段 | 值 |
|---|---|
| project_root | `/Users/LXH/claude/CC-Helper-Android` |
| 技能包根 | `/Users/LXH/.zcode/skills/fused-android-team` |
| context_path | 本文件 |
| decision_log_path | `docs/android/history/decisions.md`（AD-001 起） |
| conversation_log_path | `docs/android/history/conversations/` |
| 业务需求基线 | `docs/requirements/{六模块}/prd.md`（版本见 docs/README.md） |
| 原会话方案存档 | `history/2026-11-21-deferred-plan-archive.md` |
| code 基线 | `3d85133`（main；远端 `git@github.com:LXHeart/CC-Helper-Android.git` 私有仓，SSH 通道——HTTPS 直连 github.com 在本机超时勿用；原 CC-Helper 旧远端已解除指向，勿推回） |
