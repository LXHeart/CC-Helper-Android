# T-project-001 defaultTool 全链移除与 schema v4→v5（L1 + 存储层 + 原子同步链）（mini-frontend，跨原型 / 需求 / 闸门区）

周期：DEV-project-20261113-01　输入基线：六模块需求 2026-11-06-3 / 原型 2026-11-06-4 修订1　代码基线：commit `1a00e72`
派发上下文：主理人派发简报 + 本文件；设计依据 `../architecture.md` §3.6 / §3.7、`../data-model.md` §2.1 / §5。

依赖：无（本周期首个任务；不依赖 AS-1 裁定）　关联：D-185、D-187；expiry prd §7.5 / §14.5.1、expiry F-07 迁移表；kit handoff「defaultable 清理」　契约：IF-project-04（待办信封冻结，本任务不触碰）　估计文件：生产 7（`utils/core.js`、`utils/storage.js`、`utils/kit.js`、`utils/weight.js`、`app.js`、`pages/tools/index.js`、`pages/tools/index.wxml`）+ 测试约 12 + 跨区 6（`prototype/core.js`、`prototype/index.html`、`docs/requirements/expiry/prd.md`、`tools/selfcheck.js`、`tools/minicheck.js`、`tools/mutation-check.js`）

## 任务目标

1. `defaultTool` / `defaultable` / `resolveDefaultTool` 从 L1、存储层、app.js 与工具箱页全部移除；`core.TOOLS` 删 countdown 占位行。
2. 主库 schema 迁移到 v5，性质满足 data-model.md §5.2（幂等、只删一键、失败保留原数据、v4 代码可读 v5 数据）。
3. `core.js` 与原型副本、原型页面、PRD 成员表、闸门版本断言在同一任务内同步，任何时刻不留「形状变了版本号没变」或原型报错的状态。

完成后全仓可运行：冷启动仍落工具箱页（旧 IA 过渡态，T-project-003 才切换），工具箱页不再有「设为默认 / 取消默认」与倒计时占位卡。

## 实现要求

- **范围（要改）**
  1. `miniprogram/utils/core.js`：删 `TOOLS` 的 countdown 行（`:58-63` 内）；删 `resolveDefaultTool`（定义 `:71`、导出 `:1129`）；`DEFAULTS` 删 `defaultTool`（`:205`）、`schemaVersion` 改 5；清理文件头与 `:29-38` 的旧注释及 `exportPayload()` 处「恰好 10 键」过时注释。`exportPayload()` 键集不动。
  2. `miniprogram/utils/storage.js`：`load()` 白名单收窄为 14 键（现 `:167-172`），返回值删 `rawDefaultTool`；损坏分支 fresh 对象（`:188-189`）与 `clearAll()` 重置对象（`:574`）改为同一份 14 键——后者同时补上现缺的 `ledgerEntries`；`migrate()` 追加 `v < 5` 段。
  3. `miniprogram/app.js`：删脏 defaultTool 写回（`:84-94`）与落点分流（`:102-104`）。过渡期落点恒为工具箱页，`:135` 的启动跳转段随之成为空操作，一并删除。
  4. `miniprogram/utils/kit.js`（`:21`、`:38`）、`utils/weight.js`（`:77`、`:87`）：`defaultable` 标记与相关注释清理。
  5. `miniprogram/pages/tools/index.js` 与 `index.wxml`——**最小手术，只删不重构**（该页在 T-project-003 整页删除）：`:227` 对 `core.resolveDefaultTool` 的调用；卡片数据里的 `isDefault` / `defaultable` / `setLabel` / `cancelLabel`（`:240-251`、`:278-288`、`:310-320`）；`onSetDefault` / `onCancelDefault`（`:433-460`）；wxml `:68`、`:80-81`；分组表与身份色表中的 countdown 项。不处理该页 `tools.hint` 文案（过渡态已知失真，随页删除）。
  6. `prototype/core.js`：与生产 `core.js` 逐字节一致。
  7. `prototype/index.html`：`:5225` `window.__APP__` 对象里删 `resolveDefaultTool`；`:2749-2788` 原型 migrate 补 `v < 5` 段。
  8. `docs/requirements/expiry/prd.md`：§14.5.1 成员表删 `resolveDefaultTool` 行（`:3244` 附近）；`:3141` 一带的函数数 / 成员总数随之更新。只改这两处事实性数字与表行。
  9. 闸门随批重锚：`tools/selfcheck.js` 8 处 `schemaVersion === 4`（`:982`、`:1761`、`:1815`、`:1839`、`:2386`、`:9232`、`:9274`、`:9428`）；`tools/minicheck.js` `:455`（core 导出集合）、`:516`（L1 覆盖口径中的「默认工具容错」组）、`:684`（migrate 真跑改为到 v5、根对象 14 键）、`:860`（冷启动落点由 defaultTool 决定）、`:5853`（DoD 107 defaultable）；`tools/mutation-check.js` 中锚在上述生产文件被删语句上的项（含 M178 / M185 / M186）。其余因本任务变红的断言以实跑结果为准，逐项记录处置（重锚或退役）与理由，重锚不弱化守卫意图。
  10. 测试改写：`export-default-tool.test.js`（`resolveDefaultTool` 五用例 `:157-187` 删；`:194` `TOOLS.length` 4→3；`:197` countdown 断言删；`:204`「导出不含 defaultTool」保留）；`kit.test.js`（`:49` 删；`:53`、`:677`、`:883` 的 `TOOLS.length` 4→3 及其注释）；`_page-helpers.js:146`、`alerts-muted-dnd.test.js:69`、`alerts.test.js:49`、`clear-results.test.js:92`、`expiry.test.js:17`、`storage-queue.test.js:109`、`storage.test.js`（`:67`、`:226`、`:270-286`）、`todo.test.js:607` 的受牵连行；`format-calendar.test.js:79`（遍历 `core.TOOLS`）与 `weight.test.js`（是否断言 `WT_TOOL.defaultable`）先核对再处置。
- **范围（不做）**：工具箱页整页删除与 app.json IA（T-project-003）；`exportBackup` 与 `clearAll` 的待办键扩展（T-project-002）；i18n 中 `setDefault` / `cancelDefault` / `toolCountdown` 等死键（T-project-005）；`tools/l2-smoke.js`（T-project-006）。
- **依据**：data-model.md §2.1（14 键清单）、§5（迁移性质与用例 M1~M8）；expiry prd §7.5；architecture.md §3.6。
- **约束**：不引入新依赖；迁移只删 `defaultTool` 一个键；白名单收窄与 `migrate()` 新段两者都要；不为过闸修改生产行为。
- **阅读范围**：`utils/core.js` 的 TOOLS / DEFAULTS / exportPayload / module.exports 段；`utils/storage.js` 全文；`app.js` 全文；`pages/tools/index.js` `:220-330`、`:400-464`；data-model.md 全文。
- **执行段**（单席串行，每段落盘后再进下一段）
  1. 首步核对并回报：`format-calendar.test.js:79` 与 `weight.test.js` 的相关断言；基线 `npm test` 用例数。
  2. **先写红例**：data-model.md §5.3 的 M1、M3、M4、M8 在基线代码上应为红；M2、M5、M6、M7 为新用例。运行并保存红例输出。
  3. `core.js` + `prototype/core.js` + 原型两处 + PRD 成员表（同段完成，保证逐字节与成员对账同时成立）。
  4. `storage.js` 四处 + `app.js` + `kit.js` / `weight.js` + 工具箱页最小手术。
  5. 受牵连测试改写；M1~M8 全绿。
  6. 闸门重锚；轻量六闸逐个跑绿。
  7. grep 留证。
- **公共层使用**：沿用 `enqueueWrite` 写队列与既有测试 helper，不新建。

## 完成标准

- [ ] 承诺范围完整，无占位或未实现 TODO
- [ ] M1~M8 红例输出与绿例输出均留证（路径入回执）
- [ ] `npm test` 全绿；`node tools/selfcheck.js`、`node tools/dod_coverage_check.js`、`node tools/minicheck.js`、`node tools/mutation-precheck.js`、`node tools/verify-optimize.js`、`node tools/docnums.js` 逐个跑绿
- [ ] grep `defaultTool|defaultable|resolveDefaultTool|rawDefaultTool|onSetDefault|onCancelDefault` 在 `miniprogram/`（除 `i18n/`）与 `prototype/` 零命中；唯一允许例外是 `storage.migrate()` 内删旧键的字面量，回执中点名
- [ ] 开发者工具内冷启动一次：落工具箱页、卡片可进、无设默认按钮、无倒计时卡、控制台无报错（工具不可用则标「接线未验证」）
- [ ] 回传：文件清单、M1~M8 红绿证据路径、输入与产出代码基线、闸门处置清单（每项：原断言 → 重锚 / 退役 → 理由）
- [ ] 开发自查不代替 WF3 三审与 QA 复跑

## 给主理人的回执栏

{实际完成状态 / 偏差 / M1~M8 红绿对照 / 闸门处置清单 / 移交 T-project-002 的注意事项}

## 模块验证与协作边界

| 模块 / 切片 | 前置依赖 | 适用命令 / 操作 | 必需结果 / 证据 | 失败时暂停的依赖 |
|---|---|---|---|---|
| 迁移用例 M1~M8 | 无 | `npm test` | 先红后绿两份输出，存 `docs/development/project/tests/DEV-project-20261113-01/` | T-project-002 及全部后续 |
| 轻量六闸 | 本任务全部改动 | 上列六条命令逐个串行 | 全绿 | 全部后续 |
| 原型可运行 | 第 3 段完成 | 浏览器打开 `prototype/index.html`，进总览与任一模块 | 控制台无 ReferenceError | 原型侧闸门 |
| 过渡 IA 冒烟 | 第 4 段完成 | 微信开发者工具冷启动 | 见完成标准第 5 条 | T-project-003 |

全量 `node tools/mutation-check.js`（约数小时）与 `npm run check:l2` 属重型，不在本任务执行；本机同一时间只跑一个重型任务。

- 风险 / 审查维度：用户本机数据迁移（标准偏高防：WF3 正确性 / 安全 / 测试有效性三审 + 评审官）；跨区原子写入。
- 视觉依据：N/A（逻辑与存储层；工具箱页仅删元素，且该页即将退役）。
- 可写路径：`miniprogram/utils/{core,storage,kit,weight}.js`、`miniprogram/app.js`、`miniprogram/pages/tools/index.{js,wxml}`、`miniprogram/tests/`、`prototype/core.js`、`prototype/index.html`、`docs/requirements/expiry/prd.md`（仅上述两处）、`tools/{selfcheck,minicheck,mutation-check}.js`。**`prototype/`、`docs/requirements/`、`tools/` 的写入须主理人授权并指定本席为唯一写入者**；未获授权则整任务 BLOCKED——不得只做 `miniprogram/` 半边。
- 集成 / Git 负责人：主理人指定的唯一提交人；本任务一个提交。

## 就绪与切片验收

- 切片结果：用户既有 v4 数据经新代码读取后业务数据完整；默认工具语义消失；原型与闸门同步。
- 状态：pending
- blockers：跨区写入授权（architecture.md §8-3）。
- 就绪条件：授权到位；工作区干净且基于 `1a00e72`。
- 首条验证：M1 在基线代码上的红例输出。
- 本批收口：`npm test` + 轻量六闸全绿 → 移交 T-project-002；迁移用例交 QA 独立复跑。
- 业务回链：expiry F-07 迁移部分 → M1~M8 证据；备份与清空部分待 T-project-002 / T-project-004；F-07 整体不因本任务关闭。
- 支撑批次返回点：本任务解锁全部后续任务所依赖的 L1 形状。
- 新增支撑设施：无。重构例外：不适用。
