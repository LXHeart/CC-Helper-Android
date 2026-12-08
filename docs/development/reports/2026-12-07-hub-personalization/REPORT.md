# 入口导航与个性化交付 — 2026-12-07

> 后续修订（AD-055）：模块管理入口已改为设置 →「我的 CC」→「模块管理」子页（勾选 + 拖动排序），入口页不再提供「管理模块」快捷入口；详见 [六项交互收口报告](../2026-12-07-six-item-ux/REPORT.md)。正文保持不变。

用户已选择 A 横向导航，并追加“设置不用固定最右，前后顺序可以长按调整”“不需要的模块可以在设置中勾选去掉”。本轮实现和限定范围真机验证已完成，手机已保数据覆盖安装 **0.2.0+16 debug**。本次续跑接上原聊天中断处，完成默认导航恢复、重启核对和证据归档；没有重新执行已完成的安装或业务写动作。未提交、未推送。

需求约定见 [design.md](../../../design/hub-personalization-2026-12-07/design.md)，决定记录为 AD-054。原聊天为 `01a24ff1-94e4-7131-9841-fe7990958554`。

## 已交付

- 对话顶部图标打开个人入口；九个 Tab 直接显示日程、工具、物品、记账、待办、体重、笔记、习惯和设置。设置默认末位，与全部 Tab 同栏滚动并可长按拖动排序。
- 设置 → 显示的模块：取消勾选仅隐藏入口，保留业务数据和排序位置；设置始终可达。顺序、隐藏状态及选中项持久化，支持恢复默认。已访问模块在排序、隐藏和切换时保留页面状态。
- 设置 → 头像与图标：两处图片可分别选择默认图、CC 字标、星形或本地照片；提供预览、取消、与头像一致和恢复默认。照片由系统选择器导入，规范化后保存在应用私有目录；取消或恢复后清理不再引用的候选图片。
- 分享正文精确为 `CC--personal agent`，通过 Android 系统分享面板显示。
- 设置 → 语音震动：关闭、轻、中、强四档，默认中档，可试用。实际录音启动且手指仍按住时触发一次；短按、拒绝权限、启动失败和关闭档不发送该震动请求。

主要实现：`lib/hub/`、`lib/brand/`、`lib/settings/voice_haptics*.dart`、`strict_ui_preferences.dart`、聊天录音监听和 Android `BrandImageNative.kt` / `VoiceHapticsNative.kt`。业务模块沿用原页面与存储通道。

## 工程证据

| 项目 | 结果与证据 |
| --- | --- |
| 全量 Flutter 测试 | **2,312 通过**，[flutter-test.log](checks/flutter-test.log)；本次核对代码文件均未晚于已完成的测试日志，不重复跑全量 |
| 交互回归 | 20 通过，[interaction-tests.log](checks/interaction-tests.log)；是全量中的子集，不相加 |
| 静态分析 | 无问题，[analyze.log](checks/analyze.log) |
| 令牌、对比度、裸色和设计守卫 | 原执行退出码均为 0，命令、输出摘录和截断标记保留在 [guard-receipts.json](checks/guard-receipts.json)；本次文档更新后另核对设计守卫 |
| Android 构建 | debug 构建成功，[build-debug.log](checks/build-debug.log)；本轮不将历史 +15 release 算作新版本 |
| 当前源码快照 | [source-sha256.json](checks/source-sha256.json)，续跑时生成，用于后续识别漂移；不是原测试进程生成的清单 |

自动测试覆盖保存失败保留旧值、持久化、设置不可隐藏、长按排序、隐藏恢复、页面状态保留、窄屏、换图取消/失败与清理、录音开始及失败时的反馈边界。它们不替代全部业务流程验收。

## 真机证据

设备为小米 10 Ultra，Android 15，1080×2340。

| 场景 | 实际观察及证据 |
| --- | --- |
| 系统分享 | 面板显示精确正文，[03-system-share.png](device/03-system-share.png)；没有发送给外部收件人 |
| 排序持久化 | 设置由末尾拖到记账后面，[04-settings-reordered.png](device/04-settings-reordered.png)；重启保持，[07-relaunch-hidden-and-order.png](device/07-relaunch-hidden-and-order.png) |
| 隐藏与恢复 | 取消记账后重启仍隐藏；重新勾选显示原 4 笔账目，[06-ledger-hidden-checkbox.png](device/06-ledger-hidden-checkbox.png)、[08-ledger-restored.png](device/08-ledger-restored.png) |
| 图片预览与取消 | [10-icon-preview.png](device/10-icon-preview.png)、[11-preview-canceled.png](device/11-preview-canceled.png) |
| 本地照片导入 | 系统选图后应用为独立对话图标，入口头像保持原图；重启仍保留，[12-import-preview.png](device/12-import-preview.png)、[13-independent-icon.png](device/13-independent-icon.png)、[14-custom-icon-relaunch.png](device/14-custom-icon-relaunch.png)；本次图片规范化为 540×540，[import-normalization.json](device/import-normalization.json) |
| 独立头像与跟随 | 更换头像及开启“与头像一致”，[20-avatar-changed.png](device/20-avatar-changed.png)、[21-linked-images.png](device/21-linked-images.png) |
| 系统关闭触感 | 页面提示系统触感反馈关闭，[16-haptics-system-disabled.png](device/16-haptics-system-disabled.png) |
| 轻 / 中 / 强预览 | Android 记录已完成的请求分别为 18 / 32 / 48ms，振幅约 0.27 / 0.59 / 0.94，[haptics-preview.txt](device/haptics-preview.txt) |
| 实际长按录音 | 开始录音新增一次强档请求；上滑取消后无新增业务文件变化，[haptics-recording.txt](device/haptics-recording.txt)、[data-after-recording.sha256](device/data-after-recording.sha256) |
| 关闭档 | 同样的长按操作不新增请求，录音前后的震动记录一致，[haptics-after-off.txt](device/haptics-after-off.txt) |
| 收尾重启 | 恢复默认顺序、显示全部、默认头像/图标联动与中档震动，重启后保持，[22-default-modules-restored.png](device/22-default-modules-restored.png)、[25-final-hub-relaunch.png](device/25-final-hub-relaunch.png)、[final-verification.json](device/final-verification.json) |

震动证据证明原生请求及 Android 记录，不代表用户主观手感确认。真机范围是这台手机的浅色界面；深色、大字、其他 Android 机型和所有系统照片提供方未作完整实机矩阵。

## 安装、数据与恢复

- 已安装包名 `com.cchelper.app`，versionCode 16；当前本地 debug APK、原构建记录与手机已安装 APK 的 SHA-256 均为 `9ed9b9ac1f138f021595190b580850c832c9f898f624cbde737976eb624cc778`。
- 上一轮 `adb install -r` 成功；设备原 firstInstallTime 保持 2026-11-29 00:24:11，lastUpdateTime 为 2026-12-07 18:42:22。本次未重复安装。
- 测试前、录音取消后和最终重启后的五个持久化文件哈希一致：主数据、待办、习惯、聊天与个人记忆。见 [data-before.sha256](device/data-before.sha256)、[data-final.sha256](device/data-final.sha256)。这个结论限于这五个文件，不把正常发生变化的 UI 偏好算成业务文件。
- 临时下载测试图片已移除，私有品牌图片目录为空；头像/图标均恢复内置默认图且联动，导航显示全部并回到默认顺序、当前为日程，语音震动为中档。
- 系统 `haptic_feedback_enabled` 恢复并保持原值 **0**。因此当前手机遵循系统关闭触感的设置；需用户打开系统触感反馈后才能体验应用内各档震动。
- 最终保留在新版入口页，便于直接查看。本报告只关闭本次入口与个性化任务，不代表四款应用功能整合路线或全产品验收完成。
