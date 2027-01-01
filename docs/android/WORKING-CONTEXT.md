# Android 改造工作共识（唯一恢复入口）

> **工程边界更新（2026-11-30）**：本仓清理了小程序页面、微信 IDE 工程配置（本机忽略文件除外）、旧 Node 页面回归套件和专属工具链。Android L1 金样本所需的纯逻辑 JS 与词表已归档至 `cc_helper_app/tool/l1_golden/source/`，Node 生成器和 fixtures 均位于 `cc_helper_app/tool/l1_golden/`。这份快照只服务兼容性对照；历史小程序规则继续由 `docs/requirements/` 中的 PRD/F-AC 提供，不代表小程序工程仍在本仓运行。

## 对话架构调整（2027-01-01，待办和闹钟、日程、记账、笔记、物品、习惯、体重、睡眠、预算、订阅、定时任务和工具箱可分别启用）

[AI 理解业务请求，本机核对和执行](architecture/2027-01-01-ai-action-design.md)是自然语言业务操作的新设计入口。AI 理解原话和改口，本机校验结构化草稿、计算和查询，用户核对实际效果，执行器按权限和确认结果保存。已支持新增待办、独立闹钟、日程和单笔收支，确认前可以改口。已有的非重复日程可按原标题查找并修改。笔记支持查询、新建、追加和修改。物品支持查询、新增、改名、改分类和调整期限。两类记录都可按当前列表序号选择，确认后写入，版本冲突时须重新核对。业务理解模型只接收当轮原话和固定说明。

习惯已支持每日目标、查询、当天打卡和饮水、运动累计。每周目标需用户明确改成每天。体重已支持记录、查询及确认后删除上月最高值，遇到并列先由用户选定，提交时核对并列名单。睡眠已支持记录、查询上周最晚入睡和接续追问时长。已保存的记量不通过改口再次累计。

预算与订阅各自授权，旧记账授权不包含这两项。只支持设置和查询周期总预算，分类预算和金额阈值不保存。订阅可登记、查询、暂停和恢复，重名先选。覆盖预算和切换订阅状态时，写入队列内复核预览对应的数据。两项查询都可能补生成待确认账单，先提示用户确认，不会自动入账。

定时任务支持发提醒、建待办和建日程。启用、暂停、恢复和立即执行都先确认，补跑需另行确认。后台依靠本机扫描，不保证准点。工具箱四类共 29 项由本机计算，五个交互工具支持直接打开页面。两项分别授权，模型不可用时提示手动入口。

设置 → AI 能力 → 意图识别，选择模型后按需开启各项。未分配意图模型时可在 AI 工具调用中开启。各项默认关闭，旧授权不包含新增用途。待办、日程等新增请求在模型不可用时可尝试一次离线处理。笔记问答和摘要、物品处理和恢复、多笔账目、修改已保存账目等保留原入口。

[待办与闹钟真机验证](../testing/2027-01-01-ai-reminders.md)已覆盖小米手机本机模型、连续改口、权限不足、双确认、精确排程和一次短时响铃。撤权后旧确认失效由自动化测试覆盖。模型提取中文时间字段，本机只校验和换算这些字段。固定提醒缺少时段时单独追问。样本中模型调用轮次的中位耗时仍有 15.29 秒。后续需要用独立口语样本、实际语音输入和已获授权的云端配置分别验证。

## 模型管理与调用（2026-12-31）

设置中通过模型管理安装模型或接入供应商，再到 AI 能力为 19 项用途直接选择模型。旧自动模式和单密钥配置需要重新分配。Zipformer 已改为按需下载。升级、隐私边界和复测入口见[模型管理与调用验收](../testing/2026-12-31-model-routing.md)。

## 曜石灵岛当前设计（2026-12-23）

本轮原型和需求待用户确认。入口、图片和单正式包安排见[开发计划](../development/plans/2026-12-20-obsidian-island-development-plan.md)，E 款早晚报见[主动能力需求](requirements/proactive.md#2-早报与晚报待确认)。新版移除不记模式及其状态、指令、历史或记忆写入分支，个人记忆仍可单条查看、停用和忘记。真机验收在确认并完成 Flutter 开发后执行，目标包为 `com.cchelper.app`。下方隔离包授权、旧入口与计数属于历史记录。

## 个人代理功能入口（2026-12-16 历史基线）

截至 2026-12-16，PA-0A 至 PA-4A 均已落地；PA-4A 完成时真机验收尚未执行。用户现已按 AD-056 授权本轮使用已连接的真实 Android 测试设备（仅 MCP GUI）执行 PA-4A 验收，禁止本机模拟器/AVD与远程云设备；仅操作隔离包 `com.cchelper.app.widgettest`，正式包不碰。验收清单与实时结果见[真机验收清单](../development/personal-agent-2026-12-10/DEVICE-CHECKLIST.md)，PA-4A历史完成状态见[落地报告](../development/personal-agent-2026-12-10/REPORT.md)、[总账](../development/personal-agent-2026-12-10/LEDGER.md)与[设计文档](requirements/personal-agent-design-2026-12-10.md)。下方各日期记录保留当时的范围、入口与计数。

| 功能 | 从哪里进入 | 使用边界 |
|---|---|---|
| 工具与收藏 | 点对话页的 CC 图标 →「工具」，点星标收藏。设置 →「我的 CC」→「显示开发文本工具」 | 关闭后浏览目录隐藏开发文本组，仍可搜索。 |
| 笔记搜索与标签 | 数据中心 →「笔记」，有标签时可点「管理标签」。设置 →「数据」→「每条笔记标签上限」 | 本地搜索覆盖标题、正文、标签和附件摘要。上限默认 3 个，可选 5 或 10 个。 |
| 话题与上下文 | 设置 →「对话」→「新开话题」「已归档的话题」「上下文窗口」 | 归档只读，可逐个删除。每次发送带入的历史上限可选 8、12 或 20 条，默认 12 条。切换档位不删本地记录。 |
| 预算与订阅 | 数据中心 →「记账」→「预算与订阅」，点「设置预算」或「登记订阅」 | 可选自然月或自定义周期。订阅账单需确认入账。[P1-3 排除项](requirements/overview.md)仍排除消费评价与消费建议。 |
| 个人记忆 | 设置 →「智能助手」→「个人记忆」→「关于你」。设置 →「对话」可改偏好可信度阈值和候选提议过期时长 | 可查看、编辑、停用和忘记单条记忆。 |
| 时间冲突与每日规划 | 在对话中输入「打开今天」，查看时间轴与冲突提示，点「今日规划」做晨间规划或晚间复盘 | 设置 →「通知」可开关「每日规划仪式」、调整推送时刻和可用窗口。关闭后隐藏规划入口。冲突检测使用 0 分钟缓冲。 |
| 定时任务 | 在对话中提出任务并确认。设置 →「定时任务」→「定时任务中心」可管理任务。「今天」有生效中任务时也有入口 | 由本机在打开应用或后台扫描时执行，不保证准点。关机或强停后到点不执行。 |
| 物品巡检 | 设置 →「保质期」→「到期巡检提醒」 | 可单独调整提前天数，独立于临期阈值。 |
| 备份与恢复 | 设置 →「数据」→「导出数据」「导入备份恢复」「自动备份」 | 自动备份到期后在「数据」组可见时询问，确认后写入应用私有目录。换机前另行导出文件。恢复会覆盖对应数据，备份中有当前对话时整体替换，归档按话题 ID 合并。备份不含模型密钥。 |

**现行口径**为 Agent 注册工具 77 项、导出备份 24 键、清空全部 15 槽、清空 journal v9、`ModuleKey` 9 项、`DataCenterModule` 8 项。预算与订阅在记账页内，有单独的清空操作。每日规划草稿纳入清空全部，不进备份。定时任务同时纳入备份和清空全部。

备份对当前对话与归档分别限量。当前对话备份最多取最近 500 条，大小不超过 512 KiB。归档备份最多取最近 10 个话题，每个最多取最近 500 条，含索引合计超过 512 KiB 时从最旧话题起整项略过。清空全部保留当前对话、归档和本机自动备份。当前对话在设置 →「数据」→「清空对话历史」单独清除。

## 六项交互收口（2026-12-07，AD-055）

- 用户六项要求（原编号 2~7；**本行只是要点概括，逐字原文见 [AD-055](history/decisions.md) 与本轮报告**）：模块管理进设置并可勾选显示与拖动排序；日程的日常安排分组也进设置；日常安排页不显示「机箱待处理」及后续提示（「机箱」按上下文理解为「几项」，为主控理解，不是用户更正）；待办勾选完成会闪；对话里的待办/习惯卡片可做简单操作；习惯列表行内打卡。决定与实现采用的默认见 AD-055；本轮报告见 [2026-12-07 六项交互收口](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/reports/2026-12-07-six-item-ux/REPORT.md)。
- 现状：设置 →「我的 CC」→「模块管理」子页（勾选 + 上下拖动排序、恢复默认、设置不可隐藏）；「日常安排分组」只在设置 →「显示」组。日程页保留日期行与「<日期> · N 项」分节，去掉汇总文案；桌面小组件上的「N 项待处理」未动。待办勾选后重读期间不再用骨架屏替换列表、不跳回顶部；日程页同类「正在读取…」闪动一并处理，均不引入乐观更新。对话卡片卡尾快操作覆盖六类记录卡（记账 / 物品 / 待办 / 体重 / 笔记 / 习惯；其中记账 / 笔记 / 体重为删除、物品为「已用完」、待办 / 习惯照旧；小工具与当日简报不挂卡尾记录快操作），同记录不重复显示卡内「撤销」；习惯列表行尾为图标按钮（未打卡空心圆 / 打卡后蓝底白勾，44×44 热区，无文字、长按出提示），读屏带习惯名。
- 验证（2026-12-07 时点）：主流程完整 `npm run check` 通过（含 `flutter analyze`、全量 `flutter test`、令牌/对比度/裸色守卫）；三片定向测试通过，换人复审 6 条发现中必须修 0 条、复审后未解决 0 条。当时未构建安装包、未装机、未提交/推送；真机表现与系统字号/深色未验。后已提交、构建安装包、保数据覆盖安装并完成 18 站真机走查，见下条。
- 2026-12-08 更新：用户对 AD-055 留下的五个问题逐条答复（逐字见 [AD-055](history/decisions.md)）；第二轮据此把卡片快操作扩到六类记录卡、把习惯行尾换成图标按钮。三条定向测试（`test/data_center`、`test/chat` + `test/agent`、`test/hub`）、`test/storage` 与完整 `npm run check` 通过；改动已提交并推送，正式包已保数据覆盖安装（16:46，firstInstallTime、已授权限与 sha256 核对一致）。30 站真机走查全部通过（0 失败、0 布局溢出、0 框架报错）；走查抓出并修复体重记录空 id 缺陷（回归测试 2 条）。逐项记录见 [2026-12-08 DECISIONS.md](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/reports/2026-12-08-six-item-device/DECISIONS.md)。

## 入口导航与个性化（2026-12-07，AD-054，已安装 +16 debug）

- 用户选 A 横向导航，随后指定设置不固定最右、所有 Tab 长按排序、在设置中勾选隐藏模块。九项同栏滚动；设置始终可达，隐藏保留数据；顺序/显示/选中项持久化，已访问页面状态保留。此条覆盖下面 AD-049/052 时点的“两格 Tab”描述。
- 已实现头像与对话顶部图标分别设置、照片导入/预览取消/联动；分享正文精确为 `CC--personal agent`；录音真正启动时触发一次关闭/轻/中/强偏好对应的反馈。
- 原聊天 `01a24ff1-94e4-7131-9841-fe7990958554` 中断在真机测试后的恢复与归档。本次续跑完成默认导航恢复、重启核对及交付记录，未重放已完成安装或业务写动作。
- 全量 2312 测试、静态分析和设计守卫通过；本机完成排序/隐藏/换图/重启/系统分享及原生震动记录核对。当前安装 **0.2.0+16 debug**，SHA `9ed9b9ac1f138f021595190b580850c832c9f898f624cbde737976eb624cc778`，与本地构建一致；+15 release 为历史包。
- 五个持久化业务文件最终哈希与测试前一致；恢复默认头像/图标联动、默认导航显示全部、中档震动，清理测试照片。系统触感开关保持原值 0，最终手机停留入口日程页。未提交/推送。
- [本轮交付报告](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/reports/2026-12-07-hub-personalization/REPORT.md)记录各层证据与未覆盖范围；[最终需求](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/design/hub-personalization-2026-12-07/design.md)区分正式实现与历史 A/B/C 原型。本轮只关闭入口与个性化任务。

## 桌面小组件 A/B 同时保留（2026-12-07，AD-053，已安装 +15）

- 用户本轮确认总并发2，看完同数据对比后决定“两种都保留”：独立卡片与综合概览共用数据/动作/主题。无需再问并发或A/B。
- [研究与实施恢复入口](../development/plans/2026-12-07-widget-reference/README.md)，[静态代码审计](../development/plans/2026-12-07-widget-reference/cc-audit.md)。四款App都能在小米“安卓小部件”入口找到，纠正旧推荐列表推断。
- 已交付独立日常安排/单习惯/支出、综合概览和快捷操作，原6类保留共11类；实例配置、范围深链、旧金额卡联动及4项本地工具落地。统一CC浅深与圆角；没有桌面内部滚动。
- 全量2274测试/分析/设计检查通过，最终原生217断言及画廊增量23测试通过；隔离包真机完成待办完成撤销、打卡撤销、两实例配置、取消与快捷入口。正式arm64 release 0.2.0+15保数据安装，SHA `47c2d95ff9037e5b16eeb5a227d0f732527be12657b7154892ee816caea5619b` 与手机拉回一致。
- 原CC实例17/18/25、六域数量2/4/13/0/0/1保留；旧记账金额与标题已实测跳到2026年12月支出¥0.50。隔离包/测试卡移除，桌面回6页第3页；Loop研究未摆放id29仍登记。分层证据和剩余范围见[交付报告](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/reports/2026-12-07-widget-implementation/REPORT.md)。未提交/推送，四App全局功能不等同本轮全部完成。

## 日常安排分组设置（2026-12-07，AD-052）

- 用户决定两种方案都保留，通过设置选择；不再等待A/B二选一。继续本次总并发2。
- 实施（AD-055 收口后现状）：日常安排分组只在设置→「显示」组（「主题」行之后）提供；按日期混排 / 按模块分组，默认模块，选后本机保存，日程页只读已保存值、不再有切换。日常安排页页头保留日期行与「<日期> · N 项」分节，已去掉「N 项待处理」及其后面的文字提示（桌面小组件仍保留该文案）。日常安排接今天、未来7天、未定日期，数据中心 tab 内可直接进入（主导航现为 AD-054 的九项同栏 Tab，不再是两格）。
- 同一批源记录仅改变分组，不复制业务数据；未来7天按明日至第7日，物品按真实有效到期日；习惯仍只今天；待办行可完成并按既有15秒规则撤销。
- 工程门禁：最终完整 `npm run check` 通过（analyze无问题、2252测试、51×2令牌/对比度/裸色扫描），设计守卫及4项测试通过。真机已核对两种分组同4项、双入口同步与两次重启持久化；大字设置行图标拉伸和范围未选中文字不可见均已修正，最终arm64 release已保数据覆盖安装（SHA-256 `8cb95de3f30f73365b9269871df31094c8f94ece463f4b99f7df271eb82fb4a6`），与拉回APK一致、firstInstallTime/权限保留，最后保持模块分组并回桌面。六域计数2/4/13/0/0/1不变。各层证据见[本次实施报告](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/reports/2026-12-07-schedule-grouping/REPORT.md)。其他四款功能包仍按全局方案继续，不能把本次日常安排等同全部完成。

## 四款应用全局功能整合（2026-12-07，AD-051）

- 用户纠偏：钱迹、习惯（Loop）、滴答清单、一个木函四款均需从全局考虑，重点借鉴功能，统一样式；有更好的页面方案可给对比图选择。本次执行沿已确认总并发2。
- 新入口：[全局功能整合方案](../development/plans/2026-12-07-cross-app-functional-plan.md)，按快速记录、安排执行、记录回顾、工具使用、桌面操作组织。八族计算工具已有引擎，AD-053已为其中四项补直接操作入口，其余仍纳入能力方案；旧本批排除项不等于用户永久否决。
- [统一页面预览](../development/plans/2026-12-07-cross-app-preview/README.md)采用现有主题/图标和固定演示数据；日常安排 A 日期混排 / B 模块分组已由AD-052决定均保留并提供设置。工具目录→换算及习惯回顾展示整套一致性，不是实际功能交付。
- 首批三项实现保留；全局原型阶段未新增产品代码，之后日常安排按AD-052进入实现，R2-21局部修改未开始。新的习惯频率/量化、待办清单/优先级等需在对应功能立项时说明规则，未默认获批。

## 竞品 R2 改造第一批（2026-12-07，AD-050）

- 用户授权依据现有项目开始改造，本次总并发2；UI对比后选A：记账列表紧凑汇总（范围/笔数/支出/收入/结余），随明细滚动。R2-02/52/61已实现：全量精确筛选共用整数分求和、六类小组件用途说明、数据导出能力文案对齐。默认全部月份如实显示，读失败不伪装零。
- 门禁：analyze无问题、全量2221测试通过、51×2令牌/对比度/裸色扫描/设计守卫通过。记账源码、测试证据和3张组件图独立复核通过。
- arm64 release `0.2.0+14`保数据覆盖安装，SHA-256 `672c83775a61db99b8051f28f65a4a983de2948cd1955e36cae8be2df7ed2c87`；与设备拉回APK一致，firstInstallTime保留。真机核对月份/方向/分类/清筛选、六类画廊说明及导出入口/渠道页，未写删真实业务记录、未执行导出/桌面添加；返回桌面。深色/大字为组件证据，系统选择器description实际渲染未验。
- 范围、各层证据和后续包见 [第一批报告](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/reports/2026-12-07-r2-implementation/REPORT.md)。产品/设计原有未提交改动保留，本轮未提交/推送；后续批次未自动实施。

## CC 品牌改版落地（2026-12-07，AD-049）

- 用户六轮裁决（原型已定稿、排法 A 选定）后进入**落地实现**：桌面 label / 应用名 / 6 个小组件 label / 空态 hero / 系统提示词自称 / 备份标题等 **25 处定点更名**为「CC」；**包名 `com.cchelper.app` 不动**（改包名等于换新应用、数据迁移不过去）。
- 新增 `lib/brand/brand_card.dart`（品牌图唯一入口）、`lib/chat/widgets/brand_mascot_overlay.dart`（84px 整卡圆角方、无文字）、`lib/hub/hub_page.dart`（入口页：两格 tab 设置 / 数据中心，行值**一律绑真实 provider**、读不出来不显示值）。对话页：非空态挂顶部正中浮层（覆盖层不占布局），**空态不挂浮层**——由 hero 位置的 88px 品牌整卡承担入口，同屏只出现一个品牌图标。语音浮层头像换品牌整卡（圆形裁剪）、胶囊只留「聆听中」。
- 桌面图标：5 档 mipmap 全换整卡圆角方（48/72/96/144/192），启动页品牌标改 bitmap layer-list；`res/` 下**无** `mipmap-anydpi-v26`，换 PNG 即生效。素材在 `cc_helper_app/assets/brand/cc_card.png`（pubspec 已登记 `assets:` 段），裁切脚本 `docs/design/brand-2026-12-07/prepare_assets.py`。
- **本轮实测新增裁决**：降级横幅在场时浮层下移 72px 让位（否则横幅盖住图标并吃掉图标点击 → 死控件）；正常态仍固定正中压首条消息（用户裁决①不变）。已补两条用例锁住这两态。
- 门禁：`dart analyze lib/ test/` 无问题、全量 `flutter test` **2212** 条全过、`check_tokens` 51×2 一致、`check_contrast` 全达标、`scan_bare_colors` 0 违规、设计规范守卫 PASS。
- **真机（小米 Mi 10 Ultra / Android 15，`b395b4ae`）已验**：覆盖安装（release 与 debug 同用 debug keystore → 同签名，数据保留、firstInstallTime 未变）。①对话页浮层：整卡圆角方图标固定挂顶部正中、无文字、压在首条消息上、不把消息往下推；②点图标进入口页：X 关闭 / 大头像带铅笔角标 / 分享钮 / 名字「CC」+ 状态「在线」（真实可用性）；③图标栏**只有「设置」「数据中心」两格**（无「对话」「更多」），切到数据中心是六模块真实计数（物品 2 / 记账 3 / 待办 12 / 体重 0 / 笔记 0 / 习惯 1）；④桌面图标为整卡圆角方、桌面名称显示「CC」。**未验**：空态 hero（清空对话历史会删用户数据，不做）、深色主题、语音浮层（需真实录音与麦克风权限）。入口页「设置」格图标呈太阳状＝原型的 `gear` 路径本身即「圆心＋8 根辐条」，与原型一致、非实现偏差。
- **本机沙箱构建法（可复用）**：`flutter` CLI 与 Gradle 在仓库外不可写/不可删 → 把 SDK 与 `GRADLE_USER_HOME` 复制到 `cc_helper_app/build/toolchain/`（APFS clone），并给 Gradle JVM 指定可写临时目录：`GRADLE_USER_HOME=<repo>/build/toolchain/gradle-home TMPDIR=<repo>/build/tmp/javatmp GRADLE_OPTS='-Djava.io.tmpdir=<repo>/build/tmp/javatmp -Dorg.gradle.daemon=false'`；`android/local.properties` 的 `flutter.sdk` 指向该克隆（该文件在 `.gitignore` 内）。
- 文档同步：真源 §9.3 / §11（`gear`，图标表 53 → 54）、design-spec §2.1 / §2.1.1 / §2.8、launcher README、决定台账 AD-049、提案落地结果。

## 回到最新浮钮改单个浮动圆钮（2026-12-07，AD-048）

- 用户带参考图反馈：对话页底部“回到最新”应只有一个浮动箭头，不应整行发白遮住该行消息。基线 `1fe9f71e`（c-4 把浮钮放进消息流与输入区之间的全宽停靠带并去掉圆底）。改动限于 `lib/chat/chat_page.dart`（停靠带 → 消息流覆盖层，消息流铺到输入区上沿）、`lib/chat/widgets/scroll_to_latest_fab.dart`（恢复视觉 40 圆钮：`blue` 实底 + `chart-text` 纯白箭头 + `sh2`，热区 44）、`test/chat/chat_widget_test.dart`（两条用例改写并移入「对话页」组）与设计规范 / 决策台账；未新增令牌、权限、依赖，未改业务数据格式。
- 门禁：`npm run check` 全绿（analyzer 无问题、`flutter test` 2204/2204、令牌 51×2 一致、对比度达标、裸色 0 违规），设计规范守卫通过。变异自查：把两个源文件换回基线后，两条新用例均失败（消息流视口 495 → 439）。
- 真机：小米 Mi 10 Ultra / Android 15 `b395b4ae`，装机前确认键盘未弹出后以 `adb install -r` 覆盖安装 arm64 release（`0.2.0+14`，SHA-256 `c2b18c74ebaabaea3514d365b90f1550d7162494c9afcc01f5c682bd4b2f7c7d`，设备 `base.apk` 哈希一致，`firstInstallTime=2026-11-29 00:24:11` 保持，通知 / 麦克风权限保持）。浅色主题目验：上滚后圆钮水平居中浮在内容上，钮两侧消息连续且在该行两侧可滚，点击回底并隐藏，输入区区域像素不变。深色主题、未读角标、集成截图站未做真机验证。
- 已知取舍：浮动形态下圆钮会压住它正下方的少量内容（真机见压住简报卡内部小块）。旧包备份与底部裁剪截图在本机临时目录 `/tmp/fab_inspect/`，未入库；整屏截图已删。
- 改动留在工作区，未提交、未推送。

## 全项目优化续跑收口（2026-12-06）

- 承接「全面检查项目并实施优化」聊天；工程修复/门禁阶段并发 3（含主控），之后 APK 真机验证请求并发 15，但当前环境最多 4 席（含主控），设备 UI/ADB 操作由主控串行完成。基线 `d8adfcb6`、分支 `feat/chat-capsule-input`；存储/设置、对话 AI、数据中心、提醒及聊天卡片/顶部布局改动已按本次授权提交并推送。完整改动与边界见[优化续跑报告](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/reports/2026-12-06-project-optimization/REPORT.md)。
- 最终门禁通过：analyzer 无问题、全量 Flutter tests **2204/2204**、51 项令牌逐名逐值一致、236 项对比度判定全过、裸色值 0 违规、设计规范守卫通过。Release `0.2.0+14` 构建成功，最终 APK SHA-256 `f58746ef6bcb73c10db8b01905af4b638df958b14e81a8db4008dce6b830e491`。
- 小米 Mi 10 Ultra / Android 15 上已保数据覆盖安装最终 release；设备拉回的 `base.apk` 哈希与候选相同，versionCode 14 与 firstInstallTime 均保持。真机重启后原聊天、结果卡均仍可见；滚动旧消息经过状态栏时渐隐，“回到最新”只显示箭头。没有执行正式数据写入、清空、真实模型请求或通知送达。隔离 applicationId `com.cchelper.opt1206` 的既有验证范围、未运行项及设备状态见本轮真机记录（原临时路径已失效）与[优化续跑报告](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/reports/2026-12-06-project-optimization/REPORT.md)。构建保留既有 Workmanager Kotlin Gradle Plugin 迁移提示。

## 方向 C 整体检查续跑（2026-12-06，AD-047）

- 基线 `cc8cd9dc`，本次总并发3；用户决定每组消息显示时间，昨天用“昨天 HH:mm”。修复聊天/页面/共享图标/原生投影反馈，现行真源c-2共51项，删除运行期旧令牌桥。
- 独立复审追加发现过期撤销提示不可达、图标紧约束放大、局部Switch描边及浮层文字继承等问题，逐项修复并以最终门禁/独立看图收口。
- 最终工程门禁：analyze无问题、串行全量2149通过/0失败、51项浅深令牌一致、236项对比度通过、裸色0违规、设计守卫及其4项测试通过；release成功。APK SHA-256为 `a2de84b196d8a928021d9d43bffe9d26dc37956027edd5e5905b08239f6da010`，同签名 `adb install -r` 于2026-12-06 15:25:04覆盖安装 `0.2.0+14`，主用户首次安装时间保留。
- 真机只读复验实际覆盖浅色聊天底部与六模块列表；中文导航输入工具未可靠生效，零消息发送，设置/深色/画廊/今天/数据中心首页未覆盖。结束时回到空输入框并收键盘，主题从未改变、熄屏时间保持 `2147483647`。冻结382项不变；候选462指纹中仅被忽略的自动插件注册文件因release去掉测试插件而变化，461项手写候选文件不变。
- 当前详细处置、实际验证与未覆盖边界统一见[方向C检查报告](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/reports/2026-12-06-direction-c-check.md)。下方12月5日release阻塞和旧测试数量均属历史时点，不能代表本轮最终候选。
- C08结果卡灰块分组、C13轻简报、L2恒白旋钮仍需用户决定；精准到期刷新、系统widget圆角、启动字标暂缓。手机按交接只读约束，真实Launcher写动作、ASR及故障注入不由组件通过替代。

## 语音交互即时提交（2026-12-05，AD-045，debug真机已验证）

- 用户参考图要求录音蓝青光晕、白色短柱、“松手发送，上移取消”；松手同步插入语音消息，ASR/整理原地更新，输入框下无提示行。本次总并发 3（含主理人），继续用户已授权的真机验证。
- 最终完整门禁通过：analyze 0、2039 tests、77项浅深令牌、584项对比度、裸色值与design-spec守卫通过。补强清历史/清全部的迟到转写取消及Notifier重建代次隔离；435个源码/测试/工具/原生文件指纹在门禁至收口无漂移。
- 小米10至尊纪念版 / Android 15 已保数据覆盖安装 `0.2.0+14` **debug**。实机完成录音样式、上移取消、真实麦克风转写与模型回复、强停重启持久化验证；松手后首张截图已显示语音消息且仍在转写，输入框下无提示。样例“只”被识别为“知”，不宣称逐字准确。深色为组件验证，未在用户手机执行清空数据。
- **本轮release仍阻塞**：本机 `gen_snapshot` 停在 `_dyld_start`，独立版本查询也超时，原因未定；未改SDK或主机安全策略。现有旧release APK为+13，不能作为本轮交付。当前debug APK SHA-256为 `364dbd9470bf1c26bd4d116541f7002d4b4da24307cd1d7605497fdd1b1010a8`。完整范围、时序、截图及构建记录见[本轮报告](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/reports/2026-12-05-voice-immediate.md)；上一轮+13历史证据保留如下。

## Personal Agent 体验优化（2026-12-05，历史交付）

- **后续真机收口**：用户授权「你直接真机验证吧」，另确认本次总并发 3。Xiaomi 10 Ultra / Android 15 上完成正式包个人记忆启停/忘记/冷启/真实模型和账目卡纠错；同源隔离包完成无 key 首用三场景、今天待办完成/习惯打卡/物品改期闭环。正式包“今天”仅对既有记录只读查看，隔离包证据不冒充正式包全量验收。
- **此前交付版本 `0.2.0+13`**：真机发现 M2.7 思考文本混入回复，增加 `reasoning_split: true` 并补三项流式回归；全量 1,999 tests、analyze 0、设计守卫通过，release 构建及正式包真实模型复测通过。APK SHA-256 `c3f0cacc4227bd9170e7a8bf0586a811509d838ed92d7b35afa96d71ab7162a5`；已保数据覆盖安装，firstInstallTime 未变。测试记忆/账目已清理，隔离包卸载，主题恢复跟随系统，验证聊天保留。手机出网未抓包；5 个主动真实模型对话轮次不等于 5 次 HTTP 请求。最新结果以[真机报告](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/reports/2026-12-05-personal-agent-device-verification.md)为准，下方 +12 是初次交付的历史检查点。
- 用户授权依据 12 月 4 日调研结合当前工程改造；本轮总并发 3（含主理人）。复用当天已有 AI 服务页与连接检查，落地首用 3 场景、本地字段纠错、显式个人记忆和带来源的“今天”视图。
- 新增个人记忆默认仅本机，逐条启用且按当前原话匹配后才随 AI 请求发送；可编辑、停用、忘记。记忆进入备份与清空全部，支持旧清空 journal 恢复。旧记忆派生回复可本地回看，后续出网裁剪；重试/续轮/每步工具重新核对授权。
- “今天”只引用现有待办、物品、习惯；原记录处理后刷新，不复制业务事实。跨天任务/个人事项模板、分享接收、周回顾保留后续阶段。
- 初次实现交付门禁：analyze 0、1,996 tests、设计令牌/对比度/裸色值检查通过；个人记忆与“今天”浅深组件渲染四张已查看。当时版本 `0.2.0+12`，release APK 构建成功且包内版本已核实；该时点尚未安装手机或实发模型请求。历史证据见[实现报告](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/reports/2026-12-05-personal-agent-improvements.md)，当前状态以上述真机收口为准。

## MiniMax M2.7 与新 Key（2026-12-05，后续用户配置）

- 用户指定 `MiniMax-M2.7` 并提供新 Key，本轮并发 1。模型统一常量、设置显示、聊天/整理/连接检查已同步；Key 仅通过手机检查后保存，未进入源码或 APK。
- 实机暴露 M2.7 用 `finish_reason: tool_calls` 结束流且不追加 `[DONE]`，旧客户端误报网络失败。已兼容明确成功终帧，保留未完成响应失败语义，新增 10 项回归。
- 定向 221 项、全量 1,954 项测试及静态/设计检查通过；最终 APK 同签名保数据覆盖安装。手机 18:55 显示「检查已通过」「密钥已保存」，连接与操作调用格式已实际验证；语音/图片/文档仍待验证。
- 本轮细节与 4 次合成模型请求边界见[配置记录](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/reports/2026-12-05-minimax27-configuration.md)。下方独立详情页报告为此前 UI 执行证据，其「未改真实 Key / 未实发检查」不代表本轮状态。

## AI 服务独立详情页（2026-12-05）

- 用户选择「独立详情页」，本次并发为 2（主控 + 连接检查实现/复核）。设置首页改为「智能助手 → AI 服务」单行摘要；详情展示 MiniMax 固定模型、显式检查、API 密钥管理、能力状态与可展开的隐私/备份说明。
- 已保存与连接已验证分别显示；仅检查当前会话内的结果与时间。候选密钥通过合成操作调用检查后才写入，失败保留旧配置；取消/退出终止检查，保存短事务阻止重复操作。移除下沉二级管理并使用既有强确认。
- 连接检查不会执行业务工具或读取历史，文字基础连接/操作格式成功不代表语音、图片、文档可用。能力三项仍待真实输入验证；打开页面不发请求。
- 完整门禁通过：analyze 0、1,944 tests、设计守卫通过；release 已于 18:07:19 同签名保数据更新小米，6 项界面走查通过；真实连接检查未执行。工程与真机范围、APK 和证据以[本轮实现报告](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/reports/2026-12-05-ai-service-detail.md)为准。此前单次真实模型查询授权已使用，本轮不据此发送额外模型请求。历史卡片与聊天输入结论独立保留。

## 最近一笔消费重复卡片修复（2026-12-05，后续报障）

- 用户手机原话为「帮我看一下最近一笔消费花了多少钱。」；旧实现出现全部/月度汇总与重复空卡，单笔结果未收敛。
- `ledger.query` 增加 `latest`，先筛选支出再按既有账本顺序取一笔，回填包含明细；明确无额外条件的单笔查询在纯查账工具轮收敛一次并结束。多条件、多任务、附件及写入路径保持独立语义。
- 用户授权的单次真实模型复测触发模型失败降级，暴露旧规则把「一笔」误记为 1 元的缺陷。已补本地只读查询分支与故障注入测试；本次误新增记录经用户单独授权删除。完整模型成功路径的真机结果仍需区分于工程测试，详见修复记录。
- 复现、修复、门禁与安装状态见[本轮修复记录](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/reports/2026-12-05-latest-ledger-query-fix.md)。下方聊天输入报告是之前一轮的历史证据，不能代替本次真实模型查询复测。

## 聊天输入改造本轮收口（2026-12-05，AD-044）

- 当前代码：无顶栏胶囊输入、拍照/单附件、语音整理后直发与本地导航已实现；用户选择 B 后补强有限语音校验，校验不通过回退本地清理稿，独立代码/探针复核已完成，保守误拒与原始普通点号归一化边界仍保留。入口与授权见 AD-044；本轮结果以[收口报告](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/reports/2026-12-05-chat-input-closeout.md)为准，历史交接保留在 `docs/development/handoffs/2026-12-05-chat-input-revamp-handoff.md`。
- 附件出网：元数据文件名不自动进入当轮或历史回放正文，文本资料按本次随机编号定界并中和正文中的边界词；设置页「对话出网口径」已披露当次照片、PDF 页面图和文档正文随问题发送。
- 附件产物：模型成功与无 key 规则回复后清理，模型失败留供重试；一般放弃不承诺立即删除，读取在途放弃会在读完后尝试清理。清空对话历史/全部数据均清缓存目录，成功后同步移除待发送附件；历史已清但缓存删除失败时如实提示部分完成。详见 `requirements/agent-chat.md` §2.4/2.6。
- 输入提示：附件读取/失败优先于一般语音状态；手动权限指引仍可覆盖该行。长 PDF 发送前的截页说明缺陷已修复，常驻附件条；真机验证错误时保留、替换为 TXT/DOCX 后消失。移除附件后上一条错误仍可见，超时后收尾也保留超时提示。超长语音稿在框时系统文本选择可能先于 650ms 语音手势，有稿长按重录行为仍待真机验证与用户裁决。
- 工程验证：gate-05 完整门禁通过（analyze 0、1847 tests）；release-04 构建成功，APK SHA-256 `bd0483876d23a2f061b2829a68fe1c70437c0942f161caebe33ce9768aee2381`，2026-12-05 16:11:44 同签名保数据更新至本轮小米设备，firstInstallTime 未变。
- 真机有限结论：codex-r2 全部 19 项已独立裁决，**15 pass / 4 blocked / 0 fail**；通过 2–16 项。第 1 项顶部旧入口移除缺少图证，第 17 项「打开设置」、第 18 项「打开数据中心」、第 19 项设置页「清空对话历史」入口因未见「未配置密钥」前置而未执行。相机仅验证调起/取消；实际拍照、录音/ASR、真实模型整理与附件发送、设置清空动作未覆盖，不构成整个 Android 产品验收通过。
- 收尾：截图确认空输入、无附件条及无键盘；手机本轮样例目录删除由操作员记录并经主控另行核验。r1 长 PDF 失败与 r2 修复通过证据均保留，详见本轮报告。

## A-C01 周期启动 · Android persona agent 改造（2026-11-21 发起；进行中）

- 当前任务：把本仓（原小程序 CC Helper 副本）改造为 **Android persona agent 应用**。用户指定流程：**需求梳理 → 原型调整 → 技术选型 → 开发改造与测试**，由 fused-android-team 主理（本会话=主理人）。
- 用户决定见 [decisions.md](history/decisions.md) AD-001~AD-004。要点：**产品形态=agent 对话为主**（推翻上次「模块为主+agent 入口」默认）；**首期=分层推进**；**技术选型第三阶段拍板**（不沿用 uni-app 默认）。
- 基线：commit `0526acc`（原仓 C-015~C-022 终态工作区整体落盘，18231 文件，含 166 条改动+66 组未跟踪证据目录；`sk-e2et0000TESTKEY0000abcd` 为测试夹具假键已核）。
- 上次会话（sess_4be2a601）已设计暂缓的完整方案存档：[2026-11-21-deferred-plan-archive.md](history/2026-11-21-deferred-plan-archive.md)。其摸底事实仍然有效（L1 五件套 357 导出零宿主依赖 / storage-runtime.js 4 个 raw IO 唯一适配点 / MiniMax 支持 OpenAI 兼容 tool_calls / alerts.js 纯函数 / 35 页中 27 易迁 4 难迁 kit canvas），但**架构与批次按 AD-002 对话为主形态重新组织，不照搬**。
- 业务规则权威=小程序六模块 PRD（引用不重写），见 [docs/README.md](../README.md) 历史区。

### 阶段状态

| 阶段 | 状态 | 产物 |
|---|---|---|
| 1 需求梳理 | **批 0~8 基线=2026-11-22-2（92 AC）；批 9 需求 2026-11-26-8 已获用户整版确认（AD-027，2026-11-26）**，134 AC 草案=122 独立+12 专业候选；实现期按候选口径落码、验收分层登记，不因整版确认视为逐项复核 | `docs/android/requirements/`；批 9 定稿入口 `requirements/batch9-draft/01-analyst-requirements.md` |
| 2 原型调整 | **批9原型阶段已收口并获用户整版确认（AD-027）；确认后增量修订4（O-2浮钮位移避让，AD-028）已实现并经主理人实点验证。** 唯一入口 index.html=2026-11-26-b9修订4（r3修复O-1/O-5，r4停靠条结构性避让）；设计规格=2026-11-26-b9-2（§2.7避让条款）。走查证据：限定走查+设计席视觉附录10图三态全pass（有限样本非整体PASS）+r3/r4修复复验，见 `WALKTHROUGH.md`、`WALKTHROUGH-RECORD-b9.md`（A6批）与 `DESIGN-REVIEW-b9.md` | `docs/design/design-spec.md`（2026-11-26-b9）、`docs/design/prototypes/index.html`（唯一入口）、`WALKTHROUGH.md`、`WALKTHROUGH-RECORD-b9.md`、`DESIGN-REVIEW-b9.md` |
| 3 技术选型 | **AD-013 继续有效**：Flutter + 云端 MiniMax asr-1.0（用户 key 直连）、无自有后端/管理后台；minSdk 26 / targetSdk 36，当前实际 compileSdk 37。**批 9 工程设计已落盘**：[batch9-engineering-design.md](architecture/batch9-engineering-design.md)（2026-11-26-1：自建原生 alarm 桥、todo 信封 v2 迁移零激活、截止时分钟槽走发布门、RemoteViews+MethodChannel widget、隐私门双层防线、S1~S8 切片；Q1/Q2 已由 AD-029 裁定，Q3~Q10 实现期/风险登记） | `docs/android/research/tech-stack-comparison.md`；`research/batch9-feasibility.md`；`architecture/batch9-engineering-design.md` |
| 4 开发改造与测试 | **批 9 实现全部完成（S1~S8b，2026-11-27），交付门=待用户实机验收**：analyze 0、全量 **1092 测试绿**、release APK `20070484…f86f`（60,820,936 B，v0.1.0 minSdk26/targetSdk36）；134 AC 分层闭合＝设备走查 26＋组件层 107＋真机移交 1（CHAT-AC-39 无 key 不可构造）＋N/A 0＋未覆盖 0（12 专业候选单列标注，组件层不折算设备验收）；模拟器跨片冒烟一次通过零新缺陷；真机移交 NR-1~11。**Android 周期最终完成仍待用户安装 APK 实机验证（android_user_confirmation 留空），下一平台暂不推进** | [批 9 RESULTS](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/2026-11-27-batch9/RESULTS.md)、[AC-MATRIX](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/2026-11-27-batch9/AC-MATRIX.md)、[真机矩阵](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/2026-11-27-batch9/REAL-DEVICE-MATRIX.md)、[交付报告](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/2026-11-27-batch9/DELIVERY.md)、[移交](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/handoffs/2026-11-27-batch9/README.md) |

### 批 9 当前检查点（2026-11-26，需求与设计增量；未获实现阶段门）

- **当前入口**：[需求草稿](requirements/batch9-draft/01-analyst-requirements.md)、[平台可行性报告](research/batch9-feasibility.md)；[00 主理人查证](requirements/batch9-draft/00-lead-findings.md) 为早期调查记录，其不精确处以分析稿补核为准，不能单独用作当前需求。
- **范围**：结果卡动作同排、六个月支出折线图、内部日期卡精简；新增笔记/每日习惯；六类数据中心手动离线管理；待办可选时刻+本地提醒；六类只读固定摘要桌面小组件。已答业务选择正式登记 **AD-018~026**，详细口径只维护在需求稿与台账，不在此重复全文。
- **来源纪律**：用户交互答案、主理人转述与团队范围解释分开；不称转述是逐字原话，不把建议值/沉默当确认；U18 是 U10 回填。todo 聊天删除不扩展、离线不补自然语言分支是主理人本期范围解释，随整稿阶段门透明呈现。
- **已完成**：两席最终需求/研究一致性修订已落盘并消费。需求当前 **2026-11-26-8**，**134条AC草案=122独立+12专业候选**，正式全量验收未执行，原型抽样触达不折算AC通过数；主理人实核两组编号无重复、五份相关文档本地链接存在、`git diff --check` 通过。研究已将 D12/D24/D23/D25 全改为已定映射，真实工程/实测缺口单列。AD-016/017 表格粘连已修。未新做平台联网调查、未安装参考 APK。
- **交互设计已交接（2026-11-26历史状态，现由 AD-042 更新）**：当时的 `docs/design/design-spec.md` 更新至 **2026-11-26-b9 完整候选**，采用成熟暖纸/梅子紫及浅深令牌，覆盖六类本地管理、图表/精简卡、提醒/通知直完/DST、笔记出网门、习惯历史与六类 widget；含页面/共享模拟/走查契约。设计席静态自检134 AC映射与24本地链接通过，未做视觉/运行验收、未改令牌/源码；已停笔。此处仅记录当时设计状态，**不是当前 Android 视觉基线**；当前基线见下方「当前设计与令牌守卫状态」。

### 当前设计与令牌守卫状态（2026-12-02 · AD-042）

- **当前 Android 方向**：AD-042 已授权采用 B「清透钴蓝」并开始改造；此前暖纸 / 梅子紫方向仅保留为历史基线，不再代表当前设计。
- **Android 唯一设计真源**：[`design/android-design-direction.md`](design/android-design-direction.md) 与 [`design/android-design-tokens.md`](design/android-design-tokens.md)。当前令牌契约经 AD-045 增加录音蓝/青后为 **59 个颜色令牌（55 基础色 + 4 身份色）+ 18 个非颜色令牌，共 77 项**；不能表述为「77 色」。Flutter 的 `cc_helper_app/lib/tokens/app_tokens.dart` 是实现载体，由守卫逐名逐值核验。`docs/design/design-spec.md` 正文只引用该 Android 真源，不再维护第二份规范性色值。
- **C9 身份色裁决（AD-043，2026-12-02）**：用户选择候选 B：浅色记账身份色 `#66658E`、深色体重身份色 `#9E7DCC`；其它身份色、R9 阈值 `0.085` 不变。守卫实跑：582 判定项、0 FAIL、0 PENDING、44 INFO；浅色记账↔warn=0.1673、深色体重↔primary=0.1493，均 PASS。
- **真源/主题波次门禁（2026-12-02）**：修正锁定 `material_ui 1.11.1` 的颜色属性类型及 picker 状态颜色映射、测试到根 `tool/` 文件的导入 URI、真源相对路径、OKLab 浮点容差；同时修正预置聊天历史 widget 用例在 G-02 冷启动自动滚至最新后未滚回顶部的测试前置。最终 `npm run check` exit 0：Flutter analyze 无问题、全量串行测试 **1548/1548**、令牌 75 项×浅深一致、对比度守卫 0 FAIL/0 未解决阻断、裸色扫描 0 违规、design-spec 守卫通过。检查未启动 Android 模拟器或 Docker 服务。
- **门禁顺序**：`tool/check_tokens.dart`（75 项浅 / 深逐名逐值）→ `tool/check_contrast.dart`（标准 OKLab / WCAG）→ `tool/scan_bare_colors.dart`；另由 `tool/check_android_design_spec.mjs` 检查 `design-spec.md` 正文只引用真源。AD-043 定向检查及 Flutter 全量门禁均通过。
- **原型已交接，修订2定向回归完成，修订3已修复两项观察**：唯一入口为 `docs/design/prototypes/index.html`，完整候选由通用承载原型席 `agent_3604a44e-003f-407b-ba16-ca09c154bfa8` 完成。修订1修复通知完成后错误显示旧generation失效，主理人真实浏览器复验已见‘已完成’、摘要1条及详情已完成。修订2已修复时间输入重复追加秒、发布后详情不刷新、WINDOW/DST样本继承消费、控件时区不同步及提交工具改写样本的问题，适配作者 `sess_1e6595f7-12c9-41dd-a966-6aab670cedac`（GLM-5.4）完成并释放。修订3（原型席职责通用承载）仅改 `app.js` 两行：物品widget行补剩余天数（复用fmtDays与.widget-meta，排序/条数/computedAt不变）、自定义=截止状态文案按真实dnd分流（dnd=true保留原文案），分支条件与 `publishGate` 逐字未动；`app.js` SHA `09b81567…`→`da29442e…`（1463行）。主理人新标签全新种子复验：O-1物品行“已过期7天/5天”DOM+截图、O-5新文案与dnd=true保留两分支、门边界14:59:59.999拒绝/15:00超窗均与修订2一致；两处提交点击因命中测试被面板截获改用页内程序化click，已如实披露。主理人同一IAB还完成截止时六边界、重复提交、普通提前量、指定DND、新建过点、DST gap挂起/overlap第一次保存、自定义等于截止等定向回归；未验项见走查记录，不折算134条AC通过。旧selfcheck未重跑覆写，修订2的23项静态断言无引用被改字符串。**修订4（确认门后增量，AD-028）**：原型席职责通用承载否决纯位移与padding两案，采用`#fab-dock`停靠条结构性方案（浮钮只绘制在滚动容器外的输入区上方净空带，52px；app.js仅nearBottom补偿与同步显隐两行），视觉40/热区44/显隐阈值/角标不变，附带修复多行输入压输入区旧问题；主理人实点验证离底显示/到底隐藏均经页面自身scroll事件路径、布局40×40、与滚动流内容求交0处，截图 `fab-dock-r4.png`。
- **本轮四项业务裁定已齐**：D24=分条通知并系统分组，单条声音分别遵从设置，组摘要不额外响铃；D12=通知上可直接完成、正文进本地详情，无稍后提醒（AD-025）。D25=仅‘截止时’允许在该截止分钟内提交一次，下一分钟起跳过，其他模式截止前、不附加宽限；D23=DST 不自动换算，输入时消歧，既有歧义排程挂起并标‘时间需确认’，不消费、不假报安排（AD-026）。两个作者已折入全文/AC，原未决不再重复问。
- **主理人范围收敛（非用户逐项裁定）**：D13收入图切换、D14独立统计页、D15习惯每日提醒属于未请求扩展，本期不新增，随整稿/原型门展示；D16依既有 OV-5 对‘每天 X’歧义先追问，不默认为待办或习惯。习惯今日撤销/连续算法、笔记上限/出网隔离、尺寸/空错态由专业稿给完整候选，待整体确认，不冒称已经逐项批准。
- **主理人计划纳入的符合性纠偏**（不是新增用户决定，也不是已实现）：动作行布局与断言；确定‘今天’来源+客户端相对日期换算，有歧义不猜/不静默丢时刻；ledger 所选月趋势锚点、direction 与百分比尾差恢复 F-05；提示词‘只取第一笔’与 AD-017 冲突修正。额外统计页/新归档状态不因这些修复自动纳入。
- **活动任务与单写入责任**：需求分析师、架构师、设计规格与原型作者均已停笔，作者标识见上文。独立设计报告 `docs/design/prototypes/DESIGN-REVIEW-b9.md` 已追加“视觉目验附录（2026-11-26，修订3门）”（设计席职责通用承载，图像冒烟实证后逐图三态：10/10 pass、无fail；O-1视觉pass、酸奶行数字级inconclusive已由主理人DOM实证为“已过期 7 天”；O-2意见=中等严重度、§2.7无避让条款不判fail、给位移/让位/间距衬底/瞬态标注4方向且date.png同族遮挡建议一并处理；O-5修复无对应截图为已登记缺口；声明不构成整体验收PASS），SHA `92a544ec…`→`2378769e…`。原QA适配会话 `sess_be22b06b-…` 投递不可用（proto.sessionNotFound）；走查记录与导览的修订3/A5批同步由QA职责通用承载完成（553/162行，SHA `7e7f9a97…`/`b9f73b4a…`），执行身份全文档统一为“E1主理人现场→QA仅据转交记录核对归档，非QA独立GUI复验”；主理人维护共识/入口并提供现场证据，不兼任专业作者/审查裁决。
- **承载适配**：历史原席 `linuxdo-临时: Invalid authentication credentials (HTTP 401, invalid_authentication...)`、通用承载 `星驰公益: … EOF (502: you can retry your request)` 均非业务修复失败。本批原型席直派 `magpie/linuxdo/deepseek-v4.1-flash-1017`、设计席直派 `magpie/minimax-cn/MiniMax-M3.1-Flash` 均报 model-not-found，按既有纪律改通用承载同版席位简报完成，未重试旧路由、未改持久席位配置、不代批权限。
- **阶段与资源（实现准备完成，编码未开始）**：本批修改文档与HTML/CSS/JS原型，未改Flutter/Android业务源码或依赖，未构建或运行Android应用测试、未启动Docker或模拟器，无新APK，未提交/推送。8765静态服务为修订3/修订4验证两度重启（r4轮：任务 `exec_0013bffb-0e89-4cc1-ba5f-df90a32ac71c`、PID32557），每次用后精确TERM，末次复查无监听、无进程；未另开第二栈。Docker daemon本机不可达（状态未知≠无栈）为历史盘点事实。既有Java8080/MySQL3407等非本任务资源未动。浏览器侧标签 `iab-tab:1f740a19-e4ad-42a2-955d-8ea509e340f0` 持r4构建缓存页（服务停后不刷新）。截图共11张归档 `docs/design/prototypes/screenshots/2026-11-26-b9/`（新增 widget-top-b9r3.png、fab-dock-r4.png）。正式134条AC未执行。
- **当前真实走查**：非时间场景及逐断言来源见 [限定走查记录](../design/prototypes/WALKTHROUGH-RECORD-b9.md)。修订2已实点截止时六边界与同周期重复提交、提前10分钟的截止前/截止瞬间、自定义等于截止不享宽限、日期-only默认提醒旧周期与默认DND、DST gap挂起与overlap未消歧拒绝、放弃脏稿。A5批补做：步骤9后半（v15完成→已完成/提醒已取消且仍未消费，重载恢复v16未消费；交周报完成态保留）、DST overlap第一次−04:00保存＋01:30提交挂起不消费＋08:05超窗跳过（v3全程未消费；第二次−05:00保存、确认后恢复、其它时区组合仍未验）、空/非法时钟不应用、非详情发布拒绝。修订3复验见上条。已修复：O-1、O-5（修订3）、O-2（修订4停靠条避让，含date卡同族遮挡）。完整DND矩阵、DST确认后恢复/所选分钟窗、跨样本其余组合、六域全量CRUD、完整widget空错/尺寸/主题、无障碍及真实Android/持久化仍未验。
- **S1 已交付（2026-11-26，client-data-s1 通用承载）**：flutter analyze 0、全量 783 测试绿（基线 693＋新增 90）。落点：notes/habits 独立信封键（主信封 v5 冻结）、todo v2 schema+内存迁移零追发（AD-029②）、ReminderPlanner 纯函数表驱动钉 PRO-AC-16/18/45/63/64/68/71/72 确定性层、六域 commands 命令层签名冻结、备份 14 键、clearAll 7 槽（AD-014 保留偏好）、journal v1/v2 双轨（升级期在途清空不丢）、**D-B8-02 收口**（同临界体重写 prefs 影子＋失败重试，J12 四用例含恰好两次尝试断言；两次全失败回落默认残余 P3 维持登记）。协调项：`lib/settings/settings_page.dart` 仅 5 处 switch 机械补全（34 行，S3 拥有 UI/文案复核）；金样本 runner 三份为 AD-018/§2.6 授权的有意映射垫片（fixture 未动）。S4 接口就位：日期-only 默认基础点 07:00 恒落 DND→计划态 deferred(08:05) 是 PRO-AC-16 正确语义，S4 勿当异常。恢复备份导入面、S4/S6 钩子接线按设计归后继片。
- **S2 已交付（2026-11-26，client-agent-s2 通用承载）**：flutter analyze 0、全量 861 测试绿（783＋新增 78）。落点：notes/habits 共12工具注册（写路径只经 S1 命令层）、todo v2 参数（dueTime/reminder 五模式，时刻需日期追问）、D00b system 注入设备今天＋相对日期换算（歧义追问不落库，OV-5）、CHAT-AC-46 路由追问、AD-017 提示词逐笔修订、AD-023 kit 精简卡同轮判定（跨轮拆轮降级已登记实现风险）、D00d ledger.stats 三偏差修复＋六点折线 CustomPaint＋零月画法＋尾差分配（F05-B7/B12）、D00a 动作同排（Row 根因修复、热区≥44、间距12、大字换行）、outboundPolicy 注册面＋countOnly 最小回填（OutboundGuard 归 S7）。**批8遗留 TOOL-AC-01/22 组件层补测＋parser P3 加固收口**（设备面走查缺口仍归 QA 补测）。协调项：notes/habits 卡片临时复用 accent-2/4（设计令牌 Q7 交付后换 accent-6/7）；CHAT-AC-43/46 真实模型分支与 TOOL-AC-27/32 真实 LLM 序列归设备证据（S8/QA）。
- **S3 中断检查点（2026-11-26 22:53，client-aux-s3 通用承载）**：承载账户 5 小时限额用尽（错误原文 `已达到 5 小时的使用上限。您的限额将在 2026-11-27 01:10:01 重置`），实现中途停笔，**属额度中断非业务失败，不计修复轮次**。在途状态已盘点：flutter analyze 0（可编译一致）；全量 856/861，5 个失败全部位于 `test/data_center/data_center_test.dart` 的旧只读断言（要求详情页无“编辑”、含“回对话记一笔”），正是 S3 可写化要替换的行为，待续跑更新；已写入面约 1281 行新增/216 行删除（dc_writes.dart、habit_calendar.dart、module_form_page.dart 为新增，六域页面/控制器已动，设置页机械补全复核未完成）。**续跑方式**：限额重置（01:10）后新开 client-aux-s3 承载，按本条与本段 S3 派发词接续缺口（先更新上述遗留只读断言为可写行为断言，再完成设置页复核与表单/日历收尾），完成门不变；恢复先读本检查点，不重走已验路径。
- **S3 已交付（2026-11-26 深夜中断、2026-11-27 凌晨续跑完成，client-aux-s3 通用承载）**：flutter analyze 0、全量 874/874 绿（861＋净增 13）。六域页面/控制器接命令层、旧只读断言可写化、新增 writes 组件断言 13 条（AUX-AC-20/22/24/29/31/32/33、NOTE-AC-06/16、HABIT-AC-02/05/08/13/14 组件面）、todo 手动删除强确认、习惯历史月历、设置六行复核完成（S1 补全无冲突）。本片自修 3 处实现缺陷（表单脏稿误报/日历 Material 祖先/删除确认插值），均一轮通过；越片修复 3 处 S1/S2 测试写死真实时钟的翻日隐患（仅测试侧注入受控时钟，注释登记）。**主理人裁定（记账/账目命名分歧）**：以用户已确认候选（design-spec §4.1/原型“记账”）为准，用户可见文案统一收敛为“记账”，内部标识符不动、测试文案随行；归 S8 收尾前最小文案统一片执行，不新开批次。其余遗留（旧四域空态标题样式、AUX-AC-31 金额例形态、习惯多行名称仅命令层可达）随 S8 收口核对。
- **S4 已交付（2026-11-27 凌晨，client-notify-s4 通用承载）**：flutter analyze 0、全量 958 测试绿（874＋84）、debug APK 构建通过（批8既有工具链）。落点：自建 alarm 桥（MethodChannel `cc_helper/alarm`＋TodoAlarm/Boot receiver＋headless 9秒守卫）、发布门八关表驱动（PRO-AC-63六边界/64/65/67/69/70/71）、消费账幂等＋认领在前＋publishFailed 补投、恢复对账矩阵（boot/改时间/改时区/权限）、扫描扩 expiry+todo 对账、真实 tzdata zone 双模型验证；Manifest 仅两 receiver（exported=false），权限零新增（USE_EXACT_ALARM 按设计排除）。**模拟器真通道冒烟实证**：exact 闹钟到点→headless(0.9~2秒)→门→通知真实发布；inexact 迟到超槽→skip 账如实（AD-026 边界设备实证）；BOOT/TIME_SET/TIMEZONE_CHANGED 对账跑通；与插件 expiry receiver 并存无冲突（Q9 实测）；headless 边界 Q4 实测并落兜底段。**走查抓出并修复真实缺陷**：启动期变更信号致 unplanned 换时区复活排程→修为 unplanned 准终局＋墙钟指纹（补2单测＋设备复验）。**主理人裁定（补投遗留）**：账 schema 不加重试计数字段，补投“一次”按进程内收敛，重启后窗内 publishFailed 至多再试一次——登记为 P3 级已知偏差，QA 若实测越界再立案；其余遗留（commander 数据源等价声明、双库/Doze 实测）归 §8.3 专项。模拟器终态已还原（时间/时区真实、冒烟应用卸载、AVD 关停）。
- **S5 中断检查点（2026-11-27 04:40，client-notify-s5 首个承载）**：承载账户 5 小时限额触发（`已达到 5 小时的使用上限…2026-11-27 04:50:01 重置`），停笔于模拟器走查开始前；额度中断非业务失败，不计修复轮次。主理人 04:50 复核在途态：flutter analyze 0、**全量 1005 测试全绿**（958＋S5 净增约47），notification_service/notify_copy/settings 通知组行/chat_controller、data_center 深链落点等已写入。**续跑方式**（04:50 重置后新开 client-notify-s5 承载执行）：① 对照原 S5 范围核对代码面完整性（三渠道分组摘要静默、完成 action 后台链 opId 幂等+journal、正文深链详情+失效诚实态、划掉仅移除显示、id 命名空间隔离、设置 todo 行）；② 执行模拟器走查（串行独占：同刻三条分条成组、点完成→摘要计数重绘+详情已完成+无重复下一期、深链、失效 generation、离线完成落库；`~/.local/bin/fused-android-start`，终态还原）；③ 按原格式交付报告（测试计数、PRO-AC 断言映射、走查证据、失败注入证据）。完成门不变。
- **S5 已交付（2026-11-27 清晨，限额中断后续跑收尾）**：flutter analyze 0、全量 1005 绿、debug 构建通过。三渠道（静默/有声/摘要永远静默）、渠道路由（显式→全局默认→产品默认静默）、分条入组＋摘要不响铃不消费、完成 action 后台链（opId 幂等+journal+重读四门+失败不假报）、正文深链详情＋失效诚实态、划掉仅移除显示、id 命名空间与 expiry 隔离、发布经 S4 端口单点替换、设置“待办提醒方式”行。**模拟器走查实证**：三子项同组+摘要静默（dumpsys/截图）、断网连点两次恰一次完成无重复下一期、深链落详情、编辑后旧通知点完成两次均不写（journal intent 残留）——PRO-AC-24/27/51~58/60~62 设备证据；走查抓出并自修 dismissIsolate 缺失（+2 接线断言）。**登记缺陷**：D-B9-01（P2，插件集成面）划掉回调链设备上未全通——flutter_local_notifications 23.0.3 ActionBroadcastReceiver 静态引擎守卫拦后续 dismiss 分发，首划也未落台账；业务正确性不受影响（划掉仅显示语义、台账尽力而为、应用内 reconcileVisible 兜底已验证），证据 `.walkthrough/`。D-B9-02（P3）完成处理中/失败可重试的详情内状态文案未接 UI。**主理人裁定**：派小片 S5b 修 D-B9-01（两轮自修+一轮根因上限，仍不通则 BLOCKED 登记＋兜底声明）并接 D-B9-02 文案，完成后再进 S6；终态已还原（pm clear、AVD 关停、时间时区真实）。
- **S5b 已交付（2026-11-27 上午，限额中断后续跑完成设备验证）**：flutter analyze 0、全量 1019/1019 绿（+2 回归）。**D-B9-01 关闭（方案=摘除插件划掉回调链）**：flutter_local_notifications 23.0.3 ActionBroadcastReceiver 静态引擎守卫属应用侧不可修，改为自有可见面对账收敛——`reconcileVisible` 台账 vs `getActiveNotifications()` 核账（10秒发布宽限），触发源=resume＋todo变更信号＋前台15秒轮询；设备复验 PASS（单条划掉台账摘除/摘要重绘、整组划掉全摘、任务面不动=PRO-AC-60）。**D-B9-02 关闭**：journal 增 hasPendingIntent、三文案闭集、详情页“结果未确认＋再试一次”可点行接 TodoCommands，设备复验 PASS（run-as 注入 intent→点行完成恰一次落库）。**复验暴露并自修新缺陷（1/2轮）**：headless isolate 写 shared_preferences 对常驻主 isolate 不可见（isolate 级缓存）→ TodoNotifyChildRegistry 读前 reload，+2 跨 isolate 回归测试。遗留：旧版APK在栏子通知（≤72h）仍带旧 deleteIntent（对账兜底）；Android16 折叠组整卡划掉=全组撤销（系统行为，两种划法台账都收敛）；证据 `.walkthrough-s5b/`（9图+6件dumpsys/ledger/logcat）。终态已还原。
- **S6 已交付（2026-11-27，中途承载空响应+限额两度中断后恢复完成）**：flutter analyze 0、全量 1045 绿（1019＋26）、debug 构建通过。落点：投影 schema v1 白名单（密钥/笔记正文排除，run-as grep 哨兵三态 0 命中）、六域同源读取器（readError 隔离不伪装空库）、computedAt=计算时刻（周期重画不改时间）、引擎单飞+合并刷新、changeSignal 写后钩子零侵入、headless 9秒守卫、MethodChannel 提交 temp+rename 原子写、六 provider＋布局（只读无写控件、点击深链、陈旧明示、updatePeriodMillis=1800000 系统下限即30分钟——真重算走钩子+启动/日期/时区/开机 headless）、values-night 跟随系统深色。**模拟器走查实证**：六类与数据中心同源对照、行/标题双深链、写后刷新、清空后诚实占位、离线缓存投影、7 widget id 系统通知全达（请求成功与可见分记）。**预算账目**：自修 2/2（picker InflateException→1px TextView；reapply 重复行→removeAllViews 幂等）＋根因 1/1（RemoteViews 白名单）已用满；两次中断（空响应/限额）为在途延续不计缺陷轮。遗留：launcher 对数值型建议 3x3 与 design-spec 4x2 差异（渲染自适应，功能不受影响，归设计席核对）；restore 备份恢复实现后应调 refreshNow（注释已预留）；标题深链坐标命中精度有限（行深链证据已足）。证据 `.walkthrough-s6/`，终态已还原。
- **S7 已交付＋设计席 Q7 令牌已交付（2026-11-27）**：S7=flutter analyze 0、全量 1092 绿（1045＋47）。OutboundGuard 两出口最终防线（失败默认不放行）、意图门保守白名单、命中集（更新时间倒序＋id 稳定＋NOTE-AC-17 候选预算）、端点指纹（FNV-1a，不含 key）＋已说明存储＋设置重置行、notesDerived 持久标记＋Q3 占位替换裁剪（重启重载后派生零回带）、重试复用同一 LlmRequest（identical 断言）、NOTE 哨兵资产＝假 dio adapter 捕获**实际请求体**（NOTE-AC-07~15/CHAT-AC-45 组件级全过；候选 NOTE-AC-14/16/17 标注候选层）。预算：自修 1/2＋根因 1/1（settings 组改走 D-B3-05 `_rows` 反馈锚）。遗留如实登记：守卫违规自然触发路径留 S8 真实链路；说明在途长挂无超时（候选口径，S8 走查复核体验）；命中判据为确定性子串启发（宁缺勿滥，真机走查扩展）；偏好键未进集中表（S8a 并回）；lastError 极端坏数据可能含历史文本（不进请求/导出/日志）。Q7=design-spec 升 **2026-11-26-b9-3**：accent-6（笔记·莓红 #823553/#C85F88）＋accent-7（习惯·苔绿 #597B32/#7FBC38）浅深两套＋accent-bg-6/7，白字对比度 8.13/4.88:1 达标，与既有色最小 ΔE00 13.7~18.3 如实标注待设备视觉复核；另四项口径一句一项入变更记录；换装点=result_card.dart＋data_center_models.dart（trend_line_chart accent-4 是记账身份不在范围）。
- **S8a 已交付（2026-11-27，client-polish-s8a 通用承载）**：flutter analyze 0、全量 1092/1092 绿（零净增，断言随行更新）、`check_tokens.dart` 71×2 一致、缺陷轮次 0。四处改动：①“账目”→“记账”用户可见文案收敛 43 处（10 lib＋8 test；内部标识符/注释不动）；②旧四域空态标题按原型逐域核对统一（物品/记账/待办/体重）；③accent-6/7 换装（app_tokens 增量表浅深全接，result_card＋data_center_models 换用并回收临时注释；trend_line_chart accent-4 为记账身份不动）；④notes_egress_explained 键并回 SettingsPrefKeys 集中表。额外不一致只登记未扩面：模型面 tool schema 仍写“账目”（仅进 LLM 请求非 UI，保留）；笔记/习惯空态句尾带句号差异（归 S8b 登记设计裁决）；测试内部自建 harness 文案不动。
- **S8b 已交付（2026-11-27，qa-b9-s8 通用承载）——批9达交付门**：四份材料落盘 docs/testing/cycles/2026-11-27-batch9/（RESULTS.md 总门=analyze 0、全量 1092 绿、release APK 60,820,936 B SHA-256 `20070484e0688fa39eb140ba4c1a033716e6b4aabb531c80ae3df5fd7181f86f`；AC-MATRIX.md 134 行恰好闭合＝D 设备 26＋C 组件 107＋R 真机移交 1（CHAT-AC-39 无 key 不可构造）＋N/A 0＋U 0，12 专业候选全组件层标注；REAL-DEVICE-MATRIX.md NR-1~11 真机移交；gate 日志在档）＋handoffs/2026-11-27-batch9/README.md。aapt2 图标门禁口径差异（资源表 drawable/ic_notification 在档且冒烟实际渲染）如实登记实质通过。模拟器跨片冒烟一次通过零新缺陷：无 key 诚实降级→手动建 3 条带提醒待办→拨时间 14:50 分条成组发布（冻结态 headless）→飞行模式点完成恰一次→widget 自动刷新同源（今天 0→2）→改截止 16:30→alarm 改排 16:20→新 revision 通知→深链；终态还原（末次提交 d87d905 不变）。D-B9-01/02 关闭。主理人抽检通过（134 行计数、SHA、材料齐全）。
- **下一步**：批9交付报告 DELIVERY.md＋复盘快报已落档；**待用户实机验收**：安装 APK 跑 NR-1~11 真机矩阵，android_user_confirmation 留空；提交/推送待用户明确指示。工作区未提交。
- **批 10 检查点（2026-11-28，全项目梳理修复，进行中）**：用户裁定「按梳理报告修复所有问题+补齐未覆盖验证」。批 9 工作区已整体落盘基线 **`72048c6`**（153 条目，未推送）。输入冻结与任务书：[2026-11-28-batch10/](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/handoffs/2026-11-28-batch10/FINDINGS-DIGEST.md)（INPUT-review-report.md=梳理报告原样副本）。**用户决定 AD-030~032 已落账**（总开关补实现／重复继承父代／撤销 5 秒窗）。修复范围=72 条已核实+基线两红项（dart format 240/270、裸色守卫）+五条未覆盖（release+aapt2、模拟器走查+集成测试、真实 LLM 探针、miniprogram 评审+npm run check）；排除项=C12-1（已定论）、C02-6（未复现）、C03-5/C03-6（筛选剔除）。波次：S10-1~S10-5 五片并行（文件互斥，第一波）→ S10-6 设置批与工程门面、S10-8 提醒预览（第二波）→ S10-7 kit 测试/别名/widget 原生（第三波）→ 分析师文档折入（第四波）→ QA+三审+裁决+交付门（第五波）。修复实例不跑重型命令；`flutter analyze`/测试由主理人波间串行把关。重型任务串行、单 AVD 纪律照旧。**承载偏差（2026-11-28）**：fused-android-client 席直派报 `model-not-found`（`magpie/minimax-cn/MiniMax-M3.1-Flash`，与批 9 同现象），按适配通道改通用代理承载同版席位简报（5 实例 client-fix-s10-1~5），未重试旧路由、未改持久席位配置。
- **批 10 进度（2026-11-28 07:45）**：代码修复片全部交付（S10-1~S10-10：第一波五片 + 设置批 + kit/widget 批 + 收尾小片 + notify 旁路）。门禁：`flutter analyze` **0 issues**；守卫双绿（裸色 0 违规、令牌 71×2 差异 0）；裸色正则误报已修（3/4 位须含 a–f，`#738`/`#123`/`#0000` 不再命中，14 形态单测）；全量测试 **1384 过 / 11 败**（首轮 15 败全闭环；新增 11 = S10-8 预览测试 10 + 设置行连带 1，已回派）；`dart format` **269/300 待格式化**，定为代码实例全收工后一次性执行。
- **本轮真缺陷（实例自查抓出，非测试问题）**：① `doneAt` 落库为 ISO 字符串，5 秒窗判定只认 num → 所有 uncomplete 恒超窗（S10-2）；② 规则引擎收入句发 `'in'`，ledger.add schema enum 是 `income` → 收入类规则句 schema 校验即拒卡（S10-1）；③ AD-031 第三条旁路漏修：通知上直接完成生成下一期不继承 reminder（S10-9 发现、S10-10 修）；④ `expiry_guard` 用 `substring(0,4)` 取年份，5 位年份截断漏判（S10-4 自修）。
- **AD-030 实现面**：发布门新增门 0 + 补投守卫 + 切换开关时 alarm 收敛（三处一致）；全局默认时机收窄为 10m/1h/1d/7d（相对提前量语义，「自定义」属单条）。**Kotlin 三项未编译未上机**（C10-2/C10-3/S04-4），S10-7 已写成 NR-W1~W3 承接，须并入真机矩阵。
- **批 10 完成（2026-11-28，交付报告已落盘）**：用户裁定「按梳理报告修复所有问题+补齐未覆盖验证」已执行完毕。**工程面完成，限定范围 PASS**。终态门禁：`flutter analyze` **0** ／ `flutter test` **1409 全过**（批 9 为 1092，净增 317）／ `dart format` **0/298** ／ 守卫双绿 ／ release **0.2.0+9**（SHA `d5f879b2…`，61,050,412 B）／ aapt2 图标门通过 ／ 模拟器走查 **12 项 PASS** ／ 真实 LLM 探针 **4 项 PASS** ／ `npm test` 1051 ／ `npm run check` 四闸 exit 0。**三审闭环且抓出本批修复自身引入的 4 条 P2 + 2 条 P3（全部已修+补测试）**：候选重放假成功（剥除表误把 title/name/date 当选择器）、`todo.undo` 绕过 AD-032、businessKey 备注严格比较致跨路径重复落库、笔记标题经写类回填出站、隐私文案与 `allowBackup=true` 不符、备份 tmp 排除漏项。交付材料：[DELIVERY.md](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/2026-11-28-batch10/DELIVERY.md)、[RESULTS](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/2026-11-28-batch10/RESULTS.md)、[WALKTHROUGH](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/2026-11-28-batch10/WALKTHROUGH.md)、[LLM-PROBE](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/2026-11-28-batch10/LLM-PROBE.md)、[QA-REVIEW](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/2026-11-28-batch10/QA-REVIEW.md)、[REVIEW-CORRECT](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/2026-11-28-batch10/REVIEW-CORRECT.md)、[REVIEW-SECURITY](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/2026-11-28-batch10/REVIEW-SECURITY.md)。**未验项**：widget 冷启动深链/移除最后一类（桌面实例未落位，Kotlin 无自动化）、AD-031/032 真机语义（需构造数据）、`integration_test` 3 败（该文件自批 2 后未运行，根因未定位，不声称通过）、App 内完整对话链路、ASR、深色/大字号/320 宽。**待用户**：实机验收 + 是否推送（8 个 commit 全在本地）→ **已闭环，见下段**。
- **✅ 批 10 真机验收与用户确认（2026-11-28，`android_user_confirmation` 已签）**：主理人经 adb/MCP 直接操作用户真机（真我 Neo7 / RMX5060 / Android 17）执行全程验收，**16/16 PASS**——逐项判定与证据见 [`DEVICE-RUN-2026-11-28.md`](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/2026-11-28-batch10/DEVICE-RUN-2026-11-28.md)。要点：NR-5 十二条话术全过（幂等/逐笔/浮点/候选卡真改，App 内真实 LLM 链路实证）；AD-030/031/032 三决定闭环（含通知上点「完成」的旁路：下一期生成+提醒继承+排程落地）；六类 widget 真实绑定+移除不误伤+页脚含日期；NR-W1 深链由**用户真人手点复核 PASS**（合成 `input tap` 不被 launcher 深链接受——桌面层验收必须真人手点，方法论记录在案）；`integration_test` 3 败定位为空气泡同源真实回归并修复（带 tools 空文本分支，真机实证修复有效；自动化测试缺口如实登记）。**用户两条亲测**：点 widget 标题落待办页 ✓、铃声可闻 ✓（根因=手机系统静音+oplus per-app 铃声/振动开关双层叠加，均已解除）。**用户指示原文**：「签吧，完成后一并提交然后推送」——签认落账后 17 个 commit 一并推送。**登记的后续**：7 条新发现（realme 闹钟延迟 2-3 分钟致截止时模式超窗、聊天撤销 5 秒窗真实网络下天然超窗、widget 月份疑 2025-11 等）见回执 §四，处置待用户裁决；**新需求「系统闹钟拉起」（SET_ALARM intent，对话+详情页双形态）已裁定批 10 收口后开工，批 11 首项候选**。NR-W7/W8 清空类与测试数据清理/ADB Keyboard 卸载由用户自行处理。
- **批 11 无真机部分完成（2026-11-28，交付报告已落盘）**：用户 16 项批量裁决落账 AD-033~038 后，六片并行开发（S11-1~S11-6，通用承载，文件互斥）全部回收——截止时窗口 60s→180s（AD-033）、撤销窗 5s→15s + spawn 同推 dueTime（AD-034/035）、聊天空文本占位三分支（AD-038③④）、系统闹钟拉起 SET_ALARM 对话+详情页双形态（AD-036）、物品分类管理（AD-037）、widget 月份键定位钉测试 lib 零改动（AD-038①）。**门禁五项全过**：analyze 0 ／ **1459 全绿**（1409+50）／ format 0/302 ／ 守卫双绿 ／ release **0.2.0+10**（SHA `d59cddae…01995`，61,181,588 B）+ aapt2 图标门；miniprogram 零共享改动 npm 闸不跑。**三审 PASS**（安全/正确性/测试有效性三席报告在 [2026-11-28-batch11/](https://github.com/LXHeart/CC-Helper-Android-history/tree/main/docs/development/handoffs/2026-11-28-batch11)）：10 条发现全闭环——安全 F1·P2 Kotlin 缺 hour/minute 范围校验（注释与实现不符）+F2 label 长度**当轮补修**；正确性 P3-1 旧「5 秒」注释 8 处**清扫**、P3-3 `_CategoryNameDialog._submit` 补 `on Object` 兜底；测试有效性 T-P3-2 `_undoWindow` 改 `todoUndoMs` **同源引用**消灭手工复本；其余 4 条 fail-safe/计划内缺口留档。**待用户连接真机**：批 11 回归 7 项（1A/2A/6A/7A/13/14A/3A）+ 9A 清空（先 adb pull 备份+授权）+ 10A ASR + 12A 守卫注入 + 11A 适配 + 16A 对 PRO-CANDIDATE-AC.md 回执；裁决点=S11-5 对话路径分类删除口径与 UI 不一致（保持现状登记）。交付材料：[DELIVERY.md](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/2026-11-28-batch11/DELIVERY.md)。推送未做（待真机收口后按用户指示）。
- **⚠️ 主理人操作事故与恢复（2026-11-28 08:15）**：主理人为撤销一个失败的大括号批量脚本，误用目录级 `git checkout -- cc_helper_app/lib cc_helper_app/test`，把本批全部未提交改动（约 40 文件）回退到 `3c2df2f` 基线。**恢复方式**：从 `~/.zcode/cli/db/db.sqlite` 的 `part` 表提取 10 个子代理共 572 条 Edit/Write 调用记录，按 `time_created` 升序重放——539 条成功、33 条 MISS（连续编辑同区域的 `old_string` 已被前一步改掉）。MISS 处由四个原属主（S10-4/S10-5/S10-6/S10-8）按会话上下文补齐，并逐文件核对 lib 侧完整性。恢复脚本已移出仓库（`/tmp/replay_batch10.py`），未污染提交。**教训**：① 撤销自己的改动时只能用精确文件路径，绝不用目录级 checkout；② 每个 wave 结束就提交一次检查点，避免大量未提交改动暴露在单点失误下；③ 子代理的编辑记录在 ZCode 会话库里可完整重放，是有效的灾备面。

- **批 11 真机执行（2026-11-29，回执已落档）**：设备换为小米 Mi 10 Ultra（M2007J1SC / Android 15 / `b395b4ae`，非批 10 的真我 Neo7），应用 0.2.0+10 与交付物逐字节核对一致。12 项清单：**PASS 9**（14A 六断言 / 13 对话+详情页双路径闹钟预填 / 1A 小米延迟 ≤21s 远优于 realme，附 Milk 物品提醒实证 / 2A 窗口内撤销成功且备份 JSON 持久证 / 7A 喝水下期 11-30+19:15 无漂移 / 3A widget 月份 2026-11 正确——S11-6 渲染缓存疑点排除 / 10A ASR 全链 / 12A 守卫拒发不取正文 / 11A 三态）+ **登记 1**（6A 空文本真机未复现，组件层桩测试已钉）+ **待授权 1**（9A 清空全部：备份已导出存 `~/Downloads/cc-helper-backup-20261129-1958.json` 无密钥、模块级清空笔记隔离性 ✓，清空全部含密钥清除副作用，等用户明确授权）+ **待用户 1**（16A 候选回执）。过程备忘：提醒卡不跨重启=设计内；WeType 拦 input text（通路=剪贴板粘贴/英文模式）；MIUI 屏蔽 uiautomator dump；工具幂等诚实 no-op；详情页「来源」对聊天创建待办显示「手动」（登记后续核对）。系统设置全部还原。回执与 6 截图：[DEVICE-RUN-2026-11-29.md](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/2026-11-28-batch11/DEVICE-RUN-2026-11-29.md)。**推送未做**（待用户指示）；工作区另有交付后未提交改动（主题精修/补测/DSH 线）不在批 11 范围，处置待用户。

- **可复用教训**：作者局部更新后需扫全稿的状态表/建议值/AC/自检，不能只核新增段；原生通知投递有效性门不可由 Dart 创建时检查替代；已答业务决定与整稿/原型确认是不同门（证据见上述两稿及 AD-018~026）。

- **批 12 检查点（2026-11-30，门禁回归与缺口对账）**：用户裁决主题按未交付处理并在本批补齐交付面（AD-040）；主题偏好键已并入 `SettingsPrefKeys` 集中表，主题用例 23+11 例；integration 入口对照已落在 `integration_test/tool_flow_test.dart`。门禁已归零：`flutter analyze --no-pub` exit 0，run `123f1606-a76d-434c-a51e-2807641bff88`，No issues found；全量 `flutter test` exit 0，1577 过 / 0 败 / 0 跳过，run `1179147b-9851-4296-a47d-4cf9432d8263`。旧缺口 7 项失败已逐条定位并修复，含 AD-041 四点口径：确认只认 `ctx.confirmationId`、v1 键集不变、分类删除单次提交失败回滚、重复确认单复述且不重复落库；另修复撤销完成后再完成不生成下一期。独立 QA 已完成（AC-QA-A1/A2/B1/B2 PASS），登记真机 integration 未执行、fake/fallback 与身份字段断言缺口。多模型评审子系统本批 5 个批次均 4/4 成员失败，属交付风险；三审与最终裁决尚未完成。`integration_test/chat_flow_test.dart`、`integration_test/tool_flow_test.dart` 需真机且未执行；release/真机验收未做。批 11 的 6 个 commit 仍由用户自行推送；9A 清空全部待明确授权；16A 候选待用户回执。恢复指针为当前项目根 `/Users/LXH/claude/CC-Helper-Android`，代码基线 `e396c5b3`，批 12 两片未提交。

### B 方向真机实测与布局回归修复收口（2026-12-03）

- **测试设备与保数据升级路径**：Xiaomi 10 Ultra（`b395b4ae`，Android 15，`arm64-v8a`）。预检确认本机 `~/.android/debug.keystore` 签名哈希 `9eeb8bf9` 与真机已装 `com.cchelper.app` `0.2.0+11`（release、非 debuggable）完全一致；串行构建 `arm64-v8a` release APK（`21.8MB`，编完即停 Gradle daemon），经 `aapt2` 与 `apksigner` 核验 `drawable/ic_notification` 保活及 5 档 `mipmap-*/ic_launcher.png`（48/72/96/144/192 RGBA）完整打包；以 `adb -s b395b4ae install -r` 原地覆盖安装两次，`firstInstallTime` 始终保持 `2026-11-29 00:24:11`，历史对话、脱敏模型密钥、六域业务数据及 `POST_NOTIFICATIONS`/`RECORD_AUDIO` 权限 100% 保留（未卸载、未 `pm clear`、未启模拟器）。
- **真机发现的 3 处本轮布局回归及闭环修复**：
  1. `SettingsRow`（`lib/settings/settings_widgets.dart`）与 `DataCenterRowTile`（`lib/data_center/data_center_widgets.dart`）在 `Row` 内将左侧 `Expanded` 与右侧 `Flexible` 1:1 并列，导致右侧 Switch/值/箭头停在页面中线 → 改为受控最大宽度的 `ConstrainedBox`，右侧严格贴右对齐；
  2. `ModuleDetailPage`（`lib/data_center/module_detail_page.dart`）中 `_StatusPill` 作为 `ListView` 直接子项被拉伸为整行全宽横条，且 `dc-detail-fields-card` 内 `Column` 缺少 `crossAxisAlignment: CrossAxisAlignment.stretch` 导致字段居中 → 外包 `Align(Alignment.centerLeft)` 并补 `CrossAxisAlignment.stretch`；
  3. `DataCenterFieldTile`（`lib/data_center/data_center_widgets.dart`）堆叠阈值 `maxWidth < 400` 令标准 392dp 手机（卡片内宽 ~328dp）全部误入堆叠 → 收敛为 `maxWidth < 260`（320dp 窄屏与 `>=1.5×` 字号仍堆叠，标准手机整齐横排两列）。
- **修复后全量验证与真机复验**：补齐 3 条标准手机宽（392dp）几何对齐回归用例；全量 `npm run check` 全绿（`flutter analyze` 0、`flutter test --concurrency=1` **1573/1573**、75 令牌一致、582 对比度 0 FAIL、裸色 0 违规）；重编 `arm64-v8a` release APK 原地安装并实机目视复验通过：小米桌面第 3 屏新钴蓝双 C 启动图标（无白边锯齿）、聊天页（浅/深、用户气泡、简报卡、底栏）、设置页（浅/深、单选弹窗、强确认点遮罩与 Android 系统返回取消、三档主题切换并还原「跟随系统」）、数据中心首页（浅/深六域身份色含 AD-043）、物品/记账/待办/习惯空态、物品详情与编辑表单全部通过。
- **次要观察项与未覆盖边界（诚实登记）**：
  - 物品详情页底部「到对话中修改这条」页脚色块未满宽（左右留白边，次要视觉细节，未阻塞功能）；
  - 未在真机执行：发送真实对话触发 LLM/ASR 网络写回、高字号（2.0×）系统级设置切换、通知推送到达触发与冻结项（原生启动页/桌面小组件仍为旧方向，按 AD-042 未改）；未运行 `integration_test/` 或旧 capture/sweep 脚本。

### B 方向改造本机开发收口检查点（2026-12-03）

- **用户最新指令**：「我手机已经连上电脑了，等你完成所有开发工作后可以直接实机进行测试」。
- **本机开发全部落地并线性快进至 `main`（无合并提交、未推送）**：
  - `a1d273ca` / `46ee8193`：AD-042 方向 B 授权与 AD-043 两项身份色候选 B 裁决（浅记账 `#66658E`、深体重 `#9E7DCC`）。
  - `4358e62a`：B 方向唯一设计真源、令牌（57 颜色 + 18 非颜色 = 75 项）、主题与守卫基础。
  - `9ebc3a16` / `3cc3b5dc`：全部 4 个 Android 页面切片改造（聊天、设置、数据中心基础、详情/表单/月历）与独立审查修复。
  - `990dd1f8`：Android 可点击原型切换 B 方向并接入唯一令牌真源（`npm run prototype:selfcheck` `--readonly` 23 项 ALL PASS、`selfcheck-output.txt` 字节未变；含非作者 7 张代表截图独立目视复核与 `WALKTHROUGH-B-2026-12-02.md`）。
  - `259018da`：B 方向桌面启动图标落地（独立设计师产出同一 SVG 矢量源 + `generate.sh` + 5 档 RGBA PNG 48/72/96/144/192 px，经非作者逐张看图评审 PASS 后仅替换 5 个 `mipmap-*/ic_launcher.png`，未动任何冻结原生/XML/Kotlin/构建文件）。
  - `24997b67`：关闭独立审查遗留真实 P2——恢复 `showStrongConfirm` 默认点遮罩取消契约，并补全点击遮罩与 `handlePopRoute()` 系统返回取消及焦点归还回归测试。
- **最终本机串行门禁（全部实跑通过）**：`flutter analyze --no-pub` 0 问题；`flutter test --concurrency=1` **1570/1570 全绿**；`check_tokens.dart` 75×浅/深一致；`check_contrast.dart` 582 判定项 PASS 582 / FAIL 0；`scan_bare_colors.dart` 0 违规；`node cc_helper_app/tool/check_android_design_spec.mjs` 与 `node --test cc_helper_app/test/tool/check_android_design_spec_test.mjs` 4/4 PASS；`npm run prototype:selfcheck` 23/23 PASS；5 个 `ic_launcher.png` 经 `file` 与 `sips` 核验尺寸与 RGBA 正确。
- **未验收项（即将进入真机阶段）**：真机实测（页面、浅/深/跟随系统三档、主要交互与桌面启动图标）、保留应用数据的安装路径核验、release APK 构建与 `aapt2` 资源核对（当前本机 swap ~5.5GB，构建前须评估内存压力）；按 AD-042 冻结的原生启动页与桌面小组件保持原样；既有 `.gitignore` 修改与 379 个未跟踪保护文件保持未触碰。

### B 方向改造检查点（2026-12-02）

- **授权**：AD-042 与 AD-043 见 [决定台账](history/decisions.md)；用户最新指令逐字引用：「批准，你使用workflow工具去开发，所有内容都开发完成之后你告诉我，我给你连接真机，你使用真机去测试」——开发与本机验证完成后才请用户连接真机。
- **已完成并提交（据本轮主控交接记录）**：授权记录 AD-042 / AD-043 与真源、令牌、守卫、主题基础提交 `4358e62a` 已在历史中，本轮不重做。页面改造提交 `9ebc3a16`（28 个文件）：聊天页、输入区、结果卡与趋势图切换为 B 方向 surface 色阶与令牌字阶；顶栏动作改中性字色，气泡、输入栏、横幅与普通结果卡移除多余描边；结果卡增加身份徽章、简报品牌徽章、失败危险边框及可换行卡头；趋势图与浮钮颜色和描边按令牌映射；补浅深主题与 320dp 覆盖。设置页与共享对话框改造设置分组、行、标题、共享单选/输入/强确认对话框及导出面板表现；保留设置业务回调、确认范围/返回值、选项选择绑定、日期与时间选择器调用及主题档位逻辑；更新既有布局/强确认断言，并新增浅深主题下 320dp 相关覆盖（原交接文本在“320dp /”处截断，未补推断）。数据中心共享组件、入口与列表改造顶栏、六模块入口、列表行、筛选 chip、空错态和搜索边界；分类管理、读取失败逻辑、确认/取消与重试回调保持原样；新增浅/深主题及 320dp、2.0 字号的首页、列表与分类覆盖。数据中心详情、表单与习惯月历完成表现改造：详情字段改无框 surface 卡，详情动作条与表单保存条取消上缘线，表单控件边界及焦点/错误状态使用对应主题令牌，月历普通日期格取消边框。独立审查修复已提交 `3cc3b5dc`。
- **实际验证（均为交接记录中的历史结果，本次仅编辑文档，未重跑）**：页面切片波次门禁 `npm run analyze:android` 与 `npm run check` 均退出 0（3 轮内；total = 5120.00M, used = 3784.88M, free = 1335.12M (encrypted)，memory free 47%，其它重型进程：无；Docker daemon 不可达，不视为无栈；本任务不需要 Docker）。独立审查修复后，`npm run analyze:android` 与 `npm run check` 均退出 0（1 轮内；total = 6144.00M, used = 5126.88M, free = 1017.12M (encrypted)，memory free 52%，其它重型进程：无；Docker daemon 不可达，不视为无栈；本任务不需要 Docker）。Node 设计规格守卫 `node cc_helper_app/tool/check_android_design_spec.mjs` 退出 0；`node --test cc_helper_app/test/tool/check_android_design_spec_test.mjs` 退出 0（该守卫不在 `npm run check` 链内，单独执行）。
- **未验收 / 未完成**：真机验收（页面、主题三档、320dp 与 2.0 倍字号真机走查、桌面图标、release 安装）安排在开发与本机验证完成、用户连接手机之后；本轮未查询、未安装、未操作设备，也未启动模拟器。`integration_test/chat_flow_test.dart`、`tool_flow_test.dart` 与 capture/sweep 未运行；在证明安装签名兼容、应用数据保留与截图缓存安全之前不执行，不清应用数据。原生启动页与桌面小组件仍是旧方向，按 AD-042 冻结未改，需用户另行授权解冻。Android 原型波次未执行浏览器交互与视觉验证（本机 jsdom / Playwright 不可用，且不允许安装依赖）。页面切片按要求未运行 Flutter test、Flutter analyze、build 或 integration_test；全量 Flutter 门禁未运行，新测试执行结果未验证。`node tool/check_design_contrast.mjs` 未能运行：文件不存在；已发现并通过的唯一设计规格守卫是 `node tool/check_android_design_spec.mjs`。页面切片未运行独立非作者目视或真实设备视觉验收。设置页与共享对话框未运行任务要求的 Flutter 测试、analyze、Picker/主题、聊天、数据中心及完整门禁；需编排脚本串行运行并在命令前后盘点资源；视觉截屏/真机目视评审未运行，真实视觉门为 NOT-VERIFIED；未执行 git stage/commit（该片明确禁止 git 写操作）。数据中心共享组件、入口与列表未运行 Flutter test、analyze、build，未执行资源预检及完整设计/全量门禁，未完成真实设备截图/独立视觉验收；计划要求本轮阻止 capture/sweep。数据中心详情、表单与习惯月历按要求未运行 Flutter test、analyze、build 或集成测试，样式和新增测试尚未由编排脚本执行验证；真实视觉验收未运行，集成/capture 门禁为 BLOCKED / NOT RUN。Android 原型浏览器走查未完成：大字控件聊天内容 200% 实测与溢出检查未做；未覆盖所有聊天结果状态卡成功/失败/待确认/撤销 × light/dark 组合，录音态与录音取消未完整按住验证；图表空态/极值/读取失败及所有文字边界态未逐项走查；设置原生日期/时间 picker 未实际打开；六类数据中心领域未在 light/dark 下完成所有列表、筛选、空/错误/读取失败、详情和表单全矩阵（320 视口只走查物品表单与列表首屏）；身份徽章仅抽查 mb1 或 mb3 样本，未逐个遍历所有 accent-N，样式矩阵不构成完整门禁通过。原型走查的 Docker 初始盘点命令失败（Docker daemon socket unavailable），资源状态未知，本次未启动或改动 Docker。原型目视评审席无图像输入，未执行，仅有走查员计算样式核对；真实浏览器走查未能执行（见原型走查员说明）。桌面启动图标候选稿留在 `/tmp/cc-helper-launcher-b/`，未通过独立目视评审，未改动工程内图标。release 构建未运行：交接记录称本机 swap 已用 5126 MB（阈值 3000 MB），Gradle 配置 `-Xmx8G`，为避免拖垮本机未启动 release 构建；机器空闲时可手动执行 `npm run build:android:release`。release APK 安装、真机走查与 aapt2 资源核对未运行，留给真机阶段。
- **未关闭的发现**：页面切片聊天页/输入区/结果卡/趋势图负责人报告：计划要求执行前后用 `bash cc_helper_app/tool/resource_preflight.sh` 盘点资源，但仓库中找不到该脚本；受限于不得运行 Flutter 测试/构建且全量验证由编排脚本负责，无法完成资源门与测试验收，请主控提供或修复资源盘点入口。设置页/共享对话框负责人报告：受授权范围约束，共享确认对话框在 Data Center 的行为/布局回归无法从本片实际执行，需由编排脚本运行 `data_center/expiry_category_manage_test.dart` 与 `data_center/data_center_writes_test.dart`；无跨范围源码变更请求，仅使用已提交的 `app_theme.dart` 与 `app_tokens.dart` 接口；独立复审或定向测试仍未通过。数据中心共享组件、入口与列表，以及详情、表单与习惯月历的独立复审或定向测试仍未通过。Android 原型波次真实浏览器走查或自检未通过，原型改动不提交；桌面启动图标候选图稿未通过独立目视评审，图标保持原样不提交；独立质量、正确性与安全审查两轮后仍有未关闭审查项。
- **恢复指针**：分支 `redesign-b-cobalt`（各阶段提交已快进 `main`）；本轮基线提交 `4358e62a`；工作区仍有此前就存在的 `.gitignore` 修改与未跟踪文件，处置待用户。以上分支及工作区状态为主控提供的记录，本次未运行 git 命令核验。

### 批 8 历史过程（2026-11-25～26，已交付并落账；以下为过程证据，不是当前待办）

- 范围：D-B7-02/03 关闭 + 92 AC 全量去向 + 性能复测 + 真机矩阵移交 + API 档位计划 + 交付收口。
- 已完成：`client-data-b8` 交付（D-B7-02 变更信号分域刷新 / D-B7-03 分享三态文案；625 测试绿、
  analyze 0、守卫双绿、变异 5 红 0 残留）→ 三审进行中（correct 由通用席承载，linuxdo 路由认证失败已登记）。
- 新发现（qa-b8-plan G-01，P1）：`kit.lunar`/`kit.kinship` 未注册（TOOL-AC-20 无法真正验收；
  实现注释称「已裁定后移」但无 AD/版本记录）→ **主理人裁定补齐两族**（AD-016），
  已派 `client-kit-b8`（lunar 复用既有引擎 + kinship JS 逐语义移植 + 金样本）。
- 三审进度：security **PASS 无阻断**（S4-1 注释隐患/S5-1 旧名密钥槽位/S5-2 分层，均登记）；
  correct **PASS 无阻断**（P3×10 登记，含 OV-7 注释锚点、commit 默认 all、域级失败跨 reload 缓存、
  weightDisplayUnitProvider 无消费者、emit 无 try/catch）；testing 进行中。
- **D-B8-01（P2，设备走查新发现）**：流式 tool_calls 的 name 与 id 分片到达时工具名为空 →
  「」不在清单失败卡间歇出现（kit 同句时成时败）。根因 `dio_llm_client.dart` 旧 275-292
  只取带 id 分片的 name；并复核出第二条同症状路径（重复 id 整条替换会抹名/清参数）。
  `client-b8-parser` 已修（解析器按 index 记忆/补发 `ToolCallName` + 队列回填/合并），
  677 测试绿、analyze 0、变异 4 红 0 残留；**正确性复核 PASS（0 阻断，P3×4/需补证 3）**，
  测试有效性复核进行中。修复后需重建 release 并在同 AVD 重跑 kit 三句与复制/展开。
- 设备走查进度（旧构建 `fbcab9d6`）：TC-001/002/003/004/201/202/203/212A/217A/217B/104/105/101/103/
  211/kit(成功+表外)/213/214/218/301/303 已执行并留证；302 量化 BLOCKED（gfxinfo 对 Flutter 无帧）；
  219 部分 BLOCKED（剪贴板读取/卡片展开窗口）。**待新构建**：TC-102 清空全部 + 修复后 kit/复制/展开补证
  + 最终性能/终态。结果见 `docs/testing/cycles/2026-11-25-batch8/RESULTS.md`。
- **最新（2026-11-25 09:1x）**：D-B8-01/02 均已修 + 两席复核（correct/testing）通过；终态门禁
  **680 测试绿 / analyze 0 / 守卫双绿**；最终 release `b619d118`（aapt2 图标=1）；设备复验：
  清空全部→冷启动后非默认阈值 **30 保留**、deviceId 不变、四域 0/0/0/0、密钥清空、对话保留；
  kit 两句在 **B-修1** 复验（无截图），B-修2 未重跑（delta 仅 storage，按无影响采信）；性能 冷启动中位
  **680ms**、PSS **88.7MB**，无 app ANR/FATAL（release-to-release 436→680ms +56% 登记 P3 观察）。
  设备已还原（时间真实/权限登记/通知面 0/Gboard 清除/unroot/AVD 关停）。QA Phase 2：**REVISE**
  （36/92 AC NOT-RUN，无未闭 P1/P2）；裁决官终裁：**REVISE（限定范围，非产品失败回流）**，
  见 `docs/development/handoffs/2026-11-25-batch8/ADJUDICATION-b8.md`。
  **补测轮（2026-11-25 晚，裁决 §8.4 执行完毕）**：B-修2→B-修3（D-B8-03 确认卡取消 payload，
  两席复核 PASS）→B-修4 `0a48a8d6` **补测轮最终构建**（D-B8-04 确认门模型旁路封堵：六工具门改
  ctx.confirmationId+executor 内部通道收紧，两席复核 PASS，**693 绿/analyze 0/守卫双绿/aapt2=1**，
  `gate-fixgate-*`）；Wave2-B/C 补测全执行（206/207/208A/208B/209/210/211④/212A/212B/204/205/
  kit 三句截图/219②③④/220/215/216），208A 三通道（出卡/取消/确认）设备复验 PASS，219② 复制
  内容剪贴板核对通过；Wave4-R 终态还原（pm clear 清真 key/时间真实/权限/AVD 关停/tmp 0）。
  **QA Phase 3：92=67 PASS+3 部分+0 FAIL+0 NOT-RUN+13 采信+1 NV+8 BLOCKED，建议条件 PASS；
  裁决官重判 `ADJUDICATION-b8-rejudge.md`：条件 PASS（2026-11-26）**，随关账回填已完成
  （AC-MATRIX CHAT-AC-26 行、D-B8-03/04 状态字段）。批 8 代码随条件 PASS 提交（sha `0a48a8d6…`）。
  **待用户书面接受 7 条条件**（rejudge §7.2）：①D-B8-02 写失败回落默认或下批修 ②G-16 口径二选一
  ③TOOL-AC-01/22 子断言下批补 ④移交项如实 ⑤10 张补拍=重建证据 ⑥P3 继承 ⑦接受后改措辞；
  任一不接受仅该项返工。**用户裁定已落账（2026-11-26，RESULTS §7.10）**：条件 1=D-B8-02 下批保险副本+重试；条件 2=G-16(a) →
  AD-017 修订、TOOL-AC-06 转 PASS（**92=68 PASS+2 部分**）；条件 3~7 接受。裁定后代码随提交推送。
  **Android 周期完成=待用户安装 APK 实机验证后确定（`android_user_confirmation` 留空）；下一平台暂不推进。**
  仍 BLOCKED/NV：语音 8、PRO-AC-11、TC-302、TC-103③。下批首项：D-B8-02 保险副本/重试 + TOOL-AC-01/22 补测 + parser P3 加固。
- 设备：AVD `Fused_Android_API_36` 已关停（补测轮终态；0 qemu、/tmp 0、key 已随 pm clear 删除）。
- 文档：派发件在 `docs/development/handoffs/2026-11-25-batch8/`（DISPATCH-data/qa/review/kit）；
  测试资产在 `docs/testing/cycles/2026-11-25-batch8/`（AC-MATRIX/TEST-PLAN/REAL-DEVICE-MATRIX/API-LEVEL-PLAN）。
- 恢复方式：读上述两目录 + 本段，按 `TEST-PLAN.md` 执行设备面；修复计数 D-B7-02/03=fix-attempt-1。

### 并发与资源

- 并发预算：主会话+并行成员按需；2026-11-22 两波共 3 席（分析师×2 轮+原型师×3 轮+设计师×1 轮，跨波并行/接力）均已闭环，均为文档/原型任务，无重型进程。
- Android SDK/AVD/MCP 预检：AVD `Fused_Android_API_36`（emulator-5554，启动 `~/.local/bin/fused-android-start`）自批 1 起按需启停；批 2 收尾已关停，下批启动前照 P0 规则重新盘点。
- 本机资源约束遵守全局 AGENTS.md：单栈、重型任务串行。

### 恢复指针

| 字段 | 值 |
|---|---|
| project_root | `/Users/LXH/claude/CC-Helper-Android` |
| 技能包根 | `/Users/LXH/.zcode/skills/fused-android-team` |
| context_path | 本文件 |
| decision_log_path | `docs/android/history/decisions.md`（AD-001 起） |
| conversation_log_path | `docs/android/history/conversations/`（历史走查门：[2026-11-22](history/conversations/2026-11-22-walkthrough-gate.md)）；批 9 答复来源与未决以 `requirements/batch9-draft/01-analyst-requirements.md` §1.2/§14 和 AD-018~026 为当前索引；最近开发交接=**2026-11-25-batch8**，测试=同批 RESULTS §7.10，不回退到批 7 |
| 业务需求基线 | `docs/requirements/{六模块}/prd.md`（版本见 docs/README.md） |
| 原会话方案存档 | `history/2026-11-21-deferred-plan-archive.md` |
| code 基线 | `d87d905`（批 8 用户裁定落账；批 8 实现提交 `c1c16cb`）。批 9 当前为文档工作区，未提交，未构建；以实际 `git status` 为准。远端 `git@github.com:LXHeart/CC-Helper-Android.git` 私有仓，SSH 通道——HTTPS 直连 github.com 在本机超时勿用；原 CC-Helper 旧远端已解除指向，勿推回 |
