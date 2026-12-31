# CC Helper Android 可靠性复核

2026-12-30 · 工作区基于 `ddb7c081`，包含复核前已有的未提交修改。按优化清单的维度为可靠性、证据状态为已确认筛选，共 30 项，其中 P1 有 14 项，P2 有 16 项。原表保持不变。

**11 项补修，19 项原实现通过复核。** 按清单编号计数。CC-0281 的生产逻辑无需变更，额外修正了物品表单三图测试中固定等待 50 毫秒导致的偶发失败。

## 逐项核对

| 原表行 | 编号 | 优先级 | 问题 | 结论 | 验证结果 | 相关测试 |
|---:|---|---|---|---|---|---|
| 6 | CC-0005 | P1 | 存储引导超时 | 补修 | 前台重试复用原加载。后台扫描、通知和桌面组件在目录或加载未就绪时停止处理，避免使用过渡状态。 | [bootstrap_reliability_test](../../cc_helper_app/test/storage/bootstrap_reliability_test.dart) |
| 12 | CC-0010 | P1 | 订阅确认中断 | 通过 | 第二次写入失败时仍可核对已入账支出，重启后继续确认仅保留一笔。 | [ledger_budget_card_test](../../cc_helper_app/test/data_center/ledger_budget_card_test.dart)、[ledger_budget_tools_test](../../cc_helper_app/test/agent/ledger_budget_tools_test.dart) |
| 16 | CC-0124 | P1 | 后台闹钟超时 | 补修 | 加载器、引擎创建、Dart 执行共用截止时间。超时后即使主线程尚未销毁引擎，迟到的响铃和排程请求也会被拒绝。 | [HeadlessDispatchTest](../../cc_helper_app/android/app/src/test/kotlin/com/cchelper/app/notify/HeadlessDispatchTest.kt) |
| 17 | CC-0125 | P1 | 附件处理超时 | 通过 | 挂起文件输入，超时后结束当前请求，后续请求可独立执行。 | [AttachmentProcessingTest](../../cc_helper_app/android/app/src/test/kotlin/com/cchelper/app/AttachmentProcessingTest.kt) |
| 18 | CC-0126 | P1 | 同长度模型损坏 | 通过 | 本地样本保持长度不变时能识别损坏，手动复核可跳过缓存，修复后可启用。 | [LocalModelsTest](../../cc_helper_app/android/app/src/test/kotlin/com/cchelper/app/LocalModelsTest.kt)、[local_models_entry_test](../../cc_helper_app/test/settings/local_models_entry_test.dart) |
| 24 | CC-0181 | P1 | 联动记录备份 | 通过 | 201 条待确认记录经导出、清空测试数据、恢复和再次导出后逐条一致。200 条上限仅用于已处理历史。 | [cross_domain_backup_test](../../cc_helper_app/test/agent/cross_domain_backup_test.dart) |
| 26 | CC-0205 | P1 | 排程失败重试 | 补修 | 补齐首次失败后快速完成又撤销的情况。恢复后普通同步只重挂一次，原计划版本不递增。 | [reminder_commander_test](../../cc_helper_app/test/notify/reminder_commander_test.dart) |
| 38 | CC-0246 | P1 | 编辑期间删除物品 | 通过 | 在提交前让删除先出队，表单保留输入，聊天和页面均报告记录不存在。 | [persisted_data_s10_tail_test](../../cc_helper_app/test/agent/persisted_data_s10_tail_test.dart)、[expiry_category_manage_test](../../cc_helper_app/test/data_center/expiry_category_manage_test.dart) |
| 41 | CC-0257 | P1 | 删除手写记忆 | 通过 | 主动建议不可读时仍可删除无关联手写记忆。关联经历继续检查来源和回滚。 | [personal_memory_store_test](../../cc_helper_app/test/memory/personal_memory_store_test.dart) |
| 49 | CC-0269 | P1 | 聊天账单查询 | 通过 | 有无历史账单均注入生成失败。预算和订阅查询提示范围不完整，重试不重复生成。 | [ledger_budget_tools_test](../../cc_helper_app/test/agent/ledger_budget_tools_test.dart) |
| 55 | CC-0287 | P1 | 记忆故障隔离 | 通过 | 读记忆失败时仅暂停依赖记忆的建议，独立登记可进入频控，重复扫描仅通知一次。 | [scenes_test](../../cc_helper_app/test/outreach/scenes_test.dart) |
| 64 | CC-0014 | P1 | 文档目录不可用 | 补修 | 首次目录失败时拒绝读写，重试恢复原记录，新写入可跨启动读取。待办完成日志与业务库共用目录，取消临时目录回退。 | [bootstrap_reliability_test](../../cc_helper_app/test/storage/bootstrap_reliability_test.dart)、[todo_background_dispatch_test](../../cc_helper_app/test/notify/todo_background_dispatch_test.dart) |
| 73 | CC-0024 | P1 | 设备睡眠重复 | 补修 | 同一设备重复回传、两来源相差两分钟及旧版重叠记录均覆盖。重叠达到较长时段的 90% 时汇总一次，原始记录保留，两笔手工记录不合并。 | [health_settings_flow_test](../../cc_helper_app/test/settings/health_settings_flow_test.dart)、[sleep_trend_chart_test](../../cc_helper_app/test/data_center/sleep_trend_chart_test.dart) |
| 87 | CC-0167 | P1 | 早晚报配置损坏 | 补修 | 覆盖早报字段、撤销快照、偏好值类型和旧版开关损坏。有效时段仍可运行，受损时段可单独重置。 | [daily_briefings_test](../../cc_helper_app/test/chat/daily_briefings_test.dart) |
| 115 | CC-0057 | P2 | 收藏保存失败 | 补修 | 写入返回失败、抛错或缓存重读也失败时，重新进入工具页仍保留原星标和重试提示。 | [toolbox_converge_test](../../cc_helper_app/test/tools/toolbox_converge_test.dart) |
| 121 | CC-0130 | P2 | 闹钟异常收尾 | 通过 | 提交 Dart 回调抛错后再推进时钟，广播完成和引擎释放各一次。 | [HeadlessDispatchTest](../../cc_helper_app/android/app/src/test/kotlin/com/cchelper/app/notify/HeadlessDispatchTest.kt) |
| 124 | CC-0133 | P2 | 附件复制取消 | 通过 | 撤销后阻塞读取返回的整块不会写入，后续请求可正常执行。 | [AttachmentProcessingTest](../../cc_helper_app/android/app/src/test/kotlin/com/cchelper/app/AttachmentProcessingTest.kt) |
| 130 | CC-0139 | P2 | 模型下载中止 | 补修 | 阻塞时断开连接并保留可续传字节。停止和暂停都会回读状态，迟到错误不覆盖结果，恰好安装完成时显示实际状态。 | [LocalModelsTest](../../cc_helper_app/android/app/src/test/kotlin/com/cchelper/app/LocalModelsTest.kt)、[local_models_entry_test](../../cc_helper_app/test/settings/local_models_entry_test.dart) |
| 132 | CC-0141 | P2 | 更新包清理失败 | 通过 | 单个旧包删除失败仍能清理其他旧包，新包可下载并通过校验。 | [app_update_test](../../cc_helper_app/test/settings/app_update_test.dart) |
| 144 | CC-0172 | P2 | 逾期提醒与习惯 | 通过 | 习惯读取异常仅标记该项，逾期待办保持置顶，仅为成功项记录联动。 | [cross_domain_test](../../cc_helper_app/test/agent/cross_domain_test.dart) |
| 158 | CC-0197 | P2 | 定投金额溢出 | 通过 | 上限可计算，超限和非有限输入在工具、聊天和表单中均不会产生成功结果。 | [kit_boundaries_test](../../cc_helper_app/test/tools/kit_boundaries_test.dart)、[kit_tools_test](../../cc_helper_app/test/agent/kit_tools_test.dart) |
| 162 | CC-0206 | P2 | 恢复时重挂失败 | 补修 | 首次建账和已有台账都保留目标版本、时刻和原生结果。后台报告同步返回失败原因及对应动作。 | [recovery_reconciler_test](../../cc_helper_app/test/notify/recovery_reconciler_test.dart)、[todo_alarm_bridge_test](../../cc_helper_app/test/notify/todo_alarm_bridge_test.dart) |
| 163 | CC-0207 | P2 | 撤销失败 | 补修 | 业务完成状态保留，迟到回调无效，后续可清理。批量分发明确指出撤销失败项，避免整批误报成功。 | [recovery_reconciler_test](../../cc_helper_app/test/notify/recovery_reconciler_test.dart)、[todo_alarm_bridge_test](../../cc_helper_app/test/notify/todo_alarm_bridge_test.dart) |
| 193 | CC-0281 | P2 | 表单换图后中断 | 通过 | 先登记后提交。真实临时目录中保存完成后强制结束测试进程，新进程只删除无引用旧图，共享图、新图和草稿图均保留。 | [ledger_form_test](../../cc_helper_app/test/data_center/ledger_form_test.dart)、[items_flow_test](../../cc_helper_app/test/data_center/items_flow_test.dart) |
| 200 | CC-0295 | P2 | 通知投递结果 | 通过 | 成功、明确失败和结果未知分别记录，异常后重开仍保留频控且不重复投递。 | [scenes_test](../../cc_helper_app/test/outreach/scenes_test.dart) |
| 202 | CC-0297 | P2 | 备份轮转 | 补修 | 上限两份时第三份清理失败，重开仍有处理入口。调高上限后清除过期错误。删除已生效但回执丢失时按实际份数结算。 | [data_group_auto_backup_test](../../cc_helper_app/test/settings/data_group_auto_backup_test.dart)、[auto_backup_store_test](../../cc_helper_app/test/storage/auto_backup_store_test.dart) |
| 206 | CC-0310 | P2 | 发送队列去重 | 通过 | 同一对象、同一标识仅执行一次，独立同文消息按序发送，失败可显式重试。 | [serial_send_queue_test](../../cc_helper_app/test/agent/serial_send_queue_test.dart) |
| 207 | CC-0311 | P2 | 数据监听异常 | 通过 | 交换异常与重入监听者顺序，后续订阅者收到准确作用域，外层恢复键未被污染。 | [change_signal_test](../../cc_helper_app/test/storage/change_signal_test.dart) |
| 211 | CC-0317 | P2 | 本机记忆复核 | 通过 | 二次读取失败单独提示且不展示首读原文，正常空结果仍显示无匹配。 | [device_chat_test](../../cc_helper_app/test/chat/device_chat_test.dart) |
| 222 | CC-0071 | P2 | 相册分页刷新 | 通过 | 第二页挂起时刷新，旧页迟到不污染新游标，下一页无重复或遗漏，选择顺序保持。 | [attachment_album_test](../../cc_helper_app/test/chat/attachment_album_test.dart) |

## 测试范围

在 `cc_helper_app` 目录执行 Flutter 回归和 Dart 静态分析。Android 单元测试位于 `android` 工程。

- `flutter test --no-pub --concurrency=4 -r expanded` 全量 5,005 项全部通过，耗时 3 分 48 秒。专项复测未重复计数。
- `:app:testDebugUnitTest` Android JVM 单元测试 18 项全部通过，0 项跳过。
- `dart analyze lib test` 检出 0 个错误、0 个警告、116 条提示，主要涉及公共 API 文档和代码风格。
- `git diff --check` 通过。全量测试前后核对了 `lib` 和 `test` 文件校验值，内容一致。

跨进程验证使用独立的 Flutter 测试进程与临时目录。在真实文件仓储更新账目后、调用清理前终止写入进程，再由另一个进程重新装载并核对记录引用和四个文件。表中链接包含表单登记顺序和隔离任务中断的常规回归。

本次未连接真机。Android 闹钟、通知、文件提供方、模型网络和健康来源使用本地替身或合成数据。厂商后台限制、实际响铃与投递、真实大模型断点续传、真实多设备健康同步仍需设备验证。
