# T-project-004 统一应用设置中心（mini-frontend）

周期：DEV-project-20261113-01　输入基线：同前　代码基线：T-project-003 产出
派发上下文：主理人派发简报 + 本文件；设计依据 `../architecture.md` §3.5、§3.9（IF-project-01/02/03）。

依赖：T-project-002（存储侧）、T-project-003（普通页身份与导航机制）　关联：D-167、D-208、D-210；project A34 / A35；expiry F-05（分组与 AC-10~13）、F-07（AC-12~14）；ledger F-06、weight F-07、todo F-07 / F-08 的入口与返程条款　契约：IF-project-01（调用方）、IF-project-02（实现方）、IF-project-03（调用方）　估计文件：`pages/settings/` 四件套（重写）、`pages/ledger/settings.{js,wxml}`、`pages/weight/settings.{js,wxml}`（子页化）、`pages/ledger/index.js:285`、`pages/weight/index.js:305`（入口改向）、`i18n/index.js`（settings 命名空间）、`tools/{minicheck,mutation-check}.js`

## 任务目标

`pages/settings/index` 成为按模块分组的统一设置中心：各模块入口直达对应分组；共用识别、隐私、全量数据只此一份；记账 / 瘦了么业务设置保留为中心子页；从任意来源页进入并返回后，来源页的筛选 / tab / 滚动 / 草稿原样；全量备份 12 键、全量清空覆盖四模块并如实报告结果。

## 实现要求

- **范围（要改）**
  1. `pages/settings/` 重写为分组中心（原型 `mp-app-settings`，`prototype/index.html:3926-3995`）：分组 chips（保质期 / 记账 / 待办 / 瘦了么 / 通用）+ `?focus=` 直达（IF-project-02：未知值落默认组）。保质期组收纳现页全部 expiry 项（提醒 / 阈值 / 免打扰 / 连续录入 / 分类入口）；通用组收纳识别密钥 / 使用数据 / 隐私 / 关于 / 数据。
  2. 待办分组（D-167，view-id 语义 `mp-todo-export`）：条数行（「本机有 N 条待办（M 条已完成）」，`todoStore.loadState()` 四态）+「导出待办 JSON」行（`navigateTo /pages/todo/export`）+「清空待办」（二次确认，调 `todoStore.clear()` 及会话态失效——会话草稿 / 语音临时态 / 撤销上下文的清理挂接点按 todo F-07「清空粒度」行；与全量清空的文案必须区分范围）。
  3. 通用·数据组：导出改调 `storage.exportBackup()`（成功 / 失败提示按其返回形态）；清空全部改调扩展后的 `storage.clearAll()`，确认文案明示覆盖 expiry / ledger / todo / weight / 共享密钥 / 临时态；成功后留在中心显示完成状态（原型 `settings-complete`）；存在 `failures` 时不显示完成状态而显示失败明细与重试。
  4. 业务子页化：中心记账组 / 瘦了么组各加一行进入 `pages/ledger/settings`、`pages/weight/settings`；两子页删除「去应用设置」三处入口（`ledger/settings.js:88`、`weight/settings.js:228`、`:234`——T-003 过渡期已改为 `navigateTo ?focus=common`，本任务删除整行）；子页只保留业务项。
  5. 模块设置入口改向：`pages/ledger/index.js:285`、`pages/weight/index.js:305` 由直达业务子页改为 `navigateTo /pages/settings/index?focus={ledger|weight}`；待办首页设置入口按钮由 T-todo-001 加（中心侧本任务即可用 URL 直达验证）；保质期入口（底栏「设置」键、`pages/add/index.js:920` 的 `focus=common`）T-003 已接好，本任务核对生效。
  6. **保真红线**：导出按钮即隐私同意按钮（`<button open-type="agreePrivacyAuthorization" id="agree-btn" bindagreeprivacyauthorization=…>`）；「目前只能导出、暂不支持导回」提示；示例数据入口仅 develop / trial；读盘失败态排在 loading 之后、内容之前、不复用空态文案；页面层零中文、零裸色、热区 ≥ 44px。
  7. 闸门重锚：锚在 `pages/settings/*` 与两业务子页的 minicheck / mutation 项，实跑为准。
- **范围（不做）**：`pages/todo/export` 页内改造（T-todo-001）；expiry 组各项的既有行为（仅搬运分组，不调逻辑）；`i18n` 死键清理（T-project-005）。
- **依据**：expiry F-05 全文（分组表、AC-10~13、反例「不能显示保质期底栏」）；todo F-07「入口 / 应用设置来源与数据动作」段；ledger F-06、weight F-07 的设置条款；原型 `:3926-4190`。
- **约束**：不建来源序列化机制（方案 A 下恢复靠页面栈保活）；不新增 utils 文件；错误态不给成功反馈。
- **阅读范围**：`pages/settings/index.{js,wxml}` 现状全文；`pages/ledger/settings.js`、`pages/weight/settings.js`；architecture.md §3.5；todo F-07 / expiry F-05 / F-07；原型 `mp-app-settings` 段。
- **执行段**：①分组骨架与 focus 直达（先保 expiry 组功能不丢）→ ②待办分组 + 数据组换新函数 → ③业务子页化与入口改向 → ④返程冒烟 + 视觉对照 → ⑤闸门重锚。

## 完成标准

- [ ] 来源返回冒烟通过：从待办列表（带筛选 / 滚动 / 草稿）→ 中心待办组 → 导出取消 → 返回，状态原样且无保质期首页（A34 / todo F-07-AC-09/12）；记账 / 瘦了么同型各一条
- [ ] 全量备份导出的 JSON 为 12 键且 `todo` 键与待办存储同构（自查）；全量清空后 expiry / ledger / todo / weight 真空态、密钥已清、中心显示完成状态（expiry F-07-AC-12~14 自查）
- [ ] 隐私同意按钮机制在重写后仍生效（点击导出触发授权流一次）
- [ ] `npm test` + 轻量六闸绿；视觉对照记录
- [ ] 回传：文件清单、冒烟记录、`exportBackup` 错误形态的实际处理说明

## 给主理人的回执栏

{实际完成状态 / 偏差 / 仍未验证项 / 移交模块任务的注意事项（含 focus 参数最终值表）}

## 模块验证与协作边界

| 模块 / 切片 | 前置依赖 | 适用操作 | 必需结果 | 失败时暂停的依赖 |
|---|---|---|---|---|
| focus 直达 | T-003 | 五个 focus 值 + 一个未知值 | 均落对应分组，未知值落默认 | 模块任务入口验证 |
| 来源返回 | T-003 | 三模块各一条带状态往返 | 状态原样、无误跳 | 模块任务 AC 验收 |
| 全量数据 | T-002 | 备份 / 清空 / 失败分支 | 12 键备份；清空结果如实 | QA F-07-AC-12~14 |
| 业务子页 | 本任务 | 中心 → 子页 → 返回 | 回中心对应分组位置 | 模块任务 |

- 风险 / 审查维度：隐私授权流（安全审查关注）；清空范围正确性；来源恢复。
- 视觉依据：原型 `mp-app-settings` / `mp-todo-export` 视图 + design-tokens；375×812 与 390×844 截图。
- 可写路径：`pages/settings/*`、`pages/ledger/settings.*`、`pages/weight/settings.*`、`pages/ledger/index.js`（仅 :285 行）、`pages/weight/index.js`（仅 :305 行）、`i18n/index.js`（settings 命名空间，排队写入）；`tools/` 仅锚失配项。
- 集成 / Git 负责人：主理人指定唯一提交人。

## 就绪与切片验收

- 切片结果：A34 / A35 与 F-05-AC-10~13 的中心侧成立；模块任务剩余各自的模块内行为。
- 状态：blocked
- blockers：T-project-002、T-project-003 完成；AS-1（经 T-003）。
- 就绪条件：存储侧函数与导航机制就绪。
- 首条验证：`?focus=todo` 直达待办分组（骨架期即可验）。
- 本批收口：来源返回与全量数据冒烟绿 → 解锁批 3 全部模块任务。
- 业务回链：expiry F-05 / F-07（中心侧）→ 本任务；A34 / A35 → 本任务 + 模块任务入口；模块侧 AC 待各模块任务与 QA。
- 新增支撑设施：无。重构例外：不适用。
