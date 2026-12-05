# 聊天输入改造：剩余工作交接

> 写给接手的 agent。本文自包含，不依赖之前的对话。文中「主控」指之前负责调度工作流的会话。
> 事实核实时间：2026-12-05 14:40（本机时间）。标「实测」的值是在当前工作区用一次性 Dart 探针跑出来的；标「推演」的是复核员静态推演。

## 0. 先读这一段

- **现状一句话**：需求已全部落代码，完整门禁（`npm run check`）通过；卡在「语音整理稿的否定范围校验」要不要再收紧——这条规则还有 1 条高危、2 条中危缺口没关，**用户尚未决定怎么处理**。它之后还有 5 个阶段没做：并行修改痕迹复查 → 文档口径同步 → 最终门禁与 release 构建 → 小米真机保数据验收 19 项 → 证据与最终报告。
- **开工前必须先向用户要一个决定**（§7 第 1 项：A / B / C）。用户没有发话之前，不要续跑或修订工作流，也不要改代码。
- **所有改动都未提交**。动任何文件之前先读 §3，尤其是禁止目录级 `git checkout` / `restore` / `reset` / `stash` / `clean`——工作区是 12-04 至 12-05 两天独立复核后的修复，丢了没有地方找回。
- 剩余验证此前是经 `/workflow` 用动态工作流做的。接手后是否继续用工作流由用户定；两种做法见 §5，脚本与运行记录都还在。

## 1. 任务背景

仓库 `/Users/LXH/claude/CC-Helper-Android`（Flutter/Dart + Kotlin Android，应用目录 `cc_helper_app/`）。

### 1.1 用户需求（要点照录，非逐字原话）

1. 底部改成参考图的单一圆角胶囊输入栏：左侧相机图标（调起拍照），中间提示「发消息或按住说话」（点击打字、长按语音），右侧圆形加号（添加单个可解析的非压缩文件：相册图片、PDF、文本文档等）；打字后右侧换成发送按钮。
2. 语音说完不再出现「确认后再发送」，转写结果先稍作整理（去语气词、改说错的字词）后直接发送。
3. 聊天页顶部的 CC Helper logo、数据中心、设置、清空按钮全部去掉，顶部留空；在对话框说「打开设置」「打开数据中心」就自动打开对应页面。

用户逐字原话：
- 「选A，「清空对话历史」迁到设置页“数据”组。你按这个做吧」
- （经 `/workflow`）「我的手机已经连接电脑了，后续未覆盖的任务都去做完吧」
- 「停下工作流吧」（2026-12-05 14:27，已停）
- 「后续需要做的工作整理一份md文档，我要交给别的agent去处理」（即本文）

### 1.2 用户已裁决（2026-12-04）

1. 拍照、相册/文件选择、PDF 解析走方案 A：为该用途解冻 AD-042 ⑧ 冻结的 `MainActivity.kt` 与 `AndroidManifest.xml`，自研 MethodChannel，不引入第三方 Flutter 插件或新 Gradle/pubspec 依赖。通知、闹钟、小组件等其余原生件仍冻结，动它们需另行授权。
2. 「清空对话历史」迁到设置页「数据」组是用户确认的决定（强确认与「只清对话、不动业务数据」保留）。

### 1.3 主控默认（非用户决定；用户否决即改）

- 「打开设置 / 打开数据中心」走本地识别，离线可用，不发给模型；语音路径同样触发跳转并容忍「打开设置页面」等变体；只做这两条指令，不自行加「清空」对话指令。
- 附件交互：先挂附件再点发送、不自动发送；一次一个附件、再次添加即替换；PDF 按页渲染成图片交给模型、最多 8 页；图片长边 1568px / JPEG 质量 85；文本正文上限 12000 字符；源文件上限 20MB；历史消息不重复携带图片数据；带附件时不识别为本地导航指令。
- 真机走查的操作默认：不按快门（自动化只验证相机被调起与取消返回，实际拍照留用户手测）；相机权限弹窗只选「仅本次允许」，没有这个选项按 blocked 返回；设置页「清空对话历史」只看不点；对话页截图先裁后读（只读底部 700 像素与顶部 300 像素）。

## 2. 当前状态（2026-12-05 14:40 核实）

### 2.1 代码

| 项 | 值 |
|---|---|
| 分支 | `feat/chat-capsule-input` |
| HEAD | `2aaeb82c`（含功能主体；此前 4 个提交依次为文档同步、接入附件发送链路、新增原生通道、文档同步） |
| 已跟踪文件改动 | 30 个文件，+3935 / −239 行，全部未提交、未推送（其中 `.gitignore` 是既有改动，不碰） |
| 本功能的未跟踪新文件 | `cc_helper_app/lib/chat/attachment_cache.dart`、`cc_helper_app/test/chat/attachment_cache_test.dart`、`cc_helper_app/test/chat/chat_page_attachment_test.dart` |

工作区里的未提交改动是 12-04 至 12-05 的修复：独立三视角复核确认的缺陷分 7 片修过（提示行与语音提示、语音否定与数字保护、清空历史、出网内容、清空范围文案与清空全部数据、附件产物清理、规则模式与收尾），之后又做了 4 轮「定点修复 → 完整门禁 → 两位新复核员」的循环（都在否定范围规则上）。

### 2.2 门禁

**当前工作区 = 通过完整 `npm run check` 的状态。**

- 最近一次：标签 `full-check-round4-0`，2026-12-05 13:23 结束，exit 0。`flutter analyze` 无问题；`+1841: All tests passed!`；令牌、对比度、裸色值三项守卫通过。
- 日志：`/var/folders/w7/xt5grzzn099dr8bk18wvfgh80000gp/T/cc-helper-chat-verify-MS2ODF/`（`full-check-round4-0.log`、`result.json`、`resources.json`）。
- 13:09 之后没有任何源码被改过（两个最后改动的文件是 `lib/chat/voice_clean.dart` 13:09、`test/chat/voice_clean_test.dart` 13:08），所以这份门禁结果仍然对得上当前工作区。
- 同目录下另有 8 个历史门禁目录（`cc-helper-chat-verify-*`，共约 3MB），是证据，保留。

### 2.3 工作流运行

| 项 | 值 |
|---|---|
| 运行 ID | `dwfrun-06713a60-f30e-48ed-bdd9-b8e03e54ed5b` |
| 状态 | 2026-12-05 14:27 按用户要求停下（数据库里 `status=cancelled`、`stopReason=model`），可原样续跑 |
| 停在哪 | 洞体「关闭独立复核确认的缺陷后继续发布包与真机」内，第 4–5 轮循环的第 5 轮开头：修复席「复核遗留问题修复工程师-第5轮」的一次 ask 被中断，没有落任何改动 |
| 脚本 | `.zcode/workflow-drafts/完成聊天输入改造剩余验证-真机版.dwf.ts`（1076 行；`.zcode/` 被 gitignore） |
| 子代理模型 | `account:bigmodel-individual-coding-plan/GLM-5.4$high`（用户 2026-12-05 06:58 从界面设置；以用户当时的界面设置为准，不得擅改） |
| 消耗 | 运行记录里 `spent_tokens` = 190,864,981 |
| 被取代的前身 | `318af9a1`、`8a549259`、`8bef4392` |

已完成：资源与工作区盘点 → 定向修复 → 完整门禁 → 独立三视角复核（正确性、附件安全、测试有效性）→ 旧运行遗留候选核实 → 7 片修复 → 门禁 → 第 1、2 轮换人复核 → 第 3 轮定点修复 → 第 4 轮定点修复及其复核。

未走到：第 5 轮 → 并行修改痕迹复查 → 文档口径同步 → 最终完整门禁与 release 构建 → 小米真机验收 → 证据 PDF 与最终报告。

### 2.4 手机

- 小米 M2007J1SC（Mi 10 Ultra）/ Android 15 / 1080×2340，序列号 `b395b4ae`；14:37 仍在线（`adb devices` → `device`）。
- 已装 `com.cchelper.app` 0.2.0（versionCode 11）。**本次工作流没有往手机上装过任何东西**（真机段没走到）。
- 14:25 时亮屏、未锁屏，前台是系统 USB 共享设置页（按约定不动）；`screen_off_timeout=2147483647`，不要改。

## 3. 硬约束（违反任何一条都算事故）

**代码与仓库**

1. 禁止读取或使用仓库根目录被 gitignore 的 `MiniMax-key.md`。
2. 不发任何真实模型或外网请求；不读取、不使用任何凭据。
3. 不新增依赖（pubspec、Gradle 都不动）。
4. 不碰保护资产：`.gitignore` 的既有修改；`cc_helper_app/integration_test/` 下四个 redesign 截图测试（`redesign_capture_stations.dart`、`redesign_capture_support.dart`、`redesign_capture_test.dart`、`redesign_sweep_test.dart`）；`cc_helper_app/tool/redesign_capture.sh`、`tool/redesign_capture_index.dart`；`docs/design/redesign-2026-11-30/`；其他会话的 `docs/android/research/personal-agent-*`。
5. 不推送、不合并；**只在用户要求时提交**。AD-042 ⑧ 冻结清单里除 `MainActivity.kt`、`AndroidManifest.xml` 之外的原生件仍冻结。
6. **禁止任何目录级或整仓的 `git checkout -- <路径>`、`git restore`、`git reset`、`git stash`、`git clean`**（2026-11-28 一次目录级 checkout 吞掉过 40 个文件的未提交修复）。
7. 断言一条不删、不放宽；新增或修改的用例必须是真的——把修复代码删掉后它应当失败。
8. 修复者与复核者必须是不同的 agent；复核发现逐条换人确认，确认员不把复核员的结论当证据。

**本机资源**（全局 AGENTS.md 有完整 10 条，这里只列与本项目相关的）

9. 重型任务串行：同一时间只跑一个 `flutter test` / `flutter build`，跨会话、跨项目也一样。启动前先盘点现有 Docker 栈与相关进程；Docker 查询失败不能当作没有容器。
10. 不启动 Android 模拟器；不启动 Docker 服务（本任务用不着）。
11. 不擅自停止其他项目、其他会话的服务（包括 `dining-saas`）；回收资源只用精确作用域的 stop，不用 `down -v`、`prune`。
12. 交付时报告实际验证范围、用过的服务、已释放与仍在运行的资源。

**真机**（用户的个人设备）

13. 保数据更新：只允许 `adb install -r`；禁止卸载、`pm clear`、`adb root`。
14. 不发送任何消息给真实模型；唯一例外是未配密钥的规则模式下测「打开设置 / 打开数据中心」导航。
15. 不读取、不拉取手机上除本次走查自己生成的文件以外的任何文件。
16. 不录音；不截取隐私：整屏截图先存 `/tmp/cc-helper-acceptance/`，裁出需要的区域后再读，整屏图看完即删，证据只留裁剪区域。
17. 不动系统设置（含 USB 共享页、`screen_off_timeout`）；不按快门；不去碰「清空对话历史」或任何删除类确认框。
18. 手机锁屏且设了密码时 adb 解不开——请用户手动解锁，此时不要安装或推送任何东西。

## 4. 剩余工作（按顺序）

### 步骤 0：安全快照（开工即做，建议）

因为全部未提交，改任何文件之前先在仓库外留一份：`git diff HEAD > /tmp/cc-helper-handoff-backup/tracked.patch`，并复制 §2.1 的 3 个未跟踪新文件。不要用提交代替（提交需用户发话）。

### 步骤 1：否定范围规则收口（先等用户在 A / B / C 里决定）

#### 1.1 这条规则是什么、在哪

- 文件：`cc_helper_app/lib/chat/voice_clean.dart`（518 行，没有 import 的纯 Dart）与 `cc_helper_app/test/chat/voice_clean_test.dart`（577 行；断言 45 → 87 条、用例 24 → 32 个）。相对 HEAD 共 +930 / −26 行。
- 作用：语音识别稿经模型整理后，整理稿要先过 `validatePolishedText(original:, polished:)` 才直发；不通过就回退直发本地清理稿（`voice_input.dart:331` 取原稿，`:389`、`:402` 校验，`:416` 回退）。所以这条规则的错误有两个方向：**误放行**（语义走样的整理稿被直接发出去）和**误拒**（忠实的整理稿被弃用，回退原文——安全，但少了整理）。
- 现行规则（主控定稿，第 4 轮已按此实现；原文在脚本第 435 行 `laterRules`）：
  1. 动作词 = 已识别动作词表 ∪ `_unrecognizedActions(text)`。
  2. 子句边界 = 空白与 Unicode 标点、符号（`RegExp(r'\d+(?:[.,:：，]\d+)*|[\s\p{P}\p{S}]+', unicode: true)`）；数字内部不分隔。识别稿常常完全没有分隔。
  3. 透明内容：去掉数字、语气词、透传词后为空。语气词表不含「了」；透传词 88 个。
  4. `isNegated(子句, 动作起点)`：取子句内动作之前最靠后的否定词 N（没有但接住上一子句的顺延时 N 在子句开头）；N 与动作之间有别的动作词 → 未否定；之间文本不透明 → 未否定；其余 → 被否定。
  5. 顺延：子句最靠后的否定词之后没有动作词、且之后文本透明，则传给下一个子句；严格读法还要求否定词之前只剩透传词、语气词、数字及「请」「麻烦」；只传一跳。
  6. 原稿严格、原稿宽松、整理稿严格、整理稿宽松四个「动作词:是否被否定」序列完全相同才通过。

#### 1.2 没关的缺口（当前返回值全部实测，与复核员推演 0 条不一致）

`true` = 整理稿被放行直发；`false` = 被拒、回退原文。探针共测 31 条样本，下表列 28 条，另 3 条同构样本并在 N1 行里。

| 编号 | 原稿 → 整理稿 | 当前 | 性质 |
|---|---|---|---|
| H1 | `牛奶不新鲜了删除牛奶` → `牛奶新鲜了删除牛奶不要` | true | 放行语义走样（高危） |
| H2 | `牛奶不新鲜了删除牛奶` → `删除牛奶不要` | true | 同上 |
| H3 | `不要买牛奶记一笔鸡蛋5` → `买牛奶记一笔鸡蛋5不要` | true | 同上 |
| H4 | `不要把牛奶删除` → `把牛奶删除，不要` | true | 同上 |
| H5 | `不要用力删除牛奶` → `用力删除牛奶，不要` | true | 同上 |
| H6 | `不要用力删除牛奶` → `不要用力。删除牛奶。` | true | 同上（用标点切断否定） |
| H7 | `不要 用力 删除牛奶` → `用力 删除牛奶 不要` | true | 同上 |
| H8 | `不要把牛奶 删除` → `把牛奶删除 不要` | true | 同上 |
| H9 | `不要用力删除牛奶` → `不用力，删除牛奶` | true | 同上 |
| M1a | `不要删除牛奶删除鸡蛋` → `不要删除鸡蛋，删除牛奶` | true | 同一动作两个宾语只对调（中危） |
| M1b | `删除鸡蛋不要删除牛奶` → `删除牛奶，不要删除鸡蛋` | true | 同上 |
| M2a | `不要删除牛奶和修改鸡蛋` → `不要删除牛奶，修改鸡蛋` | true | 并列动作被逗号切掉否定（中危） |
| M2b | `不要修改或删除记录` → `不要修改，或删除记录` | true | 同上 |
| J1 | `不要 再 删除牛奶` → `再 删除牛奶 不要` | true | 顺延只一跳带来的放行（修复席自述） |
| J2 | `不要 明天 删除牛奶` → `明天 删除牛奶 不要` | true | 同上 |
| J3 | `不要 帮我 删除牛奶` → `帮我 删除牛奶 不要` | true | 同上 |
| N1 | `不许删除牛奶` → `删除牛奶，不许` | true | 多字否定词只匹配首字；复核员认为多可读成同义改写、危害小（低危）。同构的 `不可删除牛奶` → `删除牛奶，不可`、`不准删除牛奶` → `删除牛奶，不准`、`没有删除牛奶` → `删除牛奶，没有` 实测同为 true |
| N2 | `没有删除牛奶` → `没删除牛奶` | false | 误拒（同上根因） |
| N3 | `不要把牛奶删除` → `不要删除牛奶` | false | 误拒（表外修饰语/宾语） |
| N4 | `不要全部删除牛奶` → `不要删除全部牛奶` | false | 误拒 |
| N5 | `别五点删除牛奶` → `五点别删除牛奶` | false | 误拒（中文数字时间词不透明） |
| J4 | `不要 再 删除牛奶` → `不要再删除牛奶` | false | 误拒（顺延只一跳） |
| J5 | `不要 明天 删除牛奶` → `明天不要删除牛奶` | false | 误拒（同上） |
| K1 | `不要 张三删除牛奶` → `张三不要删除牛奶` | false | 裁定内的已知局限：否定词前有实义词时回退原文 |
| K2 | `张三不要 删除牛奶` → `张三不要删除牛奶` | false | 同上 |
| K3 | `张三不要删除牛奶` → `张三不要删除牛奶` | true | 同上 |
| O1 | `勿删牛奶` → `删牛奶` | true | 范围外：`勿` 不在否定字表，HEAD 同样放行 |
| O2 | `不要删除牛奶记一笔鸡蛋` → `不要，删除牛奶，记一笔鸡蛋` | true | 语义忠实，放行是对的 |

对应的问题清单（第 4 轮两位复核员提出、逐条换人确认成立；位置在 `voice_clean.dart`）：高危 1 条（规则 4 的「之间文本不透明 → 未否定」的反面：H1–H9）；中危 2 条（M1、M2）；低危 4 条（N1–N5、透传词表 88 词只有 7 个被断言钉住、顺延进来的否定没有用例钉住、J1–J5）。

实现合乎定稿规则——缺口在规则和样本矩阵本身，不在修复席写错。相对 HEAD（完全没有归属校验）是净改善。

#### 1.3 三条路径

- **A 接受为已知局限**：不改代码。要做的是把这 7 条问题如实写进最终报告的「已知局限」。走工作流的话需要改脚本让流程跳过第 5 轮继续往后（§5.1）。
- **B 再补一轮规则**：先设计并用复刻模型验证，再派修复席（只改上面两个文件），然后完整门禁 + 两位新复核员。走工作流是改脚本里的规则与矩阵后修订运行（§5.1）。缺口可拆成四块：
  1. 结构缺口（H1–H9、J1–J3）：按规则判「不被否定」的否定词，整理稿把它挪到动作之后、或用标点切断后仍放行。修复席提的方向是新增「不支配任何动作的否定词不得挪位或被标点切断」；主控的初步思路是与归属无关的结构约束——对每个否定词比较它前后的动作词序列、以及它与下一个动作词之间有无边界，两侧一致才通过。**两个方向都没有验证过**；主控手推自己的思路会误拒矩阵里必须通过的 `不超过52.5元记一笔午餐` → `不超过52.5元，记一笔午餐`，不能直接用。
  2. 宾语归属（M1）：要比较被否定动作的宾语。
  3. 并列动作的否定继承（M2）：规则 4「之间有别的动作词 → 未否定」需要给连词（和、或、并、与、及、而）留例外，整理稿侧相应识别。
  4. 低危：多字否定词（没有、不许、不可、不准）整体匹配；中文数字时间词；顺延穿过「既无否定词也无动作词」的中间子句；透传词表与顺延进来的否定的用例。
- **C 就此打住**：不再改代码，也不做后面的阶段；最终报告写明现状，收口清理（§8），是否提交由用户定。

#### 1.4 B 路径的验证纪律（之前三轮都栽在这里）

- 先写一次性复刻模型（Python），在「现有 87 条断言 + 脚本矩阵 49 条 + 上面 31 条」上全部推演，只有裁定要翻的条数对得上才定稿。可参考 `/tmp/cc-helper-dev/round4/model.py`（复刻的是第 4 轮实现，要按新规则改）。模型自己也会有错，先用已知断言校准。
- 样本矩阵必须给「判定为否」的一侧也列对抗样本：每条判定规则都问一句「被判否的那些，能不能被反向利用」。前三轮的矩阵全是围绕归属的样本，49 条全过，却被复核员一轮找到高危。
- 修复席不能跑测试、分析、构建（工作流约束），指令里要写清楚。真实实现上的实测用一次性探针：`/opt/homebrew/bin/dart /tmp/cc-helper-dev/round4/probe_current.dart`（用 file URI 导入 `voice_clean.dart`，只读；本文 31 条的返回值就是它跑出来的）。
- 修完必须完整 `npm run check` + 两位没看过修复过程的复核员，发现逐条换人确认；仍有非低危问题就停下交用户。

### 步骤 2：并行修改痕迹复查（脚本 496–541 行）

- 背景：2026-12-05 03:34–04:19 两条运行（互不知情）同时按同一份问题清单修改了同一批文件。之后的完整门禁都过了，但没有人复查过是否留下重复或半截改动。
- 做法：一位没参与修复的只读复查员（脚本里叫「并行干扰复查员」）只看 15 个文件，只报五类问题：①同一个修法出现两份（重复的函数、分支、用例）；②没人调用的函数、变量或 import；③写了一半的分支、用例或注释；④两处逻辑互相矛盾；⑤为了让测试通过而删除或放宽的断言。每条给 `path:line` 与一句话证据。
- 15 个文件：`cc_helper_app/lib/chat/` 下的 `chat_controller.dart`、`prompts.dart`、`attachment_cache.dart`（未跟踪新文件，读全文）、`clear_chat_history.dart`、`widgets/chat_composer.dart`、`voice_clean.dart`、`voice_input.dart`；`cc_helper_app/lib/settings/settings_page.dart`；`cc_helper_app/test/chat/` 下的 `chat_controller_attachment_test.dart`、`chat_clear_history_test.dart`、`chat_composer_attachment_test.dart`、`voice_composer_widget_test.dart`、`voice_clean_test.dart`；`cc_helper_app/test/settings/` 下的 `data_group_clear_test.dart`、`settings_batch10_test.dart`。
- 非低危发现逐条换人确认，成立标准：当前代码里确实存在所指的重复、残留或矛盾，且是未提交改动引入的（用 `git show HEAD:<文件>` 对照）。
- 停下来的条件：复查员没能完成；或确认留下痕迹——处理之后要重新完整门禁再出包。

### 步骤 3：文档口径同步（脚本 543–550 行）

- 核对 `docs/android` 下与这些行为有关的口径，只改与当前代码明显不一致的句子：附件文件名不进入出网正文（历史回放同样是通用占位）；附件资料定界不可伪造；附件产物在消息完成后的清理时机（含重试、放弃、规则模式）；「清空对话历史」「清空全部数据」会清附件缓存并移除待发送附件；输入区提示优先级（附件提示优先于语音状态）；语音整理的否定与中文数字保护；语音稿在框时的长按行为以代码现状为准（文档若写了在 Android 上不可达的规则，改为如实描述并标注待真机验证）。
- 不改 AD-042 的冻结清单与其他历史决策，不新增决策条目。每处修改写明文件、原句、新句与代码依据。`package.json` 没有文档一致性守卫脚本，不用跑。
- 相关文档（上次更新是 2026-12-04 09:05，早于全部修复）：`docs/android/requirements/agent-chat.md`（其 2.5 语音输入、2.6 拍照与单文件附件、6 隐私口径、7 验收标准四节）、`docs/android/requirements/overview.md`、`docs/android/requirements/aux-ui.md`、`docs/android/architecture/development-plan.md`、`docs/android/history/decisions.md`（AD-044）、`docs/android/WORKING-CONTEXT.md`、`docs/design/design-spec.md`。
- 已知的一处过时：AD-044 四.d 写「应用内『隐私与关于』……尚无附件专属说明——登记为待办」，但 `cc_helper_app/lib/settings/settings_page.dart:1468-1470` 已经有附件出网披露句。这是实现现状描述，应更正；要不要另立决策条目由用户定。

### 步骤 4：最终完整门禁与 release 构建（脚本 552–563 行）

在仓库根目录顺序执行（重型任务串行）：

```bash
npm run check                   # = flutter analyze --no-pub；flutter test --concurrency=1；check_tokens / check_contrast / scan_bare_colors 三守卫
npm run build:android:release   # = cd cc_helper_app && flutter build apk --release
```

- 门禁日志落在 `$TMPDIR/cc-helper-chat-verify-<随机>/`。
- **现有的 `cc_helper_app/build/app/outputs/flutter-apk/app-release.apk` 是 2026-12-04 09:19 的旧包**，不含 12-05 的任何修复，不能装到手机上，必须重建。
- 构建环境：`JAVA_HOME=/opt/homebrew/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home`，`GRADLE_OPTS` 带 `-Dorg.gradle.workers.max=1`。
- 任一步失败都停下按真实日志修，不得以报告代替修复。

### 步骤 5：小米真机保数据验收（脚本 686–986 行，共 19 个检查项）

**前置核对（动手机之前）**

1. 设备：`/opt/homebrew/bin/adb -s b395b4ae shell getprop ro.product.model` 必须是 `M2007J1SC`，`get-state` 必须是 `device`。
2. 发布包：`/Users/LXH/Library/Android/sdk/build-tools/36.0.0/apksigner verify --print-certs <apk>` 的 Signer #1 SHA-256 必须与 `~/.android/debug.keystore` 的证书一致（手机上已装版本用的同一把钥匙，这样才能原地覆盖）；包名 `com.cchelper.app`；启动页 `com.cchelper.app.MainActivity`；`ic_launcher`、`ic_notification` 资源在包内。
3. 唤醒与解锁：`input keyevent 224` + `wm dismiss-keyguard`；`dumpsys window policy` 里 keyguard 仍 showing 的话，请用户手动解锁，此时什么都还没装。
4. 保数据安装：`/opt/homebrew/bin/adb -s b395b4ae install -r cc_helper_app/build/app/outputs/flutter-apk/app-release.apk`。之后核对 `dumpsys package com.cchelper.app` 的 `firstInstallTime` 不变、`lastUpdateTime` 变了。
5. 样例：脚本用 pymupdf 生成到 `/tmp/cc-helper-acceptance/samples`，再 `adb push` 到 `/sdcard/Documents/CC_HELPER_ACCEPTANCE`。样例有 `acc-image.png`（800×600）、`acc-plain.pdf`（3 页）、`acc-long.pdf`（12 页）、`acc-encrypted.pdf`、`acc-damaged.pdf`、`acc-broken.png`、`acc-notes.txt`、`acc-big.txt`（约 22 MB）、`acc-doc.docx`。生成脚本在脚本文本第 734–786 行 `makeSamples`，依赖 `/opt/homebrew/bin/python3` 的 pymupdf（已装 1.28.2）与 `/Users/LXH/.zcode/preinstalled-tools/production/bin/qpdf`。
6. 读图冒烟：走查靠读截图，先派一位「视觉冒烟员」截屏、裁出顶部 300 与底部 700 像素并读出来，确认它真的看得见屏幕（提示文字含「按住说话」，状态栏时间与设备时间相差 ≤3 分钟），再往下派。

**操作纪律**（完整提示词在脚本第 816 行 `devicePersona`，可直接复用）

- 只操作三个界面：CC Helper（`/opt/homebrew/bin/adb -s b395b4ae shell am start -n com.cchelper.app/.MainActivity`）、系统相机、系统文件选择器。不下拉通知栏，不打开其他应用。
- 截图：`/opt/homebrew/bin/adb -s b395b4ae exec-out screencap -p > 整屏.png`，再用 `/opt/homebrew/bin/ffmpeg -y -loglevel error -i 整屏.png -vf crop=宽:高:左:上 输出.png` 裁剪。对话页只读底部 700 像素（`crop=1080:700:0:1640`，键盘弹出时 `crop=1080:1400:0:940`）和顶部 300 像素（`crop=1080:300:0:0`）；相机界面只读顶部 300 像素；文件选择器与设置页可读整屏。裁剪必须用 ffmpeg，`sips` 带偏移不生效。
- 点击 `input tap X Y`、返回 `input keyevent 4`、退格 `input keyevent 67`。键盘开合后输入栏位置会变，必须重新截图取坐标。每次操作后等 1–2 秒再截图。
- 这台小米的已知限制（2026-11-29 批 11 实测）：MIUI 屏蔽 `uiautomator dump`；WeType 输入法会拦截 `input text`（连 ASCII 也进候选条）。可靠通路：ASCII = 键盘切到英文模式后 `input text`；中文 = 剪贴板 + 长按粘贴（空输入框才可靠）。脚本里的导航项用的是拼音候选法（`input text dakaishezhi` 后点候选「打开设置」）。输入通道走不通按 blocked 返回，不要判成与预期不符。
- 同一操作最多试 3 次，不成就按 blocked 返回。

**19 个检查项**

| # | 编号 | 预期 |
|---|---|---|
| 1 | `layout` | 底部只有一个胶囊输入栏：左相机、中间提示「发消息或按住说话」、右加号；顶部没有 logo、数据中心、设置、清空入口；键盘弹出时输入栏完整可见 |
| 2 | `typing` | 输入 `hello` 后出现发送按钮；删掉后恢复加号与提示文字 |
| 3 | `camera-cancel` | 系统相机被调起；取消后回到应用，没有附件条、没有报错，输入栏完好（不按快门） |
| 4 | `picker-cancel` | 系统文件选择器被调起；取消后回到应用，没有附件条 |
| 5 | `pick-image` | 附件条出现，含 `acc-image.png` |
| 6 | `pick-pdf-replace` | 再加 `acc-plain.pdf` 后附件条只剩它，并显示 3 页 |
| 7 | `pick-encrypted` | 提示「这份 PDF 加了密，请先解除密码再添加。」 |
| 8 | `pick-long-pdf` | 附件条显示 `acc-long.pdf`，并有类似「这份 PDF 共 12 页，只附上了前 8 页」的说明 |
| 9 | `pick-damaged` | 提示「这份 PDF 打不开，可能已损坏或不是有效的 PDF。」 |
| 10 | `pick-broken-image` | 提示「这张图片读不出来，请换一张再试。」 |
| 11 | `pick-txt` | 附件条含 `acc-notes.txt` 与大小 |
| 12 | `pick-doc` | 再加 `acc-doc.docx` 后附件条只剩它 |
| 13 | `pick-big` | 提示「文件超过 20MB，添加不了。」 |
| 14 | `remove` | 点附件条移除按钮后附件条消失，输入栏恢复初始提示 |
| 15 | `timeout-open` | 系统文件选择器已打开 |
| 16 | `timeout` | 选择器开着超过 2 分钟后再选 `acc-notes.txt`：提示「读取附件超时了，请再试一次。」，没有新附件条 |
| 17 | `nav-settings` | 发送「打开设置」后直接跳到设置页，对话里不新增消息 |
| 18 | `nav-data-center` | 发送「打开数据中心」后直接跳到数据中心页，对话里不新增消息 |
| 19 | `settings-entry` | 设置页「数据」组有「清空对话历史」入口（只看不点） |

- 17–19 有前置：只有输入栏上方提示行显示「未配置密钥」这类文字（说明手机上没配真实模型密钥）才做发送测试；否则三项都按 blocked 返回，不发送。输入框里本来有文字也按 blocked 返回。
- 出现与预期不符就停下（后面大多依赖同一条链路）：最小修复 → 完整门禁 → release → 保数据更新 → 换一个 tag 回归。
- 每项结论要有裁剪后的截图作证。走查完由一位没操作过手机的「真机结果复核员」只凭截图逐项核对；pass 而截图不支持的降为 blocked。

**收尾**：收起键盘、删掉本次输入的文字（只删明显是走查输入的 `hello`、`打开设置`、`打开数据中心` 或其拼音片段）、移除附件条、回到聊天页；`adb shell rm -r /sdcard/Documents/CC_HELPER_ACCEPTANCE`；最后截图确认。

### 步骤 6：证据 PDF 与最终报告（脚本 1008–1066 行）

- 证据 PDF：把 `/tmp/cc-helper-acceptance/evidence/` 下的裁剪图用 pymupdf 整理成 `.zcode/workflow-drafts/真机验收证据.pdf`（每张图上方一行说明，JPEG 压缩，≤16MB）。
- 最终报告必须写清：实际验证范围；19 项各自的 pass / fail / blocked 与原因；否定范围规则的裁定与已知局限（A 路径下列 §1.2 的 7 条问题）；其他未派修低危（§6.2）；未覆盖项；仍待用户确认的事项（§7）；改动文件清单；资源与凭据提醒（§7 末条）。
- 脚本里现成的「未覆盖」口径：实际拍照返回附件条的链路（不按快门，留用户手测）；语音相关（按住说话、语音整理后直发、语音稿在框时的长按行为）需要录音，自动化未执行；真实模型对图片与 PDF 的理解能力未验证；本轮改动未提交、未推送。

## 5. 两种执行方式

### 5.1 续跑或修订既有工作流（推荐：后面 5 个阶段都已写好，前面的步骤走缓存）

- 先加载 `dynamic-workflows` skill（上下文压缩后会失效）。
- 运行状态用 `GetWorkflowRun` 查。工作流数据库在 `~/.zcode/cli/db/db.sqlite`（只读打开：`file:…?mode=ro`；表 `dwf_run`、`dwf_node`、`dwf_actor`）。
- **原样续跑**（`ResumeWorkflowRun`）：前面的步骤从缓存回放，被中断的第 5 轮修复席重新派发，提示词不变——它拿到的还是旧规则与旧矩阵，而第 4 轮修复席已报告这些缺口要改规则才能处理。只适合「想让第 5 轮再试一次」的情况。
- **改脚本续**：在脚本文件上改，再 `AmendWorkflow` + `path`。**每次都必须显式传 `subagent_model`**（不传会回落到会话模型），提交后查 `dwf_actor.resolved_model`。
  - A 路径的改法示意：把循环上界 `round<=5` 改成 `round<=4`（不再派第 5 轮）；在 `if(!laterClosed){…}`（第 487–490 行）里把 `laterOpen` 记为「用户裁决接受为已知局限」后放行到痕迹复查；同时把最终报告里「未修」条目的措辞改对（现在写的是「低危或未获独立确认」，对高危不成立），并加进「未覆盖」清单。
  - B 路径的改法：更新第 435 行 `laterRules`、第 436 行 `laterMatrix`（必要时连同两位复核员的 focus 文案），修复席与复核员会自动拿到新版本。
  - 改之前备份脚本；改动只放在已完成步骤之后就能全走缓存（回放只要几十秒）；`commandRunner` 文本与第 0 轮修复席的提示词是缓存键，不要动。新写的段先用带桩片段预演。
- 已停止的运行被 Amend 之后不一定标成 `superseded`：之后不要再 Resume 旧运行，并核对项目里只有一条运行在跑。
- 手动 Resume 曾出现过 `InputHashMismatch` 直接 errored（errored 的运行不可续跑）；遇到就直接 Amend。
- 别的会话续跑时完成通知不会送到新会话，用后台只读轮询等状态变化。
- bigmodel 个人版有 5 小时用量上限（code 1308）：触顶后运行停下，额度重置约 1 分钟后自动续跑，不要手动 Resume 或 Amend。
- GLM-5.4 子代理偶发空响应（「no text, no tool calls」）；脚本里的 `askRepairStable` / `askReviewStable` / `askConfirmStable` 已带三次同文重试。

### 5.2 不用工作流，接手 agent 直接做

- 每个阶段的提示词都在脚本里，可以原样拿来派子代理：痕迹复查员 518–519 行、确认员 527–528 行、文档同步员 544–546 行、走查员 816–943 行、证据复核员 951 行、收尾员 975 行。
- 保留的纪律不变：修复者与复核者分离、发现逐条确认、每次修复后完整门禁、重型任务串行、§3 的真机约束。
- 代价：之前的运行记录与缓存用不上，报告要自己汇总。

## 6. 问题台账

### 6.1 否定范围规则

见 §1.2：高危 1 条、中危 2 条、低危 4 条，全部经第 4 轮独立确认，等用户决定（§7 第 1 项）。

### 6.2 其他未派修的低危（最终报告要列，不要顺手修）

- 动作词表样本与扩词表——需要产品裁决。
- `_permissionHint` 无条件覆盖输入区提示行（HEAD 同样）。
- 规则模式下的文案与「删附件产物」的实际行为不一致。
- `attachment_cache.dart` 的删除分支没有用例。
- 附件测试只靠 `_settle()` 等待，偶发误红。
- Kotlin 侧一条：PDF 写盘失败被报成「损坏」。
- 旧链遗留的 5 条审查候选（本轮开头逐条换人核实过）：2 条确认不成立、未派修，如实留档即可（`chat_controller.dart` 的「历史重复写入」「copyWith 清不掉路径」）；3 条当时确认成立并已分别并入修复片处理（设置页「清空全部数据」的指引文案、语音导航后仍提示「语音已整理并发送。」、附件失效提示里的「移除」操作）。核实原文在当前运行的运行记录里；各片是否关闭以修复报告为准。

### 6.3 AD-044 已登记的实现限制（非本轮缺陷，不要擅自扩范围）

仅单附件；规则模式读不了附件且无重试按钮；模型失败降级时规则兜底不接管带附件的消息；旧版本回写历史会丢 attachment 字段。

## 7. 待用户裁决或确认

1. **否定范围规则怎么收口**：A 接受为已知局限后走后面的流程 / B 再补一轮规则 / C 就此打住。主控此前推荐 A（相对 HEAD 是净改善，缺口在规则本身，再收紧要先解决 §1.3 的误拒陷阱）。**用户尚未选择。**
2. 附件交互默认（§1.3）是否成立。
3. 真机走查的四条操作默认（§1.3）是否成立。
4. 语音稿在输入框时的长按行为——待用户裁决的产品取舍，代码未改。
5. 动作词表样本与扩词表（§6.2）。
6. 是否提交、是否推送（目前全部未提交、未推送）。
7. 接手后是否继续用工作流，以及子代理模型。
8. 凭据提醒：早期旧链曾向 MiniMax 接口实发 13 次请求，已建议用户轮换该凭据；最终交付时再提醒一次。

## 8. 收口清理清单

| 对象 | 现状 | 处置 |
|---|---|---|
| `/tmp/cc-helper-dev/`（22MB） | 装配与预演素材：`round4/model.py`、`round4/probe_current.dart`、`round4/round45-block.ts`、`round4-findings.txt`（第 4 轮复核原文 30KB）、`rehearsal45-header.ts` 等 | B 路径还要用；全部收口后删除 |
| `.zcode/workflow-drafts/` 下的预演素材 | `真机洞体预演.snippet.ts`、`真机验收-尾段.dwf.ts`、`真机验收-填洞体.dwf.ts`、`关闭复核缺陷-洞体.dwf.ts` | 不属于交付物，收口后可删；运行脚本本体保留 |
| 门禁日志 `$TMPDIR/cc-helper-chat-verify-*` | 9 个目录，约 3MB | 证据，保留 |
| `/tmp/cc-helper-acceptance/` | 空 | 真机段结束后只应剩裁剪证据；整屏图必须已删 |
| 手机 `/sdcard/Documents/CC_HELPER_ACCEPTANCE` | 不存在（真机段没走到） | 真机段结束时由脚本删除，结束前再核对一次 |
| 旧 release 包 | 2026-12-04 09:19 构建 | 步骤 4 重建即覆盖 |
| 本文件 | `docs/development/handoffs/2026-12-05-chat-input-revamp-handoff.md`，未跟踪 | 不随功能代码一起提交；用完由用户处置 |

## 9. 路径与命令索引

| 用途 | 路径 / 命令 |
|---|---|
| 仓库根 | `/Users/LXH/claude/CC-Helper-Android` |
| 运行脚本 | `.zcode/workflow-drafts/完成聊天输入改造剩余验证-真机版.dwf.ts` |
| 关键行 | 43–104 门禁执行器；221 修复席通用约束；330–341 `runGate`；434–491 第 4–5 轮循环；496–541 痕迹复查；543–550 文档同步；552–594 最终门禁、release、修复报告；686–786 设备/发布包探针与样例生成；816 走查纪律提示词；889–915 走查计划；965–986 验收与收尾；1008–1066 证据与最终报告 |
| 决策登记 | `docs/android/history/decisions.md` 的 AD-044（本次改造）、AD-042（冻结清单） |
| 工具 | `/opt/homebrew/bin/adb`、`/opt/homebrew/bin/dart`、`/opt/homebrew/bin/python3`、`/opt/homebrew/bin/ffmpeg`、`/usr/bin/keytool`、build-tools 36.0.0 的 `apksigner` 与 `aapt2` |
| 工作流数据库 | `~/.zcode/cli/db/db.sqlite`（只读） |

## 10. 环境与踩过的坑

- 每次 Bash 调用后 cwd 会重置回仓库根；一律用绝对路径，或命令里先 `cd`。
- 本机是 zsh：`--include=*.dart` 这类 glob 要加引号，否则报 no matches found；`grep` 是 ugrep，不支持 `\1` 反向引用。
- `testWidgets` 的 FakeAsync 下 `dart:io` 的真实 IO 永不完成：表现为单条用例空等 10 分钟超时，或后续界面状态不更新。修法是把 IO 放进 `tester.runAsync`，触发 IO 的点按之后循环「`runAsync(Future.delayed)` → `pump()`」再 `pumpAndSettle`。看到恰好 10 分钟的超时先查这个，不要加时长。
- 修复席不能自己跑测试，所以上面这条要写进给它的指令里。
- 给子代理看门禁失败时用有界摘要：Flutter 失败的首错在输出开头，原始日志尾部会让修复席空转。
- 长文档写完要回读全文并用脚本校验表格列数——Write 偶尔会夹带草稿片段而回执仍报成功。
