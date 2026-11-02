# todo（待办）· 当前视觉方向

> 最小有据版（迁移方案 §2.2 #34 / §4.4）：todo 无模块级独立方向，本文只登记「沿用项目方向」的依据、todo 的画面规则与两端落实现状；项目方向的完整论述见 `docs/requirements/project/prototypes/design-direction.md`（批 C 落位中）。

适用模块/终端：todo（待办）小程序 5 页（`miniprogram/pages/todo/`：index / add / capture / detail / export）与模块展示型原型（本目录 `prototype.html`，唯一入口，当前 v1.1，8 个 view-id）。
当前依据：项目级视觉方向（暖纸调性，**D-022**）+ todo 需求 `../prd.md`（v0.3）。
选择状态：沿用项目级方向（D-022 适用范围=全项目视觉，todo 在覆盖内）；todo 立项（r62）起未发生模块级选向，无候选、无待选问题。
选择证据：D-022（2026-10-30，r65 整体换暖纸调性：主色梅子紫 `#4d3045` + 暖棕中性、身份色 12 个冻结；台账类型=**授权决定（待关联）**——文档转述「用户拍板」，未见原话引文，见 `../../history/decisions.md` D-022 行）。方向定位（`Editorial Monocle` × `Soft Warm` 混合、Default (Neutral Modern) 结构骨架）见 project 方向文档。

## 项目判断

- 目标用户、使用场景与主要任务：单用户的待办清单工具——手动 / 语音录入、到期管理、重复任务、应用内提醒与导出。高频短任务：想起一件事 → 快速记下 →（到期时）回来看与勾掉。
- 内容密度与首屏优先级：列表页先看到三段分组（已逾期 / 今天等 / 没定日期——「没定日期」不沉底），主操作为添加；无任务时给空态视图（`mp-todo-empty`）与下一步指引。扫描效率优先于氛围表达。
- 采用方向及适用理由：沿用项目「暖纸底 + 梅子紫主色 + 衬线标题」方向；todo 是工具箱子模块，不另立皮肤，与全站同族。
- 参考来源与实际借鉴：无 todo 专属视觉参考（模块调研为竞品**功能**调研，非画面参考）；项目级样例参照见 project 方向文档。

## 画面规则

- 布局与组件：列表页 = 三段分组 + 任务行（勾选框 + 标题 + 到期日）；录入页 = 单列表单（标题 / 日期选择器 / 重复四档 chips）；语音录入必须经**核对浮层**（根 GLOSSARY 权威名 Review Sheet）逐字段确认后才保存；详情页单卡；导出页预览 JSON。勾选框、按钮触控区 ≥44px（`../prd.md` §8 无障碍行）。
- 色彩关系：底 / 卡 / 文字 / 强调全部取项目全局暖纸令牌（令牌表唯一权威 = `docs/requirements/project/prototypes/design-tokens.md`，本文不复制）。**todo 特有语义规则：逾期提示用中性暖棕（`--warn` 系）而非危险红**（`../prd.md` §8 无障碍行，调研 T-05 支撑；实现端 `miniprogram/pages/todo/index.wxss` `.due.overdue{color:#7e5e34}`、原型 `.task .due.overdue{color:var(--warn)}` 同口径）。
- 字体层级：全局双栈（衬线标题 + 无衬线正文；数字 tabular）；todo 不另设字体规则。
- 识别特征与克制边界：无 todo 专属装饰特征；识别靠勾选框、分组、到期日等信息结构本身。信息层级规则：**列表不展示「来自语音」等来源标记**（D-112，用户明确选择·转述原话，生效·F-01/F-02）。完成态表达 = 勾选框填充 + 标题灰化加删除线（原型 `.task .tick.done` / `.task.done .t{text-decoration:line-through}`），不只靠颜色区分。
- 内容语气与状态：空态给下一步动作；逾期文案「逾期 N 天」直述；错误如实。
- 可观察质量目标：三段分组与今天边界一眼可辨；任务行在真实长度标题下不破行错位；勾选 / 5 秒撤销反馈明确；语音核对浮层的识别结果与可编辑字段对照可读。

## 当前落实

- 代表页面：原型入口本目录 `prototype.html`（8 个 view-id：`mp-toolbox` / `mp-todo-list` / `mp-todo-empty` / `mp-todo-add` / `mp-todo-voice` / `mp-todo-voice-review` / `mp-todo-detail` / `mp-todo-export`，原型内视图注册表登记；代表状态 = 列表页 `mp-todo-list` 与语音核对 `mp-todo-voice-review`）；实现端 `miniprogram/pages/todo/index`。view-id ↔ 实现页面对照归 `../handoff.md`（批 B 内分析师席位落位中）。
- 当前令牌：本目录 `design-tokens.md`（最小有据版：全局指针 + 实现端取色方式 + 原型端事实令牌与差距登记）。
- 当前视觉验证：**两端分记，均非 PASS**：
  - 小程序实现端：5 页 wxss 已全部使用全局暖纸令牌字面量（2026-11-02 代码层核对，证据见令牌文档）；渲染效果未目视 → NOT-VERIFIED。
  - 原型端：**与项目当前方向不一致**——原型屏幕内主题仍是 r62（v1.1）时点的绿色系（`:root` `--primary:#3F8265` 等 27 个变量），r65 换暖纸未覆盖模块原型（暖纸四值 `#4d3045` / `#f5f0e8` / `#fffdfa` / `#29251f` 在文件内零出现，实测见令牌文档）；仅画布外底 `body{background:#EDE9E2}` 与舞台说明区呈暖棕中性。
- 未决项及影响：todo 原型是否跟随暖纸对齐改造（含 `.num` 数字字体 Google Fonts `Outfit` 外链与全局字体栈的差距）**未获决定**——影响原型走查 / 演示观感与全站不一，不影响小程序实现端。处置登记见 `../../history/conversations/2026-11-01-doc-migration.md` 批 B 记录。
