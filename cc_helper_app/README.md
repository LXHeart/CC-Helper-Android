# cc_helper_app —— CC Android 客户端（Flutter）

> 唯一依据：`docs/android/architecture/development-plan.md`（2026-11-25-1）
> 本工程是 CC 的 Android 客户端。`tool/l1_golden/source/` 仅保留历史纯逻辑 JavaScript，作为兼容性金样本生成输入，不包含小程序页面或工程配置。

## 当前状态（曜石灵岛聊天主屏 · 2026-12-17）

批 0~9 已交付六域本地管理（物品 / 记账 / 待办 / 体重 / 笔记 / 习惯）+ 对话 + 提醒管线 +
桌面小组件；当前界面采用方向 C“留白极简”（AD-046/047），最新检查与验证见 [本轮报告](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/reports/2026-12-06-direction-c-check.md)。历史批 10 按全项目梳理报告（72 条已核实发现）分层修复。C12-7 首次提版为 `0.2.0+9`，
**当前应用版本为 `V0.0.0016-alpha`**。

| 已落定 | 内容 |
| --- | --- |
| 对话 | 本机与云端对话、语音识别、快捷指令；笔记按需出网（AD-024） |
| 六类本地管理 | 数据中心六入口：列表 / 详情 / 表单 / 删除与状态操作；纯本地、无 key 可用 |
| 通知 | 物品到期链（免打扰 / 准点）+ 待办提醒八关发布门（分条分组 / 动作完成 / 深链） |
| 设置页 | 九分组（含桌面小组件画廊）；批 10 补「待办到期提醒」总开关与「待办默认提醒时机」（AD-030） |
| 桌面小组件 | 六域本机投影（不含密钥与笔记正文）；待办完成/习惯打卡可就地操作，支持撤销；其余四域只读深链；本机生成、不联网 |
| 存储 | 信封 JSON 模型 + 串行写队列；密钥独立文件并排除系统备份（AF-3） |
| Android 基线 | compileSdk 37 / targetSdk 36 / minSdk 26、portrait 锁定、forceDarkAllowed=false（计划 §1.2） |
| 令牌与守卫 | `lib/tokens/app_tokens.dart`（51 项 × light/dark；37 个颜色令牌 + 14 个非颜色令牌）+ 四个校验入口（见下） |

## AI 服务与本地模型

在 **设置 → 智能助手 → AI 服务 → 功能分配** 中，分别为文字对话、图片理解、语音识别和语音润色设置处理方式。每项可选自动选择、仅本机或指定云端。文字对话设为仅本机时，后台思考暂停。原先使用纯本地的用户升级后，四项功能均设为仅本机，并保留原有供应商和模型分配。

说「你提醒我早上十点半吃饭」时，系统会先显示待确认卡。没有指定日期且今天的时间已过，会建议明天。确认前不会保存待办。

在 **设置 → 智能助手 → 本地模型** 管理下载和启用状态。ARM64 安卓设备可以通过 Wi-Fi 按需安装对话和看图（Qwen3-VL-2B，约 1.55 GB）、语音转文字（Qwen3-ASR-0.6B，约 987 MB）和记忆查找（BGE Small，约 95 MB）。安装后可直接在首页使用相应的离线能力，无需云端密钥。

旧版 Qwen3-0.6B 文字模型不再使用，可在本地模型页清理。兼容的 BGE 文件继续复用。模型文件合计约 2.63 GB，需单独下载。详见[首页本地 AI 说明与验证范围](../docs/development/local-ai-delivery.md)。

## 常用命令

以下命令在本 Flutter 工程目录执行（从仓库根目录先 `cd cc_helper_app`）：

```bash
flutter analyze --no-pub                # 静态检查（交付门基线：0 error / 0 warning / 0 info）
flutter test --concurrency=1             # 单元与组件测试（串行）
flutter build apk --debug                # 构建冒烟（重型；按 AGENTS.md 串行）

# 守卫脚本（development-plan §1.4；每片检查点与交付门都要重跑）
dart run tool/check_tokens.dart          # 51 项逐名逐值核对 docs/android/design/android-design-tokens.md
dart run tool/check_contrast.dart        # 只读唯一真源；对比度 / 色差判定，用户裁决后的候选需重跑确认
dart run tool/scan_bare_colors.dart      # lib/ 裸色扫描（# / Color(0x…) 形态；纯白豁免）
node tool/check_android_design_spec.mjs  # design-spec.md 正文只引用真源、不重复规范性色值
```

> 两个守卫退出码一致：`0 = 绿` / `1 = 有违规` / `2 = 执行错误`。
> 裸色扫描的 3 位 / 4 位简写**必须含 a–f 字母**才算色值（`#738` 这类 issue 号不再误报）。

仓库根 [package.json](../package.json) 提供默认 Android 入口（先在本工程执行 `flutter pub get`，
并确保 Flutter / Dart 在 PATH 中，再回仓库根目录运行）：

```bash
npm test                 # test:android → flutter test --concurrency=1
npm run check            # check:android → flutter analyze --no-pub + flutter test --concurrency=1 + 令牌/对比度/裸色守卫
npm run analyze:android  # flutter analyze --no-pub
npm run build:android:release # 只生成通用 APK，签名配置见下文
```

默认工程检查不包含 APK 构建或真实 Android GUI 验收。旧小程序 UI、微信 IDE 配置与专用测试工具已从工程中移除。

兼容性金样本由 [Node 生成器](tool/l1_golden/export_golden.mjs) 从 `tool/l1_golden/source/` 读取，Dart 测试消费 `tool/l1_golden/fixtures/`。需要重建 fixture 时，从仓库根运行：

```bash
node cc_helper_app/tool/l1_golden/export_golden.mjs --selfcheck
node cc_helper_app/tool/l1_golden/export_golden.mjs --all
```

## 原生依赖与离线构建

调试构建和单元测试不需要正式签名。发布 APK 和 AAB 仍需完整的 `android/key.properties`，不会回退到调试签名。

在 `cc_helper_app` 下使用 Android SDK 自带的 CMake 3.22.1。构建默认在 `~/.cache/cc-helper/native` 缓存 llama.cpp b7870 源码和 ONNX Runtime 1.20.1 头文件。也可将 `CC_SOURCE_CACHE` 设为已有缓存的绝对路径。联网时可提前下载这两个文件，后续每次配置都会校验 SHA-256。

```bash
export PATH="$ANDROID_HOME/cmake/3.22.1/bin:$PATH"
cmake -P android/app/src/main/cpp/prepare_sources.cmake
cmake -DCC_NATIVE_OFFLINE=ON -P android/app/src/main/cpp/prepare_sources.cmake
python3 tool/local_agent/native_cache_test.py
bash tool/check_android_delivery.sh
```

最后一条命令在临时目录运行原生单元测试、构建 ARM64 调试包并确认无正式签名时无法生成发布包。离线构建需提前准备 Flutter、Gradle 及其依赖，并已执行过 `flutter pub get` 和 Android 工程初始化。看到 `Native cache missing` 时请核对路径或联网执行第一条 CMake 命令。遇到 `Native download failed` 时请检查网络并重试。遇到 `checksum mismatch` 时请核对文件来源，移走报错的损坏文件后重新准备。下载中断或校验失败的文件不会进入缓存。

## 发布到 GitHub Releases

Android 覆盖升级要求包名和签名一致。正式版签名证书的 SHA-256 指纹为 `EA:25:82:DD:E8:53:15:0A:0D:FF:BB:3A:DE:76:9D:3A:FB:DF:7E:E3:19:22:44:CB:5F:19:D0:13:FF:BC:06:22`。后续发布请沿用同一密钥。首次安装步骤见[下载安装和更新](../README.md#下载安装和更新)。

在本机 `cc_helper_app/android/key.properties` 填写 `storeFile`（密钥库绝对路径）、`storePassword`、`keyAlias`、`keyPassword`，每行一项，格式为 `名称=值`。Git 已忽略此文件。缺少此文件时 release 构建直接失败，不会回退调试签名。

1. 将 [pubspec.yaml](pubspec.yaml)、[kAppVersion](lib/settings/settings_models.dart) 中的版本号同步递增，例如 `0.0.0016-alpha`。本文和发布标题中的版本号加大写 `V` 前缀，提交并推送对应源代码。
2. 在仓库根目录执行 `npm run build:android:release`，产物在 `cc_helper_app/build/app/outputs/flutter-apk/app-release.apk`。用 `apksigner verify --print-certs` 核对签名，用 `aapt dump badging` 确认版本名与发布标签一致。
3. 将通用包 `app-release.apk` 复制为 `CC-Android.apk`，供新版应用内更新和[固定下载链接](https://github.com/LXHeart/CC-Helper-Android/releases/latest/download/CC-Android.apk)使用。
4. 打开 [新建 Release](https://github.com/LXHeart/CC-Helper-Android/releases/new)，选中对应提交，为兼容 0007 及更早的 alpha 版本，标签仍填小写 `v` 加完整版本，例如 `v0.0.0001-alpha`。填写更新说明，上传通用包并发布为最新版本。
5. 在 **设置 → 隐私与关于 → 检查更新** 验证更新。`0.0.0001-alpha` 的入口是 **设置 → 关于与数据说明 → 检查更新**。下载后核对 GitHub 提供的 SHA-256 摘要、包名、签名与版本，再交给 Android 安装。

仅识别 `v0.2.x+构建号` 标签的旧版更新器无法识别 `v0.0.0001-alpha`。本项目不再发布桥接版本：旧版用户手动安装一次 APK 即可，之后只发布 alpha 标签。直接安装 APK 不受更新器标签兼容性影响。

## 分层纪律（计划 §1.1 末段）

- `core_logic/`：**纯 Dart、零 Flutter 依赖** → 可被 `flutter test` 与纯 Dart test 双跑；
- `storage/`：只经 `RawStore` 抽象碰文件 IO；
- `ai/`、`agent/`：依赖注入（接口在前，实现在后）；
- UI 三包（`chat/` `settings/` `data_center/`）：只消费 `agent/cards.dart` 与 `tokens/`，
  **不直接碰存储与网络**（写操作一律走既有命令层 / 写队列）。

## 网络约束（本机实测，2026-11-22）

- `maven.google.com` 直连**超时** → gradle 仓库**必须**走阿里云镜像前置
  （`android/settings.gradle.kts` / `android/build.gradle.kts`）；
- 实测：**移除全部官方源、仅留阿里云镜像**，清空 gradle 缓存后 `assembleDebug` 仍 BUILD SUCCESSFUL
  → 镜像可独立支撑整条构建链；
- pub 侧：`pub.dev` 直连可用（200），`pub.flutter-io.cn` **不可达** → 未切镜像；
- Flutter 引擎产物仓库（`download.flutter.io`）由 Flutter Gradle 插件自动注入，未改。

## 相关文档

- 架构与批次计划：`docs/android/architecture/development-plan.md`
- 需求：`docs/android/requirements/overview.md`
- Android 令牌唯一真源：[`docs/android/design/android-design-tokens.md`](../docs/android/design/android-design-tokens.md)（37 个颜色令牌 + 14 个非颜色令牌 = 51 项；基础表 39 + 身份色表 12）；原型侧暖纸令牌文档仅是历史 / 通用来源，不再作为 Android 取值依据。

方向 C 收口还需显式执行 `npm run build:android:release`（仓库根目录）及设计规范守卫；`npm run check:android` 本身不包含 release 构建和 Node 设计规范守卫。根目录的 `check:tokens`、`check:contrast`、`check:bare-colors` 是上述 Dart 守卫的便捷入口。
