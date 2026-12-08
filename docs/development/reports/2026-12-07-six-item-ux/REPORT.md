# 六项交互收口实施记录

2026-12-07；用户六条原话见「范围」；决定记录 AD-055。状态：六条均已落代码，主流程完整 `npm run check` 通过；**未构建安装包、未装机、未提交或推送**，改动全部留在工作区。

## 范围（用户原话，逐字）

> 2、模块管理放到设置里面，不仅可以提供是否展示的勾选，也能上下滑动进行排序；
> 3、日程中的日常安排分组也放到设置里面；
> 4、日常安排页面不显示机箱待处理和后面的文字提示；
> 5、在待办页面勾选已完成页面会有闪烁，帮我优化一下。
> 6、对话页面弹出的待办卡片、习惯打卡卡片等需要可以在卡片上进行简单操作，比如完成等；
> 7、在习惯页面，列表上就能进行打卡，而不是要点击进去才可以打卡；

第 4 条的「机箱」按上下文理解为「几项」——这是主控的理解，不是用户本人的更正。

背景：这六条里的大部分实现在本轮开始前就已经写进工作区（当天另一轮的工作），但那一轮之后没有跑过任何检查。本轮先清障——改动前的完整检查停在 `flutter analyze` 的一条 info 上，全量测试没有跑到；清障之后 `npm run check` 通过——再逐条核对缺口、分三片补齐、换人复审。

## 每条的最终状态

### 第 2 条：模块管理进设置（勾选 + 拖动排序）

- 现状：设置 →「我的 CC」→「模块管理」子页。设置页的「我的 CC」组含「头像与图标 / 模块管理 / 语音震动」三行，模块管理行文案「勾选显示，拖动调整顺序」（`cc_helper_app/lib/settings/settings_page.dart:203`、`:211-216`）；子页标题见 `cc_helper_app/lib/hub/hub_modules_page.dart:41`。
- 勾选只改入口显示、不删数据；设置行不可隐藏；支持「恢复默认顺序并显示全部」；上下拖动都按落点到位；窄屏 + 2 倍字号下勾选框与拖动手柄可命中，手柄读屏标签含「上下拖动排序」与模块名。排序计算在 `cc_helper_app/lib/hub/hub_preferences.dart:127-157`（`reorderVisible` / `reorderAll`）。
- 用例：`cc_helper_app/test/hub/hub_modules_page_test.dart:173-196`（向下拖动）、`:198-236`（恢复默认）、`:240-301`（320×720、2 倍字号）；`cc_helper_app/test/hub/hub_preferences_test.dart:51-64`、`:66-84`（两层排序，含隐藏 expiry 槽位）；`cc_helper_app/test/hub/hub_widget_test.dart:207-253`（设置改顺序后入口页 Tab 顺序联动）。
- 说明：`cc_helper_app/test/chat/chat_brand_overlay_test.dart:234` 原本是过期断言，当前工作树已是 `expect(find.text('模块管理'), findsOneWidget)`，与设置页实际行一致；在 `cc_helper_app` 内 `grep -rn "显示的模块"` 无匹配，因此这一条无需改动。

### 第 3 条：日常安排分组进设置

- 现状：分组选择器只在设置 →「显示」组，位于「主题」行之后（`cc_helper_app/lib/settings/settings_page.dart:847-850`）；日程页只读已保存值（`cc_helper_app/lib/today/today_page.dart:136`），不再有切换控件。
- 用例：`cc_helper_app/test/today/schedule_grouping_setting_test.dart:104-156`（挂真实设置页、滚动到唯一的 `schedule-grouping-setting` 行、选「按日期混排」后断言落盘与行值同步，且页面只有一处该控件）、`:278`（设置页显示组暴露该共享行）；`cc_helper_app/test/hub/hub_widget_test.dart:255-297`（入口页设置 → 显示组选「按日期混排」→ 切回「日程」后出现日期分节）。

### 第 4 条：日常安排页去掉「N 项待处理」及后续提示

- 现状：日程页页头只保留日期行与范围文案（`cc_helper_app/lib/today/today_page.dart:199-203`）；按日期分组时保留「<日期> · N 项」小标题（`cc_helper_app/lib/today/today_page.dart:289-318`，标题在 `:301`）。「N 项待处理」及其后面的文字提示已移除。
- 桌面小组件上的「N 项待处理」**这次没有动**（`cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/DashboardWidgetProvider.kt:87`）。
- 用例：`cc_helper_app/test/today/schedule_page_test.dart:304` 与 `cc_helper_app/test/today/today_page_test.dart:324` 各一条，覆盖今天 / 未来 7 天 / 未定日期 × 按模块分组 / 按日期混排，逐一断言「项待处理」「从原记录整理」「待办包含逾期」「习惯只看今天」不再出现。

### 第 5 条：待办勾选完成不闪

- 现状：勾选后仍等写入成功再刷新（**没有引入乐观更新**）；重读期间保留已挂载列表与滚动位置，不用骨架屏替换——`cc_helper_app/lib/data_center/module_list_page.dart:863` 的 `skipLoadingOnReload: true`。日程页同类「正在读取…」闪动一并处理：只有没有旧值时才进入加载态（`cc_helper_app/lib/today/today_page.dart:556`）。
- 用例：`cc_helper_app/test/data_center/todo_inline_complete_test.dart:239`（造 12 条今天到期待办、拖到列表中部、勾选后逐帧断言无骨架屏 / 无空态 / 列表仍在 / 滚动偏移不变 / 相邻行仍在 / 无 SnackBar，放行后目标行退出「今天」分段且不跳回顶部）；`cc_helper_app/test/today/schedule_page_test.dart:248`（点「完成」后逐帧断言界面没出现「正在读取…」，另一条待办仍在，放行后该条消失）。

### 第 6 条：对话卡片快操作

- 现状：待办与习惯结果卡/查询卡可完成、撤销完成、打卡、撤销今日打卡（`cc_helper_app/lib/chat/widgets/record_quick_actions.dart:84-157`）。超撤销窗口（含完成时刻在未来）或已完成超窗时按钮置灰并给说明，15 秒到期定时器会触发重建、自动从「可点」切到「置灰 + 说明」。
- 卡片最下方有一句快照说明（`cc_helper_app/lib/agent/cards.dart:239` 定义、`:426` 用于历史快照；`cc_helper_app/lib/chat/widgets/result_card.dart:74-114`、`:189-200` 计算与渲染），披露行已有同一句时跳过。
- 四类无控件卡补 `recordId`：`cc_helper_app/lib/agent/tools/todo_tools.dart:874`（已是完成状态）、`:1116`（取消完成成功卡）、`cc_helper_app/lib/agent/tools/habit_tools.dart:461`（撤销打卡成功卡）、`:600`（习惯统计查询卡）。
- 同一张卡上同一条记录只保留一个撤销入口：带 `recordActionBuilder` 时过滤掉与快操作同记录（module + id）的 undo，`cc_helper_app/lib/chat/widgets/result_card.dart:98-114`；只影响渲染，`CardPayload.actions` 原样保留。
- 重复待办完成后的反馈：`cc_helper_app/lib/chat/widgets/record_quick_actions.dart:113-121` 读取 `generatedId` 并置位，`:147-156` 在控件下方显示「已生成下一期；撤销只恢复本条。」（常量在 `:20-21`）。
- 用例：`cc_helper_app/test/chat/record_quick_actions_test.dart`（完成/撤销、打卡/撤销、写入失败、超窗与时钟异常、记录已删除、读取失败重试、重复待办、查询卡每行挂控件且卡尾说明只出现一次）；`cc_helper_app/test/chat/result_card_test.dart:710` 起（说明只出现一次、披露去重、说明在卡片最下方、同记录 undo 被过滤、不同记录 undo 保留）；`cc_helper_app/test/agent/chat_history_attachment_test.dart:221`、`:270`（`recordId` 与行 id 往返保留；其他模块/失败/取消卡不带；动作不恢复）。

### 第 7 条：习惯列表行内打卡

- 现状：习惯列表行尾文字按钮「打卡 / 撤销打卡 / 保存中…」（`cc_helper_app/lib/data_center/module_list_page.dart:985-1006`）；读屏标签为「给「习惯名」打卡 / 给「习惯名」撤销打卡」，保存中仍读「保存中…」。写入失败页顶 `Key('dc-inline-error')` 横幅如实报因、行状态不变；在途禁用且不重复写；点行内按钮不打开详情页。
- 跨零点与回前台：仅 habits 模块注册 `WidgetsBindingObserver`，排零点定时器、`resumed` 时失效重读、`dispose` 取消（`cc_helper_app/lib/data_center/module_list_page.dart:70-156`）。
- 用例：`cc_helper_app/test/data_center/habit_inline_checkin_test.dart:171`（打卡→已打卡+连续+1，撤销→未打卡且无记录）、`:205`（写入失败横幅）、`:228`（保存中禁用、不重复写）、`:277`（只打卡不进详情）、`:302`（320 宽 2 倍字号）、`:329`（读屏标签）、`:379`（回前台重读）、`:405`（跨零点定时器重读）。

## 用户原话与实现采用的默认

用户逐字原话只有上面六条。下面这些是为了落地采用的理解与取舍，**是实现采用的默认，用户可以否决**：

- 入口页标签栏的长按拖动排序保留，没有因为「模块管理放进设置」而移除。
- 日常安排分组从日程页移除，只留在设置 →「显示」组（主题行之后）。
- 日常安排页保留页头的日期行与按日期分组的「<日期> · N 项」小标题；去掉的是「N 项待处理」及其后面的文字提示。桌面小组件上的「N 项待处理」这次没有动。
- 对话卡片的快捷操作范围是待办与习惯两类（完成 / 撤销完成、打卡 / 撤销今日打卡）；记账、物品、笔记、体重卡片这次不加。
- 一张卡上同一条记录只保留一个撤销入口：卡片带有快捷操作时，不再显示卡内的「撤销」动作。
- 习惯列表用行尾文字按钮打卡，并提供撤销今日打卡。
- 待办勾选后的闪烁修复不引入乐观更新：勾选后仍等写入成功再刷新，只是重读期间不再用骨架屏替换列表；日程页同类的「正在读取…」闪动一并处理。

## 实际做过的验证

- **主流程完整 `npm run check`：通过。** 该命令包含 `flutter analyze`、全量 `flutter test` 与令牌 / 对比度 / 裸色守卫。本报告不记录未由本轮材料给出的测试条数。
- **三片定向测试：均通过**（入口与设置、待办与习惯列表、对话卡片）。各施工片按纪律不自行运行 flutter/dart，以上由主流程串行执行。
- **换人复审：三片共 6 条发现（1 + 3 + 2），必须修 0 条，复审后仍未解决 0 条。**
- 本轮修过的失败（均为测试侧或搭建方式，生产行为未改）：
  - `cc_helper_app/test/hub/hub_modules_page_test.dart:78` 误用不存在的 `tester.getBottomCenter`，改为 `tester.getRect(last).bottomCenter`；断言与用例数量未改。
  - `cc_helper_app/test/data_center/habit_inline_checkin_test.dart` 的在途断言改为 do-while，保证先画一帧再判「保存中…」（`:244-257`）；换 gated session 前先 `pumpWidget(const SizedBox.shrink())` 卸载旧树（`:358-370`）。
  - 同一文件的读屏用例收尾报 `A SemanticsHandle was active at the end of the test`，修复后通过（最终全量门禁在其之后执行）。
  - `cc_helper_app/test/chat/record_quick_actions_test.dart:53` 补 `import 'package:flutter_riverpod/misc.dart' show Override;`（与项目其他聊天测试同口径），解决编译错误；断言未改。

## 没做完与没验证

- **没有构建安装包、没有装到手机、没有提交、没有推送**；所有改动留在工作区。真机表现、实际拖动手感、手机上的系统字号与深色主题都未验证。
- 各施工片自身没有运行 `flutter analyze` / `flutter test`，它们的结论是静态推演；测试是否通过以主流程的完整门禁为准。
- 本轮未重新验证通知、桌面小组件实例、语音、附件等相邻链路；桌面小组件的「N 项待处理」与日程页现在口径不同（本次有意未动，见上）。
- 320×720、2 倍字号是组件层覆盖，不等于手机系统大字号验收；深色下这六条的界面未单独走查。

## 留给用户决定的问题

1. 日程页去掉「N 项待处理」后，桌面小组件仍保留同一句——是否要统一去掉（或统一保留）？
2. 对话卡片快操作这次只做待办与习惯；记账、物品、笔记、体重卡片是否也要加同类操作？
3. 待办勾选现在是「等写入成功再刷新」（不做乐观更新）。如果更在意即时反馈，是否要改成先显示完成、失败再回滚？
4. 入口页标签栏与设置 →「模块管理」各有一处排序入口。两处都保留，还是只留设置里的一处？
5. 习惯行内打卡用行尾文字按钮；是否够用，还是希望换成图标按钮或其他位置？

以上问题都不阻塞本轮交付，按当前实现使用即可；需要改动时再单独立项。
