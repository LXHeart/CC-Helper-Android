# C-016 · ③测试周期启动（2026-11-15）

## 用户原话与授权

- 入口指令：「[$fused-mp-test-team] 开始验证吧」（2026-11-15，本会话）。
- 启动询问答复（主理人按③团规范询问，用户当日答复）：
  - 并发：**6**（总并发，含主会话；子代理上限 5）。
  - 范围：**全周期**（理解→计划→冒烟→多轮执行→三态验收）。
  - 深度：**core**。
  - 375×812 视口截图（②交接 L3 表建议「③或用户」）：**纳入③**（需用户在 IDE 人工切机型，③接管截图与判定）。

## 主理人执行记录（2026-11-15 04:3x，Asia/Shanghai）

1. 接入核验：读 WORKING-CONTEXT（C-015，②周期 COMPLETE）与③团规范（orchestration/concurrency/documents/runtime/evidence/wechatide）。入口判定=**全新验收**：②交接 `docs/development/project/handoff-dev.md`（基线 8e2ab07，评审官终审 CONDITIONAL-PASS 条件已满足）+ ①六模块需求 2026-11-06-3 / 原型 2026-11-06-4 修订1。
2. 旧周期处置：2026-10-28-defect-fix-e2e 已 done（fullstack-e2e 协议）不重开；根三件套按切换规范 `git mv` 归档至 `docs/testing/history/2026-10-28-defect-fix-e2e/`（附 README），周期本体 rounds/证据未动。
3. 能力现场核验（不沿用②档案快照）：本会话未暴露微信 MCP → 走 wechatide CLI v0.3.11 skill-call（`check_wechatide_status --skill-version 0.3.11` ok：loginExpired=false、versionRelation=equal、cliTokenRequired=false、clientName=ZCode）；开发者工具进程在跑、项目窗口未开（9420 未监听，执行期 `open_project_window`）。
4. 周期登记：cycle-id **`TEST-project-20261115-01`**（对齐② DEV-project-20261113-01 适用范围）；state=`docs/testing/cycles/TEST-project-20261115-01/state.md`；并发预算 N=6/子代理上限 5 已写入 state。
5. Git：HEAD `e848f53`、工作区 clean（③只读代码，不修业务代码；测试产物写入 docs/testing/）。
6. 派发：设计师（虑得周）出 test-plan/test-cases/coverage（设计档，不启动环境）；主理人核分母自洽后向用户确认计划与执行授权。

## 边界

- ③不修业务代码、不做白盒/单测/构建门禁、不碰提审发布；缺陷由用户转交②修复后回归。
- L3 真机清单由用户执行（H-04，agent 不得代填已验）；本次纳入③的仅 375×812 视口截图（用户 IDE 切机型配合）。
- ①既有未决（CONFIRM-01 三批/D11/D12/MA7 口径/B14/B17）不属③阻塞，计划按需求侧现状处理；需求冲突记 Q-ID 经用户转交①②。
