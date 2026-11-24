# 批 6 测试有效性审查 · REVIEW-testing（疑得深 / review-testing-b6）

> 审查者：fused-android-review-testing / 实例 **review-testing-b6**（2026-11-24）。
> 对象：工作树未提交改动（基线 `965087c` + 批 6 增量）；主理人集成点全套 **464 绿、analyze 0**。
> 审查问题：**这些绿证明了什么**。
> 输入：DISPATCH-notify.md §三/§六、DELIVERY-notify.md（自述仅作线索）、proactive.md（PRO-AC-01~15）、
> project/prd.md F9.3~F9.5、TEST-PLAN.md（设备面分工——本审只审逻辑层）。
> 方法：源码+测试逐文件读证；**9 次变异实验**（改实现→定向跑→还原→git 自证）；
> 1 次一次性探针测试（验证生产链损坏行为，跑完即删）。
> 变异执行范围：`flutter test test/notify test/agent/briefing_test.dart test/chat/notify_chat_test.dart`
> （定向，未跑全套、未 build）。

---

## 一、结论摘要

| 级别 | 数量 | 一句话 |
| --- | --- | --- |
| **P1** | 3 | 拒权静默守卫、通知文案口径在逻辑层**无钉**（变异不红）；PRO-AC-10「损坏块不伪装 0」**只在与生产异构的链上验证**，生产链损坏时静默回空（探针证实） |
| **P2** | 5 | 全局库时序脆弱、AC-12 正向终局无集成用例、fake 两处保真瑕疵、频控「换日可再发」缺生产链用例、双时钟链只钉了一半 |
| **P3** | 5 | 「不调 LLM」无 callCount 断言、cancelItem 死接口、markSent 失败口径无测试、落点卡弱断言、权限行测试环境耦合 |

变异实验 **9 次：6 红 3 不红**。红的部分证明核心时序链（预排即置位、频控闸、总开关闸、冲刷、终局闸、整数分、本地日键）钉子真实；**不红的 3 次即 P1-1/P1-2 与一项佐证**。工作树已还原（见 §四 自证）。

---

## 二、P1 发现（影响「绿证明了什么」的结论）

### P1-1 编排层拒权守卫无任何用例钉住（变异 3 不红）

- **位置**：`cc_helper_app/lib/notify/alert_orchestrator.dart:331`（`_deliver` 的
  `if (permission != allowed) return _Delivery.permissionDenied;`）；
  `cc_helper_app/test/notify/notify_fakes.dart:68-73`（`FakeNotifyGateway.show` 自带同一判定）。
- **实验**：将 `_deliver` 的拒权检查改为 `if (false && ...)`（拒权也走 `gateway.show`），
  跑 `test/notify + test/chat/notify_chat_test.dart` = **50 例全绿**。
- **机制**：fake 的 `show()` 内部重复实现了权限判定（与生产 `NotificationService.show()` 巧合一致），
  因此编排层守卫被删后行为等价、无人发现。拒权用例断言的 `outcome.permissionDenied` 标志在
  `scan()` 主体计算（`alert_orchestrator.dart:197`），不经 `_deliver`，同样不受影响。
- **实质缺口**：「拒权 + 免打扰挂起 → 出窗冲刷」的组合路径（`scan()` §⑥，dnd 台账条目冲刷时
  遇拒权 → 转 undelivered / 前台补报，`alert_orchestrator.dart:212-221`）**零测试**；
  「拒权」与「平台失败」两分类的行为差异（后台时 pending reason 保持 dnd 还是转 undelivered）无断言。
- **影响**：PRO-AC-05「全渠道静默」在编排层层面未被钉住——目前靠生产
  `NotificationService.show()` 的第二道守卫兜底（该实现确实有查），**不是产品缺陷，是测试有效缺口**；
  一旦有人重构掉生产侧的重复判定（以为编排层有闸），全渠道静默即破，测试照绿。
- **闭合补测要求**（一次说清，不追加）：加一个「拒权 + show 成功也照拦」的编排层用例——
  fake 增加 `permissionAgnosticShow` 开关（或用例内直接断言拒权时 `gateway.shown` 为空且
  pending reason 转化正确）；补「dnd 挂起→出窗冲刷时拒权（前台/后台两支）」组合用例各一。

### P1-2 PRO-AC-01「还剩 N 天」口径文案无逻辑层断言（变异 4 不红）

- **位置**：`cc_helper_app/lib/notify/notify_copy.dart:37-41`（`titleForDays` 三分支）；
  `cc_helper_app/test/chat/notify_chat_test.dart:84`（唯一标题断言 `contains('牛奶')`）；
  `test/notify/alert_orchestrator_test.dart` 全文对 `shown` 只断言条数。
- **实验**：把标题改为「{物品名} · 快到期了，剩余 N 天」（口径措辞变更，语义仍在），
  跑 `test/notify + test/chat + test/agent` = **50 例全绿**。
- **影响**：PRO-AC-01 原文「含物品名与『还剩 3 天』口径文案」在逻辑层零钉子。
  DELIVERY §六映射表声称 PRO-AC-01 由「前台扫描投递（delivered）」覆盖——覆盖的只是
  「发了」，不是「口径」。设备面 TC-B6-103 有断言，但逻辑层声明覆盖不成立。
  `titleForDays` 的三分支（还剩 N 天/今天到期/已过期 N 天）**完全无直接单测**。
- **闭合补测要求**：对 `gateway.shown.first.title` 断言 `contains('还剩 3 天')`；
  `NotifyCopy.titleForDays` 补三分支直接单测（期望值照 PRD/proactive §1.2 手写，不从实现导出）。

### P1-3 PRO-AC-10「损坏块不伪装 0」只在与生产异构的链上验证（生产链探针证实静默回空）

- **位置**：`cc_helper_app/test/agent/briefing_test.dart:40-115`（`_FailingLedgerRepository`/
  `_FailingExpiryRepository` **手写 fake** 抛 `ToolReadException`）；
  生产链 `cc_helper_app/lib/agent/persisted_data.dart:238-245`（`listOf()` 对非 List 结构
  **静默返回空列表**）+ `lib/storage/storage_service.dart:516-519`（`moduleErrors` 只记录不消费）。
- **探针实证**（一次性测试，已删）：用真实 `FakeRawStore` 推主信封（`ledgerEntries` 为
  非法 Map 结构）→ `PersistedLedgerRepository.list()` 返回 **0 条、不抛**（moduleErrors 有
  `invalidCollection` 记录但无消费方）；整信封损坏（非 JSON）→ 同样**返回空、不抛**。
- **推论**：生产链上简报记账块在数据损坏时渲染「支出 0.00 · 收入 0.00 · 0 笔」——
  恰是 PRO-AC-10/F9.5 明令禁止的「伪装为 0」。`LocalBriefingBuilder` 的 catch 分支在生产中
  几乎是死代码（**唯一**真实抛 `ToolReadException` 的读路径是 todo，
  `persisted_data.dart:1003`）。QA 设备面 TC-B6-207 按计划推损坏信封，**预期 FAIL**
  （账目块显示 0 而非「读取失败」）——这与 TEST-PLAN 的预期断言直接冲突。
- **定性**：这是「实现缺陷 + 测试假绿」的组合：测试选择了一个**生产上不存在的失败模型**
  （手写 fake 抛异常）来证明失败口径，绿不能推广到生产。测试本身写法没错（fake 抛异常合法），
  错在**没有一条用例走真实持久化仓储链**。
- **闭合补测要求 / 回流**：判定权在主理人——① 实现侧：仓储在 `moduleErrors` 态抛
  `ToolReadException`（对齐 todo 的既有做法）；或 ② 需求侧接受「模块级损坏=空」口径
  （但与 PRO-AC-10 冲突，需分析师裁定）。测试侧无论哪种：补一条
  `FakeRawStore 推损坏信封 → PersistedLedgerRepository → LocalBriefingBuilder` 的集成用例，
  断言「读取失败」而非 0。

---

## 三、P2 / P3 发现

### P2-1 `notify_chat_test` 未覆盖 `storageSessionProvider`，依赖全局库时序侥幸

- **位置**：`cc_helper_app/test/chat/notify_chat_test.dart`（7 用例的 overrides 均不含
  `storageSessionProvider`）；`lib/chat/chat_controller.dart:121-131`（默认绑定=进程内
  MemoryRawStore）；L1 全局库 `getDB()`/`setDB()` 为**进程级单点**（`core.dart` 模块级 `_db`）。
- **问题**：每用例各自 `ensureLoaded()` 会 `setDB` 换库，「最后一个装载者赢」。串行执行下
  每用例内部自洽（侥幸成立）；任何使两个容器异步链交错的改动（timer/后台任务/shuffle/并发）
  即踩库——批 5 F2/F3 同类问题。同目录 `notify_permission_row_test.dart:52` 已有正确先例
  （override session），照抄即可。
- **闭合补测要求**：7 用例 overrides 补 `storageSessionProvider.overrideWithValue(独立 session)`。

### P2-2 PRO-AC-12 正向「终局一次」无编排层集成用例

- **位置**：DELIVERY §六映射把 PRO-AC-12 挂 `dnd_window_test`「终局扫描整趟不跑」——那是
  AC-06/CR-008 的**抑制**断言；「ack 物品到期 → 出窗扫描收到**恰好一条**终局提示 →
  handledAt 归档 → 重扫不重复」的**正向路径**批 6 新增测试里没有。L1 金样本只覆盖
  `alertsPassFinals` 纯函数层。
- **闭合补测要求**：`dnd_window_test` 或 orchestrator 测试补一例：ack 物品过期 + 出窗
  `scanAll` → `delivered/finals` 恰一条（含物品名）→ `handledAt` 已写 → 重扫零新增。

### P2-3 `FakeNotifyGateway` 两处保真瑕疵

- a) `notify_fakes.dart:95-97`：`cancelItem` 记 `-1` 且无任何测试断言；生产编排层从不调
  `cancelItem`（走逐 id `cancel`）——接口死代码 + fake 行为无意义。建议删接口或补断言。
- b) fake 的 `show()` 自带权限判定（与生产一致，本身是保真）——但正因两处重复，编排层守卫
  不可变异检测（见 P1-1）。修法见 P1-1，此处只登记 fake 侧配合面。

### P2-4 频控用例测的是替身；「换日可再发」缺生产链用例

- **位置**：`test/agent/briefing_test.dart:379-391`——断言对象全是
  `builder.alreadySent/markSent`（纯转发到 `_MemoryFrequency` 的 set 语义），**不触及**
  `SettingsBriefingFrequency`（键读写）与 `deliverBriefingIfNeeded` 的闸+markSent 时序。
  典型「测替身」。生产链的「同日不重发」由 `notify_chat_test:246-279` 钉住（变异 2 红，有效）；
  但**「换日可再发」（PRO-AC-09 另一半：次日能再发）无生产链用例**（设备面 TC-B6-206 有）。
- **闭合补测要求**：删掉或降级纯替身用例；补 `notify_chat_test` 一例：播报后把
  `briefingSentDate` 键改为昨日 → `deliverBriefingIfNeeded` → 新简报出现。

### P2-5 双时钟链只钉了一半（notify 侧）

- **位置**：编排层测试注入 `clock:`（钉死 2026-11-23），但被测物同时经
  `coreToday()`/`coreNow()` 读 L1 **真实墙钟**（`alert_orchestrator.dart` 的
  `_rebuildPayload`/`_scheduleExact`/`coreReachedBuckets` 链）。测试期望值（day 26、
  days 相对数）靠「`_item()` 按真实 coreToday 相对构造 + coreDaysBetween 零点对齐」
  恰好自洽（已核实 `core.dart:975` 用 `coreToday()` 而非带时分的 `coreNow()`，全天稳定）。
- **残余风险**：注入 clock 与真实钟分属 DND 窗内外时，闸门行为由注入钟决定、档位由真实钟
  决定，语义混合；测试只选了两者一致的组合。跨午夜瞬间运行存在理论假红窗口（coreToday
  翻日）。批 4 裁定 B（双时钟链勿混线）在 notify 侧执行了一半。登记不阻塞：现网
  `coreNow` 是可变全局（L1 金样本已在用 `coreNow = () => ...` 钉法），编排层测试可循例补钉。

### P3 清单

| # | 位置 | 问题 | 要求 |
| --- | --- | --- | --- |
| P3-1 | `notify_chat_test.dart:218-244` | 「简报不调 LLM」（PRO-AC-15）无 `scripted.callCount == 0` 断言——`ScriptedLlmClient()` 空脚本不炸，误调也绿 | 补一行断言 |
| P3-2 | `notify_fakes.dart` / `notify_gateway.dart:58` | `cancelItem` 死接口（见 P2-3a，单列计数） | 删或补 |
| P3-3 | `settings_store.dart:163-178` | DISPATCH §三·9「写失败宁重发不静默吞」口径：`SettingsBriefingFrequency.markSent` 失败路径无测试 | 补一例（prefs 写失败 → 次次重试） |
| P3-4 | `notify_chat_test.dart:180-184` | 落点卡只断言 `fields.any(label=='剩余')`，不断言剩余天数值——合成卡口径弱断言 | 补值断言（如「2 天」） |
| P3-5 | `notify_permission_row_test.dart:66-71` | 「状态未知」「去授权」依赖「单测环境平台通道必 MissingPlugin」的环境耦合断言；allowed/denied 两态无 widget 级验证 | 登记即可（对「不假装已允许」有钉，弱但可用） |

---

## 四、变异实验记录（红/不红 + 还原自证）

定向命令统一为 `flutter test test/notify [test/agent/briefing_test.dart]
[test/chat/notify_chat_test.dart]`（未全套、未 build）。基线：notify+briefing=54 绿；
全部批次新测试（notify+briefing+chat+settings）=62 绿。

| # | 变异（移除/篡改的实现守卫） | 结果 | 钉住它的用例 | 结论 |
| --- | --- | --- | --- | --- |
| M1 | `_scheduleExact` 去掉「预排成功后置位」（`alert_orchestrator.dart:443`） | **红 4 例** | 「预排即置位不双发」「取消预排撤位」「对账重排×2」 | 钉子真实 |
| M2 | `deliverBriefingIfNeeded` 频控闸失效（`chat_controller.dart:1039` 加 `&& false`） | **红 1 例** | 「同日不重发」（生产链） | 钉子真实 |
| M3 | `_deliver` 拒权静默移除（`alert_orchestrator.dart:331` 加 `false &&`） | **不红（50 绿）** | 无 | → **P1-1** |
| M4 | 通知标题口径改写（`notify_copy.dart:40`「快到期了，剩余 N 天」） | **不红（50 绿）** | 无 | → **P1-2** |
| M5 | 总开关关仍走完整扫描+投递（`scan()` §① 重写） | **红 1 例** | 「总开关关闭：通知与补报都不发」 | 钉子真实 |
| M6 | 冲刷移除（`scan()` §⑥ 加 `&& false`，台账永不冲刷） | **红 2 例** | 「出时段冲刷投递并清空」「后台→前台补报」 | 钉子真实 |
| M7 | 记账块改浮点元累加（`briefing.dart` `_ledgerItem`） | **红 1 例** | 「整数分累加」（期望 47.50 独立手算） | 钉子真实 |
| M8 | 外闸终局抑制移除（`scan()` §② 恒 `scanAll`） | **红 1 例** | 「终局扫描整趟不跑」（finalsScanned+handledAt 双断言） | 钉子真实 |
| M9 | 简报频控键改 UTC 日期串（`chat_controller.dart:1038`） | **红 1 例** | 「同日不重发」的 `briefingSentDate == _today()` 断言 | 钉子真实（恰逢本机 UTC+8 跨日窗口验证了真能抓） |

**还原自证**（2026-11-24 00:4x，全部变异与探针清除后）：

```
$ grep -rn "MUTATION" cc_helper_app/lib/ cc_helper_app/test/ | wc -l
0
$ flutter analyze
No issues found! (ran in 2.5s)
$ flutter test test/notify test/agent/briefing_test.dart
00:00 +54: All tests passed!
$ flutter test test/notify test/agent/briefing_test.dart test/chat/notify_chat_test.dart \
    test/settings/notify_permission_row_test.dart
00:06 +62: All tests passed!
$ git status --short | wc -l
30          # 与审查开始时一致（14 M + 16 ??；探针文件已删）
```

被变异后还原的关键行复核（原文回归）：
`chat_controller.dart:1039`（`if (await builder.alreadySent(dateKey)) return;`）、
`alert_orchestrator.dart:156/162-164/201/331/443`（notifyEnabled 闸 / inDnd 分支 / 冲刷闸 /
拒权静默 / 置位调用）、`notify_copy.dart:40`（`'$name · 还剩 $days 天到期'`）、
`briefing.dart`（`var expense = 0;` 整数分累加）。

探针（`test/notify/tmp_review_probe_test.dart`，验证 P1-3 后已 `rm`，
`test/notify/` 目录恢复 6 文件原状）。

---

## 五、正面确认（有效部分，采信时可引用）

1. **M1/M2/M5/M6/M7/M8/M9 七处守卫有真实钉子**（见 §四）——核心时序链
   （预排置位/频控/总开关/冲刷/终局闸/整数分/本地日）不是恒绿。
2. **期望值多为独立手写**非实现导出：47.50（手算）、day 26 / hour 8 / hour 10（日历推算）、
   「管理中 4 件」（含日期无效，超出 PRD 表面的正确实现）；未发现镜像断言模式。
3. **FakeNotifyGateway 总体贴近生产网关契约**：pending 三态（`pendingReadable` →
   `ScheduledSnapshot.unreadable()`）、schedule 进 pending 集合、cancel 移除、
   seedPending 构造「台账丢插件在」前置——与 `notify_gateway.dart` 的契约语义同形；
   `FakeAlertStorage` 与 L1 适配器同形（canWrite + commitInternal 事务）。
4. **F9.3 边界用例集本身全面**：0 条/仅 1 条体重/有历史无今日/整数分/日期无效计入管理中/
   笔数含收支/昨日账不计入/已完成待办不计入——逐项对上了 prd F9.3 表与简报派发口径。
5. **编排层测试隔离纪律好**：`alert_orchestrator_test`/`dnd_window_test` 每用例
  `_seedDb`/`setDB` 重置全局库（与 notify_chat_test 形成对照，见 P2-1）；
   `expiry_cancel_hook_test` 的 `tearDown(uninstallScheduledCancelHook)` 全局钩子清理正确。
6. **弱断言未发现「只查不抛=过」型**：expect 均带具体期望值；「不重发」类断言用
   条数不变而非 isEmpty（既有状态兼容，写法正确）。
7. 载荷编解码/通知 id 稳定性（FNV-1a 31 位）/档位映射（T{N} 现读）测试扎实，
   含负例（残缺/不认识 → null）。

---

## 六、PRO-AC → 逻辑层用例映射核查（对 DELIVERY §六映射表的核验）

| AC | DELIVERY 声称 | 本审核验 |
| --- | --- | --- |
| 01 当日送达 | 前台扫描投递 + 出窗冲刷 | 投递有钉（M5 间接）；**文案口径无钉（M4）→ P1-2** |
| 02 去重 | 重扫不重发 + 预排不双发 | **成立**（M1 红 4 例） |
| 03 落点 | payload 解析 + 合成卡 + 降级 | 基本成立；落点卡剩余天数为弱断言（P3-4） |
| 04 动作 ack | background_ack + cancel_hook | 成立（ackAt 零点口径 + 台账保留 + 不存在不写） |
| 05 拒权 | 拒权三态用例 | outcome 断言成立；**编排层守卫本身无钉（M3）→ P1-1** |
| 06 免打扰 | dnd_window 全组合 | **成立**（M6/M8 红） |
| 07 总开关 | 通知与补报都不发 | **成立**（M5 红） |
| 08/09 简报 | F9.3 逐项 + 频控 | 08 成立；09「同日」成立（M2/M9）、「换日可再发」缺生产链用例（P2-4） |
| 10 损坏块 | 失败注入用例 | **不成立（生产链静默回空，探针证实）→ P1-3** |
| 12 终局一次 | 挂 AC-06 抑制用例 | **正向终局路径无编排层用例 → P2-2** |
| 13 准点 | 回落/预排/对账 | 成立（M1 部分覆盖；pending 读不出不误撤有专测） |
| 14 强停 | 设备面为主 | 逻辑面借 AC-02——可接受 |
| 15 无 key | FakeKeyStore(null) 播报 | 基本成立；缺 `callCount==0` 断言（P3-1） |

---

## 七、给主理人的回流建议（优先序）

1. **P1-3 先裁定**（实现缺陷还是口径变更）——直接影响 QA TC-B6-207 的预期判定，
   走查前不裁定会产生一次可预见的 FAIL/BLOCKED 消耗。
2. P1-1/P1-2/P2-2/P2-4 为**一次闭合补测**（约 8~10 个用例，均给出位置与断言要求，
   本审不追加新门槛）。
3. P2-1 隔离修复成本极低（照 settings 行测试先例抄 overrides）。
4. 其余 P2/P3 登记排期即可，不阻塞批 6 收口判定。

> 本审只写本报告；业务源码除变异实验（已还原并自证）外未动；未读他审报告；
> 变异/探针全部限定定向测试，未跑全套、未 build、未触 AVD。
