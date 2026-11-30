# Android 客户端技术栈选型对比报告（阶段 3 · AD-004）

| 项目 | 内容 |
| --- | --- |
| 文档 | docs/android/research/tech-stack-comparison.md |
| 版本 | **2026-11-22-1**（首版） |
| 任务 | 选型-跨栈对比-2026-11-22（fused-android-architect · 立得稳） |
| 性质 | **架构师对比方案与推荐，非用户已选**。按 AD-004，栈与 ASR 引擎由用户拍板后记新 AD；本文不预设结论生效 |
| 输入基线 | 需求稿 2026-11-22-2（AC 92）；原型 2026-11-22-2 与 design-spec 2026-11-22-1（附录 B 暗色令牌 71 项）；[platform-feasibility.md](platform-feasibility.md)（2026-11-21，引用不重写）；AD-001~AD-012、DoD 98；存档摸底事实（[2026-11-21-deferred-plan-archive.md](../history/2026-11-21-deferred-plan-archive.md)） |
| 评估对象 | 客户端技术栈四候选（原生 Kotlin+Compose / Flutter / React Native / uni-app·uni-app x）+ ASR 引擎三方案（系统 / 云端 / 混合）+ AF-9 核验 + min/target SDK 建议 |
| 方法与限制 | 纯文档查证（**未启动模拟器/服务**，性能维度全部如实标未实测）；外部事实经 WebFetch/WebSearch 核官方源，查证日期均为 **2026-11-22**（WebSearch 配额于当日耗尽，12-02 重置，受限项见 §11）；本仓代码事实经本地实点复核 |

---

## 0. 结论速览

| 决策点 | 本席推荐 | 一句话理由 |
| --- | --- | --- |
| 客户端栈 | **A 原生 Kotlin + Jetpack Compose**（备选 B Flutter / C React Native；uni-app·x 不推荐） | 首期需求是「平台集成密集型」（按住录音 60s、精确提醒+开机重注册、edge-to-edge/IME、AF-9、深色三档），原生全部一等公民、零插件链风险；Android 独占范围下跨平台收益是推测性的 |
| ASR 引擎 | **云端 ASR = MiniMax `speech_to_text`（`asr-1.0`，同一把 LLM key）** | 与 AD-011③「依赖密钥+网络」零口径改写（同 key 同出网模型）；本仓 `ai.js` 已在国内域名实测跑通 aac multipart 链路；规避系统引擎在国产无 GMS 设备上的可用性风险；60s ≤ 官方 500s 上限 |
| AF-9 | **可收口：无阻断、有实现规范** | 检测机制=运行时读 `Configuration.uiMode`（三档状态机以「系统实际生效配置」为输入）；显示层无障碍变换（反转/灰度）叠加呈现、不对抗；OEM 强制浅色归真机矩阵 |
| min/target SDK | **minSdk 26 · targetSdk 36**（compileSdk 36，Flutter 插件链现要求 37） | Play 2026-08-31 起要求 target 36（侧载不强制但取生态基线）；本机 AVD=36 只是现有设备，兼容底线由 minSdk 26 承担，**不构成唯一兼容要求** |

推荐与备选的完整代价、适用前提见 §9；待用户拍板问题仅 2 项，见 §10。

---

## 1. 评估口径

### 1.1 评估维度（按派发简报）

对话 UI（长列表/消息流/IME edge-to-edge〔CHAT-AC-21，target 35 强制〕/排队交互）；本地存储与备份导出（六模块信封、清空、JSON 三通道）；语音链路（按住录音+60s 上限、RECORD_AUDIO 权限流、ASR 接入 per 栈）；深色三档（令牌体系、跟随系统、即时切换）；通知/提醒（本地通知、免打扰、通知点击落点）；网络（SSE/tool_calls、断网降级）；可访问性；性能（未实测，定性+验证计划）；团队维护成本；既有 JS 资产复用度。

### 1.2 证据分级约定

- **〔核〕**=2026-11-22 查证官方/一手源（来源见 §11）；**〔存档〕**=沿用 platform-feasibility.md 2026-11-21 已核事实（引用不重写）；**〔本仓〕**=本席今日本地实点；**〔未核〕**=如实标注，不推断冒充事实。
- 产品口径锚点：AD-011③（语音依赖密钥+网络，无 key 不发声学请求=DoD 98）、AD-012⑥（深色三档默认跟随系统）、AF-2 保留子项（国内域名 SSE+tool_calls 开发期首切片联调）。

### 1.3 本仓资产实点（今日复核，作为复用度评估基数）

| 资产 | 规模 | 宿主依赖 |
| --- | --- | --- |
| L1 五件套（core/kit/ledger/todo/weight.js） | **7416 行、355 个导出**（本席 `require()` 实点；存档记 357，差 2 属版本漂移量级，不影响结论） | **零**（文件内 `wx.` 字样全部是注释，代码层无宿主 API） |
| 规则解析族（ledger-ai/todo-ai/weight-ai.js） | 1455 行 | 零（同上实点） |
| alerts.js（提醒扫描纯函数） | 156 行 | 零 |
| ai.js（MiniMax 识别通道） | 348 行 | 11 处 `wx.*`（request/uploadFile，适配点） |
| storage.js + storage-runtime.js | 926 + 100 行 | 16 处 + 4 个 raw IO（唯一存储适配点，`exportBackup` 12 键 JSON 契约在此） |
| 单测 | 58 个 `.test.js`（node:test） | Node 运行时 |

---

## 2. 候选栈定义与「考虑未入列」

| # | 候选 | 形态 | 入选理由 |
| --- | --- | --- | --- |
| S1 | **原生 Kotlin + Jetpack Compose** | 单平台原生 | 平台集成上限；AD-002 对话为主形态下 UI 全部新写，原生无移植包袱可言 |
| S2 | **Flutter**（Dart） | 自绘引擎跨平台 | 跨平台主流、插件生态大；若后续 iOS 授权则 UI 代码可共享 |
| S3 | **React Native（New Architecture）** | JS/TS + 原生渲染 | 与既有 JS 资产同语言，L1 直接复用度最高的非 uni 方案 |
| S4 | **uni-app（经典）/ uni-app x**（既有资产栈） | vue 页面+JS 引擎（经典）/ UTS 编译原生（x） | 本仓即 uni-app 副本；按 AD-004 不默认沿用，但必须正式评估 |

**考虑未入列**：**Compose Multiplatform（CMP）**——在 Android 侧就是 Jetpack Compose 本身，其增量价值仅在 iOS/桌面共享；iOS 已明确不先做（工作流 Android 先行纪律），现选 S1 并不关闭后门（后续若授权 iOS，可再评估业务逻辑走 KMP 共享，UI 层决策可后置）。此为设计取舍，非事实争议。**KMP 跨平台业务层**同理不单列。

---

## 3. 逐栈评估

### 3.1 S1 原生 Kotlin + Jetpack Compose

**定位**：平台集成全部直写的一手路径；首期需求清单里最「深」的三块——语音（录音/权限/60s/引擎）、提醒（精确闹钟/开机重注册/强停边界/免打扰）、边到边与 IME——全部是 Android 官方 API 一手支持，无任何中间层。

| 维度 | 结论与证据 |
| --- | --- |
| 对话 UI | **优**。LazyColumn 官方虚拟化（〔存档〕AF-7：万条级无平台阻断）；edge-to-edge：target 35+ `enableEdgeToEdge()` + `Modifier.imePadding()`，CHAT-AC-21 官方路径直答；排队交互=常规状态机，无差异项 |
| 存储备份 | **优**。Room/DataStore 任选（数据规模 §5〔存档〕三类皆远超够用）；`exportBackup` 12 键契约照搬；三通道直写：`ClipboardManager.setPrimaryClip` / FileProvider+`ACTION_SEND` / SAF `ACTION_CREATE_DOCUMENT`（免权限） |
| 语音链路 | **优**。`AudioRecord`/`MediaRecorder` 录 aac + OkHttp `MultipartBody` 上传（推荐引擎 §5）；`RECORD_AUDIO` 运行时权限流直写；系统 `SpeechRecognizer` 亦是一手 API（〔核〕RECORD_AUDIO 必需、实现「likely to stream audio to remote servers」、`isRecognitionAvailable`/API 31+ `createOnDeviceSpeechRecognizer`、target 30+ 需 `<queries>` 声明） |
| 深色三档 | **优，与需求严丝合缝**。三档=API≤30 `AppCompatDelegate.setDefaultNightMode(NO/YES/FOLLOW_SYSTEM)`、API 31+ `UiModeManager.setApplicationNightMode`（启动屏同档，〔核〕官方 darktheme 指南）；design-tokens 附录 B 71 项暗色令牌映射为 Compose 主题；即时切换=自动 recreate/重组，重启保持=DataStore |
| 通知提醒 | **优**。AF-1 全链（渠道、`POST_NOTIFICATIONS`、`SCHEDULE_EXACT_ALARM` 两档、boot 重注册、Doze/强停边界）官方 API 直写，〔存档〕已逐项核验 |
| 网络 | **优**。OkHttp 流式响应自解 SSE；AF-2 国内域名 SSE+tool_calls 首切片联调在此栈最易插桩排障 |
| 可访问性 | **优**。TalkBack/Semantics 一方支持，无中间层折损 |
| 性能 | 未实测（本阶段不启动模拟器）；定性为本机 AVD（API 36）首切片的上限基准 |
| 团队维护 | **代价项**：Kotlin/Compose 对既有 JS 背景是新语言栈；无框架/厂商中间层，长期升级只跟 Android 官方节奏 |
| JS 资产复用 | **最弱（但有护栏的移植路径）**，见 §9：L1 不可直接运行，需移植 Kotlin（7416 行纯函数+355 导出）或嵌入 QuickJS（非主流）；58 个 node:test 文件可作可执行规格/金样本护栏 |

### 3.2 S2 Flutter

**定位**：跨平台默认候选；若「后续 iOS」从方向变为承诺，其价值显著上升；当前 Android 独占范围内，引入引擎层但插件链现状健康。

| 维度 | 结论与证据 |
| --- | --- |
| 对话 UI | **优**。`ListView.builder` 虚拟化；Android 15 强制 edge-to-edge 由引擎官方承接：〔核〕Flutter 官方 breaking change——target 35 自动 edge-to-edge、默认 `SystemUiMode` 已改、**target 35 无退出路径**，应用以 `MediaQuery.padding/viewInsets`+`SafeArea` 消费（含键盘）；排队交互无差异 |
| 存储备份 | **优**。drift/sqflite/hive/shared_preferences 覆盖；导出：`Clipboard.setData`、`share_plus`、path_provider+SAF（文件通道），成熟插件 |
| 语音链路 | **良**。录音：〔核〕record 7.2.0（10 天前发布，Android 支持 aac、流式、振幅、权限助手，活跃）；系统引擎：〔核〕speech_to_text 7.5.0（约 2 个月前发布，Android min 21/compile 31+，包装系统 RecognitionService；自述限制：Android 短停顿即断≈5s、不支持连续识别、识别期间不可自采音频）；云端路径=record+multipart 上传，无阻断 |
| 深色三档 | **优，内建**。`ThemeMode.system/light/dark` 三值即产品三档；`platformBrightness` 跟随系统；令牌经 ThemeExtension 映射；即时切换=MaterialApp 重建 |
| 通知提醒 | **良，插件链健康**。〔核〕flutter_local_notifications 23.0.3（3 天前发布）：exact alarm、Android 14 行为、`requestExactAlarmsPermission`、渠道、动作按钮、boot receiver 全支持；〔核〕workmanager 0.10.10（2 个月前，fluttercommunity）周扫兜底。注意：该插件 v23 要求 **compileSdk ≥37、Flutter ≥3.44、AGP 9.1.1+、core library desugaring**——工具链须跟最新 |
| 网络 | **良**。dio/http `StreamedResponse` 自解 SSE；tool_calls 为纯 JSON 协议栈无关；AF-2 首切片联调同样适用 |
| 可访问性 | **良**。Semantics 树映射完善，官方持续投入 |
| 性能 | 未实测；Impeller 自绘，定性接近原生 |
| 团队维护 | **代价项**：Dart 新语言栈；插件链=持续外部依赖（当前全部活跃，属「现状低风险」而非「无风险」）；引擎版本节奏管理 |
| JS 资产复用 | **中偏弱**，见 §9：flutter_js（QuickJS）嵌入可行但模块需打包、测试链断裂；或移植 Dart |

### 3.3 S3 React Native（New Architecture）

**定位**：JS 连续性最强的非 uni 方案——L1 与规则解析族可直接 import。但本产品恰好最重的两个原生能力（语音、提醒）在 RN 生态出现**可查证的弃更信号**，需如实计入。

| 维度 | 结论与证据 |
| --- | --- |
| 对话 UI | **良**。FlatList/FlashList 虚拟化；〔核〕New Architecture 自 0.76 起默认启用（官方文档 2026-10-14 更新）；Android 15 edge-to-edge 的 RN 版行为细节本次**未核**（社区通识为 0.81+ 默认启用，留选定后复核），`keyboardVerticalOffset`/inset 处理属常规但多一层框架行为 |
| 存备份 | **良**。MMKV/SQLite 库选型多；Share/Clipboard/expo-file-system 组合可达三通道；部分能力经 expo modules 引入属隐性依赖 |
| 语音链路 | **中，风险可查证**。系统引擎：〔核〕@react-native-voice/voice 3.2.4 **已官方弃更**（「Use expo-speech-recognition instead」，后者在 bare RN 需引入 expo modules）；录音：〔核〕react-native-audio-recorder-player 4.5.0（一年未更）**已弃更**，指向 react-native-nitro-sound（**未核**）；云端路径=「任一可用录音库 + fetch FormData」，JS 侧本身无阻断——风险集中在录音库选型 |
| 深色三档 | **良**。Appearance/useColorScheme+主题切换，三档状态自管（应用内选择需自行持久化，与原生/Flutter 内建等价，工作量小） |
| 通知提醒 | **中**。〔核〕notifee 9.1.8（npm 页示「2 年前发布」、周下载 54 万，渠道/动作/前台服务能力齐全）——**维护节奏未核**，精确闹钟与 boot 重注册能力链需选定后专项核验（本次 WebSearch 配额受限） |
| 网络 | **良**。fetch+ReadableStream/EventSource polyfill 自解 SSE 是 JS 成熟模式；tool_calls 纯 JSON；AF-2 首切片联调适用 |
| 可访问性 | **良**。原生视图+accessibility props，与真原生近邻 |
| 性能 | 未实测；JS/Native 边界开销定性高于 S1/S2，本产品负载（200+ 条分页、消息流）预计无压力，留 AVD 实测 |
| 团队维护 | **双面**：语言连续性最优（用户既有 JS 背景）；但生态churn 证据就在本产品关键路径上（上述两例弃更），长期须承担库换代成本 |
| JS 资产复用 | **最优**，见 §9：L1/规则族/`ai.js` 骨架直接 import；node:test→Jest 机械迁移 |

### 3.4 S4 uni-app（经典）/ uni-app x（既有资产栈）

**定位**：必须区分两条线评估——这是本候选的**关键查证发现**：

- **uni-app x**〔核，2026-11-22，doc.dcloud.net.cn/uni-app-x〕：App 端**没有 JS 引擎**，UTS 强类型语言编译为 Kotlin/Swift 原生；npm JS 库在 App 端不可直接用；只有 `.uvue` 页面、不与 vue 页面（JS+webview）并存；原生组件插件与经典 uni-app 不可复用（API 类 UTS 插件可）。**结论：uni-app x 与「复用既有 JS 资产」的动机直接冲突——L1 在其 App 端无法运行。**
- **经典 uni-app（vue，App 端 JS 引擎+webview 渲染）**：L1 直接复用成立（`globalThis.wx = uni` 桥，存档方案已验证此路径）。

| 维度 | 结论与证据（经典 uni-app 为主） |
| --- | --- |
| 对话 UI | **中偏弱**。vue 页面 App 端经 webview 渲染：长列表需 web 虚拟化方案；edge-to-edge/IME 经 plus.webview 容器适配（**未核**，webview 内键盘/inset 行为属专项验证项）；uni-app x 原生渲染无此问题但放弃 JS 复用 |
| 存储备份 | **良，与既有契约最贴**。plus.storage（KV）或 plus.sqlite；`storage-runtime.js` 4 个 raw IO 适配点直接落地；uni.setClipboardData/plus.share/文件通道可达 |
| 语音链路 | **中**。〔核〕`uni.getRecorderManager` App 端支持 aac（pause/resume 不支持、`onFrameRecorded` 不支持）；系统识别无官方 uni API——〔核〕App 端 Speech 为 plus.speech 模块（需 manifest 勾选、集成讯飞/百度等三方 SDK、云打包生效）；**云端路径反而是其强项**：`uni.uploadFile` 与既有 `ai.js` 的 `wx.uploadFile` 代码近乎同形 |
| 深色三档 | **良**。〔核〕App 端 darkmode 支持（HBuilderX 3.6.9+、**Android 10+** 设备）：theme.json+`@` 引用、`uni.onThemeChange`（App 端需先 `plus.nativeUI.setUIStyle('auto')`）、CSS `prefers-color-scheme`；三档=`setUIStyle('light'/'dark'/'auto')` 直接映射；Android 10 以下跟随档退化为浅色（与平台事实一致，需如实呈现） |
| 通知提醒 | **最弱**。〔存档〕`uni.createPushMessage` 可发本地通知（App 端）；**精确闹钟需 plus.android 桥接 AlarmManager、开机重注册需原生插件或桥**；强停/Doze 行为叠加 DCloud 运行时层，排障面最深；国产 ROM 真机矩阵叠加厂商与 DCloud 双变量 |
| 网络 | **中**。非流式 JSON 全可用（本仓已证）；**App 端 SSE 流式能力未核**（`wx.request enableChunked` 属小程序端；App 端需 plus.net 原生 XHR 或插件，专项验证）——AF-2 联调在此栈多一层不确定 |
| 可访问性 | **弱**。webview 内 web 可访问性依赖容器与系统 WebView 实现 |
| 性能 | 未实测；webview 渲染定性垫底，消息流+输入面板类界面需专项验证 |
| 团队维护 | **代价项**：DCloud 工具链（HBuilderX/云打包/自定义基座）锁定最深；官方重心已向 uni-app x 倾斜（版本线 5.34.x 持续演进 uni-pay-x 等，〔核〕），经典线仍维护但属「上代主力」 |
| JS 资产复用 | **并列最优（与 S3）**：L1/alerts/storage 契约直接续用，`ai.js` 换 uploadFile/request 实现即可 |

---

## 4. 十维对比总表（一句话/格）

| 维度 | S1 原生 Compose | S2 Flutter | S3 RN | S4 uni-app·x |
| --- | --- | --- | --- | --- |
| 对话 UI/IME | 优：官方直答 | 优：引擎承接 | 良：多一层框架行为（细节未核） | 中：webview 适配面（未核） |
| 存储/备份导出 | 优：直写 | 优：插件成熟 | 良：库多而杂 | 良：与既有契约最贴 |
| 语音链路 | 优：直写 | 良：插件健康 | 中：关键库现弃更信号 | 中：录音可用、系统引擎靠 plus 模块/插件 |
| 深色三档 | 优：内建三档 API | 优：ThemeMode 内建 | 良：自管（工作量小） | 良：setUIStyle 三态（Android 10+） |
| 通知/提醒 | 优：AF-1 全链直写 | 良：插件链健康（工具链须新） | 中：notifee 节奏未核 | 最弱：精确闹钟/boot 靠桥或原生插件 |
| SSE/tool_calls | 优：直控 | 良 | 良：JS 成熟模式 | 中：App 端流式未核 |
| 可访问性 | 优 | 良 | 良 | 弱 |
| 性能（未实测） | 定性上限 | 定性接近原生 | 定性中（跨界开销） | 定性垫底（webview） |
| 团队维护 | Kotlin 新栈、无中间层 | Dart 新栈+插件依赖 | JS 连续+生态churn | DCloud 锁定最深 |
| JS 资产复用 | 弱（移植+护栏） | 中偏弱（嵌入或移植） | **最优** | **并列最优**（仅经典线；x 线为零） |

---

## 5. ASR 引擎子方案（AD-011④ 待定项，三选一）

### 5.1 产品口径锚点（先于技术）

AD-011③ 已定：语音依赖**已配置 LLM key**+网络；无 key（含规则模式）与断网时语音置灰、**不发任何声学请求**（DoD 98）；识别产物为文本填入输入框。**即使某引擎技术上有免费/离线路径，也不得放宽该口径**——方案评价第一问是「与该口径的贴合度」，而非「能不能免费」。

### 5.2 决定性查证：本仓已在用 MiniMax 自家 ASR

〔本仓历史核查〕`cc_helper_app/tool/l1_golden/source/utils/ai.js` §14.6 实测记录（代码注释+已跑通链路；纯逻辑快照）：

- 端点 `POST https://api.minimaxi.com/v1/speech_to_text`（国内域名），model **`asr-1.0`**（该端点唯一接受的模型，传他模型返回 400）；multipart 字段 `file`，`Authorization: Bearer <用户key>`，formData `language=zh`、`response_format=json`；音频格式 aac；HTTP 200 下业务错误经 `base_resp.status_code` 表达。
- 边界纪律（DoD 98 全套：无 key 不发请求、音频不落盘不入库不进导出、识别文本只用于回填）已是现成代码语义。

〔核 2026-11-22〕MiniMax 国际站官方文档（platform.minimax.io，服务端渲染可核原文）确认该 API 为正式产品线：

- `POST /v1/speech_to_text`，Bearer 鉴权（与 chat/completions 同一 key 体系）；格式 wav/aiff/flac/alac/mp3/**aac**/opus/ogg（不支持裸 PCM）；**单次 ≤500 秒、≤50MB**（超限 400/413）；`stream=true` 可选 SSE 增量（本产品按住-松手-整段回填模式不需要）；约 24 语言含 zh，可自动中英混识；按 `duration` 计费。
- 计价〔核〕：国际站价格页 **$0.38/小时**（含流式/说话人分离/字幕导出）；国内站计价**未核**（platform.minimaxi.com 为 SPA，沿用查证稿口径）。按 60s/次的使用形态，成本量级可忽略（定性结论）。

### 5.3 三方案对比

| 方案 | 结论 | 依据与代价 |
| --- | --- | --- |
| ① 系统 SpeechRecognizer | **不推荐为唯一引擎** | 〔核〕平台事实（§3.1）：RECORD_AUDIO 必需；实现「likely to stream audio to remote servers」（在线为常态）；`isRecognitionAvailable` 可探测，但**国产无 GMS 设备上识别服务是否存在无统一承诺**（服务通常由 Google app 提供；〔核〕RN 侧插件文档亦自述华为等设备可能无 Google 服务）——目标用户国产 ROM 占比高，可用性风险实质；API 31+ 端侧接口存在但依设备。交互侧：服务自带 silence-timeout/服务 UI 行为，**按住 60s、置灰、覆盖重录等产品语义全部要与引擎行为对抗**（speech_to_text 插件自述 Android 短停顿即断、不支持连续识别）。技术上免费，但产品口径已锁「依赖密钥+网络」，免费不构成加分 |
| ② 云端 ASR | **推荐：MiniMax `speech_to_text`（asr-1.0，同一把 key）** | 决定性优势：**与 AD-011③ 零口径改写**——同一把 LLM key、同属功能出网面（agent-chat §6 声学出网说明已覆盖）、无 key 置灰不发即现成语义；本仓已实测（国内域名、aac）；60s ≤ 500s 上限富余 8 倍；交互全自主（自录 aac→松手上传→文本回填→可编辑），60s 自动收尾/互斥/置灰全部产品侧可控。代价：非端侧（断网即不可用——需求已定义且文本兜底）；时延=松手后上传+识别（非流式整段；60s 档位体感待真机验证）；国内站计价未核（国际站 $0.38/h 已核） |
| ③ 混合（系统优先+云端兜底） | **不推荐** | 系统引擎在目标设备群可用性本就不稳（①之风险），「优先」层不稳则兜底层常态触发，双代码路径+双失败面+两套权限时序，复杂度收益倒挂；且产品口径下两层都要 key+网络，无降级语义可赚 |

**主流云 ASR 并列参照**（若 MiniMax ASR 质量不达预期的后备，非推荐）：

| 服务商 | 接入形态 | 复杂度 | 备注 |
| --- | --- | --- | --- |
| 讯飞 听写流式 WebAPI〔核〕 | WebSocket+HMAC-SHA256 签名，三凭证（APIKey/APISecret/AppID），≤1 分钟 | 高（签名+三凭证+第二服务商） | 与「同 key」优势无法竞争 |
| 阿里云 DashScope paraformer-realtime-v2〔核〕 | WebSocket，API Key Bearer（最简签名），~0.00024 元/秒（非语音段不计量） | 中 | 若需第二引擎，签名最简 |
| 腾讯云 一句话识别〔核〕 | REST，TC3-HMAC-SHA256 签名，≤60s，免费额度+预/后付费 | 中高 | 60s 恰好压线，无富余 |

共同减分项：三者都引入**第二服务商+第二密钥**，破坏「同 key」的产品与实现简洁性。**工程建议**（不属拍板项）：ASR 调用隔离在引擎接口之后（本仓 `ai.js` 已是此形状），后备引擎留位不实现。

### 5.4 各候选栈接入代价（推荐引擎=云端 MiniMax）

| 栈 | 录音 | 上传 | 代价评定 |
| --- | --- | --- | --- |
| S1 原生 | AudioRecord/MediaRecorder（aac） | OkHttp MultipartBody | **低**，全直写；60s 计时/按住事件=pointer API 一手 |
| S2 Flutter | record 7.2.0（〔核〕Android aac、权限助手） | http/dio multipart | **低**，插件活跃 |
| S3 RN | 录音库需选型（主流库弃更，继任未核） | fetch FormData | **中**，风险在录音库 |
| S4 uni-app | uni.getRecorderManager（〔核〕App 端 aac） | uni.uploadFile（与既有 `ai.js` 代码近乎同形） | **最低移植成本**（代码级复用） |

系统引擎路径 per 栈（若①被拍板才启用）：S1 直写；S2 speech_to_text 7.5.0；S3 expo-speech-recognition（bare 需 expo modules；原主流库已弃更）；S4 plus.speech 模块（绑三方 SDK、manifest 勾选、云打包）或原生插件。

---

## 6. AF-9 核验：系统强制浅色 vs 应用内深色档

**结论：无阻断，可收口为「实现规范 + 真机矩阵保留项」**。查证日期 2026-11-22（官方 darktheme 指南、SpeechRecognizer/Settings.Secure 参考、Stack Overflow 汇总，见 §11）。

### 6.1 平台机制（官方）

- **三档的官方实现**：`AppCompatDelegate.setDefaultNightMode(MODE_NIGHT_NO / MODE_NIGHT_YES / MODE_NIGHT_FOLLOW_SYSTEM)`（API ≤30）；API 31+ 用 `UiModeManager#setApplicationNightMode`（官方：使启动屏同档）。AppCompat 1.1.0 起 setDefaultNightMode 自动 recreate 已启动 Activity——**「即时生效」免费获得**。
- **系统生效深浅的唯一检测通道**：运行时 `configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK`（`UI_MODE_NIGHT_YES/NO`）；系统切换（含省电触发深色、就寝模式等）以 uiMode 配置变更送达，Activity 默认 recreate，或声明 `android:configChanges="uiMode"` 后走 `onConfigurationChanged`。
- **Force Dark（系统把浅色应用强制变暗，Android 10+）**：官方机制方向与 AF-9 相反（系统强制**深**色 onto 浅色应用），但属同类「系统覆盖应用主题」问题：应用已用 DayNight/自备暗色主题时**不生效**；以 `android:forceDarkAllowed="false"` 显式关闭（本产品应关，避免与附录 B 令牌叠色）。

### 6.2 「系统强制浅色」场景枚举与实现路径

| 场景 | 机制层 | 应用应对（对齐需求「以系统实际生效配置为准」） |
| --- | --- | --- |
| 省电/就寝等触发的系统深浅切换 | uiMode 配置变更（官方通道） | **跟随档自动响应**；手动浅/深档**不随系统**是产品三档语义本身（aux-ui §2.1），非冲突 |
| 无障碍颜色反转/灰度/色彩校正 | **显示层变换**，叠加在合成层，不改主题 | 不对抗、不承诺覆盖（需求已明示）；探测性有限：〔核〕daltonizer 键为 Settings.Secure 公共常量、inversion 键为隐藏常量（字符串字面量可读）、**无官方变更监听**、OEM 自实现（如 Samsung）不可靠——不建议做探测依赖，仅在隐私/说明层面如实呈现 |
| OEM 超级省电等强制浅色 | 厂商行为，非平台文档 | **归真机矩阵**（与既有「国产 ROM 自启动/电池白名单」项并列）；原则：不承诺覆盖系统强制态 |

### 6.3 推荐实现规范（跨栈同构）

```
mode ∈ {light, dark, system}（持久化）
sysEffective = 实时读 uiMode 的 night 位（不缓存；onConfigurationChanged/重组时刷新）
effective = (mode == system) ? sysEffective : mode
UI 永远按 effective 渲染；显示层系统变换叠加其上，不拦截
```

栈映射：S1=`isSystemInDarkTheme()`+上述 API；S2=`ThemeMode`+`platformBrightness`；S3=Appearance/useColorScheme；S4=`plus.nativeUI.setUIStyle('light'/'dark'/'auto')`+`uni.onThemeChange`（〔核〕App 端 auto 需 Android 10+）。

---

## 7. min / target SDK 建议

| 项 | 建议 | 依据 |
| --- | --- | --- |
| **targetSdk** | **36**（Android 16） | 〔核〕Google Play 自 **2026-08-31** 起新应用/更新须 target 36+（本仓侧载分发不强制，但取生态基线防未来上架/工具链摩擦）；本机 AVD=API 36 与之一致；target 35 起 edge-to-edge 强制已计入各栈工作量 |
| **compileSdk** | 36；**若选 Flutter 则 37** | 〔核〕flutter_local_notifications v23 要求 compileSdk≥37（+AGP 9.1.1+/desugaring）；原生/其他栈 36 即可。间接证据（该插件要求）显示 Android 17/API 37 工具链已存在；target 36 现阶段充分，2027 Play 年度周期再升 |
| **minSdk** | **26**（Android 8.0） | 通知渠道 26+ 强制（AF-1 链路前提）；四栈全支持（Flutter 插件链核到的下限为 21；uni-app darkmode 跟随档需 29+，26 以下退化为浅色如实呈现）；2026 年国产存量中 <26 占比已极小（定性判断，未引第三方统计，**标注为估计**）。若用户想再收紧，29（系统深色起始版）是次优选 |

**明确声明（按派发要求）**：API 36 只是本机现有模拟器与当前 Play 基线，**不构成唯一兼容要求**；兼容底线由 minSdk 26 承担，测试矩阵应覆盖 26–36 区间的代表档位（真机/AVD），国产 ROM 真机项按既有登记归测试阶段。

---

## 8. 既有 JS 资产复用度专项（如实评估，双向不偏袒）

评估纪律（engineering.md）：迁移必须有具体问题和收益，不为偏好换框架，也不为资产绑死选型。

| 栈 | 复用度 | 具体路径与代价 |
| --- | --- | --- |
| S3 RN | **直接复用（~100% L1/规则族）** | Metro 直接 import；`ai.js` 换 fetch 实现；storage-runtime 4 IO 换 AsyncStorage/MMKV；node:test→Jest 机械迁移。**收益真实**：7.4k 行业务规则+规则解析族零改写 |
| S4 经典 uni-app | **直接复用（同上）** | `globalThis.wx = uni` 桥（存档方案已验证）+ 4 IO 适配；`ai.js` 的 uploadFile 近乎照搬。但注意：AD-002 后 **35 页中 27 页易迁的论据已失效**（页面不再是迁移目标），uni 线的复用价值同样收敛到 utils 层——「既有资产栈」的优势比存档时代缩小 |
| S2 Flutter | **不可直接复用** | 两条路：(a) flutter_js 嵌 QuickJS（〔核〕0.8.7，FFI 同步调用、无 ESM/Node 兼容表述、上传者未验证）——L1 需打包成单文件注入、4 IO 经 Dart 桥注入、**测试链断裂**（node:test 不可跑）；(b) 移植 Dart。两条路都不免费 |
| S1 原生 | **不可直接复用** | (a) 移植 Kotlin：规模有界（7416 行纯函数、零 IO、355 导出），**58 个测试文件（1051 断言）作为可执行规格与金样本护栏**（CI 中以 Node 跑金样本对照移植输出），属一次性成本；(b) 嵌 QuickJS 运行时属非主流路径，长期维护面更差，不推荐 |
| uni-app x | **零（App 端无 JS 引擎，〔核〕）** | L1 须重写为 UTS——若选此线，「既有资产栈」名义与实质同时落空 |

**本席判断**：JS 资产的真实价值=**权威业务规则的机器可读副本+回归护栏**，这一价值在任何栈都成立（S1/S2 借测试文件对照移植，S3/S4 直接续用）。它足以让 S3/S4 成为可拍板备选，**不足以**单独压过平台集成密度与维护面的劣势（§9）。

---

## 9. 推荐与备选（供拍板，非已选）

### 推荐 A：原生 Kotlin + Jetpack Compose

- **理由链**：首期 AC 密集压在平台集成上（语音/精确提醒/强停边界/edge-to-edge/AF-9/深色三档），原生零中间层；Android 独占范围（iOS 明确不先做）使跨平台收益停留在推测层；AF-2 国内域名 SSE+tool_calls 首切片联调、国产 ROM 真机矩阵等已知风险项在此栈排障面最浅；深色三档与 AF-9 的官方 API 与产品需求逐字对齐。
- **代价**：① Kotlin/Compose 对既有 JS 背景是全新语言栈（开发由本团承担，长期自维护需用户接受学习曲线）；② L1+规则族约 8.9k 行业务逻辑需移植（以 58 个测试文件为护栏的一次性成本，规模有界）。
- **适用前提**：用户接受「首期纯 Android、业务规则经一次移植换取长期平台直控」，且不把「自己用 JS 改代码」列为近期硬需求。

### 备选 B：Flutter

- **理由**：若用户把「后续 iOS 复用同一套 UI」看得较重，或偏好 Dart 单代码库与 Material 表达力；插件链现状健康（record/flutter_local_notifications/workmanager/speech_to_text 全活跃）。
- **代价**：关键能力全经插件链（现状低风险≠无风险，工具链须追新：compileSdk 37/Flutter 3.44+）；JS 资产同样要移植 Dart 或经 QuickJS 嵌入（测试链断裂）；国产 ROM 深层行为（提醒强停/自启）叠一层引擎归因成本。
- **适用前提**：iOS 前景明确或 Dart 偏好；接受资产移植成本与插件依赖。

### 备选 C：React Native（New Architecture）

- **理由**：JS/TS 语言连续性最优，L1 与规则解析族 100% 直接复用；New Architecture 已默认且文档活跃（2026-10 更新）；对话 UI/网络/存储均成熟。
- **代价**：**语音与录音两个关键库在 RN 生态出现已核实的弃更**（voice→expo-speech-recognition、audio-recorder-player→nitro-sound 未核），notifee 两 年未发版（节奏未核）——生态churn 成本落在本产品最重的集成点上；edge-to-edge 细节与库兼容矩阵需选定后专项复核。
- **适用前提**：用户把「保留 JS 单语言与资产直接复用」排第一，并接受关键原生库的换代风险由自己长期承担。

### uni-app / uni-app x：不建议作为本期方案

- uni-app x 与资产复用动机直接冲突（App 端无 JS 引擎）；经典 uni-app 保住了资产复用，但**对话主界面+按住语音+精确提醒+edge-to-edge 恰好全部压在其最弱链路**（webview 渲染、plus 桥、DCloud 工具链锁定、SSE 未核），且「27 页易迁」论据随 AD-002 失效后，其相对 RN 的增量只剩工具链熟悉度。
- 保留价值：若未来重开「快速壳验证」类需求（非本期），经典线仍是最低成本路径；此结论登记供 AD 参考。

---

## 10. 待用户拍板问题（刻意收敛为 2 项）

1. **客户端技术栈四选一**（AD-004 预定动作）：推荐 A 原生 Kotlin+Compose；备选 B Flutter / C React Native（uni-app·x 不建议，理由 §9）。随栈连带接受 §9 对应代价行。
2. **ASR 引擎三选一**（AD-011④ 预定动作）：推荐**云端 MiniMax `speech_to_text`（asr-1.0，同一把 key）**；备选系统 SpeechRecognizer / 混合（§5.3 各自代价）。产品口径「依赖密钥+网络」在任何选项下都不放宽。

自答不问项（已按证据定建议值，如用户无异议按此执行）：minSdk 26 / targetSdk 36（§7）；AF-9 收口为实现规范+真机矩阵项（§6）；L1 资产处置随栈走（§8）；ASR 引擎接口留后备位不实现（§5.3）。

---

## 11. 查证来源汇总与未核项

### 11.1 本次查证来源（除标注外均为 2026-11-22 核对）

**官方/一手**：[MiniMax Speech-to-Text API Reference](https://platform.minimax.io/docs/api-reference/speech-to-text) · [MiniMax Speech-to-Text Guide](https://platform.minimax.io/docs/guides/speech-to-text) · [MiniMax Pricing](https://platform.minimax.io/docs/pricing)（国际站；国内站 SPA 未核，沿用查证稿口径）· [SpeechRecognizer 参考（官方中国镜像）](https://developer.android.google.cn/reference/android/speech/SpeechRecognizer) · [Dark theme 指南（官方中国镜像）](https://developer.android.google.cn/develop/ui/views/theming/darktheme) · [Play target API 要求](https://developer.android.com/google/play/requirements/target-sdk) · [Flutter default SystemUiMode edge-to-edge breaking change](https://docs.flutter.dev/release/breaking-changes/default-systemuimode-edge-to-edge) · [React Native New Architecture](https://reactnative.dev/docs/the-new-architecture/landing-page) · [uni-app x 官方文档](https://doc.dcloud.net.cn/uni-app-x) · [uni-app DarkMode 文档](https://uniapp.dcloud.net.cn/tutorial/darkmode) · [uni-app 录音管理文档](https://uniapp.dcloud.net.cn/api/media/record-manager) · [uni-app App 端 Speech 模块](https://uniapp.dcloud.net.cn/tutorial/app-speech.html)。

**包管理仓库**：[pub.dev record](https://pub.dev/packages/record) 7.2.0 · [pub.dev speech_to_text](https://pub.dev/packages/speech_to_text) 7.5.0 · [pub.dev flutter_local_notifications](https://pub.dev/packages/flutter_local_notifications) 23.0.3 · [pub.dev workmanager](https://pub.dev/packages/workmanager) 0.10.10 · [pub.dev flutter_js](https://pub.dev/packages/flutter_js) 0.8.7 · [npm @react-native-voice/voice](https://www.npmjs.com/package/@react-native-voice/voice) 3.2.4（弃更公告）· [npm react-native-audio-recorder-player](https://www.npmjs.com/package/react-native-audio-recorder-player) 4.5.0（弃更公告）· [npm @notifee/react-native](https://www.npmjs.com/package/@notifee/react-native) 9.1.8。

**云 ASR 并列项**：[讯飞语音听写 WebAPI](https://www.xfyun.cn/doc/asr/voicedictation/API.html) · [阿里云 paraformer-realtime-v2（含计费）](https://help.aliyun.com/zh/model-studio/paraformer-realtime-v2) · [腾讯云一句话识别](https://cloud.tencent.com/document/product/1093/35646) + [签名方法 v3](https://cloud.tencent.com/document/product/1093/35641) + [计费概述](https://cloud.tencent.com/document/product/1093/35686)。

**社区佐证**（仅辅助）：[Stack Overflow：颜色反转检测](https://stackoverflow.com/questions/44032468/get-enable-disable-status-and-of-accessibility-colour-inversion-mode)。

**本仓实点**：`ai.js`（ASR 端点/模型/实测口径）、L1 五件套导出计数（355）与宿主依赖零引用复核、storage-runtime 4 IO、58 个 node:test 文件计数。

### 11.2 未核项（如实清单，不阻塞拍板）

1. MiniMax **国内站** ASR 文档原文与国内计价（SPA；但国内域名端点已由本仓 `ai.js` 实测背书，风险低）。
2. RN 侧：notifee 当前维护节奏；react-native-nitro-sound（弃更继任库）成色；RN 0.81+ Android 15 edge-to-edge 默认行为细节（WebSearch 配额 12-02 重置后可补核）。
3. uni-app App 端 SSE 流式响应能力（plus.net/插件路径）。
4. OEM 强制浅色（超级省电等）与自启动/电池白名单行为（真机矩阵，沿既有登记）。
5. Android 17/API 37 官方时间线（仅间接证据：flutter_local_notifications 要求 compileSdk 37）。
6. 国产存量 <API 26 占比数字（§7 定性判断，未引第三方统计）。
7. 全部性能结论（本阶段不启动模拟器；AVD API 36 首切片实测归开发阶段首个垂直切片，与 AF-2 联调同批）。

---

## 变更记录

| 版本 | 日期 | 说明 |
| --- | --- | --- |
| 2026-11-22-1 | 2026-11-22 | 首版：四栈×十维对比、ASR 三方案（含 MiniMax ASR 决定性查证与三家云 ASR 并列）、AF-9 核验与实现规范、min/target SDK 建议、JS 资产专项、推荐+两备选、2 项待拍板问题、查证来源与未核项清单 |
