# Round-7 修复轮评审（2026-11-04-2 原型+文档 · 评审官复核）

- 评审对象：round-7 修复轮全部产出 —— 原型侧 R7-P-01~07（依据 `../2026-11-04-round7-click-through.md`）、文档侧 R7-D-01~25（依据 `../2026-11-04-round7-doc-sweep.md`）、收口同步 3 份 handoff、tools/ 闸门重锚。
- 评审方法：① `git diff`（HEAD `6083a06` → 工作区）逐文件核对；② 源码 grep / 行号定位；③ **六闸本席实跑**（命令与结果见 §五）；④ M320 变异杀死**独立复现**（克隆副本＋应用变异＋跑 selfcheck）；⑤ **真实浏览器实测**（本席启动 `python3 -m http.server 8899` 于 prototype/ 目录，ZCode 内置浏览器真实点击链路，验完已停服）。
- 总判：**REVISE**。修复主体真实落地（原型 7 项、文档 25 项、六闸全绿均可复现），但**修复引入 1 项高严重级新缺陷**（RV-01：待办模块顶栏返回键点击后整屏空白），须下轮修复后方可收口。

## 一、原型侧逐项（R7-P-01~07）

| 编号 | 判定 | 证据 |
|---|---|---|
| R7-P-01〔P0〕四模块导出断链 | **PASS** | ① 源码：四处导出全部去壳为直挂 getter 映射——`prototype/index.html:10847`（__M_LEDGER__）、`:11458`（__M_TODO__）、`:12695`（__M_WEIGHT__）、`:15157`（__M_KIT__，且已移入页面层 IIFE 内，`render();` 之后，补修注释 :15153-15156 说明了原外壳掩盖作用域断链的机制）；`get:function(){return` 全文仅剩注释 1 处（:15155）。② 静态全量对账：本席 python 提取全部内联 `__M_*__` 引用与四处导出映射交叉核对——**107 处内联 handler 引用（todo 23 个成员 / weight 33 个成员）全部在导出映射中，缺失 0**（命令：`grep -o 'on[a-z]*="__M_...'` + 导出映射正则解析，输出 `MISSING: NONE`）。③ 运行时（浏览器实跑）：`__M_TODO__.go` / `__M_WEIGHT__.go` / `__M_LEDGER__.render` / `__M_KIT__.nav` 全部 `typeof === "function"`；`__MERGE_MODULE_ERRORS__` = `[]`；真实点击：总览待办卡 → 任务卡（inline `__M_TODO__.openDetail('t1')`）→ 落 `mp-todo-detail`；瘦了么「记一笔」CTA（`__M_WEIGHT__.openAdd()`）→ 落 `mp-weight-add`。ledger/kit 段 0 内联引用（grep 实数），与走查记录「事件委托未受灾」一致。 |
| R7-P-02〔P1〕记账落点旧演示页 | **PASS** | 源码：`S.page` 初始 `"home"`（:9803）；`renderToolbox()`（mp-toolbox-entry）整体删除（git diff 确认 −41 行函数体），连带 render() 首分支、VIEWS「工具箱入口」、ACTS `open-tool`/`set-default`、导出 getter、shot 兜底（→home）；grep `mp-toolbox-entry`/`set-default`/`挑一个开始用`/`当前默认`/`已设为默认`/`完整工具箱页以` 全部 **0 命中**。运行时：`__M_LEDGER__.S.page === "home"` ✓。 |
| R7-P-03〔P1〕待办落点旧工具箱页 | **PASS（但见 RV-01）** | 源码：`S.view` 初始 `"list"`（:10891）；todo/weight 两处 `viewToolbox()` 删除、render 分支删、shot 兜底改 list/home（:11460/:12692）、走查面板「工具箱」data-go 按钮删（diff :2398/:2437 区段）、视图 ID 表前缀删。运行时：总览待办卡落 `mp-todo-list`（pg-todo 显示、`S.view="list"`）✓。weight 附项 `viewToolbox` 同批删除 ✓。**本项「落点修复」成立；但视图删除的连带清理不彻底，见 §四 RV-01。** |
| R7-P-04〔P1〕总览收支空态假话 | **PASS** | 源码：renderOverview 收支块改「演示账目在记账模块里 / 总览聚合读真实记账数据，随 ② 实现落地。」（diff :3465-3480 区段，含决策注释）；verify-optimize A8 重锚为正锚「演示账目在记账模块里」+ 负锚「还没记过账」不得出现（tools/verify-optimize.js:244-245），本席实跑该闸 **20 项全过 exit 0**。修法在「①桥接数据 / ②如实口径」中取②，已在 CHG-P-010 登记（含 DoD 95「台账」禁词规避说明）。 |
| R7-P-05〔P2〕「今天要做的事」重复 | **PASS** | 源码：正文行 `<div class="gt">今天要做的事</div>` 删除（diff :3468），sechead hint 保留（index.html:3507 `<span class="hint">今天要做的事</span>`）→ verify-optimize A8 的「今天要做的事」正锚由 hint 满足（实跑绿，无断言破坏）。 |
| R7-P-06〔P2〕表单分类必选标记 + 保存键判定 | **PASS** | 源码：分类标题加 `<span class="req">*</span>`（:3989）；`catErr`/`nameErr` 行内常显（:3992/:4001-4002）；保存键 `${f.cat&&(f.name||"").trim()?"":"disabled"}`（:4018）；nameInput input 轻量同步不整页 render（:4773-4783）。闸门重锚：selfcheck DoD 76 场景补 name + §5.2 F2.1 三态断言（diff tools/selfcheck.js，实跑 272 项绿）；mutation M320 from 锚同步（见 §五）。**运行时实测**（真实点击链路）：空表单 → 保存键 disabled + catErr 可见「请选择物品分类（保存键禁用原因）」+ 分类标题带 * ✓；只填名称 → 仍 disabled + nameErr 可见 ✓；选分类（c_cos）+名称 → enabled ✓；缺日期组点保存 → 守卫 toast「请完善必填信息」+ 行内错误、数据无损（DB.items 0）✓；**补齐日期组保存成功（itemCount 0→1「评审牛奶」）→ 表单重置（name=""、cat 记忆预填 c_cos）→ 保存键恢复 disabled + nameErr 复现** ✓ —— 走查原述「重置后反而可点」已消除。 |
| R7-P-07〔建议〕杂项 | **PASS** | `<title>` 与文档头 h1 →「CC Helper · 整合原型」（:6/:2332-2333，运行时 `document.title` 实测一致）；今日指数 ` / 100`（:3393 diff）；说明⑧ 与 handleAction 注释去「右上角」方位词（:2348/:4379）；「返回今日总览」aria-label 与「‹ 总览」两种叫法并存未统一——R7-P-07 为建议级、修法未强制，可接受。 |

## 二、原型侧跳过项核对（SK-01~03）

| 编号 | 判定 | 核对 |
|---|---|---|
| SK-01 dom_probe（npm run check:dom） | **理由部分不成立（LOW，登记债）** | 「非六闸手动探针、`?shot=tools` 目标页自 D-186 起退役、断言与 IA 演进脱节」——成立（tools/dom_probe.js:96 `dumpDom("tools", true)`，断言①-⑦ 全部针对已退役工具箱页）。但「**本轮删除的模块段 mp-toolbox 不在其探测路径**」不成立：探针 dump 全 body DOM，修复前 todo 模块初始 `S.view="toolbox"` → `viewToolbox()` 渲染进隐藏的 `#mtd-viewport`，**在 `?shot=tools` 加载时同样进入其 DOM dump**（本轮改初始 list 后该路径内容已变）。「未跑未改」的处置本身可接受（探针自 D-186 起已整体失真，非本轮新增债），但技术理由需更正，且 dom_probe 重锚/退役应登记为待办。 |
| SK-02 weight 面板「（工具箱内）」措辞 | **理由成立** | 该文字确在（index.html:2434「CC Helper 里的第 3 个工具（工具箱内）」）；确非 R7-P-01~07 / R7-D-01~25 清单项；走查面板「工具箱」按钮已清（diff 确认）。最小 diff 保留可接受，留待下轮统一清旧 IA 措辞。 |
| SK-03 死 CSS 规则 | **理由成立** | 死规则确在（#pg-ledger .toolshead :873-879、#pg-ledger-rev :1149-1155、#pg-todo .toolshead :1417+、#pg-weight .tcard 等）；「留着无害」属实（选择器有 #pg-* 作用域前缀，不命中任何现存节点）；「删除引发行数锚连锁漂移」属实——本项目行数锚体系（handoff §3.1/§3.3、README、mutation-check M 锚）对行数敏感，本轮已因删视图 15305→15201 连锁重锚 5 处。范围裁量合理。 |

## 三、文档侧逐项（R7-D-01~25）

| 编号 | 判定 | 证据（均为本席 git diff / 实测核验） |
|---|---|---|
| R7-D-01〔阻塞〕project/handoff 整份 | **PASS** | 五个修法分支全落地：①版本链补 IA-1 稿 2026-11-03-5 与 2026-11-04-2（handoff 头部 + 产物表）；②:8 位置补 D-188 整合原型 + `pages/tools` 待②注记；③就绪行改「§4.4 IA-1 稿已重写 / §5.8 已退役·留档 / §5.9 冷启动第一页」；④「需求就绪·待②实现」节由「无直接待②项」改写为 D-185/D-186/D-187 三行登记表（含现状差距与验收可观察结果）并保留旧口径错误警示；⑤评审维度更新至 round-6/round-7 状态。行数锚 15201 与 `wc -l prototype/index.html`=15201 一致。 |
| R7-D-02 README 架构 | **PASS** | README:7-9 改「今日总览冷启动第一页 / 五模块入口 / 三项生产端待②」，倒计时占位句删除，指针改 project/prd §4.4。 |
| R7-D-03 project/prd §5.9 F9.5 | **PASS** | :168-174 按 D-188 整体改写（四模块容器真导航、「仅小程序端」清零、防谎言红线由真导航承接）；版本头补 2026-11-04-2。 |
| R7-D-04 expiry/prd :343-344 | **PASS** | 改「整合原型（D-188）已并入记账/待办页面…入口卡真导航」，时点口径注记到位。 |
| R7-D-05 project F-01 旧 IA 验收基线 | **PASS** | 头部统一头注（B 项整体失效 / A2/A8 改写 / C11/C12 失效 / 现行权威指向）+ 验收表 B1-B8、A2、A8、C11、C12 **逐条**标失效并给继任验收（verify-optimize 现断言），与走查建议修法逐字对应。版本 2026-11-04-2。 |
| R7-D-06 todo F-04 角标承载面 | **PASS** | F-04「### 工具箱角标」节改「今日总览入口卡角标（承载面已随 D-186 移交）」，F-04-AC-06 改「打开今日总览…『待办』入口卡右上角角标 5 / 原 mp-toolbox 历史视图」；连带 todo/handoff 第三批 #10 补同款失效注记（#15 已有）。 |
| R7-D-07 resolveDefaultTool 措辞 | **PASS** | expiry/prd:339 与 todo/F-08:35 两处均改「终态移除交 ②（L1 成员随 ② 清理）；清单以 core.js 实导出为准」；本席实测 `prototype/core.js:71`（定义）/:1129（导出成员表）`resolveDefaultTool` 仍在（2 命中）——新措辞与代码现状一致。 |
| R7-D-08 kit/research 五处 | **PASS** | :136/:232/:682/:684/:714 五处均加「〔⚠️ 2026-11-03 D-185 后占位已移除，本行为…时点口径〕」短注；:112/:663/:752 历史拍板记录按建议保留未动；流水在 kit/history/research-changes.md 本轮条目。 |
| R7-D-09 expiry/handoff :46 L3 口径 | **PASS** | 改「§0 基线 14 条 + §5~§21 二期补充 105 条 = 119 条」，并注明与 README:128、根 handoff:63/:149/:439 一致——文件内部矛盾消除。 |
| R7-D-10 根 handoff 头注 | **PASS** | :9 追加「2026-11-03 IA 重构后上段已过时」追注 + 现行架构指针。 |
| R7-D-11 expiry/handoff 版本链 | **PASS** | 版本链补 2026-11-03-7（C-006）与 2026-11-04-2；:17 产物表原型行改「整合原型 2026-11-04-1 起·2026-11-04-2，15201 行…不再『未走查未目视』」；:39/:41 评审维度行同步改写。 |
| R7-D-12 README:109 verify-optimize 项数 | **PASS** | 改「20 项（…2026-11-04-2 实测）」；本席实跑 `node tools/verify-optimize.js` 输出「✅ 专项验证全部通过（20 项）」exit 0——数字属实。 |
| R7-D-13 README:144 DoD 94 描述 | **PASS** | 「工具箱引导文案（F8.1 两种默认状态下恒显）」→「（DoD 94 反转断言：…不得再出现）」，与 expiry/prd:2112-2116 已决口径一致。 |
| R7-D-14 todo/platform-risks:3 撞号 | **PASS** | 改「注册表第 3 个工具〔D-169 序：保质期管家 → 记账 → 待办…〕」+ 承载面注记，撞号消除（ledger 侧仍「第二个」，序与 D-169 一致）。 |
| R7-D-15（文档侧跳过） | **跳过理由成立，且实质已由原型侧修复** | ① 任务边界「明令不改 prototype/」成立；② R7-P-02 推翻「不可达死代码」判定属实（走查记录 R7-P-02 升 P1 在案）；③ 其指认的四处残留——:9844 set-default 按钮、:9855-9857 DoD 94 引导文案、:10546 toast、todo 段 mp-toolbox——本席 grep 实测全部 **0 命中**（`set-default`/`已设为默认`/`挑一个开始用`/`当前默认`/`mp-toolbox`），已随原型侧 renderToolbox/viewToolbox 删除一并清除；④ 「GATE-HARDEN 登记」分支归主理人维护文件的判断与走查报告同款，成立。ledger/handoff:67 的 `mp-toolbox-entry`「历史视图」标注在视图删除后仍为真陈述（历史记录语义），无需回改。 |
| R7-D-16 GLOSSARY:602 | **PASS** | 改「区分保质期管家（物品）、记账（金额）与本工具（动作）等模块的记录边界」+ 失效注记。 |
| R7-D-17 ledger/F-01:25 | **PASS** | 改「回**今日总览**…D-186 起，原『回工具箱』随 P7 退役」，与整合原型 `aria-label="返回今日总览"`（index.html:3595 区段）一致。 |
| R7-D-18 GLOSSARY:42-43 | **PASS** | r62 口径行加「（⚠️ D-185 后无对象…r62 时点历史口径）」短注，与 :41 注记顺读一致。 |
| R7-D-19（文档侧部分） | **PASS（文档侧）；WORKING-CONTEXT 分支跳过成立** | design-direction.md / design-tokens.md 头部各加 D-185/D-186/D-187 统一头注（对齐 ux-spec 式样，含 design-tokens「倒计时功能措辞勿动」的区分警示），行数 43→49、1596→1610 已回写 project/handoff；实测计数留存于根级 requirements-changes 本轮条目 ✓（已读，含逐文件计数）。WORKING-CONTEXT.md 属主理人维护文件、文档修复师无权写入——与 R7-D-15 同款判断，成立；该项移交主理人。 |
| R7-D-20 承载面轻残留批（7 处） | **PASS** | 逐处实测：project/platform-risks.md:3（范围句改「项目外壳…原『工具箱外壳』为 D-186 前称谓」）、todo/platform-risks.md:43（角标承载面注）、weight/platform-risks.md:71（改名成本落点注）、weight/prd.md:94（O4「工具箱一键进入」注）、weight/F-01:19（「≤3 次点击」称谓注，路径步数不变）、weight/design-direction.md:20 与 design-tokens.md:37（生产端行锚随②迁移注）——全部落地。 |
| R7-D-21 todo/F-07 四处 | **PASS** | :47 存储内容 / :51 备份导出行 / :96 导出内容 / :142 F-07-AC-08 均补「随 D-187 自然满足」注记，与 F-08:37/:82 同款。 |
| R7-D-22 kit/F-01 两处 | **PASS** | :20 承载面改述（今日总览「模块入口」区、KIT-B3）+ F01-B5 改「目录项自身占位语义」并指向 GLOSSARY 通用规则。 |
| R7-D-23 根 handoff:217 save 23 | **PASS** | 改「现为 21 处（D-186/D-187 后 −2…r25 时点原为 23）」；本席实测 `grep -c "save(DB"` prototype/index.html = **21**（17+4）——与 :204/:208 表一致，内部矛盾消除。 |
| R7-D-24 根 handoff 生产端现状断言注 | **PASS** | :175 第四闸描述两处（DoD 29 / DoD 66/94）与 :439 C16 描述均加「生产端现状断言，随 ② IA 改造失效重锚〔D-186/D-187〕」。 |
| R7-D-25 35 vs 36 页数 | **PASS** | 根 handoff:438 改「**36 页（app.json 实测 2026-11-04**：expiry 6 + tools 1 + kit 10 + weight 7 + ledger 6 + todo 5 + overview 1；r63/r64 时点 35〔overview 未加〕；② 删 pages/tools 后回 35）」。**本席独立实测** `miniprogram/app.json` pages 数组 = 36 条，逐目录计数 expiry(home/add/detail/settings/category/alert)=6、tools=1、kit=10、weight=7、ledger=6、todo=5、overview=1——与文档新口径**逐项一致**；:81 与 README:41 的 36 本就正确。 |

### 收口同步（3 份 handoff）

**PASS** —— project/handoff.md（R7-D-01 整份重写 + 2026-11-04-2 版本链）、docs/requirements/handoff.md（:9/:81/:102-103/:175/:205/:217/:438-439 + 行数锚 15305→15201、selfcheck 9445→9460、mutation 6374→6376）、expiry/handoff.md（版本链 + :46 + 原型行）三份均实改（git diff 逐行读过）；行数锚与本席 `wc -l` 实测全部一致（index.html 15201 / selfcheck.js 9460 / mutation-check.js 6376 / core.js 1143 / minicheck.js 11624）。

## 四、修复引入的新问题（REVISE 项）

### RV-01〔HIGH〕待办模块顶栏返回键 `go('toolbox')` → 整屏空白（旧视图删除的残留引用）

- **位置**：`prototype/index.html:11045`（列表视图 appbar「‹」）、`:11061`（空态视图 appbar「‹」）、`:11179`（export/设置视图 appbar「‹」）——三处 inline `onclick="__M_TODO__.go('toolbox')"`。
- **机制**：本轮删除 `viewToolbox()` 及 `render()` 的 `toolbox` 分支，但未同步这三处引用。`go(v)` 直接 `S.view=v; render()`（:11268），render() 对 "toolbox" 无分支 → `html=""` → `V.innerHTML=""`。
- **运行时复现**（本席浏览器实测，真实点击）：总览 → 待办卡（落 mp-todo-list，默认视图）→ 点列表顶栏左侧「‹」→ **待办视口 innerHTML 2686 字节 → 0，整屏空白**；`S.view="toolbox"`；且因「隐藏不销毁」语义，**退出总览再进待办仍落空白屏**（状态保留），300ms 后 MutationObserver 在模块页根部补挂「‹ 总览」浮标（`mnavPresent: true`）——用户可借此逃生，但主返回控件坏、屏幕空白，属用户可见的交互断裂。
- **影响面**：待办模块**默认落点视图**（R7-P-03 修复后的主入口页）的顶栏一级返回控件；空态与设置两视图同病。姊妹模块无此问题：ledger 返回键走 `data-act="back"`→`go("home")`（:9941 等 4 处）、weight 走 `data-act="back"`（:12837）→ 均落仍存在的视图。
- **修法建议**：三处 `go('toolbox')` 改为退出到总览（与注入浮标同款 `__MERGE_NAV__.exit()` 路径）或模块内合理落点；修复后补一条断言（如「todo 段不得再出现 `go('toolbox')` 字面量」负锚）防复发——本轮正是「grep 断言不可能捕获内联 onclick 死引用」的同类盲区（走查记录 R7-P-01 静默性同款）。
- **判定**：R7-P-03 的「默认落点」修复本身成立，但作为其直接连带的三处引用未清理，按「修复引入的新问题」记 REVISE（HIGH）。

### RV-02〔LOW〕SK-01 跳过理由的技术细节不成立（见 §二）——dom_probe 重锚/退役应正式登记为待办，避免「不在探测路径」的错误认知留存。

### RV-03〔LOW / NOT-VERIFIED〕「U+FFFD 复扫：1 处」无法定位

- 回报称复扫余 1 处。本席全仓扫描（排除 .git/node_modules；含未跟踪新文件）：**项目文件（docs/ prototype/ tools/ README 等）U+FFFD 字节 0 命中**；唯一命中在 `.zcode/` 内部目录（workflow-runs/workflow-drafts/doc-migration 备份，16 文件，非项目交付物）。方法学自证：`git show HEAD:tools/_chief_patch58_atomic_write.py | grep -c` = 1（旧版确含）→ 当前文件 0（本轮已修），合成样本检出正常。回报的「1 处」在当前工作区不可复现——可能是扫描时点差异或口径差（如含 .zcode），请主理人核对来源；**不影响交付质量**（项目文件实测 0）。

## 五、六闸与锚重锚抽验（本席实跑）

| 闸 | 命令（本席逐条实跑） | 结果 |
|---|---|---|
| 自检 | `node tools/selfcheck.js` | **exit 0，`✓` 断言计数 = 272**（grep -c '^  ✓' 实数）——与回报及 README「272 项」一致 |
| 文档覆盖 | `node tools/dod_coverage_check.js` | **exit 0**，「✅ 无阻塞问题」 |
| 第四闸 | `node tools/minicheck.js` | **exit 0，`✓` = 184** |
| 变异预检 | `node tools/mutation-precheck.js` | **exit 0**，「全部 661 条变异的锚点均可用（无死变异）」 |
| 优化专项 | `node tools/verify-optimize.js` | **exit 0，「✅ 专项验证全部通过（20 项）」**（R7-D-12 的 20 实测成立） |
| 导出 | `node tools/export_prototype.js` | **exit 0**，自包含 ✅、渲染验证 ✅（产物 dist 已再生） |

- **锚重锚真实性**（tools/ git diff 逐行核读）：① verify-optimize A8 双锚重锚（R7-P-04）；② selfcheck DoD 76 场景补 name + §5.2 F2.1 三态断言（R7-P-06）；③ mutation-check M320 from 锚同步为新判定式（tools/mutation-check.js:2435-2444 区段，含 R7-P-06 重锚注记）；④ 行数锚经 sync_docnums 收敛（index 15305→15201 / selfcheck 9445→9460 / mutation 6374→6376，本席 wc -l 全部对上）。
- **M320 变异杀死独立复现**（与 mutation-check 同机制）：`cp -Rc` 克隆仓库（含 tools/prototype/docs/miniprogram）→ 对副本应用 M320 from→to（**锚在当前源码唯一命中 1 次**）→ 跑副本 selfcheck → **exit 1，目标守卫红：「✗ 未选分类时保存按钮置灰（§5.2 F2.1…）→ 未选分类时保存按钮应置灰（PRD §5.2 F2.1）」**（副本另有 .gitignore/config 缺失的拷贝假红，与判定无关）。重锚后的守卫确有区分力，非假绿。与 CHG-P-010 表内登记的「副本杀死验证：恰 1 项红」一致——**记录真实存在且可复现**。
- 全量 mutation-check（661 条 × selfcheck）本轮未跑：CHG-P-010 已如实登记「未跑…按指令留主理人」，回报六闸亦只列「变异预检」——口径诚实，无虚报。
- 本轮六闸实跑期间未启动其他重型任务；浏览器实测用的 8899 静态服务已停止（`pkill` 后 `lsof` 确认 0 监听）。

## 六、结论

- 原型 7 项 + 文档 25 项 + 收口 3 份 + 六闸 + 锚重锚 + M320 杀死：**42 项核验通过**（含 2 项跳过理由成立且实质已处置：R7-D-15 / R7-D-19-WC；SK-02/SK-03 成立）。
- **REVISE 1 项（RV-01 HIGH）**：待办模块三处顶栏返回键 `go('toolbox')` 残留 → 点击整屏空白，且位于修复后的默认落点视图；须修复并补防复发断言后方可收口 round-7。
- LOW 2 项：RV-02（SK-01 理由细节更正 + dom_probe 债登记）、RV-03（U+FFFD「1 处」来源待核，项目文件实测 0）。
- 下轮建议顺带：weight 走查面板「（工具箱内）」旧措辞（SK-02 留存）；「返回今日总览 / ‹ 总览」叫法统一（R7-P-07 余项）——均为建议级。

（U+FFFD 自查：本文件写入后经字节级扫描，U+FFFD 命中 0。）
