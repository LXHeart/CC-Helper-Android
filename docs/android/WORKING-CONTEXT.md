# Android 改造工作共识（唯一恢复入口）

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
| 4 开发改造与测试 | **批 9 实现全部完成（S1~S8b，2026-11-27），交付门=待用户实机验收**：analyze 0、全量 **1092 测试绿**、release APK `20070484…f86f`（60,820,936 B，v0.1.0 minSdk26/targetSdk36）；134 AC 分层闭合＝设备走查 26＋组件层 107＋真机移交 1（CHAT-AC-39 无 key 不可构造）＋N/A 0＋未覆盖 0（12 专业候选单列标注，组件层不折算设备验收）；模拟器跨片冒烟一次通过零新缺陷；真机移交 NR-1~11。**Android 周期最终完成仍待用户安装 APK 实机验证（android_user_confirmation 留空），下一平台暂不推进** | [批 9 RESULTS](../testing/cycles/2026-11-27-batch9/RESULTS.md)、[AC-MATRIX](../testing/cycles/2026-11-27-batch9/AC-MATRIX.md)、[真机矩阵](../testing/cycles/2026-11-27-batch9/REAL-DEVICE-MATRIX.md)、[交付报告](../testing/cycles/2026-11-27-batch9/DELIVERY.md)、[移交](../development/handoffs/2026-11-27-batch9/README.md) |

### 批 9 当前检查点（2026-11-26，需求与设计增量；未获实现阶段门）

- **当前入口**：[需求草稿](requirements/batch9-draft/01-analyst-requirements.md)、[平台可行性报告](research/batch9-feasibility.md)；[00 主理人查证](requirements/batch9-draft/00-lead-findings.md) 为早期调查记录，其不精确处以分析稿补核为准，不能单独用作当前需求。
- **范围**：结果卡动作同排、六个月支出折线图、内部日期卡精简；新增笔记/每日习惯；六类数据中心手动离线管理；待办可选时刻+本地提醒；六类只读固定摘要桌面小组件。已答业务选择正式登记 **AD-018~026**，详细口径只维护在需求稿与台账，不在此重复全文。
- **来源纪律**：用户交互答案、主理人转述与团队范围解释分开；不称转述是逐字原话，不把建议值/沉默当确认；U18 是 U10 回填。todo 聊天删除不扩展、离线不补自然语言分支是主理人本期范围解释，随整稿阶段门透明呈现。
- **已完成**：两席最终需求/研究一致性修订已落盘并消费。需求当前 **2026-11-26-8**，**134条AC草案=122独立+12专业候选**，正式全量验收未执行，原型抽样触达不折算AC通过数；主理人实核两组编号无重复、五份相关文档本地链接存在、`git diff --check` 通过。研究已将 D12/D24/D23/D25 全改为已定映射，真实工程/实测缺口单列。AD-016/017 表格粘连已修。未新做平台联网调查、未安装参考 APK。
- **交互设计已交接**：唯一当前 `docs/design/design-spec.md` 已更新至 **2026-11-26-b9 完整候选**，沿成熟暖纸/梅子紫及浅深令牌，覆盖六类本地管理、图表/精简卡、提醒/通知直完/DST、笔记出网门、习惯历史与六类 widget；含页面/共享模拟/走查契约。设计席静态自检134 AC映射与24本地链接通过，未做视觉/运行验收、未改令牌/源码；已停笔。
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
- **批 10 检查点（2026-11-28，全项目梳理修复，进行中）**：用户裁定「按梳理报告修复所有问题+补齐未覆盖验证」。批 9 工作区已整体落盘基线 **`72048c6`**（153 条目，未推送）。输入冻结与任务书：[2026-11-28-batch10/](../development/handoffs/2026-11-28-batch10/FINDINGS-DIGEST.md)（INPUT-review-report.md=梳理报告原样副本）。**用户决定 AD-030~032 已落账**（总开关补实现／重复继承父代／撤销 5 秒窗）。修复范围=72 条已核实+基线两红项（dart format 240/270、裸色守卫）+五条未覆盖（release+aapt2、模拟器走查+集成测试、真实 LLM 探针、miniprogram 评审+npm run check）；排除项=C12-1（已定论）、C02-6（未复现）、C03-5/C03-6（筛选剔除）。波次：S10-1~S10-5 五片并行（文件互斥，第一波）→ S10-6 设置批与工程门面、S10-8 提醒预览（第二波）→ S10-7 kit 测试/别名/widget 原生（第三波）→ 分析师文档折入（第四波）→ QA+三审+裁决+交付门（第五波）。修复实例不跑重型命令；`flutter analyze`/测试由主理人波间串行把关。重型任务串行、单 AVD 纪律照旧。**承载偏差（2026-11-28）**：fused-android-client 席直派报 `model-not-found`（`magpie/minimax-cn/MiniMax-M3.1-Flash`，与批 9 同现象），按适配通道改通用代理承载同版席位简报（5 实例 client-fix-s10-1~5），未重试旧路由、未改持久席位配置。
- **批 10 进度（2026-11-28 07:45）**：代码修复片全部交付（S10-1~S10-10：第一波五片 + 设置批 + kit/widget 批 + 收尾小片 + notify 旁路）。门禁：`flutter analyze` **0 issues**；守卫双绿（裸色 0 违规、令牌 71×2 差异 0）；裸色正则误报已修（3/4 位须含 a–f，`#738`/`#123`/`#0000` 不再命中，14 形态单测）；全量测试 **1384 过 / 11 败**（首轮 15 败全闭环；新增 11 = S10-8 预览测试 10 + 设置行连带 1，已回派）；`dart format` **269/300 待格式化**，定为代码实例全收工后一次性执行。
- **本轮真缺陷（实例自查抓出，非测试问题）**：① `doneAt` 落库为 ISO 字符串，5 秒窗判定只认 num → 所有 uncomplete 恒超窗（S10-2）；② 规则引擎收入句发 `'in'`，ledger.add schema enum 是 `income` → 收入类规则句 schema 校验即拒卡（S10-1）；③ AD-031 第三条旁路漏修：通知上直接完成生成下一期不继承 reminder（S10-9 发现、S10-10 修）；④ `expiry_guard` 用 `substring(0,4)` 取年份，5 位年份截断漏判（S10-4 自修）。
- **AD-030 实现面**：发布门新增门 0 + 补投守卫 + 切换开关时 alarm 收敛（三处一致）；全局默认时机收窄为 10m/1h/1d/7d（相对提前量语义，「自定义」属单条）。**Kotlin 三项未编译未上机**（C10-2/C10-3/S04-4），S10-7 已写成 NR-W1~W3 承接，须并入真机矩阵。
- **批 10 完成（2026-11-28，交付报告已落盘）**：用户裁定「按梳理报告修复所有问题+补齐未覆盖验证」已执行完毕。**工程面完成，限定范围 PASS**。终态门禁：`flutter analyze` **0** ／ `flutter test` **1409 全过**（批 9 为 1092，净增 317）／ `dart format` **0/298** ／ 守卫双绿 ／ release **0.2.0+9**（SHA `d5f879b2…`，61,050,412 B）／ aapt2 图标门通过 ／ 模拟器走查 **12 项 PASS** ／ 真实 LLM 探针 **4 项 PASS** ／ `npm test` 1051 ／ `npm run check` 四闸 exit 0。**三审闭环且抓出本批修复自身引入的 4 条 P2 + 2 条 P3（全部已修+补测试）**：候选重放假成功（剥除表误把 title/name/date 当选择器）、`todo.undo` 绕过 AD-032、businessKey 备注严格比较致跨路径重复落库、笔记标题经写类回填出站、隐私文案与 `allowBackup=true` 不符、备份 tmp 排除漏项。交付材料：[DELIVERY.md](../testing/cycles/2026-11-28-batch10/DELIVERY.md)、[RESULTS](../testing/cycles/2026-11-28-batch10/RESULTS.md)、[WALKTHROUGH](../testing/cycles/2026-11-28-batch10/WALKTHROUGH.md)、[LLM-PROBE](../testing/cycles/2026-11-28-batch10/LLM-PROBE.md)、[QA-REVIEW](../testing/cycles/2026-11-28-batch10/QA-REVIEW.md)、[REVIEW-CORRECT](../testing/cycles/2026-11-28-batch10/REVIEW-CORRECT.md)、[REVIEW-SECURITY](../testing/cycles/2026-11-28-batch10/REVIEW-SECURITY.md)。**未验项**：widget 冷启动深链/移除最后一类（桌面实例未落位，Kotlin 无自动化）、AD-031/032 真机语义（需构造数据）、`integration_test` 3 败（该文件自批 2 后未运行，根因未定位，不声称通过）、App 内完整对话链路、ASR、深色/大字号/320 宽。**待用户**：实机验收 + 是否推送（8 个 commit 全在本地）→ **已闭环，见下段**。
- **✅ 批 10 真机验收与用户确认（2026-11-28，`android_user_confirmation` 已签）**：主理人经 adb/MCP 直接操作用户真机（真我 Neo7 / RMX5060 / Android 17）执行全程验收，**16/16 PASS**——逐项判定与证据见 [`DEVICE-RUN-2026-11-28.md`](../testing/cycles/2026-11-28-batch10/DEVICE-RUN-2026-11-28.md)。要点：NR-5 十二条话术全过（幂等/逐笔/浮点/候选卡真改，App 内真实 LLM 链路实证）；AD-030/031/032 三决定闭环（含通知上点「完成」的旁路：下一期生成+提醒继承+排程落地）；六类 widget 真实绑定+移除不误伤+页脚含日期；NR-W1 深链由**用户真人手点复核 PASS**（合成 `input tap` 不被 launcher 深链接受——桌面层验收必须真人手点，方法论记录在案）；`integration_test` 3 败定位为空气泡同源真实回归并修复（带 tools 空文本分支，真机实证修复有效；自动化测试缺口如实登记）。**用户两条亲测**：点 widget 标题落待办页 ✓、铃声可闻 ✓（根因=手机系统静音+oplus per-app 铃声/振动开关双层叠加，均已解除）。**用户指示原文**：「签吧，完成后一并提交然后推送」——签认落账后 17 个 commit 一并推送。**登记的后续**：7 条新发现（realme 闹钟延迟 2-3 分钟致截止时模式超窗、聊天撤销 5 秒窗真实网络下天然超窗、widget 月份疑 2025-11 等）见回执 §四，处置待用户裁决；**新需求「系统闹钟拉起」（SET_ALARM intent，对话+详情页双形态）已裁定批 10 收口后开工，批 11 首项候选**。NR-W7/W8 清空类与测试数据清理/ADB Keyboard 卸载由用户自行处理。
- **批 11 无真机部分完成（2026-11-28，交付报告已落盘）**：用户 16 项批量裁决落账 AD-033~038 后，六片并行开发（S11-1~S11-6，通用承载，文件互斥）全部回收——截止时窗口 60s→180s（AD-033）、撤销窗 5s→15s + spawn 同推 dueTime（AD-034/035）、聊天空文本占位三分支（AD-038③④）、系统闹钟拉起 SET_ALARM 对话+详情页双形态（AD-036）、物品分类管理（AD-037）、widget 月份键定位钉测试 lib 零改动（AD-038①）。**门禁五项全过**：analyze 0 ／ **1459 全绿**（1409+50）／ format 0/302 ／ 守卫双绿 ／ release **0.2.0+10**（SHA `d59cddae…01995`，61,181,588 B）+ aapt2 图标门；miniprogram 零共享改动 npm 闸不跑。**三审 PASS**（安全/正确性/测试有效性三席报告在 [2026-11-28-batch11/](../development/handoffs/2026-11-28-batch11/)）：10 条发现全闭环——安全 F1·P2 Kotlin 缺 hour/minute 范围校验（注释与实现不符）+F2 label 长度**当轮补修**；正确性 P3-1 旧「5 秒」注释 8 处**清扫**、P3-3 `_CategoryNameDialog._submit` 补 `on Object` 兜底；测试有效性 T-P3-2 `_undoWindow` 改 `todoUndoMs` **同源引用**消灭手工复本；其余 4 条 fail-safe/计划内缺口留档。**待用户连接真机**：批 11 回归 7 项（1A/2A/6A/7A/13/14A/3A）+ 9A 清空（先 adb pull 备份+授权）+ 10A ASR + 12A 守卫注入 + 11A 适配 + 16A 对 PRO-CANDIDATE-AC.md 回执；裁决点=S11-5 对话路径分类删除口径与 UI 不一致（保持现状登记）。交付材料：[DELIVERY.md](../testing/cycles/2026-11-28-batch11/DELIVERY.md)。推送未做（待真机收口后按用户指示）。
- **⚠️ 主理人操作事故与恢复（2026-11-28 08:15）**：主理人为撤销一个失败的大括号批量脚本，误用目录级 `git checkout -- cc_helper_app/lib cc_helper_app/test`，把本批全部未提交改动（约 40 文件）回退到 `3c2df2f` 基线。**恢复方式**：从 `~/.zcode/cli/db/db.sqlite` 的 `part` 表提取 10 个子代理共 572 条 Edit/Write 调用记录，按 `time_created` 升序重放——539 条成功、33 条 MISS（连续编辑同区域的 `old_string` 已被前一步改掉）。MISS 处由四个原属主（S10-4/S10-5/S10-6/S10-8）按会话上下文补齐，并逐文件核对 lib 侧完整性。恢复脚本已移出仓库（`/tmp/replay_batch10.py`），未污染提交。**教训**：① 撤销自己的改动时只能用精确文件路径，绝不用目录级 checkout；② 每个 wave 结束就提交一次检查点，避免大量未提交改动暴露在单点失误下；③ 子代理的编辑记录在 ZCode 会话库里可完整重放，是有效的灾备面。

- **可复用教训**：作者局部更新后需扫全稿的状态表/建议值/AC/自检，不能只核新增段；原生通知投递有效性门不可由 Dart 创建时检查替代；已答业务决定与整稿/原型确认是不同门（证据见上述两稿及 AD-018~026）。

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
