# 批 5 派发简报 · client-voice-b5（语音输入全链）

> 主理人派发（2026-11-23）。计划依据：development-plan §4 批 5 + §3 C-2/C-3 附；需求依据：
> agent-chat §2.5 + CHAT-AC-22~34、agent-tools §8 + TOOL-AC-06；交接依据：
> handoffs/2026-11-23-batch4 §四。恢复入口：docs/android/WORKING-CONTEXT.md。

## 一、角色与边界

- 角色ID / 实例任务名：fused-android-client / **client-voice-b5**。
- 项目根：`/Users/LXH/claude/CC-Helper-Android`；工程根：`cc_helper_app/`。
- 业务结果：**按住说话全链路可用**（录音→ASR→回填→互斥→落库 voice），互斥状态机全枚举测试绿。
- 本批与 client-storage-b5（D-B4-01+OBS-B4-01，改 `lib/storage/`+`lib/settings/`）并行，文件域不相交。

## 二、任务范围（本席交付）

1. **`AsrClient` 实现**（`lib/ai/asr_client.dart` 现为 C-2 签名级 stub，补实现）：
   - dio multipart 上传（dio 已在依赖；**勿改 pubspec**——record 7.2.0 已在）。
   - 端点/字段/错误通道照 C-2 注释与 `miniprogram/utils/ai.js` 实测口径：
     `POST https://api.minimaxi.com/v1/speech_to_text`，multipart 字段 `file`，Bearer 用户 key
     （key 经 `lib/ai/key_store.dart` 既有通道取，与 LLM 同 key），formData
     `model=asr-1.0&language=zh&response_format=json`；HTTP 200 业务错误经 `base_resp.status_code`。
   - 错误映射全枚举：NoKey（**无 key 不发请求**，DoD 98）/Network/Timeout/Auth/NoValidSpeech
     （空文本/静音，CHAT-AC-28）/TooLong/PayloadTooLarge/HttpOther/BadResponse/Unknown。
   - 实现类建议 `lib/ai/dio_asr_client.dart`（对齐 dio_llm_client 命名）；provider 注册对齐
     LlmClient 现有模式（Riverpod 根层 override 纪律，见 §四坑清单）。
2. **录音采集**（`record` 7.2.0）：按住说话（press-start / release-end），AAC 采集；
   **60s 计时自动收尾**（到点无需松手自动停录，整段照常送识别并回填，CHAT-AC-30；
   60 为档位值做成常量可调）。手势中断（pointercancel/滑出）如何处置由你定，**在交付文档记录口径**。
3. **语音钮互斥状态机**（AD-012 ⑬，输入框**运行时状态不落库**）：
   - 四规则：①手打文本存在→语音入口置灰；②语音稿在框→可用，重说**覆盖**（非拼接），
     落库仍 voice；③整段清空后按新发起通道重判；④语音稿部分编辑**不改标**（仍 voice）。
   - 建议扩 `lib/chat/composer_rules.dart` 纯逻辑（草稿来源 origin∈{none,handTyped,voice} 状态机，
     可全枚举单测），`chat_composer.dart` `_voiceSlot`（现为占位，`voiceAvailable: false` 恒传）接真实按钮。
   - `voiceAvailable` 接线（chat_page.dart:201 现传 false）：可用 = 降级状态机 normal（noKey/offline
     置灰，CHAT-AC-25/26）**且**非规则①手打互斥 **且** RECORD_AUDIO 已授权（拒绝→置灰+就地引导
     去系统设置开启，CHAT-AC-27；文本输入不受影响）。
   - 发送时按 origin 传 `RecordSource`（chat_controller.send 已留 source 参数）；识别文本回填后
     受既有输入规则约束（≤2000、空不发、草稿不跨冷启动）。
4. **识别失败路径**（CHAT-AC-28）：如实提示失败与可读原因（四分类→文案），可重试或改文本；
   **不猜值、不落库、无消息入流、无错误卡片**（OV-5/OV-3）。文案沿用 ChatCopy 风格不自创口径。
5. **补核①**（未核项①，批内登记）：MiniMax 国内站 ASR 文档原文与计价核证（WebFetch/WebSearch
   `platform.minimaxi.com` 文档页）——核对端点/参数/错误码/价格（选型报告引 $0.38/h，核实现值）；
   结论写进交付文档；**不改**「依赖密钥+网络」口径与 DoD 98。
6. **测试**（批 5 退出硬条件的一部分；设备走查由 QA/主理人另做）：
   - 单测：互斥状态机转移表**全枚举**（四规则×边界：清空/部分编辑/覆盖/发送/降级）；
     AsrError 分类映射（含 base_resp 通道）；60s 计时边界（59.9/60/超时不触达 TooLong 的前提）；
     权限拒绝置灰与引导。
   - 集成：mock AsrClient **全错误类**逐类断言 UI 反馈与「无落库/无消息入流」；
     识别成功→回填→编辑→发送→source=voice 端到端（FakeRawStore 模式沿用现有测试基建）。
   - 定向 `flutter test test/ai test/chat` + `flutter analyze` 0；**全套测试由主理人在集成点串行跑**
     （本机重型任务串行约束），你不必跑全套。

## 三、本席禁区

- `lib/storage/`、`lib/settings/`、`lib/data_center/`、`lib/theme/`、`lib/tokens/`、
  `lib/core_logic/`、`lib/agent/`（除 send 既有 source 参数消费外不改 agent 逻辑）：**storage-b5 在改**。
- `pubspec.yaml/lock`（record 已在依赖；确需新依赖→回传主理人，不自行加）。
- 不动 AVD/模拟器（设备走查由主理人/QA）；不 git 提交（主理人收口时统一提交）。
- 识别音频**不落业务库、不进导出**；识别文本只用于回填输入框（C-2 边界纪律）。

## 四、坑清单与纪律（前批实证，必须遵守）

1. **Riverpod 3 provider 异常自动重试坑**（批 3 裁定 #6）：provider 失败返回**结果对象**不抛异常。
2. **双时钟链**（批 4 裁定 B）：core 层用 coreNow、agent 层用 todayIso，涉日期测试勿混线。
3. **Riverpod 覆盖只放根层**（main.dart ProviderScope overrideWithValue 模式，批 2 D-B3-03 实证）。
4. **material_ui 独立包**（非 flutter/material.dart）；新组件核该包实际可用集。
5. 设计参照：`docs/design/design-spec.md` 输入区节 + 原型 `docs/design/prototypes/`（2026-11-22-2
   含语音态：按住说话/互斥/置灰，走查证据 screenshots/2026-11-22-1 voice-01~09）——视觉口径对齐，
   令牌只用 `lib/tokens/`，禁裸色（scan_bare_colors 守卫会跑）。

## 五、输入基线与必读

- 代码基线：`61a5ec0`（批 4 收口）+ 本批并行改动仅 storage-b5 域（与你无交集）。
- 必读：development-plan §3 C-2/C-3、§4 批 5；agent-chat §2.2/§2.5 + CHAT-AC-22~34；
  agent-tools §8；`lib/chat/composer_rules.dart`、`lib/chat/widgets/chat_composer.dart`、
  `lib/chat/chat_controller.dart`（send/source）、`lib/ai/asr_client.dart`、`lib/ai/key_store.dart`、
  `lib/ai/dio_llm_client.dart`（命名/超时/取消模式参照）、`miniprogram/utils/ai.js` ASR 段。
- 测试基建参照：`test/ai/`（LLM 客户端测试）、`test/chat/`、`test/support/`。

## 六、交付与回传

- 交付文档：`docs/development/handoffs/2026-11-23-batch5/DELIVERY-voice.md`（范围/决定/测试结果/
  补核①结论/遗留/手势中断等自定口径）。
- 回传主理人：完成清单、定向测试结果（数字）、analyze 结果、补核①结论、未决项。
- 完成条件：§二 1~5 落地且 §二 6 定向测试全绿；CHAT-AC-22~34 的**逻辑层断言**就绪
  （设备级走查项列清单交 QA，注明哪些需真 key/麦克风）。
