# 批 5 安全/隐私审查 · review-security-b5（守得严）

> 席位：fused-android-team 安全审查员「守得严」（通用代理承载，简报与纪律原样）。
> 审查对象：批 5 全部变更（冻结基线 = commit `61a5ec0` + 未提交工作树；含并行实例 client-voice-b5 与 client-storage-b5 的全部改动）。
> 方法：独立审查（未读其他审查席报告）；业务源码只读未改；证据均 file:line；插件行为下钻到 pub-cache 源码核验。
> 依据：agent-chat.md §2.5/§6、overview.md OV-7、development-plan.md §3 C-2 / §1.2、AD-013。
> 日期：2026-11-23。变更集：12 个修改文件 + 15 个新文件（`git status --short` 于基线 `a72cdf9` 工作树）。

---

## 一、结论速览

| 审查面 | 结论 |
| --- | --- |
| 1 声学出网面 | **通过**。唯一端点、四字段 multipart、无临时文件、无日志/导出泄漏 |
| 2 Key 处理 | **通过**。所有入口无 key 零请求；key 只进 Bearer 头，不出现在异常/文案/日志 |
| 3 音频生命周期 | **通过（附 F-2 观察项）**。内存流采集核验到插件源码；缓冲即取即清 |
| 4 MainActivity MethodChannel | **通过**。进程内管道无外部可达面；intent 固定 action/URI；不读参数 |
| 5 RECORD_AUDIO 权限流 | **通过（附 F-3 体验级观察项）**。拒绝后置灰且底层调用不可达 |
| 6 exportBackup / clearAll | **通过**。12 键不变、密钥不入导出；清空含密钥槽位、文案一致 |
| 7 pubspec 零改动 | **通过**。`git diff pubspec.yaml pubspec.lock` 为空 |

**发现合计 3 条，全部 P3，无 P0/P1，无阻塞项。**

---

## 二、审查面逐项核验

### 1. 声学出网面 —— 通过

| 项 | 证据 | 结论 |
| --- | --- | --- |
| 唯一端点 | `cc_helper_app/lib/ai/dio_asr_client.dart:42`（`kAsrBaseUrl = 'https://api.minimaxi.com/v1'`）+ `:132`（唯一拼接点 `'$baseUrl/speech_to_text'`） | 全链路音频只上送 `api.minimaxi.com`；无第二域名、无运行时可配置 URL（`baseUrl` 为构造参数，仅测试注入覆盖） |
| multipart 无多余字段 | `dio_asr_client.dart:118-126` | 仅 `file`（二进制）+ `model=asr-1.0` + `language=zh` + `response_format=json`，与 C-2 冻结契约逐字段一致；`filename: 'voice.${req.format}'`（`:121`）中 `format` 由调用方硬编码 `'aac'`（`lib/chat/voice_input.dart:251`），非用户输入 → 无 multipart 文件名注入面 |
| 音频不落盘 | `lib/ai/voice_recorder.dart:145-156`（`startStream` + `stream.listen(_buffer.add)` 进 `BytesBuilder`）；插件源码核验：record_android 2.3.0（record 7.2.0 的实际平台实现）流式路径 = `MethodCallHandlerImpl.kt:53` `startRecordingToStream` → `PcmReader.kt`（AudioRecord 读内存 buffer）→ MediaCodec 编码 → EventChannel 回传；文件写入（`MediaCaptureEngine.kt:91 setOutputFile`）只在 `startRecordingToFile` 路径，本仓未用 | 「只在本机内存不落盘」在 Dart 侧与插件侧双重成立 |
| 不进日志 | `grep debugPrint/print lib/` 全域仅 2 处：`lib/bootstrap.dart:125`（降级模块名）、`lib/storage/storage_service.dart:53`（storageTrace，调用点仅打对象 ID 与集合长度 `:559/:600/:622/:795/:925`） | 新增语音代码零 print/debugPrint；`RecordVoiceRecorder.adjustedConfig`（`voice_recorder.dart:75`）只记录不打印；DioAsrClient 构造未挂 LogInterceptor |
| 不进导出/备份 | 导出体 = `coreExportPayload()`（`lib/core_logic/core/core.dart:1213-1230`，固定 11 键）+ `todo`（`storage_service.dart:974-979`）；无音频/识别文本字段 | 识别文本只进内存 `ChatState.draft`（`lib/chat/chat_controller.dart:271-274`，纯 `copyWith`，无落库调用）；用户发送前不触任何持久化 |
| 识别文本只回填 | `voice_input.dart:280-282`（成功只 `_emit` + `onRecognized?.call(text)`）；`lib/chat/widgets/chat_composer.dart:260-275`（`_onVoiceRecognized` 只写输入框 controller + 回报内存草稿） | 与 §2.5「识别产物为文本、填入输入框流转」一致 |

附注（非缺陷）：域名差异 `api.minimaxi.com`（冻结契约）vs 官方文档现用 `api.minimax.cn` 已在 DELIVERY-voice.md §四登记为未决项 #2，两域均为 MiniMax 官方域，出网面无扩大，本席不另立缺陷。

### 2. Key 处理 —— 通过

| 项 | 证据 | 结论 |
| --- | --- | --- |
| 无 key 不发请求（底层） | `dio_asr_client.dart:104-108`（`recognize` 首查 `keyProvider()`，null/空/纯空白 → 抛 `NoKey`，在任何网络构造之前） | DoD 98 在**客户端层**成立；单测锁定 `test/ai/dio_asr_client_test.dart:76-83`（`adapter.callCount == 0`） |
| 无 key 不发请求（UI 入口） | `lib/chat/composer_rules.dart`（`resolveVoiceBlock`：`AgentAvailability.noKey` → 置灰）+ `chat_composer.dart:203`（`_onVoiceDown` 首行 `if (_voiceBlock != VoiceBlockReason.none) return;`）+ `:451`（置灰时 `onPointerDown` 传 null，双保险） | 置灰态按下不产生任何 `press()` 调用 → 不会碰麦克风、不会构造请求。`noKey` 判定源自 `connectivityProvider`（`chat_page.dart:144`）与 LLM 同一状态机，无第二口径 |
| 断网入口 | `resolveVoiceBlock`：`offline` → 置灰；若识别在途断网，dio 抛 `connectionError` → `mapAsrDioError`（`dio_asr_client.dart:219-221`）→ `Network` → 如实提示 | DoD 98 只约束无 key；断网发不起请求、失败如实，口径正确 |
| key 不进异常/文案 | `AsrError` 全部子类不携带 message（`lib/ai/asr_client.dart` 冻结契约，本批未改）；`lib/chat/prompts.dart`（`voiceFailureCopy`）只输出固定中文文案，不回显上游报文/trace_id/key；`DioException` 在 `dio_asr_client.dart:148-150` 被捕获并**降维成枚举**，原始异常（可能含 URL/响应体）不外溢 | key 唯一去向是 `dio_asr_client.dart:135` 的 `'Authorization': 'Bearer $key'` 请求头 |
| Bearer 构造 | `dio_asr_client.dart:135` | 标准拼接；key 来自 `keyStore.currentKey`（`chat_controller.dart` 的 `asrClientProvider`，与 LLM 同 key，AD-013 口径）；key 含非法头字符时 dio 层抛错归 `Unknown`，无头注入面 |

### 3. 音频生命周期 —— 通过（附 F-2）

- **60s 截断后缓冲释放**：`stop()` 用 `_buffer.takeBytes()`（`voice_recorder.dart:173`，取出即清空 builder）；`cancel()` 用 `_buffer.clear()`（`:189`）；识别失败路径中音频为局部变量（`voice_input.dart:225-269`），失败 return 后随 GC 释放，无长期驻留字段。
- **离开页面**：`chat_composer.dart:154-159` dispose 先摘全局指针路由（`_detachGlobalPointer`）再 `_voice?.dispose()`；`voice_input.dart:301-310` dispose 取消计时器并丢弃在录音频、不再发状态变更。
- **手势中断**：pointercancel → `cancel()` 丢弃（`voice_input.dart:210-221`），不发识别请求、不回填。
- **退后台**：见发现 F-2。

### 4. MainActivity.kt MethodChannel —— 通过

| 项 | 核验 | 结论 |
| --- | --- | --- |
| 外部可达性 | `android/app/src/main/kotlin/com/cchelper/app/MainActivity.kt`（handler 注册于 `configureFlutterEngine`，走 `flutterEngine.dartExecutor.binaryMessenger`） | Flutter MethodChannel 是**进程内** Dart↔JVM 管道，外部应用无法向另一进程的 BinaryMessenger 投递 platform message；本应用单 Activity 单 engine，无 headless engine / engine group。**无外部调用面**。MainActivity `exported="true"` 仅因 launcher intent-filter（`AndroidManifest.xml` 既有，非本批改动），与 channel handler 无关 |
| intent 构造 | `MainActivity.kt`（`openAppDetailsSettings`：固定 `Settings.ACTION_APPLICATION_DETAILS_SETTINGS` + `Uri.fromParts("package", packageName, null)`） | action 为常量；URI 用 `Context.getPackageName()`（本应用包名），**不是** `call.arguments` 传入值 → 无动态注入 |
| 参数暴露 | handler 只比对 `call.method != METHOD_OPEN`，**不读取任何参数**；未知方法 `notImplemented` | 无参数面；异常 catch 后返回 false 不崩 |

通道契约两侧对齐：Dart 侧 `lib/chat/voice_permission.dart:18,24`（`cc_helper/app_settings` / `open` 无参）与 Kotlin 侧常量一致，且有 `test/chat/voice_permission_test.dart` 契约单测防漂移。

### 5. RECORD_AUDIO 权限流 —— 通过（附 F-3）

- **拒绝后置灰且底层不可达**：`press()` 被拒后置 `permissionDenied` 状态（`voice_input.dart:161-171`），`chat_composer.dart:249` 据此置 `_permissionDenied = true` → `resolveVoiceBlock` 返回 `permissionDenied` → 语音钮 `onPointerDown` 为 null（`:451`）且 `_onVoiceDown` 首行拦截（`:203`）→ `recorder.requestPermission()/start()` 均无路径触发。
- **申请前不碰麦克风**：`press()` 先 `hasPermission()`（只读），未授权才弹系统框（`voice_input.dart:157-159`）；被拒路径 `startCalls == 0` 有单测锁定（`test/chat/voice_input_test.dart:29-37`）。
- **权限弹窗期间松手**：每个 `await` 后复查 `_pressed`（`voice_input.dart:172,185-189`），不留悬空录音。
- 三态绕开的体验级评估见 F-3。

### 6. exportBackup / clearAll —— 通过

| 项 | 证据 | 结论 |
| --- | --- | --- |
| 导出严格 12 键 | `storage_service.dart:966-988`（串行化后的临界体）：`coreExportPayload()`（`core.dart:1213-1230` 固定 11 键：schemaVersion/exportedAt/threshold/notify/dnd/analytics/categories/items/weights/weightSettings/ledgerEntries）+ `payload['todo']` = **12 键**；`now` 参数只覆盖既有 `exportedAt` 键，不增键 | 与 L1 金样本导出语义一致（`test/l1_golden` 三例绿）；**OV-7：密钥文件不入导出**——payload 无任何密钥字段，密钥存储键 `shelf-life-manager-v1_aikey` 与导出内容零交集 |
| 密钥不入系统备份 | `android/app/src/main/res/xml/backup_rules.xml` 与 `data_extraction_rules.xml`：cloud-backup + device-transfer 双通道排除 `app_flutter/shelf-life-manager-v1_ai_key.json`（批 3 修正后的真实文件名） | 本批未动这两个文件（`git status` 无 android/ xml 改动），口径延续 |
| clearAll 含密钥 | `storage_service.dart:838-842`：删除槽位 `['main','prefs','aiKey','todo','corrupted']`，其中 `'shelf-life-manager-v1_aikey'` 为密钥键 → 清空**删除密钥文件** | 与需求「清空全部含密钥」一致；设置页文案「含四模块数据、密钥与临时态」（`lib/settings/settings_page.dart:767-769`）如实 |
| 串行化不引入新暴露 | `queue.dart:81-120`（Zone 判定的逃生口收紧）+ `storage_service.dart:821-829/:966-970`（导出/清空临界体入既有队列） | 纯时序修复，无新原语（X5）；clearAll 的 undo journal 会把 aiKey 明文短暂读入内存用于失败回滚（`:845-861`）——既有金样本机制，不落盘不进日志，非缺陷 |

### 7. pubspec 零改动 —— 通过

`git diff -- cc_helper_app/pubspec.yaml cc_helper_app/pubspec.lock` 输出为空；`record 7.2.0` 与 `dio` 均为既有依赖。交付文档「零新依赖」声明属实。

---

## 三、发现清单

### F-1（P3 · 代码卫生，条件升级项）识别请求在途时组件销毁，`onRecognized` 回调越过生命周期守卫

- **严重度**：P3（当前触发面接近零；若后续把对话页改为可销毁路由则升 P2）
- **证据**：
  - `cc_helper_app/lib/chat/voice_input.dart:282`——`_recognize()` 成功路径直接 `onRecognized?.call(text)`，未检查 `_disposed`（对比同文件 `:291-296` 的 `_emit` 有 `_disposed` 守卫；`:313-320` 的 `_discard` 在 phase 非 recording 时直接返回 → **识别在途（recognizing）时 dispose 不会中止在途请求，也无法阻止回调**）。
  - `cc_helper_app/lib/chat/widgets/chat_composer.dart:260-275`——`_onVoiceRecognized` 无 `mounted` 检查：对已 dispose 的 `TextEditingController` 赋值（`:154` dispose 先于 `:159` `_voice?.dispose()`）+ `setState`（`:268`）→ debug 断言崩溃、release 行为未定义。
- **触发面评估**：`CcHelperApp` 的 `home: ChatPage()` + 命名路由 push（`lib/app.dart:61,63-66`）→ Navigator 保活栈底，页内导航（设置页/数据中心）**不会** dispose ChatComposer；实际销毁只剩 app 退出（isolate 同亡，回调不执行）。故当前版本触发面接近零，非阻塞。
- **建议**：`voice_input.dart` 在 `:282` 前加 `if (_disposed) return;`；`_onVoiceRecognized` 加 `if (!mounted) return;`。两行守卫，随批 6/任意批次顺手修。

### F-2（P3 · 观察项）退后台无显式 AppLifecycleState 收尾，录音终止依赖框架隐式行为 + 60s 兜底

- **严重度**：P3（隐私影响有界：松手前音频不上送、只在内存；最坏 60s 本机采集）
- **证据**：`lib/chat/voice_input.dart` 与 `chat_composer.dart` 均无 `WidgetsBindingObserver`/`didChangeAppLifecycleState`；按住录音中切后台时，录音停止依赖 Android View 系统 cancel 事件 → Flutter `PointerCancelEvent` → 全局路由 `chat_composer.dart:246-253`（`_onGlobalPointer` 的 cancel 分支）→ 丢弃。该链路是框架行为而非显式契约；若个别 ROM/分屏场景 cancel 未派发，录音持续至 60s 计时自动收尾（`voice_input.dart:286-288`）——期间系统麦克风指示符常亮，但音频仍只在内存，`release()` 前无任何上送。
- **建议**：批 8 真机矩阵走查加一条「按住录音中切后台/来电 → 麦克风指示符立即熄灭、无识别请求」；如个别机型不达标，再补 `AppLifecycleState` 监听显式 `cancel()`。

### F-3（P3 · 体验级）权限被拒的会话粘性：系统设置授权返回后语音仍置灰，需冷启动恢复

- **严重度**：P3（无安全后果——是「过严」而非「过松」；置灰期间底层零调用）
- **证据**：`chat_composer.dart:249`（`if (voice.state.permissionDenied) _permissionDenied = true;` 单向置位，会话内无复位路径）→ `resolveVoiceBlock` 持续返回 `permissionDenied` → `chat_composer.dart:203` 直接 return，不再调 `hasPermission()` 复核。用户按引导（`voiceBlockedPermission` 文案 + 跳系统详情页）开启麦克风返回 app 后，语音钮仍置灰直到重启应用。
- **评估**：这是 record 7.2.0 `hasPermission` 不区分「从未询问/已拒绝」约束下的自保实现（DELIVERY-voice.md §二.2 已声明），避免误弹框的代价是授权确认闭环断在「返回 app」这一步，与 CHAT-AC-27「就地引导开启」的意图有落差。
- **建议**：低成本修法——`AppLifecycleState.resumed` 时重置 `_permissionDenied = false`（record 的 `hasPermission` 会如实反映新授权态，未授权则下次按下重新弹框/引导，行为幂等）；或提示文案加「开启后返回应用重试」。可与 F-2 同一 observer 一并处理。

---

## 四、阻塞项清单

**无。** 三个发现均为 P3：F-1 当前不可达、F-2/F-3 为有界体验/观察项，均不构成批 5 交付的隐私或安全阻断。

## 五、总体意见

**批 5 变更通过安全/隐私审查。** 核心红线全部核验成立：无 key 零请求（客户端层 + UI 入口双层）、音频仅上送冻结契约端点且全链路不落盘（下钻插件源码证实流式为内存路径）、识别文本只回填不落库不进导出、密钥只进 Bearer 头且被排除在导出/系统备份/清空语义之外口径一致、MethodChannel 无外部可达面且无参数注入、pubspec 零改动属实。新增代码注释与实现行为一致，未见「注释声称不落盘、实现偷偷写文件」类言行不一。三个 P3 建议随后续批次顺手收口，其中 F-2/F-3 的验证动作并入批 8 真机矩阵即可。

> 审查过程零写入业务源码；本报告为本席唯一产出文件。
