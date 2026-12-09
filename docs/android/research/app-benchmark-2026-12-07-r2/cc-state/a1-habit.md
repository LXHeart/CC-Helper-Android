# CC 现状底稿：习惯

核对日期：2026-12-07。依据当前工作区代码（含接续前已有未提交内容）与现行决定；仅为静态能力核验，不构成构建、真机或独立验收通过。竞品事实的证据校正见第二轮 App 报告，本表只裁定 CC 现状。

## 一、结论先行

- 现有产品是每日二态习惯：创建、改名、今日打卡与撤销、删除；历史月份可读，不支持过去或未来补卡。
- 连续天数已有确定性算法，并由详情、对话和桌面投影复用；月份和年份完成数尚未形成用户可见统计总览。
- 周矩阵、热力频率和多月浏览属于展示增量；评分、量化目标、每周频率是现需求明确排除项，不能作为“漏做”直接开发。
- 删除按钮已按对象命名，上一轮认为 CC 只有“确定/取消”不成立。

## 二、能力清单

| 能力 | 入口与路径 | 实现位置 | 备注 |
| --- | --- | --- | --- |
| 创建与改名 | 对话工具、数据中心表单 | `cc_helper_app/lib/agent/commands/habit_commands.dart:36` | name 为单行 1–30 码点；同名通过 id 区分；模型只保存 id/name/创建日。 |
| 今日打卡与撤销 | 详情、本地命令、小组件 | `cc_helper_app/lib/agent/commands/habit_commands.dart:105` | 队列内重读、唯一日键和重复幂等；撤销只针对当前本地日。 |
| 连续天数 | 详情、对话、桌面 | `cc_helper_app/lib/core_logic/habit/habit.dart:76` | 今天未打但昨日已打时从昨日计；创建前和未来噪声不计。 |
| 只读月历 | 习惯详情 | `cc_helper_app/lib/data_center/habit_calendar.dart:102` | 单月上下切换；已打卡日着色；创建前和未来不可交互。 |
| 今日状态与详情字段 | 数据中心详情 | `cc_helper_app/lib/data_center/module_detail_page.dart:1560` | 今日状态、连续天数、创建日期；未提供评分、月/年累计总览。 |
| 桌面打卡与撤销 | 习惯小组件 | `cc_helper_app/lib/widgets/widget_projection_actions.dart:35` | 已通过统一命令层接入；实现存在不代表本轮真机验收。 |

## 三、约束

- AD-020 定义每日目标、仅当天打卡、连续天数、只读历史；见 docs/android/history/decisions.md:26。
- 批9明确不做评分、排行榜、成就、徽章、社交、量化目标、归档、每周频率、自定义周期；且本期不新增每日提醒。见 docs/android/requirements/batch9-draft/01-analyst-requirements.md:526 与 :56。
- AD-046 修订桌面可操作范围；习惯当天可撤，不能复活原 AD-021 全只读限制。见 docs/android/history/decisions.md:52。
- 数据结构无 skip、value、frequency；增加第三状态不是换图标，需要定义旧记录迁移、分母与连续口径。见 cc_helper_app/lib/storage/envelope.dart:434。

## 四、可复用的现成件

- 日期合法性及 UTC 日序：cc_helper_app/lib/core_logic/habit/habit.dart:33；按月枚举真实日键：同文件:121。
- 权威命令与持久化事务：cc_helper_app/lib/agent/commands/habit_commands.dart:105。
- 月历及文字等价信息：cc_helper_app/lib/data_center/habit_calendar.dart:221；详情复用：cc_helper_app/lib/data_center/module_detail_page.dart:760。

## 五、上一轮借鉴项复核

上一轮编号以 `docs/android/research/app-benchmark-2026-12-07/borrowable.md` 为主；不采用 widgets.md 的同号异义。分类中的“有误”指当前仍不能成立的现状描述；未查明历史写作时点的能力不强行标成“后来才有”。

| 借鉴项 | CC 现状 | 上一轮说法 | 依据 | 现状说明 |
| --- | --- | --- | --- | --- |
| BJ-11 连续打卡卡三重表达 | 部分已有 | 准确 | `cc_helper_app/lib/data_center/module_detail_page.dart:1581`；`cc_helper_app/lib/core_logic/habit/habit.dart:121` | 已有连续与月历史；没有周七格摘要和完成率。率的分母需从创建日算且排除未来日。 |
| BJ-16 成绩/月/年/总数四维总览 | 没有 | 准确 | `cc_helper_app/lib/data_center/module_detail_page.dart:1583`；`docs/android/requirements/batch9-draft/01-analyst-requirements.md:526` | 四维总览未实现；月/年计数可另提，成绩评分与已定范围冲突，不能打包采纳。 |
| BJ-17 成绩与历史双图表 | 没有 | 准确 | `cc_helper_app/lib/data_center/module_detail_page.dart:696`；`docs/android/requirements/batch9-draft/01-analyst-requirements.md:526` | 详情只有历史月历和连续；客观次数图可研究，成绩图需要先修订不做评分的边界。 |
| BJ-18 多月日历与频率热力 | 部分已有 | 准确 | `cc_helper_app/lib/data_center/habit_calendar.dart:66`；`cc_helper_app/lib/data_center/habit_calendar.dart:237` | 单月只读日历已有，连续多月与星期频率图没有。优先复用日键而非引入第二套统计。 |
| BJ-19 跳过/完成/未完成三态 | 部分已有 | 准确 | `cc_helper_app/lib/storage/envelope.dart:467`；`cc_helper_app/lib/core_logic/habit/habit.dart:103` | 现为存在即完成；未记录为空白且无负面标签。三态尚无模型，不能断言现有二态统计“失真”，它与当前每日规则一致。 |
| BJ-21 用完成状态代替删除按钮 | 不适用 | 有误 | `cc_helper_app/lib/data_center/dc_writes.dart:202`；`docs/android/requirements/overview.md:124` | 现有按钮是“删除这个习惯”，确认写明全部打卡条数与不可撤销；用“完成了”表达删除会混淆授权。竞品原文另由 App 报告复核。 |
| BJ-29 周/月/记录三视图 | 部分已有 | 准确 | `cc_helper_app/lib/data_center/habit_calendar.dart:27`；`cc_helper_app/lib/data_center/module_detail_page.dart:760` | 单习惯月历已有；跨习惯周矩阵和独立记录时间线未实现。 |

## 六、未解决的问题

- 是否新增只读的月/年累计、周矩阵，需要用户选择收益与界面密度；本轮不改变决定。
- 若引入 skip 或量化习惯，先定义迁移、连续算法、提醒、桌面与备份契约，再开发。
- 本轮仅核对代码和需求，不验证真实设备打卡/跨日/跨时区。
