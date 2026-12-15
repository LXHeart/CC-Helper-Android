# PA-3A 实现 P0-C 自动备份、应用内恢复、话题归档备份与跨域联动备份 评审留痕

> 由工作流脚本按记录渲染。运行编号 dwfrun-045c5827-cc16-4ac1-80fc-ce1ce97eb55e（接续自 dwfrun-fc5d5ada-4d6c-427d-8c2e-4606e5938701）。

- 第 1 步：已在 cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/MainActivity.kt:287 接入无参 openDocument，使用 SAF 选择 JSON，在后台经 ContentResolver 严格读取 UTF-8。读取有独立的待回复槽，成功返回原文，用户取消返回 null，失败返回带原因码的平台错误。按工单第 1–2 步共用测试计划新增了 cc_helper_app/test/storage/saf_read_bridge_test.dart:12。
- 第 2 步：已在 cc_helper_app/lib/storage/backup.dart:177、:207、:223 新增 kSafOpenDocumentMethod、SafReadResult 和 readDocumentViaSaf()。读桥原样返回文件文本，仅将 null 视为用户取消，平台异常保留原因码，既有 saveDocumentViaSaf()（同文件第 185 行）未改。共用测试 cc_helper_app/test/storage/saf_read_bridge_test.dart:64、:90、:101 补充了未知平台错误码透传、插件缺失及错误回包的精确断言。
- 第 3 步：完成工单第 3 步：新增 `AutoBackupStore`，在应用文档目录的独立 `auto_backups/` 下按本地时间写入 `cc-helper-backup-YYYYMMDD-HHmmss.json`，通过文件名枚举推导最近备份时间，不新增存储键，也不接入 `clearAll` 槽位。实现复用 `FileRawStore` 的原子写、事务和删除能力，默认保留 4 份并支持 2/4/8 档，写入失败或滚动删除失败均返回原因且不主动删除旧包（`cc_helper_app/lib/storage/auto_backup_store.dart:34-163`）。
- 第 4 步：已在 `cc_helper_app/lib/settings/settings_store.dart:206` 新增自动备份周期与保留份数两个 SharedPreferences 键，并提供闭集读写：周期 `daily/weekly/monthly` 默认 `weekly`，份数 `2/4/8` 默认 `4`（`:217`、`:224`、`:230`、`:576`、`:601`）。新增测试覆盖默认与脏值回退、非法值拒写、SharedPreferences 重载读回，以及两键不进入备份信封或清空槽（`cc_helper_app/test/settings/auto_backup_preferences_test.dart:18`、`:74`、`:89`）。
- 第 5 步：新增自动备份控制器，按每天、每周或每月判断到期，默认每周。设置页数据组进入视口及设置页回前台时检查，到期且数据组可见才弹强确认，确认后将 DataOps.exportBackup() 的 JSON 原文交给 AutoBackupStore 落盘和轮转，取消不生成，失败在数据组显示原因（cc_helper_app/lib/settings/auto_backup_controller.dart:23、:105、:157、:170，cc_helper_app/lib/settings/settings_page.dart:170、:199、:217、:1505）。新增 9 个控制器和页面测试，覆盖周期边界、两个触发时机、取消、并发与后台守卫、精确 22 键、截断标记和失败保留旧包（cc_helper_app/test/settings/data_group_auto_backup_test.dart:134、:202、:259、:290、:314、:338、:365、:381）。（偏离：依主会话 2026-12-14 对提问 dwfq-9a456ead-1 的工程处置，前台检查限定于已挂载且当前可见的设置页。设置页未打开时不会被询问，数据组不在视口时回前台只检查状态。此边界未经用户另行拍板，已在 cc_helper_app/lib/settings/settings_page.dart:174 的挂钩处注明。未改 app.dart 或对话页 onAppResumed，保留原有提醒扫描、简报和晨间仪式时序。）
- 第 6 步：设置页数据组新增常驻「自动备份」行，显示上次备份时间、实际保留份数和换机导出提醒。到期或从未备份时可点按重新发起强确认，失败时显示中文原因，对话截断时注明「最近 500 条、约 512KB 以内」（cc_helper_app/lib/settings/settings_page.dart:1511、:1689）。周期和保留份数可在同组选择，保存后立即重算到期状态，写入失败保留原选项，调低上限后等下次确认生成再清理旧包（cc_helper_app/lib/settings/settings_page.dart:1522、:1543、:1713，cc_helper_app/lib/settings/auto_backup_controller.dart:124、:129、:133）。（偏离：工单步骤漏列周期和保留份数选择行，文件清单与测试计划有列明（docs/development/personal-agent-2026-12-10/workorders/PA-3A.md:57、:78、:98）。依主会话 2026-12-14 对提问 dwfq-9a456ead-2 的工程处置，将两个选择行和对应测试并入第 6 步。产品依据为设计文档 docs/android/requirements/personal-agent-design-2026-12-10.md:235-236 已定的 Q1、Q2。）
- 第 7 步：完成第 7 步的备份预检与整库恢复。StorageService 在既有写队列和 RawStore 目录事务内执行快照、串行写入和失败回滚，逐键返回条数、缺失状态及截断信息，存储层未新增 agent 依赖（cc_helper_app/lib/storage/storage_service.dart:3997、:4006、:4260，cc_helper_app/lib/storage/restore_snapshot.dart:42、:133）。新增测试覆盖 22 键逐键损坏拒写、历史版本迁移、缺键保留、定时任务 consumedThrough、对话和联动注入、快照故障、回滚及并发写入（cc_helper_app/test/storage/restore_backup_test.dart:252、:310、:363、:421、:451、:472、:522、:541、:665、:733）。（偏离：经主会话 2026-12-15 对提问 dwfq-9a456ead-3 的工程处置，补修既有冷启动丢联动记录缺陷。主会话核实 480f6583 加入联动持久化时漏改了主信封投影，原测试只换仓储、仍用同一会话（cc_helper_app/test/agent/cross_domain_test.dart:367–391）。本步在 _loadNow 仅按 containsKey 透传 crossDomainLinks 原值，缺键不补空表，坏行留给后续严格校验（cc_helper_app/lib/storage/storage_service.dart:2818–2820）。；经主会话同日对 dwfq-9a456ead-3 的工程处置，在工单文件表所列改动外增加两处恢复专用守卫。_loadNow 恢复重读时保持先前读态，允许并发 commit 和直接 save 排队。嵌套 commit 暂缓变更通知，写入结束后无论成功、回滚成功或回滚失败均统一刷新，finally 复位。未改 save 和清空代码（cc_helper_app/lib/storage/storage_service.dart:2732–2734、:3092、:4006–4018、:4289、:4345）。）
- 第 8 步：完成第 8 步。DataOps 新增 inspectBackupJson 和 restoreBackup，共用逐键校验，返回导出时间、键数、各域条数、缺键状态、截断提示及失败原因（cc_helper_app/lib/settings/data_ops.dart:84、:138、:173、:255、:259）。恢复入口复用对话页的历史源，联动记录逐行严格解析、按 id 写入并回读核对，发现丢失或内容不符即触发整库回滚（cc_helper_app/lib/settings/data_ops.dart:204、:271、:402、:435、:441、:455）。（偏离：依据主会话 2026-12-15 对 dwfq-9a456ead-6 的工程处置，在原定联动 upsert 后新增主信封回读，按 id 核对包内记录和本机独有记录。若仓储因上限裁掉记录，按 crossDomainLinksLimitExceeded 触发整库回滚。预检保持只读备份原文，未提前读取本机判定超限。未改仓储 save 或裁剪策略（cc_helper_app/lib/settings/data_ops.dart:402、:435、:441、:450、:455）。；依据主会话 2026-12-15 对 dwfq-9a456ead-7 的工程处置，联动写入时用局部 StorageSession 包装同一 StorageService，复用原队列和 RawStore，避免在恢复临界区内等待排在其后的共享会话重载。未更换应用共享会话或对话源（cc_helper_app/lib/settings/data_ops.dart:432，cc_helper_app/lib/storage/storage_session.dart:67–79、:121–135）。）
- 第 9 步：设置页「导出数据」旁已新增「导入备份恢复」。入口先提示覆盖风险，仅通过系统文件选择器读取备份，校验通过后列出导出时间、键数和各域摘要，用户确认后才执行恢复（cc_helper_app/lib/settings/settings_page.dart:1469、:1512、:2061–2112，cc_helper_app/lib/settings/data_ops.dart:263–286）。结果单逐键显示恢复条数、缺键或失败原因，并固定提示「密钥不在备份中，恢复后需重新配置」（cc_helper_app/lib/settings/settings_page.dart:2838–2884）。（偏离：按主会话 2026-12-15 对 dwfq-9a456ead-9 的工程处置，先删除导出行与通道选择单的旧恢复说明，推迟「联动记录已包含在内」到第 11 步。工单 docs/development/personal-agent-2026-12-10/workorders/PA-3A.md:83、:100 与 :115 的时点要求冲突，设计 docs/android/requirements/personal-agent-design-2026-12-10.md:160、:169 禁止提前承诺，当前导出尚未包含联动键（cc_helper_app/lib/storage/storage_service.dart:3932–3975）。两条独立文案测试都已写入，后一条待第 11 步满足。按同一答复的授权，仅改清单外 cc_helper_app/test/storage/chat_history_backup_test.dart 原第 19–21 行的过期注释，现为 :19–20，未改断言。；按主会话 2026-12-15 对 dwfq-9a456ead-10 的工程处置，补入原第 9 步未明列的在途对话检查、确认后语音防迟到处理及成功后的界面刷新。SAF 读取和错误转写放在 DataOps，界面只根据预检和实际恢复状态执行这些动作（cc_helper_app/lib/settings/data_ops.dart:102–107、:263–278，cc_helper_app/lib/settings/settings_page.dart:2083–2153）。未改旧对话控制器或附件缓存。；按主会话 2026-12-15 对 dwfq-9a456ead-11 的工程处置，提前写入仅恢复归档的刷新用例。用真实归档源和生产导出提取 chat.archives，经模拟 SAF 走生产恢复路径，不猜测索引格式，不跳过用例（cc_helper_app/test/settings/data_group_import_test.dart:496–535）。该用例待第 14–15 步满足。上述三项均为主会话工程处置，未经用户另行拍板。）
- 第 10 步：第 10 步已完成。StorageService.exportBackup() 在原写队列内读取主信封，逐行严格校验 crossDomainLinks，按原顺序和字段导出，缺键导出空数组，坏行或超过 200 条时整包失败并返回 crossDomainLinksReadFailed（cc_helper_app/lib/storage/storage_service.dart:3788、:3938–3948、:3992）。备份契约和精确键集已递进到 23 键，DataOps 已补中文原因，手动和自动备份使用同一导出路径（cc_helper_app/lib/storage/backup.dart:11、:144，cc_helper_app/lib/settings/data_ops.dart:248–254、:367–368）。（偏离：依主会话 2026-12-15 对提问 -12 的工程处置，在工单文件表外新增纯 Dart 文件 cc_helper_app/lib/storage/cross_domain_link.dart。为满足工单 docs/development/personal-agent-2026-12-10/workorders/PA-3A.md:79、:82 的分层和直接调用要求，原样搬迁三个模型，由 cc_helper_app/lib/agent/cross_domain.dart:40、:52 引入并转出。仓储 maxRecords 改用共享常量，list、save 行为不变（:115、:118、:140）。仓储允许超过 200 条全待确认记录，导出端按主会话处置拒绝超限整包，不截断或改写本机记录（cc_helper_app/lib/storage/storage_service.dart:3938–3948）。；依主会话 2026-12-15 对提问 -13 的工程处置，同步改动工单文件表外的十份既有回归文件，详见交接清单。仅递进精确键数、键集、说明和金样本投影，保留通道行为断言与原始 fixture。工单 :96 的不改写通道断言约束第 1–2 步，:102、:130–132 要求落键时同步维护精确断言。；依主会话 2026-12-15 对提问 -14 的工程处置，备份严格解析将设计 docs/android/requirements/personal-agent-design-2026-12-10.md:157 列出的 11 个字段作为闭集，拒绝额外字段，三个可空字段显式 null 可原样导出。共享解析同时供已有恢复处理器使用，避免导出和恢复接受范围漂移（cc_helper_app/lib/storage/cross_domain_link.dart:201、:217，cc_helper_app/lib/settings/data_ops.dart:423、:436、:459）。以上处置均未经用户另行拍板。）
- 第 11 步：第 11 步已补齐「导出数据」行的「联动记录已包含在内」，保留对话范围和排除项（cc_helper_app/lib/settings/settings_page.dart:1504–1506）。沿用已有严格校验与按 id 覆盖的恢复链（cc_helper_app/lib/settings/data_ops.dart:421–471），补写五状态整包往返、重复导入、非法记录整库拒写及不重跑规则、不补建待办的测试（cc_helper_app/test/agent/cross_domain_backup_test.dart:294、:364、:617）。按统一纪律，测试尚未执行。（偏离：依据主会话 2026-12-15 对提问 -15 的工程处置，在工单文件表列出的符号之外增加公开测试键 debugCrossDomainRuleObserverKey 和私有观察函数，并在三个候选函数入口加调试断言（cc_helper_app/lib/agent/cross_domain.dart:235–240、:253、:273、:296）。工单 docs/development/personal-agent-2026-12-10/workorders/PA-3A.md:101 要求直接断言规则执行计数，现有恢复链不使用引擎，三个候选函数也没有计数接口。观察回调仅从当前 Zone 读取，发布构建去掉断言，未改规则结果、仓储和对话入口。此工程处置未经用户另行拍板。）
- 第 12 步：第 12 步已在「清空全部数据」强确认的「会被清掉」行中，于「个人记忆」后补上「联动记录」（cc_helper_app/lib/settings/settings_page.dart:2396）。同步更新了布局测试的全文断言，并新增清空后核对仓储、主信封和再次导出结果的行为用例。清空逻辑和两行「不会被清掉」文案均未改。（偏离：按主会话 2026-12-15 对提问 -16 的工程处置，修改了工单文件表外的 cc_helper_app/test/settings/settings_b_layout_test.dart:240。这里逐字匹配旧文案，须按工单 docs/development/personal-agent-2026-12-10/workorders/PA-3A.md:84、:92 同步更新。只改字符串，保留 find.text 全文断言。该处置未经用户另行拍板。）
- 第 13 步：第 13 步已复核开工提交 `1f87f11b` 的 22 键和段一的 23 键，唯一新增项是 `crossDomainLinks`。已同步 `cc_helper_app/lib/storage/backup.dart:11`、`:28` 和 `docs/android/requirements/personal-agent-design-2026-12-10.md:192–214`，将归档接入后的 24 键标为预期。补充了源键集合、旧包缺键保留和整包恢复计数断言，尚未执行测试。（偏离：§1.7 内的算式、表题与对账段随表同步。原文把三键落地后的 23 键写成最终值，单改表格会造成同节矛盾。按主会话 2026-12-15 对提问 -17 的工程处置同步修正，未经用户另行拍板。设计文档其他小节、章节一览、附录三和 plan.json 均未改。）
- 归档接入前的 23 键检查：归档接入前的 23 键检查通过，工具 77 / 备份键 23 / 清空槽 15 / journal v9 / ModuleKey 9 / 数据中心模块 8，三处测试计数一致，6 个文件定向测试通过。
- 第 14 步：第 14 步已在导出队列中加入 `chat.archives`，逐个校验索引引用的话题，按归档顺序保留最新 10 个，复用当前对话的清洗规则，并按含索引副本的 512 KiB 总量从最旧整话题裁剪。索引或任一话题读取失败、损坏或部分损坏时，整包返回 `chatArchivesReadFailed`（cc_helper_app/lib/storage/storage_service.dart:3759、:3980–3984、:4031，cc_helper_app/lib/storage/chat_backup.dart:141、:242–318）。已更新备份契约、归档注释和第一章口径表，只读计数实测为 24 键（cc_helper_app/lib/storage/backup.dart:11、:30–32，cc_helper_app/lib/storage/envelope.dart:23、:171、:318–327，docs/android/requirements/personal-agent-design-2026-12-10.md:200–214）。（偏离：按主会话 2026-12-15 对提问 -18 的工程处置，原 `sanitizeChatBackupEnvelope` 的签名和行为保留。归档改用 `sanitizeChatArchiveEnvelope`，两者共用 `_sanitizeChatEnvelope`，只让当前对话执行按体积丢单条的逻辑，避免违背工单第 14 步的整话题裁剪要求。新增 `chatArchiveTruncation` 三态和 `chatArchivesTruncated` 布尔读口，存储层和 DataOps 均可区分因体积遗漏部分或全部话题，最后一个也放不下时仍导出合法空归档信封（docs/development/personal-agent-2026-12-10/workorders/PA-3A.md:60、:86、:163，cc_helper_app/lib/storage/chat_backup.dart:136–144、:205、:312–318，cc_helper_app/lib/storage/storage_service.dart:472、:4040，cc_helper_app/lib/settings/data_ops.dart:85–89、:268）。；按主会话 2026-12-15 对提问 -19 的工程处置，沿用 -13 的授权，同步十份既有回归文件的精确数字、集合、说明和 JS 金样本排除清单，原 fixture 和既有通道行为断言未改（docs/development/personal-agent-2026-12-10/workorders/PA-3A.md:92、:102、:130–132，cc_helper_app/test/l1_golden/storage_runner.dart:163–167）。完整往返用例已递进到 24 键，段一的 23 键逐键损坏测试仍保留，归档生产恢复处理器的注入和坏归档恢复断言交给第 15 步，未添加空实现或跳过用例（cc_helper_app/test/storage/restore_backup_test.dart:25–26、:135–164、:283、:329–337、:428–483）。；按主会话 2026-12-15 对提问 -20 的工程处置，归档顺序取 P1-8 索引顺序。原实现将最新摘要插到首位，`updatedAt` 仅代表末条消息时间（cc_helper_app/lib/agent/chat_history.dart:191、:852–875）。索引副本嵌在 `chat.archives.index`，摘要保留原标题，按实际保留条目投影首末时间与条数。读取时原件少于原摘要条数判损坏，多于摘要时按原件导出。索引缺席为合法空归档，未被索引引用的孤儿文件不导出、不判损坏（cc_helper_app/lib/storage/chat_backup.dart:226–242、:272–312，cc_helper_app/lib/storage/storage_service.dart:3759–3772）。以上三项均为主会话工程处置，未经用户另行拍板。）
- 第 15 步：完成第 15 步。归档恢复逐个校验话题及索引副本，损坏时整库拒写，通过后按实际条目重建索引，同 id 覆盖并保留本机独有话题（cc_helper_app/lib/storage/chat_backup.dart:421、cc_helper_app/lib/settings/data_ops.dart:464）。设置页和归档页已同步备份范围，清空全部确认单明确保留归档话题，手动与自动备份也会提示因体积遗漏的话题（cc_helper_app/lib/settings/settings_page.dart:1720、:1811、:1828、:2216、:2404，cc_helper_app/lib/chat/chat_archives_page.dart:118）。（偏离：依主会话 2026-12-15 对提问 -21 的工程处置，补改文件表漏列的第三处归档过渡文案与文件头注释（cc_helper_app/lib/chat/chat_archives_page.dart:12、:118），以及两处逐字断言（cc_helper_app/test/chat/chat_multi_session_test.dart:1859、:2577）。工单 docs/development/personal-agent-2026-12-10/workorders/PA-3A.md:62、:87 只列了设置页两句，归档页原说明会与之矛盾。未改归档数量提醒及删除行为。；依主会话同日对提问 -22 的工程处置，补定工单第 15 步未明写的合并和排序规则。包内同 id 覆盖，保留本机独有文件和索引行，空归档不写归档文件或索引。索引副本先在内存校验和核对，正文写完后一次发布重建索引。按 P1-8 归档 id 的微秒和序号倒序合并，无法解析时排在末尾并保持基础顺序。超出上限仍全量校验，按导出规则裁剪并向用户披露。依据为 docs/android/requirements/personal-agent-design-2026-12-10.md:138、:145–148、:168、:238、:241、:243 与 cc_helper_app/lib/agent/chat_history.dart:852、:902–904。两项工程处置均未经用户另行拍板。；按第 14 步交接及主会话对提问 -18、-21 的处置，在本步三处静态文案外接入手动和自动备份的体积裁剪提示（cc_helper_app/lib/settings/data_ops.dart:92、cc_helper_app/lib/settings/auto_backup_controller.dart:98、:214、:244、cc_helper_app/lib/settings/settings_page.dart:1720、:2216）。按 -22 将第 9 步提前写入的归档结果断言从「条」改为「个」，并逐字断言合并范围（cc_helper_app/test/settings/data_group_import_test.dart:523、:526）。）
- 第 16 步：已在 docs/android/requirements/personal-agent-design-2026-12-10.md:245–275 新增第一章 §1.10，保留旧机导出、新机通过 SAF 导入、确认恢复及重启后逐项比对的步骤。八个业务域、聊天历史、归档话题和联动记录均逐项标为“未走查”，自动备份整包大小和恢复快照开销均标为“未实测”。
## 正确性评审
- 范围核对｜通过。执行 git status --porcelain 和 git diff --stat，看到 24 个已跟踪文件变化及 13 个未跟踪文件。除题列文件外还有工作流总账和评审记录，评审只以题列改动及其调用依赖为依据。
- 口径核对｜通过。执行 node docs/development/personal-agent-2026-12-10/tools/census.mjs --expect '{"tools":[77,78],"backupKeys":24,"clearSlots":15,"journalVersion":9,"moduleKeys":9,"dataCenterModules":8}'，退出码 0，输出 ok=true、nailsConsistent=true、counted={"tools":77,"backupKeys":24,"clearSlots":15,"journalVersion":9,"moduleKeys":9,"dataCenterModules":8}、mismatches=[]。
- 未改文件核对｜通过。执行 git rev-parse --short HEAD && git diff -- cc_helper_app/lib/core_logic/core/core.dart cc_helper_app/pubspec.yaml cc_helper_app/lib/settings/cross_domain_links_page.dart cc_helper_app/lib/chat/chat_controller.dart cc_helper_app/lib/agent/chat_history.dart cc_helper_app/lib/app.dart，仅输出 1f87f11b，六处均无差异。
- 设计 1.4① 不说谎｜不通过。cc_helper_app/lib/storage/storage_service.dart:3987、4032 与 cc_helper_app/lib/storage/auto_backup_store.dart:123-134 会把恢复入口拒收的坏包算作成功并参与轮转，另见 C1、C9、C11。
- 设计 1.4② 先校验且不留半份库｜不通过。cc_helper_app/lib/storage/storage_service.dart:4190-4217、4340-4398 未挡住物品坏时间，历史追加也未全程互斥，遗留快照无启动恢复，见 C2、C3、C4。
- 设计 1.4③ 恢复前强确认｜通过。cc_helper_app/lib/settings/settings_page.dart:2081-2116 在预检后列导出时间、键数和摘要，取消直接返回。
- 设计 1.4④ 密钥不进备份或恢复｜通过。cc_helper_app/lib/core_logic/core/core.dart:1264-1281、cc_helper_app/lib/storage/storage_service.dart:3993-4031、4113-4116 均未列密钥，cc_helper_app/lib/settings/settings_page.dart:2878-2881 固定提示重新配置。
- 设计 1.4⑤ 不静默写库｜不通过。cc_helper_app/lib/storage/storage_service.dart:4071-4074 的全域通知会经 cc_helper_app/lib/notify/reminder_engine.dart:93-98 触发缺席待办域的台账写入，见 C5。
- 设计 1.4⑥ 两个新键与文案一致｜通过。cc_helper_app/lib/storage/storage_service.dart:4030-4031 已加入两键，cc_helper_app/lib/settings/settings_page.dart:1504-1506、1811、1828 已替换对应说明。
- 设计 1.4⑦ 系统备份不背书｜通过。cc_helper_app/lib/settings/settings_page.dart:2718-2737 保留原说明，系统备份是否包含业务数据仍取决于系统设置。
- 明确不做① 云端备份、云同步和多端同步｜通过。cc_helper_app/lib/settings/auto_backup_controller.dart:222-239 只把导出原文交给本机目录。
- 明确不做② 常驻后台服务与新增系统定时｜通过。cc_helper_app/lib/settings/settings_page.dart:170-184、198-217 仅在前台页面事件下检查，无后台注册。
- 明确不做③ 小程序 JSON 导入｜通过。cc_helper_app/lib/storage/storage_service.dart:4092-4117 只认应用现有版本和已知负载键，未引入小程序转换器。
- 明确不做④ 包加密或密码保护｜通过。cc_helper_app/lib/storage/auto_backup_store.dart:122-125 直接写入 JSON 原文。
- 明确不做⑤ 执行记录进备份｜通过。cc_helper_app/lib/storage/storage_service.dart:4023-4031 沿用原有任务信封，只追加联动和归档，未新增执行记录键。
- 明确不做⑥ 高版本转换｜通过。cc_helper_app/lib/storage/storage_service.dart:4097-4103 对高版本返回 futureVersion。
- 明确不做⑦ 新工具｜通过。cc_helper_app/test/agent/tool_registry_test.dart:115-119 钉住 77，计数脚本读取各工具文件得到 77。
- 明确不做⑧ 新清空槽｜通过。cc_helper_app/lib/storage/storage_service.dart:191-207 仍为 15 槽，联动随 main，归档不在槽表。
- 明确不做⑨ journal 递版｜通过。cc_helper_app/lib/storage/storage_service.dart:215 仍为 9。
- 明确不做⑩ 改动 ModuleKey 或数据中心模块｜通过。cc_helper_app/lib/storage/backup.dart:67-94 与 cc_helper_app/lib/data_center/data_center_models.dart:19-56 分别为 9 和 8。
- 明确不做⑪ 改动本机数据声明｜通过。git diff -- cc_helper_app/lib/settings/settings_page.dart cc_helper_app/lib/settings/data_ops.dart 的设置页差异未涉及 cc_helper_app/lib/settings/settings_page.dart:2718-2737。
- 明确不做⑫ 改动核心 11 键源｜通过。cc_helper_app/lib/core_logic/core/core.dart:1264-1281 没有改动。
- 明确不做⑬ 剪贴板恢复｜通过。cc_helper_app/lib/settings/data_ops.dart:305-320 仅调用 readDocumentViaSaf。
- 明确不做⑭ 新增或重构联动记录页｜通过。cc_helper_app/lib/settings/settings_page.dart:1065-1069 沿用现有入口，联动记录页无差异。
- 分层与日志｜通过。cc_helper_app/lib/settings/settings_page.dart:2067-2082、2135 通过 DataOps 操作，cc_helper_app/lib/storage/storage_service.dart:51-85 没有反向导入 agent，核心层无变更。新增通道在 cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/MainActivity.kt:337-353 仅返回固定原因，未见本批新增日志打印备份正文或密钥。
- 步骤 1.1 原生方法分发｜通过。cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/MainActivity.kt:150-156 在既有通道分别分发读写。
- 步骤 1.2 系统选择器｜通过。cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/MainActivity.kt:292 使用 ACTION_OPEN_DOCUMENT。
- 步骤 1.3 可打开文件约束｜通过。cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/MainActivity.kt:293 添加 CATEGORY_OPENABLE。
- 步骤 1.4 JSON 类型｜通过。cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/MainActivity.kt:294、750 使用 application/json。
- 步骤 1.5 临时读取授权｜通过。cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/MainActivity.kt:295 添加读取授权标志。
- 步骤 1.6 UTF-8 读取｜通过。cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/MainActivity.kt:324-335 经 ContentResolver 读入严格 UTF-8 文本。
- 步骤 1.7 取消与异常分态｜通过。cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/MainActivity.kt:308-319、337-353 取消回 null，读取异常回原因码。
- 步骤 1.8 读写单飞隔离｜通过。cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/MainActivity.kt:111-114、287-291、745-747 使用两个独立 pending 槽和请求码。
- 步骤 2.1 Dart 方法常量和读桥｜通过。cc_helper_app/lib/storage/backup.dart:182、228-231 调用 openDocument。
- 步骤 2.2 成功原文、取消、失败三态｜通过。cc_helper_app/lib/storage/backup.dart:211-241 区分 null、字符串和异常，cc_helper_app/test/storage/saf_read_bridge_test.dart:14-101 有对应断言。
- 步骤 2.3 既有写通道｜通过。cc_helper_app/lib/storage/backup.dart:190-209 沿用 createDocument，git diff -- cc_helper_app/test 仅将写桥测试的数字和说明对齐到 24，逐字比较仍在。
- 步骤 3.1 私有目录与附件隔离｜通过。cc_helper_app/lib/storage/auto_backup_store.dart:35-41、147-155 选应用文档目录下独立 auto_backups 子目录。
- 步骤 3.2 清空保留自动备份｜通过。cc_helper_app/test/storage/auto_backup_store_test.dart:252-256 断言清空后原包和时间仍在，清空确认单的范围披露另见 C10。
- 步骤 3.3 时间文件名与原子写｜通过。cc_helper_app/lib/storage/auto_backup_store.dart:52-59、123 配合 cc_helper_app/lib/storage/file_raw_store.dart:44、124-132 生成秒级文件名并临时写后重命名。
- 步骤 3.4 枚举推导上次时间｜通过。cc_helper_app/lib/storage/auto_backup_store.dart:25-31、61-91 对合法文件名反解并倒序，不新增时间键。
- 步骤 3.5 保留份数与滚动顺序｜通过。cc_helper_app/lib/storage/auto_backup_store.dart:43-47、126-135 默认 4，支持 2、4、8，按时间删最旧。
- 步骤 3.6 删除范围｜通过。cc_helper_app/lib/storage/auto_backup_store.dart:129-133、147-162 限定子目录和普通备份文件，cc_helper_app/test/storage/auto_backup_store_test.dart:160-194 覆盖其他文件和链接。
- 步骤 4.1 周期轻偏好｜通过。cc_helper_app/lib/settings/settings_store.dart:206、217-224、576-598 仅接受 daily、weekly、monthly，默认 weekly。
- 步骤 4.2 份数轻偏好｜通过。cc_helper_app/lib/settings/settings_store.dart:212-213、227-230、601-624 仅接受 2、4、8，默认 4。
- 步骤 4.3 持久化与备份隔离｜通过。cc_helper_app/test/settings/auto_backup_preferences_test.dart:74-118 包含 SharedPreferences 重载读回和备份、清空槽排除断言。
- 步骤 5.1 前台到期触发｜通过。按工单第 177 行允许的设置页询问方案，cc_helper_app/lib/settings/settings_page.dart:170-184、215-217 在设置页回前台检查，数据组可见时才询问。
- 步骤 5.2 进入数据组检查｜通过。cc_helper_app/lib/settings/settings_page.dart:148-159、198-205、346-357 监听选中、布局和滚动结束，按视口可见性触发。
- 步骤 5.3 周期边界｜通过。cc_helper_app/lib/settings/auto_backup_controller.dart:35-52 覆盖无记录、一天、七天和次月月末钳制。
- 步骤 5.4 强确认先于生成｜通过。cc_helper_app/lib/settings/settings_page.dart:217-231 使用 showStrongConfirm，cc_helper_app/lib/settings/auto_backup_controller.dart:219-226 仅确认后才导出。
- 步骤 5.5 取消不生成｜通过。cc_helper_app/lib/settings/auto_backup_controller.dart:220 取消立即返回，cc_helper_app/test/settings/data_group_auto_backup_test.dart:329-358 有双触发及退后台断言。
- 步骤 5.6 与手动同一产物｜通过。cc_helper_app/lib/settings/auto_backup_controller.dart:222-239 直传 DataOps 导出的 JSON，cc_helper_app/test/settings/data_group_auto_backup_test.dart:277-324 精确比对 24 键。
- 步骤 5.7 成功落盘再删旧｜通过。cc_helper_app/lib/storage/auto_backup_store.dart:122-134 写入返回成功后才轮转。
- 步骤 5.8 生成失败如实上报并保留可用包｜不通过。cc_helper_app/lib/storage/storage_service.dart:3823-3826、3987、4032-4035 没有把恢复侧拒收的坏主表判为失败，见 C1。
- 步骤 5.9 不引入后台任务且保持提醒、简报与晨间仪式时序｜通过。cc_helper_app/lib/chat/chat_controller.dart:3562-3577 和 cc_helper_app/lib/chat/chat_page.dart:231-237 保持原有调用顺序及生命周期检查。
- 步骤 6.1 自动备份状态行｜通过。cc_helper_app/lib/settings/settings_page.dart:1521-1530 新增独立行并区分失败颜色及重试入口。
- 步骤 6.2 时间和实际份数｜通过。cc_helper_app/lib/settings/settings_page.dart:1702-1716 显示本地分钟级时间和目录实际份数。
- 步骤 6.3 导出提醒｜通过。cc_helper_app/lib/settings/settings_page.dart:1722-1724 成功后显示换机用分享或文件保存建议。
- 步骤 6.4 到期和从未备份文案｜通过。cc_helper_app/lib/settings/settings_page.dart:1708-1713 分别显示从未备份、已过天数和点按入口。
- 步骤 6.5 失败原因转写｜通过。cc_helper_app/lib/settings/data_ops.dart:389-427 与 cc_helper_app/lib/settings/auto_backup_controller.dart:246-254 将域错误及文件错误转成中文。
- 步骤 6.6 条数和体积截断｜通过。cc_helper_app/lib/storage/storage_service.dart:3919-3920 和 cc_helper_app/lib/settings/settings_page.dart:1717-1721 透传列表截断并说明最近 500 条、约 512KB 以内。
- 步骤 6.7 单条正文截断披露｜不通过。cc_helper_app/lib/storage/chat_backup.dart:171-194、493-494 未把单条截断传入状态，见 C9。
- 步骤 7.1 存储层参数和依赖方向｜通过。cc_helper_app/lib/storage/storage_service.dart:51-85、4064-4069 只接已解码对象和处理器，未引用 agent 类型。
- 步骤 7.2 整体入队与目录事务｜通过。cc_helper_app/lib/storage/storage_service.dart:4068-4070、4144-4148 把校验、快照和读写放进既有队列及目录事务。
- 步骤 7.3 避免重入死锁｜通过。cc_helper_app/lib/storage/queue.dart:95-101 仅当前任务嵌套提交直跑，cc_helper_app/lib/settings/data_ops.dart:557-565 避免等待共享会话后排的重载。
- 步骤 7.4 所有并发用户写均不被覆盖｜不通过。cc_helper_app/lib/agent/chat_history.dart:518-558 与 cc_helper_app/lib/storage/storage_service.dart:4340-4394 分属独立写链，见 C3。
- 步骤 7.5 JSON 必须可解析且为对象｜通过。cc_helper_app/lib/storage/storage_service.dart:489-495、4092-4094 拒绝非 JSON 和非对象。
- 步骤 7.6 版本识别和拒绝高版本｜通过。cc_helper_app/lib/storage/storage_service.dart:4097-4103 检查正整数及最大版本，cc_helper_app/lib/storage/migrate.dart:89 当前为 5。
- 步骤 7.7 低版本兼容与转换失败拒绝｜通过。cc_helper_app/lib/storage/storage_service.dart:4203-4215、4255-4263 只取迁移后的在场键，cc_helper_app/test/storage/restore_backup_test.dart:408-421、952-975 枚举老版待办及主信封。
- 步骤 7.8 任一已判坏键均在写盘前拒绝｜通过。cc_helper_app/lib/storage/storage_service.dart:4128-4148 校验循环失败直接返回，结束后才进入本机事务。
- 步骤 7.9 主信封按严格读侧校验｜不通过。cc_helper_app/lib/storage/storage_service.dart:4190-4217 对可导致实际读端抛错的时间值放行，见 C2。
- 步骤 7.10 待办、笔记、习惯、日程和睡眠最严读态｜通过。cc_helper_app/lib/storage/storage_service.dart:4258-4263、4282-4297 用内存后端复用相应 Store.loadState 与 isReadError。
- 步骤 7.11 个人记忆、偏好和周摘要读态｜通过。cc_helper_app/lib/storage/storage_service.dart:4264-4281 分别要求 readable 后才返回规范化信封。
- 步骤 7.12 预算与订阅、定时任务读态｜通过。cc_helper_app/lib/storage/storage_service.dart:4298-4312 调用对应 Store 并拒绝错误态。
- 步骤 7.13 活动对话校验｜通过。cc_helper_app/lib/storage/storage_service.dart:527-548 复用 sanitizeChatBackupEnvelope，损坏时调用同一源记录 lastError，并复核时间范围。
- 步骤 7.14 联动严格校验｜通过。cc_helper_app/lib/settings/data_ops.dart:537-542 经处理器注入严格解析，cc_helper_app/lib/storage/cross_domain_link.dart:217-239 任一坏行即拒绝。
- 步骤 7.15 整库快照及失败拒绝｜通过。cc_helper_app/lib/storage/restore_snapshot.dart:57-128 捕获主库、影子、独立键、对话、现有及新增归档，快照写入并回读一致才返回。
- 步骤 7.16 逐键串行原子写｜通过。cc_helper_app/lib/storage/storage_service.dart:4160-4173、4349-4384 合并主信封后逐键等待处理器，cc_helper_app/lib/storage/file_raw_store.dart:117-132 采用临时文件原子替换。
- 步骤 7.17 任何必要写盘失败都回滚｜不通过。cc_helper_app/lib/storage/storage_service.dart:3002-3007 忽略联动上行链路的影子写失败，见 C11。
- 步骤 7.18 已捕获错误按快照逆序回滚｜通过。cc_helper_app/lib/storage/restore_snapshot.dart:133-156 逆序还原尝试过的键并逐个回读，cc_helper_app/lib/storage/storage_service.dart:4392-4401 区分成功和失败。
- 步骤 7.19 回滚失败后的半库隔离｜不通过。cc_helper_app/lib/storage/storage_service.dart:2728-2733、4395-4398 仅进程内闸门生效，见 C4。
- 步骤 7.20 结果聚合｜通过。cc_helper_app/lib/storage/storage_service.dart:628-658 区分已校验、已恢复、失败、缺键，失败不显示成功条数。
- 步骤 7.21 缺键保留及说明｜不通过。cc_helper_app/lib/storage/storage_service.dart:611、4096、4071-4074 虽逐键标缺席，生产监听可能继续改写未覆盖待办，见 C5。
- 步骤 7.22 不走清空流程｜通过。cc_helper_app/lib/storage/storage_service.dart:4323-4330 仅读清空日志判断是否阻塞，cc_helper_app/test/storage/restore_backup_test.dart:497-505、920 有未新增清空日志断言。
- 步骤 7.23 自动化用例存在性｜通过。cc_helper_app/test/storage/restore_backup_test.dart:269-357、359-422、453-475、541-550、553-581、797-862、864-921 分别提供逐键零写入、版本、缺键、重复恢复、回滚及排队记账断言。此项只核对代码。
- 步骤 7.24 定时任务交接｜通过。cc_helper_app/lib/storage/restore_snapshot.dart:19、cc_helper_app/lib/storage/envelope.dart:424、cc_helper_app/lib/storage/storage_service.dart:4026-4029、4307-4312 对应 scheduledTasks 及本机 StorageKeys.scheduledTasks。
- 步骤 7.25 进度与草稿隔离｜通过。cc_helper_app/lib/storage/scheduled_task_store.dart:202-209、cc_helper_app/lib/core_logic/scheduled_task/scheduled_task.dart:620-634 以 v1 的 version、tasks、updatedAt 重建信封，cc_helper_app/test/storage/restore_backup_test.dart:583-602 核对 consumedThrough 保留、草稿和 nextRunAt 排除。
- 步骤 8.1 预检时间、键数和逐域摘要｜通过。cc_helper_app/lib/settings/data_ops.dart:111-118、201-205、324-335 分别提供 exportedAt、keyCount 和逐域行。
- 步骤 8.2 组装处理器与执行入口｜通过。cc_helper_app/lib/settings/data_ops.dart:331-355 注入联动、对话及归档，存储侧独立键由 cc_helper_app/lib/storage/storage_service.dart:4154-4174 组装。
- 步骤 8.3 复用同一对话实例｜通过。cc_helper_app/lib/chat/chat_controller.dart:244-247 与 cc_helper_app/lib/settings/data_ops.dart:254-260、339-343 使用同一 Provider，并核对 RawStore 和活动键。
- 步骤 8.4 联动严格解析及仓储 upsert｜通过。cc_helper_app/lib/settings/data_ops.dart:537-565 使用 parseCrossDomainLinksStrict 和 PersistedCrossDomainLinkRepository.save。
- 步骤 8.5 恢复结果逐键返回｜通过。cc_helper_app/lib/settings/data_ops.dart:117-135、227-249、349-355 保留失败键、条数、缺键及回滚信息。
- 步骤 9.1 入口与覆盖警告｜通过。cc_helper_app/lib/settings/settings_page.dart:1469、1493-1519 在导出旁新增导入行并建议先导出当前数据。
- 步骤 9.2 SAF 选择和读失败｜通过。cc_helper_app/lib/settings/settings_page.dart:2074-2086 取消返回、错误就地显示、预检失败不展示确认单。
- 步骤 9.3 强确认导出时间｜通过。cc_helper_app/lib/settings/settings_page.dart:2098-2105 显示本地时间或旧包未记录。
- 步骤 9.4 强确认键数和各域摘要｜通过。cc_helper_app/lib/settings/settings_page.dart:2106-2108 列出键数及全部明细。
- 步骤 9.5 确认才执行、取消不改｜通过。cc_helper_app/lib/settings/settings_page.dart:2109-2116 和 cc_helper_app/test/settings/data_group_import_test.dart:348-372 有确认守卫及取消逐键核对。
- 步骤 9.6 恢复、缺键、失败三态逐行渲染｜通过。cc_helper_app/lib/settings/data_ops.dart:227-247 和 cc_helper_app/lib/settings/settings_page.dart:2864-2887 按逐键结果渲染可滚动清单。
- 步骤 9.7 密钥行｜通过。cc_helper_app/lib/settings/settings_page.dart:2878-2881 固定显示密钥不在备份中，恢复后需重新配置。
- 步骤 9.8 对话条数与截断说明｜不通过。cc_helper_app/lib/settings/data_ops.dart:241-247 仅能报告列表截断，见 C9。
- 步骤 9.9 恢复后与既有待办提醒衔接｜不通过。cc_helper_app/lib/notify/reminder_commander.dart:424-466 会把旧机相同计划当作无需重挂，见 C6。
- 步骤 10.1 读取主信封原数组并追加｜通过。cc_helper_app/lib/storage/storage_service.dart:2827-2829、3967-3971、4030 透传原数组，旧库缺键才补空数组。
- 步骤 10.2 逐条严格校验及失败码｜通过。cc_helper_app/lib/storage/cross_domain_link.dart:217-239 直接调用 fromJson 并拒绝重复、未知字段，cc_helper_app/lib/storage/storage_service.dart:3972-3978 返回 crossDomainLinksReadFailed。
- 步骤 10.3 200 条上限及独立于对话的容量口径｜通过。cc_helper_app/lib/agent/cross_domain.dart:117 与 cc_helper_app/lib/storage/storage_service.dart:3972-3974 共用上限，未套用 500 条或 512 KiB。导入可达的超限状态另见 C7。
- 步骤 10.4 备份注释同步｜通过。cc_helper_app/lib/storage/backup.dart:26-31 记载 22 到 23 再到 24 的变化。
- 步骤 11.1 同 id 覆盖、重复导入幂等｜通过。cc_helper_app/lib/agent/cross_domain.dart:142-153 按 id 更新，cc_helper_app/test/agent/cross_domain_backup_test.dart:524-542 覆盖两次导入。
- 步骤 11.2 非法规则和状态整库拒绝｜通过。cc_helper_app/lib/storage/cross_domain_link.dart:9-17、37-50、160-180 按三条规则、五种状态识别，cc_helper_app/test/agent/cross_domain_backup_test.dart:641-658 有坏值用例。
- 步骤 11.3 合并后可重导｜不通过。cc_helper_app/test/agent/cross_domain_backup_test.dart:545-556 接受 201 条待确认，cc_helper_app/lib/storage/storage_service.dart:3972-3978 拒绝随后导出，见 C7。
- 步骤 11.4 不重跑联动规则｜通过。cc_helper_app/lib/settings/data_ops.dart:560-565 只调用仓储，cc_helper_app/test/agent/cross_domain_backup_test.dart:430-479 设真实规则执行的正向对照及零执行断言。
- 步骤 11.5 不重建待办｜通过。cc_helper_app/lib/settings/data_ops.dart:545-587 没有根据 targetTodoId 补建任务的调用，cc_helper_app/test/agent/cross_domain_backup_test.dart:469-477 断言待办数不变。
- 步骤 11.6 导出文案｜通过。cc_helper_app/lib/settings/settings_page.dart:1504-1506、2260-2263 删除不支持恢复的说法，并在导出行注明联动已包含。
- 步骤 12.1 清空联动文案｜通过。cc_helper_app/lib/settings/settings_page.dart:2399 将联动记录列入会清掉的范围。
- 步骤 12.2 主信封清空行为｜通过。cc_helper_app/lib/storage/storage_service.dart:192、2827-2829 表明联动随 main 保存与清空，未单设槽。
- 步骤 12.3 清空范围完整性｜不通过。cc_helper_app/lib/settings/settings_page.dart:2398-2410 没有披露自动备份留存，见 C10。
- 步骤 13.1 开工基线对账｜通过。题给开工实测和 docs/development/personal-agent-2026-12-10/README.md:166-167 一致。执行 git show HEAD:cc_helper_app/lib/core_logic/core/core.dart | rg -n -A 17 '^String coreExportPayload\(' 得 11 键，执行 git show HEAD:cc_helper_app/lib/storage/storage_service.dart | rg -n "payload\['[A-Za-z.]+'\] =|^  ClearSlot\('|^const int kClearJournalVersion" 得 11 个新增键、重复 exportedAt、15 槽和 v9。
- 步骤 13.2 段一递增至 23｜通过。docs/android/requirements/personal-agent-design-2026-12-10.md:198-199 记录段一实测，cc_helper_app/test/storage/restore_backup_test.dart:19-27、453-464 明确保留 23 键旧包断言。
- 步骤 13.3 段二递增至 24｜通过。cc_helper_app/lib/core_logic/core/core.dart:1266-1279 共 11 键，cc_helper_app/lib/storage/storage_service.dart:3993-4031 追加 13 键，当前 census 返回 24。
- 步骤 13.4 余项不变｜通过。当前 census 对照题给开工值显示工具 77、清空槽 15、journal v9、ModuleKey 9、数据中心模块 8 均一致。
- 步骤 13.5 测试精确计数｜通过。cc_helper_app/test/storage/auto_backup_store_test.dart:215-246 和 cc_helper_app/test/storage/restore_backup_test.dart:521-522 均精确核对 24 键集合，census 的三处键数钉子也均为 24。
- 步骤 13.6 注释、设计表与文档范围｜通过。cc_helper_app/lib/storage/backup.dart:11-12、28-32 与 docs/android/requirements/personal-agent-design-2026-12-10.md:190-214 一致，设计文档差异局限于 1.7 和 1.10。
- 步骤 14.1 读取归档索引和逐话题键｜通过。cc_helper_app/lib/storage/storage_service.dart:3762-3773 对索引缺席、读取错误和正文缺席分态处理。
- 步骤 14.2 每话题复用同一清洗逻辑｜通过。cc_helper_app/lib/storage/chat_backup.dart:136-147、362-370 共用 _sanitizeChatEnvelope，并将字节限制移至外层。
- 步骤 14.3 各 500 条｜通过。cc_helper_app/lib/storage/chat_backup.dart:171-177 仅保留末尾 500 条。
- 步骤 14.4 单条 50000 字及标记｜通过。cc_helper_app/lib/storage/chat_backup.dart:64-68、520-525 按 runes 截断并追加标记。
- 步骤 14.5 附件白名单和去在途态｜通过。cc_helper_app/lib/storage/chat_backup.dart:103-130、500-516、529-554 只保留白名单元数据及分页信息，排除 voiceDeliveryPending。
- 步骤 14.6 外层信封和索引副本｜通过。cc_helper_app/lib/storage/chat_backup.dart:322-349 输出 version、archives、index 和话题 id、title、entries、updatedAt。
- 步骤 14.7 按归档时间保留最新 10 个｜不通过。cc_helper_app/lib/storage/chat_backup.dart:332-336、385-406 先按输入顺序取前缀，未在裁剪前处理可识别的时间乱序，见 C8。
- 步骤 14.8 整键 512 KiB 和整话题取舍｜通过。cc_helper_app/lib/storage/chat_backup.dart:337-358 对包含索引的整个键按 UTF-8 计字节，超限不拆单个话题。新旧顺序问题见 C8。
- 步骤 14.9 任一归档读取失败、部分损坏整体拒绝｜通过。cc_helper_app/lib/storage/chat_backup.dart:388-405 遍历所有原件，cc_helper_app/lib/storage/storage_service.dart:3980-3985 返回 chatArchivesReadFailed。
- 步骤 14.10 活动对话独立封顶｜通过。cc_helper_app/lib/storage/chat_backup.dart:136-142、179-183 保留原活动会话封顶逻辑，归档单独计算。
- 步骤 14.11 两处契约注释｜通过。cc_helper_app/lib/storage/backup.dart:30-32 和 cc_helper_app/lib/storage/envelope.dart:314-327 均已说明归档与索引入包。
- 步骤 15.1 逐话题预检且任一损坏整库拒绝｜通过。cc_helper_app/lib/storage/chat_backup.dart:421-446 全量校验，cc_helper_app/lib/settings/data_ops.dart:473-488 对失败返回 null。
- 步骤 15.2 依据索引副本核对、用正文重建摘要｜通过。cc_helper_app/lib/storage/chat_backup.dart:448-459 按正文投影标题、条数、时间，cc_helper_app/lib/settings/data_ops.dart:506-525 在正文成功后一次发布重建索引。
- 步骤 15.3 索引冲突时优先保留最新正文｜不通过。cc_helper_app/lib/storage/chat_backup.dart:432-459 先按正文原顺序裁剪，合并时才排序，见 C8。
- 步骤 15.4 设置页归档组说明｜通过。cc_helper_app/lib/settings/settings_page.dart:1811 已说明最近 10 个话题进备份。
- 步骤 15.5 设置页归档行说明｜通过。cc_helper_app/lib/settings/settings_page.dart:1828 与 cc_helper_app/lib/chat/chat_archives_page.dart:118 同步改写。
- 步骤 15.6 清空全部保留归档｜通过。cc_helper_app/lib/settings/settings_page.dart:2404 明列归档不会被清掉，cc_helper_app/lib/storage/storage_service.dart:191-207 未含归档槽。
- 步骤 16.1 旧机导出验收记录｜通过。按题给暂缓决定，docs/android/requirements/personal-agent-design-2026-12-10.md:247-253 已列旧机验证项并标未走查。
- 步骤 16.2 新机导入和结果记录｜通过。docs/android/requirements/personal-agent-design-2026-12-10.md:254-255 列强确认、取消和逐键对照，均标未走查。
- 步骤 16.3 物品｜通过。docs/android/requirements/personal-agent-design-2026-12-10.md:264 已列核对字段并标未走查。
- 步骤 16.4 记账｜通过。docs/android/requirements/personal-agent-design-2026-12-10.md:265 已列核对字段并标未走查。
- 步骤 16.5 待办｜通过。docs/android/requirements/personal-agent-design-2026-12-10.md:266 已列核对字段并标未走查。
- 步骤 16.6 体重｜通过。docs/android/requirements/personal-agent-design-2026-12-10.md:267 已列核对字段并标未走查。
- 步骤 16.7 笔记｜通过。docs/android/requirements/personal-agent-design-2026-12-10.md:268 已列核对字段并标未走查。
- 步骤 16.8 习惯｜通过。docs/android/requirements/personal-agent-design-2026-12-10.md:269 已列核对字段并标未走查。
- 步骤 16.9 日程｜通过。docs/android/requirements/personal-agent-design-2026-12-10.md:270 已列核对字段并标未走查。
- 步骤 16.10 睡眠｜通过。docs/android/requirements/personal-agent-design-2026-12-10.md:271 已列核对字段并标未走查。
- 步骤 16.11 聊天历史｜通过。docs/android/requirements/personal-agent-design-2026-12-10.md:272 已列顺序、正文、附件及截断核对并标未走查。
- 步骤 16.12 归档话题｜通过。docs/android/requirements/personal-agent-design-2026-12-10.md:273 已列最近 10 个及摘要正文核对并标未走查。
- 步骤 16.13 联动记录｜通过。docs/android/requirements/personal-agent-design-2026-12-10.md:274 已列五状态和重复导入核对并标未走查。
- 步骤 16.14 包大小与开销｜通过。docs/android/requirements/personal-agent-design-2026-12-10.md:252、257 明写未走查、包大小未实测和开销未实测。
- 步骤 16.15 定时任务及自动备份失败｜通过。docs/android/requirements/personal-agent-design-2026-12-10.md:256、258 已列执行进度、排除项和旧包保留，均标未走查。
- **C1（high）** cc_helper_app/lib/storage/storage_service.dart:2786-2799、3823-3826、3987、4032-4035、4190-4202，cc_helper_app/lib/settings/auto_backup_controller.dart:226-239，cc_helper_app/lib/storage/auto_backup_store.dart:123-134：主信封只检查物品字段是列表，当前版本的 items 含一条 null 时仍能导出成功，恢复预检却会整包拒绝。自动备份会按成功处理这份不可恢复的包并轮转旧文件，连续几次后可用包会全部被淘汰。 → 建议：在导出返回成功前复用恢复侧的主信封逐键校验，并将损坏映射为明确的导出失败原因。补一条已存满可用包、主库物品坏一行时手动和自动导出均失败且所有旧包原样保留的测试。
- **C2（high）** cc_helper_app/lib/storage/storage_service.dart:4190-4217、4357-4362，cc_helper_app/lib/agent/persisted_data.dart:190-195、398-400、807-809：物品预检只检查 id、name 和重复 id。提供合法 id、name 但 createdAt、ackAt 或 handledAt 为 8640000000000001 的物品会覆盖本机原表并报告成功，随后物品仓储枚举时会把该值传给 DateTime.fromMillisecondsSinceEpoch，超出可表示范围而抛错。 → 建议：按现有物品读路径补齐时间字段的类型、有限值和可表示范围检查，旧版迁移结果也要检查。三个字段分别加入整库拒绝、零写入断言。
- **C3（high）** cc_helper_app/lib/storage/storage_service.dart:4068-4070、4088-4089、4340、4379-4394，cc_helper_app/lib/agent/chat_history.dart:517-520、558、785-796、832-875，cc_helper_app/lib/chat/chat_controller.dart:3200-3222、3745-3765：恢复只在最后写 chat 时排入历史源的独立 _writeChain，快照和回滚并未占住这条链。快照完成至 chat 写入之间的追加可以先落盘，随后被恢复覆盖，或在恢复写失败时被旧快照抹掉。简报以 done 状态异步追加，设置页只拦 queued 和 streaming，覆盖不了这条路径。 → 建议：让同一历史源的追加、替换、归档和删除与整段恢复共享串行边界，在快照前取得顺序并保持到提交或回滚结束，避免嵌套等待。用真实 history.append 在快照后分别插入成功和失败恢复，断言该消息最终仍在。
- **C4（high）** cc_helper_app/lib/storage/restore_snapshot.dart:35-36、57-63、131-156，cc_helper_app/lib/storage/storage_service.dart:2473、2656-2674、2728-2733、4393-4401，cc_helper_app/lib/storage/maintenance_gate.dart:62-73：回滚不完整时只在当前进程关闭维护闸并保留快照。重新装载只检查清空 journal，新服务的闸默认开放，半新半旧的库可以再次用于读写及导出，而下一次导入又因 snapshotPending 被永久挡住。回滚成功但快照清理再次失败也没有解除入口。 → 建议：为恢复快照定义可持久识别的阶段和启动处理，开放业务读写前核对遗留快照并完成可验证的回滚或进入可处理的待恢复状态。覆盖回滚失败、清理失败后以同一份磁盘创建新服务的测试，不改变清空 journal 口径。
- **C5（high）** cc_helper_app/lib/storage/storage_service.dart:4071-4074，cc_helper_app/lib/main.dart:69，cc_helper_app/lib/storage/change_signal.dart:65-67，cc_helper_app/lib/notify/reminder_engine.dart:93-98、159-160，cc_helper_app/lib/notify/reminder_commander.dart:108-132、322-361：只恢复笔记或已经完整回滚也会广播 StorageChangeScope.all。生产提醒引擎随后运行待办全量同步，遇到已经过期、尚未记为 unplanned 的提醒时会调用 TodoStore.mutate 改写待办台账，违反缺键原样保留和回滚后数据未改动的承诺。 → 建议：分开只读刷新与会触发业务写入的信号，只对成功提交且实际涉及的域做业务同步。挂接真实提醒监听器，验证仅导入笔记和中途回滚后，缺席待办键及其写入日志保持原样。
- **C6（high）** cc_helper_app/lib/storage/storage_service.dart:3993-3995、4071-4074、4260-4263，cc_helper_app/lib/core_logic/todo/todo.dart:493-504、917-923、1336-1345，cc_helper_app/lib/notify/reminder_engine.dart:93-98、128-132，cc_helper_app/lib/notify/reminder_commander.dart:210-212、231-234、424-466，cc_helper_app/lib/notify/recovery_reconciler.dart:393-400：换机后待办会带回旧机的 scheduled 或 deferred 提醒台账和 generation。若两机时区与目标时间相同，恢复后的普通 syncAll 会命中 sameTarget 并跳过挂闹钟，新机并没有对应的系统闹钟，导入后至下一次启动、回前台或扫描对账前到点的提醒可能漏发。 → 建议：成功恢复待办后通过既有恢复对账入口对仍在未来的有效计划强制重挂，保留已消费状态，避免对缺键和回滚执行。用空的新机提醒桥和已有同态台账验证确实调用 schedule。
- **C7（high）** cc_helper_app/lib/settings/data_ops.dart:537-546、555-584，cc_helper_app/lib/storage/storage_service.dart:3967-3978，cc_helper_app/test/agent/cross_domain_backup_test.dart:276-289、545-556：本机已有 200 条待确认联动时，再导入一条新待确认记录会报告成功并留下 201 条。导出却无条件拒绝超过 200 条的数组，此后手动和自动备份全部失败。现有两条测试分别把这两个互相冲突的结果固定下来。 → 建议：在不挤掉待确认记录、维持导出上限的前提下，合并前检查去重后的总数，拒绝会把可备份库变为不可备份库的恢复，并说明原因。补上恢复紧接重导的边界断言。
- **C8（medium）** cc_helper_app/lib/storage/chat_backup.dart:265-305、332-358、385-406、430-459，cc_helper_app/lib/settings/data_ops.dart:218-222、503-507：导出按索引遍历顺序、导入按 archives 输入顺序直接保留前缀，到合并索引才按归档时间排序。索引和正文顺序不一致且有 11 个话题时，若最新话题在正文末尾，它会先被丢掉，结果却仍写只恢复了最新 10 个。体积限制也会选错要舍弃的话题。 → 建议：先完成全量校验，依据可解析的归档时间和序号确定新旧顺序，再执行数量和整键字节裁剪。为无法解析时间的旧 id 保留稳定顺序，补乱序和索引冲突的超限用例。
- **C9（medium）** cc_helper_app/lib/storage/chat_backup.dart:162-195、493-495、520-525，cc_helper_app/lib/storage/storage_service.dart:542-546、3919-3920，cc_helper_app/lib/settings/data_ops.dart:239-247：活动对话的一条正文超过 50000 字时，清洗器会截掉正文并加标记，但 truncated 只由条数或总字节数裁剪置位。单条长消息的导入摘要和结果没有说明正文被删减，自动备份也收不到这类截断提示。 → 建议：区分单条正文截断和列表截断，沿用归档侧对实际内容变化的判断。对单条超长文本、已含标记的二次导入分别断言预览、结果和备份状态文案。
- **C10（medium）** cc_helper_app/lib/settings/settings_page.dart:2394-2411，cc_helper_app/lib/storage/auto_backup_store.dart:34-41、147-155，cc_helper_app/test/storage/auto_backup_store_test.dart:196-206、252-256：清空全部的强确认列出了不会清除的对话、归档和偏好，却漏掉本批新增且明确保留的私有自动备份。用户按确认单清除个人记忆、笔记等数据后，旧包中仍保有这些内容的完整副本。 → 建议：保留工单指定的清空行为，在不会被清掉的范围里明确列出本机自动备份及其可能包含清空前数据，并加确认单文案断言。
- **C11（medium）** cc_helper_app/lib/settings/data_ops.dart:560-575，cc_helper_app/lib/agent/persisted_data.dart:111-117，cc_helper_app/lib/storage/storage_service.dart:2992-3007、4363-4365，cc_helper_app/test/agent/cross_domain_backup_test.dart:618-639：联动 upsert 复用普通 save 时会写偏好影子，但忽略 _writePrefs 返回的 false，随后只核对主信封就报告恢复成功。现有测试明确注入了这次失败并要求成功，与同一恢复流程主键写入时影子失败必须回滚的口径不一致。 → 建议：恢复专用的联动提交跳过无关的重复影子写，或让恢复期间每次必要的影子写失败传回编排层并回滚。覆盖旧影子缺席和影子失败两种状态。
- 没能核对：本轮只做静态正确性评审与只读计数。按题给限制，未运行 Flutter、Dart、npm、npx、Gradle、adb 或 Java，未执行单测、组件测试、分析、格式化或构建。测试条目仅核对源码中是否存在对应断言，发现中的运行后果为代码路径推导。；按用户暂缓决定未连接任何设备，未实测系统文件选择器、原生闹钟、换机恢复、备份包大小或低内存快照开销，未操作真实个人数据。步骤 16 的通过仅指文档记录合规。；开工及段一执行计数的具体时间和每次文案修改的先后，无法从单份未提交差异独立复演。开工依据题给交接和父提交代码，段一依据设计第一章记录与 23 键兼容断言，最终态已亲自运行 census。；未修改任何文件，未启动应用栈、Docker、测试进程或服务，无本次新增资源需释放。

## 测试有效性评审
- **T1（high）** cc_helper_app/test/storage/restore_backup_test.dart:864-919，cc_helper_app/lib/agent/chat_history.dart:512-558，cc_helper_app/lib/storage/storage_service.dart:4379-4394，cc_helper_app/lib/storage/restore_snapshot.dart:133-151：并发用例暂停对话写入后只提交了走共享队列的记账，未覆盖走独立 `_writeChain` 的真实对话追加。若快照后、对话覆盖前有新消息写入，随后恢复失败，回滚会把已变化的对话键写回旧快照，丢掉新消息，现有断言仍能通过。 → 建议：在快照完成后用可控阻塞点暂停恢复，通过同一 `history.append` 提交新消息，再分别让恢复成功和失败。等待两条写链结束，核对新消息恰好保留一次，旧消息或备份消息与提交结果一致。
- **T2（medium）** cc_helper_app/test/storage/restore_backup_test.dart:474-550，cc_helper_app/lib/storage/storage_service.dart:634-647：24 键往返用例对独立信封统一只查 `updatedAt == 9`，冷启动后多域只比对预检产生的条数。若恢复把笔记正文、记忆内容、日程标题或睡眠起止时刻写成其他合法值，条数和时间戳不变，测试仍可通过。 → 建议：为各独立域准备可区分的非空记录，分别在首次落盘、冷启动重导和二次恢复后核对稳定业务字段。对允许归一化的字段单独给出预期值。
- **T3（medium）** cc_helper_app/test/agent/cross_domain_backup_test.dart:259-274，cc_helper_app/lib/agent/cross_domain.dart:146-165，docs/android/requirements/personal-agent-design-2026-12-10.md:156：200 条边界用例只有一条已决记录，无法区分淘汰最旧还是最新的已决项。仓储把新记录追加到尾部，又从尾部查找可删项，按创建时间顺序写入多条已决记录时会优先删较新的记录，当前用例看不出来。 → 建议：通过真实 `save` 依次写入至少两条创建时间不同的已决记录和待确认记录，再触发第 201 条。按具体 id 核对仓储和导出均只移除了最旧已决项，所有待确认项仍在。
- **T4（medium）** cc_helper_app/test/settings/data_group_auto_backup_test.dart:153-169，cc_helper_app/test/settings/data_group_import_test.dart:112-113，cc_helper_app/lib/settings/settings_page.dart:148-184，cc_helper_app/lib/hub/hub_page.dart:350-358：自动备份组件测试只挂载默认的独立设置页，导入夹具又将 `onAppResumed` 覆写为空。删掉嵌入式设置页的标签监听或选中态守卫，导致其他标签回前台误弹、切回数据组漏弹，这些用例仍会通过，也无法检验原有前台任务与新询问同时触发时的时序。 → 建议：补一个保留滚动位置的嵌入式设置场景，在其他标签回前台、切回设置、切走再返回时逐次断言询问次数和写包次数。让 `onAppResumed` 走原编排，记录提醒扫描、简报、晨间仪式顺序及生命周期失效后的停止位置。
- **T5（medium）** cc_helper_app/test/storage/restore_backup_test.dart:788-862，cc_helper_app/lib/storage/storage_service.dart:4385-4401，cc_helper_app/lib/storage/restore_snapshot.dart:57-63：故障矩阵覆盖快照读写、回读不一致和业务写失败，却未覆盖全部业务键已写完后删除快照失败，以及下一次恢复遇到遗留快照。此时若误报提交成功或覆盖保留的快照，现有用例都不会拦截。 → 建议：对 `RestoreSnapshot.key` 注入删除失败，断言报告 `snapshotCleanupFailed`、所有业务键和内存回滚、快照原文保留。再重建服务发起恢复，断言 `snapshotPending` 且未覆盖快照或业务数据。
- **T6（medium）** cc_helper_app/test/settings/data_group_auto_backup_test.dart:44-61，cc_helper_app/test/settings/data_group_auto_backup_test.dart:138-180，cc_helper_app/lib/storage/auto_backup_store.dart:113-135，cc_helper_app/lib/storage/file_raw_store.dart:83-100：组件测试通过真实文件后端调度异步 IO，`runAsync` 里只等待 15 毫秒，最多轮询 80 次。慢盘或锁等待可能超过约 1.2 秒的轮询预算，失败后清理还会直接等待由假异步环境创建的队列排空，存在偶发超时或清理卡住的可能。 → 建议：把真实目录和原子写断言保留在普通 `test`，组件测试用可控制完成时机的存储实现。若需保留组件到文件的联测，让实际 IO 在 `runAsync` 中完成，并确保异常退出时清理不依赖已停止推进的假异步队列。
- **T7（medium）** cc_helper_app/test/storage/auto_backup_store_test.dart:119-143，cc_helper_app/test/settings/data_group_auto_backup_test.dart:392-414，cc_helper_app/lib/storage/auto_backup_store.dart:126-135，cc_helper_app/lib/settings/auto_backup_controller.dart:241-253：失败用例只在新包落盘前制造故障，缺少新包已写入、旧包滚动删除失败的分支。把 `autoBackupPruneFailed` 当成完整成功，或继续展示旧时间和错误份数，都不会触发现有断言。 → 建议：注入删除最旧包失败，验证新包和上一份可用包均在、实际份数与目录一致，状态行提示新包已写入但清理失败。再解除故障，验证下一次滚动能收敛到设置上限。
- 没能核对：按本次统一纪律，未运行 Flutter、Dart、npm、npx、Gradle、ADB 或 Java，未执行单测、组件测试、分析、格式化或构建。以上为静态评审和只读口径计数，未实跑删改实现的变异测试。；未连接设备或操作真实 SAF 选择器，未实测换机、包大小与低内存快照开销。Dart 通道替身无法证明 Android 原生回调和真实文件授权行为。

## 第 1 轮修订
- C1 认同并修复。导出在编码前复用主信封逐键校验，物品坏行返回 itemsReadFailed。新增已满四份时手动和自动导出均拒绝、旧包逐字不变的测试。见 cc_helper_app/lib/storage/storage_service.dart:4062、cc_helper_app/test/settings/data_group_auto_backup_test.dart:451。
- C2 认同并修复。迁移旧物品后校验 createdAt、ackAt、handledAt 的类型、有限性和可表示范围。已补当前版与旧版的边界、整包拒绝及零写入测试。见 cc_helper_app/lib/storage/storage_service.dart:4299、cc_helper_app/lib/storage/storage_service.dart:4320、cc_helper_app/test/storage/restore_backup_test.dart:428。
- C3 认同并修复。存储队列内先取得同一历史源的写链，再取得目录事务，从快照前一直持有到提交或回滚结束。恢复写入识别当前独占段，避免排在自己后面。见 cc_helper_app/lib/agent/chat_history.dart:471、cc_helper_app/lib/agent/chat_history.dart:813、cc_helper_app/lib/storage/storage_service.dart:4248、cc_helper_app/lib/settings/data_ops.dart:348。
- C4 认同并修复。快照记录未提交阶段和写集，启动先校验、回滚并回读，清理成功后才开放业务访问。不能取得目录锁且无法证明快照缺席时也进入维护状态。见 cc_helper_app/lib/storage/restore_snapshot.dart:56、cc_helper_app/lib/storage/restore_snapshot.dart:177、cc_helper_app/lib/storage/storage_service.dart:2682、cc_helper_app/test/storage/restore_backup_test.dart:1069、cc_helper_app/test/storage/restore_backup_test.dart:1328。
- C5 认同并修复。全域读侧刷新携带实际提交键，提醒引擎跳过缺席域和回滚。已用生产监听器断言仅恢复笔记时待办原文、写入日志及设备桥均不变。见 cc_helper_app/lib/storage/change_signal.dart:93、cc_helper_app/lib/storage/storage_service.dart:4167、cc_helper_app/lib/notify/reminder_engine.dart:93、cc_helper_app/test/storage/restore_backup_test.dart:742。
- C6 认同并修复。待办恢复成功后走现有 backup 对账入口，向空设备桥重挂未来及免打扰顺延计划，保留同态 generation，已消费且发布成功的提醒不再投递。见 cc_helper_app/lib/notify/reminder_engine.dart:98、cc_helper_app/lib/notify/recovery_reconciler.dart:393、cc_helper_app/test/storage/restore_backup_test.dart:762、cc_helper_app/test/storage/restore_backup_test.dart:782。
- C7 认同并修复。事务内按 ID 合并后先检查容量，超过 200 条拒绝并回滚。旧测试允许恢复为 201 条，与随即导出必拒绝的约束冲突，现精确核对原库 200 条、同 ID 覆盖及两次立即重导。保留普通仓储全部待确认时不挤掉记录的测试。见 cc_helper_app/lib/settings/data_ops.dart:563、cc_helper_app/test/agent/cross_domain_backup_test.dart:568、cc_helper_app/test/agent/cross_domain_backup_test.dart:299。
- C8 认同并修复。归档导入和导出均先校验全量原件，再按归档时间、序号和旧 ID 稳定顺序排列，最后执行 10 个话题与整键 512 KiB 限制。见 cc_helper_app/lib/storage/chat_backup.dart:315、cc_helper_app/lib/storage/chat_backup.dart:435、cc_helper_app/lib/storage/chat_backup.dart:487、cc_helper_app/test/storage/chat_archives_backup_test.dart:288、cc_helper_app/test/storage/chat_archives_backup_test.dart:311。
- C9 认同并修复。单条正文截断与整条消息裁剪分开记录，预检、导入结果、手动导出和自动备份分别提示。已带同一标记且正文未变化时不重复报截断。见 cc_helper_app/lib/storage/chat_backup.dart:198、cc_helper_app/lib/settings/data_ops.dart:253、cc_helper_app/lib/settings/settings_page.dart:1717、cc_helper_app/lib/settings/settings_page.dart:2221、cc_helper_app/test/settings/data_group_import_test.dart:718、cc_helper_app/test/settings/data_group_auto_backup_test.dart:689。
- C10 认同并修复。清空全部确认单写明保留本机自动备份，且可能仍含清空前的个人记忆、笔记等数据。清空范围不变。见 cc_helper_app/lib/settings/settings_page.dart:2417、cc_helper_app/test/storage/chat_archives_backup_test.dart:531。
- C11 认同并修复。仅恢复联动不再重复写入无关的偏好影子。原测试要求经历无关影子写失败仍成功，现改为核对零次影子写及原有或缺席状态不变，同时注入必要影子写失败并精确断言整库回滚。见 cc_helper_app/lib/storage/storage_service.dart:3064、cc_helper_app/lib/storage/storage_service.dart:4497、cc_helper_app/test/agent/cross_domain_backup_test.dart:655。
- T1 认同并补测。快照后阻塞真实历史写入点，并发调用 history.append，分别核对成功提交与写后失败回滚时新消息恰好一次。另测归档和删除依次排在恢复后。见 cc_helper_app/test/storage/restore_backup_test.dart:1238、cc_helper_app/test/storage/restore_backup_test.dart:1277。
- T2 认同并补测。首次落盘、冷启动重导和再次恢复逐字段比对非空独立域及活动对话。预算域增加订阅和账单后精确计数为三，待办 createdAt 按 UTC 归一化值断言。保留 scheduledTasks 的 consumedThrough 并检查 nextRunAt 和草稿排除。见 cc_helper_app/test/storage/restore_backup_test.dart:128、cc_helper_app/test/storage/restore_backup_test.dart:199、cc_helper_app/test/storage/restore_backup_test.dart:574、cc_helper_app/test/storage/restore_backup_test.dart:810。
- T3 认同并修复。普通 save 超限时选择创建时间最早的已决记录，时间相同时按原数组先后选择。新增真实连续写入测试，核对待确认项、淘汰 ID、磁盘及导出值。见 cc_helper_app/lib/agent/cross_domain.dart:154、cc_helper_app/test/agent/cross_domain_backup_test.dart:277。
- T4 认同并补测。IndexedStack 挂载真实对话页和嵌入式设置页，核对标签切换、滚动位置、询问和写包次数。保留实际 onAppResumed 编排，分别在扫描与简报等待期间使旧控制器失效。见 cc_helper_app/lib/chat/chat_controller.dart:3562、cc_helper_app/test/settings/data_group_auto_backup_test.dart:89、cc_helper_app/test/settings/data_group_auto_backup_test.dart:536、cc_helper_app/test/settings/data_group_auto_backup_test.dart:634。
- T5 认同并补测。全部业务键写完后注入快照删除失败，核对原内存、回滚后的磁盘、首次快照原文、新服务拒绝覆盖及故障解除后的重试。另覆盖非法阶段和非法写集。见 cc_helper_app/test/storage/restore_backup_test.dart:1119、cc_helper_app/test/storage/restore_backup_test.dart:1156。
- T6 认同并修复。组件测试使用受控内存文件后端和完成信号，移除真实 IO 的短时轮询。普通测试继续覆盖临时目录、原子写失败和文件原文。见 cc_helper_app/lib/storage/auto_backup_store.dart:37、cc_helper_app/test/settings/data_group_auto_backup_test.dart:51、cc_helper_app/test/settings/data_group_auto_backup_test.dart:243、cc_helper_app/test/settings/data_group_auto_backup_test.dart:268、cc_helper_app/test/storage/auto_backup_store_test.dart:143。
- T7 认同并补测。真实目录注入最旧包删除失败，组件核对新包时间、实际三份、清理失败说明及下一轮收敛到两份。见 cc_helper_app/test/storage/auto_backup_store_test.dart:157、cc_helper_app/test/settings/data_group_auto_backup_test.dart:656、cc_helper_app/lib/settings/auto_backup_controller.dart:256。
- 复核后评审员仍认为未关闭：正确性 6 条，测试有效性 5 条

## 第 2 轮修订
- C4 认同并已修，业务读写取得目录锁后核对持久快照，存在或读态不明时拒绝访问，已补两个预先装载的文件后端和真实通知完成事务用例（cc_helper_app/lib/storage/restore_snapshot.dart:263、cc_helper_app/lib/storage/restore_snapshot.dart:280、cc_helper_app/test/storage/restore_backup_test.dart:1539）。
- C12 认同并已修，导出在返回成功前复用恢复入口的独立信封校验，活动消息时间改由共用清洗器在裁剪前检查有限性和范围（cc_helper_app/lib/storage/storage_service.dart:4110、cc_helper_app/lib/storage/storage_service.dart:4372、cc_helper_app/lib/storage/chat_backup.dart:509）。
- C13 认同并已修，支持的平台用每笔事务独立打开的目录描述符取得内核 flock，保持 5 秒超时，已补活跃持锁、进程中断后恢复、同进程互斥、旧标记清理和回调异常释放用例（cc_helper_app/lib/storage/file_raw_store.dart:33、cc_helper_app/lib/storage/file_raw_store.dart:137、cc_helper_app/test/storage/restore_backup_test.dart:1585、cc_helper_app/test/storage/restore_backup_test.dart:1628、cc_helper_app/test/storage/restore_backup_test.dart:1652）。
- C14 认同并已修，删除异常后回读确认缺席才提交，确认原快照仍在才回滚，结果未知则隔离并提示重新装载核对（cc_helper_app/lib/storage/restore_snapshot.dart:222、cc_helper_app/lib/storage/storage_service.dart:4567、cc_helper_app/lib/settings/data_ops.dart:195）。
- C15 认同并已修，过点同步保留 consumed、skipped 和 canceled 终态并在写账事务内再次核对，已补三种终态和并发写入 skipped 的回归用例（cc_helper_app/lib/notify/reminder_commander.dart:124、cc_helper_app/lib/notify/reminder_commander.dart:351、cc_helper_app/lib/notify/reminder_commander.dart:368、cc_helper_app/test/notify/reminder_commander_test.dart:140、cc_helper_app/test/notify/reminder_commander_test.dart:162）。
- C16 认同并已修，包内不同联动 ID 超过 200 个时预检和确认均在快照前拒绝，保留事务内合并容量检查，并断言同包其他键零读写（cc_helper_app/lib/settings/data_ops.dart:563、cc_helper_app/lib/settings/data_ops.dart:583、cc_helper_app/test/agent/cross_domain_backup_test.dart:568）。
- T8 认同并已补测，满四份用例新增笔记 updatedAt 为负和活动消息 createdAt 越界，逐份调用生产预检并核对失败原因、零轮转、时间及旧包原文，另测待裁剪旧消息越界（cc_helper_app/test/settings/data_group_auto_backup_test.dart:451、cc_helper_app/test/storage/restore_backup_test.dart:532）。
- T9 认同并已补测，模拟删除生效后抛错并让逆向笔记写入失败，覆盖回读确认缺席、读态未知且快照已删或仍在三种情况，核对完整磁盘和新服务重载结果（cc_helper_app/test/storage/restore_backup_test.dart:1318）。
- T10 认同并已补测，生产监听器分别恢复超窗加已消费成功、两条均超窗的备份，待队列空闲且台账连续稳定后逐字段核对终态、未送达清单和零重投重挂（cc_helper_app/test/storage/restore_backup_test.dart:827、cc_helper_app/test/storage/restore_backup_test.dart:849）。
- T11 认同并已修，恢复时按任务 ID 与截止版本保留本机已成功发布的台账，新增截止后 20 秒连续导入同一原文仅发布一次、新版本仍能排程的用例（docs/android/architecture/batch9-engineering-design.md:113、cc_helper_app/lib/storage/storage_service.dart:4450、cc_helper_app/test/storage/restore_backup_test.dart:874）。
- T12 认同并已补测，为非法目标 dailyPlan 和 clearUndo 提供完整原值并断言零写入零删除，合法重放另改非目标对话键并核对其新值留存（cc_helper_app/test/storage/restore_backup_test.dart:1354、cc_helper_app/test/storage/restore_backup_test.dart:1664）。
- 复核后评审员仍认为未关闭：正确性 3 条，测试有效性 5 条

## 第三方确认（第 1 次）
- C1：已关闭——cc_helper_app/lib/storage/storage_service.dart:4054-4065 在导出前逐键调用恢复校验器，坏物品返回 itemsReadFailed，cc_helper_app/test/settings/data_group_auto_backup_test.dart:451-489 核对手动和自动失败且四份旧包逐字保留（本轮均为只读静态确认，按统一纪律未运行分析、测试、构建或设备走查，未启动服务）。
- C2：已关闭——cc_helper_app/lib/storage/storage_service.dart:4316-4347 在迁移后校验三个物品时间的数值类型、有限性及正负边界，cc_helper_app/test/storage/restore_backup_test.dart:410-423、500-529 对当前版和旧版逐字段断言整包拒绝、磁盘和内存不变、零写删。
- C3：已关闭——cc_helper_app/lib/settings/data_ops.dart:344-365 注入同一历史源，cc_helper_app/lib/storage/storage_service.dart:4265-4270 在快照前取得历史写链并包住完整目录事务，cc_helper_app/lib/agent/chat_history.dart:471-478、512-536、813-814、852、975 使追加、替换、归档、删除排队且恢复自身直接写入。
- C4：已关闭——cc_helper_app/lib/storage/restore_snapshot.dart:57-85、179-202、263-299 持久记录阶段和写集、启动回读验证回滚并在业务取锁后核对快照，cc_helper_app/lib/storage/storage_service.dart:2703-2716 在清空日志处理前恢复，cc_helper_app/test/storage/restore_backup_test.dart:1230-1315、1539-1583 覆盖重建服务、解除故障和已装载的第二后端。
- C5：已关闭——cc_helper_app/lib/storage/storage_service.dart:4181-4190、cc_helper_app/lib/storage/change_signal.dart:93-111 只把实际提交键交给业务监听器，cc_helper_app/lib/notify/reminder_engine.dart:93-118 过滤缺键与回滚，cc_helper_app/test/storage/restore_backup_test.dart:817-824、902-920 核对真实监听下待办原文、写删日志和桥均无变化。
- C6：已关闭——cc_helper_app/lib/notify/reminder_engine.dart:96-105 将成功提交的待办送入 backup 对账，cc_helper_app/lib/notify/recovery_reconciler.dart:150-154、393-400 和 cc_helper_app/lib/notify/reminder_commander.dart:450-484 对同态未来计划强制重挂，cc_helper_app/test/storage/restore_backup_test.dart:923-968 覆盖 scheduled、deferred、已成功消费及回滚，歧义时刻另见 T15。
- C7：已关闭——cc_helper_app/lib/settings/data_ops.dart:572-595 在仓储写入前检查本机与来包按 id 合并后的容量，cc_helper_app/test/agent/cross_domain_backup_test.dart:591-616 核对拒绝第 201 条、原表可重导及同 id 替换后仍可重导 200 条。
- C8：已关闭——cc_helper_app/lib/storage/chat_backup.dart:271-334、416-436、463-493 将全量校验后的候选按归档时间、序号和稳定原序排列再裁剪，cc_helper_app/test/storage/chat_archives_backup_test.dart:288-335 覆盖乱序、索引冲突、数量、体积与旧 id。
- C9：已关闭——cc_helper_app/lib/storage/chat_backup.dart:188-201 比较保留消息正文实际变化，cc_helper_app/lib/settings/data_ops.dart:249-258 区分列表与正文截断，cc_helper_app/test/settings/data_group_import_test.dart:718-742 和 cc_helper_app/test/settings/data_group_auto_backup_test.dart:701-721 分别断言长正文、已带标记的预览、结果与状态行。
- C10：已关闭——cc_helper_app/lib/settings/settings_page.dart:2416-2418 明示本机自动备份不会被清除且可能保有清空前的个人记忆和笔记，cc_helper_app/test/storage/chat_archives_backup_test.dart:529-535 打开强确认单并逐字断言。
- C11：已关闭——cc_helper_app/lib/storage/storage_service.dart:3060-3071、4540-4543 在恢复联动的嵌套保存中跳过影子写并检查主键必要的影子写，cc_helper_app/test/agent/cross_domain_backup_test.dart:677-708 覆盖影子存在、缺席、拒写及整库回滚。
- T1：已关闭——cc_helper_app/test/storage/restore_backup_test.dart:1441-1479 在快照后阻塞真实写入并调用 history.append，分别实际写后报失败和成功，等待两条队列后核对原消息或备份消息加唯一新增消息。
- T2：已关闭——cc_helper_app/test/storage/restore_backup_test.dart:85-157、202-231、710-741 对非空独立域在首次落盘、冷启动重导、二次恢复逐行逐字段比对，单列待办 UTC 归一化和定时任务水位，另由 :971-989 核对草稿和 nextRunAt 不落盘。
- T3：已关闭——cc_helper_app/lib/agent/cross_domain.dart:154-168 按最小创建时间淘汰已决项并保留并列首项为淘汰对象，cc_helper_app/test/agent/cross_domain_backup_test.dart:276-297 经真实 save 写入两条已决和 199 条待确认后核对具体 id、仓储及导出。
- T4：已关闭——cc_helper_app/test/settings/data_group_auto_backup_test.dart:88-123、549-667 保留 cc_helper_app/lib/chat/chat_controller.dart:3562-3577 的真实前台编排，用嵌入设置页和保留滚动位置的 IndexedStack 核对切页、回前台、询问和写包次数，并在扫描或简报等待期间使控制器失效。
- T5：已关闭——cc_helper_app/test/storage/restore_backup_test.dart:1280-1315 在全写完后注入快照删除失败，核对 snapshotCleanupFailed、内存和磁盘回滚、原快照保留、重建后 snapshotPending 和故障解除后的重试。
- T6：已关闭——cc_helper_app/test/settings/data_group_auto_backup_test.dart:50-78、226-272、630-637 用可控内存目录替代组件测试真实 IO 和固定轮询，只有普通测试等待文件队列排空，cc_helper_app/test/storage/auto_backup_store_test.dart:157-176 仍在真实目录核对落盘内容。
- T7：已关闭——cc_helper_app/test/storage/auto_backup_store_test.dart:157-176 和 cc_helper_app/test/settings/data_group_auto_backup_test.dart:669-699 分别核对删除失败后的三份原文、新时间、实际份数、清理失败提示以及下一次收敛至两份。
- C12：已关闭——cc_helper_app/lib/storage/storage_service.dart:4110-4118、4372-4444 在成功导出前按恢复规则复核十个独立信封，cc_helper_app/lib/storage/chat_backup.dart:166-180、498-511 在裁剪前检查每条消息时间的有限性和可表示范围。
- C13：已关闭——cc_helper_app/lib/storage/file_raw_store.dart:33-84、137-165 在支持平台按事务独立打开目录并以 flock 互斥，cc_helper_app/test/storage/restore_backup_test.dart:1585-1661 覆盖存活进程不可抢锁、进程退出、同进程正常释放及旧标记，进程存活时引擎强退另见 C17。
- C14：已关闭——cc_helper_app/lib/storage/restore_snapshot.dart:221-237 和 cc_helper_app/lib/storage/storage_service.dart:4567-4593 在删除报错后区分确认缺席、原快照仍在和状态未知，未知时隔离且不逆向写盘，弹窗标题问题另见 T16。
- C15：已关闭——cc_helper_app/lib/notify/reminder_commander.dart:119-147、350-380 在过点分支及事务内保护 consumed、skipped、canceled，cc_helper_app/test/notify/reminder_commander_test.dart:139-189 覆盖三种终态及并发写入 skipped。
- C16：已关闭——cc_helper_app/lib/settings/data_ops.dart:559-586 在预检拒绝超过 200 个不同 id 的包并保留合并容量检查，cc_helper_app/test/agent/cross_domain_backup_test.dart:568-589 对预览和确认均断言本机零读写、零删除。
- T8：已关闭——cc_helper_app/test/settings/data_group_auto_backup_test.dart:451-489 逐份预检四份可用包后注入负笔记时间与越界消息时间并核对零轮转，cc_helper_app/test/storage/restore_backup_test.dart:532-547 另覆盖待裁剪的第 501 条中的最旧坏消息。
- T9：已关闭——cc_helper_app/test/storage/restore_backup_test.dart:313-322、1317-1352 注入删除异常和逆向写失败，覆盖确认缺席及读态未知时实际删除或保留两种结果，并核对重载后的整盘状态。
- T10：已关闭——cc_helper_app/test/storage/restore_backup_test.dart:817-871 挂接生产监听器，在两组超窗场景中等待队列和台账稳定，核对完整终态、未送达项及零重挂重投。
- T11：已关闭——cc_helper_app/lib/storage/storage_service.dart:4450-4471、4561-4563 保留同任务同截止版本已经发布成功的台账，cc_helper_app/test/storage/restore_backup_test.dart:874-899 核对发布成功后重导同包仅一次及另一份新版本包可排程，发布在途和真实改期另见 T13、C21。
- T12：已关闭——cc_helper_app/test/storage/restore_backup_test.dart:1354-1378 给非法目标补齐可写原值并核对零写删，:1664-1683 在合法重放中改动非目标对话键并确认保留新值。
- 新问题：C17 仍成立。取得 flock 后的描述符只在 Dart 异步事务的 finally 中关闭，后台引擎在 9 秒超时可被直接销毁，若持锁 isolate 因此无法继续执行，仍存活的进程会保有描述符，后续事务可能持续超时。现有测试只终止整个子进程或正常释放同进程事务。；C18 仍成立。后台确认物品或扫描从本 isolate 的 getDB() 取旧库，等到前台恢复提交并删除快照后，保存只检查快照缺席，仍能用整份旧库覆盖新物品、记账、体重和联动。；C19 仍成立。首次认领至发布返回之间的 consumed + publishFailed 不在保留集合内，再导入同一 scheduled 包可再次认领并发布。首次成功回写只核对 id，也可能把另一截止版本的台账标为 ok。；T13 仍成立。发布替身立即返回，两轮导入间又明确等待 publishState 为 ok，无法检出尚在发布时第二次认领、提前补投或旧回调污染新版本。；T14 仍成立。ScheduleStore.mutate 的读和整表写分别取目录锁，markReminded 在读改写回调中只重查 id。前台成功恢复若夹在两次取锁之间，后台会写回旧列表，现有双后端用例只覆盖快照遗留时的待办访问。；T15 仍成立。超窗任务写回触发普通同步时，歧义时刻分支可将另一条 consumed + ok 改成 timeNeedsConfirmation，消歧只改 occurrence，同一截止版本可重新排程或迟发。现有测试分别使用固定时区和未消费的歧义任务。；T16 仍成立。snapshotCommitUnknown 的正文与逐键结果说明无法确认，但标题统一显示“恢复未完成”，实际删除成功时用户可能误判应再次导入。组件未覆盖这两种磁盘结局。；T17 仍成立。生产监听夹具未预置可排程日程，也没有通过恢复入口成功写入日程的桥断言，直接调用 ScheduleReminderSync 的测试绕过 restoredKeys 过滤，无法发现漏重排或误重排。；C20 首次恢复的超窗对账可在等待 bridge.cancel 时跨过第二次恢复，随后按 id 将第二次恢复的未来新版本写成 skipped。普通同步看到终局还会撤销新闹钟，即使整个过程从未发布通知也能漏提醒，和 C19 的认领回写窗口不同。；C21 新增的过点保护保留旧终局后，用户实际改期只递增 deadlineRevision，旧 ledger 会原样带入新版本。未来计划分支看到 consumed、skipped 或 canceled 仍撤桥，导致改到明天的提醒不排程。现有新版本测试手工构造了 scheduled 台账，绕过真实编辑。；C22 定时任务恢复直接覆盖 consumedThrough 和 lastRunAt。仅含 scheduledTasks 的旧包若在同一执行点前后重复导入，第一次扫描刚创建的待办或日程会因缺键保留，第二次导入却倒退消费进度，下一次扫描可再次创建记录。现有用例两次恢复之间没有执行任务。；C23 主键写完即 setDB(next)，随后多个独立键仍可能失败，常规主库读者通过缓存会话和 getDB() 可直接读到未提交物品。若简报的临期扫描在此时读取并生成建议，联动保存会排在恢复后执行，即使恢复完整回滚，也可能留下仅源于失败备份的联动记录。；C24 归档排序修订把每个本机话题清洗后的全部消息存入 candidates.messages，读取完整个索引后才挑选 10 个及裁剪至 512 KiB。本机归档持续追加且没有相同数量上限，导出持锁期间的峰值内存随全部归档正文增长，低内存设备上的实际开销未实测。

## 第三方确认（第 2 次）
- C1：已关闭——cc_helper_app/lib/storage/storage_service.dart:4155-4165 在导出前复用主键校验，cc_helper_app/test/settings/data_group_auto_backup_test.dart:451-489 逐份预检四个旧包，断言物品坏行时手动和自动导出都失败且未轮转。本轮仅静态复核，按任务限制未执行测试、构建或设备走查，未启动服务或修改文件。
- C2：已关闭——cc_helper_app/lib/storage/storage_service.dart:4418-4447 在旧版迁移后逐条检查三个时间字段的类型、有限性及正负范围，cc_helper_app/test/storage/restore_backup_test.dart:552-565、642-672 覆盖新旧版本、边界及零写入。
- C3：已关闭——cc_helper_app/lib/settings/data_ops.dart:343-364 注入同一历史源，cc_helper_app/lib/storage/storage_service.dart:4366-4373 在目录事务前取得历史写链，cc_helper_app/lib/agent/chat_history.dart:471-482、803-814 让内部替换直接执行，外部追加和归档等到提交或回滚结束。
- C4：已关闭——cc_helper_app/lib/storage/restore_snapshot.dart:57-86、266-296 持久记录回滚阶段、按写集重放并在目录锁内检查业务访问，cc_helper_app/lib/storage/storage_service.dart:2714-2730 在清空日志处理前恢复，cc_helper_app/test/storage/restore_backup_test.dart:1614-1699、2148-2192 覆盖重建服务及预装载双后端隔离。
- C5：已关闭——cc_helper_app/lib/storage/storage_service.dart:4285-4291 仅把已提交键传给恢复信号，cc_helper_app/lib/notify/reminder_engine.dart:93-118 按域过滤业务同步，cc_helper_app/test/storage/restore_backup_test.dart:1198-1215 通过生产监听核对仅笔记提交及回滚均未写删待办或操作桥。
- C6：已关闭——cc_helper_app/lib/notify/reminder_engine.dart:96-105 与 cc_helper_app/lib/notify/recovery_reconciler.dart:405-413 对恢复的待办强制重挂，cc_helper_app/test/storage/restore_backup_test.dart:1218-1263 核对空桥上的 scheduled、deferred 时刻、技术代及回滚无动作。
- C7：已关闭——cc_helper_app/lib/settings/data_ops.dart:576-585 在 upsert 前限制按 id 合并后的容量，cc_helper_app/test/agent/cross_domain_backup_test.dart:591-615 验证 200 条待确认时拒绝新增、允许同 id 更新，两种结局均能立即重导。
- C8：已关闭——cc_helper_app/lib/storage/chat_backup.dart:271-311、327-334、416-438 按归档时间、序号和原序选择完整前缀并校验其余原件，cc_helper_app/test/storage/chat_archives_backup_test.dart:288-335 覆盖乱序、索引冲突、字节裁剪及旧 id 稳定性。
- C9：已关闭——cc_helper_app/lib/storage/chat_backup.dart:198-200 比较实际保留正文，cc_helper_app/lib/settings/data_ops.dart:248-257 区分两种截断，cc_helper_app/test/settings/data_group_import_test.dart:768-792 和 cc_helper_app/test/settings/data_group_auto_backup_test.dart:701-721 覆盖首轮截断及带标记重入的预览、结果和状态行。
- C10：已关闭——cc_helper_app/lib/settings/settings_page.dart:2417 明示本机自动备份仍可能保留清空前个人记忆、笔记等，cc_helper_app/test/storage/chat_archives_backup_test.dart:531 对确认单原文作断言。
- C11：已关闭——cc_helper_app/lib/storage/storage_service.dart:3156-3159、4673-4676 跳过联动的重复影子写并检查必要影子写，cc_helper_app/test/agent/cross_domain_backup_test.dart:678-708 对影子存在、缺席及必要写失败分别验证。
- T1：已关闭——cc_helper_app/test/storage/restore_backup_test.dart:1826-1862 在快照完成、对话写入前暂停，提交真实 history.append，分别让恢复成功和实际落盘后失败，等待两条链再精确比较消息 id 序列。
- T2：已关闭——cc_helper_app/test/storage/restore_backup_test.dart:95-166、213-245、852-883 为独立域构造非空记录，首次落盘、冷启动重导和二次恢复均逐字段比对，并显式规定待办时间戳归一化和定时任务水位。
- T3：已关闭——cc_helper_app/lib/agent/cross_domain.dart:154-168 选择创建时间最早的已决项，cc_helper_app/test/agent/cross_domain_backup_test.dart:276-296 经真实 save 写两条已决和 199 条待确认，按 id 核对仓储和导出并覆盖同刻并列。
- T4：已关闭——cc_helper_app/test/settings/data_group_auto_backup_test.dart:88-123、549-667 使用嵌入式设置与保留滚动的 IndexedStack，运行真实 onAppResumed，逐次检查切换、询问、写包次数以及扫描、简报、晨间仪式顺序和失效停止点。
- T5：已关闭——cc_helper_app/test/storage/restore_backup_test.dart:1664-1699 注入删除快照失败，核对全写集、磁盘和内存回滚、快照原文、重建后 snapshotPending 零覆盖及解除故障后重试。
- T6：已关闭——cc_helper_app/test/settings/data_group_auto_backup_test.dart:50-78、226-247、268-272 将组件目录替换为可控内存实现，只有普通测试排空真实文件队列，cc_helper_app/test/storage/auto_backup_store_test.dart:143-155 保留真实原子重命名失败断言。
- T7：已关闭——cc_helper_app/test/storage/auto_backup_store_test.dart:157-177 与 cc_helper_app/test/settings/data_group_auto_backup_test.dart:669-699 分别核对删除失败后目录原文、新包时间、真实份数、清理提示及下一轮收敛。
- C12：已关闭——cc_helper_app/lib/storage/storage_service.dart:4211-4216 将最终独立信封逐一送入恢复校验，cc_helper_app/lib/storage/chat_backup.dart:166-180、500-513 在裁剪前校验全部消息的创建时间。
- C13：已关闭——cc_helper_app/lib/storage/file_raw_store.dart:164-187、238-303 对支持平台逐次打开目录并使用非阻塞 flock，cc_helper_app/test/storage/restore_backup_test.dart:2194-2279 覆盖进程中断、正常互斥、旧标记和异常释放。
- C14：已关闭——cc_helper_app/lib/storage/restore_snapshot.dart:224-241 与 cc_helper_app/lib/storage/storage_service.dart:4703-4729 区分确认缺席、原快照仍在和结果未知，未知时关闭业务入口且不逆向写库。
- C15：已关闭——cc_helper_app/lib/notify/reminder_commander.dart:125-138、415-445 在同步和事务内都保护终局，cc_helper_app/test/notify/reminder_commander_test.dart:141-162、250-277 覆盖三种终局及并发写入 skipped。
- C16：已关闭——cc_helper_app/lib/settings/data_ops.dart:558-566 预检拒绝超过 200 个不同 id 的包，cc_helper_app/test/agent/cross_domain_backup_test.dart:568-589 覆盖预检和确认两次入口的零读取、零写入和零删除。
- T8：已关闭——cc_helper_app/test/settings/data_group_auto_backup_test.dart:451-489 逐份验证满四份可恢复包并注入三类坏数据，cc_helper_app/test/storage/restore_backup_test.dart:674-689 另验证即将被裁掉的旧消息越界也会拒绝。
- T9：已关闭——cc_helper_app/test/storage/restore_backup_test.dart:1701-1736 覆盖删除异常后确认缺席及未知时快照留存、已删两种磁盘状态，核对逆向写故障未触发和重启最终库。
- T10：已关闭——cc_helper_app/test/storage/restore_backup_test.dart:947-1023 安装生产监听并验证一条超窗加已消费及双超窗的逐字段台账、未送达清单和零重投，受阻撤桥的另一时序另列 C25。
- T11：已关闭——cc_helper_app/lib/storage/storage_service.dart:4552-4576 保留同周期已发布台账，cc_helper_app/test/storage/restore_backup_test.dart:1169-1195 验证截止后 20 秒重复恢复同包仅发布一次且不同截止版本可排程。
- T12：已关闭——cc_helper_app/test/storage/restore_backup_test.dart:1738-1762 给非法目标提供原值并断言零写删，cc_helper_app/test/storage/restore_backup_test.dart:2281-2299 验证合法重放保留非目标对话的新值。
- C17：未关闭——cc_helper_app/lib/storage/file_raw_store.dart:132-139、253-287 在持锁登记失败后仍执行事务，而退出接管必须先找到登记，cc_helper_app/test/storage/restore_backup_test.dart:1950-1971 只终止已登记的持锁者。
- C18：已关闭——cc_helper_app/lib/storage/storage_service.dart:3045-3058、3063-3119 在目录事务内重读主库并按唯一 id 和原值合并物品，cc_helper_app/test/storage/restore_backup_test.dart:2008-2092 用独立 isolate 验证扫描、确认、补偿及其他主库字段保留。
- C19：未关闭——cc_helper_app/lib/notify/publish_gate.dart:526-546、555-586 已按认领身份回写，但在途集合仅当前 isolate 可见，cc_helper_app/lib/notify/recovery_reconciler.dart:312-314、477-493 的补投额度也仅绑定当前 TodoStore，独立后台引擎仍能与前台重复发布。
- T13：未关闭——cc_helper_app/test/storage/restore_backup_test.dart:1026-1073 已暂停发布并检查成功、失败和改版，但两次导入和对账都用同一服务、固定时钟，只统计发布次数，未逐次区分恢复写与重新认领写。
- T14：已关闭——cc_helper_app/lib/storage/storage_service.dart:1691-1734 让日程读改写共用事务，cc_helper_app/lib/agent/commands/schedule_commands.dart:423-439、459-470 与 cc_helper_app/lib/notify/publish_gate.dart:418-443 复核事件、计划点和认领，cc_helper_app/test/storage/restore_backup_test.dart:2095-2146 覆盖两种顺序和旧回调。
- T15：已关闭——cc_helper_app/lib/notify/reminder_commander.dart:453-484 在歧义挂起前及写账时保护终局，cc_helper_app/test/storage/restore_backup_test.dart:1116-1135 和 cc_helper_app/test/notify/reminder_commander_test.dart:227-248 覆盖生产二次同步、消歧和并发认领。
- T16：已关闭——cc_helper_app/lib/settings/settings_page.dart:2872-2898 单列待核实标题，cc_helper_app/test/settings/data_group_import_test.dart:556-589 核对两种实际删除结果、逐键未知、暂停读写及重开后最终数据。
- T17：已关闭——cc_helper_app/test/storage/restore_backup_test.dart:967-975、1137-1167 由生产监听处理可排程新日程、仅笔记及日程写后回滚三种恢复，核对桥标识、版本、时刻、旧原文和零撤销。
- C20：已关闭——cc_helper_app/lib/notify/recovery_reconciler.dart:415-428 在撤桥前按预期任务写账，cc_helper_app/lib/notify/reminder_commander.dart:158-170、223-264 串行并复核桥动作，cc_helper_app/test/storage/restore_backup_test.dart:1075-1114 覆盖撤桥受阻与取号后改期。
- C21：已关闭——cc_helper_app/lib/agent/commands/todo_commands.dart:258-278 仅在真实日期或时刻变化时递增版本并清除旧终局，cc_helper_app/test/notify/reminder_commander_test.dart:164-225 通过实际编辑验证改期重排及标题、配置、时区变化不复活。
- C22：已关闭——cc_helper_app/lib/storage/storage_service.dart:4580-4602、4695-4697 对同 id 同规则合并较新消费进度，cc_helper_app/test/storage/restore_backup_test.dart:1266-1344 交替运行恢复和真实扫描验证三种动作仅执行一次，独立的结果留痕问题见 C28。
- C23：未关闭——cc_helper_app/lib/storage/storage_service.dart:2923-2929、4659-4717 已把恢复主库隔离到提交点，但 cc_helper_app/test/storage/restore_backup_test.dart:1571-1598 只调仓储 list 和 find，未执行要求的真实临期扫描及其排队保存。
- C24：未关闭——cc_helper_app/lib/storage/chat_backup.dart:416-438 已按排序索引逐份处理并继续验证旧原件，但 cc_helper_app/test/storage/chat_archives_backup_test.dart:689-713 仅统计选中信封的编码字节数，缺少多份大归档的峰值内存评估。
- 新问题：C17 写持锁登记或重命名失败时，代码吞掉异常，仍持有目录描述符并进入异步业务回调。如果此时持锁 isolate 被销毁，等待者因缺少登记直接返回，后续事务仍会一直超时，直到整个进程退出。；C19 后台闹钟在独立引擎中先写 consumed + publishFailed 再等待发布，前台恢复虽然保留该认领，却看不到后台 isolate 的 _publishing，仍可把首发当成失败提前补投。补投次数保存在以 TodoStore 为键的 Expando 中，重建后台会话还会重新取得重试额度。；T13 用例暂停了首发，但始终共用同一 isolate 和同一 TodoStore，且认领时钟固定。若重复写入相同的认领值再被内存标记挡住发布，最终账值和发布次数仍可能符合断言，也无法检出跨引擎提前补投。；C23 主库延迟发布已落地，但暂停期间只验证两个仓储的直接读取，没有运行真实 scanExpirySuggestions。扫描会先读物品和联动，再排队按 id 无条件 upsert，若它读到旧库待建议物品，随后恢复提交了同 id 的已确认联动，迟到的 suggested 仍可覆盖刚恢复的决定。；C24 导出已逐份处理，但 onRetainedBytes 只重新编码最终保留前缀，无法测到当前原件、清洗数组和候选编码缓冲同时存在时的峰值。即使另有集合继续保留所有正文，这个断言也可能通过。；C25 恢复对账逐条等待桥动作，第一条写账会同步触发普通 syncAll。若首条在发布时阻塞，普通同步可以先把后面的超窗 scheduled 任务改为 unplanned，原对账随后因 expectedTask 不符跳过，未送达清单会漏掉该任务。；C26 两次日程恢复会异步启动两轮独立全量重排。第一轮若卡在首个事件，第二轮已给后续同 id 事件排好新闹钟，第一轮恢复执行后仍会按旧列表撤销或覆盖新闹钟，原生请求只按 id 区分。；C27 独立信封校验只限制信封时间，笔记行的 updatedAt 只要是有限数字就会被保留。合法 id 和正文配上 8640000000000001 可通过预检并覆盖本机笔记，随后数据中心列表和笔记工具格式化这个值时会超出 DateTime 范围。；C28 同规则恢复只在本机 lastRunAt 严格更大时继承结果。真实超窗留痕只推进 consumedThrough 并写 failed 和原因，不更新 lastRunAt，导入更旧的成功包后就会保留新水位却丢掉失败原因，任务页显示上次执行成功，后续扫描也不会再补回该留痕。

## 追加一轮修订与确认
- C17 认同并已修，登记写入或重命名失败会拒绝业务回调并同步释放描述符和端口，已补两种故障后同进程重新取锁的用例（cc_helper_app/lib/storage/file_raw_store.dart:286、324，cc_helper_app/test/storage/restore_backup_test.dart:2356）。
- C19 认同并已修，待办信封中的本机投递凭据随消费账原子写入，跨引擎核对认领、持有者存活与唯一补投资格，超窗写入也复核凭据，已补独立 isolate 首发成功、失败和异常退出用例（cc_helper_app/lib/storage/storage_service.dart:931、4658，cc_helper_app/lib/notify/publish_gate.dart:523、551、585，cc_helper_app/lib/notify/recovery_reconciler.dart:392、423，cc_helper_app/test/storage/restore_backup_test.dart:2246）。
- T13 认同并已修，第二次导入前推进受控时钟，逐次断言恢复、认领、补投和结果写入顺序、身份与消费时刻，并用同目录独立 isolate 验证交错（cc_helper_app/test/storage/restore_backup_test.dart:1126、2246）。
- C23 认同并已修，持久仓储的临期扫描整段排入恢复共用队列，出队后读取物品与已有决定，已补真实引擎回滚无额外建议、提交保留确认决定用例（cc_helper_app/lib/agent/cross_domain.dart:405，cc_helper_app/test/storage/restore_backup_test.dart:1861）。
- C24 认同并已修，保留末尾坏行测试，增加清洗数组和候选编码缓冲探针，宿主测试在读取第 9、25 份归档时用弱引用检查历史原件、被裁消息及缓冲的可回收性（cc_helper_app/lib/storage/chat_backup.dart:383、442，cc_helper_app/test/storage/chat_archives_backup_test.dart:690、717）。
- C25 认同并已修，恢复对账期间合并普通同步，待重叠批次全部结束再重排，已补首条迟发暂停、后续超窗任务落为 skipped 并进入未送达清单的用例（cc_helper_app/lib/notify/reminder_engine.dart:102、119，cc_helper_app/test/storage/restore_backup_test.dart:1100）。
- C26 认同并已修，日程桥按事件串行，动作前后复核事件并在跨过新提交时按最新记录纠正设备动作，已补首轮被其他事件阻塞及同一事件撤桥在途两类用例（cc_helper_app/lib/notify/schedule_reminder.dart:127，cc_helper_app/test/storage/restore_backup_test.dart:1283、1307）。
- C27 认同并已修，笔记读入时检查 createdAt 和 updatedAt 的可表示范围，已补越界整包拒绝、零写入、自动备份不轮转及边界值在数据中心和笔记工具可展示的用例（cc_helper_app/lib/storage/storage_service.dart:1085，cc_helper_app/test/storage/restore_backup_test.dart:712、730，cc_helper_app/test/settings/data_group_auto_backup_test.dart:458）。
- C28 认同并已修，同规则任务按水位合并结果与原因，保留同一暂停窗口已回算的错过次数，已补实际超窗扫描后重导旧包、执行时刻相等或均为空、再次扫描不重复执行和任务行文案的用例（cc_helper_app/lib/storage/storage_service.dart:4677，cc_helper_app/test/storage/restore_backup_test.dart:1500、1541）。
- C17：已关闭——cc_helper_app/lib/storage/file_raw_store.dart:280-325 在登记写入或重命名失败时抛出事务异常，跳过业务回调并在 finally 同步关闭描述符和端口，cc_helper_app/test/storage/restore_backup_test.dart:2355-2373 分别制造两种故障并断言零回调、临时文件清理和同进程重新取锁，本轮按要求只读核对，未运行测试、构建或设备验证。
- C19：已关闭——cc_helper_app/lib/storage/storage_service.dart:725-752、931-982、4634-4658 将匹配认领的本机凭据与任务原子保存并跨恢复保留，cc_helper_app/lib/notify/publish_gate.dart:522-600 和 cc_helper_app/lib/notify/recovery_reconciler.dart:153-177、419-424 在补投和超窗写账时复核凭据与持有者，cc_helper_app/test/storage/restore_backup_test.dart:2245-2336 覆盖同目录独立 isolate 首发暂停、成功、失败、退出及新会话争用。
- T13：已关闭——cc_helper_app/test/storage/restore_backup_test.dart:510-524、1126-1201 按快照与投递凭据区分恢复、认领、补投和结果写，第二次导入前推进七秒并核对写入顺序、认领身份及消费时刻，另在 :405-422、2245-2336 用独立 isolate 与前台共享目录，未启动真实 Android FlutterEngine。
- C23：已关闭——cc_helper_app/lib/agent/cross_domain.dart:398-446 将持久仓储的物品读取、决定查找和建议保存放进恢复共用队列，cc_helper_app/test/storage/restore_backup_test.dart:1860-1911 在恢复暂停时启动真实扫描，分别核对回滚后主库原文不变和提交后确认决定不被覆盖。
- C24：已关闭——cc_helper_app/lib/storage/chat_backup.dart:382-384、425-445、549-551 暴露实际候选缓冲和清洗数组并保留消息卡片引用，cc_helper_app/test/storage/chat_archives_backup_test.dart:690-770 保留最旧坏行测试并在第九、二十五份读取前用弱引用检查历史对象能否回收，docs/android/requirements/personal-agent-design-2026-12-10.md:247-257 仍注明包大小与实机开销未实测。
- C25：已关闭——cc_helper_app/lib/notify/reminder_engine.dart:95-124 等重叠恢复对账全部结束后才触发合并的普通同步，cc_helper_app/test/storage/restore_backup_test.dart:1100-1123 暂停首条迟发，核对第二条活账保持原值，随后落为 skipped 并作为唯一超窗项进入未送达清单。
- C26：未关闭——cc_helper_app/lib/notify/schedule_reminder.dart:124-175 和 cc_helper_app/test/storage/restore_backup_test.dart:1282-1324 已覆盖两次全量重排，但 cc_helper_app/lib/notify/publish_gate.dart:312-355、388-400 的日程免打扰顺延仍在异步读取权限后按旧事件直接排桥，缺少动作前后复核，仍可通过 cc_helper_app/lib/notify/todo_alarm_bridge.dart:211-226 和 cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/notify/TodoAlarmNative.kt:143-154 的同一请求编号覆盖恢复后的新目标。
- C27：已关闭——cc_helper_app/lib/storage/storage_service.dart:1084-1091、1158-1163、4084-4091、4596-4599 让导入和导出共用笔记行时间范围检查，cc_helper_app/test/storage/restore_backup_test.dart:589-602、711-747 覆盖正负越界整包拒绝、零写入和边界值展示，cc_helper_app/test/settings/data_group_auto_backup_test.dart:451-495 还逐字核对四份旧包未轮转。
- C28：未关闭——cc_helper_app/test/storage/restore_backup_test.dart:1499-1567 已覆盖超窗与同一暂停窗口的错过次数，但 cc_helper_app/lib/storage/storage_service.dart:4674-4690 在水位、执行时刻和错过次数均相等时直接采用包内结果，而 cc_helper_app/lib/notify/scheduled_task_engine.dart:1933-1939、2009-2015、2232-2243 的认领占位和最终结果恰好共用这些值，故认领期间导出的旧包仍会将已确认成功或具体失败原因覆盖为“执行结果未确认”。

## 定点再修一轮与确认
- 处置说明：主会话的决定（2026-12-15，用户未在场、尚未答复）：不替用户放宽标准，定点再修下面点名的意见。
点名的五条都认同，按确认员的建议修并补用例；都在应用层解决，不改 core.dart、todo.dart 及工单其余禁改文件，不新增依赖。
C26：全量重排已经串行，剩下的是发布门日程回调的顺延分支——_handleScheduleCallback 读完日程后还异步读权限和开关，_applySchedule 的 defer 分支仍按读到的旧事件直接排桥。排桥前在同一事件的串行段内重读日程：事件已删或 updatedAt 变了就不排，返回值能区分「没排」；排完再重读，变了就按最新事件重算。走 syncAll 的 reconcile 分支不动。
C28：认领占位（lastError 为 kScheduledTaskErrorClaimPending）和最终结果共用同一执行点与水位。水位与 lastRunAt 相等时，包内是占位而本机是同一执行点的最终结果，保留本机的 lastResult 与 lastError；反过来本机是占位、包内是最终结果时，也不让占位盖掉最终结果。补用例：认领期间导出的包，在本机写完成功或带具体原因的失败后恢复，任务行显示确认后的结果。
C29：把「发布前的资格」（任务在、未完成、同版本、同认领）和「发布后的结果归属」（投递凭据仍是这一笔）分开判断。发布后的回写只核对凭据与账上的 generation、consumedAtEpoch 一致，任务此时已完成也照常把结果记下（成功记 ok，失败把凭据置为不再在途），不改完成状态；发布前那次复核仍要求未完成。补确认员列的交错用例，断言只投一次。
C30：恢复对账在途时不再一律延后。普通同步照常跑，但跳过对账名单里的任务（对账开始时读到的那批），名单外的任务（含用户新建的）立即处理；名单里的过期活账在对账裁决前不被普通同步降级；对账自己写账引起的同步仍合并到对账结束后。补确认员列的用例，核对新任务的设备排程与账。
C31：扫描的队列任务里不再经会话的 load() 等后面的重载。入队前已经装载过，出队后直接读当前内存态并检查读状态，是错误态就不写、如实返回。补确认员列的用例：同一会话先阻塞队首，再依次排入扫描和错误重载，放行后两者和后续写入都能结束。
做不通的不要硬做，停下来说清卡点再来问。全程不运行测试；用例写完整，未执行前不标通过，交接里单列待核对与未实测项。
- C26 认同并已修，日程顺延与全量重排共用同一事件的串行段，排桥前后重读版本，过期回调返回未排程并在必要时纠正设备目标，已补改期、删除、重读失败和在途交错用例（cc_helper_app/lib/notify/publish_gate.dart:383，cc_helper_app/lib/notify/schedule_reminder.dart:126、160、185，cc_helper_app/test/storage/restore_backup_test.dart:1438、1449、1462、1482、1508）。
- C28 认同并已修，同规则、同水位、同执行点的已确认结果优先于认领占位，已补认领期间真实导出后双向恢复成功与具体失败原因、核对任务行文案及不重复执行的用例（cc_helper_app/lib/storage/storage_service.dart:4684、4693，cc_helper_app/lib/notify/scheduled_task_engine.dart:179、1935，cc_helper_app/test/storage/restore_backup_test.dart:1752）。
- C29 认同并已修，发布前仍要求任务未完成，发布后按投递凭据、generation 和 consumedAtEpoch 回写结果并保留完成状态，已补成功后撤销完成或重导旧包仅投一次及失败后结束在途的用例（cc_helper_app/lib/notify/publish_gate.dart:515、564、575，cc_helper_app/test/storage/restore_backup_test.dart:1272、1322）。
- C30 认同并已修，普通同步只跳过在途恢复名单内的任务，对账自身写账引起的同步合并到收尾，已补首发阻塞时新建下一分钟提醒、跨分钟核对设备排程与账并实际调用发布门的用例（cc_helper_app/lib/notify/reminder_engine.dart:105、130、137，cc_helper_app/lib/notify/recovery_reconciler.dart:342，cc_helper_app/lib/notify/reminder_commander.dart:294，cc_helper_app/test/storage/restore_backup_test.dart:1144）。
- C31 认同并已修，临期扫描只在入队前等待装载，队列内直接读取当前内存并检查读态，联动读写也复用已装载入口，已补同一会话阻塞队首后依次排入扫描和错误重载并核对后续保存的用例（cc_helper_app/lib/agent/persisted_data.dart:400，cc_helper_app/lib/agent/cross_domain.dart:430、433、463，cc_helper_app/test/agent/cross_domain_backup_test.dart:620）。
- C26：已关闭——cc_helper_app/lib/notify/schedule_reminder.dart:126-197 将顺延和全量重排按事件 ID 串行，桥动作前拒绝旧版本、动作后按最新事件纠正，cc_helper_app/test/storage/restore_backup_test.dart:1534-1576 覆盖首轮阻塞后旧目标撤销、覆盖及同 ID 撤桥在途三种情形并断言最终设备桥。
- C28：已关闭——cc_helper_app/lib/storage/storage_service.dart:4675-4701 分别比较消费水位、执行时刻、同一暂停窗口的错过次数及认领占位，cc_helper_app/test/storage/restore_backup_test.dart:1751-1884 覆盖真实扫描超窗后执行时刻相等或均为空、同点确认结果双向恢复、错过次数、任务行文案和再次扫描不执行。
- C29：已关闭——cc_helper_app/lib/notify/publish_gate.dart:515-523、561-592 在发布前检查未完成，发布后根据投递凭据、技术代和消费时刻写回当前任务，cc_helper_app/lib/storage/storage_service.dart:728-744、4637-4662 保留同周期认领，cc_helper_app/test/storage/restore_backup_test.dart:1271-1346 断言成功后撤销完成或重导旧包仍仅投一次、失败后结束在途且保留完成状态。
- C30：已关闭——cc_helper_app/lib/notify/reminder_engine.dart:104-142、cc_helper_app/lib/notify/recovery_reconciler.dart:342-351 和 cc_helper_app/lib/notify/reminder_commander.dart:283-295 让恢复快照外的新任务立即同步，cc_helper_app/test/storage/restore_backup_test.dart:1144-1190 断言首发阻塞时新建任务已排桥、跨分钟后账仍有效且经发布门仅投一次。
- C31：已关闭——cc_helper_app/lib/agent/cross_domain.dart:406-433、460-464 在入队前等待装载，队列内使用 cc_helper_app/lib/agent/persisted_data.dart:399-413 和 cc_helper_app/lib/agent/cross_domain.dart:125-133、151-183 的已装载读写入口，cc_helper_app/test/agent/cross_domain_backup_test.dart:619-661 覆盖同会话堵住队首后依次排扫描、错误重载并验证后续保存完成（本次五项均仅静态核对源码，按分工未运行测试、未连接设备、未启动服务）。

## 第一次收尾核对（运行 dwfrun-9a456ead-f9cd-4b93-b9e9-3d76991caa82，以下为当时记录）
- 处理说明：主会话的决定（2026-12-15，用户未在场、尚未答复）：不替用户放宽标准。三条都认同，已由主会话直接处理并补用例；只动应用层与一份测试，不改 core.dart、todo.dart 及工单其余禁改文件，不新增依赖。
C32（恢复名单按 ID 整条跳过）：recovery_reconciler.reconcile 的 onSnapshot 改为交出本轮读到的任务快照（id→任务）；reminder_commander 新增 sameReminderPlan（只比完成、截止日期与时刻、截止版本、提醒配置，不含账），sameReminderTask 改为先比它再比账（结果不变）；syncAll 的 skipTask 改为收任务；reminder_engine._reservedForBackup 只在任务与快照逐项相同时才跳过——阻塞期间改期、完成或新设提醒的任务立即交给普通同步，旧快照随后的撤桥因任务已改而退出；没改过的待裁决活账仍留给对账。
用例（restore_backup_test.dart）：恢复首发阻塞时给名单内无账待办新设下一分钟的截止提醒，跨分钟前排桥且到点只投一次。
C33（同版日程两轮重排不分先后）：schedule_reminder.dart 每轮全量同步在读库前取只增的批次号，发布门顺延取自己的批次号；各事件记下最近一次完成设备动作的批次与事件版本（_settled）；旧批次走到同一版事件时，更新批次已处理过就跳过，不按自己较晚的到达时刻重算、撤桥。顺延本身不受此限（它是对桥的纠正），记录只往更新的批次覆盖、不回退（事件已删除时移除）。
用例：同版日程两轮重排，首轮跨过基础点后才放行也不撤销第二轮排好的顺延闹钟。
C34（恢复旧包把 updatedAt 恢复成旧值）：scheduled_task_engine._claimAndRun 加参数 unconsumedOnly，只有到点扫描传 true——认领事务内再核「计划点严格晚于当前 consumedThroughMs」，否则按已消费返回；暂停补跑两条路径（resumeTask catchUp、confirmResumeCatchUp）保持默认 false、行为不变。
用例：到点扫描等通知权限期间手动执行并重导扫描前的包，放行后按水位判已消费不重复执行（新增测试替身 _PermissionPausingGateway）。
实际执行（主会话，运行停下、无子代理时，一次只跑一个）：
1. 三条新用例：flutter test --concurrency=1 test/storage/restore_backup_test.dart --name "名单内无账待办|同版日程两轮重排|到点扫描等通知权限期间" → 3 条全过。
2. 反向对照：三处修复各临时关掉再跑同三条 → C32「提醒对账和后续同步未收敛」、C33 多出一次 cancel:schedule:quiet、C34 executedCount 实际 1；随后五个源文件按字节还原（cmp 一致）。
3. 导入这五个改动源文件的 13 个测试文件整体串行跑两遍（清理静态检查提示前后各一遍）→ 各 357 条全过、0 失败。
4. 对六个改动文件 flutter analyze → 无问题。顺带清掉这三个文件里此前修订轮留下的 4 条静态检查提示（reminder_commander 2 条、schedule_reminder 1 条、测试文件 1 条），不改变行为。
未执行：完整 npm run check、Kotlin 编译、真机——留给第 13 步门禁与后续。
提醒：全量 flutter analyze 此刻还有 36 条问题（35 条提示，加 test/settings/auto_backup_preferences_test.dart:93 一处编译错误 SerialWriteQueue 未定义），都在我这次没碰的文件里、来自此前的施工与修订轮，留给门禁的修复轮。
已知不在本次范围：日程基础点已过之后才开始的普通同步仍会按「过点不排」撤掉发布门顺延的闹钟（P1-1 既有行为，未运行验证）。
- C32：已关闭——cc_helper_app/lib/notify/recovery_reconciler.dart:343-353 交出本轮任务快照，cc_helper_app/lib/notify/reminder_engine.dart:128-150 与 cc_helper_app/lib/notify/reminder_commander.dart:169-190、250-257、293-307 按完成状态、截止时间、版本和提醒配置放行变更，撤桥前再核对任务及台账，cc_helper_app/test/storage/restore_backup_test.dart:1209-1255 已断言原无账任务跨分钟前排桥、未改活账受保护、旧快照不撤新桥且两次回调只投一次（本轮仅静态核对，按要求未运行测试）。
- C33：未关闭——cc_helper_app/lib/notify/schedule_reminder.dart:109-118、145-152、175-187、211-229 在同一 isolate 内能拦住已登记的旧批次，但新批次排桥成功后若复读失败就没有登记，旧批次仍可过点撤桥，且 cc_helper_app/test/storage/restore_backup_test.dart:1495-1498、1625-1652 用的是 07:30 截止时提醒，按 cc_helper_app/lib/notify/reminder_planner.dart:460-469、513-514 和 cc_helper_app/lib/notify/publish_gate.dart:185-188，07:33 已超窗，未覆盖意见要求的 08:05 仍可投递的顺延目标（未运行测试）。
- C34：已关闭——cc_helper_app/lib/storage/storage_service.dart:4674-4703、4796-4798 保留同规则较新水位与执行时刻，cc_helper_app/lib/notify/scheduled_task_engine.dart:1218-1225、1356-1362、1877-1885、1899-1906、1922-1961 仅对普通到点扫描在认领事务内拒绝不晚于现水位的计划点，两条确认补跑路径不受此限，cc_helper_app/test/storage/restore_backup_test.dart:400-413、1846-1899 已断言权限等待期间手动执行再重导旧包后仅有一条待办且执行时间和水位均未回退（未运行测试）。
- **C35（high）** cc_helper_app/lib/notify/schedule_reminder.dart:180-186、203-228，cc_helper_app/lib/notify/todo_alarm_bridge.dart:184-189、211-243：新批次即使排桥返回 false 或撤桥失败，只要复读内容一致也会写入 _settled。若第二轮临时排桥失败、第一轮在基础点前恢复且桥已可用，第一轮仍被跳过，设备上可能没有任何闹钟。 → 建议：按设备动作返回值记录是否成功，保留此前成功的记录，成功排桥后也要防止复读异常丢掉本次记录。补测第二轮返回 false、第一轮过点前接手成功，以及排桥成功后复读一次失败、旧批次跨点放行两种顺序。
- **C36（low）** cc_helper_app/lib/notify/schedule_reminder.dart:112-126、149-152、175-177、211-225：静态 _settled 为每个处理过的日程保留记录，普通删除或导入另一批日程后，已消失的 ID 不再进入遍历，首次复读发现已删除也会提前返回。只有设备动作在途时恰逢删除才会执行 remove，长期运行时历史 ID 会持续累积。 → 建议：按仍在执行的批次保留必要记录，当没有更早的同步批次可能访问时释放对应记录，并覆盖多轮导入、删除及清空后的回收。

## 第二次收尾核对（主会话处理剩余意见）
- 处理说明：主会话于 2026-12-15 决定直接修复并再次交独立复核，未代用户接受任何未关闭项。上次收尾核对确认 C32、C34 已关闭，C33 的登记时机与用例覆盖未达标，并新发现 C35、C36。原件见 29186790 与上一运行的收尾核对记录，改动前已在本地保留 1c9b8ebe。以下五项请按当前代码逐条核对，原意见中的行号指修复前版本。
C32 由恢复对账交出任务快照，普通同步按完成状态、截止日期及时刻、截止版本与提醒配置比较任务。名单内新设提醒也能及时排程，未改动的待裁决活账仍受保护。用例覆盖阻塞期间为无账待办设下一分钟提醒、跨分钟前排桥、到点只发一次。
C33 日程同步在读库前取批次号，发布门顺延单独取号。设备操作成功即在复读前登记。更新批次已处理同一版本时，旧批次跳过。用例改成 08:30 开始、提前一小时，第二轮在 07:30 前排好顺延闹钟，07:31 放行首轮仍保留 08:05 的目标，到点经发布门只投一次。
C34 定时任务只在普通扫描认领事务中要求计划点晚于当前消费水位。明确确认的暂停补跑保留原行为。用例覆盖等待权限期间手动执行、重导旧包、再放行扫描。
C35 排程和撤销返回失败不登记，保留之前的成功记录。新增两条用例，分别覆盖新批次排程失败后首轮过点前接手、排程成功后复读失败且首轮跨点放行不撤销。
C36 全量同步与顺延都在 finally 中注销批次。没有更早批次可能读取的登记随即移除，没有在途批次时清空。用例覆盖多轮替换、删除和清空后登记数归零。以上用例在 test/storage/restore_backup_test.dart。
主会话串行验证了四条日程用例。反向对照中，忽略设备返回值、延后登记、不回收、取消跳过分别触发 1、1、4、2 条预期失败，每次都按字节还原。八个相关文件 335 条通过。
按正式检查的格式策略整理已跟踪文件后，修复静态分析的 46 条问题，其中包括测试缺少队列导入、恢复分支仅在返回 Future 时等待。全量 flutter analyze 无问题。本批 21 个测试文件首次 558 通过、17 失败。修复对话页测试视口、生命周期迁移顺序、会话与队列创建环境和归档回收的等待条件后，复测 575 条通过。
主会话额外启动的一遍 npm run check 已中止，未计通过。中断前有 11 条清空入口点击失败、1 条示例日期与系统日期重合，小组件启动用例还在等待。另改三个测试文件，点击前滚动到目标，笔记日期避开设备当天且保留整包断言，小组件让内存盘事务与平台消息各自推进，暂停写入时检查快照并在放行后核对业务读取。三个文件定向 28 + 6 条通过，静态分析无问题。请一并核对这些测试的断言是否有效。
完整检查由第 13 步执行。Kotlin 编译另行核对。真机走查和装机仍暂缓。
- C32：已关闭——本次仅静态核对，未运行测试、构建或设备检查，cc_helper_app/lib/notify/recovery_reconciler.dart:343-347 交出任务快照，cc_helper_app/lib/notify/reminder_engine.dart:128-150 与 cc_helper_app/lib/notify/reminder_commander.dart:172-184 按完成状态、截止日期及时刻、版本和提醒配置保护未变任务，cc_helper_app/test/storage/restore_backup_test.dart:1224-1271 断言名单内无账待办新设提醒后跨分钟前已排桥、超窗活账仍保留、到点回放实际载荷只发布一次。
- C33：已关闭——cc_helper_app/lib/notify/schedule_reminder.dart:109-128、151-166、241-255 在读库前取批次号，顺延独立取号，旧轮遇到更新轮已处理的同版事件即跳过，cc_helper_app/test/storage/restore_backup_test.dart:1640-1689 用 08:30 开始、提前一小时的同版事件断言 07:31 放行首轮后仍仅有一次排桥且 08:05 目标有效。
- C34：已关闭——cc_helper_app/lib/storage/storage_service.dart:4684-4709 保留同规则的较新水位和执行时刻，cc_helper_app/lib/notify/scheduled_task_engine.dart:1877-1885、1922-1959 在普通扫描的认领事务中拒绝不晚于当前水位的计划点，两个明确补跑入口 1218-1225、1356-1362 沿用默认分支，cc_helper_app/test/storage/restore_backup_test.dart:1946-1999 断言等待权限时手动执行再重导旧包后只创建一条待办且执行时刻不回退。
- C35：已关闭——cc_helper_app/lib/notify/schedule_reminder.dart:191-199、273-293 将排桥和撤桥的实际返回值传给登记函数，失败时不动此前记录，成功时先登记再复读，cc_helper_app/test/storage/restore_backup_test.dart:1701-1734 覆盖新轮排桥失败后旧轮接手和成功后复读失败仍挡住过点旧轮撤桥两种顺序。
- C36：已关闭——cc_helper_app/lib/notify/schedule_reminder.dart:137-139、164-166、202-213 在全量同步和顺延的 finally 中注销批次，按最早在途批次清除无用记录并在全部结束时清空，cc_helper_app/test/storage/restore_backup_test.dart:1679-1689、1736-1752 断言重叠期间保留登记、结束后归零及多轮替换和清空后不累积。

### 第二次收尾核对新增意见

出自运行 dwfrun-faa414a6-d5d4-412a-94dd-b985e4cf4511。本轮测试意见原编号 T1，与首轮重名，此处及之后统一记为 T18。
- **C37（high）** cc_helper_app/lib/notify/reminder_engine.dart:118-135、147-150，cc_helper_app/lib/agent/commands/todo_commands.dart:258-279，cc_helper_app/lib/core_logic/todo/todo.dart:821-833，cc_helper_app/lib/notify/reminder_commander.dart:599-646，cc_helper_app/lib/notify/publish_gate.dart:169-172、276-279：恢复首发阻塞期间，给无账待办设 18:01 截止提醒，等排桥完成后又改成 19:01 截止、提前一小时提醒，两次基础点都是 18:01，但第二次编辑递增了截止版本并保留活账。普通同步和恢复收尾都会命中 sameTarget 而不更新桥上的载荷，旧快照也无法处理已改任务，到点唯一的旧版本载荷会被发布门按 oldRevision 丢弃。 → 建议：让截止版本变化时即使目标时刻相同也能用新版本重挂闹钟，保持同目标不空增技术代。补测阻塞期间连续上述两次编辑，在 18:01 前放行恢复，核对最后有效载荷的截止版本与库内相同并回放验证只发一次。
- **T18（medium）** cc_helper_app/test/storage/restore_backup_test.dart:484-497、1507-1509、1685-1698，cc_helper_app/test/notify/reminder_engine_fakes.dart:52-59，cc_helper_app/lib/notify/publish_gate.dart:179-183、348-349：新增的 08:05 投递断言把手写的 deferredAlarm 送入发布门，桥状态只核对了 ID、版本和时刻。若实际排桥载荷的 generation 误改为非零，真实回调会转入重新对账，测试仍会拿固定的 0 得到已投递结果。 → 建议：从 bridge.scheduled.single 取出本轮实际载荷，核对 source 和目标时刻，并用同一载荷两次调用发布门，保留只发布一次的断言。

## 第三次收尾核对（主会话处理新增意见）
- 处理说明：主会话在 2026-12-15 对第二次收尾核对新增的 C37 与 T18（原输出 T1）逐项修复。两次独立核对原记录见 29186790、42f38ecb。C32 至 C36 在第二次复核中均已关闭。本次未替用户接受缺陷。原意见行号指修复前版本。
C37 在真实恢复监听的测试中已复现。18:01 截止改成 19:01 截止并提前一小时提醒，设备载荷版本实际为 2，库内为 3。TodoStore 在写入成功且活账技术代相同时记录改期后的版本。指挥器在同一目标重挂前重新核对该标记，成功才按版本和技术代确认。失败可重试，并发同步不重复更新。标记只留本会话，终态、删除、换代、清空及待办恢复提交时清理，冷启动和恢复对账仍按现行记录强制重挂。
恢复测试在到点前结束阻塞，断言实际载荷版本 3、技术代 1、目标不变，旧载荷被拒绝，实际新载荷重复回调只投一次。指挥器另测普通与免打扰两个分支，包括写盘失败、排程失败、并发重试和仅改标题。
T18 改用 bridge.scheduled.single，核对来源、目标、编号、截止版本与技术代，08:05 用同一个设备载荷回调两次，核对只投一次。临时将日程技术代改为 1 后，测试在实际值 1 与期望值 0 不符处失败。
主会话验证了六条定向用例和两条重试用例，四个改动文件 flutter analyze 无问题。单独去掉冷启动联动透传或三条规则中的任一观测点，各在相应断言处失败。五次反向对照都按字节还原，五条正向复测通过。Android 调试 Kotlin 离线缺少 checker-qual 3.41.0，改由项目的依赖源解析后 :app:compileDebugKotlin 通过。正式检查由本工作流执行，装机和真机验收仍暂缓。
- C37：已关闭——只读核对（未运行测试或构建）确认 cc_helper_app/lib/storage/storage_service.dart:989-1009、1042-1051 在写盘成功后登记同代改期，cc_helper_app/lib/notify/reminder_commander.dart:599-654 在同目标排桥前复核标记、沿用技术代并仅在成功后确认，cc_helper_app/test/storage/restore_backup_test.dart:1273-1319 在首发阻塞期间连续改期、到点前放行，核对实际载荷版本与库内均为 3、技术代仍为 1、目标仍为 18:01，回放旧载荷被拒且新载荷两次回调只投一次。
- T18：已关闭——只读核对（未运行测试）确认 cc_helper_app/test/storage/restore_backup_test.dart:484-497、1739-1754 从桥实际记录的 scheduled.single 取得排程，核对 08:05、alarm、schedule:quiet、版本 1 和技术代 0，向发布门两次传入同一 payload 并断言只投一次，能识别 cc_helper_app/lib/notify/publish_gate.dart:179-183、348-349 所示的非零技术代转对账分支。
- **T19（medium）** cc_helper_app/test/notify/reminder_commander_test.dart:648-674，cc_helper_app/test/support/fake_raw_store.dart:105-112，cc_helper_app/lib/storage/storage_service.dart:825-826、1042-1051：新用例让版本 2 写盘失败后，只拿盘上的版本 1 同步，随后又成功写入版本 2。按代码推演，即使把刷新标记的清理和登记误移到写盘之前，错误登记的 (2, 1) 也匹配不到 (1, 1)，后续成功写入又掩盖了错误，现有断言无法识别这一回归。 → 建议：写盘失败后直接断言 needsAlarmRefresh(id, 2, 1) 为假，再在版本 2 排桥失败、等待重试时注入版本 3 写盘失败，确认版本 2 的刷新请求仍在且并发重试只成功重挂一次。

## 第四次收尾核对（主会话补强失败时序测试）
- 处理说明：主会话于 2026-12-15 处理第三次收尾复核新增的 T19。上轮已关闭 C37、T18，记录见 97632a74。本轮仅修改 test/notify/reminder_commander_test.dart，保留正式检查与全部验收条件。
原测试在错误地提前登记和清理后仍两条通过。现对正常、免打扰两组测试注入两次真实写失败，分别断言失败原因、写入尝试、盘上原文不变。第一次确认版本 2 没有登记。版本 2 已落盘但设备重挂失败时再让版本 3 写盘失败，核对版本 2 的待重挂请求仍在，版本 3 没有登记。并发重试成功后检查登记已经清除。
主会话临时调换生产代码顺序验证。把清理和登记都放在写入之前时，两条都在第 673 行按预期失败。只把清理提前时，两条都在第 691 行按预期失败。每次还原 storage_service.dart 后均逐字比对，最终两条正向用例通过，单文件静态分析无问题。测试命令为 flutter test --no-pub --concurrency=1 --reporter expanded --plain-name 同目标改期后更新载荷失败 test/notify/reminder_commander_test.dart。
- T19：已关闭——只读核对，未运行测试：cc_helper_app/test/support/fake_raw_store.dart:105-112 先记录写入尝试，命中故障键即返回失败且不改盘，cc_helper_app/lib/storage/storage_service.dart:825-826、1042-1051 按版本和技术代精确匹配，写成功后才清理和登记，因此 cc_helper_app/test/notify/reminder_commander_test.dart:626-697 的正常、免打扰两组用例均能在第 673 行检出版本 2 提前登记，在版本 2 排桥失败、版本 3 写盘失败后于第 691-696 行检出旧请求被提前清理或新请求被误登记，第 698-723 行再核对并发重试仅一次重挂成功、另一次保持原计划且刷新标记已清除。

- 门禁：静态检查：未通过（第 1 轮）
- 门禁：  修理工第 1 轮：已为门禁点名的六处跨行 if 补齐花括号，位置为修复前的 cc_helper_app/lib/storage/restore_snapshot.dart:68 和 cc_helper_app/test/storage/restore_backup_test.dart:671、1732、2369、2482、3192，保留原有条件、分支逻辑和测试断言。执行 `cd cc_helper_app && f…[已截断，原长 283 字符]