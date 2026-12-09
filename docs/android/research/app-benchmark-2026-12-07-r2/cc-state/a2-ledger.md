# CC 现状底稿：记账

核对日期：2026-12-07。依据当前工作区代码（含接续前已有未提交内容）与现行决定；仅为静态能力核验，不构成构建、真机或独立验收通过。竞品事实的证据校正见第二轮 App 报告，本表只裁定 CC 现状。

## 一、结论先行

- 对话和本地表单均有支出/收入录入；没有账户余额、转账和多账本数据模型，三模式不是零成本布局扩展。
- 普通 ledger.query 已给支出合计、收入合计、结余与明细；ledger.stats 已给分类占比和六个月趋势，上一轮两项缺口描述错误。
- 可补的是数据中心筛选后的可见汇总和统计发现性；不能把已有统计重新列为从零建设。
- 预算与消费评价明确不做；图表形态不能改变金额全量与尾差口径。

## 二、能力清单

| 能力 | 入口与路径 | 实现位置 | 备注 |
| --- | --- | --- | --- |
| 收支录入与编辑 | 对话 ledger.add/update、本地记账表单 | `cc_helper_app/lib/data_center/module_form_page.dart:1881` | 金额、方向、固定分类、日期、备注；支出/收入共壳，暂无账户和转账字段。 |
| 普通查询汇总与明细 | ledger.query | `cc_helper_app/lib/agent/tools/ledger_tools.dart:667` | 全量匹配记录先确定性合计，再生成卡片；回填记录上限另受上下文控制。 |
| 月度统计与分类占比 | ledger.stats | `cc_helper_app/lib/agent/tools/ledger_tools.dart:1022` | 整数分求和，分类百分比按既有规则分配尾差。 |
| 六个月趋势 | 对话统计结果卡 | `cc_helper_app/lib/agent/tools/ledger_tools.dart:1054` | 趋势锚定所选月、收支方向；含零月份，不偷换成当前月。 |
| 趋势可视与逐月全文 | 结果卡折线图 | `cc_helper_app/lib/chat/widgets/trend_line_chart.dart:56` | 图与可展开逐月金额、无障碍全文相配。 |
| 本地筛选 | 数据中心记账列表 | `cc_helper_app/lib/data_center/module_list_page.dart:567` | 按月、收支、出现过的分类筛选；筛选列表未提供与对话同款汇总头。 |

## 三、约束

- AD-009 要求统计数值由工具确定性提供，不让模型自算；docs/android/history/decisions.md:15。
- 预算、消费评价明确排除；docs/android/requirements/overview.md:56。
- 既有方向枚举仅支出/收入，金额用整数分；cc_helper_app/lib/core_logic/ledger/ledger.dart:25 与 :43。
- 删除需对象范围确认；cc_helper_app/lib/data_center/dc_writes.dart:163。

## 四、可复用的现成件

- ledger.query 合计逻辑：cc_helper_app/lib/agent/tools/ledger_tools.dart:667；扩展到本地筛选时应抽共享纯函数，避免复制漂移。
- 分类尾差及趋势生成：cc_helper_app/lib/agent/tools/ledger_tools.dart:1045；TrendLineChart：cc_helper_app/lib/chat/widgets/trend_line_chart.dart:57。
- 既有记账表单壳与方向切换：cc_helper_app/lib/data_center/module_form_page.dart:1881。

## 五、上一轮借鉴项复核

上一轮编号以 `docs/android/research/app-benchmark-2026-12-07/borrowable.md` 为主；不采用 widgets.md 的同号异义。分类中的“有误”指当前仍不能成立的现状描述；未查明历史写作时点的能力不强行标成“后来才有”。

| 借鉴项 | CC 现状 | 上一轮说法 | 依据 | 现状说明 |
| --- | --- | --- | --- | --- |
| BJ-01 三模式共骨架面板 | 部分已有 | 准确 | `cc_helper_app/lib/data_center/module_form_page.dart:1881`；`cc_helper_app/lib/core_logic/ledger/ledger.dart:25` | 支出/收入共用表单已有，紧凑记账面板没有；转账需账户双边记账语义，不能以“零布局成本”推导低成本实施。 |
| BJ-02 搜索先给聚合数字 | 部分已有 | 有误 | `cc_helper_app/lib/agent/tools/ledger_tools.dart:667`；`cc_helper_app/lib/data_center/module_list_page.dart:727` | 对话普通查询已有汇总，最近一笔只是专用意图分支；缺口限于本地筛选列表汇总和任意区间一致性。 |
| BJ-04 环形分类图 | 部分已有 | 有误 | `cc_helper_app/lib/agent/tools/ledger_tools.dart:1045`；`cc_helper_app/lib/chat/widgets/trend_line_chart.dart:56` | 分类占比和趋势都已实现；尚无环形图/旋转。小项可以合并展示但不得从统计结果静默丢弃。 |

## 六、未解决的问题

- 是否需要环形图，应以分类阅读任务验证；不应仅因竞品有旋转交互就列必做。
- 多账本、账户与转账会扩存储/备份/查询规则，超出当前简单收支域，须独立立项。
- 本轮未执行金额/趋势测试；这里只证明代码路径存在。
