# WF3 · 测试有效性审查（wf3-testing）

- 审查席：疑得深（测试有效性维度 · 与另两审查席互盲独立作业）
- cycle-id：DEV-project-20261113-01 · 基线 `6c9f632`（工作区干净，审查前核验）
- 对象：`miniprogram/tests/`（41 文件）、`tools/{selfcheck,minicheck,mutation-check,mutation-precheck,verify-optimize,docnums,l2-smoke}.js`、证据目录 `tests/DEV-project-20261113-01/`（t-*/qa-batch2/fix-qa2）
- 独立实跑（授权内）：`npm test` **678/678 绿**；`mutation-precheck` **661 锚点全可用（死变异 0）**；另跑五条轻量只读闸复核修复轮「六闸绿」声称：`minicheck`/`selfcheck`/`docnums`/`dod_coverage_check`/`verify-optimize` **全部通过（exit 0）**。

---

## ① 重锚不弱化审计表

| # | 守卫 | 旧语义 | 新语义（file:line） | 强度判定 |
|---|---|---|---|---|
| 1 | minicheck F-06-AC-06 空态 | 队列空文案含「都在保质期内」 | `tools/minicheck.js:2625-2641`：`emptyKind==="normal"` + 文案**严格相等**「当前没有待提醒物品」+ **负向判据**不得出现「都在保质期内」 | **≥ 增强**（正钉+负向；旧文案即本轮禁止的谎报） |
| 2 | minicheck F-03-AC-03 落点 | 编辑保存回首页 | `tools/minicheck.js:3266-3279`：编辑保存回**同 id 详情**（`backs===["/pages/detail/index?id=i_edit"]`），仍强制「离开添加页」 | **等价迁移**（落点随 PRD §4.2/原型 :4954 改，离开性与单跳性保留） |
| 3 | export 页写路径（T-todo-001） | 导出页写路径必须走 `mutate()` | `tools/minicheck.js:8073-8080`：`!/todoStore\.(mutate\|save\|clear)\s*\(/` 且 `!/wx\.setStorage/`（前缀式，覆盖 Sync 变体） | **更强**（由「写对方式」改「一页不许写」）。缺口见 SUGGEST-3（`wx.clearStorage/removeStorage` 未入禁式） |
| 4 | l2-smoke C7 冷启动 | （D-186 前）按 `defaultTool` 分流验落点 | `tools/l2-smoke.js:876-918` 三判据：① `globalData` 无 `landing`；② 存量 `defaultTool` 重放冷启动**仍恒总览**（注释明确「不是恒真」）；③ `defaultTool` 键被迁移清掉（读 `ready` 兑现物，不读原始 storage） | **≥ 增强**（三分叉皆可证伪；进程级冷启动如实标注 L3，见 :30-33） |
| 5 | l2-smoke C9 | 工具箱卡 `defaultable===false` | `tools/l2-smoke.js:956-1000`：① 总览 data 无 `cards/defaultable/isDefault`（防机制复活）；② 抽屉恒 5 行 + `data-id` 命中 kit + `navigateTo` 压栈 + 目录→工具逐层返回 | **增强**（旧判据已无对象；新判据为行为级导航验证） |
| 6 | l2-smoke C16 | 瘦了么卡 `defaultable===false` | `tools/l2-smoke.js:1014-1034`：同 C9 等价改道（字段不复活 + 入口行在 + 保栈） | **增强** |
| 7 | findDrawerRow 定位 | `findToolCard` 按 `cards.indexOf` 下标（r71 实测点错页） | `tools/l2-smoke.js:537-545`：按 `.drawer-row` 的 `data-id` 命中；先开抽屉再找行（wx:if 渲染） | **增强**（消灭下标口径错位型假红） |
| 8 | minicheck r31 终态 | — | `tools/minicheck.js:11736-11756`：置于**文件末条**，闭包读 `CHECKS` 最终值，含第四闸自身断言数；实测 gate 尾部通过 | **终态正确**（与 docnums REGISTRY 联动，README 678 已随修复轮同步） |
| 9 | minicheck r57 终态 | 语音入口恒置灰、语音事件不得提前登记 | `tools/minicheck.js:7225-7276,7294-7307`（r59 改判）：密钥分叉（无钥不跳页/有钥必跳页）+ 判定**先于**跳页 + 首页不申请麦克风 + 置灰由密钥状态驱动（WXSS 有定义）+ 语音三事件**恰好**登记 | **增强**（阶段三落地后判据反转且更细；页面层不自己算的 ×1000 换算禁令 :7217-7222 仍在） |
| 10 | minicheck r66 终态 | 自检④⑤要求「代码里必须还有违规样本」（自指陷阱：修对了反而红） | `tools/minicheck.js:11180-11235`：抽纯函数 `uxScanEmptyGraphics` + **合成坏样本负向对照**（⊞/⇕/🧩/📷/🖼 逐条必报）+ **合规样本反向对照**（防假红）；:11712-11734 周历条两端循环口径（`for off=-3..3`）+ `expiryISO` 分桶 + `decorate()` 三点对账 | **增强**（检测器有效性自证，强度不再取决于存量违规） |
| 11 | mutation M604/M606 | 打 v→3 / v→4 **中间跳**（链两次延长后两度变死变异、如实报漏网 2） | `tools/mutation-check.js:5026-5058`：改打**迁移链最后一跳**（`db.schemaVersion = 5` → `= 4`），断言「必须是 5」立刻红；注释显式登记「下次加版本须再挪」 | **闸门变强**（修死变异）。维护性残留：再忘挪会再死，但变异闸自报漏网可发现（非静默） |
| 12 | mutation M635/M640 | `heard: text` / `handoff.setPending({...})` | `tools/mutation-check.js:5278-5322`：锚串随 voice.js 重写等价平移（`heard:""` / `setPending(null)`），语义同型（F-03-AC-04 / 回填交接） | **等价**（5ffd3d1 实跑 661/661 含此二条全抓） |
| 13 | weight 画布桩改造 | `strokes/moves` 粗计数 | `miniprogram/tests/t-weight-001-pages.test.js:100-116`：`strokeLog` **全量**记录每次 `stroke` 的 `dash+style`；补 `save/restore/setLineDash`；`moves` 只数 `--primary`(#4d3045) 起笔 | **增强，不构成 MA7 漏检合理化**：MA7 检测走 `strokeLog`（:417-420 `dash==="4,3"` 恰 1 条 + `#cdc2b4` 色），与 moveTo 的颜色过滤无关——漏画/画成实线/用错色/画两条/忘 restore 导致 dash 泄漏均红；`restore()` 重置 dash（:113）反而多抓一类状态泄漏缺陷。颜色过滤只用于「曲线段数」断言语义（数据曲线≠参考线），方向正确。小提示见 💭-1（`x>0` 条件） |

**小结**：13 处重锚/改造，11 处增强、2 处等价迁移，零弱化。锚串与捕获断言的「语义对照」均可在源码就地核验。

## ② 护栏可证伪性结论（修复轮新增 5 条）

| 护栏 | 断言形态 | 可证伪性判定 |
|---|---|---|
| BUG-QA2-1（`t-expiry-001-continuity.test.js:230-264`） | `navs.length===0`（不跳页）+ `home.savedItemId` 真值 + `onFinish` 后 `navigateBack` 恰 1 次 + `home.render()` 后 `savedNotice===true` + 原筛选保留 | **钉住缺陷本质**（savedItemId 被 return 跳过 → 断言②即红）；home/add 同栈共享 core，页面级行为近似有效 |
| BUG-QA2-2 主（`t-todo-001-pages.test.js:642-659`） | 写草稿→onUnload→设置中心清空（栈内无 add）→ 新开 add 页 `hasDraft===false` 且标题空 | 对**修复后实现**有效：草稿表在 `todo-store.js`，其 require 缓存跨 `openPage` 共享（`_page-helpers.js:77` 只删页面模块缓存）→ 不调 `clearDrafts()` 必红。**结构限定**：对「草稿表回迁 add.js 模块级」的倒退恒绿（Node 下模块重载天然清状态），且 minicheck 无对应静态守卫 → 见 SUGGEST-2 |
| BUG-QA2-2 同类点·todoLocate（:668-676） | 清空后 `todoLocate===null`（不得对已清条目报去向） | 直接断言交接值，可证伪 |
| BUG-QA2-2 同类点·清除损坏数据（:685-706） | 确认框真实驱动（modal.success confirm）→ 撤销上下文/undo data/栈外草稿三断言 | 覆盖第三清空链路，可证伪 |
| BUG-QA2-4（`t-weight-001-pages.test.js:411-439`） | `dashed(dash==="4,3").length===1` + `style==="#cdc2b4"`（=design-tokens:77 `--chart-art`）+ 图例含「参考均值」且**不含**「移动平均」+ 1 条记录时 dashed===0 且图例无 MA7 条目 | 数量+样式+文案+边界四点，强可证伪；生产侧 `stats.js:423-424` 与判据逐点对齐，计算走 L1 `weight.ma7()`（`weight.js:407`，页面层不自算，合 r57 ②） |

**结论**：5 条护栏无恒真/夹具自证，全部钉住缺陷根因的可观察结果。但提交声称「均经变异验证转红」**无任何留痕**（fix-qa2 无变异日志、mutation-check 未新增条目、无手跑记录），且不符合本项目「同批加断言→同批加变异→才提交」纪律（`docs/requirements/handoff.md:178`）→ 该声称**不可复核，按 NOT-VERIFIABLE 登记**，见 REVISE-1。

## ③ 测试盲区清单

**交接前必须补：无。** 六闸+L1 678+变异 661+L2 18 项构成必需面；QA批2「有条件放行」的三项条件（BUG-QA2-1/2/4 修复+原场景回归、F17 修复）均有 fix-qa2 pre/post 运行态证据与 Node 护栏满足。

**可留 L3（环境/真机限制，交接文档须明示）：**
1. 375×812 视口（QA批2 B7/C10/E13：CLI/automator 无机型切换，通道有效性已用注入探针自证）；
2. E14 全量清空「部分失败」UI 运行态（automator mock 互斥阻塞；单测兜底 `clear-results.test.js:113/135` CR-009A 两用例实存已核——failures 精确点名/重试幂等）；
3. 进程级冷启动（l2-smoke:30-33 如实声明 onLaunch 重放口径≠进程级）；
4. 真机项：键盘推屏/分享面板/权限实机（t-todo-001/t-weight-001 席位移交时已标 L3）；
5. OBS-1（空态文案与 fab 初始视口重叠）/OBS-2（详情环心信息重复）P3 观察；D12 缩略 X 轴口径归需求侧。

**可接受（有等价防线，不补不阻塞）：**
- 修复轮 3 场景未固化进 L2（连续录入提示条跨页/设置中心清空栈外草稿/MA7 呈现）：Node 护栏+一次性 automator pre/post 证据已在，L2 化属增量收益；
- 全量变异基线 661/661 为 11-14（t-project-006）实跑，未含修复轮增量——修复轮改 5 个生产文件未跑全量变异；锚点层我已实跑 precheck 全过，捕获断言层风险由 REVISE-1 的补固化动作顺带收敛；
- `green-npm-test-final.txt` 实为 11-14 02:14（575 断言）的 T001 时点产物，「final」命名有误导（时间戳可辨，流程卫生问题）。

## ④ 证据链抽查结论（抽 3 份+附带 2 份）

1. **qa-batch2 A1 底栏**（`qa-batch2/a1-run.log`）：automator 真通道证据——stack 快照（`[home,add]`）、`from=fab` query、返回后 `filterText` 保留、设置入口 `focus=expiry` 且返回保留，两段 RESULT PASS 与截图时间戳（00:16）一致。**内部一致，PASS 有据**。
2. **fix-qa2 bug2 双证据**（pre 01:17 / baselinecheck 01:33 均 FAIL「草稿残留」，post 01:43 PASS「新增空表」；提交 01:45）：同一脚本（`bug2-todo.js`）真实复现**栈外**场景（`navigateBack` 后再清空，add 不在栈内）；时间线自洽。瑕疵：探测键 `total`/`todoTotal` 均为 undefined（列表/设置页 data 键名探测失效，无害于主断言 hasDraft/title）。**双证据成立**。
3. **t-project-006 mutation-full.log**（2163 行）：逐条「✓ 变异被抓到」+捕获断言名，终态「661/661 · 漏网 0 · 坏 0 · 锚失配 0」；与我本次实跑 precheck（661 锚点全可用）交叉一致。**属实**（时点为 11-14，不覆盖修复轮增量，见 ③）。
4. 附：bug1 pre/post（`savedNotice false→true`、`savedId ""→"i_mwgp1bz471dd"`）、bug4 pre/post（`legend null→[rec,ma]`「最近7次参考均值」）均内部一致。
5. **缺口**：`fix-qa2/final-state.js`、`db-state.js` 收尾巡检脚本存在但**无对应输出日志**（命令存在≠已运行）；`cleanup.log` 三轮清理后「当前件数=1」的残留物未登记归档。见 SUGGEST-1。

## ⑤ 发现的问题分级

- **REVISE-1**（证据链纪律 · 修复轮）：提交 2484ae8 声称「护栏 5 条均经变异验证转红」，但零日志、零新增变异条目、零转红记录——按本项目「锚串存在≠可观测」的 precheck 教训，此类声称恰是唯一不能免验的；且违反 handoff.md:178「同批加断言→同批加变异」纪律。**补做方向**：为 5 条护栏补最小变异条目入 mutation-check，或在证据目录补一份含「变异点/红断言/还原确认」的转红记录。不阻塞③方功能验收启动。
- **SUGGEST-1**（证据收尾 · fix-qa2）：final-state/db-state 无运行输出；cleanup 后残留 1 件未登记。补跑一次只读巡检留档即可。
- **SUGGEST-2**（守卫盲区 · todo）：草稿表回迁 add.js 模块级的倒退，Node 护栏恒绿（`_page-helpers.js:77` 每次重载页面模块）且无静态守卫、L2 无此场景。补一条 minicheck 静态守卫（如「add.js 不得自带模块级草稿容器」）或将设置中心清空→草稿作废 L2 化。
- **SUGGEST-3**（守卫完备 · minicheck:8079）：export 页禁写式未覆盖 `wx.clearStorage/removeStorage`（当前 export.js 无此类调用，属前瞻补强）。
- **SUGGEST-4**（流程卫生）：修复轮「六闸绿」当时无留痕（gate-*.txt 均停在 11-14）；我已在基线 `6c9f632` 独立复核六闸全绿（见头部），声称属实但下轮应随提交留闸门输出；`green-npm-test-final.txt` 命名与时点歧义一并清理。
- **💭-1**（提示 · 画布桩）：`moveTo` 的 `x>0` 条件（t-weight-001-pages.test.js:110）在曲线起笔落 x=0 的未来布局下会**假红**（非假绿），建议改为不带 x 条件或注释登记口径。
- **OK**：13 处重锚零弱化；护栏断言无恒真；MA7 判据与 design-tokens/原型/F-04 三方对齐；QA批2 报告计数（PASS 12/FAIL 2/NOT-RUN 1/L3 3）与逐项证据对得上；「六闸绿」「678/678」「661 锚点」三项关键声称均经我独立实跑复核为真。

## ⑥ 未覆盖范围

- 未跑全量变异（661 条数十分钟重型，超出授权；661/661 结论引自 t-project-006 实跑日志+我复核的锚点层）。
- 未跑 L2 冒烟（l2-smoke 18 项；其当前通过状态引自 892a 收口登记，本轮静态审计了 C7/C9/C16/findDrawerRow 判据本身）。
- 未目视比对截图内容（bug*/f17/qa-batch2 各 png 只核存在性与日志互证，视觉对照归 WF3 视觉席）；未复核 dom_probe 13/15 红的裁定（方案乙已由主理人裁定，非本维度）。
- t-*/qa-batch0/1 证据目录未逐份展开（抽查覆盖主理人点名 3 份+附带 2 份）；`_chief_*` 工具脚本群（历史补丁产物）未审计其有效性。
- BUG-QA2-1 的「单笔路径也有提示机会」仅从修复 diff（add/index.js +6 行）推断，未逐行复核该分支行为测试。

---

**总结论：测试有效性维度 REVISE（轻）**——重锚零弱化、护栏可证伪、证据链抽查属实、六闸独立复核全绿，无阻塞级缺陷；唯一 REVISE 项为修复轮「变异验证转红」声称不可复核且未按同批加变异纪律固化（REVISE-1），补做成本低，不阻碍③方独立验收启动。
