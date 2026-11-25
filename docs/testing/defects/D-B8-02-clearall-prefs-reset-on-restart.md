# D-B8-02 · 清空全部后冷启动重置存储偏好（AD-014 跨重启失效）（P2）

- 发现：批 8 设备走查 TC-102（2026-11-25，最终构建 `e06669d1c3ff81cf2455fd1beeb2bf0f9ae130ac04f2a148f5eaa6e4a9d06a9c`，emulator-5554）。
- 复现：设置→临期阈值改为 **30 天**（`_prefs.json` 已写 `threshold:30`）→ 清空全部 → 确认 →
  **force-stop 冷启动** → `_prefs.json` 变回 `threshold:7`，`deviceId` 由 `d-b8-seed` 重生为 `d-08f7712c`。
- 根因（代码定位）：`storage_service.dart` 的 `clearSlots` 含 `ClearSlot('prefs', prefsShadow)`（:111）→
  清空删除影子文件；`_finishCleared()`（:1341-1381）只把偏好从内存 db 拷进新库、**未重写影子**；
  冷启动 `_loadNow()` 在 main/prefs 均 absent 时走 `fresh` 分支（:720-740）→ 偏好回落默认。
  首轮设备断言“偏好保留”因种子值恰等于默认值（7/true/false/true/true）而**假绿**；
  `clear_journal_test` J12 只断言清空后**内存**值，未覆盖“落盘→重载”这一跨重启面。
- 影响：P2。用户把临期阈值/提醒开关/免打扰/匿名统计/连续模式改成非默认后，执行“清空全部数据”
  再重启，这些**用户配置被静默重置**，与 AD-014 明文相反（清数据 ≠ 恢复出厂）。数据本身清空正确。
- 修复要求：
  1. 清空成功（`_finishCleared`）后，在**同一写队列/临界区内**把保留的偏好重写为影子
     （`_writePrefs()` 或等价），保证落盘与内存一致；失败不得谎报清空失败，但重载后不得丢偏好。
  2. 测试：扩展 J12（或新增）——清空前设非默认 threshold/notify/dnd/analytics/continuousMode/deviceId →
     clearAll → **新建 service 对同一 FakeRawStore `load()`** → 逐值保留（尤其 threshold=30、deviceId 不变）；
     另断言 main/items/weights/ledger 仍为空、密钥槽仍不存在。
  3. 回归：既有 677 测试不削弱；`flutter analyze` 0；变异至少 1 条（删重写调用 → 新用例必红）。
- 复核：实现席定向 + 测试有效性抽验 + 正确性复核；重建后在同 AVD 复跑「30→清空→冷启动→仍 30」。
- 登记：`docs/testing/cycles/2026-11-25-batch8/RESULTS.md` D-B8-02；fix-attempt-1。
- **残余限制（P3，主理人裁定接受）**：若清空成功但 `_prefs.json` 重写**本地写失败**，下次冷启动仍会回落默认
  （数据已清、应用可用，后续成功 `save()` 会补写影子）。理由：任何在清空时删除影子键的实现，
  都无法在“本地写失败”下保证持久化；为守住 JS CLEAR_SLOTS 协议不改为“清空失败”（数据其实已清）。
  处置：失败分支由测试钉住 `ok=true/status='cleared'`、数据键不存在、`lastWarn` 留痕；**不**写成“偏好保留”通过。
  复核记录：`REVIEW-correct-prefs-b8.md`（需补证/裁量项）、`REVIEW-testing-prefs-b8.md`（写失败分支零覆盖→补测）。

---

**用户裁定（2026-11-26，条件清单 1）**：不接受为纯风险接受——**下批实现保险副本/失败重试 + 用例 + 定向复核**后重判该子句；在修复落地前，本残余按「已知限制」如实对待，不写「书面接受」。
