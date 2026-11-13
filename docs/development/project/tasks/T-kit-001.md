# T-kit-001 百宝箱：新 IA 适配核对与注释旧称谓清理（mini-frontend，小任务）

周期：DEV-project-20261113-01　输入基线：六模块需求 2026-11-06-3（kit 部分）/ 原型 2026-11-06-4 修订1　代码基线：T-project-003 产出
派发上下文：主理人派发简报 + 本文件；设计依据 `../architecture.md` §3.8。

依赖：T-project-003　关联：D-186（入口迁移）、D-180（界内注释清理，含 kit 待②登记项）；kit F-01（工具目录，无本轮功能变更）　契约：无　估计文件：`pages/kit/index.*`（预期零或极小改动）、`utils/kit.js`（注释，若 T-project-005 未覆盖）、`docs/requirements/kit/prototypes/core.js`（需求侧文件，需授权）

## 任务目标

百宝箱从今日总览抽屉（`navigateTo /pages/kit/index`）进入、原生返回回总览，全工具可达；`kit.TOOL` 的 defaultable 清理已在 T-project-001 完成，本任务做回归核对；kit 注释旧称谓与 `kit/prototypes/core.js:15/:243` 旧称谓清理（后者为需求侧文件）。

## 实现要求

- **范围（要做）**
  1. 首步核对：`pages/kit/index` 现有进入 / 返回逻辑（预期：原经工具箱页 `navigateTo` 进入、原生返回，机制天然兼容新 IA，预期零改动）；若有自绘返回或指向已删页面的引用则修正；grep `pages/tools` 在 kit 页面内零命中。
  2. 全工具回归：kit 九个工具页（calc / img / collage / photo / beads / devtool / qrcode / kinship / lunar，连同 index 共 10 页）从总览抽屉 → 百宝箱 → 各工具进出各一次（手点或 l2，记录方式）。
  3. 注释旧称谓：`pages/kit/**` 与 `utils/kit.js` 内旧称谓（与 T-project-005 口径一致，若 T-005 已覆盖 `utils/kit.js` 则只查 `pages/kit/**`）。
  4. `docs/requirements/kit/prototypes/core.js:15/:243` 旧称谓清理（kit handoff 待②登记项）——**需求侧文件，需主理人授权写入**；未授权则产出改法清单交主理人。
- **范围（不做）**：kit 任何功能 / 视觉改动；kit 埋点（D-178 不做）。
- **依据**：kit handoff「当前交接」待②项；D-180 / D-186。
- **约束**：预期改动极小；若首步核对发现 kit 页存在依赖工具箱页的结构性问题，停下来回报，不自行扩权改造。
- **执行段**：①首步核对与回归 → ②注释清理 → ③（授权后）需求侧文件清理。

## 完成标准

- [ ] 抽屉进百宝箱 + 原生返回 + 九个工具页进出回归通过并留记录
- [ ] kit 范围旧称谓 grep 证据；`pages/tools` 在 kit 内零命中
- [ ] `npm test` + 轻量六闸绿（若 `utils/kit.js` 被改动）
- [ ] 回传：核对结论（预期零改动的证实或实际改动清单）、基线

## 给主理人的回执栏

{实际完成状态 / kit 页是否零改动的结论与证据 / 需求侧文件处置情况}

## 模块验证与协作边界

| 模块 / 切片 | 前置依赖 | 适用操作 | 必需结果 | 失败时暂停的依赖 |
|---|---|---|---|---|
| 入口与返回 | T-003 | 抽屉进出百宝箱 | 原生返回回总览 | QA |
| 九个工具页回归 | T-003 | 各工具进出 | 全部可达 | QA |
| 注释与需求侧文件 | T-003 | grep + 授权写入 | 清零或清单产出 | — |

- 风险 / 审查维度：低。
- 视觉依据：N/A（无视觉改动）。
- 可写路径：`pages/kit/**`（仅核对发现的必要修正）、`utils/kit.js` 注释；`docs/requirements/kit/prototypes/core.js` 需授权。
- 集成 / Git 负责人：主理人指定唯一提交人。

## 就绪与切片验收

- 切片结果：百宝箱在新 IA 下完整可达；kit 待②清理项全部收口。
- 状态：pending
- blockers：T-003 完成；需求侧文件写入授权（仅第 4 条受影响，前 3 条可先行）。
- 就绪条件：T-003 COMPLETE。
- 首条验证：抽屉进百宝箱返回链路。
- 本批收口：回归记录 + grep 证据。
- 业务回链：kit handoff 待②项 → 本任务 + T-project-001。
- 新增支撑设施 / 重构例外：不适用。
