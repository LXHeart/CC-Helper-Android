# 批 0 交接记录 · Flutter 工程骨架（2026-11-22）

| 项 | 值 |
|---|---|
| 批次 | 批 0（环境预检+工程骨架+契约 stub+构建冒烟+AVD 装载冒烟） |
| 执行 | 客户端席「跑得顺」（骨架/配置/依赖/脚本/stub/构建）+ 主理人（环境预检、AVD MCP 实操） |
| 依据 | [development-plan.md](../../../android/architecture/development-plan.md) 2026-11-22-1 §1/§3/§4 批 0 行；AD-013 |

## 环境（主理人预检，2026-11-22）

- Flutter 3.50.1 stable（Homebrew cask，`/opt/homebrew/bin/flutter`）✓
- Android toolchain ✓：licenses 全收（`flutter doctor --android-licenses`）；compileSdk 37 所需 `platforms;android-37.0`+`build-tools;37.0.0`（preview 通道）已装于 `~/Library/Android/sdk`
- AVD `Fused_Android_API_36` 识别 ✓（批 0 冒烟后已关闭释放）
- 已知风险：maven.google.com 直连超时（12s 无响应）→ gradle 已配阿里云镜像前置且**实测可独立支撑构建**（init script 移除官方源+空 GRADLE_USER_HOME 重跑 BUILD SUCCESSFUL 4m9s）；pub.dev 直连可用未切镜像；adb 双份（SDK/brew cask）doctor 建议级警示，未处理留观察

## 交付物

- 工程：`cc_helper_app/`（repo 根，Android 单平台）；应用 id **`com.cchelper.app`**（计划未指定，主理人裁定采纳——用户可随时否决改名，无外部注册依赖）；versionName 0.1.0
- 依赖锁定（pubspec.lock）：flutter_riverpod 3.5.0 / dio 5.11.1 / record 7.2.0 / flutter_local_notifications 23.0.3 / workmanager 0.10.10 / path_provider 2.1.6 / share_plus 13.3.1 / shared_preferences 2.5.6 / intl 0.20.3 / flutter_lints 6.0.0；**超表新增 material_ui 1.11.1**（Flutter 3.50 将 Material 拆为独立包、`flutter/material.dart` 已标废弃且为 create 模板默认依赖——框架事实，主理人裁定采纳）
- Android 基线（APK 实测复核全 ✓）：compileSdk 37/targetSdk 36/minSdk 26 显式写死、portrait 锁定、五权限声明、备份排除密钥（backup_rules+data_extraction_rules）、forceDarkAllowed=false、通知插件三接收器
- 契约 stub C-1~C-8（签名级零实现）+ §1.1 目录树 22 目录全建
- 守卫脚本：`tool/check_tokens.dart`（71×2=142 项逐名逐值一致 ✅）+ `tool/scan_bare_colors.dart`（0 违规 ✅）；`app_tokens.dart` 完整值表已落（机械抽取自源文档，非手抄）
- `tools/node_golden/` 金样本脚本骨架（全集生成留批 2）

## 构建与测试证据

- `flutter build apk --debug` ✓：`cc_helper_app/build/app/outputs/flutter-apk/app-debug.apk`，176 MB（debug 全 ABI），sha256 `795de362711d0b9601a86ac4fe95883b41021319977a8b582e07db39f46a95a5`
- `flutter analyze` No issues / `flutter test` 4/4 ✓
- Node 权威基线：58 文件/1051 断言全绿（miniprogram 侧未改动）
- AVD MCP 实操（主理人）：install → launch → 前台确认 `CC Helper (com.cchelper.app)/MainActivity` ✓ → 截图 `avd-launch-smoke.png`（本目录）

## 遗留与移交

1. design-tokens §2.7「8 档」表头与 §4.1 十级字阶不一致——已按 §4.1 取 10 级并在 app_tokens.dart 注释登记（design-tokens 属设计席文档未改）
2. workmanager_android 仍应用 KGP 的上游警告——批 6 接线通知时复查版本
3. 性能首证、CHAT-AC-21（edge-to-edge/IME inset）AVD 实测 → 批 1 主理人 MCP 会话执行
4. 真实 key 的 MiniMax SSE 联调（AF-2 子项）待用户提供测试 key 或授权方式——批 1 以 mock 联调推进
5. Gradle/Kotlin daemon 构建窗口内已停；AVD 已关；无遗留常驻进程
