# REVIEW-testing-fixgate-b8 · 批 8 D-B8-04 修复测试面独立复核

- 复核席：批 8 测试有效性复核席（independent）· 2026-11-25。
- 对象：`cc_helper_app/test/agent/confirm_gate_bypass_test.dart`（10 条）+ 修复面（六工具门 / executor / confirmations match 收紧）+ 被改夹具 `cc_helper_app/test/notify/expiry_cancel_hook_test.dart`。
- 输入：缺陷 `docs/testing/defects/D-B8-04-confirm-gate-model-bypass.md`、回执 `docs/development/handoffs/2026-11-25-batch8/DELIVERY-fixgate-b8.md`。
- 结论：**PASS**（含 2 条非阻断建议补项 + 1 条注释 nit，见 §五）。

---

## 一、逐条真实性核（读码 + 实跑）

10 条全部实跑通过（`flutter test test/agent/confirm_gate_bypass_test.dart` → `+10: All tests passed!`）。逐条核身份与断言：

| # | 用例 | 真实层级 | 核验结论 |
| --- | --- | --- | --- |
| ① | 六工具 schema 不含 `confirmed` | 构造层（`ToolSpec.jsonSchema` 直读） | ✅ 真实（对 6 个 `needsConfirm:true` 工具逐个断言键不存在；变异 M1/交付 M1 均红此条逻辑成立） |
| ② | expiry.delete 直传 `confirmed:true` 无确认单 → 卡+不删 | **工具 execute 真跑**（ctx 无 confirmationId） | ✅ 断言钉住 `confirmPending` + `card.kind==confirm` + `followUp is ConfirmFollowUp` + **物品数不变**（2）——「不出卡即不删」钉死 |
| ③ | expiry.delete ctx 带确认单 → 执行一次 | 工具 execute（ctx.confirmationId=`expiry.delete:E1`） | ✅ `ok` + E1 消失 + 其余在 →「出卡可执行一次」钉死 |
| ④/⑤ | ledger.delete 正反一对 | 同②③同款 | ✅ 笔数不变 / L1 消失，钉法一致 |
| ⑥ | todo.clear_completed 直传 → 卡+不清 | 工具 execute 真跑 | ✅ `confirmPending` + done 列表仍 1 条 |
| ⑦ | weight.delete 直传 → 卡+不删 | 工具 execute 真跑 | ✅ `confirmPending` + 记录仍 1 条（**变异 M1 即红此条**） |
| ⑧ | 新会话：无待确认单直传 → 卡+不删 | **执行器全链路**（`buildDefaultToolRegistry`+`ToolExecutor`+`ConfirmationRegistry`，设备实证场景复刻） | ✅ executor `match()` 找不到单 → 不绑定 confirmationId → 工具门拒 → `confirmPending` + 两件都在 |
| ⑨ | 有待确认单且同目标 → 执行一次+单被消费 | 执行器全链路（先登记→再带 `confirmed` 重发） | ✅ `ok` + 删 1 条 + `confirmations.pending` 为空（钉住「确认单只执行一次」的消费语义，与 `tool_executor.dart` consume 逻辑对上） |
| ⑩ | 有待确认单换目标 → 不执行 | 执行器全链路 | ✅ E1 的单 vs E2 的调用 → `confirmPending` + 两件都在（**变异 M2 即红此条**） |

夹具为真实内存仓储（`InMemory*` + `TransitionalKitService`，与既有 `tool_executor_test.dart` 同款），非 mock 返回值伪造。**未发现「假执行」用例。**

### 覆盖矩阵（六工具）

| 工具 | 反例（直传 confirmed 不执行） | 正例（带确认单执行） | 层级 |
| --- | --- | --- | --- |
| `expiry.delete` | ✅ ② + 执行器 ⑧⑩ | ✅ ③ + 执行器 ⑨ | 最厚（工具+执行器） |
| `ledger.delete` | ✅ ④ | ✅ ⑤ | 工具层正反一对（满足缺陷修复要求 4 的最低线） |
| `expiry.handle` | ❌ | ⚠️ 间接（夹具 expiry_cancel_hook_test 带 `expiry.handle:E1` 走 ok，正通道有；无反例） | 构造层① + 夹具正通道 |
| `ledger.clear` | ❌ | ❌ | **仅构造层①** |
| `todo.clear_completed` | ✅ ⑥ | ❌ | 构造层 + 仅反例 |
| `weight.delete` | ✅ ⑦ | ❌ | 构造层 + 仅反例 |

缺陷修复要求 4 明文「至少 expiry+ledger 各一对正反」→ **满足**；todo/weight 反例行为层也补齐。残余：`ledger.clear` / `todo.clear_completed` / `weight.delete` 无「ctx 带确认单 → ok」正通道行为层用例（既有测试仅 expiry.delete 在 `tool_executor_test.dart` 有门行为）。

---

## 二、变异验证（本席独立 2 条，均必红，还原 0 残留）

| # | 变异 | 位置 | 实测 | 红 |
| --- | --- | --- | --- | --- |
| M1 | `WeightDeleteTool.execute` 门改回 `asBool(args['confirmed']) ?? false`（恢复读模型可填参数） | `lib/agent/tools/weight_tools.dart` :616 | `+9 -1: Some tests failed` | ⑦（weight 直传直删 → `confirmPending` 期望落空） |
| M2 | `ConfirmationRegistry.match` 放宽为「只同工具」（去掉 `_sameArgs` 一致性判定，回退旧行为） | `lib/agent/confirmations.dart` :76-82 | `+9 -1: Some tests failed` | ⑩（跨目标 E2 借 E1 的单执行 → 「两件都还在」落空） |

两条变异分别打在修复的两个独立环节（工具门凭证换源 / 确认单-调用对应收紧），证明测试**对这两处回归都敏感**、非同义反复。还原：均 `cp` 回备份 + `diff` 退出码 0 + 临时备份已删（`/tmp` 无残留）；还原后两文件合跑 `+15: All tests passed!`（10+5）。与交付席台账（M1 红 5 条，改 `expiry_tools`）互补，不重复。

---

## 三、夹具改动审计（`test/notify/expiry_cancel_hook_test.dart`）

对照 `git diff`：

- `_context` 增加可选 `confirmationId` 参数（默认仍为 null，其余 3 条用例不受影响）；
- `expiry.handle` / `expiry.delete` 两条用例：`{'id':'E1','confirmed':true}`+无单 → `{'id':'E1'}`+带 `expiry.handle:E1` / `expiry.delete:E1`；
- **断言零削弱**：`result.status==ToolStatus.ok` 与 `recorder.calls contains 'E1'` 逐字未动；5 条用例数不变、全绿（实跑 `+5`）。

判定：改动是**换合法凭证**而非放水——旧夹具恰恰依赖被判定为缺陷的 `args['confirmed']` 通道，改后反而把「确认单正通道」纳入钩子用例覆盖。**无削弱。**

---

## 四、修复面抽查（与回执一致）

- 六工具 schema 均删 `confirmed` 属性、门改 `ctx.confirmationId != null && isNotEmpty`、新单 id 一律目标派生（`expiry/ledger/todo/weight_tools.dart` 共 6 处，注释留防御纵深口径）；
- `tool_executor.dart`：`!hasConfirmation &&` 守卫（控制器已注入时不另行绑定）+ internal-only 注释；
- `confirmations.dart`：`match()` 同工具 + `_sameArgs`（canonicalJson 比对、忽略 `confirmed`）；
- 未碰 `chat_controller.dart`；`git status` 与回执 §三清单一致。

---

## 五、结论与建议

**PASS。** 10 条用例真实走 execute/executor、断言钉住「不出卡即不删」「出卡可执行一次（单被消费）」「换目标不执行」；两条独立变异均必红；夹具未削弱；单文件 10 绿 + 夹具 5 绿。

非阻断建议（登记即可，不要求本轮回补）：

1. **补项 A**：`ledger.clear` / `todo.clear_completed` / `weight.delete` 各补一条「ctx 带确认单 → `ok` 且数据变更生效」正通道（当前正通道仅 expiry.delete/ledger.delete 行为层 + expiry.handle 夹具间接），防未来门判据改坏正路径时这三工具静默回退到「永远出卡」。
2. **补项 B**：执行器「控制器已注入 confirmationId 时不另行绑定」守卫（`tool_executor.dart` `hasConfirmation` 分支）无用例钉住——可用「ctx 带单 A + args 匹配在册单 B → 以 A 为准执行/消费 A」一条钉死。
3. **nit**：`confirm_gate_bypass_test.dart` 头注释第 9 行「五个确认门工具」应为「六个」（正文与用例①均按六个）。

本席未改任何业务/测试代码（变异已还原 diff 0）、未 commit、未碰设备。全量 693 依交付席自测口径采信，未重跑。
