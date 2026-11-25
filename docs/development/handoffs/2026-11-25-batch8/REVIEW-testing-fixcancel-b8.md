# REVIEW-testing-fixcancel-b8 · D-B8-03 修复测试面独立复核（批 8 测试有效性席）

- 复核席：testing 席（independent · 通用席承载，fused testing 席模型不可用，偏差已登记）· 2026-11-25。
- 对象：缺陷 `docs/testing/defects/D-B8-03-confirm-cancel-button-noop.md`；
  回执 `docs/development/handoffs/2026-11-25-batch8/DELIVERY-fixcancel-b8.md`；
  测试 `cc_helper_app/test/chat/confirm_cancel_action_test.dart`（3 条）+
  修复 `cc_helper_app/lib/agent/card_helpers.dart`（`confirmCard()` 取消动作补 payload）。
- 方法：独立读码核对交互链路 + 自行做 **2 条变异**（与交付席 M1/M2 口径不同源、独立执行）逐条跑红 + 还原三重校验 + 单文件复跑。
- **结论：PASS**（3 条用例真实走通交互路径、断言钉住症状；变异逐条必红；还原 0 残留）。

---

## 一、逐条测试真实性（读码核对 · 全部走真实交互路径）

交互链路独立核对（不采信回执，逐环读码验证）：

```
result_card.dart:453/470  InkWell(Key('card-action-confirm_cancel')) → onTap → widget.onAction(action)
chat_page.dart:539        onAction: (action) => _onCardAction(entry, action)
chat_page.dart:568        → chatControllerProvider.notifier.onCardAction(action)
chat_controller.dart:718-721  case 'confirm_cancel' 读 payload['confirmationId'] → _cancelConfirmation(id)
chat_controller.dart:779-794  registry.consume(id) + 卡片原地迁移（cancelled / 已取消 / confirm 撤下 / actions 清空）
```

| # | 用例 | 层 | 真实性判定 | 症状断言（取消前后钉住） |
| --- | --- | --- | --- | --- |
| ① | 构造层 payload 直锁 | 纯单元 | 调真实 `confirmCard()`（非手搓 CardAction） | 取消动作 `payload['confirmationId'] == 'expiry.delete:E1'`；并钉 `confirm_accept` 形状一致（防再次分叉）。**锁定根因本体** |
| ② | widget 点「取消」 | widget（`CcHelperApp` 全量真实装配 + ScriptedLlmClient + 内存仓储） | **真路径**：真实输入框发话 → 真实 LLM 工具调用 → 真实执行器出确认卡（走 `expiry_tools.dart:599` 真实 `confirmCard`）→ 真实点按 → 真实控制器分支 → 真实 registry/数据层。**非只测构造/payload** | 前：`待确认` 在 + 确认单登记（`pending.length==1`）+ 运行时 payload 直锁；后：`已取消` 在、`待确认` 无、动作行清空、确认区撤下、`card.status==cancelled`、`statusLabel=='已取消'`、`registry.byId==null`、`removeCount==0`、物品数仍 1。**五组断言钉死缺陷症状三要素（卡片态 / 登记消费 / 数据无变更）** |
| ③ | widget 点「确认执行」回归 | widget（同②夹具） | 同②真路径 | 未同意 `removeCount==0`；确认后 `已删除一件物品 · 牛奶` 在、`待确认` 无、`removeCount==1`、物品清空、`registry.byId==null`。**确认通道不回退** |

结论：①②③均非「只测构造/payload」的假测试；②是本缺陷的**症状级**覆盖，走的是与设备 UI 完全同构的 widget 点按链路。

---

## 二、变异验证（复核席独立执行 · 与交付席变异不同源）

执行方式：`/tmp` 备份两文件 + sha256 记录 → 逐条变异 → 跑 `flutter test test/chat/confirm_cancel_action_test.dart` → `cp` 还原 → sha256 + `diff` 双校验。

| # | 变异 | 落点 | 期望 | 实测 |
| --- | --- | --- | --- | --- |
| **M1（复核席）** | 取消动作改回修复前：`const CardAction(id: 'confirm_cancel', label: '取消')`（payload 移除） | `card_helpers.dart` `confirmCard()` | 红 | **红（-2）**：① `Expected: 'expiry.delete:E1' / Actual: <null>`；② 运行时 payload 直锁同错。③ 仍绿（确认通道不受影响，符合隔离预期） |
| **M2（复核席）** | **consume 后不改卡片态**：`_cancelConfirmation` 在 `registry.consume` 后、卡片迁移前提前 return（`if (confirmationId.isNotEmpty) return;`） | `chat_controller.dart:779` | 红 | **红（-1）**：② `Found 0 widgets with text "已取消"` → 卡片仍停「待确认」。①③绿（payload 形状正常）→ **证明行为断言独立于形状断言、能抓控制器侧回退** |

> M1 验证「payload 形状断言」锁根因；M2 验证「行为断言（已取消 / 登记消费 / 无数据变更）」不依赖形状断言也能抓住症状回退。两条变异覆盖修复的两个失效方向（生产端漏传 / 消费端不迁移），互补成立。

**还原校验（0 残留）**：

| 项 | 结果 |
| --- | --- |
| `sha256(lib/agent/card_helpers.dart)` 还原后 | `3db5dfd77304a5f97aeb277af9ffc45e8c15a3d3dc6661902a980e52b39545cb` —— 与交付回执 §七登记的修复态 hash **逐字一致** |
| `sha256(lib/chat/chat_controller.dart)` 还原后 | `f1610c36dbff48f32d9190903046df143cd9e9a79ee73c0dd076275405b78d7f` —— 与本席变异前记录一致 |
| `diff` vs 备份 | 两文件均 **0 行差异**（退出码 0） |
| 还原态复跑单文件 | `00:01 +3: All tests passed!`（3 绿） |
| 临时文件 | 备份 / hash 记录 3 个 `/tmp/dbb803_review_*` 均已删除 |
| git 工作区 | 本席仅动过上述两文件且已还原；工作区其余未提交改动为其他席位既有（kit/prefs/data 等，回执 §0 已登记），本席未触碰 |

---

## 三、覆盖缺口定级

### 3.1 「只执行一次」断言强度 —— **达标**

- 用例③用 `_CountingExpiryRepository` 覆写 `remove` 以**执行次数**断言（`removeCount==0 → 1`），而非列表长度 —— 免疫「删了又加回来」型假绿，强度高于常规写法。
- 本文件未做「同卡双击」防重入 widget 断言；但该防线在**执行器层已有独立覆盖**：`test/agent/tool_executor_test.dart:310`「同一确认单执行两次 → 第二次复述，不重复删」（`ExecutionScope.confirmation` 幂等作用域）。分层成立，**不构成缺口**。

### 3.2 四模块共用 `confirmCard()` 的覆盖 —— **构造层已锁，widget 层为可选补强（低优先）**

调用点核实（`grep -rn "confirmCard(" lib`，共 **6 处**）：

| 调用点 | 模块 |
| --- | --- |
| `expiry_tools.dart:599 / 857` | expiry |
| `ledger_tools.dart:717 / 906` | ledger |
| `todo_tools.dart:676` | todo |
| `weight_tools.dart:626` | weight |

覆盖现状：

- **构造层**：修复本体在 `confirmCard()` 单点（payload 只依赖 `confirm.confirmationId`，与 module 无关）→ 用例①已**模块无关地**锁死该行；交付回执「一次修复覆盖四模块」的推断**成立**。
- **既有引用核实**：`tool_flow_widget_test.dart:139` 经真实工具路径间接走过 `confirmCard`（确认通道，expiry）；`tool_executor_test.dart:283/310` 执行器层确认门（expiry）；`result_card_test.dart:200` 的 `confirm_cancel` 是**手搓 CardAction**（只测按钮渲染 + accept 点按，不经 `confirmCard`、不点取消）→ 对本缺陷无覆盖贡献，但也不冲突。
- **缺口（如实定级：低 · 可选）**：ledger / todo / weight 三模块**没有**各自的 widget「取消」用例；控制器 `case 'confirm_cancel'` 与迁移逻辑为四模块共用同一条 → 复现「模块特有的取消失效」需要模块侧分支分叉才可能，当前风险很低。**不阻塞 PASS**；如需补，最小项为三模块各一条 widget 取消用例（照抄用例②夹具换模块），或合并为一条跨模块参数化构造断言。
- 交付席已如实登记同一残余（回执 §十），与复核结论一致。

### 3.3 其他缺口核查

- 「多单并存取消指向」：修复后由每卡自身 payload 精确指向，本文件未造多单夹具 —— 回执 §十已登记，风险低，不阻塞。
- 按钮「取消」后无 agent 文字反馈：既有行为（文字话术仅在文字意图通道），不在本缺陷范围，回执已登记口径。

---

## 四、复跑记录（复核席实测）

| 命令 | 结果 |
| --- | --- |
| `cd cc_helper_app && flutter test test/chat/confirm_cancel_action_test.dart`（修复态 · 复核席复跑） | `00:01 +3: All tests passed!` |
| 同文件（M1 变异态） | `+0 -2: Some tests failed.`（①②红） |
| 同文件（M2 变异态） | `+1 -1: Some tests failed.`（②红） |
| 同文件（还原后） | `00:01 +3: All tests passed!` |

> 全量 683 绿、analyze 0、守卫双绿由交付席实测（回执 §五）；本席单文件独立复跑与其一致，未重复跑全量（本机资源约束 · 按层最小验证）。
> 真机 / AVD 取消路径复测仍为 **NOT-RUN**（本席同样不碰设备）→ 维持交付回执 §十「由主理人执行」的口径，不因本 PASS 而豁免。

---

## 五、结论

**PASS。**

- 3 条用例全部走真实交互路径（widget 点按 → `onCardAction` → `_cancelConfirmation` → registry/数据层），断言钉住缺陷症状三要素（卡片迁移「已取消」/ 确认单被消费 / 数据零变更），且形状断言（① + ②运行时直锁）与行为断言（②③）双层互补；
- 复核席 2 条独立变异（payload 还原为空 / consume 后不迁移卡片态）逐条必红，还原 0 残留（sha256 与交付登记逐字一致 + diff 0 + 复跑 3 绿）；
- 「只执行一次」以执行计数断言，强度达标；执行器层幂等另有独立覆盖；
- 四模块共用构造已模块无关锁定；ledger/todo/weight 的模块级 widget 取消用例列为**可选补强（低优先）**，不阻塞。

**可选补项（不阻塞，供排期）**：① ledger/todo/weight 各一条（或一条参数化）widget 取消用例；② 「多单并存」widget 夹具一条（验证取消精确指向目标卡）。

—— 复核席（testing · independent）不 commit、不改业务与测试文件、未碰设备；本文件为唯一产出。
