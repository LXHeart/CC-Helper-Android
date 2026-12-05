# 语音即时提交与录音浮层（AD-045）

本次依据用户两条要求改造：按住说话展示提供的蓝青光晕与白色短柱样式；话说完立即发送，输入框下不显示提示。本次用户确认总并发 3（含主理人），真机验证沿用当前任务授权。保留此前未提交成果与历史交付证据。

## 实现

- 松手/60秒上限在首个异步等待前插入带时长的语音消息，停止录音、ASR、有限整理随后完成，同一ID原地补全。占位文本不送给模型或工具，后续文字按提交顺序处理。
- 录音采用全宽蓝青渐变光晕、白色短柱节奏动画和“松手发送，上移取消”；上移取消、移回恢复；浮层不改变手势区域，不截断指针。白字所在蓝色令牌与白字对比度4.70。短柱是节奏动画，不是实测音量；减少动态效果时静止。
- 输入框下不保留取消/成功/识别/整理/错误/计数行；计数与超限位于框上方。正常取消无残留；未提交前的权限/录音启动/附件错误使用短暂反馈，提交后失败留在原消息。
- 失败或空转写不执行业务，不允许把占位文本当作重试内容；超长保留原稿，仅未修改且未取消的草稿可回填。本地导航识别后移除临时占位与对应历史，不进入后续上下文。
- 历史保存可选语音状态与待处理标记，冷启动将中断处理标为失败，不自动重放；清历史时取消在途语音。取消不会撤回此前已经完成的业务写入。

## 工程验证

浅深×录音/取消/松手处理中共6张真实组件截图已生成并逐张查看（替身录音器与ASR，不作为设备或声学验证）。首次完整检查：analyze 0，2033通过/3失败；定位并修复清历史后Notifier重建的释放状态残留，另两项为旧底部提示/计数位置断言。修复后相关101项定向通过，其中语音核心24项；采用控制器代次隔离旧await，重建后发送恢复正常。最终完整 `npm run check` 已通过：analyze 0、2039项测试通过、77项浅深令牌、584项对比度、裸色扫描均通过；见[最终日志](2026-12-05-voice-immediate-evidence/check-final.log)。第一次定向测试中的页面用例漏导入账本provider已修正，页面3项重新通过；首轮analyze只有新增公共成员文档lint，修正后重新检查。原始日志保留于[证据目录](2026-12-05-voice-immediate-evidence/)。

用户参考：[录音样式](2026-12-05-voice-immediate-evidence/user-recording-reference.png)、[取消提示移除](2026-12-05-voice-immediate-evidence/user-remove-hint-reference.png)。

新增设计令牌77项×浅深逐名逐值一致；对比度584项全部通过（含录音白字/蓝底4.70:1），裸色值0违规，design-spec只引用真源守卫通过。

交叉静态复核覆盖控制器重建代次、旧队列资源释放、工具调用前后守卫、迟到规则回执、清历史/清全部与草稿回填；复核未发现有证据的剩余缺陷。该结论是代码复核，不替代真机。

最终门禁、构建、真机验证及收口之间，[435个源码/测试/工具/原生文件指纹](2026-12-05-voice-immediate-evidence/source-sha256.json)复核无漂移。清历史、清全部、迟到转写、队列取消及冷启动未完成消息的边界由隔离自动化测试覆盖；未在用户手机执行破坏性清空。

## 构建与安装

当前手机已安装 **`0.2.0+14` debug 包**，包名 `com.cchelper.app`。`flutter build apk --debug` 用时50.7秒成功；随后 `adb install -r` 覆盖成功。安装前后主用户 `firstInstallTime` 均为 `2026-11-29 00:24:11`，更新为 `2026-12-05 23:02:32`（北京时间），未卸载或清应用数据。证据：[构建日志](2026-12-05-voice-immediate-evidence/build-debug.log)、[安装日志](2026-12-05-voice-immediate-evidence/install-debug.log)、[更新前](2026-12-05-voice-immediate-evidence/device-version-before.txt)、[更新后](2026-12-05-voice-immediate-evidence/device-version-after.txt)。

- APK：`cc_helper_app/build/app/outputs/flutter-apk/app-debug.apk`。
- SHA-256：`364dbd9470bf1c26bd4d116541f7002d4b4da24307cd1d7605497fdd1b1010a8`。
- **release 未构建成功**：本机3个 `gen_snapshot` 进程数分钟停在 `_dyld_start`，CPU时间为0；约6分钟后仅结束本次构建的3个编译进程，Gradle退出1。原生及x86_64的独立版本查询均在12秒超时，签名校验有效，具体主机原因尚未确定。未修改SDK、安全策略或隔离属性；旧 `app-release.apk` 为+13，不能作为本轮交付。见[阻塞记录](2026-12-05-voice-immediate-evidence/release-blocker.txt)、[进程采样](2026-12-05-voice-immediate-evidence/gen-snapshot-startup-sample.txt)、[构建日志](2026-12-05-voice-immediate-evidence/build.log)。

## 真机验证

设备为 Xiaomi 10 Ultra / M2007J1SC，Android 15，1080×2340（设备ID `b395b4ae`）。本轮手机操作串行进行，使用上述同源debug包；系统浅色、既有录音权限和屏幕超时设置保持原状态。

| 场景 | 观察结果 | 证据 |
| --- | --- | --- |
| 按住说话 | 底部蓝青光晕、白色短柱、“松手发送，上移取消”可见 | [录音中](2026-12-05-voice-immediate-evidence/device-recording.png) |
| 上移后松手 | 出现取消文案；松手后浮层消失，未新增消息，输入框下无提示 | [待取消](2026-12-05-voice-immediate-evidence/device-cancel-armed.png)、[取消后](2026-12-05-voice-immediate-evidence/device-cancelled.png) |
| 松手立即提交 | 首张截图已出现6秒语音消息及“正在转成文字…”，此时后台尚未完成；输入框下无提示 | [首张截图](2026-12-05-voice-immediate-evidence/device-release-first.png)、[随后仍处理中](2026-12-05-voice-immediate-evidence/device-release-1s.png) |
| 真实麦克风、转写及回复 | 同一条语音补上转写，随后出现助手回复；界面没有新增重复的用户文字消息 | [完成后](2026-12-05-voice-immediate-evidence/device-release-7s.png)、[22秒录屏](2026-12-05-voice-immediate-evidence/device-voice-submit.mp4) |
| 强停后重启 | 已完成语音及回复保留，无重复；输入为空、键盘关闭、底部无提示 | [重启后](2026-12-05-voice-immediate-evidence/device-cold-restored.png) |

首张截图完成于松手命令开始后 **0.461秒**、命令返回后 **0.346秒**。这是已拍到提交状态的采集时间上界，不能当作精确UI渲染延迟；截图同时显示仍在转写，直接证明消息显示先于后台完成。[时序原始记录](2026-12-05-voice-immediate-evidence/device-submit-timing.json)。

声学样例为macOS Tingting合成语音“这是一条语音界面测试。请只回复收到。”（约4.13秒），经电脑扬声器播放、手机真实麦克风录入，非转写替身。最终转写为“这是一条语音界面测试 请知回复收到”，存在“只→知”误识别；本轮证明提交与转写链路可用，不宣称逐字准确。助手回复“收到。”后追加了既有查询历史的说明，未严格遵守仅回复“收到”的样例指令；本轮没有出现新的业务操作卡，未执行人工业务记录增删改。

本轮主动提交1个语音对话轮次，可能包含ASR、整理和对话模型请求；未抓包，不将轮次数等同HTTP请求数，也不宣称请求只携带合成样例而不带正常对话历史。测试对话保留，手机生成的临时录屏在拉取后移除。

## 结论与边界

两条交互需求已实现并在真机debug包验证：按住展示参考样式，松手先显示语音消息、后台转写原地更新，输入框下无状态提示。深色仅验证组件渲染；清空数据与迟到回调竞争仅验证隔离测试。正式release包仍受本机AOT编译器启动阻塞，尚未完成本轮release构建与安装验证。
