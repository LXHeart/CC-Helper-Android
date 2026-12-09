#!/usr/bin/env python3
"""Render research tables from curated observations. Reads APK data; run with -I.

Only writes the round-two report directory. No device or application execution.
"""
import json
import pathlib
import re

R2 = pathlib.Path(__file__).resolve().parents[1]
REPO = R2.parents[3]
R1 = R2.parent / 'app-benchmark-2026-12-07'
APP_NAMES = {'qianji': '钱迹记账', 'wooden-letter': '一个木函', 'habit': '习惯（Loop）', 'ticktick': '滴答清单'}
AREAS = ['a1-habit', 'a2-ledger', 'a3-todo', 'a4-items-notes-weight', 'a5-today-hub', 'a6-chat', 'a7-settings', 'a8-widgets', 'a9-data-center', 'a10-ui-tokens']

def write(path, text):
    p = R2 / path
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text.rstrip() + '\n')

def table(head, rows):
    clean = lambda v: str(v).replace('|', '／').replace('\n', '；')
    return '\n'.join(['| ' + ' | '.join(head) + ' |', '| ' + ' | '.join(['---']*len(head)) + ' |'] + ['| ' + ' | '.join(clean(c) for c in row) + ' |' for row in rows])

# title ; responsible area index ; old BJ ; evidence page ; substantive analysis
FUNCTIONS = {
'qianji': [
('记账共用表单骨架',2,'01','qj-22-panel','支出、收入、转账共享面板；分类和快捷项替换。CC 可缩短现有本地表单的高频字段路径，新增转账须另定数据模型。'),
('查询明细与汇总同屏',2,'02','qj-10-search','筛选结果先呈笔数与收支，再列明细。CC 已有查询聚合，应优先检查结果卡与数据中心的相同条件是否使用同一口径。'),
('卡片就地显隐菜单',5,'03','qj-02-home','首页预算、近期统计卡可各自打开菜单；减少到设置寻找开关的成本。CC 今天页是否允许隐藏模块需要单独决定。'),
('分类占比与趋势下钻',2,'04','qj-04-report','月年统计、图形切换、分类报表在一条浏览路径上。CC 已有分类和趋势数据，可研究筛选联动，不能重做既有统计。'),
('小组件配置与预览同屏',8,'05','qj-16-widget','不透明度、圆角、显示结余、三种颜色与重置保存同屏；可借鉴可见反馈，但任意配色应受对比度约束。'),
('能力状态与下一步',7,'06','qj-17-auto','方式列表同时写机制和未授权、未开启状态。CC AI 服务已经区分配置和检查，应复用真实状态而非另造在线承诺。'),
('未来事项按日期浏览',5,'07','qj-03-calendar','月历旁列期限事项，形成日期到记录的入口。CC 可基于现有待办和物品事实形成未来范围预览，不复制数据。'),
('重复录入的显式处置',2,'','qj-17-auto','重复账单检测显示弹窗确认策略；用于提示潜在重复，不能将相同金额或名称直接判成重复并丢弃。'),
('多币种与显示币种',2,'','qj-14-settings','多币种开关和默认货币是独立选项。引入汇率、账户余额会增加 CC 金额口径复杂度，先保留范围外候选。'),
('多账本分隔与排序',2,'','qj-07-ledger','账本列表提供新建和拖拽排序。CC 当前单本地账务模型不应仅因竞品存在就复制账本系统。'),
('预算与消费评价',2,'','qj-08-budget','预算设定与分类预算入口清晰，但 CC 明确不做消费预算或评价，本候选只记录冲突。'),
('周期记账与分期',2,'','qj-11-installment','分期说明明确自动入账、记录可修改、分期任务不可修改。自动财务写入需要独立确认机制，不能作为普通 UI 优化。'),
],
'wooden-letter': [
('本地功能搜索',5,'08','mh-01-home','统一搜索覆盖工具名称，适合不知道入口的场景。CC 可先复用对话导航与场景提示；在 hub 增设搜索要检查 AD-049 两格入口约束。'),
('入口分组与折叠',9,'09','mh-05-all-tab','工具按日常、发现、文件组织，标题带收起。CC 只有六域，应在窄屏或未来入口增长时再评估折叠价值。'),
('自定义启动页',5,'10','mh-06-fav-tab','收藏空态提供设为启动页。CC 已规定冷启动对话页，不能直接替换为工具台。'),
('习惯日常摘要与月历',1,'11','mh-04-mine','日常聚合显示完成数、连续次数、月度完成率和月历。证据不是一周记录带。CC 可先补中性记录摘要，不能把未打卡推成失败评价。'),
('小组件画廊示例标识',8,'12','mh-14-widgets','画廊明确说明示例内容并显示不同尺寸。仅凭截图不能证明与原生 widget 共用真实组件，CC 应保留示例与真实数据区分。'),
('命名皮肤与品牌装饰',10,'13','mh-15-theme','主题卡使用中文名与英文装饰字。CC 已确定留白极简和品牌整卡，主题商店无必要。'),
('设置按任务分层',7,'14','mh-16-settings','基本设置、诗句小部件、其它分区减少平铺。CC 已有分组和独立 AI 详情，按查找成本检查即可。'),
('上次工具的恢复入口',5,'15','mh-16-settings','启动后提示上一次使用的工具，保持当前首页又能快速回到任务。CC 可研究一次性恢复提示，避免自动改变冷启动落点。'),
('体重近期变化与缺测',4,'','mh-14-widgets','示例体重卡展示本周与缺测日期，并注明相对本周首次测量。CC 趋势应写比较基准、缺测留空，不给健康结论。'),
('笔记低干扰编辑',4,'','mh-09-note','单正文输入和保存入口使记录直接。纸张皮肤属于装饰；CC 应保留本地纯文本和不丢草稿。'),
('番茄计时与任务模板',3,'','mh-11-pomodoro','预设时长的任务卡有开始按钮；完整计时通知链未验证。CC 若扩专注需独立需求，不能当成待办的小修改。'),
('工具目录只借入口组织',9,'','mh-05-all-tab','尺子、随机数等工具并列，目录覆盖面很广。CC 仅已有纯计算族可复用，不扩联网解析或插件市场。'),
],
'habit': [
('习惯总览四维指标',1,'16','hb-16-detail-scored','成绩、月、年、总数同屏但成绩并非当日完成率。CC 禁止照搬不透明评分，只考虑已有事实的中性摘要。'),
('成绩图与历史图分开',1,'17','hb-16-detail-scored','评分曲线和历史柱图分开，时间粒度独立。CC 可借分开概念的说明方式；评分模型属于既有排除项。'),
('多月日历与频率图',1,'18','hb-12-history','日历、最佳连续、频率分块。摘要不能证明五个月同时可见，需看截图；CC 现有历史月历应先复用。'),
('跳过与无数据的状态',1,'19','hb-07-settings','设置解释跳过保留连续、问号区分未录入和未完成。CC 的二态当日打卡不能直接加第三态，必须重定统计和迁移规则。'),
('设置说明行为及生效时机',7,'20','hb-07-settings','设置副文案说明如何操作、是否需重启、对统计的影响。CC 可对关键状态补短说明，不给每条机械加长文。'),
('删除按钮使用明确动词',10,'21','hb-18-delete-confirm','截图确实把删除确认按钮翻译成未完成和完成了，属于歧义反例。CC 保持删除与取消，不能当作可借鉴设计。'),
('可恢复备份与分析导出分离',7,'22','hb-08-settings-bottom','完整备份可重新导入，CSV 明示不可重新导入。CC 应核对现有备份说明，再评估新增只读分析导出。'),
('可量化习惯类型',1,'','hb-02-add','创建入口区分完成与否和可量化。CC 每日一次模型与数值目标不同，属于需求扩展而非表单加字段。'),
('灵活频率规则',1,'','device:habit-boolean-frequency','本轮真机打开布尔频率弹层，显示每天、每若干天、每周若干次、每月若干次及每若干天若干次。只观察未保存；实际计数和提醒语义仍需验证。CC 现行每日规则需用户改变决定。'),
('延后一天的分界',1,'','hb-07-settings','设置可到凌晨三点切换新一天，且提示重启生效。会影响跨日、时区和提醒，CC 不应独立改变某个视图的日期。'),
('通知保留与排障入口',7,'','hb-08-settings-bottom','使通知持久、自定义通知、错误报告和修复数据库分区。CC 可补清晰排障路径，不承诺绕过系统限制。'),
('小组件按单条习惯配置',8,'','apk/habit/providers.txt','六种 provider 指向习惯选择活动，按类型分布尔和数值。可借实例绑定实体的方式，删除实体后的空态必须定义。'),
],
'ticktick': [
('教程清单化但隔离业务数据',5,'23','tk-01-welcome','教程被组织为可操作任务，便于逐项探索。CC 若借鉴应独立保存引导进度，不能生成假的待办污染今天和统计。'),
('快速输入面板与字段入口',6,'24','tk-09-after-guide-close','快速输入面板随键盘出现，保留描述和字段快捷入口。CC 已有胶囊输入，增设第二套面板与 AD-044 需要对齐。'),
('同一任务的多种视图',3,'25','tk-21-quadrant-real','四象限与日历是不同投影。CC 可先评估现有截止日期的范围筛选，四象限依赖优先级口径。'),
('侧边栏集中视图导航',5,'26','tk-07-drawer','今天、收集箱和清单在抽屉集中。CC 已采用品牌入口两格 tab，整套侧栏会改变 AD-049。'),
('纪念日与倒数展示',4,'27','tk-20-calendar-real','日历有倒数纪念日事项；小组件静态声明包含倒数列表和单项。CC 物品到期不等同纪念日，新增数据域需另定范围。'),
('入口可配置',9,'28','tk-11-more-sheet','更多面板有编辑入口；仅该截图不能确认可编辑项和保存行为。CC 六模块固定入口不应据此直接改动。'),
('习惯周月记录切换',1,'29','tk-25-habit-record','三个 tab 按观察尺度分工；月页明确示例且会员专享。CC 可以研究只读历史的范围切换，不抄会员样例为真实数据。'),
('空态说明收录条件',9,'30','tk-10-today','今天页解释哪些任务会出现在这里。CC 可在筛选无结果与完全无数据之间分别给出清除筛选、新建等下一步。'),
('分段控件匹配切换层级',10,'31','tk-22-focus','顶部标签切换专注模式，另有习惯周月记录。CC 已有多种选择器，应按层级统一现有组件，不追加无必要样式。'),
('状态文字与颜色并用',10,'32','tk-21-quadrant-real','四象限各有文字标签和色标；CC 状态也应能脱离颜色理解。金额红绿不能从竞品无条件复制。'),
('分组收起与数量一致',9,'33','tk-01-welcome','教程分组标题带数量和展开标记。CC 若引入折叠，数量须与过滤结果一致，刷新和空组行为须明确。'),
('图表标题和数值分层',10,'34','tk-22-focus','计时器突出数字并弱化装饰，不能把计时页当统计图规格。图表正文证据主要由钱迹报表与习惯详情补齐。'),
]}

EXTRA = [
('小组件按数据形态扩展',8,'35','qianji','apk/qianji/providers.txt','同一账务域有柱图、热图、当天与月度汇总。CC 可先做一个有价值的形态原型，provider 数量不等于体验优劣。'),
('每个小组件实例独立配置',8,'36','habit','apk/habit/providers.txt','绑定条目与展示选项需要按实例保存；有 configure 声明不等于支持重新配置，二者应分别验证。'),
('小组件图表优先可读性',8,'37','qianji','qj-04-report','先交代统计范围和合计，再显示稀疏趋势。读取成功且确无交易的月份应显示确定性零；缺测或读取失败不能冒充零。图形不得靠低对比细线表达关键数据。'),
('系统选择器说明与预览',8,'38','ticktick','apk/ticktick/providers.txt','description、previewImage 与实际 widget 是不同契约；CC 已有名称和预览，但缺系统选择器 description，应补一句话说明数据和交互。'),
('诗句小组件范围评估',8,'39','wooden-letter','mh-16-settings','诗句条可配置字体和背景，但数据来源和刷新成本不明。CC 不为情绪装饰引入新联网依赖。'),
('桌面完成与打卡',8,'40','habit','apk/habit/providers.txt','CC 已有待办完成和习惯打卡；本轮不再当作缺口，关注操作失败、实体删除和撤销窗口的真实反馈。'),
('声明刷新与事件刷新分离',8,'41','wooden-letter','apk/wooden-letter/providers.txt','900000 毫秒是声明值，不能据此承诺十五分钟系统刷新。CC 的事件重算与定时兜底应分别解释。'),
('字号层级而非抄字体数值',10,'','habit','hb-07-settings','控件边框高度不是字号；依据墨迹和容器只能估计。CC 现有字阶和大字体适配比复制竞品字号可靠。'),
('卡片边距和列表密度',10,'','qianji','qj-17-auto','钱迹卡片外边距约12dp，滴答欢迎卡约16dp；CC 可比较信息密度，但保留当前22圆角与既有间距系统。'),
('状态不只依赖颜色',10,'','ticktick','tk-21-quadrant-real','关键状态同时用文字、图标或形状，避免借鉴配色时丢失无障碍语义。现有状态胶囊应优先复用。'),
('说明行随文本自适应',7,'','habit','hb-07-settings','同页设置行高随副文案从约72增至91dp，说明长文本需要自适应而非统一固定高度。'),
('透明背景配置的可读性',8,'','qianji','qj-16-widget','不透明度、文字颜色、背景会共同改变对比度。若开放配置，应测试浅深壁纸并提供可恢复默认值，不能只测白底预览。'),
]

UI_TITLES = ['分段切换的选中状态','状态徽标双编码','分组标题与数量','图表与数字层级','文字规格和容器区分','页面边距与卡片密度','非颜色的状态说明','长说明设置行','预览和真实数据区分','小组件透明度可读性']
UI_TARGETS = [45,46,47,48,56,57,58,59,17,60]
UI_EVIDENCE = {
'qianji':['qj-22-panel','qj-17-auto','qj-02-home','qj-04-report','qj-17-auto','qj-17-auto','qj-17-auto','qj-21-settings-bottom','qj-16-widget','qj-16-widget'],
'wooden-letter':['mh-01-home','mh-15-theme','mh-05-all-tab','mh-14-widgets','mh-15-theme','mh-15-theme','mh-16-settings','mh-16-settings','mh-14-widgets','mh-16-settings'],
'habit':['hb-16-detail-scored','hb-07-settings','hb-08-settings-bottom','hb-16-detail-scored','hb-07-settings','hb-07-settings','hb-07-settings','hb-07-settings','apk/habit/providers.txt','hb-07-settings'],
'ticktick':['tk-22-focus','tk-21-quadrant-real','tk-01-welcome','tk-22-focus','tk-01-welcome','tk-01-welcome','tk-21-quadrant-real','apk/ticktick/resources.tsv','tk-26-habit-month','apk/ticktick/resources.tsv'],
}

# Features are deliberately limited to observed entry points or identified static declarations.
# Format: evidence page -> semicolon-separated feature names. This is NOT a completed click path.
FEATURES = {
'qianji': {
'qj-22-panel':'支出模式;收入模式;转账模式;分类管理;备注;金额;账户;账本;记账时间;报销;图片;保存;再记;加法;减法',
'qj-02-home':'月支出;月收入与结余;首页预算卡;最近七日支出;按日账单',
'qj-03-calendar':'月历切换;收支口径切换;本月信用卡事项',
'qj-04-report':'月报与年报;统计筛选;每日统计;图形切换;分类报表',
'qj-05-assets':'净资产;资产分类;资产隐藏与排序提示',
'qj-07-ledger':'新建账本;拖拽账本排序',
'qj-08-budget':'总预算;分类预算',
'qj-09-reimburse':'报销升级说明',
'qj-10-search':'分类备注标签金额搜索;日期与账本筛选;搜索汇总;时间排序',
'qj-11-installment':'分期管理;周期记账;分期限制说明',
'qj-12-savings':'存钱计划入口',
'qj-14-settings':'主题;桌面小部件;自动记账;资产管理;多币种;默认货币;货币符号;记账键盘;账单显示效果;标签开关;标签管理',
'qj-15-theme':'跟随系统夜间;主题选择',
'qj-16-widget':'不透明度;圆角;显示结余;背景颜色;文字颜色;副文字颜色;重置;保存配置',
'qj-17-auto':'无障碍记账状态;截图记账状态;账单图片;自动提取备注;重复账单检测;日志信息;问题反馈',
'qj-21-settings-bottom':'首页预算模块;首页本周汇总;展开二级分类;账单资产名称;分类环比;金额颜色;使用指南;隐私政策;版本信息;备案信息;公众号;小红书;好评入口'},
'wooden-letter': {
'mh-01-home':'全局功能搜索;日常分组;发现分组;分组收起;做个决定;记笔记;记账;白噪音;尺子;体重管理;番茄时钟;纪念日;时间屏幕;手持灯牌',
'mh-05-all-tab':'手持弹幕;MBTI入口;钢琴;数字合并训练;数字排序训练;舒尔特方格;拼豆图纸生成;数独;壁纸;自拍补光灯;反应力测试;记分牌;表情制作;随机数;抛硬币;通知自己',
'mh-06-fav-tab':'长按收藏指引;跳转到全部;设为启动页',
'mh-07-mine-tab':'账户入口;会员入口;小组件画廊;收藏备份说明;网格列表样式;主题管理;通用设置;关于',
'mh-04-mine':'日常打卡;日常完成数;笔记与清单入口;连续天数;月度完成率;月历记录',
'mh-09-note':'笔记正文;保存笔记入口;纸张样式',
'mh-10-ledger':'今日收支汇总;月支出;支出收入筛选;记一笔入口;统计入口',
'mh-11-pomodoro':'预设计时任务;开始入口;新建计时任务',
'mh-14-widgets':'示例数据说明;体重近期变化;翻页时钟;倒数纪念日;消费构成预览',
'mh-15-theme':'夜间模式;自定义壁纸;命名皮肤;会员皮肤标记',
'mh-16-settings':'上次使用提示;语言;启动页;检查更新;启动图标更换;诗句文字颜色;诗句卡片背景;诗句背景色;诗句文字大小',
'mh-17-about':'评价;官方群组;分享;反馈建议;版本状态;隐私政策;用户协议;开源许可'},
'habit': {
'hb-01-empty':'新增习惯入口;空列表说明',
'hb-02-add':'完成与否类型;可量化类型',
'hb-03-filter':'隐藏已存档;隐藏已完成;排序',
'hb-04-more':'深色主题;设置;帮助;关于',
'hb-05a-type-yesno':'标题;颜色;问题描述;频率字段;提醒字段;备注;保存入口',
'hb-07-settings':'短按切换;延后日期分界;启用跳过;无数据问号;逆序日期;纯黑主题;关闭动画;小组件不透明度;一周第一天',
'hb-08-settings-bottom':'持久通知;自定义通知;完整备份;CSV导出;第三方备份导入说明;错误报告;修复数据库;帮助链接;应用评价;关于链接',
'hb-16-detail-scored':'成绩概览;月度变化;年度变化;累计总数;成绩图;历史柱图;时间粒度入口',
'hb-12-history':'日历;日历编辑入口;最佳连续;频率图',
'hb-17-detail-menu':'单习惯导出;删除入口',
'hb-18-delete-confirm':'永久删除确认'},
'ticktick': {
'tk-01-welcome':'新手入门组;功能模块组;探索更多组;分组数量;分组展开;新建按钮',
'tk-09-after-guide-close':'任务标题输入;任务描述;快速添加面板',
'tk-10-today':'今天范围说明;今天任务列表',
'tk-07-drawer':'今天入口;收集箱入口;多清单入口;自定义主题入口;添加清单入口',
'tk-20-calendar-real':'月份标题;日历任务呈现;倒数纪念日入口',
'tk-21-quadrant-real':'四象限;重要且紧急;重要不紧急;不重要但紧急;不重要不紧急;空象限提示',
'tk-22-focus':'番茄计时;正计时;开始按钮;专注时长显示',
'tk-11-more-sheet':'更多面板;编辑入口',
'tk-25-habit-record':'习惯周视图入口;习惯月视图入口;习惯记录入口;无习惯说明',
'tk-26-habit-month':'月页会员标记;示例数据披露',
'resource:answer_for_repeat_type':'重复基准说明',
'resource:g_snooze':'稍后提醒文案',
'resource:need_pro_to_save_filter':'保存过滤器会员限制文案',
'resource:preference_custom_swipe_entries_priority':'侧滑修改优先级文案',
'resource:optz_no_disturbing_desc':'系统免打扰影响提示',
'resource:pro_custom_smart_list_general_summary':'过滤器与或条件说明',
'resource:archive_confirm_message':'归档后不提醒说明',
'resource:default_duedate_summary':'默认日期不覆盖智能清单规则',
'resource:edit_project_show_in_smart_list_desc':'清单的智能视图可见性',
'resource:priority_reminder_ringtone':'按优先级设置提醒文案'},
}

def ev(e, prefix='..'):
    if e.startswith('device:'):
        name=e.split(':',1)[1]
        return f'L1/L3 [真机 {name}]({prefix}/evidence/device-20261207/{name}.png)／[结构]({prefix}/evidence/device-20261207/{name}.json)'
    if e.startswith('cc-state/'):
        return f'CC静态核验 [{e}]({prefix}/{e})'
    if e.startswith('apk/'):
        return f'L4 [{e}]({prefix}/evidence/{e})'
    return f'L3 [{e}]({prefix}/evidence/digests/{e}.txt)'

def widget_rows(app):
    d=json.loads((R2/'evidence/apk'/app/'widgets.json').read_text())
    rows=[]
    for i,w in enumerate(d['widgets'],1):
        a=w['attrsResolved']; n=w['attrsNum']
        name=w.get('receiverLabelZh') or w.get('receiverLabel') or w['receiver'].split('.')[-1]
        desc=a.get('description','用途仅由名称推断，未验证运行')
        mins=f"{n.get('minWidth','未解析')}×{n.get('minHeight','未解析')} dp"
        target=f"{n['targetCellWidth']}×{n['targetCellHeight']}" if 'targetCellWidth' in n and 'targetCellHeight' in n else '未声明'
        period=f"{n['updatePeriodMillis']/60000:g} 分钟（声明）" if 'updatePeriodMillis' in n else '未声明'
        rows.append({'app':app,'i':i,'receiver':w['receiver'],'name':name,'desc':desc,'min':mins,'target':target,'resize':a.get('resizeMode','未声明'),'period':period,'reconfigure':a.get('widgetFeatures','未声明'),'configure':a.get('configure','未声明'),'key':w['providerKey']})
    return d,rows

def main():
    candidates=[]
    for app,items in FUNCTIONS.items():
        for j,(title,area,bj,evidence,summary) in enumerate(items):
            candidates.append({'id':f'R2-{len(candidates)+1:02}','title':title,'area':AREAS[area-1],'oldBj':[f'BJ-{bj}'] if bj else [],'apps':[app],'sources':[f'{app}#{j}'],'evidence':[evidence],'summary':summary})
    for title,area,bj,app,evidence,summary in EXTRA:
        candidates.append({'id':f'R2-{len(candidates)+1:02}','title':title,'area':AREAS[area-1],'oldBj':[f'BJ-{bj}'] if bj else [],'apps':[app],'sources':[],'evidence':[evidence],'summary':summary})
    # Extra widget conclusions are derived explicitly from the corresponding app report.
    for num,src in {49:'qianji#4',50:'habit#11',51:'qianji#3',52:'ticktick#4',53:'wooden-letter#6',54:'habit#11',55:'wooden-letter#4'}.items():
        candidates[num-1]['sources'].append(src)
    for app in APP_NAMES:
        for j,target in enumerate(UI_TARGETS):
            c=candidates[target-1];c['sources'].append(f'{app}-ui#{j}')
            if app not in c['apps']:c['apps'].append(app)
            evidence=UI_EVIDENCE[app][j]
            if evidence not in c['evidence']:c['evidence'].append(evidence)
    candidates.append({'id':'R2-61','title':'入口能力文案与实际功能对齐','area':'a7-settings','oldBj':[],'apps':[],'sources':['cc-state:a7-settings'],'evidence':['cc-state/a7-settings.md','cc-state/a8-widgets.md'],'summary':'入口页恢复字样超过仅有导出的能力；六类可操作小组件泛称也超过仅待办/习惯可写、其余摘要只读的范围。统一修正能力文案；真正导入恢复另立方案。'})
    write('evidence/continuation/candidates.json',json.dumps(candidates,ensure_ascii=False,indent=2))
    for app,name in APP_NAMES.items():
        d,widgets=widget_rows(app)
        lines=[f'# {name}：第二轮功能与小组件调研','',f'采集快照版本：{d["versionName"]}；本轮研究日期：2026-12-07。安装包版本来自静态清单，不声明为商店最新版本。','', '## 一、一页结论','', '本次会话可以看图，已目视复查抽样页面，范围见对应 UI 报告；其余结论按 L3／L4 标注。功能项代表有证据的入口或能力声明，不能据静态截图推导完成时长或完整操作步数。','']
        for item in FUNCTIONS[app][:5]:lines.append('- '+item[0]+'：'+item[4])
        lines+=['','## 二、功能与设置清单','', '原快照和本轮真机补查分开列出。每个可见按钮仅证明入口存在；未重新保存业务数据。设置滚动区未被截图覆盖的部分不声称完整。','']
        rows=[]
        for page,names in FEATURES[app].items():
            for feature in names.split(';'):
                if page.startswith('resource:'):
                    key='string/'+page.split(':')[1]
                    resources=(R2/'evidence/apk'/app/'resources.tsv').read_text().splitlines()
                    hit=next(((i,l) for i,l in enumerate(resources,1) if '\t'+key+'\t' in l),None)
                    assert hit, (app,key)
                    evidence=f'L4 resources.tsv:{hit[0]}，{key}'
                    limit='仅资源文案存在；当前入口和实际结果未核实'
                else:
                    s=(R2/'evidence/digests'/(page+'.txt')).read_text()
                    assert s
                    evidence=ev(page)
                    limit='当前页可见；保存、撤销、付费及后续状态未实走'
                rows.append([page,feature,'完整链路步数未核实',limit,evidence,'已有快照，新增逐项复核','按候选清单判断'])
        lines.append(table(['模块／页面','功能','用户几步完成','关键限制','证据','上一轮覆盖','借鉴度'],rows))
        lines+=['','### 本轮真机补查','', '下表为用户授权后实际导航到达的页面。步数从指定起点计，只计点击和滚动，不包括冷启动或业务保存；截图亲自目视，结构独立保存。设备、版本、操作边界详见 [补查记录](../evidence/device-20261207/README.md)。','']
        lines.append(table(['起点与操作步数','到达页／功能','新观察与限制','证据'],[[x[0],x[1],x[2],ev('device:'+x[3])] for x in DEVICE[app]]))
        lines+=['','## 三、桌面小组件全表','',f'静态共 {len(widgets)} 个 provider，逐个列出，不以名字后缀猜目标格数。配置活动仅证明声明；会员限制、真实配置项和添加成功率均未实测。','']
        rows=[[w['name']+' · '+w['receiver'].split('.')[-1],w['desc'],w['configure'],w['min']+'；目标 '+w['target'],w['period'],'未核实',f"L4 providers.txt 第{w['i']}项，{w['key']}"] for w in widgets]
        lines.append(table(['名称','显示内容证据','声明配置活动','最小尺寸与目标格数','刷新','会员边界','证据'],rows))
        lines+=['','## 四、用户声音','', USER_VOICES[app], '', '没有获得可复核的代表性评论样本，不能写“称赞最多／抱怨最多”。下列取舍优先使用设备快照与 CC 的产品边界；公开页面摘录口径见 [来源说明](../evidence/continuation/public-sources.md)。', '', '## 五、借鉴点深化','']
        for j,item in enumerate(FUNCTIONS[app]):
            lines += [f'### {j+1}. {item[0]}','',item[4]+' 证据：'+ev(item[3])+'。','']
        lines+=['## 六、相对上一轮的更正','',CORRECTIONS[app],'','完整逐条对账见 [更正表](../corrections.md)；对 CC 的缺口判断以十份现状底稿为依据。','', '## 七、未覆盖与证据边界','', BOUNDARIES[app], '', '本轮已在用户手机导航补查并截图。没有购买会员、联网同步、执行自动记账、触发系统通知或测量后台刷新；没有点击业务保存或改变设置。APK 字符串只证明文本存在；配置声明不证明活动可达；截图不能证明渲染实现或共享组件。','', '## 八、候选清单','']
        lines.append(table(['来源编号','候选','证据','主责区域','承接','借鉴度'],[[f'{app}#{j}',v[0],ev(v[3]),AREAS[v[1]-1],f'BJ-{v[2]}' if v[2] else '新增','按现状复核；冲突项不自动实施'] for j,v in enumerate(FUNCTIONS[app])]))
        write('apps/'+app+'.md','\n'.join(lines))
    write('registry.md', registry(candidates))
    matrix=[]
    for app,name in APP_NAMES.items():
        d,rows=widget_rows(app)
        for w in rows:
            matrix.append([name,w['receiver'].split('.')[-1],w['name'],w['min'],w['target'],w['resize'],w['period'],w['reconfigure'],w['configure'],w['desc'],'先按数据形态评估，非数量竞赛'])
    write('widgets/matrix.md','# 61 个小组件静态声明矩阵\n\n## 口径\n\n钱迹16、木函11、习惯6、滴答28。来源为四个 APK 的 widgets.json／providers.txt，证据等级 L4；不代表实际桌面可见数量。每行均保留 receiver，避免同名尺寸误合并。\n\n'+table(['App','receiver','名称','最小尺寸','目标格数','缩放','刷新声明','功能标志','配置活动','数据形态依据','CC启发'],matrix)+'\n\n## 与 CC 的关系\n\nCC 现有六类及待办完成、习惯打卡行为见 [现状](../cc-state/a8-widgets.md)。同域多个尺寸可逐项试验，不能按 61:6 推导整体落后。画廊、名称、预览、投影与写动作已经存在；系统选择器 description 尚缺。\n\n## 尺寸与刷新边界\n\n这里是 APK dp 声明；上一轮运行时整数不能直接标为 dp。截图摘要按假定 density=2.75 换算，宿主占用区域不等于 provider 最小尺寸，二者不能相除推导设备密度。\n\n900000 毫秒只是声明，Android 官方文档说明 updatePeriodMillis 不支持低于30分钟；系统还可能延迟；事件刷新与声明周期分别核对。目标格数未声明的保持未声明，不从 receiver 名称补全。\n\n## 配置与可见性\n\nconfigure 与 reconfigurable 是独立字段；存在前者不自动意味着可重新配置。预览图不是实机数据，会员边界没有逐项验证。滴答 APK 比运行时清单多出的三个 receiver 需核对运行时完整来源后解释，不猜是 ROM 过滤或版本变化。\n\n## 未覆盖\n\n本轮没有添加61个小组件、改变桌面或验证配置和后台刷新。详情与官方平台来源见 [公开来源](../evidence/continuation/public-sources.md)。')

def registry(candidates):
    rows=[[c['id'],c['title'],c['area'],'、'.join(APP_NAMES[a] for a in c['apps']) or 'CC现状','、'.join(c['oldBj']) or '新增','、'.join(c['sources']),'；'.join(c['evidence']),c['summary']] for c in candidates]
    return '# 第二轮候选池\n\n## 一、使用方法\n\n61 项是研究候选，不是获批开发范围。先看对应现状与方案，再按路线图选批次。来源编号对应八份 App 报告；一项界面证据可支持不同问题，不能据此累加收益。\n\n## 二、去重后的总表\n\n'+table(['编号','标题','主责区域','来源App','旧编号','来源候选','证据','建议与限制'],rows)+'\n\n## 三、合并与未采用规则\n\n四份功能报告各12项，四份UI报告各10项，共88个来源编号，均映射到上表。另增加一项当前 CC 代码发现的导出能力文案问题 R2-61。七个小组件专项问题从已有来源进一步拆出，分别涉及形态、实例配置、图表、选择器、诗句、动作和刷新；方案与批次合并估算，不能相加当独立项目。\n\nBJ-01 至 BJ-41 均承接；旧号统一以 borrowable.md 为准，widgets.md 同号歧义见 corrections.md。已经实现、冲突和证据不足的候选仍留在池内，以便追踪淘汰理由。'

USER_VOICES={
'qianji':'公开官网资料支持低干扰、基础记账和跨端等定位，但官方卖点不能代表用户赞扬频率；本轮没有取得带时间且可复核的评论样本，优缺点热度不作排名。',
'wooden-letter':'官网展示用户评价，主要强调工具集中、界面简洁和体积小。这是官方筛选的宣传反馈，发布时间未标；不能称为独立评论，更不能推断当前无广告或付费限制。负面评论样本未取得。',
'habit':'官网强调开源、离线、免账号和可导出；这些是产品声明。没有取得足够可比评论样本；不能把作者对分数或提醒的说明当作用户普遍评价。',
'ticktick':'官方帮助中心覆盖任务、日历、四象限、习惯、专注、通知排障。它说明产品设计意图，不代表用户满意度；未形成可比较的正负评价统计。'}
CORRECTIONS={
'qianji':'`qj-07/10/11/12/13/14` 的失败版本确为预算弹层，但去掉 `-FAIL` 的成功重拍存在，不能全判无证据。`qj-18-multicurrency` 只到设置页，不能算币种选择弹层完整走查。小于2%的文字未明确隐藏的是扇区还是标签，不能建议在 CC 统计中丢弃小额分类。',
'wooden-letter':'`mh-01-home` 实为工具宫格；`mh-04-mine` 实为日常工具台。按内容识别页面，不按文件名猜 Tab。预览页明示示例数据，截图不能证明“真实组件而非截图”的技术实现。诗句条最小高度声明为10dp，上一轮37被直接写成dp不成立。',
'habit':'`hb-18-delete-confirm` 按钮“未完成／完成了”确实可见，但语义与永久删除不符，应登记为反例。`hb-05-new-habit-top` 实际仍是类型选择，表单证据用 `hb-05a-type-yesno`。单个成绩快照不能推导评分公式、完成率或打卡次数。',
'ticktick':'`tk-13-schedule` 的包名属于 Loop，`tk-14-ai` 与 `tk-15-hex` 属于木函，排除。`tk-05-habit` 实为专注，`tk-12-countdown` 和 `tk-16-inbox` 实为习惯；四象限使用 `tk-21-quadrant-real`，快速输入使用 `tk-09-after-guide-close`。APK是28个provider；上一轮运行时25个不是同一分母。'}
BOUNDARIES={
'qianji':'已补设置中段和下段，确认导入、导出、清除账单、实验室、卡片备份、密码保护、语言、秒开模式、金额千分位和震动入口。未打开其全部子菜单；没有实际保存、报销升级、多币种换算、分期入账、同步或自动记账。',
'wooden-letter':'已补设置底部的关闭广告、清除缓存、关于；只观察未开关或清理。只确认工具目录入口，不宣称逐一运行全部工具。画廊公告与纪念日设置的中心点击未见新页，不能断言配置可达，也不能据此认定产品故障。',
'habit':'已实到量化表单、量化日周月频率、布尔频率弹层及设置底部；未保存任何习惯或选项。提醒送达、备份导出与回导、数据库修复、评分算法仍未验证。',
'ticktick':'本轮已补设置首页、打卡设置、日期时间、声音通知、小组件画廊和添加任务详情。更多设置、AI、关联导入等子页未全展开；任务保存、重复、标签、过滤器、批量操作、提醒送达、专注结束及全部widget实际添加未执行。'}

DEVICE={
'qianji':[
('首页 → 菜单 → 设置·关于，2点击＋1次上滑','设置中段','看见账单导入／导出／清除、实验室、卡片备份、密码保护、语言；秒开模式说明启动直接进入记账。没有执行写操作。','qianji-settings-middle'),
('设置中段再上滑1次','设置下段','金额千分位、按键震动、首页预算／本周汇总、展开二级分类、资产名称、分类环比、金额颜色，保持原值。','qianji-settings-lower')],
'wooden-letter':[
('我的 → 设置，1点击＋1次上滑','设置底部','关闭广告开关、清除缓存、关于；诗句背景关闭时背景色为禁用。并未改变设置或验证付费条件。','wood-settings-bottom'),
('我的 → 浏览全部小组件，1点击','示例画廊','顶部明确示例内容；时钟、体重、纪念日和消费构成是展示内容，不能冒充账户真实数据。点击公告中心及纪念日预览设置未见新页。','wood-widget-gallery')],
'habit':[
('习惯空列表 → 添加 → 可量化，2点击','数值表单','单位、目标、目标类型至少、提醒、备注；表单空白且未保存。','habit-quantified-form'),
('数值表单 → 频率，1点击','数值频率','每天、每周、每月；返回取消，未验证累计口径。','habit-quantified-frequency'),
('习惯空列表 → 添加 → 完成与否 → 频率，3点击','布尔频率','每天、每若干天、每周若干次、每月若干次、每若干天若干次。只读默认值；返回后列表仍为空。','habit-boolean-frequency'),
('空列表 → 更多 → 设置，2点击＋4次上滑','设置底部','完整备份明确可回导，CSV明确不能回导；导入支持的第三方与故障排除入口均可见，未执行。','habit-settings-bottom')],
'ticktick':[
('习惯页进入打卡设置，入口点击数未独立留档','打卡设置','铃声、按完成状态分类、分组、在今天／最近7天显示；保持原值。','tick-habit-settings'),
('进入设置，入口点击数未独立留档','设置首页','功能模块、外观、日期时间、声音通知、小部件、AI、更多设置、关联导入、新手指南。账户区已脱敏。','tick-settings'),
('设置 → 桌面小部件，1点击','画廊','专注、今日习惯、习惯热力图、任务统计、AI、添加任务；本页展示不证明全部可免费添加。','tick-widget-settings'),
('小部件画廊 → 添加任务，1点击','添加任务详情','显示预览、用途和如何添加链接；没有请求或确认桌面添加。','tick-widget-add-guide'),
('设置 → 声音、提醒与通知，1点击','提醒设置','系统通知未开启提示、声音振动、微信及日历、完成音、触感、排障入口；不改变权限。','tick-notifications'),
('设置 → 日期与时间，1点击','日期时间','时间格式、一周开始日、农历、周数、调休、时区；确认到页后重拍，未更改。','tick-date-time')]
}

if __name__ == '__main__':
    main()
