# REVIEW-correct-fixcancel-b8 · D-B8-03 修复正确性复核（correct 席）

> 复核席：**correct（通用席承载，fused correct 席 401 认证失败，偏差已登记）** · 2026-11-25。
> 复核对象：`docs/testing/defects/D-B8-03-confirm-cancel-button-noop.md` 的修复
> （交付回执 `DELIVERY-fixcancel-b8.md`）。
> 方法：**只读代码与测试，独立逐行核链路，不采信回执结论**；定向跑 2 个测试文件。
> 结论：**PASS（可进设备复测）**。

---

## 一、根因链路逐行核（独立读代码）

| # | 环节 | 实际代码（复核时工作区） | 结论 |
| --- | --- | --- | --- |
| 1 | 生产端补 payload | `card_helpers.dart:120-124`：`CardAction(id: 'confirm_cancel', label: '取消', payload: <String, Object>{'confirmationId': confirm.confirmationId})`，与 `confirm_accept`（:115）**同款形状** | ✅ 根因堵住 |
| 2 | 控制器取单 | `chat_controller.dart:718-721`：`case 'confirm_cancel'` 读 `payload['confirmationId']?.toString() ?? ''` → 现在取到真实 id；该分支相对 HEAD **零改动**（`git diff` 无 confirm_cancel hunk） | ✅ 生产端漏传补齐即闭环 |
| 3 | 消费登记 | `_cancelConfirmation`（:779-794）第一行 `registry.consume(id)`；`confirmations.dart:80-82` = `removeWhere((item) => item.confirmationId == id)`，**按 id 精确移除** | ✅ 确认单被消费 |
| 4 | 卡片原地迁移 | `_cardEntryByConfirmation`（登记于 `_onToolResult` :660-661）→ `remove(id)` 命中 entry → `copyWith(status: cancelled, statusLabel: '已取消', confirm: null + clearConfirm: true, actions: const [])` → `_update` | ✅ 待确认 → 已取消，动作行/确认区撤下 |
| 5 | 通道对照 | 文字「取消」意图走 `_latestPending()`（:815-818），与 payload 无关 → 本次修复不触碰该通道 | ✅ 无回归面 |

**空串路径是否残留**：全仓 `grep confirm_cancel` → 生产侧只有 `card_helpers.dart`（构造）与
`chat_controller.dart`（消费）两处；六处调用点全部经唯一 `confirmCard()` → payload **恒非空**，
`consume('')` 空转路径对该通道**不可达**。

## 二、新问题排查（共用面 / const / 幂等）

1. **confirmCard 调用方（全部 6 处，四模块共用）**：`expiry_tools.dart:599/857`、
   `ledger_tools.dart:717/906`、`todo_tools.dart:676`、`weight_tools.dart:626` → 一次修复覆盖四模块，
   无旁路构造点。回执§九口径属实。
2. **const 改动影响**：仅该一个 `CardAction` 去 const（payload 依赖入参，本就不可 const）；
   外层 `actions` 列表本就是非常量字面量，`CardAction` 类构造函数仍为 const（其他调用点不受影响）
   → 无编译/等值依赖问题。
3. **copyWith / clearConfirm**：`cards.dart:293` `confirm: clearConfirm ? null : (confirm ?? this.confirm)`
   → `clearConfirm: true` 显式清空确认信息（连 `confirm: null` 一起传，语义双保险）；
   `actions: const []` 清空动作行 → 取消后按钮不可再点，与用例②断言一致。
4. **重复取消（幂等）**：第二次 → `consume(id)` 对空集 no-op；`_cardEntryByConfirmation.remove(id)`
   返回 null → :782 提前 return → 无副作用。
5. **取消后再确认**：`byId(id)` 已为 null → `_confirmAndRun` :760 提前 return → **原工具不会执行**
   （且取消时动作行已清空，UI 上无按钮可点）→「只执行一次」语义保持。
6. **多单并存指向**：消费与迁移均按 payload id 精确匹配 → 不会误取消/误迁移别的卡
   （比缺陷前的「静默无效」更精确）。
7. **细节观察（非缺陷）**：`_cancelConfirmation` 先消费登记再查卡片映射；映射缺失时登记仍被正确清理
   （取消意图已达成），方向合理。

## 三、测试有效性（读用例 + 实跑）

| # | 用例 | 复核判定 |
| --- | --- | --- |
| ① | 构造层 payload 直锁（cancel + accept 形状一致） | ✅ 真实断言，锁根因形状 |
| ② | widget 取消：走**真实点按路径**（`CcHelperApp` + ScriptedLlmClient → 发消息 → 待确认卡 → tap `Key('card-action-confirm_cancel')`；`result_card.dart:453/470` `onAction` → `chat_page.dart:539/568` → `controller.onCardAction`）→ 断言卡片迁移（已取消出现 / 待确认·不可撤销行·动作行消失 / status 枚举 / confirm=null）+ `registry.byId == null` + **无数据变更**（`removeCount == 0` **用执行计数而非列表长度**，防「删了又加回」假绿 + 物品数仍 1） | ✅ 点按路径实测通到控制器；断言到位 |
| ③ | widget 确认回归：`removeCount == 1`（**只执行一次**）+ 卡片迁移 + 确认单消费 | ✅ 通道回归不回退 |

**实跑证据（本席独立执行，非转抄）**：

- `flutter test test/chat/confirm_cancel_action_test.dart` → **+3: All tests passed!**
- `flutter test test/chat/tool_flow_widget_test.dart`（既有确认门镜像）→ **+3: All tests passed!**（未改、全绿）
- 跑前跑后 `sha256(card_helpers.dart)` = `3db5dfd77304a5f97aeb277af9ffc45e8c15a3d3dc6661902a980e52b39545cb`
  → 与回执§七「还原态」哈希逐字一致 → **本席实测即在修复态上进行，0 变异残留**。

## 四、复核过程环境观察（登记，非本修复缺陷）

复核期间（22:15 前后）观察到 `card_helpers.dart` 出现**一次瞬时变异窗口**（`git diff` 捕获到
「MUTATION M1: payload removed」态），数秒后自愈为修复态；`/tmp/dbb803_review_*.bak`（22:15）
表明**另一复核会话正在并行做同型变异核验**。已按全局约定跨会话协调留痕：本席未动其备份、
未并行起栈、定向单测均在哈希校验为修复态后执行。**结论不受影响**，但提示 batch8 收尾期
避免多会话同时对同文件做变异类操作。

## 五、残余风险定级（P3，可登记）

| # | 项 | 定级 | 说明 |
| --- | --- | --- | --- |
| 1 | 按钮通道取消后**无 agent 文案**反馈（仅卡片态迁移；文字通道才有「好，那就不动了」） | **P3（既有行为，非本次引入）** | 属文案口径，如产品要求按钮通道同权反馈 → 另开口径改控制器 |
| 2 | ledger / todo / weight 三模块确认卡取消**未逐一 widget 复测** | **P3** | 六处共用同一 helper + 同一控制器分支，构造层已被用例①按形状直锁（helper 与模块无关）→ 风险低 |
| 3 | 多条待确认并存的**取消指向**无专项 widget 用例 | **P3** | 逻辑上已按 id 精确消费/迁移（比缺陷前更精确）；夹具可造未造 |
| 4 | 回执§三写「+7/−1」，实际 `git diff --stat` 为 **+8/−1**（3 注释 + 5 代码） | **P3（文档计数笔误）** | 不影响代码与结论 |
| 5 | 设备/AVD 复测 NOT-RUN | — | 简报不碰设备 → 由主理人按回执§七步骤执行（本复核不覆盖） |

## 六、结论

**PASS（可进设备复测）**。

- 根因修复成立且为最小改动（唯一生产改动 = 取消动作补 payload；控制器/协议/依赖零改动）；
- 四模块共用面一次覆盖，无旁路；const/copyWith/幂等无新问题；
- 3 条新用例真实有效（构造直锁 + 真实点按路径 + 执行计数防假绿），本席实跑 2 个文件全绿；
- P3 残余 4 项可登记，不阻塞；设备复测由主理人执行（「delete the milk2 item → 点『取消』→
  转『已取消』且 milk2 仍在 → 再点『确认执行』→ 一次即删」）。
