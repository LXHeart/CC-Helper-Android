# DELIVERY-fixcancel-b8 · 批 8 缺陷修复（D-B8-03 确认门「取消」按钮无效 · payload 缺 confirmationId）

> 交付席：客户端实现席 **client-b8-fixcancel**（`fused-android-client`）· 2026-11-25。
> 缺陷：`docs/testing/defects/D-B8-03-confirm-cancel-button-noop.md`（P2 · 修复轮次 **fix-attempt-1**）。
> 基线：HEAD `19cceb7` + 工作区既有未提交改动（data/kit/parser/prefs 等席 —— **本席未碰**）。
> 状态：**根因复核成立**（代码 + 运行时双证）→ **一行级最小修复**落地；
> 新增 **3 条**回归用例（构造层 1 + widget 取消 1 + widget 确认回归 1）；
> **全量 683 测试绿**（基线 **680** + 本席 **3**）；`flutter analyze` **0**；守卫双绿；
> **变异 2 条逐条红 + 还原 0 残留**。
> **未做**：设备复验（简报「不碰设备/模拟器」→ 由主理人执行，步骤见 §七）；
> **不签独立 QA 结论**（本席只报实现 + 自测 + 变异证据）。

---

## 一、根因复核（**成立**，与缺陷文件所述逐条吻合）

### 1.1 代码定位（修复前）

| 缺陷文件所述 | 实际代码 | 结论 |
| --- | --- | --- |
| `card_helpers.dart:117-120` 取消动作 payload 为空 | `const CardAction(id: 'confirm_cancel', label: '取消')` → `payload` 取默认值 `const <String, Object>{}` | ✅ 属实 |
| `chat_controller.dart:719-723` 读 `payload['confirmationId']` 得空串 → `_cancelConfirmation('')` | `final confirmationId = action.payload['confirmationId']?.toString() ?? '';` → `''` | ✅ 属实 |
| 无单可消、卡片不迁移 → 静默返回 | `_cancelConfirmation`：先 `registry.consume('')`（无匹配 → 无副作用）→ `_cardEntryByConfirmation.remove('')` → **null → 直接 return** | ✅ 属实（**无异常、无日志、无任何用户可见反馈** → 表现为「点了没反应」） |
| 对照：`confirm_accept` 带 payload → 确认路径正常 | `confirm_accept` 的 `payload: {'confirmationId': confirm.confirmationId}` | ✅ 属实（与设备走查「同卡确认执行一次即生效」吻合） |

### 1.2 运行时实证（修复前，变异复现）

把取消动作改回 `const CardAction(id: 'confirm_cancel', label: '取消')` 后跑本席新增用例：

- 用例①（构造层）：`Expected: 'expiry.delete:E1' / Actual: <null>` → **payload 为空**；
- 用例②（widget 层）：`Found 0 widgets with text "已取消"` → 卡片**仍停在「待确认」**，
  确认单**未被消费**（`registry.byId(...)` 仍非 null）→ 与设备复现现象**逐条吻合**。

> 证据等级：**代码级 + 运行时**（host 端 widget 测试，非真机）。
> **真机复验 NOT-RUN**（简报「不碰设备/模拟器」）→ 见 §七。

### 1.3 为什么既有逻辑测试没抓到（缺陷文件结论复核：成立）

规则 / 降级路径的**文字**「取消」意图（`_handleRuleMessage` ②）走的是
`_latestPending()`（**按登记表取单**）→ 与 payload 无关 → 逻辑测试（规则路径）假绿；
只有**按钮通道**（`action.payload` 取单）才会空 → 设备 UI 走查才暴露（D-B8-03）。
本次修复**只动按钮通道**，文字意图路径**一行未改**。

---

## 二、修复口径（**最小改动 · 一处 · 不改协议 · 不新增依赖**）

| # | 口径 | 落点 |
| --- | --- | --- |
| 1 | 确认卡「取消」动作**带** `payload: {'confirmationId': confirm.confirmationId}`（与 `confirm_accept` **同款写法**） | `lib/agent/card_helpers.dart` `confirmCard()` |
| 2 | 去掉该动作的 `const`（payload 依赖入参 `confirm.confirmationId` → **不可 const**）；外层 `actions` 列表本就是**非常量** `<CardAction>[...]` → 无编译影响 | 同上 |
| 3 | **不改控制器**：`chat_controller.dart` 的 `case 'confirm_cancel'` **一行未动**（payload 取单逻辑本就正确 → 是**生产端漏传值**） | — |
| 4 | **不改**文字意图通道 / 确认门语义 / 幂等作用域（`confirm:<id>`）/ 执行器 | — |
| 5 | 零新增依赖（`pubspec.*` 未动）、零新原语 | — |

> **为什么改 `card_helpers` 而不是控制器**：控制器 `case 'confirm_cancel'` 读 payload 是**既定契约**
> （与 `confirm_accept` 同一条取单路径）→ 补齐**生产端** payload 才是最小且对称的修复；
> 在控制器里加兜底（空 id → 取最近待确认单）会**引入「取消 A 却取消 B」的歧义** → 不做。

---

## 三、改动文件清单（**全部未提交**）

> 本席**不 git commit**（简报 §一），提交由主理人执行。
> **未碰**：`lib/chat/**`（含 `chat_controller.dart`）、`lib/agent/**` 其余文件、
> `lib/ai/**`、`lib/storage/**`、`lib/settings/**`、`lib/data_center/**`、`lib/core_logic/**`、
> `android/`、`pubspec.*`、`tools/**`、`docs/`（除本报告）、`test/`（除本席新建的那一个文件）。

| 文件 | 性质 | 内容 |
| --- | --- | --- |
| `cc_helper_app/lib/agent/card_helpers.dart` | **改 1 处**（+7/−1） | `confirmCard()` 的「取消」动作补 `payload: {'confirmationId': confirm.confirmationId}`（D-B8-03 根因修复）+ 三行注释说明「payload 为空 → 静默无效」 |
| `cc_helper_app/test/chat/confirm_cancel_action_test.dart` | **新建**（3 条用例） | ① 构造层：`confirmCard()` 的取消动作必须带 confirmationId（根因直锁）② widget 层：待确认卡点「取消」→ 卡片转「已取消」+ 确认单被消费 + **无数据变更** ③ widget 层：待确认卡点「确认执行」→ 原工具**只执行一次**（确认通道回归不回退） |

> **为什么新建文件而不改 `test/chat/tool_flow_widget_test.dart`**：该文件是批 2 的
> 「工具层端到端 host 镜像」，其既有确认门用例只覆盖**确认**通道；D-B8-03 是**独立缺陷**
> （取消通道）→ 独立文件便于缺陷-用例追溯，且**不改动他席既有用例**（降低并行冲突面）。

---

## 四、测试清单与计数变化

### 4.1 新增用例（`test/chat/confirm_cancel_action_test.dart` · 3 条）

| # | 用例 | 层 | 覆盖 / 断言要点 |
| --- | --- | --- | --- |
| ① | `确认卡「取消」动作必须带 confirmationId（D-B8-03 · 根因直锁）` | 纯单元 | `confirmCard()` → `confirm_cancel` 动作 `payload['confirmationId'] == 'expiry.delete:E1'`；并断言 `confirm_accept` 的 payload **形状一致**（同款写法，防再次分叉） |
| ② | `待确认卡点「取消」→ 卡片转「已取消」+ 确认单被消费 + 无数据变更（D-B8-03 / CHAT-AC-12）` | widget（ProviderScope + `CcHelperApp` + `ScriptedLlmClient` + 内存仓储） | ① 待确认卡 + 确认单已登记（`registry.pending.length == 1`）② **运行时**直锁：卡片上 `confirm_cancel` 动作的 payload 带确认单 id ③ 点 `card-action-confirm_cancel` → 卡片**原地迁移**：`status == ToolStatus.cancelled`、`statusLabel == '已取消'`、「待确认」消失、确认区（「此操作不可撤销。」）撤下、动作行清空 ④ **确认单被消费**：`registry.byId(id) == null` ⑤ **无任何数据变更**：`removeCount == 0`（删除工具**根本没跑**）+ 物品数仍为 1 |
| ③ | `待确认卡点「确认执行」→ 原工具只执行一次（确认通道回归不回退 / CHAT-AC-11）` | widget（同上） | 未同意前 `removeCount == 0`；点 `card-action-confirm_accept` → 卡片原地迁移为「已删除一件物品 · 牛奶」、`removeCount == 1`（**原工具只执行一次**）、物品清空、确认单被消费 |

> ② ③ 的夹具**照抄** `test/chat/tool_flow_widget_test.dart` 同目录既有风格
> （`ScriptedLlmClient` + `toolCallEvents('c1','expiry.delete',{'id':'E1'})` +
> `ProviderScope(overrides: [llmClientProvider / keyStoreProvider / toolServicesProvider])` +
> `CcHelperApp` + `chat-input` / `chat-send-button`）。
> **计数仓储** `_CountingExpiryRepository extends InMemoryExpiryRepository` 只覆写 `remove`
> → 用「**执行次数**」而非「列表长度」判定「只执行一次」（列表长度看不出「删了又加回来」的假绿）。

### 4.2 计数变化

| 项 | 修复前（基线） | 修复后 | 差 |
| --- | --- | --- | --- |
| **全量** `flutter test` | **680**（批 8 prefs 席第二轮口径） | **683** | **+3** |
| `test/chat/confirm_cancel_action_test.dart` | 不存在 | **3** | +3 |
| `test/chat/tool_flow_widget_test.dart`（既有确认门镜像） | 3 | **3（未改、全绿）** | 0 |

---

## 五、门禁自测（**实测 · 原始输出摘要**）

| 项 | 命令 | 原始输出摘要 |
| --- | --- | --- |
| **全量回归** | `flutter test` | `00:33 +683: All tests passed!`（**683 条全绿**；基线 680 + 本席 3） |
| **静态检查** | `flutter analyze` | `Analyzing cc_helper_app...` / `No issues found! (ran in 3.0s)`（**0**） |
| **令牌守卫** | `dart run tool/check_tokens.dart` | `源文档：浅色 71 项 / 深色 71 项` + `工程侧：浅色 71 项 / 深色 71 项` + `结果：✅ 71×2 = 142 项逐名逐值一致` |
| **裸色守卫** | `dart run tool/scan_bare_colors.dart` | `白名单：lib/tokens/app_tokens.dart；豁免值：#ffffff` + `结果：✅ 0 违规（lib/ 内无令牌表表外的十六进制色值字面量）` |
| **定向（本席文件）** | `flutter test test/chat/confirm_cancel_action_test.dart` | `00:01 +3: All tests passed!`（**3 条全绿**） |

---

## 六、构建产物（release 重建 + 门禁）

| 项 | 值 |
| --- | --- |
| **新 sha256** | `b4ec41ee2d3a78bf6dd09b96c8a025708d8fb829e1c39ba6fa069307e8ae3ecd` |
| **旧 sha256**（缺陷文件所述 `b619d118`） | `b619d11811b181c2827952466998d3539ebd8bebb125e34dac56d8bf5c8afa89` |
| 产物路径 | `/Users/LXH/claude/CC-Helper-Android/cc_helper_app/build/app/outputs/flutter-apk/app-release.apk`（59.0MB） |
| 构建命令 | `flutter build apk --release` → `✓ Built build/app/outputs/flutter-apk/app-release.apk (59.0MB)`（Gradle `assembleRelease` 50.7s） |
| **通知图标门禁** | `aapt2 dump resources ... \| grep -c drawable/ic_notification` → **1**（build-tools 37.0.0）✅ |
| **未 commit** | ✅ 工作区未提交（`git status`：`M lib/agent/card_helpers.dart` + `?? test/chat/confirm_cancel_action_test.dart`） |

---

## 七、变异台账（**2 条 · 逐条红 · 还原 0 残留**）

> 执行方式：备份（`/tmp/dbb803_card_helpers.fixed.dart`）→ 改一处 → 跑本席用例 →
> `cp` 还原 → **sha256 + `diff` + 临时文件清理** 三重校验。

| # | 变异 | 期望 | 实测 | 红了哪条 |
| --- | --- | --- | --- | --- |
| **M1** | **把取消动作改回修复前**（`payload` 去掉 → `const CardAction(id: 'confirm_cancel', label: '取消')`） | 红 | **红（2 条）** | ① 构造层：`Expected: 'expiry.delete:E1' / Actual: <null>` ② widget 取消用例：`Expected: 'expiry.delete:E1' / Actual: <null>`（运行时 payload 直锁） |
| **M2** | **只保留行为断言、去掉 payload 形状断言**（在 M1 态上跑「行为版」副本 → 验证**行为断言本身**能抓住空转） | 红 | **红（1 条）** | ② widget 取消用例：`Found 0 widgets with text "已取消"` → 卡片**仍停在「待确认」** → 证明「按钮点了没反应」这一**症状**被行为断言直接抓住（**不靠 payload 形状断言兜底**） |

**还原校验（0 残留）**：

| 项 | 还原前（变异态） | 还原后 | 结论 |
| --- | --- | --- | --- |
| `sha256(lib/agent/card_helpers.dart)` | 与下表不同 | `3db5dfd77304a5f97aeb277af9ffc45e8c15a3d3dc6661902a980e52b39545cb` | ✅ 与修复态逐字一致 |
| `diff` vs 修复态备份 | — | **0 行差异**（`diff` 退出码 0） | ✅ **0 残留** |
| 临时文件（行为版副本） | `test/chat/tmp_mutation_check_test.dart` | **已删除**（`ls test/chat/ \| grep tmp` → 无命中） | ✅ **0 残留** |
| 还原态复跑 | — | 本席 3 条**全绿**；`flutter analyze` **0**；全量 **683 绿** | ✅ |

---

## 八、冻结 diff（**关键 hunk 前后对照**）

> ⚠️ 本改动**无密钥、无配置、无协议字段**；以下为**全部生产代码改动**（`git diff` 全文）。

### 8.1 `cc_helper_app/lib/agent/card_helpers.dart`（`confirmCard()` · 唯一生产改动）

**前**（修复前 · `git diff` 原文）：

```dart
      CardAction(
        id: 'confirm_accept',
        label: confirm.destructive ? '确认执行' : '确认',
        destructive: confirm.destructive,
        payload: <String, Object>{'confirmationId': confirm.confirmationId},
      ),
      const CardAction(id: 'confirm_cancel', label: '取消'),
    ],
```

**后**（修复后）：

```dart
      CardAction(
        id: 'confirm_accept',
        label: confirm.destructive ? '确认执行' : '确认',
        destructive: confirm.destructive,
        payload: <String, Object>{'confirmationId': confirm.confirmationId},
      ),
      // ⚠️ **D-B8-03**：取消动作**必须**带 confirmationId —— 控制器按 payload
      //   里的确认单 id 消费登记并把卡片迁移为「已取消」；payload 为空 → 取到
      //   空串 → 静默无效（取消按钮点了没反应）。与 confirm_accept 同款写法。
      CardAction(
        id: 'confirm_cancel',
        label: '取消',
        payload: <String, Object>{'confirmationId': confirm.confirmationId},
      ),
    ],
```

`git diff --stat`：`1 file changed, 7 insertions(+), 1 deletion(-)`

### 8.2 `cc_helper_app/test/chat/confirm_cancel_action_test.dart`（**新建** · 3 条用例）

新文件无「前」版本 → 冻结其**关键断言 hunk**（供复核逐条对照）：

```dart
  // ② 运行时直锁：取消动作 payload 必须带确认单 id（修复前为空 → 点了没反应）。
  final cancelAction = card.actions.firstWhere((CardAction a) => a.id == 'confirm_cancel');
  expect(cancelAction.payload['confirmationId'], confirmationId, ...);

  // ③ 点「取消」→ 卡片**原地迁移**为「已取消」。
  await tester.tap(find.byKey(const Key('card-action-confirm_cancel')));
  expect(find.text('已取消'), findsOneWidget, reason: '取消后卡片状态转「已取消」');
  expect(find.text('待确认'), findsNothing, reason: '同一张卡原地迁移，不另发一条');
  expect(cancelled.status, ToolStatus.cancelled);
  expect(cancelled.statusLabel, '已取消');

  // ④ 确认单被消费。
  expect(registry.byId(confirmationId), isNull, reason: '取消后确认单被消费');

  // ⑤ 无任何数据变更（删除没执行）。
  expect(expiry.removeCount, 0, reason: '取消不执行原工具');
  expect((await expiry.list()).length, 1, reason: '未决 / 取消期间物品保持原样');
```

```dart
  // 确认通道回归：点「确认执行」→ 原工具只执行一次。
  await tester.tap(find.byKey(const Key('card-action-confirm_accept')));
  expect(find.text('已删除一件物品 · 牛奶'), findsOneWidget);
  expect(expiry.removeCount, 1, reason: '确认后原工具**只执行一次**');
  expect((await expiry.list()).length, 0, reason: '确认后才删');
  expect(registry.byId(confirmationId), isNull, reason: '确认单被消费');
```

---

## 九、影响范围

| 受影响面 | 影响 |
| --- | --- |
| `lib/agent/card_helpers.dart` `confirmCard()` | 确认卡「取消」动作**多带** `payload.confirmationId`；动作 id / 文案 / 顺序 / 破坏性标记**均未变** → **UI 不变，行为变正确** |
| 四个模块的确认卡（`expiry` / `ledger` / `todo` / `weight`） | **共用** `confirmCard()` → 一次修复覆盖四模块的取消按钮通道（`ledger_tools.dart:717/906`、`todo_tools.dart:676`、`weight_tools.dart:626`、`expiry_tools.dart:599/857` 六处调用点共用同一 helper） |
| `lib/chat/chat_controller.dart` | **零改动**（`case 'confirm_cancel'` 取单逻辑本就正确） |
| 文字「取消」意图通道（规则 / 降级） | **零改动**、**零影响**（走 `_latestPending()`，与 payload 无关） |
| `confirm_accept` 通道 | **零改动**（用例③ 证明未回退） |
| 确认门语义 / 幂等作用域（`confirm:<id>`）/ 执行器 / 落库通道 | **零改动** |
| 依赖 | **零新增**（`pubspec.*` 未动） |
| 设备 / 模拟器 | **未碰**（未启动、未安装、未 force-stop；由主理人复测） |
| Git | **未 commit** |

---

## 十、残余风险与未覆盖项（如实登记）

| 项 | 状态 | 说明 |
| --- | --- | --- |
| **真机 / AVD 复测「点『取消』→ 卡片转『已取消』」** | **NOT-RUN** | 简报「不碰设备/模拟器」→ 由主理人执行。建议：新构建 `b4ec41ee…` → 装包 → 「delete the milk2 item」→ 待确认卡点「取消」→ 卡片转「已取消」、**milk2 仍在**、再点「确认执行」→ 一次即删（不复测 D-B8-01/02 场景） |
| **其余三模块（ledger / todo / weight）的确认卡取消按钮** | **未逐一 widget 复测** | 六处调用点**共用** `confirmCard()` → 构造层已由用例①直锁、控制器分支共用同一条 → 风险很低；但**未**对三模块各写一条 widget 用例（如需，按同样夹具扩 3 条） |
| **取消后无 agent 文案反馈** | **既有行为（未改）** | `_cancelConfirmation()` 只把卡片迁移为「已取消」，**不追加**「好，那就不动了」类文字（那句只在**文字意图**通道）→ 按钮通道的反馈**仅靠卡片状态**。本次**未改**（属文案口径，非本缺陷范围）；若产品要求按钮通道也有话术 → 需另开口径（会改控制器 → 超出本席授权） |
| **取消后确认单被消费 → 用户无法再点「确认执行」** | **符合既有语义** | 取消即终局（`_cancelConfirmation` 消费登记 + 清空 `confirm`）→ 与「同一确认单只执行一次」口径一致；**未改** |
| **多条待确认并存时的取消指向** | **由 payload 精确指向** | 本修复后取消动作**带确认单 id** → 取消哪张卡由**该卡自己的 id** 决定（不再依赖「最近一张」）→ 多条并存时**不会误取消别的卡**（比缺陷前更精确）；**未**写「多单并存」的 widget 用例（夹具可造，未造） |
| **`docs/testing/cycles/2026-11-25-batch8/RESULTS.md` 登记 D-B8-03 + 缺陷文件回填修复状态** | **待登记** | 属测试 / 裁决口径（缺陷文件要求「两席复核后回填」→ 由 correct / testing 席与主理人执行），**本席不代签** |
| **独立 QA 结论** | **不签** | 本席是实现席；验收由 QA / 裁决席出 |

---

## 十一、产物路径

| 产物 | 路径 |
| --- | --- |
| **修复**（取消动作补 payload） | `/Users/LXH/claude/CC-Helper-Android/cc_helper_app/lib/agent/card_helpers.dart`（`confirmCard()`，:110-127） |
| **新增用例**（3 条） | `/Users/LXH/claude/CC-Helper-Android/cc_helper_app/test/chat/confirm_cancel_action_test.dart` |
| **release 包** | `/Users/LXH/claude/CC-Helper-Android/cc_helper_app/build/app/outputs/flutter-apk/app-release.apk`（sha256 `b4ec41ee…e3ecd`） |
| 变异备份（临时 · 不入库） | `/tmp/dbb803_card_helpers.fixed.dart`、`/tmp/dbb803_confirm_cancel_action_test.fixed.dart`（sha256 `3db5dfd7…45cb` / `6923bde9…cd24`） |
| 本报告 | `/Users/LXH/claude/CC-Helper-Android/docs/development/handoffs/2026-11-25-batch8/DELIVERY-fixcancel-b8.md` |

---

## 十二、回传给主理人

1. **根因成立**（代码 + 运行时双证）：`card_helpers.dart` 的取消动作 payload 为空 →
   控制器读空串 → `_cancelConfirmation('')` **静默 return** → 按钮点了没反应。
2. **最小修复**：取消动作补 `payload: {'confirmationId': confirm.confirmationId}`
   （与 `confirm_accept` 同款）；**控制器零改动**、协议零改动、依赖零新增；
   一次修复覆盖 expiry / ledger / todo / weight 四模块的确认卡（共用 `confirmCard()`）。
3. **测试**：新增 **3 条**（构造层 payload 直锁 + widget 取消（已取消 / 确认单被消费 /
   **无数据变更**）+ widget 确认回归（原工具**只执行一次**））。
4. **门禁**：全量 **683 绿**（基线 680 + 3）、`flutter analyze` **0**、令牌守卫
   `71×2 = 142 项逐名逐值一致`、裸色守卫 **0 违规**。
5. **变异 2 条逐条红**（M1 红 2 条；M2「行为版」红 1 条 → 证明症状级覆盖）→ 还原 0 残留
   （sha256 一致 + diff 0 + 临时文件已删）。
6. **构建**：release 重建 sha256 `b4ec41ee2d3a78bf6dd09b96c8a025708d8fb829e1c39ba6fa069307e8ae3ecd`；
   `aapt2 ... grep -c drawable/ic_notification` → **1**。**未 commit**。
7. **未做**：真机 / AVD 复测（NOT-RUN，简报不碰设备）→ 建议主理人用新构建走
   「delete the milk2 item → 待确认卡点『取消』→ 转『已取消』且 milk2 仍在 → 再点『确认执行』→ 一次即删」。
8. **待登记**：RESULTS.md 的 D-B8-03 条目 + 缺陷文件回填（复核席 / 主理人执行，本席不代签）。
