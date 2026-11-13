# weight · 2026-11-06-1 视觉设计记录

- 本轮依据：D-202用户工作授权、D-203连续操作、D-204授权内团队设计；原话与能力边界见 `../../history/conversations/2026-11-06-todo-weight-optimization.md`。
- 作者：视觉与交互设计席「有格调」。本席只更新两份当前设计文件及本历史；不写原型、PRD、交接或台账。
- 来源：当前工作共识C-013、两模块PRD/相关子需求/handoff、project公开设计规范、当前原型模块源码，以及分析师集中方案。未引用外部画面，未调用CUA或其他渲染路径。
- 状态：当前拟稿按授权范围落实；**视觉NOT-VERIFIED**，无2026-11-06-1截图或真实点击证据；设计自评与独立评审均未完成当前画面复核。旧截图结论只属于其标注旧版本。
- 当前稿：`../prototypes/design-direction.md`、`../prototypes/design-tokens.md`；令牌为沿用起始规则，未声称代表图验证后提炼。

## 本轮结构依据与交接

源码观察：主“记一笔/说一句”原本已在hero后、趋势前，并非被放在最近记录后；本轮修的是滚动时可达性。旧设计文档把数字键盘写在首页，当前F-01、F-02与viewHome/viewAdd均表明键盘在独立手动页，当前规范据此纠正，没有删除首页既有任务。核对字段整行可点但缺少显式修改提示，数据/副单位与三并排统计卡存在小屏排版风险；风险尚无本版截图证实。

落实方案：紧凑纸面主数据、记录双按钮固定在原导航上方；保留趋势、目标、最近记录和全部记录；手动页保留键盘；核对“修改”与完整换算对照；统计改对齐数据行；数字系统栈统一至项目无衬线+tabular。业务数据口径与两语音提交来源按D-182/D-203；不新增指标或健康建议。

代表页：mp-weight-home（今日已记/未记），mp-weight-voice-review（斤换算/缺值/两提交来源）；扩展复核add键盘与长备注、list长值、detail删除、stats缺测/单点/空窗口、target/settings。目标390×844及375×812。

## 缺口与恢复动作

1. 沿C-010历史file:入口安全拒绝，不重试、不换浏览器/CDP/localhost或旁路；本轮未尝试浏览器。
2. 原型师完成对应版本后，在允许能力下由原型师或主理人提供完整目标画布截图，注明源稿版本/指纹、尺寸、视图与状态。未允许前只交当前稿与此缺口，不扩大无证脚本检查。
3. 设计师保留读取截图并反馈的责任：定位视图/状态/位置，核对层级、长内容、字号/单位、底部操作与浮层安全区；结果记录为当前版本的PASS/REVISE/NOT-VERIFIED。
4. 评审官独立复核当前画面与相关操作。旧目视、自评、DOM尺寸或令牌核对不能转记本版PASS；当前无须用户决定新视觉选项。

## 旧稿完整归档

以下逐字保存本轮更新前两份设计文件。代码围栏中的相对路径、旧行号、旧选向/验证状态均保留原文语境；当前指向以上新版文件，旧补绘参数不再生效。

### 原路径：`docs/requirements/weight/prototypes/design-direction.md`

归档前SHA-256：`d0c7a54a7f3f8610da184f98c44e7d5242b40d98931e30276554a122ecfdaa61`。

````markdown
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
- 色彩关系：底 / 卡 / 文字 / 强调全部取项目全局暖纸令牌（令牌表唯一权威 = `docs/requirements/project/prototypes/design-tokens.md`，本文不复制）。**weight 特有语义纪律：BMI 分级只用中性色阶 + 说明文案，禁止「超重 / 肥胖 / 偏瘦」等评价性标签**（`../prd.md` §6.5 B5.7、F-04 `F04-B8`；口径即「BMI 是筛查指标，不是诊断结论」（原型 bmiBlock 文案 prototype/index.html:12639，2026-11-05 按 15443 行终态实测；行号随原型重构易漂，以内容锚「BMI 是筛查指标，不是诊断结论」为准；趋势行走查记录见 history/prototype-changes.md:149；模块原型 CHANGELOG 已随 D-188 退役，42abf8c R073 迁 docs/requirements/expiry/history/prototype-changes.md））——BMI 五档用全局 `--band-1..5` 序列（实现端 `stats.wxss:54-64`），**不与状态色（ok/warn/danger）混用**。瘦了么身份色（全局 `--accent-3`，冻结）只用于工具箱入口卡识别（`miniprogram/pages/tools/index.wxss:153` `.accent-weight`——生产端现状行锚，② 删 `pages/tools` 时随承载面迁至今日总览「模块入口」区入口卡，D-186），不进模块内部 7 页、不进任何文字通道。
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

````

### 原路径：`docs/requirements/weight/prototypes/design-tokens.md`

归档前SHA-256：`9fd56118c52f93611061eab79bcee067c012cd1bc020728cea37f24607ee0ddf`。

````markdown
# weight（瘦了么）· 设计令牌（最小有据版）

> **定位**（迁移方案 §2.2 #40 / §4.4）：weight 无独立令牌体系。全局 71 令牌（暖纸调性）的唯一权威是 `docs/requirements/project/prototypes/design-tokens.md`（批 C #48 已落位，由 `docs/requirements/optimize/设计系统-暖纸调性.md` §2–§7 合并生成）。本文不复制令牌表，只登记 weight 侧的取色方式、与全局体系的约束关系、原型端事实令牌（含 `--wt-*` 模块令牌）与差距。

## 实现端（小程序，`miniprogram/pages/weight/`，7 页 wxss）

- **模块自有令牌：无**。7 个 wxss 均无 `page{}` 级变量声明（2026-11-02 实测 grep，`page{` 命中均为注释文字或 `.add-page` 类名）；颜色一律写 `miniprogram/app.wxss` `page{}` 全局令牌（暖纸调性，**71 个**变量，本席 awk 实测计数）的**字面量**——项目约定：小程序 WXSS 不写 `var(--x)`（变量展开无官方承诺，A7 令牌化守卫只认字面量），依据 `add.wxss:127` / `voice.wxss:133` / `settings.wxss:58` 头部注释。
- weight 实际引用的令牌字面量子集（2026-11-02 实测统计 `grep -oh '#[0-9A-Fa-f]{6}' miniprogram/pages/weight/*.wxss | sort | uniq -c`，22 个唯一值，逐值在全局设计系统两文档（原 `设计系统-暖纸调性.md` + 原 `03-视觉定稿规范.md`，均为批 C 迁移源，合并前原文现存 `../../project/history/snapshots/`，当前权威为 `../../project/prototypes/design-tokens.md`）grep 命中 >0，**无 weight 自造值**）：主色 `#4d3045`（13 处）、深主色 `#3d2537`（12）、正文 `#29251f`（35）、次正文 `#4a443c`（12）、辅助 `#6a635a`（37）、置灰文字 `#6a635b`（3）、卡面 `#fffdfa`（12）、纯白 `#ffffff`（4，深底白字 J1/J2 白名单）、分割线 `#ded5c8`（8）/ `#e8dfd1`（5）、受管描边 `#917d6d`（6）、标签底 `#efe9e0`（3）/ `#e8dfe5`（3）、置底 `#6b6157`（2）、浅底 `#faf7f2`（2）、图表底纹 `#cdc2b4`（3）、警告暖棕 `#7e5e34`（2，= `--warn`）、**BMI 五档 `#f2ece3`（2）/ `#e5dccf`（1）/ `#d5c8b6`（1）/ `#c2b19b`（1）/ `#a8997f`（1）= 全局 `--band-1..5` 序列**。暖纸主值（主色 / 正文 / 卡面三值合计）按页分布：voice 15 / add 13 / index 10 / settings 8 / stats 6 / detail 3 / list 2——7 页全命中。**值的权威以 project 令牌文档为准，本表仅为 weight 侧事实登记。**
- **BMI 中性色阶（weight 特有语义的令牌落点）**：`stats.wxss:47-62` 注释明言「只给色阶序号 + 数值区间，不给评价标签」「5 档全部换成 `--band-1`~`--band-5`（视觉定稿 §1.6.1）」（注释内「视觉定稿 §1.6.1」现为 `../../project/prototypes/design-tokens.md` §2.4；类名 `.band-0..4`，值即 `--band-1..5` 序列，:58-62）——对应 `../prd.md` §6.5 B5.7 与 F-04 `F04-B8`「禁止评价性标签」的规则，色阶条与刻度针数值一致。
- 语音大圆钮：`voice.wxss:36-45` `#4d3045`（全局主色字面量）+ `micPulse` 呼吸动画；录音等待态加长动画周期区分状态，不只靠颜色。
- 数字排版：全局 `.num{ font-variant-numeric: tabular-nums; }`（`app.wxss:104`，注释「数字不用衬线（V2）」:98）——体重 / Δ / 统计数字统一等宽数字，跳动不左右抖。
- 尺度落法：全局圆角 / 间距按 `1px = 2rpx`（375pt 基准）折算为 rpx 字面量；尺度常量不进令牌表（全局约束）。

## 原型端（本目录 `prototype.html`——D-188 · 2026-11-04-1 已退役 git rm，视图并入仓库根 `prototype/index.html` 容器 `#pg-weight`；v0.1 · 2026-11-03-2 补绘版，下表为补绘前 r52 旧值）

**✅ 状态：已补绘到 r65 暖纸（2026-11-03-2，D-176 执行，原型师；round-2 注记回扫 2026-11-03-4 更新本行）。** `:root` 27 变量按映射换值、`--wt-*` 3 模块令牌**废除**（声明与用法逐处并入项目令牌，`wt-` grep 0）、BMI 条换 `--band-1..5` 五停 + 墨针 `#29251f`、`:root` 外冷灰调字面量逐处换（执行记录见 [`../history/prototype-changes.md`](../history/prototype-changes.md)）；`#3F8265` / `wt-` / Outfit 残留均 0。**目视：设计师自评（2026-11-03-2）与 weight round-2 评审（可见区）均通过（BMI 五停条形态经评审独立确认合格）；三张截图右缘裁切为横向 R-26（归重截）。** 下表 30 个为补绘前 r52 旧值，仅作历史登记备查；**现行有效值 = project design-tokens §2.1 暖纸（逐项映射见 [design-direction.md](design-direction.md)「补绘映射 · 2026-11-03」）**。

原型 `:root` 事实令牌（**30 个**变量，补绘前时点值，本席 awk 实测计数；登记备查；**是 r52 时点旧值、已由 2026-11-03-2 补绘取代（`--wt-*` 三个已废除），不是当前方向的有效令牌**）：

| 组 | 变量与值 |
|---|---|
| 底 / 卡（冷灰蓝） | `--bg:#F3F6FA`、`--bg2:#E9EFF6`、`--surface:#FFFFFF` |
| 旧主色（绿系） | `--primary:#3F8265`、`--primary-deep:#2F7350`、`--primary-grad`（135° 两色渐变）——`#3F8265` r65 后为全局身份色 `--accent-1` 值（原 03-视觉定稿 :152 实测；现 `../../project/prototypes/design-tokens.md` §10 身份色表），只许出现在 background / border / stroke |
| 标签 | `--tag-bg:#E8F2EC`、`--label-bg:#EFF3F0`、`--label-fg:#4E5F57` |
| 文字 | `--text:#1F2D26`、`--text-2:#3E5148`、`--text-sub:#5E6E65`、`--hint:#4C7561` |
| 语义 | `--danger:#C0392B` / `--danger-bg:#FDEBE8`、`--warn:#96601C` / `--warn-bg:#FDF2E2`、`--ok:#2E6B4E` / `--ok-bg:#E8F3EC` |
| 线 | `--line:#EEF2EF`、`--line-2:#E6ECE8`、`--line-input:#789686` |
| 尺度 / 影 | `--r-card:20px`、`--r-chip:12px`、`--r-pill:999px`、`--shadow`、`--shadow-lg`（绿基调投影） |
| **模块令牌 `--wt-*`（3 个，:43）** | `--wt-accent:#2F7D74`（青绿强调 **16 处**）、`--wt-accent-bg:#E4F1EF`（浅青底 **5 处**）、`--wt-accent-deep:#245F58`（深青 **7 处**）——使用计数为本席 grep 实测；**处置已决且已执行（D-176，2026-11-03-2 落码）：废除、逐用法并入项目令牌**（映射表见 design-direction「补绘映射」§2；实现端本就无 `--wt-*`） |

- **`--wt-*` 的性质与约束**（原型 :39-43 自带注释 + 本席核对）：原型注释声明「这 3 个不是 App 级令牌……只属于瘦了么工具，小程序端落地时需在模块作用域落，且不得直接加进 `page{}`」。该注释写于 r52 时点，其中「App 级仍是 27 个」的口径**已过时**——r65 后全局令牌为 **71 个**（`app.wxss` `page{}` 本席实测），且令牌个数断言已改为两端动态对账、不再写死 27（原 03-视觉定稿 §0.2 账①，r32 已改；该节未并入当前稿，原文见 `../../project/history/snapshots/2026-10-29-视觉定稿规范-合并前原文.md`）。「模块令牌不进全局 `page{}`」的**现行**依据是全局约束「令牌个数 71 不增不减、模块不新建别名令牌」，而非旧注释的「27 个断言会红」。落地事实：实现端 7 页**未落任何模块作用域变量**，青绿强调色未进入小程序端——模块内强调一律用全局主色 `#4d3045` 字面量（见上表 13 处）。**D-176 裁定废除后，原型端已不再保留 `--wt-*` 变量名（2026-11-03-2 执行，grep 0）。**
- BMI 色阶条（原型 `.bmibar`）：~~`linear-gradient(90deg,#DCE6F2,#E8F1E9,#F2EBDC)` 冷调三色 + 刻度针 `--wt-accent-deep`~~ → **处置已决且已执行（D-176，2026-11-03-2 落码）**：渐变已换 `--band-1..5` 五停（`#f2ece3→#a8997f`，值同生产 `stats.wxss:58-62`）、针改 `#29251f`；连续条 + 针形态保留、只换色，与生产的「色块 + 数值」形态是否对齐仍留走查轮（映射 §3）。
- 字体：正文 `PingFang SC` 等系统无衬线栈；`.num` 数字用系统等宽栈（`SF Mono` / `ui-monospace` / `Menlo`，:53，tabular-nums）——无外部字体链接（本席 grep Google Fonts / `@import` 零命中），断网无回落风险。**R-24（weight round-2 评审登记，开放 · 非阻塞）**：本等宽栈与 todo 补绘后的「系统无衬线栈 + tabular」（project §4.1 口径「Num = 无衬线 + tabular」）两套并存——系本席补绘映射「不改」清单**显式保留**，非漏改；统一两端数字栈（改型或修 §4.1 口径二选一）留**下一视觉轮裁定**。

## 继承的全局约束（weight 相关，权威在 project 令牌文档）

- 身份色 12 个值冻结（瘦了么 = `--accent-3` / `--accent-bg-3`，`app.wxss:63-64`），只用于工具箱入口卡识别（`tools/index.wxss:153`、`tools/index.js:83`——生产端现状行锚，② 删 `pages/tools` 时随承载面迁至今日总览「模块入口」区入口卡，D-186），不进模块内部页面、不进任何 `color:` 通道；
- 深底文字只能写 `#FFFFFF` 字面量（J1/J2 白名单）；
- 图表 / 内容色 ≠ 状态色——BMI 五档用 `--band-*` 序列，不用 ok/warn/danger；
- 令牌个数 71 不增不减，模块不新建别名令牌（`--wt-*` 原型端已废除，2026-11-03-2 起不存在）。

````

