# 沟通记录 · 2026-11-03 整体梳理评审与 A 档修正

- 文件用途：本次「再整体梳理一遍现有需求和原型，看是否有可调整优化的地方」会话的逐轮沟通与执行记录（continuity.md 规范；C-ID 逐轮追加，只追加不覆盖）。
- 入口：fused-mp-req-team「仅评审/梳理」→ 用户授权后转「业务规则/文档局部修改（WF3）」。
- 前置状态：文档迁移批 A–F 已收口并合入 main（`git log`：42abf8c 迁移 + 6af0c60 修复）；台账至 D-165。

## C-001 · 2026-11-03 · 整体梳理评审（两位评审官并行）

- 用户原话：「再整体梳理一遍现有需求和原型，看一下是否有可以调整优化的地方」。
- 主理人恢复 WORKING-CONTEXT，盘点规模：六模块 prd 5,064 行、40 份 F 文档 5,468 行、5 个原型入口 9,786 行。
- 派发：评审官①（expiry + project）、评审官②（kit/ledger/todo/weight 含横向一致性），cycle-id `2026-11-03-overall-review` round-1；**无渲染截图、静态核验、只读不改**。
- 产物：六模块 `history/reviews/2026-11-03-overall-review-round-1.md`（主理人实测六文件均存在、问题表合计 23 条）。
- 结论：六模块**需求侧无新增阻塞**；总评均 NOT-VERIFIED（驱动项：原型视觉无渲染 + 平台真机项 + expiry/project 需求稿从未正式评审）。新发现：EX-RV-01~03、PJ-RV-01~03、kit R-23/R-24、ledger R-21~R-25（横向）、todo R-08/R-09、weight R-21/R-22。
- 已登记未决项逐项核实：全部仍成立；LP-02 现状变化为「已实现待真机」；TODO-Q03 后果加重（R-08：备份 `exportPayload` 亦无 todo 键）。
- 主理人汇总为三档：A 档 8 条文档级修正（无需拍板）/ B 档拍板项（TODO-Q03、Q-A23/H7、VIS-01、CONFIRM-01、PJ-RV-01 等）/ C 档证据缺口（视觉走查轮）。

## C-002 · 2026-11-03 · 用户授权执行 A 档 → D-166

- 用户原话：「先把 A 档处理掉」。记台账 **D-166**。
- 派分析师执行 8 条：EX-RV-01（F-01 色值归属指针 + 8 处旁注，选方案 B 保原文与对比度实测依据）、EX-RV-02（F2.8.6 枚举补 `not_extracted`）、EX-RV-03（F-04-AC-01 改「无独立 DoD、规格正文直读」，handoff 计数口径联动）、PJ-RV-02（§5.9 块 4「前后 7 天」+ F9.2 唯一权威 + F-01 A-2 改指针）、weight R-21（prd §10 / design-direction 两处 D-164 指针）、kit R-23（F-01 新增 AC-07，prd G-1 改指针）、PJ-RV-03（project F-01 头部编号体系说明）、ledger R-22（ledger F-03/F-04、todo F-01/F-06、weight F-03 五处按 D-165 三分类模板重述，**行为零改动**）。
- 配套：6 模块 requirements-changes 追加、6 模块 handoff 版本标识 2026-11-03-1 与受影响 F 文档「待复核」、weight prototype-changes 记设计方向指针代改。
- 分析师回传风险：执行中 3 处乱码与 1 处误删均已即时修复；闸门锚点改前逐点 grep tools/ 零冲突；需主理人同步改脚本清单为空。
- 主理人验证（本席实跑）：`git diff --stat` 27 文件 +135/−51；U+FFFD 扫描零命中；受保护文件（ux-spec/expiry prd/tools/miniprogram/prototype/台账/工作共识）零被动；文档闸门串行六项 **exit 0**：selfcheck 全部自检通过、dod_coverage 无阻塞、docnums、minicheck 小程序守卫全部通过、mutation-precheck 661/661 无死变异、verify-optimize 20 项。`t11-check` 为迁移期探针（校验 tools/ 路径同步），本次未动 tools/ 不适用；npm 单测与文档改动无关未跑。
- 主理人复核 diff：8 条逐一落地、措辞与依据一致、产品行为决定零改动。
- R-22 衍生 ⏳（分析师未动手、登记未决表）：①todo 权限弹窗是否补「去设置」按钮；②weight 权限提示是否补「去设置」；③ledger F-03 语音侧规格「去设置」vs 实现「改用手动填」（LP-01 跟踪）；④todo 实现弹窗文案与规格文案出入（TP-03 真机核对）。
- 未 git commit（用户未授权）。

## C-003 · 2026-11-03 · 用户全量拍板 B 档 → D-167~D-181，启动全流程落地

- 主理人向用户逐项详述 24 个待拍板项（四组：产品行为与数据 / 视觉 / 范围确认 / 文档口径与工程整理），每项给现状、选项、建议与原因；补证两项：实现端 `overview/index.wxml:174` 已有块⑦「全部物品」（PJ-RV-01 为规格漏登记）；todo F-08 自述排序依据已失效、ADR-001 未锁顺序（TODO-Q04）。
- 用户原话：「全部按照你的建议来，走一遍 fused-mp-req-team 全流程，并最终落地需求文档和原型」。
- 台账：D-167~D-181 十五条 + D-110 注记（ADR-F01）；先落盘再派发。
- 边界：代码类改动（D-167 备份键与设置页区块、D-168 权限按钮）属 ② 开发团，本轮在 handoff 登记「需求就绪 · 待②实现」；miniprogram 注释旧称谓不在本轮。
- 派发计划：分析师 A（产品决定落地）∥ 设计师（令牌映射、色板回写、§5.5/§6.2）∥ 平台席（H7 收口）→ 分析师 B（TERM-01 措辞、CONFIRM-01 weight 清单、L3 草案）→ 原型师（四原型补绘、主原型阴影、view-id 锚点）→ 截图 + 设计师目视 + 评审官 round-2 → 主理人闸门与收口。

### C-003 执行记录（2026-11-03 07:16–09:45）

- **首轮派发**：平台席（H7 → D-175 收口，`project/platform-risks.md:157-166` + 新建 `platform-changes.md`）完成；分析师 A 与设计师首次派发撞 5h 配额（07:16，重置 07:20:56）——实际已部分写盘；07:21 重派后新代理逐文件回读核验并补齐缺口（分析师 A：6 模块规格 + handoff「需求就绪 · 待②实现」节；设计师：四模块补绘映射节、ledger 生产色板 16 类登记、§5.5 工具名 18px 无衬线、§6.2 留档标注、weight `--wt-*` 裁定废除）。
- **§16.2 受阻项主理人亲做**：分析师 A 上报 DoD 97（`tools/selfcheck.js:5948-5978`）断言「#8 必须保持未决」与 D-172 冲突且绕不开。主理人裁定：闸门守的是「不被悄悄改回去」，用户显式拍板属有据变更 → 三方原子同步：prd :3444 改已决行式（保留「显式授权」门槛）、:2082 计数 21+1；根 handoff §6.4 20→21 条（加 #8 行）/ §6.5 2→1 条、:369 同步；selfcheck DoD 97 注释与断言改「#8 已决不恢复、未决集 =[21]」；`sync_docnums` 回填 selfcheck 行数 9283→9292。六闸复跑 exit 0。
- **分析师 B**：TERM-01 §8.1 新权威句（:946-948）+ 活文档 33 行称谓统一（有意保留项分类列明；根 handoff :170 与 tools/ 断言名不动）；CONFIRM-01 weight 第一批 9 条（`weight/handoff.md`）；L3-UX01 七条草案（`project/research.md` §四）；PRJ-HIST01 附录移归；expiry §十一 受阻解除登记。
- **原型师**（后台）：五 HTML 补绘到位——主原型 3 处原位替换行数 3455 不变、四模块 `:root` 全换 + `:root` 外残留 + kit 3 变量改名 + weight `--wt-*` 删除/BMI 五停/SVG 四色 + todo 去 Outfit；49 处 `data-view` 锚点（kit 代拟 `mp-kit-<page>` 10 名）；四模块各加仅 `?shot=` 生效的走查钩子；21 张截图 `/tmp/shots-20261103/`；自测 grep 全零残留。
- **主理人收尾项**：`.gitignore` 加 `.zcode/` `.workbuddy/`（MIG-GIT-01）；`tools/_chief_snapshot_r15.py` 头部失效注释（MIG-E01）；台账 D-070 加 D-175 收口注记（平台席发现）。
- **设计师自评**（20/22 张目视，02/03 解析失败）：四模块 + 主原型 01/04 通过；映射外补齐全部认可；**收入色建议维持 `#436d54`**（`#2E7D5B` 与「餐饮」分类色同值，同屏撞色）；BMI 五停维持。
- **评审官①②（round-2）**：全部决定按口径落地、**零 REVISE**；expiry 需求 PASS；todo 视觉独立目视 PASS；ledger/weight/kit 视觉部分目视（9 张右缘裁切 R-26）；project 视觉部分目视。建议级 ~20 条同构：权威落点正确、派发时状态注记未回扫（EX-RV-04~07、PJ-RV-04~06、R-27/R-28/R-29、R-10/R-11、weight R-23/R-24、kit R-25）。裁定：ledger view-id 以 11 命名为准；kit 采纳 `mp-kit-<page>`。
- **注记回扫**：分析师（EX-RV-04~07、PJ-RV-04、PJ-RV-05 handoff 部分、R-28 handoff 部分、R-27、R-25 对照表、R-10「对齐中」、6 条日志）；设计师（PJ-RV-05 design-* 含 ② 顺带收口、R-28 design-*、R-11、R-25 :76、收入色设计席建议正式登记 ledger design-tokens「五」）。**主理人裁定接受残留**：`expiry/prd.md:2894`（M306 整行锚）。
- **round-3 中断**：原型师续旧代理 → 「exceed quota limit」（该代理首轮已 2000 万 token）；改派全新代理 → 同样配额错误（09:43）。主理人停止重派，登记 ROUND3-01，保存任务书如下。
- **终态**：六闸 exit 0；81 文件（67 改 + 14 新建）U+FFFD 零命中；行数守卫全部不变；**未 git commit**。观察项（未处理）：设计师在 `project/prototypes/design-tokens.md:262` 用删除线留档旧注（documents.md 不建议当前稿含删除线，建议下轮改为纯当前句）。

### ROUND3-01 原型师任务书（恢复时派**全新** `fused-mp-req-prototyper`，版本 2026-11-03-3）

> 背景：四模块 + 主原型已按 D-176/D-179 补绘（2026-11-03-2，记录在各模块 `history/prototype-changes.md`）；round-2 零色值缺陷、todo 视觉 PASS；缺口如下。截图器：主原型 `tools/shot_prototype.js`；四模块 `prototypes/prototype.html` 文件末尾已有 `?shot=<view>` 钩子（用法见 prototype-changes 原型师条目与 `/tmp/shots-20261103/` 文件名）。
> **A 修裁切（R-26）**：ledger/weight/kit 9 张右缘裁切——先判因（取景：`--window-size`/`--hide-scrollbars`/`--force-device-scale-factor=2`；页内溢出：修 CSS 距屏缘 ≥12px，日志写明是补绘引入还是既有），修后 12 张模块图同参重拍。
> **B 补拍**：ledger stats 下滚（合并桶说明 + 近 6 月柱状图）；ledger 加 2–3 条收入种子 → 首页列表 + 统计「收入」tab（`#436d54` 终值证据）；主原型 02-overview 消 focus 蓝框（钩子里 `activeElement.blur()`，**index.html 行数 3455 不变**）；03-home 重拍。
> **C 小修**：todo `prototypes/prototype.html` ~:585-589 设置区块删「清除已完成」按钮（D-167 两动作；`clearDone()` 若列表页复用则保留）；weight 文件头补「当前版本 2026-11-03-3」；kit 锚点注释「代拟」→「已采纳（R-25）」。
> **D 输出**：`/tmp/shots-20261103-r3/{main,todo,ledger,weight,kit,normal}/`；自测 grep（`#3F8265`/`wt-`/`Outfit`/`rgba(77,48,69` 全零、`data-view` 不减、两 core.js 零改动）；各模块 prototype-changes 顺序追加；每文件查 U+FFFD；不写「视觉通过」。
> **随后**：SendMessage 评审官① `agent_4b1c90db…`（主原型 02 复拍 + btn-primary 页目视 + :262 删除线观察）与评审官② `agent_b35009fa…`（12+3 张重拍目视、收入色终值、R-10 核验）做 round-3 限定复核；若旧评审官代理亦撞配额则派新代理并附 round-2 文件路径。

### ROUND3-01 执行记录（round-3 恢复，2026-11-03 新会话主理人）

- **恢复核验**：新会话按 handoff 恢复；盘点确认上轮中断无部分产出（r3 目录未建/无 stash/原型五文件 mtime 仍为上轮补绘时点）；任务书锚点实测三处与交接稿出入已修正进派单（todo「清除已完成」实为两处 :440/:587、kit「代拟」md 侧已在注记回扫撤除仅 HTML 注释缺 R-25 注记、weight 文件头实为「v0.1」）。
- **派发波折**：首派全新原型师即遇服务端 500（死在开工前，仅建 r3 目录树且全空，实测确认无半成品）；重派全新代理完成。旧评审官代理 ID 在 handoff 中已截断，round-3 复核按任务书备选路径直接派**全新**评审官①②（附 round-2 文件路径），并行派发。
- **原型师 round-3（版本 2026-11-03-3）**：R-26 判因——9 张右缘裁切**全部取景原因**（headless Chrome 最小窗宽 500 CSS px：上批 `--window-size=390,844` 请求被钳制，页面按 500px 排版只截到 390px、右侧 110px 被切；todo 上批碰巧完整 = `fit()` 缩 0.55 后右缘 357px 落在裁切区外），**页内溢出 0 例、CSS 零改动、全部既有非补绘引入**；模块图统一 `--window-size=1024,1000` 重拍 12 张 + 补拍 3 张（stats-scroll 切上一月取合并桶不造数 / home-income 注入 3 条收入 / stats-income）+ main 4 张 + normal 5 张 = **24 张**落 `/tmp/shots-2026-11-03-r3/`。改动 10 文件（todo :587 删设置区按钮〔:440 列表页按钮与 `clearDone()` 按约保留〕、weight :9 版本注、kit :2503 R-25 注记、ledger 钩子 3 新分支仅 `?shot=` 生效、主原型 :3406 `blur()` 行数 3455 不变、5 份 prototype-changes 追加）。自测五项过（三处禁用值非零均为既有不可改：todo `rgba(77,48,69` = 梅子紫 rgb 写法 D-176 有意保留、主原型 `#3F8265`×2 = 身份色冻结、Outfit×4 = 项目 design-tokens 明文 `.num` 用途；`data-view` 不减、core.js 零改动、U+FFFD 十文件零）。主理人抽验九项全部吻合。
- **评审官①② round-3（全新代理，只读）**：**全 pass、零 REVISE**。①主原型 4 张新旧逐项一致，PJ-RV-06 收口（旧蓝框在案→`:3406` 修复→新图无框）；btn-primary 本体目视 inconclusive（4 张图不含该场景，缺口自 round-2 延续；**判据更正：主按钮按 design-tokens :65/:973 为梅紫渐变 `--primary-grad`，非绿色**）；:262 删除线确认仍在、建议随下轮批处理。②15 张模块图逐张 pass（9 张裁切点全部消除、取景改 1024 后无新构图问题、kit chips 半显核实为设计内横滚）；**R-10 PASS 对齐 F-07**；**收入色规格核查无出入**（F-05:32 环图用生产色板恰是规格要求，收入色登记范围 = 金额文本 + seg 选中态——统计页收入 tab 不用收入色非缺陷）；weight voice-review 底景灰判为**真实渲染状态非伪影**（`viewVoice()` 无 review 分支落空台面，正常点击流同态；与 todo 横向不一致，建议级）。
- **评审文件落盘**（主理人整理两位评审官回传）：`project/history/reviews/2026-11-03-overall-review-round-3.md` + `ledger/history/reviews/2026-11-03-overall-review-round-3.md`（后者兼四模块横向集中件，todo/weight/kit 可引用）。
- **收入色终值落定（2026-11-03-5，主理人裁定）**：证据链齐备（设计席建议维持 + 评审官②目视 `mp-ledger-home-income.png` pass + 规格核查无出入 + 撞色坐实 `#2E7D5B` =「餐饮」PALETTE[0] 同值）→ **维持 `#436d54`**；回写 9 处：ledger `prototype.html:42` 注释、`design-tokens.md` 5 处（:13/:22/:67/「五」:72-74 定稿 + 证据链）、`handoff.md` 4 处（版本行 2026-11-03-5、F-05 行、:71、:94）。tools/ 断言核查：`#436d54` 相关断言均属生产小程序侧（绿环/DoD 40），与本次回写无冲突。
- **移交视觉走查轮（C 档，本轮登记不入未决表重复）**：①btn-primary 四视图截图（add/detail/categories/alerts，钩子需补前置态；判据用梅紫渐变规格）；②project design-tokens:262 删除线改纯当前句（原文移变更史留档）；③F-05-AC-15 合并扇区 vs 兜底色点可区分（本种子下无法目视）；④weight voice-review 遮罩下补 review 步台面分支（与 todo/ledger 拉齐）；⑤建议级：stats-income 环心金额行宽紧贴环孔内缘（实现期留意）、todo「导出待办 JSON」文案字面统一（可选）、mp-todo-export 视图补 1 张留证（非阻塞）。
- **终态**：本轮新增/改动 13 文件（2 评审文件新建 + 原型师 10 + 收入色回写 3〔prototype.html/design-tokens/handoff，其中 prototype.html 与 design-tokens 亦在原型师 10 文件外——ledger prototype.html 本轮两席各改一处注释/钩子〕）；六闸复跑与 U+FFFD 扫描见 WORKING-CONTEXT 本会话实测；**未 git commit**（用户未授权）。

## C-004 · 2026-11-03 · 用户三件拍板落地（D-182~D-184）+ 授权提交推送

- 用户原话：「1、全认可；2、L3 七条全选；3、等分」（回应 C-003 收尾转呈的三件待答：weight CONFIRM-01 第一批 9 条 / L3-UX01 七条勾选 / KIT-Q04 拼图切图比例）。
- 同会话前序：cycle 收口后用户授权「整理提交」→ `0775a01`（83 文件）落 main；首次直连 push 网络超时（github.com:443 75s 不通），改经本机系统代理 `127.0.0.1:7897` 单次参数推送成功（`6af0c60..0775a01`，未改全局 git 配置）。
- 台账：**D-182**（weight 9 条全认可 → PRD v1.0 定稿基线）、**D-183**（L3 七条全选 → 转誊 §21，二期 98→105、合计 112→119）、**D-184**（KIT-Q04 = 等分，= F04-B2 现实现）；合计 181→**184** 条。
- **主理人亲做（L3 转誊链，D-181 既定授权「勾选后主理人转誊」）**：锚点盘点先行——发现 `tools/docnums.js` 为纯模块（REGISTRY 由 minicheck :11602 import 对账，此前「node docnums.js」直接跑实为空跑 exit 0）；countL3Rows 只数纯数字序号行 → §21 用 **L66-x** 编号则条数锚零牵动；行数锚（根 handoff §3.1 `450 行`）与四处文件 9 处「112/98」声称需同步；M305 锚 #4 整行不受追加影响。落地：L3 清单新增 **§21（L66-1~L66-7 全局补录验收项，全部 ⬜ 待验，H-04 执行权归用户）** + §0 尾合计口径更新（450→**469** 行）；根 handoff 四处（:63 行数+口径 / :145 / :273 / :435）、README 两处（:33/:128）同步 105/119/§5~§21/L66×7；`project/research.md` §四标已收口并加「转誊落点」列。minicheck 中跑验证：**唯一红 = expiry prd 两处 112**（按分工留分析师），其余对账全绿（实测 119 = 121 项 − 2 放弃，与预计算一致）。
- **分析师派发**（后台）：weight prd v1.0 转版（状态行/§7.2 Q 表/F 文档确认状态）+ handoff CONFIRM-01 收口；kit prd §7.2 Q-04 已决 + F-04 :5 结论状态 + handoff；expiry prd :3176/:3200 合计同步（消 minicheck 红）；三模块 requirements-changes 追加。回传后主理人验证 + 六闸复跑 + 收口汇报。

### C-004 执行记录（收口，2026-11-03）

- **分析师回传**（三件全落，如实报告子代理无 shell 未实跑 minicheck）：weight prd :3/:4/:5/:345/:353-358 升 **v1.0 定稿基线**（Q 表 6 行加「用户已确认（D-182）」、F-02/03/05 结论状态行同步——F-01/04/06/07 无授权拍板类表述未动）、handoff 版本链 2026-11-03-5 + CONFIRM-01 节收口注；kit prd :239 已决 + :3 版本注（「未定稿」**保留**——Q-01/Q-02 仍开放，正确）、F-04 :5 收口（**:45 F04-B2 规则一字未改**）、handoff 6 处；expiry prd :3176/:3200 → 105/119/§5~§21/L66×7（原位单行、**3473 行不变**；:3176 清单路径顺手更正为现路径）。
- **主理人抽验**：六项关键声明全部吻合（v1.0 版本行/Q 表 6 处标注/kit 两处/F-04 状态行+B2 未动/expiry 两处 119/行数守卫）。
- **四项裁量落地**（分析师提请、主理人执行）：① `weight/history/decisions/ADR-004` 状态行更新——「未经用户逐条确认至今仍成立」改「已由 D-182 收口」、行末断言改「实施完毕 ≠ 已评审——用户确认已取得（D-182）」、台账行挂 D-182（循 ADR-002/003 状态行可补记先例，正文未动）；② `weight/platform-risks.md:65` Q-06 补「已由用户逐条确认（D-182）」；③ `weight/handoff.md:85` L3 清单旧路径更正为 `docs/testing/`；④ `expiry/handoff.md` 版本链补 2026-11-03-5（口径同步 + 路径更正注记）。
- **终态**：六闸串行全 exit 0（**minicheck 消红**——119 声称四处一致；selfcheck/dod_coverage/docnums/mutation-precheck 661/661/verify-optimize 20）；U+FFFD 22 文件零命中；行数守卫不变（index.html 3455 / expiry prd 3473）；**C-004 增量 22 文件 +139/−81，未 commit**。下游移交：kit F-04 与 weight 全模块状态行标「待复核」（归评审官下一轮）；CONFIRM-01 后续批次（ledger→todo→kit）待用户叫批。

## C-005 · 2026-11-03 · 剩余代理可做项全清（用户指令「先不提交，把剩余的工作全部做完」）

- 用户原话：「先不提交，把剩余的工作全部做完」——**全程不 commit / 不 push**（增量保留工作区待授权）。
- **CONFIRM-01 三批清单出齐（D-181 分批路径，分析师执行，主理人验证）**：第二批 ledger **11 条**（`ledger/handoff.md` :43 起——一期只做流水/两类素材/统计三件套/只做月/固定 16 类/识别口径/语音一次一笔/无回收站/不做 CSV/原图不落盘/可设默认；Q-02 字段契约实测与 L3 项不随确认关闭）；第三批 todo **15 条**（`todo/handoff.md` :46 起，#9「设置页披露文案」现状**未做**、认可「做」则补规格交 ②）；第四批 kit **12 条**（`kit/handoff.md` :41 起——Q-01 目录 29 项概括 + Q-02 命名「百宝箱」为本批核心，全认可则「未定稿」原因消除）。三表均「只登记待确认项，不代用户确认」，答法沿用 weight 先例（逐条「认可 / 要改」）。
- **视觉走查轮补拍批（VIS-WALK C 档，原型师 2026-11-03-6 + 评审官 round-4）**：原型师补 8 张 `/tmp/shots-2026-11-03-vw/`（主原型钩子新增 add/detail/categories/alerts 四前置态分支 + SHOT_SCROLL 取景、ledger 新增 stats-merge 合并种子、weight `viewVoice()` 补 review 步分支〔round-3 缺陷修复〕、todo export 零改动补留证 + 无参数对照组）；行数漂移 index.html 3455→**3550**、ledger 1550→1594、weight 1527→1551；`design-tokens.md:262` 删除线改纯当前句 + 原文 CHG-P-005 留档；`todo F-07:25` 文案对齐「导出待办 JSON」。评审官（全新代理）复核 **8/8 pass、零 REVISE**：btn-primary 四视图按梅紫渐变判据 4/4（round-2 NOT-VERIFIED 关闭）、F-05-AC-15 合并 12.0% vs 兜底色点可辨（关闭）、voice-review 底景修复 pass、钩子纪律对照 pass；**新发现建议级 WT-S1**（platform-risks:65 引 D-182 后已不存在的「（用户指定）」括注，陈旧指针）——主理人本轮已修（改述为披露缺口由 D-182 闭合）。评审落盘 `project/history/reviews/2026-11-03-overall-review-round-4-visual.md`（兼 C-004 待复核结论：kit F-04 与 weight 状态行一致、无过度声称，「已确认 ≠ 已评审」边界未破）。VIS-R24（数字字体栈）维持开放归下一视觉轮；stats-income 环心行宽维持「实现期留意」。
- **行数锚同步（主理人）**：根 handoff §3.1 树 + §3.3 基线表 index.html → 3550；selfcheck DoD 91/103 消红。
- **终态**：闸门复跑见 WORKING-CONTEXT 本会话实测；U+FFFD 全部写入文件零命中；**未 commit**（用户明示先不提交）。余下均为用户侧动作：CONFIRM-01 第二/三/四批逐条作答、L3 真机 119 条（H-04）、DD-⑥ 视觉方向采用依据待关联（可随 CONFIRM-01 批次一并答）、② 周期与下一视觉轮听用户安排。
