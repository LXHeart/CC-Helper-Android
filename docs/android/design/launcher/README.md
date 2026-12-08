# Android 桌面启动图标

## 2026-12-07 品牌改版（AD-049）——**现行图标**

- **图形**：**整卡圆角方**品牌图（用户提供的图 2 去掉白底后的 1254×1254 源，去白边 + 圆角裁切），不再是方向 B 的「满画幅钴蓝底 + 同心双 C」。
- **落点**：`mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png` 五档全部替换为整卡圆角方，尺寸 **48 / 72 / 96 / 144 / 192**；素材源在 `docs/design/brand-2026-12-07/assets/launcher-card-{48,72,96,144,192,512}.png`，裁切脚本 `docs/design/brand-2026-12-07/prepare_assets.py`（纯标准库，可复现）。
- **自适应图标**：`res/` 下**没有** `mipmap-anydpi-v26` → 换 5 档 PNG 即直接生效，不存在自适应图标覆盖旧图的风险。
- **启动页**：新增 `res/drawable-nodpi/launch_brand.png`（512）；`res/drawable/launch_logo.xml` 改为「居中 96dp 引用 @drawable/launch_brand」的 layer-list。
- **授权边界**：AD-049 覆盖 AD-042 「仅替换五档 PNG」的范围（本次额外新增 drawable 资源与 `pubspec.yaml` 的 `assets:` 段）；`AndroidManifest.xml` 只改 `android:label` 文案，**包名 `com.cchelper.app` 不动**（改包名等于换新应用，用户数据迁移不过去）。
- **验证边界**：**真机桌面观感未验**（48px 下细节是否粘连待真机目视）。

## 方向 B「清透钴蓝」（2026-12-03 历史版本，已被上条替换）

- **授权依据**：`docs/android/history/decisions.md` AD-042（仅替换五个 `mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png`，不改 XML / Manifest / Kotlin / 启动页 / 构建文件）。
- **图形说明**：满画幅清透钴蓝底面 + 同心双 C 几何徽章（纯白外 C、冰蓝内 C、右侧纯白圆点），核心前景收在中心约 `61.9%` 安全圆内（低于 66% 自适应裁切安全区），适配 MIUI/HyperOS 圆角方形、Pixel 圆形与 OEM 超椭圆启动器裁切，且在 48×48（mdpi）下保持结构清晰不粘连。

## 使用的唯一真源令牌

全部色值取自 `docs/android/design/android-design-tokens.md`（版本 `2026-12-02-b-2`）：

| 令牌 | 主题槽位 | 色值 | 用途 |
| --- | --- | --- | --- |
| `primary` | 浅色 | `#2563EB` | 满画幅钴蓝底面核心中段 |
| `primary` | 深色 | `#3D6DED` | 满画幅底面左上提亮端 |
| `primary-deep` | 浅色 | `#1E40AF` | 满画幅底面右下沉稳端 |
| `primary-deep` | 深色 | `#9FBCFF` | 左上角克制径向微光（opacity 0.16→0） |
| `chart-text` | 浅 / 深恒白 | `#FFFFFF` | 外层 C 主形与右侧锚点圆 |
| `tag-bg` | 浅色 | `#DCE6FB` | 内层同心 C |

## 源文件与复现方式

- 矢量源文件：`docs/android/design/launcher/ic_launcher.svg`（192×192）
- 生成脚本：`docs/android/design/launcher/generate.sh`（使用 macOS `Swift + WKWebView HTML5 Canvas (srgb)` 从同一矢量源输出 5 档 PNG 并自检像素尺寸与四角不透明）
- 评审对比图：`docs/android/design/launcher/preview-grid.png`
- 工程落点：
  - `cc_helper_app/android/app/src/main/res/mipmap-mdpi/ic_launcher.png`（48×48，8-bit RGBA）
  - `cc_helper_app/android/app/src/main/res/mipmap-hdpi/ic_launcher.png`（72×72，8-bit RGBA）
  - `cc_helper_app/android/app/src/main/res/mipmap-xhdpi/ic_launcher.png`（96×96，8-bit RGBA）
  - `cc_helper_app/android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png`（144×144，8-bit RGBA）
  - `cc_helper_app/android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png`（192×192，8-bit RGBA）

## 非作者独立目视评审记录（2026-12-03）

- **评审方式**：由未参与图标制作的独立主会话（具备原生图像输入，读图冒烟图片 `/tmp/cc-helper-vision-smoke.png` 正确读出 `4826`）逐张打开审阅 `preview-grid.png` 及全部 5 档单图（48/72/96/144/192 px）。
- **结论：通过**。确认清透钴蓝配色与真源一致，前景收在安全圆内、圆形/圆角方形/超椭圆裁切无贴边白边或锯齿，48×48 下双 C 与圆点清晰不糊，明显区别于 Flutter 默认图标；五档 PNG 经 `file` 与 `sips` 校验尺寸和 8-bit RGBA 均正确。
- **尚未验证边界**：真实 Android 桌面启动器渲染效果留待真机测试验收。
