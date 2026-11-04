# weight（瘦了么）· 当前视觉方向

> 最小有据版（迁移方案 §2.2 #40 / §4.4）：weight 无模块级独立方向，本文只登记「沿用项目方向」的依据、weight 的画面规则与两端落实现状；项目方向的完整论述见 `docs/requirements/project/prototypes/design-direction.md`（批 C 已落位）。

适用模块/终端：weight（瘦了么）小程序 7 页（`miniprogram/pages/weight/`：index / add / voice / list / detail / stats / settings）与模块展示型原型（本目录 `prototype.html`——D-188 · 2026-11-04-1 已退役 git rm，视图并入仓库根 `prototype/index.html` 容器 `#pg-weight`；并入前为模块唯一入口 v0.1，9 个视图分支 / 12 个 view-id）。
当前依据：项目级视觉方向（暖纸调性，**D-022**）+ weight 需求 `../prd.md`（v0.2 · 2026-11-03-1）。
选择状态：沿用项目级方向（D-022 适用范围=全项目视觉，weight 在覆盖内）；模块未发生 r65 之后的选向——原型在 r52 时点曾自选模块强调色（`--wt-*` 青绿系，见令牌文档），该选择早于 r65 换暖纸、未经复核，**已于 D-176（2026-11-03）裁定废除、逐用法并入项目令牌**（见下「补绘映射」§2，补绘已执行、grep `wt-` 0 残留）。
选择证据：D-022（2026-10-30，r65 整体换暖纸调性：主色梅子紫 `#4d3045` + 暖棕中性、身份色 12 个冻结；台账类型=**授权决定（待关联）**——文档转述「用户拍板」，未见原话引文，见 `../../history/decisions.md` D-022 行）。方向定位（`Editorial Monocle` × `Soft Warm` 混合）见 project 方向文档。模块立项与范围决定：D-126（立项）、D-127（六项按推荐项拍板）。

## 项目判断

- 目标用户、使用场景与主要任务：单用户的体重记录工具——手动 / 语音记体重、看趋势与目标。高频短任务：站上秤 → 记一个数（首页数字键盘或语音说一句）→ 偶尔回看 MA7 趋势与目标进度。首条记录 30 秒内可完成是明确验收目标（`../prd.md` G1）。
- 内容密度与首屏优先级：首页先看到**今日体重一个大数字**与「较上次 Δ」，其次是快捷数字键盘；趋势页先看方向（MA7 虚线）不看单点抖动；数字可读性优先于氛围表达。
- 采用方向及适用理由：沿用项目「暖纸底 + 梅子紫主色 + 衬线标题」方向；weight 是工具箱子模块，不另立皮肤，与全站同族。
- 参考来源与实际借鉴：无 weight 专属视觉参考（模块调研为痛点与竞品**功能**调研，`../research.md` 批 B 迁移落位，非画面参考）；项目级样例参照见 project 方向文档。

## 画面规则

- 布局与组件：首页 = 大数字 + Δ + 数字键盘快捷录入（原型 `.kb`）；语音页 = 大圆钮（录音）→ 转写 / 语义抽取展示 → **核对浮层 `mp-weight-voice-review` 逐字段确认后才保存**（F-03 称其为「本模块最重要的界面」，`requirements/F-03-语音记一次体重.md`:47）；趋势页 = 三件套数字卡 + 图例（**实线=每次记录、虚线=MA7**）+ BMI 色阶条（`.bmibar`，仅设身高后出现）。触控区遵循全局 ≥44px 热区约束。
- 色彩关系：底 / 卡 / 文字 / 强调全部取项目全局暖纸令牌（令牌表唯一权威 = `docs/requirements/project/prototypes/design-tokens.md`，本文不复制）。**weight 特有语义纪律：BMI 分级只用中性色阶 + 说明文案，禁止「超重 / 肥胖 / 偏瘦」等评价性标签**（`../prd.md` §6.5 B5.7、F-04 `F04-B8`；口径即「BMI 是筛查指标，不是诊断结论」，模块原型 CHANGELOG v0.1 趋势节）——BMI 五档用全局 `--band-1..5` 序列（实现端 `stats.wxss:54-64`），**不与状态色（ok/warn/danger）混用**。瘦了么身份色（全局 `--accent-3`，冻结）只用于工具箱入口卡识别（`miniprogram/pages/tools/index.wxss:153` `.accent-weight`），不进模块内部 7 页、不进任何文字通道。
- 字体层级：全局双栈（衬线标题 + 无衬线正文）；体重 / 统计数字走 `.num` 类 tabular-nums（`miniprogram/app.wxss:104`；原型 `.num` 为系统等宽栈，见令牌文档）。
- 识别特征与克制边界：无 weight 专属装饰特征；识别靠信息结构本身——首页大数字、数字键盘、「听到：135 斤 → 记为 67.5 公斤」的显式换算对照（F03-B7）、MA7 实 / 虚线图例。
- 内容语气与状态：换算过程显式展示、不静默折算；无身高时 BMI 区块**整块不显示**（不显示「—」，B5.6）；错误与识别失败如实说明并给手动出口。
- 可观察质量目标：首页大数字一眼可读、Δ 方向（变轻为负）不歧义；数字键盘录入路径 ≤30 秒完成首条；核对浮层「听到的说法 vs 换算后」两行对照可读；BMI 色阶条 + 刻度针位置与数值一致。

## 当前落实

- 代表页面：原型入口 = 仓库根 `prototype/index.html`（D-188 · 2026-11-04-1 并入，容器 `#pg-weight`；本目录 `prototype.html` 已退役 git rm；12 个 view-id：`mp-toolbox` / `mp-weight-home` / `mp-weight-empty` / `mp-weight-add` / `mp-weight-unit-picker` / `mp-weight-voice` / `mp-weight-voice-review` / `mp-weight-list` / `mp-weight-entry-detail` / `mp-weight-stats` / `mp-weight-target` / `mp-weight-settings`，各 F 文档「原型映射」行登记；代表状态 = 首页 `mp-weight-home` 与语音核对浮层 `mp-weight-voice-review`）；实现端 `miniprogram/pages/weight/index`、`voice`。view-id ↔ 实现页面对照归 `../handoff.md`（批 B 分析师席位已落位）。
- 当前令牌：本目录 `design-tokens.md`（最小有据版：全局指针 + 实现端取色方式 + 原型端事实令牌与差距登记）。
- 当前视觉验证：**两端分记**：
  - 小程序实现端：7 页 wxss 已全部使用全局暖纸令牌字面量（2026-11-02 代码层核对，证据见令牌文档）；渲染效果未目视 → NOT-VERIFIED。
  - 原型端：**D-176 补绘已执行**（版本 2026-11-03-2，原型师；执行记录见 `../history/prototype-changes.md`）——27 变量、`--wt-*` 废除逐用法改写、BMI 五停、SVG 图表色与舞台暖化按映射落码，view-id 落 `data-view` 17 处。**设计师自评：通过**（见「补绘映射」节末行）；独立复核待评审官。
- 未决项及影响：
  1. ✅ **是否补绘已决且已执行（D-176）**；剩余开放项 = 评审官独立目视、BMI 条形态是否对齐生产「色块+数值」（留走查轮）、view-id 命名核验（R-21，锚点已落）。历史处置讨论见 `../../history/conversations/2026-11-01-doc-migration.md` 批 B 记录。
  2. （非视觉，指针）取整口径已收口：**D-164（2026-11-03 用户拍板）取整 = 四舍五入**到 0.1 kg，替代 D-005 的「待用户拍板」默认；原型 `roundToTenth` 与 `tools/unit-assert.js` 原即四舍五入、无需改动，不涉色彩 / 排版；登记归 `../handoff.md`「取整口径」专节与 WORKING-CONTEXT（MIG-Q3 已关闭）。（2026-11-03 分析席代改本行陈旧指针，评审 R-21；本条已非未决，视觉走查轮可移出本列表）

## 补绘映射 · 2026-11-03（D-176 · VIS-01 / R-22 收口）

> 依据：**D-176**（2026-11-03 用户明确选择，`../../history/decisions.md`）——weight 原型并案补绘到 r65 暖纸；同轮收口 `--wt-*` 映射或废除（本席裁定：**废除**，见 §2）与 BMI 条换 `--band-*`（见 §3）。方向 = D-022 暖纸调性，令牌权威 = project `design-tokens.md` §2.1（71 令牌，`:root` 目标值照抄 §2.1 代码块）。执行归原型师；本节只给映射，不改任何业务结构、文案与 JS 逻辑。

### 1. `:root` 变量映射（`prototype.html:24-37`〔并入前行锚，D-188 已退役〕，27 个全局变量，逐项无遗漏）

| 原型现值 | 暖纸目标（令牌 · 值，project §2.1） |
|---|---|
| `--bg:#F3F6FA`（冷灰蓝底） | `--bg` `#f5f0e8` |
| `--bg2:#E9EFF6` | `--bg2` `#efe8dc` |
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

### 2. `--wt-*` 三令牌处置（R-22 收口）：**废除，逐用法并入项目令牌**

- **裁定**：`:43` 的 `--wt-accent:#2F7D74` / `--wt-accent-bg:#E4F1EF` / `--wt-accent-deep:#245F58` **删除变量声明，引用处改写为 project §2.1 令牌名**（原型端可直接 `var(--primary)` 等）。不采用「保留变量名只换值」。
- **依据**：① 全局约束「令牌个数 71 不增不减、模块不新建别名令牌」（D-058 同源纪律）——保留 `--wt-*` 名即模块别名令牌；② 实现端 7 页 wxss **未落任何模块变量**，模块内强调一律全局主色 `#4d3045` 字面量（weight design-tokens 登记），两端一致要求原型直接引用全局令牌；③ 青绿系为 r52 时点自选、早于 r65、未经复核（评审 R-22）。
- **逐用法映射**（本席 grep 实测行号；usage 计数与令牌文档「16 / 5 / 7 处」登记一致）：

| 用法（行号） | 现值 | 目标 |
|---|---|---|
| 实底主操作 / 图表主线：`.btn:120`、`.kb .save:186`、`.mic:215`、`.progress i:173`、图例点 `:1227`、趋势线与点 `:1298`/`:1309`、spark 折线 `:696`、首页「查看趋势 / 全部 ›」`:657`/`:661` | `--wt-accent` `#2F7D74` | `--primary` `#4d3045`（生产同位：`stats.js:326/:336`、`index.js:282/:290` 均为 `#4d3045`） |
| `.hero:154` 渐变与 `:155` 阴影 | `linear-gradient(160deg,var(--wt-accent),var(--wt-accent-deep))`；`rgba(47,125,116,.28)` | `linear-gradient(160deg,#4d3045,#3d2537)`（角度保留，色停 = `--primary-grad` 两值）；阴影基色 `rgba(63,48,36,.28)`（`--shadow-fab` 基色） |
| 文字通道：`.nav .act:107`、`.seg button.on:148`、`.tabbar button.on:262` | `--wt-accent` / `--wt-accent-deep` | `--primary-deep` `#3d2537`（主色文字深档） |
| `.chip:128` | 底 `--wt-accent-bg`、字 `--wt-accent-deep` | 底 `--tag-bg` `#e8dfe5`、字 `--primary-deep` `#3d2537`（todo `.pill.tag` 同款配对） |
| `.btn.ghost:122`、`.tcard .go:271` | 字与边 `--wt-accent` | 字 `--primary-deep`、边 `--line-input` `#917d6d`（受管描边；todo `.btn-ghost` 同款） |
| 语音示例 / 换算说明：`.example:220`、`.example .s1:222`、`.conv:231` | 底 `--wt-accent-bg`、字 `--wt-accent-deep` | 底 `--tag-bg` `#e8dfe5`、字 `--primary-deep` `#3d2537`（生产 `voice.wxss:11-12` 示例卡即此对） |
| `.src.v:242` 来源小字 | `--wt-accent` | `--text-sub` `#6a635a`（生产 `list.wxss:26` 来源行同值） |
| `.tcard .ic:267` 工具卡图标底 | `--wt-accent-bg` | `--accent-bg-3` `#E9E9F1` **+ 1px `--accent-3` `#2B2B82` 描边**（project §10.8；瘦了么身份色 = `--accent-3` 冻结值）；`.tcard.planned .ic:268` `#EFF2F5` → `--accent-planned-bg` `#F1F5F2` |
| `.hero` 白字 `opacity .85/.9`（`:157`/`:159`/`:160`） | 半透明白 | 纯 `#FFFFFF`，层级靠字号/字重（D-060 深底只写白字字面量、D-067 不用 opacity 弱化） |

### 3. BMI 色阶条（D-176 子项）：冷调三停 → `--band-1..5` 五停

- `:253` `.bmibar` 底 `linear-gradient(90deg,#DCE6F2,#E8F1E9,#F2EBDC)`（冷三停）→ **`linear-gradient(90deg,#f2ece3,#e5dccf,#d5c8b6,#c2b19b,#a8997f)`**（`--band-1..5` 五停；五值 = 生产 `stats.wxss:58-62` `.band-0..4` 的字面量）。
- `:254` 刻度针 `.bmibar i` 底 `--wt-accent-deep` → `#29251f`（`--text` 墨色针，中性阶上可辨）。
- 形态说明：生产形态是「当前档 28rpx 色块 + 数值区间」（`.bmi-band`/`.band-N`，无渐变条）；原型连续条 + 针**保留、只换色**（D-176 只补绘，不改结构）；两种形态是否对齐留补绘后走查轮再议。中性纪律（B5.7「只有深浅、没有好坏」）两端同守。

### 4. 趋势页 SVG 图表色（对齐生产 `stats.js` / `stats.wxss`）

| 位置 | 现值 | 目标 |
|---|---|---|
| `:1298`/`:1309` 折线与数据点 | `#2F7D74` | `#4d3045`（生产 `stats.js:326/:336`） |
| `:1228`/`:1303` MA7 虚线与图例 | `#9AA7B4` | `#cdc2b4`（`--chart-art`；与主色线可区分） |
| `:1290` 网格线 | `#EEF2EF` | `#ded5c8`（`--line`；生产 `stats.js:315`） |
| `:1291`/`:1295`/`:1305` 轴刻度与标签 | `#8A97A3` | `#6a635a`（`--text-sub`；生产 `stats.wxss:24/27/31`） |

### 5. `:root` 之外其余冷调字面量（本席 grep 实测行号）

| 位置 | 现值 | 目标 |
|---|---|---|
| `:49` 舞台外底 `#E7ECF2` | 冷灰蓝 | `#EDE9E2`（todo/ledger 舞台同款暖中性） |
| `:59-72` 舞台冷灰系 | `#68707a`/`#5c6670`/`#33404d`/`#DFE5EC`/`#F7F9FB`/`#4d5763`/`#EDF1F5`/`#98a2ae` | 对齐 todo 舞台暖值：`#7a6f60`/`#6b6255`/`#3a342b`/`#E3DED3`/`#fff`/`#4a4238`/`#EFE9DF`/`#9a9184`；`:67` 选中钮 `#2F7D74` → `#4d3045` |
| `:83` 手机壳投影 `rgba(20,35,28,.35)` | 绿黑 | `rgba(41,37,31,.35)` |
| `:95`/`:97` 状态栏字 `#1F2D26`/`#3E5148` | 旧绿墨（字面量） | `#29251f` / `#4a443c` |
| `:123` `.btn.gray` `#E9EDF1`/`#5c6670` | 冷灰 | `--label-bg` `#efe9e0` / `--label-fg` `#6b6157` |
| `:148` 分段器选中底 `#fff` | 纯白 | `#fffdfa` |
| `:163` 空态 hero 底、`:177` 键盘底、`:209` 对话框底、`:236` 列表行、`:250` 统计盒、`:266` 工具卡底（均 `#fff`） | 纯白 | `--surface` `#fffdfa` |
| `:182` 键盘键 `#F4F7FA` / `:185` 按下 `#E9EFF6` | 冷蓝白 | `--surface-2` `#faf7f2` / `--surface-sunken` `#f2ece3` |
| `:191`/`:230` 空值字 `#B9C4CE` | 冷灰蓝 | `#6a635b`（`--text-disabled`） |
| `:194`/`:207` 遮罩 `rgba(15,25,22,.42)` | 绿墨 | `--mask-strong` `rgba(41,37,31,.42)` |
| `:196` 核对浮层底 `#fff` | 纯白 | `#fffdfa`（生产 `voice.wxss:76` 核对浮层底同值） |
| `:199` 浮层抓手 `#DCE3E9` | 冷灰蓝 | `#cdc2b4`（`--line-disabled` 值，todo/ledger 抓手同款） |
| `:203` toast `rgba(28,40,35,.92)` | 绿墨 | `rgba(41,37,31,.92)` |
| `:215` mic 阴影 `rgba(47,125,116,.3)` | 青绿基 | `rgba(63,48,36,.28)` |
| `:223` 示例列表字 `#3D5651` | 青绿墨 | `#4a443c`（`--text-2`；生产 `voice.wxss:14` 同值） |
| `:224` 「听到」底 `#F5F8FA` | 冷蓝白 | `#f2ece3`（生产 `voice.wxss:88` 同值） |
| `:258` tabbar 底 `rgba(255,255,255,.96)` | 纯白半透 | `rgba(255,253,250,.96)` |

**不改**：手机壳/刘海 `#0d1512`（设备壳）；`.num` 系统等宽栈（`:53`，零外部字体，保留）；BMI 显示纪律（无身高整块不显示、无评价性标签、`bmiScalePos` 定位逻辑）；算法与断言（单位换算 / MA7 / `roundToTenth` 四舍五入（D-164）/ `../tools/unit-assert.js` 53 条）；全部文案与视图状态机、class/id。

### 6. 画布与代表页面（补绘后截图目视用）

- 画布 **390×844**（手机壳已是 390×844，`:82`）。
- 代表页面/状态（3 个 view）：① `mp-weight-home`（hero 渐变大数字 + Δ + 数字键盘 + spark，验主色渐变、暖纸卡面、键盘常态/按下态）；② `mp-weight-stats`（趋势图 + MA7 虚线 + BMI 五档条与刻度针，验图表色系与 band 中性阶、无评价标签）；③ `mp-weight-voice-review`（核对浮层，验遮罩、sheet 底、换算对照行、空值色）。
- 同轮随 D-176 补 view-id DOM 锚点（R-21）：12 个已登记命名（`:312` 舞台行）落 `data-view` 或 `id`，舞台说明行保留。

**视觉验证：设计师自评：通过**（截图路径 `/tmp/shots-20261103/weight/`，版本 2026-11-03-2，目视人：设计师·有格调，经视觉模型逐张目视 3/3 张：hero 渐变 `#4d3045→#3d2537` + 大数字**纯白不透明**（D-060/D-067 落位）；BMI 条五停暖中性渐变 `#f2ece3→#a8997f` + 墨色针 `#29251f`、无交通灯色、无评价性标签；趋势线 `#4d3045` / MA7 `#cdc2b4` / 网格 `#ded5c8` / 刻度 `#6a635a` 逐一对位；遮罩暖墨、sheet `#fffdfa`、「听到」浅暖底；无冷蓝/冷绿残留、无乱码）；**独立复核：待评审官**。

需核对项（非阻断，交原型师/评审官；行号以 2026-11-03-2 版为准，本轮未逐一重新定位）：
1. `mp-weight-stats` 三件套数字卡第三卡右缘、Y 轴顶刻度「70kg」，与 `mp-weight-voice-review` 字段值「67.5 公斤（kg）」右括号——截图呈**贴边/疑似裁切**观感。需先区分「截图取景裁切」与「页内右内边距不足」：若为页内问题，期望内容距屏缘 ≥12px、不裁字（原型师核对 `prototype.html`〔并入前模块文件〕stats 三件套卡行与 voice-review `.vfield` 值行的 padding）。
2. 核对浮层改值入口为**整行点击**（`.vfield` onclick → 「改一下」子弹层，`:1026/:1031/:1035` 一带），截图上无可视暗示（todo/ledger 用显式「改」小钮）——可发现性由评审官裁定；补绘轮不改结构，如需加「改」字样/箭头属结构变更，另轮拍板。
3. BMI 条无分档刻度数字（18.5/24/28）为 v0.1 既有形态（`:417` 仅定位注释），**非本轮回归**；是否补刻度、是否对齐生产「色块+数值」形态，留走查轮。
4. 截图取的是公斤标准场景；「135 斤 → 67.5 公斤」换算场景未截（v0.1 已浏览器实走过，非本轮范围）。
