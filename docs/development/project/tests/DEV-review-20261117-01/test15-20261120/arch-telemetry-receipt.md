# TEST15 AD020 统计公共字段有限契约解释回执

2026-11-20，架构师立得住 `/root/arch_test15_telemetry`。周期 `DEV-review-20261117-01 / TEST15`；来源 `AD-DEV-review-20261117-01-020 / R-TEST15-S-001`，关联 expiry-004 / TEST15-DATA-FIX-01。授权D-223，N=2含root，本席未再委派。遵循 `T-review-001-test15-telemetry-dispatch.md`、`test15-worklist-round-1.md` §2/3/7及正式verdict；本次是有限契约解释，未重开正式ARCHITECT升级，也不替原C/S、QA或评审官签认。

项目根 `/Users/LXH/claude/CC Helper`，包根 `/Users/LXH/.codex/skills/fused-mp-dev-team`。以下路径从项目根解析；E为本目录，R为 `docs/development/project/reviews/DEV-review-20261117-01`。实际读入包内concurrency、arch-grill、coding、documents、runtime、delivery、orchestration、baseline；磁盘包版本沿本次派发 `2026-11-19-evidence-closure-v1`，角色热加载版本unknown。没有新选型、持久状态、进程、控制协议或用户业务取舍。

## 1. 明确结论与源规则

**架构作者判断：S001呈现的是TEST15-DATA-FIX-01新引入的公共字段遗漏，当前track条件与源需求不一致。应恢复所有已登记普通事件的公共item_count，同时保留analytics_toggle完全不读items的修复。** 业务预期已明确，无需用户再选“是否给普通事件计数”。本席只修必要契约，生产实现未动；源码修复、QA与原C/S判断尚未执行，本回执不能关闭AD020。

| 依据 | 已核内容与解释 |
|---|---|
| `docs/requirements/expiry/prd.md:1393–1396` | 每事件统一session_id/device_id/item_count，唯一例外analytics_toggle。规则直接陈述，并非从当前代码反推。 |
| 同PRD:1362–1364、1319、1358–1360 | item_count均剔除demo:true；toggle唯一可旁路关闭开关，且唯一不带件数；先持久化成功后上报。开/关toggle均没有公共件数。 |
| 同PRD:1296、1298、1310、1379–1386、3266 | §12保留现有50事件底表；逐事件行列关键/业务参数，L1表为共享业务字段及枚举约束。voice_example_view写“无业务参数”，仍受公共字段规则约束。字段白名单纪律与公共字段是组合关系。 |
| `miniprogram/utils/core.js:991–1064`、`track.js:75–105` | TRACK_ALLOWED共50事件，只有home_view列item_count；全部事件均未列session_id/device_id，但track仍生成二者。故“行中未列”不能解释为完整payload禁报；其用途是事件名登记及过滤调用方业务props。保留字段不允许data覆盖。 |
| 模块规则 | weight PRD:166–182、ledger PRD:199–215仍禁止健康/财务明细、备注/识别原文等；它们列模块业务字段，不新增公共字段例外。expiry PRD:1296明确模块行的权威与共同底表。todo沿共同track；project PRD:151–153总览零新增事件、kit零埋点保持。 |
| 当前原型静态参照 | `prototype/index.html:2668/2699/2722`仍先生成公共件数再按omit删除；`prototype/core.js`与小程序core、TEST15初始core逐字节相同。原型仅用于佐证原两层约定，未把其“先算再删”缺陷作为待恢复实现，也未执行或修改原型。 |
| 隐私AC与授权 | expiry F05-AC04 / DoD51⑦ / DoD57；D-223允许修复及必要验证，不授权删改PRD。原S实际settings反例及原件只读保留；其安全维度结论不代C判断AC符合性。 |

冲突位置是旧TEST15任务契约§5“只有该事件允许件数且未omit”及同次track对`allow.indexOf('item_count')`的解释。它把“业务props表”误当“公共字段表”。契约应服从源PRD；无有效需求决定授权把普通事件公共件数改为可选。Q-TR-001等原待决与此无关，保持原状态。

## 2. 初始到本批差异及旧AD根因

完整最小源码差异在 [arch-telemetry-track-initial-to-review.patch](arch-telemetry-track-initial-to-review.patch)，取自E/before真实初始字节与本次共同review版本，未使用整个HEAD脏diff。初始track:78–86先给所有事件生成item_count，再按omit删除；TEST15改为只有逐事件白名单包含item_count才计算。前者在关闭时先访问坏items而抛错；后者修复关闭访问，却同时让48个普通事件合法payload不再带件数。core事件表没有改变，普通事件公共字段过滤保护也没有改变。

原S的 `R/test15-round-1-security-count-probe.cjs/.json` 已实际经真实settings.onTapThreshold、真实持久化/track和异步受控wx边界证明：阈值7→15持久成功，threshold_change发出但无item_count；同源home_view为1、关闭toggle仅三字段。本席读取并核对这些原件，没有重新执行探针或冒称一次新运行。

| 对象 | 原根因 / 本次关系 | 技术分类边界 |
|---|---|---|
| AD010 / R-SEC-06 | 关闭排队时清空过早捕获同意；CR3方案在队列排空后从同一持久主库捕获授权及清前count。现`consentedClearCount+clearAll`与TEST15初始对应段exact。 | S001没有改该时点、授权判据、一次性消费或恢复不补报。data_clear也是受影响普通事件，但缺的是公共item_count，不是原清前count或授权重新泄出。 |
| AD013 / R-SEC-05 | 原开启状态早于持久化发布；修正用grantAnalytics在保存success后发布true。现grantAnalytics成功发布段与初始exact，settings.toggle调用也沿同一成功分支。 | S001在已持久同意的合法库即可出现，无须开启hold/fail窗口；不是已观察到原授权时序再次失效。 |
| expiry-004 / DATA-FIX-01 | 初始toggle在omit删除前访问mixed/null items，关闭成功后报告/渲染链抛错；本批改共有payload的求值条件。 | **S001是该次修复新引入的关联公共字段回归**，不是历史普通事件已无件数，也不是与本批无关的新功能；闭环必须处理。 |

对应源段哈希与exact结果见 [arch-telemetry-source-evidence.json](arch-telemetry-source-evidence.json)。这是作者技术归因，不是独立审查。原CR/ARCHITECT及DATA-FIX-01记录不重置、不追加作者自造轮次；root在原C收到S反例后作出有效符合性/影响判断，再按原账结算该attempt和下一层。新编号、不同直接根因或D-223持续授权均不自动产生两次新额度，也不据共享track文件直接断言旧AD010时序方案再次失败。

## 3. 同因影响范围与最小实现

静态枚举50个登记事件、61个生产页面调用点，所有登记事件均有调用。详见 [arch-telemetry-events.json](arch-telemetry-events.json)，逐事件含core位置、字段表、页面位置及预期公共字段。它是源代码影响清单，不是61个动作已运行的证明。

| 分组 | 受影响事件 |
|---|---|
| expiry/common 20 | filter_tap、filter_clear、bell_click、alert_center_view、ack_item、ack_all、add_start、add_success、add_fail、voice_example_view、voice_record、voice_result、ocr_result、detail_view、item_delete、category_create、threshold_change、notify_toggle、data_export、data_clear |
| weight 9 | weight_home_view、weight_record_create、weight_record_edit、weight_record_delete、weight_stats_view、weight_target_set、weight_voice_example_view、weight_voice_record、weight_voice_result |
| ledger 9 | ledger_home_view、ledger_entry_create、ledger_entry_edit、ledger_entry_delete、ledger_voice_example_view、ledger_voice_record、ledger_voice_result、ledger_image_result、ledger_stats_view |
| todo 10 | todo_home_view、todo_task_create、todo_task_edit、todo_task_delete、todo_task_complete、todo_task_undo、todo_voice_example_view、todo_voice_record、todo_voice_result、todo_export |
| 原正控 / 例外 | home_view仍有件数；analytics_toggle继续无件数。两者均须随共享逻辑回归。 |

最小实现由mini负责 `miniprogram/utils/track.js`：保原读取/同意/deviceId/登记事件检查，生成session/device后根据**事件是否为analytics_toggle**决定是否计算公共件数；对普通事件从当前合法items计算非demo数。继续对调用方data跳过session_id/device_id/item_count，然后按core业务字段和枚举表过滤。toggle在任何items读取之前排除，保留现settings成功分支的force/omit标记；普通事件不能用omit参数新增第二例外。无需改任何业务handler、core共享表/原型/依赖或存储协议。

不能只在threshold handler补件数（data保留字段本就不可覆盖，其他47事件仍错），不能逐项给业务表补公共字段（继续混淆同一责任，且扩大共享表/两端改动），不能退回先算后删（重现expiry-004）。不为此新增统计service/helper、事件注册表副本、读状态、持久键或schema验证器。合法items采用原非demo计数语义；坏普通items的过滤/伪零/跳过上报策略不在本次新定，原关闭坏源保证必须保持。

`data_clear.count`是旧AD010从清前已同意持久源取得的业务计数；公共item_count描述事件发出时当前items，清空成功的当前库可为0。二者不能混用，不能用此次修复重算或从新默认analytics推导清前授权。weight.entry_count / todo.task_count / ledger.entry_count同样不替代公共item_count，不报体重值/金额/标题/备注/日期/识别原文或密钥。

## 4. 实施、验证与退出边界

最早可运行结果是已同意合法库中，真实settings阈值保存成功→本地reportEvent边界收到正确公共件数→关闭统计仍只有三字段且UI完成。本批复用现有主队列、track与 `miniprogram/tests` harness。源码唯一写入者mini；正式测试/证据唯一写入者QA；root维护集成、基线、Git与角色路由，原C/S/T维护各自专业结论。当前无前端布局或视觉变化，不新造视觉基线。

| 必需目标 | 最小方法与期望 |
|---|---|
| 原S反例与正控 | QA用实际settings handler+真实storage/track、异步受控wx IO，合法非demo1+demo一组及非demo0（demo-only）一组，保存阈值持久成功后恰1个threshold_change，分别item_count=1/0，session/device有效且from/to正确；可将合法空数组0作为同组低成本边界。不得仅直调track代替这一页面链。 |
| 全部同因普通事件 | 现有49个普通登记名可用一个参数化共享入口用例覆盖，不重跑49条GUI；统一独立期望三公共字段和非demo计数，保留业务字段/枚举过滤。至少用恶意props尝试覆盖session/device/item_count，覆盖home_view这一表中显式有item_count的事件；值仍来自track，空业务参数事件同样有公共件数。允许用登记表枚举名称，不能由“字段表有没有item_count”推导期望。 |
| toggle原保证 | 沿DATA-C04/expiry004用例：mixed坏源成功关闭恰1三字段；items getter抛错且访问次数0；恶意props不增件数或改保留字段；fail/hold0；reportEvent抛错不阻UI/成功持久化。开启toggle同样无件数，不因忘传omit而访问items。 |
| AD013同意 | 沿原同一普通事件开启hold/失败/成功为0/0/1，再关闭普通事件0；此处成功事件还须含公共件数，确认补件数未旁路原门控。force不用于普通事件修复。 |
| AD010清空 | 复用既有定向用例核关闭先排队→清空0，持久同意成功恰1，取消/失败/未知/恢复0；原清前count（含0正控）保持，并核合法清后当前公共item_count。无需新建清空协议或真实外发。 |
| 工程与证据 | mini交准确源码diff/基线与自查；QA只改实际缺测/期望、给红→绿及受影响模块回归；T核新增断言和独立期望。根据实际track改动选择工程门槛；本次文档解释不要求重跑六闸、完整GUI或661实际变异。 |

所有payload观察在本地合成reportEvent边界完成，不需真实远端收件/凭据。受控IO仅替换平台外部边界，页面handler/队列/storage/track使用生产模块；不得把无网络需求写成真实统计后台验收PASS。已有原生关闭截图/状态事实保留，能否复用由QA按后续准确diff说明，必要原维度认可；本席不重签旧运行。

原隐私结论和数据保证继续成立为**修复的约束**，不是本席已跑后的新PASS：关闭唯一三字段，任何items访问为0；未持久开启不发普通事件；失败不上报、未知读/维护/deviceId未就绪不旁路；无业务正文、密钥或损坏原文；恢复不补报。平台风险文件存在，沿expiry F05及OF13/reportEvent既有边界；本批不改平台API/权限，不需新平台选型或后台动作，仍交S复核适用性。

无schema/数据迁移、兼容窗口或新介质需求。契约前字节已保留；后续代码恢复只处理本次track差异，不回退整项目或清空用户数据。若补公共字段导致toggle读取items、失败/hold外发或现门控失效，即停止该修复送验并保留证据，不通过删需求/伪零规避。后续由mini在原源码范围前向修正，QA再验；本席不另给轮次。

本席退出条件为一次完整解释、必要契约修订、前字节/diff/精确基线与资源回执齐备。**已满足本项架构出口；AD020整体未关闭。** 下一步root先交原C对当前S反例及本解释定向判断；确认需实现后由mini/QA执行，再按实际增量交C/S/T和评审官。没有新的用户业务待决；是否沿已用升级进入后续用户决策由root按有效C结论和原账处理，不由作者代裁。

## 5. 实际契约修改与证据适用

| 文档 | 本次变化与理由 |
|---|---|
| `docs/development/project/tasks/T-review-001-test15-contract.md` v1.1→**v1.2** | §5撤回“逐事件允许才计算”的错误条件，明确公共字段/业务props层、toggle唯一例外、最小影响与验证；更新当前头部与将v1.1回执标历史，防止旧PASS被当作AD020已判。 |
| `docs/development/project/architecture.md` v2.2→**v2.3** | §3.8原“先识别白名单/omit再决定”需同义纠正，避免保留含混指导；同步当前任务版本和AD020待实施状态。§3.9 IF01～09全部未变。 |
| `docs/development/project/data-model.md` **v2.1保留exact** | 无持久字段/键/schema或状态流转变化；其toggle三字段规则与本次一致。所引architecture v2.2 §3.9与v2.3逐字一致，无需仅为版本号改模型。 |

精确差异 [arch-telemetry-contract.patch](arch-telemetry-contract.patch)；三稿修前字节在 `arch-telemetry-before/docs/development/project/`（包括未改模型的核验副本）。只实际改两份契约，未改需求、35生产、10正式测试、工具、QA/S原件、③或Git暂存。

受影响旧证据：旧contract v1.1和architecture v2.2关于普通事件件数的解释由本版替代；旧C首审未收到S001的零发现不能证明本次符合。expiry004旧关闭原反例通过事实、AD010/013原限定PASS、其他14BUG和工程结果均留在原版本；后续公共track源码变化后，相关关闭/同意/计数义务需适用回归与原维度复核。无关UI/存储/图片等证据不因本次两份文档变更自动失效。未编辑其原始报告或原裁定。

## 6. 基线、可复核命令与资源回执

初始共同manifest `E/test15-review-baseline.json`：**1155/1155 exact**，aggregate `eb65b56a150d6447f6829852bab20a668c65f25898e6445fa5d0c35e99669808`；manifest自身SHA-256 `c6b8472b76e82a3968b1b7f3fbc6cba4a92256d162bc3f97d2c88489e68332c4`。首验及Git索引/HEAD见 [arch-telemetry-baseline-begin.json](arch-telemetry-baseline-begin.json)，共同manifest原件未覆盖。

两份契约改后沿**同一显式1155文件清单**生成 `E/arch-telemetry-input-baseline.json`，aggregate **`460f1d766f3fb8fd8f2dd159ce49e5badd4b5325d56f6c133db125d24eabbb05`**。相对原清单只有architecture和TEST15 contract为预期变化，另1153输入（含模型、35生产、10测试和工具）exact；末验与Git暂存exact结果见 `E/arch-telemetry-baseline-end.json`。新增本席产物另列 `arch-telemetry-artifact-files.json` / `arch-telemetry-artifact-baseline.json`，不混入原QA证据或覆盖旧manifest。

```sh
python3 /Users/LXH/.codex/skills/fused-mp-dev-team/scripts/baseline_manifest.py --root '/Users/LXH/claude/CC Helper' --verify docs/development/project/tests/DEV-review-20261117-01/test15-20261120/arch-telemetry-input-baseline.json
python3 /Users/LXH/.codex/skills/fused-mp-dev-team/scripts/baseline_manifest.py --root '/Users/LXH/claude/CC Helper' --verify docs/development/project/tests/DEV-review-20261117-01/test15-20261120/arch-telemetry-artifact-baseline.json
```

末验须将原manifest的两处变化报告为**预期契约变化**，不能报原1155仍全exact；新manifest逐文件一致也只证明内容完整，不证明修复业务通过。机械核验/UTF-8/diff核对已执行；源码实现、正式测试、GUI、真实外发均NOT-RUN（本席范围不包含）。

所有本席读取/写文/摘要命令均前台结束；未启动测试、变异、服务、后台子进程或新子席，未取得GUI/微信CLI/SDK控制权，无业务写、未决弹窗、在途写或未知副作用，无需向下游转交运行资源。既有IDE/9420未操作、未重新采样，不从旧释放记录推断当前状态。本席停止契约写入并结束；原C及后续mini/QA由root消费此回执后串行派发。
