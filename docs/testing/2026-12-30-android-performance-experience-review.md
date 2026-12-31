# Android 性能与体验复核记录

本次筛选优化清单中证据状态为已确认的 37 条性能问题、28 条体验问题。65 项均通过本地回归。CC-0198、CC-0309 已修改并通过本地回归，因没有连接物理 Android 设备，清单的处理状态保留原值。其余 63 项只更新 V 列。

## 验证方法

第一轮由另一组对照原始验收条件复读实现和测试。第二轮调换复核人，重跑关键路径、补测边界，并在同一工作区合并回归。各专项有重叠，不累加计数。以下路径以 cc_helper_app 为根目录，省略 test/ 的 Dart 测试文件均在 test/ 下，原生用例在 android/app/src/test 下。

|负责范围|第一轮复核|第二轮复核|
|---|---|---|
|备份和设置|主会话检查导出、预检、原生读取与 64 MiB 上限|数据组独立跑 85 项，另测两种包恰好达到字节上限和多 1 字节|
|数据与工具|备份组复测 149 项，补跑健康、日程和图片相关 33 项|通知组复跑 216 项并复查日历、权限和长文本，主会话核对全量回归|
|对话和模型|数据组核对 11 个编号，复跑检索和历史更新|主会话复核模型校验、消息查找、执行记录和备份，共 235 项混合回归|
|通知和提醒|模型组发现旧库缺少版本标记，修复后重新验证旧回调|备份组复跑 128 项，核对读盘数和通知窗口|
|小组件、账目、简报、联动和日程|通知组独立复跑 182 项并核对重画调用链|模型组复跑 319 项及原生小组件、闹钟用例|

所有数据均由测试生成。耗时为本机单次样本，受预热、调试和并发负载影响。系统权限、系统选择器、通知送达和模型推理使用替身或 JVM 测试。没有进行实际系统安装或真机耗电测量。

## 小组件、账目、简报、联动和日程

|编号|验证结果|测试文件|
|---|---|---|
|CC-0026|5,000 条待办读取一次，今日和逾期各 2,500 条，刷新约 221 ms。|widgets/widget_projection_test.dart|
|CC-0073|先筛选再排序和构造对象。5 万条中取当月 3 条，约 14.9 ms，进程常驻内存增量 128 KiB。同日同创建时间按编号升序。|widgets/widget_projection_test.dart|
|CC-0078|区分账本为空、本月无账目和本月有收支。|widgets/widget_projection_test.dart|
|CC-0213|一万条跨月账目汇总金额和条数一致，跨年周仅查询一次，日期集合包含完整七天。|agent/weekly_summary_collector_test.dart、widgets/widget_projection_test.dart|
|CC-0155|个人记忆和定时任务写入不重算，记账和恢复均触发刷新。|widgets/widget_projection_test.dart|
|CC-0156|无组件不读业务数据、不提交。首次添加后取得投影。|widgets/widget_projection_test.dart|
|CC-0157|六类组件重画共读一次，使用相同版本。|WidgetRedrawTest.kt|
|CC-0164|逾期提醒排在六个色块之前，普通附加项在末尾，历史快照保留顺序。|chat/daily_briefings_test.dart|
|CC-0170|仅选无记录模块时显示空提示，重开后没有重复播报。|chat/daily_briefings_test.dart|
|CC-0173|修改另一份简报仍可撤销，修改同一份时旧回执显示撤销已失效。|chat/daily_briefings_test.dart|
|CC-0182|次日更新未决建议的名称和剩余天数，保留编号、创建时间和已处理快照。|settings/cross_domain_links_flow_test.dart|
|CC-0184|按目标编号打开同名待办，目标已删除时显示对应状态。|settings/cross_domain_links_flow_test.dart|
|CC-0185|复用已有的确认、忽略、撤销和历史重载测试，旧卡不能重复执行。|settings/cross_domain_links_flow_test.dart|
|CC-0186|200 条联动关联 1,000 条待办，待办表只读一次。|settings/cross_domain_links_flow_test.dart|
|CC-0187|50 条候选一次提交，含排队的扫描约 36 ms，同日重复扫描零写入。|settings/cross_domain_links_flow_test.dart|
|CC-0188|临时读失败后原页重试，成功显示关联。|settings/cross_domain_links_flow_test.dart|
|CC-0309|同段 300 场固定会议合为一组，成员全部保留。密集和稀疏分别约 8.0 和 5.1 ms，进程累计峰值约 295 MiB。每页 10 场，翻页复核授权。可移动计划、不同时间段仍独立判断。待真机采样。|outreach/scenes_test.dart|

## 备份与设置

导入、完整导出、救援导出和自动备份统一按 UTF-8 编码后的 64 MiB 限制。纯文本包及带图包都验证了恰好达到上限可以导出，超过 1 字节拒绝。旧备份超过上限也无法直接导入，原文件保留。RSS 为测试进程的常驻内存，包含运行时及其他测试对象。

- CC-0006 lib/storage/image_bundle.dart 使用 openRead 和分块 Base64 拼接旧 JSON。test/storage/backup_performance_test.dart 每图 65,537 字节，10、50、200 张耗时 33.1、61.6、204.1 ms，RSS 288210944、279019520、322453504 字节。重复引用去重，恢复逐文件逐字节相同。仍持有最终 JSON 字符串。

- CC-0013 BackupDocument.kt 和 MainActivity.kt 预查已知长度，未知长度累计限 64 MiB，读取可取消。test/settings/data_group_import_test.dart 模拟取消与超限，原库不动。test/records/record_images_test.dart 48 MiB 图片编码后加上业务数据超限，完整和救援导出均不产出文件，保留原图并提示原因。旧有超限包也会被拒绝。Android BackupDocumentTest 通过。未连真实文档提供器。

- CC-0015 lib/storage/image_bundle.dart 预检字符、填充、尾位，提交去重后解码。test/storage/backup_performance_test.dart 解码次数为 0/10、0/50、0/200，回滚清除新增图片，原图保留。test/records/record_images_test.dart 检验整包恢复。

- CC-0018 lib/storage/storage_service.dart 队列内获取快照，图片和最终编码在队列外。lib/storage/auto_backup_store.dart 使用独立队列和备份目录事务。test/storage/auto_backup_store_test.dart 阻塞备份写包，快照准备 31.6 ms，前台提交 15.4 ms，业务阈值从 7 到 8，备份读回 7。仍需在原事务内读取各业务域。

- CC-0040 lib/settings/model_pool_service.dart 和 model_pool_page.dart 区分网络、超时、权限、格式和空列表。test/settings/model_pool_connection_test.dart 替身错误和提示验证通过，未访问外部模型。

- CC-0054 MainActivity.kt、lib/storage/backup.dart、lib/settings/settings_models.dart 区分取消、选择器不可用、保存失败、成功。test/settings/export_channels_test.dart 和 export_feedback_test.dart 验证桥返回与提示，未操作真实选择器。

- CC-0055 lib/settings/settings_page.dart 移至用户选定通道后生成。test/settings/data_group_export_test.dart 验证关闭选择单时未导出和各通道行为。

- CC-0065 lib/storage/file_raw_store.dart 大文件分块读写 UTF-8。test/storage/backup_performance_test.dart 的 1、10、50 MiB 读分别 4.4、19.9、107.5 ms，解析 1.3、11.9、67.1 ms，写 6.6、48.2、295.5 ms。各档最高 RSS 299712512、324927488、480919552 字节。跨块表情与损坏编码通过。现有接口返回完整文本，业务仍解析整份 JSON。

- CC-0142 lib/settings/app_update.dart 与 app_update_rows.dart 明确准备缓存、下载、校验和安装阶段。test/settings/app_update_test.dart 覆盖缓存、首次下载、安装授权返回，未实际安装 APK。

- CC-0259 lib/settings/settings_page.dart 标明清理、保留项与授权、旧备份管理入口。test/settings/data_group_import_test.dart 核验清理前后合成记忆、偏好、回顾、临时线索、待发建议、节奏和跟进，原记录、显式授权、对话和合成旧包保持。

## 数据与工具

|编号|验证路径|结果及边界|
|---|---|---|
|CC-0048|data_center/expiry_category_manage_test.dart|读失败可重试，再读缺失返回 missing，零写入。|
|CC-0049|settings/health_settings_flow_test.dart|重复、无效时长、未来、跨时区分别计数。模拟写失败报新增 0 段、失败 1 段，历史不变。|
|CC-0058|notify/expiry_check_test.dart|1 万条输入有效日期只读取一轮，同日稳定排序。|
|CC-0060|data_center/expiry_category_manage_test.dart|分类首次读失败后点重试成功，分类读取两次，记录只读一次，零写入。|
|CC-0194|tools/kit_boundaries_test.dart|整周加余数比较通过。dateperf.dart 编译为本机可执行文件，0001-01-01 至 9999-12-31 一万次合计 97168 微秒，工作日 2608614 天。2026 年 12 月 1 日至 31 日一万次合计 29730 微秒，工作日 22 天。|
|CC-0198|tools/toolbox_acceptance_test.dart|60 帧连续绘制复用排版对象。未在物理 Android 设备录制新旧版本帧耗时。|
|CC-0199|tools/toolbox_acceptance_test.dart|关闭动画后静态超长文案可横滚查首尾，能退出。|
|CC-0200|tools/toolbox_acceptance_test.dart|1200 行差异按需构建，首屏、末行、全量复制通过。|
|CC-0215|settings/health_settings_flow_test.dart|授权页首次读取 5、新增 1、跳过 4，再次新增 0、跳过 5，历史仅一段。|
|CC-0222|data_center/todo_empty_flow_test.dart|模拟系统通道禁用、跳转、恢复授权、再次禁用，保存后有提示且记录和提醒配置落库。未验真实系统发通知。|
|CC-0224|data_center/weight_trend_chart_test.dart|点击、拖动后图表边界不变。|
|CC-0233|data_center/habit_calendar_today_test.dart|270 和 320 逻辑像素、双倍字号下双向拖动，表头日期同步。|
|CC-0235|agent/habit_tools_test.dart|空库、命中、未命中分开，未命中提供查看全部入口。|
|CC-0251|data_center/expiry_category_manage_test.dart|混合台账搜索无匹配，展示对应提示并能清除筛选。|
|CC-0252|data_center/module_state_actions_test.dart、chat/record_quick_actions_test.dart|确认说明恢复入口，已处理筛选可进入详情恢复。|
|CC-0253|data_center/module_state_actions_test.dart|先暂停、标记处理、恢复管理后暂停仍保留，恢复提醒按钮可见。正常分支仍提示纳入提醒。|
|CC-0282|data_center/ledger_form_test.dart、data_center/expiry_category_manage_test.dart、data_center/todo_empty_flow_test.dart、data_center/schedule_module_flow_test.dart、settings/data_group_clear_test.dart|原有空候选短路有效，四类无图保存的清理日志读取均为 0，保留有引用的共享图片。|
|CC-0314|local_agent/local_agent_test.dart|空日期、非法日期、未来日期错误各异，今天可生成预览。|

## 对话、附件与本地模型

|编号|实现与专项验证|
|---|---|
|CC-0007|chat_state.dart 的 MessageUpdate 和 chat_controller.dart 复用单条位置与历史。history_cost_test.dart 的 100、500、2000 条历史各 1000 次更新，首次 870、33、137 微秒，后续零历史读取、无超过 16 毫秒的单次操作。只测状态更新，未测屏幕渲染帧。|
|CC-0045|attachment_album_page.dart 改走图片异步错误占位。attachment_album_test.dart 40 项冷缓存失败滚动，existsSync 次数为 0，错误图标可见。|
|CC-0068|sse_parser.dart、dio_llm_client.dart 增加可配置的单帧和整次响应上限，默认分别 1 和 8 Mi 个 UTF-16 码元。sse_parser_test.dart、dio_llm_client_test.dart 验证未闭合帧及连接释放。超限映射为可重试错误，保留用户消息。|
|CC-0135|AttachmentText.kt 流式严检，无 BOM UTF-8 直接改名，其他转写，attachment_payload.dart 只保留安全前缀。三种编码各近 19 MiB，转写摘要全部相符，JVM 堆采样峰值 15.86、16.38、16.38 MB，包含测试进程本身。attachment_payload_test.dart 覆盖代理对和原长。|
|CC-0137|ModelFiles.kt 保留完整 SHA-256 校验，两个大权重并读，runtime.dart 反馈进度。LocalModelsTest.kt 双 64 MiB 合成权重，冷校验 61200 微秒、热 31 微秒，模拟首字 61220 和 34 微秒。损坏拦截通过。未测实际推理首字。|
|CC-0138|LocalModels.kt 独立只读队列，ModelFiles.kt 同步元数据快照。LocalModelsTest.kt 在校验替身被阻塞时，状态及空间合计 4311 微秒，未完成、校验完成、删除的状态一致。|
|CC-0140|LocalModels.kt、runtime.dart、local_assistant_page.dart 按请求反馈传输、摘要、自检及完成。local_models_entry_test.dart 延迟分阶段验证，仅传输可暂停。|
|CC-0158|chat_controller.dart 与 device_chat.dart 在前台复用向量，后台、模型、授权和记录变化失效。device_chat_test.dart 50 条授权记录两轮、后台重建、撤权回归通过。|
|CC-0160|device_chat.dart 说明语义回退原因，提示模型设置位置并保留匹配结果。device_chat_test.dart 语义故障、正常检索场景通过。|
|CC-0313|execution_ledger.dart 按作用域、工具、业务键分组。history_cost_test.dart 在 100、10000、100000 条下各 50 次复述耗时 1344、109、151 微秒，确认单和消息别名指向相同记录。tool_executor_test.dart 重试幂等通过。|
|CC-0316|retrieval.dart 按标识索引再复核版本和授权。history_cost_test.dart 40 条仅 40 次记录读取，撤权和修订后只看前 5 个候选即取齐 3 项。|

另用 MessageBubble 和反向 ListView 进行调试模式组件测试。100、500、2,000 条历史下各采集 60 次更新，首字渲染分别用时 93.630、63.001、15.156 毫秒，超过 16 毫秒的更新分别有 47、14、0 次。测试受预热和并发影响，不能据此推断真机掉帧率。模型首字采用合成权重和模拟推理，尚无真实模型首字实测。

## 启动与提醒

下表的读取次数只统计业务正文，不含版本标记和维护检查。使用合成任务和模拟原生接口，未测真机唤醒与耗电。

|编号|用例及结果|
|---|---|
|CC-0004|startup_test.dart 用虚拟时钟延迟三秒，首帧已显示首页，通知超时后仍返回一次。通知初始化进行中合并请求。|
|CC-0042|startup_test.dart 使用真实临时目录和模拟偏好，固定字段检查通过，记录目录、回滚、存储、主题、首帧、通知耗时，不输出路径或正文。首帧和通知采用组件宿主，虚拟时间不代表设备实测耗时。|
|CC-0022|reminder_batch_test.dart 100、500、2000 条日程均读取一次业务正文，排程调用 100、500、2000 次，用时 65、121、337 毫秒。调用原生接口前后均复核版本。|
|CC-0132|RingChangesTest 的 JVM 测试通过，离屏无回调、恢复立刻获取最新状态、最后一条结束获取空值。RingActivity 收到空值后退出，移除 400 毫秒轮询，保留服务的超时停止机制。|
|CC-0208|reminder_batch_test.dart 10、100、1000 条任务修改最后一条标题，含写前加载和写后同步共读两次，分别 3、7、56 毫秒。每次只核对一条，不重复排程。|
|CC-0209|startup_test.dart 一次事件向对话和导航各回放一次，todo_deep_link_test.dart 退出详情重挂仍在首页，notify_cold_start_test.dart 通过。|
|CC-0296|review_work_test.dart 通过 Workmanager 平台替身记录，建议关闭只撤建议定时任务，跟进单独保留且只派发跟进，撤销最后一条跟进后停止。|
|CC-0321|reminder_preview_test.dart 通过有效期内、三分钟边界、过期、发布中、已尝试的状态判断。|
|CC-0325|reminder_batch_test.dart 合成 100、1000、10000 条任务，单条恢复 8、14、141 毫秒，批量 31、205、1724 毫秒，各读一次业务正文。老库使用真实临时文件补版本，另一实例改期后拒绝旧任务。冷读仍需解码整库，版本稳定才复用索引。|

## 回归与工作簿检查

- `flutter test --no-pub --reporter expanded --concurrency 5` 全量 5,103 项通过。回归中调整了窄屏补卡按钮滚动和启动测试的虚拟时钟推进，修正后全量重跑。
- Android 离线执行 `:app:testDebugUnitTest`，9 个测试类共 27 项通过，无失败、错误或跳过。
- `dart analyze lib test` 有 129 条信息级提示，无错误、警告。`git diff --check` 通过。
- 逐格对比四个工作表，仅优化清单 V 列 63 个空白值变为已完成，性能 35 项、体验 28 项。保留全部 194 个公式，三张 Excel 表的名称及范围一致。写回后文件与校验副本逐字节一致。

## 真机待验

- CC-0198 在同一台 Android 真机上固定长文本、字号、速度和屏幕刷新率，录制新旧两版滚动过程，核对单次播放只排版一次并比较逐帧耗时。
- CC-0309 在同一台 Android 真机上对密集和稀疏两组数据分别运行新旧版本，比较冲突成员覆盖、单次查询耗时和进程峰值内存。分开进程采样，避免前一组的峰值干扰后一组。
