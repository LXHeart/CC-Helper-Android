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

### 批 8 进行中（2026-11-25，交付门批次）

- 范围：D-B7-02/03 关闭 + 92 AC 全量去向 + 性能复测 + 真机矩阵移交 + API 档位计划 + 交付收口。
- 已完成：`client-data-b8` 交付（D-B7-02 变更信号分域刷新 / D-B7-03 分享三态文案；625 测试绿、
  analyze 0、守卫双绿、变异 5 红 0 残留）→ 三审进行中（correct 由通用席承载，linuxdo 路由认证失败已登记）。
- 新发现（qa-b8-plan G-01，P1）：`kit.lunar`/`kit.kinship` 未注册（TOOL-AC-20 无法真正验收；
  实现注释称「已裁定后移」但无 AD/版本记录）→ **主理人裁定补齐两族**（AD-016），
  已派 `client-kit-b8`（lunar 复用既有引擎 + kinship JS 逐语义移植 + 金样本）。
- 三审进度：security **PASS 无阻断**（S4-1 注释隐患/S5-1 旧名密钥槽位/S5-2 分层，均登记）；
  correct **PASS 无阻断**（P3×10 登记，含 OV-7 注释锚点、commit 默认 all、域级失败跨 reload 缓存、
  weightDisplayUnitProvider 无消费者、emit 无 try/catch）；testing 进行中。
- **D-B8-01（P2，设备走查新发现）**：流式 tool_calls 的 name 与 id 分片到达时工具名为空 →
  「」不在清单失败卡间歇出现（kit 同句时成时败）。根因 `dio_llm_client.dart` 旧 275-292
  只取带 id 分片的 name；并复核出第二条同症状路径（重复 id 整条替换会抹名/清参数）。
  `client-b8-parser` 已修（解析器按 index 记忆/补发 `ToolCallName` + 队列回填/合并），
  677 测试绿、analyze 0、变异 4 红 0 残留；**正确性复核 PASS（0 阻断，P3×4/需补证 3）**，
  测试有效性复核进行中。修复后需重建 release 并在同 AVD 重跑 kit 三句与复制/展开。
- 设备走查进度（旧构建 `fbcab9d6`）：TC-001/002/003/004/201/202/203/212A/217A/217B/104/105/101/103/
  211/kit(成功+表外)/213/214/218/301/303 已执行并留证；302 量化 BLOCKED（gfxinfo 对 Flutter 无帧）；
  219 部分 BLOCKED（剪贴板读取/卡片展开窗口）。**待新构建**：TC-102 清空全部 + 修复后 kit/复制/展开补证
  + 最终性能/终态。结果见 `docs/testing/cycles/2026-11-25-batch8/RESULTS.md`。
- **最新（2026-11-25 09:1x）**：D-B8-01/02 均已修 + 两席复核（correct/testing）通过；终态门禁
  **680 测试绿 / analyze 0 / 守卫双绿**；最终 release `b619d118`（aapt2 图标=1）；设备复验：
  清空全部→冷启动后非默认阈值 **30 保留**、deviceId 不变、四域 0/0/0/0、密钥清空、对话保留；
  kit 两句在 **B-修1** 复验（无截图），B-修2 未重跑（delta 仅 storage，按无影响采信）；性能 冷启动中位
  **680ms**、PSS **88.7MB**，无 app ANR/FATAL（release-to-release 436→680ms +56% 登记 P3 观察）。
  设备已还原（时间真实/权限登记/通知面 0/Gboard 清除/unroot/AVD 关停）。QA Phase 2：**REVISE**
  （36/92 AC NOT-RUN，无未闭 P1/P2）；裁决官终裁：**REVISE（限定范围，非产品失败回流）**，
  见 `docs/development/handoffs/2026-11-25-batch8/ADJUDICATION-b8.md`。
  **补测轮（2026-11-25 晚，裁决 §8.4 执行完毕）**：B-修2→B-修3（D-B8-03 确认卡取消 payload，
  两席复核 PASS）→B-修4 `0a48a8d6` **补测轮最终构建**（D-B8-04 确认门模型旁路封堵：六工具门改
  ctx.confirmationId+executor 内部通道收紧，两席复核 PASS，**693 绿/analyze 0/守卫双绿/aapt2=1**，
  `gate-fixgate-*`）；Wave2-B/C 补测全执行（206/207/208A/208B/209/210/211④/212A/212B/204/205/
  kit 三句截图/219②③④/220/215/216），208A 三通道（出卡/取消/确认）设备复验 PASS，219② 复制
  内容剪贴板核对通过；Wave4-R 终态还原（pm clear 清真 key/时间真实/权限/AVD 关停/tmp 0）。
  **QA Phase 3：92=67 PASS+3 部分+0 FAIL+0 NOT-RUN+13 采信+1 NV+8 BLOCKED，建议条件 PASS；
  裁决官重判 `ADJUDICATION-b8-rejudge.md`：条件 PASS（2026-11-26）**，随关账回填已完成
  （AC-MATRIX CHAT-AC-26 行、D-B8-03/04 状态字段）。批 8 代码随条件 PASS 提交（sha `0a48a8d6…`）。
  **待用户书面接受 7 条条件**（rejudge §7.2）：①D-B8-02 写失败回落默认或下批修 ②G-16 口径二选一
  ③TOOL-AC-01/22 子断言下批补 ④移交项如实 ⑤10 张补拍=重建证据 ⑥P3 继承 ⑦接受后改措辞；
  任一不接受仅该项返工。**用户裁定已落账（2026-11-26，RESULTS §7.10）**：条件 1=D-B8-02 下批保险副本+重试；条件 2=G-16(a) →
  AD-017 修订、TOOL-AC-06 转 PASS（**92=68 PASS+2 部分**）；条件 3~7 接受。裁定后代码随提交推送。
  **Android 周期完成=待用户安装 APK 实机验证后确定（`android_user_confirmation` 留空）；下一平台暂不推进。**
  仍 BLOCKED/NV：语音 8、PRO-AC-11、TC-302、TC-103③。下批首项：D-B8-02 保险副本/重试 + TOOL-AC-01/22 补测 + parser P3 加固。
- 设备：AVD `Fused_Android_API_36` 已关停（补测轮终态；0 qemu、/tmp 0、key 已随 pm clear 删除）。
- 文档：派发件在 `docs/development/handoffs/2026-11-25-batch8/`（DISPATCH-data/qa/review/kit）；
  测试资产在 `docs/testing/cycles/2026-11-25-batch8/`（AC-MATRIX/TEST-PLAN/REAL-DEVICE-MATRIX/API-LEVEL-PLAN）。
- 恢复方式：读上述两目录 + 本段，按 `TEST-PLAN.md` 执行设备面；修复计数 D-B7-02/03=fix-attempt-1。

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
