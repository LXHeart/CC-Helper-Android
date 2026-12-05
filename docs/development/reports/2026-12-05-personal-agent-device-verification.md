# Personal Agent 真机验证与修复 · 2026-12-05

用户在体验优化交付后明确要求「你直接真机验证吧」，本次确认总并发 3（主理人和两名复核者）；所有手机操作由主理人串行完成。时间均为 Asia/Shanghai。本报告接续[实现报告](2026-12-05-personal-agent-improvements.md)，不改写初次 +12 的历史证据。

**结论：本轮新增核心流程已获得限定范围真机证据。发现并修复了 MiniMax M2.7 思考文本混入回复的问题，最终 `0.2.0+13` 已保数据覆盖安装到用户手机，修复后真实模型回复复测通过。** 首用及“今天”变更闭环在同一真机的隔离包完成；正式包覆盖个人记忆真实模型行为、账目修改及“今天”只读查看。两类证据分列，不视为整个 Android 产品验收。

## 设备、版本与产物

| 项目 | 实际结果 |
| --- | --- |
| 真机 | Xiaomi 10 Ultra / M2007J1SC，Android 15，1080×2340，设备 `b395b4ae` |
| 正式包 | `com.cchelper.app`，本轮由 +11 覆盖至 +12，再覆盖至最终 `0.2.0+13` |
| 保数据安装 | `adb install -r`；应用用户安装时间始终为 2026-11-29 00:24:11，最终更新时间 2026-12-05 20:03:55 |
| 隔离验证包 | `com.cchelper.pa1205` / CC 验证 PA1205；真实 main、真实磁盘存储，无模型密钥；结束后已卸载 |
| 最终 APK | [app-release.apk](../../../cc_helper_app/build/app/outputs/flutter-apk/app-release.apk)，62,823,916 字节 |
| 最终 SHA-256 | `c3f0cacc4227bd9170e7a8bf0586a811509d838ed92d7b35afa96d71ab7162a5` |
| 收尾核对 | 173 个 lib 文件与候选指纹一致，APK 包内 versionCode=13，设备 versionCode=13，隔离包不存在 |

依据：[开始状态](2026-12-05-personal-agent-device-evidence/baseline.json)、[修复候选及源码指纹](2026-12-05-personal-agent-device-evidence/candidate-fix.json)、[设备终态](2026-12-05-personal-agent-device-evidence/device-final.json)、[最终核对](2026-12-05-personal-agent-device-evidence/final-verification.json)。保留旧记录和配置通过安装方式、旧记录可见及真实模型使用原配置共同核对；没有导出全部私人数据做字节比对，也没有读取或导出密钥。

隔离副本建立时 173 个 lib 文件与 +12 正式源码一致，仅调整 Android applicationId、应用名称和文件提供者 authority（含原生匹配引用）。隔离包不能冒充最终 +13 APK。见[隔离源文件清单](2026-12-05-personal-agent-device-evidence/isolation.json)。首次 `--no-pub` 构建因副本内旧 IntegrationTestPlugin 注册失败，常规构建重新生成注册后成功；[失败日志](2026-12-05-personal-agent-device-evidence/build-isolated.log)和[成功日志](2026-12-05-personal-agent-device-evidence/build-isolated-retry.log)均保留。没有把该构建环境问题算成产品缺陷。

## 真机发现的问题与修复

第一次在 +12 启用测试记忆后，模型正确引用了合成值，但把 `<think>…</think>` 一并显示在回复中，见[原始失败截图](2026-12-05-personal-agent-device-evidence/memory-live-think-exposed.png)。

修复在 `lib/ai/dio_llm_client.dart` 的请求体加入 `reasoning_split: true`，仅将回答字段送入正文流，忽略独立 reasoning 字段。没有用正则删除回答中的任意标签，因此用户询问 `<think>` 标签时正常文字仍保留；工具调用片段仍照常拼接处理。

新增三个真实 Dio/SSE 回归场景：分块中文流中的 reasoning 不进入正文、正文合法标签保留、思考字段与工具调用同帧时回答及工具参数不丢失。更新附件请求体的精确契约断言。修复后定向 107 项通过，最终完整 `npm run check` 通过：**1,999 项测试、analyze 0、75 项浅深令牌一致、582 项对比度判定通过、裸色值 0 违规**。见[完整门禁日志](2026-12-05-personal-agent-device-evidence/check-fix.log)。

release 构建成功（58.6 秒），见[构建日志](2026-12-05-personal-agent-device-evidence/build-fix.log)。安装 +13 后重新启用记忆查询、忘记后查询及真实记账均得到正常回复，已显示的新回复未再出现思考文本。之前的 +12 失败回复仍留在历史中，不重写旧回执。

## 正式包实际走查

| 流程 | 实际动作与结果 |
| --- | --- |
| 默认本机及持久化 | 新增 `PA1205测试偏好`，默认关闭 AI 使用；保存、终止进程、重启后内容及关闭状态保留；编辑内容成功 |
| 显式启用 | 开启该条记忆；用户问题只提名称、不提供合成值，模型正确引用编辑器中的值。+12 首次暴露思考文本；+13 重试该行为正常 |
| 停用与忘记 | 停用后新回复不复述旧值；再次启用后可引用。忘记取消保留，确认删除后为空，冷启动后的新回复仍不知道该值 |
| 精确纠错 | 真实模型新增当天餐饮支出 3.50 元、唯一备注 `PA1205真机验证`；点该卡修改，预填原金额及备注；改为 4.50 后保存，同一目标详情显示已修改，其他字段一致 |
| “今天” | 浅深色页面可打开和刷新；旧逾期待办带源日期/时刻，过期物品分别标注直接填写日期或生产日期推算，习惯空态可见。未改用户既有待办、物品和习惯 |
| 键盘与主题 | 个人记忆浅深色新增框中，软键盘展开后全部表单及保存/取消可见；标签与示例分离。“今天”深色稳定页面及下滚内容无可见重叠 |

记忆合成值只输入个人记忆编辑器，未写入用户聊天提问；因而启用后命中可用于验证召回行为。**本轮共主动发送 5 个真实模型对话轮次，不能等同为 5 次 HTTP 请求**：

1. +12 启用记忆查询：命中值，发现思考文本外露。
2. +13 停用后查询：未命中值，模型调用笔记、习惯、物品三个只读查询工具，结果未找到匹配内容。
3. +13 再启用后查询：明确只问个人记忆，命中值，无业务工具调用。
4. +13 忘记且冷启动后查询：答复不知道，无业务工具调用。
5. +13 记账：新增一笔合成账目，随后本地编辑与删除清理。

工具续轮会增加请求次数；本轮没有手机网络抓包，不报告精确 HTTP 数量。正常应用请求包含原有对话上下文，第二轮还包含只读工具结果，因此不能声称出站全部是合成数据。未改动模型密钥或 AI 配置。

停用/忘记后模型答复不复述值是可见行为证据，不能单独证明出站体没有该值。请求体裁剪另由本地真实 Dio 序列化捕获测试验证，涵盖旧回复回放、失败重试、工具续轮和逐步撤销；这是工程证据，不冒充手机抓包或服务端删除证明。

主要图片：[启用后正常回复](2026-12-05-personal-agent-device-evidence/memory-enabled-live-answer-fix.png)、[停用回复](2026-12-05-personal-agent-device-evidence/memory-disabled-live-answer.png)、[忘记冷启动回复首部](2026-12-05-personal-agent-device-evidence/memory-forgotten-cold-live-answer.png)、[回复尾部与最终空输入](2026-12-05-personal-agent-device-evidence/production-final-chat-stable.png)、[完整层级文本](2026-12-05-personal-agent-device-evidence/production-forgotten-answer-final-ui.txt)、[账目修改预填](2026-12-05-personal-agent-device-evidence/production-ledger-edit-prefill.png)、[修改保存](2026-12-05-personal-agent-device-evidence/production-ledger-edit-saved.png)。

## 隔离包的真实存储闭环

为覆盖首用空态且保留用户历史，在同一手机另包名安装，未清空正式包。

1. 无 key 时显示三个可编辑例句；选择记账仅填草稿，其他例句禁用，再点体重例句没有覆盖草稿。
2. 依次实际发送「记一笔午餐 35」「今天 67.5 公斤」「牛奶生产日期2026年12月5日保质期7天」。分别得到记账、体重和物品成功卡，使用真实本地仓储。
3. 记账卡修改将 35.00 改为 36.50；保存原详情。终止后重启，首用引导隐藏，数据中心记账/体重/物品各 1 条。隔离包通知权限弹窗选择不允许。
4. 今天显示牛奶还剩 7 天、到期 12 月 12 日且来源为生产日期推算。打开原详情，把保质期改成 30 天，得到 2027 年 1 月 4 日；返回今天后物品移除。
5. 手动新增当日待办（不重复、提醒关闭）和习惯。今天打开原待办并完成后，待办组移除该项、原详情为已完成；习惯仍在。再打开原习惯打卡，详情显示今天已打卡、连续 1 天，今天移除该项。
6. 手动刷新、退到桌面再回前台，已处理项没有回到今天。随后卸载隔离包，清理其全部合成数据。

证据：[首用草稿](2026-12-05-personal-agent-device-evidence/isolated-example-draft.png)、[重启后记录数](2026-12-05-personal-agent-device-evidence/isolated-data-counts-cold.png)、[物品日期修改后详情](2026-12-05-personal-agent-device-evidence/isolated-expiry-detail-after.png)、[待办完成](2026-12-05-personal-agent-device-evidence/isolated-todo-done.png)、[习惯打卡](2026-12-05-personal-agent-device-evidence/isolated-habit-done.png)。完整前后图索引见复核报告。

## 复核、清理与验证边界

两名协作者分别复核记忆及业务流程截图，保留可见事实与主控操作链的区别：[个人记忆复核](2026-12-05-personal-agent-device-evidence/review-memory.md)、[首用/纠错/今天复核](2026-12-05-personal-agent-device-evidence/review-flows.md)。早期两张深色截图拍在路由或浮标动画过渡阶段，原图保留；补拍的稳定[浅色键盘](2026-12-05-personal-agent-device-evidence/production-memory-light-keyboard-stable.png)、[深色键盘](2026-12-05-personal-agent-device-evidence/production-memory-dark-keyboard-stable.png)、[今天深色首屏](2026-12-05-personal-agent-device-evidence/production-today-dark-stable.png)和[下半屏](2026-12-05-personal-agent-device-evidence/production-today-dark-lower-stable.png)关闭这些证据缺口。单张过渡帧未被登记为稳定产品缺陷。

- 正式包的合成记忆已忘记；合成账目在其详情确认删除。[全部筛选账本](2026-12-05-personal-agent-device-evidence/production-ledger-cleanup-list.png)仅剩三条 11 月 29 日旧记录。既有数据及聊天历史未清空；五轮验证对话、旧失败回复和已删除业务对象的历史回执保留。
- 隔离包已卸载；主题最终恢复[跟随系统](2026-12-05-personal-agent-device-evidence/production-theme-restored-final.png)，剪贴板清空，屏幕超时设置保持原值；手机停留在正式包空输入、键盘收起的对话页。
- 本轮没有观察到应用崩溃。保留的 crash buffer 中有 11 月 29 日历史崩溃，12 月 5 日 19:42 起的本轮时间窗内没有对应包进程崩溃条目；这不等于所有运行故障都不存在。见[带时间窗说明的检查](2026-12-05-personal-agent-device-evidence/crash-check.json)。
- 首用附件草稿保护、午夜日期切换、损坏存储、撤销竞态等依赖工程回归；本轮没有真机发送照片/文档、录音/ASR、实测午夜切换或高字号/横屏全矩阵。“今天”的完成、打卡和物品改期完整闭环来自 +12 同源隔离包，正式 +13 对这些旧记录仅做只读冒烟。
- 现存 `workmanager_android` KGP 后续兼容警告仍在，未阻断构建。本轮没有升级该依赖，未提交或推送仓库，也未覆盖其他未提交成果。

逐项结果与证据边界见[16 项用例表](2026-12-05-personal-agent-device-evidence/cases.md)。本报告只关闭上述新增体验的真机验证工作；跨天任务、系统分享、周回顾等调研后续方向不属于已实现或已验收范围。
