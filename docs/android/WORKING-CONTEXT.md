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
| 2 原型调整 | **原型 2026-11-22-2：走查阶段门已收口（AD-012）**。语音输入（按住说话/互斥/置灰）+ 深色三档（附录 B 暗色令牌 71 项逐值、显示组主题行、系统深色演示件）均已折入；自检 **84 项 ALL PASS**（A3 作用域适配+B30~B37）；证据 screenshots/2026-11-22-1（voice-01~09）、2026-11-22-2（dark/mutex）。**L2 人眼级目验已补（2026-11-23 designer 席位换视觉承载模型）：9/9 pass**（dark-04 系 1.2s 过渡中途截图，稳态重截件 dark-04b 已过；WALKTHROUGH-RECORD §6）。待办：用户对深色/互斥补丁的快速复验 | `docs/design/design-spec.md`（2026-11-22-1）、`docs/design/prototypes/`（当前版 2026-11-22-2）、design-tokens 附录 B |
| 3 技术选型 | **已定稿（AD-013，2026-11-22）**：客户端=**Flutter**（用户拍板，未从架构师推荐 A 原生）、ASR=**云端 MiniMax asr-1.0**（同 key）；附带收口 minSdk 26/targetSdk 36、AF-9 实现规范、**本产品无自有后端/管理后台**（纯本地+用户 key 直连） | `docs/android/research/tech-stack-comparison.md`（2026-11-22-1） |
| 4 开发改造与测试 | **批 0~6 ✓ + 批 7 交付核收+设备走查 ✓（2026-11-24）**：批 7=备份导出三通道（剪贴板/share_plus/SAF ACTION_CREATE_DOCUMENT 零新依赖）+ clearAll 持久 undo journal（D-221 协议移植：5 槽快照/写读回验证/删 journal=提交/启动自动恢复）+ clearModule 下沉 storage 层（消除双枚举）+ 清空对话历史（顶栏溢出菜单，设置页无入口）；D-B7-01 密钥键名归一 ai_key→aikey+旧名一次性迁移+备份排除双域三行；三审（security §九复核 PASS）+修复回流 F1~F11；全套 **607 测试绿、analyze 0、守卫双绿、变异 24（23 红+1 复合登记）**、release `4121c9f0`（aapt2 图标门禁）；走查 **19 TC 全执行 PASS**（AF-5 40576 字符逐字节一致、journal 中断恢复实证=普通启动逐语义一致、AD-014 偏好保留实证、305 正当 BLOCKED），证据 25 件；缺陷 **D-B7-02（P2 数据中心陈旧计数）/D-B7-03（P3 分享取消文案）** 回流 client-data-b7 批 8 开工前闭；review 三席由 general-purpose 独立席承载（linuxdo-临时 凭据失效偏差已登记）；设备终态已还原（时间真实/准点 revoked/通知面 0/unroot/AVD 关停），key 注入态保留。**下一批：批 8**（真机矩阵 NR-B6-1~6+AF-5 真机面+D-B7-02/03 闭；入口 [handoffs/2026-11-24-batch7/README.md](../development/handoffs/2026-11-24-batch7/README.md) §四） | 分解计划+源码+测试证据；批 7 走查 [testing/cycles/2026-11-24-batch7](../testing/cycles/2026-11-24-batch7/RESULTS.md)（TEST-PLAN+RESULTS+evidence 01~25）、关账交接 [handoffs/2026-11-24-batch7](../development/handoffs/2026-11-24-batch7/README.md)、缺陷 [testing/defects/](../../testing/defects/)（D-B7-02/03）；批 6 及更早见 [handoffs/](../development/handoffs/) 目录 |

### 并发与资源

- 并发预算：主会话+并行成员按需；2026-11-22 两波共 3 席（分析师×2 轮+原型师×3 轮+设计师×1 轮，跨波并行/接力）均已闭环，均为文档/原型任务，无重型进程。
- Android SDK/AVD/MCP 预检：AVD `Fused_Android_API_36`（emulator-5554，启动 `~/.local/bin/fused-android-start`）自批 1 起按需启停；批 2 收尾已关停，下批启动前照 P0 规则重新盘点。
- 本机资源约束遵守全局 AGENTS.md：单栈、重型任务串行。

### 恢复指针

| 字段 | 值 |
|---|---|
| project_root | `/Users/LXH/claude/CC-Helper-Android` |
| 技能包根 | `/Users/LXH/.zcode/skills/fused-android-team` |
| context_path | 本文件 |
| decision_log_path | `docs/android/history/decisions.md`（AD-001 起） |
| conversation_log_path | `docs/android/history/conversations/`（最新：[2026-11-22 走查阶段门收口](history/conversations/2026-11-22-walkthrough-gate.md)，含语音轮 [C-A02](history/conversations/2026-11-22-voice-input-requirement.md)；开发批次恢复入口=各批交接 [handoffs/](../development/handoffs/) 最新 **2026-11-24-batch7**，走查记录=testing/cycles/2026-11-24-batch7） |
| 业务需求基线 | `docs/requirements/{六模块}/prd.md`（版本见 docs/README.md） |
| 原会话方案存档 | `history/2026-11-21-deferred-plan-archive.md` |
| code 基线 | `12a6591`（批 7 收口；钉点=其后恢复指针提交）。远端 `git@github.com:LXHeart/CC-Helper-Android.git` 私有仓，SSH 通道——HTTPS 直连 github.com 在本机超时勿用；原 CC-Helper 旧远端已解除指向，勿推回 |
