# cc_helper_app —— CC Helper Android 客户端（Flutter）

> 唯一依据：`docs/android/architecture/development-plan.md`（2026-11-25-1）
> 本工程是 CC Helper 的 Android 客户端。`tool/l1_golden/source/` 仅保留历史纯逻辑 JavaScript，作为兼容性金样本生成输入，不包含小程序页面或工程配置。

## 当前状态（方向 C · 2026-12-06）

批 0~9 已交付六域本地管理（物品 / 记账 / 待办 / 体重 / 笔记 / 习惯）+ 对话 + 提醒管线 +
桌面小组件；当前界面采用方向 C“留白极简”（AD-046/047），最新检查与验证见 [本轮报告](../docs/development/reports/2026-12-06-direction-c-check.md)。历史批 10 按全项目梳理报告（72 条已核实发现）分层修复。C12-7 首次提版为 `0.2.0+9`，
**当前实际应用版本为 `0.2.0+14`**（以 [pubspec.yaml](pubspec.yaml) 为准：versionName `0.2.0`、versionCode `14`）。

| 已落定 | 内容 |
| --- | --- |
| 对话 | SSE 流式 + 语音（云端 ASR）+ 规则保底降级；笔记按需出网（AD-024） |
| 六类本地管理 | 数据中心六入口：列表 / 详情 / 表单 / 删除与状态操作；纯本地、无 key 可用 |
| 通知 | 物品到期链（免打扰 / 准点）+ 待办提醒八关发布门（分条分组 / 动作完成 / 深链） |
| 设置页 | 九分组（含桌面小组件画廊）；批 10 补「待办到期提醒」总开关与「待办默认提醒时机」（AD-030） |
| 桌面小组件 | 六域本机投影（不含密钥与笔记正文）；待办完成/习惯打卡可就地操作，支持撤销；其余四域只读深链；本机生成、不联网 |
| 存储 | 信封 JSON 模型 + 串行写队列；密钥独立文件并排除系统备份（AF-3） |
| Android 基线 | compileSdk 37 / targetSdk 36 / minSdk 26、portrait 锁定、forceDarkAllowed=false（计划 §1.2） |
| 令牌与守卫 | `lib/tokens/app_tokens.dart`（51 项 × light/dark；37 个颜色令牌 + 14 个非颜色令牌）+ 四个校验入口（见下） |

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
npm run build:android:release # flutter build apk --release（debug signing，不等于商店发布资格）
```

默认工程检查不包含 APK 构建或真实 Android GUI 验收。旧小程序 UI、微信 IDE 配置与专用测试工具已从工程中移除。

兼容性金样本由 [Node 生成器](tool/l1_golden/export_golden.mjs) 从 `tool/l1_golden/source/` 读取，Dart 测试消费 `tool/l1_golden/fixtures/`。需要重建 fixture 时，从仓库根运行：

```bash
node cc_helper_app/tool/l1_golden/export_golden.mjs --selfcheck
node cc_helper_app/tool/l1_golden/export_golden.mjs --all
```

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
