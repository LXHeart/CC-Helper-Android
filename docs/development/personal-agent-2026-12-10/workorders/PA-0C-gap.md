# PA-0C-gap 施工工单：补齐 P1-8 已定缺口（窗口档位设置、删除归档入口、归档超 50 个提示）

- 设计依据：`docs/android/requirements/personal-agent-design-2026-12-10.md` 第九章（1341–1503 行）中三处已拍板条目——Q1（1495 行：设开关，8 / 12 / 20 三档，默认 12）、Q2（1496 行：不设硬上限，超过 50 个时提示用户）、Q3（1497 行：提供删除入口，走强确认，删归档键 + 索引行，清空对话历史仍不碰归档键）；「总则」（10–53 行）、「基线口径表」（54–66 行）。三处在设计 4.5「明确不做项」表（1446 / 1448 行）中行名与理由相反（核对 contradiction-1、复核成立），本工单按做项收，合入工单 PA-0C 步骤 11 已把这两行移出不做项表。
- 缺口事实（核对 gap-1/2/3，本次 `git grep origin/p1-8-multi-session` 独立复核：`deleteArchive|removeArchive` 与归档「50 / 上限」相关逻辑在分支 lib/test 均无命中，档位仅 `context_window.dart` 一处 `const`）——分支完全没有这三个功能，本工单从零施工。
- 依赖声明：**硬依赖批次 PA-0C**（`p1-8-multi-session` 合入工作分支；README §4 批次表 `README.md:91–92`：PA-0C-gap 紧随 PA-0C）。本工单全部落在合入后的代码之上；文中「分支 :N」行号是 P1-8 提交内行号，合并解冲突后必然漂移，施工一律先按符号名重新定位（`grep` 符号），行号仅作定位起点（README.md:281 同口径：按章节标题与符号指路，不靠行号）。
- 本章没有独立的「验收标准」小节（第九章结构 4.1–4.10，无验收小节）。本工单的「验收对照」（§8）以 Q1 / Q2 / Q3 拍板内容与 4.2 目标充当验收项来源，如实映射，不编造验收条目。
- 本工单内 6 个「工单拍板项」（§3）是核对环节指出的欠规定处（档位持久化键、删除入口位置、删除顺序与失败语义、强确认文案、提示位置与文案、档位与旧报告的呈现关系文档均未定），已在此定死；评审员可推翻，推翻须同步改对应步骤与测试。

## 1. 目标与范围

**目标：**

1. **窗口档位设置（Q1）**：设置页「对话」组提供 8 / 12 / 20 三档开关，默认 12；`_buildRequest` 按用户档位组装，`ContextWindowReport.limit` 呈现实际生效档位；档位持久化并在重启后读回。
2. **删除归档入口（Q3）**：归档列表页提供删除，走强确认（OV-6），删除 = 删归档键 + 摘索引行；「清空对话历史」仍不碰归档键（既有纪律不动）。
3. **归档超 50 个提示（Q2）**：不设硬上限，第 51 个归档照常成功；归档数超过 50 时在归档列表页如实提示用户。

**明确不做项（越界即停）：**

- **不做归档备份**（`chat.archives` 键）：归属第一章 P0-C / PA-3A 段二（设计 4.6），本工单不顺手做；`exportBackup()` 与 `coreExportPayload()` 一行不改，备份键仍 20。
- **不做归档恢复 / 继续对话**（Q4 已定不提供，1498 行）；想继续旧话题仍是另开新话题手动引用。
- **不做归档硬上限与自动删除**：Q2 备选项「超过自动删最早」**未被选择**，不实现；超 50 只提示、不阻断、不删任何数据。
- **不改 `deriveArchiveTitle`**（Q6 已定不需要省略号，1500 行）；标题仍 20 字原样截断。
- **不做多会话并行 / 会话间切换**（文档 1449 行）、**不做 token 精确计量**（1450 行）。
- **不新增 Agent 工具、备份键、清空槽，不动 journal 与 `ModuleKey`**（六项口径全不变，见 §7）。
- **不改归档「只读」定位**：查看页不加输入区、不加可执行控件（`chat_archive_view_page.dart` 文件头 P1-8 分支 :7–11 明写「只读：没有输入区、没有重试 / 放弃、没有卡片动作」）；删除入口只放列表页（拍板项 D）。
- **不动强确认之外的不可逆写**：除「删除归档」这一新动作外，不新增任何写路径；档位切换是纯偏好，不触发任何数据写。

## 2. 涉及文件清单

**修改（无新增文件；删除口接口与实现都落在 P1-8 已有的 `chat_history.dart`，提示与入口落在 P1-8 已有的两页）：**

| 路径 | 符号（合入后需按符号重新定位；括号内为 P1-8 分支内行号） | 改什么 |
|---|---|---|
| `cc_helper_app/lib/agent/context_window.dart` | `kContextWindowMaxEntries`（分支 :20，语义改为「默认档」）、新增 `kContextWindowChoices`、新增档位解析函数 | 新增 `const List<int> kContextWindowChoices = <int>[8, 12, 20];`；新增 `int resolveContextWindowEntries(Object? raw)`——值为三档之一则原样返回，否则返回默认 12（读回防御：手写坏值 / 旧版本无值都不炸）；`kContextWindowMaxEntries` 保留为默认档常量，文件头「改上限只改一处」注释（分支 :7–8）按三档口径改写 |
| `cc_helper_app/lib/settings/settings_store.dart` | `SettingsPrefKeys`（:33 起，键名模式 `'cc_helper.<name>'`，样例 :37 `cc_helper.dnd_start`）及既有读写封装 | 新增轻偏好键 `cc_helper.chat_context_window`（int，缺省 / 非法回退 12），走既有 SharedPreferences 通道（核对员 workItems 未列此文件，属工单按「现有轻偏好模式补」口径补充的落点） |
| `cc_helper_app/lib/chat/chat_controller.dart` | `_buildRequest` 的裁剪点（分支 :1136–1140 用 `kContextWindowMaxEntries`）与 `contextReport` 记入（分支 :1264–1281，`limit: kContextWindowMaxEntries`） | 裁剪与报告改用「当前用户档位」（经 Riverpod 读偏好，解析走 `resolveContextWindowEntries`）；报告 `limit` 记实际生效档位；`chatHistoryStatsProvider` / `chatArchivesProvider`（分支 :168 / :180）不动 |
| `cc_helper_app/lib/settings/settings_page.dart` | `_chatGroup`（分支 :1083–1148）四行；「最近一次发送」行未发送态 description 写死「上下文上限 $kContextWindowMaxEntries 条」（分支 :1136） | 对话组新增「上下文窗口」行（valueText 显当前档位，onTap 三档选择，交互形式按设置页既有选项行模式实现）；未发送态文案改为显示当前档位；`_startNewTopic` / `_openArchives` 不动 |
| `cc_helper_app/lib/agent/chat_history.dart` | `ChatHistoryArchiver`（分支 :254–271）与两源实现（内存 :331–380、持久化 :752 起、串行写链 :429、`_archiveSeq` :301/:432、`_encodeIndex` :919–927） | 新增归档删除口：`abstract class ChatHistoryArchiveDeleter`（`Future<void> deleteArchive(String id)`），内存源与持久化源各自实现（接口分离，与既有 `ChatHistorySource` / `Writer` / `Updater` / `Clearer` / `Archiver` / `StatsSource` 同模式）；语义见 §3 拍板项 C |
| `cc_helper_app/lib/chat/chat_archives_page.dart` | `ChatArchivesPage`（分支 :32）build 与列表行 | ① 列表行加删除入口（形式按现有行结构能力定：行尾按钮或长按菜单）→ 强确认 → `deleteArchive` → `ref.invalidate(chatArchivesProvider)` 刷新；② 顶部在归档数 > 50 时加提示行（拍板项 E 文案）；`formatArchiveTime`（:24）不动 |
| `cc_helper_app/test/chat/chat_multi_session_test.dart` | 既有 12 组（U1–U10 / W1–W7） | 新增组：档位解析与生效、删除归档、超 50 提示；W1 组四行断言更新为五行 |
| `cc_helper_app/test/settings/settings_widget_gallery_entry_test.dart` | `hasLength`（HEAD :81）/ 组清单 / `entryRow = groups[6]`（HEAD :97） | 对话组**加行不加组**：组数仍 12、清单不变、`groups[6]` 不受影响——仅在断言受影响时按实际修正，预期零改动 |
| `docs/android/requirements/personal-agent-2026-12-10.md` | Q1 拍板行（1495 行）、4.2 目标 2、4.3.4 / 4.3.5 | Q1 括号「改上限只改 `kContextWindowMaxEntries` 一处」按三档实现口径改写（contradiction-2 落地收口）；4.3.4 / 4.3.5 补档位实现记录；Q2 / Q3 拍板行补「已实现（PA-0C-gap）」 |

**复用不改（明确列出不动的落点）：**

- `cc_helper_app/lib/chat/clear_chat_history.dart`：`kClearChatScopeLines` 四行（分支 :30–37，含「不会被清掉：已归档的话题…」）与 `resetChatStreamAfterHistoryChange`（分支 :129）一字不改——Q3 纪律「清空对话历史仍不碰归档键」由既有代码保证，本工单不碰它。
- `cc_helper_app/lib/storage/envelope.dart`：`chatArchiveIndex` / `chatArchiveKey(id)` 键名不改；删除动作直接用这两个既有键。
- `cc_helper_app/lib/chat/chat_archive_view_page.dart`：不改（拍板项 D）。
- `cc_helper_app/lib/storage/chat_backup.dart`：`sanitizeChatBackupEnvelope` 与 500 条 / 512 KiB 上限不动（P0-5 口径）。

## 3. 工单拍板项（文档欠规定处，本工单定死；评审可推翻，推翻须同步改步骤与测试）

- **A. 档位持久化键**：`cc_helper.chat_context_window`（int），落 `settings_store.dart` 既有 SharedPreferences 轻偏好通道——独立键、不进备份信封、不新增清空槽、不进 journal（与自动备份周期 / 份数同模式，PA-3A §6 同口径不计入六项口径表）。缺省与非法值统一回退 12（Q1 默认档）。
- **B. 三档常量与默认的关系**：`kContextWindowMaxEntries = 12` 保留，语义收窄为「默认档」；可选档集合是新常量 `kContextWindowChoices`。Q1 拍板行括号「改上限只改 `kContextWindowMaxEntries` 一处」与「用户可选三档」不能同时成立（核对 contradiction-2、复核成立：`const` 无法运行时改选），本拍板把该括号理解为「改**默认档**只改这一处」，设计文档随步骤 8 同步改写。
- **C. 删除顺序与失败语义**：`deleteArchive` 走既有串行写链（分支 :429 `_writeChain`），顺序固定——① 校验该 id 在索引中有行（无行 → 抛 `ToolReadException`，与 `loadArchive`「归档不存在」同口径）；② 从索引摘行并原子重写索引信封（`_encodeIndex` 同构）；③ 删归档键 `chatArchiveKey(id)`。②成功③失败 → 如实报「已从列表移除，但内容文件删除失败」（残留键不再可见、亦无入口再删——删除入口只在列表页，见拍板项 D；该键不进备份、不进列表、清空不碰它，实际无害，待归档备份接入〔PA-3A 段二〕时统一清理口径；工单评审员 P4：不写「可再次尝试清理」这类不存在的操作路径）；**不许**反过来先删键后摘索引——那会留下「列表可点、内容已失」的悬空入口，违背「读不出如实报」纪律。删除是归档的逆操作，沿用归档侧「宁可重复、不可丢失」（分支 :745–750）的镜像原则：先撤可见性、再删内容。
- **D. 删除入口位置**：只在归档**列表页**（`ChatArchivesPage`）逐项提供；查看页保持纯只读、零动作（文件头 :7–11 的只读定位不改）。一处入口满足 Q3，不两处并存。
- **E. 超 50 提示的位置与文案**：只在归档列表页顶部加一行提示（该页文件头 :9–11 已有顶部如实说明区，结构现成），文案：「已归档 N 个话题（超过 50 个）。归档不设上限，全部只读留存本机；不需要的可逐个删除。」（点出 Q2 的「不设硬上限」与 Q3 的删除出口）；设置页「已归档的话题」行 valueText 仍只显「N 个」不变——提示集中在列表页一处，设置页不加（核对员 workItems 为此 gap 列了 `settings_page.dart`，本拍板收窄范围，理由：提示与删除强相关，放列表页用户正处在可操作位置）。
- **F. 档位切换与旧报告的呈现**：`ChatState.contextReport` 是「最近一次成功组装」的数据（分支 :212–217 字段注释），切换档位**不清空、不改写**旧报告，下次发送成功组装后自然刷新；期间「最近一次发送」行仍如实显示旧报告（旧 limit），档位行单独显示当前档位——两个真相源不互相覆盖，不漂移。

## 4. 分步清单（按依赖排序）

1. **档位常量与解析**：`context_window.dart` 新增 `kContextWindowChoices = [8, 12, 20]` 与 `resolveContextWindowEntries()`（三档原样返回、其余回退 `kContextWindowMaxEntries`），文件头注释按「默认档 + 三档可选」改写（拍板项 B）。
2. **档位持久化**：`settings_store.dart` 经既有 SharedPreferences 通道新增 `cc_helper.chat_context_window`（int，缺省 / 非法回退 12；拍板项 A），补读写封装。
3. **控制器按档位组装**：`chat_controller.dart` `_buildRequest` 的裁剪点与 `contextReport.limit` 改读用户档位（解析走第 1 步函数）；报告记入位置保持在 `OutboundGuard.verify` **之后**不变（只在成功组装记，纪律不动）。
4. **设置页档位行**：`settings_page.dart` `_chatGroup` 新增「上下文窗口」行（三档选择、valueText 显当前档位、description 如实写「只影响每次发送带上几条历史，本地历史始终完整保存」类口径）；「最近一次发送」行未发送态的写死上限改为当前档位（拍板项 F：旧报告不改写）。
5. **删除口（存储层）**：`chat_history.dart` 新增 `ChatHistoryArchiveDeleter` 接口，内存源与持久化源实现 `deleteArchive`——校验索引有行 → 摘行重写索引 → 删归档键，全程走串行写链；不存在如实抛 `ToolReadException`，失败不吞、不假报成功（拍板项 C）。
6. **删除入口（UI）**：`chat_archives_page.dart` 列表行加删除入口 → 复用强确认模式弹确认（强确认文案见 §9 风险 4；拍板项仅 A–F 六项，无 G）→ 确认后调 `deleteArchive` → `invalidate(chatArchivesProvider)` 刷新列表；取消则什么都不做；查看页不加入口（拍板项 D）。
7. **超 50 提示**：`chat_archives_page.dart` 顶部在 `archives.length > 50` 时渲染提示行（拍板项 E 文案）；不设硬上限、不阻断归档，第 51 个照常成功。
8. **文档同步**（`docs/android/requirements/personal-agent-design-2026-12-10.md`；属**随批改的内容性修正**——工单总审 P8 统一口径：实现记录补写、拍板表述随正文对齐随批改；**数字回填与全文口径对齐**含其他章过期数字与附录三，统一归收尾批 PA-4A，README.md:4 设计文档运行期冻结）：Q1 拍板行（1495 行）括号按拍板项 B 改写、4.3.4 / 4.3.5 补档位与提示 / 删除的实现记录、Q2 / Q3 拍板行（1496 / 1497 行）标注已实现（含拍板项 C / D / E 的口径）。
9. **全量验证**：`chat_multi_session_test.dart` 既有 12 组 + 新增组全绿；两个设置测试回归；按 §7 重算六项口径并回填。

## 5. 测试计划

测试文件相对 `cc_helper_app/`；全部落在 `test/chat/chat_multi_session_test.dart`（新增组，编号顺延既有 U / W 序列）与既有设置测试；每组均须有有效断言。

| 步骤 | 测试文件 | 断言要点 |
|---|---|---|
| 1 | `chat_multi_session_test.dart` 新增组（档位解析） | ① `resolveContextWindowEntries` 对 8 / 12 / 20 原样返回；② 非法值（0、15、null、字符串）一律回退 12；③ `kContextWindowChoices` 恰为三档且含默认 12 |
| 2–4 | `chat_multi_session_test.dart` 新增组（档位生效与持久化） | ① 偏好写 8 后 `_buildRequest`：available 12 时只带最近 8 条、`report.limit == 8`、`dropped == 4`、`truncated == true`；② 档位 20、available 12 时全带、`truncated == false`、`limit == 20`；③ 缺省（从未设置）时行为与现状一致（= 12）；④ 偏好经 SharedPreferences 写入后重建容器读回仍生效（重启口径）；⑤ 手写非法值 15 → 组装按 12 执行且 `report.limit == 12`；⑥ 设置页「上下文窗口」行存在、valueText 显当前档位、切换后读回一致；⑦「最近一次发送」行未发送态显当前档位而非写死 12；⑧ 档位切换不改写既有 `contextReport`（拍板项 F：旧报告原样保留到下次组装） |
| 5–6 | `chat_multi_session_test.dart` 新增组（删除归档） | ① 两个归档删其一 → 该归档键消失、索引只剩一行、另一归档键与行原样、当前活动会话不受影响；② 删除后 `listArchives` 不再含该 id、`loadArchive(id)` 如实抛 `ToolReadException`；③ 索引中不存在的 id → 抛 `ToolReadException`、索引与归档键都没动；④ 强确认取消 → 归档键与索引逐字未动；⑤ 注入删键 IO 失败 → 索引已摘行、报错如实（不假报成功）、残留键不在列表可见范围；⑥ 删除后 `ref.invalidate` 生效（列表刷新不含已删项）；⑦ 归档与删除连续发起 → 串行写链保证结果确定（先归档后删除其 id，两操作结果均正确） |
| 6 | `chat_multi_session_test.dart` W1 组更新 + 设置测试回归 | W1 组「对话」组断言从四行更新为五行（新增「上下文窗口」行，其余四行文案逐字不变）；`settings_widget_gallery_entry_test.dart` 预期零改动（加行不加组，`hasLength(12)` / 清单 / `groups[6]` 不受影响），若实测受影响按合并后事实修正期望值并注明原因，不许删断言 |
| 7 | `chat_multi_session_test.dart` 新增组（超 50 提示） | ① 构造 51 个归档 → 列表页顶部提示行出现且文案含「50」与「不设上限」要点；② 恰 50 个 → 无提示行；③ 第 51 个归档仍成功（不设硬上限：归档返回正常、键与索引都落盘）；④ 提示不阻断后续删除操作 |
| 9（回归） | 既有对话 / 存储 / 设置测试 | `chat_multi_session_test.dart` 既有 U1–U10 / W1–W7 全绿（W1 按上行更新后）；清空相关测试证明「清空对话历史」路径仍不碰归档键（Q3 纪律回归）；备份相关测试证明备份键 20、P0-5 的 `chat` 键 500 条 / 512 KiB 口径不变 |
| 8–9（人工） | 设计文档（内容性修正）与提交正文 | 拍板项 A–F 逐项写进文档与提交正文（README §6.2 提交 `[PA-0C-gap] …`）；六项口径重算表（census 六键）回填 |

## 6. 行为与边界纪律对照清单（设计 4.4 逐条 + 本工单新增三条，供评审员逐条核对）

| # | 纪律（设计 4.4 原文要点 / 本工单新增） | 工单落实处 | 核对方式 |
|---|---|---|---|
| 1 | 归档 ≠ 删除：归档是「换话题」不是删除；「清空对话历史」不碰归档键 | 本工单不碰 `clear_chat_history.dart`（§2 复用不改）；删除入口是**归档的删除**（Q3 新能力），与清空路径完全分离 | 删除 / 清空两组测试互不串扰：删除组断言清空路径未动；既有「清空不碰归档键」测试（U4-U7 组）继续全绿 |
| 2 | 超限不静默截断：上限具名化、组装后产出报告、读不出如实写「读不出来」 | 步骤 3（档位化后报告仍只在成功组装记、`limit` 记实际生效档位）；「读不出来」呈现逻辑一行不动 | 档位生效测试组 ①②⑤ 断言报告字段；既有「读不出来」断言回归全绿 |
| 3 | token 数仅展示用：不作计费 / 服务端用量依据，文案 token 前带「约」 | 本工单不改 `estimateTokens` 与 token 文案；新增「上下文窗口」行 description 不含 token 数字 | 既有 U1 组全绿；新增行文案人工核对无 token 承诺 |
| 4 | 只动对话：新开话题只动对话键；业务数据与密钥不受影响；删除归档同理**只动归档键 + 索引键** | 步骤 5（`deleteArchive` 只触碰 `chatArchiveKey(id)` 与索引，拍板项 C 顺序口径） | 删除测试组 ①③：删一个归档断言其余归档、活动会话、业务键全部原样 |
| 5 | 在途轮次先挡下；在途语音先失效再归档 | 本工单不动 `start_new_topic.dart` 与 `hasInFlightChatTurn`；删除归档**不做在途拦截**（归档内容只读、无在途轮次写向它——删除在途轮次会写活动键，互不相干） | 既有 W7 组全绿；删除测试组断言删除不触碰活动会话 |
| 6 | 归档话题不进备份：P0-5 只读 `[chat]` 一键，设置页文案如实 | 本工单不改备份链与「暂不包含在备份中」文案（归 PA-3A 段二） | 备份回归测试：备份键 20、`chat` 键上限口径不变；文案断言回归全绿 |
| 7 | （新增）删除是不可逆操作 → 强确认（OV-6 / AD-007）：文案必须写明对象与后果 | 步骤 6（强确认后才调 `deleteArchive`；取消零写入） | 删除测试组 ③④：取消逐字未动、确认才删 |
| 8 | （新增）归档不设硬上限：超 50 只提示、不阻断、不自动删 | 步骤 7（仅顶部提示行；第 51 个照常成功） | 超 50 测试组 ③：第 51 个归档成功且键与索引落盘 |
| 9 | （新增）档位只影响出网组装：本地历史始终完整保存，改档不改任何已存数据 | 步骤 3–4（裁剪点在 `_buildRequest`；描述文案如实）；拍板项 F（旧报告不改写） | 档位测试组 ①②⑧：改档前后盘上历史条数不变、旧报告原样 |

## 7. 口径变化（计算过程与前后数字）

**六项口径全部不变**（本工单不新增 Agent 工具 / 备份键 / 清空槽，不动 journal 与 `ModuleKey`；六项对应 `census.mjs` 输出六键，本次运行 `node tools/census.mjs` 实测输出 `{"tools":63,"backupKeys":20,"clearSlots":12,"journalVersion":6,"moduleKeys":8,"dataCenterModules":8}`，本批施工时点 `tools` 按批次表应为 64）：

| 口径 | 前 | 后 | 计算过程 |
|---|---|---|---|
| Agent 工具 | 64（PA-0B 已合入 `p1-6-notes-search`，README §4 批次表 `README.md:89`；本批预期 `tools: 64`） | 64，本批不变 | `deleteArchive` 是 `chat_history.dart` 内的存储口方法，不是 `specs()` 注册的 Agent 工具；三个功能均为本地 UI / 控制器 / 存储逻辑 |
| 备份键 | 20 | 20 | `coreExportPayload()` 11 键（`core.dart:1264`）+ `exportBackup()`（定义 `storage_service.dart:2911`）追加 9 键（追加区 :3045 起）逐键点数不变；档位偏好走 SharedPreferences，不进备份信封；`chat.archives` 归 PA-3A 段二 |
| 清空槽 | 12 | 12 | `clearSlots`（`storage_service.dart:154–166`）逐个点数不变；删除归档是独立动作不走清空链；档位偏好不新增槽 |
| journal | v6 | v6 | `kClearJournalVersion`（`storage_service.dart:174`）不动 |
| `ModuleKey`（census `moduleKeys`） | 8 | 8 | `backup.dart:55` 枚举值逐个点数不变 |
| `DataCenterModule`（census `dataCenterModules`） | 8 | 8 | 基线口径表 :62「数据中心 `DataCenterModule` 与清空口径 `ModuleKey` 均为 8 值」；本工单不动 `data_center_models.dart`（工单评审员 P2：census 输出六键，`--expect` 须含 `dataCenterModules: 8`，漏传则不进比对） |
| SharedPreferences | — | +1 键 | `cc_helper.chat_context_window`（拍板项 A）：轻偏好独立键，不计入上表六项口径（与基线口径表口径定义一致） |

合入本工单后立即按总则重算一遍（命令同 PA-0C §7），结果记进提交正文与总账；设计文档只做本批的内容性修正（步骤 8），数字回填与全文口径对齐统一归收尾批 PA-4A（README.md:4 设计文档运行期冻结；工单总审 P8 统一口径）。

## 8. 验收对照（第九章无独立「验收标准」小节，以 Q1 / Q2 / Q3 拍板 + 4.2 目标充当验收项）

| # | 验收来源（设计 / 拍板原文要点） | 映射 |
|---|---|---|
| 1 | Q1：设开关，8 / 12 / 20 三档，默认 12；`_buildRequest` 按用户档位组装并随 `report.limit` 呈现（4.2 目标 2 补齐） | 测试计划步骤 2–4 全部八条断言；人工核对设置页三档行与「最近一次发送」行 |
| 2 | Q2：不设硬上限，超过 50 个时提示用户 | 测试计划步骤 7 四条断言；人工核对列表页顶部提示文案（拍板项 E） |
| 3 | Q3：提供删除入口，走强确认，删归档键 + 索引行；清空对话历史仍不碰归档键 | 测试计划步骤 5–6 七条断言 + 清空回归；人工核对列表页入口与强确认文案 |
| 4 | 4.2 目标 2（可见裁剪）在三档下均成立：带 / 掉 / token 如实、超限不静默 | 档位测试组 ①②⑤（`dropped` / `truncated` / `limit` 随档位正确）+ 既有 U10 / W6 回归 |
| 5 | 4.4 纪律六条 + 新增三条不回退 | §6 对照清单逐条，映射测试与人工核对 |
| 6 | 口径六项不变（census 六键：tools / backupKeys / clearSlots / journalVersion / moduleKeys / dataCenterModules） | §7 重算表实测回填 |

## 9. 风险与待定项

1. **PA-0C 合入后行号漂移**：本工单引用的全部「分支 :N」行号在合入后失效（`chat_history.dart` 重写区尤甚）；开工第一步先按符号 `grep` 重新定位并记录新行号，再动代码。
2. **删除口接口形态**（拍板项 C 前置）：定为独立接口 `ChatHistoryArchiveDeleter`，与 P1-8 既有「口分离」模式（`ChatHistorySource` / `Writer` / `Updater` / `Clearer` / `Archiver` / `StatsSource`）一致；若评审倾向并入 `ChatHistoryArchiver`，同步改步骤 5 / 6 与删除测试组的接口引用。
3. **删除的 IO 失败注入面**：持久化源删键失败测试需要可注入的故障点（既有 U9 组对活动档 / 索引损坏用了构造坏数据的做法）；若 `RawStore` 侧无现成故障注入口，按既有测试模式在测试内构造（mock `RawStore` 抛错），不为测试改生产代码签名。
4. **删除强确认文案（文档未定，随拍板项 D / C 一并定）**：标题「要删除这个已归档的话题吗？」；范围说明两行：「会被删除：这个话题的全部归档消息记录。删除后不可恢复。」「不会被删掉：当前对话、其他已归档的话题与业务数据。」；按钮「删除归档话题」（写明对象）。评审可改文案，改文案须同步改 W 组测试断言。
5. **51 个归档的测试开销**：删除 / 提示测试需构造 50+ 归档；内存源直接循环即可，持久化源建议循环写索引 + 少量归档键（提示判断只依赖索引行数），避免 51 个全量落盘拖慢测试——实现时按 `listArchives` 的实际数据来源选择最小构造方式。
6. **与 PA-3A 段二的先后**：PA-3A 段二只依赖 PA-0C（`chat.archives` 键），不依赖本 gap；但两批都动归档域，**同窗口内串行施工**（工作分支上先后提交，不并行）；后开工的一批先按符号复核先批改过的 `chat_history.dart` / `chat_archives_page.dart` 区域，逐处衔接，不靠行号。
7. **「对话」组行数断言的连带更新（工单总审 P7 波及）**：本工单把 W1 组「对话」组断言从四行更新为五行（步骤 4 加「上下文窗口」行），这是**本批施工时点**的期望值，不是永久钉子；后续批次按设计往「对话」组加行（如 PA-1B 按设计 1.3.5 落不记模式说明等行）时，W1 行数断言由**该批**连带更新期望值并注明原因，不允许为凑行数删断言（与 README §7.2「不为对上数字改钉子」同纪律）。PA-1B 工单须认领这一连带责任（工单总审 P7 建议已指出）。
8. **设置页交互形式未定**：「上下文窗口」行的选择交互（弹层单选 / 点击循环切换）文档未定，按设置页既有选项行模式实现（拍板项见步骤 4）；验收看行为（三档可选、持久化、读回），不看交互形式。
