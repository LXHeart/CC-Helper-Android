# Dart implementation and verification — 2026-12-07

执行范围：`/root/recover_zcode`，用户授权并发 2（含主理人）。本报告记录本席实现、已完成的定向验证和对主理人原生实现的只读复审。整仓检查、APK 构建、设备安装和实际桌面验收由主理人汇总；本报告不将组件测试等同真机验收。

## 已实现

- 投影保留旧六域与 schema 版本，在根部追加 `dashboard`。从完整业务记录计算今天、未来 7 天、未定日期三范围；复用应用内安排筛选。日期与模块两种顺序使用同一记录集合，每范围最多传 50 行，完整待处理总数单独保留，撤销行不扣减待处理数。
- 单习惯候选保留全部稳定 ID；同名习惯不合并、不按名称定位。支出使用整数分、只计支出，携带实际 `dateKey` 与 `monthKey`。各域读取失败隔离；部分失败和全失败分别呈现，失败不伪装为空或零。
- 保存的主题与分组供前台、后台重算共同读取。成功保存分组才通知已安装引擎刷新；失败不发成功信号。实际 headless 提交路径覆盖固定主题与失败动作投影。
- 深链保留旧模块及 `module:id`，新增安排范围/分组、日/月支出筛选、待办/记账/笔记新建与本地工具入口。拒绝重复、未知、歧义或非法参数；查询串不充当业务 ID。单次分组覆盖不改全局偏好，日期支出筛选在切换方向/分类时保留，选择月份时清除日筛选。
- 修复保存期间打开新深链的导航竞态：表单保存前保留自身 Route，完成后仅退出/移除该表单，不误弹后来的页面。失败保留表单、输入及重试入口。

主要文件：`lib/widgets/widget_dashboard_projection.dart`、`widget_preferences.dart`、`widget_preferences_signal.dart`、`widget_projection*.dart`，以及 `lib/today/today_page.dart`、`schedule_preferences.dart`、`lib/data_center/data_center_controller.dart`、`module_list_page.dart`、`module_form_page.dart`。

## 已完成的验证

下表为本席本轮已执行结果，最终复审阶段按主理人要求未重复运行。两批有重叠，不能将 94 与 29 相加作为独立测试总数。

| 批次 | 测试文件 | 结果 |
| --- | --- | --- |
| 主实现 A | `widget_dashboard_projection_test.dart`、`widget_projection_actions_test.dart`、`schedule_preferences_test.dart`、`ledger_summary_list_test.dart` | 44 passed |
| 主实现 B | `widget_launch_target_test.dart`（追加导航竞态前） | 4 passed |
| 主实现 C | `widget_projection_test.dart`、`schedule_page_test.dart`、`schedule_projection_test.dart` | 44 passed |
| 主实现 D | `widget_projection_headless_test.dart` | 2 passed |
| 保存并发深链跟进 | `widget_launch_target_test.dart`、`data_center_writes_test.dart`、`module_form_s10_4_test.dart` | 29 passed |

主实现共 94 项通过。静态分析覆盖当时本席修改文件，无问题；差异空白检查通过。导航跟进最终命令在 `cc_helper_app/` 下执行：

```sh
flutter test --no-pub test/widgets/widget_launch_target_test.dart test/data_center/data_center_writes_test.dart test/data_center/module_form_s10_4_test.dart --reporter expanded --timeout 45s
dart analyze lib/data_center/module_form_page.dart lib/widgets/widget_projection_engine.dart test/widgets/widget_launch_target_test.dart
git diff --check -- lib/data_center/module_form_page.dart test/widgets/widget_launch_target_test.dart
```

跟进回归使用实际 StorageSession 与已安装投影引擎，以受控存储暂停写 Future：先确认业务记录已落盘，再打开习惯深链，最后放行保存。旧代码成功用例确实失败（新页面被弹出）；修复后成功与失败两条均通过。成功只持久化一条记录，新页面保留、原表单移除；失败返回后输入保留、保存可重试且错误可见。

## 原生、配置和入口只读复审

已核对 `DashboardWidgetProvider.kt`、`WidgetConfigureActivity.kt`、`WidgetInstanceStore.kt`、`CcWidgetProvider.kt`、`CcWidgetProviders.kt`、manifest/组件布局/XML、`MainActivity.kt` 的画廊与深链桥接，以及 Dart 工具/画廊入口。

已确认：配置只在保存时落盘、取消/返回不写；实例按 widget ID 隔离、删除清理，设备备份/迁移排除实例配置；11 类注册/白名单/画廊清单对应；旧六类 provider 名称保留，RemoteViews 重应用前清除旧行和数值；点击支出保留显示日/月，快捷操作映射到对应新建页；工具页复用既有 L1 计算服务，修改输入会清除旧结果。

发现项的修正后源码复核（同轮并发 2，未运行构建/测试）：

| 发现 | 状态 | 源码复核结果 |
| --- | --- | --- |
| 紧凑大字体隐藏习惯读取/写入失败及已删除提示 | 已关闭 | 压缩状态下在可见标题改用“读取失败”“操作失败”“习惯失效”；读取失败按钮为“打开重试”并进入习惯页，写失败保留相应打卡/撤销重试，失效习惯进入配置。独立卡与概览使用同一分支。 |
| 紧凑支出隐藏 footer，旧日金额仍标作“今日支出” | 已关闭 | `stale` 传入独立卡和概览的支出渲染，标签为“上次计算支出”，备注显示实际日/月。跟进发现的备注点击范围也已修正：stale 使用配置的 `range`，正常今日卡的“本月金额”使用 `month`；主数字继续按显示日/月打开明细。 |
| 已选失效习惯 ID 使配置读取失败说明/恢复入口被跳过 | 已关闭 | 恢复说明按 `validHabitIds.isEmpty()` 或 `status == readError` 判断，不受为已选 ID 追加占位项影响；读取失败时明确说明原因并提供“打开习惯”。 |

新增 RadioGroup 复核：条目 tag 使用稳定习惯 ID，同名可独立选择；Save 读取当前勾选项后校验，只允许有效 ID（概览允许显式暂不选择）；`onSaveInstanceState` 读取当前勾选项，重建按已保存的 ID 恢复；取消不写实例配置。当前未发现该变更的新实质缺陷。

圆角同步只读核对：旧六类与 dashboard/quick actions 共八套根布局均保留 `widget_root` 点击 ID，加入同名 `widget_background` ImageView；三条渲染路径统一按投影表面色给该背景染色，内容层透明，未见字段缺失或根点击目标丢失。

本席发现的三项原生问题及一项修正跟进均已在源码层关闭；本次限定复审未发现其他未关闭的实质缺陷。

本席未重跑主理人 native instrumentation，也未操作设备。此处关闭表示修正后的源码逻辑已核对，不代替原生几何/点击运行验证；主理人报告的原生断言与最终构建状态不计入本席独立验证结果。
