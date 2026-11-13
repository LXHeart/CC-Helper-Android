# T-project-005 杂项清理：app.wxss 衬线选择器组、i18n 死键、注释旧称谓（mini-frontend）

周期：DEV-project-20261113-01　输入基线：同前　代码基线：T-project-003 产出
派发上下文：主理人派发简报 + 本文件；设计依据 `../architecture.md` §3.7、§8。

依赖：T-project-003（工具箱页删除后死键才成立）；T-project-004（settings 命名空间重写后）　关联：D-179①、D-180（界内部分）、D-185（i18n `toolCountdown`）、D-187（i18n setDefault 族）；project F-01 D6（工具名无衬线）　契约：无　估计文件：`app.wxss`、`i18n/index.js`、`miniprogram/**/*.{js,wxml,wxss}` 注释（只注释文字）

## 任务目标

清理三族死代码与过时表述，全部以 grep 零命中或逐键引用核对为证：1) `app.wxss:99` 衬线选择器组中的死选择器；2) 工具箱页 / 评分环 / 默认工具 / 倒计时随架构切换产生的 i18n 死键；3) miniprogram 注释内旧称谓（D-180 界内）。

## 实现要求

- **范围（要改）**
  1. `miniprogram/app.wxss:93-102`：从选择器组移除 `.brand-mark`、`.tool-name`（基线实测仅 `pages/tools/index.wxml:19/:64` 使用，该页已删）与 `.hero-score`（基线 wxml/js 已零引用的死选择器）；`.h1/.h2/.h3` 先 grep 引用再决定去留；保留注释。若总览抽屉的模块名样式需要规格，按 design-tokens §5.5（D-179①：36rpx 无衬线）在总览页 wxss 内实现，不动全局组。
  2. `miniprogram/i18n/index.js` 死键清理，逐键 grep 零引用才删：`tools` 命名空间中被总览复用的键保留、其余删除（`setDefault` / `cancelDefault` / `hint` / `brandMark` 等）；`toast.setDefault` / `toast.cancelDefault`（`:1278-1279`）；`toolCountdown`（D-185）；`backToTools`（`:757`）；`tab` 命名空间的 `overview` 键（底栏组件 overview 分支已删）。删除前核对 minicheck / mutation 是否逐字断言该键（`tools.hint` 已在 T-003 处置；其余以实跑为准）。
  3. 注释旧称谓（D-180 界内，miniprogram 注释）：以需求侧 TERM-01 称谓口径为准确认现行称谓（首步定位 TERM-01 表），逐文件清理「工具箱页」类旧称谓（如 `i18n/index.js:42-56`、`utils/kit.js`、`utils/weight.js` 注释等，以 grep 结果为准）。**只改注释文字，不改任何代码行**；某行注释同时是闸门 / 变异锚点时优先绕开，不能绕开的列清单报主理人（D-180 纪律）。
- **范围（不做）**：`docs/requirements/kit/prototypes/core.js:15/:243`（归 T-kit-001）；需求文档内称谓（需求侧）。
- **依据**：architecture.md §3.7 与 §8；D-179 / D-180 / D-185 / D-187。
- **约束**：零行为变化——`npm test` 与轻量六闸在清理前后都必须绿；键删除与注释修改逐项入回执清单。
- **执行段**：①app.wxss → ②i18n 死键（逐键核对）→ ③注释称谓（grep 分批）→ ④全量回归。

## 完成标准

- [ ] 删除项清单（键 / 选择器 / 注释行）+ 逐项引用核对证据入回执
- [ ] `npm test` + 轻量六闸前后均绿
- [ ] grep：`toolCountdown|setDefault|cancelDefault|backToTools` 在 `miniprogram/` 零命中
- [ ] 回传：清单、基线、绕开的锚点清单（如有）

## 给主理人的回执栏

{实际完成状态 / 保留键及理由 / 绕开锚点清单}

## 模块验证与协作边界

| 模块 / 切片 | 前置依赖 | 适用命令 | 必需结果 | 失败时暂停的依赖 |
|---|---|---|---|---|
| 样式清理 | T-003 | `npm run check:miniprogram` 等 | 绿，无裸色断言新增红 | — |
| i18n 死键 | T-003/004 | `npm test` + 轻量闸 | 绿 | — |
| 注释称谓 | TERM-01 定位 | 轻量闸 | 绿；绕开项已报 | — |

- 风险 / 审查维度：低；唯一注意点是误删仍被引用的键（靠逐键 grep 防）。
- 视觉依据：N/A（死代码清理）。
- 可写路径：`miniprogram/app.wxss`、`miniprogram/i18n/index.js`、`miniprogram/**` 注释行；`tools/` 仅锚失配时按实跑处置。
- 集成 / Git 负责人：主理人指定唯一提交人。

## 就绪与切片验收

- 切片结果：仓库无工具箱时代死键 / 死选择器 / 旧称谓注释。
- 状态：pending
- blockers：T-003 / T-004 完成；TERM-01 称谓表定位。
- 就绪条件：上述解除。
- 首条验证：`.hero-score` 引用 grep 为零的输出。
- 本批收口：全量回归绿后并入收口批（T-project-006 前或并行，写入不冲突时）。
- 业务回链：D-179① / D-180 界内 / D-185 清理收口。
- 新增支撑设施 / 重构例外：不适用。
