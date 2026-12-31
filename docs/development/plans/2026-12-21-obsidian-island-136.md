# 曜石灵岛 · 138 项逐页开发与验收表

[开发计划](2026-12-20-obsidian-island-development-plan.md) · [开发手册](2026-12-21-obsidian-island-development-manual.md)

每行对应一个原型键。代码相对 cc_helper_app/lib，后缀 .dart。测试路径相对 cc_helper_app。自动化结果只覆盖证据列中的操作，设备待 J 表示该项仍需实机补验。工具行开头为注册 ID。早晚报的现行实现与自动化证据见对应行。下方历史 Flutter、设备与性能统计来自早晚报加入前的版本。设备、包摘要和覆盖范围见[修复与真机复验](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/reports/2026-12-21-obsidian-island-final.md)。

上一轮在小米 M2007J1SC（Android 15）上覆盖安装 CC Release。逐个打开 15 个入口，核对物品页两条进入路径，连续右滑照片 6 次。往返物品页 3 次的 21 帧录屏中均可见灵动岛。120 Hz 下菜单往返滑动 4 次，SurfaceFlinger 记录的 288 个连续帧间隔中位数 8.31 ms，P95 为 8.34 ms。Flutter 全量测试 4506 项通过。

本轮原型通过 216 条 DOM 断言，覆盖 138 个键的加载、早晚报设置与冷开读回、对话确认及撤销、旧提议冲突、灵动岛往返节点、附件配额、旧单文件快照恢复。浏览器布局和真机触摸及帧表现仍待复验。

## B · 7 项

| 原型键 | 页面或状态 | 代码 | 操作与预期 | 结果及证据 |
|---|---|---|---|---|
| `delete-confirm` | 删除记录确认 | `data_center/dc_writes` | 左滑一条有图片的记录，核对名称和影响，先系统返回再确认，依次核对无写入和只删除目标 | 自动化通过（`test/data_center/swipe_record_delete_test.dart`：左滑确认名称与影响、系统返回取消零写入、确认后只删目标并清理未引用图片；`test/settings/settings_dialog_behavior_test.dart`：强确认的系统返回、焦点归还和连续执行保护）；设备待 J |
| `validation` | 表单校验错误 | `data_center/module_form_page` | 生产日设未来并添三图，保存定位到日期，提示可读，改正后另两项输入和图片顺序保留 | 自动化通过（`test/data_center/items_flow_test.dart`「validation」：未来生产日保存后定位并聚焦日期，名称、保质期和三张图片顺序均保留，改正后可保存）；设备待 J |
| `settings-hints` | 设置 · 灵动岛提示 | `island/island_hints_page`、`island/island_hints` | 分别设置提前时间，冷启后检查，恢复默认并检验 5 秒轮换 | `test/island/island_hints_test.dart` 通过。真机把待办调至 3 小时并开启日程，冷启核对后恢复默认。两条临时待办轮换显示，删除后今日待办归零 |
| `settings-modules` | 设置 · 模块显示管理 | `island/island_modules_page` | 隐藏前 14 项后仍能进设置，恢复两项拖动排序，冷启验证菜单与管理页一致 | 自动化通过（`test/island/island_modules_page_test.dart`：隐藏全部可选入口后设置仍保留，恢复两项、拖动排序、冷启读回且菜单与管理页顺序一致；`test/island/island_preferences_test.dart`：持久化与旧偏好迁移）；设备待 J |
| `settings-record-list` | 设置 · 列表显示 | `data_center/module_list_page` | 默认 10 行，输入 0、101 和小数拦截，保存 1 和 100 成功，关分页后全部可滚动，八类都生效 | 自动化通过（`test/data_center/record_list_paging_test.dart`：默认 10、0/101/小数拦截、1 和 100 保存、关闭分页后滚到全部 21 条，八类逐一验证同一偏好）；设备待 J |
| `loading` | 列表加载中 | `data_center/data_center_widgets` | 延迟读取再返回错误，先骨架后重试，成功读到零条后才显示空态 | 自动化通过（`test/data_center/loading_retry_flow_test.dart`「loading：延迟骨架 → 失败重试 → 成功零条后才显示空态」）；设备待 J |
| `prototype-confirm` | 确认操作 | `settings/settings_widgets` | 从有影响的设置动作进入，核对对象和后果，返回等同取消，提交期间重复点只执行一次 | 自动化通过（`test/settings/settings_dialog_behavior_test.dart`：对象、后果、系统返回和取消、焦点顺序以及危险执行连点只执行一次；`test/settings/settings_batch10_test.dart`、`test/settings/data_group_clear_test.dart`：真实清空范围与取消零写入）；设备待 J |

## C1 · 3 项

| 原型键 | 页面或状态 | 代码 | 操作与预期 | 结果及证据 |
|---|---|---|---|---|
| `home` | 对话 | `chat/chat_page` | 输入一行后开岛进入设置再返回，草稿保留。发一条需确认的待办，取消后查待办为空，再确认一次只新增一条 | 自动化通过（`test/chat/chat_home_flow_test.dart`：开岛进设置再返回草稿保留；待办取消不落库，再确认只新增一条）；设备待 J |
| `voice-styles` | 极简声纹 | `chat/widgets/message_bubble` | 分别播短语音和长语音，点按切换播放，按满半秒只弹转文字。无音源时保留已有转写 | 自动化通过（`test/chat/voice_styles_test.dart`：短语音点按播放、长按满半秒只转写，长语音可播放、暂停、续播并在完成后回落，无音源保留已有转写）；设备待 J |
| `voice-recording` | 按住发语音 | `chat/voice_hold_tracker` | 499ms 松手仍能打字，500ms 触发一次录音，上滑取消后没有新消息。拒绝麦克风再返回可打字 | 自动化通过（`test/chat/voice_hold_tracker_test.dart`、`test/chat/voice_composer_widget_test.dart`：500ms 前松手不录音、满 500ms 只启动一次、上滑取消不发消息，拒麦克风后仍可打字）；麦克风系统权限、原生录音与触觉反馈设备待 J |

## C2 · 4 项

| 原型键 | 页面或状态 | 代码 | 操作与预期 | 结果及证据 |
|---|---|---|---|---|
| `camera` | 相机拍照 | `chat/attachment_channel` | 已有八图时拍一张，系统取消回八张，成功到九张。满额再点不启动拍摄 | 自动化通过（`test/chat/chat_composer_attachment_test.dart`「八图时取消拍照回八张，成功到九张，满额不再启动相机」）；真实相机、系统取消与设备侧结果汇总待 J |
| `camera-preview` | 拍照后预览 | `chat/widgets/chat_composer`, `chat/widgets/attachment_widgets` | 拍 A 后重拍 B，预览与最终草稿只计 B。取消重拍时保留原候选供用户决定 | 自动化通过（`test/chat/chat_composer_attachment_test.dart`：重拍成功只保留新照片，重拍被系统取消时保留原候选，预览取消不占配额）；真实预览与系统取消待 J |
| `chat-images` | 相册 | `chat/attachment_album_page` | 跨三天依次勾第 3、1、2 张，删中间一张重新编号。部分授权和拒绝后走系统选择器，所有入口合计九张 | 自动化通过（`test/chat/attachment_album_test.dart`：跨三天选 3、1、2 后取消中间项重排且返回顺序正确，拒绝、永久拒绝均可转系统选择器，配额限制生效）；Android 部分授权、真实系统照片选择器与设备侧九张汇总待 J |
| `file` | 选择文件 | `chat/widgets/attachment_composer_parts` | 已有两文档时再选一图、两文档和坏文件，按类型展示成功与失败，移除后配额归还。纯文件可发送 | 自动化通过（`test/chat/chat_composer_attachment_test.dart`：两文档补拍后混合选择成功图、成功文档、坏文件和超配额文档，按类型展示，移除归还配额且只发送 ready 附件）；原生文件选择器、真实坏文件与 SAF 链路待 J |

## D1 · 9 项

| 原型键 | 页面或状态 | 代码 | 操作与预期 | 结果及证据 |
|---|---|---|---|---|
| `items-list` | 物品与保质期 · 列表 | `data_center/module_list_page` | 临期和已处理分别筛选，核对按到期日排序 | 自动化通过（`test/data_center/items_flow_test.dart`「items-list：临期与已处理分别筛选，均按有效到期日升序」）；设备待 J |
| `items-empty` | 物品 · 空态 | `data_center/module_list_page` | 空分类切回全部可找回记录 | 自动化通过（`test/data_center/items_flow_test.dart`「items-empty：空分类显示条件下空态，切回全部分类找回记录」）；设备待 J |
| `items-detail` | 物品与保质期 · 详情 | `data_center/module_detail_page` | 查看到期依据和三张图，缺失一张仍可读日期 | 自动化通过（`test/data_center/items_flow_test.dart`「items-detail：显示到期依据与三张图，缺一张仍可读日期」）；设备待 J |
| `items-add` | 物品与保质期 · 新增 | `data_center/module_form_page` | 输入生产日期和保质期，再试开封日期与期限，核对计算结果 | 自动化通过（`test/data_center/items_flow_test.dart`「items-add：生产组与开封组分别保存并核对有效到期日」）；设备待 J |
| `items-edit` | 物品与保质期 · 编辑 | `data_center/module_form_page` | 改为直填到期日，取消清除冲突字段时原值齐全，确认后只保留适用字段 | 自动化通过（`test/data_center/module_form_s10_4_test.dart`：改为直填时提示将清除的日期组并展示原值，取消零变更，确认后生产组对称清空、直填日期保留）；设备待 J |
| `items-categories` | 管理物品分类 | `data_center/module_list_page` | 进入分类管理，核对每类关联数量，新增后返回原列表，已有筛选仍指向正确分类 | 自动化通过（`test/data_center/expiry_category_manage_test.dart`「items-categories」：每类关联计数正确，新增后返回原分类筛选）；设备待 J |
| `items-category-add` | 新增物品分类 | `data_center/module_list_page` | 分类名为空、只含空白、与已有名称重复时保留输入。新建有效分类后表单可选 | 自动化通过（`test/data_center/expiry_category_manage_test.dart`「新增分类」：空、空白、超长、重名就地拒绝并保留输入，有效分类同步到筛选和表单）；设备待 J |
| `items-category-edit` | 重命名物品分类 | `data_center/module_list_page` | 同类两条物品，改名后两详情与筛选同步，注入保存失败后均回旧值 | 自动化通过（`test/data_center/expiry_category_manage_test.dart`「items-category-edit」：两条物品的详情与筛选同步改名，保存失败保留输入且回读仍是旧名）；设备待 J |
| `items-category-delete-confirm` | 删除物品分类确认 | `data_center/module_list_page` | 非空分类先选迁入目标。提交成功后原分类消失，两条物品迁入目标分类。取消、系统返回或提交失败时保留原分类和两条物品原归属。 | `test/data_center/expiry_category_manage_test.dart` 核对选择、确认和取消。`test/data_center/category_migration_test.dart` 注入存储写入失败，核对磁盘内容和两条物品归属保持原样，解除故障后重试一并迁入。设备待 J。 |

## D2 · 5 项

| 原型键 | 页面或状态 | 代码 | 操作与预期 | 结果及证据 |
|---|---|---|---|---|
| `todo-list` | 待办事项 · 列表 | `data_center/module_list_page` | 筛选未完成，行内完成再撤销，核对提醒恢复 | 自动化通过（`test/data_center/todo_list_undo_restore_test.dart`：行内勾选 → 桥撤；详情取消完成 → 同目标重排）；视觉与设备待 J |
| `todo-empty` | 待办 · 空态 | `data_center/module_list_page`, `data_center/data_center_controller` | 从零条新增无截止待办，回列表能查到 | `test/data_center/todo_empty_flow_test.dart` 从空态只填标题，返回后切到未定日期找到该条。 |
| `todo-detail` | 待办事项 · 详情 | `data_center/module_detail_page` | 核对截止、重复、提醒声音、预估和图片，连点完成仅生成一次后继 | 自动化通过（`test/data_center/todo_detail_complete_once_test.dart`：连点完成只生成一条后继、提示不被 already_done 覆盖；连点取消完成只回退一次）；字段视觉与设备待 J |
| `todo-add` | 待办事项 · 新增 | `data_center/module_form_page` | 分别测试未填、5、7、480、485 分钟，按正式表单规则校验 | 自动化通过（`test/data_center/module_form_s10_4_test.dart` 组「D2 · todo 预估时长」：0/7/485 就地拒绝且不落库，空/5/480 保存） |
| `todo-edit` | 待办事项 · 编辑 | `data_center/module_form_page` | 清空预计时长并改提醒到自定义时刻，旧闹钟撤销，重开时长为空 | 自动化通过（`test/data_center/todo_edit_flow_test.dart`：清空时长 + 真实选择器改自定义时刻 → 落库；重开为空；缺日期/时刻就地拒绝。旧闹钟撤销由 `test/notify/reminder_engine_test.dart`「改提醒到自定义时刻：旧目标被替换」覆盖，同一闹钟 ID 重排覆盖旧目标） |

## D3 · 5 项

| 原型键 | 页面或状态 | 代码 | 操作与预期 | 结果及证据 |
|---|---|---|---|---|
| `schedule-list` | 日程安排 · 列表 | `data_center/module_list_page`, `data_center/data_center_controller` | 选择今日筛选，前夜跨入日程和当日重复实例各出现一次 | `test/data_center/schedule_module_flow_test.dart` 点击今天、含今天的七天及地点，检验跨夜场次。`test/today/schedule_day_blocks_test.dart` 单独核对跨入与重复实例。 |
| `schedule-empty` | 日程 · 空态 | `data_center/module_list_page` | 无日程时新增全天记录，返回能查到 | 自动化通过（`test/data_center/schedule_module_flow_test.dart`：空态「新增日程」→ 只填标题 → 列表可见、库里 `startTime` 为 null） |
| `schedule-detail` | 日程安排 · 详情 | `data_center/module_detail_page` | 显示关联待办、地点、提醒、起止与图片，打开关联后返回原日程 | 自动化通过（同一文件：详情显示地点、备注、`09:00–10:30` 与「查看关联待办」入口；`linkedTodoId` 保留另有命令层用例）；图片区与设备待 J |
| `schedule-add` | 日程安排 · 新增 | `data_center/module_form_page` | 创建 23:30 到次日 00:30 的日程，拒绝同日倒置时刻 | 自动化通过（`test/agent/schedule_command_fields_test.dart`：23:30 → 次日 00:30 落库，当日 30 分钟、次日 30 分钟；同日倒置 `errScheduleEndBeforeStart` 整次拒绝、不写库）；表单时刻控件无法在测试环境提交输入 → 设备待 J |
| `schedule-edit` | 日程安排 · 编辑 | `data_center/module_form_page` | 仅开始时刻加 45 分钟，改成显式结束后按结束优先，关联仍在 | 自动化通过（同一文件：只有开始 + 45 分钟 → 45 分钟块；改显式结束 → 30 分钟块，预算与 `linkedTodoId` 保留；地点/备注/提醒/图片保留另一用例）；表单控件与设备待 J |

时长与占用口径的六行输入（同日 09:00–10:00 占 60、只有 23:30 预估 90 → 当日 30 次日 60、
只有 10:00 无预估 → 可显示但不计时长、全天两日 → 每日 1440、每周重复跨午夜 → 次日早晨
不漏且只计一场、到次日 00:00 → 次日为零）由 `scheduleDurationMinutesOf` 与
`scheduleDayBlocksOf` 直接覆盖，用例见 `test/today/schedule_day_blocks_test.dart`。

## E1 · 5 项

| 原型键 | 页面或状态 | 代码 | 操作与预期 | 结果及证据 |
|---|---|---|---|---|
| `today` | 日常安排 | `today/today_page` | 同日各准备一条待办、日程、到期物品、习惯及昨夜睡眠，从卡片进详情再返回，完成一项后计数同步 | 自动化通过（`test/today/today_five_sources_test.dart`「五源同日各一条」：五段齐全、小节计数 2 项 / 1 项 / 1 件 / 1 项、卡片进详情返回、完成一项后计数 2 → 1）；视觉与设备待 J |
| `today-empty` | 日常安排 · 空态 | `today/today_items` | 五个来源成功读空后从空态新增待办，返回可见。让睡眠读取失败后展示来源异常 | 自动化通过（同一文件：五源读空只出「今天暂无安排」一张卡 + 「新增待办 / 新增日程」两入口、逐段空文案不再重复；点新增进表单、返回重新查询即可见；睡眠读失败显示「睡眠读取失败」与该来源自带的重试） |
| `plan` | 每日规划 | `today/daily_plan_page`, `agent/daily_ritual` | 设置 09:00–11:00，已有 09:30–10:00 日程，选择 45 分钟待办，生成 10:00–10:45，未确认前日程数量不变 | `test/today/daily_plan_page_test.dart` 读取 09:00–11:00 设置，避开 09:30–10:00 会议，45 分钟排到 10:00–10:45。预览不写日程，四件待办可逐件确认提醒。 |
| `plan-edit` | 编辑规划草稿 | `today/daily_plan_page`, `agent/commands/schedule_commands`, `storage/daily_plan_store` | 把开始改到 09:45 应拦截。改正后由另一入口完成待办，再保存应保留草稿并提示状态变化 | `test/today/daily_plan_page_test.dart` 覆盖草稿重开、改结束后保存 7 分钟、无效时刻、1 和 481 分钟、临时会议、待办完成与跨日。冲突时整批零新增，保留编辑行。 |
| `plan-review` | 晚间复盘 | `today/daily_plan_page` | 完成 A，未完成 B、C。只点 B 明天继续，C 点查看，重开后核对只有 B 的日期变更 | 自动化通过（同一文件「晚间复盘：只点 B 明天继续、C 查看」：A 已完成不进清单、B 顺延到明天且 `postponeCount` +1、C 查看进详情后日期与顺延数不变、重开只有 B 变更） |

## E2 · 2 项

| 原型键 | 页面或状态 | 代码 | 操作与预期 | 结果及证据 |
|---|---|---|---|---|
| `tasks` | 定时任务中心 | `today/scheduled_task_center_page`, `notify/scheduled_task_engine` | 暂停一项越过触发点，恢复预览后分别走补跑和跳过。手动运行失败展示原因，删除取消后仍可查 | `test/settings/scheduled_task_entry_test.dart` 补跑一次、跳过零通知、取消与系统返回均保持暂停。`test/today/scheduled_task_center_page_test.dart` 覆盖写入失败和删除取消。真机手动建日程后告知通知未发，任务已暂停。 |
| `task-edit` | 编辑定时任务 | `today/scheduled_task_center_page`, `notify/scheduled_task_engine` | 五种周期分别配置三种动作，验证下一次执行。创建日程选 23:45，检查当天开始、次日 00:15 结束和正文备注 | `test/today/scheduled_task_center_page_test.dart` 逐组新增，检查下一执行点、引擎结果、待办与日程数及备注，见收尾报告 15 组记录。另测 23:45 跨日。`test/notify/scheduled_task_engine_test.dart` 覆盖旧记录。系统通知送达待 J。 |

## F1 · 9 项

| 原型键 | 页面或状态 | 代码 | 操作与预期 | 结果及证据 |
|---|---|---|---|---|
| `ledger-list` | 收支明细 · 列表 | `data_center/module_list_page` | 同月收入 100 支出 60，按方向分类筛选并核对汇总 | 自动化通过（`test/data_center/ledger_summary_list_test.dart`「同月收入 100 支出 60：方向与分类筛选后汇总同步」：全部月份收入 ¥100.00 / 支出 ¥60.00 / 结余 ¥40.00；选 2026年12月后两条、切支出只剩 1 条且收入归零，再切餐饮分类范围写明「2026年12月 · 支出 · 餐饮」；切收入无结果 → 这个条件下没有记录） |
| `ledger-empty` | 记账 · 空态 | `data_center/module_list_page` | 切到无账目的月份，区分无记录和筛选无结果 | 自动化通过（同一文件「当月最后一笔删掉：筛选无结果，清除后才是空库」：选 2026年11月 有 1 笔；删掉后月份筛选仍在 → 这个条件下没有记录 ＋「可以清除筛选；用右上角「新增」也随时能记。」；清除筛选后空库文案换成「还没有记账」＋「可以手动新增；无需密钥或网络。」） |
| `ledger-detail` | 收支明细 · 详情 | `data_center/module_detail_page` | 核对金额方向、分类、备注及图片，删除取消后余额不变 | 自动化通过（同一文件「详情读全字段与图片；删除取消后汇总不变，确认后这笔消失」：详情标题「支出 · ¥12.00」，金额 / 方向 / 分类 / 日期 / 备注五行齐全，餐饮与「图片附件（1 / 3 张）」可见；删除强确认标题与范围写对象「支出 · ¥12.00」，取消后盘上仍 1 条、汇总仍 ¥12.00；确认后这笔消失、空态与计数 0 同步） |
| `ledger-add` | 收支明细 · 新增 | `data_center/module_form_page` | 录入 12.34 元支出并选图，存储金额 1234 分，未确认图片识别结果不记账 | 自动化通过（`test/data_center/ledger_form_test.dart`「ledger-add：12.34 元支出带一张图 → 落库 1234 分，图片只作附件」：金额框输 12.34 并挂一张图后保存，`amountCents = 1234`、方向支出、分类餐饮、备注原样，图片落库为 `ri_*.jpg` 单条；产品无读图识别链路，金额只取用户输入，图片仅作附件 —— 该行「未确认识别结果不记账」因此按「不自动记账」成立） |
| `ledger-edit` | 收支明细 · 编辑 | `data_center/module_form_page` | 跨月改金额和日期，两月汇总同步，保留未动图片 | 自动化通过（同一文件「ledger-edit：表单里改金额 30 → 80，旧图仍保留」：从详情进编辑只改金额 → `amountCents = 8000`、日期与既有 `ri_seed_1.jpg` 引用原样；跨月日期由 `ledger_summary_list_test.dart`「跨月改金额与日期：十二月与十一月汇总各算各的」补齐：12 月 23.00 → 挪到 11 月并改成 50.00 后 12 月只剩 ¥3.00、11 月 ¥50.00、全部月份 ¥53.00） |
| `budget` | 预算与订阅 | `data_center/ledger_budget_card`, `data_center/data_center_controller` | 设置预算 100 元，支出 60 元、收入 30 元，核对支出占比 60%。切月后当月单独汇总 | `test/data_center/ledger_budget_card_test.dart` 预算 100 元、支出 60 元、收入 30 元，已用 60%。另测跨月和同月两段自定义预算。API 35 独立测试包读到预算 100 元、支出 50 元。 |
| `budget-edit` | 编辑月预算 | `agent/commands/ledger_budget_commands` | 输入负数提示错误，改为 123.45 保存，按分回读 12345，取消下次修改后仍为原值 | 自动化通过（同一文件「「设置预算」弹层：负数拦截、123.45 存 12345 分、取消保留原值」：输 -5 → 就地「预算金额要在 0.01 到 9,999,999.99 之间。」、弹层不关、盘上仍空；改成 123.45 → `amountCents = 12345`、预算行 ¥123.45；再开改成 200 后取消 → 盘上与行内仍是 12345 / ¥123.45） |
| `subscription-form` | 登记重复订阅 | `data_center/ledger_budget_card`, `agent/ledger_budget_billing` | 新建每周 12 元订阅，生成同月两到期点，先延后第一笔，再恢复并确认两次，仅一笔入账 | `test/agent/ledger_budget_commands_test.dart` 周订阅同月五次到期重扫不重出。`test/data_center/ledger_budget_card_test.dart` 分别测周表单、跨年恢复按原日期入账、同单连点、人工同内容与双入口并发、两张相同内容账单分别入账。工程外另测每周 12 元生成两期，首期延后、恢复、两次确认及整包恢复后重试，账目仍为一条。 |
| `subscription-edit` | 编辑重复订阅 | `data_center/ledger_budget_card`, `agent/commands/ledger_budget_commands`, `storage/storage_service` | 先确认旧账，再把未来金额改成 19 元，下一期取新值，旧账和旧账单引用保持。暂停后核对生成范围 | `test/data_center/ledger_budget_card_test.dart` 实际入账后把 5 日改到 8 日，核对账目 ID 和下月 8 日新账单。`test/agent/ledger_budget_commands_test.dart` 单测未来金额和暂停。工程外串联实际入账 12 元、改为 19 元、暂停、整包恢复并核对原账目 ID。`test/storage/ledger_budget_store_test.dart` 同月撞号原件、冷启、导出回读。 |

## F2 · 9 项

| 原型键 | 页面或状态 | 代码 | 操作与预期 | 结果及证据 |
|---|---|---|---|---|
| `notes-list` | 笔记 · 列表 | `data_center/module_list_page` | 两篇不同标签笔记，按标签过滤，编辑后按更新时间重排 | 自动化通过（`test/data_center/notes_tag_filter_test.dart`「标签 chip 与时间 chip 筛选叠加」：选「购物」两篇购物笔记留下、工作笔记消失，叠「今天」只剩今天的购物单，回「全部时间」上月那篇回来；`test/data_center/notes_f2_flow_test.dart`「notes-list / notes-edit / notes-history…」：两篇不同标签笔记默认按更新时间倒序（后建的乙在上），选「工作」只剩乙，回「全部标签」两篇都在，改甲正文后回列表甲排到乙上面） |
| `notes-empty` | 笔记 · 空态 | `data_center/module_list_page` | 零篇新建首篇，取消后仍为空 | 自动化通过（`test/data_center/data_center_writes_test.dart`「空标题新增 → 列表 / 详情按正文首行显示；改首行标题跟随」：零篇时显示「还没有笔记。」与「新增笔记」；「51 码点标题 → 就地报失败、不落库、输入保留」末尾返回并选「放弃本次修改」后仍是「还没有笔记。」、盘上没有笔记；`test/data_center/note_editor_page_test.dart`「脏稿返回确认且无改动返回直接离开」覆盖无改动直接离开不写盘） |
| `notes-detail` | 笔记 · 详情 | `data_center/module_detail_page` | 展开长正文与附件摘要，进入历史再返回保持原笔记 | 自动化通过（`test/data_center/notes_f2_flow_test.dart`「notes-detail / notes-tags：长正文、附件摘要、重复标签只留一份」：详情正文与入库正文逐字相同（80 行长正文不截断）、附件摘要「小票 42 元」与标签「购物」可见；`test/data_center/note_history_page_test.dart`「点开操作记录：条数、时间、点开看全文、标签；返回回到原笔记」：进「查看操作记录」再返回，`NoteHistoryPage` 消失、原笔记仍是「第三版」） |
| `notes-add` | 笔记 · 新增 | `data_center/module_form_page` | 留空标题并输入正文首行，检查派生标题与持久化字段 | 自动化通过（`test/data_center/data_center_writes_test.dart`「空标题新增 → 列表 / 详情按正文首行显示；改首行标题跟随」：标题留空、正文填「下周三体检\n带好医保卡」保存后列表与详情标题都是「下周三体检」、详情标题字段写「未填（按正文首行显示）」；`test/data_center/notes_f2_flow_test.dart`「notes-edit…」改前标题为 null、快照里 title 也是 null，派生标题不落库） |
| `notes-edit` | 笔记 · 编辑 | `data_center/module_form_page` | 改标题、正文和标签，失败后输入保留，成功只有一条修改前快照 | 自动化通过（`test/data_center/notes_f2_flow_test.dart`「notes-edit：校验失败保留输入、不新增快照；成功只多一条」：51 码点标题就地报「标题最多 50 个字，这条没有写入。」、输入框仍留着 51 个字、库中历史仍 0 条；改标题「新标题」+ 正文「新版正文」+ 标签「工作」保存后三项齐全，历史恰好 1 条且是改前的「初版正文」/ 标题 null / 空标签；`test/data_center/note_editor_page_test.dart`「顶栏保存新建与编辑，失败显示命令层文案并保留输入」核对失败文案与输入保留） |
| `notes-tags` | 管理笔记标签 | `data_center/module_list_page` | 依次选择现有标签和新增标签，重复点同一标签只出现一次，移除后筛选同步 | 自动化通过（`test/data_center/notes_tag_filter_test.dart`「管理标签：改名后 chip 跟随；删除后筛选回落，笔记保留」「编辑页加标签：最多 3 个，第 4 个就地报错；保存后行内显示」「编辑页标签上限跟随设置：设 5 后可连加 5 个，第 6 个报错文案为 5」；`test/data_center/notes_f2_flow_test.dart`「notes-detail / notes-tags…」在编辑页再加一次已有的「购物」→ 就地「已经有这个标签了。」、chip 仍只有一份、落库仍是单标签） |
| `settings-note-history` | 设置 · 笔记操作记录 | `settings/settings_store` | 默认保留十条，修改十一次后最旧快照退出。下调数量按手册验证提示、清理时点与失败恢复 | 自动化通过（`test/storage/note_history_store_test.dart`「默认保留 10 条：连续改 11 次后最旧的一版退出」：第 0 版被淘汰、留第 1 至第 10 版共 10 条；`test/settings/note_history_limit_test.dart`「数据组内有「笔记操作记录」行，值如实显示当前条数」「子页输入校验：空 / 0 / 1001 / 小数都不落盘、就地报错」「下调会淘汰：先列条数，取消零变更；确认后偏好与历史一起更新」「裁剪失败（笔记库读不出）→ 回滚偏好、如实失败」「下调裁剪每篇历史到新上限；调高不恢复已淘汰条目」） |
| `notes-history` | 笔记 · 操作记录 | `data_center/module_detail_page`, `data_center/note_history_page`, `data_center/data_center_controller`, `storage/storage_service` | 连续保存 A、B、C，按新到旧查看 B 和 A 的完整标题、正文、标签。取消下一次编辑不增历史 | 自动化通过（`test/storage/note_history_store_test.dart`「连续写 A→B→C：现值 C，历史 B、A；新建不记历史」「内容相同 / 校验失败 / 重复提交：都不产生多余快照」「同毫秒连续改（固定时钟）：头插的新记录排在前面」；`test/data_center/note_history_page_test.dart`「点开操作记录…」按新到旧展开 B（第二版，标签「日常 · 生鲜」）与 A（第一版，显式标题「购物清单」、标签「日常」）的完整标题 / 正文 / 标签；取消不增历史由 `test/data_center/note_editor_page_test.dart`「脏稿返回确认且无改动返回直接离开」核对）。工程外长笔记整包恢复对账见收尾报告。 |
| `tag-edit` | 重命名笔记标签 | `agent/commands/notes_commands` | 标签被两篇引用，改名同步两篇，重名报错保留原值，删除标签保留正文 | 自动化通过（`test/data_center/notes_tag_filter_test.dart`「管理标签：改名后 chip 跟随；删除后筛选回落，笔记保留」「管理标签改名强确认三态：出现 / 取消（哨兵关弹层无错误、标签不变）/再确认执行」：两篇带「购物」的笔记改名后 chip 与筛选都换新名、笔记正文保留，新名已存在时命令层拒绝且原值不动，删除标签后笔记仍在；`test/storage/note_history_store_test.dart`「追加正文 / 批量改标签 / 删标签 / 附件摘要 都记历史」核对历史快照保留当时的标签副本） |

## F3 · 12 项

| 原型键 | 页面或状态 | 代码 | 操作与预期 | 结果及证据 |
|---|---|---|---|---|
| `weight-list` | 体重记录 · 列表 | `data_center/module_list_page` | 按日期过滤后换单位，核对同一测量值 | 自动化通过（`test/data_center/health_write_flow_test.dart`：近 7 天筛选后切斤，同一条 60000 克显示 120.0 斤，落库克数与录入单位不变）；设备待 J |
| `weight-empty` | 体重 · 空态 | `data_center/module_list_page` | 从无测量值进入新增，返回后趋势只有一个真实点 | 自动化通过（`test/data_center/health_write_flow_test.dart`：空态新增 60 公斤，返回后列表与趋势只有一个真实点）；设备待 J |
| `weight-detail` | 体重记录 · 详情 | `data_center/module_detail_page` | 核对记录日期、显示单位、备注及目标差值 | 自动化通过（`test/data_center/health_f3_flow_test.dart`「体重详情完整呈现日期、显示单位、录入单位、备注和目标差值」）；设备待 J |
| `weight-add` | 体重记录 · 新增 | `data_center/module_form_page` | 输入 60 千克后切换斤，核对同一条为 120 斤 | 自动化通过（`test/data_center/health_write_flow_test.dart`：新增 60 公斤后切斤显示 120.0 斤，落库仍是 60000 克与录入单位 kg）；设备待 J |
| `weight-edit` | 体重记录 · 编辑 | `data_center/module_form_page` | 切单位后只改备注，多次保存核对原始体重无累积舍入 | 自动化通过（`test/data_center/module_form_s10_4_test.dart`：按原录入单位回填，只改备注并重复保存后 67650 克保持不变，无显示舍入累积）；设备待 J |
| `weight-trend` | 体重记录 · 趋势 | `data_center/weight_trend_chart` | 准备间隔三天两条记录，切周期检查日期、纵轴及缺测日 | 自动化通过（`test/data_center/weight_trend_chart_test.dart`：间隔三天两条记录在 7/30/90/全部周期均有两个样本，纵轴覆盖数值，缺测日不补点且不连线）；设备待 J |
| `sleep-list` | 睡眠记录 · 列表 | `data_center/module_list_page` | 按起床日过滤，核对前一晚入睡记录只出现一次 | 自动化通过（`test/data_center/health_write_flow_test.dart`：按起床日筛选近 7 天，只出现 2026-12-21 的跨夜睡眠）；设备待 J |
| `sleep-empty` | 睡眠 · 空态 | `data_center/module_list_page` | 无数据时进入首条录入，取消后无曲线 | 自动化通过（`test/data_center/health_write_flow_test.dart`：空态进入新增后取消，数据仍为空且不画曲线）；设备待 J |
| `sleep-detail` | 睡眠记录 · 详情 | `data_center/module_detail_page` | 核对起床日期、两时刻、时长与备注 | 自动化通过（`test/data_center/health_write_flow_test.dart`：详情显示 23:30–07:00、2026-12-21、7小时30分钟与备注）；设备待 J |
| `sleep-add` | 睡眠记录 · 新增 | `data_center/module_form_page` | 23:30 入睡、07:00 起床，保存后显示 450 分钟 | 自动化通过（`test/data_center/health_write_flow_test.dart`：录入 23:30–07:00 后落库 450 分钟）；设备待 J |
| `sleep-edit` | 睡眠记录 · 编辑 | `data_center/module_form_page` | 改成 29 分钟应拦截，30 和 960 分钟可保存，961 分钟拦截 | 自动化通过（`test/data_center/health_write_flow_test.dart`：29 分钟与 961 分钟被拦截并保留输入，30 与 960 分钟可保存）；设备待 J |
| `sleep-trend` | 睡眠记录 · 趋势 | `data_center/sleep_trend_chart` | 两天有记录、中间缺一天，周期切换核对样本数和平均时长 | 自动化通过（`test/data_center/sleep_trend_chart_test.dart`：两天有记录、中间缺一天，在 7/30/90/全部周期均为两个样本、平均 8 小时，明细不补空点）；设备待 J |

## F4 · 6 项

| 原型键 | 页面或状态 | 代码 | 操作与预期 | 结果及证据 |
|---|---|---|---|---|
| `habits-list` | 习惯打卡 · 列表 | `data_center/module_list_page` | 行内打卡连点，写入未完成时显示旧值，成功后当天仅一条 | 自动化通过（`test/data_center/habit_inline_checkin_test.dart`：写入在途显示旧值且再点不写第二次，成功后当天只记一条，撤销后回算连续天数；写入失败不改行状态）；设备待 J |
| `habits-empty` | 习惯 · 空态 | `data_center/module_list_page` | 从空态新增习惯，当天尚未打卡 | 自动化通过（`test/data_center/habits_f4_flow_test.dart`「habits-empty：空库新增习惯后列表仅一条，当天尚未打卡」）；设备待 J |
| `habits-detail` | 习惯打卡 · 详情 | `data_center/module_detail_page` | 核对连续天数与日历，历史日期只读，撤销今天后回算 | 自动化通过（`test/data_center/detail_footer_and_backfill_test.dart`「历史日历只读，今天可打卡与撤销并按新状态回算连续天数」）；设备待 J |
| `habits-add` | 习惯打卡 · 新增 | `data_center/module_form_page` | 空白名拦截，填有效名称后列表新增一条 | 自动化通过（`test/data_center/habits_f4_flow_test.dart`「habits-add：已有习惯时新增有效名称，列表正好多一条」及空白名校验）；设备待 J |
| `habits-edit` | 习惯打卡 · 编辑 | `data_center/module_form_page` | 改名保留已有打卡日期，取消编辑保留旧名 | 自动化通过（`test/data_center/habits_f4_flow_test.dart`「habits-edit：改名保留已有打卡日期，取消编辑保留旧名」）；设备待 J |
| `data` | 数据中心 | `data_center/data_center_page` | 八类各建一条，核对入口计数，删除一条后返回刷新。单域读取失败允许其余模块继续访问 | `test/data_center/data_center_index_f4_test.dart` 核对八类计数、删除刷新和单域失败。`test/data_center/data_center_test.dart` 点击预算与订阅直达入口。API 35 复查直达与记账底栏两个入口。 |

## G · 20 项

| 原型键 | 页面或状态 | 代码 | 操作与预期 | 结果及证据 |
|---|---|---|---|---|
| `memory` | 设置 · 个人记忆与偏好 | `memory/personal_memory_page` | 从设置进入，核对有效记忆、待确认偏好和摘要入口，新增后返回设置计数更新 | 自动化通过（`test/settings/settings_memory_count_test.dart`：真实存储计数、设置进入新增后返回同步；`test/memory/personal_memory_page_test.dart`：有效记忆 / 待确认偏好 / 周摘要入口与确认门）；真机视觉与设备待 J |
| `memory-list` | 设置 · 全部个人记忆 | `memory/personal_memory_controller` | 新增两项，停用一项，用本地请求替身核对只有启用项进入下一轮上下文 | 自动化通过（`test/memory/personal_memory_store_test.dart`：默认本地、启用项才进 `readEnabled`，停用与忘记即撤出上下文；`test/memory/preference_store_test.dart`：只把确认项注入 `withCurrentPersonalMemory`）；真机待 J |
| `memory-edit` | 设置 · 新增或编辑个人记忆 | `memory/personal_memory_page` | 修改标题、正文与是否用于对话，先取消再保存，冷启读回新值，写失败仍可编辑 | 自动化通过（`test/memory/personal_memory_page_test.dart`「edit keeps data on cancel and save failure, then persists all fields for cold load」「failed save keeps editor and input; existing data remains unchanged」）；真机待 J |
| `preference` | 设置 · 偏好提议 | `memory/preference_controller` | 编辑提议后先拒绝，再确认另一条。仅确认项进入后续请求，重复点击只落一次 | 自动化通过（`test/memory/preference_store_test.dart`「edited then rejected proposal never reaches context; only the confirmed one does」、`confirm` 非 pending 抛 `notPending`、冷却与单一 pending；`personal_memory_page_test.dart`「edit one pending proposal, reject it, then confirm only the second proposal」）；真机待 J |
| `memory-forget` | 设置 · 忘记记忆确认 | `memory/personal_memory_store` | 核对对象后先取消再忘记，重启后检查列表、后续请求及旧摘要引用 | 自动化通过（`test/memory/personal_memory_store_test.dart`「forget removes the record and old context reference while preserving unrelated summary」；`personal_memory_page_test.dart`「create locally, enable, edit, pause, cancel and confirm forgetting」「forgetting or disabling from about-you refreshes and keeps other items」）；真机待 J |
| `settings` | 设置 · 总览 | `settings/settings_page` | 按原型分组，从智能助手到数据分组逐项进入再返回。切换开发文本工具后工具目录同步 | `test/settings/settings_test.dart` 检查智能助手居首。`test/tools/toolbox_converge_test.dart` 检查设置开关及工具搜索。API 35 进入个人记忆，检查全部、使用中、已停用并返回。 |
| `settings-notifications` | 设置 · 通知与规划 | `settings/settings_page` | 单独关闭待办提醒，物品提醒继续有效。跨夜免打扰、系统拒权、恢复授权后重读并核对排程 | 自动化通过（`test/settings/todo_reminder_switch_test.dart`：待办 / 物品开关各管各；`test/settings/todo_switch_alarm_convergence_test.dart`：关即逐条撤旧闹钟、开按计划重建；`test/notify/dnd_window_test.dart`：跨夜窗口与边界；`test/settings/notify_permission_row_test.dart` 与 `test/notify/todo_switch_gate_test.dart`：拒权与重开补投）；真机系统权限与通知待 J |
| `settings-ai` | 设置 · AI 服务 | `settings/ai_service_page` | 使用测试连接替身切换未配置、失败、可用、无图片能力。更换和移除后核对状态，界面和备份均无密钥内容 | 自动化通过（`test/settings/ai_service_controller_test.dart`：未配置 / 通过 / 失败保留旧 key / 取消迟到结果 / 移除回到无密钥；`test/settings/ai_service_page_test.dart`：检查通过只标文字基础连接与操作格式，其余三项仍待验证；`test/settings/data_group_export_test.dart`：导出说明「不含密钥」）；图片能力页面如实显示待验证，真机网络待 J |
| `settings-brand` | 设置 · 头像与图标 | `brand/brand_personalization_page` | 更换本地照片，先同步再单独修改对话图标，返回首页核对两个位置，撤销选图保留旧图 | 自动化通过（`test/brand/brand_personalization_test.dart`：内置图仅预览、取消保留两角色、单独改对话图标、保存失败保留旧外观、取消选图丢弃候选；`test/brand/brand_preferences_test.dart`：冷启读回与写失败回滚）；真机选图与系统级图标刷新待 J |
| `settings-links` | 设置 · 跨域联动 | `settings/cross_domain_links_page` | 开启到期物品联动，出现建议后先拒绝，再确认另一条。待办只增加一条 | 自动化通过（`test/settings/cross_domain_links_flow_test.dart`「settings-links：关闭联动无建议；开启后忽略一条、确认另一条，待办只增一条」）；真机待 J |
| `settings-theme` | 设置 · 显示与语言 | `settings/settings_page` | 跟随系统、浅色、深色依次切换，回到对话草稿仍在。冷启读回，核对可用语言 | 自动化通过（`test/settings/settings_theme_row_test.dart`「三档切换并核对可用语言后，返回对话草稿仍在」「跟随系统：平台亮度双向切换后渲染同步…」，以及取消 / 写失败 / 显式档不随系统切换）；真机待 J |
| `settings-privacy` | 设置 · 关于与数据说明 | `settings/settings_page` | 逐行对照模型文字与图片、语音识别、记录存储和备份范围。版本与构建产物一致 | 自动化通过（`test/settings/settings_batch10_test.dart`：四类出网口径行、本机数据声明点名笔记 / 习惯 / 日程、强确认保留行、导出说明；「关于页版本常量与 pubspec.yaml 保持一致」）；本轮构建 `versionName 0.2.0 / versionCode 17`（aapt）与 `kAppVersion = 0.2.0+17` 一致；真机视觉待 J |
| `settings-health` | 设置 · 健康 | `settings/settings_page` | 从健康设置进入体重、睡眠手动记录，返回后读真实结果，单位切换只改变显示 | 自动化通过（`test/settings/health_settings_flow_test.dart`「健康设置进入真实体重与睡眠记录，切单位只改显示」）；真机待 J |
| `settings-wearables` | OPPO Watch 2 数据接入 | `settings/settings_page` | 检查 OPPO Watch 2 显示未接入，手动记录仍可用，无虚构同步时间和设备读数 | 自动化通过（`test/settings/health_settings_flow_test.dart`「OPPO Watch 2 说明页只展示未接入边界，不造同步或读数」）；真机待 J |
| `memory-summary` | 设置 · 本周记忆摘要 | `memory/weekly_summary_controller` | 生成周摘要，丢弃后检查存储，再保存一次核对周范围。空周展示真实空态 | 自动化通过（`test/memory/weekly_summary_test.dart`：周一归周、全空才空周、失败域不伪造为零；`test/memory/personal_memory_page_test.dart`「weekly summary preview is discarded without writing, then saved for this week only」）；真机待 J |
| `settings-item-reminders` | 物品提醒设置 | `settings/settings_page` | 修改临期阈值和巡检时刻，用刚好到阈值及超一天的记录复核列表与下次提醒 | 自动化通过（`test/settings/settings_test.dart`：巡检默认 3 天、改 7 天落轻偏好、冷加载回读；`test/notify/expiry_check_test.dart`：阈值边界 3 / 4 天、7 天时剩余 4 天入选、超一天排除、频控与跨午夜；`test/settings/data_group_import_test.dart` 阈值落盘往返）；真机时刻选择器待 J |
| `settings-chat` | 对话历史与上下文 | `settings/settings_store` | 变更上下文窗口与候选阈值，构造超过窗口的对话核对下一次请求，历史浏览仍完整 | 自动化通过（`test/chat/chat_multi_session_test.dart`：`cc_helper.chat_context_window` 默认 12 与越界回退、切档后下次组装自然刷新且不改写既有 `contextReport` 与盘上历史；`test/settings/settings_memory_preference_options_test.dart`：候选阈值三档只影响发送上下文）；真机长对话待 J |
| `settings-widgets` | 桌面小组件 | `widgets/widget_preferences` | 修改展示字段，检查已放置实例刷新，第二实例保持其配置，移除后无残留更新 | 自动化部分通过（`test/settings/settings_widget_gallery_entry_test.dart`：11 类入口可进；`test/settings/widget_gallery_page_test.dart`：钉选请求 / 已添加态 / 手动引导；`test/settings/widget_gallery_channel_test.dart`：通道参数与 11 类白名单；`test/widgets/widget_projection_headless_test.dart`：已存主题偏好对 headless 提交生效）；已放置实例刷新、第二实例配置保持与移除后无残留更新需真机，待 J |
| `settings-link-records` | 联动记录 | `settings/cross_domain_links_page` | 查看建议来源与目标，撤销后读取真实结果。目标已被编辑或删除时给出当前状态 | 自动化通过（`test/settings/cross_domain_links_flow_test.dart`「settings-link-records：显示来源、确认时间与目标状态；撤销读取真实结果」：已修改 / 已删除目标分别显示当前状态，撤销后如实写「原待办此前已被删除」）；真机待 J |
| `settings-briefings` | 设置 · 早报与晚报 | `settings/briefing_settings_page`, `settings/briefing_preferences`, `chat/daily_briefings`, `chat/chat_delivery`, `chat/chat_controller`, `chat/widgets/result_card` | 分别调整开关、时间、顺序与周期。保留至少一项。取消零写入，确认一次生效，冷启后撤销。同份设置变动后拦截旧提议与撤销。到时生成 E 款卡片，验周月边界、按天按类型防重和旧卡片读取。 | 自动化覆盖设置读回与冷启撤销、到点生成、按日按早晚类型去重、历史翻页补齐与往期归档快照。见 test/chat/daily_briefings_test.dart 和 test/chat/briefing_render_test.dart。设备待 J。 |

## H · 7 项

| 原型键 | 页面或状态 | 代码 | 操作与预期 | 结果及证据 |
|---|---|---|---|---|
| `settings-data` | 设置 · 数据与备份 | `settings/data_ops` | 从设置进入导出、导入、自动备份和清理，取消选择文件，核对数据条数和最近结果不变 | 自动化通过（`test/settings/data_group_import_test.dart`：导出与导入相邻、入口先说明覆盖并建议先导出、选择文件单飞、取消不写盘、强确认逐键摘要与取消零变更；`test/settings/data_group_export_test.dart`：三通道与失败如实报错；`test/settings/data_group_clear_test.dart`：导出 + 八行模块清空 + 清空全部都在；`test/settings/data_group_auto_backup_test.dart`：设置页单路由）；真机系统文件选择器待 J |
| `settings-clear` | 清空全部数据确认 | `settings/settings_page`, `settings/data_ops`, `records/record_image_cleanup` | 隔离测试库先取消全清，再确认。重启后核对声明范围、历史、缓存和提醒，失败按模块给出结果 | `test/settings/data_group_clear_test.dart` 检查取消、系统返回、确认、持久图与草稿、缓存异常。`test/storage/clear_journal_test.dart` 检查中断恢复。`test/notify/publish_gate_test.dart` 检查清空后旧闹钟。真机系统通知待 J。 |
| `recovery` | 备份恢复前确认 | `settings/data_ops` | 分别选损坏文件、未知版本和合法旧备份，前两者停在读取提示，合法文件进入预览且尚无写入 | 自动化通过（`test/settings/data_group_import_test.dart`：选择器取消不报错不写盘、读取失败显示原因、空串与坏键在强确认前拒绝且可重新选择、强确认逐键列摘要 / 导出时间 / 原始键数、取消后逐键未动；`test/storage/restore_backup_test.dart`：24 键逐键破坏整份拒绝并比对原盘、未知版本与旧包缺键保留原值或注明缺键）；真机系统文件选择器待 J |
| `restore-preview` | 恢复内容预览 | `storage/storage_service` | 预览核对各模块条数，取消后原值仍在。确认后中途故障并重启，核对回滚或恢复后的完整数据集 | 自动化通过（`test/settings/data_group_import_test.dart`：强确认逐键摘要、确认后逐键列结果并刷新任务与对话、保留草稿、提交期间返回不重复写入；`test/storage/restore_backup_test.dart`：24 键预检零写入、恢复按实际条数汇总、冷启动重导仍可恢复、缺键保留原值与显式空数组覆盖语义；`test/agent/cross_domain_backup_test.dart`：联动记录整包往返、已决记录最多 200 条且待确认记录全部保留、坏行与额外字段整包拒绝）；真机冷启待 J |
| `settings-auto-backup` | 自动备份设置 | `settings/auto_backup_controller`, `storage/auto_backup_store` | 变更周期与保留数，造满备份再模拟导出失败，旧成功文件仍可用，重试成功再轮转 | `test/settings/data_group_auto_backup_test.dart` 检查周期和保留数。`test/storage/auto_backup_store_test.dart` 写后读回失败清除新包、旧包原样保留，成功再轮转。 |
| `settings-module-clear` | 按模块清理 | `settings/data_ops`, `records/record_image_cleanup` | 只清待办，检查账目、笔记和共享图片仍存在。取消时数据和通知均不变 | `test/storage/data_clear_module_test.dart` 只清已完成待办。`test/settings/data_group_clear_test.dart` 另测清空物品，保留账目共享图和草稿，覆盖中断、恢复和文件删除失败。真机通知待 J。 |
| `backup-export` | 导出应用备份 | `storage/backup` | 导出到隔离目录，读取 JSON 检查版本、条数、聊天截断和图片引用。取消文件选择不提示已导出 | 自动化通过（`test/settings/data_group_export_test.dart`：三通道、剪贴板 / 系统分享 / SAF 失败都就地报错不假报成功、关闭通道选择不复制不报成功；`test/settings/data_group_auto_backup_test.dart`「确认后实际落盘的 JSON 与手动导出键集完全一致，精确 24 键，截断标记透传」；`test/storage/storage_export_clear_queue_test.dart`：导出排在在途写之后、拿到清空前完整内容、24 键逐键核对、todo 读失败整体失败；`test/storage/chat_history_backup_test.dart`：500 条 / 512 KiB / 单条 50,000 字上限与截断标记、附件白名单、不含密钥；`test/storage/chat_archives_backup_test.dart`：归档缺键与空数组语义、12 条只写最新 10 条、索引与正文冲突处理；`test/agent/cross_domain_backup_test.dart`：联动记录随主信封导出、五种状态往返、清空后导出空数组）；真机 SAF / 分享待 J |

## I · 35 项

| 原型键 | 页面或状态 | 代码 | 操作与预期 | 结果及证据 |
|---|---|---|---|---|
| `tools` | 本地工具箱 | `tools/local_tools_page` | 逐类点开 34 项，核对收藏和最近使用按 ID 返回。禁用开发文本工具后检查搜索、最近与收藏入口 | `test/tools/toolbox_acceptance_test.dart` 从目录打开 34 项，关闭开发工具后从目录、分类、搜索、最近使用和收藏中隐藏，原收藏 ID 保留。`test/tools/toolbox_converge_test.dart` 检查收藏与最近使用。 |
| `tool-0` | 单位换算 | `tools/local_tools_page` | convert · 长度 1 千米得到 1000 米，切温度 0 摄氏度得到 32 华氏度，交换方向再算 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-0 单位：1 千米=1000 米、0 摄氏度=32 华氏度、方向互换」）；真机待 J |
| `tool-1` | 日期间隔 | `tools/local_tools_page` | date · 2024-02-28 到 03-01 相隔 2 天，同日 0 天，检查闰年 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-1 日期间隔：闰年 2 天边界与同日 0 天」）；真机待 J |
| `tool-2` | BMI 与基础代谢 | `tools/local_tools_page` | bmi · 身高 180 厘米、81 千克得到 BMI 25，年龄留空只算 BMI，身高 0 拒绝 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-2 BMI：180cm/81kg=25、年龄留空只算 BMI、身高 0 拒绝」）；真机待 J |
| `tool-3` | 随机选择 | `tools/local_tools_page` | random · 输入仅一行 A 必选 A，空行无候选时提示，重选后只命中候选集 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-3 随机选择：单候选必中、空候选提示、重选只命中候选集」）；真机待 J |
| `tool-4` | 房贷计算器 | `tools/kit_finance_tools_page` | mortgage · 10 万元与 100000 元同年限利率结果一致，切本息和本金核对首期及总利息 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-4 房贷：万元/元等价，本息与本金首期及总利息一致」）；真机待 J |
| `tool-5` | 复利 / 定投计算器 | `tools/kit_finance_tools_page` | invest · 固定年限利率，先正算再用终值反推月供，误差限于显示舍入 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-5 定投：正算后再用终值反推月供，误差只在显示舍入」）；真机待 J |
| `tool-6` | 农历与节气 | `tools/kit_life_tools_page` | lunar · 2024-02-10 核对正月初一，点今天回系统日，越界日期有提示 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-6 农历：2024-02-10 正月初一、今天回系统日、越界提示」）；真机待 J |
| `tool-7` | 亲戚称呼计算器 | `tools/kit_life_tools_page` | kinship · 选择爸爸再选妈妈得到奶奶，退一步恢复爸爸，清空后关系链为空 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-7 亲戚：爸爸→妈妈得奶奶，退一步回爸爸，清空关系链」）；真机待 J |
| `tool-8` | 科学计算器 | `tools/extra/extra_calc_pages` | extra_sci_calc · 2+3×4 得 14，角度模式 sin(30) 得 0.5，错误表达式保留原输入 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-8 科学计算器：优先级、角度制、错误保留输入与历史回填」）；真机待 J |
| `tool-9` | 个税计算器 | `tools/extra/extra_calc_pages` | extra_tax · 年收入低于基本减除额且无其他所得时税额为零，再核对跨档金额及扣除项 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-9 个税：起征点内为零、跨档金额、扣除项与五险一金校验」：月薪 20000 得应税 180000 / 20% / 19080，加五险 2000 与专项 1000 得 144000 / 10% / 11880）；真机待 J |
| `tool-10` | 时间计算器 | `tools/extra/extra_calc_pages` | extra_time_calc · 23:50 加 20 分钟得到次日 00:10，再减 20 分钟回原点 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-10 时间：23:50 加 20 分钟跨日，再减回 23:50」：00:10 减 20 分钟得 23:50、跨天 -1 天）；真机待 J |
| `tool-11` | 数字转中文大写 | `tools/extra/extra_calc_pages` | extra_cn_num · 金额 1001.05 核对壹仟零壹元零伍分，切普通数字模式检查零位 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-11 中文大写：1001.05 财务大写与普通中文数字」：普通模式一千零一点零五，财务三小时拒绝）；真机待 J |
| `tool-12` | 随机密码生成 | `tools/extra/extra_life_pages` | extra_password · 仅选数字长度 12，结果为 12 位数字。取消全部字符集时阻止生成 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-12 密码：仅数字 12 位，取消全部字符集时阻止生成」）；真机待 J |
| `tool-13` | 番茄时钟 | `tools/extra/extra_life_pages` | extra_pomodoro · 短时启动、暂停、继续、重置，离页再进核对计时释放和剩余秒数 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-13 番茄钟：启动、暂停、继续、重置与离页释放计时」：00:25:00 → 24:58 → 暂停不变 → 24:57 → 重置 → 离页 30 分钟无异常再进回 25:00）；真机后台与通知不在本页范围，待 J |
| `tool-14` | 抛硬币 & 掷骰子 | `tools/extra/extra_life_pages` | extra_coin_dice · 掷六面骰十次均在 1 至 6，投硬币后正反总数等于次数，清空归零 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-14 硬币骰子：十次六面骰均在 1–6，统计与清空归零」）；真机待 J |
| `tool-15` | 随机数生成 | `tools/extra/extra_life_pages` | extra_rand_num · 区间 1 至 3 无放回抽 3 个恰好覆盖全集，抽 4 个提示范围不足 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-15 随机数：1–3 无放回抽 3 覆盖全集，抽 4 提示区间不足」）；真机待 J |
| `tool-16` | 手持弹幕 | `tools/extra/extra_display_pages` | extra_barrage · 输入长中文开启横屏全屏，调整速度后系统返回，方向与系统栏恢复 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-16 弹幕：竖屏旋转画布全屏、轻点显隐返回、系统返回不异常」：仅 `RotatedBox` 旋转画布、不调用系统方向 / 系统栏接口、按钮返回与系统返回均回原页；`test/tools/local_tools_extra_test.dart` 弹幕全屏用例）；真机系统栏与方向恢复待 J |
| `tool-17` | 记分牌 | `tools/extra/extra_life_pages` | extra_scoreboard · 两队各加分再撤销一步，只有最后一次改变被撤销，四队时归零逐项检查 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-17 记分牌：只撤销最近一步，四队分别加分与全部归零」：归零可撤销回上一态）；真机待 J |
| `tool-18` | 屏幕尺子 | `tools/extra/extra_display_pages` | extra_ruler · 按实体刻度校准后移动双游标，2.54 厘米对应 1 英寸，旋转后复查 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-18 尺子：厘米英寸互换、微调游标、校准与旋转视口」：数值与 `rulerDistance` 同源、校准 1.2 后按公式缩放、旋转视口距离不变；`test/tools/local_tools_extra_test.dart` 尺子用例）；实体刻度校准需真机，待 J |
| `tool-19` | JSON 格式化 | `tools/kit_dev_tools_page` | jsonfmt · 有效嵌套对象格式化再压缩后值相等，缺右括号时提示并保留原文 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-19 JSON：格式化与压缩等值，缺右括号提示并保留原文」）；真机待 J |
| `tool-20` | Base64 编解码 | `tools/kit_dev_tools_page` | base64 · 中文加换行 UTF-8 编码再解码逐字相同，非法输入不沿用上次结果 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-20 Base64：中文换行往返一致，非法输入不沿用旧结果」）；真机待 J |
| `tool-21` | URL 编解码 | `tools/kit_dev_tools_page` | urlcode · a b+c 按组件编码得到 a%20b%2Bc，解码还原，残缺百分号提示错误 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-21 URL：空格加号编码、解码还原与残缺百分号拦截」：`%ZZ` 报错）；真机待 J |
| `tool-22` | 时间戳转换 | `tools/kit_dev_tools_page` | timestamp · 1700000000 秒和 1700000000000 毫秒对应同一时刻，本地时间反算一致 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-22 时间戳：秒与毫秒同一时刻，本地时间反算一致」，并核对「当前时间戳」回填十位秒值）；真机待 J |
| `tool-23` | Cron 表达式解析 | `tools/kit_dev_tools_page` | cron · 0 9 * * 1 在指定本地时区解析到周一 09:00，字段缺失报错 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-23 Cron：0 9 * * 1 解析为周一 09:00，字段缺失报错」：五次预览均为本地周一 09:00）；真机待 J |
| `tool-24` | 颜色格式转换 | `tools/kit_dev_tools_page` | colorconv · 输入 #FF0000，核对 RGB 为 255、0、0 和红色预览，分量越界拦截 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-24 颜色：HEX 转 RGB/HSL 与预览，分量越界拦截」：预览色 `0xFFFF0000`、`rgb(256,0,0)` 报错且预览清除）；真机待 J |
| `tool-25` | 哈希摘要 | `tools/kit_dev_tools_page` | hash · 文本 abc 选择 SHA256，与标准库同输入摘要比对，切全部核对三行复制 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-25 哈希：abc 的 SHA256 与三种摘要复制一致」：SHA256 与 MD5 / SHA1 标准向量、复制结果等于三行）；真机待 J |
| `tool-26` | UUID 生成器 | `tools/kit_dev_tools_page` | uuid · 生成十个 v4，核对格式、大小写和去连字符，数量 0 与 11 拦截 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-26 UUID：十个去连字符大写 v4 互异，数量 0 与 11 拦截」）；真机待 J |
| `tool-27` | 进制转换 | `tools/kit_dev_tools_page` | radix · 十六进制 FF 得十进制 255 和二进制 11111111，二进制输入 2 提示错误 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-27 进制：FF 得 255 与 11111111，二进制输入 2 提示错误」）；真机待 J |
| `tool-28` | 全角半角转换 | `tools/kit_dev_tools_page` | fullwidth · 全角 Ａ１ 和全角空格转半角再转回，中文字符保留 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-28 全角半角：A1 中 转全角再转回，全角空格与中文保留」）；真机待 J |
| `tool-29` | 文本去重与排序 | `tools/kit_dev_tools_page` | dedupe · 输入 b、A、a、空行，开关忽略大小写与去空行，核对顺序和条数 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-29 去重排序：忽略大小写与保留大小写两种结果及条数」：两种结果与条数、降序反转）；真机待 J |
| `tool-30` | 字数与字符统计 | `tools/kit_dev_tools_page` | charcount · 输入中A，UTF-8 为 4 字节、中文 1 个，再加换行核对行数 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-30 字数：中A 为 2 字符 1 中文 4 字节，换行后行数与字节变化」）；真机待 J |
| `tool-31` | 文本差异对比 | `tools/extra/extra_dev_pages` | extra_text_diff · 两行 A、B 改为 A、C，核对保留 A、新增 C、删除 B，复制报告一致 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-31 文本差异：A/B→A/C 计数正确、标记与复制报告一致」：计数 1/1/1、`= A` / `- B` / `+ C`、剪贴板报告一致、改输入清旧结果）；真机待 J |
| `tool-32` | 盘古之白 | `tools/extra/extra_dev_pages` | extra_pangu · 中文和 ABC 相邻时插入空格，再执行一次无额外空格 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-32 盘古之白：中文ABC 插空格，再执行一次零调整」）；真机待 J |
| `tool-33` | 摩斯电码 | `tools/extra/extra_dev_pages` | extra_morse · SOS 编码为 ... --- ...，反向还原，非法码段显示错误 | 自动化通过（`test/tools/toolbox_acceptance_test.dart`「tool-33 摩斯：SOS 编码、反向解码与非法码组报错」：`..--- .......` 报无法识别 `.......`）；真机待 J |
