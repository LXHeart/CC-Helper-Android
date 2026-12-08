# CC 品牌改版提案（图标 / 吉祥物 / 更名）

- **状态**：原型已定稿（用户 2026-12-07 选**排法 A**）→ **本轮已落地实现**（Dart / Manifest / mipmap / assets 均已改，自动化门禁全绿；**真机画面未验证**）
- **裁决累积**（用户 2026-12-07 逐轮追加）：① 整卡圆角方 → ② 图标下文字全去 → ③ 以图标为原点展开入口页 → ④ 设置/数据中心进入口页、扩展统一走该图标 → ⑤ 入口页只放设置与数据中心 → ⑥ 排法选 **A**（两格 tab 切换）
- **原型**：`docs/design/brand-2026-12-07/preview/index.html`（真机渲染，截图在 `shots/`）
- **视觉基线**：沿用已裁决的**方向 C「留白极简」**令牌（`docs/android/design/android-design-tokens.md`），本轮不改任何令牌值
- **参照**：图 1 = Muse 聊天截图（头像浮在对话区上方、名牌挂在头像下方）；图 2 = 用户提供的品牌形象（已去白底、1254×1254 RGBA）

## 一、三件事拆解

| # | 需求 | 原型落点 |
| --- | --- | --- |
| 1 | 图 1 的头像浮层 | `mascot-float`（唯一一档，已按裁决固定） |
| 2 | 程序名改 CC | 全应用文案 + 桌面名称 + 启动页（原型内旧名已全部清掉） |
| 3 | 应用图标改图 2 | `brand-launcher` / `brand-splash` / `brand-icon-compare` |
| 4 | 点击图标进入口页 | `hub-a-*` / `hub-b-stacked` / `hub-c-cards` 三种排法 + `hub-expand` 过渡帧 |

## 二、吉祥物浮层（用户 2026-12-07 已裁决）

**裁决**：① 不考虑遮挡文字，浮层**一直挂在顶部正中**；② 图标用**整卡**、**圆角方**；③ **图标下面的「CC」文字全部去掉**；④ 点击图标后**以图标为原点**展开一个「类似图 2」的入口页，设置与数据中心都放进这个页面；⑤ **后续扩展功能统一从这个图标进**。

据此实现（`mascot-float`）：84px 整卡圆角方浮在对话区顶部正中，**不带任何文字标签**；首条消息不避让，直接压在消息上。语音浮层顶部的品牌头像同样换成整卡圆角方，胶囊里只留「聆听中」，不再出现 CC 字样。

## 三、入口页（照图 2 的角色主页骨架）

**图 2 的骨架**：顶栏（左上关闭圆钮 · 中间大头像带铅笔角标 · 右上分享圆角方）→ 名字 + 「在线」→ 一条白色圆角容器里的图标 tab 栏（选中项带浅灰底）→ 分组标题 + 记录列表（圆形图标 + 主标题 + 副标题 + 右侧时间）。

**用户 2026-12-07 补充裁决**：入口页**不要「对话」和「更多」两格，只把设置与数据中心放上去**。原来的「最近对话」列表与「更多」预留格一并去掉。

据此出**三种排法供选**：

| 排法 | 镜头 id | 形态 | 取舍 |
| --- | --- | --- | --- |
| **A** | `hub-a-settings` / `hub-a-datacenter` | 图标栏只剩两格（设置 · 数据中心），点谁切换谁的内容 | **最贴图 2 原骨架**，改动最小；但每次只能看一个模块 |
| **B** | `hub-b-stacked` | 图标栏两格保留作锚点，内容区往下滚依次是「设置 / 数据」「数据中心」两组 | 两个模块都在同一屏可读、一次到位；但设置组占满首屏，数据中心要往下滚 |
| **C** | `hub-c-cards` | 顶部两张入口大卡（设置 / 数据中心），点开进各自页 | 结构最像「应用抽屉」，**后续扩展 = 再加一张卡**，入口唯一；但多一次点击 |

**共同点**：顶栏与头像骨架照图 2；图标一律整卡圆角方；入口页只有设置与数据中心两个模块。

**「以图标为原点」的实现方式**：真实实现走共享元素（Hero），浮层图标在原位放大为入口页顶部头像，位置不变 → 视觉上就是从图标展开。原型 `hub-expand` 是这个过渡的中间帧示意。

## 四、桌面图标：两种裁法

用户 2026-12-07 裁决：**桌面图标用整卡、圆角方**。头部特写裁法仅在原型里保留作小尺寸备选参考，不再作为主推。

| 裁法 | 保留元素 | 48px 下表现 | 状态 |
| --- | --- | --- | --- |
| 整卡 · 圆角方 | 皇冠 / 爱心 / 小熊 | 脸偏小、发糊 | **已定** |
| 整卡 · 圆形 | 同上 | Pixel 圆形遮罩备用 | 备选 |
| 头部特写 | 只留脸 | 脸清楚 | 仅参考 |

**已实测的坑**：整卡在 48px（mdpi）下细节粘连明显。落地时若真机观感不佳，需把主体放大进安全圆内 —— 但那属于「整卡圆角方」构图内的调整，不改裁决。落地前仍需真机过一遍 MIUI/HyperOS 裁切。

## 五、更名影响面（已 grep 全量核对）

「CC Helper」→「CC」共 **16 处用户可见字符串**：

| 位置 | 内容 |
| --- | --- |
| `android/app/src/main/AndroidManifest.xml:46` | `android:label`（桌面名称） |
| `AndroidManifest.xml:173/185/197/209/221/233` | 六个桌面小组件的 label（待办/物品/笔记/习惯/本月支出/体重） |
| `lib/app.dart:66` | `MaterialApp.title` |
| `lib/chat/chat_page.dart:975` | 空态 hero「我是 CC Helper」 |
| `lib/chat/widgets/voice_recording_overlay.dart:129` | 语音浮层顶部品牌名 |
| `lib/ai/prompts.dart:28` | 系统提示词里的角色自称（**这处要同步改，否则模型仍自称 CC Helper**） |
| `lib/chat/prompts.dart:70` | 提示手动去「设置 → 应用 → CC Helper → 权限」 |
| `lib/settings/settings_page.dart:534` | 同上（通知设置路径） |
| `lib/storage/backup.dart:234` | 备份分享标题「CC Helper 备份」 |
| `lib/settings/widget_gallery_page.dart:327` | 小组件添加引导「找到 CC Helper」 |

文档与工程描述同步：`package.json`、`pubspec.yaml`、两级 `README.md`。

**不改的**：包名 `com.cchelper.app`（改包名等于换一个新应用，用户数据全部迁移不过去）。这属于**默认不动**，若用户要求改需单独确认。

## 六、落地时的资产落点

- 素材源：`docs/design/brand-2026-12-07/assets/`（`prepare_assets.py` 可复现裁切与缩放，纯标准库）
- 桌面图标：`mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png` 五档，尺寸 48/72/96/144/192
- 启动页：现 `launch_logo.xml` 是蓝色圆角方标 + spark → 换成图片底标（需改成 bitmap layer-list 或改用 Flutter 侧 splash）
- 应用内头像：需新增 Flutter assets 目录（当前 `pubspec.yaml` 无 `assets:` 段）

## 七、拍摄链路（本机沙箱限制下的可用方案）

本机 Chrome 无头模式在沙箱内起不来（crashpad / `mac_util.mm` 权限拒绝），内置浏览器扩展未连接。改走：**本机 `python3 -m http.server` + `adb reverse tcp:8781` → 真机 Chrome 渲染 → 按洋红标记带自动裁切**。脚本 `capture.py`，页面加 `?fit=1` 拍摄模式。

**验证边界**：原型为**真机浏览器渲染**（Chromium 129 系内核，1080×2340），非 Flutter 引擎渲染；最终 Flutter 实现的像素级还原度未验证。

## 八、落地实现结果（2026-12-07）

| 事项 | 落点 | 状态 |
| --- | --- | --- |
| 应用内品牌图 | `cc_helper_app/assets/brand/cc_card.png`（288×288 RGBA，`pubspec.yaml` 新增 `assets:` 段登记） | 已落地 |
| 唯一图源 | `lib/brand/brand_card.dart`（`BrandCard` / `kBrandCardAsset` / `kCcBrandHeroTag`）；圆角方档**不叠二次裁剪**（圆角已烘焙在位图里），`circle:true` 档仅语音浮层用 | 已落地 |
| 桌面图标 | 5 档 mipmap 全部换成整卡圆角方（mdpi←48、hdpi←72、xhdpi←96、xxhdpi←144、xxxhdpi←192）；`res/` 下**无** `mipmap-anydpi-v26` → 直接换 PNG 即生效 | 已落地 |
| 启动页 | 新增 `res/drawable-nodpi/launch_brand.png`（512）；`res/drawable/launch_logo.xml` 改为「居中 96dp 引用 @drawable/launch_brand」的 layer-list | 已落地 |
| 更名 | 桌面 label / `MaterialApp.title` / 6 个小组件 label / 空态 hero「我是 CC」/ 系统提示词角色自称 / 备份标题 / 设置路径文案 / 小组件引导 / 两级 README 与 `package.json`、`pubspec.yaml` 描述，共 25 处定点改 | 已落地 |
| 对话页浮层 | `lib/chat/widgets/brand_mascot_overlay.dart`：84px 整卡圆角方、**无文字**、`HitTestBehavior.opaque`、语义「CC · 打开入口页」；挂在 Scaffold body 的 Stack（覆盖层，不占布局） | 已落地 |
| 空态 hero | 空态 hero 由 76dp 蓝色 spark 方块换成 **88px 品牌整卡**（可点 + Hero）；**空态与浮层互斥**，同屏只出现一个品牌图标 | 已落地 |
| 入口页 | `lib/hub/hub_page.dart` + 路由 `/hub`；排法 A 两格 tab（设置 / 数据中心）、Hero 共享元素展开、X 关闭 / 铅笔角标（装饰）/ 分享钮（share_plus，失败静默） | 已落地 |
| 语音浮层 | 头像换品牌整卡（**圆形**裁剪，原型 `.vava-img` 是 border-radius 50%）；胶囊**删掉「CC Helper」一行**，只留 mic +「聆听中」 | 已落地 |
| 图标表 | `gear` 补进 `lib/widgets/line_icons.dart`，key 数 **53 → 54**（真源 §9.3 登记、测试断言同步） | 已落地 |

**本轮实测后新增的一处裁决（与原型不同）**：降级横幅在场时，品牌浮层**下移 72px 落到横幅之下**——横幅会盖住图标、并吃掉图标点击（图标会变成点不动的死控件）。用户「浮层不避让遮挡」裁的是**消息文字**，正常态仍压首条消息不变。

**门禁**：`dart analyze lib/ test/` 无问题；`flutter test` 全量 **2212** 条全过；`check_tokens` 51×2 逐名逐值一致；`check_contrast` 全达标；`scan_bare_colors` 0 违规；设计规范守卫 PASS。

**真机（小米 Mi 10 Ultra / Android 15）已验**：覆盖安装后目视确认——对话页浮层图标（整卡圆角方、顶部正中、无文字、压首条消息）、点图标进入口页（两格 tab：设置 / 数据中心，行值为真实计数）、桌面图标（整卡圆角方）与桌面名称「CC」。**未验**：空态 hero（清空对话历史会删用户数据，不做）、深色主题、语音浮层。
