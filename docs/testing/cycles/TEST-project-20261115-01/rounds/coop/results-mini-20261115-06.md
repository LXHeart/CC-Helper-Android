# 执行记录：TEST-project-20261115-01/coop/mini/20261115-06（配合轮：375×812 视口 · project-024 多模块截图 + todo-005 居中断言 + kit-001 滚动补拍）

本文件仅由小程序执行席「摸得着」追加；主理人原样代存须注明作者/保存者。原失败及每次 attempt 保留。

源码快照/测试资产/需求契约版本：源码 git HEAD=`e848f53`（`miniprogram/` 工作区 clean，末次改动提交 8e2ab07）；测试资产=三件套 v1.0（test-plan/test-cases/coverage，2026-11-15 设计档，本席**未改三件套**）；需求=六模块需求 2026-11-06-3、原型 2026-11-06-4 修订1、契约 N/A（零后端 D-010）、data-model v1.1；**实际构建部署标识**：无部署，模拟器运行态=**本机微信开发者工具模拟器（直用 `miniprogram/` 工程，Q-T-03 主理人裁定）**；环境/会话/Mock 边界：本机 macOS darwin 27.0.0 arm64 + 微信开发者工具（**进程一直在跑、项目窗口开着、9420 端口 LISTEN**；**本席未开第二套栈、未重开窗、未 quit、未改任何 IDE 设置（含机型）**）；执行入口=**双入口**（同一席串行使用、同一模拟器、互不并发）：①**wechatide CLI v0.3.11 skill-call**（clientName=ZCode；`check_wechatide_status --skill-version 0.3.11` 本席开工前实测 ok：loginExpired=false / loginUser=冲冲冲 / versionRelation=equal / cliTokenRequired=false / mcpTokenRequired=true；本会话未暴露微信 MCP→按包内指南走 CLI，不涉 MCP 令牌）；②**Node 端 miniprogram-automator 0.13.0**（`ws://127.0.0.1:9420`；本轮用于：CLI 选择器只命中首个时的多元素读取/点击、`ov-tabbar` 自定义组件 XPath 穿透、撤销条 5 秒窗口单脚本连做、像素级几何取证辅助脚本宿主（pngjs））。**Mock 边界：本轮未启用任何 IDE 级 mock，也未注入任何应用上下文替身**（`automation_wx_api` 未调用 mock/restore；无任何 `wx.*` 替换）——全部为真实运行态读数 + 真实 UI 操作 + 真实产品写入。
本轮选集（**3 条执行**：**project-024**（③独有 P1 · 375×812 多模块截图判定）、**todo-005**（P1 · D-207 居中，含 375 联动）、**kit-001**（P1 · 冒烟；**本轮仅补拍** 375×812 目录页滚动过程，**主断言已于 smoke 轮执行并 PASS，不重复计数、不改判**）。
未选（本轮未选，不计分母）：周期唯一 TC 共 66 条 → 本轮执行 2 + 补拍 1 → **未选 64**（其余为 round-1/round-2 已执行或采信候选）。
授权指针：state.authorization_ref=用户 2026-11-15「开始验证吧」+启动答复（全周期语义含本机模拟器执行）；本轮具体沿用口径=**本机模拟器操作 / E2ET- 前缀合成种子（组前重置、收尾恢复②等效基线）/ 截图归档**；边界=**不接真实付费/外发、不 build_npm、不改业务代码与产物配置、结束不 quit 不关窗、不改 IDE 机型设置、不写三件套与其他目录**（本席只写本 results + `screenshots/coop-375/` + 本周期 `fixtures/coop/`）。
资源持有者：**小程序执行席「摸得着」单席独占 GUI**（N=6 内 GUI 无论名额均单席；无 Web/API 并发；本席**不再委派**任何后代）。
**起止时间**：**2026-11-15 22:22 +08:00 ~ 2026-11-15 22:41 +08:00**（设备时钟 `date` 实测；全程未改系统时间）。

---

## 预检与基线核对（开工前置）

| 项 | 实测值 | 依据/说明 |
|---|---|---|
| 开发者工具进程/窗口/端口 | `lsof -nP -iTCP:9420 -sTCP:LISTEN` → `wechatweb 61040 … TCP 127.0.0.1:9420 (LISTEN)`；项目窗口**开着** | 主理人交回；**本席未开第二套栈、未重开窗、未 quit、未改机型** |
| wechatide CLI | v0.3.11（skills 根 `/Applications/wechatwebdevtools.app/Contents/Resources/app.asar.unpacked/wechatide-skill`）；`check_wechatide_status` → ok：loginExpired=false、loginUser=冲冲冲、versionRelation=equal、cliTokenRequired=false、mcpTokenRequired=true | 包内微信指南「版本、登录、客户端授权与 pending」 |
| **视口校验（首要）** | `wx.getWindowInfo()` / `wx.getSystemInfoSync()` 实测：**screenWidth/Height = 375 × 812**（机型 = **iPhone 12/13 mini**，brand=devtools、version=8.0.5、SDKVersion=3.18.0、pixelRatio=3）；**windowWidth = 375（精确等于目标宽）**；**windowHeight = 721**；statusBarHeight=47；safeArea=(0,47)-(375,778) | ⚠️ **口径披露（与派发卡字面不符，按实测如实登记）**：派发卡要求「windowHeight=812（±0）」，实测 **721 ≠ 812**。经核：微信小程序 `windowHeight` **结构上必然** = 屏幕高 − 状态栏 47 − 导航栏 44（812−91=721）；**前四轮同一模拟器在 iPhone 12/13 (Pro) 390×844 机型下 windowHeight 同样只到 753**（844−47−44=753），即「375×812」在本项目历轮口径中指**机型分辨率（屏幕尺寸）**而非 app 窗口高。**判定：机型切换已生效（Pro 390×844 → mini 375×812，windowWidth 由 390 变 375）→ 视口前置满足，按 375 宽窄屏视口执行**；本偏差**登记备查**（若主理人坚持字面 windowHeight=812，该判据在任何机型下均不可满足 → 需改判据口径）；**本席未动任何 IDE 设置**（机型本身已按要求切换，未触发「不符即停」分支） |
| 当前页（开工） | route=`/pages/overview/index`、title=今日总览、query={} | 主理人交回时的冷启动态 |
| 模拟器 storage 实测（开工基线） | **3 键**：`__qa_toasts__`、`shelf-life-manager-v1`（v5/14 键）、`shelf-life-manager-v1_prefs`；与 `fixtures/baseline-storage-20261115-01.json` **逐键逐字面一致**（`KEYS_EQUAL=True` / `ALL_EQUAL=True`，脚本 `/tmp/e2e-coop/cmp-baseline.py`） | **T-28 处理沿用**：基线文件首行为 CLI banner、外层为 wechatide envelope → 解析先剥首个 `{` 前内容、再取 `result.result.result` 下三键；读数存档 `fixtures/coop/coop-start-storage.json` |
| 坐标口径（实测） | `automation_element_action --action offset/size` 与 automator `element.offset()/size()` 返回的都是**相对 app 窗口（0,0)-(375,721) 的坐标**（非整屏）：实证——kit 目录首条 `.card.item` 在 scrollTop=0 时 offset.top=242.5，而同位置整屏截图 = (242.5+91)×(1280/812) ≈ 526 图像px ✔；实测设备整屏 608×1316 图像px ↔ 375×812 CSS px（scale 1.621333），app 窗口顶 = 状态栏 47 + 导航栏 44 = 91 CSS px | 本轮所有几何断言统一用该口径（与前四轮一致）；截图整屏含状态栏与导航栏 |
| 工具教训（沿用前批 T-1~T-34 + 本轮新增 T-35~T-38） | ①**T-35（新）**：`automation_element_action --action scrollTo` 在本环境**不是页面纵向滚动**，而是「滚动到指定 x,y」——只传 `--value` 会报 `x and y are required`；页面纵向滚动用 `automation_viewport_action --action pageScrollTo --scroll-top N` ✔；②**T-36（新）**：`--action scrollHeight/scrollWidth` 对 `.page` 返回 `{"result": null}`（取不到值）→ 改用 `--action size`（元素自身盒尺寸）+ 逐元素 offset 差值反推滚动量（scrollTop 0/480/960/1440/1907 → 首条 `.card.item` top 242.5/−237.5/−717.5/−1197.5/−1664.5，**Δ 与设定值逐段精确相等**）；③**T-37（新）**：`scroll-view` 的**横向**滚动可用 `automation_element_action --action touchmove --selector ".chips" --x 200 --y 285 --touches '[{"identifier":0,"pageX":200,"pageY":285}]'` 真实拖动触发（实测 `.chip` 首枚 left 由 16 → −73，末枚「开发」完整露出）→ 横向 scroll-view 的 375 窄屏行为可取证；④**T-38（新）**：**seed 写进 storage 后必须 `simulator_refresh` 冷重启才生效**——`automation_navigate --action reLaunch` 只重建页面、**模块级内存缓存（`utils/storage.js` 的 db）不重读盘**，表现为「seed 已写入但总览仍显示旧数据」（实测：reLaunch 后总览仍显示基线的 1 件/¥25.00，refresh 后才显示 P24C 的 1/2/4 件/¥32.00）→ **写盘型夹具一律「写盘→refresh→冷启动态核对」**；⑤T-8 复证：`simulator_refresh` 会清 mock 注册表（本轮**无 mock**，收尾 refresh 仅用于冷重启落证）；⑥T-28/T-29 复证：console 健康断言走 CLI 多模式并集（`grep -n .` / `-i error` / `-i warn` / `-i fail` / `-i exception` / `-i uncaught`）；⑦T-22 复证：属性选择器带引号可用（`.drawer-row[data-id="kit"]`、`.task-tick[data-id="t_e2et_p24_1"]` 实测命中）；⑧T-31/T-32 复证：XPath `//view[@class="slot"]` 命中精确 class（expiry 底栏「设置」），XPath tap 后核对 `after.path`；⑨**T-33 复证**：`ov-tabbar` 自定义组件内部节点仍无法用页面级 selectorQuery / automator `offset()`/`size()`/`domProperty` 测几何（实测 `domProperty` 返回 `[null,null,0,0,null,null]`）→ fab 几何走**像素实测**（深色簇检测）；⑩T-25 复证：canvas 节点查询仍不可用 → weight stats 的图表取证走**渲染 wxml + 页面 data + 截图 + 元素 rect**（不依赖 canvas 通道） | 批1~批4 + 本轮实测 |
| 画面取证约束 | 截图按 `screenshots/coop-375/{case}/attempt-1/NN-*.png` 唯一命名；**CLI 截图实为 JPEG → 统一 `sips -s format png` 转存 PNG**（脚本 `/tmp/e2e-coop/shot.sh`）；**补拍不覆盖原图**（kit-001 补拍在独立目录 `coop-375/kit-001/attempt-1/`，不覆盖 smoke 轮原图；同批内重命名保留而非覆盖：`02-overview-drawer-open-seed0-baseline.png` 保留并另拍 `04-overview-drawer-open-p24c.png`）；像素级文字几何另取 `--optimize false` 原始 PNG（608×1316）作测量底片，测量值与归档图交叉复核一致 | 包内视觉协议 |

---

## 逐次事实

### E2E-TC-project-024：375×812 视口多模块截图判定（③独有 P1 · 必需）

**方法与环境**：wechatide CLI v0.3.11 skill-call（`automation_evaluate` 读系统/页面 data、`automation_element_action` offset/size/attribute/style/text/tap/input、`automation_navigate` navigateBack/reLaunch、`automation_viewport_action` pageScrollTo、`simulator_screenshot`、`get_simulator_console`）+ Node miniprogram-automator 0.13.0（多元素几何枚举、`ov-tabbar` XPath 穿透、撤销条 5 秒窗口单脚本连做、pngjs 像素测量）；真实 UI 入口导航（总览抽屉 → 模块根页；模块内真实按钮）；**种子=组 P24C**（E2ET- 前缀，items 4 / weights 6 / ledger 3 / todo 4）+ 组 P24E（保质期空态）；**无任何 mock**。

| 断言 | 目标页面/判据 | 实际方法 | 实测数值与事实 | 五态 | 证据 |
|---|---|---|---|---|---|
| **P1** | 总览：四快捷**等宽**不横溢 | automator 多元素几何 | `.quickitem` 四枚：**宽度全 = 79.75px**（等宽 ✔）；left = 16 / 103.75 / 191.5 / 279.25，right 最右 = **359.00** = 内容区右缘（`.page` padding-left/right = 16px → 内容区 16..359）→ **不横溢** ✔；图标 `.qi` 32×32 @39.875/127.625/215.375/303.125，文字 `.qt` 39×19.5 四枚同宽同排 ✔ | **PASS** | `screenshots/coop-375/project-024/attempt-1/01-overview-top.png`；读数 `fixtures/coop/m-overview.json` |
| **P2** | 总览：**两并排卡文字换行不横溢** | automator 多元素几何 + 渲染读数 | 两张 `.ovcard-sm`（待办 / 瘦了么）：left = **16** 与 **191.5**，width 各 **167.5**，right = 183.5 / **359.00**（= 内容区右缘）→ 卡片本身不横溢 ✔；卡内文本框 `.ovmain-label` / `.ovmain-v` / `.ovcopy` / `.ovview` 宽 **141.5**（= 167.5 − 左右内边距），left 29 / 204.5，right ≤ **170.5 / 346.0** → **文字在卡内换行、无一元素越过 359** ✔；实测文本：「待办 / 今日到期 / 2 项 / 已逾期 1 项 / 查看待办 →」与「瘦了么 / 今日体重 / 67.5 公斤 / 11月15日 / 较上次 +0.1 公斤 / 查看体重 →」 | **PASS** | `01-overview-top.png`、`03-overview-scrolled-bottom.png`；读数 `m-overview3.json` |
| **P3** | 抽屉开：宽 = **min(320px, 100%−40px)** | CLI offset/size | `.drawer`：left=0、top=0、**width=320**、height=**721**（= app 窗口全高）；min(320, 375−40=335) = **320** ✔（`width:320px; max-width:calc(100% - 40px)` 实际生效）；抽屉内五行按序 = 保质期管家 / 记账 / 待办 / 瘦了么 / 百宝箱 ✔ | **PASS** | `04-overview-drawer-open-p24c.png`（另有 `02-overview-drawer-open-seed0-baseline.png` = 开工前基线数据下同机位补留，未覆盖） |
| **P4** | expiry home（含 **7 日条**）：内容不横溢 | automator 多元素几何 | `.page` 宽 **375**（= 视口，无横溢）；`.weekstrip` **343**（16..359）；7 枚 `.weekday` 各 **45.5703125**（left 16 / 65.57 / 115.14 / 164.71 / 214.28 / 263.85 / 313.42，最右 right = **358.99** ≈ 359）→ **7 列等宽平铺、禁横向滚动、不溢出** ✔；4 条 `.item` 卡片各 **343**（16..359）✔；筛选 chips 4 枚高 **44**、left 16/90/178/252，最右 right=**316** ✔ | **PASS** | `05-expiry-home-top.png`、`06-expiry-home-weekstrip-and-list.png`、`07-expiry-home-scrolled-bottom.png`；读数 `m-expiry.json` |
| **P5** | expiry home：**fab 不遮空态文案、滚动后可见**（OBS-1 观察联动） | 页面元素 rect + **像素级 fab 实测** + 滚动前后对照 | **首屏（scrollTop=0，P24E 空态）**：空态标题 `.t1`「还没有物品」=(36, **645.49**)-(339,**673.99**)；说明 `.t2`（2 行）=(36,**681.99**)-(339,**729.59**)；出口 `.go`「添加物品」=(116.5,749.59)-(258.5,805.59)。**fab 像素实测**（深色簇检测，full-res 608×1316，scale 1.621333）= **(159.13, 633.71)-(217.11, 691.07)**，尺寸 **58.00×58.00**（与 `custom-tab-bar/index.wxss` 的 `width:58px;height:58px` 吻合）→ **首屏 fab ∩ .t1：y 重叠 28.50px、x 重叠 58.00px；fab ∩ .t2：y 重叠 9.08px** → 首屏存在遮挡（**OBS-1 在 375 的复现**）。**滚动后（scrollTop=216.59=最大）**：`.t1`=(36,**428.99**)-(339,457.49)、`.t2`=(36,**465.49**)-(339,513.09)、`.go`=(116.5,**533.09**)-(258.5,589.09) → **三者全部位于 fab 上缘 633.71 之上（余量 44.62px）→ 空态文案与「添加物品」出口完整可见、不被遮挡** ✔（同图目视一致） | **PASS**（判据原文「滚动后可见」达标；**首屏遮挡为 OBS-1 同源现象，如实登记为 OBS-1@375 复现，见「探索性会话与口径观察」**） | `18-expiry-home-empty-state.png`（首屏）、`19-expiry-home-empty-state-scrolled.png`（滚动后）；像素件 `fixtures/coop/pixel-measurements-coop-375.json` → `expiry_empty_fab_clusters`；读数 `m-expiryempty.json` / `m-expiryempty2.json` |
| **P6** | expiry add：内容不横溢 | automator 几何 + 渲染读数 | `.page` 宽 **375**、高 1013.59（可滚）；分类 chips 容器 `.chips` 307 宽（34..341）；保存键 `.btn-primary`「保存物品」left=16、**width=343**、right=**359**（= 内容区全宽）；无元素 right > 359 ✔ | **PASS** | `08-expiry-add-top.png`、`09-expiry-add-scrolled.png`；读数 `m-add.json` |
| **P7** | ledger add：**保存按钮可见可点**（F-02-AC-15） | 真实输入 + 真实选择分类 + 真实点击 | 空表时 `.save-btn` `disabled=**true**`、`class="btn-primary save-btn disabled"`、原因文案「请输入金额」（诚实）；真实输入金额 `12.34` → 预览「将记为 ¥12.34」；真实点开分类层（`.cat-pick` → `.cat-opt`「餐饮」）→ `form={type:expense, amount:"12.34", categoryId:"food", categoryName:"餐饮", date:"2026-11-15"}`、`canSave=**true**`、原因文案转为「确认金额、分类和日期后保存」、`.save-btn` `disabled=**false**`、`class="btn-primary save-btn"`（无 disabled）；按钮 rect = (95.5,**621**)-(279.5,**677**)，**完全落在视口 0..721 内、未被任何固定层覆盖** ✔；**真实点击「保存账目」→ 落库一条**：`led_1794753093319_1` / type=expense / amountFen=**1234** / categoryId=food / date=2026-11-15（存储回读确认），并按产品自身逻辑回总览 ✔ | **PASS** | `10-ledger-add-fixed-savebar.png`；读数 `m-ledgeradd*.json`、`coop-after-ledger-save.json` |
| **P8** | ledger add：**固定区不盖分类/日期/备注**（F-02-AC-15） | 页面滚动到底 + 逐元素 rect | `.save-bar`（吸底保存区）固定在 **top=587、bottom=721**（高 134，含原因行 18 + 按钮 56 + 安全区）；**页面滚到最大（scrollTop=68.5）时**：分类 `.cat-pick` = (291,189)-(341,233)、日期 `.field-val` = (262.5,288.5)-(337,309.5)、备注 `.note-row` = (34,**411**)-(341,**455**) → **备注块 bottom 455 < 保存区 top 587（余量 132px）→ 固定区不盖分类/日期/备注** ✔（scrollTop=0 时备注 bottom=512，同样 < 587） | **PASS** | `10-ledger-add-fixed-savebar.png`；读数 `m-ledgeradd2.json` / `m-ledgeradd3.json` |
| **P9** | todo add：保存按钮**整体与文字**相对内容区水平居中、左右留白相等 | 几何 + 计算样式 + **像素级文字墨迹** | `.td-actions`（吸底）padding-left/right = **16px**；内容区 = 16..359（宽 343）；`.td-save`：left=**95.5**、width=**184**、right=**279.5** → **左留白 95.5−16 = 79.5px，右留白 359−279.5 = 79.5px（相等）**；**计算样式** `margin-left=79.5px`、`margin-right=79.5px`（对称）、`text-align=center`、`box-sizing=border-box`、`width=184px`、padding 0；**像素级文字墨迹**（pngjs，全分辨率 PNG，scale 1.621333）：白字墨迹 bbox = x **154.81..220.19**、y 679.07..693.87 CSS px → **墨迹中心 X = 187.81**，**按钮盒中心 X = 187.50** → **Δ = 0.31px**（≈0.17%，「保存」仅 2 字、墨迹窄、抗锯齿敏感）→ **文字相对按钮盒居中** ✔；最后一行提示 `.td-hint`「还没配置识别密钥…」bottom=**587.5** < 吸底区 top=**614** → **不遮字段** ✔ | **PASS** | `screenshots/coop-375/todo-005/attempt-1/03-todo-add-top.png`、`04-todo-add-input-focused-keyboard.png`；像素件 `pixel-measurements-coop-375.json` → `todo_add_save_btn`；读数 `m-todoadd.json` / `m-todoadd2.json` |
| **P10** | todo list：新建待办按钮**整体与文字**水平居中、左右留白相等 | 同上 | `.td-bottom`（固定底栏）left=0、top=**614**、width=375、height=107；padding-left/right = **16px** → 内容盒 16..359；`.td-add-btn`：left=**95.5**、width=**184**、right=**279.5**、top=623、height=56 → **左右留白各 79.5px（相等）**；计算样式 `margin-left=margin-right=79.5px`、`text-align=center`；**像素级文字墨迹**：bbox x **154.81..220.19** → **墨迹中心 X = 187.50 = 按钮盒中心 187.50 → Δ = 0.00px** ✔（同一测量在归档 JPEG→PNG 图上复算同样 Δ=0.00，交叉一致）；`.tab` 三枚 width 各 114.34、left 16/130.34/244.67、最右 right=**359.01** → 不横溢 ✔ | **PASS** | `todo-005/attempt-1/01-todo-list-top.png`、`02-todo-list-scrolled-bottom.png`；像素件 `todo_list_new_task_btn` + `todo_list_archived_jpeg_png_crosscheck`；读数 `m-todolist*.json` |
| **P11** | todo list：**不遮末条** / 不遮撤销条 | 逐元素 rect（scrollTop=0 与最大）+ 撤销条在场脚本 | **末条**：scrollTop=0 时末条 `.task-wrap`（E2ET-今日待办B）bottom=**612.5** < 底栏 top=**614**（余量 1.5px）；滚到最大（scrollTop=5.5）时 bottom=**607.0**（余量 7.0px）→ **任何滚动位置末条均不被底栏遮住** ✔；**撤销条**：单脚本内完成一条（`t_e2et_p24_1`，耗时 <1s，落在 5 秒窗口内）→ `undo.text="已完成「E2ET-今日待办A」"`、today 段 2 条 → 1 条；`.undo-bar` = (12,**551**)-(363,**607**)，`.td-bottom` top=**614** → **撤销条 bottom 607 < 614（余量 7px）→ 二者不叠** ✔（同图目视一致） | **PASS** | `todo-005/attempt-1/05-todo-undo-bar-in-5s.png`；读数 `m-todolist2.json` / `m-todolist3.json` |
| **P12** | weight add：**数字键盘区不横溢** | 几何 + 真实聚焦 | `.page` 宽 375；**数字输入区** `.value-row` = (34,51.5)-(**341**,111.5)（宽 307）；`.value-input` (34..279)、`.value-unit`「公斤」(287..341) → 区内两件 right ≤ **341** < 359 ✔；`.qdate` 三枚（今天/昨天/前天）56×46 @34/98/162、right ≤ 218 ✔；底部「取消」`.btn-ghost` = (16,604)-(131,648)、「保存」`.btn-primary` = (131,598)-(**359**,654) → 合计 16..359 不横溢 ✔ | **PASS** | `13-weight-add.png`、`14-weight-add-keyboard.png`；读数 `m-weightadd*.json` |
| **P13** | weight stats：**图表不横溢** | 几何 | `.page` 宽 375、高 967.5；区间切换 `.ranges` 16..359，3 枚 `.range`（30 天/90 天/全部）各 109 宽、left 16/133/250、right 最右 = **359** ✔；`.chart-card` 16..359；`.chart-row` (28,105.5)-(**347**,286)；`.chart-y` 28..83、`.chart-plot` 83..**347**、`.chart-cv` 264×160、`.chart-unit` 83..347、`.chart-legend` 28..347 → **图表区所有元素 right ≤ 347 < 375，无横溢** ✔ | **PASS** | `15-weight-stats-chart.png`、`16-weight-stats-scrolled.png`；读数 `m-wstats.json` / `m-wstats2.json` |
| **P14** | weight stats：**Y 轴刻度可读** | 渲染文本 + 元素 rect + 截图目视 | `.chart-y` 内 4 枚 `.chart-y-tick` 文本**逐字** =「**67**」「**67.5**」「**68**」「**68.5**」，各 49×**16.5**（left 28、right 77）、纵向 top 111.5 / 155.33 / 199.16 / 242.98（等距 43.83）→ 刻度为独立文本节点、字高 16.5px，**未被裁切/未重叠/未越界** ✔；截图目视：67 / 67.5 / 68 / 68.5 清晰可读，X 轴「11 月 10 日 / 11 月 15 日」与图例「每次记录 / 最近7次参考均值」完整 | **PASS** | `15-weight-stats-chart.png` |
| **P15** | 设置中心（focus=expiry）：**分组 chips 44px 热区可辨** | 几何 + class/数据读数 + 截图 | `pages/settings/index?focus=expiry`（真实入口：总览抽屉→保质期管家→底栏「设置」，XPath `//view[@class="slot"]`）；`data.focus="expiry"`、groups[0].key="expiry"/on=**true**；5 枚 `.chip`：**高度全 = 44px** ✔；保质期 chip class=**"chip on"**（选中态可辨）、left=16 w=**78**；记账 104..168；待办 178..242；瘦了么 252..**330**（第一行 4 枚，最右 right=**330** < 359 ✔）；通用 16..80（**第二行**）；`.card` 三张各 16..359 ✔ | **PASS** | `17-settings-center-focus-expiry.png`；读数 `m-settings.json` / `m-settings2.json` |

**project-024 小结**：15 条必需断言 **15/15 命中 → PASS**（1 条附带口径披露 = P5 的首屏遮挡为 OBS-1 同源复现，见下）。**无条件项说明**：TC 原文「todo add（含**键盘态如可**）」——本机桌面模拟器**未启用软键盘**（真实聚焦 `.td-input` / `.value-input` 后画面无键盘层），故「键盘态」按 TC 的「如可」条件**不适用**；已用**无键盘态下的固定保存区可见性 + 不遮字段 + 文字居中**覆盖同源判据，并在 `04-todo-add-input-focused-keyboard.png` / `14-weight-add-keyboard.png` 留「聚焦后无键盘」的事实图。

### E2E-TC-todo-005：保存按钮与新建按钮居中（375×812 联动 · P1 · 必需）

| 断言 | 预期 | 实测 | 五态 |
|---|---|---|---|
| **A** 390 视口下保存按钮整体与文字相对内容区水平居中、左右留白相等（几何：rect 读数） | 同一几何判据 | ⚠️ **口径说明**：A 原文写「**390 当前视口**」——该措辞写于用户切机型**之前**（设计时视口=390）；本轮视口已被用户切至 **375×812**（派发卡明确「本批全部用例在此视口执行」），**390 口径本轮无法实测**（本席不得改 IDE 机型）。按**同一几何判据**在 375 实测：todo add `.td-save` 左右留白**各 79.5px**、计算样式 margin 左右对称 79.5px、像素墨迹中心 187.81 vs 按钮盒中心 187.50（Δ=0.31px）→ **375 口径达标**；**390 口径的既有数值见②qa-batch2 D-207（实测左右留白各 103px 相等），本席不自行采信②证据，仅登记出处**，供审核人按采信流程裁定 | **PASS**（375 口径实测通过；390 口径按本轮视口约束不可复现 → **如实登记，未以未测充作已测**） |
| **B** 列表 / 空态固定「新建待办」按钮同口径 | 两态一致 | **列表态**（P24C，4 条待办）：`.td-add-btn` left=95.5 / right=279.5 → 左右留白**各 79.5px**；计算样式 margin-left=right=**79.5px**、`text-align=center`；像素墨迹 bbox x **154.81..220.19** → **中心 187.50 = 按钮中心 187.50（Δ=0.00）**。**全库空态**（P24T，删 `_todo` 键）：`data.empty=true`、`.empty-card` 16..359、`.empty-t`「还没有待办」、`.empty-btn` 两枚（说一句话 95.5..279.5 / 手动添加 95.5..279.5）；**固定「新建待办」仍在**（`.td-bottom` 614..721、`.td-add-btn` **95.5..279.5**、margin-left=right=**79.5px**、像素墨迹中心 **187.50**、Δ=**0.00**）→ **两态同口径，达标** ✔ | **PASS** |
| **C** 375×812 视口：同断言 + **不遮末条/撤销条** | 同上 + 不遮 | 同断言：见 A/B（留白各 79.5px、墨迹 Δ=0.00）。不遮末条：末条 bottom **612.5**（scrollTop=0）/ **607.0**（最大滚动）均 < 底栏 top **614** ✔。不遮撤销条：`.undo-bar` (12,551)-(363,**607**) < 底栏 top **614**，余量 **7px**，同图目视二者分离 ✔ | **PASS** |
| **D** 不因 margin 与 100% 宽叠加而右移 | 不右移 | **margin-left = margin-right = 79.5px（完全对称）** → 无叠加右移；按钮盒 **95.5..279.5**，**右缘 279.5 < 内容区右缘 359（余量 79.5px）**、盒中心 187.5 = 内容区中心（16+343/2=187.5）✔；另注：页面声明的 `width:100%` 在小程序 `<button>` 上**不被平台采纳**（实测计算值仍为 184px 平台固定宽，与 `pages/todo/add.wxss` 注释记载一致），因此「margin + 100% 宽叠加」这一失效路径在本实现下**不成立** | **PASS** |

**todo-005 小结**：A~D 全 4 条必需断言命中 → **PASS**；A 的 390 口径按视口约束不可复现已如实登记（未伪造 390 实测）。证据：`screenshots/coop-375/todo-005/attempt-1/01-todo-list-top.png`、`02-todo-list-scrolled-bottom.png`、`03-todo-add-top.png`、`04-todo-add-input-focused-keyboard.png`、`05-todo-undo-bar-in-5s.png`、`06-todo-list-empty-state.png`；像素件 `fixtures/coop/pixel-measurements-coop-375.json`；读数 `fixtures/coop/m-todolist*.json` / `m-todoadd*.json` / `m-todoempty.json`。

### E2E-TC-kit-001（补拍）：百宝箱目录页在 375×812 下的滚动过程

**性质**：kit-001 主断言 A~E（29 项目录 / 搜索三词 / 3 个工具页往返 / console 零 error / 零 setStorage）**已于 smoke 轮执行并 PASS**（`rounds/smoke/results-mini-20261115-01.md`），本轮**不重复计数、不改判**，仅按 state「kit 目录滚动补拍」补 375×812 视口下的**滚动过程图像证据**。

| 补拍项 | 实测与事实 |
|---|---|
| 真实入口 | 总览 → 底栏「模块」→ 抽屉「百宝箱」行（`.drawer-row[data-id="kit"]`）→ `pages/kit/index`（标题「百宝箱」）✔ |
| 目录规模（回归确认） | 页面 data `items` 计数 = **29**（与 smoke 轮一致），分类 chips 6 项（全部/图片/拼图/计算/其他/开发），`showRec=true`、`empty=false`、`q=""` |
| 纵向滚动过程（**5 段补拍**） | `pageScrollTo` 0 / 480 / 960 / 1440 / 1907；`.page` 高 **2628**（视口 721 → 可滚 1907 = 1907 恰为最大滚动量）；首条 `.card.item` 的 offset.top 逐段实测 = **242.5 / −237.5 / −717.5 / −1197.5 / −1664.5**（Δ 与设定 scrollTop **逐段精确相等**，滚动真实生效）→ 截图 `kit-scroll-{0,480,960,1440,1907}.png`（末段为**滚到底**：今日反白格、末条「字数统计」完整露出） |
| 横向 scroll-view（375 窄屏补充） | 分类 chips 行与「推荐」卡行均为 `scroll-view scroll-x`（设计如此）；真实拖动（touchmove）后首枚 `.chip` left 由 16 → **−73**、末枚「开发」完整露出 → `kit-chips-horizontal-scroll.png`（横向可滚动在 375 下**可用**，非截断） |
| 横溢核对 | 目录页 `.page` 宽 **375**（= 视口）、无横溢；纵向列表项 `.card.item` 宽 343（16..359）✔ |
| 零写入 | 本轮 kit 段全程**只读**：未调用任何 setStorage；开工/收尾键集均为 3 键且逐字节等于基线 ✔ |

---

## 写操作台账（提交前登记意图，返回后补真实结果）

> 授权依据：state.authorization_ref「E2ET- 合成种子、组前重置、收尾恢复基线」。本轮全部写入均为**模拟器 storage 内的合成测试数据**（不触达真实第三方、不触达生产库、不改源码/产物配置）；键集固定为 `shelf-life-manager-v1` / `shelf-life-manager-v1_prefs` / `shelf-life-manager-v1_todo`（+ 基线 `__qa_toasts__`）。**收尾恢复方式**：按 `fixtures/baseline-storage-20261115-01.json` 逐键写回 + 删除非基线键 + `simulator_refresh` 冷重启 + 逐字节 deepEqual 复核。

| # | TC/时间/环境 | 操作/数据类别/授权 | 对象ID或业务号/幂等键 | 原值/预期写入 | 提交状态/结果是否确认/pendingTask | 清理方法 | 清理状态/证据 |
|---|---|---|---|---|---|---|---|
| W1 | kit-001 / 22:24-22:26 / 模拟器 | **只读**（抽屉→百宝箱→目录页滚动 + 横向 chips 拖动）——**零写入** | — | 原值=②等效基线；预期写入=**无** | 已确认：kit 页 `items`=**29**、cats 6 项、`showRec=true`、`empty=false`、`q=""` | 无需清理 | **无写入** ✅ |
| W2 | project-024 + todo-005 / 22:27-22:29、22:33-22:34、22:35-22:36 / 模拟器 storage | **写合成种子 · 组 P24C**（E2ET- 前缀）：items 4 件（今日到期/即将到期/已过期/管理中）、weights 6 条（11-10~11-15）、ledgerEntries 3 笔、todo 4 条（今日 2 / 过期 1 / 以后 1）；授权=state.authorization_ref | `shelf-life-manager-v1`（items/weights/ledgerEntries）、`shelf-life-manager-v1_prefs`（everAdded=4）、`shelf-life-manager-v1_todo`（**按生产同构写对象** `{version:1,tasks,updatedAt}`，条目 id `t_e2et_p24_1..4`） | 原值=组 0（②等效基线）；预期写入=P24C 合成数据 | **已提交并确认**：写盘回读 = items 4 / weights 6 / ledger 3 / todo 4（标题逐条相符）；**冷重启后页面读数相符**（总览物品卡「1 件已过期 / 2 件即将到期 / 4 件管理中」、记账「今日支出 ¥32.00 / 今日 1 笔」、待办「今日到期 2 项 / 已逾期 1 项」、瘦了么「今日体重 67.5 公斤 / 较上次 +0.1 公斤」）；**本组共写盘 3 次**（首次、撤销条实验后复置、待办空态实验前复置），每次均写盘→`simulator_refresh`→冷启动态核对（**T-38**） | 组后覆盖 → 收尾基线恢复 | **已清理 ✅** |
| W3 | project-024（P5 空态）/ 22:39-22:40 / 模拟器 storage | **写合成种子 · 组 P24E**（保质期**空态**）：items=[] + everAdded=0（触发 `emptyKind="none"` → 空态文案 + 「添加物品」出口） | 同上三键（`_todo` 键删除） | 原值=组 P24C；预期写入=P24E | **已提交并确认**：回读 items=**0**、everAdded=**0**；冷重启后 expiry home 渲染 `emptyTitle="还没有物品"`、`.empty`/`.t1`/`.t2`/`.go` 均有 rect（读数见逐次事实 P5） | 组后覆盖 → 收尾基线恢复 | **已清理 ✅** |
| W4 | todo-005（B 空态）/ 22:36-22:37 / 模拟器 storage | **写合成种子 · 组 P24T**（**待办全库空**：删除 `_todo` 键 → 列表页真空态，固定「新建待办」出口仍须在，AC-17） | 同上（删除 `_todo` 键） | 原值=组 P24C；预期写入=P24T | **已提交并确认**：写盘回执 `["rm:shelf-life-manager-v1_todo","main","prefs"]`；冷重启后 `data.empty=true`、`.empty-card` 16..359、固定 `.td-add-btn` 95.5..279.5（读数见逐次事实 B） | 组后覆盖 → 收尾基线恢复 | **已清理 ✅** |
| W5 | todo-005（C 撤销条）/ 22:35-22:36 / 模拟器 storage（**产品自身写入**） | **真实 UI 勾选完成待办** → 触发 5 秒撤销条（验「撤销条不遮新建待办按钮」）；**共完成 2 条**（首条用于取证截图，第二条用于二次确认撤销条几何一致） | `t_e2et_p24_1`（E2ET-今日待办A）、`t_e2et_p24_2`（E2ET-今日待办B） | 原值=done=false；预期写入=done=true + doneAt | **已提交并确认**：两次 `undo.text` 分别为「已完成「E2ET-今日待办A」」「已完成「E2ET-今日待办B」」，today 段条数 2→1（两次）；`.undo-bar` 两次几何一致（551..607） | 收尾基线恢复（整键还原） | **已清理 ✅** |
| W6 | project-024（P7）/ 22:31 / 模拟器 storage（**产品自身写入**） | **真实 UI 保存一笔账目**（金额 12.34 + 分类 餐饮 + 日期今天）→ 验「保存按钮可见可点」的端到端可点性 | `led_1794753093319_1` | 原值=组 P24C 的 3 笔账目；预期写入=新增 1 笔 expense 1234 分 / food / 2026-11-15 | **已提交并确认**：存储回读见 4 笔，新增笔 `type=expense, amountFen=1234, categoryId=food, date=2026-11-15`；保存后按产品自身逻辑回总览 | 收尾基线恢复 | **已清理 ✅** |
| W7 | 收尾 / 22:40-22:41 / 模拟器 storage | **基线恢复**：按基线夹具写回 3 键 + 删除 `_todo` 等非基线键 + `simulator_refresh` 冷重启 + 逐字节 deepEqual | `__qa_toasts__`、`shelf-life-manager-v1`、`shelf-life-manager-v1_prefs` | 原值=批末态（P24E：items 0 / everAdded 0 / 无 `_todo`）；预期写入=②等效基线 | **已提交并确认**：写回回执 `["set:__qa_toasts__","set:shelf-life-manager-v1","set:shelf-life-manager-v1_prefs"]`；冷重启后键集 = **恰好 3 键**（`__qa_toasts__` / `shelf-life-manager-v1` / `shelf-life-manager-v1_prefs`，**无 `_todo` / `_aikey` / `_corrupted` 残留**），**逐键逐字节相等：KEYS_EQUAL=True / ALL_EQUAL=True**（`fixtures/coop/baseline-verify.json`、`coop-final-storage.json`）；当前页 `/pages/overview/index` | — | **已清理 ✅** |
| W8 | 全批 / 22:22-22:41 / **应用上下文注入** | **无**：本轮**未注册任何 IDE mock**（`automation_wx_api` 未调用 mock/restore）、**未替换任何 `wx.*` API**、**未注入 `globalData` 哨兵** | — | 原值=框架原实现；预期写入=**无** | **已确认零注入**（收尾冷重启后无任何 `__e2et_*` 残留键——本席压根未创建过此类键） | — | **无残留 ✅** |

**台账闭环确认**：W1（只读零写）+ W2~W7（7 项写操作，**全部「已提交并确认」**）→ 收尾 W7 **基线逐字节恢复 + 冷重启落证**，**pendingTask = 无**（无未消费的异步写入、无结果不明的操作）。

---

## 探索性会话与口径观察（不编号 TC，按 evidence.md 置信度纪律记录）

| 观察 | 范围/时间 | 观察 | 置信度 | 处置 |
|---|---|---|---|---|
| **OBS-1@375（复现）** | expiry home **空态首屏**（组 P24E），2026-11-15 22:39-22:40；测法 = 页面元素 rect + **像素级 fab 实测** + 滚动前后对照 | **375×812 下 fab 与空态文案相交（与 390 机型同源）**：首屏 fab=(159.13,633.71)-(217.11,691.07)（58×58）与 `.t1`「还没有物品」(36,645.49)-(339,673.99) **y 重叠 28.50px**、与 `.t2` 说明首行 (36,681.99)-(339,729.59) **y 重叠 9.08px**（x 重叠 58px）；同帧目视：fab 圆压住标题与说明首行中段。**滚动到最大（216.59px）后**：`.t1`=428.99..457.49、`.t2`=465.49..513.09、`.go`「添加物品」=533.09..589.09 → **全部位于 fab 上缘 633.71 之上（余量 44.62px）→ 文案与出口完整可见** | **确认**（几何数值 + 像素实测 + 同图目视，三证一致；fab 几何因 T-33 只能像素实测，已用「58×58 与 CSS 声明吻合 + 圆形暗色簇」双标定） | **不改判为缺陷**：①本 TC 判据原文为「fab 不遮空态文案**滚动后可见**」→ 该口径**达标**（滚动后可见）；②该现象已在 round-2 由视觉席于 390 机型判 fail（遮挡致文字不可读），主理人已定为「**②残留观察项的证据升级、非新立缺陷（空态布局无 AC 明文，不阻塞验收）**」；③本席**不自行升级/下调**该定性 → **交主理人/裁决官/视觉席按既有 OBS-1 记录续行**（本条为其 **375 视口轮的复现确认**，附 375 数值） |
| **OBS-（新增·375 专属观察）** | weight add 吸底保存区，2026-11-15 22:37 | 「取消」与「保存」两键**左右相接、间距 0px**：`.save-cancel` = (16,604)-(131,648)，`.save-btn` = (131,598)-(359,654)（取消右缘 131 = 保存左缘 131）；计算样式 `.save-cancel` 的 **margin-right 实测 = 0px**（`pages/weight/add.wxss` 声明的 `margin-right:16rpx` 被 `.btn-ghost` 的 `margin:0` 覆盖）→ 375 下两枚胶囊按钮**视觉紧贴/圆端互嵌**，但**各自完整可见、互不重叠、无横溢** | **确认**（几何 + 计算样式双证） | **仅观察，不改判**（project-024 对 weight add 的判据为「数字键盘区不横溢」，已 PASS）；该规则是 **flex 1:2 无 gap 的通用写法 → 与视口宽度无关（390 机型同样为 0 间距）→ 非 375 专属回归**；登记交主理人/①判断是否属「两键应留间距」的观感问题 |
| **OBS-（新增·375 窄屏观感）** | todo list 撤销条，2026-11-15 22:35 | 375 下撤销条文案**折成 2 行**：「已完成「E2ET-今日待办」/ A」；`.undo-t` 宽 145（left 26..171），`.undo-btn`「撤销」171..355（宽 184）→ 文案**完整未截断**（两行均在框内），但折行观感与 390 机型（单行）不同 | **确认**（几何 + 同帧目视） | **仅观察，不改判**（「撤销条不遮新建待办按钮」判据 PASS；文案完整性已核对无截断）；登记交主理人/① |
| **模拟器软键盘不可得** | todo add / weight add，2026-11-15 22:34、22:37 | 真实聚焦 `.td-input` / `.value-input` 后，**本机桌面模拟器不渲染软键盘层**（画面无键盘；`data` 无键盘相关字段） | **确认** | project-024「todo add（含键盘态**如可**）」按其自身「如可」条件**不适用**；已留「聚焦后无键盘」事实图，并用无键盘态下的固定区可见性/不遮字段/文字居中覆盖同源判据 |

---

## 环境异常（工具故障与产品缺陷，分列）

**产品缺陷：本轮 0 条新增。** 2 条执行用例（project-024 15 条断言、todo-005 4 条断言）全部 PASS，**19/19 必需断言命中**；kit-001 为补拍（主断言维持 smoke 轮 PASS，不重复计数）。发现 3 项**观察**（OBS-1@375 复现 / weight add 两键零间距 / 撤销条折行）+ 1 项**条件不适用**（模拟器软键盘），均已按证据规范登记，**本席不自行定性为缺陷**。

**工具/自动化侧异常（已定位、隔离，不计入产品缺陷）**：

| 编号 | 现象 | 定位 | 处置与证据 |
|---|---|---|---|
| **T-35**（本轮新增） | `automation_element_action --action scrollTo` 报 `x and y are required`（只传 `--value` 时） | 该 action 语义为「滚动到指定 x,y」，不是「按值滚动」 | 页面纵向滚动改用 `automation_viewport_action --action pageScrollTo --scroll-top N`；实测 scrollTop 设定值与元素 offset 位移**逐段精确相等** |
| **T-36**（本轮新增） | `--action scrollHeight` / `scrollWidth` 对 `.page` 返回 `{"result": null}` | IDE 侧该 action 对该选择器无值 | 改用 `--action size` + 逐元素 offset 差值反推（kit 目录页 5 段滚动位移实测精确） |
| **T-37**（本轮新增） | `scroll-view` 横向滚动无直接 action | —— | 用 `--action touchmove --selector ".chips" --x 200 --y 285 --touches '[{"identifier":0,"pageX":200,"pageY":285}]'` 真实拖动触发（实测 `.chip` 首枚 left 16 → −73，末枚「开发」完整露出）→ 横向 scroll-view 的 375 窄屏行为可取证 |
| **T-38**（本轮新增，**影响判定有效性**） | **seed 写进 storage 后页面仍显示旧数据**：`automation_navigate --action reLaunch` 后总览仍显示基线的「1 件 / ¥25.00 / 68 公斤」 | `utils/storage.js` 的 db 为**模块级内存缓存**，`reLaunch` 只重建页面、**不重读盘**；仅 `app.onLaunch` 读一次 | 写盘型夹具一律「写盘 → `simulator_refresh` 冷重启 → 冷启动态核对」；本轮全部 3 组 seed 均按此执行并逐组核对（若沿用 reLaunch 会得出「seed 无效」的假阴性） |
| T-33 复证 | `ov-tabbar` 组件内节点仍不可测几何（`domProperty` 返回 `[null,null,0,0,null,null]`） | 自定义组件节点隔离 + automator 未暴露组件内 DOM 属性 | fab 几何走**像素实测**（深色簇检测，full-res PNG，scale 由 608/375=1.621333 标定），尺寸 58×58 与 CSS 声明吻合 |
| T-28/T-29 复证 | console 断言走 CLI 多模式并集 | —— | 全批 `grep -n .` 仅 2 行启动 info；`-i error` / `-i warn` / `-i fail` / `-i exception` / `-i uncaught` **全部为空** → **0 error / 0 warn** |
| T-8 复证 | `simulator_refresh` 清 mock 注册表 | —— | 本轮无任何 IDE mock；收尾 refresh 仅用于冷重启落证 |
| T-2/T-4 复证 | `element.input` 不更新页面级草稿字段 | 各页实现口径 | 本轮输入仅用于 ledger 金额（读数取 `data.form.amount` 实测 "12.34"，并以**落库 amountFen=1234** 二次确认） |

**环境变更（须登记给受影响席）**：无。本轮**未改源码、未改产物配置、未 build_npm、未 quit/关窗、未改 IDE 机型设置、未改三件套**；开发者工具窗口开启方式沿用前批（`cli auto --auto-port 9420 --trust-project`），工程/AppID/运行版本均未变（SDKVersion 3.18.0 / screen 375×812 / window 375×721 / pixelRatio 3 逐次实测复核）。

---

## 收尾与清理

| 项 | 结果 |
|---|---|
| **基线恢复（deepEqual）** | 按 `fixtures/baseline-storage-20261115-01.json` 写回 3 键 + 删除非基线键 → **`simulator_refresh` 冷重启** → 回读：键集 = `['__qa_toasts__','shelf-life-manager-v1','shelf-life-manager-v1_prefs']`，**KEYS_EQUAL = True / ALL_EQUAL = True（逐键逐字节相等）**，`EXTRA=[]` `MISSING=[]`；逐键内容核对：`shelf-life-manager-v1` = schemaVersion 5 / items 1（牛奶）/ weights 3 / ledgerEntries 1 / weightSettings{unit:kg,heightCm:170} / deviceId `d-68bac02c`；`shelf-life-manager-v1_prefs` = everAdded 3；`__qa_toasts__` = `[{"title":"需密钥","icon":"none"}]` ✔（证据：`fixtures/coop/baseline-verify.json`、`coop-final-storage.json`） |
| **注入键清理清单** | 本批注入的额外键 = **无**（`_todo` 已在 P24T 组按设计删除且收尾确认不存在；`_aikey` / `_corrupted` 本批从未创建；`__e2et_*` 本批从未创建）。**最终键集恰为 3 键**，与基线一致 ✔ |
| **Mock / 注入残留** | **无**：本轮未注册 IDE mock、未替换任何 `wx.*`、未注入 `globalData`；收尾冷重启后再查亦无残留 |
| **内存态** | 随收尾 `simulator_refresh` 冷重启清空（会话草稿表 / 模块级 db 缓存 / 页面栈）：当前页 = `/pages/overview/index`（pageId 新建），栈深 1 |
| **console** | 收尾冷重启后 `grep -n .` = 仅 2 行启动 info；`-i error` / `-i warn` / `-i fail` / `-i exception` / `-i uncaught` 全部为空 → **0 error / 0 warn** ✔ |
| **遗留状态** | 模拟器数据 = ②等效基线（逐字节恢复 + 冷重启落证）；窗口开着 + 9420 LISTEN（**未 quit / 未关窗**，交还下一席）；**剪贴板**：本轮未写入剪贴板（无复制动作）→ 无残留；**原生弹窗遮罩**：本轮未使用原生 `wx.showModal`（分类层是应用内 sheet，非原生弹窗）→ 无遮罩占用 |
| **未决 / pendingTask** | **无**（无未消费写入、无结果不明操作、无用户侧待办） |

---

## 批出口对账（唯一 TC 计数，attempt 不累加）

| TC | 五态 | 断言命中 | 备注 |
|---|---|---|---|
| project-024 | PASS | P1~P15 **15/15** | 375×812 多模块几何+截图全部命中；P5 附带 OBS-1@375 首屏遮挡登记（滚动后可见口径达标）；「键盘态如可」条件不适用（模拟器无软键盘）已留事实图 |
| todo-005 | PASS | A~D **4/4** | D-207 居中：左右留白各 79.5px、margin 对称、像素墨迹中心 Δ=0.00（列表）/0.31（录入页）；列表态+空态态同口径；不遮末条/撤销条（余量 7px）；A 的 390 口径按本轮视口约束不可复现 → 如实登记（未伪造） |
| kit-001（**补拍**，不重复计数） | PASS（维持 smoke 轮判定） | 补拍 4 项 | 375×812 目录页 5 段滚动补拍（scrollTop 0/480/960/1440/1907，位移逐段精确）+ 横向 chips 拖动补拍 + 29 项目录回归确认 + 零写入确认；主断言 A~E 维持 smoke 轮 PASS |
| **合计（本批 = 2 条执行 + 1 条补拍）** | **PASS 2 / FAIL 0 / BLOCKED 0 / NOT-RUN 0 / N/A 0** | **必需断言 19 条，命中 19（19/19）** | 产品缺陷 0；观察 3 项 + 条件不适用 1 项；写操作台账 7 条写 + 1 条只读，**全部已提交并确认、全部已清理**（收尾基线逐字节恢复 + 冷重启落证）；pendingTask = 无 |

> 断言条数口径自校：project-024(P1~P15 = 15) + todo-005(A~D = 4) = **19 条必需断言**。

---

## 交主理人更新 state

- **已完成（本批）**：project-024 **PASS**（15/15）、todo-005 **PASS**（4/4）、kit-001 **375 补拍**完成（主判定维持 smoke 轮 PASS）——run=`20261115-06`，results 锚点=`docs/testing/cycles/TEST-project-20261115-01/rounds/coop/results-mini-20261115-06.md`；截图 `screenshots/coop-375/`（**31 张**：project-024 19 / todo-005 6 / kit-001 6）；读数/夹具 `fixtures/coop/`（**34 份**：31 份 `m-*.json` / `coop-*.json` / `baseline-verify.json` + 3 份 `seed-P24{C,E,T}.json`；另有 `pixel-measurements-coop-375.json` 像素测量件）。
- **周期累计（供对账）**：此前 PASS 57（含 6 采信待登记）/ FAIL 1（E2E-BUG-weight-001，open 待转②）；本批 +2 PASS → **周期累计 PASS 59 / FAIL 1 / BLOCKED 0**；kit-001 补拍**不重复计数**（分母口径请以 coverage 复核为准——**本席只报本批事实，不代改 state**）。
- **视口口径需主理人裁定**：派发卡的「windowHeight=812」判据在本环境**任何机型下均不可满足**（= 屏幕高 − 状态栏 47 − 导航栏 44）；本批实测 **screen 375×812 / window 375×721 / model iPhone 12/13 mini**，机型切换**已生效**，按 375 宽视口执行并**如实登记偏差**；若要字面口径，需改判据为「机型分辨率 375×812」或「windowWidth=375」。
- **next_action 建议**：① **视觉席**：本批 31 张按 ≤8 张/批送判（建议优先级：project-024 的 `18/19` 空态两图 → `01/04` 总览+抽屉 → `06` 7 日条 → `15` 图表 Y 轴 → `17` 设置 chips → todo-005 的 `01/03/05/06`）；② **裁决官**：OBS-1@375 首屏遮挡是否维持「②残留观察项/不阻塞」定性（滚动后可见口径已达标）；③ **主理人**：weight add「取消/保存」零间距、todo 撤销条 375 折行两项观感是否转①；④ 采信批核 / coverage v1.1 / 全 66 TC 对账（不受本批影响）；⑤ E2E-BUG-weight-001（P1）仍待用户转交②。
- **pendingTask**：**无**。
- **证据失效**：无。本批在 ②等效基线与同一产物（git HEAD e848f53 / SDKVersion 3.18.0 / screen 375×812 / window 375×721）上执行，未改源码与产物配置。
- **模拟器交接态**：窗口开着 + 9420 LISTEN；当前页 `/pages/overview/index`；数据 = **②等效基线逐字节恢复**（ALL_EQUAL=True，键集恰好 3 键）；console 仅 2 行启动 info（0 error / 0 warn）；**无 IDE mock、无应用上下文注入残留**；剪贴板本轮未写。
- **需协调/待用户侧**：① 视口判据口径（见上）；② OBS-1@375 定性；③ 两项观感观察是否转①；④ E2E-BUG-weight-001 转交②。**本批无用户侧待办项**（375 配合已由用户完成，无真机/扫码类需求）。
