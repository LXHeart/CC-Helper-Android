# CC Helper（Android）全项目梳理：业务 / 代码 / 样式

## 一、结论

已核实 72 条（高 26、中 38、低 8；业务 26、代码 30、样式 16）；另有未复现 1 条、已有定论 1 条、未复核 0 条、筛选时剔除 72 条。

基线面健康：flutter analyze 0 问题、1092 个单测/组件测试与 1051 条小程序回归全绿、设计令牌差异 0，现有回归网足以承接修复；但 dart format 检查 240/270 个文件不合标准，裸色守卫因注释 #738 误报红且未列入批 9 交付门。72 条已核实发现中 25 条高严重度，集中在四类：对话记账与提醒管线的静默丢失、数据中心表单单位/模式往返算错、存储层纪律被上层绕过、门面动作/文案与实际行为相悖。最值得现在做的是 now 里 19 项低成本正确性修复（记账落库、提醒指挥器、存储纪律、对话交互语义、守卫复绿），约 1~2 个批次可完成。next 先做候选卡动作、取消完成语义、mutate 队列内写、编辑物品重置提醒态四项中成本项，以及需要你裁定的待办提醒默认/继承/撤销窗口口径三处与待办总开关「补实现或改登记」二选一。真机验收前完成版本提版、真机附因子承接与需求文档折入；批 9 未提交状态（已有定论、不入路线）由你裁定是否本地 commit 留底。

## 二、工程基线（脚本实际运行的命令与结果）

| 检查项 | 命令 | 结果 |
| --- | --- | --- |
| 重型任务预检 | pgrep -fl <flutter/gradle/模拟器进程> | 未发现其他重型任务 |
| 设计令牌核对 | dart cc_helper_app/tool/check_tokens.dart --json | 差异 0 处（退出码 0） |
| 裸色值扫描 | dart cc_helper_app/tool/scan_bare_colors.dart --json | 1 处：lib/notify/todo_alarm_bridge.dart:322（#738）（退出码 1） |
| 格式一致性（只读检查） | dart format --output=none --set-exit-if-changed cc_helper_app/lib cc_helper_app/test cc_helper_app/integration_test | 240 / 270 个文件与标准格式不一致（退出码 1） |
| 小程序侧测试 | npm test（node --test miniprogram/tests） | 1051 通过 / 0 失败（共 1051 条，退出码 0） |
| 静态检查 | flutter analyze --no-pub cc_helper_app | 0 个问题（退出码 0） |
| 全量测试 | env -C cc_helper_app flutter test --no-pub --reporter=expanded（即工程目录内的 flutter test） | 1092 通过 / 0 失败 / 0 跳过（退出码 0） |

## 三、建议的优化顺序

### 现在就做
- **把执行器/记账工具的「同一笔生意」判据改为含解析后分类、收支方向与备注的 businessKey（可选在 schema 加 ordinal），同步更新旧 TOOL-AC-06 注释与钉死测试，补同额两笔回归用例。**（同句同额第二笔被静默丢弃并复述误导文案，直接违背 AD-017 逐笔落库裁定，不修则核心记账数据不可信。；工作量 中；对应 B02-1、C01-2）
- **抽出 add/update 共用的「文本/数值→整数分」解析，改用与表单一致的 1e-9 容差口径（或复用 core_logic 的 ledgerParseAmount），补 1.15/19.99 回归用例。**（浮点乘法把 1.15、19.99 等合法两位小数误判拒绝，主路径功能被卡且 add/update 口径不一致，修复成本低。；工作量 小；对应 B02-3、C02-4）
- **TodoCommands.edit 对 patch 合并结果补 todoValidateTask 同款校验（标题非空、重复需到期日、非法整次拒绝），DC 表单 todo 分支补标题必填就地校验，并加空标题拒绝的组件测试。**（一个空标题会让下次 loadState 把整库判 corrupted，待办列表、对话工具、提醒引擎全部不可读写，堵一个校验点避免整库故障。；工作量 小；对应 B03-1）
- **OutboundGuard 断言①按注册面收窄到 countOnly 工具集（或仅约束 notes.query），放行 notes 写类全量回填并续跑，补守卫放行测试。**（白名单误伤使 LLM 路径记笔记在已落库后必被终止且重试同败，笔记新域写功能完全不可用。；工作量 小；对应 C01-1）
- **存储纪律回补批：对话历史 append 遇坏档记 lastError 并跳过落盘不重写；alerts 预览趟改在深拷贝上跑并补镜像测试；密钥/journal 的 .tmp 补进两份备份排除规则并在 remove/clearAll 时顺带清理。**（三处同属存储纪律被绕过：坏档被覆盖丢可抢救数据、预览污染真库致落盘失败后提醒永久吞掉、明文 key tmp 可在写入窗口被系统备份带走。；工作量 中；对应 C01-3、C05-1、C06-3）
- **ReminderCommander 账桥一致性：syncTask 的 unplanned 分支对仍在可发布窗内的 scheduled/deferred 活账不降级不撤桥（迟发留给对账器），恢复来源 rearm 强制重发 bridge.schedule（同 id 幂等覆盖），补窗内迟发与 boot 重排回归测试。**（任意待办写入和重启/强停两条路都会静默取消已建立的提醒周期，提醒丢失零感知，两处修的是同一不变量、可共用一套种子测试。；工作量 中；对应 B04-5、C07-2、C07-1）
- **对账 republish 发布前补 isWithinDndAt 判定：落窗则保持 consumed+publishFailed 不改账，并排一条 08:05（或窗尾）顺延 alarm 届时再投。**（补投路径目前绕过主发布门免打扰关，可在 22:00–08:00 直接推送，违背 U10/U18 并直接吵醒用户，半天量级。；工作量 小；对应 B04-2）
- **_matchesOutOfScope 加让位条件：句中同时命中记账动作词与金额数字时不判范围外、交记账路径，补「买基金花了五百块→ledger.add」用例。**（「基金/股票」词使规则模式记账句被礼貌拒绝为行情话题，规则兜底路径的主功能直接失效。；工作量 小；对应 C05-3）
- **体重编辑表单单位统一同源：编辑模式标签、回填、保存三处取同一单位（被编辑记录单位或列表显示单位二选一），补「单位不同编辑往返克数不变」组件测试。**（按记录单位回填却按显示单位保存，单位错位的旧记录一编辑即静默翻倍（67500g→135000g），属直接数据损坏。；工作量 小；对应 B02-2、C08-1）
- **_saveExpiry 的 productionDate 处理与其他组对称对齐（统一保留或统一置空），_dateModeOf 优先判 directExpiryDate，保存前提示将被清除的隐藏组，补「改模式→重开表单→原样保存」测试；是否支持多组并存另行设计裁定。**（模式切走残留使重开表单误判回旧模式、看不到已存直填到期日，无关编辑还会静默清掉对话侧多组记录，均为静默数据丢失。；工作量 小；对应 S03-4、C08-2）
- **把 DC 表单 openUnit 选项与 expiry.add schema 的 openLifeUnit enum 收敛为 m/d，存量 'y' 数据按导入容错口径（按月解释）并在详情如实标注。**（单位 'y' 展示层按加年、提醒引擎按加月，同一物品两条到期日相差约 11 个月，提醒大幅提前触发。；工作量 小；对应 B01-2）
- **weight.add/update 改走 core_logic 的 weightToGrams+weightNormalizeInput（仅输入超 1 位小数才取整并出披露行，斤/磅按 B1.3 取到克），weight.stats 的 MA7 与较上次改读全部记录（消费 weightMa7/weightCanonicalOrder），补跨窗口边界用例。**（一律四舍五入到 0.1kg 使斤/磅存储值偏离钉死换算（148 磅存 67100g 应为 67132g），MA7 按窗口内计算与 PRD「全部记录」口径和 L1 权威值不一致。；工作量 小；对应 B02-4、C05-2）
- **kit L1 桥接对齐批：删 to_date 的 unit:'s' 硬传改按 L1 位数规则解析并在 note 披露单位；进制校验改 devRadixBases 支持集、_intArg 解析失败返回错误不静默折缺省；random_pick 改走 kitPrepareCandidates（超 20 在 note 披露）并给结果卡加「换一个」动作或如实披露重抽不保证换得掉。**（同一桥接层三处偏离 L1 权威：毫秒时间戳算错日期还声称成功、进制 3 报误导文案、重复候选权重更高且裁剪不披露，均在同一文件内顺手修。；工作量 小；对应 B06-1、C04-2、B06-2）
- **对话页交互语义批：清空历史成功后同步清空待确认单登记；空流引导按 key 可用性分态出文案；降级横幅「重试」改为真实连通性探测或定位最近失败消息；habit 撤销按模块映射 habit.uncheck；notes/habits「查看」深链直达详情。**（清空历史后已消失的确认问句仍可被「确认」执行不可逆操作，另有重试、撤销等多个死按钮与状态相悖引导；各项都是小改动，合并一批处理。；工作量 中；对应 B05-6、B05-3、C03-4、B05-2、S05-5、C03-2、S05-1）
- **清空/备份/隐私门面语义对齐裁定口径：_finishCleared 原样保留 weightSettings；清空全部确认框「不会被清掉」补「设置与偏好」行；导出说明与 sheet 补「不含对话历史」；隐私与关于组补语音/笔记/widget 披露句；补 J12 断言钉住单位/目标跨清空保留。**（声称保留偏好却把体重单位/身高/目标重置、导出漏说不含对话历史、隐私披露落后已确认出网面，均直接误导用户对不可逆操作的判断。；工作量 小；对应 C06-2、S05-8、B07-4、S04-6、B07-3）
- **载入失败态如实化：设置页 _load 的 catch rethrow 或按 loadError 先渲染 _buildFailure；编辑载入失败改渲染 DataCenterErrorState（无字段、无保存条，重试重载）或失败路径先 _snapshot 固定空基线。**（存储降级时设置页整页伪装成默认值、编辑失败页返回必弹脏稿保护框，降级态在误导用户操作。；工作量 小；对应 C09-1、C08-3）
- **修裸色扫描正则（3 位命中要求含 a-f 字母）或改写 #738 注释复绿，把两个守卫脚本加回 RESULTS 门表与 cc_helper_app README 常用命令区，每片检查点重跑。**（关键守卫红态且缺席批 9 交付门，令牌纪律失去机器兜底，偏差只能等下次全量梳理才被发现。；工作量 小；对应 C12-2）
- **把身高（50–250 整数厘米）与目标体重（10.0–500.0 公斤）闭集校验下沉为共享校验函数，设置页两个输入框复用并沿用工具失败文案。**（同一非法输入两入口一败一成，越界身高还会进 BMI 计算产出荒谬结果。；工作量 小；对应 B07-2）
- **样式规格批：showStrongConfirm 按规格套标题 17/700、范围正文 13、不可逆行 --danger；对话顶栏品牌字补 serif 栈与下缘 --line；result_card 圆角统一走 tokens.radius（6dp 收敛到 r-xs）；今日简报改 2×2 四块默认全显；深色未读角标改 danger-bg 底＋danger 字＋line-danger 描边。**（均为设计规格已定的小偏差（含深色角标白字对比度仅约 2.55:1），集中一批低风险改完。；工作量 小；对应 S01-1、S01-2、S01-5、S02-3、S02-4）

### 排进下一批
- **候选卡 payload 携带发起工具 id 与原始参数，onSelectCandidate 按 originToolId+选中 id 统一重放原工具（删除类自然落入既有确认门），todo/notes/habits 未接模块先把「确定」置灰并提示。**（更新/先别提醒/恢复类候选点「确定」一律发起删除、未接模块则完全无响应，想改的记录会被删掉；跨六模块改动需单独批次。；工作量 中；对应 B05-1、C03-1）
- **TodoCommands 新增 uncomplete(taskId)（包 L1 todoUncompleteTask，仅回退本条），DC「取消完成」与聊天「取消完成」意图改走它，undoComplete 保留给窗口内整体回滚，同步改掉与行为相反的成功文案。**（「取消完成」实际删除已生成的下一期而文案声称不回收，行为与需求相反；需新增命令并接通 DC/聊天两入口。；工作量 中；对应 C02-1）
- **把 clearCompletedTodos/complete/undo 的写回移进 mutate 队列内 fn，基于出队时权威读数计算 next，removed 从返回结果统计。**（队列外读后整包写回会静默回退在途 todo 写（如通知认领写），属丢更新风险，需连同并发测试一起改。；工作量 中；对应 C06-1）
- **expiry.update 在落库事务里当 effectiveExpiryDate 变化时同步清空 alerted 位与 ackAt/handledAt（复用 alert_bits 撤位口），仓储层改就地修改、避免经无 alerted 字段的 ExpiryRecord 中转。**（改期后旧档位与处理状态残留会吞掉本应重走的提醒，违反 PRD §7.4；涉及仓储层结构调整，需单独批次。；工作量 中；对应 B01-1）
- **expiry.add/update 落库前补 §6.4 校验：生产/开封日期晚于今天追问不落库；update 组不完整（有日期无期限或反之）按 TOOL-AC-07 追问缺失项不落半组；expiry_rules statusOf 补「到期年份 >9999 → invalid」判据。**（对话可存入错误年份与被到期计算静默忽略的半组，用户改的日期不生效；需与 DC 表单同一套校验，单独批次。；工作量 中；对应 B01-3）
- **先请你裁定三处口径再实现：未显式配置提醒的新任务是否按全局默认排程（或标签如实改「不会提醒」）；重复待办下一期的提醒继承口径；完成撤销窗口口径（有限窗＋超窗拒绝且只回退本条）。**（三处都是无文档定格的实现选择且与界面文案相悖（标签称「跟随全局默认」实际永不排程），口径需主理人拍板后才能改代码与文案。；工作量 中；对应 B04-1、B03-2、B08-3）
- **待办提醒总开关二选一并落账：补实现「待办到期提醒」开关＋「待办默认提醒时机」行并接入发布门与设置读取，同时把「到期提醒」行改标「物品到期提醒」；或不实现则把 AUX-AC-19 在 AC-MATRIX/RESULTS 如实改记未落码。**（AC 矩阵登记了交付构建里不存在的开关验收口径，实机验收者会照矩阵找不到开关；补实现约 1 天或改登记需先裁定。；工作量 中；对应 S04-1、S05-4、B04-3）
- **把小程序 ALIASES 24 条称呼别名逐条照搬为 kinship_data.dart 的 kinTermAliases，工具入参先查表、命中经 kinChainOfTerm 展开原子链走 kinResolve，补「姥爷」「伯伯」金样本与走查用例。**（常用称呼只会得到「不认识」；两个 L1 函数已有金样本钉住、移植量小，但属新词表数据批次。；工作量 小；对应 C04-1）
- **把 kit 六基础族工具级测试的 ctx 统一换挂 L1KitService（生产绑定），给 TransitionalKitService 文件头补「仅限自身单测、不得用于生产/新测试」声明，并覆盖时间戳/进制等桥接行为断言。**（生产适配层（货币拒绝、单位映射、时间戳调用、全部文案）零工具级测试护住；now 修完桥接后需专门测试迁移批兜底。；工作量 中；对应 B06-3、C11-1）
- **widget 原生批：冷启动深链改「只暂存等 Dart 取」或加 dartReady 握手；onDisabled 先查六个 provider 的 appWidgetIds 全空才 invalidate 投影；页脚 formatMillis 改含日期格式；冷启动深链并入 NR 真机清单。**（冷启动点 widget 深链落空、移除一类 widget 最后一个实例会把其余类打回占位、陈旧页脚易读成当天；需 Android 构建与模拟器/真机验证批。；工作量 中；对应 C10-2、C10-3、S04-4）
- **NR-11 追加两步：覆盖安装后清空全部→冷启动核对六类清空与偏好保留、升级前在栏 todo 子通知升级后对账收敛；其余无承接附因子项在 §十二 显式标注「本轮不验、留后续批次」。**（D-B8-02 已是组件层过、真机翻车的先例，六类清空目前仅组件层证据，不补承接行则验收范围悬空。；工作量 小；对应 B08-1）
- **真机验收前按发布节奏提版 pubspec versionName/versionCode（如 0.2.0+9），同步更新 REAL-DEVICE-MATRIX 与 DELIVERY 的 badging 记载。**（九批共用 0.1.0+1 导致构建无法以版本区分、NR-11 覆盖升级无法演练真实版本递增语义，须在实机验收前完成。；工作量 小；对应 C12-7）
- **按 §16.4 修订索引做一次折入 pass：proactive §3/§4/PRO-AC-11、aux-ui 数据组六行与六类可写、overview §3.2、agent-chat §6 补笔记出网口径、open-questions OQ-11 改判注明，五份文档头部版本行一并升版。**（五份需求域文档仍载与 AD-018/019/024 相反的旧口径，B04-3 即照错口径验收的实际危害，需专门文档批次。；工作量 中；对应 B08-4）
- **物品详情补「先别提醒/恢复提醒」「标记已处理/恢复管理」切换钮（走 PersistedExpiryRepository.update 既有 ackAt/handledAt，handle 沿对话口径带后果说明确认），列表补「已处理」chip 与行值状态；分类增改删沿 F-04 另立入口。**（已处理/先别提醒物品在数据中心无任何管理入口且混在主列表，属功能缺口需单独批次（状态操作＋筛选约 1~2 天，分类另计）。；工作量 中；对应 S03-1）

### 可排期或先观察
- **把 S4 发布门的计划计算（基础点→DND 顺延→资格状态）抽成可供 UI 调用的纯读函数：表单在截止/提醒变化后展示同源三行预览，详情「提醒」字段下展开同源预览，文案沿 §4.7 状态表。**（提醒是否会真正建立用户目前无法提前看到；属可用性透明化增强，先抽函数再观察收益。；工作量 中；对应 S03-2）
- **把回到最新浮钮从 Stack 覆盖层改为消息流与 ChatComposer 之间的固定停靠带（可见时占 40+12dp，right 12→16）；若坚持覆盖形态则按 §2.7 做纵向避让并预留 52dp 尾部净空。**（落实 AD-028 用户确认门选定的位移避让、消除浮钮压住卡头胶囊；属 UI 重构、收益有限，随样式批观察。；工作量 中；对应 S02-1）
- **手写解码器严格化对齐权威：\u 仅按 ^[0-9a-fA-F]{4}$ 校验后解析，devUtf8String 增加最短编码长度校验（或仅 URL 解码路径用严格变体），从 Node 补对应金样本。**（畸形输入（\u+123、%C0%80）与 V8 权威解分歧且 position 丢失，低频路径、收益需观察。；工作量 小；对应 C04-4）
- **模块级清空成功后去掉整页 reload，清空全部成功用 _load 结果直接赋 AsyncValue.data 跳过 loading 态。**（纯体验打磨（整页加载闪屏），不影响功能。；工作量 小；对应 C09-4）
- **根 README 顶部补当前主线段（主线=cc_helper_app Flutter/Android，miniprogram/ 保留为业务规则权威与 npm test 回归源），package.json description 与 cc_helper_app README 现状表同步到批 9 交付态。**（仓库门面缺失当前主线误导新读者，不影响运行行为。；工作量 小；对应 C12-4）

## 四、跨模块的共性问题

- **门面动作/文案与实际行为相悖**：同一原因——UI 状态与文案未随实现语义同步——出现在候选卡「确定」、降级重试钮、空流引导、习惯撤销、「查看」入口、去重卡片、取消完成、提醒标签与清空/导出/隐私文案。（对应 B05-1、C03-1、B05-2、S05-5、B05-3、C03-4、C03-2、S05-1、B02-1、C01-2、C02-1、B04-1、C06-2、S05-8、B07-4、S04-6、B07-3）
- **工具层自实现权威规则，逐处漂移**：同一原因——Dart 工具/桥接层不复用 core_logic/L1 已移植且有金样本钉住的函数——导致小数容差、单位换算、MA7 口径、时间戳位数、进制集合、随机候选、亲属别名各处口径分叉，且工具级测试钉在过渡实现上。（对应 B02-3、C02-4、B02-4、C05-2、B06-1、C04-2、B06-2、C04-1、B06-3、C11-1）
- **提醒管线多写路状态分叉**：同一原因——commander/对账器/工具入口各自改提醒账态而未共享不变量——表现为任意写入降级终局、boot 幂等短路不重建桥、补投绕过免打扰、编辑不重置提醒位、重复生成不继承提醒、null 语义与标签相悖。（对应 B04-5、C07-2、C07-1、B04-2、B01-1、B03-2、B04-1）
- **数据中心表单往返状态不同源**：同一原因——module_form_page 的回填、模式判定与失败路径各取一套状态来源（记录单位 vs 显示单位、残留组 vs 当前模式、载入失败 vs 空基线）——产生数值算错、字段隐藏与假表单。（对应 B02-2、C08-1、S03-4、C08-2、C08-3）
- **存储层既定纪律被上层调用绕过**：同一原因——存储层已立的纪律（坏档留底、写队列内权威读、原子写 tmp 管理、预览不污染真库）被对话历史、alerts 预览、TodoStore 调用方与备份规则各自绕开。（对应 C06-1、C01-3、C05-1、C06-3）
- **原生 widget 共享状态与生命周期交接缺口**：同一原因——原生与 Dart 两侧的时序握手和共享投影资源归属校验缺失——出现在冷启动深链推送时机、onDisabled 误删共享投影文件与页脚时间戳格式。（对应 C10-2、C10-3、S04-4）

## 五、已核实的问题（按严重度、维度排列）

### 业务

### B01-1｜编辑物品不清空 alerted/ackAt/handledAt，改期后旧档位吞提醒（高·缺陷·已核实）
- 位置：cc_helper_app/lib/agent/tools/expiry_tools.dart:534-537（update 仅 cancelScheduledFor）；cc_helper_app/lib/agent/persisted_data.dart:600-638、850-860（_toItem 原样保留 alerted）
- 问题：expiry.update 改日期组后只取消「未到达的准点预排」，不重置提醒状态：已由扫描置位的 alerted 位、先别提醒的 ackAt、已处理的 handledAt 全部原样保留（ExpiryRecord 甚至没有 alerted 字段，工具层无从重置）。PRD §7.4 明确要求编辑改期后「同时清空 alerted、ackAt 与 handledAt，档位与状态都需要重新走」。
- 证据：docs/requirements/expiry/prd.md:832（§7.4 编辑清空规则）与 :705（§7.1 ackAt「到期日被编辑改动时清空」）；expiry_tools.dart:535-537 只调 cancelScheduledFor；alert_orchestrator.dart:343-358 该函数只清「预排台账里、到达日≥今天」的档位，扫描置位的 alerted 位不动；alerts.dart:82-90 silenced（ackAt 非空）物品只置位不提醒。后果：先别提醒过的物品改期后全程静默；已过 T7/3/1 档的物品…
- 建议：在 expiry.update 落库事务里，当三组日期/期限发生变化（effectiveExpiryDate 变化）时同步清空该物品的 alerted 位与 ackAt/handledAt（照 PRD §7.4；可复用 alert_bits.dart 的撤位口），并在仓储层就地改原对象而非经无 alerted 字段的 ExpiryRecord 中转。（工作量：中）
- 复核：逐点亲读核实全部成立：①expiry_tools.dart:534-537 确认 expiry.update 落库后只调 cancelScheduledFor(saved.id)，copyWith（domain_models.dart:183-216）未传 ack/handled 参数即原值保留；②persisted_data.dart:600-638 确认 update 落库以 _toItem(current) 从库拷贝原对象再覆盖…

### B01-2｜开封后期限可选「年」，展示按年、提醒引擎按月，同一物品两条到期日（高·缺陷·已核实）
- 位置：cc_helper_app/lib/data_center/module_form_page.dart:1181-1187（openUnit 选项含 ('y','年')）；cc_helper_app/lib/agent/tools/expiry_tools.dart:200-206（schema enum 允许 y）
- 问题：两条录入路径都允许把开封后期限单位存成 'y'，但展示层（agent/expiry_rules.dart）按「加年」算、提醒引擎（core_logic 移植层）按「加月」算：同一件物品数据中心显示的到期日与提醒/通知实际触发的到期日相差约 11 个月，提醒会大幅提前。
- 证据：agent/expiry_rules.dart:46-50 走 addShelfLife(base, openLifeValue, 'y')=addYears；core_logic/core/core.dart:291-305 coreOpenExpiryOf 仅认 'd'（天），其余一律 coreCalcOpenExpiry=加月（注释明示「仅支持月」）；docs/requirements/expiry/prd.md:701（§7.1 openUnit 行：「`m` 月 / `d` 天」）与 miniprogram/pages/add/index.w…
- 建议：把数据中心表单 openUnit 选项与 expiry.add schema 的 openLifeUnit enum 收敛为 m/d（与 PRD §7.1、L1 口径一致）；对已落盘的 'y' 数据按导入容错口径处理（如按月解释并在详情如实标注），避免存量物品两套到期日。（工作量：小）
- 复核：逐点核实成立：数据中心表单 openUnit 选项含 ('y','年')（module_form_page.dart:1186，经 :526 原样存入记录）；agent expiry.add schema openLifeUnit enum 允许 y 且 :237/:287 无归一；persisted_data.dart:583 原样落盘。显示层 expiry_rules.dart:49→date_utils.dart:85-86 对…

### B01-3｜对话录入缺 §6.4 校验：生产/开封日期可晚于今天、update 可落「半组」（高·缺陷·已核实）
- 位置：cc_helper_app/lib/agent/tools/expiry_tools.dart:229-264（expiry.add 无 ≤今天 校验）、516-526（update 只给生产日期不给保质期即落库）
- 问题：expiry.add 不校验生产/开封日期是否晚于今天（用户说错年份照存）；expiry.update 在原物品没有保质期（直填/开封组录入）时只给 productionDate 会落出「有日期无期限」的半组，该组被到期计算静默忽略，用户改的日期不生效。agent-tools.md §3 明确要求「校验全按 §6.4（…生产/开封日期 ≤ 今天…）」，batch9 §9.3 要求两入口同一套校验——数据中心表单有半组拦截与校验，对话路径没有。
- 证据：docs/android/requirements/agent-tools.md:46（校验要求，同条还要求「到期日年份 >9999 落日期无效口径照旧」——agent/expiry_rules.dart:98-113 无年份上限判据，而 core_logic/core/core.dart:966-969 有，用户设 9999 年保质期时统计显示「时间充足」、提醒层落 invalid 永不提醒）；docs/requirements/expiry/prd.md §6.4 表（生产日期/开封日期「≤ 今天」）与 §7.1 组约束「禁止半组」（:736-74…
- 建议：expiry.add/update 在落库前补两条校验：①生产/开封日期 > 今天 → 追问确认而非落库（沿用 §6.4 文案口径）；②update 后组不完整（有日期无期限或反之）→ 按 TOOL-AC-07 追问缺失项，不落半组；同时给 expiry_rules 的 statusOf 补「到期日年份 >9999 → invalid」判据，与 agent-tools.md:46 对齐。（工作量：中）
- 复核：逐条亲读核实全部成立：expiry_tools.dart:229-264 的 expiry.add 只有名称/组完整追问/至少一组/期限1-9999 校验，_dateArg→resolveDateArg（date_arg.dart:56-65）只解析不拒未来日期，生产/开封日期>今天照存（批6 RESULTS.md:81 测试造数用未来生产日期2026-12-06被照存，属旁证）；update（:520-526）在原物品无保质期时只给…

### B02-1｜执行器同笔去重沿旧 O13 口径，同金额多笔只落第一笔，违背 AD-017（高·缺陷·已核实）
- 位置：cc_helper_app/lib/agent/tool_executor.dart:141-151
- 问题：AD-017 已定「一句多笔记账=逐笔落库＋逐笔说明、不丢弃任何一笔」，但执行器对写类工具做「同作用域同工具同笔生意→复述不落库」的去重，其 isSameBusiness 只比金额和日期（分类、收支方向、备注都不比）。同一句「午饭 20 咖啡 20」「红包 500 午饭花 500」中第二笔会被静默丢弃，并复述卡片「同一条消息里已经记过一笔了」，与 AD-017 直接冲突；代码注释与测试仍引用已被推翻的旧 TOOL-AC-06「多笔只取第一笔」。
- 证据：tool_executor.dart:142 注释「TOOL-AC-06「多笔只取第一笔」的执行层兜底」+ :143-151 去重逻辑；ledger_tools.dart:389-398 isSameBusiness 仅比 amountCents 与 date；测试把该行为钉死在 test/agent/tool_executor_test.dart:223-246（「同一笔钱但分类措辞不同→仍不重复落库」）；用户裁定见 docs/android/requirements/agent-tools.md:60（ledger.add 行「多笔语句逐笔落库并逐…
- 建议：把 tool_executor ② 的「同一笔生意」判定改为复用含解析后分类/收支的 businessKey（或在 LedgerAddTool.isSameBusiness 中加入解析后分类 id、direction 与备注比对），保留跨规则/LLM 路径的重试消解；同步更新 tool_executor.dart:142 旧注释与 tool_executor_test.dart:223 的钉死用例，补「同消息同金额两笔均落库」的用例。（工作量：中）
- 复核：逐项实读核实：tool_executor.dart:141-151 确有②同笔生意去重且 :142 注释仍引旧 TOOL-AC-06「多笔只取第一笔」；ledger_tools.dart:389-398 isSameBusiness 仅比金额与日期；agent_loop.dart:88-96 证实同消息多笔调用共享同一 message scope，第一笔落库（tool_executor.dart:207-215）后第二笔即被拦，复述文…

### B02-2｜数据中心体重编辑表单单位错位：按记录单位回填却按显示单位保存，可把数值改错（高·缺陷·已核实）
- 位置：cc_helper_app/lib/data_center/module_form_page.dart:629-650
- 问题：编辑体重记录时表单按「该记录自身单位」换算回填（record.unit），但字段标签和保存换算都用「设置显示单位」（weightDisplayUnitProvider）。当两者不同（如语音记的「135 斤」记录、显示单位为公斤）时，打开编辑页数值显示 135.0 却标着「公斤」，直接保存即把 67500 g 改成 135000 g，静默翻倍。违反 weight PRD B1.7「编辑既有记录时表单单位取该记录自身存储单位」与批 9 §9.3「两入口同一套校验」（对话工具 weight.update 正确沿用 record.unit）。
- 证据：module_form_page.dart:257-259（回填用 weightFromGrams(record.grams, record.unit)）、:631-634（保存用 weightDisplayUnitProvider 的显示单位换算）、:1299-1305（标签用显示单位）；data_center_controller.dart:458-470 证实该 provider 读的是 weightSettings.unit；规则依据 docs/requirements/weight/prd.md:88（B1.7）与 batch9-draft/…
- 建议：编辑模式下表单单位改取被编辑记录的 unit（标签、回填、保存三处同源），仅新增时用显示单位；或最低成本先在保存前校验「回填值×显示单位换算后 ≠ 原克数即拒绝」。（工作量：小）
- 复核：亲自读取全部所指位置：module_form_page.dart:257-259 回填确用 record.unit；:631-634 保存确用 weightDisplayUnitProvider 换算且 :641 把 entry.unit 覆盖为显示单位、:642 置 edited；:1300-1305 标签确用显示单位，表单仅 value/date/note 三字段无单位选择器；data_center_controller.dart…

### B02-3｜对话记账金额两位小数被浮点误判拒绝，与数据中心表单判定不一致（高·缺陷·已核实）
- 位置：cc_helper_app/lib/agent/tools/ledger_tools.dart:255-258
- 问题：ledger.add 用 (amount×100).round() != (amount×100).floorToDouble() 判「超过两位小数」，但浮点乘法会让部分合法两位小数落在整数下方一点（如 1.15×100=114.99999999999999、19.99×100=1998.9999999999998），被判「金额最多两位小数」拒绝落库——用户明明只说了两位小数。数据中心表单对同一输入用 1e-9 容差判定、可正常保存，同一句话两入口一拒一收，违背 B1.4 且与 AUX-AC-31「两入口同因失败」不一致。现有测试只用 35.0/12.0 等整数，未覆盖此场景。
- 证据：ledger_tools.dart:251-258（cents=(amountValue*100).round()；hasFraction 用 round!=floorToDouble）；module_form_page.dart:429-432 用 (scaled-rounded).abs()>1e-9 容差判定同一金额；规则依据 docs/requirements/ledger/prd.md:129（B1.4 非法输入才反馈）与 B1.3（两位小数合法）；core_logic/ledger/ledger.dart:102-146 已有全程整数的 l…
- 建议：工具层改为与表单一致的容差判定（|scaled−rounded|≤1e-9 即视为两位小数），或直接复用 core_logic 的 ledgerParseAmount 做整数分解析；补 1.15/19.99 的回归用例。（工作量：小）
- 复核：逐处核实：ledger_tools.dart:251-258 确用 round!=floorToDouble 无容差判两位小数并 _fail；module_form_page.dart:429-431 确用 |scaled−rounded|≤1e-9 容差且 :541 正常落库，两入口一拒一收；prd.md:127-129 B1.2/B1.3/B1.4 确认两位小数合法、仅非法输入才反馈；core_logic/ledger/ledge…

### B03-1｜数据中心编辑待办可落空标题，下次读取整库判损坏、全部待办不可读写（高·缺陷·已核实）
- 位置：cc_helper_app/lib/agent/commands/todo_commands.dart:140（edit 无 add 同款校验）；触发入口 cc_helper_app/lib/data_center/module_form_page.dart:399
- 问题：DC 表单 _prevalidate 的 todo 分支不校验标题非空（expiry 分支有校验），TodoCommands.edit 也不调 todoValidateTask（add 调），todoEditTask 把空标题落库；下次 loadState 迁移丢掉空标题条目、条数不一致即整库判 corrupted——待办列表、对话工具、提醒引擎全部读取失败且 mutate 拒写，等于全部待办不可用。同路径下「重复=每周＋清空到期日」还会被静默改成不重复，而新增路径以 repeat_need_due 拒绝。
- 证据：module_form_page.dart:365-411（todo 分支仅校验 dueTime/自定义提醒，无标题检查；:369 expiry 有 name.isEmpty）、:580-591 直接 commands.edit；todo_commands.dart:140-149 仅校验 dueTime/reminder 形状（对比 :107 add 调 todoValidateTask）；core_logic/todo/todo.dart:532-534（patch 空标题落 ''）与 :569-572（repeat 静默清空）；storage_s…
- 建议：在 TodoCommands.edit 对「patch 合并后的结果」补 todoValidateTask 同款校验（标题非空、重复需到期日，非法整次拒绝，dc_writes.dart:98-105 已有对应文案码），并在 DC 表单 todo 分支补「标题必填」就地校验；另补一条编辑空标题拒绝的组件测试。（工作量：小）
- 复核：逐点亲读核实，链条全部成立：① module_form_page.dart:365-411 中 expiry 分支有 name.isEmpty（:368-369），todo 分支（:399-411）只校验 dueTime→due 与自定义提醒，无标题检查，且表单字段标注「标题（必填，1–50 字）」（:1232）但无强制；_saveTodo 编辑路径 :580-590 直接 commands.edit 传 trim 后可为空的 tit…

### B04-1｜新建待办默认不产生提醒，卡片/详情却显示「跟随全局默认」，与实际相反（高·缺陷·已核实）
- 位置：cc_helper_app/lib/agent/tools/todo_tools.dart:39-40；cc_helper_app/lib/data_center/data_center_controller.dart:597-598；cc_helper_app/lib/notify/reminder_planner.dart:307-315
- 问题：reminder=null（未配置）在 planner 里是 state='none' 永不排程，但聊天卡 todoReminderLabel(null) 显示「默认（跟随全局设置）」、详情页 reminderLabel(null) 显示「跟随全局默认（未单独配置）」；数据中心新建表单默认选 'inherit'（落 null），聊天 todo.add 未传 reminderMode 也落 null 且 system prompt 无任何提醒默认指引——用户看到的文案暗示会按全局默认提醒，实际一条提醒都不会建。
- 证据：reminder_planner.dart:307-315（config==null→state 'none'）；module_form_page.dart:164-167（新建种子 reminderMode='inherit'）、:594 注释（inherit→null）；todo_tools.dart:434-435（无 reminderMode→null）、:323（卡片只展示 todoReminderLabel）；提醒计划态在命令层已随 CommandOutcome 返回（todo_commands.dart:132 'plan'），但全 li…
- 建议：请用户先裁定「未显式配置提醒的新任务是否按 U6 默认建档排程」：若是，把表单默认/工具缺省改为 mode:'default'（或在 planner 对新建任务把 null 按全局默认现算，保留迁移 null 的零追发需另加来源标记）；若维持 null=不提醒，则两处标签改为如实的「未单独配置（不会提醒）」并让结果卡/详情展示命令层已返回的 plan 状态。工作量：中（2~3 天，含标签与状态接线）。（工作量：中）
- 复核：逐点重读全部证据位置，现状与发现一致：①reminder_planner.dart:307-315 config==null→state 'none'（:298 注释自证该语义是给「迁移记录零追发」设计的），reminder_commander.dart:229-238 对 none+null 走 'notConfigured' 撤桥不建账，端到端确认一条提醒都不会建；而显式 mode:'default' 经 _effectiveMo…

### B04-2｜对账补投路径绕过发布门免打扰关，可在 22:00–08:00 内直接出通知（高·缺陷·已核实）
- 位置：cc_helper_app/lib/notify/recovery_reconciler.dart:392-408；对照 cc_helper_app/lib/notify/publish_gate.dart:156-165
- 问题：decideRecovery 的 republish 分支只查有效窗与 canNotify，_reconcileTask 里直接调 publisher.publish，不查 DND；而主发布门第 6 关要求落免打扰窗必须挂起顺延。场景：21:58 门内认领后发布失败（或认领与发布间崩溃），用户 22:05 打开应用/写入待办触发对账 → 补投在免打扰窗内直接发布，违背 U10/U18「所有落窗提醒挂起至随后 08:05、不能绕过免打扰」。
- 证据：recovery_reconciler.dart:149-161（consumed+publishFailed 且 isPublishableAt 即 republish，无 DND 判定）、:395-402（直接 _deps.publisher.publish）；publish_gate.dart:157-165（门 6 isWithinDndAt→defer）；触发源含 appStart/todo 变更（reminder_engine.dart:101-105、86-91），不限于 08:05 扫描点。S4 已登记的「补投一次仅进程内收敛」是另一问…
- 建议：republish 执行前补 isWithinDndAt 判定：落窗则不改账为 skipped，而是保持 consumed+publishFailed 并排一条 08:05（或窗尾）顺延 alarm，届时再投一次（复用既有顺延排程路径）。工作量：小（半天内）。（工作量：小）
- 复核：亲自读了发现引用的全部位置，现状确如描述：recovery_reconciler.dart:149-161 consumed+publishFailed 分支仅查 isPublishableAt/retryAttempted 即返回 republish、:392-408 执行体仅查 canNotify（todo_reminder_publisher.dart:395/408，权限检查，无 DND）后直接 publisher.publi…

### B04-5｜任意待办写入触发 syncAll，把已建立未消费周期降级为终局 unplanned，丢掉窗内迟发资格（高·一致性·已核实）
- 位置：cc_helper_app/lib/notify/reminder_commander.dart:240-255；cc_helper_app/lib/notify/recovery_reconciler.dart:144-146
- 问题：任何 todo 变更都全量重排；某任务基础点已过但仍在有效窗的活账（scheduled/deferred）会被 plan='unplanned' 分支直接撤桥并写终局 unplanned，此后对账按 terminal:unplanned 不再迟发——「已建立周期 OS 迟发可恢复」的资格被一次无关写入静默销毁。commander 自述「时间流逝导致的迟发/跳过归 RecoveryReconciler」，与该分支行为相抵。
- 证据：reminder_engine.dart:86-91（_onTodoChanged→syncAll 全量）；reminder_commander.dart:240-255（case 'unplanned' 不区分活账/终局，一律撤桥+写 unplanned）；recovery_reconciler.dart:144-146（unplanned→noop 终局）；需求 §8.4「已建立周期恢复：未消费且仍在所属模式有效窗可迟发」、PRO-AC-30/44/50。commander 文件头自述分工（reminder_commander.dart:15-17…
- 建议：syncTask 的 unplanned 分支加保护：账态为 scheduled/deferred 且 plan.isPublishableAt(now) 时不降级不撤桥（保留给对账迟发），仅墙钟指纹变化（真编辑）才走降级；与既有 unplanned 指纹机制一致。工作量：小（半天~1 天）。（工作量：小）
- 复核：逐条亲读核实：reminder_engine.dart:86-91 确对任意 todo 变更调 syncAll 全量遍历（commander 179-187）；reminder_commander.dart:240-255 case 'unplanned' 唯一守卫是账已 unplanned，scheduled/deferred 活账直接撤桥并写终局 unplanned，无 isPublishableAt/真编辑区分；recovery…

### B05-1｜多候选卡「确定」一律触发删除，与来源操作脱钩（高·缺陷·已核实）
- 位置：cc_helper_app/lib/chat/chat_controller.dart:1000-1012
- 问题：用户点了「改哪一条/先别提醒哪个」的多候选卡并按「确定」后，控制器不分来源操作、一律执行 $module.delete；若用户顺手确认删除门，想修改/先别提醒的记录会被删掉。todo/notes/habits 模块的候选「确定」则完全无分支执行，是静默死按钮。
- 证据：chat_controller.dart:1000-1012（onSelectCandidate 仅 expiry/ledger/weight 且固定 _runTool('$module.delete')；其上注释自述「删除类走确认门；修改类直接改」，与实现矛盾）。ledger_tools.dart:155-158（ledger.update 的候选 followUp 问句「要改哪一条？」）；expiry_tools.dart:480/596/709/797/856（expiry update/delete/ack/restore/handle 共用 …
- 建议：给 CandidatesFollowUp/候选卡动作 payload 增带来源工具 id，确定时按原工具+目标 id 重发（delete 仍走确认门，update/ack/restore/handle 照原语义）；todo/notes/habits 未接的模块先把「确定」置灰并提示「请直接说是哪一条」。（工作量：中）
- 复核：逐点亲读核实全部成立：chat_controller.dart:1000-1012 的 onSelectCandidate 不分来源、对 expiry/ledger/weight 一律 _runTool('$module.delete')，与 1008 行注释「删除类走确认门；修改类直接改」矛盾；chat_page.dart:570-573 把候选卡「确定」接到该函数（行点选 544-546 仅置选中态），行为对用户可达；card_h…

### B06-1｜kit.text 时间戳换日期强制按秒解析，毫秒时间戳算出错误日期还声称成功（高·缺陷·已核实）
- 位置：cc_helper_app/lib/agent/l1_kit_service.dart:379
- 问题：to_date 方向调用 devTimestampToMs 时硬传 unit:'s'，把 L1 权威「≤10 位按秒、>10 位按毫秒、不猜」的位数规则覆盖掉：用户给 13 位毫秒时间戳（如 1766880000000）会被乘 1000 后解析成公元 5 万多年的日期，卡片照常出 ok 卡并写「时间戳 X 对应的本地日期」——结果算错且误导用户；秒级 10 位输入不受影响，故日常难察觉。
- 证据：l1_kit_service.dart:379-388（unit:'s' 硬传 + kitYmd(DateTime.fromMillisecondsSinceEpoch(ms))）；dev_tools.dart:797-820 的 L1 实现本身有位数规则（不传 opts 时 810 行 s.length<=10?'s':'ms'）；权威依据 miniprogram/utils/kit.js:1455-1467（「位数规则写死，不猜：≤10 位按秒，>10 位按毫秒」）与金样本 tools/node_golden/fixtures/kit.json 用…
- 建议：删掉 l1_kit_service.dart:379 的 unit:'s' 硬传，改用 L1 位数规则（可按返回的 unit 在 note 披露「按秒/按毫秒解析」），并在 kit_tools_test 补一条 13 位时间戳工具级断言钉住回归。（工作量：小）
- 复核：逐处亲读核实：l1_kit_service.dart:379 确实硬传 {'unit':'s'}，380-388 行 ok 卡照常输出 kitYmd(DateTime.fromMillisecondsSinceEpoch(ms))，note「时间戳 X 对应的本地日期」无任何解析口径披露；dev_tools.dart:797-820 的 L1 实现注释即写「位数规则写死：≤10 位按秒，>10 位按毫秒」，804-805 行显式 un…

### B06-2｜kit.random_pick 未接 L1 候选管线：不去重、超 20 不裁剪不披露、「换一个」不保证换得掉（高·业务缺口·已核实）
- 位置：cc_helper_app/lib/agent/l1_kit_service.dart:178
- 问题：L1KitService.randomPick 无种子路径直接 math.Random().nextInt(options.length)，重复候选权重更高（违背 F05-B8「同一个候选只算一次」）；候选超 20 个既不裁剪也不披露（小程序规则是「超出的部分不参与抽取，但界面必须明说——默默丢掉候选=界面说谎」）；「换一个」只靠卡片 note 引导用户重发消息重抽（无种子真随机，可能抽回同一项），未接 L1 已移植且金样本对照过的 kitPickNext（保证换得掉且新种子可复现，F05-AC-04）。
- 证据：l1_kit_service.dart:178-199（randomPick 未调 kitPrepareCandidates/kitPickNext）；kit.dart:570-578（kitPrepareCandidates「去重→上限裁剪」）、kit.dart:547-567（kitPickNext）在 L1 已就绪；小程序页面路径确实走该管线：miniprogram/pages/kit/calc.js:214（prepareCandidates）、:275（pickNext）；权威规则 miniprogram/utils/kit.js:474-4…
- 建议：randomPick 改走 kitPrepareCandidates（超限在 note 如实披露「候选 N 个，仅前 20 个参与」）；结果卡加「换一个」动作（复用 kitPickNext 的 item+seed 回填）或在 note 明示重抽不保证换得掉；同时在 agent-tools §7 登记该行为差异。（工作量：小）
- 复核：逐点亲自核实：l1_kit_service.dart:177-199 无种子路径确为 math.Random().nextInt(options.length) 直抽原始 options（不去重/不裁剪/不披露），197 行 note「再说一次『换一个』可以重选」是唯一换一个机制；kit.dart:546-567 kitPickNext、:569-578 kitPrepareCandidates（kitMaxPickCandidate…

### B02-4｜weight.add 把所有输入一律四舍五入到 0.1kg，斤/磅存储值偏离钉死换算（中·缺陷·已核实）
- 位置：cc_helper_app/lib/agent/tools/weight_tools.dart:233-236
- 问题：工具层对任何单位输入都执行「四舍五入到 100g 整数倍」，而 weight PRD B1.5 明确 0.1kg 取整「只对输入超过 1 位小数生效」、B1.3 换算「四舍五入到克」且与 kit 换算「交叉钉死、不是两套真相」（F-02-AC-05：148 磅→67132 g）。现实现 148 磅存 67100 g、135.3 斤存 67700 g（应为 67650 g），还会误报「按 0.1 公斤的精度四舍五入」披露行。core_logic L1 权威实现 weightNormalizeInput/weightToGrams 行为正确，工具层没有复用而自造第二套换算。
- 证据：weight_tools.dart:233-236（grams=(gramsExact/100).round()*100；rounded=grams!=gramsExact.round()，未看输入小数位）；对照 core_logic/weight/weight.dart:206-234（rounded 只在 decimals>1 时置真并取整）与 :165-175 weightToGrams（磅按整数化公式取到克）；规则 docs/requirements/weight/prd.md:84-88（B1.3/B1.5、F-02-AC-05「无小数输入不…
- 建议：weight.add/update 改走 core_logic 的 weightToGrams+weightNormalizeInput（带 decimals 输入），仅输入超 1 位小数才取整并出披露行；斤/磅输入按 B1.3 取到克即可。（工作量：小）
- 复核：逐处核实：①weight_tools.dart:233-236 确为对任何单位输入 (gramsExact/100).round()*100，rounded=grams!=gramsExact.round() 不看输入小数位；update(:502-503)、businessKey(:340-342)、_gramsOf(:367) 同模式；import 无 core_logic。②core_logic/weight/weight.da…

### B03-2｜重复待办生成的下一期不带提醒且永不排程，口径未定格也未披露（中·业务缺口·已核实）
- 位置：cc_helper_app/lib/core_logic/todo/todo.dart:797-813（spawn 不复制 reminder）；cc_helper_app/lib/agent/commands/todo_commands.dart:200-234
- 问题：完成重复待办生成的下一期 reminder=null，planner 对 null 直接返回 none——之后无论全局默认还是重扫都不会再提醒，用户只能逐条手动配置。§15.2 候选推荐「不继承单条覆盖、按届时全局默认派生」，项目自身 U16 注释也写「未配置→按全局默认现算」，实现是两者之外的第三种「永不提醒」；完成卡只播报「已生成下一条」，不提提醒不继承。此口径未见任何文档定格或登记，属需要用户再裁定的实现选择：维持现状的代价是周期性任务的提醒静默失效一次后永远失效。
- 证据：reminder_planner.dart:307-315（config null→state 'none' 不排程不建账）；todo_commands.dart:211-218（生成条目经 todoMigrateTaskToV2→reminder=null）；批 9 需求稿 §15.2「重复下一条覆盖……按届时全局默认派生」（候选）与 PRO-AC-28「下一条独立重算并检查创建资格」；todo.dart:297-300 U16 注释；todo_tools.dart:826-833 完成卡披露；grep RESULTS.md/DELIVERY.md/…
- 建议：请用户/主理人裁定下一期提醒继承口径；若采纳候选推荐，spawn 时给下一期落 reminder={'mode':'default'}（由 planner 现算基础点资格，每次完成只生成一条的幂等不受影响）；若维持不提醒，至少在完成卡披露「下一条未带提醒，需要的话单独设置」。（工作量：小）
- 复核：逐点亲读核实：spawn 只传 title/dueISO/repeat/note/source（todo.dart:797-813、487-513），complete 经 todoMigrateTaskToV2 落 reminder=null（todo_commands.dart:215、todo.dart:401），planner 对 null 返 none 不排程不建账（reminder_planner.dart:307-315）…

### B04-3｜AUX-AC-19「todo 总开关」未实现，AC 矩阵却登记为候选口径验收（中·一致性·已核实）
- 位置：docs/testing/cycles/2026-11-27-batch9/AC-MATRIX.md:119
- 问题：AC-MATRIX 记 AUX-AC-19 为「C 层、★候选、候选口径验收」，锚点 bgs+alert_orchestrator_test+settings，期望「关闭 todo 总开关阻止 todo 发布、expiry 不变」；但设置页通知组没有 todo 总开关行，todo 设置读取只认 dnd 不认任何总开关，门/指挥器/规划器均无总开关输入，所引测试全是 expiry 链的开关语义——该 AC 声称的行为在交付构建里无法执行，也不在测试覆盖内。
- 证据：settings_page.dart:307-396（通知组仅：到期提醒/免打扰时段/免打扰开关/今日简报/待办提醒方式/系统通知权限/准时提醒，无 todo 总开关）；todo_alarm_bridge.dart:302-315（buildTodoReminderSettings 只读 getDB()['dnd']，注释自认「全局默认提前量行归 S5 设置页→本期固定 1d」）；settings_store.dart 键表无 todo 开关键；test/notify/background_settings_test.dart 与 alert_orch…
- 建议：二选一并落账：①补实现——设置页通知组加「待办提醒」开关行 + buildTodoReminderSettings 读该开关 + 门/对账入口前置检查 + 组件测试（约 1 天）；②在 AC-MATRIX 与 RESULTS §5.6 如实改记「AUX-AC-19 未落码，仅登记候选口径」，避免实机验收者据矩阵找不存在的开关。（工作量：小）
- 复核：逐处亲核全部证据成立：AC-MATRIX.md:119 原文与引用一致；settings_page.dart:307-396 通知组仅 7 行（到期提醒/免打扰时段/免打扰开关/今日简报/待办提醒方式/系统通知权限/准时提醒）无 todo 总开关行；todo_alarm_bridge.dart:302-315 buildTodoReminderSettings 只读 getDB()['dnd']、defaultLead 固定 '1d'…

### B05-2｜降级横幅「重试」按钮只清未读，不做任何重试（中·体验问题·已核实）
- 位置：cc_helper_app/lib/chat/chat_page.dart:430-432
- 问题：断网/大模型降级两种横幅的动作按钮文案是「重试」，但点击后只调 markRead() 清未读角标，没有连通性探测、也没有重发失败消息，横幅原地不动。用户按可行动入口操作却毫无反馈，属于会误导用户的死按钮。
- 证据：widgets/degradation_banner.dart:93-102（offline/llmDegraded 的 actionLabel=「重试」）；chat_page.dart:426-436（_onBannerAction 两个分支仅 ref.read(chatControllerProvider.notifier).markRead()）。对照 agent-chat.md §4「发送/生成失败就地提示可重试」。
- 建议：重试分支触发一次连通性探测或对最近一条 failed 消息调用既有 retry(entryId)，探测期间给「正在重试…」反馈；若暂不做探测，先把按钮改为跳到最近失败消息的定位入口。（工作量：小）
- 复核：逐处亲读核实：degradation_banner.dart:93-102 offline/llmDegraded 的 actionLabel 均为「重试」；chat_page.dart:426-436 两分支仅调 markRead()（行 425 注释写「重试」与实现不符）；chat_controller.dart:528-531 markRead() 仅置 unread:0 且为 0 时早退（对话页停留时点击通常无任何效果）；ai…

### B05-3｜已配 key 仍显示「需要先配置模型密钥」的空流引导（中·缺陷·已核实）
- 位置：cc_helper_app/lib/chat/chat_page.dart:623-655
- 问题：空流引导不判断 key 状态：只要 entries 为空就固定渲染 ChatCopy.noKeyGuide（「对话能力需要先配置模型密钥…」）。用户首次配好 key 返回对话、或清空对话历史后，看到的引导仍说缺密钥，与实际状态矛盾（OV-3 界面不说谎；CHAT-AC-01 的前置=未配 key）。
- 证据：chat_page.dart:440（guideCount=entries.isEmpty?1:0，无 availability 判断）、chat_page.dart:649（固定用 ChatCopy.noKeyGuide）；文案见 chat/prompts.dart:45-46；清空历史路径 chat_page.dart:398（invalidate 后 entries 归零必现）。需求依据 agent-chat.md §7 CHAT-AC-01（前置=未配 key）与 overview.md §7 OV-3。
- 建议：_buildEmptyGuide 按 connectivityProvider 分支：noKey 保留现有文案；normal/llmDegraded 换成不含「需要先配置密钥」的欢迎引导句（在 ChatCopy 增一条常量即可）。（工作量：小）
- 复核：逐点核实属实：chat_page.dart:440 的 guideCount 只判 entries.isEmpty、_buildFlow 签名不接收 availability；623-655 行 _buildEmptyGuide 固定渲染 ChatCopy.noKeyGuide（prompts.dart:45-46 文案确为「对话能力需要先配置模型密钥…」）；chat_page.dart:398 invalidate 后 ChatCo…

### B05-6｜清空对话历史后未决确认单仍可被「确认」执行（中·一致性·已核实）
- 位置：cc_helper_app/lib/chat/chat_page.dart:398
- 问题：清空对话历史只 invalidate chatControllerProvider，待确认单登记未被清空；此前未决的删除/清空确认单在问句已随历史消失后，规则路径下一句「确认」仍会命中并执行不可逆操作。CHAT-AC-12 要求确认问句「保持可见可回达」，OV-6 要求确认文案写清范围——此时范围行已不可见。
- 证据：chat_page.dart:384-401（_clearChatHistory 仅 ref.invalidate(chatControllerProvider)）；chat_controller.dart:159-161（confirmationRegistryProvider 为独立 Provider，不随 invalidate 重建）；chat_controller.dart:1080-1090（_handleRuleMessage 先查 _latestPending()+_isConfirmIntent 即执行 _confirmAndRun）；…
- 建议：在 _clearChatHistory 确认成功后同步 ref.read(confirmationRegistryProvider).clear()（或把登记改为 chatControllerProvider 内部状态，使其随 invalidate 一并重建）。（工作量：小）
- 复核：亲读全部证据位置：chat_page.dart:398 清空对话历史仅 ref.invalidate(chatControllerProvider)（372-401 行无确认登记操作）；chat_controller.dart:160-161 confirmationRegistryProvider 为独立 Provider，invalidate 不重建它，ChatController.build() 返回 ChatState.emp…

### B06-3｜kit 六基础族的工具级测试全部打在过渡实现上，生产 L1 实现零工具级测试（中·工程卫生·已核实）
- 位置：cc_helper_app/test/agent/kit_tools_test.dart:46
- 问题：kit_tools_test 与 kit_lunar_kinship_tools_test 的 ctx 都挂 TransitionalKitService，但生产绑定是 L1KitService（persisted_data.dart:1385）；grep test/ 目录 L1KitService 零命中——生产用的适配层（货币拒绝、单位中文名映射、时间戳调用、finance 映射、全部用户文案）没有任何工具级测试护住。两套实现已实质漂移（过渡版换算表含 mi/mg/ha/in2/tbsp 而 L1 是 li/chi/liang/gal/wk，见 kit_service.dart:76-1…
- 证据：kit_tools_test.dart:46 与 kit_lunar_kinship_tools_test.dart:45 均 kit: const TransitionalKitService()；persisted_data.dart:1385 生产 kit: const L1KitService()（chat_controller.dart:150-156 注释「过渡期的内存实现保留给单测」）；l1_kit_service.dart:13-16 自述过渡实现「保留不删」；金样本只到 L1 函数层（kit_runner.dart 路由表不含 L1K…
- 建议：把六基础族工具级测试的 ctx 换挂 L1KitService（或加一套 L1 版参数化用例），并给 TransitionalKitService 文件头补「仅限自身单测、不得用于生产/新测试」的显式声明，防止后续再往过渡实现上加测试。（工作量：中）
- 复核：逐点核实均成立：kit_tools_test.dart:46 与 kit_lunar_kinship_tools_test.dart:45 确挂 TransitionalKitService（且全 test/ 仅这两个文件端到端执行 kit 工具 id）；`grep -rn L1KitService test/` 0 命中；生产绑定 persisted_data.dart:1385 确为 const L1KitService()（经 …

### B07-2｜设置页身高/目标体重校验与 weight.settings 工具不同源（中·业务缺口·已核实）
- 位置：cc_helper_app/lib/settings/settings_page.dart:608
- 问题：aux-ui 定了身高/目标体重「两入口同源」（设置页与 weight.settings 工具同一份数据），但设置页只校验「大于 0 的数字」，可存入 0.5 厘米、300 厘米、600 公斤、123.4 厘米等对话工具会拒绝的值；同一非法输入两入口一败一成，越界身高还会进 BMI 计算（weight_tools.dart:739）产出荒谬结果。
- 证据：settings_page.dart:608-617（身高仅判 value<=0 拒绝）与 :638-647（目标体重同）；agent/tools/weight_tools.dart:801-807（身高须 50–250 整数厘米，文案「身高要是 50 到 250 之间的整数厘米」）、:813-826（目标体重 10.0–500.0 公斤）；docs/android/requirements/aux-ui.md:28（瘦了么行「亦可经 weight.settings 工具改，两入口同源」）。
- 建议：把身高（50–250 整数厘米）与目标体重（10.0–500.0 公斤）的闭集校验下沉为共享校验函数，设置页两个输入框复用，失败文案沿用工具文案，保证两入口同源同错。（工作量：小）
- 复核：证据位置全部亲自核实属实：settings_page.dart:608-617/638-647 两输入框确只拒「null 或 ≤0」（0.5/123.4/300 厘米、600 公斤均过页面校验），weight_tools.dart:801-807/813-826 确为 50–250 整数厘米与 10.0–500.0 公斤闭集（常量 weight.dart:49/52/43=50/250/500000），aux-ui.md:28 确有「…

### B07-3｜隐私与关于组缺语音/笔记/widget 披露，导出未提不含对话历史（中·一致性·已核实）
- 位置：cc_helper_app/lib/settings/settings_page.dart:1237
- 问题：隐私与关于组只有「对话出网口径/笔记出网说明重置/本机数据声明/版本」四行，确认稿要求披露的「云端语音需联网」「已存笔记默认本地、明确请求才按命中出网、首次说明」「提醒锁屏与 widget 桌面内容可见」都没写；导出行与导出 sheet 只说「不含密钥」，未按确认稿说明「不含对话历史」——常驻隐私说明落后于已确认的出网面范围。
- 证据：docs/design/design-spec.md:199（隐私与关于行完整清单：用户输入出网、云端语音需联网、本机无云同步、笔记默认本地/按需出网/首次说明、widget 与锁屏可见性、App 备份与系统备份另行说明）；docs/android/requirements/agent-chat.md:120-123（语音声学出网面须「应用内隐私说明同步明示」）；docs/android/requirements/batch9-draft/01-analyst-requirements.md:1139（CHAT-F07 加入笔记按需出网口径与首次说明，…
- 建议：按 design-spec §3.2 补齐四处文案：对话出网口径加语音与笔记口径各一句；本机数据声明点名六类；导出行与 sheet 补「不含对话历史」；加一句「通知与桌面小组件内容在锁屏/桌面可见，受系统设置影响」。（工作量：小）
- 复核：逐项亲读核实：settings_page.dart:1234-1270 隐私与关于组确为四行（对话出网口径/笔记重置/本机数据声明/版本），出网口径文案（:1242-1243）无语音与笔记口径，本机数据声明（:1258）未点名笔记/习惯；全文件 grep 无语音/锁屏/widget 披露文案。design-spec.md:199 确认稿明文要求云端语音需联网、笔记默认本地/按命中出网/首次说明、锁屏与 widget 内容可见，实现仅落…

### B07-4｜清空全部确认框未写「保留用户偏好」（AD-014）（中·体验问题·已核实）
- 位置：cc_helper_app/lib/settings/settings_page.dart:1074
- 问题：清空全部的强确认框逐行列了「会被清掉」（六类数据+密钥+临时态）与「不会被清掉」（应用本身与对话历史），但没写「用户偏好保留」——用户只能推知提醒阈值、免打扰、各开关、主题、语言也会被清掉，与 AD-014「清数据但保留偏好」的裁定语义存在反向误读。
- 证据：settings_page.dart:1074-1081（scopeLines 仅两行范围+不可撤销）；docs/android/history/decisions.md:20（AD-014：清空全部保留到期提醒阈值、免打扰时段、各开关等用户配置，依据 OV-6「不可逆操作须写清范围」）；docs/design/design-spec.md:198「清空全部含六类、key及临时态，保留用户偏好（AD-014），强确认逐项列范围」。
- 建议：在 scopeLines 的「不会被清掉」行补上「提醒阈值、免打扰时段、各开关等偏好设置」，一行文案即可，与 AD-014 逐项列范围的要求对齐。（工作量：小）
- 复核：亲读 settings_page.dart:1074-1081（scopeLines 仅「会被清掉六类+密钥+临时态」「不会被清掉：应用本身与对话历史」「不可撤销」三行，无偏好保留）；settings_widgets.dart:550-553 组件注释自证应列「不受影响项」；decisions.md:20 AD-014 确为「清数据但保留偏好」且依据 OV-6（overview.md:118「确认文案写清范围」）；design-spe…

### B08-1｜附因子项无真机承接行，六类清空全部仅组件层证据（中·业务缺口·已核实）
- 位置：docs/testing/cycles/2026-11-27-batch9/REAL-DEVICE-MATRIX.md:121-135
- 问题：AC-MATRIX §九列出的未执行附因子项（AUX-22 六类清空全部设备重测、AUX-24 重启仍在、PRO-29 权限拒绝面、PRO-31 离线发布、PRO-56 删除动作设备面、PRO-34 七天留存）在 NR-1~11 里没有任何承接行；其中清空全部在批 9 新增笔记/习惯两槽后只剩组件层证据，而 D-B8-02 正是「清空全部」类跨重启行为组件层过了、真机上翻车的先例。另外 RESULTS §5.5-1 声称旧版在栏通知 deleteIntent 残留「升级场景由 NR-11 顺带覆盖」，但 NR-11 的五个步骤里没有任何通知或清空相关步骤，该声明与矩阵实际不符。
- 证据：AC-MATRIX.md:214（附因子项清单）、:122（AUX-AC-22 行明写「批 9 新增笔记/习惯槽位设备重测未做」）；REAL-DEVICE-MATRIX.md §十二（NR-1~11 无清空/权限/离线发布行）与 NR-11 步骤 :113-119（无通知与清空步骤）；RESULTS.md:97（§5.5-1「升级场景由 NR-11 顺带覆盖」）；docs/android/history/decisions.md:20（AD-014 段批 8 D-B8-02 跨重启失效教训）。已登记遗留提级理由：该类子断言目前处于「登记了未执行、但没有…
- 建议：在 NR-11 追加两步：①覆盖安装后执行设置→数据→清空全部→冷启动，核对六类清空、偏好保留（AD-014）、widget 诚实占位；②升级前若有在栏 todo 子通知，升级后点其完成/划掉核对对账收敛。其余无承接的附因子项在 §十二 汇总表显式标注「本轮不验、留后续批次」，不留悬空。（工作量：小）
- 复核：亲自读核全部证据位置：REAL-DEVICE-MATRIX.md §十二（:121-135）NR-1~11 主关联确无 AUX-22/AUX-24/PRO-29/PRO-31/PRO-56/PRO-34 承接行，全文无清空步骤、权限仅 NR-2 exact 闹钟链；NR-11 步骤（:117）五步确无通知/清空内容，故 RESULTS.md:97「升级场景由 NR-11 顺带覆盖」与矩阵实际不符成立（DELIVERY.md:55 对应…

### B08-3｜todo 撤销窗从 5 秒硬窗口改为卡片存活期，无决策记录且实现无上界（中·业务缺口·已核实）
- 位置：docs/android/requirements/agent-tools.md:74
- 问题：小程序基线把完成撤销钉死为 0≤elapsed<5000ms 并写明「5 秒撤销窗口只覆盖误点，不替代取消完成」；agent-tools §5 只写「结果卡片存活期内可撤」且无 AD 编号、「存活期」无定义。实现侧：core_logic 里唯一承载 5 秒窗的 todoUndoActive 在 lib/ 内无任何调用方，聊天撤销链路没有任何时间检查，卡片随会话历史持久保留——撤销窗实际无上界；迟到撤销还会按「今天」重算到期日去匹配已生成的下一条，匹配不上就恢复原条目同时留下重复的未完成重复条目。
- 证据：docs/requirements/todo/requirements/F-03-完成与撤销.md:26-33、:42、:50（5 秒窗口与「只覆盖误点」定位）；agent-tools.md:74（todo.complete/undo 行）；cc_helper_app/lib/core_logic/todo/todo.dart:876-882（todoUndoActive/todoUndoMs=5000 无调用方）；lib/agent/persisted_data.dart:1023-1041（undo 无时间窗）、:1076-1090（_findGe…
- 建议：补一条 AD 或在 agent-tools §5 钉死窗口口径：建议完成结果卡的撤销钮在写入成功后保留有限窗（如 5 分钟或当日会话内），超窗隐藏动作、todo.undo 对超窗请求如实拒绝并引导走「取消完成」；迟到撤销只回退本条、不动已生成的下一条。同步修订 TOOL-AC-12 前置并补超窗断言。（工作量：小）
- 复核：亲自读了 F-03:26-33/42/50（5 秒窗与「只覆盖误点」）、agent-tools.md:74（存活期口径、行内无 AD）、decisions.md 全部 AD-001~029（无撤销窗决定）、批 9 台账（WORKING-CONTEXT/RESULTS/AC-MATRIX/工程设计，无此遗留登记）及撤销全链代码：chat_controller.dart:968-972→todo_tools.dart:880-908→pe…

### B08-4｜五份需求域文档仍载批 9 前旧口径，与 AD-018/019/024 相反（中·一致性·已核实）
- 位置：docs/android/requirements/proactive.md:73-77
- 问题：proactive §3 仍写「todo 不接系统本地通知（已定，AD-009）」、§4 主动消息仅限两类、PRO-AC-11 原文未含 todo；aux-ui §3 仍是「四模块只读数据中心」、§2 数据组仍写四行清空、AUX-AC-09 仍断言「页内无编辑按钮」；overview §3.2 仍把 todo 到期通知归后续批次；agent-chat §6 隐私口径无笔记出网门；open-questions OQ-11 行未按 AD-018 改判更新（对照 OQ-04 行有改判更新）。AD-027 已整版确认且批 9 按相反口径交付完毕，而需求稿 §11 登记的「定稿后回填」至今未执行——恢…
- 证据：proactive.md:6、:73-77、:80、:97；aux-ui.md:6、:32、:54、:63、:102、:107；overview.md:7（决定依据止于 AD-012）、:38、:45；agent-chat.md:118-125（§6 CHAT-F07 无 AD-024 口径）；open-questions.md:49 对照 :42；batch9-draft/01-analyst-requirements.md:790（§11「均需折入·定稿后回填」）、:1130-1140（§16.4 修订索引）；decisions.md:33（AD-…
- 建议：按 §16.4 修订索引做一次折入 pass：proactive §3/§4/PRO-AC-11、aux-ui §2 数据组六行与 §3 六类可写、overview §3.1/§3.2、agent-chat §6 补笔记出网口径、open-questions OQ-11 行改判注明；五份文档头部版本行一并升版。（工作量：中）
- 复核：逐行核实全部证据：proactive.md:76 原文「todo 不接系统本地通知（已定，AD-009，首期…）」、:80 §4 主动消息仅限「到期提醒（含补报）与今日简报」两类、:97 PRO-AC-11 期望「除到期提醒/补报/简报外无任何 agent 主动消息」，均未含 todo，与 decisions.md:24 AD-018「仅推翻 AD-009『todo 通知首期不做』单项」相反；aux-ui.md:54 §3「四模块数据…

### 代码

### C01-1｜OutboundGuard 白名单误伤 notes 写类回填，LLM 路径记笔记必被拦截（高·缺陷·已核实）
- 位置：cc_helper_app/lib/agent/outbound_guard.dart:148
- 问题：断言①对 name 以 notes. 开头的全部 tool 回填要求键集 ⊆ {status, matchedCount, note}，而 notes.add/append/update/delete 走 encodeToolResult 全量回填（含 summary/fields/data），必然抛 OutboundViolation：工具已落库、卡片已出，但续跑被终止，用户还会看到「未获当前授权的笔记内容」的误导固定文案，重试同样复现。
- 证据：outbound_guard.dart:148 `if (!name.startsWith('notes.')) continue;` 与 144-163 的白名单断言；agent_loop.dart:209-233 全量回填 payload；tools/notes_tools.dart:246-255（notes.add 未设 outboundPolicy → tool_registry.dart:224 默认 full）；chat/chat_controller.dart:897-901 捕获后 `_appendAgentReply(kOutbou…
- 建议：断言①按注册面收窄到 countOnly 工具：由 ToolRegistry 投影出 outboundPolicy==countOnly 的 id 集合传入守卫（或仅约束 notes.query），写类回填保持全量；补一条「notes.add 经 runToolRound 守卫放行并续跑」的测试。（工作量：小）
- 复核：亲自核对全部证据点：outbound_guard.dart:148 确为 name.startsWith('notes.') 白名单断言（键集 {status,matchedCount,note} 在 60-65 行）；notes_tools.dart 四个写类工具均未传 outboundPolicy，tool_registry.dart:224 默认 full，tool_executor.dart:225 回填 spec 策略，ag…

### C01-2｜同额两笔账被幂等去重吞掉，违背 AD-017 逐笔落库（高·缺陷·已核实）
- 位置：cc_helper_app/lib/agent/tool_executor.dart:143
- 问题：ledger.add 的写类去重判据只比「金额+日期」（tool_executor step②），同一条消息里两笔同额账（如「记一笔午饭 20 再记一笔打车 20」，甚至支出 20 与收入 20）第二笔被当作同一笔复述、不落库，卡片披露「已经记过一笔了」——账少记一笔且文案误导，违背 AD-017 与 agent-tools §2.4「账目的新增语义本身允许多条」。
- 证据：tool_executor.dart:143-151 step② 扫 recordsOf 命中 isSameBusiness 即 `_replay(existing, kDuplicateWriteDisclosure)`；判据本体 tools/ledger_tools.dart:390-398（只比 cents 与 date，分类、方向均忽略）。该判据为批 1/批 2「规则路径与 LLM 路径对同一笔账措辞不同」设计（tool_registry.dart:282-285 注释、test/agent/tool_executor_test.dart:22…
- 建议：isSameBusiness 增加「方向一致」硬条件；并在 ledger.add schema 增加可选 `ordinal`（一句多笔时模型标注第几笔）纳入 businessKey，规则兜底不带 ordinal 时维持现判据；补同额两笔执行器用例。（工作量：中）
- 复核：逐位置核实：tool_executor.dart:141-151 step② 确以 isSameBusiness 命中即 _replay(kDuplicateWriteDisclosure，文案见 execution_ledger.dart:141「同一条消息里已经记过一笔了…」)；ledger_tools.dart:389-398 判据只比 cents 与 date（任一 date 为空还视同同日），方向/分类均不比——甚至比 to…

### C01-3｜对话历史坏档被 append 整份重写，静默丢弃损坏文件（高·缺陷·已核实）
- 位置：cc_helper_app/lib/agent/chat_history.dart:213
- 问题：PersistedChatHistorySource.append 读档失败或坏档时 softFail 从空表重建并整份重写对话键：已损坏的历史文件被覆盖为只剩最新一条，可抢救的内容无声清掉，违背 storage 层「坏档不清空、留副本」纪律。用户先前只看到「对话历史读取失败」，再发一条消息坏档即被覆盖。
- 证据：chat_history.dart:208-227 append 内 `_readEntries(softFail: true)`（:213）坏档返回空表（:233-256），随后 `rawStore.write(key, _encode(entries))`（:214）整份替换；对照纪律：persisted_data.dart:130-135 注释「坏档不清空、留副本」、storage_service.dart:1319-1321 corrupted 态拒绝覆盖恢复。
- 建议：append 遇 ioError/corrupted 时不重写：记 lastError 并跳过本次落历史（消息仍上屏，只是不入档），复用主信封「坏档留底」做法；待清空对话等显式动作再处置坏档。（工作量：小）
- 复核：亲自读证核实：①chat_history.dart:208-227 append 确为「softFail 读→加新条→rawStore.write 整份替换」——_readEntries(softFail:true) 实际在 :212（证据写 :213，差 1 行），坏档四分支全部返回空表（:237 ioError、:245 JSON 解析失败、:249 非 Map、:254 entries 非 List），:214 整份重写准确；且…

### C02-1｜数据中心与聊天的「取消完成」实际删除已生成下一期，与需求相反（高·缺陷·已核实）
- 位置：cc_helper_app/lib/data_center/dc_writes.dart:244
- 问题：数据中心详情页的「取消完成」按钮经 TodoDcWrites.undoComplete 总是带上（内存记录或反查到的）generatedId 调 TodoCommands.undoComplete，最终由 L1 todoUndoComplete 把已生成的下一期整条从列表删除；成功提示却写「不回收已生成下一期，不增加提醒额度」，文案与实际行为相反。聊天路径同源：PersistedTodoRepository.undo 也用 _findGeneratedId 补出 generatedId 一并删除，而 agent-tools.md 把 todo.undo 定义为「撤销/取消完成」共用入口，其中…
- 证据：cc_helper_app/lib/data_center/module_detail_page.dart:221（按钮 label「取消完成」）、:741-758（成功提示 :757「已取消完成；不回收已生成下一期」）；cc_helper_app/lib/data_center/dc_writes.dart:243-247（generatedId = remove ?? _reverseFindGenerated 后必传）、:256-280（反查）；cc_helper_app/lib/agent/persisted_data.dart:1029-10…
- 建议：在 TodoCommands 新增 uncomplete(taskId)（包 L1 todoUncompleteTask，仅回退本条）；数据中心「取消完成」改走它，「撤销（窗口内整体回滚）」保留 undoComplete；聊天侧按 agent-tools.md:74 把「取消完成」意图与新命令接通（或在工具描述里把窗口内撤销与长期取消完成分开）；同时把 module_detail_page.dart:757 文案改成与实际行为一致；补数据中心/命令层两方向用例。（工作量：中）
- 复核：逐点核实全部成立：(1) module_detail_page.dart:221 按钮label「取消完成」调 _undoCompleteTodo，:757 成功提示为「已取消完成；不回收已生成下一期，不增加提醒额度。」；(2) dc_writes.dart:243-247 TodoDcWrites.undoComplete 取 _generatedBy.remove ?? _reverseFindGenerated 后传入 Todo…

### C02-4｜记账金额两位小数判定浮点误拒，update 侧口径相反（高·缺陷·已核实）
- 位置：cc_helper_app/lib/agent/tools/ledger_tools.dart:255
- 问题：ledger.add 用 (amountValue*100).round() != (amountValue*100).floorToDouble() 判定小数位，IEEE-754 下 0.29*100=28.999999999999996、8.2*100=819.9999999999999、1.13*100=112.99999999999999，这些合法两位小数金额会被误判并拒绝（手推，未执行）；而 ledger.update 完全没有该校验，(amountValue*100).round() 会把 0.123 静默改成 0.12，分类未命中时静默忽略旧值却仍出「已修改」卡。同一规则在数据…
- 证据：cc_helper_app/lib/agent/tools/ledger_tools.dart:248-258（add：范围检查、cents=round()、:255-258 hasFraction 判定与拒绝文案）、:207（schema 描述承诺最多两位小数）、:609-621（update 金额只做范围检查与 round，无小数位校验）、:623-635（分类仅精确匹配 id/name，未命中静默跳过）、:676-700（仍返回「已修改」成功卡）；cc_helper_app/lib/data_center/module_form_page.dar…
- 建议：把「文本/数值 → 整数分」抽成公共解析（直接复用 module_form_page.dart:422-431 的容差口径），add 与 update 同用一处；update 的分类未命中要么按歧义阶梯追问、要么在卡片披露里写明「分类没改上」，不得报「已修改」。（工作量：小）
- 复核：逐一读了全部证据位：ledger_tools.dart:255-258 确为 round()≠floorToDouble() 判小数位并拒绝、:207 schema 承诺最多两位小数、:609-621 update 仅范围检查+round 无小数位校验（0.123 静默变 0.12）、:623-635 分类仅精确匹配 id/name 未命中静默跳过、:608 disclosures 至 :697 从未 add（全文件唯一 add 在 …

### C03-1｜多候选卡「确定」一律派发删除，非删除意图的候选被带偏或无响应（高·缺陷·已核实）
- 位置：cc_helper_app/lib/chat/chat_controller.dart:1000
- 问题：onSelectCandidate 对 expiry/ledger/weight 三模块把「确定」硬编码为 `$module.delete`：更新、先别提醒、恢复、完成等意图产出的候选卡，选定后会发起删除（需再过一道删除确认卡才真删）；而 todo/notes/habits 模块的候选卡「确定」没有任何分支，点击后完全无响应。
- 证据：chat_controller.dart:1008-1011（`if (module == 'expiry' || module == 'ledger' || module == 'weight') { unawaited(_runTool('$module.delete', ...)) }`）；候选卡由各模块共享的 resolveTarget 产生且被非删除工具复用：expiry_tools.dart:63-102（ExpiryUpdateTool:480 / ExpiryAckTool:709 / ExpiryRestoreTool:797 / E…
- 建议：候选卡 payload 携带发起工具 id 与原始参数（去掉目标字段），onSelectCandidate 按原工具重放 `originToolId + {…原参数, id: 选中项}`，删除类自然落入既有确认门；六模块统一走此路径，同时修掉 todo/notes/habit 的「确定」无响应。（工作量：中）
- 复核：逐点亲读核实：chat_controller.dart:1009-1011 确实对 expiry/ledger/weight 一律派发 $module.delete 且无其他分支（1008 行注释自述「修改类直接改」与实现不符），todo/notes/habits 静默无响应；「确定」钮=candidates_confirm（card_helpers.dart:147）经 chat_page.dart:570-575 转入 onSel…

### C05-1｜alerts 预览趟直改真库：落盘失败后提醒与终局归档被永久吞掉（高·缺陷·已核实）
- 位置：cc_helper_app/lib/core_logic/alerts/alerts.dart:157-173
- 问题：头注声称预览在深拷贝上跑、不污染真库，实际把 getDB() 真库传入 _passCopy，alertsPassAlerts/PassFinals 在预览阶段就把 alerted 去重位与 handledAt 写进内存真库；写队列的快照在预览修改之后才序列化，一旦本次落盘失败，回滚恢复的仍是「已置位」状态，之后每次扫描都判定档位已到达，提醒与终局提示永远不再补发。
- 证据：alerts.dart:157-164（注释「深拷贝…不污染真库」但传 getDB()）；alerts.dart:86-88、113（写 raw['alerted']/raw['handledAt'] 到传入库）；lib/storage/storage_service.dart:1426（快照在队列出队时才取，此时预览已改内存）；lib/notify/alert_orchestrator.dart:180-182（「落盘失败→不投递、下一扫描窗口自然重来」的承诺因此失效）；JS 权威 miniprogram/utils/alerts.js:121（pr…
- 建议：预览趟改为在 items 深拷贝副本上跑；落盘趟保留现状但把队列趟重算的 actual 作为 AlertScanResult 回执（对齐 JS settled(actual)）；补两条镜像测试：预览后 getDB() 的 alerted 不变、save 失败后下一趟扫描仍能产出 fresh 提醒。（工作量：小）
- 复核：逐条读实全部证据：alerts.dart:157-164 注释称「深拷贝…不污染真库」但 _passCopy 直接收 getDB()（core.dart:145-146 确认返回内存真库单例），:86/:113 就地写 raw['alerted']/raw['handledAt'] 到真库 items；适配器 alert_storage_adapter.dart:30-38 经 service.commit，快照确在队列出队时才取（s…

### C06-1｜TodoStore.mutate 调用方整包写回队列外旧读数，可覆盖在途写丢更新（高·缺陷·已核实）
- 位置：cc_helper_app/lib/storage/storage_service.dart:2166
- 问题：clearCompletedTodos 在队列外先 loadState 取 tasks 算出 next，再以 `(List<TodoTask> _) => next` 调 mutate——丢弃了队列内出队时的权威读数，整包覆盖写回。RawStore.read 不在写队列内：若读盘时有另一条 todo 写（mutate/commit）在队列中尚未出队，本次读到的是写前盘面，随后它先落盘、本任务再整信封替换 → 对方改动被静默回退（如通知上的「完成」被回退、刚新增的待办被清空流程写丢）。同一模式在 lib/agent/persisted_data.dart:1010/1033/1048（comp…
- 证据：storage_service.dart:2142-2166（外读 res.tasks → next → `mutate((_) => next)`）、TodoStore.mutate 的队列内读 fn(before)（storage_service.dart:434-446）与队列纪律②「任务出队时才基于当时状态计算」（queue.dart:12-14）；同型调用 persisted_data.dart:1009-1010、1032-1033、1047-1048。读写旁路窗口由 loadState 的异步文件读与队列任务的文件写天然重叠，属真实可达窗…
- 建议：把清空逻辑移进队列内 fn：`todoStore.mutate((tasks) { final next = todoClearDone(tasks); ... return next; })`，removed 从返回结果统计；persisted_data 的 complete/undo/clearCompleted 同样改为在 fn 内基于 fresh tasks 计算（complete 的 generated 记录随 fn 返回值带出）。工作量小~中（complete 需把 todoCompleteTask 挪进 fn，约半天~1 天含回归）。（工作量：中）
- 复核：亲自逐处核对，现状确如描述：①storage_service.dart:2142-2166 clearCompletedTodos 在队列外 loadState()（2143）→ todoClearDone 算 next（2154）→ mutate((List<TodoTask> _) => next)（2166），fn 以 _ 丢弃队列内 fresh 读数整包写回；②TodoStore.mutate（storage_service.…

### C07-1｜boot/强停后「计划未变」的活账被幂等短路，桥不再重排，提醒静默失联（高·缺陷·已核实）
- 位置：cc_helper_app/lib/notify/reminder_commander.dart:302-313
- 问题：重启/强停后系统清掉全部 alarm，恢复对账把活账判为 rearm 后转 ReminderCommander.syncTask 重排；但 syncTask 的 sameTarget 幂等短路（活账同态+generation>0+plannedAtEpoch==plan.basePointEpoch）只比较账与计划、不核对桥上闹钟是否真的在位，计划没变就直接 keep 返回，不调 bridge.schedule——而真实排程后的账一定带 plannedAtEpoch（commander 写入，reminder_commander.dart:320），重启后同 zone 重算的 basePoi…
- 证据：reminder_commander.dart:302-313（sameTarget 命中→keep，不调桥）、:317-326（真实账写 plannedAtEpoch）；recovery_reconciler.dart:355-360（rearm/defer → syncTask，注释自述「boot 清掉了 PendingIntent→重排桥」但实际被短路）；decideRecovery 对 scheduled/deferred 活账→rearm（recovery_reconciler.dart:188-192）。测试没抓到的原因：桥与对账测试的种子…
- 建议：恢复来源（boot/permission/system/scan/appStart）的 rearm/defer 不依赖 sameTarget 判定：对账器在 rearm 时按当前 generation 直接重发 bridge.schedule（同 id FLAG_UPDATE_CURRENT 幂等覆盖），或给 syncTask 加「恢复模式强制重排桥」参数；并补一条种子账含 plannedAtEpoch 的 boot 重排回归测试钉住。（工作量：小）
- 复核：逐环节亲自读码核实：(1) reminder_commander.dart:302-313 sameTarget 短路确如所述——命中即 keep 返回，不调 bridge.schedule，也无桥在位核对；(2) :320 真实排程账必写 plannedAtEpoch=plan.basePointEpoch（scheduled/deferred 均 non-null）；(3) reminder_planner.dart:301-47…

### C07-2｜syncTask 把「已过基础点但仍在有效窗」的活账提前翻成 unplanned 终局，受控迟发被任意 todo 写短路（高·缺陷·已核实）
- 位置：cc_helper_app/lib/notify/reminder_commander.dart:240-255
- 问题：计划点已过、窗口未关（非截止时 now<D，截止时 [S,E) 内）时 planner 给出 unplanned；commander 对该态无条件撤桥并把账写成 unplanned，而对账器把 unplanned 列为终局不复活（recovery_reconciler.dart:144-146）。引擎对每一次 todo 写（包括另一条提醒的认领写、用户新增/编辑）触发 syncAll（reminder_engine.dart:86-91）——只要错过计划点后窗口期内发生任意一次 todo 写，本条的受控迟发资格就被抢先终结，之后连 appStart 对账也不再补发。仅日期任务默认模式窗口约 …
- 证据：reminder_commander.dart:240-255（unplanned 分支撤桥+落账，不区分活账/终局账）；reminder_engine.dart:86-91（todo 变更信号→syncAll 全量）；recovery_reconciler.dart:144-146（unplanned 终局 noop）、:196-200（scheduled 活账窗内本应 latePublish）；设计依据 batch9-engineering-design.md §3.4「已过计划点但仍在所属模式有效窗 → 受控迟发评估（PRO-AC-30/44/5…
- 建议：syncTask 的 unplanned 分支只对「无账或已终局」落 unplanned；对 scheduled/deferred 活账保持账态、仅撤桥，窗内迟发判定留给对账器；或在 syncTask 内同样过 plan.isPublishableAt(now)，窗内不翻账。补一条「窗口期内发生他条写后仍迟发」的回归测试。（工作量：小）
- 复核：已逐处亲读核实（只读，未跑任何命令）：①reminder_commander.dart:240-255 的 unplanned 分支确为无条件撤桥+落账，仅判「已是 unplanned」就 keep，不区分 scheduled/deferred 活账，甚至不保留 consumed/skipped/canceled（对比 272-277 行），也不查窗口；②reminder_engine.dart:86-91 确对每个 todo 变更信…

### C08-1｜体重编辑：载入按录入单位、保存按显示单位，单位不同即数值错算（高·缺陷·已核实）
- 位置：cc_helper_app/lib/data_center/module_form_page.dart:257
- 问题：编辑体重时表单载入用记录的「录入单位」换算出文本（257-259 行 `weightFromGrams(record.grams, record.unit)`），字段标签却按当前显示单位写（1305 行），保存时同一文本再按显示单位解析回克并覆盖录入单位（631-634、642 行 `weightToGrams(text, unit)`、`unit: unit`）。录入单位与显示单位不同的旧记录一经编辑保存，数值即被错误换算（kg↔斤恰差 2 倍）。
- 证据：module_form_page.dart:257-259（载入用 record.unit）vs :631-634（保存用 weightDisplayUnitProvider 即显示单位）与 :642（覆盖录入单位）、:1300-1305（标签按显示单位）；aux-ui.md:97 AUX-AC-04 明确支持切换单位且「历史记录不重算」，录入单位≠显示单位是被支持的常态。场景：kg 记 60.0（60000g）→ 显示单位切「斤」→ 编辑保存 → 60×500=30000g=30kg，数值腰斩；且表单打开那一刻就已在「斤」标签下显示 60.0（真值 …
- 建议：_loadForEdit 体重分支改用列表同源的显示单位（read.value!.unit）换算展示值与小数位，或保存改按 record.unit 解析，二者取一；补「单位不同编辑往返克数不变」组件测试。（工作量：小）
- 复核：亲自读了全部证据位置：module_form_page.dart:257-259 载入确用 weightFromGrams(record.grams, record.unit) 按录入单位换算，:631-634 保存确用 weightDisplayUnitProvider（显示单位）weightToGrams 解析同一文本、:642 unit: unit 覆盖录入单位，:1300-1305 标签确按显示单位；weight.dart:5…

### C08-2｜expiry 表单保存静默清空非当前模式组，直填到期日会被无关编辑抹掉（高·缺陷·已核实）
- 位置：cc_helper_app/lib/data_center/module_form_page.dart:514
- 问题：_saveExpiry 按当前「到期方式」把其余组一律置 null（521-527 行 shelfLifeValue/openDate/openLifeValue/directExpiryDate），唯独 productionDate 反常保留（519 行 `existing?.productionDate`）；而对话侧本就允许多组并存（派生口径三组取 min），表单却只能表达单模式。对话生成的多组记录经数据中心表单任意保存即静默丢组；纯表单路径下 prod→direct 切换保存后再重开（productionDate 保留导致模式回跳 prod、直填日期字段隐藏），被迫补保质期保存时已填的…
- 证据：module_form_page.dart:296-300（_dateModeOf 有 productionDate 即判 prod）、:519-527（productionDate 保留、其余组置 null）；expiry_tools.dart:232-288（对话 add 允许生产组/开封组/直填同时填写，仅组内完整校验）；persisted_data.dart:600-623（update 原样写所有组，无单组约束）；expiry_rules.dart:38-57（effectiveExpiryDate 三组取 min，多组是受支持语义）。
- 建议：先把 productionDate 的处理与其他组对齐（统一保留 existing 或统一按模式置空），并在保存前检测「existing 存在被当前模式隐藏的组」时就地提示将清除哪些字段；与设计侧确认表单是否需要支持多组并存。补「多组记录编辑往返不变」组件测试。（工作量：中）
- 复核：亲自核实全部五处证据，均与描述一致：module_form_page.dart:296-300 `_dateModeOf` 有 productionDate/shelfLifeValue 即判 prod；:519 行确为 `mode == 'prod' ? _ctrl('prod').text.trim() : existing?.productionDate`（非当前模式仍保留），:520-527 行 shelfLifeValue/…

### C03-2｜习惯打卡卡「撤销」调用不存在的 habits.undo，必出失败卡（中·缺陷·已核实）
- 位置：cc_helper_app/lib/chat/chat_controller.dart:969
- 问题：habit.check_in 结果卡的「撤销」动作 payload module='habits'，控制器拼出 'habits.undo' 去执行，但注册表里只有 'habit.uncheck'，执行器必回「不在当前可用的工具清单里」失败卡，撤销打卡功能在对话流内完全不可用。
- 证据：habit_tools.dart:346-352（CardAction id 'undo'、payload {'module':'habits','id':…}）；chat_controller.dart:969-973（case 'undo' → `_runTool('$module.undo', …)`）；注册 id 清单 test/agent/tool_registry_test.dart:50 有 'habit.uncheck'、无 habits.undo（habit_tools.dart:372 id: 'habit.uncheck'）；to…
- 建议：在 'undo' 分支按模块映射工具 id（habits → 'habit.uncheck'，参数直接用 payload 里的 id），或让卡片 payload 直接带目标 toolId；补一条点「撤销」→ 打卡被撤销的组件测试。（工作量：小）
- 复核：亲读全链证实：habit.check_in 结果卡撤销动作 payload {'module':'habits','id':…}（habit_tools.dart:345-351），控制器 undo 分支拼 '$module.undo'→'habits.undo'（chat_controller.dart:969-973），_runTool 原样传执行器（chat_controller.dart:1015-1024），注册表 byId…

### C03-4｜空流引导不按可用性分态，有 key 也显示「需要先配置模型密钥」（中·体验问题·已核实）
- 位置：cc_helper_app/lib/chat/chat_page.dart:440
- 问题：引导块出现条件只有 `entries.isEmpty`，与降级状态无关：已配 key 的用户在无历史（如清空对话历史后）也会看到「对话能力需要先配置模型密钥…」，与事实不符；历史读取失败时「对话历史读取失败」错误行与这条引导同屏，互相矛盾，也偏离「读失败不说空会话」的规范。
- 证据：chat_page.dart:440-448（`final guideCount = state.entries.isEmpty ? 1 : 0;` 未读 availability）、:623-675（_buildEmptyGuide 固定渲染 ChatCopy.noKeyGuide + 去设置按钮）；prompts.dart:45-47（noKeyGuide 文案「对话能力需要先配置模型密钥…」）；需求口径：agent-chat.md §4 表把该引导消息定义为「未配置 LLM key」态的行为；design-spec.md §2.7「历史读失败给失…
- 建议：引导块按状态出：availability==noKey 或（entries 为空且无 historyError）才渲染完整引导；有 key 的空态给不含密钥文案的中性欢迎句，读失败态只留错误行，不再叠加引导。（工作量：小）
- 复核：逐处亲读核实：chat_page.dart:440 确为 `final guideCount = state.entries.isEmpty ? 1 : 0;` 未读 availability；:623-675 _buildEmptyGuide 固定渲染 ChatCopy.noKeyGuide（prompts.dart:45-46 文案确为「对话能力需要先配置模型密钥…」）＋noKeyPrivacy＋「去设置」按钮，方法注释自称「无 …

### C04-1｜亲戚称呼反查与别名词表（ALIASES）未接入 Android（中·业务缺口·已核实）
- 位置：cc_helper_app/lib/core_logic/kit/kinship_data.dart:131-146（另涉 lib/agent/l1_kit_service.dart:830-894）
- 问题：小程序词表有 24 个称呼别名（父亲/姥爷/伯伯/姑妈…→词条 id）供称呼反查；Android 只移植了 14 个步进词，L1 的 kinChainOfTerm 在 lib/ 无任何调用方。用户说「姥爷」「伯伯」这类常用称呼只会得到「不认识」。
- 证据：docs/requirements/kit/prd.md:65（F-10 三能力含「称呼反查」）；docs/android/requirements/agent-tools.md:101（kit.kinship=关系链→称呼/反查）；miniprogram/i18n/kinship-data.js:125-138（ALIASES 24 词）；cc_helper_app/lib/core_logic/kit/kinship.dart:941（kinChainOfTerm 注释「供按称呼反查用」，grep 证实 lib/ 内无调用，仅 test/l1_go…
- 建议：把 ALIASES 逐条照搬为 kinship_data.dart 的 kinTermAliases；工具入参先查该表，命中即用 kinChainOfTerm(termId) 展开成原子链再走 kinResolve（两个 L1 函数都已有金样本钉住），并补「姥爷」「伯伯」金样本与走查用例。（工作量：小）
- 复核：逐点核实：①kinship_data.dart:131-146 的 kinChainAliases 恰 14 条步进词，lib/ 内 grep 无 kinTermAliases；②l1_kit_service.dart:839-855 逐词查 kinChainAliases→kinAtoms，未命中报「『X』不认识」并列出 14 个可用词；③kit_tools.dart:596-615 的 kit.kinship schema 只有 …

### C04-2｜进制转换的进制域检查与 L1 支持集不一致，报错文案误导（中·缺陷·已核实）
- 位置：cc_helper_app/lib/agent/l1_kit_service.dart:393-404,449-455
- 问题：桥接层只校验 2..36，而 L1 只支持 2/8/10/16/32/36：fromBase=3 等值必然失败，且统一文案「不是 3 进制能表示的数」把「不支持该进制」归咎于数值本身（该值其实是能表示的）。另外 _intArg 解析失败时静默折到缺省 10，权威实现对非法进制报 E_RADIX，存在按错误进制「成功」转换的歧路。
- 证据：l1_kit_service.dart:395（2..36 检查）、:403（错误文案）、:449-455（_intArg 返回 null → ?? 10）；dev_tools.dart:1715（devRadixBases=[2,8,10,16,32,36]）、:1830-1833（不在表内→E_RADIX）；miniprogram/utils/kit.js:2196-2210（DEV_RADIX_BASES.indexOf<0→E_RADIX）；F09-B2「解析失败一律 ok:false+错误码…界面说谎」（docs/requirements/k…
- 建议：检查改为 devRadixBases.contains(fromBase)&&devRadixBases.contains(toBase)，文案改为「进制只支持 2/8/10/16/32/36」；_intArg 解析失败时返回同一错误而不是静默用缺省 10。（工作量：小）
- 复核：逐处核对成立：l1_kit_service.dart:393-397 确只校验 2..36（生产注入 persisted_data.dart:1385=L1KitService），:399-404 对 L1 失败统一报「不是 $fromBase 进制能表示的数」，而 dev_tools.dart:1715/1831（实际路径 lib/core_logic/kit/）只支持 [2,8,10,16,32,36]、表外报 E_RADIX，k…

### C05-2｜weight.stats 的 MA7/较上次按窗口内记录计算，偏离 PRD「全部记录」口径（中·一致性·已核实）
- 位置：cc_helper_app/lib/agent/tools/weight_tools.dart:683-714（对照 cc_helper_app/lib/core_logic/weight/weight.dart:512-521）
- 问题：WeightStatsTool 先按 window（30/90 天）过滤记录，再用过滤后列表 take(7) 算 MA7、取 records[1] 算较上次；体重 PRD 明确「当前体重/较上次/MA7 使用全部记录」。当窗口内不足 7 条而全部记录足够时，MA7 与金样本口径的 L1 weightMa7（全部记录、canonical order，已移植且正确）数值不一致。
- 证据：weight_tools.dart:683-689（fromDate=窗口起点）、702-714（records.take(7) 求 MA7、records[1] 求较上次）；docs/requirements/weight/prd.md §6.5 B5.4 与 §6.8（「当前体重/较上次/MA7使用全部记录并明确标签。MA7仍为最近7条，不是7天」）；L1 权威镜像 weight.dart:414-430、512-521 实现正确但引用图扫描显示 lib 内零调用。
- 建议：weight.stats 中 MA7 与较上次改读全部记录（仓储加全量读取或直接消费 weightMa7/weightCanonicalOrder），窗口过滤只保留区间总变化与记录次数；补「最近 7 条跨越窗口起点」的边界用例。（工作量：小）
- 复核：亲自读 weight_tools.dart:684-714（fromDate=窗口起点、records.take(7) 求 MA7、records[1] 求较上次，均基于窗口过滤列表）与 persisted_data.dart:1164-1176（date 倒序+createdAt 倒序后再 fromDate 过滤）；PRD prd.md:190（§6.8「当前体重/较上次/MA7使用全部记录…MA7仍为最近7条，不是7天」）与 :1…

### C05-3｜outOfScope 词表含「基金/股票」：规则模式可记账句被误判为范围外（中·缺陷·已核实）
- 位置：cc_helper_app/lib/core_logic/rule/chat_rule_engine.dart:117-120、267-269
- 问题：respond() 在三个解析器之前先判范围外，而词表里的「基金/股票」同时是记账 invest 类关键词；带金额的记账句（如「买基金花了五百块」）会被礼貌拒绝为行情类话题，而不是进记账路径。
- 证据：chat_rule_engine.dart:117-120（_matchesOutOfScope 先于 expiry/ledger/weight 判定）、267-269（词表含 基金|股票）；rule_ledger_data.dart:155-157（基金/股票→invest 别名）、206-228（收入词含 理财/收益/分红）；现有测试只覆盖「今天股市怎么样」（test/core_logic/rule/chat_rule_engine_test.dart:71-73）。「买基金花了五百块」的误路由为静态推演，未实机执行。
- 建议：_matchesOutOfScope 加让位条件：句中同时命中记账动作词（记|花了|买|收入…）与阿拉伯/中文数字时不判范围外，交记账路径按金额判定；补「买基金花了五百块→ledger.add」用例。（工作量：小）
- 复核：逐条核实：chat_rule_engine.dart:115-120 确认 respond() 先判 _matchesOutOfScope 再进 expiry/ledger/weight；267-270 词表确含「基金|股票」，与 rule_ledger_data.dart:155-156 的「基金/股票→invest」别名重叠（发现引 155-157，157 行为「收益」，一行偏差实质无误）；206-228 收入词确含理财/收益/分…

### C06-2｜清空全部把体重单位/身高/目标重置为默认，与 AD-014「保留用户偏好」冲突（中·一致性·已核实）
- 位置：cc_helper_app/lib/storage/storage_service.dart:1934
- 问题：_finishCleared 构造清空后新库时保留 threshold/notify/dnd/analytics/continuousMode/deviceId，但 weightSettings 一律 `weightNormSettings(null)`——显示单位、身高、目标体重、目标日期被静默重置为默认（单位回落 kg）。AD-014 的裁定理由「偏好是用户配置而非业务数据，静默重置等于替用户改了设置」对这四个字段同样成立；用户设了「斤＋目标体重」后清空全部会悄悄回到公斤并丢失目标。偏好影子键 _writePrefs 也不含这些字段，重写影子救不回来。
- 证据：storage_service.dart:1916-1936（cleared 库字面量，:1934 weightSettings 归默认）、:1389-1398（影子键字段表无 weightSettings）；docs/android/history/decisions.md AD-014（「保留…等**用户配置**」）；需求稿 AUX-AC-22（01-analyst-requirements.md:1037「用户偏好保留（AD-014 口径不变）」）；J12 用例 test/storage/clear_journal_test.dart:726-7…
- 建议：_finishCleared 改为 `'weightSettings': db['weightSettings'] ?? weightNormSettings(null)`（从清空前的库原样保留），并在 J12 补一条「单位/目标跨清空保留」断言钉住；若主理人裁定单位属「模块数据」可清，再回落现状并登记口径。工作量小（半天内）。（工作量：小）
- 复核：逐点核实成立：storage_service.dart:1934 在 _finishCleared 中写死 weightNormSettings(null)（1918 行已取旧库 db 却未保留其 weightSettings，对照 :1274 为无旧库的 fresh 分支）；weight.dart:972-1009+28 证实其产出默认值（unit 回落 kg、身高/目标体重/目标日期全空）；:1389-1398 影子键确无 wei…

### C06-3｜密钥与 journal 的 .tmp 文件不进备份排除、清空全部也不清理残留（中·业务缺口·已核实）
- 位置：cc_helper_app/lib/storage/file_raw_store.dart:76
- 问题：FileRawStore 原子写先落 `<key>.json.tmp` 再 rename：密钥写入瞬间 .tmp 里是明文 key，clear_undo 的 .tmp 里是含 aiKey 槽的明文快照。两份备份排除规则只排三个 .json 名，不含 .tmp——系统云备份/设备迁移若恰在写入窗口采样，明文可被带走；写中途崩溃（writeAsString 后 rename 前）留下的 .tmp 永久残留，清空全部只删 7 槽的 .json 键、不删任何 .tmp，与「清空全部=密钥真的没了」的注释承诺不符。
- 证据：file_raw_store.dart:74-78（temp=`${file.path}.tmp`，成功路径 rename 消费、异常路径无清理，全仓无 .tmp 清扫点，grep 仅 file_raw_store.dart:76 与 todo_complete_action.dart:126 两处写出）；android/app/src/main/res/xml/backup_rules.xml:33-37 与 data_extraction_rules.xml:36-41/46-51（仅三个 .json 名）；clearSlots（storage_s…
- 建议：① backup_rules/data_extraction 两规则各补 `shelf-life-manager-v1_aikey.json.tmp` 与 `shelf-life-manager-v1_clear_undo.json.tmp` 两名；② 在 FileRawStore.remove 成功后顺带删同名 .tmp，并在 clearAll 的槽位删除循环后加一次 `*.tmp` 清扫（best-effort、失败不影响清空结论）。工作量小（半天内含用例）。（工作量：小）
- 复核：逐点核实全部成立：① file_raw_store.dart:74-78 确为「<key>.json.tmp + rename」，catch 只 return false 无清理，line 74 字符串原样写，settings/key_store.dart:108 明文 key 直传 write → 密钥写入瞬间 .tmp 为明文；② _clearAllInQueue（storage_service.dart:1571-1585）把含…

### C08-3｜编辑载入失败仍渲染空表单加保存条，返回必弹脏稿保护框（中·缺陷·已核实）
- 位置：cc_helper_app/lib/data_center/module_form_page.dart:286
- 问题：_loadForEdit 失败时只设 _errorText 和 _loaded=true（286-293 行），build 照常渲染全部空字段和可用的保存条（702-734、741 行），与该函数自述「读失败 → 如实失败页，不伪装空表单」（186 行注释）相悖；且失败路径不执行 _snapshot()，_snapshotted=false 时 _ctrl 不登记基线（105 行条件），_isDirty 对任何未动字段返回 true，返回必弹「放弃本次修改？」（329-360 行），尽管用户什么都没改。
- 证据：module_form_page.dart:186（自述不伪装空表单）vs :286-293（catch 只置 _errorText/_loaded）、:702-734（_loaded 后无条件渲染 _buildFields 与保存条）、:103-110（基线登记仅在 _snapshotted 后）、:139-147（_isDirty 对照空 _initialText）。
- 建议：编辑载入失败改渲染 DataCenterErrorState（无字段、无保存条，重试=重新载入），或失败路径也执行 _snapshot() 固定空基线并隐藏保存条。（工作量：小）
- 复核：亲读 module_form_page.dart 全文并逐点核实：186 行注释自述「读失败→如实失败页，不伪装空表单」，而 286-293 行 catch 仅置 _errorText/_loaded=true 且不调 _snapshot()，_snapshotted 保持 false（76/121-126 行），build 在 _loaded 后无条件渲染 _buildFields 全部空字段＋错误条＋可点保存条（702-734、7…

### C09-1｜设置页读取失败态不可达，存储降级时整页伪装成默认值（中·一致性·已核实）
- 位置：cc_helper_app/lib/settings/settings_page.dart:138-144
- 问题：控制器 _load() 捕获一切异常后返回携带 loadError 的 AsyncValue.data，而页面 async.when 的 data 分支不检查 state.loadError，直接渲染八分组；_buildFailure（「设置读取失败」+重试）所在的 error 分支因此基本不可达。信封损坏 / IO 错误 / 8 秒装载超时（bootstrap.dart:86-105 置 ioError 不可写）时，设置页显示密钥「未配置」、临期阈值「7 天」等默认值——密钥文件其实还在，只是读不出来。
- 证据：grep 全 lib/test 证实 loadError 只出现在 settings_controller.dart:73 与 settings_models.dart（定义与注释），settings_page.dart 零消费，test/settings/ 12 个测试文件无失败态断言；settings_controller.dart:70-76 catch on Object 返回 loadError 的 data；session.load() 已装载后缓存短路（agent/persisted_data.dart:103-105）不抛，读不出来态下…
- 建议：让失败真的走到失败态：_load 的 catch 里 rethrow（使 async.when 的 error 分支可达），或 _buildBody 前先判 state.loadError 渲染 _buildFailure；补一条组件测试：mock store.ensureReady 抛异常 → 断言「设置读取失败」与重试按钮可见。（工作量：小）
- 复核：逐环节亲自核实成立：settings_page.dart:137-144 的 data 分支直接 _buildBody 不查 state.loadError，_buildFailure（:186-213）只挂在 error 分支；settings_controller.dart:70-75 catch on Object 返回带 loadError 的 data；降级链全通（bootstrap.dart:35/86-105 8 秒超时…

### C10-2｜冷启动 widget 深链失效：openModule 落空，暂存分支不可达（中·缺陷·已核实）
- 位置：cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/MainActivity.kt:65
- 问题：冷启动（进程已死）点 widget 时，MainActivity 在 onCreate 的 configureFlutterEngine 里先 attachMainChannel 设好 sink、紧接着 consumeWidgetTargetFromIntent——此时 Dart 还没开始执行（FlutterActivity 的 Dart 入口在 onStart 才跑），fire-and-forget 的 `sink.invokeMethod("openModule",…)` 落在「无处理器」通道上被静默丢弃且不抛异常，于是 239 行 `pendingLaunchTarget = targ…
- 证据：MainActivity.kt:65-66（attachMainChannel 紧接 consumeWidgetTargetFromIntent）、227-240（仅 sink==null 或 invokeMethod 抛异常才 stash；MethodChannel 两参 invokeMethod 对 Dart 无处理器不抛）；WidgetProjectionNative.kt:58-64、119-123（stash 与 consumeLaunchTarget 的读写）；Dart 侧对冷启动契约的预期：lib/widgets/widget_proje…
- 建议：冷启动改为「只暂存、等 Dart 取」：configureFlutterEngine 里不再直接推送（或加 Dart 就绪握手——Dart install 时调一次 'dartReady'，原生置位后才允许推送），运行中深链（onNewIntent）维持现有推送；这样 consumeLaunchTarget 机制才真正生效。补一条冷启动深链的组件测试/模拟器走查项，并入 NR 真机清单。（工作量：小）
- 复核：亲自核实全部证据位置：MainActivity.kt:65-66/227-240（attachMainChannel 后立即 consumeWidgetTargetFromIntent；暂存仅 sink==null 或 invokeMethod 抛异常才走，239 行暂存现实不可达——sink 在 attachMainChannel:91 同步置非空，双参 invokeMethod 对活引擎不抛）、WidgetProjectionNa…

### C10-3｜移除一类 widget 的最后一个实例会误删共享投影文件，其余 widget 打回占位（中·缺陷·已核实）
- 位置：cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/CcWidgetProvider.kt:68
- 问题：AppWidgetProvider.onDisabled 是「该 provider 自己的最后一个实例被移除」时触发，而非「全 app 最后一个 widget 被移除」；基类在这里调用 WidgetProjectionNative.invalidate 直接删除六个域共用的唯一投影文件。用户若同时放了待办+笔记两类 widget，移除待办会把笔记 widget 也打回「打开应用后更新」占位（周期重画重读不到文件），要等下一次业务写入或回前台才恢复。
- 证据：CcWidgetProvider.kt:67-71（onDisabled → invalidate）；WidgetProjectionNative.kt:280-287（invalidate 删唯一共享文件 widget_projection.json）、293-302（updateAllWidgets 遍历六 provider，证明文件跨类共用）；占位分支 CcWidgetProvider.kt:104-113 只设文字不设背景/前景色，布局也无默认色（res/layout/widget_todo.xml 根节点无 android:backgroun…
- 建议：onDisabled 里改为先查 AppWidgetManager 六个 provider 的 appWidgetIds 是否全空，全空才 invalidate（或不删文件，让下一次提交自然覆盖）；占位分支顺带用 values/values-night 提供底色与文字色，避免裸文本浮在壁纸上。（工作量：小）
- 复核：逐条亲自核实：①CcWidgetProvider.kt:67-71 onDisabled 直调 invalidate；②Android 官方文档（webReader 抓 developer.android.com AppWidgetProvider）证实 onDisabled="sent when the last AppWidget instance for this provider is deleted"，per-provide…

### C11-1｜kit 六族工具层测试跑在过渡实现上，生产 L1KitService 零测试（中·可维护性·已核实）
- 位置：cc_helper_app/lib/agent/in_memory_data.dart:577；cc_helper_app/lib/agent/persisted_data.dart:1385
- 问题：生产装配 buildPersistedToolServices 注入 const L1KitService()（908 行），而全部工具层测试经 buildDefaultToolServices 注入 const TransitionalKitService()——两套独立实现、文案近乎逐字重复；grep 全 test/ 与 integration_test/ 无一处构造 L1KitService。kit.convert/dateDiff/bmi/randomPick/finance/text 六族在「生产代码路径」下的换算、单位分类、货币提示词与错误文案没有任何测试执行；金样本只钉 cor…
- 证据：lib/agent/persisted_data.dart:1385 `kit: const L1KitService()`；lib/agent/in_memory_data.dart:577 `kit: const TransitionalKitService()`；lib/chat/chat_controller.dart:152-153 注释「过渡期的内存实现保留给单测」；lib/agent/kit_service.dart:131 起与 lib/agent/l1_kit_service.dart:66-83 的 convert 双实现（如错误文…
- 建议：把工具层测试的 kit 注入统一改为 L1KitService（与 in_memory_data.dart:566-571 对 notes/habits「真实命令层+内存后端」的既有思路一致），保留 golden 与 core_logic 单测不动；若保留过渡实现则至少给 L1KitService 补一条与 kit_lunar_kinship_tools_test 同规格的逐值断言文件（工作量：小）
- 复核：逐点核实成立：persisted_data.dart:1385 注入 const L1KitService()（buildPersistedToolServices :1375）、in_memory_data.dart:577 注入 const TransitionalKitService()（:569）；我执行 grep -rn L1KitService test/ integration_test/ 零命中（exit=1），Tra…

### C12-2｜§1.4 关键守卫缺席批 9 交付门，裸色扫描因注释 #738 误报处红态（中·一致性·已核实）
- 位置：cc_helper_app/tool/scan_bare_colors.dart:36 与 docs/testing/cycles/2026-11-27-batch9/RESULTS.md §一
- 问题：开发计划把裸色扫描定为「关键守卫」，批 8 收口仍「守卫双绿」；批 9 各片检查点只记 analyze/测试，S8b 交付门表（RESULTS §一）完全没有守卫行，而当前裸色扫描实际退出码 1。红项 lib/notify/todo_alarm_bridge.dart:322 是注释里的「workmanager #738 同款教训」——issue 号被 3 位十六进制正则当色值命中（脚本口径明确「注释内命中同样计入违规」），属守卫脚本误报，不是真实裸色违规。守卫因误报转红后被静默移出门禁，无人登记。
- 证据：development-plan.md §1.4（行 101）「关键守卫：裸色值扫描脚本」；WORKING-CONTEXT.md:81 批 8 收口「analyze 0/守卫双绿」、:45 S8a 仅记 check_tokens 一致；RESULTS.md §一总门表无守卫行；简报基线「裸色值扫描 1 处：lib/notify/todo_alarm_bridge.dart:322（#738）退出码 1」；todo_alarm_bridge.dart:322 原文「workmanager #738 同款教训」；scan_bare_colors.dart:…
- 建议：修 scan_bare_colors.dart 正则：3 位命中要求至少含一个 a-f 字母（#738 纯数字不命中、#fff 照扫），或把该注释改写为「workmanager issue 738」；复绿后把两个守卫脚本（scan_bare_colors/check_tokens）加回 RESULTS 门表与 cc_helper_app/README 常用命令区，每片检查点重跑。（工作量：小）
- 复核：逐项核实均成立：①development-plan.md:101 原文确为「关键守卫：裸色值扫描脚本（批 0 建）」；②WORKING-CONTEXT.md:81 批 8 补测轮确记「693 绿/analyze 0/守卫双绿/aapt2=1」，:45 S8a 仅记「check_tokens.dart 71×2 一致」，批 9 段（行 35-46）S1~S8b 各片门禁只记 analyze/测试（S4 加 debug 构建、S8b 加 …

### C04-4｜手写解码器对畸形输入比权威宽松：\u 带符号与超长 UTF-8（低·一致性·已核实）
- 位置：cc_helper_app/lib/core_logic/kit/dev_tools.dart:277-287,546-580,696-739
- 问题：JSON 的 \u 转义用 int.tryParse(radix:16) 会接受 "\u+123"（V8 拒绝，应报 E_JSON），"\u-123" 使 writeCharCode 抛 RangeError 后被 devJsonFormat 的泛 catch 吞掉，position 取不到返回 -1/0/0；devUrlDecode 经无最短长度校验的 devUtf8String 把 %C0%80 解成 U+0000 返回 ok，权威 decodeURIComponent 会报错。两条路径都可经 kit.text 的 json_format/url_decode 到达。
- 证据：dev_tools.dart:282（int.tryParse）、:286（writeCharCode）、:63-66（泛 catch→devJsonPos 只认 position N）；dev_tools.dart:556-577（只查 >0x10FFFF 与代理区，无最短编码校验）；miniprogram/utils/kit.js:1414-1417（decodeURIComponent 语义）；金样本无此类输入（devJsonFormat#124-141、devUrlDecode#185-191）。writeCharCode/tryParse 的…
- 建议：\u 先用 ^[0-9a-fA-F]{4}$ 校验再解析；devUtf8String 增加最短编码长度校验（2 字节须 ≥0x80、3 字节 ≥0x800、4 字节 ≥0x10000）或仅对 URL 解码路径用严格变体，随后从 Node 补对应金样本。（工作量：小）
- 复核：逐点核实成立。①读 dev_tools.dart:277-287：int.tryParse(hex,radix:16) 接受带符号十六进制——读本机 SDK 源码 dart-sdk/lib/_internal/vm_shared/lib/integers_patch.dart:85-121 确认 _parse 接受前导 +/-(sign=0x2c-first) 且 radix16 解析携带符号（比发现所述更宽：\u 123 因 89/…

### C09-4｜模块级清空与清空全部成功后整页 reload 闪加载态（低·体验问题·已核实）
- 位置：cc_helper_app/lib/settings/settings_page.dart:1066
- 问题：模块级清空成功后调用 settingsProvider.notifier.reload()，而 reload() 先把 state 置为 AsyncValue.loading，async.when 的 loading 分支会把整页 ListView 换成中央「正在读取设置…」再换回来。清空记账/物品/体重等单键清空并不触碰任何设置状态（密钥、阈值、偏好都不变），这次整页刷新没有必要。
- 证据：settings_page.dart:1066 与 1101 两处 reload 调用；settings_controller.dart:105-108 reload 先置 loading；settings_page.dart:141 loading 分支整页替换为 _buildLoading。
- 建议：_clearModule 成功后去掉 reload；_clearAll 成功后若需刷新（密钥已清），用 _load() 的结果直接赋 AsyncValue.data，跳过 loading 态。（工作量：小）
- 复核：逐一亲读了全部证据位置：settings_page.dart:1066/1101 两处清空成功后确调 settingsProvider.notifier.reload()；settings_controller.dart:105-108 reload() 先置 const AsyncValue.loading() 再 await _load()（内含 ensureReady/keyStore.load/weightProfile 异步…

### C12-4｜仓库根 README 仍是小程序时期口径，工程 README 停在批 0（低·一致性·已核实）
- 位置：README.md:4、package.json:5、cc_helper_app/README.md:6
- 问题：根 README（514 行）自称「『保质期管家』小程序的项目仓库」并只描述小程序目录结构与四套验收闸，全文 0 处提及 cc_helper_app/Flutter/Android——仓库门面完全缺失当前主线；package.json description 仍写「微信小程序」；cc_helper_app/README.md「现状」表仍是「批 0 只落骨架与契约，不含业务实现」，引用的计划版本也停在 2026-11-22-1（现为 2026-11-25-1）。新读者/新会话从仓库入口得到的是错误的项目模型。
- 证据：grep -n "cc_helper_app|Flutter|flutter|Android|安卓" README.md 零命中；README.md:4「『保质期管家』小程序的项目仓库：需求文档（PRD）＋ 高保真可点击原型 ＋ 可运行的微信小程序工程 ＋ 四套自动化验收闸」；package.json:5 description；cc_helper_app/README.md:6「现状（批 0 · 环境预检与工程骨架）」、:3 引用 2026-11-22-1。注意 docs/README.md 的状态行滞后已在简报登记，本条指仓库根与工程 README…
- 建议：根 README 顶部加一段当前主线说明（主线=cc_helper_app/ Flutter Android 工程，入口 docs/README.md 与 development-plan.md；miniprogram/ 保留为业务规则权威与 npm test 回归源），package.json description 与 cc_helper_app/README 现状表同步到批 9 交付态；小程序目录结构说明保留为历史段。（工作量：小）
- 复核：逐项核实成立：①grep -n "cc_helper_app\|Flutter\|flutter\|Android\|安卓" README.md exit 1 零命中，wc -l 实测 514 行；自称「『保质期管家』小程序的项目仓库…四套自动化验收闸」引文逐字存在但实际在第 5 行（发现写 :4，第 4 行为空行，行号差一行不影响实质），全文确无当前主线任何提及。②package.json:5 description 实测为「CC …

### C12-7｜版本号自批 0 停留 0.1.0+1，九批交付无法以版本区分（低·工程卫生·已核实）
- 位置：cc_helper_app/pubspec.yaml:6
- 问题：pubspec 注释写明「批 0 骨架态固定，后续批次按发布节奏调整」，但批 9 验收 APK badging 仍 versionName 0.1.0（versionCode 1 未变）。九批构建共用同一版本号：实机出问题只能靠 SHA 而非系统应用信息辨认批次；NR-11 覆盖升级迁移只能以同 versionCode 覆盖装模拟，无法演练真实版本递增升级语义。
- 证据：pubspec.yaml:5-6「批 0 骨架态固定，后续批次按发布节奏调整 / version: 0.1.0+1」；docs/testing/cycles/2026-11-27-batch9/DELIVERY.md:29 与 REAL-DEVICE-MATRIX.md:14 均记 versionName 0.1.0。
- 建议：用户实机验收前按发布节奏提版（如 0.2.0+9 或 versionCode 随批次递增），并同步更新 REAL-DEVICE-MATRIX/DELIVERY 的 badging 记载。（工作量：小）
- 复核：亲自核实全部证据位置：pubspec.yaml:5-6 注释与 version: 0.1.0+1 原文一致；批 9 DELIVERY.md:29/RESULTS.md:15/REAL-DEVICE-MATRIX.md:14 及批 8 RESULTS.md:33 均记 versionName 0.1.0；git log --follow 显示 pubspec.yaml 仅批 0（f4ef823）与批 6（bc7c92b）两次提交被改，批…

### 样式

### S03-4｜到期方式切走后生产日期残留，重开表单模式被误判回旧方式（高·缺陷·已核实）
- 位置：cc_helper_app/lib/data_center/module_form_page.dart:519
- 问题：_saveExpiry 在 mode != 'prod' 时清空 shelfLife/openDate/directExpiryDate，唯独 productionDate 沿用 existing 保留（:519）。于是「生产日期+保质期」件改成「直填到期日」保存后，再进编辑表单会被 _dateModeOf（:296-300，productionDate 非空即判 prod）误判回 prod 模式：看不到已存的直填到期日，保质期显示为空；此时直接保存会被「保质期要是 1 到 9999 之间的整数」拦住（:377-380），若用户随手补个保质期，effectiveExpiryDate 取各组最…
- 证据：module_form_page.dart:296-300、:514-530（mode!=prod 时 productionDate: existing?.productionDate，其余组清 null）；expiry_rules.dart:38-52（prod 组=productionDate 且 shelfLifeValue 均非空才参与 min）；往返编辑无组件测试覆盖（grep test 无此场景）。
- 建议：两处取一：_saveExpiry 在 mode != 'prod' 时同样置 productionDate 为 null（与 openDate/directExpiryDate 对称）；或 _dateModeOf 改为优先判 directExpiryDate 非空。补一条「prod→direct 保存→重开表单→原样保存」组件测试锁行为。（工作量：小）
- 复核：逐处亲读核实：module_form_page.dart:296-300 _dateModeOf 确为 productionDate/shelfLifeValue 非空即判 prod，:199 编辑装载用它定 dateMode，:202-210 生产日期回填、shelfLifeValue 为空保质期填空串、直填日期虽读入控制器但 :1147-1188 仅在 direct 模式渲染该字段（prod 模式不可见）；:514-530 _sa…

### S01-1｜强确认对话框未按 §2.5 排版：标题/正文字号与「不可撤销」危险色缺失（中·一致性·已核实）
- 位置：cc_helper_app/lib/settings/settings_widgets.dart:565-576
- 问题：showStrongConfirm 是全 app 唯一强确认组件（清空全部、模块清空、清空对话历史都走它），标题与范围正文直接用 AlertDialog 默认样式（M3 headlineSmall≈24/400、bodyMedium 14），「此操作不可撤销」行与普通范围行同一样式，未标 --danger。规格要求标题 17/700、范围正文 13、不可逆行内 --danger。
- 证据：settings_widgets.dart:566-576 `AlertDialog(title: Text(title), content: Column(...for line in scopeLines) Text(line))` 无任何样式覆盖；theme/app_theme.dart:122-131 的 TextTheme 未设 headlineSmall，AlertDialog 标题落到 M3 默认（≈24/400）；docs/design/design-spec.md:131「‘此操作不可撤销’行内--danger」、:134「标题17/…
- 建议：在 showStrongConfirm 内给 title 套 17/700/--text、scopeLines 套 13/--text-sub，并新增 irreversibleLines（或识别含「不可撤销」的行）以 --danger 渲染；深浅两档走 tokens，无需改调用方文案。（工作量：小）
- 复核：亲自核实：settings_widgets.dart:554-576 的 showStrongConfirm 确为 AlertDialog(title: Text(title), content: Column(Text(line))) 零文字样式覆盖，无不可逆行参数；全 lib 共 5 处调用全为删除/清空强确认门（settings_page.dart:283/1041/1071、module_detail_page.dart:60…

### S02-1｜回到最新浮钮未实现 AD-028 停靠避让，仍以覆盖层压在消息流上（中·一致性·已核实）
- 位置：cc_helper_app/lib/chat/chat_page.dart:283-291（另 444 行）
- 问题：浮钮用 Stack+Positioned(right:12,bottom:12) 直接覆盖在消息流上层，上滚时可见卡头右缘的状态/成功胶囊（含 §2.10 精简日期卡同族）会被压住；AD-028 是用户确认门选定「位移避让」的批 9 增量条款，消息流尾部也无「40视觉＋12dp」净空。
- 证据：design-spec.md:147（§2.7 b9-2 增补：停靠点不得压住卡头右缘胶囊，相交则纵向上移，必要时尾部预留净空，位移基准=输入区上方右缘、水平随 16dp 边距）；原型 styles.css:501-507 的 .fab-dock 注释明写「AD-028 位移避让……浮钮只画在此带内，任何滚动偏移都不压消息内容/卡头胶囊」；实现 chat_page.dart:283-291 为 Stack 覆盖、ListView padding 仅 bottom 12（chat_page.dart:444），全 chat/ 无任何避让逻辑（grep 避…
- 建议：照原型做法把浮钮从覆盖层改为消息流与 ChatComposer 之间的固定停靠带（Column 插入 fab-dock 兄弟节点，可见时占 40+12dp，不参与滚动），right 同步 12→16；若坚持覆盖形态，则需按 §2.7 计算可见卡头行做纵向上移并在尾部预留 52dp 净空。（工作量：中）
- 复核：逐位核实：①实现确为覆盖层——chat_page.dart:283-291 是 Stack[Positioned.fill(_buildFlow), Positioned(right:12,bottom:12,ScrollToLatestFab)]，行号与发现完全吻合；chat_page.dart:444 ListView padding 为 fromLTRB(16,12,16,12)，底部仅 12 无 40+12 净空；scroll…

### S02-3｜今日简报默认只露三块，体重块被折叠进「展开全部字段」（中·一致性·已核实）
- 位置：cc_helper_app/lib/chat/widgets/result_card.dart:196-208（配合 lib/agent/briefing.dart:347-369）
- 问题：简报四块（物品/今日记账/待办/体重）走通用 CardField 列表，命中结果卡「默认≤3行」规则，体重块默认不可见；版式是 label/value 行而非 §2.4 的默认 2×2、--surface-2 底 12dp 圆角块。每日首屏的简报因此缺一块。
- 证据：design-spec.md:126（§2.4：默认2×2块、--surface-2底、12dp圆角与内边距，四块=物品/今日记账/待办/体重）；briefing.dart:354-361 把四个 BriefingItem 全部放进 fields；result_card.dart:198 take(3)；截图 .walkthrough-s8b/01-fresh-coldstart.png 与 02-compose-cjk-paste.png 均只见「物品/今日记账/待办＋展开全部字段」。
- 建议：在 ResultCard 给 CardModule.briefing 加专用分支：四块默认全显、2×2 网格（窄屏/大字号纵排），块用 --surface-2 底 12dp 圆角内边距，不走通用 ≤3 行折叠。（工作量：小）
- 复核：逐处亲读核实：(1) result_card.dart:196-208 的 _fields 确为默认 `card.fields.take(3)`（:198）＋「展开全部字段」按钮（:204），build 主路径 :91 对所有含 fields 的卡走该通用路径；全文件仅有的三处 CardModule.briefing 分支（:531/:555/:579）只定 accent 色/模块名「简报」/图标，无任何布局分支，chat 层也无其他…

### S02-4｜深色档未读角标红底白字违反 §7.3，白字对比度仅约 2.5:1（中·一致性·已核实）
- 位置：cc_helper_app/lib/chat/widgets/scroll_to_latest_fab.dart:64-84
- 问题：角标两档都画 --danger 底＋#FFFFFF 字；§7.3 明文深色档应为 --danger-bg 底＋--danger 字＋--line-danger 描边、「不沿浅色红底白字」。深色 --danger=#E08C82 上白 11px 小字对比度约 2.55:1，低于 4.5:1。
- 证据：design-spec.md:416（§7.3：暗色未读角标用 --danger-bg 底＋--danger 字＋--line-danger 描边，不沿浅色红底白字）与 :147（角标两主题按 §7.3）；app_tokens.dart:149（深色 danger=#E08C82，静态算得白字对比≈2.55:1）；原型 styles.css:717-720 深色 .fab-badge 即 danger-bg/danger/line-danger；实现 scroll_to_latest_fab.dart:71-81 无亮度分流。
- 建议：角标按 Theme.brightness 分流：浅色保持 danger 底白字，深色改 danger-bg 底＋danger 字＋1dp line-danger 描边（照 §7.3 与原型）。（工作量：小）
- 复核：亲自核实全部证据链：scroll_to_latest_fab.dart:64-84 角标两档均画 tokens.color('danger') 底（:72）＋字面量 #FFFFFF 字（:80），无亮度分流无描边，且全库仅此一处实现（chat_page.dart:286 唯一引用）；design-spec.md:416 明文「暗色未读角标用 --danger-bg 底＋--danger 字＋--line-danger 描边，不沿浅色红…

### S03-1｜物品域缺「先别提醒/恢复/标记已处理」状态操作与已处理筛选、分类管理（中·业务缺口·已核实）
- 位置：cc_helper_app/lib/data_center/module_detail_page.dart:176-181
- 问题：物品详情动作只有「编辑/删除」两枚；列表筛选 chips 只有 全部/已过期/即将到期/时间充足（module_list_page.dart:223），没有「已处理」入口，已处理物品混在主列表且行值也不显示已处理/先别提醒（data_center_controller.dart:880-891）；全 DC 亦无分类增改删入口。表单只在编辑时原样保留 ackAt/handledAt（module_form_page.dart:528-529），用户无法在本地改变它们——无 key/断网用户因此没有任何可用入口（对话 expiry.ack/handle 走 agent 流程，expiry_too…
- 证据：批9需求稿 §9.2 管理矩阵（docs/android/requirements/batch9-draft/01-analyst-requirements.md:697）「物品 | … | 先别提醒 / 恢复 / 标记已处理；分类增改删」，AUX-AC-24 同稿 :1039 要求「按 §9.2 适用矩阵分别执行新增、查看、编辑、状态操作与删除」；design-spec.md:228（§4.3 物品行）；原型 app.js:1146/1164 有「已处理」chip、ack/handled 切换钮与「管理分类」入口；实现侧 module_detail_…
- 建议：详情页给物品域补「先别提醒/恢复提醒」「标记已处理/恢复管理」两枚切换钮（走 PersistedExpiryRepository.update 既有 ackAt/handledAt 序列化，handle 建议沿对话口径带后果说明确认）；列表筛选补「已处理」chip、expiryRow 行值补「已处理/先别提醒」状态；分类增改删沿 F-04 另立入口。状态操作＋已处理筛选约 1~2 天，分类管理另计 1~2 天。（工作量：中）
- 复核：逐点核实全部成立：module_detail_page.dart:175-181 物品详情动作仅编辑/删除两枚；module_list_page.dart:223 筛选 chips 无「已处理」；expiry_rules.dart:107-127 statusOf/expiryStatusLabel 与 filterExpiry（data_center_controller.dart:828-844）均不读 ackAt/handled…

### S03-2｜待办表单与详情缺「基础提醒点/免打扰后目标/当前状态」可读预览（中·体验问题·已核实）
- 位置：cc_helper_app/lib/data_center/module_form_page.dart:1289-1293
- 问题：待办表单选完提醒后只有一句静态免责文案（「计划是否建立由提醒引擎判定…」），没有按所选日期/时刻即时算出的可读预览；详情页「提醒」字段只显示模式名（如「提前 10 分钟」，module_detail_page.dart:888-892），看不到基础提醒点、免打扰后目标与排程当前状态。走查截图 .walkthrough-s8b/22-deeplink-detail-1630.png（截止 2026-11-28 16:30、提醒提前 10 分钟）同样只有模式标签。
- 证据：design-spec.md:290（§4.7）「选择后立即给可读预览：『截止 / 提醒选择 / 基础提醒点 / 免打扰后目标 / 当前状态』，保存后同样在卡片/详情可展开查看」；grep data_center/ 与 result_card.dart 均无「基础提醒点/免打扰」字样；.walkthrough-s8b/22-deeplink-detail-1630.png 实拍详情字段集。
- 建议：把 S4 发布门的计划计算（基础点→DND 顺延→资格状态）抽一个可供 UI 调用的纯读函数：表单在截止/提醒任一变化后展示同源三行预览（尚不可算时如实说原因），详情「提醒」字段下展开同源预览；文案沿 §4.7 状态表。（工作量：中）
- 复核：逐条核实：①module_form_page.dart:1289-1293 确为唯一一条静态 _hintLine（「计划是否建立由提醒引擎判定…」），grep 该文件无 DateTime.now/计算/preview，表单无任何按所选日期/时刻算出的预览；②module_detail_page.dart:888-892 的「提醒」字段取 reminderLabel（data_center_controller.dart:597-629…

### S04-1｜通知组缺「待办提醒」总开关，「到期提醒」只控物品链（中·业务缺口·已核实）
- 位置：cc_helper_app/lib/settings/settings_page.dart:308
- 问题：设置页通知组只有一行总开关「到期提醒」（描述“关闭后不再推送到期提醒与补报”），实际只作用于物品到期链（alert_orchestrator.dart:164 读 db['notify']）；todo 提醒的发布门八关（publish_gate.dart:125-179）不检查任何应用内总开关，全 lib 只有 background_scan.dart:217 一处读该键 → 用户没有整体关闭待办提醒的入口，也与“物品/待办到期提醒分开标名”不符。
- 证据：docs/design/design-spec.md §3.2（“物品到期提醒与待办到期提醒分开标名…总开关默认开为专业候选 AUX-AC-19”）；docs/android/requirements/batch9-draft/01-analyst-requirements.md:780（通知组变化“+ 待办到期提醒开关、全局默认提醒方式”）；docs/android/architecture/batch9-engineering-design.md:157（“通知组 + todo 提醒开关与全局默认行”）；AC-MATRIX.md:119 给 AUX…
- 建议：通知组加「待办提醒」开关行（新轻偏好键 + publish_gate 增一道总开关门 + 设置层用例），并把「到期提醒」行改标「物品到期提醒」；同步修正 AC-MATRIX AUX-AC-19 的证据描述（或补齐用例后再声明）。（工作量：中）
- 复核：逐处亲读核实：settings_page.dart:304-395 通知组行清单为「到期提醒（总开关）/免打扰时段/免打扰开关/今日简报/待办提醒方式/系统通知权限/准时提醒」，确无「待办提醒」开关行且「到期提醒」未分开标名；alert_orchestrator.dart:164 总开关仅在物品扫描链；publish_gate.dart:125-179 八关（存在/revision/DST/generation/时间窗/DND/权限+…

### S04-6｜「导出 App 备份」说明漏写不含对话历史（中·一致性·已核实）
- 位置：cc_helper_app/lib/settings/settings_page.dart:828
- 问题：行描述“JSON 信封含六类业务数据与偏好；不含密钥”没提对话历史；§3.2 明确 App 备份“不含key/对话历史”，信封实现确实只有 14 键业务数据+偏好（无 chat 键）。对话历史是用户最在意的数据，漏写易被当作已随备份导出。
- 证据：docs/design/design-spec.md §3.2（App备份“含六类业务数据与既有偏好、不含key/对话历史”）；settings_page.dart:826-830（导出行描述）；lib/storage/backup.dart:14-15、118-120（14 键信封=12 键+notes+habits，不含密钥/对话历史）；对照 settings_page.dart:1079 清空全部确认框已写明“不会被清掉：…对话历史”。
- 建议：行描述补成“…与偏好；不含密钥与对话历史”，与清空全部确认框的如实口径对齐；_pickExportChannel 底部 sheet 的说明句（:982）可同步补半句。（工作量：小）
- 复核：逐处核实：settings_page.dart:828 行描述确为「JSON 信封含六类业务数据与偏好；不含密钥」，未提对话历史；design-spec.md:188 §3.2（:198）明确「App备份含六类业务数据与既有偏好、不含key/对话历史」；信封实现经 core.dart:1213-1227（11 键）+storage_service.dart:2061-2074（+todo/notes/habits）=14 键、无 ch…

### S05-1｜笔记/习惯结果卡「查看」落在数据中心首页而非该条详情（中·缺陷·已核实）
- 位置：cc_helper_app/lib/chat/chat_page.dart:678
- 问题：卡片「查看」的模块映射 _moduleOf 只认 expiry/ledger/todo/weight，'notes'/'habits' 走 default 返回 null 后统一 pushNamed('/data-center') 首页；四旧域深链正常、批 9 两个新域点「查看」进的是六入口首页而非该条详情，与规格「查看直达本地详情」不符。
- 证据：chat_page.dart:553-569（view 动作分发）、678-691（_moduleOf 无 notes/habits 分支）；notes_tools.dart:311/386/523、habit_tools.dart:273/628 均以 'notes'/'habits' 构造 viewAction；design-spec.md §2.3 第6条与 §4.1「卡片查看可按稳定身份直达详情」。
- 建议：在 _moduleOf 补两个分支：'notes' → DataCenterModule.notes、'habits' → DataCenterModule.habits（ModuleDetailPage 已支持六模块），深链即可直达详情。（工作量：小）
- 复核：逐点核实成立：chat_page.dart:553-569 view 动作在 _moduleOf 返回 null 时 pushNamed('/data-center')，678-691 _moduleOf 仅认 expiry/ledger/todo/weight、无 notes/habits 分支；card_helpers.dart:62-66 viewAction 生成 {'module','id'} payload；notes_t…

### S05-4｜设置通知组缺「待办到期提醒」标名与全局默认时间策略（中·业务缺口·已核实）
- 位置：cc_helper_app/lib/settings/settings_page.dart:304
- 问题：通知组只有「到期提醒」（描述为到期提醒与补报，即物品）开关＋「待办提醒方式」（静默/有声）；规格要求物品/待办提醒分开标名并新增待办全局默认时间策略，AUX-AC-19 候选的待办提醒总开关也未落——AD-018「全局默认＋单条覆盖」的时间维度没有任何全局入口，单条表单只能显示『跟随全局（未单独配置）』却无全局值可看。
- 证据：settings_page.dart:308-396（通知组全部六行）；grep settings 仅 silent/sound 无时间策略（settings_controller.dart:188、settings_store.dart:64、settings_models.dart:145）；design-spec.md §3.2 通知行「物品到期提醒与待办到期提醒分开标名…新增待办全局默认时间策略与静默/有声默认」。
- 建议：通知组补「待办到期提醒」开关（默认开，候选口径落 settings_store）与「待办默认提醒时机」选择行，并与待办表单「跟随全局（当前：××）」显示同源。（工作量：小）
- 复核：亲自核实全部证据：settings_page.dart:304-398 通知组 7 行确无「待办到期提醒」开关与时间策略行（发现写「六行」实为 7 行，小误记不影响实质）；设置层仅 todoSoundDefault（silent/sound，settings_controller.dart:188-191、settings_store.dart:64-66、settings_models.dart:145-147），时间默认硬编码（t…

### S05-5｜降级横幅「重试」只清未读角标，无任何重试动作（中·体验问题·已核实）
- 位置：cc_helper_app/lib/chat/chat_page.dart:426
- 问题：断网/LLM 降级时横幅「重试」的 onAction 调 markRead()，而 markRead 只把 unread 清零，不触发连通性探测、不重发任何消息；用户点击后没有任何可见反馈，横幅只能等下一条消息的结果被动恢复。
- 证据：chat_page.dart:426-436（offline/llmDegraded → markRead()）；chat_controller.dart:528-531（markRead 仅清 unread）；design-spec.md §2.8「断网标…＋重试；恢复才消失」。
- 建议：重试改为触发一次轻量连通性探测或重发队列首条，探测期间给「正在重试…」反馈，失败保持横幅原文案不变。（工作量：小）
- 复核：亲自读了全部证据位：chat_page.dart:426-436 确认 offline/llmDegraded 分支只调 markRead()（432 行，注释自称「重试」）；degradation_banner.dart:93-102 确认两态按钮文案均为「重试」；chat_controller.dart:527-531 确认 markRead 仅在 unread>0 时清零，无探测/重发逻辑（其本职是「回到最新→清角标」，另三处调…

### S01-2｜对话顶栏品牌字未用衬线且顶栏缺下缘 --line，三处页头两种字体（低·一致性·已核实）
- 位置：cc_helper_app/lib/chat/chat_page.dart:328-334
- 问题：「CC Helper」品牌字的 TextStyle 只有 fontSize/weight/color，无衬线 fontFamily；设置页（SettingsPageTitle）与数据中心页头（DataCenterAppBar）标题都带 serif 栈，唯独对话顶栏（第一视觉锚点）是黑体。另外 AppBar 无下缘 1dp --line 分隔。
- 证据：docs/design/design-spec.md:87 §2.1「左品牌“CC Helper”衬线20/700/--text」「顶栏56dp：底--bg、下缘--line」及 §1.1 衬线范围含品牌标记；chat_page.dart:328-334 无 fontFamily（对照 settings_widgets.dart:632-633、data_center_widgets.dart:484-485 均有 fontFamily:'serif'+serifStack）；grep chat_page.dart 中 "line'" 零命中，确认无下…
- 建议：品牌 TextStyle 补 fontFamily:'serif' 与 AppFontScale.serifStack（与另两处页头同写法）；AppBar 增加 bottom: PreferredSize(height:1, color: --line)。（工作量：小）
- 复核：全部证据点亲自核实：①chat_page.dart:327-334 品牌字 TextStyle 确无 fontFamily；settings_widgets.dart:632-633（SettingsPageTitle）与 data_center_widgets.dart:484-485（DataCenterAppBar）确有 fontFamily:'serif'+serifStack，行号与发现精确一致；全 lib 仅 4 处用 A…

### S01-5｜result_card 圆角全部裸数字未走 tokens.radius，含 6dp 超出圆角六档（低·可维护性·已核实）
- 位置：cc_helper_app/lib/chat/widgets/result_card.dart:67,159,186,247,318-324,484-490
- 问题：核心组件结果卡的卡容器 22、胶囊 999、候选行 12、展开钮 8、危险钮 999 全部写 BorderRadius.circular(数字)，而 tokens.radius('r-xl'/'r-pill'/'r-sm'/'r-xs') 解析通道已在 settings/data_center 组件使用；卡头图标位圆角 6 不在圆角六档（8/12/16/20/22/999）内。改令牌值时该卡不会跟着变，卡片 22 圆角出现两套写法。
- 证据：result_card.dart 上述行均为裸数字（:67 circular(22)、:159 circular(6)、:186/:484-490 circular(999)、:247 circular(8)、:318-324 circular(12)）；app_tokens.dart:259 提供 radius() 通道；settings_widgets.dart:61、data_center_widgets.dart:112 等同批组件走 tokens.radius；design-tokens.md §2.1 圆角六档在 71 令牌内、§2.3 用…
- 建议：result_card 内圆角统一改 tokens.radius('r-xl'/'r-pill'/'r-sm'/'r-xs')；模块 badge 的 6dp 收敛到 r-xs(8) 或在设计席登记新档后再用。（工作量：小）
- 复核：逐点核实成立：result_card.dart:67 卡容器 circular(22)、:159 卡头 20×20 模块图标位 circular(6)、:186 _pill 胶囊 circular(999)、:247 _expandButton circular(8)、:318/:324 候选行 circular(12)、:484/:490 危险钮 circular(999)，grep 确认该文件 tokens.radius 零处；a…

### S04-4｜widget 页脚「更新于」只给时刻不含日期（低·一致性·已核实）
- 位置：cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/CcWidgetProvider.kt:268
- 问题：formatMillis 用 getTimeFormat 只输出“8:33 PM”式时刻；§6.4 要求更新于=computedAt“含日期/必要时区”。陈旧态页脚会拼成“更新于 8:33 PM · 上次计算于 2026-11-27，可能不是当前数据”（:237），前半句无日期指向，易被读成当天时刻。
- 证据：CcWidgetProvider.kt:268-275（getTimeFormat）、:225-238（页脚拼接）；docs/design/design-spec.md §6.4（“更新于=真实数据计算时间computedAt（含日期/必要时区）”，约 line 381）；截图 .walkthrough-s8b/11-widget-baseline-3rows.png、18-widget-after-complete.png 页脚。
- 建议：改为含日期时间的格式（如 getDateFormat+getTimeFormat 拼接或 “M/d HH:mm”）填入 widget_updated_at，使陈旧态整串自洽；资源占位符不变，仅改 formatMillis。（工作量：小）
- 复核：亲自核实：CcWidgetProvider.kt:268-275 formatMillis 确用 android.text.format.DateFormat.getTimeFormat（仅时刻，异常回落 millis 原值）；:225-238 footerText 确拼「更新于 %1$s」＋陈旧时「 · 上次计算于 YYYY-MM-DD，可能不是当前数据」（widget_strings.xml:30/33），与发现描述逐字一致；de…

### S05-8｜「清空全部数据」确认未写明保留用户偏好（AD-014）（低·一致性·已核实）
- 位置：cc_helper_app/lib/settings/settings_page.dart:1074
- 问题：强确认只列「会被清掉：…密钥与临时状态」「不会被清掉：应用本身与对话历史」，未提设置与偏好（显示单位、临期阈值、免打扰、各开关）保留；AD-014 是有意保留偏好，面对不可逆操作时范围说明不完整，用户可能以为全部设置一并清掉。
- 证据：settings_page.dart:1073-1082（scopeLines 三行）；design-spec.md §3.2 数据组「清空全部…保留用户偏好（AD-014），强确认逐项列范围」；decisions.md AD-014。
- 建议：scopeLines 增补一行「不会被清掉：设置与偏好（显示单位、临期阈值、免打扰、各开关）」。（工作量：小）
- 复核：亲自核实：settings_page.dart:1073-1082 强确认 scopeLines 恰三行，「不会被清掉」只写应用本身与对话历史，确无设置/偏好保留行；design-spec.md:198（§3.2 数据组）原文含「保留用户偏好（AD-014），强确认逐项列范围」；decisions.md:20 AD-014 保留偏好且依据 OV-6（overview.md:118「确认文案写清范围」），并明示与小程序 finishCl…


## 六、看起来像问题但不建议再动

- C02-6（notes.update 把 title:null 当清空标题）复核状态为「未复现」，不入路线；待复现证据或校验器确认放行显式 null 后再按原建议处理。
- C12-1（批 9 变更未提交、77 个未跟踪文件无 git 对象副本）状态为「已有定论」，按规则不入路线；是否本地 commit 留底、何时 push 由负责人自行裁定，会话不自动提交。
- 数据中心到期表单「只表达单模式」是既有设计：完成 now 中对称化修复（S03-4/C08-2）后，是否支持多组并存待设计裁定，不要先自行扩大表单能力。
- C12-1｜批 9 全部实现仍未提交，77 个未跟踪文件无任何 git 对象副本：docs/testing/cycles/2026-11-27-batch9/DELIVERY.md:92（§十工作区状态）；docs/development/handoffs/2026-11-27-batch9/README.md:25（§三代码基线：未提交工作树、未 commit/push）、:50（§六提交策略：…

## 七、没有覆盖到的部分

- 未重新构建 release 包、未跑 aapt2 图标门禁：这是交付门而不是评审对象，本次没有改代码；批 9 交付门日志在 docs/testing/cycles/2026-11-27-batch9/
- 未启动模拟器或真机做新一轮走查；样式结论依据代码、设计规格与既有截图（.walkthrough-s6、.walkthrough-s8b、原型截图）
- cc_helper_app/integration_test/ 下的三个集成测试未运行（需要设备或模拟器）
- 需要有效密钥的真实大模型链路未验证
- miniprogram/ 只作为业务规则权威被对照，没有逐页评审它的前端代码；npm run check 系列小程序期自检脚本未运行

---
来源：工作流运行 dwfrun-fde20ac2-fe57-4c5d-9fc3-658086611dc2。每条已核实的发现都由一位没有参与审阅的复核员重新读证据确认；未复现与未复核的条目见附录。