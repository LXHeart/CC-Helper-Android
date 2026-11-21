# TEST15 AD020 · 正确性定向技术复核（当前反例接入）

2026-11-20，挑得细 `/root/correct_test15`；cycle-id `DEV-review-20261117-01`；对象 `AD-DEV-review-20261117-01-020 / R-TEST15-S-001`；关联 `E2E-BUG-expiry-004 / TEST15-DATA-FIX-01`。D-223 持续，N=2 含 root，无再委派。只评不改；本次已知反例后的定向技术复核，不是新一轮盲审，也不是修后验收。

**当前生产符合性：FAIL。S 的 settings 反例违反已确认普通事件公共字段规则，且是 DATA-FIX-01 同次 track 修复引入的关联回归；建议 AD020 采纳为 🔴阻塞，须修正源码。** architecture v2.3 / task v1.2 对公共字段及 toggle 唯一例外的澄清符合源 PRD，契约符合性 PASS。AD010/013 的原授权时序根因没有被本次反例证明再次失效：旧关键源段与 TEST15 初始 exact，本席实际执行其 5 个定向用例均 PASS。此根因区分不产生新修复额度，root 仍按原周期、原 attempt 及已用升级层结算。

原 expiry-004 关闭事件反例的既有 PASS 和其他 14 BUG 闭环不撤销；但原 C 首审“本批未发现新增阻塞”不能继续作为 AD020 或 expiry-004 整体闭环依据。本报告提供新增反例后的独立判断，不覆写原报告和失败历史。

## 1. 输入、隔离与基线

项目根 `/Users/LXH/claude/CC Helper`。`E` 为 `docs/development/project/tests/DEV-review-20261117-01/test15-20261120`；`R` 为本目录。

按 root 定向派发，已读 `R/test15-worklist-round-1.md` §2/3/7、`test15-verdict-round-1.md`、S 报告 §4 及其 count-probe 源码/JSON，全文读取 `E/arch-telemetry-receipt.md`，核对其 contract.patch、track-initial-to-review.patch、source-evidence.json、events.json。作者解释作为待核事实；判断另以源规则、实际源码、独立运行及必要旧原维度证据作支撑。未与其他成员直连，未重开全代码发现。共享目录仅为指令隔离，本席不是唯一工作者。

当前共同 manifest 为 `E/arch-telemetry-input-baseline.json`：同一显式 **1155 文件**，aggregate **`460f1d766f3fb8fd8f2dd159ce49e5badd4b5325d56f6c133db125d24eabbb05`**。首验 `ok:true / changed_files:[]`。本席另直接比较新旧 manifest 条目：文件路径集合相同，仅 `docs/development/project/architecture.md` 和 `docs/development/project/tasks/T-review-001-test15-contract.md` 为预期契约变化；另外 1153 条目相同。**不声称原 eb65 manifest 仍全部 exact。**

- architecture v2.3、TEST15 contract v1.2；data-model v2.1 未变。IF-project-01～09 未新增版本，变化是统计公共字段解释。
- 生产 35 文件仍 `b6c7aa7a147f76577b5704b3c7352c11c0fc1220eb482ad6ef47ccae006e79cd`；正式测试 10 文件仍 `d52836ab5097e6c8b0663a518512e066c4210c038d19f6e246055d8509a76d4e`；工具仍 `ef3536a86c47a150344ec4a629a81189af4a9e0c9c1ac3e0303d17fc3f54d4ff`。
- 源需求版本沿原 TEST15：project/expiry/ledger/weight `2026-11-16-4`，todo/kit `2026-11-06-3`。本次未变更源需求或增加后台验收要求。
- 磁盘包 `/Users/LXH/.codex/skills/fused-mp-dev-team`，版本 `2026-11-19-evidence-closure-v1`；角色实际热加载版本 unknown。沿 review 的已知问题复核、基线规范及 orchestration 的同次修复/关联回归规则，不另行分配轮次。

## 2. 源要求及契约解释的独立判断

| 源证据 | 本席判断 |
|---|---|
| `docs/requirements/expiry/prd.md:1393`：每事件统一 session_id/device_id/item_count；`:1395`：唯一例外 analytics_toggle | 普通事件件数是必需公共字段。字段缺失即违反已确认源规则，不能因未泄露额外信息降为可选优化。threshold_change 位于同 PRD `:1317`，真实事件存在且业务字段为 from/to。 |
| 同 PRD `:1362` 排除 demo:true；`:1298` 表头为“关键参数”；`:1310` voice_example_view 为“无业务参数” | 公共件数按当前非 demo 物品数计算，合法零件为 0；“无业务参数”不取消公共字段。业务表与公共字段规则需共同适用。 |
| 同 PRD `:1319,1358` toggle 唯一旁路、先持久成功再报；`:1395` 件数唯一例外 | toggle 开/关均无 item_count，且必须在任何 items 求值前排除；恢复普通字段不能撤回关闭坏源保护。原源规则已明确，无新增用户业务选择。 |
| 同 PRD `:1379` 共用字段/枚举表；`miniprogram/utils/core.js:991` 登记表；`track.js:78,90` 自动生成并阻止覆盖公共字段 | 表中也未逐项列 session_id/device_id，而当前公共层一直生成二者。不能用“本行未列 item_count”推导该公共字段禁报。调用方业务 props 过滤和公共字段生成是不同责任。 |
| weight PRD `:166` 与 ledger PRD `:199` 的模块事件表、隐私限制 | 模块业务字段表没有提出另一个公共件数例外；恢复当前物品数不等于上报体重/金额/备注/原文，也不能用 entry_count/task_count 替换 item_count。kit 零事件、总览零新增事件维持。 |

因此，architecture §3.8 v2.3 和 TEST15 §5 v1.2 将普通事件必带公共字段、toggle 唯一例外、保留字段不可由 data 覆盖明确分开，**符合源需求，PASS**。旧“事件允许件数且未 omit”如解释为查询逐事件业务表，会与源规则直接冲突；当前修订是纠正这种解释，未授权删需求。生产代码仍未据此修正，不能用契约 PASS 替代生产 PASS。

## 3. 当前反例、级别与本批归属

### AD020 / R-TEST15-S-001（保留来源，不重复生成 R-ID）

- **位置**：`miniprogram/utils/track.js:83` 条件 `!o.omitItemCount && allow.indexOf("item_count") >= 0`；`core.js:1014` 的 threshold_change 只列 from/to。`settings/index.wxml:56` 绑定 `onTapThreshold`，`settings/index.js:418` 进入真实主库 commit/save，`:430` 成功后调用真实 track。
- **现象**：已持久 analytics=true、deviceId 就绪、合法 items。真实 settings handler 将阈值 7→15 成功持久，实际 `reportEvent` 边界恰一条 threshold_change，仅 session_id/device_id/from/to，没有 item_count。非 demo 1+demo 1 应报 1，demo-only 应报 0，两组均缺失。
- **依据/影响**：违反 PRD §12:1393/1395 的公共字段契约及本次 v1.2 澄清。业务事件计数仍可能增加，但件数维度缺失；按 PRD `:1394` 的统计用途，不能以“事件发出”视为完整正确。未据此推定实际远端指标已受损，也没有实际外泄证据。
- **修正级别**：正确性/契约 **🔴阻塞，当前 FAIL**，建议评审官将 AD020 从 DISPUTE 转为采纳-阻塞/待修。不是资料尚缺的 BLOCKED，也不是只改报告能消除的问题；原 expiry-004 的 P2 优先级不因颜色自行改写。
- **同次修复归属**：`E/before/miniprogram/utils/track.js` 与当前精确差异仅在这一公共字段求值片段；初始对普通事件生成公共 count，再为 toggle 按 omit 删除。本批为避免 toggle 访问坏 items，改用业务表许可作为求值条件，因而新增普通事件漏字段。core 初始与当前逐字节相同。是 **TEST15-DATA-FIX-01 / expiry-004 的关联回归**，不是无关新功能或原先就缺字段。

本席独立复现原件为 [probe.cjs](./test15-ad020-correct-intake-probe.cjs)、[probe.json](./test15-ad020-correct-intake-probe.json)。Node v22.22.3，2026-11-20 **12:56:00 +08:00**；exit 0 表示反例按预期被复现，JSON 明确记录 `currentProductionStatus: FAIL`，不能把进程 exit 0 写成产品通过。

| 实际运行 | 本席独立观察 |
|---|---|
| 当前生产 settings + storage + track，异步受控 wx IO，两种合法样本 | 两组阈值都真实持久为 15、items 原值不变、事件恰 1、from/to=7/15；应为 1/0 的 item_count 均 ABSENT。该链不替身页面、保存队列或 track。 |
| home_view 与关闭正控 | 同源 home_view 的件数分别为 1/0，恶意 data 不能覆盖件数/device/session；关闭 handler 持久 false，toggle 恰三字段；随后普通事件被关闸、调用数 0。证明反例不是桩未命中或统计整体关闭。 |
| 当前共享入口遍历 49 普通登记名 | 所有事件均实际到本地 reportEvent 边界；独立预期来自 PRD 和夹具非 demo 数 1，不从 ALLOWED 的 item_count 判断反推。**48 缺字段，仅 home_view 有 1**。保留字段和 note 注入仍被挡。此为共享入口执行，不是 49 个页面动作运行。 |
| TEST15 初始 track 字节在内存隔离加载，使用同一当前依赖/合法夹具 | 49/49 普通事件均带 1，支持将变化归因到 track 片段。没有回退磁盘源码；这不是历史整包重跑，也不证明初始 toggle 坏源已正确。 |

运行命令：

```sh
node docs/development/project/reviews/DEV-review-20261117-01/test15-ad020-correct-intake-probe.cjs \
  > docs/development/project/reviews/DEV-review-20261117-01/test15-ad020-correct-intake-probe.json \
  2> docs/development/project/reviews/DEV-review-20261117-01/test15-ad020-correct-intake-probe.stderr.log
```

## 4. 同因边界与最小可验证修复

已独立核 core 注册名及 `arch-telemetry-events.json` 全部 61 个定位行确有对应生产事件调用；共同入口运行又验证了 49 普通事件的实际字段差异。静态调用点核验不等于运行全部页面动作。完整受影响名称保存在本席 probe JSON，按模块为：

| 组 | 缺字段事件数 | 代表调用/边界 |
|---|---:|---|
| expiry/common | 20 | threshold_change、notify_toggle、data_export、data_clear、空业务参数 voice_example_view 等 |
| weight | 9 | weight_home_view、record create/edit/delete、stats/target、语音事件；不涉及体重数值上报 |
| ledger | 9 | ledger_home_view、entry create/edit/delete、stats、识别事件；不涉及金额上报 |
| todo | 10 | todo_home_view、task create/edit/delete/complete/undo、export、语音事件；不涉及标题/备注 |
| 正控/唯一例外 | 2（非新增缺陷） | home_view 当前带件数；analytics_toggle 当前不带件数，恢复后都必须维持原规则 |

**最小源码方向**：在 track 公共构造层按事件身份排除 analytics_toggle，其余已登记且通过原读取/同意/deviceId 门控的普通事件生成非 demo 公共件数；继续保留业务字段/枚举过滤和保留字段防覆盖。只修 threshold handler 不足，data 中补件数还会被保留字段规则丢弃；退回先算后删会重现 expiry-004。不需要新增事件、持久键、schema、后台接口或独立统计设施。正常 items 的既有语义恢复即可，不借此新定损坏普通 items 的过滤/伪零策略。

一次性给出本次修后最小可验证要求，供 mini/QA 及 C/S/T 消费：

1. **原可达反例转绿**：真实 settings handler + 生产 storage/track + 异步外部 IO，非 demo 1+demo 一组、demo-only 0 一组，持久阈值后恰一次 threshold_change，from/to、session/device、数字 item_count=1/0 正确。纯 track 直调不能替代这条页面接线。
2. **共享普通字段**：49 普通事件参数化一次覆盖，期望源自 PRD；包含 home_view、无业务字段事件、至少一例非法业务枚举过滤与调用方保留字段覆盖尝试。普通 omit 标记不能新增例外；无需逐事件 GUI 重跑。
3. **原关闭保证**：复用并适用回归 DATA-C04：mixed/null items 关闭成功恰三字段、禁止 items getter 且访问 0、开启 toggle 同样不读件数、hold/失败零事件、reportEvent 抛错不阻 UI/持久结果。补公共字段必须保住 expiry-004 原反例 PASS。
4. **AD013/AD010 的门控与计数正控**：开启 hold/失败/成功普通事件仍 0/0/1，关闭后 0，成功 payload 增核公共件数；清空仍依排空后的清前持久授权取业务 count，取消/失败/未知/恢复不补报，原含 0 件正控保留，并另核清后公共 item_count。`data_clear.count` 与当前 items 的 item_count 不是同一取值时点，不得混用。
5. **修复证据**：mini 准确源码 diff/基线、QA 目标红→绿及受影响回归、T 对新增/变更断言的独立期望与方法判断，再由 C/S 定向核修后结果；工程检查按实际 track 差异选取。当前没有理由为本项重跑六闸、全 GUI 或 661 实际变异，更不需要远端收件/真实凭据来判断本地 payload 契约。

## 5. 与旧 AD010/013 的关系

本席读取的是原有效判据及原维度证据：`T-review-001-cr3-contract.md:13`、`R/recheck-1-security.md` 的 R-SEC-06/AD013 段、`R/recheck-3-security.md:9,31`，并核实际生产和测试断言。没有仅凭共用 track/storage 文件认定旧方案再败。

| 旧项 | 原根因与当前证据 | 本次判断 |
|---|---|---|
| AD010 / R-SEC-06 | 原问题为清空在排队关闭落盘前捕获旧授权。现 `storage.js:745,753,773,807` 在维护排空后从旧持久快照同取授权与业务 count，成功结果才一次性带出；`settings/index.js:527` 消费。本席独立比对 consentedClearCount+clearAll 代码体与 TEST15 初始 exact。 | **原授权时序问题未复发**。本席重跑 disable/add items/zero/unknown 四模式 PASS：关闭先完成为 0、持久同意 counts=2/0、未知为 0，恢复不增加事件。data_clear 此次缺公共 item_count 仍属于 AD020，不能因旧业务 count 用例通过而忽略。 |
| AD013 / R-SEC-05 | 原问题为开启同意先于落盘发布。现 `storage.js:442,448` 只在 success 发布 true，`settings/index.js:353` 仍按 grantAnalytics 保存。相应 grantAnalytics 成功发布片段与 TEST15 初始 exact。 | **原开启时序问题未复发**。本席重跑同一 ledger 页 onShow，在开启 held/失败/成功阶段为 0/0/1，随后关闭普通事件 0，PASS。该旧用例只核发送资格/时序，不足以证明成功普通事件含公共件数；后者已由本次反例判 FAIL。 |

独立运行：

```sh
node --test --test-name-pattern='CR1 AD013 ordinary ledger onShow|CR3 AD010 counts from durable consent' \
  miniprogram/tests/review-cr1-session.test.js miniprogram/tests/review-cr3-state.test.js \
  > docs/development/project/reviews/DEV-review-20261117-01/test15-ad020-correct-intake-consent.tap \
  2> docs/development/project/reviews/DEV-review-20261117-01/test15-ad020-correct-intake-consent.stderr.log
```

结果 **5/5 PASS，exit 0**，原件 [consent.tap](./test15-ad020-correct-intake-consent.tap)。`storageWriteFailed` 是 AD013 必需失败注入，日志保留，stderr 为空。本席没有把这五例扩成旧整套或安全维度重新签认。源码 exact 结果在本席 probe JSON；AD010 本席截取为该两函数至下一备份注释前，边界与架构 source-evidence 的“至下一 function”不同，故片段摘要不同不构成基线争议，两者各自 initial/current exact。

**技术归因结论**：S001 在统计已合法持久开启、没有清空或开启在途时也必现；必要原因是公共字段许可误用，不是 AD010/013 的授权捕获/发布时点。它属于 expiry-004 同次改动的关联新阻塞。不同直接根因不等于可重开周期或另获两轮；本次有效 FAIL 足以供 root 按 `TEST15-DATA-FIX-01` 原账登记送验后关联回归并结算后续层级，不需等 mini 改完才承认当前失败。是否触发原已用升级层的下一步，由 root 结合原账执行，本席不分配或重置额度。

## 6. 状态、限制与资源交接

| 对象 | 本次状态 |
|---|---|
| AD020 当前普通事件生产符合性 | **FAIL / 已确认源码关联回归 / 建议采纳-阻塞**，待 mini 修正 |
| architecture v2.3 / task v1.2 源规则符合性 | **PASS（静态契约复核）**，不等于实现已修 |
| expiry-004 原关闭反例 | **原限定 PASS 保留**；本项整体不能闭环，原因明确为 AD020 FAIL |
| AD010/013 原时序相关五例 | **PASS（本席当前定向 Node 执行）**，不声称旧全部场景重新执行 |
| 修后生产/新增正式测试/修后 QA | **NOT-RUN**，尚未实施，不提前判 PASS |

首末核验命令均为：

```sh
python3 /Users/LXH/.codex/skills/fused-mp-dev-team/scripts/baseline_manifest.py \
  --root '/Users/LXH/claude/CC Helper' \
  --verify docs/development/project/tests/DEV-review-20261117-01/test15-20261120/arch-telemetry-input-baseline.json
```

末验原件 [baseline-end.json](./test15-ad020-correct-intake-baseline-end.json)，`ok:true / changed_files:[]`，aggregate 与第 1 节一致。1155 是完整性池，本席仅按本项依赖定向阅读。

本次没有 GUI/IDE、真实 wx.reportEvent 外发、后台接收、真机或全门禁验证；本席原件为生产模块+外部边界合成 IO。未改源码、正式测试、需求、契约、原报告、QA/S 原件或 Git，只新增 `test15-ad020-correct-intake*` 自有报告/证据。所有命令已结束，无遗留进程、hook、业务数据写入或 GUI 控制权。AD016/017、Q-TR-001、S1/OBS、系统相册/真实 AI 等原范围保持，本次不新增其关闭条件。

本项有限接入判断已完成，可释放本席。后续按准确修后差异和适用 QA 再做 C 定向复核；当前不等待 mini，不重开三盲审。
