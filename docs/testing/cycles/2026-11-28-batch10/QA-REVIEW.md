# 批 10 测试有效性独立审查（QA · 2026-11-28）

- 审查席位：`fused-android-qa`（通用承载；任务名 `qa-b10-verify`）
- 审查方式：**纯静态审查**——只读源码与 `cc_helper_app/test/`，按发现编号 grep 关联断言 + 逐条读断言语义。**未执行任何 flutter / dart / gradle / npm / adb / 模拟器命令**（门禁由主理人串行实测，QA 不复跑）。
- 输入：`FINDINGS-DIGEST.md`（72 条任务书 S10-1~S10-10）、`INPUT-review-report.md` 第五节、`RESULTS.md`、`WALKTHROUGH.md`、`LLM-PROBE.md`、`AC-MATRIX.md`、`REAL-DEVICE-MATRIX.md`
- 代码基线：`9d87f6f9`（批 10 三提交；测试面 diff `72048c6..HEAD` = **146 文件、+16713/−3914**）

## 〇、结论摘要

| 指标 | 数值 |
| --- | --- |
| 审查发现总数 | **72**（业务 26 / 代码 30 / 样式 16） |
| **有测试钉住（钉住行为）** | **56** |
| **部分钉住**（有测试但覆盖面窄于发现所述，或只钉了一半通道） | **5**（B06-2、B08-3、C06-3、C12-2、S01-5） |
| **无测试钉住** | **7**（B04-2、C09-4、C10-2、C10-3、S01-2、S04-4、S05-1） |
| 台账面/文档面（非代码，测试不适用） | **4**（B08-1、B08-4、C12-4、C12-7） |
| 本批新增测试文件 | **27**（`git diff --diff-filter=A 72048c6 HEAD -- cc_helper_app/test/`） |
| 新增/改写断言规模 | **27 个新增测试文件合计 840 处 `expect(`**（`grep -c` 汇总）；另 **119 个既有测试文件被改写**，其内新增 group/用例未逐条计数 |

- **最值得追的三类缺口**（详见 §二）：**B04-2 的补投免打扰分支零测试**（高危且零网）、**S05-1 / S01-2 / C09-4 三处改动零断言**（功能+视觉+接线）、**C10-2/C10-3/S04-4 的 Kotlin 侧全年无自动化**（C10-2/C10-3 连设备证据也没有）。
- 「假绿」（断言看似通过但实际不验证行为）在**本批新增测试中未发现成规模存在**；抽查 10 条里 **3 条**有可疑点（2 中 1 低），分属**replica 被测**、**渲染层跳时序层**、**存在性断言偏弱**；其中 1 条（#10）定性为覆盖缺口而非假绿。

---

## 一、72 条发现 → 钉住用例逐条映射

> 列定义：**钉住**= 有断言该发现所述**行为差异**的用例（能证伪修复前的实现）；**部分**= 有测试但只覆盖发现所述的一部分通道/一半输入空间；**无**= 测试面找不到对应断言。
> 路径相对 `cc_helper_app/`。

### 1.1 S10-1 记账·工具层权威对齐

| 发现 | 钉住 | 用例（路径:行） | 判据 |
| --- | --- | --- | --- |
| B02-1 / C01-2 | 有 | `test/agent/ledger_tools_amount_test.dart:166`（同额不同分类/方向/备注均落两笔）、`:218`（`isSameBusiness` 逐项参与判定）；`test/agent/tool_executor_test.dart:245`（同句同额分类不同 → 2 条） | 断言 **`repo.list()` 长度 2**，能证伪旧「只落第一笔」 |
| B02-3 / C02-4 | 有 | `test/agent/ledger_tools_amount_test.dart:64,129` | 1.15→115 分、19.99→1999、0.123 拒绝且**原值不动**；断言 `amountCents` 具体值 |
| B02-4 | 有 | `test/agent/weight_tools_test.dart:68` | 148 lb→**67132 g**（旧实现 67100），断言 `data['grams']` 精确值 + 披露文案 |
| C05-2 | 有 | `test/agent/weight_tools_test.dart:132` | 窗口 30 天只剩 1 条时「较上次 +0.7 / MA7 69.1」——**这些值只在读全部记录时成立** |
| B06-1 | 有 | `test/agent/l1_kit_service_tools_test.dart:67` | 13 位→毫秒、10 位→秒，各自断言日期值 + 披露「按毫秒/按秒解析」 |
| C04-2 | 有 | `test/agent/l1_kit_service_tools_test.dart:111` | fromBase=3 报支持集文案；**缺参不折默认**（否则会「成功」） |
| B06-2 | **部分** | `test/agent/l1_kit_service_tools_test.dart:167`（去重/超 20 裁剪/**仅注文案披露**重抽语义） | 覆盖了「去重 + 上限 + 披露」；但**「换一个」动作本身未实装**——`lib/agent/tools/kit_tools.dart:310-380` 结果卡无动作钮，`l1_kit_service.dart:263-265` 只把「不保证换得掉」写进 note。发现书给的是「加『换一个』动作**或**如实披露」二选一，故按「部分」记：选了较弱的后者，**测试也只钉住了后者** |
| C05-3 | 有 | `test/core_logic/rule/chat_rule_engine_test.dart:88,103,109` | 让位正例 + 边界 + **不让位反例**（纯行情问句仍 outOfScope）三面齐 |
| C01-1 | 有 | `test/agent/outbound_guard_test.dart:110,190` | 写类全量回填放行 + `notes.query` countOnly 仍拒（收窄≠放松）+ runToolRound **续跑**集成 |
| B07-2 | 有 | `test/core_logic/weight/weight_settings_rules_test.dart`（15 处）；`test/agent/weight_tools_test.dart:198`；`test/settings/settings_batch10_test.dart:73,154` | 共享函数边界 + 工具侧 + 设置页三入口同源同文案 |

### 1.2 S10-2 待办·提醒管线

| 发现 | 钉住 | 用例（路径:行） | 判据 |
| --- | --- | --- | --- |
| B03-1（命令侧） | 有 | `test/agent/commands/commands_test.dart:711` | 空标题 edit 被拒 + 同因拒绝 |
| B04-1 | 有 | `test/agent/commands/commands_test.dart:646`；`test/agent/todo_tools_v2_test.dart:211`；`test/agent/todo_tools_uncomplete_test.dart:188`；文案面 `:179` + `test/data_center/todo_reminder_preview_test.dart:521` | 数据面落 `mode:'default'` + 文案「不提醒」+ 「off 与未指定区分」三面齐 |
| **B04-2** | **无** | — | **见 §二-1**：`lib/notify/recovery_reconciler.dart:457-476` 的 `isWithinDndAt` → 排窗尾 alarm 分支**零用例**；`recovery_reconciler_test.dart` 全程 `settings: noDnd`（`:52,211,255,352,393,465`），`dndOn` 只出现在 `publish_gate_test`（门内 defer，**:473 是门不是补投**）与 `reminder_zone_tz_test`（纯函数）。修复的正是「补投绕过发布门」这一个面，而器架层从未在 DND 开启下跑过一次补投 |
| B04-5 / C07-2 | 有 | `test/notify/reminder_commander_test.dart:382`（窗内不降级不撤桥）+ `:411`（超窗仍降级，反例） | 正反两面都有，断言账态 + 桥 |
| C07-1 | 有 | `test/notify/reminder_commander_test.dart:435`（force → 重发桥、代不 +1）+ `:467`（业务写路径仍幂等 keep） | 正反两面 |
| B03-2（AD-031） | 有（**三条通道全覆盖**） | 命令层 `test/agent/commands/commands_test.dart:760`；仓储层 `test/agent/persisted_data_s10_tail_test.dart:182`；通知旁路 `test/notify/todo_complete_action_test.dart:265` | 每处都断言 `reminder` 逐字段相等 + null 保 null。**三条通道都补了**，正是本批真缺陷 #3 的回归网 |
| C02-1 | 有 | `test/agent/todo_tools_uncomplete_test.dart:103`；命令层 `test/agent/commands/commands_test.dart:823`；DC 侧 `test/data_center/module_state_actions_test.dart:243`；工具注册 `test/agent/tool_registry_test.dart:54` | 断言「下一期仍在 + 只回退本条」，能证伪旧「删掉下一期」 |
| B08-3（命令侧） | 有 | `test/agent/todo_tools_uncomplete_test.dart:144`（**恰 5 秒整 = 超窗**） | 边界取 `elapsed < 5000` 的左闭右开，断言失败文案逐字 |
| C12-2（注释改写） | 有（间接） | `test/tool/scan_bare_colors_test.dart:44-90` | 见 §二-3：**测的是正则 replica，不是扫描脚本本体** |

### 1.3 S10-3 存储纪律

| 发现 | 钉住 | 用例（路径:行） | 判据 |
| --- | --- | --- | --- |
| C01-3 | 有（强） | `test/chat/chat_history_append_bad_file_test.dart:57,119` | 断言**盘面逐字节不变** + **未发起写**（`writeLog` 不含键）+ `lastError` 留痕；四类坏档（非法 JSON / 裸数组 / 缺 entries / IO 错）全覆盖 |
| C05-1 | 有（强） | `test/core_logic/alerts/alerts_preview_mirror_test.dart:98` | **镜像不变量**：`jsonEncode(getDB())` 前后逐字节相等；且 M3 保证落盘趟仍置位（证明不是「把写入整段删了」） |
| C06-3 | **部分** | `test/storage/file_raw_store_tmp_test.dart:38,60,75,105`（真实文件 IO，4 条） | Dart 侧 tmp 清理/home 排除逻辑全钉住；**但备份规则 xml 无任何自动化**——`backup_rules.xml`/`data_extraction_rules.xml` 的 ④⑤ 两行排除只能靠人读 diff（QA 已核对：两份文件确实都加了 `.json.tmp` 与 `_clear_undo.json.tmp`） |
| C06-1 | 有（强） | `test/storage/clear_completed_queue_test.dart:98,151,178`；`test/agent/persisted_todo_queue_test.dart:157,214` | 含**两种提交顺序**的并发交错 + 纪律探针（首个读发生在队列内）——探针能证伪旧「队列外 loadState」 |
| C06-2 | 有（强） | `test/storage/clear_journal_test.dart:1297` | **前置取非默认值**（斤/170/65kg）→「保留」可证伪；另钉住跨重启影子键；并断言体重记录照清（区分偏好与数据） |

### 1.4 S10-4 表单·物品域

| 发现 | 钉住 | 用例（路径:行） | 判据 |
| --- | --- | --- | --- |
| B01-1 | 有（双侧） | 工具侧 `test/agent/expiry_tools_s10_4_test.dart:83`（改期清空 + 只改名保留）；仓储侧 `test/agent/persisted_data_s10_tail_test.dart:211`（盘上三键消失 + 反例「改无效日期不撤位」） | 两侧同形，且都有反例 |
| B01-2 | 有 | `test/agent/expiry_tools_s10_4_test.dart:126`（enum 只含 m/d）+ `test/core_logic/expiry/expiry_rules_guard_test.dart:49`（存量 y 按月，**154 天具体值**）+ `test/data_center/module_form_s10_4_test.dart:452`（编辑载入按 m、保存自愈） | 工具 schema + 引擎 + 表单三面 |
| B01-3 | 有 | `test/agent/expiry_tools_s10_4_test.dart:156`（追问不落库、不落半组）+ `:274`（>9999 invalid）+ `test/core_logic/expiry/expiry_rules_guard_test.dart:156,179`（**五位数年份不被 substring 截断**——本批真缺陷 #4 的回归）+ `test/data_center/module_form_s10_4_test.dart:264` | 覆盖四通道；表单侧如实注明「无法驱动原生日期选择器，改断共享判据 + _prevalidate 接线」 |
| S03-4 / C08-2 | 有 | `test/data_center/module_form_s10_4_test.dart:171`（直填优先 + 隐藏组提示 + 对称置空，三断言） | 断言 productionDate 与其余组「对称」——能证伪旧「反常保留」 |
| C08-3 | 有 | `test/data_center/module_form_s10_4_test.dart:335` | 断言**无 TextField + 无保存条 + 有重试**三件，能证伪旧「空表单 + 保存条」 |
| B02-2 / C08-1 | 有 | `test/data_center/module_form_s10_4_test.dart:371` | 回填值 `'135.0'`（斤）+ 保存后 **67500 g 不变**（旧实现 135000），双断言 |
| B03-1（表单侧） | 有 | `test/data_center/module_form_s10_4_test.dart:414` | 就地报错 + 留在表单 + `tasks` 为空 |
| S03-1 | 有（部分实现） | `test/data_center/module_state_actions_test.dart:111` | 四个状态钮 + ack 写清 + handle 强确认 + 取消零变更 + 列表 chip 全钉住；**分类管理入口未实装**，RESULTS 已如实记「部分」 |

### 1.5 S10-5 对话页·样式

| 发现 | 钉住 | 用例（路径:行） | 判据 |
| --- | --- | --- | --- |
| B05-1 / C03-1 | 有（强） | 纯函数 `test/chat/card_action_routing_test.dart:67`；端到端 `:113`（删除类落确认门）、`:176`（修改类直接改）、`:243`（**旧形态→不执行任何工具**反例）；工具侧 payload `test/agent/candidate_payload_replay_test.dart:106,177`、`test/agent/candidate_origin_payload_test.dart`；widget `test/chat/tool_flow_widget_test.dart:219` | 六模块路径 + 旧形态兼容 + 工具侧 origin 三面；`:243` 反例尤其关键（证明不是「一律放行」） |
| B05-2 / S05-5 | 有（强） | `test/chat/chat_widget_test.dart:734`（**`llm.callCount == 2`**，证伪「只 markRead」）+ `:796`（无失败条目隐藏钮）+ `test/chat/card_action_routing_test.dart:443` | 断言真实二次调用，是本批最强的一条反假绿设计 |
| B05-3 / C03-4 | 有 | `test/chat/chat_widget_test.dart:682`（有 key → 无密钥文案不出现）、`:708`（读失败 → 只留错误行） | 三态（noKey / 有 key 空 / 读失败）都有；noKey 态由既有 `:63,114` 承接 |
| B05-6 | 有 | `test/chat/chat_clear_history_test.dart:391` | 断言 `confirmationRegistry.pending` 清空（前置确有 1 条） |
| C03-2 | 有 | `test/chat/card_action_routing_test.dart:336` | 断言今日 checkin 消失 + 无「不在工具清单」失败卡 |
| **S05-1** | **无** | — | **见 §二-2**：`lib/chat/chat_page.dart:812-830` 的 `_moduleOf` 补了 notes/habits 分支，但 `test/` 里**无任何**对 `notes`/`habits`「查看」→ 直达详情的断言（`grep 'DataCenterModule.notes' test/chat/` 为空；`ModuleDetailPage` 只在 todo 深链/DC 自己的用例里出现） |
| S01-1 | 有 | `test/settings/settings_batch10_test.dart:308` | 17/700 + 13 + `--danger` + 钮高 50/取消热区 44 + 取消不执行，六断言 |
| **S01-2** | **无** | — | **见 §二-2**：`fontFamily:'serif'` / `fontFamilyFallback: serifStack` / AppBar `bottom: PreferredSize(1, --line)` 三处改动**零断言**（`grep fontFamily test/` 无命中）。走查 `WALKTHROUGH.md:13` 目视记 PASS，属设备层证据，非自动化 |
| S01-5 | **部分** | `test/chat/result_card_test.dart:452`（只断简报块 `r-sm`） | 发现书列了 **6 处**圆角（`:67,159,186,247,318-324,484-490`），测试只钉 1 处；其余靠 `dart run tool/check_tokens.dart` 的令牌守卫兜底（该守卫测令牌表一致性，不测组件用了哪个令牌） |
| S02-3 | 有 | `test/chat/result_card_test.dart:413` | 四块全显 + 无「展开全部字段」+ 块底 `surface-2` + 圆角，三面 |
| S02-4 | 有（强） | `test/chat/chat_widget_test.dart:803`（深色：danger-bg 底 + danger 字 + line-danger 描边）+ 相邻浅色档对照 | 三档里钉了深/浅两档，且**带对照**排除「两档都写死同色」 |
| S02-1 | 有（较强） | `test/chat/chat_widget_test.dart:863` | 断言 right 边距 16、浮钮底 ≤ 输入区顶、**且非 `Positioned` 子节点**（按缺陷签名断言，注释解释了为何不用「无 Stack 祖先」） |
| B08-3（UI 侧） | **部分** | widget 层 `test/chat/result_card_test.dart:456`（置灰不可点 + 提示行 + 未置灰对照）；契约 `test/chat/card_action_routing_test.dart:383` | **`lib/chat/chat_page.dart:847-898` 的 `_UndoWindowGate`（真计时器 + `completedAt` 基准 + 到点重建）零测试**：测试是手工传 `disabledActionIds` 进 `ResultCard`，验证的是「置灰渲染」，没验证「5 秒后自己变灰」。逻辑正确性靠命令层 `todo.uncomplete` 兜底（命令层有边界用例），故记「部分」 |

### 1.6 S10-6/S10-7 及工程门面、台账面

> 本节混列三类：S10-6/S10-7 落的代码项（B04-3/S04-1/S05-4/C04-1/C04-4/C11-1/C12-2 等）、纯视觉面（S04-4）、以及无代码行为可测的文档/台账项（B08-1/B08-4/C12-4/C12-7）。

| 发现 | 钉住 | 说明 |
| --- | --- | --- |
| C04-1 | 有（强） | `test/core_logic/kinship_aliases_test.dart`（三条纪律 + **逐条全等**）+ `test/agent/kit_lunar_kinship_tools_test.dart:382`（工具侧反查）。**顺带纠正口径**：发现书写「24 条」，实测小程序 `ALIASES` 是 **25 个键**，测试里已写明这条口径修正 |
| B04-3 | 有（强） | `test/notify/todo_switch_gate_test.dart`（399 行：纯决策层 → 编排层 → **补投路径** → 生产读取口 → 与物品链分键五组）+ `test/settings/todo_switch_alarm_convergence_test.dart:111,143,188`（开关切换撤/建逐条 alarm）+ `test/settings/todo_reminder_switch_test.dart:113,162`（控制器）+ `test/settings/settings_batch10_test.dart` 相邻 | 本批覆盖最完整的一条：决策/编排/补投/alarm/UI 五面，且带「关优先于其它关」与「切换不越权改单条配置」两条反例 |
| C04-4 | 有 | `test/core_logic/dev_tools_strict_decode_test.dart`（`\u` 严格 4 位 + overlong 拒 + 合法边界三组） |
| C10-2 / C10-3 | **无（自动化）** | **见 §二-3**：实现在 `android/app/src/main/kotlin/.../MainActivity.kt:65,237,259` 与 `CcWidgetProvider.kt:71`；**Kotlin 测试目录不存在**（`find android -name '*Test*.kt'` 为空）。承接在 `REAL-DEVICE-MATRIX.md §12.1` NR-W1/W2，走查**也未验**（`WALKTHROUGH.md:28-30` 桌面实例未落位） |
| C11-1 / B06-3 | 有 | `test/agent/kit_tools_test.dart:16,54,236`（ctx 换挂 `const L1KitService()`）+ `test/agent/kit_lunar_kinship_tools_test.dart:19`。测试文件里显式写「不得再挂 TransitionalKitService」 |
| C09-1 | 有 | `test/settings/settings_batch10_test.dart:286`（失败态可达 + 八分组不渲染，双断言） |
| **C09-4** | **无** | **见 §二-2**：`lib/settings/settings_controller.dart:155` `refreshSilently()` 与 `settings_page.dart:1165,1213` 接线在 `test/` 里**无任何引用**（`grep refreshSilently test/` 为空）。发现本质是「闪加载态」，需断「清空后没有 loading 帧」，本轮未钉 |
| C12-4 / C12-7 | **无（文档/版本面）** | README 三处与 `pubspec.yaml 0.2.0+9` 属文档/构建面，组件测试不适用；`kAppVersion` 常量无断言（`grep 0.2.0 test/` 为空）。已由 release 门 SHA + badging 间接证实版本正确 |
| S03-2 | 有 | `test/notify/reminder_preview_test.dart`（573 行 / 92 处 expect，纯函数矩阵）+ `test/data_center/todo_reminder_preview_test.dart:246,433`（表单/详情渲染同源）。发现书要的「同源」由「渲染值 = 纯函数输出」断言钉住，是正确的同源写法 |
| S04-1 / S05-4 | 有 | `test/settings/todo_reminder_switch_test.dart:219`（三行分别标名 + 旧标题不留）+ `test/notify/todo_switch_gate_test.dart`（399 行，发布门/补投/alarm 三面） |
| S04-4 | **无（自动化）** | **见 §二-3**：`CcWidgetProvider.kt:307-322` 改 `getDateFormat + getTimeFormat`；Kotlin 无测试。测试侧唯一出现是 `test/widgets/widget_projection_test.dart:602` 的**注释**（说明修的是测试自相矛盾，不是本项）。走查 `WALKTHROUGH.md:23` 目视实证「更新于 11月28日 9:24」 |
| S04-6 | 有 | `test/settings/settings_batch10_test.dart:259`（行描述 + 通道 sheet 两处） |
| S05-8 / B07-4 | 有 | `test/settings/settings_batch10_test.dart:235` | 
| B07-3 | 有 | `test/settings/settings_batch10_test.dart:205` |
| B08-1 / B08-4 | 不适用 | 台账面（真机矩阵承接行）与文档折入面；无代码行为可测。B08-1 的实质证据在 `REAL-DEVICE-MATRIX.md §十二`（NR-W1~W8）+ `WALKTHROUGH.md §二` 未覆盖清单 |

---

## 二、最值得追的三类缺口

### 二-1 B04-2：补投免打扰分支零测试（**风险最高**）

- 修复位置：`cc_helper_app/lib/notify/recovery_reconciler.dart:457-476`。
- 事实：`test/notify/recovery_reconciler_test.dart` 全文件 `noDnd`（行 52/211/255/352/393/465），**从未在 `dndEnabled: true` 下跑过 `republish`**。`dndOn` 只出现在 `publish_gate_test.dart:473`（那是**门内 defer** 分支）与 `reminder_zone_tz_test.dart:185`（纯函数）。
- 为什么可疑：本批该发现的核心命题是「补投**绕过发布门**」——即「门内已有 DND 保护，补投没有」。现有测试已经守护了「门内有」（`:471-482`），却没有一条守护「补投也有了」。新增代码 30 行（`isWithinDndAt` + `dndDeferralTargetAt` + `bridge.schedule` + 「目标不可用则不排不投」四分支）**一条断言都没有**。若这段被后续改动删掉，全量 1398 仍会全过。
- 影响：用户在 22:00–08:00 被补投吵醒的高危路径，唯一的防线（`:457`）不可证伪。
- 另有一处语义未覆盖：`_republishAttempted` 在 DND 分支**之后**才登记（`:444` 注释刻意如此），使「DND 期间不烧唯一重试额度」成立——这条也同样没用例。

### 二-2 三处纯 UI/接线改动零断言：S01-2、S05-1、C09-4

| 发现 | 改动 | 测试现状 | 风险 |
| --- | --- | --- | --- |
| S01-2 | `chat_page.dart:346-365` 衬线 + AppBar `bottom` | `grep fontFamily test/` 无命中 | 低（视觉，走查目视 PASS），但「三处页头两种字体」的一致性无机器兜底 |
| S05-1 | `chat_page.dart:812-830` `_moduleOf` 补 notes/habits | `grep DataCenterModule.notes test/chat/` 为空 | **中**：这是功能面（点「查看」去哪），不是纯视觉。修复前 notes/habits 落首页，修复后直达详情——行为差异明确，却无断言 |
| C09-4 | `settings_controller.dart:155` `refreshSilently()` | `grep refreshSilently test/` 为空 | **中**：清空全部是**不可逆操作**的成功路径；「闪一下加载态」的回归无网。`refreshSilently()` 是新增 public 方法，没有任何直接单测 |

其中 **S05-1 最值得补**：它是六模块「查看」深链的一环，而 todo 深链已有用例（`test/notify/todo_deep_link_test.dart`），说明同型测试手法现成、成本极低。

### 二-3 Kotlin 侧三件（C10-2 / C10-3 / S04-4）全年无自动化

- `find cc_helper_app/android -name '*Test*.kt'` → **空**；无 `test/` / `androidTest/` 源集。
- C10-2（冷启动只暂存、Dart 侧 `consumeLaunchTarget`）、C10-3（`onDisabled` 查六 provider 全空才 invalidate）、S04-4（页脚 `getDateFormat + getTimeFormat`）三件**全部只有注释说明 + 人读代码**。
- 走查侧：S04-4 已目视实证（`WALKTHROUGH.md:23`，`06b-widget-footer-zoom.png`）；C10-2/C10-3 **走查也未验**（`WALKTHROUGH.md:28-30`：桌面实例未落位，NR-W1/W2 未取得证据）。
- 结论：**C10-2 与 C10-3 目前处于「改了、没人验过」状态**。这是本批唯一「既无自动化、也无设备证据」的组合。Dart 侧的 `widget_projection_engine.dart:263` 有 `consumeLaunchTarget` 调用，但 fake gateway（`widget_projection_test.dart:302`）恒返回 `launchTargetRaw`，**从未测试「冷启动时暂存 → 后续取出」的时序**。
- 建议：至少在 `widget_projection_test.dart` 补一条「gateway 首轮返回 target、次轮返回 null，引擎只消费一次」的用例（Dart 侧可测的部分），把 C10-2 的**消费端**钉住；暂存端（Kotlin）留给真机 NR-W1。

---

## 三、抽查 10 条新测试的假绿判断

抽取方式：从本批新增/改写的测试里按模块分层各取 1~2 条，逐条读断言判断「能否证伪修复前实现」。

| # | 用例 | 断言 | 判断 |
| --- | --- | --- | --- |
| 1 | `ledger_tools_amount_test.dart:74` 1.15→115 分 | `records.single.amountCents == 115` | **健康**。具体值断言；若沿用浮点乘法会得 114 或抛错，必红 |
| 2 | `weight_tools_test.dart:74` 148 lb | `data['grams'] == 67132` | **健康**。旧实现 67100，差值 32 g 只有权威换算能得 |
| 3 | `chat_history_append_bad_file_test.dart:58` 坏档不覆盖 | `store.disk[key] == broken` **且** `writeLog` 不含键 | **健康（强）**。「未发起写」这一条排除了「先读后写回同样内容」的伪通过 |
| 4 | `clear_completed_queue_test.dart:151` 并发交错 | 两种顺序下都 `containsAll(['t2','t3'])` | **健康**。旧实现在顺序 A 下会把 t3 覆盖掉，必红 |
| 5 | `outbound_guard_test.dart:214` notes.add 回填放行 | `next != null` + `decoded.containsKey('summary')` + `notes hasLength(1)` | **可疑（低度）**。三条断言共同成立时确实证明了放行；但「`containsKey('summary')`」是**存在性**而非值断言，若 payload 把 summary 写成空串仍会通过。真正有力的断言是 `next != null`（旧实现会抛 `OutboundViolation`）。建议把 payload 全字段与落库值对齐 |
| 6 | `card_action_routing_test.dart:83` 兜底剥离 keyword | `expect(replay, isNotNull)` 后紧跟 `replay!.toolId` / `args['id']` / `!containsKey('keyword')` | **健康**。`isNotNull` 只是前置，后面三项才是断言主体，不是「只断非空」 |
| 7 | `persisted_data_s10_tail_test.dart:189` 继承 reminder | `reminder != null` + `mode=='offset'` + `offset=='1h'` + `sound=='inherit'` + **盘上同配置** | **健康**。逐字段 + 落盘核对，两条通道都断 |
| 8 | `todo_tools_uncomplete_test.dart:125` 窗口内成功 | `status == ok` + `summary contains '已取消完成'` + `completedAt == null` + `others hasLength(1)` + `others.single.dueDate == '2030-06-27'` | **健康**。`dueDate` 具体值是关键——证明下一期是原样保留而不是被重建 |
| 9 | `scan_bare_colors_test.dart:46` #738 不命中 | `scanLine('workmanager #738 同款教训')` 为空 | **可疑（中度）**。见下 |
| 10 | `result_card_test.dart:487` 置灰撤销 | 点击后 `actions` 为空 + 提示行在 + 未置灰对照时 `actions.single.id=='undo'` | **可疑（中度）**。见下 |

三条「可疑」的详细说明（#5 已在表内说明，故此处展开 #9 / #10 两条中度项）

**(9) `test/tool/scan_bare_colors_test.dart` — 测的是 replica，不是被测脚本**

- 文件头自述：「这里**复刻** tool 脚本里的正则（tool/ 不属 lib，测试不能 import 它）：两侧同步修改，本文件即『口径变更留痕』。」
- 问题：22 处 `expect(scanLine(...))` 全部跑在**测试文件内自带的 `RegExp` 字面量**上（`:21-26`）。若有人只改 `tool/scan_bare_colors.dart` 的正则而不改这里，**测试仍绿**——它测的是自己。反之亦然。
- 「14 形态单测在档」（RESULTS 与 C12-2 口径）因此**名不副实**：真正被验证的是「这份 replica 的行为符合预期」，而「脚本正则是这份 replica」靠人工同步，无机器保证。
- 缓解：脚本本体可由 `dart run tool/scan_bare_colors.dart` 退出码实测（本批已 0 违规，绿）。所以**当前状态是安全的**，但这条测试的长期价值低于其命名暗示。
- 建议（可选）：测试里用 `File('tool/scan_bare_colors.dart').readAsString()` 提取正则字面量，做「replica == 脚本」的守门断言；成本约 10 行。

**(10) `test/chat/result_card_test.dart:456` 置灰撤销 — 手工注入伪装的时序**

- 测试直接给 `ResultCard(disabledActionIds: {'undo'}, disabledHint: ...)`，验证「置灰不可点 + 提示行 + 对照可点」。
- 问题：**真正决定「什么时候该灰」的 `_UndoWindowGate`（`chat_page.dart:847-898`，含 `Timer`、`completedAt` 基准、到点 `setState`）从未在测试里跑过**。测试验证的是渲染层的契约，跳过了时序层。
- 影响：若 `_arm()` 的 `elapsed >= _undoWindow` 判反、或 `Timer` 时长写成 5 分钟，现有测试全绿。命令层 `todo.uncomplete` 会在真正点击时拒绝（有用例），所以**不会造成数据错误**，只造成「按钮看起来能点但点了失败」或「该灰的时候不灰」。
- 定性：**不是假绿，是覆盖缺口**。发现书要求「窗口内可点 / 超窗置灰」，命令层那一半钉得扎实，UI 时序那一半没钉。
- 建议：补一条 widget 测试，用 `tester.pumpWidget(chatPage with entry.createdAt = now-6s)` 断「首帧即灰」，再补 `now-1s` 后 `pump(Duration(seconds: 5))` 断「到点变灰」。这样无需 fake clock 也能覆盖 `_arm()` 的两条分支。

### 未抽到但已核实的写法（正例，供后续参考）

- `chat_widget_test.dart:734` 断 `llm.callCount == 2`——**用「副作用发生次数」证伪「按钮没做事」**，是本批最强的反假绿设计。
- `alerts_preview_mirror_test.dart:98` 断 `jsonEncode(getDB())` **逐字节**相等——比断单个字段强得多，且 `_FailingStorage` 让事务体根本不跑，把「真库未变」的可能来源收窄到唯一一处。
- `clear_journal_test.dart:1297` **前置取非默认值**（斤 / 170 / 65kg）——注释显式说明「默认值下『保留』与『重置』不可区分」。这是本批最专业的可证伪设计。

---

## 四、台账回填（RESULTS.md）

已按主理人实测值回填，**仅填这些，其余不动**：

| 项 | 回填值 |
| --- | --- |
| 全量测试 | **1398 全过 / 0 失败**（中间态 1384/11 败已标作废） |
| `dart format` | **0 / 300 差异（绿）**；§三 红项 2 同步改为「已修」 |
| release 构建 | **0.2.0+9 / SHA `d5f879b29238b777c9bf10cb11915ecacef543cc7d7f010fd1b909f849966283` / 61,050,412 B** |
| aapt2 图标门禁 | **`ic_notification` 与 `ic_launcher` 均在** |
| 模拟器走查 | **12 项 PASS**（指向 `WALKTHROUGH.md`；integration_test 3 败另记） |
| `npm test`（miniprogram） | **1051 全过 / 0 失败** |
| miniprogram 自检 | **selfcheck / minicheck / dod_coverage 三绿**（新增行） |
| 真实 LLM 探针 | **4 项 PASS**（指向 `LLM-PROBE.md`） |

同步改动：
1. §二 来源说明改为「静态检查与两守卫转引进度条；其余为收尾后主理人实测值，QA 席位回填」——**明确 QA 与分析师均未执行任何构建/测试命令**。
2. §四「五条未覆盖验证」逐项改为实态：`integration_test` 与 LLM 探针如实记「**部分执行**」而非「已执行」（走查 3 败、App 内链路未验）；`miniprogram` 逐页评审**仍记未执行**（`npm test` 与三绿自检**不等于**前端逐页评审）。
3. §七.1 概括为「已回填 / 仍未验」两段，未验项逐个点名（App 内真实 LLM 链路、ASR、多轮 tool_calls、集成测试 3 败根因、真机 NR-W1~W8、miniprogram 逐页评审）。
4. **未改动**：§一 工作包表、§五 72 条处置状态、§六 本批真缺陷、`AC-MATRIX.md`、`REAL-DEVICE-MATRIX.md`——不属本次授权面。

---

## 五、本批仍未验证的项（引用既有台账，不新增）

### 5.1 来自 `WALKTHROUGH.md §二`（6 项，原文未覆盖）

1. **NR-W1 冷启动 widget 深链**——widget 选择器可见可预览，但拖到桌面未成功，深链入口未验。
2. **NR-W2 移除最后一类 widget**——桌面无实例，分支未验。
3. **AD-032 撤销 5 秒窗**——需先完成再撤销，本次未构造数据链。
4. **AD-031 下一期继承**——需完成带提醒的重复待办，未构造。
5. **B01-x / B02-x 物品·记账·体重业务流**——走查聚焦新增面与文案，未逐条重跑六域 CRUD（组件层 1398 条覆盖，但设备层未验）。
6. **深色模式 / 大字号 / 320 宽适配**——不在本轮走查范围。

**另加 `WALKTHROUGH.md §四`**：`integration_test` 三件 **2 过 / 3 败**，根因未定位（`chat_flow_test` 首轮流式回复未上屏；`tool_flow_test` 三条在安装/重装环节 `did not complete`）。已如实记「不声称通过」。

### 5.2 来自 `LLM-PROBE.md §三`（5 项，原文明确未验）

1. **App 内完整对话链路**——本轮是主理人直连 curl，**不是** App 内输入 key → 发消息 → 看结果卡。
2. **ASR 链路**（`speech_to_text`）——需音频样本，未测。
3. **多轮 tool_calls 回填**——只测单轮单工具。
4. **真实限额 / 长上下文 / 并发**——未测。
5. **context 裁剪与 `notesDerived` 出网门**——需 App 内真实会话，未测。

### 5.3 本审查另发现的门禁外缺口（**均为 §二/§三 已述，不重复计数**）

- C10-2 / C10-3：既无自动化也无设备证据（§二-3）。
- B04-2 补投 DND 分支零用例（§二-1）。
- S05-1 / C09-4 / S01-2 零断言（§二-2）。

**合计未验证项：11 条**（WALKTHROUGH 6 + LLM-PROBE 5），另 3 类测试覆盖缺口（§二 三小节）。

---

## 六、给主理人的处置建议（按性价比排序）

| # | 建议 | 成本 | 收益 |
| --- | --- | --- | --- |
| 1 | 补 B04-2 补投 DND 用例（`recovery_reconciler_test` 加 `dndOn` 变体，断「不投 + 账仍 publishFailed + 桥排窗尾」） | 小（30 行） | 封住唯一「高危且零网」路径 |
| 2 | 补 S05-1 notes/habits「查看」深链用例（照 `todo_deep_link_test` 手法） | 小 | 功能面回归网补齐 |
| 3 | 补 `_UndoWindowGate` 两条时序断言（首帧即灰 / 到点变灰） | 小 | UI 侧 AD-032 闭合 |
| 4 | 补 C09-4 `refreshSilently` 一条断言（清空后无 loading 帧） | 小 | 不可逆操作成功路径 |
| 5 | `scan_bare_colors_test` 加「replica == 脚本正则」守门 | 小（10 行） | 让 14 形态单测名副其实 |
| 6 | C10-2 消费端补「gateway 只消费一次」用例 | 中 | 把 Kotlin 缺口的一半拉回 Dart 可测面 |
| 7 | integration_test 3 败根因定位 | 中（需跑设备） | 当前唯一「跑了但红、根因未知」的门 |

> 上述 1~5 均为**组件层**、无需设备，可在一轮内完成；6 为 Dart 侧；7 归设备层。**本次审查未修改任何源码或测试文件**（仅写 `QA-REVIEW.md` 与回填 `RESULTS.md`）。

---

## 附录 A：72 条分桶清单（可逐条复核）

> 校验：业务 26 + 代码 30 + 样式 16 = 72；**有 56 + 部分 5 + 无 7 + 台账面 4 = 72**。下方三段清单经脚本枚举去重核对（无重号、无遗漏）。

**有测试钉住（56 条：业务 21 / 代码 23 / 样式 12）**

- 业务（21）：B01-1、B01-2、B01-3、B02-1、B02-2、B02-3、B02-4、B03-1、B03-2、B04-1、B04-3、B04-5、B05-1、B05-2、B05-3、B05-6、B06-1、B06-3、B07-2、B07-3、B07-4
- 代码（23）：C01-1、C01-2、C01-3、C02-1、C02-4、C03-1、C03-2、C03-4、C04-1、C04-2、C04-4、C05-1、C05-2、C05-3、C06-1、C06-2、C07-1、C07-2、C08-1、C08-2、C08-3、C09-1、C11-1
- 样式（12）：S01-1、S02-1、S02-3、S02-4、S03-1、S03-2、S03-4、S04-1、S04-6、S05-4、S05-5、S05-8

**部分钉住（5 条）**：B06-2（选「披露」未选「动作」）、B08-3（命令层钉死 / UI 时序层未钉）、C06-3（Dart 侧钉死 / 备份 xml 无自动化）、C12-2（守卫实测绿 / 单测测 replica）、S01-5（6 处圆角只钉 1 处）

**无自动化钉住（7 条）**：B04-2、C09-4、C10-2、C10-3、S01-2、S04-4、S05-1

**台账面 / 文档面（4 条，测试不适用）**：B08-1（真机矩阵承接行）、B08-4（五份需求文档折入）、C12-4（README 三处）、C12-7（版本号提至 0.2.0+9）

> **口径说明**：B08-3 与 C12-2 两条各跨两桶——命令层/守卫实测已闭合，UI 时序层/单测有效性未闭合。**最终按保守口径归入「部分」**，故上「有」清单中不含这两条。B06-2 同理：发现书给「加动作」与「如实披露」二选一，实现选后者且测试钉住了后者，按实现已达成但覆盖面窄于发现首选方案记「部分」。
