# 桌面小组件与本地工具交付 — 2026-12-07

用户裁决 AD-053：独立卡片与综合概览两种都保留；本轮总并发 2（主控 + recover_zcode）。本次基于现有项目实现并在连接的小米手机验证，正式包 `0.2.0+15` 已保数据覆盖安装。未提交或推送。

## 交付内容

- 原有六类小组件保留，新增日常安排、单习惯、支出、日常概览、快捷操作，共 11 类。独立卡和概览共用业务投影、命令及 CC 浅深主题；新旧卡共用圆角背景，不再依赖桌面自行裁圆角。
- 日常安排支持今天、未来 7 天、未定日期；排列方式可跟随应用、按日期混排或按模块分组。每个组件单独保存配置，单次深链查看不修改应用的全局分组。
- 单习惯按稳定 ID 绑定；不同卡可选择不同习惯。配置仅保存按钮写入，取消保留旧值；读取失败、习惯失效、操作失败均有提示，紧凑大字下也保留可见异常。
- 支出支持当天/本月主数字。金额及显示日期点击携带相同的日期与支出筛选；旧六类中的本月支出卡也修复了金额不能打开、标题落到全部收支的范围问题。陈旧支出显示“上次支出”及实际快照日期。
- 快捷操作直接进入新增记账、待办、笔记与本地工具。工具页提供单位换算、日期间隔、BMI、随机选择四项真实离线表单，复用现有计算服务，支持搜索、计算、清空和结果复制。
- 修复表单保存与桌面深链并发时误弹后来页面的问题：成功保存仅关闭原表单，失败仍可返回原表单重试。

功能借鉴关系：滴答清单的桌面安排与快速处理、Loop 的单习惯固定关注与打卡、钱迹的金额口径及明细联动、木函的直接工具入口；整体使用 CC 的统一组件和主题。不是复刻四款应用的所有功能。

主要源码：`cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/`、`lib/widgets/widget_dashboard_projection.dart`、`lib/tools/local_tools_page.dart`、画廊/深链/数据列表及表单。Dart 实现与只读复核详见 [dart-verification.md](dart-verification.md)。

![实机效果，隔离测试数据](evidence/device-overview.png)

## 工程验证

| 验证 | 结果及边界 |
| --- | --- |
| 全量 `npm run check` | 2,274 项测试通过；静态分析、令牌、对比度、裸色守卫通过 |
| 全量之后画廊增量 | 23 项通过；对应 Dart 分析无问题。全量之后修改限于原生渲染/配置与画廊说明 |
| 原生 Android instrumentation | 最终 217 项断言通过，实际 RemoteViews apply/reapply、空/错态、配置隔离、删除、撤销计数、110dp 窄卡及 1.0/1.5 字体比例；22 张 PNG |
| 设计守卫 | 正文令牌引用守卫通过，其 4 项测试通过 |
| 构建 | 隔离 debug 与 androidTest、正式 arm64 release 均成功 |
| 差异检查 | `git diff --check` 通过 |

日志与图像在 [evidence](evidence/)；全量结果摘录 [full-check-summary.log](evidence/full-check-summary.log)，原生结果 [cc-widget-native-final-test.log](evidence/cc-widget-native-final-test.log)。Dart 协作者的 94 项与跟进 29 项存在重叠，未与全量结果相加。最终 APK 后仅整理 XML 行末空白和报告，不改变运行逻辑。

原生测试的深色/大字来自手机上真实 Android View 的配置上下文与绘图，未将其说成小米系统切换主题/字体后的完整桌面验收。视觉检查又发现窄卡标题省略及错误说明拥挤，已缩短紧凑标题/提示，并重建、重跑最终 217 项。

## 真实手机验证

设备：小米 10 Ultra，Android 15，序列号 b395b4ae，1080×2340。业务写动作使用独立包 `com.cchelper.app.widgettest` 的测试记录，不写真实 CC 数据。

| 场景 | 观察与证据 |
| --- | --- |
| 综合卡添加与配置 | 经典安卓选择器实际拖入桌面；ID 30 保存未定日期、日期混排、Reading test、当天支出 |
| 待办完成与撤销 | 点击真实桌面动作，投影与记录同步；15 秒窗口内撤销成功，待处理总数从 1→0→1。[完成](evidence/todo-completed.png) / [撤销](evidence/todo-undone.png)及同名 JSON |
| 单习惯打卡与撤销 | 综合卡 Reading test 打卡后成功撤销，Running test 不受影响。[打卡](evidence/habit-checked.png) / [撤销](evidence/habit-undone.png)及同名 JSON |
| 配置持久与取消 | 重新打开配置显示 Reading test；改选 Running 后取消，ID 30 仍保存 Reading。[配置证据](evidence/config-after-cancel.xml) |
| 独立卡与概览并存 | 实际添加独立单习惯 ID 31 并绑定 Running；概览 ID 30 仍绑定 Reading。[两实例设置](evidence/two-instance-config.xml) / [独立卡](evidence/independent-habit-running.png) |
| 安排深链 | 概览标题打开“未定日期＋按日期混排”，1 项；页面提示为“本次查看分组”。[落点](evidence/schedule-destination.png) |
| 当天支出深链 | 点击概览 ¥0.00 打开 2026-12-07、支出、全部分类。[落点](evidence/spend-date-destination.png) |
| 快捷新增 | 实际桌面快捷卡依次打开新增记账、待办、笔记，返回不保存；隔离包最终仍为两条待办、两项习惯、零记账/笔记。[页面语义](evidence/quick-form-destinations.json) |
| 本地工具 | 从桌面工具进入换算，输入 182，结果 1.82 米。[计算结果](evidence/tool-conversion-result.png) |
| 正式包旧组件 | 原 ID 17 金额与标题均打开“2026 年 12 月·支出·全部分类”，1 笔 ¥0.50，与卡面一致。[卡面](evidence/real-ledger-widget.png) / [明细](evidence/real-ledger-destination.png) |

独立日常安排/独立支出完成原生渲染与共享逻辑验证，本次没有再分别摆放它们进行一套桌面操作。新组件的写动作验证使用隔离 debug 包；正式 release 完成安装、启动、数据数量与旧卡回归，不将两者描述为同一层证据。

## 安装与恢复

- 正式包：`cc_helper_app/build/app/outputs/flutter-apk/app-release.apk`，包名 `com.cchelper.app`，versionName 0.2.0、versionCode 15。
- SHA-256：`47c2d95ff9037e5b16eeb5a227d0f732527be12657b7154892ee816caea5619b`。从手机拉回 APK 哈希一致。
- 使用 `adb install -r`，firstInstallTime 保持 2026-11-29 00:24:11，原已授予权限不变。[安装对账](evidence/install-verification.json)。
- 真实业务六域数量维持物品 2 / 记账 4 / 待办 13 / 体重 0 / 笔记 0 / 习惯 1；聊天历史和既有 ¥0.50 账目可见。未对真实业务执行新增、完成、打卡、删除或清空。此为操作范围与 UI 数量核对，不宣称内部数据库逐字节审计。
- 隔离测试包与 androidTest 已卸载，临时卡片/样本/应用图标随包移除；原 CC 实例 17/18/25 保留。桌面回到 6 页、第 3 页，旧金额卡位置不变。[恢复对账](evidence/cleanup-verification.json)。
- 竞品研究时取消 Loop 配置留下的系统绑定 ID 29 仍存在，无卡片摆放；与实施前一致。未声称系统所有绑定完全恢复到最初研究之前。

## 使用及边界

应用入口：CC 入口页 → 设置 → 桌面小组件；工具在数据中心 → 本地工具。小米手动添加路径：长按桌面 → 小部件 → 全部应用 → 安卓小部件 → CC，长按所需卡片并拖到有足够空位的位置；卡片“⋮”配置该实例。

- 画廊标注推荐尺寸，宿主决定实际格数。本机独立习惯/支出为 2×3、概览为 4×5；画廊已注明格数与实际大小由桌面决定。
- 本版列表按可用空间显示并提供“查看全部”，没有实现桌面内部滚动列表。后台更新沿用现有机制，没有宣称任何省电条件下都即时刷新；过期撤销仍由命令层拒绝。
- 工具直接页面本轮为四项，不等于既有八族引擎全部获得页面。
- 四款应用的全局功能路线仍见 [全局方案](../../plans/2026-12-07-cross-app-functional-plan.md)。更复杂的习惯频率/量化、待办清单/优先级等尚未实现，需要在对应阶段明确规则。

