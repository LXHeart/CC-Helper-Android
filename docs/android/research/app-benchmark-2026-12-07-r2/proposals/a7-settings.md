# 优化方案：设置页

研究日期：2026-12-07；仅分析与建议，尚未修改产品代码。现状为当前含既有未提交修改的工作区。

## 一、小结

R2-61先纠正文案，CSV与排障说明随后。分组与行为说明已存在；长说明适配并入跨页字体验证，不重复造设置框架。

本区共7项；有价值的增量与已实现项分别判定，不为凑足数量增加项目。现状详情见 [底稿](../cc-state/a7-settings.md)。

## 二、方案清单

### R2-06 能力状态与下一步

- **结论**：已有无需做。
- **CC 现状**：AI服务页已有配置、状态、最近检查和能力提示；对话有规则降级说明。 代码：cc_helper_app/lib/settings/ai_service_page.dart:103；cc_helper_app/lib/chat/widgets/degradation_banner.dart:7。
- **差距**：没有证据支持重新建设“能力状态中心”。
- **建议**：复用现有状态；维护时只修具体不一致文案，配置完成不能改写为已验证可用；不扩自动采账通道。
- **改动范围与工作量**：不排实施工期；先补证据或裁决，不用S包装未知范围。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：不做；前置：无；不进入实施批次。
- **验收要点**：现能力回归可查看无配置、未检查、检查失败与成功，状态不互相冒充；这里是后续回归要点，不是本轮验收结果。
- **证据**：L3 [qj-17-auto](../evidence/digests/qj-17-auto.txt)；CC静态核验：cc_helper_app/lib/settings/ai_service_page.dart:103；cc_helper_app/lib/chat/widgets/degradation_banner.dart:7。

### R2-19 设置按任务分层

- **结论**：已有无需做。
- **CC 现状**：已有九组设置和独立外观组。 代码：cc_helper_app/lib/settings/settings_page.dart:172。
- **差距**：未证明现有分组查找失败，不应重做竞品三段结构。
- **建议**：保持按任务分组，新增行归入现组；具体长说明布局见R2-59。
- **改动范围与工作量**：不排实施工期；先补证据或裁决，不用S包装未知范围。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：不做；前置：无；不进入实施批次。
- **验收要点**：常见设置能从同一语义分组找到，读屏先读组标题；后续检查不把九组重排当交付收益。
- **证据**：L3 [mh-16-settings](../evidence/digests/mh-16-settings.txt)；CC静态核验：cc_helper_app/lib/settings/settings_page.dart:172。

### R2-29 设置说明行为及生效时机

- **结论**：已有无需做。
- **CC 现状**：通知、免打扰、隐私等行已有行为说明。 代码：cc_helper_app/lib/settings/settings_page.dart:294；cc_helper_app/lib/settings/settings_page.dart:1463。
- **差距**：未定位到具体缺说明行，不成立整页缺说明。
- **建议**：保留短说明和真实生效时机；R2-61处理已确认的能力文案错误，R2-59处理可读性验证。
- **改动范围与工作量**：不排实施工期；先补证据或裁决，不用S包装未知范围。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：不做；前置：无；不进入实施批次。
- **验收要点**：关键开关说明能解释影响、系统限制；不把关闭通知误述为停止业务记录。
- **证据**：L3 [hb-07-settings](../evidence/digests/hb-07-settings.txt)；CC静态核验：cc_helper_app/lib/settings/settings_page.dart:294；cc_helper_app/lib/settings/settings_page.dart:1463。

### R2-31 可恢复备份与分析导出分离

- **结论**：部分已有。
- **CC 现状**：已有JSON导出，没有CSV导出或用户可见恢复入口。 代码：cc_helper_app/lib/settings/settings_page.dart:930；cc_helper_app/lib/storage/backup.dart:10。
- **差距**：分析表格与可恢复备份用途需要分清，当前不能承诺可回导。
- **建议**：先限定记账CSV分析导出，写清范围、日期、方向、金额精度和不可回导；处理逗号/引号/换行及公式前缀，排除密钥/会话。真正恢复另行设计，不随CSV暗带。
- **改动范围与工作量**：M（2～4人日）：复用现有数据与组件，涉及投影/入口/状态及有代表性的设备回归；若原型未通过则停止扩实现。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：P1；前置：R2-61；建议批次2。
- **验收要点**：在手机导出选定月及分类，用表格查看中文、换行备注、0.01金额和等号开头内容；原始数据不变，失败可重试，无恢复承诺。
- **证据**：L3 [hb-08-settings-bottom](../evidence/digests/hb-08-settings-bottom.txt)；CC静态核验：cc_helper_app/lib/settings/settings_page.dart:930；cc_helper_app/lib/storage/backup.dart:10。

### R2-35 通知保留与排障入口

- **结论**：部分已有。
- **CC 现状**：已有通知权限三态、排程与恢复核对，当前报告未证明统一排障入口。 代码：cc_helper_app/lib/settings/settings_page.dart:398；cc_helper_app/lib/notify/todo_alarm_bridge.dart:166。
- **差距**：用户见到未收到提醒时，需要把权限、提醒时间和系统限制串起来理解。
- **建议**：先在现通知组补本地排查说明：系统权限、准时提醒能力、任务提醒时机、免打扰、强停限制；链接现设置，不新增后台常驻或声称保活必达。
- **改动范围与工作量**：M（2～4人日）：复用现有数据与组件，涉及投影/入口/状态及有代表性的设备回归；若原型未通过则停止扩实现。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：P1；前置：无；建议批次2。
- **验收要点**：关闭系统权限时入口说明原因和下一步；免打扰/关闭提醒与读取失败分开；页面不自行授权或更改任务，强停限制文字清楚。
- **证据**：L3 [hb-08-settings-bottom](../evidence/digests/hb-08-settings-bottom.txt)；CC静态核验：cc_helper_app/lib/settings/settings_page.dart:398；cc_helper_app/lib/notify/todo_alarm_bridge.dart:166。

### R2-59 说明行随文本自适应

- **结论**：部分已有。
- **CC 现状**：已有带description的SettingsRow，不缺行组件。 代码：cc_helper_app/lib/settings/settings_widgets.dart:1；cc_helper_app/lib/settings/settings_page.dart:294。
- **差距**：本轮没有CC大字体截断证据，但长说明和开关并排是需要验证的边界。
- **建议**：作为R2-56同包的设置样本检查；使用自适应高度，若发现固定高或省略关键说明再修。没有失败则只留验证证据，不无谓重排所有行。
- **改动范围与工作量**：S（一天内）：文案、资源或单组件规则检查；含必要人工回归，不含新增数据模型。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：P1；前置：R2-56；建议批次2。
- **验收要点**：最长说明、窄屏和大字体下文字完整，开关可点且不挤正文；禁用项保留原因。此项工时并入56，不重复相加。
- **证据**：L3 [hb-07-settings](../evidence/digests/hb-07-settings.txt)；L3 [qj-21-settings-bottom](../evidence/digests/qj-21-settings-bottom.txt)；L3 [mh-16-settings](../evidence/digests/mh-16-settings.txt)；L4 [apk/ticktick/resources.tsv](../evidence/apk/ticktick/resources.tsv)；CC静态核验：cc_helper_app/lib/settings/settings_widgets.dart:1；cc_helper_app/lib/settings/settings_page.dart:294。

### R2-61 入口能力文案与实际功能对齐

- **结论**：确认缺口。
- **CC 现状**：入口页提到备份与导出/恢复，实际无恢复入口；另一行写六类可操作小组件，但仅待办和习惯支持写动作，其余摘要只读。 代码：cc_helper_app/lib/hub/hub_page.dart:363；cc_helper_app/lib/hub/hub_page.dart:370；cc_helper_app/lib/settings/settings_page.dart:930；cc_helper_app/lib/widgets/widget_projection_actions.dart:29。
- **差距**：文案承诺超过当前可用能力，可能让用户误以为可回导或六类均可在桌面写入。
- **建议**：导出入口改用实际支持的“数据导出”，说明可导出内容与排除项，不顺带开发导入；若保留备份用语须说明当前无应用内恢复。小组件行改为“六类桌面小组件”，细述待办完成/撤销、习惯打卡/撤销及其余摘要只读。
- **改动范围与工作量**：S（一天内）：文案、资源或单组件规则检查；含必要人工回归，不含新增数据模型。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：P0；前置：无；建议批次1。
- **验收要点**：从对话打开入口页再进数据组及小组件画廊，前后能力描述一致；不暗示恢复入口或六类均可写，JSON导出仍可到达，待办/习惯动作说明与现有实现相符，其余四类摘要仍能点击跳转。
- **证据**：CC静态核验 [cc-state/a7-settings.md](../cc-state/a7-settings.md)；CC静态核验 [cc-state/a8-widgets.md](../cc-state/a8-widgets.md)；CC静态核验：cc_helper_app/lib/hub/hub_page.dart:363；cc_helper_app/lib/hub/hub_page.dart:370；cc_helper_app/lib/settings/settings_page.dart:930；cc_helper_app/lib/widgets/widget_projection_actions.dart:29。

## 三、本区域的取舍说明

R2-61先纠正文案，CSV与排障说明随后。分组与行为说明已存在；长说明适配并入跨页字体验证，不重复造设置框架。

工作量是工程估计，不是已执行时长。S一天内、M两到四人日；共享项目以路线图合并包为准，不能把每条M逐项相加。P0表示本轮推荐优先级，不代表已获实施授权。

## 四、未覆盖与证据边界

手机补查只验证竞品当前页面可达和可见状态；未保存业务数据、变更设置、付费或完成桌面添加。CC现状为静态核对，没有重新安装/构建/运行CC，也不宣称业务验收通过。原始截图的密度换算和真实设备补查分开记录。

独立复核记录将在 [评审记录](../evidence/continuation/review-proposals.json) 汇总；作者与评审为两席协作，评审参与过CC现状和UI底稿，但未撰写本方案。不能宣称十位全流程独立评审。
