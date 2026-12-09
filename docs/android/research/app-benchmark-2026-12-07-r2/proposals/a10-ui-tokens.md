# 优化方案：通用界面与设计令牌

研究日期：2026-12-07；仅分析与建议，尚未修改产品代码。现状为当前含既有未提交修改的工作区。

## 一、小结

保持现51项真源。R2-56与59同包做真实可读性验证；R2-45仅补适用规则。现状态、图表、间距不因竞品截图而整体重写。

本区共8项；有价值的增量与已实现项分别判定，不为凑足数量增加项目。现状详情见 [底稿](../cc-state/a10-ui-tokens.md)。

## 二、方案清单

### R2-18 命名皮肤与品牌装饰（需用户裁决）

- **结论**：与现行决定冲突。冲突：AD-046及方向C真源；多皮肤需用户重裁。
- **CC 现状**：现为方向C三档明暗主题和既有品牌设计。 代码：docs/android/history/decisions.md:52；cc_helper_app/lib/theme/app_theme.dart:29。
- **差距**：皮肤商店/多套主题会改变设计真源及支持范围。
- **建议**：不引入命名皮肤和壁纸装饰体系；保留可理解的跟随系统、浅色、深色选择。
- **改动范围与工作量**：不排实施工期；先补证据或裁决，不用S包装未知范围。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：不做；前置：无；不进入实施批次。
- **验收要点**：仅回归三档主题切换与持久化；新增皮肤前须重审全屏及原生组件配色。
- **证据**：L3 [mh-15-theme](../evidence/digests/mh-15-theme.txt)；CC静态核验：docs/android/history/decisions.md:52；cc_helper_app/lib/theme/app_theme.dart:29。

### R2-30 删除按钮使用明确动词

- **结论**：已有无需做。
- **CC 现状**：习惯删除已用明确动词与范围确认。 代码：cc_helper_app/lib/data_center/dc_writes.dart:202。
- **差距**：Loop“未完成／完成了”是删除歧义反例，不是优点。
- **建议**：保留“删除这个习惯”等对象化授权，不能改成完成状态文案。
- **改动范围与工作量**：不排实施工期；先补证据或裁决，不用S包装未知范围。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：不做；前置：无；不进入实施批次。
- **验收要点**：确认框明确删除对象和记录范围，取消不写入；本轮未执行删除。
- **证据**：L3 [hb-18-delete-confirm](../evidence/digests/hb-18-delete-confirm.txt)；CC静态核验：cc_helper_app/lib/data_center/dc_writes.dart:202。

### R2-45 分段控件匹配切换层级

- **结论**：部分已有。
- **CC 现状**：已有筛选chip与入口Tab。 代码：cc_helper_app/lib/data_center/data_center_widgets.dart:569；cc_helper_app/lib/hub/hub_page.dart:208。
- **差距**：还可明确它们分别表达筛选条件与页面导航，未发现必须换组件的缺陷。
- **建议**：在现规范中补适用规则并对新增页面复用；原页面只有出现语义/焦点问题才改。无需新令牌和第三种分段样式。
- **改动范围与工作量**：S（一天内）：文案、资源或单组件规则检查；含必要人工回归，不含新增数据模型。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：P2；前置：无；建议批次5。
- **验收要点**：读屏可听当前选中项，方向键/触控焦点可达；筛选不会意外当作页面返回，选项长文案可换行或水平滚动。
- **证据**：L3 [tk-22-focus](../evidence/digests/tk-22-focus.txt)；L3 [qj-22-panel](../evidence/digests/qj-22-panel.txt)；L3 [mh-01-home](../evidence/digests/mh-01-home.txt)；L3 [hb-16-detail-scored](../evidence/digests/hb-16-detail-scored.txt)；CC静态核验：cc_helper_app/lib/data_center/data_center_widgets.dart:569；cc_helper_app/lib/hub/hub_page.dart:208。

### R2-46 状态文字与颜色并用

- **结论**：已有无需做。
- **CC 现状**：现状态带文本，底/字颜色成对；AI状态已有文字。 代码：cc_helper_app/lib/data_center/data_center_models.dart:89；cc_helper_app/lib/settings/ai_service_page.dart:123。
- **差距**：没有会员业务，不需要为凑三类造会员角标。
- **建议**：复用状态胶囊和计数，不新增重复状态组件；R2-58是同一约束的交叉来源。
- **改动范围与工作量**：不排实施工期；先补证据或裁决，不用S包装未知范围。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：不做；前置：无；不进入实施批次。
- **验收要点**：去掉颜色后仍可读状态；计数和状态不混用，错误状态不能只出现一个色点。
- **证据**：L3 [tk-21-quadrant-real](../evidence/digests/tk-21-quadrant-real.txt)；L3 [qj-17-auto](../evidence/digests/qj-17-auto.txt)；L3 [mh-15-theme](../evidence/digests/mh-15-theme.txt)；L3 [hb-07-settings](../evidence/digests/hb-07-settings.txt)；CC静态核验：cc_helper_app/lib/data_center/data_center_models.dart:89；cc_helper_app/lib/settings/ai_service_page.dart:123。

### R2-48 图表标题和数值分层

- **结论**：已有无需做。
- **CC 现状**：既有折线图含基线、点、数值、文字等价和展开金额。 代码：cc_helper_app/lib/chat/widgets/trend_line_chart.dart:74；cc_helper_app/lib/chat/widgets/trend_line_chart.dart:248。
- **差距**：不能继续按“仅规划”重复建设。
- **建议**：新图表沿用范围、单位和全文规则；现有accent-4与方向说明的特例描述先记录为设计对账问题，不擅改颜色真源。
- **改动范围与工作量**：不排实施工期；先补证据或裁决，不用S包装未知范围。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：不做；前置：无；不进入实施批次。
- **验收要点**：扩图表时核对全零、单点、极大差值和读屏全文；本轮静态路径不算视觉验收。
- **证据**：L3 [tk-22-focus](../evidence/digests/tk-22-focus.txt)；L3 [qj-04-report](../evidence/digests/qj-04-report.txt)；L3 [mh-14-widgets](../evidence/digests/mh-14-widgets.txt)；L3 [hb-16-detail-scored](../evidence/digests/hb-16-detail-scored.txt)；CC静态核验：cc_helper_app/lib/chat/widgets/trend_line_chart.dart:74；cc_helper_app/lib/chat/widgets/trend_line_chart.dart:248。

### R2-56 字号层级而非抄字体数值

- **结论**：部分已有。
- **CC 现状**：已有字阶/间距与双主题令牌，本轮没有测CC大字体全屏。 代码：cc_helper_app/lib/tokens/app_tokens.dart:31；docs/android/design/android-design-tokens.md:189。
- **差距**：竞品量测只给层级参考，CC仍需真实窄屏/大字体可读性证据。
- **建议**：建立现有主路径的100%/130%/最大系统字体验证样本，发现截断才定点修布局。保持现字阶不照搬估算sp；结果要含原生小组件。
- **改动范围与工作量**：M（2～4人日）：复用现有数据与组件，涉及投影/入口/状态及有代表性的设备回归；若原型未通过则停止扩实现。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：P1；前置：无；建议批次2。
- **验收要点**：在各字体档完成设置查找、表单保存前检查、详情和确认框阅读；关键数字/按钮不截断，读屏全文与可见内容一致；不靠缩小文字过关。
- **证据**：L3 [hb-07-settings](../evidence/digests/hb-07-settings.txt)；L3 [qj-17-auto](../evidence/digests/qj-17-auto.txt)；L3 [mh-15-theme](../evidence/digests/mh-15-theme.txt)；L3 [tk-01-welcome](../evidence/digests/tk-01-welcome.txt)；CC静态核验：cc_helper_app/lib/tokens/app_tokens.dart:31；docs/android/design/android-design-tokens.md:189。

### R2-57 卡片边距和列表密度

- **结论**：证据不足。
- **CC 现状**：已有方向C留白和22卡圆角体系。 代码：docs/android/design/android-design-direction.md:17；cc_helper_app/lib/tokens/app_tokens.dart:31。
- **差距**：竞品边距随场景10～32dp变化，不能推出全局应缩紧。
- **建议**：不统一改边距；有具体拥挤问题时按R2-56验证再局部调整。
- **改动范围与工作量**：不排实施工期；先补证据或裁决，不用S包装未知范围。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：不做；前置：无；不进入实施批次。
- **验收要点**：未来同任务比较信息读取和误触，不以同屏装更多文字作为唯一通过条件。
- **证据**：L3 [qj-17-auto](../evidence/digests/qj-17-auto.txt)；L3 [mh-15-theme](../evidence/digests/mh-15-theme.txt)；L3 [hb-07-settings](../evidence/digests/hb-07-settings.txt)；L3 [tk-01-welcome](../evidence/digests/tk-01-welcome.txt)；CC静态核验：docs/android/design/android-design-direction.md:17；cc_helper_app/lib/tokens/app_tokens.dart:31。

### R2-58 状态不只依赖颜色

- **结论**：已有无需做。
- **CC 现状**：当前状态已有文字及配对色，不仅靠颜色。 代码：cc_helper_app/lib/data_center/data_center_models.dart:89。
- **差距**：与R2-46是同一基础约束，不单独形成项目。
- **建议**：后续页面复用同一语义并提供禁用原因；不得为新色板删除文字。
- **改动范围与工作量**：不排实施工期；先补证据或裁决，不用S包装未知范围。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：不做；前置：无；不进入实施批次。
- **验收要点**：灰度或读屏下状态仍可理解；错误/加载/空数据不可只以颜色区分。
- **证据**：L3 [tk-21-quadrant-real](../evidence/digests/tk-21-quadrant-real.txt)；L3 [qj-17-auto](../evidence/digests/qj-17-auto.txt)；L3 [mh-16-settings](../evidence/digests/mh-16-settings.txt)；L3 [hb-07-settings](../evidence/digests/hb-07-settings.txt)；CC静态核验：cc_helper_app/lib/data_center/data_center_models.dart:89。

## 三、本区域的取舍说明

保持现51项真源。R2-56与59同包做真实可读性验证；R2-45仅补适用规则。现状态、图表、间距不因竞品截图而整体重写。

工作量是工程估计，不是已执行时长。S一天内、M两到四人日；共享项目以路线图合并包为准，不能把每条M逐项相加。P0表示本轮推荐优先级，不代表已获实施授权。

## 四、未覆盖与证据边界

手机补查只验证竞品当前页面可达和可见状态；未保存业务数据、变更设置、付费或完成桌面添加。CC现状为静态核对，没有重新安装/构建/运行CC，也不宣称业务验收通过。原始截图的密度换算和真实设备补查分开记录。

独立复核记录将在 [评审记录](../evidence/continuation/review-proposals.json) 汇总；作者与评审为两席协作，评审参与过CC现状和UI底稿，但未撰写本方案。不能宣称十位全流程独立评审。
