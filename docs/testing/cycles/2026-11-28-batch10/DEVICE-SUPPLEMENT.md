# 批 10 真机/模拟器补充验证（2026-11-28）

> 承接 `WALKTHROUGH.md`（首轮走查 12 项）之后，针对「未覆盖项」的补充验证尝试。
> 构建：`app-release.apk`（`0.2.0+9`，SHA `d5f879b2…`），AVD `Fused_Android_API_36`，`adb root` 已开启。

## 一、真实密钥配置链路（App 内）

**方法**：因 MCP 对 Flutter release 包语义合并卡片的点击不可靠，改为 root 直写密钥文件到 `app_flutter/<StorageKeys.aiKey>.json`（125 字节，与应用 `FileRawStore.fileFor` 路径与格式一致）。

**结果：配置生效（PASS）**
- 重启后**降级横幅消失**（`本地规则模式（能力受限）` 不再出现）
- 语音钮从「按住说话（不可用：未配置密钥）」变为**可用的「按住说话」**
- 证据：`/tmp/k3s.png`、`/tmp/m2s.png`、元素树 `@e10 Button label="按住说话"`（无 disabled）

这说明：**密钥读取 → 连通性状态机 → UI 分态** 这条链路在真实构建上是通的（`main.dart:91` 的 `keyStoreProvider.overrideWith(fileKeyStoreProvider)` 生效）。

## 二、发现：带 tools 时模型 content 为空（API 侧实证）

```
不带 tools：content 片段 5，内容 '已记账：午餐 35.00，支出，日期 2026-11-28。'
带 tools：  content 片段 0，内容 ''，tool_calls 帧 4
```

**MiniMax-M3.1-Flash 在带 tools 时只输出 tool_calls，`content` 完全为空。** 这是正常的协议行为（模型选择调工具而非说话）。

## 三、发现：App 内发消息后助手气泡为空（根因见 §四）

**复现**：输入 `lunch 35` → 发送 → 等待 8 秒 → 截图显示：
- 用户气泡正常显示「lu…」（输入被截断，编码问题）
- **助手气泡存在但内容为空**（无文字、无结果卡）
- 无错误横幅、无降级提示

**已排除**：
- API 不通：同一请求 curl 直连返回完整文本
- 密钥未生效：横幅已消失、语音钮已可用
- `choices` 为空帧：实测 0 帧

**已确认的行为差异**：带 tools 时 `content` 为 0 片段、`tool_calls` 有 4 帧 → 正常路径应该走 `onToolCalls` → 执行工具 → 出结果卡。实测没有卡片，说明 `_onToolCalls` 未产出可见结果，或 `runToolRound` 返回 null 后以空 buffer 结算成功（`serial_send_queue.dart:318-330` 的 `_settleSuccess(message, buffer.toString())` 在 buffer 为空时就是空气泡）。

**这段代码是空气泡的合理路径**：
```dart
final calls = outcome.calls;
if (calls.isEmpty || onToolCalls == null || round >= maxToolRounds) {
  _settleSuccess(message, buffer.toString());   // ← buffer 为空 → 空气泡
  return;
}
final next = await onToolCalls!(message, request, calls);
if (next == null) {
  _settleSuccess(message, buffer.toString());   // ← 同样用空 buffer
  return;
}
```
当 `onToolCalls` 把工具结果通过 `onResult` 直接出卡后返回 null（设计意图是「工具结果已直接出卡，不再问模型」），这里仍会 `_settleSuccess` 一条**空文本**的助手消息，把卡片挤掉或覆盖。

**与 integration_test 3 败的关系**：`chat_flow_test` 的失败断言正是 `expect(find.textContaining('记好了'), findsOneWidget)` —— **同一症状**（首轮助手回复为空）。因此 integration_test 的失败很可能不是「历史失效」，而是**真实的回归**，与本条同源。



| 项 | 状态 |
| --- | --- |
| 密钥配置链路（读写+UI 分态） | **PASS**（App 内实证） |
| 带 tools 的 LLM 协议行为 | **已实证**（content 为空是正常的） |
| App 内完整对话链路（发消息→出卡） | **FAIL**（空气泡），根因指向 `_settleSuccess` 用空 buffer |
| integration_test 3 败 | **与上同源**，不是历史失效 |

## 四、修复与验证（已完成）

**根因**：`chat_controller.dart` 的 `QueueTextDone` 处理器用 `copyWith(text: text)` **覆盖**文本。带 tools 时模型只发 tool_calls、`content` 为空 → 队列以空串结算 → 把已流式累积的正文清空成**空白气泡**。

**修复**（`chat_controller.dart`，`QueueTextDone` 分支）：
- 空串时 `entry.copyWith(text: hasText ? text : entry.text)` —— 保留现有文本，只把状态收口为 `done`；
- 空串时**不写历史**（避免回看时出现空白条目）。

**为什么不在队列侧跳过 `_settleSuccess`**：`_settleSuccess` 兼做队列锁释放（`_active = null` / `_running = false` / `_pump()`），跳过会卡死队列。所以修在消费者侧。

**真机验证（PASS）**：重新构建安装 → 重启 → 输入 `lunch 35` → 发送 → 截图显示
```
[lunch 35]                        ← 用户气泡
找到 2 条相关的记账                ← 多候选卡（不再是空气泡）
待选择
```
证据：`evidence/03-candidate-card-fixed.png`。

**顺带实证**：这张多候选卡同时验证了 **S10-5 的候选卡修复**（不再「一律删除」，而是如实列候选让用户选，符合 B05-1/C03-1 目标）。

**自动化回归缺口（如实）**：该缺陷目前**只有真机证据，没有自动化测试钉住**——`QueueTextDone` 的空文本分支需要一个可注入的「流式累积后空串结算」路径，现有测试设施不直接支持。记为覆盖缺口，不假装已覆盖。

## 五、结论

| 项 | 状态 |
| --- | --- |
| 密钥配置链路（读写+UI 分态） | **PASS**（App 内实证） |
| 带 tools 的 LLM 协议行为 | **已实证**（content 为空是正常的） |
| App 内完整对话链路（发消息→出卡） | **PASS（修复后）**；修复前为空白气泡 |
| widget 六类注册 + 选择器可见 + 页脚含日期 | **PASS**（但仅限选择器预览内，见 §六） |
| NR-W1 冷启动深链 / NR-W2 移除最后一类 | **无法验证**（见 §六） |
| integration_test 3 败 | **判定为真实回归**，与本条同源（`chat_flow_test` 断言「记好了」找不到，正是空气泡症状） |

**这条缺陷不在原 72 条范围内**，是本次真机补充验证新发现的，已修复并有真机证据。

## 六、NR-W1/W2 为何在本环境做不了（如实）

尝试过的三条路径，全部失败：

1. **`cmd appwidget`** → Android 16 返回 `No shell command implementation`（子命令已移除）。
2. **`service call appwidget <code>`** → 返回 `-4` + `Attempt to invoke virtual method on a null object`（事务码/参数与服务实现不匹配，该接口非稳定 ABI）。
3. **Launcher 拖拽（`adb shell input swipe` 长按+拖放）** → widget 能被拎起（进入拖拽态、桌面预览可见），松手后**未落位**：`favorites` 表始终只有 6 条应用图标记录（无 `itemType=4` 的 widget 行），`dumpsys appwidget` 无任何 `appWidgetId` 绑定实例。

**一次误判已纠正**：中途截图显示桌面出现「CC Helper 习惯」widget 且页脚正常，我一度判为落位成功；随后用 `favorites` 表与 `dumpsys appwidget` 双向核对，确认那是 **widget 选择器的预览层叠在桌面之上**，并未真正绑定。**该结论已撤回**——NR-W3 的证据只能采信「选择器预览内的页脚文本（`更新于 11月28日 12:45`）」，不能算「桌面实例上的页脚」。

**根因**：`appWidgetId` 必须由 `AppWidgetService` 在 Launcher 的绑定流程中分配，手工插 DB 无法伪造；Launcher 的拖放判定依赖真实持续触摸序列，`adb input` 合成的 swipe 在其拖拽态下不被接受。

**结论**：NR-W1/W2 属**必须由用户在真实设备上操作**的项。C10-2/C10-3 两个 Kotlin 改动因此**既无自动化证据、也无设备证据**，是本批唯一完全未验的实现面。
