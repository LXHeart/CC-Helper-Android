# 批 5 测试有效性审查 · review-testing-b5（疑得深）

> 席位：fused-android-review-testing（调度适配：原席位模型组合不支持所选思考档位，由通用代理承载，简报与纪律原样）。
> 审查对象：批 5 新增/修改的测试与断言有效性。冻结基线 = `61a5ec0` + 未提交工作树。
> 纪律：独立审查；源码与测试只读（工作树未改）；构造性验证在临时副本 `/tmp/review-testing-b5/`（已用毕删除）。
> 依据：agent-chat.md CHAT-AC-22~34、agent-tools.md §8 / TOOL-AC-06、storage-reload-ruling §1.3/§1.6、批 4 交接 README（双时钟链 / Riverpod 3 重试坑纪律）。

---

## 一、方法与验证记录（真实执行）

1. **通读变更集**：仓库根 `git status --short` + `git diff`（12 改 + 13 新增）；逐文件审 test/storage/queue_exclusive_test（3 例）、storage_export_clear_queue_test（12 例）、settings_row_hitarea_test（9 例）、ai/dio_asr_client_test（29 例）、ai/voice_recorder_test（7 例）、chat/voice_input_test（23 例）、voice_composer_widget_test（25 例）、voice_permission_test（5 例）、composer_rules_test（改）、chat_widget_test（改）。
2. **基线复跑（临时副本，非工作树）**：`flutter test test/ai test/chat` → **+172 All passed**（与 DELIVERY-voice 一致）；`flutter test test/settings test/storage` → +54 绿；`flutter test test/storage/storage_reload_test.dart`（T1-T8）→ 14 绿（队列改 Zone 后既有 reload 嵌套 submit 语义未破坏）。
3. **变异测试（临时副本，逐个还原）**——判据「还原缺陷会不会红」：
   - **M1** `queue.dart` 还原旧队列级 `_inCriticalSection` 标志 → `Q1` **红**、`D1-1` **红**、`D2` **红**（Q2/Q3/D3-3/D4 绿）。
   - **M2a** `exportBackup` 还原直调 `_loadNow`（绕队列，原缺陷①）→ `D1` 两例 **红**。
   - **M2b** `clearAll` 还原绕队列直跑（原缺陷②）→ `D2` **红**。
   - **M3b** `resolveVoiceBlock` 优先级倒置（handTyped 提到最前）→ 24 组镜像 **红**、CHAT-AC-27 用例 **红**、**CHAT-AC-25 用例仍绿**（见 F2）。
   - **M3c** `llmDegraded` 改为置灰 → llmDegraded 专测 **红**。
   - **M4a** 计时入参 +100ms → 「默认 60s」「59.9s」两例 **红**（仅钉「时长=入参」透传，见 F6）。
   - **M4b** 到点改静默丢弃 → 「到点自动收尾」两例 **红**（CHAT-AC-30「不静默丢弃」真被钉住）。
   - **M4c/M4c2** 删 `_pressed` 复查：只删第一处→全绿（第二处兜底，行为级覆盖成立）；两处都删→「松手早于录音启动」**红**。
   - **M6** `settings_widgets.dart` 还原 HEAD（分隔线独立 widget）→ 仅「视觉不变」**红**，「分隔线带并入热区」**仍绿**（见 F4）。
   - **M5 探针**（新增临时测试）：识别在途时销毁控件、识别结果迟到 → **FlutterError: A TextEditingController was used after being disposed**（见 F1）。

---

## 二、发现（逐条）

### F1（P1）识别在途销毁控件无测试，且实证伴生真实缺陷（use-after-dispose）

- **证据**：`lib/chat/voice_input.dart:282` `onRecognized?.call(text)` 在 `_recognize` 尾部无条件执行——`_disposed` 防护只包住 `_emit`（`voice_input.dart:291-296`）；`VoiceInputController.dispose()`（:301-310）的 `_discard()` 只处理 `recording` 相位，识别在途（`recognizing`）既不取消请求也不摘回调。控件侧 `chat_composer.dart:152-160` dispose 时未清 `onRecognized`（:130 装上的），`_onVoiceRecognized`（:260）无 `mounted` 检查，迟到结果会写已 dispose 的 `TextEditingController`。
- **构造性验证（M5）**：临时探针测试——按住→松手进入识别（Completer 悬挂假 ASR）→ `pumpWidget` 换树销毁 → 补全识别结果 → 框架抛 `A TextEditingController was used after being disposed`。生产对应场景：识别上传在途（真实网络最长 30s receiveTimeout 窗口）用户退出对话页，回来前结果到达即触发。DELIVERY-voice §二.1 只承诺「销毁时仍在**录音**→丢弃」，未覆盖识别在途；全批无任何 dispose-during-recognizing 用例。
- **建议**：修复（dispose 时 `_voice.onRecognized = null` 或 `_onVoiceRecognized` 加 `mounted` 判断；顺带考虑是否取消在途请求——若引入取消，`mapAsrDioError` 的 `cancel` 分支（dio_asr_client.dart:227-228）即获得生产行为，需配套测试，见 F7）；补控件级回归测试（探针去掉取证包装即现成用例，当前形态下它会自动红）。

### F2（P2）互斥「全枚举」镜像比例高；CHAT-AC-25 用例标题与断言不符（优先级仅镜像钉住）

- **证据**：`test/chat/composer_rules_test.dart:159-190` 的 24 组「全枚举」用 `expected()` 辅助函数复刻实现同款决策树（同优先级、同条件序）作为期望值——典型镜像断言；输入空间枚举本身完备（4 可用性 × 3 来源 × 2 权限 = 24，计数断言 :188），但优先级关系里「noKey/offline > 手打互斥」「noKey/offline > 权限被拒」只被这棵镜像树钉住。`:192-202` 用例名为「CHAT-AC-25：未配置 key → 语音置灰（**且优先于手打互斥**）」，但实参 `origin: DraftOrigin.none`——并未构造手打场景。
- **构造性验证（M3b）**：优先级倒置变异（handTyped 提最前）下 24 组与 CHAT-AC-27 用例红，**CHAT-AC-25 用例保持绿**——其标题宣称的判别力不存在。CHAT-AC-27 用例（origin=handTyped+denied）倒是真钉住了「权限 > 手打」。
- **说明**：优先级本身是 DELIVERY-voice §二.3 的席位自定口径（需求未规定次序，仅影响提示文案取舍），故降 P2 不阻塞。
- **建议**：CHAT-AC-25 用例改 `origin: DraftOrigin.handTyped` + 断言 `noKey`；镜像树改为字面 24 项期望表（至少把 6 对两两优先级关系写成显式断言），降低「实现与镜像同错」风险。

### F3（P2）D3-3「真并发」用例恒绿，判别力低于标题

- **证据**：`test/storage/storage_export_clear_queue_test.dart:314-363`。两个关键断言都在宽松分支里：`if (backup.ok)` 才查 12 键（:336-338）与读/删不交错扫描（:354-361）——而该场景下 export 几乎必然被 clearAll 的 gate 关闭挡成 `busy`（clearAll 同步段先 `gate.close`，export 后入队、临界体内复查 gate 失败），两个断言整体空转。
- **构造性验证**：M1（旧队列插队）、M2a（export 绕队列）、M2b（clear 绕队列）三种变异下 D3-3 **全部保持绿**——它是终态快照型用例，抓不住任何一类交错回归；真正的流水断言在 D1/D2（`after.indexOf('read:main') > writeEnd` 等，:186-191、:249-254）。
- **建议**：补一个「export 先入队 → 再发起 clear」的定序用例：断言 `backup.ok == true`、12 键完整、且 `read:main` 全部先于首个 `remove:`（对齐 DELIVERY-storage §3.3 第一行「导出拿到清空前完整内容」的口径）；或在现用例里去掉 `busy` 逃生分支的宽容性说明、明示其只守终态。

### F4（P2）设置行「分隔线带并入热区」用例不自证（坐标布局自引用）

- **证据**：`test/settings/settings_row_hitarea_test.dart:261-280` 打点取 `row.rect.top + 0.5`——该点是否落在分隔线上取决于当前布局把分隔线画进行盒。还原 HEAD（分隔线为组内独立 widget，位于行盒之外）后此点已在行盒内部 → 命中 → 用例不红。
- **构造性验证（M6）**：还原 `settings_widgets.dart` 至 HEAD 后，9 例中仅「视觉不变：分隔线仍 1dp…」（:227-259，靠 title.top 几何公式）**红**，「分隔线带」用例 **绿**。套件整体能抓回归（1 红），但 OBS-B4-01 的**行为级**修复点（「点行间细线 = 点下方行」）没有被行为级断言钉住——名字最对口的用例判别力最弱。
- **建议**：补「由上行 `rect.bottom` 与下行 `rect.top` 推出中缝坐标 → tap → 触发**下行**回调（且不触发上行）」的跨行断言，不再从单行矩形自引用取点。

### F5（P3）「十个错误分类都可达（枚举完备性）」是空转断言

- **证据**：`test/ai/dio_asr_client_test.dart:343-358`——构造 10 个 `const` 错误对象后断言 `toSet().length == 10`，不触任何生产代码，纯 Dart 对象相等性重言。真实十类覆盖由其余用例承担（base_resp 业务码 1004/2049/1001/2066/2160/1008/2013、HTTP 401/403/413/400±时长线索/429/500、OpenAI 错误体、连接错/收超时/未知、本地拦截 NoKey/空音频/超体积——齐全）。
- **建议**：删除该用例，或改为登记性断言（如「`voiceFailureCopy` 的 switch 十分支穷尽」由编译器保证，无需测试假装覆盖）。

### F6（P3）「59.9 秒未到点」用例是透传断言，非时间边界

- **证据**：`test/chat/voice_input_test.dart:86-101` 设 `maxDuration=59.9s` 后仅断言假时钟收到的 `duration == 59.9s` 且未 fire 时无请求——语义是「计时入参原样透传」，不是 59.9/60 的时序边界。M4a（+100ms）两例皆红，说明它钉的正是且仅是透传。DELIVERY-voice §二.5「59.9s / 60s 边界可精确断言」表述超出实际。
- **建议**：改名「计时入参原样透传」；时序侧已有「fire 恰一次 → 自动收尾」（M4b 红）+「fire 前零请求」够用，无需伪造边界。

### F7（P3）ASR 超时/取消路径：超时已覆盖、取消类映射无测试

- **证据**：超时三路已测（业务码 1001/2066→Timeout、`receiveTimeout`→Timeout，dio_asr_client_test.dart:210-216/297-309）；但 `mapAsrDioError` 的 `cancel→Network`（dio_asr_client.dart:227-228）、`sendTimeout/transformTimeout`、`badCertificate→Network` 无用例——当前生产无取消触发点（未用 CancelToken），与 F1 关联：若修复 F1 引入请求取消，此分支即成生产行为。另 HTTP 402/422 未按 DELIVERY 表逐码（429/500 已代表性覆盖）。
- **建议**：随 F1 修复补 `cancel` 用例；402/422 可留参数化补齐。

### F8（P3）DELIVERY-voice 用例计数不符

- **证据**：DELIVERY-voice §三「+172 …本席新增 110 条；其余 62 条为既有用例」。实测：test/ai+test/chat 现共 172 条（我复跑一致），HEAD 基线同目录共 70 条 → **新增 102 条、既有 70**（新文件 29+7+23+25+5=89，composer_rules_test 8→21 增 13）。110/62 两个数都对不上（差 8）。
- **建议**：更正交付文档数字；不影响测试本身有效性。

### F9（P3）走查清单 vs CHAT-AC-22~34 映射：13 条 AC 全有去向；两处细粒度缺口

- **映射核对**（DELIVERY-voice §五.B）：22→项1；23→项2/13；24→项2；25→项6；26→项7；27→项5/14；28→项4；29→项2；30→项10；31→项8；32→项9；33→项3；34→项3。**无整条遗漏**。
- **缺口**：① **TOOL-AC-06 无真语音设备走查项**——现有复验（voice_composer_widget_test.dart:668-694）走的是 `controller.send(source: voice)` 的「语音来源标记的发送路径」，未过 ASR→回填→发送全链，而该 AC 前置明确写「语音输入了一句含两笔的话」；建议在 QA 清单补一项（真 key 场景顺带做）。② CHAT-AC-24 的「删除类语句仍走确认门 / 处理中排队 / 失败重试」沿既有口径，未单列语音链走查项（键盘路径既有走查覆盖，语音稿编辑后发送走同一 `send`，风险低）。

### F10（info）断言弱化核查：**无弱化**

- `test/chat/chat_widget_test.dart`（git diff 仅 1 处）：`find.textContaining('网络不通')` → 精确文案 `find.text('网络不通，连不上服务。')` + **新增** `find.text(ChatCopy.voiceBlockedOffline)` 断言——因新增语音置灰文案（prompts.dart:63「网络不通，语音不可用…」）会撞词，原断言在新行为下必假红；改动是**收紧**。
- `test/chat/composer_rules_test.dart`：旧用例「批 1 恒不可用」的断言（`voiceAvailable:false → voiceEnabled false`）原样保留在新用例中，另加 `true` 分支；其余为纯新增。无删除断言、无放宽匹配。
- 其余 8 个测试文件均为新增，不涉弱化。

### F11（info）并发用例真实性结论（重点审查面 #1 正面确认）

- `queue_exclusive_test.dart:27-54`（Q1）：等待循环钉「在途任务确已开始」后才发外部 submit——交错窗口真实存在；M1 红 = 还原旧行为必红，DELIVERY-storage §5.1 的证伪记录与用例结构相互印证（我独立复现）。
- `storage_export_clear_queue_test.dart`：D1/D2 断言的是 **opLog 时序流水**（读盘相对写落盘的先后，:186-191/:249-254）+ 终态内容（threshold=15、`has(main)==false`），非仅终态快照；慢写窗口 80ms + 5ms 轮询 `_waitFor`（不靠固定时长等待），健康路径下绿是确定性的（与计时快慢无关），无 flaky 结构。Q3 是常规顺序守卫（M1 下绿，不承担根因证伪，由 Q1/D1/D2 承担——符合其定位）。
- 60s 边界（#4）：fire→自动收尾（无需松手）+ fire 前零请求 + 停止/识别/回填链均有断言（M4b 红）；「不触达 500s」为口径性用例（:127-144），实质是「60s 档位常量」+「正常路径不产 TooLong」，可接受。

---

## 三、阻塞项清单

| # | 级别 | 事项 | 处置建议 |
| --- | --- | --- | --- |
| 1 | **P1（阻塞）** | F1：识别在途销毁控件 → 迟到 `onRecognized` 写已 dispose 的 TextEditingController（实证红）；无回归测试 | 修复 + 补控件级回归用例后收口 |
| 2 | P2（不阻塞，建议本批或紧后批带上） | F2 镜像/AC-25 用例改参；F3 D3-3 补定序互斥用例；F4 补跨行中缝行为断言 | 小改动，建议随 F1 一并 |
| 3 | P3（登记） | F5/F6/F7/F8/F9 | 后续批处理 |

## 四、总体意见

批 5 测试**总体质量高、证伪力真实**：并发串行化用例用时序流水而非终态快照，三种变异（旧队列逃生口、export 绕队列、clear 绕队列）全部独立复现为红，工程师的证伪记录可信；ASR 双通道十类映射、互斥状态机、60s 自动收尾、端到端落库来源（voice/manual/覆盖/清空重判/双发）断言判别力经变异确认；改动测试无断言弱化，chat_widget_test 是收紧。**主要问题**是 1 个 P1 测试空洞且伴生可实证的 use-after-dispose 真缺陷（F1），以及 3 个「标题判别力 > 实际判别力」的 P2（镜像枚举、恒绿真并发、自引用分隔线打点）。建议 F1 修复并补回归后再收口；P2 三项改动量小，宜同批带上。

> 审查过程未动工作树任何源码/测试；变异与探针全部在 `/tmp/review-testing-b5/` 副本完成，副本已删除；未启动模拟器/Docker；跑过的 flutter test 均为定向（test/ai、test/chat、test/settings、test/storage、storage_reload）。
