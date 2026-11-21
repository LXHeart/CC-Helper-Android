# 隔离模拟器系统弹窗操作验证

2026-11-18 22:24 +08:00。主理人将窗口标题与 `cr1-ide-location.txt` 的隔离项目名核对一致。系统窗口 ID 6526，应用位于 `/Applications/wechatwebdevtools.app`。该窗口所属 bundle 为 `com.github.Electron`。macOS 已授权当前进程辅助功能、屏幕读取与发送鼠标事件。单窗截屏可读。

在隔离总览实点“记体重”，CLI 读出 `pages/weight/add`。回到总览后使用无业务读写的操作探针调起系统弹窗，用鼠标点可见的“取消”，读得 `observed=cancel`，路由为 `pages/overview/index`，临时探针已清除。[实际回调](cr3-root-window-probe.json)

QA 取得操作权后可使用 `/private/tmp/cc-helper-window-check.8Pe5qy/window`。二进制丢失时可用 `swiftc cr3-root-window.swift -o /tmp/cchelper-isolated-window` 重新编译。`status` 读取位置、窗口号与前台状态。需要进入前台时，用 `open -a /Applications/wechatwebdevtools.app` 和 `window prepare` 将指定隔离窗移入可视区。用 `screencapture -xo -l <当前窗口号> <临时截图.png>` 截取指定窗口并实读。坐标按截图实际像素除以截屏与窗口逻辑宽度之比。`window click X Y` 在核实该点的辅助功能所有者与目标窗身份后才发送鼠标操作。窗口尺寸可能变化，每个新场景须实读截图。有序回调、操作后状态与持久数据由 QA 针对各业务入口独立取证。全部业务操作结束后可用 `window restore` 恢复移窗前的位置。
