# C-014 自动修订 1 · 原型 2026-11-06-4

本轮只落实评审 R-NSE-01～06；需求/设计仍为 2026-11-06-3。当前入口 `prototype/index.html`，离线入口 `prototype/dist/保质期管家-原型.html`。使用 `node tools/export_prototype.js --no-render` 完成自包含交付；未打开浏览器。修订前源与离线快照位于 `/tmp/cc-helper-c014-before-revision1/`。

| 评审项与需求关联 | 实际修复 / view 与状态 |
|---|---|
| R-NSE-01；expiry F-07-AC-12 / F-05-AC-13，todo F-07-AC-03 | `mp-app-settings` 全量备份检查四模块读取状态、模块缺失/初始化错误、数组与现有记录契约；合法空数组可导出。失败保留数据、不给下载或成功反馈。`mp-todo-export` 独立打开、导出及两种复制路径也在操作时检查，失败不暴露为完整数据。 |
| R-NSE-02；ledger F06-B4 / F-06-AC-05/06，weight F07-B3 | 保存/清除共享密钥即刷新 ledger/weight 能力及渲染；待办录音按钮直接读取共享配置，未配置给手动/配置出口。设置变更不启动录音或图片采集；原草稿保留。关联 `mp-app-settings` / `mp-todo-voice` / 记账与体重首页。 |
| R-NSE-03；weight F-07-AC-14/17 | `mp-weight-settings` 身高草稿在同次设置会话的子页/共用组往返中保留，保存失败不丢输入；实际离开设置会话才废弃，成功全量清空后失效。目标取消语义保持。 |
| R-NSE-04；expiry F-04-AC-05 / F-02-AC-23 | `add → settings → categories → add` 成功删空分类立即清表单失效分类引用与既有偏好；保留名称/日期，返回显示重新选择提示，页头和主保存键共用有效分类及名称判定。 |
| R-NSE-05；expiry F-02-AC-25 / project F9.7 | `overview → add → home` 保存及连续完成回物品默认筛选 `all/all/false`；取消仍回总览。模块列表发起保来源筛选及已保存记录详情出口。 |
| R-NSE-06；expiry F2.5 / F-05 / F-06 | `add → home` 只在该物品实际属于 `unreadAlerts()` 队列时称已加入提醒；过期提示与连续模式提示保持各自语义，未改队列核心。 |

本轮没有整体视觉改造。页面沿用现有设计，分类帮助、失败反馈、待办缺密钥状态属于受影响视图。没有同版截图或设计师目视反馈，因此不宣称视觉落实通过。

隔离证据均针对当前源指纹，不能替代真实浏览器验收：

- 原作者序列 **17/17 PASS**：`2026-11-06-navigation-settings-revision1-author.log`。脚本保持原样，脚本内旧版本标题仅为历史标签；其输出 SHA 对应本稿。
- 原独立脚本未改，最终 **14/14 PASS**：`2026-11-06-navigation-settings-revision1-independent-final.log`。原评审 8 PASS / 6 FAIL 日志未覆盖；修复中间复跑另存 `revision1-independent.log`。
- 复用独立脚本的 setup，必要影响分支 **19/19 PASS**：`revision1-branches.js` / `revision1-branches.log`。覆盖坏数据/缺模块/合法空、待办独立导出复制、密钥配置清除、身高失败/真实退出/清空、分类两保存键、总览连续完成，以及提醒开关 × 连续模式 × 过期/临期/充足的 12 组合。
- 补充分支首跑 17 PASS / 2 工具设置错误保留在 `revision1-branches-initial.log`：初始化错误数组未创建；关闭弹窗按既有行为只隐藏而不删除 DOM。仅修正环境设置和关闭状态观测，业务预期不变。
- 工程锚仅本轮 **M320** 改到共享 `canSave` 判定。复用现有 selfcheck 断言与 `visibleHTMLOf` / `visibleHTML`，正例 **PASS**、`canSave=true` 负例 **CAUGHT**、唯一锚 1、broken 0：`revision1-m320.log`。首轮顶层 `html` 重声明及后续缺 helper 的隔离工具错误分别保存在 `revision1-m320-initial.log` / `revision1-m320-helper.log`。运行适配器在 `/tmp/cc-helper-c014-before-revision1/m320-check.js`；产品文件未被负例覆盖。
- `escapeHTML` 按 selfcheck 的 `core + html` 命中减定义公式仍 **25**；M125 无变动。原有 M68/M69/M99/M101/M125/M164 等工作区改动保持。本轮未跑全量 mutation、selfcheck、minicheck 或 DoD，工程收口交主理人。

纯文件导出记录 `revision1-export.log`；完整冻结指纹在 `revision1-fingerprints.json`（以上 `revision1-*` 均带同目录前缀 `2026-11-06-navigation-settings-`）：

| 文件 | 行数（wc 口径） | 字节 | SHA-256 |
|---|---:|---:|---|
| `prototype/index.html` | 15144 | 946173 | `857dab7ca86b3f038c0e4ecc4fb8854b1413585257e576d72887e3aba6e8018d` |
| `prototype/dist/保质期管家-原型.html` | 16291 | 1018387 | `1ab91e5383d4c4765390acee1f29715f1c422713cab2adbba440afbc566ce8ac` |

与本周期原始受保护清单逐项比对 **239/239 未变**，包括生产和核心。没有连接生产写接口，没有重置、提交或部署。

**真实行为与视觉：NOT-VERIFIED。** 历史 file: 协议拒绝边界保持；未使用浏览器/本地服务/CDP/代理绕行。jsdom/VM 仅覆盖状态与 DOM 逻辑，真正点击、焦点、滚动、键盘、安全区、触控、下载、剪贴板和 375×812 / 390×844 / 375×667 画面仍缺证。待宿主明确允许的交付入口可操作后，按当前 -4 版本补走查和可读截图，由设计师/独立评审复核 R-NSE-07/08。

模块数据与识别继续为可重置演示；离线稿刷新可重新初始化会话模块，物品本地数据清空仍需产品内明确确认。没有新增需求决策缺口。R-NSE-01～06 的实现与隔离通过证据已交复审，最终裁决由主理人及评审席记录；本席到此冻结。
