# cc_helper_app —— CC Helper Android 客户端（Flutter）

> 唯一依据：`docs/android/architecture/development-plan.md`（2026-11-25-1）
> 本仓 `miniprogram/` 是业务规则权威与金样本源，**不改动**；本工程是 Android 客户端（**当前主线**）。

## 现状（批 10 · 全项目梳理修复轮）

批 0~9 已交付六域本地管理（物品 / 记账 / 待办 / 体重 / 笔记 / 习惯）+ 对话 + 提醒管线 +
桌面小组件；批 10 按全项目梳理报告（72 条已核实发现）分层修复，**版本号提到 `0.2.0+9`**（C12-7）。

| 已落定 | 内容 |
| --- | --- |
| 对话 | SSE 流式 + 语音（云端 ASR）+ 规则保底降级；笔记按需出网（AD-024） |
| 六类本地管理 | 数据中心六入口：列表 / 详情 / 表单 / 删除与状态操作；纯本地、无 key 可用 |
| 通知 | 物品到期链（免打扰 / 准点）+ 待办提醒八关发布门（分条分组 / 动作完成 / 深链） |
| 设置页 | 八分组；批 10 补「待办到期提醒」总开关与「待办默认提醒时机」（AD-030） |
| 桌面小组件 | 六域本机投影（不含密钥与笔记正文）；本机生成、不联网 |
| 存储 | 信封 JSON 模型 + 串行写队列；密钥独立文件并排除系统备份（AF-3） |
| Android 基线 | compileSdk 37 / targetSdk 36 / minSdk 26、portrait 锁定、forceDarkAllowed=false（计划 §1.2） |
| 令牌与守卫 | `lib/tokens/app_tokens.dart`（71 令牌 × light/dark）+ 两个校验脚本（见下） |

## 常用命令

```bash
flutter pub get                # 依赖解析
flutter analyze                # 静态检查（交付门基线：0 error / 0 warning / 0 info）
flutter test                   # 单元与组件测试
flutter build apk --debug      # 构建冒烟（重型；按 AGENTS.md 串行）

# 守卫脚本（development-plan §1.4「关键守卫」；每片检查点与交付门都要重跑）
dart run tool/check_tokens.dart        # 令牌逐名逐值对源文档核对（71×2，一致才绿）
dart run tool/scan_bare_colors.dart    # 裸色值扫描（白名单仅 tokens/app_tokens.dart；#FFFFFF 豁免）
```

> 两个守卫退出码一致：`0 = 绿` / `1 = 有违规` / `2 = 执行错误`。
> 裸色扫描的 3 位 / 4 位简写**必须含 a–f 字母**才算色值（`#738` 这类 issue 号不再误报）。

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
- 设计令牌源（**唯一权威**）：`docs/requirements/project/prototypes/design-tokens.md`
