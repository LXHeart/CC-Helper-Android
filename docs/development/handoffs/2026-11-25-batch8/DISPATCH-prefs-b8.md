# DISPATCH-prefs-b8 · D-B8-02 修复两席复核（只读 · 独立上下文）

- 对象：清空全部后冷启动重置存储偏好（AD-014 跨重启失效）。
- 缺陷：`docs/testing/defects/D-B8-02-clearall-prefs-reset-on-restart.md`
- 实现交付：`docs/development/handoffs/2026-11-25-batch8/DELIVERY-prefs-b8.md`（**不采信其结论**）
- 冻结：6 个修改文件（`lib/storage/storage_service.dart`、`test/storage/clear_journal_test.dart`、
  `test/settings/data_group_clear_test.dart`、`test/storage/storage_export_clear_queue_test.dart`、
  `test/l1_golden/storage_journal_baseline_test.dart`、`test/l1_golden/storage_runner.dart`）的
  `git diff` sha256 = **`8a8718ff…c722`**。开始/结束各核一次（全仓其他批 8 改动属正常）。
- 说明：`storage_service.dart` 的 diff 含批 8 早前 D-B7-02 changeScope 改动；本轮只审**偏好影子重写**相关 hunk
  （`_writePrefs` 返回值、`_finishCleared` 调用、5 处跨层期望调整），其余可作上下文核对。

## 一、正确性（通用代理 · REVIEW-correct-prefs-b8.md）

1. 根因复核：clearAll 删 prefs 影子且 `_finishCleared` 未重写；冷启动 `fresh` 回落默认（可写到行号）。
2. 修复：`_writePrefs()` 改 `Future<bool>` 是否影响两个既有调用点语义；`_finishCleared` 内 `await _writePrefs()`
   是否在**同一写队列临界区**、在 `setDB` 之后、gate 语义正确；写失败时“清空仍成功但不谎报”是否成立
   （留痕方式、是否可能吞掉异常）。
3. 不变量：CLEAR_SLOTS 槽位协议未动；journal 快照/回滚/恢复未动；清空失败语义未动；无新依赖。
4. 跨层期望 5 处调整是否**必要且不降低断言**：清空后盘面应「数据键不存在 + prefs 影子存在且只含偏好
   （临时态 everAdded/favHintOff 归零、无数据）」。逐处核对是否仍能捕获旧缺陷或新回归。
5. 禁改面：parser（lib/ai/*、serial_send_queue.dart）、kit、data_center/settings 业务、pubspec、android。
6. 定向可跑 `flutter test test/storage/clear_journal_test.dart`（≤1 进程）；不跑全量/analyze（归主理人）。

## 二、测试有效性（fused-android-review-testing；若路由失败由通用席承载 · REVIEW-testing-prefs-b8.md）

1. 新增 J12 重载用例是否真跨“清空→落盘→新建 service.load()”而非只测内存；断言是否逐值（30/false/true/…/deviceId）。
2. 变异抽验 ≥2 条 + ≥1 条台账外探针（删重写调用 / 重写时用默认值 / 漏写 deviceId / 写失败路径），
   备份→变异→定向红→还原→sha256+diff 0 残留。
3. 5 处跨层期望修改是否“为过测而放宽”：确认仍断言数据键不存在、影子键存在且只含偏好；共享 fixture
   `tools/node_golden/fixtures/storage.json` 未动（只允许 runner/README/export 脚本按契约升版）。
4. 既有 678 基线是否被削弱（677+1）；删实现是否仍绿。
5. 只跑定向单文件 ≤1 进程；不改业务源码/测试；不 git commit；不碰设备。

## 三、回传

报告 + ≤200 字摘要（结论/分级/变异计数/阻断）。发现阻断立即回传。
