# 2026-12-07 真机补查记录

用户追加授权：“我的手机连接着电脑，这4个APP也在手机上，你可以同时在我手机上操作调研”。由主代理独占设备操作；第二代理只读截图和文档，总并发仍为2。

## 设备与测量

Xiaomi 10 Ultra，Android 15，设备b395b4ae；1080×2340，wm density实读440dpi，font_scale为1.0。当前px/dp=2.75；旧图仍保留旧采集密度未独立核验的边界。4款安装版本与本轮APK盘点版本一致，见 [device-info.json](device-info.json)。

## 已到达页面

### 钱迹记账

| 起点与操作 | 观察 | 结果与边界 | 证据 |
| --- | --- | --- | --- |
| 首页 → 菜单 → 设置·关于，2点击＋1次上滑 | 设置中段 | 看见账单导入／导出／清除、实验室、卡片备份、密码保护、语言；秒开模式说明启动直接进入记账。没有执行写操作。 | [qianji-settings-middle.png](qianji-settings-middle.png) / [结构](qianji-settings-middle.json) |
| 设置中段再上滑1次 | 设置下段 | 金额千分位、按键震动、首页预算／本周汇总、展开二级分类、资产名称、分类环比、金额颜色，保持原值。 | [qianji-settings-lower.png](qianji-settings-lower.png) / [结构](qianji-settings-lower.json) |

### 一个木函

| 起点与操作 | 观察 | 结果与边界 | 证据 |
| --- | --- | --- | --- |
| 我的 → 设置，1点击＋1次上滑 | 设置底部 | 关闭广告开关、清除缓存、关于；诗句背景关闭时背景色为禁用。并未改变设置或验证付费条件。 | [wood-settings-bottom.png](wood-settings-bottom.png) / [结构](wood-settings-bottom.json) |
| 我的 → 浏览全部小组件，1点击 | 示例画廊 | 顶部明确示例内容；时钟、体重、纪念日和消费构成是展示内容，不能冒充账户真实数据。点击公告中心及纪念日预览设置未见新页。 | [wood-widget-gallery.png](wood-widget-gallery.png) / [结构](wood-widget-gallery.json) |

### 习惯（Loop）

| 起点与操作 | 观察 | 结果与边界 | 证据 |
| --- | --- | --- | --- |
| 习惯空列表 → 添加 → 可量化，2点击 | 数值表单 | 单位、目标、目标类型至少、提醒、备注；表单空白且未保存。 | [habit-quantified-form.png](habit-quantified-form.png) / [结构](habit-quantified-form.json) |
| 数值表单 → 频率，1点击 | 数值频率 | 每天、每周、每月；返回取消，未验证累计口径。 | [habit-quantified-frequency.png](habit-quantified-frequency.png) / [结构](habit-quantified-frequency.json) |
| 习惯空列表 → 添加 → 完成与否 → 频率，3点击 | 布尔频率 | 每天、每若干天、每周若干次、每月若干次、每若干天若干次。只读默认值；返回后列表仍为空。 | [habit-boolean-frequency.png](habit-boolean-frequency.png) / [结构](habit-boolean-frequency.json) |
| 空列表 → 更多 → 设置，2点击＋4次上滑 | 设置底部 | 完整备份明确可回导，CSV明确不能回导；导入支持的第三方与故障排除入口均可见，未执行。 | [habit-settings-bottom.png](habit-settings-bottom.png) / [结构](habit-settings-bottom.json) |

### 滴答清单

| 起点与操作 | 观察 | 结果与边界 | 证据 |
| --- | --- | --- | --- |
| 习惯页进入打卡设置，入口点击数未独立留档 | 打卡设置 | 铃声、按完成状态分类、分组、在今天／最近7天显示；保持原值。 | [tick-habit-settings.png](tick-habit-settings.png) / [结构](tick-habit-settings.json) |
| 进入设置，入口点击数未独立留档 | 设置首页 | 功能模块、外观、日期时间、声音通知、小部件、AI、更多设置、关联导入、新手指南。账户区已脱敏。 | [tick-settings.png](tick-settings.png) / [结构](tick-settings.json) |
| 设置 → 桌面小部件，1点击 | 画廊 | 专注、今日习惯、习惯热力图、任务统计、AI、添加任务；本页展示不证明全部可免费添加。 | [tick-widget-settings.png](tick-widget-settings.png) / [结构](tick-widget-settings.json) |
| 小部件画廊 → 添加任务，1点击 | 添加任务详情 | 显示预览、用途和如何添加链接；没有请求或确认桌面添加。 | [tick-widget-add-guide.png](tick-widget-add-guide.png) / [结构](tick-widget-add-guide.json) |
| 设置 → 声音、提醒与通知，1点击 | 提醒设置 | 系统通知未开启提示、声音振动、微信及日历、完成音、触感、排障入口；不改变权限。 | [tick-notifications.png](tick-notifications.png) / [结构](tick-notifications.json) |
| 设置 → 日期与时间，1点击 | 日期时间 | 时间格式、一周开始日、农历、周数、调休、时区；确认到页后重拍，未更改。 | [tick-date-time.png](tick-date-time.png) / [结构](tick-date-time.json) |

## 操作与恢复边界

共保存14张截图与14份结构结果，主代理已逐张通过拼图目视复核，文件名和页面内容一致。结构JSON保留MCP返回包装，内层text是JSON或紧凑元素列表；不是DOM源码或应用实现。

- 未输入或保存账单、任务、习惯、笔记或体重，未改变设置开关、权限、账户、会员和桌面布局。
- Loop两类空白表单均用返回退出，频率弹层未保存；返回列表仍显示没有习惯。
- 木函公告中心和纪念日预览“设置”点击后未见跳转，只记为本次未到达，不能推断所有入口失效。
- 钱迹启动显示空金额记账面板，返回主列表后再进设置；没有触发保存。
- 滴答日期页首次取证尚在过渡，确认标题与元素后重拍覆盖；最终PNG与JSON均为日期时间页。
- 最后前台核实为系统桌面 com.miui.home；没有进行App数据快照/数据库逐字对比，不将未发写指令扩大为后台绝无自然缓存变化。

## 脱敏与证据保留

tick-settings.png账户区以纯色覆盖，结构内掩码手机号替换为“已隐去账户”，坐标见 [redaction.json](redaction.json)。设置条目未改。2026-12-09 入库前另对本目录 14 张截图统一遮盖状态栏，坐标见 redaction.json 的 status_bar。旧轮截图同日完成脱敏，范围见第一轮 evidence/redaction-2026-12-09.json；本轮报告不复制账户和财务细节。

## 未覆盖

没有执行新增保存、导入导出、删除、同步、通知送达、自动记账、专注结束、付费或桌面实例添加/重配/刷新。所有完整业务链路仍未验收；页面可达只能支持所见入口与文案。没有切换竞品深色主题、系统字体或TalkBack。
