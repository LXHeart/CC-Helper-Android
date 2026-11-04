# todo（待办）· 当前视觉方向

> 最小有据版（迁移方案 §2.2 #34 / §4.4）：todo 无模块级独立方向，本文只登记「沿用项目方向」的依据、todo 的画面规则与两端落实现状；项目方向的完整论述见 `docs/requirements/project/prototypes/design-direction.md`（批 C 已落位）。

适用模块/终端：todo（待办）小程序 5 页（`miniprogram/pages/todo/`：index / add / capture / detail / export）与模块展示型原型（本目录 `prototype.html`——D-188 · 2026-11-04-1 已退役 git rm，视图并入仓库根 `prototype/index.html` 容器 `#pg-todo`；并入前为模块唯一入口 v1.1，8 个 view-id）。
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

- 代表页面：原型入口 = 仓库根 `prototype/index.html`（D-188 · 2026-11-04-1 并入，容器 `#pg-todo`；本目录 `prototype.html` 已退役 git rm；8 个 view-id：`mp-toolbox` / `mp-todo-list` / `mp-todo-empty` / `mp-todo-add` / `mp-todo-voice` / `mp-todo-voice-review` / `mp-todo-detail` / `mp-todo-export`，原型内视图注册表登记；代表状态 = 列表页 `mp-todo-list` 与语音核对 `mp-todo-voice-review`）；实现端 `miniprogram/pages/todo/index`。view-id ↔ 实现页面对照归 `../handoff.md`（批 B 分析师席位已落位）。
- 当前令牌：本目录 `design-tokens.md`（最小有据版：全局指针 + 实现端取色方式 + 原型端事实令牌与差距登记）。
- 当前视觉验证：**两端分记**：
  - 小程序实现端：5 页 wxss 已全部使用全局暖纸令牌字面量（2026-11-02 代码层核对，证据见令牌文档）；渲染效果未目视 → NOT-VERIFIED。
  - 原型端：**D-176 补绘已执行**（版本 2026-11-03-2，原型师；执行记录见 `../history/prototype-changes.md`）——`:root` 27 变量、`.num` 去外链与 `:root` 外字面量按映射落码，view-id 落 `data-view` 9 处。**设计师自评：通过**（见「补绘映射」节末行）；独立复核待评审官。
- 未决项及影响：是否补绘已由 D-176 关闭且已执行；剩余开放项 = 评审官独立目视（含 `.num` 系统栈真机观感）与 view-id 命名核验（R-09/R-21，锚点已落、命名沿既有登记）。历史处置讨论见 `../../history/conversations/2026-11-01-doc-migration.md` 批 B 记录。

## 补绘映射 · 2026-11-03（D-176 · VIS-01 收口）

> 依据：**D-176**（2026-11-03 用户明确选择，`../../history/decisions.md`）——todo 原型并案补绘到 r65 暖纸；同轮收口 `.num` 去 Outfit 外链换系统数字栈、view-id 补 DOM 锚点（R-09/R-21）。方向 = D-022 暖纸调性，令牌权威 = project `design-tokens.md` §2.1（71 令牌，`:root` 目标值照抄 §2.1 代码块）。执行归原型师；本节只给映射，不改任何业务结构、文案与 JS 逻辑（含 D-112「列表不展示来源标记」的展示逻辑）。

### 1. `:root` 变量映射（`prototype.html:9-23`〔并入前行锚，D-188 已退役〕，27 个，逐项无遗漏）

| 原型现值 | 暖纸目标（令牌 · 值，project §2.1） |
|---|---|
| `--bg:#F4F8F5` | `--bg` `#f5f0e8` |
| `--bg2:#EDF3EF` | `--bg2` `#efe8dc` |
| `--surface:#FFFFFF` | `--surface` `#fffdfa`（纯白只留深底白字） |
| `--primary:#3F8265` | `--primary` `#4d3045`（`#3F8265` 已是身份色 `--accent-1`，不得再当主色/文字色） |
| `--primary-deep:#2F7350` | `--primary-deep` `#3d2537` |
| `--primary-grad:linear-gradient(135deg,#3F8265,#2F7350)` | `--primary-grad` `linear-gradient(135deg,#4d3045,#3d2537)`（整串） |
| `--tag-bg:#E8F2EC` | `--tag-bg` `#e8dfe5` |
| `--label-bg:#EFF3F0` | `--label-bg` `#efe9e0` |
| `--label-fg:#4E5F57` | `--label-fg` `#6b6157` |
| `--text:#1F2D26` | `--text` `#29251f` |
| `--text-2:#3E5148` | `--text-2` `#4a443c` |
| `--text-sub:#5E6E65` | `--text-sub` `#6a635a` |
| `--hint:#4C7561` | `--hint` `#6b5a48` |
| `--danger:#C0392B` | `--danger` `#a5463d` |
| `--danger-bg:#FDEBE8` | `--danger-bg` `#f3dfd6` |
| `--warn:#96601C` | `--warn` `#7e5e34` |
| `--warn-bg:#FDF2E2` | `--warn-bg` `#f7ecdb` |
| `--ok:#2E6B4E` | `--ok` `#436d54` |
| `--ok-bg:#E8F3EC` | `--ok-bg` `#dfe8df` |
| `--line:#EEF2EF` | `--line` `#ded5c8` |
| `--line-2:#E6ECE8` | `--line-2` `#e8dfd1` |
| `--line-input:#789686` | `--line-input` `#917d6d` |
| `--r-card:20px` | `--r-lg` `20px`（改名；或保留 `--r-card` 名写 20px，值同 §2.1） |
| `--r-chip:12px` | `--r-sm` `12px`（同上） |
| `--r-pill:999px` | `--r-pill` `999px`（不变） |
| `--shadow:0 4px 18px rgba(31,58,45,.06)` | `--shadow-card-legacy` `0 4px 18px rgba(63,48,36,.06)`（整串，基色暖棕） |
| `--shadow-lg:0 18px 44px rgba(24,48,38,.16)` | `--shadow-e4` `0 16px 40px rgba(63,48,36,.10)`（大面板/浮层整串） |

（todo 无模块自有令牌；todo 实现端 5 页 wxss 亦无模块令牌，两端口径一致。）

### 2. `.num` 数字字体（D-176 子项）

- 删 `:7` Google Fonts `<link>`（Outfit 外链：离线不可靠，与全站系统字体栈方向不符）。
- `:32` `.num{font-family:"Outfit",sans-serif;…}` → `font-family:-apple-system,BlinkMacSystemFont,"PingFang SC","Helvetica Neue","Microsoft YaHei",sans-serif;`（= project §4.2 无衬线栈的系统部分，**零外部字体**；`font-variant-numeric:tabular-nums` **保留**——对齐 §4.1「Num 行 = 无衬线 + tabular」）。不新增字体令牌。

### 3. `:root` 之外的字面量处置（本席 grep 实测行号，绿色/冷调残留）

| 位置 | 现值 | 目标 |
|---|---|---|
| `:47` 评审面板选中钮 `#3F8265`（底与边） | 旧主色绿 | `#4d3045`（底与边同值，白字不变） |
| `:57` 手机壳投影 `rgba(20,35,28,.35)` | 绿黑 | `rgba(41,37,31,.35)`（暖墨基） |
| `:69`/`:149` appbar/保存条渐变 `rgba(244,248,245,0)` | 旧底色绿白 | `rgba(245,240,232,0)`（基色 `--bg`） |
| `:72` 圆形图标钮底 `rgba(255,255,255,.75)`、阴影 `rgba(31,58,45,.05)` | 纯白半透 / 绿影 | 底 `rgba(255,253,250,.75)`；阴影基色 `rgba(63,48,36,.05)`（`--shadow-e1` 基色） |
| `:80`/`:162` 危险/停止钮描边 `#EBC9C4` | 旧红族浅边 | `--line-danger` `#b96c5c` |
| `:125` 「今天」段底 `rgba(63,130,101,.07)` | 绿晕 | `rgba(77,48,69,.07)`（主色系浅晕） |
| `:138` 空段底 `rgba(255,255,255,.6)` | 纯白半透 | `rgba(255,253,250,.6)` |
| `:139` FAB 阴影 `rgba(47,115,80,.34)` | 绿基 | `--shadow-fab` 整串 `0 8px 20px rgba(63,48,36,.28)` |
| `:140` 撤销条底 `#22302A` | 绿墨 | `#29251f`（`--text` 值作深底） |
| `:142`/`:144` 深底动作字 `#9FD3B8` | 薄荷绿 | `#FFFFFF`（D-060：深底文字只写白字面量） |
| `:143` toast `rgba(34,48,42,.94)` | 绿墨 | `rgba(41,37,31,.94)` |
| `:167` 核对浮层遮罩 `rgba(18,30,25,.42)` | 绿墨 | `--mask-strong` `rgba(41,37,31,.42)` |
| `:176` 未填值 `#A9B3AC` | 冷绿灰 | `#6a635b`（`--text-disabled`） |
| `:193` JSON 预览框底 `#22302A` / 字 `#CDE6D8` | 绿墨 / 薄荷 | 底 `#29251f`、字 `#FFFFFF`（保留深底代码块形态，深底白字纪律） |
| 屏内纯白 `#fff`（`:78`/`:80`/`:88`/`:128`/`:162`/`:171`/`:173`/`:179`） | 纯白 | `--surface` `#fffdfa`（纯白只留深底白字） |

**不改**：手机壳/刘海 `#0d1512`（设备壳）；舞台区既有暖值（`:28` 外底 `#EDE9E2`、`.stage-info`/`.legend` 系暖棕、`:44`/`:48` 边字）与舞台 `.legend` 白底（画布外说明面板，非产品画面）；`.due.overdue{color:var(--warn)}` 逾期中性暖棕规则（换值后即 `#7e5e34`，与实现端 `index.wxss:133` 同口径）；overlay 状态机、全部文案与 JS 逻辑、class/id。

### 4. 画布与代表页面（补绘后截图目视用）

- 画布 **390×844**（手机壳已是 390×844，`:56`）。
- 代表页面/状态（3 个 view）：① `mp-todo-list`（三段分组 + 任务行 + 勾选/完成删除线 + 撤销条，验主色渐变、逾期暖棕、完成态不只靠颜色）；② `mp-todo-add`（表单行 + 重复 chips + 保存条渐变，验 `--tag-bg`/`--label-bg` 分工与 FAB/主按钮）；③ `mp-todo-voice-review`（核对浮层，验遮罩、sheet 暖纸底、heard/undrow 卡面与未填值色）。
- 同轮随 D-176 补 view-id DOM 锚点（R-09/R-21）：8 个已登记命名（`:228` 舞台行）落 `data-view` 或 `id`，舞台说明行保留。

**视觉验证：设计师自评：通过**（截图路径 `/tmp/shots-20261103/todo/`，版本 2026-11-03-2，目视人：设计师·有格调，经视觉模型逐张目视 3/3 张：暖纸底/卡面/遮罩（深暖棕半透）/阴影（暖棕）成立；保存主按钮梅子紫底白字、逾期「逾期 1 天」暖棕 `#7e5e34` 落位；`.num` 系统无衬线生效；无 `#3F8265`/冷绿残留、无乱码）；**独立复核：待评审官**。

需核对项（非阻断，交原型师/评审官；本轮未定位到具体行号，行号以 2026-11-03-2 版为准）：
1. `mp-todo-list` 截图视口内 FAB 与底部 tab 栏被撤销条遮挡（截图状态所致）——FAB 换 `--shadow-fab` 整串后的实际观感未目视，评审官走查时补看。
2. 重复徽标（「每周」）小字在浅底上观感偏弱——`--label-fg` on `--surface` 对比度令牌侧 5.01:1 达标，观感由评审官裁定，不作修项。
