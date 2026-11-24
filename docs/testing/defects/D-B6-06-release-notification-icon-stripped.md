# D-B6-06 · release 资源优化剥离通知小图标 → release 构建系统通知全链失效（P1）

- 发现：批 6 设备走查 TC-B6-103（2026-11-24 01:4x，release `1be860e1`，emulator-5554）。
- 现象：物品「测A牛奶」（还剩 3 天）前台扫描后**无系统通知**；对话流出现补报卡
  「应提醒的 1 件现在补告诉你」（catchUp 路径）；shade 无任何 CC Helper 通知；
  `dumpsys notification` 中**无 `expiry_reminder` 渠道**。
- 根因（主理人三源实证）：
  1. 本地 release APK（sha256 `1be860e1…` 与装机一致，构建于 11-24 01:23，晚于图标文件
     23:29 落盘）`aapt2 dump resources` **无 `drawable/ic_notification`**；同树 debug APK（01:19）
     **有**（资源在、合法 vector）。
  2. 唯一配置差异=release 资源优化：图标仅被 Dart 字符串 `'ic_notification'` 引用
     （`notification_service.dart` 的 `AndroidInitializationSettings`/`AndroidNotificationDetails.icon`），
     静态引用图不可见 → 被删除/改名折叠。
  3. 连锁：`initialize()` 原生侧 `isValidDrawableResource('ic_notification')` 失败 → `init()`
     整体 false（`_createChannel` 从未执行，渠道缺失佐证）；此后每次 `_plugin.show()`
     抛 INVALID_ICON → `show()` 返回 false → 编排层 catchUp 补报（诚实降级按设计工作）。
- 影响：**release 构建上当日送达/准点/落点/动作/免打扰冲刷/拒权引导的设备面全部失效**
  （PRO-AC-01/03/04/05/06/13）；逻辑层（fake 网关）与 debug 构建（不跑资源优化）均不可见——
  实现席门禁 `flutter build apk --debug` EXIT=0 与三审静态审均**不可能**抓到。
- 修复要求：`android/app/src/main/res/raw/keep.xml`（AGP 官方「运行期按名引用」keep 通道）：
  `tools:keep="@drawable/ic_notification"`（res 域资源文件，主理人裁定授权——派发 §五·5
  「res 小图标除外」同域延伸；Gradle/Manifest 仍不动）。
- 复验要求：release 重建后 `aapt2 dump resources app-release.apk | grep ic_notification` ≥1 →
  重装 → **pm clear 全新态**（旧态 alerted 位已被消费，须全新物品重验）→ TC-B6-101→103 顺序重跑。
- 已知连带：TC-B6-103 本次 FAIL；Wave 1 104~110 中依赖通知发出的用例在修复版构建上执行；
  102（同日不重播）结论保留（频控键逻辑与通知通道无关，逻辑层 M2/M9 变异红钉住）。
- 状态：已回流 client-notify-b6（与 D-B6-05 同一修复轮，fix-attempt-2）。
