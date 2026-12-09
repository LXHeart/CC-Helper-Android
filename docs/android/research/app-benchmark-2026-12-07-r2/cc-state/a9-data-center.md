# CC 现状底稿：数据中心

核对日期：2026-12-07。依据当前工作区代码（含接续前已有未提交内容）与现行决定；仅为静态能力核验，不构成构建、真机或独立验收通过。竞品事实的证据校正见第二轮 App 报告，本表只裁定 CC 现状。

## 一、结论先行

- 数据中心已是六类本地完整管理，而非早期只读页；入口固定为单列卡片六行和真实计数。
- 列表/详情/表单、状态胶囊、筛选/空错态、对话回填均有公共件；不宜为“借鉴宫格”重做已有基础。
- 没有入口排序隐藏/折叠偏好；目前仅六域，先证明信息拥挤才值得加配置。
- 空态已经区分真空与筛选空并给操作按钮，上一轮笼统称文案不统一没有逐项证据。

## 二、能力清单

| 能力 | 入口与路径 | 实现位置 | 备注 |
| --- | --- | --- | --- |
| 六模块本地入口与计数 | /data-center | `cc_helper_app/lib/data_center/data_center_page.dart:65` | 单列六行；失败显示读取失败而非0。 |
| 详情/新增/编辑 | 各模块本地页面 | `cc_helper_app/lib/data_center/module_detail_page.dart:273` | 适用动作依域而定；习惯改名，删除确认明确对象。 |
| 模块筛选 | 列表页 | `cc_helper_app/lib/data_center/module_list_page.dart:727` | 记账月份/方向/分类、待办今天/以后/完成；不是全局联邦搜索。 |
| 可行动空态 | 列表无记录 | `cc_helper_app/lib/data_center/module_list_page.dart:906` | 筛选空提供清除筛选；真空提供新增并说明无需密钥或网络。 |
| 统一状态胶囊 | 行与详情 | `cc_helper_app/lib/data_center/data_center_models.dart:89` | 状态必带文字，底/字色成对；不只靠颜色。 |
| 回到对话修改 | 详情引导 | `cc_helper_app/lib/data_center/data_center_models.dart:85` | 只填草稿、不自动发送；本地操作与命令层继续共用记录身份。 |

## 三、约束

- AD-019 覆盖 AD-006 早期只读限定，六域可离线管理；docs/android/history/decisions.md:25。
- 模块枚举是固定六域，隐藏入口不能等同清除数据；cc_helper_app/lib/data_center/data_center_models.dart:20。
- 写入成功才更新可见态，不可逆动作确认范围；docs/android/requirements/overview.md:120 与 :124。
- 现行 C 单列卡片与身份色位置受设计真源约束；docs/android/design/android-design-direction.md:17。

## 四、可复用的现成件

- DataCenterEmptyState：cc_helper_app/lib/data_center/data_center_widgets.dart:371；ErrorState：同文件:449。
- 带状态与操作的行：cc_helper_app/lib/data_center/data_center_widgets.dart:163；DataCenterChip：同文件:569。
- 按模块删除范围文案：cc_helper_app/lib/data_center/dc_writes.dart:145。

## 五、上一轮借鉴项复核

上一轮编号以 `docs/android/research/app-benchmark-2026-12-07/borrowable.md` 为主；不采用 widgets.md 的同号异义。分类中的“有误”指当前仍不能成立的现状描述；未查明历史写作时点的能力不强行标成“后来才有”。

| 借鉴项 | CC 现状 | 上一轮说法 | 依据 | 现状说明 |
| --- | --- | --- | --- | --- |
| BJ-09 宫格与可折叠分组 | 部分已有 | 准确 | `cc_helper_app/lib/data_center/data_center_page.dart:65` | 六域入口已有，但目前单列卡片无折叠；宫格不是缺失能力，只是待验证的另一形态。 |
| BJ-28 可配置模块入口 | 没有 | 准确 | `cc_helper_app/lib/data_center/data_center_page.dart:93`；`cc_helper_app/lib/data_center/data_center_models.dart:20` | 顺序取固定枚举，没有隐藏/排序偏好；先验证六域是否造成检索负担。 |
| BJ-30 空态承担教学 | 已有 | 有误 | `cc_helper_app/lib/data_center/module_list_page.dart:906`；`cc_helper_app/lib/data_center/data_center_widgets.dart:371` | 当前空态已有原因、无需网络说明和新增/清筛选路径；“质量不统一”应以具体差异证明，不能当成整套缺失。 |
| BJ-33 折叠分组与数量 | 部分已有 | 准确 | `cc_helper_app/lib/data_center/data_center_page.dart:198`；`cc_helper_app/lib/data_center/data_center_widgets.dart:345` | 数量与分组标题已有，折叠持久状态没有；组合控件可作为低优先候选。 |

## 六、未解决的问题

- 跨模块搜索若涉及笔记正文/个人记忆，须明确范围与本地隐私边界，不能因宫格研究顺带扩出网。
- 排序隐藏应保留恢复默认和“仍有数据”的可发现路径，且不要影响 Today/通知/桌面。
- 本轮只核读页面与命令接口，不验证存储损坏恢复、导出或清空。
