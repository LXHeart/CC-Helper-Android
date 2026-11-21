# 周期状态：TEST-project-20261115-01

落盘路径：docs/testing/cycles/TEST-project-20261115-01/state.md；唯一写入者：③主理人。
状态是调度索引，原执行记录是事实依据；更新失败先保留材料，暂停后续有副作用操作。

~~~yaml
cycle_id: "TEST-project-20261115-01"
development_cycle: "DEV-project-20261113-01"
project_root: "/Users/LXH/claude/CC Helper"
package_root: "/Users/LXH/.zcode/skills/fused-mp-test-team"
context_path: "docs/requirements/WORKING-CONTEXT.md"
decision_log_path: "docs/requirements/history/decisions.md"
plan_path: "docs/testing/test-plan.md（v1.0，2026-11-15 设计师产出+主理人核验分母自洽：唯一TC 66=P0 21+P1 32+P2 13；③必测54；未选12；冒烟10）"
requested_scope: "全周期（理解→计划→冒烟→多轮执行→三态验收）"
scope_version: "2026-11-15 用户本会话确认：全周期/core/375×812 截图纳入③；并发 N=6"
input_baseline: "需求=六模块需求 2026-11-06-3；原型=2026-11-06-4 修订1（单一整合 prototype/index.html，15154 行）；契约=N/A（零后端，D-010）；②交接=docs/development/project/handoff-dev.md（四要件✅，评审官终审 CONDITIONAL-PASS 条件已满足）"
code_baseline: "git HEAD **f58189c**（2026-11-16 ②修复 E2E-BUG-weight-001，fix_attempt_id=DEV-fix-20261115-01-R1；主理人核 diff e848f53..f58189c 代码 7 文件与 fix-handoff.md 声明一致）；②交接基线 8e2ab07；③裁决基线 e848f53；全部提交未 push（用户决定）；工作区未提交=③/用户文档（testing/**、WORKING-CONTEXT.md、conversations/2026-11-15-test-cycle-start.md）"
test_asset_version: "test-plan/test-cases v1.1 + coverage **v1.2**（2026-11-16 复裁终态同步：五态 66/0、AC 104/104、P1 32/32、verdict=通过指针、weight-007 双登记 run07 PASS/run04 FAIL 历史；主理人已核 U+FFFD 0 与数字自洽）；旧周期三件套已归档 history/2026-10-28-defect-fix-e2e/"
project_type: "native"
mp_artifact_path: "miniprogram/（project.config.json 为 gitignored IDE 副产物不得入库）"
deployed_builds: "无部署；模拟器运行态按执行期 open_project_window 后实测登记"
environment: "本机 macOS + 微信开发者工具（进程在跑，项目窗口未开、9420 未监听）；wechatide CLI v0.3.11 skill-call（clientName=ZCode，loginExpired=false，versionRelation=equal，cliTokenRequired=false；本会话无微信 MCP→走 CLI）；Node + miniprogram-automator（②已用 XPath 穿透）"
mode: "待计划定（预计 mixed：业务逻辑/存储真实，识别服务与第三方边界同②口径或按用例另定）"
phase: "done"
status: "completed"
task_status: "completed"
verdict: "**通过**（完整周期三态复裁，2026-11-16）——66 TC=PASS 66（③实测 60+②采信 6）/FAIL 0；P0 21/21、P1 32/32；AC **104/104**（weight F-07-AC-14/17 随回归 PASS 转满足）；未解决产品缺陷 0（E2E-BUG-weight-001=regressed，②行政关单待办不阻塞门禁）；N/A 12 项与观察项维持原口径。替代 2026-11-15「不通过（窄口径）」成为当前唯一结论"
verdict_source: "裁决官「判得明」verdict-20261116-reverdict.md（2026-11-16 复裁出具并落账；原 verdict-20261115.md 保留为历史）"
round: "2"
last_completed: "**裁决官三态验收报告出具（verdict-20261115.md）：verdict=不通过（窄口径）**。66 分母独立复核通过（③实测 60+采信 6；PASS 65/FAIL 1）；采信 7 组另抽 5 处锚点回原件逐字命中；F9.6 静态核验采认；两中断恢复可靠性认定；E2E-BUG-weight-001.md C 区已由裁决官补（修复与复测建议：A~D 全 PASS+预定回归选集+状态链 regressed/closed）；credit-audit 采信 6 组 P1→P2 笔误更正注记已加（裁决官发现、以计划三档表为准）。coverage v1.1 终版含 F9.6 补登（AC 102/104）"
next_action: "**周期全部收尾完成（2026-11-16）**：窗口已释放（close_project_window 不 quit，9420 未监听实测）·WORKING-CONTEXT C-016=复裁终态·memory 已更新·coverage v1.2 已同步。**遗留转交（不阻塞，责任方已登记）**：E2E-BUG-weight-001 ②行政关单+整链 closed 登记（经用户）；OBS-1/2/13/14+S-1+OBS-R1-01~05 转①/②下一周期；AC 微调 2 条留①；②交接反馈 1 条转②收口；③测试文档+WORKING-CONTEXT 未提交改动与 f58189c push 由用户决定；T-R1-01~04 工具教训供后续席复用"
blocked_by: "无（周期执行+裁决已闭环；等待用户转交决定与②修复，非本周期阻塞）"
authorization_ref: "用户 2026-11-15「开始验证吧」+启动答复（全周期/core/375×812 纳入③）——全周期语义含本机模拟器执行。边界=本机开发者工具模拟器（直用 miniprogram/ 工程，Q-T-03 主理人裁定单栈）；wx storage 写入含全量清空真实驱动；合成数据 E2ET- 前缀、组前重置、收尾恢复②等效基线或清空并落快照；截图归档；不接真实付费/通知外发/不碰提审发布/push。执行授权补充询问（2026-11-15 AskUserQuestion）用户未作答→不视为拒绝不虚构偏好，按既有全周期指令推进本地可逆操作；需用户配合项默认：Q-T-01 不构造列 BLOCKED、Q-T-02 胶囊点击 NOT-RUN，用户可随时改判"
updated: "2026-11-16（**复裁通过·周期 done**：regress-01 回归 5/5 PASS〔24/24 断言、零新增〕→视觉 13 图 11 pass/2 inconclusive 处置采纳→裁决官复裁 verdict=通过〔verdict-20261116-reverdict.md：66 TC 全 PASS、AC 104/104、P0 21/21、P1 32/32、缺陷 regressed〕→coverage v1.2 同步→收尾三件完成〔窗口释放/WORKING-CONTEXT C-016/memory〕。全链：用户「开始回归测试吧」→diff 核对→回归→视觉→复裁→落账，GUI 单席串行，并发 N=6 沿用）"
~~~

## 活动任务、资源和写操作

| pendingTask/taskId/执行席 | 动作与TC/对象ID | 开始时间/时区/截止或检查点 | 日志/状态/退出码 | 意图/提交/结果是否确认 | 结果已消费与证据 | 恢复/取消条件 |
|---|---|---|---|---|---|---|
| planning-01 / fused-mp-test-designer | 三件套 v1.0（已完成并核验分母自洽，2026-11-15） | 2026-11-15 04:4x~05:0x / +08:00 | 已回传并消费 | 无副作用（只写测试根三件套） | 已消费（coverage/test-plan/test-cases） | 关闭 |
| smoke-01 / fused-mp-test-executor-mini | 冒烟 10 条（已完成 2026-11-15 05:45，10/10 PASS，已消费并核对 results/截图/夹具） | 05:03~05:45 / +08:00 | 已回传 | 9 写操作全确认全清理（基线逐字节恢复） | 已消费（results-mini-20261115-01.md） | 关闭 |
| round1-b1 / fused-mp-test-executor-mini | round-1 批1（已完成 2026-11-15 06:31 落盘；**代理回传综合阶段被 Token Plan 上限切断，文件本体完整**——主理人已核 15 行五态+收尾节；执行事实=14 PASS + project-021 BLOCKED 登记） | 05:51~06:31 / +08:00 | results-mini-20261115-02.md（141 行完整） | 9+ 写操作台账全闭环、基线逐字节恢复（见 results 尾节） | 已消费（主理人核对） | 关闭 |
| visual-smoke-01 / fused-mp-test-visual-judge | 冒烟视觉批（已完成：通道核验 pass；6 pass/2 fail——2 fail=主理人判据拟制误差非产品缺陷，处置注记见存档） | 06:0x / +08:00 | 只读回传 8 行 JSON | 无副作用 | 已消费（原样落盘 rounds/smoke/visual-judge-20261115-01.md，署名） | 关闭 |
| round1-b2 / fused-mp-test-executor-mini | round-1 批2（已完成 2026-11-15：12/12 PASS，回归三修复点对照②证据全成立；run=20261115-03） | 07:0x~07:5x / +08:00 | results-mini-20261115-03.md（130 行） | 13 写操作全闭环、mock 全 restore、注入全还原、基线逐字节一致 | 已消费 | 关闭 |
| visual-r1b1 / fused-mp-test-visual-judge | 批1 补充视觉批（已完成：7 pass/1 fail——fail=撤销条 5 秒瞬态截图时序，断言已由 DOM+交互闭环，不影响五态） | 06:5x / +08:00 | 只读回传 8 行 JSON | 无副作用 | 已消费（原样落盘 rounds/round-1/visual-judge-20261115-01.md） | 关闭 |
| round1-b3 / fused-mp-test-executor-mini | round-1 批3（已完成 2026-11-15 14:0x：14 PASS+1 FAIL〔weight-007-A〕+project-021 解锁 PASS；run=20261115-04，135 行；回归 R-1×2/BUG-QA2-4 修复点全成立） | 08:1x~14:0x / +08:00 | results-mini-20261115-04.md | 11 写操作全闭环（故障注入单列还原）、基线逐字节恢复 | 已消费 | 关闭；FAIL 已立 E2E-BUG-weight-001 |
| round2-b1 / fused-mp-test-executor-mini | round-2 批首次派发（被 Token 上限切断：仅写 E2ET-P23 种子无产物；主理人已清复现场 deepEqual+冷重启验证在案） | 14:1x~14:2x / +08:00 | 无产物（未落盘） | 种子已随恢复清除 | 无可消费回传 | 关闭（由 b2 整批重派替代） |
| visual-r1b23 / fused-mp-test-visual-judge | 批2/批3 视觉批（已完成：**8/8 pass**，含 weight-003 MA7 必判两条+weight-007 缺陷证据确认；原样落盘 rounds/round-1/visual-judge-20261115-02.md） | 14:1x / +08:00 | 只读回传 8 行 JSON | 无副作用 | 已消费 | 关闭 |
| round2-b2 / fused-mp-test-executor-mini | round-2 整批重派（已完成 2026-11-15 15:3x：**7/7 PASS** run=20261115-05 + 探索会话 OBS-1/2、S-1、D12 证据齐；写操作闭环+基线恢复） | 15:0x~15:3x / +08:00 | results-mini-20261115-05.md | 已回传 | 已消费（主理人核对） | 关闭 |
| visual-r2-01 / fused-mp-test-visual-judge | round-2 视觉批（已完成：4 pass/2 fail——2 fail=②残留观察项证据升级〔OBS-1 fab 遮挡、OBS-2 环心三行〕，非产品缺陷不立案；原样落盘 rounds/round-2/visual-judge-20261115-01.md） | 15:3x / +08:00 | 只读回传 6 行 JSON | 无副作用 | 已消费 | 关闭 |
| credit-audit-01 / 主理人（本会话） | 采信批核（已完成 2026-11-15：**7 组全批准**；终态锚=fix-wf3/gate-0 690/690〔ok 494/536/598〕+gate-2 minicheck:153+qa-batch1 原 run+kit b74b663 后零改动；交接反馈=root *-final.txt 命名误导） | 已完成 / +08:00 | cycles/…/credit-audit-20261115.md | 只读②证据+写批核记录 | 已消费（结论入 state） | 关闭；coverage v1.1 由设计师执行 |
| coop-06 / fused-mp-test-executor-mini | 配合轮 375×812（用户已切机型 iPhone 12/13 mini，screenWidth/Height=375×812、windowWidth=375 实测；已完成 2026-11-15 16:3x：**project-024 PASS 15/15 + todo-005 PASS 4/4 + kit-001 补拍维持 PASS 不重复计数**；run=20261115-06，168 行，31 截图+34 夹具；写台账 8 行全闭环 KEYS_EQUAL=True；产品缺陷 0；T-35~T-38 新教训） | 16:0x~16:3x / +08:00 | rounds/coop/results-mini-20261115-06.md | 已回传 | 已消费（主理人核对+四项裁决） | 关闭 |
| visual-coop-01 / fused-mp-test-visual-judge | coop-375 视觉批（已完成 2026-11-15：**10/10 pass**；两项口径事实=375 窄屏正常滚动/横滑形态非缺陷；P5 滚动后可见+D-207 居中双通道闭环；原样落盘 rounds/coop/visual-judge-20261115-01.md） | 16:4x / +08:00 | 只读回传 10 行 JSON | 无副作用 | 已消费 | 关闭 |
| coverage-v1.1 / fused-mp-test-designer | 三件套 v1.1 终版对账（已完成 2026-11-15 17:0x：**周期五态合计 PASS 65/FAIL 1/BLOCKED 0/NOT-RUN 0/N-A 0=66 核销 ✓**〔60 实测=59 PASS+1 FAIL，+6 采信〕；采信 6 组+kit 页族落行带锚；双向映射 7+7 正式登记；F9.6 映射缺口→主理人静态补验通过→同日补登 AC 102/104，旧口径 0 残留自查过） | 16:5x~17:2x / +08:00 | docs/testing/coverage.md v1.1（+test-plan/test-cases v1.1 小改） | 只写三件套 | 已消费 | 关闭 |
| verdict-01 / fused-mp-test-adjudicator | 三态验收裁决（已完成 2026-11-15：**verdict=不通过〔窄口径，唯一原因=open P1 E2E-BUG-weight-001，其余门槛全满足〕**；66 分母独立复核通过；采信锚点抽 5 处回原件逐字命中；credit-audit P1→P2 笔误指出〔主理人已加更正注记〕；E2E-BUG-weight-001.md C 区已补；U+FFFD 0） | 17:2x~17:3x / +08:00 | cycles/…/verdict-20261115.md + bugs/E2E-BUG-weight-001.md C 区 | 只写两处 | 已消费（verdict 落账 state） | 关闭；复裁条件=②修复回归 PASS |
| **regress-01 / fused-mp-test-executor-mini** | **缺陷回归轮已完成（2026-11-16 16:05，run=20261116-01）：5/5 PASS、必需断言 24/24、零新增缺陷**——weight-007 A~D 4/4（原缺陷路径成立：同实例 pageId 13/rangeKey 90/scrollTop 120 精确恢复/重算与独立手算逐项吻合/历史 12 条 EXACT MATCH）+weight-004 6/6+weight-002 3/3+weight-001 6/6+project-014 5/5；基线冷重启后逐键 SHA-256 全等恢复；console 0 error（两通道）；环境=f58189c 工作区 clean、9420 LISTEN（本席开窗+cli auto）、实际机型 375×812（OBS-R1-01 口径登记）；产物=results 159 行 U+FFFD 0+截图 18+夹具 20（主理人已核存在性与乱码） | 15:2x~16:05 / +08:00 | rounds/regress-1/results-mini-20261116-01.md | 写操作台账 6 条全闭环（5 组 E2ET- 种子+产品自身写入+wx.showModal 替身已还原冷重启确认空） | 已回传 | 已消费（主理人核对） | 关闭；缺陷链→regressed（待②关单）；下一步=视觉送判→裁决官复裁 |
| **visual-regress-01 / fused-mp-test-visual-judge** | 回归截图送判两批 13 图（已完成 2026-11-16：**pass 11 / fail 0 / inconclusive 2**——2 inconclusive 均为主理人判据拟制超出单张画面〔w007-C 切换器不入画/p014-01 折叠线下〕，行为断言权威证据=数据读数+wxml 存档已在 results，处置注记随原 JSON 落盘，不影响五态；通道=Read 原生读图本周期第六批延续可用） | 2026-11-16 / +08:00 | 只读回传 13 行 JSON | 无副作用 | 已回传 | 已消费（原样落盘 rounds/regress-1/visual-judge-20261116-01.md，署名） | 关闭 |
| **verdict-02 / fused-mp-test-adjudicator** | 周期三态**复裁**（已完成 2026-11-16：**verdict=通过**——复裁条件 3 条逐项满足〔锚点抽验 gate-1 ok 536/537/538、red-test SUMMARY、qa/test-record；手算独立复算通过；视觉 2 inconclusive 处置均采纳〕；关键数字=66 TC 全 PASS〔实测 60+采信 6〕/FAIL 0、P0 21/21、P1 32/32、AC 104/104、未解决缺陷 0〔E2E-BUG-weight-001=regressed，②行政关单待办不阻塞〕） | 2026-11-16 / +08:00 | verdict-20261116-reverdict.md + bugs/E2E-BUG-weight-001.md C.6 追加 | 只写两处（U+FFFD 0 自查） | 已回传 | 已消费（verdict 落账 state） | 关闭；周期 phase=done/status=completed |
| coverage-v1.2 / fused-mp-test-designer | coverage 复裁终态数字同步（已完成 2026-11-16：五态 65/1→66/0、AC 102→104/104、P1→32/32、verdict=通过指针、weight-007 双登记 run07 PASS〔f58189c〕+run04 FAIL 历史保留；仅改 coverage.md 一文件；主理人已核 U+FFFD 0+数字自洽 66=60+6） | 2026-11-16 / +08:00 | docs/testing/coverage.md v1.2 | 只写 coverage.md | 已回传 | 已消费（test_asset_version 已更新） | 关闭 |

| 资源/会话/数据/Mock | 原值或开始状态 | 当前值/持有者/归属 | 下一席与交接条件 | 恢复/清理状态及证据 |
|---|---|---|---|---|
| 微信开发者工具（GUI） | ②交接待态→smoke 席开窗；中途为 ov-tabbar 穿透改 IDE 官方 CLI `cli auto --auto-port 9420 --trust-project` 重开同一工程（工程/AppID wxf4ae013f03f2847c/存储/SDKVersion 3.18.0 均未变，改前后存储回读一致→证据不失效） | **窗口开着+9420 LISTEN**；round-1 期=小程序执行席独占 | 批间不关窗不 quit；全部轮次结束后交主理人决定释放 | 未 quit（授权边界） |
| 模拟器数据 | ②等效基线（smoke 实测核对一致：expiry 1/weight 3+身高170/ledger 1/todo 0/analytics=true/deviceId=d-68bac02c + ②遗留 __qa_toasts__ 键） | smoke 收尾已逐字节恢复基线（fixtures/baseline-storage-20261115-01.json） | 各批自行 E2ET- 种子+收尾恢复基线 | 已恢复（smoke 收尾 simulator_refresh 后三键全等） |
| Mock | smoke 全程未启用（showModal/toast 均真实渲染） | 无遗留 mock | — | 无残留 |

并发预算：总并发 N=6（含主会话）；答复来源=用户 2026-11-15 本会话（AskUserQuestion 答复「6」）；适用任务=TEST-project-20261115-01 全周期（任务树根）；子代理上限 N-1=5；宿主容量=ZCode Agent 工具未报独立限额，生效上限=5；活动名额 0（主会话外无活动子代理）、无预留。恢复/唤醒/再委派统一核名额；满额排队。
备注：GUI（模拟器/开发者工具）无论名额多少都单席独占串行；重型任务（构建/全量测试）按本机单栈规则串行。

runtime_capabilities（桥接与原生视觉能力）：wechatide CLI v0.3.11（/usr/local/bin/wechatide；skills 根 /Applications/wechatwebdevtools.app/Contents/Resources/app.asar.unpacked/wechatide-skill，根 SKILL.md frontmatter version=0.3.11）；2026-11-15 04:3x CST 主理人实测 `check_wechatide_status --skill-version 0.3.11` → ok：loginExpired=false、loginUser=冲冲冲、versionRelation=equal、cliTokenRequired=false、mcpTokenRequired=true（本会话未暴露微信 MCP，走 CLI skill-call，不涉 MCP 令牌）。视觉通道=本团 fused-mp-test-visual-judge（Read 原生读图，派发时逐批核验）。浏览器=会话自带；未实测（本项目无 Web 端，预计 N/A）。未实测项：模拟器开窗/编译/自动化操作（执行期由小程序执行席实测登记）。
执行记录：无（planning）；未完成用例：无；本轮未选：无。
未决Q-ID与跨团同步：**Q-T-04 已裁定关闭（用户 2026-11-15：「记账金额输0提示范围就行」=认可 B1.3 口径，ledger-002-D 差异不记缺陷；AC F-02-AC-06 字面表述微调留①下一周期顺手改，③仅登记）**。其余：Q-T-01 已有候选解除路径（OBS-9，主理人已裁可用，project-021 续跑解锁）；Q-T-02（胶囊点击，未答复→NOT-RUN）；①既有未决（CONFIRM-01 三批/D11/D12/MA7/B14/B17）不属③阻塞。
证据待复核/采信撤销：无（smoke+批1 均 0 FAIL；采信批核待 round-2 前由主理人按 coverage 核对起点执行）。

## 轮次落行对账（也可索引到本轮report同表，主理人维护）

核对时点/范围版本：2026-11-15 05:5x，冒烟出口对账（三件套 v1.0）。本轮（smoke）选集唯一TC数N=10：project 5/expiry 1/ledger 1/todo 1/weight 1/kit 1；五态合计 PASS 10/FAIL 0/BLOCKED 0/NOT-RUN 0/N/A 0，与N一致。周期全程对账（N=66）见后续轮次追加。

| 计划项/TC或判据/探索标识 | 本轮选中/未选及依据 | 最新五态或证据来源/有效性 | results的run/attempt/行或章节、判定回传指针 | 缺口/责任人/下一步或解除条件 |
|---|---|---|---|---|
| project-012（P0 补测档） | smoke 选中（迁移链先行） | PASS（③实测） | results-mini-20261115-01.md 逐次事实表（A~F 六断言） | 无 |
| project-001 / project-002 / project-003 / project-018 | smoke 选中 | PASS（③实测；002-D 视觉判据另有运行时样式读数，视觉席送判中） | 同上逐次事实表 | 无 |
| expiry-001 / ledger-002 / todo-001 / weight-001 / kit-001 | smoke 选中 | PASS（③实测；ledger-002-D 含 OBS-5 口径差异附注） | 同上逐次事实表 | OBS-5→Q-T-04 |
| project-021（条件项） | 本轮未选（Q-T-01 未解除） | BLOCKED（预登记） | — | 解除=用户人工构造 UI 态或接受单测证据边界 |
| project-023 / project-024 / todo-005 | 本轮未选（round-2/配合轮计划） | NOT-RUN | — | 配合轮（024/todo-005 需用户切 375×812） |
| 其余 41 条（round-1 主体） | 本轮未选 | NOT-RUN（进入 round-1 分批） | 批1 派发中 | — |
| 探索 OBS-3/4（残留目录/监听计数） | 冒烟附察 | 观察登记（不改判） | results 探索性会话表 | 留需求侧/下一周期参考 |

冒烟出口：results-mini-20261115-01.md「冒烟出口判定」——适用必需项全 PASS，放行 round-1（state 已登）。
FAIL触发采信撤销/扩测：无（本轮 0 FAIL；撤销集=空）。夹具/数据/门禁解锁事件：无。限定停止边界已到：无（全周期）。
工具注意事项（执行席间传递）：T-1 console grep 过滤串不可靠→一律 `grep -n .` 全量离线判读；T-2/T-4 Node automator element.input/callMethod 偶发 No context found→日期字段走 CLI automation_evaluate 调真实处理函数（同事件形状）；T-3 勿点被遮挡元素、navigateBack 前必读栈。

## 有效修复尝试与升级计数

| e2e_bug_id / development_bug_id | fix_attempt_id / attempt_record_ref | 修复基线/diff | ③回归run/结果/原证据 | 连续失败/累计失败及来源 | architecture_escalation_ref | user_decision_ref / 当前阶段/下一步 |
|---|---|---|---|---|---|---|---|
| E2E-BUG-weight-001（docs/testing/bugs/E2E-BUG-weight-001.md）| **DEV-fix-20261115-01-R1** / docs/development/project/tests/DEV-fix-20261115-01/fix-handoff.md | 修复基线 f58189c（diff e848f53..f58189c 已核=7 代码文件与交接一致；恢复机制/重算未动） | **③回归 PASS**（regress-01 / run=20261116-01 / weight-007 A~D 4/4+回归选集 5 TC 全 PASS、24/24 断言、零新增；原证据=run 20261115-04 weight-007-A FAIL） | 0/0（R1 有效修复一次回归通过） | 未用 | D-215（②授权）；当前=**regressed**（③侧） / 整链 closed 待②关单核对；复裁派发中 |

连续2次有效修复失败升②、累计3次升用户；换编号/周期不重置已用升级层级。只有完整周期达到通过/有条件通过才done；限定任务完成保留周期实际状态。
