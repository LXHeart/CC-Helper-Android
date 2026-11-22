# cc_helper_app —— CC Helper Android 客户端（Flutter）

> 唯一依据：`docs/android/architecture/development-plan.md`（2026-11-22-1）
> 本仓 `miniprogram/` 是业务规则权威与金样本源，**不改动**；本工程是 Android 客户端。

## 现状（批 0 · 环境预检与工程骨架）

批 0 只落**骨架与契约**，不含业务实现（业务按批 1~8 推进）。

| 已落定 | 内容 |
| --- | --- |
| Android 配置基线 | compileSdk 37 / targetSdk 36 / minSdk 26、portrait 锁定、权限声明、备份排除密钥、forceDarkAllowed=false（计划 §1.2） |
| 依赖锁定 | `pubspec.yaml` / `pubspec.lock`（计划 §1.3 全表，✎批0 锁项已定版） |
| 目录骨架 | 计划 §1.1 目录树逐层照建 |
| 契约 stub | C-1~C-8 签名级（`lib/storage/` `lib/ai/` `lib/agent/` `lib/core_logic/rule/` `lib/notify/`） |
| 令牌 | `lib/tokens/app_tokens.dart`（71 令牌 × light/dark 两套）+ 校验脚本 |
| 守卫脚本 | `tool/scan_bare_colors.dart`（裸色扫描）、`tool/check_tokens.dart`（令牌核对） |

## 常用命令

```bash
flutter pub get                # 依赖解析
flutter analyze                # 静态检查（批 0 基线：0 error / 0 warning / 0 info）
flutter test                   # 单元测试
flutter build apk --debug      # 构建冒烟

# 守卫脚本（§1.4）
dart run tool/check_tokens.dart        # 令牌逐名逐值对源文档核对（71×2）
dart run tool/scan_bare_colors.dart    # 裸色值扫描（白名单仅 tokens/app_tokens.dart）
```

## 分层纪律（计划 §1.1 末段）

- `core_logic/`：**纯 Dart、零 Flutter 依赖** → 可被 `flutter test` 与纯 Dart test 双跑；
- `storage/`：只经 `RawStore` 抽象碰文件 IO；
- `ai/`、`agent/`：依赖注入（接口在前，实现在后）；
- UI 三包（`chat/` `settings/` `data_center/`）：只消费 `agent/cards.dart` 与 `tokens/`，
  **不直接碰存储与网络**。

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
- 设计令牌源（**唯一权威**）：`docs/requirements/project/prototypes/design-tokens.md`
