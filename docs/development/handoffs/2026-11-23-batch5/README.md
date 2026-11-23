# 批 5 关账 · 语音输入全链 + D-B4-01 串行化 + OBS-B4-01（2026-11-23）

> 派发：`DISPATCH-voice.md`（client-voice-b5）+ `DISPATCH-storage.md`（client-storage-b5）；
> 席位交付：`DELIVERY-voice.md`、`DELIVERY-storage.md`；三审：`REVIEW-correct.md`、
> `REVIEW-security.md`、`REVIEW-testing.md`；走查：`docs/testing/cycles/2026-11-23-batch5/`
> （TEST-PLAN + RESULTS + evidence 00~24）。恢复入口：`docs/android/WORKING-CONTEXT.md`。

## 一、交付物（本批合入）

- **语音输入全链**（CHAT-AC-22~34 域）：`ai/dio_asr_client.dart`（C-2 实装，dio multipart、
  十条错误分类全枚举、base_resp+HTTP 双通道）；`ai/voice_recorder.dart`（record 7.2.0，aac/16k/单声道，
  内存不落盘，60s 档位常量）；`chat/voice_input.dart`（按住流程控制器，计时器可注入）；`chat/voice_permission.dart`
  + `MainActivity.kt` MethodChannel（`cc_helper/app_settings`→本应用系统详情页，跳不动如实返回 false）；
  `composer_rules.dart` 扩 `DraftOrigin`/`resolveVoiceBlock`（AD-012⑬ 四规则纯逻辑）；chat_composer 真实语音钮。
- **D-B4-01 串行化落地**：`storage/queue.dart` Zone 逃生口根因修复（队列级→按调用任务判定）；
  `exportBackup`/`clearAll` 临界体排进既有写队列（gate 时序原样保留，零新原语，X5 合规）；
  批 4 `reloadFromDisk` 同获真串行化。
- **OBS-B4-01**：`settings_widgets.dart` 分隔线并入相邻行热区（视觉逐像素不变）。
- **测试**：全套 **262→402 绿**（+140）；analyze 0；check_tokens 142/142；scan_bare_colors 0；
  并发/互斥/优先级用例均经**变异实证**（还原缺陷代码必红）。

## 二、缺陷与回流（全闭环）

| BUG/发现 | 级别 | 处置 | 状态 |
| --- | --- | --- | --- |
| D-B5-01（识别在途 dispose→setState-after-dispose） | P1 | 三道守卫（回调前 `_disposed`/dispose 置空/控件 mounted）+3 例回归，变异 3 红 | **关闭**（正确性+测试双席交叉证实） |
| D-B5-02（60s 收尾×松手并发双重 stop，空缓冲覆盖成功回填） | P2 | 同步重入闸（await 前置位）+3 例回归，变异 2 红 | **关闭** |
| D-B5-03（会话内配 key 后首条发送静默走规则路径） | P1 | 根因=ChatState 可用性副本与 connectivityProvider 双源不同步（批 1/3 遗留）；修法=删副本、`send()` 读唯一真相源；4 例回归含走查症状三联复现，变异 3 红；设备复验四断言全过（降级前缀/失败标记/语音置灰/恢复） | **关闭**（TC-B5-103 由 FAIL 转 PASS） |
| queue.dart 逃生口队列级标志（工程师中途发现，主理人授权修复） | P2 | Zone 方案（见上）；新增「外部并发 submit 不插队/嵌套直跑不死锁」回归 | **关闭**（并入 D-B4-01） |
| F2/F3/F4 弱断言用例（测试有效性审） | P2 | 手写期望表替代镜像断言、D3-3 收紧为确定性断言、分隔线用例改跨行中缝结构断言；均变异实证 | **关闭**（测试补强，不计 BUG 轮） |
| OBS-B5-01（清空全部数据后对话历史残留→模型主动提议补记） | 观察 | 设计如此（CHA-AC-08/09 归批 7「清空对话历史」）；跨清空语义交分析师在批 7 落地时裁定联动提示 | **登记**（RESULTS §3.3） |

三审发现汇总：正确性 7（1P1+1P2+5P3）、安全 3（全 P3 无阻塞）、测试有效性 11（1P1≡D-B5-01+3P2 弱断言+7P3/info）；
P3 级登记不修项（锚点反馈期间分隔线闪失 C3、权限会话粘性 C6/F-3、queue Zone 理论残余 C5 等）见各 REVIEW 文件。

## 三、设备走查结论（cycle RESULTS）

- **Wave 1（无 key，release `15aabc84`→D-B5-03 复验 `10664120`）**：14 PASS + 1 NOT-RUN（按计划）。
  权限主链全绿（弹窗→拒绝置灰+就地引导→**Kotlin handler 真效跳本应用详情页**→系统页开启→冷启动恢复）；
  麦克风 stage A 过（系统日志 rec update src:MIC + 录音提示条视觉）；无 key/断网/手打互斥置灰三态文案逐字符合
  （断网态由 D-B5-03 修复后复验闭环）；D-B4-01 功能面（导出 12 键逐键核验无密钥/写后导出/清空+冷启动不复活）；
  OBS-B4-01 行上沿/留白/分隔线命中+视觉对照批 4 基线无变化。
- **Wave 2（真 key，密钥文件直写——`--dart-define` 通道批 3 起已作废，TEST-PLAN 原前置过时已更正）**：
  key 前置探针 LLM 双模型+ASR 四句全过（发现 ASR 返回中文数字=产品真实形态）；真 LLM 冒烟 `13。`；
  **TC-B5-304 静音 PASS（真实 ASR 往返）**；TC-B5-305 键盘路径 manual 来源实锤。
- **BLOCKED 9 项**（200B+301~303/307~311）：宿主声音→AVD 麦克风通道被 macOS TCC 封死（无 bundle 的
  qemu CLI 静默拒绝；Sequoia 麦克风页无手动添加入口；三条供声路径+guest 内自回环实测全哑、输出方向正常）。
  **环境封锁非产品缺陷**；解除条件与判定链全档（RESULTS §3.2）；逻辑层 402 绿证据继续有效，不以 mock 冒充。
- key 纪律：真 key 仅经 shell 变量→密钥文件（等价用户设置页录入），不进源码/git/证据/构建产物；
  走查后已从设备清除并核验；AVD 已释放；主机音频设备/音量已还原；`~/.local/bin/fused-android-start`
  的 `-no-audio` 已移除（后续语音联调不再需要重复改）。

## 四、批 6 交接要点

1. **麦克风 BLOCKED 9 项**随批 8 真机矩阵 NR-1 一并解除（或上游出现注入通道时提前）；语音域设备面
   结论以逻辑层 402 绿+Wave 1/2 已实测部分为当前最强证据。
2. 批 6=通知/提醒+今日简报（PRO-AC-01~15）：`flutter_local_notifications` 23.0.3（compileSdk 37 前提
   已随批 0 落）、workmanager、免打扰窗口、boot、点击深链；设置行批 3 已建（AUX-AC-03/13 行为验收归本批）。
3. 带上纪律：双时钟链（批 4 裁定 B）、Riverpod 3 重试坑（provider 返回结果对象）、唯一真相源模式
   （D-B5-03 教训：派生状态副本必须有单一同步机制）。
4. OBS-B5-01 交分析师随批 7「清空对话历史」一并裁定。
5. 席位配置：三审+裁决官 4 席 `magpie/auto/glm-5.3`+`xhigh` 派发报「不支持所选思考档位」——本批按
   runtime 宿主适配通道以通用代理承载席位简报执行（记录在案）；**需用户经 fused-team-console 管线修复**
   （thoughtLevel 降档或换型）后方可恢复原席派发。
