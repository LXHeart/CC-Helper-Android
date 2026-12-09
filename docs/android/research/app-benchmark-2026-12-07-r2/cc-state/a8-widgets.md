# CC 现状底稿：桌面小组件

核对日期：2026-12-07。依据当前工作区代码（含接续前已有未提交内容）与现行决定；仅为静态能力核验，不构成构建、真机或独立验收通过。竞品事实的证据校正见第二轮 App 报告，本表只裁定 CC 现状。

## 一、结论先行

- 六类 Android RemoteViews 小组件已实现；待办完成/撤销、习惯打卡/撤销已接通，其余四类摘要只读。
- 画廊已有 Flutter 示意图、尺寸与系统钉选；没有每实例配置 Activity、图表组件、跨域今天组件或诗签条。
- 周期刷新 XML 为30分钟，实际新数据依赖存储变更、回前台及日期/时区/开机事件重算；周期重画不能冒充重算。
- XML 顶部仍写“只读/无写控件”的旧注释与当前实现冲突，是文档债，不是功能缺失。

## 二、能力清单

| 能力 | 入口与路径 | 实现位置 | 备注 |
| --- | --- | --- | --- |
| 六类摘要 | Android 桌面 | `cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/CcWidgetProviders.kt:41` | 待办/物品/笔记/习惯列表，本月支出与最新体重数值。 |
| 待办完成与撤销 | 桌面行内动作 | `cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/CcWidgetProviders.kt:98` | 完成与15秒内撤销经 PendingIntent → Dart 命令层。 |
| 习惯当日打卡与撤销 | 桌面行内动作 | `cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/CcWidgetProviders.kt:385` | 当日状态与操作失败均有文字表达。 |
| 画廊、尺寸与添加请求 | 设置 → 桌面小组件 | `cc_helper_app/lib/settings/widget_gallery_page.dart:229` | 请求系统钉选不等于已添加；回前台读取实际添加状态。 |
| 系统预览布局 | 系统小组件选择器 | `cc_helper_app/android/app/src/main/res/xml/widget_todo.xml:12` | 六个 xml 都有 previewLayout，无每项 description/configure 声明。 |
| 写后刷新与回前台重算 | 投影引擎 | `cc_helper_app/lib/widgets/widget_projection_engine.dart:238` | 存储成功 changeSignal 后重算；独立 computedAt，错误不假装空。 |
| 跨日/时区/开机重算 | 系统广播 | `cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/WidgetProjectionReceiver.kt:22` | headless 按原业务日键重算；失败/无回调时保留陈旧标记。 |

## 三、约束

- AD-021 的固定摘要、系统延迟口径仍有效；其全只读部分被 AD-046 修订。docs/android/history/decisions.md:27 与 :52。
- 待办撤销15秒、习惯仅当日，不能绕过命令层；cc_helper_app/lib/widgets/widget_projection_actions.dart:29。
- 画廊明确是 Flutter 重绘示意，不是嵌入可交互 RemoteViews；cc_helper_app/lib/settings/widget_gallery_page.dart:11 与 :300。
- 小组件不含密钥和笔记正文；桌面/锁屏可被他人看到，当前隐私披露见 cc_helper_app/lib/settings/settings_page.dart:1511。
- 自由取色/透明度不能绕过双主题可读性和状态配色；优先研究受控预设而非任意色。现行设计方向见 docs/android/design/android-design-direction.md:17。

## 四、可复用的现成件

- 六域纯投影计算：cc_helper_app/lib/widgets/widget_projection_compute.dart:177。
- 统一动作与失败回写投影：cc_helper_app/lib/widgets/widget_projection_actions.dart:73。
- 原生行渲染和展示：cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/CcWidgetProviders.kt:52。
- 画廊条目模型与尺寸：cc_helper_app/lib/settings/widget_gallery_page.dart:38。

## 五、上一轮借鉴项复核

上一轮编号以 `docs/android/research/app-benchmark-2026-12-07/borrowable.md` 为主；不采用 widgets.md 的同号异义。分类中的“有误”指当前仍不能成立的现状描述；未查明历史写作时点的能力不强行标成“后来才有”。

| 借鉴项 | CC 现状 | 上一轮说法 | 依据 | 现状说明 |
| --- | --- | --- | --- | --- |
| BJ-05 可视化配置器 | 没有 | 有误 | `cc_helper_app/android/app/src/main/res/xml/widget_todo.xml:5`；`cc_helper_app/lib/settings/widget_gallery_page.dart:38` | 没有每实例配置器，不能说“配置项分散”；现为统一主题/固定重点摘要。 |
| BJ-12 统一真实组件预览页 | 部分已有 | 有误 | `cc_helper_app/lib/settings/widget_gallery_page.dart:139`；`cc_helper_app/lib/settings/widget_gallery_page.dart:300` | 统一画廊已存在；为明确标注的 Flutter 示意，不是实际 RemoteViews 实例，不应称缺画廊。 |
| BJ-35 按数据形态多样化 | 部分已有 | 准确 | `cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/CcWidgetProviders.kt:41`；`cc_helper_app/lib/settings/widget_gallery_page.dart:82` | 已有列表/大数值两类形态和4×4/4×2档位；跨域今天和图表没有。每 provider 可调整大小，不等于独立多版。 |
| BJ-36 实例配置 Activity | 没有 | 有误 | `cc_helper_app/android/app/src/main/res/xml/widget_habits.xml:5`；`cc_helper_app/lib/widgets/widget_projection_actions.dart:35` | 无配置 Activity 判断准确，但援引“无写控件”错误；可配置选习惯与允许桌面打卡是两个维度。 |
| BJ-37 图表小组件 | 没有 | 准确 | `cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/CcWidgetProviders.kt:453` | 当前记账为本月大数值，非趋势图；渐变背景与 C 风格冲突，不作为照抄方案。 |
| BJ-38 选择器一句话说明 | 没有 | 准确 | `cc_helper_app/android/app/src/main/res/xml/widget_todo.xml:5`；`cc_helper_app/android/app/src/main/res/values/widget_strings.xml:7` | 有名称和 previewLayout，无 description 字段；新增说明是边界较小的发现性补足。 |
| BJ-39 窄诗签条 | 没有 | 准确 | `cc_helper_app/lib/settings/widget_gallery_page.dart:82`；`cc_helper_app/lib/widgets/widget_projection_compute.dart:177` | 没有诗句数据源和窄条 provider；“近零成本”未计数据内容/刷新/配置/布局适配；更适合先评估真实计数窄条。 |
| BJ-40 桌面动作入口 | 部分已有 | 有误 | `cc_helper_app/lib/widgets/widget_projection_actions.dart:29`；`docs/android/history/decisions.md:52` | 完成待办、打卡、两种撤销已实现；新建快捷入口没有。不能再将全部动作排为受只读规则阻塞。 |
| BJ-41 周期与事件驱动 | 已有 | 准确 | `cc_helper_app/android/app/src/main/res/xml/widget_todo.xml:10`；`cc_helper_app/lib/widgets/widget_projection_engine.dart:238` | 30分钟系统周期与事件重算已同时存在；不是只靠30分钟更新，也不承诺30分钟内一定新鲜。 |

## 六、未解决的问题

- 若做实例选择与大小档位，需要 appWidgetId 持久配置、删除清理、重配、备份是否包含桌面偏好等契约。
- 系统说明/窄条/跨域今天应按发现性和每日价值分批；先保留现有六类与动作可靠性。
- 旧 XML 注释需在获批实施时同步修正；本轮不改源代码。
- 本轮未添加桌面实例，也未验证 launcher 钉选、调整大小或进程后台动作。
