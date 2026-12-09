# 优化方案：桌面小组件

研究日期：2026-12-07；仅分析与建议，尚未修改产品代码。现状为当前含既有未提交修改的工作区。

## 一、小结

先做R2-52发现性；R2-50/36同一实例配置包，R2-51/49同一图表原型包。已有桌面动作与事件刷新不重复估工；自由外观配置先不做。

本区共11项；有价值的增量与已实现项分别判定，不为凑足数量增加项目。现状详情见 [底稿](../cc-state/a8-widgets.md)。

## 二、方案清单

### R2-05 小组件配置与预览同屏

- **结论**：证据不足。
- **CC 现状**：CC没有每实例配置器，画廊是示意而非配置表单。 代码：cc_helper_app/android/app/src/main/res/xml/widget_todo.xml:5；cc_helper_app/lib/settings/widget_gallery_page.dart:38。
- **差距**：钱迹截图证明预览与控件同屏，未保存或拖动，不能证明实时联动与撤销语义。
- **建议**：保留设计参考；先完成R2-50的实体配置试点再判断是否需要外观预览。当前不引入任意颜色/圆角编辑器。
- **改动范围与工作量**：不排实施工期；先补证据或裁决，不用S包装未知范围。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：不做；前置：R2-50；不进入实施批次。
- **验收要点**：若后续启用，改选项仅改预览，取消不持久化，保存只影响目标实例，重置和删除实例均可验证；本轮未执行这些操作。
- **证据**：L3 [qj-16-widget](../evidence/digests/qj-16-widget.txt)；CC静态核验：cc_helper_app/android/app/src/main/res/xml/widget_todo.xml:5；cc_helper_app/lib/settings/widget_gallery_page.dart:38。

### R2-17 小组件画廊示例标识

- **结论**：已有无需做。
- **CC 现状**：已有统一画廊、尺寸及示例说明，且明确Flutter重绘并非桌面实例。 代码：cc_helper_app/lib/settings/widget_gallery_page.dart:139；cc_helper_app/lib/settings/widget_gallery_page.dart:300。
- **差距**：上一轮把缺口说成没有画廊不成立。
- **建议**：维护示例披露和真实添加状态区分；后续新增组件复用同一画廊，不另造“真实预览”承诺。
- **改动范围与工作量**：不排实施工期；先补证据或裁决，不用S包装未知范围。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：不做；前置：无；不进入实施批次。
- **验收要点**：系统选择器预览/应用画廊与实际桌面内容分开核对，添加请求取消不能显示已添加。
- **证据**：L3 [mh-14-widgets](../evidence/digests/mh-14-widgets.txt)；L3 [qj-16-widget](../evidence/digests/qj-16-widget.txt)；L4 [apk/habit/providers.txt](../evidence/apk/habit/providers.txt)；L3 [tk-26-habit-month](../evidence/digests/tk-26-habit-month.txt)；CC静态核验：cc_helper_app/lib/settings/widget_gallery_page.dart:139；cc_helper_app/lib/settings/widget_gallery_page.dart:300。

### R2-36 小组件按单条习惯配置

- **结论**：确认缺口。
- **CC 现状**：已有习惯列表及当天动作，没有按实例选择单条习惯。 代码：cc_helper_app/android/app/src/main/res/xml/widget_habits.xml:5；cc_helper_app/lib/widgets/widget_projection_actions.dart:35。
- **差距**：想专注某习惯的桌面入口无法绑定指定实体。
- **建议**：作为R2-50首个数据配置场景：用稳定id选择习惯；未选择/实体已删展示可重配空态，动作继续走统一命令层。与50同一包，不再累计独立工期。
- **改动范围与工作量**：L（一周以上）：跨数据模型与平台生命周期；需另拆计划。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：P1；前置：R2-50；建议批次4。
- **验收要点**：放两个实例分别选不同习惯，打卡只影响目标；改名跟随id，删除后不操作其它同名习惯；撤销仍仅当天。
- **证据**：L4 [apk/habit/providers.txt](../evidence/apk/habit/providers.txt)；CC静态核验：cc_helper_app/android/app/src/main/res/xml/widget_habits.xml:5；cc_helper_app/lib/widgets/widget_projection_actions.dart:35。

### R2-49 小组件按数据形态扩展

- **结论**：部分已有。
- **CC 现状**：六类已有列表与大数值，暂无图表和跨域今天桌面投影。 代码：cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/CcWidgetProviders.kt:41。
- **差距**：存在更适合快速回顾的形态，但数量不是价值指标。
- **建议**：与R2-51合并只试一个记账趋势小组件原型，先看小屏能否回答“近期变化”；不一次补齐竞品provider数量。
- **改动范围与工作量**：M（2～4人日）：复用现有数据与组件，涉及投影/入口/状态及有代表性的设备回归；若原型未通过则停止扩实现。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：P2；前置：R2-51；建议批次5。
- **验收要点**：缩小/放大后范围和主数值始终可读，点按到同域详情；无数据和读取失败明确不同，不因内容相似重复添加变体。
- **证据**：L4 [apk/qianji/providers.txt](../evidence/apk/qianji/providers.txt)；CC静态核验：cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/CcWidgetProviders.kt:41。

### R2-50 每个小组件实例独立配置

- **结论**：确认缺口。
- **CC 现状**：没有configure Activity或appWidgetId配置存储，已有投影计算和动作层。 代码：cc_helper_app/android/app/src/main/res/xml/widget_habits.xml:5；cc_helper_app/lib/widgets/widget_projection_compute.dart:177。
- **差距**：实例无法选择具体实体；跨实例独立性需要完整生命周期。
- **建议**：与R2-36合成单习惯选择试点：配置按appWidgetId保存，取消不落默认错误绑定；支持删除清理和重配。先仅数据选择，外观自由配置另论。
- **改动范围与工作量**：L（一周以上）：跨数据模型与平台生命周期；需另拆计划。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：P1；前置：无；建议批次4。
- **验收要点**：两个实例独立绑定，重配只改一个；取消添加不留配置；删除实体/删除实例/重启后都保持正确状态，备份不误恢复失效的宿主id。
- **证据**：L4 [apk/habit/providers.txt](../evidence/apk/habit/providers.txt)；CC静态核验：cc_helper_app/android/app/src/main/res/xml/widget_habits.xml:5；cc_helper_app/lib/widgets/widget_projection_compute.dart:177。

### R2-51 小组件图表优先可读性

- **结论**：确认缺口。
- **CC 现状**：桌面记账目前为本月大数值；应用内趋势图已有。 代码：cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/CcWidgetProviders.kt:453；cc_helper_app/lib/chat/widgets/trend_line_chart.dart:74。
- **差距**：桌面缺紧凑趋势，不应复制Flutter图当成原生可直接复用。
- **建议**：与R2-49同包做原生趋势原型，复用确定性数据口径，标题先写月范围与合计；关键值有文字等价。先核对原生可绘制方案与大小，再决定交付。
- **改动范围与工作量**：M（2～4人日）：复用现有数据与组件，涉及投影/入口/状态及有代表性的设备回归；若原型未通过则停止扩实现。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：P2；前置：R2-02、R2-04；建议批次5。
- **验收要点**：全零、单月有值、极大金额和深浅壁纸下仍可读；各点能对回应用明细；小组件不泄露笔记/密钥，刷新失败保持可见说明。
- **证据**：L3 [qj-04-report](../evidence/digests/qj-04-report.txt)；CC静态核验：cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/CcWidgetProviders.kt:453；cc_helper_app/lib/chat/widgets/trend_line_chart.dart:74。

### R2-52 系统选择器说明与预览

- **结论**：确认缺口。
- **CC 现状**：六项有名称和previewLayout，没有description。 代码：cc_helper_app/android/app/src/main/res/xml/widget_todo.xml:5；cc_helper_app/android/app/src/main/res/values/widget_strings.xml:7。
- **差距**：用户在系统选择器难以区分数据范围和可执行动作。
- **建议**：为六项各补一句本地化用途说明并复核预览：说明范围、是否可完成/打卡或只读。不新增provider或改变刷新。
- **改动范围与工作量**：S（一天内）：文案、资源或单组件规则检查；含必要人工回归，不含新增数据模型。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：P0；前置：无；建议批次1。
- **验收要点**：在支持description的系统选择器看六项文案完整且与实际内容一致；窄屏/大字体不截关键动作。宿主不显示description时应用画廊仍有用途说明。
- **证据**：L4 [apk/ticktick/providers.txt](../evidence/apk/ticktick/providers.txt)；CC静态核验：cc_helper_app/android/app/src/main/res/xml/widget_todo.xml:5；cc_helper_app/android/app/src/main/res/values/widget_strings.xml:7。

### R2-53 诗句小组件范围评估

- **结论**：证据不足。
- **CC 现状**：没有诗句数据源和窄条provider。 代码：cc_helper_app/lib/settings/widget_gallery_page.dart:82；cc_helper_app/lib/widgets/widget_projection_compute.dart:177。
- **差距**：仅装饰价值未证明，内容来源、许可、更新与配置都不能按近零成本估计。
- **建议**：不引入诗句服务；若只要紧凑信息，优先评估已有业务计数的窄条原型并另定需求。
- **改动范围与工作量**：不排实施工期；先补证据或裁决，不用S包装未知范围。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：不做；前置：无；不进入实施批次。
- **验收要点**：未来有明确需求再验内容来源、离线与小尺寸；本轮不以木函10dp最小高度推断实际可用高度。
- **证据**：L3 [mh-16-settings](../evidence/digests/mh-16-settings.txt)；CC静态核验：cc_helper_app/lib/settings/widget_gallery_page.dart:82；cc_helper_app/lib/widgets/widget_projection_compute.dart:177。

### R2-54 桌面完成与打卡

- **结论**：已有无需做。
- **CC 现状**：待办完成/15秒撤销、习惯打卡/当天撤销已接通。 代码：cc_helper_app/lib/widgets/widget_projection_actions.dart:29；docs/android/history/decisions.md:52。
- **差距**：“桌面全只读”是过时注释，不是能力缺口。
- **建议**：不重写动作；在以后小组件改动时补正旧XML注释，并复用幂等/失败回写机制。
- **改动范围与工作量**：不排实施工期；先补证据或裁决，不用S包装未知范围。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：不做；前置：无；不进入实施批次。
- **验收要点**：回归时双击不双写，陈旧目标不误操作，待办撤销窗口过期明确失败，习惯隔日不得撤旧日。
- **证据**：L4 [apk/habit/providers.txt](../evidence/apk/habit/providers.txt)；CC静态核验：cc_helper_app/lib/widgets/widget_projection_actions.dart:29；docs/android/history/decisions.md:52。

### R2-55 声明刷新与事件刷新分离

- **结论**：已有无需做。
- **CC 现状**：已有写后/前台/日期时区/开机重算及30分钟声明周期。 代码：cc_helper_app/lib/widgets/widget_projection_engine.dart:238；cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/WidgetProjectionReceiver.kt:22。
- **差距**：周期回调不等于重新计算或准时新鲜，竞品900000声明也不保证15分钟。
- **建议**：保留事件与周期区分，维护时同步过时注释。现链路无新故障证据，不据数量比较再造刷新系统。
- **改动范围与工作量**：不排实施工期；先补证据或裁决，不用S包装未知范围。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：不做；前置：无；不进入实施批次。
- **验收要点**：后续设备回归验证改数据后投影、跨日、时区、重启及失败陈旧提示；系统延迟不假称准点。
- **证据**：L4 [apk/wooden-letter/providers.txt](../evidence/apk/wooden-letter/providers.txt)；CC静态核验：cc_helper_app/lib/widgets/widget_projection_engine.dart:238；cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/WidgetProjectionReceiver.kt:22。

### R2-60 透明背景配置的可读性

- **结论**：证据不足。
- **CC 现状**：CC现无任意透明度和颜色配置器。 代码：cc_helper_app/android/app/src/main/res/xml/widget_todo.xml:5；docs/android/design/android-design-direction.md:17。
- **差距**：未证明用户需要开放任意组合；无法仅凭白底预览承诺所有壁纸可读。
- **建议**：先保留受控主题；若后续加入外观配置，以不透明可读预设为默认并提供恢复，不强推自由色盘。
- **改动范围与工作量**：不排实施工期；先补证据或裁决，不用S包装未知范围。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：不做；前置：R2-50；不进入实施批次。
- **验收要点**：以后需在浅/深/高纹理壁纸测试最低对比和错误状态；取消不能改变原实例，透明下读不清时可恢复默认。
- **证据**：L3 [qj-16-widget](../evidence/digests/qj-16-widget.txt)；L3 [mh-16-settings](../evidence/digests/mh-16-settings.txt)；L3 [hb-07-settings](../evidence/digests/hb-07-settings.txt)；L4 [apk/ticktick/resources.tsv](../evidence/apk/ticktick/resources.tsv)；CC静态核验：cc_helper_app/android/app/src/main/res/xml/widget_todo.xml:5；docs/android/design/android-design-direction.md:17。

## 三、本区域的取舍说明

先做R2-52发现性；R2-50/36同一实例配置包，R2-51/49同一图表原型包。已有桌面动作与事件刷新不重复估工；自由外观配置先不做。

工作量是工程估计，不是已执行时长。S一天内、M两到四人日；共享项目以路线图合并包为准，不能把每条M逐项相加。P0表示本轮推荐优先级，不代表已获实施授权。

## 四、未覆盖与证据边界

手机补查只验证竞品当前页面可达和可见状态；未保存业务数据、变更设置、付费或完成桌面添加。CC现状为静态核对，没有重新安装/构建/运行CC，也不宣称业务验收通过。原始截图的密度换算和真实设备补查分开记录。

独立复核记录将在 [评审记录](../evidence/continuation/review-proposals.json) 汇总；作者与评审为两席协作，评审参与过CC现状和UI底稿，但未撰写本方案。不能宣称十位全流程独立评审。
