# CC Helper Android · 曜石灵岛开发手册

2026-12-21 · 工作区 c024d8d3 加本地改动 · Flutter / Dart / Kotlin · 0.2.0+17

[修订计划与产品规则](2026-12-20-obsidian-island-development-plan.md) · [138 项逐页开发与验收表](2026-12-21-obsidian-island-136.md)

## 1. 接手项目

2026-12-23 更新原型、需求和验收表，待用户确认。确认后按计划第 1.4 节和本手册第 12.3 节开发，批次 J 用单一正式包验收。既有修复范围见[修复与真机复验](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/reports/2026-12-21-obsidian-island-final.md)。下文 A 起为原开发顺序。

### 1.1 如何认定进度

| 证据 | 能写入进度的内容 | 还要补什么 |
|---|---|---|
| 代码定位 | 找到了入口、状态和写入点 | 从首页实际操作，观察持久化结果 |
| 定向测试 | 清楚某条规则在给定样本下成立 | 相邻调用方、历史数据和全量回归 |
| 桌面组件测试 | 验证布局树、事件、提示与模拟存储 | 系统权限、键盘、厂商相机和生命周期 |
| 同版设备验收 | 某构建在指定系统、尺寸和权限下完成了场景 | 记录其他系统缺口和失败复验 |

本轮自动扫描应用 lib 下 273 个 Dart 文件、test 下 318 个 Dart 文件、integration_test 下 9 个 Dart 文件，以及 Android app/src/main 与 app/src/test 中共 71 个 Kotlin、Java 或 XML 文件。合计 671 个文件、292284 行，按文本读取并索引。人工重点核对原计划全文、原型注册及关键行为、工作区差异、入口、状态、写入、恢复路径和失败用例。没有逐行人工审计全部源码，原型脚本提取也没有产生 Android 截图。项目外层历史小程序材料、依赖包和构建缓存不计入本次 Android 范围。

原型路径和摘要见计划首页。内嵌脚本最终注册 138 个键，含 7 项对话、54 项数据中心、3 项系统页面、7 项灵动岛功能、30 项设置、35 项工具和 2 项恢复。验收表按交付批次重排，设置中的列表、笔记保留和模块管理在较早批次交付。表里的原型键用于检索，Flutter 实际命名路由见 B。

### 1.2 开发环境与改动边界

以下终端命令均从应用目录执行。文中 lib 开头为生产源码，test 为 Dart 回归，integration_test 为设备测试。Android 原生目录为 android/app/src/main/kotlin/com/cchelper/app。第一次接手先保存本机盘点结果，比较修订后新增的文档与旧快照，再判断代码有无变化。

~~~sh
cd /Users/LXH/claude/CC-Helper-Android/cc_helper_app
git rev-parse --short=8 HEAD
git status --short -uall -- ..
git diff --stat -- .
flutter --version
flutter doctor -v
flutter devices
~~~

应用工程的 android/app/build.gradle.kts 指定最低 API 26、目标 36、编译 37。先检查 .dart_tool/package_config.json 和 pubspec.lock。依赖已就绪时按本轮使用 --no-pub。新环境缺依赖时执行 flutter pub get，检查锁文件变化，再运行 A。当前版本号从 pubspec.yaml 和设置展示两处比对。改造期间沿用现有版本，最终发布批次统一处理版本。

未跟踪的 lib/island、lib/records、相册页、压缩、草稿组件和对应测试属于当前实现。核对删除的 hub、品牌浮层和旧测试是否有替代覆盖。交接时同时列出 git diff 和未跟踪路径，单独使用提交号无法重建这版。把诊断复制件留在工程外，避免被 flutter test 收集两遍。

### 1.3 当计划、原型与旧业务冲突时

| 事项 | 当前约定及本手册的处理 |
|---|---|
| 主屏 | 单一对话，顶部曜石灵岛。相机在左，输入居中，加号在右。录音按住 500ms。保留写入确认 |
| 数量 | 聊天最多九图和三个非图片文件，可带文字或纯附件。每条业务记录的图片上限单独为三张 |
| 原型演示 | 列表条数、金额、模型响应、权限结果、手表连接、图表全部从对应服务或本机存储读取 |
| 语言 | 沿用原计划的简体中文优先。AppStrings 尚未覆盖整版。完整英文会涉及动态文案、通知和辅助功能，另行排期 |
| 预计分钟 | 原型规划输入接受 5–480 整数，正式待办和日程表单限制五分钟倍数。建议保留正式字段校验，规划临时值允许整数，落日程使用明确起止，不把 7 分钟写回受限字段 |
| 全天事件 | 原型无开始时刻按全天占用，既有部分冲突规则排除全天。建议规划避让按原型，提醒与旧提示分别按原契约。将差异写入边界测试 |
| 复盘 | 原型有明天继续和查看，原计划还提到放弃。建议放弃仅结束本轮建议，用明确文案本次不安排。删除待办需走原强确认 |
| 订阅周期 | 原型含周、月、年，存量支持月、季、年。建议增加周，并保留季的读写和编辑。历史忽略与可恢复延后分开 |
| 真机 | 先验收系统相机和可用系统选择器。原型的闪光、镜头等控件按设备支持范围记录 |

表中建议均属于本次拟定的实现方案。下文标为拟新增的字段和方法是开发设计，查找现有代码请使用给出的类和文件。

## 2. A · 恢复可信测试基线

### 2.1 复现与定位

~~~sh
flutter analyze --no-pub
flutter test --no-pub -r expanded test/chat/attachment_album_test.dart test/data_center/module_form_s10_4_test.dart
flutter test --no-pub -r expanded
~~~

批次 A 前的历史基线为 4214 通过、3 失败。两个失败文件合跑为 23 通过、3 失败。

1. test/chat/attachment_album_test.dart 第 33、348–350、427–431 行把样本放在 12 月 20、19、18 日。第 361 和 440 行查找 attachment-album-grid-今天。lib/chat/attachment_album_page.dart 第 608 行 photoDayLabel 默认读取设备当天。隔日执行后 20 日属于昨天。固定样本要与固定参考日配套。
2. 优先让页面分组调用现有 photoDayLabel 的 now 参数。页面构建一次取一个参考时间，组件测试注入固定本地中午。若只改测试，在每例开始捕获一次当地日期，用 DateTime(year, month, day - n, hour) 生成样本，同步构造第三天完整日期键。不要把固定日期挪到下一天就结束。保留跨组连续多选、顺序、Sliver 无异常和授权断言。
3. 额外用月初、元旦、闰日、23:59 到次日 00:01 验证相邻自然日。对夏令时地区按日历日期比较，避免把不足 24 小时的昨天算成今天。页面恢复前台时检查分组刷新和已选 ID。
4. test/data_center/module_form_s10_4_test.dart 第 332 行用 2099-01-01 校验未来生产日。原用例保存后固定拖动 400。module_form_page.dart 第 932 行仍会返回对应错误，第 2103 行错误条在字段之后，第 2671 行物品字段追加了图片选择。优先让错误与日期就近出现。测试限定 ModuleFormPage 内层列表，用 scrollUntilVisible 找目标，限制步数。失败时输出当前字段和滚动位置。
5. 保留日期错误原文断言。进一步给一项无关字段填新值，保存被拒后回读该字段仍为原值，或用仓储写入计数断言零次。只核对原来就有的 2099 日期无法排除写回同一个值。

定位时调整临时样本日期后相册 17 项通过，滚到目标后物品用例通过。正式工程已修正日期和定位依赖，并完成全量回归。

### 2.2 每批共用检查

~~~sh
dart tool/check_tokens.dart
dart tool/check_contrast.dart
dart tool/scan_bare_colors.dart
node tool/check_android_design_spec.mjs
flutter analyze --no-pub
git diff --check -- ..
~~~

令牌检查逐名核对浅深两组的 50 项基础角色和 12 项身份色。对比度以工具末尾判定项为准，INFO 样本另看。设计检查针对设计文档引用。新文件需另查尾空格、依赖和实际纳入情况。每批在上述检查之外执行对应章节命令，涉及模型、共享组件或存储时再跑全套。

## 3. B · 从首页打通共享交互

### 3.1 导航与偏好

lib/app.dart 提供 ChatPage，并将 IslandDestination 映射到路由。调整顺序只写偏好。首页与设置同时观察同一份 IslandPreferencesNotifier。

| 菜单 | 标识 | 实际入口 | 返回后重点检查 |
|---|---|---|---|
| 日常安排 | today | /today → TodayPage | 行内操作同步到数据中心 |
| 每日规划 | plan | /daily-plan → DailyPlanPage | 草稿及确认后的今日安排 |
| 定时任务 | tasks | /scheduled-tasks → ScheduledTaskCenterPage | 列表重读上次结果 |
| 数据中心 | data | /data-center → DataCenterPage | 详情返回列表，再回索引 |
| 工具箱 | tools | /tools → LocalToolsPage | 退出全屏与计时，恢复聊天 |
| 八类记录 | expiry、ledger、todo、weight、notes、habits、schedule、sleep | /records/标识 → ModuleListPage | 与数据中心打开的列表一致 |
| 预算与订阅 | budget | /budget → budgetPage | 与数据中心共用读写逻辑 |
| 设置 | settings | /settings → SettingsPage | 返回立即重绘头像、排序、主题 |

旧 /hub 落到 TodayPage。记忆页已有 /personal-memory。菜单置于胶囊下方，先关闭弹层再导航。遮罩点击和系统返回先关菜单。键盘打开时检查胶囊位置与列表可滚范围。应用从后台回来只恢复一次路由。

1. 核对 lib/island/island_preferences.dart 的 cc.island.preferences.v1 和 cc.hub.preferences.v1。新值有效时优先读新值。旧 schedule 映射 today，旧数据子项合并成 data，去重并补默认目的地。设置固定末尾。
2. 用空偏好、旧顺序、未知 ID、重复 ID、全部隐藏、旧新同时存在、读取错误分别冷启。验证用户仍能从设置恢复菜单。读取失败允许重试，避免将临时空状态写回。
3. 在 island_modules_page.dart 调整顺序与隐藏，应用保存结果后重新打开菜单。模拟连续拖动后较早请求晚回，最终显示和重启顺序应与最后成功保存一致。失败保留上一个有效顺序并提示。
4. 对胶囊、菜单、设置模块页使用同一品牌状态。首屏 3 × 3，设置固定在最后。打开模块和返回时检查胶囊位置及提示连续性。
5. 在灵动岛提示页分别调整四类内容的开关和提前时间。多条记录按时间轮换，默认展示未来 1 小时的待办和提醒。

### 3.2 共享页面与视觉

现有 lib/tokens/app_tokens.dart 提供 AppTokenSet、AppSpacing、AppFontScale，lib/theme/app_theme.dart 提供 Material 映射。lib/data_center/data_center_widgets.dart 已有 DataCenterCard、DataCenterRowTile、DataCenterAppBar、DataCenterFieldTile、DataCenterChip、DataCenterEmptyState、DataCenterErrorState、DataCenterSkeleton。先对齐这些组件，提取设置页也复用的外观部分，保留业务回调在调用方。

| 元素 | 开发动作 | 验收动作 |
|---|---|---|
| 标题与返回 | 左右操作预留同等空间，长标题允许收缩，处理安全区 | 320dp、大字号、长分类名时返回仍可点 |
| 列表行 | 主文与副文允许换行，金额右对齐，状态同时有文字与色彩 | 长金额、长标签、无备注、缺图和滑动操作都不遮挡 |
| 输入与按钮 | 主操作约 44dp 触控高度，表单底部留出键盘和安全区 | 首次校验定位首错，键盘收起后能看到保存按钮 |
| 异步状态 | 初始加载、可用、成功读空、筛选无匹配、失败、提交中分别呈现 | 先失败后重试，旧请求晚回无法覆盖新筛选 |
| 确认 | 显示目标名、影响数量、不可撤销部分与取消操作 | 屏幕返回、点遮罩、双击确认、写入失败四条路径分别检查 |

### 3.3 先完成列表显示偏好

当前 lib/data_center/module_list_page.dart 第 49 行 kDataCenterPageSize 为 20，第 100 行 _visibleCount 维护累计窗口，第 214 行追加，第 1402 行 rows.take。筛选和返回逻辑有多处重设。原型的 recordListSettings 默认 rowsPerPage=10、paginated=true，合法范围 1–100。

1. 在 settings_models.dart 描述两项偏好，settings_store.dart 沿用现有轻偏好读写。建议用一个版本化值同时保存行数和开关，避免只写一半。缺键读默认，非法存量回退并允许重新保存。读盘异常不覆盖已存值。
2. 设置编辑使用临时值，去空白后严格解析整数。空值、0、101、2.5 给出字段提示。关闭分页仍记住上次有效行数。二次点击保存合并成一次写。写完才通知八类列表，失败时保留输入。
3. 控制器先过滤与排序，再计算总数。记录稳定 ID 作为相同时间的次排序键。分页索引从 0 开始，总页数为 (总数 + 行数 - 1) 整除行数。总数为零先进入空态，其他情况页索引夹在 0 与总页数减一之间。起点为索引乘行数，终点取总数和起点加行数的较小者。
4. 分页打开时提供前后页及当前页，首末禁用对应按钮。关闭时用惰性列表浏览完整结果。移除旧触底追加对分页窗口的干预，逐一检查 _visibleCount 所有写入点。切过滤条件、改页大小或切模式回第一页。详情返回保持原页与锚点，删除末页最后一条回上一有效页。
5. 月汇总、预算、趋势、连续打卡和入口总数从完整业务查询获得。跨页操作按记录 ID 重新取对象。设置关闭后，仍在导航栈中的列表也要响应新偏好。

| 样本 | 操作 | 预期 |
|---|---|---|
| 0、1、10、11、20、21 条 | 默认 10 行 | 空态、1 页、1 页、2 页、2 页、3 页，11 条第二页只见第 11 条 |
| 21 条第三页 | 删除最后一条 | 回第二页，序号连续，无空白页 |
| 101 条 | 改为 100，翻页后关闭分页 | 第二页先见 1 条，关闭后可滚到全部 101 条 |
| 两组查询并发 | 慢的旧查询最后返回 | 只展示最后一次选择，错误提示属于当前查询 |

~~~sh
flutter test --no-pub test/island test/chat/chat_island_test.dart test/theme test/tokens
flutter test --no-pub test/data_center test/settings/settings_dialog_behavior_test.dart
~~~

## 4. C1 · 对话、确认和语音

开发顺序为聊天状态、渲染、交互、归档回放。lib/chat/chat_state.dart 的 ChatEntry 承载消息，chat_controller.dart 负责提交，chat_page.dart 负责动作落点。widgets/message_bubble.dart 与 widgets/result_card.dart 只显示传入的结果和可用操作。

| 状态 | 入口行为 | 离开状态的条件 |
|---|---|---|
| 空草稿 | 左相机、中输入、右加号，无可提交内容 | 文字去首尾空白后非空，或至少一个就绪附件 |
| 只有空白或失败附件 | 失败卡可移除、重选 | 有有效内容且处理结束 |
| 读取附件 | 展示已选及处理进度，锁住重复提交 | 所有项目结算或明确取消 |
| 有效草稿 | 蓝色发送按钮和键盘发送共用同一提交函数 | 固定快照后交给控制器，拒绝第二次提交 |
| 语音录制 | 录音指示、已录时长、上滑取消反馈 | 松手提交、取消、被系统打断或权限失败 |
| 生成中 | 保留用户消息及已有停止动作 | 成功、失败、取消或转入待确认 |
| 待确认 | 展示结构化对象及影响，按钮携带当前确认标识 | 成功显示真实结果，失败允许按原对象处理，过期重新查询 |

1. 对话首屏按真实消息顺序显示图片网格、文件卡、文字、结果和确认。历史重开时按当前确认状态决定按钮是否可用。过期卡片先查询状态，避免重复执行。早晚报按生成时的数据存快照，规划卡读各自的数据来源。点击卡片打开对应清单或日常安排。
2. lib/chat/voice_hold_tracker.dart 负责输入区长按。测试在 499ms、500ms、501ms 松手、先移动再到阈值、触发后上滑、系统取消、第二指加入、锁屏和拒绝授权。已有文字时保留文本选择行为。录音授权晚回时检查手指是否仍按下。
3. voice_input.dart 和 voice_submission.dart 负责录音与识别。沿用松手后发起识别的真实能力。录制中只呈现可获得的时长与声音反馈。识别失败保留可恢复操作。取消应释放录音资源且无发送。
4. 消息播放与输入录音是两处手势。message_bubble.dart 当前有播放和暂停，补短按播放、满 500ms 弹转文字、点后显示已有识别结果。长按不能顺带播放。已有转写优先复用，缺音源时说明可用范围。切换消息或离页停止旧源，防止上一个回调覆盖当前播放态。
5. 在无密钥、离线、生成中停止和重新打开归档分别走一遍。验证对话保留策略、工具调用及写入确认遵循原控制器。

~~~sh
flutter test --no-pub test/chat/voice_hold_tracker_test.dart test/chat/voice_composer_widget_test.dart test/chat/voice_submission_test.dart
flutter test --no-pub test/chat/tool_flow_widget_test.dart test/chat/confirm_cancel_action_test.dart test/chat/daily_ritual_chat_test.dart
~~~

## 5. C2 · 附件从选择到清理

### 5.1 各层的输入与输出

| 位置 | 接收和返回 | 需要完成的约束 |
|---|---|---|
| chat/attachment.dart | DraftAttachment、ChatAttachment、类型和配额 | 稳定 ID、来源、处理中、可发送、失败；失败释放对应名额 |
| chat/attachment_channel.dart | takePhoto、pickImages、pickFiles、AttachmentPickResult | 图片和文件分别传剩余额度，取消与失败分开 |
| chat/attachment_album.dart、attachment_album_page.dart | 授权、设备照片、分组分页、选中 ID | 按选中次序返回，滚动加载或日期变化保持选择 |
| Android AttachmentNative.kt、MainActivity.kt | cc_helper/attachment 通道、系统返回、后台解析 | 一次请求只结算一次；超时和延迟回包按原请求隔离 |
| widgets/chat_composer.dart、attachment_composer_parts.dart | 草稿、附件面板、缩略条 | 加号面板右滑分页浏览已授权照片，跨页保留勾选顺序。_attachmentBusy 为批次锁。逐项结果出现时保持排序且屏蔽处理中提交 |
| attachment_payload.dart、attachment_image_fit.dart | 已确认快照到模型可用内容 | 全包满足预算或返回失败项，避免静默漏图漏文档 |
| agent/chat_history.dart、storage/chat_backup.dart | 元数据、归档、旧格式 | 旧单项读取，按列表写新数据。备份只保留允许字段 |

### 5.2 实施步骤

1. 用已就绪和已预留项计算两组剩余额度。例，8 图 2 文件再选 2 图 2 文件，仅能新增 1 图 1 文件。原生结果按真实类型归类。未知类型先等原生识别，保留批次锁。已满九图时仍允许挑文档，反之亦然。
2. 现有调用一次返回整批结果。要显示真实逐项处理中，可在原生确认选择清单后通过现有通道增加带请求编号、序号、类型的进度事件。Dart 先插入占位，完成时按编号替换。兼容旧端无进度时显示整批读取，最终按返回顺序一次合并。避免用定时器假装进度。
3. 处理状态只沿 选中 → 处理中 → 成功或失败 变化。移除处理中项时作废对应编号；后来成功的旧文件交给缓存清理。失败项保留名称、原因和移除入口，发送前明确列出实际要发送的成功项。权限拒绝或用户取消不添加假失败文件。
4. 拍照使用系统相机。预览时保留一个临时候选，重拍成功后释放被替换缓存，取消时清掉未采用候选。点使用照片后才转为正式草稿。相册检查完全授权、仅选部分、永久拒绝、系统设置返回和系统选择器兜底。
5. Dart 的 kAttachmentTimeout 和原生 PICKER_TIMEOUT_MS 都为两分钟。测试请求 A 超时后打开 B，再收到 A 的系统回调；B 的选中内容、忙碌状态和回调必须完整。Activity 销毁或输入器卸载时清除当前请求关联，回收晚到文件。
6. 规则见 attachment_rules.dart。单源上限 20 MiB、文本上限 12000、PDF 页上限 8，图片共享 8 MiB。用 11999、12000、12001 文本和 7、8、9 页 PDF 核对截断提示。对 TXT、Markdown、CSV、JSON、DOCX 测成功、空内容、格式不符和不可读。图片检查方向、尺寸和缩放后可读性。
7. 点击发送时复制文字与完整附件列表。预处理失败保留可编辑草稿，已入消息后失败保留原消息与重试所需缓存。成功重试只追加一次对应结果。对照测试替身收到的图片数量、文件顺序与截断信息，禁止把文件内容写入调试输出。
8. 旧历史只有 attachment 时转单元素列表。新旧并存按统一解码器优先级防重。存储、恢复和归档只读元数据。系统已清缓存时展示缺失，并允许重新选取。进程重启后若无可重试文件，提示用户重新选择，避免自动再发。

| 事件 | 应保留 | 可清理 |
|---|---|---|
| 移除草稿项 | 其他草稿和顺序 | 被移除且无引用的临时文件 |
| 选择完成但页面已关 | 已提交消息所用缓存 | 这次尚未接收的返回文件 |
| 模型失败 | 失败快照及其重试文件 | 临时编码中间产物 |
| 成功或明确放弃 | 历史元数据 | 本条已无引用的缓存 |
| 归档、清空、恢复 | 保留范围内的历史与业务图片 | 对照操作范围释放聊天缓存 |

~~~sh
flutter test --no-pub test/chat/attachment_album_test.dart test/chat/attachment_draft_quota_test.dart test/chat/attachment_channel_test.dart test/chat/attachment_cache_test.dart
flutter test --no-pub test/chat/chat_controller_attachment_test.dart test/chat/chat_composer_attachment_test.dart test/ai/attachment_payload_test.dart test/chat/attachment_image_fit_test.dart
flutter test --no-pub test/agent/chat_history_attachment_test.dart test/storage/chat_history_backup_test.dart test/storage/chat_archives_backup_test.dart
~~~

## 6. D · 共享数据页、图片与规划前置条件

### 6.1 八类数据的固定调用顺序

从 data_center_page.dart 的模块入口，经 module_list_page.dart 到 module_detail_page.dart，再打开 module_form_page.dart。新增可从列表直达表单。data_center_controller.dart 提供列表、筛选、聚合和 DataCenterRevisionNotifier。dc_writes.dart 负责共用写入配合和删除文案。每个入口核对下列流程。

1. 进入列表读取模块 ID、外部传入过滤和分页偏好。区分加载失败、真实零条与无匹配。初次失败给重试，保留已输入筛选。展示列表时按记录 ID 绑定点击和滑动动作。
2. 详情重新按 ID 读取。记录已被对话或另一页面删除时显示失效提示并可返回。编辑载入失败时隐藏保存，防止空值覆盖。
3. 表单将原始对象和编辑中字段分开。区分缺键保持、用户清空、有效新值。日期、金额和附件由同一规则校验，页面负责映射到首个错误字段。脏稿返回提供继续编辑与放弃。图片导入中禁用保存。
4. 提交后冻结字段并锁定操作。命令层重读对象、执行校验和写入。读取失败保留草稿。已成功写入但提醒刷新失败时仅重试刷新，避免再次新增对象。
5. 成功后按模块刷新详情、列表、索引、今日投影和相关小组件。列表回到原筛选与页码。验证时从新建会话重新读盘，避免把本地界面变化计为持久化成功。

### 6.2 D1 · 记录图片的所有权

| 文件 | 已有职责 | 复核要求 |
|---|---|---|
| lib/core_logic/record_image_names.dart | kMaxRecordImages、normalizeRecordImageNames、recordImagesWritable | 旧数据缺键为空，读取忽略非法与重复项，主动写入遇非法、重复或第四张整次拒绝 |
| lib/records/record_image_store.dart | 导入到应用支持目录 record_images，检查四域引用 | 只接受合法本地文件名。任一域读取失败时引用未知，跳过删除 |
| lib/records/record_images.dart | RecordImagePicker、RecordImageThumb、预览 | 维持顺序，缺文件显示不可用，错误图片不妨碍打开详情 |
| lib/data_center/module_form_page.dart | 第 747 行限定四域，第 762 行选择导入，第 857 行查引用 | 保存、取消、替换和离页晚回包分别处理 |
| lib/data_center/module_detail_page.dart | 第 847 行展示，第 1170 行起删除后查引用 | 列表滑删、对话删除、清理和恢复另查入口 |
| lib/agent/domain_models.dart、persisted_data.dart、storage/envelope.dart | 持久化图片名与记录字段 | 更新、重复待办、序列化、备份恢复保持合法引用 |

**操作样例**　物品已有 A、B，待办也引用 B。本次删 A、B 加 C。取消时删除本次新导入 C，旧 A、B 继续可读。保存成功后重查四域，A 无引用才删，B 由待办保留，C 由物品保留。保存失败保留草稿供重试，重试成功后再清旧引用。

**补齐路径**　列出表单替换、详情删除、左滑删除、对话命令删除、待办重复与撤销、按模块清理、全清、备份覆盖。每条收集写前候选名，先完成业务写入，再从提交后的四域读取引用并调用 deleteUnreferencedRecordImages。多个入口共用同一提交后处理。清理期间与恢复写入串行，保护尚未提交的表单临时文件。进程中断导致候选丢失时，建议在启动恢复完成后对已登记候选补查。无法识别归属的文件保留待核，避免扫描时误删正在导入的内容。

**列表补齐**　先核对原型有缩略图的列表行，使用 RecordImageThumb 或其只读版。只为可见行解码限定尺寸的小图，缺图预留等宽占位，设备滚动时检查内存。点击图片进入预览，行点击进详情，滑动手势不与图片点击抢占。导出旧记录再到空目录恢复，文字完整且缺图状态明确。

### 6.3 D1 · 物品样板

- 从 DataCenterModule.expiry 进入，覆盖直填到期日、生产日期加保质期、开封日期加期限及未定到期。切方式前识别要清除的字段并确认，取消恢复原输入。按年月计算时检查月末、闰日、同日与未来生产日。
- 在 _CategoryManagePage 和 _CategoryNameDialog 完成新增、去空白、重名、改名及迁移。锁定分类 ID，展示关联条数。删除前选择有效目标，确认时重读来源和目标。目标消失或引用变化时重新展示影响。
- 用两件同分类物品验证改名和删除。模拟迁移第二件失败，要求恢复原分类及原物品；出现 _CategoryDeleteRollbackIncomplete 时展示待核范围并刷新，避免继续使用旧列表计数。

### 6.4 D2 · 待办

lib/core_logic/todo/todo.dart、agent/commands/todo_commands.dart、data_center/dc_writes.dart 是规则与写入入口。表单第 235 行 _parseEstimatedMinutes 对空值返回未填，其他值为 5–480 且是 5 的倍数。新增、编辑、清空和恢复各走一次。未填与规划界面的临时默认分开。

1. 建无截止、只有日期、有日期和时刻、重复、已过期五条。检查筛选与提醒预览。自定义提醒缺日期或时刻时就地提示。关闭单项提醒后全局开关变化不得重新安排该项。
2. 完成重复项后核对生成的下一条 ID、日期、提醒、预计时长和图片。重复点完成、返回再进、撤销、超过撤销窗口分别测试。补偿失败时读回原记录和后继再显示结果。
3. 从对话和列表分别编辑同一待办。先打开规划草稿，再完成或删除该待办，后续 E1 保存必须拦截。标签、图片及估时只改指定字段。

### 6.5 D3 · 日程

lib/agent/commands/schedule_commands.dart 的 ScheduleCommands.add、更新命令和 storage/envelope.dart 的 ScheduleEvent 共用时间规则。展示发生日期与实际占用区间分别判断，避免结束在午夜的事件占据次日整天。

| 输入 | 处理 | 断言 |
|---|---|---|
| 同日 09:00–10:00，预估 30 | 明确起止优先 | 占 60 分钟 |
| 只有 23:30，预估 90 | 开始加预估，按自然日裁切 | 当日 30 分钟，次日 60 分钟 |
| 只有 10:00，预估为空 | 保留信息缺失语义 | 可显示事件，未能确定占用时长，提示补充 |
| 无开始时刻，日期连续两日 | 规划按日展开全天占用的建议方案 | 两天窗口分别验证，旧提醒规则独立回归 |
| 每周重复且跨午夜 | 查目标日以前可能延续的实例，再裁切 | 次日早晨没有被遗漏，重复实例只计一次 |
| 到次日 00:00 结束 | 区间左闭右开 | 次日占用为零，00:00 新项目允许相接 |

按原型 scheduleDurationMinutes、scheduleOccurrenceOn、scheduleBlocks 的职责分开写纯函数测试。复用 today/today_items.dart 和 core_logic/ritual/daily_ritual_logic.dart 的现有投影。保留地点、备注、提醒、图片与 linkedTodoId。手动把已有日程转为待办时检查已有关联，防止再次创建。

~~~sh
flutter test --no-pub test/records/record_images_test.dart test/data_center/expiry_category_manage_test.dart test/data_center/module_form_s10_4_test.dart
flutter test --no-pub test/data_center/todo_inline_complete_test.dart test/data_center/todo_detail_pending_test.dart test/data_center/todo_reminder_preview_test.dart
flutter test --no-pub test/data_center/module_form_schedule_repeat_test.dart test/today/schedule_events_test.dart test/today/schedule_projection_test.dart
~~~

## 7. E1 · 日常安排、每日规划和晚间复盘

### 7.1 今日页与草稿边界

TodayPage 读取今天、未来七天和未定日期的业务投影。确认待办、日程、到期物品、习惯、昨晚睡眠的日期归属。某个来源失败时显示该来源重试入口，成功来源仍可用。只有全部必要来源成功且没有事项时显示 today-empty。今日入口或卡片进入详情后重新查询，交叉验证今日和数据列表计数。

现有 DailyPlanPage 第 168 行起构建晨间草稿和晚间摘要，agent/daily_ritual.dart 有 LocalDailyRitualBuilder 与 DailyRitualDraftPort。先检查草稿现有读写和每日仪式触发，在原草稿契约上增加可选字段。以下为建议的逻辑分组，字段可映射到现有类型。

| 数据 | 来源与用途 | 更新规则 |
|---|---|---|
| 规划日期、可用开始和结束 | 用户当前本地日与已存仪式设置 | 缺省沿用现有 08:00–22:00，用户修改只影响该次草稿 |
| 选中待办、临时分钟数 | 待办 ID、现有 estimatedMinutes | 未填先展示可改的 30 分钟，确认前不写回待办 |
| 已有日程和占用 | 仓储按日期展开的实例 | 记住来源 ID 与发生日期，保存前重新计算 |
| 草稿行 | 待办 ID、显示标题、开始、结束、生成时对应记录版本 | 时间可改，标题按当前来源重新核对 |
| 保存身份 | 建议用草稿 ID、日期、待办 ID 组合 | 同一草稿重试能找到已创建日程 |
| 复盘动作 | 当天未完成事项及已选动作 | 逐项执行后重新读取，失败项保留 |

### 7.2 生成与编辑

1. 时间按本地自然日转分钟。起点须早于终点。跨午夜的既有事件先按目标日裁切，再与可用窗口求交。按开始升序合并重叠或相接占用，统计合并后的分钟总数。
2. 过滤已完成、已删除、已安排对象，展示原因。已有日程作为占用来源，点击可查看。选择动作不得复制已有日程。对有截止时刻的待办核对原有时间块来源，避免把同一待办当作自己的外部冲突。
3. 按用户选择顺序尝试安放。游标从窗口开始，若该段会和占用相交则推进到占用结束，再试下一段。结束恰等于占用开始合法。剩余空间不足时列出未安排对象和缺少分钟，保留之前可编辑的草稿。
4. 编辑后排序工作副本，逐行检查开始小于结束、窗口内、同一待办只有一行、前行结束不晚于当前开始。与既有占用相交的条件为 start < busyEnd 且 end > busyStart。显示冲突对象和时段，保留用户值。
5. 显示空闲时长时按合并后的占用求和。示例窗口 09:00–12:00，两条日程 09:30–10:15 与 10:00–10:30 合计占 60 分钟。45 分钟待办落 10:30–11:15，接着 30 分钟落 11:15–11:45，窗口内还剩 45 分钟，其中最早 30 分钟碎片仍空闲。

### 7.3 保存的一致性

现有 ScheduleCommands.add 第 113 行入参缺少 linkedTodoId，单条写完后再补关联会留下中间状态。ScheduleStore.mutate 第 1828 行在串行队列和存储事务中读改写整份日程，但回调只收日程列表。要保证待办状态和日程一起复核，需要在共享事务中读取两侧。

1. 建议增加规划批量命令。页面传草稿 ID、日期、窗口、待办 ID 和起止，控制器负责提交中状态。命令层进行结构校验，拒绝空草稿、重复 ID、已过期日期和非法时间。
2. 在与现有存储相同的队列里只入队一次，进入事务后检查清理或恢复占用，读取待办和日程原始状态。切勿在同一队列回调里等待另一个会再次入队的公开写方法。复用事务内读写辅助方法。
3. 先按保存身份检查已提交结果。完全匹配则返回已有日程。身份相同内容不一致时提示重新打开核对。再检查待办存在、未完成、未被其他日程关联，重算时间冲突。失败返回具体行及原因，不写任何新记录。
4. 按现有 ScheduleEvent 构造规则一次写入全批。每行直接带 linkedTodoId，显式起止、标题、来源及有效提醒。使用现有命令验证和 ID 生成规则。若需新增持久化保存标识，同批覆盖编码、读取、备份、恢复与旧记录缺键。
5. 提交成功后再清理草稿并触发今日、日程列表、提醒和小组件刷新。应用在写入后、界面收到响应前退出，重开先按身份查结果。已写入时只补显示与刷新。数据库回滚时保留原草稿，提示可重试。
6. 注入故障位置包括读取待办、读取日程、组装第二条、写入失败、提交后刷新失败。逐一核对新增条数只能是零或完整批次，恢复后每个待办至多对应本次生成的一条日程。

### 7.4 晚间复盘

复盘以真实完成时刻和当日未完成集合计数。用户点明天继续时重读该条，确认仍可处理，再通过原待办命令修改对应日期与提醒。已有重复后继或关联日程时显示影响，避免额外复制。查看只导航。本次不安排只作用于本轮复盘。用户离开、跨日重开、部分失败时分别核对计数和已完成动作。原仪式通知、聊天卡和每日规划入口共享同一份结果。

~~~sh
flutter test --no-pub test/today test/agent/daily_ritual_test.dart test/core_logic/ritual/daily_ritual_logic_test.dart test/notify/daily_ritual_trigger_test.dart
~~~

新增覆盖应包括合并占用、跨天、相接、重复实例、7 分钟临时值、窗口溢出、外部完成、双击确认、提交后中断以及只顺延勾选对象。已有晨间卡测试只覆盖原交互。

## 8. E2 · 定时任务

### 8.1 修改顺序

1. 从 lib/today/scheduled_task_center_page.dart 的列表和编辑框出发，核对 ScheduledTaskCommands.list、nextRunOf 和 previewResume。原编辑只开放标题、触发规则和提醒内容，创建待办与创建日程的动作字段多为只读。扩展动作时同时调整界面、命令校验、工具调用、存储与引擎。
2. lib/core_logic/scheduled_task/scheduled_task.dart 第 514 行记录旧动作。remind 使用 title、body，create_todo 使用 title、dueDate，create_schedule 使用 title、startTime、endTime、location。新建日程动作建议显式区分新语义和历史格式，增加任务正文传递与版本标记，旧记录继续按原起止解释。
3. lib/agent/commands/scheduled_task_commands.dart 第 824 行附近补新动作正文的类型和长度检查，复用日程备注 200 码点上限。新动作保存前展示执行日、开始时刻和 30 分钟时长。建议以该次计划触发时刻为开始，补跑日期按现有执行日策略。手动执行及跨日补跑要在确认页带出实际落点。
4. lib/notify/scheduled_task_engine.dart 第 2164 行当前取动作 startTime/endTime，以 scanDateKey 为开始日，结束日同日，调用 add 时未传 note。新分支构造完整本地开始日期时间，计算加 30 分钟后的日期与时刻，把正文传 note，保留地点。23:45 开始时结束日应为次日。
5. 执行结果使用实际命令返回。对执行成功但状态写回失败的情况保留原执行身份并查下游对象，避免再建一条。列表重读结果，区分运行中、暂停、执行失败、已结束、过期未执行。

### 8.2 核对表

| 维度 | 输入 | 核对 |
|---|---|---|
| 一次性 | 未到、刚到、已过补跑窗口 | 下次时间、可否暂停、终态说明 |
| 每天、每周 | 跨周、跨午夜、切换时区 | 本地时间、下一次触发、同点只跑一次 |
| 每月、每年 | 31 日、2 月 29 日、非法 2 月 30 日 | 按 nextScheduledRun 的存量规则处理缺失日期，非法输入当场提示 |
| 恢复 | previewResume 后选补跑、跳过、取消 | 先问一次再把答案传给 resume，取消保持暂停 |
| 动作 | 每个周期分别配提醒、建待办、建日程 | 总计 15 组，检查通知、仓储新增数、备注和上次结果 |
| 删除 | 取消、确认、写失败 | 确认提示包含历史结果影响，失败时列表可重试 |

~~~sh
flutter test --no-pub test/core_logic/scheduled_task test/agent/scheduled_task_tools_test.dart test/notify/scheduled_task_engine_test.dart test/storage/scheduled_task_store_test.dart test/chat/scheduled_task_hooks_test.dart
~~~

## 9. F1 · 记账、预算与订阅

### 9.1 先确定账单的身份

联查 lib/data_center/ledger_budget_card.dart、ledger_summary_header.dart、agent/commands/ledger_budget_commands.dart、storage/envelope.dart 第 1127 和 1201 行、storage/storage_service.dart 的 LedgerBudgetStore。金额以分保存。现有 Subscription 按 startMonthKey、dayOfMonth 和 monthly、quarterly、yearly 推算。旧 PendingBill 以订阅和月份生成确定性 ID。同一订阅同月多次扣款时，单纯给下拉菜单加每周会漏账。

| 场景 | 建议实现 | 回归重点 |
|---|---|---|
| 旧月、季、年订阅 | 保留原月份锚点、账单 ID、月底钳制和季度选项 | 1 月 31 日到 2 月最后一天，再到 3 月 31 日，锚点仍为 31 |
| 新周订阅 | 拟增加首个到期自然日，用日期加 7 天枚举到期点。账单按订阅 ID 与应扣日期唯一 | 同月四次或五次可分别查询，跨年重扫无重复 |
| 编辑金额或周期 | 以生效日分隔新旧规则，已生成账单读取生成时快照 | 当天已生成的账单避免被新规则再次生成，已入账记录保持原金额和分类 |
| 读取旧备份 | 保留旧 ID 与 ledgerEntryId，兼容缺少新字段的旧记录 | 用原 ID 继续防重，避免把旧账误作新周账单 |

### 9.2 延后、恢复和确认

当前命令包含 setBudget、addSubscription、setSubscriptionActive、deleteSubscription、ensureBillsForMonth、confirmBill、dismissBill。dismissBill 写 dismissed，语义是用户明确忽略。建议加 deferred 和对应延后、恢复命令，旧 dismissed 仍表示忽略。新增状态要同步持久化解码、列表、简报、对话查询和备份检查。

1. pending 点稍后处理，事务内重读，改 deferred。刷新待确认区和已延后区。明天再打开仍在已延后区，定期扫描不能重建同一账单。
2. deferred 手动恢复回 pending。连续点恢复只有一次状态改变。已经确认、删除或被另一入口处理时刷新真实状态，禁止倒退。
3. pending 点确认入账。沿用原确认流并检查对应 ledgerEntryId。若上次账目已写而账单状态回写中断，先按原身份核对账目，再决定是否补状态。确认后核对支出汇总、预算和账目详情。
4. 编辑未来订阅前显示旧金额、未来金额、周期和下次扣款日。已生成的待确认和延后账单也保留原扣款快照。暂停或删除前列出对后续账单的影响。恢复启用时核对原规则是否需要生成遗漏项。
5. 建议用同名两条订阅验证按 ID 操作。准备 2026-12-01 起每周 12 元，截至 12 月 31 日应有 1、8、15、22、29 日五个到期点。确认第一、延后第二、忽略第三、其余待确认，预期已入账 12 元、延后 1、忽略 1、待确认 2。重扫和导出恢复后逐项对账。

### 9.3 列表与表单

收支方向和金额独立保存，避免支出负号重复。输入以十进制金额规则解析，禁止浮点连乘后直接截断。图片识别的金额、分类与日期先展示再确认。列表在月筛选、分类、分页和撤销后分别核对收入、支出和预算。改日期跨月后刷新两个月的数据。金额超长时优先完整可读。

~~~sh
flutter test --no-pub test/agent/ledger_budget_tools_test.dart test/agent/ledger_budget_briefing_extras_test.dart test/agent/ledger_tools_amount_test.dart test/data_center/ledger_budget_card_test.dart test/data_center/ledger_summary_list_test.dart
~~~

## 10. F2 · 笔记、标签和修改记录

lib/storage/envelope.dart 第 507 行 Note 存 title、body、tags、attachmentSummary 等当前值。NotesStore 与 NotesCommands 处理写入，note_editor_view.dart 负责编辑。标签数量默认 3，现有可选 3、5、10。修改历史默认每篇 10 条，这是独立设置。

1. 建议在笔记存储内新增可选的历史条目集合。每项包含原记录 ID、修改时刻、修改前显式标题、完整正文与标签副本。附件摘要按原字段独立处理。旧笔记缺历史读为空。正文首行派生标题在读取时计算，避免把展示标题反写为用户填写的标题。
2. 所有编辑入口走相同写入路径。事务内读取旧笔记，验证新内容并比较规范化前后差异。有真实修改时把旧值头插，再替换当前值，一次提交。首次创建、完全相同、校验失败、取消和重复重试不生成多余快照。追加正文、对话更新和批量改标签都要覆盖。
3. 长文本按命令层码点限制检验，正文 5000、附件摘要 2000，分别测试边界及超一字符。标签去空白、去重，检查重名、每条数量和选择历史标签。批量改名遇到重复标签时按稳定顺序合并，保留历史当时的标签。
4. 原型保存设置只要求正整数，原型导入限制 1–1000。建议统一使用 1–1000，保存前列出会淘汰的数量。下调时按每篇新到旧截取，偏好与历史裁剪需要一致提交。若轻偏好和笔记分属不同存储，先登记可恢复操作，成功后发布新值，中断时依据登记继续或回滚。调高后不恢复已淘汰条目。
5. 历史详情显示发生时间、标题、可滚动全文和标签，关闭后返回原笔记。删除笔记时处理其对应历史，清理笔记模块时核对旧快照也已清除。历史只读，保持既有笔记出网确认边界。
6. 连续写 A、B、C，现值 C，历史 B、A。把上限改为 1 后只留 B。再次改 D 后只留 C。用两篇不同笔记重复此例，排除按全库合计裁剪。构造长篇历史，测导出体积、预览和恢复失败回滚。

~~~sh
flutter test --no-pub test/data_center/note_editor_page_test.dart test/data_center/notes_tag_filter_test.dart test/settings/note_tag_limit_test.dart test/agent/notes_tags_test.dart test/agent/notes_tools_test.dart test/agent/notes_egress_test.dart
~~~

## 11. F3、F4 · 健康、习惯和索引

| 模块 | 读取和写入 | 交付检查 |
|---|---|---|
| 体重 | PersistedWeightRepository、weight_trend_chart.dart | 录入单位转换一次；只改备注保留原始重量。以 60 千克与 120 斤核对同值。趋势按日期聚合，缺测日保留间隔 |
| 睡眠 | PersistedSleepRepository、SleepStore、sleep_trend_chart.dart | 归属到起床日；23:30–07:00 为 450 分钟。验证 29、30、960、961 分钟，错误保留原值。平均时长只除以真实样本数 |
| 习惯 | HabitsCommands、HabitsStore、HabitHistoryCalendar | 以习惯 ID 和本地日识别当日打卡。提交期间保持原展示，成功才更新。检查撤销、连续天数、跨日和历史只读 |
| 数据中心 | DataCenterCounts、各模块列表、TodayPage | 页面激活时按当前修订刷新。任一模块失败独立显示重试。计数、月度金额、趋势与首页简报分别核对查询范围 |

趋势图先测零条、一条、相同数值、间断日期与跨月。纵轴零跨度时仍能显示单点。切换周期后核对可见范围、坐标单位、图例和无障碍文字。切换主题、放大字体和旋转屏幕时检查标签与曲线留白。健康设置只展示可用手动记录和 OPPO Watch 2 未接入状态。

~~~sh
flutter test --no-pub test/data_center/weight_trend_chart_test.dart test/data_center/sleep_trend_chart_test.dart test/data_center/habit_calendar_today_test.dart test/data_center/habit_inline_checkin_test.dart test/today/today_health_test.dart test/data_center/data_center_refresh_test.dart test/data_center/data_center_retry_test.dart
~~~

## 12. G · 设置、记忆和系统消费端

### 12.1 调整总览

lib/settings/settings_page.dart 第 303 行 _buildBody 当前将个性化、AI、任务、通知、联动、体重、物品、组件、显示、语言、数据、聊天和关于串在总览。先按原型对齐分组，再决定现有行是进入子页还是直接操作。沿用 SettingsGroup、SettingsRow、SettingsTopBar、SettingsController 与 SettingsStore。用稳定标识定位原错误锚点和从通知跳入的目标。

| 分组 | 主文件 | 保存完成后到哪里核对 |
|---|---|---|
| 智能助手 | ai_service_page.dart、ai_service_controller.dart、key_store.dart | 对话检查真实可用能力。无密钥、连接中、服务失败、图片不可用分开显示。密钥输入不回显，替换失败重读安全存储 |
| 个人记忆 | memory/personal_memory_page.dart、personal_memory_controller.dart | 新请求只携带已允许且启用内容。停用、忘记、写失败、冷启后再次检查 |
| 偏好提议 | memory/preference_controller.dart、preference_store.dart | 待确认、编辑、接受、拒绝、过期分别验证。已拒绝项按原规则处理，不能进入新上下文 |
| 周摘要 | memory/weekly_summary_controller.dart | 预览、保存、丢弃与空周，核对有效周范围和历史内容 |
| 个性化 | brand/brand_preferences.dart、brand_personalization_page.dart、island_modules_page.dart | 同步或独立头像、模块排序、隐藏、语音振动和开发文本工具在相应入口生效 |
| 通知与规划 | notification_permission.dart、battery_optimization.dart、notify/daily_ritual_trigger.dart | 系统授权、全局开关与单项覆盖分别显示。保存后复查下一次闹钟与免打扰 |
| 联动 | cross_domain_links_page.dart | 展示建议来源、目标对象、确认时间和撤销结果。目标已修改时重读后处理 |
| 显示、健康、隐私 | settings_page.dart、app.dart | 浅深和跟随系统即时生效，冷启保留。健康数据来源、图片发送和语音识别说明与实际服务一致 |
| 小组件 | widget_gallery_page.dart、widgets/widget_preferences.dart、widget_projection_engine.dart | 修改后刷新已放置实例，核对字段、空态、点击深链与后台刷新 |

### 12.2 偏好写入范式

1. 进入页面先读有效设置，失败显示加载错误及重试。编辑值与已存值分开，保留取消出口。单次确认只调用一次控制器，连续修改要按最近一次成功结果更新。
2. 对话窗口现有 8、12、20 档，默认 12。候选阈值 0.3、0.5、0.7，默认 0.5。过期天数 30、90、180，默认 90。测试窗口时查看构造的下一次请求，过期偏好以新产生的候选为样本，旧候选按原到期值。
3. 编辑物品阈值后用刚好到期、差一天、过期、已处理和未定日期样本，核对临期列表、今日页及巡检。待办提醒独立验证 10 分钟、1 小时、1 天、7 天的全局默认和单项覆盖。调整免打扰到 22:00–08:00，测试 21:59、22:00、07:59、08:00。
4. 从系统权限页回应用后重新读取授权。用户设置已保存但系统调度受限时显示具体受限状态，保留重新检查入口。使用真实设备验证通知、精确闹钟及厂商后台限制。
5. 关联页面使用同一份偏好。开发文本工具关掉后同时检查目录、搜索、收藏、最近记录。语言沿计划先行简体中文，保留旧值兼容。界面只展示实际可用选择。

~~~sh
flutter test --no-pub test/settings test/memory test/brand test/widgets test/notify
~~~

### 12.3 早晚报实现顺序（待确认）

1. 从 agent/briefing.dart、chat/chat_controller.dart 的 deliverBriefingIfNeeded、settings/settings_store.dart 的 SettingsBriefingFrequency 和 settings/settings_page.dart 的简报开关着手。建立一份含两种类型的设置。缺新设置时读取旧开关并迁移两份启用状态。设置和对话调用同一写入路径，确认和撤销校验各自针对的配置版本。重复提交只执行一次。
2. 对话历史加载、回前台或到达播报时刻时，先判断当天到点且尚未生成的类型，再读取选中的模块。前台只保留一个到最近播报点的计时，改配置或切换前后台时重算。两份同批生成时复用相同区间的查询。金额按整数分统计，按模块区分空数据和读取失败。
3. 使用当地日期与类型组成稳定去重键，和新简报的历史快照同一次持久化提交。核对已有历史事务能否复用，覆盖播报前后退出、写入失败、并发检查、关闭和恢复。历史今日简报沿用旧卡解析。
4. 新卡片按 E 款和用户排序渲染，复核既有联动建议、待确认订阅账单、记忆周摘要和每日规划入口。回归从日期变化、原记录编辑及简报设置变更后打开历史卡。
5. 用可控时钟测试前台到点、当日恢复、午夜、周月首日、零点边界和同时到点。测试设置重启、旧备份、同份与不同份修改、确认连点、过期撤销、无 AI 及单域读取失败。

## 13. H · 导出、自动备份、清理与恢复

### 13.1 复用现有恢复链路

现有 settings_page.dart 第 2072 行调用 DataOps.inspectBackupJson，第 2134 行调用 restoreBackup。settings/data_ops.dart 第 343 行起共用解码与处理器。storage/storage_service.dart 第 4408 行 inspectBackup 负责检查，第 4760 行 _restoreInTransaction 负责恢复事务。调整展示时保留聊天恢复锁、归档和跨域联动处理器。

1. 选择文件返回取消、读取失败、成功三种不同结果。读取同一份内容供预览和确认。应用切换后台导致内容失效时重新选取。预览列出备份身份、导出时间、格式版本、包含模块、条数和将被覆盖的范围。
2. 先完成 JSON 结构、版本、模块、字段和计数校验。未知版本、损坏内容、缺少必需字段时停在预览前。缺省字段按各模块升级规则处理。用户取消时对比数据和通知均无变化。
3. 预览包含聊天时明确提示当前对话将被覆盖，沿用原确认流程和锁。检查期间有新写入时重新核对影响范围。点确认后禁止并行清理或再次恢复。
4. 根据原处理器一次提交，失败走现有回滚与日志恢复。重启先处理未完成事务，再刷新数据中心、聊天、记忆、今日、提醒及小组件。无法确定结果时先读持久化记录，避免立即再次导入。
5. 导出走 StorageBackupExporter 与系统文件通道，按实际成功反馈。备份中排除密钥、原图内容和模型载荷，核对对话最近 500 条与约 512KB 的现有提示是否与实际截断一致。图片仅引用，异机缺图保留记录和不可用提示。

### 13.2 数据兼容与故障注入

| 样本 | 预览 | 恢复后读取 |
|---|---|---|
| 旧单附件聊天、无图片字段记录 | 数量与源相同 | 一项附件列表，旧记录空图，正文可读 |
| 9 图 3 文件、三图记录 | 展示范围及缺失内容提示 | 元数据顺序正确，原始文件缺失不阻断文本 |
| 待办与日程关联、旧任务动作 | 原模块条数 | linkedTodoId 仍有效，旧起止语义保留 |
| 月季年订阅、周账单和延后状态 | 各模块与实际条数相符 | 已入账关联可查，重扫无重复，延后可恢复 |
| 笔记历史、新旧偏好 | 检查计划纳入的字段 | 当前内容与历史顺序相符，本机轻偏好按原范围处理 |
| 只含部分模块 | 明示范围 | 各模块按现有恢复契约处理，未选范围单独比对 |
| 文件损坏、未来版本 | 错误原因可读 | 所有原数据可查 |
| 模块写入中断、提交后进程退出 | 记录最后成功阶段 | 重启得到完整原集合或完整新集合，检查无部分混合 |

自动备份使用 AutoBackupController 和 AutoBackupStore。先完成新文件写入并验证可读，再按保留数轮转。测试目录满、写到一半、同周期重复触发和部分旧文件损坏。失败保留上一次可用副本。清理沿用 StorageDataClear 与原日志。清理前显示范围，按模块执行后重新核对其他模块、已安排通知、图片引用和聊天缓存。只使用隔离测试数据开展破坏性用例。

~~~sh
flutter test --no-pub test/storage test/settings/data_group_import_test.dart test/settings/data_group_export_test.dart test/settings/data_group_clear_test.dart test/settings/data_group_auto_backup_test.dart test/agent/cross_domain_backup_test.dart
~~~

## 14. I · 工具箱逐项落地

lib/tools/local_tool_registry.dart 的 registerLocalTools 提供 20 个直接注册项，再从 extra/extra_tool_descriptors.dart 接入 14 项。验收表已核对集合和 34 个稳定 ID。原型序号只用于视觉定位。登记到收藏、最近使用和导航参数时使用稳定 ID。

| 原型 | 页面文件，相对 lib/tools | 重点 |
|---|---|---|
| 0–3 | local_tools_page.dart | 单位、自然日间隔、BMI 可选字段、候选选择 |
| 4–5 | kit_finance_tools_page.dart | 元与万元、利率百分数、还款方式、正反推算 |
| 6–7 | kit_life_tools_page.dart | 农历边界、关系链方向与回退 |
| 8–11 | extra/extra_calc_pages.dart | 运算优先级、税额档位、跨日、中文数字 |
| 12–15、17 | extra/extra_life_pages.dart | 字符集、倒计时、随机范围、计分撤销 |
| 16、18 | extra/extra_display_pages.dart | 弹幕退出恢复、尺子校准与双游标 |
| 19–30 | kit_dev_tools_page.dart | 编码、文本和转换的空输入、异常、即时结果与复制 |
| 31–33 | extra/extra_dev_pages.dart | 逐行差异、间距幂等与摩斯双向转换 |

1. 从目录分别测试正常入口、搜索、收藏、最近使用、禁用开发文本组后再打开。重排工具时检查原收藏仍进入同一工具。长标题在大字号下完整可辨。
2. 对照验收表每行运行一次正常值、一次非法或边界值、一次清空。输入错误时保留原值并标注错误，复制按钮只复制当前有效结果。计算型页面继续调用原纯函数，界面只管理输入和展示。
3. 番茄钟检查启动、暂停、继续、重置、后台和离开。extra_life_pages.dart 已有周期 Timer 与 dispose，检查重复进入不叠加回调。弹幕检查 Android 返回、横屏、系统栏和动画释放。尺子用物理参照校准，旋转后再测。
4. 对金额和日期类固定单位、时区和舍入方式。对随机工具断言结果范围、长度和去重条件。文本工具用中文、空格、换行、表情和空值检查编码与复制。工具输入留在本地计算链。

~~~sh
flutter test --no-pub test/tools test/l1_golden
~~~

## 15. J · 整版验收与交接

### 15.1 同版构建

~~~sh
flutter analyze --no-pub
flutter test --no-pub -r expanded
flutter build apk --release --no-pub
shasum -a 256 build/app/outputs/flutter-apk/app-release.apk
flutter devices
~~~

在已连接测试机记录型号、系统、屏幕、已装版本、构建文件摘要和测试时间。先核对正式包 CC 的应用 ID 与签名，再覆盖安装。使用合成测试记录验证增删改，保留原机数据。以下 integration_test 脚本在清洁模拟器运行，先核对其数据初始化与页面定位。redesign_capture_test.dart 与 redesign_sweep_test.dart 重新核对页面清单，再统计覆盖数。将下面的 DEVICE_ID 替换为模拟器标识。

~~~sh
flutter test --no-pub integration_test/app_test.dart -d DEVICE_ID
flutter test --no-pub integration_test/chat_flow_test.dart -d DEVICE_ID
flutter test --no-pub integration_test/tool_flow_test.dart -d DEVICE_ID
~~~

### 15.2 覆盖与证据

- 逐页表每一行都要从实际入口到达。通用状态通过延迟、空数据、非法输入或确认触发。检查浅色和深色、320、360、390dp。全组合为 138 × 2 × 3 = 828 个布局观察点。系统相机等外部界面记录交接与返回，并注明由系统控制的部分。放大字号另查标题、表单、操作栏和长提示。
- 设备按 API 26、33、35、36 登记可用情况。覆盖低版本选择器、部分照片授权、相机、文档、多图峰值、长名称、通知、精确闹钟、键盘、文件导入导出和进程重建。缺设备时登记具体未测场景。
- 分别走新安装、从旧 Hub 升级、旧 JSON 恢复。升级前准备自定义菜单、重复待办、旧日程、旧单附件、季度订阅和已确认账目。升级后记录对应 ID、数量、关联和下一次执行时间。再次启动验证迁移不重复。
- 正式包内逐一打开灵动岛 15 项。用录屏核对进入模块、返回时胶囊持续可见，验证默认轮播及设置冷启回读。照片获授权后触摸滑到末批，覆盖部分授权和多图发送。用同一设备、刷新率和测试数据对比升级前后的冷启耗时、滑动帧间隔和多图发送峰值内存。
- 回归跨模块链路。对话确认新增待办 → 加图片与预估 → 规划保存 → 今日查看 → 晚间复盘。到期订阅 → 延后 → 恢复 → 确认 → 导出恢复 → 再查月汇总。笔记改名与标签同步 → 历史 → 调整保留数 → 恢复。逐步记录操作前后数据。

### 15.3 失败处理和回退

| 发现的问题 | 处置与复验 |
|---|---|
| 视觉与原型差距 | 同主题同尺寸保留对照，定位共享组件或页面，再跑同类页面 |
| 自动化依赖时间或坐标 | 先用独立样本复现，再固定时钟或语义定位，保留业务断言并在原路径复跑 |
| 写入响应中断 | 先按对象 ID 和事务结果读回，确认未写后才重试。已成功只刷新 |
| 新字段读取失败 | 暂停该批写入，用原始副本定位迁移失败字段。修正兼容读取后从旧版重新升级 |
| 需要撤回界面改动 | 按该批文件撤回界面，保留新数据读取能力。先在隔离副本验证旧版本能读新增记录再决定降级 |
| 清理或恢复中断 | 保留日志与原数据，按现有恢复程序完成或回滚。核对完成前暂停进一步清理 |

### 15.4 每批交付记录模板

~~~text
批次 / 日期 / 构建版本 / 代码提交及未提交差异标识
涉及原型键与真实入口
本批完成的用户动作
读写的字段与旧数据兼容约定
执行命令及通过、失败、跳过、未执行数量
设备 / 系统版本 / 主题 / 逻辑宽度 / 字号 / 权限
样本与操作步骤 / 预期 / 实际 / 重启后读数
日志、截图或录屏位置
剩余差距 / 对应失败用例 / 修复后复验结果
下批依赖及可开始的文件
~~~

只有已执行且结果符合预期的场景登记通过。验收表每个键可关联多份环境记录。同一处共享组件通过后，其余模块仍需跑入口和数据差异。最终交接列出通过的键、失败键、未测键及原因，并核对三者去重后合计 138。
