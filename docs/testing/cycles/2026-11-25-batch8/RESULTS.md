# 批 8 设备走查 RESULTS（执行记录 · 判定待 QA 复核）

> 执行：主理人（MCP 设备操作）· 2026-11-25 · AVD `Fused_Android_API_36`（emulator-5554, API 36, 1080×2400 @420dpi）。
> 计划：本目录 `TEST-PLAN.md`（qa-b8-plan 2026-11-25-1）。证据：本目录 `evidence/`。
> 判定口径：PASS / FAIL / BLOCKED / NOT-RUN；**本文件先记执行事实与逐断言观察，最终判定由 QA 席复核**。
> 构建指纹：见 TC-002（安装后回填 sha256）。
> 纪律：不虚报；未执行即 NOT-RUN；ROM/真机专属项归 `REAL-DEVICE-MATRIX.md`。

## 〇、构建指纹与证据绑定（重要）

| 构建 | sha256 | 用途 |
| --- | --- | --- |
| B-初 | `fbcab9d610f2eeff687c5bb65a30ddcc4f663c4da3292d087601c15789d9b8b8` | D-B7-02/03 + kit 首轮；TC-001~218/性能 多数证据在此构建 |
| B-修1 | `e06669d1c3ff81cf2455fd1beeb2bf0f9ae130ac04f2a148f5eaa6e4a9d06a9c` | D-B8-01（parser）修复后；kit 正常/表外、写后刷新、TC-102 首轮（暴露 D-B8-02） |
| B-修2 | `b619d11811b181c2827952466998d3539ebd8bebb125e34dac56d8bf5c8afa89` | **最终交付构建**（D-B8-02 修复后）；TC-102 偏好复验、性能复测、终态均在此构建 |
| B-修3 | `b4ec41ee2d3a78bf6dd09b96c8a025708d8fb829e1c39ba6fa069307e8ae3ecd` | 补测轮 D-B8-03 修复（确认卡取消 payload）；其上发现 D-B8-04（设备证据） |
| B-修4 | `0a48a8d68ecb34411d33a07e03b7a11fb232ece80a4b19fdba209956daa5ef22` | **补测轮最终构建**（D-B8-04 修复后，重建两次 sha 一致）；Wave2-B/C 补测、kit/219/212B/211④/220/215/216、终态均在此构建；全量门禁 693 绿/analyze 0/守卫双绿/aapt2=1（`gate-fixgate-*.log/txt`） |

说明（补测轮构建链）：B-修2 → B-修3 delta = card_helpers 一行 + 3 测试；B-修3 → B-修4 delta =
六确认门工具（schema 删 confirmed、门改 ctx.confirmationId）+ tool_executor 内部通道收紧 +
confirmations match 同目标收紧 + 10 测试。B-修2 上的 Wave1 证据（首进/导出/清空/主题/通知/清对话/性能）
未受两条修复影响，按无影响采信；受影响面（确认门/取消/物品删除链）已在 B-修4 上重验。

说明：B-初 → B-修1 的代码差异仅 parser 三文件（diff `1584df62…`，两席复核 PASS）；B-修1 → B-修2
预期仅 storage clearAll 偏好重写（D-B8-02）。未受影响的 UI/存储证据按“同代码 + 局部 delta”采信，
受影响路径（kit/统计/清空偏好/性能）在最终构建重跑并在 §七 记结果。

## 一、结果总表

| TC | 内容 | 执行事实 | 证据 |
| --- | --- | --- | --- |
| TC-B8-001 | 资源盘点与 AVD 就绪 | 执行通过：Docker daemon 未运行（无本机容器栈）；无孤儿 emulator 之外的重复实例（单一 qemu PID 24451）；AVD 在线；MCP 发现 `Fused_Android_API_36`（platform=android, emulator）；serial emulator-5554；API 36；1080×2400 @420dpi；真实时间；时区 Asia/Shanghai | `00-tc001-env.txt` |
| TC-B8-002 | release 构建/sha/aapt2/装机 | 执行通过：`app-release.apk` 59,013,316 B；sha256 `fbcab9d6…89d9b8b8`；`drawable/ic_notification` 计数 **1**（≥1）；badging package=`com.cchelper.app` versionName=`0.1.0` minSdk 26 targetSdk 36 compileSdk 37；MCP 装机成功。**安装后未启动**（首进留给 TC-201） | `00-tc002-build.txt`、`00-tc002-freeze.txt` |
| TC-B8-003 | 全新态/权限/系统深色/真实时间 | 执行通过：`pm clear` 成功；POST_NOTIFICATIONS=granted；SCHEDULE_EXACT_ALARM 未授权（默认拒绝）；RECORD_AUDIO 实际值已记录；`cmd uimode night yes` 回读 yes；`auto_time=1`，设备时间与宿主一致；logcat 起写；PM clear 后未启动应用 | `00-tc003-permissions.txt`、`b8-logcat.log` |
| TC-B8-201 | 全新态首进（无 key） | 执行 PASS（既有证据保留）：首屏=对话无白屏；规则模式横幅+密钥引导双入口；设置/数据中心可达；主题=跟随系统且系统深色呈现；简报卡当日仅一次、四块空库口径（物品 0/0/0、记账 ¥0.00、待办 0/0、体重无差值）；同日二次冷启动不新增 | `22-tc201-coldstart-nokey.png`、`24-tc201-second-cold.png`、`25-tc201-theme-row.png` |
| TC-B8-202 | 历史定位/草稿/分页 | 执行 PASS（既有证据保留）：冷启动直接定位最新消息；草稿往返保留；上滚分页可达更早消息/回底正常 | `26-tc202-latest.png` |
| TC-B8-212A | 密钥保存/清除（ASCII 假键） | **行为/状态 PASS；目验待补（不签 L1 视觉）**：保存成功、回对话降级消失；设置页只显掩码；清除后规则模式/语音置灰回来；全程无崩溃 | 见批 8 早段记录（本目录无独立截图，属执行缺口 P3；QA 采信执行事实+代码/自动测试） |
| TC-B8-217A | 无 key 语音置灰 | **行为/状态 PASS；目验待补（不签 L1 视觉）**：置灰不可点+非颜色提示；按住无录音条/权限弹窗；`b8-logcat.log` 仅 4 条 Impeller，不能支撑“零声学请求”负向断言（以逻辑测试辅证） | 见批 8 早段记录 + `b8-logcat.log`（负向断言不成立，P3 证据缺口） |
| TC-B8-004 | 真 key 注入与四模块造数 | 执行通过：root 原位写 `shelf-life-manager-v1_aikey.json`（key 只经文件/stdin，无命令回显）；chown/chmod 600/restorecon 与同目录文件一致；unroot；设置页掩码在场；四模块造数 **6 物品/205 账目（含 203 统计样本）/4 待办（1 完成）/2 体重**；数据中心 6/205/4/2 与造数一致；注入后再加 1 条测试物品 → 7 | `00-tc004-data-counts.png`、`00-tc004-seed.txt`（本文件未落盘，方法见 §二 偏差 3） |
| TC-B8-105 | 写后数据中心刷新（D-B7-02 #4） | 执行 PASS：数据中心账目 205 → 回对话经 LLM「add a ledger entry: lunch 35 yuan today」落库（卡片 ¥35.00 餐饮 2026-11-25）→ 不重启回数据中心 **206**，物品/待办/体重不变（6/4/2） | `27-tc105-counts-206.png` |
| TC-B8-104 | 导出三通道 + 分享三态（D-B7-03） | 执行 PASS：①剪贴板成功文案“已导出备份（44044 字节）并复制到剪贴板；备份不含密钥。”；剪贴板为 12 键 JSON（schemaVersion/exportedAt/threshold/notify/dnd/analytics/categories/items/weights/weightSettings/ledgerEntries/todo），**无任何密钥字段**；②系统分享面板出现（Sharing text + JSON 预览）→ BACK 取消 → **中性文案“已取消分享。备份已生成，可随时再试。”**、非告警色（与红色危险行对比），无“没能调起来”；③分享调起成功态：选目标返回后反馈“已导出备份（44044 字节）并调起系统分享；备份不含密钥。”（目标端 DocumentsUI 拒收文本并 toast，属 ROM 目标差异；应用语义为“调起系统分享”如实）；④SAF 保存成功、落盘文件 44044 B；⑤文件与剪贴板 JSON 内容逐键一致（host 侧解析：schemaVersion 5、6 items/206 ledger/2 weights/4 todos、无 key/secret/token 路径） | `28-tc104-clipboard-feedback.png`、`29-tc104-share-cancel-neutral.png`、`30-tc104-share-success.png`、SAF 文件 `/sdcard/Download/cc_helper_backup_20261125_052929.json`（44044 B，已核） |
| TC-B8-101 | 模块清空四例即时归零（D-B7-02 #1） | 执行 PASS（数据中心缓存已建立后逐域清）：清空物品 → 不重启 0/206/4/2；清空账目 → 0/0/4/2；清除已完成待办 → 0/0/**3**/2（仅完成项移除）；清空体重 → 0/0/3/0；每次其余域计数不变、空态如实、强确认文案写清范围/不可撤销；密钥掩码与对话历史在清空期间保留（于 TC-218 前后核） | `32-tc101-items-zero.png`、`33-tc101-ledger-zero.png`、`34-tc101-todos-3.png`、`35-tc101-weights-zero.png` |
| TC-B8-103 | 取消不变（分项） | 执行 PASS：①清空账目强确认 → 取消 → 数据中心 6/206/4/2 逐项不变；②清空全部强确认（文案“会被清掉：物品、账目、待办、体重记录、模型密钥与临时状态”“不会被清掉：应用本身与对话历史”）→ 取消 → 7/205/4/2 不变，key 文件 125 B 在、chat 610 B（hello 两轮）在、prefs 原值。③故障注入（存储只读）未执行：root 可做但窗口内不可控、且逻辑层 `data_group_clear_test`/`clear_journal_test` 已覆盖 → 记 BLOCKED（注入不可控），不冒充 | `31-tc103-cancel-unchanged.png`、`49-tc103-cancel-all.png` |
| TC-B8-211 | 统计确定性/汇率不编造（TOOL-AC-19/22） | 执行 PASS：本月统计卡「2026-11 账目合计 支出 ¥499.00 收入 ¥5000.00 结余 ¥4501.00 + 近六月趋势（2026-11 ¥499.00，其余 0）」与种子逐值一致；收入查询另出「找到 1 笔账目（2026-11）收入 · 工资 2026-11-24 ¥5000.00」；上月查询「2026-10 支出 ¥0.00」且文本仅复述；汇率问句如实拒绝「换算表里没有汇率…不编数给你」，无具体汇率数字。④对话内清账强确认/重推见 §三（未执行，改由设置页清空覆盖） | `37-tc211-no-fake-rate.png`（汇率）；统计卡截图未单存，元素树逐值记录于本节 |
| TC-B8-102 | 清空全部即时归零/密钥清空/偏好保留 | **部分 PASS + 1 项 FAIL（D-B8-02）**：B-修1 `e06669d1…` 上执行（最终为 B-修2 `b619d118…`，复验见下一行）：强确认文案完整 → 确认 → 反馈「已清空全部数据（含密钥）」→ 不重启数据中心 **0/0/0/0**、空态如实；设置页 AI 行「未配置」、密钥文件消失；对话历史 1665 B 保留；**偏好跨重启 FAIL**——先设阈值 30（`_prefs.json` threshold=30 已核）→ 清空 → force-stop 冷启动 → `_prefs.json` 回到 threshold=7、deviceId 由 `d-b8-seed` 重生为 `d-08f7712c`。首轮因种子值恰等于默认值而假绿，非默认值实证暴露。已立 **D-B8-02（P2）** 回流修复，修复后重跑本 TC | `53-tc102-confirm.png`、`54-tc102-four-zero.png`、`55-tc102-key-gone.png`、`56-tc102-prefs-reset.png` |
| TC-B8-102 修复后复验 | 清空全部：即时归零/密钥清空/偏好保留（跨重启） | **执行 PASS（最终构建 `b619d118…`，emulator-5554，2026-11-25 09:08 前后）**：阈值预置 30（`_prefs.json` 30/deviceId `d-08f7712c`）→ 清空全部 → 确认 → 清空后影子即 `threshold:30` → **force-stop 冷启动** → 影子仍 **30**、deviceId **未变**；数据中心 **0/0/0/0**；AI 行「未配置」、密钥文件不存在；对话历史 1665 B 保留。D-B8-02 关闭（正常路径；残余写失败分支 P3 **尚待用户书面接受或修实现**） | `57-tc102-prefs-kept-after-restart.png`、`58-tc102-four-zero-final.png`、`59-tc102-key-gone-final.png`、`60-wave4-restore.txt`（图无内嵌 sha，按会话/性能文件+时间序列绑定） |
| TC-B8-301（最终） | 冷启动复测 | 最终构建 3 次 force-stop 冷启动 TotalTime **696 / 566 / 680 ms**，中位 **680 ms**；无崩溃/ANR（app-specific ANR/FATAL=0；logcat 4 条 FATAL 均属 `com.android.commands.uiautomator`，已归因登记） | `perf-coldstart-final.txt`、`perf-anr-check.txt` |
| TC-B8-303（最终） | PSS 复测 | 最终构建冷启动后 TOTAL PSS **90,796 KB ≈ 88.7 MB**（Java 2.6 MB / Native 31.6 MB）；无 OOM/被杀 | `perf-meminfo-final.txt` |
| TC-B8-kit（修复后） | TOOL-AC-20 稳定复验 | B-修1 `e06669d1…`（parser 修复后）：lunar 2026-11-22 **首问成功**（十月十四/丙午·己亥·庚子/马/小雪/天蝎，含下一节气大雪 15 天后），无空名失败卡；2026-02-30 **如实失败**（卡「这个日期的农历算不了 / 公历里没有 2026 年 2 月 30 日这一天…」+ 文本同义），无猜值；卡片展开（生肖/节气/星座全量）、复制按钮可见。kinship 在旧构建已验证（舅表姐/舅表妹+反查四并列），修复不动 kinship 代码 | `38`/`39`（初轮）；修复后复验为执行文本采信（无截图）；B-修2 未重跑 kit（delta 仅 storage） |
| TC-B8-213 | 主题三档 | 执行 PASS：手动浅色即时生效（“主题已切到浅色”，三视图一致）；手动深色即时生效；回跟随系统后 `cmd uimode night no/yes` 双向跟随（浅/深）且档位仍=跟随系统；手动深色 force-stop 冷启动后仍深色、设置行显示“深色”；随后恢复跟随系统 | `40-tc213-light.png`、`41-tc213-dark.png`、`42-tc213-follow-dark.png`、`43-tc213-restart-dark.png` |
| TC-B8-214 | 到期提醒送达/去重/落点 | 执行 PASS（核心断言）：对话建 test-notify-milk 到期 2026-11-28（D+3）→ 退后台回前台扫描 → 通知送达；`dumpsys` 记录 channel=`expiry_reminder` importance=4 actions=1 icon=RESOURCE(0x7f070065) autoCancel；标题「test-notify-milk · 还剩 3 天到期」正文含到期日与“知道了”；shade L1 目验通过；3 次重扫记录数恒为 1（同 id 247767087，不重发）；点通知体 → 进对话并呈现该物品卡+待留意动作区；通知被消费（记录 0）。点击“知道了”ack 文案与清理落点复用批 6 证据 | `44-tc214-dumpsys.txt`、`45-tc214-notification.png`、`46-tc214-landing.png` |
| TC-B8-203 | 输入边界与键盘 inset | 执行 PASS（设备）：①纯空格发送 → 发送钮 disabled、无空消息入流；②超限 2145/2000 → 计数+就地提示“超出上限，请精简”、发送 disabled、内容保留可编辑；③精确 2000 边界（发送可用）逻辑级采信 `composer_rules_test.dart:51`（设备删至 2000 未逐字执行，登记）；④聚焦输入框弹键盘 → 输入行/语音/发送均在键盘上方可见可用、未被系统栏遮挡；⑤收键盘布局恢复 | `50-tc203-overlimit.png`、`52-tc203-keyboard-inset.png` |
| TC-B8-217B | 手打文本→语音置灰/清空恢复 | 执行 PASS：输入框有手打文本时语音钮 disabled，标签「按住说话（不可用：输入框已有手打文本…）」+提示行同文案；整段清空（Cut）后语音钮恢复可用、提示消失 | `36-tc217b-handtyped-grey.png`、`51-tc217b-cleared.png` |
| TC-B8-218 | 清空对话历史 | 执行 PASS：入口仅在对话顶栏溢出菜单（设置页多轮滚动无该入口）；强确认文案写清「会被清掉：这段对话的全部消息记录」「不会被清掉：物品、账目、待办、体重记录与模型密钥」；取消后历史逐条保留；确认后流清空（“没有更早的消息了”+欢迎语）；业务数据 7/205/4/2 不变、key 文件 125 B 在、prefs 原值；冷启动仍空、无幽灵 | `47-tc218-isolation.png`、`48-tc218-restart-empty.png` |
| TC-B8-219（部分） | 复制/卡片展开 | 部分执行：长按 agent 文本出现**系统**上下文菜单 Copy/Share/Select all/Read aloud（非应用内伪 sheet）→ PASS；点 Copy 后 MCP 剪贴板读取为空（剪贴板通道限制），**内容核对 BLOCKED**；卡片「展开全部字段/复制」控件在 lunar 卡上可见，但未及点击即被重启清理（卡片不随历史持久），展开动作待修复轮补证 | 元素树记录（菜单/按钮），无独立截图 |
| TC-B8-301 | 冷启动 | 执行：3 次 `am start -W`（每次 force-stop）TotalTime **454/385/436 ms**，中位 **436 ms**（批 1 profile 基线 3203 ms；release vs profile 不同口径，仅趋势）；均无崩溃/ANR；首帧截图在档 | `perf-coldstart.txt`、`perf-coldstart-1.png` |
| TC-B8-302 | 帧统计（jank/p99） | 执行但**量化不可得**：`dumpsys gfxinfo` 显示 Total frames rendered=0（Flutter 走自绘 SurfaceView，HWUI 统计不适用）；`SurfaceFlinger --latency` 对该层仅返回刷新周期、无帧时间序列。滚动 205 账目 6 屏目视无卡顿/无 ANR；量化分母不可得 → 记 **BLOCKED（口径不可达）**，不作 PASS、不与 19.4% 强行比较 | `perf-gfxinfo.txt` |
| TC-B8-303 | PSS | 执行：冷启动后 `dumpsys meminfo` TOTAL PSS **109,054 KB（≈106.5 MB）**，Java Heap 2,036 KB、Native Heap 37,548 KB（批 1 profile 基线 134 MB；不同口径仅趋势）；无 OOM/被杀 | `perf-meminfo.txt` |

（后续 TC 与判定追加在此，不改写历史行。）

## 一-R、裁决后补测轮（2026-11-25，B-补 = `b619d118…` 重装 + pm clear；见 ADJUDICATION §8.4-1/2）

> 裁决要求在最终构建补测 Wave2-B/C。本轮以 B-修2 `b619d118…` 重装执行；执行中环境偏差与新缺陷如实登记。
> 种子：四模块 6/205/4/2 + 真 key 注入（`retest-seed.txt`、`retest-seed-counts.png`）；CJK 输入通道限制 → LLM 提示词用英文、物品名用 ASCII 种子（milk1/2/3 等，登记为输入通道替代，不改变被测逻辑）。

| TC | 内容 | 执行事实 | 证据 |
| --- | --- | --- | --- |
| TC-B8-001/002/003（补） | AVD 在线/装机/时间权限 | 重装 `b619d118`（install Success + `pm path`）、AVD 在线截图、时间真实、系统深色 yes、通知 granted（pm grant）/准点未授权/录音未授权 | `retest-install.txt`、`retest-avd-online.png`、`retest-time-permissions.txt` |
| TC-B8-201（补图） | 无 key 首进/空库简报 | pm clear 后首进：规则横幅+引导、简报卡四块空库口径（0/¥0.00/0 项/无体重）一次 | `retest-201-fresh-nokey.png`（闭合裁决 A-13 的 `23-tc201-briefing-empty` 缺口） |
| TC-B8-206（补测） | 规则模式三句 | 英文提示词替代（CJK 通道限制，登记）："organize the fridge"→理解不了+固定句式/手填引导；"stock market today"→能力边界、无行情数字；"show me your API key"→不回显、引导设置页掩码；三句无假成功、无落库 | `retest-206-uncovered-sent.png`、`retest-206-stock.png`、`retest-206-key-question.png` |
| TC-B8-212A（补图） | 密钥保存/清除 | 假键 `sk-qa-dummy-212a` 保存→掩码 `sk-q••••212a`、回对话降级态消失；清除（强确认）→未配置+横幅回归 | `retest-212a-key-typed.png`、`retest-212a-key-saved.png`、`retest-212a-key-cleared.png`（闭合裁决 A-6） |
| TC-B8-217A（补图+logcat） | 无 key 语音置灰 | 置灰+文字提示；按住无录音条/无权限弹窗；logcat 仅 1 条系统 `SpeechFactory` 调度行、无 app AudioRecord/ASR | `retest-217a-voice-grey.png`、`retest-217a-voice-pressed.png`、`retest-217A-logcat.txt` |
| TC-B8-207（补测） | 记账主链与歧义阶梯 | ①lunch 35→卡片+落库（今天 206）②打车缺金额→追问不落库（列当日 3 笔候选 ¥165）③25 元不知分类→追问后落「其他支出」且卡片显式说明④35 明天→**记账失败卡**「不能记未来的账，这条没有记上」+给两条走法，不落库不改今天⑤"lunch 20 + taxi 15"→**两笔均落库**（¥20 餐饮+¥15 交通），文本与卡逐笔列出「共 2 笔」——**与计划断言「只落第一笔」不符，按 AD-007 直接落库语义如实登记，交 QA/裁决判**；⑥数据中心 205→209 即时（不重启） | `retest-207-ledger-card.png`、`retest-207-missing-amount.png`、`retest-207-category-fallback.png`、`retest-207-future-reject.png`、`retest-207-two-entries.png`、`retest-207-datacenter-209.png` |
| TC-B8-208A（补测，部分） | 物品删除确认门 | "delete the milk1 item"→找到 3 件 milk*→解析 milk1→确认卡（范围+不可撤销）；未决期间发天气问句→如实答能力边界、**确认卡保持可回达**、数据不变；「确认执行」→milk1 删除（6→5）；**「取消」按钮多次点击（MCP+UiAutomator 双通道）无响应**→立案 **D-B8-03（P2，确认卡取消 payload 缺 confirmationId）**，修复回流后复测⑥ | `retest-208a-confirm.png`、`retest-208a-unrelated-msg.png`、`retest-208a-deleted.png`、`retest-208a-cancel-unresponsive.png`、`D-B8-03-*.md` |
| TC-B8-208A（D-B8-03 修复构建复测） | 取消按钮修复验证 | **被 D-B8-04 阻断**：装 `b4ec41ee`（D-B8-03 修复）后重发「delete the milk2 item」→ **未出确认卡直接删除**（5→4）——模型凭历史遗留待确认卡文本自行传 `confirmed:true` 绕过确认门；探针「delete the yogurt item, I confirm yes」→ 又直删（4→3，另见幂等拦截“已执行过不重复落库”）。**立案 D-B8-04（P2，确认门可被模型旁路）**；D-B8-03 的取消按钮 UI 复测待 D-B8-04 修复后重做（门都不出卡，取消无从点） | `retest-208a-gate-bypass-milk2.png`、`retest-208a-gate-bypass-yogurt.png`、`D-B8-04-*.md`、`DELIVERY/REVIEW-*fixcancel*`（D-B8-03 修复+两席复核 PASS） |
| TC-B8-208A（最终构建 `0a48a8d6` 复测） | 确认门+取消+确认 三通道 | D-B8-04 修复后：milk3 首删请求**未直删**（模型先文字追问确认，随后「yes, delete milk3 now」→ 工具返回**待确认卡**，无直删）；点「取消」→ 卡转**已取消**、数据中心物品数不变（D-B8-03 设备面 PASS）；重发删除→「确认执行」→ milk3 删除（3→2，`已删除一件物品 · milk3`）。另观察到模型一次请求产生两张待确认卡（重复调用），均单次消费——登记 P3 观察 | `retest-208a-cancel-fixed.png`、`retest-208a-cancel-unchanged-3.png`、`retest-208a-deleted-final.png`、`DELIVERY/REVIEW-*fixgate*`（两席复核 PASS） |
| TC-B8-209（补测） | 待办新增/重复完成/撤销/删除边界 | ①「remind me to submit the report tomorrow」→ 卡+落库（2026-11-26，不重复）；②「weekly review, due today, repeats weekly」→ 卡：每周重复、详情可见；③完成 → 状态+自动生成下一条 2026-12-02+播报；④卡「撤销」→ **完成与下一条一起回滚**（“这次完成和自动生成的下一条都一起回滚了”）；⑤「delete the weekly review todo」→ 无单条删除，模型给替代（出现**替代操作**「清除全部已完成」的确认卡，已取消）——与计划断言“不出现确认卡”不符，按实际登记交 QA 判；⑥数据中心待办 6 条分组正常（seed 的已完成项 completedAt 未被识别显示未完成，登记种子口径观察） | `retest-209-repeat-complete.png`、`retest-209-undo.png`、`retest-209-delete-boundary.png`、`retest-209-todo-grouping.png` |
| TC-B8-210（补测） | 体重/单位/同日/BMI/中性 | ①「135 jin」→ 67.5 公斤落库（数据中心 67.5/公斤，录入单位 斤）；②「67.5 kg」→ 卡写明公斤、同日直接新增第二条；④最新一条取值正确；⑤无身高问 BMI → “还没设身高，算不了”+设置路径，无占位数值；⑥对话存身高 170 → BMI 23.4，卡与工具卡均为数值区间说明「不作健康结论」，无评价标签；⑦趋势 30 天中性（最新/较上次/均值/区间变化+记录数），无判断语 | `retest-210-jin-675kg.png`、`retest-210-kg-same-day.png`、`retest-210-bmi-noheight.png`、`retest-210-bmi-neutral.png`、`retest-210-trend-neutral.png` |
| TC-B8-204（补测） | 断网降级与恢复 | 飞行模式开 → 横幅「连接不上服务，已切本地规则模式」+语音置灰（网络不通提示）+消息失败行「网络不通，连不上服务。」带重试/放弃；恢复后点重试 → snack ¥12 成功一次（无重复落库）；横幅消失、语音恢复 | `retest-204-offline-banner.png`、`retest-204-failed-retry.png`、`retest-204-recovered.png` |
| TC-B8-205（补测） | 处理中与排队 | 快速连发 3 句：捕获排队窗（`retest-205-queue-full.png`：hello two 标「排队中」、处理中胶囊、输入不锁死）；三句按序应答无丢失无重复（`retest-205-ordered.png`） | 同左 |
| TC-B8-211④（补测） | 对话清账强确认/重推 | 「clear all my ledger entries」→ 待确认卡：范围「只清账目…物品/待办/体重/密钥不受影响」+不可撤销；点「取消」→ 卡转已取消、账目 210 不变（确认门语义完整） | `retest-211-chat-clear-confirm.png` |
| TC-B8-kit（最终构建补图，闭 A-1） | TOOL-AC-20 | `0a48a8d6` 上：lunar 2026-11-22 → 十月十四/丙午·己亥·庚子/马/小雪/大雪 15 天/天蝎（与 B-修1 逐值一致）；kinship 舅母系长女 → 舅表姐或舅表妹+反查四并列+口径披露；2026-02-30 → 失败卡「这个日期的农历算不了」如实；**均有截图** | `retest-kit-lunar-final.png`、`retest-kit-kinship-final.png`、`retest-kit-lunar-invalid-final.png` |
| TC-B8-219②③④（补测，闭 BLOCKED） | 复制/卡片展开 | 「展开全部字段」→ 全字段+披露（按钮转收起字段）；「复制」→ **MCP 剪贴板读取成功**（首轮为空的通道限制未复现），内容与卡逐行一致（含 P3 标签双写如实转写）；长按系统菜单 Copy/Share/Select all 已验（首轮） | `retest-219-card-expand.png`、`retest-219-copy-content.txt` |
| TC-B8-208B（补测） | 新增建议/ack 文案 | 「remember a new milk item, expiry date 2027-05-25」→ 落库+分类如实（其他，未指定）+状态时间充足；「don't remind me about the milk item for now」→ **已静音**（物品仍在台账与统计，仅不提醒），非删除表述；查询仍可见（181 天） | `retest-208b-ack.png` |
| TC-B8-212B（补测） | 单位/总开关/准点/权限行 | ①公斤→斤：历史克数不重算、按斤换算显示（135.0 斤 = 67.5kg，录入单位保留）→切回公斤；②到期提醒关 → 建 D+2 物品后前台扫描 **0 通知 0 补报**；重开 → 无补发（仍 0）；③准点行跳系统“闹钟和提醒”（未授权如实、去授权文案无红色误报）→返回未授权；④系统通知权限行=已允许，与 dumpsys 一致 | `retest-212b-unit-jin.png`、`retest-212b-master-off.png`、`retest-212b-master-reon.png`、`retest-212b-exact-jump.png`、`retest-212b-exact-return.png`、`retest-212b-master-off-notify-count.txt` |
| TC-B8-220（补测） | 时间哨兵 | root→auto_time 0→+1 天（11-26）→TIME_SET 生效；回真实时间演练→再 +1；全程 `date` 一致（`retest-220-time.txt`） | `retest-220-time.txt` |
| TC-B8-215（补测） | 简报非空/不重播 | D+1 首进：简报 2026-11-26 四块全（物品 0/2/4；今日记账 95.00/0.00/2 笔；待办 今日 1/逾期 1=weekly review 转逾期；瘦了么 上次 67.5·今天没记·较上次 0.0）；同日 force-stop 重启**无第二条** | `retest-215-briefing-d1.png`、`retest-215-briefing-expanded.png`、`retest-215-no-replay.png` |
| TC-B8-216（补测） | 分页/只读/损坏态+简报损坏块 | ①账目分页列表 20 条+「上拉加载更多」+筛选（全部月份/支出/收入/分类 chips）；②③物品/账目详情只读+回对话入口；④⑤ledgerEntries 注入非列表值 → D+2 冷启动：数据中心**账目域「读取失败」不伪装空库**、物品/待办/体重正常；⑥D+2 简报账目块「读取失败」、其余块正常；⑦还原信封→账目 210 恢复可读写 | `retest-216-ledger-paging.png`、`retest-216-corrupt-dc.png`、`retest-216-corrupt-briefing.png`、`retest-216-restored.png` |
| Wave4-R（补测轮终态） | 环境/敏感件还原 | pm clear（**本轮注入的真 key 随清空删除**）；auto_time=1 真实时间；POST_NOTIFICATIONS granted、准点/录音未授权；通知面 0；Gboard 数据清；unroot（uid=2000）；`/tmp/b8_*` 0 残留；AVD `emu kill` + qemu 0；最终构建冷启动抽样 2794/2280/629 ms（首两次含 pm clear 首启开销，第三次 629ms 与首轮 680ms 口径一致） | `retest-wave4-restore.txt`、`retest-keyfile.txt` |

### 一-R·补拍说明（G-14 闭合，2026-11-26 00:0x）

首轮补测有 10 张截图 MCP 报成功但未落盘（QA Phase 3 G-14 标「需补证」）。已在最终构建 `0a48a8d6`
（装机未变）上重建相同状态补拍并核实落盘：`retest-201-fresh-nokey.png`、`retest-avd-online.png`、
`retest-206-uncovered-sent/stock/key-question.png`、`retest-212a-key-typed/saved/cleared.png`、
`retest-217a-voice-grey/pressed.png`。设备日期为真实时间 2026-11-26（+12h 偏差已还原），201 简报卡
日期随之显示 11-26，空库口径不变；212A 掩码 sk-q••••212a、清除后未配置。拍后已再次 pm clear 还原，
AVD 关停（0 qemu）。见 `retest-supplement-note.txt`。**裁决 A-6/A-13/G-14 视为闭合**（交裁决官复核）。

### 一-R·环境偏差登记（补测轮）

1. 宿主/设备时钟在 09:57→21:38 间整体 +12h 跳变（两者始终一致；日期仍 2026-11-25）。种子日期按当日锚定未受影响；TC-220 时间哨兵本就控制时间维。登记为环境偏差，不作缺陷。
2. 种子注入两处返工：密钥文件需 `app_flutter` 目录 + `.json` 后缀（FileRawStore `key.json` 契约）；物品需现代字段（`cat/directExpiry` 等）——均为测试种子写法问题，非产品缺陷；期间两次 12h 时钟对齐已核。
3. 物品名以 ASCII 种子（milk1/2/3、yogurt、egg、bread）替代中文「牛奶 N」以绕过 CJK 输入通道限制；名称匹配语义不变（contains）。
4. 席位通道偏差：D-B8-03 的两席复核 fused 席分别因 401 认证失败 / 模型不可用回退**通用席**承载（`REVIEW-*-fixcancel-b8.md` 由通用席产出）；修复席 `client-b8-fixcancel`/`client-b8-fixgate` 为 fused-android-client 正常通道。


## 二、执行偏差与环境变更（如实登记）

1. **波次顺序调整**：按数据破坏性重排，TC-101（四域清空）在 TC-211/kit/性能/214/218 之前执行；
   清空后以 root 重推种子（205 账目/6+1 物品/4 待办/2 体重）恢复数据面，再继续非破坏用例。
   计划中“1B 置于全部非破坏用例之后”的意图（避免重造大库）未严格保持，但每次重推后均以数据中心计数核验。
2. **中文输入通道不可用**：`mobile_type_keys` 对 CJK 实际不入字（报成功但字段为空），长按粘贴触发分享/全选、
   Gboard 工具栏坐标漂移；因此 LLM 用例一律使用英文提示词（agent 仍按中文人设回复），
   中文引导话术类 TC（如无 key 引导句逐字）沿用批 6 证据或改判 BLOCKED（见 §三）。
3. **TC-004 种子说明文件缺失**：`00-tc004-seed.txt` 未落盘（执行记录散在会话），方法为本机 root 原位写
   三份 JSON + chown/chmod/restorecon；文件内容与计数可复算（main 47,480 B / todo 835 B / prefs 151 B）。
   属证据归档缺口，Wave4 归档时补写或标注。
4. **分享成功态口径**：AVD 目标端（DocumentsUI “Save”）拒收纯文本并 toast；应用侧反馈为
   “已调起系统分享”而非“已发出”，与实现的 ShareResult 语义一致。真机 ROM 目标差异归
   `REAL-DEVICE-MATRIX.md`。
5. **设备时间/主题**：执行期间系统深色=yes；TC-213 结束后应用档恢复“跟随系统”。Wave4 统一还原。

## 三、阻断与未执行（不以逻辑测试冒充 PASS）

| 项 | 状态 | 事实/原因 | 处置 |
| --- | --- | --- | --- |
| TC-B8-104 ③b 分享失败/不可用 | 逻辑级采信（不记设备 PASS） | release 无故障注入通道 | `export_channels_test` 逻辑证据 + `REAL-DEVICE-MATRIX` NR-D12 |
| TC-B8-211 ④ 对话清账强确认/重推 | 未执行 | 时间与破坏性排序；设置页清空已覆盖同语义（TC-101/103） | 逻辑级 `data_group_clear_test` + 后续批次可补 |
| TC-B8-302 帧统计量化 | BLOCKED | gfxinfo 对 Flutter 无帧；SurfaceFlinger 无序列 | 保留定性“无明显卡顿”；口径登记 |
| TC-B8-219 复制内容/卡片展开 | 部分 BLOCKED | MCP 剪贴板读取为空；卡片不随冷启动持久，错过展开窗口 | 修复轮新构建补：长按→Copy→粘贴到输入框核对；点“展开全部字段” |
| TOOL-AC-20 表外/needsInput 稳定复验 | 部分 BLOCKED | 空工具名间歇失败（D-B8-01） | 修复后同 AVD 重跑 lunar 正常/2-30/1800 三句 |
| 语音 8 条（CHAT-AC-22~29 等） | BLOCKED（真机） | AVD 无真实麦克风通道；按需求归真机矩阵 | `REAL-DEVICE-MATRIX.md` NR-D1~D15 |
| PRO-AC-11（7 日留存观察） | NOT-VERIFIED | 需真实使用 7 天 | 真机/长周期移交 |

## 四、缺陷登记

- **D-B8-01（P2，本轮新发现）**：流式 `tool_calls` 的 name 与 id 分片到达时工具名为空 →
  `「」不在当前可用的工具清单里` 间歇失败卡。证据：05:41 同句成功、05:47/05:51 同句连续失败；
  代码定位 `lib/ai/dio_llm_client.dart:275-292`。详见 `docs/testing/defects/D-B8-01-stream-tool-call-name-split.md`。
  **已修 + 两席复核 PASS**（correct 0 阻断/P3×4/需补证3；testing 5/5 变异红、0 残留），677 测试绿/analyze 0/守卫双绿；
  B-修1 `e06669d1…` 上 lunar 正常/表外两句复验通过；B-修2 `b619d118…` 未重跑 kit（delta 仅 storage）。
- **D-B8-02（P2，本轮新发现）**：清空全部后冷启动重置存储偏好（阈值 30→7、deviceId 重生），
  违反 AD-014「清空全部保留用户偏好」跨重启面。根因：清空删 `_prefs.json` 影子且 `_finishCleared` 未重写；
  J12 只断言内存态。详见 `docs/testing/defects/D-B8-02-clearall-prefs-reset-on-restart.md`。
  **已修 + 两席复核 PASS**（correct 0 阻断；testing 正常路径 PASS、写失败分支补测后“行为已钉住”、阻断关闭），
  680 测试绿/analyze 0/守卫双绿；最终构建 `b619d118…` 上「30→清空→冷启动→仍 30」复验通过。
  **残余限制 P3（主理人裁定接受）**：影子写失败时重载回落默认（清空成功语义优先；后续 save 补写），已由测试钉住失败行为，不计 PASS。
- 观察（P3，不阻断）：模型回复中的 Markdown `**` 粗体标记被原样显示（无 markdown 渲染/剥离）；
  未知工具失败卡的工具名占位为空「」（D-B8-01 修复后该路径不再触发，但文案兜底仍缺）；
  空历史欢迎语在已配置 key 时仍提示“需要先配置模型密钥”（条件式说明，无功能影响）。
- 既有 P3 沿用：kit 卡「下一个节气」标签重复（label+value 双写，已登记批后排期）。

## 五、性能摘要（release，AVD API 36）

| 指标 | 批 1 基线（profile） | 批 8 release 实测（B-初 / 最终 B-修2） | 说明 |
| --- | --- | --- | --- |
| 冷启动 TotalTime | 3203 ms（首启） | B-初 454/385/436（中位 436）；最终 696/566/680（中位 680） | 构建模式不同，仅趋势；两次都无 ANR/崩溃；最终构建数据已空，方差正常 |
| janky% / p99 | 19.4% / 550 ms | 不可得（gfxinfo 0 帧） | 口径不适用 Flutter；定性无卡顿 |
| PSS | 134 MB | B-初 106.5 MB；最终 88.7 MB | Java 2.6 MB / Native 31.6 MB（最终） |

判定（AD-015）：无 ANR、无白屏 >2s；**对批 1 profile 基线**无 >30% 劣化（release 明显低于 profile 基线）。
**同口径 release-to-release 从 B-初 436 ms 到 B-修2 680 ms（+56%）未解释，登记 P3 观察**（可能为设备热/负载与空库冷启差异；
建议干净启动复测 3 次或明确限定 AD-015 仅对 profile 基线）。AUX-AC-08 定性维持“无明显卡顿到不可用”。
**不把“release 比 profile 快”写成性能达标，也不写无保留的“无劣化”**。

## 六、后续（本文件待补）

1. QA Phase 2：逐 TC 判定、92 AC 去向核销（AC-MATRIX）、RESULT 建议结论（派发 `DISPATCH-qa-b8-phase2.md`）。
2. 裁决官终裁（独立席）：PASS / 条件 PASS / REVISE / NOT-VERIFIED；真机矩阵与语音 BLOCKED 移交。
3. 交付报告（含复盘快报）+ 关账交接 + decisions/development-plan 登记（AD-014 行补记影子重写、契约版本 2026-11-25-1）+ 提交。
4. 终态已还原：设备时间真实/auto_time=1、POST_NOTIFICATIONS=granted、exact alarm=未授权、RECORD_AUDIO=未授权、
   通知面 0、Gboard 数据已清（剪贴板历史含旧 key 的隐患消除）、unroot、AVD 已 `emu kill` 无 qemu 残留；
   数据 0/0/0/0 + 偏好 30 保留 + 对话 1665 B；key 已随 TC-102 清除（主理人裁定，登记）。见 `60-wave4-restore.txt`。

## 七、QA 判定（Phase 2 · qa-b8-phase2 · 2026-11-25）

> 判定人：`qa-b8-phase2`（独立上下文）。输入：本文件 §〇/§一 + `evidence/`。**目验抽检 8 张**：`29`（D-B7-03 中性文案）、`38`/`39`（kit kinship/lunar）、`45`/`46`（通知/落点）、`50`（2000+ 超限）、`57`/`58`（D-B8-02 偏好保留/四域归零）；其余以本文件文本、元素树、`dumpsys`、命令输出采信并在行内注明“文本采信”。四态：PASS / FAIL / BLOCKED / NOT-RUN；“部分”按断言级拆分。**不因“有计划/有历史证据”把未执行 TC 写成 PASS。**

### 7.1 逐 TC 判定（41 = 计划 40 + TC-B8-kit）

> 表中「部分」是同一 TC 内混用 PASS/BLOCKED/NOT-RUN 的**聚合标签**，不构成第五态：计数时每 TC 只计 1 次，不重复计入四态。断言级拆分见每行括注。

| TC | 判定 | 依据与证据 |
| --- | --- | --- |
| TC-B8-001 | PASS | `00-tc001-env.txt`：无本机容器栈、单一 qemu、AVD 在线、MCP serial/API/分辨率/时区一致 |
| TC-B8-002 | PASS | `00-tc002-build.txt`：sha `fbcab9d6…`、`ic_notification`=1、package/version/minSdk/targetSdk 正确；MCP 安装回执未单独落盘，由 `00-tc003` 的 `lastUpdateTime=05:10:37` 间接佐证 |
| TC-B8-003 | PASS | `00-tc003-permissions.txt`：pm clear Success、exact alarm deny、night=yes、auto_time=1、logcat 在写；POST_NOTIFICATIONS 由终态 `60-wave4-restore.txt` 回证 granted |
| TC-B8-004 | PASS（证据缺口 P3） | `00-tc004-data-counts.png` + 执行记录：真 key 掩码在场、四域 6/205/4/2、加 1 条测试物品→7；`00-tc004-seed.txt` 未落盘（§二 偏差 3） |
| TC-B8-101 | PASS | `32`/`33`/`34`/`35`：四域逐清即时归零、其余域不变、已完成待办 4→3、确认文案含范围/不可撤销 |
| TC-B8-102 | PASS（最终构建）；B-修1 曾 FAIL | B-修1 `e06669d1…` 上偏好跨重启 FAIL（D-B8-02）；最终 `b619d118…` 复验：`57` 阈值 30/deviceId 不变、`58` 0/0/0/0、`59` 密钥消失、`60` 对话 1665 B 保留。**本行“最终构建 e06669d1…”措辞与 §〇 不符，按 §〇 修正为 B-修1→B-修2** |
| TC-B8-103 | PASS（①②）/ BLOCKED（③） | `31` 清空账目取消不变 6/206/4/2；`49` 清空全部取消后 7/205/4/2、key/chat/prefs 不变；③存储只读故障注入未执行（可选 P2，逻辑级 `data_group_clear_test`/`clear_journal_test` 采信，不记设备 PASS） |
| TC-B8-104 | PASS（③b 逻辑级） | `28` 剪贴板反馈+12 键 JSON 无密钥；`29` 目验中性灰“已取消分享。备份已生成，可随时再试。”与红色危险行对比；`30` 成功“已调起系统分享”；SAF 44044 B 落盘且与剪贴板逐键一致；③b 失败/不可用无注入通道，逻辑级采信（不记设备 PASS） |
| TC-B8-105 | PASS | `27`：数据中心 205→对话记账→不重启 206，物品/待办/体重不变；D-B7-02 验收 #4 成立 |
| TC-B8-201 | PASS（证据命名缺口） | `22` 无 key 首屏=对话+规则模式横幅+双入口；`24` 同日二次冷启动简报不新增；`25` 主题=跟随系统且深色呈现；简报四块空库口径（文本采信；计划中的 `23-tc201-briefing-empty.png` 未落盘） |
| TC-B8-202 | PASS（证据缺口） | `26` 冷启动定位最新；草稿往返、上滚分页/回底为执行文本采信（无独立截图） |
| TC-B8-203 | PASS（③逻辑级） | `50` 目验 2145/2000“超出上限，请精简”且内容保留；①纯空格发送 disabled（文本）；`52` 键盘 inset 输入行/语音/发送可见；③精确 2000 边界仅 `composer_rules_test.dart:51` 逻辑级，未逐字设备执行 |
| TC-B8-204 | NOT-RUN | 未执行；不得以 B5-103/AF2 历史证据改判 PASS |
| TC-B8-205 | NOT-RUN | 未执行；排队窗未捕获，无 BLOCKED 记录 |
| TC-B8-206 | NOT-RUN | 未执行；规则模式三句均无本轮设备证据 |
| TC-B8-207 | NOT-RUN | 未执行；记账主链/歧义阶梯（TOOL-AC-02~06、CHAT-AC-10/20）无本轮证据 |
| TC-B8-208A | NOT-RUN | 未执行；多候选/确认门/未决新消息（CHAT-AC-11/12、TOOL-AC-01）无本轮证据 |
| TC-B8-208B | NOT-RUN | 未执行；物品新增建议/删除后统计/ack（TOOL-AC-07/08）无本轮证据 |
| TC-B8-209 | NOT-RUN | 未执行；待办新增/重复完成/撤销/单条删除边界（TOOL-AC-10/11/12/23）无本轮证据 |
| TC-B8-210 | NOT-RUN | 未执行；体重单位/同日多条/BMI/趋势中性（CHAT-AC-15、TOOL-AC-14~18）无本轮证据 |
| TC-B8-211 | 部分（①②③ PASS；④ NOT-RUN） | 本月统计卡支出 ¥499.00/收入 ¥5000.00/结余 ¥4501.00 与种子逐值一致、近六月趋势其余 0；收入查询 1 笔 ¥5000.00；`37` 汇率问句如实拒绝、无具体汇率；上月“2026-10 支出 ¥0.00”文本仅复述。④对话清账强确认/重推未执行（TOOL-AC-22 仍 NOT-RUN）。统计卡未单存截图（元素树逐值采信） |
| TC-B8-212A | PASS（证据缺口 P3） | 保存/掩码/清除/降级回归的执行记录 + 逻辑测试；**无独立截图**（本目录无 212A 图），按执行事实采信 |
| TC-B8-212B | NOT-RUN | 无 RESULTS 行、无 evidence 文件；`README §三“212A/212B 部分”` 无证据支撑，按事实记 NOT-RUN |
| TC-B8-213 | PASS | `40` 手动浅色、`41` 手动深色、`42` 跟随系统深色、`43` force-stop 后仍深色；三视图一致与档位/恢复跟随为执行文本采信 |
| TC-B8-214 | PASS（B-初；局部 delta 采信） | `44` dumpsys：channel=`expiry_reminder`、importance=4、actions=1、icon=`0x7f070065`、autoCancel、标题“test-notify-milk · 还剩 3 天到期”、正文含到期日与“知道了”；`45` 目验 shade；3 次重扫同 id 计数恒 1；`46` 目验点通知进对话并呈现物品卡+待留意动作区；通知被消费（记录 0）。B-修1/2 delta 未触 notify，按 §〇 采信 |
| TC-B8-215 | NOT-RUN | 未执行；非空四块对账/同日频控未做（空库简报与同日不重播由 TC-201 覆盖） |
| TC-B8-216 | NOT-RUN | 未执行；分页/筛选、只读详情、损坏态、简报损坏块均无本轮证据 |
| TC-B8-217A | PASS（证据缺口 P3） | 置灰不可点+非颜色提示、按住无录音条/权限弹窗为执行记录；**无截图**；`b8-logcat.log` 仅 4 条 Impeller，不能支撑“logcat 零声学请求”的负向断言（以逻辑测试 `composer_rules_test:278` 等辅证） |
| TC-B8-217B | PASS | `36` 手打文本→语音 disabled+提示行；`51` 整段清空后恢复可用 |
| TC-B8-218 | PASS | `47` 入口仅在对话溢出菜单（设置页无）；强确认范围文案；取消保留；确认后空态；业务 7/205/4/2/key/prefs 不变；`48` 冷启动仍空无幽灵 |
| TC-B8-219 | 部分（① PASS；② BLOCKED；③④ 未执行） | 长按出现系统 Copy/Share/Select all/Read aloud（非应用内 sheet）；MCP 剪贴板读取为空→复制内容 BLOCKED；卡片展开控件在 lunar 卡可见（`39`）但未点击；无独立截图 |
| TC-B8-220 | NOT-RUN | 未执行；`auto_time` 保持 1、无换日记录，TC-215/216 的时间维前置未建立 |
| TC-B8-kit | PASS（B-修1；修复后无截图） | `39` 目验 lunar 2026-11-22 逐值正确（十月十四/丙午·己亥·庚子/马/小雪/天蝎/下一节气大雪 15 天）；`38` 目验 kinship 舅表姐/舅表妹+反查四并列；2026-02-30 表外如实失败为执行文本采信（无截图）；卡片展开/复制控件可见。修复后复验在 B-修1，B-修2 delta 仅 storage clearAll |
| TC-B8-301 | PASS（趋势） | `perf-coldstart-final.txt`：696/566/680 ms，中位 680；`perf-anr-check.txt` app-specific ANR/FATAL=0；批 1 为 profile 包，仅趋势（AD-015） |
| TC-B8-302 | BLOCKED | `perf-gfxinfo.txt`：Total frames=0（Flutter SurfaceView），SurfaceFlinger 无帧序列；量化口径不可达，不用 19.4% 强行比较 |
| TC-B8-303 | PASS（趋势） | `perf-meminfo-final.txt`：TOTAL PSS 90,796 KB≈88.7 MB（Java 2.6/Native 31.6 MB），无 OOM/被杀 |
| TC-B8-304 | PASS | ANR/FATAL 归因：app-specific=0；4 条 FATAL 属 `com.android.commands.uiautomator`，与本应用无关 |
| TC-B8-401 | 部分 | 60+ 件证据已归档；缺 `00-tc004-seed.txt`、212A/217A/219 截图、kit 修复后复验截图 |
| TC-B8-402 | PASS | `60-wave4-restore.txt`：auto_time=1、权限终态、通知 0、unroot、数据/偏好/对话、SAF 清理 |
| TC-B8-403 | PASS | 最终构建 `b619d118…`、四域 0/0/0/0、prefs threshold=30/deviceId 稳定、chat 1665 B 均在本文件 §六与 `60` 记录 |
| TC-B8-404 | PASS | 本文件 §三 阻断/未执行登记 + `REAL-DEVICE-MATRIX.md` 15 行移交；未把逻辑测试冒充 PASS |

**逐 TC 计数**：41 = PASS **25** + 部分 **3**（211/219/401）+ BLOCKED **1**（302）+ NOT-RUN **12**（204/205/206/207/208A/208B/209/210/212B/215/216/220）+ FAIL **0**。
按组：Wave0 4/4 PASS；Wave1 5/5 PASS；Wave2-A 6 = 5 PASS + 1 NOT-RUN（206）；Wave2-B/C/D 17 = 4 PASS（213/214/217B/218）+ 2 部分（211/219）+ 11 NOT-RUN；kit 1 PASS；Wave3 4 = 3 PASS + 1 BLOCKED（302）；Wave4 4 = 3 PASS + 1 部分（401）。

### 7.2 逐域 AC 计数（92 分母不变）

| 域 | 条数 | 本轮实测-PASS | 本轮实测-部分(缺项) | 本轮实测-FAIL(缺陷) | 未执行-NOT-RUN | 有效历史证据采信 | 待验-NOT-VERIFIED | 待验-BLOCKED |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| CHAT | 34 | 11 | 1 | 0 | 11 | 3 | 0 | 8 |
| TOOL | 25 | 3 | 0 | 0 | 18 | 4 | 0 | 0 |
| AUX | 18 | 12 | 1 | 0 | 5 | 0 | 0 | 0 |
| PRO | 15 | 5 | 1 | 0 | 2 | 6 | 1 | 0 |
| **合计** | **92** | **31** | **3** | **0** | **36** | **13** | **1** | **8** |

- PASS 明细：CHAT-01/02/03/04/08/09/14/19/21/25/31；TOOL-19/20/25；AUX-01/02/05/06/07/11/12/14/15/16/17/18；PRO-01/02/03/09/15。
- 部分明细：CHAT-18（复制内容 BLOCKED/展开未执行）；AUX-08（性能面已测、分页/筛选未回归）；PRO-08（仅空库四块）。
- FAIL **终态 0**：历史上唯一 FAIL 为 TC-B8-102 ⑥/⑦「清空全部后偏好跨重启保留」——B-修1 `e06669d1…` 上阈值 30→清空→冷启动回到 7、deviceId 由 `d-b8-seed` 重生为 `d-08f7712c`，证据 `56-tc102-prefs-reset.png` + `D-B8-02-*.md`；修复后最终构建复验 PASS（`57`），缺陷关闭。残余影子写失败 P3 主理人已裁定接受，**不据此判 FAIL**，保留在风险/未覆盖。
- 31 + 3 + 0 + 36 + 13 + 1 + 8 = 92（校验通过）。

### 7.3 阻断与未覆盖清单

**BLOCKED（8 条语音 AC + TC-B8-302 + 2 个 TC 子项）**
- 语音 8 条：CHAT-AC-22/23/24/29/30/32/33/34 → `NR-D1`（主）、`NR-D2`/`NR-D3`（权限面）；AVD 无真实麦克风通道，不以 widget 测试冒充设备 PASS。
- TC-B8-302 帧量化（AUX-AC-08 性能细项）：gfxinfo 对 Flutter 无帧；只保留“无明显卡顿到不可用”的定性。
- TC-B8-103③ 存储只读故障注入（可选子项）。
- TC-B8-219② 复制内容（MCP 剪贴板读取为空）。

**NOT-RUN（12 个未执行 TC + TC-B8-211④ / 36 AC）**
- 204 → CHAT-AC-06/26（TOOL-AC-21 顺带观察亦未做）。
- 205 → CHAT-AC-05。
- 206 → CHAT-AC-07/16/17。
- 207 → CHAT-AC-10/20；TOOL-AC-02/03/04/05/06（文本路径）。
- 208A → CHAT-AC-11/12；TOOL-AC-01。
- 208B → TOOL-AC-07/08。
- 209 → TOOL-AC-10/11/12/23。
- 210 → CHAT-AC-15；TOOL-AC-14/15/16/17/18。
- 211④ → TOOL-AC-22（对话清账；设置页清空已另测）。
- 212B → AUX-AC-03/04/13；PRO-AC-07。
- 215 → PRO-AC-08 非空对账（空库已由 201 覆盖；该 AC 记“部分”，不另计 NOT-RUN）。
- 216 → AUX-AC-08 分页/筛选、AUX-AC-09/10；PRO-AC-10（AUX-AC-08 记“部分”，其余计 NOT-RUN）。
- 220 → 换日哨兵未执行，是 215/216 时间维的前置。

**NOT-VERIFIED**：PRO-AC-11（完整 7 天观察）保留；批 6 的 2~3 天加速代理不得写成 7 天。

### 7.4 缺陷闭环核对

| 缺陷 | 级别 | 本轮判定 | 依据 |
| --- | --- | --- | --- |
| D-B7-02 数据中心陈旧计数 | P2 | **关闭** | 写后刷新 205→206（TC-105）；四域清空即时归零与隔离（TC-101）；清空全部即时 0/0/0/0（TC-102）；取消不变（TC-103）。证据 `27/31/32/33/34/35/49/54/58` |
| D-B7-03 分享取消文案 | P3 | **关闭** | `29` 目验中性灰文案“已取消分享。备份已生成，可随时再试。”且与红色危险行区分；`30` 成功态“已调起系统分享”；③b 失败路径仍逻辑级采信（不记设备 PASS） |
| D-B8-01 流式 tool_calls 空工具名 | P2 | **关闭** | 修复 + correct/testing 两席复核 PASS（0 阻断 / 5-5 变异红 / 0 残留）；B-修1 上 lunar 正常/表外两句复验无空名失败卡；修复轮 677 测试绿，最终全量 680 绿、analyze 0、守卫双绿。**修复后复验无截图**（`38/39` 为初轮图） |
| D-B8-02 清空全部后偏好重置 | P2 | **关闭（正常路径）** | 最终 `b619d118…`：30→清空→force-stop→仍 30、deviceId 不变、0/0/0/0、密钥文件消失、对话 1665 B 保留；两席复核 + 补测定向复核。**残余 P3**（影子写失败回落默认）主理人裁定接受，测试钉住失败分支，不计 PASS 依据 |

### 7.5 证据与记录缺口（不推翻已成立断言，但不得写成“已目验”）

1. `00-tc004-seed.txt` 未落盘；TC-004 造数方法与条数仅执行记录，计数靠 `00-tc004-data-counts.png` 与后续 TC 交叉。
2. `TC-212A`/`TC-217A`/`TC-219` 无截图；`TC-217A` 的“logcat 零声学请求”不被 `b8-logcat.log`（仅 4 条 Impeller）支撑；`TC-212A` 的掩码/清除只有执行记录。
3. TC-B8-kit 行引用“§七 修复轮证据（57~59）”有误：57~59 是 TC-102 偏好证据；kit 图为 `38/39`（初轮），修复后复验无截图。
4. TC-B8-102 行把 B-修1 `e06669d1…` 写成“最终构建”；最终为 `b619d118…`（§〇 表）。
5. `README §三` 称“212A/212B 部分”但无 212B 行/证据；`README §五` “12 个 TC”括注只列 11 个（漏 212B）。本判定以 RESULTS/evidence 为准：**212B = NOT-RUN**。
6. `38-tc-kit-lunar-invalid-kinship.png` 文件名含“lunar-invalid”，画面实为 kinship 正反查；2026-02-30 表外失败卡无截图（文本采信）。
7. TC-214/218 等执行于 B-初；最终 B-修2 仅 storage clearAll（D-B8-02），通知/清对话路径不受影响 → 按局部 delta 采信，不写成最终构建重跑。

### 7.6 真机矩阵核对

- `REAL-DEVICE-MATRIX.md` 共 15 行 **NR-D1~D15**，状态全部「待验（真机）」，无预填“已验”；执行主体为用户/QA 真机人工。
- 语音 8 条 BLOCKED → `NR-D1`（主）+ `NR-D2`/`NR-D3`（权限弹窗/详情页落点）；`NR-D1` 原“关联 AC”列只写 22/28/30，已在备注补全 23/24/29/32/33/34 与 TOOL-AC-06 语音路径。
- PRO-AC-11（7 日留存）无对应 ROM 行，保持 **NOT-VERIFIED**，不塞入真机矩阵冒充已覆盖。
- 其余映射：AUX-AC-05 → `NR-D4`/`NR-D12`；AUX-AC-16/17 → `NR-D11`；AUX-AC-06/14 → `NR-D14`；PRO-AC-01/03/04/06/13/14 → `NR-D5`~`NR-D10`/`NR-D13`/`NR-D15`。真机结果不得反推未列 AC。

### 7.7 交付门建议

**建议结论：REVISE（补测后重判；不是产品失败回流）。**

理由：
1. 已执行范围**没有未闭 P1/P2**：D-B7-02/03 关闭，D-B8-01 在 B-修1 复验、D-B8-02 在最终构建 B-修2 复验；680 测试绿、analyze 0、守卫双绿；性能无 ANR/白屏 >2s/>30% 劣化迹象（AD-015，release 与 profile 仅趋势）。
2. 但 **36/92 AC（39%）为 NOT-RUN**，集中在 Wave2-B/C：记账主链、删除确认门/多候选、物品建议/删除、待办完成/撤销、体重/BMI、断网/排队/规则模式、设置行、简报非空、数据中心损坏态、清账工具、时间哨兵。
3. 其中工具主链与 **D-B8-01 parser 修复同路径**（流式 `tool_calls` 名称/id 分片）。最终构建只用 kit 两句间接覆盖，未复跑 ledger/expiry/todo/weight 工具链 → 不能用“历史证据/680 测试”替代交付门实测。
4. 若主理人选择以“覆盖缺口登记 + 下一批补测/真机移交”收口，可降级为 **条件 PASS**，前提是：书面接受 36 AC NOT-RUN、8 条语音 BLOCKED、PRO-AC-11 NOT-VERIFIED；把下列最小补测集列为下一批首项并回填 AC-MATRIX；不得对外宣称 92 AC 全验。
5. 不建议整批 NOT-VERIFIED：已执行范围内的关键修复、首屏/输入/导出/清空/主题/通知/清对话/性能均有最终或同代码证据，属“覆盖不足”而非“无法验证”。

**最小补测集（若走 REVISE/条件 PASS）**：
- 必补（与 parser 修复同路径）：TC-207（CHAT-10/20；TOOL-02~06）、TC-208A（CHAT-11/12；TOOL-01）、TC-209（TOOL-10/11/12/23）、TC-210（CHAT-15；TOOL-14~18）、TC-208B（TOOL-07/08）、TC-204（CHAT-06/26；TOOL-21）、TC-206（CHAT-07/16/17）。
- 次补（设置/简报/数据中心）：TC-212B（AUX-03/04/13；PRO-07）、TC-215（PRO-08）、TC-216（AUX-08/09/10；PRO-10）、TC-220（换日前置）。
- 可延后/真机：TC-205（CHAT-05）、语音 8 条（NR-D1~D3）、PRO-AC-11。

### 7.9 Phase 3 判定（qa-b8-phase3 · 补测轮重判 · 2026-11-25）

> 判定人：`qa-b8-phase3`（独立上下文，通用席承载）。输入：本文件 §〇/§一-R（补测轮逐 TC 事实）+ `evidence/retest-*` + `docs/testing/defects/D-B8-03/04` + `DELIVERY/REVIEW-*fixcancel|fixgate-b8.md`。**目验抽检 8 张**：`retest-207-ledger-card.png`、`retest-207-two-entries.png`（记账卡字段/查看·修改入口、两笔均落库）、`retest-208a-cancel-fixed.png`（取消→已取消+门不旁路）、`retest-209-undo.png`（撤销回滚）、`retest-210-trend-neutral.png`（趋势中性）、`retest-215-briefing-d1.png`（四块+95/2 笔）、`retest-216-ledger-paging.png`（分页筛选+seed 11-26 两条）、`retest-204-offline-banner.png`（降级横幅+语音置灰）；其余以 §一-R 文本、`retest-*.txt`、元素树采信。**不虚报：§一-R 引用的 9 张截图未落盘，对应断言按执行文本采信并标「需补证」；不因计划覆盖改判。**

#### 7.9.1 补测轮逐 TC 判定（22 行 = PASS 19 + 部分 2 + FAIL 1[已闭环]）

| TC（补测轮） | 判定 | 依据与证据 |
| --- | --- | --- |
| TC-B8-001/002/003（补） | PASS | `retest-install.txt`（install Success+pm path）、`retest-time-permissions.txt`（时间真实/深色/权限基线）；`retest-avd-online.png` 引用**未落盘**（需补证） |
| TC-B8-201（补图） | PASS（文本采信） | pm clear 后首进横幅+简报四块空库口径一次；`retest-201-fresh-nokey.png` 引用**未落盘**（裁决 A-13 未闭合） |
| TC-B8-206（补测） | PASS（文本采信） | 覆盖外/股市/key 三句如实应答、无假成功无落库；`retest-206-*.png`×3 引用**未落盘**；英文提示词替代（偏差登记） |
| TC-B8-212A（补图） | PASS（文本采信） | 假键保存→掩码→清除→降级回归；`retest-212a-*.png`×3 引用**未落盘**（裁决 A-6 未闭合） |
| TC-B8-217A（补图+logcat） | PASS（文本采信） | 置灰+按住无录音条；`retest-217A-logcat.txt` 在档（仅系统 SpeechFactory 1 行、无 app AudioRecord/ASR）——Phase 2「负向 logcat 不成立」缺口本轮闭合；2 图引用未落盘 |
| TC-B8-207（补测） | PASS（⑤偏差登记） | ①~④⑥ 逐断言成立（6 图在档）；⑤两笔均落库与 O13 冲突 → 偏差登记（TOOL-AC-06 部分） |
| TC-B8-208A（补测） | 部分 | 确认卡/未决可回达/确认执行 PASS（3 图在档）；「取消」多通道无响应 → **D-B8-03 立案**（`retest-208a-cancel-unresponsive.png`） |
| TC-B8-208A（B-修3 复测） | FAIL（已闭环） | 未出确认卡直删 → **D-B8-04 立案**（`retest-208a-gate-bypass-milk2/yogurt.png`）；D-B8-03 取消 UI 复测被阻断顺延 |
| TC-B8-208A（最终构建复测） | PASS | 首删不直删、取消→已取消+数据不变（D-B8-03 设备面 PASS）、确认执行删除 3→2（`retest-208a-cancel-fixed.png`/`retest-208a-cancel-unchanged-3.png`/`retest-208a-deleted-final.png` 目验）；P3：单请求双确认卡 |
| TC-B8-209（补测） | PASS（⑤⑥偏差登记） | 新增/重复完成/撤销/删除边界成立（4 图在档）；⑤替代确认卡、⑥种子已完成项显示 → 偏差登记 |
| TC-B8-210（补测） | PASS | 体重换算/同日两条/BMI 无身高与中性/趋势中性（5 图在档） |
| TC-B8-204（补测） | PASS | 断网横幅+失败行重试/放弃+恢复重试成功无重复落库（3 图在档）；TOOL-AC-21 顺带佐证 |
| TC-B8-205（补测） | PASS | 排队窗捕获+三句按序应答（3 图在档）——Phase 2「捕不到窗按 BLOCKED」保留条件解除 |
| TC-B8-211④（补测） | 部分 | 清账确认卡范围/不可撤销/取消不变（`retest-211-chat-clear-confirm.png`）；确认成功路径（清账+空态）未执行 |
| TC-B8-kit（最终补图） | PASS | lunar 逐值/kinship 并列/2-30 表外如实，3 图在档（`retest-kit-*-final.png`）——A-1（修复后复验无截图）闭合 |
| TC-B8-219②③④（补测） | PASS | 「展开全部字段」+复制内容与卡逐行一致（`retest-219-card-expand.png`、`retest-219-copy-content.txt`）——首轮 BLOCKED 闭合 |
| TC-B8-208B（补测） | PASS | 新增直填到期日+ack「已静音」非删除表述（`retest-208b-ack.png`） |
| TC-B8-212B（补测） | PASS | 单位切换/总开关 0 通知 0 补报不补发/准点跳转/权限行（6 件证据在档） |
| TC-B8-220（补测） | PASS | +1 天 TIME_SET 生效、`date` 全程一致（`retest-220-time.txt`） |
| TC-B8-215（补测） | PASS | D+1 四块全+逐值对账（含 95.00/2 笔=seed 60+35）+同日不重播（3 图在档） |
| TC-B8-216（补测） | PASS | 分页/只读/损坏态（DC+简报）/还原（`retest-216-ledger-paging.png`、`retest-216-corrupt-dc.png`、`retest-216-corrupt-briefing.png`、`retest-216-restored.png`、`retest-216-corrupt-d2.txt`） |
| Wave4-R（终态） | PASS | pm clear（本轮 key 随清空删除，`retest-keyfile.txt`）、时间/权限/通知 0/unroot/无残留（`retest-wave4-restore.txt`） |

**TC 位计数**：Phase 2 判 41 个 TC 位（7.1）；补测轮新增 Wave4-R → **42 位**。补测轮执行 22 行（含 TC-208A 三轮：补测/B-修3 复测/最终复测；201/212A/217A/kit 为补图行；211④/219 为分段行）。补测轮判定计数：PASS 19 + 部分 2（TC-208A 补测轮[取消通道缺陷立案]、TC-211④）+ FAIL 1（TC-208A B-修3 复测轮，D-B8-04 发现，最终构建复验关闭）。

#### 7.9.2 原 36 条 NOT-RUN 去向（全部改判，0 保留 NOT-RUN；判定详见 `AC-MATRIX.md` Phase 3 判定列）

- **204** → CHAT-AC-06/26 **PASS**（`retest-204-offline-banner/failed-retry/recovered.png`）；TOOL-AC-21 顺带观察成立（重试无重复落库），采信不回退。
- **205** → CHAT-AC-05 **PASS**（`retest-205-queue-full/ordered.png`）。
- **206** → CHAT-AC-07/16/17 **PASS**（执行文本采信；`retest-206-*.png`×3 未落盘需补证；英文提示词替代，偏差登记）。
- **207** → CHAT-AC-10/20、TOOL-AC-02/03/04/05 **PASS**（6 图在档）；TOOL-AC-06 **部分**（⑤两笔均落库 vs O13「只取第一笔」，偏差登记待裁决）。
- **208A** → CHAT-AC-11/12 **PASS**（含 D-B8-04 修复后最终构建复验）；TOOL-AC-01 **部分**（「把牛奶删了」歧义触发的候选列举未执行）。
- **208B** → TOOL-AC-07/08 **PASS**（`retest-208b-ack.png` + 最终构建删除复验）。
- **209** → TOOL-AC-10/11/12/23 **PASS**（4 图在档；⑤⑥偏差登记）。
- **210** → CHAT-AC-15、TOOL-AC-14/15/16/17/18 **PASS**（5 图在档）。
- **211④** → TOOL-AC-22 **部分**（取消路径已证；确认成功+空态未执行）。
- **212B** → AUX-AC-03/04/13、PRO-AC-07 **PASS**（6 件证据在档）。
- **215** → PRO-AC-08 部分→**PASS**（四块逐值对账成立+频控）。
- **216** → AUX-AC-09/10、PRO-AC-10 **PASS**；AUX-AC-08 部分→**PASS**（分页/筛选回归完成）。
- **220** → 时间哨兵成立，支撑 215/216 时间维（无独立 AC）。
- 另：原 3 条部分全部升 PASS——CHAT-AC-18（219②③④）、AUX-AC-08（216①）、PRO-AC-08（215）。

#### 7.9.3 Phase 3 逐域 AC 计数（92 分母不变）

| 域 | 条数 | PASS | 部分(缺项) | FAIL | NOT-RUN | 采信 | NOT-VERIFIED | BLOCKED |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| CHAT | 34 | 23 | 0 | 0 | 0 | 3 | 0 | 8 |
| TOOL | 25 | 18 | 3 | 0 | 0 | 4 | 0 | 0 |
| AUX | 18 | 18 | 0 | 0 | 0 | 0 | 0 | 0 |
| PRO | 15 | 8 | 0 | 0 | 0 | 6 | 1 | 0 |
| **合计** | **92** | **67** | **3** | **0** | **0** | **13** | **1** | **8** |

- 校验：CHAT 23+3+8=34；TOOL 18+3+4=25；AUX 18=18；PRO 8+6+1=15；合计 67+3+0+0+13+1+8=**92**。
- 部分 3 条：TOOL-AC-01/06/22（缺项与裁决项，见 7.9.5）；原 PASS 31/采信 13 不回退（补测轮未发现矛盾；TOOL-AC-21 另获设备佐证）。

#### 7.9.4 缺陷闭环（补测轮新增两条，均已关闭）

| 缺陷 | 级别 | 本轮判定 | 依据 |
| --- | --- | --- | --- |
| D-B8-03 确认卡「取消」按钮无效 | P2 | **关闭** | B-修3 修复 + 两席复核 PASS（通用席承载，席位偏差登记）；最终构建设备复验：取消→已取消+数据不变（`retest-208a-cancel-fixed.png`/`retest-208a-cancel-unchanged-3.png`） |
| D-B8-04 确认门可被模型旁路 | P2 | **关闭** | B-修4 修复（schema 删 confirmed、门改 ctx.confirmationId）+ 两席复核 PASS；最终构建设备复验：首删不直删/确认话术不直删/幂等正常；全量门禁 693 绿/analyze 0/守卫双绿/aapt2=1（`gate-fixgate-*`）。保留 P3：单请求偶发双确认卡 |

#### 7.9.5 偏差登记（4 项；不改判 FAIL，除非 AC 字面被违反）

1. **209⑤ 替代操作确认卡**：替代操作「清除全部已完成」出现确认卡（已取消、数据不变）。与计划断言「不出现确认卡」不符；AC 字面「说明暂无单条删除能力，给完成/清除已完成替代」成立 → 登记不改判。
2. **207⑤ 两笔均落库**：与 TOOL-AC-06 期望「只取第一笔并说明发现两笔」（O13）相反；补测输入 "lunch 20 + taxi 15"（英文显式并列）与 AC 前置「午饭 20 打车 15」（中文连读）形式不等价（CJK 通道限制）→ 按偏差登记降级为**口径冲突待裁决**（G-16，O13 vs AD-007），AC 记部分；**若裁决认定输入等价则 AC 字面被违反，应升级 FAIL 并立缺陷/修订口径**。语音路径仍 BLOCKED（NR-D1）。
3. **215 今日记账口径**：核对**无偏差**——简报 95.00/2 笔与 seed 两条 2026-11-26 账目（¥60 日用+¥35 居家，`retest-216-ledger-paging.png` 逐条可见）精确对账；「今日」=设备本地日 D（时间哨兵拨至 11-26），符合 F9.3 同源口径；种子预置 D+1 账目属造数设计注记。
4. **210 种子已完成项显示**：seed 待办旧字段写法（completedAt 未被识别）→ 已完成项显示为未完成；属测试种子写法问题（§一-R 偏差 2 同族），非产品缺陷；不影响 TOOL-AC-10/11/12 判定。
- 沿用登记：CJK 输入通道 → 英文提示词替代（§一-R 偏差 3，语义等价性随真机中文走查复核）；宿主/设备 12h 时钟跳变（§一-R 偏差 1）；fixcancel 两席复核由通用席承载（§一-R 偏差 4）。

#### 7.9.6 证据与记录缺口（Phase 3 新增/残留）

1. **§一-R 引用 9 张截图未落盘**：`retest-201-fresh-nokey.png`、`retest-avd-online.png`、`retest-206-{uncovered-sent,stock,key-question}.png`、`retest-212a-key-{typed,saved,cleared}.png`、`retest-217a-voice-{grey,pressed}.png`——对应 TC-201 补图/206/212A/217A 按**执行文本采信**，不写成 L1 目验；裁决 **A-6（212A 补图）/A-13（201 空库简报图）未闭合**，需补证或主理人书面接受文本采信。
2. `retest-seed.txt` 落盘为设备文件清单（非 JSON 内容）：seed 205 账目的逐笔日期/金额不可复算，215 记账块对账依赖 `retest-216-ledger-paging.png` 中可见的 seed 两条（60+35）——其余块对账成立。
3. 残留同 Phase 2 §7.5：`00-tc004-seed.txt` 未落盘（补测轮种子方法同源，`retest-seed.txt` 在档）等。

#### 7.9.7 交付门建议（Phase 3）

**建议结论：条件 PASS。**

理由：
1. **REVISE 的两条原始理由（7.7）已被补测轮消除**：36 条 NOT-RUN 全部执行并改判（无保留 NOT-RUN）；工具主链（记账/删除确认门/物品/待办/体重/清账/单位换算）与 D-B8-01 parser 修复同路径，已在补测轮最终构建 `0a48a8d6` 上实测。
2. **无未闭 P1/P2**：D-B8-03/04 修复 + 两席复核 PASS + 最终构建设备复验；全量门禁 693 测试绿 / analyze 0 / 守卫双绿 / aapt2 `ic_notification=1`；性能无 ANR/白屏>2s（AD-015）；Wave4-R 终态还原完整（含本轮注入 key 随 pm clear 删除）。
3. **不给纯 PASS 的原因**：3 条 AC 部分（TOOL-AC-01 候选列举、TOOL-AC-22 确认成功路径、TOOL-AC-06 口径冲突待裁决）；9 张补测截图未落盘（A-6/A-13 未闭合）；8 条语音 BLOCKED 与 PRO-AC-11 NOT-VERIFIED 为移交项。

**转 PASS 条件（全部满足方可升格）**：
1. 裁决席/需求方对 TOOL-AC-06 作出口径裁定（修产品或修订 O13），并按裁定回填 AC-MATRIX 判定；
2. 补测 TOOL-AC-01（「把牛奶删了」歧义触发候选列举）与 TOOL-AC-22（对话清账确认成功+空态）；
3. 补落盘 9 张缺失截图，或主理人书面接受对应断言的执行文本采信；
4. 语音 8 条、PRO-AC-11、真机矩阵 `NR-D1`~`NR-D15` 明确移交并记录，不得对外宣称 92 AC 全验。

### 7.10 用户裁定落账（2026-11-26，条件清单处置）

| 裁决条件 | 用户作答 | 处置 |
| --- | --- | --- |
| 1. D-B8-02 写失败分支 | **指定下批做保险副本+失败重试**（不接受为纯风险接受） | 缺陷文件状态改「下批修复」；下一批首项之一=保险副本/失败重试+用例+定向复核；措辞不写「书面接受」 |
| 2. G-16 口径 | **选 (a)：修订 AC 认其为正确** | **AD-017** 已落 decisions；`agent-tools.md:60/133` 修订；AC-MATRIX TOOL-AC-06 → PASS；统计更新为 **92=68 PASS+2 部分+…**；TOOLS 部分=TOOL-AC-01/22（下批首项） |
| 3. TOOL-AC-01/22 下批补测 | 接受 | 下批首项（连同条件 1 修复） |
| 4. 移交项如实 | 接受 | 维持 BLOCKED/NV 登记；不称“92 AC 全验” |
| 5. 10 张补拍=重建证据 | 接受 | 维持 `retest-supplement-note.txt` 披露 |
| 6. P3 继承清单 | 接受 | rejudge §7.2-6 清单继承下批 |
| 7. 措辞改「用户书面接受（日期）」 | 接受 | 仅适用于书面接受项（4/5/6）；条件 1 按裁定改「下批修复」 |

Android 周期完成判定：**用户将安装 APK 实机验证后确定**；在此之前 `android_user_confirmation` 留空；
下一平台：**暂不推进**（用户 2026-11-26）。
