# 批 10 门禁与本批处置台账（RESULTS · 2026-11-28）

> 范围：批 10 = 全项目梳理修复轮（72 条已核实发现 + 工程基线两红项 + 五条未覆盖验证）。本文件记**已实测事实**与**每条发现的处置状态**；AC 口径承接见同目录 `AC-MATRIX.md`，真机移交见 `REAL-DEVICE-MATRIX.md`。
> **纪律**：数字只写实测值或「待主理人回填」；不编造未执行的测试数、不把组件层当设备层。本文档由分析师在**代码修复片交付后、第五波验收前**落盘，故工程门禁数字多为占位。

## 一、代码修复范围（八个工作包）

| 包 | 主题 | 可写面（摘要） | 交付面 |
| --- | --- | --- | --- |
| S10-1 | 记账·工具层权威对齐 | `tool_executor.dart`、`ledger_tools.dart`、`weight_tools.dart`、`l1_kit_service.dart`、`chat_rule_engine.dart`、`core_logic/weight/`、`outbound_guard.dart`、`notes_tools.dart`（仅 outboundPolicy） | B02-1/3/4、C01-2、C02-4、C05-2/3、B06-1/2、C04-2、C01-1、B07-2（共享校验函数） |
| S10-2 | 待办·提醒管线 | `todo_commands.dart`、`todo_tools.dart`、`reminder_planner.dart`、`reminder_commander.dart`、`recovery_reconciler.dart`、`todo_alarm_bridge.dart`、`dc_writes.dart`、`data_center_controller.dart`（todo 段） | B03-1（命令侧）、B04-1/2/5、C07-1/2、**B03-2（AD-031）**、**C02-1 + B08-3（AD-032，含 `todo.uncomplete`）**、C12-2（注释） |
| S10-3 | 存储纪律 | `chat_history.dart`、`file_raw_store.dart`、`storage_service.dart`（clearAll/todo 队列）、`backup.dart`、`alerts.dart` | C01-3、C05-1、C06-3（含两份备份规则 xml）、C06-1、C06-2 |
| S10-4 | 表单·物品域 | `module_form_page.dart`、`module_detail_page.dart`、`module_list_page.dart`、`expiry_tools.dart`、`core_logic/expiry/` | B01-1/2/3、S03-4/C08-2、C08-3、B02-2/C08-1、B03-1（表单侧）、S03-1（状态操作 + 已处理 chip） |
| S10-5 | 对话页·样式 | `chat_controller.dart`、`chat_page.dart`、`chat/widgets/`、`cards.dart`（候选卡 payload 结构） | B05-1/C03-1、B05-2/S05-5、B05-3/C03-4、B05-6、C03-2、S05-1、S01-2、S01-5、S02-1、S02-3、S02-4、B08-3（UI 侧 5 秒置灰） |
| S10-6 | 设置批与工程门面（第二波） | `settings_*.dart`、`README.md`、`cc_helper_app/README.md`、`package.json`、`pubspec.yaml`、`tool/scan_bare_colors.dart` | **AD-030 两行 + 发布门接入**、B07-2（接线）、B07-3、B07-4/S05-8、S04-6、C09-1、C09-4、C12-7、C12-4、C12-2（守卫登记 + 正则）、S01-1 |
| S10-7 | kit 测试 / 别名 / widget 原生（第三波） | `test/agent/kit_*.dart`、`core_logic/kit/kinship_data.dart`、`core_logic/kit/dev_tools.dart`、`MainActivity.kt`、`CcWidgetProvider.kt` | C11-1/B06-3、C04-1、C04-4、**C10-2、C10-3、S04-4** |
| S10-8 | 提醒预览（第二波，等第一波合入） | `notify/reminder_preview.dart`（新）、`module_form_page.dart`、`module_detail_page.dart` | S03-2 |
| S10-9 / S10-10 | 收尾旁路（主理人追加） | 见 `WORKING-CONTEXT.md` 批 10 进度条 | AD-031 第三旁路（通知上直接完成生成下一期继承 reminder）；`expiry_guard` 5 位年份截断 |

> 排除项（明确不在本批）：C03-6 `chat_controller` 职责拆分、C03-5 流式增量整页重建、C02-6 `notes.update` null 标题（未复现）、C12-1（已定论，提交策略由主理人裁定）。

## 二、工程门禁实测

> **来源说明**：静态检查 / 两守卫 转引自主理人在波间串行执行的记录（[WORKING-CONTEXT.md](../../../android/WORKING-CONTEXT.md) 批 10 进度条，2026-11-28 07:45 条）；其余门（全量测试 / format / release / aapt2 / 走查 / npm / LLM 探针）为**批 10 收尾后主理人实测值**，由 QA 席位（2026-11-28，静态审查）按主理人口述回填。**分析师与 QA 席位均未执行任何 flutter/dart/gradle/npm/adb 命令**。

| 门 | 命令 | 结果 | 时点 / 证据 |
| --- | --- | --- | --- |
| 静态检查 | `flutter analyze --no-pub cc_helper_app` | **No issues found!（0）** | 主理人波间执行；记录于 WORKING-CONTEXT 批 10 进度条 |
| 全量测试 | `flutter test`（工程目录内） | **1409 全过 / 0 失败** | 主理人实测（三审修复后终态）；**中间态 1398 过 / 0 败、1384 过 / 11 败均已作废**。相对批 9 的 1092 净增 317 条 |
| 裸色守卫 | `dart run tool/scan_bare_colors.dart` | **0 违规（绿）** | 同进度条；正则按 C12-2 修复（3/4 位须含至少一个 a–f），`#738` / `#123` / `#0000` 不再误报；14 形态单测在档 |
| 令牌守卫 | `dart run tool/check_tokens.dart` | **71×2 一致、差异 0（绿）** | 同进度条 |
| `dart format` | `dart format --output=none --set-exit-if-changed cc_helper_app/lib cc_helper_app/test cc_helper_app/integration_test` | **0 / 300 差异（绿）** | 主理人全收工后统一执行（基线 240/270 不合标准，见 §三 基线两红项） |
| 小程序侧回归 | `npm test`（miniprogram） | **1051 全过 / 0 失败** | 主理人实测；本批未改 `miniprogram/`，与梳理报告 §二 基线同值 |
| release 构建 | `flutter build apk --release` | **通过**：`0.2.0+9` / SHA-256 `d5f879b29238b777c9bf10cb11915ecacef543cc7d7f010fd1b909f849966283` / **61,050,412 B** | 第五波验收门；与 `WALKTHROUGH.md` 首行同一构建 |
| aapt2 图标门禁 | `aapt2 dump resources` + badging | **通过**：`ic_notification` 与 `ic_launcher` 均在 | 同上；版本按新版本 `0.2.0+9` 登记 |
| 模拟器走查 | `~/.local/bin/fused-android-start` + integration_test | **12 项 PASS**（明细见 `WALKTHROUGH.md` §一；未覆盖 6 项见 §二，integration_test 3 败如实登记 §四） | `WALKTHROUGH.md`（release 包直装 AVD，mobile-mcp 真实 GUI） |
| 真实 LLM 探针 | — | **4 项 PASS**（非流式 / 流式 SSE / tool_calls 分片 / 收入方向契约；见 `LLM-PROBE.md` §一） | `LLM-PROBE.md`；**App 内完整链路仍未验**（§三） |
| miniprogram 自检 | `npm run check`（selfcheck → mutation-check → dod_coverage → minicheck 四道闸） | **exit 0，四闸全绿**（`✅ 小程序守卫全部通过`） | 主理人实测完整链路（mutation-check 约 35 分钟，串行） |

## 二·补、三审与审查修复（2026-11-28）

三席独立审查全部回收，报告在同目录：`QA-REVIEW.md`、`REVIEW-CORRECT.md`、`REVIEW-SECURITY.md`。

- **QA**：72 条中 **56 有测试钉住 / 5 部分 / 7 无 / 4 文档面**；用「删掉代码测试还全过吗」找出 B04-2 免打扰分支 30 行零断言。
- **正确性**：9 项 5 正确 / 4 有问题，**三条 P2 均为本批修复引入的新缺陷**。
- **安全**：三 P2/P3，其中笔记标题经写类回填出站是修 C01-1 时引入的副作用。

| 问题 | 级别 | 处置 |
| --- | --- | --- |
| 候选重放假成功（`kCandidateTargetArgKeys` 剥掉 title/name/date） | P2 | 收窄为只剥 `id`；controller 同改；habit 侧单独剥 `date`（跨午夜会被 `guardTodayOnly` 拒） |
| `todo.undo` 绕过 AD-032（删下一期+无窗口） | P2 | 改走 `TodoCommands.uncomplete`（窗口校验+只回退本条），保 id 兼容 |
| businessKey 备注严格比较致跨路径重复落库 | P2 | 备注改弱比较（一侧为空不比较） |
| 笔记标题经写类回填出站 | P2 | OutboundGuard 出网侧剥除（卡片直读 `CardPayload`，本地显示不受影响）+ 5 条哨兵测试 |
| 隐私文案称「不做云同步」但 `allowBackup=true` | P2 | 改为如实说明系统备份可能含业务数据 + 关闭路径 |
| 备份 `.tmp` 排除漏 `*_ai_key.json.tmp` | P3 | 两份 xml 共 3 处补齐 |
| B04-2 免打扰 30 行零断言 | — | 补三态用例（窗内不投/窗外投/顺延仍窗内再排） |
| S05-1 / C09-4 / S01-2 零断言 | — | 各补一条 |

**教训**：`1398 测试全绿` 未拦住这三条 P2——测试断言了「重放没删错」，没断言「重放真的改了」；断言了「白名单收窄」，没断言「收窄后没漏内容」。独立审查不可替代。

## 三、基线两红项（梳理报告 §二）

| 红项 | 基线事实 | 批 10 处置 | 复测 |
| --- | --- | --- | --- |
| 裸色守卫（scan_bare_colors 红态 1 处） | `lib/notify/todo_alarm_bridge.dart:322` 注释含 `#738`（issue 号）被 3 位十六进制正则误报 | **已修**：`tool/scan_bare_colors.dart` 3/4 位须含至少一个 `a`–`f` 字母（6/8 位不变）；补 14 形态单测 `test/tool/scan_bare_colors_test.dart`；两守卫登记回 `cc_helper_app/README.md:31-32` 与根 `README.md:14`、RESULTS 门表 | **0 违规（绿）**（本节与 §二 同源）；单测在档 |
| `dart format` 240/270 不合标准 | 基线 `240 / 270` 文件不一致（退出码 1） | **已修**：修复片全收工后由主理人一次性执行全量格式化 | **0 / 300 差异（绿）**——批 10 已全量格式化至 0 差异 |

> **不在本批修复**：批 9 交付门的 aapt2 口径差异（资源表条目在档，zip 路径计数在 release 缩短文件名后为 0）——维持批 9 口径说明，本批 release 重跑时按新版本复记。

## 四、五条未覆盖验证（梳理报告 §七）

| 项 | 状态 |
| --- | --- |
| release 构建 + aapt2 图标门禁 | **已执行（绿）**：`0.2.0+9` / SHA `d5f879b2…66283` / 61,050,412 B；`ic_notification` 与 `ic_launcher` 均在（§二） |
| 模拟器走查 + `integration_test/` 三件 | **部分执行**：走查 12 项 PASS（`WALKTHROUGH.md` §一）；`integration_test` 三件 2 过 / 3 败（§四，根因未定位，**不声称通过**） |
| 真实 LLM 探针（CHAT/TOOL/NOTE 真实轮次） | **部分执行**：4 项 PASS（`LLM-PROBE.md` §一，主理人直连 curl）；**App 内完整链路仍未验**（§三） |
| `miniprogram/` 前端逐页评审 + `npm run check` 系列 | **未执行**（本批未改小程序；`npm test` 1051 全过 + selfcheck/minicheck/dod_coverage 三绿 仅为回归口径，**不等于逐页评审**） |
| `dart format` 全量一致性 | **已执行（绿）**：0 / 300 差异（§二、§三） |

## 五、72 条发现逐条处置状态

> 状态口径：**已修** = 代码改动落地 + 组件回归测试钉住；**部分** = 主项已修、子项登记（写明哪部分）；**登记** = 本批未改，只入台账 / 后续批次。严重度沿用梳理报告（高 / 中 / 低）。

### 5.1 业务（B0x，共 26 条）

| 编号 | 严重度 | 状态 | 处置一句话 |
| --- | --- | --- | --- |
| B01-1 | 高 | 已修 | `PersistedExpiryRepository.update` 在有效到期日变化时同事务撤 `alerted`/`ackAt`/`handledAt` |
| B01-2 | 高 | 已修 | 表单 openUnit 与 `expiry.add` schema 收敛 m/d；存量 `'y'` 按 m 解释并在详情标注 |
| B01-3 | 高 | 已修 | 未来日期追问不落库、半组追问、年份 >9999 → invalid |
| B02-1 | 高 | 已修 | businessKey 纳入解析后分类 + 方向 + 备注；同句同额两笔均落库 |
| B02-2 | 高 | 已修 | 体重编辑标签 / 回填 / 保存统一取该记录录入单位 |
| B02-3 | 高 | 已修 | add/update 共用 `ledgerParseAmount` 整数解析，1.15 / 19.99 / 0.123 用例在档 |
| B02-4 | 中 | 已修 | 走 `weightToGrams` + `weightNormalizeInput`（斤/磅取到克） |
| B03-1 | 高 | 已修 | 命令层 edit 对合并意图与合并结果双校验；表单 todo 分支标题必填 |
| B03-2 | 中 | 已修（**AD-031**） | spawn 原样继承父代 reminder；命令层 / 仓储层 / 通知完成旁路三处补齐 |
| B04-1 | 高 | 已修 | 新建未显式指定提醒 → 落 AD-018 默认配置；迁移存量 null 文案改「不提醒」 |
| B04-2 | 高 | 已修 | 补投 republish 前过 `isWithinDndAt`，落窗保持 consumed+publishFailed 并排窗尾 alarm |
| B04-3 | 中 | 已修（**AD-030**） | 总开关 + 默认时机行实装，发布门 / 补投 / alarm 三面一致 |
| B04-5 | 高 | 已修 | 窗内 scheduled/deferred 活账不降级不撤桥 |
| B05-1 | 高 | 已修 | 候选卡按 `originToolId + originArgs` 重放；旧形态不代删 |
| B05-2 | 中 | 已修 | 降级横幅「重试」= 重发最近失败条目；无失败则隐藏 |
| B05-3 | 中 | 已修 | 空流引导按可用性 + 读取态分态 |
| B05-6 | 中 | 已修 | 清空历史成功后同步清确认单登记 |
| B06-1 | 高 | 已修 | `to_date` 按位数规则解析并披露单位 |
| B06-2 | 高 | 已修 | random_pick 走 `kitPrepareCandidates`（去重 + 上限披露），重抽语义如实 |
| B06-3 | 中 | 已修 | kit 工具级测试换挂 `L1KitService`；过渡实现头注禁用 |
| B07-2 | 中 | 已修 | 身高（50–250 整数 cm）/ 目标体重（10.0–500.0 kg）共享校验，设置页复用 |
| B07-3 | 中 | 已修 | 隐私与关于组补语音 / 笔记 / widget 三行出网口径；本机数据点名六类 |
| B07-4 | 中 | 已修 | 清空全部确认框补「设置与偏好」保留行（AD-014） |
| B08-1 | 中 | **登记 → 已承接** | 真机矩阵 §十二 新增 NR-W1~W5 与「本轮不验」清单；RESULTS §5.5-1 的「NR-11 顺带覆盖」表述作废（见 `REAL-DEVICE-MATRIX.md` §十二 注） |
| B08-3 | 中 | 已修（**AD-032**） | 5 秒硬窗口（命令层强制）+ UI 置灰 + 出口文案；旧「卡片存活期」口径作废 |
| B08-4 | 中 | 已修（文档折入） | proactive / aux-ui / overview / agent-chat / agent-tools / open-questions 六份按 AD-018/019/024/030~032 改判并升版 `2026-11-28-b10` |

### 5.2 代码（C0x，共 30 条）

| 编号 | 严重度 | 状态 | 处置一句话 |
| --- | --- | --- | --- |
| C01-1 | 高 | 已修 | Guard 断言①收窄到 countOnly 工具集，notes 写类全量回填放行 |
| C01-2 | 高 | 已修 | 同 B02-1（同额两笔不再被幂等去重吞） |
| C01-3 | 高 | 已修 | 坏档跳过落盘 + 记 lastError，不覆盖原文件 |
| C02-1 | 高 | 已修 | 新增 `TodoCommands.uncomplete`（只回退本条），DC 与聊天改走它；`undoComplete` 已删 |
| C02-4 | 高 | 已修 | 同 B02-3（update 侧补同一金额解析） |
| C03-1 | 高 | 已修 | 同 B05-1 |
| C03-2 | 中 | 已修 | `undoToolIdFor` 按模块映射，habits → `habit.uncheck` |
| C03-4 | 中 | 已修 | 同 B05-3 |
| C04-1 | 中 | 已修 | `kinTermAliases` 25 键逐条移植 + 与小程序全等守卫 |
| C04-2 | 中 | 已修 | 进制域对齐 `devRadixBases`；`_intArg` 失败不折默认 |
| C04-4 | 低 | 已修 | `\u` 严格 4 位纯十六进制；UTF-8 最短编码校验（overlong 拒） |
| C05-1 | 高 | 已修 | 预览趟改深拷贝 + 真库镜像断言 |
| C05-2 | 中 | 已修 | MA7 / 较上次改读全部记录 |
| C05-3 | 中 | 已修 | outOfScope 让位条件（记账动作词 + 金额） |
| C06-1 | 高 | 已修 | clearCompleted / complete / undo 写回移入 mutate 队列内 |
| C06-2 | 中 | 已修 | `_finishCleared` 保留 `weightSettings`；J12 断言钉住 |
| C06-3 | 中 | 已修 | 两份备份规则排除密钥 / journal 的 `.tmp`；写失败清理 + remove 清残留 |
| C07-1 | 高 | 已修 | 恢复来源强制 `forceRearmBridge`（同 id 幂等覆盖） |
| C07-2 | 高 | 已修 | 同 B04-5 |
| C08-1 | 高 | 已修 | 同 B02-2 |
| C08-2 | 高 | 已修 | `_dateModeOf` 优先 directExpiryDate；清除隐藏组前提示 |
| C08-3 | 中 | 已修 | 载入失败渲染失败态（无字段 / 无保存条 / 重试） |
| C09-1 | 中 | 已修 | `_load` 返回带 loadError 的 data，失败页可达 |
| C09-4 | 低 | 已修 | `refreshSilently()` 不置 loading；清空全部走 `_load` 结果赋值 |
| C10-2 | 中 | 已修 | 冷启动只 `stashWidgetTargetFromIntent`，Dart install 时 `consumeLaunchTarget` |
| C10-3 | 中 | 已修 | `onDisabled` 查六 provider 全空才 invalidate，否则 `updateAllWidgets` |
| C11-1 | 中 | 已修 | 同 B06-3 |
| C12-2 | 中 | 已修 | 裸色正则修（3/4 位须含 a–f）+ 两守卫回门表与 README |
| C12-4 | 低 | 已修 | 根 README「当前主线」段、package.json description、工程 README 现状表 |
| C12-7 | 低 | 已修 | `pubspec.yaml` → `0.2.0+9`，`kAppVersion` 同步；badging 待 release 回填 |

### 5.3 样式（S0x，共 16 条）

| 编号 | 严重度 | 状态 | 处置一句话 |
| --- | --- | --- | --- |
| S01-1 | 中 | 已修 | 强确认 17/700 标题、13 正文、不可逆行 `--danger`（含关键字自动识别） |
| S01-2 | 低 | 已修 | 品牌字 serif 栈 + AppBar `bottom: PreferredSize(1, --line)` |
| S01-5 | 低 | 已修 | result_card 圆角全走 `tokens.radius`（6dp → r-xs） |
| S02-1 | 中 | 已修 | 浮钮改固定停靠带（AD-028 结构），不再覆盖消息流 |
| S02-3 | 中 | 已修 | 简报卡 2×2 四块默认全显（专用路径，通用卡不动） |
| S02-4 | 中 | 已修 | 深色未读角标 danger-bg + danger 字 + line-danger 描边 |
| S03-1 | 中 | **部分** | 状态操作（先别提醒 / 恢复 / 标记已处理 / 恢复管理）+ 列表「已处理」chip 已实装；**分类管理入口未实装**（登记未覆盖，并入 aux-ui §6 B1） |
| S03-2 | 中 | 已修 | 新增 `notify/reminder_preview.dart`，表单实时三行预览 + 详情同源预览 |
| S03-4 | 高 | 已修 | 生产日期组与其他组对称处理；模式判定优先 directExpiryDate |
| S04-1 | 中 | 已修（**AD-030**） | 通知组补「待办到期提醒」，原「到期提醒」改标「物品到期提醒」 |
| S04-4 | 低 | 已修 | widget 页脚 `getDateFormat + getTimeFormat` 按 locale 拼接 |
| S04-6 | 中 | 已修 | 导出说明行 + 通道 sheet 均写「不含密钥与对话历史」 |
| S05-1 | 中 | 已修 | `_moduleOf` 补 notes / habits，深链直达该条详情 |
| S05-4 | 中 | 已修（**AD-030**） | 通知组补「待办默认提醒时机」行（闭集 10m/1h/1d/7d） |
| S05-5 | 中 | 已修 | 同 B05-2 |
| S05-8 | 低 | 已修 | 同 B07-4 |

### 5.4 处置计数（按状态）

| 状态 | 条数 | 说明 |
| --- | --- | --- |
| 已修 | **71** | 含 B08-1（转「已承接」，见下注）、B08-4（文档折入） |
| 部分 | **1** | S03-1（分类管理未实装） |
| 登记 / 未动 | 0（另有 3 条筛选剔除项，见 §一 排除项） | C12-1 已有定论、C02-6 未复现、C03-5/C03-6 剔除 |

> **B08-1 注**：本条本质是「台账缺承接行」，处置不是改代码而是补真机矩阵 §十二（+ 作废 RESULTS §5.5-1 的不实表述）。计入「已修」指台账面已闭合；**六类清空的真机证据仍未取得**，须用户执行 **NR-W8**。

## 六、本批新发现的真实缺陷（实例自查，非测试问题）

> 来源：`WORKING-CONTEXT.md` 批 10 进度条「本轮真缺陷」条 + 各包回传。登记在此便于回归与后续批次。

| # | 缺陷 | 影响 | 处置 |
| --- | --- | --- | --- |
| 1 | `doneAt` 落库为 ISO 字符串，5 秒窗判定只认 num | 所有 uncomplete 恒超窗（功能不可用） | 已修（统一走时间戳解析器） |
| 2 | 规则引擎收入句发 `'in'`，`ledger.add` schema enum 是 `income` | 收入类规则句 schema 校验即拒 | 已修 |
| 3 | AD-031 第三旁路漏修：通知上直接完成生成下一期不继承 reminder | 通知路径绕开继承 | 已修（S10-9 发现 / S10-10 修） |
| 4 | `expiry_guard` 用 `substring(0,4)` 取年份，5 位年份截断漏判 | 年份 >9999 判据失效 | 已修（S10-4 自修） |
| 5 | 承载偏差：`fused-android-client` 席直派报 `model-not-found`（`magpie/minimax-cn/MiniMax-M3.1-Flash`） | 无业务影响 | 按适配通道改通用代理承载同版席位简报（5 实例），未重试旧路由、未改持久配置 |

## 七、遗留与移交

1. **门禁终值**：全量测试 **1398 全过**、`dart format` **0/300**、release **0.2.0+9 / SHA d5f879b2…66283 / 61,050,412 B**、aapt2 **ic_notification 与 ic_launcher 均在**、模拟器走查 **12 项 PASS**（integration_test 3 败另记）、`npm test` **1051 全过** + miniprogram 自检 **三绿**、真实 LLM 探针 **4 项 PASS**——均已回填至 §二/§四。**仍未验**：App 内完整真实 LLM 链路、ASR、多轮 tool_calls、集成测试 3 败根因、真机 6 类清空（NR-W1~W8）、miniprogram 逐页评审。
2. **真机**：`REAL-DEVICE-MATRIX.md` §十二 新增承接行（NR-W1~W8）+ 基线两红项记录 + 「本轮不验」清单。**2026-11-28 真机验收已完成：16/16 PASS**（真我 Neo7，主理人 adb/MCP 操作 + 用户人手复核两条），逐项判定/证据/新发现见 `DEVICE-RUN-2026-11-28.md`；integration_test 3 败已定位为空气泡同源回归并修复（`DEVICE-SUPPLEMENT.md`），App 内真实 LLM 链路已在真机实证（NR-5 十二条话术）。仍未验：ASR 链路、真机 6 类清空（NR-W7/W8，破坏性待授权）。
3. **未实装**：物品分类管理入口（F-04）——登记未覆盖，并入 aux-ui §6 B1。
4. **提交策略**：批 9 工作区已整体落盘基线 `72048c6`（未推送）；批 10 改动仍在工作区未提交，由主理人裁定。
