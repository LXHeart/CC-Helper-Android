# CC 现状底稿：待办与提醒

核对日期：2026-12-07。依据当前工作区代码（含接续前已有未提交内容）与现行决定；仅为静态能力核验，不构成构建、真机或独立验收通过。竞品事实的证据校正见第二轮 App 报告，本表只裁定 CC 现状。

## 一、结论先行

- 现有待办是有日期/时刻、重复与提醒策略的本地任务列表；数据中心已有今天/以后/已完成三种筛选。
- 没有日程月历、四象限、优先级或标签模型；上一轮把“列表+日历”写成已有不准确。
- 本地通知完成事务和桌面完成/15秒撤销均已存在；新视图应复用该状态机。

## 二、能力清单

| 能力 | 入口与路径 | 实现位置 | 备注 |
| --- | --- | --- | --- |
| 任务字段与重复 | todo.add/update 和本地表单 | `cc_helper_app/lib/agent/tools/todo_tools.dart:251` | 日期、时刻、日/周/月/年重复；提醒默认/提前/截止/自定义/关闭。 |
| 列表筛选 | 数据中心待办 | `cc_helper_app/lib/data_center/module_list_page.dart:619` | 今天、以后、已完成；不是月历或优先级象限。 |
| 今日跨域聚合 | /today | `cc_helper_app/lib/today/today_items.dart:31` | 今天及逾期未完成项按日期时刻排序。 |
| 提醒排程与取消 | 原生通知桥 | `cc_helper_app/lib/notify/todo_alarm_bridge.dart:166` | 支持排程、取消和恢复核对；具体可靠性需设备验证。 |
| 通知完成事务 | 通知操作按钮 | `cc_helper_app/lib/notify/todo_complete_action.dart:279` | 落库成功后撤通知、重复任务生成下一期；有幂等/陈旧版本语义。 |
| 桌面完成与撤销 | todo 小组件 | `cc_helper_app/lib/widgets/widget_projection_actions.dart:29` | 通过相同命令层写入；撤销受15秒硬窗口约束。 |

## 三、约束

- AD-018/AD-025/AD-026 定义提醒时机、截止版本、免打扰与系统迟发边界；docs/android/history/decisions.md:24。
- AD-019 允许完整本地管理，保持对话首页；docs/android/history/decisions.md:25。
- AD-046 允许桌面待办完成，不能再用旧“桌面只读”否决现能力；docs/android/history/decisions.md:52。
- 不承诺强停后到达或秒级必达；相关需求的系统边界见 docs/android/requirements/overview.md:107。

## 四、可复用的现成件

- TodoFilter 和既有分段控件：cc_helper_app/lib/data_center/module_list_page.dart:619。
- 本地日期筛选投影：cc_helper_app/lib/today/today_items.dart:31。
- 后台完成事务：cc_helper_app/lib/notify/todo_complete_action.dart:279；桌面复用分发：cc_helper_app/lib/widgets/widget_projection_actions.dart:119。

## 五、上一轮借鉴项复核

上一轮编号以 `docs/android/research/app-benchmark-2026-12-07/borrowable.md` 为主；不采用 widgets.md 的同号异义。分类中的“有误”指当前仍不能成立的现状描述；未查明历史写作时点的能力不强行标成“后来才有”。

| 借鉴项 | CC 现状 | 上一轮说法 | 依据 | 现状说明 |
| --- | --- | --- | --- | --- |
| BJ-25 正交任务视图 | 部分已有 | 有误 | `cc_helper_app/lib/data_center/module_list_page.dart:619`；`cc_helper_app/lib/agent/tools/todo_tools.dart:251` | 现为时间/完成状态列表与今天聚合，没有待办月历；四象限还缺重要性维度，不能把“紧急”直接等同逾期。 |

## 六、未解决的问题

- 优先新增按现有日期字段生成的只读周列表还是月历，由用户选定；四象限需新增优先级模型。
- 不要把通知“完成”或桌面“撤销”分叉成视图专用写入路径。
- 本轮未核验设备通知准点、强停恢复、后台完成。
