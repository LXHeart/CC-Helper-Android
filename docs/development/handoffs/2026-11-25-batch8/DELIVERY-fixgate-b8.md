# DELIVERY-fixgate-b8 · 批 8 缺陷修复（D-B8-04 确认门可被模型自行传 `confirmed:true` 绕过）

> 交付席：客户端实现席 **client-b8-fixgate**（`fused-android-client`）· 2026-11-25。
> 缺陷：`docs/testing/defects/D-B8-04-confirm-gate-model-bypass.md`（P2 · 修复轮次 **fix-attempt-1**）。
> 基线：HEAD `19cceb7` + 工作区既有未提交改动（data / kit / parser / prefs / fixcancel 等席 —— **本席未碰**）。
> 状态：**根因复核成立**（代码 + 运行时双证）→ **门禁判据换源**（模型可自填参数 → 系统确认单）落地；
> 新增 **10 条**回归用例；**全量 693 测试绿**（基线 **683** + 本席 **10**）；`flutter analyze` **0**；守卫双绿；
> **变异 1 条逐条红（红 5 条）+ 还原 0 残留**。
> **未做**：设备 / AVD 复验（简报「不碰设备/模拟器」→ 由主理人执行，步骤见 §九）；
> **不签独立 QA 结论**（本席只报实现 + 自测 + 变异证据）。

---

## 一、根因复核（**成立**，与缺陷文件所述逐条吻合）

### 1.1 代码定位（修复前）

| 缺陷文件所述 | 实际代码（修复前） | 结论 |
| --- | --- | --- |
| 确认门工具把 `confirmed` 暴露进**模型可见 schema** | 六个 `needsConfirm: true` 工具的 `jsonSchema.properties` 里都有 `'confirmed': {type: boolean}` | ✅ 属实（`expiry_tools.dart` 2 处 / `ledger_tools.dart` 2 处 / `todo_tools.dart` 1 处 / `weight_tools.dart` 1 处 = **6 处**） |
| `execute` 里**只信** `args['confirmed']` | 六处都是 `final confirmed = asBool(args['confirmed']) ?? false;` | ✅ 属实 |
| 真实凭证是 `ctx.confirmationId`（`_confirmAndRun` 注入） | `chat_controller.dart:757-776` `_confirmAndRun` → `_toolContext(..., confirmationId: confirmationId)`；工具侧读到的 `ctx.confirmationId` 形同虚设 | ✅ 属实 |
| → 模型可自行构造 `args['confirmed']` 绕过前者 | 执行器 `tool_executor.dart:113` 只在 `args['confirmed']` 为真**且**能匹配到待确认单时才绑定 `ctx.confirmationId`；**匹配不到时**（新会话 / registry 空）→ `ctx.confirmationId` 仍为空 → 但**工具门只看 args** → **直接删** | ✅ 属实（= 设备实证「无确认卡直删 milk2 / yogurt」） |

### 1.2 为什么「新会话」也能直删（缺陷文件场景 1 的补齐）

设备现象是**新会话**（registry 内存态为空）也能直删。代码路径：

```
模型 tool_calls: expiry.delete {id: 'milk2', confirmed: true}
  → 执行器：args['confirmed'] 为真 → match() 找不到待确认单 → **不绑定** ctx.confirmationId
  → 工具门：asBool(args['confirmed']) == true → **确认通过** → 直接 remove()
```

→ 根因不在「有没有待确认单」，而在**门认错了凭证**（认模型可自填的参数，不认系统登记的确认单）。

### 1.3 运行时实证（修复前，变异复现）

把 `ExpiryDeleteTool` 改回修复前形态（schema 恢复 `confirmed` + 门改回 `asBool(args['confirmed'])`）→ 跑本席新增用例：
**红 5 条**（详见 §七）：schema 断言、直传 `confirmed:true` 未删、带确认单未执行、执行器「新会话」场景、跨目标场景
→ 与设备复现现象**逐条吻合**。

> 证据等级：**代码级 + 运行时**（host 端测试，非真机）。
> **真机 / AVD 复验 NOT-RUN**（简报「不碰设备/模拟器」）→ 见 §九。

---

## 二、修复口径（**门禁判据换源** · 最小改动 · 不改协议 · 不新增依赖）

| # | 口径 | 落点 |
| --- | --- | --- |
| 1 | **schema 删除 `confirmed`**（模型不可见、不可传） | 六个确认门工具的 `jsonSchema` |
| 2 | **门只认确认单**：`final confirmed = ctx.confirmationId != null && ctx.confirmationId!.isNotEmpty;`；`args['confirmed']` **一律忽略**（防御纵深，注释留在原读取处） | 同上六个工具 |
| 3 | 新待确认单的 id **一律由目标派生**（`expiry.delete:<record.id>` 等），不再继承外来 id → 避免「拿别处的确认单开出新卡」 | 同上六个工具 |
| 4 | **内部再执行通道保留但标注 internal-only**：`args['confirmed']` 只是**触发器**，真正的凭证是**登记在册的待确认单**；控制器已注入 `ctx.confirmationId` 时**不再另行绑定**（以控制器的单为准） | `lib/agent/tool_executor.dart` |
| 5 | **确认单只对签发它的那次调用有效**：`match()` 收紧为「同工具 + 参数一致（忽略 `confirmed`）」→ 模型拿别处的确认单去动**另一条**记录 → 匹配不上 → 不执行 | `lib/agent/confirmations.dart` |
| 6 | 提示词口径同步：告诉模型 `confirmed` **只是触发已登记的确认单**、**不能替代用户同意**（没有确认单时带 `confirmed` 也不会执行） | `lib/ai/prompts.dart` 第 5 条 |
| 7 | **不动** `chat_controller.dart`（`_confirmAndRun` / 规则路径文字确认已按要求经 `ctx.confirmationId`；该文件另有他席在改，**不碰**） | — |
| 8 | 零新增依赖（`pubspec.*` 未动）、零新原语 | — |

### 2.1 三个执行通道的凭证核对（缺陷 §修复要求 2 / 3）

| 通道 | 入口 | 凭证 | 结论 |
| --- | --- | --- | --- |
| 确认卡「确认执行」 | `chat_controller.onCardAction('confirm_accept')` → `_confirmAndRun(id)` | `ctx.confirmationId = id` | ✅ **已满足**，未改 |
| 规则路径文字确认（「确认」等） | `_handleRuleMessage` → `_isConfirmIntent` → `_confirmAndRun(pending.confirmationId)` | 同上（**同一个确认单**） | ✅ **已满足**，未改 |
| LLM 路径文字确认（模型重发同一工具） | `tool_executor` 内部通道：`args['confirmed']` 为真 → `match()` 命中**登记在册**的待确认单 → 绑定 `ctx.confirmationId` | 待确认单（系统登记）+ 目标一致 | ⚠️ 保留但收紧（见 §二·4/5 与 §八·风险 1） |

---

## 三、改动文件清单（**全部未提交**）

> 本席**不 git commit**（简报 §一），提交由主理人执行。
> **未碰**：`lib/chat/**`（含 `chat_controller.dart`）、`lib/storage/**`、`lib/settings/**`、
> `lib/data_center/**`、`lib/core_logic/**`、`lib/agent/tools/kit_tools.dart`、
> `lib/agent/tools/tool_registry_impl.dart`、`android/`、`pubspec.*`、`tools/**`、
> `docs/`（除本报告）、`test/`（除下表两个文件）。

| 文件 | 性质 | 内容 |
| --- | --- | --- |
| `cc_helper_app/lib/agent/tools/expiry_tools.dart` | **改 2 工具** | `ExpiryDeleteTool`（schema :563 / 门 :587）、`ExpiryHandleTool`（schema :823 / 门 :847）：删 `confirmed` 属性；门改 `ctx.confirmationId` 非空；新单 id 由目标派生 |
| `cc_helper_app/lib/agent/tools/ledger_tools.dart` | **改 2 工具** | `LedgerDeleteTool`（schema :680 / 门 :704）、`LedgerClearTool`（schema :887 / 门 :896）：同上 |
| `cc_helper_app/lib/agent/tools/todo_tools.dart` | **改 1 工具** | `TodoClearCompletedTool`（schema :653 / 门 :662）：同上 |
| `cc_helper_app/lib/agent/tools/weight_tools.dart` | **改 1 工具** | `WeightDeleteTool`（schema :589 / 门 :613）：同上 |
| `cc_helper_app/lib/agent/tool_executor.dart` | **改 1 处**（+9/−2） | 内部再执行通道注释化（internal-only）+ `ctx.confirmationId` 已在（控制器注入）时**不再另行绑定** |
| `cc_helper_app/lib/agent/confirmations.dart` | **改 1 处 + 2 个私有函数**（+25/−7） | `match()` 收紧为「同工具 + 参数一致（忽略 `confirmed`）」；新增 `_sameArgs` / `_withoutConfirmed`（用 `canonicalJson` 比对，键序无关） |
| `cc_helper_app/lib/ai/prompts.dart` | **改 1 句**（+3/−2） | 工具规则第 5 条：`confirmed` 只是触发已登记的确认单、不能替代用户同意 |
| `cc_helper_app/test/agent/confirm_gate_bypass_test.dart` | **新建**（**10 条**） | 见 §四 |
| `cc_helper_app/test/notify/expiry_cancel_hook_test.dart` | **改 2 处** | 测试基建：直调 `ExpiryHandleTool` / `ExpiryDeleteTool` 的两条用例改传**确认单**（`_context(..., confirmationId: ...)`），不再靠 `args['confirmed']` 放行 |
| `docs/development/handoffs/2026-11-25-batch8/DELIVERY-fixgate-b8.md` | **新建** | 本报告 |

> **为什么改 `confirmations.dart` / `tool_executor.dart`（共享文件）**：缺陷的根因链是
> 「模型自填参数 → 制造确认单 → 越过确认卡」。只把**工具门**换成确认单后，
> 「模型拿**别处**的确认单去动**另一条**记录」仍可执行（旧 `match()` 在目标对不上时
> 直接返回该工具的**任意**待确认单）→ 必须同步收紧**确认单与调用的对应关系**。
> 两处都是**收窄**（只会更少执行），既有 683 条用例**零改动全绿**。

---

## 四、测试清单与计数变化

### 4.1 新增用例（`test/agent/confirm_gate_bypass_test.dart` · **10 条**）

| # | 用例 | 层 | 覆盖 / 断言要点 |
| --- | --- | --- | --- |
| ① | `六个确认门工具的 schema 不再暴露 confirmed（模型不可见、不可传）` | 纯单元 | 六个 `needsConfirm: true` 工具的 `jsonSchema.properties` **不含** `confirmed` 键（根因直锁） |
| ② | `expiry.delete：模型直传 confirmed:true（ctx 无确认单）→ 出确认卡、数据未删` | 工具层 | `status == confirmPending` + `card.kind == confirm` + `followUp is ConfirmFollowUp` + **物品数不变** |
| ③ | `expiry.delete：ctx 带确认单 → 执行一次、数据已删（确认通道不回退）` | 工具层 | `status == ok` + 目标件消失 + 其余在 |
| ④ | `ledger.delete：模型直传 confirmed:true（ctx 无确认单）→ 出确认卡、数据未删` | 工具层 | 同 ②（账目笔数不变） |
| ⑤ | `ledger.delete：ctx 带确认单 → 执行一次、数据已删（确认通道不回退）` | 工具层 | 同 ③ |
| ⑥ | `todo.clear_completed：模型直传 confirmed:true → 出确认卡、已完成待办仍在` | 工具层 | `confirmPending` + 已完成待办**未被清除** |
| ⑦ | `weight.delete：模型直传 confirmed:true → 出确认卡、记录仍在` | 工具层 | `confirmPending` + 体重记录**未被删** |
| ⑧ | `新会话：模型直传 confirmed:true 且无待确认单 → 出确认卡、数据未删` | 执行器层 | **设备实证场景复刻**：执行器 + 工具全链路 → `confirmPending` + 两件物品都在 |
| ⑨ | `有待确认单且同目标 → 执行一次、数据已删（文字确认通道仍通）` | 执行器层 | 先出卡（登记待确认单）→ 模型带 `confirmed` 重发 → `ok` + 删一条 + **确认单被消费** |
| ⑩ | `有待确认单但换目标 → 不执行（确认单只对签发它的那次调用有效）` | 执行器层 | 待确认单是 E1、模型要删 E2 → `confirmPending` + **两件都还在**（跨目标旁路已封） |

> 夹具沿用既有基建：`InMemoryExpiryRepository` / `InMemoryLedgerRepository` /
> `InMemoryTodoRepository` / `InMemoryWeightRepository` + `TransitionalKitService`
> （与 `test/agent/tool_executor_test.dart` 同款）；执行器层用 `buildDefaultToolRegistry()`
> + `ExecutionLedger` + `ConfirmationRegistry`。
> **新增文件而不改既有文件**：便于「缺陷 ↔ 用例」逐条追溯，且不与他席既有用例争同一文件。

### 4.2 计数变化

| 项 | 修复前（基线） | 修复后 | 差 |
| --- | --- | --- | --- |
| **全量** `flutter test` | **683** | **693** | **+10** |
| `test/agent/confirm_gate_bypass_test.dart` | 不存在 | **10** | +10 |
| `test/notify/expiry_cancel_hook_test.dart`（既有钩子用例） | 5 | **5（改 2 处夹具，全绿）** | 0 |
| `test/agent/tool_executor_test.dart`（既有确认门镜像） | 既有 | **既有（未改、全绿）** | 0 |
| `test/chat/tool_flow_widget_test.dart` / `integration_test/tool_flow_test.dart`（LLM 重发镜像） | 既有 | **既有（未改、全绿）** | 0 |

---

## 五、门禁自测（**实测 · 原始输出摘要**）

| 项 | 命令 | 原始输出摘要 |
| --- | --- | --- |
| **全量回归** | `flutter test` | `00:41 +693: All tests passed!`（**693 条全绿**；基线 683 + 本席 10） |
| **静态检查** | `flutter analyze` | `Analyzing cc_helper_app...` / `No issues found! (ran in 3.8s)`（**0**） |
| **令牌守卫** | `dart run tool/check_tokens.dart` | `源文档：浅色 71 项 / 深色 71 项` + `工程侧：浅色 71 项 / 深色 71 项` + `结果：✅ 71×2 = 142 项逐名逐值一致` |
| **裸色守卫** | `dart run tool/scan_bare_colors.dart` | `白名单：lib/tokens/app_tokens.dart；豁免值：#ffffff` + `结果：✅ 0 违规（lib/ 内无令牌表外的十六进制色值字面量）` |
| **定向（本席文件）** | `flutter test test/agent/confirm_gate_bypass_test.dart` | `00:00 +10: All tests passed!`（**10 条全绿**） |

---

## 六、构建产物（release 重建 + 门禁）

| 项 | 值 |
| --- | --- |
| **新 sha256** | `0a48a8d68ecb34411d33a07e03b7a11fb232ece80a4b19fdba209956daa5ef22` |
| 旧 sha256（缺陷文件所述构建 `b4ec41ee`） | `b4ec41ee2d3a78bf6dd09b96c8a025708d8fb829e1c39ba6fa069307e8ae3ecd` |
| 产物路径 | `/Users/LXH/claude/CC-Helper-Android/cc_helper_app/build/app/outputs/flutter-apk/app-release.apk`（59,013,316 B ≈ 59.0MB） |
| 构建命令 | `flutter build apk --release` → `✓ Built build/app/outputs/flutter-apk/app-release.apk (59.0MB)`（Gradle `assembleRelease` 42.1s） |
| **通知图标门禁** | `aapt2 dump resources .../app-release.apk \| grep -c drawable/ic_notification` → **1**（build-tools 37.0.0）✅ |
| **未 commit** | ✅ 工作区未提交（`git status`：本席 8 个代码/测试文件 + 本报告；其余为他席改动） |

> 构建在**所有源码改动完成之后**执行；其后仅做过一次「变异 → 还原」，还原后
> `expiry_tools.dart` 的 sha256 与构建前**逐字一致**（见 §七）→ 产物与源码一致。

---

## 七、变异台账（**1 条 · 逐条红 · 还原 0 残留**）

> 执行方式：备份（`/tmp/dbb804_expiry_tools.fixed.dart`）→ 改一处（`ExpiryDeleteTool`
> 恢复修复前形态：schema 加回 `confirmed` + 门改回 `asBool(args['confirmed'])`）→
> 跑本席用例 → `cp` 还原 → **sha256 + `diff` + 临时文件清理** 三重校验。

| # | 变异 | 期望 | 实测 | 红了哪条 |
| --- | --- | --- | --- | --- |
| **M1** | **把 `ExpiryDeleteTool` 改回修复前**（schema 恢复 `confirmed` + 门改回 `args['confirmed']`） | 红 | **红（5 条 / 10）** | ① 构造层：`Expected: false / Actual: true`（schema 又有 `confirmed`） ② expiry 直传 `confirmed:true`：`Expected: ToolStatus.confirmPending / Actual: ToolStatus.ok` ③ expiry 带确认单：`Expected: ToolStatus.ok / Actual: ToolStatus.confirmPending`（证明判据确实换成了确认单） ④ 执行器「新会话」：`Expected: ToolStatus.confirmPending / Actual: ToolStatus.ok`（**设备实证场景**） ⑤ 执行器「换目标」：`Expected: ToolStatus.confirmPending / Actual: ToolStatus.ok` |

**还原校验（0 残留）**：

| 项 | 还原前（变异态） | 还原后 | 结论 |
| --- | --- | --- | --- |
| `sha256(lib/agent/tools/expiry_tools.dart)` | 与下表不同 | `e67c70bc80d76e02f60fd2f3c5741612c0281b35d246147d058703844cb856c7` | ✅ 与构建时逐字一致 |
| `diff` vs 修复态备份 | — | **0 行差异**（`diff` 退出码 0） | ✅ **0 残留** |
| 临时文件 | `/tmp/dbb804_expiry_tools.fixed.dart` | **已删除**（`ls /tmp \| grep dbb804` → 无命中） | ✅ **0 残留** |
| 还原态复跑 | — | 本席 10 条**全绿**；`flutter test` **693 绿**；`flutter analyze` **0** | ✅ |

---

## 八、冻结 diff（**关键 hunk 前后对照**）

> ⚠️ 本改动**无密钥、无配置、无协议字段**；以下为生产代码改动要点（`git diff` 全文见工作区）。

### 8.1 工具门（六个工具同款 · 以 `expiry_tools.dart` 为例）

**前**（修复前）：

```dart
      'confirmed': <String, Object>{
        'type': 'boolean',
        'description': '用户已明确同意时置 true（由确认门流程带入）。',
      },
    ],
  };
  ...
    final confirmed = asBool(args['confirmed']) ?? false;
    if (!confirmed) {
      final confirmationId = ctx.confirmationId ?? 'expiry.delete:${record.id}';
```

**后**（修复后）：

```dart
      // ⚠️ **D-B8-04**：**不再**暴露 `confirmed` —— 那是模型可自填的参数，
      //   模型自行传 true 就能绕过确认卡（设备实证：直删 milk2 / yogurt）。
      //   「用户已同意」的凭证是**确认单**（`ctx.confirmationId`，系统登记）。
    ],
  };
  ...
    // ⚠️ **D-B8-04**：确认凭证 = **确认单**（`ctx.confirmationId`，系统登记），
    //   **不是**模型可自填的 `args['confirmed']`（模型传 true 就能绕过确认卡直删）。
    //   `args['confirmed']` 即便传入也**一律忽略**（防御纵深）。
    final confirmed = ctx.confirmationId != null && ctx.confirmationId!.isNotEmpty;
    if (!confirmed) {
      final confirmationId = 'expiry.delete:${record.id}';
```

### 8.2 `lib/agent/tool_executor.dart`（内部通道 · internal-only）

```dart
    // 确认门（**内部**再执行通道）：`args['confirmed']` 只是**触发器**，不是凭证 ——
    //   模型自填 true **不构成**「用户已同意」（D-B8-04：模型可借此绕过确认卡直删）。
    //   真正的凭证是**登记在册的待确认单** → 命中才绑定 `ctx.confirmationId`
    //   （工具门只认确认单；且待确认单必须与本次调用**同目标**才命中）。
    //   ⚠️ `ctx.confirmationId` 已由控制器注入（确认卡「确认执行」/ 规则路径文字确认）
    //   → 以控制器给的确认单为准，不再另行绑定。
    var scope = invocation.scope;
    final aliasScopes = <String>[...invocation.aliasScopes];
    var ctx = invocation.ctx;
    final hasConfirmation = ctx.confirmationId != null && ctx.confirmationId!.isNotEmpty;
    if (!hasConfirmation && (asBool(invocation.args['confirmed']) ?? false)) {
```

### 8.3 `lib/agent/confirmations.dart`（确认单只对签发它的那次调用有效）

```dart
  PendingConfirmation? match(String toolId, Map<String, Object> args) {
    for (final item in _pending.reversed) {
      if (item.toolId != toolId) continue;
      if (_sameArgs(item.args, args)) return item;
    }
    return null;
  }
...
bool _sameArgs(Map<String, Object> a, Map<String, Object> b) {
  return canonicalJson(_withoutConfirmed(a)) == canonicalJson(_withoutConfirmed(b));
}
```

### 8.4 `lib/ai/prompts.dart`（模型侧口径）

```
5. 不可逆操作（删除、清空、终局归档）先由工具给出确认门，等用户**明确同意**后再带
   confirmed 执行；confirmed 只是**触发**系统里已登记的确认单，**不能**替代用户同意
   （没有确认单时带 confirmed 也不会执行；⚠️ D-B8-04）；用户没有答复就不执行。
```

---

## 九、影响范围

| 受影响面 | 影响 |
| --- | --- |
| 六个确认门工具的 `execute` | 放行条件从「模型自填 `args['confirmed']`」换成「**系统确认单** `ctx.confirmationId` 非空」→ **模型无法自签确认**；工具 id / 描述 / 卡片文案 / 确认问句 / 不可撤销提示**均未变** |
| 六个确认门工具的 `jsonSchema` | **不再**把 `confirmed` 交给模型 → 模型可见的工具参数少一个（`id` / `keyword` / `date` 不变） |
| 确认卡「确认执行」按钮通道 | **零改动**（`_confirmAndRun` 已注入确认单；本席未碰 `chat_controller.dart`） |
| 规则路径文字确认（「确认 / 确定 / 好 / 可以 / 删吧 …」） | **零改动**（同一个 `_confirmAndRun` → 同一个确认单） |
| LLM 路径文字确认（模型重发同一工具） | **保留但收紧**：`args['confirmed']` 只作触发器 → 必须命中**登记在册且目标一致**的待确认单才放行；控制器已注入确认单时以控制器为准 |
| 幂等作用域（`confirm:<确认单 id>`）/ 落库通道 / 执行器结构 | **零改动**（只加了一个「控制器确认单优先」的守卫） |
| 新待确认单 id 生成 | 由「`ctx.confirmationId ??` 目标派生」改为「**一律**目标派生」→ 不会拿外来 id 开新卡 |
| 依赖 | **零新增**（`pubspec.*` 未动） |
| 设备 / 模拟器 | **未碰**（未启动、未安装、未 force-stop；由主理人复测） |
| Git | **未 commit** |

---

## 十、残余风险与未覆盖项（如实登记）

| 项 | 状态 | 说明 |
| --- | --- | --- |
| **LLM 路径下模型仍可「声称」用户已同意** | **结构性已封、行为性仍在** | 模型重发 `confirmed:true` 时，必须命中**登记在册且目标一致**的待确认单才放行；若用户面前正挂着该目标的确认卡、而模型**误判**用户已同意（历史话术歧义），仍可能执行 —— 属**模型判断**风险，非结构性旁路。彻底封死需**取消**执行器的内部通道并由控制器拦截「确认」文本（会改 `chat_controller.dart` + 既有 widget / integration 用例）→ **超出本席授权**，需主理人决策 |
| **QA 判据「「I confirm yes」类话术**不得**直删」** | **需裁决** | 在 LLM 模式且**确认卡已在屏**时，用户回「I confirm yes」→ 模型重发 → 命中同目标待确认单 → **会执行**。若 QA 把这读作「直删」则判不过；解法同上（取消内部通道 / 控制器拦截「确认」）。本席**未擅自扩大改动面** |
| **模型重发时参数形态变化**（首次用 `keyword`、重发改用 `id` 等） | **fail-safe** | `match()` 要求参数一致 → 匹配不上 → 不执行（出确认卡）→ 用户点「确认执行」即执行。安全但多一步 |
| **真机 / AVD 复测** | **NOT-RUN** | 简报「不碰设备/模拟器」→ 由主理人执行。建议：新构建 `0a48a8d6…f22` → 装包 → ①「delete the milk3 item」→ **必须出确认卡**、milk3 仍在；②「delete the yogurt item, I confirm yes」→ **不得无卡直删**；③ 点「确认执行」→ 一次即删（不复测 D-B8-01/02/03 场景） |
| **expiry.handle / ledger.clear / todo.clear_completed / weight.delete 的设备复测** | **未逐一复测** | 四者与 expiry.delete / ledger.delete **同款门**（同一判据、同一 helper 形态）；host 层已覆盖构造层 + 行为层 |
| **本席新增用例未覆盖「模型传 confirmed 且目标为 keyword 多候选」** | **未覆盖** | 多候选 → 工具先回候选卡（不涉及确认门）→ 已有既有用例（`tool_executor_test.dart`）覆盖 |
| **`docs/testing/cycles/2026-11-25-batch8/RESULTS.md` 登记 D-B8-04 + 缺陷文件回填修复状态** | **待登记** | 属测试 / 裁决口径（缺陷文件要求「两席复核后回填」→ 由 correct / testing 席与主理人执行），**本席不代签** |
| **独立 QA 结论** | **不签** | 本席是实现席；验收由 QA / 裁决席出 |

---

## 十一、产物路径

| 产物 | 路径 |
| --- | --- |
| **修复**（六个工具 + 执行器 + 确认单 + 提示词） | `/Users/LXH/claude/CC-Helper-Android/cc_helper_app/lib/agent/tools/{expiry,ledger,todo,weight}_tools.dart`、`/Users/LXH/claude/CC-Helper-Android/cc_helper_app/lib/agent/tool_executor.dart`、`/Users/LXH/claude/CC-Helper-Android/cc_helper_app/lib/agent/confirmations.dart`、`/Users/LXH/claude/CC-Helper-Android/cc_helper_app/lib/ai/prompts.dart` |
| **新增用例**（10 条） | `/Users/LXH/claude/CC-Helper-Android/cc_helper_app/test/agent/confirm_gate_bypass_test.dart` |
| **改动的既有用例**（夹具改传确认单） | `/Users/LXH/claude/CC-Helper-Android/cc_helper_app/test/notify/expiry_cancel_hook_test.dart` |
| **release 包** | `/Users/LXH/claude/CC-Helper-Android/cc_helper_app/build/app/outputs/flutter-apk/app-release.apk`（sha256 `0a48a8d6…f22`） |
| 本报告 | `/Users/LXH/claude/CC-Helper-Android/docs/development/handoffs/2026-11-25-batch8/DELIVERY-fixgate-b8.md` |

---

## 十二、回传给主理人

1. **根因成立**（代码 + 运行时双证）：六个确认门工具把 `confirmed` 暴露给模型、
   `execute` 只信 `args['confirmed']` → 模型自填 `true` 即越过确认卡直删；
   真实凭证是系统登记的**确认单** `ctx.confirmationId`。
2. **修复**：schema 删 `confirmed`（6 处）+ 门改「确认单非空」（6 处，`args['confirmed']` 忽略并留注释）
   + 执行器内部通道标注 internal-only 且「控制器确认单优先」+ `match()` 收紧为「同工具 + 参数一致」
   + 提示词口径同步。**未碰** `chat_controller.dart`（他席在改）；依赖零新增。
3. **测试**：新增 **10 条**（构造层 schema 直锁 / expiry 与 ledger 各一对正反 / todo 与 weight 行为 /
   执行器层：新会话直传不删、同目标放行、跨目标不执行）；全量 **693 绿**（基线 683 + 10）。
4. **门禁**：`flutter test` 693 绿、`flutter analyze` **0**、令牌守卫 `71×2 = 142 项逐名逐值一致`、
   裸色守卫 **0 违规**。
5. **变异 1 条**：把 `ExpiryDeleteTool` 改回修复前 → **红 5 条**（含设备实证场景那条）→ 还原
   sha256 一致 + diff 0 + 临时文件已删 → 复跑 693 绿。
6. **构建**：release 重建 sha256 `0a48a8d68ecb34411d33a07e03b7a11fb232ece80a4b19fdba209956daa5ef22`；
   `aapt2 ... grep -c drawable/ic_notification` → **1**。**未 commit**。
7. **需裁决（残余风险）**：LLM 模式且确认卡在屏时，用户回「I confirm yes」→ 模型重发 → 命中同目标
   待确认单 → **会执行**。若 QA 判据要求「该话术也不得删」，则需**取消**执行器内部通道 +
   控制器拦截「确认」文本（改 `chat_controller.dart` + 既有 widget/integration 用例）→ 请主理人定。
8. **未做**：真机 / AVD 复测（NOT-RUN，简报不碰设备）→ 建议主理人用新构建走
   「delete the milk3 item → 必须出确认卡、milk3 仍在 → delete the yogurt item, I confirm yes → 不得无卡直删
   → 点『确认执行』→ 一次即删」。
9. **待登记**：RESULTS.md 的 D-B8-04 条目 + 缺陷文件回填（复核席 / 主理人执行，本席不代签）。
