# CC 现状底稿：对话页

核对时刻：2026-12-07 20:20（北京时间）。基线是仓库 HEAD `1fe9f71e` 加当时工作区的未提交改动。本底稿只做静态读码：没有运行 flutter analyze／test／build，没有装包，没有上设备；文中「有」「没有」指代码里写没写，不代表真机表现已验收。范围是对话页本身（消息列表与气泡、输入区的文字／语音／附件状态、结果卡与确认交互、滚动与回到最新、会话历史），不含各数据域结果卡的业务内容。行号以核对时刻为准：`chat_page.dart`、`result_card.dart`、`cards.dart`、`chat_composer.dart` 当天 18～20 点刚被其它会话改过，之后还可能漂移。

## 一、结论先行

1. **页面形态**：无顶栏的消息流，下面是常驻钉底的单行胶囊输入。左端相机钮；中间点按打字、长按说话；右端空稿时是加号，有文字或附件时换成发送钮。没有「点一下升起输入面板」的悬浮按钮。语音松手即入流，识别文字追加到同一条消息；录音真正开始时按设置给一次触感。依据：`cc_helper_app/lib/chat/chat_page.dart:327-532`、`cc_helper_app/lib/chat/widgets/chat_composer.dart:532-651`、`cc_helper_app/lib/chat/capsule_state.dart:39-46`、`cc_helper_app/lib/chat/chat_controller.dart:600-665`、`cc_helper_app/lib/chat/widgets/chat_composer.dart:379-391`。
2. **结果卡与确认门齐全**：卡片只有 `CardPayload` 一个模型。删除、清空这类不可逆操作先出待确认卡，只认卡上按钮带出的确认单，执行后原卡原地变成结果卡；历史里的卡只读，不恢复动作。依据：`cc_helper_app/lib/agent/cards.dart:235-362`、`cc_helper_app/lib/agent/cards.dart:369-507`、`cc_helper_app/lib/chat/chat_controller.dart:1839-1914`、`cc_helper_app/lib/agent/confirmations.dart:50-99`。
3. **滚动与历史**：冷启动无动画直达最新；上滚每次加载 50 条更早消息并保持阅读位置；离底 80dp 以外出现单个浮动圆钮并带未读角标；时间戳按「每组用户消息 + 跨自然日」以居中分割行呈现。依据：`cc_helper_app/lib/chat/chat_page.dart:88-101`、`cc_helper_app/lib/chat/chat_page.dart:260-304`、`cc_helper_app/lib/chat/chat_page.dart:876-894`、`cc_helper_app/lib/agent/chat_history.dart:258-277`。
4. **BJ-24 复核为部分已有，上一轮说法准确**。CC 的输入栏本来就常驻底部，不需要「升起」；附件与语音入口已在胶囊里；日期／清单／标签／优先级的属性快捷条没有，清单与优先级也还不是待办的数据字段。要补就得改 AD-044 定下的胶囊布局，属需用户裁决，不是可直接实施项。
5. **上一轮调研之后对话区新增三处**：「日常安排」导航别名（`cc_helper_app/lib/chat/nav_intent.dart:95`）、录音起始触感（AD-054）、待办与习惯卡上的「完成／撤销完成／打卡／撤销打卡」快捷操作。最后一处是 20:07～20:08 写入工作区的未提交代码，决定表没有对应条目，测试目录里搜不到引用，属在途改动。

## 二、能力清单

| 能力 | 入口与路径 | 实现位置 | 备注 |
| --- | --- | --- | --- |
| 无顶栏页面外壳 | 冷启动第一屏；页面内没有 AppBar，状态栏样式由本页接管 | `cc_helper_app/lib/app.dart:74`；`cc_helper_app/lib/chat/chat_page.dart:327-532` | AD-044 用户要求；原顶栏的设置、数据中心、清空入口改走对话命令与设置页 |
| 顶部品牌浮层 | 有消息时顶部正中一枚 84dp 品牌图，点开入口页；降级横幅在场时下移 72dp；空态不挂 | `cc_helper_app/lib/chat/chat_page.dart:476-504`、`:628`、`:636-641`；`cc_helper_app/lib/chat/widgets/brand_mascot_overlay.dart:27-50`；`cc_helper_app/lib/brand/brand_card.dart:44-76` | AD-049；图标可在设置里换图（AD-054，`docs/android/history/decisions.md:66-72`）；浮层压住首条消息是用户取舍 |
| 空态引导 | 没有用户消息且历史读取成功时显示：品牌整卡（88dp，可点进入口页）、「我是 CC」、副标、3 张例句卡、入口提示行、「今天」「个人记忆」两个文字钮；无密钥时另有规则模式说明、隐私行和「去设置」 | `cc_helper_app/lib/chat/chat_page.dart:1007-1136`；`cc_helper_app/lib/chat/starter_scenarios.dart:19-33`；`cc_helper_app/lib/chat/widgets/starter_scenarios.dart:6-14` | 例句卡只把句子回填草稿，不直接发送 |
| 消息气泡 | 消息流里的每条消息 | `cc_helper_app/lib/chat/widgets/message_bubble.dart:140-294` | 用户消息蓝底靠右，最大宽为内容宽的 76% 且不超过 300（`:154`）；agent 消息为通栏浅灰块；正文可长按选择（`:201-208`）；无头像、无逐条时间戳（`:277-278`、`:292-293`） |
| 分组时间戳 | 每组用户消息上方与跨自然日处 | `cc_helper_app/lib/chat/chat_page.dart:88-101`、`:722-745`、`:685-698` | 居中分割行；今天与昨天显示「今天 HH:mm」「昨天 HH:mm」，更早显示「N月N日 HH:mm」；AD-047 |
| 失败、排队、放弃态 | 用户气泡下方 | `cc_helper_app/lib/chat/widgets/message_bubble.dart:212-246`、`:262-276`、`:357-412`；`cc_helper_app/lib/chat/chat_controller.dart:848-884`、`:890-943` | 失败显示原因与「重试」「放弃」；排队中显示「排队中」，放弃后显示「已放弃」；语音失败的条目不提供重试（`:361`） |
| 语音消息气泡 | 语音提交后的那条用户消息 | `cc_helper_app/lib/chat/widgets/message_bubble.dart:182-199`、`:247-261`、`:296-322` | 条目头是语音图标加时长；处理中显示「正在转成文字…」；没有可用文本时显示「语音未能处理」与一句指引 |
| 消息内附件行 | 带附件的用户消息正文上方 | `cc_helper_app/lib/chat/widgets/message_bubble.dart:177-181`、`:327-354`、`:51-118` | 只读的一行（缩略图或类型图标加文件名）；缩略图组件与输入区共用 |
| 胶囊输入栏 | 常驻消息流下方 | `cc_helper_app/lib/chat/widgets/chat_composer.dart:469-667`、`:532-651`、`:580-602`；`cc_helper_app/lib/chat/widgets/composer_capsule.dart:9-31` | 左相机钮、中输入区、右槽位；最小高 58；多行输入，高度到上限后内部滚动（`cc_helper_app/lib/chat/composer_rules.dart:46`）；提示语「发消息或按住说话」；胶囊下方一行免责文案（`:654-665`） |
| 右槽位切换 | 输入过程中 | `cc_helper_app/lib/chat/capsule_state.dart:39-46`；`cc_helper_app/lib/chat/widgets/chat_composer.dart:636-648` | 空稿且无附件显示加号（添加文件）；有文字或附件显示发送钮 |
| 字数规则与超限提示 | 输入超过 1800 字起 | `cc_helper_app/lib/chat/composer_rules.dart:36-46`、`:162-178`；`cc_helper_app/lib/chat/widgets/chat_composer.dart:515-531`；`cc_helper_app/lib/chat/chat_page.dart:128`、`:440-453` | 上限 2000 字；超过 1800 显示计数；超限时胶囊正上方出现「超出上限，请精简」且不能发送；带附件时空白也可发送 |
| 草稿保留 | 切到其它页再回来 | `cc_helper_app/lib/chat/chat_controller.dart:528-532`；`cc_helper_app/lib/chat/chat_page.dart:458-460`；`cc_helper_app/lib/chat/chat_state.dart:191-192` | 草稿不跨冷启动 |
| 发送与对话命令 | 点发送钮或键盘发送 | `cc_helper_app/lib/chat/chat_controller.dart:553-596`；`cc_helper_app/lib/chat/nav_intent.dart:60-89`、`:91-97`、`:114-116`；`cc_helper_app/lib/chat/chat_page.dart:565-578`、`:599-602` | 先做本地文法识别：打开设置、数据中心、今天、个人记忆及其别称命中时只跳转，不入流、不写历史；带附件时不识别命令；无密钥与离线可用 |
| 处理中排队 | 发送后 | `cc_helper_app/lib/chat/chat_controller.dart:1543-1558`、`:1655-1707`；`cc_helper_app/lib/chat/chat_page.dart:682`；`cc_helper_app/lib/chat/widgets/processing_indicator.dart:23-65` | 用户条目先入流，模型开始应答后在末尾显示「正在处理…」；处理中仍可继续输入与发送；模型只调工具没有文字时气泡显示「（已执行操作，见下方卡片）」（`cc_helper_app/lib/chat/chat_controller.dart:1694-1707`、`:2788`） |
| 失败与降级 | 无密钥、断网、模型失败时 | `cc_helper_app/lib/chat/chat_controller.dart:1574-1632`、`:2076-2158`、`:1047-1058`；`cc_helper_app/lib/chat/widgets/degradation_banner.dart:46-117`；`cc_helper_app/lib/chat/chat_page.dart:504-513`、`:609-619` | 顶部降级横幅：无密钥给「去设置」，断网或降级给「重试」；模型失败就地标失败并转本地规则回复；规则模式下打字说「确认」不放行删除，只提示点卡上按钮（`cc_helper_app/lib/chat/chat_controller.dart:2098-2109`） |
| 长按语音与录音浮层 | 在输入区按住 | `cc_helper_app/lib/chat/widgets/chat_composer.dart:287-348`、`:543-632`；`cc_helper_app/lib/chat/composer_rules.dart:27-34`；`cc_helper_app/lib/chat/voice_hold_tracker.dart:104-150`；`cc_helper_app/lib/chat/voice_input.dart:191-243`、`:253-287`、`:318-406`；`cc_helper_app/lib/chat/chat_controller.dart:600-665`；`cc_helper_app/lib/chat/chat_page.dart:517-528`、`:582-593`；`cc_helper_app/lib/chat/widgets/voice_recording_overlay.dart:72-195` | 长按到系统阈值才开始录；上滑 56dp 进入「松手取消」，回落到 32dp 内恢复；到 60 秒自动结束；松手先把语音消息插入消息流，再识别整理并把文字补到同一条；取消不发消息；AD-045 |
| 录音起始触感 | 录音真正开始时 | `cc_helper_app/lib/chat/widgets/chat_composer.dart:379-391`；`cc_helper_app/lib/settings/voice_haptics.dart:7`、`:38`、`:119` | 每次录音触发一次，强度分关闭／轻／中／强，默认中档；AD-054 |
| 语音不可用时的提示 | 无密钥、离线、麦克风权限被拒、输入框已有手打文字时长按 | `cc_helper_app/lib/chat/composer_rules.dart:61-76`、`:104-121`；`cc_helper_app/lib/chat/widgets/chat_composer.dart:444-459` | 不启动录音，用 4 秒浮动提示说明原因；权限被拒时提示带「去设置」 |
| 拍照与单文件附件 | 胶囊左端相机钮；空稿时右端加号 | `cc_helper_app/lib/chat/widgets/chat_composer.dart:222-228`、`:231-237`、`:244-275`、`:708-816`；`cc_helper_app/lib/chat/capsule_state.dart:11` | 相机钮调系统相机，加号调系统文件选择器；一次一个附件，再选即替换（`:267-271`）；胶囊上方出现附件条，可移除（`:797`）；可加类型与拒绝规则见 AD-044 |
| 结果卡呈现 | agent 消息下方的卡片 | `cc_helper_app/lib/chat/widgets/result_card.dart:25-65`、`:74-146`、`:192-240`、`:263-282`、`:449-561`；`cc_helper_app/lib/agent/cards.dart:235-321` | 卡头是模块徽章、模块名与状态胶囊；字段默认最多 3 行，可展开（CHAT-AC-18，`docs/android/requirements/agent-chat.md:180`）；失败卡带 1dp 危险色描边（`:82-94`）；卡片通栏，不用气泡包裹 |
| 卡片动作 | 卡片底部的动作行 | `cc_helper_app/lib/chat/chat_page.dart:897-959`；`cc_helper_app/lib/chat/chat_controller.dart:1920-1964`；`cc_helper_app/lib/agent/card_helpers.dart:62-96`；`cc_helper_app/lib/chat/widgets/result_card.dart:626-741` | 查看进数据中心详情；修改直接打开这条记录的本地表单，保存后进详情；删除走确认门；另有撤销、复制；动作同排，放不下整体换行 |
| 待确认卡与确认门 | 删除、清空等不可逆操作之前 | `cc_helper_app/lib/agent/card_helpers.dart:99-127`；`cc_helper_app/lib/chat/chat_controller.dart:1839-1868`、`:2014-2070`、`:2198-2220`；`cc_helper_app/lib/agent/confirmations.dart:50-99`；`cc_helper_app/lib/chat/widgets/result_card.dart:584-617` | 卡上写明问句、范围与不可逆提示，按钮为「取消」「确认执行」；确认后原卡原地变为结果卡；取消后原卡变「已取消」；AD-007、AD-041 |
| 多候选卡 | 模型需要用户在几条记录里选一条时 | `cc_helper_app/lib/agent/card_helpers.dart:130-151`；`cc_helper_app/lib/chat/widgets/result_card.dart:449-561`；`cc_helper_app/lib/chat/chat_page.dart:850-854`、`:931-938`；`cc_helper_app/lib/chat/chat_controller.dart:1979-1993` | 单选行加「确定」；选中后按发起时的工具重放 |
| 待办与习惯卡上的快捷操作（在途） | 成功的待办／习惯结果卡与查询卡底部，或卡内带记录编号的行下方 | `cc_helper_app/lib/chat/widgets/record_quick_actions.dart:37-49`、`:78-110`、`:113-166`、`:186-219`；`cc_helper_app/lib/agent/cards.dart:297-321`；`cc_helper_app/lib/chat/chat_page.dart:860-866`；`cc_helper_app/lib/chat/widgets/result_card.dart:142-144`、`:457-464`、`:557` | 显示「当前：已完成／未完成」或「今天已打卡／未打卡」，以及「完成／撤销完成」「打卡／撤销打卡」；按钮始终按当前本机记录渲染；原记录已删除时只显示「原待办已不存在」；待办撤销受 15 秒窗口约束；历史卡也保留该引用，披露改为「卡片保留当时的结果，下方操作以当前记录为准。」（`cc_helper_app/lib/agent/cards.dart:416-421`） |
| 撤销硬窗口 | 待办完成卡上的「撤销」 | `cc_helper_app/lib/chat/chat_page.dart:70`、`:821-838`、`:1179-1230` | 15 秒内可点，超时置灰并提示去数据中心编辑；AD-032、AD-034 |
| 冷启动定位 | 进入对话页 | `cc_helper_app/lib/chat/chat_page.dart:175-199`、`:288-304`；`cc_helper_app/lib/chat/chat_controller.dart:946-948` | 读完第一页历史后无动画直达最新一条，最多校准 3 次 |
| 上滚加载更早 | 消息流向上滚到距顶 80dp 内 | `cc_helper_app/lib/chat/chat_page.dart:260-275`、`:961-1002`、`:1164-1173`；`cc_helper_app/lib/chat/chat_controller.dart:951-1034`；`cc_helper_app/lib/agent/chat_history.dart:258-277` | 每页 50 条；加载后保持阅读锚点；顶部显示「正在加载更早消息…」「没有更早的消息了」或读取失败原文 |
| 回到最新浮钮与未读角标 | 离底 80dp 以外时出现在输入区上方正中 | `cc_helper_app/lib/chat/chat_page.dart:260-275`、`:316-324`、`:332-376`、`:432-436`、`:876-894`；`cc_helper_app/lib/chat/widgets/scroll_to_latest_fab.dart:42-122`；`cc_helper_app/lib/chat/chat_controller.dart:1037-1063` | 单个圆钮，视觉 40、热区 44；点按 200ms 动画回到底部并清未读；不在底部时新到的回复计入未读，超过 9 显示 9+；AD-048 |
| 通知点击落点 | 点物品到期通知 | `cc_helper_app/lib/chat/chat_page.dart:226-257`、`:380-383`、`:766-811`；`cc_helper_app/lib/chat/chat_controller.dart:2464-2492` | 滚动到对应结果卡并高亮 2 秒；待办提醒通知不进对话，直接去本地详情（AD-025） |
| 会话历史 | 自动 | `cc_helper_app/lib/chat/chat_controller.dart:958-1034`、`:2332-2381`；`cc_helper_app/lib/agent/chat_history.dart:212-232`、`:233-277` | 单一持续会话，本机独立键存储、不进备份；追加为读改写整份并串行；读取失败如实报错，不显示成空会话 |
| 清空对话历史 | 设置页「数据」组 | `cc_helper_app/lib/settings/settings_page.dart:1047-1053`、`:1269-1285`；`cc_helper_app/lib/chat/clear_chat_history.dart:27-37`、`:60-99`、`:124-133`；`cc_helper_app/lib/chat/chat_controller.dart:669-708` | 对话页上没有入口；强确认写明只清对话、不动业务数据；清后保留草稿并清附件缓存；AD-044 |
| 回前台扫描与简报 | 进入对话页与回到前台 | `cc_helper_app/lib/chat/chat_page.dart:175-199`、`:212-216`；`cc_helper_app/lib/chat/chat_controller.dart:2495-2500` | 进入时触发到期扫描并按需发今日简报卡（AD-008）；简报内容属数据域，不在本底稿范围 |

## 三、约束

### 现行决定（改动其中任何一条都要先过用户）

- AD-002 对话为主界面（`docs/android/history/decisions.md:8`）；AD-005 人设为暖管家（`:11`）；AD-007 记录类直接落库、卡片可改，删除与清空始终走确认门（`:13`）。
- AD-009 首期单会话、历史不进备份、上下文最小化、不设纯本地开关（`:15`）。
- AD-010 ③ 与 AD-012 ④ 的「清空对话历史放对话顶栏溢出菜单」已被 AD-044 替代，入口在设置页「数据」组（`:16`、`:18`、`:50`）。
- AD-011 语音纳入首期并依赖密钥与网络（`:17`）；AD-012 的处理中排队、横屏不支持、长按复制走系统菜单、录音 60 秒上限、打字与语音互斥（`:18`）；AD-013 技术栈 Flutter、识别用云端 MiniMax asr-1.0（`:19`）。
- AD-025 待办提醒通知的正文点击进本地详情、不跳对话（`:31`）。
- AD-032 与 AD-034 待办撤销完成为 15 秒硬窗口（`:38`、`:40`）；AD-038 ③ 模型只调工具时气泡显示占位文案（`:44`）；AD-039 ① 打字对话产生的记录来源记为 chat（`:45`）。
- AD-041 确认门只认确认卡事件注入的确认单编号，文字里的「确认」不构成授权（`:47`）。
- AD-044 对话页去顶栏、底部胶囊输入栏、语音整理后直发、对话命令跳转、拍照与单文件附件（`:50`）。其中手势阈值、整理实现和附件交互五条在该条里仍标为主控默认、待用户裁决或确认；有稿时长按重录不承诺。
- AD-045 语音松手立即提交与录音浮层，输入框下不再放状态提示行（`:51`）。
- AD-046 方向 C，对话页无头像、时间戳为居中分割行（`:52`）；AD-047 每组消息上方显示居中时间（`:53`）；设计方向六条原则见 `docs/android/design/android-design-direction.md:16-23`。
- AD-049 品牌浮层固定顶部正中、不避让遮挡、无文字、点开入口页（`:54`）；AD-048 回到最新浮钮为单个浮动圆钮（`:55`）；AD-028 的位移避让口径由 AD-048 承接（`:34`）。
- AD-051、AD-052 竞品借鉴的口径：重点借鉴功能、全局样式统一；未批准清单、优先级等扩展；原「今天」路由与命令保持兼容（`:58`、`:60`）。
- AD-054 长按语音的触感强度可调（关闭／轻／中／强，默认中），对话顶部图标与头像可在设置里换图（`:66-72`）。
- 产品原则 OV-1 到 OV-7（`docs/android/requirements/overview.md:119-125`）；共享交互模式：键盘与安全区、深链落点、长按复制、返回与状态保持（`docs/design/design-spec.md:347-368`）。

### 明确不做

- 账号、云同步、多人共享、管理后台、后端服务（`docs/android/requirements/overview.md:55`）。
- 消费评价与预算、健康建议与评价性结论（`:56`）；kit 在线解析、联网数据、AI 识别类工具与插件市场（`:57`）；横屏布局首期不支持（`:59`）。
- 不新增 LLM 服务商之外的网络依赖；语音整理与对话附件都只发给用户已配置的同一服务商（`:60`）。
- 不做通用聊天助手，范围外话题说明边界并引回任务（PE-4，`docs/android/requirements/agent-chat.md:93`）。

### 平台限制

- 语音识别依赖云端服务：没有密钥、离线、麦克风权限被拒时不录音，只用一句浮动提示说明原因（`cc_helper_app/lib/chat/composer_rules.dart:104-121`、`cc_helper_app/lib/chat/widgets/chat_composer.dart:444-459`）。
- 对话附件内容随当轮请求出网到用户配置的服务商；规则模式读不了附件（`docs/android/history/decisions.md:50`）。
- 流式逐字输出是可选增强，不作承诺（`docs/android/requirements/agent-chat.md:48`）。
- 键盘弹出时输入区须整体位于键盘上方（`docs/android/requirements/agent-chat.md:183`、`docs/design/design-spec.md:349`、`cc_helper_app/lib/chat/widgets/chat_composer.dart:496-499`）。
- 待办提醒通知的正文点击不进对话（AD-025，`docs/android/history/decisions.md:31`）。

### 与其它区域的耦合

- 入口页：顶部浮层与空态品牌卡都进入口页，共用同一个 Hero 标签（`cc_helper_app/lib/chat/chat_page.dart:499-501`、`:1020-1032`、`cc_helper_app/lib/brand/brand_card.dart:35`）。
- 数据中心：卡片的「查看」进详情，「修改」打开原记录的本地表单（`cc_helper_app/lib/chat/chat_page.dart:903-930`）；在途的卡片快捷操作直接调用待办、习惯命令（`cc_helper_app/lib/chat/widgets/record_quick_actions.dart:8-13`、`:85-94`）。
- 设置页：对话命令「打开设置」、无密钥引导的「去设置」、降级横幅的「去设置」，以及「清空对话历史」入口（`cc_helper_app/lib/settings/settings_page.dart:1047-1053`）。
- 今天页与个人记忆页：对话命令、空态文字钮和简报卡的跳转动作为它们导流（`cc_helper_app/lib/chat/chat_page.dart:898-901`、`:1101`）。
- 通知与桌面小组件：物品到期通知深链进对话并定位卡片（`cc_helper_app/lib/chat/chat_page.dart:226-257`）。
- 令牌与图标：颜色、圆角、投影一律走令牌，图标走线性图标件（`cc_helper_app/lib/tokens/app_tokens.dart:221`、`cc_helper_app/lib/widgets/line_icons.dart:198`）。

## 四、可复用的现成件

| 现成件 | 位置 | 说明 |
| --- | --- | --- |
| 输入区整体 | `cc_helper_app/lib/chat/widgets/chat_composer.dart:37` | ChatComposer；录音、识别、整理器与各类回调都可注入，换页面也能挂 |
| 输入规则纯函数 | `cc_helper_app/lib/chat/composer_rules.dart:83-90`、`:104-121`、`:162-178` | 草稿来源、语音阻断原因、可否发送；常量在 `:27-46` |
| 右槽位与附件文案 | `cc_helper_app/lib/chat/capsule_state.dart:39-46`、`:68-92` | 空稿显示加号还是发送钮；附件副标与大小文案 |
| 胶囊外壳 | `cc_helper_app/lib/chat/widgets/composer_capsule.dart:9-31` | 白卡、r-composer 圆角、sh2 投影 |
| 长按手势面与手势跟踪 | `cc_helper_app/lib/chat/widgets/voice_hold_surface.dart:10-66`；`cc_helper_app/lib/chat/voice_hold_tracker.dart:41-207` | 延迟长按、上滑取消，不替换文本输入 |
| 语音流程控制器 | `cc_helper_app/lib/chat/voice_input.dart:111-465`；`cc_helper_app/lib/chat/voice_submission.dart:14-44` | 录音、识别、整理，以及提交结果的模型 |
| 录音浮层 | `cc_helper_app/lib/chat/widgets/voice_recording_overlay.dart:10-195` | 整屏遮罩、顶部品牌头像、底部提示 |
| 消息气泡与附件缩略图 | `cc_helper_app/lib/chat/widgets/message_bubble.dart:51-118`、`:121-412` | 用户与 agent 两种形态、失败动作行 |
| 结果卡 | `cc_helper_app/lib/chat/widgets/result_card.dart:25-65` | 入参含动作回调、候选行回调、置灰动作清单、快捷操作构造器 |
| 卡片构造函数与状态文案 | `cc_helper_app/lib/agent/card_helpers.dart:17-32`、`:43-151` | 失败卡，查看／修改／删除／撤销／复制动作，确认卡，候选卡 |
| 卡片模型与历史快照 | `cc_helper_app/lib/agent/cards.dart:235-362`、`:369-433`、`:435`、`:439-507` | CardPayload、复制替换、落历史、取快照、从历史恢复 |
| 确认单登记 | `cc_helper_app/lib/agent/confirmations.dart:19-47`、`:50-99` | 签发、按确认单取回、消费一次 |
| 卡片快捷操作 | `cc_helper_app/lib/chat/widgets/record_quick_actions.dart:37-219` | 在途件；只按记录编号读写当前记录，带防连点 |
| 回到最新圆钮 | `cc_helper_app/lib/chat/widgets/scroll_to_latest_fab.dart:24-122` | 含未读角标的浅深两套配色 |
| 进行中指示与降级横幅 | `cc_helper_app/lib/chat/widgets/processing_indicator.dart:18-66`；`cc_helper_app/lib/chat/widgets/degradation_banner.dart:26-117` | 文案与动作都可直接复用 |
| 例句卡 | `cc_helper_app/lib/chat/widgets/starter_scenarios.dart:7-88`；`cc_helper_app/lib/chat/starter_scenarios.dart:19-33` | 只回填草稿的入口卡 |
| 品牌图与浮层 | `cc_helper_app/lib/brand/brand_card.dart:35-76`；`cc_helper_app/lib/chat/widgets/brand_mascot_overlay.dart:27-50` | 品牌图唯一入口，Hero 标签共用 |
| 对话命令解析 | `cc_helper_app/lib/chat/nav_intent.dart:2-20`、`:60-97` | 本地文法，无密钥可用 |
| 日期分割文案 | `cc_helper_app/lib/chat/chat_page.dart:88-101` | chatDayDividerLabel |
| 清空对话历史 | `cc_helper_app/lib/chat/clear_chat_history.dart:27-37`、`:60-99` | 强确认文案与清空流程 |
| 历史源接口 | `cc_helper_app/lib/agent/chat_history.dart:97-157`、`:160`、`:233` | 分页接口，内存与持久两种实现 |
| 队列事件模型 | `cc_helper_app/lib/agent/send_queue.dart:23-62` | 排队、开始、成功、失败、放弃五种事件 |
| 状态与模型 | `cc_helper_app/lib/chat/chat_state.dart:48-156`、`:159-232` | ChatEntry 与 ChatState |
| 控制器公开方法 | `cc_helper_app/lib/chat/chat_controller.dart:553`、`:600`、`:848`、`:890`、`:946`、`:951`、`:1037`、`:1047`、`:1061`、`:1920`、`:1979`、`:2464`、`:2495` | 发送、语音、重试、放弃、历史、已读、卡片动作、候选、通知落点、回前台 |
| 撤销窗口门 | `cc_helper_app/lib/chat/chat_page.dart:1179-1230` | 目前是页面私有类，复用前要先抽出 |
| 测试现成件 | `cc_helper_app/test/chat/`（51 个文件，例如 `chat_page_shell_test.dart`、`card_action_routing_test.dart`、`voice_submission_page_test.dart`、`chat_cold_start_test.dart`、`voice_haptic_start_test.dart`、`chat_brand_overlay_test.dart`） | 只确认文件存在，本次未运行 |

## 五、上一轮借鉴项复核

上一轮编号以 [上一轮借鉴项](../../app-benchmark-2026-12-07/borrowable.md) 为准。本区域分到一项。

| 借鉴项 | CC 现状 | 上一轮说法 | 依据 | 现状说明 |
| --- | --- | --- | --- | --- |
| BJ-24 快速添加面板：输入即升起 | 部分已有 | 准确 | `cc_helper_app/lib/chat/widgets/chat_composer.dart:469-667`、`:532-651`、`:636-648`、`:287-348`；`cc_helper_app/lib/chat/chat_page.dart:455-472`；`cc_helper_app/lib/chat/composer_rules.dart:162-178`；`cc_helper_app/lib/chat/capsule_state.dart:39-46`；`docs/android/research/app-benchmark-2026-12-07/borrowable.md:310-321` | 上一轮原文：点悬浮按钮升起底部面板，面板内有主输入、描述输入与「日期／清单／标签／优先级／更多／语音」属性快捷按钮；落点写的是 chat_page.dart 与 composer_rules.dart，优先级中。CC 现状：输入栏常驻钉底，点一下就聚焦，不存在「升起」这一步；相机与加号两个附件入口、长按语音都在胶囊里；属性快捷条、第二行描述输入、键盘上方的第二排工具都没有；清单与优先级也还不是待办的数据字段 |

补充说明：

- 上一轮原文说「CC 的对话输入区已有附件与语音能力，但缺少结构化属性快捷条」，与代码一致，所以判为准确（`docs/android/research/app-benchmark-2026-12-07/borrowable.md:310`）。
- 本轮方案稿把这一项登记为 R2-38，结论是证据不足、不进入实施批次（[本轮方案稿](../proposals/a6-chat.md)）；全局功能方案写明「R2-38 保留为条件式输入模板候选，不能在所有对话中永久塞入待办专属字段」（`docs/development/plans/2026-12-07-cross-app-functional-plan.md:38`），清单、优先级、子任务列为另一层待决定的扩展（同文件 `:124`）。
- 上一轮调研之后新增的卡片快捷操作（见能力清单）落在结果卡上，不在输入区，不改变本项结论。
- 如果以后要做属性快捷条：改胶囊布局涉及 AD-044 与 AD-045，清单与优先级涉及 AD-051 的未批准项，均需用户裁决；在数据模型有对应字段之前，只能做对话命令能消费的内容。

## 六、未解决的问题

1. **在途改动未定稿**：待办与习惯卡的快捷操作是 20:07～20:08 写入工作区的未提交代码（`cc_helper_app/lib/chat/widgets/record_quick_actions.dart:37-219`、`cc_helper_app/lib/agent/cards.dart:297-321`），决定表里没有对应条目，`cc_helper_app/test` 与 `cc_helper_app/integration_test` 下搜不到引用它的测试。是否保留、按什么口径验收，本底稿不作判断。
2. **控制器里的「修改」分支走不到**：`cc_helper_app/lib/chat/chat_controller.dart:1924-1928` 仍把带英文模块名与内部编号的句子回填草稿，但页面在 `cc_helper_app/lib/chat/chat_page.dart:902-913` 先拦截并直接打开本地表单。批 9 需求稿 §18 第 2 条登记的现象在界面上已不出现，这段代码是否删除未定（`docs/android/requirements/batch9-draft/01-analyst-requirements.md:1196`）。
3. **需求文档与现行决定不一致**：`docs/android/requirements/agent-chat.md:134`、`:216` 仍写撤销完成「5 秒硬窗口」，AD-034 已改为 15 秒（`docs/android/history/decisions.md:40`）；`cc_helper_app/lib/chat/clear_chat_history.dart:94` 的注释仍写「你好，我是 CC」，空态标题是「我是 CC」（`cc_helper_app/lib/chat/chat_page.dart:1035-1044`）。是否回改文档未核实。
4. **超限提示的归属**：注释写明「超出上限，请精简」原本该由输入区的计数行渲染，现在由页面渲染在胶囊正上方，等输入区收回后这一行才删除（`cc_helper_app/lib/chat/chat_page.dart:120-128`）。
5. **候选卡的「确定」**：没有选中任何行时点击没有反应，也没有提示（`cc_helper_app/lib/chat/chat_page.dart:931-934`）；是否改为未选中时置灰未定。
6. **未读角标的计数口径**：按代码路径，只要消息条数增加且用户不在底部就加一，用户自己上滚后发出的消息也会计入（`cc_helper_app/lib/chat/chat_page.dart:332-376`）；实际观感未在设备上验证。
7. **浮层与圆钮的遮挡**：品牌浮层压住首条消息是用户取舍（`docs/android/history/decisions.md:54`）；回到最新圆钮在特定滚动位置会短暂压住卡片内部小块，AD-048 记为已知取舍（`:55`）。大字号下的遮挡程度未验证，是否处理未定。
8. **历史卡的只读口径出现两种写法**：带可执行动作的历史卡显示「历史卡片仅供查看，请在新消息中重新发起操作。」，待办与习惯成功卡显示「卡片保留当时的结果，下方操作以当前记录为准。」并保留快捷操作（`cc_helper_app/lib/agent/cards.dart:416-421`）。设计规范里「历史卡片只读」的表述是否需要同步未核实。
9. **上一轮归集有重影**：BJ-23 在上一轮落点表里同时出现在笔记行与对话行（`docs/android/research/app-benchmark-2026-12-07/borrowable.md:526`、`:531`）。本任务只点名 BJ-24，BJ-23 未在本底稿复核。
10. **未收口的默认值**：附件交互五条与语音手势阈值在 AD-044 里仍是主控默认、待用户确认（`docs/android/history/decisions.md:50`）。
11. **验证边界**：本底稿只做静态读码，未运行 flutter analyze／test／build，未装包、未上设备；深色、大字号、窄屏，以及键盘、附件条、录音浮层同屏时的表现均未验证。AD-049 也记空态品牌卡、深色、语音浮层未验（`docs/android/history/decisions.md:54`）。
12. **历史分页的性能未实测**：每次加载更早一页都是整份读取后再切片（`cc_helper_app/lib/agent/chat_history.dart:258-277`），长会话下的耗时没有数据。
13. **行号基线会漂移**：核对时刻为 2026-12-07 20:20，工作区是 HEAD `1fe9f71e` 加未提交改动。任务给的设计规范共享交互行段 341～367 现已是 345～370（`docs/design/design-spec.md:345-368`），之后可能继续变。
