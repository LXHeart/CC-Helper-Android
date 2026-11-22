# 批 4 派发简报 · client-theme-b4（深色三档 + D-B3-05）

> 主理人派发（2026-11-23）。计划依据：development-plan §4 批 4 + §3 C-4；需求依据：aux-ui AUX-AC-15~18；
> 交接依据：handoffs/2026-11-22-batch3 §四。恢复入口：docs/android/WORKING-CONTEXT.md。

## 一、任务范围（本席交付）

1. **三档状态机完整落地**（C-4）：
   - `AppThemeModeNotifier` 升级：默认值改 `system`（跟随系统）；`mode` 持久化于**轻偏好
     SharedPreferences**（独立 key，不进主信封——主题是设备本地 UI 偏好）；重启保持
     （AUX-AC-18）。
   - effective 计算与即时切换：UI 永远按 effective 渲染（`themeMode` 三值一一对应已接好）；
     跟随档对 `platformBrightness` 实时响应（AUX-AC-17）；手动档即时切换不重启不丢状态
     （AUX-AC-16）。
   - 冷启动防闪烁：偏好读取走 `main.dart` bootstrap（现有 `bootstrapStorage()` 异步通道旁
     路读取后经**根层** provider override 传初始值——Riverpod 覆盖只放根层，见 §三坑清单）。
2. **设置页「显示」组「主题」行接入**：值行与状态机联动（现 `_editTheme` 已 setMode，
   补持久化后的回显/一致性）。
3. **D-B3-05 修复**（P3，随批 4 同文件域）：`_runAction` 成功提示目前固定渲染于**通知组末尾**
   （`settings_page.dart:285-288`），跨组操作（显示单位/主题/语言等）反馈落视口上方不可见。
   修复要求：**操作后提示必须在操作行所在视口内可见**（不滚动）。方案自选：提示渲染锚定到
   触发操作的组（组构建器传入锚点）或 Snackbar——注意 material_ui 自有组件集，选实际可用的。
   主题行提示（`settings_page.dart:542`）同路径一并修。回归测试覆盖：远组操作后提示可见。
4. **AppBar 吞点滚动安全边距评估**（裁定 #9，只评估不强制改）：`Scrollable.ensureVisible`
   加边距是否值得落——给结论与理由，改不改由主理人裁定。
5. **脚本核验**：`tool/check_tokens.dart`（暗色 71 值对 design-tokens 附录 B 逐名逐值——若批 0
   已含暗色断言则重跑确认）；`tool/scan_bare_colors.dart` 全绿（含本批新代码）。
6. **测试**：三档状态机全转移单测（默认/即时切/持久化重启/跟随档映射）；设置页主题行
   widget 测试（值联动+三档单选选中即生效关闭）；D-B3-05 回归；全套 `flutter analyze` 0 +
   `flutter test` 全绿（当前基线 234 绿）。

## 二、本席禁区

- `lib/storage/`、`lib/agent/`、`lib/ai/`、`lib/chat/`、`lib/data_center/`、`lib/core_logic/`：
  **D-B3-01 存储层裁定另行派发**，本席不碰（含「顺手修」）。
- 不动 AVD/模拟器（设备走查由主理人做）；不跑并发重型任务（analyze/test 串行）。
- 业务文案沿用 ChatCopy/现有口径，不自创。

## 三、Riverpod/Flutter 坑清单（批 3 实证，必须遵守）

- 嵌套 ProviderScope 覆盖对部分 provider 依赖解析**不可见**——覆盖一律放根层（D-B3-03 根因）。
- provider 异常自动重试（≤10×）——新增 provider 一律返回失败结果对象不抛。
- showDialog 的 Future 在 pop 即完成、退出动画仍引用内件——controller 随字段卸载才 dispose
  （D-B3-02 已修的 `_SettingsInputField` 模式不要回退）。
- 聊天页常驻动画：测试用有界 pump，勿 pumpAndSettle。
- material_ui 自有 MaterialApp/TextField 与 flutter/material 不同：widget 测试 import
  material_ui；找输入框用 `find.byType(EditableText)`。

## 四、交付物

- 源码+测试（上述范围全绿）；`docs/development/handoffs/2026-11-23-batch4/DELIVERY.md`
  （改动清单/测试结果/裁定项 4 的评估结论/移交主理人走查的清单建议）。
- 回传主理人：交付摘要 + 未尽事项如实登记。
