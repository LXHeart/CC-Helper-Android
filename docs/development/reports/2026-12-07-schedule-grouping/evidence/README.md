# 证据索引

本目录对应 2026-12-07 AD-052 日常安排双分组实现。最终工程、APK 和手机状态以[实施报告](../REPORT.md)为准。

## 来源

- `device-delivery-*.png` 是最终安装包的原生截图；`device-options-crop.png` 仅裁剪缩小最终选择面板。其余 `device-*.png` 是范围文字修正版的用户手机原生截图（之后只修正大字号图标约束）。`device-grouping-options.png` 为选择面板，`device-today-date.png` / `device-today-module.png` 为两种今天视图；`device-settings-date-after-restart.png`、`device-module-after-settings-change.png` 和 `device-module-after-restart.png` 对应持久化与双入口同步；`device-domain-counts.png` 是六域数量核对。
- `widget-*.png`：真实 Flutter 页面/控件，受控数据。未来7天都是同4条样本，不是原型拼图或手机数据。`widget-large.png` 为320逻辑像素宽、2倍文字；其余390宽，均2倍像素捕获。
- `logs/`：完整与针对性检查、构建和安装日志。`large-icon-red.log` 故意在修复前运行两个新增几何用例，失败是对问题的复现；最终通过看 `large-icon-green.log` 与最终完整检查。
- `implementation.patch`：本次实现相对于各文件开工前副本的增量，保留此前工作区修改。`source-manifest.json` 记录16个涉及源码/测试文件的指纹与基线来源；不是整个工作区补丁。
- `apk-before-large-text-fix.json`：较早的范围文字修正版身份，保留历史追溯，不能当最终安装包。最终以 `apk-verification.json` 为准。
- `independent-review.md`：协作者对主控代码的复核，以及其自己实现部分的自查，明确两者独立性差别。

## 组件捕获复现

将 `capture_test.dart.txt` 复制至 `cc_helper_app/build/schedule_capture/capture_test.dart`，从 `cc_helper_app/` 运行：

```sh
flutter test --no-pub build/schedule_capture/capture_test.dart --reporter expanded
```

捕获工具依赖本机 `/System/Library/Fonts/Hiragino Sans GB.ttc` 和 Flutter MaterialIcons 字体，并复用 `test/today/schedule_page_test.dart` 的隔离存储夹具。页内文字/颜色/尺寸来自实际产品代码。测试环境缺少 Android 中文回退；捕获加载本机中文字体，底部按钮单独为原 RenderParagraph 指定该测试字体。该操作只影响捕获，不修改生产控件；真实手机底部中文另有 `device-next7.png` 证据。

## 验证边界

手机仅改变分组偏好并浏览页面，未执行待办完成、撤销、习惯打卡或业务增删改。手机前后六域数量核对不等同数据库字节级一致性校验；切换分组不写业务数据的字节断言由隔离存储页面测试承担。没有用组件图代替手机系统字体、通知或桌面实例验收。
