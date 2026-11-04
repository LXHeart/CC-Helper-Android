# 评审记录 · round-6 · C-007 五原型合并轮（D-188 / D-189）

- cycle / 轮次：`2026-11-03-overall-review` · round-6（C-007 变更轮初审）
- 评审官：挑得准（全新代理，只读复核；除本文件外零写入）
- 评审时点：2026-11-04（本轮工作区即现稿，未 commit）
- 输入版本：整合原型 `prototype/index.html` 2026-11-04-1（**15305 行实测**）；`tools/selfcheck.js` **9397 行实测**；`tools/mutation-check.js` **6375 行**（rg 计数；`wc -l` 口径 6374，与锚一致）/ 661 条；`tools/verify-optimize.js` 538 行 / 20 项；`tools/export_prototype.js` / `tools/shot_prototype.js`（9 条走查项）；date-assert.js / unit-assert.js 改道稿；台账 D-188/D-189；截图 9 张 `/tmp/shots-2026-11-04-merge/`
- 方式与限制：只读；未跑任何闸门（六闸全绿为 CHG-P-009 / D-189 记录，本席以断言源码反向核对语义）；核验手段为 Read/Grep 定点核查 + **9 张截图逐张独立目视**；**无 Bash**——history 零改动以「history 目录内容扫描零 D-188 污染」替代 `git diff --stat`（如实标注 NOT-VERIFIED）；kit 内联 L1 与原 core.js 为**结构级抽验**（首尾段 + UMD 包装 + 目录表逐行目视），未逐字节 diff。

## 范围与判据

用户 2026-11-04 拍板（C-007）：「我要把这五个原型合并成一个」→ D-188 单一整合原型 + D-189 三则落地裁决（①断言口径翻转成立 ②模块 CSS `outline:none` 补 `:focus` 焦点环 ③走查面板搬址）。五维：产物正确性 / 断言意图保留度 / 文档一致性 / 记录完整性 / 纪律。

## 分维度结论

| 维度 | 适用范围 | 结论 |
|---|---|---|
| ① 产物正确性 | 整合原型：容器/导航/隔离/残留清零/内联自包含/走查钩子 | **PASS**（1 条建议级死代码 PJ-R6-06） |
| ② 断言意图保留度 | selfcheck 5 处 / verify-optimize 4 项 / mutation 4 条 / export 守卫 / shot 清单 | **PASS**（2 条建议级：PJ-R6-02 / PJ-R6-03） |
| ③ 文档一致性 | README / 根 handoff / 四模块 handoff·prd / F 映射行 / design 注记 / 行数锚 / 链接可达 | **REVISE**（PJ-R6-01，1 处内部矛盾） |
| ④ 记录完整性 | CHG-P-009 对账 / D-189 ↔ 回传缺口 / WORKING-CONTEXT | **PASS**（3 条建议级：PJ-R6-04/05/07，多与收口动作重合） |
| ⑤ 纪律 | history 零改动（内容扫描替代）/ U+FFFD / 未 commit 如实 | **PASS**（git 层面 NOT-VERIFIED 如实标注） |

**总评：REVISE** —— 仅 1 条阻塞（PJ-R6-03 一行修订量之一，实为 PJ-R6-01 一行），修掉即可收口；无其他阻塞。

## ① 产物正确性（抽验记录）

- 结构：`#pg-ledger/#pg-todo/#pg-weight/#pg-kit` 四容器恰四处（:2486/:2496/:2503/:2510，`class="pgroup" hidden`）；**恰 1 个内联 script**（:2521 外链 core.js + :2522 内联，全文件无第二个 `<script>`）；模块段标记 `D-188-MODULE-SECTION-START/END`（:5177-:5180），模块 IIFE 位于 `window.__APP__`（:5131）之后。✓
- 版本：头注 `2026-11-04-1`（:11）与 README :36 / 根 handoff :71 / CHG-P-009 一致。✓
- 真导航：`open-module`（:4366-4375）对 expiry 走 `enterExpiryTool()`、其余四模块走 `__MERGE_NAV__.show(id)`；快速开始三格（:4348-4353）真进模块；`__MERGE_NAV__`（:4955-4981）show/exit/current 语义清晰，`display:none` 不销毁 DOM、返回态保留。✓
- 事件双向隔离：主分发入口 :4304-4323 先接 `[data-mnav]`（模块返回浮标→exit），再 `t.closest(".pgroup")` **跳过模块内目标**（:4312）；ledger/weight/kit 的 document 级监听均有 `closest("#pg-{m}, #pg-{m}-rev")` 守卫（:10703/:10709/:12751/:14997）；todo 无 document 级监听（:11552 起绑定自身容器）。主原型 input/change 监听（:4762/:4770）只认 4 个主表单 id，实测 `id="nameInput|shelfInput|openValInput|aiKeyInput"` 全文件各恰 1 处（:3942/:3961/:4004/:4102）→ **零撞车**。✓
- 残留清零：`仅小程序端` / `仅在小程序端` 全文件 **0 命中**（含徽标 / aria-label / toast / 注释）——与 verify-optimize A8/B4、selfcheck r62（:9293）断言同口径互证。✓
- 百宝箱 L1 全文内联：:5206-:9674 为 `docs/requirements/kit/prototypes/core.js`（4489 行）的整段并入——UMD 包装（:5208-5211）、目录表 CATS/KIT_ITEMS（:5217-:5246）、lunar 导出尾段（:9650-9673）逐段目视同源；kit 页面层经 `root.K`（:5210）消费（:12833 起 IIFE，`mkt-VP` 容器 :2511/:12847）。结构级抽验通过（未逐字节 diff，如实标注）。✓
- 走查钩子：主钩子对带 `:` 的值早退（:4999-5002），模块前缀值由文末分发自处理（:15292-15302，`__MERGE_NAV__.show(m)`，模块白名单校验）；`seed` 只写内存不落盘。✓
- 自包含导出：export_prototype 零外链守卫 + 渲染验证存在（:256-:261/:286-:316）；六闸全绿采信 CHG-P-009 表（本席未复跑）。守卫本身一处口径放宽见 PJ-R6-02。
- 截图 9 张逐张目视（本席本人）：见「④截图目视」节（round-5 格式的维度④位置，本文按任务五维编号放在①之后作证佐）。

### 截图目视（评审官本人独立目视，1440×1000@2x，逐张）

- 01 冷启动总览：评分卡（94/100）→「模块入口 / 五个模块都在这里」→ 四模块卡（**无任何「仅小程序端」徽标**）→ 底部导航首项「总览」，无返回箭头（栈底）✓。
- 02 总览下滚：排日程/记体重两格（即 quick-todo/quick-weight 真入口）、即将过期 Top5（鸡蛋已过期/牛奶今天/酸奶/面包/感冒药）、前后 7 天（今天反白、过去列删除线）、今日待办——既有块全部健在 ✓。
- 03 入口特写：五入口全列，百宝箱为一行合并卡 + 「目录 →」右指引，层级区分清晰 ✓。
- 04 工具首页：「<」返回箭头 + 铃铛角标 5、三态统计卡（1/4/2）、分类 chips、物品倒计时；底部导航首项「首页」（工具内口径）✓。
- 05 ledger 首页：深梅紫本月支出卡（¥404.70）+ 快捷录入三格 + 账目列表（来源语音/图片徽标真实）+ 右上「‹ 总览」浮标；ledger 自己的设计语言未被主原型样式污染 ✓。
- 06 todo 列表：自己的深色壳设计 + appbar（返回箭头/待办/铃铛/「‹ 总览」chip）+ 逾期/今天到期/没定日期分组与「每周」重复徽标真实 ✓。
- 07 weight 首页：今日体重 69kg 卡 + 记一笔/说一句 + 目标进度（65→69kg/还差4kg）+ 趋势折线 +「‹ 总览」✓。
- 08 kit 目录：搜索框 + 分类 chips + 推荐横滚 + 工具列表（图片压缩/尺寸格式/加水印/九宫格/长图/单位换算/日期间隔…与内联 L1 目录表一致）+「‹ 总览」✓。
- 09 模块返回总览：点真返回浮标后落回今日总览（空态「还没有数据 / 记下第一件物品」——顺带覆盖了 round-5 PJ-RV-11 登记的总览空态缺口）；「今日总览」标题上可见浏览器默认蓝色 focus ring（r66 焦点管理 + D-189② 焦点环的功能产物，样式未定制——见建议级观察）✓。
- 结论：**9/9 通过**，四模块设计语言各自完整、无主原型样式渗透、五入口无徽标、块⑥⑦无假数据。

## ② 断言意图保留度（B 项逐条）

- **selfcheck :8698/:8700（r49）/:8859（r50）kit 读路径改道**：模块 prototype.html → `prototype/index.html`；旧断言拦的缺陷类别（原型页面必须接上 repick/randseed 等）在新对象上照常成立；core.js（L1）仍从原路径 require（:8694/:8854，文件原位保留）→ 对拍链不断。✓
- **L1 边界判据取并入段之前**（:4830 `IDX_SCRIPT.split("D-188-MODULE-SECTION-START")[0]`）：守的仍是「主原型页面层不得抄一份 L1」；并入段里的 kit L1 是模块自有事实源的内联副本，不属于该不变量 → 排除是**保留意图**而非弱化（各模块 L1 边界由模块闸门守）。✓
- **44px 热区排除 `#pg-*`**（:2282 CSS 规则级、:2315-:2326 内联 cursor 级 + MODULE_CLASSES 集合）：并入前 index.html 无模块 CSS，排除后判据覆盖面与并入前**完全等值**（主原型自有 UI 照查、逗号并列选择器逐个分类、无法解析仍报错）→ 意图保留；模块侧缺口已记 A11Y-MOD（WORKING-CONTEXT :98）。✓
- **r62 诚实性改「真进模块」**（:9276-9307）：旧口径拦「点了没反馈/说谎」，新口径拦「可点 + 真进（容器存在）+ 不得再标/再弹」——行为反转由 D-189① 预授权；`id="pg-<id>"` 断言带闭引号（:9300），`pg-ledgerX` 变异逃不掉。✓
- **verify-optimize A8/A9/A10⑥/B4 重写**（:233-:248/:249-:284/:335-:348/:405-:421）：无死链、无假数据（¥ 金额禁令保留）、aria-label 不得再说小程序端 + Label in Name 保留、五卡 button 可点保留——旧缺陷类别全部仍有对应断言。运行时 `hidden` 翻转无直接断言（沙箱 stub 下 show() 静默成功）→ PJ-R6-03 建议。✓
- **mutation M63/M99/M107 重锚 + M653 换守**：M63 锚改主原型 `:root` 整行（:486，模块令牌行文本不同 → 唯一）；M99 锚为新入口表行，实测 index.html **恰 1 命中**；M107 加「主色（梅子紫）」注释锚（:812）；M653 改打 `id="pg-ledger"`（:5422）→ 被 selfcheck :9300 与 verify-optimize :262 双路捕获。旧变异拦的缺陷类别（令牌回退/入口 id 漂移/容器损坏）均仍被拦。661 条守恒 + precheck 661/661 采信记录。✓
- **export 零外链守卫**：`(?<![-\w])` 收紧（消 data-src 误报，真外链仍拦）+ `${…}` 放行——后者按「值含 `${`」子串判定，含模板段的真实外链会漏拦 → PJ-R6-02 建议。✓（其余）
- **shot_prototype 追加模块走查项**（:59-:66）：4 模块前缀值 + 1 条副本注入真实点击（源原型不改），09 实拍证明返回链路真通。✓

## ③ 文档一致性

- 行数锚全对上：`prototype/index.html` **15305**（rg 实测）/ `selfcheck.js` **9397**（实测）/ `mutation-check.js` 6374（wc 口径；rg 6375 = 末行无换行）/ 变异 661；根 handoff :71/:101/:102/:204、README :36、CHG-P-009 一致。✓
- 指针改道与**相对链接层级全部可达**（本席逐条数层级）：四模块 handoff / prd 用 `../../../prototype/index.html`（docs/requirements/{mod}/ → 根 3 级）✓；ledger/prototypes/design-direction.md:21 用 `../../../../prototype/index.html`（多一层 prototypes → 4 级）✓；kit/handoff.md:8、ledger/handoff.md:24 等 ✓；todo/handoff.md:7 为行内代码路径（非链接）✓。
- 「已退役 git rm / D-188 取代」注记**不误伤历史**：weight/handoff:120 R-23 作废注记（划线保留原文）✓；ledger/prd:360 / todo/prd:237 历史口径行保留 + 注记 ✓；design-direction/tokens 八份注记均标「行锚为并入前模块文件」✓；kit/handoff:16 如实写「本次迁移未实际打开验证」✓。
- 活跃文档对 `prototypes/prototype.html` 的引用全部带退役注记；history 目录内历史引用原样保留（H-02）✓。
- kit/handoff:74 kit-cross-check 登记条（binary 判定勘误 + 3 控制字节为测试数据 + 非断头工具）✓；WORKING-CONTEXT :30-:33 四行 + :106 ✓。
- **阻塞项 PJ-R6-01**：todo/handoff.md:14 与现稿矛盾（见问题表）。

## ④ 记录完整性

- CHG-P-009 与实际 diff 对账（抽验全对上）：脚本化两层做法、容器/隔离机制段、id 改名表、「仅在小程序端」清零四条、tools/ 逐条表（selfcheck :8698、L1 边界、44px、r62、verify-optimize A8/A9/A10⑥/B4、M99/M653/M63/M107、export、shot、handoff 行数）——与源码逐一吻合；退役清单 4 git rm + kit core.js 原位保留 ✓；六闸实测表 + 9 张截图清单 ✓；「未验证/模拟限制」5 条如实（含模块热区未复核、模块业务走查未做）✓。
- D-189 三则裁决 ↔ 原型师回传缺口对应：①口径翻转（对应 CHG-P-009 tools 表）✓、②焦点环（:98 A11Y-MOD「本轮已自动补」）✓、③走查面板搬址（截图左栏三折叠面板实拍可见；shot :63-:66 副本机制）✓；「模块热区未复核」入 WORKING-CONTEXT 未决表 A11Y-MOD ✓。
- 待收口缺口（建议级，多数本就属 round-6 收口动作）：conversations C-007 段止于派发（:117-:123），无 C-006 式收口段；WORKING-CONTEXT :111「下一步③」仍写「评审 round-5 中」且未 commit 清单未含 C-007；requirements-changes 六模块均无 C-007 指针换道登记条 → PJ-R6-04/05。
- 行号锚微漂：CHG-P-009 与 D-188 引「selfcheck :8833」，r50 实际读路径在 :8859（:8833 为 devHashAll 断言行）→ PJ-R6-07。

## ⑤ 纪律

- history 零改动：**无 Bash，未跑 `git diff --stat`（NOT-VERIFIED，如实标注）**；以内容扫描替代——全 docs/requirements 下含 `D-188|CHG-P-009|2026-11-04-1` 的 44 个文件中，history 目录内仅 `history/decisions.md`（D-188/D-189）与 `history/conversations/2026-11-03-overall-review.md`（C-007 段，本轮正当记录）；各模块 `history/`（reviews/requirements-changes/prototype-changes）**零 D-188 污染**，历史走查记录未被改写。✓（内容级）
- U+FFFD：prototype/、docs/requirements/、tools/ 三目录扫描**零命中**；本评审文件落盘后已扫描（见末行）。✓
- 未 commit 状态：WORKING-CONTEXT :111③ 如实（但清单未含 C-007，见 PJ-R6-05）；本评审文件亦未 commit。✓
- 范围纪律：expiry 侧产物本轮零改动（任务范围如实）；A11Y-MOD、date-assert 布局依赖残留、kit-cross-check 控制字节三项已知背景未重复开票。

## 问题表

| R-ID | 维度 | 级别 | 证据 | 影响 | 责任成员 | 状态 |
|---|---|---|---|---|---|---|
| PJ-R6-01 | ③文档 | **REVISE（阻塞）** | `docs/requirements/todo/handoff.md:14`「⚠️ D-188 后该脚本抽取源**待改道**、当前运行会**读取失败**」vs 实际 `docs/requirements/todo/tools/date-assert.js:19-47` 已改道切段（标记「D-188 · 模块并入段 —— todo」+ `m_*` 抽取）且 `todo/prd.md:322` 已记「改道后实跑 18 通过 / 0 失败 exit 0」 | 同轮产物内部矛盾；②实施者按 handoff 会误判回归工具不可用/重复改道 | 分析师（todo handoff 席） | 待处理 |
| PJ-R6-02 | ②闸门 | 建议 | `tools/export_prototype.js:260`：`${…}` 放行按**子串**判定（`u.indexOf("${") < 0` 过滤）→ `href="https://cdn.example.com/${id}"` 这类含模板段的**真实外链**会绕过零外链守卫 | 守卫对一类外链失明（当前源码无此形态，无实际漏网） | 原型师 | 待处理（建议） |
| PJ-R6-03 | ②闸门 | 建议 | `__MERGE_NAV__.show()` 的运行时 hidden 翻转无断言无变异：selfcheck :9298-:9301 仅结构性查容器存在；verify-optimize A9 沙箱 stub 下 show() 静默「成功」；mutation-check 无打 show() 的变异（全 tools/ 仅 shot_prototype.js:71 提及） | show() 被改坏时靠截图间接兜底；建议 A9 加 stub 断言（show 后 `getElementById("pg-"+id).hidden === false`）或补一条变异 | 原型师 | 待处理（建议） |
| PJ-R6-04 | ④记录 | 建议 | 六模块 `requirements-changes.md` 均无 C-007 指针换道条目（21 个 F 映射行 + 4 handoff + 4 prd + 8 design 注记的旧指针原文）；且本轮未 commit → 被替换原文**暂无任何 git 基线可回溯**（沿 round-5 PJ-RV-10 口径需 commit 后以指针兑现） | H-02 逐字留档链对 C-007 批次断档 | 分析师 | 待处理（建议，收口时补一条汇总登记即可） |
| PJ-R6-05 | ④记录 | 建议 | `history/conversations/2026-11-03-overall-review.md:117-123` C-007 无收口段（C-006 有 ：110-115 先例）；`WORKING-CONTEXT.md:111` 下一步③仍写「评审 round-5 中」、「C-004+C-005+C-006 增量未 commit」未含 C-007 | 会话记录与检查点滞后于现稿 | 主理人（收口时补记） | 待处理（建议） |
| PJ-R6-06 | ①产物 | 建议 | `prototype/index.html:10938` todo 段 `const m_pad = n => String(n).pad(n.length ? n : n).padStart(2, "0")` —— `String.pad` 不存在，一旦调用即 TypeError；全文件 0 调用点（仅 ：11539 导出 getter 引用）= 死代码；原模块文件已 git rm，无法核对是否并入前即有 | 纯潜在（当前不触达）；若未来有人调用即崩 | 原型师 | 待处理（建议：修正或登记来源） |
| PJ-R6-07 | ④记录 | 建议 | CHG-P-009（prototype-changes.md:56-57）与 D-188 引「selfcheck :8833」，r50 实际读路径在 `tools/selfcheck.js:8859`（:8833 为 devHashAll 断言行） | 行号锚微漂 26 行；内容锚（改道语义）正确 | 原型师 | 待处理（建议） |

建议级观察（不入问题表）：09 图「今日总览」标题呈浏览器**默认蓝色 focus ring**（r66 焦点管理落焦 + D-189② 补环的功能性产物）——与暖纸令牌不符，建议后续视觉轮把程序化落焦的 `:focus` 样式化（非阻塞；09 图同时补上了 round-5 登记的总览空态缺口）。

## 未验证项（如实列明，不冒充）

- 六闸终跑全 exit 0 / mutation 661/661：CHG-P-009 与 D-189 记录采信，本席未复跑（任务约束不跑重型闸门）；闸内关键断言语义已逐条源码核对。
- `git diff --stat docs/requirements/*/history/`：无 Bash 未执行；以 history 内容零污染扫描替代（见⑤）。
- kit 内联 L1 与 `docs/requirements/kit/prototypes/core.js` 的**逐字节**一致性：结构级抽验（首尾段/UMD/目录表），未 diff；无闸门绑定该副本一致性（selfcheck L1 边界已把并入段排除）——列为 PJ-R6-03 同源的守卫空白，暂以「并入时机械拷贝 + 六闸绿」采信。
- date-assert 18/0、unit-assert 53/0 实跑：记录采信（断言条数与脚本实测计数吻合：date-assert eq 18 条逐条点数一致）。
- 模块业务逐条走查：CHG-P-009 未验证项 2 如实登记，本轮未做（属后续模块走查轮）。

## 总评与下一步

**REVISE（阻塞 1 条，一行修订量）**：修掉 PJ-R6-01 即可收口。PJ-R6-02/03 为守卫补强建议（各 ~1-3 行）；PJ-R6-04/05 与 round-6 收口动作天然重合（收口时一并做最省）；PJ-R6-06/07 顺手登记。
收口顺序建议：分析师修 PJ-R6-01（todo/handoff :14 一行，与 prd:322 对齐为「已改道、实跑 18/0」）→ 原型师视授权捎带 PJ-R6-02/03 → 主理人补 conversations C-007 收口段 + WORKING-CONTEXT :111/周期表 → 快闸复跑（selfcheck / verify-optimize / minicheck）→ 收口注记入 C-007。

---

## 主理人后记（2026-11-04 午前 · 变异假绿勘正）

评审时点之后、本轮收口之前发生的后续，如实补记：

1. **PJ-R6-01/02/04/05/07 已全部修复**（主理人落）：handoff:14 对齐「已改道 18/0」、export `${…}` 改**起始放行**、四模块 requirements-changes 补 D-188 换道登记、conversations/WORKING-CONTEXT 收口段、行引 :8833→:8859。
2. **变异闸假绿拆穿**：原型师初报「661/661 漏网 0」不成立——闸门运行期改文件致文档数字漂移产生全员假击杀；主理人定向复验抓出 **M26/M28/M103 真漏网**（评审⑤维度「采信 CHG-P-009 记录」的边界由此显现：内容闸绿 ≠ 变异真绿）。类修复（mainCss 提取器等）后**六闸全 EXIT=0、661/661 真绿**，主理人独立复验（selfcheck 9445 行 + 三条定向 3/3）。
3. round-6 各维结论维持；PJ-R6-03/06 挂 WORKING-CONTEXT 未决表，另增 GATE-HARDEN（mainScript 提取器 + undefined 键盲区规则入册）两项防御性遗留。
