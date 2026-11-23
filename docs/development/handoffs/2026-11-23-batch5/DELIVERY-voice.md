# 批 5 交付 · client-voice-b5（语音输入全链）

> 角色：fused-android-client / 实例任务名 **client-voice-b5**（2026-11-23）。
> 工程根：`/Users/LXH/claude/CC-Helper-Android/cc_helper_app/`；基线 `61a5ec0`（批 4 收口）。
> 计划依据：development-plan §3 C-2/C-3 + §4 批 5；需求依据：agent-chat §2.2/§2.5 +
> CHAT-AC-22~34、agent-tools §8 + TOOL-AC-06。
> ⚠️ 本批与 **client-storage-b5**（`lib/storage/` + `lib/settings/`）并行 → 文件域不相交。

---

## 一、交付范围（文件清单）

### 新增（lib/）

| 文件 | 职责 | 对应契约 |
| --- | --- | --- |
| `lib/ai/dio_asr_client.dart` | **C-2 的实装**：dio multipart 上传 + **十条错误分类全枚举**映射 | C-2 |
| `lib/ai/voice_recorder.dart` | 录音采集口（接口在前）+ `record 7.2.0` 实装（aac 流式、**只在本机内存**） | §4 批 5 / AD-012 ⑫ |
| `lib/chat/voice_input.dart` | 「按住说话」**流程控制器**（按下/松手/60s 计时/权限/识别/失败口径），时钟可注入 | CHAT-AC-22/27/28/30 |
| `lib/chat/voice_permission.dart` | 「去系统设置开启麦克风」跳转口（跳不动就说跳不动） | CHAT-AC-27 |

### 改（android/ · **主理人 2026-11-23 追授权**）

| 文件 | 改动 |
| --- | --- |
| `android/app/src/main/kotlin/com/cchelper/app/MainActivity.kt` | **唯一**新增：MethodChannel handler（通道 `cc_helper/app_settings` / 方法 `open`）→ `Settings.ACTION_APPLICATION_DETAILS_SETTINGS` + `package:` URI 打开**本应用详情页**；跳不动如实返回 `false` |

> ⚠️ 追授权原文：「`android/` 侧最小 handler 落地（我原简报可写清单漏列，非你失误）…只加这一个最小 handler；
> 不动 Manifest（RECORD_AUDIO 批 0 已声明——落地前先核一眼，若缺失再回传）、不动其他 Kotlin/Gradle 配置」。
> **落地前核对**：`android/app/src/main/AndroidManifest.xml:24` 已有
> `<uses-permission android:name="android.permission.RECORD_AUDIO" />` → **不缺，未回传**。
> **未动**：Manifest、`build.gradle.kts`、`settings.gradle.kts`、其他 Kotlin 文件。

### 改（lib/chat/）

| 文件 | 改动 |
| --- | --- |
| `lib/chat/composer_rules.dart` | 增 `DraftOrigin`（草稿来源）/ `VoiceBlockReason`（置灰原因）/ `resolveDraftOrigin`（四规则转移）/ `resolveVoiceBlock`（四因合一）；`evaluateComposer` **签名不变** |
| `lib/chat/prompts.dart` | 增语音文案（置灰四因 / 录音态 / 失败四分类）+ `ChatCopy.voiceFailureCopy(AsrError)` |
| `lib/chat/widgets/chat_composer.dart` | 语音钮**接真实链路**（按住录音 → 松手识别 → 回填）、互斥置灰、提示行、权限引导；`onSend`/`onDraftChanged` 增带 `DraftOrigin` |
| `lib/chat/chat_controller.dart` | 增 `asrClientProvider` / `voiceRecorderProvider`（对齐 `llmClientProvider` 现有模式；**根层 override** 纪律） |
| `lib/chat/chat_page.dart` | 接线：`voiceAvailability: availability`；发送按 `origin` 传 `RecordSource.voice/manual` |

### 新增（test/）

`test/ai/dio_asr_client_test.dart`（29）、`test/ai/voice_recorder_test.dart`（7）、
`test/chat/composer_rules_test.dart`（改，21）、`test/chat/voice_input_test.dart`（23）、
`test/chat/voice_composer_widget_test.dart`（25）、`test/chat/voice_permission_test.dart`（5，
**通道契约单测**，见 §三）、`test/chat/voice_fakes.dart`（替身，非测试文件）。

### 未触碰（禁区复核）

`lib/storage/`、`lib/settings/`、`lib/data_center/`、`lib/theme/`、`lib/tokens/`、
`lib/core_logic/`、`lib/agent/`、`pubspec.yaml/lock`、AVD/模拟器、git 提交。
⚠️ `android/` 仅按**追授权**改了一个 Kotlin 文件（MainActivity.kt），**未动** Manifest / Gradle。
⚠️ `lib/settings/settings_page.dart`、`lib/settings/settings_widgets.dart`、
`lib/storage/queue.dart`、`lib/storage/storage_service.dart` 的改动来自**并行实例 client-storage-b5**
（工作树可见），本席**未回滚、未覆盖**。
⚠️ `pubspec` 未动：`record 7.2.0` 已在依赖；`dio` 已在依赖 → 本批**零新依赖**。

---

## 二、关键决定（本席自定口径，均写进代码注释）

### 1. 手势中断处置（简报 §二.2 授权自定）

| 情形 | 处置 | 理由 |
| --- | --- | --- |
| **松手**（pointer up） | 停止录音 → 送识别 → **只回填输入框** | AD-011 ② |
| **滑出按钮后松手** | **照常收尾并识别**（**不取消**） | 原型 2026-11-22-2 无「滑出取消」语义、需求未定义；不擅自发明手势。⚠️ 为此在按下时注册**全局指针路由**（`GestureBinding.pointerRouter`）——否则滑出后 Flutter 不再把 up 投递给控件 → 录音会悬空到 60s 上限 |
| **pointercancel**（系统手势打断） | **丢弃本次录音**，不发识别请求、不入流、不落库，只提示「已取消这次录音」 | 中断不是「用户要的结果」，不得当成识别失败 |
| **组件销毁时仍在录音** | 丢弃录音（`dispose` 内**不发状态变更**，避免 dispose 后 notify） | 不留悬空录音 |

### 2. 权限三态（`record` 插件的能力边界）

`record 7.2.0` 的 `hasPermission(request:)` **不区分**「从未询问」与「已拒绝」
（两者都返回 false）→ 上层用三态表达：

- `unknown`（默认）→ 语音钮**可用** → 首次按下时弹系统权限框（CHAT-AC-27 的路径）；
- `granted` → 可用；
- `denied`（**本会话内明确被拒**）→ **置灰 + 就地引导**去系统设置开启；
  文本输入不受影响。

→ 因此**不做「启动即预读权限」**：预读到 false 无法区分两种情形，若据此置灰，
CHAT-AC-27 的「首次使用弹系统框 → 拒绝 → 就地引导」路径将永远走不到。

### 3. 置灰四因与优先级

`resolveVoiceBlock(availability, origin, permissionDenied)` →
**能力不可用（noKey/offline）> 权限被拒 > 手打互斥**。

- 前两者是「用不了」，第三是「此刻不该用」；
- 权限项**可行动**（去系统设置开启）→ 排在手打互斥之前；
- `llmDegraded`（有 key + 网络可达但模型坏结构）→ 语音**保持可用**
  （依赖口径 = 「已配 key + 网络可用」，AD-011 ③；与 `ai/connectivity.dart`
  的 `voiceInputEnabled` 同口径）。

### 4. 草稿来源状态机（AD-012 ⑬ 四规则）

`resolveDraftOrigin(text, current)` 纯函数：

| 当前来源 | 文本变化 | 新来源 | 规则 |
| --- | --- | --- | --- |
| 任意 | 整段清空（含纯空白） | `none` | ③ 整段清空后按新发起通道重判 |
| `voice` | 任意非空改动 | `voice` | ④ 部分编辑不改标 |
| `none` / `handTyped` | 键入非空文本 | `handTyped` | ① 手打文本锁语音 |

- 语音识别回填 → `voice`（**覆盖**原语音稿，**非拼接**，规则②）；
- 「手打 / 语音稿」是**输入框运行时状态，不落库**（不进货架信封、不进导出）；
  实现上放在**输入框控件的 State** 里（草稿本身仍存在控制器的运行时 `ChatState.draft`，
  两者都**不落业务库**）。
- 草稿从设置页带回时**保守按手打处理**（不继承语音来源标记）——与原型
  `app.js` 的「详情页回对话的草稿不继承语音来源标记」同款。

### 5. 60s 自动收尾（AD-012 ⑫ / CHAT-AC-30）

- 上限常量 `kVoiceMaxDurationSec = 60`（`lib/ai/voice_recorder.dart`，**开发期可调**）；
- 到点**自动停录**（无需松手）→ 整段照常送识别 → 回填输入框，**不静默丢弃、不报错中断**；
- 客户端 60s ≪ 上游 500s → **不触达** `AsrError.tooLong`（C-2 注释同口径，已单测锁定）；
- 计时用**可注入的 `VoiceTimerFactory`**（默认真实 `Timer`；单测注入手动推进的假实现）
  → **计时入参原样透传 + 到点 fire 恰一次自动收尾**可精确断言，不引入 `fake_async`
  等额外依赖。
  ⚠️ **表述更正（review-testing-b5 · F6）**：此前写的「59.9s / 60s 边界可精确断言」
  **超出实际**——注入的假时钟**不推进真实时间**，那条用例断言的是「入参 59.9s 原样
  传给计时器且未到点不收尾」，**不是**真实 59.9s 时序边界；时序侧由「fire 恰一次 →
  自动收尾」用例承担。

### 6. 音频边界

- **流式采集**（`record` 的 `startStream` + `AudioEncoder.aacLc`）→ 音频**只在本机内存**，
  **不落盘**、不落业务库、不进导出、不进埋点（ai.js DoD 边界③的更严口径）；
- 采集参数：**aacLc / 单声道 16 kHz / 32 kbps / 采集源 `voiceRecognition`**
  （官方 ASR 文档建议「单声道 16 kHz」；`voiceRecognition` 是 Android 侧为语音识别调优的源）；
- 平台若调整参数（`setOnConfigChanged`）→ 记录在 `RecordVoiceRecorder.adjustedConfig`
  （**仅供设备走查核对**，不打印、不上报）。

### 7. 错误分类与文案（四分类 → 可读原因）

`AsrError` 十条分类 → `ChatCopy.voiceFailureCopy` → 中文文案；
**不回显上游报文**（不回显密钥 / trace_id / 原始报错），只给可读分类。
置灰原因另有一条**非颜色线索**文案（design-spec §2.6 ④ / V9）。

### 8. provider 纪律

- `asrClientProvider` / `voiceRecorderProvider` 与 `llmClientProvider` **同模式**
  （`Provider` + 根层 `overrideWithValue`）；测试均在**根层**覆盖（批 2 D-B3-03 实证）；
- **provider 失败不抛异常**（批 3 裁定 #6）：录音器平台句柄**懒创建**、
  授权读不到 = false、启动失败 = 抛「不可用」错误并由上层如实提示
  → 不会有「provider 抛异常 → Riverpod 3 自动重试」的坑。

---

## 三、测试结果（**真实执行**，非推断）

### 定向测试（本席范围）

```
flutter test test/chat test/ai   →  +185: All tests passed!
```

**数字口径（review-testing-b5 · F8 更正）**：HEAD 基线（`61a5ec0`）在 test/ai + test/chat 共
**70** 条（逐文件核对：10+8+8+2+2+19+8+7+3+3）→ 本席**新增 115 条**、既有 70 条
（`+185 = 115 新 + 70 既有`）。⚠️ 此前版本写的「新增 110 / 既有 62」两个数都对不上，已更正；
其后 C1/C2/F2 补强与 **D-B5-03** 回归又各增用例，数字按当次复跑同步更新。

| 文件 | 用例数 | 覆盖要点 |
| --- | --- | --- |
| `test/ai/dio_asr_client_test.dart` | **31** | 未配 key **零请求**（DoD 98）；空音频 / 超 50MB 本地拦截；端点 + 鉴权头 + multipart 字段（`file`/`model=asr-1.0`/`language=zh`/`response_format=json`）；`duration` 单位=秒；空文本 → `NoValidSpeech`；缺字段 → `BadResponse`；**base_resp 业务码通道**（1004/2049→Auth、1001/2066→Timeout、2160→Network、1008/2013→HttpOther 原值透传）；**HTTP 码通道**（401/403→Auth、413→PayloadTooLarge、400+时长线索→TooLong、429/500→HttpOther）；OpenAI 风格错误体；连接错误/超时/未知；**dio 异常分支补齐**（cancel→Network、sendTimeout→Timeout、badCertificate→Network）；HTTP 402/422 逐码 |
| `test/ai/voice_recorder_test.dart` | **7** | 采集参数（aac/16k/单声道/32k）；停止后取回字节（**只在内存**）；取消后**丢弃**（无残留）；授权读/申请（读不出来 = 未授权）；`isRecording` 生命周期；**60s 档位常量** |
| `test/chat/composer_rules_test.dart` | **22** | 原 8 条输入区校验保留 + **草稿来源转移表全枚举（3 来源 × 4 文本 = 12 组）** + **置灰判定 24 组（期望值**手写推导**、非镜像回显；见 §三.1）+ 两两优先级 6 对显式断言** + CHAT-AC-25/26/27/31/32 逐条 |
| `test/chat/voice_input_test.dart` | **28** | 权限流（未授权→申请→**被拒不碰麦克风、不发请求**）；麦克风启动失败如实提示；**60s 计时**：默认 60s / 59.9s 未到点仍在录 / 到点自动收尾并回填 / 不触达 500s 上限；成功只回填不自动发送；空文本与 0 字节 →「没听清」；**十个错误类逐类断言（如实提示 + 不回填）**；手势中断丢弃；**权限弹窗期间松手不留悬空录音**；**D-B5-01 生命周期守卫 2 例**；**D-B5-02 收尾重入闸 3 例** |
| `test/chat/chat_availability_source_test.dart` | **4** | **D-B5-03 回归**：会话内配 key 后首条发送走 LLM 路径；TC-B5-103 症状三联（失败标记 / 降级前缀 / offline）；noKey 冷启动零请求（DoD 98）；会话内清 key 后不再尝试 LLM（对称路径） |
| `test/chat/voice_permission_test.dart` | **5** | **通道契约单测**（Dart ↔ Kotlin 两侧防漂移）：通道名 `cc_helper/app_settings` + 方法 `open` + 无参；平台返回 `true` → 如实报「已跳转」；返回 `false` / 抛 `PlatformException` / **通道未实现** → **如实报「跳不动」**（不崩、不谎报） |
| `test/chat/voice_composer_widget_test.dart` | **26** | 界面层：手打置灰 + 清空恢复；语音稿在框仍可用 + **覆盖重录**；noKey/offline 置灰；按住→松手→回填（**不自动发送**）；**滑出按钮后松手仍正常收尾**；录音态提示条；**十个错误类 UI 反馈逐类**；权限拒绝 → 置灰 + **就地引导** + 跳不动给手动路径；**端到端**：识别→回填→编辑→发送 → **source=voice**（且**实际发送=编辑后文本**、出结果卡片）；整段清空→手打 → source=manual；整段清空→再语音 → source=voice；同一句语音+键盘各一次 → **两条都落库、来源分别 voice/manual**（CHAT-AC-29）；识别失败 → **无消息入流、无落库**；**TOOL-AC-06 语音路径复验**（一句话两笔只取第一笔）；**D-B5-01 控件级回归 1 例**（识别在途移除输入区 → 迟到结果不抛） |

> ⚠️ 既有测试 `test/chat/chat_widget_test.dart` 的 1 条断言按新行为**收紧**：
> 断网后输入区新增「网络不通，语音不可用」提示（CHAT-AC-26），原
> `find.textContaining('网络不通')` 会撞词 → 改为精确文案断言，并**增**一条
> 语音置灰断言。**非放宽断言**。

### 三.1 审查回流处置（fix-attempt-1 · 2026-11-23）

> 来源：`REVIEW-correct.md`（C1/C2/C4）、`REVIEW-security.md`（F-1）、`REVIEW-testing.md`（F1/F2/F5/F6/F7/F8/F9）。
> 裁定：**C1 必修、C2 同批修、C4 顺手修**；C3/C5/C6/C7 与 settings/storage 域**不动**（登记）。

| 缺陷 | 级别 | 处置 | 修法（落点） | 回归证据（**真实执行**） |
| --- | --- | --- | --- | --- |
| **C1 / D-B5-01** 识别在途销毁控件 → `onRecognized` 无守卫 → 写已释放 TextEditingController + setState after dispose（debug 必抛） | **P1 必修** | ✅ 已修（**双管 + 控件侧第三道**） | ① `voice_input.dart` `_recognize()` 成功分支回调前 `if (_disposed) return;`；② `dispose()` 内 `onRecognized = null`；③ `chat_composer.dart` `_onVoiceRecognized` 开头 `if (!mounted) return;` | `test/chat/voice_input_test.dart` **2 例**（控制器级：识别在途 dispose → 不触发回调）；`test/chat/voice_composer_widget_test.dart` **1 例**（控件级：识别在途移除输入区 → 迟到结果**不抛**）。**变异实证**：临时移除三处守卫 → **3 例红**（C1 组 2 红 + 控件级 1 红）；还原 → 全绿 |
| **C2 / D-B5-02** 60s 自动收尾 × 用户松手同拍 → `release()` 双重进入 → `stop()` 调两次 → 第二路空缓冲「没听清」覆盖成功回填 | **P2 同批修** | ✅ 已修 | `voice_input.dart` 增**同步重入闸** `bool _stopping`：`release()`/`cancel()` 通过相位守卫后**在任何 await 之前**置位（async 函数体在首个 await 前同步执行 → 同拍第二路必见闸门已置位）；`finally` 复位 | `test/chat/voice_input_test.dart` **3 例**（同拍只走一路：`stopCalls == 1` / `asr.callCount == 1`；连续两次 `release()` 只走一路；**成功回填不被「没听清」覆盖**）。**变异实证**：临时移除闸门 → **2 例红**（同拍 stop 两次 / 回填被覆盖）；还原 → 全绿 |
| **C4** `voice_permission.dart` 顶部注释仍称「Kotlin handler 未落」 | P3 顺手 | ✅ 已改 | 注释改为「handler 已落地（MainActivity.kt，批 5 追授权）」+「通道未实现的环境 → 跳不动 → 手动路径兜底」 | 注释与实现一致（analyze 0；注释类改动无运行时断言） |
| **F2（testing）** 互斥「24 组全枚举」是**镜像断言**；CHAT-AC-25 用例标题称测优先级但实参 `origin=none`（变异实证不红） | P2 必修 | ✅ 已补强 | `test/chat/composer_rules_test.dart`：① 删掉复刻实现决策树的 `expected()` 镜像辅助 → 改为**逐条手写**的 24 组期望表（每组标注依据的需求条款）；② 新增**两两优先级 6 对**显式断言；③ CHAT-AC-25/26 用例实参改 `origin=handTyped`（并叠加 `denied=true` 变体） | **变异实证**（M3b 优先级倒置：handTyped 提到最前）：补强后 **5 例红**（24 组期望表 / 两两优先级 / CHAT-AC-25 / CHAT-AC-26 / CHAT-AC-27）；**修复前该变异下 CHAT-AC-25 用例仍绿** → 判别力已补上；还原 → 全绿 |
| **F1（testing）** 识别在途销毁控件**无控件级用例**（审查席探针 M5 实证 `A TextEditingController was used after being disposed`） | P1（与 C1 同源） | ✅ 已补 | `test/chat/voice_composer_widget_test.dart` 增控件级用例：假 ASR 挂起（`Completer` 闸）→ `pumpWidget` 换树销毁 → 放行结果 → **不抛** | 用例绿（无守卫时该形态必红，与审查席探针同款） |
| **F5（testing）** 「十个错误分类都可达」是重言断言（纯 Dart 对象相等性） | P3 顺手 | ✅ 已删 | 删除该用例；**真实覆盖**在：ASR 映射用例（base_resp / HTTP 码 / dio 异常 / 本地拦截，逐一产出十类）+ `voice_input_test.dart`「十个错误类逐类断言」（每类逐条断言文案） | 删除后用例总数 181；十类覆盖不减 |
| **F6（testing）** 「59.9 秒未到点」用例实为**计时入参透传**断言，非时序边界 | P3 顺手 | ✅ 已改名 + 文档更正 | 用例改名「计时入参原样透传（59.9s 档位）→ 未到点不收尾」；交付文档 §二.5 的「59.9s/60s 边界可精确断言」改为「**计时入参原样透传 + 到点 fire 恰一次自动收尾**（注入假时钟，不推进真实时间）」 | 用例绿；文档不再超出实际 |
| **F7（testing）** dio `cancel` / `sendTimeout` / `badCertificate` 分支与 HTTP 402/422 无用例 | P3 顺手 | ✅ 已补 | `test/ai/dio_asr_client_test.dart` 增 3 例 dio 异常分支 + 402/422 逐码断言（`cancel→Network` 当前生产不可达，**先钉住映射**以备将来引入请求取消） | +4 例（31 条） |
| **F8（testing）** 交付文档用例计数与实测不符（写「新增 110 / 既有 62」） | P3 顺手 | ✅ 已更正 | §三 数字改为：HEAD 基线 **70**（逐文件核对）→ 现 **181** = 新增 **111** + 既有 **70** | 复跑 `flutter test test/ai test/chat` → 181，与文档一致 |
| **F9（testing）** 走查清单两处细粒度缺口（TOOL-AC-06 无**真语音**走查项；CHAT-AC-24 的语音链未单列） | P3 登记 | ✅ 已补进 §五.B | 走查清单新增第 15 项（真 key 场景顺带做 TOOL-AC-06）与第 16 项（语音稿→删除类语句仍走确认门） | 文档补记 |
| **D-B5-03** 会话内配 key 后首条发送**静默走规则路径**（双源可用性不同步） | **P1 必修** | ✅ 已修（fix-attempt-1） | **唯一真相源**化：`ChatState.availability` 副本**整个删除**（字段 + 构造参数 + `empty` 初值 + `copyWith` 参数 + 3 处回写点）；`send()` 改读 **live** `ref.read(connectivityProvider)`；UI（横幅 / 语音钮）本就 watch 同一 provider → 全域单一真相源 | `test/chat/chat_availability_source_test.dart` **4 例**：① 会话内配 key 后首条发送**走 LLM 路径**（mock 断言被调用）；② **TC-B5-103 症状三联**（失败标记 + 降级前缀 + offline）在控制器级复现；③ noKey 冷启动**零 LLM 请求**（DoD 98 不回归）+ 规则路径照旧出卡；④ 会话内清 key 后**不再尝试 LLM**（对称路径）。**变异实证**：把 `send()` 改回读 build 期快照（= 原根因）→ **3 例红**（配 key 后 callCount 0 / 消息 status done 非 failed / 清 key 后 callCount 1），不回归例仍绿；还原 → 全绿 |
| **C3 / C5 / C6 / C7**（correct 席）/ **F-2 / F-3**（security 席） | P3 | ⛔ **按裁定不动** | 分隔线闪失（settings 域）、queue Zone 残余注释、权限会话粘性、`didUpdateWidget` 来源不重算、退后台无显式收尾 —— **均登记不修**，本席未触碰 settings/storage 域 | — |

> **D-B5-03 修法选择理由（主理人要求说明）**：选「**全部改读 provider + 删除副本**」，
> 不选「build 内 `ref.listen` 单向同步」——
> ① **副本只有一个读者**（`send()`）与三个写者（`build()` / `_onLlmOutcome` / `Succeeded`），
>    删掉它**不损失任何能力**（UI 横幅与语音钮本来就 watch `connectivityProvider`）；
> ② `ref.listen` 方案仍保留**第二份状态**，只是让它「尽量同步」——仍存在
>    「同步回调尚未触发 vs 读值」的时序缝（本次缺陷正是**读旧值**类）；
> ③ `ChatState` 是**内部视图模型**（不在 C-1~C-8 冻结契约内），删字段不破坏契约面；
>    全仓检索确认：`ChatState.availability` **无任何其他读者**（lib 与 test 均无），
>    故删除是**零外溢**的最小侵入改法；
> ④ 保留 `connectivityProvider` 为**唯一真相源**后，会话内配 key / 清 key 的
>    **唯一**写入口（`reportKeyConfigured` / `reportKeyCleared`）即成为状态机的事实源，
>    与设置页的写入动作天然同源（D-B3-03 面）。

### 静态检查与守卫（**真实执行**）

| 项 | 结果 |
| --- | --- |
| `flutter analyze` | **No issues found!**（0 error / 0 warning / 0 info；含并行实例当前工作树） |
| `dart run tool/scan_bare_colors.dart` | **✅ 0 违规**（令牌只用 `lib/tokens/`，零裸色） |
| 全套测试 | **未跑**（按简报：本机重型任务串行，全套由主理人在集成点统一跑） |
| 模拟器 / AVD | **未启动**（按简报：设备走查交主理人/QA） |
| **Kotlin 编译 + 整包构建**（MainActivity handler + 缺陷修复后的 Dart 代码） | ✅ **已构建通过**（三次）：`flutter build apk --debug` → **EXIT=0**，产物 `build/app/outputs/flutter-apk/app-debug.apk`（首次 36.5s；**C1/C2/F2 修复后复跑 EXIT=0**；**D-B5-03 修复后复跑 EXIT=0**，50.5s）。⚠️ 构建日志里唯一的告警是 Flutter 3.50 的「workmanager_android 仍自带 KGP（Built-in Kotlin 迁移提示）」——**与本席改动无关**（既有插件），不阻断构建 |

---

## 四、补核①结论：MiniMax 国内站 ASR 文档原文与国内计价

> 补核项来源：development-plan §5 未核项① + §4 批 5「补核登记」。
> 核证方式：`WebFetch` / `WebSearch` 抓取 **platform.minimaxi.com**（已 302 → **platform.minimax.cn**）
> 的**服务端渲染 `.md` 原文**（`/docs/llms.txt` 索引 → `api-reference/speech-to-text.md`、
> `api-reference/errorcode.md`、`guides/speech-to-text.md`、`guides/pricing`）。

### 1. 文档可核性（**原未核项已解除**）

- 此前记录「国内站 platform.minimaxi.com 为客户端渲染 SPA，无法直接抽取原文」——
  **该限制已解除**：国内站现已 302 跳转到 `platform.minimax.cn`，并提供
  `/docs/llms.txt` 索引 + 每页 `.md` 原文 → **国内站 ASR 文档原文本次已核到**。

### 2. 端点与字段（与冻结契约 C-2 / ai.js 实测一致）

| 项 | 官方文档（国内站原文） | 本仓口径（C-2 冻结 + ai.js 实测） | 结论 |
| --- | --- | --- | --- |
| 方法与路径 | `POST /v1/speech_to_text` | 同 | ✅ 一致 |
| 域名 | `api.minimax.cn` | `api.minimaxi.com` | ⚠️ **域名差异**，见下 |
| Content-Type | `multipart/form-data` | 同 | ✅ |
| `model` | 必填，**枚举仅 `asr-1.0`** | `asr-1.0` | ✅ 一致（并佐证 ai.js 注释「传他模型返回 400」） |
| `file` | 必填，二进制 | 同 | ✅ |
| `response_format` | `json`/`verbose_json`/`srt`/`vtt` | `json` | ✅ |
| `language` | BCP-47，`zh` 受支持 | `zh` | ✅（**位置差异**：文档写在 **Header**，ai.js 实测放在 **formData** → 本批按冻结契约放 **formData**） |
| `stream` | 可选，本期不用 | 不用（按住-松手-整段回填） | ✅ |

**⚠️ 域名差异（需主理人裁定，本席按冻结契约实现）**：官方国内站文档现用
`api.minimax.cn`；本仓 C-2 冻结契约与 `miniprogram/utils/ai.js` **实测**用的是
`api.minimaxi.com`（LLM 侧批 1/2 真联调已跑通同一域名）。路径完全一致，仅主机名不同。
本批实现 = `kAsrBaseUrl = 'https://api.minimaxi.com/v1'`（**可配置参数**，
如需切到 `api.minimax.cn` 只需改该常量）。**不改冻结契约口径**。

### 3. 响应与错误通道（**两条都实现**）

- 官方文档：成功响应 `{text, duration, n_speakers?, segments?, trace_id}`，
  **`duration` 单位 = 秒**（与 C-2 的 `durationSec` 一致 ✅）；
  错误体为 OpenAI 风格 `{type, error:{type,message,http_code}, request_id}`，
  **HTTP 状态码即错误码**（401/400/402/413/422/429/500）。
- ai.js 实测：HTTP **200** 下用 **`base_resp.status_code`** 表达业务错误。
- → 本批**两条通道都认**：① `base_resp.status_code != 0` → 业务码映射；
  ② 顶层 `error` 对象 → HTTP 码映射。`base_resp` 官方文档未列（文档不完整），
  但实测存在 → 双通道是最稳的读法。

**上游业务码 → 本仓分类**（据官方错误码表）：

| 业务码 | 官方含义 | 归类 |
| --- | --- | --- |
| 1004 / 2049 | 未授权、Token 不匹配 / API Key 无效 | `Auth` |
| 1001 / 2066 | 请求超时 / 请求处理超时 | `Timeout` |
| 2160 | 语音识别服务暂时不可用 | `Network` |
| 1000 / 1002 / 1008 / 1024 / 1033 / 2013 / 2014 / 2022 / 2045~2047 / 2053 / 2064 / 2067~2069 等 | 系统错误 / 限流 / 余额不足 / 参数错误 / 模型权限 … | `HttpOther(原值)`（**原值透传**，便于排障） |

**HTTP 码 → 本仓分类**：401/403→`Auth`；413→`PayloadTooLarge`；
400→（仅当错误文案含时长/长度线索）`TooLong`，否则 `HttpOther(400)`；
402/422/429/5xx→`HttpOther(码)`。

### 4. 音频限制（与 C-2 注释一致）

| 项 | 官方 | 本仓 |
| --- | --- | --- |
| 格式 | wav/aiff/flac/alac(m4a)/mp3/**aac**/opus/ogg | **aac** ✅ |
| 时长 | ≤ **500 秒**（超限 HTTP 400） | 客户端 **60s 先行收尾** → 不触达 `tooLong` ✅ |
| 体积 | ≤ **50 MB**（超限 HTTP 413） | 本地先行拦截 `PayloadTooLarge`（零请求）+ 上游 413 同映射 ✅ |

### 5. 计价（**核实现值**）

| 站点 | 官方价格页 | 单价 |
| --- | --- | --- |
| **国内站** | platform.minimax.cn/docs/guides/pricing | **语音识别 Speech-to-Text：¥2.50 / 小时** |
| 国际站 | platform.minimax.io/docs/pricing | $0.38 / 小时 |

- 选型报告（tech-stack-comparison §5.2）原记「国际站 $0.38/h 已核、**国内站计价未核**」
  → **本次补核到国内站实价 ¥2.50/小时**；按 ≈7.1 汇率 $0.38 ≈ ¥2.70，
  **量级一致**（国内站略低）→ 选型报告的「成本量级可忽略」定性结论**成立**。
- 按本产品形态折算：**60s/次 ≈ ¥0.042/次**；日均 20 次 ≈ ¥0.83/天**。
- ⚠️ **口径不变**：仍为「依赖用户自配密钥 + 设备直连服务商」，**无自有后端**，
  DoD 98（未配 key 不发任何请求）**不变**；本批**不引入**任何计费/配额逻辑。

---

## 五、未决项与需设备走查清单

### A. 未决项（需主理人裁定 / 授权）

| # | 事项 | 现状 | 建议 |
| --- | --- | --- | --- |
| 1 | ~~「去系统设置开启麦克风」的 Kotlin handler~~ | ✅ **已关闭**（主理人 2026-11-23 追授权，本席已补）：`android/app/src/main/kotlin/com/cchelper/app/MainActivity.kt` 加**唯一** MethodChannel handler（`cc_helper/app_settings` / `open` → `ACTION_APPLICATION_DETAILS_SETTINGS` + `package:` URI）；Manifest 已核 RECORD_AUDIO 在位、Gradle 未动 | 剩余：**真机跳转真效**未验（编译已过：`flutter build apk --debug` EXIT=0）→ 设备走查第 5/14 项 |
| 2 | **国内站域名**（`api.minimaxi.com` vs `api.minimax.cn`） | 按 C-2 冻结契约 + ai.js 实测用 `api.minimaxi.com`（base URL 已是常量，可一处切换） | 建议保留冻结口径（LLM 侧同域名已真联调跑通），或统一在批 8 回归时一并核 |
| 3 | **滑出按钮的语义** | 本批口径 = **滑出不取消**（松手照常识别） | 若产品要「滑出取消」，需补原型 + 需求侧确认（**不可擅自发明手势语义**） |
| 4 | 录音上限 60s 为**需求档位值**（AD-012 ⑫） | 常量 `kVoiceMaxDurationSec = 60`，开发期可调 | 无需动作，登记可调 |
| 5 | `record` 的 `hasPermission` 无法区分「从未询问 / 已拒绝」 | 用三态（unknown/granted/denied）+ 首按弹框绕开 | 若要更准的「永久拒绝」判定，需另引 `permission_handler`（**新增依赖** → 须主理人授权，本批未加） |
| 6 | `ai/prompts.dart` 的旧界面文案常量（批 3 遗留） | 仍存在但界面已不引用 | 沿用批 3 登记，等授权清理 |
| 7 | 并行实例的**在途改动** | 一次 `flutter test` 曾因 client-storage-b5 **半写文件**瞬时编译失败（随即复跑绿） | 集成点串行跑全套时注意；本席**未回滚/未覆盖**其改动 |
| 8 | **审查登记但按裁定不修**的 P3：C3 反馈态分隔线闪失（settings 域）、C5 queue Zone 延迟回调残余注释、C6 权限会话粘性、C7 `didUpdateWidget` 来源不重算；security 席 F-2（退后台无显式收尾）、F-3（权限粘性） | 均**登记不修**，本席**未触碰** settings/storage 域 | C6/F-3 的低成本改善路径（`AppLifecycleState.resumed` 时重读权限）**已登记**，留待下一批；若设备走查暴露体验问题再回来重议 |

### B. 设备走查清单（交 QA / 主理人；**本席未启 AVD**）

| # | 走查项 | 需要什么 | 对应 AC |
| --- | --- | --- | --- |
| 1 | 按住说话 → 松手 → 识别文本回填输入框（**不自动发送**） | **真 key + 真麦克风** + 出网 | CHAT-AC-22 |
| 2 | 识别文本可编辑；发送后落库 `source=voice`；结果卡片金额=编辑后 | 真 key + 麦克风 | CHAT-AC-23/24/29 |
| 3 | 整段清空 → 手打 → `source=manual`；整段清空 → 再语音 → `source=voice` | 真 key + 麦克风 | CHAT-AC-33/34 |
| 4 | 静音/噪音 → **「没听清」如实提示**；无消息入流、无落库、无错误卡片 | 真 key + 麦克风 | CHAT-AC-28 |
| 5 | 首次使用弹 **RECORD_AUDIO** 系统框；拒绝 → 置灰 + 就地引导；点引导 → **跳本应用系统详情页**（Kotlin handler 已落，需真机验跳转；跳不动则给手动路径文案） | 麦克风；系统权限弹窗 | CHAT-AC-27 |
| 6 | 未配 key → 语音钮置灰 + 「未配置密钥」说明；**无任何声学请求**（麦克风都不申请） | 不配 key 即可 | CHAT-AC-25 |
| 7 | 断网 → 语音钮置灰；文本发送走既有断网降级 | 飞行模式/断网 | CHAT-AC-26 |
| 8 | 手打文本 → 语音钮置灰（**非颜色线索**：说明文案）；整段清空 → 恢复可用 | 无 | CHAT-AC-31 |
| 9 | 语音稿在框 → 语音钮仍可用；重说**覆盖**（非拼接） | 真 key + 麦克风 | CHAT-AC-32 |
| 10 | **60s 自动收尾**：持续说话至 60s → 自动停录（无需松手）→ 整段照常识别并回填，**不静默丢弃、不报错中断** | 真 key + 麦克风（**耗时项**） | CHAT-AC-30 |
| 11 | 真机麦克风链路（ROM 差异项：国产 ROM 的 `voiceRecognition` 源 / 16 kHz aac 支持度 → 看 `RecordVoiceRecorder.adjustedConfig` 是否被平台改档） | **真机**（模拟器不可证） | 批 8 真机矩阵 |
| 12 | 滑出按钮后松手 → 录音**正常收尾**（不留悬空录音） | 真 key + 麦克风 | 本席自定口径 |
| 13 | 语音稿 → 键盘再打字 → 落库仍 `voice`（编辑不改标） | 真 key + 麦克风 | CHAT-AC-23 |
| 14 | **Kotlin handler 跳转真效**（编译已过 EXIT=0）：装 debug 包 → 拒绝麦克风 → 点「去系统设置开启」→ 落到**本应用详情页**（能开麦克风权限） | 设备 | CHAT-AC-27 |
| 15 | **TOOL-AC-06 真语音复验**：语音说「午饭 20 打车 15」→ 确认发送 → **只记第一笔**并说明发现两笔（review-testing-b5 · F9 缺口：既有复验走的是「source=voice 的发送路径」，未过 ASR→回填→发送全链） | **真 key + 真麦克风** | TOOL-AC-06 |
| 16 | **CHAT-AC-24 语音链**：语音说一句删除类语句 → 确认发送 → **仍走确认门**（不直接落库）；处理中排队与失败重试同既有口径 | 真 key + 真麦克风 | CHAT-AC-24 |

> ⚠️ 走查 1~4、10、12、13、15、16 **需要真 key + 真麦克风**；5 需要麦克风与系统权限弹窗；
> 6/7/8/9（9 需真 key）无需麦克风或仅需 key；11 **必须真机**（模拟器不可证）；
> **14 需要设备 + 构建**（Kotlin handler 的编译与跳转真效）。
> ⚠️ **TC-B5-103 复验由主理人在新构建上进行**（本席只修缺陷、不代跑设备项）：
> D-B5-03 修复后预期恢复为「LLM 尝试失败 → 消息标失败可重试 + 规则兜底**带降级前缀**
> + `offline` → 语音钮置灰 + 提示行『网络不通，语音不可用；可以先用文字输入。』」。

---

## 六、边界与纪律声明

- **识别音频不落业务库、不进导出**：实现为**流式内存**（连盘都不落）→ 严于 ai.js DoD ③；
- **识别文本只用于回填输入框**（C-2 边界纪律）：不直接发送、不落库；发送仍走既有链路；
- **无 key 不发请求**（DoD 98）：`DioAsrClient` 内先查 key；未授权**不碰麦克风**；
- **识别失败不落库、无消息入流、无错误卡片**（CHAT-AC-28 / OV-5 / OV-3）：失败只落在
  输入区提示行（**不进气泡、不进消息流**）；
- **置灰不隐藏**：无 key / 断网 / 权限被拒 / 手打互斥 → 一律**置灰 + 说明文案**，
  文本输入始终兜底（AD-012 ⑩）；
- **令牌只用 `lib/tokens/`**：零裸色（`scan_bare_colors` 守卫 0 违规）；
- **双时钟链未混用**：本席未涉 core/agent 日期链（agent 层仍用 `todayIso`）；
- **provider override 只放根层**：测试均在 `ProviderScope(overrides: [...])` 根层；
- **未 git 提交**（主理人收口时统一提交）；**未启 AVD**；**未跑全套测试**；
- **构建副产物**：为核 Kotlin handler 编译跑过一次 `flutter build apk --debug`
  （EXIT=0，产物在工程 `build/` 目录，**未入库**；未安装到任何设备）。
