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

## C-006 · 2026-11-03 · IA 重构三件决定（D-185~D-187）· 倒计时移除 + 今日总览第一页 + 默认工具全量移除

- 用户原话：「1、去掉倒计时模块；2、页面需要再重构一下，把"今日总览"设置成进小程序的第一页，记账、待办、瘦了么、保质期在今日总览中都有，你想办法把百宝箱也放到今日总览中」。
- **主理人盘点先行**：倒计时 = `core.TOOLS` 占位行（`status:"planned"`，无页面无实现，仅工具箱一张不可点卡）——移除零数据风险，L3 grep 零命中；expiry「物品倒计时/开封后倒计时」为保质期措辞不在范围。今日总览 = `pages/overview/index`（外壳层聚合页 P36：评分卡 40 临期+30 待办+30 记账、7 日条、即将过期 Top5、快速开始）；现冷启动规则 = 已设默认→直进工具 / 未设→工具箱页（ADR-001）；app.json pages[0] = tools。
- **两件衍生决策问询（AskUserQuestion，主理人附推荐）→ 用户拍板**：①「设为默认工具」功能 → 用户选**一并移除**（未采「规则平移保留」推荐项）；② 工具箱页 → **退役，由今日总览吸收**（采推荐）。
- **台账 D-185/D-186/D-187**（合计 184→187 条；minicheck 即时复跑绿）；ADR-001 状态行注「部分被取代」（工具内子应用导航与返回机制保留、中间层换为今日总览；正文一字不动，循 ADR-002/003/004 先例）。
- **连带面登记**：ledger CONFIRM-01 第二批 #11（可设默认）失效、todo 第三批 #15（工具箱排序）部分失效——分析师加注记不删条目（CONFIRM-01「不代用户确认」纪律不变，条目语义随 D-187/D-186 更新）；expiry F-06 设默认 AC 收口；导出 schema 去 defaultTool（schemaVersion bump 迁移）；受牵连测试 ~10 文件；L3 以工具箱为起点条目 7 处改写（条数尽量不动）。
- **并行派发**（文件面不相交）：分析师（六模块 PRD + L3 清单 + 批次注记 + 待②清单；_expiry prd 3473 行守卫_）+ 原型师（主原型 2026-11-03-7：overview 落地视图化 + 五入口区 + 删 countdown/设默认 + ux-spec 仅头部注记〔闸门锚文本一字不动〕+ 截图）。评审官待两席回传后派。

### C-006 执行记录（收口，2026-11-03）

- **配额事故与处置**：首轮并行派发双双撞 5 小时账户上限（分析师 21:16 亡于中途已落盘 5 文件；原型师 62 分钟零写盘空转被主理人停止）。22:30 配额重置后重派两席全新代理：分析师二任「回读核验前任 5 文件 + 补完剩余 6 项」（核验全保留，仅抓出 ledger F-06 半句话并补完）；原型师二任从零完成主原型重构。
- **分析师（两任合计）落地**：project prd 178 行稿（§4.4 单态冷启动/注册表删 countdown/§5.9 五卡入口区/默认工具节移除）；expiry prd **3473 行守卫全程未破**（260 行重写 + 后续 12 行声称数字原位收口：§7.5 14 键×4、save 21=15+2+4×3、DoD 60/63 演进注、§14.4 登记行换「今日总览架构」、escapeHTML 23 处）；todo prd v0.6 + F-08 + handoff（#15 失效注记 + 待②三行）；ledger prd Q-06 收口 + F-06 AC-03/04 已移除式 + handoff（#11 失效注记）；kit prd §5.1 流程图改总览起点 + KIT-B2/B3 改写 + handoff #4 部分失效注记；weight prd/F-07/GLOSSARY（顺带修「注册表 id」旧误述）/handoff（待②两行）；**L3 清单 10 处改写、合计 119 条不变、469 行不变**；GLOSSARY 五词条注记（801 守卫）；六模块 requirements-changes 补齐（前任中断致原文逐字留档缺口，以 `git show 0775a01:` 复原指针 + 口径摘要兑现）。
- **原型师（二任）落地**：主原型 **2026-11-03-7（3550→3427）**——工具箱视图退役、冷启动落今日总览、五入口区（评分卡下/快速开始上；四模块整卡 button + 百宝箱 `.kitstrip` 一行合并卡，点击 toast 如实告知不画假目录）、countdown 全清（英文 0/中文仅 expiry 措辞 7 处）、设默认全清（0）、返回栈语义（栈底页回总览/子页不跳级）、`?shot=` 新增 ia/ia-scroll/ia-entry 只内存分支、行为实测全过（DB 14 键无 defaultTool、reload 仍落 overview）；4 张截图 `/tmp/shots-2026-11-03-ia/`；ux-spec 仅头注+L0 行注（闸门锚一字未动）；CHG-P-006。
- **闸门脚本改写（原型师续派两轮）**：tools/ 5 文件 +378/−269（180 文件守卫）——selfcheck.js 9292→**9365**（旧 IA 断言全部改新义：冷启动 overview/DoD 66 五入口/67 对账式四路查无 defaultTool/69 返回总览/94 反转为无引导文案/键数改从 §7.5 解析 prdRootKeySpec()）；verify-optimize.js 509→529（A9 反转五入口无死链、B1-B5/B7 新义、**20 项守恒**）；shot_prototype.js 73→89（01-tools→今日总览四图，4→4 守恒）；dod_coverage_check.js MAP 8 条换名；mutation-check.js 6368 行/661 条守恒——**13 条死变异**（7 条 index.html + 6 条 expiry prd 锚点漂移）逐条重锚/换守 + 副本逐条杀死验证 13/13（CHG-P-008 处置表）；DoD 87/89 两处正则放宽均「实质不变」（行名仍须真实存在）。顺带修掉 mutation-check.js :4168 一处 HEAD 历史乱码。
- **主理人亲做**：D-185/186/187 台账（184→187）+ ADR-001 状态行「部分被取代」+ C-006 本节；根 handoff 锚同步（:71 index.html 3427/7 个页面新口径、:97 selfcheck.js 9365、:200、:204 save 21）+ README :36；两席对接串转达（MIGRATION_ROWS 行名/save 21/键 14）；六闸串行终跑 **全 exit 0**（selfcheck/dod_coverage/minicheck 含 docnums 对账/mutation-precheck 661/661/verify-optimize 20）；npm 单测未跑（miniprogram/ 零改动）；全量 mutation-check 未跑（661×全闸数小时级，13 条锚点已单独杀死验证；六闸纪律历来跑 precheck，全量留批 F 式专项）。
- **终态**：本轮 39 文件 +1136/−1006 未 commit（沿用户此前「先不提交」口径，本轮用户未再授权提交）；U+FFFD 增量全量扫描零命中；评审官 round-5 复核中（judge 文件 `project/history/reviews/2026-11-03-overall-review-round-5-ia.md`）。

### C-006 收口（round-5 评审 + REVISE 修复，2026-11-04 凌晨）

- **评审官 round-5（全新代理，只读 + 独立目视）**：五维判定——规格侧抽验全对齐（唯一 REVISE 见下）、**原型行为 PASS**（countdown/设默认清零逐处核判、返回四分支、百宝箱 toast 判为合理处置——「与 F9.5 诚实纪律同构，画假目录反而违反红线」）、**闸门 PASS**（prdRootKeySpec 双解析互校、两处正则放宽实质未弱化、13 换守抽验自洽）、**截图 4/4 PASS**（独立目视，暖纸一致、层级清晰）、**登记链 PASS**。judge 落盘 round-5-ia.md。
- **REVISE 修复（分析师第 5 次续派）**：PJ-RV-07（expiry prd :2116 DoD 94 钉住行变异指针 M164→「反转断言守护 + 生产端 M219 随 ② 处置」，原位单行）+ 顺手 PJ-RV-08（project prd :142 行锚 :1916-1918→:1806-1807 旧值留档、:17 补「② 后 35 路由」注）；两文件行数守卫不变、U+FFFD 零。
- **建议级移交**：PJ-RV-09（生产端旧 IA 变异 M178/M185/M219/M220/M615 等 ② 执行后批量重锚——**已写入 IMPL-② 权威登记**）、PJ-RV-10（requirements-changes 逐字原文可选补贴）、PJ-RV-11（总览空态截图随下一视觉轮，并入 SPEC-SYNC-IA）。
- **终闸**：六闸串行复跑**全 exit 0**（selfcheck/dod_coverage/minicheck 含 docnums/mutation-precheck 661/661/verify-optimize 20）；**C-006 收口**——终态 40 文件（39 + round-5 评审文件）未 commit，沿「先不提交」口径待授权。

## C-007 · 2026-11-04 · 五原型合并为单一整合原型（D-188）

- 用户原话：「我要把这五个原型合并成一个，你开始动手做吧」——起因：用户走查主原型后追问「记账/待办/瘦了么/百宝箱为什么提示『该工具仅在小程序端提供』？这个原型不就是小程序原型么？」；主理人解释多文件原型架构（主原型=expiry+外壳 3427 行；四模块各有独立原型 1594/863/1551/2537 行）与旧工具箱页沿用文案，并指出今日总览成枢纽后该文案成断头路；给出「跨文件链接」小修与「合并」大改两案，用户拍板合并。
- **主理人侦察（影响面收敛）**：四模块原型**零闸门锚定**（docnums REGISTRY/minicheck/mutation-check grep 全零；data-view 计数仅为自测纪律非断言）；kit `prototypes/core.js`「闸门绑定」注实为过时（全仓零引用）；活跃文档引用 4 文件（WORKING-CONTEXT/ledger handoff/todo handoff/todo prd），history 11 处按 H-02 不动。
- **台账 D-188**（187→188）：单一整合原型 = `prototype/index.html`（2026-11-04-1），今日总览五卡页内真导航、「仅小程序端」徽标/toast 消灭、模块 view-id 命名空间与内部导航保留、每模块 CSS/JS 作用域隔离（pgroup + IIFE）、四模块 prototype.html 退役（git rm，git 历史即留档）。
- **派发**：原型师（全新代理）——合并机制 + 真导航 + 行为实测 + 6 张截图 + 四文件退役 + CHG-P-009；expiry+外壳现有内容不重构（selfcheck 断言面）。后续：分析师文档指针（4 活跃文件 + 各模块 handoff 相对链接扫）、主理人行数锚（index.html 3427→约 10k、根 handoff :71/:200、README :36、WORKING-CONTEXT 映射）、六闸复跑、评审 round-6。

### C-007 执行与收口（2026-11-04 上午）

- **四任始末（大型子代理任务的教训链）**：一任/二任手动整读五文件（9972 行 + kit core.js 4489 行）分别 45/60 分钟零写盘被停；探针证配额活；三任（01:32 起）2h45m 深侦察（43 次调用、类名碰撞量化、闸门约束摸清）但上下文近满（末次请求 ~567KB/64 条消息）且写阶段需产出 ~1.2 万行——**上下文数学无解**，03:47 停；主理人从其 rollout 抢救全部侦察情报后改派四任**脚本化合并**（禁读大文件 / `/tmp/merge5_gen.js` 机械化变换 / 心跳日志 / ≤60 调用预算 + 完整情报包内嵌）。四任 13 分钟出 15366 行首版，全程 2h 落地。
- **情报抢救修正三处关键认知**：①「零闸门锚定」对 kit 不成立——selfcheck :8698/:8859 直读 kit prototype.html（断言 repick/randseed/devuuid/devradix-from/DEHASH/DERADIX 锚点），改道 index.html；② verify-optimize A8/A9/A10⑥/B4 与 D-188 正面冲突，须随轮重写；③ 四模块 apiKey/fetch/escapeHTML(/save(DB 全零命中 → 合并不破坏 PRD 数字断言。
- **落地终态**：`prototype/index.html` **15305 行**（版本 2026-11-04-1）＝主原型 + 四 pgroup 容器（`#pg-ledger/#pg-todo/#pg-weight/#pg-kit`，独立壳层剥离、CSS `#pg-{m} ` 作用域前缀、`:root` 改挂容器、JS IIFE 尾接 + 事件双向隔离）+ kit core.js 全文内联；恰 1 内联 script（闸门取末块约束守住）；五入口真导航 `__MERGE_NAV__`（隐藏不销毁、返回恢复）；「仅小程序端」全文件 0；`?shot=` 模块前缀值；9 截图逐张目视。改名表：id 16 项 / keyframes 1 项 / L1 同名成员 13 项（`m_*`）。
- **闸门**：六闸全绿（selfcheck 9397 / minicheck / dod / verify-optimize 20 项 / export 自包含 / **变异 661/661 击杀·漏网 0**，全量两轮）。tools/ 预授权改动逐条记录于 CHG-P-009（selfcheck 2 行改道 + L1 边界切段 + 44px 排除 + r62 口径翻转；verify-optimize 四项重写；mutation M63/M99/M107 重锚 + M653 换守；export 负后顾正则 + `${…}` 起始放行；shot 追加模块走查项）。
- **D-189（188→189）**：主理人三则裁决——① 断言口径翻转成立（意图保留）；② 模块 `:focus` 焦点环=DoD 59 下限不越界；③ 走查面板搬主原型左栏 + `?shot=` 前缀制。缺口入未决表：A11Y-MOD（模块 44px 热区）、PJ-R6-03/06（show() 无断言；todo `m_pad` 死代码——主理人溯源 HEAD 证实**并入前既有**，非 D-188 引入）。
- **分析师两轮 + 主理人补刀**：指针收口 16 文件 → 裸名残留 22 文件 37 处 + README :413 工具箱行改写；主理人修 README :414（返回今日总览）/weight handoff :120（R-23 作废）。**分析师立功**：抓到侦察漏网的两条断头工具——`todo/tools/date-assert.js`、`weight/tools/unit-assert.js` 仍读已退役文件；四任续派处置：date-assert **判定直接改道会跨模块串味**（`m_addMonths` 首个命中在记账段），改「切待办模块段 + `m_*` 改名抽取」实跑 18/0；unit-assert 判定整文件匹配安全（11 标识符全仓唯一）实跑 53/0；kit-cross-check 查实不断头（控制字节=刻意测试数据）只登记。
- **round-6 评审**（`docs/requirements/project/history/reviews/2026-11-04-overall-review-round-6-merge.md`）：五维 ①②④⑤ PASS、③ REVISE——阻塞仅 PJ-R6-01（todo handoff:14 「待改道」与已改道矛盾，已修）；建议级 PJ-R6-02（export `${…}` 改起始放行，已修）、PJ-R6-04（四模块 requirements-changes 补 D-188 换道登记，已补）、PJ-R6-05（本收口段 + WORKING-CONTEXT 检查点，本段即是）、PJ-R6-07（CHG-P-009 行引 :8833→:8859，已修）；PJ-R6-03/06 挂未决表。评审人 git diff 子项 NOT-VERIFIED 由主理人补证：history 目录本轮零污染（仅正当新增：decisions D-188/189、conversations 本节、requirements-changes 四条、prototype-changes CHG-P-009）。
- **验证口径（含变异假绿勘正·2026-11-04 午前）**：修订后复跑 selfcheck/export EXIT=0；主理人独立复跑 selfcheck/dod/verify-optimize/export 全 0。**变异闸经历假绿→拆穿→真绿**：四任初报「661/661 漏网 0」不成立——它在闸门运行期间改了 mutation-check.js（M63/M107 重锚 +6 行）未同步 handoff「6368 行」→ 每个沙箱 selfcheck 因 DoD 103 文档数字漂移全员红 → 全部变异被**无关断言**击杀（假击杀）；跑完补行数后真实盲点暴露。主理人空载 `MUTATION_ONLY` 定向复验抓出 **M26/M28/M103 三条真漏网**：M26=模块影子规则（`#pg-ledger .row .val input:focus` :928/:1204 护住非锚定主断言）；M28=四任自己的 `MODULE_CLASSES` 豁免里模块 `.kv` 把主原型 `.kv` 连带豁免；**M103=D-187 轮既盲**（defaultTool 删除后 `JSON.stringify` 丢 undefined 键 → JSON 层断言恒真；HEAD 树复验 12 键断言原可抓——非 D-188 引入，被假绿掩盖）。四任三度续派做**类修复**：`mainCss` 提取器（首个 `#pg-` 规则处截断）+ 八处 CSS 子串断言改判 mainCss + 焦点环排除 `outline:none` + 分作用域计数 + M103 源码级判据（core.js `exportPayload()` 函数体不得含 defaultTool）；**变异定义一字未动**。终态：六闸全 EXIT=0、变异 **661/661 真绿**（跑前 selfcheck 自证基线干净、跑中零改文件）；主理人独立复验 selfcheck 9445 行/EXIT=0 + 三条定向 3/3 抓到。**教训入册：闸门运行期间不得改任何文件；JSON 断言对 undefined 值键恒盲须源码级判据；模块影子规则类风险 JS 侧同在（暂无实际失明，mainScript 提取器挂未决表）**。
- **未 commit**：C-004+C-005+C-006+C-007 增量全部待授权（沿「先不提交」）。

## C-008 · 2026-11-04/05 · round-7 主理人实点复查与修复轮（D-190）

- 用户原话：「需求文档和原型你再整体过一遍，我自己点已经点出很多问题了」——round-1~6 全过但用户实点仍见大量问题，判定既有走查方式（`?shot=` 截图 + grep 闸门）存在盲区，本轮以**真实浏览器点击/表单/导航**走查（http://127.0.0.1:8899 本地静态服务）；随后用户指令「/workflow 开始根据找出来的问题调整需求文档和原型吧」→ CreateWorkflow 修复轮（`dwfrun-dbf7b775`）。
- **走查盲区实锤**：R7-P-01（P0）四模块 API 导出多包一层 `{get:function(){return{…}}}` 外壳 → todo/weight 段共 82+ 处内联 `onclick="__M_TODO__.go(...)"` 全部静默 `TypeError`（ledger/kit 因 document 级事件委托幸免）；`__MERGE_MODULE_ERRORS__` 空、无 console 落网——**grep 断言与 `?shot=` 直设视图的截图走查均不可能捕获，只有真人点击能暴露**。教训入 round-7 走查记录与 D-190。
- **原型侧发现 R7-P-01~07**（清单 `project/history/2026-11-04-round7-click-through.md`，含证据与行号）：P0 导出断链；P1 记账落点=已退役 `mp-toolbox-entry` 演示页（分析师 R7-D-15 曾判「不可达死代码」——**实测经总览常规路径可达且为默认落点，判断被推翻**）；P1 待办落点=旧 `mp-toolbox` 工具箱页；P1 今日总览「还没记过账」与记账模块 10 笔演示账直接矛盾的假话；P2 待办小标题逐字重复；P2 expiry 表单分类必填无标记 + 保存键 enable 前后不一致；建议级（title 仍称保质期原型/说明⑧方位/「100/ 100」排版）。另勘正一处误报：weight 首页 CTA「记一笔」非缺陷（weight prd P1/G2 权威用语）。
- **文档侧发现 R7-D-01~25**（分析师，1 阻塞/16 须改/8 建议，清单 `project/history/2026-11-04-round7-doc-sweep.md`）。
- **修复轮（workflow 四阶段）**：① 原型修复师 ‖ 文档修复师并行——原型落 17 项（index.html 15305→**15201**、版本 **2026-11-04-2**：四处导出去壳/旧视图三处删除〔ledger renderToolbox+mp-toolbox-entry、todo viewToolbox、weight viewToolbox〕/落点 home·list/总览文案如实化/表单三态〔分类 `*` 标记 + catErr/nameErr 行内提示 + 禁用判定统一〕/title「CC Helper · 整合原型」等），跳过 3 项；文档落 25 项，跳过 2 项（跳过项理由经评审官核对，见 round-7-fix 评审文件）。② 收口同步员更新活文档行数/版本声称。③ 六闸循环至全绿（闸门锚重锚 A8/D76/F21/M320 含副本杀死验证；行数锚 15201；sync_docnums 回填）。④ 评审官独立核验（judge 文件 `project/history/reviews/2026-11-04-overall-review-round-7-fix.md`）。
- **H-02 例外（D-190 留痕）**：3 个历史快照仅乱码字节修复——`expiry/history/snapshots/r10-20261022-1103/BASELINE.md`、`r15-20261022-1700/DELTA.md`、`project/history/snapshots/2026-10-29-施工地图.md`（`增□→增加`、`不再□□轮次→不再加轮次`、`小□□程→小程序`），diff 逐处核对无其他改动。
- **配额事故与处置**：评审官首轮派发撞 5 小时账户上限（code 1308）；按续跑纪律**不重建**——工作流于 11-05 01:30 配额重置后自动续跑，已完成三阶段（含 18 个缓存步骤）零重跑，评审官重派。
- **主理人亲验（2026-11-05）**：六闸输出复核 exit 0×6；浏览器回归 12 项全过（冷启动落总览/四模块落点 home·list·home·home/导出修复后 todo 任务卡→详情、weight CTA→录入/表单三态〔`<h2>物品分类<span class="req">*</span></h2>` + 行内提示 + 统一禁用〕/总览诚实文案/走查面板「工具箱入口」按钮已移除/无 JS 错误）；U+FFFD 全仓复扫 0。
- **终态**：本轮 52 文件 +406/−432 未 commit（沿「先不提交」待授权）；全量 mutation-check 未跑（重锚变异已副本杀死验证，全量按惯例留主理人决定）；npm 单测未触发（miniprogram/ 零改动）。评审结论以 round-7-fix 评审文件为准。

### C-008 评审结论与 REVISE 处置（2026-11-05 凌晨，主理人）

- **评审官 round-7-fix 回传**（工作流阶段 4，配额重置后自动续跑完成）：**42 项核验通过**（原型 7 + 文档 25 + 收口 3 份 + 六闸本席实跑〔selfcheck 272 / minicheck 184 / verify-optimize 20 / 预检 661/661〕+ 锚重锚逐条 + M320 变异杀死独立复现〔克隆仓库→应用变异→副本 selfcheck 恰 1 项红〕）；**REVISE 1〔HIGH〕+ LOW 2**。评审方法含独立浏览器真点（评审官自起 8899 服务，验完 pkill——误杀过主理人同端口服务一次，已重启）。
- **RV-01〔HIGH〕修复引入的新缺陷，主理人已修**：R7-P-03 删除 `viewToolbox()` 时漏清三处顶栏返回键 `__M_TODO__.go('toolbox')`（:11045 列表 / :11061 空态 / :11179 设置）——点击后 render() 无该分支 → **整屏空白**，且正落修复后的默认落点视图（评审官浏览器复现：innerHTML 2686 字节→0，「隐藏不销毁」致退出再进仍空白）。修法：列表/空态 `‹` → `__MERGE_NAV__.exit()` 退总览（与浮标同路径 + `aria-label`）；设置页 `‹` → `go('list')` 回模块首页（对齐 ledger/weight 子页 back→home 语义；两模块首页无返回键，todo 为孤例残留）。**防复发**：verify-optimize **A9 增⑦** 负锚（`go('toolbox')` 字面量禁现）——A9 原位扩展项数守恒 20，**杀死验证**红→还原复绿。修后六闸串行全 exit 0 + 浏览器回归（冷启动/列表‹退总览/空态‹退总览/设置页‹回列表〔干净态+空任务态两变体〕/模块错误 0）。
- **RV-02〔LOW〕处置**：SK-01（dom_probe 跳过）技术理由更正——探针 dump 全 body DOM，模块段旧 toolbox 视图**在探测路径内**（原「不在路径」不成立）；探针自 D-186 起整体失真属既有债 → 登记 WORKING-CONTEXT 未决表 **DOM-PROBE**（重锚或退役，随下一闸门强化轮）。
- **RV-03〔LOW·关闭〕**：工作流日志「U+FFFD 复扫余 1 处」在项目文件不可复现（评审官 + 主理人各两轮全仓扫描 0）→ 裁定为闸门修复手末次写盘与脚本复扫的时序差；项目交付物现状 0。
- **收口终态**：评审文件 `project/history/reviews/2026-11-04-overall-review-round-7-fix.md`；CHG-P-010 补记「评审与 REVISE 处置」节；**仍未 commit**（沿「先不提交」待授权）；全量 mutation-check 留主理人/用户决定。
