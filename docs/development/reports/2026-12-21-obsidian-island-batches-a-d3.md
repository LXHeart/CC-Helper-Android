# 曜石灵岛 · 批次 A / B / C / D1–D3 / E1–E2 / F1–F2 交付记录

2026-12-21 · 0.2.0+17 · 原文件名保留到 D3。内容索引按 A–B 基线与分页、C1–C2 对话与附件、D1–D3 物品与待办及日程、E1–E2 规划与任务、F1–F2 账本与笔记排列。最新结果见[修复与真机复验](2026-12-21-obsidian-island-final.md)。

## A / B · 时区与共享分页

- 原型键与入口：`settings` 列表项、八类模块列表分页（`data_center/module_list_page`）、`settings/record_list_page`。
- 用户动作：修 A 批三个受时区与滚动定位影响的用例；B 批把每页行数做成 1–100、默认 10，八类模块共用 `dc-pager` / `dc-page-prev` / `dc-page-next` / `dc-list-count`。
- 字段与兼容：`RecordListSettings` 只影响展示，不改任何业务记录；旧数据缺键按默认 10 行、分页开关沿用原状。
- 证据：`test/data_center/record_list_paging_test.dart` 与各模块列表用例通过；`flutter analyze --no-pub` 干净。

## C1 / C2 · 对话确认与附件

- 原型键与入口：`chat`、`composer`、`attachment`。
- 用户动作：语音消息默认收起，长按 0.5 秒出现「转文字」；对话里 `todo.add` 先弹确认再写入；相机结果先进预览（`camera-preview-use` / `camera-preview-retake` / `camera-preview-cancel`）。
- 字段与兼容：转发文字不覆盖原语音附件；预览取消不产生附件引用；确认取消不落库。
- 证据：`test/chat/*`、`test/agent/confirm_gate_bypass_test.dart` 与附件用例通过。

## D1 · 物品分类迁移

- 原型键与入口：`items-categories` / `items-category-add` / `items-category-edit` / `items-category-delete-confirm`。
- 用户动作：分类内新增、改名、删除前指定迁入目标；`deleteCategoryAtomic` 先重读来源与目标再整次提交，迁移失败回滚原分类与原物品。
- 字段与兼容：物品 `categoryId` 只允许指向现存分类；锁定分类 ID，不改历史记录 ID。
- 证据：`test/data_center/category_migration_test.dart` 4 例通过。

## D2 · 待办

- 原型键与入口：`todo-list` / `todo-empty` / `todo-detail` / `todo-add` / `todo-edit`。
- 用户动作：行内勾选再撤销、空态新增无截止待办、详情连点完成只生成一条后继、编辑清空预估时长并把提醒改到自定义时刻。
- 代码修正：`reminder_commander` 让「撤销完成」后的提醒按新计划重排（`consumed` / `skipped` 仍不复活）；`module_detail_page` 的完成 / 取消完成加 `_busy` 重入保护。
- 字段与兼容：预估时长 5–480、步进 5，`null` 保持「未填」；撤销窗口沿用存储的 15 秒。
- 证据：`test/data_center` 210 例、`test/notify` 445 例通过。

## D3 · 日程

- 原型键与入口：`schedule-list` / `schedule-empty` / `schedule-detail` / `schedule-add` / `schedule-edit`。
- 用户动作：今日范围同时收前夜跨入的日程与当日重复实例（各一行）；空态新增全天日程；详情看地点、备注、起止与关联待办；23:30 到次日 00:30 落库；只有开始时刻加预估，改显式结束后按结束优先。
- 代码修正：`agent/schedule_rules.dart` 新增 `scheduleDurationMinutesOf` / `scheduleDayBlocksOf` / `scheduleOccursOnDate`，作为「当日占用」唯一纯口径；`today/today_items.dart` 的时间轴与今天范围改用同一口径（全天 / 非法 / 缺时长仍归「未排入」）。`core_logic/ritual/daily_ritual_logic.dart` 保持原投影（core_logic 不反向依赖 agent），复盘按发生日归属，跨午夜补算留在今天页。
- 字段与兼容：重复事件忽略 `endDate`；非重复同日倒置整次拒绝；地点、备注、提醒、图片、`linkedTodoId` 编辑后保留。
- 证据：`test/today/schedule_day_blocks_test.dart`（时长 7 例 + 当日块 8 例 + 时间轴 3 例）、`test/agent/schedule_command_fields_test.dart`（5 例）、`test/data_center/schedule_module_flow_test.dart`（2 例）、`test/today` 与 `test/core_logic/ritual`、`test/agent/daily_ritual_test.dart` 合计 249 例通过。
- 未测：平台时间选择器在测试环境里文本框输入不提交，表单时刻交互与系统相机、权限、厂商输入法留到 J 的设备验收。

## E1 · 日常安排、每日规划与晚间复盘

- 原型键与入口：`today` / `today-empty` / `plan` / `plan-edit` / `plan-review`。
- 用户动作：
  - 今日页五源同日各一条时，五个 section 都在，小节标题右侧给计数（待办 2 项、日程 1 项、物品 1 件、习惯 1 项）；从卡片进详情再返回；完成一项后计数 2 → 1，该行消失。
  - 五源都读成功且都为空时只出一张「今天暂无安排」卡，下面跟「新增待办 / 新增日程」两个入口；逐段的「今天没有…」不再重复。新增后返回，今天页自己重新查询即可见。
  - 某个来源读失败（如睡眠）时，该 section 显示「睡眠读取失败」并带自己的「重试」，成功来源照常，不谎称没有记录。
  - 规划区先给预览：默认窗口 08:00–22:00、推荐项默认勾选 30 分钟，改 45 分钟后预览为 09:00–09:45；保存前日程数量不变，保存后新增一段并带 `linkedTodoId`。
  - 手工把开始时刻改到与上一行重叠 → 出冲突说明并禁用保存；改回合法值可保存。
  - 晚间复盘只对 B 点「明天继续」、对 C 点「查看」；重开页面只有 B 的日期变了。
- 代码：
  - 新增 `core_logic/ritual/plan_placement.dart`：占用裁剪 → 排序 → 合并 → 游标安放，缺口给 `missingMinutes`；`planRowConflictText` 逐行校验开始早于结束、窗口内、与占用相交、与相邻行重叠。
  - `agent/commands/schedule_commands.dart` 新增 `PlanScheduleEntry` 与 `addPlanBatch`：一次 `store.mutate` 写全批，幂等键 `linkedTodoId + startDate`（命中计入 `skipped`），`end == 1440` 落成次日 00:00，`source: 'plan'`。
  - `agent/daily_ritual.dart` 新增 `planDay` / `saveDayPlan`：保存前按 id 现读，选中项已完成或被删 → `ritual_item_changed`，一件都不写；`dc_writes` 给该码补人类文案。
  - `today/daily_plan_page.dart` 规划区：窗口两钮、每件分钟数、可编辑开始时刻、时段预览、冲突说明、未安放说明、生成日程；晚间每条补「查看」（只导航，不改日期）。
  - `today/today_page.dart`：小节计数（`today-count-<section>`）、空态卡（`today-empty`）与底部两个新增入口（`today-add-todo` / `today-add-schedule`）；空态只在模块分组下出现，按日期分组仍保留原来的逐日空文案。
- 字段与兼容：分钟数缺省 30，用户改动只影响本次草稿；草稿仍走既有 `DailyPlanStore`；`addPlanBatch` 不改变既有 `add` 的入参语义；`linkedTodoId` 沿用 D3 的保留约定。
- 证据：`test/core_logic/plan_placement_test.dart`（7 例）、`test/agent/daily_plan_save_test.dart`（3 例：45 分钟安放与零写入、幂等 `skipped`、`ritual_item_changed` 不写）、`test/today/daily_plan_page_test.dart`（23 例，含预览 / 冲突拦截 / 晚间查看）、`test/today/today_five_sources_test.dart`（3 例，五源计数 / 空态新增 / 睡眠失败）；`test/today` + `test/core_logic/ritual` + `test/agent/daily_ritual_test.dart` 合计 275 例通过，`flutter analyze --no-pub` 干净，`check_tokens` / `check_contrast` / `scan_bare_colors` / `check_android_design_spec.mjs` / `git diff --check` 全过。
- 未测：平台时间 / 日期选择器在测试环境里文本框输入不提交，规划窗口改成 09:00–11:00、表单日期与时刻交互留到 J 的设备验收；跨午夜与倒置时刻由命令层用例覆盖。

## E2 · 定时任务

- 原型键与入口：`tasks` / `task-edit`。
- 用户动作：
  - 暂停期间错过触发时，先只读预览。选择补跑后恢复会补一次，选择跳过后恢复会启用并保留错过计数。取消或系统返回均保持暂停。
  - 手动执行写盘失败：行与提示直接写原因（`自动建待办失败：数据没写进去，可以再试一次。`），不露 `save_failed` 这类内部码。
  - 删除走强确认（标题「删除这条定时任务？」并说明历史结果随任务删除）；取消后任务仍在、盘上不变。
  - 编辑「到点建日程」：保存前给落点预览（执行日 / 开始 / 30 分钟 / 跨午夜次日结束），保存写版本 2 + 正文；23:45 的执行落当天 23:45–次日 00:15，正文进备注、地点保留。
- 代码：
  - `core_logic/scheduled_task/scheduled_task.dart` 新增动作版本键与 `2` 档、`scheduledTaskScheduleSpanOf`（开始 + 30 分钟，跨日则次日）；缺版本的旧记录仍按原 `startTime` / `endTime` 解释。
  - `agent/commands/scheduled_task_commands.dart` 的 `create_schedule` 先看版本：2 档只校验标题与正文（≤200），不再要求起止；旧档维持原校验。
  - `notify/scheduled_task_engine.dart` 新语义以该次触发时刻为开始、固定 30 分钟，正文写 `note`，告知文案为「日期 起–止 · 地点 · 正文」。
  - `agent/tools/scheduled_task_tools.dart` 的 `scheduled_task.add` 写 `version: 2`，`create_schedule` 不再收 `startTime` / `endTime`；失败原因做复合翻译，界面不露内部码。
  - `today/scheduled_task_center_page.dart` 编辑框新增日程标题 / 正文与落点预览；保存校验标题必填并写版本 2。
- 字段与兼容：版本键只认 null 与 2，其它值整次拒绝；旧记录读侧不变；新动作不写 `startTime` / `endTime`，正文与地点沿用日程的 200 / 100 码点上限。
- 证据：`test/today/scheduled_task_center_page_test.dart`（2 例：恢复补跑 / 失败文案 / 删除取消；落点预览 + 23:45 跨日）、`test/agent/scheduled_task_tools_test.dart` T19（2 例）、`test/notify/scheduled_task_engine_test.dart` E5b；`test/core_logic/scheduled_task` + 上述三份 + `test/storage/scheduled_task_store_test.dart` + `test/chat/scheduled_task_hooks_test.dart` + `test/today` 合计 356 例通过，`flutter analyze --no-pub` 干净。
- 未测：五种周期 × 三种动作的真机通知与系统权限留到 J；平台时间选择器交互同 E1。

## F1 · 记账、预算与订阅

- 原型键与入口：`budget` / `budget-edit` / `subscription-form` / `subscription-edit` / `ledger-list` / `ledger-empty` / `ledger-detail` / `ledger-add` / `ledger-edit`。
- 用户动作：
  - 登记每周订阅要先给首期扣款日（如 2026-12-01 起每周 12 元）：12 月的 1 / 8 / 15 / 22 / 29 五个到期点各一张账单，同日重扫不新增。
  - 待确认账单点「稍后处理」进「已延后」区，隔天重开仍在；点「恢复」回待确认，重复点只改一次；已确认或已忽略的账单不能延后、也不能恢复。
  - 编辑订阅先看旧金额 → 新金额、周期、下次扣款日；保存只影响之后生成的账单，已生成的待确认 / 已延后账单保留原扣款快照，已入账记录金额和分类不动；暂停后不再生成。
  - 编辑月预算：负数就地提示「预算金额要在 0.01 到 9,999,999.99 之间。」；123.45 按分回读 12345；取消下次修改后仍是原值。
  - 记账列表同月收入 100 / 支出 60：切方向、切分类都同步汇总；当月最后一笔删掉且月份筛选还在时写「这个条件下没有记录」，清除筛选后空库才写「还没有记账」。
  - 详情读金额 / 方向 / 分类 / 日期 / 备注与图片；删除强确认写对象（`支出 · ¥12.00`），取消零变更。
  - 新增输 12.34 并挂一张图 → 落库 1234 分；跨月改金额和日期后两个月的汇总各算各的。
- 代码：
  - `core_logic/ledger/budget.dart` 新增 `budgetIsWeeklyFirstDueDate`、`budgetWeeklyDueDatesInMonth`、`budgetSubscriptionDueDatesInMonth`、`budgetNextSubscriptionDueDate`、`budgetPendingBillIdForDate`（`bill_<订阅>_<应扣日>`），`budgetIsPeriod` 收 `weekly`，`budgetSubscriptionDueDateKey` 对 weekly 返回空串。
  - `storage/envelope.dart`：`Subscription.firstDueDate`（仅 weekly 非空，空值不写盘）；`PendingBill` 增加 `deferred` 与 `isDeferred`，与 `dismissed`（用户明确忽略）语义分开。
  - `storage/storage_service.dart`：归一化校验 weekly 首期日期、接受 `deferred`；账单唯一键从（订阅, 月份）改成（订阅, 应扣日），应扣日为空时退回按月，兼容存量。
  - `agent/commands/ledger_budget_commands.dart`：`addSubscription` 收 `firstDueDate` 并由首期派生月份锚与日号；新增 `updateSubscription`（未传字段保持原值）、`deferBill` / `restoreBill`（私有 `_shiftBill`：已确认 / 已忽略 → `errBillNotPending`，重复操作幂等）；`ensureBillsForMonth` 枚举周订阅全部到期日；新原因码 `errSubscriptionFirstDueDateInvalid`、`errBillNotPending`。
  - `agent/tools/ledger_budget_tools.dart`：周期标签加「每周」，身份标签走「每周 · 首期扣款 YYYY-MM-DD」；`ledger.subscription.add` 收 `weekly` 与 `firstDueDate`（缺首期先追问）；预算 / 订阅查询与简报都带已延后数量。
  - `data_center/ledger_budget_card.dart`：「已延后（N 笔）」区与恢复钮；待确认行多「稍后处理」；订阅行加编辑钮与 `_SubscriptionEditDialog`（预览写旧金额 → 新金额、周期、下次扣款，并说明已生成账单保留原金额）；登记订阅弹层加「每周」与首期日期。
- 顺带修的真实缺陷：`records/record_images.dart` 的移除角标用了未登记令牌 `scrim`，只要记录带图就抛 `ArgumentError`（令牌表里只有 `mask`）；改为 `tokens.mask('mask')`。新增的记账带图用例正是它暴露的入口。
- 周订阅按应扣日区分，月、季、年订阅按订阅与应扣月份保护已生成账单。编辑只影响后续，暂停保留历史。删除前列出待确认、已延后、已忽略的张数，确认后删除这三类，保留已确认账单和账目。
- 证据：`test/agent/ledger_budget_commands_test.dart`（4 例：周订阅五个到期点与重扫、延后恢复与状态不倒退、编辑只影响未来、关闭态原因码）、`test/data_center/ledger_budget_card_test.dart`（新增 4 例：稍后处理与恢复、每周首期、编辑预览与旧账单不变、预算负数 / 123.45 / 取消）、`test/data_center/ledger_form_test.dart`（2 例：12.34 + 带图、编辑保图）、`test/data_center/ledger_summary_list_test.dart`（新增 4 例：收入 100 / 支出 60、空态两分、详情与删除取消、跨月改金额日期）；weekly 成为合法周期后，两处拿 weekly 当非法值的旧用例改成 `daily`。集合回归 863 例通过（`test/data_center` ＋ `test/storage` ＋ 记账各套件），`flutter analyze --no-pub` 干净，`check_tokens` / `check_contrast` / `scan_bare_colors` / `check_android_design_spec.mjs` / `git diff --check` 全过。
- 未测：真机图片选择、相册授权与缩略图解码留 J 的设备验收；对话 / 语音登记订阅走 I 的工具族；导出恢复后的逐项对账在 H 的恢复预览里复核。

## F2 · 笔记、标签与修改记录

- 原型键与入口：`notes-list` / `notes-empty` / `notes-detail` / `notes-add` / `notes-edit` / `notes-tags` / `tag-edit` / `notes-history` / `settings-note-history`。详情页 `data_center/module_detail_page` 多出「修改前的笔记内容」卡（条数 + 「查看操作记录」），记录页 `data_center/note_history_page`，设置行与子页 `settings/note_history_page`。
- 用户动作：
  - 连续把一篇笔记从 A 改成 B 再改成 C：现值为 C，操作记录按新到旧是 B、A；新建不记，内容没改的保存、校验失败、重试、取消都不多记。
  - 追加正文、批量改标签（改名 / 删除）、回填附件摘要都记一条修改前快照；快照里的标签是当时那份，后续改名 / 删除不动旧记录。
  - 删除笔记连带清它的记录，清空笔记模块后旧快照不留在盘上；两篇笔记各按各的条数截取，不按全库合计。
  - 设置 → 数据 → 「笔记操作记录」：默认每篇 10 条，值显示为「N 条」；子页输入 1–1000 的整数，空 / 0 / 1001 / 小数就地提示「请输入 1–1000 的整数。」；下调且会淘汰时先弹确认写明「会淘汰 N 条较早的修改记录」，取消零变更，确认后偏好与历史一起更新。
  - 详情页记录页：每条显示时间（`YYYY-MM-DD HH:mm:ss`）、「修改前内容 · 点开查看全文」；点开显示当时的标题、可滚动全文（最高 240dp）与标签，返回回到原笔记。
- 代码：
  - `storage/envelope.dart`：`NoteHistoryEntry`（`noteId` / `savedAt` / 可空 `title` / `body` / `tags` / `attachmentSummary`，`displayTitle` 读时按当时正文首行现算）、`kNoteHistoryDefaultLimit` 10 与范围 1–1000、`normalizeNoteHistoryEntry`（坏条返回 null，只丢那一条）。
  - `storage/storage_service.dart`：`NotesStore.mutate(fn, {int historyLimit = 10})` 在事务内比对改前 / 改后并头插旧值、一次写回；`pruneHistory(limit)`（无需裁剪不写盘）、`clear()` 一并删键；`NotesReadResult.history`、`_normHistory`（缺键读空、坏条丢弃、孤儿快照丢弃）；导出 `exportBackup` 的 `notes` 键带上 `history`（空历史不写该键，旧数据形状不变）；纯函数 `noteContentChanged` / `trimNoteHistory` / `noteHistoryEvictionCount` / `noteHistoryAfterEdit` / `sortNoteHistoryNewestFirst`。
  - 排序修正：同一毫秒的多条记录原先用不稳定的 `List.sort` 加正文字符串兜底，会把头插的新记录排到后面；改为按 `savedAt` 倒序、同刻保持传入顺序（固定时钟的用例钉住）。
  - `agent/commands/notes_commands.dart`：`NotesCommands(store, {historyLimit})`，7 个写入口（`add` / `append` / `update` / `delete` / `renameTag` / `removeTag` / `appendAttachmentSummary`）统一经 `_mutate` 把设置值带进存储层。
  - `settings/`：`SettingsPrefKeys.noteHistoryLimit = cc_helper.note_history_limit`（轻偏好，不进备份）、`resolveNoteHistoryLimit`、`SettingsState.noteHistoryLimit`、`noteHistoryLimitProvider` / `readNoteHistoryLimit` / `writeNoteHistoryLimit`、`SettingsController.setNoteHistoryLimit`（先写偏好、再裁剪历史，裁剪失败把偏好写回旧值）；`note_history_page.dart` 子页与设置行；`data_center_controller` 的 `notesCommandsProvider` watch 设置值，`chat_controller` 的 `toolServicesProvider` 把 `noteHistoryLimit` 注入对话链，两条链同一口径。
  - `data_center`：`notesHistoryProvider`、详情页「修改前的笔记内容」卡与 `note_history_page.dart` 操作记录页。
- 字段与兼容：旧信封 / 旧备份没有 `history` 键 → 读为空历史，不判损坏；历史只存修改前那一版，不参与检索与出网；偏好不进备份信封，换机后上限回默认 10（历史随笔记信封迁移）。
- 证据：`test/storage/note_history_store_test.dart`（18 例：A/B/C 与固定时钟同毫秒顺序、保留 10 条改 11 次淘汰最旧、上限 1 只留 B 再改 D 只留 C、两篇各自截取、内容相同 / 校验失败 / 重复提交不多记、追加正文 / 改名 / 删标签 / 附件摘要都记、删除与清空清旧快照、旧信封缺键、坏条与孤儿丢弃、派生标题不反写、导出体积与恢复往返、恢复中途失败回滚）；`test/data_center/note_history_page_test.dart`（5 例：详情卡片条数与空态、操作记录展开全文与标签、返回原笔记、长正文可滚动）；`test/settings/note_history_limit_test.dart`（12 例：范围解析、默认值与信号源、保存往返与工具链同帧换值、越界拒绝、下调裁剪与调高不恢复、裁剪失败回滚、行文案、子页校验、保存反馈、淘汰确认与取消）；`test/data_center/notes_f2_flow_test.dart`（3 例：列表过滤与编辑后重排、编辑失败保留输入且成功只多一条快照、长正文与附件摘要与重复标签只留一份）。
- 未测：记录页与子页的大字号 / 窄屏 / 深色逐像素走查（组件测试只锁结构、文案与滚动），真机长历史滚动帧率留 J；对话工具链改笔记所留快照的端到端界面走查（工具链已注入同一上限，存储级用例已覆盖）留 I。

## 下批依赖

F2 收口后，F3 / F4 接在笔记历史与轻偏好链路上：体重、睡眠、习惯的详情与列表按 136 表逐行补测，数据中心索引与恢复预览分别在 H 复核；G 的设置项沿用 F2 的「轻偏好 + 提交前预告 / 失败回滚」口径，I 的工具族复用 `notesCommandsProvider` 注入的设置值。
