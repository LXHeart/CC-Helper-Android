# v0.43 记忆与主动触达进度

## 当前进度（2026-12-28，UTC+8）

按 [产品需求](prd.md)、[记忆](requirements/memory.md)、[主动触达](requirements/outreach.md)、[验收表](acceptance.md) 和 [整体复核](review.md) 完成 R2、R3 本轮开发与 V2 本地复验。只使用主会话。未连接设备、安装、调用真实模型、提交或发布。以下结论按本地实现及回归场景记录，不能据此认定 277 个编号逐项验收完成。

| 批次 | 本地进度 | 证据及边界 |
|---|---|---|
| R1 | 已回归 | 临时线索多来源、到期、删除、撤权和只留约定。 |
| R2 | 已开发并回归 | H1–7、I1–6、J1–5、K1–5、AR2、AR10–11。本人经历与已授权回顾、逐项私密确认、纠正与遗忘、删除时重新核对依据和版本。 |
| R3 | 已开发并回归 | G1–6、L1–5、P1–6、Q1–5、R1–6、S1–6、T1–4、U1–4、AI1–7。按需查阅、外发确认、撤回、进展与情绪、陪伴、心愿和时机。具体样本和限制见[整体复核](review.md)。 |
| R4、R5、R6 | 既有路径随全仓复跑 | 来信提交、认领与可见、独立小事、英语安排、恢复和时区。 |
| V2 | 已执行 | 定向 358 项、全仓 4779 项通过，两者有重叠。静态分析有 95 条信息级提示。调试 APK 构建及差异检查通过。 |
| 真机及真实服务商 | 未执行 | 真机验证须等用户另行明确许可。系统通知、实际后台调度和真实服务商表现及费用均没有本轮实测结论。 |

### 新增入口和使用范围

- 在「我的记忆 → 重要经历」筛选、核对来源、编辑或忘记经历。右上角「主动建议与临时记忆」内的「在本机记住重要经历」与「回顾时在本机补记重要经历」分开。后者默认关闭，需前者及相应本机查阅许可。后台只在符合回顾条件时处理近两天的本人对话或标有「经历依据」的独立手工笔记。清空个人记忆或关闭自动保存会关闭补记。
- 「允许根据近期进展问候」下方分别控制近期进展摘要、对话、手工笔记的后台模型片段。三项默认关闭。启用前展示服务、用途、可能的费用及撤回限制。对话和笔记还需各自的本机查阅许可。已知条件不完整、含义冲突或资料不能可靠分离时，跳过相关片段。
- 确认预算不授予外发权。重新确认预算、切换文字模型或服务地址、协议后旧授权失效，切回也不恢复。可在原处清除旧授权。预算页只显示最近进展片段的来源类别、用量或预留状态，无请求正文。
- 本机按规则识别明确表述，题材、指代和表达有覆盖边界。未新增整库上传、额外后台唤醒或自动执行模型工具的路径。

### V2 验证记录

在 cc_helper_app 运行，下列日志位于本机临时目录。验收编号与对应代码、测试入口见[整体复核](review.md)。

| 检查 | 结果 | 日志 |
|---|---|---|
| flutter test --no-pub --concurrency=1 -r expanded，指定 8 个测试文件 | 358 项通过，退出码 0 | /tmp/cc-r23-v2-target.log |
| flutter test --no-pub -r expanded | 4779 项通过，较 V1 增加 41 项，用时 2 分 58 秒，退出码 0 | /tmp/cc-r23-v2-full.log |
| flutter analyze --no-pub | 0 错误、0 警告、95 条信息级提示，默认检查退出码 1 | /tmp/cc-r23-v2-analyze.log |
| flutter build apk --debug --no-pub | 退出码 0。cc_helper_app/build/app/outputs/flutter-apk/app-debug.apk，2026-12-28 01:03:14（UTC+8）。workmanager_android 仍有 Kotlin 插件迁移提示 | /tmp/cc-r23-v2-apk.log |
| 仓库根目录 git diff --check | 退出码 0 | /tmp/cc-r23-v2-diffcheck.log |

### V1 验证记录（2026-12-27，历史）

- 定向回归修复「这件事」误判为独立主题，以及具名进展误停其他主题情绪线索的问题。270 项通过，日志为 /tmp/cc-memory-v1-resume-target.log。最终类型修正以全仓复跑结果为准。
- 在 cc_helper_app 运行 flutter test --no-pub -r expanded。最终运行 4738 项全部通过，退出码 0，用时 3 分 31 秒。日志为 /tmp/cc-memory-v1-20261227-final-test.log。
- flutter analyze --no-pub 最终无错误或警告，仍有 179 条信息级提示，默认严格检查退出码为 1。此前发现的一个类型错误和三个类型参数警告已修复。日志为 /tmp/cc-memory-v1-20261227-final-analyze.log。
- flutter build apk --debug --no-pub 退出码 0。调试包位于 cc_helper_app/build/app/outputs/flutter-apk/app-debug.apk，构建于 2026-12-27 21:19:38（UTC+8）。仍有 workmanager_android 插件的 Kotlin 迁移提示。日志为 /tmp/cc-memory-v1-20261227-final-apk.log。
- 仓库根目录 git diff --check 退出码 0。日志为 /tmp/cc-memory-v1-20261227-final-diffcheck.log。以上命令未连接或操作设备。

## 基础阶段与入口（历史）

| 批次 | 工作内容 | 当前进度 | 主要代码与测试入口 |
|---|---|---|---|
| 基础 A | 来源、隐私、用途、有效期、实际请求过滤、授权字段备份与恢复、删除来源时选择是否保留经历 | 主干已实现，本地测试通过，撤权生命周期已纳入 R4；待真机 | lib/memory、lib/storage、lib/agent/chat_history.dart、test/memory、test/storage/restore_backup_test.dart |
| 基础 B · AK1–6 | 月预算建议、确认、模型切换、日限额、预留与迟到结算 | 本地回归通过，待真机 | lib/settings/background_budget*、lib/storage/background_budget_ledger.dart、test/settings、test/storage |
| 基础 C | 后台回顾、安静时段、权限复核、来信认领和通知落点 | 本地路径和撤权复核已纳入全量测试，待真机 | lib/notify/proactive_review.dart、review_runtime.dart、lib/ai/review_call.dart、test/notify、test/chat |
| 后续 1 · AL、AM | 日程冲突、忙时分担、约定跟进、临时线索、关心和暂停 | R1 已完成，本地回归通过，待设备验收 | lib/outreach/conversation.dart、follow_up.dart、clues.dart、lib/notify/scheduled_task_engine.dart |
| 后续 2 · AN、AO、AP | 独立小事、按需拟稿、借用说明、通知合并、计数、预览和撤权 | R5 本地路径完成，待设备验收 | lib/outreach/assistance.dart、notices.dart、lib/notify/outreach_runtime.dart、lib/memory/outreach_page.dart、packages/outreach_android |
| 后续 3 · AQ、AR | 英语原定场次、解释、纠正、单次安排、保存经历、多场次勾选、整组复核 | 主干已接入，经历模型和安排契约待 R2、R5 修复，待真机 | lib/outreach/planning.dart、assistance.dart、lib/agent/commands/schedule_commands.dart、test/outreach/scenes_test.dart |

## 2026-12-26 复核历史

- 当时重新核对四份需求文档和 277 条验收编号，复现来源撤权、删除线索、只留约定、椅子完成表达、晚安暂停和小事首层展示等问题。
- 当时的复核没有修改业务代码。之后的修复和当前未完成范围见本页顶部的当前进度及 [review.md](review.md)。

## 早期验证记录（历史）

- 扩大回归覆盖 48 个测试文件，934 项通过，0 失败。包括 35 个业务场景测试、360 像素宽的授权页和确认卡点击，以及历史、预算、撤权、提醒、日程和备份恢复回归。
- 在最终检查中把本机线索、收件箱、恢复快照及控制状态的随机临时文件移入 Android 备份排除目录，补跑 275 项，全部通过。两轮范围重叠，不相加。本次未跑全仓所有测试。
- 已修复通知编号遇到负号前补零时的解析异常、归档时间戳造成的误判、待办备注换行丢失、整组改期漏验新增场次等问题。
- 静态分析无错误或警告，剩余 76 条信息级提示集中在 dio_llm_client.dart 和 model_pool 相关文件。git diff --check 通过。
- 最终调试包在 cc_helper_app/build/app/outputs/flutter-apk/app-debug.apk，已检查包内含 Android 触达插件。构建提示 workmanager_android 仍使用 Kotlin Gradle Plugin，升级 Flutter 时需要核对兼容性。当前没有安装、签发或发布。

## 已实现的入口和使用条件

- 在我的记忆右上角点调节图标，进入主动建议与临时记忆。日程、待办、英语历史、聊天联想、忙时关心和各类问候分别控制。指定一条待办后可单独允许提及、通知或预览。主动聊天还要在后台预算页选模式并确认预算。
- 日程建议只调整每日规划生成、关联未完成待办的单次时段。可用两条相交的安排测试，例如 14:00 至 15:00 的评审会和 14:30 至 15:00 的材料规划。固定会议要在各自备注明确本人必须参加、需要协调，才有提前协调的依据。
- 说「今天好忙」检查可分担的事。先看方案，点确认调整才写入。另开已授权的周报和借用待办，可分别生成本机草稿。草稿不代发。过期、撤权和换话题后，原确认不能再执行。
- 说「明天下午四点半问我面试结果」，确认后在定时任务中看一次性约定。实际投递取决于系统调度机会。后台本机检查以 15 分钟为周期，系统可能延期。没有增加精确闹钟权限。当天过窗不补发。
- 开启聊天联想后，试「周六去露营，帐篷还在老周那儿」，再说「帮我记一下今晚去老周家拿相机」。取物要早于露营。追加前显示完整备注。临时线索单独存储，不随应用备份导出，回顾不读取线索键。原聊天和用户确认的待办分别按原有规则保存。
- 借用登记以本机借用待办为源，日期填使用日。先为该待办启用新增期限通知，再在备注的独立一行补入已核实的要求，例如「借用说明：2027-01-08 16:00 前登记，逾期无法借用」。复测时换成当天尚未过期的时间。授权时已经存在的要求不会被算成新增。明确普通且整句可公开时才展示内容，混合信息或分类不明只显示通用提示。
- 英语观察只使用授权后记录的原定时段。试「明天帮我找半小时学英语」，有足够的改期样本再展开依据。「上次加班影响了晚间英语学习」需要另行确认保存才可用于下次建议。下周有符合条件的晚间英语规划时，试「下周晚上可能加班」。未勾选不能提交，确认前整组复核。撤销也会检查时段是否可用和记录版本。
- 本机识别采用有限的中文句式、题材和字段，未接入外部日历、招聘平台、邮箱或借用平台。心愿和关心只使用已授权且可识别的概括。未识别的普通表达仍走原有对话流程。后台模型测试使用受控响应，不代表真实服务商账单。

## 本地回归命令

在 cc_helper_app 目录执行。测试目标按本次运行顺序保留，方便后续复跑。

```sh
flutter test --no-pub --concurrency=1 -r expanded \
  test/outreach \
  test/ai/review_call_test.dart \
  test/agent/personal_memory_context_test.dart \
  test/agent/personal_memory_multitool_test.dart \
  test/agent/schedule_command_fields_test.dart \
  test/agent/schedule_tools_test.dart \
  test/agent/scheduled_task_tools_test.dart \
  test/chat/proactive_review_chat_test.dart \
  test/chat/chat_clear_history_test.dart \
  test/chat/scheduled_task_hooks_test.dart \
  test/chat/personal_memory_flow_test.dart \
  test/chat/daily_ritual_chat_test.dart \
  test/chat/chat_history_append_bad_file_test.dart \
  test/memory/personal_memory_page_test.dart \
  test/memory/personal_memory_store_test.dart \
  test/notify/proactive_review_test.dart \
  test/notify/review_work_test.dart \
  test/notify/scheduled_task_engine_test.dart \
  test/notify/schedule_reminder_test.dart \
  test/notify/todo_alarm_bridge_test.dart \
  test/notify/todo_reminder_publisher_test.dart \
  test/notify/reminder_commander_test.dart \
  test/settings/background_budget_test.dart \
  test/storage/background_budget_ledger_test.dart \
  test/storage/restore_backup_test.dart \
  test/storage/chat_archives_backup_test.dart \
  test/storage/chat_history_backup_test.dart \
  test/storage/schedule_store_test.dart \
  test/storage/scheduled_task_store_test.dart \
  test/l1_golden/todo_golden_test.dart \
  test/l1_golden/todo_store_golden_test.dart \
  test/core_logic/todo_v2_migration_test.dart \
  test/chat/chat_page_shell_test.dart \
  test/chat/chat_page_attachment_test.dart \
  test/core_logic/scheduled_task \
  test/agent/cross_domain_backup_test.dart \
  test/data_center/schedule_module_flow_test.dart \
  test/notify/background_settings_test.dart \
  test/notify/background_ack_test.dart \
  test/notify/reminder_engine_test.dart \
  test/notify/reminder_planner_test.dart \
  test/notify/todo_background_dispatch_test.dart \
  test/settings/data_group_auto_backup_test.dart \
  test/storage/auto_backup_store_test.dart \
  test/today/schedule_day_blocks_test.dart \
  test/today/scheduled_task_center_page_test.dart \
  test/today/schedule_page_test.dart

# 调整备份临时目录后复跑
flutter test --no-pub --concurrency=1 -r expanded \
  test/storage/file_raw_store_tmp_test.dart \
  test/storage/clear_cross_engine_test.dart \
  test/storage/clear_journal_test.dart \
  test/storage/data_clear_module_test.dart \
  test/storage/storage_export_clear_queue_test.dart \
  test/storage/restore_backup_test.dart \
  test/notify/proactive_review_test.dart \
  test/outreach

dart analyze lib test/outreach test/chat/proactive_review_chat_test.dart test/memory/personal_memory_page_test.dart test/notify/proactive_review_test.dart test/notify/scheduled_task_engine_test.dart test/storage/file_raw_store_tmp_test.dart
flutter build apk --debug --no-pub
git diff --check
```

## 2026-12-27 上午检查点（历史）

本轮从下方旧检查点继续，旧日期与数字保留为历史记录，不作为当前验证结果。以下状态仅对应上午检查点。

| 批次 | 本轮结果 | 证据与未覆盖边界 |
|---|---|---|
| R1 | 已完成，定向回归通过 | 保留多来源删除、只留约定、椅子完成表达及主动限制检查。 |
| R2 | 部分完成，定向回归通过 | 删除聊天的确认版本现在包含独立手工笔记 ID 和内容修订。笔记被修改或替换时旧确认失效。通用重要经历自动识别仍是有限规则，H/J 全场景未完成。 |
| R3 | 部分完成，保留开发缺口 | G2 增加同一具名公司顾虑核对，排除另一家公司、朋友转述和助手发言。近期获准来源可在用户询问原因时说明来源类别和已核对的顾虑，较新纠正或撤权会使旧解释失效。当前只覆盖有限的工作顾虑句式。G、L 通用按需检索，以及 P–U 的情绪变化、开放语境和跨日主动关心模型仍未完整实现。 |
| R4 | 本地路径完成并纳入全量回归 | 来信来源授权复核、失效旧通知和历史入口已有定向测试。系统提交状态不等于设备显示、用户已读或划掉。 |
| R5 | 本地路径完成并纳入全量回归 | 小事首件优先、期限重排、英语安排和纠正回归已有测试。有限规则不代表所有自然语言场景均覆盖。 |
| R6 | 全仓本地回归完成 | 全仓 Flutter 测试 4691 项通过。 |
| V1 | 本轮全量验证完成 | 见下方新验证记录。 |
| 真机 | 未开始 | 按用户要求等待另行授权。未连接、未安装、未运行设备测试。 |

### 本轮验证记录

- cc_helper_app 中执行 flutter test --no-pub -r expanded，冻结代码后的全仓复跑以退出码 0 完成，4691 项全部通过。首轮 4690 项中有一个旧页面测试因滚动距离固定、未构建到新增设置项而失败。调整该测试滚动距离后单独重跑 22 项通过，再全量重跑通过。最终结果日志为 /tmp/cc-memory-v1-full-test-final-freeze.log。
- cc_helper_app 中执行 flutter analyze --no-pub，无 error 或 warning，仍有 112 条 info 级提示。最终冻结代码结果记录在 /tmp/cc-memory-v1-analyze-final-freeze.log。不能记作零提示。
- cc_helper_app 中执行 flutter build apk --debug --no-pub 成功。产物位于 cc_helper_app/build/app/outputs/flutter-apk/app-debug.apk，最后构建时间为 2026-12-27 10:59:55（UTC+8）。Gradle 提示 workmanager_android 使用 Kotlin Gradle Plugin，升级 Flutter 时需核对兼容性。未安装或发布。
- 仓库根目录 git diff --check 退出码为 0，最终冻结代码检查日志为空，路径为 /tmp/cc-memory-v1-diffcheck-final-freeze.log。
- test/outreach/scenes_test.dart、test/notify/proactive_review_test.dart、test/chat/proactive_review_chat_test.dart 和 test/memory/personal_memory_page_test.dart 定向回归 120 项通过。包含本轮新加的 I6 笔记变更确认过期、G3 摘要后的较新纠正与撤权，以及 G2 同公司顾虑核对。
- 全仓测试总数不等同验收表 277 条已逐条通过。真实后台机会、服务商计费、设备通知提交与可见、锁屏、系统重启及系统时区切换仍需真机验收。

## 真机阶段待验证

| 场景 | 核对要点 | 进度 |
|---|---|---|
| 基础 A–C | 真实后台引擎、预算与模型切换、联网回顾、计费回执、撤权、备份和恢复 | 未执行 |
| AL / AM | 前后台切换、系统杀进程、重启、通知点击、约定到时、忙时反馈及只留约定 | 未执行 |
| AN / AO / AP | 日程占用变化、折叠草稿、并发扫描、跨日和跨时区、系统免打扰、关闭渠道、锁屏可见范围和已发通知撤回 | 未执行 |
| AQ / AR | 不足样本、整组失效、撤销与纠正、归档删除、保留独立经历、恢复后旧入口 | 未执行 |

每次续做先读本表，核对工作区改动和对应验收编号。设备阶段补记型号、系统、时区、构建版本、前置数据、实际结果和失败复现。不要用浏览器原型断言替代应用证据。
