# 第二轮候选池

## 一、使用方法

61 项是研究候选，不是获批开发范围。先看对应现状与方案，再按路线图选批次。来源编号对应八份 App 报告；一项界面证据可支持不同问题，不能据此累加收益。

## 二、去重后的总表

| 编号 | 标题 | 主责区域 | 来源App | 旧编号 | 来源候选 | 证据 | 建议与限制 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| R2-01 | 记账共用表单骨架 | a2-ledger | 钱迹记账 | BJ-01 | qianji#0 | qj-22-panel | 支出、收入、转账共享面板；分类和快捷项替换。CC 可缩短现有本地表单的高频字段路径，新增转账须另定数据模型。 |
| R2-02 | 查询明细与汇总同屏 | a2-ledger | 钱迹记账 | BJ-02 | qianji#1 | qj-10-search | 筛选结果先呈笔数与收支，再列明细。CC 已有查询聚合，应优先检查结果卡与数据中心的相同条件是否使用同一口径。 |
| R2-03 | 卡片就地显隐菜单 | a5-today-hub | 钱迹记账 | BJ-03 | qianji#2 | qj-02-home | 首页预算、近期统计卡可各自打开菜单；减少到设置寻找开关的成本。CC 今天页是否允许隐藏模块需要单独决定。 |
| R2-04 | 分类占比与趋势下钻 | a2-ledger | 钱迹记账 | BJ-04 | qianji#3 | qj-04-report | 月年统计、图形切换、分类报表在一条浏览路径上。CC 已有分类和趋势数据，可研究筛选联动，不能重做既有统计。 |
| R2-05 | 小组件配置与预览同屏 | a8-widgets | 钱迹记账 | BJ-05 | qianji#4 | qj-16-widget | 不透明度、圆角、显示结余、三种颜色与重置保存同屏；可借鉴可见反馈，但任意配色应受对比度约束。 |
| R2-06 | 能力状态与下一步 | a7-settings | 钱迹记账 | BJ-06 | qianji#5 | qj-17-auto | 方式列表同时写机制和未授权、未开启状态。CC AI 服务已经区分配置和检查，应复用真实状态而非另造在线承诺。 |
| R2-07 | 未来事项按日期浏览 | a5-today-hub | 钱迹记账 | BJ-07 | qianji#6 | qj-03-calendar | 月历旁列期限事项，形成日期到记录的入口。CC 可基于现有待办和物品事实形成未来范围预览，不复制数据。 |
| R2-08 | 重复录入的显式处置 | a2-ledger | 钱迹记账 | 新增 | qianji#7 | qj-17-auto | 重复账单检测显示弹窗确认策略；用于提示潜在重复，不能将相同金额或名称直接判成重复并丢弃。 |
| R2-09 | 多币种与显示币种 | a2-ledger | 钱迹记账 | 新增 | qianji#8 | qj-14-settings | 多币种开关和默认货币是独立选项。引入汇率、账户余额会增加 CC 金额口径复杂度，先保留范围外候选。 |
| R2-10 | 多账本分隔与排序 | a2-ledger | 钱迹记账 | 新增 | qianji#9 | qj-07-ledger | 账本列表提供新建和拖拽排序。CC 当前单本地账务模型不应仅因竞品存在就复制账本系统。 |
| R2-11 | 预算与消费评价 | a2-ledger | 钱迹记账 | 新增 | qianji#10 | qj-08-budget | 预算设定与分类预算入口清晰，但 CC 明确不做消费预算或评价，本候选只记录冲突。 |
| R2-12 | 周期记账与分期 | a2-ledger | 钱迹记账 | 新增 | qianji#11 | qj-11-installment | 分期说明明确自动入账、记录可修改、分期任务不可修改。自动财务写入需要独立确认机制，不能作为普通 UI 优化。 |
| R2-13 | 本地功能搜索 | a5-today-hub | 一个木函 | BJ-08 | wooden-letter#0 | mh-01-home | 统一搜索覆盖工具名称，适合不知道入口的场景。CC 可先复用对话导航与场景提示；在 hub 增设搜索要检查 AD-049 两格入口约束。 |
| R2-14 | 入口分组与折叠 | a9-data-center | 一个木函 | BJ-09 | wooden-letter#1 | mh-05-all-tab | 工具按日常、发现、文件组织，标题带收起。CC 只有六域，应在窄屏或未来入口增长时再评估折叠价值。 |
| R2-15 | 自定义启动页 | a5-today-hub | 一个木函 | BJ-10 | wooden-letter#2 | mh-06-fav-tab | 收藏空态提供设为启动页。CC 已规定冷启动对话页，不能直接替换为工具台。 |
| R2-16 | 习惯日常摘要与月历 | a1-habit | 一个木函 | BJ-11 | wooden-letter#3 | mh-04-mine | 日常聚合显示完成数、连续次数、月度完成率和月历。证据不是一周记录带。CC 可先补中性记录摘要，不能把未打卡推成失败评价。 |
| R2-17 | 小组件画廊示例标识 | a8-widgets | 一个木函、钱迹记账、习惯（Loop）、滴答清单 | BJ-12 | wooden-letter#4、qianji-ui#8、wooden-letter-ui#8、habit-ui#8、ticktick-ui#8 | mh-14-widgets；qj-16-widget；apk/habit/providers.txt；tk-26-habit-month | 画廊明确说明示例内容并显示不同尺寸。仅凭截图不能证明与原生 widget 共用真实组件，CC 应保留示例与真实数据区分。 |
| R2-18 | 命名皮肤与品牌装饰 | a10-ui-tokens | 一个木函 | BJ-13 | wooden-letter#5 | mh-15-theme | 主题卡使用中文名与英文装饰字。CC 已确定留白极简和品牌整卡，主题商店无必要。 |
| R2-19 | 设置按任务分层 | a7-settings | 一个木函 | BJ-14 | wooden-letter#6 | mh-16-settings | 基本设置、诗句小部件、其它分区减少平铺。CC 已有分组和独立 AI 详情，按查找成本检查即可。 |
| R2-20 | 上次工具的恢复入口 | a5-today-hub | 一个木函 | BJ-15 | wooden-letter#7 | mh-16-settings | 启动后提示上一次使用的工具，保持当前首页又能快速回到任务。CC 可研究一次性恢复提示，避免自动改变冷启动落点。 |
| R2-21 | 体重近期变化与缺测 | a4-items-notes-weight | 一个木函 | 新增 | wooden-letter#8 | mh-14-widgets | 示例体重卡展示本周与缺测日期，并注明相对本周首次测量。CC 趋势应写比较基准、缺测留空，不给健康结论。 |
| R2-22 | 笔记低干扰编辑 | a4-items-notes-weight | 一个木函 | 新增 | wooden-letter#9 | mh-09-note | 单正文输入和保存入口使记录直接。纸张皮肤属于装饰；CC 应保留本地纯文本和不丢草稿。 |
| R2-23 | 番茄计时与任务模板 | a3-todo | 一个木函 | 新增 | wooden-letter#10 | mh-11-pomodoro | 预设时长的任务卡有开始按钮；完整计时通知链未验证。CC 若扩专注需独立需求，不能当成待办的小修改。 |
| R2-24 | 工具目录只借入口组织 | a9-data-center | 一个木函 | 新增 | wooden-letter#11 | mh-05-all-tab | 尺子、随机数等工具并列，目录覆盖面很广。CC 仅已有纯计算族可复用，不扩联网解析或插件市场。 |
| R2-25 | 习惯总览四维指标 | a1-habit | 习惯（Loop） | BJ-16 | habit#0 | hb-16-detail-scored | 成绩、月、年、总数同屏但成绩并非当日完成率。CC 禁止照搬不透明评分，只考虑已有事实的中性摘要。 |
| R2-26 | 成绩图与历史图分开 | a1-habit | 习惯（Loop） | BJ-17 | habit#1 | hb-16-detail-scored | 评分曲线和历史柱图分开，时间粒度独立。CC 可借分开概念的说明方式；评分模型属于既有排除项。 |
| R2-27 | 多月日历与频率图 | a1-habit | 习惯（Loop） | BJ-18 | habit#2 | hb-12-history | 日历、最佳连续、频率分块。摘要不能证明五个月同时可见，需看截图；CC 现有历史月历应先复用。 |
| R2-28 | 跳过与无数据的状态 | a1-habit | 习惯（Loop） | BJ-19 | habit#3 | hb-07-settings | 设置解释跳过保留连续、问号区分未录入和未完成。CC 的二态当日打卡不能直接加第三态，必须重定统计和迁移规则。 |
| R2-29 | 设置说明行为及生效时机 | a7-settings | 习惯（Loop） | BJ-20 | habit#4 | hb-07-settings | 设置副文案说明如何操作、是否需重启、对统计的影响。CC 可对关键状态补短说明，不给每条机械加长文。 |
| R2-30 | 删除按钮使用明确动词 | a10-ui-tokens | 习惯（Loop） | BJ-21 | habit#5 | hb-18-delete-confirm | 截图确实把删除确认按钮翻译成未完成和完成了，属于歧义反例。CC 保持删除与取消，不能当作可借鉴设计。 |
| R2-31 | 可恢复备份与分析导出分离 | a7-settings | 习惯（Loop） | BJ-22 | habit#6 | hb-08-settings-bottom | 完整备份可重新导入，CSV 明示不可重新导入。CC 应核对现有备份说明，再评估新增只读分析导出。 |
| R2-32 | 可量化习惯类型 | a1-habit | 习惯（Loop） | 新增 | habit#7 | hb-02-add | 创建入口区分完成与否和可量化。CC 每日一次模型与数值目标不同，属于需求扩展而非表单加字段。 |
| R2-33 | 灵活频率规则 | a1-habit | 习惯（Loop） | 新增 | habit#8 | device:habit-boolean-frequency | 本轮真机打开布尔频率弹层，显示每天、每若干天、每周若干次、每月若干次及每若干天若干次。只观察未保存；实际计数和提醒语义仍需验证。CC 现行每日规则需用户改变决定。 |
| R2-34 | 延后一天的分界 | a1-habit | 习惯（Loop） | 新增 | habit#9 | hb-07-settings | 设置可到凌晨三点切换新一天，且提示重启生效。会影响跨日、时区和提醒，CC 不应独立改变某个视图的日期。 |
| R2-35 | 通知保留与排障入口 | a7-settings | 习惯（Loop） | 新增 | habit#10 | hb-08-settings-bottom | 使通知持久、自定义通知、错误报告和修复数据库分区。CC 可补清晰排障路径，不承诺绕过系统限制。 |
| R2-36 | 小组件按单条习惯配置 | a8-widgets | 习惯（Loop） | 新增 | habit#11 | apk/habit/providers.txt | 六种 provider 指向习惯选择活动，按类型分布尔和数值。可借实例绑定实体的方式，删除实体后的空态必须定义。 |
| R2-37 | 教程清单化但隔离业务数据 | a5-today-hub | 滴答清单 | BJ-23 | ticktick#0 | tk-01-welcome | 教程被组织为可操作任务，便于逐项探索。CC 若借鉴应独立保存引导进度，不能生成假的待办污染今天和统计。 |
| R2-38 | 快速输入面板与字段入口 | a6-chat | 滴答清单 | BJ-24 | ticktick#1 | tk-09-after-guide-close | 快速输入面板随键盘出现，保留描述和字段快捷入口。CC 已有胶囊输入，增设第二套面板与 AD-044 需要对齐。 |
| R2-39 | 同一任务的多种视图 | a3-todo | 滴答清单 | BJ-25 | ticktick#2 | tk-21-quadrant-real | 四象限与日历是不同投影。CC 可先评估现有截止日期的范围筛选，四象限依赖优先级口径。 |
| R2-40 | 侧边栏集中视图导航 | a5-today-hub | 滴答清单 | BJ-26 | ticktick#3 | tk-07-drawer | 今天、收集箱和清单在抽屉集中。CC 已采用品牌入口两格 tab，整套侧栏会改变 AD-049。 |
| R2-41 | 纪念日与倒数展示 | a4-items-notes-weight | 滴答清单 | BJ-27 | ticktick#4 | tk-20-calendar-real | 日历有倒数纪念日事项；小组件静态声明包含倒数列表和单项。CC 物品到期不等同纪念日，新增数据域需另定范围。 |
| R2-42 | 入口可配置 | a9-data-center | 滴答清单 | BJ-28 | ticktick#5 | tk-11-more-sheet | 更多面板有编辑入口；仅该截图不能确认可编辑项和保存行为。CC 六模块固定入口不应据此直接改动。 |
| R2-43 | 习惯周月记录切换 | a1-habit | 滴答清单 | BJ-29 | ticktick#6 | tk-25-habit-record | 三个 tab 按观察尺度分工；月页明确示例且会员专享。CC 可以研究只读历史的范围切换，不抄会员样例为真实数据。 |
| R2-44 | 空态说明收录条件 | a9-data-center | 滴答清单 | BJ-30 | ticktick#7 | tk-10-today | 今天页解释哪些任务会出现在这里。CC 可在筛选无结果与完全无数据之间分别给出清除筛选、新建等下一步。 |
| R2-45 | 分段控件匹配切换层级 | a10-ui-tokens | 滴答清单、钱迹记账、一个木函、习惯（Loop） | BJ-31 | ticktick#8、qianji-ui#0、wooden-letter-ui#0、habit-ui#0、ticktick-ui#0 | tk-22-focus；qj-22-panel；mh-01-home；hb-16-detail-scored | 顶部标签切换专注模式，另有习惯周月记录。CC 已有多种选择器，应按层级统一现有组件，不追加无必要样式。 |
| R2-46 | 状态文字与颜色并用 | a10-ui-tokens | 滴答清单、钱迹记账、一个木函、习惯（Loop） | BJ-32 | ticktick#9、qianji-ui#1、wooden-letter-ui#1、habit-ui#1、ticktick-ui#1 | tk-21-quadrant-real；qj-17-auto；mh-15-theme；hb-07-settings | 四象限各有文字标签和色标；CC 状态也应能脱离颜色理解。金额红绿不能从竞品无条件复制。 |
| R2-47 | 分组收起与数量一致 | a9-data-center | 滴答清单、钱迹记账、一个木函、习惯（Loop） | BJ-33 | ticktick#10、qianji-ui#2、wooden-letter-ui#2、habit-ui#2、ticktick-ui#2 | tk-01-welcome；qj-02-home；mh-05-all-tab；hb-08-settings-bottom | 教程分组标题带数量和展开标记。CC 若引入折叠，数量须与过滤结果一致，刷新和空组行为须明确。 |
| R2-48 | 图表标题和数值分层 | a10-ui-tokens | 滴答清单、钱迹记账、一个木函、习惯（Loop） | BJ-34 | ticktick#11、qianji-ui#3、wooden-letter-ui#3、habit-ui#3、ticktick-ui#3 | tk-22-focus；qj-04-report；mh-14-widgets；hb-16-detail-scored | 计时器突出数字并弱化装饰，不能把计时页当统计图规格。图表正文证据主要由钱迹报表与习惯详情补齐。 |
| R2-49 | 小组件按数据形态扩展 | a8-widgets | 钱迹记账 | BJ-35 | qianji#4 | apk/qianji/providers.txt | 同一账务域有柱图、热图、当天与月度汇总。CC 可先做一个有价值的形态原型，provider 数量不等于体验优劣。 |
| R2-50 | 每个小组件实例独立配置 | a8-widgets | 习惯（Loop） | BJ-36 | habit#11 | apk/habit/providers.txt | 绑定条目与展示选项需要按实例保存；有 configure 声明不等于支持重新配置，二者应分别验证。 |
| R2-51 | 小组件图表优先可读性 | a8-widgets | 钱迹记账 | BJ-37 | qianji#3 | qj-04-report | 先交代统计范围和合计，再显示稀疏趋势。读取成功且确无交易的月份应显示确定性零；缺测或读取失败不能冒充零。图形不得靠低对比细线表达关键数据。 |
| R2-52 | 系统选择器说明与预览 | a8-widgets | 滴答清单 | BJ-38 | ticktick#4 | apk/ticktick/providers.txt | description、previewImage 与实际 widget 是不同契约；CC 已有名称和预览，但缺系统选择器 description，应补一句话说明数据和交互。 |
| R2-53 | 诗句小组件范围评估 | a8-widgets | 一个木函 | BJ-39 | wooden-letter#6 | mh-16-settings | 诗句条可配置字体和背景，但数据来源和刷新成本不明。CC 不为情绪装饰引入新联网依赖。 |
| R2-54 | 桌面完成与打卡 | a8-widgets | 习惯（Loop） | BJ-40 | habit#11 | apk/habit/providers.txt | CC 已有待办完成和习惯打卡；本轮不再当作缺口，关注操作失败、实体删除和撤销窗口的真实反馈。 |
| R2-55 | 声明刷新与事件刷新分离 | a8-widgets | 一个木函 | BJ-41 | wooden-letter#4 | apk/wooden-letter/providers.txt | 900000 毫秒是声明值，不能据此承诺十五分钟系统刷新。CC 的事件重算与定时兜底应分别解释。 |
| R2-56 | 字号层级而非抄字体数值 | a10-ui-tokens | 习惯（Loop）、钱迹记账、一个木函、滴答清单 | 新增 | qianji-ui#4、wooden-letter-ui#4、habit-ui#4、ticktick-ui#4 | hb-07-settings；qj-17-auto；mh-15-theme；tk-01-welcome | 控件边框高度不是字号；依据墨迹和容器只能估计。CC 现有字阶和大字体适配比复制竞品字号可靠。 |
| R2-57 | 卡片边距和列表密度 | a10-ui-tokens | 钱迹记账、一个木函、习惯（Loop）、滴答清单 | 新增 | qianji-ui#5、wooden-letter-ui#5、habit-ui#5、ticktick-ui#5 | qj-17-auto；mh-15-theme；hb-07-settings；tk-01-welcome | 钱迹卡片外边距约12dp，滴答欢迎卡约16dp；CC 可比较信息密度，但保留当前22圆角与既有间距系统。 |
| R2-58 | 状态不只依赖颜色 | a10-ui-tokens | 滴答清单、钱迹记账、一个木函、习惯（Loop） | 新增 | qianji-ui#6、wooden-letter-ui#6、habit-ui#6、ticktick-ui#6 | tk-21-quadrant-real；qj-17-auto；mh-16-settings；hb-07-settings | 关键状态同时用文字、图标或形状，避免借鉴配色时丢失无障碍语义。现有状态胶囊应优先复用。 |
| R2-59 | 说明行随文本自适应 | a7-settings | 习惯（Loop）、钱迹记账、一个木函、滴答清单 | 新增 | qianji-ui#7、wooden-letter-ui#7、habit-ui#7、ticktick-ui#7 | hb-07-settings；qj-21-settings-bottom；mh-16-settings；apk/ticktick/resources.tsv | 同页设置行高随副文案从约72增至91dp，说明长文本需要自适应而非统一固定高度。 |
| R2-60 | 透明背景配置的可读性 | a8-widgets | 钱迹记账、一个木函、习惯（Loop）、滴答清单 | 新增 | qianji-ui#9、wooden-letter-ui#9、habit-ui#9、ticktick-ui#9 | qj-16-widget；mh-16-settings；hb-07-settings；apk/ticktick/resources.tsv | 不透明度、文字颜色、背景会共同改变对比度。若开放配置，应测试浅深壁纸并提供可恢复默认值，不能只测白底预览。 |
| R2-61 | 入口能力文案与实际功能对齐 | a7-settings | CC现状 | 新增 | cc-state:a7-settings | cc-state/a7-settings.md；cc-state/a8-widgets.md | 入口页恢复字样超过仅有导出的能力；六类可操作小组件泛称也超过仅待办/习惯可写、其余摘要只读的范围。统一修正能力文案；真正导入恢复另立方案。 |

## 三、合并与未采用规则

四份功能报告各12项，四份UI报告各10项，共88个来源编号，均映射到上表。另增加一项当前 CC 代码发现的导出能力文案问题 R2-61。七个小组件专项问题从已有来源进一步拆出，分别涉及形态、实例配置、图表、选择器、诗句、动作和刷新；方案与批次合并估算，不能相加当独立项目。

BJ-01 至 BJ-41 均承接；旧号统一以 borrowable.md 为准，widgets.md 同号歧义见 corrections.md。已经实现、冲突和证据不足的候选仍留在池内，以便追踪淘汰理由。
