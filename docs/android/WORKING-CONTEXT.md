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
| 1 需求梳理 | **需求稿 2026-11-22-2 定稿（AC 92）**：AD-011 语音输入纳入首期（CHAT-AC-22~29）+ AD-012 走查门决议批（深色三档 AUX-AC-15~18、语音 60s/互斥 CHAT-AC-30~34、12 项待决全收口、横屏定格、AF-9 登记）；OQ/走查门均已收口 | `docs/android/requirements/`、`docs/android/research/platform-feasibility.md` |
| 2 原型调整 | **原型 2026-11-22-2：走查阶段门已收口（AD-012）**。语音输入（按住说话/互斥/置灰）+ 深色三档（附录 B 暗色令牌 71 项逐值、显示组主题行、系统深色演示件）均已折入；自检 **84 项 ALL PASS**（A3 作用域适配+B30~B37）；证据 screenshots/2026-11-22-1（voice-01~09）、2026-11-22-2（dark/mutex）。待办：用户对深色/互斥补丁的快速复验；设计席视觉目验欠账（含暗色）待有视觉能力席位补 | `docs/design/design-spec.md`（2026-11-22-1）、`docs/design/prototypes/`（当前版 2026-11-22-2）、design-tokens 附录 B |
| 3 技术选型 | **已定稿（AD-013，2026-11-22）**：客户端=**Flutter**（用户拍板，未从架构师推荐 A 原生）、ASR=**云端 MiniMax asr-1.0**（同 key）；附带收口 minSdk 26/targetSdk 36、AF-9 实现规范、**本产品无自有后端/管理后台**（纯本地+用户 key 直连） | `docs/android/research/tech-stack-comparison.md`（2026-11-22-1） |
| 4 开发改造与测试 | **批 0 过门 ✓（2026-11-22）**：环境预检（Flutter 3.50.1/licenses/AVD）+ `cc_helper_app/` 骨架（契约 stub C-1~C-8、依赖锁定、令牌 142 项守卫、debug APK 构建冒烟+AVD MCP 装载实操）全项满足计划 §4 批 0 退出条件；证据 [handoffs/2026-11-22-batch0](../development/handoffs/2026-11-22-batch0/README.md)。主理人裁定：app id=`com.cchelper.app`、超表依赖 material_ui 1.11.1（框架事实）——用户可否决。**批 1（对话闭环+LLM mock 联调）进行中**；kinship/lunar 后移已裁定；真实 key SSE 联调待用户测试 key | 分解计划+源码+测试证据 |

### 并发与资源

- 并发预算：主会话+并行成员按需；2026-11-22 两波共 3 席（分析师×2 轮+原型师×3 轮+设计师×1 轮，跨波并行/接力）均已闭环，均为文档/原型任务，无重型进程。
- Android SDK/AVD/MCP 预检：按 P0 规则在实际 Android 任务（原型走查用浏览器、开发/测试用模拟器）开始前核验，当前阶段不启动。
- 本机资源约束遵守全局 AGENTS.md：单栈、重型任务串行。

### 恢复指针

| 字段 | 值 |
|---|---|
| project_root | `/Users/LXH/claude/CC-Helper-Android` |
| 技能包根 | `/Users/LXH/.zcode/skills/fused-android-team` |
| context_path | 本文件 |
| decision_log_path | `docs/android/history/decisions.md`（AD-001 起） |
| conversation_log_path | `docs/android/history/conversations/`（最新：[2026-11-22 走查阶段门收口](history/conversations/2026-11-22-walkthrough-gate.md)，含语音轮 [C-A02](history/conversations/2026-11-22-voice-input-requirement.md)） |
| 业务需求基线 | `docs/requirements/{六模块}/prd.md`（版本见 docs/README.md） |
| 原会话方案存档 | `history/2026-11-21-deferred-plan-archive.md` |
| code 基线 | `3d85133`（main；远端 `git@github.com:LXHeart/CC-Helper-Android.git` 私有仓，SSH 通道——HTTPS 直连 github.com 在本机超时勿用；原 CC-Helper 旧远端已解除指向，勿推回） |
