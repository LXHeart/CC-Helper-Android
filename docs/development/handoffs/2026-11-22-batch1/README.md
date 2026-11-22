# 批 1 交接记录 · 对话闭环（2026-11-22）

| 项 | 值 |
|---|---|
| 批次 | 批 1：对话闭环（消息流/输入区/发送排队/降级/规则兜底/SSE 客户端 mock 联调） |
| 执行 | 客户端席「跑得顺」（实现+测试，两轮：交付+断言修复）+ 主理人（AVD MCP 走查、性能首证、缺陷裁定）|
| 依据 | development-plan.md §4 批 1 行、§3 C-3/C-7；需求 agent-chat.md 2026-11-22-2 |
| 关联 AC | CHAT-AC-01/03~06/16/17/19/21 + CHAT-AC-07 半边（可认+覆盖外侧）；CHAT-AC-02 机制侧附带 |

## 实现与测试（客户端席）

- 消息流（分页头/气泡/回到最新+角标/SelectableText 系统菜单）、输入区（44→120 多行/计数/超限保留/空态禁发/麦克风槽置灰）、SerialSendQueue 排队（同条重试/放弃取消）、降级状态机+横幅三态、规则引擎（记账/体重句式+覆盖外如实说明+密钥不明文+范围外引导）、dio SSE 自解（tool_calls 透传不执行、错误分类、无 key 零请求）。
- `flutter analyze` 0 问题；`flutter test` **70/70 绿**；**integration_test 设备实跑 2/2 绿**（修复后）；守卫 142 令牌一致+0 裸色。零新增依赖。
- 断言缺陷修复记录：集成测试曾全局搜「连接不上服务」误伤规则接管回复——主理人裁定应用行为符合 CHAT-AC-26（标失败可重试+规则兜底接管同屏），断言收窄到 DegradationBanner 子树+高度校验；同模式加固 chat_widget_test 3 处。业务代码零行为变更。

## 主理人 AVD 实测（profile 包，Fused_Android_API_36）

- 冷启动 TotalTime：**3203ms**（首启）/ **2000ms**（热缓存）
- MCP 走查（DOM 通道证据）：无 key 冷启动全要素 ✓（横幅/空流引导/去设置/麦克风槽/空态禁发）；键盘 inset ✓（输入区 y2193→1373 随 IME 升起，CHAT-AC-21）；草稿保留 ✓（关键盘后文本仍在，CHAT-AC-19）；ASCII 发送→覆盖外如实说明应答 ✓（CHAT-AC-07 覆盖外侧）；发送后清空+禁发 ✓；长按选择焦点 ✓
- 帧/内存基线（**记录非阈值判定**，口径留批 8）：36 帧 janky 7（19.44%）、p50 17ms/p90 48/p95 150/p99 550ms；PSS 134MB（Java 13/Native 31）
- 截图证据（本目录）：01-nokey-cold-start / 02-keyboard-inset / 03-longpress-paste-menu / 04-longpress-selection-menu——**均未经视觉目验（本会话模型无图像输入），留 L2 待有视觉能力席位**
- 已知环境限制：MCP type_keys 中文 IME 注入不可用（非应用缺陷；中文路径由集成测试覆盖）

## 产物指纹

- profile：`cc_helper_app/build/app/outputs/flutter-apk/app-profile.apk`（86,845,960 B，sha256 `9f71bd4f...bc0cfc`——修复后重建）
- debug：同目录 `app-debug.apk`（212,737,795 B，sha256 `ca623823...445d88`）

## 遗留与移交

1. **真实 key SSE 联调（AF-2）**待用户测试 key；命令 `flutter run --profile --dart-define=CC_HELPER_LLM_KEY=sk-xxx -d emulator-5554`（建议性能实测后做，避免包被覆盖）
2. **批 2 双写风险**：规则接管已解析+重试 LLM 成功可能双落库——TODO 双落点（chat_controller.dart `_ruleFallbackReply` 调用点 / serial_send_queue.dart retry() 注释），批 2 设计必须消解（候选：规则只解析不执行、或消息级已执行标记+幂等键 TOOL-AC-21）
3. L2 视觉欠账（含 4 张走查截图）待视觉席位；CHAT-AC-18 工具栏视觉属其范围
4. 会话历史/落库为内存态（批 2 storage 接管）；SSE 夹具为合成件（真 key 后补真实抓包复核）
5. 设备状态：AVD 批 1 收尾后已关闭；无服务/容器遗留
6. QA 批 1 测试计划见 `docs/testing/batch1-chat-test-plan.md`（43 检查项/18 步执行计划，V 组补验并入批 2 AVD 会话执行）

## 主理人裁定与补档（2026-11-22，回应 QA 批 1 计划 D-01/D-02）

**D-01 口径裁定（CHAT-AC-06「输入不丢」）**：= **已发送消息内容经失败/重试/放弃不丢**（消息在流中带原文、同条重试），**不是**「失败后回填输入框」。依据：AC 原文「消息**入流**并标失败，给重试/放弃；输入不丢」——内容已随消息入流，重试链路不丢内容；原型同口径（就地失败+重试不丢）。现实现正确；需求侧下次触碰 agent-chat.md 时由分析师加一行括注消歧。

**D-02 文本证据补档**（主理人走查 DOM 快照，AVD Fused_Android_API_36 / profile 包 / 2026-11-22；截图补拍并入批 2 MCP 会话）：
- 发送后清空禁发：发送成功后元素树 `EditText text="" `、发送钮 `"enabled":false`（快照见会话记录）
- 草稿保留（CHAT-AC-19）：关键盘（BACK）后元素树 `EditText text="hello 123"`，发送钮 enabled——内容跨键盘开关保留
- 覆盖外应答（CHAT-AC-07）：发送 "hello 123" 后 agent 消息=「这句我暂时理解不了，怕记错不乱猜。可以换成固定句式（例如「记一笔午餐 35」），也可以去数据中心核对，或到设置配置密钥后使用完整对话。」
- 长按选择菜单（CHAT-AC-18 机制侧）：长按 agent 消息后该节点进入 focused 态（SelectableText 生效）；浮层工具栏不在 a11y 树暴露，视觉确认留 L2（截图 04 现名实不符，批 2 会话重拍归档）
- 性能基线数字见上文「帧/内存基线」节；QA 计划 P.1 性能达标判定维持 NOT-VERIFIED（阈值未收口，批 8 定）
