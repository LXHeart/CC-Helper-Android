# 批 9 交付门全量回归 RESULTS（S8b · qa-b9-s8 通用承载 · 2026-11-27）

> 执行：QA 职责通用承载（qa-b9-s8）。范围=批 9 交付门前全量分层回归与移交材料；**不修业务代码**（发现缺陷登记不修，测试自身问题除外——本轮无）。
> 分层判定与 134 条逐条去向见同目录 `AC-MATRIX.md`；必须真机项见 `REAL-DEVICE-MATRIX.md`；移交上下文见 `docs/development/handoffs/2026-11-27-batch9/README.md`。
> 纪律：五态如实闭合、重跑不加分母、组件层 PASS ≠ 设备 PASS、未执行即 NOT-RUN。

## 一、批 9 总门（本轮复跑，串行执行）

| 门 | 结果 | 证据 |
| --- | --- | --- |
| `flutter analyze` | **No issues found!（0）** | 会话内输出（3.3s） |
| `flutter test`（全量） | **1092/1092 全绿**（`+1092: All tests passed!`） | `gate-full-test.log` |
| `flutter build apk --release` | **Built** `build/app/outputs/flutter-apk/app-release.apk`（60,820,936 B；assembleRelease 68.5s） | `gate-release-build.log` |
| APK SHA-256 | `20070484e0688fa39eb140ba4c1a033716e6b4aabb531c80ae3df5fd7181f86f` | 构建后两端口令复核一致（cc_helper_app 相对路径与绝对路径） |
| badging | package=`com.cchelper.app` versionName=`0.1.0` minSdk 26 / targetSdk 36 / compileSdk 37 | aapt2 dump badging（build-tools 37.0.0） |
| aapt2 图标门禁 | **资源表 `drawable/ic_notification` 在档（0x7f070065）**。口径说明：批 8 门禁口径为 zip 内 `drawable/ic_notification` 路径计数=1；本批 release 构建资源文件名被缩短（zip 内 res/ 条目均为短名，路径计数=0），资源表条目存在且**通知图标在冒烟中实际渲染**（`.walkthrough-s8b/13`、`15` shade 截图状态栏与通知行图标可见）→ 门禁实质通过，口径差异如实登记，不改口径 | aapt2 dump resources + 冒烟截图 |
| 模拟器冒烟 | 全链路通过（§三），证据 22 件 + 还原留证 | `.walkthrough-s8b/` |

测试计数沿批（每片全量绿，增量为净新增）：S1 783 → S2 861 → S3 874 → S4 958 → S5 1005 → S5b 1019 → S6 1045 → S7 1092 → S8a 1092（零净增）→ **S8b 本轮复跑 1092（分母不变，重跑不加分母）**。

## 二、逐片交付摘要与证据指针（依据 WORKING-CONTEXT 批 9 检查点，不重复全文）

| 片 | 交付要点（一句话） | 门禁当时 | 证据指针 |
| --- | --- | --- | --- |
| S1 数据层基座 | notes/habits 独立信封键（主信封 v5 冻结）、todo v2 内存迁移零追发（AD-029②）、ReminderPlanner 纯函数、六域命令层签名冻结、备份 14 键、clearAll 7 槽、journal v1/v2 双轨、**D-B8-02 收口**（影子重写+失败重试，J12 四用例） | analyze 0、783 绿 | 检查点 S1 条；`test/storage/`、`test/core_logic/todo_v2_migration_test.dart` |
| S2 工具层与对话 | notes/habits 12 工具、todo v2 参数（dueTime/reminder 五模式）、D00b 设备今天+相对日期（OV-5）、AD-017 逐笔修订、D00d 统计三偏差修复+六点折线、D00a 动作同排、outboundPolicy 注册面 | analyze 0、861 绿 | 检查点 S2 条；`test/agent/todo_tools_v2_test`、`ai/prompts_rules_test`、`ledger_stats_d00d_test`、`chat/result_card_test`、`chat/trend_line_chart_test` |
| S3 数据中心可写化 | 六域页面/控制器接命令层、旧只读断言可写化、writes 断言 13 条、todo 手动删除强确认、习惯历史月历、设置六行复核（含中断续跑） | analyze 0、874 绿 | 检查点 S3 条；`test/data_center/data_center_writes_test` 等 |
| S4 提醒引擎 | 自建 alarm 桥（MethodChannel+TodoAlarm/Boot receiver+headless 9 秒守卫）、发布门八关表驱动、消费账幂等+补投、恢复对账矩阵、真实 tzdata 双模型、Manifest 仅两 receiver 权限零新增 | analyze 0、958 绿、debug 构建过 | 检查点 S4 条（含模拟器真通道冒烟：exact 到点→headless→门→发布；inexact skip 账；BOOT/TIME_SET/TIMEZONE_CHANGED 对账；Q4/Q9 实测） |
| S5 通知面 | 三渠道（静默/有声/摘要永远静默）、渠道路由、分条入组、完成 action 后台链（opId+journal+重读四门）、深链+失效诚实态、划掉仅移除显示、id 命名空间隔离、发布经 S4 端口单点替换 | analyze 0、1005 绿 | 检查点 S5 条；`.walkthrough/`（17 件） |
| S5b 缺陷修复小片 | **D-B9-01 关闭**（摘除插件划掉回调链→reconcileVisible 台账对账收敛）、**D-B9-02 关闭**（pending 三文案闭集+详情可点行） | analyze 0、1019 绿 | 检查点 S5b 条；`.walkthrough-s5b/`（15 件） |
| S6 widget | 投影 schema v1 白名单（哨兵 grep 三态 0 命中）、六域同源读取器、computedAt、单飞+合并刷新、changeSignal 钩子、MethodChannel 原子写、六 provider+布局、values-night | analyze 0、1045 绿 | 检查点 S6 条；`.walkthrough-s6/`（56 件） |
| S7 隐私门+Q7 令牌 | OutboundGuard 两出口失败默认不放行、意图门白名单、命中集预算、端点指纹+说明重置、notesDerived 标记+Q3 占位裁剪、重试复用同一请求、NOTE 哨兵捕获实际请求体；design-spec 2026-11-26-b9-3（accent-6/7） | analyze 0、1092 绿 | 检查点 S7 条；`test/chat/notes_sentinel_test`、`agent/outbound_guard_test` 等 |
| S8a 收尾 | 文案「账目→记账」43 处、旧四域空态标题统一、accent-6/7 换装、notes_egress_explained 并回集中表 | analyze 0、1092 绿、缺陷轮 0 | 检查点 S8a 条 |
| **S8b 本轮** | 全量门复跑 + AC 分层矩阵 + 跨片冒烟 + 真机矩阵 + 移交（本文件） | analyze 0、1092 绿、release `20070484…` | 本目录三件 + `.walkthrough-s8b/` |

## 三、模拟器跨片冒烟（S8b · 一条用户流跨四片 · 串行独占）

环境：`~/.local/bin/fused-android-start` 独占启动 AVD `Fused_Android_API_36`（emulator-5554，API 36 / Android 16，真实时间 2026-11-27 20:22 CST，时区 Asia/Shanghai）；安装本轮 release APK（SHA 见 §一）→ `pm clear` 全新态 → 授 POST_NOTIFICATIONS、`appops SCHEDULE_EXACT_ALARM allow`（登记为系统层前置，非产品默认）。**全程无 key**（用户 key 不代配；应用 baseUrl 为编译期常量，无法挂本地 mock，不修代码）。

| # | 腿（跨片） | 执行与观察 | 证据 |
| --- | --- | --- | --- |
| 1 | 对话（S2） | 全新首屏=对话+规则模式横幅+空库简报（2026-11-27 四块 0 口径）；发「提醒我明天15:00交报告」→ 诚实降级「这句我暂时理解不了，怕记错不乱猜…去数据中心核对，或配置密钥后使用完整对话」，无落库无猜测到期日（CHAT-AC-44 对话面）。CJK 直输通道失败（批 8 同款已知限制），改剪贴板粘贴通道成功——如实登记为输入通道偏差，不改判 | `01`/`02`/`03` |
| 2 | 数据中心手动建待办（S1/S3） | 待办表单逐项填写（标题/截止日 2026-11-28/截止时刻 15:00/提醒=提前 10 分钟）×3 条（交报告/取快递/交房租），全部落库；表单带诚实说明「待办已保存≠提醒已安排」（PRO-AC-33 面） | `05`~`09` |
| 3 | 提醒排程（S4） | `dumpsys alarm`：3 条 `TODO_ALARM_FIRE` exact 闹钟 2026-11-28 14:50:00.000（RTC_WAKEUP，exactAllowReason=permission，window=0） | `10` |
| 4 | 到点分条发布（S4/S5） | root 改系统时间到 11-28 14:49（`auto_time 0`+date），14:50:03 通知发布（应用此前被系统冻结 freezed——exact 唤醒 headless 完成门与发布）：3 子条（渠道 `todo_reminder_silent`、importance=2、同 groupKey、actions=1）+ 摘要（`todo_group_summary`、GROUP_SUMMARY、「有 3 条待办提醒」）；shade 中整组入 Silent 区、徽标 3、展开逐条完整 | `12`/`13`/`14`/`15` |
| 5 | 通知上点完成·离线落库（S5） | 开飞行模式（radio POWER_OFF）→ 展开交报告子条点「完成」→ 子条从 shade 移除（余 2 子条+摘要），无重复下一期；应用内待办页「已完成」页签=交报告 已完成、「今天」页签=交房租/取快递 今天到期（一组早前空读为刷新时序，复点后正确——非缺陷，过程如实记录） | `16`/`17` |
| 6 | widget 同源刷新（S6） | 桌面待办 widget（S6 会话遗留实例，仍活）完成前基线=逾期 0·今天 0+三行+更新于 8:33 PM；完成→自动刷新为**逾期 0 · 今天 2**+两行+更新于 2:51 PM（离线环境下 changeSignal 链生效），与数据中心逐值一致 | `11`/`18` |
| 7 | 编辑改截止→新 revision 重排（S3/S4） | 详情页编辑取快递 截止 15:00→16:30（提醒仍提前 10 分钟）→ 保存后 `dumpsys alarm`：唯一 `TODO_ALARM_FIRE` 改排 **16:20:00.000**（旧 14:50 已消费不复活）；拨时间过 16:20 → 子条（同 id 命名空间）文本更新为「截止 2026-11-28 16:30」新版本内容照发 | `19`/`20`/`21` |
| 8 | 深链落当前详情（S5/S3） | 点取快递子条正文 → 待办详情=当前版本（截止时刻 16:30、未完成、字段全、完成/编辑/删除/到对话中修改这条动作行），离线纯本地 | `22` |
| 9 | S7 遗留尝试 | ①守卫违规自然触发：需真实 LLM 出网链路，无 key 无法构造 → **BLOCKED（无 key）**，归 NR-5；②说明在途长挂体验：同因无法触发说明流 → **BLOCKED（无 key）**，归 NR-5 | `00-RESTORE-NOTE.txt` |
| 10 | 终态还原 | 飞行模式关、auto_time=1+date 回写真实时间（2026-11-27 20:44 CST，误差<15s）、时区 Asia/Shanghai 未动、pm clear Success、通知记录 0、unroot（uid=2000）、`emu kill` 后 0 qemu | `00-RESTORE-NOTE.txt` |

**结论：跨片冒烟全链路一次通过，未发现新缺陷。** 对话-真实 LLM 腿（工具落库路径）本轮不可构造（无 key），已按 CHAT-AC-44 的无 key 语义执行并如实分流至 NR-5；该分流不降低 S2 组件层证据地位，也不冒充真实模型序列证据。

## 四、缺陷台账（批 9 全量汇总，含各片自修；本轮 S8b 新发现 = 0）

| 缺陷 | 级别 | 来源片 | 内容与修复 | 轮次 | 状态 |
| --- | --- | --- | --- | --- | --- |
| D-B9-01 | P2（插件集成面） | S5 | flutter_local_notifications 23.0.3 ActionBroadcastReceiver 静态引擎守卫拦后续 dismiss 分发（首划也未落台账）；业务正确性不受影响。**S5b 修法=摘除插件划掉回调链**，改自有可见面对账收敛（reconcileVisible 台账 vs getActiveNotifications，10 秒发布宽限；触发源=resume+todo 变更信号+前台 15 秒轮询） | S5b 方案 1 个（两轮自修+一轮根因上限内） | **关闭**（设备复验 PASS：单条划掉/整组划掉/任务面不动=PRO-AC-60） |
| D-B9-02 | P3 | S5 | 完成处理中/失败可重试的详情内状态文案未接 UI。**S5b 修复**：journal 增 hasPendingIntent、三文案闭集、详情页「结果未确认＋再试一次」可点行接 TodoCommands | 1 | **关闭**（run-as 注入 intent→点行完成恰一次落库，设备复验 PASS） |
| S5b 新缺陷（未单独编号） | — | S5b | headless isolate 写 shared_preferences 对常驻主 isolate 不可见（isolate 级缓存）→ TodoNotifyChildRegistry 读前 reload，+2 跨 isolate 回归测试 | 1/2 | 已修+回归钉住 |
| S4 真实缺陷（未单独编号） | — | S4 | 启动期变更信号致 unplanned 换时区复活排程 → 修为 unplanned 准终局＋墙钟指纹（补 2 单测+设备复验） | 1 | 已修+设备复验 |
| S5 自修（未单独编号） | — | S5 | dismissIsolate 缺失（+2 接线断言） | 1 | 已修 |
| S3 自修 ×3（未单独编号） | — | S3 | 表单脏稿误报 / 日历 Material 祖先 / 删除确认插值 | 各 1 | 已修 |
| S3 越片（仅测试侧） | — | S3 | S1/S2 三处测试写死真实时钟的翻日隐患 → 测试注入受控时钟 | 1 | 已修 |
| S6 自修 2+根因 1 | — | S6 | picker InflateException→1px TextView；reapply 重复行→removeAllViews 幂等；根因=RemoteViews 白名单 | 2/2+1/1（预算用满） | 已修 |
| S7 自修 1+根因 1 | — | S7 | settings 组改走 D-B3-05 `_rows` 反馈锚（根因） | 1/2+1/1 | 已修 |
| D-B8-02 收口 | P2（批 8 遗留） | S1 | 清空全部偏好保留：同临界体重写 prefs 影子＋失败重试，J12 四用例含恰好两次尝试断言 | S1 内 | **收口**；两次全失败回落默认残余 P3 维持登记（批 8 用户裁定条件 1 已执行） |

中途中断（限额/空响应）均登记为额度中断非业务失败，不计修复轮次（检查点 S3/S5/S6 条）。

## 五、遗留与开放问题全量汇编（批 9 交付时点）

### 5.1 S8a 三条登记（原样继承）
1. 模型面 tool schema 仍写「账目」（仅进 LLM 请求、非 UI；保留不改）。
2. 笔记/习惯空态句尾带句号差异 → 待设计席裁决（S8b 转登，未改）。
3. 测试内部自建 harness 文案不随收敛改（有意保留）。

### 5.2 S7 遗留（本轮处置后状态）
1. 守卫违规自然触发路径：组件层有 OutboundGuard 测试；设备自然触发需真实 LLM → **本轮 BLOCKED（无 key）**，归 NR-5 步骤⑥。
2. 首次出网说明在途长挂无超时（候选口径）：体验复核归 NR-5 步骤⑤；实现不修。
3. 命中判据=确定性子串启发（宁缺勿滥）：扩展归真机走查 NR-5；「误放行」为缺陷判据、「漏发」不是。
4. 偏好键未进集中表 → **S8a 已关闭**（notes_egress_explained 并回 SettingsPrefKeys）。
5. lastError 极端坏数据可能含历史文本（不进请求/导出/日志）——登记观察。

### 5.3 S4 遗留
1. 补投「一次」按进程内收敛；重启后窗内 publishFailed 至多再试一次（P3 已知偏差，主理人裁定账 schema 不加重试计数）——本轮冒烟未实测越界，不立案；归 NR-3 观察项。
2. commander 数据源等价声明 → §8.3 专项（架构席切片复核另行安排，不在本 QA 范围）。
3. 双库/Doze 实测 → NR-3/NR-4。

### 5.4 S6 遗留
1. launcher 对数值型建议 3x3 与 design-spec 4x2 差异（渲染自适应）→ 归设计席核对；NR-7 顺带目验。
2. restore 备份恢复实现后应调 refreshNow（代码注释已预留）——**升级/恢复路径注意项**，与 NR-11 相关，未实现改动（QA 不修码，如实转登）。
3. 标题深链坐标命中精度有限（行深链证据已足）。

### 5.5 S5/S5b 遗留
1. 旧版 APK 在栏子通知（≤72h）仍带旧 deleteIntent——对账兜底已验证；升级场景由 NR-11 顺带覆盖。
2. Android 16 折叠组整卡划掉=全组撤销（系统行为；两种划法台账都收敛）→ NR-8 延展。

### 5.6 批 9 开放问题 Q3~Q10 状态
| # | 状态 |
| --- | --- |
| Q3 notesDerived 历史裁剪 | **已定**：占位说明替换（保留轮次结构），S7 实装，重启重载派生零回带 |
| Q4 headless 回调时效 | **已实测**：S4 模拟器真通道到点→headless 0.9~2 秒→门→发布；边界与兜底段落档；真机 Doze 复核归 NR-3 |
| Q5 组摘要 OEM 差异 | 真机矩阵覆盖（NR-1/NR-8）；不预编码 OEM 特判（维持） |
| Q6 12 条专业候选 | 按候选口径落码；分层验收完成（AC-MATRIX §九候选列），不视为用户逐项复核 |
| Q7 设计令牌 | **已交付**：design-spec 2026-11-26-b9-3（accent-6/7 浅深两套+对比度达标）；ΔE 如实标注待设备视觉复核（NR-9 顺带/真机走查） |
| Q8 投影存储载体 | **已定**：应用私有文件原子写（S6 实装） |
| Q9 插件 boot receiver 并存 | **已实测无冲突**（S4：插件 reschedule 不触碰 todo alarm id） |
| Q10 「最多一次 ≠ 必达」 | 已接受边界（AD-018/026），不追踪；NR-2/NR-3 内如实观察 |

### 5.7 批 8 继承项状态
- TOOL-AC-01/22 补测与 parser P3 加固：S2 已收口（组件层补测+加固；设备面 TOOL-AC-01 候选列举/22 确认成功路径未再设备重测，维持批 8 部分-采信口径，不回退）。
- G-16(a) AD-017：S2 提示词逐笔修订已落（TOOL-AC-32 静态+构造层钉住，真实序列 NR-5）。
- 语音 8 条（CHAT-AC-22~34 族）与 PRO-AC-11（7 天留存）：批 8 BLOCKED/NOT-VERIFIED **原样继承**，批 9 需求分母未含（批 8 92 AC 体系），不混入本批 134 计数。

## 六、后续（移交）
1. 用户实机验证：入口与清单见 `REAL-DEVICE-MATRIX.md`（APK SHA `20070484…f86f`）；Android 周期完成判定=用户实机确认后给出。
2. 架构席切片复核（QA 范围外另行派发）：含 commander 数据源等价声明复核、S8a 第 2 条设计裁决回流。
3. 主理人交付报告+复盘快报后关账；本 QA 不提交不推送，工作区保持未提交状态（以实际 `git status` 为准）。
