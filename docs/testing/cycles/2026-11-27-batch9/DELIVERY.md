# 批 9 交付报告（主理人 · 2026-11-27）

> 作者：fused-android-team 主理人。专业产出由真实成员完成（本批 fused-android-* 席位直派全部 model-not-found，全部改 general-purpose 通用承载同版席位简报，偏差已登记，见 §七）；主理人只负责范围、调度、现场 GUI、共识索引与交接，不冒充独立审查/裁决。QA 门由独立通用承载（qa-b9-s8）执行，其材料主理人只抽检不代写。
> 数据来源：RESULTS.md / AC-MATRIX.md / REAL-DEVICE-MATRIX.md（同目录）＋ WORKING-CONTEXT 批 9 检查点＋决定台账 AD-027~029。本报告不复制全量证据，只给结论与指针。

## 一、交付范围与确认基线

批 9（需求 2026-11-26-8）交付内容：

1. 结果卡动作同排（result_card 动作行 Row 同排，D00a）；
2. 数据中心六个月支出折线图（trend_line_chart，accent-4 记账身份不动）；
3. 精简日期卡（聊天面日期卡收敛）；
4. 新增笔记、每日习惯两域（信封 v2、NotesStore/HabitsStore、UTC 日序数 streak、49 工具注册）；
5. 数据中心六类手动离线管理（六域可写化＋表单/日历/表单页）；
6. 待办可选截止时刻＋本地提醒（原生 alarm 桥、发布门八关、DND 22:00–08:00 顺延 08:05、DST gap/overlap 挂起、deadlineRevision 改排、完成 opId 幂等+journal、三渠道分组通知、完成 action 离线恰一次、reconcileVisible 对账、深链详情）；
7. 六类只读桌面小组件（RemoteViews＋MethodChannel，投影 schema v1 白名单，密钥/笔记正文绝不进投影，updatePeriodMillis=1800000＋写后钩子真刷新）；
8. 笔记出网隐私门（OutboundGuard 两出口最终防线＋意图门白名单＋命中集＋端点指纹＋已说明存储＋设置重置）。

确认链：**AD-027** 用户整版确认批 9 需求与原型（2026-11-26，实现阶段门）；**AD-028** O-2 浮钮遮挡处置=位移避让（用户确认门选定，原型修订 4 落地）；**AD-029** 工程两项主理人裁定（Q1 不加文件锁强互斥；Q2 存量 todo 迁移后默认无提醒）。设计权威=design-spec **2026-11-26-b9-3**（accent-6 笔记·莓红 / accent-7 习惯·苔绿）；原型=修订 4（O-1/O-5 修复＋浮钮停靠避让，均经主理人实点验证）；工程权威=batch9-engineering-design.md（S1~S8 切片，534 行）。

## 二、总门（本轮复跑，详见 RESULTS §一）

| 门 | 结果 |
| --- | --- |
| `flutter analyze` | 0 issues |
| `flutter test` 全量 | **1092/1092 绿**（783→861→874→958→1005→1019→1045→1092，每片全量绿） |
| `flutter build apk --release` | **Built**，60,820,936 B |
| APK SHA-256 | `20070484e0688fa39eb140ba4c1a033716e6b4aabb531c80ae3df5fd7181f86f` |
| badging | `com.cchelper.app` v0.1.0，minSdk 26 / targetSdk 36 / compileSdk 37 |
| aapt2 图标门禁 | 资源表 `drawable/ic_notification`（0x7f070065）在档且冒烟实际渲染；zip 路径计数口径差异如实登记，实质通过不改口径 |
| 模拟器跨片冒烟 | 全链路一次通过，零新缺陷（证据 22 件 `.walkthrough-s8b/`，终态还原留证） |

APK 入口：`cc_helper_app/build/app/outputs/flutter-apk/app-release.apk`（SHA 同上）。**此 APK 即用户实机验证入口。**

## 三、AC 分层闭合（详见 AC-MATRIX.md）

**134 条正式 AC 恰好闭合**＝设备走查 **26**（D）＋组件层 **107**（C）＋真机移交 **1**（R：CHAT-AC-39 无 key 不可构造）＋N/A **0**＋未覆盖 **0**。12 条专业候选 AC 全部按候选口径落码并组件层标注，不折算设备验收、不视为用户逐项复核。计数纪律全程执行：TC 按用例、AC 按断言、重跑不加分母、组件层 PASS≠设备 PASS、未执行即 NOT-RUN。

## 四、已验边界与未验边界（如实）

**已验（模拟器与组件层）**：S4 真通道到点→headless 0.9~2s→门→发布；S5 三渠道分条成组/摘要静默/断网点完成恰一次/深链/失效诚实态；S5b 划掉对账（单条/整组/任务面不动）；S6 六类同源/双深链/写后刷新/离线缓存投影；S7 哨兵资产捕获实际请求体（NOTE-AC-07~15/CHAT-AC-45 组件级全过）；S8b 跨片冒烟（无 key 诚实降级→手动建 3 条带提醒待办→拨时间分条成组发布→飞行模式完成恰一次→widget 同源刷新 0→2→改截止→alarm 改排→新 revision 通知→深链）。

**未验（移交用户真机，入口 REAL-DEVICE-MATRIX.md NR-1~11）**：①通知声音/摘要真机呈现；②exact alarm 授权链与 OEM；③强停/重启/Doze；④真实时区/DST/农历边界；⑤真实 LLM 出网全链（含 S7 遗留守卫自然触发与说明在途体验——无 key 无法构造）；⑥最大字体；⑦launcher/widget OEM（含 S6 遗留 3x3 vs 4x2 差异核对）；⑧通知组折叠 OEM；⑨强制浅色；⑩性能（AD-015）；⑪升级迁移 todo v1→v2（存量数据）。另有批 8 继承项原样继承不混入本批计数：语音 8 条（CHAT-AC-22~34 族）、PRO-AC-11（7 天留存）。

## 五、缺陷台账摘要（全量见 RESULTS §四）

- **D-B9-01（P2，插件集成面）关闭**：flutter_local_notifications 23.0.3 划掉回调链被静态引擎守卫拦截→S5b 摘除插件回调链改自有 reconcileVisible 对账收敛，设备复验 PASS。
- **D-B9-02（P3）关闭**：完成处理中/失败可重试文案接 UI＋「再试一次」，设备复验 PASS。
- 各片自修 10 条全部已修且轮次在案（S3×3＋越片测试时钟、S4 换时区复活排程、S5 dismissIsolate、S5b 跨 isolate 缓存、S6 2+根因、S7 1+根因；S6 预算 2/2+1/1 用满）。
- **S8b 本轮新发现＝0**。中途中断（限额四度/空响应一次）均登记为额度中断非业务失败，不计修复轮次。
- D-B8-02（批 8 遗留 P2）S1 收口；两次全失败回落默认残余 P3 维持登记（批 8 用户裁定条件已执行）。

## 六、遗留与开放问题（全量汇编见 RESULTS §五，不扩面）

S8a 三条（模型面 tool schema 保留"账目"；笔记/习惯空态句尾差异归设计席裁决；测试内部 harness 文案不动）；S7 遗留（守卫自然触发归 NR-5、说明在途长挂无超时、命中判据子串启发、lastError 极端坏数据不进请求/导出/日志）；S4 遗留（补投"一次"进程内收敛 P3）；S6 遗留（launcher 数值型建议 3x3、restore 后调 refreshNow 预留注释、标题深链坐标精度）；S5/S5b 遗留（旧版 APK 在栏通知旧 deleteIntent 由对账兜底、Android16 组整卡划掉=全组撤销系统行为）。开放问题 Q3/Q4/Q7/Q8/Q9 已定或已实测，Q5/Q6/Q10 维持既定边界。批 8 继承项状态见 RESULTS §5.7。

## 七、偏差与承载纪律登记

- **席位承载偏差**：本批全部专业产出（需求/设计/原型/QA/实现）经 general-purpose 通用承载同版席位简报完成；fused-android-* 席位直派 linuxdo/minimax-cn/auto 路由均报 model-not-found（记录见项目记忆）。恢复 fused 席直派需用户侧刷新 linuxdo 凭据／修正 auto 路由模型名。
- **限额中断**：bigmodel individual-coding-plan 5 小时滚动限额四度中断（S3/S5/S5b/S6），每次先盘点在途态→保全检查点到 WORKING-CONTEXT→重置后续跑续缺口不重走，全部无损恢复；限额对子代理与主会话同源。
- **一次空响应中断**（S6，"Model returned no text"）：非限额非业务失败，唤醒同实例带断点事实续跑成功。
- 主理人职责边界未破：QA 门与实现门为不同独立承载；主理人对 S8b 材料只做抽检（134 行计数、SHA、材料齐全、aapt2 口径说明核读），未代写。

## 八、Android 周期完成判定

**android_user_confirmation 留空**：Android 周期最终完成待用户安装本 APK 并执行 NR-1~11 真机验证后落账；任何不接受项仅该项返工。下一平台按既定纪律不自动推进。

## 九、复盘快报（回调指令要求；完整复盘记录已落技能源档案）

**顺利环节**：①切片单写者纪律＋每片全量测试绿，八片接缝零撞车；②限额/空响应五次中断全部经 WORKING-CONTEXT 检查点无损续跑，零重走零返工；③S8b 跨片冒烟一次通过，八腿跨四片零新缺陷；④AC-MATRIX 134 行恰好闭合无凑数、无降格；⑤设备走查两次抓出组件层测不出的真缺陷（dismissIsolate 缺失、跨 isolate 缓存不可见），印证"组件层 PASS≠设备 PASS"。

**暴露问题**：①fused 席位直派全灭（model-not-found），整批改通用承载，独立性靠独立上下文+同版简报维持；②bigmodel 5h 限额四度打断长切片，S3/S5/S6 均在片中断笔，检查点救回但节奏受损；③CJK 直输通道失败（批 8 同款），冒烟改剪贴板通道；④aapt2 图标门禁 zip 路径计数口径随资源缩短漂移，需双通道口径；⑤模型偶发空响应中断。

**技能包修订建议**（登记处置状态；技能源修订须经用户授权后走 package-config→build→install 管线，本批未动技能源文件）：

| # | 建议 | 证据 | 处置 |
| --- | --- | --- | --- |
| R1 | 派发模板增「限额窗口预估与整片边界收口」字段：长实现切片派发时预估窗口消耗，完成门尽量收在整片边界，检查点字段（在途态/续跑方式）固化为模板必填 | S3/S5/S5b/S6 四度限额中断，收在片边界的 S7/S8a/S8b 零中断 | 采纳，待授权落地 |
| R2 | 席位派发条款强化：直派失败一次即整批切通用承载并登记偏差，不做逐席多次重试（最小活探针条款已有，本批实践证明"一次失败即切换"更省） | prototyper/designer/qa/adjudicator 直派全灭后切换均一次成功 | 采纳，待授权落地 |
| R3 | 视觉冒烟判据升级：冒烟须「逐字抄写一段转述里没有的小字并与 DOM/权威文本核对」，仅"说出一个标题"不暴露近形字误读 | "房租"误读"租房"一字之差事件（已入项目记忆） | 采纳，待授权落地（designer 简报） |
| R4 | aapt2 图标门禁口径改双通道：资源表条目存在＋设备实际渲染实证，弃 zip 路径计数 | 本批 release 资源名缩短致路径计数=0，资源表在档+渲染可见实质通过 | 采纳，待授权落地（quality/reference） |

R0（当场处置无需修订）：无——本批无新增"当场修"类；五次中断处置均按既有纪律执行。

## 十、交付物清单

- **APK**：`cc_helper_app/build/app/outputs/flutter-apk/app-release.apk`，60,820,936 B，SHA-256 `20070484e0688fa39eb140ba4c1a033716e6b4aabb531c80ae3df5fd7181f86f`
- **QA 门四件**：本目录 RESULTS.md / AC-MATRIX.md / REAL-DEVICE-MATRIX.md / gate 日志 ×2
- **移交**：`docs/development/handoffs/2026-11-27-batch9/README.md`
- **共识**：WORKING-CONTEXT 批 9 检查点（S1~S8b 逐片交付条＋可复用教训）；决定台账 AD-027/028/029
- **设计/原型/工程**：design-spec 2026-11-26-b9-3；原型修订 4（含走查记录与设计复核视觉附录）；batch9-engineering-design.md
- 工作区状态：批 9 全部变更**未提交**；末次提交 d87d905（批 8 收口）不变。提交/推送待用户明确指示。
