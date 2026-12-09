# CC 现状底稿：通用界面与设计令牌

核对日期：2026-12-07。依据当前工作区代码（含接续前已有未提交内容）与现行决定；仅为静态能力核验，不构成构建、真机或独立验收通过。竞品事实的证据校正见第二轮 App 报告，本表只裁定 CC 现状。

## 一、结论先行

- 现行 Android 方向已是 C 留白极简、全无衬线、51项双主题令牌；上一轮仍引用 AD-042 清透钴蓝及不存在的设计路径，必须纠正。
- 共享分段 chip、状态胶囊、圆返回钮、线性图标、空错态和折线图已有；优化应优先复用而非增加第二套视觉系统。
- 图表已有单色连线、直接数值与可展开全文，不是“六个月折线规划”；可研究新图形而不重复建设。
- 守卫约束令牌值、裸色与规范真源引用，不等于自动证明真实画面布局/字号/对比度体验。

## 二、能力清单

| 能力 | 入口与路径 | 实现位置 | 备注 |
| --- | --- | --- | --- |
| 双主题51项令牌 | AppTokens | `cc_helper_app/lib/tokens/app_tokens.dart:11` | 37颜色+14非颜色，字阶/间距另为常量；旧名别名桥已移除。 |
| 三档主题 | ThemeMode | `cc_helper_app/lib/theme/app_theme.dart:29` | 跟随系统、浅色、深色即时切换，偏好持久化。 |
| 分段 chip | 数据中心筛选/表单 | `cc_helper_app/lib/data_center/data_center_widgets.dart:569` | 选中态语义和点击能力已有；Tab 与 chip 用途需保持一致。 |
| 状态胶囊 | DataCenterPill | `cc_helper_app/lib/data_center/data_center_widgets.dart:59` | 底字成对、文本状态；非会员角标体系。 |
| 线性图标与圆返回钮 | 全页面公共组件 | `cc_helper_app/lib/widgets/round_icon_button.dart:1` | 当前图标在共享表维护，新增形态不绕过统一渲染。 |
| 可访问趋势图 | 记账结果卡 | `cc_helper_app/lib/chat/widgets/trend_line_chart.dart:74` | 以令牌色绘制，基线/点/数值，并有完整 Semantics 及展开金额。 |
| 设计守卫 | 仓库工具 | `cc_helper_app/tool/check_tokens.dart:6` | 令牌名值对应真源；裸色扫描与规范只引用守卫独立运行。 |

## 三、约束

- AD-046 全无衬线及 C 方向，AD-047 51项和旧名收口，AD-048 浮动圆钮，AD-049 品牌形态；docs/android/history/decisions.md:52、:53、:55、:54。
- 唯一真源路径为 docs/android/design/android-design-tokens.md；方向说明为 docs/android/design/android-design-direction.md。R1 把方向文件误放在 docs/design 目录下，该位置不存在。
- 保留状态文字、最小热区和无障碍文本，不能只凭竞品小字号/低对比视觉照搬；cc_helper_app/lib/chat/widgets/scroll_to_latest_fab.dart:46。
- 裸色守卫扫描 lib 中字面值，不能替代所有原生/动态生成图形验证；cc_helper_app/tool/scan_bare_colors.dart:7。

## 四、可复用的现成件

- AppFontScale/AppSpacing 与颜色/半径统一表：cc_helper_app/lib/tokens/app_tokens.dart:31。
- 主题到 Material 组件映射：cc_helper_app/lib/theme/app_theme.dart:437。
- 共享 chip/胶囊/空态：cc_helper_app/lib/data_center/data_center_widgets.dart:59、:371、:569。
- 规范单源守卫：cc_helper_app/tool/check_android_design_spec.mjs:7；令牌核对：cc_helper_app/tool/check_tokens.dart:6。

## 五、上一轮借鉴项复核

上一轮编号以 `docs/android/research/app-benchmark-2026-12-07/borrowable.md` 为主；不采用 widgets.md 的同号异义。分类中的“有误”指当前仍不能成立的现状描述；未查明历史写作时点的能力不强行标成“后来才有”。

| 借鉴项 | CC 现状 | 上一轮说法 | 依据 | 现状说明 |
| --- | --- | --- | --- | --- |
| BJ-13 主题命名与皮肤集 | 不适用 | 有误 | `cc_helper_app/lib/theme/app_theme.dart:29`；`docs/android/history/decisions.md:52` | 当前是 C 方向的三档明暗主题，不再是 AD-042 B 方向；未授权壁纸皮肤市场，且其设计路径错误。 |
| BJ-31 分段选择器规格 | 部分已有 | 准确 | `cc_helper_app/lib/data_center/data_center_widgets.dart:569`；`cc_helper_app/lib/hub/hub_page.dart:208` | 已有分段 chip 与入口 Tab；需要的是模式适用/键盘语义统一，不必先加颜色令牌。 |
| BJ-32 状态徽标三类 | 部分已有 | 准确 | `cc_helper_app/lib/data_center/data_center_models.dart:89`；`cc_helper_app/lib/settings/ai_service_page.dart:123` | 状态与计数现有；会员角标没有且无会员业务需要，不应为凑三类新建组件。 |
| BJ-34 图表视觉纪律 | 部分已有 | 有误 | `cc_helper_app/lib/chat/widgets/trend_line_chart.dart:74`；`cc_helper_app/lib/chat/widgets/trend_line_chart.dart:248` | 真实折线已经实现，单色/数值/零基线/文字等价已有；需要验证新图形时再补守卫，R1“仅规划”和设计路径错误。 |

## 六、未解决的问题

- 若扩图表，先定义低数据量、全零、极大差、长数字和读屏等价，不照搬省略小分类规则。
- 现行 trend_line_chart 使用 accent-4，方向说明限制身份色主要位置，存在规范描述与特例表达需对账之处；本轮只登记不擅改真源。
- 本轮未运行设计守卫，也未验收屏幕呈现；引用工具只说明约束内容。
