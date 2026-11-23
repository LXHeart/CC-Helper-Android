# 批 5 正确性审查 · review-correct-b5（挑得细）

> 席位：fused-android-team 正确性审查（调度适配：原席位 fused-android-review-correct 由通用代理承载，简报与纪律原样）。
> 审查对象：批 5 全部变更（冻结基线 = commit `61a5ec0` + 未提交工作树；`git status` 12 改 + 15 新增）。
> 依据：agent-chat.md §2.2/§2.5 + CHAT-AC-22~34、agent-tools.md §8 + TOOL-AC-06、
> 2026-11-23-storage-reload-ruling.md（§1.3、R3 含批 4 补记）、development-plan.md §3 C-2、miniprogram/utils/ai.js。
> 纪律：独立审查（未读其他审查席报告）；业务源码只读未改；证据一律 file:line；作者自述仅作线索不作结论。
> 复核执行（真实）：`flutter test test/storage`（29 绿）、`test/settings + test/ai`（87 绿）、`test/chat`（110 绿）、
> `flutter analyze`（0 issues）；另做两个一次性复现实验（临时测试文件，跑完即删，工作树无残留）。

---

## 一、发现清单

### C1 · P1 · 识别在途时组件销毁 → `onRecognized` 仍被调用 → 对已 dispose 的 State 调 `setState` / 写已释放的 TextEditingController

- **证据**：
  - `lib/chat/voice_input.dart:281-282` —— `_recognize` 成功分支：`_emit(...)` 有 `_disposed` 守卫（:291-296），
    但紧随其后的 `onRecognized?.call(text)` **无守卫、dispose 也不清空该回调**（`dispose()` :302-310 只置
    `_disposed` / `_pressed` / 取消计时器 / 丢弃录音）。
  - `lib/chat/voice_input.dart:250-252` —— 识别请求 `asrClient.recognize` 在 dispose 后继续在途（30s
    receiveTimeout 兜底，`lib/ai/dio_asr_client.dart:97-98`）。
  - `lib/chat/widgets/chat_composer.dart:260-275` —— `_onVoiceRecognized` 无 `mounted` 检查：先
    `_controller.value = ...`（该 controller 已在 :154 `_controller.dispose()` 释放，debug 下
    `notifyListeners` 断言失败），再 `setState(...)`（State 已 defunct：debug 下
    "setState() called after dispose()"；release 下 `_element!` 空指针异常），再
    `widget.onDraftChanged(...)`。
- **复现（控制器级，真实执行）**：press → release（识别挂起）→ `controller.dispose()` → 放行识别结果 →
  `onRecognized` 计数 = 1（dispose 后仍执行）。临时测试文件已删除。
- **触发路径**：按住说话 → 松手 → 识别上传期间（秒级窗口）退出对话页/页面重建。用户可稳定触达。
- **后果**：debug 构建抛 FlutterError（测试红/开发中断）；release 构建未捕获异步异常（可能进崩溃上报）。
  无数据损坏（识别文本本就不落库）。
- **建议处置**：`VoiceInputController.dispose()` 中置 `onRecognized = null`；或 `_recognize` 成功分支在
  调用回调前检查 `_disposed`。二选一即可，改动极小。**修复后再合入**。

### C2 · P2 · 60s 计时自动收尾与用户松手并发 → `release()` 双重进入 → `recorder.stop()` 调两次 + 第二路把音频取空 → 可能以「没听清」失败态覆盖成功回填

- **证据**：
  - `lib/chat/voice_input.dart:199-205` —— `release()` 的守卫是 `phase != recording` 即返回，但 phase 要到
    `_recognize` 里 `await recorder.stop()` **返回之后**才转 `recognizing`（:224-247：emit(recognizing) 在
    stop 与空字节检查之后）。stop 的 await 窗口内 phase 仍是 `recording` → 第二个 `release()` 再次通过守卫。
  - `lib/chat/voice_input.dart:286-288` —— `_onMaxDurationReached` → `unawaited(release())`（60s 到点先收尾）。
  - `lib/chat/widgets/chat_composer.dart:225-236` —— 用户此刻抬手：全局指针路由仍挂着
    （`_activePointer` 未清）→ `_onGlobalPointer(PointerUpEvent)` → 第二次 `release()`。
  - `lib/ai/voice_recorder.dart:160-174` —— `stop()` 无 `_recording` 前置检查；第二次调用对真实插件句柄再发
    一次 `handle.stop()`，并 `_buffer.takeBytes()` 返回**空字节**（首次已取走）。
  - 后果链：第二路 `_recognize` 拿到空音频 → `voice_input.dart:237-246` 发射「没听清」失败态，可能落在第一路
    成功回填**之后**（顺序不定）→ 用户看到文本已回填但提示行显示失败。
- **复现（真实执行）**：注入 stop 首次挂起的录音器 → press → 连续两次 `release()` → `stopCalls == 2`
  （期望 1）。临时测试文件已删除。
- **窗口评估**：≈ 一次平台通道往返（毫秒级），位于 60s 自动收尾的固有路径上（用户到点后抬手是常态动作）；
  无数据损坏，属状态机完备性缺口（审查重点 4 命中项）。
- **建议处置**：`release()` 通过 phase 守卫后、`await _recognize()` 前同步置一个 `_stopping` 标志（或同步转一个
  interim 态），`release()`/`_onMaxDurationReached` 重入时直接返回。**建议本批修**（小改 + 补一条双收尾竞态用例）。

### C3 · P3 · 锚点反馈显示期间，被包裹行的顶部分隔线消失（瞬态视觉回归，与「视觉逐像素不变」承诺不符）

- **证据**：
  - `lib/settings/settings_page.dart:376-381` —— 锚定行被包进 `Column(children: [row.widget, _feedbackBlock()])`。
  - `lib/settings/settings_widgets.dart:117-120` —— `_withTopDivider` 只对 `SettingsRow` 加顶部分隔线，
    非 `SettingsRow` 的子节点原样返回 → 该 `Column` **不加分隔线**。
  - 改前（基线 61a5ec0）：组级分隔线对**所有** `i > 0` 子节点无条件渲染（含该 Column）→ 不消失。
  - `test/settings/settings_row_hitarea_test.dart:197-225` —— D-B3-05 用例只断言提示位置与全行命中，
    未断言分隔线在场 → 抓不到本项。
- **后果**：操作反馈出现期间，触发行上方的 1dp 细线闪失一条；反馈消失后恢复。纯视觉、瞬态。
- **建议处置**：`_withTopDivider` 兼容包裹形态（如识别 `Column` 且首子为 `SettingsRow` 时对首子
  `copyWith(topDivider: true)`），或反馈块改为不包裹行的注入方式。可并入下一批。

### C4 · P3 · `voice_permission.dart` 顶部注释与事实相反（Kotlin handler 已落地）

- **证据**：`lib/chat/voice_permission.dart:10-12` 写「Kotlin 侧 handler 尚未落…未决项已回报主理人」；
  而 `android/app/src/main/kotlin/com/cchelper/app/MainActivity.kt:36-50` handler 已实装（批 5 追授权，
  DELIVERY-voice.md §一/§五.1 亦记已关闭）。陈旧注释会误导后续维护者。
- **建议处置**：改注释为「handler 已落（MainActivity.kt）；未落环境下走手动路径兜底」。随手修。

### C5 · P3 · queue Zone 逃生口的旁路半径含「任务体内排定的延迟回调」（理论残余，建议补注释）

- **证据**：`lib/storage/queue.dart:98-101` —— 判定只看 `Zone.current[_inCriticalKey]`。Dart 语义下，任务体
  Zone 内创建的 `Timer` / `Future.delayed` / stream 订阅回调**在任务结束后触发时仍在原 Zone** → 若其中调
  `queue.submit` 会**直跑插队**。现有全部任务体（commit/save/mutate/reloadFromDisk/export/clear 的闭包）
  逐一核对**无**「延迟回调后再 submit」的路径 → 当前不可达；但 `queue.dart:78-79` 的承诺边界注释只写了
  isolate 边界，未写这一条。
- **建议处置**：在承诺边界注释补一句「任务体内不得在延迟回调（Timer/Future.delayed/stream 回调）中再
  `submit`（仍会被判为嵌套直跑）」。零代码改动。

### C6 · P3 · 权限被拒后本会话内置灰不可恢复（已登记边界；附低成本改善路径）

- **证据**：`lib/chat/widgets/chat_composer.dart:113/249` —— `_permissionDenied` 一旦置 true 永不回 false；
  用户去系统设置手动开启后返回 App，语音钮仍置灰，须杀进程重启。三态是 `record 7.2.0`
  `hasPermission(request:)` 不区分「从未询问/已拒绝」的能力边界（DELIVERY-voice.md §二.2、未决 5 已登记；
  `lib/ai/voice_recorder.dart:19-21` 同口径）。
- **需求核对**：CHAT-AC-27 只要求「拒绝 → 不可用 + 就地引导 + 文本不受影响」，未要求返回后自动恢复 →
  **不构成违反**；但 `hasPermission(request: false)` 在用户手动开启后会返回 true，AppLifecycle resumed 时
  重读一次即可低成本解除（无需新依赖）。
- **建议处置**：登记为体验改进项（可下一批）；不阻塞。

### C7 · P3 · `didUpdateWidget` 外部灌值时不重算草稿来源（当前不可达，防将来失真）

- **证据**：`lib/chat/widgets/chat_composer.dart:134-148` —— 外部 `initialText` 变化时更新文本与 `_state`，
  但 `_origin` 保持旧值（initState 走 `_initialOrigin` :164-167，两处口径不一致）。当前所有路径
  `initialText` 与 `_controller.text` 恒同步（`onDraftChanged` 双写）→ 分支实际不会出现不一致；若未来出现
  外部改草稿的入口，来源标记会失真（例如手打草稿灌进来却仍记 voice → 发送落库错标）。
- **建议处置**：`didUpdateWidget` 分支里同步 `_origin = _initialOrigin(widget.initialText)`（保守手打，
  与交付文档「带回草稿不继承语音标记」口径一致）。可并入下一批。

---

## 二、核对通过项（重点审查面逐条）

1. **queue.dart Zone 逃生口修复（重点 1）——正确**。
   - Zone 值随任务体跨 await：`_run` 在 `runZoned(zoneValues: {_inCriticalKey: true})` 内**同步启动**
     `write()`（queue.dart:117-122），async 函数的进入 Zone 即该 Zone，await 续体注册于进入 Zone →
     多层 await 后嵌套 `submit` 仍判为直跑。`reloadFromDisk` 的 deviceIdFresh 同任务落盘
     （`lib/agent/persisted_data.dart:146-158` → `service.save` 嵌套直跑）与 `commit` 内 `save`
     （`lib/storage/storage_service.dart:727-757` → :669）两条既有依赖经 T6/既有金样本 + 本次 29 例存储测试
     复跑全绿。外部并发 submit 一律入队（Q1 不插队 / Q3 发起序=完成序，复跑绿）。
   - 直跑路径不增 `_pending`、错误经 completer 正确传递（queue.dart:95-114），队列链不断。
   - 死锁自查：见第 2 条，无死锁路径。
2. **exportBackup/clearAll 排队编排 vs 裁定 §1.3（重点 2）——符合**。
   - 复用同一条 `SerialWriteQueue`、零新原语（X5）：`storage_service.dart:827/957`；bootstrap 与
     chat_controller 默认 Provider 均 todoStore/service 共用一条队列（`lib/bootstrap.dart:74-81`、
     `lib/chat/chat_controller.dart:110-118`）→ 互斥覆盖 todo 写。
   - clearAll gate 时序：入口查 gate（:816-823）→ `gate.close(preparing)` **入队前**（:825）→ 临界体入队尾
     （:827）。`MaintenanceGate.close` 生产无 `admit()` 调用方（全仓 grep 仅注释引用）→ 即时返回，
     **不会与队列互等**（无死锁）。在途写先落盘或被拒：`commit`/`save` 的队列体内复查 `canWrite`
     （:670/:728-731）→ gate 关后入队的写回滚/拒绝，主键不复活（D2 实证 `store.has(main)==false`，复跑绿）。
   - 临界体内不再排新任务：`_clearAllInQueue`（:836-938）只做 rawStore IO + `setDB`；export 体只调
     `_loadNow` + `todoStore.loadState`（:957-985，均不 submit）→ 不死锁。
   - 失败分支还原逻辑逐行比对基线**未变**（仅移入 `_clearAllInQueue`，git diff 证实）：删主键失败 →
     `gate.open()` + 磁盘原样（:866-877）；删附属首个失败即停 → 已删槽位还原 + `recoveryRequired`
     （:880-903）；L1 金样本（storage.json #13/14/15）复跑绿。
   - 导出×清空互斥：清空先关 gate → 并发导出 busy 不读盘（D3-2 实证主键只读 1 次）；导出先入队、清空后发
     起 → 导出体在队内复查 gate 已关 → busy（安全方向：宁可拒导出不撕裂）。
3. **语音互斥状态机 vs AD-012⑬（重点 3）——四规则逐条对上**。
   - 规则① 手打锁语音：`resolveDraftOrigin`（composer_rules.dart:70-77）none/handTyped + 非空 → handTyped；
     `resolveVoiceBlock` origin==handTyped → 置灰（:100-101）；UI 置灰不触发录音
     （chat_composer.dart:203/451，测试断言 onPointerDown == null）。
   - 规则② 语音稿可重说、覆盖不拼接：回填走整段 `TextEditingValue` 替换（chat_composer.dart:263-266）+
     `_origin = voice`（:261）；测试「重说覆盖」实证非拼接。
   - 规则③ 整段清空按新通道重判：`text.trim().isEmpty → none`（composer_rules.dart:74）；
     CHAT-AC-33/34 端到端落库 voice/manual 实证。
   - 规则④ 部分编辑不改标：current==voice 保持 voice（:75）；CHAT-AC-23 编辑 35→36 后 source=voice 实证。
   - 转移表 12 组 + 置灰 24 组全枚举测试在（composer_rules_test.dart:74-269，复跑绿）。
   - 与发送衔接：`onSend(value, origin)` → `RecordSource.voice/manual`（chat_page.dart:209-215）→
     `send(source:)`（chat_controller.dart:284）→ 工具上下文携带（:517/:568/:846）；CHAT-AC-29 同句两通道
     各一次 → 两条都落库且来源分立（端到端测试实证）；TOOL-AC-06 复验用例在。
   - 边界：全选删除后重打（enterText '' → none → 手打 handTyped）✓；语音稿上追加手打仍 voice ✓；
     2000 超限：回填后即受既有输入规则约束（`_onVoiceRecognized` 走 `evaluateComposer`，overLimit 禁发 +
     计数，chat_composer.dart:268-273）✓；降级叠加：noKey/offline 优先于权限与互斥
     （composer_rules.dart:88-103），llmDegraded 保持可用（依赖口径=有 key+网络，与
     `ai/connectivity.dart` voiceInputEnabled 同口径）✓；权限三态叠加置灰文案可行动 ✓。
4. **60s 边界与状态机完备性（重点 4）——主体通过，一处竞态见 C2**。
   - 默认 60s 常量（voice_recorder.dart:30）、59.9s 未到点仍在录、到点自动收尾并回填、不触达 500s
     （voice_input_test.dart:72-144，复跑绿）。可注入假时钟精确断言，设计好。
   - 按下后权限拒：不碰麦克风零请求（voice_input.dart:157-171）✓；录音中降级（availability 翻转）：
     全局指针路由保证松手仍收尾（chat_composer.dart:202-243，控件自身 handler 置 null 也不丢 up）✓；
     识别中再按：phase==recognizing 时 press 入口拒绝（voice_input.dart:152）+ 按钮 busy 态 handler 置 null
     （chat_composer.dart:447-453）✓。缺口：60s 到点与松手并发（C2）、识别在途销毁（C1）。
5. **dio_asr_client 错误分类 vs ai.js/base_resp（重点 5）——一致且更完备**。
   - key 前置零请求（ai.js `no_key` 同款，ai.js:159-160 ↔ dio_asr_client.dart:104-108）；端点/模型/
     multipart 字段/language 位置按冻结契约（formData，与 ai.js:165-170 实测一致）；30s 超时 =
     `ASR_TIMEOUT=30000`（ai.js:58 ↔ :97-98）；连接 10s 与 LLM 客户端同值（dio_llm_client.dart:58-59）。
   - 双通道：`base_resp.status_code != 0`（ai.js:179-181 实测口径 ↔ dio_asr_client.dart:178-184）+ HTTP 码/
     OpenAI 错误体（:186-194/:249-256）；1004/2049→Auth、1001/2066→Timeout、2160→Network、其余
     HttpOther 原值透传（:268-282）；401/403→Auth、413→PayloadTooLarge、400+时长线索→TooLong。29 例含
     十类完备性，复跑绿。空文本→NoValidSpeech（比 ai.js 的「空串照 resolve」更贴 CHAT-AC-28，且控制器层
     双保险 voice_input.dart:270-279）。
   - 与 dio_llm_client 的一致性差异：ASR 无 CancelToken（LLM 有，dio_llm_client.dart:81-92）——语音链路无
     「取消在途识别」语义（取消只发生在录音段），30s receiveTimeout 兜底，属业务差异，不列缺陷。
6. **MainActivity.kt MethodChannel（重点 6）——通过**。通道 `cc_helper/app_settings` / 方法 `open` /
   无参与 Dart 侧逐字一致（MainActivity.kt:58-62 ↔ voice_permission.dart:18/24）；未知方法
   `notImplemented`（:41-43）；`startActivity` 异常 catch → `result.success(false)` 如实「跳不动」（:47-56）；
   Dart 侧 MissingPluginException/PlatformException/其它异常一律 false（voice_permission.dart:21-33）。
   通道契约单测 5 例锁两侧防漂移（复跑绿）。Manifest RECORD_AUDIO 在位（AndroidManifest.xml:24）。
   剩余：真机跳转真效属设备走查项（未验，交付已登记）。
7. **settings 分隔线并入热区（重点 7）——主体通过，一处反馈态视觉回归见 C3**。分隔线画在行盒顶部 1dp、
   在行 InkWell 内（settings_widgets.dart:244-257）→ 命中域只增不减（分隔线带逐点命中 + 真点击触发行回调
   实证）；行内容绝对 y 逐像素断言（hitarea_test.dart:243-258）；圆角外楔形=已知残余（:282-322 用例把
   「恰好等于卡圆角外」钉死）；D-B3-05 锚点提示位置与全行可点不回归（:197-225）。8 组全部既有
   SettingsGroup 均带 title（settings_page.dart:175/261/452/588/626/682/719/970）→ 「无标题组首行多出
   一条线」的边界在当前 app 不可达。

---

## 三、交付文档已登记残余的独立核对（确认登记属实，不另立缺陷）

- TodoStore.mutate/clear 不查 gate（DELIVERY-storage §5.2-3）：核对属实（storage_service.dart:315-369，
  队列体内无 gate 复查）——清空临界段之后出队的 todo 写会在清空完成后落盘。既有行为，本批未改，维持登记。
- clearAll 删附属失败不还原主键（§5.2-4）：属实（:880-903 只还原附属槽位），与 L1 金样本行为一致，维持登记。
- 分组卡圆角外楔形不命中（§5.2-1）：属实（组卡 clip 形状），有测试钉死残余规模。
- 国内站域名差异（DELIVERY-voice §四.2/未决 2）：实现按冻结契约 `api.minimaxi.com`（可一处切换），
  与 LLM 侧同域名已联调一致，属主理人裁定项，不阻塞。

---

## 四、阻塞项清单

| # | 编号 | 严重度 | 摘要 | 处置建议 |
| --- | --- | --- | --- | --- |
| 1 | C1 | **P1** | 识别在途销毁组件 → `onRecognized` 无 dispose 守卫 → setState after dispose / 已释放控制器写（debug 必抛） | **修复后合入**（`dispose()` 清空回调或 `_recognize` 查 `_disposed`，小改） |
| 2 | C2 | **P2** | 60s 自动收尾 × 松手并发 → 双重 `release/stop`（实测 stopCalls=2）→ 空音频「没听清」可能覆盖成功回填 | 建议本批修（`release` 加同步重入闸 + 补竞态用例） |
| 3 | C3-C7 | P3 | 反馈态分隔线闪失 / 陈旧注释 / Zone 延迟回调注释 / 权限会话不可恢复（登记项）/ didUpdateWidget 来源不重算 | 不阻塞，登记下一批 |

**总体意见**：批 5 的两条主线（D-B4-01 队列根因修复 + OBS-B4-01 热区；语音输入全链）实现质量高、
纪律执行到位——根因修复经证伪回归（Q1）实证有效，编排符合裁定 §1.3 零新原语；语音互斥状态机对
AD-012⑬ 四规则逐条对得上且测试全枚举。发现集中在语音流程控制器的**生命周期与重入完备性**（C1/C2），
均为小改动可闭合，修完 C1（必修）、建议一并修 C2 后即可合入。
