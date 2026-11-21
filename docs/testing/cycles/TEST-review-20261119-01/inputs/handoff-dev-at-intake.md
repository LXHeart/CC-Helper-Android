# 审查优化开发交接 · DEV-review-20261117-01

2026-11-19 15:47（Asia/Shanghai）恢复续接：R4 QA 已停写并交还 GUI/CLI；完整 QA 报告及 11 项哈希清单已落盘。N=10（09:23 用户更新），宿主容量4，本批采用串行角色交接；原 testing 审查员正在定向核 AD016 / TC-review-006。主理人只读核实 wechatide 0.3.11、Codex 登录未过期且版本相等；但隔离副本不在 project_list，runtime 查询找不到既有 runtime。CUA 绑定因 ScreenCaptureKit 流捕捉失败；System Events 显示哔哩哔哩前台，Electron 单窗口 `cc-helper` 非前台，无法确认它是否为 R4 隔离窗口。未操作模拟器/存储，不重开窗口。AD016 尚未关闭：真实识别缺授权 AI key 为 BLOCKED，清理后旧撤销触发为 NOT-RUN，须由 testing 判断报告及其余证据能否支持整体维度结论；随后由评审官定向裁定。AD017 仍缺经校准的控件焦点证据。

2026-11-19 14:46（Asia/Shanghai）AD016 栈外草稿清理后重入已通过：QA 从真实“查看待办”进入列表 pageId 36，点击新增后新建页 pageId 37 运行态读到标题为空、hasDraft=false，列表仍在栈。截图和冻结日志/摘要待核。QA 准备再走真实取消控件的空表单离页正控后，恢复 0600 六键初始快照并逐键核验；当前无弹窗/在途写。

2026-11-19 14:53（Asia/Shanghai）AD016 R4 原快照恢复检查点：QA 报告以真实取消离开 todo 新增页、回到列表 pageId 38 和 overview pageId 27；无未决弹窗，armed/pending/maintenance=false。按 0600 初始快照恢复后六槽 exact 均为 true，存在位 [true,true,false,false,false,false]；已保存值摘要，不记录原值。模拟器冷刷新后的逐键新读及 probe 清理仍待验证，之后由原 testing 维度独立核 TC-review-006。

2026-11-19 14:57（Asia/Shanghai）AD016 R4 冷刷新后新 runtime pageId 42 仍在 overview；QA 报告六键逐项 exact=true、原存在位恢复、stack 仅 overview，writable=true，loadError/pending/maintenance=false，r3Probe/r4Probe/pendingTodoFill=false，todoRows 为空，无 modal/removals/notices/armed hook。冷刷新首次 rc=1、重试 rc=0，错误原件及重试安全性待核。原冻结段、只读续接段、新增段及活动日志的独立 hash 和 QA 完整报告仍待收口；AI key 不存在，真实识别保留 BLOCKED。\n\n2026-11-19 14:29（Asia/Shanghai）QA 最新检查点：成功分支后的运行态已保存，IDE 场景值面板曾被误开后已关闭，业务数据无变化；当前 overview pageId 27，todo 已清，pending/modal=false。下一步从真实“查看待办”入口进入列表并新建待办，核栈外草稿新实例 `hasDraft=false`。0600 六键恢复尚未开始；QA 保持 GUI/CLI 独占。

2026-11-19 14:19（Asia/Shanghai）用户已确认桌面解锁、同一隔离窗口置前。QA 检查点报告取消、受控失败、成功三分支已实点；成功后 todo 键被移除，其他五键及三张未保存表单仍保留，hook/modal/pending 已关闭。完整 TC-review-006 报告和独立 testing 复核未完成，AD016 仍证据受阻。QA 在 settings pageId 35，正在准备从真实待办入口核栈外草稿不复活，随后恢复 0600 原快照、逐键新读并清理 probe/hook。真实识别因隔离环境无 AI key 仍 BLOCKED；AD017 焦点证据仍 BLOCKED。QA 持续独占 GUI/CLI。

2026-11-19 13:48（Asia/Shanghai）R4 续接只读核对：原隔离 IDE 窗口 8501 / settings pageId 35 的确认框仍未决。QA 13:37:46 通过官方 CLI 新读确认三张未保存表单实例与前值 exact、六键仍等于测试 fixture、待办计数 1、modal callback=null、删除调用 0、失败注入未启用、probe r4Probe=true；13:38:48 保存了确认框模拟器截图。现无可靠系统控件输入途径，CLI selector 不能操作此原生框，故未触发取消/确认，也未刷新或恢复测试键。冻结 61 行原件保持 SHA-256 0cc8e2b3d4e13997f8b8d339e38cd65c1700823bc4d5b568183ff1bddf768349；两行只读续接日志 SHA-256 5374aba3c7a5d7b727af26c0db9800b9d479f07bc0cb1af08c5ac38bbd70ef56；活动日志 63 行 SHA-256 6d7ae8d2ed45746e1f689579db06148e6c3a1d8f8677ae7cc61668b8fcd9b443。原证据清单对冻结件及所列产物 8/8 通过，不代表活动日志已冻结。AD016 仍证据受阻，AD017 仍待原入口后控件级焦点读数，整周期 PARTIAL。解除 R4 阻塞需用户解锁桌面并将原隔离窗口置前；窗口操作权仍由 QA 独占，接续先核当前确认框再按原顺序实点。

2026-11-19 13:32（Asia/Shanghai）R4 部分补证已采信为运行原件：撤销后新读、todo 栈外草稿重新进入、三张未保存表单同栈均有记录。清待办弹窗已打开并截图，但当前登录桌面锁定，系统按钮无法可靠操作；QA 停在原弹窗，未做取消/失败/成功分支，也未执行识别回填/迟到回调及六键恢复/清探针。AI key 不存在，真实识别保持 NOT-RUN/BLOCKED。AD016 维持证据受阻，等待桌面恢复后从同一弹窗续验；完整 TC-review-006 还需 QA 冻结报告及原 testing 维度 PASS。评审官已裁 AD009 仅在 SDK 3.18.0 官方移动路径范围闭环，无移动能力版本不外推。送审基线 530 项无漂移，`git diff --check` 通过。

2026-11-19 12:41（Asia/Shanghai）续接 R4：QA 确认先前 `agent_behind` 是因传入 `v0.3.11`，按官方根 `SKILL.md` frontmatter 原值 `0.3.11` 复查为 `equal`、`loginExpired=false`；官方 skillPath 与 Codex 导入副本整目录一致，安装诊断 compatible=true（开发者工具 2.02.2609250）。隔离副本页面控件只读预定位完成，离线 A2 页面回归 17/17 PASS；原生 R4 四项尚未执行，仍由 QA 独占窗口补齐 TC-review-006。AD016-R3 限定子项 PASS 不扩大为整体通过，AD016 仍 BLOCKED，AD017 控件焦点继续 BLOCKED。

2026-11-19 12:02（Asia/Shanghai）主理人复查当前生产代码和回归后未发现 CR3 后仍成立的源码反例；本会话 npm test 为 1002/1002，530 项送审清单无漂移。评审官已完成 AD016-R3 子项裁定：限定的未保存 `ledger/add` 草稿三分支 testing PASS；完整 AD016 仍为证据受阻，现由 QA 补齐 TC-review-006 的并存草稿、栈外草稿、识别回填和撤销正控。AD017 控件焦点继续 BLOCKED。此项代码排查不替代真机/后台平台验证。

本周期按 D-220 处理 CR001–015 和 DQ001。原始问题及预期见[全项目审查](../../../.e2e/reviews/2026-11-17-full-project-review.md)。开发目标、授权、运行身份和跨会话恢复指针见[当前共识 C-019](../../requirements/WORKING-CONTEXT.md)与[沟通记录](../../requirements/history/conversations/2026-11-17-review-optimization.md)。

当前工作区包含三批修复。最近一批修正清空失败后的模块权限、待办持久提交前的计数，以及关闭统计与清空交错时的授权判断。独立 QA 在受控存储和真实页面逻辑上复验三项通过，新增 10 个回归用例。体重表单的单位选中标识和 12 个自绘按键已在隔离模拟器验证，并从持久存储读回 135.4 斤为 67700 克。[CR3 开发回执](tests/DEV-review-20261117-01/cr3-mini-receipt.md) · [独立定向回归](tests/DEV-review-20261117-01/cr3-qa-offline.md) · [体重表单实操](tests/DEV-review-20261117-01/cr2-qa-record.md)

## 本周期工程结果

2026-11-18 22:45–22:46（Asia/Shanghai），六项工程检查均通过。1002 项单测全部运行并通过，自检 272 项、小程序守卫 188 项、DoD 对账 122 条、变异锚点预检 661 项、专项检查 28 项。工程输入 443 个文件，运行前后逐项一致。全量变异未运行。[运行时间、命令及原始输出](tests/DEV-review-20261117-01/cr3-gates-record.md) · [复核清单，530 文件](tests/DEV-review-20261117-01/cr3-recheck-baseline.json)

## 模拟器操作与剩余验证

独立 QA 在隔离微信开发者工具中实点系统按钮，保存了回调、原页面对象和存储新读的结果。版本为基础库 3.18.0。完成后，六个隔离键的原值和存在状态均已恢复，临时探针已清除。[原生报告与截图](tests/DEV-review-20261117-01/cr3-qa-native.md)

| 修改单 | 已验证的用户操作 | 验证边界 |
|---|---|---|
| AD016 账目删除、只清待办、全部清空 | 原生系统确认、已存详情和全清分支证据见下文旧记录。R3 新增页补验从总览实进 `ledger/add`，输入未保存 123.45 后经设置待办组，实际完成取消、一次受控删除失败及再次确认成功；每支均回同一页对象并保留金额，只有成功支删除待办。六键按快照恢复并逐项新读一致。Testing 对 AD016-R3 子项的方法及断言判 PASS，见 [增量复核](reviews/DEV-review-20261117-01/recheck-3-testing.md)。 | R3 仅覆盖未保存记账新增草稿的运行子项；评审官正对照原关闭条件裁定 AD016 整体。旧窗口 6526 的草稿状态未知；非空 AI key、并存 weight/expiry 草稿、其他 AD016 断言未在 R3 重测。Testing 指出完整 TC-review-006 尚缺并存 weight/expiry 草稿、todo 栈外草稿、识别回填及撤销正控的适用证据，须由评审官逐项核查既有原件。故障注入限隔离副本存储边界，不外推真机或同 AppID 的其他 IDE 窗口。执行与检查点见 [R3 执行记录](tests/DEV-review-20261117-01/cr3-qa-ledger-draft-r3-execution.md)、[原件检查点](tests/DEV-review-20261117-01/cr3-qa-ledger-draft-r3.md)。 |
| AD017 从总览记体重 | 135 斤切公斤后取消仍为 135 斤，取消系统日期也保留原值。第一次返回关闭单位层，第二次返回原总览，滚动前后均为 28.5 px，业务写入零次。 | **发起按钮的实际焦点待证。** 两次系统观测都只给出 AXWebArea。在可读取小程序控件的设备或读屏环境，QA 只需复验此项并交测试有效性审查员。 |
| AD019 相册权限引导 | 九格保存显示 2 项成功、1 项失败、6 项未试。实点“去设置”只调用一次设置入口，逐格结果仍在。 | 核至 `openSetting` 调用边界。真实相册权限及文件落地仍待设备验证。 |

AD017 的补验只需一次可识别控件的读屏或焦点观测。在同版本隔离总览将焦点定位到“记体重”，用该入口打开表单并在未保存时返回。返回后先读取当前控件名称，再作任何点击或滑动。记录平台、版本和当时的焦点读数或播报。若读到其他明确控件，按实际复核失败处理。对应需求和两次原始读数见 [总览 A17](../../requirements/project/requirements/F-01-原型优化-暖纸调性与今日总览.md) 与 [模拟器焦点记录](tests/DEV-review-20261117-01/cr3-qa-focus-after-mouse.log)。

## 原审查问题与业务证据

| 用户可观察结果 | 原审查 | 业务证据 |
|---|---|---|
| 读取异常时保护原数据，删除失败后不会随下一笔写入误删。损坏数据先保全，分类重名与重试走实际存储。 | CR001/002/005/009/010 | [读取与保存](tests/DEV-review-20261117-01/qa-a1-record.md) · [账目删除与受限主库回滚](tests/DEV-review-20261117-01/cr3-qa-offline.md) · 上表 AD016 |
| 跨页待办操作保留两次修改。完成、撤销和取消完成均在提交成功后更新分组和计数，五秒撤销从成功时起算。 | CR004 | [失败后撤销重试](tests/DEV-review-20261117-01/qa-a1-02-record.md) · [挂起写入与计数](tests/DEV-review-20261117-01/cr3-qa-native.md) |
| 全部清空失败可恢复原键，只清待办保留其他模块草稿。 | DQ001/CR006 | [全清恢复](tests/DEV-review-20261117-01/qa-a2-record.md) · [模拟器冷启动](tests/DEV-review-20261117-01/cr1-qa-native.md) · 上表 AD016 |
| 体重回填保留用户已选单位和编辑意图，取消回原总览。损坏集合有错误卡，可重试。 | CR003/007/008 | [回填与保存](tests/DEV-review-20261117-01/qa-a3-02-record.md) · [表单单位与数字键](tests/DEV-review-20261117-01/cr2-qa-record.md) · 上表 AD017 |
| 压缩保存实测的那一份文件。拼图和九格按选定顺序与间距输出，部分失败逐格显示。 | CR011–015 | [压缩成品](tests/DEV-review-20261117-01/qa-b1-record.md) · [九格同源图修前 0/9、修后 9/9 逐像素一致](tests/DEV-review-20261117-01/qa-b-02-record.md) · 上表 AD019 |

## 版本与验证沿革

以下数字及待办保留其发生时点。当前版本以文首的 1002 个单测、530 文件清单和系统操作结果为准。

- Git main，HEAD `9000bd6402f5e5ab037e79ccf58f4644b5e257bd`。所有本轮代码保留未提交；初始需求/③测试工作区编辑与3个staged重命名保持，未commit/push/reset/stash。
- architecture v2.1、data-model v2.0、任务T-review-001 v1.0；本地契约在architecture §3.9，独立HTTP契约N/A。任务书初始NOT-RUN属设计时状态，执行以本表与原报告为准。
- 修复前生产36文件[mini-ux-source-baseline.json](tests/DEV-review-20261117-01/mini-ux-source-baseline.json)：`0abc14af62bdfb494562d37f642a04a7b6c86cde2c0e911e72940b25c85936b8`。PROJECT-UX-01四文件增量（两WXML、局部WXSS与两条i18n）作者限定原生自查已过，171证据d554d0f1；另有独立QA模拟器回归通过。
- B-02送验完整436输入[mini-b-02-output-baseline.json](tests/DEV-review-20261117-01/mini-b-02-output-baseline.json)：`4efae6b49d5e98932944ddffb0965db71d81c8538be6cc5ef772b6bf637fbc30`。B-02的QA迁移后为 `bb5eaf8d…`；S9b工程脚本迁移为 `090927df…`，159证据 `2504ce64…`。各属该次运行身份；首次送独立审查时的工程执行输入为 `3ad61170…`。
- B-02回执[mini-b-02-receipt.md](tests/DEV-review-20261117-01/mini-b-02-receipt.md)：仅kit-img.js省略可选源crop，保留dest尺寸；240作者证据`83f20bf2…`已核。作者正式166项155PASS/11FAIL，旧source=physical入参断言由QA独立有据迁移，保留11原红及全部几何/状态约束；新增两坐标模型均能抓旧错，最终168/168。qa-b-02-record/migration/visual与421证据1848c9c5已冻结。
- QA-impact已独立归因旧全量16红：15项缺storage.load资格、1项导出正例非法；6测试有据修正后54/54，两个相邻负例加强IO命中/新读/重试，报告qa-impact-record.md，其后测试有效性席在首轮核过测试迁移依据。原907/891PASS+16FAIL仍保留历史身份，当时工程首轮全量959/959通过。
- 计数：A1有效失败1后A1-02通过；A3有效失败1后A3-02通过；A2失败0。B-01有效失败1（BUG016实物），B-02独立QA通过，当时 BUG016 待审 C/裁决。首审前 integration 0、已结束 CR 0。此后 CR3 已采用正式架构收敛方案，按文首最终记录续接。方法错误/环境/429不计产品失败。

## 独立审查前的工程记录

PROJECT-GATES-01已完整执行；原始结果、方法错误、基线和逐项归因见[工程首轮报告](tests/DEV-review-20261117-01/qa-project-record.md)及[classification](tests/DEV-review-20261117-01/qa-project-classification.md)。42证据聚合7be9693236c96a1805ac10dd0aea4c3a8767177ba4a9ab3178252c29cf3fca58已核验。

| 工程门槛 | 首轮实际状态 | 当轮原件（`qa-project-gates-02/`，均 exit 0） |
|---|---|---|
| npm test | PASS：959/959 | `01-npm.log`：959/959，无跳过 |
| node tools/selfcheck.js | FAIL：272检查/3红，数字与DoD103依赖 | `02-self.log`：272/272 |
| node tools/dod_coverage_check.js | PASS：无阻塞 | `03-dod.log`：122条DoD对账无阻塞；人工或真机项仍单列 |
| node tools/minicheck.js | FAIL：188检查/31红，涉及读取前置、静态识别、数字与UX | `04-mini.log`：188/188 |
| node tools/mutation-precheck.js | FAIL：有效run2共661锚/13失配 | `05-pre.log`：661/661可定位，非变异杀死率 |
| node tools/verify-optimize.js | PASS：28/28 | `06-opt.log`：28/28，VM专项非原生浏览器 |

新增生产BUG017（结果图无名称）与BUG018（collage两组导出禁用缺局部提示）由mini在PROJECT-UX-01同批修复。QA已独立执行：新图名称、角色及实际路径相符；九格与长图忙时锁定、局部提示、7个44×44按钮和成功/普通失败后恢复可调均通过。overview原报警为解析器误报，未改UI。两项不视作BUG016第二次同因失败。

首轮976输入只有root活动history严格追加，执行436/生产35不变。原始manifest0cd0bebe及结束ece79110分别保留，影响核查未发现该history内容作为门禁判据读取点；不为活动记录追加重复业务测试。

本周期按数据破坏/并发/密钥高风险走三审，不因文件少省略。已有逆向控制不是全量变异，未启动数小时全量变异。

## 环境、边界与恢复责任

mini拥有生产源码/共享helper/i18n；QA拥有tests/断言/适用工具、测试环境和恢复；架构拥有契约/model/任务书；主理人拥有恢复入口/决定/交接/Git。各席停写并交接GUI后才能换席，包含主理人。无新增依赖、业务后端或部署。

B-02独立QA已恢复5wx原引用、删除6自有源/probe，结束于overview单页、loadError=false、无在途任务；最后QA版本核对equal/loginExpired=false。CLI0.3.11/Codex、SDK3.18.0，实际IDE工程为miniprogram。项目工程首轮未使用GUI或启停服务，进程均退出。PROJECT-UX-01已恢复两wx/删除自有源与probe、回overview并释放GUI，最新版本equal/loginExpired=false；下一操作前须重新核状态；15份http://tmp产物由平台回收，不能绕过unlink限制或声称物理删除。

- 账目/清空系统按钮和两次系统返回已有实操。原生焦点、物理设备 I/O、真机权限/相册及完整布局的范围见文首表和原维度复核。
- B-02作者4000×3000成功仅为记录SDK的模拟器结果，不证明真机内存/时序；相册替身只证明边界路径与统计，不证明实际相册落地。
- D-221新增完整撤销日志保存敏感原文仅用于恢复；未解决日志存在时禁降级旧代码。准备容量不足零删除，恢复后才能新写；无schema升级。
- C-018 的保质期空态按钮遮字、详情环心副标题仍在既有需求队列。S-1 是工具箱复制结果的隐私备案选项。按 D-217，平台席建议有权人员先核对微信后台声明，沿用全局授权并备案。另一选项是给工具箱复制增加显式授权。决定前保留现行配置，后续可单独调整。待办导出的前置授权已有本周期安全复核。[S-1 官方口径查证](../../requirements/kit/history/2026-11-16-s1-clipboard-privacy-research.md)
- 开发交接后的独立验收由用户发起 `fused-mp-test-team`，使用既有 [docs/testing/cycles](../../testing/cycles/) 目录。本周期尚未发起独立验收。设备及后台实测由有权操作的人员按 [L3 真机验收清单](../../testing/L3真机验收清单.md) 记录。

WF3独立发现：[正确性](reviews/DEV-review-20261117-01/round-1-correct.md)已报告9条阻塞，涉及清空与恢复、模块错误态、待办撤销及图片处理。[安全](reviews/DEV-review-20261117-01/round-1-security.md)报告3条阻塞及2条建议，其中1条与正确性报告重合。[测试有效性](reviews/DEV-review-20261117-01/round-1-testing.md)列6项验证缺口。[首轮修改单](reviews/DEV-review-20261117-01/worklist-round-1.md)将20条发现合并为19项，采纳10项源码阻塞、6项验证阻塞，另1项非阻塞、1项契约争议、1项待核实。工程检查只代表审查输入版本。

首次送独立审查前执行：2026-11-18 18:54–18:56 +08:00，436个输入前后核验一致（`3ad61170…`）。[命令、逐项原始输出与适用边界](tests/DEV-review-20261117-01/qa-project-gates-02-record.md)：单测959/959、自检272/272、DoD对账122条无阻塞、小程序守卫188/188、锚预检661/661、专项28/28。三审共用[525文件清单](tests/DEV-review-20261117-01/review-input-baseline.json) `9fc23002…`；未运行全量661变异。


## 已消费的检查脚本修正

| 分段 | 当前专业结论 | 证据与限制 |
|---|---|---|
| F18 读取前置与异步计数 | 原18项PASS，113原assert调用点保留，170非目标检查体不变；未就绪/读失败拒写控制通过 | qa-gate-migration-f-record.md，37证据a6c2bff3；空值拒绝误计已修、原红保留，非整闸通过 |
| S9a 五项静态识别 | 原5FAIL→5PASS，22控制（3正/18负/1组相邻4项），183非目标体不变 | qa-gate-migration-s-record.md，90证据89cc047e；有限语法识别边界待testing核 |
| S9b 五项行为守卫 | 原5FAIL→5PASS，28有效负控；合并F18/S9a/S9b影响28项PASS，183非目标体不变 | qa-gate-migration-sb-record.md及evidence-index，159证据2504ce64；最终19run1+6run2+3run3，原方法错误/存活保留，排除160非整闸通过 |

S9b只改tools/minicheck.js；非法阈值夹具、栈外草稿遗漏及三项过早失败的控制均已按专业记录修正，原件保留。当前436执行清单090927df及生产36、HEAD/index已核，原QA完成并释放；无在途门禁、GUI或未知副作用。此前429与恢复过程见活动记录，不构成当前服务阻塞。

数字同步已完成：[执行记录](tests/DEV-review-20261117-01/qa-gate-migration-n-record.md)。只更新两份文档12处数字，后检零漂移；minicheck 188/188、自检272/272、单测959/959、kit 4162均通过。975文件输出和66份证据于2026-11-18再次逐文件核验一致。

[13锚验证](tests/DEV-review-20261117-01/qa-anchors-record.md)：迁移12锚，M338随数字同步恢复；15组基线通过，19次目标断言失败覆盖13种定向变体，另有旧M174假绿对照；661/661可定位。生产不变，未跑全量变异。
