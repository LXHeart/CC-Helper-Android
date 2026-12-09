# CC 现状底稿：今天页与入口页

核对日期：2026-12-07。依据当前工作区代码（含接续前已有未提交内容）与现行决定；仅为静态能力核验，不构成构建、真机或独立验收通过。竞品事实的证据校正见第二轮 App 报告，本表只裁定 CC 现状。

## 一、结论先行

- 启动首页仍是对话；入口页按 AD-049 固定为设置/数据中心两格 Tab，不能把竞品工作台替换首页直接算常规优化。
- 今天页已有逾期及今日待办、效期物品、今日未打卡习惯的真实投影；它不复制业务记录。
- 全局功能搜索、上次使用回顾、可完成的新手学习清单尚无实现；需要按用户寻找入口的具体困难排序。
- 现有卡片已经完成视觉承载，卡片显隐/排序/独立菜单尚无偏好模型。

## 二、能力清单

| 能力 | 入口与路径 | 实现位置 | 备注 |
| --- | --- | --- | --- |
| 对话首页与路由 | 应用入口 | `cc_helper_app/lib/app.dart:73` | 设置、数据中心、今天、个人记忆、入口页均有显式路由。 |
| 两格入口页 | 对话顶部品牌浮层 | `cc_helper_app/lib/hub/hub_page.dart:208` | 设置/数据中心 Tab；业务计数读真实 provider，读失败不编值。 |
| 今日待办与逾期 | /today | `cc_helper_app/lib/today/today_items.dart:31` | 按原记录 id 投影，日期时刻排序，未定日期留在全部列表。 |
| 临期物品聚合 | /today | `cc_helper_app/lib/today/today_items.dart:59` | 沿用有效到期日与阈值，排除已处理物品。 |
| 今日习惯 | /today | `cc_helper_app/lib/today/today_items.dart:95` | 只列当日本地日尚未打卡的已创建习惯。 |
| 可编辑场景例句 | 空对话引导 | `cc_helper_app/lib/chat/starter_scenarios.dart:19` | 有/无模型能力使用不同例句；点击只填草稿，不自动发送或落业务库。 |

## 三、约束

- AD-002 与 AD-019 维持对话为主入口；docs/android/history/decisions.md:8 与 :25。
- AD-049 用户指定入口页只保留设置与数据中心两格 Tab；docs/android/history/decisions.md:54。增加第三栏、全功能工作台或改启动页均需用户重裁。
- 今天页是只读来源投影，复用源记录身份，不另建一份任务库；cc_helper_app/lib/today/today_items.dart:7。
- AD-006 早期“不保留今日总览”不能被当作当前没有 TodayPage 的证明；当前实际实现见 cc_helper_app/lib/app.dart:77。历史决定与后续实现分层记录。

## 四、可复用的现成件

- TodayItem 来源链接与原因字段：cc_helper_app/lib/today/today_items.dart:8。
- 入口页真实计数渲染：cc_helper_app/lib/hub/hub_page.dart:388。
- 不会自动发送的场景组件：cc_helper_app/lib/chat/widgets/starter_scenarios.dart:7。

## 五、上一轮借鉴项复核

上一轮编号以 `docs/android/research/app-benchmark-2026-12-07/borrowable.md` 为主；不采用 widgets.md 的同号异义。分类中的“有误”指当前仍不能成立的现状描述；未查明历史写作时点的能力不强行标成“后来才有”。

| 借鉴项 | CC 现状 | 上一轮说法 | 依据 | 现状说明 |
| --- | --- | --- | --- | --- |
| BJ-03 卡片首页与独立菜单 | 部分已有 | 有误 | `cc_helper_app/lib/today/today_page.dart:136`；`cc_helper_app/lib/hub/hub_page.dart:443` | 今天页与入口已有卡片；“正在做卡片化”不能表示尚未实现。缺的是卡片菜单、显隐和排序。 |
| BJ-07 时间总览/日历内嵌期限 | 部分已有 | 有误 | `cc_helper_app/lib/today/today_items.dart:59`；`cc_helper_app/lib/today/today_page.dart:149` | 今天页已经聚合临期物品；还没有全月份跨域日历，不能概括为完全没有到期总览。信用还款模型另需范围确认。 |
| BJ-08 全局功能搜索 | 没有 | 准确 | `cc_helper_app/lib/hub/hub_page.dart:292`；`cc_helper_app/lib/chat/starter_scenarios.dart:19` | 当前入口为固定导航和例句，无跨功能搜索结果列表；模块内数据搜索不是同一能力。 |
| BJ-10 可自定义启动工作台 | 部分已有 | 有误 | `cc_helper_app/lib/app.dart:73`；`cc_helper_app/lib/today/today_page.dart:136` | 今天页三域投影已有，但不是启动首页、没有自定义启动偏好；要改变首页必须重裁 AD-002。 |
| BJ-15 上次使用提示 | 没有 | 准确 | `cc_helper_app/lib/app.dart:73`；`cc_helper_app/lib/today/today_page.dart:127` | 未见最近模块持久化和回访提示；历史对话与恢复上次工具入口应区分。 |
| BJ-23 可勾选新手引导 | 部分已有 | 准确 | `cc_helper_app/lib/chat/starter_scenarios.dart:19`；`cc_helper_app/lib/chat/widgets/starter_scenarios.dart:49` | 已有可编辑例句，没有学习进度状态；若做学习清单须独立于真实待办数据。 |
| BJ-26 侧栏视图选择器 | 不适用 | 准确 | `cc_helper_app/lib/hub/hub_page.dart:208`；`docs/android/history/decisions.md:54` | 有今天与数据中心不同路由，但最新入口明确两格 Tab；固定侧栏并非已授权形态。可借鉴导航语义，不能照搬侧栏。 |

## 六、未解决的问题

- 功能搜索若进入入口页，应保留 AD-049 两格结构，搜索功能索引而非默认搜索隐私内容。
- 今天页全量时间视图需明确日期跨度与物品/待办/习惯的不同语义。
- 新手进度是否需要持久化与重置，尚未决定；不要插入虚构业务记录。
