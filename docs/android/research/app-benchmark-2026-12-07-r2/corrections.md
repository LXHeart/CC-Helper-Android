# 第一轮结论更正与承接

本页校正事实与证据使用，不修改上一轮原文。旧BJ统一按 [borrowable.md](../app-benchmark-2026-12-07/borrowable.md) 编号；当前代码是含接续前未提交修改的工作区，不强行判断哪些能力在第一轮之后才加入。

## 一、证据与口径更正

| 编号 | 旧判断或风险 | 核对出处 | 本轮修正 |
| --- | --- | --- | --- |
| E01 | 运行时58与静态61被当作同一分母 | R1 widgets.md:15、README；四份APK widgets.json | 分开报告：运行时旧转述58，静态16＋11＋6＋28＝61；旧运行时原始输出未保存，差异原因不猜。 |
| E02 | 运行时尺寸直接标为dp | R1 widgets.md:29、119；L4 providers.txt | 使用APK真实最小dp；如木函诗签150×10dp，旧549×37不能直接贴dp。宿主实际占格另验。 |
| E03 | provider数量差就是最重要设计信号 | R1 widgets.md:25 | 数量含大小/用途/变体，不等于独立用户能力；CC已有列表/数值两类和桌面动作，应按任务价值比较。 |
| E04 | 钱迹六份失败抓取意味着六页均无证据 | 旧准备脚本；L3 qj-07/10/11/12/13/14成功与-FAIL版本 | 失败版本确为预算弹层；无-FAIL的成功重拍同时存在，保留有效证据。原恢复脚本也需要纠偏。 |
| E05 | 滴答三个摘要用错App | L3 tk-13-schedule、tk-14-ai、tk-15-hex包名 | tk-13是Loop；tk-14/15是木函，不用于滴答功能结论。 |
| E06 | 同包名文件名即当前页面 | L3 tk-05-habit、tk-12-countdown、tk-16-inbox | tk-05为专注，tk-12/16为习惯；四象限采用tk-21，快速输入采用tk-09成功画面。 |
| E07 | 木函工具台/工具目录及一周记录带混用 | L3 mh-01-home、mh-04-mine | mh-01是工具宫格，mh-04为日常聚合及月历；R2-16据此改为习惯日常摘要与月历。 |
| E08 | 木函示例画廊证明真实组件且可交互 | L3 mh-14-widgets；本轮wood-widget-gallery | 只证明示例预览与文字结构，无法确定技术复用、实时性或配置可达；本轮两次点击未取得配置页。 |
| E09 | Loop类型弹层当作创建表单 | L3 hb-05-new-habit-top、hb-05a-type-yesno | 前者仍是类型选择；布尔表单用后者。本轮另补量化表单和两类频率，但未保存。 |
| E10 | Loop删除“未完成/完成了”值得借鉴 | L1 hb-18-delete-confirm；CC dc_writes.dart:202 | 文字确实存在，但永久删除语义不清，作为反例；CC现有明确删除动词保留。 |
| E11 | 钱迹小于2%分类可从统计中剔除 | L3 qj-04-report；CC ledger_tools.dart:1045 | 界面文案未明确省略扇区还是标签，未手势实测；分类金额全量保留，不能将显示简化改成账务丢数。 |
| E12 | 单帧配置页足以证明实时预览 | L3 qj-16-widget | 改称配置与预览同屏；取消/重置/保存及实时联动均未操作。R2-05保留证据不足。 |
| E13 | configure存在就支持重新配置 | L4各widgets.json | configure与widgetFeatures的reconfigurable单独列出；声明存在不等于活动运行成功。 |
| E14 | 900000ms意味着实测每15分钟刷新 | L4木函providers；PUB-06 Android官方文档 | updatePeriodMillis不支持低于30分钟；声明、事件更新和后台实际刷新分别记录。 |
| E15 | 仍用方向B及不存在的设计路径 | R1 borrowable BJ-13/BJ-34；CC现状a10 | 现真源是docs/android/design，AD-046/047方向C及51项令牌；不以竞品研究覆盖AD-048/049。 |
| E16 | 静态代码/单张截图等同完整业务验收 | 原始报告普遍证据使用边界 | 本轮分L1至L5；新增手机只读导航也只证明到页，不证明保存、通知、付费、后台或真实桌面成功。 |

## 二、全部41条BJ的当前状态

| 旧号 | 原文位置 | CC状态 | 旧CC说法核对 | 当前结论 | 当前代码依据 | 底稿 |
| --- | --- | --- | --- | --- | --- | --- |
| BJ-01 | borrowable.md:20 | 部分已有 | 准确 | 支出/收入共用表单已有，紧凑记账面板没有；转账需账户双边记账语义，不能以“零布局成本”推导低成本实施。 | cc_helper_app/lib/data_center/module_form_page.dart:1881；cc_helper_app/lib/core_logic/ledger/ledger.dart:25 | [记账](cc-state/a2-ledger.md) |
| BJ-02 | borrowable.md:35 | 部分已有 | 有误 | 对话普通查询已有汇总，最近一笔只是专用意图分支；缺口限于本地筛选列表汇总和任意区间一致性。 | cc_helper_app/lib/agent/tools/ledger_tools.dart:667；cc_helper_app/lib/data_center/module_list_page.dart:727 | [记账](cc-state/a2-ledger.md) |
| BJ-03 | borrowable.md:47 | 部分已有 | 有误 | 今天页与入口已有卡片；“正在做卡片化”不能表示尚未实现。缺的是卡片菜单、显隐和排序。 | cc_helper_app/lib/today/today_page.dart:136；cc_helper_app/lib/hub/hub_page.dart:443 | [今天页与入口页](cc-state/a5-today-hub.md) |
| BJ-04 | borrowable.md:60 | 部分已有 | 有误 | 分类占比和趋势都已实现；尚无环形图/旋转。小项可以合并展示但不得从统计结果静默丢弃。 | cc_helper_app/lib/agent/tools/ledger_tools.dart:1045；cc_helper_app/lib/chat/widgets/trend_line_chart.dart:56 | [记账](cc-state/a2-ledger.md) |
| BJ-05 | borrowable.md:73 | 没有 | 有误 | 没有每实例配置器，不能说“配置项分散”；现为统一主题/固定重点摘要。 | cc_helper_app/android/app/src/main/res/xml/widget_todo.xml:5；cc_helper_app/lib/settings/widget_gallery_page.dart:38 | [桌面小组件](cc-state/a8-widgets.md) |
| BJ-06 | borrowable.md:86 | 部分已有 | 有误 | AI 状态、无 key 与规则降级横幅已显性；无障碍/自动截图采账没有且不可从“状态优化”顺带扩入。 | cc_helper_app/lib/settings/ai_service_page.dart:103；cc_helper_app/lib/chat/widgets/degradation_banner.dart:7 | [设置页](cc-state/a7-settings.md) |
| BJ-07 | borrowable.md:99 | 部分已有 | 有误 | 今天页已经聚合临期物品；还没有全月份跨域日历，不能概括为完全没有到期总览。信用还款模型另需范围确认。 | cc_helper_app/lib/today/today_items.dart:59；cc_helper_app/lib/today/today_page.dart:149 | [今天页与入口页](cc-state/a5-today-hub.md) |
| BJ-08 | borrowable.md:114 | 没有 | 准确 | 当前入口为固定导航和例句，无跨功能搜索结果列表；模块内数据搜索不是同一能力。 | cc_helper_app/lib/hub/hub_page.dart:292；cc_helper_app/lib/chat/starter_scenarios.dart:19 | [今天页与入口页](cc-state/a5-today-hub.md) |
| BJ-09 | borrowable.md:126 | 部分已有 | 准确 | 六域入口已有，但目前单列卡片无折叠；宫格不是缺失能力，只是待验证的另一形态。 | cc_helper_app/lib/data_center/data_center_page.dart:65 | [数据中心](cc-state/a9-data-center.md) |
| BJ-10 | borrowable.md:138 | 部分已有 | 有误 | 今天页三域投影已有，但不是启动首页、没有自定义启动偏好；要改变首页必须重裁 AD-002。 | cc_helper_app/lib/app.dart:73；cc_helper_app/lib/today/today_page.dart:136 | [今天页与入口页](cc-state/a5-today-hub.md) |
| BJ-11 | borrowable.md:152 | 部分已有 | 准确 | 已有连续与月历史；没有周七格摘要和完成率。率的分母需从创建日算且排除未来日。 | cc_helper_app/lib/data_center/module_detail_page.dart:1581；cc_helper_app/lib/core_logic/habit/habit.dart:121 | [习惯](cc-state/a1-habit.md) |
| BJ-12 | borrowable.md:163 | 部分已有 | 有误 | 统一画廊已存在；为明确标注的 Flutter 示意，不是实际 RemoteViews 实例，不应称缺画廊。 | cc_helper_app/lib/settings/widget_gallery_page.dart:139；cc_helper_app/lib/settings/widget_gallery_page.dart:300 | [桌面小组件](cc-state/a8-widgets.md) |
| BJ-13 | borrowable.md:177 | 不适用 | 有误 | 当前是 C 方向的三档明暗主题，不再是 AD-042 B 方向；未授权壁纸皮肤市场，且其设计路径错误。 | cc_helper_app/lib/theme/app_theme.dart:29；docs/android/history/decisions.md:52 | [通用界面与设计令牌](cc-state/a10-ui-tokens.md) |
| BJ-14 | borrowable.md:187 | 已有 | 准确 | 九组已分层，外观独立；建议可参考但无需重做成竞品的三段。 | cc_helper_app/lib/settings/settings_page.dart:172；cc_helper_app/lib/settings/settings_page.dart:785 | [设置页](cc-state/a7-settings.md) |
| BJ-15 | borrowable.md:199 | 没有 | 准确 | 未见最近模块持久化和回访提示；历史对话与恢复上次工具入口应区分。 | cc_helper_app/lib/app.dart:73；cc_helper_app/lib/today/today_page.dart:127 | [今天页与入口页](cc-state/a5-today-hub.md) |
| BJ-16 | borrowable.md:211 | 没有 | 准确 | 四维总览未实现；月/年计数可另提，成绩评分与已定范围冲突，不能打包采纳。 | cc_helper_app/lib/data_center/module_detail_page.dart:1583；docs/android/requirements/batch9-draft/01-analyst-requirements.md:526 | [习惯](cc-state/a1-habit.md) |
| BJ-17 | borrowable.md:223 | 没有 | 准确 | 详情只有历史月历和连续；客观次数图可研究，成绩图需要先修订不做评分的边界。 | cc_helper_app/lib/data_center/module_detail_page.dart:696；docs/android/requirements/batch9-draft/01-analyst-requirements.md:526 | [习惯](cc-state/a1-habit.md) |
| BJ-18 | borrowable.md:236 | 部分已有 | 准确 | 单月只读日历已有，连续多月与星期频率图没有。优先复用日键而非引入第二套统计。 | cc_helper_app/lib/data_center/habit_calendar.dart:66；cc_helper_app/lib/data_center/habit_calendar.dart:237 | [习惯](cc-state/a1-habit.md) |
| BJ-19 | borrowable.md:247 | 部分已有 | 准确 | 现为存在即完成；未记录为空白且无负面标签。三态尚无模型，不能断言现有二态统计“失真”，它与当前每日规则一致。 | cc_helper_app/lib/storage/envelope.dart:467；cc_helper_app/lib/core_logic/habit/habit.dart:103 | [习惯](cc-state/a1-habit.md) |
| BJ-20 | borrowable.md:261 | 已有 | 有误 | 现已有通知/免打扰/隐私逐条说明；上一轮举的“语音阈值”并非这里的用户设置。应只补核具体不清楚的行。 | cc_helper_app/lib/settings/settings_page.dart:294；cc_helper_app/lib/settings/settings_page.dart:1463 | [设置页](cc-state/a7-settings.md) |
| BJ-21 | borrowable.md:273 | 不适用 | 有误 | 现有按钮是“删除这个习惯”，确认写明全部打卡条数与不可撤销；用“完成了”表达删除会混淆授权。竞品原文另由 App 报告复核。 | cc_helper_app/lib/data_center/dc_writes.dart:202；docs/android/requirements/overview.md:124 | [习惯](cc-state/a1-habit.md) |
| BJ-22 | borrowable.md:284 | 部分已有 | 准确 | JSON 导出存在，CSV 没有；页面当前也没有恢复入口，不能将“完整备份可重新导入”照搬为已验证 CC 能力。 | cc_helper_app/lib/settings/settings_page.dart:930；cc_helper_app/lib/storage/backup.dart:10 | [设置页](cc-state/a7-settings.md) |
| BJ-23 | borrowable.md:299 | 部分已有 | 准确 | 已有可编辑例句，没有学习进度状态；若做学习清单须独立于真实待办数据。 | cc_helper_app/lib/chat/starter_scenarios.dart:19；cc_helper_app/lib/chat/widgets/starter_scenarios.dart:49 | [今天页与入口页](cc-state/a5-today-hub.md) |
| BJ-24 | borrowable.md:310 | 部分已有 | 准确 | 文字、附件、语音已有；日期/清单/标签/优先级条没有。跨模块聊天并非待办专用输入，必须先明确适用条件，不新增不可消费的属性。 | cc_helper_app/lib/chat/widgets/chat_composer.dart:36；cc_helper_app/lib/chat/widgets/chat_composer.dart:244 | [对话页](cc-state/a6-chat.md) |
| BJ-25 | borrowable.md:323 | 部分已有 | 有误 | 现为时间/完成状态列表与今天聚合，没有待办月历；四象限还缺重要性维度，不能把“紧急”直接等同逾期。 | cc_helper_app/lib/data_center/module_list_page.dart:619；cc_helper_app/lib/agent/tools/todo_tools.dart:251 | [待办与提醒](cc-state/a3-todo.md) |
| BJ-26 | borrowable.md:335 | 不适用 | 准确 | 有今天与数据中心不同路由，但最新入口明确两格 Tab；固定侧栏并非已授权形态。可借鉴导航语义，不能照搬侧栏。 | cc_helper_app/lib/hub/hub_page.dart:208；docs/android/history/decisions.md:54 | [今天页与入口页](cc-state/a5-today-hub.md) |
| BJ-27 | borrowable.md:347 | 部分已有 | 准确 | 有效期剩余/过期天数已有；纪念日独立类型、起始日正向计数和常驻组件没有，不应把它标为只加一条文案。 | cc_helper_app/lib/agent/tools/expiry_tools.dart:142；cc_helper_app/lib/data_center/data_center_models.dart:20 | [物品、笔记与体重](cc-state/a4-items-notes-weight.md) |
| BJ-28 | borrowable.md:360 | 没有 | 准确 | 顺序取固定枚举，没有隐藏/排序偏好；先验证六域是否造成检索负担。 | cc_helper_app/lib/data_center/data_center_page.dart:93；cc_helper_app/lib/data_center/data_center_models.dart:20 | [数据中心](cc-state/a9-data-center.md) |
| BJ-29 | borrowable.md:371 | 部分已有 | 准确 | 单习惯月历已有；跨习惯周矩阵和独立记录时间线未实现。 | cc_helper_app/lib/data_center/habit_calendar.dart:27；cc_helper_app/lib/data_center/module_detail_page.dart:760 | [习惯](cc-state/a1-habit.md) |
| BJ-30 | borrowable.md:383 | 已有 | 有误 | 当前空态已有原因、无需网络说明和新增/清筛选路径；“质量不统一”应以具体差异证明，不能当成整套缺失。 | cc_helper_app/lib/data_center/module_list_page.dart:906；cc_helper_app/lib/data_center/data_center_widgets.dart:371 | [数据中心](cc-state/a9-data-center.md) |
| BJ-31 | borrowable.md:399 | 部分已有 | 准确 | 已有分段 chip 与入口 Tab；需要的是模式适用/键盘语义统一，不必先加颜色令牌。 | cc_helper_app/lib/data_center/data_center_widgets.dart:569；cc_helper_app/lib/hub/hub_page.dart:208 | [通用界面与设计令牌](cc-state/a10-ui-tokens.md) |
| BJ-32 | borrowable.md:411 | 部分已有 | 准确 | 状态与计数现有；会员角标没有且无会员业务需要，不应为凑三类新建组件。 | cc_helper_app/lib/data_center/data_center_models.dart:89；cc_helper_app/lib/settings/ai_service_page.dart:123 | [通用界面与设计令牌](cc-state/a10-ui-tokens.md) |
| BJ-33 | borrowable.md:424 | 部分已有 | 准确 | 数量与分组标题已有，折叠持久状态没有；组合控件可作为低优先候选。 | cc_helper_app/lib/data_center/data_center_page.dart:198；cc_helper_app/lib/data_center/data_center_widgets.dart:345 | [数据中心](cc-state/a9-data-center.md) |
| BJ-34 | borrowable.md:431 | 部分已有 | 有误 | 真实折线已经实现，单色/数值/零基线/文字等价已有；需要验证新图形时再补守卫，R1“仅规划”和设计路径错误。 | cc_helper_app/lib/chat/widgets/trend_line_chart.dart:74；cc_helper_app/lib/chat/widgets/trend_line_chart.dart:248 | [通用界面与设计令牌](cc-state/a10-ui-tokens.md) |
| BJ-35 | borrowable.md:449 | 部分已有 | 准确 | 已有列表/大数值两类形态和4×4/4×2档位；跨域今天和图表没有。每 provider 可调整大小，不等于独立多版。 | cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/CcWidgetProviders.kt:41；cc_helper_app/lib/settings/widget_gallery_page.dart:82 | [桌面小组件](cc-state/a8-widgets.md) |
| BJ-36 | borrowable.md:461 | 没有 | 有误 | 无配置 Activity 判断准确，但援引“无写控件”错误；可配置选习惯与允许桌面打卡是两个维度。 | cc_helper_app/android/app/src/main/res/xml/widget_habits.xml:5；cc_helper_app/lib/widgets/widget_projection_actions.dart:35 | [桌面小组件](cc-state/a8-widgets.md) |
| BJ-37 | borrowable.md:473 | 没有 | 准确 | 当前记账为本月大数值，非趋势图；渐变背景与 C 风格冲突，不作为照抄方案。 | cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/CcWidgetProviders.kt:453 | [桌面小组件](cc-state/a8-widgets.md) |
| BJ-38 | borrowable.md:484 | 没有 | 准确 | 有名称和 previewLayout，无 description 字段；新增说明是边界较小的发现性补足。 | cc_helper_app/android/app/src/main/res/xml/widget_todo.xml:5；cc_helper_app/android/app/src/main/res/values/widget_strings.xml:7 | [桌面小组件](cc-state/a8-widgets.md) |
| BJ-39 | borrowable.md:492 | 没有 | 准确 | 没有诗句数据源和窄条 provider；“近零成本”未计数据内容/刷新/配置/布局适配；更适合先评估真实计数窄条。 | cc_helper_app/lib/settings/widget_gallery_page.dart:82；cc_helper_app/lib/widgets/widget_projection_compute.dart:177 | [桌面小组件](cc-state/a8-widgets.md) |
| BJ-40 | borrowable.md:499 | 部分已有 | 有误 | 完成待办、打卡、两种撤销已实现；新建快捷入口没有。不能再将全部动作排为受只读规则阻塞。 | cc_helper_app/lib/widgets/widget_projection_actions.dart:29；docs/android/history/decisions.md:52 | [桌面小组件](cc-state/a8-widgets.md) |
| BJ-41 | borrowable.md:510 | 已有 | 准确 | 30分钟系统周期与事件重算已同时存在；不是只靠30分钟更新，也不承诺30分钟内一定新鲜。 | cc_helper_app/android/app/src/main/res/xml/widget_todo.xml:10；cc_helper_app/lib/widgets/widget_projection_engine.dart:238 | [桌面小组件](cc-state/a8-widgets.md) |

这里“准确”只评价底稿所核对的CC能力描述，不能证明旧竞品证据或推荐优先级全部准确；E01～E16优先解释对标证据问题。已实现的能力是否需要重做，由方案判断。

## 三、小组件旧号歧义

| widgets.md旧号 | 相同主题在borrowable.md | 本轮候选 |
| --- | --- | --- |
| BJ-35 | BJ-35 | R2-49 |
| BJ-36 | BJ-36 | R2-50 |
| BJ-37 | BJ-38 | R2-52 |
| BJ-38 | BJ-40 | R2-54 |
| BJ-39 | BJ-41 | R2-55 |
| BJ-40 | BJ-37 | R2-51 |
| BJ-41 | BJ-39 | R2-53 |

以主题承接，不把两份文档的同号硬合并，也不凭这七项再额外增加七个需求。

## 四、本轮新增发现与边界

R2-61来自CC代码而非竞品：入口页含恢复字样但实际无恢复入口；同时“六类可操作小组件”容易把2类可写与4类只读混淆。仅建议能力文案对齐，不能夹带完整恢复或新增桌面动作。出处：cc_helper_app/lib/hub/hub_page.dart:363、:370；cc_helper_app/lib/settings/settings_page.dart:930；cc_helper_app/lib/widgets/widget_projection_actions.dart:29。

本轮补拍14页已纳入四份功能报告的独立补查表；未实际保存的场景仍不能写完成步数。每条CC结论的路径/行号由现状作者核对，方案作者复用并交另一席抽样复核。
