# 阶段 4 技术任务分解：Flutter 客户端开发计划（AD-013 落地）

| 项目 | 内容 |
| --- | --- |
| 文档 | docs/android/architecture/development-plan.md |
| 版本 | **2026-11-25-1**（C-3 流事件扩展 D-B8-01 + 清空偏好影子重写 D-B8-02；见 §5 变更记录） |
| 任务 | 分解-Flutter开发计划-2026-11-22（fused-android-architect · 立得稳） |
| 性质 | 架构师技术分解文档。用户已确认范围仅 AD-001~AD-013（客户端=Flutter、ASR=云端 MiniMax `asr-1.0`、minSdk 26/targetSdk 36、AF-9 实现规范、无自有后端）；本文其余决定（状态管理、L1 资产处置、依赖清单、批次划分）为**架构师按 AD-013 授权定夺**，非用户逐项确认，标注「定夺」字样 |
| 输入基线 | 需求稿 2026-11-22-2（AC 92：CHAT 34 / TOOL 25 / PRO 15 / AUX 18）；design-spec 2026-11-22-1 + design-tokens（§2.1 浅色 71 令牌、附录 B 暗色 71 令牌）；原型 2026-11-22-2；[tech-stack-comparison.md](../research/tech-stack-comparison.md) 2026-11-22-1（已核插件事实与 7 条未核项）；[platform-feasibility.md](../research/platform-feasibility.md)（AF-1~9）；[2026-11-21-deferred-plan-archive.md](../history/2026-11-21-deferred-plan-archive.md) 摸底事实；2026-11-22 曾核查本仓小程序源码（L1 五件套 7416 行/355 导出零宿主依赖、storage-runtime 4 raw IO、ai.js ASR 实测口径、exportBackup 12 键、58 测试文件依赖图谱）；其中 Android 金样本所需纯逻辑快照现存于 `cc_helper_app/tool/l1_golden/source/`，小程序工程已于 2026-11-30 清理 |
| 阶段边界 | **本文只出计划，不写代码、不装 SDK、不起环境**。批 0 起的开发任务由主理人按 §4 派发 |
| 恢复入口 | [../WORKING-CONTEXT.md](../WORKING-CONTEXT.md)（A-C01 阶段 4） |

---

**2026-12-05 本轮有限验证**：聊天输入 19 项独立截图裁决为 **15 pass / 4 blocked / 0 fail**（通过项为 2–16）；长 PDF 发送前截页披露缺陷已修复并在新包复验。四项 blocked 为第 1 项顶部旧入口移除缺少图证、第 17 项「打开设置」、第 18 项「打开数据中心」、第 19 项设置页「清空对话历史」入口；后三项因未见「未配置密钥」前置提示而未执行。原生选文件、解析、替换、错误与超时路径及相机调起/取消已有本轮证据；实际按快门拍照、录音/ASR、真实模型整理与附件发送、设置清空动作未覆盖，不构成整个 Android 产品验收通过。详见[本轮收口报告](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/reports/2026-12-05-chat-input-closeout.md)。

## 0. 结论速览

> **工程现状更新（2026-11-30）**：本文下方目录树、Node 58 项套件与批次说明记录的是迁移计划历史。当前仓库仅交付 Android 工程；兼容性金样本快照、生成器和 fixtures 位于 `cc_helper_app/tool/l1_golden/`，旧小程序 UI、IDE 工程与页面测试工具已移除。

| 决策点 | 结论 | 定夺依据 |
| --- | --- | --- |
| 客户端栈 | Flutter（用户拍板 AD-013） | 工具链追新代价已接受：compileSdk ≥37、Flutter ≥3.44、AGP 9.1.1+、core library desugaring（flutter_local_notifications v23 前提，选型报告 §3.2 已核） |
| 状态管理 | **Riverpod（flutter_riverpod）**——定夺见 §1.5 | 对话域=异步流+状态机密集；容器级 override 使状态机可纯 Dart 单测 |
| L1 JS 资产 | **移植 Dart，不嵌 QuickJS**——定夺见 §2.1 | L1 零宿主依赖、规模有界（7416 行/355 导出）；嵌入路线测试链断裂、运行时风险长期化 |
| 存储 | 不引入 ORM；双轨=业务信封 JSON 文件（原子写）+ 轻偏好 KV（密钥单独文件并排除系统备份） | 信封模型沿用（§3 C-1），排除项按 AF-3 |
| 批次 | 批0 环境预检 → 批1 对话骨架+LLM 联调 → 批2 L1+工具层 → 批3 设置/数据中心 → 批4 深色三档 → 批5 语音 → 批6 通知/简报 → 批7 备份/清空 → 批8 回归收尾（§4） | 每批可验收、关联 AC、依赖显式 |
| 契约冻结 | 首批开发前冻结 8 组契约（C-1~C-8，§3） | engineering.md「契约先行」；变更须版本化并通知消费者 |

---

## 1. Flutter 工程结构

### 1.1 项目骨架（目录分层）

Flutter 工程落仓库新目录 `cc_helper_app/`。当时它与 `miniprogram/` 平级，后者曾保留为业务规则权威与金样本源；小程序工程已于 2026-11-30 清理，Android 兼容测试所需的纯逻辑快照现存于 `cc_helper_app/tool/l1_golden/source/`：

```
cc_helper_app/
├── pubspec.yaml / pubspec.lock        # 依赖唯一写入者=整合实例（§4 末共享文件表）
├── lib/
│   ├── main.dart                      # 入口：偏好加载 → runApp
│   ├── app.dart                       # MaterialApp：theme/darkTheme/themeMode 三档接线、导航
│   ├── tokens/                        # app_tokens.dart：71 令牌 × light/dark 两套值（§3 C-4）
│   ├── theme/                         # ThemeData 构建（light/dark）、三档状态机（§3 C-4）
│   ├── core_logic/                    # L1 移植层（§2.2 映射表；零 Flutter 依赖、纯 Dart）
│   │   ├── core/    ledger/    todo/    weight/
│   │   ├── kit/     (含 lunar 数据)     # 首期仅纯计算八族子集（§2.2）
│   │   ├── rule/                      # ledger-ai/todo-ai/weight-ai 的规则兜底与提示词常量
│   │   └── alerts/                    # 提醒扫描（判定复用 core，置位+落盘经 storage）
│   ├── storage/                       # 信封存储层：raw_store.dart（4 IO）、envelope.dart、
│   │   │                              # queue.dart（写队列/回滚/journal）、migrate.dart、backup.dart
│   ├── ai/                            # llm_client.dart（SSE+tool_calls）、asr_client.dart、
│   │                                  # prompts.dart（persona/工具提示词）、connectivity.dart（降级状态机）
│   ├── agent/                         # agent loop、tool_registry.dart（§4.6 C-6）、
│   │                                  # send_queue.dart（排队）、briefing.dart（今日简报本地聚合）、
│   │                                  # cards.dart（结果卡片 payload 模型）
│   ├── chat/                          # 对话页：消息流、胶囊输入区（含语音长按/互斥态）、卡片组件、对话命令跳转（AD-044，无顶栏）、
│   │                                  # 拍照与单文件附件（attachment*.dart：通道封装 / 复核限幅 / 载荷，AD-044）
│   ├── settings/                      # 设置页九分组（含显示、数据、桌面小组件组）
│   ├── data_center/                   # 只读数据中心（首页四入口/列表/详情）
│   ├── notify/                        # 通知排程、boot 重注册、免打扰、点击落点路由
│   └── i18n/                          # 界面文案资源（语言跟随，OQ-05）
├── test/                              # Dart 单测（含 l1_golden/ 金样本消费）
├── integration_test/                  # 集成测试（mock LLM/ASR/存储）
└── android/                           # compileSdk 37 / targetSdk 36 / minSdk 26、竖屏锁定、
                                       # 权限声明、boot receiver、dataExtractionRules（排除密钥）、附件原生通道（AD-044）
tools/
└── node_golden/                       # Node 侧金样本导出脚本（跑原 L1 生成 fixture JSON；repo 根）
```

分层纪律：`core_logic/` 纯 Dart（可被 Flutter test 与纯 Dart test 双跑，镜像 node:test 形态）；`storage/` 只经 `RawStore` 抽象碰文件 IO；`ai/`、`agent/` 依赖注入（接口在 前、实现在后）；UI 三包（chat/settings/data_center）只消费 `agent/cards.dart` 与 `tokens/`，不直接碰存储与网络。

### 1.2 Android 工程配置基线（批 0 落定）

| 项 | 值 | 依据 |
| --- | --- | --- |
| compileSdk / targetSdk / minSdk | **37 / 36 / 26** | AD-013；compileSdk 37=flutter_local_notifications v23 前提（选型报告 §7 已核） |
| 屏幕方向 | portrait 锁定 | AD-012 ⑦（横屏首期不支持） |
| 权限声明 | `RECORD_AUDIO`、`POST_NOTIFICATIONS`、`SCHEDULE_EXACT_ALARM`（+`RECEIVE_BOOT_COMPLETED`、`VIBRATE`）；**2026-12-04（AD-044）：拍照与单文件附件仍不新增权限**——拍照走系统 `ACTION_IMAGE_CAPTURE`（不声明 `CAMERA`），选文件走 `ACTION_OPEN_DOCUMENT` 系统选择器（不申请存储权限），`AndroidManifest.xml` 只新增一处 `FileProvider` 声明（authority `com.cchelper.app.fileprovider`，只暴露 `cacheDir/attachments/`）；方案 A 由用户授权为该用途解冻 `MainActivity.kt`（只加两行：注册通道、转发 onActivityResult）与 `AndroidManifest.xml`，AD-042 ⑧ 其余冻结件不动 | AF-4、AF-1、proactive §1.2；AD-044 |
| 备份规则 | allowBackup 保留，`dataExtractionRules`/`fullBackupContent` **排除密钥文件** | AF-3 已核口径（恢复后密钥不在，界面说明已入需求） |
| Force Dark | `android:forceDarkAllowed="false"` | AF-9 核验结论：应用自备暗色令牌，防系统叠色 |
| target 35+ edge-to-edge | Flutter 引擎官方承接（target 35 无退出路径），消费 `MediaQuery.padding/viewInsets`+`SafeArea` | 选型报告 §3.2 已核；CHAT-AC-21 必做 |

### 1.3 核心依赖清单草案

版本依据分两档：**已核**=选型报告 §11.1 于 2026-11-22 经 pub.dev 官方页核证；**✎批0 锁**=用途已定、具体版本未核，批 0 环境预检时锁定并冒烟（不冒称已核）。

| 包 | 版本 | 用途 | 依据 |
| --- | --- | --- | --- |
| flutter_riverpod | ✎批0 锁 | 状态管理（§1.5 定夺） | 本文档 §1.5 |
| dio | ✎批0 锁 | LLM SSE 流式自解 + ASR multipart 上传（单网络库双用途，拦截器/超时/取消集中） | 选型报告 §3.2「dio/http StreamedResponse 自解 SSE」已核路径；multipart 内建 |
| record | **7.2.0** | 按住录音（Android aac、流式、权限助手） | 选型报告 §3.2/§5.4 已核（10 天前发版、活跃） |
| flutter_local_notifications | **23.0.3** | 本地通知渠道/exact alarm/动作按钮/boot receiver | 选型报告 §3.2 已核（3 天前发版）；前提=compileSdk≥37/Flutter≥3.44/AGP 9.1.1+/desugaring |
| workmanager | **0.10.10** | 周期性兜底扫描（proactive §1.2 触发源③） | 选型报告 §3.2 已核 |
| path_provider | ✎批0 锁 | 应用文档目录（信封文件、密钥文件、导出临时文件） | 选型报告 §3.2 提及（SAF 文件通道配套） |
| share_plus | ✎批0 锁 | 备份导出系统分享通道（AF-5 三通道之一） | 选型报告 §3.2 提及 |
| shared_preferences | ✎批0 锁 | 轻偏好 KV（主题档、语言、简报频控日）；**密钥不入此库** | 选型报告 §3.2 提及 |
| flutter_localizations + intl | ✎批0 锁 | 界面 i18n（语言跟随界面语言，OQ-05） | Flutter 标准路径 |
| flutter_lints | ✎批0 锁 | lint 基线 + 追加规则（§1.4） | Flutter 官方基线 |

**明确不引入**：`speech_to_text`（ASR 已定云端 MiniMax，系统引擎不启用——AD-013）；`flutter_js`（§2.1 定夺排除 QuickJS 路线）；`drift`/`sqflite` 等 ORM（存储=信封 JSON 模型，不建 SQL 层）；`flutter_secure_storage`（密钥=应用文档目录单独文件+备份排除为底线，Android Keystore at-rest 加密留实现层可选增强，AF-3 口径「更高要求留开发」）；拍照 / 选文件不引入 `image_picker`、`file_picker` 类插件（AD-044 方案 A：自研 `MethodChannel` 通道 + 系统相机 / 系统文件选择器，pubspec 未改）。

### 1.4 lint 与测试基建

- **lint**：`analysis_options.yaml` = flutter_lints + 项目附加规则。关键守卫：**裸色值扫描脚本** `tool/scan_bare_colors.dart`（批 0 建）——扫描 `lib/` 内十六进制色值字面量（`#RRGGBB` / `#AARRGGBB` 字面量与 `Color(0xAARRGGBB)` 构造两种形态），白名单仅 `tokens/app_tokens.dart`（生成产物）与深底纯白字（`#FFFFFF` / `Color(0xFFFFFFFF)`）豁免（design-spec §1.1/J 纪律）。这是小程序「两端逐名逐值对账」闸门在 Android 的等价守卫（design-spec §1.2 建议）。
- **令牌单源纪律**（2026-12-06 当前为 AD-046/047 方向 C）：Android 唯一设计真源是 [`docs/android/design/android-design-tokens.md`](../design/android-design-tokens.md)（37 个颜色令牌 = 25 基础色 + 12 身份色，加 14 个非颜色令牌，共 51 项）。工程内 `app_tokens.dart` 是必然的实现载体；规范 / 原型内不得抄第二份，工程侧以**守卫脚本对真源核对**保证一致，每次令牌变更时依次跑：`tool/check_tokens.dart`（51 项逐名逐值，缺名 / 多名 / 值不符非零退出）→ `tool/check_contrast.dart`（只从真源读值做对比度与色差判定；未裁决且不达标的 PENDING 单列但阻断，退出码 1）→ `tool/scan_bare_colors.dart`；另有 `tool/check_android_design_spec.mjs`（node）证明 `docs/design/design-spec.md` 正文对令牌只有引用。原型侧 `docs/requirements/project/prototypes/design-tokens.md` 自此对 Android 只是历史 / 通用来源。
- **测试三层**：①`flutter_test` 纯 Dart 单测（L1 移植镜像+金样本、状态机、契约解析）；②`integration_test`（mock LlmClient/AsrClient/RawStore 的端到端）；③模拟器 UI 走查=Android MCP（quality.md「GUI 走真实 MCP」；单 AVD 单操作者，parallel.md）。Node 侧原 58 个 node:test 保留可跑（迁移期权威+金样本源，`tools/node_golden/` 导出 fixture）。
- **CI**：不建（单机开发环境）；重型任务（构建/测试/AVD）串行，遵守全局 AGENTS.md 单栈与重型串行约束。

### 1.5 状态管理定夺（§0 表展开）

**定夺：Riverpod（flutter_riverpod）。**

理由（一句话+展开）：对话域的本质是**异步流+状态机密集**——SSE 增量流、发送排队（AD-012 ②）、无 key/断网/规则模式降级状态机（CHAT-F05）、语音互斥的输入框运行时状态（AD-012 ⑬）、主题三档与简报频控；Riverpod 的 Notifier/AsyncNotifier/StreamProvider 原生覆盖这些形态，且 `ProviderContainer` 支持在纯 Dart 单测中 override `LlmClient`/`AsrClient`/`RawStore`——状态机测试不依赖 widget 与模拟器，契合「先低成本检查」的工程纪律。不选 Bloc（样板成本高，状态机转移表不因事件样板而更清晰）、不选裸 setState（对话/设置/数据中心三页共享 key 状态、主题、频控，无跨页承载）。版本未核，批 0 锁定并冒烟（定夺的是机制选型，非版本绑定）。

---

## 2. L1 资产移植策略（定夺）

### 2.1 结论与依据

**定夺：移植 Dart。不嵌 QuickJS。**

| # | 依据 | 证据级 |
| --- | --- | --- |
| 1 | L1 五件套**零宿主依赖**（2026-11-22 本席 `require()` 实点复核：core/kit/ledger/todo/weight 计 7416 行、355 导出，文件内 `wx.` 全为注释）——移植对象是纯函数，无运行时绑定 | 〔本仓〕 |
| 2 | flutter_js 0.8.7 查证现状：FFI 同步调用、无 ESM/Node 兼容表述、上传者未验证；L1 需打包单文件注入、4 IO 经 Dart 桥注入、**node:test 测试链断裂**（58 文件无法跑） | 〔核〕选型报告 §8 |
| 3 | 测试链断裂=「业务规则机器可读副本」价值丧失：小程序 F-AC 是业务权威，L1 测试是其可执行化身；嵌入路线后规则运行在 JS 岛上、护栏留在 Node，版本演进必然漂移 | 架构判断 |
| 4 | 移植是一次性有界成本（7416 行纯函数，规模固定），换来同语言类型检查、单测同层、工具层直调（无 FFI/序列化边界）；嵌入则每次发版承担 QuickJS 运行时风险（内存、异常穿透、iOS/Android 双端差异） | 架构判断 |
| 5 | 工具链追新（compileSdk≥37）为 Flutter 路线既有代价，嵌入并不减轻；反之后续若授权 iOS，Dart 移植层天然共享，QuickJS 只共享双层栈 | AD-013 代价知悉项 |
| 6 | 护栏不降级：Node 原测试继续跑（权威），加金样本对照（§2.3）——「移植」不等于「凭注释重写」 | §2.3 机制 |

### 2.2 模块映射表（L1 纯函数族 → Dart 文件组）

| L1 源（行数/导出数） | → Dart 文件组 | 首期范围 | 备注 |
| --- | --- | --- | --- |
| `core.js`（1145/60） | `core_logic/core/` | **全量** | 日期引擎、档位（reachedBuckets/alertBucket/hasBit/addBit）、状态判定（statusOf/decorate）、抽取归一（normalizeExtracted/mergeExtracted）、exportPayload、parseVoiceText |
| `ledger.js`（786/42） | `core_logic/ledger/` | **全量** | 含 LEDGER_SOURCE_MANUAL/**VOICE**/IMAGE 三枚举与 16 类常量（枚举照搬，写入侧首期仅 manual/voice，§4.1） |
| `todo.js`（831/41） | `core_logic/todo/` | **全量** | 含 TODO_SOURCE_MANUAL/VOICE/REPEAT、spawnRepeatTask、exportTasksPayload |
| `weight.js`（1073/61） | `core_logic/weight/` | **全量** | 含单位换算/克存储/voiceGrams/settleWeightVoice（语音语义口径） |
| `kit.js`（3581/151） | `core_logic/kit/` | **子集**：纯计算八族（convert/datediff/bmi/random_pick/finance/kinship/lunar/text）所需函数+常量；**图像族（压缩/拼图/证件照/拼豆/二维码）不迁** | AD-009/agent-tools §7；图像族留后续批次 B2 |
| `lunar.js` + `i18n/lunar-data.js`、`kinship-data.js` 等 | `core_logic/kit/`（数据文件随迁） | kit.lunar/kit.kinship 依赖的查表数据 | 纯数据，照搬 |
| `ledger-ai.js`（743/10）、`todo-ai.js`（646/11）、`weight-ai.js`（66/2） | `core_logic/rule/` | **全量** | 提示词常量、parseExtract、ruleFallback（降级规则模式引擎） |
| `alerts.js`（156/3） | `core_logic/alerts/` | **全量** | scanAlerts/scanFinals/scanAll（判定复用 core；落盘改经 storage 层接口注入） |
| `storage.js`（926）+ `storage-runtime.js`（100） | `storage/` | **语义对照重写**（非逐行翻译）：写队列/快照回滚/journal/影子键/migrate（schemaVersion→5）/exportBackup 12 键 | JS Promise 队列语义映射 Dart async；§2.4 |
| `ai.js`（348） | **不移植**；`ai/llm_client.dart`+`ai/asr_client.dart` 重写 | 协议语义对照其 §14.6 实测注释（端点/模型/base_resp 错误通道/超时纪律） | Dart 客户端契约见 §4.2/§4.3 |
| 历史小程序页面层（原 `miniprogram/pages/`，2026-11-30 已清理） | 不迁 | AD-002 对话为主；35 页迁移论据已失效 | UI 全新写 |

### 2.3 测试护栏迁移方案（58 测试文件 / 1051 断言怎么跟）

**第一步（批 2 首日）：依赖图谱盘点定集。** 本席已扫描全部 58 文件的 require 依赖（2026-11-22 实点），按是否依赖页面桩分为两类：

- **A 类=纯 L1/存储层测试（随迁移，约 24 文件）**：不依赖 `_page-helpers.js`/`_wxml-events.js`/`_review-*.cjs` 夹具，直接 require utils 层（Node 内以 `wx` 桩打存储，桩在测试文件内）。含 expiry/ledger/todo/weight/kit/lunar/date-engine/alerts×2/storage×3（storage/storage-queue/schema-v5-migration）/todo-store/export-backup/device-id/clear-results/ai-errors/groups-alerts/export-default-tool/charcount/dedupe/fullwidth/hash/radix/uuid 等。**精确文件清单与断言数批 2 首日盘点登记**（58 文件/1051 断言为存档总口径，A 类精确断言数本席未逐文件计数，不冒称）。
- **B 类=页面级测试（约 34 文件，不迁移）**：依赖页面桩/夹具（cr*/r001/review-*/t-*-pages 等），页面本身不迁；其守护的行为由新 AC 与新测试承接，逐文件登记「去向=新 AC 映射」。

**第二步：双层护栏。**

1. **金样本对照（硬护栏）**：`tools/node_golden/` 在 Node 跑 A 类测试同款输入，导出「输入→输出」fixture JSON（含边界与失败用例）；Dart `test/l1_golden/` 消费同一 fixture 逐值断言。**语义=原 JS 实现是权威，Dart 输出必须逐值一致**；不一致即移植缺陷（不是改 fixture 凑绿，quality 纪律）。
2. **Dart 镜像断言（软护栏）**：A 类测试中有业务语义的断言在 Dart 侧等价重述（不逐行翻译，按用例意图重写），覆盖金样本外的可读性回归。

**第三步（批 2 退出条件）**：A 类全量金样本对照一致；Node 原 58 测试仍全绿（权威不动）。

### 2.4 storage-runtime 4 个 raw IO 适配点处置

`storage-runtime.js` 的 4 个宿主 IO（`readRaw`/`writeRaw`/`removeRaw`/`removeRawState`，2026-11-22 实点确认唯一存储适配点）映射为 Dart 抽象：

```dart
abstract class RawStore {
  Future<RawRead> read(String key);        // RawRead.state ∈ { present(raw), absent, ioError }
  Future<bool> write(String key, Object value);
  Future<bool> remove(String key);         // 成功=确认 absent
  Future<RawReadState> removeState(String key);
}
```

- 三态语义（`PRESENT/ABSENT/IO_ERROR`）与「只有键枚举证明缺席」纪律（IF-project-05）**原样移植**；maintenance gate（`admit/close/setPhase/open`、`ready/recoveryRequired/outcomeUnknown`）语义照搬，文件实现=应用文档目录 JSON 文件（写=temp 文件+rename 原子替换）。
- `sameRaw` 深比较、影子键同步写语义、`_corrupted` 副本机制随 `storage/` 重写保留。
- 测试：Node `wx` 桩模式翻译为 Dart `FakeRawStore`（内存实现），A 类存储测试（storage×3/export-backup/todo-store/device-id/clear-results）在此桩上跑金样本。

---

## 3. 契约冻结（第一批开发前冻结；变更须版本化并通知消费者）

> 冻结基线=本文档 2026-11-22-1。签名级描述，不写实现。共享文件负责人见 §4 末表。

### C-1 六模块存储信封 Dart schema（含 source 枚举与迁移/恢复口径）

沿用小程序信封，不新造第二套字段名（需求 overview §5「wx.setStorage 替换」行明确）。存储键与版本（实点）：

| 键 | 内容 | 版本字段 | 当前值 |
| --- | --- | --- | --- |
| `shelf-life-manager-v1` | 主信封：expiry+ledger+weight 数据与业务偏好 | `schemaVersion` | **5**（迁移链 4→5 已含，`migrate.dart` 照搬触发条件=版本号变化） |
| `shelf-life-manager-v1_todo` | 待办信封 `{version, tasks, updatedAt}` | `version` | **1**（`TODO_SCHEMA_VERSION`） |
| `shelf-life-manager-v1_aikey` | 密钥（**排除系统自动备份**，AF-3；实际文件=`<documents>/<键名>.json` 与信封同目录平铺，批 3 已按真实路径修正 backup/data_extraction 两规则；**2026-11-24 随 D-B7-01 键名归一回写**：与小程序 `ai.KEY_STORAGE` 逐字对齐，旧名 `shelf-life-manager-v1_ai_key` 仅作**升级迁移的旧名**保留 → backup / data_extraction 两规则**三名齐全**排除：当前密钥名 / 旧名残留 / 清空 journal） | — | — |
| `shelf-life-manager-v1_prefs` | 影子偏好键（快速恢复用） | — | — |
| `shelf-life-manager-v1_clear_undo` | 清空 undo journal | — | — |

```dart
class MainEnvelope {          // 12 键备份的 11 键源（core.exportPayload 同构）
  int schemaVersion;          // 5
  String exportedAt;          // 导出时刻 ISO（仅导出副本带）
  int threshold; bool notify; DndWindow dnd; bool analytics;
  List<Category> categories; List<Item> items;     // expiry F-01/F-04 口径
  List<LedgerEntry> ledgerEntries;                 // 金额分存储、date 业务归属
  List<WeightRecord> weights; WeightSettings weightSettings;
}
class TodoEnvelope { int version; List<Task> tasks; int updatedAt; }   // updatedAt=存储原值非导出时刻
enum EntrySource { manual, voice, image }   // 三模块共用枚举名（ledger/todo/weight 各自常量族照搬）
```

- **source 口径**：读侧容忍全枚举（含 `image`，B5.2 既有）；**写侧首期仅产生 `manual`/`voice`**（无图片入口，AD-009），不新增 `chat` 值（agent-tools §8）。语音发起通道判定（整段清空重判/部分编辑不改标/覆盖重录仍 voice）由输入区状态机供给（§3 C-3 附）。
- **迁移/恢复口径**：`schemaVersion` 低于当前→跑迁移链后入库；无法迁移/坏结构→maintenance gate 进 `recoveryRequired`（不伪装空库，AUX-AC-10）；恢复=信封整体替换+影子键重建（沿用既有恢复语义）。
- 备份 JSON=**12 键**（11+`todo`），todo 读取失败则整体导出失败（不得以空数组冒充）；不变量断言进 Dart 测试；写入者归属见 §4 末共享文件表。

### C-2 ASR 客户端接口（云端 MiniMax `asr-1.0`）

```dart
abstract class AsrClient {
  /// 前置：已配 key（未配→抛 NoKey，绝不发请求，DoD 98）
  Future<AsrResult> recognize(AsrRequest req);
}
class AsrRequest { Uint8List audio; String format; }   // aac；采集侧 ≤60s 截断（AD-012⑫），文件 ≤50MB
class AsrResult  { String text; double durationSec; }

sealed class AsrError {          // 需求四分类 + 代码级细分（ai.js 实测通道照搬）
  NoKey; Network; Timeout;       // 「网络」类
  Auth;                          // 「鉴权」类（401/403/上游鉴权码）
  NoValidSpeech;                 // 「无有效语音」类（空文本/静音，CHAT-AC-28）
  TooLong; PayloadTooLarge;      // 「超限」类（>500s 上限/体积超限；客户端 60s 先行截断则不触达）
  HttpOther(int); BadResponse; Unknown;
}
```

- 端点 `POST https://api.minimaxi.com/v1/speech_to_text`（国内域名，本仓 ai.js 已实测）；multipart 字段 `file`，Bearer 用户 key，formData `model=asr-1.0&language=zh&response_format=json`；HTTP 200 下业务错误经 `base_resp.status_code` 表达（照搬）。
- `stream=true` 不用（按住-松手-整段返回模式；AD-044 起返回的识别文本经整理后直接发送）。引擎接口隔离（后备引擎留位不实现，选型报告 §5.3 工程建议）。
- 边界纪律照搬 ai.js：无 key 不发请求；音频不落业务库、不进导出、识别文本只用于**整理后直接发送**（AD-044：先本地清理，再交同一 LLM 服务商 / 同一模型做一次轻量文本整理，不带工具、不触发记录类工具；`voice_input.dart` 先清理识别稿，再用 `validatePolishedText` 的有限词表/结构规则核对数字、否定与动作关系，整理失败或校验不通过均回退本地清理稿；这些保守规则不证明任意改写语义等价，N3/N4 的把字/全部语序、K 类人名跨子句及多个修饰语重排仍可能误拒；动作宾语保留时间/人称文字及本地清理稿中仍在的内部符号/空白，前缀仅有限省略；既有清理已归一化的普通点号等身份无法由校验恢复（见 agent-chat §2.5）；唯一例外是整理稿超过 2000 字时回填输入框，由用户精简后手动发送）。无 key / 断网时长按不启动录音，声学与整理请求都不发。

### C-3 LLM 客户端接口（SSE + tool_calls、排队、断网降级状态机）

```dart
abstract class LlmClient {
  Stream<LlmEvent> chat(LlmRequest req);   // SSE 流；事件=TextDelta | ToolCallStart/ArgsDelta/End | Done | Fail(LlmError)
}
class LlmRequest { String model; List<ChatMessage> messages;
                   List<ToolSchema> tools; bool stream; }   // tools=OpenAI 兼容 function 定义（C-6）

class SendQueue {              // 排队式（AD-012 ②）：处理中允许继续输入，按序处理
  void enqueue(UserMessage m);      // 立即入流+「排队中」胶囊
  Stream<QueueEvent> get events;    // 处理推进/失败/放弃（失败就地标+重试，重试幂等按 TOOL-AC-21）
}

enum AgentAvailability { normal, noKey, offline, llmDegraded }   // 降级状态机（CHAT-F05）
// 转移：noKey --配置key--> normal；normal --网络失败--> offline（规则兜底接管可覆盖指令）--> 恢复--> normal；
//       normal --LLM坏结构/不可达--> llmDegraded（合并规则兜底，主路径优先）；
// noKey/offline 下语音不可用（AD-011③；呈现随 AD-044 由置灰改为长按不启动录音＋原因行）；规则模式=事实本地路径，不设独立开关
```

- MiniMax 国内域名 OpenAI 兼容端点，Bearer 用户 key；SSE+tool_calls 组合行为=**AF-2 保留子项，批 1 首切片联调核验**——通过前流式呈现不作承诺（验收只认「回复完整到达」），通过后流式为可选增强。
- 上下文注入最小化口径（AD-013/OQ-13）：`LlmRequest.messages` 构造器职责=仅拉取与当前问题相关记录；此约束写进接口契约注释。
- **拍照与单文件附件的契约面登记（2026-12-04，AD-044 方案 A；已实现并通过自动化门禁；2026-12-05 真机有限验证为 15 pass / 4 blocked / 0 fail（范围见本轮报告））**：`lib/ai/llm_client.dart` 的 `ChatMessage` 新增可选 `images`（data URL 列表），`lib/ai/dio_llm_client.dart` 只把 `images` 放进最后一条 user 消息（OpenAI 兼容 `image_url`），历史回放不带图片；`lib/agent/chat_history.dart` 的历史记录新增可选 `attachment` 元数据字段（旧版本写回会丢该字段）；原生通道 `MethodChannel('cc_helper/attachment')`（`takePhoto` / `pickFile`，无参数，Dart 侧整体 2 分钟超时）封装在 `lib/chat/attachment_channel.dart`（可注入，测试用假通道），复核与限幅在 `attachment_rules.dart`（纯函数），发给模型的载荷在 `attachment_payload.dart`（不含文件名 header），`ChatController` 把当轮正文置于随机编号的不可信资料块，先中和正文边界词并避开已出现的编号；元数据文件名不自动拼入出网正文，空原话的附件在历史回放时同样改用通用占位，`ChatController.send()` 接受可选附件（带附件不识别对话命令；附件读不出就地标失败、不发请求、不走规则兜底；无 key 的规则模式读不了附件）；未新增依赖与权限。自动化用例以假通道 / 假读取器覆盖 Dart 侧；2026-12-05 已另行验证原生选文件、图片/PDF/TXT/DOCX解析与替换、错误/超时及相机调起/取消路径，实际拍照、录音与真实模型请求未覆盖。完整门禁 gate-05 为 analyze 0、1847 tests 通过，release-04 已构建并同签名保数据更新；19 项独立截图裁决为 15 pass / 4 blocked / 0 fail，范围见上方本轮报告；长 PDF 的总页数与实际限页数由输入区复用附件规则，在发送前于附件条常驻披露，失败保留/替换重算/移除清除；附件内容会随请求发给用户配置的 LLM 服务商；设置页「对话出网口径」已明确披露。缓存生命周期实现：模型成功与无 key 规则回复后清理，模型失败保留供重试、重试成功再清理；一般放弃只撤销登记，不承诺立即删产物，读取在途被放弃则读完后尝试删除；清空对话历史/全部数据均清附件目录并在成功后通知输入区移除待发附件，失败如实报部分完成。

### C-4 主题令牌映射（71 令牌 + 暗色 → Flutter 三档）

- **单源**：`tokens/app_tokens.dart` 双套常量（`AppTokensLight` 对 design-tokens §2.1、`AppTokensDark` 对附录 B.2，同名 71 令牌：53 色+2 遮罩+2 渐变+8 阴影+6 圆角），校验脚本逐名逐值对源核对（§1.4）。间距 `--sp-1..8` 与字阶 `--fs-*` 为常量表（不属 71），同文件组。
- **映射**：颜色→`Color`；渐变→`LinearGradient`；阴影→`List<BoxShadow>`（整串）；圆角→`Radius` 常量；`MaterialApp.theme=buildTheme(light)`、`darkTheme=buildTheme(dark)`、`themeMode ↔ ThemeMode.system/light/dark` **三值一一对应**（产品三档=Flutter 内建，选型报告 §3.2）。
- **三档状态机（AF-9 实现规范落 Dart）**：
```dart
// mode 持久化于轻偏好；effective = (mode==system) ? platformBrightness : mode
// UI 永远按 effective 渲染；跟随档=platformBrightness 实时响应；即时切换=notifier 驱动 MaterialApp 重建；
// 重启保持=偏好持久化；显示层系统变换叠加不对抗；OEM 强制浅色归真机矩阵（AD-013 附带收口）
```
- 角色翻转两处（附录 B.3，最易错）：`--primary` 暗色为中亮紫**实底**（白字 6.25:1）、`--primary-deep` 暗色为亮紫**文字/描边不作实底**；禁用态换色不用 opacity（V10）；深底纯白字字面量 `#FFFFFF` 豁免（V22）。

### C-5 通知/提醒契约（免打扰、点击落点、ack）

```dart
abstract class ReminderScheduler {
  void scheduleScan();                       // 三触发源：进入前台扫描 / 每日定时点（当日送达主路径）/ workmanager 周扫兜底
  Future<NotifyResult> post(AlertPayload p); // 渠道「到期提醒」；两档：当日送达（inexact，承诺档）/
                                             // 准点（exact，需 SCHEDULE_EXACT_ALARM，授权引导+AUX-AC-13）
}
class AlertPayload { String itemId; String dateKey; String title;   // 「{物品名} · 还剩 N 天到期」口径
                     String body; AlertBucket bucket; }             // 档位 T{N}/3/1/0/E
// 点击落点：payload → 打开应用进对话 → 滚动定位该物品结果卡片+短暂高亮（AF-6 已核；不可用降级=定位最新）
// 动作按钮「知道了」→ 写 ackAt，不打开应用（PRO-AC-04；不可用时点击进对话走同语义）
// 免打扰 22:00–08:00（应用内判定，不依赖系统 DND）：时段内静默计数，解除后经下一扫描窗口送达（不承诺解除即达）
// 扫描幂等：item.alerted 去重位置盘、跨档不补发（alerts 纯函数口径，proactive §1.1）
// boot：RECEIVE_BOOT_COMPLETED 重注册排程；强停边界=stopped state 全静默（系统行为，PRO-AC-14）
// 拒权降级：POST_NOTIFICATIONS 拒绝=全渠道静默、alerted 照常置位不补发、一次性再引导（PRO-AC-05）
```

### C-6 工具注册表与结果卡片 payload（agent 工具面单一注册源）

```dart
class ToolSpec {
  String id;                                   // 需求级稳定 ID：expiry.query / ledger.add / kit.convert …（agent-tools §3~§7 全表）
  Map<String, Object> jsonSchema;              // OpenAI function parameters schema
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx);
}
class ToolResult {
  ToolStatus status;                           // ok | failed | cancelled | confirmPending
  CardPayload card;                            // 唯一卡片模型：摘要行/结构化字段列表/状态胶囊/动作集/披露行
  Map<String, Object>? data;                   // 结构化数据（数据中心「查看」深链消费）
}
// 确认流：不可逆工具先回 confirmPending 卡（含范围+不可撤销提示），用户同意才执行（OV-6/CHAT-F06）
// 幂等：同一消息重试不产生第二条记录（TOOL-AC-21）；歧义阶梯（agent-tools §2.1）为 execute 前置公共层
```

### C-7 规则解析兜底接口（本地规则指令模式）

```dart
abstract class RuleFallback {
  RuleParseResult? tryParse(String input, RuleContext ctx);   // null=句式覆盖不到（如实说明，不猜）
}
// 实现=core_logic/rule/（parseVoiceText 家族 + ledger-ai/todo-ai/weight-ai 的 ruleFallback 移植）
// 覆盖范围与小程序同源；无 key/LLM 不可用时接管可覆盖指令；标识「本地规则模式（能力受限）」（CHAT-F05）
```

### C-8 备份导出与清空契约

```dart
abstract class BackupExporter {
  Future<BackupResult> exportJson();    // 12 键信封（C-1）；不含密钥（OV-7）；todo 读失败=整体失败
  Future<ChannelResult> toClipboard(String json);   // 三通道（AF-5）：剪贴板 / share_plus 系统分享 / SAF 文件保存
  Future<ChannelResult> toShare(String json);
  Future<ChannelResult> toFile(String json);
}
abstract class DataClear {
  Future<ClearResult> clearModule(ModuleKey m);   // 四行：账目/已完成待办/物品/体重（各自强确认；物品、体重为 Android 新增能力，AD-012③）
  Future<ClearResult> clearAll();                 // 含密钥与临时态；undo journal 机制照搬
}
// 注：expiry/weight 的「全量清空单模块」在小程序 L1 无对应函数（expiry 仅全量清空、weight 明确不清），
// Android 新增两操作在 storage 层实现、复用清空事务/journal/回滚纪律——登记为 L1 语义的有意扩展（AD-010②）
```

**冻结清单合计 8 组（C-1~C-8）。**

---

## 4. 业务切片批次

> 纪律：每批=可验收业务结果；实现及时交 QA（workflow P2/P3）；重型任务（构建/测试/AVD）串行、单栈，遵守全局 AGENTS.md。批次一览：**批0 → 批1 → 批2 → 批3（可∥批5）→ 批4 → 批6 → 批7 → 批8**；批2 内部可两实例并行。模拟器 UI 走查=Android MCP（单 AVD 单操作者）。

### 批 0 · 环境预检与工程骨架（无业务 AC）

- **目标**：开发前置全绿——Flutter SDK（≥3.44，满足 flutter_local_notifications v23 前提）安装核验、AVD API 36 启动+MCP 连通实操、工程骨架编译装载、契约 stub 与守卫就位。
- **内容**：§1.1 目录骨架；§1.2 Android 配置基线；`app_tokens.dart` 双套+校验脚本（71×2 对源核对）；裸色扫描守卫；`pubspec.yaml` 依赖锁定（✎批0 锁项全部定版）；C-1~C-8 接口文件（签名+文档注释，零实现）；`RawStore`/`FakeRawStore`；Node 侧 58 测试跑通确认（权威基线）。
- **涉及 AC**：无（工程验收）。
- **源码归属建议**：client-infra-b0 单实例（`cc_helper_app/` 全域+`tools/node_golden/`）。
- **测试要求**：flutter doctor/analyze/build 三绿；AVD MCP 实操记录（android-mcp 预检规范）；令牌校验脚本输出 71×2 一致；Node 测试基线全绿记录。
- **退出条件**：骨架 APK 在 AVD 装载运行（空壳对话页）；全部 ✎批0 锁依赖定版入 lock；未核项⑤（API 37 工具链）随 compileSdk 37 实装核销。
- **依赖**：无（首个任务）。

### 批 1 · 对话骨架 + LLM 通道联调（首垂直切片，性能首证）

- **目标**：已配 key 的完整对话闭环（无工具调用），降级链路骨架可用；**AF-2 保留子项（国内域名 SSE+tool_calls）与性能实测（未核项⑦）在本批收口**。
- **内容**：`ai/llm_client.dart`（SSE 自解+tool_calls 协议解析骨架）；对话页 UI（消息流虚拟列表、输入区、edge-to-edge/IME inset、进行中指示/排队胶囊、失败重试/放弃）；无 key 引导+降级横幅+`AgentAvailability` 状态机；persona 系统提示词 v1（暖管家话术样例随原型走查结论细化）；规则模式 stub（覆盖不到=如实说明路径先通）。
- **涉及 AC**：CHAT-AC-01/03/04/05/06/16/17/19/21 完整；CHAT-AC-07 半边（「如实说明+出口」路径；句式覆盖广度批 2 补全后复验）。
- **补核**：AF-2 SSE+tool_calls 组合行为（通过→流式解锁为可选增强；不通过→按「回复完整到达」口径，登记结论）；性能实测（万条级消息+长列表滚动+冷启动，AVD API 36 记录数据；性能阈值与主理人确认后登记）。
- **源码归属建议**：client-chat-b1（`lib/chat/`、`lib/ai/`、`lib/app.dart`）。
- **测试要求**：单测（SSE 解析器、状态机转移表）；集成（mock LlmClient 流式+失败）；MCP UI 走查（键盘 inset CHAT-AC-21、排队、失败重试）；真连联调（AVD 出网到 MiniMax 国内域名）。
- **退出条件**：上列 AC 模拟器实测 PASS；AF-2 结论与性能数据登记。
- **依赖**：批 0。

### 批 2 · L1 移植 + 工具层闭环

- **目标**：五模块+kit 八族数据能力全量进对话（工具注册表、结果卡片、确认流、多候选），规则解析兜底完整。
- **内容**：§2.2 映射表移植（core/ledger/todo/weight/kit 子集/lunar/规则族/alerts）；§2.3 护栏（A 类盘点→金样本→镜像断言）；`storage/` 重写（4 IO/队列/迁移/信封）；`tool_registry.dart`（agent-tools §3~§7 全部工具）+卡片组件+确认卡；A 类测试图谱与 B 类去向登记。
- **涉及 AC**：TOOL-AC-01~25 全部（19/20 随 kit 八族）；CHAT-AC-07 完整、10/11/12/13/14/18/20；CHAT-AC-06 规则兜底接管补全。
- **源码归属建议**：client-l1-b2（`lib/core_logic/`+`lib/storage/`+`tools/node_golden/`）∥ client-tools-b2（`lib/agent/`、`lib/chat/` 卡片组件）两实例并行（文件范围不相交；`pubspec`/共享模型走整合实例）。
- **测试要求**：金样本对照 100% 一致（批 2 退出硬条件）；Dart 单测镜像；集成（mock tool_calls 端到端）；MCP 走查（「记一笔午餐 35」全链路=CHAT-AC-20 同源复验）。
- **退出条件**：A 类金样本全一致+Node 58 测试仍全绿；TOOL-AC 全 PASS（模拟器）。
- **依赖**：批 1（卡片挂对话流；`agent/` 消费 `ai/`）。

### 批 3 · 设置页 + 只读数据中心

- **目标**：两页族上线（设置八分组结构、四模块列表/详情只读）。
- **内容**：设置页（AI 能力/通知/瘦了么/保质期/显示组容器/语言/数据组容器/隐私与关于；密钥行含备份排除说明）；数据中心（首页四入口、四模块列表筛选分页、只读详情+「到对话中修改这条」引导）；空/载/败三态。
- **涉及 AC**：AUX-AC-01/02/04/08/09/10/11/12；AUX-AC-03/13 的行 UI（行为验收归批 6）。
- **源码归属建议**：client-aux-b3（`lib/settings/`、`lib/data_center/`）。
- **测试要求**：单测（设置读写与信封联动、单位切换显示不重算）；MCP 走查（200+ 条账目分页 AUX-AC-08、只读纪律 AUX-AC-09、损坏态 AUX-AC-10）。
- **退出条件**：上列 AC PASS；设置页结构与 design-spec §3 一致（截图对照）。
- **依赖**：批 2（读侧 L1/信封）。**可与批 5 并行**（文件不相交）。

### 批 4 · 深色三档 + 主题全量

- **目标**：三档状态机完整落地，双主题全界面走查。
- **内容**：三档状态机（§3 C-4：mode 持久化/effective 计算/platformBrightness 实时/即时切换）；设置页「显示」组「主题」行接入；forceDarkAllowed 关闭核验；design-spec §7.3.3 组件暗色要点逐项走查（横幅/确认卡/chips/胶囊/禁用态/角标/Toast/深底白字）。
- **涉及 AC**：AUX-AC-15/16/17/18；AF-9 实现规范核验（uiMode 实时读、显示层变换不对抗；OEM 强制浅色归真机矩阵登记）。
- **源码归属建议**：client-theme-b4（`lib/theme/`、`lib/tokens/`；设置页显示组行由 client-aux-b3 同实例接力或经整合实例协调——`settings/` 单文件写者纪律）。
- **测试要求**：单测（三档状态机全转移）；MCP 走查（AVD 系统深浅切换 AUX-AC-17、即时切换 16、重启保持 18、默认跟随 15）；令牌校验脚本含暗色 71 值对附录 B 核对。
- **退出条件**：AUX-AC-15~18 PASS；裸色扫描守卫全绿。
- **依赖**：批 0 令牌表 + 批 1~3 界面面全在。

### 批 5 · 语音输入

- **目标**：按住说话全链路（录音→ASR→回填→互斥→落库 voice）。
- **内容**：record 7.2.0 录 aac；60s 计时自动收尾（已识别部分照常回填，CHAT-AC-30）；`asr_client.dart`（§3 C-2）；语音钮互斥状态机（手打置灰/语音稿可重说覆盖/整段清空重判/部分编辑不改标——输入框运行时状态不落库）；RECORD_AUDIO 权限流+拒绝路径。
- **涉及 AC**：CHAT-AC-22/23/24/25/26/27/28/29/30/31/32/33/34；TOOL-AC-06（多笔只取第一笔，语音路径复验）。
- **补核**：**未核项① MiniMax 国内站 ASR 文档原文与国内计价**（批内补核登记；不改变「依赖密钥+网络」口径与 DoD 98）。
- **源码归属建议**：client-voice-b5（`lib/ai/asr_client.dart`、`lib/chat/` 语音钮与互斥态子文件）。
- **测试要求**：单测（互斥状态机转移表全枚举、AsrError 分类映射、60s 计时边界）；集成（mock AsrClient 全错误类）；MCP 走查（按住/松手/覆盖重录/置灰三因/权限拒绝/静音无有效语音）；AVD 麦克风链路（ROM 差异项登记真机矩阵）。
- **退出条件**：CHAT-AC-22~34 全 PASS；国内计价补核结论登记。
- **依赖**：批 1（输入区）+批 2（落库链路/voice 标记）。

### 批 6 · 通知/提醒 + 今日简报

- **目标**：到期提醒全链（两档送达/免打扰/点击落点/ack/boot/强停边界）+简报进入播报。
- **内容**：flutter_local_notifications 23.0.3 接线（渠道/exact 两档/动作按钮/boot）；workmanager 周扫兜底；alerts 三触发源接通知排程；免打扰应用内判定；通知点击深链定位卡片；「知道了」=ackAt；今日简报=本地聚合（F9.3 口径移植至 `briefing.dart`）+固定模板引导句+每自然日频控+设置开关。
- **涉及 AC**：PRO-AC-01~15 全部；AUX-AC-03/13 行为验收（设置行在批 3 已建）。
- **源码归属建议**：client-notify-b6（`lib/notify/`、`lib/agent/briefing.dart`）。
- **测试要求**：单测（免打扰窗口判定、扫描幂等/alerted 去重、简报频控本地日、F9.3 聚合口径）；MCP 走查（通知发送/点击落点/动作按钮/权限拒绝一次性引导/免打扰时段模拟（AVD 时间调整）/强停 `am force-stop` 后 stopped state 行为 PRO-AC-14）；准点档 AUX-AC-13 授权链。
- **退出条件**：PRO-AC 全 PASS（模拟器）；国产 ROM 自启/白名单拦截项登记真机矩阵。
- **依赖**：批 2（alerts/信封）+批 3（设置行）。可与批 3 后段并行（文件不相交）。

### 批 7 · 备份导出 + 清空 + 数据收口

- **目标**：数据带走与清空全链。
- **内容**：`backup.dart`（12 键导出+三通道：剪贴板/share_plus/SAF 文件保存）；模块级清空四行（含 expiry/weight 两项新增操作，§3 C-8 登记的有意扩展）；清空全部（含密钥与临时态+undo journal）；「清空对话历史」（顶栏溢出菜单+强确认）。
- **涉及 AC**：AUX-AC-05/06/07/14；CHAT-AC-08/09。
- **源码归属建议**：client-data-b7（`lib/storage/backup.dart`、`lib/settings/` 数据组行为、`lib/chat/` 溢出菜单——跨包三处，`settings/`/`chat/` 写入经各自文件负责人协调或同实例接力）。
- **测试要求**：单测（12 键不变量、清空范围隔离、取消全保留、journal 回滚）；MCP 走查（导出三通道实测、长 JSON 剪贴板 AVD 表现（ROM 差异 AF-5 登记矩阵）、强确认/取消）。
- **退出条件**：上列 AC PASS；导出文件与小程序信封逐键对照一致（fixture）。
- **依赖**：批 2（信封）+批 3（设置数据组）。

### 批 8 · 回归收尾 + 真机矩阵移交

- **目标**：92 AC 全量回归与遗留登记，Android 本期交付材料齐备。
- **内容**：跨批回归（共享层修复影响面复核）；性能复测（消息流/列表/冷启动对照批 1 基线）；真机矩阵清单移交 QA（AF-5 长剪贴板 ROM、AF-9 OEM 强制浅色、国产 ROM 自启动/电池白名单、通知动作按钮 ROM 表现、语音 ROM 差异）；API 档位测试建议（26~36 代表档位，未核项⑥落位；本机资源不足时登记测试计划不冒称执行）；视觉证据补齐（含设计席暗色目验欠账——有视觉能力席位补 L1 目验，quality 分级）。
- **涉及 AC**：全部 92（回归）。
- **源码归属建议**：整合实例（修复按 BUG-ID 回流原席，两轮+架构修复计数按 quality）。
- **测试要求**：QA 席主导全量回归+MCP 走查（本文档只登记，不代行）。
- **退出条件**：92 AC 全 PASS 或遗留如实标 NOT-VERIFIED/BLOCKED（真机项不冒称 N/A）；`android_engineering_status` 可填，交主理人汇总用户。
- **依赖**：批 1~7 全部。

### 批次一览表

| 批 | 目标（业务结果） | AC | 依赖 | 建议实例 |
| --- | --- | --- | --- | --- |
| 0 | 环境预检+工程骨架+契约 stub | —（工程验收） | — | client-infra-b0 |
| 1 | 对话闭环+LLM 联调+性能首证 | CHAT 01/03/04/05/06/16/17/19/21（07 半） | 0 | client-chat-b1 |
| 2 | 五模块+kit 八族工具全量进对话 | TOOL 01~25；CHAT 07/10~14/18/20 | 1 | client-l1-b2 ∥ client-tools-b2 |
| 3 | 设置页+只读数据中心 | AUX 01/02/04/08/09/10/11/12 | 2 | client-aux-b3 |
| 4 | 深色三档全量走查 | AUX 15~18；AF-9 规范 | 0(令牌)+1~3 | client-theme-b4 |
| 5 | 语音输入全链 | CHAT 22~34；TOOL 06 | 1+2（∥3 可） | client-voice-b5 |
| 6 | 通知/提醒+今日简报 | PRO 01~15；AUX 03/13 | 2+3 | client-notify-b6 |
| 7 | 备份导出+清空收口 | AUX 05/06/07/14；CHAT 08/09 | 2+3 | client-data-b7 |
| 8 | 回归收尾+矩阵移交 | 全 92 | 1~7 | 整合实例 |

### 共享文件负责人（首批适用）

| 共享文件 | 唯一写入者 | 说明 |
| --- | --- | --- |
| `pubspec.yaml` / `pubspec.lock` | 整合实例（批 0 定版后变更走整合） | 依赖变更通知全部消费者 |
| `lib/tokens/`、`lib/theme/` | client-theme-b4（批 0 由 client-infra-b0 建） | 令牌变更须跑校验脚本 |
| `lib/storage/`（信封/RawStore 契约） | client-l1-b2（批 7 backup 由 client-data-b7 接力） | C-1 变更须版本化 |
| `lib/agent/cards.dart`（卡片 payload 模型） | client-tools-b2 | chat/data_center 双消费者 |
| `lib/app.dart` / 路由 | client-chat-b1（批 0 建） | 页面注册经协调 |
| 本文档（development-plan.md） | 立得稳（架构席） | 契约变更记版本 |

---

## 5. 风险与未核项落位（选型报告 §11.2 七条 + AF 保留子项）

| 未核项/风险 | 落位 | 处置 |
| --- | --- | --- |
| ① MiniMax 国内站 ASR 文档原文与国内计价 | **批 5** | 补核登记；国内域名端点已有本仓 ai.js 实测背书，风险低；不改「依赖密钥+网络」口径 |
| ② RN 生态三项（notifee 节奏/nitro-sound/edge-to-edge 细节） | **关闭** | 随 AD-013 栈定 Flutter，不适用（登记不追踪） |
| ③ uni-app App 端 SSE 能力 | **关闭** | 同上 |
| ④ OEM 强制浅色 + 国产 ROM 自启动/电池白名单 | **批 4**（AF-9 实现规范落）+**批 8**（真机矩阵清单移交） | 模拟器不可证，保留未验不冒称（quality 口径）；不强求用户真机 |
| ⑤ Android 17/API 37 官方时间线 | **批 0** | compileSdk 37 实装即工具链核销；不追官方时间线，target 36 现阶段充分 |
| ⑥ <API 26 存量占比 | **已吸收**（AD-013 minSdk 26）+批 8 | 档位测试建议（26~36 代表档）登记测试计划；本机资源不足时不冒称执行 |
| ⑦ 全部性能结论（未实测） | **批 1** 首切片实测 + **批 8** 复测 | AVD API 36 实测记录；阈值与主理人确认后登记 |
| AF-2 子项：国内域名 SSE+tool_calls 组合 | **批 1** | 首垂直切片联调核验；通过前流式不作承诺 |
| AF-5 子项：长 JSON 剪贴板 ROM 限制 | **批 7**（AVD 实测）+批 8（真机矩阵） | 已并备文件通道，风险有出口 |
| 插件链「现状低风险≠无风险」 | 批 0 锁版 + 各批依赖变更走整合实例 | record/flutter_local_notifications/workmanager 发版监控随批检查 |

---

## 6. 疑点与需主理人/用户裁量项（不阻塞批 0 启动）

1. **Flutter SDK 安装通道与版本**：本机未核已装 Flutter（批 0 前置）。安装属环境变更，由主理人在派发批 0 时与用户确认安装方式（stable channel ≥3.44）；本席未在本阶段执行任何安装（边界纪律）。
2. **性能阈值数值**：需求未定量化（AUX-AC-08 仅「无卡顿到不可用」）。批 1 实测数据出来后需主理人定登记口径（帧率/滚动指标或维持定性描述）。
3. **批 2 体量与 kit 八族优先级**：批 2 含 L1 四模块+kit 子集+工具 25 项，为最大批次；若资源紧张可将 kinship/lunar 两族（TOOL-AC-20 验收对象）后移至批 5 前的独立小批——**主理人裁量**，移则 TOOL-AC-20 验收批相应顺延并在本文档记版本。
4. **真机矩阵执行主体**：OEM 项（④⑥相关）本团无真机授权；批 8 只出清单移交，是否引入用户真机由用户决定（quality：本团不能要求用户真机）。
5. **设置页「显示」组行的写入协调**：批 3/批 4 都涉及 `lib/settings/`；已建议同实例接力或经整合实例，派发时按 §4 末共享文件表落实单写者。

---

## 变更记录

| 版本 | 日期 | 说明 |
| --- | --- | --- |
| 2026-11-22-1 | 2026-11-22 | 首版：Flutter 工程结构（目录/Android 配置基线/依赖清单已核与待核分列/lint 测试基建）；状态管理定夺 Riverpod；L1 资产定夺移植 Dart（依据+模块映射表+测试护栏双层方案+storage-runtime 4 IO 处置）；契约冻结 8 组（C-1 信封 Dart schema/C-2 ASR/C-3 LLM+排队+降级/C-4 主题令牌三档/C-5 通知/C-6 工具注册表/C-7 规则兜底/C-8 备份清空）；业务切片批 0~8（目标/AC/依赖/实例/测试/退出条件+共享文件负责人）；7 条未核项+AF 子项落位；裁量项 5 条 |
| 2026-11-24-1 | 2026-11-24 | **键名归一回写（批 7 · D-B7-01）**：§3 C-1 键表的密钥键由 `shelf-life-manager-v1_ai_key` 改为 `shelf-life-manager-v1_aikey`（与小程序 `ai.KEY_STORAGE` 逐字一致；旧名降级为**升级迁移的旧名**）。配套：Android `backup_rules.xml` / `data_extraction_rules.xml` 的排除清单由 1 条扩为 **3 条**（当前密钥名 / 旧名残留 / 清空 undo journal——journal 是 5 槽明文快照、含密钥槽）；另登记 **AD-014**（清空全部保留用户偏好 = Android 有意语义）。本次只改键表一行 + 本变更记录一行，其余契约未动 |
| 2026-11-25-1 | 2026-11-25 | **C-3 工具调用流事件扩展（批 8 · D-B8-01）**：`lib/ai/llm_client.dart` 的 `LlmEvent` 新增 `ToolCallName(callId, toolId)`，用于 OpenAI 兼容网关把 `function.name` 与 `id` 分片下发时**回填工具名**（解析器按 index 记忆/拼接；队列按 callId 回填并合并重复 start）。既有事件字段/语义不变，正常 name+id 同片路径不产生该事件。另 **D-B8-02（尽管理论上属存储实现，非契约）**：`StorageService._finishCleared` 清空成功后在同一写队列内**重写 prefs 影子**（AD-014 跨重启面）；`ClearSlot` 槽位协议未动。测试基线 677→680（parser +12、prefs +3） |
| 2026-11-26-1 | 2026-11-26 | **批 9 工程设计登记（AD-027 进入实现后）**：批 9 工程设计另立 [batch9-engineering-design.md](batch9-engineering-design.md)（架构师席，2026-11-26-1）——独立键新域（notes/habits）、todo 信封 v2（时刻+提醒账+迁移零追发）、备份 12→14 键、六域权威命令层、自建原生 alarm 桥（todo 触发通道）、发布门八关与消费补偿序、完成事务幂等、DST 挂起态机、RemoteViews widget 路线与投影、笔记出网隐私门、S1~S8 切片。本表既有批 0~8 条目与 C-1~C-8 契约**全部维持不动**；批 9 对冻结契约的修订（todo v2、备份键数、ModuleKey 六值）以该文件 §2 为准，版本化登记在其变更记录内 |
| 2026-12-02-b-2 | 2026-12-02 | 完成本阶段门禁：`npm run check` exit 0，Flutter analyze 无问题、1548 个串行测试通过；75 项令牌、对比度、裸色和 design-spec 守卫均通过。 |
| 2026-12-02-b-1 | 2026-12-02 | 按 AD-042 方向 B 更新 §1.4：Android 令牌源改为 `docs/android/design/android-design-tokens.md`；令牌契约从旧「71×2」修正为 75 项（57 个颜色令牌 + 18 个非颜色令牌），守卫序为 `check_tokens` → `check_contrast` → `scan_bare_colors`，并登记 design-spec 只引用真源的 Node 检查；`check_contrast` 对未裁决且不达标的 PENDING 以退出码 1 阻断。历史批次 / C-4 旧实现叙述未改 |
| 2026-12-04-1 | 2026-12-04 | 按 AD-044 做文档同步：§1.2 权限声明基线补注本轮不新增权限（相机 / 文件当时按「待授权后再评估」登记，已由 2026-12-04-2 按用户裁决改写）；C-2 边界纪律的识别文本用途由「只用于回填输入框」改为「整理后直接发送」（超过 2000 字回填是唯一例外），并把 C-2 流式说明、C-3 降级注释里的「回填」「置灰」措辞与目录树 `chat/` 注释对齐 AD-044。登记已落代码的契约面：`lib/ai/voice_polisher.dart`（`LlmVoicePolisher` 复用 `llmClientProvider` 与同一模型、`tools: []`、默认 8 秒超时、失败回退本地清理稿）、`lib/chat/nav_intent.dart`（`parseNavIntent` 本地语法）、`ChatController.send()` 返回 `ChatNavTarget?`（命中即跳转、不入流）、`lib/chat/clear_chat_history.dart`。§3 AF-2 保留子项与 §4 批 0~8 切片描述维持不动（批 5「回填」、批 7「顶栏溢出菜单」是当时计划，现行口径以 AD-044 为准）。依据：AD-044（修订 AD-010 ③ / AD-011 ② / AD-012 ④ 的入口与流转；AD-042 ⑧ 原生冻结不动，本次未改 `android/` 与 pubspec）；本行只登记文档同步，未运行测试 / analyze / 构建 / 守卫，不构成 Android 验收；「清空对话历史」迁设置页数据组当时按主控默认、待用户裁决登记（已由 2026-12-04-2 按用户裁决改写） |
| 2026-12-04-2 | 2026-12-04 | 按 AD-044 用户 2026-12-04 裁决两条做文档同步：①「清空对话历史」迁设置页数据组由「主控默认、待用户裁决」改为**用户确认的决定**；②拍照与单文件附件走方案 A——§1.1 目录树 `chat/` 与 `android/` 注释补附件原生通道，§1.2 权限声明改写为「仍不新增权限」的实现事实（系统相机 / 系统文件选择器 / 仅新增 FileProvider 声明；用户授权解冻 `MainActivity.kt` 与 `AndroidManifest.xml`），§1.3「明确不引入」补不引入选图 / 选文件类插件，C-3 登记附件契约面（`ChatMessage.images`、历史可选 `attachment` 字段、通道 `cc_helper/attachment`、`lib/chat/attachment*.dart`）。依据：AD-044（用户 2026-12-04 裁决两条，经主控转述落账）；实现状态按工程师回报登记为「已实现并通过自动化门禁、未做真机验收」，自动化用例用假通道 / 假读取器，原生真实路径未经真机验证；本行只登记文档同步，未运行测试 / analyze / 构建 / 守卫，不构成 Android 验收；附件交互五条为主控默认，待用户确认 |
