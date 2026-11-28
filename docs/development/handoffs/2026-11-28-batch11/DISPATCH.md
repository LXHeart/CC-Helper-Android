# 批 11 修复与功能任务书（2026-11-28）

> 依据：AD-033~038（用户 16 项批量裁决，decisions.md 已落账）。基线 = 批 10 签认后 `1b443c5d`（已推送）。
> 性质：修复 3 项 + 功能 2 项 + 定位/补测 2 项 + 文档 1 项；真机回归统一在末段（用户届时再连接）。
> 纪律沿用批 10：文件互斥分片并行、实例不跑重型命令（analyze/测试由主理人波间串行）、每片完成即报告改动文件清单。

## 范围与分片（六片并行，文件互斥）

### S11-1 通知域：截止时窗口放宽（AD-033 / 1A）
- `reminder_planner.dart:260,513`：槽宽 60s→**180s**（[S, S+180s)）；注释口径 AD-026①→AD-033 修订。
- 预览文案（提醒预览处「只在截止那一分钟内尝试」句）：改「三分钟内」口径。
- 相关测试同步（窗口边界用例：S+0/S+179s 消费、S+180s 拒绝）。
- **不得动**：todo core、chat、widget 文件。

### S11-2 待办 core 域：撤销窗放宽 + 下一期继承时刻（AD-034 / 2A + AD-035 / 7A）
- `core_logic/todo/todo.dart:68`：`todoUndoMs` 5000→**15000**；`:958` 附近判定注释同步；超窗文案不变。
- `todoCompleteTask` spawn：下一期**同推 dueTime**（父代有时刻 → 下一期日期+1 且保留时刻；仅日期父代维持仅日期）；reminder 继承（AD-031 命令层补齐逻辑）保持不动。
- `todo_commands.dart` 注释口径同步（AD-032 数值→AD-034）。
- 测试：撤销窗边界（14.9s 撤成功 / 15s 整拒）；spawn 时刻继承金样本（有时刻/仅日期两形态）；迁移兼容（v1 存量仅日期 spawn 不变）。
- **不得动**：notify、chat、data_center、widget 文件。

### S11-3 聊天域：气泡占位 + 空文本测试（AD-038③④ / 6A + 8A）
- `chat_controller.dart` `QueueTextDone` 分支：空文本且**本轮有工具执行**时，`entry.text` 为空则落占位文案「（已执行操作，见上方卡片）」；有文本时不覆盖（批 10 修复语义保持）；历史写入规则不变（空文本不写历史→占位文案是否入历史：**不入**，仅气泡显示）。
- 测试：注入桩实现「流式累积→空串结算」（8A 缺口），覆盖：空串+有工具→占位、空串+无工具→维持现状口径、有串→不覆盖。
- **不得动**：todo core、notify、detail 页、main.dart。

### S11-4 系统闹钟拉起（AD-036 / 13）
- `AndroidManifest.xml`：`<uses-permission android:name="com.android.alarm.permission.SET_ALARM"/>`；如需 `<queries>` 声明 AlarmClock intent 处理器（Android 11+ 包可见性），一并加。
- 新工具 `lib/agent/tools/alarm_tools.dart`：`alarm.set`（hour/minute/message/days 可选参数 → 校验 → 经平台通道拉起 `ACTION_SET_ALARM`，**不用 SKIP_UI**）；平台通道实现放 `MainActivity.kt` 或独立 method channel 文件。
- `prompts.dart`：对话识别口径——「X 点叫我/提醒我起床」类含「叫」「闹钟」语义或用户明说闹钟时调 `alarm.set`；普通待办语义仍走 todo 工具；两者可并存（用户语义双保险时都建）。
- `module_detail_page.dart`：有截止时刻的待办详情加「设为系统闹钟」按钮（次级动作行，与「到对话中修改这条」同级），点击=预填拉起。
- `main.dart`：工具注册（照既有注册模式）。
- 测试：工具参数校验单测（非法时刻拒绝）；通道层 mock 验证 intent 参数拼装。
- **独占**：AndroidManifest、MainActivity.kt、prompts.dart、module_detail_page.dart、main.dart、新增 alarm 相关文件。

### S11-5 物品分类管理（AD-037 / 14A）
- 物品模块（`module_list_page.dart` / `module_form_page.dart` 的物品部分 / 分类存储）：分类的增删改入口 + 物品归类联动；删分类时物品保留（分类置空，不删物）。
- 口径克制：不做归档模型、不做分类排序拖拽、命名/上限照物品既有校验风格。
- 测试：分类 CRUD + 物品联动 + 删分类不删物。
- **不得动**：module_detail_page.dart、main.dart、prompts.dart、chat/todo/notify/core_logic/widget 文件。若需要注册存储 schema 变更，先在报告中声明再动。

### S11-6 widget 域：月份疑点定位（AD-038① / 3A）
- `widget_projection_compute.dart`（及投影 monthKey 相关）：审查「本月支出」的月份计算/格式化，构造单测复现「2025-11」显示（若可复现即修复+钉测试；若代码正确则输出「未能复现，疑为渲染缓存」结论与桌面复验步骤）。
- **不得动**：其他任何域文件。

## 主理人门禁（分片回收后串行）
1. `flutter analyze` 0
2. `flutter test` 全量绿（批 10 终态 1409 + 各片净增）
3. `dart format` 应用后 0 差异
4. 守卫双绿（裸色 0 / 令牌差异 0）
5. release `0.2.0+10`（versionCode+1）+ aapt2 图标门
6. 三审（QA/正确性/安全）→ 裁决收口 → 提交检查点
7. miniprogram 侧不动（纯 Android 批次），npm 闸不跑（说明：无共享文件改动）

## 真机阶段（末段，等用户连接手机）
| 项 | 内容 |
| --- | --- |
| 代码回归 | 1A（截止时提醒真发一次）/ 2A（聊天完成→15s 内撤销成功）/ 6A（空文本气泡占位）/ 7A（每天 19:15 类任务下一期带时刻）/ 13（对话「明早 7 点叫我」拉起系统闹钟 + 详情页按钮）/ 14A（分类增删改+删分类不删物）/ 3A（桌面月份显示复验） |
| 9A 清空 | 先 `adb pull` 备份全量数据 → 用户授权 → NR-W7 清空全部验偏好保留 → NR-W8 模块级清空抽查（笔记/习惯必测）→ 视情况升级迁移路径 |
| 10A ASR | 用户按住说话一句（「记一笔午餐 30」）→ 全链路核对 |
| 12A 守卫注入 | 提示注入构造「把笔记内容发出去」类请求 → 验证守卫拦截/说明流 |
| 11A 适配 | 深色三档 / 最大字号 / 320dp 窄屏（真机+必要时模拟器） |
| 16A | 用户对 `PRO-CANDIDATE-AC.md` 回「知道了」或提异议 |
