# 方向 C「留白极简」整体检查与优化改造 —— 交接（2026-12-06）

> **⚠️ 本文档已被取代（2026-12-06 20:30）。** 本文写于 14:35，当时判断「剩余工作全部待做」已不成立：另一会话已承接本文完成任务并提交 `d8adfcb6`（逐项处置见 `docs/development/reports/2026-12-06-direction-c-check.md`），其后又有第二批未提交的优化改动。现况与剩余工作请读 **`2026-12-06-direction-c-check-handoff-v2.md`**。本文及附录 A–D 保留作历史记录：其中「对话页 19 条」已被独立确认全部修复，「别名桥未删」陷阱已随 c-2 解除。

> 给接手方的一页现状 + 剩余工作 + 硬约束。读完这一页就能开工。
> 事实核对时间：2026-12-06 14:35（本地时间）。仓库状态以当时的 `git status` / `git log` 为准。

## 0. 一句话

方向 C 的**实装已完成**并本地提交（`cc8cd9dc`，未推送），但**从未装到手机上**；「整体检查一遍、找出可优化处并改造好」这第二轮**只跑完了第 1/11 阶段和一个检查角度**，就因 5 小时额度上限停了。仓库工作区干净，没有任何未提交改动，也没有任何改造已经开始——剩余工作全部待做。

没有遗留物：工作区干净、没有跨会话锁文件、没有重型进程在跑；这一轮**没有碰手机**（熄屏时间仍是 `2147483647`，主题未动，手机上的应用还是上一版）。

## 1. 仓库与环境

| 项 | 值 |
|---|---|
| 仓库 | `/Users/LXH/claude/CC-Helper-Android` |
| 分支 / HEAD | `feat/chat-capsule-input` / `cc8cd9dc`（工作区干净；**未推送**） |
| 方向 C 基线 | `64a1d71e`（自它起改了 123 个文件） |
| Flutter 应用 | `cc_helper_app/`（`lib/`、`test/`、`tool/`） |
| 安卓原生 | `cc_helper_app/android/app/src/main/…`：`kotlin/com/cchelper/app/`、`res/layout/widget_*.xml`、`res/values/widget_strings.xml`、`res/xml/shortcuts.xml`、`res/drawable/launch_background.xml` |
| 原型 | `docs/design/redesign-2026-12-06/preview-c/index.html`（34 个应用镜头，`#shot=<镜头>-light` 或 `-dark`）；提案 `docs/design/redesign-2026-12-06/proposal-c.md` |
| 设计真源 | `docs/android/design/android-design-tokens.md`（版本 `2026-12-06-c-1`，50 项 = 37 色 + 13 非颜色）、`docs/android/design/android-design-direction.md`、`docs/design/design-spec.md` |
| 决定台账 | `docs/android/history/decisions.md`：AD-046（方向 C 采纳与令牌重写）、AD-042（方向 B 与冻结清单）、AD-044 / AD-045（对话页胶囊输入与语音） |
| 手机 | 小米 Mi 10 Ultra，序列号 `b395b4ae`，`adb` 在 `/opt/homebrew/bin/adb`；**不启动安卓虚拟机** |

门禁命令（都在仓库根目录跑）：

```
npm run analyze:android        # flutter analyze --no-pub
npm run check:tokens           # dart run tool/check_tokens.dart
npm run check:contrast         # tool/check_contrast.dart
npm run check:bare-colors      # tool/scan_bare_colors.dart
npm run test:android           # flutter test --concurrency=1（串行）
npm run build:android:release  # flutter build apk --release
npm run check:android          # 以上全链
node cc_helper_app/tool/check_android_design_spec.mjs   # 设计规范守卫
```

## 2. 已完成：方向 C 实装（第一轮）

- 依据：用户 2026-12-06 指示「按照这个开始开发吧，先核对现有需求和当前原型，看有多少差异，然后按照原型进行开发，结束后告诉我差异」。
- 范围：令牌真源重写（底座）→ 对话 / 今天 / 数据中心 / 设置与记忆四区域 → 桌面小组件可操作版、画廊页、启动捷径、splash。
- 本地提交：`06e69be1`（界面 wip）→ `39319368`（界面复审收口）→ `d431d37c`（原生 wip）→ `1d862466`（原生，门禁含 release 构建通过）→ `cc8cd9dc`（原生复审收口）。
- 门禁：各波次提交信息登记门禁通过（analyze、三个令牌守卫、串行全量测试、release 构建、设计规范守卫），并经独立复审收口。**本次交接没有重跑门禁**——第二轮停在检查阶段，没到门禁。
- 真机：**方向 C 的包从未安装到手机**。手机上现在的 `com.cchelper.app` 0.2.0（versionCode 14）是 2026-12-05 23:02 装的上一版；仓库里的 `cc_helper_app/build/app/outputs/flutter-apk/app-release.apk` 是 2026-12-06 11:45 构建的方向 C 包。方向 C 的画面、真机体验全部未验证。
- 遗留：上一轮报告留下的未关闭项见附录 A（M1–M5 中等；L1–L21 低；U2–U9 低，且**只是实装席自报、未经核实**）。行号是当时记录，可能已漂移。

## 3. 中断的第二轮：整体检查与优化改造

- 用户要求：「把刚刚做的整体检查一遍，看看有什么可以优化改造的地方，然后改造好」。
- 运行 `dwfrun-9e45aa56-7d4e-458a-9df3-b1319e24b399`，脚本 `.zcode/workflow-drafts/方向C整体检查与优化改造.dwf.ts`。**该脚本已改为开头直接返回**（见 §7）；完整原文在同目录的 `方向C整体检查与优化改造.dwf.ts.bak`。
- 状态：`stopped`，原因 provider `code 1308`（bigmodel 5 小时额度上限）。第一次 13:44:56 停止（重置 17:30:49），自动续跑后 14:06:01 再次停止（重置 **18:45:21**）。92 步里 82 步已结算，10 步在停时被取消。
- 花费：约 419 万 token，几乎全花在「检查员·对话页」一个子代理上。

| 阶段 | 状态 |
|---|---|
| 1 记录基线并准备原型对照图 | 完成（68 张对照图） |
| 2 从八个角度并行检查代码并逐条核实 | 只完成「对话页」检查（19 条）；其独立核实未完成；其余 7 个角度与「历史遗留项」核实未完成 |
| 3 渲染图标与页面取证 | 未完成 |
| 4 真机构建安装并逐页走查 | 未开始 |
| 5 汇总发现并制定改造方案 | 未开始 |
| 6 先改底座再分片并行改造 | 未开始 |
| 7 跑门禁并修复到通过 | 未开始 |
| 8 独立复审每个切片并收口 | 未开始 |
| 9 文档与台账收口 | 未开始 |
| 10 真机复验改造结果 | 未开始 |
| 11 提交并生成报告 | 未开始 |

## 4. 可直接复用的成果

1. **68 张原型对照图**：`/tmp/cc-direction-c-check/proto/<镜头>-light.png` 与 `<镜头>-dark.png`（34 镜头 × 浅深两色，无头 Chrome 渲染，2 倍像素）。`/tmp` 重启会被清，要用先拷走。
2. **「对话页」19 条发现（未经独立核实）**：摘要见附录 B，含 evidence 的完整 JSON 见附录 C，原始文件 `/tmp/cc-direction-c-check/handoff/chat-lens-findings.json`。该检查员自报 9 条未覆盖，见附录 D（未跑任何测试 / 构建 / adb；深色渲染图未读；语音只按代码路径核对；大字号与可访问性未验证等）。这 19 条与附录 A 有重叠（例如第 3、12 条对应 M1，第 4 条对应 L5，第 9 条对应 L4）。
3. **未关闭项清单**：附录 A。
4. **工作流脚本**（`.dwf.ts.bak`）：后续流程已设计好，可当执行蓝本——8 个检查角度的定义与提示词（`LENSES`）、渲染取证任务、真机走查路线、方案评审、分片并行规则、门禁与修复阶梯、独立复审、报告结构。

## 5. 剩余工作（建议顺序）

1. **补完检查**（只读）。7 个角度：今天页与数据中心；设置、记忆与小组件画廊；桌面小组件、启动与捷径；令牌、主题与图标底座；健壮性与性能；测试有效性；文档与决定台账。另加「历史遗留项」核实（附录 A）与「对话页 19 条」的独立核实。
   - 每条发现必须由**没参与检查**的人独立核实：属实且值得动手 → 保留；不属实 / 重复 / 属已定裁决 / 平台约束 / 纯风格偏好 → 剔除并写依据。核实不了的保留并标「未核实」，不要静默丢弃。
2. **取证**。渲染：用一次性 widget 测试出图，再与原型对照（重点 U8：`lib/widgets/line_icons.dart` 的 53 个 SVG 图标从未做像素渲染验证）。真机：按 §6 的规则走查浅色与深色。
3. **改造方案**：设计师出计划 → 复核 → 没看过前几轮的终审；分片并行（≤6 片，文件与测试互不重叠）→ 每片独立复审。
4. **门禁**：§1 的全链必须全绿；修不好就如实报告，不许换 mock，也不许把未执行记为通过。
5. **收口**：文档与台账（`decisions.md`、`design-spec.md`、设计真源）、真机复验、本地提交、报告（结论 / 每条发现的处置与证据 / 已验证 / 未覆盖）。

## 6. 硬约束

**取舍口径**

- 纯呈现、做得到的偏差：按原型与设计真源改。
- 平台约束做不到的：不硬做，列入 deferred，理由写「平台约束」。
- 不新增权限、第三方依赖、数据格式变更、网络请求；不改用户数据的业务语义。
- 与已定裁决冲突时以 `decisions.md` 与设计真源为准；确需改裁决的放 deferred，理由写「需用户决定」。
- 大重构、牵一发动全身、收益配不上风险的放 deferred。
- 字号没有对应档位的取最近档；圆角、间距这类字面量在两处以上出现的，映射到语义令牌，或在真源登记新档位。

**冻结件（AD-042 ⑨，字节不变、不得提交）**

- `.gitignore` 的既有修改
- `cc_helper_app/integration_test/` 下四个截图 harness 文件（`redesign_capture_stations.dart`、`redesign_capture_support.dart`、`redesign_capture_test.dart`、`redesign_sweep_test.dart`）
- `cc_helper_app/tool/redesign_capture.sh`、`cc_helper_app/tool/redesign_capture_index.dart`
- `docs/design/redesign-2026-11-30/` 下全部文件

**版本与提交**

- 只在本地提交，**不推送**。
- 提交前不要把截图、日志、apk、zip 放进仓库（`docs/design/` 下的设计图除外）。

**手机（用户的个人手机）**

- 只在空闲时接手：熄屏 / 锁屏，或 ≥3 分钟无触控；正在被用就等（最多 30 分钟），然后跳过真机走查并如实写「未覆盖」。
- 安装只用 `adb install -r`，装前校验签名与包名（`com.cchelper.app` / `com.cchelper.app.MainActivity`），保证数据不丢；**不卸载、不 `pm clear`、不 `adb root`**。
- 走查只读：不点「发送」（唯一例外是逐字核对过的页面导航指令）、「清空对话历史」、「清空全部数据」、删除 / 保存 / 导出 / 导入确认；不进密钥相关页面与个人记忆页；不触发录音；不开相机与文件选择器。
- 除主题外不改设置；主题与 `screen_off_timeout` 走查后必须还原，并记录原值。
- 屏幕上是别的应用、来电或通知栏时立即停手，不读屏。
- 截图裁掉状态栏后再看（聊天页只留底部 760px），放 `/tmp`，用完删整屏；**绝不转述用户的个人数据**（金额、体重、待办内容）。

**本机资源**

- 16 GB 内存；同一时间只跑一个重型任务（构建、全量测试、渲染、浏览器 E2E）；测试串行；不启动安卓虚拟机。
- 启动前先盘点：Docker 栈、已有构建 / 测试进程、Gradle 守护进程。

## 7. 交接后这个工作流会怎样

- 额度 18:45:21 重置后，ZCode 本会在 1 分钟后自动续跑 `dwfrun-9e45aa56`。
- 为避免与接手方同时改同一批文件，**脚本已改为开头直接返回**（`return` 在主流程之前），所以即使续跑也只会立即结束、不碰仓库。
- 我另外尝试用 TaskStop 停掉它，工具回报任务已不在运行（`status: killed`）；**自动续跑是否真的被取消，无法从工具侧确认**，所以才加了脚本这一层保险。
- 要恢复工作流：把 `.dwf.ts.bak` 覆盖回 `.dwf.ts`，再续跑该运行 ID；已结算的 82 步会从缓存回放（包括对话页那 19 条）。

## 8. 已知陷阱

- **别名桥**：底座波次加了 `appTokenLegacyNames`（B 旧名 → C 名），计划是页面调用点改完后删除。对话页检查发现 `lib/chat/widgets/result_card.dart` 仍有 `accent-2`（经桥落到物品的 `accent-1`，与物品卡徽章同色）和 `primary-deep` / `tag-bg` / `text-sub`。**删桥之前必须先改完所有旧名调用点，否则直接 `ArgumentError`。**
- **release 资源优化**：会剥离仅被 Dart 字符串引用的 `res`，导致 release 通知链失效；`keep.xml` 必须保留（aapt2 门禁已加）。
- **`testWidgets` 里的真实 IO**：`dart:io` 在 FakeAsync 下不返回，单条用例会空等超时；需要 `tester.runAsync` 与 `pump` 交替。
- **精确闹钟权限**：插件返回的 bool 是「是否已授权」，不是导航成败；UI 要按三态处理。
- **并行修复片**：必须配独立复审，且不能共写同一测试文件；历史上出现过测试全绿仍藏 P2 的情况。
- **原型自身矛盾**（只作旁注，原型不回改）：`chat-attach` 镜头右侧仍画加号（`preview-c/shots-chat.js:139`），与提案 §5 第 7 条及实装的发送钮不一致。
- **小组件圆角 22 做不到**（Android 12+ 由系统描边裁圆，11 及以下是直角）——保持 deferred。
- 清单里的行号可能已漂移，一切以当前文件为准。

## 9. 待用户决定

- M1 与对话页发现第 3、12 条：时间分割行是否改成「每组消息上方各有一个时间戳，跨天显示『昨天 20:08』」。AD-046 ④ 只约定「时间戳呈居中分割行」，原型是每组都有。
- 其余需要改裁决的条目（如果有）由接手方列进 deferred，理由写「需用户决定」。

---

## 附录 A：上一轮报告的未关闭项（原文）

- 上一轮改版报告记录的未关闭项（行号是当时的记录，可能已漂移，以当前文件为准）：

**【中等 · 当时已独立核实】**

- M1 cc_helper_app/lib/chat/chat_page.dart：时间分割行按天合并；原型是每组消息上方各有一个居中时间戳，跨天的组显示「昨天 20:08」这类相对时间（AD-046 ④ 只约定「时间戳呈居中分割行」）。
- M2 cc_helper_app/lib/data_center/module_detail_page.dart：「剩余天数」应使用数字样式。
- M3 cc_helper_app/lib/data_center/module_list_page.dart：行内完成的失败提示条 dc-inline-error 没有任何测试。
- M4 cc_helper_app/lib/memory/personal_memory_page.dart：页标题 24/600 应为 18/600；首段文字 17 应为 14。
- M5 cc_helper_app/lib/settings/widget_gallery_page.dart：钉选确认框返回后没有重新读取钉选状态。

**【低 · 当时已独立核实】**

- L1 package.json：新增的 check:tokens、check:contrast、check:bare-colors 三个脚本不在原计划内。
- L2 cc_helper_app/lib/theme/app_theme.dart：开关关闭态旋钮用 text-2，原型是恒定白色，且没有登记到真源 §7。
- L3 docs/design/design-spec.md：版本头没有更新到 c-1。
- L4 cc_helper_app/lib/chat/widgets/starter_scenarios.dart：场景卡圆角 r-md（14），原型 18；标题 400 字重、13px，原型 600。
- L5 cc_helper_app/lib/chat/widgets/result_card.dart：操作链接全是 blue-d，丢了原型里 .link.muted 的次要色。
- L6 cc_helper_app/lib/chat/chat_page.dart：录音遮罩没有盖住状态栏区域。
- L7 cc_helper_app/test/chat/voice_ui_widget_test.dart：取消态的圆点没有直接断言。
- L8 cc_helper_app/lib/chat/widgets/degradation_banner.dart：圆角 r-md（14），原型 r-sm（16）。
- L9 cc_helper_app/lib/today/today_page.dart：一处间距 8，原型 6。
- L10 cc_helper_app/lib/data_center/data_center_controller.dart：文案「已逾期 N 天」，原型是「已逾期」。
- L11 cc_helper_app/lib/data_center/habit_calendar.dart：星期表头用 sub（13），原型 faint（12）。
- L12 cc_helper_app/lib/settings/settings_page.dart：六条「清空」行全是危险色，原型只有两条是。
- L13 cc_helper_app/lib/settings/ai_service_page.dart：分组顺序——API 密钥组排在能力状态前面，与原型相反。
- L14 cc_helper_app/lib/settings/settings_page.dart：「个人记忆 N 条」没有测试。
- L15 cc_helper_app/test/memory/personal_memory_page_test.dart：Switch 相关测试改动没有区分力。
- L16 cc_helper_app/lib/settings/widget_gallery_page.dart：_pinSelected 缺少 _selected 判空保护。
- L17 cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/WidgetActionReceiver.kt：startHeadless 返回 false 时 pending.finish() 会被调用两次。
- L18 cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/CcWidgetProviders.kt：备注行缺「更新于 …」。
- L19 cc_helper_app/android/app/src/main/res/values/widget_strings.xml：「没打上，重试」被待办各行共用。
- L20 cc_helper_app/android/app/src/main/res/layout/widget_habits.xml（及 notes、ledger、weight）：标题 match_parent 溢出约 22dp（todo、items 用 0dp+weight）。
- L21 cc_helper_app/android/app/src/main/res/drawable/launch_background.xml：启动页字标与标语没有实装；logo 圆角 26，原型 30。另：CcWidgetProviders.kt 账目数字没有千分位；待办计数颜色；已完成行后缀。

**【低 · 当时只是实装席自报、未经核实】**

- U2 四处字号取了邻近档：链接 15→14、免责声明 12→13、今日简报大数字 23→24、胶囊 15→14。
- U3 语音浮层头像 top=64 是估值。
- U4 场景卡圆角 r-md；习惯日历单元格用了字面量 BorderRadius.circular(12)（habit_calendar.dart）。
- U5 小组件撤销按钮的置灰只在下一次重绘时生效。
- U6 小组件卡片圆角 22 做不到（Android 12+ 由系统描边裁圆，11 及以下是直角）。
- U7 决定文档的修订是否落实未验证：AD-021、WDG-AC-08、批9§10、aux-ui、AD-042⑧。
- U8 line_icons.dart 的 SVG 解析器（53 个图标）从未经像素渲染验证。
- U9 画廊页底栏写「4×4 格」，而账目、体重实际是 4×2（当时按诚实取值处理）。

## 附录 B：「对话页」19 条发现摘要（未经独立核实）

| # | 严重度 | 位置 | 问题 |
|---|---|---|---|
| 1 | 中 | `cc_helper_app/lib/chat/widgets/chat_composer.dart:754-764` | 附件条副标题把本次新加的出网说明「随问题发送给你配置的 AI 服务」塞进了单行省略的同一行，常规屏宽下读不全。 |
| 2 | 中 | `cc_helper_app/lib/chat/widgets/result_card.dart:664-665` | 小工具（kit）结果卡的模块徽章仍在取已从 C 令牌表删掉的 accent-2，经别名桥落到物品的 accent-1，与物品卡徽章同色；别名桥按计划删除后会直接抛 ArgumentError。 |
| 3 | 中 | `cc_helper_app/lib/chat/chat_page.dart:648-653` | 居中时间分割行只在跨天边界插入，同一天第一条之后的全部消息没有任何时间。 |
| 4 | 中 | `cc_helper_app/lib/chat/widgets/result_card.dart:616-627` | 结果卡的动作全部是同一档蓝色文字链接，原型里「修改」「放弃」「看看结果卡」这类次要动作是次级灰色链接。 |
| 5 | 中 | `cc_helper_app/lib/chat/widgets/result_card.dart:616-657` | 待确认卡的「确认执行」被一并改成与「取消」同字号的纯文字链接，只靠红色区分，不再有危险按钮底座。 |
| 6 | 中 | `cc_helper_app/lib/chat/widgets/composer_capsule.dart:19-28` | 输入胶囊内部没有左右内边距，相机和加号图标贴着胶囊圆角边缘，高度由 44dp 槽钮决定，发送蓝圆紧贴右缘，比例与原型 58 高、左 14 右 8 留白不同。 |
| 7 | 中 | `cc_helper_app/lib/chat/chat_page.dart:889-900` | 空会话引导的 logo 上方仍显示一行「没有更早的消息了」，原型的空态顶部直接是 logo。 |
| 8 | 中 | `cc_helper_app/lib/chat/chat_page.dart:621-624` | 结果卡在消息流里是独立通栏白卡，不包在助手浅灰消息块里；原型是回复文字与结果卡同处一个浅灰块，白卡四周留灰边。 |
| 9 | 中 | `cc_helper_app/lib/chat/widgets/starter_scenarios.dart:31-37` | 空态例句卡的提示行没有居中（通栏靠左），卡片圆角与标题字号也小于原型。 |
| 10 | 中 | `cc_helper_app/lib/chat/widgets/degradation_banner.dart:65-72` | 降级横幅的正文和图标被改成最浅的 faint 色（约 3.1:1），原型横幅正文是 text-2。 |
| 11 | 中 | `cc_helper_app/lib/chat/chat_page.dart:468-475` | 键盘弹出时长按录音，整屏遮罩只盖到键盘上沿，穹顶贴着键盘而不是屏幕底部。 |
| 12 | 低 | `cc_helper_app/lib/chat/chat_page.dart:86-94` | 跨天分割行显示绝对日期「12月3日 20:08」，原型是相对时间「昨天 20:08」。 |
| 13 | 低 | `cc_helper_app/lib/chat/widgets/result_card.dart:251` | 今日简报仍是通用结果卡外观（「简报」徽章、「已汇总」胶囊、摘要行、2×2 字段块阵、卡尾提示），原型是浅灰块里一行「✦ 今日简报」标签、一句引导、两个链接。 |
| 14 | 低 | `cc_helper_app/lib/chat/widgets/result_card.dart:405-409` | 结果卡的披露行、置灰动作的伴随提示和「已修改」胶囊文字本次从 hint 改成了 faint，成了低对比度的说明文字。 |
| 15 | 低 | `cc_helper_app/lib/chat/widgets/result_card.dart:186-187` | 对话页范围内仍残留旧令牌名（primary-deep / tag-bg / text-sub），别名桥按计划删除后会抛 ArgumentError。 |
| 16 | 低 | `cc_helper_app/lib/chat/widgets/result_card.dart:710-731` | 结果卡模块徽章、展开与候选圈、气泡里的附件和失败图标、横幅图标仍是 Material Icons，没换成原型的线性图标。 |
| 17 | 低 | `cc_helper_app/lib/chat/chat_page.dart:994-1011` | 空态在入口提示行下面多出「今天」「个人记忆」两个蓝色文字钮，原型空态只有一行提示。 |
| 18 | 低 | `cc_helper_app/lib/chat/widgets/chat_composer.dart:184-186` | 草稿超限时 SnackBar、胶囊上方红字、计数行三处同时提示同一件事。 |
| 19 | 低 | `docs/design/design-spec.md:137` | design-spec 的对话页条目仍是方向 B 口径，没有随 AD-046 同步，与 C 实装互相矛盾。 |

## 附录 C：「对话页」发现完整 JSON（含 evidence）

```json
{
  "source": "检查员·对话页（未核实）",
  "findings": [
    {
      "where": "cc_helper_app/lib/chat/widgets/chat_composer.dart:754-764",
      "severity": "medium",
      "what": "附件条副标题把本次新加的出网说明「随问题发送给你配置的 AI 服务」塞进了单行省略的同一行，常规屏宽下读不全。",
      "evidence": "chat_composer.dart:754-764 `Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: micro 13 sub)`；capsule_state.dart:68-76 attachmentSubtitle 返回「类型计数 · 大小 · 出网说明」，基线 64a1d71e 同函数只返回大小或「N 页 · 大小」；prompts.dart:155 attachmentEgressNote = '随问题发送给你配置的 AI 服务'。可用宽按代码推算：375 − 横向 16×2（chat_composer.dart:495）− 12×2（:711）− 缩略图 44 − 间距 8 − 移除钮 44 − 间距 4 ≈ 219dp；该串 15 个汉字×13dp 加数字、空格、间隔点估算约 290dp（未渲染）。原型 shots-chat.js:137 是同一句，index.html:147 `.att .as` 无 nowrap，渲染图 /tmp/cc-direction-c-check/proto/chat-attach-light.png 中为两行完整显示。"
    },
    {
      "where": "cc_helper_app/lib/chat/widgets/result_card.dart:664-665",
      "severity": "medium",
      "what": "小工具（kit）结果卡的模块徽章仍在取已从 C 令牌表删掉的 accent-2，经别名桥落到物品的 accent-1，与物品卡徽章同色；别名桥按计划删除后会直接抛 ArgumentError。",
      "evidence": "result_card.dart:664-665 `case CardModule.kit: return '2';`，:186-187 `bgToken = 'accent-bg-$accent'`、`glyphToken = 'accent-$accent'`（字符串拼接，按字面量 grep 查不到）。app_tokens.dart:146-163 身份色表注释写明只有「物品 1 / 体重 3 / 记账 4 / 待办 5 / 笔记 6 / 习惯 7」，无 accent-2；:219-221 注释「身份色裁撤域（零引用…）」却登记 `'accent-2': 'accent-1'`、`'accent-bg-2': 'accent-bg-1'`。基线 64a1d71e app_tokens.dart:104/109 accent-2 = #3C7E9A / #EAEFF1（深 #7FBBD3 / #152128）；现取 accent-1 = #3F8265 / #E8F2EC（:152-153，与物品同值）。app_tokens.dart:184「过渡件…整表删除」、:259-265 raw() 未登记名抛 ArgumentError。kit 卡是真实路径：agent_loop.dart:195-197 `kind: CardKind.kit, module: CardModule.kit`。原型 index.html:517-527 ACCENTS 表同样只有六域，未画 kit 卡。"
    },
    {
      "where": "cc_helper_app/lib/chat/chat_page.dart:648-653",
      "severity": "medium",
      "what": "居中时间分割行只在跨天边界插入，同一天第一条之后的全部消息没有任何时间。",
      "evidence": "chat_page.dart:648-650 `startsDay = i == 0 ? !state.hasMoreHistory : !_sameDay(前一条.createdAt, created)`，:651-653 仅 `if (startsDay)` 才 add 分割行；:604-618 负责渲染。每条气泡下的时间戳已在本次改版删除。原型 shots-chat.js:7 `'今天 09:12'` 与 :20 `'09:13'`：同一会话两组消息上方各有时间。test/chat/chat_day_divider_test.dart:44 起只钉按天插入。"
    },
    {
      "where": "cc_helper_app/lib/chat/widgets/result_card.dart:616-627",
      "severity": "medium",
      "what": "结果卡的动作全部是同一档蓝色文字链接，原型里「修改」「放弃」「看看结果卡」这类次要动作是次级灰色链接。",
      "evidence": "result_card.dart:623-627 `color = disabled ? faint : destructive ? danger : blue-d`，:645-650 字号 bodySmall、w600，无其它分支；cards.dart:169-193 CardAction 只有 id / label / destructive / requiresConfirm / payload，没有主次字段；实装 card_helpers.dart:69-73「修改」不带任何标记，渲染成与「查看」同色的主链接。原型 index.html:131-133 `.link{15/600 blue-d}`、`.link.muted{color:sub;font-weight:500}`；shots-chat.js:16-17「查看」link＋「修改」link muted、:25-26「查看今天」link＋「看看结果卡」link muted、:71-72「重试」link＋「放弃」link muted。同页失败气泡却分了主次：message_bubble.dart:362-373「重试」blue-d /「放弃」sub。"
    },
    {
      "where": "cc_helper_app/lib/chat/widgets/result_card.dart:616-657",
      "severity": "medium",
      "what": "待确认卡的「确认执行」被一并改成与「取消」同字号的纯文字链接，只靠红色区分，不再有危险按钮底座。",
      "evidence": "result_card.dart:574-580 _actions 对所有动作走同一个 _actionButton，:623-627 只剩颜色差异、无底座；基线 64a1d71e result_card.dart:636 有 `isDangerPrimary = isConfirm && destructive` 分支，本次删除。test/chat/result_card_test.dart:220-233 注释写明「动作改纯文字链接（.link），破坏性动作不再有 120×50 danger-bg 底座」，是有意改动。但 docs/design/design-spec.md:137 仍是「左『取消』次级文本、右…危险描边钮…危险钮最小高50」，:431「确认危险钮保持 surface 底＋danger 字＋line-danger 描边」；cards.dart:230-231 注释「破坏性走危险按钮规格」。原型对话镜头没有画确认卡：shots-chat.js 无 confirm 镜头，`.link.danger` 只出现在 shots-settings.js:99，即此改动没有原型镜头依据。"
    },
    {
      "where": "cc_helper_app/lib/chat/widgets/composer_capsule.dart:19-28",
      "severity": "medium",
      "what": "输入胶囊内部没有左右内边距，相机和加号图标贴着胶囊圆角边缘，高度由 44dp 槽钮决定，发送蓝圆紧贴右缘，比例与原型 58 高、左 14 右 8 留白不同。",
      "evidence": "composer_capsule.dart:19-28 `Container(decoration: card, r-composer, sh2, clipBehavior: antiAlias, child: child)` 无 padding；chat_composer.dart:522-525 `ComposerCapsule(child: Row(...))`；:678-680 槽钮 `SizedBox(44, 44)`、图标 24（:685）→ 图标距胶囊边缘 10dp，加容器横 16（:495）后相机图标左缘距屏幕 26dp；:822-824 发送钮 44 蓝圆无外边距。原型 index.html:136 `.composer{height:58px;padding:0 8px 0 14px}`、:139 `.cbtn{42×42}` → 相机图标左缘距屏幕 35dp、加号右缘距屏幕 29dp，`.cbtn.send` 42 圆在 58 高胶囊内四周留 8（渲染图 chat-light.png 量得约 35 / 29dp）。实装高度按 TextField 字号与 contentPadding（:598-601）推算约 44–48dp，未渲染；test/chat/composer_capsule_test.dart 无高度与内边距断言。"
    },
    {
      "where": "cc_helper_app/lib/chat/chat_page.dart:889-900",
      "severity": "medium",
      "what": "空会话引导的 logo 上方仍显示一行「没有更早的消息了」，原型的空态顶部直接是 logo。",
      "evidence": "chat_page.dart:597 `if (index == 0) return _buildHistoryHeader(state, tokens)`；:889-900 `if (!state.hasMoreHistory)` → Text('没有更早的消息了', sub)。chat_state.dart:170 初始 `hasMoreHistory: false`，chat_controller.dart:1002 空历史页写回 `page.hasMore`；空态条件 chat_page.dart:584-588 与历史头无关，两者同屏。原型 shots-chat.js:33-37 chat-empty 第一项即 `.hero` logo；渲染图 chat-empty-light.png 顶部无任何文字。此行为改版前已存在，本次重做空态 hero 时未处理。"
    },
    {
      "where": "cc_helper_app/lib/chat/chat_page.dart:621-624",
      "severity": "medium",
      "what": "结果卡在消息流里是独立通栏白卡，不包在助手浅灰消息块里；原型是回复文字与结果卡同处一个浅灰块，白卡四周留灰边。",
      "evidence": "chat_page.dart:621-624 注释「结果卡片：占满内容宽，不用气泡包裹（design-spec §2.3）」，`entry.card != null` 时单独 return `_buildCard`；chat_controller.dart:1805-1815、1846-1856 卡片作为 `text: ''` 的独立条目 append；result_card.dart:77-79 `width: double.infinity` 加 `Padding(bottom: 12)`。原型 shots-chat.js:9-19 `blk(h('p','已记好。'), rc(...))`、:50-74 一个 blk 内三张 rc；index.html:116 `.blk{background:block;border-radius:20px;padding:14px 16px}`、:121 `.rc{background:card;margin-top:10px}`；渲染图 chat-light.png / chat-cards-light.png 中白卡内嵌于灰块。docs/design/design-spec.md:115 仍写「流内卡片不用气泡包裹，占消息可用内容宽」，与原型冲突；AD-046 §四④ 只覆盖了头像与时间戳。"
    },
    {
      "where": "cc_helper_app/lib/chat/widgets/starter_scenarios.dart:31-37",
      "severity": "medium",
      "what": "空态例句卡的提示行没有居中（通栏靠左），卡片圆角与标题字号也小于原型。",
      "evidence": "starter_scenarios.dart:28-29 `Column(crossAxisAlignment: CrossAxisAlignment.stretch)`，:31-37 提示 Text 未设 textAlign → 通栏内靠左（代码推导，未渲染）；同屏标题、副标、入口提示 chat_page.dart:937 / 947 / 988 都设了 center。:45 `radius('r-md')` = 14，原型 index.html:152 `.scn{border-radius:18px}`。:62-67 标题 `fontSize: bodySmall`（14）且未设字重，靠 TextButton 默认 textStyle 继承（app_theme.dart:182-203 为 14 / w600），原型 index.html:153 `.scn .st{font-size:13px;font-weight:600}`。原型 shots-chat.js:38 提示用 `class: 'hint center'`（index.html:77 `text-align:center`）。"
    },
    {
      "where": "cc_helper_app/lib/chat/widgets/degradation_banner.dart:65-72",
      "severity": "medium",
      "what": "降级横幅的正文和图标被改成最浅的 faint 色（约 3.1:1），原型横幅正文是 text-2。",
      "evidence": "degradation_banner.dart:65-72 `spec.message` 用 `tokens.color('faint')`，:62 图标 faint，底色 block（:56）；:57 `radius('r-md')` = 14，原型 index.html:142 `.banner{border-radius:16px;…color:var(--text2)}`。git diff 64a1d71e..cc8cd9dc 显示图标与文字两处由 `hint` 改 `faint`；别名桥里 `'hint': 'text-2'`（app_tokens.dart:198）。真源 docs/android/design/android-design-tokens.md:83「`faint` 不作正文（正文用 `sub`）」，:166 R2 样本 faint on block = 3.07。原型没有横幅镜头，依据只有样式定义。"
    },
    {
      "where": "cc_helper_app/lib/chat/chat_page.dart:468-475",
      "severity": "medium",
      "what": "键盘弹出时长按录音，整屏遮罩只盖到键盘上沿，穹顶贴着键盘而不是屏幕底部。",
      "evidence": "chat_page.dart:394-407 `Scaffold(backgroundColor…, body: SafeArea(top: true, bottom: false, …, child: Stack(fit: StackFit.expand)))` 未设 resizeToAvoidBottomInset（默认收缩 body）；:468-475 录音浮层是该 Stack 里的 `Positioned.fill`，高度等于被键盘压缩后的 body；voice_recording_overlay.dart:162-168 穹顶 `Positioned(bottom: 0)`、高 `300 + bottom`。录音启动不收键盘：chat_composer.dart:290-308 _onVoiceHold 无 unfocus，在 chat_page.dart / chat_composer.dart / voice_hold_surface.dart / voice_recording_overlay.dart 四个文件 grep `unfocus` 零命中；长按面就是输入框本身，键盘已开时（打过字、发过消息或点过输入框）会进入这条路径。原型 index.html:157 `.vov{position:absolute;inset:0}` 整屏、:164 `.vbot` 贴屏幕底。此项为代码路径推导，按 ask 禁止运行，未渲染验证。"
    },
    {
      "where": "cc_helper_app/lib/chat/chat_page.dart:86-94",
      "severity": "low",
      "what": "跨天分割行显示绝对日期「12月3日 20:08」，原型是相对时间「昨天 20:08」。",
      "evidence": "chat_page.dart:91-93 `sameDay ? '今天 $hour:$minute' : '${time.month}月${time.day}日 $hour:$minute'`；test/chat/chat_day_divider_test.dart:37-41 钉住「12月3日 20:08」「1月2日 07:30」；原型 shots-chat.js:49 `'昨天 20:08'`，渲染图 chat-cards-light.png 可见。"
    },
    {
      "where": "cc_helper_app/lib/chat/widgets/result_card.dart:251",
      "severity": "low",
      "what": "今日简报仍是通用结果卡外观（「简报」徽章、「已汇总」胶囊、摘要行、2×2 字段块阵、卡尾提示），原型是浅灰块里一行「✦ 今日简报」标签、一句引导、两个链接。",
      "evidence": "result_card.dart:251 `if (card.module == CardModule.briefing) return _briefingBlocks(tokens)`，:93 通用卡头，:704-705 模块名「简报」，:728-729 图标；briefing.dart:348-366 `statusLabel: '已汇总'`、四块 fields、`pageHint: guidance`、动作只有「查看今天的事项」。原型 shots-chat.js:21-27 `blk(tagline('spark','今日简报'), h('p', 引导句), ra['查看今天' link, '看看结果卡' link muted])`，无状态胶囊与数据块；渲染图 chat-light.png 第二组即此形态。docs/design/design-spec.md:126-132 §2.4 要求四块数据与「卡尾中性对话引导」，与原型不一致，实装跟的是规格。"
    },
    {
      "where": "cc_helper_app/lib/chat/widgets/result_card.dart:405-409",
      "severity": "low",
      "what": "结果卡的披露行、置灰动作的伴随提示和「已修改」胶囊文字本次从 hint 改成了 faint，成了低对比度的说明文字。",
      "evidence": "result_card.dart:403-409 披露行 `color: faint`（micro 13）；:599-605 置灰提示 `faint`；:148「已修改」胶囊 faint 字 on block 底。git diff 64a1d71e..cc8cd9dc 显示这三处由 `hint` 改 `faint`（`hint` 的桥接目标是 text-2）。真源 docs/android/design/android-design-tokens.md:83「`faint` 不作正文（正文用 `sub`）」；:129-130 写的是「置灰 / 占位一律 faint」，而披露行与提示不是置灰控件。按 #878C95 手算 faint on card ≈ 3.38:1、on block ≈ 3.07:1。原型无对应元素可对照。"
    },
    {
      "where": "cc_helper_app/lib/chat/widgets/result_card.dart:186-187",
      "severity": "low",
      "what": "对话页范围内仍残留旧令牌名（primary-deep / tag-bg / text-sub），别名桥按计划删除后会抛 ArgumentError。",
      "evidence": "result_card.dart:186 `'tag-bg'`、:187 `'primary-deep'`；chat_composer.dart:850 `'primary-deep'`、:861 `'text-sub'`（在 _recordingPrompt，页面传了 onRecordingChanged 时不显示，但 widget 仍会构建）。在 10 个范围文件内按别名桥全部键名逐一 grep，只命中这 4 行。AD-046 §三「页面波次把调用点改写为 C 名后删除别名桥」；app_tokens.dart:184「过渡件…整表删除」，:259-265 raw() 未登记名抛 ArgumentError。"
    },
    {
      "where": "cc_helper_app/lib/chat/widgets/result_card.dart:710-731",
      "severity": "low",
      "what": "结果卡模块徽章、展开与候选圈、气泡里的附件和失败图标、横幅图标仍是 Material Icons，没换成原型的线性图标。",
      "evidence": "在 10 个范围文件的非注释行 grep `Icons.` 命中 18 处：result_card.dart:198-202 `Icon(_moduleIcon…)`、:710-731 八个模块图标、:379、:451；message_bubble.dart:35-37、:214、:306；degradation_banner.dart:62；chat_composer.dart:848。真源 docs/android/design/android-design-tokens.md:83「图标一律走 line_icons.dart 的 currentColor（C2）」；原型 shots-chat.js:12 / 53 / 61 / 67 徽章用 `ic('yen' | 'todo', 14)` 线性图标（index.html:534-537 accentBadge）。lib/widgets/line_icons.dart 已有 box / scale / yen / todo / note / flame / spark 等键。"
    },
    {
      "where": "cc_helper_app/lib/chat/chat_page.dart:994-1011",
      "severity": "low",
      "what": "空态在入口提示行下面多出「今天」「个人记忆」两个蓝色文字钮，原型空态只有一行提示。",
      "evidence": "chat_page.dart:994-1011 `Wrap` 两个 `TextButton`（blue-d，最小 44×44）；原型 shots-chat.js:42 chat-empty 最后一项是 `.hint.center` 提示行，其后无按钮；渲染图 chat-empty-light.png 同。改版前已有（docs/android/requirements/agent-chat.md:5 记 2026-12-05 增量「打开今天」「打开个人记忆」本地导航）。"
    },
    {
      "where": "cc_helper_app/lib/chat/widgets/chat_composer.dart:184-186",
      "severity": "low",
      "what": "草稿超限时 SnackBar、胶囊上方红字、计数行三处同时提示同一件事。",
      "evidence": "chat_composer.dart:184-186 `_showFeedback('单条消息最多 $kMaxInputChars 字，请缩短后再发送。')`；chat_page.dart:121 `_overLimitHint = '超出上限，请精简'`，:429-443 以 danger 色显示在胶囊上方；chat_composer.dart:505-521 计数行超限时转 danger。docs/design/design-spec.md:149 只规定了就地提示与计数两项。改版前已有。"
    },
    {
      "where": "docs/design/design-spec.md:137",
      "severity": "low",
      "what": "design-spec 的对话页条目仍是方向 B 口径，没有随 AD-046 同步，与 C 实装互相矛盾。",
      "evidence": "design-spec.md:137「危险钮最小高50」、:431「确认危险钮保持 surface 底＋danger 字＋line-danger 描边」vs chat_composer 对应实装为纯文字链接；:54「发送为上箭头图形，不再用实底圆形钮」vs chat_composer.dart:822-831 蓝色实底圆钮；:144「胶囊 --bg 底、--line-input 1dp 描边」vs composer_capsule.dart:21-25 白卡无描边加 sh2；:146 附件副标题只含大小或页数 vs capsule_state.dart:68-76 追加出网说明；:150「底部全宽 300dp 加安全区的蓝青光晕」vs 整屏 veil；:115「流内卡片不用气泡包裹」vs 原型内嵌灰块。AD-046 只声明 §2.2 不回改、以决定为覆盖记录，其余条目没有说明是否仍生效。"
    }
  ],
  "notCovered": [
    "按 ask 禁止，未跑任何测试、构建、模拟器、adb：flutter analyze、widget 测试、门禁均未跑，只读了测试断言。",
    "未做真机或渲染验证。胶囊高度、附件条副标题截断、键盘弹出时的录音浮层、例句提示行靠左均为读代码推导；宽度与高度是按字宽和内边距估算的。",
    "渲染图未读 chat-dark.png、chat-empty-dark.png、chat-voice-dark.png；深色取值只核对了令牌表。",
    "语音只按代码路径核对：权限流程、ASR/整理、60 秒到点、多指同时点发送钮等运行时行为未验证。",
    "不在 10 个范围文件内、未审：ProcessingIndicator、回到最新浮钮 _buildFabDock、趋势折线图 _trend、行/候选卡细节、历史分页加载、原生读取附件在途时的表现；复用同一 CardPayload 的数据中心页面未看。",
    "文本与卡片的入流只追了 chat_controller.dart 的 _onToolResult / _onToolCalls / _appendAgentReply 与简报、提醒、落点卡三条写路径，未逐一追完全部写路径。",
    "大字号（2×）与窄屏溢出只看了 Wrap / Expanded 结构，未跑 composer_capsule_test.dart:43 的 320dp / 2× 用例。",
    "可访问性（TalkBack 朗读顺序、焦点环、对比度实测）未验证；对比度数值是按令牌 hex 手算的。",
    "原型自身矛盾只作旁注未计入发现：chat-attach 镜头右侧仍画加号（shots-chat.js:139 调 composer() 无参 → index.html:495 加号），与提案 §5 第 7 条及实装的发送钮不一致。"
  ]
}
```

## 附录 D：这次检查的 9 条未覆盖（检查员自报）

- 按 ask 禁止，未跑任何测试、构建、模拟器、adb：flutter analyze、widget 测试、门禁均未跑，只读了测试断言。
- 未做真机或渲染验证。胶囊高度、附件条副标题截断、键盘弹出时的录音浮层、例句提示行靠左均为读代码推导；宽度与高度是按字宽和内边距估算的。
- 渲染图未读 chat-dark.png、chat-empty-dark.png、chat-voice-dark.png；深色取值只核对了令牌表。
- 语音只按代码路径核对：权限流程、ASR/整理、60 秒到点、多指同时点发送钮等运行时行为未验证。
- 不在 10 个范围文件内、未审：ProcessingIndicator、回到最新浮钮 _buildFabDock、趋势折线图 _trend、行/候选卡细节、历史分页加载、原生读取附件在途时的表现；复用同一 CardPayload 的数据中心页面未看。
- 文本与卡片的入流只追了 chat_controller.dart 的 _onToolResult / _onToolCalls / _appendAgentReply 与简报、提醒、落点卡三条写路径，未逐一追完全部写路径。
- 大字号（2×）与窄屏溢出只看了 Wrap / Expanded 结构，未跑 composer_capsule_test.dart:43 的 320dp / 2× 用例。
- 可访问性（TalkBack 朗读顺序、焦点环、对比度实测）未验证；对比度数值是按令牌 hex 手算的。
- 原型自身矛盾只作旁注未计入发现：chat-attach 镜头右侧仍画加号（shots-chat.js:139 调 composer() 无参 → index.html:495 加号），与提案 §5 第 7 条及实装的发送钮不一致。
