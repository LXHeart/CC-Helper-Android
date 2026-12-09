# 优化方案：数据中心

研究日期：2026-12-07；仅分析与建议，尚未修改产品代码。现状为当前含既有未提交修改的工作区。

## 一、小结

现有六行、状态、计数和空错态可复用。当前没有可证明值得新增的折叠/排序/目录项目；R2-02与39在对应业务域补列表能力。

本区共5项；有价值的增量与已实现项分别判定，不为凑足数量增加项目。现状详情见 [底稿](../cc-state/a9-data-center.md)。

## 二、方案清单

### R2-14 入口分组与折叠

- **结论**：证据不足。
- **CC 现状**：六模块单列入口和真实计数已存在。 代码：cc_helper_app/lib/data_center/data_center_page.dart:65。
- **差距**：没有长目录拥挤证据，不足以证明宫格和折叠有净收益。
- **建议**：保留当前六行；仅当新增模块或实测查找失败再复用R2-47的分组规则。
- **改动范围与工作量**：不排实施工期；先补证据或裁决，不用S包装未知范围。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：不做；前置：无；不进入实施批次。
- **验收要点**：若以后改版，用同样六项任务比较入口查找时间及大字体可读性；不能只凭截图更紧凑判通过。
- **证据**：L3 [mh-05-all-tab](../evidence/digests/mh-05-all-tab.txt)；CC静态核验：cc_helper_app/lib/data_center/data_center_page.dart:65。

### R2-24 工具目录只借入口组织

- **结论**：已有无需做。
- **CC 现状**：已有六域本地入口；CC产品并非通用工具超市。 代码：cc_helper_app/lib/data_center/data_center_models.dart:20。
- **差距**：工具数量不能证明应扩解析、娱乐或插件市场。
- **建议**：只保留目录可查找性启发，由R2-13承接；不复制木函整套工具集合。
- **改动范围与工作量**：不排实施工期；先补证据或裁决，不用S包装未知范围。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：不做；前置：无；不进入实施批次。
- **验收要点**：入口检索的通过条件是找到CC现有功能，不以工具数增加为验收指标。
- **证据**：L3 [mh-05-all-tab](../evidence/digests/mh-05-all-tab.txt)；CC静态核验：cc_helper_app/lib/data_center/data_center_models.dart:20。

### R2-42 入口可配置

- **结论**：证据不足。
- **CC 现状**：六域按固定枚举排序，没有隐藏/排序偏好。 代码：cc_helper_app/lib/data_center/data_center_models.dart:20；cc_helper_app/lib/data_center/data_center_page.dart:93。
- **差距**：滴答更多面板编辑入口未实际完成配置；CC六域是否需要隐藏也无使用证据。
- **建议**：不提前做复杂自定义；先测试固定六行查找。以后采纳须提供恢复默认和有隐藏数据的提示。
- **改动范围与工作量**：不排实施工期；先补证据或裁决，不用S包装未知范围。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：不做；前置：无；不进入实施批次。
- **验收要点**：未来应验证隐藏不清数据、不改Today/提醒投影，恢复默认可找回所有模块。
- **证据**：L3 [tk-11-more-sheet](../evidence/digests/tk-11-more-sheet.txt)；CC静态核验：cc_helper_app/lib/data_center/data_center_models.dart:20；cc_helper_app/lib/data_center/data_center_page.dart:93。

### R2-44 空态说明收录条件

- **结论**：已有无需做。
- **CC 现状**：已经区分真空和筛选空，提供新增/清除筛选及无需网络说明。 代码：cc_helper_app/lib/data_center/module_list_page.dart:906；cc_helper_app/lib/data_center/data_center_widgets.dart:371。
- **差距**：上一轮笼统称空态不统一，没有具体反例。
- **建议**：复用现组件；后续新增日期范围筛选沿用同样语义，不重建整套空态。
- **改动范围与工作量**：不排实施工期；先补证据或裁决，不用S包装未知范围。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：不做；前置：无；不进入实施批次。
- **验收要点**：无数据给新增，过滤无结果给清筛选，读取失败给重试且不能显示0条；本轮未做设备回归。
- **证据**：L3 [tk-10-today](../evidence/digests/tk-10-today.txt)；CC静态核验：cc_helper_app/lib/data_center/module_list_page.dart:906；cc_helper_app/lib/data_center/data_center_widgets.dart:371。

### R2-47 分组收起与数量一致

- **结论**：证据不足。
- **CC 现状**：分组标题与计数已有，没有折叠持久状态。 代码：cc_helper_app/lib/data_center/data_center_page.dart:198；cc_helper_app/lib/data_center/data_center_widgets.dart:345。
- **差距**：仅六组下未证明折叠有收益。
- **建议**：暂不增加隐藏层级；未来长列表真正需要时再定义可见计数、折叠状态和空组。
- **改动范围与工作量**：不排实施工期；先补证据或裁决，不用S包装未知范围。 范围按上方建议限定，涉及已有页面/命令时复用现路径。
- **优先级与依赖**：不做；前置：无；不进入实施批次。
- **验收要点**：以后采用需验证计数随筛选变化，折叠不丢记录，清筛选后恢复可解释状态。
- **证据**：L3 [tk-01-welcome](../evidence/digests/tk-01-welcome.txt)；L3 [qj-02-home](../evidence/digests/qj-02-home.txt)；L3 [mh-05-all-tab](../evidence/digests/mh-05-all-tab.txt)；L3 [hb-08-settings-bottom](../evidence/digests/hb-08-settings-bottom.txt)；CC静态核验：cc_helper_app/lib/data_center/data_center_page.dart:198；cc_helper_app/lib/data_center/data_center_widgets.dart:345。

## 三、本区域的取舍说明

现有六行、状态、计数和空错态可复用。当前没有可证明值得新增的折叠/排序/目录项目；R2-02与39在对应业务域补列表能力。

工作量是工程估计，不是已执行时长。S一天内、M两到四人日；共享项目以路线图合并包为准，不能把每条M逐项相加。P0表示本轮推荐优先级，不代表已获实施授权。

## 四、未覆盖与证据边界

手机补查只验证竞品当前页面可达和可见状态；未保存业务数据、变更设置、付费或完成桌面添加。CC现状为静态核对，没有重新安装/构建/运行CC，也不宣称业务验收通过。原始截图的密度换算和真实设备补查分开记录。

独立复核记录将在 [评审记录](../evidence/continuation/review-proposals.json) 汇总；作者与评审为两席协作，评审参与过CC现状和UI底稿，但未撰写本方案。不能宣称十位全流程独立评审。
