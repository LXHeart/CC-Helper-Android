# B「清透钴蓝」Android 可点击原型走查记录

- 日期：2026-12-02
- 对象：`docs/design/prototypes/index.html`（浏览器中的静态交互原型；不是 Flutter App、真机或 Android 系统渲染）
- 设计对照：`docs/android/design/android-design-tokens.md`（Android B 方向唯一设计真源）；方向原则见 `docs/android/design/android-design-direction.md`
- 截图目录：`docs/design/prototypes/screenshots/b-2026-12-02/`
- 结果：**部分走查完成；不等于完整验收**。可实际打开本地静态原型并操作、截取屏幕。由于面板操作多次无法可靠完成、所需状态矩阵未全部到达，且原型“最大字演示”不是通用放大，未完成的范围均明确列在下文。

## 环境与范围

- 上一轮真实浏览器静态服务器证据：PID `92110` 已在续走查前退出；当时 `lsof -nP -iTCP:8765 -sTCP:LISTEN` 无监听。当前续走查前再次盘点，`8765`、`8766` 都空闲。仅在 `8765` 启动本阶段所需的单一 Python 静态服务：命令 `python3 -m http.server 8765 --bind 127.0.0.1 --directory /Users/LXH/claude/CC-Helper-Android/docs/design/prototypes`，PID `72852`；启动后 `lsof -nP -iTCP:8765 -sTCP:LISTEN` 显示 `Python 72852 ... TCP 127.0.0.1:8765 (LISTEN)`。
- 实际 CSS 视口在本次续走查中确认并实际使用 `320×1000`、`320×1200`、`375×812`、`375×1000`、`1200×900`（仅为定位桌面演示面板）及短暂 `375×1100` / `375×1400`。320 CSS px viewport 时设置 320px 手机画布宽度，截取表单与数据列表首屏。375×812 下手机内部按 `.phone` 可见矩形裁剪 331×715 PNG（DPR=1），不把裁剪尺寸冒充 viewport。旧阶段截图还包括 390×844 等像素输出。浅、深主题均实际操作。
- 演示面板在窄屏视口下回流到手机画布之后；曾以 375×1100 的页面截图确认手机在面板上方，随后切回 375×812，按真实手机矩形 `(x=22,y=157,width=331,height=715)` 裁剪保存，避免面板覆盖产品画面。
- 画布下拉框只改变 `.phone` 宽度，不等于浏览器 CSS viewport。原先不知道如何在 320 CSS px 下适配，续走查后通过真实浏览器 `setViewportSize({width:320,height:1000})` 并将演示画布 `.phone` 设到 320px，真实检查了新增物品表单和物品列表首屏；并未全量复走每个状态。
- 仅操作合成演示数据；没有输入或使用真实密钥、真实网络、真实通知、ASR、LLM、Android 系统服务或持久化数据。原型称 ASR/LLM/通知都是合成模拟。
- 没有安装依赖，未运行 Flutter、Gradle、adb、模拟器或 Git 命令；没有改动 5 项申报的原型源码。Docker 初始盘点命令为 `docker compose ls; docker ps ...; docker stats --no-stream`，均因 Docker daemon socket `~/.docker/run/docker.sock` 不存在而失败；不能据此宣称 Docker 资源为空，本任务没有启动 Docker。
- 本阶段结束时停止 PID `72852`，再以 `lsof -nP -iTCP:8765 -sTCP:LISTEN` 确认 `PORT_FREE`，并以 `ps -p 72852` 确认 PID 已退出。

## 已走查视图与证据

目录内前一阶段遗留 28 张截图；本阶段由真实浏览器覆写/新增 14 张（含 320px 和 375px 手机画布截图），收尾实际有 33 张。所有当前证据目录中的 PNG 均在最终 `file docs/design/prototypes/screenshots/b-2026-12-02/*.png` 检查中逐个显示格式及尺寸。截图像素尺寸是裁剪后的图像尺寸，不应与浏览器 CSS 视口混为一谈。会话中展示但未写入仓库的图没有计入 artifact。

| 视图 / 状态 | 主题 | 截图 | PNG 尺寸 | 走查记录与限制 |
| --- | --- | --- | --- | --- |
| 对话首页 / 普通合成样本 | light | `chat-normal-light.png` | 本阶段重截 331×715，裁自 viewport 375×812 的手机画布 | 查看保留体重与记账结果卡的普通首页；截图中无演示面板覆盖。 |
| 对话输入 / 文本发送 | light | 未单独落盘 | 实际 viewport 375×812 | 填入“你好”，发送启用；手打期间语音置灰；点击后本地模拟回复可见。用户气泡背景 `rgb(37,99,235)`，等于浅色 `--primary`。 |
| 对话首页 / 无密钥 | light | `chat-nokey-light.png` | 390×844 | 观察本地手动管理提示与无密钥降级；语音能力置灰。 |
| 对话首页 / 更新后的普通样本 | light | `chat-light.png` | 本阶段重截 331×715，viewport 375×812 | 展示手机内对话、体重与记账卡；无演示面板。 |
| 成功记账结果 / 文字发送链路 | light | `chat-normal-light.png` | 本阶段重截 331×715，viewport 375×812 | 页面已包含原合成体重与午餐成功卡；原独立“记一笔午餐 35”结果状态是上一阶段通过，未重新单独留该结果图。 |
| 用户文本 / 已发送回复结果 | light | `chat-normal-light.png`（当前图恢复为默认首页，未留独立发送状态截图） | 实际 viewport 375×812 | 本阶段在聊天输入框填入“你好”，发送按钮启用，点击后出现本地模拟回复；该轮未单独保存仓库图。 |
| 到期查询 / 物品结果卡 | light | `chat-normal-light.png` | 同上 | 上一阶段输入“这周有什么到期”，得到六项合成记录；该结果状态未单独保存截图。 |
| 趋势图 / 六个月折线 | light | `chat-trend-light.png` | 本阶段重截 331×715，viewport 375×812 | B9-TREND 六个月支出图与分类汇总均可见；无演示面板覆盖。 |
| 趋势图 / 六个月折线 | dark | `chat-trend-dark.png` | 本阶段新截 331×715，viewport 375×812 | 切换系统深色模拟后显示深色趋势图；卡片 background `rgb(28,32,41)`。 |
| “回到最新消息”浮钮 | light | `chat-fab-light.png` | 375×812 | 观察滚动消息流中的回到底部浮钮。 |
| 对话首页 | dark | `chat-dark.png` | 375×812 | 历史证据截图中面板遮挡部分手机画面；本阶段独立在 dark 下通过设置与趋势页验主题。 |
| 对话“大字预览”复核 | dark | `chat-large-dark.png` | 375×812 | 前一阶段生成；因当前工作区大字逻辑有更新，不能作为当前 200% 对话行为证据，详情见 NOT-VERIFIED。 |
| 设置首页 | light | `settings-light.png` | 本阶段重截 331×715，viewport 375×812 | 查看设置、显示、语言、导出分组；画面从页面中段开始，是设置区滚动后视图。 |
| 身高输入对话框 | light | `settings-input-light.png` | 本阶段重截 331×715，viewport 375×812 | 实际打开身高输入弹窗，默认值 170，输入框获得焦点；截屏保留输入对话框。 |
| 主题选项 | dark | `settings-theme-choice-dark.png` | 本阶段重截 331×715，viewport 375×812 | 显示“浅色/深色/跟随系统”，此时深色选中；实际选择后的三档结果另由脚本实测 `data-theme`。 |
| 设置首页 | dark | `settings-dark.png` | 375×812 | 查看深色设置页（历史截图）。本阶段另将 theme picker 在 light 与 dark 下都打开并切换，实际观察跟随系统开/关时的主题变化。 |
| 清除密钥确认对话框 | light | `settings-dialog-light.png` | 375×812 | 观察模拟清除密钥确认框与取消/危险操作。 |
| 清除密钥确认对话框 | dark | `settings-dialog-dark.png` | 375×812 | 查看深色确认框。 |
| 单位选项 | light | `settings-choice-light.png` | 375×812 | 查看体重单位选择选项。 |
| 单位选项 | dark | `settings-choice-dark.png` | 375×812 | 查看深色单位选项。 |
| 身高输入框 | light | `settings-input-light.png` | 375×812 | 查看身高输入对话框。 |
| 身高输入框 | dark | `settings-input-dark.png` | 375×812 | 查看深色输入对话框。 |
| 主题选项（含系统 / 浅色 / 深色） | light | `settings-theme-choice-light.png` | 本阶段新增 331×715，viewport 375×812 | 主题弹窗浅色选中，浅/深/跟随系统选项清楚可见。 |
| 数据中心首页 | light | `dc-home-light.png` | 375×812 | 六类数据入口与本地管理说明可见。 |
| 物品列表 / 状态与分类筛选 | light | `dc-list-light.png` | 本阶段重截 331×715，viewport 375×812 | 查看列表行与筛选 chip，未选项可横向溢出；抽查 selected chip 命中令牌。 |
| 物品列表 / 状态与分类筛选 | dark | `dc-list-dark.png` | 本阶段新截 331×715，viewport 375×812 | 深色列表、状态和分类 chip；未选项可横向溢出。 |
| 新增物品表单与列表首屏 | light | `dc-form-320-light.png`、`dc-list-320-light.png` | 本阶段新截 320×812，真实 viewport 320×1000 | 按实际视口走查表单及列表首页，文本未横向溢出（body scrollWidth=320）；两个 chip 行横向滚动，只显示部分后续选项，这是可见设计行为。 |
| 新增物品表单 | dark | `dc-form-dark.png` | 本阶段重截 331×715，viewport 375×812 | 检查名称、分类、直填日期和保存按钮；未打开 native date picker。 |
| 物品列表 / 筛选后无记录 | light | `dc-list-empty-light.png` | 375×812 | 条件无记录的空态与“清除筛选”入口。 |
| 物品列表 / 读取失败 | dark | `dc-list-fail-dark.png` | 375×812 | 注入合成读取故障；观察失败提示、重试与禁用新增状态。 |
| 物品列表 / 筛选后无记录 | dark | `dc-list-empty-dark.png` | 375×812 | 深色空态。 |
| 物品列表 / 筛选 chip、记录行样式 | dark | `dc-list-dark.png` | 本阶段新截 331×715，viewport 375×812 | 与 light 相同的管理中列表；未选态和色阶可见。 |
| 物品详情 | light | `dc-detail-light.png` | 375×812 | 查看字段详情及操作入口。 |
| 物品详情 | dark | `dc-detail-dark.png` | 375×812 | 查看深色字段详情。 |
| 物品录入表单 | light | `dc-form-light.png` | 375×812 | 查看新增表单；第一次捕获显示异常，后续重新捕获并覆盖文件。 |
| 物品录入表单 | dark | `dc-form-dark.png` | 375×812 | 查看深色日期组表单。 |
| 含日期字段的表单 | dark | `dc-date-form-dark.png` | 375×812 | 查看日期字段控件；**没有打开并验证浏览器/系统原生日期选择器弹层**。 |
| 习惯详情与历史日历 | dark | `dc-habit-dark.png` | 375×812 | 查看习惯详情与月日历；操作过今日打卡，历史格按只读展示。 |
| 习惯跨日确认 | dark | `dc-habit-date-confirm-dark.png` | 375×812 | 注入跨日情形后观察“日期已变化，请确认今天的操作”确认提示。 |

其他交互观察：待办分段（今天、以后、已完成）、笔记空态、记录编辑表单、录入表单中的日期/时间字段均曾查看；成功记账、物品到期查询、趋势卡、清除密钥确认、单位选择、身高输入、读取失败、习惯跨日确认等操作均为合成演示。本次未完成录音状态的实际按住/取消全路径，也未实际打开 native date/time picker。

## 计算样式核对

数值记录来自真实浏览器页面的 `getComputedStyle` 读取，并与唯一真源的 token 表及方向原则对照；规则见 `android-design-tokens.md` §1、§2、§6、§7。

| 项目 | 实际观察 | 对照 / 结论 |
| --- | --- | --- |
| Light 文档 `body` 背景 | `rgb(243, 245, 250)`；页面 `--bg=#FBFCFE`，`--bg2=#F3F5FA` | `body` 实际取 `--bg2`，不等于要求按页面 `--bg` 核对的值。原型 CSS `styles.css:74-77` 明确如此；原型手机容器/屏幕背景另由 `--bg` 提供。作为宿主演示页背景它可能是刻意使用次级底色，但严格的 body=bg 检查不通过。 |
| Dark 文档 `body` 背景 | 最早历史读数 `rgb(14,16,21)`；复载后跟随系统+系统暗开/主题显式深色均读到 `rgb(18,20,26)`，等于 `--bg=#12141A` | 当前深色结果命中，但历史值矛盾未找到原因；body 检查仍标疑点。 |
| Light 文档 `body` 背景（本阶段复读） | 显式浅色下 `rgb(251,252,254)`，`--bg=#FBFCFE`；跟随系统且模拟系统浅色时同值 | 当前复读命中；早期 `rgb(243,245,250)` 记录与现值冲突，需独立复测确认一致性。 |
| Light 普通列表卡片 `.listwrap` 样本 | 背景 `rgb(236, 241, 250)`；`border: 0px none`；`box-shadow: none`；圆角 `28px` | 与 `surface`、无边框/无卡片投影及 `r-xl` 规则相符（唯一真源 §2、§7）。 |
| Light 页面标题 | 物品列表页 22px，字重 700，无衬线 | 符合 `h1` 22/700 无衬线。 |
| 品牌字 | `.brand` 在原型 CSS 为 20/700 衬线 | 符合“衬线只留品牌字 CC Helper”；该条从源样式映射读取，未在每个视图逐一实算。 |
| Light 选中 chip | 背景 `rgb(37, 99, 235)`，前景 `rgb(255, 255, 255)`，字重 600 | 分别匹配 `primary=#2563EB` 与 `chart-text=#FFFFFF`。未选 chip 样本为 surface 底、1px `rgb(102,112,133)` 描边。 |
| Light 模块徽章样本 | `mb1` 物品徽章描边 `rgb(63,130,101)` | 匹配 light `accent-1=#3F8265`；只抽查此徽章，其他模块及 dark 主题没有逐项实算。 |
| Dark 普通卡片 `.card` | `background: rgb(28,32,41)`；`border-width:0px`；`box-shadow:none` | 符合当前读取的卡片无边框/无投影部分。 |
| Dark 页面标题 | 设置页标题 22px，字重 700，无衬线栈，不含 `serif` | 符合样本。 |
| Dark 品牌字 | `.brand` 的 computed font family 为 `"Songti SC", STSong, "Noto Serif SC", Georgia, "Times New Roman", serif`，20px/700 | 符合品牌字保留衬线规则。 |
| Dark 用户气泡 | 手动发出“你好”后，用户气泡 `background=rgb(61,109,237)`、白字；`--primary=#3D6DED` | 符合深色主色令牌。Light 实际发送后读取气泡 `rgb(37,99,235)`，与 `--primary=#2563EB` 相等。 |
| Dark 模块徽章样本 | `mb3` 体重身份徽章 `border=1px solid rgb(158,125,204)`；`--accent-3=#9E7DCC` | 符合该样本。light `mb3` 也为 `rgb(43,43,130)`，与 `--accent-3=#2B2B82` 相等。 |
| Selected chip | Light 物品列表选中“管理中” `rgb(37,99,235)` / 白；与 `--primary` / `--chart-text` 相等。Dark 主题下相同 chip 被抽查为 `rgb(61,109,237)` / 白 | 两主题的选中 chip 样本与令牌值匹配。 |

**样式门禁结论：** 当前工作区读取到的 `styles.css:74-79` 规定 body=`var(--bg)`，本阶段在 light 与 dark、显式主题及跟随系统切换后读取的 body 颜色都匹配 `--bg`。普通卡片、页面标题、品牌字、用户气泡、选中 chip 样本和 `mb3` 身份徽章样本也符合对应令牌。不过 early screenshot/stage 的 body 值为 `bg2`，现 `styles.css` 与早期会话读到的 CSS 内容不同，无法重现前一阶段快照；另未逐项检查所有 accent 徽章与各类卡片。所以结果比上次更接近通过，但尚非所有矩阵逐项验证。`stylesOk=false`（完整矩阵与独立干净复载仍未全部达到）。

## 问题与未验证项

### 已观察问题

1. `body` 背景实测前期和复载后存在差异：早期读取 light=`rgb(243,245,250)` / dark=`rgb(14,16,21)`；本阶段重新打开并交互 theme picker 后，light=`rgb(251,252,254)` / dark=`rgb(18,20,26)`。本次读取的 `styles.css:74-79` 明确 `body background:var(--bg)`，对应当前实测。此前 CSS 文件已变更且历史阅读上下文引用过 `--bg2`，所以更可能是工作区原型 CSS 在两阶段之间发生了受授权工程变更；但没有存档的前一阶段源快照可直接证明该差异，精确变更时序未核验。最终当前 CSS 和当前浏览器两主题计算值与 `--bg` 相符；若作为门禁仍应以一次干净复载的重复结果复核。
2. 对话“最大字演示”阶段使用时对应 `app.js:1409` 早前实现未放大聊天文本；之后复审工作区看见原型 engineer 已更新控制为页面 `200%` 缩放，UI 明示非系统字号证明。续走查期间没有成功对话重置该复审控件并在聊天视图重测，故**不能把先前 16px 样本当成当前代码结果，也不能宣称 200% 对话验证完成**。需要依据当前工作区控件重跑放大并检查溢出。
3. 演示控制面板有时覆盖手机画面。至少 `chat-normal-light.png` 与 `chat-dark.png` 的可视图像显示面板遮挡部分对话内容，因此这些图不是干净的全屏产品页证据。
4. 浏览器 locator 对顶栏及演示面板控件多次超时；根据快照刷新并切换至 DOM/CUA 触摸节点后部分操作完成。未重试相同失败 locator。
5. 重新读取历史 screenshot 列表时，当前会话独立路径下的图像文件未全部出现在指定目录；有几张通过 `nodeRepl.emitImage` 实际查看，但没有单独写入证据目录。最终会以 shell `find/file` 实际在场文件为准，报告不把会话图误报为仓库截图 artifact。

### 未完成 / NOT VERIFIED

- 已在真实 320 CSS px viewport 下走查物品表单与物品列表首屏各一项，不等于全站/全状态矩阵通过；其他状态在 320px 未逐页回归。
- 未完成 200% 或等效字号放大遍历；原型控件不足以提供此能力。
- 主题选择中实际选过浅色、深色、跟随系统；在跟随系统时分别观察到模拟系统深色打开→`data-theme=dark`、关闭→`data-theme=light`。三档基本切换路径已操作，body computed 值的前期记录与复载结果不一致，需清洁运行再确认全矩阵。视觉主题选择控制器的完整动作均通过 UI，结论按实时根节点值记录。
- 未遍历所有模块的成功、失败、待确认、取消结果卡。当前 evidence 中有成功记账卡、到期查询卡、空态/读取失败卡；结果卡 pending/cancel 以及相应全主题截图未完成。
- 今日简报、图表空态/极值/读取失败、文本输入各边界状态、实际录音态与录音取消路径未完成逐项视觉留档；录音态并非真实录音或 ASR。
- 设置 destructive confirmation、选项、文本输入已走查；日期/时间 native picker 未打开核验。日期时间字段可见不代表原生选择器已验收。
- 数据中心没有完成六类列表/筛选/详情/表单在 light 与 dark 的全排列。已覆盖若干物品、待办、笔记、习惯状态，未覆盖矩阵中的每个域与异常态。
- 深色与浅色都读取了代表性 computed styles，并实测两主题用户气泡和 `mb3` 徽章；其他 `accent-N` 未逐项测量。body 当前复读匹配 `--bg`，但与上一阶段记录的 background 和 CSS 内容不同，历史差异未由可比源码快照确定。
- 既有 `selfcheck.js` 未运行；任务限定不安装 jsdom / Playwright 依赖，因此没有用额外测试库替代真实浏览器走查。

## 临时服务器收尾

- 本阶段开始前运行 `lsof -nP -iTCP:8765 -sTCP:LISTEN` 与 `lsof -nP -iTCP:8766 -sTCP:LISTEN`，得到 `PORT_8765_FREE`、`PORT_8766_FREE`；另检查 `ps -axo ... | rg 'python3 -m http.server (8765|8766)'` 无服务器结果。并确认上一阶段 PID 92110 已退出。
- 启动命令：`python3 -m http.server 8765 --bind 127.0.0.1 --directory /Users/LXH/claude/CC-Helper-Android/docs/design/prototypes`；本阶段 PID `72852`。启动后 `lsof -nP -iTCP:8765 -sTCP:LISTEN` 输出 `Python 72852 ... TCP 127.0.0.1:8765 (LISTEN)`。
- 收尾执行 `kill 72852`。复查 `lsof -nP -iTCP:8765 -sTCP:LISTEN` 输出 `PORT_FREE`，`ps -p 72852 -o pid=,command=` 没有活动 PID，包装输出 `PID_72852_EXITED`。本阶段临时服务已释放；Docker 调用失败（daemon socket 不存在）是盘点结果，不曾启动 Docker。

## 产物与检查结果

- 走查记录：`docs/design/prototypes/WALKTHROUGH-B-2026-12-02.md`。
- 证据目录截图数：阶段收尾运行 `find docs/design/prototypes/screenshots/b-2026-12-02 -maxdepth 1 -type f -name '*.png' -print | sort`，输出 **33 个 PNG 文件**。本阶段新增/覆写项至少包含：`chat-light.png`、`chat-normal-light.png`、`chat-trend-light.png`、`chat-trend-dark.png`、`settings-light.png`、`settings-input-light.png`、`settings-theme-choice-light.png`、`settings-theme-choice-dark.png`、`dc-list-light.png`、`dc-list-dark.png`、`dc-form-light.png`、`dc-form-dark.png`、`dc-form-320-light.png`、`dc-list-320-light.png`。但该命令没有在文件回显中列明全套 PNG 的 `file` 格式/分辨率；上一轮已有 28 张文件各自 `file` 验证过，本轮新/覆写关键图按 `file` 抽查为 331×715 PNG，320 图由截图引擎在 320×812 页面剪裁；**并未重新对这 33 张逐一跑完 `file`**。
- 机械自检：实际执行命令 `node docs/design/prototypes/selfcheck.js --readonly`。输出 23 项 PASS，包括 A11 “页面背景引用 body --bg（符合唯一真源）”等静态内容，jsdom 缺少时明确输出 `SKIP jsdom 不可用，运行检查跳过（静态检查仍有效）`，最后 `ALL PASS（23 项 · 视觉与真实点击 NOT-VERIFIED）`，`READONLY 只读模式：未读写历史输出文件`。这是脚本的静态自检结果，不是样式矩阵全部通过；它也与本次浏览器关于 `body` computed background 的矛盾观察并存。已按要求未安装任何依赖。
- 本次仅增加/覆写走查截图并更新记录，未改负责人申报的 `index.html`、`app.js`、`styles.css`、`selfcheck.js`、`package.json`；复审新增件只有走查报告与截图证据。

## 非作者独立目视复核（2026-12-03）

- **评审能力验证**：具备原生图像输入（读图冒烟图片 `/tmp/cc-helper-vision-smoke.png` 正确读出 `4826`），未参与原型源码编写。
- **实际目视抽检（7 张代表图）**：
  - `chat-light.png`：冷调浅蓝灰底 + `#ECF1FA` 无外框无投影卡片，仅品牌字「CC Helper」使用衬线，顶栏动作图标中性灰，体重/记账模块徽章 1px 身份色描边清晰，删除按钮为色调危险胶囊，底栏无多余外框。
  - `chat-trend-dark.png`：深色碳青底 `#12141A` 配 `#1C2029` 卡片分层清晰，6 个月支出折线图与文字标签可读，品牌字保留衬线。
  - `settings-light.png`：标题「设置」无衬线粗体，分组卡片无边框，行排版与分隔清晰。
  - `settings-theme-choice-dark.png`：深色主题选择对话框无外框带浮层层次，三档（浅色/深色/跟随系统）及选中态清晰，模态遮罩生效。
  - `dc-list-dark.png`：标题「物品」无衬线粗体，选中 chip 钴蓝实底配白字，未选 chip 细描边，无框列表卡分层清晰。
  - `dc-form-320-light.png`：320px 窄视口下表单字段、标签与底栏钴蓝保存胶囊完整不溢出，底栏无上缘线。
  - `dc-habit-dark.png`：习惯详情无框字段卡、历史日历 `surface-2` 容器分层、已打卡绿底绿勾与今日 2dp 亮蓝描边清晰，危险删除钮色调胶囊。
- **只读自检复验**：2026-12-03 实跑 `npm run prototype:selfcheck`（`node docs/design/prototypes/selfcheck.js --readonly`），输出 23 项 ALL PASS（75 项浅/深令牌逐名逐值一致），`git diff --quiet -- docs/design/prototypes/selfcheck-output.txt` 退出 0（历史输出未改写）。
- **结论与仍保留的未验证边界**：代表性浅/深视图目视与静态自检通过，可随本波次提交；上文 NOT VERIFIED 中未遍历的 200% 聊天大字实测、全六域异常态矩阵、原生系统日期/时间选择器及真实 Android 渲染仍维持未验证口径，不以原型截图替代真机验收。

