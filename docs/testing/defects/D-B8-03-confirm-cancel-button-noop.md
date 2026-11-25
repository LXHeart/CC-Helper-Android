# D-B8-03 · 确认门「取消」按钮无效（payload 缺 confirmationId）

- 日期：2026-11-25 · 批 8 补测轮（Wave2-B TC-208A⑥ 复测时发现）
- 级别：**P2**（不可逆操作确认门的取消通道在 UI 上不可达；用户只能靠文字「取消」意图兜底，且该兜底仅覆盖规则/降级路径）
- 状态：**已修复关闭**（修复构建 B-修3 `b4ec41ee…`；correct+testing 两席复核 PASS（`REVIEW-*-b8.md`，通用席承载偏差已登记）；设备复验 PASS 见 RESULTS §一-R 208A 行与 ADJUDICATION-b8-rejudge §五；主理人关账回填 2026-11-26）

## 现象（设备复现，最终构建 `b619d118`）

1. 「delete the milk2 item」→ 出「要删除「milk2」这件物品吗？…此操作不可撤销」待确认卡，含「确认执行 / 取消」两钮。
2. 点「取消」（MCP 坐标点击与 UiAutomator tap 双通道、多坐标、键盘开/关两态，≥4 次）→ 卡片保持「待确认」，无「已取消」，确认单未消费。
3. 同卡「确认执行」按钮一次即生效（milk1 已实证删除成功，物品 6→5）→ 排除触摸通道问题。
4. 证据：`retest-208a-cancel-unresponsive.png`（取消多次后仍待确认）、`retest-208a-deleted.png`（确认路径正常）。

## 根因（代码定位）

- `cc_helper_app/lib/agent/card_helpers.dart:117-120`：

```dart
CardAction(
  id: 'confirm_cancel',
  label: '取消',
),                     // ← payload 为空
```

- `cc_helper_app/lib/chat/chat_controller.dart:719-723`：`case 'confirm_cancel'` 读
  `action.payload['confirmationId']` 得空串 → `_cancelConfirmation('')` →
  `registry.byId/consume('')` 无单可消、`_cardEntryByConfirmation.remove('')` 为 null → **静默返回**。
- 对照：`confirm_accept` 的 CardAction 带 `payload: {'confirmationId': …}`（同文件 113 行）→ 确认路径正常。
- 规则/降级路径的文字「取消」意图（`_handleRuleMessage` ②）不受影响 → 逻辑测试（规则路径）假绿，
  设备 UI 路径才暴露，属「交付门设备走查抓出」同型（同 D-B8-01/02 教训）。

## 影响面

- CHAT-AC-12（未决期间取消无变更）的**按钮通道**；TOOL-AC-01 删除确认门的取消 UX。
- 未决确认单只能等覆盖或靠文字意图；破坏性操作的实际风险未被放大（不确认不执行），故 P2 非 P1。

## 修复要求（回流 client 席）

1. `card_helpers.dart` 确认卡取消动作带 `payload: {'confirmationId': confirm.confirmationId}`。
2. 回归测试：widget 级点「取消」→ 卡片转「已取消」、确认单被消费、无数据变更；确认执行回归不回退。
3. 门禁：全量 `flutter test` / analyze 0 / 守卫双绿；release 重建 + sha + aapt2 门禁；AVD 复测取消路径。
4. 两席复核（correct + testing）后回填本文件与 RESULTS。
