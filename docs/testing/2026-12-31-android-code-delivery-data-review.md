# CC Helper Android 代码、交付和数据复核

2026-12-31 在本机工作区完成验证。基于 `main` 的 `ddb7c081` 和工作区已有修改。原表共 325 条，按证据状态为已确认、维度为代码、交付或数据筛出 31 条。代码 6 条，交付 2 条，数据 23 条。表中行号沿用原表顺序。

## 两轮交叉验证

第一轮由另一组按每条的验收标准检查实现并复现关键行为。业务组复核备份、对话等 8 项，健康组复核业务 11 项，交付组复核健康 9 项，主会话复核 Android 原生 3 项。首轮发现来信投递器重建后仍持有旧引用、伪造图片头尾能混过预检、内存体重记录编辑后丢失创建时间和习惯撤销提示时限问题，均已修正。首次全量运行还暴露了跨日习惯缓存、已删除分类的旧数据兼容和测试样本问题，已修正并重跑。

第二轮交叉复跑修订后的专项测试，再在合并工作区跑全量测试。下列测试集有重复，不累加计数。

| 范围 | 本地专项 | 交叉验证 |
|---|---|---|
| 备份、对话、定时任务、偏好与主动建议 | 16 个文件串行通过 529 条 | 独立复跑 483 条通过 |
| 联动、笔记、物品和账单 | 专项通过 361 条，另复跑撤销相关 24 条 | 独立复跑 10 个文件，154 条通过 |
| 睡眠、体重和习惯 | 专项通过 189 条，另测旧体重 2 条 | 独立副本在伦敦时区通过 137 条，另测预加载旧列表后跨日首次进入列表和详情 2 条 |
| Android 签名、附件和构建 | 无签名隔离副本构建 ARM64 调试包，原生 9 个测试类通过 29 条，含附件处理 6 条 | 再次构建并核对包内原生库，正式 APK 和 AAB 均被拦截。独立复跑本地下载与校验测试，禁止网络后在空目录完成 180 步原生构建 |

在 `cc_helper_app/` 运行 `flutter test --no-pub -j 3 -r expanded`，最终 5152 条全部通过。另将下表中的 34 个 Dart 测试文件去重后用 `flutter test --no-pub -j 1 -r expanded` 串行复跑，845 条全部通过。`dart analyze` 无错误和警告，仍有 116 条提示。`git diff --check` 通过。

## 逐项证据

| 原表行 | 编号 | 维度 | 问题 | 验证结果 | 复跑入口 |
|---:|---|---|---|---|---|
| 13 | CC-0011 | 数据 | 睡眠导入拒绝真实时长与墙上时钟相差一分钟以上的记录 | 跨夏令时前进和回退的两条睡眠均能导入，起止时间与实际时长正确。 | [health_settings_flow_test](../../cc_helper_app/test/settings/health_settings_flow_test.dart) |
| 14 | CC-0012 | 数据 | 睡眠来源用相同 ID 修正记录时旧值保留 | 同一来源更新同一条睡眠时，未编辑记录随来源修正，已标记的手工修改和旧版自定义备注保留。 | [health_settings_flow_test](../../cc_helper_app/test/settings/health_settings_flow_test.dart) |
| 21 | CC-0178 | 数据 | 联动确认缺少幂等，失败重试和重叠提交都会重复建待办 | 并发确认只成功一次。联动第二次写入失败后重试，仍只有一个待办。 | [cross_domain_test](../../cc_helper_app/test/agent/cross_domain_test.dart) |
| 23 | CC-0180 | 数据 | 撤销联动会直接删除用户后来编辑过的待办 | 更改标题、日期、备注或完成状态后，撤销前会提示变化。取消或再次编辑均保留待办。 | [cross_domain_test](../../cc_helper_app/test/agent/cross_domain_test.dart)、[cross_domain_links_flow_test](../../cc_helper_app/test/settings/cross_domain_links_flow_test.dart) |
| 29 | CC-0229 | 数据 | 两次同时初始化可创建重复的喝水习惯 | 各并发创建两次，饮水和运动各生成一条习惯，后续用量分别累加。 | [habit_health_log_test](../../cc_helper_app/test/agent/habit_health_log_test.dart) |
| 30 | CC-0230 | 数据 | 日历取消一次健康打卡会一起移除当日累计用量 | 清除前列出当日用量，取消未写入。撤销后恢复 725 毫升饮水和共 45 分钟运动。 | [habit_inline_checkin_test](../../cc_helper_app/test/data_center/habit_inline_checkin_test.dart)、[habit_health_log_test](../../cc_helper_app/test/agent/habit_health_log_test.dart) |
| 31 | CC-0231 | 数据 | 排队跨午夜后今日打卡被写到第二天 | 列表、详情和对话跨午夜的旧请求均未写入，刷新后重新确认只记入新日期。 | [habit_tools_test](../../cc_helper_app/test/agent/habit_tools_test.dart)、[habit_inline_checkin_test](../../cc_helper_app/test/data_center/habit_inline_checkin_test.dart) |
| 32 | CC-0232 | 数据 | 重叠的批量改名可以绕过笔记重名检查 | 两个标签同时改成同名，只有一个成功。另一项提示重名，保留原归类。 | [notes_tags_test](../../cc_helper_app/test/agent/notes_tags_test.dart) |
| 33 | CC-0241 | 数据 | 新增物品时其他有效日期会掩盖输错的开封日期 | 到期日有效但开封日无效时，提示更正且未写入。更正后完整保存。 | [expiry_tools_s10_4_test](../../cc_helper_app/test/agent/expiry_tools_s10_4_test.dart) |
| 36 | CC-0244 | 数据 | 两次重叠的新建分类可能生成同一编号 | 并发新建不同名分类得到不同编号，同名仅成功一次。删除后新建不复用旧编号。 | [persisted_data_s10_tail_test](../../cc_helper_app/test/agent/persisted_data_s10_tail_test.dart) |
| 37 | CC-0245 | 数据 | 确认删除空分类后新加入的物品可被静默清除归属 | 删除确认期间新增关联物品，原分类和物品均保留，需重新选择迁入分类。 | [persisted_data_s10_tail_test](../../cc_helper_app/test/agent/persisted_data_s10_tail_test.dart)、[expiry_category_delete_s11_7_test](../../cc_helper_app/test/agent/expiry_category_delete_s11_7_test.dart) |
| 39 | CC-0247 | 数据 | 带着已删除分类提交旧表单会重新建立该分类 | 旧表单保存时未重建已删分类，保留原输入并刷新分类供重选。 | [persisted_data_s10_tail_test](../../cc_helper_app/test/agent/persisted_data_s10_tail_test.dart)、[items_flow_test](../../cc_helper_app/test/data_center/items_flow_test.dart)、[module_state_actions_test](../../cc_helper_app/test/data_center/module_state_actions_test.dart) |
| 51 | CC-0271 | 数据 | 关联支出删除后账单仍返回已确认成功和旧账目 ID | 关联支出删除后，重启仍提示不一致。恢复支出或撤销确认后，账单和总额均一致。 | [subscription_history_test](../../cc_helper_app/test/agent/subscription_history_test.dart)、[ledger_budget_card_test](../../cc_helper_app/test/data_center/ledger_budget_card_test.dart)、[ledger_budget_tools_test](../../cc_helper_app/test/agent/ledger_budget_tools_test.dart) |
| 52 | CC-0278 | 数据 | 表单保存后会在日程读取失败时把共享图片误判成无引用 | 模拟日程读取失败，物品移除共享图片后文件仍在。恢复读取后日程可打开原图。 | [items_flow_test](../../cc_helper_app/test/data_center/items_flow_test.dart) |
| 58 | CC-0290 | 数据 | 笔记删除后撤销只恢复正文，编辑历史仍丢失 | 编辑两次再删除并撤销，正文和历史均恢复，其他笔记不受影响。替换备份后旧撤销失效。 | [swipe_record_delete_test](../../cc_helper_app/test/data_center/swipe_record_delete_test.dart)、[note_history_store_test](../../cc_helper_app/test/storage/note_history_store_test.dart)、[record_quick_actions_test](../../cc_helper_app/test/chat/record_quick_actions_test.dart) |
| 59 | CC-0291 | 数据 | 损坏备份仍被当作最近有效备份并推迟生成 | 较新的损坏包被标出并保留，备份到期时间和轮转均按可用文件计算。 | [auto_backup_store_test](../../cc_helper_app/test/storage/auto_backup_store_test.dart)、[data_group_auto_backup_test](../../cc_helper_app/test/settings/data_group_auto_backup_test.dart) |
| 101 | CC-0043 | 代码 | 同一服务集中业务信封、导出、清空与恢复 | 拆出备份协调逻辑，导出、旧档兼容、写入顺序和失败回滚回归通过。 | [restore_backup_test](../../cc_helper_app/test/storage/restore_backup_test.dart)、[chat_archives_backup_test](../../cc_helper_app/test/storage/chat_archives_backup_test.dart) |
| 102 | CC-0044 | 代码 | 对话控制器同时负责发送、模型降级、提醒、记忆和历史 | 简报和来信独立协调投递，并发或重启未重复投递。发送可取消，重建后保留草稿。 | [daily_briefings_test](../../cc_helper_app/test/chat/daily_briefings_test.dart)、[proactive_review_chat_test](../../cc_helper_app/test/chat/proactive_review_chat_test.dart)、[serial_send_queue_test](../../cc_helper_app/test/agent/serial_send_queue_test.dart) |
| 105 | CC-0047 | 代码 | 定时任务引擎同时处理到期、认领、执行、暂停和补跑 | 时间判断可脱离通知和磁盘单测。定时任务的认领、重入、暂停和跨日补跑通过。 | [scheduled_task_engine_test](../../cc_helper_app/test/notify/scheduled_task_engine_test.dart)、[scheduled_task_timing_test](../../cc_helper_app/test/notify/scheduled_task_timing_test.dart) |
| 119 | CC-0061 | 交付 | 缺少正式签名配置会让 Gradle 配置阶段失败 | 隔离环境无正式签名时，ARM64 调试包构建成功，正式 APK 和 AAB 均被拦截。 | [check_android_delivery](../../cc_helper_app/tool/check_android_delivery.sh) |
| 125 | CC-0134 | 数据 | 多选附件失败时仅即时清理产物 | 首项出错后，在下一项仍处理中时已清理失败项临时文件，成功项可读。 | [AttachmentProcessingTest](../../cc_helper_app/android/app/src/test/kotlin/com/cchelper/app/AttachmentProcessingTest.kt) |
| 171 | CC-0217 | 代码 | 健康读取接口注释和独立授权行为相反 | 仅授权睡眠、仅授权步数和均未授权时，返回值与注释一致。设置页支持单项授权。 | [health_settings_flow_test](../../cc_helper_app/test/settings/health_settings_flow_test.dart) |
| 172 | CC-0223 | 数据 | 夏令时切换后健康图绘制与触点判定位置不同 | 春秋换时周和普通周的图点与点击日期一致，缺少记录的日期处断线。 | [weight_trend_chart_test](../../cc_helper_app/test/data_center/weight_trend_chart_test.dart) |
| 174 | CC-0225 | 数据 | 同一个体重经表单和对话录入的实际克数不一致 | 公斤、斤和磅在表单与对话中新增或修改后克数、取整提示和边界一致。只改备注保留原克数。 | [weight_entry_consistency_test](../../cc_helper_app/test/data_center/weight_entry_consistency_test.dart)、[module_form_s10_4_test](../../cc_helper_app/test/data_center/module_form_s10_4_test.dart) |
| 175 | CC-0226 | 代码 | 体重趋势用全局库补回记录模型丢失的创建时刻 | 同日顺序取自传入记录的创建时间，编辑后保留。替换数据集后图表未读取全局库。 | [weight_entry_consistency_test](../../cc_helper_app/test/data_center/weight_entry_consistency_test.dart)、[weight_trend_chart_test](../../cc_helper_app/test/data_center/weight_trend_chart_test.dart) |
| 187 | CC-0264 | 数据 | 恢复旧偏好可能产生两条相同的生效偏好 | 停用后确认相同内容再恢复，重复激活被拦截，生效列表和发送请求均只保留一份。 | [preference_store_test](../../cc_helper_app/test/memory/preference_store_test.dart) |
| 192 | CC-0280 | 数据 | 非图片正文也能通过备份图片预检 | 正常图片通过。文本和伪造 JPEG 头尾的内容在预检时被拦截，提示图片位置，未新增引用。 | [record_images_test](../../cc_helper_app/test/records/record_images_test.dart) |
| 199 | CC-0294 | 数据 | 主动建议停用时未清理过期投递记录 | 停用后推进一个月再重启，过期投递记录已清除，尚未结束的明确跟进仍保留。 | [scenes_test](../../cc_helper_app/test/outreach/scenes_test.dart) |
| 203 | CC-0298 | 数据 | 重启后无法辨认最近备份是否遗漏对话或归档 | 重启后设置页可区分对话裁剪、归档部分或全部省略。缺少记录的旧备份显示未知。 | [data_group_auto_backup_test](../../cc_helper_app/test/settings/data_group_auto_backup_test.dart)、[chat_archives_backup_test](../../cc_helper_app/test/storage/chat_archives_backup_test.dart) |
| 204 | CC-0299 | 交付 | 原生干净构建受在线依赖下载波动影响 | 全新目录断网使用校验过的缓存完成原生构建。下载中断、缓存损坏和重试均已验证。 | [native_cache_test](../../cc_helper_app/tool/local_agent/native_cache_test.py)、[check_android_delivery](../../cc_helper_app/tool/check_android_delivery.sh) |
| 326 | CC-0240 | 代码 | 笔记编辑器把标题和正文上限写死在提示中 | 编辑器和命令共用长度限制。标题和正文在上限内能保存，超限会拦截，提示与限制一致。 | [note_editor_page_test](../../cc_helper_app/test/data_center/note_editor_page_test.dart) |

## 复跑说明和范围

在 `cc_helper_app/` 运行 `flutter test --no-pub` 并附表中 Dart 测试路径即可复跑对应场景。夏令时专项可在命令前加 `TZ=Europe/London`。原生测试使用 `bash tool/check_android_delivery.sh` 和 `python3 tool/local_agent/native_cache_test.py -v`，后者需要 PATH 中有 CMake。断网复建另使用 macOS 的 sandbox-exec 禁止网络，确认套接字绑定被拒绝，再用已校验的源码缓存和 `CC_NATIVE_OFFLINE=ON` 在全新目录构建 ARM64 的 `cc_local`。

- 使用合成记录、临时文件和模拟健康通道。未连接真机或真实健康账户，未签发或发布正式包。
- CC-0012 的老版本睡眠记录缺少编辑标记。自定义备注会保留。若当时只改过起止时间，备注还是默认值，现有数据无法识别这次编辑，会按来源更新。
- CC-0280 在预检时检查编码和 JPEG、PNG、WebP 文件结构，避免整图解码的内存开销。未逐像素验证所有压缩数据。
