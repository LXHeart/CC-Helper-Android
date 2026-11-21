# 存档：上次会话已设计暂缓的改造方案（2026-11-21，sess_4be2a601）

> 本文件为只读存档。方案按当时默认「模块为主+agent 入口」设计；本轮 AD-002 已改为 **agent 对话为主**，架构与批次需重新组织，**摸底事实与四层分层思想仍然有效，具体页面批次不照搬**。

## 背景链

- sess_b24838ec：APP vs 小程序 → 安卓优先 → persona agent 方向论证
- sess_4be2a601：完整方案设计，用户答复「暂不实施」
- 本轮（2026-11-21）：用户恢复执行，产品形态改为 agent 对话为主（AD-002）

## 摸底关键事实（仍然有效）

- **L1 五件套**（miniprogram/utils/{core,kit,ledger,todo,weight}，357 个导出）零宿主依赖，可直接复用；58 个 node:test 单测（1051 断言）可原样回归
- 存储层适配点收敛：`storage-runtime.js` 4 个 raw IO 函数 + `storage.js` 约 10 处直连 wx 调用
- AI 层（MiniMax 直连 + 用户 key + 文本→JSON 抽取 + 规则兜底）协议平台无关，换 HTTP 客户端即可
- **MiniMax 支持 OpenAI 兼容 tool_calls**（官方 ChatCompletion 文档核实）——agent 循环可用原生 function calling，现有文本→JSON 解析兜底
- 提醒扫描（alerts.js）是纯函数，迁安卓后可接真本地通知
- 35 页中约 27 页易迁、4 页难迁（全在 kit 的 canvas 图像管线）

## 当时方案要点（已被 AD-002 部分推翻）

- 三默认：uni-app（HBuilderX+云打包）/ 分层推进（首批=今日总览+保质期7页）/ 模块为主+agent对话入口 → 前两项中 uni-app 改为第三阶段正式选型（AD-004）、首批界面集待需求稿重提（AD-003）
- 四层架构：`app/`（uni-app 壳，wx-shim 一行桥 `globalThis.wx = uni`）→ `agent/`（纯逻辑 loop/persona/memory/proactive/tools，mock LLM 可测）→ `shared/`（git mv 自 miniprogram/{utils,i18n,tests}，整体平移零路径改动）→ miniprogram/ 留作 UI 翻译参照
- 六批实施：S0 基线 commit → S1 重排 → S2 agent 核心+工具 → S3 壳+对话页 → S4 七页迁移 → S5 本地通知 → S6 android-check 工具+docs
- uni-app 安卓本地通知：`uni.createPushMessage` 可发本地通知；**精确到点触发需 App 存活期间排程或 plus.android 桥 AlarmManager**（v1 边界）
- 本仓小程序专属六闸（selfcheck/minicheck 等）在改造中退役，权威留在原仓
