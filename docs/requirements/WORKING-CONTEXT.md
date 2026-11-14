# 工作共识（WORKING-CONTEXT）

## C-015 当前恢复点 · ②开发周期 DEV-project-20261113-01（2026-11-13，Asia/Shanghai）

- 当前任务：**IMPL-② 首个②周期**（cycle-id `DEV-project-20261113-01`，project 外壳承担跨模块周期、模块产物挂同一 cycle-id）：按需求 **2026-11-06-3** / 原型 **2026-11-06-4 修订1**（15144 行）把 C-006~C-014 增量落进生产 `miniprogram/`。授权 **D-212**；执行记录见 [C-015](history/conversations/2026-11-13-dev-cycle-start.md)。
- 并发预算：**N=6**（含主会话；用户 2026-11-13 答复，来源 C-015）；子代理上限 **5**；任务树根=本②周期；宿主容量按需核验；当前占用见下表。
- 基线：code-baseline = commit **`1a00e72`**（需求侧 C-008~C-014 收口，286 文件，工作区干净；五闸绿实跑：selfcheck/DoD/minicheck/verify-optimize 28 项/变异预检 661/661）。生产改动前测试基线 npm test 572/572（本轮未重跑，WF2 首批开发前后重跑确认）。
- 开发文档根：`docs/development/project/`（architecture/data-model/tasks/reviews 挂本 cycle-id）；contract **N/A**（零后端 D-010）。
- 阶段：**收口批暂停（Token Plan 额度 2067 第四次耗尽）——恢复后重派 T-project-005**：T-005 席位（agent_5fb2982c）11 分钟/72 调用后死于额度，**生产代码零改动、工作区无破损**，仅留「清理前」基线证据三份（`t-project-005/00~02-baseline-*.log`，基线 `98e9829`，可沿用）。裁决调整：kit 残留①（`prototype/index.html:5274/:5502` 内联副本旧称谓）因牵动原型指纹与离线导出**改归 T-006**；残留②（`utils/kit.js:16` 计数注释）并入 T-005。恢复动作：用户回复「继续」→ 重派 T-005（全新席，同简报）。此前：提交链 `97c4ee7`(T-004)→`b74b663`(T-kit)→`0f0063d`(T-expiry 主理人收尾)→`d4ac660`(T-ledger)→`c8ffbda`(T-todo)→`5ffd3d1`(**T-weight-001**：前席残留沿用补齐；六闸 673/673；**全量变异 661/661 抓到漏网 0**〔席位提前实跑重闸，主理人认可〕；4 锚重锚——M604/M606 修掉 T-001 以来迁移链死变异〔precheck 盲区：锚串存在≠变异可观测〕；[t-weight-001-chief-checks](../development/project/tests/DEV-project-20261113-01/t-weight-001/t-weight-001-chief-checks.md))。npm test 基线 **673**。四席 IS_PASS=部分（expiry 不冒领），待补项汇总归 QA批2：expiry 底栏 XPath/16 图目视/编辑回详情运行态；ledger D-201 手点/stats 复验/console；todo 375 画面/重新开始确认框/清空会话态手点；weight MA7 图例是否需求缺口（WF3 判定）/缩略图 X 轴观察项；模拟器遗留数据（体重 3 条+身高 170、记账 1 条）由 QA 决定沿用或还原。交 T-006：kit handoff 回写、todo 字段差异两处裁定（标题上限 50 vs 60、rawText 不校验 source）、最终态全量变异再跑。余队 T-005 → T-006 → QA批2 → WF3 → 交接。
- WF1 已收口冻结（2026-11-14）：architecture.md v1.2 / data-model.md v1.1 / 任务书 11 份（T-project-001~006 + 五模块各一）/ api-contract N/A（零后端 D-010）；裁定 **D-213**（AS-1=撤销 tabBar 挂载，custom-tab-bar 随 T-003 退役）、**D-214**（待办信封键名冻结生产形 + 独立导出补 exportedAt，需求侧示意回写归 T-006）；风险路由=标准偏高防（schema 迁移）→ WF3 三审+评审官；每批完成即验证留证。
- QA 遗留待验一项：data-model §5.2「v4 代码在 v5 数据上保存写回 defaultTool:null 残留被白名单丢弃」未单独验证（批0 只验了 load 侧降级）→ 归批1 QA 顺带补验。
- 周期责任表：Git 唯一提交人=主理人（每任务一个提交，不自动 push）；跨区写入授权——T-project-001 执行席为 `prototype/`、`docs/requirements/expiry/prd.md`（仅成员表两处）、`tools/{selfcheck,minicheck,mutation-check}.js` 的唯一写入者；依赖/lockfile=主理人；无后端（集成负责人=主理人代理，联调入口 npm test + 轻量闸门 + 开发者工具冒烟）。
- 范围：D-185~D-187（IA 重构 + defaultTool 移除 + schema v5 迁移）、D-191~D-198（首页重设计/程序总览/抽屉/四快捷/四模块概览）、D-199~D-201（ledger）、D-202~D-204（todo/weight）、D-205~D-211（导航/统一设置中心/expiry 七功能）、D-167/D-168、D-179①/D-180 界内、kit core.js 称谓、D-187 defaultable 清理。
- 下一步：架构师回传 architecture/data-model/T-ID 任务书 → 主理人核验冻结 → WF2 按批派发（公共层先行）。生产上线/提审、push、L3 真机均由用户执行。

| task-id / 席位 | 状态 | 产物/消费 |
|---|---|---|
| /root/dev_wf1_architect（fused-mp-dev-architect） | 完成、已消费、停写 | architecture.md v1.2 / data-model.md v1.1 / 任务书 11 份落盘；回传全文已消费；产物抽检吻合，WF1 冻结 |
| /root/dev_t_project_001（fused-mp-dev-mini-frontend） | 完成、已消费、停写 | T-001 回执 IS_PASS=是；主理人核验+复闸通过；证据 20 份已归档 |
| /root/dev_t_project_002（fused-mp-dev-mini-frontend，复用席） | 完成、已消费、停写 | T-002 回执 IS_PASS=是；主理人核验+复闸通过；移交接口说明已入回执 |
| /root/dev_qa_batch0（fused-mp-dev-qa） | 完成、已消费、停写 | **批0 独立复验通过**：PASS 14 / NOT-RUN 2（模拟器端到端→T-003/004、真机剪贴板→L3）/ 有据 N/A 2 / FAIL 0 / BLOCKED 0，无源码缺陷；M1~M11 隔离复跑 17/17、全量 585/585、v4 端到端无损+零写盘+幂等+降级边界成立、exportBackup 契约 5/5；证据 qa-batch0/ 10 份 |
| /root/dev_t_project_003（fused-mp-dev-mini-frontend，复用席） | 中断（额度 2067）·已由主理人收尾+QA批1 验证闭环 | t003-chief-checks + qa-batch1（PASS 21/FAIL 0） |
| /root/dev_qa_batch1（fused-mp-dev-qa，全新席） | 完成、已消费、停写 | qa-batch1/ 证据全套；视觉 5 图 pass；模拟器交回主理人（overview 页/端口 9420/数据已还原） |
| /root/dev_t_project_004（fused-mp-dev-mini-frontend，**全新席·重派**） | 完成、已消费、停写 | **T-004 IS_PASS=是**（2026-11-14，提交 `97c4ee7`）：设置中心 5 组 chips+focus 直达/待办组/新存储函数接线/业务子页化/DoD 61 双层重锚（用户文案禁「可恢复」承诺+实现层仍禁「备份」）；六闸绿 npm test 585/585、备份契约自查 22/22、冒烟全过（focus 6/6、来源返回带状态、清空完成态、失败态不写剪贴板）、视觉 11 图目视过。主理人复闸通过；**DEFAULT_GROUP=common 主理人认可**（依据原型 focusGroup 行为）。登记：B2 子页删共用卡（D-210 依据）接受；**B3 ledger 子页两行（数量行+备份说明）→T-ledger-001**；B4 375×812 →QA；全量清空「部分失败」分支模拟器未驱动（单测+闸门覆盖）→QA；移交要点全量入回执（focus 值表/invalidateSessionState 契约/weight 空态设置入口缺口→T-weight-001） |
| /root/dev_t_kit_001（fused-mp-dev-mini-frontend，全新席） | 完成、已消费、停写 | **T-kit-001 IS_PASS=是**（2026-11-14，提交 `b74b663`）：kit 页零功能改动（进入/返回/目录项全兼容新 IA）、十页真实点击回归 10/10（console 零 error、零 setStorage）、旧称谓注释清理 3 文件（生产 `pages/kit/index.js:4`、`utils/kit.js:17/:30/:46` + 需求侧 `kit/prototypes/core.js:15/:243` 主理人授权限两行）；grep 旧称谓清零（`utils/kit.js:2227` 外部引文原名有意保留）；六闸绿 npm test 585/585、precheck 661/661；证据 tests/…/kit/ 全套（截图 13 + 闸门 7 + 回归 4）。主理人核验：diff +6/−6 全注释、U+FFFD 0、kit 原型 core.js 无字节副本配对（cmp 实测）。残留三项裁决：①`prototype/index.html:5274/:5502` 内联副本旧称谓→**T-project-005**（需求侧文字清理一并）；②`utils/kit.js:16`「10 个小工具」计数过时（实为 KIT_ITEMS 29 条）→**T-project-005**；③`kit/handoff.md` 待②实现节回写→**T-project-006** 需求侧回写清单 |
| /root/dev_t_expiry_001（fused-mp-dev-mini-frontend，全新席） | 中断（额度 2067·死于交回执前）·已由主理人机械收尾 | **T-expiry-001 工程成立**（2026-11-14，提交 `0f0063d`，37 文件 +1973/−48）：席位 37 分钟完成 00-ac-status（8 满足/12 需改/D-205 红线过）+ 全部实现 + 闸门绿证（08:52-08:58）后死于 README/handoff 计数锚收尾书写。主理人收尾：npm test 598/598（+13 断言）、docnums exit 0、selfcheck/minicheck/dod/verify-optimize 实跑绿、precheck 采信席位 08:56 证据（生产代码定格 08:50）、核心链冒烟真实点击（抽屉→首页→新增→分类浮层开/关→返程）+ console 零 error。minicheck 双锚重锚不弱化（F-06-AC-06 +负向判据、F-03-AC-03 落点改同 id 详情）。**IS_PASS 不冒领**→QA批2（底栏两键 XPath 穿透/16 图目视/编辑保存回详情运行态/筛选摘要运行态）+WF3 |
| /root/dev_t_ledger_001（fused-mp-dev-mini-frontend，全新席·重派） | 完成、已消费、停写 | **T-ledger-001 IS_PASS=部分（诚实申报）**（2026-11-14，提交 `d4ac660`，18 文件 +840/−276）：D-200 首页摘要/唯一主操作/往月前置、D-206 备注居中弹窗五情形全过（真机 9 截图）、D-201 统计边界（逻辑单测覆盖）、详情主编辑次删除+删除回来源、**B3 两行落地**（账目数量+备份说明）；**顺带修统计页两基线缺陷**（wx:if 链吃掉占比卡+trendTitle 裸占位符，留修复前截图+回归护栏）；`utils/ledger.js` 零改、tools 零改（锚无失配）、README/handoff 9 处数字主理人复核接受；六闸 622/622。未验三项（D-201 手点/stats 复验/console）因**开发者工具登录过期**→QA批2；模拟器留 1 条冒烟账目待清。主理人复核 [t-ledger-001-chief-checks](../development/project/tests/DEV-project-20261113-01/t-ledger-001/t-ledger-001-chief-checks.md) |
| /root/dev_t_todo_001（fused-mp-dev-mini-frontend，全新席） | 完成、已消费、停写 | **T-todo-001 IS_PASS=部分**（2026-11-14，提交 `c8ffbda`，18 文件 +774/−239）：D-207/D-203/D-204/D-168/export 定形；六闸 646/646；minicheck 1 锚重锚变强（export 页禁任何写路径）；主理人复核 t-todo-001-chief-checks |
| /root/dev_t_weight_001（fused-mp-dev-mini-frontend，两席：首席死于额度·续做席完成） | 完成、已消费、停写 | **T-weight-001 IS_PASS=部分**（2026-11-14，提交 `5ffd3d1`，25 文件 +1111/−200）：D-203/204/168 + 空态设置入口补齐；六闸 673/673；全量变异 661/661；4 锚重锚主理人复核接受；主理人复核 t-weight-001-chief-checks |

## C-014 历史检查点（2026-11-06 12:52，Asia/Shanghai）

- 当前任务：用户五项反馈已完成当前需求、设计、原型、离线导出及独立复审。需求/设计**2026-11-06-3**；原型**2026-11-06-4（修订1）**，15144行；唯一入口`prototype/index.html`，离线`prototype/dist/保质期管家-原型.html`。
- 授权与范围：D-205～D-211；[C-014原话与方案](history/conversations/2026-11-06-navigation-settings-expiry.md)。单返回、仅ledger备注弹窗、todo双按钮居中、统一应用设置按模块分组/来源返回、expiry七功能有限优化。旧业务未答事项与D172/173边界保留。
- 指纹：源`857dab7ca86b3f038c0e4ecc4fb8854b1413585257e576d72887e3aba6e8018d`；离线`1ab91e5383d4c4765390acee1f29715f1c422713cab2adbba440afbc566ce8ac`；应用JS一致，239生产/core保护文件无变化。
- 独立结论：[round2](expiry/history/reviews/2026-11-06-navigation-settings-expiry-round-2.md)需求PASS（本轮范围）、行为NOT-VERIFIED、视觉NOT-VERIFIED、新增平台N/A/既有缺证保留，总评NOT-VERIFIED。R-NSE-01～06已在源码/隔离逻辑层关闭，独立亲跑原14/14+影响10/10通过，无新实证阻塞；R07/08为缺证。
- 轮次：初审1、自动修订1/2、定向复审1。无需修订2；作者17/17、修订影响19/19为作者证据，不计作独立亲跑。
- 工程：[主理人检查](expiry/history/walkthroughs/2026-11-06-navigation-settings-chief-checks.md)。修订后selfcheck/minicheck/DoD通过；数字已收敛，661/661预检通过。DoD80极简DOM夹具适配与M320等必要锚均保持原缺陷判据，初始错误证据保留；未跑全量mutation。
- 能力：历史file:拒绝来源C010:23，不重试或绕过；无本版真实点击/截图/目视/微信真机证据，不能称完整展示验收通过。L3未代填。
- 下一步：用户看当前稿；允许能力下补同版真实连续操作和375×812/390×844（补375×667）画面复核R07/08。当前无待完成制作、产品修复、导出、记录、工程检查或书面评审；所有已启动命令均退出，结果已消费。
- 保留：147项既有工作树改动；生产/core未改、未提交推送部署。初稿快照`/tmp/cc-helper-navigation-settings-expiry-20261106-before`，修订前`/tmp/cc-helper-c014-before-revision1`；C013前恢复点见[历史快照](history/snapshots/2026-11-06-before-navigation-settings-context.md)。

| task-id / 席位 | 状态 | 产物/消费 |
|---|---|---|
| /root/expiry_settings_analyst_resume | 完成、停写 | 29份需求/历史，43新AC；报告已全文消费 |
| /root/expiry_settings_designer_resume | 完成、停写 | 9份规范及历史；报告已全文消费，视觉缺证 |
| /root/expiry_settings_prototyper_resume | 修订1/工程夹具完成、停写 | 原型/离线/作者日志/判据负例已核读 |
| /root/navigation_settings_expiry_reviewer | round2完成、停写 | 报告已全文消费，6问题关闭，14+10通过 |

## C-012 历史检查点（2026-11-05 23:10，Asia/Shanghai）

- 当前任务：记账需求与原型优化当前稿 **2026-11-05-4（修订1）** 已交付看稿；唯一入口 `prototype/index.html`，完整状态以[ledger交接](ledger/handoff.md)为准。
- 授权：[C-012](history/conversations/2026-11-05-ledger-optimization.md)；D-199用户工作授权，D-200团队页面方案，D-201最早月移空后的恢复边界。历史CONFIRM-01不自动确认。
- 产物：主PRD+六子需求+记账术语当前稿，101AC（原80+新增21），设计方向/令牌，整合原型和纯文件离线导出。源稿15256行/SHA `57fd0a38be917062c87a5b1caf40b29b9611377c54ebb3c36f7c5b24f4b58799`；导出SHA `51b606327f643f50174a9929e7f14baa561fec1d8583cd66720dac3dcf645763`。
- 专业产物已消费；原型师修订1代码/回归完成后429退出，主理人核文件后接续纯导出、段外核对和收口，未重做或冒称作者完成。分析/设计/原型/评审均停止写入，无待消费回传或后台进程。
- 评审：初审1、自动修订1、定向复审1；[round1](ledger/history/reviews/2026-11-05-ledger-optimization-round-1.md)四项R-01～04全部在[round2](ledger/history/reviews/2026-11-05-ledger-optimization-round-2.md)关闭。独立修订复核13/13；需求PASS，行为/视觉NOT-VERIFIED，新增平台N/A，总评NOT-VERIFIED。留一条非阻塞F05恢复按钮措辞精度建议，无需修订2。
- 工程：作者4/4定向+原13/13；主理人最终总览28、自检通过；初审输入同周期DoD/小程序守卫/661锚预检exit0，全量变异未跑。最终源/导出指纹一致、段外一致、core相同、生产未改。证据见[主理人收口](ledger/history/walkthroughs/2026-11-05-ledger-delivery-checks.md)。
- 限制：当前file:入口既有安全拒绝，不绕过；没有本版截图、真实点击或真机验证。当前稿可看，完整展示原型未验收；语音/图片/存储是演示模拟。
- 下一步：等待用户本轮稿反馈；允许能力下补实际操作/截图后恢复视觉与行为复核。没有未完成的制作、导出、记录或评审任务。未提交/推送/部署，既有工作区改动保留；本轮前快照 `/tmp/cc-helper-ledger-20261105-before/`。

## C-011 历史检查点（2026-11-05 20:20，Asia/Shanghai）

- 当前任务：程序级今日总览、左侧五模块抽屉、独立四快捷；物品/今日记账/待办/瘦了么四概览，百宝箱仅导航。版本2026-11-05-3，当前稿已交付看稿，具体布局仍待用户反馈。
- 授权：D-194～D-197用户范围与设计工作授权，D-198团队具体方案；原话见[C-011](history/conversations/2026-11-05-app-overview.md)。“加代码”结合既有快捷按“加待办”理解，未新增代码功能。
- 当前文件：源稿15227行/898833字节，SHA-256 `f7068e88220884cc79d8a4298b5cb256bf51676d24f9d835d5612c586f847a31`；离线971047字节，SHA-256 `c1df756e838916001a07ff75cf461b5944c5603a23c39c123e5ed0a5b2c914f3`，仅--no-render导出。当前入口/就绪边界以[project交接](project/handoff.md)为准。
- 专业产物：分析师PRD177行/F-01 334行/GLOSSARY844行，设计师方向/令牌，原型师源码/日志/专项均已消费；两轮独立评审已全文核读。原型首次turn并发限额仅有限重试后恢复；末次无429或遗留写入。各成员已停止写入，无同文件并写。
- 评审：初审1次、自动修订1次、定向复审1次。[round-1](project/history/reviews/2026-11-05-app-overview-round-1.md)发现R-APP-01非法金额/体重/dueISO类型误当有效；修订1仅reader/必要helper与注释/专项，先红后绿。[round-2](project/history/reviews/2026-11-05-app-overview-round-2.md)独立关闭R01，无新阻塞；需求PASS，行为/视觉NOT-VERIFIED，平台N/A，总评NOT-VERIFIED。
- 工程：修订1作者/主理人专项28/28，自检272/272、docnums收敛；初审输入本轮实跑小程序守卫184/184、DoD无阻塞；15个临时副本负例唯一锚/可解析且全部被语义断言捕获、恢复28/28。修订1变异锚预检661可用，未全量跑661。证据与适用输入见[主理人收口](project/history/walkthroughs/2026-11-05-app-overview-delivery-checks.md)，不继承旧版本PASS。
- 边界：未改生产实现或L1，既有未提交改动保留；不提交/推送/部署。浏览器file:安全拒绝不重试或绕过；R-APP-02真实入口操作与R-APP-03截图/目视仍NOT-VERIFIED，不能说完整展示已验收。
- 下一步：等待用户当前稿反馈；需要继续时沿本周期和稳定R-ID补允许能力内真实行为/画面证据。没有未完成的制作/评审任务，最后文件检查结果见收口证据；已启动工程进程均完成，结果已消费，无待运行任务。

## C-010 历史检查点（2026-11-05 18:13，Asia/Shanghai）

- 当前任务：用户要求重新设计首页，模块入口按钮右侧抽屉、质疑今日指数、协调首页/快速开始/模块管理。目标原型版本 **2026-11-05-2**。
- 决定：D-191 用户明确抽屉；D-192 用户授权重设计；D-193 团队具体方案（详见project PRD与[本轮沟通](history/conversations/2026-11-05-home-redesign.md)）。团队方案待用户看稿反馈，不称用户逐项确认。
- 本轮记录：`history/conversations/2026-11-05-home-redesign.md` C-010；`history/decisions.md` D-191~D-193。
- 运行能力：真实collaboration已完成设计、分析、原型与独立评审；文件读写实测可用。CUA读取当前file:原型标签被URL协议策略拒绝，未浏览/截图；不得绕过。文件与隔离DOM验证完成，视觉及真实点击尚未验证。
- 制作分工：home_designer→project设计规范；home_analyst→PRD/术语/需求变更；home_prototyper→prototype及变更/自测；home_reviewer→两轮独立评审；主理人→公共记录与交接。专业产物均已消费，当前无同文件并写或后台任务；原型席末次定向变异/评审席工程补录回合遇429，未无限重派。主理人已实跑完成定向变异，并在独立收口证据中署名补充工程结果，不冒称评审官新增结论。
- 保留当前工作区既有未提交改动，本轮不提交。/tmp/cc-helper-home-20261105 留本轮前原型与相关工具快照，仅用于差异核对。
- 当前产物：主原型2026-11-05-2 / 15162行 / SHA-256 `434a3c16bc2e464b8f042e7cc9012dde8c03e084a88b0bb0365c376edb9c997f`；离线HTML963183字节，已纯文件导出。当前规则以project PRD/F-01 A10–A23为准；入口与状态集中在[project/handoff.md](project/handoff.md)。
- 验证收口：专项21/21、自检272/272、小程序守卫184/184、DoD无阻塞、变异预检661锚可用；定向M99/M101/M125/M164四条全部捕获且无解析损坏/失配。全量661条变异未跑；L1两份逐字节一致；记录见[主理人收口证据](project/history/walkthroughs/2026-11-05-home-delivery-checks.md)。
- 评审：初审1次、自动修订1次、修订后复审1次；R-HOME-01/02/03在源码与独立隔离DOM层关闭。需求PASS，行为/视觉NOT-VERIFIED，平台N/A，总评NOT-VERIFIED；[round-2](project/history/reviews/2026-11-05-home-redesign-round-2.md)保留独立作者原文。下一步向用户交付当前稿；R-HOME-04/05后续在允许能力内补真实点击、截图与目视，不重试被拒浏览器路径。团队具体布局尚待用户看稿反馈。


- 适用项目：CC Helper（微信小程序工具箱：保质期管家 expiry + kit 百宝箱/ledger 记账/todo 待办/weight 瘦了么）· 项目根 `/Users/LXH/claude/CC Helper`
- 前序主题（历史检查点，当前以页首C-014为准）：**C-009 需求与原型核对修复轮（round-8）**（2026-11-05，工作流执行：七席并行核对 + 换人复核 + 批次修复 + 六闸循环 + 独立评审）：确认发现 **68 条** / 修复 **73 条**（wontFix 0、未修成 0）——文档六批（ledger 4 / todo 9 / expiry 9 / weight 1 / project 7 / kit 6 / 顶层 6）+ 原型批 31 项（`prototype/index.html` 15201→**15443** 行〔`wc -l` 实测〕、版本 **2026-11-05-1**、`prototype/CHANGELOG.md` 重建新记）；闸门循环处置两红：行数锚 15201→15443（README / 根 handoff:72/:205 / project handoff:9 / WORKING-CONTEXT:109 共 4 文件 5 处同步）+ `prototype/core.js` 注释 3 行〔diff 计 6 行〕回滚恢复与 `miniprogram/utils/core.js` 逐字节一致；六闸实跑全绿（selfcheck / dod_coverage / minicheck / mutation-precheck 661 锚无死变异 / verify-optimize 20 项 / docnums）、全仓 U+FFFD **0 命中**；73 个文件改动未 commit——沿用户「先不提交」口径待授权。前序：C-008 round-7（D-190，主理人实点复查与修复轮，台账见本文件 :146 与 decisions 表）；CONFIRM-01 三批清单待答。
- 建立批次：批 A（2026-11-02）；批 C #53 更新映射；**批 E 末（2026-11-02）更新到迁移后终态**：全部目标路径已落位（本席 `ls/find/test -e` 实测）、台账串行追加至 D-163、未决表并入批 B–E 各席登记项。快照时点见「活动任务检查点」。

## 项目与恢复指针

| 字段 | 值 |
|---|---|
| project_root | `/Users/LXH/claude/CC Helper` |
| ① 需求团包根 | `/Users/LXH/.zcode/skills/fused-mp-req-team` |
| ② 开发团包根 | `/Users/LXH/.zcode/skills/fused-mp-dev-team` |
| ③ 测试团包根 | `/Users/LXH/.zcode/skills/fused-mp-test-team` |
| context_path | 本文件 `docs/requirements/WORKING-CONTEXT.md` |
| decision_log_path | `docs/requirements/history/decisions.md`（D-001 起，批 A 建立 148 条，批 E 末追加 D-149~D-163，迁移后直接写入 D-164 起，现 204 条〔D-182~D-184 = C-004；D-185~D-187 = C-006 IA 重构三件；D-188/D-189 = C-007 五原型合并与三则裁决；D-190 = C-008 round-7 实点复查与修复轮；D-191~D-193 = C-010 首页重设计；D-194~D-198 = C-011 程序总览〕） |
| conversation_log_path | `docs/requirements/history/conversations/`（迁移：`2026-11-01-doc-migration.md`；整体梳理评审与 A 档：`2026-11-03-overall-review.md`〔C-001~C-008〕；首页重设计：`2026-11-05-home-redesign.md`〔C-010〕） |
| 术语表 | `docs/requirements/GLOSSARY.md`（**已落位**·批 C，`wc -l` 801 行） |
| 回滚依据 | `.zcode/doc-migration/backup-2026-11-01/`（目录备份；**无 git 级回滚**——D-004/Q2 用户未授权 commit） |

## ②③接入映射（handoff-contract 规范字段）

### 逐模块映射（六模块）

| 模块 | requirements_path | requirements_handoff_path | prototype_path | design_direction_path | design_tokens_path | platform_risks_path |
|---|---|---|---|---|---|---|
| expiry | `docs/requirements/expiry/prd.md`（**已落位**·批 C：拆分自 `docs/PRD.md`，r66 稿 3473 行；F1–F7→`requirements/F-01…F-07.md` 7 份已落位，合计 59 AC；§12/DoD107–122 保留加归属指针 D-003；§16.2 行式冻结 D-009） | `docs/requirements/expiry/handoff.md`（**已落位**·批 C #53 新建，头部直落 prototype/design/platform 指针） | `prototype/index.html`（仓库根工程入口，**已落位**——规范允许既有工程沿用原入口；另 `prototype/core.js`、`prototype/dist/`） | `docs/requirements/project/prototypes/design-direction.md`（项目级权威，expiry 无模块级副本；**已落位**·批 C，选择状态「授权决定（待关联）」） | `docs/requirements/project/prototypes/design-tokens.md`（同左，**已落位**·批 C；PRD §8.1 为对账锚） | `docs/requirements/expiry/platform-risks.md`（**已落位**·批 C：原 `docs/官方口径台账.md` 已迁入，17 条 OF/U 结构不动；修订流水 `expiry/history/platform-changes.md`） |
| project | `docs/requirements/project/prd.md`（**已落位**·批 C 拆分新建 205 行：PRD §4.4/§5.8/§5.9/§4.1 P7·P36 + ADR-001 规格；专项 `requirements/F-01-原型优化-暖纸调性与今日总览.md` 已落位） | `docs/requirements/project/handoff.md`（**已落位**·批 C #53 新建）；`research.md`（**已落位**·批 C #53，sample HTML 外部参考指针登记） | 仓库根主原型 `prototype/index.html` ＋ `docs/requirements/project/prototypes/ux-spec.md`（**已落位**·批 C，1633 行：原 `docs/design/03-体验规范.md`，**minicheck 运行时解析、格式逐字不动**；tools/ 读取路径同步归批 E） | `docs/requirements/project/prototypes/design-direction.md`（**已落位**·批 C，43 行：设计系统 §0–§1+01 提案结论指针；视觉验证 NOT-VERIFIED，6 未决项） | `docs/requirements/project/prototypes/design-tokens.md`（**已落位**·批 C 合并生成 1596 行：设计系统 §2–§7 主源+03-视觉定稿有效部分；项目级唯一权威；两端 71 令牌 equal 实测） | `docs/requirements/project/platform-risks.md`（**已落位**·批 C 新建 181 行：体验规范 §3.4/§3.5/§4+设计系统 §7.3 P1–P8+B2 H7/H9；**H7 现状冲突待用户拍板**）（现数见 project/handoff.md『原型与平台依据』登记：178/1639/49/1610/183） |
| kit | `docs/requirements/kit/prd.md`（**已落位**·批 B 整理） | `docs/requirements/kit/handoff.md`（**已落位**·批 B） | `prototype/index.html`（**D-188 · 2026-11-04-1 并入主原型**，容器 `#pg-kit`；模块 `prototypes/prototype.html` 已退役 git rm，`prototypes/core.js` 闸门绑定**原位不动**、全文已内联进主原型） | `docs/requirements/kit/prototypes/design-direction.md`（**已落位**·批 B：最小有据版，指针对接 project） | `docs/requirements/kit/prototypes/design-tokens.md`（**已落位**·批 B，**不复制令牌表**） | `docs/requirements/kit/platform-risks.md`（**已落位**·批 B：compressImage 语义待核/相册写入/canvas 4096/getRandomValues/L3 未验，标 ⏳） |
| ledger | `docs/requirements/ledger/prd.md`（**已落位**·批 B 整理） | `docs/requirements/ledger/handoff.md`（**已落位**·批 B） | `prototype/index.html`（**D-188 · 2026-11-04-1 并入主原型**，容器 `#pg-ledger`；模块 `prototypes/prototype.html` 已退役 git rm） | `docs/requirements/ledger/prototypes/design-direction.md`（**已落位**·批 B：最小有据版） | `docs/requirements/ledger/prototypes/design-tokens.md`（**已落位**·批 B；支出红/收入绿/16 类色板为事实令牌登记处） | `docs/requirements/ledger/platform-risks.md`（**已落位**·批 B：真机麦克风/相册拒绝路径/request 合法域名/30s 计费） |
| todo | `docs/requirements/todo/prd.md`（**已落位**·批 B 整理） | `docs/requirements/todo/handoff.md`（**已落位**·批 B） | `prototype/index.html`（**D-188 · 2026-11-04-1 并入主原型**，容器 `#pg-todo`；模块 `prototypes/prototype.html` 已退役 git rm） | `docs/requirements/todo/prototypes/design-direction.md`（**已落位**·批 B：最小有据版） | `docs/requirements/todo/prototypes/design-tokens.md`（**已落位**·批 B，以指针对接） | `docs/requirements/todo/platform-risks.md`（**已落位**·批 B：订阅消息 T-10/隐私接口 T-13/插件边界 T-20） |
| weight | `docs/requirements/weight/prd.md`（**已落位**·批 B 整理） | `docs/requirements/weight/handoff.md`（**已落位**·批 B；**D-005/Q3 取整待拍板**登记在该文件） | `prototype/index.html`（**D-188 · 2026-11-04-1 并入主原型**，容器 `#pg-weight`；模块 `prototypes/prototype.html` 已退役 git rm，`tools/unit-assert.js` 原位） | `docs/requirements/weight/prototypes/design-direction.md`（**已落位**·批 B：最小有据版） | `docs/requirements/weight/prototypes/design-tokens.md`（**已落位**·批 B；3 个 `--wt-*` 模块令牌登记处） | `docs/requirements/weight/platform-risks.md`（**已落位**·批 B：R-1 敏感信息出网/R-3 存储格式/R-6 名字撞车） |

> 已落位=文件现存在于该路径。**批 E 后全部映射目标已落位**（批 B 四模块 → 批 C expiry/project → 批 D 项目级 handoff 与 L3 清单 → 批 E testing/development/快照与 tools 路径同步），「迁移中」标注已于批 E 末清零；各映射的版本/确认依据见各模块 handoff.md 头部。

### 项目级字段

| 字段 | 值 | 说明/依据 |
|---|---|---|
| development_root | `docs/development/`（**已落位**：批 C #51/#52 迁入 `project/history/`，批 E #56–#59 迁入 `kit/tests/{r48,r49,r50-r51}/` 与 `weight/tests/r52/`，本席 `find -type d` 实测齐全） | 现状：kit/weight 的 `tests/{r轮次}/` 验证记录（②tests 性质）与 `project/history/`（含 snapshots/ r61、r62 闸门证据；批 C 迁入的闸门基线轮次记录与变异闸技术总结两份；**`2026-11-01-工程教训摘录.md`——方案 #67/T36 批 E 遗漏未建，2026-11-03 复核发现后由本席补建**，34 条编号+2 条未编号教训逐字摘自 `.workbuddy/memory/2026-10-31.md`、另 10-29 通用教训 6 条/10-30 踩坑 6 条，引文逐行 `grep -F` 核对一致；原文留 .workbuddy）。**无②架构/契约/任务书/周期产物**（本项目零后端、无②周期）。项目级②档案统一放 `docs/development/project/history/`，与 dev 规范树 `{模块}/…` 的偏差在此登记（方案 S5） |
| development_handoff_path | **unknown** | 无②交接。理由：本项目开发走 WorkBuddy/评审轮，非 fused-mp-dev-team ②周期 |
| contract_path | **N/A** | 零后端无接口契约。评估人：fused-mp-dev-architect；依据 PRD §14 零云函数（D-010） |
| development_reviews_path | **unknown** | handoff-contract:17 定义为②评审 `docs/development/{模块}/reviews/{development_cycle}/`；本项目无②评审周期。**验证记录（tests/）不是评审产物，不得冒填**（方案 B5） |
| testing_root | `docs/testing/`（**已落位**：批 D 迁入 L3 清单+更正链、批 E #62 迁入 .e2e 全部 34 文件并删空目录，D-006；本席 `find` 实测 cycles/L3/test-plan/test-cases/coverage/history 齐全） | ⚠️ `docs/testing/L3真机验收清单.md` 是**人工真机验收执行清单：由用户执行、agent 不得代填已验**；它不是③周期 coverage 资产，**不得归档进 cycles/**（方案 §4.1 S5） |
| state_path | `docs/testing/cycles/2026-10-28-defect-fix-e2e/state.md`（**已落位**·批 E #62） | 周期已 **done**（verdict: pass，34/34；fullstack-e2e 协议） |
| development_cycle | **无关联 DEV 周期** | 该周期为 fullstack-e2e 协议自收口，无③裁决官、无②周期（cycles/report.md 已注明协议来源，批 E 新汇编） |
| legacy_code_review_path | `docs/testing/cycles/2026-10-28-defect-fix-e2e/inputs/code-review/2026-10-25-full-review-handoff.md`（**已落位**·批 E #62） | 2026-10-25 全项目审查交接（CR-001~016+R-001+B-001），保留原文件名 |
| runtime_capabilities | 见「产物与恢复指针·本会话实测」 | 迁移会话实测记录，随批次更新 |

## 个人协作偏好

| ID | 当前明确偏好 | 适用范围 | 用户依据 D/C-ID |
|---|---|---|---|
| — | 当前无登记（用户明确表达的沟通/交付/阅读偏好尚未登记；候选观察见项目习惯节） | — | — |

## 项目习惯

| ID | 当前约定 | 适用范围 | 依据 |
|---|---|---|---|
| H-01 | 编号不重编：F/AC/Q/K/T/R/O/B/L 保留原号；R-ID 三义（调研证据/产品风险/评审问题）以文件路径区分；新决定 D-ID 自 D-001 独立编号 | 全项目 | 方案 §0.3/§3.4；handoff-contract 字段语义节 |
| H-02 | 历史快照与「误述-更正链」**原文一字不改保留**（r60 纪律：「原文一字不改地保留（那是『我犯的错』的记录）」）；剥离只搬不删 | history/* | CHANGELOG r60:473-475；方案 §0.2 |
| H-03 | 「台账」为内部术语，**用户可见文案禁用** | 用户可见文案 | D-028（PRD.md:2112-2113） |
| H-04 | L3 真机验收清单**由用户执行、agent 不得代填已验** | 测试资产 | L3 清单:7-8 |
| H-05 | 测试/探针类文件**不进 `tools/`**（tools 文件数 180 被 DoD 103 守卫，防文件数漂移） | 工具放置 | D-143；现状梳理.md:167 |
| H-06 | CHANGELOG 为 v/r 双轨编号（v1.1–v2.1 需求轮 + r27–r64 实施轮）；历史条目内旧路径不追改，登记映射 | 历史流水 | 盘点 expiry-records §2-11；T30 将补头部说明段 |
| H-C01（候选观察，**未经用户确认为习惯**） | r60/r61 工程纪律三则：①L3 条数声称必须机器核对 ②新守卫必须配负向测试 ③审计器与真闸门冲突先怀疑工具 | 工程验证方法 | D-145（CHANGELOG r61:332-371） |

## 当前关键决定索引

> 全量 **204 条**见 `history/decisions.md`（D-164 起迁移后直接写入；D-182~D-184 = C-004；D-185~D-187 = C-006 IA 重构；D-188/D-189 = C-007 合并；D-190 = C-008 round-7 修复轮）；此处仅保留当前任务最活跃索引。

| D-ID | 生效结论简述 | 影响模块/F-ID | 权威正文位置 |
|---|---|---|---|
| D-001/D-002 | 完整迁移 + 工作区当前稿保护（绝不 reset/checkout/stash） | 全仓 | 台账一组；方案首部 |
| D-010 | 零云函数：设备直连+用户自配密钥（DoD 97 用户级约束） | 全项目架构 | expiry/prd.md §14（**已落位**·批 C） |
| D-019 | 放弃订阅消息，恢复须显式授权（#8 留未决） | expiry F-06 | 台账 D-019；expiry/prd §16.2（已落位） |
| D-022 | r65 暖纸调性定稿（梅子紫 #4d3045，身份色 12 冻结） | 全项目视觉 | project/prototypes/design-tokens.md（**已落位**·批 C） |
| D-027 | 工具箱导航层级与默认工具规则（ADR-001） | project | ADR 映射表 |
| D-076 | 扩品终局收口：13 项不做，重开须用户点名 | kit/全项目 | 台账 D-076；kit/prd §2.2（批 B T16 已登记） |
| D-077 | 记账/待办重开并已落地（「继续把记账和待办做完」） | ledger/todo | 台账 D-077 |
| D-164 | weight 取整=**四舍五入**（67.55→67.6），用户 2026-11-03 拍板，取代 D-129 截断；代码/单测/变异/原型/断言五处一致 | weight F-02 | 台账 D-164 |
| D-166 | 执行整体梳理评审 **A 档 8 条文档修正**（EX-RV-01/02/03、PJ-RV-02/03、kit R-23、weight R-21、ledger R-22）；仅改文档、行为零改动；六文档闸门 exit 0 | expiry F-01/02/04、project prd §5.9 + F-01、kit F-01、weight prd + F-03、ledger F-03/04、todo F-01/06 | 台账 D-166；各模块 requirements-changes |
| D-167~D-181 | **用户 2026-11-03 全量拍板（「全部按照你的建议来」）**：TODO-Q03 设置页区块+备份键、R22-Q01 权限三件套、TODO-Q04 以实现为准、§5.9 第 7 块、B-001 维持、#8 不恢复（§16.2 原子同步）、#21 归 v1.1、共享待办不做、H7 维持现状（B2 搁置）、VIS-01 四原型补绘暖纸（已落）、LEDGER-Q02 生产色板回写、KIT-Q05 埋点不做、VIS-02 随轮、第四组批处理（TERM-01/PRD-DIR01/ADR-F01/PRJ-HIST01/gitignore/MIG-E01/REV-01）、CONFIRM-01+L3 草案启动（KIT-Q04 留用户体验后定） | 六模块全域 | 台账逐条；round-2 复审见各模块 reviews round-2 |
| D-188~D-190 | **D-188** 单一整合原型（五原型并入 `prototype/index.html`，四模块原型文件退役）；**D-189** 合并三则裁决（断言口径翻转/模块焦点环=下限/走查面板+`?shot=` 前缀制）；**D-190** round-7 实点复查与修复轮（用户实点暴露盲区 → 原型 17 项〔2026-11-04-2·15201 行〕+ 文档 25 项 + H-02 三快照乱码例外留痕；六闸绿 + 主理人回归 12 项过） | 全项目 | 台账逐条；conversations C-007/C-008 |

## 当前未决与依赖

> 2026-11-03 全流程 + C-004 + C-005 后：原 25 行未决项中 **25 项已关闭**（20 项由 D-167~D-181、ROUND3-01/LEDGER-INC 随 round-3、L3-UX01/KIT-Q04 随 D-183/D-184、CONFIRM-01 第一批 D-182、VIS-WALK 随 round-4 视觉走查补拍批——①~④ 全收口、⑤ 部分收口）。下表只列**仍开放**项。

| Q-ID | 问题 | 前置依赖 | 影响/是否阻塞 | 下一步 |
|---|---|---|---|---|
| CONFIRM-01 | **第一批 weight 9 条已全认可（D-182）→ weight PRD v1.0 定稿。第二/三/四批清单已出齐待答（C-005）**：ledger 11 条（`ledger/handoff.md` 「CONFIRM-01 第二批」）→ todo 15 条（`todo/handoff.md` 「第三批」，#9 现状未做、认可「做」则补规格交 ②）→ kit 12 条（`kit/handoff.md` 「第四批」，Q-01 目录 29 项 + Q-02 命名「百宝箱」为核心，全认可则「未定稿」消除） | 用户逐条答「认可 / 要改」 | 三模块 PRD 定稿；不阻塞已上线功能 | 用户作答（三批可一次答齐或分批） |
| IMPL-② | **需求就绪 · 待②实现**（权威登记：`todo/handoff.md`、`weight/handoff.md` 同名节）：D-167 设置页「待办」区块 + `exportPayload` 补 `todo` 键；D-168 todo/weight 权限弹窗补「去设置」；另 `app.wxss:99` 衬线选择器组（D-179①）、miniprogram 注释内旧称谓（D-180 界外）、`kit/prototypes/core.js:15/:243` 旧称谓；**C-006 增量（D-185~D-187）**：core.TOOLS 删 countdown 行 + i18n `toolCountdown` + tools wxss 注释、`pages/tools` 删除 + app.json overview 提首 + 今日总览五入口区、defaultTool 全链移除（app.js 分流/设置页 UI/存储键/导出 schema **v4→v5 bump + 迁移**/受牵连测试 ~10 文件改写） | 用户派 fused-mp-dev-team | 用户可见行为；不阻塞需求侧 | 用户决定何时开 ② 周期 |
| TERM-01-R | 残留 1 处：`expiry/prd.md:2894` §14.2 方案 B 行「见 §16.2 #8」旧措辞被变异锚 M306 整行锁定——**主理人裁定接受残留**（指针仍解析到已决项） | 不处理 | 无 | 关闭（接受） |
| VIS-R24 | 数字字体栈跨模块未统一：weight `.num` 等宽栈 vs todo 无衬线+`tabular-nums`（设计师映射显式保留，weight design-tokens :33） | 下一视觉走查轮裁定 | 跨模块观感细节；不阻塞 | 下一视觉轮 |
| VIS-WALK-⑤R | round-4 剩余建议级：stats-income 环心金额行宽紧贴环孔内缘——**实现期留意**（不阻塞、无规格改动） | 随 ② 实现处理 | 观感细节 | ② 周期 |
| SPEC-SYNC-IA | C-006 后三份视觉稿陈旧引用未清（design-direction 工具箱 6；design-tokens 工具箱 8/倒计时 16/设默认 4；ux-spec 除头注外 工具箱 10/倒计时 2/设默认 2）+ 建议 shot_prototype 补 `05-overview-empty` 空态图 | 随 ② 后统一轮（本轮已加头注指向 D-186） | 视觉稿与现 IA 措辞漂移；不阻塞规格与闸门 | 下一文档/视觉轮 |
| A11Y-MOD | **D-189 缺口①：并入模块侧 44px 热区未按 DoD 39 复核**（并入未改模块设计；百宝箱 `.mini` 28px、`.navback` 30px 等 <44px 控件在整合原型内原样保留）；本轮已自动补 `:focus` 焦点环（DoD 59） | 各模块需求目录单独走查（ledger/todo/weight/kit） | 模块内可达性；不阻塞整合原型走查 | 下一模块走查轮 |
| PJ-R6-03/06 | round-6 建议级：① `__MERGE_NAV__.show()` 运行时 hidden 翻转**无断言无变异**（现靠截图+实点兜底）；② todo 段 `m_pad`（index.html:10938）死代码含 `String(n).pad(…)` 不存在方法、调用即 TypeError——**主理人已溯源 HEAD：原模块文件 :262 逐字同源，并入前既有、非 D-188 引入**，按「合并不改模块行为」纪律未修 | 下一闸门强化轮 / todo 模块走查轮 | 建议级；不阻塞 | 随下一轮 |
| GATE-HARDEN | **闸门强化遗留两项**（C-007 变异假绿事件产出）：① JS 侧尚无 `mainScript` 提取器——模块 JS 与主原型 JS 同处一个内联 script，JS 子串断言理论上同样可被模块模板字符串影子护住（当前四模块无同名模式，**无实际失明**）；② 「JSON 断言对 undefined 值键恒盲」规则未入册——下一个把某字段从 DB 删除的功能变更会再造 M103 式盲点（须源码级判据）；③ round-7 新增同类：**内联 onclick 死引用**不进 `__MERGE_MODULE_ERRORS__`（RV-01 教训——已加 A9⑦ `go('toolbox')` 负锚定点防复发，通用的「内联导航目标 ∈ 模块视图集」校验未做） | 下一闸门强化轮（随六闸改版同批） | 防御性；不阻塞当前轮 | 随下一轮 |
| DOM-PROBE | `tools/dom_probe.js`（`npm run check:dom`）自 D-186 起整体失真：dump 目标 `?shot=tools` 对应**已退役**工具箱页、断言①~⑦ 全针对旧 IA；round-7 评审 RV-02 更正原型修复师跳过理由——探针 dump 的是**全 body DOM**，模块段视图本在其探测路径内（「不在探测路径」不成立），属既有债非 round-7 新增 | 随下一闸门强化轮（可与 GATE-HARDEN 同批） | 手动探针、非六闸成员，不阻塞；防「跑通即过」假验证 | 下一轮：重锚到今日总览新 IA 或整体退役（npm script 一并撤） |
| DD-⑥ | 视觉方向采用依据 D-022/D-050/D-051 均「授权决定（待关联）」——用户原始答复未关联（project design-direction 未决 ⑥，round-1/2 评审均标） | 用户确认或提供原始选择证据 | 视觉方向选择证据；不阻塞 | 可随 CONFIRM-01 批次一并确认 |
| LP-02 | ledger 识图权限拒绝路径已按 D-165 实现，待 L3 真机 | 真机 | ledger F-04 | L3 真机（用户执行，清单 §21 已扩至 119 条） |
| V1.1-BOX | 归档 v1.1 项（不阻塞、不需拍板）：PRD-#21 详情页恢复提醒（D-173）、B-001 提醒-归档语义重看（D-171）、ledger F-03 语音侧规格「去设置」vs 实现差异（LP-01 真机核对后回写） | v1.1 排期 | — | v1.1 |

## 产物与恢复指针

- 主 PRD/目标子文档：`docs/requirements/expiry/prd.md`（**已落位**·批 C，3473 行；原 `docs/PRD.md` 已离位）；各模块 prd 见接入映射表
- 原型/当前交接：expiry ＋ 四模块统一=仓库根 `prototype/index.html`（**D-188/D-190/D-193 · 2026-11-05-2 整合原型〔15162 行〕**：四模块并入 `#pg-*` 容器、今日总览五入口真导航；round-7 修复=四处模块导出去壳/旧工具箱视图删除/记账·待办落点 home·list/总览诚实文案/表单三态；四份模块 `prototypes/prototype.html` 已 git rm，kit `core.js`/各模块 design 文档原位保留）；交接文档=六模块 handoff.md（四工具模块批 B、expiry/project 批 C #53）+ 项目级 `docs/requirements/handoff.md`（**已落位**·批 D #54，原 `docs/现状梳理.md` 已 git mv 并清更正链）
- 视觉方向与采用依据：`docs/requirements/project/prototypes/{design-direction,design-tokens}.md`（**已落位**·批 C；采用依据 D-022/D-050/D-051 均「授权决定（待关联）」）；ux-spec 同目录已落位（minicheck 解析路径已由批 E 同步，D-149/D-151）；外部参考样例指针 `project/research.md`（批 C #53）
- 沟通与决定台账：`history/decisions.md`（D-001~D-190 + D-110/D-070 注记；D-164 起直接写入）＋ `history/conversations/2026-11-01-doc-migration.md`（迁移 C-001 起）＋ `history/conversations/2026-11-03-overall-review.md`（本轮 C-001~C-008；**C-003 含 round-3 原型师任务书全文，恢复用**）
- 已保存到：迁移 C-001、本轮 C-001~C-008（C-003 含 round-3 恢复执行记录；C-004 三件拍板 + 提交推送；C-005 剩余代理可做项全清——三批清单 + round-4 视觉走查 + WT-S1；C-006 IA 重构收口〔round-5 五维过、a823957 已提交推送〕；C-007 五原型合并收口〔2026-11-04，含四任始末/情报抢救/round-6 REVISE 已修全记录，6083a06 已提交推送〕；C-008 round-7 实点复查与修复轮〔2026-11-04/05，走查+doc-sweep 双清单 + workflow 修复 + 主理人回归〕）；D-001~D-190；六模块 reviews round-1 + round-2（12 份）+ round-3 两份 + round-4 视觉走查一份 + round-5 IA 一份 + round-6 合并一份 + **round-7 修复一份**（`project/history/reviews/2026-11-04-overall-review-round-7-fix.md`）；round-7 双清单 `project/history/2026-11-04-round7-click-through.md` + `2026-11-04-round7-doc-sweep.md`；本文件（批 A 建立 → 批 C/E → 2026-11-03 A 档 → 全流程大扫 → round-3 收口 → C-004 → C-005 → C-006 → C-007 → C-008）
- 未完成同步或验证：① **迁移目标路径已全部落位**（批 E 后 `docs/` 顶层仅剩 development/reference/requirements/testing 四目录，本席 `ls` 实测；`.e2e` 已迁空删除）；② tools/ 闸门脚本路径同步**批 E 已完成**（13+1 脚本，含 T11 六处 needMini/MINI_READS、DoD 91 四处原子同步、docnums 8 条树锚重写）；③ 快闸批 E 串行实测**全部 exit 0**：selfcheck 272/272 → dod_coverage 0 阻塞（DoD 122 条）→ minicheck 184 项全绿 → mutation-precheck 661/661 锚点、0 死变异 → npm test 572/572 → verify-optimize 20 项 → t11-check 69/69（conversations :549，各席实跑）；**mutation-check 仍未跑**（任务书留批 F 统一）；④ 台账 path:line 为 2026-11-01 盘点时点锚，行号随迁移漂移以内容锚为准；⑤ D-147 悬空清单已收口：批 E T31 全仓断链扫描修复 72 处、活文档断链 0；ADR-003 前瞻链接自愈（本席 `test -e` 实测 resolves OK）；⑥ D-009 计数已更正 20+2（见台账行）
- 下一步：①用户答 CONFIRM-01 **第二/三/四批**（三批清单已出齐：ledger 11 / todo 15 / kit 12，各模块 handoff；DD-⑥ 可一并答）或开 ② 周期（IMPL-②）/ 下一视觉轮（VIS-R24）/ 模块走查轮（A11Y-MOD + PJ-R6-03/06）；②L3 真机 119 条由用户按 H-04 执行；③C-006/C-007 已提交推送（`a823957` + `6083a06`）；**C-008 round-7 修复轮增量（52 文件 +406/−432）未 commit——沿用户「先不提交」口径，待授权**；④全量 mutation-check 未跑（重锚变异已副本杀死验证，全量数小时级留主理人决定）；⑤用户自点问题清单若提供可并入下一轮。
- 本会话实测（2026-11-04/05 C-008 round-7 轮，主理人）：真实浏览器走查（127.0.0.1:8899 静态服务）产出 R7-P-01~07（P0 导出断链=82+ 处内联 onclick 静默失效，`?shot=`/grep 双盲）+ 分析师 R7-D-01~25；CreateWorkflow 修复轮四阶段（原型修复师 17 项/文档修复师 25 项并行 → 收口同步员 → 六闸循环至绿〔闸门修复手处理 U+FFFD 6 处〕→ 评审官 round-7-fix **42 项过 + REVISE 1〔HIGH〕+ LOW 2**）；原型 15305→**15201**（版本 2026-11-04-2）、闸门锚重锚 A8/D76/F21/M320 + 副本杀死验证、行数锚 15201 + sync_docnums 回填；H-02 例外 3 快照仅乱码修复（diff 逐处核对）；主理人回归 12 项全过（冷启动/四落点/todo·weight 按钮复活/表单三态/诚实文案/无 JS 错误）；**REVISE 处置（主理人）**：RV-01 三处 todo 返回键 `go('toolbox')` 残留〔点击整屏空白〕修复（落点视图 `‹`→`__MERGE_NAV__.exit()` 退总览、设置页 `‹`→`go('list')`；15201 行不变）+ verify-optimize **A9⑦ 负锚**（`go('toolbox')` 字面量禁现，杀死验证红→复绿，项数守恒 20）+ 六闸复跑全绿 + 返回键浏览器回归过（列表/空态退总览、设置页回列表、模块错误 0）；RV-02 → DOM-PROBE 未决行；RV-03 时序差关闭（项目文件 U+FFFD 实测 0，评审官+主理人各两轮）；U+FFFD 全仓复扫 0；工作流评审官首轮撞 5h 配额（code 1308）、01:30 重置后自动续跑零重跑（评审官浏览器实测时 `pkill http.server` 误杀过本会话 8899 服务一次，已重启）；**未 commit**；全量 mutation-check 与 npm 单测未触发（miniprogram/ 零改动）。
- 本会话实测（2026-11-04 C-007 五原型合并轮，主理人）：四任脚本化合并（前三任教训链见 conversations C-007）产出 `prototype/index.html` **15305 行**（恰 1 内联 script / 4 pgroup / 「仅小程序端」0 / view-id 唯一集合零丢失——comm 对账空）；**变异闸经历假绿→拆穿→真绿**（四任初报 661/661 系闸门运行期改文件致文档漂移假击杀；主理人定向复验抓出 M26/M28/M103 真漏网——影子规则/MODULE_CLASSES 误豁免/D-187 轮既盲，四任类修复 mainCss 提取器 + 八处断言改判 + M103 源码级判据后**六闸全 EXIT=0、661/661 真绿**，主理人独立复验 selfcheck 9445 行 EXIT=0 + 三条定向 3/3 抓到）；行数锚同步 handoff（15305/**9445**/6374）/README/本文件；文档指针收口 16+22 文件（分析师）+ 主理人 2 处 + 四模块 requirements-changes 登记；断头工具 2 条改道（date-assert 18/0、unit-assert 53/0 实跑）；U+FFFD 本轮全部写盘文件 0；截图 9 张 `/tmp/shots-2026-11-04-merge/` 四任逐张目视 + round-6 评审官独立逐张目视双过；**未 commit**。
- 本会话实测（2026-11-03 整体梳理评审与 A 档，主理人）：评审六文件 `wc -l` 67–92 行均存在；A 档后 `git diff --stat` 27 文件 +135/−51、U+FFFD 零命中、受保护文件零被动；文档闸门串行 exit 0：selfcheck ✅、dod_coverage 无阻塞、docnums、minicheck 守卫全过、mutation-precheck 661/661 无死变异、verify-optimize 20 项；**未跑** mutation-check 完整变异（文档修正不改锚点，不触发）、npm 单测（无代码改动）、t11-check（迁移期探针，tools 未动）；**未渲染/目视任何页面**（评审视觉维度全 NOT-VERIFIED）。
- 本会话实测（2026-11-03 全流程，主理人）：派发七席位 10 次（平台席 1、分析师 3、设计师 1+2 续、原型师 1、评审官 2+2；其中首轮分析师/设计师撞 5h 配额 07:16 中断但已写盘、07:21 重置后新代理回读核验补齐；round-3 原型师两次派发均「exceed quota limit」09:4x）；主理人亲做 §16.2 原子同步（prd :3444 已决行式 / 根 handoff §6.4 21 条、§6.5 1 条 / selfcheck DoD 97 断言 :5966-5985 / `sync_docnums` 回填 9283→9292）、.gitignore、MIG-E01 注释、D-070 注记；六闸终态 **exit 0**（selfcheck 全过、dod_coverage ✓272/✗0——首跑 ✗2 为瞬时抖动重跑即过、docnums、minicheck 全过、mutation-precheck 661/661、verify-optimize 20）；行数守卫 index.html 3455 / prd 3473 / 根 handoff 455 / GLOSSARY 801 全部不变；81 文件 U+FFFD 零命中（本轮主理人与分析师各自写入时共出现 ~9 处乱码，均当场修复——见记忆 zcode-write-mojibake）；截图 21 张 `/tmp/shots-20261103/`（主原型 1440×1000、模块 780×1688 @2x）由原型师产出、设计师自评 20 张、评审官①目视 5 张、评审官②目视 12 张；**主理人未独立目视**。
- 本会话实测（2026-11-03 round-3 恢复轮，主理人，新会话）：恢复核验无部分产出后派全新原型师（首派 500 死于开工前、重派完成）+ 全新评审官①②并行；主理人抽验九项与原型师回传吻合（行数守卫/两动作/版本注/R-25 注记/blur 原位/core.js 零改动/U+FFFD/24 张图/钩子分支）；收入色定稿前 grep tools/ 确认 `#436d54` 断言均属生产侧无冲突；**六闸串行复跑全部 exit 0**（selfcheck 全过 → dod_coverage 无阻塞 → docnums → minicheck 全过 → mutation-precheck 661/661 无死变异 → verify-optimize 20 项，本轮无抖动）；U+FFFD 全部写入文件（7 文件 + 原型师 10 文件）零命中；行数守卫 index.html 3455 / ledger prototype 1550 / expiry prd 3473 / GLOSSARY 801 不变；git 终态 67 M + 16 新建 = 83 文件（`git ls-files --others` 实数，目录折叠致 status 短格式 77 行）；**未 commit**。主理人仍未独立目视截图（视觉判定归两位评审官，均回传逐图 JSON 证据）。
- 本会话实测（2026-11-03 C-005 收尾轮，主理人）：分析师三批清单逐节核对（ledger 11/todo 15/kit 12，「不代用户确认」口径一致；todo #9 现状未做如实登记）；原型师补拍 8 张自测五项过、主理人抽验行数漂移三处（3455→3550 / 1550→1594 / 1527→1551）并同步根 handoff 两锚（selfcheck DoD 91/103 消红）；评审官 round-4 8/8 pass 零 REVISE、WT-S1 建议级由主理人当轮修复（platform-risks:65 改述，grep 实测 prd 全文「用户指定」0 命中佐证）；六闸复跑全 exit 0（selfcheck / dod_coverage / mutation-precheck 661/661 / verify-optimize 20 / **minicheck 含 docnums 对账**——docnums 直跑为纯模块空转，不再单列；minicheck 其间一次 exit 1 为瞬时抖动，连复三次 0，与 C-004 记录的抖动签名一致）；U+FFFD 增量 38 文件（36 M + 2 新）零命中；git 终态对 0775a01：36 M + 2 新 = 38 文件、+501/−92；**未 commit（用户明示）**。主理人未独立目视截图（视觉判定归评审官，回传逐图证据已落 round-4 评审文件）。
- 本会话实测（2026-11-03 C-006 IA 重构轮，主理人）：首轮并行派发撞 5h 账户上限（分析师亡于中途留 5 文件、原型师空转 62 分钟被停）；22:30 重置后重派二任——分析师回读核验前任全保留（仅补 ledger F-06 半句）+ 续派 4 次单点收口（Q-06/键数 15→14×4/save 21×3/DoD 60「2 处检查返回值」/escapeHTML 23+格式）；原型师完成重构 + 续派 2 次（闸门脚本 5 文件 +378/−269、13 死变异重锚/换守 661 守恒 + 副本 13/13 杀死验证、escapeHTML 登记行 + DoD 87/89 放宽实质不变）。主理人抽验关键声明均吻合；六闸串行终跑全 exit 0（其间无抖动）；npm 单测未跑（miniprogram/ 零改动）、全量 mutation-check 未跑（数小时级，13 条锚点已单独杀死验证，六闸纪律历来跑 precheck）；行数守卫终态 index.html 3427 / expiry prd 3473 / L3 469 / GLOSSARY 801 / 根 handoff 455 / selfcheck.js 9365 / mutation-check.js 6368；U+FFFD 39 文件零（含 tools 侧顺带修 1 处 HEAD 历史乱码）；未 commit。
- 本会话实测（runtime_capabilities）：批 A 快照与修正轮、批 C #53 轮记录见 conversations 本席前两小节。**批 E 末轮（2026-11-02，本席）**：`ls docs/`=development/reference/requirements/testing（现状梳理.md/L3/验证记录/snapshots 均已离位）；`.e2e` 不存在；`find docs/testing -maxdepth 2` 见 cycles/L3清单/test-plan/test-cases/coverage/history 齐全、`docs/development/{kit/tests/{r48,r49,r50-r51},weight/tests/r52,project/history/snapshots}` 齐全；`expiry/history/snapshots/` 17 项目录；README:129 已是「14 条」（批 E #65 已改）；todo 5 处根表链接已收口（F-07:8/F-08:6/GLOSSARY-待办:4/research.md:295-296 实测解析 OK）；ADR-003 `../../../GLOSSARY.md` 自愈 resolves OK；`tools/_chief_snapshot_r15.py:32` 旧路径仍在、无失效注释（MIG-E01 未处理）。**未测试**：本席未跑任何闸门（批 E 各席已实跑如上；mutation-check 归批 F）；未渲染/目视任何页面

## 活动任务检查点

| task-id/执行席 | 动作/依赖/对象号 | 开始时间及来源/时区 | 截止或下次检查 | 日志路径 | 运行状态/退出码 | 结果已消费及证据 | 副作用/恢复或取消条件 |
|---|---|---|---|---|---|---|---|
| **DEV-project-20261113-01 / WF1 架构师（fused-mp-dev-architect）** | 读六模块需求 2026-11-06-3 + 原型 2026-11-06-4 修订1 + 生产 `miniprogram/`@`1a00e72`，产出当前架构快照/data-model（含 schema v4→v5 迁移防护）/T-ID 任务书（按依赖分批） | 2026-11-13 派发/D-212/CST | 回传后主理人核验 | docs/development/project/（产物落盘） | 进行中 | 未消费 | 只写 docs/development/project/；源码只读 |
| 批A-记录 / 主理人助理·恢复入口与决定台账（fused-mp-req-analyst） | 新建 WORKING-CONTEXT.md、history/decisions.md、history/conversations/2026-11-01-doc-migration.md（方案 §4.1/§4.2/§6 批 A）＋修正轮（DoD 77 备份密钥副本处置 D-146、台账补录 D-146~D-148、ADR 映射表更新） | 2026-11-02 03:00 前后起/任务书/CST | 批 A 收口 | conversations 本席小节+修正轮小节 | **完成**（三文件写入成功；修正后 `node tools/selfcheck.js` 实跑 exit=0） | 待主会话消费（字段齐/存在性核验） | 删除动作仅 1 处：backup 内 `worktree/config/minimax.local.json` 冗余副本（diff 实测与原位逐字节一致，零丢失，D-146） |
| 批A-迁移 / 主理人+席位（#1–#13+T28/T29/T30） | git mv/mv 迁移零闸门对象+断档补记+ADR 状态行 | 2026-11-02/方案 §2.1 | 批 A 收口（selfcheck 仍 0） | conversations 两席位小节（#7–#13、#1–#6） | **已完成**（两席位小节记录 #1–#13 全部落位；selfcheck 修正后 0 实测） | 待主会话消费 | 见方案 §7；untracked 已有 backup-2026-11-01 副本（密钥文件除外，D-146） |
| 批B / 各席位（T12–T19、T31–T33；T22 按 D-005 暂停） | 四工具模块 prd 整理 + handoff/platform-risks/design-direction/design-tokens 新建 | 2026-11-02/方案 §6 | — | conversations 批 B 各席位小节 | **已完成**（批 C #53 时点实测四模块 ×{handoff/platform-risks/design-direction/design-tokens} 全部非空；weight/handoff.md:19 已登记 Q3 取整待拍板） | 本表映射已改「已落位」 | 见方案 §7 |
| 批C-主体 / 架构师·平台把关·需求分析师·视觉设计师（T01、#41–#52） | expiry 拆分（prd+F-01…F-07）、project 拆分新建（prd/F-01/ux-spec/design-direction/design-tokens/platform-risks）、`docs/development/project/history/` 迁入 | 2026-11-02/方案 §6 | 批 E 追加台账 | conversations 批 C 四席小节（:350 起） | **主体完成**（本席 #53 时点实测全部落位；待追加台账条目在各席小节） | 本表映射已改「已落位」 | 见方案 §7；D-009 §16.2 计数待批 E 更正 |
| 批C-#53 / 主理人助理·恢复入口与决定台账（fused-mp-req-analyst） | 新建 `expiry/handoff.md`、`project/handoff.md`、`project/research.md`（方案 #53/§4.3）＋ 本文件映射更新 | 2026-11-02 13:44 后/任务书/CST | 批 D 开始前 | conversations 本席「批 C #53 记录」小节 | **完成**（三文件写入成功，就绪状态按批 C 实际产出核对；**台账 decisions.md 本轮未改**，按批 C 纪律） | 待主会话消费 | 无删除动作；只写本席所属文件 |
| 批D / 需求分析师（#54–#55） | `docs/现状梳理.md`→`requirements/handoff.md`（清更正链 12 处）、L3 清单→`docs/testing/`（T06 清理，更正链 25 行留档）；3 项裁量后入台账 D-161~D-163 | 2026-11-02 14:10–14:50 CST | — | conversations 批 D 小节（:461） | **已完成**（冻结区 diff 可逆验证、CLAIM/DoD96/M305 解析重放全过） | 本表映射/未决表已并入其登记 | 无 git commit |
| 批E / 架构师+前端+QA（§5.1–§5.4、#56–#66、T11/T31/T35） | tools/ 13+1 脚本路径同步、#56–#61 迁移、DoD 91 原子同步、T11 白名单（D-149）、T31 断链修复 72 处、miniprogram/prototype 注释 25 文件、.e2e→docs/testing（#62）、README #65；快闸串行 7 项 exit 0 | 2026-11-02 | 批 F 前完成 mutation-check | conversations 批 E 三小节（:497/:512/:532） | **已完成**（selfcheck 272/272、dod 0 阻塞、minicheck 184、precheck 661/661、npm test 572/572、verify-optimize 20、t11-check 69/69，各席实跑；**mutation-check 未跑留批 F**） | 本表 runtime_capabilities 已引用 | 无 git commit；探针/快照原样归档 |
| 批E-台账 / 主理人助理·恢复入口与决定台账（fused-mp-req-analyst） | 台账串行追加 D-149~D-163（合并批 B–E 待追加+成员回传，去重；D-009/D-070/D-121 修订）＋ 本文件更新到迁移后终态 | 2026-11-02 批 E 末 | 批 F 开始前 | conversations 本席「批 E 台账追加」小节 | **完成**（163 条编号连续实测） | 待主会话消费 | 未决事项登记类不入台账编号（甄别清单在小节内） |
| 批E-复核修正 / 同上 | 独立复核抓出方案 #67/T36 遗漏：`docs/development/project/history/2026-11-01-工程教训摘录.md` 宣称已建实未建 → 本席按方案补建（逐字摘录+来源行号）并纠正本文件 :40 宣称 | 2026-11-03 | — | conversations 本席「批 E 复核修正轮」小节 | **完成**（引文 62 行 `grep -F` 逐行命中来源；复核方同时实测 tools/ 路径同步通过：docnums 84 条命中恰 1、selfcheck 旧路径零残留） | 待主会话消费 | 新建 1 文件；未动 tools/ 与冻结区 |
| 批F / 主会话（迁移工作流） | 终验：mutation-check 完整变异 | 2026-11-03 | — | 迁移工作流记录 | **已完成**（661/661 抓到、EXIT 0；fast-forward 合入 main 并推送，`git log` 42abf8c/6af0c60；MIG-E01 未随批 F 处理，仍在未决表） | 已消费 | 迁移工作流收尾 |
| 整体梳理评审 / 评审官①②（fused-mp-req-reviewer ×2 并行） | cycle `2026-11-03-overall-review` round-1：expiry+project / kit+ledger+todo+weight 整体梳理、已知未决项核实、横向一致性 | 2026-11-03 | — | `history/conversations/2026-11-03-overall-review.md` C-001 | **已完成**（六模块 reviews 文件落盘，主理人实测） | 已汇总为 A/B/C 三档向用户汇报 | 只新建评审文件；未渲染 |
| A 档修正 / 分析师（fused-mp-req-analyst）+ 主理人验证 | D-166：8 条文档修正 + 6 模块 requirements-changes/handoff 同步 | 2026-11-03 | — | 同上 C-002 | **已完成**（27 文件；六文档闸门 exit 0，主理人实跑；diff 逐条复核） | 已消费；R22-Q01/PJ-RV-01/REV-01 入未决表 | 未 commit；分析师执行期 3 处乱码 1 处误删已即时修复并经 U+FFFD 扫描确认 |
| 全流程落地 / 平台席·分析师 A·设计师·原型师·分析师 B（D-167~D-181） | H7 收口；产品决定落地 6 模块规格 + handoff「待②实现」节；令牌映射与生产色板回写、§5.5/§6.2；四原型 + 主原型补绘 2026-11-03-2 + 49 锚点 + 21 截图；TERM-01 33 行 + CONFIRM-01 weight 清单 + L3 草案；主理人 §16.2 原子同步 | 2026-11-03 07:16–09:00 CST | — | conversations C-003 | **已完成**（六闸全绿） | 已消费 | 首轮分析师/设计师撞配额中断但已写盘，新代理回读核验；未 commit |
| round-2 复审 + 注记回扫 / 评审官①②·设计师自评·分析师回扫·设计师回扫 | 六模块 reviews round-2（零 REVISE，建议级 ~20 条）；设计师自评 20 张；分析师回扫 EX-RV-04~07/PJ-RV-04/R-27/R-25/R-10 登记；设计师回扫 PJ-RV-05/R-28/R-11/R-25/收入色建议 | 2026-11-03 08:30–09:40 CST | — | 各模块 reviews round-2；prototype-changes/requirements-changes 回扫条目 | **已完成** | 已消费 | TERM-01-R :2894 接受残留 |
| **ROUND3-01** / 原型师（全新代理）+ 评审官①②（全新代理）| R-26 重截 12 张、ledger 收入/stats 下滚补拍、overview focus 复拍、todo R-10/weight R-23/kit 注释小修 → round-3 限定复核 → 收入色终值 | 2026-11-03 上午两次派发 `exceed quota limit`；**新会话当日恢复**（首派遇 500 死于开工前、重派完成） | — | conversations C-003「ROUND3-01 执行记录」 | **已完成**（24 张全 pass、零 REVISE；R-26/PJ-RV-06/R-10 收口；收入色落定 `#436d54`〔2026-11-03-5〕；judge = reviews round-3 两份） | 已消费；**0775a01 已提交并推送** | 移交项归 VIS-WALK |
| **C-004 三件拍板** / 主理人（L3 转誊链 + 四项裁量）+ 分析师（三模块 PRD 落地） | D-182 weight 9 条全认可→PRD v1.0；D-183 L3 七条全选→清单 §21（L66×7）、二期 98→105、合计 112→119（README/根 handoff/expiry prd/清单四处同步）；D-184 KIT-Q04=等分 | 2026-11-03（用户「全认可/L3 七条全选/等分」） | — | conversations C-004 | **已完成**（主理人侧 + 分析师三模块 + 四项裁量〔ADR-004 状态行/platform-risks Q-06/handoff 旧路径/expiry handoff 版本链〕；六闸全 exit 0 含 minicheck 消红；U+FFFD 22 文件零；C-004 增量 22 文件 +139/−81） | 已消费（待复核结论随 round-4 评审文件收口） | 未 commit |
| **C-005 剩余代理可做项全清** / 分析师（三批清单）+ 原型师（视觉补拍 2026-11-03-6）+ 评审官 round-4 + 主理人（WT-S1/行数锚/落盘/闸门） | CONFIRM-01 第二/三/四批清单（ledger 11/todo 15/kit 12）；VIS-WALK ①~④ 收口 + ⑤ 部分；index.html 3455→3550 行数锚同步；C-004 待复核收口 | 2026-11-03（用户「先不提交，把剩余的工作全部做完」） | — | conversations C-005 | **已完成**（评审 8/8 pass 零 REVISE；WT-S1 当轮修复；六闸复跑全 exit 0〔selfcheck/dod/mutation-precheck 661/verify-optimize 20/minicheck——docnums 为纯模块实跑空转，对账在 minicheck〕；U+FFFD 38 文件零；增量 36 M + 2 新 = 38 文件 +501/−92） | 待消费（三批清单 + DD-⑥ 呈报用户） | **未 commit——用户明示先不提交** |
| **C-006 IA 重构** / 分析师×2 任（六模块 PRD + L3 + 批次注记 + 待②）+ 原型师×2 任（主原型 2026-11-03-7 + 闸门脚本 5 文件 + 13 死变异重锚）+ 评审官 round-5 + 主理人（台账 D-185~187/ADR-001/锚同步/对接串/终闸） | D-185 去倒计时占位、D-186 今日总览=第一页五入口（工具箱页退役）、D-187 设默认全量移除（defaultTool/schema v5）；主原型 3550→3427；L3 119/469 不变；expiry prd 3473 守卫全程保持 | 2026-11-03 深夜（用户「去掉倒计时模块 + 今日总览第一页」+ 拍板「默认工具一并移除/工具箱页退役」；首轮两席撞 5h 配额、22:30 重置后重派） | — | conversations C-006 | **已完成**（round-5 评审：规格/原型/闸门/截图/登记链五维——唯一 REVISE PJ-RV-07 已修 + 顺手 PJ-RV-08，建议级 PJ-RV-09 归 ② 任务书、10/11 不阻塞；修后六闸复跑全 exit 0；U+FFFD 零；终态 40 文件 +1136/−1006） | 已收口；judge = project/history/reviews/2026-11-03-overall-review-round-5-ia.md | 未 commit（沿「先不提交」待授权） |
| **C-008 round-7 实点复查与修复轮** / 主理人（浏览器走查 + 回归 12 项 + REVISE 处置 + 台账 D-190/C-008/本文件）+ 分析师（文档侧 25 条清单）+ workflow 四席（原型修复师·文档修复师·收口同步员·闸门修复手）+ 评审官 round-7-fix | R7-P-01~07（P0 导出断链/旧落点/诚实文案/表单三态等）+ R7-D-01~25；原型 15305→15201（2026-11-04-2）；六闸全绿；H-02 三快照乱码例外 | 2026-11-04/05（用户「我自己点已经点出很多问题了」+「/workflow 开始根据找出来的问题调整需求文档和原型吧」；评审官首轮撞 5h 配额、11-05 01:30 重置后自动续跑） | — | conversations C-008；round-7 双清单 + reviews/round-7-fix | **已完成**（走查清单落盘 → 修复轮四阶段 → 六闸 exit 0×6 → 主理人回归 12/12 → 评审官独立核验 **42 项过 + REVISE 1〔HIGH〕+ LOW 2** → 主理人处置：**RV-01 三处返回键已修 + A9⑦ 负锚 + 杀死验证 + 六闸复跑全绿 + 返回键浏览器回归过**；RV-02 登记 DOM-PROBE；RV-03 时序差关闭） | 待用户收口消费（跳过 5 项明细见评审文件 §二） | 未 commit（沿「先不提交」待授权）；8899 静态服务收口时停 |

> 批次状态以各执行席位回写为准；本表是索引不是证据。恢复顺序：本文件 → decisions.md（按 D-ID）→ conversations 最新小节 → 目标模块 prd/handoff。
