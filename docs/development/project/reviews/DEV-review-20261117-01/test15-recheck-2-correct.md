# TEST15 DATA-FIX-02 · 正确性定向技术复核

2026-11-20，挑得细 `/root/correct_test15`；cycle-id `DEV-review-20261117-01`；fix_attempt_id `TEST15-DATA-FIX-02`；AD020 / R-TEST15-S-001，关联 expiry-004 及原 AD010/013 影响。D-223 持续；N=2 含 root，本席未再委派。

**结论：AD020 修后正确性 PASS；expiry-004 原关闭保证及原 AD010/013 的本批影响 PASS。新增正确性阻塞 0、建议 0，无新 R-ID。** 当前修复恢复普通事件公共 `item_count`，同时保持 analytics_toggle 在任何 items 求值前排除件数。本席实际重跑 16 个目标用例，16/16 PASS。可将本报告作为当前修复基线的 C 维闭环证据交评审官；不代 S/T 签认，不直接修改 AD/③状态。

这是根据已知 AD020 和原 C intake 条件进行的**定向技术复核，不是盲审**。DATA-FIX-01 的有效源码失败 1、此前首审漏发现及原裁定历史保留；FIX02 通过不抹去原失败，也不重置 CR/ARCHITECT 或另造额度。

## 1. 输入、范围与版本

项目 `/Users/LXH/claude/CC Helper`。`E` = `docs/development/project/tests/DEV-review-20261117-01/test15-20261120`，`R` = 本目录。

依据 `docs/development/project/tasks/T-review-001-test15-telemetry-recheck-dispatch.md`，消费原 [AD020 C intake](./test15-ad020-correct-intake.md)、mini 回执及增量 diff、`E/qa-telemetry-record.md`、checkpoint1、current-gate-authority/current-verification JSON、tests/tools.diff、原始目标红绿/影响 TAP 及相应元数据。没有读取其他增量审查报告，没有与其他成员直连；共享目录只是写入约束和指令隔离，本席不是唯一代码库工作者。

源规则沿 expiry PRD §12:1362、1393–1396，F05-AC04 / DoD51/57；契约 architecture **v2.3**、TEST15 task **v1.2**、data-model **v2.1**。本席前次已独立判该澄清符合源要求，本次三份契约没有新语义变更，不重复全面评审。

| 当前输入 | 数量 / aggregate SHA256 |
|---|---|
| 共同显式清单 `E/test15-telemetry-recheck-baseline.json` | **1255** / `4203f60e16eab1f7e77d07776570766fe8375a720f7a8249cf302067adc9cbf5` |
| 当前生产 `E/qa-telemetry-current-production-baseline.json` | 35 / `0f6f6a3c99b564a6c215d6a4214040ac06d6397cb818c9ed615aeeecdc299b06` |
| 专项正式测试 `E/qa-telemetry-current-tests-baseline.json` | 11 / `c5c884fc56879d16b85b296087f26849a033b3e06df789161893353fb0681332` |
| 工具 `E/qa-telemetry-current-tools-baseline.json` | 2 / `5a5744853591710264998d19352b136ca67f33a243573698978ba24305a23b34` |
| 契约 `E/qa-telemetry-current-contracts-baseline.json` | 3 / `2bb6bf972b73ca41bd4a8aa7ca7cf696b582ebe07b8e8e7e50b316f4d99c1ca3` |
| 稳定工程 `E/qa-telemetry-engineering-input-run3-baseline.json` | 470 / `6c46a42e074c90473cd888857ab38ae29632773e8fcfbb5253801d4f8bc339f3` |

本席首验共同 manifest `ok:true / changed_files:[]`。1255 为输入完整性池，不表示本席逐行审查全部文件；不使用旧 1155 或 HEAD 代表当前版本。HEAD 与既有脏工作区沿原任务，本席无 Git 写操作。

## 2. 源码差异及修复判断

本席直接比较 FIX01/当前生产 manifest 及实际字节，35 文件中**只有 `miniprogram/utils/track.js` 变化，另 34 文件 exact**。`E/test15-telemetry-production-initial-to-current.patch` 与原 TEST15 完整差异相比，也只有 track 段变化；没有用全部 HEAD 脏差异代替本次增量。实际源码与 `E/mini-telemetry-track.diff` 所列两行替换相符：

- `track.js:82` 注释改为普通事件使用公共件数、toggle 不读 items。
- `track.js:83` 条件从逐事件白名单/omit 改为 `name !== "analytics_toggle"`。

当前 track SHA256 为 `f856adecaba8e1737f30e548e050decc2b09c7d9ff62734b5674b006837a0ae5`。本席机械核对原件见 [source-evidence.json](./test15-recheck-2-correct-source-evidence.json)。

| 对象 / 状态 | 当前位置、源要求与技术判断 | 当前证据 |
|---|---|---|
| **AD020 / R-TEST15-S-001：PASS** | `track.js:67` 先保原读取资格；`:71,73,75` 保同意/deviceId/登记名检查；`:83–84` 对普通事件统一从当前合法 items 生成非 demo 件数。业务表没有列 item_count 或普通调用携带 omit 均不再取消公共字段，符合 PRD:1393/1395 和 task v1.2 §5。 | TELEMETRY-T01 三组真实 settings 保存后 1/0/0；T02 的 49 普通名×3 夹具×2 opts = 294 个共享入口调用；本席当前运行均 PASS。 |
| **公共字段与业务字段隔离：PASS** | `track.js:90` 继续禁止 data 覆盖 session_id/device_id/item_count；`:91–105` 的业务白名单、空值、字符布尔及枚举过滤未改。只恢复公共数字件数，不引入体重/金额/标题/备注/原文上报。 | T02 恶意公共值/note 被挡；T03 非法 filter_type 被丢弃、合法 cat 保留、enabled 转字符串，home_view 业务字段与公共字段各自保持。 |
| **expiry-004 原保证：PASS** | `track.js:83` 按事件身份排除 toggle，开/关均在访问 items 前退出件数分支，不依赖调用方传 omit。`settings/index.js:353–362` 原成功落盘后事件/render 的位置未变，reportEvent 异常仍被 `track.js:112` 捕获。 | T04 双方向×4 options 共 8 次抛错 getter 的访问次数均 0；DATA-C04 mixed/null 关闭 hold/失败零事件、成功唯一三字段、UI/磁盘一致、throw 后仍更新、后继阈值写与 cold 维持关闭。 |
| **AD013 本批影响：PASS** | 原 `storage.js:442,448` grantAnalytics 仅 success 后发布 true，settings 调用保持。新增公共计算位于原门控之后，不提前授权。 | `review-cr1-session.test.js:127` 同一 ledger 页在开启 held/失败/成功下普通事件 0/0/1；成功 payload item_count=1、entry_count=0 分列，重新关闭后普通事件 0。 |
| **AD010 本批影响：PASS** | 原 `storage.js:745,753,773,807` 清前持久授权/业务 count 及 `settings/index.js:527` 一次性消费未变。清后当前 items 的 item_count 与清前业务 count 分别产生，不因补公共字段重算授权或清前计数。 | `review-cr1-session.test.js:117` 取消/失败/缺授权无事件、成功 count=1 且 item_count=0；`review-cr3-state.test.js:83,103` 排队关闭/增件/零件/unknown 与恢复不补报保持，成功业务 count=2/0、公用 item_count=0。 |

本次恢复的是已确认普通事件规则，没有新增业务对象、持久键、schema、页面 handler、共享事件表或新网络接口。合法零件与 demo-only 均输出数字 0；不把缺件数字段、未知坏源或错误态伪造为 0。损坏普通 items 的全新策略不在本次引入，Q-TR-001 等原待决保持。

## 3. 原 C intake 条件逐项结算

下表是原已列条件的完成核对，未悄悄新增关闭标准。相关测试源码和精确差异已实读。

| 原条件 | 证据与实际结果 | 状态 |
|---|---|---|
| 原 settings 反例经生产 handler/storage/track 转绿，包含 1/0 | `review-test15-telemetry.test.js:43` 的 T01：合成外部 IO 为 setImmediate 异步，调用真实 onTapThreshold，落盘前事件 0，完成后主库阈值/UI=15、items 保留、from/to=7/15、唯一事件及公共件数 1/0/0；空数组为同组补边界。 | PASS |
| 49 普通事件，包括 home_view/无业务参数/omit/保留字段 | 同文件 `:73` T02：登记表只用于名字枚举，手写夹具预期 1/0/0，不从 ALLOWED 是否列件数反推；所有当前 294 调用到 collector 且字段正确。 | PASS |
| 业务枚举和字段过滤保持 | 同文件 `:95` T03，非法与合法枚举、未登记 note、布尔及 home_view 原业务字段实测。 | PASS |
| toggle 不读 items，原 mixed 关闭时序/UI 保留 | 同文件 `:114` T04；`review-test15-data.test.js:123` DATA-C04。旧断言未删，新增 getter 访问计数 0 使“没读”可直接观察。 | PASS |
| AD013/AD010 原时序及不同 count 语义 | 三处增强断言只在原成功路径增加公共件数检查；原 hold/失败/取消/unknown/恢复不补报继续存在，本席实际运行。 | PASS |
| 修复精确 diff、基线、QA 红绿及影响结果 | mini 两行生产差异；QA 同一目标测试当前 16 绿，FIX01 隔离 7 绿/9 红；当前影响 206 绿、完整 npm 1051 绿；本席核对应原件、元数据及当前源绑定。 | C 所需证据齐备；T 方法签认独立进行 |

同因影响仍为 expiry/common 20、weight 9、ledger 9、todo 10 个曾缺字段事件，加 home_view 正控和 analytics_toggle 唯一例外。共享入口遍历证明公共构造层规则，不冒称 49 个 GUI 流程已执行。其他 14 BUG 与图片/表单界面没有生产差异，其原已签结论在无影响范围内沿用；不重新审历史全部代码。

## 4. 本席运行与 QA 原件核证

本席在当前冻结生产/测试上实际执行以下有限命令，Node v22.22.3，2026-11-20 **13:48:20 +08:00**：

```sh
node --test \
  --test-name-pattern='TELEMETRY-|DATA-C04 / expiry004|CR1 AD013 ordinary ledger onShow|CR3 AD010 counts from durable consent|CR1 AD010 pre-clear consent' \
  miniprogram/tests/review-test15-telemetry.test.js \
  miniprogram/tests/review-test15-data.test.js \
  miniprogram/tests/review-cr1-session.test.js \
  miniprogram/tests/review-cr3-state.test.js
```

结果 **16 PASS / 0 FAIL / 0 skipped / 0 cancelled / 0 todo，exit 0**。原件：[target.tap](./test15-recheck-2-correct-target.tap)、[命令/时间/源摘要](./test15-recheck-2-correct-target.json)、[stderr](./test15-recheck-2-correct-target.stderr.log)。这是本席重新执行已核断言的定向测试，没有改写正式测试或将作者自查当作独立执行；外部 wx IO 和 reportEvent 为合成边界，业务模块为生产代码。失败注入日志保持，stderr 为空。

另核 QA 原件如下：

- `E/qa-telemetry-target-before.tap` 的 **9 个红**均实际停在普通事件 item_count 为 undefined 的断言：阈值三组、普通名遍历、业务过滤、已同意 ledger、清空 committed/add items/zero。没有把语法/返回值或缺模块方法失败当成 AD020 原症状；旧 T02 在首个遗漏处停止，不能声称旧版也跑完 294 次。
- `E/qa-telemetry-target-current.tap` 为 16/16；`qa-telemetry-impact.tap` 为 206/206；`qa-telemetry-npm-full.tap` 为新完整 1051/1051。后两者是 **QA 执行**，本席未重复全套。
- 对隔离旧目录定点字节比对：旧 track 与 FIX01 副本 exact；4 个目标测试及 3 个相关夹具与当前字节 exact。对 QA 目标 before/current/impact 日志计算 SHA 与各元数据相符。该核对不声称本席另行验证了整个隔离树每个文件。
- 正式测试增量为新 6 test、增强 3 个旧文件，不删除原有效义务。新增期望来自源 PRD，旧授权用例新增公共字段检查并不改变其历史时序断言含义。T 对方法有效性另签，本席不代其最终判定。

## 5. 工程/工具影响的本维核对

仅消费 `E/qa-telemetry-current-gate-authority.json`、current-verification、原始终态及相关增量，不重跑完整工程或变异。当前六闸为**五项本次执行、一项有据复用**：完整 npm 1051、selfcheck 272、DoD 无阻塞且保留 6 info、minicheck 188、mutation precheck 661；optimize 28 沿原实际运行输入的无影响证据复用。旧 1045 不代表当前新增测试通过，661 precheck 不代表 661 实际变异。

`E/qa-telemetry-tools.diff` 只有 M209 的 from/to 从旧许可条件迁到当前 toggle 条件，变异将条件设为 true，仍制造“toggle 错误读取并带件数”的同义反例；没有改 runner/guard 或降低目标判断。M263 计数反例与当前 track 有关，已与 M209 **本次实际执行 2/661，抓到 2，坏产物/漏网/失配均 0**。官方 runner 首红位于 L1；同一错误产物另跑未改目标守卫分别命中 toggle 带件数及期望 1 实得 3，记录在 two-target-results.json，正控 2/2。负控 exit1 是区分力证明，不标产品 PASS。

M191/M212/M280 的源 alerts/home、变异定义和 minicheck 未变；本次公共件数条件不改变扫描同步外形、ready 时点或完成回调 render，当前完整正向门槛已再次执行。本维支持 QA 对三项旧实际结果的无影响复用，**不称三项本次新跑**；方法最终结论归 T。完整 661 实际变异仍 NOT-RUN。

AD021 仅按 root 已机械核的勘误通知处理，本席未将其重新列为补测任务；原 TF11/TAP/5绿13红事实不因勘误改写。数字派生及证据安置造成的工程首红保留，其当前修正不属于本席发现的新生产缺陷。

## 6. 新问题、限制与结束核验

**新增 R-ID：无。新增正确性阻塞 0、建议 0。** 本次修复及所检查依赖没有确认新的 AC/契约不符；这不是其他维度或完整平台零风险声明。

| 范围 | 状态/限制 |
|---|---|
| AD020、关联 expiry-004、AD010/013 本批影响 | **C PASS**，可交评审官核证当前闭环材料；原有效失败记录保持 |
| 新 IDE/真机编译、模板点击、真实 wx.reportEvent 传输/远端接收 | **NOT-RUN**。此次为两行公共 payload 逻辑，无布局/视觉变化；本地真实业务模块+外部 IO 方法覆盖本项契约，未新增后台凭据或全 GUI 要求 |
| 49 个页面流程 | 共享入口参数化运行，不是全页面 GUI 走查 |
| 完整工程/完整 661 实际变异 | 本席未重跑；QA 工程与 2 项实际/3 项复用按第 5 节限定采信，完整 661 NOT-RUN |
| 旧 AD016/017、Q-TR-001、S1/OBS、相册/真实 AI/介质等原平台边界 | 保留原状态和关闭条件；本次没有关闭或扩大标准 |
| 全项目/③独立验收 | 本报告不作该结论；其他 14 BUG、GATE01 仅在无影响范围引用已有闭环事实 |

首末均用派发的新共同 manifest：

```sh
python3 /Users/LXH/.codex/skills/fused-mp-dev-team/scripts/baseline_manifest.py \
  --root '/Users/LXH/claude/CC Helper' \
  --verify docs/development/project/tests/DEV-review-20261117-01/test15-20261120/test15-telemetry-recheck-baseline.json
```

末验原件 [baseline-end.json](./test15-recheck-2-correct-baseline-end.json)，`ok:true / changed_files:[]`、aggregate `4203f60e16eab1f7e77d07776570766fe8375a720f7a8249cf302067adc9cbf5`。未发现输入漂移。

仅新增本报告和 `test15-recheck-2-correct*` 同前缀自有证据；源码、正式测试、工具、契约、需求、③和他人产物只读，无 Git 写操作。有限 Node 命令已退出，无 GUI/IDE 控制权、真实外发、用户业务存储写入、遗留 hook 或后台进程。本席完成并释放；无需常驻等待其他席。
