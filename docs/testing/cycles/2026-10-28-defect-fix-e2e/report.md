# 周期收口报告(汇编件):2026-10-28-defect-fix-e2e

> **协议与来源声明**:本周期由既有技能 `fullstack-e2e` 于 2026-10-28 在 `.e2e/` 下按其原协议执行并**自收口**(state.md `phase: report / status: done / verdict: pass`),当时**没有**产出独立的周期报告;本文件是 2026-11-02 文档迁移(批 E · fused-mp-dev-qa)把 `.e2e/` 整体迁入 `docs/testing/` 时,**从 `state.md`、`../../coverage.md`、`rounds/smoke/results-mini-20261028.md`、`rounds/round-1/results.md`、`rounds/round-2/results.md` 汇编**而成,只转述这些记录里的事实与数字,**不新增任何结论、不改判任何结果**。
>
> 本周期**无 fused-mp-test-team 裁决官**(③ `fused-mp-test-adjudicator`),因此**不存在 `docs/testing/acceptance-report.md`**,本文件也**不是**验收报告(三态门禁未由独立裁决官执行);verdict 的来源只是执行会话按 fullstack-e2e 协议的自判,登记于 state.md。此差异为有据 N/A,不伪称已有独立验收。

## ① TL;DR

- **对象**:保质期管家(expiry)核心业务链 + 2026-10-25 代码审查交接的缺陷修复验收(CR-001~016 + R-001;B-001 按既有决议「按现状验收」)。其他工具(百宝箱/瘦了么/待办/记账)仅由 L2 冒烟 C9/C16~C18 代表页面可达与各自一条核心闭环,**不构成这些模块的深度测试资产**。
- **范围**:全周期(冒烟 → 第一轮 → 第二轮回归+探索 → 收口),depth=core,小程序端 DevTools 自动化(模拟器),mixed 模式(业务逻辑真实;识别服务/时钟/剪贴板等 Mock,边界见下)。
- **结果(执行会话自判,非独立裁决)**:verdict **pass**。用例 34/34 通过 = 冒烟 18 + 第一轮 13 + 第二轮探索 3;需求覆盖 10/10,范围内验收 10/10;**产品缺陷 0**;测试脚本缺陷 11 项(全部在 round-1 过程中修复,未改业务代码)。
- **关键限制**:真机能力(录音/相册/订阅消息/隐私弹窗)、真实付费 AI 链路、进程级冷启动全部**未验**,留 L3 人工清单;冒烟原始 stdout **未归档**(见 ⑤ 证据缺口)。

## ② 结论卡片(照录 state.md)

| 字段 | 值(来源 `state.md`) |
|---|---|
| cycle | 2026-10-28-defect-fix-e2e |
| phase / status / verdict | report / done / **pass** |
| verdict 来源 | fullstack-e2e 执行会话自收口(无独立裁决官、无 acceptance-report) |
| round / last_completed | 2 / round-2 回归 13/13(1 例 automator 超时抖动重试通过)+ 探索 EX-01/02/03 全过;全周期 34/34,产品缺陷 0 |
| open_bugs / pendingTask / owned_resources | [] / [] / []（自动化会话已收口） |
| db_write_consent / consent_scope | granted / 全部写操作限于临时自动化工程模拟器 wx storage,不触碰真实用户数据、正式 AppID、付费 AI 服务 |
| repair_scope | 仅测试(不改业务代码) |
| updated | 2026-10-28 23:05 +08:00 |

**门槛事实表**(按③验收报告的门槛列法整理,但**未经裁决官核验**,仅为记录汇总):

| 门槛 | 事实/计数(来源) | 证据或缺口 |
|---|---|---|
| 需求基线覆盖 | 设计覆盖 10/10 REQ(coverage.md 统计行) | `../../coverage.md` 逐 REQ→TC 映射 |
| 全部用例通过 | 34/34:冒烟 18/18、round-1 13/13、round-2 回归 13/13 + 探索 3/3(各 results 文件) | 冒烟仅 md 汇总(原始日志缺失);round-1/2 有 logs/ + 部分截图 |
| 无未关闭 P0/P1 缺陷 | 产品缺陷 0(state.md open_bugs=[]、coverage.md) | 11 项失败全部定性为测试脚本缺陷,过程见 round-1/results.md「尝试历史」 |
| 计划每项有去向 | 冒烟/第一轮/第二轮全部执行;无 N/A、无本轮未选 | test-plan.md 阶段安排 vs 三份 results |
| Mock 替代与 L3 项逐项披露 | 已披露(coverage.md「设计缺口」列、state.md mode) | 见 ④ |
| 独立三态裁决 | **未执行**(本周期无③裁决官) | 有据 N/A,见文首声明 |

## ③ 分阶段汇总

### 冒烟(2026-10-28 20:45–20:58 +08:00)

- 命令 `node tools/l2-smoke.js`(项目自有 L2 冒烟 18 项);构建 HEAD d786c72 + 未提交缺陷修复工作区改动。
- **18/18 pass**。S:C1「全部注册页打开渲染」35 页可达——test-plan.md:32 执行前预测 C1 会因 kit 页 loading 契约缺口失败,实跑时该缺口已由并行会话在 HEAD 修复,预测**被实跑推翻**(test-plan 已加标注,预测行保留)。
- 记录:`rounds/smoke/results-mini-20261028.md`。

### 第一轮(TC-001~TC-013,脚本 `fixtures/run-round1.js`)

- **13/13 pass**,未发现产品缺陷。历次失败全部为测试脚本缺陷(11 项,如 restoreWxMethod 破坏懒注入桥、automator 序列化剥嵌套函数、mock extract 双重序列化等),均在轮内修正后重跑通过。
- 现存原始日志三份:`rounds/round-1/logs/attempt3-full-8of13.log`(全量 8/13)→ `attempt4-focus5-2of5.log`(定向 5 例 2/5)→ `attempt5-focus3-3of3.log`(定向 3 例 3/3);更早的 #1/#2 与调试轮未留 log。
- 每例「尝试」数以 logs + results.json 为准:TC-001=2、TC-003=3、TC-004=3、TC-009=2、TC-010=3,其余 1(迁移时已按此修正 results.md 原多计的 3 处,原值留档于该文件末节)。
- 截图仅 TC-001/006/007/010 四例各 1 张(脚本 H.shot「尽力而为」),在 `screenshots/round-1/`。

### 第二轮(回归 `fixtures/run-round1.js` 冻结版重跑 + 探索 `fixtures/run-round2.js`)

- 回归 **13/13 pass**:TC-002~013 一次通过;TC-001 首跑失败于 automator 瞬时响应超时(负载抖动,非产品问题),纳入可重试集合后单独重跑通过(`logs/regress-12of13.log` → `regress-tc001-retry-1of1.log`)。
- 探索 **EX-01/02/03 pass**(各 1/3/3 次尝试,`logs/explore-1of3.log` → `explore-retry-0of2.log` → `explore-retry2-2of2.log`;两次失败均为测试侧期望错误):首启空态全可用;损坏主键冷启动→副本留证+空库重建+可写;导出 payload 为合法 JSON 且 **AI 密钥不进导出**(DoD 98)。
- 截图 4 张在 `screenshots/round-2/`(EX-01 两张、EX-02/EX-03 各一张)。
- 注意:round-2 五份 log 首行横幅均打「E2E round-1」,系当时 run-round2.js 复制 run-round1 横幅所致,日志原样保留;脚本标签已在迁移时更正。

## ④ Mock 边界、未覆盖与 Non-goals(照录 state.md mode / coverage.md 设计缺口列 / test-plan.md 明确排除)

- **Mock 边界**:识别服务(wx.request OCR/抽取两跳、chooseMedia/compressImage;业务链路压缩/读取/抽取/回填/浮层全真实);免打扰时钟(`Date.prototype.getHours` 运行时夹具,用后恢复);toast/modal 捕获;TC-008/009 的 removeStorage/setStorage 失败注入;EX-03 的 requirePrivacyAuthorize/setClipboardData 捕获。
- **未覆盖 → L3 人工清单(`docs/testing/L3真机验收清单.md`,用户执行,agent 不得代填)**:麦克风录音与真机监听语义(R-001 真机部分)、相册/隐私弹窗、订阅消息、真实 MiniMax 付费调用、进程级冷启动、真机时钟、年界补位格 GUI 不可达部分(由 L1 cr016 覆盖)。
- **明确排除**:瘦了么/记账/待办/百宝箱的深度功能矩阵(本轮改动未触及)。
- **Non-goals**:白盒/单测/构建门禁(项目四闸另有 tools/ 守卫)、业务代码修复(repair_scope=仅测试)、发布提审。
- **未决(非本周期新增)**:B-001「先别提醒→到期自动归档」产品意图——沿用 2026-10-25 既有决议按现状验收,**产品决策仍开放、未经用户本轮确认**(requirements.md Q-001)。

## ⑤ 证据索引与证据缺口

| 证据 | 路径(相对本周期目录) | 状态 |
|---|---|---|
| 周期状态 | `state.md` | 终态;2026-11-02 末尾追加迁移登记块 |
| 需求基线 REQ-001~010 + 决议 Q-001~003 | `inputs/requirements.md` | 原文 |
| 代码审查交接(CR-001~016/R-001/B-001;审查提交 278a2c1) | `inputs/code-review/2026-10-25-full-review-handoff.md` + `…-evidence/`(两探针 + minicheck.log + l2.log) | 只读收档;两探针为一次性缺陷证明,`__dirname` 定位随迁移失效(头注已标) |
| 计划/用例/覆盖 | `../../test-plan.md`、`../../test-cases.md`、`../../coverage.md` | 当前稿(测试根三件套) |
| 冒烟记录 | `rounds/smoke/results-mini-20261028.md` | md 汇总;**原始 stdout `/tmp/cch-e2e-smoke.log` 已不存在(2026-11-02 `ls` 实测),未归档** |
| round-1 记录/机器可读/日志 | `rounds/round-1/{results.md,results.json,logs/×3}` | 原文(results.md 迁移时修正 REQ 列 7 行、尝试数 3 处、证据列路径,原值留档) |
| round-2 记录/机器可读/日志 | `rounds/round-2/{results.md,results.json,logs/×5}` | 原文;results.json 的 EX-02/EX-03 attempts=2 比 logs(3 次)少计 1,未改任一方,以 logs 为准(已注记) |
| 截图 | `screenshots/round-1/`(4 PNG)、`screenshots/round-2/`(4 PNG),共 884K | 原样 |
| 执行器 | `fixtures/run-round1.js`、`fixtures/run-round2.js` | 迁移时重算 ROOT/OUT_DIR/SHOT_DIR、更正 run-round2 头注与横幅标签;用例代码未动;复跑会覆盖 results.json |

**证据缺口(如实,不补造)**:① 冒烟原始日志缺失(见上);② state.md:6「2026-10-28 代码审查复审通过,见同日审查会话报告」——仓库内无该独立报告文件,复审结论仅此一句转述(盘点 testing.md §三-7);③ 截图仅 8 张、覆盖 7 例(TC-001/006/007/010 + EX-01/02/03)/34,其余以 stdout 日志为证据;④ round-1 更早的 #1/#2 与调试轮无 log。

## ⑥ 基线

- **源码**:HEAD `d786c72` + 未提交缺陷修复工作区改动(21 文件修改 + 17 新测试;state.md build_version)。按②/③规范「有脏工作区须含改动摘要」:当时只记了文件数,无逐文件摘要——**原记录如此,不补造**。
- **需求**:`docs/PRD.md` v1.0 4428 行版(=HEAD d786c72 口径;该文件 2026-11 已迁为 `docs/requirements/expiry/prd.md`,当前工作区行数不同)+ CR 交接文档(审查提交 278a2c1)。
- **测试资产**:`.e2e/` 2026-10-28 版(今 `docs/testing/cycles/2026-10-28-defect-fix-e2e/` 与根三件套);无独立版本号。
- **环境**:本机 macOS 微信开发者工具 CLI(cli auto + miniprogram-automator,端口 19119),固定临时工程 `$TMPDIR/cc-helper-l2-project`,测试号 AppID(自动挑选);无后端/无数据库(PRD §14 纯本地存储)。

## ⑦ 资源收尾(照录 state.md owned_resources / round-2 results.md「资源与恢复」)

- 两个执行器收尾均 `closeProject` + 删除临时工程目录;端口 19119 无监听;微信开发者工具本体为用户既有进程未动;未新增常驻服务。
- Mock(chooseMedia/compressImage/request/showToast/showModal/removeStorage/removeStorageSync/setStorage/requirePrivacyAuthorize/setClipboardData/时钟)按用例恢复或随模拟器会话销毁。
- 脱敏:全部为合成数据与假密钥(`sk-e2e-mock-0001`、`sk-e2e-ex03-not-exported`),无真实凭据进入记录。

## ⑧ 与 fused-mp-test-team(③)规范的差异登记(迁移时有据 N/A,不重编号、不补造)

| 项 | 本周期实际 | ③规范 | 处置 |
|---|---|---|---|
| 用例/缺陷编号 | `TC-001~013`、`EX-01~03`、`S:C1~C18`;无缺陷故无编号 | `E2E-TC-{模块}-{序号}` / `E2E-BUG-…` | 不重编号(handoff-contract:旧编号保留);本文件即「原路径+旧编号→新记录」映射 |
| 周期 ID | `2026-10-28-defect-fix-e2e` | `TEST-{业务对象}-{日期}-{序号}` | 沿用原 cycle-id |
| 周期报告 / 验收报告 | 无 → 本汇编件 / 无(无裁决官) | `cycles/{id}/report.md` / `acceptance-report.md` | 本文件补 report.md;acceptance-report 有据 N/A |
| results 文件名 | `rounds/smoke/results.md` → 迁移改名 `results-mini-20261028.md`;round-1/2 保留 `results.md` | `results-mini-{run-id}.md` | 冒烟按③命名(run-id=执行日);round-1/2 文件名原样(内容已含 run 信息) |
| state 格式 | 字段式纯文本(fullstack-e2e 协议) | yaml 块 + 活动任务/修复计数表 | 原样保留,末尾追加迁移登记块 |
| 关联 DEV 周期 | 无(非 fused-mp-dev-team 交付;修复来自 2026-10-25 CR 交接) | development_cycle | `docs/requirements/WORKING-CONTEXT.md` 已登记「无关联 DEV 周期」 |

## ⑨ 迁移登记

- 原目录 `.e2e/`(untracked,34 文件 = 26 文本/脚本 + 8 PNG)于 2026-11-02 整体 `mv` 进 `docs/testing/`;逐文件映射见 `state.md` 末尾 `path_map`;mv 前完整备份在 `.zcode/doc-migration/backup-2026-11-01/e2e-pre-migration/`(diff -rq 一致)。
- 周期外资产 `probe-wxss-var.js`(2026-10-29 WXSS `var()` 一次性探针,结论 EXPANDED)归 `docs/testing/history/`,不入本周期。
- 本报告汇编人:fused-mp-dev-qa(文档迁移批 E);汇编日期 2026-11-02 +08:00。
