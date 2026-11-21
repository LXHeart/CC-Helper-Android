# DEV-review-20261117-01 验证执行 QA-impact-01

日期/执行人：2026-11-17，Asia/Shanghai；QA「测得全」`/root/qa_review_intake`。阶段：第一自然段，全量诊断 16 红归因及测试方法修正。派发依据：[dispatch-qa-b1-and-impact.md](dispatch-qa-b1-and-impact.md) 第一段及主理人本轮实际派发；后续已授权补两个相邻负例的故障命中、新读和重试。此记录只裁定本段方法与定向结果，不关闭 B1/B2 或本周期总门禁。

项目根 `/Users/LXH/claude/CC Helper`；规范包根 `/Users/LXH/.codex/skills/fused-mp-dev-team`。沿已读 testing/documents/runtime 及测试记录模板。N=2 含主会话，无后代派发。

## 基线、范围与环境

- 输入：主理人原 `npm test`，907 项 / 891 PASS / 16 FAIL、exit 1，原日志与失败段保持不变。输入434文件见 `root-b1-partial-0948-input-baseline.json`，与 `mini-b1-source-tests-baseline.json` 同摘要 `de0c26aa0c9cee89f1c944b5eacc82dce8f36176b660ead68f6a4c0ecbc07fa4`。
- 生产基线：`mini-b1-source-baseline.json` 的32文件，摘要 `8601da7c699890cf9a0e63a95bfd9109abe64ab86f303222b4aca7f74c85fcc0`；本段输入/结束核验均一致。434清单结束差异只有下列6测试；未修改生产、共享 `_page-helpers.js`、依赖或配置。
- 测试基线：原6文件及 helper 在 `qa-impact-before/`；最终6文件在 `qa-impact-after/`，逐文件摘要见 `qa-impact-test-baseline.json`。完整434输出基线 `qa-impact-output-baseline.json`，实际前后差异 `qa-impact-output-verify.json`。`qa-impact-test.diff` 使用入段快照作对比，涵盖未跟踪的正式测试文件。
- 预期：`architecture.md` v2.1，§3.1/3.2/3.6，IF-project-05 v1、IF-project-01 v2；expiry F-02/F-03/F-04 及 PRD，绑定 `qa-impact-requirement-baseline.json`。旧文件 CR-005/011/013 名称属于旧周期，不重编为本轮 CR。
- 环境：macOS 本地 Node v22.22.3，命令 cwd 为项目根；源码直接由 Node 加载，无新小程序构建。wx 存储、导航、弹窗、录音/网络均为进程内替身；业务页面方法、storage/load/commit/export 和队列使用真实实现。合成数据，不访问用户存储、不出识别网络。
- 54 个 Node 自动用例中，WXML 两项为源文本静态断言（最终日志 #11、#43）；其他为模块/页面方法驱动。无真实点击、录音授权、视觉、模拟器或真机证据，不按此计整条原生 AC 通过。

## 原失败逐项回链

共同前置归因：除导出1项外，原15项以 `resetModules/core.setDB` 只放入内存、同步 ready 桩直接兑现，未经过 `storage.load()` 获得已确认读取资格。architecture §3.1:40 明确内存对象不能授权写，且未知读取禁止上报。修正为外部 store 放入原夹具，再走生产 `storage.load()`；不伪造 `canWrite`，不放宽业务计数。导出正例的稀疏 ledger/weight 记录不满足 §3.6，补必需字段后才可测试恢复成功。完整原名、原失败行、前后测试位置在 `qa-impact-attribution-table.json`。

要求/实际方法：本段归因允许本地 JS 运行、外部 wx IO 替身及明确静态核对；生产/测试版本为上述基线。下表 PASS 均仅指此定向方法；原 native/平台要求不因此关闭。

| TC-ID | 原全量编号 / 行 | 断言与 AC/IF | 归因 | 定向原红 → 最终绿（日志行） | 结果 |
|---|---|---|---|---|---|
| TC-review-impact-001 | #55 / 331 | 底部双击只写一次；F-02 F2.5 / architecture §3.2 | 缺真实读取资格 | before:3 → after:3 | PASS |
| TC-review-impact-002 | #56 / 353 | 顶部/底部共用保存锁；F-02 F2.5:63 / architecture §3.2 | 缺真实读取资格 | before:25 → after:9 | PASS |
| TC-review-impact-003 | #57 / 375 | 写失败保留并可重试；F-02 F2.5 / architecture §3.2:46 | 缺真实读取资格 | before:47 → after:16 | PASS |
| TC-review-impact-004 | #58 / 394 | 校验失败后补全可保存；F-02 F2.5:64-66 | 缺真实读取资格 | before:66 → after:22 | PASS |
| TC-review-impact-005 | #59 / 416 | 连续录入下一件可保存；F-02-AC-24 / F2.5:67-70 | 缺真实读取资格 | before:88 → after:28 | PASS |
| TC-review-impact-006 | #60 / 438 | 编辑保存不重复；F-03-AC-03 / architecture §3.2 | 缺真实读取资格 | before:110 → after:34 | PASS |
| TC-review-impact-007 | #78 / 559 | 半组阻断后清除可保存；F-02 F2.4:47-56 / F2.5:64 | 缺真实读取资格 | before:129 → after:40 | PASS |
| TC-review-impact-008 | #79 / 581 | 清除一组保留其他组；F-02 F2.4:47-56 | 缺真实读取资格 | before:151 → after:46 | PASS |
| TC-review-impact-009 | #93 / 681 | 连续录入模式重置；F-02-AC-24 / F2.4 | 缺真实读取资格 | before:209 → after:88 | PASS |
| TC-review-impact-010 | #402 / 2554 | 录音错误只报一次；F-02 F2.7:192 / architecture §3.1:40 | 缺真实读取资格 | before:249 → after:112 | PASS |
| TC-review-impact-011 | #473 / 2998 | 错误拒导出、恢复完整导出；IF-project-01 v2 / architecture §3.6:93-95 | 非法完整导出正例 | before:391 → after:239 | PASS |
| TC-review-impact-012 | #670 / 4234 | 保存后保筛选并给出口；F-02-AC-25 | 缺真实读取资格 | before:437 → after:269 | PASS |
| TC-review-impact-013 | #671 / 4256 | 连续保存传递新物品 id；F-02-AC-24/25 | 缺真实读取资格 | before:459 → after:275 | PASS |
| TC-review-impact-014 | #672 / 4274 | 编辑先回同 id 详情；F-03-AC-03 | 缺真实读取资格 | before:477 → after:281 | PASS |
| TC-review-impact-015 | #673 / 4296 | 删除成功回来源；F-03-AC-05 | 缺真实读取资格 | before:499 → after:288 | PASS |
| TC-review-impact-016 | #677 / 4336 | 删空分类清理引用；F-04-AC-05 | 缺真实读取资格 | before:539 → after:313 | PASS |

上表 `before`/`after` 分别指 `qa-impact-six-before.log` / `qa-impact-six-after.log`；原全量行指 `root-b1-partial-0948-npm.log`。未发现这些失败违反已确认生产契约；本结论来自逐项调用链、独立要求、原红复现及恢复合法前置后的原断言运行，不以“生产未改”作正确性依据。

## 改动覆盖与预期迁移

| 文件/行为 | 原前置 → 新前置及独立依据 | 保留或加强的断言 / 当前实际证据 |
|---|---|---|
| cr005-save-reentry.test.js，6项 | 内存 reset → 真实 load；IF05、§3.2:46、F-02 F2.5 | 原双击/顶部底部次数、锁释放、校验重试、连续下一件、编辑同 id 均保留；屏障键必须 LS_KEY；失败草稿/原文守恒；双击/失败重试有实际新读。after #1–6 PASS |
| cr011-date-clear-locate.test.js，5项中修改前2项 | 保存/编辑用例补真实 load；F-02 F2.4:47–56、F2.5:64–66 | 原半组拒绝、切组、清组及其他组保留不变；after #7–11 PASS，#11仅WXML静态 |
| cr013-form-mode.test.js，4项中修改末项 | 连续保存正例补真实 load；F-02-AC-24 | 保留第一件落定、根 mode/form.mode 重置与原其他组断言；after #12–15 PASS |
| r001-recorder-listeners.test.js，4项 | 正常可读录音上下文补真实 load；F-02:192 一次上报、architecture:40 未知读取不得上报 | 累积监听单例、三次录音、旧实例失效、ASR计数、一次错误上报计数均不改；after #16–19 PASS；不证明实际平台的监听/权限语义 |
| review-a1-storage.test.js，21项中修改导出末项 | 只给该正例 ledger 补 type/date、weight补 date/unit/createdAt；IF01、§3.6:93–95。其他 kept() 稀疏保留场景不变 | 原12300分、67500克及待办existing保留；独立 main/todo 故障命中各1；恢复新读；12键、无deviceId、原文不变、异步/同步写均0；after #20–40 PASS |
| t-expiry-001-continuity.test.js，14项中修改原5红+2负例 | 正常保存/删除路径补真实 load；F02-AC24/25、F03-AC03/04/05、F04-AC03/05 | 原导航/来源/分类悬空引用不变；两个负例增加真实IO命中、失败后新读及同实例重试；after #41–54 PASS，#43仅WXML静态 |

没有删除断言、翻转业务预期或将负例改为接受失败。唯一文字期望随分类输入从“母婴”同步改为“饮品”，依据 PRD:621 名称不可重名，目标仍是合法新名称写盘失败保留/可重试。所有改动文件均 `node --check` exit 0，新增行无尾空白，见 `qa-impact-static-checks.json`。

### 两个相邻负例的可达性补强

| TC-ID / AC | 旧缺口 | 实际执行与结果 | 证据 |
|---|---|---|---|
| TC-review-impact-017 / F-03-AC-04 写失败部分 | 原无读取资格，可能在提交前被拒；状态保留不能证明命中写失败 | 合法读取后删除确认替身允许提交，LS_KEY 写故障命中1；内存/详情/来源、原文与新读保留 i_keep；恢复 IO，同一详情实例再删除，新读0件且只导航1次。PASS | after #49；正式 continuity 测试与 diff |
| TC-review-impact-018 / F-04-AC-03 | catsDB 已有“母婴”；原失败输入同名，重名校验先返回、IO故障未命中 | 加 faultHits=1 后原名真实红（实际0）；保存原红测试副本。改失败场景为唯一“饮品”，取消场景仍用母婴。故障命中1、保留名称/草稿/原分类、原文及新读4类；恢复IO同实例重试，新读5类、选中新分类、弹层关闭、物品草稿牛奶仍在。PASS | `qa-impact-negative-hit-before.log` 1PASS/1FAIL；`qa-impact-category-hit-before.test.txt`；after #51 |

删除用例名称含取消，但本段新增断言仅证明写失败及重试；不得据此宣称原生取消交互已验。分类取消为页面方法调用，不是真实遮罩/Escape。

## 归因对照与方法错误记录

`qa-impact-attribution-confirmed.log` 两个诊断比较实际通过（exit 0，单独计，不加入54）：内存-only状态 initializing/writable=false 时保存0、上报0，生产 load 后 writable=true、主写1/物品1/上报1；稀疏导出正例返回 mainReadFailed 且 todo读取0，补合法必需字段后 todo读取1、完整12键、金额/体重不变。它解释资格及导出早停，不代替逐项正式断言。

首次诊断调用 actual App 的 page helper 但未 onLaunch，ready=null，引发 onLoad 的 then TypeError；属于 QA 诊断方法错误，不是生产缺陷。原 `qa-impact-attribution.log`、副本 `qa-impact-attribution-first.log`、原脚本快照保留。该次 shell 最后的 cat exit0不能算 Node成功，独立 Node退出码未采集，见 `qa-impact-attribution-first-run-note.json`。修正为原遗留测试使用的 `H.openAddPage(w)` 后再对照读取资格；新执行及退出码见 confirmed-run.json。此错误不影响54项正式执行。

## 缺陷台账

| BUG-ID | 现象 / 归属 | 独立依据与责任人 | 修正 / 回归 | 状态 |
|---|---|---|---|---|
| BUG-review-impact-test-001 | 15条正常写/上报测试未建立读取资格；测试夹具迁移 | IF05 / §3.1；QA | 真实 load；原红15条均PASS | QA自修完成，待审C复核 |
| BUG-review-impact-test-002 | 完整导出正例使用非法稀疏记录，且todo负例可能早停；测试夹具/断言 | IF01 / §3.6；QA | 补必需字段、独立故障命中、恢复零写完整导出；PASS | QA自修完成，待审C复核 |
| BUG-review-impact-test-003 | 分类写失败负例重名提前返回；删除负例也缺写资格；测试方法 | F03-AC04、F04-AC03、PRD:621；QA | 保留命中红例，合法输入、故障命中、新读与重试；PASS | QA自修完成，待审C复核 |
| BUG-review-impact-method-001 | 独立诊断漏初始化 actual App ready；QA方法 | 原遗留测试入口 / IF05；QA | 保留TypeError，恢复原入口再比较，exit0 | 已更正；不计生产失败 |

关联：D-220/D-221、当前 architecture v2.1；没有新产品 BUG/AD，未借测试文件旧CR号新增本轮修改单。`fix_attempt_id=QA-impact-01` 仅测试方法自修批次。产品 development/integration/CR 有效修复失败增量均0，由主理人消费；不把初始16红或诊断方法红计成实现失败，也不自称审C认可。

## 实际运行与当前结论

| run-id | 实际时间（+08:00） | 结果 | 定位 |
|---|---|---|---|
| root-b1-partial-0948 | 09:49:23–09:49:26 | 907 / 891PASS / 16FAIL，exit1；主理人原机械诊断 | root原npm.log/npm-run.json/failures.json |
| qa-impact-six-before | 10:52:33 | 54 / 38PASS / 16FAIL，exit1；独立精确复现原16红 | 同名.log/-run.json |
| qa-impact-qualified-first | 10:54:12 | 54PASS，exit0；基本前置修正后的历史运行 | 同名.log/-run.json |
| qa-impact-negative-hit-before | 10:55:26–10:55:27 | 2 / 1PASS / 1FAIL，exit1；分类旧负例命中校验红 | 同名.log/-run.json + 原测试副本 |
| qa-impact-six-after | 10:56:07 | 最终54PASS / 0FAIL / 0SKIP / 0CANCEL，exit0 | 同名.log/-run.json |
| qa-impact-attribution-confirmed | 10:58:37 | 2组诊断断言PASS，exit0；不并入正式测试数 | 同名.log/-run.json |

正式最终结果 PASS=54、FAIL=0、BLOCKED=0、NOT-RUN=0、N/A=0，仅针对本段6文件选定54项；历史失败保留，不累加各次重复数。归因回链16条及新增可达性检查2条均已有本段证据。32生产文件摘要一致；434输入仅6测试变化。本段必需验证满足，测试方法/迁移依据交独立审C。

未执行范围：新基线全量907、全量变异、B1原生压缩产物/保存、B2、真实微信平台与真机/视觉均 NOT-RUN（本段未授权/未纳入；不是N/A）。本周期不能据此宣称开发全部完成。先前依赖这6测试输入的旧PASS保留历史身份，当前方法引用本次 after；原全量16红日志仍为真实失败记录，需后续统一门禁才能更新全量状态。独立验收由用户后续发起，未在本段启动。

## 原始证据与切片交接

- 所有命令/时间/退出码见对应 run.json；逐用例断言与原始未截断 TAP 在日志；`qa-impact-run-summary.json`只是抽取索引。生产/测试/需求分别绑定，Node直接运行源码，无未验证的IDE构建冒充。
- 冻结范围：qa-impact 前后快照、日志、diff、逐条表、基线及本记录，最终索引 `qa-impact-evidence-index.json`（不自哈希）。引用原件不复制 root 原日志或其他周期材料；所有原件从入段起只读。
- 现场：进程内合成 wx store；各 Node进程已退出，无用户数据变更、无待确认弹窗/在途写/未知副作用。未取得GUI操作权，未调用微信CLI/CUA，未启动或清理任何服务，不改变他人窗口/SDK现场。
- 下一步：主理人消费本归因及索引，安排审C复核测试有效性；B1独立验证另派，并提供实际交付版本/GUI移交。当前席到自然检查点结束，不自行扩测。

冻结完成时输出434聚合：`e90e52f40a80d3371aad829dd7addcd1f6f3de525fbf8570a761d738acc55e5c`；6测试聚合：`8b0e967594d1e2cfe1c2f5db8d82d59b57ab725ec5be5fdc41d1c56421a4b9ab`。
