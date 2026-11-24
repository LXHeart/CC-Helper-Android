# D-B6-05 · 今日简报固定模板引导句在设备上不可见（P2）

- 发现：批 6 设备走查 TC-B6-101（2026-11-24 01:2x，release `1be860e1`，emulator-5554）。
- 现象：简报卡片（已展开态）语义树与目验均无引导句「今天的情况我整理在这儿了，想看哪一块直接说。」。
- 根因：`_appendBriefingEntry`（chat_controller.dart:1181）把 `briefing.guidance` 写进 `entry.text`，
  但渲染层 `entry.card != null` 时**只画卡片不画文本**（chat_page.dart:368；卡片不落气泡是 design-spec §2.3
  既有现实）。提醒卡/落点卡的引导句经 `pageHint`（result_card.dart:102 渲染）可见；
  **`briefingCard()`（briefing.dart）未设 `pageHint`** → 引导句无任何呈现通道。
- 测试盲区：notify_chat_test 断言的是 `entry.text`（模型层），未断言渲染输出 → 逻辑层绿但设备不可见
  （与 REVIEW-testing P1 系列同型：模型断言≠呈现断言）。
- 需求依据：proactive §2.2（方案 A：四块摘要+**可追问引导**）；PRO-AC-08/15；派发 §三·9「简报卡片+固定模板引导句」。
- 严重度：P2（主链数据块全对、频控对、无 key 对；引导句是方案 A 的组成部分缺失）。
- 修复要求：`briefingCard()` 补 `pageHint: briefing.guidance`（与提醒卡/落点卡同通道）；
  补**渲染级**断言（widget test 找 pageHint 文本，而非 entry.text）；
  回归后由主理人新构建复验 TC-B6-101 引导句断言。
- 状态：已回流 client-notify-b6（fix-attempt-2，走查驱动缺陷第一例）。
