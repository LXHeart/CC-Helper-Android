# 批 11 测试有效性独立审查（测试有效性审查员「疑得深」）

- 日期：2026-11-28
- 审查范围：基线 `24a6b930` → 当前工作区的全部改动（`git diff 24a6b930 -- cc_helper_app`，27 文件）+ 4 个未跟踪新文件（alarm_tools_test / chat_empty_settle_test / expiry_category_manage_test / alarm_tools.dart）。
- 方法：只读代码 + diff 逐文件检视；未运行 flutter test/analyze/build（主理人门禁已过：analyze 0 / 1459 全绿 / format 0 / 守卫双绿 / release 0.2.0+10）。
- 审查视角：每条断言「删掉还过吗」、豁免映射是否真验证新行为、桩是否复现目标时序、门禁修正有无顺手放松、三处口径是否同源。

## 结论：**PASS（发现 3 条，全部 P3，无阻断项）**

五个审查重点逐一核验：

1. **金样本路由豁免（AD-034）——真验证，非绕过。** 见「核实通过」§1。
2. **S11-3 _FrameStreamLlm 桩——三分支各自被真钉住**；桩的「逐帧微任务」并非断言承重结构（P3-3 注释口径问题，不影响有效性）。
3. **零断言/弱断言扫描——未发现恒真断言或空转用例**；4 个新文件 + 3 个大改动测试文件断言密度健康（tests/expect 比与逐条目检均过）。
4. **两处门禁修正——均最小修正，无顺手放松**。见「核实通过」§3。
5. **S11-1 三处口径——同源一致，测试钉值不钉引用，漂移可检**。见「核实通过」§4。

---

## 逐条发现

### P3-1 · S11-4 详情页「设为系统闹钟」按钮的 UI 接线零测试覆盖

- 位置：`cc_helper_app/lib/data_center/module_detail_page.dart:330-360`（`_parseDueTimeParts` + `alarmPrefill` 组装 + gating）、`:1438-1441`（页脚按钮）。
- 证据：全测试目录检索「设为系统闹钟 / alarmPrefill / launchSystemAlarm / _parseDueTimeParts」，仅 `alarm_tools_test.dart` 命中工具与通道层；无任何 widget 测试钉住：
  - `_parseDueTimeParts` 的解析与守卫（`HH:mm` 正则、hour>23/minute>59 → null、脏时刻不出按钮）；
  - 按钮 gating（仅 todo 且 dueTime 可解析才出现；仅日期条目不出）；
  - prefill 组装（label = 待办标题、hour/minute 取自 dueTime）。
- 定性：**计划内缺口**——DISPATCH S11-4 对测试的承诺就是「工具参数校验单测 + 通道层 mock」，Kotlin 侧兜底校验无本地测试源集也已如实留档为门禁注意点（`alarm_tools_test.dart:19-20`）。但按钮链路属有逻辑的 UI 行为（错 prefill 会把错误时刻填进系统闹钟，靠用户确认兜底），目前只有代码审读承接。
- 建议：后续批次补一个 widget 级用例（有时刻条目出按钮且点击发起通道调用、仅日期条目不出、脏 dueTime 不出），或把 `_parseDueTimeParts` 的范围守卫改为复用 `parseAlarmLaunchArgs` 使其进入既有单测射程。

### P3-2 · chat_page 撤销窗常量是「无钉手工复本」，且常量 doc 注释残留 5s 旧口径

- 位置：`cc_helper_app/lib/chat/chat_page.dart:39-43`。
- 证据：`_undoWindow = Duration(seconds: 15)` 与命令层 `todoUndoMs = 15000` 是两份独立硬编码（未引用同源常量）；全测试目录无任何用例钉住 chat 侧该值（`result_card_test` 只钉文案，`card_action_routing_test` 只钉路由契约，都不碰置灰窗时长）。且常量的 doc 注释首行仍是「5 秒硬窗口（AD-032…0≤elapsed<5000ms」，AD-034 修订只写在下方行注释里。
- 后果：若 UI 侧回退 5s，命令层权威测试全绿 → 无红灯；表现为撤销按钮提前置灰、与 AD-034「三入口同口径」声明脱钩（因「以命令层拒绝为准」所以无功能损伤，故 P3）。
- 建议：`_undoWindow` 改为 `Duration(milliseconds: todoUndoMs)`（单一来源），顺手把 doc 注释首行改到 15s 口径；或加一条镜像断言。

### P3-3 · _FrameStreamLlm 桩「逐帧一个微任务才复现得出该时序」的说法夸大了与旧桩的差异

- 位置：`cc_helper_app/test/chat/chat_empty_settle_test.dart:10-17, 41-45`。
- 证据：旧桩 `ScriptedLlmClient`（`test/support/mocks.dart:67-77`）虽在一个微任务里 `controller.add` 全部帧，但单订阅 StreamController 的**事件投递本就逐事件异步**——消费侧（buffer 累积、QueueTextDelta 气泡追加、结算串）看到的序列与 `_FrameStreamLlm` 逐帧泵完全一致。四个用例的分支钉住实际承重在**帧内容编排**（第 1 轮零文本帧 + 第 2 轮仅 `Done` → 整轮 buffer 结算空串），用旧桩编写同样的帧脚本，四用例预期同样全绿。
- 定性：桩无害且更贴近真机帧间隔，用例的分支有效性不受影响（见核实通过 §2）；仅文件头的归因不准确——若后人据此认为「换回旧桩这些用例就会失效/通过」，会误判桩的承重性。
- 建议：把文件头「这才复现得出…时序」改为「帧编排复现『零文本帧 + 仅 Done → 整轮 buffer 空串结算』；逐帧微任务为贴近真机节奏的加固，非断言承重」。

### 观察项（不计入发现数）· chat_empty_settle ② 未钉历史层

- 位置：`cc_helper_app/test/chat/chat_empty_settle_test.dart:160-174`。
- 「空结算 + 无工具」用例只钉气泡（`text == ''`），未像 ①/④ 那样断言历史层只有 user 一条。因三分支共用同一 `if (hasText)` 历史口径、且 ④ 已在占位路径钉死「不入历史」，风险很低；留作后续补强候选。

---

## 核实通过（审查重点逐项证据）

### §1 金样本路由豁免 ×3（AD-034 版本映射）：真验证新行为，旧断言未被删除

位置：`cc_helper_app/test/l1_golden/todo_runner.dart:246-263`（唯一映射点，覆盖 3 条用例）；fixture `tools/node_golden/fixtures/todo.json:2051-2100`（#95–#99）。

- **fixture 不动、期望输出原样对照**：#95 true / #96 true / #97 false / #98 false / #99 false 全部保留，映射只改**输入侧** `now`（`scaled = ts + (now-ts)*3`），JS 权威语义（`elapsed < 5000`）经 ×3 缩放后与 Dart `todoUndoMs = 15000` 同构。
- **边界形态逐值保留且漂移可检**（实测推演）：
  - #95 3000→9000（窗内→true）、#96 4999→14997（窗内→true）、#97 5000→15000（恰窗整→false）——注释数字与 fixture 实值逐一对得上；
  - Dart 窗口回退 5000 → #95 scaled 9000 ≥ 5000 → false ≠ true → 红；
  - Dart 改 `<` 为 `≤` → #97 15000 ≤ 15000 → true ≠ false → 红；
  - 比例 3 硬编码不随 `todoUndoMs` 联动——但任何单侧改动都会破对（如上），这正是对照护栏想要的失败方式。
- **旧值 5000 的「活路径」仍在别处**：`todo_tools_uncomplete_test.dart` 撤销窗边界①用 14900ms 可撤（若窗口回退 5s 必红）、②恰 15s 拒 / ③16s 拒；`commands_test.dart` B4 组 4999ms 可撤 / 恰 15s 拒。15000 这个值从上下两侧同时被钉（低于边界可过 + 恰边界拒），回退 5s 或放宽到 20s 都有红灯。
- **防御分支未被豁免吞掉**：#98（state=null）/ #99（state 无 ts）走 fallback 原路直调 `todoUndoActive`，非法输入语义仍按 fixture 对照。
- **留档如实**：`todo.dart:71-75` 明言「fixture 不动，路由层做有意修订映射并留档，手法同 AD-014 豁免」——与实现一致。

### §2 S11-3 三分支用例：每支各有一个「独占钉」，无空转

位置：`cc_helper_app/test/chat/chat_empty_settle_test.dart`；实现 `chat_controller.dart:926-975, 1006-1021`；队列语义 `serial_send_queue.dart:317-347, 503-512`。

对照实现的三分支（`hasText → nextText = text`；`空+有工具执行 → 占位`；`空+无工具 → null 维持`）：

- **分支①（有文本保持）** ← 用例③：第 1 轮 `TextDelta('在记了')`+`TextDelta('，稍等')`+tool_calls、第 2 轮仅 Done。队列整轮 buffer 结算串 = `'在记了，稍等'`（非空 → hasText 支），断言气泡**精确等于**该串——同时钉「不丢」（非空）与「不重」（`copyWith` 覆盖后不叠加）与「不落占位」。若实现误清空或误占位 → 红。
- **分支②（空+有工具 → 占位）** ← 用例①与④：零文本帧 + 工具轮 → 结算空串；断言 `text == '（已执行操作，见下方卡片）'`（钉 AD-038③ 原文）、卡片在气泡**下方**（`cardIndex > bubbleIndex`，文案指向的事实依据也被钉）、④另钉历史层只有 user 一条且全文无占位串。若实现永不落占位 → ①红；若占位入历史 → ④红。
- **分支③（空+无工具 → 维持空）** ← 用例②：无文本帧无工具帧 → 断言 `text == ''` 精确空串。若占位判定漏了 `toolExecuted` 前置 → ②红。这是防「无条件落占位」谎报的关键负例。
- **结构性隐式断言**：`_agentBubble` 用 `.single` 取非卡片 agent 条目——若实现多建一条气泡，用例直接抛错。历史层断言（`history.length == 1`、`page.entries.single.role == 'user'`、占位串不出现）把「空结算/占位不写历史」钉死。
- 桩粒度问题见 P3-3（不影响上述有效性）。

### §3 两处门禁测试修正：最小修正，无顺手放松

- **钉数 50→51**（`test/agent/agent_loop_test.dart:143-149`）：仅数量与注释（批 11 +alarm.set）变化；同测试内 `ledger.add` / `kit.lunar` 在场断言原样保留。配套 `tool_registry_test.dart`：「全量 51 项」+「批 9/10/11 只增不改」差集断言同步扩展 `_idsAddedInBatch11 = ['alarm.set']`，且 `_idsBeforeBatch9` 的缺失检查（`missing, isEmpty`）原样——旧工具被误删仍会红。AD-036 加工具族 → 注册面计数必变，属「测试跟上用户裁决过的实现」。
- **文案断言**（`test/data_center/todo_reminder_preview_test.dart:371-376`）：仅「只在截止那一分钟内尝试」→「只在截止后三分钟内尝试」一处换新 + reason 注明 AD-033；同测试内其余断言（基础点 = 截止时刻、「按提前 10 分钟的显式提前量」等）原样。AD-033 放宽窗口 → 披露文案按裁决改 → 断言跟文案走，正当。
- 全仓检索确认无残留旧断言（`一分钟` 仅存于已改文案的历史措辞之外零命中；`60 * 1000` 在 notify 域仅剩 `publish_gate_test.dart:125` 的 `now: s - 60*60*1000`（1 小时，语义无关）。

### §4 S11-1 三处口径同源，且测试「钉值不钉引用」

- **lib**：`reminder_planner.dart:514` `kAtDeadlineSlotMs = 180 * 1000`；`reminder_preview.dart:312`「只在截止后三分钟内尝试（[截止, 截止+3 分钟)」——180s 与 3 分钟互为同值表述。
- **planner 测试**（`reminder_planner_test.dart:377-403`）：边界表 8 样本含 S−1ms/S/S+20s/**S+179s/S+179.999s**/S+180s（排除上界）/S+180.001s；断言用字面量 `180 * 1000` 而非引用 `kAtDeadlineSlotMs`——钉**值**不钉引用，常量改 300s/回退 60s 都会红（S+179s 样本是回退 60s 的专属探针）。
- **publish_gate 测试**（`publish_gate_test.dart:105-131, 218-236, 394-404, 519-528`）：门 5 表 7 样本同步 180s；**新增两条放宽不放松的负向钉**——S+179s + 免打扰 → defer 且顺延目标 08:05 不变（槽放宽不改变 DND 优先）、S+179s + 账 consumed → drop(alreadyConsumed)（放宽槽内仍只消费一次）；超窗样本从 S+60s+1ms 改到 S+180s+1ms 并**如实注释**「旧样本现已落在放宽后的槽内，不再超窗」——这是必要的样本迁移而非放水（旧位置在新窗口内确实合法在窗）。tzdata 组 [05:30Z, 05:33Z) 同步。
- **widget 层**（`todo_reminder_preview_test.dart:374`）：`textContaining('只在截止后三分钟内尝试')` 与 lib 文案、notify 单测三方同串。
- **recovery_reconciler_test.dart:585-588**：仅注释 60s→180s（该组用非截止时模式构造「DND 窗内且仍在有效窗」，与槽宽无耦合，测试本体零改动）——核实无误。
- 结论：测试仍是「验证行为」（边界表 + 负向约束 + 排除上界），没有退化为「复述实现」。

### §5 其余新测试文件断言健康度

- **alarm_tools_test.dart**（27 tests / 76 expects）：边界 0/23、59、7.0/'7' 宽松取整、days 去重升序与「空表=一次性」、错误文案逐字、通道参表「给了才带」（含 `days: []` 不带键）、false/异常/MissingPlugin 三路如实降级、失败卡 `isNot(contains('已为你打开'))`、参数非法时 `calls, isEmpty`（校验拒绝不发起跳转）、注册面 `isWrite=false/needsConfirm=false/outboundPolicy` 钉住。未发现恒真或复述式断言。
- **expiry_category_manage_test.dart**（5 testWidgets / 53 expects）：仓储级精确断言（categoryId 置空 `''`、三件全保留、其他分类不受波及、已处理位不动）+ UI 负向断言（`findsNothing` 防串台、取消零变更、默认分类「不进强确认」+物品归类不动——正钉「先挡默认→清物→删类」次序的失败路径安全性）+ 删除当前筛选分类后回「全部分类」的对账。无弱断言依赖。
- **widget_projection_test.dart S11-6 组**（+131 行）：受控时钟走**完整 reader 链路**（非绕过 reader 直接测纯函数），事发时刻/跨年零点/月界/闰日/个位月补零逐样本断言月键与窗口金额同步；末条纯函数组钉「标签=快照 monthKey 原样透传」与读失败态（`readError` + 数值 0 + 键不换）。头注如实记录「复现失败=代码正确」（目击疑点一次、未留档截图）——AD-038① 以钉正确性收口，处置得当。
- **chat_empty_settle_test / alarm_tools_test / expiry_category_manage_test** 的 tests:expect 密度分别 4:14 / 27:76 / 5:53，无零断言用例。

---

## 附：核实过但未立案的检查点

- AD-035 spawn「仅日期父代不添键」以 `child.keys.toSet() == parent.keys.toSet()` 钉键集相等、以 `containsKey('dueTime'), isFalse` 钉负向——金样本 v1 `keys` 断言同口径，存量行为回归有护。
- `dc_writes.dart` / `todo_commands.dart` / `todo_tools.dart` 的 AD-034 文案与注释修订均与行为同改；「已超时，可在数据中心编辑这条待办。」失败文案在 `todo_tools_uncomplete_test.dart:186,208` 逐字钉住。
- `chat_controller._turnsWithToolExecution` 门槛三态（待确认/补答/多候选）不登记 → 不会谎报「已执行」；标记在 settle 时 `remove` 消费、无跨轮泄漏路径。
- AndroidManifest（SET_ALARM normal 权限 + queries intent）与 MainActivity 通道名/方法名/days 口径（1=周日…7=周六）与 `alarm_tools_test` 常量断言一致；Kotlin 兜底校验无本地测试源集已在测试文件头如实交接为真机回归注意点。
