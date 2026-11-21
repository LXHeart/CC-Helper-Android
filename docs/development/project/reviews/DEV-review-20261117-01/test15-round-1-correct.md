# TEST15 · Round 1 正确性独立审查

审查人：挑得细（`/root/correct_test15`，`fused-mp-dev-reviewer-correct`）  
日期：2026-11-20（Asia/Shanghai）  
cycle-id：`DEV-review-20261117-01`；任务：`T-review-001 / TEST15`；授权：D-223；并发 N=2 含主理人，本席未再委派。

**结论：在本次冻结差异及可达影响范围内，新增阻塞 0、建议 0，无新增 R-ID。正确性维度支持这 15 项修复的当前行为。** 下文分别记录首次独立发现和随后进行的旧项技术复核；结论不构成③独立验收、不关闭 AD016/017、不扩大 AD009 的平台范围，也不处理 Q-TR-001、S1/OBS 的既有未决事项。最终关闭由主理人汇集各维证据交评审官裁定。

## 1. 隔离、输入与代码基线

- 本席按 `fork_turns=none` 新建，未继承作者或其他审查员历史。独立发现阶段未读取其他本轮审查报告、父会话汇总或作者实现回执；没有与其他成员直连。共享文件系统属于指令隔离，不能称为技术互不可见。
- 本席完成独立发现后，才读取 `docs/development/project/tasks/T-review-001-test15-known-correct.md`，用于第 6 节的定向技术复核。旧项摘录中的历史结论没有作为本轮独立发现的证明。
- 采用磁盘包 `/Users/LXH/.codex/skills/fused-mp-dev-team` 的 review、testing、runtime、baseline、documents、visual 及适用 orchestration 规则。磁盘版本为 `2026-11-19-evidence-closure-v1`；角色实际热加载版本 unknown。
- HEAD 为 `9000bd6402f5e5ab037e79ccf58f4644b5e257bd`，工作区在本任务开始前已有未提交改动。本席使用 TEST15 初始→当前精确差异，未把整个 HEAD 差异算作本批改动，也没有忽略本批未提交/未跟踪内容。
- 源需求：project/expiry/ledger/weight `2026-11-16-4`；todo/kit `2026-11-06-3`。当前架构 v2.2、数据模型 v2.1、`T-review-001-test15-contract.md` v1.1；本地调用 IF 目录为 architecture §3.9，无 HTTP/服务器接口。BUG 源 AC 和原反例索引为 `E/qa-intake.md` 及其指向的 `docs/testing/bugs/E2E-BUG-*.md`。

本文 `E` = `docs/development/project/tests/DEV-review-20261117-01/test15-20261120`；`R` = `docs/development/project/reviews/DEV-review-20261117-01`。源码路径均相对项目根目录。

| 输入 | 审查范围与基线 |
|---|---|
| 共同完整性清单 | `E/test15-review-baseline.json`，1155 文件；aggregate `eb65b56a150d6447f6829852bab20a668c65f25898e6445fa5d0c35e99669808`。这是完整性池，**不表示逐行审过全部 1155 文件**。 |
| 生产差异 | `E/test15-review-production-initial-to-current.patch`，35 文件；当前生产 aggregate `b6c7aa7a147f76577b5704b3c7352c11c0fc1220eb482ad6ef47ccae006e79cd`（`mini-fields-gate-production-baseline.json`）。包括数据/扫描、字段与表单、图片三个切片的最终版本。 |
| 正式测试差异 | `E/test15-gates-tests-initial-to-current.patch`，10 文件；aggregate `d52836ab5097e6c8b0663a518512e066c4210c038d19f6e246055d8509a76d4e`。核对新旧断言所表达的业务行为及涉及依赖。 |
| 工具差异 | `E/test15-review-tools-initial-to-current.patch`，2 文件；aggregate `ef3536a86c47a150344ec4a629a81189af4a9e0c9c1ac3e0303d17fc3f54d4ff`。仅本批 minicheck 检查及 mutation 锚点维护，未将 tools 其他既有差异混入。 |
| 契约差异 | `E/arch-close-docs.patch`，architecture、data-model、TEST15 task contract 三文件。独立核对源 AC、实际调用方/返回类型/错误及并发边界；不以契约内作者回顾段代替证据。 |

开始和结束均使用派发清单及官方算法校验：

```sh
python3 /Users/LXH/.codex/skills/fused-mp-dev-team/scripts/baseline_manifest.py \
  --root '/Users/LXH/claude/CC Helper' \
  --verify docs/development/project/tests/DEV-review-20261117-01/test15-20261120/test15-review-baseline.json
```

两次结果均 `ok:true`、`changed_files:[]`，aggregate 与上表一致。结束原件见 [test15-round-1-correct-baseline-final.json](./test15-round-1-correct-baseline-final.json)。未发现输入污染或版本漂移。

## 2. 首次独立发现：15 项源要求与实现

本节的 PASS 表示本席完成该项当前差异的正确性审查，并结合指定的现有 QA 原件核对实际结果；其中哪些是本席运行、哪些是 QA 原生证据，另见第 4 节。它不是本席重跑了每个原生场景。

| BUG / 状态 | 源依据 | 当前代码证据与核对结果 | 验证证据及边界 |
|---|---|---|---|
| ledger-001 / PASS | ledger F02-AC10；project A21 | `miniprogram/pages/ledger/add.js:825` 将新增成功落点与编辑回原详情区分：已有 ledger 来源返回，否则 redirect 到 ledger 首页；取消仍按原来源 goBack。 | `E/qa-fields-record.md` 关联原生记录：总览来源取消回同实例 5457；12345 分保存后到 ledger 首页且唯一记录。不是以“数据保存成功”替代导航结果。 |
| ledger-002 / PASS | ledger F01-AC09 及 F01 异常规则；TEST15 §2.2 | `miniprogram/utils/ledger.js:534` 按严格有效日期决定月份；`pages/ledger/index.js:239`、`stats.js:205` 接入置底未知组，月汇总不含未知日期。`detail.js:125` 可达详情；`add.js:390` 不把非法日期默认为今天，`:794` 提交内重新定位最新 id 并合并目标字段。 | QA 两种坏日期及同 id 编辑链；本席独立解析失败/冷读/保存详情原件：失败与冷读 ledgerEntries exact；成功只改变 UNKNOWN-A 的 date 和 edited，旁账、顺序与其余元数据不变。另本席 C01 验跨年、闰日及 2026-02-30 排除。 |
| ledger-003 / PASS | ledger F01-AC09；project A29；TEST15 §2.2 | `miniprogram/utils/ledger.js:319,348,356` 对 number/非空数字字符串转换后的范围内安全整数分核资格，拒绝伪 0、舍入及重复 id。首页/统计核整集合，详情核目标；坏金额不输出正常部分总计。严格总览/完整导出 validator 保留。 | QA bad 单条/mixed、模块数字字符串兼容与严格出口差异；本席 C01 核重复 id、月份计算与严格出口资格。字段异常不触发读取回写，也不把主库所有模块一律禁写。 |
| todo-001 / PASS | project A29；todo F07 错误规则；IF-project-06 v2 | `miniprogram/utils/todo-store.js:217` 检测归一化长度损失，返回 corrupted/错误占位及 null envelope；整条 null 不再变成正常空列表。兼容裸数组、dueISO null/空串及不丢条的旧归一化。 | `E/qa-data-record.md`、target/impact 原件；本席 C02 实际加载 mixed 损坏源并检查原文 exact，再以合法旧裸数组恢复。 |
| todo-002 / PASS | expiry F07-AC04/12；todo F07-AC03/05；IF-project-04 v2 / 05 v2 | `miniprogram/utils/todo.js:731` 在非数组或归一化丢条时抛 `todo_export_incomplete`；存储读错由两个真实导出入口传播，不能输出删减后的成功备份。 | QA App/独立出口的坏源拒绝及同页恢复、新读/复制边界；本席 C02 独立确认坏源不能生成导出产物。正确的错误拒绝不等于成功导出。 |
| todo-003 / PASS | todo F01-AC20/a2；project A29；IF-project-06 v2 | `miniprogram/utils/todo-store.js:291` 在自身队列内读取当前源，坏源在进入修改回调和写盘前拒绝。`pages/todo/index.js:701,714` 保留已提交状态、区分 readFailed 并重新显示错误，旧撤销也走同一存储入口。 | QA 普通动作/清理及合法源失败第二写链；本席 C02 断言 callback=0、write=0、raw exact。坏源拒写 hit=0 不冒充写失败回滚；合法源故障链由 QA 另证。 |
| expiry-001 / PASS | expiry F07-AC04/a3；IF-project-01 v3 / 05 v2 | `miniprogram/utils/storage.js:832` 在主队列内用 loadNow 新读、publishReady、严格模块校验，然后读独立 todo 队列；无递归公开 reload 死锁、无业务键写入，维护边界继续检查。 | `E/qa-data-native-c-result.json`：同一 settings 页面 5352 的坏金额/坏日期各三次请求，主库读数 3、复制 1、业务写 0、完整 12 键。源修正后第三次成功。本席 C04 核初始化读窗口的普通写拒绝及读完重试成功，符合 architecture §3.1。 |
| expiry-003 / PASS | expiry F06-AC01/a3；project A29/a4；expiry PRD:680；IF-project-09 | `miniprogram/utils/alerts.js:101` 同步返回局部深拷贝预览；实际 pass 在队列内重算。`storage.js:540` 对 false/throw/reject 恢复 DB/计数快照，save 在同步栈发起；回调失败不污染队列。`pages/home/index.js:113,128`、`pages/alert/index.js:75` 只对完成结果刷新/提示并防迟到和递归扫描。 | QA scan/finals 两支的 failed→second-write→cold-read 原始 JSON 经本席独立解析：items 三阶段一致，阈值 7→15→15，未夹带失败 alerted/ackAt/handledAt；原生各 failHit=1、扫描重试成功、alert 自身扫描一次写/一次提示。本席 C03 另实测合并扫描失败及抛回调后的下一写。 |
| expiry-004 / PASS | expiry F05-AC04 / DoD57；TEST15 §5 | `miniprogram/utils/track.js:83` 只有事件允许且未 omit 时才访问 items 件数，关闭事件不触碰 mixed-null items。设置页在持久成功后事件/render；reportEvent 抛错不阻断 UI。 | QA 原生 mixed：首写失败事件 0，成功事件 1，payload 仅 session_id/device_id/enabled=false；第二写及 cold 均 false。受控事件边界不等于远端后台收取。 |
| weight-002 / PASS | weight F02-AC22 | `miniprogram/pages/weight/list.wxml:25` 非空列表增加 onAdd；`list.wxss:44` sticky 入口沿现有来源路由。固定宽 88px/最小高 44px，最终 min-width 为 44px。 | QA 24 条列表实际滚动 500 后新增、取消回同实例/位置、保存后定位新 id。最后 min-width 的单位修正为静态等效核对；新原生编译/截图未重跑，保留该方法限制。 |
| weight-003 / PASS | weight F02-AC17 | `miniprogram/pages/weight/add.wxml:82` 为 `disabled="{{!canSave || saving}}"`，与原防重复提交逻辑共同覆盖新增和编辑。 | QA held save：pending=1、canSave=true、saving=true、实际控件 disabled='true'，释放后唯一持久记录；不是只核按钮颜色。 |
| weight-004 / PASS | weight F02-AC19 | `miniprogram/pages/weight/add.js:432` 对输入原文 slice(0,50)，返回可见值并提示；maxlength=-1 让超限输入到达处理器。合法 50/清空沿原保存逻辑，不擅自新增 emoji 计字规则。 | QA 60 字实际输入后控件/表单均 50；体重 135、jin 单位、日期保持。编辑保存在提交内定位最新目标并保留旁记录与元字段。 |
| weight-005 / PASS | weight F01-AC14；project A29；TEST15 §2.3 | `miniprogram/utils/weight.js:251,263` 核日期/排序/单位/克数资格，`:440` MA7 加法前数值转换；`pages/weight/index.js:196`、`list.js:133`、`stats.js:210`、`detail.js:96` 接入。实际 onRetry 经主库新读，不只 render 缓存。 | QA 坏最新/上一条的同页恢复均得到 130 斤/-5 斤，健康旁卡/源保全；数字字符串模块可算，严格总览/导出仍拒。本席 C01 实测字符串 MA7=66250，防字符串拼接。 |
| kit-001 / PASS（限已测平台路径） | kit F04-AC01/B1/B2；IF-project-08 v2 | `miniprogram/pages/kit/collage.js:216,232` 传实际 c.index；`utils/kit-img.js:196` 将 gridIndex 带入工作目标及官方 saveFile；`utils/work-files.js:9,36` 唯一批次前缀+grid1..16，清理白名单兼容新旧名且保在途引用。 | `E/qa-images-grid-result.json` 四批实际产品路径共 36 个，批内 1–9、全局唯一，503×307 余数尺寸保持；held-readable 原件为 grid1 在途可读 1001 bytes/albumCalls=1，unloaded-release 自建文件为空、源保留、pending=0。真机系统相册最终文件名及无 saveFile 平台未验证。 |
| kit-002 / PASS（当前 IDE 成品范围） | kit F03-AC04/B7 | `miniprogram/pages/kit/img.js:48,66` 接入 tile 选项；`:192` 同一 drawWatermark 用 translate/rotate(-π/6)、逐行半步错位；预览/导出共享参数，单点位置保留。 | QA 实际 800×600 JPEG、多行约 30°错位、失败后改字重试 hash 改变、单点/透明度正控。本席看过实际 tile 成品和控件截图。QA alpha 原脚本末像素断言 exit1 保留，随后同图离线白底分析另记，未改写原失败。 |

## 3. 关联契约、测试及工具差异判断

1. **存储资格与事务有区分。** todo 数组中损坏整记录属于读错并拒绝普通 mutate，合法源仍走原提交和失败回滚；主库 ledger/weight 字段错则保留原数组且按消费者报错，不能整体禁写而堵住已要求的坏日期校正。未将 Q-TR-001 的 items 非数组分支改写成新的业务决定。
2. **扫描返回类型与提交结果有区分。** 同步 API 仍返回数组/对象外形，可读预览；共享持久状态和成功提示依完成结果。队列内基于当前 DB 重算，内部失败恢复后下一阈值写不得补交扫描位。home/alert 的两个消费者均已检查。
3. **导出新读没有新增业务写。** 先前已准入主库事务与导出串行，todo 有自己的读取线性化点；契约没有承诺两物理键的跨库原子快照。初始化读取期间尚未准入的普通动作按 architecture §3.1 拒绝，本席实际观察到完成后重试正常，未凭该边界新增阻塞。
4. **可靠数字字符串与严格持久资格并存。** 模块计算兼容与总览/完整备份严格校验是源规则已明确的不同用途；不把严格 validator 反套到未知日期可修列表，也不拿模块兼容去放宽总览/完整备份。
5. **对象身份沿调用链核对。** ledger 编辑以稳定 id 在提交时重找目标，原数组次序/元数据/旁记录可对照；图片批次将格号从真实 c.index 一路传入 reserve/saveFile，不以本地证据文件重命名或数量相同替代产品路径检查。未发现本批存在名称代替 id 导致的错误影响对象。
6. **正式测试迁移的业务意义相符。** 两个旧扫描测试把共享 DB 的同步乐观置位改为局部预览/完成回调时点，仍保留失败阈值未落盘、扫描成功持久、后续不重复等旧正控；没有以删业务断言换绿。原首红和方法错误保留。`tools/minicheck.js` 的 11 个检查按实际回调/读取/字典作用域维护；五个变异锚按同反例语义重定位，未发现 runner 绕过变更。测试有效性的最终方法判定仍由 testing 席完成。

工程结果仅按 `E/qa-gates-repair-record.md`、checkpoint 和 results-summary 的权威事实引用：六门最终 PASS 来自 **4 项执行 + 2 项复用**；selfcheck 272、DoD 保留 6 条 info、minicheck 188、precheck 661 unique；npm 1045 与 optimize 28 为复用，嵌套 minicheck 不算新全量 TAP。官方 mutation **仅实际执行 5/661 并抓住 5 项**，全 661 未运行。本席未自行重跑任何完整门禁，也未以这些总数替代上面的业务证据。

## 4. 本席实际执行与证据采信

### 4.1 隔离 Node 专项

真实项目模块 + 合成 wx 外部边界，Node `v22.22.3`；2026-11-20 11:40:46 +08:00，退出 0，4/4 PASS。探针只写本席同前缀证据，不写业务存储、生产或正式测试。

```sh
node docs/development/project/reviews/DEV-review-20261117-01/test15-round-1-correct-probe.cjs \
  > docs/development/project/reviews/DEV-review-20261117-01/test15-round-1-correct-probe.json \
  2> docs/development/project/reviews/DEV-review-20261117-01/test15-round-1-correct-probe.stderr.log
```

| Probe | 结果与实际观察 |
|---|---|
| C01 | PASS：2024-02-29 合法、2026-02-30 不入月；跨年月份金额分别 12345/100；重复 id 拒绝；数字字符串体重 MA7 为 66250，并核严格出口资格。 |
| C02 | PASS：损坏 todo 源不调用修改回调、不写盘、raw exact、拒绝导出；同一读取链改为合法旧裸数组后可恢复。 |
| C03 | PASS：合并扫描真实注入首写失败 hit=1；同步预览无共享变更，普通/终局两类位均恢复；故意抛错的完成回调被隔离，下一阈值写成功且 items 仍为原值。 |
| C04 | PASS：导出新读处于 initializing 时普通阈值动作按原准入规则拒绝；导出结束后再次操作保存为 15。分类为已观察边界，不是新增缺陷。 |

原件：[probe.cjs](./test15-round-1-correct-probe.cjs)、[probe.json](./test15-round-1-correct-probe.json)、[probe.stderr.log](./test15-round-1-correct-probe.stderr.log)。stderr 的 `storageWriteFailed`、`internalCommitFailed`、`scanCallbackFailed` 是明确注入的负控，不是隐藏未处理的测试失败。以上属于本席实际 Node 执行，**不是原生小程序、真机或 GUI 验证**。

### 4.2 本席独立解析及有限读图

- 对 `E/qa-data-g2-{scan,finals}-{failed,second-write,cold-read}.json` 逐阶段比对原始字段：scan 原 alerted 为空、ackAt/handledAt 为 null；finals 原 alerted=E、ackAt=123、handledAt=null。两组 items 均完整保留，只有第二阶段阈值成功成为 15 并冷读维持。
- 对账目未知日期失败、冷读及成功详情的底层数组作字段差异核对，确认不是靠计数相等宣称保全：失败/冷读 exact；成功唯一目标仅 date `not-a-date`→`2026-11-20`、edited false→true，其余字段及旁账/顺序保持。
- 核读 QA 原生边界 JSON，包括 settings 同页三次主库读取、真实 clipboard payload/零业务写，以及四批图片实际产品原路径；未将 QA 摘要 check 文件作为唯一证据。
- 本席实际查看 `qa-fields-ledger-unknown.png`、`mini-fields-prototype-ledger-unknown.png`、`qa-images-watermark-tile-1.jpg`、`qa-images-watermark-tile-control-ui.png` 四张图。可见未知组与月摘要分离，平铺选项及多行斜向错位成品成立。该有限目视不代表所有页面、所有状态或全部截图已对照；QA 已记录的既有金额负号/布局差异未被本批改动引入，本席未扩大为新问题。
- 数据/字段/图片的原生执行主体是 QA；本席沿其记录及底层原件核证，没有接管 GUI/IDE 或重新执行原生动作。字段最终 CSS 单位微调后的新原生截图未运行，保留 QA 的静态等效与既有截图复用边界。

## 5. 新问题清单

| 分级 | 数量 | 结论 |
|---|---:|---|
| 🔴 阻塞 | 0 | 在冻结差异及已检查可达影响中，没有确认违反源 AC/当前 IF 的新反例。 |
| 🟡 建议 | 0 | 没有将技术偏好、未要求的额外产物或已明确的平台待验擅自新增为修改要求。 |
| 💭 提示 | 0 个新增 R-ID | 方法和平台限制集中记录于第 7 节；其为结论范围，不重复建新问题。 |

本节不把“未运行”写成通过；没有用零新增问题替代尚未完成的其他维度审查和评审官裁定。

## 6. 独立发现完成后的旧项技术复核

本节为读取本维旧项摘录后的定向技术复核，**不是盲审发现阶段**。修复基线与第 1 节相同。PASS 仅说明 TEST15 对旧条目涉及路径的影响核对通过、可以保留其既有已签范围，不重写原历史报告或声称旧平台限制已解除。

| 旧 AD / 本次状态 | 当前影响与证据 | 保留边界 |
|---|---|---|
| AD003 / PASS | 日期/单位/会话全清逻辑未被 note、导航变更改写；`E/qa-data-impact-attempt1.log:152,159,165,171` 的测试 25–28 核取消/失败/待办清理/全清；`E/qa-fields-impact.tap:439,446,452,458` 的测试 72–75 核 intent clear。 | 仅当前影响及受控会话证据；不代签真实 AI。 |
| AD004 / PASS | 新字段校验之前仍先核旧集合错误；`E/qa-data-impact-attempt1.log:212,218` 测试 34/35 保留各消费者真实重试新读，健康邻卡及坏源保全；本轮新增字段分支另见第 2 节。 | 保留受控路由与历史视觉边界。 |
| AD005 / PASS | todo 本批改变 readFailed 路径，成功提交发布/撤销时序保持；`E/qa-data-impact-attempt1.log:311,317,323` 测试 50–52 覆盖完成/撤销/取消完成在 held commit 前后的分组、计数、重复子项；实际 `review-cr3-state.test.js` 断言已核。 | 失败拒写和合法源真实故障分开，不把 readFailed 的零写当提交回滚正证。 |
| AD006 / PASS | 撤销/定位代码未被本批改写；`E/qa-data-impact-attempt1.log:224,230` 测试 36/37 保留跨午夜、4999/5000ms 边界、仅目标行定位及旁行不受影响。 | 定位仍为受控布局滚动请求证据，不新增真机声明。 |
| AD007 / PASS | 解码时重选/取消/卸载资格未被格号透传改变；`E/qa-images-impact.tap:831,837,1023,1053` 测试 139/140/171/176 保留旧图可继续、替换/迟到/卸载对照。 | Canvas 时序与相册出口仍按实际证据类型区分。 |
| AD008 / PASS | 拼图调用未传 gridIndex，仍使用通用工作目标；计划、宽度、顺序不变。`E/qa-images-impact.tap:909,915` 的 8000/8001 边界及 `:1029,1035,1041` 的首图删除/重排/显式宽度正控通过。 | 未把历史作者真实成品重新标成本席原生执行。 |
| AD009 / R-C-009 / PASS（限定路径） | 新 grid 后缀仍沿官方 saveFile 移动和 finally release；本轮真实 hold/unload/cold 原件证明在途可读、回调后删除、源图保留及新旧命名清理兼容。 | 仍仅 SDK 3.18.0 已运行的官方移动路径；无 saveFile 能力版本的物理回收时点与配额为 NOT-RUN；系统相册最终文件名未验证。 |
| AD018 / PASS（本批影响） | 未改变单位选中/自绘键语义；saving 禁用与源 AC 一致，字段 QA 及 UX 工程门槛为本批支持。固定宽 88px 的按钮将 min-width 88rpx 改 44px，为等效下限且不改变绑定。 | 最终 CSS 新原生编译/截图 NOT-RUN，使用明确的等效与原证据复用；真机输入法、系统读屏和既有未验焦点不扩大结论。 |
| AD016 / AD017 / BLOCKED（保留） | 当前材料仅证明本批适用子断言，没有提供关闭原完整问题所需的新证据。本席未将局部 PASS 写成这两项关闭。 | 保持原证据受阻状态，交评审官沿历史条件处理。 |

## 7. 未验证项及交接

- 全项目/③验收、其他审查维度、真实 AI 服务、真机系统相册最终命名与权限、无 saveFile 平台回收及配额，均不在本席已完成验证内。云后端、支付等没有本批新增实现，不能从本报告推断其通过。
- 本席未重跑完整工程门禁或全 661 mutation，也未占用 GUI/IDE。4 项隔离探针不能替代原生页面证据；QA 原生取证不能替代真机平台事实；静态 CSS 等效不能冒称新截图对照。
- Q-TR-001（合法 JSON 中 items 非数组的业务终态）继续未决；S1/OBS 留原队列；AD016/017 保持 BLOCKED；AD009、AD018 的平台/输入与视觉边界保持。
- 本席源码、正式测试、需求、契约和 QA 原件均只读，仅新增本报告及 `test15-round-1-correct-*` 自有证据。无 Git 写入、业务存储写入、GUI hook 或遗留后台任务。
- 结束共同基线仍匹配。回传主理人：**新增正确性阻塞 0；4 项本席 Node 探针 PASS；旧项按第 6 节的限定范围复核；请与 S/T 及 QA 证据合并裁定，勿据本报告扩大关闭范围。**
