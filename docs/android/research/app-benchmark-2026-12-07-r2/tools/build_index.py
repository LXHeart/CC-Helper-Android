#!/usr/bin/env python3
"""Render research overview, source manifest, and continuation record only."""
import pathlib,json,collections,importlib.util,re
R=pathlib.Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('research',R/'tools/build_research.py');b=importlib.util.module_from_spec(spec);spec.loader.exec_module(b)
P=json.loads((R/'evidence/continuation/proposals.json').read_text())
S=json.loads((R/'evidence/continuation/cc-state-summary.json').read_text())['areas']
SC={a['id']:a for a in S};PC=collections.Counter(p['priority'] for p in P);VC=collections.Counter(p['verdict'] for p in P)
A_NAMES={a['id']:a['name'] for a in S}
w=b.write;t=b.table
# Public pages are retained as source metadata and short research summaries, not copies of full articles.
sources=[
 ('qianji-public.json','钱迹-无广告超快捷记账','https://qianjiapp.com/','官方产品介绍','介绍基础记账、无广告与跨端等定位；仅为官方声明，不足以推导用户满意度或当前全部功能免费。'),
 ('wooden-letter-public.json','一个木函 - 多功能效率工具箱','https://www.woobx.cn/','官方产品介绍及官方筛选评价','页面汇集工具目录与正面宣传评价，评论缺少独立抽样与明确发布日期；不能写成普遍好评或负评排名。'),
 ('habit-public.json','Loop Habit Tracker','https://loophabits.org/','官方产品介绍','说明开源、离线、免账号、统计与导出定位。频率与量化字段已以本轮设备页面补核，提醒可靠性未验证。'),
 ('ticktick-public.json','帮助中心 - 滴答清单','https://help.dida365.com/','官方帮助中心','覆盖任务、日历、习惯、专注与提醒排障等主题。帮助分类不是当前账户权限或用户满意度的证据。'),
 ('android-widget-public.json','App widgets overview','https://developer.android.com/develop/ui/views/appwidgets/overview','Android官方开发文档','说明widget类型、大小与宿主关系；provider静态声明、预览和真实桌面实例需分开验证。'),
 ('android-widget-advanced-public.json','Create an advanced widget','https://developer.android.com/develop/ui/views/appwidgets/advanced','Android官方开发文档','updatePeriodMillis不支持低于30分钟；声明周期不等于准点执行。交互和广播可触发更新，与周期请求分开描述。')]
for filename,title,url,kind,summary in sources:
 w('evidence/continuation/'+filename,json.dumps({'schemaVersion':2,'title':title,'url':url,'sourceType':kind,'accessDate':'2026-12-07','publicationDate':None,'accessMethod':'agent-reach web/read via jina (web.run returned no usable content)','summary':summary,'limits':'官方自述，不代表独立评论；没有宣称商店最新版本。'},ensure_ascii=False,indent=2))
lines=['# 公开来源与使用边界','','访问日期均为2026-12-07，公开页面没有可确认的统一发布日期，因此不编造发布日期。先试内置网页搜索，未返回可用正文后使用已声明的 agent-reach 网页渠道读取。仅保存短摘要和来源元数据。','','## 来源表','',t(['编号','来源','类型','访问日期','本轮使用方式'],[[f'PUB-{i:02}',f'[{title}]({url})',kind,'2026-12-07',summary] for i,(filename,title,url,kind,summary) in enumerate(sources,1)]),'','## 用户声音','','未获得带时间、可复核且具有可比抽样基础的独立评论集；四份报告都明确不做“称赞最多/抱怨最多”排序。木函官网展示的用户好评是官方筛选宣传，不能冒充独立抽样。此次不为了凑3～5条而编造评价，也未登录、发帖或请求私人评论。','','## 平台口径','','Android官方高级小组件文档说明 updatePeriodMillis 最短30分钟。四个APK中的900000只是资源声明，不能写成实测15分钟更新。后台任务实际调度还可能受系统限制；本轮没有测试送达时限。','','静态provider数61仅来自已提取版本；本轮读取手机包版本与这批APK版本一致，不推断这就是商店最新。来源快照元数据见本目录各 public.json。']
w('evidence/continuation/public-sources.md','\n'.join(lines))
# Device record, carefully scoped to observed navigation.
lines=['# 2026-12-07 真机补查记录','','用户追加授权：“我的手机连接着电脑，这4个APP也在手机上，你可以同时在我手机上操作调研”。由主代理独占设备操作；第二代理只读截图和文档，总并发仍为2。','','## 设备与测量','','Xiaomi 10 Ultra，Android 15，设备b395b4ae；1080×2340，wm density实读440dpi，font_scale为1.0。当前px/dp=2.75；旧图仍保留旧采集密度未独立核验的边界。4款安装版本与本轮APK盘点版本一致，见 [device-info.json](device-info.json)。','','## 已到达页面','']
for app,rows in b.DEVICE.items():
 lines+=['### '+b.APP_NAMES[app],'',t(['起点与操作','观察','结果与边界','证据'],[[x[0],x[1],x[2],f'[{x[3]}.png]({x[3]}.png) / [结构]({x[3]}.json)'] for x in rows]),'']
lines+=['## 操作与恢复边界','','共保存14张截图与14份结构结果，主代理已逐张通过拼图目视复核，文件名和页面内容一致。结构JSON保留MCP返回包装，内层text是JSON或紧凑元素列表；不是DOM源码或应用实现。','','- 未输入或保存账单、任务、习惯、笔记或体重，未改变设置开关、权限、账户、会员和桌面布局。','- Loop两类空白表单均用返回退出，频率弹层未保存；返回列表仍显示没有习惯。','- 木函公告中心和纪念日预览“设置”点击后未见跳转，只记为本次未到达，不能推断所有入口失效。','- 钱迹启动显示空金额记账面板，返回主列表后再进设置；没有触发保存。','- 滴答日期页首次取证尚在过渡，确认标题与元素后重拍覆盖；最终PNG与JSON均为日期时间页。','- 最后前台核实为系统桌面 com.miui.home；没有进行App数据快照/数据库逐字对比，不将未发写指令扩大为后台绝无自然缓存变化。','','## 脱敏与证据保留','','tick-settings.png账户区以纯色覆盖，结构内掩码手机号替换为“已隐去账户”，坐标见 [redaction.json](redaction.json)。设置条目未改。旧轮私有截图保留原位，本轮报告不复制账户和财务细节。','','## 未覆盖','','没有执行新增保存、导入导出、删除、同步、通知送达、自动记账、专注结束、付费或桌面实例添加/重配/刷新。所有完整业务链路仍未验收；页面可达只能支持所见入口与文案。没有切换竞品深色主题、系统字体或TalkBack。']
w('evidence/device-20261207/README.md','\n'.join(lines))
# Corrections: locate actual round-one heading lines rather than guessing.
r1=b.R1
oldlines=(r1/'borrowable.md').read_text().splitlines()
oldpos={m.group(1):i for i,s in enumerate(oldlines,1) if (m:=re.match(r'### (BJ-\d+)',s))}
checks=[]
for a in S:
 for c in a['checks']:checks.append((a,c))
checks.sort(key=lambda ac:int(ac[1]['bj'][3:]))
assert len(checks)==41
errs=[
('E01','运行时58与静态61被当作同一分母','R1 widgets.md:15、README；四份APK widgets.json','分开报告：运行时旧转述58，静态16＋11＋6＋28＝61；旧运行时原始输出未保存，差异原因不猜。'),
('E02','运行时尺寸直接标为dp','R1 widgets.md:29、119；L4 providers.txt','使用APK真实最小dp；如木函诗签150×10dp，旧549×37不能直接贴dp。宿主实际占格另验。'),
('E03','provider数量差就是最重要设计信号','R1 widgets.md:25','数量含大小/用途/变体，不等于独立用户能力；CC已有列表/数值两类和桌面动作，应按任务价值比较。'),
('E04','钱迹六份失败抓取意味着六页均无证据','旧准备脚本；L3 qj-07/10/11/12/13/14成功与-FAIL版本','失败版本确为预算弹层；无-FAIL的成功重拍同时存在，保留有效证据。原恢复脚本也需要纠偏。'),
('E05','滴答三个摘要用错App','L3 tk-13-schedule、tk-14-ai、tk-15-hex包名','tk-13是Loop；tk-14/15是木函，不用于滴答功能结论。'),
('E06','同包名文件名即当前页面','L3 tk-05-habit、tk-12-countdown、tk-16-inbox','tk-05为专注，tk-12/16为习惯；四象限采用tk-21，快速输入采用tk-09成功画面。'),
('E07','木函工具台/工具目录及一周记录带混用','L3 mh-01-home、mh-04-mine','mh-01是工具宫格，mh-04为日常聚合及月历；R2-16据此改为习惯日常摘要与月历。'),
('E08','木函示例画廊证明真实组件且可交互','L3 mh-14-widgets；本轮wood-widget-gallery','只证明示例预览与文字结构，无法确定技术复用、实时性或配置可达；本轮两次点击未取得配置页。'),
('E09','Loop类型弹层当作创建表单','L3 hb-05-new-habit-top、hb-05a-type-yesno','前者仍是类型选择；布尔表单用后者。本轮另补量化表单和两类频率，但未保存。'),
('E10','Loop删除“未完成/完成了”值得借鉴','L1 hb-18-delete-confirm；CC dc_writes.dart:202','文字确实存在，但永久删除语义不清，作为反例；CC现有明确删除动词保留。'),
('E11','钱迹小于2%分类可从统计中剔除','L3 qj-04-report；CC ledger_tools.dart:1045','界面文案未明确省略扇区还是标签，未手势实测；分类金额全量保留，不能将显示简化改成账务丢数。'),
('E12','单帧配置页足以证明实时预览','L3 qj-16-widget','改称配置与预览同屏；取消/重置/保存及实时联动均未操作。R2-05保留证据不足。'),
('E13','configure存在就支持重新配置','L4各widgets.json','configure与widgetFeatures的reconfigurable单独列出；声明存在不等于活动运行成功。'),
('E14','900000ms意味着实测每15分钟刷新','L4木函providers；PUB-06 Android官方文档','updatePeriodMillis不支持低于30分钟；声明、事件更新和后台实际刷新分别记录。'),
('E15','仍用方向B及不存在的设计路径','R1 borrowable BJ-13/BJ-34；CC现状a10','现真源是docs/android/design，AD-046/047方向C及51项令牌；不以竞品研究覆盖AD-048/049。'),
('E16','静态代码/单张截图等同完整业务验收','原始报告普遍证据使用边界','本轮分L1至L5；新增手机只读导航也只证明到页，不证明保存、通知、付费、后台或真实桌面成功。')]
lines=['# 第一轮结论更正与承接','','本页校正事实与证据使用，不修改上一轮原文。旧BJ统一按 [borrowable.md](../app-benchmark-2026-12-07/borrowable.md) 编号；当前代码是含接续前未提交修改的工作区，不强行判断哪些能力在第一轮之后才加入。','','## 一、证据与口径更正','',t(['编号','旧判断或风险','核对出处','本轮修正'],errs),'','## 二、全部41条BJ的当前状态','',t(['旧号','原文位置','CC状态','旧CC说法核对','当前结论','当前代码依据','底稿'],[[c['bj'],f'borrowable.md:{oldpos[c["bj"]]}',c['verdict'],c['roundOneClaim'],c['now'],c['evidence'],f'[{a["name"]}](cc-state/{a["id"]}.md)'] for a,c in checks]),'','这里“准确”只评价底稿所核对的CC能力描述，不能证明旧竞品证据或推荐优先级全部准确；E01～E16优先解释对标证据问题。已实现的能力是否需要重做，由方案判断。','','## 三、小组件旧号歧义','',t(['widgets.md旧号','相同主题在borrowable.md','本轮候选'],[['BJ-35','BJ-35','R2-49'],['BJ-36','BJ-36','R2-50'],['BJ-37','BJ-38','R2-52'],['BJ-38','BJ-40','R2-54'],['BJ-39','BJ-41','R2-55'],['BJ-40','BJ-37','R2-51'],['BJ-41','BJ-39','R2-53']]),'','以主题承接，不把两份文档的同号硬合并，也不凭这七项再额外增加七个需求。','','## 四、本轮新增发现与边界','','R2-61来自CC代码而非竞品：入口页含恢复字样但实际无恢复入口；同时“六类可操作小组件”容易把2类可写与4类只读混淆。仅建议能力文案对齐，不能夹带完整恢复或新增桌面动作。出处：cc_helper_app/lib/hub/hub_page.dart:363、:370；cc_helper_app/lib/settings/settings_page.dart:930；cc_helper_app/lib/widgets/widget_projection_actions.dart:29。','','本轮补拍14页已纳入四份功能报告的独立补查表；未实际保存的场景仍不能写完成步数。每条CC结论的路径/行号由现状作者核对，方案作者复用并交另一席抽样复核。']
w('corrections.md','\n'.join(lines))
# Roadmap, deriving tables from exactly the proposal source of truth.
lines=['# CC 优化路线图：先补清晰度，再扩使用能力','','研究日期：2026-12-07。建议先选第一批：本地记账筛选汇总、系统小组件用途说明、入口能力文案对齐。它们补的是已经核实的具体缺口，能够复用现有数据与界面。这里交付研究与排期建议，尚未实施产品改动。','','## 一、最重要的结论','','- 当前CC已经有记账汇总/分类/趋势、六域本地管理、可行动空态、小组件画廊和待办/习惯桌面操作；不要按旧报告重做。见 [更正表](corrections.md)。','- 四个APK静态有61个provider；不能把它与旧运行时58或CC六类直接相减来衡量功能差距。见 [矩阵](widgets/matrix.md)。','- 本轮实际在用户手机补查四款App，保存14个页面；这为缺失设置与表单提供直接证据，仍没有完成写入、付费、通知和桌面实例闭环。','- 评分、量化习惯、自定义频率/日界、皮肤、启动页和全局侧栏不进实施批次，涉及既定范围或决定须另裁决。','- 任何新视图都从原记录生成，沿用日期、整数金额和统一命令；不建立第二份业务真相。','','## 二、候选与判定规模','',t(['统计口径','数量/结果'],[['候选池',str(len(P))],['来源','88个App/UI来源＋1个CC现状来源'],['旧条目承接','BJ-01至BJ-41全部覆盖'],['优先级','；'.join(k+' '+str(v) for k,v in PC.items())],['判定','；'.join(k+' '+str(v) for k,v in VC.items())],['当前验证边界','文档研究；CC静态核对；竞品手机只读导航，不是产品验收']]),'','候选保留已实现、冲突和证据不足项以供追溯；不是61项都做。P0/P1/P2仅表达建议顺序。P2多数先做低成本任务原型，不要求一次做完。','','## 三、优化项总表','',t(['编号','方案','区域','结论','优先级','工作量','前置','建议批次'],[[p['id'],f'[{p["title"]}](proposals/{p["area"]}.md)',A_NAMES[p['area']],p['verdict'],p['priority'],p['size'],'、'.join(p['deps']) or '无',str(p['batch']) if p['batch'] else '不排期'] for p in P]),'','S=一天内；M=2～4人日；L=一周以上。表内大小按单项边界表示，共享候选按下方包合并计价。估计含实现/原型和相关回归，不含产品裁决等待、商店发布；不把研究并发2直接折算成开发耗时。','','## 四、分批路线图','']
batches=[
(1,'先修已知表达与汇总缺口','R2-02、R2-52、R2-61','3～6人日','本地列表直接看到同条件收支；系统选择器能区分六个小组件；导出入口不再暗示已有恢复，小组件行准确区分可写和只读。','02为2～4日；52与61合计约1～2日。前置无。','使用同一批跨月收支核对汇总；在支持说明的launcher查看六项；从入口走到数据组核对能力文案。'),
(2,'复用现有能力提高录入和解释性','R2-01、R2-04、R2-16、R2-21、R2-31、R2-35、R2-56、R2-59','14～28人日，可按包选择','记录更直接，分类可进入明细，习惯有客观摘要，体重比较基准清楚，导出/提醒边界可理解。','04依赖第一批02，31依赖61；56/59同一2～4日验证包。其余各2～4日，表单先比较原型，不改善则停止。','按各方案手机步骤验证；长字体覆盖键盘/确认框/设置，未发现问题不为刷改动重排布局。'),
(3,'统一日期范围浏览','R2-39、R2-07','4～6人日','先在待办看未来7天，再在今天相关入口浏览未来事项；原记录修改立即反映在投影。','先39再07；未来7天统一为明日至今天+7日、含两端，不含今天，仅未完成/未处理记录。复用日期分组及记录身份，两项合并估工。与第二批修改module_list_page的02/04/01先后协调，不同时覆盖同文件。','跨月、逾期、无日期、重复任务、已处理物品和跨日刷新，核对原详情与列表一致。'),
(4,'试点真正的每实例小组件配置','R2-50、R2-36','7～10人日','两个桌面习惯实例可各自绑定不同习惯，删除/重配有明确结果。','先50通用生命周期，再36实体选择；同一L包，不按两条L相加。跨Kotlin/Dart和宿主生命周期，比单屏表单成本高。','双实例、取消添加、删除实体/实例、重启和改名，验证稳定id、统一动作与当日撤销。'),
(5,'按实际使用收益选原型','R2-03、R2-13、R2-20、R2-37、R2-27、R2-43、R2-45、R2-51、R2-49','约12～25人日为全选上界；建议只选1～2包','可探索功能查找、恢复入口、学习引导、多月/周回顾或桌面趋势；不是默认全部上线。','03/13/20/37各2～4日；27/43共2～4日且先16再27再43；51/49共2～4日且依赖02/04，先51再49；45约一天内。','用相同任务比较旧版与原型；没有降低查找/理解成本的停止。图表对回真实明细；所有原型不破坏两格hub和对话冷启动。')]
for n,title,ids,effort,visible,order,verify in batches:
 lines += [f'### 第{n}批：{title}','',f'- **编号**：{ids}。',f'- **为什么排这里**：{order}',f'- **预计合并工作量**：{effort}。',f'- **用户能看到的变化**：{visible}',f'- **验收方式**：{verify}','']
lines+=['这些批次是可选择的交付包，不是要求一次投入所有估算。第一批完整收口后，根据使用反馈再选第二至第五批；依赖箭头表达真实先后，不承诺所有P1必须全部做完才可做独立小组件试点。','','## 五、已有无需做与证据不足','',t(['编号','结论','不排期原因'],[[p['id'],p['verdict'],p['gap']+' '+p['plan']] for p in P if p['priority']=='不做' and p['verdict']!='与现行决定冲突']), '','暂无证据不等于永远没有价值；若后续出现明确使用需求或可复核故障，可在原编号下补证再改变结论。当前不得把这些项目暗排入批次。','','## 六、需用户裁决','',t(['编号','冲突','若要做需先决定','本轮建议'],[[p['id'],p['conflict'],p['plan'],'不进入实施批次'] for p in P if p['verdict']=='与现行决定冲突']), '','评分候选中的客观计数已单独归R2-16，不依赖开放评分。待办日期列表也不包含四象限/优先级。恢复导入属于另立的数据安全需求，本轮R2-61只修能力表达。','','## 七、十个区域的入口','',t(['区域','建议定位','详细方案','现状底稿'],[[a['name'],a['conclusions'][0],f'[方案](proposals/{a["id"]}.md)',f'[现状](cc-state/{a["id"]}.md)'] for a in S]),'','## 八、评审与未覆盖边界','','两席分工：主代理写功能调研、方案和路线图并操作手机；第二代理写CC现状/UI后审核未参与撰写的方案。第二代理参与过底稿，故这里只是方案作者独立复核，不声称十人或全流程盲审。主代理反向复核其UI量测及来源。','','评审结果以 [方案评审](evidence/continuation/review-proposals.json)、[功能评审](evidence/continuation/review-apps.json)、[UI复核](evidence/continuation/review-ui.json) 为准；结构工具只检查路径、表格与覆盖，不能代替事实审核。','','未覆盖：独立用户评论代表性；全部设置子菜单；真实保存/删除/导出回导；会员、同步、通知到达、自动记账；61个桌面实例添加/配置/后台刷新；竞品深色/字体/读屏。CC没有重新构建、安装或跑产品测试，本轮仅研究文档收口。','', '原文件与产品脏区内容保护结果见 [验证记录](evidence/continuation/verification.json)。若后续实施，需要针对选定批次另做工程检查和设备验收。']
w('OPTIMIZATION-ROADMAP.md','\n'.join(lines))
# Continuation record
w('CONTINUATION.md','''# ZCode 第二轮调研续接记录

## 已恢复的任务

原始请求发表于2026-12-07 09:09:19（Asia/Shanghai）：对钱迹记账、一个木函、习惯、滴答清单再做一轮详细功能、界面UI、桌面小组件调研，用于后续优化CC。

本轮用户要求接着完成，并明确总并发2，包含主代理。后来补充允许在连接电脑的手机上操作四款App。交付仍为本目录研究文档，产品代码优化不是本轮任务。

## 恢复依据

- 指定的 `.zcode-session` 导出路径不存在。
- 已定位精确日志 `/Users/LXH/.zcode/cli/rollout/model-io-sess_75eee61b-3c41-49f3-939f-f77f5662c7f3.jsonl`，并只读核对ZCode数据库。
- 最新旧运行于2026-12-07 11:45:22被用户停止，状态cancelled；三次运行都只交付准备材料，18个调研节点没有成稿。
- 旧运行未重启；旧脚本并发6由本轮用户并发2替代。工具源码保留用于追溯，不作为新调度权限。

## 接续与分工

主代理负责功能研究、候选池、方案、路线图、来源和手机操作。第二代理负责十区CC现状、四份UI量测与模式库，并独立复核未参与编写的功能报告和方案。主代理反向复核其UI产物。

这替代旧多角色流程，不声称运行了原ZCode脚本或有十位独立评审员。最多两席，手机只有一位操作者。

## 手机研究

用户授权后实际导航四款App，补拍14页与结构证据，详见 [真机记录](evidence/device-20261207/README.md)。新补内容包括钱迹设置中下段、木函设置底部/画廊、Loop量化与布尔频率/备份说明、滴答设置与小组件说明。

未执行保存、新增、删除、导出、同步、付费、改变设置或桌面添加。Loop空白表单已返回退出；结束前台确认回到系统桌面。没有数据库逐字前后对比，故不声称App后台缓存绝无自然变化。

## 证据复核与产物

静态小组件61与旧运行时58分开；钱迹六份失败版不能覆盖有效重拍；滴答错包名/错页面已排除。当前61候选承接88个App/UI来源与1个CC发现，41个BJ全部对账。

交付入口见 [README](README.md) 与 [优化路线图](OPTIMIZATION-ROADMAP.md)。代码静态存在、页面目视、像素量测、实际导航和完整业务验收分别记录。

## 内容保护与验证

接续前保存1297个受保护文件指纹，包含产品代码/测试/原生资源/设计真源/需求/历史及第一轮资料。最终对照结果见 [verification.json](evidence/continuation/verification.json)。没有提交、推送或修改既定决定。

本轮不运行Flutter构建或产品测试；只做文档结构与交叉覆盖检查、证据复核及竞品只读手机研究。结构通过不表示产品验收通过。
''')
# Index includes authored documents, evidence dirs, and every tool currently present.
rows=[['[OPTIMIZATION-ROADMAP.md](OPTIMIZATION-ROADMAP.md)','61项取舍、前置与分批建议','首先阅读'],['[registry.md](registry.md)','候选与88个App/UI来源＋1个CC发现映射','追溯某个建议'],['[corrections.md](corrections.md)','16类证据纠正及41个BJ状态','核对旧结论'],['[CONTINUATION.md](CONTINUATION.md)','旧任务恢复、并发与设备授权边界','了解接续过程'],['[widgets/matrix.md](widgets/matrix.md)','61个provider静态逐项矩阵','比较桌面形态'],['[ui-patterns.md](ui-patterns.md)','16种UI模式与反例','选择适合CC的交互']]
for app,name in b.APP_NAMES.items():
 rows += [[f'[apps/{app}.md](apps/{app}.md)',name+'功能、设置、全部provider及手机补查','查竞品能力'],[f'[apps/{app}-ui.md](apps/{app}-ui.md)',name+'布局/字阶/取色/10个候选','查界面证据']]
for a in S:
 rows += [[f'[cc-state/{a["id"]}.md](cc-state/{a["id"]}.md)',a['name']+'现状、代码行和边界','确认是否已有'],[f'[proposals/{a["id"]}.md](proposals/{a["id"]}.md)',a['name']+'逐项八字段方案','准备选定批次']]
for d,label in [('evidence/digests','旧轮结构摘要'),('evidence/widget-digests','旧桌面结构摘要'),('evidence/apk','APK静态资源与预览'),('evidence/device-20261207','14页新设备证据与操作记录'),('evidence/continuation','量测、来源、保护指纹与审查')]:rows.append([f'[{d}/]({d}/)',label,'核对原始出处'])
rows += [['[真机记录](evidence/device-20261207/README.md)','到达页、点击次数、未写入边界与脱敏','复核手机操作'],['[公开来源](evidence/continuation/public-sources.md)','官方页面与评论样本不足说明','核对联网资料']]
for f in sorted((R/'tools').glob('*')):
 if f.is_file():rows.append([f'[tools/{f.name}](tools/{f.name})','原流程/只读采集或本轮文档构建工具','需要复查/复生成时'])
lines=['# 四款App第二轮调研：交付索引','','承接被中断的ZCode研究，完成四款App的功能/UI分析、十区CC现状、61项候选与方案以及分批路线图。已在连接的手机补查14个页面。先读 [优化路线图](OPTIMIZATION-ROADMAP.md)，再按编号查看方案和原始证据。本轮不实施产品代码。','','## 文档索引','',t(['文件','内容','什么时候看'],rows),'','## 方法与证据等级','',t(['等级','含义','不能推导的事'],[['L1','作者实际目视已保存截图','不能证明保存、动态联动或完整流程'],['L2','像素工具可复现的取色/扫描线结果','不是源代码sp、字重或全屏合格'],['L3','可访问性结构与摘要','边框不是字号，元素存在不等于可点成功'],['L4','APK资源、provider XML与配置声明','不是当前界面或桌面实例实际运行'],['L5','官方公开页面；来源日期单列','不是独立用户评价或最新商店版本']]),'','新手机证据另含实际导航路径，只对到达的页面负责。当前设备密度440dpi、fontScale1.0已核实；旧截图换算仍按原2.75前提，不能倒推采集时状态。API输出JSON里保存原元素信息；截图含账户部分已脱敏。','','CC现状从本轮工作区（含此前未提交修改）核对。主代理与第二代理两席交叉审核；方案评审独立于方案作者，但评审写过底稿，未冒充十位全程独立专家。','','## 验证与重生成','','从仓库根运行本目录tools/build_research.py（加-I）生成四份功能报告、候选池和矩阵；build_delivery.py生成61项方案；build_index.py生成路线图、来源与索引。四份UI、十份现状及审查记录由各作者独立保存，不被这三个脚本覆盖。','','结构检查使用tools/validate.mjs，候选/来源/BJ/provider/依赖与保护指纹另在verification.json对账。检查不替代事实审核，也没有运行原research-round2.dwf.ts重新调度。','','## 边界与未覆盖','','没有代表性用户评论样本，因此不编造称赞/抱怨热度。功能表覆盖有证据的入口与声明，不等于每个子菜单或业务动作全部完成。手机补查未保存记录、改开关、付费、同步、触发通知或添加桌面实例。','','61个静态provider不等于实际可添加数量，也不证明配置和后台刷新。没有验证全部深色、大字体、读屏或所有Android宿主。CC产品未重新构建/安装/运行，本轮结论是研究交付，不是功能验收。','','产品代码、测试、设计真源、需求、历史和第一轮资料受指纹保护。最终校验与遗留审查问题请看 [verification.json](evidence/continuation/verification.json)、[方案评审](evidence/continuation/review-proposals.json)、[UI复核](evidence/continuation/review-ui.json)。']
w('README.md','\n'.join(lines))
print('Rendered overview, corrections, source and device records; priorities',dict(PC))
