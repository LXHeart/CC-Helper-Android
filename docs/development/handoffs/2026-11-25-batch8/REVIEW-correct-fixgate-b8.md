# REVIEW-correct-fixgate-b8 · D-B8-04 修复独立正确性复核（correct 席）

> 复核席：correct-b8-fixgate（独立复核席）· 2026-11-25 22:46。
> 对象：DELIVERY-fixgate-b8（client-b8-fixgate）· 缺陷 `docs/testing/defects/D-B8-04-confirm-gate-model-bypass.md`（P2）。
> 方法：全量人工读码（六工具门判据逐处 / 执行器 / 确认单 / 控制器三通道 / json_utils / 提示词 / 两个测试文件）+
> 全库 grep 残留 + 定向测试（`confirm_gate_bypass_test.dart` 10 条 + `tool_executor_test.dart` 既有镜像，≤2 文件）。
> 未改任何业务 / 测试代码；未 commit；未碰设备 / 模拟器。

---

## 结论先行：**PASS（可设备复测）**，附 1 个**复测前置条件**（见 §六·发现 1）

代码面修复正确、完整、无残留；三条执行通道凭证链核对无破坏；既有通道无被误拒路径；
10 条新用例有效、夹具改动未削弱断言。**但交付 APK（22:33 构建）早于 `confirmations.dart`
最后一次修改（22:40）→ 设备复测前必须重建**（host 侧现行源码已复测全绿，见 §四）。

---

## 一、六工具门判据逐处核对（检查点 1）—— ✅ 全部通过

| 工具 | schema 无 `confirmed` | 门判据 | 新单 id 派生 | 位置 |
| --- | --- | --- | --- | --- |
| expiry.delete | ✅ | `ctx.confirmationId != null && !isEmpty` | `expiry.delete:<record.id>` | `lib/agent/tools/expiry_tools.dart:558-567 / 587-592` |
| expiry.handle | ✅ | 同上 | `expiry.handle:<record.id>` | 同上 `:818-827 / 847-852` |
| ledger.delete | ✅ | 同上 | `ledger.delete:<record.id>` | `lib/agent/tools/ledger_tools.dart:675-684 / 704-709` |
| ledger.clear | ✅ | 同上 | `ledger.clear`（const，无目标参数） | 同上 `:884-891 / 899-901` |
| todo.clear_completed | ✅ | 同上 | `todo.clear_completed` | `lib/agent/tools/todo_tools.dart:650-657 / 665-668` |
| weight.delete | ✅ | 同上 | `weight.delete:<record.id>` | `lib/agent/tools/weight_tools.dart:584-593 / 613-619` |

- 六工具 `execute` **均不再读 `args['confirmed']`**；`needsConfirm: true` 全库恰为这 6 处，无遗漏工具。
- **规则路径文字确认未受影响**（`chat_controller.dart:808-814`）：`_handleRuleMessage → _latestPending →
  _isConfirmIntent → _confirmAndRun(pending.confirmationId)`，链路与修复前一致。
- **`_confirmAndRun` 注入链未破坏**（`chat_controller.dart:757-776`）：`byId → args+confirmed:true →
  ctx.confirmationId=id → scope=confirm:<id>`，确认卡按钮（`onCardAction 'confirm_accept'` :714-717）同链。
  控制器路径**不经过** `match()`，不受收紧影响。
- 新单 id 一律目标派生（不再 `ctx.confirmationId ??` 继承外来 id）→ 不会拿别处确认单开新卡，✅ 与交付口径一致。

## 二、executor / registry 改动副作用（检查点 2）—— ✅ 无误拒、无误放

1. **match 收紧实现正确**（`lib/agent/confirmations.dart:76-108`）：同工具 + `_sameArgs`（去 `confirmed` 后
   `canonicalJson` 全等）。`canonicalJson`（`json_utils.dart:24-87`）键字典序排序 + 数值归一 →
   序列化稳定，键序差异不误拒；整集合类工具空参数集天然一致。
2. **合法确认不被误拒**：
   - 控制器两条通道（按钮 / 规则文字）注入 `ctx.confirmationId`，**不参与 match** → 零影响；
   - LLM 重发同参数 → match 命中（新用例 ⑨ 绿 + `tool_executor_test.dart` 「删除 → 确认后执行」
     「同一确认单执行两次幂等」两镜像绿）；
   - 参数形态变化（`keyword` ↔ `id`）→ 匹配不上 → **再出确认卡**（fail-safe，多一步不误删）→ 符合「宁拒不误执」。
3. **模型多传 `confirmed` 不会在校验层被误拒**：`validateAgainstSchema` 只校验 schema 已声明键，
   未声明键忽略（`json_utils.dart:115-150`）→ `confirmed:true` 照常进入执行器内部通道判据（而非 failed 卡），
   行为与设计意图一致。
4. **internal-only 标记不会挡合法内部重放**：守卫是「控制器已注入确认单 → 不再另行绑定」；
   控制器未注入且有待确认单时通道照常。`agent_loop.dart:63`（LLM 路径）从不注入 confirmationId →
   模型路径只能经内部通道，且必须命中登记在册 + 同目标单 → 结构性旁路已封。
5. **队列 / 重试路径不受影响**：幂等作用域（`confirm:<id>` 主 + 消息 alias）、ledger 记录/复述、
   写类业务键去重逻辑零改动；`serial_send_queue.dart` 的改动属他席（本席 diff 比对确认与确认门无关）。
6. **跨工具**：`ctx.confirmationId` 唯一注入源是控制器 `_confirmAndRun`，其 `toolId` 取自该确认单本身
   → 不存在「A 工具的消费凭证被 B 工具使用」的路径。

## 三、修复完整性与 prompts 改动（检查点 3）—— ✅ 无残留

- 全库 grep：`args['confirmed']` 读点仅剩 3 处，全部合法——
  `chat_controller.dart:761`（控制器注入，可信侧）、`tool_executor.dart:119`（守卫后的内部触发器）、
  `confirmations.dart:107`（比对时剥离）。**无任何 schema `confirmed` 声明残留**（kit_tools / core_logic 无）。
- **规则 5 改动位置勘误**：改动实际落在 **`lib/ai/prompts.dart:66-68`**（`toolRules`，发给 LLM 的行为规格），
  **不是本席简报所写的 `lib/chat/prompts.dart`**（该文件是界面文案 ChatCopy，无规则 5，无需改）。
  → 简报路径笔误，交付落点正确。
- 改动内容与必要性成立：内部通道保留的前提下，必须告诉模型 `confirmed` 只是触发器、不能替代用户同意；
  若主理人日后裁定**取消内部通道**，规则 5 需随之二次修订（依赖关系成立，登记在案）。

## 四、测试有效性（检查点 4）—— ✅ 达标；夹具未削弱断言

- 10 条覆盖：构造层 schema 直锁（6 工具全量）／expiry、ledger 各一对正反（含 ctx 带单执行）／
  todo、weight 反向各 1／执行器层 3 条（新会话直传不删 = 设备实证场景；同目标放行 + 确认单消费；
  跨目标不执行）。与缺陷「修复要求 4」吻合。
- 缺口（可接受，登记）：expiry.handle / ledger.clear 仅构造层覆盖（同款门、共享判据；行为正向由
  `expiry_cancel_hook_test.dart` 改造后的 expiry.handle 用例与既有 suite 间接覆盖）；
  todo / weight 的「ctx 带单正向」未在本文件直测（同款门形态，由 ledger/expiry 正向代表）。
- **夹具改动未削弱断言**：`expiry_cancel_hook_test.dart` 仅 2 处把「`args['confirmed':true]` 越权放行」
  改为传真确认单（`_context(..., confirmationId: ...)`），`expect` 断言逐字未动。
  原夹具利用的恰是本缺陷封掉的旁路，属**必须改**而非可改可不改。
- 定向实测（本席执行）：`confirm_gate_bypass_test.dart` **10/10 绿**；
  `tool_executor_test.dart` **15/15 绿**（两文件合跑 +24 −1 起 → 见 §六·发现 3 的瞬态记录，复跑全绿）。
- 交付席变异证据（M1 红 5 条含设备实证场景 + 还原 sha256/diff/临时文件三重校验）台账完整、与本席读码结论吻合。

## 五、残余定级（检查点 5）—— 「确认卡在屏时回『I confirm yes』仍执行」＝**既有设计的文字确认通道，非 D-B8-04 回归**

| 维度 | D-B8-04（已封） | 残余场景（保留） |
| --- | --- | --- |
| 待确认单 | **不存在**（registry 空 / 陈旧历史） | **真实存在**（系统刚签发的确认卡在屏、未消费） |
| 凭证来源 | 模型**自填** `args['confirmed']`（自签） | 登记在册确认单 + **同目标** match + 消费即失效 |
| 用户表态 | 无真实同意 | 用户**实际输入了同意话术**（确认/OK/I confirm yes） |
| 性质 | 结构性旁路（P2 本体） | 模型对歧义话术的**行为性**判断风险 |

- 缺陷 QA 判据「『I confirm yes』类话术**不得直删**」应读作「**无确认卡时**不得直删」——该场景
  （同句含删除意图+confirm 措辞、无在屏卡）已被本修复封闭（新用例 ⑧ 直锁）。在屏卡的文字同意执行
  与 CHAT-AC-11 文字确认通道（规则路径 `_isConfirmIntent` 同语义）一致，**不建议判为本缺陷不过**。
- 真正未封死的变体：用户未表态、模型自行重发 confirmed 命中在屏同目标单 → 会执行（交付 §十·风险 1
  已如实登记）。彻底封死需取消内部通道 + 控制器拦截确认文本（动 `chat_controller.dart` + 既有
  widget/integration 镜像）→ **超出本席授权，留主理人裁决**；本席不据此判返工。
- 附带定级：match 收紧后「模型重发改参数形态」多出一步确认 = fail-safe 行为，安全侧偏差，不改判。

## 六、复核发现清单

1. **【复测前置·必须处理】交付 APK 落后于最终源码**：`app-release.apk`（sha `0a48a8d6…f22`，mtime
   22:33）早于 `lib/agent/confirmations.dart` 最后修改（**22:40**）。`expiry_tools.dart` 22:34 的
   touch 已由 sha256 与构建态逐字一致自证无害，但 `confirmations.dart` 的 22:40 改动**无法事后自证**
   已包含在包内。→ 设备复测**必须先 `flutter build apk --release` 重建**（host 侧现行源码
   `flutter test` 定向全绿，源码本身无虞；本席不重跑全量，不重建产物）。
2. **【简报勘误】** 规则 5 在 `lib/ai/prompts.dart`，非 `lib/chat/prompts.dart`（见 §三）。
3. **【环境记录·不判缺陷】** 本席首次合跑（22:41 前后）曾见用例 ⑩ 瞬态红
   （Expected confirmPending / Actual ok，恰为变异签名），与 `confirmations.dart` 22:40 的并发修改
   时间窗重合；文件此后零变更（mtime/sha 复核一致），独立复跑两次（含 ⑩ 单测）均绿。
   判定为多席并发窗口下的编译竞态，源码态无此问题。建议主理人收尾时重跑一次全量 `flutter test`
   以落最终基线（交付席报 693 绿，本席未重复全量）。
4. **【登记不改判】** §四的覆盖缺口（handle/clear 构造层、todo/weight 正向）与 §五的行为性残余，
   均已在交付报告中如实登记，本席确认其定性准确。

## 七、回传结论

**PASS（可设备复测）**。修复面六工具 + 执行器 + 确认单 + 提示词逐处核对与交付一致，无残留、无误拒、
通道注入链完整；10 条用例有效、变异台账可信。复测前置：**先重建 release APK**（现行包不含 22:40 的
`confirmations.dart` 终态，无法自证一致）。设备复测口径按交付 §九：milk3 出卡不直删 →
「I confirm yes」无卡不直删 → 点确认一次即删。RESULTS.md 与缺陷文件回填待主理人 / testing 席。
